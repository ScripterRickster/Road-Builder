--[[
	CurveFit: Geometry: a road's frame and height levels, the Smooth Climbing Bends and Simplify options, sampling the
	waypoints as a spline and fitting it with the fewest chords (fitPath), splitting long pieces and filleting
	sharp corners.
]]

local Config = require(script.Parent.Config)

local MAX_PART = Config.MAX_PART
local S = Config.S
local Tuning = Config.Tuning

-- A road's heights round a bend tight for its width (see sampleSpline): stretches whose inner edge runs less than
-- FREE_EDGE of the centerline's length climb less, down to MIN_SHARE of the road's grade.
local FREE_EDGE = 0.5
local MIN_SHARE = 0.02

--------------------------------------------------------------------------------
-- Geometry
--------------------------------------------------------------------------------

-- Right/up vectors for a road heading along d (no banking).
local function frameFor(d: any): (any, any)
	local r = d:Cross(Vector3.yAxis)
	if r.Magnitude < 1e-3 then
		r = Vector3.xAxis - d * d.X
	end
	r = r.Unit
	return r, r:Cross(d)
end

-- Height step for piece i of count, so neighbours that overlap at bends never share a plane (odd loops need 3).
local function levelOf(i: number, count: number, closed: boolean): number
	if closed and i == count and count % 2 == 1 and count > 1 then
		return 2
	end
	return i % 2
end

