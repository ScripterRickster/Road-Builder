--[[
	DriverMotion: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Drive: SOURCE is what it says.
]]

return {
	NAME = "Drive",
	SOURCE = [==[
-- How a car drives on: how fast, how soon it has to stop, and from one way to the next.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local set, walkers, on = T.set, T.walkers, T.on
	local spotAt, mount, choose, move, join, leave, giveBack = T.spotAt, T.mount, T.choose, T.move, T.join, T.leave, T.giveBack
	local lightAt, wished, inFront, waitedSince, mayPass = T.lightAt, T.wished, T.inFront, T.waitedSince, T.mayPass
	local speedsOn, roomFor, turnsOnRed = T.speedsOn, T.roomFor, T.turnsOnRed
	local SIGHT, WHEELS, EASE, LINE, STUCK = T.SIGHT, T.WHEELS, T.EASE, T.LINE, T.STUCK

	-------------------- Driving --------------------

	T.onFoot = T.onFoot or {} -- (which of the walkers are people the script has walk there, by their numbers: see People)
	local lying = T.lying -- (and which are players who lie there: they take up more of the road)

	-- How far ahead of a car the nearest player in its way is; `far` if none is nearer than that. And which of the walkers that is.
	local function walkerAhead(car, far)
		local who = nil
		for i, at in walkers do
			local leg, s = car.head, 2
			while leg and s < far and (at - car.at).Magnitude < far + car.length do
				if car.odo + s > leg.to then
					leg = leg.next
				else
					local away = at - spotAt(leg.way, car.odo + s - leg.from)
					if car.side then -- (it drives beside the middle of its way: see T.sideAt)
						local way = leg.way
						local h = way.heading[math.clamp(math.ceil((car.odo + s - leg.from) / way.length * #way.far), 1, #way.far)]
						away += Vector3.new(math.cos(h), 0, -math.sin(h)) * T.sideAt(car, car.odo + s)
					end
					if math.abs(away.Y) < 9 and away.X ^ 2 + away.Z ^ 2 < (car.kind.width / 2 + (if lying[i] then 3 else 1.5)) ^ 2 then
						far, who = s, i
					end
					s += 2
				end
			end
		end
		return far, who
	end

	-- Drives a car on for dt seconds. Returns why it's to be taken away, if it is: at the end of its lane, or if it's stuck or its model is gone.
	local function drive(car, dt)
		if not car.model then
			mount(car)
		end
		local odo, speed, size, want = car.odo, car.speed, car.size, car.limit
		local push, brake, ease, room = set.Acceleration * car.push, set.Braking, set.Braking * EASE * car.push, roomFor(car)
		local sight = math.max(SIGHT, speed * speed / (2 * ease) + speed + 60) -- (as far as it takes a fast one to stop, and more)
		while car.goal.to < odo + sight and #car.goal.way.nexts > 0 and not car.goal.ends do
			choose(car)
		end

		-- what's ahead: who's in front, what it has to be slower for, and how far it may go: up to a red light or a gate it may not pass yet
		local far, stop, leg = speed * speed / (2 * ease) + speed * 0.4 + 6, math.huge, car.fore
		local lead, gap = inFront(car)
		car.cause, car.line, car.open = lead ~= nil and gap < room + 6 and lead.cause, nil, math.huge
		while leg and stop == math.huge do
			local way, to = leg.way, leg.from - odo + WHEELS * car.length
			want = if to > 0 then math.min(want, math.sqrt((speedsOn(way, car.rush)[1] * car.scale) ^ 2 + 2 * ease * to)) else want
			for _, gate in way.gates do
				local place = leg.from + (gate.at[size] or math.huge) - odo
				if place < stop and odo - car.length < leg.from + gate.past[size] then
					local held = gate.node and place > 0 and 2 * brake * place > speed * speed and lightAt(gate.node) == true and not turnsOnRed(gate)
						and not (car.siren and not gate.node.across) -- (but not before a level crossing)
						and not (T.bikesLast and T.bikesLast(car, gate, leg)) -- (it has waited for bikes till now: see Bikes)
					local asks = place < far and not held and not leg.took[gate] and T.now >= car.asks
					if held or not (leg.took[gate] or (asks and mayPass(car, leg, gate, lead, gap))) then
						stop, car.open, car.line = place - LINE, odo + place, if gate.node then gate else nil
						car.cause = car.cause or (held and place < far)
						if held then -- (a red light is no waiting for others, nor for room after the crossing)
							car.red, car.since, car.full = T.now, if car.waits == gate then car.since + dt else car.since, false
						end
						car.asks = if asks then T.now + 0.1 else car.asks -- (it asks again ten times a second)
					end
				end
			end
			leg = leg.next
		end
		for _, fn in on.want do
			want = math.max(fn(car, want), 0.1)
		end
		car.want = want
		if set.StopForPlayers and #walkers > 0 then
			local reach = speed * speed / (2 * brake) + 14
			local walker, who = walkerAhead(car, reach)
			if walker < reach then
				-- (nearer to people, who look out themselves, than to players, before it brakes harder than Braking for them)
				local short = if T.onFoot[who] then math.max(walker - 5, math.min(speed * speed / (2 * brake), walker - 2)) else walker - 5
				stop, car.cause = math.min(stop, short), true
			end
		end
		for _, fn in on.stop do
			stop = math.min(stop, fn(car, lead, gap, stop) or math.huge)
		end
		-- (something in its way holds it back, so that it's far behind where it should be: it waits there for itself)
		if car.pull and (car.box.Position - car.pull.Position).Magnitude > 5 + speed / 4 then
			stop = 0
		end
		stop = math.max(stop, 0)
		car.reach = odo + math.max(math.min(stop, if lead then gap + lead.reach - lead.odo - room else math.huge), 0)

		-- its speed: it goes by the gap to the car in front, and it's down to nothing where it has to stop
		local gain = math.max(push * (1 - (speed / want) ^ 4), -ease)
		if lead then
			-- (but gently, if one that's as fast has just driven in close before it)
			gain = math.max(gain - push * (wished(speed, lead.speed, car) / math.max(gap, 0.1)) ^ 2,
				-math.max(ease, math.max(speed - lead.speed, 0) ^ 2 / math.max(gap - room, gap / 2, 0.5)))
		end
		local new = math.min(math.max(speed + math.clamp(gain, -3 * brake, push) * dt, 0), math.max(want, speed - brake * dt))
		if stop < math.huge then
			new = math.min(new, if speed * speed <= 2 * ease * stop then math.sqrt(2 * ease * math.max(stop - speed * dt, 0))
				else math.max(speed - math.min(speed * speed / (2 * math.max(stop, 0.01)), 3 * brake) * dt, 0))
		end
		local step = math.min((speed + new) / 2 * dt, math.max(gap - 1, 0))
		odo += step
		car.odo, car.speed = odo, math.min(new, 2 * step / dt)
		if lead and speed < 2 and gap < room + 6 then
			local since = waitedSince(car)
			lead.pushed, lead.pushedAt = if lead.pushedAt == T.now then math.min(lead.pushed, since) else since, T.now
		end
		if car.cause and car.cause ~= true then
			car.held, car.heldBy = T.now, car.cause -- (a vehicle that isn't this script's stands in its way, or in that of those before it: see Others)
		end
		car.stood = if car.speed > 0.5 then 0 else car.stood + dt
		car.still = if car.speed > 0.5 or car.cause then 0 else car.still + dt

		-- on from one way to the next; what it's out of is free for others again
		while odo > car.head.to do
			if not car.head.next then
				return "End"
			end
			car.head = car.head.next
			join(car.head)
		end
		while odo - car.length > car.tail.to do
			leave(car.tail)
			car.tail = car.tail.next
		end
		for i = #car.holds, 1, -1 do
			local hold = car.holds[i]
			local waits = car.stood > 3 and odo < hold.leg.from + hold.meet.gate.at[size] -- (it can't go in: others may, and it asks again)
			if odo > hold.till or waits then
				giveBack(hold)
				hold.leg.took[hold.meet.gate] = not waits or nil
			end
		end
		if step > 0 then
			move(car)
		end
		return if not car.box.Parent or not car.model.Parent then "Broken" elseif car.still > STUCK then "Stuck" else nil
	end

	T.drive = drive
end
]==],
}
