--[[
	TrainTab: The panel's AI Trains tab (TrainTab.tab, laid out as TrafficTab's and CarsTab's are): Run Trains, which does all that's missing for trains to run, in
	one undo step (TrainTab.run: the paths, see TrainPaths; the trains picked, see TrainModels; the script, see TrainScript), and takes them away again; which
	trains run, how many, how long; how they drive; the lines they find by themselves, or those made by clicking (see TrainLines), seen in the viewport while
	this tab is open; tracks they're kept off; and an example for a game's own scripts (see TrainExample). Its settings are the panel's alone (see
	Config.TRAINS, which has their lists and RANGES): the script takes them on when it's updated. A field that counts for nothing as things are set doesn't
	show.
]]

local Config = require(script.Parent.Config)
local RoadData = require(script.Parent.RoadData)
local TrafficTab = require(script.Parent.TrafficTab)
local TrainExample = require(script.Parent.TrainExample)
local TrainLines = require(script.Parent.TrainLines)
local TrainModels = require(script.Parent.TrainModels)
local TrainPaths = require(script.Parent.TrainPaths)
local TrainScript = require(script.Parent.TrainScript)

local S = Config.S
local DEFAULTS = Config.DEFAULTS
local TRAINS = Config.TRAINS
local Selection = Config.Selection

local TrainTab: any = {}

local RUN, UPDATE = "Run Trains", "Update Trains Script"
-- what the buttons that have you click in the viewport say, before and while you do (and which mode it is: see ui.modes)
local LINE, NEW_LINE, CANCEL_LINE, FINISH_LINE = "trainLine", "New Line (click its stations)", "Cancel This Line", "Finish Line"
local CHANGE_LINE, DELETE_LINE, CLOSE_LINE, OPEN_LINE = "Change Selected Line", "Delete Line", "Close Selected Line", "Open Selected Line"
local MADE = TRAINS.RUN[2] -- (Lines You Made)
local NO_LINE = "You haven't made a line yet: press New Line and click its stations. Or set Where They Run to Whole Network."

local function counted(n: number, one: string, more: string?): string
	return string.format("%d %s", n, if n == 1 then one else more or one .. "s")
end

--------------------------------------------------------------------------------
-- What runs
--------------------------------------------------------------------------------

