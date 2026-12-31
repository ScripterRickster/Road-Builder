--[[
	CityLines: Lines on the ground, for working out a city's streets (see CityStreets, CityRoads): how long one is, where along it something
	lies, the curve the plugin lays through a road's points (see CurveFit), and the fewest points that give a curve along a line (fit).
	A point is { x, z } in studs, x east, z south; a line is a list of them. Nothing of Studio's is used here.
]]

local CityLines: any = {}

-- how far off its line a line thinned out may lie, and the curve through the points kept (studs)
local THIN, STRAY = 1.5, 2.5
-- how far apart a curve is looked at (studs)
local STEP = 6
-- a corner is made round from this many degrees on
local CORNER = 12
-- a jog: a line that turns more than TURNS degrees and straight back within JOG studs, or one and a half times as wide as its road is
local JOG, TURNS = 45, 35

local function far(a: any, b: any): number
	local x, z = a[1] - b[1], a[2] - b[2]
	return math.sqrt(x * x + z * z)
end
local function mix(a: any, b: any, t: number): any
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t }
end
-- The way from a to b, 1 long.
local function way(a: any, b: any): any
	local x, z = b[1] - a[1], b[2] - a[2]
	local m = math.sqrt(x * x + z * z)
	return if m > 1e-9 then { x / m, z / m } else { 0, 0 }
end
local function dot(a: any, b: any): number
	return a[1] * b[1] + a[2] * b[2]
end
local function cross(a: any, b: any): number
	return a[1] * b[2] - a[2] * b[1]
end
-- The angle between two ways, in degrees.
local function between(a: any, b: any): number
	return math.deg(math.acos(math.clamp(dot(a, b), -1, 1)))
end
-- The way out to the right of way d.
local function rightOf(d: any): any
	return { -d[2], d[1] }
end
-- Point p, moved by s studs along way d.
local function off(p: any, d: any, s: number): any
	return { p[1] + d[1] * s, p[2] + d[2] * s }
end

