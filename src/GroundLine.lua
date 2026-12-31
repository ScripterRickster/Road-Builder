--[[
	GroundLine: A road's points laid on the ground (Lay Points On The Ground, Terrain tab): how high each of them is to lie for the road to
	follow the ground as evenly as asked and nowhere climb more steeply than asked, with points added where its slope changes (lay). Nothing in
	the place changes here: what the button does with it is in PlacedPoints.

	The road is to lie half way between two lines: the lowest one that no ground reaches over, and the highest one that reaches over none of it, both
	as steep as allowed at most. No other line that steep has a smaller deepest cut and highest bank. Then that's evened out: at each place the
	mean over some way round it, which never makes it steeper.
]]

local Config = require(script.Parent.Config)
local CurveFit = require(script.Parent.CurveFit)
local GroundBook = require(script.Parent.GroundBook)

local S = Config.S
local abs, max, min = math.abs, math.max, math.min

-- How closely it follows the ground (LineSmooth): over how many studs its height is a mean.
local OVER = { Evenly = 100, Closely = 40, Gently = 250 }

-- How far apart the ground is looked at along the road, and across it (studs, at most).
local STEP, ACROSS = 4, 5
-- A part this wide both ways is ground, as terrain is (a baseplate, a hill of parts).
local WIDE = 100

local function flatly(a: any, b: any): number
	return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
end

