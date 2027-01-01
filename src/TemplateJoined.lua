--[[
	TemplateJoined: Builds a template road where it meets other roads (TemplateRoad.build), and any road (not a ramp) from its
	record (buildRoadModel).
]]

local Config = require(script.Parent.Config)
local Emit = require(script.Parent.Emit)
local Path = require(script.Parent.Path)
local RingPaving = require(script.Parent.RingPaving)
local BuildGenerated = require(script.Parent.BuildGenerated)
local TemplateRoads = require(script.Parent.TemplateRoads)
local Sources = require(script.Parent.Sources)
local RoadData = require(script.Parent.RoadData)
local RoadContext = require(script.Parent.RoadContext)
local Stretches = require(script.Parent.Stretches)
local Corners = require(script.Parent.Corners)
local BuildJoined = require(script.Parent.BuildJoined)

local S = Config.S
local withLength = Emit.withLength
local emitRightWedge = Emit.emitRightWedge
local pathData = Path.pathData
local computePath = Path.computePath
local Ring = RingPaving.Ring
local buildGenerated = BuildGenerated.buildGenerated
local TemplateRoad = TemplateRoads.TemplateRoad
local buildFromTemplate = TemplateRoads.buildFromTemplate
local prepareSources = Sources.prepareSources
local withSettings = RoadData.withSettings
local pathHelper = RoadContext.pathHelper
local flatUnit = RoadContext.flatUnit
local roadStretches = Stretches.roadStretches
local stubOf = Stretches.stubOf
local stretchPath = Stretches.stretchPath
local emitJunctionFill = Stretches.emitJunctionFill
local emitCorner = Corners.emitCorner
local buildJoined = BuildJoined.buildJoined
local Tuning = Config.Tuning

