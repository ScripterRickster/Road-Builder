--[[
	TrainScript: The script that runs trains and trams on the tracks in a game (AI Trains tab): SOURCE is what it says, PARTS the ModuleScripts in it,
	each { NAME, SOURCE } (the Run... files); find() is the one in the place, add(set) puts one in ServerScriptService with its settings as attributes,
	and the players' part of it (RiderScript) with it, remove() takes both away. Studio asks before it lets a plugin write scripts (Script Injection);
	without that, add says so. None of them records an undo step: whoever calls them does. Nothing of it is in a place until Run Trains is pressed.

	WHAT ITS PARTS SHARE is one table, T: each part is a function of it, started once, in the order of PARTS. Studs, seconds, studs a second. In
	brackets: the part that makes a thing; nobody else changes it. (The design: files\v2_trains_spec.md, sections 5 to 9.)

	T.set            the script's attributes (Config.TRAINS.DRIVER says which), and Enabled, ShowWithin (how near a player has to be for a train to have
	                 its cars; 0: it always has them)
	T.now            how long the trains have run
	T.say(text)      in the Output, each thing once; T.rest(): in long work, lets a frame go by when it's time; T.tell(what, ...): calls all in T.on[what]
	T.on             what the parts are told and asked: lists of functions, each part puts its own in
	  tick(dt)                 every frame, before the trains move
	  limit(train, far)        -> how many studs on its front may go at the most; nil: as far as it likes. far: how far it looks. The least counts; it's asked
	                           every LOOK seconds, and every frame while it brakes for it (Crossings: gates; Street: lights, what's on the track)
	  want(train, speed)       -> how fast it may go, of what it would
	  made(train), gone(train, why), shown(train, yes)    why: "Removed", "Stuck", "Fewer", "Line" (it's closed), "Broken"
	  moved(train, dt)         it's where it is in this frame
	  arrived(train, stop), left(train, stop)
	  doors(train, side, open) side: "Left", "Right", "Both", for who looks the way it goes
	  horn(train, why)         it's to sound its horn: "Crossing" (a level crossing comes), "Script", or what whoever tells it says
	  turned(train)            it goes back the way it came: its cars are in the other order now, each the other way round (front, rear, turned); or it has been
	                           turned round itself, its first car still the first: it's put in the place anew then
	  fade(train, gone)        a tram goes over to its line's other track, or a train is turned round: it's to fade out (half a second); then, there, to be seen again
	  hit(train, what)         it has hit a player, or a vehicle or whatever else lay on its track (its Model, or the part)
	  changed(name)            a setting has changed

	T.top, T.pieces  [Tracks] the paths' folder, and the pieces of track by id, as TrainPaths laid them down (its header says what they are): { id, inst,
	                 kind ("Rail", "Tram"), way (1, -1, 0), width, gauge, owner, track, length, at, up, far (its points: where, which way is up, how far
	                 along), speed (for each: how fast a train may be, by the bend there and to slow down in time for those after it, whichever way it
	                 goes: { [1], [-1] }), fast (for each: by the bend there alone), crossings ({ s, model }: level crossings), nexts, befores (what goes on from its finish, and its start: { piece, way }; way 1: along that one, -1: back),
	                 stops ({ id, name, from, to, sides, floor, piece, model }), with ({ piece, from, to, first, last }: from first to last of that piece
	                 nobody may be while somebody is here from `from` to `to`) }
	T.spot(piece, s) [Tracks] -> where it is s studs along, which way it goes on there, which way is up
	T.nearest(at, most)      [Tracks] -> piece, s, off: the track nearest to a place, no more than `most` off; nil: none

	T.lines          [Lines] as TrainLines in the plugin has found and kept them; nothing is looked for in a game. { name, inst (its Configuration; nil: one of the
	                 whole network's), kind, loop (it goes round), legs ({ piece, way }: once round, or there and back: see RunLines), length, turns, turning,
	                 jumps (where it turns, or a tram goes over to the other track), free, halts, stops ({ stop, at (how far along the legs its middle is), side (nil:
	                 no platform there), mark (where a train's front stands) }), places (see Rules), most (how many trains it has room for), trains,
	                 model, cars, long (how long its trains are), speed, dwell, closed, shares (it shares track with another), running ({ train }) }
	T.trains         [Lines] every train there is
	T.bring(line, how)       [Lines] -> train, or nil and why not. how (optional): { model, cars, at (how far along the line), extra }
	T.remove(train, why)     [Lines]

	A train:         { number, line, kind (one of T.kinds), cars, length, legs ({ piece, way, from, to }: those it's on and those it has taken, from its rear
	                 on; from, to: its odo where that begins and ends), at (how far along the line's legs its front is), odo (how far its front has come),
	                 clear (as far as it may come: the track is its own up to there), speed, state ("Driving", "At Station", "Waiting", "Turning"), stop
	                 (the stop it stands at, or is to stop at next), stand (while it stands there: { one, since, till, shuts }), doors (which are open), since (when it last moved), waits (why it does: text), extra (a game's script
	                 brought it), hold (till when it stands as a script told it), percent, model (its Model; nil: it isn't shown), gone }
	A car:           { kind (which model), length, front, rear (how far behind its front end its two bogies are), turned (it runs tail first), model, box }.
	                 Between one car and the next there are T.COUPLING studs

	T.mayGo(train)   [Rules] takes the track up to the next place where it can wait, if all of that is free: longer legs, a larger clear. -> whether it did
	T.giveBack(train)        [Rules] what its last car is off is free again
	T.taken(piece, from, to, but)    [Rules] -> the train that has some of that, or true: something that isn't ours is on it; nil: it's free
	T.block(piece, from, to, who)    [Rules] for a second that's taken by who (Street says so of trains that aren't ours, and of what's left on the track)

	T.placesOn, T.markOf, T.isFree, T.put, T.turn, T.jump, T.group    [Rules] for Lines and Stations alone: where trains can wait on a line; where one stands at
	                 a stop; whether one could come in at a place; putting one there, turning it back (about: the train itself turned round), having it go over to the
	                 other track; which lines share track

	T.drive(train, dt)       [Motion] drives it on. -> why it's to be taken away; nil: it isn't
	T.legAt(train, odo)      [Motion] -> the leg that's at that odo, and how far along its piece
	T.due(train, piece, s)   [Motion] -> in how many seconds its front is there as it goes now, stops on the way with it; 0: it's on it; nil: it doesn't come
	T.toStop(train)          [Stations] -> how many studs on it has to stand (its next station, the end of the line); nil: nowhere

	T.kinds          [Bodies] the trains' models by name: { name, tram, width, high, oneWay (as its attribute says; nil: it has none), stops (false: it stops
	                 nowhere), front, middle, rear: each { name, model, length, front, rear, doors, seats, floor, ends (what of a front is at each of its ends) } }
	T.makeUp(kind, count)    [Bodies] -> its cars, and how long they are
	T.oneEnded(train)        [Bodies] -> whether it has its front at one end only; T.turnsRound(train) [Stations]: and is to be turned round where it stands now, at the
	                 end of the track (Lines has one that's brought in there turned round already)
	T.show(train, yes, again)    [Bodies] puts its cars in the place, or takes them out (again: they were there just now)
	T.place(train)           [Bodies] puts them where they are now
	T.riders(train, all)     [Bodies] -> { Player } (all: those on its roof and between its cars, too)
	What's in the place then: a Folder (set.TrainsFolder) with the attribute RoadBuilderTrainCars; in that a Model for each train, attributes Line, Speed,
	State, Next, Doors; in that a Model for each car, its PrimaryPart a Part CarBox as big as the car, with two Attachments, Front and Rear, where
	its bogies stand: in the middle between the rails, at the rails' tops. The tests watch the trains by those alone (tests\lib\TrainSim.luau).
]]

local Config = require(script.Parent.Config)
local RiderScript = require(script.Parent.RiderScript)

local TRAINS = Config.TRAINS

local TrainScript: any = {}

TrainScript.PARTS = {
	require(script.Parent.RunTracks), require(script.Parent.RunLines), require(script.Parent.RunRules), require(script.Parent.RunMotion),
	require(script.Parent.RunStations), require(script.Parent.RunBodies), require(script.Parent.RunLook), require(script.Parent.RunCrossings),
	require(script.Parent.RunStreet), require(script.Parent.RunTrains),
} :: { any }

TrainScript.SOURCE = [==[
--[[
	Runs trains and trams on the tracks you built. Road Builder put it here (Rail > AI Trains); it starts with the game.

	THE TRACKS are read from Workspace > TrainPaths, which Road Builder makes (Run Trains) and keeps up to date as you build. THE TRAINS are made of
	the Models in ServerStorage > TrainModels, and are in Workspace > AITrains while the game runs: each a Model whose attributes Line, Speed (studs a
	second), State ("Driving", "At Station", "Waiting", "Turning"), Next (the next station's name) and Doors say what it's doing. LINES you've made
	are in Workspace > TrainLines.

	THE SETTINGS are this script's attributes (at the bottom of the Properties window). Change them in Studio, or from another script while the game
	runs:
		Enabled          false takes all trains away, true brings them back
		Run              "Whole Network": lines over all the tracks, as Road Builder found them; "Lines You Made": only those
		Model, TramModel which train runs, and which tram on tram lines, by the name of its Model
		Trains           how many at once; 0: one for every line. Never more than there's room for
		Cars             how many cars each has; 0: as many as fit the shortest platform on its line
		Speed, TramSpeed how fast they go at the most
		StopAtStations   whether they stop at stations, Dwell: for how many seconds, Doors: whether their doors open there
		EndOfLine        what a train does at the end of its line whose front is at one end only (a steam train, say): "Turn Round": it fades out and in again the
		                 other way round, so that it never drives backwards (somebody stays in it: then it does, till the next end); "Drive Back": it goes back
		                 tail first. Trains with a cab at both ends just go back. A train's own attribute OneWay (true, false) says which it is
		Ride             whether players can ride along
		StopForThings    whether they brake for players and vehicles on the track (they still can't stop at once)
		Hits             what happens to a player one hits: "Pushed Aside" or "Die"
		Lights           "Off", "At Night" or "Always"
		Horn             "Never", "At Crossings" or "At Crossings And Stations" (HornSound, RunningSound, DoorSound: ids of sounds; "": silent)
		MoveBy           "Physics": forces pull the cars along, which looks smoothest to players; "Anchored": they're put in place every frame
		ShowWithin       how near to a player a train has its cars, in studs (0: always). Further off it runs on all the same, unseen
		TrainsFolder, ModelsFolder    what those folders are called

	YOUR OWN TRAINS go on as they are: this script never touches them. Give each of their cars the tag "Train" (as for signals and crossings), and
	these trains keep off the track they're on. YOUR OWN SCRIPTS can bring in trains, stop them and be told what they do: the ModuleScript named
	Trains in here says how.
]]

local Players, RunService = game:GetService("Players"), game:GetService("RunService")

-- What all parts of this script share (see its modules). First, more to change, that's no attribute. Studs, seconds, studs a second.
local T = {
	SIDEWAYS = 7, -- how hard a bend may push a train sideways (every second): less, and bends are taken slower
	BANKED = 1.25, -- how many times as fast where the track is banked
	GAIN = 5, -- how briskly they speed up,
	EASE = 8, -- how hard they brake for what they see coming, and
	BRAKE = 16, -- at the most
	ROOM = 10, -- how much longer than a train a place has to be for it to wait there
	APART = 100, -- how far apart trains keep on tracks with one way and no signals, besides their length
	BUFFER = 3, -- how far before the end of the track they stop
	BEFORE = 10, -- how far before a level crossing whose gates aren't down
	GATES = 10, -- how many seconds before a train comes the gates are closed
	STUCK = 90, -- how long nothing may move before a train that nobody rides or sees is brought in elsewhere
	LOOK = 0.25, -- how often each looks what's ahead
	COUPLING = 2, -- how far apart a train's cars are
	now = 0,
	trains = {}, lines = {}, pieces = {}, kinds = {},
	on = {
		tick = {}, limit = {}, want = {}, made = {}, gone = {}, shown = {}, moved = {}, arrived = {}, left = {}, doors = {}, changed = {}, horn = {}, turned = {}, fade = {},
		hit = {},
	},
}

local set = {
	Enabled = true, Run = "Whole Network", Model = "Commuter Train", TramModel = "Tram", Trains = 0, Cars = 0, Speed = 70, TramSpeed = 40,
	StopAtStations = true, Dwell = 12, Doors = true, EndOfLine = "Turn Round", Ride = true, StopForThings = true, Hits = "Pushed Aside", Lights = "Always",
	Horn = "At Crossings",
	HornSound = "", RunningSound = "", DoorSound = "", MoveBy = "Physics", ShowWithin = 1200, TrainsFolder = "AITrains", ModelsFolder = "TrainModels",
}
local LEAST = { Trains = 0, Cars = 0, Speed = 1, TramSpeed = 1, Dwell = 0, ShowWithin = 0 }
local function readSettings()
	for name, value in set do
		local given = script:GetAttribute(name)
		if type(given) == type(value) and given == given then
			set[name] = if LEAST[name] then math.clamp(given, LEAST[name], 100000) else given
		end
	end
	set.Trains, set.Cars = math.floor(set.Trains), math.floor(set.Cars)
end

local said = {}
local function say(text) -- (each thing once)
	if not said[text] then
		said[text] = true
		warn("AI Trains: " .. text .. (if string.find(text, "Road Builder", 1, true) then "" else " (Road Builder: Rail > AI Trains)"))
	end
end

local rested = os.clock()
local function rest() -- (work that takes long is spread over several frames, so that it doesn't hold up the game)
	if os.clock() - rested > 0.02 then
		task.wait()
		rested = os.clock()
	end
end

T.set, T.say, T.rest = set, say, rest
-- (trouble in one part doesn't stop the others)
function T.tell(what, ...)
	for _, fn in T.on[what] do
		local ok, err = pcall(fn, ...)
		if not ok then
			say("something went wrong with what's done at \"" .. what .. "\": " .. tostring(err))
		end
	end
end

readSettings()
for _, name in { "Tracks", "Lines", "Rules", "Motion", "Stations", "Bodies" } do
	if require(script:WaitForChild(name))(T) == false then
		return -- (no trains can run: it has said why)
	end
end
for _, name in { "Look", "Crossings", "Street", "Trains" } do
	-- (trains run without these, too)
	local part = script:FindFirstChild(name)
	local ok, err = pcall(function()
		local start = if part then require(part) else nil
		if type(start) == "table" then
			start.Start(T) -- (Trains: what a game's own scripts require)
		elseif start then
			start(T)
		end
	end)
	if not ok then
		say("the part named " .. name .. " doesn't work: " .. tostring(err))
	end
end

script.AttributeChanged:Connect(function(name)
	readSettings()
	T.tell("changed", name)
end)

-- Whether a player is so near a train that it has its cars: any car's place counts; it keeps them a little longer than it takes to get them.
local function isNear(train)
	if set.ShowWithin == 0 then
		return true
	end
	local far = set.ShowWithin + (if train.model then 100 else 0) + train.length / 2
	local leg, s = T.legAt(train, train.odo - train.length / 2)
	local at = if leg then T.spot(leg.piece, s) else nil
	for _, player in if at then Players:GetPlayers() else {} do
		local body = player.Character and player.Character.PrimaryPart
		if body and (body.Position - at).Magnitude < far then
			return true
		end
	end
	return false
end

local due = 0
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.1)
	T.now += dt
	T.tell("tick", dt)
	if T.now >= due then
		due = T.now + 0.5
		for _, train in T.trains do
			local near = isNear(train)
			if near ~= (train.model ~= nil) and not (train.stand and train.stand.shown) then
				T.show(train, near)
				T.tell("shown", train, near)
			end
		end
	end
	for i = #T.trains, 1, -1 do
		local train = T.trains[i]
		-- (guarded, so that trouble with one train doesn't stop the others)
		local ok, why = pcall(T.drive, train, dt)
		if not ok then
			say("a train on " .. tostring(train.line and train.line.name) .. " was taken away, as something went wrong: " .. tostring(why))
			why = "Broken"
		end
		if why then
			T.remove(train, why)
		else
			if train.model then
				T.place(train)
			end
			T.tell("moved", train, dt)
		end
	end
end)
]==]

local ServerScriptService = game:GetService("ServerScriptService")

-- What says a Script is this one, and of which version it is: one more whenever what it does, or what it reads in a place, changes after a release (the
-- tab says so of an older one).
local MARK = TRAINS.MARKS.SCRIPT
TrainScript.VERSION = 2

local function all(): { any }
	local list = {}
	for _, service in { ServerScriptService, workspace } :: { any } do
		for _, d in service:GetDescendants() do
			if d:IsA("Script") and d:GetAttribute(MARK) ~= nil then
				table.insert(list, d)
			end
		end
	end
	return list
end

-- The script in the place; nil if there's none.
function TrainScript.find(): any
	return all()[1]
end

-- Puts the script in ServerScriptService, set up as settings `set` say, in place of the one there (Enabled and ShowWithin, which the panel has no
-- setting for, stay as they were on that). Returns it; or nil and why it couldn't be put in.
function TrainScript.add(set: any): (any, string?)
	local made: any = Instance.new("Script")
	made.Name = if set.TrainScriptName ~= "" then set.TrainScriptName else Config.DEFAULTS.TrainScriptName
	local ok = pcall(function()
		made.Source = TrainScript.SOURCE
		for _, part in TrainScript.PARTS do
			local module: any = Instance.new("ModuleScript")
			module.Name = part.NAME
			module.Source = part.SOURCE
			module.Parent = made
		end
	end)
	if not ok then
		made:Destroy()
		return nil, "Studio didn't let Road Builder write the script that runs the trains: allow Script Injection for it (Plugins tab > "
			.. "Manage Plugins), then try again"
	end
	local before = TrainScript.find()
	made:SetAttribute(MARK, TrainScript.VERSION)
	for name, key in TRAINS.DRIVER do
		local value = set[key]
		made:SetAttribute(name, if value == nil then Config.DEFAULTS[key] else value)
	end
	for name, value in { Enabled = true, ShowWithin = 1200 } :: { [string]: any } do
		local own = if before then before:GetAttribute(name) else nil
		made:SetAttribute(name, if type(own) == type(value) then own else value)
	end
	TrainScript.remove()
	made.Parent = ServerScriptService
	RiderScript.add(set)
	return made, nil
end

-- Takes the script away, and the players' part; returns how many scripts there were.
function TrainScript.remove(): number
	local list = all()
	for _, d in list do
		d:Destroy()
	end
	RiderScript.remove()
	return #list
end

return TrainScript
