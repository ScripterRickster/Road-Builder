--[[
	Banking: Banked curves (Banked Curves, Road tab): how far a Generated road leans into each of its bends and where it
	lies level (bankPath), and the lean at any point of a road while it's built, for what lies along it to lean with it
	(over, slopeAt, frame, up).
]]

local Config = require(script.Parent.Config)
local CurveFit = require(script.Parent.CurveFit)
local Path = require(script.Parent.Path)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local Tuning = Config.Tuning
local frameFor = CurveFit.frameFor
local smoothBend = CurveFit.smoothBend
local fitOptions = CurveFit.fitOptions
local pathData = Path.pathData

local Banking: any = {}

-- A banked road leans by a shear: its lanes, edges and everything along it keep their place in plan, each as far up or
-- down as it lies out from the centerline times the bank there, k (the tangent of the bank angle: + where the road's
-- right side is the raised one, as round a bend to the left). On an even bank round a level curve, the planes of
-- neighbouring pieces meet all along the bisector between them, so no piece twists. The centerline itself is raised by
-- the bank's lift, by what stays where the road lay unbanked (Banked Around): its inside edge (its sidewalk's, on that
-- side), so nothing of it sinks into the ground; its centerline; or its outside edge.
-- pd (see pathData) then has banked = true, bank[v] and lift[v] at each vertex v, and each of its pieces where either
-- isn't 0 k0 / k1 and l0 / l1: those at its start and end.

-- Roblox's own gravity (studs a second, each second), for Bank By: Design Speed.
local GRAVITY = 196.2
-- a curve that would bank by less than this (its tangent), or turning by less than this in all, stays level; and so does a
-- joint where the bank puts neither edge further than this from level
local LEAST_BANK, LEAST_TURN, LEVEL = math.tan(math.rad(0.5)), math.rad(3), 0.002
-- how much of a curve's steepest bank any part of it needs to be banked just as that is (one bank all round a curve,
-- not one rising and falling with each wobble of it)
local SAME_BANK = 0.6
-- Transition Length 0: long enough that the raised edge climbs no steeper than this (studs along per stud up, over twice
-- that at its middle), within these; any other at least half of that; and either no shorter than this for each stud one
-- edge ends up over the other
local RUNOFF, LEAST_RUNOFF, MOST_RUNOFF, STEEPEST_RUNOFF = 12, 30, 600, 4

-- How far (studs) the triangles of a piece leaning on along it may stray from an even twist between its ends, where it's
-- cut into strips across to keep them to it: a road's (see roadSurface), and paint's lying on it (see Emit.emitPolyline),
-- so that one never cuts into the other by more than a hair; more with Simplify Curves & Inclines.
function Banking.twistGap(): number
	return if S.Simplify then 0.12 else 0.04
end

-- The most strips such a piece is cut into, on a road halfW to either side: Most Strips Per Climbing Bend; over 192 studs
-- wide, more by as much as it's wider, so that none is wider (and folds more sharply) than at 192.
function Banking.mostStrips(halfW: number): number
	return math.ceil(Tuning.MAX_STRIPS * math.max(halfW / 96, 1))
end

