--[[
	DriverTraffic: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Traffic: SOURCE is what it says.
]]

return {
	NAME = "Traffic",
	SOURCE = [==[
--[[
	What your own scripts can do with the AI traffic. On the server:

		local Traffic = require(game.ServerScriptService.TrafficDriver.Traffic)

	(from a Script that isn't in an Actor). You can require it before the traffic has started: the functions wait for it then (up to 10 seconds,
	after which they say so). `model` is always a car's Model, as Cars, Spawn and the events give it. Functions for one car return true, or false
	if it's gone by now. With a wrong argument they stop your script with an error that says what's expected.

	CARS
		Traffic.Cars() -> { Model }             every AI car there is
		Traffic.Spawn(how) -> Model?            brings in a car that doesn't count in MaxCars. how is a table with any of these: Model (a car model's
		                                        name), Road (a road's name: somewhere on it), At (a Vector3: on the lane nearest to it), To (a
		                                        Vector3: where it drives), Route (a route's name: it joins its vehicles). nil if there's no room now:
		                                        what comes second then says why
		Traffic.Remove(model)                   takes it away
		Traffic.GoTo(model, place) -> boolean   has it drive to a place (a Vector3), the quickest way. There it stands for 5 seconds and drives on,
		                                        unless you Stop it or send it on by then. false: no way leads there from where it is
		Traffic.Stop(model, seconds)            has it stop as soon as it can, but not in an intersection. Without seconds: until you call Go
		Traffic.Go(model)                       has it drive on, also from a bus stop
		Traffic.SetSpeed(model, percent)        how fast it drives, in percent of what it would
		Traffic.SetSiren(model, on)             turns its siren on (true) or off (false), whatever kind of car it is: the others make way for it then
		                                        (with the setting Sirens on). "Lights": only its lights
		Traffic.Call(model, place, seconds) -> boolean    calls it to a place (a Vector3; nil: anywhere): it turns its siren on, drives there, stands there
		                                        for so long with its lights on (nil: as long as usual, if others can get by there), and drives on. false, and
		                                        why, if it can't: no way leads there, or the setting Calls is "Never"
		Traffic.EndCall(model)                  ends that: it drives on as any other car does
		Traffic.Siren(model) -> string?         "Siren", "Lights" (without a siren) or nil: of an AI car, or of a player's vehicle

	ROADS AND LIGHTS
		Traffic.CloseRoad(name, closed)         true: nobody drives into the road any more, those on it drive out. false: it's open again
		Traffic.SetBusy(name, percent)          how much traffic a road has (100: as the others)
		Traffic.SetLight(place, color)          the stop lines within 15 studs of a place: "Red", "Green", or nil: cars go by signs and lines there. (Road
		                                        Builder's own traffic lights set theirs themselves, again and again.)
		Traffic.Lane(place) -> { Road, Position, Direction, SpeedLimit }?    the lane nearest to a place; nil if there's none within 100 studs

	EVENTS, such as Traffic.CarAdded:Connect(function(model) ... end)
		CarAdded(model)            a car has come
		CarRemoved(model, why)     one is gone: "End" (of its road), "Stuck", "Fewer" (cars than there were), "Removed" (by you), "Crashed", ... Its model
		                           has been taken out of the game by then, but you can still read its name and attributes
		Arrived(model, place)      it's where GoTo sent it
		CallStarted(model, place)  an emergency vehicle has turned its siren on and drives there (nil: nowhere in particular)
		CallEnded(model, place, why)    that's over: "Arrived", "Given Up" (it didn't get there in time), "Stopped" (by a script) or "Gone"
		StoppedAt(model, stop)     it stands at a stop of its route. stop is a table: Route (its name), Number, Name, Position, Model (the bus stop, if it's one)
		LeftStop(model, stop)      it drives on from there
		Crashed(model, by)         something has hit it (by: what, if that's known). Needs the setting Stop After A Crash
]]
local Traffic = {}

local T = nil -- (what the parts of the driving script share, once it drives)
local known = setmetatable({}, { __mode = "k" }) -- (the models of all cars there have been)

local events = {}
for _, name in { "CarAdded", "CarRemoved", "Arrived", "StoppedAt", "LeftStop", "Crashed", "CallStarted", "CallEnded" } do
	events[name] = Instance.new("BindableEvent")
	Traffic[name] = events[name].Event
end
-- (once this frame's driving is done, so that whatever a game does then can't come in between)
local function fire(name, ...)
	local event, given = events[name], table.pack(...)
	task.defer(function()
		event:Fire(table.unpack(given, 1, given.n))
	end)
end

-------------------- What the functions are given --------------------

local function shown(value)
	return if value == nil then "nothing"
		elseif typeof(value) == "Instance" then "the " .. value.ClassName .. " " .. value.Name
		elseif type(value) == "string" then '"' .. value .. '"'
		elseif type(value) == "number" or type(value) == "boolean" then tostring(value)
		else "a " .. typeof(value)
end
-- (level 3: at the line of the game's script that called the function)
local function check(fine, name, expected, got)
	if not fine then
		error(string.format("Traffic.%s: %s, not %s", name, expected, shown(got)), 3)
	end
end
local function isNumber(value, least)
	return type(value) == "number" and value == value and value >= least and value < math.huge
end
local function isModel(value)
	return typeof(value) == "Instance" and value:IsA("Model")
end
local CAR = "the first thing it's given should be the Model of an AI car (from Traffic.Cars, Traffic.Spawn or an event)"

-- Waits till the driving script has started.
local function started(name)
	local since = os.clock()
	while not T do
		if os.clock() - since > 10 then
			error(string.format("Traffic.%s: the traffic hasn't started. Is the script TrafficDriver on, and are there traffic nodes on your roads? (The Output "
				.. "says what's missing.)", name), 3)
		end
		task.wait()
	end
	return T
end
-- The car a model is of; nil: it's gone.
local function carOf(name, model)
	check(isModel(model), name, CAR, model)
	started(name)
	for _, car in T.cars do
		if car.model == model then
			return car
		end
	end
	check(known[model], name, CAR, model)
	return nil
end
-- The folders of the roads of a name (split roads: more than one).
local function roadsOf(name, road)
	check(type(road) == "string", name, "the first thing it's given should be a road's name (as its folder among the traffic nodes has it)", road)
	started(name)
	local list, names, seen = {}, {}, {}
	for _, way in T.ways do
		local d = T.roadOf(way)
		if d and not seen[d] then
			seen[d] = true
			table.insert(names, d.Name)
			if string.lower(d.Name) == string.lower(road) then
				table.insert(list, d)
			end
		end
	end
	table.sort(names)
	check(#list > 0, name, "there's no road of that name (there are " .. table.concat(names, ", ", 1, math.min(#names, 12))
		.. (if #names > 12 then ", ..." else "") .. ")", road)
	return list
end

-------------------- Cars --------------------

function Traffic.Cars()
	started("Cars")
	local list = {}
	for _, car in T.cars do
		if car.model then
			table.insert(list, car.model)
		end
	end
	return list
end

-- The lanes near a place, the nearest first, `most` of them at most: { way, s, off }.
local function lanesAt(place, most)
	local _, _, off = T.wayAt(place)
	local list = if off then T.lanesBy(place, off + 40) else {}
	table.sort(list, function(a, b)
		return a.off < b.off
	end)
	for i = #list, most + 1, -1 do
		list[i] = nil
	end
	return list
end

local GIVEN = { Model = "string", Road = "string", Route = "string", At = "Vector3", To = "Vector3" }
function Traffic.Spawn(how)
	how = if how == nil then {} else how
	check(type(how) == "table", "Spawn", "it takes a table, as { Model = \"City Bus\", At = Vector3.new(0, 0, 0) }", how)
	for key, value in how do
		check(GIVEN[key], "Spawn", "its table may have Model, Road, At, To and Route", key)
		check(typeof(value) == GIVEN[key], "Spawn", key .. " should be a " .. GIVEN[key], value)
	end
	started("Spawn")
	local kinds, names = {}, {}
	for _, kind in T.kinds do
		table.insert(names, kind.model.Name)
		if if how.Model then string.lower(kind.model.Name) == string.lower(how.Model) else kind.share ~= 0 then
			table.insert(kinds, kind)
		end
	end
	check(#kinds > 0 or not how.Model, "Spawn", "there's no car model of that name (there are " .. table.concat(names, ", ") .. ")", how.Model)
	if how.Route then
		local route, all = nil, {}
		for _, other in T.routes or {} do
			table.insert(all, other.name)
			route = if other.name == how.Route then other else route
		end
		check(route, "Spawn", "there's no route of that name (there are " .. (if #all > 0 then table.concat(all, ", ") else "none") .. ")", how.Route)
		local car = if T.set.Enabled then T.addTo(route, if how.Model then kinds else nil) else nil
		if car then
			T.mount(car)
		end
		return if car then car.model else nil, if car then nil else "there's no room on the route now"
	end
	local roads, places = if how.Road then roadsOf("Spawn", how.Road) else nil, {}
	if not T.set.Enabled or #kinds == 0 then
		return nil, if #kinds == 0 then "there are no car models" else "the traffic is turned off (Enabled)"
	elseif how.At then
		-- (right there, or as near to it on that lane as there's room)
		for _, lane in lanesAt(how.At, 8) do
			for try = 0, if lane.off < 100 then 40 else -1 do
				local s = lane.s + (if try % 2 == 1 then 1 else -1) * math.ceil(try / 2) * 5
				if s >= 0 and s <= lane.way.length then
					table.insert(places, { lane.way, s })
				end
			end
		end
	else
		local lanes = {}
		for _, way in T.ways do
			if not way.turn and not T.rings[way.last.home] and (not roads or table.find(roads, T.roadOf(way))) then
				table.insert(lanes, way)
			end
		end
		for _ = 1, if #lanes > 0 then 60 else 0 do
			local way = lanes[math.random(#lanes)]
			table.insert(places, { way, math.random() * way.length })
		end
	end
	if #places == 0 then
		return nil, "there's no lane there"
	end
	local goals = if how.To then lanesAt(how.To, 4) else nil
	local why = nil
	for _, place in places do
		local kind, way = kinds[math.random(#kinds)], place[1]
		local goal = nil
		for _, lane in goals or {} do
			goal = goal or (if T.path(way, lane.way, kind) then lane else nil)
		end
		if goals and not goal then
			why = why or "no way leads from there to where it's to go"
		elseif way.bus and not kind.bus then
			why = why or "only buses drive on that lane"
		else
			why = "there's no room there now"
			local car = T.put(kind, way, math.max(place[2], kind.length + 0.5))
			if car then
				car.extra = true
				T.mount(car)
				if goal then
					T.goTo(car, goal.way, goal.s, how.To)
				end
				return car.model
			end
		end
	end
	return nil, why
end

function Traffic.Remove(model)
	local car = carOf("Remove", model)
	if car then
		T.remove(car, "Removed")
	end
	return car ~= nil
end

function Traffic.GoTo(model, place)
	check(isModel(model), "GoTo", CAR, model)
	check(typeof(place) == "Vector3", "GoTo", "the second thing it's given should be a Vector3 (where to)", place)
	local car = carOf("GoTo", model)
	for _, lane in if car then lanesAt(place, 6) else {} do
		if T.goTo(car, lane.way, lane.s, place) then
			return true
		end
	end
	return false
end

function Traffic.Stop(model, seconds)
	check(isModel(model), "Stop", CAR, model)
	check(seconds == nil or isNumber(seconds, 0), "Stop", "the second thing it's given should be how many seconds (or nothing: till Traffic.Go)", seconds)
	local car = carOf("Stop", model)
	if car then
		T.hold(car, seconds)
	end
	return car ~= nil
end

function Traffic.Go(model)
	local car = carOf("Go", model)
	if car then
		T.release(car)
	end
	return car ~= nil
end

function Traffic.SetSpeed(model, percent)
	check(isModel(model), "SetSpeed", CAR, model)
	check(isNumber(percent, 1), "SetSpeed", "the second thing it's given should be a number of percent, 1 or more (100: as fast as it would)", percent)
	local car = carOf("SetSpeed", model)
	if car then
		T.pace(car, math.min(percent, 500))
	end
	return car ~= nil
end

function Traffic.SetSiren(model, on)
	check(isModel(model), "SetSiren", CAR, model)
	check(type(on) == "boolean" or on == "Lights", "SetSiren", "the second thing it's given should be true, false or \"Lights\"", on)
	local car = carOf("SetSiren", model)
	if car then
		model:SetAttribute("Siren", on)
	end
	return car ~= nil
end

function Traffic.Call(model, place, seconds)
	check(isModel(model), "Call", CAR, model)
	check(place == nil or typeof(place) == "Vector3", "Call", "the second thing it's given should be a Vector3 (where to), or nothing: anywhere", place)
	check(seconds == nil or isNumber(seconds, 0), "Call", "the third thing it's given should be how many seconds it stands there (or nothing: as long as usual)", seconds)
	local car = carOf("Call", model)
	if not car or not T.callCar then
		return false, "it's gone"
	end
	return T.callCar(car, if place then lanesAt(place, 6) else nil, place, seconds)
end

function Traffic.EndCall(model)
	check(isModel(model), "EndCall", CAR, model)
	local car = carOf("EndCall", model)
	if car and T.endCall then
		T.endCall(car)
	end
	return car ~= nil
end

function Traffic.Siren(model)
	check(isModel(model), "Siren", "it takes the Model of an AI car, or of a player's vehicle", model)
	started("Siren")
	if known[model] then
		local says = model:GetAttribute("Siren")
		return if says == true then "Siren" elseif says == "Lights" then "Lights" else nil
	end
	local its = if T.playerSirens then T.playerSirens()[model] else nil
	return its and its.state
end

-------------------- Roads and lights --------------------

function Traffic.CloseRoad(name, closed)
	check(type(name) ~= "string" or type(closed) == "boolean", "CloseRoad", "the second thing it's given should be true (closed) or false (open)", closed)
	for _, road in roadsOf("CloseRoad", name) do
		road:SetAttribute("Closed", if closed then true else nil)
	end
end

function Traffic.SetBusy(name, percent)
	check(type(name) ~= "string" or isNumber(percent, 0), "SetBusy",
		"the second thing it's given should be a number of percent, 0 or more (100: as the others)", percent)
	for _, road in roadsOf("SetBusy", name) do
		road:SetAttribute("Busy", if percent ~= 100 then percent else nil)
	end
end

function Traffic.SetLight(place, color)
	check(typeof(place) == "Vector3", "SetLight", "the first thing it's given should be a Vector3 (by the stop line)", place)
	check(color == nil or color == "Red" or color == "Green", "SetLight", "the second thing it's given should be \"Red\", \"Green\" or nil", color)
	started("SetLight")
	local found = 0
	for _, node in T.nodes do
		local away = node.at - place
		if node.kind == "Stop" and Vector3.new(away.X, 0, away.Z).Magnitude <= 15 and math.abs(away.Y) < 12 then
			node.inst:SetAttribute("Stop", if color == "Red" then true elseif color == "Green" then false else nil)
			found += 1
		end
	end
	check(found > 0, "SetLight", "there should be a stop line within 15 studs of the place it's given (the last traffic node before an intersection)", place)
end

function Traffic.Lane(place)
	check(typeof(place) == "Vector3", "Lane", "it takes a Vector3 (a place)", place)
	started("Lane")
	local way, s, off = T.wayAt(place)
	if not way or off > 100 then
		return nil
	end
	local at, i = T.spotAt(way, s), 1
	while i < #way.far and way.far[i] < s do
		i += 1
	end
	local ahead, road = T.spotAt(way, math.min(s + 0.5, way.length)) - T.spotAt(way, math.max(s - 0.5, 0)), T.roadOf(way)
	return { Road = if road then road.Name else "", Position = at, Direction = ahead.Unit, SpeedLimit = way.limit[i] }
end

-- (called by the driving script as it starts)
function Traffic.Start(new)
	T = nil
	local waiting = true
	table.insert(new.on.tick, function() -- (its first cars are there now)
		if waiting then
			T, waiting = new, false
		end
	end)
	table.insert(new.on.made, function(car)
		known[car.model] = true
		fire("CarAdded", car.model)
	end)
	table.insert(new.on.gone, function(car, why)
		if car.model then
			fire("CarRemoved", car.model, why)
		end
	end)
	local function told(what, fn) -- (by the parts that tell of it, if they're there)
		if new.on[what] then
			table.insert(new.on[what], fn)
		end
	end
	local function stopOf(stop, car)
		return { Route = car.route and car.route.name or car.lastRoute, Number = stop.number, Name = stop.name, Position = stop.place, Model = stop.model }
	end
	told("arrived", function(car, place)
		fire("Arrived", car.model, place)
	end)
	told("stopped", function(car, stop)
		car.lastRoute = car.route.name
		fire("StoppedAt", car.model, stopOf(stop, car))
	end)
	told("left", function(car, stop)
		fire("LeftStop", car.model, stopOf(stop, car))
	end)
	told("called", function(car, place)
		fire("CallStarted", car.model, place)
	end)
	told("callEnded", function(car, place, why)
		fire("CallEnded", car.model, place, why)
	end)
	told("crashed", function(car, by)
		fire("Crashed", car.model, by)
	end)
end

return Traffic
]==],
}
