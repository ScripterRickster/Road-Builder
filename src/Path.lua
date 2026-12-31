--[[
	Path: The path a road follows through its waypoints (computePath).
]]

local Config = require(script.Parent.Config)
local CurveFit = require(script.Parent.CurveFit)

local S = Config.S
local frameFor = CurveFit.frameFor
local smoothSlopes = CurveFit.smoothSlopes
local fitOptions = CurveFit.fitOptions
local splinePath = CurveFit.splinePath
local fitPath = CurveFit.fitPath
local splitLong = CurveFit.splitLong
local filletSharp = CurveFit.filletSharp

--------------------------------------------------------------------------------
-- Path
--------------------------------------------------------------------------------

-- Waypoints raised by the Height Offset, without repeats.
local function liftedPoints(rawPoints)
	local lift = Vector3.new(0, S.HeightOffset, 0)
	local pts = {}
	for _, p in rawPoints do
		p += lift
		if #pts == 0 or (p - pts[#pts]).Magnitude > 0.05 then
			table.insert(pts, p)
		end
	end
	return pts
end

-- path without a point right on the one before it (nothing between the two has a way to run); its ends stay.
local function distinct(path: { any }, closed: boolean): { any }
	local out: { any }? = nil
	for i = 2, #path do
		local last = if out then out[#out] else path[i - 1]
		if (path[i] - last).Magnitude < 1e-3 then
			out = out or table.move(path, 1, i - 1, 1, {})
			if i == #path and #out > 1 then
				out[#out] = path[i]
			end
		elseif out then
			table.insert(out, path[i])
		end
	end
	local list = out or path
	if closed and #list > 3 and (list[#list] - list[1]).Magnitude < 1e-3 then
		list = table.move(list, 1, #list - 1, 1, {})
	end
	return if #list >= 2 then list else path
end

-- A loop's path, from another of its points on where the one it begins at (its sharpest bend, once fitted: see fitPath) lies by a bend so
-- tight that what runs along its inside, up to `outer` out, folds over itself: from the one furthest from any such bend. A fold is cut
-- out of a line between its two ends (see offsetPath), so none may lie across them.
local function clearStart(path: { any }, outer: number): { any }
	local n = #path
	local function flat(k: number): any
		local a, b = path[(k - 1) % n + 1], path[k % n + 1]
		return Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	end
	-- (how much shorter than its middle a piece's side is by the turn at its k-th point, a stud out: + on its left)
	local function by(k: number): number
		local u, v = flat(k - 1), flat(k)
		if u.Magnitude < 1e-3 or v.Magnitude < 1e-3 then
			return 0
		end
		u, v = u.Unit, v.Unit
		return (if u:Cross(v).Y > 0 then 1 else -1) * math.tan(math.min(math.acos(math.clamp(u:Dot(v), -1, 1)), 3) / 2)
	end
	-- How far back each piece's side runs, and where one's does not (none: it's all one fold).
	local back, whole = table.create(n, 0), nil :: number?
	for k = 1, n do
		back[k] = math.max(outer * math.abs(by(k) + by(k % n + 1)) - flat(k).Magnitude, 0)
		whole = if back[k] == 0 then k else whole
	end
	if not whole then
		return path
	end
	-- (a fold: those next to one another that run back over a quarter stud in all; a speck of a piece by itself does no harm)
	local folds, run, sum, any = table.create(n, false), {}, 0, false
	for i = 1, n do
		local k = (whole + i - 1) % n + 1
		if back[k] > 0 then
			table.insert(run, k)
			sum += back[k]
		else
			for _, f in if sum > 0.25 then run else {} do
				folds[f], any = true, true
			end
			run, sum = {}, 0
		end
	end
	if not any then
		return path
	end
	-- (how far each point is from the nearest fold, either way round)
	local far = table.create(n, math.huge)
	for _, way in { 1, -1 } do
		local last = math.huge
		for i = 1, 2 * n do
			local k = if way > 0 then (i - 1) % n + 1 else (-i) % n + 1
			local piece = if way > 0 then (k - 2) % n + 1 else k
			last = if folds[piece] then 0 else last + flat(piece).Magnitude
			far[k] = math.min(far[k], last)
		end
	end
	if far[1] > 6 * outer then
		return path
	end
	local best = 1
	for k = 2, n do
		best = if far[k] > far[best] + 1e-3 then k else best
	end
	return table.move(path, 1, best - 1, n - best + 2, table.move(path, best, n, 1, table.create(n)))
end

-- Centerline polyline -> per-segment frames and the signed turn at each vertex (left > 0). reach = the most a
-- piece may be extended past each end at a bend; long pieces are split to stay under MAX_PART. filletRadius
-- (templates) rounds corners over 90 degrees.
local function pathData(path, closed, reach, filletRadius): any
	if closed and #path < 3 then
		closed = false
	end
	if filletRadius then
		path = filletSharp(path, closed, math.rad(90), filletRadius)
	end
	path = splitLong(distinct(path, closed), closed, reach or 0)

	local n = #path
	local segCount = if closed then n else n - 1
	local segs = table.create(segCount)
	for i = 1, segCount do
		local a, b = path[i], path[i % n + 1]
		local d = (b - a).Unit
		local r, u = frameFor(d)
		-- flat = horizontal share of the length; bend extensions are horizontal, so they get divided by it
		local flat = math.max(math.sqrt(d.X * d.X + d.Z * d.Z), 0.2)
		segs[i] = { a = a, b = b, d = d, r = r, u = u, len = (b - a).Magnitude, flat = flat, e0 = 0, e1 = 0 }
	end

	local turn = table.create(n, 0)
	local function turnAt(v, s1, s2)
		local f1 = Vector3.new(s1.d.X, 0, s1.d.Z)
		local f2 = Vector3.new(s2.d.X, 0, s2.d.Z)
		if f1.Magnitude > 1e-3 and f2.Magnitude > 1e-3 then
			f1, f2 = f1.Unit, f2.Unit
			local theta = math.acos(math.clamp(f1:Dot(f2), -1, 1))
			turn[v] = if f1:Cross(f2).Y > 0 then theta else -theta
		end
	end
	for v = 2, segCount do
		turnAt(v, segs[v - 1], segs[v])
	end
	if closed then
		turnAt(1, segs[segCount], segs[1])
	end
	return { path = path, closed = closed, segs = segs, turn = turn }
end

-- The stretch of centerline `path` (closed: a loop's) that runs from point a, `from` studs along it, to point b, `to` along it (round a
-- loop, on into its next lap): its points from a to b, moved by as little as those two lie off it, less and less from either; nil where
-- one isn't on it there (within 0.3 studs in plan, 2 in height).
local function stretchOf(path: { any }, closed: boolean, a: any, b: any, from: number, to: number): { any }?
	local n = #path
	local cum = { 0 }
	for k = 2, if closed then n + 1 else n do
		cum[k] = cum[k - 1] + (path[(k - 1) % n + 1] - path[k - 1]).Magnitude
	end
	local total = cum[#cum]
	-- (where along it the point q that lay `near` along it is, and how far off it)
	local function find(q: any, near: number): (number?, any)
		local best, at, off = 0.3, nil :: number?, nil :: any
		for lap = 0, if closed then 1 else 0 do
			for k = 2, #cum do
				local p, v = path[k - 1], path[(k - 1) % n + 1] - path[k - 1]
				local run = Vector3.new(v.X, 0, v.Z)
				local t = math.clamp((q - p):Dot(run) / math.max(run:Dot(run), 1e-9), 0, 1)
				local s = cum[k - 1] + (cum[k] - cum[k - 1]) * t + lap * total
				local d = q - p - v * t
				local far = math.sqrt(d.X * d.X + d.Z * d.Z)
				if far < best and math.abs(d.Y) < 2 and math.abs(s - near) < 40 then
					best, at, off = far, s, d
				end
			end
		end
		return at, off
	end
	local s0, off0 = find(a, from)
	local s1, off1 = find(b, to)
	if not s0 or not s1 or s1 - s0 < 1 then
		return nil
	end
	local out = { a }
	for lap = 0, if closed then 1 else 0 do
		for k = 1, n do
			local s = cum[k] + lap * total
			if s > s0 + 0.05 and s < s1 - 0.05 then
				table.insert(out, path[k] + off0:Lerp(off1, (s - s0) / (s1 - s0)))
			end
		end
	end
	table.insert(out, b)
	return out
end

-- Waypoints -> simplified centerline (see pathData). halfWidth bounds the edge step on climbing curves (unless
-- Smooth Slopes fills them with wedges, which needs no extra pieces). lead (optional, an open road joined end to end
-- with others, see resolveLinks): lead.start / lead.finish = the way it runs at its first / last point (unit, along
-- it): the curve leaves (arrives) that way, its first (last) piece running exactly that way; lead.beyond.start /
-- .finish = the next waypoint (lifted) of the road carrying on from that end: the heights run on into it as if the
-- two were one road; lead.rise.start / .finish = studs the path is raised by at that end (to meet the other road's
-- surface there), easing off to the other end; lead.straight.start / .finish = studs its first (last) piece runs
-- straight at least (where it widens to meet a wider road: see buildGenerated); lead.gentle: see sampleSpline. A smooth
-- road's free ends run so along its own first and last spans. lead.part: these are the points of part of a road split in two, which
-- it's laid as (see RoadSplit): { of (all that one's points, a loop's first again at its end), from, to (how far along that one they
-- run), lead (that one's) }; as any other's where they aren't on it.
local keepEnds = CurveFit.keeper(50000)
local function computePath(rawPoints: any, reach: number, halfWidth: number, filletRadius: number?, lead: any?): any
	-- how far the road reaches out from its centerline (its sidewalks too): a bend tighter than that folds it over
	local outer = halfWidth
		+ math.max(if S.LeftSidewalk then S.SidewalkWidth else 0, if S.RightSidewalk then S.SidewalkWidth else 0)
	-- The fitted open path with ends that must run a set way (carrying on from other roads, or free ones along their own
	-- spans): its first (last) piece runs exactly that way, so two roads meet straight on and a free end stops square
	-- across its last span. Where the fitted path doesn't already, the end is laid again: a straight piece that way out to
	-- a point on it, then on to one of the next few vertices (those between go), as keeps the road from folding, its waypoints
	-- (points) at their heights, turning least, closest to the curve, its bends level and with the fewest pieces (and at a free
	-- end, nothing past it).
	local function leadIn(path: { any }, ends: any, points: { any }): { any }
		local function flat(v: any): any
			return Vector3.new(v.X, 0, v.Z)
		end
		-- the turn in plan from way a to way b (left > 0)
		local function turnOf(a: any, b: any): number
			a, b = flat(a), flat(b)
			if a.Magnitude < 1e-6 or b.Magnitude < 1e-6 then
				return 0
			end
			a, b = a.Unit, b.Unit
			local theta = math.acos(math.clamp(a:Dot(b), -1, 1))
			return if a:Cross(b).Y > 0 then theta else -theta
		end
		-- distance in plan from p to the segment a-b, and how far over or under it p lies there
		local function off(p: any, a: any, b: any): (number, number)
			local q, from = flat(p), flat(a)
			local ab = flat(b) - from
			local t = math.clamp((q - from):Dot(ab) / math.max(ab:Dot(ab), 1e-9), 0, 1)
			return (from + ab * t - q).Magnitude, math.abs(a.Y + (b.Y - a.Y) * t - p.Y)
		end
		-- whether piece v, from p, runs the way d already: its far end within a hair of that line, a 4000th of its length. (By how far off it
		-- that is, not by the cosine: numbers are kept to seven digits, so that comes out a little under 1 by rounding alone; and the further
		-- from the middle of the world, the coarser places are.)
		local function runs(v: any, d: any, p: any): boolean
			local w = d.Unit
			local along = v:Dot(w)
			return along > 1e-3 and (v - w * along).Magnitude <= 2.5e-4 * v.Magnitude + 3e-7 * p.Magnitude
		end
		-- how far a bend's inside edge is cut back along each piece beside it, on side (1 = left): 0 on its outside
		local function cut(turn: number, side: number): number
			return if turn * side > 0 then outer * math.tan(math.min(math.abs(turn), 3) / 2) else 0
		end
		-- list[1] = the joint, d = the way the road must leave it; the last `keep` vertices before the end stay; least
		-- (optional) = studs the straight piece runs at least (an end widening to meet a wider road, see resolveLinks);
		-- clear: a free end, nothing of the road to lie past it - the straight piece at least as long as the square-ended box
		-- of the piece after it reaches back past the corner between them (reachOf: its corner across the turn, and how far
		-- it runs on past the joint to meet the straight one)
		local function fix(list: { any }, d: any, keep: number, least: number?, clear: boolean?): { any }
			local m = #list
			local p0 = list[1]
			local first = list[2] - p0
			local plan = flat(d)
			local function reachOf(turn: number): number
				if not clear then
					return 0
				end
				local t = math.min(math.abs(turn), 1.4)
				return halfWidth * (math.sin(t) + math.tan(t / 2)) + 0.5
			end
			local firstTurn = if m >= 3 then turnOf(first, list[3] - list[2]) else 0
			if plan.Magnitude < 1e-6
				or (runs(first, d, p0) and flat(first).Magnitude >= math.max(least or 0, reachOf(firstTurn)) - 1e-3)
			then
				return list
			end
			local way = plan.Unit
			local tol = math.max(S.CurveTolerance, 0.05)
			local bestCost, bestK, bestQ = math.huge, nil, nil
			local kMax = math.min(m - keep, 6)
			if least then
				-- (on to a few vertices past where it may turn)
				local k = 2
				while k < m - keep and flat(list[k] - p0):Dot(way) < least do
					k += 1
				end
				kMax = math.max(kMax, math.min(k + 3, m - keep))
			end
			-- (the waypoints by the pieces that may go: by which each lies, and how far over or under it the path is there)
			local marks = {}
			for _, p in points do
				local near, by, miss = halfWidth / 4 + 1, nil :: number?, 0
				for j = 1, kMax - 1 do
					local far, up = off(p, list[j], list[j + 1])
					if far < near and up < 2 then
						near, by, miss = far, j, up
					end
				end
				if by then
					table.insert(marks, { p = p, by = by, miss = miss })
				end
			end
			for k = 2, kMax do
				Config.rest()
				local target = list[k]
				local ahead = flat(target - p0):Dot(way)
				-- where the new point may go along the straight piece: short of the target where that lies ahead (pieces of 2
				-- studs at least, where there's room: shorter ones leave too little for what runs along), or on past it to
				-- where the road has room to turn back to it
				local taus = {}
				if ahead > 0.6 then
					local margin = math.min(2, 0.3 * ahead)
					for step = 0, 24 do
						local tau = margin + (ahead - 2 * margin) * step / 24
						if tau >= (least or 0) then
							table.insert(taus, tau)
						end
					end
				end
				local from = math.max(ahead, 1, least or 0)
				for step = 0, 12 do
					table.insert(taus, from + (2 * outer + 2) * step / 12)
				end
				do
					local nextWay = if k < m then list[k + 1] - target else nil
					local nextLen = if k < m then flat(list[k + 1] - target).Magnitude else math.huge
					local nextTurn = if k + 1 < m then turnOf(list[k + 1] - target, list[k + 2] - list[k + 1]) else 0
					for _, tau in taus do
						local q = p0 + d * (tau / plan.Magnitude)
						local leg = target - q
						local legLen = flat(leg).Magnitude
						-- (the target itself, straight ahead: no way on from there)
						if legLen < 0.05 then
							continue
						end
						local gamma = turnOf(way, leg)
						local delta = if nextWay then turnOf(leg, nextWay) else 0
						local fold = 0
						for _, side in { 1, -1 } do
							fold = math.max(fold, cut(gamma, side) / tau,
								(cut(gamma, side) + cut(delta, side)) / math.max(legLen, 1e-6),
								if nextWay then (cut(delta, side) + cut(nextTurn, side)) / math.max(nextLen, 1e-6) else 0)
						end
						-- (the grade changing at the new point)
						local crease = math.abs(math.atan2(d.Y, plan.Magnitude) - math.atan2(leg.Y, math.max(legLen, 1e-6)))
						-- bends too sharp for their pieces to be laid level (a hair step there, see roadSurface)
						local steps = 0
						if halfWidth * math.tan(math.min(math.abs(gamma), 2.8) / 2) > 0.45 * math.min(tau, legLen) then
							steps += 1
						end
						if nextWay and halfWidth * math.tan(math.min(math.abs(delta), 2.8) / 2) > 0.45 * math.min(legLen, nextLen) then
							steps += 1
						end
						local function costOf(dev: number, lost: number): number
							return 1000 * math.max(fold - 0.95, 0)
								+ math.deg(math.max(math.abs(gamma), math.abs(delta), crease))
								+ 4 * math.max(dev - tol, 0) + 100 * math.max(lost, 0) + 3 * steps + 2 * (3 - k)
								+ (if tau < reachOf(gamma) then 1000 + 100 * (reachOf(gamma) - tau) else 0)
						end
						-- (most are out of it already, however near the curve they'd be)
						if costOf(0, 0) >= bestCost then
							continue
						end
						-- how far it strays from the fitted curve, in plan and in height: the new point, and the vertices left out
						local dev, lost = math.huge, 0
						for j = 1, k - 1 do
							local far, up = off(q, list[j], list[j + 1])
							if far < dev then
								dev, lost = far, up
							end
						end
						local function strays(p: any): (number, number)
							local far, up = off(p, p0, q)
							local far2, up2 = off(p, q, target)
							if far2 < far then
								return far2, up2
							end
							return far, up
						end
						for j = 2, k - 1 do
							local far, up = strays(list[j])
							dev, lost = math.max(dev, far), math.max(lost, up)
						end
						-- (in height by no more than pieces may leave it by, the Slope Step; and no waypoint by more than the Curve Tolerance, or
						-- than it was off already)
						lost -= math.max(S.SlopeTolerance, 2 * tol)
						for _, mark in marks do
							if mark.by < k then
								local _, up = strays(mark.p)
								lost = math.max(lost, up - math.max(mark.miss, tol))
							end
						end
						local cost = costOf(dev, lost)
						if cost < bestCost then
							bestCost, bestK, bestQ = cost, k, q
						end
					end
				end
			end
			if not bestK then
				-- (nothing to make for: a straight piece first all the same, as long as the corner at its end needs)
				local tau = 1
				for _ = 1, 4 do
					local turn = math.abs(turnOf(way, list[2] - (p0 + d * (tau / plan.Magnitude))))
					tau = math.max(outer * math.tan(math.min(turn, 2.8) / 2) + 0.5, 1, reachOf(turn))
				end
				tau = math.max(tau, least or 0)
				bestK, bestQ = 2, p0 + d * (tau / plan.Magnitude)
			end
			local out = { p0, bestQ }
			table.move(list, bestK, m, 3, out)
			return out
		end
		local out = path
		local least = ends.least or {}
		local clear = ends.clear or {}
		if ends.start then
			out = fix(out, ends.start, 0, least.start, clear.start)
		end
		if ends.finish then
			local last = out[#out] - out[#out - 1]
			if ends.start and #out == 2 and not runs(last, ends.finish, out[#out]) then
				-- (one straight piece, already the start's way: split, so the finish's straight piece leaves it be)
				out = { out[1], (out[1] + out[2]) / 2, out[2] }
			end
			local rev = {}
			for i = #out, 1, -1 do
				table.insert(rev, out[i])
			end
			-- (the start's straight piece stays)
			rev = fix(rev, -ends.finish, if ends.start then 1 else 0, least.finish, clear.finish)
			out = {}
			for i = #rev, 1, -1 do
				table.insert(out, rev[i])
			end
		end
		return out
	end

	local pts = liftedPoints(rawPoints)
	local closed = S.Closed
	if #pts > 3 and (pts[1] - pts[#pts]).Magnitude <= 0.05 then
		table.remove(pts)
		closed = true
	end
	if #pts < 2 then
		error("Need at least 2 distinct points.", 0)
	end
	closed = closed and #pts >= 3
	-- (each leg runs some way along the ground: one climbing (almost) straight up, a waypoint (nearly) over another, has
	-- no way across it for the road's lanes and markings to lie, see frameFor)
	for k = 1, if closed then #pts else #pts - 1 do
		local a, b = pts[k], pts[k % #pts + 1]
		local run = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
		if run < 0.1 * (b - a).Magnitude then
			error(string.format("Waypoints %d and %d lie (almost) one above the other: a road can't climb straight up. "
				.. "Move one of them along the way the road goes.", k, k % #pts + 1), 0)
		end
	end
	if closed then
		lead = nil
	end
	local leads = lead ~= nil and (lead.start ~= nil or lead.finish ~= nil)

	local stepHalfWidth = if smoothSlopes() then nil else halfWidth
	local bend, simple = fitOptions(halfWidth)
	local smooth = S.Smooth and (#pts >= 3 or lead ~= nil)
	-- (its share of the road it's part of, as that's laid; none where it's to leave its start, or arrive, quite another way than that
	-- runs there)
	local share: { any }? = nil
	if lead and lead.part and not closed then
		local part = lead.part
		local ok, whole = pcall(computePath, part.of, reach, halfWidth, nil, part.lead)
		share = if ok then stretchOf(whole.path, whole.closed, pts[1], pts[#pts], part.from, part.to) else nil
		for _, e in { "start", "finish" } do
			if share and lead[e] then
				local d = if e == "start" then share[2] - share[1] else share[#share] - share[#share - 1]
				share = if d.Unit:Dot(lead[e].Unit) > 0.966 then share else nil
			end
		end
	end
	local path = if share then share
		elseif smooth
		then splinePath(pts, closed, if lead
			then { start = lead.start, finish = lead.finish, radius = outer, beyond = lead.beyond, gentle = lead.gentle }
			else nil, outer, S.CurveTolerance, stepHalfWidth, S.SlopeTolerance, bend, simple)
		else fitPath(pts, closed, 0.01, false)
	if closed then
		path = clearStart(path, outer)
	end
	-- A smooth road's free end (none carrying on from another road) leaves its first point (arrives at its last) along
	-- its own first (last) span, as that point was placed from its neighbour (see sampleSpline's chordEnds), at the grade
	-- it's laid at there: laid as a lead's, its first (last) piece running exactly that way.
	local own: any = {}
	if smooth and not closed and #pts >= 3 and #path >= 2 and not share then
		local function along(a: any, b: any, p: any, q: any): any?
			local c = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local run = Vector3.new(q.X - p.X, 0, q.Z - p.Z).Magnitude
			if c.Magnitude < 1e-3 or run < 1e-3 then
				return nil
			end
			c = c.Unit
			return Vector3.new(c.X, (q.Y - p.Y) / run, c.Z)
		end
		own.start = if lead and lead.start then nil else along(pts[1], pts[2], path[1], path[2])
		own.finish = if lead and lead.finish then nil else along(pts[#pts - 1], pts[#pts], path[#path - 1], path[#path])
	end
	if leads or own.start or own.finish then
		-- (exactly on the waypoints it carries on from)
		path[1], path[#path] = pts[1], pts[#pts]
		-- an end widening to meet a wider road runs straight as far as it widens (see resolveLinks), but no more than most
		-- of the way to the next waypoint
		local least = {}
		for e, len in (if lead then lead.straight else nil) or {} do
			local a, b = if e == "start" then pts[1] else pts[#pts], if e == "start" then pts[2] else pts[#pts - 1]
			if lead[e] and b then
				least[e] = math.min(len, 0.6 * Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude)
			end
		end
		-- (its share of a road split in two runs on that way already, as near as makes no odds)
		local function way(e: string): any?
			local d = lead and lead[e]
			if d and share and not least[e] then
				local piece = if e == "start" then path[2] - path[1] else path[#path] - path[#path - 1]
				if piece.Magnitude > 1e-3 and piece.Unit:Dot(d.Unit) > 1 - 2.5e-7 then
					return nil
				end
			end
			return d or own[e]
		end
		local ends = {
			start = way("start"),
			finish = way("finish"),
			least = least,
			clear = { start = own.start ~= nil, finish = own.finish ~= nil },
		}
		-- (tried many ways, each time it's asked for: kept, see CurveFit's keeper)
		local key = { string.format("%.17g %.17g %.17g %.17g", outer, halfWidth, S.CurveTolerance, S.SlopeTolerance) }
		local function put(v: any)
			table.insert(key, if v then string.format("%.9g,%.9g,%.9g", v.X, v.Y, v.Z) else "")
		end
		for _, e in { "start", "finish" } do
			put(ends[e])
			table.insert(key, string.format("%.17g %s", least[e] or -1, tostring(ends.clear[e])))
		end
		for _, list in { path, pts } do
			table.insert(key, tostring(#list))
			for _, p in list do
				put(p)
			end
		end
		path = table.clone(keepEnds(table.concat(key, ";"), function(): any
			return leadIn(path, ends, pts)
		end)[1])
	end
	if lead and lead.rise and #path >= 2 then
		local along, total = { 0 }, 0
		for i = 2, #path do
			local v = path[i] - path[i - 1]
			total += math.sqrt(v.X * v.X + v.Z * v.Z)
			along[i] = total
		end
		local rs, rf = lead.rise.start or 0, lead.rise.finish or 0
		for i = 1, #path do
			local f = along[i] / math.max(total, 1e-3)
			path[i] += Vector3.new(0, rs * (1 - f) + rf * f, 0)
		end
	end
	local pd = pathData(path, closed, reach, filletRadius)
	if lead and not closed then
		-- (which ends meet another road's, carrying on from it or carried on from: see roadSurface)
		local beyond = lead.beyond or {}
		pd.joined = { start = lead.start ~= nil or beyond.start ~= nil, finish = lead.finish ~= nil or beyond.finish ~= nil }
	end
	return pd
end

return {
	liftedPoints = liftedPoints,
	pathData = pathData,
	computePath = computePath,
}
