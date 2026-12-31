--[[
	TrafficScript: The script that drives car models along the traffic nodes in a game (AI Traffic tab): SOURCE is what it says, PARTS
	the ModuleScripts in it, each { NAME, SOURCE } (see the Driver files; INSIDE: what's in that one: { NAME, SOURCE, client (a Script for
	players' own devices, off till it's put where they get it) }); find() is the one in the place, add(set) puts one in
	ServerScriptService with its settings as attributes, remove() takes it away. Studio asks before it lets a plugin write scripts
	(Script Injection); without that, add says so. None of them records an undo step: whoever calls them does.
]]

local Config = require(script.Parent.Config)

local TrafficScript: any = {}

TrafficScript.PARTS = {
	require(script.Parent.DriverRoads), require(script.Parent.DriverCars), require(script.Parent.DriverVehicles), require(script.Parent.DriverRules),
	require(script.Parent.DriverMotion), require(script.Parent.DriverSpawner), require(script.Parent.DriverSignals), require(script.Parent.DriverLamps),
	require(script.Parent.DriverLanes), require(script.Parent.DriverSigns), require(script.Parent.DriverSirens), require(script.Parent.DriverRoutes),
	require(script.Parent.DriverCalls), require(script.Parent.DriverReactions),
	require(script.Parent.DriverPeople), require(script.Parent.DriverBikes), require(script.Parent.DriverOthers),
	require(script.Parent.DriverTraffic),
} :: { any }

