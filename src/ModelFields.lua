--[[
	ModelFields: The Your Own Models section of the rail tabs, the Traffic Lights, Road Signs and Street Features tabs (section): for what's
	built there, a model of your own in place of the built-in piece (see OwnModels). Piece picks what it's for and Model one of
	those the place has (each shown in the preview as it's pointed at); buttons take in the selected model, turn it, put the
	example in the Workspace (see ModelExamples), show it in the Explorer and take it out again.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local CrossingPreview = require(script.Parent.CrossingPreview)
local Features = require(script.Parent.Features)
local LightPreview = require(script.Parent.LightPreview)
local ModelExamples = require(script.Parent.ModelExamples)
local OwnModels = require(script.Parent.OwnModels)
local RailPreview = require(script.Parent.RailPreview)
local SignPreview = require(script.Parent.SignPreview)
local StopPreview = require(script.Parent.StopPreview)
local Stops = require(script.Parent.Stops)
local StreetPreview = require(script.Parent.StreetPreview)

local S = Config.S
local save = Config.save
local KINDS = OwnModels.KINDS

local ModelFields: any = {}

-- For each piece: preview, the window it's seen in, and as (optional), what that has to show to have it in; say, what's worth knowing of a
-- model for it; on(set), what has to be on for it to be built, turned on: returns what that was, if it wasn't; and of (optional), the stops it's
-- for, where not all have it: gone from the list while none of those can be built (see Features).
local STATION, TRAM_STOP, BUS_STOP = StopPreview.Station, StopPreview["Tram Stop"], StopPreview["Bus Stop"]
local NAME = " {name} in a TextLabel shows the stop's name."
local SIGN = "All of a sign with its post, its front to the cars that are to read it."
local function turnsOn(key: string, value: any, label: string, off: any?): (any) -> string?
	return function(set: any): string?
		if set[key] == value or (off ~= nil and set[key] ~= off) then
			return nil
		end
		set[key] = value
		return string.format("%s: %s", label, if value == true then "On" else tostring(value))
	end
end
local PIECES: { [string]: any } = {
	Station = { of = { "Station" }, preview = STATION, say = "All of a station in one: this model alone, on each side Platforms has, its front to the track." .. NAME },
	TramStop = { of = { "Tram Stop" }, preview = TRAM_STOP, say = "All of a tram stop in one: this model alone, for each direction, its front to the track." .. NAME },
	BusStop = { preview = BUS_STOP, say = "All of a bus stop in one: this model alone, its front to the road, by the curb." .. NAME },
	Platform = {
		of = { "Station", "Tram Stop" }, preview = STATION,
		say = "A piece of platform, its front along it and its left side by the track. Parts as long as it stretch, shorter ones repeat; the top "
			.. "of its widest part is the floor. For stations and tram stops. Platform Edge isn't added; Platform Railings are.",
	},
	Roof = {
		of = { "Station" }, preview = STATION, on = turnsOn("StationRoof", "Canopy", "Platform Roof"),
		say = "A piece of roof with its posts, its front along the platform and its left side by the track. Long parts stretch; posts repeat.",
	},
	Building = { of = { "Station" }, preview = STATION, say = "Behind the platform, its front to it, level with its floor. Building Side picks where, with two." .. NAME },
	Shelter = { preview = BUS_STOP, say = "At bus stops, tram stops and on platforms, its front to the road or the track." .. NAME },
	Bench = { preview = STATION, say = "At stops, on platforms and in the built-in shelters, its front the way one sits." },
	Light = { of = { "Station" }, preview = STATION, on = turnsOn("StationLights", true, "Platform Lights"), say = "Along platforms, its front to the track. Lights in it work." },
	StopSign = {
		preview = BUS_STOP, on = turnsOn("StopSign", "Flag", "Stop Sign Shape", "None"),
		say = "The sign at bus and tram stops, its front to the one coming." .. NAME,
	},
	NameBoard = { of = { "Station" }, preview = STATION, on = turnsOn("StationSigns", true, "Name Boards"), say = "Along platforms, its front to the track." .. NAME },
	Track = {
		preview = RailPreview,
		say = "A piece of straight track, its front along it. Its rails are the parts named Rail: crossings, switches and bridges fit them. Parts "
			.. "as long as it stretch; sleepers repeat. Tracks and Track Spacing still count; the rest of its look is the model's.",
	},
	SwitchGear = {
		preview = RailPreview, on = turnsOn("TrackSwitchGear", "Motor", "Switch Gear", "None"),
		say = "Beside a switch, its front to the track (the preview has no switch to show it by).",
	},
	Mast = {
		preview = RailPreview, on = turnsOn("OverheadWires", true, "Overhead Wires"),
		say = "What holds the wires, its front to the track: made taller where it's too low. The arms are built by themselves.",
	},
	Signal = {
		preview = RailPreview, on = turnsOn("RailSignals", true, "Rail Signals"),
		say = "Its front to the driver. Its lamps are the parts named Red, Yellow and Green; a Model in it named Arm turns, as a semaphore's.",
	},
	BufferStop = {
		preview = RailPreview, on = turnsOn("BufferStops", "Steel Frame", "Buffer Stops", "None"),
		say = "At the end of a track, its front to the train, its back at the very end.",
	},
	CrossingSign = {
		preview = CrossingPreview, say = "What stands at a crossing, its front to the traffic. Its lamps are the parts named Red1, Red2 (and Amber).",
		on = function(set: any): string?
			return if set.CrossingLights == true then nil else turnsOn("CrossingSigns", true, "Warning Signs")(set)
		end,
	},
	Gate = {
		preview = CrossingPreview, on = turnsOn("CrossingGates", true, "Gates"),
		say = "Its front to the traffic, made lowered. What moves is the Model (or part) in it named Arm: made as long as the road asks for.",
	},
	AheadSign = {
		preview = CrossingPreview, on = turnsOn("CrossingSigns", true, "Warning Signs"), say = "On the way up to a crossing, its front to the traffic.",
	},
	TramPole = {
		preview = StopPreview["Tram Line"], on = turnsOn("TramWires", "Side Poles", "Tram Wires", "None"),
		say = "What holds a tram line's wires, its front to the tracks: made taller where it's too low.",
	},
	TrafficLight = {
		preview = LightPreview,
		say = "One light, its front to the cars that wait. Its lamps are the parts named red, yellow and green. Poles and arms are built by themselves.",
	},
	ArrowLight = {
		preview = LightPreview, on = turnsOn("LightsTurns", "Automatic", "Turns Across Traffic", "Give Way"),
		say = "A light with an arrow, for lanes that only turn. Its lamps are the parts named red, yellow and lgreen (left) or rgreen (right).",
	},
	WalkSignal = {
		preview = LightPreview, on = turnsOn("LightsWalk", true, "Pedestrian Signals"),
		say = "Its front to whoever waits to cross. What lights up are the parts named Walk and DWalk (don't walk).",
	},
	BikeSignal = {
		preview = LightPreview, on = turnsOn("LightsBike", true, "Bike Signals"),
		say = "Its front to the bikes that wait. Its lamps are the parts named red, yellow and green. What holds it is built by itself.",
	},
	LightWarning = {
		preview = LightPreview, on = turnsOn("LightsWarn", true, "Warning Signs Ahead"),
		say = "All of a sign with its post, its front to the cars that come. What flashes are the parts named Flasher.",
	},
	LightBox = {
		preview = LightPreview, on = turnsOn("LightsBox", true, "Control Box"), say = "Beside the road at a corner, its front to the road.",
	},
	RoadStopSign = { preview = SignPreview, as = { SignKind = "Stop Sign" }, say = SIGN },
	RoadYieldSign = { preview = SignPreview, as = { SignKind = "Yield Sign" }, say = SIGN },
	RoadSpeedSign = { preview = SignPreview, as = { SignKind = "Speed Limit Sign" }, say = SIGN },
	RoadReminderSign = { preview = SignPreview, as = { SignKind = "Speed Reminder Sign" }, say = SIGN },
	RoadSpeedCamera = {
		preview = SignPreview, as = { SignKind = "Speed Camera" },
		say = "All of a camera with its pole, its front to the cars that come. Its part named SCStrobe flashes.",
	},
	RoadNoEntrySign = { preview = SignPreview, as = { SignKind = "Do Not Enter Sign" }, say = SIGN },
	RoadOneWaySign = { preview = SignPreview, as = { SignKind = "One Way Sign" }, say = SIGN },
}
for kind, one in {
	StreetLamp = { "Street Lamp", "All of a street lamp, its front to the road. Lights in it work." },
	StreetTree = { "Tree", "All of a tree, on its lowest point. Each one placed is turned another way." },
	StreetBench = { "Bench", "All of a bench, its front (the way one sits) to the road." },
	TrashCan = { "Trash Can", "All of a trash can, its front to the road." },
	FireHydrant = { "Fire Hydrant", "All of a fire hydrant, its front to the road." },
	Bollard = { "Bollard", "All of a bollard, its front to the road." },
} do
	PIECES[kind] = { preview = StreetPreview["Street Furniture"], as = { FurniturePiece = one[1] }, say = one[2] }
end
ModelFields.PIECES = PIECES

-- What gives built ones the panel's settings, by tab.
local APPLY = {
	Stops = "Apply Stop Settings To Selected Stops", Rails = "Apply Rail Settings To Selected Tracks",
	Trackside = "the Apply buttons above", Crossings = "Apply To Selected Tracks", Trams = "Apply Tram Settings To Selected Lines",
	Lights = "Apply Traffic Light Settings To Selected Lights", Signs = "Apply Sign Settings To Selected Signs",
	Street = "Apply Settings To Selected Street Features",
}

-- The section for tab `tab` (see Config.RAIL.MODELS), laid out on the tab open with ui's field makers and actions (section, row,
-- control, list, button, note, refreshField, run, setStatus, shows).
function ModelFields.section(ui: any, tab: string)
	local pieces = {}
	for _, info in Config.RAIL.MODELS do
		if info.tab == tab then
			table.insert(pieces, info)
		end
	end
	local info = pieces[1]
	local function there(one: any): boolean
		local of = PIECES[one.kind].of
		for _, kind in of or {} do
			if Features.builds(kind) then
				return true
			end
		end
		return of == nil
	end
	local function builtIn(of: any): string
		return of.none or "Built-In"
	end

	ui.section("Your Own Models")
	local pieceButton = if #pieces > 1 then ui.control(ui.row("Piece"), "TextButton") else nil
	local modelButton = ui.control(ui.row(if #pieces > 1 then "Model" else info.label .. " Model"), "TextButton")
	local hint = ui.note("")
	local used = ui.note("")
	local function show()
		for _, one in if there(info) then {} else pieces do
			info = if there(info) or not there(one) then info else one
		end
		if pieceButton then
			pieceButton.Text = info.label
		end
		local name = S[info.key]
		modelButton.Text = if name == "" then builtIn(info)
			elseif OwnModels.get(info.kind, name) then name
			else name .. " (not found)"
		hint.Text = PIECES[info.kind].say
		local list = {}
		for _, one in pieces do
			if S[one.key] ~= "" then
				table.insert(list, string.format("%s: %s", one.label, S[one.key]))
			end
		end
		used.Text = if #list > 0 then "Yours in use on this page: " .. table.concat(list, "; ") .. "." else "None of yours in use on this page yet."
	end
	-- (as the place has them now: undone, say)
	table.insert(ui.shows, show)
	table.insert(Features.changed, show)
	for _, one in pieces do
		local before = ui.refreshField[one.key]
		ui.refreshField[one.key] = function()
			show()
			if before then
				before()
			end
		end
	end
	-- (a model used from now on, and what it takes for it to be built; "": the built-in one)
	local function set(name: string): string
		local was = table.clone(S)
		S[info.key] = name
		local on = PIECES[info.kind].on
		local said = if name ~= "" and on then on(S) else nil
		save()
		for k, refresh in ui.refreshField do
			if S[k] ~= was[k] then
				refresh()
			end
		end
		show()
		return if said then " (" .. said .. " now, for it to be built.)" else ""
	end
	-- (the piece in its preview window, with model `name`)
	local function preview(kind: string, name: string)
		local how = PIECES[kind]
		local changes: any = if how.as then table.clone(how.as) else {}
		changes[KINDS[kind].key] = name
		if how.on and name ~= "" then
			local was = table.clone(S)
			how.on(was)
			for k, v in was do
				if v ~= S[k] then
					changes[k] = v
				end
			end
		end
		how.preview.show(changes, string.format("%s: %s", KINDS[kind].label, if name == "" then builtIn(KINDS[kind]) else name))
	end
	-- (the piece as it is now, while none is pointed at; open: the window opened for it)
	local function idle(open: boolean?)
		local how = PIECES[info.kind]
		how.preview.show(how.as, if how.as then info.label else nil, open)
	end
	local openedIt = false
	local function opened()
		openedIt = not PIECES[info.kind].preview.isOpen()
		idle(true)
	end
	local function closed()
		if openedIt then
			PIECES[info.kind].preview.close()
		end
		openedIt = false
		PIECES[info.kind].preview.show()
	end

	if pieceButton then
		ui.list(pieceButton, {
			names = function(): { string }
				local out = {}
				for _, one in pieces do
					if there(one) then
						table.insert(out, one.label)
					end
				end
				return out
			end,
			get = function(): string
				return info.label
			end,
			entry = function(name: string): string
				for _, one in pieces do
					if one.label == name and S[one.key] ~= "" then
						return name .. ": " .. S[one.key]
					end
				end
				return name
			end,
			set = function(name: string)
				for _, one in pieces do
					if one.label == name then
						info = one
					end
				end
				show()
			end,
		})
	end
	ui.list(modelButton, {
		names = function(): { string }
			local out = OwnModels.names(info.kind)
			table.insert(out, 1, builtIn(info))
			return out
		end,
		get = function(): string
			return if S[info.key] == "" then builtIn(info) else S[info.key]
		end,
		set = function(name: string)
			local own = name ~= builtIn(info)
			local more = set(if own then name else "")
			ui.setStatus(string.format("%s is %s from now on.%s", info.label, if own then "'" .. name .. "'" elseif info.none then "left out" else "the built-in one", more))
		end,
		hover = function(name: string)
			preview(info.kind, if name == builtIn(info) then "" else name)
		end,
		leave = function()
			idle()
		end,
		opened = opened, closed = closed,
	})

	ui.button("Use Selected Model", function()
		ui.run(function()
			local picked = Config.Selection:Get()
			-- (a built stop of the kind it's all of: as it now stands)
			local built = AddOns.selected(picked, "stop")[1]
			if built and Stops.KINDS[built.name].kind == info.kind then
				picked = { Stops.asModel(built) }
			end
			local name, again = OwnModels.add(info.kind, picked)
			local more = set(name)
			ui.setStatus(string.format("%s '%s' as %s (a copy, in ServerStorage > %s > %s): what you build from now on has it.%s Built ones keep what "
				.. "they had till they're built again (%s).", if again then "Updated" else "Added", name, info.label, OwnModels.FOLDER, info.folder, more,
				APPLY[tab]))
		end)
	end)
	-- (the one picked, for a button that needs one of your own)
	local function mine(): string
		local name = S[info.key]
		if name == "" then
			error(string.format("Pick one of your own in Model first: %s is %s.", info.label, if info.none then "left out" else "the built-in one"), 0)
		elseif not OwnModels.get(info.kind, name) then
			error(string.format("'%s' isn't in this place: pick another in Model, or add it again.", name), 0)
		end
		return name
	end
	ui.button("Turn Model (a quarter turn)", function()
		ui.run(function()
			local name = mine()
			local now = OwnModels.turn(info.kind, name)
			save()
			ui.setStatus(string.format("Turned '%s' a quarter round (%d degrees from how it was made). Built ones follow when they're built again.", name, now))
		end)
	end)
	ui.button("Insert Example Model", function()
		ui.run(function()
			ui.setStatus(ModelExamples.insert(info.kind))
		end)
	end)
	ui.button("Find Model In Explorer", function()
		ui.run(function()
			local name = mine()
			Config.Selection:Set({ OwnModels.get(info.kind, name) })
			ui.setStatus(string.format("Selected '%s' in ServerStorage > %s > %s: changes made to it there count the next time it's built.", name, OwnModels.FOLDER,
				info.folder))
		end)
	end)
	ui.button("Remove Model", function()
		ui.run(function()
			local name = mine()
			OwnModels.remove(info.kind, name)
			set("")
			ui.setStatus(string.format("Removed '%s' from this place's %s models: %s from now on. (Ctrl+Z brings it back.) What's built with it stays till it's "
				.. "built again.", name, string.lower(info.label), if info.none then "none" else "the built-in one"))
		end)
	end)
	if tab == "Lights" or tab == "Signs" or tab == "Street" then
		ui.note(
			"Your own models in place of the built-in ones. Pick what you have one for in Piece, select it in the Workspace (a Model, a part or a "
				.. "mesh) and press Use Selected Model: a copy goes into the place's library (ServerStorage > RoadBuilderModels) and is used from "
				.. "then on. Model lists all you've added for that piece, and goes back to the built-in one. Pointing at one shows it in the "
				.. "preview. The front of a model is the front of its pivot (-Z): if it comes out facing the wrong way, Turn Model turns it a "
				.. "quarter round. Insert Example Model puts the built-in one in the Workspace, labelled, to change or to measure by. Adding a "
				.. "model again under the same name updates it. What you've built keeps the models it was built with. Does your model have meshes, "
				.. "and is your game for other people too? Then allow them to use those meshes (each mesh's Permissions page in the Creator "
				.. "Dashboard), or they won't see them.",
			"Select your model, press Use Selected Model. Insert Example Model gives you one to edit."
		)
		show()
		return
	end
	ui.note(
		"Your own models in place of the built-in pieces. Pick what you have one for in Piece, select it in the Workspace (a Model, a "
			.. "part or a mesh) and press Use Selected Model: a copy goes into the place's library (ServerStorage > RoadBuilderModels) and is "
			.. "used from then on. Model lists all you've added for that piece, and goes back to the built-in one; pointing at one shows it "
			.. "in the preview. A model stands on its lowest point, its pivot's front (-Z) the way the line above says: Turn Model turns it a "
			.. "quarter round if it comes out facing the wrong way. Insert Example Model puts the built-in one in the Workspace as a model, "
			.. "labelled, to change or measure by; or change a built stop by hand, select it and use that as a whole one. Adding a model "
			.. "again under the same name updates it. Every stop, track and line keeps "
			.. "the models it was built with; templates remember them by name. Scripts and lights in a model stay in it; anything with the "
			.. "attribute RoadMode = Ignore is left out.",
		"Select your model, press Use Selected Model. Insert Example Model gives you one to edit."
	)
	show()
end

return ModelFields
