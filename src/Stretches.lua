--[[
	Stretches: Intersections: the stretches of road between junctions, curb lines and a junction's pavement.
]]

local Banking = require(script.Parent.Banking)
local CurveFit = require(script.Parent.CurveFit)
local Emit = require(script.Parent.Emit)
local Platform = require(script.Parent.Platform)
local RoadContext = require(script.Parent.RoadContext)

local smoothBend = CurveFit.smoothBend
local fitOptions = CurveFit.fitOptions
local emitTriangle = Emit.emitTriangle
local lowerTriangle = Platform.lowerTriangle
local roadPoint = RoadContext.roadPoint
local surfaceHeight = RoadContext.surfaceHeight

-- The stretches of road ctx between the junctions where it is the minor road (approaches cuts, see roadJoins):
-- { s0, s1 (distances along it, past its ends where a T carries it on), start / finish = the approach at that end }.
local function roadStretches(ctx: any, cuts: { any }): { any }
	local total = ctx.hp.total
	local events = table.clone(cuts)
	table.sort(events, function(x, y)
		return x.cut < y.cut
	end)
	local out: { any } = {}
	if not ctx.hp.closed then
		local open: any = { s0 = 0 }
		for _, ap in events do
			if ap.dirIn > 0 then
				if open then
					open.s1, open.finish = ap.cut, ap
					table.insert(out, open)
					open = nil
				end
			else
				open = { s0 = ap.cut, start = ap }
			end
		end
		if open then
			open.s1 = total
			table.insert(out, open)
		end
		return out
	end
	-- round a loop: from each way out of a junction to the next way into one
	local n = #events
	for i, ap in events do
		if ap.dirIn < 0 then
			for k = 1, n do
				local nxt = events[(i - 1 + k) % n + 1]
				if nxt.dirIn > 0 then
					table.insert(out, { s0 = ap.cut, s1 = nxt.cut + (if nxt.cut <= ap.cut then total else 0), start = ap, finish = nxt })
					break
				end
			end
		end
	end
	return out
end

-- The approach whose stretch st, out to the road's own end, is built on past that end (too short for its corners: see
-- junctionApproaches' stubEnd), or nil.
local function stubOf(ctx: any, st: any): any?
	local ap = if st.start and not st.finish then st.start elseif st.finish and not st.start then st.finish else nil
	return if ap and ap.stubEnd and not ctx.hp.closed then ap else nil
end

