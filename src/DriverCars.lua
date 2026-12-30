--[[
	DriverCars: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Cars: SOURCE is what it says.
]]

return {
	NAME = "Cars",
	SOURCE = [==[
-- The cars there are, and the ways each of them has chosen.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local spotAt, WHEELS, on = T.spotAt, T.WHEELS, T.on

	-------------------- The cars --------------------

	-- A car: { kind, length, size (1, or 2 if it's long), model, box, at (where it is), odo (how far its front has come), speed, limit (how fast
	-- it may be where its wheels are), open, line (where its odo will be at the first gate it hasn't taken yet; that gate, if it's a stop line),
	-- reach (how far it'll get if nothing changes), holds (what it has taken: { car, leg, meet, till (how far it has to come to be out of it) }),
	-- cause (whether it has a reason to stand), stood, still (how long it has stood; and without a reason), waits, since (the gate it stands
	-- before, and since when), full (it finds no room after that), pushed (since when one behind it has waited too long) }.
	-- What it's like, by its model (see nature in Vehicles; 1: as set for all): pace (times as fast), push (times as briskly, and as hard on the
	-- brakes for what it sees coming), gap (times the room it leaves), rush (its model's own speeds, see plan in Roads), scale (times those).
	-- Its route is a chain of legs, one for each way it takes: { car, way, from, to (how far it has come where the way begins, and ends), next,
	-- took (the gates on it that it may pass), round (how far round a roundabout it is by its end), ends (every way on from there is closed to it:
	-- it's taken away there) }. tail, head: those its rear and front are
	-- on; back, fore: its wheels; goal: the last one.
	local cars, rings = {}, T.rings
	for _, d in workspace:GetChildren() do
		if d:GetAttribute("RoadBuilderCars") then
			d:Destroy() -- (cars of another copy of this script, or of this one before it was turned off and on: only one drives)
		end
	end
	local holder = Instance.new("Folder")
	holder:SetAttribute("RoadBuilderCars", true)
	holder.Name, holder.Parent = "Traffic", workspace

	local function drop(list, item)
		local i = table.find(list, item)
		if i then
			table.remove(list, i)
		end
	end
	-- How far a car has come on one of its legs: from where that begins, or (row "end") from where it ends.
	local function along(leg, row)
		return leg.car.odo - (if row == "end" then leg.to else leg.from)
	end
	local function newLeg(car, way, from)
		local leg = { car = car, way = way, from = from, to = from + way.length, took = {}, round = 0 }
		if rings[way.last.home] and not way.turn then
			leg.round = way.length + (if car.goal then car.goal.round else 0)
		end
		way.comers[leg] = true
		return leg
	end
	local function join(leg)
		table.insert(leg.way.cars, leg)
		table.sort(leg.way.cars, function(a, b)
			return along(a) > along(b)
		end)
	end
	local function leave(leg)
		leg.way.comers[leg] = nil
		drop(leg.way.cars, leg)
	end
	local function giveBack(hold)
		drop(hold.meet.takers, hold)
		drop(hold.car.holds, hold)
	end
	local function remove(car, why)
		car.gone = why or "Taken"
		T.tell("gone", car, car.gone)
		while car.holds[1] do
			giveBack(car.holds[1])
		end
		while car.tail do
			leave(car.tail)
			car.tail = car.tail.next
		end
		drop(cars, car)
		if car.model then
			car.model:Destroy()
		end
	end

	-- Chooses which way a car goes on: any, but few turn back, long ones keep out of sharp turns, only buses go into bus lanes, and nobody goes
	-- round a roundabout twice. (None, if all of them are closed to it: see share in Spawner.)
	local function choose(car)
		local total, pick, ring = 0, nil, rings[car.goal.way.last.home]
		local leaves = ring and car.goal.round > 0.7 * ring.length
		for _, fn in on.next do
			pick = pick or fn(car, car.goal.way.nexts)
		end
		local told = pick ~= nil
		for _, way in if pick then {} else car.goal.way.nexts do
			local share = (if way.turn == "UTurn" then 0.2 else 1) * (if way.bus and not car.kind.bus then 1e-6 else 1)
				* (if car.size == 2 then math.min((1.6 / (way.sharpest * car.length)) ^ 6, 1) else 1)
				* (if leaves and way.turn ~= "Exit" then 1e-6 else 1)
			for _, fn in on.share do
				share *= fn(car, way)
			end
			total += share
			pick = if math.random() * total <= share then way else pick
		end
		if total == 0 and not told then
			car.goal.ends = true
			return
		end
		car.goal.next = newLeg(car, pick, car.goal.to)
		car.goal = car.goal.next
	end

	-- How far to its right of the middle of its way a car is (side: { from, to, at (its odo where it starts to move over), over (in how many
	-- studs it does), before (what it was before that: its rear wheels are still where that had them) }; nil: it's in the middle) when it has
	-- come as far as odo.
	local function sideAt(car, odo)
		local side = car.side
		while side.before and odo < side.at do
			side = side.before
		end
		local t = math.clamp((odo - side.at) / math.max(side.over, 0.1), 0, 1)
		return side.from + (side.to - side.from) * (3 * t ^ 2 - 2 * t ^ 3)
	end

	-- Puts a car where it is now: its box over the spots its wheels are at, as steep and as tilted as the road is there.
	local function move(car)
		local fore, back = car.odo - WHEELS * car.length, car.odo - (1 - WHEELS) * car.length
		while fore > car.fore.to do
			car.fore = car.fore.next
		end
		while back > car.back.to do
			car.back = car.back.next
		end
		local a, upA, fastA = spotAt(car.fore.way, fore - car.fore.from, car.rush)
		local b, upB, fastB = spotAt(car.back.way, back - car.back.from, car.rush)
		if car.side then
			local out = (a - b).Unit:Cross(upA + upB).Unit
			a, b = a + out * sideAt(car, fore), b + out * sideAt(car, back)
		end
		local frame = CFrame.lookAt(b, a, upA + upB) * CFrame.new(0, car.kind.lift, -(a - b).Magnitude / 2)
		car.at, car.limit = frame.Position, math.min(fastA, fastB) * car.scale
		if car.pull then
			car.pull.Position, car.turn.CFrame = frame.Position, frame
		elseif car.model.Parent then
			car.box.CFrame = frame -- (what's joined to it goes along)
		else
			car.model:PivotTo(frame)
		end
	end

	T.cars, T.holder = cars, holder
	T.along, T.newLeg, T.join, T.leave, T.giveBack, T.remove = along, newLeg, join, leave, giveBack, remove
	T.choose, T.move, T.sideAt, T.drop = choose, move, sideAt, drop
end
]==],
}