-- `points` without those right where the one before is, seen from above (a loop's last where its first is), which of them each of `points` is, and whether
-- they make a loop: closed, or ending where they begin.
local function apart(points: { any }, closed: boolean): ({ any }, { number }, boolean)
	local pts, same = {}, {}
	for i, p in points do
		if #pts == 0 or flatly(p, pts[#pts]) > 0.05 then
			table.insert(pts, p)
		end
		same[i] = #pts
	end
	if #pts > 3 and flatly(pts[1], pts[#pts]) <= 0.05 then
		for i, k in same do
			same[i] = if k == #pts then 1 else k
		end
		table.remove(pts)
		closed = true
	end
	return pts, same, closed and #pts >= 3
end

-- The ground's height at (x, z), as the plugin finds it when a point is placed by a click: straight down from above, the first terrain (or
-- water) or baseplate, through whatever else stands there; but as it was before any road changed it (see GroundBook), or a road would be laid on its own
-- bank. top: how high the points it's for lie; but: what's never ground ({ Instance }).
local function groundFrom(top: number, but: { any }): (number, number) -> number?
	local known: { [any]: boolean } = {}
	local function isGround(p: any): boolean
		if p:IsA("Terrain") or string.find(string.lower(p.Name), "baseplate", 1, true) then
			return true
		end
		-- (its two sides that lie flattest)
		local cf, size = p.CFrame, p.Size
		local sides = { { abs(cf.XVector.Y), size.X }, { abs(cf.YVector.Y), size.Y }, { abs(cf.ZVector.Y), size.Z } }
		table.sort(sides, function(a, b)
			return a[1] < b[1]
		end)
		return sides[1][2] >= WIDE and sides[2][2] >= WIDE
	end
	local function past(list: { any }): RaycastParams
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = list
		return params
	end
	-- (the first ground from there down, and the ray that met it)
	local function down(x: number, z: number, params: RaycastParams): (number?, any)
		local from, left = top + 5000, 15000
		for _ = 1, 60 do
			local hit = workspace:Raycast(Vector3.new(x, from, z), Vector3.new(0, -left, 0), params)
			if not hit then
				return nil, nil
			end
			local p = hit.Instance
			if known[p] == nil then
				known[p] = isGround(p)
			end
			if known[p] then
				return hit.Position.Y, hit
			end
			-- (a ray never finds what it starts in)
			left -= from - hit.Position.Y + 0.01
			from = hit.Position.Y - 0.01
		end
		return nil, nil
	end
	local all, parts = past(but), nil :: RaycastParams?
	-- (where roads have changed it: see GroundShape for pages)
	local pages: { [string]: boolean }, any = {}, false
	for _, name in GroundBook.pages(nil) do
		pages[name], any = true, true
	end
	local function changed(x: number, z: number): boolean
		for i = 0, if any then 3 else -1 do
			if pages[math.floor((x - 2 + 4 * (i % 2)) / 128) .. "," .. math.floor((z - 2 + 4 * (i // 2)) / 128)] then
				return true
			end
		end
		return false
	end
	-- (how high water stood over the ground between those heights, before there was a bank in it)
	local function water(x: number, z: number, low: number, high: number): number?
		local ix, iz, over = math.floor(x / 4), math.floor(z / 4), 0
		for iy = math.floor(high / 4) + 1, max(math.floor(low / 4), math.floor(high / 4) - 100), -1 do
			local of, full = GroundBook.cellWithout(nil, ix, iy, iz)
			if of ~= Enum.Material.Water and full > 0 then
				return nil
			elseif full >= 0.5 then
				return iy * 4 + 2 + 4 * (full - 0.5) / (full - over)
			end
			over = full
		end
		return nil
	end
	return function(x: number, z: number): number?
		local y, hit = down(x, z, all)
		if not changed(x, z) then
			return y
		end
		local was = GroundBook.heightWithout(nil, x, z, max(y or top, top) + 1000)
		if not hit or not hit.Instance:IsA("Terrain") or hit.Material == Enum.Material.Water then
			return if was and y then max(was, y) else was or y
		elseif was and was > y - 0.01 then
			return was
		end
		-- (a bank: what's under it was the ground, or water over that, or a baseplate)
		if not parts then
			local list = table.clone(but)
			table.insert(list, workspace.Terrain)
			parts = past(list)
		end
		local best = down(x, z, parts :: RaycastParams)
		for _, h in { was or -math.huge, water(x, z, was or y - 100, y) or -math.huge } do
			best = if h > (best or -math.huge) then h else best
		end
		return best
	end
end

-- The road through `pts` in plan as it's laid between them (half: how far it reaches to either side), as places every STEP studs or so along it and at each
-- of its points: x, z, y (as high as those points have it), s (how far along it that is, as the road's climb counts it), k (which point is there, if any).
-- A loop's last place is its first again. (See CurveFit's splineOf: round a bend tight for its width, its inner edge under half as long as
-- its middle, a road climbs less, and that way counts for less.)
local function wayOf(pts: { any }, closed: boolean, half: number): any
	-- (from its first point: far from the middle of the world there are no small numbers left)
	local o, near = Vector3.new(pts[1].X, 0, pts[1].Z), {}
	for i, p in pts do
		near[i] = p - o
	end
	local list, pointAt = {}, {}
	local curved = S.Smooth and #pts >= 3
	if curved then
		local starts
		list, starts = CurveFit.sampleSpline(near, closed, nil, half, true)
		for k = 1, #pts do
			pointAt[starts[k] or #list] = k
		end
	else
		for k, p in near do
			table.insert(list, p)
			pointAt[#list] = k
			local q = near[k + 1] or (if closed then near[1] else nil)
			local n = if q then math.ceil(flatly(p, q) / 2) else 0
			for i = 1, n - 1 do
				table.insert(list, p:Lerp(q, i / n))
			end
		end
	end
	local count = #list
	local turn = table.create(count, 0)
	for i = 1, if curved then count else 0 do
		local a, b, c = list[i - 1] or (if closed then list[count] else nil), list[i], list[i + 1] or (if closed then list[1] else nil)
		if a and c then
			local ux, uz, vx, vz = b.X - a.X, b.Z - a.Z, c.X - b.X, c.Z - b.Z
			turn[i] = math.atan2(uz * vx - ux * vz, ux * vx + uz * vz)
		end
	end
	local function cut(t: number): number
		return math.tan(min(max(t, 0), 3) / 2)
	end
	local way: any = { x = {}, z = {}, y = {}, s = {}, k = {}, closed = closed }
	local s, long, since = 0, 0, 0
	for i = 2, count do
		long += flatly(list[i - 1], list[i])
	end
	local step = max(STEP, long / 20000)
	local last = if closed then count + 1 else count
	for i = 1, last do
		local q = list[(i - 1) % count + 1]
		if i > 1 then
			local ds = flatly(list[i - 1], q)
			local ta, tb = turn[i - 1], turn[(i - 1) % count + 1]
			local inner = ds - half * max(cut(ta) + cut(tb), cut(-ta) + cut(-tb))
			s += ds * (if ds > 1e-6 then math.clamp(2 * inner / ds, 0.02, 1) else 1)
			since += ds
		end
		local k = pointAt[i]
		if k or i == last or since >= step - 1e-6 then
			local n = #way.s + 1
			way.x[n], way.z[n], way.y[n], way.s[n], way.k[n] = q.X + o.X, q.Z + o.Z, q.Y, s, k or false
			since = 0
		end
	end
	return way
end

-- The ground under the road at each place along `way`: the highest there is across it, and the lowest (none: infinitely low, and high).
local function under(way: any, half: number, height: (number, number) -> number?): ({ number }, { number }, number)
	local hi, lo, found = {}, {}, 0
	local m = #way.s
	local n = max(math.ceil(half / ACROSS), 1)
	for i = 1, m do
		local a = if i > 1 then i - 1 elseif way.closed then m - 1 else 1
		local b = if i < m then i + 1 elseif way.closed then 2 else m
		local dx, dz = way.x[b] - way.x[a], way.z[b] - way.z[a]
		local len = max(math.sqrt(dx * dx + dz * dz), 1e-6)
		hi[i], lo[i] = -math.huge, math.huge
		for j = -n, n do
			local out = half * j / n / len
			local h = height(way.x[i] - dz * out, way.z[i] + dx * out)
			if h then
				hi[i], lo[i] = max(hi[i], h), min(lo[i], h)
			end
		end
		found += if hi[i] >= lo[i] then 1 else 0
		if i % 50 == 0 then
			Config.breathe()
		end
	end
	return hi, lo, found
end

-- How steep the road may be along `way`, for each piece from a place to the next: `steep`, or what it takes to get from one of the places that keep their
-- height (held: { { i, y } }, in order) to the next where that's more. Whether it's more anywhere.
local function limits(way: any, held: { any }, steep: number): ({ number }, boolean)
	local s, m = way.s, #way.s
	local most, over = table.create(m, steep), false
	for j, a in held do
		local b = held[j + 1] or (if way.closed then held[1] else nil)
		if b then
			local round = b.i <= a.i
			local need = abs(b.y - a.y) / max(s[b.i] - s[a.i] + (if round then s[m] else 0), 1e-3)
			if need > steep then
				over = true
				for i = a.i, if round then m - 1 else b.i - 1 do
					most[i] = need
				end
				for i = 1, if round then b.i - 1 else 0 do
					most[i] = need
				end
			end
		end
	end
	return most, over
end

-- How high the road is to lie at each place along `way` (see the top): over the ground hi, lo under it, no steeper than `most`, a mean over `over` studs.
local function evenly(way: any, hi: { number }, lo: { number }, held: { any }, most: { number }, over: number): { number }
	local s, m, closed = way.s, #way.s, way.closed
	-- (list as it is at its places, or as near as a line that steep gets to them from there: over all of them (up), or under)
	local function spread(list: { number }, up: boolean): { number }
		local best = if up then max else min
		local sign = if up then -1 else 1
		for _ = 1, if closed then 2 else 1 do
			for i = 2, m do
				list[i] = best(list[i], list[i - 1] + sign * most[i - 1] * (s[i] - s[i - 1]))
			end
			list[1] = if closed then best(list[1], list[m]) else list[1]
			for i = m - 1, 1, -1 do
				list[i] = best(list[i], list[i + 1] + sign * most[i] * (s[i + 1] - s[i]))
			end
			list[m] = if closed then best(list[m], list[1]) else list[m]
		end
		return list
	end
	local top, low = spread(table.clone(hi), true), spread(table.clone(lo), false)
	local y = table.create(m, 0)
	for i = 1, m do
		y[i] = (top[i] + low[i]) / 2
	end
	-- how far round each place the mean is taken: no further than to a place that keeps its height, or an open end
	local total, room = s[m], table.create(m, over / 2)
	for i = 1, m do
		room[i] = min(room[i], if closed then total / 2 else min(s[i], total - s[i]))
	end
	if #held > 0 then
		local least, highest = table.create(m, -math.huge), table.create(m, math.huge)
		for _, h in held do
			least[h.i], highest[h.i] = h.y, h.y
			for i = 1, m do
				local d = abs(s[i] - s[h.i])
				room[i] = min(room[i], if closed then min(d, total - d) else d)
			end
		end
		spread(least, true)
		spread(highest, false)
		for i = 1, m do
			y[i] = max(least[i], min(highest[i], y[i]))
		end
	end
	local sum = table.create(m, 0)
	for i = 2, m do
		sum[i] = sum[i - 1] + (y[i] + y[i - 1]) / 2 * (s[i] - s[i - 1])
	end
	local function upTo(q: number): number
		local laps = if closed then math.floor(q / total) else 0
		q -= laps * total
		local a, b = 1, m
		while b - a > 1 do
			local mid = (a + b) // 2
			if s[mid] <= q then
				a = mid
			else
				b = mid
			end
		end
		local t, ds = q - s[a], s[b] - s[a]
		return laps * sum[m] + sum[a] + y[a] * t + (if ds > 1e-9 then (y[b] - y[a]) / ds * t * t / 2 else 0)
	end
	local out = table.create(m, 0)
	for i = 1, m do
		local r = room[i]
		out[i] = if r < 0.01 then y[i] else (upTo(s[i] + r) - upTo(s[i] - r)) / (2 * r)
	end
	return out
end

-- How high the road lies along `way` with its points at places `knots` (in order; a loop's last is its first again), y high there, as it's laid between
-- them (see CurveFit's splineOf: a cubic that stays between each two points' heights; straight where it isn't smooth, or has two points); how steep it
-- gets, and how many times what `most` allows.
local function laid(way: any, knots: { number }, y: { number }, most: { number }): ({ number }, number, number)
	local s, n, closed = way.s, #knots, way.closed
	local spans = n - 1
	local h, d = table.create(spans, 0), table.create(spans, 0)
	for i = 1, spans do
		h[i] = max(s[knots[i + 1]] - s[knots[i]], 1e-3)
		d[i] = (y[knots[i + 1]] - y[knots[i]]) / h[i]
	end
	local curved = S.Smooth and n >= 3
	local function tangent(v: number): number
		local a = if v > 1 then v - 1 elseif closed then spans else nil
		local b = if v < n then v elseif closed then 1 else nil
		if a and b then
			if d[a] * d[b] <= 0 then
				return 0
			end
			local w1, w2 = 2 * h[b] + h[a], h[b] + 2 * h[a]
			return (w1 + w2) / (w1 / d[a] + w2 / d[b])
		end
		local one, two = b or a, if b then b + 1 else (a :: number) - 1
		local d1, d2 = d[one :: number], d[two]
		local g = ((2 * h[one :: number] + h[two]) * d1 - h[one :: number] * d2) / max(h[one :: number] + h[two], 1e-3)
		return if g * d1 <= 0 then 0 elseif d1 * d2 <= 0 and abs(g) > abs(3 * d1) then 3 * d1 else g
	end
	local out, steepest, times = table.create(#s, 0), 0, 0
	local m0 = if curved then tangent(1) else 0
	for i = 1, spans do
		local a, b, dd = knots[i], knots[i + 1], d[i]
		local m1 = if curved then tangent(i + 1) else dd
		m0 = if curved then m0 else dd
		local allowed = 0
		for j = a, b do
			local u = (s[j] - s[a]) / h[i]
			local u2, u3 = u * u, u * u * u
			out[j] = (2 * u3 - 3 * u2 + 1) * y[a] + (u3 - 2 * u2 + u) * h[i] * m0 + (3 * u2 - 2 * u3) * y[b] + (u3 - u2) * h[i] * m1
			allowed = if j < b then max(allowed, most[j]) else allowed
		end
		local steep = max(abs(m0), abs(m1))
		local bend, pull = 6 * dd - 4 * m0 - 2 * m1, 3 * m0 + 3 * m1 - 6 * dd
		local u = if abs(pull) > 1e-12 then -bend / (2 * pull) else -1
		if u > 0 and u < 1 then
			steep = max(steep, abs(m0 + bend * u + pull * u * u))
		end
		steepest, times = max(steepest, steep), max(times, steep / max(allowed, 1e-6))
		m0 = m1
	end
	return out, steepest, times
end

-- Which places along `way` get a point for the road to lie as y has it, to within `off` (a tenth of that at places that keep their height): those in
-- `old`, and as few more as it takes, none within `gap` of another.
local function chosen(way: any, y: { number }, old: { number }, held: { any }, most: { number }, off: number, gap: number): { number }
	local s = way.s
	local knots, added = table.clone(old), {}
	local weight = table.create(#s, 1)
	for _, h in held do
		weight[h.i] = 10
	end
	-- (the furthest off, each as weighed, and where that is: the furthest one with room for a point by it)
	local function furthest(list: { number }): (number, number?, number?)
		local now = laid(way, list, y, most)
		local worst, best, at, before = 0, off, nil :: number?, nil :: number?
		for k = 1, #list - 1 do
			local a, b = list[k], list[k + 1]
			local far, where = 0, a
			for i = a + 1, b - 1 do
				local d = abs(now[i] - y[i]) * weight[i]
				if d > far then
					far, where = d, i
				end
			end
			worst = max(worst, far)
			if far > best and s[b] - s[a] >= 2 * gap then
				while where < b and s[where] - s[a] < gap do
					where += 1
				end
				while where > a and s[b] - s[where] < gap do
					where -= 1
				end
				if where > a and where < b then
					best, at, before = far, where, k
				end
			end
		end
		return worst, at, before
	end
	local worst, at, before = furthest(knots)
	while at do
		table.insert(knots, (before :: number) + 1, at)
		table.insert(added, at)
		worst, at, before = furthest(knots)
	end
	-- (and those that others have made needless since, the last ones first)
	local limit = max(off, worst)
	for _ = 1, 3 do
		local gone = false
		for j = #added, 1, -1 do
			local k = table.find(knots, added[j]) :: number
			local rest = table.clone(knots)
			table.remove(rest, k)
			if (furthest(rest)) <= limit then
				knots, gone = rest, true
				table.remove(added, j)
			end
		end
		if not gone then
			break
		end
	end
	return knots
end

-- One go at it: the road through `pts` (as lay has them, each somewhere of its own in plan) laid on the ground, on the way it takes through those: every one of
-- them and those added, in order: { { x, y, z, k (which of pts it is, if any) } }, and lay's info.
local function once(pts: { any }, closed: boolean, how: any): ({ any }, any)
	local steep, over, half = how.steep, how.over, how.half
	local way = wayOf(pts, closed, half)
	local s, m = way.s, #way.s
	local hi, lo, found = under(way, half, how.height)
	local info: any = { cut = 0, fill = 0, bare = s[m] * (m - found) / m }
	local held: { any } = {}
	local ends = if closed then {} else how.ends
	for _, p in how.kept do
		local near, at = math.huge, 1
		for i = 1, m do
			local d = (way.x[i] - p.X) ^ 2 + (way.z[i] - p.Z) ^ 2
			if d < near then
				near, at = d, i
			end
		end
		at = if closed and at == m then 1 else at
		-- (right by an end that keeps its own, or by one before it: that one's counts)
		local free = not (ends[1] and s[at] < 2 * STEP) and not (ends[2] and s[m] - s[at] < 2 * STEP)
		for _, h in held do
			free = free and abs(s[h.i] - s[at]) >= 2 * STEP
		end
		if free then
			table.insert(held, { i = at, y = p.Y })
		end
	end
	for e, at in { 1, m } do
		if ends[e] then
			table.insert(held, { i = at, y = ends[e] })
		end
	end
	table.sort(held, function(a, b)
		return a.i < b.i
	end)
	if found == 0 then
		if #held == 0 then
			local out = {}
			for k, p in pts do
				out[k] = { x = p.X, z = p.Z, k = k }
			end
			return out, info
		end
		-- (no ground anywhere: evenly from one that keeps its height to the next)
		for _, h in held do
			hi[h.i], lo[h.i] = h.y, h.y
		end
	end

	local old = {}
	for i = 1, m do
		if way.k[i] or i == m then
			table.insert(old, i)
		end
	end
	local allowed, beyond = limits(way, held, steep)
	local off, gap = math.clamp(over / 100, 0.3, 2), math.clamp(over / 4, 2 * STEP, 40)
	-- The road the plugin lays through those points: between two of them it can be up to half as steep again as straight from the one to the other. Where
	-- that's more than asked, all over again for a little less.
	-- (share: how much of what's asked it's worked out for; good, bad: the most of those that will do, and the least that won't)
	local best: any, share, good, bad = nil, 1, nil :: number?, 1
	for _ = 1, 8 do
		local y = evenly(way, hi, lo, held, (limits(way, held, steep * share)), over)
		local knots = chosen(way, y, old, held, allowed, off, gap)
		for _, i in knots do
			y[i] = math.round(y[i] * 1000) / 1000
		end
		for _, h in held do
			y[h.i] = h.y
		end
		y[m] = if closed then y[1] else y[m]
		local now, steepest, times = laid(way, knots, y, allowed)
		local will = times <= 1.001
		if not best or (will and (not best.will or share > best.share)) or (not best.will and times < best.times) then
			best = { y = y, knots = knots, now = now, steepest = steepest, times = times, will = will, share = share }
		end
		good, bad = if will then share else good, if will then bad else min(bad, share)
		if (will and share == 1) or (good and bad - good < 0.03) or (not good and share <= 0.6) then
			break
		end
		share = if good then (good + bad) / 2 else max(share / max(times, 1.02), 0.6)
	end

	for i = 1, m do
		if hi[i] >= lo[i] then
			info.cut, info.fill = max(info.cut, hi[i] - best.now[i]), max(info.fill, best.now[i] - lo[i])
		end
	end
	if beyond or not best.will then
		info.steepest = best.steepest * 100
	end
	local out = {}
	for _, at in best.knots do
		if way.k[at] or at < m then
			table.insert(out, { x = way.x[at], y = best.y[at], z = way.z[at], k = way.k[at] or nil })
		end
	end
	return out, info
end

-- `points` of a road laid on the ground: at the heights at which the road lies on it evenly, nowhere steeper than asked, and more of them where its slope
-- changes; those there were keep their place in plan. how: { steepest (%), over (studs: see OVER), closed (a loop), width (all it covers, its
-- sidewalks too), ends ({ [1 | 2] = the height its first or last point keeps }), kept ({ Vector3 }: more places along it that keep their height, as
-- where it crosses another road), height ((x, z) -> the ground's height there, or nil) }.
-- Returns the points and { cut, fill (the deepest cut and the highest bank, over all its width), from ({ which of `points` each is, or false: added }),
-- steepest (%: only where what keeps its height leaves no way as gentle as asked), bare (studs along it with no ground under them) }.
local function lay(points: { any }, how: any): ({ any }, any)
	local height = how.height
	if not height then
		local top = -math.huge
		for _, p in points do
			top = max(top, p.Y)
		end
		height = groundFrom(top, {})
	end
	local by = {
		steep = max(tonumber(how.steepest) or 8, 0.1) / 100, over = max(tonumber(how.over) or OVER.Evenly, 0),
		half = max((tonumber(how.width) or 0) / 2, 0.5), height = height, ends = how.ends or {}, kept = how.kept or {},
	}
	local pts, same, closed = apart(points, how.closed == true)
	local out, from = {}, {}
	if #pts < 2 then
		for i, p in points do
			out[i], from[i] = Vector3.new(p.X, height(p.X, p.Z) or p.Y, p.Z), i
		end
		return out, { cut = 0, fill = 0, bare = 0, from = from }
	end
	-- (those added turn its way a little: so again on the way it takes through them all, till there are no more. Laid once more, it stays as it is then)
	local list, info = {}, nil :: any
	for k, p in pts do
		pts[k], list[k] = Vector3.new(p.X, 0, p.Z), { k = k }
	end
	for _ = 1, 6 do
		local laidOut
		laidOut, info = once(pts, closed, by)
		local more, was = false, list
		pts, list = {}, {}
		for j, one in laidOut do
			more = more or one.k == nil
			list[j] = { k = if one.k then was[one.k].k else nil, y = one.y }
			pts[j] = Vector3.new(one.x, 0, one.z)
		end
		if not more then
			break
		end
	end

	local i = 1
	local function add(p: any, of: any)
		table.insert(out, p)
		table.insert(from, of)
	end
	local yOf = {}
	for j, one in list do
		if one.k then
			yOf[one.k] = one.y
			while points[i] and same[i] == one.k do
				add(Vector3.new(points[i].X, one.y or points[i].Y, points[i].Z), i)
				i += 1
			end
		else
			add(Vector3.new(pts[j].X, one.y, pts[j].Z), false)
		end
	end
	-- (a loop whose first point is there again at its end)
	while points[i] do
		add(Vector3.new(points[i].X, yOf[same[i]] or points[i].Y, points[i].Z), i)
		i += 1
	end
	info.from = from
	return out, info
end

return {
	OVER = OVER,
	groundFrom = groundFrom,
	apart = apart,
	wayOf = wayOf,
	lay = lay,
}
