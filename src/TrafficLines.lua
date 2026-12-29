--[[
	TrafficLines: Lines for traffic to drive along (see TrafficGraph): down the middle of a lane, wherever it moves over (laneLine), and round
	from one lane into another (bend); where along one something lies, which way it runs there, and where nodes go on it, so that none
	turns further from the one before it than BEND (sample).
]]

local RoadContext = require(script.Parent.RoadContext)

local surfaceHeight = RoadContext.surfaceHeight

local TrafficLines: any = {}

-- the most one node turns from the one before it, and how near it one may lie; how sharp a corner of a road is before a lane is taken round
-- it in a curve, and how wide
local BEND, CLOSE = math.rad(12), 0.8
local SHARP, ROUND = math.rad(15), 8

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end
local function unit(v: any): any
	local f = flat(v)
	return if f.Magnitude > 1e-9 then f.Unit else Vector3.zAxis
end
-- The way out to the right of heading d.
local function rightOf(d: any): any
	return Vector3.new(-d.Z, 0, d.X)
end
-- How far heading b turns from heading a (radians), to the right positive.
local function turning(a: any, b: any): number
	return math.atan2(a.X * b.Z - a.Z * b.X, a.X * b.X + a.Z * b.Z)
end
local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
TrafficLines.flat, TrafficLines.unit, TrafficLines.rightOf, TrafficLines.turning, TrafficLines.smooth = flat, unit, rightOf, turning, smooth

