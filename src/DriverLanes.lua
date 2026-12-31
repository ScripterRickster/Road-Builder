--[[
	DriverLanes: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Lanes: SOURCE is what it says.
]]

return {
	NAME = "Lanes",
	SOURCE = [==[
-- Cars moving over to the lane beside theirs: round one that's slower than they'd like to be, to the lane a turn needs, or just so.
-- A part of the script it's in, which starts it: T is what they all share.
--
-- HOW: a car that moves over is on the other lane at once, for everybody there (its head, and its way on, chosen anew), and beside the middle
-- of it by car.side, which goes to nothing as it drives. Till it's all out of its old lane that stays its tail (car.leaves), so those behind
-- it there see it, too. So from its rear to its front both lanes are its own all the while, and nobody can touch it. It only starts where
-- it can finish: no line, crossing, merge or bend near, room before it even if everybody there stops, and nobody behind who'd have to brake.
return function(T)
	local set, cars, rings, on = T.set, T.cars, T.rings, T.on
	local along, newLeg, join, leave, nextOn, wished, inFront = T.along, T.newLeg, T.join, T.leave, T.nextOn, T.wished, T.inFront
	local WHEELS, EASE, LINE = T.WHEELS, T.EASE, T.LINE
	local NEAREST, FURTHEST = 6, 40 -- (how far apart lanes side by side are)
	local BEFORE_LINE = 60 -- (it's all over so far before a stop line)
	local OUTER = if T.top:GetAttribute("DriveOn") == "Left" then "Left" else "Right" -- (which side of the road is the outer one)
	local SIGNAL, LEAST_SIGNAL = 1.5, 0.8 -- (how long it signals first; and if there's no more time for it)

	-------------------- Which lanes lie side by side --------------------

	-- (the lanes of each road that go one way and are for the same traffic, by that; way.lane: which of them it is, counted from the middle of the
	-- road. Not those only for turning: those are part of what the nodes say one can choose)
	local together = {}
	for _, way in T.ways do
		local home = way.last.home
		local number = home:GetAttribute("Lane")
		if not way.turn and way.first.home == home and number and not home:GetAttribute("TurnLane") and not rings[home] then
			local key = tostring(home:GetAttribute("RoadId")) .. " " .. tostring(home:GetAttribute("Direction")) .. " " .. tostring(home:GetAttribute("Kind"))
			local solid = home:GetAttribute("SolidLines") or (home.Parent and home.Parent:GetAttribute("SolidLines"))
			if not solid then
				together[key] = together[key] or {}
				table.insert(together[key], way)
				way.lane, way.row = number, together[key]
			end
		end
	end

	-- Which of a way's points is the last one before s studs along it.
	local function pointAt(way, s)
		local far = way.far
		local i = math.clamp(math.ceil(s / way.length * #far), 1, #far)
		while i > 1 and far[i] > s do
			i -= 1
		end
		while far[i + 1] and far[i + 1] <= s do
			i += 1
		end
		return i
	end

	-- What lies beside a lane: a list of { way (the lane there), hand ("Left" or "Right"), and for each point of this one: at (how far along that
	-- one it's beside), off (how far to the right of that one's middle it is), till (how far along this one they go on side by side; nil: they
	-- don't there) }. Worked out the first time it's asked for.
	local function besideOf(way)
		if way.sides then
			return way.sides
		end
		way.sides = {}
		for _, other in way.row or {} do
			local near = math.abs(other.lane - way.lane) == 1 and other.lo.X < way.hi.X + FURTHEST and other.hi.X > way.lo.X - FURTHEST
				and other.lo.Z < way.hi.Z + FURTHEST and other.hi.Z > way.lo.Z - FURTHEST
			local one = { way = other, at = {}, off = {}, till = {} }
			local j, most = 1, 0
			for i = 1, if near then #way.at else 0 do
				local p = way.at[i]
				local function away(k)
					return (other.at[k].X - p.X) ^ 2 + (other.at[k].Z - p.Z) ^ 2
				end
				if i % 20 == 1 and (i == 1 or away(j) > FURTHEST ^ 2) then
					for k = 1, #other.at do
						j = if away(k) < away(j) then k else j
					end
				end
				while other.at[j + 1] and away(j + 1) <= away(j) do
					j += 1
				end
				local h, q = other.heading[j], p - other.at[j]
				local ahead, up = Vector3.new(math.sin(h), 0, math.cos(h)), other.up[j]
				local s = other.far[j] + q.X * ahead.X + q.Z * ahead.Z
				local off = q.Z * ahead.X - q.X * ahead.Z
				local turned = math.abs((way.heading[i] - h + math.pi) % (2 * math.pi) - math.pi)
				-- (gentle bends only: round a sharp one the outer lane is much longer; and both on one surface)
				if math.abs(off) >= NEAREST and math.abs(off) <= FURTHEST and turned < 0.1 and s >= 0 and s <= other.length
					and math.abs(q:Dot(up)) < 0.4 and math.max(way.bend[i], other.bend[j]) * math.abs(off) < 0.08 then
					one.at[i], one.off[i], most = s, off, i
				end
			end
			for i = most, 1, -1 do
				if one.at[i] then
					local on = one.at[i + 1] and math.abs(one.off[i + 1] - one.off[i]) < 0.3 and math.abs(one.at[i + 1] - one.at[i]) < 6
					one.till[i] = if on then one.till[i + 1] else way.far[i]
				end
			end
			if most > 0 then
				one.hand = if one.off[most] > 0 then "Left" else "Right" -- (this one is to the right of that)
				table.insert(way.sides, one)
			end
		end
		return way.sides
	end
	-- (T.facingOf) What comes the other way right beside a lane, with no more than the center line between them as far as the nodes tell: for every 10 studs of it (by
	-- number: 0, 1, ...) { way, at (how far along that one it's beside), off (how far apart they are) }; nil where there's none. Worked out the first time it's asked for.
	local function facingOf(way)
		if way.faces then
			return way.faces
		end
		local faces, near, before = {}, {}, {}
		way.faces = faces
		for _, other in if way.turn or rings[way.last.home] then {} else T.ways do
			if other ~= way and not other.turn and not rings[other.last.home] and (other.last.home:GetAttribute("Lane") or 1) == 1 and other.lo.X < way.hi.X + 16
				and other.hi.X > way.lo.X - 16 and other.lo.Z < way.hi.Z + 16 and other.hi.Z > way.lo.Z - 16 then
				table.insert(near, other)
			end
		end
		for i = 0, if near[1] then way.length // 10 else -1 do
			local k = pointAt(way, i * 10)
			local h, up = way.heading[k], way.up[k]
			local ahead = Vector3.new(math.sin(h), 0, math.cos(h))
			local p = way.at[k] + ahead * (i * 10 - way.far[k])
			for _, other in near do
				-- (about where the last one was, a bit nearer to its beginning; or anywhere)
				local at, j, least, last = other.at, nil, 20 ^ 2, before[other]
				for step = if last then 1 else 8, 1, -7 do
					local from = if step == 8 then 1 else math.max((j or last or 1) - (if last then 14 else 8), 1)
					for n = from, if step == 8 then #at elseif j or last then math.min((j or last) + (if last then 2 else 8), #at) else 0, step do
						local away = (at[n].X - p.X) ^ 2 + (at[n].Z - p.Z) ^ 2
						if away < least then
							j, least = n, away
						end
					end
				end
				before[other] = j
				if j then
					local q, g = at[j] - p, other.heading[j]
					local off = (q.Z * ahead.X - q.X * ahead.Z) * (if OUTER == "Right" then -1 else 1)
					if off >= 8 and off <= 16 and math.abs(q.X * ahead.X + q.Z * ahead.Z) < 3 and math.abs(q:Dot(up)) < 1 and math.cos(g - h) < -0.97
						and not (faces[i] and faces[i].off <= off) then
						faces[i] = { way = other, at = other.far[j] - q.X * math.sin(g) - q.Z * math.cos(g), off = off }
					end
				end
			end
		end
		return faces
	end
	-- Says of every way which lanes beside it a car can go over into (way.beside: a list of ways), where there's enough of them for that: for who
	-- looks for the way to somewhere (see T.path).
	local told = false
	local function tellAll()
		for _, way in if told then {} else T.ways do
			T.rest()
			for _, one in if way.row then besideOf(way) else {} do
				local most = 0
				for i, till in one.till do
					most = math.max(most, till - way.far[i])
				end
				if most - (if one.way.last.kind == "Stop" then BEFORE_LINE else 0) > 90 then
					way.beside = way.beside or {}
					table.insert(way.beside, one.way)
				end
			end
		end
		told = true
	end

	-------------------- Whether there's room --------------------

	-- (how far a car's over, as a share, when it's t of the way there; and the other way round)
	local function shareAt(t)
		return 3 * t ^ 2 - 2 * t ^ 3
	end
	local function whenAt(share)
		local low, high = 0, 1
		for _ = 1, if share < 1 then 14 else 0 do
			local t = (low + high) / 2
			low, high = if shareAt(t) < share then t else low, if shareAt(t) < share then high else t
		end
		return high
	end

	-- Whether there's no gate on a way (it begins `from` studs ahead), nor on those after it, from `back` studs behind to `need` studs ahead.
	local function isClear(way, from, back, need, size)
		for _, gate in way.gates do
			local at = gate.at[size]
			if at and from + at < need and from + gate.past[size] > -back then
				return false
			end
		end
		for _, after in if from + way.length < need then way.nexts else {} do
			if not isClear(after, from + way.length, back, need, size) then
				return false
			end
		end
		return true
	end

	-- Where a car could move over into the lane `one` beside its own (see besideOf), from where it is now, whatever traffic there is: { at (how far
	-- along that one its front is), off (how far to the right of its middle), over (in how many studs), past (how far on it's out of the way of one
	-- in front in its own), out (how far it has to come to have left that) }; nil: it can't here.
	local function placeFor(car, one)
		local leg, to = car.head, one.way
		local way, s, long, speed, size = leg.way, along(leg), car.length, car.speed, car.size
		local till = if s - long > 1 then one.till[pointAt(way, s - long)] else nil
		if not till or till < s then
			return nil
		end
		local i = pointAt(way, s - long / 2)
		local off, at = one.off[i], one.at[i] + s - way.far[i]
		local wide, widest = math.abs(off), T.sizes[1].width
		for _, big in T.sizes do
			widest = math.max(widest, big.width)
		end
		local most = math.min(till - s, to.length - at - (if to.last.kind == "Stop" then BEFORE_LINE else 2)) - (1 - 2 * WHEELS) * long
		local over, least = math.min(most, math.max(2.2 * speed, 5 * wide)), math.max(30, 4 * wide, 1.3 * speed)
		local share = whenAt(((car.kind.width + widest) / 2 + 0.8) / wide)
		-- (one that stands close behind a vehicle left there pulls out as steeply as it has to, and slowly: see Others)
		local tight = T.others and speed < 8 and T.now - (car.blocked or -9) < 1
		if tight then
			least = T.pullOut(car, one, wide, over) or math.huge
			over = math.min(over, least)
		end
		if over < least then
			return nil
		end
		local clear = share * over
		local out = clear + (1 - WHEELS) * long
		local need = math.max(over + long, speed * speed / (2 * set.Braking * EASE) + 0.4 * speed + 12)
		if at - long < 1 or s + out + 3 > way.length or not isClear(way, -s, long + 3, out + 3, size) or not isClear(to, -at, long + 3, need, size)
			or (#to.nexts == 0 and #way.nexts > 0) then
			return nil
		end
		return { at = at, off = off, over = over, past = if tight then math.min(clear - WHEELS * long, car.tight - 2.1) else clear - WHEELS * long, out = out,
			slow = if tight then math.max(over / 2.2, 6) else nil }
	end

	-- How much a car would like to speed up (less than nothing: it brakes), at `speed`, one that goes `ahead` being `gap` studs in front of it.
	local function urge(car, speed, ahead, gap)
		local free = 1 - math.min(speed / math.max(car.want or speed, 1), 1.5) ^ 4
		return set.Acceleration * (free - (if gap < math.huge then (wished(speed, ahead, car) / math.max(gap, 0.1)) ^ 2 else 0))
	end

	-- The next one in front of a car, once it's in the lane beside its own, and how far off that is; false: there's somebody right there.
	local function leadIn(car, one, place)
		local lead, gap, to = nil, math.huge, one.way
		for i = #to.cars, 1, -1 do
			local it = to.cars[i]
			local rear = along(it) - it.car.length - place.at
			if rear > 0 then
				lead, gap = it.car, rear
				break
			elseif rear + it.car.length > -car.length then
				return false, 0
			end
		end
		for _, after in if to.last.kind == "Stop" or lead then {} else to.nexts do
			local it = after.cars[#after.cars]
			local rear = if it then to.length - place.at + along(it) - it.car.length else math.huge
			if rear < gap then
				lead, gap = it.car, math.max(rear, 0)
			end
		end
		if T.othersLead then -- (vehicles that aren't this script's: see Others)
			return T.othersLead(to, place.at, car, lead, gap)
		end
		return lead, gap
	end

	-- Whether the traffic lets it: gentle: how hard one behind it may have to brake for it, in studs a second every second.
	local function isFree(car, one, place, gentle)
		local speed, ease, to = car.speed, 2 * set.Braking * EASE, one.way
		if (T.othersBeside and T.othersBeside(car, one, place)) or (T.sirens and T.isTaken(to, place.at, car.length)) then
			return false
		end
		-- in front of it in its own lane: far enough off for it to be out of that before it gets there, even if that one brakes
		local its = nextOn(car.head)
		if its then
			local ahead = its.car.speed
			local gap = along(its) - its.car.length - along(car.head)
			if gap + math.min(ahead * place.past / math.max(speed, 5), ahead * ahead / ease) < place.past + 2 then
				return false
			end
		end
		-- in front of it in the other: it gets all the way over, even if that one comes no further than it may now
		local lead, gap = leadIn(car, one, place)
		if lead == false then
			return false
		end
		local room = to.length - place.at - LINE
		if lead then
			room = math.min(room, gap + math.max(lead.reach - lead.odo, 0) - set.Gap)
			if gap < set.Gap or urge(car, speed, lead.speed, gap) < -gentle or lead.leaves then
				return false
			end
			-- (behind a vehicle left there, or those who wait behind it, nobody gets on: only who's to get round another one goes there, and only if it gets all the way over)
			if gap < 250 and ((lead.other and lead.other.gone) or T.now - (lead.blocked or -9) < 1) then
				if T.now - (car.blocked or -9) > 1 or gap - set.Gap < place.over + (1 - 2 * WHEELS) * car.length + 2 then
					return false
				end
			end
		end
		if room < place.out + 2 then
			return false
		end
		-- behind it: whoever is coming that way, from wherever
		local behind, rear = {}, place.at - car.length
		for leg in to.comers do
			local it, s = leg.car, along(leg)
			if it ~= car and s < place.at then
				if rear - s < 2 or (it.leaves and (not T.others or rear - s < 40 or it.speed > 3)) or urge(it, it.speed, speed, rear - s) < -gentle
					or rear - s < set.Gap / 2 + math.max(it.speed ^ 2 - speed ^ 2, 0) / ease then
					return false
				end
				table.insert(behind, leg)
			end
		end
		-- (and those that drive through an intersection now did so as there was room for them after it: it may not take that)
		table.sort(behind, function(a, b)
			return along(a) > along(b)
		end)
		local free = rear + room - set.Gap
		for _, leg in behind do
			for _, hold in leg.car.holds do
				if hold.till - leg.from > free then
					return false
				end
			end
			free -= leg.car.length + set.Gap
		end
		return true
	end

	-------------------- Moving over --------------------

	local going = {} -- (those on their way over)

	-- Has a car move over into the lane `one` beside its own, at `place` (see placeFor).
	local function moveOver(car, one, place)
		local old = car.head
		local after = old.next
		while after do
			leave(after)
			after = after.next
		end
		local leg = newLeg(car, one.way, car.odo - place.at)
		old.next, old.to = leg, car.odo + place.past
		car.head, car.fore, car.back, car.goal, car.leaves = leg, leg, leg, leg, old
		car.side = { from = place.off + (if car.side then T.sideAt(car, car.odo) else 0), to = 0, at = car.odo - WHEELS * car.length, over = place.over, slow = place.slow }
		car.waits, car.full = nil, false
		join(leg)
		table.insert(going, car)
	end

	local function forget(car)
		if car.plan then
			car.signal = if car.signal == car.plan.one.hand then nil else car.signal -- (others signal, too: at a bus stop, say)
			car.plan = nil
		end
	end

	-- (those that are over)
	local function settle()
		for i = #going, 1, -1 do
			local car = going[i]
			if car.gone or not car.leaves or car.odo - (1 - WHEELS) * car.length >= car.side.at + car.side.over then
				table.remove(going, i)
				if not car.gone then
					car.side, car.leaves, car.moved = nil, nil, T.now
					forget(car)
				end
			end
		end
	end

	-------------------- Why it would --------------------

	-- The way a car is bound for: where it's been sent, or its route's next stop (see Routes); or car.bound; nil: it goes anywhere.
	local function boundFor(car)
		local stop = car.sent or (car.route and car.route.stops and car.route.stops[car.aim])
		return if T.path then (stop and stop.way) or car.bound else nil
	end
	-- (how long it is from a way to where a car is bound for, in seconds; much longer if it'd have to change lanes first; math.huge: it can't get there)
	local function timeFrom(car, way)
		local bound = boundFor(car)
		if car.timesFor ~= bound then
			car.timesFor, car.times = bound, {}
		end
		if not car.times[way] then
			local path, time = T.path(way, bound, car.kind), 0
			for i, part in path or {} do
				local over = path[i + 1] and part.beside and table.find(part.beside, path[i + 1])
				time += if over then (if i == 1 then 100 else 2) elseif T.secondsOn then T.secondsOn(part) else part.length / math.max(part.slowest, 5)
			end
			car.times[way] = if path then time else math.huge
		end
		return car.times[way]
	end

	-- (and from the lane `one` beside its own, or whichever is best of those further over that way, 2 seconds more for each)
	local function timeOver(car, one)
		local best, more = math.huge, 0
		while one and more < 12 do
			best = math.min(best, timeFrom(car, one.way) + more)
			local further = nil
			for _, other in besideOf(one.way) do
				further = if other.hand == one.hand then other else further
			end
			one, more = further, more + 2
		end
		return best
	end

	-- Which lane a car would like to be in, and why: "Turn" (it has to be, or wants to turn where only that one does), "Pass" (it's held up in its
	-- own), "Whim". nil: it's fine where it is.
	local function wish(car)
		local way, best, most, why = car.head.way, nil, if car.siren then 1.5 elseif set.LaneChanges == "Often" then 2.5 else 4, nil
		-- (round a vehicle that's left there everybody goes who can, whatever they'd choose else: see Others)
		local held = T.others ~= nil and T.now - (car.blocked or -9) < 1
		local off = if T.others then T.wayOff(car) else nil
		if off then
			return off, "Turn"
		elseif set.LaneChanges == "Never" and not held and not car.siren then
			return nil
		end
		local knows = boundFor(car) ~= nil
		local lead, gap = inFront(car)
		local want = car.want or car.speed
		local mine = urge(car, car.speed, if lead then lead.speed else 0, gap)
		for _, one in besideOf(way) do
			-- (how much sooner it'd get where it's bound for from there: over that way, and from that very lane; 0 where neither leads there)
			local own = if knows then timeFrom(car, way) else 0
			local better, near = if knows then own - timeOver(car, one) else 0, if knows then own - timeFrom(car, one.way) else 0
			better, near = if better == better then better else 0, if near == near then near else 0
			if better > 3 then
				return one, "Turn"
			elseif not knows and car.turns == one.way then
				return one, "Turn"
			elseif (near > -3 or held) and lead and lead.speed < 0.9 * want then
				local place = placeFor(car, one)
				local its, off = false, 0
				if place then
					its, off = leadIn(car, one, place)
				end
				local gain = if its ~= false then urge(car, car.speed, if its then its.speed else 0, off) - mine else 0
				if gain > most then
					best, most, why = one, gain, "Pass"
				end
			end
		end
		if not best and not knows and car.whim and T.now > car.whim and set.LaneChanges ~= "Never" then
			local list = besideOf(way)
			best, why = list[math.random(math.max(#list, 1))], "Whim"
		end
		return best, why
	end

	-- (where one with a siren behind it can go to be out of its way: to the outer side, if it can choose; not where that one is going itself)
	local function wayOut(car, siren)
		local best = nil
		for _, one in besideOf(car.head.way) do
			local place = placeFor(car, one)
			local free = place and leadIn(car, one, place) ~= false and not (siren.plan and siren.plan.one.way == one.way)
				and not (siren.leaves and siren.head.way == one.way)
			if free and (not best or one.hand == OUTER) then
				best = one
			end
		end
		return best, "Siren"
	end

	-- (as it comes into a lane: some would like to turn at its end where only the lane beside it does; few of them across the oncoming traffic, as
	-- those who wait to do that hold up everybody behind them)
	local TURNS, ACROSS = { ["Now And Then"] = 0.15, Often = 0.3 }, 0.1
	local function wonder(car, way)
		car.wondered, car.turns, car.takes = way, nil, nil
		if set.LaneChanges == "Often" and (not car.whim or T.now > car.whim) then
			car.whim = T.now + 10 + 20 * math.random()
		end
		if way.last.kind ~= "Stop" or boundFor(car) or math.random() > (TURNS[set.LaneChanges] or 0) then
			return
		end
		local mine = {}
		for _, after in way.nexts do
			mine[after.turn or ""] = true
		end
		for _, one in besideOf(way) do
			for _, after in one.way.nexts do
				if after.turn and after.turn ~= "UTurn" and not mine[after.turn] and (after.turn == OUTER or math.random() < ACROSS) then
					car.turns, car.takes = one.way, after
				end
			end
		end
	end

	-- A car looks round: a few times a second.
	local function look(car)
		local way, siren = car.head.way, if T.sirens then T.yields(car) else nil
		local parts = siren and siren.parts -- (it lets one by between its lane and the one beside: it stays in its own)
		siren = if siren and siren.lane then siren.to else nil
		if car.leaves then
			return -- (it's on its way over, and signals till it's there: see settle)
		elseif car.aside or parts or not car.model or not way.row then
			return forget(car)
		elseif set.LaneChanges == "Never" and not siren and not car.siren and not T.others then
			return forget(car)
		end
		if car.wondered ~= way then
			forget(car)
			wonder(car, way)
		end
		local bound = boundFor(car)
		if bound and car.takes then
			car.turns, car.takes = nil, nil -- (it was sent somewhere since)
		end
		if car.plan and car.plan.bound ~= bound then
			forget(car)
		end
		local plan = car.plan
		if not plan then
			local rests = T.now - (car.moved or -9)
			-- (one that stands behind a vehicle left there for good may start from where it stands: see Others)
			if T.now < (car.looks or 0) or (car.speed < 4 and not (T.others and T.now - (car.blocked or -9) < 1)) or rests < 1 then
				return
			end
			local one, why = nil, nil
			if siren then
				one, why = wayOut(car, siren)
			else
				one, why = wish(car)
			end
			if rests < 5 and why ~= "Turn" and not siren and not car.siren then
				return
			end
			if one and (along(car.head) < car.length + 2 or placeFor(car, one)) then
				car.plan = { one = one, why = why, since = T.now, bound = bound }
				car.signal = one.hand
			else
				car.looks = T.now + 0.5
			end
			return
		end
		-- (it signals; then it goes as soon as there's room)
		local waited = T.now - plan.since
		if waited < LEAST_SIGNAL or car.holds[1] or car.head ~= car.tail then
			return
		end
		local place, urgent = placeFor(car, plan.one), car.siren or plan.why == "Siren"
		local soon = place and place.over < 1.5 * math.max(1.3 * car.speed, 30) -- (there won't be room for it much longer)
		if place and (waited >= SIGNAL or soon or urgent) and isFree(car, plan.one, place, if urgent or plan.why == "Turn" then 9 else 6) then
			moveOver(car, plan.one, place)
			car.whim = nil
		elseif not place or waited > 6 then
			forget(car)
			car.looks = T.now + 2
		end
	end

	local turn = 0
	table.insert(on.tick, function(dt)
		if going[1] then
			settle()
		end
		if set.LaneChanges == "Never" and not T.sirens and not T.others then
			return
		end
		for _ = 1, math.min(math.ceil(#cars * dt * 3), #cars) do
			turn = turn % #cars + 1
			look(cars[turn])
		end
	end)

	-- (what's only there while Lane Changes is on)
	local hooks, listening = {}, false
	-- (one that has to be in the other lane, but finds no room, falls back a little: then there's some behind the one beside it)
	function hooks.want(car, want)
		local plan = car.plan
		if car.leaves and car.side and car.side.slow then
			return math.min(want, car.side.slow)
		end
		return if plan and plan.why == "Turn" and car.timesFor and not car.leaves and T.now - plan.since > 1.5 then 0.75 * want else want
	end
	-- (one that has been sent somewhere, or has a route, goes the way that leads there: see Routes)
	function hooks.next(car, ways)
		return if car.takes and not car.sent and not car.route and table.find(ways, car.takes) then car.takes else nil
	end
	local function listen()
		if listening ~= (set.LaneChanges ~= "Never") then
			listening = not listening
			tellAll()
			for name, fn in hooks do
				if listening then
					table.insert(on[name], fn)
				else
					T.drop(on[name], fn)
				end
			end
		end
	end
	listen()
	table.insert(on.changed, function(name)
		if name == "LaneChanges" then
			listen()
			for _, car in cars do
				if not car.leaves then
					forget(car)
				end
				car.turns, car.takes = nil, nil
			end
		end
	end)

	T.besideOf, T.placeFor, T.isFree, T.moveOver, T.pointAt = besideOf, placeFor, isFree, moveOver, pointAt
	T.facingOf = facingOf
end
]==],
}
