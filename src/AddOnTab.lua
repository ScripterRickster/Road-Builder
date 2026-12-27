--[[
	AddOnTab: The panel's Trams tab (tramsTab) and its Stations / Stops tab (stopsTab), built apart from buildPanel (at the type
	checker's budget): what a tram line along streets is made of (see Trams), and stations, tram stops and bus stops (see
	Stops); their templates (see SettingTemplates) and models of your own for them (see ModelFields); and the buttons laying a line
	along whole roads, and giving built lines and stops the panel's settings.
]]

local Config = require(script.Parent.Config)
local AddOnBuild = require(script.Parent.AddOnBuild)
local AddOns = require(script.Parent.AddOns)
local ModelFields = require(script.Parent.ModelFields)
local RoadData = require(script.Parent.RoadData)
local SettingTemplates = require(script.Parent.SettingTemplates)
local StopPreview = require(script.Parent.StopPreview)

local RAIL = Config.RAIL

local AddOnTab: any = {}

-- The Trams tab, laid out on the tab open with ui's field makers and actions (see RailTab.railsTab).
function AddOnTab.tramsTab(ui: any)
	ui.section("Tram Lines")
	ui.previewButton("Tram Preview", StopPreview["Tram Line"])
	ui.choiceField("Tracks", "TramTracks", RAIL.TRAM_TRACKS)
	ui.choiceField("Run Along", "TramPosition", RAIL.TRAM_PLACES)
	ui.numberField("Turn Radius (at most)", "TramTurnRadius", 8, 400)
	ui.numberField("Tram Gauge (between the rails)", "TramGauge", 1, 20)
	ui.numberField("Tram Rail Width", "TramRailWidth", 0.05, 2)
	ui.materialField("Tram Rail Material", "TramRailMaterial", RAIL.MATERIALS)
	ui.colorField("Tram Rail Color", "TramRailColor")
	ui.button("Lay Tram Tracks Along Selected Roads", function()
		ui.run(function()
			local roads = RoadData.selectedRoads(Config.Selection:Get())
			if #roads == 0 then
				error("Select a built road (any part of one; not a ramp or roundabout) first.", 0)
			end
			local said = {}
			local made = AddOnBuild.several(ui, "Lay Tram Tracks", function()
				for _, rec in roads do
					-- (Rebuild Last Road builds the last of them)
					ui.built(AddOnBuild.tram(ui, { rec.points[1], rec.points[#rec.points] }, rec.id, nil))
					table.insert(said, ui.status())
				end
			end)
			ui.setStatus((if #roads > 1 then string.format("Laid a tram line along each of %d roads. %s", #roads, said[#said]) else said[1]) .. made)
		end)
	end)
	ui.note(
		"Tram tracks along your streets. On the Build tab set Build to Tram Line and click along the streets it should follow: it "
			.. "runs in the lanes between, turning at intersections by the shortest way, its rails flush in the road. Or select "
			.. "roads and press Lay Tram Tracks Along Selected Roads: tracks all along each. Tracks: one each way, or one. Run "
			.. "Along: the lanes nearest the middle (Inner), nearest the curbs (Outer), or the middle of the road, for a wide flat "
			.. "median; clear of barriers, posts and curbs between lanes, shifted over a little if need be. It turns round a curve Turn Radius wide, tighter where the pavement leaves no more room: a wider Corner "
			.. "Radius (Intersections tab) helps. Build a road it runs along again and the tracks follow. To leave the street, start "
			.. "a railway on the line's end (Build: Railway, Track Bed: Grass or Street).",
		"Tram tracks along streets: set Build to Tram Line and click along them, or use the button for whole roads."
	)

	SettingTemplates.section(ui, "Tram Templates", { "Tram" }, "Apply Tram Settings To Selected Tram Lines")

	ui.section("Track Paving")
	ui.choiceField("Track Paving", "TramPaving", RAIL.TRAM_PAVINGS)
	ui.materialField("Track Paving Material", "TramPavingMaterial", RAIL.MATERIALS)
	ui.colorField("Track Paving Color", "TramPavingColor")
	ui.note(
		"None (the default): the rails lie in the road as it is. Under Each Track: a strip of paving of its own along each track, "
			.. "under the road's markings. Across Both Tracks: that, and between the two. Cobblestone, Concrete or Grass suit it. None "
			.. "is laid where the road is banked.",
		"A strip of paving along the tracks: concrete, cobbles, grass. None until you pick one."
	)

	ui.section("Tram Wires")
	ui.choiceField("Tram Wires", "TramWires", RAIL.TRAM_WIRES)
	ui.numberField("Tram Wire Height (over the road)", "TramWireHeight", 6, 100)
	ui.numberField("Pole Spacing", "TramPoleSpacing", 20, 200)
	ui.choiceField("Pole Style", "TramPoleStyle", RAIL.POLE_STYLES)
	ui.materialField("Pole Material", "TramPoleMaterial", RAIL.MATERIALS)
	ui.colorField("Pole Color", "TramPoleColor")
	ui.note(
		"None (the default). Span Wires: hung from wires across the street between poles on both sidewalks. Side Poles: from arms "
			.. "on poles along one side (both, where the tracks run along the curbs). Center Poles: from poles between the two "
			.. "tracks, or beside them where there's no room between (or only one). Round turns the wires are held out to poles at the corners. Poles stand beside the road, "
			.. "clear of the streets it meets; beside a bridge with no sidewalk, on brackets off its side. Wires As and Wire Color are on the "
			.. "Wires / Signals tab.",
		"Overhead wires for trams: across the street, on side arms, or on poles between the tracks. None until picked."
	)

	ModelFields.section(ui, "Trams")

	ui.pieces(ui.section, { { "Tram Rails Built From", "TracksAs" }, { "Tram Wires Built From", "TracksideAs" } },
		"a tram line's rails, paving, wires and poles are", "Railway tracks go by the same two.")

	ui.section("Built Tram Lines")
	ui.button("Apply Tram Settings To Selected Tram Lines", function()
		ui.run(function()
			local list = AddOns.selected(Config.Selection:Get(), "tram")
			if #list == 0 then
				error("Select a built tram line (any part of one) first.", 0)
			end
			-- (this tab's: Wires As and Wire Color are on another)
			AddOnBuild.again(ui, list, function(rec: any): any
				local set = table.clone(rec.settings)
				for _, k in RAIL.TRAM_KEYS do
					if not RAIL.ELSEWHERE[k] then
						set[k] = Config.S[k]
					end
				end
				return set
			end)
			ui.setStatus(string.format("Rebuilt %d tram line(s) with the panel's Trams settings. %s", #list, ui.status()))
		end)
	end)
	ui.note(
		"Gives the selected tram lines (any part of each) the settings on this tab, laying them again where they run. Rebuild Selected "
			.. "Roads (current settings), Build tab, gives them Wires As and Wire Color (Wires / Signals tab) too.",
		"Give the selected tram lines these settings, laying them again."
	)
end

-- The Stations / Stops tab, laid out on the tab open.
function AddOnTab.stopsTab(ui: any)
	SettingTemplates.section(ui, "Stop Templates", { "Station", "Tram Stop", "Bus Stop" }, "Apply Stop Settings To Selected Stops")

	ui.section("Stations")
	ui.previewButton("Station Preview", StopPreview.Station)
	ui.textField("Station Name", "StationName", "Station")
	ui.choiceField("Platforms", "StationSides", RAIL.STATION_SIDES)
	ui.numberField("Platform Length", "StationLength", 12, 2000)
	ui.numberField("Platform Width", "StationWidth", 3, 100)
	ui.numberField("Platform Height (over the rails)", "StationHeight", 0, 30)
	ui.choiceField("Platform Ends", "StationEnds", RAIL.STATION_ENDS)
	ui.choiceField("Platform Edge", "StationEdge", RAIL.STOP_EDGES)
	ui.toggleField("Platform Railings", "StationRailing")
	ui.choiceField("Platform Roof", "StationRoof", RAIL.STATION_ROOFS)
	ui.numberField("Shelters Per Platform", "StationShelters", 0, 40, true)
	ui.toggleField("Benches", "StationBenches")
	ui.toggleField("Platform Lights", "StationLights")
	ui.toggleField("Name Boards", "StationSigns")
	ui.note(
		"On the Build tab set Build to Station, press Place Stations and click on a railway track where each goes. Platforms: on "
			.. "both sides of the track, one (left or right, the way the track was laid), or between two tracks laid with room for it "
			.. "(Track Spacing 20 or more). They follow the track's bends and slopes, down to the ground on walls, or on columns "
			.. "where it's far below. Platform Ends: a ramp or stairs down, or none. Platform Roof: Shelters (as many as you set), a "
			.. "Canopy all along, or none. Each station keeps its own name and settings: change them before you place the next.",
		"Stations: set Build to Station and click on a railway track. Name and settings are kept with each one."
	)

	ui.section("Tram Stops")
	ui.previewButton("Tram Stop Preview", StopPreview["Tram Stop"])
	ui.textField("Tram Stop Name", "TramStopName", "Tram Stop")
	ui.choiceField("Tram Platforms", "TramStopSides", RAIL.TRAM_STOP_SIDES)
	ui.numberField("Tram Platform Length", "TramStopLength", 8, 600)
	ui.numberField("Tram Platform Width", "TramStopWidth", 3, 40)
	ui.numberField("Tram Platform Height (over the road)", "TramStopHeight", 0.1, 2.9)
	ui.choiceField("Tram Platform Edge", "TramStopEdge", RAIL.STOP_EDGES)
	ui.toggleField("Tram Stop Shelter", "TramStopShelter")
	ui.toggleField("Tram Stop Bench", "TramStopBench")
	ui.toggleField("Tram Stop Railing (by traffic)", "TramStopRailing")
	ui.note(
		"Set Build to Tram Stop, press Place Tram Stops and click on a street a tram line runs along. A low platform with a ramp at "
			.. "each end goes beside each track, for each direction (or only the side you click on). Where the tracks run by the curb "
			.. "it reaches out to the sidewalk; on a wide road it's an island beside them, a lane left behind it for traffic. Keep "
			.. "it clear of intersections and tight bends.",
		"Tram stops: set Build to Tram Stop and click on a street with a tram line."
	)

	ui.section("Bus Stops")
	ui.previewButton("Bus Stop Preview", StopPreview["Bus Stop"])
	ui.textField("Bus Stop Name", "BusStopName", "Bus Stop")
	ui.numberField("Bus Stop Length", "BusStopLength", 6, 400)
	ui.toggleField("Bus Stop Shelter", "BusStopShelter")
	ui.toggleField("Bus Stop Bench", "BusStopBench")
	ui.choiceField("Bus Stop Marking", "BusStopMarking", RAIL.BUS_MARKINGS)
	ui.note(
		"Set Build to Bus Stop, press Place Bus Stops and click on the side of a road where each goes. It stands on the sidewalk "
			.. "there, or on a pad of its own beside a road without one, its sign at the end buses pull up to. Bus Stop Marking: a "
			.. "yellow box on the road by it, with BUS STOP in it if you like; None until you pick one.",
		"Bus stops: set Build to Bus Stop and click on the side of a road."
	)

	ui.section("Shelters And Signs")
	ui.choiceField("Shelter Walls", "StopShelterStyle", RAIL.SHELTER_STYLES)
	ui.numberField("Shelter Length", "StopShelterLength", 5, 60)
	ui.choiceField("Stop Sign Shape", "StopSign", RAIL.STOP_SIGNS)
	ui.colorField("Sign Color", "StopSignColor")
	ui.colorField("Shelter Frame Color", "StopFrameColor")
	ui.colorField("Shelter Roof Color", "StopRoofColor")
	ui.colorField("Shelter Wall Color", "StopWallColor")
	ui.materialField("Platform Material", "StopFloorMaterial", RAIL.MATERIALS)
	ui.colorField("Platform Color", "StopFloorColor")
	ui.note(
		"How the furniture of every kind of stop looks. Shelter Walls: Glass, Solid (in Shelter Wall Color), or Open (a roof on "
			.. "posts). Stop Sign Shape is the sign at tram and bus stops; the colors are for all of them. A station's canopy takes "
			.. "Shelter Roof Color.",
		"The look of shelters, signs and platforms, for all three kinds of stop."
	)

	ModelFields.section(ui, "Stops")
	ui.choiceField("Building Side", "StationBuildingSide", RAIL.BUILDING_SIDES)
	ui.note("Building Side: which side of its track a station's building (Piece: Station Building) is on, where it has platforms on both.")

	ui.pieces(ui.section, { { "Stops Built From", "StopsAs" } }, "stations, tram stops and bus stops are")

	ui.section("Built Stops")
	ui.button("Apply Stop Settings To Selected Stops", function()
		ui.run(function()
			local list = AddOns.selected(Config.Selection:Get(), "stop")
			if #list == 0 then
				error("Select a built station, tram stop or bus stop (any part of one) first.", 0)
			end
			AddOnBuild.again(ui, list, Config.S)
			ui.setStatus(string.format("Rebuilt %d stop(s) with the panel's settings. %s", #list, ui.status()))
		end)
	end)
	ui.note(
		"Gives the selected stations, tram stops and bus stops (any part of each) the settings on this tab, their names too, building "
			.. "each again where it stands. To move one, move its model along the track or road and press Rebuild Selected Roads "
			.. "(Build tab): it lines up with that again.",
		"Give the selected stops these settings, building them again where they stand."
	)
end

return AddOnTab
