--[[
	Corners: Intersections: corners (emitCorner) - curb returns with their sidewalks, barriers, bike lanes, guide lines and
	corner ramps.
]]

local Config = require(script.Parent.Config)
local Emit = require(script.Parent.Emit)
local Barrier = require(script.Parent.Barrier)
local Banking = require(script.Parent.Banking)
local Platform = require(script.Parent.Platform)
local TemplateRoads = require(script.Parent.TemplateRoads)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)
local Stretches = require(script.Parent.Stretches)

local S = Config.S
local emitRightWedge = Emit.emitRightWedge
local emitTriangle = Emit.emitTriangle
local emitBarrier = Barrier.emitBarrier
local platformRise = Platform.platformRise
local TemplateRoad = TemplateRoads.TemplateRoad
local flatUnit = RoadContext.flatUnit
local surfaceHeight = RoadContext.surfaceHeight
local Plan2 = PlanGeometry.Plan2
local curbLine = Stretches.curbLine
local cornerWalk = Stretches.cornerWalk
local emitJunctionFill = Stretches.emitJunctionFill

-- How much further from a junction a road's edge barrier stops where one carries on round a corner's curb return (see
-- emitCorner, which lays that one along the curb, moved out to stand where the road's does), so the two meet: h = how far
-- out from the road's edge the barrier's line stands (toward a sidewalk's back), d = the road's heading there, join =
-- the curb return's run next to it, heading on the same way. Standing h round the inside of the return's turn by
-- angle t, the corner's barrier meets the road's h tan(t / 2) on from the curb's end (its line's own mitre lies there).
function Plan2.barrierSetback(h: number, d: any, join: any): number
	local a, b = Vector3.new(d.X, 0, d.Z), Vector3.new(join.X, 0, join.Z)
	if a.Magnitude < 1e-6 or b.Magnitude < 1e-6 then
		return 0
	end
	local c = math.clamp(a.Unit:Dot(b.Unit), -0.9, 1)
	return h * math.sqrt((1 - c) / (1 + c))
end

-- Whether an edge barrier runs round corner c of approach ap (see emitCorner), carrying on both roads': each has one on
-- the sides meeting there, both standing on sidewalks, or both at their edges with no sidewalk round it.
function Plan2.cornerBarrier(ap: any, c: any): boolean
	local other = if c.between then c.between.other else ap.major
	local mSide, oSide = c.mSide * ap.dirIn, if c.between then c.between.walkSide or 1 else ap.side
	return ap.minor.barrier[mSide] == true and other.barrier[oSide] == true
		and (ap.minor.sidewalk[mSide] == true) == (other.sidewalk[oSide] == true)
end

-- Whether turn lanes added for traffic moving dir (lanes = { left, right, keep, bike, slip } or nil; widen[side] = how far
-- the road widens each side, see junctionApproaches, laneW its lanes' width) lie past a bike lane on `side`: right turns
-- on the side that traffic keeps to, a one-way road's left turns on its left. That's a bike pocket: the bike lane stays
-- beside the lanes going on (see buildGenerated's lineShift), traffic weaving across it to the turn lane (see buildJoined).
-- Not right turns added where the bike lane design is Conventional, Separated or Protected Corner: they go inside the
-- bike lane, which stays by the curb, traffic turning across it at the corner - but for those going on round a slip
-- lane's island, which takes the curb.
function Plan2.bikePocket(lanes: any, widen: any, side: number, dir: number, laneW: number): boolean
	if not widen or (widen[side] or 0) <= 0.05 then
		return false
	end
	-- (a bike lane past an emergency or parking lane moves out with the edge, the turn lanes inside it: see laneLayout; a
	-- two-way one stays by the curb, its riders coming the other way never to cross traffic turning)
	if S.BikeLanePosition == "Next To Sidewalk"
		and (if side > 0 then S.RightShoulder or S.RightParking else S.LeftShoulder or S.LeftParking)
	then
		return false
	end
	if (if side > 0 then S.RightBikeDirection else S.LeftBikeDirection) == "Two-Way" then
		return false
	end
	local right = if lanes then lanes.right or 0 else math.round((widen[dir] or 0) / math.max(laneW, 1e-3))
	local left = if lanes then lanes.left or 0 else math.round((widen[-dir] or 0) / math.max(laneW, 1e-3))
	if side == dir then
		local curb = lanes ~= nil and not lanes.slip
			and (lanes.bike == "Conventional" or lanes.bike == "Separated" or lanes.bike == "Protected Corner")
		return right > 0 and not curb
	end
	return not S.TwoWay and left > 0
end

-- Whether turn lanes added for traffic moving dir on the road running through a junction (mb = { w, lanes }, see
-- roadJoins' majorBay) move a bike lane on `side` over there (with the lanes beside it, see buildGenerated's
-- lineShift): its crossing over a side road's mouth there curves from where it lies at the one side to the other's
-- (see buildJoined's Bike Crossings).
function Plan2.bikeShifted(mb: any, side: number, dir: number): boolean
	if not (mb and mb.w) then
		return false
	end
	-- (past an emergency or parking lane, with the edge: wherever that side widens; and one staying by the curb past right
	-- turns added inside it, see Plan2.bikePocket, or a two-way one on a one-way road's left past left turns added inside it)
	if S.BikeLanePosition == "Next To Sidewalk"
		and (if side > 0 then S.RightShoulder or S.RightParking else S.LeftShoulder or S.LeftParking)
	then
		return (mb.w[side] or 0) > 0.05
	end
	local twoWayLane = (if side > 0 then S.RightBikeDirection else S.LeftBikeDirection) == "Two-Way"
	if (side == dir or (not S.TwoWay and twoWayLane)) and (mb.w[side] or 0) > 0.05
		and not Plan2.bikePocket(mb.lanes, mb.w, side, dir, 1)
	then
		return true
	end
	local lanes = mb.lanes
	if lanes and lanes.keep then
		return side == dir and (lanes.left or 0) > 0
	end
	return S.TwoWay and side ~= dir and (mb.w[side] or 0) > 0.05
end

-- A line guiding traffic through a junction on major road J (see buildJoined's guide lines): points about every two
-- studs along a smooth curve from p0 heading d0 to p1 heading d1 (flat unit directions), as a quarter circle runs
-- where the two headings cross ahead (control points 0.55 of the way to where they cross), else gently; on J's surface.
function Plan2.guideCurve(J: any, p0: any, d0: any, p1: any, d1: any): { any }
	local x0: any, x1: any = Vector3.new(p0.X, 0, p0.Z), Vector3.new(p1.X, 0, p1.Z)
	local w: any = x1 - x0
	local chord: number = w.Magnitude
	if chord < 0.5 then
		return {}
	end
	local k0: number, k1: number = 0.4 * chord, 0.4 * chord
	local cross: number = d0.X * d1.Z - d0.Z * d1.X
	if math.abs(cross) > 0.05 then
		local t: number = (w.X * d1.Z - w.Z * d1.X) / cross
		local u: number = (d0.X * w.Z - d0.Z * w.X) / cross
		if t > 0.5 and u > 0.5 then
			k0, k1 = 0.55 * t, 0.55 * u
		end
	end
	local c0: any, c1: any = x0 + d0 * k0, x1 - d1 * k1
	local n: number = math.clamp(math.ceil(chord / 2), 2, 200)
	local pts: { any } = {}
	for i = 0, n do
		local s, r = i / n, 1 - i / n
		local q: any = x0 * (r * r * r) + c0 * (3 * r * r * s) + c1 * (3 * r * s * s) + x1 * (s * s * s)
		pts[i + 1] = Vector3.new(q.X, surfaceHeight(J, q), q.Z)
	end
	return pts
end

-- A bike lane's crossing over road J between roads stopping either side of it (see buildJoined's Bike Crossings): from p0
-- heading d0 (where the marks begin on the one side) straight on along that road to where its end meets J's edge (the
-- line through e0 along along0, see junctionApproaches) all across the band w (optional) either side of it, from there
-- along Plan2.guideCurve to where the other's does (e1, along1), then straight on along it to p1 (heading d1: its
-- marks); points about every two studs, on J's surface. (Where the roads meet at a slant, the marks on the acute side lie
-- well back from the edge: a curve from them to the other side, moving over from where it lies there, would run out
-- over the corner's curb on the way.) straight: straight across between J's edges instead, as J's own marks beside it
-- lie where they follow the crossing road's edges (a curve there bulges out into them where that road bends).
function Plan2.crossingPath(J: any, p0: any, d0: any, e0: any, along0: any, p1: any, d1: any, e1: any, along1: any, w: number?, straight: boolean?): { any }
	local function flat(v: any): any
		return Vector3.new(v.X, 0, v.Z)
	end
	local function onJ(q: any): any
		return Vector3.new(q.X, surfaceHeight(J, q), q.Z)
	end
	-- (from p heading d, how far on the end along that line lies, for all of the band: none behind it)
	local function toEnd(p: any, d: any, e: any, along: any): number
		local t = 0
		for _, k in { -1, 1 } do
			local x = flat(p) + Vector3.new(-d.Z, 0, d.X) * (k * (w or 0))
			local q = Plan2.meet(x, d, flat(e), along)
			if q then
				t = math.max(t, (q - x):Dot(d))
			end
		end
		return t
	end
	local x0, x1 = flat(p0), flat(p1)
	local t0, t1 = toEnd(p0, d0, e0, along0), toEnd(p1, -d1, e1, along1)
	local q0, q1 = x0 + d0 * t0, x1 - d1 * t1
	local n0 = if t0 > 0.05 then math.ceil(t0 / 2) else 0
	local n1 = if t1 > 0.05 then math.ceil(t1 / 2) else 0
	local pts: { any } = {}
	for i = 0, n0 - 1 do
		table.insert(pts, onJ(x0:Lerp(q0, i / n0)))
	end
	local mid = if straight then {} else Plan2.guideCurve(J, q0, d0, q1, d1)
	if straight then
		local n = math.clamp(math.ceil((q1 - q0).Magnitude / 2), 1, 200)
		for i = 0, n do
			table.insert(mid, onJ(q0:Lerp(q1, i / n)))
		end
	end
	if #mid == 0 then
		mid = { onJ(q0), onJ(q1) }
	end
	for _, q in mid do
		table.insert(pts, q)
	end
	for i = 1, n1 do
		table.insert(pts, onJ(q1:Lerp(x1, i / n1)))
	end
	return pts
end

-- Whether the runs of a line `back` out from corner c's curb, round inside its turn, fold - each shortened at both ends
-- by that times the tangent of half the turn there comes to nothing (or there's no return to go round: a square
-- corner).
local function foldsRound(c: any, back: number): boolean
	if not c.arc or #c.arc < 2 then
		return true
	end
	local dM, dJ = flatUnit(c.dirM), flatUnit(c.dirJ)
	local pts = c.arc
	local heads: { any } = { -dM }
	for k = 1, #pts - 1 do
		local v = flatUnit(pts[k + 1] - pts[k])
		table.insert(heads, if v.Magnitude > 0.5 then v else heads[#heads])
	end
	table.insert(heads, dJ)
	local function halfTan(a: any, b: any): number
		local cosT = math.clamp(a:Dot(b), -1, 1)
		return math.tan(math.acos(cosT) / 2)
	end
	for k = 1, #pts - 1 do
		local len = Vector3.new(pts[k + 1].X - pts[k].X, 0, pts[k + 1].Z - pts[k].Z).Magnitude
		if len - back * (halfTan(heads[k], heads[k + 1]) + halfTan(heads[k + 1], heads[k + 2])) < 0.05 then
			return true
		end
	end
	return false
end

-- Where lines hM out from the minor road's edge and hJ out from the other road's, at corner c, each toward the other
-- road's way out from it, cross (in plan); nil where they run parallel.
local function crossOut(c: any, hM: number, hJ: number): any?
	local dM, dJ = flatUnit(c.dirM), flatUnit(c.dirJ)
	if dM.Magnitude < 0.5 or dJ.Magnitude < 0.5 then
		return nil
	end
	local nM = flatUnit(dJ - dM * dJ:Dot(dM))
	local nJ = flatUnit(dM - dJ * dM:Dot(dJ))
	if nM.Magnitude < 0.5 or nJ.Magnitude < 0.5 then
		return nil
	end
	local R = nJ * hJ - nM * hM
	if math.abs(dM.X * dJ.Z - dM.Z * dJ.X) < 1e-3 then
		return nil
	end
	local u = (R.X * -dJ.Z - R.Z * -dJ.X) / (dM.X * -dJ.Z - dM.Z * -dJ.X)
	return Vector3.new(c.x.X, 0, c.x.Z) + nM * hM + dM * u
end

-- Where the edge barrier carried round corner c of approach ap (see Plan2.cornerBarrier) can't follow its curb return:
-- the return (or none: a square corner) turning tighter than the barrier stands back from the curb (on a sidewalk, to its
-- back edge), its runs gone once each is shortened at both ends by that times the tangent of half the turn there. Then the
-- two roads' barriers run on to where their lines (each its road's own way out from its edge) cross, mitred into each
-- other there, and none goes round it: returns that point (in plan); else nil.
function Plan2.barrierFold(ap: any, c: any): any?
	-- (never round a straight curb, see junctionApproaches' approachCorners: it runs along it)
	if c.passes then
		return nil
	end
	local other = if c.between then c.between.other else ap.major
	local mSide, oSide = c.mSide * ap.dirIn, if c.between then c.between.walkSide or 1 else ap.side
	local function out(road: any, side: number): (number, number)
		local hi = if road.bt then road.bt.hi else 0
		return (if road.sidewalk[side] then road.sidewalkW or 0 else 0) - hi, hi
	end
	local hM, hiM = out(ap.minor, mSide)
	local hJ = out(other, oSide)
	if not foldsRound(c, hM + hiM) then
		return nil
	end
	return crossOut(c, hM, hJ)
end

-- (the width of the sidewalk carried round corner c of approach ap: see emitCorner)
local function carriedWidth(ap: any, c: any): number
	local mSide = c.mSide * ap.dirIn
	if ap.minor.sidewalk[mSide] then
		return TemplateRoad.walkWidth(ap.minor, mSide)
	end
	local beyond = if c.between then c.between.other else ap.major
	return TemplateRoad.walkWidth(beyond, if c.between then c.between.walkSide or 1 else ap.side)
end

-- Where approach ap's end lies further out along the minor road's edge than corner c's curb return reaches - moved out
-- clear of a curving edge (a ring's, a wide road coming in), or slanting far along it (see junctionApproaches' settle
-- and relay) - the corner carries the road's own sidewalk on along that edge to the return (tM), the road's stopping
-- square where these runs begin (see buildJoined): just past where its back edge ends across the slanted end. Each run
-- { a, b } (plan points, a the further out), clear of the ramps where a crosswalk lands on it (bands: { side, p0, p1 }
-- along the curb, see Plan2.walkRamp); runs.from, runs.to = where they'd begin and end with none. None elsewhere, nor
-- round a template road's verge or a return too tight for the sidewalk (see Plan2.walkFold).
function Plan2.edgeRuns(ap: any, c: any, bands: { any }?): any
	local runs: any = {}
	local side = c.mSide * ap.dirIn
	if c.between or not (c.c and c.tM and c.dirM) or not ap.minor.sidewalk[side] or ap.minor.verge ~= nil then
		return runs
	end
	local dM = flatUnit(c.dirM)
	local tM = Vector3.new(c.tM.X, 0, c.tM.Z)
	local c0 = Vector3.new(c.c.X, 0, c.c.Z)
	if dM.Magnitude < 0.5 or (c0 - tM):Dot(dM) <= 0.05 or Plan2.walkFold(ap, c) then
		return runs
	end
	local out = Vector3.new(-ap.dIn.Z, 0, ap.dIn.X) * c.mSide
	local u = flatUnit(ap.along)
	local across = u:Dot(out)
	local lead = if math.abs(across) > 1e-3 then TemplateRoad.walkWidth(ap.minor, side) * u:Dot(dM) / across else 0
	local a0 = c0 + dM * (math.max(lead, 0) + 0.05)
	local spans = { { 0, (a0 - tM):Dot(dM) } }
	for _, b in bands or {} do
		if b.side == side then
			local t0 = (a0 - Vector3.new(b.p0.X, 0, b.p0.Z)):Dot(dM)
			local t1 = (a0 - Vector3.new(b.p1.X, 0, b.p1.Z)):Dot(dM)
			local lo, hi = math.min(t0, t1), math.max(t0, t1)
			local kept = {}
			for _, sp in spans do
				for _, part in { { sp[1], math.min(sp[2], lo) }, { math.max(sp[1], hi), sp[2] } } do
					if part[2] - part[1] > 0.1 then
						table.insert(kept, part)
					end
				end
			end
			spans = kept
		end
	end
	for _, sp in spans do
		table.insert(runs, { a = a0 - dM * sp[1], b = a0 - dM * sp[2] })
	end
	runs.from, runs.to = a0, tM
	return runs
end

-- Where the back edges of the two roads' sidewalks at corner c of approach ap cross (in plan), where a sidewalk goes
-- round it (not a corner between two roads stopping side by side, nor a straight curb across to the major's edge, see
-- Approaches' approachCorners: that runs on its own way, not the major's); else nil.
function Plan2.walkBack(ap: any, c: any): any?
	if not cornerWalk(ap, c) or c.passes then
		return nil
	end
	local w = carriedWidth(ap, c)
	if w <= 0.05 then
		return nil
	end
	local other = if c.between then c.between.other else ap.major
	local mSide, oSide = c.mSide * ap.dirIn, if c.between then c.between.walkSide or 1 else ap.side
	local wM = if ap.minor.sidewalk[mSide] then TemplateRoad.walkWidth(ap.minor, mSide) else w
	local wJ = if other.sidewalk[oSide] then TemplateRoad.walkWidth(other, oSide) else w
	return crossOut(c, wM, wJ)
end

-- Whether the sidewalk carried round corner c of approach ap (see emitCorner) can't follow its curb return, turning
-- tighter than the sidewalk is wide (a return made smaller to fit, see junctionApproaches' fitCorners and relay): then,
-- as an edge barrier does (see Plan2.barrierFold), the two roads' sidewalks run on to where their back edges cross
-- (Plan2.walkBack), mitred into each other there (the return's pavement under them), and none goes round it. Not where
-- it carries a template road's verge on (that runs on straight along the road's edge a little way first, or after: see
-- emitCorner). Returns that point (in plan); else nil.
function Plan2.walkFold(ap: any, c: any): any?
	if not (c.arc and #c.arc >= 2 and cornerWalk(ap, c)) or c.passes then
		return nil
	end
	local leadIn = ap.minor.sidewalk[c.mSide * ap.dirIn] and ap.minor.verge ~= nil
	local leadOut = if c.between
		then c.between.walk and c.between.other.verge ~= nil
		else ap.major.verge ~= nil and ap.major.sidewalk[ap.side]
	if leadIn or leadOut then
		return nil
	end
	local w = carriedWidth(ap, c)
	if w <= 0.05 or not foldsRound(c, w) then
		return nil
	end
	return Plan2.walkBack(ap, c)
end

-- The tactile pad on a Detailed sidewalk's curb ramp (see Plan2.cornerRamp, Plan2.walkRamp: slope, its run L long and Dr
-- deep, top high): lying on the slope from just behind the curb, up to 2 studs up it, and rows of low domes on it 0.6
-- apart where it has them (those keep says, by where each stands). Returns the part count.
function Plan2.rampPad(parent: any, ramp: any, slope: any, L: number, Dr: number, top: number, keep: (any) -> boolean): number
	-- (in the slope's frame: z across, from the curb)
	local hyp = math.sqrt(top * top + Dr * Dr)
	local tSlope, nSlope = Vector3.new(0, top, Dr) / hyp, Vector3.new(0, Dr, -top) / hyp
	local P, Lp = math.min(2, Dr * 0.5), L - 0.6
	local z = -Dr / 2 + 0.3 + P / 2
	local onSlope = Vector3.new(0, -top / 2 + top * (z + Dr / 2) / Dr, z)
	local thick = 0.04
	local padCf = slope.CFrame * CFrame.fromMatrix(onSlope + nSlope * (thick / 2 + 0.005), Vector3.xAxis, nSlope, tSlope)
	if Lp < 0.3 then
		return 0
	end
	local pad = ramp.pad:Clone()
	pad.Size = Vector3.new(Lp, thick, P * hyp / Dr)
	pad.CFrame = padCf
	pad.Parent = parent
	local made = 1
	if ramp.dome then
		local cols, rows = math.max(1, math.floor(Lp / 0.6)), math.max(1, math.floor(P * hyp / Dr / 0.6))
		for i = 0, cols - 1 do
			for k = 0, rows - 1 do
				local at = Vector3.new((i - (cols - 1) / 2) * 0.6, thick / 2 + 0.04, (k - (rows - 1) / 2) * 0.6)
				-- (its axis, X, square to the pad)
				local domeCf = padCf * CFrame.fromMatrix(at, Vector3.yAxis, Vector3.zAxis)
				if keep(domeCf.Position) then
					local dome = ramp.dome:Clone()
					dome.Size = Vector3.new(0.08, 0.3, 0.3)
					dome.CFrame = domeCf
					dome.Parent = parent
					made += 1
				end
			end
		end
	end
	return made
end

-- A Detailed sidewalk's ramp at a corner (see sidewalkTemplate, emitCorner): on the curb return's run m (the curb from
-- line[m] to line[m + 1]) a ramp down to the road, sloping up from the curb to the sidewalk's top Dr in from it, a landing
-- level with the sidewalk behind it out to the sidewalk's back, a block under them and a tactile pad on its foot (domes
-- on that, or a bumpy plate); and either side, where the return turns in from the run before it or on into the one after
-- it, a flare down to the ramp's end: a wedge along that run, its high side square across it where the sidewalk along it
-- now stops, its low side at the ramp's end, the two slopes meeting along the line from the ramp's foot there up to its
-- top (with the run turning by t, the wedge Dr sin t along the run and Dr cos t deep; its other half under the ramp), so
-- nothing stands over the ramp: no step beside it. Dr: half the sidewalk's width (the landing then covers all the flares
-- leave), less where the runs either side are short or the run itself is, and clear of what stands on its back (keep: an
-- edge barrier's width). The sidewalk either side is laid as emitCorner lays the rest (joins, mirror: its); o: the
-- return's centre. Returns the part count, or nil where there's no room for a ramp.
function Plan2.cornerRamp(parent: any, tpl: any, line: { any }, m: number, o: any, joins: any, mirror: boolean, keep: number): number?
	local ramp = tpl.ramp
	local A, B = line[m], line[m + 1]
	-- (where the road climbs past the corner, all of this lies in its plane: see emitCorner)
	local leaning = Banking.active()
	local a = if leaning then B - A else Vector3.new(B.X - A.X, 0, B.Z - A.Z)
	local L = a.Magnitude
	if L < 0.5 then
		return nil
	end
	a /= L
	local n, up = Vector3.new(-a.Z, 0, a.X), Vector3.yAxis
	if leaning then
		n, up = Banking.frame(a, A)
	end
	-- (toward the sidewalk: the curb return's centre)
	if Vector3.new(o.X - A.X, 0, o.Z - A.Z):Dot(n) < 0 then
		n = -n
	end
	local w, h = ramp.w, ramp.h
	local top = h + 0.01
	-- the runs either side (-1: the one before, from line[m - 1]; 1: the one after, on to line[m + 2]) where they turn in
	-- toward the sidewalk: the way along each away from the ramp, its plan length, the sine and cosine of the turn
	local flares: any = {}
	for _, s in { -1, 1 } do
		local near, far = if s < 0 then A else B, line[if s < 0 then m - 1 else m + 2]
		if far then
			local v = if leaning then far - near else Vector3.new(far.X - near.X, 0, far.Z - near.Z)
			local len = v.Magnitude
			if len > 0.2 then
				local away = v / len
				local sinT, cosT = away:Dot(n), s * away:Dot(a)
				if sinT > 0.05 and cosT > 0.05 then
					flares[s] = { near = near, far = far, away = away, len = len, sin = sinT, cos = cosT }
				end
			end
		end
	end
	local Dr, tans = math.min(w / 2, w - keep - 0.25), 0
	for _, f in flares do
		Dr = math.min(Dr, (f.len - 0.05) / f.sin)
		tans += f.sin / f.cos
	end
	if tans > 0 then
		Dr = math.min(Dr, 0.95 * L / tans)
	end
	if Dr < 0.5 then
		return nil
	end
	local made = 0
	local base, xAxis = if leaning then A else Vector3.new(A.X, (A.Y + B.Y) / 2, A.Z), up:Cross(n)
	-- a copy of proto spanning x0..x1 along the run (from line[m]), z0..z1 in from the curb and y0..y1 up from it
	local function block(proto: any, name: string, x0: number, x1: number, z0: number, z1: number, y0: number, y1: number): any
		local p = proto:Clone()
		p.Name = name
		p.Size = Vector3.new(x1 - x0, y1 - y0, z1 - z0)
		p.CFrame = CFrame.fromMatrix(base + a * ((x0 + x1) / 2) + n * ((z0 + z1) / 2) + up * ((y0 + y1) / 2), xAxis, up, n)
		p.Parent = parent
		made += 1
		return p
	end
	-- (a WedgePart's high side is its +Z, toward the back here; its low side on the curb)
	local slope = block(ramp.slope, "CurbRamp", 0, L, 0, Dr, 0, top)
	-- the flares, each where the sidewalk along its run now stops (cut), and how far they reach along the curb
	local reach = { [-1] = 0, [1] = 0 }
	for s, f in flares do
		local F, V = Dr * f.sin, Dr * f.cos
		local nN = if leaning then up:Cross(f.away) else Vector3.new(-f.away.Z, 0, f.away.X)
		if nN:Dot(n) < 0 then
			nN = -nN
		end
		local flare = ramp.slope:Clone()
		-- (its bottom a hair under the ramp's, the two not in one plane where it reaches under the ramp)
		flare.Size = Vector3.new(V, top + 0.005, F)
		flare.CFrame = CFrame.fromMatrix((if leaning then f.near else Vector3.new(f.near.X, base.Y, f.near.Z)) + f.away * (F / 2) + nN * (V / 2)
			+ up * ((top - 0.005) / 2), up:Cross(f.away), up, f.away)
		flare.Parent = parent
		made += 1
		f.cut = f.near:Lerp(f.far, F / f.len)
		reach[s] = F * f.cos
	end
	-- under the ramp and the flares (out past the curb under the road's pavement there), and the landing (the flares'
	-- runs behind them too: as far along as those reach, from the ramp's end)
	local dh = math.max(ramp.down - 0.01, 0.02)
	block(ramp.under, "CurbRamp", -reach[-1], L + reach[1], 0, Dr, -0.01 - dh, -0.01)
	local lo = math.min(0, if flares[1] then L - w * flares[1].sin else 0)
	local hi = math.max(L, if flares[-1] then w * flares[-1].sin else L)
	block(ramp.under, "Sidewalk", lo, hi, Dr, w, 0.0075 - ramp.down, h + 0.0075)
	if ramp.pad then
		-- (domes clear of the sidewalk on a side with no flare: which, ending square to its own way, stands over the ramp's
		-- end where the return turns; under it they'd only be more parts)
		local dA = if flares[-1] then nil elseif m > 1 then line[m] - line[m - 1] else joins.start
		local dB = if flares[1] then nil elseif m + 2 <= #line then line[m + 2] - line[m + 1] else joins.finish
		local function clear(q: any, from: any, dir: any?, sign: number): boolean
			return dir == nil or sign * Vector3.new(q.X - from.X, 0, q.Z - from.Z):Dot(Vector3.new(dir.X, 0, dir.Z).Unit) >= 0.15
		end
		made += Plan2.rampPad(parent, ramp, slope, L, Dr, top, function(q: any): boolean
			return clear(q, A, dA, 1) and clear(q, B, dB, -1)
		end)
	end
	-- the sidewalk either side, open at the ramp, or where a flare takes over, running right to it (the second half a level
	-- step over the first, so where they overlap round the return's centre, none lies in one plane with the other)
	local left, right = flares[-1], flares[1]
	local before = table.move(line, 1, if left then m - 1 else m, 1, {})
	if left then
		table.insert(before, left.cut)
	end
	local after = if right then { right.cut } else {}
	table.move(line, if right then m + 2 else m + 1, #line, #after + 1, after)
	if #before >= 2 then
		made += emitBarrier(parent, tpl, before, table.create(#before, 0), false, mirror,
			{ start = joins.start, flushFinish = left ~= nil }, 0.01)
	end
	if #after >= 2 then
		made += emitBarrier(parent, tpl, after, table.create(#after, 0), false, mirror,
			{ finish = joins.finish, flushStart = right ~= nil }, 0.0125)
	end
	return made
end

-- Where a Detailed sidewalk's ramp goes for a crosswalk across b0..b1 along a road (see Plan2.walkRamp, buildJoined): the
-- ramp over r0..r1 and its flares F long either side, a little in from the crosswalk's sides; nil where it's too narrow.
function Plan2.rampSpan(b0: number, b1: number): (number?, number?, number?)
	local room = b1 - b0 - 1
	if room < 2 then
		return nil, nil, nil
	end
	local F = math.min(1.5, (room - 1) / 2)
	return b0 + 0.5 + F, b1 - 0.5 - F, F
end

-- How deep a Detailed sidewalk's ramp (tpl.ramp, see sidewalkTemplate) reaches in from the curb: half the sidewalk's width,
-- clear of what stands on its back (keep: an edge barrier's width).
function Plan2.rampDepth(ramp: any, keep: number): number
	return math.min(ramp.w / 2, ramp.w - keep - 0.25)
end

-- A Detailed sidewalk's ramp where a crosswalk meets it (see sidewalkTemplate, buildJoined), on a straight curb from A to
-- B (at the road's surface; n the way in from the curb), the sidewalk either side stopping square F further out: as
-- Plan2.cornerRamp lays one on a corner, a ramp down to the road sloping up from the curb to the sidewalk's top Dr in
-- (Plan2.rampDepth), the landing behind it level with the sidewalk out to its back, a block under them and the tactile
-- pad (Plan2.rampPad); and either side a flare along the curb: a sloping triangle from the curb F out at the sidewalk's
-- top down to the ramp's foot and up to its top corner, and a level one filling in to the sidewalk's square end behind
-- it. Returns the part count, or nil where there's no room.
function Plan2.walkRamp(parent: any, tpl: any, A: any, B: any, n: any, F: number, keep: number): number?
	local ramp = tpl.ramp
	-- (where the curb climbs, or the road being built leans, all of it lies in that plane)
	local right, upright = Banking.frame((B - A).Unit, (A + B) / 2)
	local leaning = math.abs(B.Y - A.Y) > 0.01 or math.abs(right.Y) > 1e-3
	local a = if leaning then B - A else Vector3.new(B.X - A.X, 0, B.Z - A.Z)
	local L, Dr = a.Magnitude, Plan2.rampDepth(ramp, keep)
	if L < 0.5 or Dr < 0.5 then
		return nil
	end
	a /= L
	n = Vector3.new(n.X, 0, n.Z).Unit
	if leaning then
		n = if right:Dot(n) < 0 then -right else right
	end
	local up, h = if leaning then upright else Vector3.yAxis, ramp.h
	local top = h + 0.01
	local made = 0
	local base, xAxis = if leaning then A else Vector3.new(A.X, (A.Y + B.Y) / 2, A.Z), up:Cross(n)
	-- a copy of proto spanning x0..x1 along the curb (from A), z0..z1 in from it and y0..y1 up from it
	local function block(proto: any, name: string, x0: number, x1: number, z0: number, z1: number, y0: number, y1: number): any
		local p = proto:Clone()
		p.Name = name
		p.Size = Vector3.new(x1 - x0, y1 - y0, z1 - z0)
		p.CFrame = CFrame.fromMatrix(base + a * ((x0 + x1) / 2) + n * ((z0 + z1) / 2) + up * ((y0 + y1) / 2), xAxis, up, n)
		p.Parent = parent
		made += 1
		return p
	end
	-- (a WedgePart's high side is its +Z, toward the back here; its low side on the curb)
	local slope = block(ramp.slope, "CurbRamp", 0, L, 0, Dr, 0, top)
	for _, s in { -1, 1 } do
		local foot = base + a * (if s < 0 then 0 else L)
		local out, corner = foot + a * (s * F) + up * top, foot + n * Dr + up * top
		made += emitTriangle(parent, ramp.slope, out, foot, corner, top + 0.01, "CurbRamp")
		-- (its bottom a hair over the block's under them, the two not in one plane)
		made += emitRightWedge(parent, ramp.slope, out + n * Dr, out, corner, top + ramp.down - 0.02, "CurbRamp")
	end
	-- (bare: an island's, see Plan2.slipIsland, standing in it, nothing under it or behind it)
	if not ramp.bare then
		local dh = math.max(ramp.down - 0.01, 0.02)
		block(ramp.under, "CurbRamp", -F, L + F, 0, Dr, -0.01 - dh, -0.01)
		block(ramp.under, "Sidewalk", -F, L + F, Dr, ramp.w, 0.0075 - ramp.down, h + 0.0075)
	end
	if ramp.pad then
		made += Plan2.rampPad(parent, ramp, slope, L, Dr, top, function(): boolean
			return true
		end)
	end
	return made
end

-- Fills corner c of approach ap: pavement out to its curb return (c.fill) and, where a sidewalk runs round it, the
-- sidewalk along the curb, carrying on from either road's (a corner between two roads stopping side by side is laid by
-- one of them, c.between.own), with an edge barrier carried on round it where both roads have one there (see
-- Plan2.cornerBarrier). A Detailed sidewalk's ramp at its middle, unless walked (one where the minor road's crosswalk
-- meets it past the corner instead, see Plan2.walkRamp); round a slip lane's corner, on the run where the crosswalk
-- across the slip lane lands (slipWalk: where it's laid, see Plan2.slipWalkRun), else none. Returns the part count.
local function layCorner(parent: any, src: any, ap: any, c: any, thickness: number, walked: boolean?, slipWalk: boolean?, bands: { any }?): number
	local line = curbLine(ap, c)
	-- (nor one left open, crossing a neighbour's: see RoadJoins' adjust)
	if not line or (c.between and not c.between.own) or c.open then
		return 0
	end
	local J = ap.major
	local made = emitJunctionFill(parent, src.wedge, ap, c.fill or {}, thickness, "Road")
	local function onJ(q: any): any
		return Vector3.new(q.X, surfaceHeight(J, q), q.Z)
	end
	local walk = cornerWalk(ap, c)
	-- (the minor road's sidewalk carried on along its edge to the return, where its end lies further out, see
	-- Plan2.edgeRuns; laid the way the return is, the curb return's centre on the far side)
	local runs: any = if walk then Plan2.edgeRuns(ap, c, bands) else {}
	local function runMirror(a: any, b: any): boolean
		local d = b - a
		return (c.o - a):Dot(Vector3.new(-d.Z, 0, d.X)) < 0
	end
	-- the barrier: on the sidewalk's back edge (or along the curb on the pavement, with no sidewalk round it) as the roads'
	-- stand on theirs, its runs those of the sidewalk under it, a hair over theirs (as the sidewalk is), mitred into them
	local bt, keep = src.barrier, 0
	if bt and Plan2.cornerBarrier(ap, c) and not Plan2.barrierFold(ap, c) then
		local shift = (if walk then S.SidewalkWidth else 0) - bt.hi
		local moved = table.clone(bt)
		moved.strips, moved.repeats = table.clone(bt.strips), table.clone(bt.repeats)
		for k, st in bt.strips do
			local s2 = table.clone(st)
			s2.x, s2.lo, s2.hi = st.x + shift, (st.lo or bt.lo) + shift, (st.hi or bt.hi) + shift
			moved.strips[k] = s2
		end
		for k, rp in bt.repeats do
			local r2 = table.clone(rp)
			r2.x = rp.x + shift
			moved.repeats[k] = r2
		end
		moved.lo, moved.hi = bt.lo + shift, bt.hi + shift
		local raise = Vector3.new(0, if walk then S.CurbHeight else 0, 0)
		local pts = table.create(#line)
		for k, q in line do
			pts[k] = q + raise
		end
		local d = line[2] - line[1]
		made += emitBarrier(parent, moved, pts, table.create(#pts, 0), false, (c.o - line[1]):Dot(Vector3.new(-d.Z, 0, d.X)) < 0, {
			start = (line[1] - onJ(c.tM + c.dirM)).Unit, finish = (onJ(c.tJ + c.dirJ) - line[#line]).Unit,
		}, 0.01)
		if runs.from then
			made += emitBarrier(parent, moved, { onJ(runs.from) + raise, onJ(runs.to) + raise }, { 0, 0 }, false,
				runMirror(runs.from, runs.to), {}, 0.01)
		end
		keep = if walk then bt.width else 0
	end
	if walk then
		local own = ap.minor.sidewalk[c.mSide * ap.dirIn]
		local beyond = if c.between then c.between.other else J
		-- (that road's sidewalk, or a template road's verge, that side: see TemplateRoad.walk)
		local tpl = if own
			then TemplateRoad.walk(ap.minor, c.mSide * ap.dirIn)
			else TemplateRoad.walk(beyond, if c.between then c.between.walkSide or 1 else ap.side)
		for _, r in ipairs(runs) do
			made += emitBarrier(parent, tpl, { onJ(r.a), onJ(r.b) }, { 0, 0 }, false, runMirror(r.a, r.b), {}, 0.01)
		end
		-- (carrying a template road's verge on, it runs on straight along that road's edge a little way first, or after:
		-- the verge stops square there, see TemplateRoad.LEAD, so its turn's mitres all lie within this)
		local leadIn = own and ap.minor.verge ~= nil
		local leadOut = if c.between then c.between.walk and c.between.other.verge ~= nil else J.verge ~= nil and J.sidewalk[ap.side]
		if leadIn then
			table.insert(line, 1, onJ(c.tM + c.dirM * TemplateRoad.LEAD))
		end
		if leadOut then
			table.insert(line, onJ(c.tJ + c.dirJ * TemplateRoad.LEAD))
		end
		local d = line[2] - line[1]
		local mirror = (c.o - line[1]):Dot(Vector3.new(-d.Z, 0, d.X)) < 0
		local joins: any = {}
		if own then
			-- coming along the minor road's edge
			joins.start = (line[1] - onJ(c.tM + c.dirM * (1 + (if leadIn then TemplateRoad.LEAD else 0)))).Unit
		end
		if (if c.between then c.between.walk else J.sidewalk[ap.side]) then
			joins.finish = (onJ(c.tJ + c.dirJ * (1 + (if leadOut then TemplateRoad.LEAD else 0))) - line[#line]).Unit
		end
		-- Detailed sidewalks (see sidewalkTemplate): the curb return's middle run a ramp down to the road (round a slip lane's
		-- corner, the run where the crosswalk across the slip lane lands, if it's laid: see Plan2.slipWalkRun)
		local first, last = if leadIn then 2 else 1, #line - (if leadOut then 1 else 0)
		-- (round a return too tight for it: the two roads' end square where their back edges meet, see Plan2.walkFold, and
		-- between them, from their curb corner to there, it's laid flat in the main strip's look, a hair over theirs)
		local fold = Plan2.walkFold(ap, c)
		if fold then
			local main = tpl.strips[1]
			for _, s in tpl.strips do
				if (s.hi or 0) - (s.lo or 0) > (main.hi or 0) - (main.lo or 0) then
					main = s
				end
			end
			if not main then
				return made
			end
			local x = Vector3.new(c.x.X, 0, c.x.Z)
			local dM, dJ = flatUnit(c.dirM), flatUnit(c.dirJ)
			-- (a hair over the roads' sidewalks; and over a neighboring corner's like this, which it can overlap, by its side)
			local top = main.y + main.size.Y / 2 + 0.01 + (if c.sgn > 0 then 0.005 else 0)
			local function lift(q: any): any
				return Vector3.new(q.X, surfaceHeight(J, q) + top, q.Z)
			end
			local wedge = Emit.wedgeOf(main.base)
			local P = lift(fold)
			local frontM, frontJ = lift(x + dM * (fold - x):Dot(dM)), lift(x + dJ * (fold - x):Dot(dJ))
			made += emitTriangle(parent, wedge, lift(x), frontM, P, main.size.Y, "Sidewalk")
			made += emitTriangle(parent, wedge, lift(x), P, frontJ, main.size.Y, "Sidewalk")
			return made
		end
		local at = if c.slip
			then (if slipWalk and c.walkRun then c.walkRun + first - 1 else nil)
			else first + (last - first - 1) // 2
		if tpl.ramp and last > first and not walked and at and not c.passes then
			local done = Plan2.cornerRamp(parent, tpl, line, at, c.o, joins, mirror, keep)
			if done then
				return made + done
			end
		end
		-- raised a hair over the sidewalks it carries on from, so their joints never lie in one plane
		made += emitBarrier(parent, tpl, line, table.create(#line, 0), false, mirror, joins, 0.01)
	end
	return made
end

-- (where the major road climbs past it, all of it leans as that does; and where that itself leans there, for a third road close by, as its sidewalks do)
local function emitCorner(parent: any, src: any, ap: any, c: any, ...: any): number
	local J, u = ap.major, flatUnit(c.dirJ)
	if not (ap.minor.tilted or J.tilted) or J.verge or ap.minor.verge then
		return layCorner(parent, src, ap, c, ...)
	end
	local x = Vector3.new(c.x.X, 0, c.x.Z)
	local at = Vector3.new(x.X, surfaceHeight(J, x), x.Z)
	local up = u * ((surfaceHeight(J, x + u * 2) - surfaceHeight(J, x - u * 2)) / 4)
	local lean = Banking.bankAt(J.pd, at)
	if lean ~= 0 then
		up += Vector3.new(-u.Z, 0, u.X) * (lean * if u:Dot(J.pd.segs[J.hp.project(x).seg or 1].d) < 0 then -1 else 1)
	end
	if up.Magnitude < 1e-3 then
		return layCorner(parent, src, ap, c, ...)
	end
	return Banking.across(at, up.Unit, up.Magnitude, 150, layCorner, parent, src, ap, c, ...)
end

-- The Platform under corner c of approach ap (the minor road's, pf = its makers, see prepareSources): the corner's
-- pavement again, lowered by its thickness (as emitPlatform lays it under the road's own pieces), and a strip out from
-- the curb under the sidewalk round it and the overhang (a hair in from the sidewalks' platforms beside it, which it
-- runs into, so their sides don't lie in one plane). Their bottoms clear the roads' (the major's at 0, the minor's
-- 0.05 up): the pavement's 0.1 up, the strip's 0.15. Returns the part count.
local function emitCornerPlatform(parent: any, pf: any, ap: any, c: any, thickness: number): number
	local line = curbLine(ap, c)
	if not line or (c.between and not c.between.own) or c.open then
		return 0
	end
	local J = ap.major
	local depth = math.max(S.PlatformDepth, 0.05)
	local made = emitJunctionFill(parent, pf.part("Wedge"), ap, c.fill or {}, thickness, "Platform", true,
		math.max(depth - 0.1, 0.05))
	local walk = 0
	if cornerWalk(ap, c) then
		local own = ap.minor.sidewalk[c.mSide * ap.dirIn]
		walk = if own
			then TemplateRoad.walkWidth(ap.minor, c.mSide * ap.dirIn)
			else TemplateRoad.walkWidth(if c.between then c.between.other else J, if c.between then c.between.walkSide or 1 else ap.side)
	end
	local w = walk + (if math.abs(S.PlatformOverhang) < 0.05 then -0.05 else S.PlatformOverhang) - 0.02
	if w > 0.05 then
		local d = line[2] - line[1]
		local mirror = (c.o - line[1]):Dot(Vector3.new(-d.Z, 0, d.X)) < 0
		made += emitBarrier(parent, pf.edge(w, platformRise(pf, 0.15)), line, table.create(#line, 0), false, mirror, nil, 0.15)
	end
	return made
end

return {
	emitCorner = emitCorner,
	emitCornerPlatform = emitCornerPlatform,
}
