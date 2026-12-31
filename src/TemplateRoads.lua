--[[
	TemplateRoads: Model Template roads: the TemplateRoad table (levels, profile, analyze, batch) and buildFromTemplate.
	RoadContext and TemplateJoined add to TemplateRoad.
]]

local CurveFit = require(script.Parent.CurveFit)
local OffsetPath = require(script.Parent.OffsetPath)
local Emit = require(script.Parent.Emit)
local Templates = require(script.Parent.Templates)
local TemplateAnalysis = require(script.Parent.TemplateAnalysis)
local Config = require(script.Parent.Config)
local Mirror = require(script.Parent.Mirror)

local frameFor = CurveFit.frameFor
local levelOf = CurveFit.levelOf
local offsetPath = OffsetPath.offsetPath
local withLength = Emit.withLength
local eachRun = Emit.eachRun
local walker = Emit.walker
local currentTemplate = Templates.currentTemplate
local analyzeRoad = TemplateAnalysis.analyzeRoad
local frameOf = TemplateAnalysis.frameOf
local Tuning = Config.Tuning

-- Model Template roads where they meet other roads, as functions of one table (the script's main chunk has room for
-- only so many locals): levels (how a template road's pieces alternate height at bends), profile (what its parts are
-- to a junction), analyze (the template in force, analyzed), batch (a build analyzing each template once), context (its
-- junction context, as roadContext's), walk / walkWidth (the sidewalk laid round a junction's corner from a road's
-- side), build (a template road built where it meets other roads).
local TemplateRoad: any = {}
-- (where a corner's sidewalk carries a template road's verge on, round a junction's curb return, it runs on straight
-- along that road's edge this far first, or after, the verge stopping square there: see emitCorner)
TemplateRoad.LEAD = 2

-- Which level each piece of centerline pd sits at (0, 1, or 2 closing a loop): pieces only alternate height where
-- their ends overlap (at bends), so straight climbs stay seamless.
function TemplateRoad.levels(pd: any): { number }
	local count = #pd.segs
	local level = table.create(count, 0)
	local function bends(v: number): boolean
		return math.abs(pd.turn[v] or 0) >= 1e-3
	end
	for i = 2, count do
		level[i] = if bends(i) then 1 - level[i - 1] else level[i - 1]
	end
	if pd.closed and count > 2 and bends(1) and level[count] == level[1] then
		level[count] = if bends(count) and level[count - 1] == 1 then 2 else 1
	end
	return level
end

-- How often what comes every `spacing` studs does so along `len` studs of road, and how much that's stretched for it to come out even: on one much shorter
-- than that not at all, what would be past its end is left out.
function TemplateRoad.fit(spacing: number, len: number, closed: boolean?): (number, number)
	local count = math.max(1, math.round(len / spacing))
	local scale = len / (count * spacing)
	return count, if scale < 0.6 and not closed then 1 else scale
end
-- How far something that repeats may reach past a road's end, where so many of them are pushed together a little (scale) for a whole number to fit: a long
-- one, a panel say, by as much as that (up to a tenth of its spacing), or there'd be a hole in its place; and one that does past its template's (r.out), a
-- tree say, by as much as there; what stands right at an end of that, by the little that's pushed out.
function TemplateRoad.over(r: any, scale: number): number
	local pushed = if scale < 1 then math.min(1 - scale, 0.1) * (if r.back + r.front > 0.5 * r.spacing then r.spacing else math.max(r.back, r.front)) else 0
	return pushed + math.min(r.out or 0, 0.1 * r.spacing) + 0.01
end
-- Where one that's to stand at a road's very ends as well (r.ends) stands, wholly on it, for s along it.
function TemplateRoad.keep(r: any, s: number, len: number, closed: boolean?): number
	return if r.ends and not closed then math.clamp(s, r.back, math.max(len - r.front, r.back)) else s
end
-- How repeat r of a template goes along `len` studs of road: how many times, the first how far along, how far apart, and how far past its ends it may reach.
function TemplateRoad.spaced(r: any, len: number, closed: boolean?): (number, number, number, number)
	local count, scale = TemplateRoad.fit(r.spacing, len, closed)
	local spacing, phase = r.spacing, r.phase
	-- (one of several as far apart from each other: by themselves, if the template's length would have them much nearer to each other, or further)
	if (r.inner or r.follows) and math.abs(len / (math.max(1, math.round(len / spacing)) * spacing) - 1) > 0.08 then
		if r.follows then
			return 0, 0, 0, 0
		end
		spacing /= r.inner
		phase %= spacing
		count, scale = TemplateRoad.fit(spacing, len, closed)
	end
	return if r.ends and not closed then count + 1 else count, phase * scale, spacing * scale, TemplateRoad.over(r, scale)
end

-- The pieces of strip s that's several in a row (see TemplateAnalysis' splitUp), `length` the template's, along `len` studs of road, stretched a little so
-- that a whole number of templates fits: fn(piece, a, b) for each, from a to b along it.
function TemplateRoad.pieces(s: any, length: number, len: number, closed: boolean, fn: (any, number, number) -> ())
	local count, scale = TemplateRoad.fit(length, len, closed)
	for k = 0, count - 1 do
		for _, p in s.row do
			local a, b = math.max((k * length + p.from) * scale, 0), math.min((k * length + p.to) * scale, len)
			if b - a > 0.02 then
				fn(p, a, b)
			end
		end
	end
end

-- What template tpl's parts are where it meets other roads (kept as tpl.profile): its deck (the road surface: the
-- strips level with its main one, the widest near the path's height (one under the path preferred), in its look)
-- from dLo to dHi across, halfW (its edge, as far out as the deck reaches either way: roads meet it there), top (the
-- deck's top, above the path) and thick (its depth); each strip's and repeat's place across it, zone[u] = "deck",
-- "verge" (wholly beyond the deck, side[u] = 1 its right, -1 its left), "edge" (on the deck by its edge on that side:
-- an edge line, a rail) or "core" (in its middle: lines, medians, barriers); patches (spans across of the deck under
-- its middle's raised parts that no deck part covers, filled where those open); verge[side] (that side's verge as a
-- template for emitBarrier, to lay round a junction's corner: x out from the deck's edge, y up from its top) and
-- vergeW[side] (its width); sure[side] (how far out its deck reaches on that side all along: less than halfW where the template's pivot isn't in the middle
-- of it, or it's wider in places); symmetric (whether it looks the same run either way). Nil if it has no deck.
function TemplateRoad.profile(tpl: any): any
	local function width(s: any): number
		return s.hi - s.lo
	end
	local function holds(s: any): boolean
		return s.lo <= 1e-3 and s.hi >= -1e-3
	end
	local main: any = nil
	for _, s in tpl.strips do
		if not s.under and s.top >= -0.5 and s.top <= 0.5 then
			if not main or (holds(s) and not holds(main)) or (holds(s) == holds(main) and width(s) > width(main)) then
				main = s
			end
		end
	end
	if not main then
		for _, s in tpl.strips do
			if not s.under and (not main or width(s) > width(main)) then
				main = s
			end
		end
	end
	if not main then
		return nil
	end
	local base = main.base
	local deck, spans = {}, {}
	local dLo, dHi = main.lo, main.hi
	for _, s in tpl.strips do
		local p = s.base
		if s == main or (not s.under and math.abs(s.top - main.top) <= 0.05 and p.Material == base.Material
			and p.MaterialVariant == base.MaterialVariant and p.Color == base.Color and p.Transparency == base.Transparency)
		then
			deck[s] = true
			table.insert(spans, { s.lo, s.hi })
			dLo, dHi = math.min(dLo, s.lo), math.max(dHi, s.hi)
		end
	end
	local halfW = math.max(-dLo, dHi)
	if halfW < 0.5 then
		return nil
	end
	-- (at each place along it where one of several pieces in a row begins or ends, just past that)
	local sure = { [1] = dHi, [-1] = dLo }
	for _, s in tpl.strips do
		for _, one in if deck[s] and s.row then s.row else {} do
			for _, z in { one.from + 0.05, one.to + 0.05 } do
				z %= tpl.length
				local lo, hi = math.huge, -math.huge
				for d in deck do
					for _, p in d.row or { d } do
						if not p.from or (p.from <= z and p.to >= z) then
							lo, hi = math.min(lo, p.lo), math.max(hi, p.hi)
						end
					end
				end
				-- (a joint between two of them is none of it)
				if hi > lo then
					sure[1], sure[-1] = math.min(sure[1], hi), math.max(sure[-1], lo)
				end
			end
		end
	end
	local zone, sideOf = {}, {}
	local inset = halfW - math.max(3, 0.35 * halfW)
	for _, list in { tpl.strips, tpl.repeats } do
		for _, u in list do
			local x = (u.lo + u.hi) / 2
			if deck[u] then
				zone[u], sideOf[u] = "deck", 0
			elseif u.hi <= dLo + 0.05 then
				zone[u], sideOf[u] = "verge", -1
			elseif u.lo >= dHi - 0.05 then
				zone[u], sideOf[u] = "verge", 1
			elseif x >= inset or u.hi > dHi + 0.05 then
				zone[u], sideOf[u] = "edge", 1
			elseif -x >= inset or u.lo < dLo - 0.05 then
				zone[u], sideOf[u] = "edge", -1
			else
				zone[u], sideOf[u] = "core", 0
			end
		end
	end
	-- the deck under the middle's raised parts (a median, a barrier between two roadways), where no deck part is
	table.sort(spans, function(a: any, b: any): boolean
		return a[1] < b[1]
	end)
	local bare: { any } = {}
	for _, s in tpl.strips do
		if zone[s] == "core" and not s.under then
			local at = s.lo
			for _, sp in spans do
				if sp[2] > at and sp[1] < s.hi then
					if sp[1] > at + 0.01 then
						table.insert(bare, { at, sp[1] })
					end
					at = math.max(at, sp[2])
				end
			end
			if s.hi > at + 0.01 then
				table.insert(bare, { at, s.hi })
			end
		end
	end
	table.sort(bare, function(a: any, b: any): boolean
		return a[1] < b[1]
	end)
	local patches: { any } = {}
	for _, b in bare do
		local last = patches[#patches]
		if last and b[1] <= last[2] + 0.01 then
			last[2] = math.max(last[2], b[2])
		else
			table.insert(patches, { b[1], b[2] })
		end
	end
	-- each side's verge, as emitBarrier lays a sidewalk: out from the deck's edge on that side (the far side's mirrored)
	local verge, vergeW = {}, { [1] = 0, [-1] = 0 }
	for _, side in { 1, -1 } do
		local strips, lo, hi = {}, math.huge, -math.huge
		local edge = if side > 0 then dHi else -dLo
		for _, s in tpl.strips do
			if zone[s] == "verge" and sideOf[s] == side then
				local a = if side > 0 then s.lo - edge else -s.hi - edge
				local b = if side > 0 then s.hi - edge else -s.lo - edge
				local c = table.clone(s)
				-- (half a level step up: laid round a corner its runs' levels are whole steps (see emitBarrier), so none lies
				-- in one plane with a Generated sidewalk's beside it)
				c.x, c.lo, c.hi, c.y, c.under = (a + b) / 2, a, b, s.y - main.top + 0.0025, nil
				table.insert(strips, c)
				lo, hi = math.min(lo, a), math.max(hi, b)
			end
		end
		if #strips > 0 then
			verge[side] = {
				strips = strips, repeats = {}, lo = lo, hi = hi, width = hi - lo, length = tpl.length, pullBack = Tuning.LEVEL_STEP,
			}
			vergeW[side] = hi
		end
	end
	-- (the same run either way: each part off the middle has its mirror image across it)
	local tally = {}
	for _, list in { tpl.strips, tpl.repeats } do
		for _, u in list do
			local x = (u.lo + u.hi) / 2
			if math.abs(x) > 0.01 then
				local p = u.base
				local key = string.format("%.2f|%.2f|%.2f|%s|%s", math.abs(x), u.top or 0, u.hi - u.lo, p.Name,
					if p:IsA("BasePart") then tostring(p.Material) .. tostring(p.Color) else p.ClassName)
				tally[key] = (tally[key] or 0) + (if x > 0 then 1 else -1)
			end
		end
	end
	local symmetric = true
	for _, n in tally do
		symmetric = symmetric and n == 0
	end
	local h = if main.yAxis == 1 then main.size.X elseif main.yAxis == 2 then main.size.Y elseif main.yAxis == 3
		then main.size.Z else nil
	return {
		main = main, deck = deck, dLo = dLo, dHi = dHi, halfW = halfW, top = main.top, thick = h or 1, zone = zone,
		side = sideOf, patches = patches, verge = verge, vergeW = vergeW, sure = sure, symmetric = symmetric,
	}
end

-- The template in force (S.Template, S.TemplateAxis), analyzed (see TemplateAnalysis), its profile as tpl.profile; in a
-- batch, each template analyzed once. (Built mirrored, see Mirror: a copy mirrored across its length first, so it comes
-- out as it was made.)
function TemplateRoad.analyze(): any
	local model: any, axis: any = currentTemplate()
	local kept = TemplateRoad.kept
	local slot = if Mirror.active then "mirrored" else "plain"
	local hit = kept and kept[model] and kept[model][slot]
	if hit and hit.axis == axis then
		return hit.tpl
	end
	local source = model
	if Mirror.active then
		source = Mirror.across(model, (frameOf(model, axis, true)))
		if not source then
			error("Template '" .. model.Name .. "' has Archivable turned off.", 0)
		end
	end
	local tpl = analyzeRoad(source, axis)
	tpl.profile = TemplateRoad.profile(tpl)
	if kept then
		kept[model] = kept[model] or {}
		kept[model][slot] = { axis = axis, tpl = tpl }
	end
	return tpl
end

-- fn(...), each template analyzed once for all of it (a build rebuilding many roads); returns what fn does.
function TemplateRoad.batch(fn: any, ...): ...any
	if TemplateRoad.kept then
		return fn(...)
	end
	TemplateRoad.kept = {}
	return Config.during(function()
		TemplateRoad.kept = nil
	end, fn, ...)
end

-- Lays template strip s along polyline poly (from offsetPath), one piece per run (tiles of tileLen if tiled),
-- each reaching down by the lift at its ends when it is a block.
local function layOverlay(parent: any, s: any, poly: any, lift: any, closed: boolean, tileLen: number): number
	local m, made = #poly, 0
	local h = if s.yAxis == 1 then s.size.X elseif s.yAxis == 2 then s.size.Y else s.size.Z
	eachRun(poly, closed, s.hi - s.lo, function(i: number, runs: number, a: any, b: any)
		local extra: number = if s.thicken then math.max(lift[i], lift[i % m + 1]) else 0
		local len = (b - a).Magnitude
		local d = (b - a) / len
		local r, u = frameFor(d)
		local pieces = if s.tile then math.max(1, math.round(len / tileLen)) else 1
		local pieceLen = len / pieces
		s.base.Size = withLength(if extra > 0 then withLength(s.size, s.yAxis, h + extra) else s.size, s.axis, pieceLen)
		local up = s.y + levelOf(i, runs, closed) * 0.005 - extra / 2
		for k = 0, pieces - 1 do
			local p = s.base:Clone()
			p.CFrame = CFrame.fromMatrix(a + d * (pieceLen * (k + 0.5)) + u * up, r, u, -d) * s.rot
			p.Parent = parent
		end
		made += pieces
	end)
	return made
end

local function buildFromTemplate(pd: any, tpl: any): (any, any)
	local segs, closed = pd.segs, pd.closed
	local n, segCount = #pd.path, #segs
	local model = Instance.new("Model")
	model.Name = "Road"
	local stats = { strip = 0, rep = 0 }

	local tans = table.create(n, 0)
	for v, phi in pd.turn do
		tans[v] = math.clamp(math.tan(phi / 2), -4, 4)
	end

	-- overlays follow the steps of the strip under them along their own line, on roads that climb while turning
	local function overlayPath(o)
		local b = o.under
		for i, sg in segs do
			local t0, t1 = tans[i], tans[i % n + 1]
			sg.e0 = math.max(b.lo * t0, b.hi * t0) / sg.flat
			sg.e1 = math.max(b.lo * t1, b.hi * t1) / sg.flat
		end
		return offsetPath(pd.path, segs, closed, {}, o.x, math.max(-b.lo, b.hi), o.hi - o.lo)
	end
	local laid = {}
	for _, s in tpl.strips do
		if s.under then
			local poly, lift, adjusted = overlayPath(s)
			if adjusted then
				laid[s] = true
				stats.strip += layOverlay(model, s, poly, lift, closed, tpl.length)
			end
		end
	end

	local level = TemplateRoad.levels(pd)

	for i, sg in segs do
		local t0, t1 = tans[i], tans[i % n + 1]
		local raise = level[i] * Tuning.LEVEL_STEP
		sg.raise = raise
		local frame = CFrame.fromMatrix(sg.a, sg.r, sg.u, -sg.d)
		for _, s in tpl.strips do
			if laid[s] or s.row then
				continue
			end
			-- per-strip miter: the strip's edge on the outside of the turn lands exactly on the bisector
			local e0 = math.max(s.lo * t0, s.hi * t0) / sg.flat
			local e1 = math.max(s.lo * t1, s.hi * t1) / sg.flat
			local len = sg.len + e0 + e1
			if len > 0.05 then
				local pieces = if s.tile then math.max(1, math.round(len / tpl.length)) else 1
				local pieceLen = len / pieces
				s.base.Size = withLength(s.size, s.axis, pieceLen)
				for k = 0, pieces - 1 do
					local p = s.base:Clone()
					p.CFrame = frame * CFrame.new(s.x, s.y + raise, e0 - pieceLen * (k + 0.5)) * s.rot
					p.Parent = model
				end
				stats.strip += pieces
			end
		end
	end

	local csegm = table.create(segCount + 1, 0)
	for i, sg in segs do
		csegm[i + 1] = csegm[i] + sg.len
	end
	local total = csegm[segCount + 1]
	-- Piece p of a strip of several, from a to b along the road, cut at its bends as a strip is: on the outside of a turn it runs on to the bisector. i:
	-- the segment the last one began on; returns that this one does.
	local function layPiece(p: any, a: number, b: number, i: number): number
		while i > 1 and csegm[i] > a do
			i -= 1
		end
		while i < segCount and csegm[i + 1] <= a + 1e-3 do
			i += 1
		end
		for k = i, segCount do
			local sg = segs[k]
			if csegm[k] >= b - 1e-3 then
				break
			end
			local t0, t1 = tans[k], tans[k % n + 1]
			local from = csegm[k] - math.max(p.lo * t0, p.hi * t0) / sg.flat
			local to = csegm[k + 1] + math.max(p.lo * t1, p.hi * t1) / sg.flat
			from = if a > csegm[k] + 1e-3 then math.max(from, a) else from
			to = if b < csegm[k + 1] - 1e-3 then math.min(to, b) else to
			if to - from > 0.02 then
				p.base.Size = withLength(p.size, p.axis, to - from)
				local c = p.base:Clone()
				c.CFrame = CFrame.fromMatrix(sg.a, sg.r, sg.u, -sg.d) * CFrame.new(p.x, p.y + sg.raise, csegm[k] - (from + to) / 2) * p.rot
				c.Parent = model
				stats.strip += 1
			end
		end
		return i
	end
	for _, s in tpl.strips do
		if s.row then
			local at = 1
			TemplateRoad.pieces(s, tpl.length, total, closed, function(p: any, a: number, b: number)
				at = layPiece(p, a, b, at)
			end)
		end
	end
	local function frameAt(s)
		local lo, hi = 1, segCount
		while lo < hi do
			local mid = (lo + hi + 1) // 2
			if csegm[mid] <= s then
				lo = mid
			else
				hi = mid - 1
			end
		end
		local sg = segs[lo]
		return CFrame.fromMatrix(sg.a + sg.d * (s - csegm[lo]), sg.r, sg.u, -sg.d)
	end

	for _, r in tpl.repeats do
		-- (stretched slightly, so that a whole number of repeats fits the road)
		local count, phase, spacing, over = TemplateRoad.spaced(r, total, closed)
		-- lying overlays (dashes) are laid along their line like markings where the road climbs while turning or
		-- changes grade, so they follow the steps and crests between pieces
		local lineLen, piece
		if r.under then
			local poly, lift, adjusted, chordDip = overlayPath(r)
			local function grade(i)
				local v = poly[i + 1] - poly[i]
				return v.Y / math.max(Vector3.new(v.X, 0, v.Z).Magnitude, 1e-3)
			end
			for i = 2, #poly - 1 do
				adjusted = adjusted or math.abs(grade(i) - grade(i - 1)) > 1e-3
			end
			if adjusted then
				lineLen, piece = walker(poly, closed, lift, chordDip)
			end
		end
		local h = if not piece then 0 elseif r.yAxis == 1 then r.size.X elseif r.yAxis == 2 then r.size.Y else r.size.Z
		for k = 0, count - 1 do
			local s = TemplateRoad.keep(r, phase + k * spacing, total, closed)
			if closed or (s - r.back >= -over and s + r.front <= total + over) then
				local c = r.base:Clone()
				if piece then
					local at = s * lineLen / total
					local a, b, reach = piece(at - r.back, at + r.front)
					local len = (b - a).Magnitude
					local d = (b - a) / len
					local right, u = frameFor(d)
					c.Size = withLength(withLength(r.size, r.yAxis, h + reach), r.axis, len)
					c.CFrame = CFrame.fromMatrix((a + b) / 2 + u * (r.y - reach / 2), right, u, -d) * r.rot
				else
					local cf = frameAt(s) * CFrame.new(r.x, r.y, 0) * r.rot
					if r.isModel then
						c:PivotTo(cf)
					else
						c.CFrame = cf
					end
				end
				c.Parent = model
				stats.rep += r.partCount
			end
		end
	end

	stats.total = stats.strip + stats.rep
	return model, stats
end

return {
	TemplateRoad = TemplateRoad,
	buildFromTemplate = buildFromTemplate,
}
