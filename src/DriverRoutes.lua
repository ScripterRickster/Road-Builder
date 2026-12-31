--[[
	DriverRoutes: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Routes: SOURCE is what it says.
]]

return {
	NAME = "Routes",
	SOURCE = [==[
-- Vehicles that drive routes, from stop to stop, and the way from anywhere to anywhere.
-- A part of the script it's in, which starts it: T is what they all share.
--
-- A ROUTE is a Configuration in Workspace > TrafficRoutes (Road Builder makes them: Traffic > AI Cars), named as the route. Its attributes may change
-- while the game runs: Vehicles (how many drive it), Model (the car model's name; "": any bus), Dwell (how long they stand at each stop, in
-- seconds), Loop (false: they don't come round again: each drives on from the last stop, and another one starts at the first) and Stops (JSON:
-- the stops in order, each { id } of a bus or tram stop of Road Builder's, or { x, y, z, lookX, lookZ }: a place on a lane, and which way that goes).
return function(T)
	local set, say, rest, on, cars = T.set, T.say, T.rest, T.on, T.cars
	local ways, rings, spotAt, along = T.ways, T.rings, T.spotAt, T.along
	local SIDEWAYS, EASE, LINE = T.SIDEWAYS, T.EASE, T.LINE
	local HttpService = game:GetService("HttpService")

	-- What's told besides (see T.on): (car, stop) it stands at a stop of its route; it has driven on from there; (car, place) it's where it was sent
	on.stopped, on.left, on.arrived = {}, {}, {}

	-------------------- The way from anywhere to anywhere --------------------

	-- What an intersection takes besides the driving (seconds): by the turn, and by the line before it; and what's added for a road that's closed,
	-- or not for that kind of car, a bus lane for one that's no bus: they go there only if there's no other way. SHARP: a turn that's too sharp for
	-- it. CHANGE: moving over to the lane beside (where cars do that: a way's `beside`, a list of ways, is what the part named Lanes may give it).
	local ACROSS = if T.top:GetAttribute("DriveOn") == "Left" then "Right" else "Left"
	local TURNS, LINES = { UTurn = 60, [ACROSS] = 5, Straight = 1 }, { Stop = 4, Yield = 2 }
	local SHUT, SHARP, CHANGE, MOST = 1e5, 90, 12, 100 -- (MOST: how many places' ways are remembered)

	-- The folder of the road a way is on; nil through an intersection.
	local function roadOf(way)
		local node = if way.first.turn then way.last else way.first
		local home = if way.turn or node.turn then nil else node.home
		return if home and home ~= T.top and home.Parent ~= T.top then home.Parent else nil
	end

	-- Kinds of cars that may go the same ways, as text.
	local function classOf(kind)
		return if kind then (if kind.bus then "bus " else "") .. kind.size .. (kind.kind or "") else ""
	end
	local function mayUse(allow, kind)
		local is = if not kind then nil elseif kind.bus then "Bus" else kind.kind
		return kind == nil or allow == nil or allow == "Everyone" or is == "Emergency"
			or (allow == "No Long Vehicles" and kind.size == 1 and is ~= "Truck") or (allow == "Buses And Taxis" and (is == "Bus" or is == "Taxi"))
	end

	-- How long a way takes, in seconds.
	local function secondsOn(way)
		if not way.seconds then
			local seconds = if way.turn then (TURNS[way.turn] or 2) + (LINES[way.first.control] or 0) else 0
			for i = 1, #way.at - 1, 4 do -- (four points at a time: how it bends about there is known at each)
				local bend = math.max(math.sqrt(SIDEWAYS / math.max(way.bend[i], 1e-6)), 5)
				seconds += (way.far[math.min(i + 4, #way.at)] - way.far[i]) / math.min(way.limit[i], bend)
			end
			way.seconds = math.max(seconds, 0.01)
		end
		return way.seconds
	end

	-- What's known of the ways to a place: { goal, kind, far (by the number of a way: how many seconds it is from where that begins to where the
	-- goal does), near (what's been seen of the others), list, costs (a heap of those, the nearest first), used }. It's found from the goal
	-- backward, only ever as far as somebody asks, and kept.
	local trees, count = {}, 0
	local watched = {} -- (the roads' folders whose attributes are listened to)
	local function forget()
		trees, count = {}, 0
	end
	local function push(tree, way, cost)
		local list, costs = tree.list, tree.costs
		local i = #list + 1
		while i > 1 and costs[i // 2] > cost do
			list[i], costs[i] = list[i // 2], costs[i // 2]
			i //= 2
		end
		list[i], costs[i] = way, cost
	end
	local function pop(tree)
		local list, costs = tree.list, tree.costs
		local way, cost, n = list[1], costs[1], #list
		local last, its = list[n], costs[n]
		list[n], costs[n] = nil, nil
		n -= 1
		if n > 0 then
			local i = 1
			while 2 * i <= n do
				local down = if 2 * i < n and costs[2 * i + 1] < costs[2 * i] then 2 * i + 1 else 2 * i
				if costs[down] >= its then
					break
				end
				list[i], costs[i] = list[down], costs[down]
				i = down
			end
			list[i], costs[i] = last, its
		end
		return way, cost
	end
	local function treeTo(goal, kind)
		local key = classOf(kind)
		local own = trees[goal]
		local tree = if own then own[key] else nil
		if not tree then
			if not goal.number then
				for i, way in ways do
					way.number, way.road = i, roadOf(way)
				end
			end
			if count >= MOST then
				local oldest = nil
				for _, byKind in trees do
					for _, other in byKind do
						oldest = if not oldest or other.used < oldest.used then other else oldest
					end
				end
				trees[oldest.goal][oldest.key] = nil
				count -= 1
			end
			tree = { goal = goal, key = key, kind = kind, far = {}, near = { [goal.number] = 0 }, list = {}, costs = {}, extra = {}, used = 0 }
			push(tree, goal, 0)
			trees[goal] = trees[goal] or {}
			trees[goal][key] = tree
			count += 1
		end
		tree.used = T.now
		return tree
	end
	-- What a road takes besides, for cars of the tree's kind.
	local function extraOn(tree, road)
		if tree.extra[road] == nil then
			if not watched[road] then
				watched[road] = true
				road.AttributeChanged:Connect(function(name)
					if name == "Closed" or name == "Allow" then
						forget()
					end
				end)
			end
			tree.extra[road] = (if road:GetAttribute("Closed") == true then SHUT else 0)
				+ (if mayUse(road:GetAttribute("Allow"), tree.kind) then 0 else SHUT / 10)
		end
		return tree.extra[road]
	end
	-- How long it is from the beginning of a way to that of the tree's goal; nil: no way leads there. pause (optional): called now and then
	-- meanwhile, by whoever may take several frames.
	local NONE = {}
	local function farFrom(tree, way, pause)
		local far, near, extra, kind = tree.far, tree.near, tree.extra, tree.kind
		local bus, long, changes = kind == nil or kind.bus, if kind then kind.length or 0 else 0, set.LaneChanges ~= "Never"
		local seen = 0
		while near and far[way.number] == nil do
			local at, cost = pop(tree)
			if at and far[at.number] == nil then
				far[at.number] = cost
				for _, from in at.froms do
					local n = from.number
					if far[n] == nil then
						local seconds = cost + (from.seconds or secondsOn(from))
						if from.road then
							seconds += extra[from.road] or extraOn(tree, from.road)
						elseif from.turn and from.sharpest * long > 1.6 then
							seconds += SHARP
						end
						if (from.bus and not bus) or (T.dead and T.dead[from]) then
							seconds += SHUT / 10 -- (dead: a vehicle that isn't this script's stands there for good: see Others)
						end
						if seconds < (near[n] or math.huge) then
							near[n] = seconds
							push(tree, from, seconds)
						end
					end
				end
				for _, from in if changes and at.beside then at.beside else NONE do
					if far[from.number] == nil and cost + CHANGE < (near[from.number] or math.huge) then
						near[from.number] = cost + CHANGE
						push(tree, from, cost + CHANGE)
					end
				end
			end
			if #tree.list == 0 then
				tree.near, near = nil, nil -- (that's all there is)
			end
			seen += 1
			if pause and seen % 100 == 0 then
				pause()
				near = tree.near
			end
		end
		return far[way.number]
	end
	-- Which of `list` leads there soonest, and how long it is from its beginning; nil: none does.
	local function soonest(tree, list, pause)
		local best, least = nil, math.huge
		for _, way in list do
			local far = farFrom(tree, way, pause)
			if far and far < least then
				best, least = way, far
			end
		end
		return best, least
	end

	-- The way on to the goal of a tree from s studs along a way, and how long it is from there to where the goal begins: one of those after it or,
	-- if there's room to move over, the lane beside. nil: it can't get there. to: how far along the goal it's going; room: how many studs it takes.
	local ROOM, UNDER_WAY = 120, 30 -- (so much from where it stands; so much while it drives)
	local function onward(tree, way, s, to, room, pause)
		local best, least = soonest(tree, way.nexts, pause)
		least += secondsOn(way) * (1 - s / way.length)
		for _, other in if way.beside and set.LaneChanges ~= "Never" then way.beside else NONE do
			local left = if other == tree.goal then to - s else other.length - s - (if other.last.kind == "Stop" then 60 else 0)
			local far = if left > room then farFrom(tree, other, pause) else nil
			far = if far then far + CHANGE - secondsOn(other) * s / other.length else math.huge
			if far < least then
				best, least = other, far
			end
		end
		return best, least
	end

	-- The quickest way from one way to another, as a list of ways, those two its first and its last; nil: none leads there. kind (optional): the
	-- kind of car it's for (see T.kinds): one that's no bus keeps off bus lanes, and so on.
	function T.path(way, goal, kind)
		local tree, list = treeTo(goal, kind), { way }
		if way ~= goal and not farFrom(tree, way) then
			return nil
		end
		while way ~= goal do
			local on_, least = soonest(tree, way.nexts)
			for _, other in if way.beside and set.LaneChanges ~= "Never" then way.beside else {} do
				local far = farFrom(tree, other)
				if far and far + CHANGE < least then
					on_, least = other, far + CHANGE
				end
			end
			way = on_
			table.insert(list, way)
		end
		return list
	end

	-- (which ways are where: pieces of them, each { way, from, to (its points) }, by the square of the map its middle is in)
	local SQUARE, PIECE = 64, 12
	local squares = nil
	local function squareOf(x, z)
		return math.floor(x / SQUARE) * 1048576 + math.floor(z / SQUARE)
	end
	-- The lanes near a place (none through intersections), each once, where it's nearest: a list of { way, s (how far along it that is), off (how
	-- far from the place), at }, in no order. far: how far away at most; look (optional): only those that go about that way.
	local function lanesBy(at, far, look)
		if not squares then
			squares = {}
			for _, way in ways do
				for i = 1, if way.turn then 0 else math.max(#way.at - 1, 1), PIECE do
					local p = way.at[math.min(i + PIECE // 2, #way.at)]
					local key = squareOf(p.X, p.Z)
					squares[key] = squares[key] or {}
					table.insert(squares[key], { way, i, math.min(i + PIECE, #way.at) })
				end
			end
		end
		local found, best = {}, {}
		local reach = far + PIECE * T.STEP
		for x = math.floor((at.X - reach) / SQUARE), math.floor((at.X + reach) / SQUARE) do
			for z = math.floor((at.Z - reach) / SQUARE), math.floor((at.Z + reach) / SQUARE) do
				for _, piece in squares[x * 1048576 + z] or {} do
					local way = piece[1]
					for i = piece[2], piece[3] - 1 do
						local a, b = way.at[i], way.at[i + 1]
						local v = b - a
						local f = math.clamp((at - a):Dot(v) / math.max(v:Dot(v), 1e-6), 0, 1)
						local p = a + v * f
						local dx, dy, dz = p.X - at.X, (p.Y - at.Y) * 2, p.Z - at.Z -- (one over the other: rather that on its own level)
						local off = math.sqrt(dx * dx + dy * dy + dz * dz)
						if off < far and (not look or math.sin(way.heading[i]) * look.X + math.cos(way.heading[i]) * look.Z > 0.5) then
							local own = best[way]
							if not own then
								own = { way = way, off = math.huge }
								best[way] = own
								table.insert(found, own)
							end
							if off < own.off then
								own.off, own.s, own.at = off, way.far[i] + (way.far[i + 1] - way.far[i]) * f, p
							end
						end
					end
				end
			end
		end
		return found
	end
	T.lanesBy, T.secondsOn, T.forgetPaths = lanesBy, secondsOn, forget

	-- The lane nearest to a place, how far along it that is, and how far off; nil: there's none within 2,000 studs. look (optional): one that goes
	-- about that way.
	function T.wayAt(at, look)
		look = if look and Vector3.new(look.X, 0, look.Z).Magnitude > 1e-3 then Vector3.new(look.X, 0, look.Z).Unit else nil
		for _, far in { 20, 60, 200, 600, 2000 } do
			local best = nil
			for _, one in lanesBy(at, far, look) do
				best = if not best or one.off < best.off then one else best
			end
			if best then
				return best.way, best.s, best.off
			end
		end
		return nil
	end
	-------------------- Going somewhere --------------------

	-- A car that goes somewhere has: sent (where a game's script sent it: { way, s (where on that its front is to stand), place }), route and aim
	-- (its route, and which of its stops comes next), stands (while it's at one of those: { since, over (it's to go on) }), hold (where a script
	-- has it stand, and until when: { at (its odo there), till }), percent (how fast a script has it go), slow and linger (it's too near to the
	-- vehicle of its route in front: by how much slower it goes, and how much longer it stands). extra: it doesn't count in MaxCars. keep: a
	-- script has sent it or has it stand: till that's over it isn't taken away for want of players near it (see clearAway in Spawner).
	local PAUSE = 5 -- (how long it stands where it was sent, unless it's told something else by then)

	-- How far along its way a stop is for a car: so that it's all out of the intersection before, where that can be, and before the next line.
	local function placeOf(car, stop)
		local way, from = stop.way, stop.way.froms[1]
		local least = if from and (from.turn or rings[from.last.home]) then car.length + 3 else 1
		return math.max(math.min(math.max(stop.s, least), way.length - LINE - 0.5), 0.5)
	end
	-- Which of its stops a route has after number `aim`; nil: none, that was the last.
	local function after(route, aim)
		return if aim < #route.stops then aim + 1 elseif route.loops then 1 else nil
	end

	-- Where a car goes once it's at the end of the ways it has chosen, those that come up on these already done; nil: anywhere.
	local function goalAfter(car)
		local route, aim, to, from = car.route, car.aim, car.sent, car.odo - 1
		to = to or (route and route.stops[aim])
		local leg = car.head
		while leg and to do
			local at = if to.way == leg.way then leg.from + placeOf(car, to) else nil
			if at and at >= from then
				from = at + 0.01
				aim = if to == car.sent then aim else after(route, aim)
				to = if route and aim then route.stops[aim] else nil
			else
				leg = leg.next
			end
		end
		return to
	end

	local function guard(car) -- (see keep)
		car.keep = if car.sent or car.hold then true else nil
	end

	-- (what a car's model says of its route)
	local function mark(car)
		if car.model then
			car.model:SetAttribute("Route", if car.route then car.route.name else nil)
		end
	end

	local function arrive(car, to)
		car.stands = { since = T.now }
		car.signal = "Hazard"
		if to == car.sent then
			T.tell("arrived", car, to.place)
		else
			T.tell("stopped", car, to)
		end
	end
	local leavers = {} -- (those whose route is over)
	local function depart(car, to)
		car.stands, car.signal = nil, nil
		if to == car.sent then
			car.sent = nil
			guard(car)
			return
		end
		local route = car.route
		car.aim = after(route, car.aim)
		if not car.aim then
			car.route = nil
			mark(car)
			T.drop(route.cars, car)
			table.insert(leavers, { car = car, since = T.now })
		end
		T.tell("left", car, to)
	end

	-- How far along way a car can wait to move over into the lane `one` beside it, for a stop at s: 75 studs before that, or further back, where it's near a
	-- stop line; nil: it can't move over anywhere before it.
	local function spotFor(car, way, one, s)
		local it = { length = car.length, speed = 0, size = car.size, kind = car.kind }
		it.head = { car = it, way = way, from = 0 }
		for at = s - 75, car.length + 5, -8 do
			it.odo = at
			if T.placeFor(it, one) then
				return at
			end
		end
		return nil
	end
	-- Where a car waits whose stop is in the lane beside its own, its signal on, till there's room to move over (its odo there; nil: it needn't, or it can't,
	-- or it's too near by now). For 40 seconds at most. (It's the part named Lanes that has it move over: see look there.)
	local function waitsAt(car, to)
		local leg, one = car.head, nil
		for _, other in if set.LaneChanges ~= "Never" and not car.leaves and T.besideOf then T.besideOf(leg.way) else NONE do
			one = if other.way == to.way then other else one
		end
		if not one then
			car.queues, car.spot = nil, nil
			return nil
		end
		if not car.spot or car.spot.to ~= to or car.spot.way ~= leg.way then
			car.spot = { to = to, way = leg.way, at = spotFor(car, leg.way, one, to.s) }
		end
		local at = car.spot.at
		if not at or along(leg) > at + 1 or T.now - (car.queues or T.now) > 40 then
			return nil
		elseif car.speed < 0.5 and along(leg) > at - 3 then
			car.queues = car.queues or T.now
			car.plan = car.plan or { one = one, why = "Turn", since = T.now, bound = to.way }
			car.signal = car.plan.one.hand
		end
		return leg.from + at
	end

	-- How far on a car has to stand, for where it goes (see T.on.stop).
	local function standsAt(car)
		local odo, stop = car.odo, nil
		local to = car.sent or (car.route and car.route.stops[car.aim])
		local leg = if to then car.head else nil
		while leg and not stop do
			local at = if to.way == leg.way then leg.from + placeOf(car, to) else nil
			stop = if at and at >= odo - 1 then at else nil
			leg = leg.next
		end
		if stop and not car.stands and stop - odo < 0.7 and car.speed < 0.5 then
			arrive(car, to)
		elseif car.stands and not stop then
			car.stands, car.signal = nil, nil -- (it has been sent elsewhere)
		end
		if car.stands then
			if car.stands.over or T.now - car.stands.since >= (if to == car.sent then PAUSE else car.route.dwell + (car.linger or 0)) then
				depart(car, to)
				stop = nil
			else
				stop, car.cause = odo, true
			end
		elseif to and not stop then
			stop = waitsAt(car, to)
			car.cause = car.cause or (stop ~= nil and stop - odo < 2)
		end
		local hold = car.hold
		if hold and T.now >= hold.till then
			car.hold = nil
			guard(car)
		elseif hold then
			stop = math.min(stop or math.huge, hold.at)
			car.cause = car.cause or (hold.at - odo < 2)
		end
		if stop and car.open > stop then
			car.asks = T.now + 0.2 -- (it doesn't take the way through the next intersection while it stands before it)
		end
		return if stop then math.max(stop - odo, 0) else nil
	end

	local routes = {} -- (see further down)
	local used = false
	local function use() -- (what's told and asked, once there's a car that goes somewhere)
		if used then
			return
		end
		used = true
		table.insert(on.next, function(car, nexts)
			local to = if car.sent or car.route then goalAfter(car) else nil
			return if to then (soonest(treeTo(to.way, car.kind), nexts)) else nil
		end)
		table.insert(on.stop, function(car)
			return if car.sent or car.route or car.hold then standsAt(car) else nil
		end)
		table.insert(on.want, function(car, want)
			return if car.percent or car.slow then want * (car.percent or 1) * (car.slow or 1) else want
		end)
		table.insert(on.made, mark)
		table.insert(on.gone, function(car)
			if car.route then
				T.drop(car.route.cars, car)
			end
		end)
		table.insert(on.changed, function(name)
			if name == "LaneChanges" then
				forget()
				for _, route in routes do
					route.stale = true -- (it may lead to all of its stops now, or no longer)
				end
			end
		end)
	end

	-- The last of the ways a car has chosen that it's bound to: it's on it or too near to stop before it, or has taken where that crosses others.
	local function boundTo(car)
		local safe = car.odo + car.speed ^ 2 / (2 * set.Braking * EASE) + math.min(car.speed, 10) + 0.5
		local keep, leg = car.head, car.head
		while leg do
			local holds = next(leg.took) ~= nil
			for _, hold in if holds then {} else car.holds do
				holds = holds or hold.leg == leg
			end
			keep = if holds or leg.from < safe then leg else keep
			leg = leg.next
		end
		return keep
	end
	-- Has a car choose anew the ways after that one. (It had chosen a turn it'd like to take, maybe, or was about to change lanes for one: that's over,
	-- too. What it's moving over into just now, it is.)
	local function rethink(car, keep)
		car.turns, car.takes = nil, nil
		if car.plan and not car.leaves then
			car.signal = if car.signal == car.plan.one.hand then nil else car.signal
			car.plan = nil
		end
		local leg = keep.next
		keep.next, keep.ends, car.goal = nil, nil, keep
		while leg do
			T.leave(leg)
			leg = leg.next
		end
		car.waits = nil
	end
	T.rethink = function(car)
		rethink(car, boundTo(car))
	end

	-- Sends a car to a place: its front stands `s` studs along `way` then. false: no way leads there from where it is.
	function T.goTo(car, way, s, place)
		use()
		local to, keep = { way = way, s = s, place = place }, boundTo(car)
		local leg, there = car.head, false
		local safe = car.odo + car.speed ^ 2 / (2 * set.Braking * EASE) + 1
		while leg do
			there = there or (leg.way == way and leg.from + placeOf(car, to) >= safe)
			leg = if leg == keep then nil else leg.next
		end
		if not there and not onward(treeTo(way, car.kind), keep.way, if keep == car.head then along(keep) else 0, s, ROOM) then
			return false
		end
		if car.stands and not car.sent then
			depart(car, car.route.stops[car.aim]) -- (from the stop it's at)
		end
		car.signal = if car.stands then nil else car.signal
		car.sent, car.stands, car.hold = to, nil, nil
		guard(car)
		rethink(car, keep)
		return true
	end

	-- How long it'd take a car from the beginning of a way to where it's going, in seconds: of two lanes, the one with less is the one it needs. nil: it
	-- isn't sent anywhere and has no route, or no way leads there from that one.
	function T.farTo(car, way)
		local to = car.sent or (car.route and car.route.stops[car.aim])
		return if to then farFrom(treeTo(to.way, car.kind), way) else nil
	end

	-- Has a car stand as soon as it can, but not where ways cross, for so many seconds (nil: till it's let go: see T.release).
	function T.hold(car, seconds)
		use()
		local braking = car.speed ^ 2 / (2 * set.Braking * EASE) + 1
		local at, leg = car.odo + braking, car.tail
		while leg do
			local into, out = leg.from - LINE - 0.5, leg.to + car.length + 2
			if (leg.way.turn or rings[leg.way.last.home]) and at > into and at < out then
				at = if into >= car.odo + braking and not next(leg.took) then into else out
			end
			leg = leg.next
		end
		car.hold = { at = at, till = if seconds then T.now + seconds else math.huge }
		guard(car)
	end
	-- Lets it go on: from there, and from a stop it's at.
	function T.release(car)
		car.hold = nil
		guard(car)
		if car.stands then
			car.stands.over = true
		end
	end
	-- How fast it goes, in percent of what it would.
	function T.pace(car, percent)
		use()
		car.percent = if percent ~= 100 then percent / 100 else nil
	end

	-------------------- The routes there are --------------------

	-- A route: { inst, name, vehicles, model, dwell, loop, text (its attribute Stops), stale (its stops are to be looked up again), over (it's
	-- gone), cars, stops ({ way, s, place, look, number (as they were clicked), name, model }), loops (its last stop leads back to the first),
	-- round (all of the way along it, as pieces: { way, from, to, start (how many seconds along that begins), aim }), ends (how many seconds along
	-- each stop is), long (how many it takes in all) }.
	T.routes = routes

	-- (what's wrong with one, said once; and where it's set)
	local function complain(text)
		say(text .. " (Road Builder: Traffic > AI Cars)")
	end

	-- The bus and tram stops of Road Builder's in the place, by their ids: { model, rec, at (the middle of it, along its road), moved }.
	local function stopsThere()
		local list, folder = {}, workspace:FindFirstChild("Roads")
		for _, d in (folder or workspace):GetDescendants() do
			local id, raw = d:GetAttribute("RoadBuilderId"), d:GetAttribute("RoadBuilderAddOn")
			local ok, rec = false, nil
			if type(id) == "string" and type(raw) == "string" and d:IsA("Model") then
				ok, rec = pcall(HttpService.JSONDecode, HttpService, raw)
			end
			local p = if ok and type(rec) == "table" and rec.kind == "stop" and type(rec.points) == "table" then rec.points[1] else nil
			if type(p) == "table" then
				local was = if type(rec.pivot) == "table" and #rec.pivot == 12 then CFrame.new(table.unpack(rec.pivot)) else d:GetPivot()
				local moved = d:GetPivot() * was:Inverse()
				local by = moved.Position.Magnitude > 0.05
				if not list[id] or (list[id].moved and not by) then -- (a copy of it has the same id, but stands elsewhere)
					list[id] = { model = d, rec = rec, at = moved * Vector3.new(p[1], p[2], p[3]), moved = by }
				end
			end
		end
		return list
	end

	-- The lane a bus stop is by, and how far along it the middle of the stop is: the outermost of its road's, going the way traffic goes on its
	-- side; nil: there's none.
	local function laneBy(one)
		local rec, near, least = one.rec, nil, math.huge
		local was = if type(rec.at) == "table" and type(rec.at[1]) == "table" then rec.at[1] else {}
		local list = lanesBy(one.at, 90)
		for _, lane in list do
			local way = lane.way
			lane.home = if way.first.turn then way.last.home else way.first.home
			local off = lane.off + (if one.moved or lane.home:GetAttribute("RoadId") == was.id then 0 else 1000)
			if off < least then
				near, least = lane, off
			end
		end
		if not near then
			return nil
		end
		local direction, road = near.home:GetAttribute("Direction"), near.home.Parent
		local out = if T.top:GetAttribute("DriveOn") == "Left" then -1 else 1 -- (which side of its traffic it's on: 1 the right)
		local oneWay = true
		for _, home in road:GetChildren() do
			oneWay = oneWay and (home:GetAttribute("Direction") or direction) == direction
		end
		if oneWay and type(was.x) == "number" then
			out = if was.x < 0 then -1 else 1
		end
		local ahead = spotAt(near.way, math.min(near.s + 1, near.way.length)) - spotAt(near.way, math.max(near.s - 1, 0))
		ahead = Vector3.new(ahead.X, 0, ahead.Z).Unit
		local best, most = near, -math.huge
		for _, lane in list do
			local v = lane.at - near.at
			local side = (v.Z * ahead.X - v.X * ahead.Z) * out
			if lane.home.Parent == road and lane.home:GetAttribute("Direction") == direction and math.abs(v:Dot(ahead)) < 4 and side > most then
				best, most = lane, side
			end
		end
		return best.way, best.s
	end

	-- A stop as the attribute Stops has it, looked up: { way, s, place, look, name, model }; nil: it's gone, or no lane is there any more.
	local KEPT = { ["Bus Stop"] = { "BusStopLength", 40, "BusStopName" }, ["Tram Stop"] = { "TramStopLength", 60, "TramStopName" } } -- (how long, its name)
	local function stopOf(given, there)
		local way, s, off, one = nil, nil, nil, nil
		local at = if tonumber(given.x) and tonumber(given.z) then Vector3.new(given.x, tonumber(given.y) or 0, given.z) else nil
		local look = if tonumber(given.lookX) and tonumber(given.lookZ) then Vector3.new(given.lookX, 0, given.lookZ) else nil
		if given.id ~= nil then
			one = there[given.id]
			local own = if one then KEPT[one.rec.name] else nil
			if not own then
				return nil
			end
			local settings = if type(one.rec.settings) == "table" then one.rec.settings else {}
			local half = (tonumber(settings[own[1]]) or own[2]) / 2
			one.name = if type(settings[own[3]]) == "string" and settings[own[3]] ~= "" then settings[own[3]] else nil
			if one.rec.name == "Bus Stop" then
				way, s = laneBy(one)
				s = if s then s + half - 1 else nil
			end
			if not way and at then -- (where its front was, seen from the stop)
				local frame = one.model:GetPivot()
				way, s, off = T.wayAt(frame * at, if look then frame:VectorToWorldSpace(look) else nil)
			end
		elseif at then
			way, s, off = T.wayAt(at, look)
		end
		if not way or (off or 0) > 14 then
			return nil
		end
		while s > way.length and #way.nexts == 1 and not way.nexts[1].turn and way.last.kind ~= "Stop" do
			s, way = s - way.length, way.nexts[1]
		end
		s = math.clamp(s, 0, way.length)
		return { way = way, s = s, place = (spotAt(way, s)), name = if one then one.name else nil, model = if one then one.model else nil }
	end

	-- The kinds of car that drive a route.
	local function kindsOf(route)
		local list, name = {}, string.lower(route.model)
		for _, own in if name ~= "" then { true, false } else { false } do -- (own: the model it asks for)
			for _, kind in if #list > 0 then {} else T.kinds do
				if (own and string.lower(kind.model.Name) == name) or (not own and (kind.bus or kind.kind == "Bus")) then
					table.insert(list, kind)
				end
			end
			if #list == 0 and #T.kinds > 0 then
				complain(if own then "there's no car model named " .. route.model .. " in the folder " .. set.CarsFolder .. " in ServerStorage, so others drive "
					.. "the route " .. route.name
					else "there's no bus among the car models, so others drive the route " .. route.name
						.. " (a bus has \"bus\" in its name, or the attribute Bus = true)")
			end
		end
		return if #list > 0 then list else T.kinds
	end

	-- Whether a way would lead from one stop to another if cars changed lanes, which they don't: to say so where a route can't be driven for that.
	-- (Lanes side by side for long enough to move over: as the part named Lanes tells who looks for a way once they do: see tellAll there.)
	local function byLanes(a, b, pause)
		local list, seen, i = { a.way }, {}, 1
		local function add(way)
			if not seen[way] then
				seen[way] = true
				table.insert(list, way)
			end
		end
		while list[i] and not seen[b.way] do
			for _, after in list[i].nexts do
				add(after)
			end
			for _, one in if T.besideOf then T.besideOf(list[i]) else {} do
				local most, line = 0, if one.way.last.kind == "Stop" then 60 else 0
				for k, till in one.till do
					most = math.max(most, till - list[i].far[k])
				end
				local left = if i > 1 then math.huge elseif one.way == b.way then b.s - a.s else one.way.length - a.s - line -- (from the first stop on)
				if most - line > 90 and left > ROOM then
					add(one.way)
				end
			end
			i += 1
			if i % 20 == 0 then
				pause()
			end
		end
		return seen[b.way] == true
	end

	-- Looks up a route's stops and the way along them. pause: called now and then, as it may take a while.
	local function build(route, pause)
		route.stale = false
		local ok, given = pcall(HttpService.JSONDecode, HttpService, route.text)
		given = if ok and type(given) == "table" then given else {}
		local there, stops, kind = nil, {}, kindsOf(route)[1]
		local narrow = {} -- (the numbers of the stops it'd take a change of lanes to get to)
		-- (from one stop to the next: the first way after it, and all of them up to the next one's; nil: none leads there)
		local function between(a, b)
			if a.way == b.way and b.s > a.s + 0.5 then
				return {}
			end
			local first = onward(treeTo(b.way, kind), a.way, a.s, b.s, ROOM, pause)
			return if first then T.path(first, b.way, kind) else nil
		end
		for i, one in given do
			there = there or (if type(one) == "table" and one.id ~= nil then stopsThere() else nil)
			local stop = if type(one) == "table" then stopOf(one, there or {}) else nil
			if not stop then
				complain(string.format("the route %s leaves out its stop %s: %s", route.name, tostring(i),
					if type(one) == "table" and one.id ~= nil then "that bus stop is gone, or no lane goes past it" else "there's no lane there any more"))
			elseif #stops > 0 and not between(stops[#stops], stop) then
				if set.LaneChanges == "Never" and byLanes(stops[#stops], stop, pause) then
					table.insert(narrow, tostring(i))
				else
					complain(string.format("the route %s leaves out its stop %s: no way leads there from the one before", route.name, tostring(i)))
				end
			else
				stop.number = i
				stop.name = stop.name or "Stop " .. i
				table.insert(stops, stop)
			end
			pause()
		end
		local n, round, ends, long = #stops, {}, {}, 0
		local loops = n > 0 and route.loop and between(stops[n], stops[1]) ~= nil
		local few = n < (if loops then 1 else 2)
		local back = route.loop and not loops and not few -- (no way leads back to its first stop)
		local home = back and set.LaneChanges == "Never" and byLanes(stops[n], stops[1], pause)
		if narrow[1] or home then
			local to = if narrow[1] then (if narrow[2] then "to stops " else "to stop ") .. table.concat(narrow, ", ") else ""
			complain(string.format("%s: its vehicles would have to change lanes to get %s, and Lane Changes is Never. Set it to Now And Then and press "
				.. "Update Traffic Script", if few then "the route " .. route.name .. " can't be driven" else "not all of the route " .. route.name .. " is driven",
				to .. (if home then (if narrow[1] then " and " else "") .. "back to the first one" else "")))
		elseif few then
			complain(string.format("nothing drives the route %s, as it has fewer than two stops that can be driven to", route.name))
		elseif back then
			complain(string.format("no way leads from the last stop of the route %s back to the first: its vehicles drive on from there, and others start "
				.. "again", route.name))
		end
		if few then
			n, stops = 0, {}
		end
		local function piece(way, from, to, aim)
			if to - from > 0.01 then
				table.insert(round, { way = way, from = from, to = to, start = long, aim = aim })
				long += secondsOn(way) * (to - from) / way.length
			end
		end
		if n > 0 and not loops then
			piece(stops[1].way, 0, stops[1].s, 1)
			ends[1] = long
		end
		for i = if loops then 1 else 2, n do
			local a, b = stops[(i - 2) % n + 1], stops[i]
			local list, from = between(a, b), a.s
			table.insert(list, 1, a.way)
			for k, way in list do
				local after, to = list[k + 1], if k == #list then b.s else way.length
				local over = after ~= nil and not table.find(way.nexts, after) -- (it moves over to the lane beside there: halfway, say)
				to = if over then (from + (if k + 1 == #list then b.s else to)) / 2 else to
				piece(way, from, to, i)
				from, long = if over then to else 0, long + (if over then CHANGE else 0)
			end
			ends[i] = long
		end
		-- (a vehicle that's on it already goes on to the stop it was going to, or stands there on, if that's still one of them; or else to the one
		-- that's nearest on its way now)
		local were = route.stops
		route.stops, route.round, route.ends, route.long, route.loops = stops, round, ends, math.max(long, 1), loops
		for _, car in route.cars do
			local was, best, least = were[car.aim], 1, math.huge
			for i, stop in stops do
				local same = was and stop.way == was.way and math.abs(stop.s - was.s) < 1
				local far = if same then -1 else select(2, soonest(treeTo(stop.way, car.kind), boundTo(car).way.nexts))
				if far < least then
					best, least = i, far
				end
			end
			if car.stands and not car.sent and least >= 0 then
				T.tell("left", car, was)
				car.stands, car.signal = nil, nil
			end
			car.aim = best
			T.rethink(car)
		end
	end

	-- How long a vehicle still drives to its next stop, in seconds; nil: no way leads there from where it is.
	local function leftFor(route, car)
		local stop, leg = route.stops[car.aim], car.head
		local way, s = leg.way, along(leg)
		if way == stop.way and stop.s >= s - 2 then
			return secondsOn(way) * (stop.s - s) / way.length
		end
		local on_, far = onward(treeTo(stop.way, car.kind), way, s, stop.s, UNDER_WAY)
		return if on_ then far + secondsOn(stop.way) * stop.s / stop.way.length else nil
	end
	-- How far along its route it is: in seconds of driving; and in all, standing at the stops on the way too.
	local function whereIs(route, car)
		local left = leftFor(route, car)
		return if left then (route.ends[car.aim] - left) % route.long else nil
	end
	local function timeOf(route, car)
		local left = leftFor(route, car)
		local stood = if car.stands and not car.sent then math.min(T.now - car.stands.since, route.dwell) else 0
		return if left then (route.ends[car.aim] - left + route.dwell * (car.aim - 1) + stood) % (route.long + route.dwell * #route.stops) else nil
	end
	T.timeOf = timeOf

	-- Puts a vehicle on a route, `at` seconds along it, or as near to there as there's room, `room` seconds either way. Returns it, or nil.
	local function putOn(route, at, room, kind, shy)
		for try = 0, 2 * math.ceil(room) do
			local t = at + (if try % 2 == 1 then 1 else -1) * (try // 2 + try % 2)
			t = if route.loops then t % route.long else math.clamp(t, 0, route.long)
			for _, piece in route.round do
				local seconds = secondsOn(piece.way) * (piece.to - piece.from) / piece.way.length
				if t >= piece.start and t <= piece.start + seconds and not piece.way.turn and not rings[piece.way.last.home] then
					local s = math.max(piece.from + (piece.to - piece.from) * (t - piece.start) / seconds, kind.length + 0.5)
					local near = s > piece.to -- (past the stop already)
					for _, walker in if shy then T.walkers else {} do
						near = near or (walker - (spotAt(piece.way, s))).Magnitude < 150
					end
					local car = if near then nil else T.put(kind, piece.way, s)
					if car then
						car.route, car.aim, car.extra = route, piece.aim, true
						if piece.way == route.stops[piece.aim].way then -- (no faster than it can still stop there)
							car.speed = math.min(car.speed, math.sqrt(2 * set.Braking * EASE * math.max(piece.to - s, 0)))
						end
						table.insert(route.cars, car)
						return car
					end
				end
			end
		end
		return nil
	end
	-- Brings in those of its vehicles that are missing, evenly between the ones that are there. more (optional): that many besides (a script's), of
	-- these kinds.
	local function fill(route, more, kinds)
		local lack, at, gaps, made = more or 0, {}, {}, nil
		kinds = kinds or kindsOf(route)
		for _, car in route.cars do
			table.insert(at, whereIs(route, car) or 0)
			lack += if more or car.added then 0 else -1
		end
		lack += if more then 0 else route.vehicles
		if lack <= 0 or #kinds == 0 or #route.round == 0 then
			return nil
		end
		table.sort(at)
		for i, a in at do
			table.insert(gaps, { from = a, long = if #at == 1 then route.long elseif i == #at then at[1] + route.long - a else at[i + 1] - a, more = 0 })
		end
		if #at == 0 then
			gaps[1] = { from = 0, long = route.long, more = 0, all = true }
		elseif not route.loops then
			gaps = { { from = 0, long = math.max(at[1], 1), more = 0, all = true } } -- (at its first stop)
		end
		for _ = 1, lack do
			local best = gaps[1]
			for _, gap in gaps do
				best = if gap.long / (gap.more + 1) > best.long / (best.more + 1) then gap else best
			end
			best.more += 1
		end
		route.tries = (route.tries or 0) + 1 -- (not right before players' eyes, for the first ten seconds)
		for _, gap in gaps do
			local each = gap.long / (gap.more + (if gap.all then 0 else 1))
			for k = 1, gap.more do
				local kind, shy = kinds[math.random(#kinds)], route.tries < 20 and T.now > 1
				local car = putOn(route, gap.from + (if gap.all then k - 1 else k) * each, math.min(each / 2, 60), kind, shy)
				made = made or car
				route.tries = if car then 0 else route.tries
			end
		end
		return made
	end

	-- Has a route's vehicles keep apart: one that has come too near to the one in front of it goes slower for a while, and one that's right behind it
	-- stands longer at its stop, till that one's well ahead (twelve seconds more at most, and no more than twice as long as set).
	local function apart(route)
		local list = {}
		for _, car in route.cars do
			local at = timeOf(route, car)
			if at then
				table.insert(list, { car = car, at = at })
			elseif not car.sent then
				car.lost = (car.lost or 0) + 1 -- (it can't get to its next stop from where it is)
			end
			car.lost = if at then nil else car.lost
			car.slow, car.linger = nil, nil
		end
		table.sort(list, function(a, b)
			return a.at < b.at
		end)
		local all = route.long + route.dwell * #route.stops
		local even = all / math.max(#list, 1)
		for i, one in if #list > 1 then list else {} do
			local gap = if i < #list then list[i + 1].at - one.at elseif route.loops then list[1].at + all - one.at else math.huge
			one.car.slow = if gap < 0.9 * even then math.max(gap / (0.9 * even), 0.5) else nil
			one.car.linger = if gap < 0.8 * even then math.min(0.8 * even - gap, 2 * route.dwell, 12) else nil
		end
	end

	-- What's done for a route twice a second. (Not while cars drive: what's taken away here is gone at once.)
	local function look(route)
		if route.over then
			routes[route.inst] = nil
			for i = #route.cars, 1, -1 do
				T.remove(route.cars[i], "Route")
			end
		elseif route.stale and not route.building then
			route.building = true
			task.spawn(function()
				local ok, err = pcall(build, route, rest)
				route.building = nil
				if not ok then
					complain("the route " .. route.name .. " can't be driven: " .. tostring(err))
				end
			end)
		elseif #route.stops > 0 and set.Enabled and not route.building then
			local own, kinds = 0, kindsOf(route)
			for i = #route.cars, 1, -1 do
				local car = route.cars[i]
				own += if car.added then 0 else 1
				if (not car.added and (own > route.vehicles or not table.find(kinds, car.kind))) or (car.lost or 0) > 6 then
					own -= if car.added then 0 else 1
					T.remove(car, if (car.lost or 0) > 6 then "Lost" else "Fewer")
				end
			end
			if own < route.vehicles then
				fill(route)
			end
			apart(route)
		elseif #route.stops == 0 then
			for i = #route.cars, 1, -1 do
				T.remove(route.cars[i], "Route")
			end
		end
	end

	-- What a route's attributes say.
	local function read(inst)
		local route = routes[inst] or { inst = inst, cars = {}, stops = {}, round = {}, long = 1, text = "", stale = true }
		local function number(name, default, least, most)
			local value = inst:GetAttribute(name)
			return if type(value) == "number" and value == value then math.clamp(value, least, most) else default
		end
		local text, model = inst:GetAttribute("Stops"), inst:GetAttribute("Model")
		text, model = if type(text) == "string" then text else "", if type(model) == "string" then model else ""
		local loop = inst:GetAttribute("Loop") ~= false
		route.stale = route.stale or text ~= route.text or model ~= route.model or loop ~= route.loop
		route.name, route.text, route.model, route.loop = inst.Name, text, model, loop
		route.vehicles, route.dwell = math.floor(number("Vehicles", 1, 0, 50)), number("Dwell", 8, 0, 600)
		routes[inst] = route
	end

	local nextLook = 0
	local function tick()
		if T.now < nextLook then
			return
		end
		nextLook = T.now + 0.5
		for _, route in table.clone(routes) do
			look(route)
		end
		for i = #leavers, 1, -1 do -- (they drive on till the end of a road, or till nobody sees them)
			local one, seen = leavers[i], false
			for _, walker in T.walkers do
				seen = seen or (walker - one.car.at).Magnitude < 250
			end
			if one.car.gone or one.car.sent or one.car.route or (T.now - one.since > 5 and not seen) or T.now - one.since > 90 then
				table.remove(leavers, i)
				if not (one.car.gone or one.car.sent or one.car.route) then
					T.remove(one.car, "Route")
				end
			end
		end
	end

	local following = nil
	local function follow(folder)
		if following == folder then
			return
		end
		following = folder
		local function add(inst)
			if inst:IsA("Configuration") and not routes[inst] then
				read(inst)
				inst.AttributeChanged:Connect(function()
					if routes[inst] and not routes[inst].over then
						read(inst)
					end
				end)
				inst:GetPropertyChangedSignal("Name"):Connect(function()
					if routes[inst] then
						routes[inst].name = inst.Name
						for _, car in routes[inst].cars do
							mark(car)
						end
					end
				end)
			elseif routes[inst] then
				routes[inst].over = nil
			end
		end
		use()
		table.insert(on.tick, tick)
		table.insert(on.meets, function() -- (before other cars come in: there's room for all of them now)
			for _, route in if set.Enabled then table.clone(routes) else {} do
				if route.stale and not route.building then
					build(route, rest)
				end
				if #route.stops > 0 then
					fill(route)
				end
			end
		end)
		folder.ChildAdded:Connect(add)
		folder.ChildRemoved:Connect(function(inst)
			if routes[inst] then
				routes[inst].over = true
			end
		end)
		for _, inst in folder:GetChildren() do
			add(inst)
		end
	end
	local function isRoutes(d)
		return d:GetAttribute("RoadBuilderRoutes") ~= nil or (d.Name == "TrafficRoutes" and d:IsA("Folder"))
	end
	for _, d in workspace:GetChildren() do
		if not following and isRoutes(d) then
			follow(d)
		end
	end
	workspace.ChildAdded:Connect(function(d)
		if not following and isRoutes(d) then
			follow(d)
		end
	end)
	-- One more vehicle on a route, besides those its attribute Vehicles asks for (kinds: which it may be, nil: the route's own); nil: there's no
	-- room now.
	function T.addTo(route, kinds)
		local car = if #route.stops > 0 then fill(route, 1, kinds) else nil
		if car then
			car.added = true
		end
		return car
	end
	T.roadOf = roadOf
end
]==],
}
