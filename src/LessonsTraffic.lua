--[[
	LessonsTraffic: The tutorial's lessons (see Tutorial, which says how a lesson is written): Traffic, and Everything Else.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local Features = require(script.Parent.Features)
local LightLinks = require(script.Parent.LightLinks)
local LightsTab = require(script.Parent.LightsTab)
local RoadData = require(script.Parent.RoadData)
local Routes = require(script.Parent.Routes)
local SettingTemplates = require(script.Parent.SettingTemplates)
local SignsTab = require(script.Parent.SignsTab)
local Traffic = require(script.Parent.Traffic)
local Walks = require(script.Parent.Walks)

local S = Config.S
local DEFAULTS = Config.DEFAULTS
local Selection = Config.Selection
local CollectionService = Config.CollectionService
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

-- T: the tutorial (its helpers); ui: the panel, as it's given that.
return function(T: any, ui: any): { any }
	--------------------------------------------------------------------------------
	-- What there is in the place (asked for four times a second, so none of it may take long)
	--------------------------------------------------------------------------------

	-- The roads (RoadData.storedRoads), or the traffic lights (AddOns.stored): read again only once what's in their folder is something else.
	local seen: { any }, known: { [string]: any } = {}, {}
	local function there(what: string): any
		local folder = workspace:FindFirstChild(Config.ROADS_FOLDER)
		local now = if folder then folder:GetChildren() else {}
		local same = #now == #seen
		for i, m in now do
			same = same and seen[i] == m
		end
		if not same then
			seen, known = now, {}
		end
		known[what] = known[what] or (if what == "roads" then RoadData.storedRoads() else AddOns.stored("light"))
		return known[what]
	end
	local function has(rec: any, key: string): any
		local v = rec.settings[key]
		return if v == nil then DEFAULTS[key] else v
	end
	local function generated(rec: any): boolean
		return has(rec, "Style") == "Generated"
	end
	-- Whether a road is there: any; one that can have sidewalks ("plain": it isn't built from a model); or one that has some ("walks").
	local function anyRoad(how: string?): boolean
		for _, rec in there("roads") do
			local yes = how == nil or (generated(rec) and not rec.ramp and not rec.roundabout)
			if yes and (how ~= "walks" or has(rec, "LeftSidewalk") or has(rec, "RightSidewalk")) then
				return true
			end
		end
		return false
	end
	-- Whether two roads meet somewhere: any two; one of them not built from a model ("plain"); with crosswalks ("walks"); with a bike lane ("bikes"); or
	-- without traffic lights ("bare").
	local function meet(how: string?): boolean
		local recs = there("roads")
		local function crossed(rec: any): boolean
			local walks = has(rec, "Crosswalks")
			return generated(rec) and (walks == "Always" or (walks ~= "Never" and (has(rec, "LeftSidewalk") or has(rec, "RightSidewalk"))))
		end
		local function lit(a: string, b: string): boolean
			for _, light in there("light") do
				if table.find(light.on or {}, a) and table.find(light.on or {}, b) then
					return true
				end
			end
			return false
		end
		for id, rec in recs do
			for _, other in if rec.ramp or rec.roundabout then {} else rec.joins or {} do
				local o = recs[other]
				if not o or o.ramp or o.roundabout then
					continue
				end
				local yes = how == nil or (how == "walks" and (crossed(rec) or crossed(o))) or (how == "bare" and not lit(id, other))
					or (how == "plain" and (generated(rec) or generated(o)))
				for _, one in if how == "bikes" then { rec, o } else {} do
					yes = yes or (generated(one) and (has(one, "LeftBikeLane") or has(one, "RightBikeLane")))
				end
				if yes then
					return true
				end
			end
		end
		return false
	end
	-- The road (its model) that what's selected is a part of; or nil, and what to say then.
	local function chosen(): (any, string?)
		local first = T.selected()
		local at = first
		while at and at ~= workspace and at ~= game do
			if at:IsA("Model") and type(at:GetAttribute(RoadData.DATA_ATTR)) == "string" then
				return at, nil
			end
			at = at.Parent
		end
		return nil, if first then string.format("Selected: '%s'. That's no road you've built.", first.Name) else "Nothing is selected yet."
	end
	-- How many roads are selected (any part of each).
	local function chosenRoads(): number
		local list = {}
		for _, inst in Selection:Get() do
			local at = inst
			while at and at ~= workspace and at ~= game do
				if at:IsA("Model") and type(at:GetAttribute(RoadData.DATA_ATTR)) == "string" and not table.find(list, at) then
					table.insert(list, at)
				end
				at = at.Parent
			end
		end
		return #list
	end
	-- The script that drives the cars, where the panel puts it; and whether it has all that's set on the panel.
	local function driver(): any
		for _, d in ServerScriptService:GetDescendants() do
			if d:IsA("Script") and d:GetAttribute("RoadBuilderTraffic") ~= nil then
				return d
			end
		end
		return nil
	end
	local function updated(): boolean
		local it = driver()
		for name, key in if it then Config.TRAFFIC.DRIVER else {} do
			if it:GetAttribute(name) ~= S[key] then
				return false
			end
		end
		return it ~= nil
	end
	-- The models in the folder in ServerStorage that's called so.
	local function modelsIn(name: string): { any }
		local folder, list = ServerStorage:FindFirstChild(name), {}
		for _, d in if folder then folder:GetChildren() else {} do
			if d:IsA("Model") then
				table.insert(list, d)
			end
		end
		return list
	end

	--------------------------------------------------------------------------------
	-- The panel
	--------------------------------------------------------------------------------

	-- What a field shows.
	local function shows(tab: string, label: string): string
		local row = T.row(tab, label)
		local b = row and T.find(row, function(d): boolean
			return d:IsA("TextButton") or d:IsA("TextBox")
		end)
		return if b then b.Text else ""
	end
	-- Whether all that the template picked on a tab fills in is set so (but its colors, which are tables).
	local function applied(tab: string): boolean
		local how, name = SettingTemplates.KINDS[tab], shows(tab, "Template")
		for _, t in SettingTemplates.all(how) do
			if name == t.name .. (if t.own then " (yours)" else "") then
				for k, v in SettingTemplates.settingsOf(how, t) do
					if type(v) ~= "table" and S[k] ~= v then
						return false
					end
				end
				return true
			end
		end
		return false
	end
	-- A tool one clicks into the viewport with, which stays on till its button is pressed again: a step that has it turned off, if it's still on.
	local function putAway(tab: string, stop: string, start: string, what: string): any
		local function on(): boolean
			return T.button(tab, "^" .. stop) ~= nil
		end
		return {
			title = "Stop Placing",
			tab = tab,
			text = string.format("Press [%s|%s]. As long as that's on, each click in the 3D view puts up %s.", stop, start, what),
			when = on,
			done = function(): boolean
				return not on()
			end,
		}
	end

	--------------------------------------------------------------------------------
	-- What some of them need first: each step is there only where it's missing
	--------------------------------------------------------------------------------

	-- (before a step that has a road built, where Build is set to something else)
	local function toRoad(ok: () -> boolean): any
		return {
			title = "Set What To Build",
			tab = "Build",
			text = "Set [Build] to Road: that's what you build next.",
			when = function(): boolean
				return not ok() and ui.kind() ~= "Road"
			end,
			done = function(): boolean
				return ui.kind() == "Road"
			end,
		}
	end
	-- How far along a road is that takes so many points; none: what's said while there are none.
	local function placing(points: number, none: string?): string
		local n = T.placed()
		return if ui.kind() ~= "Road" then "Set Build to Road first."
			elseif n == 0 and none then none
			elseif n < points then string.format("Points placed: %d of %d.", n, points)
			else string.format("Points placed: %d. Now press Build Road From Placed Points.", n)
	end
	-- Two steps: a road built (two: a second one across it), unless ok() says that what's needed is there. why: what for, a sentence.
	local function aRoad(title: string, why: string, two: boolean, ok: () -> boolean): (any, any)
		return toRoad(ok), {
			title = title,
			tab = "Build",
			text = why .. " Press [Place Road Points|Stop Placing Points], click 2 places on the ground" .. (if two then "" else ", far apart")
				.. ", then press [Build Road From Placed Points]." .. (if two then " Do that once more, for a road across the first one." else ""),
			when = function(): boolean
				return not ok()
			end,
			done = function(): boolean
				return ok()
			end,
			progress = function(): string
				local first = next(there("roads"))
				return placing(2, if not (two and first) then nil
					elseif meet() then "Your roads meet only where there are traffic lights. Build one more, across another place."
					elseif next(there("roads"), first) then "Your roads don't meet anywhere yet. Build one that goes across another."
					else "One road is there. Now one that goes across it.")
			end,
		}
	end
	-- Sidewalks turned on for the roads built next (why: what for, a sentence), where they're missing; and Road Style set so that roads have any.
	local function sidewalks(why: string, missing: () -> boolean): (any, any)
		return {
			title = "Set The Road Style",
			tab = "Road",
			text = "Set [Road Style] to Generated: such roads can have sidewalks.",
			when = function(): boolean
				return missing() and S.Style ~= "Generated"
			end,
			done = function(): boolean
				return S.Style == "Generated"
			end,
		}, {
			title = "Sidewalks First",
			tab = "Sidewalks",
			text = why .. " Turn on [Left Sidewalk] and [Right Sidewalk].",
			when = missing,
			done = function(): boolean
				return S.LeftSidewalk and S.RightSidewalk
			end,
			progress = function(): string?
				return if S.LeftSidewalk then "Now the right one." elseif S.RightSidewalk then "Now the left one." else nil
			end,
		}
	end
	-- Traffic nodes (first: the lesson that's about them, so it's always there; its text begins with that).
	local function nodes(first: string?): any
		return {
			title = "Show Cars The Way",
			tab = "AI Traffic",
			text = (first or "Cars need markers to drive by.") .. " Press [Make Traffic Nodes On All Roads]: that puts small markers along every lane, which "
				.. "you don't see in the game. Roads you build later get theirs by themselves.",
			when = if first then nil else function(): boolean
				return Traffic.found() == nil
			end,
			done = function(): boolean
				return Traffic.found() ~= nil
			end,
		}
	end
	local function addScript(first: boolean): any
		return {
			title = "Add The Script",
			tab = "AI Traffic",
			text = "Press [Add Traffic Script]. It drives the cars, and brings some example cars if you have none. Does Studio ask whether Road Builder may "
				.. "write scripts? Allow it, then press the button once more.",
			when = if first then nil else function(): boolean
				return driver() == nil
			end,
			done = function(): boolean
				return driver() ~= nil
			end,
		}
	end
	local PLAY = "Press Play (F5), at the top of Studio"

	--------------------------------------------------------------------------------
	-- Traffic lights
	--------------------------------------------------------------------------------

	local country
	do
		local TAB = "Traffic Lights"
		local kind, cross = aRoad("Two Roads That Cross", "You'll have traffic lights as in your own country. They stand where roads meet.", true, meet)
		-- (the country's template that's picked, if it's one)
		local function chosenOne(): any
			local name = shows(TAB, "Template")
			for _, t in SettingTemplates.all(SettingTemplates.KINDS[TAB]) do
				if t.drives and t.name == name then
					return t
				end
			end
			return nil
		end
		country = {
			id = "country-lights",
			group = "Traffic",
			title = "Lights Like In Your Country",
			words = "uk british england london europe germany france japan australia canada signal stoplight style color blue green amber preset template",
			tabs = { TAB },
			learned = "You can have traffic lights as in any of these countries, in their own colors, changing as they do there.",
			steps = {
				kind, cross,
				{
					title = "Pick Your Country",
					tab = TAB,
					text = "You'll have traffic lights as in your own country. Click [Template] and pick it: under Countries they go by the alphabet. Point at "
						.. "one to see its lights in the preview.",
					done = function(): boolean
						return chosenOne() ~= nil
					end,
				},
				{
					title = "Set It All At Once",
					tab = TAB,
					text = "Press [Apply Template]. Now all of it is set as there: the lights and their colors, where they stand and how they change.",
					done = function(): boolean
						return chosenOne() ~= nil and applied(TAB)
					end,
					progress = function(): string?
						return if chosenOne() then nil else "Pick a country in Template first."
					end,
				},
				{
					title = "Put Them Up",
					tab = TAB,
					text = "Press [Place Traffic Lights|Stop Placing Traffic Lights], then click the middle of an intersection. If there are lights already, "
						.. "these take their place.",
					start = function(st: any)
						st.n = LightsTab.count
					end,
					done = function(st: any): boolean
						return LightsTab.count > st.n
					end,
					progress = function(): string?
						return if T.button(TAB, "^Stop Placing") then "Now click where two roads meet." else nil
					end,
				},
				putAway(TAB, "Stop Placing Traffic Lights", "Place Traffic Lights", "traffic lights"),
				{
					title = "With Your Own Models",
					tab = TAB,
					text = "Have you made lights of your own? Select one and press [Use Selected Model]: yours come before any country's. To keep it all for "
						.. "other places, type a name in [New Template Name] and press [Save As Template].",
				},
			},
		}
	end

	local lights
	do
		-- (whether it was this lesson that had them turned on)
		local gaveBikes = false
		local style, walks = sidewalks("You'll put up traffic lights, with signals for people and for bikes. People cross where roads have sidewalks.",
			function(): boolean
				return not meet("walks") and (not meet() or meet("plain"))
			end)
		local kind, cross = aRoad("Two Roads That Cross", "Traffic lights stand where roads meet.", true, meet)
		lights = {
			id = "lights",
			group = "Traffic",
			title = "Traffic Lights",
			words = "signal stoplight street light lamp red green pedestrian walk crossing button bicycle cyclist country",
			tabs = { "Traffic Lights" },
			learned = "You can put up traffic lights wherever roads meet. AI cars stop at them by themselves.",
			steps = {
				style, walks,
				{
					title = "And A Bike Lane",
					tab = "Bike Lanes",
					text = "Turn on [Right Bike Lane]. The roads you build now have one, and bike signals stand where it comes to the lights.",
					when = function(): boolean
						return not meet()
					end,
					start = function()
						gaveBikes = gaveBikes or not S.RightBikeLane
					end,
					done = function(): boolean
						return S.RightBikeLane
					end,
				},
				kind, cross,
				{
					title = "Crosswalks For People",
					tab = "Sidewalks",
					text = "Where your roads meet there are no crosswalks yet. Click one of those roads, then the other with Ctrl held down, and press [Apply "
						.. "Sidewalk Settings To Selected Roads].",
					when = function(): boolean
						return meet("plain") and not meet("walks")
					end,
					done = function(): boolean
						return meet("walks")
					end,
					progress = function(): string?
						local n = chosenRoads()
						return if n == 0 then "No road is selected yet." elseif n == 1 then "1 road is selected. Now the other one, with Ctrl held down."
							else string.format("%d roads are selected. Now press the button.", n)
					end,
				},
				{
					title = "Signals For People",
					tab = "Traffic Lights",
					text = "You'll put up traffic lights that have signals for people, too. Turn on [Pedestrian Signals]: they stand at the crosswalks.",
					done = function(): boolean
						return S.LightsWalk
					end,
				},
				{
					title = "Signals For Bikes",
					tab = "Traffic Lights",
					text = "Turn on [Bike Signals]: red, yellow and green bicycles, where a road with a bike lane comes in.",
					when = function(): boolean
						return meet("bikes")
					end,
					done = function(): boolean
						return S.LightsBike
					end,
				},
				{
					title = "Put Them Up",
					tab = "Traffic Lights",
					text = "Press [Place Traffic Lights|Stop Placing Traffic Lights], then click the middle of the intersection. Does Studio ask whether Road "
						.. "Builder may write scripts? Allow it, then click there once more: a script changes the lights in your game.",
					start = function(st: any)
						st.n = LightsTab.count
					end,
					done = function(st: any): boolean
						return LightsTab.count > st.n
					end,
					progress = function(): string?
						return if T.button("Traffic Lights", "^Stop Placing") then "Now click where two roads meet." else nil
					end,
				},
				putAway("Traffic Lights", "Stop Placing Traffic Lights", "Place Traffic Lights", "traffic lights"),
				{
					title = "See Them Change",
					tab = "Traffic Lights",
					text = PLAY .. ", and watch the lights. Press Stop to come back here. For lights as in another country, pick it in [Template], press [Apply "
						.. "Template] and put them up again.",
				},
				{
					title = "Roads Without A Bike Lane",
					tab = "Bike Lanes",
					text = "All roads you build from now on get a bike lane, too. If you don't want that, turn [Right Bike Lane] off again. Sidewalks are the "
						.. "same, under Road > {Sidewalks}.",
					when = function(): boolean
						return gaveBikes and S.RightBikeLane
					end,
					done = function(): boolean
						return not S.RightBikeLane
					end,
				},
			},
		}
	end

	--------------------------------------------------------------------------------
	-- Road signs
	--------------------------------------------------------------------------------

	local signs
	do
		local STOPS = "Stop Signs On Every Road"
		local function counted(st: any)
			st.n = SignsTab.count
		end
		local function more(st: any): boolean
			return SignsTab.count > st.n
		end
		-- (where there are traffic lights, no stop signs are wanted)
		local kind, cross = aRoad("Two Roads That Cross", "You'll put up a speed limit sign, and stop signs where roads meet.", true, function(): boolean
			return meet("bare")
		end)
		signs = {
			id = "signs",
			group = "Traffic",
			title = "Road Signs",
			words = "stop yield give way speed limit reminder one way do not enter",
			tabs = { "Road Signs" },
			learned = "You can put up signs by any road. AI cars go by them.",
			steps = {
				kind, cross,
				{
					title = "Pick A Sign",
					tab = "Road Signs",
					text = "You'll put up a speed limit sign by a road, and stop signs where roads meet. Set [Sign] to Speed Limit Sign.",
					done = function(): boolean
						return S.SignKind == "Speed Limit Sign"
					end,
				},
				{
					title = "Put It Up",
					tab = "Road Signs",
					text = "Press [Place Signs|Stop Placing Signs], then click the side of a road. The sign stands there, facing the cars that come along that "
						.. "side.",
					start = counted,
					done = more,
					progress = function(): string?
						return if T.button("Road Signs", "^Stop Placing Signs") then "Now click the side of a road." else nil
					end,
				},
				{
					title = "Stop Signs For All",
					tab = "Road Signs",
					text = "An intersection gets all its signs at once. Set [Signs For An Intersection] to " .. STOPS .. ".",
					done = function(): boolean
						return S.SignAt == STOPS
					end,
				},
				{
					title = "Put Up All Of Them",
					tab = "Road Signs",
					text = "Press [Put Signs At An Intersection|Stop Putting Signs At Intersections], then click the middle of the intersection. Each road gets a "
						.. "stop sign, right where its cars stop.",
					start = counted,
					done = more,
					progress = function(): string?
						return if T.button("Road Signs", "^Stop Putting Signs") then "Now click where two roads meet." else nil
					end,
				},
				putAway("Road Signs", "Stop Putting Signs At Intersections", "Put Signs At An Intersection", "signs"),
				{
					title = "Change Or Delete Them",
					tab = "Road Signs",
					text = "Another number on a sign? Change [Speed On The Sign] (or whatever else is set on this page), select the sign and press [Apply Sign "
						.. "Settings To Selected Signs]. To delete a sign, select it and press the Delete key.",
				},
			},
		}
	end

	local cameras
	do
		local LIMIT = 40
		local kind, road = aRoad("A Road To Watch", "You'll put up a camera that catches whoever drives too fast.", false, anyRoad)
		cameras = {
			id = "cameras",
			group = "Traffic",
			title = "Catch Speeders",
			words = "speed camera radar trap flash fine money police photo",
			tabs = { "Road Signs" },
			learned = "You can put up speed cameras by any road. They flash at whoever drives too fast.",
			steps = {
				kind, road,
				{
					title = "Pick The Camera",
					tab = "Road Signs",
					text = "You'll put up a camera that catches whoever drives too fast. Set [Sign] to Speed Camera.",
					done = function(): boolean
						return S.SignKind == "Speed Camera"
					end,
				},
				{
					title = "How Fast Is Too Fast?",
					tab = "Road Signs",
					text = "Set [Speed Limit (0 = the road's)] to " .. LIMIT .. ". It catches whoever goes faster than that by more than [Over The Limit By] says.",
					done = function(): boolean
						return S.CameraLimit == LIMIT
					end,
				},
				{
					title = "Put The Camera Up",
					tab = "Road Signs",
					text = "Press [Place Signs|Stop Placing Signs], then click the side of a road: it watches the cars that come along that side. Does Studio ask "
						.. "whether Road Builder may write scripts? Allow it, then click there once more.",
					start = function(st: any)
						st.n = SignsTab.count
					end,
					done = function(st: any): boolean
						return SignsTab.count > st.n
					end,
					progress = function(): string?
						return if T.button("Road Signs", "^Stop Placing Signs") then "Now click the side of a road." else nil
					end,
				},
				putAway("Road Signs", "Stop Placing Signs", "Place Signs", "a camera"),
				{
					title = "Make Them Pay",
					tab = "Road Signs",
					text = "Want a fine? Set [Fine (0 = none)], and [Fine Is Taken From] to your money's name in leaderstats. Select the camera, press [Apply Sign "
						.. "Settings To Selected Signs], then press Play and drive past it faster than " .. (LIMIT + 10) * 2 .. " studs a second.",
				},
			},
		}
	end

	--------------------------------------------------------------------------------
	-- Cars that drive by themselves, and how
	--------------------------------------------------------------------------------

	local traffic
	do
		local kind, road = aRoad("A Road To Drive On", "You'll have cars that drive along your roads by themselves.", false, anyRoad)
		traffic = {
			id = "traffic",
			group = "Traffic",
			title = "Cars That Drive By Themselves",
			words = "ai npc vehicle automatic nodes waypoints path script driving",
			tabs = { "AI Traffic" },
			learned = "Cars drive on all your roads now. How they do it is set under Traffic > AI Cars.",
			steps = {
				kind, road,
				nodes("You'll have cars that drive by themselves."),
				addScript(true),
				{
					title = "Press Play",
					tab = "AI Traffic",
					text = PLAY .. ", and look at your road: cars come in at its ends and drive along it. No car comes? Studio's Output window (View tab) says "
						.. "why. Press Stop to come back here.",
				},
			},
		}
	end

	local cars
	do
		local TAB, WANT = "AI Cars", "Busy City"
		local kind, road = aRoad("A Road To Drive On", "You'll have your cars drive as in a busy city.", false, anyRoad)
		cars = {
			id = "cars",
			group = "Traffic",
			title = "How AI Cars Drive",
			words = "lane change headlights brake lights turn signals honk horn crash night speed town city highway rush hour closed",
			tabs = { TAB },
			learned = "You can have cars drive the way your game needs it, and more or fewer of them on any road.",
			steps = {
				kind, road, nodes(),
				{
					title = "Pick How They Drive",
					tab = TAB,
					text = "You'll have your cars drive as in a busy city, and one road busier than the others. Set [Template] to " .. WANT .. ".",
					done = function(): boolean
						return shows(TAB, "Template") == WANT
					end,
				},
				{
					title = "Apply It",
					tab = TAB,
					text = "Press [Apply Template]. More cars, closer together: they change lanes, turn on red, signal and honk. You can change each of those "
						.. "under How They Drive.",
					done = function(): boolean
						return applied(TAB)
					end,
				},
				{
					title = "Update The Script",
					tab = TAB,
					text = "Press [Update Traffic Script]: only then do the cars in your game drive that way. Press it again whenever you've changed "
						.. "something on this page.",
					done = updated,
				},
				{
					title = "Pick A Road",
					tab = TAB,
					text = "Now more traffic for one of your roads: click that road in the 3D view.",
					done = function(): boolean
						return (chosen()) ~= nil
					end,
					progress = function(): string?
						local _, why = chosen()
						return why
					end,
				},
				{
					title = "Make It Busy",
					tab = TAB,
					text = "Type 300 in [Traffic Amount (%)], then press [Apply To Selected Roads]. Three times as many cars come there. (100 is as usual, 0 is "
						.. "none at all.)",
					done = function(): boolean
						local model = chosen()
						local rec = model and RoadData.readRoad(model)
						local own = rec and rec.traffic
						return S.TrafficBusy > 100 and own ~= nil and own.busy == S.TrafficBusy
					end,
					progress = function(): string?
						return if S.TrafficBusy <= 100 then string.format("Traffic Amount is %g now.", S.TrafficBusy)
							elseif not (chosen()) then "No road is selected any more: click it again."
							else "Now press Apply To Selected Roads."
					end,
				},
				{
					title = "Press Play",
					tab = TAB,
					text = PLAY .. ", and watch them drive. For a road no car should come into, select it and press [Close Selected Roads]. [Open Selected Roads] "
						.. "lets them in again.",
				},
			},
		}
	end

	--------------------------------------------------------------------------------
	-- Emergency vehicles on a call
	--------------------------------------------------------------------------------

	local sirens
	do
		local TAB = "AI Cars"
		local kind, road = aRoad("A Road To Drive On", "You'll have a police car, an ambulance or a fire engine hurry to an emergency.", false, anyRoad)
		sirens = {
			id = "sirens",
			group = "Traffic",
			title = "Emergency Vehicles On A Call",
			words = "police ambulance fire truck engine siren els lights flash emergency 911 cop make way pull over",
			tabs = { TAB },
			learned = "Emergency vehicles drive to calls in your game now, and the other cars let them by. Players' ones too.",
			steps = {
				kind, road, nodes(),
				{
					title = "Get Some Police Cars",
					tab = TAB,
					text = "You'll have a police car, an ambulance or a fire engine hurry to an emergency. Press [Insert More Example Cars]: all three are among those.",
					done = function(): boolean
						for _, m in modelsIn(S.TrafficCarsFolder) do
							if m:GetAttribute("Kind") == "Emergency" then
								return true
							end
						end
						return false
					end,
				},
				{
					title = "Send Them Off",
					tab = TAB,
					text = "Set [Emergency Calls] to Always: then one of them is always on its way somewhere. (Often or Now And Then may suit your game better, later.)",
					done = function(): boolean
						return S.TrafficCalls == "Always" or S.TrafficCalls == "Often"
					end,
				},
				{
					title = "Let Them By",
					tab = TAB,
					text = "Set [What Others Do] to Move Over And Flash. The other cars go to the side then, and turn on their flashers while they wait.",
					done = function(): boolean
						return S.TrafficSirens and S.TrafficFlashers
					end,
				},
				{
					title = "Update The Script",
					tab = TAB,
					text = "Press [Update Traffic Script (sirens too)]: only then does it count in your game. Does Studio ask whether Road Builder may write scripts? "
						.. "Allow it, then press the button once more.",
					done = updated,
				},
				{
					title = "Press Play",
					tab = TAB,
					text = PLAY .. ". Soon one of them turns its lights on, and the others move over. To hear it, set [Siren Sound] to My Own Sound and paste a sound's ID.",
				},
				{
					title = "Players' Police Cars",
					tab = TAB,
					text = "Cars move over for a player's siren too. For one they don't notice, put this in the script that turns it on: "
						.. "car:SetAttribute(\"Siren\", true). The note under these fields says more.",
				},
			},
		}
	end

	--------------------------------------------------------------------------------
	-- Lights and signs that aren't Road Builder's
	--------------------------------------------------------------------------------

	local others
	do
		local TAB, LINK = "AI Cars", "TrafficLink"
		local kind, cross = aRoad("Two Roads That Cross", "Cars stop at traffic lights where roads meet.", true, meet)
		-- What's selected as traffic lights (see LightLinks.find): looked at again once something else is selected, or two seconds have gone by. (With no
		-- frame given to Studio meanwhile: the step would be looked at again before it's known.)
		local look: any = { at = -math.huge }
		local function found(): any
			local list = Selection:Get()
			if list[1] ~= look.first or #list ~= look.count or os.clock() - look.at > 2 then
				look = { first = list[1], count = #list, at = os.clock(), lights = {}, own = false, mixed = {}, bikes = {} }
				pcall(Config.hold, function()
					look.lights, look.own, look.mixed, look.bikes = LightLinks.find(list)
				end)
			end
			return look
		end
		others = {
			id = "others",
			group = "Traffic",
			title = "Lights And Signs You Have Already",
			words = "connect toolbox own custom system other traffic light model stop sign lamp",
			tabs = { TAB },
			learned = "AI cars stop at your own traffic lights now, and go by your own signs.",
			steps = {
				kind, cross, nodes(), addScript(false),
				{
					title = "Click Your Light",
					tab = TAB,
					text = "AI cars can stop at a traffic light that Road Builder didn't make: your own, or one from the Toolbox. Have it stand where two roads "
						.. "meet, its lamps facing the cars it's for. Then click it in the 3D view.",
					done = function(): boolean
						return #found().lights > 0
					end,
					progress = function(): string?
						local it = found()
						if not it.first then
							return "Nothing is selected yet."
						elseif (chosen()) then
							return "Selected: a road. Click your traffic light."
						elseif it.own then
							return "That one is Road Builder's own: cars stop at it already."
						elseif #it.mixed > 0 then
							return string.format("'%s' has lamps for several directions: put those for each in a Model of their own.", it.mixed[1].Name)
						elseif #it.bikes > 0 then
							return "That's a signal for bikes: cars don't go by it."
						elseif not it.first:IsDescendantOf(workspace) then
							return string.format("'%s' isn't in the Workspace: put it by the road first.", it.first.Name)
						end
						return string.format("No red and green lamp found in '%s'. Name them Red and Green.", it.first.Name)
					end,
				},
				{
					title = "Connect It",
					tab = TAB,
					text = "Press [Connect Selected Traffic Lights]. The light finds its lanes by itself: those its lamps face.",
					start = function(st: any)
						st.n = #CollectionService:GetTagged("RoadBuilderTrafficLink")
					end,
					done = function(st: any): boolean
						for _, light in found().lights do
							if light.inst:FindFirstChild(LINK) then
								return true
							end
						end
						return #CollectionService:GetTagged("RoadBuilderTrafficLink") > st.n
					end,
				},
				{
					title = "See Its Lanes",
					tab = TAB,
					text = "Press [Show Connections|Hide Connections]. A line goes from the light to each lane it's for: are they the right ones?",
					done = LightLinks.shown,
				},
				{
					title = "Wrong Lanes?",
					tab = TAB,
					text = "If they're wrong, select the light and press [Pick Lanes|Stop Picking Lanes]. Click a lane, just before the intersection, to add it or "
						.. "to take it away. Then press the button again. If they're right, press Next.",
					progress = function(): string?
						return if T.button(TAB, "^Stop Picking Lanes") then "Picking lanes. Press Stop Picking Lanes when you're done." else nil
					end,
				},
				{
					title = "Hide The Lines",
					tab = TAB,
					text = "Press [Hide Connections|Show Connections]. (Only you see those lines. They aren't in your game.)",
					done = function(): boolean
						return not LightLinks.shown()
					end,
				},
				{
					title = "Press Play",
					tab = TAB,
					text = PLAY .. ": cars wait at your light while its red lamp is lit, and drive on at green. For many lights at once there's [Connect Every "
						.. "Traffic Light]: it finds them by their names.",
				},
				{
					title = "Signs Of Your Own",
					tab = TAB,
					text = "A sign works the same way: select it, pick what it is in [Use Them As] and press [Use Selected Models As Signs]. Cars stop, yield "
						.. "or slow down for it.",
				},
			},
		}
	end

	--------------------------------------------------------------------------------
	-- A bus route, and people
	--------------------------------------------------------------------------------

	local people
	do
		local TAB = "AI Cars"
		-- (how many routes had been made as the lesson had one begun)
		local routes = 0
		local function bare(): boolean
			return not anyRoad("walks")
		end
		local style, walks = sidewalks("You'll have a bus that drives from stop to stop, and people who walk along your roads. They need sidewalks.", bare)
		local kind, road = aRoad("A Road With Sidewalks", "People need a road to walk along.", false, function(): boolean
			return anyRoad("plain")
		end)
		people = {
			id = "people",
			group = "Traffic",
			title = "Bus Routes And People",
			words = "line pedestrian npc walk walking crowd passengers stop",
			tabs = { TAB },
			learned = "Your streets have a bus and people now. Add more routes and people whenever you like.",
			steps = {
				style, walks, kind, road,
				{
					title = "Give It Sidewalks",
					tab = "Sidewalks",
					text = "None of your roads has a sidewalk yet. Click one of them in the 3D view, then press [Apply Sidewalk Settings To Selected Roads].",
					when = function(): boolean
						return bare() and anyRoad("plain")
					end,
					done = function(): boolean
						return anyRoad("walks")
					end,
					progress = function(): string?
						local model, why = chosen()
						local rec = model and RoadData.readRoad(model)
						return if not rec then why
							elseif generated(rec) then "A road is selected. Now press the button."
							else "That road is built from a model, so it can't have these sidewalks. Click another one."
					end,
				},
				nodes(),
				{
					title = "Get A Bus",
					tab = "AI Traffic",
					text = "There's no bus among your cars yet. Press [Insert Example Cars]: one of those is a bus.",
					when = function(): boolean
						local list, bus = modelsIn(S.TrafficCarsFolder), false
						for _, m in list do
							bus = bus or m:GetAttribute("Kind") == "Bus" or m:GetAttribute("Bus") == true or string.find(string.lower(m.Name), "bus") ~= nil
						end
						return #list > 0 and not bus
					end,
					done = function(): boolean
						local folder = ServerStorage:FindFirstChild(S.TrafficCarsFolder)
						return folder ~= nil and folder:FindFirstChild("City Bus") ~= nil
					end,
				},
				{
					title = "Click Where It Stops",
					tab = TAB,
					text = "You'll have a bus that drives from stop to stop. Press [New Route|Cancel This Route|Go On With This Route], then click two places on "
						.. "one lane of a road: first where it starts, then further along.",
					start = function()
						routes = Routes.count
					end,
					done = function(): boolean
						return Routes.making() >= 2 or Routes.count > routes
					end,
					progress = function(): string?
						local n = Routes.making()
						return if n == 1 then "Stops: 1 of 2. The next one: the way the cars on that lane drive."
							elseif T.button(TAB, "^Cancel This Route") then "Stops: 0 of 2. Click a lane of a road." else nil
					end,
				},
				{
					title = "Finish The Route",
					tab = TAB,
					text = "Press [Finish Route]. A bus drives from the first stop to the last, over and over.",
					done = function(): boolean
						return Routes.count > routes
					end,
				},
				{
					title = "Paths For People",
					tab = TAB,
					text = "Now for people. Press [Make Walking Paths On All Roads]: that puts markers along your sidewalks and over the crosswalks, which people "
						.. "follow.",
					done = function(): boolean
						return Walks.found() ~= nil
					end,
				},
				{
					title = "Get Some People",
					tab = TAB,
					text = "Press [Insert Example People]. That puts in four people. Everybody who walks in your game looks like one of them.",
					done = function(): boolean
						return #modelsIn(S.TrafficPeopleFolder) > 0
					end,
				},
				{
					title = "How Many",
					tab = TAB,
					text = "Type 20 in [People At Once]. As long as that's 0, nobody walks.",
					done = function(): boolean
						return S.TrafficPeople > 0
					end,
				},
				{
					title = "Update The Script",
					tab = TAB,
					text = "Press [Update Traffic Script (people too)]: only then do people walk in your game. Do so after each change on this page. "
						.. "Does Studio ask whether Road Builder may write scripts? Allow it, then press the button once more.",
					done = updated,
				},
				{
					title = "Press Play",
					tab = TAB,
					text = PLAY .. ": people walk, and the bus stops at its stops. Nobody comes? Studio's Output window (Window menu) says why. For your own people, "
						.. "select their models and press [Use Selected Models As People].",
				},
			},
		}
	end

	--------------------------------------------------------------------------------
	-- Everything else
	--------------------------------------------------------------------------------

	local templates
	do
		local TAB, OTHER = "Road Signs", "Japan"
		local HOW = SettingTemplates.KINDS[TAB]
		-- (the size of signs as the lesson began, to be put back)
		local size = DEFAULTS.SignSize
		-- The template of one's own that's called what's typed under New Template Name; and whether that's the name of a built-in one.
		local function mine(): (any, boolean)
			local name = string.match(shows(TAB, "New Template Name"), "^%s*(.-)%s*$") or ""
			for _, t in SettingTemplates.all(HOW) do
				if t.name == name then
					return if t.own then t else nil, not t.own
				end
			end
			return nil, false
		end
		templates = {
			id = "templates",
			group = "Everything Else",
			title = "Save Your Settings As Templates",
			words = "preset keep reuse style copy again another place",
			tabs = {
				"Build", "Sidewalks", "Street Features", "Bridges", "Tunnels", "Rails", "Level Crossings", "Trams", "Stations / Stops", "Traffic Lights", TAB,
				"AI Cars", "Templates",
			},
			learned = "You can keep the settings you like under a name, and have them back in any place.",
			steps = {
				{
					title = "Change Something",
					tab = TAB,
					text = "You'll save your settings under a name, to use them again later. Many pages can do that. To have something to save on "
						.. "this one, type 6 in [Sign Size].",
					start = function()
						size = S.SignSize
					end,
					done = function(st: any): boolean
						return S.SignSize == 6 or T.changed(st, "SignSize")
					end,
				},
				{
					title = "Give It A Name",
					tab = TAB,
					text = "Type a name in [New Template Name]: My Signs, for example.",
					done = function(): boolean
						local _, taken = mine()
						return not taken and string.match(shows(TAB, "New Template Name"), "%S") ~= nil
					end,
					progress = function(): string?
						local _, taken = mine()
						return if taken then "A template that comes with Road Builder has that name: take another." else nil
					end,
				},
				{
					title = "Save It",
					tab = TAB,
					text = "Press [Save As Template]. All that's set on this page is kept with the plugin now, so you have it in every place you open.",
					done = function(): boolean
						local t = mine()
						return t ~= nil and t.values.SignSize == S.SignSize
					end,
				},
				{
					title = "Take Another One",
					tab = TAB,
					text = "Set [Template] to " .. OTHER .. ", then press [Apply Template]. Now all of it is set as in Japan, and your size is gone.",
					done = function(): boolean
						return S.SignStyle == OTHER and applied(TAB)
					end,
					progress = function(): string?
						return if shows(TAB, "Template") == OTHER then "Now press Apply Template." else nil
					end,
				},
				{
					title = "Bring Yours Back",
					tab = TAB,
					text = "Set [Template] to yours: it's at the end of the list, with (yours) after its name. Then press [Apply Template], and everything is back.",
					done = function(): boolean
						return string.find(shows(TAB, "Template"), " (yours)", 1, true) ~= nil and applied(TAB)
					end,
					progress = function(): string?
						return if string.find(shows(TAB, "Template"), " (yours)", 1, true) then "Now press Apply Template." else nil
					end,
				},
				{
					title = "Put The Size Back",
					tab = TAB,
					text = "As it is now, your next signs would be that big. Set [Sign Size] back to what it was. Your template stays as you saved it.",
					done = function(): boolean
						return S.SignSize == size
					end,
					progress = function(): string?
						return string.format("It was %g.", size)
					end,
				},
				{
					title = "Keep It Or Not",
					tab = TAB,
					text = "Yours is still the one picked in the list. To throw it away, press [Delete Template]. To keep it, press Skip Step.",
					start = function(st: any)
						st.mine = shows(TAB, "Template")
					end,
					done = function(st: any): boolean
						return shows(TAB, "Template") ~= st.mine and mine() == nil
					end,
				},
				{
					title = "The Same For Roads",
					tab = "Build",
					text = "Bridges, rails, stops, traffic lights and more have templates, too. For a road, take one you've built: select it, press [Use Selected "
						.. "Road's Settings], and the next road you build is like it.",
				},
			},
		}
	end

	local fewer
	do
		local TAB = "Advanced"
		local kind, road = aRoad("A Road To Try It On", "You'll have a road that's made of far fewer parts.", false, anyRoad)
		-- (how many parts the road had before, and has now)
		local before = 0
		local function count(model: any): number
			local n = 0
			for _, d in if model then model:GetDescendants() else {} do
				n += if d:IsA("BasePart") then 1 else 0
			end
			return n
		end
		local function plain(): boolean
			return S.Style == "Generated"
		end
		local function own(): boolean
			return not plain()
		end
		-- (whether the road's made as Road Style says roads are now: what's set here is for those)
		local function fits(model: any): boolean
			local rec = RoadData.readRoad(model)
			return rec ~= nil and not rec.ramp and not rec.roundabout and generated(rec) == plain()
		end
		fewer = {
			id = "fewer-parts",
			group = "Everything Else",
			title = "Fewer Parts: Unions And MeshParts",
			words = "lag laggy performance optimize instances merge union mesh lighter faster count less parts reduce",
			tabs = { TAB },
			learned = "You can have any road made of fewer parts.",
			steps = {
				kind, road,
				{
					title = "Pick A Road",
					tab = TAB,
					text = "You'll have a road that's made of far fewer parts. Click one of your roads in the 3D view.",
					done = function(): boolean
						local model = chosen()
						before = count(model)
						return model ~= nil and fits(model)
					end,
					progress = function(): string?
						local model, why = chosen()
						local rec = model and RoadData.readRoad(model)
						return if not rec then why
							elseif rec.ramp or rec.roundabout then "That's a ramp or a roundabout. Click a road."
							elseif generated(rec) then "That road isn't built from a model: set Road Style (Road > Size And Surface) to Generated for it."
							else "That road is built from a model: set Road Style (Road > Size And Surface) to Model Template for it."
					end,
				},
				{
					title = "Merge Them",
					tab = TAB,
					text = "Press [Set All To Union]. From now on, the parts of what you build are merged into a few unions.",
					when = plain,
					done = function(): boolean
						return S.RoadAs == "Union" and S.LinesAs == "Union"
					end,
				},
				{
					title = "Turn On Union Parts",
					tab = TAB,
					text = "Turn on [Union Parts]. From now on, the parts of the roads you build from a model are merged into a few unions.",
					when = own,
					done = function(): boolean
						return S.TemplateUnionParts
					end,
				},
				{
					title = "Build Your Road Again",
					tab = TAB,
					text = "Press [Apply Piece Settings To Selected Roads]: your road is built again. It looks as before, but it's made of far fewer parts.",
					done = function(): boolean
						local model = chosen()
						return model ~= nil and model:FindFirstChildWhichIsA("UnionOperation", true) ~= nil
					end,
					progress = function(): string?
						local model = chosen()
						return if model then string.format("It has %d parts now.", count(model)) else "Your road isn't selected any more: click it again."
					end,
				},
				{
					title = "What You Have Now",
					tab = TAB,
					text = "You can't move a piece of a union by hand: change the road's settings and build it again. With Road Style on Generated, you can pick "
						.. "under Set All To Part what each kind of piece is made of: unions, MeshParts or parts.",
					progress = function(): string?
						local now = count((chosen()))
						return if before > now and now > 0 then string.format("Your road had %d parts. Now it has %d.", before, now) else nil
					end,
				},
				{
					title = "Parts Again",
					tab = TAB,
					text = "Building takes longer with unions. To build your next roads from parts again, press [Set All To Part]. The road you have stays as it "
						.. "is.",
					when = function(): boolean
						return plain() and S.RoadAs ~= "Part"
					end,
					done = function(): boolean
						return S.RoadAs == "Part"
					end,
				},
				{
					title = "Turn It Off Again",
					tab = TAB,
					text = "Building takes longer with unions. To build your next roads from parts again, turn off [Union Parts]. The road you have stays as it is.",
					when = function(): boolean
						return own() and S.TemplateUnionParts
					end,
					done = function(): boolean
						return not S.TemplateUnionParts
					end,
				},
			},
		}
	end

	local less
	do
		local TAB, PART = "Advanced", "What You Use"
		-- (the page that was turned off: as Features has it)
		local gone: any = nil
		less = {
			id = "turn-off-tabs",
			group = "Everything Else",
			title = "Turn Off What You Don't Use",
			words = "hide remove fewer less simple tidy clean basics pages tabs places panel menu sections features",
			tabs = { TAB },
			learned = "Your panel can be as short as you like, and nothing is lost.",
			steps = {
				{
					title = "Turn One Off",
					tab = TAB, part = PART,
					text = "You'll have fewer pages to look through. Here they all are: click one that you don't need. You never build tunnels? Then click "
						.. "[Tunnels]. What you've built stays as it is.",
					start = function(st: any)
						gone, st.on = nil, {}
						for _, f in Features.LIST do
							st.on[f] = Features.on(f.name)
						end
					end,
					done = function(st: any): boolean
						for _, f in Features.LIST do
							gone = gone or (if st.on[f] and not Features.on(f.name) then f else nil)
						end
						return gone ~= nil
					end,
				},
				{
					title = "Gone From The List, Too",
					tab = "Build",
					text = "The page is gone from its place's list, and what it's for is gone from the Build list. Have a look: click the button beside "
						.. "[Build].",
					when = function(): boolean
						return gone ~= nil and gone.kinds ~= nil and not Features.on(gone.name)
					end,
					done = function(): boolean
						local row = T.row("Build", "Build")
						return row ~= nil and row:FindFirstChild("List") ~= nil
					end,
					progress = function(): string?
						local list = {}
						for _, kind in if gone then gone.kinds or {} else {} do
							table.insert(list, ui.shown(kind))
						end
						return if #list > 0 then "Not in it any more: " .. table.concat(list, ", ") .. "." else nil
					end,
				},
				{
					title = "The Way Back",
					tab = "Build",
					text = "{More}, at the end of the places, says how many pages are off. Click it, then What You Use: you're back where you turn them on.",
					when = function(): boolean
						return Features.count() > 0
					end,
					done = function(): boolean
						return ui.tabs.current == TAB
					end,
				},
				{
					title = "On Again, Or Not",
					tab = TAB, part = PART,
					text = "Click the page you turned off once more: it's on again, and all on it is as you left it. If you'd rather leave it off, press Skip "
						.. "Step.",
					done = function(): boolean
						return gone ~= nil and Features.on(gone.name)
					end,
					progress = function(): string?
						return if gone then string.format("%s is off.", gone.name) else nil
					end,
					targets = function(): { any }
						return { if gone then T.control(TAB, { gone.name }) else nil }
					end,
				},
				{
					title = "Only The Basics",
					tab = TAB, part = PART,
					text = "The button beside a place's name turns off all of it. [Basics Only] leaves just what a simple road needs, and [Turn All Pages On] brings "
						.. "everything back. (Lessons about pages that are off aren't listed.)",
				},
			},
		}
	end

	local tuning
	do
		local TAB = "Advanced"
		local function bent(): boolean
			local last = ui.built()
			return last ~= nil and last.points ~= nil and #last.points >= 3
		end
		-- Whether everything that detail preset sets is set so.
		local function detail(name: string): boolean
			for k, v in Config.DETAIL_PRESETS[name] do
				if S[k] ~= v then
					return false
				end
			end
			return true
		end
		tuning = {
			id = "fine-tuning",
			group = "Everything Else",
			title = "What's Under More",
			words = "advanced settings detail quality low poly smooth curve simplify reset default notes description preset tuning closed loop circuit "
				.. "preview windows",
			tabs = { TAB },
			learned = "You know what's under More. Most roads never need it.",
			steps = {
				toRoad(bent),
				{
					title = "A Road With A Bend",
					tab = "Build",
					text = "You'll see what the settings under More do to a road. Press [Place Road Points|Stop Placing Points], click 3 places that aren't in one "
						.. "line, then press [Build Road From Placed Points].",
					when = function(): boolean
						return not bent()
					end,
					done = bent,
					progress = function(): string
						return placing(3)
					end,
				},
				{
					title = "Straight From Point To Point",
					tab = TAB, part = "Advanced Settings",
					text = "More > Path And Fine Tuning has how your points become a road, and how fine it's built. Turn off [Smooth Curves].",
					done = function(): boolean
						return not S.Smooth
					end,
				},
				{
					title = "Build It Again",
					tab = "Build",
					text = "Press [Rebuild Last Road], and look at its bend: the road goes straight from one point to the next now.",
					done = function(st: any): boolean
						return T.rebuilt(st, function(set: any): boolean
							return set.Smooth == false
						end)
					end,
				},
				{
					title = "Smooth Again",
					tab = TAB, part = "Advanced Settings",
					text = "Turn [Smooth Curves] on again: that's better for nearly every road.",
					done = function(): boolean
						return S.Smooth
					end,
				},
				{
					title = "More Detail",
					tab = TAB, part = "Presets",
					text = "Press [Detail Preset: Detailed]: bends, corners and curbs get rounder, from more parts. (Simple is the other way: as few parts as can "
						.. "be.)",
					done = function(): boolean
						return detail("Detailed") or detail("Simple")
					end,
				},
				{
					title = "Build It Once More",
					tab = "Build",
					text = "Press [Rebuild Last Road]: its bend is round again, and finer than before.",
					done = function(st: any): boolean
						return T.rebuilt(st)
					end,
				},
				{
					title = "Standard Again",
					tab = TAB, part = "Presets",
					text = "Press [Detail Preset: Standard], so that your next roads have as much detail as before. (To keep it as it is, press Skip Step.)",
					done = function(): boolean
						return detail("Standard")
					end,
				},
				{
					title = "Read Whole Notes",
					tab = TAB, part = "Descriptions",
					text = "Set [Descriptions] to Full: the grey notes under the settings say everything then, on every page. One more click makes "
						.. "them short again.",
					done = function(): boolean
						return ui.tabs.notes.full
					end,
				},
				{
					title = "Lost In Your Settings?",
					tab = TAB, part = "Advanced Settings",
					text = "Have you changed too much? Press [Reset All Settings|Click Again To Reset Every Setting] twice, and every setting on "
						.. "every page is back to how it came. Roads you've built stay as they are. You don't have to do it now.",
				},
			},
		}
	end

	-- What an earlier step builds, for those that go by it.
	local function any(): boolean
		return anyRoad()
	end
	local function two(): boolean
		return meet()
	end
	local NONE, APART = "There's no road yet", "No two roads meet yet"
	T.needs(lights, two, APART, { "Put Them Up" })
	T.needs(country, two, APART, { "Put Them Up" })
	T.needs(signs, any, NONE, { "Put It Up" })
	T.needs(signs, two, APART, { "Put Up All Of Them" })
	T.needs(cameras, any, NONE, { "Put The Camera Up" })
	T.needs(traffic, any, NONE, { "Show Cars The Way" })
	T.needs(cars, any, NONE, { "Pick A Road", "Make It Busy" })
	T.needs(sirens, any, NONE, { "Show Cars The Way" })
	T.needs(others, any, NONE, { "Show Cars The Way" })
	T.needs(people, any, NONE, { "Show Cars The Way", "Click Where It Stops", "Paths For People" })
	T.needs(fewer, any, NONE, { "Pick A Road", "Build Your Road Again" })

	return { lights, country, signs, cameras, traffic, cars, sirens, others, people, templates, fewer, less, tuning }
end
