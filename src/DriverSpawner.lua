--[[
	DriverSpawner: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Spawner: SOURCE is what it says.
]]

return {
	NAME = "Spawner",
	SOURCE = [==[
-- Where cars come in, how busy each road is and whose, and which cars are taken away as no player is near them.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local set, say, walkers, cars, ways, rings = T.set, T.say, T.walkers, T.cars, T.ways, T.rings
	local spotAt, newLeg, join, leave, along, wished, inFront = T.spotAt, T.newLeg, T.join, T.leave, T.along, T.wished, T.inFront
	local EASE, LINE = T.EASE, T.LINE
	local Players = game:GetService("Players")
	local SEEN = 350 -- how near to a player a car that comes in or goes would be noticed, if nothing's in between
	local APART = 150 -- how far from every player cars come in, if there's room

	-------------------- What each road is like --------------------

	-- A road is the folder among the nodes that its lanes are in: { folder, busy (how many cars come in there, and turn into it, times what it'd be:
	-- attribute Busy, in percent), may (which kinds may drive there; nil: all: Allow), closed (Closed), other (whether it's like the rest in all
	-- that) }. A game's scripts may change those attributes at any time.
	local ALLOW = {
		["No Long Vehicles"] = function(kind)
			return kind.size == 1 and kind.kind ~= "Truck"
		end,
		["Buses And Taxis"] = function(kind)
			return kind.kind == "Bus" or kind.kind == "Taxi" or kind.kind == "Emergency"
		end,
		["Emergency Only"] = function(kind)
			return kind.kind == "Emergency"
		end,
	}
	local roads, onto, others = {}, {}, 0 -- (by folder; onto: by way, the one it's on, or leads to; others: how many are unlike the rest)
	local function readRoad(road)
		local busy, may = road.folder:GetAttribute("Busy"), ALLOW[road.folder:GetAttribute("Allow") or ""]
		road.busy = if type(busy) == "number" and busy == busy then math.clamp(busy, 0, 1000) / 100 else 1
		road.may, road.closed = may, road.folder:GetAttribute("Closed") == true
		road.other = road.busy ~= 1 or may ~= nil or road.closed
	end
	for _, way in ways do
		local lane = way.last.home
		local folder = if lane:GetAttribute("Lane") and lane.Parent ~= T.top then lane.Parent else nil
		if folder and not roads[folder] then
			roads[folder] = { folder = folder }
			readRoad(roads[folder])
		end
		onto[way] = if folder then roads[folder] else nil
	end
	-- Whether a car of that kind that's on a road may drive on along it; and whether others may come onto it.
	local function stays(kind, road)
		return not road or not (road.closed or (road.may and not road.may(kind)))
	end
	local function opens(kind, road)
		return not road or (road.busy > 0 and stays(kind, road))
	end

	-- How likely a car goes on along a way, times what it'd be: the busier the road it leads to, the likelier. Nobody turns into one that's closed,
	-- or not for them, and those who are on one leave it as soon as another way leads off it.
	local function share(car, way)
		local road, from = onto[way], onto[car.goal.way]
		if not road or not road.other then
			return 1
		elseif road == from then
			return if stays(car.kind, road) then 1 else 1e-6
		end
		return if opens(car.kind, road) then road.busy else 0
	end

	-- Has a car choose its way anew, if it now leads along a road that's no longer for it: from the last of its ways that it can't leave any more
	-- (it's on it, it has taken the place there, or it couldn't stop before it).
	local function reroute(car)
		car.goal.ends = nil
		local keep, leg, from = car.head, car.head.next, onto[car.head.way]
		local soon = car.odo + car.speed ^ 2 / (2 * set.Braking * EASE) + (if car.speed > 2 then 5 else 0)
		local shut = not stays(car.kind, from)
		while leg do
			local road = onto[leg.way]
			if leg.from < soon or next(leg.took) then
				keep = leg
			elseif road ~= from and not opens(car.kind, road) then
				shut = true
			end
			from, leg = road or from, leg.next
		end
		if shut and keep.next then
			leg = keep.next
			keep.next, car.goal = nil, keep
			while leg do
				leave(leg)
				leg = leg.next
			end
		end
	end

	-- (what kinds of car there's no road for)
	local function sayWhoCant()
		local open = false
		for _, road in roads do
			open = open or not (road.closed or road.busy == 0)
		end
		if others > 0 and not open and next(roads) then
			say("no cars come in, as every road is closed (Selected Roads, in Road Builder, under Traffic > AI Cars)")
			return
		end
		for _, kind in if others > 0 then T.kinds else {} do
			local found = kind.share == 0
			for _, way in ways do
				if found then
					break
				end
				found = not way.turn and opens(kind, onto[way])
			end
			if not found then
				say("the car model " .. kind.model.Name .. " drives nowhere, as no road is open to its kind (" .. kind.kind
					.. "): see Who May Drive Here in Road Builder, under Traffic > AI Cars")
			end
		end
	end

	local sums = {} -- (by list of places: how likely each of them is, added up as far as that one)
	local function goByRoads()
		others = 0
		for _, road in roads do
			readRoad(road)
			others += if road.other then 1 else 0
		end
		table.clear(sums)
		local i = table.find(T.on.share, share)
		if others > 0 and not i then
			table.insert(T.on.share, share)
		elseif others == 0 and i then
			table.remove(T.on.share, i)
		end
		for _, car in cars do
			reroute(car)
		end
		sayWhoCant()
	end
	local waits = false
	local function roadsChanged() -- (several at once, as when a script closes a whole district, are gone by once)
		if not waits then
			waits = true
			task.defer(function()
				waits = false
				goByRoads()
			end)
		end
	end
	for folder in roads do
		folder.AttributeChanged:Connect(roadsChanged)
	end
	goByRoads()
	table.insert(T.on.meets, sayWhoCant) -- (once the car models are there)

	-------------------- Where cars may come in --------------------

	-- (where cars may come in: at the beginning of lanes that nothing leads to; and anywhere, but not in intersections and roundabouts)
	local starts, places = {}, {}
	for _, way in ways do
		for at = 0, if way.turn or rings[way.last.home] then -1 else way.length, 10 do
			table.insert(places, { way = way, at = at })
			if at == 0 and #way.froms == 0 then
				table.insert(starts, places[#places])
			end
		end
	end

	-- One of a list of places, the likelier the busier its road is; nil: they're all closed.
	local function pickPlace(list)
		if others == 0 then
			return list[math.random(math.max(#list, 1))]
		end
		local upTo = sums[list]
		if not upTo then
			upTo = {}
			for i, place in list do
				local road = onto[place.way]
				upTo[i] = (upTo[i - 1] or 0) + (if not road then 1 elseif road.closed then 0 else road.busy)
			end
			sums[list] = upTo
		end
		local at, low, high = math.random() * (upTo[#list] or 0), 1, #list
		while low < high do
			local middle = (low + high) // 2
			if upTo[middle] > at then
				high = middle
			else
				low = middle + 1
			end
		end
		return if (upTo[#list] or 0) > 0 then list[low] else nil
	end

	-- Whether a car of that kind may come in on a way: only buses come on bus lanes, and only now and then on others.
	local function fits(kind, way)
		return (kind.bus == way.bus or (kind.bus and math.random() < 0.3)) and (others == 0 or opens(kind, onto[way]))
	end

	-- Puts a car on a lane, its front `place` studs along it, unless it's too near to another, to a player or to where ways meet.
	local function put(kind, way, place)
		local car = {
			kind = kind, length = kind.length, size = kind.size, odo = place, reach = place, open = place, speed = 0, holds = {}, stood = 0,
			still = 0, asks = 0, heeds = T.now + 0.25, -- (heeds: till when it looks out for vehicles that aren't this script's: see Others)
		}
		T.nature(car)
		local at, _, fast = spotAt(way, place, car.rush)
		local leg = newLeg(car, way, 0)
		car.tail, car.head, car.back, car.fore, car.goal = leg, leg, leg, leg, leg
		join(leg)
		local _, gap = inFront(car)
		local room = math.min(way.length - place - LINE, gap - T.roomFor(car))
		for _, gate in way.gates do
			if gate.at[kind.size] and place - kind.length < gate.past[kind.size] + 2 then
				room = math.min(room, gate.at[kind.size] - place - LINE)
			end
		end
		car.speed = math.min(fast * car.scale, math.sqrt(2 * set.Braking * EASE * car.push * math.max(room, 0)))
		for on in way.comers do
			if on ~= leg and along(on) <= place and place - kind.length - along(on) < wished(on.car.speed, car.speed, on.car) then
				room = -1
			end
		end
		for _, walker in walkers do
			room = if (walker - at).Magnitude < 2 * kind.length then -1 else room
		end
		if T.othersAt and T.othersAt(way, place, kind.length) then
			room = -1
		end
		if room < 0 or place < kind.length then
			leave(leg)
		else
			table.insert(cars, car)
			return car
		end
		return nil
	end

	-------------------- Near players, and out of their sight --------------------

	-- Where players are, looked at four times a second: { player, at, near (how many cars are near it), none (till when none comes in for it, as
	-- there's no road near) }. One without a body for a while (till it's back) counts where it was.
	local folk, looked, beam = {}, -math.huge, RaycastParams.new()
	beam.FilterType = Enum.RaycastFilterType.Exclude
	local function lookAround()
		if T.now - looked < 0.25 then
			return
		end
		looked = T.now
		local before, unseen = {}, { T.holder, T.top }
		for _, one in folk do
			before[one.player] = one
		end
		table.clear(folk)
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local body = character and character.PrimaryPart
			local one = before[player] or { player = player, near = 0, none = 0 }
			if body then
				one.at, one.since = body.Position + Vector3.new(0, 2, 0), T.now
				table.insert(unseen, character)
			end
			if one.at and T.now - one.since < 20 then
				table.insert(folk, one)
			end
		end
		beam.FilterDescendantsInstances = unseen
	end
	local function nearest(at)
		local best = math.huge
		for _, one in folk do
			best = math.min(best, (one.at - at).Magnitude)
		end
		return best
	end
	-- Whether a player might see what's there: one that's near enough, with nothing in between.
	local function inSight(at)
		for _, one in folk do
			local to = at + Vector3.new(0, 3, 0) - one.at
			local far = to.Magnitude
			-- (from a little ahead of them: they may sit in a car)
			if far < 12 or (far < SEEN and not workspace:Raycast(one.at + to / far * 10, to * (1 - 10 / far), beam)) then
				return true
			end
		end
		return false
	end

	-- (the places by the square of SQUARE studs they're in: to find those near a player among a whole city's; made when they're first needed)
	local SQUARE = 100
	local squares = nil
	local function sortPlaces()
		local by = {}
		for _, place in if squares then {} else places do
			T.rest()
			place.spot = spotAt(place.way, place.at)
			local key = (place.spot.X // SQUARE) * 100003 + place.spot.Z // SQUARE
			by[key] = by[key] or {}
			table.insert(by[key], place)
		end
		squares = squares or by
	end

	-- How choosy it is about where a car comes in: 0: where no player would see it, or too far off to notice; 1: at least APART from every one of
	-- them; 2: where lanes begin, as cars do anyway; where none does, half as far off; 3: anywhere. It's less so while there's no such place, and
	-- tries again every now and then.
	local choosy, missed, eased = 0, 0, 0
	local function suits(place, near)
		local away = nearest(place.spot)
		local apart = if near then math.min(APART, near * 0.75) else APART
		if near and away > near then
			return false
		elseif choosy >= 2 then
			return choosy == 3 or #starts > 0 or away > apart / 2
		elseif near and away > near * 0.7 then
			-- (at the edge: only those that drive toward someone, or they'd be gone again at once)
			local on, toward = spotAt(place.way, place.at + 5) - place.spot, false
			for _, one in folk do
				toward = toward or ((one.at - place.spot).Magnitude <= near and on:Dot(one.at - place.spot) > 0)
			end
			if not toward then
				return false
			end
		end
		return away >= apart and (choosy == 1 or away > SEEN or not inSight(place.spot))
	end
	-- One to come in at, by the places players are at (near: no further than that from one of them; nil: anywhere).
	local function findPlace(near)
		local who = nil
		for _, one in if near then folk else {} do
			who = if one.none < T.now and (not who or one.near < who.near) then one else who
		end
		if near and not who then
			return nil
		end
		for try = 1, 8 do
			local place = nil
			if choosy >= 2 and #starts > 0 then
				place = pickPlace(starts)
			elseif near and try % 4 > 0 then
				-- (anywhere round them; every other time so far off that nobody would notice, if it's to be there)
				local inner = if choosy == 0 and near > SEEN and try % 2 == 1 then SEEN / near else 0
				local far, angle = near * math.sqrt(inner ^ 2 + (1 - inner ^ 2) * math.random()), 2 * math.pi * math.random()
				local x, z = who.at.X + far * math.cos(angle), who.at.Z + far * math.sin(angle)
				local list = squares[(x // SQUARE) * 100003 + z // SQUARE]
				place = if list then list[math.random(#list)] else nil
				local road = if place then onto[place.way] else nil
				if road and road.other then
					-- (as pickPlace has it: one on a busy road likelier than one on a quiet one)
					place = if road.closed or math.random() * 5 > road.busy then nil else place
				elseif others > 0 and place then
					place = if math.random() * 5 > 1 then nil else place
				end
			else
				place = pickPlace(places)
			end
			if place and suits(place, near) then
				missed = 0
				return place, who
			end
		end
		missed += 1
		if missed > (if choosy == 0 then 12 else 5) then
			missed = 0
			if choosy < 3 then
				choosy, eased = choosy + 1, T.now
			elseif who then
				who.none = T.now + 10
			end
		elseif choosy > 0 and T.now - eased > 15 then
			choosy, eased = choosy - 1, T.now
		end
		return nil
	end

	-- Brings in one more car, if there's room for it: where a lane begins, or anywhere (at first, and where none begins; and by the setting ComeIn).
	local function bring(anywhere)
		local near, eyes = if set.ComeIn == "Near Players" then set.NearPlayers else nil, set.ComeIn ~= "At Road Ends"
		if eyes then
			lookAround()
			eyes = near ~= nil or #folk > 0
		end
		if not eyes then
			local list = if anywhere or #starts == 0 or set.ComeIn == "Anywhere" then places else starts
			local place, kind = pickPlace(list), T.pickKind()
			if place and kind and fits(kind, place.way) then
				return put(kind, place.way, math.max(place.at, kind.length + 0.5))
			end
			return nil
		elseif #folk == 0 or not squares or (near and anywhere) then
			return nil -- (nobody's there; and at first, they come in one after another)
		end
		-- (several at once while many are missing: a player who has just come sees traffic soon)
		local car = nil
		for _ = 1, 1 + (set.MaxCars - T.counted()) // 25 do
			local place, who = findPlace(near)
			local kind = if place then T.pickKind() else nil
			if kind and fits(kind, place.way) then
				car = put(kind, place.way, math.max(place.at, kind.length + 0.5)) or car
				if who then
					who.near += 1
				end
			end
		end
		return car
	end

	-- Takes away the cars that have been too far from every player for 5 seconds, not before anybody's eyes if that can be helped; each is looked
	-- at twice a second. Where one player has hardly any car near, as they're all with others, some of those that nobody sees make room for it.
	local turn, due, counted = 0, 0, 0
	local function clearAway(dt)
		lookAround()
		due = math.min(due + #cars * dt * 2, #cars)
		while due >= 1 do
			due -= 1
			turn = turn % #cars + 1
			local car = cars[turn]
			local away = if car.at and not (car.route or car.keep or car.extra) then nearest(car.at) else 0
			if away <= set.NearPlayers * 1.25 then
				car.far = nil
			else
				car.far = car.far or T.now
				local long = T.now - car.far
				if long > 15 or (long > 5 and (away > SEEN or not inSight(car.at))) then
					T.remove(car, "Far")
					due = math.min(due, #cars)
				end
			end
		end
		if T.now - counted < 2 then
			return
		end
		counted = T.now
		local least, furthest, off = nil, nil, 250
		for _, one in folk do
			one.near = 0
			for _, car in cars do -- (not those of routes, nor a script's)
				one.near += if car.at and not car.extra and (car.at - one.at).Magnitude <= set.NearPlayers then 1 else 0
			end
			least = if one.none < T.now and (not least or one.near < least.near) then one else least
		end
		if least and #folk > 1 and T.counted() >= set.MaxCars and least.near < 0.3 * set.MaxCars / #folk then
			for _, car in cars do
				local away = if car.at and not (car.route or car.keep or car.extra) then nearest(car.at) else 0
				if away > off and (car.at - least.at).Magnitude > set.NearPlayers and not inSight(car.at) then
					furthest, off = car, away
				end
			end
			if furthest then
				T.remove(furthest, "Far")
			end
		end
	end

	-- (and those that are near somebody rather take ways that don't lead away from there: fewer have to go, and to come)
	local function stayNear(_, way)
		local after = way.nexts[1] or way
		return if #folk == 0 or nearest(after.at[#after.at]) <= set.NearPlayers then 1 else 0.15
	end

	local function goByComeIn(name)
		if name and name ~= "ComeIn" then
			return
		end
		choosy, missed, eased = 0, 0, T.now
		for what, fn in { tick = clearAway, share = stayNear } do
			local i, on = table.find(T.on[what], fn), set.ComeIn == "Near Players"
			if on and not i then
				table.insert(T.on[what], fn)
			elseif i and not on then
				table.remove(T.on[what], i)
			end
		end
		if name and set.ComeIn ~= "At Road Ends" then
			sortPlaces()
		end
	end
	goByComeIn()
	table.insert(T.on.changed, goByComeIn)
	table.insert(T.on.meets, function() -- (once it's known how fast each way is)
		if set.ComeIn ~= "At Road Ends" then
			sortPlaces()
		end
	end)

	T.put, T.bring, T.roadsChanged, T.reroute, T.opens = put, bring, roadsChanged, reroute, opens
	function T.roadInfo(way) -- (what's known of the road a way is on, or leads to; nil: it's on none)
		return onto[way]
	end
	function T.mayCome() -- (whether cars should have come in by now, for all the settings and the roads say)
		return set.ComeIn ~= "Near Players" and others == 0
	end
end
]==],
}
