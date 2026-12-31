--[[
	TrafficTab: The AI Traffic tab (TrafficTab.tab), built apart from buildPanel (at the type checker's budget): the traffic nodes along
	the lanes of the roads built (see Traffic), what they're like and what they're called; a name and a speed limit of their own for the
	selected roads, or no nodes on those; and the script that drives cars along them in a game (see TrafficScript), with the models it
	makes them from (see TrafficCars). Its settings are the panel's alone: no road keeps them (see Config.TRAFFIC). How those cars drive is on
	the AI Cars tab (see CarsTab), which puts the script in as this one does (script) and gives the selected roads what it has for them (give).
]]

local Config = require(script.Parent.Config)
local RoadData = require(script.Parent.RoadData)
local Speeds = require(script.Parent.Speeds)
local Traffic = require(script.Parent.Traffic)
local TrafficCars = require(script.Parent.TrafficCars)
local TrafficScript = require(script.Parent.TrafficScript)
local PeopleModels = require(script.Parent.PeopleModels)
local Walks = require(script.Parent.Walks)

local S = Config.S
local TRAFFIC = Config.TRAFFIC
local DEFAULTS = Config.DEFAULTS
local Selection = Config.Selection

local TrafficTab: any = {}

-- the most characters in a name
local LONGEST = 60
-- What a node's own attributes are called (see Traffic): its links can't be kept in one of those.
local TAKEN = { Id = true, Kind = true, SpeedLimit = true, Junction = true, Control = true, Crossing = true, Stop = true }

-- A name as typed, put right: no longer than LONGEST, no spaces round it, and `default` where nothing's left.
local function named(text: string, default: string?): string
	local past = utf8.offset(text, LONGEST + 1)
	local name = string.match(if past then string.sub(text, 1, past - 1) else text, "^%s*(.-)%s*$") or ""
	return if name == "" then default or "" else name
end
TrafficTab.named = named

-- Name `name` for links, as they're kept now, and why it can't be just that where it can't: an attribute's has only letters, digits and
-- . - / _ in it, and doesn't start with RBX.
local function linkName(name: string): (string, string?)
	if S.TrafficLinks ~= "Attributes" then
		return name, nil
	end
	local fixed = string.gsub(name, "[^%w%.%-/_]+", "_")
	if TAKEN[fixed] or string.match(fixed, "^RBX") then
		return DEFAULTS.TrafficLinkName, "that name is used for something else"
	end
	return fixed, if fixed ~= name then "only letters, numbers and . - / _ can be in it" else nil
end

-- The ids of the selected roads (any part of each), ramps and roundabouts too.
local function picked(): { string }
	local ids = {}
	for _, rec in RoadData.selected(Selection:Get()) do
		if not rec.track then
			table.insert(ids, rec.id)
		end
	end
	if #ids == 0 then
		error("Select a built road (any part of one) first.", 0)
	end
	return ids
end
TrafficTab.picked = picked

-- Where the car models are, for the status.
local function garage(): string
	local folder = TrafficCars.folder(S)
	return "ServerStorage > " .. (if folder then folder.Name else S.TrafficCarsFolder)
end

-- Gives the selected roads what's in `own` (see Traffic.give) from now on; done: what's said of it, with how many they are and `what`; newest:
-- only the newest version of the traffic script goes by it (it's said if the place has an older one).
function TrafficTab.give(ui: any, own: any, done: string, what: string?, newest: boolean?)
	ui.run(function()
		local ids = picked()
		local nodes = Traffic.give(ui, ids, own)
		ui.setStatus(string.format(done, #ids, what) .. (if newest then TrafficScript.old() else "") .. " " .. nodes)
	end)
end

-- What people who are to walk along the roads (AI Cars tab) still need for that, to be said; "": nothing, or there are to be none.
local function walkers(elsewhere: boolean?): string
	local folder = PeopleModels.folder(S)
	local press = {}
	if not Walks.found() then
		table.insert(press, "Make Walking Paths On All Roads")
	end
	if not (folder and folder:FindFirstChildWhichIsA("Model", true)) then
		table.insert(press, "Insert Example People")
	end
	return if S.TrafficPeople > 0 and #press > 0
		then string.format(" For people to walk too, press %s%s.", table.concat(press, " and "), if elsewhere then "" else " (Traffic > AI Cars)")
		else ""
end

-- What emergency calls (AI Cars tab) still need, to be said; "": nothing, or there are to be none.
local function callers(): string
	local folder = TrafficCars.folder(S)
	for _, d in if S.TrafficCalls ~= "Never" and folder then folder:GetDescendants() else {} do
		if d:IsA("Model") and d:GetAttribute("Kind") == "Emergency" then
			return ""
		end
	end
	return if S.TrafficCalls == "Never" then ""
		else " For Emergency Calls you need a police car or the like: press Insert More Example Cars (Traffic > AI Cars)."
end

-- Puts the script that drives the cars in the place, set as the panel is, in place of the one there; and example cars where there's no car
-- model yet: one undo step. (Add Traffic Script here, and Update Traffic Script on the AI Cars tab: elsewhere.)
function TrafficTab.script(ui: any, elsewhere: boolean?)
	local nodes = Traffic.found()
	if not nodes then
		error(string.format("Cars need traffic nodes to follow: press Make Traffic Nodes On All Roads%s first.",
			if elsewhere then " (Traffic > AI Traffic)" else ""), 0)
	elseif nodes:GetAttribute("Links") == "None" then
		error(string.format("The nodes here don't say which can come next, so cars can't follow them: set Link Nodes By%s to Object Values and make "
			.. "them again first.", if elsewhere then " (Traffic > AI Traffic)" else ""), 0)
	end
	local again, name, examples, stays = TrafficScript.find() ~= nil, "", 0, ""
	ui.record(if again then "Update Traffic Script" else "Add Traffic Script", function()
		local made, why, kept = TrafficScript.add(S)
		if not made then
			error(why, 0)
		end
		name = made.Name
		stays = if kept then string.format(" What was set on the script itself stays: %s. For the panel's settings instead, press it again.", kept) else ""
		local folder = TrafficCars.folder(S)
		if not (folder and folder:FindFirstChildWhichIsA("Model")) then
			examples = TrafficCars.example(S)
		end
	end)
	ui.setStatus(string.format("%s the traffic script (ServerScriptService > %s)%s. Press Play to see the cars drive.%s%s",
		if again then "Updated" else "Added", name,
		if examples > 0 then string.format(" and %d example car(s) (%s)", examples, garage()) else "", stays, callers() .. walkers(elsewhere)))
end

-- The tab open laid out with ui's field makers and actions (see DrivewayTab.section).
function TrafficTab.tab(ui: any)
	-- (a name's field; `none`: what it shows while empty, for one that may be)
	local function nameField(label: string, key: string, none: string?)
		ui.textField(label, key, none or DEFAULTS[key], function(text: string): string
			return named(text, DEFAULTS[key])
		end)
	end

	--------------------------------------------------------------------------------
	ui.section("Traffic Nodes")
	ui.note(
		"Traffic nodes show cars where to drive. They're small markers along the middle of every lane of the roads you've built. Each faces "
			.. "the way its traffic goes and leads to the next one, through intersections, roundabouts, ramps and joined roads too. The "
			.. "Traffic Script below drives cars along them, and a script of your own can follow them as well. Nothing is added to your "
			.. "place until you press a button here.",
		"Small markers along every lane that show cars where to drive. Nothing is added until you press a button."
	)
	-- (and what comes next, till there's a script that drives cars along them)
	local function make(ids: { string }?)
		Traffic.make(ui, ids)
		if not TrafficScript.find() then
			ui.setStatus(ui.status() .. " For cars to drive there, press Add Traffic Script.")
		end
	end
	ui.button("Make Traffic Nodes On All Roads", function()
		ui.run(function()
			make()
		end)
	end)
	ui.button("Make Traffic Nodes On Selected Roads", function()
		ui.run(function()
			make(picked())
		end)
	end)
	ui.button("Remove Traffic Nodes", function()
		ui.run(function()
			Traffic.remove(ui)
		end)
	end)
	ui.note(
		"Make Traffic Nodes On Selected Roads puts them on just the roads you've selected (any part of each; ramps and roundabouts too), "
			.. "and on those that have some already. They go in a folder in the Workspace, with a folder in it for each road, lane and "
			.. "intersection. Made again, they take the place of those there: do that after changing a setting on this page. Remove Traffic "
			.. "Nodes takes them all away; your roads stay as they are.",
		"Changed something on this page? Press a Make button again: the new nodes take the place of the old ones."
	)
	ui.header("Where They Go")
	ui.numberField("Node Spacing", "TrafficSpacing", 4, 500)
	ui.numberField("Height Over Road", "TrafficNodeHeight", 0, 50)
	Speeds.field(ui, "Speed Limit (%s)", "TrafficSpeed", 1, 1000)
	ui.toggleField("Transit Lanes", "TrafficBusLanes")
	ui.toggleField("HOV Lanes", "TrafficHOVLanes")
	ui.toggleField("Auto Update Nodes", "TrafficFollow")
	ui.note(
		"Node Spacing: how far apart they are on a straight; they're closer in bends. Height Over Road: how far over the road they are. Speed Limit: "
			.. "how fast cars may go, as a speed limit sign says it (Speed Unit and Studs Per Second For Each 1, Lights > Road Signs). The nodes "
			.. "carry it in studs a second (with 2 for each 1, 25 is 50 there), lower in sharp bends: if you change a node's SpeedLimit by hand, "
			.. "that's in studs a second too. Where a road has a speed limit sign, the cars that pass it go by that from there on. Transit Lanes and "
			.. "HOV Lanes: whether those lanes get nodes too. Auto Update Nodes: once there are nodes, they're made again by themselves, with the "
			.. "settings they had, whenever you build or change a road.",
		"How far apart they are, how fast cars may go, and which lanes have them."
	)
	ui.header("What They Look Like")
	ui.choiceField("Nodes As", "TrafficNodesAs", TRAFFIC.NODES_AS)
	ui.numberField("Node Size", "TrafficNodeSize", 0.2, 20)
	ui.toggleField("Show Nodes", "TrafficShow")
	ui.colorField("Node Color", "TrafficColor")
	ui.toggleField("Direction Arrows", "TrafficArrows")
	ui.textField("Arrow Texture ID (optional)", "ArrowTexture", "rbxassetid://...")
	ui.note(
		"Nodes As: Parts, or Attachments, which are lighter but show no size, color or arrow. Show Nodes: off, they're there but can't be "
			.. "seen. Node Color: for those along the lanes; where cars stop they're red, where a lane begins green, and where it ends "
			.. "purple. Direction Arrows: an arrow on each, pointing the way traffic goes. Arrow Texture ID: an image of your own for them, "
			.. "drawn pointing up (placed points' arrows have it too).",
		"You see them while you build. The Traffic Script hides them while your game is played."
	)

	--------------------------------------------------------------------------------
	ui.section("Names")
	for _, one in {
		{ "Folder Name", "TrafficFolderName" }, { "Road Name", "TrafficRoadName" }, { "Lane Name", "TrafficLaneName" },
		{ "Intersection Name", "TrafficJunctionName" }, { "Turn Name", "TrafficTurnName" }, { "Node Name", "TrafficNodeName" },
		{ "First Node Name", "TrafficStartName", "as Node Name" }, { "Last Node Name", "TrafficEndName", "as Node Name" },
		{ "Stop Node Name", "TrafficStopName", "as Node Name" }, { "Turn Node Name", "TrafficTurnNodeName", "as Node Name" },
	} do
		nameField(one[1], one[2], one[3])
	end
	-- (as the links are kept now: see linkName)
	local function link(name: string): string
		local fixed, why = linkName(name)
		if why then
			ui.setStatus(string.format("With Link Nodes By: Attributes, Link Name can't be '%s' (%s), so it's '%s' now.", name, why, fixed))
		end
		return fixed
	end
	ui.choiceField("Link Nodes By", "TrafficLinks", TRAFFIC.LINKS, function()
		local name = link(S.TrafficLinkName)
		if name ~= S.TrafficLinkName then
			S.TrafficLinkName = name
			Config.save()
			ui.refreshField.TrafficLinkName()
		end
	end)
	ui.textField("Link Name", "TrafficLinkName", DEFAULTS.TrafficLinkName, function(text: string): string
		return link(named(text, DEFAULTS.TrafficLinkName))
	end)
	ui.note(
		"What it's all called, so that scripts of your own can find it. Roads, lanes, intersections, turns and nodes get a number at the end: "
			.. "Road1, Lane2, Node3. To put the number somewhere else, write {n} there. {lane} is the lane's number, {road} the road's name, "
			.. "and {kind} what the node is: Lane, Turn, Stop, Start or End. So with L{lane}-{n} as the Node Name, lane 2's nodes are L2-1, "
			.. "L2-2, L2-3 and so on. First, Last, Stop and Turn Node Name are for just those nodes: where a lane begins, where it ends, the "
			.. "last one before an intersection, and those through it. Left empty, they're called what the others are; any other name left "
			.. "empty goes back to its usual one. Link Nodes By: how a node says which can come next. Object Values: it holds an ObjectValue "
			.. "for each of them, called by the Link Name. Attributes: it has one attribute of that name with their Ids in it, such as 12,40. "
			.. "None: it doesn't say, and the Traffic Script can't drive there.",
		"A number goes at the end (Node1) or where {n} is. {lane}, {road}, {kind} work too: L{lane}-{n} gives L2-1."
	)

	--------------------------------------------------------------------------------
	ui.section("Selected Roads")
	nameField("Own Name", "TrafficOwnName", "as Road Name")
	Speeds.field(ui, "Own Speed Limit (%s)", "TrafficOwnSpeed", 0, 1000)
	ui.button("Apply To Selected Roads", function()
		local name, speed = S.TrafficOwnName, S.TrafficOwnSpeed
		TrafficTab.give(ui, { name = name, speed = speed }, "Gave %d road(s) %s.",
			(if name == "" then "no name of their own" else "the name '" .. name .. "'")
				.. (if speed == 0 then " and the Speed Limit above" else string.format(" and a speed limit of %s (%.4g studs a second on the nodes)", Speeds.say(speed),
					speed)))
	end)
	ui.button("Keep Traffic Off Selected Roads", function()
		TrafficTab.give(ui, { off = true }, "Kept traffic off %d road(s).")
	end)
	ui.button("Let Traffic Back On Selected Roads", function()
		TrafficTab.give(ui, { off = false }, "Let traffic back on %d road(s).")
	end)
	ui.note(
		"Roads can have a name and a speed limit of their own, which stay with them. Select them (any part of each; ramps and "
			.. "roundabouts too), fill in the two fields and press Apply To Selected Roads. The name is used as it is, with no number. With no "
			.. "name, or a speed limit of 0, they go by Road Name and Speed Limit above, as the others do. Own Speed Limit is what a sign would "
			.. "say, for both ways: 70 here is 70 on a speed limit sign. Keep Traffic Off Selected Roads: "
			.. "those get no traffic nodes, so no cars go there (a closed street, say). Let Traffic Back On Selected Roads undoes that. "
			.. "Nodes that are there already are made again each time, unless Auto Update Nodes is off. Traffic > AI Cars makes roads busier or "
			.. "quieter, says who may drive there, and closes them for a while.",
		"Give selected roads a name or a speed limit of their own (0: none), or keep traffic off them."
	)

	--------------------------------------------------------------------------------
	ui.section("Traffic Script")
	ui.numberField("Cars At Once", "TrafficCars", 1, 500, true)
	ui.numberField("Car Speed (% of the speed limit)", "TrafficCarSpeed", 10, 300)
	ui.numberField("Gap Between Cars (studs)", "TrafficGap", 2, 100)
	ui.toggleField("Stop For Players", "TrafficStopForPlayers")
	ui.toggleField("Stop For Other Vehicles", "TrafficStopForVehicles", function()
		-- (an older script in the place doesn't know of it)
		local old = TrafficScript.old(4, "vehicles that aren't its own")
		if old ~= "" then
			ui.setStatus("Stop For Other Vehicles is " .. (if S.TrafficStopForVehicles then "on" else "off") .. " now." .. old)
		end
	end)
	ui.choiceField("Cars Move By", "TrafficCarsMove", TRAFFIC.MOVE_BY)
	nameField("Car Models Folder", "TrafficCarsFolder")
	nameField("Script Name", "TrafficScriptName")
	ui.button("Add Traffic Script", function()
		ui.run(function()
			TrafficTab.script(ui)
		end)
	end)
	ui.button("Use Selected Models As Cars", function()
		ui.run(function()
			local count = 0
			ui.record("Use Models As Cars", function()
				count = TrafficCars.use(Selection:Get(), S)
			end)
			ui.setStatus(string.format("Added %d car model(s) to %s.%s", count, garage(), if TrafficScript.find()
				then " The traffic script drives them too from now on."
				else " Press Add Traffic Script to have them drive."))
		end)
	end)
	ui.button("Insert Example Cars", function()
		ui.run(function()
			local count = 0
			ui.record("Insert Example Cars", function()
				count = TrafficCars.example(S)
			end)
			ui.setStatus(string.format("Put %d example car(s) in %s. Look at one to see how a car is made: the front of its pivot is the front of "
				.. "the car.", count, garage()))
		end)
	end)
	ui.button("Remove Traffic Script", function()
		ui.run(function()
			if not TrafficScript.find() then
				error("There's no traffic script here to remove.", 0)
			end
			ui.record("Remove Traffic Script", function()
				TrafficScript.remove()
			end)
			ui.setStatus("Removed the traffic script. The nodes and the car models are still there.")
		end)
	end)
	ui.note(
		"Add Traffic Script puts a ready-made script in ServerScriptService that drives cars along the nodes, and a few example cars if you "
			.. "have none yet. Make the traffic nodes first. Cars only drive while the game is being played: press Play to see them. Studio "
			.. "asks once whether Road Builder may write scripts: allow it. Cars At Once: how many drive around at a time. Car Speed: 100 is "
			.. "right at the speed limit, 80 a little slower. Gap Between Cars: how much room each leaves to the one in front when they stop. "
			.. "Stop For Players: they wait for anyone in their way. Stop For Other Vehicles: vehicles of players, driven or parked (anything with a "
			.. "VehicleSeat, or that somebody sits in), are cars to them: they keep the gap behind them, let them by and don't drive into them. "
			.. "One that's left on the road they get round where there's a lane beside it, whatever Lane Changes says, or turn off before it; who can't "
			.. "do either is taken away after a minute. "
			.. "Cars Move By: Physics pulls them along, which looks smoothest; Anchored "
			.. "puts them where they go again and again, and nothing can hold them up. After changing any of these, press Add Traffic Script "
			.. "again: it takes the place of the one there. (They're attributes of the script too, for scripts of your own to change during "
			.. "the game.) Remove Traffic Script takes it out, and leaves the nodes and the cars. Traffic > AI Cars has more of how cars drive "
			.. "(lane changes, headlights, honking), and buses on routes, people and more.",
		"Adds a script that drives cars along the nodes while your game is played. Press Play to see them."
	)
	ui.note(
		"To use cars of your own, select their models and press Use Selected Models As Cars. Copies go in the Car Models Folder, in "
			.. "ServerStorage, and every car that drives is made from one of those. The front of a car is the front of its model's pivot: if "
			.. "one drives sideways or backwards, turn its pivot (Model tab > Edit Pivot, or Pivot) and add it again. Insert Example Cars puts in cars "
			.. "made the right way, to use or to look at. Delete any you don't want from that folder.",
		"Your own cars: select their models, press Use Selected Models As Cars. The example cars show which way is front."
	)
	ui.note(
		"Cars stop at red at the traffic lights you've put up (Lights > Traffic Lights), and drive on at green. They stop at stop signs, give way at "
			.. "yield signs and keep to speed limit signs too (Lights > Road Signs), but not at ones with AI Cars Go By It off. Where there are "
			.. "neither, they go by what's on the road: they stop at a stop line and give way at a yield line. For traffic lights and signs that "
			.. "Road Builder didn't make, see Lights > Other Traffic Lights and Lights > Signs Of Your Own. Or have a script of yours do it: "
			.. "the last node of each lane before an intersection is a stop node, a red one, its attribute Kind Stop. Set its attribute Stop "
			.. "to true and cars wait there; set it to false and they drive on.",
		"Cars stop at your traffic lights and go by your stop, yield and speed limit signs by themselves."
	)
end

return TrafficTab