-- A line through points pts, driven from the first to the last (loop: and back to the first, which it ends with again): { pts, cum (how far
-- along each lies), total, dirs (each piece's heading in plan), tan (the heading at each point), turn (how much it has turned by u along
-- it, as { u, turned } pairs), s (optional: where along its road each point lies) }.
function TrafficLines.new(pts: { any }, s: { number }?, loop: boolean?): any
	local keep, keepS = { pts[1] }, { if s then s[1] else 0 }
	for i = 2, #pts do
		if flat(pts[i] - keep[#keep]).Magnitude > 0.02 then
			table.insert(keep, pts[i])
			table.insert(keepS, if s then s[i] else 0)
		end
	end
	if #keep == 1 then
		table.insert(keep, keep[1] + Vector3.new(0, 0, 0.02))
		table.insert(keepS, keepS[1])
	end
	local n = #keep
	local L: any = { pts = keep, cum = { 0 }, dirs = {}, tan = {}, turn = {}, s = keepS, loop = loop == true }
	for i = 2, n do
		L.cum[i] = L.cum[i - 1] + (keep[i] - keep[i - 1]).Magnitude
		L.dirs[i - 1] = unit(keep[i] - keep[i - 1])
	end
	L.total = L.cum[n]
	-- (it turns at its points: over half the shorter of the pieces either side, or right there at a sharp corner)
	local turned = 0
	table.insert(L.turn, { 0, 0 })
	for i = 1, n do
		local before = if i > 1 then L.dirs[i - 1] elseif loop then L.dirs[n - 1] else nil
		local after = if i < n then L.dirs[i] elseif loop then L.dirs[1] else nil
		L.tan[i] = if before and after then unit(before + after) else (before or after)
		if i > 1 and i < n then
			local by = math.abs(turning(before, after))
			local z = math.min(L.cum[i] - L.cum[i - 1], L.cum[i + 1] - L.cum[i]) / 2
			z = if by > SHARP then math.min(z, 4) else z
			table.insert(L.turn, { L.cum[i] - z, turned })
			turned += by
			table.insert(L.turn, { L.cum[i] + z, turned })
		end
	end
	table.insert(L.turn, { L.total, turned })
	return L
end

local function pieceAt(L: any, u: number): number
	local lo, hi = 1, #L.dirs
	while lo < hi do
		local mid = (lo + hi + 1) // 2
		if L.cum[mid] <= u then
			lo = mid
		else
			hi = mid - 1
		end
	end
	return lo
end

-- The point u along L, its heading there (in plan), and where along its road that lies.
function TrafficLines.at(L: any, u: number): (any, any, number)
	u = math.clamp(u, 0, L.total)
	local i = pieceAt(L, u)
	local len = L.cum[i + 1] - L.cum[i]
	local t = u - L.cum[i]
	local f = math.clamp(t / math.max(len, 1e-9), 0, 1)
	local d = L.dirs[i]
	-- (easing round at each of its points: over half the shorter of the pieces either side)
	local before = if i > 1 then L.cum[i] - L.cum[i - 1] else len
	local after = if i < #L.dirs then L.cum[i + 2] - L.cum[i + 1] else len
	local z0, z1 = math.min(before, len) / 2, math.min(after, len) / 2
	if t < z0 and z0 > 1e-6 then
		d = unit(L.tan[i]:Lerp(d, t / z0))
	elseif len - t < z1 and z1 > 1e-6 then
		d = unit(L.tan[i + 1]:Lerp(d, (len - t) / z1))
	end
	return L.pts[i]:Lerp(L.pts[i + 1], f), d, L.s[i] + (L.s[i + 1] - L.s[i]) * f
end

-- How far along L it is s along its road (as near as L gets to that).
function TrafficLines.of(L: any, s: number): number
	local list = L.s
	local up = list[#list] >= list[1]
	if (up and s <= list[1]) or (not up and s >= list[1]) then
		return 0
	end
	for i = 1, #list - 1 do
		local a, b = list[i], list[i + 1]
		if (up and s <= b) or (not up and s >= b) then
			return L.cum[i] + (L.cum[i + 1] - L.cum[i]) * (if math.abs(b - a) > 1e-9 then (s - a) / (b - a) else 0)
		end
	end
	return L.total
end

-- How far along L its point nearest q (in plan) lies, from u0 to u1, and how far off that is.
function TrafficLines.near(L: any, q: any, u0: number?, u1: number?): (number, number)
	local lo, hi = u0 or 0, u1 or L.total
	local best, at = math.huge, lo
	for i = 1, #L.dirs do
		if L.cum[i + 1] >= lo and L.cum[i] <= hi then
			local a, v = L.pts[i], flat(L.pts[i + 1] - L.pts[i])
			local f = math.clamp(flat(q - a):Dot(v) / math.max(v:Dot(v), 1e-9), 0, 1)
			local u = math.clamp(L.cum[i] + (L.cum[i + 1] - L.cum[i]) * f, lo, hi)
			local p = TrafficLines.at(L, u)
			local d = flat(p - q).Magnitude
			if d < best then
				best, at = d, u
			end
		end
	end
	return at, best
end

-- The part of L from u0 to u1 as a line of its own; on past the end of a loop's, where u1 comes before u0.
function TrafficLines.part(L: any, u0: number, u1: number): any
	local pts, s = {}, {}
	local function add(from: number, to: number)
		local p, _, at = TrafficLines.at(L, from)
		table.insert(pts, p)
		table.insert(s, at)
		for i, q in L.pts do
			if L.cum[i] > from + 0.05 and L.cum[i] < to - 0.05 then
				table.insert(pts, q)
				table.insert(s, L.s[i])
			end
		end
		p, _, at = TrafficLines.at(L, to)
		table.insert(pts, p)
		table.insert(s, at)
	end
	if u1 >= u0 then
		add(u0, u1)
	else
		add(u0, L.total)
		add(0, u1)
	end
	return TrafficLines.new(pts, s)
end

-- Lines a, b, ... one after the other.
function TrafficLines.joined(...: any): any
	local pts, s = {}, {}
	for _, L in { ... } do
		for i, p in L.pts do
			table.insert(pts, p)
			table.insert(s, L.s[i])
		end
	end
	return TrafficLines.new(pts, s)
end

-- How much L has turned by u along it (radians, to either side).
local function turnedBy(L: any, u: number): number
	local list = L.turn
	for i = 2, #list do
		if u <= list[i][1] then
			local a, b = list[i - 1], list[i]
			return a[2] + (b[2] - a[2]) * (if b[1] - a[1] > 1e-9 then math.clamp((u - a[1]) / (b[1] - a[1]), 0, 1) else 1)
		end
	end
	return list[#list][2]
end
TrafficLines.turnedBy = turnedBy

-- Where along L, between u0 and u1, nodes go: no more than `spacing` apart nor BEND round from one to the next, evenly.
function TrafficLines.sample(L: any, u0: number, u1: number, spacing: number): { number }
	local out = {}
	if u1 - u0 < 0.05 then
		return out
	end
	local t0 = turnedBy(L, u0)
	-- (how far on u is, in nodes)
	local function on(u: number): number
		return (u - u0) / spacing + (turnedBy(L, u) - t0) / BEND
	end
	local marks = { u0 }
	for _, m in L.turn do
		if m[1] > u0 and m[1] < u1 then
			table.insert(marks, m[1])
		end
	end
	table.insert(marks, u1)
	local all = on(u1)
	local n = math.ceil(all - 0.02)
	local k, at, last = 1, on(u0), u0
	for i = 2, #marks do
		local by = on(marks[i])
		while k < n and all * k / n <= by + 1e-9 do
			local f = if by - at > 1e-9 then (all * k / n - at) / (by - at) else 0
			local u = marks[i - 1] + (marks[i] - marks[i - 1]) * math.clamp(f, 0, 1)
			-- (none right on one another, however sharply it turns)
			if u - last > CLOSE and u1 - u > CLOSE then
				table.insert(out, u)
				last = u
			end
			k += 1
		end
		at = by
	end
	return out
end

-- The line down the middle of a lane of the road (or stretch of one) geo ({ pd (laid out: see roadSurface), hp, W }), xAt(s) out to its right
-- s along it, from s0 to s1 (on round a loop, past its end; straight on past an open end), driven the way dir says (1: along it, -1: back). moving: where it moves over
-- there, { { from, to } }. shift: how far along its road s = 0 is. loop: whether that's once right round one.
function TrafficLines.lane(geo: any, xAt: (number) -> number, s0: number, s1: number, dir: number, moving: { any }, shift: number, loop: boolean?): any
	local hp, segs = geo.hp, geo.hp.segs
	local count, total, closed = #segs, hp.total, hp.closed
	local function point(s: number): (any, any, number)
		if not closed and (s < 0 or s > total) then
			local i = if s < 0 then 1 else count
			return segs[i].a + segs[i].d * (if s < 0 then s else segs[i].len + s - total), segs[i], i
		end
		return hp.point(s)
	end
	-- Where the road bends from piece a into piece b (nil: it doesn't): the point x out to its right there, from that corner, and how far past the
	-- corner along a that is, as far before it along b: less than nothing inside the bend.
	local function corner(a: any, b: any, x: number): (any, number)
		if not a or not b then
			return Vector3.zero, 0
		end
		local rb = unit(b.r)
		local mid = unit(unit(a.r) + rb)
		local out = mid * (x / math.max(mid:Dot(rb), 0.25))
		return out, out:Dot(unit(a.d))
	end
	local marks: { any } = { { s0 } }
	for _, lap in if closed then { -total, 0, total, 2 * total } else { 0 } do
		for i = if closed then 1 else 2, count do
			local s = hp.cum[i] + lap
			if s > s0 + 0.05 and s < s1 - 0.05 then
				table.insert(marks, { s, i })
			end
		end
	end
	for _, m in moving do
		local a, b = math.min(m[1], m[2]), math.max(m[1], m[2])
		local n = math.max(math.ceil((b - a) / 4), 1)
		for k = 0, n do
			local s = a + (b - a) * k / n
			if s > s0 + 0.05 and s < s1 - 0.05 then
				table.insert(marks, { s })
			end
		end
	end
	table.insert(marks, { s1 })
	table.sort(marks, function(a: any, b: any): boolean
		return a[1] < b[1]
	end)
	local pts, at = {}, {}
	-- (at a corner of the road: how far past it, along the piece before it, the lane's own corner lies; as far before it along the next)
	local past: { [number]: number } = {}
	local heading: any, last = nil, s0
	for k, m in marks do
		local s, v = m[1], m[2]
		if k > 1 and k < #marks and not v and s - last < 0.3 then
			continue
		end
		last = s
		local x = xAt(s)
		local q, i
		local by = 0
		if v then
			local out
			out, by = corner(segs[if v > 1 then v - 1 else count], segs[v], x)
			q, i = segs[v].a + out, v
		else
			local p, sg, on = point(s)
			if k > 1 and k < #marks then
				-- (moving over: spread along as much of the piece as there is that far out, less of it inside a bend)
				local _, lo = corner(segs[if on > 1 then on - 1 elseif closed then count else 0], sg, x)
				local _, hi = corner(sg, segs[if on < count then on + 1 elseif closed then 1 else 0], x)
				local t = flat(p - sg.a):Dot(unit(sg.d))
				local room = sg.len + lo + hi
				local by2 = if room > 0.3 * sg.len then t * room / sg.len - lo - t else 0
				p += unit(sg.d) * by2
				s += by2
			end
			q, i = p + unit(sg.r) * x, on
		end
		local y = surfaceHeight(geo, q, math.max(i - 1, 1), i)
		q = Vector3.new(q.X, y, q.Z)
		local d = unit(segs[i].d)
		-- (none back past the one before it, on the inside of a bend tighter than that is far out)
		if #pts > 0 and flat(q - pts[#pts]):Dot(heading or d) < 0.02 then
			if k < #marks then
				continue
			end
			if #pts > 1 then
				table.remove(pts)
				table.remove(at)
			end
		end
		table.insert(pts, q)
		table.insert(at, s)
		past[#pts] = by
		heading = d
	end
	-- (round its sharp corners; where along the road each point there lies, as it does by the pieces either side)
	local round, roundS = { pts[1] }, { at[1] }
	for k = 2, #pts - 1 do
		local a, p, b = pts[k - 1], pts[k], pts[k + 1]
		local da, db = unit(p - a), unit(b - p)
		local by = turning(da, db)
		local t = if math.abs(by) > SHARP
			then math.min(ROUND * math.tan(math.min(math.abs(by), 2.6) / 2), 0.45 * flat(p - a).Magnitude, 0.45 * flat(b - p).Magnitude)
			else 0
		if t > 0.3 then
			local e = past[k]
			local from, to = p - (p - a).Unit * t, p + (b - p).Unit * t
			local s2, s3 = math.max(at[k] + math.min(e - t, 0), at[k - 1]), math.min(at[k] - math.min(e - t, 0), at[k + 1])
			-- (on the outside of a corner: abreast of it, before it's round it, and after)
			local before, after = e > t + 0.3 and e < 0.9 * flat(p - a).Magnitude, e > t + 0.3 and e < 0.9 * flat(b - p).Magnitude
			if before then
				table.insert(round, p - (p - a).Unit * e)
				table.insert(roundS, at[k])
			end
			local n = math.ceil(math.abs(by) / math.rad(8))
			for i = 0, n do
				local f = i / n
				local q = from:Lerp(p, f):Lerp(p:Lerp(to, f), f)
				table.insert(round, q)
				table.insert(roundS, s2 + (s3 - s2) * f)
			end
			if after then
				table.insert(round, p + (b - p).Unit * e)
				table.insert(roundS, at[k])
			end
		else
			table.insert(round, p)
			table.insert(roundS, at[k])
		end
	end
	table.insert(round, pts[#pts])
	table.insert(roundS, at[#at])
	for i = 1, #roundS do
		roundS[i] += shift
	end
	if dir < 0 then
		local n = #round
		for i = 1, n // 2 do
			round[i], round[n + 1 - i] = round[n + 1 - i], round[i]
			roundS[i], roundS[n + 1 - i] = roundS[n + 1 - i], roundS[i]
		end
	end
	return TrafficLines.new(round, roundS, loop)
end

-- Round from p0, heading d0, to p3, heading d3 (in plan; heights run on from one to the other): straight on, round in as wide a curve as fits,
-- but starting no more than `most` before where the two lines cross, and straight on again; where they don't cross ahead, a curve easing
-- from the one to the other. Returns the line, and how tight its curve is (its radius; nil: about straight).
function TrafficLines.bend(p0: any, d0: any, p3: any, d3: any, most: number?): (any, number?)
	local pts = {}
	local by = turning(d0, d3)
	local gap = flat(p3 - p0)
	local den = d0.X * d3.Z - d0.Z * d3.X
	local far = gap.Magnitude
	if math.abs(by) > math.rad(4) and math.abs(by) < math.rad(176) and math.abs(den) > 1e-6 then
		local t = (gap.X * d3.Z - gap.Z * d3.X) / den
		local u = (d0.X * gap.Z - d0.Z * gap.X) / den
		local L = math.min(t, u, math.max(most or math.huge, 2))
		local radius = L / math.tan(math.abs(by) / 2)
		if t > 0.3 and u > 0.3 and (radius > 4 or math.abs(by) < math.rad(30)) then
			local side = if by > 0 then 1 else -1
			local a = flat(p0) + d0 * (t - L)
			local centre = a + rightOf(d0) * (side * radius)
			table.insert(pts, flat(p0))
			local n = math.max(math.ceil(math.abs(by) / math.rad(5)), 2)
			for i = 0, n do
				local turned = CFrame.Angles(0, -by * i / n, 0) * (a - centre)
				table.insert(pts, centre + flat(turned))
			end
			table.insert(pts, flat(p3))
			return TrafficLines.new(pts), radius
		end
	end
	-- (a way back: half round; else easing over)
	local h = far * (if math.abs(by) > math.rad(120) then 2 / 3 else 0.42)
	local c1, c2 = flat(p0) + d0 * h, flat(p3) - d3 * h
	local n = math.max(math.ceil(far / 3), 8)
	for i = 0, n do
		local f = i / n
		local g = 1 - f
		table.insert(pts, flat(p0) * (g * g * g) + c1 * (3 * g * g * f) + c2 * (3 * g * f * f) + flat(p3) * (f * f * f))
	end
	local L = TrafficLines.new(pts)
	-- (the tightest of it)
	local tightest = math.huge
	for i = 2, #L.dirs do
		local turned = math.abs(turning(L.dirs[i - 1], L.dirs[i]))
		if turned > 1e-4 then
			tightest = math.min(tightest, (L.cum[i + 1] - L.cum[i - 1]) / 2 / turned)
		end
	end
	return L, if tightest < 1000 then tightest else nil
end

return TrafficLines
