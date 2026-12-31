--[[
	LightsTab: The Traffic Lights tab (LightsTab.tab), built apart from buildPanel (at the type checker's budget): traffic lights put at an
	intersection by a click, or at every one the selected roads have (see AddOnBuild.light, lights); what they look like, the signals for
	people and for bikes with them, the warning signs on the way there (see LightWarnings) and how they change in a game (see TrafficLights,
	LightScript); their templates (see SettingTemplates) and models of your own for them (see ModelFields); giving built ones the panel's
	settings, and taking them away.
]]

local Config = require(script.Parent.Config)
local AddOnBuild = require(script.Parent.AddOnBuild)
local AddOns = require(script.Parent.AddOns)
local Furniture = require(script.Parent.Furniture)
local LightModels = require(script.Parent.LightModels)
local LightPreview = require(script.Parent.LightPreview)
local ModelFields = require(script.Parent.ModelFields)
local RoadData = require(script.Parent.RoadData)
local SettingTemplates = require(script.Parent.SettingTemplates)

local S = Config.S
local LIGHTS = Config.LIGHTS
local SIGNS = Config.SIGNS
local Selection = Config.Selection

-- (count: how many intersections have been given lights since the plugin loaded, for the tutorial)
local LightsTab: any = { count = 0 }

local PLACE, STOP = "Place Traffic Lights (click an intersection)", "Stop Placing Traffic Lights"
local APPLY = "Apply Traffic Light Settings To Selected Lights"
local MODE = "lights"

-- The tab has come into sight: SR Studios' models are fetched then, so that they're there when lights are built (those of a country are made of them, too).
function LightsTab.shown()
	if S.LightsModels ~= "Simple Parts" then
		task.spawn(LightModels.ready)
	end
end

-- Where a click on an intersection counts: on traffic lights or a sign that stand there already (their tops are high over it), where those do.
function LightsTab.at(hit: any): any
	local there = AddOns.selected({ hit.Instance }, "light")[1] or AddOns.selected({ hit.Instance }, "sign")[1]
	return if there and there.points[1] then there.points[1] else hit.Position
end

-- The field laid out last in section `part` made `by` pixels wider, its label as much narrower: for one whose choices are long.
function LightsTab.wider(part: any, by: number)
	local rows = part:FindFirstChild("Rows"):GetChildren()
	for _, c in rows[#rows]:GetChildren() do
		if c:IsA("TextButton") then
			c.Size, c.Position = c.Size + UDim2.fromOffset(by, 0), c.Position - UDim2.fromOffset(by, 0)
		elseif c:IsA("TextLabel") then
			c.Size -= UDim2.fromOffset(by, 0)
		end
	end
end

-- The field laid out last in section `part` shows only while counts() says it does (again whenever one of the settings `by` changes).
function LightsTab.only(ui: any, part: any, by: { string }, counts: () -> boolean)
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
end

-- The tab open laid out with ui's field makers and actions (see StreetTab.tab).
function LightsTab.tab(ui: any)
	SettingTemplates.section(ui, "Traffic Light Templates", { "Traffic Lights" }, APPLY)

	--------------------------------------------------------------------------------
	ui.section("Traffic Lights")
	ui.previewButton("Traffic Light Preview", LightPreview)
	local place: any = nil
	ui.modes[MODE] = {
		click = function(hit: any)
			AddOnBuild.light(ui, LightsTab.at(hit))
			LightsTab.count += 1
			ui.setStatus(string.format("%s Click the next intersection, or press %s.", ui.status(), STOP))
		end,
		ended = function()
			place.Text = PLACE
		end,
	}
	place = ui.button(PLACE, function()
		if ui.placing() == MODE then
			ui.setPlacing(nil)
			ui.setStatus("Stopped placing traffic lights.")
			return
		end
		ui.setPlacing(MODE)
		place.Text = STOP
		ui.setStatus("Click an intersection: where two of your roads meet.")
	end)
	ui.button("Put Traffic Lights On Selected Roads", function()
		ui.run(function()
			local ids = {}
			for _, rec in RoadData.selectedRoads(Selection:Get()) do
				ids[rec.id] = true
			end
			if not next(ids) then
				error("Select a built road (any part of one; not a ramp or roundabout) first.", 0)
			end
			local done, left, why = AddOnBuild.lights(ui, ids)
			if done == 0 then
				error(if left > 0
					then string.format("None of the %d intersection(s) there can have traffic lights: %s.", left, tostring(why))
					else "What you've selected meets no other road, so there's no intersection for traffic lights.", 0)
			end
			LightsTab.count += done
			if left > 0 then
				ui.setStatus(string.format("%s %d more can't have any: %s.", ui.status(), left, tostring(why)))
			end
		end)
	end)
	ui.note(
		"Press Place Traffic Lights, then click an intersection: it gets traffic lights that fit its roads and lanes. Click the next one, or "
			.. "press Stop Placing Traffic Lights. Or select roads (any part of each) and press Put Traffic Lights On Selected Roads: every "
			.. "intersection they have gets some. One that has lights already gets new ones, as set here. They work by themselves while your "
			.. "game is played: Studio asks once whether Road Builder may write scripts, so allow it. They follow their roads: when a road is "
			.. "built again wider, moved or split, its lights move with it. To delete a set, select it and press Delete. Roundabouts can't have "
			.. "any.",
		"Press Place Traffic Lights and click an intersection. They fit its lanes and work by themselves in your game."
	)
	ui.header("What They Look Like")
	-- (a country's: that's just how they look, and where the rest of it is)
	ui.choiceField("Light Models", "LightsModels", SettingTemplates.LIGHT_MODELS, function()
		for _, t in SettingTemplates.all(SettingTemplates.KINDS["Traffic Lights"]) do
			if t.name == S.LightsModels and not t.own then
				ui.setStatus(string.format("The lights look as in %s now. For their posts, times and signals for people as there, too, apply its template: Templates, under "
					.. "Lights > Traffic Lights.", (if string.find(t.name, "^United ") then "the " else "") .. t.name))
			end
		end
	end)
	ui.choiceField("Lights On", "LightsOn", LIGHTS.HOLDERS)
	ui.choiceField("Light Heads", "LightsHeads", LIGHTS.HEADS)
	ui.choiceField("How Many", "LightsEach", LIGHTS.EACH)
	ui.numberField("Height Over Road", "LightsHeight", 8, 60)
	ui.toggleField("Street Name Signs", "LightsNames")
	ui.note(
		"Light Models: SR Studios has the lights, arrows, bike signals, pedestrian signals, warning signs and control box of SR Studios' "
			.. "own traffic light system, with round lenses and curved visors. The others look as they do in that country, in its own colors: "
			.. "Europe's green is bluish, Japan's is close to blue (Europe is for Austria, Poland, Italy, Spain and more, Germany's are the same "
			.. "in green, Nordic for Sweden, Norway, Finland and Denmark). Simple Parts has plain ones without meshes. To have where they stand "
			.. "and how they change as there, too, pick the country in Template, above. Models of your own (Your Own Models, below) come first "
			.. "with any of these, and Save As Template keeps them, with all that's set on this page, as a template of your own. Lights built "
			.. "before version 1.26.1 stay as they are: select them and press " .. APPLY .. " for the new look. Lights On: Mast Arms (a pole at the corner "
			.. "with an arm out over the road), Posts (poles beside the road, but an arm over three lanes or more, unless How Many is Every Way "
			.. "In) or Span Wires (cables across it). Light Heads: the lamps one over the other, or side by side. How Many: Every Lane gives "
			.. "each lane a light of its own, Every Way In gives each road coming in two (one, where it has a single lane). Height Over Road: "
			.. "how far over the road the lowest light hangs, in studs. Street Name Signs: the name of the road that crosses, for roads you've "
			.. "given one (Own Name, Traffic > AI Traffic).",
		"Light Models: just how they look. For a country's posts, times and signals for people too, apply its template."
	)
	ui.header("More Of Their Look", true)
	ui.toggleField("Lights Across The Intersection", "LightsFar")
	ui.toggleField("Lights On The Near Side Too", "LightsNearSide")
	ui.toggleField("Extra Light On The Pole", "LightsPoleLight")
	ui.toggleField("Backplates", "LightsBackplates")
	ui.toggleField("Visors", "LightsVisors")
	ui.materialField("Pole Material", "LightsPoleMaterial", LIGHTS.POLE_MATERIALS)
	ui.colorField("Pole Color", "LightsPoleColor")
	ui.colorField("Light Head Color", "LightsHeadColor")
	ui.toggleField("Control Box", "LightsBox")
	ui.note(
		"Backplates: a dark board behind each light. Visors: a hood over each lamp. Extra Light On The Pole: one more, lower down; a pole "
			.. "with no room for it has none, and the status says so. Lights Across The Intersection: those on its far side. Off, as in Germany "
			.. "or France, there are only those right past where cars stop (on Posts: one beside a single lane, an arm with one for every two "
			.. "lanes over a wider road). Lights On The Near Side Too: more of them right where cars stop. Control Box: the metal box beside the "
			.. "road that works real ones (SR Studios' has some 200 small parts). The fewer of these are on, the fewer parts there are.",
		"Which more lights there are, and their boards, hoods, poles and colors."
	)

	--------------------------------------------------------------------------------
	ui.section("Pedestrian Signals")
	ui.toggleField("Pedestrian Signals", "LightsWalk")
	ui.choiceField("Pedestrian Signal Style", "LightsWalkStyle", LIGHTS.WALKS)
	ui.toggleField("Countdown", "LightsWalkTimer")
	ui.toggleField("Push Buttons", "LightsWalkButtons")
	ui.note(
		"Signals for people crossing the road, off until you turn on Pedestrian Signals. They stand where the intersection has crosswalks "
			.. "(Junctions > Intersections). Pedestrian Signal Style: a hand and a walking person, or a red person and a green one (a country's own lights always have those two, but not Canada's and Quebec's). Countdown: how many "
			.. "seconds are left to cross. Push Buttons: a button by each crosswalk for players to press; with Lights Change set to When Someone "
			.. "Waits, the lights change for whoever presses one.",
		"Signals for people crossing the road, where there are crosswalks. Off until you turn them on."
	)

	--------------------------------------------------------------------------------
	-- (what's off has nothing else to set)
	local bikes = ui.section("Bike Signals")
	ui.toggleField("Bike Signals", "LightsBike")
	local function bike(goes: string?)
		LightsTab.only(ui, bikes, if goes then { "LightsBike", "LightsBikeGo" } else { "LightsBike" }, function(): boolean
			return S.LightsBike == true and (goes == nil or S.LightsBikeGo == goes)
		end)
	end
	ui.choiceField("Where They Stand", "LightsBikeAt", LIGHTS.BIKES_AT)
	LightsTab.wider(bikes, 24)
	bike()
	ui.choiceField("Bikes Get Green", "LightsBikeGo", LIGHTS.BIKES_GO)
	bike()
	ui.numberField("Head Start (seconds)", "LightsBikeLead", 1, 60)
	bike("Before The Cars")
	ui.numberField("Bike Green Time (seconds)", "LightsBikeGreen", 1, 600)
	bike("On Their Own")
	ui.note(
		"Signals for bikes, off until you turn on Bike Signals. They stand where a road has a bike lane (Road > Bike Lanes): small lights with a "
			.. "red, a yellow and a green bicycle. Where They Stand: Across The Intersection from the bikes that wait, By The Stop Line, right "
			.. "beside them, or Both. With no room at one of those they stand at the other; with none at all, the status says so. Bikes Get "
			.. "Green: With The Cars, they go when the cars beside them do. Before The Cars, they start first, and those cars some seconds later "
			.. "(Head Start). On Their Own, bikes go while all cars wait (Bike Green Time says how long). Bikes never have green while cars turn "
			.. "across them on a green arrow of their own. With Lights Change set to When Someone Waits, a bike that waits counts too.",
		"Signals for bikes, where a road has a bike lane. Off until you turn them on."
	)

	--------------------------------------------------------------------------------
	local warnings = ui.section("Warning Signs")
	ui.toggleField("Warning Signs Ahead", "LightsWarn")
	local function warning()
		LightsTab.only(ui, warnings, { "LightsWarn" }, function(): boolean
			return S.LightsWarn == true
		end)
	end
	ui.choiceField("Warning Sign Style", "LightsWarnStyle", SIGNS.STYLES)
	warning()
	ui.numberField("How Far Ahead (studs)", "LightsWarnAhead", 40, 2000)
	warning()
	ui.numberField("Flash Before Red (seconds)", "LightsWarnEarly", 0, 60)
	warning()
	ui.toggleField("On Both Sides Of The Road", "LightsWarnBoth")
	warning()
	ui.note(
		"Signs on the way to the lights, off until you turn on Warning Signs Ahead. Each shows a traffic light and says PREPARE TO STOP WHEN "
			.. "FLASHING: the yellow lamp on it flashes while the lights ahead are red (Working Lights, below, does that). Good for fast roads, and "
			.. "where a bend or a hill hides the lights. Warning Sign Style: the country whose signs they look like (SR Studios' own sign is the "
			.. "United States' one). How Far Ahead: how far before "
			.. "the line where cars stop they stand. On a short road they stand nearer, or there are none, and the status says so. Flash Before "
			.. "Red: how long before red the lamp starts to flash, so nobody has to brake hard. With When Someone Waits, the light stays green for "
			.. "that long, too, before it changes. On Both Sides Of The Road: a second one across from it, on one-way roads and on roads with a "
			.. "raised or grass median wide enough for it.",
		"Signs ahead of the lights with a lamp that flashes while those are red. Off until you turn them on."
	)

	--------------------------------------------------------------------------------
	local changing = ui.section("How They Change")
	ui.toggleField("Working Lights", "LightsWorking")
	ui.choiceField("Lights Change", "LightsCycle", LIGHTS.CYCLES)
	ui.numberField("Green Time (seconds)", "LightsGreen", 1, 600)
	ui.numberField("Yellow Time (seconds)", "LightsYellow", 0.5, 60)
	ui.numberField("All Red Time (seconds)", "LightsAllRed", 0, 60)
	ui.numberField("Green Arrow Time (seconds)", "LightsArrow", 1, 600)
	ui.numberField("Walk Time (seconds)", "LightsWalkTime", 1, 600)
	ui.choiceField("Turns Across Traffic", "LightsTurns", LIGHTS.TURNS)
	ui.choiceField("Which Go Together", "LightsOrder", LIGHTS.ORDERS)
	LightsTab.wider(changing, 10)
	ui.toggleField("Main Road Stays Green", "LightsMainRoad")
	ui.note(
		"Working Lights: a script in each set changes its lights while your game is played. Off, they never change. Lights Change: On A "
			.. "Timer, each road gets its turn, over and over. When Someone Waits, the lights stay as they are until a car or a player waits at "
			.. "a red one, or a player presses a button. Main Road Stays Green is for that: while nobody waits, the main road has green. Which "
			.. "Go Together: Opposite Ways Together, as at most intersections, or One Way At A Time. Turns Across Traffic (left turns, or right "
			.. "turns where you drive on the left): with Give Way, cars turn when nobody is coming. Automatic: lanes that only turn get a green "
			.. "arrow of their own (Turn Lanes, Junctions > Intersections). On Their Own Arrow: a road without such a lane gets an arrow too, "
			.. "and has green all by itself then. Flashing Arrow: the arrow of lanes that only turn flashes while the cars across from them have "
			.. "green too, and they turn when nobody is coming. The times are how long each light lasts. All Red Time: how long everyone has red "
			.. "between one green and the next. Walk Time: how long people have to start crossing. AI cars (Traffic > AI Traffic) stop at red by "
			.. "themselves, and wait through red and yellow. Scripts of your own can change all of this during the game: the top of the script "
			.. "in the lights says how.",
		"What makes the lights change while your game is played, and how long each one lasts."
	)
	ui.header("As In Some Countries", true)
	ui.numberField("Red And Yellow Before Green (seconds)", "LightsRedYellow", 0, 10)
	ui.numberField("Green Flashes Before Yellow (seconds)", "LightsGreenFlash", 0, 10)
	ui.choiceField("Walk Ends With", "LightsWalkEnd", LIGHTS.WALK_ENDS)
	ui.note(
		"Red And Yellow Before Green: how long both are on together once everyone has had red, as in the United Kingdom or Germany (0: "
			.. "never). Green Flashes Before Yellow: the last seconds of Green Time flash, as in Austria or China (0: they don't). Walk Ends "
			.. "With: what people see once Walk Time is over, till those on the road are across: a flashing hand (or red person), the green "
			.. "person flashing, the red one flashing, a yellow person, or nothing: red at once.",
		"What the lights of some countries do besides. A country picked in Template, above, sets these too."
	)

	--------------------------------------------------------------------------------
	ModelFields.section(ui, "Lights")

	ui.section("Built Traffic Lights")
	ui.button(APPLY, function()
		ui.run(function()
			local list = AddOns.selected(Selection:Get(), "light")
			if #list == 0 then
				error("Select traffic lights you've built (any part of a set) first.", 0)
			end
			AddOnBuild.again(ui, list, AddOnBuild.dressed)
			ui.setStatus(string.format("Rebuilt %d set(s) of traffic lights with the panel's settings. %s", #list, ui.status()))
		end)
	end)
	ui.button("Remove Traffic Lights From Selected Roads", function()
		ui.run(function()
			-- (those of the roads selected, and any selected themselves)
			local ids, models = {}, {}
			for _, rec in RoadData.selectedRoads(Selection:Get()) do
				ids[rec.id] = true
				table.insert(models, rec.model)
			end
			local list, has = {}, {}
			for _, rec in AddOns.selected(Selection:Get(), "light") do
				has[rec.model] = true
				table.insert(list, rec)
			end
			if #models + #list == 0 then
				error("Select a road with traffic lights (any part of it) first.", 0)
			end
			for _, rec in AddOnBuild.lightsOn(ids) do
				if not has[rec.model] then
					table.insert(list, rec)
				end
			end
			if #list == 0 then
				error("There are no traffic lights on what you've selected.", 0)
			end
			local back: any = {}
			ui.record("Remove Traffic Lights", function()
				local gone = {}
				for _, rec in list do
					if rec.model.Parent then
						RoadData.rescue(rec.model, rec.model.Parent)
					end
					rec.model.Parent = nil
					gone[rec.id] = true
				end
				back = Furniture.back(gone)
			end)
			Selection:Set(models)
			ui.setStatus(string.format("Removed the traffic lights of %d intersection(s).%s Ctrl+Z brings %s back.", #list, Furniture.returned(back),
				if next(back) then "the lights" else "them"))
		end)
	end)
	ui.note(
		"Traffic lights keep the settings they were built with. To change some, change the settings on this page, select the lights (any part of "
			.. "each set) and press " .. APPLY .. ". Remove Traffic Lights From Selected Roads takes away those of every road you've selected. "
			.. "To see what a set was built with, select it and press Use Selected Road's Settings (Build page): this page shows it then.",
		"Select lights you've built to give them these settings, or roads to take their lights away."
	)
end

return LightsTab