-- Whether a Generated road fills climbing bends with wedges instead of leaving steps (a road mesh or a marking
-- texture can't be carried onto wedges).
local function smoothSlopes()
	return S.Style == "Generated" and S.SmoothSlopes and not S.RoadMesh and S.MarkingStyle ~= "Texture"
end

-- The Max Bend (radians): the most neighbouring faces of a smooth road may differ in tilt.
local function smoothBend()
	return math.rad(math.clamp(tonumber(S.SmoothAngle) or 2, 0.25, 30))
end

-- How fitPath lays out a road halfWidth wide: the Max Bend (radians; nil unless climbing bends are laid as
-- triangles) and, with Simplify Curves & Inclines, { turn = the most of a curve one piece may take (radians), cap =
-- the most it may cut a corner by } (else nil). Simplified, crests and climbing bends may fold by up to half a step.
local function fitOptions(halfWidth: number): (number?, any)
	local bend = if smoothSlopes() then smoothBend() else nil
	if not S.Simplify then
		return bend, nil
	end
	local turn = math.rad(math.clamp(tonumber(S.SimplifyAngle) or 12, 1, 45))
	return if bend then math.max(bend, turn / 2) else nil, { turn = turn, cap = halfWidth / 4 }
end

-- lead (optional, see computePath): lead.start / lead.finish = the way an open curve must leave its first point / arrive
-- at its last (unit): that end span is a cubic leaving (arriving) exactly that way, meeting the rest smoothly.
-- lead.gentle.start / .finish: it turns off that way at once, never first to its other side (a railway track branching off
-- another: see Switches). reach
-- (optional) = how far the road reaches out to either side of the curve (its sidewalks too): a climb is kept off bends
-- too tight for that (see the heights below). chordEnds: an open curve's free ends (none carrying on from another road)
-- leave its first point and arrive at its last along its own first and last spans, as those points were placed from
-- their neighbours, laid as a lead's are (so the road never arrives turned on past its last span, as an end span curving
-- on like an arc would, nor turns tighter than reach where it can help it).
local function splineOf(pts: any, closed: boolean, lead: any?, reach: number?, chordEnds: boolean?): (any, any)
	local n = #pts
	local spans = if closed then n else n - 1
	-- Open ends use p3 mirrored across the end span's bisector, so end spans curve like arcs without an S-wiggle.
	local function mirror(p, a, b)
		local u = (b - a).Unit
		return p - u * (2 * (p - (a + b) / 2):Dot(u))
	end
	local function P(i)
		if closed then
			return pts[(i - 1) % n + 1]
		elseif i < 1 then
			return if n >= 3 then mirror(pts[3], pts[1], pts[2]) else pts[1]
		elseif i > n then
			return if n >= 3 then mirror(pts[n - 2], pts[n - 1], pts[n]) else pts[n]
		end
		return pts[i]
	end
	-- the point a fraction u along span i (centripetal knots: no cusps or self-loops between unevenly spaced waypoints)
	local function crPoint(i: number, u: number): any
		local p0, p1, p2, p3 = P(i - 1), P(i), P(i + 1), P(i + 2)
		local t1 = math.max((p1 - p0).Magnitude, 1e-4) ^ 0.5
		local t2 = t1 + math.max((p2 - p1).Magnitude, 1e-4) ^ 0.5
		local t3 = t2 + math.max((p3 - p2).Magnitude, 1e-4) ^ 0.5
		local t = t1 + (t2 - t1) * u
		local a1 = p0 * ((t1 - t) / t1) + p1 * (t / t1)
		local a2 = p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
		local a3 = p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
		local b1 = a1 * ((t2 - t) / t2) + a2 * (t / t2)
		local b2 = a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
		return b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1))
	end
	-- (in plan, unit)
	local function flatWay(v: any): any
		local f = Vector3.new(v.X, 0, v.Z)
		return if f.Magnitude > 1e-9 then f.Unit else Vector3.xAxis
	end
	-- the turn in plan from way a to way b (radians, signed: left > 0)
	local function turnBetween(a: any, b: any): number
		return math.atan2(a.Z * b.X - a.X * b.Z, a.X * b.X + a.Z * b.Z)
	end
	-- the ways the curve's ends must run (see chordEnds), as a lead's: { start, finish, radius }, or nil
	local ends: any = if lead and not closed and (lead.start or lead.finish) then lead else nil
	if chordEnds and not closed and n >= 3 then
		ends = {
			start = if lead and lead.start then lead.start else flatWay(pts[2] - pts[1]),
			finish = if lead and lead.finish then lead.finish else flatWay(pts[n] - pts[n - 1]),
			radius = (lead and lead.radius) or reach, gentle = lead and lead.gentle,
		}
	end
	-- how tight a span may turn round where it must turn back (see spanAt)
	local uTurn = if ends and ends.radius then 1.25 * ends.radius else 0
	-- The circular arc leaving p along t (in plan, unit) to q: the point a fraction u along it, its length and radius
	-- (math.huge where straight).
	local function arcOf(p: any, q: any, t: any): ((number) -> any, number, number)
		local c = Vector3.new(q.X - p.X, 0, q.Z - p.Z)
		local half = if c.Magnitude > 1e-9 then turnBetween(t, c.Unit) else 0
		if math.abs(half) < 1e-5 then
			return function(u: number): any
				return p + (q - p) * u
			end, c.Magnitude, math.huge
		end
		local radius = c.Magnitude / (2 * math.sin(half))
		local side = Vector3.new(t.Z, 0, -t.X)
		return function(u: number): any
			local angle = 2 * half * u
			local at = p + t * (radius * math.sin(angle)) + side * (radius * (1 - math.cos(angle)))
			return Vector3.new(at.X, p.Y + (q.Y - p.Y) * u, at.Z)
		end, math.abs(2 * half * radius), math.abs(radius)
	end
	-- Two circular arcs from a (leaving along t0) to b (arriving along t1) meeting smoothly (a biarc: one arc where the
	-- two ways allow), reaching out along t0 and t1 as far as keeps the tighter one widest: the point a fraction u along
	-- them, that radius, and how far they turn in all (radians); nil where they would swing round further than such a
	-- span should.
	local function biarcOf(a: any, b: any, t0: any, t1: any): (((number) -> any)?, number, number)
		local v = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local vt = v:Dot(t0 + t1)
		local den = 2 * (1 - t0:Dot(t1))
		-- (reaching out equally far, d, along both)
		local d = if den < 1e-6
			then v:Dot(v) / math.max(4 * v:Dot(t1), 1e-6)
			else (-vt + math.sqrt(math.max(vt * vt + den * v:Dot(v), 0))) / den
		if not (d > 1e-6 and d < 4 * v.Magnitude) then
			return nil, 0, math.pi
		end
		local best: any, bestRadius = nil, -1
		for _, ratio in { 1, 0.7, 1 / 0.7, 0.5, 2, 0.35, 1 / 0.35, 0.25, 4 } do
			-- (out d0 along t0, then as far along t1 as the two arcs need to meet)
			local d0 = d * ratio
			local d1 = (v:Dot(v) - 2 * d0 * v:Dot(t0)) / (2 * v:Dot(t1) + 2 * d0 * (1 - t0:Dot(t1)))
			if d1 > 1e-6 and d1 < 4 * v.Magnitude then
				local q0, q1 = a + t0 * d0, b - t1 * d1
				local m = q0 + (q1 - q0) * (d0 / (d0 + d1))
				m = Vector3.new(m.X, (a.Y + b.Y) / 2, m.Z)
				local tm = if Vector3.new(q1.X - q0.X, 0, q1.Z - q0.Z).Magnitude > 1e-9 then flatWay(q1 - q0) else t0
				local first, l1, r1 = arcOf(a, m, t0)
				local second, l2, r2 = arcOf(m, b, tm)
				if math.min(r1, r2) > bestRadius * 1.02 then
					best, bestRadius = { first, l1, second, l2, l1 / r1 + l2 / r2 }, math.min(r1, r2)
				end
			end
		end
		if not best then
			return nil, 0, math.pi
		end
		local first, l1, second, l2 = best[1], best[2], best[3], best[4]
		return function(u: number): any
			local s = u * (l1 + l2)
			local p = if s <= l1 and l1 > 1e-9 then first(s / l1) else second((s - l1) / math.max(l2, 1e-9))
			return Vector3.new(p.X, a.Y + (b.Y - a.Y) * u, p.Z)
		end, bestRadius, best[5]
	end
	-- A Hermite cubic from a (leaving along t0) to b (arriving along t1), its ends pulled as far as an arc's for the turn
	-- it makes (else a big turn bunches up tight at its ends): the point a fraction u along it. One turning more than 120
	-- degrees, more than a cubic can follow, is split at the middle of the arc leaving a along t0 through b (there it runs
	-- along the chord).
	local function hermiteOf(a: any, b: any, t0: any, t1: any, depth: number?): (number) -> any
		local deep = depth or 0
		local c = flatWay(b - a)
		local into = turnBetween(t0, c)
		local len = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
		local turn = into + turnBetween(c, t1)
		if math.abs(turn) > math.rad(120) and math.abs(into) > 1e-3 and deep < 5 then
			local radius = len / (2 * math.max(math.abs(math.sin(into)), 0.05))
			local side = t0 - c * t0:Dot(c)
			local bulge = if side.Magnitude > 1e-9 then side.Unit else Vector3.zero
			local m = (a + b) / 2 + bulge * (radius * (1 - math.cos(into)))
			local first, second = hermiteOf(a, m, t0, c, deep + 1), hermiteOf(m, b, c, t1, deep + 1)
			return function(u: number): any
				if u < 0.5 then
					return first(2 * u)
				end
				return second(2 * u - 1)
			end
		end
		local theta = math.min(math.abs(turn), 2.6)
		local pull = len * (if theta > 1e-3 then 2 * math.tan(theta / 4) / math.sin(theta / 2) else 1)
		return function(u: number): any
			local u2, u3 = u * u, u * u * u
			return a * (2 * u3 - 3 * u2 + 1) + t0 * (pull * (u3 - 2 * u2 + u)) + b * (3 * u2 - 2 * u3)
				+ t1 * (pull * (u3 - u2))
		end
	end
	-- The span from a to b, leaving a along ta and arriving at b along tb (ways in plan; either may be nil, free: as an
	-- arc would, or along a turn back's straight), as the point a fraction u along it: a Hermite cubic (see hermiteOf),
	-- or a biarc where that runs clearly rounder (a cubic between ways far apart hooks tight at one end). Where b lies back past
	-- a's side, an arc through it would swing far out, so the road turns back round a circle instead, then runs on to b:
	-- a hairpin half as wide as b lies out to the side, or tighter (to uTurn) where that turns less in all (each stud
	-- tighter counting as 4 degrees); where b must be reached so (arriving along tb, a lies back past its side), the span
	-- is laid the same way from b.
	local function shapeOf(a: any, b: any, ta: any?, tb: any?, depth: number?): (number) -> any
		local deep = depth or 0
		if not ta then
			local from = shapeOf(b, a, -tb, nil, deep)
			return function(u: number): any
				return from(1 - u)
			end
		end
		local c = flatWay(b - a)
		local len = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
		-- whether the span, leaving along t for a point len away along `way`, turns back (that point lying outside the
		-- circle it turns round, the arc through it being wider; to a free end, only where that arc would be wider than
		-- 0.6 len, else it is that arc), and round how wide a circle at most
		local function turnsBack(t: any, way: any, free: boolean): (boolean, number, number)
			local angle = turnBetween(t, way)
			local across = math.abs(math.sin(angle))
			local wide = math.max(uTurn, len * across / 2)
			return math.abs(angle) > math.pi / 2 and uTurn > 0 and deep < 5 and len > 2 * wide * 1.01 * across
				and not (free and across >= 1 / 1.2), angle, wide
		end
		local leaving, into, widest = turnsBack(ta, c, tb == nil)
		if not leaving and tb and (turnsBack(-tb, -c, false)) then
			local from = shapeOf(b, a, -tb, -ta, deep + 1)
			return function(u: number): any
				return from(1 - u)
			end
		end
		local t0 = flatWay(ta)
		if leaving then
			local nrm = Vector3.new(t0.Z, 0, -t0.X) * (if into >= 0 then 1 else -1)
			-- the circle `back` across: where it leaves for b, the way it leaves, how far round it turns, and how long the
			-- straight on to b
			local function circle(back: number): (any, any, number, number)
				local o = a + nrm * back
				local w = Vector3.new(b.X - o.X, 0, b.Z - o.Z)
				local straight = math.sqrt(math.max(w.Magnitude ^ 2 - back * back, 0))
				local theta = (math.atan2(w:Dot(nrm), w:Dot(t0)) + math.atan2(back, straight)) % (2 * math.pi)
				local t = o + (t0 * math.sin(theta) - nrm * math.cos(theta)) * back
				return t, t0 * math.cos(theta) + nrm * math.sin(theta), theta, straight
			end
			local back, best = widest, math.huge
			for k = 4, 0, -1 do
				local r = uTurn + (widest - uTurn) * k / 4
				local t, way, theta = circle(r)
				local least, turned = r, theta
				if tb then
					local _, rest, more = biarcOf(t, b, way, flatWay(tb))
					least, turned = math.min(r, rest), theta + more
				end
				local cost = math.deg(turned) + 4 * math.max(widest - least, 0) + 20 * math.max(uTurn - least, 0)
				if cost < best - 1e-6 then
					back, best = r, cost
				end
			end
			local t, way, theta, straight = circle(back)
			local split = back * theta / math.max(back * theta + straight, 1e-6)
			t = Vector3.new(t.X, a.Y + (b.Y - a.Y) * split, t.Z)
			local o = a + nrm * back
			local rest = shapeOf(t, b, way, tb or way, deep + 1)
			return function(u: number): any
				if u < split then
					local angle = theta * u / split
					local p = o + (t0 * math.sin(angle) - nrm * math.cos(angle)) * back
					return Vector3.new(p.X, a.Y + (b.Y - a.Y) * u, p.Z)
				end
				return rest((u - split) / math.max(1 - split, 1e-6))
			end
		end
		local arrive = flatWay(tb or (c * (2 * t0:Dot(c)) - t0))
		local cubic = hermiteOf(a, b, t0, arrive)
		local arcs, round = biarcOf(a, b, t0, arrive)
		if arcs then
			-- (the cubic's tightest radius, in plan)
			local least, prev: any, way: any = math.huge, nil, nil
			for k = 0, 32 do
				local p = cubic(k / 32)
				p = Vector3.new(p.X, 0, p.Z)
				local step = if prev then p - prev else nil
				if step and step.Magnitude > 1e-6 then
					if way then
						local bend = math.acos(math.clamp(way:Dot(step.Unit), -1, 1))
						if bend > 1e-6 then
							least = math.min(least, step.Magnitude / bend)
						end
					end
					way = step.Unit
				end
				prev = p
			end
			if round > 1.05 * least then
				return arcs
			end
		end
		return cubic
	end
	-- span i leaving and arriving along ta and tb (see shapeOf, which lays a span out from its start: one ending on a
	-- joint at its far end only is laid from there, so a road's two ends join alike)
	local function spanOf(i: number, ta: any?, tb: any?): (number) -> any
		local a, b = P(i), P(i + 1)
		if ends and ends.finish and not closed and i == spans and tb and not (i == 1 and ends.start) then
			local from = shapeOf(b, a, -tb, if ta then -ta else nil)
			return function(u: number): any
				return from(1 - u)
			end
		end
		return shapeOf(a, b, ta, tb)
	end
	-- spans next to an end with a set way (a lead, or a free end along its own span with chordEnds): { way out of their
	-- first point, way into their last } (in plan, see spanAt). dirs[k] = the way the curve must run through waypoint k:
	-- that way at an end; next to it, the way that keeps the spans either side roundest where running along the curve
	-- there would turn them tighter than ends.radius (folding the road over on itself). Elsewhere it runs along the
	-- curve (free ends without chordEnds: like an arc). Heights are laid after.
	local hermite: { [number]: any } = {}
	if ends then
		local function chord(a: any, b: any): any
			return flatWay(b - a)
		end
		local function mirrored(t: any, a: any, b: any): any
			local c = chord(a, b)
			return c * (2 * t:Dot(c)) - t
		end
		-- the way the curve runs through waypoint k (between the end spans)
		local function through(k: number): any
			return chord(crPoint(k - 1, 1 - 1e-3), crPoint(k, 1e-3))
		end
		-- the tightest radius (in plan) of span i leaving along ta and arriving along tb, and how far it turns in all
		-- (radians); no further along it than where past(those so far) says so
		local function tightest(i: number, ta: any, tb: any, past: (number, number) -> boolean): (number, number)
			local prev: any, way: any, least, total = nil, nil, math.huge, 0
			local at = spanOf(i, ta, tb)
			for k = 0, 48 do
				local p = at(k / 48)
				p = Vector3.new(p.X, 0, p.Z)
				local step = if prev then p - prev else nil
				if step and step.Magnitude > 1e-6 then
					if way then
						local turn = math.acos(math.clamp(way:Dot(step.Unit), -1, 1))
						total += turn
						if turn > 1e-6 then
							least = math.min(least, step.Magnitude / turn)
						end
						if past(least, total) then
							break
						end
					end
					way = step.Unit
				end
				prev = p
			end
			return least, total
		end
		local dirs: { [number]: any } = {
			[1] = if ends.start then flatWay(ends.start) else nil,
			[n] = if ends.finish then flatWay(ends.finish) else nil,
		}
		-- An end span whose other waypoint lies so near beside the joint (or behind it) that the arc out of the joint
		-- through it turns within 15% of as tight as folds the road over (ends.radius), as any curve reaching it would:
		-- it runs straight instead, and computePath lays the end's straight piece out of the joint and the corner after
		-- it, as without Smooth. (Never a free end's: its way runs straight to its neighbour.)
		local straight: { [number]: boolean } = {}
		for _, e in { { 1, 2, 1 }, { n, n - 1, spans } } do
			local way = dirs[e[1]]
			if way and ends.radius then
				way = if e[1] == 1 then way else -way
				local to = pts[e[2]] - pts[e[1]]
				local len = Vector3.new(to.X, 0, to.Z).Magnitude
				if len < 2 * 1.15 * ends.radius * math.abs(math.sin(turnBetween(way, flatWay(to)))) then
					straight[e[3]] = true
				end
			end
		end
		-- the ways span i leaves pts[i] and arrives at pts[i + 1] (nil at a free end of the road: see spanAt)
		local function ways(i: number): (any, any)
			if straight[i] then
				local c = chord(pts[i], pts[i + 1])
				return c, c
			end
			local ta = dirs[i] or (if i > 1 then through(i) else nil)
			local tb = dirs[i + 1] or (if i + 1 < n then through(i + 1) else nil)
			return ta, tb
		end
		-- how the spans either side of waypoint k run with the curve going through it along t: as a cost, the degrees
		-- they turn in all, more where they turn tighter than a little wider than ends.radius (up to 150), far more where
		-- tighter than that (folding the road over on itself), the more the tighter; and whether they are round enough.
		-- most (optional): one that costs as much isn't wanted, whatever more it costs. (It only grows along the spans: no
		-- further than where it does. Most ways round are that bad from the start, and there are many of them to try.)
		local outer = ends.radius or 0
		local wide = 1.25 * outer
		local function costOf(least: number, total: number): number
			local short = if least >= wide then 0
				elseif least >= outer then 150 * (wide - least) / math.max(wide - outer, 1e-6)
				else 1000 + 100 * (outer - least)
			return math.deg(total) + short
		end
		local function roundness(k: number, t: any?, most: number?): (number, boolean)
			local kept = dirs[k]
			dirs[k] = t
			local least, total = math.huge, 0
			for _, i in { k - 1, k } do
				local ta, tb = ways(i)
				local r, turned = tightest(i, ta, tb, function(low: number, sum: number): boolean
					return most ~= nil and costOf(math.min(least, low), total + sum) >= most
				end)
				least, total = math.min(least, r), total + turned
				if most and costOf(least, total) >= most then
					break
				end
			end
			dirs[k] = kept
			return costOf(least, total), least >= wide
		end
		-- waypoint k beside the end at waypoint e: the way along the curve, unless another costs less (by 45 degrees,
		-- where that is round enough): one between it and the way an arc from e would take, or any way round (where the
		-- end turns back, often the way back along the turn's straight)
		local function choose(k: number, e: number)
			if dirs[k] or k <= 1 or k >= n then
				return
			end
			local natural = through(k)
			if ends.gentle and ends.gentle[if e < k then "start" else "finish"] then
				-- (seen from the joint out: a cubic arriving there turned over three times as far as the way straight to it first
				-- swings out to the other side; at twice as far, it's a plain arc)
				local out = if e < k then 1 else -1
				local from = dirs[e] * out
				local to, turned = turnBetween(from, chord(pts[e], pts[k])), turnBetween(from, natural * out)
				if to * turned > 0 and math.abs(turned) > 2.3 * math.abs(to) then
					local angle = 2.3 * to
					dirs[k] = (from * math.cos(angle) + Vector3.new(from.Z, 0, -from.X) * math.sin(angle)) * out
					return
				end
			end
			local arc = if e < k then mirrored(dirs[e], pts[e], pts[k]) else mirrored(dirs[e], pts[k], pts[e])
			local h0 = math.atan2(natural.Z, natural.X)
			local dh = (math.atan2(arc.Z, arc.X) - h0 + math.pi) % (2 * math.pi) - math.pi
			local headings = {}
			for step = 1, 16 do
				table.insert(headings, h0 + dh * step / 16)
			end
			for step = 1, 23 do
				table.insert(headings, h0 + 2 * math.pi * step / 24)
			end
			local cost, round = roundness(k, nil)
			local best, bestCost = nil, cost - (if round then 45 else 0)
			-- (none costs less than nothing)
			for _, h in if bestCost > 1e-6 then headings else {} do
				Config.rest()
				local t = Vector3.new(math.cos(h), 0, math.sin(h))
				local c = roundness(k, t, bestCost - 1e-6)
				if c < bestCost - 1e-6 then
					best, bestCost = t, c
				end
			end
			dirs[k] = best
		end
		if ends.start then
			choose(2, 1)
		end
		if ends.finish then
			choose(n - 1, n)
		end
		for i = 1, spans do
			if dirs[i] or dirs[i + 1] then
				hermite[i] = table.pack(ways(i))
			end
		end
	end

	local total = 0
	for i = 1, spans do
		total += (P(i + 1) - P(i)).Magnitude
	end
	local step = math.max(1, total / 20000)

	-- spanStart[i] = index of span i's first sample, which lies on pts[i]
	local out, spanStart = {}, table.create(spans)
	for i = 1, spans do
		Config.rest()
		spanStart[i] = #out + 1
		local a, b = P(i), P(i + 1)
		local len = (b - a).Magnitude
		local h = hermite[i]
		local at = if h then spanOf(i, h[1], h[2]) else nil
		if at then
			-- (as many samples as its length round the curve takes: a turn back runs far longer than its chord)
			local prev, along = a, 0
			for k = 1, 32 do
				local q = at(k / 32)
				along += (q - prev).Magnitude
				prev = q
			end
			len = math.max(len, along)
		end
		local steps = math.max(1, math.ceil(len / step))
		for k = 0, steps - 1 do
			local u = k / steps
			if at then
				table.insert(out, at(u))
			else
				table.insert(out, crPoint(i, u))
			end
		end
	end
	if not closed then
		table.insert(out, pts[n])
	end

	-- Heights: the spline above can swing past its waypoints (a road between two points on the ground, climbing to
	-- a bridge after them, would dip into the ground first). So they are redone as a shape-preserving cubic (PCHIP)
	-- over the distance along the road in plan: each span stays between the heights of its two waypoints, and a
	-- waypoint higher or lower than both neighbours is the top or bottom, levelling out there.
	-- With reach, that distance runs along the road's inner edge where a bend is tight for the road: that edge runs
	-- shorter than the centerline there (on a bend tighter than reach it folds over itself into a sharp corner), so a
	-- climb round it would stand the edge up steep, the pieces along it tilting into thin steep slivers. A stretch whose
	-- inner edge runs less than FREE_EDGE of its length counts for that share of FREE_EDGE (at least MIN_SHARE): the road
	-- climbs less round the bend and more on straighter ground either side, its inner edge never more than 1 / FREE_EDGE
	-- as steep as the road. Waypoints keep their heights, and roads without such bends are laid just the same.
	Config.rest()
	local count = #out
	local turnAt = table.create(count, 0)
	if reach then
		for k = 1, count do
			local before = if k > 1 then k - 1 elseif closed then count else nil
			local after = if k < count then k + 1 elseif closed then 1 else nil
			if before and after then
				local a, b, c = out[before], out[k], out[after]
				local d1, d2 = Vector3.new(b.X - a.X, 0, b.Z - a.Z), Vector3.new(c.X - b.X, 0, c.Z - b.Z)
				if d1.Magnitude > 1e-6 and d2.Magnitude > 1e-6 then
					turnAt[k] = turnBetween(d1.Unit, d2.Unit)
				end
			end
		end
	end
	-- the share of the stretch ds long from sample ka to kb that counts towards the climb
	local function share(ka: number, kb: number, ds: number): number
		if not reach or ds < 1e-6 then
			return 1
		end
		local ta, tb = turnAt[ka], turnAt[kb]
		local function cut(t: number): number
			return math.tan(math.min(math.max(t, 0), 3) / 2)
		end
		local inner = ds - reach * math.max(cut(ta) + cut(tb), cut(-ta) + cut(-tb))
		return math.clamp(inner / ds / FREE_EDGE, MIN_SHARE, 1)
	end
	local spanLen, dist = table.create(spans, 0), table.create(#out, 0)
	for i = 1, spans do
		local first, last = spanStart[i], if i < spans then spanStart[i + 1] else (if closed then #out + 1 else #out)
		for k = first + 1, last do
			local kb = if k > #out then 1 else k
			local a, b = out[k - 1], out[kb]
			local ds = math.sqrt((b.X - a.X) ^ 2 + (b.Z - a.Z) ^ 2)
			dist[k] = dist[k - 1] + ds * share(k - 1, kb, ds)
		end
		spanLen[i] = dist[last] - dist[first]
		-- distance within the span, from its first sample
		for k = first + 1, math.min(last, #out) do
			dist[k] -= dist[first]
		end
		dist[first] = 0
	end
	Config.rest()
	local slope = table.create(spans, 0)
	for i = 1, spans do
		local h = math.max(spanLen[i], 1e-3)
		slope[i] = (P(i + 1).Y - P(i).Y) / h
	end
	local function pchip(d0, d1, h0, h1)
		if d0 * d1 <= 0 then
			return 0
		end
		local w1, w2 = 2 * h1 + h0, h1 + 2 * h0
		return (w1 + w2) / (w1 / d0 + w2 / d1)
	end
	local tangent = table.create(n, 0)
	for v = 1, n do
		local before = if v > 1 then v - 1 elseif closed then spans else nil
		local after = if v <= spans then v else nil
		if before and after then
			tangent[v] = pchip(slope[before], slope[after], spanLen[before], spanLen[after])
		elseif after or before then
			-- an open end: the one-sided three-point estimate, kept from overshooting
			local s1 = after or before
			local s2 = if after then (if after < spans then after + 1 else nil) else (if before > 1 then before - 1 else nil)
			local d1 = slope[s1]
			local m = d1
			if s2 then
				local h1, h2, d2 = spanLen[s1], spanLen[s2], slope[s2]
				m = ((2 * h1 + h2) * d1 - h1 * d2) / math.max(h1 + h2, 1e-3)
				if m * d1 <= 0 then
					m = 0
				elseif d1 * d2 <= 0 and math.abs(m) > math.abs(3 * d1) then
					m = 3 * d1
				end
			end
			tangent[v] = m
		end
	end
	if lead and not closed then
		-- (grades at the ends run along the road, the tangents along the distance counted, see share)
		local function endShare(ka: number, kb: number): number
			local a, b = out[ka], out[kb]
			return share(ka, kb, math.sqrt((b.X - a.X) ^ 2 + (b.Z - a.Z) ^ 2))
		end
		local startShare, finishShare = endShare(1, math.min(2, count)), endShare(math.max(count - 1, 1), count)
		-- an end carrying on from another road leaves at its grade, as far as the heights stay between the waypoints
		local function grade(d: any, secant: number, w: number): number
			local flat = math.sqrt(d.X * d.X + d.Z * d.Z)
			local g = if flat > 1e-3 then d.Y / flat / w else 0
			return if g * secant <= 0 then 0 else math.sign(g) * math.min(math.abs(g), 3 * math.abs(secant))
		end
		if lead.start then
			tangent[1] = grade(lead.start, slope[1], startShare)
		end
		if lead.finish then
			tangent[n] = grade(lead.finish, slope[spans], finishShare)
		end
		-- an end another road carries on from: its grade there as if the two were one road (levelling out between them
		-- where one climbs and the other falls)
		local beyond = lead.beyond or {}
		local function onward(to: any, from: any): (number, number)
			local h = math.max(math.sqrt((to.X - from.X) ^ 2 + (to.Z - from.Z) ^ 2), 1e-3)
			return (to.Y - from.Y) / h, h
		end
		if beyond.start and not lead.start then
			local s, h = onward(pts[1], beyond.start)
			tangent[1] = pchip(s / startShare, slope[1], h * startShare, spanLen[1])
		end
		if beyond.finish and not lead.finish then
			local s, h = onward(beyond.finish, pts[n])
			tangent[n] = pchip(slope[spans], s / finishShare, spanLen[spans], h * finishShare)
		end
	end
	for i = 1, spans do
		local first = spanStart[i]
		local last = if i < spans then spanStart[i + 1] - 1 else #out
		local y0, y1 = P(i).Y, P(i + 1).Y
		local m0, m1 = tangent[i], tangent[if closed then i % n + 1 else i + 1]
		local h = spanLen[i]
		for k = first, last do
			local p = out[k]
			if not (k == last and i == spans and not closed) then
				local u = if h > 1e-3 then dist[k] / h else (k - first) / math.max(last - first, 1)
				local u2, u3 = u * u, u * u * u
				local y = (2 * u3 - 3 * u2 + 1) * y0 + (u3 - 2 * u2 + u) * h * m0 + (-2 * u3 + 3 * u2) * y1 + (u3 - u2) * h * m1
				out[k] = Vector3.new(p.X, y, p.Z)
			end
		end
	end
	return out, spanStart
end

-- What's worked out once and asked for many times over while a road, those joined to it and what's along them are built, kept by all it's
-- worked out from (nothing else counts): the last ones, as many as come to `most` points. keep(id, make): its points and what else make
-- gives. (They're shared: only ever read.) forget() lets go of all of them: what a whole city leaves is of no more use.
local forgets: { () -> () } = {}
local function keeper(most: number): (id: string, make: () -> any) -> any
	local kept: { [string]: any }, order: { string }, held = {}, {}, 0
	table.insert(forgets, function()
		kept, order, held = {}, {}, 0
	end)
	return function(id: string, make: () -> any): any
		local one = kept[id]
		if not one then
			local made = table.pack(make())
			one = kept[id] or made -- (made by somebody else meanwhile, where that gave a frame)
			if one ~= made then
				return one
			end
			kept[id] = one
			table.insert(order, id)
			held += #one[1]
			while held > most and #order > 1 do
				local oldest = table.remove(order, 1) :: string
				held -= #kept[oldest][1]
				kept[oldest] = nil
			end
		end
		return one
	end
end

-- As splineOf, which is slow for a road whose ends run a set way: each curve kept (and what by).
local keepCurve = keeper(200000)
local function curveId(pts: any, closed: boolean, lead: any?, reach: number?, chordEnds: boolean?): string
	local key: { string } = { tostring(closed), tostring(chordEnds), string.format("%.17g", reach or -1) }
	local function put(v: any)
		table.insert(key, if v then string.format("%.9g,%.9g,%.9g", v.X, v.Y, v.Z) else "")
	end
	for _, p in pts do
		put(p)
	end
	if lead then
		local beyond, gentle = lead.beyond or {}, lead.gentle or {}
		for _, v in { lead.start or false, lead.finish or false, beyond.start or false, beyond.finish or false } do
			put(v)
		end
		table.insert(key, string.format("%.17g %s %s", lead.radius or -1, tostring(gentle.start), tostring(gentle.finish)))
	end
	return table.concat(key, ";")
end
local function curveOf(pts: any, closed: boolean, lead: any?, reach: number?, chordEnds: boolean?, id: string?): any
	return keepCurve(id or curveId(pts, closed, lead, reach, chordEnds), function(): any
		return splineOf(pts, closed, lead, reach, chordEnds)
	end)
end
local function sampleSpline(pts: any, closed: boolean, lead: any?, reach: number?, chordEnds: boolean?): (any, any)
	local curve = curveOf(pts, closed, lead, reach, chordEnds)
	return curve[1], curve[2]
end

-- Largest distance from the samples strictly between i and j to the chord i-j (stops early once over limit).
-- With stride, only every stride-th point (1, 1 + stride, ...) is checked: the points between lie on straight runs
-- between those, so they can't be farther.
local function chordDev(pts, i, j, limit, stride)
	local a = pts[i]
	local ab = pts[j] - a
	local abLen2 = ab:Dot(ab)
	local worst = 0
	local first = if stride then i + stride - (i - 1) % stride else i + 1
	for k = first, j - 1, stride or 1 do
		local ap = pts[k] - a
		local d = if abLen2 < 1e-9
			then ap.Magnitude
			else (ap - ab * math.clamp(ap:Dot(ab) / abLen2, 0, 1)).Magnitude
		if d > limit then
			return d
		elseif d > worst then
			worst = d
		end
	end
	return worst
end

-- How far the samples between i and j stray from the chord between them: sideways in plan, and in height at the same
-- place along it. Stops early once either is over its limit.
local function chordSpread(pts, i, j, sideLimit, riseLimit): (number, number)
	local a, b = pts[i], pts[j]
	local dx, dy, dz = b.X - a.X, b.Y - a.Y, b.Z - a.Z
	local len2 = dx * dx + dz * dz
	local side, rise = 0, 0
	for k = i + 1, j - 1 do
		local p = pts[k]
		local px, pz = p.X - a.X, p.Z - a.Z
		local t = if len2 > 1e-12 then math.clamp((px * dx + pz * dz) / len2, 0, 1) else 0
		local ex, ez = px - dx * t, pz - dz * t
		side = math.max(side, math.sqrt(ex * ex + ez * ez))
		rise = math.max(rise, math.abs(p.Y - a.Y - dy * t))
		if side > sideLimit or rise > riseLimit then
			break
		end
	end
	return side, rise
end

-- Greedy longest-chord fit: every chord is stretched (gallop + binary search) as far as all the samples it
-- skips stay within tol (math.huge: fits alone decides) and, if given, fits(i, j, h) holds (h = start of the chord
-- before, if any; chords always span at least minSpan samples; stride as for chordDev). Yields fewer pieces than
-- Douglas-Peucker. Returns the kept sample indices.
local function fitChords(pts, tol, fits, minSpan, stride)
	local n = #pts
	local idx = { 1 }
	local i = 1
	local function fails(j)
		return (tol < math.huge and chordDev(pts, i, j, tol, stride) > tol)
			or (fits ~= nil and not fits(i, j, idx[#idx - 1]))
	end
	minSpan = minSpan or 1
	while i < n do
		Config.rest()
		local good, bad, step = math.min(i + minSpan, n), n + 1, 2 * minSpan
		while good < n do
			local j = math.min(i + step, n)
			if fails(j) then
				bad = j
				break
			end
			good, step = j, step * 2
		end
		while bad - good > 1 do
			local mid = (good + bad) // 2
			if fails(mid) then
				bad = mid
			else
				good = mid
			end
		end
		table.insert(idx, good)
		i = good
	end
	return idx
end

-- Largest step where two flat pieces heading along d1 then d2 meet, mitered with halfWidth to each side. At the
-- outer miter corner it is (g1 + g2) * e; on the inside of the bend each piece's square end reaches across the
-- other, and at those corners it is e * (g2 - g1 * (1 + 2 cos turn)) and its mirror (the big ones at a crest).
local function jointStep(d1: any, d2: any, halfWidth: number): number
	local f1, f2 = Vector3.new(d1.X, 0, d1.Z), Vector3.new(d2.X, 0, d2.Z)
	if f1.Magnitude < 1e-3 or f2.Magnitude < 1e-3 then
		return 0
	end
	local c = math.clamp(f1.Unit:Dot(f2.Unit), -1, 1)
	local e = halfWidth * math.tan(math.acos(c) / 2)
	local g1, g2 = d1.Y / f1.Magnitude, d2.Y / f2.Magnitude
	local k = 1 + 2 * c
	return e * math.max(math.abs(g1 + g2), math.abs(g2 - g1 * k), math.abs(g1 - g2 * k))
end

-- Vertices of the chord fit idx over pts (a closed path's repeated end dropped). With straddle, each is pushed
-- outward by half the larger sag of its chords. stride as for chordDev.
local function placeChords(pts, idx, closed, straddle, stride): { any }
	local verts, devs = {}, {}
	for k, i in idx do
		verts[k] = pts[i]
		if k > 1 then
			devs[k - 1] = chordDev(pts, idx[k - 1], i, math.huge, stride)
		end
	end
	if closed then
		table.remove(verts)
	end
	local n = #verts
	if not straddle or n < 3 then
		return verts
	end
	local shifts = table.create(n, Vector3.zero)
	for v = 1, n do
		if closed or (v > 1 and v < n) then
			local pv = if v > 1 then v - 1 else n
			local b = verts[v]
			local inward = (verts[v % n + 1] - b).Unit - (b - verts[pv]).Unit
			if inward.Magnitude > 1e-6 then
				-- sideways only: pushing a dip down could sink a road lying on the ground into it
				local s = inward.Unit * (-math.max(devs[pv], devs[v]) / 2)
				shifts[v] = Vector3.new(s.X, 0, s.Z)
			end
		end
	end
	-- A vertex pushed out further than the next tilts the chord between them, turning the road more at one end and
	-- less at the other: where a short chord meets a long one on a climbing bend (the Max Bend keeps chords short at
	-- crests and dips), that would kink it. So along a climbing chord the push changes by little more than the
	-- chord's own sag (the end chords of an open road slide sideways instead, below).
	local sizes = table.create(n, 0)
	for v = 1, n do
		sizes[v] = shifts[v].Magnitude
	end
	local tilt = math.tan(math.rad(0.25))
	local function limit(c: number): number?
		local d = verts[c % n + 1] - verts[c]
		local flat = Vector3.new(d.X, 0, d.Z).Magnitude
		if (not closed and (c == 1 or c == n - 1)) or math.abs(d.Y) <= Tuning.FLAT_GRADE * flat then
			return nil
		end
		return devs[c] + flat * tilt
	end
	local chords = if closed then n else n - 1
	for _ = 1, if closed then 2 else 1 do
		for c = 1, chords do
			local most = limit(c)
			if most then
				sizes[c % n + 1] = math.min(sizes[c % n + 1], sizes[c] + most)
			end
		end
		for c = chords, 1, -1 do
			local most = limit(c)
			if most then
				sizes[c] = math.min(sizes[c], sizes[c % n + 1] + most)
			end
		end
	end
	for v = 1, n do
		if sizes[v] < shifts[v].Magnitude then
			shifts[v] = shifts[v].Unit * sizes[v]
		end
	end
	if not closed then
		-- slide the end chords sideways (parallel) rather than pivoting them about the fixed end waypoints
		local d1 = (verts[2] - verts[1]).Unit
		shifts[1] = shifts[2] - d1 * shifts[2]:Dot(d1)
		local dn = (verts[n] - verts[n - 1]).Unit
		shifts[n] = shifts[n - 1] - dn * shifts[n - 1]:Dot(dn)
	end
	local out = table.create(n)
	for v = 1, n do
		out[v] = verts[v] + shifts[v]
	end
	return out
end

-- Where the road turns and climbs at once, flat pieces meet with a small step (see jointStep). If the fit has a
-- joint stepping more than tol, the curve is re-fitted on a grid 4x finer than the samples with every chord also
-- held to the turn its grade allows (the joints inside a curve see twice its grade) and to the step at its start,
-- which gives the fewest pieces that keep the steps under tol. Joints still over it where the vertices finally
-- land get the limit tightened around them and the fit redone. Returns the points (4x denser if re-fitted), the
-- kept indices, and the stride of the original samples among the points if they were densified.
local function refineSlopes(pts, idx, closed, halfWidth, tol, fitTol): (any, any, number?)
	local n = #pts
	-- turned[i] = plan-view turning (radians) of the samples up to i
	local turned = table.create(n, 0)
	for i = 2, n - 1 do
		local a, b = pts[i] - pts[i - 1], pts[i + 1] - pts[i]
		local fa, fb = Vector3.new(a.X, 0, a.Z), Vector3.new(b.X, 0, b.Z)
		local turn = if fa.Magnitude > 1e-6 and fb.Magnitude > 1e-6
			then math.acos(math.clamp(fa.Unit:Dot(fb.Unit), -1, 1))
			else 0
		turned[i] = turned[i - 1] + turn
	end
	if n > 2 then
		turned[n] = turned[n - 1]
	end

	local function fits(i0, i1, limit)
		local v = pts[i1] - pts[i0]
		local flat = Vector3.new(v.X, 0, v.Z).Magnitude
		local grade = if flat > 1e-3 then math.abs(v.Y) / flat else 0
		return grade < 1e-6 or turned[i1] - turned[i0] <= 2 * math.atan(limit / (2 * halfWidth * grade))
	end
	-- joints are checked where the vertices finally land (placeChords nudges them outward)
	local placed: any
	local function stepAt(k: number, prevK: number): number
		local c = placed[if closed and k + 1 == #idx then 1 else k + 1]
		return jointStep(placed[k] - placed[prevK], c - placed[k], halfWidth)
	end

	local needed = false
	for k = 1, #idx - 1 do
		needed = needed or not fits(idx[k], idx[k + 1], tol)
	end
	placed = placeChords(pts, idx, closed, true)
	for k = if closed then 1 else 2, #idx - 1 do
		needed = needed or stepAt(k, if k > 1 then k - 1 else #idx - 1) > tol
	end
	if not needed then
		return pts, idx
	end

	local F = 4
	local dense, denseTurned = table.create((n - 1) * F + 1), table.create((n - 1) * F + 1)
	for i = 1, n - 1 do
		for q = 0, F - 1 do
			table.insert(dense, pts[i]:Lerp(pts[i + 1], q / F))
			table.insert(denseTurned, turned[i] + (turned[i + 1] - turned[i]) * q / F)
		end
	end
	table.insert(dense, pts[n])
	table.insert(denseTurned, turned[n])
	pts, turned = dense, denseTurned

	-- scale[i] tightens the limit for chords over sample i; tightened[i] counts the tightened samples up to i
	local scale, tightened = table.create(#pts, 1), table.create(#pts, 0)
	local function fitsScaled(i, j, h)
		local s = 1
		if tightened[j] > (if i > 1 then tightened[i - 1] else 0) then
			for q = i, j do
				s = math.min(s, scale[q])
			end
		end
		local limit = tol * s
		return fits(i, j, limit) and (h == nil or jointStep(pts[i] - pts[h], pts[j] - pts[i], halfWidth) <= limit)
	end
	local best, bestCount, before = nil, math.huge, math.huge
	for _ = 1, 12 do
		Config.rest()
		idx = fitChords(pts, fitTol, fitsScaled, F, F)
		placed = placeChords(pts, idx, closed, true, F)
		local m, tighten = #idx, {}
		for k = if closed then 1 else 2, m - 1 do
			local prevK = if k > 1 then k - 1 else m - 1
			-- the last 2% (invisible) isn't worth another pass
			local ratio = stepAt(k, prevK) / tol
			if ratio > 1.02 then
				-- the samples of both chords at the joint
				for _, c in { prevK, k } do
					local s = 1
					for q = idx[c], idx[c + 1] do
						s = math.min(s, scale[q])
					end
					table.insert(tighten, { idx[c], idx[c + 1], s * 0.98 / ratio })
				end
			end
		end
		if #tighten < bestCount then
			best, bestCount = idx, #tighten
		end
		-- stop once it's clean, or when tightening no longer helps (chords already as short as the samples allow)
		if #tighten == 0 or #tighten >= before then
			break
		end
		before = #tighten
		for _, t in tighten do
			for q = t[1], t[2] do
				scale[q] = math.min(scale[q], t[3])
			end
		end
		for q = 1, #pts do
			tightened[q] = (if q > 1 then tightened[q - 1] else 0) + (if scale[q] < 1 then 1 else 0)
		end
	end
	return pts, best, F
end

-- With straddle, chords are fitted at 2*tol and each vertex is pushed outward by half the larger sag of its
-- chords, so the polyline weaves +-tol around the curve instead of sitting inside it: far fewer pieces.
-- halfWidth (straddle only) enables the slope refinement for roads that turn while climbing, keeping the step
-- where their pieces meet within slopeTol. With bend (radians), every chord also stays within bend / 2 of the
-- road's tilt where it starts and ends (the up direction of a piece level across, see frameFor), so neighbouring
-- pieces meet at most `bend` apart: crests, dips and climbing turns get the pieces their shading needs to look
-- smooth, while flat roads and even grades get none. simple (see fitOptions): a chord may also cut across a curve,
-- by up to simple.cap sideways (but no more than the tolerance in height), wherever the curve turns at most
-- simple.turn along it, so every piece takes that much of a bend whatever its radius.
local function fitPath(samples: any, closed: boolean, tol: number, straddle: boolean, halfWidth: number?, slopeTol: number?, bend: number?, simple: any?): any
	local pts = samples
	if closed then
		-- start the loop at its sharpest turn: the seam vertex is forced, so make it one the fit needs anyway
		local n0, best, bestTurn = #samples, 1, -1
		for k = 1, n0 do
			local b = samples[k]
			local turn = 1 - (b - samples[(k - 2) % n0 + 1]).Unit:Dot((samples[k % n0 + 1] - b).Unit)
			if turn > bestTurn then
				best, bestTurn = k, turn
			end
		end
		pts = table.move(samples, best, n0, 1, table.create(n0 + 1))
		table.move(samples, 1, best - 1, n0 - best + 2, pts)
		table.insert(pts, pts[1])
	end
	local fitTol = if straddle then tol * 2 else tol
	local fits = nil
	if bend then
		local m = #pts
		local ups = table.create(m)
		for i = 1, m do
			local a = pts[if i > 1 then i - 1 elseif closed then m - 1 else 1]
			local b = pts[if i < m then i + 1 elseif closed then 2 else m]
			local d = b - a
			local _, u = frameFor(if d.Magnitude > 1e-6 then d.Unit else Vector3.xAxis)
			ups[i] = u
		end
		local cosHalf = math.cos(bend / 2)
		fits = function(i, j)
			local d = pts[j] - pts[i]
			if d.Magnitude < 1e-6 then
				return true
			end
			local _, u = frameFor(d.Unit)
			-- an open road's ends have no piece beyond them to meet
			return (not closed and i == 1 or u:Dot(ups[i]) >= cosHalf) and (not closed and j == m or u:Dot(ups[j]) >= cosHalf)
		end
	end
	Config.rest()
	local devTol = fitTol
	if simple then
		-- turned[k] = how far the samples turn in plan (either way) up to sample k
		local m = #pts
		local turned = table.create(m, 0)
		for k = 2, m - 1 do
			local a, b = pts[k] - pts[k - 1], pts[k + 1] - pts[k]
			local fa, fb = Vector3.new(a.X, 0, a.Z), Vector3.new(b.X, 0, b.Z)
			local turn = if fa.Magnitude > 1e-6 and fb.Magnitude > 1e-6
				then math.acos(math.clamp(fa.Unit:Dot(fb.Unit), -1, 1))
				else 0
			turned[k] = turned[k - 1] + turn
		end
		if m > 1 then
			turned[m] = turned[m - 1]
		end
		local cap = math.max(simple.cap, fitTol)
		local within = fits
		fits = function(i, j)
			local side, rise = chordSpread(pts, i, j, cap, fitTol)
			if rise > fitTol or side > cap or (side > fitTol and turned[j - 1] - turned[i] > simple.turn) then
				return false
			end
			return within == nil or within(i, j)
		end
		devTol = math.huge
	end
	local function chordFits(a, b)
		return (devTol == math.huge or chordDev(pts, a, b, devTol) <= devTol) and (fits == nil or fits(a, b))
	end
	local idx, stride = fitChords(pts, devTol, fits), nil
	if fits then
		-- a short chord next to a long one at a climbing bend makes its piece twist hard (its inner edge climbs much
		-- steeper than its outer edge), so their shared vertex moves to even them out where both still fit
		local function climbs(i, j)
			local d = pts[j] - pts[i]
			return math.abs(d.Y) > Tuning.FLAT_GRADE * Vector3.new(d.X, 0, d.Z).Magnitude
		end
		for k = 2, #idx - 1 do
			local a, b, c = idx[k - 1], idx[k], idx[k + 1]
			if 3 * math.min(b - a, c - b) < math.max(b - a, c - b) and (climbs(a, b) or climbs(b, c)) then
				local mid = (a + c) // 2
				for _, q in { mid, (mid + b) // 2 } do
					if q > a and q < c and q ~= b and chordFits(a, q) and chordFits(q, c) then
						idx[k] = q
						break
					end
				end
			end
		end
	end
	if straddle and halfWidth then
		pts, idx, stride = refineSlopes(pts, idx, closed, halfWidth, slopeTol, fitTol)
	end
	return placeChords(pts, idx, closed, straddle, stride)
end

-- The path fitted (with straddle: see fitPath) to the curve through pts (see sampleSpline), kept too: fitting takes longest of all, and a
-- road that was split is laid by the whole one's, for each of its parts (see RoadSplit). A copy, the caller's own.
local keepPath = keeper(50000)
local function splinePath(pts: any, closed: boolean, lead: any?, reach: number?, tol: number, halfWidth: number?, slopeTol: number?, bend: number?, simple: any?): any
	local id = curveId(pts, closed, lead, reach, true)
	local by = string.format("%s|%.17g %.17g %.17g %.17g %.17g %.17g %.17g", id, tol, halfWidth or -1, slopeTol or -1, bend or -1,
		if simple then simple.turn else -1, if simple then simple.cap else -1, Tuning.FLAT_GRADE)
	return table.clone(keepPath(by, function(): any
		-- (the curve is asked for only here: a city's curves are more than are kept, and take long)
		return fitPath(curveOf(pts, closed, lead, reach, true, id)[1], closed, tol, true, halfWidth, slopeTol, bend, simple)
	end)[1])
end

local function splitLong(path, closed, reach)
	local n = #path
	local out = {}
	for i = 1, if closed then n else n - 1 do
		local a, b = path[i], path[i % n + 1]
		table.insert(out, a)
		local v = b - a
		local flat = math.max(Vector3.new(v.X, 0, v.Z).Magnitude / v.Magnitude, 0.2)
		local pieces = math.ceil(v.Magnitude / math.max(20, MAX_PART - 2 * reach / flat))
		for k = 1, pieces - 1 do
			table.insert(out, a:Lerp(b, k / pieces))
		end
	end
	if not closed then
		table.insert(out, path[n])
	end
	return out
end

-- Rounds corners sharper than maxTurn into a short curve (joints <= 60 deg) of about the given radius.
-- Template strips miter exactly only up to 90 degrees, so sharper raw corners would make pieces overlap wrongly.
local function filletSharp(path, closed, maxTurn, radius)
	local n = #path
	local out = {}
	for v = 1, n do
		local p = path[v]
		local a = if v > 1 then path[v - 1] elseif closed then path[n] else nil
		local b = if v < n then path[v + 1] elseif closed then path[1] else nil
		local rounded = false
		if a and b then
			local l1, l2 = (p - a).Magnitude, (b - p).Magnitude
			local d1, d2 = (p - a) / l1, (b - p) / l2
			local theta = math.acos(math.clamp(d1:Dot(d2), -1, 1))
			if theta > maxTurn and theta < math.rad(179) then
				local t = math.min(radius * math.tan(theta / 2), 0.45 * math.min(l1, l2))
				local t1, t2 = p - d1 * t, p + d2 * t
				local k = math.ceil(theta / math.rad(60))
				for j = 0, k do
					local s = j / k
					table.insert(out, t1 * ((1 - s) ^ 2) + p * (2 * s * (1 - s)) + t2 * (s ^ 2))
				end
				rounded = true
			end
		end
		if not rounded then
			table.insert(out, p)
		end
	end
	return out
end

local function forget()
	for _, fn in forgets do
		fn()
	end
end

return {
	forget = forget,
	frameFor = frameFor,
	levelOf = levelOf,
	smoothSlopes = smoothSlopes,
	smoothBend = smoothBend,
	fitOptions = fitOptions,
	sampleSpline = sampleSpline,
	jointStep = jointStep,
	fitPath = fitPath,
	keeper = keeper,
	splinePath = splinePath,
	splitLong = splitLong,
	filletSharp = filletSharp,
}
