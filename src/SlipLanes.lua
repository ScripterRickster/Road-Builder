--[[
	SlipLanes: Intersections: slip lanes round triangular islands, and the crosswalks and ramps on those islands.
]]

local Config = require(script.Parent.Config)
local Street = require(script.Parent.Street)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Emit = require(script.Parent.Emit)
local Lanes = require(script.Parent.Lanes)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)
local Stretches = require(script.Parent.Stretches)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local emitStrip = Emit.emitStrip
local emitTriangle = Emit.emitTriangle
local surfaceHeight = RoadContext.surfaceHeight
local Plan2 = PlanGeometry.Plan2
local cornerWalk = Stretches.cornerWalk
local Tuning = Config.Tuning

-- The radius of a slip lane's curb return round a corner beta wide (radians, between the two roads' edges; turnW: the
-- turn lanes going on round its island, as wide, else a lane of laneW is its slip lane, see Plan2.slipShape): r0, or as
-- much bigger (up to 4 times) as leaves its island as much room - its corner by the junction as far clear of its curved
-- side - as round a right angle (auto: r0 the automatic one; 6 to 12 studs), else 6 studs (r0 one set). A corner wider
-- than a right angle needs more (its island's corner lies nearer the curb return's centre); a narrower one, none. Nil
-- where none would leave room.
function Plan2.slipRadius(r0: number, beta: number, turnW: number, laneW: number, auto: boolean): number?
	local s, cb = math.sin(beta), math.cos(beta)
	if s < 0.05 then
		return nil
	end
	local width = (if turnW > 0.05 then turnW else laneW) + 1
	-- (its sides a stud in toward the curb from the two edges, one moved out past the turn lanes: how far from the curb
	-- return's centre they meet, less its curved side's; round a corner c wide (its cosine))
	local function room(r: number, c: number, sn: number): number
		local a, b = r + turnW - 1, r - 1
		return math.sqrt(math.max(a * a + b * b + 2 * a * b * c, 0)) / sn - (r + width)
	end
	local need = if auto then math.clamp(room(r0, 0, 1), 6, 12) else 6
	for k = 0, 60 do
		local r = r0 * (1 + 0.05 * k)
		if room(r, cb, s) >= need - 1e-6 then
			return r
		end
	end
	return if room(r0 * 4, cb, s) >= 6 then r0 * 4 else nil
end

