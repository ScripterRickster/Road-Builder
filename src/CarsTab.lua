--[[
	CarsTab: The AI Cars tab (CarsTab.tab), built apart from buildPanel (at the type checker's budget): how the cars of the AI Traffic tab's
	script drive, with templates for that (see SettingTemplates); what each car model is like (see CarModels); emergency vehicles, AI ones and
	players', and what others do about them (see DriverCalls, DriverSigns, DriverSirens); how much traffic the selected roads have, and whose; traffic lights and signs that aren't Road Builder's (see LightLinks, OwnSigns); routes from stop to stop (see
	Routes); people who walk along the sidewalks (see Walks, PeopleModels); and an example for a game's own scripts. Its settings are the
	panel's alone, as that tab's are (see Config.TRAFFIC): the script takes them on when it's updated, and roads, models and routes when
	their button is pressed. A field that counts for nothing as things are set doesn't show.
]]

local Config = require(script.Parent.Config)
local CarModels = require(script.Parent.CarModels)
local LightLinks = require(script.Parent.LightLinks)
local OwnSigns = require(script.Parent.OwnSigns)
local PeopleModels = require(script.Parent.PeopleModels)
local Routes = require(script.Parent.Routes)
local SettingTemplates = require(script.Parent.SettingTemplates)
local Speeds = require(script.Parent.Speeds)
local TrafficTab = require(script.Parent.TrafficTab)
local Walks = require(script.Parent.Walks)

local S = Config.S
local DEFAULTS = Config.DEFAULTS
local TRAFFIC = Config.TRAFFIC
local Selection = Config.Selection

local CarsTab: any = {}

