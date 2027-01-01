--[[
	RunTrains: A part of the script that runs trains (see TrainScript, whose header says what the parts share), a ModuleScript in that named Trains: SOURCE is
	what it says.
]]

return {
	NAME = "Trains",
	SOURCE = [==[
--[[
	What your own scripts can do with the trains. On the server:

		local Trains = require(game.ServerScriptService.TrainDriver.Trains)

	(from a Script that isn't in an Actor). You can require it before the trains have started: the functions wait for them then (up to 10 seconds, after which
	they say so). `train` is always a train's number or its Model, as All, Spawn and the events give it: its Model while it's to be seen, else its number (a
	train that no player is near has no Model). Functions for one train return true, or false if it's gone by now. With a wrong argument they stop your
	script with an error that says what's expected. (A train may get another Model: as a player comes near again, or as it's turned round at the end of its line.
	The one you were given still says which train you mean.)

	TRAINS
		Trains.All() -> { train }                    every train there is
		Trains.Spawn({ Line, At }) -> train?         brings one in on a line (its name; none: any), as near to a place (a Vector3) as it may wait; it doesn't count in
		                                             the setting Trains. nil if there's no room now: what comes second then says why
		Trains.Remove(train)                         takes it away
		Trains.Stop(train, seconds)                  has it stop as soon as it can. Without seconds: until you call Go
		Trains.Go(train)                             has it drive on, from a station too
		Trains.SetSpeed(train, percent)              how fast it goes, in percent of what it would
		Trains.Horn(train)                           sounds its horn
		Trains.Doors(train, open)                    opens or shuts its doors, while it stands at a station
		Trains.Riders(train) -> { Player }           who rides in it
		Trains.CloseLine(name, closed)               true: no train comes in there any more, and those on it are taken away as they stand. false: it's open again
	EVENTS, such as Trains.Arrived:Connect(function(train, station) ... end)
		Added(train), Removed(train, why)            why: "Removed" (by you), "Fewer", "Line" (it's closed), "Stuck", "Broken"
		Arrived(train, station), Left(train, station)    station is a table: Name, Model, Line, Number (which stop of the line it is)
		Boarded(train, player), GotOff(train, player)
		Hit(train, what)                             a player it has hit, or the Model (or part) that was on its track
]]
local Trains = {}

local T = nil -- (what the parts of the script that runs the trains share, once it does)

local events = {}
for _, name in { "Added", "Removed", "Arrived", "Left", "Boarded", "GotOff", "Hit" } do
	events[name] = Instance.new("BindableEvent")
	Trains[name] = events[name].Event
end
-- (once this frame's driving is done, so that whatever a game does then can't come in between)
local function fire(name, ...)
	local event, given = events[name], table.pack(...)
	task.defer(function()
		event:Fire(table.unpack(given, 1, given.n))
	end)
end

-- (level 3: at the line of the game's script that called the function)
local function check(fine, name, expected, got)
	if not fine then
		error(string.format("Trains.%s: %s, not %s", name, expected, if got == nil then "nothing" else typeof(got) .. " " .. tostring(got)), 3)
	end
end
local function started(name)
	local since = os.clock()
	while not T do
		if os.clock() - since > 10 then
			error(string.format("Trains.%s: no trains have started. Is the script TrainDriver on, and are there train paths in the Workspace? (The Output says "
				.. "what's missing.)", name), 3)
		end
		task.wait()
	end
end
local known = setmetatable({}, { __mode = "k" }) -- (by each Model a script was given: its train)
local function shown(train)
	if train.model then
		known[train.model] = train
	end
	return train.model or train.number
end
-- The train that's meant; nil: it's gone.
local function trainOf(name, given)
	check(type(given) == "number" or (typeof(given) == "Instance" and given:IsA("Model")), name,
		"the first thing it's given should be a train (from Trains.All, Trains.Spawn or an event)", given)
	started(name)
	for _, train in T.trains do
		if train.number == given or (train.model ~= nil and train.model == given) or known[given] == train then
			return train
		end
	end
	return nil
end
local function linesOf(name, line)
	local list, names = {}, {}
	for _, one in T.lines do
		table.insert(names, one.name)
		if string.lower(one.name) == string.lower(line) then
			table.insert(list, one)
		end
	end
	check(#list > 0, name, "there's no line of that name (there are " .. table.concat(names, ", ") .. ")", line)
	return list
end

function Trains.All()
	started("All")
	local list = {}
	for _, train in T.trains do
		table.insert(list, shown(train))
	end
	return list
end
function Trains.Spawn(how)
	how = if how == nil then {} else how
	check(type(how) == "table", "Spawn", "it takes a table, as { Line = \"Line 1\" }", how)
	check(how.Line == nil or type(how.Line) == "string", "Spawn", "Line should be a line's name", how.Line)
	check(how.At == nil or typeof(how.At) == "Vector3", "Spawn", "At should be a Vector3 (a place by the track)", how.At)
	started("Spawn")
	local piece, s = nil, nil
	if how.At then
		piece, s = T.nearest(how.At, 200)
	end
	local why = "there's no line there"
	for _, line in if how.Line then linesOf("Spawn", how.Line) else T.lines do
		local at = nil
		for _, leg in if piece then line.legs else {} do
			at = at or (if leg.piece == piece then leg.from + (if leg.way > 0 then s else piece.length - s) else nil)
		end
		if at or not how.At then
			local train, no = T.bring(line, { at = at, extra = true })
			if train then
				return shown(train)
			end
			why = no
		end
	end
	return nil, why
end
function Trains.Remove(given)
	local train = trainOf("Remove", given)
	if train then
		T.remove(train, "Removed")
	end
	return train ~= nil
end
function Trains.Stop(given, seconds)
	check(seconds == nil or (type(seconds) == "number" and seconds >= 0), "Stop", "the second thing it's given should be how many seconds (or nothing: till Trains.Go)", seconds)
	local train = trainOf("Stop", given)
	if train then
		train.hold = T.now + (seconds or math.huge)
	end
	return train ~= nil
end
function Trains.Go(given)
	local train = trainOf("Go", given)
	if train then
		train.hold = nil
		if train.stand then
			train.stand.till = T.now
		end
	end
	return train ~= nil
end
function Trains.SetSpeed(given, percent)
	check(type(percent) == "number" and percent >= 1, "SetSpeed", "the second thing it's given should be a number of percent, 1 or more (100: as fast as it would)", percent)
	local train = trainOf("SetSpeed", given)
	if train then
		train.percent = math.min(percent, 500)
	end
	return train ~= nil
end
function Trains.Horn(given)
	local train = trainOf("Horn", given)
	if train then
		T.tell("horn", train, "Script")
	end
	return train ~= nil
end
function Trains.Doors(given, open)
	check(type(open) == "boolean", "Doors", "the second thing it's given should be true or false", open)
	local train = trainOf("Doors", given)
	if train and train.stand and train.stand.one and not train.stand.shuts and (train.doors ~= nil) ~= open then
		train.stand.opened = open
		train.doors = if open then train.stand.one.side else nil
		T.tell("doors", train, train.stand.one.side, open)
		return true
	end
	return false
end
function Trains.Riders(given)
	local train = trainOf("Riders", given)
	return if train then T.riders(train) else {}
end
function Trains.CloseLine(name, closed)
	check(type(name) == "string", "CloseLine", "the first thing it's given should be a line's name", name)
	check(type(closed) == "boolean", "CloseLine", "the second thing it's given should be true (closed) or false (open)", closed)
	started("CloseLine")
	for _, line in linesOf("CloseLine", name) do
		line.closed = closed
	end
end

-- (called by the script that runs the trains as it starts)
function Trains.Start(new)
	T = new
	local on = new.on
	table.insert(on.made, function(train)
		fire("Added", shown(train))
	end)
	table.insert(on.gone, function(train, why)
		fire("Removed", shown(train), why)
	end)
	table.insert(on.hit, function(train, what)
		fire("Hit", shown(train), what)
	end)
	for what, name in { arrived = "Arrived", left = "Left" } do
		table.insert(on[what], function(train, stop)
			local number = 0
			for i, one in train.line.stops do
				number = if one.stop == stop and (number == 0 or one == train.served) then i else number
			end
			fire(name, shown(train), { Name = stop.name, Model = stop.model, Line = train.line.name, Number = number })
		end)
	end
	-- (who rides in which, looked at twice a second)
	local riding, due = {}, 0
	table.insert(on.tick, function()
		if T.now < due then
			return
		end
		due = T.now + 0.5
		local now = {}
		for _, train in T.trains do
			for _, player in if train.model then T.riders(train) else {} do
				now[player] = train
			end
		end
		for player, train in riding do
			if now[player] ~= train then
				fire("GotOff", shown(train), player)
			end
		end
		for player, train in now do
			if riding[player] ~= train then
				fire("Boarded", shown(train), player)
			end
		end
		riding = now
	end)
end

return Trains
]==],
}