-- Builds template road ctx (its settings in force; tpl its template, as ctx.template profiles it) where it meets other
-- roads (joins, see roadJoins), as buildJoined does a Generated road. As the minor road: the stretches between the
-- junctions it stops at, each ending on the major road's edge, what lies on its deck running on to that edge (a block's
-- end cut along it by a wedge where it crosses at a slant), its verges stopping at each corner's curb return, round
-- which they carry on to the major's edge (or the major's sidewalk or verge does, where it has one and this one doesn't:
-- see emitCorner), the pavement inside the return and in the mouth filled with its deck. As the major road: its verges
-- open over each mouth (between where the curb returns meet its edge), the parts by its edges (edge lines, rails) over
-- it too, those in its middle (lines, medians, barriers) across the whole junction (the deck filled in under them where
-- no deck part is), and what repeats along it left out where it opens. Returns the model and part counts.
function TemplateRoad.build(ctx: any, tpl: any, joins: any): (any, any)
	local prof = ctx.template
	local zone, sideOf, main = prof.zone, prof.side, prof.main
	local model = Instance.new("Model")
	model.Name = "Road"
	local stats: any = { strip = 0, rep = 0, junction = 0, crowded = 0, lengthened = 0 }
	local total, closed = ctx.hp.total, ctx.hp.closed
	-- a wedge in a block's look: for its end cut at a slant, and (the deck's) the corners and mouths
	local wedges = {}
	local function wedgeOf(p: any): any
		local w = wedges[p]
		if not w then
			w = Instance.new("WedgePart")
			w.Name = p.Name
			w.Anchored = true
			w.Material, w.MaterialVariant, w.Color = p.Material, p.MaterialVariant, p.Color
			w.Transparency, w.Reflectance = p.Transparency, p.Reflectance
			w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow
			w.CollisionGroup = p.CollisionGroup
			w.TopSurface, w.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			wedges[p] = w
		end
		return w
	end
	local deckSrc = { wedge = wedgeOf(main.base) }

	-- as the major road: where its parts open, in its own distances (verge[side] and edge[side] over each mouth on that
	-- side, core across each junction)
	local function unwrap(s: number, near: number): number
		return if closed then near + ((s - near + total / 2) % total - total / 2) else s
	end
	local function alongMajor(ap: any, q: any): number
		local J = ap.major
		local off = J.off or 0
		local near = ap.sJ + off
		return unwrap(J.hp.project(q).s + off, if closed then near % total else near)
	end
	local open: any = { verge = { [1] = {}, [-1] = {} }, edge = { [1] = {}, [-1] = {} }, core = {} }
	local byJunction = {}
	for _, ap in joins.mouths do
		byJunction[ap.j] = byJunction[ap.j] or {}
		table.insert(byJunction[ap.j], ap)
	end
	for _, aps in byJunction do
		local lo, hi = math.huge, -math.huge
		for _, ap in aps do
			local ends, walks = {}, {}
			for _, c in ap.corners do
				table.insert(ends, { s = alongMajor(ap, if c.between then c.between.Q else c.tJ), c = c })
				-- (its verge stops a little further out, where a curb return's sidewalk carries it on: see emitCorner)
				local q = if c.between then c.between.Q elseif c.arc then c.tJ + c.dirJ * TemplateRoad.LEAD else c.tJ
				table.insert(walks, alongMajor(ap, q))
			end
			table.sort(ends, function(x: any, y: any): boolean
				return x.s < y.s
			end)
			table.sort(walks)
			-- (overlapping the next one's there by a hair, where roads stop beside each other, so nothing's left between)
			local m0 = ends[1].s - (if ends[1].c.between then 0.01 else 0)
			local m1 = ends[#ends].s + (if ends[#ends].c.between then 0.01 else 0)
			table.insert(open.verge[ap.side], { walks[1] - (if ends[1].c.between then 0.01 else 0),
				walks[#walks] + (if ends[#ends].c.between then 0.01 else 0) })
			table.insert(open.edge[ap.side], { m0 - Tuning.LEVEL_STEP, m1 + Tuning.LEVEL_STEP })
			lo, hi = math.min(lo, m0), math.max(hi, m1)
		end
		table.insert(open.core, { lo, hi })
	end
	-- the deck filled in under the middle's raised parts where those open: its main strip across each patch; and out to where the roads meet it, on a side
	-- where it doesn't reach that far (wider: see profile's sure; a hair lower, as it may lie there in places)
	local patches: { any }, wider: { [number]: any } = {}, {}
	if main.axis and main.yAxis and main.axis ~= main.yAxis then
		local across = 6 - main.axis - main.yAxis
		local function strip(lo: number, hi: number): any
			local w = hi - lo
			local s = table.clone(main)
			s.x, s.lo, s.hi, s.under, s.row = (lo + hi) / 2, lo, hi, nil, nil
			s.size = if across == 1 then Vector3.new(w, main.size.Y, main.size.Z)
				elseif across == 2 then Vector3.new(main.size.X, w, main.size.Z)
				else Vector3.new(main.size.X, main.size.Y, w)
			return s
		end
		for _, pt in prof.patches do
			table.insert(patches, strip(pt[1], pt[2]))
		end
		for _, side in { 1, -1 } do
			local out = side * prof.sure[side]
			if prof.halfW - out > 0.05 then
				wider[side] = if side > 0 then strip(out - 0.02, prof.halfW) else strip(-prof.halfW, 0.02 - out)
				wider[side].y -= Tuning.LEVEL_STEP
			end
		end
	end

	local stretches: { any } = if #joins.cuts > 0 then roadStretches(ctx, joins.cuts) else { { s0 = 0, whole = true } }
	for _, st in stretches do
		local spd: any = ctx.buildPd
		if not st.whole then
			local pts = stretchPath(ctx, st, true)
			if not pts then
				stats.crowded += 1
				continue
			end
			if stubOf(ctx, st) then
				stats.lengthened += 1
			end
			-- (laid as the template is: its deck's top that much over its path)
			local drop = Vector3.new(0, prof.top, 0)
			for k, p in pts do
				pts[k] = p - drop
			end
			spd = pathData(pts, false, tpl.reach)
		end
		local segs, n = spd.segs, #spd.path
		local hp2 = pathHelper(spd)
		local cum, len, own = hp2.cum, hp2.total, spd.closed
		local level = TemplateRoad.levels(spd)
		local tans = table.create(n, 0)
		for v, phi in spd.turn do
			tans[v] = math.clamp(math.tan(phi / 2), -4, 4)
		end
		-- where its parts open, in the stretch's own distances (round a loop, each lap)
		local shiftBy = if st.whole then 0 else st.s0
		local function shifted(list: { any }): { any }
			local out = {}
			for _, r in list do
				for _, k in (if closed then { -total, 0, total } else { 0 }) do
					local a, b = r[1] - shiftBy + k, r[2] - shiftBy + k
					if b > 0 and a < len then
						table.insert(out, { a, b })
					end
				end
			end
			return out
		end
		local here: any = {
			verge = { [1] = shifted(open.verge[1]), [-1] = shifted(open.verge[-1]) },
			edge = { [1] = shifted(open.edge[1]), [-1] = shifted(open.edge[-1]) },
			core = shifted(open.core),
		}
		local function gapsOf(u: any): { any }
			local z = zone[u]
			return if z == "verge" or z == "edge" then here[z][sideOf[u]] elseif z == "core" then here.core else {}
		end
		-- Its junction ends: { ap, sE (the end), skew (the major's edge lies skew studs further on per stud right of the
		-- centerline), walk[side] (where its verge that side stops: at the corner's curb return) }, by way out (1: its
		-- finish).
		local function alongEnd(q: any, atEnd: boolean): number
			local sg = if atEnd then segs[#segs] else segs[1]
			local fx, fz = sg.d.X, sg.d.Z
			local t = ((q.X - sg.a.X) * fx + (q.Z - sg.a.Z) * fz) / math.max(fx * fx + fz * fz, 1e-9)
			return (if atEnd then cum[#segs] else 0) + t
		end
		local ends: any = {}
		if not st.whole then
			for _, info in { { st.start, -1 }, { st.finish, 1 } } do
				local ap, dir = info[1], info[2]
				if ap then
					local sg = if dir > 0 then segs[#segs] else segs[1]
					local across = ap.along:Dot(flatUnit(sg.r))
					local skew = if math.abs(across) > 0.05 then ap.along:Dot(flatUnit(sg.d)) / across / sg.flat else 0
					local walk = {}
					for _, c in ap.corners do
						-- (a little way short of its curb return, where the sidewalk round that carries it on: see emitCorner)
						walk[c.mSide * dir] = alongEnd(if c.arc then c.tM + c.dirM * TemplateRoad.LEAD else c.tM, dir > 0)
					end
					ends[dir] = { ap = ap, sE = if dir > 0 then len else 0, skew = skew, walk = walk }
				end
			end
		end
		-- how far along the stretch what spans lo..hi across (u, zoned) runs from its start and to its finish: at each
		-- junction end, a verge to where it stops, anything else to the major's edge (where that crosses its middle, or
		-- if `square`, its side nearer the junction)
		local function extent(u: any, lo: number, hi: number, square: boolean): (number, number)
			local from = if own or ends[-1] then -math.huge else 0
			local to = if own or ends[1] then math.huge else len
			for dir, en in ends do
				local cut: number
				if zone[u] == "verge" then
					cut = en.walk[sideOf[u]] or en.sE
				else
					local a, b = en.sE + en.skew * lo, en.sE + en.skew * hi
					cut = if not square then (a + b) / 2 elseif dir > 0 then math.min(a, b) else math.max(a, b)
				end
				if dir > 0 then
					to = math.min(to, cut)
				else
					from = math.max(from, cut)
				end
			end
			return from, to
		end
		-- Strip s laid along the stretch from `from` to `to` (distances along it), less the ranges in gaps: as
		-- buildFromTemplate lays it, a piece per segment (tiles, if tiled) reaching past each bend to its outer corner, cut
		-- square where it stops or opens (at a junction end, on past the end itself where the major's edge lies further on
		-- across it). a, b (optional): it's a piece of a strip of several, from a to b along the stretch.
		local function lay(s: any, from: number, to: number, gaps: { any }, a: number?, b: number?): number
			local made = 0
			for i, sg in segs do
				if a and b and (a >= cum[i + 1] - 1e-3 or b <= cum[i] + 1e-3) then
					continue
				end
				local t0, t1 = tans[i], tans[i % n + 1]
				local first = if i == 1 and ends[-1] then from else math.max(cum[i] - math.max(s.lo * t0, s.hi * t0) / sg.flat, from)
				local last = if i == #segs and ends[1] then to else math.min(cum[i + 1] + math.max(s.lo * t1, s.hi * t1) / sg.flat, to)
				local runs = {
					{ if a and a > cum[i] + 1e-3 then math.max(first, a) else first, if b and b < cum[i + 1] - 1e-3 then math.min(last, b) else last },
				}
				for _, g in gaps do
					local kept = {}
					for _, r in runs do
						if g[2] <= r[1] or g[1] >= r[2] then
							table.insert(kept, r)
						else
							if g[1] > r[1] then
								table.insert(kept, { r[1], g[1] })
							end
							if g[2] < r[2] then
								table.insert(kept, { g[2], r[2] })
							end
						end
					end
					runs = kept
				end
				local frame = CFrame.fromMatrix(sg.a, sg.r, sg.u, -sg.d)
				for _, r in runs do
					local runLen = r[2] - r[1]
					if runLen > 0.05 then
						local pieces = if s.tile then math.max(1, math.round(runLen / tpl.length)) else 1
						local pieceLen = runLen / pieces
						s.base.Size = withLength(s.size, s.axis, pieceLen)
						for k = 0, pieces - 1 do
							local p = s.base:Clone()
							p.CFrame = frame * CFrame.new(s.x, s.y + level[i] * Tuning.LEVEL_STEP, cum[i] - r[1] - pieceLen * (k + 0.5)) * s.rot
							p.Parent = model
						end
						made += pieces
					end
				end
			end
			return made
		end
		-- How high the top of strip s lies l across, and how thick it is, where it lies flat or nearly so (half of a cambered road
		-- leans); nil: it doesn't.
		local function topOf(s: any): (((number) -> number)?, number)
			local sizes = { s.size.X, s.size.Y, s.size.Z }
			for k, v in { s.rot.XVector, s.rot.YVector, s.rot.ZVector } do
				if math.abs(v.Y) > 0.95 then
					local n, h = if v.Y > 0 then v else -v, sizes[k]
					local x, y = s.x + n.X * h / 2, s.y + n.Y * h / 2
					return function(l: number): number
						return y - n.X / n.Y * (l - x)
					end, h
				end
			end
			return nil, 0
		end
		-- strip s's end at junction end en (dir 1: the stretch's finish) where the major's edge crosses it at a slant: from
		-- its square end on to that edge, a wedge
		local function endWedge(s: any, en: any, dir: number): number
			local a, b = en.sE + en.skew * s.lo, en.sE + en.skew * s.hi
			local sq, tip = if dir > 0 then math.min(a, b) else math.max(a, b), if dir > 0 then math.max(a, b) else math.min(a, b)
			if math.abs(tip - sq) < 1e-3 then
				return 0
			end
			-- (the side across where the edge lies furthest out of it, and the other)
			local far = if (tip == b) then s.hi else s.lo
			local near = if far == s.hi then s.lo else s.hi
			local i = if dir > 0 then #segs else 1
			local sg = segs[i]
			local top, h = topOf(s)
			if not top then
				return 0
			end
			local function at(l: number, along: number): any
				return sg.a + sg.r * l + sg.d * (along - cum[i]) + sg.u * (top(l) + level[i] * Tuning.LEVEL_STEP)
			end
			return emitRightWedge(model, wedgeOf(s.base), at(far, sq), at(near, sq), at(far, tip), h, s.base.Name)
		end

		for _, s in tpl.strips do
			-- (a block on the deck, and the deck whatever it's made of, ends square at the edge's nearer point across it, the wedge going
			-- on from there)
			local block = zone[s] ~= "verge" and (s.thicken == true or (zone[s] == "deck" and topOf(s) ~= nil))
			local from, to = extent(s, s.lo, s.hi, block)
			if s.row then
				local gaps = gapsOf(s)
				TemplateRoad.pieces(s, tpl.length, len, own, function(p: any, a: number, b: number)
					stats.strip += lay(p, from, to, gaps, a, b)
				end)
			else
				stats.strip += lay(s, from, to, gapsOf(s))
			end
			if block then
				for dir, en in ends do
					stats.junction += endWedge(s, en, dir)
				end
			end
		end
		for _, s in patches do
			local from, to = extent(s, s.lo, s.hi, true)
			for _, g in here.core do
				stats.junction += lay(s, math.max(from, g[1]), math.min(to, g[2]), {})
			end
		end
		for side, s in wider do
			local from, to = extent(s, s.lo, s.hi, true)
			for _, g in here.verge[side] do
				stats.junction += lay(s, math.max(from, g[1]), math.min(to, g[2]), {})
			end
			for dir, en in ends do
				local stop = en.walk[side]
				if stop then
					stats.junction += lay(s, if dir > 0 then math.max(stop, 0) else from, if dir > 0 then to else math.min(stop, len), {}) + endWedge(s, en, dir)
				end
			end
		end
		-- what repeats along it, as buildFromTemplate spaces it: left out where its zone opens, and past where it stops
		for _, r in tpl.repeats do
			local count, phase, spacing, over = TemplateRoad.spaced(r, len, own)
			local from, to = extent(r, r.lo, r.hi, true)
			local gaps = gapsOf(r)
			for k = 0, count - 1 do
				local s = TemplateRoad.keep(r, phase + k * spacing, len, own)
				local a, b = s - r.back, s + r.front
				local keep = own or (a >= from - (if ends[-1] then 0.01 else over) and b <= to + (if ends[1] then 0.01 else over))
				for _, g in gaps do
					keep = keep and (b <= g[1] or a >= g[2])
				end
				if keep then
					local _, sg, _, t = hp2.point(s)
					local cf = CFrame.fromMatrix(sg.a + sg.d * t, sg.r, sg.u, -sg.d) * CFrame.new(r.x, r.y, 0) * r.rot
					local c = r.base:Clone()
					if r.isModel then
						c:PivotTo(cf)
					else
						c.CFrame = cf
					end
					c.Parent = model
					stats.rep += r.partCount
				end
			end
		end
		-- each junction end's corners (the pavement inside the curb return, the verge round it) and mouth
		for _, en in ends do
			for _, c in en.ap.corners do
				stats.junction += emitCorner(model, deckSrc, en.ap, c, prof.thick)
			end
			stats.junction += emitJunctionFill(model, deckSrc.wedge, en.ap, en.ap.mouth or {}, prof.thick, main.base.Name)
		end
	end
	stats.total = stats.strip + stats.rep + stats.junction
	return model, stats
end

-- Builds one road (not a ramp) from its record with its stored settings, with any ramp openings and intersections
-- (joins, see roadJoins).
local function buildRoadModel(rec: any, ctx: any, openings: any, joins: any?): (any, any)
	return withSettings(rec.settings, function(): (any, any)
		if S.Style == "Model Template" then
			local tpl: any = if ctx and ctx.tpl then ctx.tpl else TemplateRoad.analyze()
			local model: any, stats: any
			if ctx and ctx.template and joins and (#joins.cuts > 0 or #joins.mouths > 0) then
				model, stats = TemplateRoad.build(ctx, tpl, joins)
			else
				model, stats = buildFromTemplate(
					if ctx and ctx.buildPd then ctx.buildPd else computePath(rec.points, tpl.reach, tpl.halfWidth, tpl.halfWidth, TemplateRoad.lead(rec)),
					tpl
				)
			end
			stats.describe = string.format("%d stretched, %d repeated from '%s'", stats.strip, stats.rep, tpl.name)
				.. (if (stats.junction or 0) > 0 then string.format(", %d intersection", stats.junction) else "")
			-- (where it meets another road with no intersection laid out: see roadJoins)
			stats.unjoined, stats.missed = if joins then joins.unjoined or 0 else 0, if joins then joins.missed else nil
			return model, stats
		end
		local src: any = prepareSources(ctx ~= nil and ctx.pd ~= nil and ctx.pd.humped == true)
		local halfW = S.Width / 2
		local pd: any = if ctx
			then ctx.pd
			else computePath(rec.points, halfW * math.tan(math.rad(S.MiterLimit) / 2), halfW, nil, rec.lead)
		local model: any, stats: any
		if rec.roundabout then
			openings = table.clone(openings or {})
			openings.slab = if rec.culdesac then "turned" else true
		end
		if ctx and joins and (#joins.cuts > 0 or #joins.mouths > 0) then
			model, stats = buildJoined(ctx, src, openings, joins)
		else
			model, stats = buildGenerated(pd, src, openings)
		end
		Emit.settle(model)
		if rec.roundabout and ctx and ctx.roundabout then
			stats.island = Ring.island(model, ctx.roundabout)
			stats.total += stats.island
		end
		local marks = if src.textured then "markings as textures" else stats.marking .. " marking"
		stats.describe = string.format("%d road, %d corner, %s", stats.surface, stats.corner, marks)
			.. (if stats.barrier > 0 then string.format(", %d barrier", stats.barrier) else "")
			.. (if stats.shoulder > 0 then string.format(", %d emergency lane", stats.shoulder) else "")
			.. (if (stats.bike or 0) > 0 then string.format(", %d bike lane", stats.bike) else "")
			.. (if (stats.parking or 0) > 0 then string.format(", %d parking", stats.parking) else "")
			.. (if (stats.lanes or 0) > 0 then string.format(", %d transit / HOV lane", stats.lanes) else "")
			.. (if stats.sidewalk > 0 then string.format(", %d sidewalk", stats.sidewalk) else "")
			.. (if (stats.platform or 0) > 0 then string.format(", %d platform", stats.platform) else "")
			.. (if (stats.fill or 0) > 0
				then string.format(", %d under its %s", stats.fill, if pd.humped then "raised parts" else "banked curves")
				else "")
			.. (if (stats.street or 0) > 0 then string.format(", %d street feature", stats.street) else "")
			.. (if (stats.junction or 0) > 0 then string.format(", %d intersection", stats.junction) else "")
			.. (if (stats.island or 0) > 0 then string.format(", %d island", stats.island) else "")
		stats.unjoined, stats.missed = if joins then joins.unjoined or 0 else 0, if joins then joins.missed else nil
		return model, stats
	end)
end

return {
	buildRoadModel = buildRoadModel,
}