TrafficScript.SOURCE = [==[
--[[
	Drives cars along the traffic nodes on your roads. Road Builder put it here (Traffic > AI Traffic); it starts with the game.

	THE CARS are copies of the Models in a folder in ServerStorage: put in as many different ones as you like. A car's front is the
	front of its pivot (Model tab > Edit Pivot, or Pivot), and it stands on the lowest part of it you can see, its wheels. That's all it needs:
	scripts and joints in it are left out, and its parts are held together here. A character in it, as a driver, stays as it is. A model
	with the attribute Bus = true, or with "bus" in its name, may use bus lanes.
	What a model is like is said by its attributes (Traffic > AI Cars; they may change while the game runs, for cars that come in from then on):
	Kind ("Car", "Truck", "Bus", "Taxi", "Emergency"), Share (how common it is, in percent of the others), SpeedPercent (how fast it goes,
	in percent of the usual) and Style ("Normal", "Calm", "Aggressive"). Its lamps are its parts named LeftSignal, RightSignal, BrakeLight
	or Taillight, and Headlight, or with the attribute CarLamp: "LeftSignal", "RightSignal", "Brake", "Head" or "Hazard".
	Each car on the road is a Model in Workspace > Traffic: its attributes Road, Speed (studs a second) and Kind say what it's doing.

	THE ROADS: each has a folder of its own among the traffic nodes. Attributes of that say who drives there; change them at any time:
		Busy             how much traffic it has, in percent; 0: nobody new comes there
		Closed           true: nobody comes in or turns into it, and who's there drives out
		Allow            "Everyone", "No Long Vehicles", "Buses And Taxis" or "Emergency Only"

	THE SETTINGS are this script's attributes (at the bottom of the Properties window). Change them in Studio, or from another script
	while the game runs:
		Enabled          false takes all cars away, true brings them back
		MaxCars          how many drive at once
		SpeedPercent     how fast they go, in percent of each road's speed limit
		Gap              how much room they leave to the car in front when they stand, in studs
		StopForPlayers   whether they stop for a player in their way
		StopForVehicles  whether vehicles that aren't this script's are cars to them, driven by players or left on the road: what a player sits
		                 in, and models with a VehicleSeat. The attribute TrafficIgnore = true on a model leaves it out, TrafficVehicle = true
		                 makes one of any other. One that's left on the road they get round over the lane beside, whatever LaneChanges says, or
		                 turn off before it; who can't is taken away ("Stuck") after a minute, or three with somebody in it. People who walk
		                 (MaxPeople) wait for them too before they cross
		MoveBy           "Physics": forces pull them along, which looks smoothest to players; "Anchored": they're put in place every
		                 frame, and nothing can hold them up
		CarsFolder       the name of the folder with the car models
		Acceleration     how briskly they speed up, and
		Braking          how hard they brake when they have to (both in studs a second, every second)
		HideNodes        whether the nodes are invisible while the game runs
		ComeIn           where cars come in: "At Road Ends", "Anywhere" or "Near Players" (within NearPlayers studs of one)
		LaneChanges      "Never", "Now And Then" or "Often"
		TurnOnRed        whether cars may turn right at a red light (left where you drive on the left), once they've stopped
		Sirens           whether cars make way for emergency vehicles
		TurnSignals      whether cars have turn signals and brake lights
		Headlights       "Off", "At Night" or "Always"
		Honking          whether they honk at who's in their way (HornSound: the id of a sound), and
		Crashes          whether they stand for a while after a crash
		MaxPeople        how many people walk on the walking paths, PeopleSpeed how fast (studs a second), PeopleFolder their models' folder
		Calls            when AI emergency vehicles are called somewhere, with their siren on: "Never", "When A Script Says So" (Traffic.Call),
		                 "Now And Then" or "Often". Their lights flash by SirenLights ("Taking Turns", "Double Flash", "Slow"; their headlights
		                 too with SirenHeadlights), and one hears a Sound named Siren in the car model, or else SirenSound ("None", "My Own Sound":
		                 SirenSoundId, a sound's id), SirenVolume percent loud
		Flashers         whether cars that make way for a siren turn on their flashers
		FindSirens       whether it finds out by itself that the siren or the light bar of a player's vehicle is on. LightsOnly: what lights without a
		                 siren mean: "Slow Down And Pass Wide", "Make Way" or "Nothing"

	TRAFFIC LIGHTS that Road Builder made (Lights > Traffic Lights) hold cars by themselves, and so do all others once they're connected
	(Lights > Other Traffic Lights). Where Road Builder's have bike signals, cars that turn let players go first who ride by in the bike lane
	(with StopForPlayers on). To hold cars from a script of your own: the nodes at stop lines have the attribute Kind =
	"Stop". Set an attribute named Stop on one: true holds its lane (red), false lets it go (green: nobody stops at the line first).
	Where neither says anything, cars go by the signs there, or by what's painted: they stop at a stop line, give way at a yield line,
	and go first where there's neither.

	ROUTES, from stop to stop, are in Workspace > TrafficRoutes (Traffic > AI Cars): the ModuleScript named Routes in here says what's in one. YOUR OWN
	SCRIPTS can bring in cars, send them places, stop them, close roads and be told what happens: the ModuleScript named Traffic says how.

	HOW IT WORKS: the nodes are read once, as the game starts, and joined into ways: a piece of a lane, or one way through an
	intersection. Where two ways cross or run together, cars on both would hit each other: a car takes that place before it drives in,
	and gives it back once it's out. Many times a second each car looks along the way it has chosen: how fast it may go, who's in
	front, and whether the next such place is free.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

-- What all parts of this script share (see its modules): what they need of one another is put in here as they start. First, more to change, that's
-- no attribute. Distances are in studs, times in seconds.
local T = {
	SIDEWAYS = 12, -- how hard a bend may push a car sideways (studs a second, every second): less, and bends are taken slower
	HEADWAY = 1, -- how long after the car in front they come by, besides Gap
	PATIENCE = 10, -- how long a car waits for others before they have to let it in
	STUCK = 60, -- a car that stood this long for no reason is taken away, and another one comes elsewhere
	FULL = 0.7, -- how much of a roundabout cars may take up (with their gaps) before nobody else drives in: it'd lock up
	LINE = 1, -- how far before a stop line they stop
	LONG = 22, -- cars longer than this (buses, trucks) need more room in bends
	EASE = 0.6, -- how much of Braking they use for what they see coming
	SIGHT = 300, -- how far ahead they choose their way, at least
	LEVEL = 8, -- ways further apart than this in height are on different levels
	STEP = 2, -- how far apart the points are that a way is kept as
	WHEELS = 0.15, -- how far from its ends a car's wheels are, as a share of its length
	now = 0, -- how long the cars have driven
	walkers = {}, -- where players are, and who else is on the road
	lying = {}, -- which of those are players who lie there, as after a fall (by their numbers)
	-- What its parts are told and asked, each a list of functions a part puts its own into:
	on = {
		tick = {}, -- (dt): every frame, before the cars drive on
		walkers = {}, -- (list): puts in where those are that cars stop for, besides players
		next = {}, -- (car, ways) -> way: which of those it goes on to; nil: whichever
		share = {}, -- (car, way) -> number: how likely it takes that one, times what it'd be
		want = {}, -- (car, want) -> want: how fast it wants to go, in studs a second
		stop = {}, -- (car, lead, gap, far) -> how many studs on it has to stand; nil: it needn't (far: how far it may by those before)
		changed = {}, -- (name): a setting of that name has changed
		meets = {}, -- (): where ways meet, and their gates, have been worked out (again: for the cars' sizes)
		made = {}, -- (car): it's been put on the road
		moved = {}, -- (car, dt): it's where it is in this frame
		gone = {}, -- (car, why): it's taken away: "End" (of its road), "Stuck", "Broken", "Fewer" (cars than there were) or what T.remove was told
	},
}

local set = {
	Enabled = true, MaxCars = 25, SpeedPercent = 100, Gap = 8, StopForPlayers = true, StopForVehicles = true, MoveBy = "Physics",
	CarsFolder = "TrafficCars",
	Acceleration = 18, Braking = 30, HideNodes = true, ComeIn = "At Road Ends", NearPlayers = 500, LaneChanges = "Never", TurnOnRed = false,
	Sirens = true, TurnSignals = false, Headlights = "Off", Honking = false, HornSound = "", Crashes = false, MaxPeople = 0, PeopleSpeed = 8,
	PeopleFolder = "TrafficPeople",
	Calls = "Never", SirenSound = "None", SirenSoundId = "", SirenVolume = 50, SirenLights = "Taking Turns", SirenHeadlights = false, Flashers = false,
	FindSirens = true, LightsOnly = "Slow Down And Pass Wide",
}
local LEAST = { MaxCars = 0, SpeedPercent = 1, Gap = 2, Acceleration = 1, Braking = 2, NearPlayers = 50, MaxPeople = 0, PeopleSpeed = 1,
	SirenVolume = 0 }
local function readSettings()
	for name, value in set do
		local given = script:GetAttribute(name)
		if type(given) == type(value) and given == given then
			set[name] = if LEAST[name] then math.clamp(given, LEAST[name], if name == "NearPlayers" then 5000 else 1000) else given
		end
	end
	set.MaxCars, set.MaxPeople = math.floor(set.MaxCars), math.floor(set.MaxPeople)
end

local said = {}
local function say(text) -- (each thing once)
	if not said[text] then
		said[text] = true
		warn("AI Traffic: " .. text .. (if string.find(text, "Road Builder", 1, true) then "" else " (Road Builder: Traffic > AI Traffic)"))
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
-- How many of the cars count in MaxCars: not those of routes, nor a game's own (extra).
function T.counted()
	local count = 0
	for _, car in T.cars do
		count += if car.extra then 0 else 1
	end
	return count
end
-- (trouble in one part doesn't stop the others)
function T.tell(what, ...)
	for _, fn in T.on[what] do
		local ok, err = pcall(fn, ...)
		if not ok then
			say("something went wrong with what's done at \"" .. what .. "\": " .. tostring(err))
		end
	end
end
-- (what's changed while it still starts, which can take a few frames, counts as soon as it has)
local started, missed = nil, {}
script.AttributeChanged:Connect(function(name)
	if started then
		started(name)
	else
		missed[name] = true
	end
end)
readSettings()
for _, name in { "Roads", "Cars", "Vehicles", "Rules", "Drive", "Spawner" } do
	if require(script:WaitForChild(name))(T) == nil and name == "Roads" then
		return -- (no cars can drive: it has said why)
	end
end
for _, name in { "Signals", "Lamps", "Lanes", "Signs", "Sirens", "Routes", "Calls", "Reactions", "People", "Bikes", "Others", "Traffic" } do
	-- (the traffic drives without them, too)
	local part = script:FindFirstChild(name)
	local ok, err = pcall(function()
		local start = if part then require(part) else nil
		if type(start) == "table" then
			start.Start(T) -- (Traffic: what a game's own scripts require)
		elseif start then
			start(T)
		end
	end)
	if not ok then
		say("the part named " .. name .. " doesn't work: " .. tostring(err))
	end
end
local ways, cars, walkers = T.ways, T.cars, T.walkers

local looks = {} -- (what the nodes looked like before they were hidden)
local function hideNodes()
	for _, d in T.top:GetDescendants() do
		local what = if d:IsA("BasePart") or d:IsA("Decal") then "Transparency" elseif d:IsA("LayerCollector") then "Enabled"
			elseif d:IsA("Attachment") then "Visible" else nil
		if what then
			looks[d] = if looks[d] == nil then d[what] else looks[d]
			d[what] = if not set.HideNodes then looks[d] elseif what == "Transparency" then 1 else false
		end
	end
end

local function lookForPlayers()
	table.clear(walkers)
	table.clear(T.lying)
	for _, player in Players:GetPlayers() do
		local body = player.Character and player.Character.PrimaryPart
		if body and not (T.seated and T.seated[player]) then -- (whoever sits in a vehicle isn't on foot: see Others)
			table.insert(walkers, body.Position)
			T.lying[#walkers] = math.abs(body.CFrame.UpVector.Y) < 0.5 or nil
		end
	end
	T.tell("walkers", walkers)
end

local busy, again = false, false
local function begin()
	again = true
	while again and not busy do
		busy, again = true, false
		for i = #cars, 1, -1 do
			T.remove(cars[i])
		end
		T.loadModels()
		T.findMeets()
		T.tell("meets")
		lookForPlayers()
		for _ = 1, if set.Enabled then math.max(set.MaxCars * 10, 200) else 0 do
			if T.counted() < set.MaxCars then
				T.bring(true)
			end
		end
		if set.Enabled and set.MaxCars > 0 and #T.kinds > 0 and #cars == 0 and T.mayCome() then
			say("no cars came, as every lane is too short for the car models, or only for buses")
		end
		busy = false
	end
end

-- Goes by the settings: at first, and when one of them (`name`) has changed.
local function apply(name)
	readSettings()
	if name then
		T.tell("changed", name)
	end
	for _, way in ways do
		T.plan(way)
	end
	if not name or name == "HideNodes" then
		hideNodes()
	end
	if not name or name == "Enabled" or name == "MoveBy" or name == "CarsFolder" then
		begin()
	end
end
apply()
started = apply
for name in missed do
	apply(name)
end

local nextCar, beat = 0, nil
beat = RunService.Heartbeat:Connect(function(dt)
	if not T.holder.Parent then
		return beat:Disconnect() -- (another copy of this script drives now)
	elseif busy then
		return
	end
	T.now += dt
	lookForPlayers()
	T.tell("tick", dt)
	local count = T.counted()
	for i = #cars, 1, -1 do
		local car = cars[i]
		-- (guarded, so that trouble with one car doesn't stop the others)
		local ok, gone = pcall(T.drive, car, math.min(dt, 0.1))
		if not ok then
			say("a car (" .. car.kind.model.Name .. ") was taken away, as something went wrong: " .. tostring(gone))
			gone = "Broken"
		end
		if gone or (count > set.MaxCars and not (car.extra or car.keep)) then -- (keep: a script has sent it, or has it stand)
			count -= if car.extra then 0 else 1
			T.remove(car, gone or "Fewer")
		elseif T.on.moved[1] then
			T.tell("moved", car, dt)
		end
	end
	if set.Enabled and T.now >= nextCar and count < set.MaxCars then
		nextCar = T.now + 0.2
		T.bring(false)
	end
end)
]==]

local ServerScriptService = game:GetService("ServerScriptService")

-- (what says a Script is this one, and of which version it is: up to V 1.24, a script alone, 1; V 1.25's 2; 3 knows bike signals; 4 others' vehicles;
-- 5 greens and walks that end in flashing, and red and yellow together; 6 calls, and players' sirens by themselves)
local MARK, VERSION = "RoadBuilderTraffic", 6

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
function TrafficScript.find(): any
	return all()[1]
end

-- What there's to say where something has been set that only version `since` of the script (nil: 2) and those after it go by, called `what` (nil: that), and
-- the place has an older one; "": it hasn't.
function TrafficScript.old(since: number?, what: string?): string
	local there = TrafficScript.find()
	return if there and (tonumber(there:GetAttribute(MARK)) or 1) < (since or 2)
		then string.format(" The traffic script in this place is of an older version, though, which doesn't know %s: press Update Traffic Script "
			.. "(Traffic > AI Cars).",
			what or "that") else ""
end

-- Puts the script in ServerScriptService, set up as settings `set` say, in place of the one there (what was changed on that one that the
-- panel has no setting for stays as it was; and one of an older version keeps what was set on it by hand, as its own text says to, where
-- `set` has just the default for that). Returns it; or nil and why it couldn't be put in; and what it kept so, in words (nil: nothing).
function TrafficScript.add(set: any): (any, string?, string?)
	local made: any = Instance.new("Script")
	made.Name = if set.TrafficScriptName ~= "" then set.TrafficScriptName else "TrafficDriver"
	local ok = pcall(function()
		made.Source = TrafficScript.SOURCE
		for _, part in TrafficScript.PARTS do
			local module: any = Instance.new("ModuleScript")
			module.Name = part.NAME
			module.Source = part.SOURCE
			module.Parent = made
			for _, one in part.INSIDE or {} do
				local inside: any = Instance.new(if one.client then "Script" else "ModuleScript")
				inside.Name = one.NAME
				if one.client then
					inside.Enabled, inside.RunContext = false, Enum.RunContext.Client
				end
				inside.Source = one.SOURCE
				inside.Parent = module
			end
		end
	end)
	if not ok then
		made:Destroy()
		return nil, "Studio didn't let Road Builder write the script that drives the cars: allow Script Injection for it (Plugins tab > "
			.. "Manage Plugins), then try again"
	end
	local before = TrafficScript.find()
	local older, kept = before ~= nil and (tonumber(before:GetAttribute(MARK)) or 1) < VERSION, {}
	made:SetAttribute(MARK, VERSION)
	made:SetAttribute("Enabled", true)
	for name, key in Config.TRAFFIC.DRIVER do
		local default = Config.DEFAULTS[key]
		local value = if set[key] == nil then default else set[key]
		local own = if older and value == default then before:GetAttribute(name) else nil
		if type(own) == type(value) and own ~= value then
			value = own
			table.insert(kept, name .. " " .. tostring(own))
		end
		made:SetAttribute(name, value)
	end
	table.sort(kept)
	for name, value in { Acceleration = 18, Braking = 30, HideNodes = true } :: { [string]: any } do
		local own = if before then before:GetAttribute(name) else nil
		made:SetAttribute(name, if type(own) == type(value) then own else value)
	end
	TrafficScript.remove()
	made.Parent = ServerScriptService
	return made, nil, if #kept > 0 then table.concat(kept, ", ") else nil
end

-- Takes the script away; returns how many there were.
function TrafficScript.remove(): number
	local list = all()
	for _, d in list do
		d:Destroy()
	end
	return #list
end

return TrafficScript