-- (the same button three times, beside what it's for: each by a name of its own, to tell which is meant)
local UPDATE, UPDATE_SIRENS, UPDATE_PEOPLE = "Update Traffic Script", "Update Traffic Script (sirens too)", "Update Traffic Script (people too)"
-- what others do about a siren: two settings in one field (whether they make way, and whether they turn on their flashers meanwhile)
local OVER, FLASH, NOTHING = "Move Over", "Move Over And Flash", "Nothing"
-- what the buttons that have you click in the viewport say, before and while you do (and which mode each is: see ui.modes)
local LANES, PICK_LANES, STOP_LANES = "trafficLanes", "Pick Lanes (click them)", "Stop Picking Lanes"
local ROUTE, NEW_ROUTE, CANCEL_ROUTE, FINISH_ROUTE = "route", "New Route (click its stops)", "Cancel This Route", "Finish Route"
local CHANGE_ROUTE, DELETE_ROUTE = "Change Selected Route", "Delete Route"
local SHOW_LINES, HIDE_LINES = "Show Connections", "Hide Connections"
-- who each choice of Who May Drive Here lets in, in words
local WHO = {
	Everyone = "everyone", ["No Long Vehicles"] = "everyone but trucks, buses and other long vehicles", ["Buses And Taxis"] = "buses and taxis",
	["Emergency Only"] = "emergency vehicles",
}
-- the settings of a car model, and those of a route: each by the attribute it keeps it as (see CarModels, Routes)
local CAR = { "CarKind", "CarShare", "CarSpeed", "CarStyle", "CarSiren", "CarCalls" }
local KEPT = { RouteVehicles = "Vehicles", RouteModel = "Model", RouteDwell = "Dwell" }

-- The route called `name` as the place keeps it (see Routes), or nil.
local function routeOf(name: string): any
	for _, folder in workspace:GetChildren() :: { any } do
		if folder:GetAttribute("RoadBuilderRoutes") ~= nil or folder.Name == "TrafficRoutes" then
			return folder:FindFirstChild(name)
		end
	end
	return nil
end

-- The tab open laid out with ui's field makers and actions (see StreetTab.tab).
function CarsTab.tab(ui: any)
	SettingTemplates.section(ui, "AI Cars Templates", { "AI Cars" }, UPDATE)

	-- The field laid out last in section `part` shows only while counts() says it does (again whenever `by`, a setting or a list of them, changes).
	local function only(part: any, by: any, counts: () -> boolean)
		local rows = part:FindFirstChild("Rows"):GetChildren()
		local row = rows[#rows]
		local function show()
			row.Visible = counts()
		end
		for _, key in if type(by) == "table" then by else { by } do
			local before = ui.refreshField[key]
			ui.refreshField[key] = function()
				before()
				show()
			end
		end
		show()
	end
	-- A button that does fn(what's selected).
	local function button(text: string, fn: ({ any }) -> ()): any
		return ui.button(text, function()
			ui.run(function()
				fn(Selection:Get())
			end)
		end)
	end
	-- Those settings as they are now kept, and shown.
	local function refresh(keys: { string })
		Config.save()
		for _, k in keys do
			ui.refreshField[k]()
		end
	end
	-- (after a click in the viewport that worked: `text` too, how to go on, unless what's said of it names the button `ends` already)
	local function goOn(text: string, ends: string)
		if not string.find(ui.status(), ends, 1, true) then
			ui.setStatus(ui.status() .. " " .. text)
		end
	end

	--------------------------------------------------------------------------------
	local driving = ui.section("How They Drive")
	ui.choiceField("Cars Come In", "TrafficComeIn", TRAFFIC.COME_IN)
	ui.numberField("How Near (studs)", "TrafficNear", 100, 5000)
	only(driving, "TrafficComeIn", function(): boolean
		return S.TrafficComeIn == "Near Players"
	end)
	ui.choiceField("Lane Changes", "TrafficLaneChanges", TRAFFIC.LANE_CHANGES)
	ui.toggleField("Turn On Red", "TrafficTurnOnRed")
	ui.toggleField("Turn Signals And Brake Lights", "TrafficSignals")
	ui.choiceField("Headlights", "TrafficHeadlights", TRAFFIC.HEADLIGHTS)
	ui.toggleField("Honking", "TrafficHonking")
	ui.textField("Horn Sound ID (optional)", "TrafficHorn", "rbxassetid://...")
	only(driving, "TrafficHonking", function(): boolean
		return S.TrafficHonking
	end)
	ui.toggleField("Stop After A Crash", "TrafficCrashes")
	button(UPDATE, function()
		TrafficTab.script(ui, true)
	end)
	ui.note(
		"How AI cars drive. To have some, press Make Traffic Nodes On All Roads and Add Traffic Script first (Traffic > AI Traffic). Whatever you "
			.. "change here, press Update Traffic Script after it: the script in your place takes it on then. Cars Come In: At Road Ends, each "
			.. "starts where a road ends. Anywhere, in the middle of roads too. Near Players, only around players: no further from one than How Near, "
			.. "and a car that everyone has left behind goes away. That's the one for big maps. Lane Changes: cars move over to the lane beside "
			.. "theirs, to pass a slower car or to get ready for a turn. Turn On Red: they stop at a red light, then turn right once nobody's coming "
			.. "(left where you drive on the left); not where you've set No Turn On Red (Junctions > Intersections). Turn Signals And Brake Lights: "
			.. "they show where they turn and when they brake; a car model without lamps gets small ones. Headlights: At Night goes by the time of "
			.. "day in Lighting. Honking: a car honks when something holds it up for no reason. Horn Sound ID: the sound that makes. With none, cars "
			.. "that have no horn of their own flash their headlights. Stop After A Crash: a car that's been hit hard stands there blinking for some "
			.. "seconds, then drives on (only with Cars Move By: Physics, Traffic > AI Traffic). What they do when a siren comes is further down, "
			.. "under Emergency Vehicles.",
		"How the cars drive. After changing something here, press Update Traffic Script."
	)

	--------------------------------------------------------------------------------
	local models = ui.section("Selected Car Models")
	ui.choiceField("Kind", "CarKind", TRAFFIC.CAR_KINDS)
	ui.numberField("How Common (%)", "CarShare", 0, 1000)
	ui.numberField("Speed (%)", "CarSpeed", 10, 300)
	ui.choiceField("Driving Style", "CarStyle", TRAFFIC.STYLES)
	ui.toggleField("Siren On", "CarSiren")
	only(models, "CarKind", function(): boolean
		return S.CarKind == "Emergency"
	end)
	ui.numberField("How Often Called (%)", "CarCalls", 0, 1000)
	only(models, "CarKind", function(): boolean
		return S.CarKind == "Emergency"
	end)
	button("Apply To Selected Car Models", function(list: { any })
		CarModels.apply(ui, list)
	end)
	button("Use Selected Car's Settings", function(list: { any })
		CarModels.read(ui, list)
		refresh(CAR)
	end)
	button("Turn Selected Cars Round", function(list: { any })
		CarModels.turn(ui, list)
	end)
	button("Add Lamps To Selected Cars", function(list: { any })
		CarModels.lamps(ui, list)
	end)
	button("Insert More Example Cars", function()
		CarModels.examples(ui)
	end)
	ui.note(
		"What each of your car models is like. They're in ServerStorage, in the Car Models Folder (Traffic > AI Traffic). Select one or more of them "
			.. "there, set the fields and press Apply To Selected Car Models. Kind: what it is, for roads that let only some in (Selected Roads, "
			.. "below). How Common: a model with 200 comes twice as often as one with 100, and one with 0 never does. Speed: how fast it goes next to "
			.. "the others; 80 is a fifth slower. Driving Style: Calm drives slower and keeps further back, Aggressive drives faster and closer. "
			.. "Siren On, for emergency vehicles: it drives with its siren on all the time, and the other cars make way. How Often Called: with 200 "
			.. "it's sent to emergencies twice as often as one with 100, and with 0 never (see Emergency Vehicles, below). Use Selected Car's "
			.. "Settings: the fields here show what that model has. Does one drive backwards? Select it in ServerStorage and press Turn Selected Cars Round. "
			.. "Add Lamps To Selected Cars: turn signals, brake lights and headlights for models "
			.. "that have none, small ones at their corners; move them to where they belong. Insert More Example Cars: a truck, a van, a taxi, a "
			.. "police car, an ambulance and a fire engine, besides the cars Insert Example Cars gives you.",
		"Select car models in ServerStorage, then set what each is like: how common, how fast, how it drives."
	)

	--------------------------------------------------------------------------------
	local emergency = ui.section("Emergency Vehicles")
	local function calls(): boolean
		return S.TrafficCalls ~= "Never"
	end
	local function heeded(): boolean
		return S.TrafficSirens
	end
	ui.choiceField("Emergency Calls", "TrafficCalls", TRAFFIC.CALLS)
	local others = ui.control(ui.row("What Others Do"), "TextButton")
	local function doing(): string
		return if not S.TrafficSirens then NOTHING elseif S.TrafficFlashers then FLASH else OVER
	end
	ui.list(others, {
		names = function(): { string }
			return { OVER, FLASH, NOTHING }
		end,
		get = doing,
		set = function(name: string)
			Config.recover()
			S.TrafficSirens, S.TrafficFlashers = name ~= NOTHING, name == FLASH
			refresh({ "TrafficSirens", "TrafficFlashers" })
		end,
	})
	for _, key in { "TrafficSirens", "TrafficFlashers" } do
		ui.refreshField[key] = function()
			others.Text = doing()
		end
	end
	ui.refreshField.TrafficSirens()
	ui.choiceField("Siren Sound", "TrafficSirenSound", TRAFFIC.SIREN_SOUNDS)
	only(emergency, "TrafficCalls", calls)
	ui.textField("Siren Sound ID", "TrafficSirenId", "rbxassetid://...")
	only(emergency, { "TrafficCalls", "TrafficSirenSound" }, function(): boolean
		return calls() and S.TrafficSirenSound == "My Own Sound"
	end)
	ui.numberField("Siren Volume (%)", "TrafficSirenVolume", 0, 100)
	only(emergency, { "TrafficCalls", "TrafficSirenSound" }, function(): boolean
		return calls() and S.TrafficSirenSound ~= "None"
	end)
	ui.choiceField("Light Pattern", "TrafficSirenLights", TRAFFIC.SIREN_LIGHTS)
	only(emergency, "TrafficCalls", calls)
	ui.toggleField("Headlights Flash Too", "TrafficSirenHeads")
	only(emergency, "TrafficCalls", calls)
	ui.toggleField("Find Players' Sirens", "TrafficFindSirens")
	only(emergency, "TrafficSirens", heeded)
	-- (TrafficLightsOnly, what lights without a siren mean to others, gets its field once DriverSirens goes by it)
	button("Mark As Siren Lights", function(list: { any })
		CarModels.mark(ui, list)
	end)
	button(UPDATE_SIRENS, function()
		TrafficTab.script(ui, true)
	end)
	ui.note(
		"Police cars, ambulances and fire engines that hurry somewhere, and the cars that let them by. First you need some: press Insert More "
			.. "Example Cars (under Selected Car Models), or give a car model of yours the Kind Emergency. Emergency Calls: how often one of them turns its lights on and "
			.. "drives off to an emergency. Now And Then is about every two minutes, Often about every half minute, Always one after another. There it "
			.. "stands a while with its lights on, then drives on like any other car. (When A Script Says So: only when a script of yours sends one.) "
			.. "What Others Do: with Move Over, cars go to the side and let it by; with Move Over And Flash they turn on their flashers too while they "
			.. "wait; with Nothing they don't care. Siren Sound: Road Builder has no siren sound of its own yet, so you hear nothing until you pick "
			.. "My Own Sound and paste a sound's ID in Siren Sound ID (search for siren in Roblox's Creator Store). Light Pattern: how the lights "
			.. "flash. Players' cars count too. When a player turns on the siren of a police car, the cars move over for it. Find Players' Sirens: "
			.. "most sirens are noticed all by themselves, wherever you got the car. Is one of yours missed? Then the script that turns it on has to "
			.. "say so: car:SetAttribute(\"Siren\", true), and false when it's off. A BoolValue named Siren in the car, switched on and off, works as "
			.. "well. Lights that flash without a siren count the same: cars move over, and go round one that stands there. Mark As Siren "
			.. "Lights: if the wrong parts of a car model flash, or none do, select the right ones and press it; press it again to take that back. "
			.. "None of this counts in your game until you press Update Traffic Script (sirens too).",
		"First get a police car: Insert More Example Cars, under Selected Car Models. Cars make way for players' sirens too."
	)

	--------------------------------------------------------------------------------
	ui.section("Selected Roads")
	ui.numberField("Traffic Amount (%)", "TrafficBusy", 0, 500)
	ui.choiceField("Who May Drive Here", "TrafficAllow", TRAFFIC.ALLOW)
	ui.button("Apply To Selected Roads", function()
		TrafficTab.give(ui, { busy = S.TrafficBusy, allow = S.TrafficAllow }, "Gave %d road(s) %s.",
			string.format("%g%% of the usual traffic, for %s", S.TrafficBusy, WHO[S.TrafficAllow] or S.TrafficAllow), true)
	end)
	ui.button("Close Selected Roads", function()
		TrafficTab.give(ui, { closed = true }, "Closed %d road(s): no cars drive in there any more.", nil, true)
	end)
	ui.button("Open Selected Roads", function()
		TrafficTab.give(ui, { closed = false }, "Opened %d road(s) to cars again.", nil, true)
	end)
	ui.note(
		"Busy roads, quiet ones and closed ones. Select roads (any part of each; ramps and roundabouts too), set the two fields and press Apply "
			.. "To Selected Roads. Traffic Amount: 200 brings twice as many cars there as usual, 50 half as many, 0 none. Who May Drive Here: "
			.. "Everyone; No Long Vehicles keeps trucks and buses out; Buses And Taxis and Emergency Only let just those in (what a car is: "
			.. "Kind, above). Close Selected Roads: no cars drive in any more, and those on it drive out. Open Selected Roads undoes that. Each "
			.. "road keeps this when it's built again or moved. A closed road can open while your game is played, if a script says so. For one "
			.. "that should never have cars, use Keep Traffic Off Selected Roads (Traffic > AI Traffic).",
		"Select roads to have more or fewer cars there, to let only some kinds in, or to close them."
	)

	--------------------------------------------------------------------------------
	ui.section("Other Traffic Lights")
	button("Connect Selected Traffic Lights", function(list: { any })
		LightLinks.connect(ui, list)
	end)
	button("Connect Every Traffic Light", function()
		LightLinks.connectAll(ui)
	end)
	local lanes: any, lines: any = nil, nil
	local function showLines()
		lines.Text = if LightLinks.shown() then HIDE_LINES else SHOW_LINES
	end
	-- (whether the lines were shown before picking lanes: they're put on for it, to see what a click does, once a light is connected)
	local shownBefore = false
	ui.modes[LANES] = {
		click = function(hit: any)
			LightLinks.click(ui, hit)
			if not LightLinks.shown() then
				pcall(LightLinks.show, true)
				showLines()
			end
			goOn("Press " .. STOP_LANES .. " when you're done.", STOP_LANES)
		end,
		ended = function()
			lanes.Text = PICK_LANES
			if not shownBefore then
				LightLinks.show(false)
			end
			showLines()
		end,
	}
	lanes = button(PICK_LANES, function(list: { any })
		if ui.placing() == LANES then
			ui.setPlacing(nil)
			ui.setStatus("Stopped picking lanes.")
			return
		elseif #list == 0 then
			error("Select the traffic light (any part of it) first, then press Pick Lanes.", 0)
		end
		local before = LightLinks.shown()
		pcall(LightLinks.show, true)
		showLines()
		ui.setPlacing(LANES)
		shownBefore = before
		lanes.Text = STOP_LANES
		ui.setStatus("Click each lane the selected light is for, just before the intersection. Click one again to take it away.")
	end)
	lines = button(SHOW_LINES, function()
		local on = not LightLinks.shown()
		-- (how many lights are connected; an error, said as it is, where none is)
		local count = LightLinks.show(on)
		if on and count == 0 then
			LightLinks.show(false)
			error("No traffic light is connected yet: select one (any part of it) and press Connect Selected Traffic Lights.", 0)
		end
		-- (picking lanes: they stay as they were asked for now)
		shownBefore = LightLinks.shown()
		showLines()
		ui.setStatus(if not on then "The lines are gone."
			elseif count == 1 then "Lines go from the connected traffic light to the lanes it's for."
			else "Lines go from each connected traffic light to the lanes it's for.")
	end)
	table.insert(ui.shows, showLines)
	-- (the panel closed: neither those lines nor a route are seen till it's open again)
	local shownOpen = false
	table.insert(ui.drawn, function(open: boolean)
		Routes.hide(not open)
		if not open then
			shownOpen = LightLinks.shown()
			LightLinks.show(false)
		elseif shownOpen then
			pcall(LightLinks.show, true)
		end
		showLines()
	end)
	button("Disconnect Selected", function(list: { any })
		LightLinks.disconnect(ui, list)
	end)
	ui.note(
		"For traffic lights that Road Builder didn't make: your own, or some from the Toolbox. AI cars stop at them once they're connected. Make "
			.. "the traffic nodes first (Traffic > AI Traffic), and have the lights stand where they belong, facing the cars. Then select them (any "
			.. "part of each) and press Connect Selected Traffic Lights. Or press Connect Every Traffic Light: it finds those called "
			.. "traffic light, signal or light, and those with lamps called just Red and Green. Select any it leaves out yourself, such as one "
			.. "with a single lamp that changes its color. Lights for bikes are always left out: cars don't go by them. Each finds the lanes it's "
			.. "for by itself (one with lamps for several directions finds them for each), and cars go by its lamps: it's best to name those red, "
			.. "yellow and green. If one stays red for four minutes while cars wait at it, they drive on. Is one connected to the wrong lanes? "
			.. "Select it, press Pick Lanes and click a lane, just before the intersection, to add it or take it away. Show Connections: a line "
			.. "from each light to its lanes, just for you to see. Disconnect Selected: cars don't look at those lights any more. Road Builder's own (Lights > Traffic Lights) need none of this.",
		"For traffic lights Road Builder didn't make: select them, press Connect, and AI cars stop at them too."
	)

	--------------------------------------------------------------------------------
	local signs = ui.section("Signs Of Your Own")
	ui.choiceField("Use Them As", "OwnSignKind", TRAFFIC.OWN_SIGNS)
	Speeds.field(ui, "Speed Limit (%s)", "OwnSignSpeed", 1, 1000)
	only(signs, "OwnSignKind", function(): boolean
		return S.OwnSignKind == "Speed Limit Sign"
	end)
	button("Use Selected Models As Signs", function(list: { any })
		OwnSigns.use(ui, list)
	end)
	button("Stop Using Selected As Signs", function(list: { any })
		OwnSigns.drop(ui, list)
	end)
	ui.note(
		"For sign models of your own: AI cars go by those too. Put one at most 40 studs from the road's edge, its front to the cars it's for; a "
			.. "stop or yield sign at most 45 studs before where they stop at an intersection. (The front of a model is the front of its pivot: "
			.. "Model tab > Edit Pivot, or Pivot.) Select it, pick what it is in Use Them As and press Use Selected Models As Signs. Cars stop at a stop "
			.. "sign, give way at a yield sign, and drive no faster than Speed Limit after a speed limit sign. If you move one, press Make "
			.. "Traffic Nodes On All Roads (Traffic > AI Traffic) again. Stop Using Selected As Signs: the models stay, but cars don't look at them "
			.. "any more. Road Builder's own (Lights > Road Signs) need none of this.",
		"For sign models of your own: select them, pick what they are, and AI cars go by them."
	)

	--------------------------------------------------------------------------------
	ui.section("Routes")
	ui.textField("Route Name", "RouteName", "Line 1", TrafficTab.named)
	ui.numberField("Vehicles On It", "RouteVehicles", 1, 50, true)
	ui.textField("Car Model (optional)", "RouteModel", "any bus")
	ui.numberField("Time At Each Stop (seconds)", "RouteDwell", 0, 600)
	local make: any = nil
	-- (what the button does next: with stops clicked and another tool taken up since, it goes on with those)
	local function showMaking()
		local stops = Routes.making()
		make.Text = if ui.placing() == ROUTE then CANCEL_ROUTE
			elseif stops > 0 then string.format("Go On With This Route (%d stop%s)", stops, if stops == 1 then "" else "s")
			else NEW_ROUTE
	end
	ui.modes[ROUTE] = {
		click = function(hit: any)
			Routes.click(ui, hit)
			goOn("Click the next stop, or press " .. FINISH_ROUTE .. ".", FINISH_ROUTE)
		end,
		ended = function()
			showMaking()
		end,
	}
	make = button(NEW_ROUTE, function()
		if ui.placing() == ROUTE then
			ui.setStatus("Cancelled that route.")
			Routes.cancel(ui)
			ui.setPlacing(nil)
			return
		end
		local stops = Routes.making()
		ui.setPlacing(ROUTE)
		make.Text = CANCEL_ROUTE
		ui.setStatus(string.format("Click %s: a bus stop, or a road right where they should stop. Then press %s.",
			if stops > 0 then "the next stop" else "the route's stops in order", FINISH_ROUTE))
	end)
	local pick: any, picked: string? = nil, nil
	-- The routes there are now, the one picked shown (none of them any more: the one the fields are about, if that's one).
	local function routes(): { string }
		local names = Routes.names()
		if not table.find(names, picked or "") then
			picked = if table.find(names, S.RouteName) then S.RouteName else nil
		end
		pick.Text = picked or (if #names > 0 then "(pick one)" else "(none yet)")
		return names
	end
	button(FINISH_ROUTE, function()
		if Routes.making() == 0 then
			error("There's no route to finish yet: press New Route, then click its stops.", 0)
		end
		local before = Routes.names()
		Routes.finish(ui)
		-- (the one just made picked)
		picked = nil
		for _, name in Routes.names() do
			picked = if table.find(before, name) then picked else name
		end
		routes()
		if ui.placing() == ROUTE then
			ui.setPlacing(nil)
		end
		showMaking()
	end)
	pick = ui.control(ui.row("Selected Route"), "TextButton")
	-- (its settings put in the fields, and the route itself shown in the viewport, where Routes can do that, while this tab is open)
	local function take(name: string)
		ui.run(function()
			local kept = routeOf(name)
			if not kept then
				return
			end
			picked, S.RouteName = name, name
			for k, attribute in KEPT do
				local v = kept:GetAttribute(attribute)
				S[k] = if type(v) == type(DEFAULTS[k]) then v else DEFAULTS[k]
			end
			refresh({ "RouteName", "RouteVehicles", "RouteModel", "RouteDwell" })
			routes()
			if Routes.show then
				Routes.show(ui, name)
			end
			ui.setStatus(string.format("The fields show what route '%s' has. Change them and press %s, or press %s.", name, CHANGE_ROUTE, DELETE_ROUTE))
		end)
	end
	ui.list(pick, {
		names = function(): { string }
			local names = routes()
			return if #names > 0 then names else { pick.Text }
		end,
		get = function(): string
			return pick.Text
		end,
		set = take, again = function()
			take(pick.Text)
		end,
	})
	table.insert(ui.shows, function()
		routes()
		-- (another tab opened, or the route picked gone, undone say: it isn't shown any more)
		local at: any = pick
		while at and at:IsA("GuiObject") and at.Visible do
			at = at.Parent
		end
		if Routes.show and (not picked or (at and at:IsA("GuiObject"))) then
			Routes.show(ui, nil)
		end
	end)
	routes()
	-- (the one picked, for a button that needs one)
	local function mine(): string
		local names = routes()
		return picked or error(if #names > 0 then "Pick a route in Selected Route first." else "There are no routes yet: make one with New Route.", 0)
	end
	button(CHANGE_ROUTE, function()
		Routes.change(ui, mine())
		routes()
		-- (stops clicked since New Route was pressed are its own now)
		showMaking()
	end)
	button(DELETE_ROUTE, function()
		Routes.remove(ui, mine())
		routes()
	end)
	ui.note(
		"Vehicles that drive from stop to stop, over and over, as buses do. Make the traffic nodes first (Traffic > AI Traffic). Type a Route Name, "
			.. "press New Route and click the stops in order: a bus stop (Rail > Stations / Stops), or a road right where they should stop. Then press "
			.. "Finish Route. The traffic script drives them with the other cars, on top of Cars At Once. Vehicles On It: how many there are, spread "
			.. "out along the route. Car Model: the name of the car model they are; with none, any of your buses. Time At Each Stop: how long they "
			.. "wait there. To change a route, pick it in Selected Route: the fields show what it has. Change them and press Change Selected Route. "
			.. "For other stops, pick it, press New Route, click all of its stops anew, and press Change Selected Route instead of Finish Route.",
		"Buses and others that drive from stop to stop. Press New Route, click the stops, then Finish Route."
	)

	--------------------------------------------------------------------------------
	local people = ui.section("People")
	ui.numberField("People At Once", "TrafficPeople", 0, 300, true)
	ui.numberField("Walking Speed", "TrafficPeopleSpeed", 2, 30)
	only(people, "TrafficPeople", function(): boolean
		return S.TrafficPeople > 0
	end)
	ui.textField("People Models Folder", "TrafficPeopleFolder", DEFAULTS.TrafficPeopleFolder, function(text: string): string
		return TrafficTab.named(text, DEFAULTS.TrafficPeopleFolder)
	end)
	button("Make Walking Paths On All Roads", function()
		Walks.make(ui)
	end)
	button("Make Walking Paths On Selected Roads", function()
		Walks.make(ui, TrafficTab.picked())
	end)
	button("Remove Walking Paths", function()
		Walks.remove(ui)
	end)
	button("Use Selected Models As People", function(list: { any })
		PeopleModels.use(ui, list)
	end)
	button("Insert Example People", function()
		PeopleModels.examples(ui)
	end)
	button(UPDATE_PEOPLE, function()
		TrafficTab.script(ui, true)
	end)
	ui.note(
		"People who walk along your sidewalks and cross at your crosswalks while the game is played. First press Make Walking Paths On All Roads "
			.. "(or select some roads for On Selected Roads): it puts small markers along every sidewalk and across the crosswalks. Then get "
			.. "someone to walk there: press Insert Example People, or select models of your own and press Use Selected Models As People. Now "
			.. "type how many you want in People At Once and press Update Traffic Script (people too). They wait at a crosswalk till the signal says "
			.. "walk, or till no car is coming, and cars stop for them. Walking Speed: in studs a second; players run at 16. People Models "
			.. "Folder: the folder in ServerStorage their models go in. Remove Walking Paths takes the markers away. Traffic lights you built "
			.. "before version 1.25 don't notice people who wait to cross: select their roads and press Rebuild Selected Roads (their own "
			.. "settings) on the Build page once.",
		"People on your sidewalks: make walking paths, insert people, set how many, then Update Traffic Script."
	)

	--------------------------------------------------------------------------------
	ui.section("For Your Own Scripts")
	button("Insert Example Script", function()
		Routes.script(ui)
	end)
	ui.note(
		"For those who write scripts. One of yours can put a car on the road, send it somewhere, stop it, close a road or hold a traffic light, "
			.. "and hear when a car arrives, stops at a stop or crashes. Insert Example Script puts a script called TrafficExample in "
			.. "ServerScriptService that shows how to do each. It's turned off (Disabled), so it does nothing until you turn it on. The settings of "
			.. "the traffic script are its attributes: your scripts may change those too while the game is played.",
		"For those who write scripts: yours can spawn cars, send them places and close roads. The example shows how."
	)
end

return CarsTab