-- How long a train of that model is with so many cars (as RunBodies makes it up).
local function longOf(model: any, count: number): number
	local by: { [string]: number }, middles, all = {}, {} :: { number }, 0
	for _, car in model:GetChildren() do
		if car:IsA("Model") then
			local _, size = TrainModels.outline(car)
			by[car.Name], all = size.Z, all + size.Z
			if string.find(car.Name, "^Middle") then
				table.insert(middles, size.Z)
			end
		end
	end
	local front = by.Front or all
	local long = front
	for i = 2, count do
		local middle = middles[(i - 2) % math.max(#middles, 1) + 1] or by.Rear or front
		long += (if i < count then middle else by.Rear or (if model:GetAttribute("OneWay") == true then middle else front)) + (by.Link or 0)
	end
	return long
end

-- What runs on the tracks as they are and the panel is: for "Rail" and "Tram", each only where there's such track: { name (its train), cars, long (all of
-- them), shortest (platform; nil: there's none) }.
local function running(): { [string]: any }
	local out: { [string]: any } = {}
	for _, p in TrainPaths.read() or {} do
		local one = out[p.kind] or { name = if p.kind == "Tram" then S.TramModel else S.TrainModel }
		out[p.kind] = one
		for _, stop in p.stops do
			one.shortest = math.min(one.shortest or math.huge, stop.to - stop.from)
		end
	end
	local folder = TrainModels.folder(S)
	for _, one in out do
		local model = if folder then folder:FindFirstChild(one.name) else nil
		one.cars = if S.TrainCars > 0 then S.TrainCars elseif one.shortest then 1 else 3
		while model and S.TrainCars == 0 and one.shortest and one.cars < 20 and longOf(model, one.cars + 1) <= one.shortest do
			one.cars += 1
		end
		one.long = if model then longOf(model, one.cars) else 98
	end
	return out
end

-- Level crossings of tracks trains run on whose gates and lights do nothing yet.
local function idleCrossings(): number
	local n = 0
	for _, rec in RoadData.storedTracks() do
		if rec.settings.CrossingWorking ~= true and not (rec.traffic and rec.traffic.off) then
			n += #(rec.crosses or {})
		end
	end
	return n
end

-- What there's to say of the trains that run now: how many, on how many lines, which, how many there's room for, and what's missing for more.
local function described(stops: number): string
	local kinds = running()
	local lines, note = TrainLines.now(if kinds.Rail then kinds.Rail.long else nil, if kinds.Tram then kinds.Tram.long else nil)
	local asked, fit, room, wrong = 0, 0, 0, ""
	for _, line in lines do
		local own = if line.closed then 0 else line.trains
		asked += own
		fit += math.min(own, line.room)
		room += line.room
		wrong ..= if line.why then string.format(" The line '%s' can't be run: %s", line.name, line.why) else ""
	end
	local trains = if S.TrainCount > 0 and S.TrainRun ~= MADE then math.min(S.TrainCount, room) else fit
	local each = {}
	for _, kind in { "Rail", "Tram" } do
		local one = kinds[kind]
		if one then
			table.insert(each, string.format("%s with %s", one.name, counted(one.cars, "car"))
				.. (if one.shortest and S.TrainCars == 0 then string.format(" (as fit your shortest platform, %d studs)", math.round(one.shortest)) else ""))
		end
	end
	local text = string.format("%s on %s: %s.", counted(trains, "train"), counted(#lines, "line"), table.concat(each, ", "))
	if S.TrainRun ~= MADE and room > trains then
		text ..= string.format(" There's room for %d.", room)
	elseif S.TrainRun == MADE and fit < asked then
		text ..= string.format(" There's no room for the %d you asked for: shorter trains, or more track side by side, make some.", asked)
	end
	text ..= " Press Play to see them." .. wrong
	if stops == 0 then
		text ..= " There's no station yet, so they go from end to end: to have them stop, set Build to Station (Build page) and click the track."
	end
	local idle = idleCrossings()
	if idle > 0 then
		text ..= string.format(" %s: turn on Working Lights And Gates (Rail > Level Crossings), then rebuild the track.",
			if idle == 1 then "The gates of a level crossing don't work yet" else string.format("The gates of %d level crossings don't work yet", idle))
	end
	return text .. (if note ~= "" then " " .. note else "")
end

-- Whether the script in the place is of an older version than this plugin's.
local function outdated(): boolean
	local there = TrainScript.find()
	return there ~= nil and (tonumber(there:GetAttribute(TRAINS.MARKS.SCRIPT)) or 1) < TrainScript.VERSION
end

-- Does what's missing for trains to run, and has those there go by what the panel has now: paths on all the tracks, the trains picked, the script. One undo
-- step.
function TrainTab.run(ui: any)
	local again, count = TrainScript.find() ~= nil, nil :: any
	if S.TrainRun == MADE and #TrainLines.names() == 0 then
		error(NO_LINE, 0)
	end
	ui.record(if again then UPDATE else RUN, function()
		count = TrainPaths.make()
		for _, one in running() do
			TrainModels.example(one.name, S)
		end
		local made, why = TrainScript.add(S)
		if not made then
			error(why, 0)
		end
	end)
	TrainLines.open(true)
	ui.setStatus((if again then "Updated the AI trains: " else "Put in AI trains: ") .. described(count.stops))
end

-- Takes the trains' script and paths away; the tracks, the lines made by hand and the train models stay. One undo step.
function TrainTab.remove(ui: any)
	if not (TrainScript.find() or TrainPaths.found()) then
		error("There are no AI trains here to remove.", 0)
	end
	ui.record("Remove AI Trains", function()
		TrainScript.remove()
		TrainPaths.remove()
	end)
	TrainLines.open(true)
	ui.setStatus("Took the AI trains away. Your tracks, lines and train models are still there.")
end

--------------------------------------------------------------------------------
-- The tab
--------------------------------------------------------------------------------

-- The tab open laid out with ui's field makers and actions (see CarsTab.tab).
function TrainTab.tab(ui: any)
	-- (the row laid out last in section `part` shows only while counts() says it does: again whenever one of `by`, settings, changes. Returns what looks again)
	local function only(part: any, by: { string }, counts: () -> boolean): () -> ()
		local rows = part:FindFirstChild("Rows"):GetChildren()
		local row = rows[#rows]
		local function show()
			row.Visible = counts()
		end
		for _, key in by do
			local before = ui.refreshField[key]
			ui.refreshField[key] = function()
				before()
				show()
			end
		end
		show()
		return show
	end
	local function button(text: string, fn: ({ any }) -> ()): any
		return ui.button(text, function()
			ui.run(function()
				fn(Selection:Get())
			end)
		end)
	end
	local function number(label: string, key: string, whole: boolean?)
		ui.numberField(label, key, TRAINS.RANGES[key][1], TRAINS.RANGES[key][2], whole)
	end
	local function nameField(label: string, key: string)
		ui.textField(label, key, DEFAULTS[key], function(text: string): string
			return TrafficTab.named(text, DEFAULTS[key])
		end)
	end
	-- (the trains, or trams, there are to pick: those that come with the plugin, then your own)
	local function choices(tram: boolean): () -> { string }
		return function(): { string }
			local list = table.clone(if tram then TRAINS.TRAMS else TRAINS.MODELS)
			local folder = TrainModels.folder(S)
			for _, d in if folder then folder:GetChildren() else {} do
				if d:IsA("Model") and TrainModels.isTram(d) == tram and not table.find(list, d.Name) then
					table.insert(list, d.Name)
				end
			end
			return list
		end
	end

	--------------------------------------------------------------------------------
	local first = ui.section("Run Trains")
	local showOld: any = nil
	button(RUN, function()
		TrainTab.run(ui)
		showOld()
	end)
	button("Remove AI Trains", function()
		TrainTab.remove(ui)
		showOld()
	end)
	ui.note("The trains script here is from an older version of Road Builder: press Update Trains Script.")
	showOld = only(first, {}, outdated)
	ui.note(
		"Trains that run by themselves on the tracks you've built, and trams on your tram lines. Build a railway (Build: Railway) or a tram line (Build: Tram "
			.. "Line), put up some stations, and press Run Trains. That's all it takes: they stop at the stations, open their doors, go back at the "
			.. "end of the track and keep out of each other's way. They run while the game is played: press Play to see them. Run Trains puts a script in "
			.. "ServerScriptService (Studio asks once whether Road Builder may write scripts: allow it), the train you've picked in ServerStorage, and "
			.. "a folder called TrainPaths in the Workspace, which shows the trains the way. When you build more track later, they know it by "
			.. "themselves. Two tracks side by side? A crossover at each end lets a train go out on one and come back on the other. Trains of your own "
			.. "can stay: give each of their cars the tag Train, and these keep away from them. Remove AI Trains takes all of it out again, but not your "
			.. "tracks.",
		"First build a track, then stations on it (Build page: Railway, Station). Then press Run Trains, and Play."
	)

	--------------------------------------------------------------------------------
	local which = ui.section("Which Trains")
	-- (turns the train that's picked round, or the tram: in ServerStorage, so a game has it that way the next time)
	local function turn(key: string)
		local folder = TrainModels.folder(S)
		local model = if folder then folder:FindFirstChild(S[key]) else nil
		if not (model and model:IsA("Model")) then
			error(string.format("'%s' isn't in ServerStorage yet: press %s first.", S[key], RUN), 0)
		end
		local said = ""
		ui.record("Turn It Round", function()
			said = TrainModels.turn(model)
		end)
		ui.setStatus(said .. " You'll see it the next time you press Play.")
	end
	ui.choiceField("Train", "TrainModel", choices(false))
	button("Turn It Round", function()
		turn("TrainModel")
	end)
	ui.note("Does it drive backwards? Press Turn It Round.")
	ui.choiceField("Tram", "TramModel", choices(true))
	-- (just the one that comes with the plugin: nothing to pick)
	local function pickTrams(): boolean
		return #choices(true)() > 1 or S.TramModel ~= DEFAULTS.TramModel
	end
	local showTram = only(which, { "TramModel" }, pickTrams)
	button("Turn The Tram Round", function()
		turn("TramModel")
	end)
	local showTurn = only(which, { "TramModel" }, pickTrams)
	local function showTrams()
		showTram()
		showTurn()
	end
	number("Trains At Once (0 = one a line)", "TrainCount", true)
	number("Cars Per Train (0 = as fit)", "TrainCars", true)
	button("Use Selected Models As A Train", function(list: { any })
		local said, count = "", 0
		ui.record("Use Models As Trains", function()
			count, said = TrainModels.use(list, S)
		end)
		-- (one train taken in: that's the one to run)
		local name = if count == 1 then string.match(said, "^Took in '(.-)'") else nil
		local folder = TrainModels.folder(S)
		local model = if name and folder then folder:FindFirstChild(name) else nil
		if model then
			local key = if TrainModels.isTram(model) then "TramModel" else "TrainModel"
			S[key] = name
			Config.save()
			ui.refreshField[key]()
			showTrams()
			said ..= string.format(" It's picked in %s now: press %s.", if key == "TramModel" then "Tram" else "Train", if TrainScript.find() then UPDATE else RUN)
		end
		ui.setStatus(said)
	end)
	button("Insert Example Trains", function()
		local n = 0
		ui.record("Insert Example Trains", function()
			local before = TrainModels.names(S)
			for _, list in { TRAINS.MODELS, TRAINS.TRAMS } do
				for _, name in list do
					TrainModels.example(name, S)
					n += if table.find(before, name) then 0 else 1
				end
			end
		end)
		local folder = TrainModels.folder(S)
		ui.setStatus(string.format("%s in ServerStorage > %s. Look at one to see how a train is made, or change it.",
			if n > 0 then "Put " .. counted(n, "example train") else "All of the example trains are already", folder.Name))
	end)
	ui.note(
		"Train: which one runs on your railways. Commuter Train has a cab at both ends. Metro is shorter, with more doors. Freight Train has mixed cars and doesn't "
			.. "stop at stations. Steam Train smokes, and its engine is at one end only. On tram lines runs a tram (with one of your own you can pick which, in Tram). "
			.. "Trains At Once: how many there are; with 0, one for each line. There are never more than fit on your tracks without getting stuck: Run Trains says how many. "
			.. "Passing loops and second tracks make room for more. Cars Per Train: with 0, as many as fit your shortest platform. For a train "
			.. "of your own, make each of its cars a Model (the front of its pivot is its front), select them all, or one Model with all of them in it, "
			.. "and press Use Selected Models As A Train. If its headlights or its cab are at the other end, that's its front. Is its front still where its "
			.. "back should be? Pick it in Train and press Turn It Round. Doors slide if their parts are called DoorLeft and DoorRight, and lamps light up if "
			.. "they're called Headlight and TailLight. Insert Example Trains puts all five in ServerStorage, to look at or to change.",
		"Pick a train, or use your own: select its cars and press Use Selected Models As A Train."
	)

	--------------------------------------------------------------------------------
	local driving = ui.section("How They Drive")
	number("Train Speed (studs / second)", "TrainSpeed")
	number("Tram Speed (studs / second)", "TramSpeed")
	ui.toggleField("Stop At Stations", "TrainStops")
	local function stopping(): boolean
		return S.TrainStops
	end
	number("Seconds At Each Station", "TrainDwell")
	only(driving, { "TrainStops" }, stopping)
	ui.toggleField("Open Doors", "TrainDoors")
	only(driving, { "TrainStops" }, stopping)
	ui.choiceField("At The End Of The Line", "TrainEnd", TRAINS.ENDS)
	ui.toggleField("Players Can Ride", "TrainRide")
	ui.toggleField("Brake For Things On The Track", "TrainStopFor")
	ui.choiceField("Players It Hits", "TrainHits", TRAINS.HITS)
	ui.choiceField("Lights", "TrainLights", TRAINS.LIGHTS)
	ui.choiceField("Horn", "TrainHorn", TRAINS.HORN)
	ui.textField("Horn Sound ID", "TrainHornId", "rbxassetid://...")
	only(driving, { "TrainHorn" }, function(): boolean
		return S.TrainHorn ~= "Never"
	end)
	ui.textField("Running Sound ID (optional)", "TrainSoundId", "rbxassetid://...")
	ui.textField("Door Sound ID (optional)", "TrainDoorId", "rbxassetid://...")
	only(driving, { "TrainStops", "TrainDoors" }, function(): boolean
		return S.TrainStops and S.TrainDoors
	end)
	ui.choiceField("Trains Move By", "TrainMove", TRAINS.MOVE_BY)
	button(UPDATE, function()
		if not TrainScript.find() then
			error("There are no AI trains here yet: press Run Trains first (at the top of this page).", 0)
		end
		TrainTab.run(ui)
		showOld()
	end)
	ui.note(
		"How the trains drive. Whatever you change here or in Which Trains, press Update Trains Script after it: the trains in your game take it on then. Train "
			.. "Speed and Tram Speed: how fast they go at the most. They slow down for bends and stations by themselves. Stop At Stations: for how "
			.. "long, and whether their doors open. At The End Of The Line: a train with its engine at one end, as Steam Train, is turned round there (Turn "
			.. "Round: it fades out and in again), so that it always drives engine first; with Drive Back it goes back tail first. If somebody stays in it, it "
			.. "does that once. Trains with a cab at both ends just go back. Players Can Ride: they can walk in, stand and sit. Brake For Things On The Track: they brake for "
			.. "players and vehicles in their way, but a train takes long to stop. Players It Hits: Pushed Aside, or Die. Lights: At Night goes by the "
			.. "time of day in Lighting. Horn: before level crossings, or at stations too. It needs a sound: put its ID in Horn Sound ID. Running Sound ID "
			.. "plays while a train drives, Door Sound ID when its doors move. With no ID they're silent. Trains Move By: Physics looks smoothest and lets "
			.. "players stand in a moving train. Anchored puts the cars in place again and again: try it if yours shake.",
		"How fast they go, how long they stop and more. After a change, press Update Trains Script."
	)

	--------------------------------------------------------------------------------
	ui.section("Lines")
	ui.choiceField("Where They Run", "TrainRun", TRAINS.RUN)
	button("List The Lines", function()
		local kinds = running()
		local lines, note = TrainLines.now(if kinds.Rail then kinds.Rail.long else nil, if kinds.Tram then kinds.Tram.long else nil)
		if #lines == 0 then
			error(NO_LINE, 0)
		end
		local list = {}
		for i, line in lines do
			if i <= 6 then
				table.insert(list, string.format("%s (%s)", line.name, if line.why then "it can't be run" else string.format("%d studs %s, %s%s%s", math.round(line.length),
					if line.loop then "round" else "there and back", counted(line.stops, "stop"), if S.TrainRun ~= MADE then ", room for " .. counted(line.room, "train")
						else ", " .. counted(line.trains, "train") .. (if line.room < line.trains then string.format(" (there's room for %d)", line.room) else ""),
					if line.closed then ", closed" else "")))
			end
		end
		ui.setStatus(string.format("%s: %s%s.%s", counted(#lines, "line"), table.concat(list, "; "), if #lines > 6 then string.format("; and %d more", #lines - 6) else "",
			if note ~= "" then " " .. note else ""))
	end)
	ui.textField("Line Name", "TrainLineName", "Line 1", TrafficTab.named)
	number("Trains On It", "TrainLineTrains", true)
	ui.textField("Its Train (optional)", "TrainLineModel", "as above")
	number("Its Cars (0 = as above)", "TrainLineCars", true)
	number("Its Speed (0 = as above)", "TrainLineSpeed")
	number("Its Seconds (0 = as above)", "TrainLineDwell")
	local make: any, pick: any, closing: any, picked: string? = nil, nil, nil, nil
	-- (what the button does next: with stops clicked and another tool taken up since, it goes on with those)
	local function showMaking()
		local stops = TrainLines.making()
		make.Text = if ui.placing() == LINE then CANCEL_LINE
			elseif stops > 0 then string.format("Go On With This Line (%s)", counted(stops, "stop"))
			else NEW_LINE
	end
	ui.modes[LINE] = {
		click = function(hit: any)
			TrainLines.click(ui, hit)
		end,
		ended = showMaking,
	}
	make = button(NEW_LINE, function()
		if ui.placing() == LINE then
			ui.setStatus("Cancelled that line.")
			TrainLines.cancel(ui)
			ui.setPlacing(nil)
			return
		end
		local stops = TrainLines.making()
		ui.setPlacing(LINE)
		make.Text = CANCEL_LINE
		ui.setStatus(string.format("Click %s: a station, a tram stop, or a place on the track. Then press %s.",
			if stops > 0 then "the next stop" else "the line's stops in order", FINISH_LINE))
	end)
	-- The lines there are now, the one picked shown (none of them any more: the one the fields are about, if that's one).
	local function lines(): { string }
		local names = TrainLines.names()
		if not table.find(names, picked or "") then
			picked = if table.find(names, S.TrainLineName) then S.TrainLineName else nil
		end
		pick.Text = picked or (if #names > 0 then "(pick one)" else "(none yet)")
		local closed = false
		for _, line in TrainLines.stored() do
			closed = closed or (line.name == picked and line.inst:GetAttribute("Closed") == true)
		end
		closing.Text = if closed then OPEN_LINE else CLOSE_LINE
		return names
	end
	button(FINISH_LINE, function()
		local before = TrainLines.names()
		TrainLines.finish(ui)
		-- (the one just made picked)
		for _, name in TrainLines.names() do
			picked = if table.find(before, name) then picked else name
		end
		lines()
		if ui.placing() == LINE then
			ui.setPlacing(nil)
		end
		showMaking()
	end)
	pick = ui.control(ui.row("Selected Line"), "TextButton")
	-- (its settings put in the fields, and the line itself shown alone)
	local function take(name: string)
		ui.run(function()
			if not table.find(TrainLines.names(), name) then
				return
			elseif TrainLines.making() > 0 then
				error(string.format("You're making a line: press %s, or %s, first.", FINISH_LINE, CANCEL_LINE), 0)
			end
			picked = name
			TrainLines.show(ui, name)
			lines()
		end)
	end
	ui.list(pick, {
		names = function(): { string }
			local names = lines()
			return if #names > 0 then names else { pick.Text }
		end,
		get = function(): string
			return pick.Text
		end,
		set = take, again = function()
			take(pick.Text)
		end,
	})
	-- (the one picked, for a button that needs one)
	local function mine(): string
		local names = lines()
		return picked or error(if #names > 0 then "Pick a line in Selected Line first." else "There are no lines yet: make one with New Line.", 0)
	end
	button(CHANGE_LINE, function()
		local name = mine()
		TrainLines.change(ui, name)
		picked = if S.TrainLineName ~= "" then S.TrainLineName else name
		lines()
		showMaking()
	end)
	closing = button(CLOSE_LINE, function()
		local name = mine()
		TrainLines.close(ui, name, closing.Text == CLOSE_LINE)
		lines()
	end)
	button(DELETE_LINE, function()
		TrainLines.remove(ui, mine())
		lines()
	end)
	lines()
	ui.note(
		"A line is the way a train goes, over and over. With Where They Run on Whole Network you needn't make any: the trains find lines by "
			.. "themselves, till every station has one. List The Lines says which. To say yourself where trains go, make lines of your own: type a "
			.. "Line Name, press New Line and click its stations in order (or places on the track). Click the first one again if it goes round; else "
			.. "trains go there and back. Then press Finish Line, set Where They Run to Lines You Made, and press Run Trains. Trains On It: how many. "
			.. "The fields after that are for this line alone; with 0, or nothing in them, it's as set above. To change a line, pick it in Selected "
			.. "Line, change the fields and press Change Selected Line. For other stops, pick it, press New Line, click all of its stops anew, then "
			.. "press Change Selected Line. Close Selected Line: no train runs there till you open it again. While this page is open you see the "
			.. "lines on your tracks, each in its color (players never do).",
		"Trains find their lines by themselves. To make your own: New Line, click stations, Finish Line."
	)

	--------------------------------------------------------------------------------
	ui.section("Selected Tracks")
	button("Keep AI Trains Off Selected Tracks", function()
		TrainLines.keepOff(ui, true)
	end)
	button("Let AI Trains Back On Selected Tracks", function()
		TrainLines.keepOff(ui, false)
	end)
	ui.note(
		"For tracks you want for yourself, or for trains of your own: select them (any part of each) and press Keep AI Trains Off Selected Tracks. AI trains "
			.. "never go there then, also after you've built them again. Let AI Trains Back On Selected Tracks undoes that.",
		"Select tracks AI trains should stay away from."
	)

	--------------------------------------------------------------------------------
	ui.section("Names")
	nameField("Trains Folder", "TrainsFolder")
	nameField("Train Models Folder", "TrainModelsFolder")
	nameField("Script Name", "TrainScriptName")
	ui.note(
		"What it's all called, for scripts of your own to find. Trains Folder: the folder in the Workspace the trains are in while the game runs. Train Models "
			.. "Folder: the one in ServerStorage they're made from. Script Name: the script in ServerScriptService. Press Update Trains Script after "
			.. "changing one.",
		"What the folders and the script are called."
	)

	--------------------------------------------------------------------------------
	ui.section("For Your Own Scripts")
	button("Insert Example Script", function()
		TrainExample.add(ui)
	end)
	ui.note(
		"For those who write scripts. One of yours can bring in a train, stop it, change its speed, sound its horn or close a line, and hear when a train "
			.. "arrives at a station or a player gets on. Insert Example Script puts a script called TrainExample in ServerScriptService that shows how to "
			.. "do each. It's turned off (Disabled), so it does nothing until you turn it on. The settings of the trains script are its attributes: your "
			.. "scripts may change those too while the game is played.",
		"For those who write scripts: yours can stop trains, close lines and hear when one arrives."
	)

	--------------------------------------------------------------------------------
	-- (the lines there are, seen while this tab is open; another one opened, or the panel closed: they aren't. Nor is anything looked up for the page till then:
	-- all that's in ServerStorage may be a lot)
	local open, page = false, first.Parent
	table.insert(ui.shows, function()
		if page.Visible then
			lines()
			showMaking()
			showOld()
			showTrams()
		end
		-- (again when something's been undone, too)
		local now = first.Parent.Visible
		if now or open then
			open = now
			-- (at once: whoever opened the tab goes on only then)
			Config.hold(function()
				TrainLines.open(now)
			end)
		end
	end)
	table.insert(ui.drawn, function(isOpen: boolean)
		TrainLines.hide(not isOpen)
	end)
end

return TrainTab