-- The island round slip lane corner c of approach ap (see Plan2.slipIsland), or nil where there's no room for one:
-- { outline (plan points round it), entry / exit (its ends where the slip lane leaves the road whose traffic turns, and
-- where it meets the other: { p (on that road's side of the island), q (on its curved side) }), width (the slip lane's) }.
-- Its side along the road whose traffic turns (the minor's for c.slip "minor", the major's for "major") lies by the
-- inner line of the right turn lanes added there (c.turnW in from its widened edge: they go on round it as the slip
-- lane), its other side by the other road's edge, each a stud toward the curb; its curved side the slip lane's width (the
-- turn lanes', else a lane, and a stud) in from the curb return. Where that leaves it thinner than `least`, it's cut off
-- square across (its nose, where the slip lane leaves; and where it meets the other road).
function Plan2.slipShape(ap: any, c: any): any?
	if c.slipShape ~= nil then
		return c.slipShape or nil
	end
	local J, m = ap.major, ap.minor
	local minorSlip = c.slip == "minor"
	local turner = if minorSlip then m else J
	if not (c.slip and c.o and c.t > 0.05 and m.layout and turner.layout) then
		return nil
	end
	local function flat(v: any): any
		return Vector3.new(v.X, 0, v.Z)
	end
	local K, o = flat(c.x), flat(c.o)
	local turnW, margin, least = c.turnW or 0, 1, 3
	local width = (if turnW > 0.05 then turnW else turner.layout.laneW) + 1
	-- (the curb return's own radius: its tangent length can be capped, see approachCorners)
	local rho = (flat(c.tM) - o).Magnitude
	local Ri = rho + width
	-- (toward the corner's curb, square off each edge)
	local function inward(d: any): any
		local v = (o - K) - d * (o - K):Dot(d)
		return if v.Magnitude > 1e-6 then v.Unit else Vector3.zero
	end
	local nM, nJ = inward(c.dirM), inward(c.dirJ)
	local K2 = Plan2.meet(K + nM * (margin - (if minorSlip then turnW else 0)), c.dirM,
		K + nJ * (margin - (if minorSlip then 0 else turnW)), c.dirJ)
	c.slipShape = false
	if not K2 or (K2 - o).Magnitude <= Ri + least then
		return nil
	end
	-- (along ray q + n t, how far to the curved side, or nil if it misses)
	local function toArc(q: any, n: any): number?
		local w = q - o
		local b = n:Dot(w)
		local disc = b * b - (w:Dot(w) - Ri * Ri)
		if disc < 0 then
			return nil
		end
		local t = -b - math.sqrt(disc)
		return if t >= 0 then t else nil
	end
	-- an end: out from K2 along a side (d; n across it, into the island) to its tip on the curved side, cut off square
	-- across where it's `least` across, nearest the tip (from there back: round a corner narrower than a right angle the
	-- way across from near K2 crosses its other side first - n2 the way in across that, from K2 - or wider, misses the
	-- curved side); nil where it's nowhere that wide
	local function endOf(d: any, n: any, n2: any): any?
		local tip = toArc(K2, d)
		if not tip or tip <= 0.05 then
			return nil
		end
		local function across(u: number): number
			local p = K2 + d * u
			local w = toArc(p, n)
			return if w and (p + n * w - K2):Dot(n2) >= 0 then w else 0
		end
		local step = 0.25
		local u = tip - step
		while u > 0 and across(u) <= least do
			u -= step
		end
		if u <= 0 then
			return nil
		end
		local lo, hi = u, u + step
		for _ = 1, 30 do
			local mid = (lo + hi) / 2
			if across(mid) > least then
				lo = mid
			else
				hi = mid
			end
		end
		local p = K2 + d * lo
		return { p = p, q = p + n * across(lo) }
	end
	local mEnd, jEnd = endOf(c.dirM, nM, nJ), endOf(c.dirJ, nJ, nM)
	if not (mEnd and jEnd) then
		return nil
	end
	local a0, a1 = math.atan2(mEnd.q.Z - o.Z, mEnd.q.X - o.X), math.atan2(jEnd.q.Z - o.Z, jEnd.q.X - o.X)
	local sweep = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
	-- (its curved side the stretch of the curb return's facing K2: none where the ends' cuts cross)
	local toK2 = ((math.atan2(K2.Z - o.Z, K2.X - o.X) - a0 + math.pi) % (2 * math.pi) - math.pi) / sweep
	if math.abs(sweep) < 1e-3 or toK2 <= 0 or toK2 >= 1 then
		return nil
	end
	-- (in runs of up to 12 degrees, none straying more than about a third of a stud inside the curve: round a wide curb
	-- return, more, the slip lane as wide all the way round)
	local n = math.max(2, math.ceil(math.abs(sweep) / math.min(math.rad(12), 2 * math.acos(1 - 0.35 / Ri))))
	local outline: { any } = { K2, mEnd.p }
	for k = 0, n do
		local ang = a0 + sweep * k / n
		table.insert(outline, Vector3.new(o.X + math.cos(ang) * Ri, 0, o.Z + math.sin(ang) * Ri))
	end
	table.insert(outline, jEnd.p)
	local entry = if minorSlip then mEnd else jEnd
	local shape = {
		outline = outline, entry = entry, exit = if minorSlip then jEnd else mEnd, width = width,
		-- (for its landings, see Plan2.islandLandings: its ends by the minor road and the major; its curved side Ri round o
		-- from angle a0 through sweep, in arcN runs; the ways in across its sides along each road; and how deep a ramp up
		-- onto it reaches in, half the minor road's sidewalk's width up to 3 studs)
		mEnd = mEnd, jEnd = jEnd, o = o, Ri = Ri, rho = rho, a0 = a0, sweep = sweep, arcN = n, nM = nM, nJ = nJ,
		rampDepth = math.clamp((m.sidewalkW or 6) / 2, 0.5, 3),
		-- (the curb square across the slip lane from its nose: what's laid across the slip lane lies past it, see
		-- Plan2.slipIsland)
		curbIn = o + (entry.q - o).Unit * rho,
	}
	c.slipShape = shape
	return shape
end

-- Where the crosswalk (depth wide) across the slip lane round corner c of approach ap lands on its curb return (see
-- Plan2.slipIsland), and the curb return laid out for it: a run of its own square across from it, as long as the
-- crosswalk is wide less half a stud each side, where a Detailed sidewalk's ramp lies (see emitCorner), the rest of the
-- return in runs about as long as c.arc's. As near the middle of the return as leaves the crosswalk within the island's
-- reach half a stud in from its ends, and that run on the return (with no sliver of one beside it: out to the return's
-- end instead, where that still leaves it on the island). Returns { arc (the return's plan points, from c.arc's first to
-- its last), k (the run from arc[k] to arc[k + 1]), angle (its middle's, round the return's centre) }, or nil where
-- there's no room for it.
function Plan2.slipWalkRun(ap: any, c: any, depth: number): any?
	local shape = Plan2.slipShape(ap, c)
	local arc = c.arc
	if not (shape and arc and #arc >= 2 and shape.width > 2.5) then
		return nil
	end
	local o, rho = shape.o, shape.rho
	local function angleOf(p: any): number
		return math.atan2(p.Z - o.Z, p.X - o.X)
	end
	local function wrap(a: number): number
		return (a + math.pi) % (2 * math.pi) - math.pi
	end
	-- (round the return from its first point, and the island's curved side from its nose: g, f of the way along each)
	local c0 = angleOf(arc[1])
	local cs = wrap(angleOf(arc[#arc]) - c0)
	local a0 = angleOf(shape.entry.q)
	local sweep = wrap(angleOf(shape.exit.q) - a0)
	local len = math.abs(sweep) * shape.Ri
	if math.abs(cs) < 1e-3 or math.abs(sweep) < 1e-3 or len <= depth + 1 then
		return nil
	end
	local edge = (depth / 2 + 0.5) / len
	local hg = math.asin(math.min((depth / 2 - 0.5) / rho, 0.9)) / math.abs(cs)
	if hg >= 0.5 then
		return nil
	end
	local function fOf(g: number): number
		return wrap(c0 + cs * g - a0) / sweep
	end
	local function onIsland(g: number): boolean
		local f = fOf(g)
		return f >= edge - 1e-6 and f <= 1 - edge + 1e-6
	end
	local g = math.clamp(wrap(a0 + sweep * math.clamp(fOf(0.5), edge, 1 - edge) - c0) / cs, hg, 1 - hg)
	local step = 1 / (#arc - 1)
	if g - hg < 0.4 * step and onIsland(hg) then
		g = hg
	elseif 1 - g - hg < 0.4 * step and onIsland(1 - hg) then
		g = 1 - hg
	end
	if not onIsland(g) then
		return nil
	end
	local function at(t: number): any
		local ang = c0 + cs * t
		return Vector3.new(o.X + math.cos(ang) * rho, 0, o.Z + math.sin(ang) * rho)
	end
	local before, after = g - hg, 1 - g - hg
	local n1 = if before > 1e-4 then math.max(1, math.round(before / step)) else 0
	local n2 = if after > 1e-4 then math.max(1, math.round(after / step)) else 0
	local out = { arc[1] }
	for i = 1, n1 do
		table.insert(out, at(before * i / n1))
	end
	local k = #out
	for i = 0, n2 - 1 do
		table.insert(out, at(g + hg + after * i / n2))
	end
	table.insert(out, arc[#arc])
	return { arc = out, k = k, angle = c0 + cs * g }
end

-- Where the crosswalk (depth wide) across the slip lane round corner c of approach ap lies (see Plan2.slipIsland): the
-- angle round the curb return's centre of its middle, on the run of the return laid out for it (see Plan2.slipWalkRun,
-- approachCorners: for the side road's Crosswalk Width). Nil where there's no room for it.
function Plan2.slipCrossing(ap: any, c: any, depth: number): number?
	if not (c.walkAngle and math.abs((c.walkDepth or 0) - depth) < 1e-3 and Plan2.slipShape(ap, c)) then
		return nil
	end
	return c.walkAngle
end

-- The notch for a ramp onto a slip lane's island (see Plan2.islandLandings) from the crosswalk w wide across the slip
-- lane at angle round its centre (see Plan2.slipCrossing): its corners on the island's curved side, on the chord across
-- the crosswalk's width less half a stud each end (the pavement under the slip lane running on in under the ramp's foot,
-- no sliver of island in front of it), the first nearer the island's end by the minor road; and the way in.
function Plan2.slipNotch(shape: any, angle: number, w: number): (any, any, any)
	local half = math.asin(math.min((w / 2 - 0.5) / shape.Ri, 0.9))
	local way = if shape.sweep >= 0 then 1 else -1
	local function onArc(a: number): any
		return shape.o + Vector3.new(math.cos(a), 0, math.sin(a)) * shape.Ri
	end
	local e0, e1 = onArc(angle - way * half), onArc(angle + way * half)
	return e0, e1, ((e0 + e1) / 2 - shape.o).Unit
end

-- Whether plan boxes a and b (their corners in order round each) lie gap apart, across some side of one.
function Plan2.boxesApart(a: { any }, b: { any }, gap: number): boolean
	for _, box in { a, b } do
		for k = 1, 4 do
			local e = box[k % 4 + 1] - box[k]
			local axis = Vector3.new(-e.Z, 0, e.X).Unit
			local loA, hiA, loB, hiB = math.huge, -math.huge, math.huge, -math.huge
			for _, q in a do
				loA, hiA = math.min(loA, q:Dot(axis)), math.max(hiA, q:Dot(axis))
			end
			for _, q in b do
				loB, hiB = math.min(loB, q:Dot(axis)), math.max(hiB, q:Dot(axis))
			end
			if loB - hiA >= gap or loA - hiB >= gap then
				return true
			end
		end
	end
	return false
end

-- Where the crosswalk across the major road (cwDepth wide) by slip lane corner c of approach ap lands on the island (see
-- Plan2.slipShape), or across the minor road (minor): how far along the island's side by that road, from its corner by
-- the junction, its side nearest the junction lies (and that corner, and the way along the side, and whether it fits
-- there). As near where it would lie round a plain corner (c.markJ, c.markM) as leaves it half a stud in from the side's
-- ends with room for a ramp up onto the island (see Plan2.islandLandings) - the island still its depth and a stud across
-- behind it, clear of the slip lane's crosswalk's, where a sidewalk runs round the corner; and, across the major road at a
-- crossroads, past the other side's corner on that leg (c.legReach = { p, d }: past p along d, see junctionApproaches'
-- legReach), as the crosswalk is; else as near as fits at all, or across the middle of a side too short for it. Nil with
-- no island. (The road the crosswalk crosses lays it and the minor road the island: both find it here.)
function Plan2.islandCross(ap: any, c: any, cwDepth: number, minor: boolean?): (number?, any, any, boolean)
	local shape = Plan2.slipShape(ap, c)
	local mark = if minor then c.markM else c.markJ
	if not (shape and mark) then
		return nil, nil, nil, false
	end
	local K2 = shape.outline[1]
	local v = (if minor then shape.mEnd else shape.jEnd).p - K2
	local n = if minor then shape.nM else shape.nJ
	local len = v.Magnitude
	if len < 1e-3 then
		return nil, nil, nil, false
	end
	local d = v / len
	local want = (Vector3.new(mark.X, 0, mark.Z) - K2):Dot(d)
	local last = len - 0.5 - cwDepth
	local least = 0.5
	local reach = if minor then nil else c.legReach
	if reach then
		least = math.max(least, (reach.p - K2):Dot(reach.d) / math.max(d:Dot(reach.d), 0.2) + 0.02)
		want = math.max(want, least)
	end
	if last < least then
		return if reach then nil else (len - cwDepth) / 2, K2, d, false
	end
	local set = (ap.minor.rec and ap.minor.rec.settings) or {}
	local w = tonumber(set.CrosswalkWidth) or DEFAULTS.CrosswalkWidth
	local angle = if cornerWalk(ap, c) then Plan2.slipCrossing(ap, c, w) else nil
	local slip: { any }? = nil
	if angle then
		local e0, e1, way = Plan2.slipNotch(shape, angle, w)
		slip = { e0, e1, e1 + way * shape.rampDepth, e0 + way * shape.rampDepth }
	end
	local function fits(u: number): boolean
		local e0, e1 = K2 + d * (u + 0.5), K2 + d * (u + cwDepth - 0.5)
		local box = { e0, e1, e1 + n * shape.rampDepth, e0 + n * shape.rampDepth }
		local back = box[3] - box[4]
		local t = math.clamp((shape.o - box[4]):Dot(back) / math.max(back:Dot(back), 1e-9), 0, 1)
		return (box[4] + back * t - shape.o).Magnitude >= shape.Ri + 1 and (not slip or Plan2.boxesApart(box, slip, 0.5))
	end
	local at = math.clamp(want, least, last)
	if not fits(at) then
		local best: number? = nil
		for u = least, last, 0.25 do
			if fits(u) and (not best or math.abs(u - want) < math.abs(best - want)) then
				best = u
			end
		end
		at = best or at
	end
	return at, K2, d, fits(at)
end

-- Whether the major road at approach ap lays a crosswalk across itself by the junction there (as it decides, by its own
-- settings, see buildJoined's wantCrosswalk; never round a roundabout), and how wide.
function Plan2.majorCrosswalk(ap: any): (boolean, number)
	local J, m = ap.major, ap.minor
	local set = (J.rec and J.rec.settings) or {}
	local mode = set.Crosswalks or DEFAULTS.Crosswalks
	local want = if J.roundabout or not J.layout then false
		elseif mode == "Always" then true
		elseif mode == "Never" then false
		else (J.sidewalk[1] or J.sidewalk[-1] or m.sidewalk[1] or m.sidewalk[-1]) == true
	return want, Street.walkDepth(set)
end

-- Where crosswalks meet a slip lane's raised island (see Plan2.slipIsland): a ramp up onto it at each, set into a notch
-- in its side (see Plan2.walkRamp). bands (each optional): minor = { a, b }, the plan points where the minor road's
-- crosswalk's sides meet the island's side along that road; major = { u0, u1 }, along its side by the major road from
-- its corner by the junction (see Plan2.islandCross); arc = { angle, w }, the slip lane's crosswalk, w wide, square to the
-- island's curved side at that angle round its centre. Each ramp reaches shape.rampDepth in, less where the island's too
-- thin for that (to 1.25 studs), its back a stud clear of the island's other sides and half a stud of the other notches,
-- or isn't laid. Returns the landings ({ at: "minor" / "major" / "arc"; e0, e1: the notch's corners on the island's side;
-- n: the way in; F: its flares' length along the side, see Plan2.rampSpan; depth }), and the island's outline round them.
function Plan2.islandLandings(shape: any, bands: any): ({ any }, { any })
	local outline, o, Ri = shape.outline, shape.o, shape.Ri
	local K2, mP, jP = outline[1], shape.mEnd.p, shape.jEnd.p
	local placed: { any } = {}
	local lands: { [string]: any } = {}
	-- (how far q lies inside the island's outline: negative outside it)
	local function inside(q: any): number
		local least, odd = math.huge, false
		for k = 1, #outline do
			local a, b = outline[k], outline[k % #outline + 1]
			local ab = b - a
			local t = math.clamp((q - a):Dot(ab) / math.max(ab:Dot(ab), 1e-9), 0, 1)
			least = math.min(least, (a + ab * t - q).Magnitude)
			if (a.Z > q.Z) ~= (b.Z > q.Z) and q.X < a.X + (q.Z - a.Z) / (b.Z - a.Z) * (b.X - a.X) then
				odd = not odd
			end
		end
		return if odd then least else -least
	end
	-- (a notch from e0 to e1 along the island's side, n the way in: as deep as fits)
	local function try(at: string, e0: any, e1: any, n: any, F: number)
		for _, depth in { shape.rampDepth, shape.rampDepth * 0.7, 1.25 } do
			local box = { e0, e1, e1 + n * depth, e0 + n * depth }
			local clear = depth <= shape.rampDepth and depth >= 1.2
			for k = 0, 8 do
				clear = clear and inside(box[4]:Lerp(box[3], k / 8)) >= 1
			end
			for _, other in placed do
				clear = clear and Plan2.boxesApart(box, other, 0.5)
			end
			if clear then
				table.insert(placed, box)
				lands[at] = { at = at, e0 = e0, e1 = e1, n = n, F = F, depth = depth }
				return
			end
		end
	end
	local function onArc(ang: number): any
		return o + Vector3.new(math.cos(ang), 0, math.sin(ang)) * Ri
	end
	-- (how far round the curved side from its end by the minor road)
	local function round(q: any): number
		return ((math.atan2(q.Z - o.Z, q.X - o.X) - shape.a0 + math.pi) % (2 * math.pi) - math.pi) / shape.sweep
	end
	local arc = bands.arc
	local r0, r1, F = Plan2.rampSpan(-(if arc then arc[2] else 0) / 2, (if arc then arc[2] else 0) / 2)
	if arc and r0 and r1 and F then
		local e0, e1, way = Plan2.slipNotch(shape, arc[1], arc[2])
		try("arc", e0, e1, way, F)
		if lands.arc then
			lands.arc.f0, lands.arc.f1 = round(e0), round(e1)
		end
	end
	-- (along a straight side from K2 to q, n the way in: the crosswalk over t0..t1 along it)
	local function side(at: string, q: any, n: any, t0: number, t1: number)
		local len = (q - K2).Magnitude
		local d = (q - K2) / math.max(len, 1e-3)
		local s0, s1, f = Plan2.rampSpan(math.max(math.min(t0, t1), 0), math.min(math.max(t0, t1), len))
		if s0 and s1 and f then
			try(at, K2 + d * (s0 - f), K2 + d * (s1 + f), n, f)
		end
	end
	if bands.minor then
		local d = (mP - K2).Unit
		side("minor", mP, shape.nM, (bands.minor[1] - K2):Dot(d), (bands.minor[2] - K2):Dot(d))
	end
	if bands.major then
		side("major", jP, shape.nJ, bands.major[1], bands.major[2])
	end
	-- the outline round them: from K2 along the side by the minor road, round the curved side, back along the major's
	local out: { any } = { K2 }
	local function notch(l: any, e0: any, e1: any)
		for _, q in { e0, e0 + l.n * l.depth, e1 + l.n * l.depth, e1 } do
			table.insert(out, q)
		end
	end
	if lands.minor then
		notch(lands.minor, lands.minor.e0, lands.minor.e1)
	end
	table.insert(out, mP)
	local cut, gap = lands.arc, 0.05 / (math.max(math.abs(shape.sweep), 1e-3) * Ri)
	for k = 0, shape.arcN do
		local f = k / shape.arcN
		if cut and f >= cut.f0 - gap and not cut.laid then
			notch(cut, cut.e0, cut.e1)
			cut.laid = true
		end
		if not (cut and f >= cut.f0 - gap and f <= cut.f1 + gap) then
			table.insert(out, onArc(shape.a0 + shape.sweep * f))
		end
	end
	table.insert(out, jP)
	if lands.major then
		notch(lands.major, lands.major.e1, lands.major.e0)
	end
	local list: { any } = {}
	for _, at in { "arc", "minor", "major" } do
		if lands[at] then
			table.insert(list, lands[at])
		end
	end
	return list, out
end

-- How far round a slip lane's island (shape: see Plan2.slipShape), from where the slip lane leaves (0) to where it meets the other road
-- (1), its yield line lies: a little back up it from where the island ends by the other road, or just before the crosswalk (depth wide,
-- crossF round it; nil: none), or past that, where there's no room; clear of it by the curb, where the lane's shortest. sweep: how far
-- round (radians) that is.
function Plan2.slipYield(shape: any, sweep: number, depth: number, crossF: number?): number
	local round = math.max(math.abs(sweep), 1e-3)
	local back = 1.7 / (round * (shape.rho + shape.width))
	if not crossF then
		return 1 - back
	end
	local clear = (depth / 2 + 1.1) / (round * shape.rho)
	return if crossF - clear < back then crossF + clear else crossF - clear
end

-- A slip lane round corner c of approach ap (c.slip: "minor" for the minor road's traffic turning right onto the major,
-- "major" for the major's turning into the minor; see approachCorners, whose curb return there is wide for it): its
-- island (see Plan2.slipShape), raised a curb's height in the curb's look (Slip Lane Island: Raised Curb) or painted as
-- an outline; a crosswalk across the slip lane from the island to the curb, where the roads' crosswalks are and a
-- sidewalk runs round the corner (walk); a dashed yield line across the slip lane where it meets the other road; and on
-- a raised one, with Detailed sidewalks' ramps (src.sidewalk.ramp), a ramp up onto it from each crosswalk meeting it:
-- that one, and those across the roads (bands: minor, major, see Plan2.islandLandings) - in the island's look, with the
-- sidewalks' tactile pad. Returns the part count.
function Plan2.slipIsland(parent: any, src: any, ap: any, c: any, walk: boolean?, bands: any?): number
	local J = ap.major
	local shape = Plan2.slipShape(ap, c)
	if not shape then
		return 0
	end
	local function lift(q: any, up: number): any
		return Vector3.new(q.X, surfaceHeight(J, q) + up, q.Z)
	end
	local made = 0
	-- (lines only where markings are parts)
	local paint = if src.textured then nil else src.white
	local painted = (c.island or S.SlipIsland) == "Painted"
	-- (across the slip lane: f of the way along the island's curved side from its nose, r from the curb return's centre;
	-- and the way along the lane there)
	local o = Vector3.new(c.o.X, 0, c.o.Z)
	local function angleOf(p: any): number
		return math.atan2(p.Z - o.Z, p.X - o.X)
	end
	local a0 = angleOf(shape.entry.q)
	local sweep = (angleOf(shape.exit.q) - a0 + math.pi) % (2 * math.pi) - math.pi
	local rIn = shape.rho + shape.width
	local function at(f: number, r: number): any
		local ang = a0 + sweep * f
		return o + Vector3.new(math.cos(ang), 0, math.sin(ang)) * r
	end
	local function along(f: number): any
		local ang = a0 + sweep * f
		return Vector3.new(-math.sin(ang), 0, math.cos(ang))
	end
	-- the crosswalk (see Plan2.slipCrossing): across the slip lane, square to it: Zebra stripes along it, or two Lines across
	-- it, from a little off the curb to a little off the island, clear of a painted one's outline (and of the chords its
	-- curved side is laid out in, see Plan2.slipShape, which lie inside the curve)
	local depth = S.CrosswalkWidth
	local sag = shape.Ri * (1 - math.cos(math.abs(shape.sweep) / math.max(shape.arcN, 1) / 2))
	local r0 = shape.rho + 0.25
	local r1 = rIn - 0.25 - sag - (if painted then Lanes.lineWidth("Edge") / 2 else 0)
	local angle = if walk and paint and r1 - r0 > 1 then Plan2.slipCrossing(ap, c, depth) else nil
	local crossF = if angle then ((angle - a0 + math.pi) % (2 * math.pi) - math.pi) / sweep else nil
	local ramp: any = if painted or not src.sidewalk then nil else src.sidewalk.ramp
	local outline, lands = shape.outline, {}
	if ramp then
		local want = table.clone(bands or {})
		want.arc = if angle then { angle, depth } else nil
		lands, outline = Plan2.islandLandings(shape, want)
	end
	if painted then
		local wide = Lanes.lineWidth("Edge")
		for k = 1, (if paint then #outline else 0) do
			local a, b = lift(outline[k], 0), lift(outline[k % #outline + 1], 0)
			local d = b - a
			if d.Magnitude > 0.05 then
				-- (overlapping at the corners: each a hair above or below the ones beside it, and a hair longer than
				-- reaching their sides, so a square corner's end and side faces don't lie together)
				local level = if k == #outline then 2 else k % 2
				local ext = d.Unit * (wide / 2 + 0.01)
				made += emitStrip(parent, paint, a - ext, b + ext, wide, Tuning.MARK_H, Tuning.MARK_TOP + 0.004 * level * Tuning.MARK_FINE, "Line")
			end
		end
	else
		local island: any = Instance.new("WedgePart")
		island.Name = "Island"
		island.Anchored, island.CanTouch = true, false
		island.TopSurface, island.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		Materials.paint(island, "CurbMaterial")
		island.Color = toColor(S.CurbColor)
		local thick = S.CurbHeight + math.max(S.Thickness - Tuning.LEVEL_STEP, 0.01)
		for _, t in Plan2.triangulate(outline) do
			made += emitTriangle(parent, island, lift(t[1], S.CurbHeight), lift(t[2], S.CurbHeight), lift(t[3], S.CurbHeight),
				thick, "Island")
		end
		-- (each ramp in its notch, its foot sunk a little into the pavement: its slope rises out of it just in from the
		-- island's side, nothing lying in the pavement's top; no blocks under it or behind it, the island's there)
		local sink = 0.05
		for _, l in lands do
			local d = (l.e1 - l.e0).Unit
			local look = {
				slope = island, under = island, h = S.CurbHeight + sink, down = sink + 0.02, w = 2 * l.depth, pad = ramp.pad,
				dome = ramp.dome, bare = true,
			}
			made += Plan2.walkRamp(parent, { ramp = look }, lift(l.e0 + d * l.F, -sink), lift(l.e1 - d * l.F, -sink), l.n, l.F, 0)
				or 0
			-- (the crosswalk across the slip lane stopping short of its foot, on the chord in front of the island's side)
			if l.at == "arc" then
				r1 = math.min(r1, ((l.e0 + l.e1) / 2 - o).Magnitude - 0.25)
			end
		end
	end
	if crossF then
		local f = crossF
		local t = along(f)
		if S.CrosswalkStyle == "Lines" then
			local lw = S.LineWidth * 1.5
			for _, off in { -(depth - lw) / 2, (depth - lw) / 2 } do
				made += emitStrip(parent, paint, lift(at(f, r0) + t * off, 0), lift(at(f, r1) + t * off, 0), lw, Tuning.MARK_H,
					Tuning.MARK_TOP, "Crosswalk")
			end
		else
			local w, gap, span = S.StripeWidth, S.StripeGap, r1 - r0
			local count = math.max(1, math.floor((span + gap) / (w + gap)))
			local spread = if count > 1 then (span - w) / (count - 1) else 0
			for i = 0, count - 1 do
				local mid = at(f, r0 + (if count > 1 then w / 2 + i * spread else span / 2))
				made += emitStrip(parent, paint, lift(mid - t * depth / 2, 0), lift(mid + t * depth / 2, 0), w, Tuning.MARK_H, Tuning.MARK_TOP,
					"Crosswalk")
			end
		end
	end
	-- the yield line: short bars across the slip lane (from the island's curved side out to the curb; where: see Plan2.slipYield)
	local yieldF = Plan2.slipYield(shape, sweep, depth, crossF)
	local span = shape.width - sag
	if span > 2 and paint and yieldF >= 0 and yieldF <= 1 then
		local barW, gap = 1.2, 0.8
		local count = math.max(1, math.floor((span - 1) / (barW + gap)))
		local pad = (span - count * barW - (count - 1) * gap) / 2
		local t = along(yieldF)
		for k = 0, count - 1 do
			local mid = at(yieldF, shape.rho + pad + k * (barW + gap) + barW / 2)
			made += emitStrip(parent, paint, lift(mid - t * 0.5, 0), lift(mid + t * 0.5, 0), barW, Tuning.MARK_H, Tuning.MARK_TOP, "Line")
		end
	end
	return made
end

return {}
