--[[
	Driveways: Driveway entrances: stretches of a Generated road's sidewalk, each from a point A to a point B along it, made into a
	way in for cars (Sidewalks tab, see DrivewayTab). A road keeps its own (rec.driveways, a list of { a, b: where on its
	centerline it runs from and to, out: the way out to its side, set: its own settings, Config.DRIVEWAY.KEYS; e, for one on the
	sidewalk round the cul-de-sac at an end of it, "start" or "finish": a and b then lie on that circle's, see CulDeSac }), so each
	stays where it is however the road is built again. placed finds them along the road about to be built; open fits each in between the
	sidewalk's other openings (an intersection, a level crossing, another driveway) and opens for it what stands along that side:
	the sidewalk, an edge barrier, parking stalls, posts and curbs beside bike, bus and HOV lanes, the edge line as it's set; lay
	builds it there; explain says why any couldn't be. selected: those among what's selected; onCurb: where along a road's
	sidewalk something clicked lies.
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local Barrier = require(script.Parent.Barrier)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Emit = require(script.Parent.Emit)
local RoadData = require(script.Parent.RoadData)

local DRIVEWAY = Config.DRIVEWAY
local DEFAULTS = Config.DEFAULTS
local S = Config.S
local Tuning = Config.Tuning
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local emitBarrier = Barrier.emitBarrier
local emitTriangle = Emit.emitTriangle
local emitSlab = Emit.emitSlab
local sectionPoint = Emit.sectionPoint
local twistedJoints = Emit.twistedJoints

local Driveways: any = {}
-- how many have been placed since Studio opened, for the tutorial
Driveways.count = 0

-- the Model each is built as, inside its road's, and its attribute saying which of the road's it is
local NAME, ATTR = "Driveway", "DrivewayIndex"
Driveways.NAME, Driveways.ATTR = NAME, ATTR
-- the narrowest one, and the least its sides narrow to beside another opening (studs); how far off its road's middle one may lie
-- and still be on it (a road whose points were moved); how high a strip's first run stands over where it's laid (see
-- emitBarrier's levels), so what's laid apart from it lies flush with it
local LEAST, SIDE, OFF, LEVEL = 2, 1, 20, 0.005
-- how much of the sidewalk stays whole by an end another road carries on from, to meet that one's (studs)
local JOINT = 2
-- how far apart a road's edge is looked at to measure it (studs)
local STEP = 0.25
-- how many pieces an Open one's curb turns in at the least, where it isn't a cylinder (more: as Corner Segments says)
local ROUND = 4
Driveways.LEAST = LEAST

-- why one wasn't built, and the order they're told of in
local ORDER = { "room", "tunnel", "bridge", "walk", "circle", "gone", "style", "texture" }
local WHY = {
	gone = "the road doesn't run past there any more",
	walk = "the road has no sidewalk on that side",
	circle = "the cul-de-sac it was on isn't there any more",
	room = "there's no room between the openings in the sidewalk there (an intersection, a ramp, a level crossing, another driveway)",
	tunnel = "it's in a tunnel there, with a wall behind the sidewalk",
	bridge = "the bridge's trusses, arches or cables stand beside the road there",
	style = "only Generated roads have them",
	texture = "a road with texture markings has none (Markings As: Parts)",
}

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end

-- Settings of its own: what `set` has for each of its settings (each what it may be), or the default.
function Driveways.settings(set: any): any
	local out = {}
	for _, k in DRIVEWAY.KEYS do
		local v = set and set[k]
		v = if Config.fits(k, v) then v else DEFAULTS[k]
		out[k] = if type(v) == "table" then table.clone(v) else v
	end
	return out
end

-- Where point q (as high as the road there) lies along centerline hp: the distance, its piece, and how far off in plan; nearest on
-- its own level, where a road passes over itself.
local function along(hp: any, q: any): (number, any, number)
	local best, s, seg, off = math.huge, 0, hp.segs[1], math.huge
	for i, sg in hp.segs do
		local d = flat(sg.d)
		local len2 = d:Dot(d)
		if len2 > 1e-12 then
			local t = math.clamp(flat(q - sg.a):Dot(d) / len2, 0, sg.len)
			local foot = sg.a + sg.d * t
			local far = flat(q - foot).Magnitude
			local far2 = far + 4 * math.max(math.abs(q.Y - foot.Y) - Tuning.LEVEL_GAP, 0)
			if far2 < best then
				best, s, seg, off = far2, hp.cum[i] + t, sg, far
			end
		end
	end
	return s, seg, off
end

-- Where point q lies along road ctx, as its path's project has it ({ s, lateral, dist, foot }): where that passes over itself, on q's
-- own level.
function Driveways.spot(ctx: any, q: any): any
	local hp = ctx.hp
	local at = hp.project(q)
	if math.abs(at.foot.Y - q.Y) <= Tuning.LEVEL_GAP then
		return at
	end
	local s, seg, off = along(hp, q)
	local p = hp.point(s)
	return { s = s, lateral = flat(q - p):Dot(flat(seg.r).Unit), dist = off, foot = p }
end

-- How high road ctx's surface runs on out at spot `at` of it (see spot): level across, or as it leans there.
local function surfaceAt(ctx: any, at: any): number
	local _, sg, _, t = ctx.hp.point(at.s)
	local lean = if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * t / math.max(sg.len, 1e-9) else 0
	return at.foot.Y + lean * at.lateral
end

-- How long road ctx's edge on `side` is from s0 on to s1 along the road, or to where it's nearest to `most` long, and where that is:
-- round a curve it's longer or shorter than the road's middle is.
local function edgeFrom(ctx: any, side: number, s0: number, s1: number, most: number?): (number, number)
	local hp = ctx.hp
	local way = if s1 < s0 then -1 else 1
	local long, s, last = 0, s0, nil :: any
	while true do
		local p, sg = hp.point(if hp.closed then s % hp.total else s)
		local q = p + flat(sg.r).Unit * (side * ctx.W / 2)
		-- (at a bend's corners it runs on a little on the outside, and turns back on the inside)
		local step = if last then flat(q - last):Dot(flat(sg.d).Unit) * way else 0
		if most and long + step >= most then
			if long > most / 3 and most - long < long + step - most then
				return long, s - way * STEP
			end
			return long + step, s
		end
		long += step
		last = q
		if math.abs(s1 - s) < 1e-6 then
			return math.max(long, 0), s
		end
		s += way * math.min(STEP, math.abs(s1 - s))
	end
end

-- A driveway along road ctx (its context) from s0 to s1 on `side` (1: its right, -1: its left), with settings `set`, as a road
-- keeps it.
function Driveways.new(ctx: any, s0: number, s1: number, side: number, set: any): any
	local a, sg = ctx.hp.point(s0)
	local b = ctx.hp.point(s1)
	local out = flat(sg.r).Unit * side
	return {
		a = { a.X, a.Y, a.Z }, b = { b.X, b.Y, b.Z }, out = { out.X, out.Z }, set = Driveways.settings(set),
	}
end

local function pointOf(p: any): any
	if type(p) ~= "table" or not (tonumber(p[1]) and tonumber(p[2]) and tonumber(p[3])) then
		return nil
	end
	return Vector3.new(p[1], p[2], p[3])
end

-- Where from and to driveway d of a road lies along it (ctx: its context), and its side; nil where the road isn't there any
-- more. Round a loop, the shorter way between its two ends (to past the loop's length where that runs over its start).
function Driveways.at(ctx: any, d: any): (number?, number?, number?)
	local a, b = pointOf(d.a), pointOf(d.b)
	if not a or not b or type(d.out) ~= "table" then
		return nil, nil, nil
	end
	local hp = ctx.hp
	local s0, sg, off0 = along(hp, a)
	local s1, _, off1 = along(hp, b)
	if math.max(off0, off1) > OFF then
		return nil, nil, nil
	end
	local side = if (tonumber(d.out[1]) or 0) * sg.r.X + (tonumber(d.out[2]) or 0) * sg.r.Z >= 0 then 1 else -1
	local lo, hi = math.min(s0, s1), math.max(s0, s1)
	if hp.closed and hi - lo > hp.total / 2 then
		lo, hi = hi, lo + hp.total
	end
	return lo, hi, side
end

-- Where road ctx's driveways on `side` are, as its record has them: a list of { from, to } along it (what stands beside a road keeps
-- clear of them).
function Driveways.taken(ctx: any, side: number): { any }
	local out = {}
	for _, d in if ctx.sidewalk[side] then ctx.rec.driveways or {} else {} do
		local lo, hi, by = Driveways.at(ctx, d)
		if lo and hi and by == side and not d.e then
			table.insert(out, { lo, hi })
		end
	end
	return out
end

-- Road rec's driveways, for building it (ctx: its context, nil where it has none): each a range along it for buildGenerated's
-- opts.driveways ({ from, to, side, set, of, long: how long its sides are, along the road's edge, f0, f1: how far along the road
-- that is before and after it }), and a list of what's to be said of each (of: { index, built, why, short }, see open, explain).
function Driveways.placed(rec: any, ctx: any): ({ any }, { any })
	local ranges, said = {}, {}
	local none = if (rec.settings.Style or DEFAULTS.Style) ~= "Generated" then "style" elseif not ctx then "texture" else nil
	for i, d in rec.driveways or {} do
		-- (those round a cul-de-sac at its end are built with that: see CulDeSac)
		local e = if type(d) == "table" then d.e else nil
		if (rec.culdesac and e ~= rec.culdesac.at) or (not rec.culdesac and e and rec.rounded and rec.rounded[e]) then
			continue
		end
		local of: any = { index = i, built = false, why = none or (if e and not rec.culdesac then "circle" else "gone") }
		table.insert(said, of)
		if not none and type(d) == "table" and (e == nil or rec.culdesac) then
			local lo, hi, side = Driveways.at(ctx, d)
			if lo and hi and side then
				of.why = "room"
				local set = Driveways.settings(d.set)
				local long = math.max(set.DrivewaySides, 0)
				if set.DrivewayStyle == "Open" then
					-- (its curbs turn in no wider than the sidewalk is, and there's none to where that's level with the road)
					local flush = (tonumber(rec.settings.CurbHeight) or DEFAULTS.CurbHeight) < 0.02
					long = if flush then 0 else math.min(long, tonumber(rec.settings.SidewalkWidth) or DEFAULTS.SidewalkWidth)
				end
				local far = 4 * long + 10
				local _, s0 = edgeFrom(ctx, side, lo, if ctx.hp.closed then lo - far else math.max(lo - far, 0), long)
				local _, s1 = edgeFrom(ctx, side, hi, if ctx.hp.closed then hi + far else math.min(hi + far, ctx.hp.total), long)
				table.insert(ranges, {
					lo, hi, "Gap", side = side, set = set, of = of, long = long, f0 = math.max(lo - s0, 0), f1 = math.max(s1 - hi, 0),
				})
			end
		end
	end
	return ranges, said
end

-- Whether distances x and y along a road total long are one (round a loop, a lap apart too).
local function same(x: number, y: number, closed: boolean, total: number): boolean
	local d = x - y
	return math.abs(if closed and total > 0 then (d + total / 2) % total - total / 2 else d) < 1e-2
end

-- Fits opts.driveways (see placed) along a stretch of road total long, and opens it for them: opts with that in it (a copy), and
-- each that's built here: { a, b (the opening), f0, f1 (how far along the road its sides are, before a and after b), long (how
-- long they are at most), lo, hi (all of it), free0, free1 (how far the sidewalk runs on whole before lo and after hi), side, set,
-- of }. on(side): whether there's a sidewalk there. One whose middle lies in another opening isn't built; nearer to one than it
-- needs (or to a road joined on at an end, or to what stands behind the sidewalk, opts.standing: a level crossing's gates and
-- signs, a tunnel's walls, a bridge's trusses, each with its own `why`), its sides are shorter, then the opening is too. Edge
-- barriers open for the driveway itself, and for the sides of a lowered one; no stall lies in front of any of it (parkingGaps:
-- driveway, their lane's surface running on).
function Driveways.open(opts: any, closed: boolean, total: number, on: (number) -> boolean): (any, { any })
	local built = {}
	opts = table.clone(opts)
	local fresh = {}
	local function add(field: string, side: number, range: any)
		if not fresh[field] then
			fresh[field] = {}
			opts[field] = table.clone(opts[field] or {})
		end
		if not fresh[field][side] then
			fresh[field][side] = true
			opts[field][side] = table.clone(opts[field][side] or {})
		end
		table.insert(opts[field][side], range)
	end
	for _, d in opts.driveways do
		local of, side = d.of, d.side
		local lo, hi = d[1], d[2]
		local mid = (lo + hi) / 2
		if of.built or (not closed and (mid < 0 or mid > total)) then
			continue
		elseif not on(side) then
			of.why = "walk"
			continue
		end
		-- the sidewalk it's in, between the openings either side
		local from = if closed then mid - total / 2 elseif opts.linkStart then math.min(JOINT, mid) else 0
		local to = if closed then mid + total / 2 elseif opts.linkFinish then math.max(total - JOINT, mid) else total
		local shut: string? = nil
		for _, field in { "standing", "sidewalkGaps" } do
			for _, r in opts[field] and opts[field][side] or {} do
				for lap = if closed then -1 else 0, if closed then 1 else 0 do
					local g0, g1 = r[1] + lap * total, r[2] + lap * total
					if g0 <= mid and g1 >= mid then
						shut = shut or r.why or "room"
					elseif g1 < mid then
						from = math.max(from, g1)
					elseif g0 > mid then
						to = math.min(to, g0)
					end
				end
			end
		end
		local a, b = math.max(lo, from + math.min(d.f0, SIDE)), math.min(hi, to - math.min(d.f1, SIDE))
		if shut or b - a < LEAST then
			of.why = shut or "room"
			continue
		end
		local f0, f1 = math.min(d.f0, a - from), math.min(d.f1, to - b)
		of.built, of.why, of.short = true, nil, if hi - lo - (b - a) > 0.5 then { a, b } else nil
		local it = { a = a, b = b, f0 = f0, f1 = f1, long = d.long, lo = a - f0, hi = b + f1, side = side, set = d.set, of = of }
		table.insert(built, it)
		add("sidewalkGaps", side, { it.lo, it.hi, "Gap", driveway = true })
		if d.set.DrivewayStyle == "Lowered Sidewalk" then
			add("barrierGaps", side, { it.lo, it.hi, "Gap", driveway = true })
		else
			add("barrierGaps", side, { a, b, "Gap", driveway = true })
		end
		add("parkingGaps", side, { it.lo, it.hi, "Gap", driveway = true })
		if d.set.DrivewayEdgeLine == "Dotted" or d.set.DrivewayEdgeLine == "None" then
			add("lineRanges", side, { a, b, if d.set.DrivewayEdgeLine == "Dotted" then "Dotted" else "Gap" })
		end
	end
	for _, d in built do
		local before, after = if closed then total else d.lo, if closed then total else total - d.hi
		for _, r in opts.sidewalkGaps[d.side] do
			for lap = if closed then -1 else 0, if closed then 1 else 0 do
				local g0, g1 = r[1] + lap * total, r[2] + lap * total
				if g1 <= d.lo + 1e-3 then
					before = math.min(before, d.lo - g1)
				elseif g0 >= d.hi - 1e-3 then
					after = math.min(after, g0 - d.hi)
				end
			end
		end
		d.free0, d.free1 = math.max(before, 0), math.max(after, 0)
	end
	return opts, built
end

-- Whether one of driveways `built` on `side` begins or ends at s along the road.
function Driveways.beside(built: { any }, side: number, s: number?, closed: boolean, total: number): boolean
	for _, d in if s then built else {} do
		if d.side == side and (same(s :: number, d.lo, closed, total) or same(s :: number, d.hi, closed, total)) then
			return true
		end
	end
	return false
end

-- The gaps driveways `built` on `side` leave in what stands between that side's lanes and its edge (posts, curbs).
function Driveways.gaps(built: { any }, side: number): { any }
	local out = {}
	for _, d in built do
		if d.side == side then
			table.insert(out, { d.lo, d.hi, "Gap" })
		end
	end
	return out
end

-- How wide the curb is along a driveway through a sidewalk `wide` wide whose own curb is `curb` wide: some of the sidewalk is left.
function Driveways.curb(curb: number, wide: number): number
	return math.min(curb, math.max(wide - 1, wide / 2))
end
-- How far in from the road a Ramp with settings `set` slopes up, through a sidewalk `wide` wide with a curb `curb` wide along it:
-- `wide` where that's all of it.
function Driveways.depth(set: any, curb: number, wide: number): number
	local deep = tonumber(set.DrivewayDepth) or DEFAULTS.DrivewayDepth
	deep = if deep <= 0 then wide else math.clamp(deep, math.min(curb + 0.5, wide), wide)
	return if wide - deep < 0.25 then wide else deep
end

local function lay(parent: any, d: any, walk: any, road: any, edge: (number, number) -> ({ any }, { number })): number
	local side, style = d.side, d.set.DrivewayStyle
	-- (its own parts' name: a driveway's, or what else is laid as one, a crosswalk's ramp in the curb: see Street)
	local called = d.called or NAME
	local h, w = S.CurbHeight, S.SidewalkWidth
	-- (as deep as the sidewalk, see sidewalkTemplate)
	local bottom = -math.max(S.Thickness - Tuning.LEVEL_STEP, 0.01)
	local cw = Driveways.curb(walk.curb or 0, w)
	local lip = if style == "Open" then 0 else math.clamp(S.DrivewayLip, 0, math.max(h, 0))
	local made = 0
	local model = Instance.new("Model")
	model.Name = called
	if called == NAME then
		model:SetAttribute(ATTR, d.of.index)
	end

	-- a part of it, looking like the driveway's own surface (nil), the sidewalk or its curb
	local function piece(name: string, look: string?, class: string?): any
		local p: any = Instance.new(class or (if S.SidewalksAs == "MeshPart" then "MeshPart" else "Part"))
		p.Name = name
		p.Anchored, p.CanTouch = true, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if look == nil and S.DrivewayLook == "Same As Road" then
			p.Material, p.MaterialVariant, p.Color = road.Material, road.MaterialVariant, road.Color
		elseif look == nil and S.DrivewayLook == "Custom" then
			Materials.paint(p, "DrivewayMaterial")
			p.Color = toColor(S.DrivewayColor)
		elseif look == "Curb" then
			Materials.paint(p, "CurbMaterial")
			p.Color = toColor(S.CurbColor)
		else
			Materials.paint(p, "SidewalkMaterial")
			p.Color = toColor(S.SidewalkColor)
		end
		return p
	end
	-- strips for emitBarrier, across from x0 to x1 out from the road's edge: a block from `low` up to `top`, or a slab `deep` deep
	-- whose top slopes from y0 to y1
	local function block(name: string, look: string?, x0: number, x1: number, top: number, low: number): any
		local p, size = piece(name, look), Vector3.new(x1 - x0, top - low, 1)
		p.Size = size
		return {
			base = p, x = (x0 + x1) / 2, y = (top + low) / 2, rot = CFrame.identity, size = size, axis = 3, yAxis = 2, thicken = true,
			tile = false, lo = x0, hi = x1,
		}
	end
	local function slope(name: string, look: string?, x0: number, y0: number, x1: number, y1: number, deep: number): any
		local run, rise = x1 - x0, y1 - y0
		local long = math.sqrt(run * run + rise * rise)
		local p, size = piece(name, look), Vector3.new(long, deep, 1)
		p.Size = size
		return {
			base = p, x = (x0 + x1) / 2 + rise / long * deep / 2, y = (y0 + y1) / 2 - run / long * deep / 2,
			rot = CFrame.Angles(0, 0, math.atan2(rise, run)), size = size, axis = 3, yAxis = 2, thicken = false, tile = false,
			lo = x0, hi = x1,
		}
	end
	-- (the sidewalk's own strips between x0 and x1: its joints run on across the driveway behind a ramp)
	local function walkBetween(x0: number, x1: number): { any }
		local out = {}
		for _, s in walk.strips do
			local lo, hi = math.max(s.lo, x0), math.min(s.hi, x1)
			if hi - lo > 0.05 and s.rot == CFrame.identity then
				local c = table.clone(s)
				c.size = Vector3.new(hi - lo, s.size.Y, s.size.Z)
				c.base = s.base:Clone()
				c.base.Size = c.size
				c.x, c.lo, c.hi = (lo + hi) / 2, lo, hi
				table.insert(out, c)
			end
		end
		return out
	end
	-- strips laid along the road's edge from s0 to s1, right to both ends
	local function sweep(strips: { any }, s0: number, s1: number)
		local line, lifts = edge(s0, s1)
		if #strips == 0 or #line < 2 then
			return
		end
		local lo, hi = math.huge, -math.huge
		for _, s in strips do
			lo, hi = math.min(lo, s.lo), math.max(hi, s.hi)
		end
		made += emitBarrier(model, {
			strips = strips, repeats = {}, lo = lo, hi = hi, width = hi - lo, length = walk.length, pullBack = 0,
		}, line, lifts, false, side < 0, { flushStart = true, flushFinish = true })
	end

	-- The cross-sections of a stretch of the road's edge, at its ends and wherever it bends in between: { at(x, y): the point x out
	-- from the edge there and y up from it, t: how far along the edge }, from its last point on back with `back`.
	local function sections(line: { any }, back: boolean?): { any }
		local n = #line
		local list, t = {}, 0
		local bent = false
		for k = 2, n - 1 do
			local v = line[n] - line[1]
			local off = line[k] - line[1]
			bent = bent or (off - v * (off:Dot(v) / v:Dot(v))).Magnitude > 0.03
		end
		for i = 1, n do
			local k = if back then n + 1 - i else i
			if (k == 1 or k == n) or bent then
				local p = line[k]
				local before = if k > 1 then (p - line[k - 1]).Unit else nil
				local after = if k < n then (line[k + 1] - p).Unit else nil
				local at: any
				if before and after then
					function at(x: number, y: number): any
						return sectionPoint(p, before, after, side * x, y)
					end
				else
					local r, u, wide = Banking.frame(before or after, p)
					function at(x: number, y: number): any
						return p + r * (side * x * wide) + u * y
					end
				end
				if #list > 0 then
					t += (at(0, 0) - list[#list].at(0, 0)).Magnitude
				end
				table.insert(list, { at = at, t = t })
			end
		end
		return list
	end
	-- the four-sided slab under p0, q0 (across one end of it), p1, q1 (across the other), `deep` deep (see emitSlab)
	local function slab(name: string, look: string?, p0: any, q0: any, p1: any, q1: any, deep: number)
		made += emitSlab(model, function(class: string?): any
			return piece(name, look, class)
		end, p0, q0, p1, q1, deep, name)
	end
	-- One of its sides (e: -1 before it, 1 after it): cuts, the cross-sections of the road's edge there from the opening out (see
	-- sections); long, how long it is; point(t, x, y), the point t along it from the opening, x out and y up; each(t0, t1, fn), fn(ta, tb)
	-- for each straight run of it between t0 and t1; nil where it has none.
	local function sideOf(e: number): any
		local f = if e < 0 then d.f0 else d.f1
		if f < 0.05 then
			return nil
		end
		local line = edge(if e < 0 then d.lo else d.b, if e < 0 then d.a else d.hi)
		if #line < 2 then
			return nil
		end
		local cuts = sections(line, e < 0)
		local s: any = { e = e, f = f, cuts = cuts, long = cuts[#cuts].t }
		function s.point(t: number, x: number, y: number): any
			for k = 2, #cuts do
				local c0, c1 = cuts[k - 1], cuts[k]
				if t <= c1.t or k == #cuts then
					return c0.at(x, y):Lerp(c1.at(x, y), math.clamp((t - c0.t) / math.max(c1.t - c0.t, 1e-6), 0, 1))
				end
			end
			return nil
		end
		function s.each(t0: number, t1: number, fn: (number, number) -> ())
			local last = t0
			for _, c in cuts do
				if c.t > t0 + 0.02 and c.t < t1 - 0.02 then
					fn(last, c.t)
					last = c.t
				end
			end
			if t1 - last > 0.02 then
				fn(last, t1)
			end
		end
		return s
	end

	local top, low = h + LEVEL, lip + LEVEL
	-- the slope along the edge on side s, from the sidewalk's height down to the lip's, between x0 and x1 out from the edge: a
	-- wedge on a block where the edge runs straight there, climbing alike all along, else slabs
	local function fall(s: any, name: string, x0: number, x1: number)
		local near, far = s.cuts[1].at, s.cuts[#s.cuts].at
		local n0, n1, f0, f1 = near(x0, low), near(x1, low), far(x0, low), far(x1, low)
		local across, away = n1 - n0, f0 - n0
		local y = (near(0, 1) - near(0, 0)).Unit
		if #s.cuts > 2 or top - low < 0.02 or (across - (f1 - f0)).Magnitude > 2e-3 or math.abs(across.Unit:Dot(away.Unit)) > 1e-3
			or math.abs(y:Dot(away.Unit)) > 1e-3
		then
			s.each(0, s.long, function(ta: number, tb: number)
				local ya, yb = low + (top - low) * ta / s.long, low + (top - low) * tb / s.long
				slab(name, name, s.point(ta, x0, ya), s.point(ta, x1, ya), s.point(tb, x0, yb), s.point(tb, x1, yb), lip - bottom)
			end)
			return
		end
		local z = away.Unit
		local middle = (n0 + f1) / 2
		for _, c in { { "WedgePart", top - low, (top - low) / 2 }, { false, low - bottom, (bottom - low) / 2 } } do
			local p = piece(name, name, c[1] or nil)
			p.Size = Vector3.new(across.Magnitude, c[2], away.Magnitude)
			p.CFrame = CFrame.fromMatrix(middle + y * c[3], y:Cross(z), y, z)
			p.Parent = model
			made += 1
		end
	end
	-- (whether the road's edge runs straight, leaning alike, along side s and `on` studs past it)
	local function straight(s: any, on: number): boolean
		local line = edge(if s.e < 0 then d.lo - on else d.b, if s.e < 0 then d.a else d.hi + on)
		local n = #line
		if n < 2 or #s.cuts > 2 then
			return false
		end
		local v = (line[n] - line[1]).Unit
		for _, p in line do
			local off = p - line[1]
			if (off - v * off:Dot(v)).Magnitude > 2e-3 then
				return false
			end
		end
		local r0, r1 = Banking.frame(v, line[1]), Banking.frame(v, line[n])
		return r0:Dot(r1) > 1 - 1e-7
	end

	-- (how far it's carried on past the sidewalk)
	local past = math.max(S.DrivewayLength, 0)
	if style == "Open" then
		-- its surface at the road's height right through the sidewalk, and under its rounded curbs; each of those at the sidewalk's
		-- corner, the curb round a middle in the sidewalk's look: cylinders where the road's edge runs straight there and the sidewalk
		-- runs on past them, and is as deep as they are (they reach into it), else a fan of triangles; and the sidewalk filled in
		-- behind it, and beside it where the edge runs longer than the round is wide
		local under = if math.max(d.f0, d.f1) < 0.05 then 0 else d.long
		if under >= 0.05 then
			sweep({ block(called, nil, 0, under, 0, bottom) }, d.lo, d.hi)
		end
		if w + past - under > 0.02 then
			sweep({ block(called, nil, if under >= 0.05 then under else 0, w + past, 0, bottom) }, d.a, d.b)
		end
		for _, e in { -1, 1 } do
			local s = sideOf(e)
			if s then
				local r = math.min(d.long, s.long)
				local deep = h - bottom
				local c = math.min(cw, r)
				local function fill(name: string, t0: number, t1: number, x0: number, x1: number)
					if x1 - x0 > 0.02 then
						s.each(t0, t1, function(ta: number, tb: number)
							slab(name, name, s.point(ta, x0, top), s.point(ta, x1, top), s.point(tb, x0, top), s.point(tb, x1, top), deep)
						end)
					end
				end
				if (if e < 0 then d.free0 else d.free1) > 2 * r - s.f + 0.05 and 2 * r < w + 0.01 and straight(s, r) then
					local near = s.cuts[1].at
					local y, z = (near(0, 1) - near(0, 0)).Unit, (s.cuts[2].at(0, 0) - near(0, 0)).Unit
					local function round(name: string, radius: number, drop: number)
						local p = piece(name, name, "Part")
						p.Shape = Enum.PartType.Cylinder
						p.Size = Vector3.new(deep - 0.01, 2 * radius, 2 * radius)
						p.CFrame = CFrame.fromMatrix(near(r, top) + z * r - y * (drop + (deep - 0.01) / 2), y, z)
						p.Parent = model
						made += 1
					end
					-- (a hair under the sidewalk either side of them, which stands at one of its levels: see emitBarrier)
					round(if cw > 0 then "Curb" else "Sidewalk", r, LEVEL + 0.004)
					if cw > 0 and r - cw > 0.1 then
						round("Sidewalk", r - cw, LEVEL + 0.002)
					end
				else
					local function on(radius: number, f: number): any
						return s.point(r - radius * math.sin(f), r - radius * math.cos(f), top)
					end
					local n = math.max(math.round(S.CornerSegments), ROUND)
					for k = 1, n do
						local f0, f1 = (k - 1) / n * math.pi / 2, k / n * math.pi / 2
						if c > 0 then
							slab("Curb", "Curb", on(r, f0), on(r, f1), on(r - c, f0), on(r - c, f1), deep)
						end
						if r - c > 0.02 then
							made += emitTriangle(model, piece("Sidewalk", "Sidewalk", "WedgePart"), on(0, 0), on(r - c, f0), on(r - c, f1), deep,
								"Sidewalk")
						end
					end
				end
				fill("Curb", 0, c, r, w)
				fill("Sidewalk", c, s.long, r, w)
				fill("Curb", r, s.long, 0, c)
				fill("Sidewalk", r, s.long, c, r)
			end
		end
	elseif style == "Lowered Sidewalk" then
		-- the sidewalk (and its curb) down at its lip's height, sloping down to it either side
		local strips = { block(called, nil, cw, w + past, lip, bottom) }
		if cw > 0 then
			table.insert(strips, block("Curb", "Curb", 0, cw, lip, bottom))
		end
		sweep(strips, d.a, d.b)
		for _, e in { -1, 1 } do
			local s = sideOf(e)
			if s then
				if cw > 0 then
					fall(s, "Curb", 0, cw)
				end
				fall(s, "Sidewalk", cw, w)
			end
		end
	else
		-- a slope from its lip up to the sidewalk's height, `deep` studs in from the road, between sloping sides (a triangle each,
		-- and a level one filling in behind it), the sidewalk level behind it; the curb running down to the lip and on along it
		local deep = Driveways.depth(S, cw, w)
		local thick, sloped = lip - bottom, deep - cw > 0.05
		local strips = {}
		if cw > 0 then
			table.insert(strips, block("Curb", "Curb", 0, cw, lip, bottom))
		end
		if past > 0.02 then
			table.insert(strips, block(called, nil, w, w + past, h, bottom))
		end
		if sloped then
			-- (where the road climbs round a bend there, in slabs that meet at it, as the sidewalk behind it does)
			local line = edge(d.a, d.b)
			local dirs = {}
			for k = 2, #line do
				dirs[k - 1] = (line[k] - line[k - 1]).Unit
			end
			if next(twistedJoints(dirs, false, deep, line)) then
				local cuts = sections(line)
				for k = 2, #cuts do
					local c0, c1 = cuts[k - 1].at, cuts[k].at
					slab(called, nil, c0(cw, low), c0(deep, top), c1(cw, low), c1(deep, top), thick)
				end
			else
				table.insert(strips, slope(called, nil, cw, lip, deep, h, thick))
			end
		end
		sweep(strips, d.a, d.b)
		if deep < w then
			sweep(walkBetween(deep, w), d.lo, d.hi)
		end
		for _, e in { -1, 1 } do
			local s = sideOf(e)
			if s then
				if cw > 0 then
					s.each(0, s.long, function(ta: number, tb: number)
						local ya, yb = low + (top - low) * ta / s.long, low + (top - low) * tb / s.long
						slab("Curb", "Curb", s.point(ta, 0, ya), s.point(ta, cw, ya), s.point(tb, 0, yb), s.point(tb, cw, yb), thick)
					end)
				end
				if sloped then
					local slope3, level3 = piece(called, nil, "WedgePart"), piece("Sidewalk", "Sidewalk", "WedgePart")
					s.each(0, s.long, function(ta: number, tb: number)
						-- (how far out the slope reaches the sidewalk's height there, less and less from the opening on)
						local fa, fb = ta / s.long, tb / s.long
						local xa, xb = deep + (cw - deep) * fa, deep + (cw - deep) * fb
						local a0, a1 = s.point(ta, cw, low + (top - low) * fa), s.point(ta, xa, top)
						local b0, b1 = s.point(tb, cw, low + (top - low) * fb), s.point(tb, xb, top)
						made += emitTriangle(model, slope3, a0, a1, b0, thick, called)
						if xb - cw > 0.02 then
							made += emitTriangle(model, slope3, a1, b1, b0, thick, called)
						end
						local a2, b2 = s.point(ta, deep, top), s.point(tb, deep, top)
						if deep - xa > 0.02 then
							made += emitTriangle(model, level3, a1, a2, b2, h - bottom, "Sidewalk")
						end
						made += emitTriangle(model, level3, a1, b2, b1, h - bottom, "Sidewalk")
					end)
				end
			end
		end
	end
	model.Parent = parent
	return made
end

-- Builds driveway d (one of open's) into parent, a Model of its own (called d.called, if given, and its parts so too: not a
-- driveway, something laid as one is): walk, the sidewalk's template (see sidewalkTemplate), road, a
-- part in the road's look, edge(s0, s1): the road's edge there from s0 to s1 along it, as points and how far each must reach
-- down (see buildGenerated's along). The road's settings are in force. Returns its part count.
function Driveways.lay(parent: any, d: any, walk: any, road: any, edge: (number, number) -> ({ any }, { number })): number
	local set = table.clone(S)
	for k, v in d.set do
		set[k] = v
	end
	return RoadData.withSettings(set, function(): number
		return lay(parent, d, walk, road, edge)
	end)
end

-- What to say of the driveways of the roads just built (built: as buildNetwork gives them) that weren't, or came out narrower than
-- they were placed; "" where all are as placed. id: the road the build was for.
function Driveways.explain(built: { any }, id: string): string
	local text = ""
	for _, own in { true, false } do
		local count: { [string]: number }, narrow = {}, 0
		for _, b in built do
			if (b.rec.id == id) == own then
				for _, of in b.stats and b.stats.driveways or {} do
					if not of.built then
						count[of.why] = (count[of.why] or 0) + 1
					elseif of.short then
						narrow += 1
					end
				end
			end
		end
		local on = if own then "" else " on a road it meets"
		for _, why in ORDER do
			local n = count[why]
			if n then
				text ..= string.format(" %d driveway%s%s left out: %s.", n, if n == 1 then "" else "s", on, WHY[why])
			end
		end
		if narrow > 0 then
			text ..= string.format(" %d driveway%s%s made narrower, to fit beside an opening in the sidewalk.", narrow,
				if narrow == 1 then "" else "s", on)
		end
	end
	return text
end

-- How driveway `index` of the road built first in `built` came out: why it wasn't built (nil: it was), and where along the road it
-- runs from and to where that's narrower than it was placed.
function Driveways.outcome(built: { any }, index: number): (string?, { number }?)
	for _, of in built[1] and built[1].stats.driveways or {} do
		if of.index == index then
			return if of.built then nil else WHY[of.why] or of.why, of.short
		end
	end
	return WHY.gone, nil
end

-- Whether driveways d and e, two roads' that lay in one place, lie over each other: on the same side, either's middle in the other,
-- and as high as roads in one place may lie apart (see Connect.takeOver).
local function over(d: any, e: any): boolean
	local a, b, c, f = pointOf(d.a), pointOf(d.b), pointOf(e.a), pointOf(e.b)
	if not (a and b and c and f) or type(d.out) ~= "table" or type(e.out) ~= "table" then
		return false
	end
	local off = (a + b) / 2 - (c + f) / 2
	return (tonumber(d.out[1]) or 0) * (tonumber(e.out[1]) or 0) + (tonumber(d.out[2]) or 0) * (tonumber(e.out[2]) or 0) > 0.5
		and math.abs(off.Y) < 4.5 and flat(off).Magnitude < math.max(flat(b - a).Magnitude, flat(f - c).Magnitude) / 2
end

-- A road's driveways `list` once its points `from` lie at `to` (one for one; line: all it has now): with all of them moved or turned
-- alike, they go along; else each stays where it is as long as the road still passes there, or goes with the points either side of it.
function Driveways.carry(list: any, from: { any }, to: { any }, line: { any }): any
	if type(list) ~= "table" or #from < 2 or #from ~= #to then
		return list
	end
	-- (how what lies between points i and j goes along with them: turned as they are, no longer or shorter)
	local function turn(i: number, j: number): any
		local a, b = from[j] - from[i], to[j] - to[i]
		return CFrame.Angles(0, math.atan2(-b.Z, b.X) - math.atan2(-a.Z, a.X), 0)
	end
	-- (the nearest piece of pts to q in plan: how far off, which, and how far along it)
	local function nearest(pts: { any }, q: any): (number, number, number)
		local best, k, f = math.huge, 1, 0
		for i = 2, #pts do
			local v = flat(pts[i] - pts[i - 1])
			local t = math.clamp(flat(q - pts[i - 1]):Dot(v) / math.max(v:Dot(v), 1e-6), 0, 1)
			local off = flat(q - pts[i - 1]:Lerp(pts[i], t)).Magnitude
			if off < best then
				best, k, f = off, i - 1, t
			end
		end
		return best, k, f
	end
	local last = 2
	for i, p in from do
		last = if flat(p - from[1]).Magnitude > flat(from[last] - from[1]).Magnitude then i else last
	end
	local whole = CFrame.new(to[1]) * turn(1, last) * CFrame.new(-from[1])
	for i, p in from do
		if (whole * p - to[i]).Magnitude > 0.15 then
			whole = nil
			break
		end
	end
	local out = {}
	for i, d in list do
		local a, b = if type(d) == "table" then pointOf(d.a) else nil, if type(d) == "table" then pointOf(d.b) else nil
		out[i] = d
		if a and b and type(d.out) == "table" then
			local by = whole
			if not by then
				local q = (a + b) / 2
				local off, k, f = nearest(from, q)
				if (nearest(line, q)) > off + 6 then
					by = CFrame.new(to[k]:Lerp(to[k + 1], f)) * turn(k, k + 1) * CFrame.new(-from[k]:Lerp(from[k + 1], f))
				end
			end
			if by then
				local p, q = by * a, by * b
				local way = by:VectorToWorldSpace(Vector3.new(tonumber(d.out[1]) or 0, 0, tonumber(d.out[2]) or 0))
				local copy = table.clone(d)
				copy.a, copy.b, copy.out = { p.X, p.Y, p.Z }, { q.X, q.Y, q.Z }, { way.X, way.Z }
				out[i] = copy
			end
		end
	end
	return out
end

-- A road's driveways (x) and those of one taken into it (y) that lie apart from them, as one list: nil where neither has any.
function Driveways.both(x: any, y: any): any
	if not (type(x) == "table" and #x > 0) then
		return y
	elseif not (type(y) == "table" and #y > 0) then
		return x
	end
	local out = table.clone(x)
	for _, d in y do
		local on = false
		for _, e in x do
			on = on or type(d) == "table" and type(e) == "table" and over(d, e)
		end
		if not on then
			table.insert(out, d)
		end
	end
	return out
end

-- The driveways among objects (a selection), by road: a list of { rec (the road's record), which ({ [index in rec.driveways] =
-- true }) }: those any part of which is picked, and every one along a road whose Model is picked itself (not just some part of it).
function Driveways.selected(objects: { any }): { any }
	local list, byModel, recs = {}, {}, nil :: any
	for _, o in objects do
		local m, index = o, nil
		while m and m ~= workspace and not (m:IsA("Model") and m:GetAttribute(RoadData.ID_ATTR)) do
			index = index or (if m.Name == NAME then m:GetAttribute(ATTR) else nil)
			m = m.Parent
		end
		if m and m ~= workspace and (index or o == m) then
			if not recs then
				recs = {}
				for _, rec in RoadData.storedRoads() do
					recs[rec.model] = rec
				end
			end
			local rec = recs[m]
			local count = if rec and rec.driveways then #rec.driveways else 0
			if count > 0 then
				local entry = byModel[m]
				if not entry then
					entry = { rec = rec, which = {} }
					byModel[m] = entry
					table.insert(list, entry)
				end
				for i = 1, count do
					if index == nil or index == i then
						entry.which[i] = true
					end
				end
			end
		end
	end
	return list
end

-- Which of the stored roads (recs; ctxOf: their contexts) something clicked at q is on, the ground a corner there covers told by whose
-- sidewalk that lies along: from (the road point A is on, once it is), the clicked one (the one whose model it's in, if any), or any
-- other; nil: none.
function Driveways.roadAt(recs: any, ctxOf: any, clicked: string?, q: any, from: string?): string?
	local flat = Vector3.new(q.X, 0, q.Z)
	local function on(id: string, whole: boolean): boolean
		local rec = recs[id]
		if not rec or rec.ramp or (rec.roundabout and not rec.culdesac) or (rec.settings.Style or DEFAULTS.Style) ~= "Generated" then
			return false
		end
		-- (laid out only where its points come near)
		local least = math.huge
		for i = 2, #rec.points do
			local a, b = rec.points[i - 1], rec.points[i]
			local v = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local w = flat - Vector3.new(a.X, 0, a.Z)
			least = math.min(least, (w - v * math.clamp(w:Dot(v) / math.max(v:Dot(v), 1e-6), 0, 1)).Magnitude)
		end
		local wide = (tonumber(rec.settings.Width) or DEFAULTS.Width) / 2 + (tonumber(rec.settings.SidewalkWidth) or DEFAULTS.SidewalkWidth)
		local ctx = if least < wide + 60 then ctxOf(id) else nil
		if not ctx then
			return false
		end
		local at = Driveways.spot(ctx, q)
		local out, half = math.abs(at.lateral), ctx.W / 2
		local walk = if ctx.sidewalk[if at.lateral >= 0 then 1 else -1] then ctx.sidewalkW else 0
		-- (level with it, not on a deck close over or under it, and not past its ends)
		local curb = math.max(tonumber(rec.settings.CurbHeight) or DEFAULTS.CurbHeight, 0)
		local up = q.Y - surfaceAt(ctx, at)
		local along = ctx.hp.closed or (at.s > 1e-3 and at.s < ctx.hp.total - 1e-3) or at.dist * at.dist - out * out < 0.25
		return up > -1 and up < curb + 1 and along and out < half + walk + 0.5 and (whole or (walk > 0 and out > half - 0.5))
	end
	if from and on(from, true) then
		return from
	elseif clicked and on(clicked, true) then
		return clicked
	end
	local ids = {}
	for id in recs do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		if id ~= clicked and id ~= from and on(id, false) then
			return id
		end
	end
	return clicked
end

-- Where along the sidewalk of road id something clicked at q is (recs, ctxOf: the stored roads, their contexts): { id, ctx, s, side,
-- out: how far out from the road's middle }; an error saying why it's on none.
function Driveways.onCurb(recs: any, ctxOf: any, id: string?, q: any): any
	local rec = id and recs[id]
	if not rec then
		error("Click the sidewalk of a road built with this plugin.", 0)
	elseif rec.ramp then
		error("That's a ramp: driveways go on a road's sidewalk.", 0)
	elseif rec.roundabout and not rec.culdesac then
		error("That's a roundabout: driveways go on the sidewalk of a road beside it.", 0)
	elseif (rec.settings.Style or DEFAULTS.Style) ~= "Generated" then
		error("That's a Model Template road: " .. WHY.style .. ".", 0)
	end
	local ctx = ctxOf(id)
	if not ctx then
		error("That road can't have one: " .. WHY.texture .. ".", 0)
	end
	local at = Driveways.spot(ctx, q)
	local side = if at.lateral >= 0 then 1 else -1
	if not ctx.sidewalk[side] then
		error(string.format("That side of the road has no sidewalk. Turn on %s Sidewalk and press Apply Sidewalk Settings To Selected "
			.. "Roads with it selected, then place its driveways.", if side > 0 then "Right" else "Left"), 0)
	elseif math.abs(at.lateral) < ctx.W / 2 - 2 then
		error("That's the road itself: click the sidewalk beside it.", 0)
	end
	return { id = id, ctx = ctx, s = at.s, side = side, out = math.abs(at.lateral) }
end

-- How wide a driveway from s0 to s1 along road ctx on `side` is, along the road's edge there (round a loop, the shorter way).
function Driveways.between(ctx: any, side: number, s0: number, s1: number): number
	local lo, hi, total = math.min(s0, s1), math.max(s0, s1), ctx.hp.total
	if ctx.hp.closed and hi - lo > total / 2 then
		lo, hi = hi, lo + total
	end
	return (edgeFrom(ctx, side, lo, hi))
end

return Driveways