-- The centerline of stretch st of road ctx: the road's own vertices between its ends, none within the straight run
-- each junction end needs (as far back as its corners reach, and its marks past them: see junctionApproaches), its
-- heights eased to meet the major road at each such end. Where the major road falls across a junction end (it climbs
-- along there), the minor road twists into that over a few short pieces before the straight run (each within the Max
-- Bend) and lies on the major's surface along the run itself, so its edge meets the curb returns flush. A stub built on
-- past its end (stubOf) is one straight piece out to there, as its curb returns were fitted to. Returns the points and
-- the twisting joints ({ at = point, ap = approach, share = how much of the major's fall its cross-section takes }), or
-- nil if it's too short. rigid: a template road's (its pieces can't twist: none are added for it).
local function stretchPath(ctx: any, st: any, rigid: boolean?): ({ any }?, { any })
	local stub = stubOf(ctx, st)
	if stub then
		return if st.start then { stub.e, stub.stubEnd } else { stub.stubEnd, stub.e }, {}
	end
	local function room(ap: any?): number
		if not ap then
			return 0
		end
		local t = 0
		for _, c in ap.corners do
			t = math.max(t, c.t + (c.back or 0))
		end
		local cot = math.sqrt(math.max(1 / (ap.sinA * ap.sinA) - 1, 0))
		return ap.room or math.max(ctx.W / 2 * cot + t + 2, 4)
	end
	-- (the least a run must have: to the corner furthest back, or its curb return's length)
	local function least(ap: any?): number
		if not ap then
			return 0
		elseif ap.least then
			return ap.least
		end
		local t = 0
		for _, c in ap.corners do
			t = math.max(t, c.t + (c.back or 0))
		end
		local cot = math.sqrt(math.max(1 / (ap.sinA * ap.sinA) - 1, 0))
		return math.max(ctx.W / 2 * cot + 1, t + 2, 4)
	end
	-- How a junction end twists: -1 not at all (the major lies level across it); 0 into the straight run's start over
	-- the stretch before it, which takes the whole fall within the Max Bend; else over that many pieces twice the
	-- road's width long, each within it (a piece twisting by a share c of the fall over length L folds by about
	-- c * sqrt(1 + (W / L)^2)).
	local function twists(ap: any?): number
		if not ap or rigid then
			return -1
		end
		local _, sg = roadPoint(ctx, ap.cut)
		local m = if ap.along:Dot(sg.r) < 0 then -ap.along else ap.along
		local reach = ctx.W / 2 / math.max(m:Dot(sg.r), 0.25)
		local l, r = ap.e - m * reach, ap.e + m * reach
		local slope = math.abs(surfaceHeight(ap.major, l) - surfaceHeight(ap.major, r)) / math.max((r - l).Magnitude, 1e-6)
		if slope < 2e-4 then
			return -1
		end
		if sg.k0 and math.abs(sg.k0 + sg.k1) > 1e-4 then
			-- (it leans so there itself, see JoinHeights: only its straight run starts there)
			return 0
		end
		local limit = fitOptions(ctx.W / 2) or smoothBend()
		if math.atan(slope) <= limit then
			return 0
		end
		return math.clamp(math.ceil(math.atan(slope * math.sqrt(1.25)) / limit - 1e-6), 1, 6)
	end
	-- Where it comes up or down to the road it meets at an end, and a railway track crosses it right behind (ctx.meets: see JoinHeights.lay), it lies in that road's plane
	-- no further out than it does as laid out whole, and what's left of the way back to its own heights is over before it's in the rails' plane.
	local meets, plan = ctx.meets, nil :: any
	local function toRails(sEnd: number, dir: number): number
		local least = math.huge
		if meets then
			plan = plan or Banking.planOf(ctx.pd, ctx.hp)
			for _, h in meets.rails do
				local on = (h.s - plan(sEnd)) * dir
				least = if on > 0 then math.min(least, math.max(on - h.half, 1)) else least
			end
		end
		return least
	end
	local function runTo(ap: any?, sEnd: number, dir: number): number
		local rm = room(ap)
		if ap and toRails(sEnd, dir) < math.max(30, 4 * ctx.W) then
			local at = plan(sEnd)
			for _, h in meets.lifts do
				local v = h.own
				if at > v.from - 0.5 and at < v.to + 0.5 then
					rm = math.min(rm, math.max(if dir > 0 then v.to - at else at - v.from, least(ap)))
				end
			end
		end
		return rm
	end
	local roomA, roomB = runTo(st.start, st.s0, 1), runTo(st.finish, st.s1, -1)
	local kA, kB = twists(st.start), twists(st.finish)
	local piece = 2 * ctx.W
	local spare = st.s1 - st.s0 - roomA - roomB
	if spare < 0 then
		-- (junctions close together: the runs cut back toward the least they must have)
		local needA, needB = math.min(least(st.start), roomA), math.min(least(st.finish), roomB)
		local length = st.s1 - st.s0
		if length < needA + needB then
			-- (a stub out to the road's own end, shorter than its junction end would have: one straight piece, its curb
			-- returns made to fit it, see junctionApproaches)
			local ap = if st.start and not st.finish then st.start elseif st.finish and not st.start then st.finish else nil
			if ap and not ctx.hp.closed and length > 0.5 then
				local far = roadPoint(ctx, if st.start then st.s1 else st.s0)
				return if st.start then { ap.e, far } else { far, ap.e }, {}
			end
			return nil, {}
		end
		local f = (length - needA - needB) / math.max(roomA - needA + roomB - needB, 1e-6)
		roomA, roomB = needA + f * (roomA - needA), needB + f * (roomB - needB)
		spare = 0
	end
	-- shorter twisting pieces where the stretch is short
	local count = math.max(kA, 0) + math.max(kB, 0)
	if count * piece > 0.8 * spare then
		piece = 0.8 * spare / count
		if piece < 2 then
			kA, kB = math.min(kA, 0), math.min(kB, 0)
		end
	end
	local lo, hi = st.s0 + roomA + math.max(kA, 0) * piece, st.s1 - roomB - math.max(kB, 0) * piece
	local total = ctx.hp.total
	local span = math.max(30, 4 * ctx.W)
	-- (an end of the road joined to another's stays as the road laid out whole has it, the other road having been matched
	-- to that: eased off before its last few pieces, where there's room)
	local joined = if ctx.hp.closed then {} else ctx.pd.joined or {}
	local cum, nv = ctx.hp.cum, #ctx.pd.path
	local keepStart = if joined.start then cum[math.min(4, nv)] else 0
	local keepFinish = if joined.finish then total - cum[math.max(nv - 3, 1)] else 0
	local function eased(s: number, p: any): any
		local y = p.Y
		for _, info in { { st.start, st.s0, 1, roomA }, { st.finish, st.s1, -1, roomB } } do
			local ap, sEnd, dir, rm = info[1], info[2], info[3], info[4]
			if ap then
				local reach = span
				if dir > 0 and joined.finish and not st.finish then
					local room = (st.s1 or total) - sEnd
					reach = math.min(reach, if room - keepFinish > 2 then room - keepFinish else room)
				elseif dir < 0 and joined.start and not st.start then
					local room = sEnd - st.s0
					reach = math.min(reach, if room - keepStart > 2 then room - keepStart else room)
				end
				-- (from where its straight run, lying on the major's surface, ends: as far off the road's own heights as that
				-- leaves it there, easing back to them by reach; a road climbing away from the junction comes down to the run
				-- before it, not all at once after it)
				reach = math.min(reach, toRails(sEnd, dir))
				local q = roadPoint(ctx, sEnd + dir * rm)
				local len = math.max(reach - rm, 1)
				local d = math.max(math.abs(s - sEnd) - rm, 0)
				if d < len then
					y += (surfaceHeight(ap.major, q) - q.Y) * 0.5 * (1 + math.cos(math.pi * d / len))
				end
			end
		end
		return Vector3.new(p.X, y, p.Z)
	end
	local twisting: { any } = {}
	-- the straight run's start (lying on the major's surface) and the twist's joints back from it, from the junction
	-- out
	local function twistJoints(ap: any, sEnd: number, rm: number, k: number, dir: number): { any }
		local out = {}
		if not ap then
			return out
		end
		for j = 0, math.max(k, 0) do
			local s = sEnd - dir * (rm + j * piece)
			local p = eased(s, (roadPoint(ctx, s)))
			if j == 0 and ap.swung and rm < ap.room - 1e-3 then
				-- (one swung in, see junctionApproaches, cut back: still straight the way it was to run)
				local far = sEnd - dir * ap.room
				far = if ctx.hp.closed then far else math.clamp(far, 0, total)
				local to = ap.e:Lerp((roadPoint(ctx, far)), math.min(rm / math.max(math.abs(far - sEnd), 1e-3), 1))
				p = Vector3.new(to.X, p.Y, to.Z)
			end
			table.insert(out, p)
			if j > 0 and j < k then
				table.insert(twisting, { at = p, ap = ap, share = 1 - j / k })
			end
		end
		return out
	end
	-- (none just short of where a straight run starts: what runs along the road's inside there, a sidewalk say, would fold
	-- back over the bend between them)
	local clear = math.clamp(ctx.W / 4, 1e-3, 6)
	local own: { any } = {}
	for _, shift in (if ctx.hp.closed then { 0, total } else { 0 }) do
		for v, p in ctx.pd.path do
			local s = ctx.hp.cum[v] + shift
			-- (all those of what comes up to rails right behind the junction, where that runs straight on: it climbs evenly from one to the next)
			local off = if meets and math.abs(ctx.pd.turn[v] or 0) < 1e-4 then 1 else clear
			if s > lo + (if st.start then off else 1e-3) and s < hi - (if st.finish then off else 1e-3) then
				table.insert(own, eased(s, p))
			end
		end
	end
	-- (past a straight run that turn lanes added at its junction go on from round the road's own bends, ap.bayFollow: none
	-- so near it that the bays couldn't widen round the bend there, see buildGenerated's flarePieces - its mitre across
	-- them reaching further along than 0.4 of the pieces either side - at the run's end `at` (before it, `from`) or at the
	-- point the run then goes straight on to; how many of the road's own points that leaves out, on through `list` from
	-- index k by step, or all of them where the road's own free end, `beyond`, is the first point it can go on to)
	local function bayClear(ap: any?, from: any, at: any, list: { any }, k: number, step: number, beyond: any?): number
		if not (ap and ap.bay and ap.bayFollow) then
			return 0
		end
		local out = ctx.W / 2 + math.max(ap.bay[1] or 0, ap.bay[-1] or 0)
		local function gentle(a: any, b: any, c: any?): boolean
			if not c then
				return true
			end
			local u, v = Vector3.new(b.X - a.X, 0, b.Z - a.Z), Vector3.new(c.X - b.X, 0, c.Z - b.Z)
			if u.Magnitude < 1e-3 or v.Magnitude < 1e-3 then
				return true
			end
			local phi = math.acos(math.clamp(u.Unit:Dot(v.Unit), -1, 1))
			return out * math.tan(phi / 2) <= 0.4 * math.min(u.Magnitude, v.Magnitude)
		end
		if Vector3.new(at.X - from.X, 0, at.Z - from.Z).Magnitude < 1e-3 then
			return 0
		end
		local skip = 0
		while list[k] or beyond do
			local p = list[k] or beyond
			if gentle(from, at, p) and (p == beyond or gentle(at, p, list[k + step] or beyond)) then
				return skip
			end
			-- (no further than the bays could reach: else as it was, the bays shortened to the run, see junctionApproaches)
			if p == beyond or Vector3.new(p.X - at.X, 0, p.Z - at.Z).Magnitude > (ap.bayNeed or 0) + out then
				return 0
			end
			skip += 1
			k += step
		end
		return 0
	end
	local pts: { any } = { if st.start then st.start.e else eased(st.s0, (roadPoint(ctx, st.s0))) }
	for _, p in twistJoints(st.start, st.s0, roomA, kA, -1) do
		table.insert(pts, p)
	end
	local toFinish = twistJoints(st.finish, st.s1, roomB, kB, 1)
	-- (a run longer than the road leans for as the major climbs, see JoinHeights: joints along it where that ends and after, straight on in plan)
	local function leaving(sEnd: number, rm: number, dir: number, e: any, start: any): { any }
		local bank, path, out = ctx.pd.bank, ctx.pd.path, {}
		local _, sg = roadPoint(ctx, sEnd)
		if not bank or not sg.k0 or math.abs(sg.k0 + sg.k1) < 1e-4 then
			return out
		end
		local along: { any } = {}
		for v = 1, #path do
			local on = (ctx.hp.cum[v] - sEnd) * dir
			on = if ctx.hp.closed then on % total else on
			if on > 2 and on < rm - 2 then
				table.insert(along, { on, v })
			end
		end
		table.sort(along, function(a: any, b: any): boolean
			return a[1] < b[1]
		end)
		local all, last = (sg.k0 + sg.k1) / 2, nil :: any
		for _, one in along do
			local p = e:Lerp(start, one[1] / rm)
			local q = Vector3.new(p.X, path[one[2]].Y, p.Z)
			if math.abs(bank[one[2]] - all) < 1e-3 then
				last = q
			else
				if last then
					table.insert(out, last)
					last = nil
				end
				table.insert(out, q)
			end
		end
		return out
	end
	if st.start then
		for i, q in leaving(st.s0, roomA, 1, st.start.e, pts[2]) do
			table.insert(pts, 1 + i, q)
		end
	end
	if st.finish then
		local more = leaving(st.s1, roomB, -1, st.finish.e, toFinish[1])
		for i = #more, 1, -1 do
			table.insert(toFinish, 1, more[i])
		end
	end
	local finishAt = if st.finish then st.finish.e else eased(st.s1, (roadPoint(ctx, st.s1)))
	-- (the road's own free end past the other end of the stretch, where it has one: not one joined to another's)
	local freeStart = if not st.start and not ctx.hp.closed and not joined.start and st.s0 <= 1e-6 then pts[1] else nil
	local freeFinish = if not st.finish and not ctx.hp.closed and not joined.finish and st.s1 >= ctx.hp.total - 1e-6
		then finishAt
		else nil
	local first = 1 + bayClear(st.start, pts[#pts - 1], pts[#pts], own, 1, 1, if #toFinish == 0 then freeFinish else nil)
	local last = #own - bayClear(st.finish, if #toFinish > 1 then toFinish[#toFinish - 1] else finishAt, toFinish[#toFinish] or finishAt,
		own, #own, -1, if #pts == 1 then freeStart else nil)
	for v = first, last do
		table.insert(pts, own[v])
	end
	for j = #toFinish, 1, -1 do
		table.insert(pts, toFinish[j])
	end
	table.insert(pts, finishAt)
	-- (where the straight runs take all of it, one starts right at the road's own end, or where the other does: one point there)
	for i = #pts - 1, 2, -1 do
		if math.min((pts[i] - pts[i - 1]).Magnitude, (pts[i] - pts[i + 1]).Magnitude) < 0.05 then
			table.remove(pts, i)
		end
	end
	-- (a straight run's start where it doesn't twist goes where the road runs straight on through it anyway)
	local function straightThrough(i: number): boolean
		local a, p, b = pts[i - 1], pts[i], pts[i + 1]
		local ab = b - a
		local t = math.clamp((p - a):Dot(ab) / math.max(ab:Dot(ab), 1e-9), 0, 1)
		return (a + ab * t - p).Magnitude < 0.02
	end
	if st.finish and kB < 0 and #pts >= 3 and straightThrough(#pts - 1) then
		table.remove(pts, (#pts - 1))
	end
	if st.start and kA < 0 and #pts >= 3 and straightThrough(2) then
		table.remove(pts, 2)
	end
	return pts, twisting
end

-- Whether stretch pd, W wide, that leans at its end, point e, as the major road J climbs there (see JoinHeights), has left that one's plane at its point v already:
-- leaning less, or on its way to another road's close by.
local function leavesPlane(pd: any, v: number, e: number, J: any, W: number): boolean
	local lean = pd.banked and pd.bank and pd.bank[v]
	if not lean or math.abs(pd.bank[e]) < 1e-6 then
		return false
	end
	local p, sg = pd.path[v], pd.segs[math.min(v, #pd.segs)]
	local r = sg.r * (W / 2)
	return math.abs(surfaceHeight(J, p + r) - surfaceHeight(J, p - r) - lean * W) > 0.04 or math.abs(surfaceHeight(J, p) - p.Y) > 0.04
end

-- The curb return at corner c of approach ap: plan points round it from the minor road's edge to the major's, at the
-- major road's surface carried out past its edge (as the minor's last piece lies too); nil for a square corner.
local function curbLine(ap: any, c: any): { any }?
	if not c.arc then
		return nil
	end
	local pts = {}
	for _, q in c.arc do
		table.insert(pts, Vector3.new(q.X, surfaceHeight(ap.major, q), q.Z))
	end
	return pts
end

-- Whether a sidewalk runs round corner c of approach ap: either road has one on that side (for a corner between two
-- roads stopping side by side, c.between: see roadJoins, the other of those).
local function cornerWalk(ap: any, c: any): boolean
	return ap.minor.sidewalk[c.mSide * ap.dirIn] or (if c.between then c.between.walk else ap.major.sidewalk[ap.side])
end

-- Plan triangles tris (see junctionApproaches) laid on the major road's surface at approach ap (carried out past its
-- edge): as wedges `thickness` deep, or (lower) their copies a road's thickness down, `depth` deep. Returns the part count.
local function emitJunctionFill(parent: any, base: any, ap: any, tris: { any }, thickness: number, name: string, lower: boolean?, depth: number?): number
	local J, made = ap.major, 0
	local function lift(q: any): any
		return Vector3.new(q.X, surfaceHeight(J, q), q.Z)
	end
	for _, t in tris do
		local a, b, c = lift(t[1]), lift(t[2]), lift(t[3])
		if lower then
			a, b, c = lowerTriangle({ a, b, c }, thickness)
		end
		made += emitTriangle(parent, base, a, b, c, depth or thickness, name)
	end
	return made
end

return {
	roadStretches = roadStretches,
	stubOf = stubOf,
	stretchPath = stretchPath,
	leavesPlane = leavesPlane,
	curbLine = curbLine,
	cornerWalk = cornerWalk,
	emitJunctionFill = emitJunctionFill,
}
