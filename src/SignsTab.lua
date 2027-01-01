--[[
	SignsTab: The Road Signs tab (SignsTab.tab), built apart from buildPanel (at the type checker's budget): the kind of sign placed by a
	click beside a road, and stop or yield signs for a whole intersection at once (see AddOnBuild.sign, signs); each kind's own settings,
	showing while that's the kind picked, and those every sign has (see Signs, SignScript); their templates (see SettingTemplates) and models
	of your own for them (see ModelFields); and giving built ones the panel's settings.
]]

local Config = require(script.Parent.Config)
local AddOnBuild = require(script.Parent.AddOnBuild)
local AddOns = require(script.Parent.AddOns)
local CameraParts = require(script.Parent.CameraParts)
local JunctionSites = require(script.Parent.JunctionSites)
local LightsTab = require(script.Parent.LightsTab)
local ModelFields = require(script.Parent.ModelFields)
local RoadData = require(script.Parent.RoadData)
local SettingTemplates = require(script.Parent.SettingTemplates)
local SignPreview = require(script.Parent.SignPreview)

local S = Config.S
local SIGNS = Config.SIGNS
local DEFAULTS = Config.DEFAULTS
local Selection = Config.Selection

-- (count: how many signs have been put up since the plugin loaded, for the tutorial)
local SignsTab: any = { count = 0 }

local APPLY = "Apply Sign Settings To Selected Signs"
-- the two ways to put some up by clicking: what each one's button says, and what's said after one
local ONE = { mode = "signs", place = "Place Signs (click the side of a road)", stop = "Stop Placing Signs", next = "Click where the next one goes" }
local WHOLE = {
	mode = "signsAt", place = "Put Signs At An Intersection (click it)", stop = "Stop Putting Signs At Intersections",
	next = "Click the next intersection",
}
-- what each choice of Signs For An Intersection puts there, in words
local PUTS = {
	["Stop Signs On Side Roads"] = "A stop sign on each side road. The main road doesn't stop.",
	["Stop Signs On Every Road"] = "A stop sign on every road, so everyone stops.",
	["Yield Signs On Side Roads"] = "A yield sign on each side road, which gives way to the main road.",
	["Yield Signs On Every Road"] = "A yield sign on every road.",
}

-- Which sign Signs For An Intersection puts there, and whether on every road.
local function puts(): (string, boolean)
	return if string.find(S.SignAt, "^Yield") then "Yield Sign" else "Stop Sign", string.find(S.SignAt, "Every Road$") ~= nil
end

-- The tab has come into sight: SR Studios' speed camera is fetched then, where that's picked, so that it's there when one is put up.
function SignsTab.shown()
	if S.SignKind == "Speed Camera" and S.CameraModels ~= "Simple Parts" then
		task.spawn(CameraParts.ready)
	end
end

-- The tab open laid out with ui's field makers and actions (see StreetTab.tab).
function SignsTab.tab(ui: any)
	SettingTemplates.section(ui, "Road Sign Templates", { "Road Signs" }, APPLY)

	-- A button that turns clicking on and off (how: ONE or WHOLE; asks: what to click; put(hit): puts them up, and gives how many).
	local function clicking(how: any, asks: () -> string, put: (any) -> number)
		local b: any = nil
		ui.modes[how.mode] = {
			click = function(hit: any)
				SignsTab.count += put(hit)
				ui.setStatus(string.format("%s %s, or press %s.", ui.status(), how.next, how.stop))
			end,
			ended = function()
				b.Text = how.place
			end,
		}
		b = ui.button(how.place, function()
			if ui.placing() == how.mode then
				ui.setPlacing(nil)
				ui.setStatus("Stopped placing signs.")
				return
			end
			ui.setPlacing(how.mode)
			b.Text = how.stop
			ui.setStatus(asks())
		end)
	end

	--------------------------------------------------------------------------------
	ui.section("Road Signs")
	ui.choiceField("Sign", "SignKind", SIGNS.KINDS)
	ui.previewButton("Road Sign Preview", SignPreview)
	clicking(ONE, function(): string
		return string.format("Click the side of a road where each %s goes.", string.lower(S.SignKind))
	end, function(hit: any): number
		-- (on a sign that stands there already: where it stands)
		local there = AddOns.selected({ hit.Instance }, "sign")[1]
		AddOnBuild.sign(ui, S.SignKind, if there then there.points[1] else hit.Position)
		return 1
	end)
	ui.note(
		"Pick a kind in Sign, press Place Signs and click the side of a road where each one goes. It stands beside the road there, facing the "
			.. "cars that come along that side. Press Stop Placing Signs when you're done. A sign placed where one of its kind stands takes its "
			.. "place. Signs follow their road: when it's built again wider, moved or split, they move with it. To delete one, select it and "
			.. "press Delete. AI cars (Traffic > AI Traffic) stop at stop signs, give way at yield signs and keep to speed limit signs. They learn of a "
			.. "sign you delete or move by hand when the traffic nodes are made again: build something, or press a Make Traffic Nodes button.",
		"Pick a sign, press Place Signs, then click the side of a road where each one goes."
	)

	--------------------------------------------------------------------------------
	-- (what one kind alone has, showing while it counts: see show. Stop and yield signs' come after what puts those at intersections)
	local own: { [string]: any } = {}
	own.speed = ui.section("Speed Limit")
	ui.numberField("Speed On The Sign", "SignSpeed", 1, 500)
	ui.choiceField("Speed Unit", "SignUnit", SIGNS.UNITS)
	ui.numberField("Studs Per Second For Each 1", "SignStuds", 0.1, 20)
	ui.note(
		"Speed On The Sign: the number it shows, for speed limit and speed reminder signs. Speed Unit: what that's in. Studs Per Second For "
			.. "Each 1: how fast 1 on the sign is in your game. With 2, a sign that says 30 means 60 studs a second. For km/h, 1.25 is about as "
			.. "fast as 2 is for mph. A speed limit sign is for the cars on its side of the road, from there on. For a whole road, both ways, type "
			.. "the same number in Own Speed Limit (Traffic > AI Traffic).",
		"With 2 Studs Per Second For Each 1, a sign that says 30 means 60 studs a second."
	)
	-- (a camera has no number on it: what its speeds are in is all it needs of these)
	local shown = own.speed:FindFirstChild("Rows"):GetChildren()
	own.reminder = ui.section("Speed Reminder")
	ui.textField("Too Fast Text", "ReminderText", DEFAULTS.ReminderText, function(text: string): string
		return if text == "" then DEFAULTS.ReminderText else text
	end)
	ui.toggleField("Warning Lights", "ReminderLights")
	ui.toggleField("Solar Panel", "ReminderSolar")
	ui.numberField("How Far It Looks", "ReminderRange", 10, 1000)
	ui.toggleField("Working Sign", "ReminderWorking")
	ui.note(
		"A speed reminder shows drivers how fast they're going. When that's over the speed on the sign, it lights up its words (Too Fast Text) "
			.. "and its Warning Lights. Solar Panel: a small one on top. How Far It Looks: how far down the road it sees cars and players, in "
			.. "studs. Working Sign: a script in the sign does all this while your game is played. Studio asks once whether Road Builder may "
			.. "write scripts: allow it. Off, the sign stays dark.",
		"Shows drivers how fast they're going, and warns them when that's too fast, while your game is played."
	)
	own.camera = ui.section("Speed Camera")
	ui.choiceField("Camera Look", "CameraModels", SIGNS.CAMERAS)
	ui.numberField("Speed Limit (0 = the road's)", "CameraLimit", 0, 500)
	ui.numberField("Over The Limit By", "CameraGrace", 0, 500)
	ui.choiceField("Watches", "CameraWays", SIGNS.WATCHES)
	LightsTab.wider(own.camera, 24)
	ui.toggleField("Flash", "CameraFlash")
	ui.toggleField("Sign On Its Pole", "CameraSign")
	ui.numberField("Warning Sign Ahead (studs, 0 = none)", "CameraAhead", 0, 2000)
	ui.toggleField("AI Cars Too", "CameraAI")
	ui.numberField("Fine (0 = none)", "CameraFine", 0, 1e9)
	ui.textField("Fine Is Taken From", "CameraFineFrom", DEFAULTS.CameraFineFrom, function(text: string): string
		return if text == "" then DEFAULTS.CameraFineFrom else text
	end)
	ui.toggleField("Working Sign", "ReminderWorking")
	ui.note(
		"A speed camera catches drivers who go too fast, while your game is played: it flashes, and takes a fine if you set one. Speed Limit: 0 is "
			.. "what the last speed limit sign before the camera says, or else the road's Own Speed Limit (Traffic > AI Traffic), or else Speed Limit on "
			.. "that page: what AI cars go by. Over The Limit By: how much faster than that nobody is caught for. Watches: the cars that come toward it, or those going "
			.. "either way. Flash: the strobe beside it, which lights up the road only at night. Sign On Its Pole: it says there's a camera. Warning Sign Ahead: the same sign, that far "
			.. "before it. AI Cars Too: it flashes at AI cars as well; they pay nothing. Fine Is Taken From: the name of a value in the player's leaderstats, "
			.. "or in another folder of theirs. Nobody is left with less than 0. People on foot, passengers and cars with a siren on aren't caught (a sound or a "
			.. "BoolValue named Siren in the car says so, or the attribute Siren of its Model; AI Traffic's script notices more). Working Sign: the "
			.. "script in the camera that does all this. Studio asks once whether Road Builder may write scripts: allow it. For more, as a message, have a "
			.. "script of yours listen to the event Caught in the camera.",
		"Catches drivers who go too fast while you play: it flashes, and takes a fine if you set one."
	)

	--------------------------------------------------------------------------------
	local whole = ui.section("Signs At Intersections")
	ui.choiceField("Signs For An Intersection", "SignAt", SIGNS.AT)
	LightsTab.wider(whole, 24)
	local said = ui.note("")
	clicking(WHOLE, function(): string
		return "Click an intersection: where two of your roads meet."
	end, function(hit: any): number
		local what, every = puts()
		return (AddOnBuild.signs(ui, what, LightsTab.at(hit), every))
	end)
	ui.button("Put Signs At Selected Roads' Intersections", function()
		ui.run(function()
			local ids = {}
			for _, rec in RoadData.selectedRoads(Selection:Get()) do
				ids[rec.id] = true
			end
			if not next(ids) then
				error("Select a built road (any part of one; not a ramp or roundabout) first.", 0)
			elseif #JunctionSites.all(ids) == 0 then
				error("What you've selected meets no other road, so there's no intersection for signs.", 0)
			end
			local what, every = puts()
			SignsTab.count += (AddOnBuild.signs(ui, what, ids, every))
		end)
	end)
	ui.note(
		"Stop or yield signs for a whole intersection at once, each by the line where its traffic stops. Press Put Signs At An Intersection "
			.. "and click one after another, or select roads (any part of each) and press Put Signs At Selected Roads' Intersections for all "
			.. "they have. A side road is one that stops where it meets another. The main road is the one that runs on through. They stay at "
			.. "their stop lines when the roads change. AI cars go by the signs then, not by the lines: a main road without one doesn't stop, "
			.. "even if it has stop lines painted on it (Stop Lines, Junctions > Intersections).",
		"Stop or yield signs for a whole intersection at once: click it, or select its roads."
	)

	own.stop = ui.section("Stop Signs")
	ui.textField("Stop Sign Text", "SignStopText", "the usual word")
	ui.toggleField("All Way Plate", "SignAllWay")
	ui.note(
		"Stop Sign Text: what a stop sign says. Leave it empty for the word signs of its Sign Style have. All Way Plate: a small plate under it "
			.. "that says ALL WAY, for intersections where every road has a stop sign.",
		"Leave the text empty for the usual word. All Way Plate is for intersections where everyone stops."
	)
	own.yield = ui.section("Yield Signs")
	ui.textField("Yield Sign Text", "SignYieldText", "the usual words")
	ui.note("Yield Sign Text: what a yield sign says. Leave it empty for what signs of its Sign Style say (some say nothing).")

	--------------------------------------------------------------------------------
	local every = ui.section("Every Sign")
	-- (what a speed camera has nothing of)
	local function signsOnly()
		LightsTab.only(ui, every, { "SignKind" }, function(): boolean
			return S.SignKind ~= "Speed Camera"
		end)
	end
	ui.choiceField("Sign Style", "SignStyle", SIGNS.STYLES)
	signsOnly()
	ui.numberField("Sign Size", "SignSize", 1, 20)
	signsOnly()
	ui.numberField("Sign Height", "SignHeight", 1, 40)
	signsOnly()
	ui.numberField("Distance From Road", "SignGap", 0.5, 40)
	ui.toggleField("On Both Sides Of The Road", "SignBothSides")
	ui.choiceField("Sign Post", "SignPost", SIGNS.POSTS)
	signsOnly()
	ui.colorField("Post Color", "SignPostColor")
	ui.toggleField("AI Cars Go By It", "SignTraffic")
	signsOnly()
	ui.note(
		"These are for every kind of sign. Sign Style: the country whose signs they look like. Sign Size: how wide a sign is, in studs. Sign "
			.. "Height: how high its lower edge is over the ground. Distance From Road: how far it is from the edge of the road. On Both Sides Of "
			.. "The Road: a second one across from it, for the same traffic. Sign Post and Post Color: what it stands on (Wood is brown until you "
			.. "pick another color). AI Cars Go By It: AI cars stop at stop signs, give way at yield signs and keep to speed limit signs. A speed camera "
			.. "has a size of its own.",
		"The look, size and place of every kind of sign. Show Road Sign Preview shows it."
	)

	ModelFields.section(ui, "Signs")

	--------------------------------------------------------------------------------
	ui.section("Built Signs")
	ui.button(APPLY, function()
		ui.run(function()
			local list = AddOns.selected(Selection:Get(), "sign")
			if #list == 0 then
				error("Select signs you've built (any part of each) first.", 0)
			end
			AddOnBuild.again(ui, list, AddOnBuild.dressed)
			ui.setStatus(string.format("Rebuilt %d sign(s) with the panel's settings, each the kind it was. %s", #list, ui.status()))
		end)
	end)
	ui.note(
		"Signs keep the settings they were built with. To change some, change the settings on this page, select the signs (any part of each) and "
			.. "press " .. APPLY .. ". Each stays the kind of sign it is. To move one, move its model along the road and press Rebuild Selected "
			.. "Roads (Build page): it stands beside the road there again.",
		"Select signs you've built to give them these settings. Each stays the kind it is."
	)

	-- Only the kinds that count now show their own: the one picked in Sign, and the one Signs For An Intersection puts up.
	local function show()
		local kind, at = S.SignKind, puts()
		own.stop.Visible = kind == "Stop Sign" or at == "Stop Sign"
		own.yield.Visible = kind == "Yield Sign" or at == "Yield Sign"
		own.speed.Visible = kind == "Speed Limit Sign" or kind == "Speed Reminder Sign" or kind == "Speed Camera"
		for _, row in shown do
			local label = row:FindFirstChildOfClass("TextLabel")
			if label and label.Text == "Speed On The Sign" then
				row.Visible = kind ~= "Speed Camera"
			end
		end
		own.reminder.Visible = kind == "Speed Reminder Sign"
		own.camera.Visible = kind == "Speed Camera"
		said.Text = PUTS[S.SignAt] or ""
	end
	for _, k in { "SignKind", "SignAt" } do
		local before = ui.refreshField[k]
		ui.refreshField[k] = function()
			before()
			show()
		end
	end
	show()
end

return SignsTab