-- Whether the settings in force bank a road's curves: a Generated road's, its markings parts (a texture, or a road mesh of
-- its own, can't be carried onto the triangles a banked piece is laid as).
function Banking.on(): boolean
	return S.BankedCurves == true and S.Style == "Generated" and S.MarkingStyle ~= "Texture" and not S.RoadMesh
end

-- Whether a road through waypoints `points` turns enough for any curve of it to bank.
function Banking.turns(points: { any }): boolean
	local turned, last = 0, nil
	for k = 2, #points do
		local way = Vector3.new(points[k].X - points[k - 1].X, 0, points[k].Z - points[k - 1].Z)
		if way.Magnitude > 1e-3 then
			way = way.Unit
			if last then
				turned += math.acos(math.clamp(last:Dot(way), -1, 1))
			end
			last = way
		end
	end
	return turned >= LEAST_TURN
end

-- The most the surface of a road with stored settings `set` may stand off where it lies unbanked, where it's banked: 0
-- without Banked Curves.
function Banking.most(set: any): number
	if set.BankedCurves ~= true or (set.Style or DEFAULTS.Style) ~= "Generated" then
		return 0
	end
	local function num(key: string): number
		return tonumber(set[key]) or DEFAULTS[key]
	end
	local walks = (if set.LeftSidewalk == true then 1 else 0) + (if set.RightSidewalk == true then 1 else 0)
	return math.tan(math.rad(math.clamp(num("BankAngle"), 0, 60))) * (num("Width") + walks * num("SidewalkWidth"))
end

-- How far the road reaches out from its centerline on `side` (1: its right, -1: its left): to its edge, or its sidewalk's
-- outer one.
local function reachOf(side: number, halfW: number): number
	local walk = if side > 0 then S.RightSidewalk else S.LeftSidewalk
	return halfW + (if walk then math.max(S.SidewalkWidth, 0) else 0)
end

-- The bank (its tangent) a curve of radius 1 / curve takes with settings `set`: Fixed Angle, the Max Bank Angle on any
-- curve tighter than Widest Curve Banked; Design Speed, what keeps traffic going round at that speed from being pushed
-- either way, up to the Max Bank Angle.
local function bankFor(set: any, curve: number): number
	local most = math.tan(math.rad(math.clamp(set.BankAngle, 0, 60)))
	if set.BankBy == "Fixed Angle" then
		return if curve * math.max(set.BankWidest, 1) >= 1 then most else 0
	end
	local k = math.min(set.BankSpeed ^ 2 * curve / GRAVITY, most)
	return if k >= LEAST_BANK then k else 0
end

-- How long a road with settings `set` takes to ease into a bank k (its tangent), outL and outR how far it reaches out to
-- its left and right: by how much higher its raised side ends up than the level road, or its Transition Length (either as
-- long as keeps its edges from climbing too steeply).
local function runoff(set: any, k: number, outL: number, outR: number): number
	local rise = k * (if set.BankPivot == "Centerline" then math.max(outL, outR) else outL + outR)
	local own = math.clamp(RUNOFF * rise, LEAST_RUNOFF, MOST_RUNOFF)
	if set.BankTransition > 0 then
		own = math.max(set.BankTransition, own / 2)
	end
	return math.max(own, STEEPEST_RUNOFF * k * (outL + outR))
end

-- What a curve `radius` studs round is built as with settings `set` (whole, as the panel's): its bank in degrees, how much
-- higher that puts its outside than its inside, and the length of the transitions either side of it (0, 0, 0: level).
function Banking.curveOf(set: any, radius: number): (number, number, number)
	local k = bankFor(set, 1 / math.max(radius, 1))
	if k <= 0 then
		return 0, 0, 0
	end
	local half = set.Width / 2
	local outL = half + (if set.LeftSidewalk then set.SidewalkWidth else 0)
	local outR = half + (if set.RightSidewalk then set.SidewalkWidth else 0)
	return math.deg(math.atan(k)), k * (outL + outR), runoff(set, k, outL, outR)
end

-- A raised cosine as wide as 1, from -0.5 to 0.5: its integral up to x, itself, and its slope.
local function rampUp(x: number): number
	if x <= -0.5 then
		return 0
	elseif x >= 0.5 then
		return 1
	end
	return 0.5 + x + math.sin(2 * math.pi * x) / (2 * math.pi)
end
local function rampRate(x: number): number
	return if math.abs(x) < 0.5 then 1 + math.cos(2 * math.pi * x) else 0
end
local function rampBend(x: number): number
	return if math.abs(x) < 0.5 then -2 * math.pi * math.sin(2 * math.pi * x) else 0
end

-- The plan length of each piece of pd, how far along (in plan) each of its vertices lies, and its plan length in all.
local function planLengths(pd: any): ({ number }, { number }, number)
	local lens, starts, total = table.create(#pd.segs), table.create(#pd.segs + 1, 0), 0
	for i, sg in pd.segs do
		local dx, dz = sg.b.X - sg.a.X, sg.b.Z - sg.a.Z
		lens[i] = math.sqrt(dx * dx + dz * dz)
		total += lens[i]
		starts[i + 1] = total
	end
	return lens, starts, total
end

-- For road pd (hp: its pathHelper): a function turning a distance along it as it climbs into one in plan, as bankPath's
-- level takes them; past its ends, or round a loop on another lap, as far on; and its plan length.
function Banking.planOf(pd: any, hp: any): ((number) -> number, number)
	local lens, starts, planTotal = planLengths(pd)
	local total = hp.total
	return function(s: number): number
		if math.abs(s) > 1e8 then
			return s
		end
		local lap = 0
		if hp.closed and total > 0 then
			lap = math.floor(s / total)
			s -= lap * total
		elseif s < 0 or s > total then
			return if s < 0 then s else planTotal + s - total
		end
		local i, t = hp.at(s)
		return lap * planTotal + starts[i] + lens[i] * t / math.max(pd.segs[i].len, 1e-9)
	end, planTotal
end

-- How far from a joint turning by phi a road halfW to either side can be parted again: past the inside corner of its
-- pieces there.
local function bendRoom(phi: number, halfW: number): number
	return halfW * math.tan(math.min(math.abs(phi), 2.8) / 2) + 1.5
end

-- The most either edge of a road halfW to either side may bend where two of its pieces meet (the Max Bend), and the most a
-- piece may lean on from its start to its end (most of that bend, nor more than its strips keep it near an even twist, see
-- twistGap).
local function leanLimits(halfW: number): (number, number)
	local bend: number = fitOptions(halfW) or smoothBend()
	return bend, math.min(0.75 * bend, 2 * Banking.mostStrips(halfW) * 4 * Banking.twistGap() / (2 * halfW))
end

-- The bank of road pd (as laid out unbanked, halfW to either side), its settings in force: at(s) -> bank, lift, how
-- many pieces a stud it takes to follow them there (none finer than the Max Bend needs), and where across it it climbs or
-- falls most on into them (studs out to its right: one of its edges, or between where both move), s studs along it in
-- plan; and, in order, where along it each bank starts from level or is back to it. nil
-- where it banks nowhere. level = stretches of it ({ from, to }, in plan) that stay level all along (past an open road's
-- ends always, and round its sharp corners, see roundAt), and a little on past a bend they'd end right by; a bend banks as
-- far as it eases in and out of them over the Transition Length.
local function profile(pd: any, halfW: number, level: { any }): (((number) -> (number, number, number, number))?, { number })
	local turn, segs, segCount, closed = pd.turn, pd.segs, #pd.segs, pd.closed
	local lens, starts, total = planLengths(pd)
	if total < 1 then
		return nil, {}
	end
	-- Where it can't lean: round a corner over the Miter Limit (its pieces square there, see roadSurface's roundAt), and
	-- along a piece whose bends are tighter than the road can be laid as triangles round them (its inside folding over
	-- itself), and those beside it whose inside edge runs less than half as far as their middle (leaning on there, it'd
	-- climb steeply along that edge).
	local limit = math.rad(S.MiterLimit)
	local tight: { [number]: boolean }, inside: { number } = {}, table.create(segCount, 1)
	for i = 1, segCount do
		local left, right = 0, 0
		for _, v in { i, i % #pd.path + 1 } do
			local phi = turn[v] or 0
			local cut = halfW * math.tan(math.min(math.abs(phi), 3) / 2)
			if phi > 0 then
				left += cut
			else
				right += cut
			end
		end
		tight[i] = math.max(left, right) > lens[i] - 0.1
		inside[i] = 1 - math.max(left, right) / math.max(lens[i], 1e-9)
	end
	for _, step in { 1, -1 } do
		-- (each way along it, twice round a loop)
		for k = 1, if closed then 2 * segCount else segCount do
			local i = (if step > 0 then k - 1 else -k) % segCount + 1
			local before = i - step
			if closed then
				before = (before - 1) % segCount + 1
			end
			if inside[i] < 0.5 and tight[before] then
				tight[i] = true
			end
		end
	end
	local function leans(v: number): boolean
		local before = if v > 1 then v - 1 else segCount
		return math.abs(turn[v] or 0) <= limit and not tight[before] and not tight[v]
	end
	-- The road's bends (those it can lean round): { a, b (from and to, in plan), sign (1: to the left), turn, bank }: each
	-- vertex's turn spread over half of the pieces either side of it, no more of one it runs straight on from than of the
	-- other.
	local function sameWay(v: number, phi: number): boolean
		if closed then
			v = (v - 1) % segCount + 1
		elseif v < 2 or v > segCount then
			return false
		end
		local other = turn[v] or 0
		return math.abs(other) >= 1e-3 and other * phi > 0 and leans(v)
	end
	local bends: { any } = {}
	local steepest = 0
	for v = if closed then 1 else 2, segCount do
		local phi = turn[v] or 0
		if math.abs(phi) >= 1e-3 and leans(v) then
			local before, after = lens[if v > 1 then v - 1 else segCount], lens[v]
			local short = math.min(before, after) / 2
			local a = if sameWay(v - 1, phi) then before / 2 else short
			local b = if sameWay(v + 1, phi) then after / 2 else short
			local bank = bankFor(S, math.abs(phi) / math.max(a + b, 1e-3))
			steepest = math.max(steepest, bank)
			table.insert(bends, { a = starts[v] - a, b = starts[v] + b, sign = if phi > 0 then 1 else -1, turn = math.abs(phi), bank = bank })
		end
	end
	if steepest <= 0 then
		return nil, {}
	end
	local L = runoff(S, steepest, reachOf(-1, halfW), reachOf(1, halfW))
	if closed then
		L = math.min(L, total)
	end

	-- Curves: bends the same way, no further apart than half a transition. (Round a loop, from where one starts.)
	local curves: { { any } } = {}
	local gap = L / 2
	local function joins(x: any, y: any): boolean
		return x.sign == y.sign and y.a - x.b <= gap
	end
	local round = false
	if closed and #bends > 0 then
		local first: number? = nil
		for k = 1, #bends do
			local prev = bends[(k - 2) % #bends + 1]
			local before = if k > 1 then prev else { sign = prev.sign, a = prev.a - total, b = prev.b - total }
			if not joins(before, bends[k]) then
				first = k
				break
			end
		end
		if first then
			local list = {}
			for k = 0, #bends - 1 do
				local i = first + k
				local b = bends[(i - 1) % #bends + 1]
				if i > #bends then
					b = table.clone(b)
					b.a, b.b = b.a + total, b.b + total
				end
				table.insert(list, b)
			end
			bends = list
		else
			-- (it turns the one way all round)
			round = true
		end
	end
	for _, b in bends do
		local curve = curves[#curves]
		if curve and joins(curve[#curve], b) then
			table.insert(curve, b)
		else
			table.insert(curves, { b })
		end
	end

	-- Each curve's bank: what its tightest part takes, evened out over the parts taking nearly as much (a curve through
	-- waypoints is never quite round), all along between the first and the last of those (a stretch between taking much
	-- less for over two transitions apart); then the same of what's left either side.
	local flats: { any } = {}
	local function flatten(curve: { any }, i0: number, i1: number)
		local top: number?, bank = nil, 0
		for i = i0, i1 do
			if curve[i].bank > bank then
				top, bank = i, curve[i].bank
			end
		end
		if not top then
			return
		end
		local lo: number, hi: number = top, top
		for i = top + 1, i1 do
			if curve[i].a - curve[hi].b > 2 * L then
				break
			elseif curve[i].bank >= SAME_BANK * bank then
				hi = i
			end
		end
		for i = top - 1, i0, -1 do
			if curve[lo].a - curve[i].b > 2 * L then
				break
			elseif curve[i].bank >= SAME_BANK * bank then
				lo = i
			end
		end
		flatten(curve, i0, lo - 1)
		local sum, len = 0, 0
		for i = lo, hi do
			local b = curve[i]
			if b.bank >= SAME_BANK * bank then
				sum += b.bank * (b.b - b.a)
				len += b.b - b.a
			end
		end
		table.insert(flats, { a = curve[lo].a, b = curve[hi].b, k = curve[top].sign * sum / math.max(len, 1e-9) })
		flatten(curve, hi + 1, i1)
	end
	for _, curve in curves do
		local turned = 0
		for _, b in curve do
			turned += b.turn
		end
		if turned >= LEAST_TURN then
			flatten(curve, 1, #curve)
		end
	end
	if #flats == 0 then
		return nil, {}
	end

	-- (two thirds of each transition before the curve, a third round its start)
	local count = #flats
	for i = 1, count do
		local f = flats[i]
		local nxt = if i < count then flats[i + 1] elseif closed then flats[1] else nil
		local room = if nxt then (if i < count then nxt.a else nxt.a + total) - f.b else math.huge
		f.after = if room > 0.01 then math.min(L / 6, room / 2) else 0
		local prv = if i > 1 then flats[i - 1] elseif closed then flats[count] else nil
		room = if prv then f.a - (if i > 1 then prv.b else prv.b - total) else math.huge
		f.before = if room > 0.01 then math.min(L / 6, room / 2) else 0
	end
	for _, f in flats do
		f.a -= f.before
		f.b += f.after
	end
	-- (a loop turning the one way at the one bank all round)
	local endless = round and count == 1
	if endless then
		flats[1].a, flats[1].b = -1e9, 1e9
	end

	-- Level where it must lie level: the banks end half a transition short of there.
	local keep: { any } = {}
	local function clear(from: number, to: number)
		for _, lap in (if closed then { -total, 0, total } else { 0 }) do
			table.insert(keep, { from + lap - L / 2, to + lap + L / 2 })
		end
	end
	-- (s, where a level stretch ends going `way`: past a bend it lies by, where bankPath can part the road, so the piece
	-- before that lies level as a box; where it can't there, nor past the next, right there)
	local function pastBend(s: number, way: number): number
		local lap = if closed then math.floor(s / total) * total else 0
		local x = s - lap
		if x <= 0 or x >= total then
			return s
		end
		for _ = 1, 3 do
			local by: number? = nil
			for v, phi in turn do
				local room = if math.abs(phi) >= 1e-3 then bendRoom(phi, halfW) + 0.1 else 0
				if math.abs(x - starts[v]) < room - 1e-3 then
					by = starts[v] + way * room
				end
			end
			if not by then
				return lap + x
			end
			x = by
		end
		return s
	end
	for _, r in level do
		clear(pastBend(r[1], -1), pastBend(r[2], 1))
	end
	if not closed then
		clear(-1e9, 0)
		clear(total, 1e9)
	end
	for v, phi in turn do
		if math.abs(phi) > limit then
			-- (as far as the round filling its outside reaches, or its boxes past their inside corner)
			local reach = halfW * math.max(math.tan(math.min(math.abs(phi), math.rad(150)) / 2), 1) + 1
			clear(pastBend(starts[v] - reach, -1), pastBend(starts[v] + reach, 1))
		end
	end
	-- (as far as the boxes along pieces i0 to i1, too tight to lean, reach over the road before them (way -1) or after them:
	-- mitered and square-ended, their corners inside the bend lie well along its legs)
	local function boxesTo(i0: number, i1: number, way: number): number
		local furthest = if way < 0 then starts[i0] else starts[i1 + 1]
		local most = furthest + way * 3 * halfW
		for i = i0, i1 do
			local sg = segs[i]
			local phi = math.abs(turn[if way < 0 then i else i % #pd.path + 1] or 0)
			local on = way * (if phi <= limit then halfW * math.tan(phi / 2) else 0) / math.max(lens[i], 1e-9)
			local p = if way < 0 then sg.a else sg.b
			local x, z = p.X + (sg.b.X - sg.a.X) * on, p.Z + (sg.b.Z - sg.a.Z) * on
			for side = -halfW, halfW, 2 * halfW do
				local qx, qz = x + sg.r.X * side, z + sg.r.Z * side
				local j, lap = if way < 0 then i0 - 1 else i1 + 1, 0
				for _ = 1, segCount do
					if closed and (j < 1 or j > segCount) then
						j -= way * segCount
						lap += way * total
					end
					local other = segs[j]
					local start = if other then starts[j] + lap else 0
					if not other or (if way < 0 then start + lens[j] < most else start > most) then
						break
					end
					local ux, uz = (other.b.X - other.a.X) / math.max(lens[j], 1e-9), (other.b.Z - other.a.Z) / math.max(lens[j], 1e-9)
					local dx, dz = qx - other.a.X, qz - other.a.Z
					local t = dx * ux + dz * uz
					if (if way < 0 then t >= lens[j] else t <= 0) then
						break
					end
					if math.abs(dx * other.r.X + dz * other.r.Z) <= halfW + 1 then
						local s = start + math.clamp(t, 0, lens[j])
						furthest = if way < 0 then math.min(furthest, s) else math.max(furthest, s)
					end
					if t > 0 and t < lens[j] then
						break
					end
					j += way
				end
			end
		end
		return furthest
	end
	local first = 1
	while first <= segCount do
		local last = first
		if tight[first] then
			while tight[last + 1] do
				last += 1
			end
			clear(pastBend(boxesTo(first, last, -1), -1), pastBend(boxesTo(first, last, 1), 1))
		end
		first = last + 1
	end
	table.sort(keep, function(x: any, y: any): boolean
		return x[1] < y[1]
	end)
	-- (none where so little of it is left between two that it'd lean by less than a third of its bank before easing out)
	local banks: { any } = {}
	for _, f in flats do
		local a = f.a
		local function bank(b: number)
			if b - a > L / 6 then
				table.insert(banks, { a = a, b = b, k = f.k })
			end
		end
		for _, z in keep do
			if z[1] >= f.b then
				break
			elseif z[2] > a then
				bank(z[1])
				a = z[2]
			end
		end
		bank(f.b)
	end
	if #banks == 0 then
		return nil, {}
	end
	-- (each one's lift: by how far out what stays where it lay lies, on the bend's inside, or outside)
	for _, f in banks do
		local inside = if f.k > 0 then -1 else 1
		f.lift = if S.BankPivot == "Centerline" then 0
			elseif S.BankPivot == "Outside Edge" then -math.abs(f.k) * reachOf(-inside, halfW)
			else math.abs(f.k) * reachOf(inside, halfW)
	end
	if closed and not endless then
		for i = 1, #banks do
			local f = banks[i]
			for _, lap in { -2 * total, -total, total, 2 * total } do
				table.insert(banks, { a = f.a + lap, b = f.b + lap, k = f.k, lift = f.lift })
			end
		end
	end

	local bend, most = leanLimits(halfW)
	local outL, outR = reachOf(-1, halfW), reachOf(1, halfW)
	local function at(s: number): (number, number, number, number)
		local k, lift, rate, rise, bendK, bendLift = 0, 0, 0, 0, 0, 0
		for _, f in banks do
			local x0, x1 = (s - f.a) / L, (s - f.b) / L
			if x0 > -0.5 and x1 < 0.5 then
				local share = rampUp(x0) - rampUp(x1)
				local curveAt = (rampBend(x0) - rampBend(x1)) / (L * L)
				k += f.k * share
				lift += f.lift * share
				local rateAt = (rampRate(x0) - rampRate(x1)) / L
				rate += f.k * rateAt
				rise += f.lift * rateAt
				bendK += f.k * curveAt
				bendLift += f.lift * curveAt
			end
		end
		local crease = math.max(math.abs(bendLift - bendK * outL), math.abs(bendLift + bendK * outR))
		local left, right = math.abs(rise - rate * outL), math.abs(rise + rate * outR)
		return if math.abs(k) > 1e-7 then k else 0, if math.abs(lift) > 1e-7 then lift else 0,
			math.max(math.abs(rate) / most, crease / bend), (right * outR - left * outL) / math.max(left + right, 1e-12)
	end
	local edges: { number } = {}
	for _, f in banks do
		for _, s in { f.a - L / 2, f.b + L / 2 } do
			local k, lift = at(s)
			if s > 0 and s < total and k == 0 and lift == 0 then
				table.insert(edges, s)
			end
		end
	end
	table.sort(edges)
	return at, edges
end

-- Puts bank[v] and lift[v] (see above) on pd's pieces, for each to know its own at either end.
local function onPieces(pd: any, bank: { number }, lift: { number })
	local n = #pd.path
	pd.banked, pd.bank, pd.lift = true, bank, lift
	for i, sg in pd.segs do
		local v2 = i % n + 1
		local k0, k1, l0, l1 = bank[i], bank[v2], lift[i], lift[v2]
		if k0 ~= 0 or k1 ~= 0 or l0 ~= 0 or l1 ~= 0 then
			sg.k0, sg.k1, sg.l0, sg.l1 = k0, k1, l0, l1
		end
	end
end

-- How high path pd lies s studs along it in plan, as a function of s; and how long it is in plan.
local function heightsAlong(pd: any): ((number) -> number, number)
	local _, starts, total = planLengths(pd)
	local segs, count = pd.segs, #pd.segs
	return function(s: number): number
		local lo, hi = 1, count
		while lo < hi do
			local mid = (lo + hi + 1) // 2
			if starts[mid] <= s then
				lo = mid
			else
				hi = mid - 1
			end
		end
		local len = math.max(starts[lo + 1] - starts[lo], 1e-9)
		return segs[lo].a.Y + (segs[lo].b.Y - segs[lo].a.Y) * math.clamp((s - starts[lo]) / len, 0, 1)
	end, total
end
Banking.heightsAlong = heightsAlong

-- A road's humps (see Crossings: where a railway track crosses it, it comes up, or down, to lie in the plane of the
-- track's rails, and eases back either side): each { s (how far along it in plan), half (it lies in that plane this far
-- either side), y, grade, k (the plane: its height at s, how it climbs a stud along the road, and across it to its right),
-- before, after (how long it takes to ease into it and back) }. One may follow a line instead of a plane: at(d), its height d
-- studs on from s, parted at `marks` (studs on from s) as that line is (see Switches); bend: how much a joint of what eases into it may bend; firm: { before, after }: true where it
-- eases straight into the plane of another, as long as that one eases into its own, not by way of the road's own height. Returns at(s) -> its bank and lift for
-- them, s studs along the road in plan (pd, as it lies without), and how many pieces a stud it takes to follow them; and where
-- along it each part of one starts and ends.
-- (halfW: how far its edges lie out, for the pieces it takes where one of a road that stops at another leans, see JoinHeights)
local HUMP_BEND = math.rad(3)
local function humpProfile(pd: any, humps: { any }, halfW: number?): ((number) -> (number, number, number), { number })
	local heightAt, total = heightsAlong(pd)
	local mostLean = 0
	if halfW then
		local _, most = leanLimits(halfW)
		mostLean = most
	end
	local list, edges = {}, {}
	for _, h in humps do
		for _, lap in if pd.closed then { -total, 0, total } else { 0 } do
			local c = table.clone(h)
			c.s += lap
			table.insert(list, c)
			for _, e in { c.s - c.half - c.before, c.s - c.half, c.s + c.half, c.s + c.half + c.after } do
				if e > 0 and e < total then
					table.insert(edges, e)
				end
			end
			for _, m in h.marks or {} do
				if c.s + m > 0 and c.s + m < total then
					table.insert(edges, c.s + m)
				end
			end
		end
	end
	table.sort(edges)
	return function(s: number): (number, number, number)
		-- (each hump's share: 1 in its plane, less and less out along its transitions; where two overlap, the nearer to its
		-- plane counting more, that one alone in its own)
		local shares, k, y, density = 0, 0, 0, 0
		local base: number? = nil
		for _, h in list do
			local d = s - h.s
			local out, long = math.abs(d) - h.half, math.max(if d < 0 then h.before else h.after, 1e-3)
			if out < long then
				local w = if out <= 0 then 1 else (1 + math.cos(math.pi * out / long)) / 2
				local share = if out > 0 and h.firm and h.firm[if d < 0 then "before" else "after"] then 1e4 * w else w / math.max(1 - w, 1e-7)
				base = base or heightAt(s)
				local rise = (if h.at then h.at(d) else h.y + h.grade * d) - (base :: number)
				shares += share
				k += share * h.k
				y += share * rise
				if out > 0 then
					local edge = if h.own and halfW then math.abs(h.k) * halfW else 0
					density = math.max(density, (math.abs(rise) + edge) * math.pi ^ 2 / (2 * long * long) / (h.bend or HUMP_BEND))
					if edge > 0 then
						density = math.max(density, math.abs(h.k) * math.pi / (2 * long) / mostLean)
					end
				end
			end
		end
		return k / (1 + shares), y / (1 + shares), density
	end, edges
end

Banking.humpProfile = humpProfile

-- Road pd (as computePath lays it out, halfW to either side; reach as pathData takes it) with its curves banked (where its
-- Banked Curves are on), and its humps, if any (see humpProfile), its settings in force: raised by its lift and in as many
-- more pieces as it takes to lean and climb evenly (those on straight runs and curves alike, clear of the bends its pieces
-- meet at), parted where each bank (and hump) starts and ends: what lies level stays a box (see roadSurface), for the road
-- to widen along (see buildGenerated's flares). level: see profile. pd itself where it neither banks nor rises.
function Banking.bankPath(pd: any, halfW: number, reach: number, level: { any }?, humps: { any }?): any
	local bankAt: any, edges: { number } = nil, {}
	if level and Banking.on() then
		bankAt, edges = profile(pd, halfW, level)
	end
	local humpAt: any, marks: { number } = nil, {}
	if humps and #humps > 0 then
		humpAt, marks = humpProfile(pd, humps, halfW)
	end
	if not (bankAt or humpAt) then
		return pd
	end
	edges = table.move(marks, 1, #marks, #edges + 1, table.clone(edges))
	table.sort(edges)
	local function at(s: number): (number, number, number, number)
		if not bankAt then
			return 0, 0, 0, 0
		end
		return bankAt(s)
	end
	local path, turn = pd.path, pd.turn
	local n = #path
	local lens, starts = planLengths(pd)
	local outL, outR = reachOf(-1, halfW), reachOf(1, halfW)
	-- Its points: { p (as it lay unbanked), s (how far along, in plan), turn, k, lift; and, parting piece i on from its
	-- start: i, fixed (where a bank starts or ends) }.
	local points: { any } = {}
	local function leaning(q: any, from: number): any
		local k, lift = at(q.s)
		if k ~= 0 or lift ~= 0 then
			k, lift = at(from)
		end
		if humpAt then
			local hk, hl = humpAt(q.s)
			k, lift = k + hk, lift + hl
		end
		local lies = math.abs(k) * math.max(outL, outR) + math.abs(lift) <= LEVEL
		q.k, q.lift = if lies then 0 else k, if lies then 0 else lift
		return q
	end
	local function joint(v: number)
		table.insert(points, leaning({ p = path[v], s = starts[v], turn = turn[v] or 0 }, starts[v]))
	end
	-- A point parting piece i, t studs on along it. Round a bend the road's edges are shorter than its middle inside it and
	-- longer outside, all of that right by each joint, where the pieces' miters take it off or add it: read off by how far
	-- along the middle it lies, the bank would have an edge climb in fits and starts, up to twice as steeply by each joint
	-- as between them. So it's read where a smooth bend would have the edge climbing most (across: another line along it, so
	-- far out to its right) as far along as it is there.
	local function parting(i: number, t: number, fixed: boolean?, across: number?): any
		local len = lens[i]
		local _, _, _, most = at(starts[i] + t)
		local x = across or most
		-- (d studs from the joint turning by phi, the piece's other one by other; beside: how long the next piece past it is)
		local function from(d: number, phi: number, other: number, beside: number): number
			local half = (if phi * other > 0 then len else math.min(len, beside)) / 2
			local cut = -x * math.tan(math.clamp(phi, -2.8, 2.8) / 2)
			return if d >= half or math.abs(cut) > 0.7 * half then d else math.max(d - cut, 0) / (1 - cut / half)
		end
		local first, last = turn[i] or 0, turn[i % n + 1] or 0
		local even = if t <= len / 2 then from(t, first, last, lens[(i - 2) % #lens + 1])
			else len - from(len - t, last, first, lens[i % #lens + 1])
		return leaning({ p = path[i]:Lerp(path[i % n + 1], t / len), s = starts[i] + t, turn = 0, i = i, fixed = fixed },
			starts[i] + even)
	end
	-- (where along piece i it can be parted: clear of its joints)
	local function room(i: number): (number, number)
		return bendRoom(turn[i] or 0, halfW), lens[i] - bendRoom(turn[i % n + 1] or 0, halfW)
	end
	for i = 1, #pd.segs do
		local s0, len = starts[i], lens[i]
		joint(i)
		local lo, hi = room(i)
		local before = -math.huge
		local parts = { 0 }
		for _, e in edges do
			local t = e - s0
			if t >= lo and t <= hi and t - parts[#parts] >= 1.5 then
				table.insert(parts, t)
			end
		end
		table.insert(parts, len)
		for m = 1, #parts - 1 do
			local from, to = parts[m], parts[m + 1]
			if m > 1 then
				before = from
				table.insert(points, parting(i, from, true))
			end
			-- (how many pieces it takes from there on, and where they part: evenly by how much of the lean's change each has)
			local steps = math.clamp(math.ceil((to - from) / 2), 2, 400)
			local sum, sums, last = 0, table.create(steps + 1, 0), nil
			for k = 0, steps do
				local s = s0 + from + (to - from) * k / steps
				local _, _, density = at(s)
				if humpAt then
					local _, _, more = humpAt(s)
					density = math.max(density, more)
				end
				density = math.min(density, 1 / 2)
				if last then
					sum += (last + density) / 2 * (to - from) / steps
				end
				sums[k + 1], last = sum, density
			end
			local pieces = math.ceil(sum - 0.05)
			local k = 1
			for j = 1, pieces - 1 do
				local want = sum * j / pieces
				while k < steps and sums[k + 1] < want do
					k += 1
				end
				local share = math.clamp((want - sums[k]) / math.max(sums[k + 1] - sums[k], 1e-9), 0, 1)
				local t = from + (k - 1 + share) / steps * (to - from)
				if t >= lo and t <= hi and t - before >= 1.5 and (m == #parts - 1 or to - t >= 1.5) then
					before = t
					table.insert(points, parting(i, t))
				end
			end
		end
	end
	if not pd.closed then
		joint(n)
	end

	-- Where an edge climbs steeply round a tight bend, a piece parted right by its joint is still far shorter along the edge
	-- inside it than its neighbours, and climbs the steeper there. So where either edge bends by more than the Max Bend at a
	-- point, or a piece leans on by more than it may, the point parting it there moves to where they do least (its bank read
	-- for whichever line along the road has them do so), or goes where they do no more without it.
	local bend, most = leanLimits(halfW)
	-- (the road along points `list`: the sharpest either edge bends at any but its first and last, of the Max Bend, or the
	-- most a piece of it leans on, of what it may; and all of those taken together, the sharpest counting most)
	local function strain(list: { any }): (number, number)
		local worst, all = 0, 0
		local function add(share: number)
			worst = math.max(worst, share)
			all += share ^ 4
		end
		local left: number?, right: number? = nil, nil
		for i = 2, #list do
			local a, b = list[i - 1], list[i]
			local on = b.s - a.s
			local bent = math.tan(math.clamp(a.turn, -2.8, 2.8) / 2) + math.tan(math.clamp(b.turn, -2.8, 2.8) / 2)
			local rise, twist = b.p.Y + b.lift - a.p.Y - a.lift, b.k - a.k
			local l, r = (rise - twist * outL) / math.max(on - outL * bent, 0.05), (rise + twist * outR) / math.max(on + outR * bent, 0.05)
			if left and right then
				add(math.abs(l - left) / bend)
				add(math.abs(r - right) / bend)
			end
			left, right = l, r
			add(math.abs(twist) / most)
		end
		return worst, all
	end
	for _ = 1, 3 do
		local settled = true
		local v = 2
		while v < #points do
			local q = points[v]
			if q.i and not q.fixed then
				local first = math.max(v - 2, 1)
				local near = table.move(points, first, math.min(v + 2, #points), 1, {})
				local spot = v - first + 1
				local worst, least = strain(near)
				if worst > 1 then
					least *= 0.9
					local lo, hi = room(q.i)
					lo = math.max(lo, points[v - 1].s + 1.5 - starts[q.i])
					hi = math.min(hi, points[v + 1].s - 1.5 - starts[q.i])
					local best: any = nil
					for j = 0, if hi > lo then 6 else -1 do
						for _, across in { false, -outL, -outL / 2, 0, outR / 2, outR } :: { any } do
							near[spot] = parting(q.i, lo + (hi - lo) * j / 6, nil, across or nil)
							local _, now = strain(near)
							if now < least then
								best, least = near[spot], now
							end
						end
					end
					table.remove(near, spot)
					local _, without = strain(near)
					if without <= least then
						table.remove(points, v)
						settled = false
						v = math.max(v - 1, 2)
						continue
					elseif best then
						points[v] = best
						settled = false
					end
				end
			end
			v += 1
		end
		if settled then
			break
		end
	end

	local pts = table.create(#points)
	local bank, lift = table.create(#points, 0), table.create(#points, 0)
	for v, q in points do
		pts[v] = q.p + Vector3.new(0, q.lift, 0)
		bank[v], lift[v] = q.k, q.lift
	end
	local out = pathData(pts, pd.closed, reach)
	if #out.path == #pts then
		-- (straight on in plan where it parts a piece, whatever the rounding)
		for v, q in points do
			if q.i then
				out.turn[v] = 0
			end
		end
	else
		-- (a piece within a hair of as long as a part can be, longer now that it climbs: split again, see pathData)
		local _, startsOut = planLengths(out)
		bank, lift = table.create(#out.path, 0), table.create(#out.path, 0)
		for v = 1, #out.path do
			local q = leaning({ s = startsOut[v] }, startsOut[v])
			bank[v], lift[v] = q.k, q.lift
		end
	end
	out.joined = pd.joined
	onPieces(out, bank, lift)
	-- (whether a curve of it banks, for the panel to say so where none does; and whether it rises to a crossing)
	out.leans, out.humped = bankAt ~= nil, humpAt ~= nil
	return out
end

-- The bank and lift of road pd at point q: where q projects onto it in plan, at the level nearest q's own (a road passing
-- over itself); 0, 0 where pd isn't banked.
local function bankAt(pd: any, q: any): (number, number)
	if not pd.banked then
		return 0, 0
	end
	local best, bestOff, k, lift = math.huge, math.huge, 0, 0
	for _, sg in pd.segs do
		local fx, fz = sg.d.X, sg.d.Z
		local fl2 = fx * fx + fz * fz
		if fl2 > 1e-12 then
			local t = math.clamp(((q.X - sg.a.X) * fx + (q.Z - sg.a.Z) * fz) / fl2, 0, sg.len)
			local dx, dz = q.X - sg.a.X - fx * t, q.Z - sg.a.Z - fz * t
			local dist, off = math.sqrt(dx * dx + dz * dz), math.abs(q.Y - sg.a.Y - sg.d.Y * t)
			if dist < best - 1e-3 or (dist < best + 1e-3 and off < bestOff) then
				best, bestOff = math.min(dist, best), off
				local f = t / math.max(sg.len, 1e-9)
				k = (sg.k0 or 0) + ((sg.k1 or 0) - (sg.k0 or 0)) * f
				lift = (sg.l0 or 0) + ((sg.l1 or 0) - (sg.l0 or 0)) * f
			end
		end
	end
	return k, lift
end
Banking.bankAt = bankAt

-- Banks `own` (a stretch of road pd between its junctions, laid out as a path of its own: see stretchPath) as pd is there.
function Banking.carry(own: any, pd: any)
	if not pd.banked then
		return
	end
	own.unfilled = pd.unfilled
	local n = #own.path
	local bank, lift, any = table.create(n, 0), table.create(n, 0), false
	for v, p in own.path do
		local k, l = bankAt(pd, p)
		bank[v], lift[v] = if math.abs(k) > 1e-6 then k else 0, if math.abs(l) > 1e-6 then l else 0
		any = any or bank[v] ~= 0 or lift[v] ~= 0
	end
	if any then
		onPieces(own, bank, lift)
	end
end

-- The height piece sg of a road's centerline lies at t studs along it as it would unbanked: without its lift.
function Banking.levelY(sg: any, t: number): number
	local y = sg.a.Y + sg.d.Y * t
	if sg.l0 then
		y -= sg.l0 + (sg.l1 - sg.l0) * math.clamp(t / math.max(sg.len, 1e-9), 0, 1)
	end
	return y
end

--------------------------------------------------------------------------------
-- The lean while a road is built
--------------------------------------------------------------------------------

-- The road being built, where it's banked: { grid (its pieces near each cell, CELL studs square), reach (how far out from
-- its centerline anything along it lies) }, see over.
local field: any = nil
local CELL = 32

-- Runs fn(...) with road pd's lean in force (none where it isn't banked), then what was; returns fn's results. Nothing
-- else runs meanwhile but where a build gives Studio a frame, which puts it aside (see Config.aside).
function Banking.over(pd: any, fn: any, ...: any): ...any
	local own = if pd and pd.banked then pd else nil
	if not own and not field then
		return fn(...)
	end
	local before = field
	field = nil
	if own then
		if not own.field then
			local reach = S.Width / 2 + math.max(S.SidewalkWidth, 0) + math.max(S.PlatformOverhang, 0) + 6
			local grid: { [string]: { any } } = {}
			for _, sg in own.segs do
				for cx = math.floor((math.min(sg.a.X, sg.b.X) - reach) / CELL), math.floor((math.max(sg.a.X, sg.b.X) + reach) / CELL) do
					for cz = math.floor((math.min(sg.a.Z, sg.b.Z) - reach) / CELL), math.floor((math.max(sg.a.Z, sg.b.Z) + reach) / CELL) do
						local key = cx .. ":" .. cz
						grid[key] = grid[key] or {}
						table.insert(grid[key], sg)
					end
				end
			end
			own.field = { grid = grid, reach = reach }
		end
		field = own.field
	end
	return Config.during(function()
		field = before
	end, fn, ...)
end
table.insert(Config.aside, function(): () -> ()
	local before = field
	field = nil
	return function()
		field = before
	end
end)

-- Runs fn(...), which lays something on a plane that climbs by k a stud along r (unit, level) at p, no further than reach from there, as on a road leaning so.
function Banking.across(p: any, r: any, k: number, reach: number, fn: any, ...: any): ...any
	local d = Vector3.new(r.Z, 0, -r.X)
	local a = p - d * reach
	local before = field
	local list = { { a = a, b = p + d * reach, d = d, r = r, len = 2 * reach, k0 = k, k1 = k } }
	field = { grid = setmetatable({}, { __index = function(): any
		return list
	end }), reach = reach }
	return Config.during(function()
		field = before
	end, fn, ...)
end

-- Whether the road being built is banked anywhere.
function Banking.active(): boolean
	return field ~= nil
end

-- How the road being built leans at p (a point on it, or on what runs along it): its bank there and the way that rises (its
-- right, unit and level), and its height there; 0 where it doesn't, or p lies well clear of it (no height then). levelGap:
-- how far off its height p may be yet lie on it, not on another level of it (LEVEL_GAP without).
local function leanAt(p: any, levelGap: number?): (number, any, number?)
	if not field then
		return 0, nil, nil
	end
	local best, bestK, bestR, bestY, bestFar = math.huge, 0, nil, 0, 0
	local gap = levelGap or Tuning.LEVEL_GAP
	for _, sg in field.grid[math.floor(p.X / CELL) .. ":" .. math.floor(p.Z / CELL)] or {} do
		local fx, fz = sg.d.X, sg.d.Z
		local fl2 = fx * fx + fz * fz
		if fl2 > 1e-12 then
			local t = math.clamp(((p.X - sg.a.X) * fx + (p.Z - sg.a.Z) * fz) / fl2, 0, sg.len)
			local dx, dz = p.X - sg.a.X - fx * t, p.Z - sg.a.Z - fz * t
			local k = 0
			if sg.k0 then
				k = sg.k0 + (sg.k1 - sg.k0) * t / math.max(sg.len, 1e-9)
			end
			-- (another level of a road passing over itself, only where it's the nearest by far)
			local y = sg.a.Y + sg.d.Y * t + k * (dx * sg.r.X + dz * sg.r.Z)
			local far = math.sqrt(dx * dx + dz * dz)
			local dist = far + math.max(math.abs(p.Y - y) - gap, 0) * 10
			if dist < best then
				best, bestK, bestR, bestY, bestFar = dist, k, sg.r, y, far
			end
		end
	end
	if not bestR or bestFar > field.reach then
		return 0, nil, nil
	end
	return bestK, bestR, bestY
end

-- How the road being built rises at p toward plan direction r (unit), by its bank alone: studs up per stud along r.
function Banking.slopeAt(p: any, r: any): number
	if not field then
		return 0
	end
	local k, across = leanAt(p)
	return if k ~= 0 then k * (across.X * r.X + across.Z * r.Z) else 0
end
local slopeAt = Banking.slopeAt

-- What's built on the road's banked curves, where Banked Curves (what they're built from) is set apart from the rest: { [part] = true }, till the build
-- that laid it is done (see Materials.classes, which goes by it).
Banking.leaning = {} :: { [any]: boolean }
-- Marks model's parts that lie where the road being built leans (their middles there; the top of a wall under it, whose middle may lie
-- well down).
function Banking.mark(model: any)
	if not field or S.BankedAs == Config.BANKED_AS[1] then
		return
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			local at = p.Position
			if p.Name == "BankFill" then
				local cf, h = p.CFrame, p.Size / 2
				at += Vector3.new(0, math.abs(cf.XVector.Y) * h.X + math.abs(cf.YVector.Y) * h.Y + math.abs(cf.ZVector.Y) * h.Z, 0)
			end
			if math.abs((leanAt(at))) > 1e-4 then
				Banking.leaning[p] = true
			end
		end
	end
end

-- p at the height of the banked road being built there (its height a few studs out: carried on along a piece that leans on,
-- past its end); p itself where the road isn't banked anywhere, or p lies clear of it.
function Banking.onto(p: any): any
	local _, _, y = leanAt(p, 2 * Tuning.LEVEL_GAP)
	return if y then Vector3.new(p.X, y, p.Z) else p
end

-- Plan vector v (level) at p, leaning as the road being built does there: v itself where that's level.
function Banking.lean(p: any, v: any): any
	if not field then
		return v
	end
	local k, across = leanAt(p)
	return if k ~= 0 then Vector3.new(v.X, v.Y + k * (across.X * v.X + across.Z * v.Z), v.Z) else v
end

-- The way straight up from the road being built at p, across it (as if it ran level there): Vector3.yAxis where it
-- doesn't lean.
function Banking.up(p: any): any
	if not field then
		return Vector3.yAxis
	end
	local k, across = leanAt(p)
	return if k ~= 0 then Vector3.new(-k * across.X, 1, -k * across.Z).Unit else Vector3.yAxis
end

-- The right and up vectors of something laid along d (unit) at p (see frameFor), leaning as the road being built does
-- there; and how far along that right vector a stud across in plan is (1 where it's level).
function Banking.frame(d: any, p: any): (any, any, number)
	local r, u = frameFor(d)
	if field and math.abs(r.Y) < 1e-6 then
		local c = slopeAt(p, r)
		if c ~= 0 then
			local across = Vector3.new(r.X, c, r.Z)
			local n = across:Cross(d)
			if n.Magnitude > 1e-6 and n.Y > 1e-6 then
				n = n.Unit
				local out = d:Cross(n)
				return out, n, across:Dot(out)
			end
		end
	end
	return r, u, 1
end

return Banking