-- How far along line pts each of its points lies.
local function along(pts: { any }): { number }
	local out = table.create(#pts, 0)
	for i = 2, #pts do
		out[i] = out[i - 1] + far(pts[i - 1], pts[i])
	end
	return out
end
local function length(pts: { any }): number
	local s = 0
	for i = 2, #pts do
		s += far(pts[i - 1], pts[i])
	end
	return s
end
local function backward(pts: { any }): { any }
	local n = #pts
	local out = table.create(n)
	for i = 1, n do
		out[i] = pts[n + 1 - i]
	end
	return out
end

-- The point s studs along a line (cum: see along), and the way it runs there.
local function at(pts: { any }, cum: { number }, s: number): any
	local n = #pts
	if s <= 0 then
		return pts[1]
	elseif s >= cum[n] then
		return pts[n]
	end
	local lo, hi = 1, n
	while hi - lo > 1 do
		local m = (lo + hi) // 2
		if cum[m] <= s then
			lo = m
		else
			hi = m
		end
	end
	return mix(pts[lo], pts[hi], (s - cum[lo]) / math.max(cum[hi] - cum[lo], 1e-9))
end
local function wayAt(pts: { any }, cum: { number }, s: number): any
	s = math.clamp(s, 0, cum[#cum])
	return way(at(pts, cum, math.max(s - 4, 0)), at(pts, cum, math.min(s + 4, cum[#cum])))
end

-- The place on a line nearest point p: how far along it, how far off p is, on which side (1: its right, -1), and which piece. from, to
-- (optional): only those pieces.
local function project(pts: { any }, cum: { number }, p: any, from: number?, to: number?): (number, number, number, number)
	local least, s, side, piece = math.huge, 0, 1, 1
	local px, pz = p[1], p[2]
	for i = math.max(from or 1, 1), math.min(to or #pts - 1, #pts - 1) do
		local a, b = pts[i], pts[i + 1]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local ex, ez = px - a[1], pz - a[2]
		local l2 = dx * dx + dz * dz
		local t = if l2 > 1e-12 then math.clamp((ex * dx + ez * dz) / l2, 0, 1) else 0
		local ox, oz = ex - dx * t, ez - dz * t
		local d = ox * ox + oz * oz
		if d < least then
			least, s, piece = d, cum[i] + math.sqrt(l2) * t, i
			side = if ez * dx - ex * dz >= 0 then 1 else -1
		end
	end
	return s, math.sqrt(least), side, piece
end

-- The stretch of a line from s0 to s1 along it.
local function stretch(pts: { any }, cum: { number }, s0: number, s1: number): { any }
	local out = { at(pts, cum, s0) }
	for i, s in cum do
		if s > s0 + 0.5 and s < s1 - 0.5 then
			table.insert(out, pts[i])
		end
	end
	table.insert(out, at(pts, cum, s1))
	return out
end

-- Where a to b crosses c to d: how far along each (0 to 1); nil where they don't. (Ends that just touch count.)
local function meet(a: any, b: any, c: any, d: any): (number?, number?)
	local rx, rz, wx, wz = b[1] - a[1], b[2] - a[2], d[1] - c[1], d[2] - c[2]
	local den = rx * wz - rz * wx
	if math.abs(den) < 1e-9 then
		return nil, nil
	end
	local qx, qz = c[1] - a[1], c[2] - a[2]
	local t, u = (qx * wz - qz * wx) / den, (qx * rz - qz * rx) / den
	if t >= -1e-7 and t <= 1 + 1e-7 and u >= -1e-7 and u <= 1 + 1e-7 then
		return t, u
	end
	return nil, nil
end

-- A line with fewer points, none of those left out further than tol off it (Douglas-Peucker).
local function thin(pts: { any }, tol: number): { any }
	local n = #pts
	if n < 3 then
		return table.clone(pts)
	end
	local keep = table.create(n, false)
	keep[1], keep[n] = true, true
	local todo = { { 1, n } }
	while #todo > 0 do
		local span: any = table.remove(todo)
		local i, j = span[1], span[2]
		local a, b = pts[i], pts[j]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local l2 = dx * dx + dz * dz
		local worst, k = tol, nil
		for m = i + 1, j - 1 do
			local ex, ez = pts[m][1] - a[1], pts[m][2] - a[2]
			local t = if l2 > 1e-12 then math.clamp((ex * dx + ez * dz) / l2, 0, 1) else 0
			local ox, oz = ex - dx * t, ez - dz * t
			local d = math.sqrt(ox * ox + oz * oz)
			if d > worst then
				worst, k = d, m
			end
		end
		if k then
			keep[k] = true
			table.insert(todo, { i, k })
			table.insert(todo, { k, j })
		end
	end
	local out = {}
	for i, p in pts do
		if keep[i] then
			table.insert(out, p)
		end
	end
	return out
end

-- A line for a road w wide without the jogs it can't follow: straight on through the middle of each. Returns it, and whether it had any.
local function eased(pts: { any }, w: number): ({ any }, boolean)
	local list = thin(pts, 2)
	local any = false
	local i = 2
	while i <= #list - 2 do
		local b, c = list[i], list[i + 1]
		local u, v, x = way(list[i - 1], b), way(b, c), way(c, list[i + 2])
		if far(b, c) < math.max(JOG, 1.5 * w) and between(u, v) > TURNS and between(v, x) > TURNS and cross(u, v) * cross(v, x) < 0 then
			list[i] = mix(b, c, 0.5)
			table.remove(list, i + 1)
			any = true
			i = math.max(i - 1, 2)
		else
			i += 1
		end
	end
	return if any then list else pts, any
end

-- A line with its corners made arcs of radius R, or as wide as the pieces beside them leave room for: what a road can turn round. fine
-- (optional): a point on them every so many degrees (30).
local function rounded(pts: { any }, R: number, fine: number?): { any }
	local list = { pts[1] }
	for i = 2, #pts do
		if far(pts[i], list[#list]) > 0.5 then
			table.insert(list, pts[i])
		end
	end
	-- (what's as good as straight takes no room from the corners either side of it)
	list = thin(list, 0.6)
	local n = #list
	local turns, wants = table.create(n, 0), table.create(n, 0)
	for i = 2, n - 1 do
		turns[i] = between(way(list[i - 1], list[i]), way(list[i], list[i + 1]))
		wants[i] = if turns[i] < CORNER then 0 else R * math.tan(math.min(math.rad(turns[i]), 2.9) / 2)
	end
	-- (a piece between two corners is shared as they need it; at an end, half of it stays straight)
	local function room(i: number, j: number): number
		local l = far(list[i], list[j])
		return if j == 1 or j == n then 0.48 * l elseif wants[i] + wants[j] > 0.96 * l then 0.96 * l * wants[i] / (wants[i] + wants[j]) else wants[i]
	end
	local out = { list[1] }
	for i = 2, n - 1 do
		local a, b, c = list[i - 1], list[i], list[i + 1]
		local turn = turns[i]
		if turn < CORNER then
			table.insert(out, b)
		else
			local t = math.min(wants[i], room(i, i - 1), room(i, i + 1))
			local u, v = way(b, a), way(b, c)
			local p, q = off(b, u, t), off(b, v, t)
			local k = math.max(1, math.ceil(turn / (fine or 30) - 0.99))
			local half = math.rad(turn) / 2
			-- (its middle, on the line that halves the corner)
			local m = way({ 0, 0 }, { u[1] + v[1], u[2] + v[2] })
			local r = t / math.tan(math.min(half, 1.45))
			local o = off(b, m, r / math.max(math.cos(half), 0.05))
			for j = 0, k do
				if turn > 165 then
					local f = j / k
					table.insert(out, mix(mix(p, b, f), mix(b, q, f), f))
				else
					-- (from p round to q)
					local f = 2 * half * j / k
					local x, z = p[1] - o[1], p[2] - o[2]
					local g = if cross(way(a, b), v) > 0 then f else -f
					table.insert(out, { o[1] + x * math.cos(g) - z * math.sin(g), o[2] + x * math.sin(g) + z * math.cos(g) })
				end
			end
		end
	end
	if n > 1 then
		table.insert(out, list[n])
	end
	return out
end

-- The curve the plugin lays through a road's points (CurveFit: centripetal Catmull-Rom, its ends along their own first and last spans),
-- looked at every `step` studs; and which span each of its pieces belongs to.
local function curve(pts: { any }, closed: boolean?, step: number?): ({ any }, { number })
	local n = #pts
	local every = step or STEP
	local out, span = { pts[1] }, {}
	local function P(i: number): any
		if closed then
			return pts[(i - 1) % n + 1]
		elseif i < 1 then
			return { 2 * pts[1][1] - pts[2][1], 2 * pts[1][2] - pts[2][2] }
		elseif i > n then
			return { 2 * pts[n][1] - pts[n - 1][1], 2 * pts[n][2] - pts[n - 1][2] }
		end
		return pts[i]
	end
	for i = 1, if closed then n else n - 1 do
		local p0, p1, p2, p3 = P(i - 1), P(i), P(i + 1), P(i + 2)
		local gap = far(p1, p2)
		local k = math.max(1, math.ceil(gap / every))
		if n == 2 then
			for j = 1, k do
				table.insert(out, mix(p1, p2, j / k))
				table.insert(span, i)
			end
			break
		end
		local t1 = math.sqrt(math.max(far(p0, p1), 1e-4))
		local t2 = t1 + math.sqrt(math.max(gap, 1e-4))
		local t3 = t2 + math.sqrt(math.max(far(p2, p3), 1e-4))
		for j = 1, k do
			local t = t1 + (t2 - t1) * j / k
			local a1, a2, a3 = mix(p0, p1, t / t1), mix(p1, p2, (t - t1) / (t2 - t1)), mix(p2, p3, (t - t2) / (t3 - t2))
			local b1, b2 = mix(a1, a2, t / t2), mix(a2, a3, (t - t1) / (t3 - t1))
			table.insert(out, mix(b1, b2, (t - t1) / (t2 - t1)))
			table.insert(span, i)
		end
	end
	return out, span
end

-- Where a road along `bend` folds over itself on side `side` (1: its right, -1), its edge there `reach` studs off: how far along it (in studs,
-- cum: see along) that begins and ends; nil where it doesn't.
local function folds(bend: { any }, cum: { number }, side: number, reach: number): (number?, number?)
	local first, last = nil, nil
	local before = nil
	for i = 2, #bend do
		local d = way(bend[i - 1], bend[i])
		if d[1] == 0 and d[2] == 0 then
			continue
		end
		local e = if bend[i + 1] then way(bend[i], bend[i + 1]) else d
		local n = rightOf(way({ 0, 0 }, { d[1] + e[1], d[2] + e[2] }))
		local p = off(bend[i], n, side * reach)
		if before and dot({ p[1] - before[1], p[2] - before[2] }, d) < -0.01 then
			first, last = first or cum[i - 1], cum[i]
		end
		before = p
	end
	return first, last
end

-- A line looked at every STEP studs, as it is.
local function sampled(pts: { any }, closed: boolean?): { any }
	local out = { pts[1] }
	for i = 2, #pts + (if closed then 1 else 0) do
		local a, b = pts[i - 1], pts[(i - 1) % #pts + 1]
		local n = math.max(1, math.ceil(far(a, b) / STEP))
		for k = 1, n do
			table.insert(out, mix(a, b, k / n))
		end
	end
	return out
end

-- The fewest points whose curve stays along a line, its corners made round enough for a road reaching `reach` studs to either side: the
-- line thinned out, then one more of its own points wherever the curve strays. Measured against the line close by alone. close (optional): its
-- bends wider, and kept to closely, for a road that would fold over itself in one. breathe (optional): called now and then.
local function fit(line: { any }, reach: number, closed: boolean?, close: boolean?, breathe: (() -> ())?): { any }
	local path = if close then rounded(line, 1.4 * reach + 3, 20) else rounded(line, 1.15 * reach + 2)
	local pts = thin(path, if close then 0.3 else THIN)
	local cum = along(path)
	local total = cum[#cum]
	if closed and #pts > 3 and far(pts[1], pts[#pts]) < 1 then
		table.remove(pts)
	end
	-- (where along the line each point lies: they're in order)
	local spots, piece = {}, 1
	for i, p in pts do
		local s = 0
		for k = piece, #path do
			if path[k] == p then
				s, piece = cum[k], k
				break
			end
		end
		spots[i] = s
	end
	local function pieceAt(s: number): number
		local lo, hi = 1, #cum
		while hi - lo > 1 do
			local m = (lo + hi) // 2
			if cum[m] <= s then
				lo = m
			else
				hi = m
			end
		end
		return lo
	end
	for _ = 1, 40 do
		if breathe then
			breathe()
		end
		local bend, span = curve(pts, closed)
		local worst, where: number?, after = STRAY, nil, 1
		for i = 2, #bend do
			local k = span[i - 1]
			local s0, s1 = spots[k], spots[k + 1] or total
			local s, d = project(path, cum, bend[i], pieceAt(s0 - 30), pieceAt(s1 + 30))
			if d > worst then
				worst, where, after = d, math.clamp(s, s0, s1), k
			end
		end
		-- (one right by another would help nothing)
		if not where or math.min(where - spots[after], (spots[after + 1] or total) - where) < 2 then
			break
		end
		table.insert(pts, after + 1, at(path, cum, where))
		table.insert(spots, after + 1, where)
	end
	-- (and any the curve stays along the line without go again: looked at on the spans by it alone)
	local i = 2
	while i < #pts and #pts > 3 and not close do
		if breathe then
			breathe()
		end
		local lo, hi = math.max(i - 2, 1), math.min(i + 2, #pts)
		if closed and (i < 3 or i > #pts - 2) then
			i += 1
			continue
		end
		local some = {}
		for k = math.max(lo - 1, 1), math.min(hi + 1, #pts) do
			if k ~= i then
				table.insert(some, pts[k])
			end
		end
		local first, last = pieceAt(spots[math.max(lo - 1, 1)] - 30), pieceAt(spots[math.min(hi + 1, #pts)] + 30)
		local fine = true
		for _, p in (curve(some)) do
			local _, d = project(path, cum, p, first, last)
			if d > STRAY then
				fine = false
				break
			end
		end
		if fine then
			table.remove(pts, i)
			table.remove(spots, i)
		else
			i += 1
		end
	end
	-- (the plugin's curve leaves an end along its first span, and may swing round the other way where a bend follows right after: one more point on
	-- the straight, so it's on its way by then)
	if not closed and #pts >= 3 then
		for _, last in { false, true } do
			local n = #pts
			local a, b, c = pts[if last then n else 1], pts[if last then n - 1 else 2], pts[if last then n - 2 else 3]
			local gap = far(a, b)
			if between(way(a, b), way(b, c)) > 10 and gap > 30 then
				table.insert(pts, if last then n else 2, mix(a, b, 0.6))
			end
		end
	end
	return pts
end

-- What lies near a place, without looking at everything: things kept by where they are, in squares `cell` studs wide.
local function grid(cell: number): any
	local G: any = { cells = {} }
	function G.put(p: any, v: any)
		local key = (p[1] // cell) * 65536 + p[2] // cell
		local list = G.cells[key]
		if not list then
			list = {}
			G.cells[key] = list
		end
		table.insert(list, { p, v })
	end
	-- (fn(v, how far it is) for each within r studs of p, always in the same order)
	function G.near(p: any, r: number, fn: (any, number) -> ())
		for x = (p[1] - r) // cell, (p[1] + r) // cell do
			for z = (p[2] - r) // cell, (p[2] + r) // cell do
				for _, one in G.cells[x * 65536 + z] or {} do
					local d = far(p, one[1])
					if d <= r then
						fn(one[2], d)
					end
				end
			end
		end
	end
	return G
end

CityLines.STEP = STEP
CityLines.far, CityLines.mix, CityLines.way, CityLines.dot, CityLines.cross, CityLines.between = far, mix, way, dot, cross, between
CityLines.rightOf, CityLines.off, CityLines.along, CityLines.length, CityLines.backward = rightOf, off, along, length, backward
CityLines.at, CityLines.wayAt, CityLines.project, CityLines.stretch, CityLines.meet = at, wayAt, project, stretch, meet
CityLines.thin, CityLines.eased, CityLines.rounded, CityLines.sampled, CityLines.folds = thin, eased, rounded, sampled, folds
CityLines.curve, CityLines.fit, CityLines.grid = curve, fit, grid

return CityLines
