--[[
	SettingTemplates: Templates of settings on the rail tabs, a driveway's on the Sidewalks tab, and those of the Terrain, Street Features, Traffic
	Lights, Road Signs and AI Cars tabs (section): fill in every setting of a kind at once - a railway's, a level crossing's, a tram line's, a
	station's, a tram stop's, a bus stop's, a driveway's, a speed bump's, a crosswalk's, a manhole's, a storm drain's, a cul-de-sac's, those of
	traffic lights, those of every kind of road sign together, how AI cars drive, what's done with the ground - from a built-in one or one of
	your own, saved from the panel and kept in the plugin's settings for every place. As the Bridges and Tunnels tabs' templates (see
	BridgeTab), one pointed at in the list shows in the preview window, where the kind has one. Models of your own (see OwnModels) are kept
	by name: a place without them has the built-in ones.
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)
local Features = require(script.Parent.Features)
local CrossingPreview = require(script.Parent.CrossingPreview)
local DrivewayPreview = require(script.Parent.DrivewayPreview)
local GroundPreview = require(script.Parent.GroundPreview)
local LightPreview = require(script.Parent.LightPreview)
local RailPreview = require(script.Parent.RailPreview)
local RoadData = require(script.Parent.RoadData)
local SignalStyles = require(script.Parent.SignalStyles)
local SignPreview = require(script.Parent.SignPreview)
local StopPreview = require(script.Parent.StopPreview)
local StreetPreview = require(script.Parent.StreetPreview)

local plugin = PluginRef.plugin
local S = Config.S
local DEFAULTS = Config.DEFAULTS
local RAIL = Config.RAIL
local STREET = Config.STREET
local LIGHTS = Config.LIGHTS
local SIGNS = Config.SIGNS
local TRAFFIC = Config.TRAFFIC
local GROUND = Config.GROUND
local save = Config.save

local SettingTemplates: any = {}

-- Whose traffic lights there are to pick from (Light Models): SR Studios' own, those of the world (see SignalStyles), and plain parts.
SettingTemplates.LIGHT_MODELS = { "SR Studios", table.unpack(SignalStyles.NAMES) }
table.insert(SettingTemplates.LIGHT_MODELS, "Simple Parts")

-- what each choice setting may be (one saved before a choice was renamed falls back to its default)
local CHOICES = {
	TrackBed = RAIL.BEDS, TrackRailShape = RAIL.SHAPES, TrackSwitchSet = RAIL.SWITCH_SETS, TrackSwitchGear = RAIL.SWITCH_GEARS,
	WireMasts = RAIL.WIRE_MASTS, WireMastStyle = RAIL.MAST_STYLES, SignalStyle = RAIL.SIGNAL_STYLES, SignalSide = RAIL.SIGNAL_SIDES,
	SignalWays = RAIL.SIGNAL_WAYS, SignalAspect = RAIL.SIGNAL_ASPECTS, BufferStops = RAIL.BUFFER_STYLES, BufferEnds = RAIL.BUFFER_ENDS,
	CrossingSurface = RAIL.SURFACES, CrossingStyle = RAIL.STYLES, CrossingGateType = RAIL.GATES, CrossingGatePose = RAIL.GATE_POSES,
	TramTracks = RAIL.TRAM_TRACKS, TramPosition = RAIL.TRAM_PLACES, TramPaving = RAIL.TRAM_PAVINGS, TramWires = RAIL.TRAM_WIRES,
	TramPoleStyle = RAIL.POLE_STYLES, StationSides = RAIL.STATION_SIDES, StationEnds = RAIL.STATION_ENDS, StationRoof = RAIL.STATION_ROOFS,
	StationEdge = RAIL.STOP_EDGES, StationBuildingSide = RAIL.BUILDING_SIDES, TramStopSides = RAIL.TRAM_STOP_SIDES,
	TramStopEdge = RAIL.STOP_EDGES, BusStopMarking = RAIL.BUS_MARKINGS, StopShelterStyle = RAIL.SHELTER_STYLES, StopSign = RAIL.STOP_SIGNS,
	DrivewayStyle = Config.DRIVEWAY.STYLES, DrivewayLook = Config.DRIVEWAY.LOOKS, DrivewayEdgeLine = Config.DRIVEWAY.EDGE_LINES,
	BumpStyle = STREET.BUMP_STYLES, BumpAcross = STREET.BUMP_ACROSS, BumpMarks = STREET.BUMP_MARKS, BumpLook = STREET.LOOKS,
	MidblockStyle = STREET.WALK_STYLES, MidblockLines = STREET.WALK_LINES, MidblockLook = STREET.LOOKS, ManholeShape = STREET.MANHOLE_SHAPES,
	DrainStyle = STREET.DRAIN_STYLES,
	LightsModels = SettingTemplates.LIGHT_MODELS, LightsOn = LIGHTS.HOLDERS, LightsHeads = LIGHTS.HEADS, LightsEach = LIGHTS.EACH,
	LightsWalkStyle = LIGHTS.WALKS, LightsWalkEnd = LIGHTS.WALK_ENDS, LightsCycle = LIGHTS.CYCLES,
	LightsTurns = LIGHTS.TURNS, LightsOrder = LIGHTS.ORDERS, LightsBikeAt = LIGHTS.BIKES_AT, LightsBikeGo = LIGHTS.BIKES_GO,
	LightsWarnStyle = SIGNS.STYLES, SignStyle = SIGNS.STYLES, SignPost = SIGNS.POSTS, SignUnit = SIGNS.UNITS,
	TrafficComeIn = TRAFFIC.COME_IN, TrafficLaneChanges = TRAFFIC.LANE_CHANGES, TrafficHeadlights = TRAFFIC.HEADLIGHTS,
	GroundMode = GROUND.MODES, GroundUnder = GROUND.UNDER, GroundStrip = GROUND.STRIPS, GroundSlopeAs = GROUND.SLOPES, GroundWater = GROUND.WATERS,
}

-- Lists of settings joined, but those in `out`.
local function keysOf(lists: { { string } }, out: { string }): { string }
	local list, seen = {}, {}
	for _, k in out do
		seen[k] = true
	end
	for _, keys in lists do
		for _, k in keys do
			if not seen[k] then
				seen[k] = true
				table.insert(list, k)
			end
		end
	end
	return list
end

local CONCRETE, DARK_GREEN = { 168, 165, 158 }, { 44, 72, 58 }

-- Each kind: noun, what it's called; key, where yours are kept; keys, the settings one holds (never what a stop is called, nor
-- what things are built from); keep, those a built-in one leaves as they are (what works by itself, and how); say, what else to know of
-- them (nil: as for the rail tabs'), and short, the note's short version (optional); preview (NOTHING: there's none to see them in, nor anything to build with them; fills: what they do fill
-- in); and the built-in ones ({ name, values: the rest go back to their defaults }; optional: keep, more settings that one leaves as they are;
-- group, the heading it stands under in the list; drives, which side traffic keeps to in that country).
local KINDS: { [string]: any } = {}
SettingTemplates.KINDS = KINDS
local NOTHING = {
	show = function() end,
	close = function() end,
	isOpen = function(): boolean
		return true
	end,
}

KINDS.Rail = {
	noun = "rail", key = "RoadBuilder_RailTemplates_v1", preview = RailPreview,
	keys = keysOf({ RAIL.TRACK_KEYS, RAIL.WIRE_KEYS, RAIL.SIGNAL_KEYS, RAIL.BUFFER_KEYS }, { "TracksAs", "WiresAs" }),
	keep = { TrackSwitches = true, TrackSwitchSet = true, SignalWorking = true, SignalTrainTag = true },
	presets = {
		{
			name = "Main Line",
			values = {
				TrackCount = 2, TrackSleeperMaterial = "Concrete", TrackSleeperColor = CONCRETE, TrackSleeperLength = 9, OverheadWires = true,
				RailSignals = true, BufferStops = "Steel Frame",
			},
		},
		{
			name = "High-Speed Line",
			values = {
				TrackCount = 2, TrackSpacing = 16, TrackBed = "Concrete Slab", TrackBedMaterial = "Concrete", TrackBedColor = { 165, 163, 157 },
				TrackBanked = true, TrackBankAngle = 7, OverheadWires = true, WireSpacing = 70, WireMastStyle = "H-Beam",
			},
		},
		{
			name = "Country Branch",
			values = { TrackBedShoulder = 1, TrackSleeperSpacing = 3.4, RailSignals = true, SignalStyle = "Semaphore", BufferStops = "Timber", TrackSwitchGear = "Lever Stand" },
		},
		{
			name = "Narrow Gauge",
			values = {
				TrackGauge = 3, TrackSpacing = 10, TrackBedDepth = 0.6, TrackBedShoulder = 0.8, TrackRailHeight = 0.5, TrackRailWidth = 0.25,
				TrackSleeperLength = 5.4, TrackSleeperWidth = 0.8, TrackSleeperSpacing = 2.4, BufferStops = "Wheel Stops",
			},
		},
		{
			name = "Metro",
			values = {
				TrackCount = 2, TrackSpacing = 13, TrackBed = "Concrete Slab", TrackBedMaterial = "Concrete", TrackBedColor = { 128, 127, 124 },
				TrackRailShape = "Block", RailSignals = true, SignalStyle = "Japan", SignalSpacing = 200, BufferStops = "Concrete Block",
			},
		},
		{
			name = "Freight Yard",
			values = {
				TrackCount = 4, TrackBedColor = { 104, 98, 92 }, TrackSwitchGear = "Lever Stand", BufferStops = "Steel Frame",
				TrackRailColor = { 122, 100, 84 },
			},
		},
		{
			name = "Grass Tramway",
			values = {
				TrackCount = 2, TrackSpacing = 13, TrackBed = "Grass", TrackBedMaterial = "Grass", TrackBedColor = { 86, 125, 70 }, OverheadWires = true,
				WireMasts = "Between Tracks", WireMastStyle = "Round Pole", WireCatenary = false, WireMastColor = DARK_GREEN,
			},
		},
	},
}
KINDS.Crossing = {
	noun = "level crossing", key = "RoadBuilder_CrossingTemplates_v1", preview = CrossingPreview,
	keys = keysOf({ RAIL.CROSSING_KEYS }, { "LevelCrossings", "CrossingsAs" }),
	keep = { CrossingWorking = true, CrossingTrainTag = true, CrossingWarning = true, CrossingBellId = true, CrossingApproach = true },
	presets = {
		{ name = "Farm Track", values = { CrossingSurface = "Timber", CrossingMaterial = "WoodPlanks", CrossingColor = { 105, 82, 62 }, CrossingSigns = true } },
		{ name = "Quiet Road", values = { CrossingSigns = true, CrossingLights = true, CrossingStopLines = true } },
		{
			name = "American Highway",
			values = {
				CrossingSigns = true, CrossingLights = true, CrossingGates = true, CrossingStopLines = true, CrossingMarkings = true, CrossingTactile = true,
			},
		},
		{
			name = "British Road",
			values = {
				CrossingStyle = "United Kingdom", CrossingSigns = true, CrossingLights = true, CrossingGates = true, CrossingStopLines = true, CrossingBox = true,
				CrossingSurface = "Rubber Panels", CrossingMaterial = "Rubber", CrossingColor = { 48, 48, 50 },
			},
		},
		{
			name = "European Road",
			values = { CrossingStyle = "Europe", CrossingSigns = true, CrossingLights = true, CrossingGates = true, CrossingStopLines = true },
		},
		{
			name = "Japanese Street",
			values = {
				CrossingStyle = "Japan", CrossingSigns = true, CrossingLights = true, CrossingGates = true, CrossingGateType = "Full Gates",
				CrossingStopLines = true, CrossingTactile = true, CrossingSurface = "Asphalt", CrossingMaterial = "Asphalt", CrossingColor = { 55, 55, 60 },
			},
		},
	},
}
KINDS.Tram = {
	noun = "tram line", key = "RoadBuilder_TramTemplates_v1", preview = StopPreview["Tram Line"],
	keys = keysOf({ RAIL.TRAM_KEYS }, { "TracksAs", "TracksideAs", "WiresAs", "WireColor" }), keep = {},
	presets = {
		{ name = "Plain Tracks", values = {} },
		{ name = "Modern Tramway", values = { TramPaving = "Under Each Track", TramWires = "Span Wires", TramPoleColor = { 92, 98, 102 } } },
		{
			name = "Heritage Streetcar",
			values = { TramPaving = "Under Each Track", TramPavingMaterial = "Cobblestone", TramPavingColor = { 122, 114, 106 }, TramWires = "Side Poles", TramPoleStyle = "Lattice", TramPoleColor = DARK_GREEN },
		},
		{
			name = "Middle Of The Avenue",
			values = { TramPosition = "Middle", TramPaving = "Across Both Tracks", TramWires = "Center Poles", TramPoleStyle = "Round Pole" },
		},
		{ name = "Without Wires", values = { TramPaving = "Under Each Track", TramPavingColor = { 160, 158, 152 } } },
	},
}
KINDS.Station = {
	noun = "station", key = "RoadBuilder_StationTemplates_v1", preview = StopPreview.Station, keys = keysOf({ RAIL.STATION_KEYS }, { "StationName", "StopsAs" }), keep = {},
	presets = {
		{
			name = "Country Halt",
			values = {
				StationSides = "Right Side", StationLength = 60, StationWidth = 9, StationShelters = 1, StationEdge = "White Line", StopShelterStyle = "Solid",
				StopShelterLength = 11, StopWallColor = { 122, 92, 66 }, StopRoofColor = { 92, 60, 48 }, StopFrameColor = { 88, 66, 50 }, StopSignColor = { 52, 84, 60 },
			},
		},
		{ name = "Town Station", values = { StationLength = 120, StationWidth = 14, StationShelters = 2 } },
		{
			name = "City Station",
			values = {
				StationLength = 180, StationWidth = 18, StationRoof = "Canopy", StationEnds = "Stairs", StationEdge = "Tactile Paving",
				StopFloorMaterial = "Granite", StopFloorColor = { 176, 174, 170 },
			},
		},
		{
			name = "Island Platform",
			values = { StationSides = "Between Tracks", StationLength = 140, StationRoof = "Canopy", StationEdge = "Tactile Paving" },
		},
		{
			name = "Bare Platform",
			values = { StationRoof = "None", StationShelters = 0, StationBenches = false, StationLights = false, StationRailing = false, StationEdge = "White Line" },
		},
	},
}
KINDS["Tram Stop"] = {
	noun = "tram stop", key = "RoadBuilder_TramStopTemplates_v1", preview = StopPreview["Tram Stop"], keys = keysOf({ RAIL.TRAM_STOP_KEYS }, { "TramStopName", "StopsAs" }), keep = {},
	presets = {
		{ name = "Street Stop", values = {} },
		{ name = "Low Kerb", values = { TramStopHeight = 0.6, TramStopLength = 40, TramStopWidth = 6, TramStopShelter = false, TramStopRailing = false, TramStopEdge = "White Line" } },
		{ name = "Interchange", values = { TramStopLength = 100, TramStopWidth = 11, StopShelterLength = 26, StopSign = "Round" } },
	},
}
KINDS["Bus Stop"] = {
	noun = "bus stop", key = "RoadBuilder_BusStopTemplates_v1", preview = StopPreview["Bus Stop"], keys = keysOf({ RAIL.BUS_STOP_KEYS }, { "BusStopName", "StopsAs" }), keep = {},
	presets = {
		{ name = "Just A Sign", values = { BusStopShelter = false, BusStopBench = false, BusStopLength = 24 } },
		{ name = "Suburban", values = {} },
		{ name = "City", values = { BusStopLength = 60, StopShelterLength = 22, BusStopMarking = "Box And Words", StopSign = "Square" } },
		{
			name = "Red And White",
			values = {
				BusStopMarking = "Box And Words", StopSign = "Round", StopSignColor = { 196, 38, 42 }, StopRoofColor = { 176, 40, 42 }, StopFrameColor = { 150, 152, 154 },
			},
		},
		{
			name = "Country Lane",
			values = {
				StopShelterStyle = "Solid", StopShelterLength = 10, StopWallColor = { 122, 92, 66 }, StopRoofColor = { 84, 66, 50 }, StopFrameColor = { 96, 72, 54 },
				StopSignColor = { 52, 84, 60 },
			},
		},
	},
}

KINDS.Driveway = {
	noun = "driveway", key = "RoadBuilder_DrivewayTemplates_v1", preview = DrivewayPreview, keys = Config.DRIVEWAY.KEYS, keep = {},
	presets = {
		{ name = "House", values = {} },
		{ name = "Asphalt Apron", values = { DrivewayLook = "Same As Road", DrivewayDepth = 0 } },
		{ name = "Dropped Kerb", values = { DrivewayStyle = "Lowered Sidewalk", DrivewaySides = 4 } },
		{
			name = "Parking Lot",
			values = { DrivewayStyle = "Open", DrivewaySides = 5, DrivewayLook = "Same As Road", DrivewayEdgeLine = "Dotted" },
		},
		{
			name = "Block Paving",
			values = { DrivewayLook = "Custom", DrivewayMaterial = "Brick", DrivewayColor = { 146, 96, 78 }, DrivewayDepth = 0, DrivewayLength = 6 },
		},
	},
}

-- (a speed bump's: each style as it comes, see Config.STREET.BUMPS, with `more`)
local function bump(style: string, more: any?): any
	local values: any = table.clone(STREET.BUMPS[style])
	values.BumpStyle = style
	for k, v in more or {} do
		values[k] = v
	end
	return values
end
KINDS["Speed Bump"] = {
	noun = "speed bump", key = "RoadBuilder_SpeedBumpTemplates_v1", preview = StreetPreview["Speed Bump"], keys = STREET.KEYS["Speed Bump"], keep = {},
	presets = {
		{ name = "Speed Hump", values = bump("Speed Hump") },
		{ name = "Rubber Bump", values = bump("Speed Bump") },
		{ name = "Parking Lot Bump", values = bump("Speed Bump", { BumpMarks = "Stripes", BumpHeight = 0.5, BumpGap = 2 }) },
		{ name = "Speed Table", values = bump("Speed Table") },
		{ name = "Brick Table", values = bump("Speed Table", { BumpLook = "Custom", BumpMaterial = "Brick", BumpColor = { 150, 92, 76 } }) },
		{ name = "Bus-Friendly Cushions", values = bump("Speed Cushions") },
		{ name = "Red Cushions", values = bump("Speed Cushions", { BumpLook = "Custom", BumpColor = { 150, 62, 54 } }) },
	},
}
KINDS.Crosswalk = {
	noun = "crosswalk", key = "RoadBuilder_CrosswalkTemplates_v1", preview = StreetPreview.Crosswalk, keys = STREET.KEYS.Crosswalk, keep = {},
	presets = {
		{ name = "Raised", values = {} },
		{ name = "Painted", values = { MidblockRaised = false, MidblockLines = "Stop Lines" } },
		{ name = "Two Lines", values = { MidblockRaised = false, MidblockStyle = "Lines" } },
		{
			name = "School Crossing",
			values = { MidblockStyle = "Ladder", MidblockWidth = 12, MidblockLines = "Yield Lines", MidblockTactile = true, MidblockMarkColor = { 240, 200, 60 } },
		},
		{
			name = "Brick Table",
			values = { MidblockLook = "Custom", MidblockStyle = "Lines", MidblockWidth = 14, MidblockTactile = true },
		},
	},
}
KINDS.Manhole = {
	noun = "manhole", key = "RoadBuilder_ManholeTemplates_v1", preview = StreetPreview.Manhole, keys = STREET.KEYS.Manhole, keep = {},
	presets = {
		{ name = "Cast Iron", values = {} },
		{ name = "Rusty", values = { ManholeMaterial = "CorrodedMetal", ManholeColor = { 122, 84, 62 } } },
		{ name = "Utility Hatch", values = { ManholeShape = "Square", ManholeSize = 4, ManholeMaterial = "Metal", ManholeColor = { 120, 122, 126 } } },
		{ name = "Concrete Lid", values = { ManholeShape = "Square", ManholeSize = 3.5, ManholeMaterial = "Concrete", ManholeColor = { 160, 158, 152 } } },
	},
}
KINDS["Storm Drain"] = {
	noun = "storm drain", key = "RoadBuilder_StormDrainTemplates_v1", preview = StreetPreview["Storm Drain"], keys = STREET.KEYS["Storm Drain"], keep = {},
	presets = {
		{ name = "Street Grate", values = {} },
		{ name = "Curb Inlet", values = { DrainStyle = "Curb Opening", DrainLength = 6, DrainMaterial = "Concrete", DrainColor = { 168, 165, 158 } } },
		{ name = "Grate And Inlet", values = { DrainStyle = "Grate And Curb Opening" } },
		{ name = "Long Trench Drain", values = { DrainLength = 14, DrainWidth = 1.2 } },
	},
}
KINDS["Cul-De-Sac"] = {
	noun = "cul-de-sac", key = "RoadBuilder_CulDeSacTemplates_v1", preview = StreetPreview["Cul-De-Sac"], keys = STREET.KEYS["Cul-De-Sac"], keep = {},
	presets = {
		{ name = "Paved Right Across", values = {} },
		{ name = "Grass Island", values = { CulDeSacIsland = true } },
		{
			name = "Stone Island",
			values = {
				CulDeSacIsland = true, CulDeSacIslandRadius = 8, CulDeSacIslandHeight = 1.2, CulDeSacIslandCurb = 1.5,
				CulDeSacIslandMaterial = "Cobblestone", CulDeSacIslandColor = { 158, 150, 138 },
			},
		},
		{ name = "Small Turnaround", values = { CulDeSacRadius = 24, CulDeSacCorner = 12 } },
		{ name = "Big Circle, Big Island", values = { CulDeSacRadius = 60, CulDeSacCorner = 35, CulDeSacIsland = true, CulDeSacIslandRadius = 32 } },
	},
}

-- Traffic lights as they are in a country (values: the lists joined, a later one's first): whose they are, where they stand, how they change, what
-- people see; code: its two letters (ISO 3166), Quebec's those of a part of Canada. The bikes' settings stay as they are. No colors: whosever they are
-- has its own (see SignalStyles), which go with them when others are picked in Light Models.
local BIKES = { LightsBike = true, LightsBikeAt = true, LightsBikeGo = true }
local function country(name: string, code: string, drives: string, ...: any): any
	local values = {}
	for _, list in { ... } do
		for k, v in list do
			values[k] = v
		end
	end
	return { name = name, code = code, values = values, keep = BIKES, group = "Countries", drives = drives }
end
-- (what many share: two lights each way in, on arms or on posts beside the road, with signals for people)
local ARMS = {
	LightsEach = "Every Way In", LightsWalk = true, LightsWalkStyle = "Red And Green Person", LightsWalkEnd = "Flashing Green", LightsWarnStyle = "Europe",
}
local POSTS = table.clone(ARMS)
POSTS.LightsOn, POSTS.LightsNearSide, POSTS.LightsWalkTimer, POSTS.LightsWalkButtons = "Posts", true, false, true
local BRITISH = { LightsModels = "United Kingdom", LightsHeight = 20, LightsAllRed = 2, LightsWarnStyle = "United Kingdom" }
local EUROPEAN = { LightsModels = "Europe", LightsHeight = 15 }
local NORDIC = { LightsModels = "Nordic", LightsHeight = 15, LightsYellow = 4, LightsRedYellow = 1 }
local DUTCH = { LightsModels = "Netherlands", LightsHeight = 15, LightsFar = false }
local CHINESE = { LightsModels = "China", LightsBackplates = false }
local AUSTRALIAN = {
	LightsModels = "Australia", LightsHeight = 18, LightsYellow = 4, LightsAllRed = 2, LightsWalkEnd = "Flashing Red", LightsWarnStyle = "United States",
}
local CANADIAN = {
	LightsYellow = 4, LightsAllRed = 2, LightsWalkStyle = "Hand And Person", LightsWalkEnd = "Flashing Hand", LightsWalkButtons = true,
	LightsWarnStyle = "United States",
}
local COUNTRIES = {
	country("Australia", "AU", "Left", POSTS, AUSTRALIAN),
	country("Austria", "AT", "Right", POSTS, EUROPEAN, { LightsFar = false, LightsRedYellow = 2, LightsGreenFlash = 4, LightsWalkButtons = false }),
	country("Belgium", "BE", "Right", POSTS, DUTCH),
	country("Brazil", "BR", "Right", ARMS, {
		LightsHeight = 18, LightsYellow = 4, LightsWalkEnd = "Flashing Red", LightsWalkTimer = false, LightsWalkButtons = true, LightsWarnStyle = "United States",
	}),
	country("Canada", "CA", "Right", ARMS, CANADIAN, { LightsModels = "Canada" }),
	country("China", "CN", "Right", ARMS, CHINESE, { LightsHeight = 20, LightsGreenFlash = 3 }),
	country("Czechia", "CZ", "Right", POSTS, EUROPEAN, { LightsFar = false, LightsRedYellow = 1, LightsWalkEnd = "Nothing" }),
	country("Denmark", "DK", "Right", POSTS, NORDIC, { LightsRedYellow = 2, LightsWalkEnd = "Nothing" }),
	country("Finland", "FI", "Right", POSTS, NORDIC),
	country("France", "FR", "Right", POSTS, {
		LightsModels = "France", LightsHeight = 15, LightsFar = false, LightsWalkEnd = "Nothing", LightsWalkButtons = false,
	}),
	country("Germany", "DE", "Right", POSTS, EUROPEAN, { LightsModels = "Germany", LightsFar = false, LightsRedYellow = 1, LightsWalkEnd = "Nothing" }),
	country("Hong Kong", "HK", "Left", POSTS, BRITISH, { LightsRedYellow = 2 }),
	country("India", "IN", "Left", POSTS, BRITISH, { LightsWalkTimer = true, LightsWalkButtons = false }),
	country("Ireland", "IE", "Left", POSTS, BRITISH, { LightsWalkEnd = "Yellow Person", LightsWarnStyle = "United States" }),
	country("Italy", "IT", "Right", POSTS, EUROPEAN, { LightsYellow = 4, LightsWalkEnd = "Yellow Person" }),
	country("Japan", "JP", "Left", ARMS, {
		LightsModels = "Japan", LightsHeads = "Horizontal", LightsBackplates = false, LightsAllRed = 2.5, LightsWalkTimer = false, LightsWalkButtons = true,
		LightsWarnStyle = "Japan",
	}),
	country("Mexico", "MX", "Right", ARMS, { LightsBackplates = false, LightsGreenFlash = 3, LightsWarnStyle = "United States" }),
	country("Netherlands", "NL", "Right", POSTS, DUTCH),
	country("New Zealand", "NZ", "Left", POSTS, AUSTRALIAN, { LightsWalkTimer = true }),
	country("Norway", "NO", "Right", POSTS, NORDIC),
	country("Philippines", "PH", "Right", ARMS, CHINESE, { LightsGreenFlash = 5, LightsWalkEnd = "Flashing Red", LightsWarnStyle = "United States" }),
	country("Poland", "PL", "Right", POSTS, EUROPEAN, { LightsFar = false, LightsRedYellow = 1 }),
	country("Quebec", "CA-QC", "Right", ARMS, CANADIAN, { LightsModels = "Quebec", LightsHeads = "Horizontal", LightsBackplates = false }),
	country("Russia", "RU", "Right", POSTS, EUROPEAN, { LightsRedYellow = 1, LightsGreenFlash = 3, LightsWalkTimer = true }),
	country("Singapore", "SG", "Left", POSTS, BRITISH, { LightsWalkTimer = true }),
	country("South Korea", "KR", "Right", ARMS, { LightsModels = "South Korea", LightsHeads = "Horizontal", LightsBackplates = false }),
	country("Spain", "ES", "Right", POSTS, EUROPEAN, { LightsWalkTimer = true, LightsWalkButtons = false }),
	country("Sweden", "SE", "Right", POSTS, NORDIC),
	country("Switzerland", "CH", "Right", POSTS, EUROPEAN, { LightsFar = false, LightsRedYellow = 1, LightsWalkEnd = "Yellow Person" }),
	country("Taiwan", "TW", "Right", ARMS, CHINESE, { LightsHeads = "Horizontal", LightsHeight = 16, LightsAllRed = 2 }),
	country("Turkey", "TR", "Right", POSTS, EUROPEAN, { LightsRedYellow = 2, LightsGreenFlash = 3, LightsWalkTimer = true }),
	country("United Kingdom", "GB", "Left", POSTS, BRITISH, { LightsRedYellow = 2, LightsWalkEnd = "Nothing" }),
	country("United States", "US", "Right"),
}
-- (by their codes, with what most of Europe has, which isn't in the list; and every setting that any of them has a say in)
local BY_CODE: { [string]: any }, SAID: { [string]: boolean } = { EU = country("Europe", "EU", "Right", POSTS, EUROPEAN) }, {}
for _, t in COUNTRIES do
	BY_CODE[t.code] = t
end
for _, t in BY_CODE do
	for k in t.values do
		SAID[k] = true
	end
end

-- The traffic lights of the country with this code ("DE"; "CA-QC": Quebec; "EU": most of Europe), by its template: a copy of every setting any country has a
-- say in, as this one has it (its default, where that's how it is there). What none has a say in isn't in it, so it stays as it's set: models of one's own,
-- Working Lights, Green Time, the bikes', Street Name Signs, ... nil: there's no template for it.
function SettingTemplates.countryLights(code: string?): { [string]: any }?
	local t = if code then BY_CODE[code] else nil
	if not t then
		return nil
	end
	local out = {}
	for k in SAID do
		local v = t.values[k]
		v = if v == nil then DEFAULTS[k] else v
		out[k] = if type(v) == "table" then table.clone(v) else v
	end
	return out
end

-- (those for any country leave whose lights they are, and the times, as they are: Pedestrian Friendly and Fast Road alone have one of their own)
local MODELS = " Models of your own in use are remembered by name: a place without them builds the built-in ones."
local ANY, ANYWHERE = {
	LightsModels = true, LightsYellow = true, LightsAllRed = true, LightsRedYellow = true, LightsGreenFlash = true,
}, "For Any Country"
KINDS["Traffic Lights"] = {
	noun = "traffic light", key = "RoadBuilder_TrafficLightTemplates_v1", preview = LightPreview, keys = keysOf({ LIGHTS.KEYS }, { "LightsAs" }),
	keep = {
		LightsWorking = true, LightsGreen = true, LightsArrow = true, LightsWalkTime = true, LightsBikeLead = true, LightsBikeGreen = true,
		LightsWarnEarly = true, LightHeadModel = true, LightArrowModel = true, BikeSignalModel = true, WalkSignalModel = true, LightWarningModel = true,
		LightBoxModel = true,
	},
	short = "Pick a country and press Apply Template to have its lights, or save the panel's settings as your own.",
	say = " Countries: whose lights they are and in what colors, where they stand and how they change, as in that country; Working Lights, Green Time "
		.. "and the Bike Signals settings stay as they are. For Any Country: these leave Light Models and all the times as they are. Models of your own "
		.. "stay in use with any of them." .. MODELS,
	presets = {
		{ name = "Simple", keep = ANY, group = ANYWHERE, values = { LightsEach = "Every Way In", LightsBackplates = false, LightsVisors = false } },
		{
			name = "Pedestrian Friendly", keep = ANY, group = ANYWHERE,
			values = {
				LightsWalk = true, LightsWalkTimer = true, LightsWalkButtons = true, LightsCycle = "When Someone Waits", LightsWalkTime = 12,
			},
		},
		{
			name = "Bike Friendly", keep = ANY, group = ANYWHERE,
			values = { LightsBike = true, LightsBikeAt = "Both", LightsBikeGo = "Before The Cars", LightsWalk = true },
		},
		{ name = "Fast Road", keep = ANY, group = ANYWHERE, values = { LightsWarn = true, LightsWarnAhead = 300, LightsWarnBoth = true, LightsWarnEarly = 5 } },
	},
}
for _, t in COUNTRIES do
	table.insert(KINDS["Traffic Lights"].presets, t)
end
-- (every kind's at once: signs that stand along the same roads look alike)
KINDS["Road Signs"] = {
	noun = "road sign", key = "RoadBuilder_RoadSignTemplates_v1", preview = SignPreview,
	keys = keysOf({
		SIGNS.KEYS, SIGNS.OWN["Stop Sign"], SIGNS.OWN["Yield Sign"], SIGNS.OWN["Speed Limit Sign"], SIGNS.OWN["Speed Reminder Sign"],
		SIGNS.OWN["Speed Camera"], SIGNS.OWN["Do Not Enter Sign"], SIGNS.OWN["One Way Sign"],
	}, { "SignsAs" }),
	keep = { SignTraffic = true, ReminderWorking = true, CameraAI = true, CameraFine = true, CameraFineFrom = true },
	say = " One template is for every kind of sign. AI Cars Go By It, Working Sign and a speed camera's fine stay as they are with a built-in one." .. MODELS,
	presets = {
		{ name = "United States", values = {} },
		{ name = "United Kingdom", values = { SignStyle = "United Kingdom", SignPostColor = { 122, 126, 130 } } },
		{ name = "Europe", values = { SignStyle = "Europe", SignUnit = "km/h", SignSpeed = 50, SignStuds = 1.25 } },
		{
			name = "Japan",
			values = { SignStyle = "Japan", SignUnit = "km/h", SignSpeed = 40, SignStuds = 1.25, SignPostColor = { 226, 228, 226 } },
		},
		{ name = "Highway", values = { SignSize = 5, SignHeight = 8, SignGap = 5, SignBothSides = true, SignSpeed = 65, ReminderRange = 250 } },
		{ name = "School Zone", values = { SignSpeed = 20, SignHeight = 6, ReminderRange = 90 } },
		{
			name = "Country Lane",
			values = { SignPost = "Wood", SignPostColor = { 122, 96, 70 }, SignSize = 2.5, SignHeight = 5, SignGap = 3 },
		},
	},
}
-- (how the cars drive, how many and how close: some of it is on the AI Traffic tab)
KINDS["AI Cars"] = {
	noun = "AI car", key = "RoadBuilder_AICarTemplates_v1", preview = NOTHING, fills = "How They Drive",
	keys = {
		"TrafficComeIn", "TrafficNear", "TrafficLaneChanges", "TrafficTurnOnRed", "TrafficSirens", "TrafficSignals", "TrafficHeadlights",
		"TrafficHonking", "TrafficHorn", "TrafficCrashes", "TrafficCars", "TrafficCarSpeed", "TrafficGap",
	},
	keep = { TrafficHorn = true },
	say = " It sets Cars At Once, Car Speed and Gap Between Cars too (Traffic > AI Traffic). Your Horn Sound ID stays as it is with a built-in one.",
	presets = {
		{
			name = "Quiet Town",
			values = { TrafficCars = 12, TrafficCarSpeed = 85, TrafficGap = 10, TrafficSignals = true, TrafficHeadlights = "At Night" },
		},
		{
			name = "Busy City",
			values = {
				TrafficCars = 60, TrafficCarSpeed = 90, TrafficGap = 6, TrafficComeIn = "Anywhere", TrafficLaneChanges = "Now And Then",
				TrafficTurnOnRed = true, TrafficSignals = true, TrafficHeadlights = "At Night", TrafficHonking = true,
			},
		},
		{
			name = "Highway",
			values = {
				TrafficCars = 60, TrafficCarSpeed = 110, TrafficGap = 12, TrafficLaneChanges = "Often", TrafficSignals = true,
				TrafficHeadlights = "At Night", TrafficCrashes = true,
			},
		},
		{
			name = "Careful Drivers",
			values = {
				TrafficCars = 25, TrafficCarSpeed = 80, TrafficGap = 14, TrafficSignals = true, TrafficHeadlights = "Always", TrafficCrashes = true,
			},
		},
		{
			name = "Rush Hour",
			values = {
				TrafficCars = 120, TrafficCarSpeed = 75, TrafficGap = 4, TrafficComeIn = "Anywhere", TrafficLaneChanges = "Often",
				TrafficTurnOnRed = true, TrafficSignals = true, TrafficHeadlights = "At Night", TrafficHonking = true,
			},
		},
	},
}
-- (the ground under roads and tracks: whether it's kept, to be put back, is for the whole place to say)
KINDS.Terrain = {
	noun = "terrain", key = "RoadBuilder_TerrainTemplates_v1", preview = GroundPreview, keys = keysOf({ GROUND.KEYS }, {}),
	keep = { GroundKeep = true }, say = " Put It Back Afterwards stays as it is with a built-in one.",
	presets = {
		{ name = "Country Road", values = { GroundMode = "Fit It To The Road", GroundStrip = "Ground", GroundSlope = 2 } },
		{ name = "City Street", values = { GroundMode = "Fit It To The Road", GroundUnder = "Pavement", GroundBeside = 6 } },
		{ name = "Desert Road", values = { GroundMode = "Fit It To The Road", GroundUnder = "Sand", GroundBeside = 12 } },
		{ name = "Mountain Road", values = { GroundMode = "Fit It To The Road", GroundSlopeAs = "Rock", GroundSlope = 1 } },
		{
			name = "Dam Across Water",
			values = { GroundMode = "Fit It To The Road", GroundWater = "Fill It In (Causeway)", GroundSlopeAs = "Rock" },
		},
	},
}

-- Yours for kind `how`: { { name, values } }, in the order saved.
local function saved(how: any): { any }
	local out = {}
	local list = plugin:GetSetting(how.key)
	for _, t in if type(list) == "table" then list else {} do
		if type(t) == "table" and type(t.name) == "string" and type(t.values) == "table" then
			table.insert(out, t)
		end
	end
	return out
end

-- Every one for kind `how`: the built-in ones, then yours (own).
local function all(how: any): { any }
	local list = {}
	for _, t in how.presets do
		table.insert(list, { name = t.name, values = t.values, keep = t.keep, group = t.group, drives = t.drives })
	end
	for _, t in saved(how) do
		table.insert(list, { name = t.name, values = t.values, own = true, group = "Yours" })
	end
	return list
end
SettingTemplates.all = all

-- The settings template t of kind `how` gives: each of its keys its value, or its default (or what the panel has, for one a
-- built-in template leaves alone) where it has none, or one that can't be.
local function settingsOf(how: any, t: any): { [string]: any }
	local out = {}
	for _, k in how.keys do
		local v = t.values[k]
		if v == nil or type(v) ~= type(DEFAULTS[k]) or (CHOICES[k] and not table.find(CHOICES[k], v)) then
			-- (one of yours from before there was a choice of Light Models leaves that as it is)
			local kept = if t.own then k == "LightsModels" else how.keep[k] or (t.keep and t.keep[k])
			v = if kept then S[k] else DEFAULTS[k]
		end
		out[k] = if type(v) == "table" then table.clone(v) else v
	end
	return out
end
SettingTemplates.settingsOf = settingsOf

-- What to say where a country's traffic (see drives) keeps to another side than the roads here do: most of those there are, or, where there are none
-- yet, the next one; "": nothing.
local THE = { Netherlands = true, Philippines = true, ["United Kingdom"] = true, ["United States"] = true }
local function otherSide(t: any): string
	if not t.drives then
		return ""
	end
	local left, count = 0, 0
	for _, rec in RoadData.storedRoads() do
		left += if (rec.settings.DriveOn or DEFAULTS.DriveOn) == "Left" then 1 else 0
		count += 1
	end
	local here = if count == 0 then S.DriveOn elseif left * 2 > count then "Left" else "Right"
	return if here == t.drives then "" else string.format(" Traffic keeps %s in %s, but your roads keep %s (Drive On, Road > Size And Surface).", string.lower(t.drives),
		(if THE[t.name] then "the " else "") .. t.name, string.lower(here))
end

-- A templates section titled `title` for `names` (of KINDS; several: one picked in a row of its own), laid out on the tab open
-- with ui's field makers and actions (section, row, control, list, button, note, refreshField, run, setStatus); applied: what
-- gives built ones the panel's settings.
function SettingTemplates.section(ui: any, title: string, names: { string }, applied: string)
	local kind = names[1]
	local how = KINDS[kind]
	-- (the one picked of each kind, by its place in all)
	local picks: { [string]: number } = {}
	local function label(t: any): string
		return t.name .. (if t.own then " (yours)" else "")
	end
	local function labels(): { string }
		local out = {}
		for i, t in all(how) do
			out[i] = label(t)
		end
		return out
	end
	local function picked(): any
		local list = all(how)
		picks[kind] = math.clamp(picks[kind] or 1, 1, math.max(#list, 1))
		return list[picks[kind]]
	end

	ui.section(title)
	local kindButton = if #names > 1 then ui.control(ui.row("Template For"), "TextButton") else nil
	local picker = ui.control(ui.row("Template"), "TextButton")
	-- (those to pick from: no stop that can't be built, as its track's or line's tab is turned off)
	local function kinds(): { string }
		local list = {}
		for _, name in names do
			if Features.builds(name) then
				table.insert(list, name)
			end
		end
		return list
	end
	local function show()
		local list = kinds()
		if kindButton and #list > 0 and not table.find(list, kind) then
			kind, how = list[1], KINDS[list[1]]
		end
		local t = picked()
		picker.Text = if t then label(t) else "(none)"
		if kindButton then
			kindButton.Text = kind
		end
	end
	if kindButton then
		ui.list(kindButton, {
			names = kinds,
			get = function(): string
				return kind
			end,
			set = function(name: string)
				kind, how = name, KINDS[name]
				show()
			end,
		})
	end
	local function preview(name: string)
		local t = all(how)[table.find(labels(), name) or 0]
		if t then
			how.preview.show(settingsOf(how, t), "Template: " .. label(t))
		end
	end
	local openedIt = false
	ui.list(picker, {
		names = labels,
		get = function(): string
			local t = picked()
			return if t then label(t) else ""
		end,
		set = function(name: string)
			picks[kind] = table.find(labels(), name) or picks[kind]
			show()
			preview(name)
		end,
		hover = preview,
		leave = function()
			how.preview.show()
		end,
		heading = function(name: string): string?
			local list = all(how)
			local i = table.find(labels(), name) or 1
			return if list[1] and list[1].group and (i == 1 or list[i - 1].group ~= list[i].group) then list[i].group else nil
		end,
		opened = function()
			openedIt = not how.preview.isOpen()
			how.preview.show(nil, nil, true)
		end,
		closed = function()
			if openedIt then
				how.preview.close()
			end
			openedIt = false
			how.preview.show()
		end,
	})
	ui.button("Apply Template", function()
		ui.run(function()
			local t = picked()
			for k, v in settingsOf(how, t) do
				S[k] = v
			end
			-- (a railway's has its wires and signals too: not with their tab turned off)
			local left = Features.leftOut(Features.hold())
			save()
			for _, k in how.keys do
				if ui.refreshField[k] then
					ui.refreshField[k]()
				end
			end
			ui.setStatus(string.format("Template '%s': the panel has its %s settings now. %s %s%s to use them.%s", t.name, how.noun,
				if how.preview == NOTHING then "Press" else "Build one, or press", applied, if how.preview == NOTHING then "" else ",", left .. otherSide(t)))
		end)
	end)
	local nameBox = ui.control(ui.row("New Template Name"), "TextBox")
	nameBox.Text = ""
	nameBox.PlaceholderText = "My Template"
	ui.button("Save As Template", function()
		ui.run(function()
			local name = string.match(nameBox.Text, "^%s*(.-)%s*$") or ""
			if name == "" then
				error("Type a name for the template in New Template Name first.", 0)
			end
			local list, again = saved(how), false
			local values = settingsOf(how, { values = S, own = true })
			for _, t in list do
				if t.name == name then
					t.values, again = values, true
				end
			end
			-- (one of yours may have the name of one that's built in since)
			for _, t in if again then {} else how.presets do
				if t.name == name then
					error(string.format("'%s' is a built-in template's name: pick another.", name), 0)
				end
			end
			if not again then
				table.insert(list, { name = name, values = values })
			end
			plugin:SetSetting(how.key, list)
			for i, t in all(how) do
				if t.own and t.name == name then
					picks[kind] = i
				end
			end
			show()
			ui.setStatus(string.format("%s %s template '%s': pick it in Template and press Apply Template to use it again, in any place.",
				if again then "Updated your" else "Saved your", how.noun, name))
		end)
	end)
	ui.button("Delete Template", function()
		ui.run(function()
			local t = picked()
			if not (t and t.own) then
				error("Only templates you saved can be deleted: pick one of yours (marked yours) in Template first.", 0)
			end
			local list = saved(how)
			for i = #list, 1, -1 do
				if list[i].name == t.name then
					table.remove(list, i)
				end
			end
			plugin:SetSetting(how.key, list)
			show()
			ui.setStatus(string.format("Deleted your %s template '%s'.", how.noun, t.name))
		end)
	end)
	ui.note(
		(if how.fills
				then "A template fills in all of " .. how.fills .. " at once: pick one in Template, press Apply Template, then " .. applied .. ". "
				else "A template fills in every setting of a kind at once: pick one in Template (pointing at one shows it in the preview) and press "
					.. "Apply Template. ")
			.. "Some are built in; Save As Template keeps the panel's settings as one of your own, under New Template Name "
			.. "(a name you've used updates that one), with the plugin, for every place. Delete Template deletes the one picked (only your "
			.. "own)." .. (if how.say then how.say elseif table.find(names, "Driveway") or table.find(names, "Speed Bump") then ""
				else " A stop's name is never part of one, and what works by itself (working lights and signals) stays as it is with a "
					.. "built-in one. Models of your own in use are remembered by name: a place without them builds the built-in ones."),
		if how.short then how.short elseif how.fills
			then "Fill in all of " .. how.fills .. " at once, or save what's set there as a template of your own."
			else "Fill in every setting at once, or save the panel's as a template of your own."
	)
	show()
	if kindButton then
		table.insert(Features.changed, show)
	end
end

return SettingTemplates
