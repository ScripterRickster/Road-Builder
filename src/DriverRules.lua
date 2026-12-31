--[[
	DriverRules: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Rules: SOURCE is what it says.
]]

return {
	NAME = "Rules",
	SOURCE = [==[
-- Who may go: where ways meet, what the light at a stop line shows, how far it is to the car in front, and which car goes first.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local set, rest = T.set, T.rest
	local ways, byStart, rings, along = T.ways, T.byStart, T.rings, T.along
	local HEADWAY, PATIENCE, FULL, LINE, EASE, LEVEL = T.HEADWAY, T.PATIENCE, T.FULL, T.LINE, T.EASE, T.LEVEL

	-------------------- Where ways meet --------------------

	-- Where two ways meet, each has its side of it, a meet: { way, twin (the other's side), clash (whether cars of two sizes would touch there:
	-- see key), first, last (where on the way it is, for a car of each size), row ("start" or "end" if both begin or end at one node: cars may
	-- go in one behind another there), takers (what has taken it: see car.holds), claim (who has waited too long for it), gate }.
	-- A gate is where cars wait for what's after it to be free: { at, past (where it is and where that's over, for a car of each size), meets
	-- (what a car takes there, all at once), node (the stop line there, if there's one), control, order (who goes first there, the lower), cross
	-- (whether others cross what's after it), joins (whether it leads into a lane others drive on), patience (how long cars wait there before
	-- others have to let them in) }.
	-- A way through an intersection has one, before all it meets; a lane has one before each.
	local CONTROL = { Free = 0, Yield = 10, Stop = 20 }
	local ORDER = if T.top:GetAttribute("DriveOn") == "Left" then { Right = 1, UTurn = 2 } else { Left = 1, UTurn = 2 }

	local function key(size, other)
		return size * 2 + other - 2
	end

	-- Gives each of two ways its meet, where cars on both would touch: near = { [cars' sizes] = { size, low, high (from where to where on a and b) } };
	-- whole: it goes on to where they end, if that's at one node.
	local function meetAt(a, b, near, row, whole)
		local twin = nil
		for side, way in if next(near) then { a, b } else {} do
			local other, gate = if side == 1 then b else a, if way.turn then way.gates[1] else nil
			if not gate then
				gate = { at = {}, past = {}, meets = {}, patience = PATIENCE / 3 }
				table.insert(way.gates, gate)
			end
			local meet = { way = way, twin = twin, row = row, clash = {}, first = {}, last = {}, takers = {}, gate = gate }
			for _, found in near do
				local size, from, to = found.size[side], way.far[found.low[side]] - 1.5, way.far[found.high[side]] + 1.5
				meet.clash[key(size, found.size[3 - side])] = true
				meet.first[size] = math.max(math.min(meet.first[size] or from, from), 0)
				meet.last[size] = if whole and way.last == other.last then way.length else math.min(math.max(meet.last[size] or to, to), way.length)
				gate.at[size] = math.min(gate.at[size] or meet.first[size], meet.first[size])
				gate.past[size] = if way.turn then way.length else meet.last[size]
			end
			table.insert(gate.meets, meet)
			gate.cross = gate.cross or not row
			if row == "end" and way.turn and not other.turn then
				gate.joins, gate.patience = true, PATIENCE / 3
			end
			if twin then
				twin.twin = meet
			end
			twin = meet
		end
	end

	-- Finds where two ways come so near one another that cars on both would touch, and gives each of them its meet.
	local function compare(a, b)
		local row = if a.first == b.first then "start" elseif a.last == b.last then "end" else nil
		if row == "end" and a.turn and b.turn and a.first.kind == "Stop" and b.first.kind == "Stop" then
			row = nil -- (through an intersection: one, then the other)
		end
		-- (how far to either side of its way a car reaches: half its width, and more in a bend, where its middle cuts the corner)
		local function reach(way, i, size)
			return T.sizes[size].width / 2 + T.sizes[size].length ^ 2 * (if way.turn then way.sharpest else way.bend[i]) / 16
		end
		local near = {} -- (by the cars' sizes; if they begin or end at one node, a list: once they've parted, they may yet cross)
		for i, p in a.at do
			local close = (p:Min(b.hi):Max(b.lo) - p).Magnitude < 24
				and (a.turn or b.turn or a.far[i] > a.length - 150 or (row == "start" and a.far[i] < 150))
			for j, q in if close then b.at else {} do
				local away = (p.X - q.X) ^ 2 + (p.Z - q.Z) ^ 2
				for k = 0, if away < 24 ^ 2 and math.abs(p.Y - q.Y) < LEVEL then #T.sizes * #T.sizes - 1 else -1 do
					local size, other = k // #T.sizes + 1, k % #T.sizes + 1
					if away < (reach(a, i, size) + reach(b, j, other) + 0.5) ^ 2 then
						local list = near[k] or {}
						local found = list[#list]
						if not found or (row and i > found.high[1] + 1) then
							found = { size = { size, other }, low = { i, j }, high = { i, j } }
							table.insert(list, found)
						end
						near[k], found.high[1] = list, i
						found.low[2], found.high[2] = math.min(found.low[2], j), math.max(found.high[2], j)
					end
				end
			end
		end
		local own, besides = {}, {}
		for k, list in near do
			own[k] = table.remove(list, if row == "end" then #list else 1)
			for _, found in list do
				local all = besides[k] or found
				besides[k] = all
				for side = 1, 2 do
					all.low[side], all.high[side] = math.min(all.low[side], found.low[side]), math.max(all.high[side], found.high[side])
				end
			end
		end
		meetAt(a, b, own, row, true)
		meetAt(a, b, besides, nil, false)
	end

	local foundFor = "" -- (how big the cars were the last time)
	local function findMeets()
		local big = ""
		for _, size in T.sizes do
			big ..= size.width .. " " .. size.length .. " "
		end
		if big == foundFor then
			return
		end
		foundFor = big
		for _, way in ways do
			way.gates = {}
			if way.first.kind == "Stop" then
				local past = if way.turn then way.length else way.first.across or 0
				local control, order = if way.turn then CONTROL[way.first.control] or 10 else 0, ORDER[way.turn] or 0
				table.insert(way.gates, {
					at = { 0, 0 }, past = { past, past }, meets = {}, node = way.first, control = control, order = order,
					patience = if control + order > 0 then PATIENCE else PATIENCE / 3,
				})
			end
		end
		local function leads(a, b, room) -- (one goes on into the other, at once or less than `room` studs on)
			for _, way in if a.last == b.first then {} else a.nexts do
				if way.length < room and leads(way, b, room - way.length - 1) then
					return true
				end
			end
			return a.last == b.first
		end
		local function follow(a, b) -- (so it does, or it ends before the intersection which that one leads through)
			return leads(a, b, 24) or (b.turn and a.last.kind == "Stop" and a.last.junction == b.junction)
		end
		for i, a in ways do
			rest()
			for j = i + 1, #ways do
				local b = ways[j]
				if b.lo.X > a.hi.X + 24 then
					break -- (they're sorted by that)
				elseif (a.turn or b.turn or a.first == b.first or a.last == b.last) and b.lo.Z < a.hi.Z + 24 and b.hi.Z > a.lo.Z - 24
					and not follow(a, b) and not follow(b, a) then
					compare(a, b)
				end
			end
		end
		for _, way in ways do
			table.sort(way.gates, function(a, b)
				return (a.at[1] or a.at[2]) < (b.at[1] or b.at[2])
			end)
		end
	end

	-- (guards: the level crossing after a stop line: it's more than one model, the tracks' and the road's; across: how far after the line it ends)
	for node in byStart do
		local away, nearest = {}, 80
		for _, model in if node.inst:GetAttribute("Crossing") then T.crossings else {} do
			away[model] = (model:GetPivot().Position - node.at).Magnitude
			nearest = math.min(nearest, away[model])
		end
		node.guards = {}
		for model, distance in away do
			if distance < 80 and distance < nearest + 10 then
				table.insert(node.guards, model)
				node.across = math.min(nearest * 2, 60)
			end
		end
	end
	-- What light a stop line has: true if it's red, or the level crossing after it closed; false if it's green; nil if there's none.
	local function lightAt(node)
		for _, model in node.guards do
			if model:GetAttribute("Active") then
				return true
			end
		end
		local stop = node.inst:GetAttribute("Stop")
		-- (left there by traffic lights that are gone, or whose script was turned off: one that's destroyed can't always tidy up)
		local all = if stop ~= nil then shared.RoadBuilderLights else nil
		local by = all and all.by and all.by[node.inst]
		if by and not (by.Enabled and by:IsDescendantOf(workspace)) then
			all.by[node.inst] = nil
			node.inst:SetAttribute("Stop", nil)
			node.inst:SetAttribute("BikesGo", nil)
			stop = nil
		end
		return if stop == nil then node.shows else stop -- (shows: what a light that isn't Road Builder's shows there)
	end
	-- Whether one may turn at a gate at a red light now, once it has stopped (see markTurns in Signals): not while bikes have a green that cars there don't have
	-- (attribute BikesGo of the stop node; asked each time, as it comes and goes).
	local function turnsOnRed(gate)
		return gate.turnsOnRed and gate.node.inst:GetAttribute("BikesGo") ~= true
	end

	-------------------- Who goes first --------------------

	-- How much room a car leaves to the one in front when it stands: Gap, or more or less by how its driver is, but never so little that it'd touch.
	local function roomFor(car)
		return if car.gap < 1 then math.max(set.Gap * car.gap, math.min(set.Gap, 3)) else set.Gap * car.gap
	end
	-- The gap a car wants to the one in front (the Intelligent Driver Model): more the faster it is, and the faster it comes up behind that one.
	-- (car: which one, for what it's like; none given: one like any other)
	local function wished(speed, ahead, car)
		local gap, push = if car then car.gap else 1, if car then car.push else 1
		return (if car then roomFor(car) else set.Gap)
			+ math.max(speed * HEADWAY * gap + speed * (speed - ahead) / (2 * math.sqrt(set.Acceleration * push * set.Braking)), 0)
	end

	-- The leg of the next one in front on the way that one of a car's legs goes; nil if there's none.
	local function nextOn(leg)
		local list = leg.way.cars
		return list[(table.find(list, leg) or #list + 1) - 1]
	end

	-- The car in front of a car, and how far that one's rear is from its front (nil and math.huge: none near).
	local function inFront(car)
		local leg, found, gap = car.head, nil, math.huge
		while leg and not found and leg.from < car.odo + car.speed * 4 + 60 do
			for _, way in byStart[leg.way.first] do
				local its = if way == leg.way then nextOn(leg) elseif leg ~= car.head then way.cars[#way.cars] else nil
				its = if its and T.sirens then T.past(car, its) else its -- (a siren gets by those who keep to the side for it)
				local rear = if its then leg.from + along(its) - its.car.length else math.huge
				-- (what's further back of one on a way ahead came there another way; one that takes another way counts till it's well off)
				rear = if leg == car.head then rear else math.max(rear, leg.from)
				if rear - car.odo < gap and (way == leg.way or rear < leg.from + set.Gap) then
					found, gap = its.car, rear - car.odo
				end
			end
			leg = leg.next
		end
		-- (and one in the lane it's just moving out of, till that's further on than where it's out of its way: see Lanes)
		local left = if car.leaves == car.tail then car.leaves else nil
		local its = if left then nextOn(left) else nil
		if left and its then
			local rear = left.from + along(its) - its.car.length
			if rear < left.to and rear - car.odo < gap then
				found, gap = its.car, rear - car.odo
			end
		end
		-- (and where ways part or run together, one on the other way that's further along)
		for _, hold in car.holds do
			for _, its in if hold.meet.row then hold.meet.twin.takers else {} do
				local before = along(its.leg, hold.meet.row) - along(hold.leg, hold.meet.row)
				if its.car ~= car and before > 0 and before - its.car.length < gap then
					found, gap = its.car, before - its.car.length
				end
			end
		end
		if T.others then -- (a vehicle that isn't this script's: see Others)
			return T.others(car, found, gap)
		end
		return found, gap
	end

	-- Who has waited too long for a place: { car, since, at }; nil if that's `car` itself, or not so any more.
	local function claimOn(place, car)
		local claim = place.claim
		return if claim and claim.car ~= car and T.now - claim.at < 0.5 then claim else nil
	end
	local function claim(place, car, since)
		local other = claimOn(place, car)
		place.claim = if other and other.since < since then other else { car = car, since = since, at = T.now }
	end
	-- Since when a car has waited too long; or, if that's longer ago, one that it's in the way of, or that stands behind it. now: nobody has. (One that waits to
	-- turn at a red light hasn't, nor has who stands behind it: everybody else goes first there, for as long as it's red.)
	local function waitedSince(car)
		if car.waits and turnsOnRed(car.waits) and lightAt(car.waits.node) == true then
			return T.now
		end
		local since = if car.waits and T.now - car.since > car.waits.patience then car.since else T.now
		for _, hold in car.holds do
			local other = claimOn(hold.meet.twin, car)
			since = if other then math.min(since, other.since) else since
		end
		return if car.pushed and T.now - car.pushedAt < 0.5 then math.min(since, car.pushed) else since
	end

	-- Who goes first at a stop line (the lower): by its sign, or a green light; then straight on and right before left, before turning back.
	-- (turnsOnRed: whether one may turn there at a red light, once it has stopped: after everybody else; car: one with a siren goes before all)
	local function rank(gate, car)
		if car and car.siren then
			return -1
		end
		local light = lightAt(gate.node)
		return (if light == false then 0 elseif light and turnsOnRed(gate) then CONTROL.Stop + 5 else gate.control) + gate.order
			- (if car and car.first then 0.5 else 0) -- (one with a siren behind it)
	end

	-- Whether a car may take a meet of a gate it comes to: nobody is there on the other way, and those with the right of way, or who have waited
	-- too long, are let through first. (since: see waitedSince)
	local function isFree(car, leg, meet, since)
		local gate, twin, rival, speed, ease = meet.gate, meet.twin, meet.twin.gate, car.speed, 2 * set.Braking * EASE
		-- (whether they can't touch: both are too narrow for that, or that one is so far in front that the car can go in behind it)
		local function apart(on)
			local it = on.car
			return not meet.clash[key(car.size, it.size)] or (meet.row and along(on, meet.row) - along(leg, meet.row) - it.length
				>= set.Gap / 2 + math.max(speed ^ 2 - it.speed ^ 2, 0) / ease)
		end
		for _, hold in twin.takers do
			if hold.car ~= car and not apart(hold.leg) then
				car.cause = car.cause or hold.car.cause
				return false
			end
		end
		local other, due = claimOn(twin, car), since < T.now
		if other and not car.siren and other.since < since and leg.from + gate.at[car.size] - car.odo >= speed * speed / (2 * set.Braking) then
			return false
		elseif not gate.node or meet.row == "start" or (not rival.node and rank(gate) == 0) then
			return true
		end
		-- (out: how long till it's out of there again)
		local far = leg.from + meet.last[car.size] + car.length - car.odo
		local gain = set.Acceleration * car.push
		local fast = math.min(meet.way.slowest * math.min(car.pace, 1), math.sqrt(speed * speed + 2 * gain * far))
		local out = far / fast + (fast - math.min(speed, fast)) ^ 2 / (2 * gain * fast)
		local mine, its, red = rank(gate, car), if rival.node then rank(rival) else nil, rival.node and lightAt(rival.node) == true
		for on in twin.way.comers do
			local it = on.car
			if it ~= car and not on.took[rival] and (not it.line or it.line == rival) and not apart(on) then
				local left = on.from + rival.at[it.size] - it.odo
				local first = left < it.speed * (out + 1) -- (it'd come while the car is in there)
				if not its and due then
					first = left < it.speed ^ 2 / ease -- (it lets the car in, if it can still stop)
				elseif not its and meet.row then
					first = along(leg, meet.row) - along(on, meet.row) - car.length < wished(it.speed, speed, it) + set.Gap -- (right behind it then)
				elseif its and it.siren and not car.siren then
					first = (first or it.waits == rival) and not it.full
				elseif its and (due or red or it.full or its > mine) then
					first = false
				elseif its == mine then
					first = it.waits == rival and (car.waits ~= gate or it.since < car.since) -- (first come, first served)
				elseif its and (it.waits == rival or its >= CONTROL.Stop) then
					first = it.waits == rival
				elseif its and it.speed < 0.5 and left < LINE + 3 and lightAt(rival.node) == false then
					first = true -- (its light has just turned green)
				end
				if first and left >= 0 then
					return false
				end
			end
		end
		return true
	end

	-- Whether a car may drive on past a gate: it takes all that's after it then. It never stops where others cross its way: it goes in there only
	-- if it finds room after that, and takes the gates that come so soon that it would have to wait in there for them, too.
	local function mayPass(car, leg, gate, lead, gap)
		local size = car.size
		local place, past = leg.from + gate.at[size] - car.odo, leg.from + gate.past[size]
		local clear = if lead then gap + lead.length + lead.open - lead.odo - 1 else math.huge -- (the next gate for the one in front: it goes first)
		if place > clear then
			return false
		elseif car.waits ~= gate and car.speed < 0.5 and place < LINE + 3 then
			car.waits, car.since = gate, math.max(T.now - car.stood, car.red or 0)
		end
		local waited = if car.waits == gate then T.now - car.since else 0
		if gate.node and waited < 0.5 and not car.siren and rank(gate) >= CONTROL.Stop then
			return false
		end
		local wanted, free, on, soon = {}, true, leg, past + car.length + LINE
		local crossed = gate.cross or leg.way.turn == "Enter" or (gate.node and gate.node.across) -- (it's to be kept clear)
		while on and on.from < soon do
			for _, other in on.way.gates do
				local at = on.from + (other.at[size] or math.huge)
				local too = crossed and not other.node and not on.took[other] and at > car.odo and at < soon
				free = free and not (too and at - car.odo > clear)
				for _, meet in if too or (on == leg and other == gate) then other.meets else {} do
					if meet.first[size] then
						table.insert(wanted, { car = car, leg = on, meet = meet, till = on.from + meet.last[size] + car.length })
					end
				end
			end
			on = on.next
		end
		-- (also: the way after the next stop line, if that comes so soon that it'd stand in here, in others' way, while it waits there: as a truck where two intersections are
		-- close. It goes in as it may go on there at once, by the light, who's in there and the room after that; or once it has waited for that for long)
		local also, goes = nil, true
		on = leg.next
		while crossed and on and on.from < soon and not also do
			if on.way.turn and on.way.first.kind == "Stop" then
				for _, hold in wanted do
					also = if hold.till > on.from - LINE + 0.1 then on else also
				end
				break
			end
			on = on.next
		end
		-- (room: even if none of those in front gets on any further than it may now)
		local since, room = waitedSince(car), past + car.length + roomFor(car)
		-- (at lights alone: at stop signs each goes in its turn, and what stands in there is soon gone)
		local line = if also then also.way.gates[1] else nil
		if line and line.node and lightAt(line.node) ~= nil then
			goes, room = lightAt(line.node) ~= true, math.max(room, also.from + line.past[size] + car.length + roomFor(car))
			for _, meet in line.meets do
				for _, hold in meet.twin.takers do
					goes = goes and (hold.car == car or not meet.clash[key(size, hold.car.size)])
				end
			end
		end
		if T.now - since < 0.5 and gate.node and lightAt(gate.node) == false then
			since = T.now -- (one that has just stopped behind it at a light is no reason to go first)
		end
		local due = since < T.now
		car.full, on = false, car.head
		while crossed and on and on.from < room do
			local its = nextOn(on)
			local it, front = if its then its.car else car, on.from + (if its then along(its) else 0)
			local off = its and front > on.to and not (on.next and its.next and on.next.way == its.next.way) -- (it turned off)
			local fills = it ~= car and not off and front + math.min(it.reach - it.odo, it.speed * 4) - it.length < room
			car.full, car.cause = car.full or fills, car.cause or (fills and it.cause) -- (one that waits at a red light, say, further on)
			on = on.next
		end
		car.full = car.full or not (goes or waited > PATIENCE)
		-- (claims: whether others are to let it in; into a lane only on and off, as they may have to go on before there's room for it, and into a
		-- roundabout only the one that has waited longest: once that's long, nobody else drives in before)
		local claims = due and (if gate.joins then (T.now - since - gate.patience) % 12 < 8 else not car.full)
		local others = T.othersWait ~= nil and T.othersWait(car, leg, gate, room) -- (or it waits for a vehicle of somebody else's: see Others)
		car.full = car.full or (others and car.cause ~= true) -- (if that stands there: nobody else waits for its turn meanwhile)
		local ring = if leg.way.turn == "Enter" then rings[leg.way.last.home] else nil
		if ring then
			local first, taken = claimOn(ring, car), 0
			for _, way in ring.ways do
				for _, on in way.cars do
					taken += if on == on.car.tail then on.car.length + set.Gap else 0
				end
			end
			free = free and (taken == 0 or taken + car.length + set.Gap < FULL * ring.length)
			if first and first.since < since then
				claims = false
				free = free and T.now - first.since < PATIENCE
			elseif due and not others then
				claim(ring, car, since)
			end
		end
		-- (it waits for bikes: others needn't let it in then; it gets its turn as its light changes, see Bikes)
		local bikes = gate.node ~= nil and T.bikesWait ~= nil and T.bikesWait(car, leg, gate)
		claims = claims and not others and not bikes
		local patience = if not gate.node then PATIENCE / 2 elseif car.cause then 9 * PATIENCE else 2.5 * PATIENCE
		-- (behind a vehicle that's left there nobody gets on: they don't drive in for that, however long they've waited)
		local held = car.cause ~= true and car.cause ~= nil and car.cause ~= false
		free = free and (not car.full or (waited > patience and not held and not gate.joins and not (turnsOnRed(gate) and lightAt(gate.node) == true)))
		for _, hold in wanted do
			if claims then
				claim(hold.meet, car, since)
			end
			free = isFree(car, hold.leg, hold.meet, since) and free
		end
		if free and not bikes and not others then
			for _, hold in wanted do
				table.insert(hold.meet.takers, hold)
				table.insert(car.holds, hold)
				hold.leg.took[hold.meet.gate] = true
			end
			leg.took[gate], car.waits, car.full = true, nil, false
		end
		return free and not bikes and not others
	end

	T.findMeets, T.lightAt, T.turnsOnRed = findMeets, lightAt, turnsOnRed
	T.wished, T.inFront, T.nextOn, T.waitedSince, T.mayPass, T.rank = wished, inFront, nextOn, waitedSince, mayPass, rank
	T.roomFor = roomFor
end
]==],
}
