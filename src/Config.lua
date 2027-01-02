--[[
	Config: Services, constants and option lists, the default settings (DEFAULTS), the panel's settings (S, kept in the
	plugin's settings, applied by save) and the tuning values the Advanced Settings put in force (Tuning, see
	applyTuning; a road builds with its own, see withSettings in RoadData).
]]

local PluginRef = require(script.Parent.PluginRef)

local plugin = PluginRef.plugin

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")
local AssetService = game:GetService("AssetService")
local InsertService = game:GetService("InsertService")
local ServerStorage = game:GetService("ServerStorage")

local SETTINGS_KEY = "RoadBuilder_Settings_v1"
-- The plugin's version, MAJOR.MINOR.PATCH: every change to it raises one (and its release on GitHub is named after it,
-- see .github/workflows/release.yml): MAJOR for significant changes (V 1.4 -> V 2), MINOR for major features (V 1.4 ->
-- V 1.5), PATCH for minor changes and fixes (V 1.0 -> V 1.0.1).
local VERSION = "2.1.1"
-- A version as it's shown: "V 1", "V 1.5", "V 1.0.8", the trailing zeros left off.
local function versionName(version: string): string
	local major, minor, patch = string.match(version, "^(%d+)%.(%d+)%.(%d+)$")
	if not major then
		return "V " .. version
	elseif tonumber(patch) ~= 0 then
		return string.format("V %s.%s.%s", major, minor, patch)
	elseif tonumber(minor) ~= 0 then
		return string.format("V %s.%s", major, minor)
	end
	return "V " .. major
end
local VERSION_NAME = versionName(VERSION)
-- the toolbar button's icon: the SR Road Builder logo
local ICON = "rbxassetid://124091539052285"
local POINTS_FOLDER = "RoadBuilderPoints"
local ROADS_FOLDER = "Roads"
-- a road piece laid level where it would have taken its turn in height, on a road made into meshes (see roadSurface):
-- the attribute its parts carry, how far (a Vector3), should they be left as parts (see GeneratedMeshes.convert)
local LIFT_ATTRIBUTE = "RoadBuilderLift"
local MAX_PART = 2040 -- Roblox caps part sizes at 2048 studs
-- The tuning values (Advanced Settings), read everywhere as Tuning.NAME: applyTuning puts the settings' values in
-- force (and withSettings a road's own while it builds), so they live in one table that every module shares.
local Tuning = {}
Tuning.LEVEL_STEP = 0.02 -- overlapping road pieces alternate height by this much so they never z-fight
-- (how high and how deep what lies on a road goes: MARK_TOP, MARK_H and the like, see layers)
Tuning.LEVEL_GAP = 4 -- road surfaces further apart than this vertically are separate levels (spiral turns, bridges)
-- With Smooth Climbing Bends, joints where flat pieces would meet with a step over this are filled with wedges instead
Tuning.SMOOTH_STEP = 0.02
-- most strips a piece laid as triangles is cut into across the road (see roadSurface; fewer at larger Max Bends, more
-- on a banked road over 192 studs wide: see Banking.mostStrips)
Tuning.MAX_STRIPS = 8
-- pieces climbing more than this (rise over run) are on an incline: where they overlap at a bend they take turns in
-- height only where their surfaces lie within a Level Step of each other (further apart they cross at a slant)
Tuning.FLAT_GRADE = 0.01
-- a line crossing the fold of a piece laid as two triangles bends with it where it would sit further off it than this
Tuning.FOLD_GAP = 0.03
-- barrier joints on a slope: the widest hole allowed where boxes meet; and how far a barrier's line may be
-- straightened (dropping points it passes within this of) to save parts (see emitBarrier)
Tuning.JOINT_HOLE, Tuning.STRAIGHTEN = 0.002, 0.05
-- how far a barrier (and a guardrail's posts) reaches down into the road below its line, besides any step there: it
-- stands in the road however the surface tilts under it, but never through it, where it would show underneath
Tuning.BARRIER_SINK = 0.25
-- roads meeting at a shallower angle than this (its sine) make no intersection; a curb return reaches at most this
-- many corner radii along each edge (at sharp corners)
Tuning.MIN_JOIN_SIN, Tuning.CURB_CAP = math.sin(math.rad(25)), 2.5
-- placed points shown as bars across the road: their height and depth along it
Tuning.POINT_BAR_HEIGHT, Tuning.POINT_BAR_LENGTH = 0.4, 2
local ROT_X = CFrame.Angles(0, math.pi / 2, 0)

local MATERIALS = {
	"Asphalt", "Concrete", "Pavement", "Slate", "Basalt", "Cobblestone", "Brick",
	"Granite", "Limestone", "Ground", "Sand", "Rock", "SmoothPlastic", "Plastic",
}
local MARK_MATERIALS = { "SmoothPlastic", "Plastic", "Neon", "Concrete", "Pavement" }
-- (a median's or a roundabout's island: its top)
local ISLAND_MATERIALS = {
	"Concrete", "Grass", "LeafyGrass", "Pavement", "Brick", "Slate", "Cobblestone", "Ground", "Sand", "Rock", "SmoothPlastic", "Plastic",
}
-- a two-way road's center line: one dashed or solid line, or two lines side by side: Double (both solid), Solid | Dashed
-- and Dashed | Solid (left | right as the road runs from its first point; traffic may pass on the dashed one's side), or
-- Double Double (two double solid lines a narrow painted median apart)
local CENTER_STYLES = { "Dashed", "Solid", "Double", "Solid | Dashed", "Dashed | Solid", "Double Double", "None" }
local LANE_STYLES = { "Dashed", "Solid", "None" }
local MARKING_STYLES = { "Parts", "Texture" }
local AXES = { "Z", "X" }
local COLLISIONS = { "Box", "Hull", "Default", "PreciseConvexDecomposition" }
local STYLES = { "Generated", "Model Template" }
local TEMPLATES_FOLDER = "RoadTemplates"
local TEMPLATE_TAGS = {
	Road = "RoadBuilder_RoadMesh",
	Marking = "RoadBuilder_MarkingMesh",
	Model = "RoadBuilder_Template",
	Barrier = "RoadBuilder_Barrier",
	Bridge = "RoadBuilder_Bridge",
	Tunnel = "RoadBuilder_Tunnel",
}
-- The setting a road keeps the id of the model of yours in, that it's built from, by kind (see Templates: OWN_ID; "": none, or
-- whichever is in use), and the settings that say one is wanted ({ [setting] = kind }).
local OWN_KEYS = {
	Road = "OwnRoadMesh", Marking = "OwnLineMesh", Model = "OwnTemplate", Barrier = "OwnBarrier", Bridge = "OwnBridge",
	Tunnel = "OwnTunnel",
}
local OWN_WANTED = {
	RoadMesh = "Road", MarkingMesh = "Marking", Template = "Model", BarrierType = "Barrier", MedianBarrierType = "Barrier",
	BridgeType = "Bridge", TunnelType = "Tunnel",
}
local BARRIER_TYPES = { "Concrete", "Guardrail", "Custom" }
-- a guardrail's rails (see barrierTemplate): one W-beam, a deeper thrie-beam, two beams one over the other, three
-- cables, a square tube, a thrie-beam with a round rail over it on curved arms, several rails on posts with base plates
-- (a bridge's), or a round rail on curved brackets along a concrete parapet
local GUARDRAIL_STYLES = {
	"W-Beam", "Thrie-Beam", "Double Rail", "Cable", "Box Beam", "Thrie-Beam With Top Rail", "Multi-Rail", "Tube On Parapet",
}
-- what a guardrail has at an open end (where it stops, not where it carries on into another barrier or road): nothing,
-- an end post with a striped marker board, its rails sloping down into the ground, bending away from the road, or
-- rounded off
local GUARDRAIL_ENDS = { "None", "Marker", "Buried", "Flared", "Cap" }
-- a bike lane's traffic (see LeftBikeDirection): one way, as the traffic beside it, or both ways, each keeping to its
-- own half
local BIKE_DIRECTIONS = { "One-Way", "Two-Way" }
-- what stands in a bike lane's buffer (see BikeBufferWidth): nothing, flexible delineator posts, low precast concrete
-- curbs with gaps between them, or both (a post on each curb)
local BIKE_BUFFER_SEPARATORS = { "None", "Posts", "Curbs", "Posts And Curbs" }
-- parking lanes (see Lanes.stallLayout): how their stalls lie (Parallel: end to end along the curb; Angled: at Parking
-- Angle to it, driven into nose first (Front-In) or reversed into (Back-In); Perpendicular: square to it), and how
-- they're marked (Lines: a line between each two; T-Marks: a short line in from the parking lane's own line, the top of
-- each T; Hairpin: two lines joined at the curb between each two; Boxes: each outlined; None)
local PARKING_STYLES = { "Parallel", "Angled", "Perpendicular" }
local PARKING_DIRECTIONS = { "Front-In", "Back-In" }
local PARKING_MARKINGS = { "Lines", "T-Marks", "Hairpin", "Boxes", "None" }
-- transit (bus) and HOV lanes (see Lanes.reservedLanes): which of a way's lanes (Curbside or Center, by the road's
-- middle; Inside, by the middle, or Outside, by the curb), the words along it, and the line setting it off from the lanes
-- beside it (wide or plain, solid or dashed, two solid lines; for an HOV lane also a painted buffer, the buffer with
-- posts down it, or a concrete barrier), and what stands along a transit lane's (posts or low curbs)
local TRANSIT_POSITIONS = { "Curbside", "Center" }
local TRANSIT_TEXTS = { "BUS ONLY", "BUS LANE", "BUS", "TRANSIT ONLY", "None" }
local TRANSIT_LINES = { "Wide Solid", "Solid", "Wide Dashed", "Dashed", "Double Solid" }
local LANE_SEPARATORS = { "None", "Posts", "Curbs" }
local HOV_POSITIONS = { "Inside", "Outside" }
local HOV_TEXTS = { "None", "HOV", "HOV 2+", "HOV 3+", "HOV 2+ ONLY", "HOV 3+ ONLY" }
local HOV_SEPARATIONS = { "Wide Dashed", "Double Solid", "Buffer", "Posts", "Barrier" }
-- a two-way road's median (see MedianType), and where a median barrier stands on it (see MedianBarrierPosition)
local MEDIAN_TYPES = { "None", "Painted", "Raised", "Grass", "Open", "Turn Lane" }
-- how a raised or grass median's island ends at an intersection's crosswalk (see MedianEnd)
local MEDIAN_ENDS = { "Before Stop Line", "Sidewalk", "Sidewalk With Ramps" }
local MEDIAN_BARRIER_POSITIONS = { "Sides", "Center" }
local BARRIER_FITS = { "Stretch", "Tile" }
local BARRIER_MATERIALS = {
	"Concrete", "Metal", "DiamondPlate", "CorrodedMetal", "Brick", "Granite", "Slate", "Wood", "WoodPlanks",
	"SmoothPlastic", "Plastic",
}
local SHOULDER_LOOKS = { "Same As Road", "Custom" }
-- driveway entrances (Sidewalks tab, see Driveways): how a stretch of sidewalk opens for one (Ramp: sloping up from the road to the
-- sidewalk's height, between sloping sides; Lowered Sidewalk: the whole sidewalk down at the road's height, sloping down to it
-- either side; Open: through the sidewalk at the road's height, between rounded curbs, as a side street's mouth), what it's
-- surfaced with, what the road's edge line does across it, and the settings each keeps of its own (no road keeps them)
local DRIVEWAY = {
	STYLES = { "Ramp", "Lowered Sidewalk", "Open" },
	LOOKS = { "Same As Sidewalk", "Same As Road", "Custom" },
	EDGE_LINES = { "Keep", "Dotted", "None" },
	KEYS = {
		"DrivewayStyle", "DrivewaySides", "DrivewayDepth", "DrivewayLip", "DrivewayLength", "DrivewayLook", "DrivewayMaterial",
		"DrivewayColor", "DrivewayEdgeLine",
	},
}
-- what's placed along a road (Street Features tab, see Street): speed bumps (Speed Bump: short and round; Speed Hump: longer, a car's
-- wheels over it one pair at a time; Speed Table: flat on top; Speed Cushions: separate pads with gaps between, that a bus or a fire
-- engine straddles), crosswalks anywhere along it, manhole covers and storm drains, and a cul-de-sac's turning circle at its end (see
-- CulDeSac); how each may be marked, surfaced and laid out;
-- the settings each keeps of its own (KEYS: no road keeps a bump's, a crosswalk's or a cul-de-sac's), those of the covers and drains a
-- road has all along it (ROAD_KEYS), and what a bump is like by default, by its style (BUMPS)
local STREET = {
	BUMP_STYLES = { "Speed Bump", "Speed Hump", "Speed Table", "Speed Cushions" },
	BUMP_ACROSS = { "Whole Road", "Side You Click" },
	BUMP_MARKS = { "None", "Arrows", "Stripes", "Yellow And Black" },
	LOOKS = { "Same As Road", "Custom" },
	WALK_STYLES = { "Zebra", "Ladder", "Lines", "None" },
	WALK_LINES = { "None", "Stop Lines", "Yield Lines" },
	MANHOLE_SHAPES = { "Round", "Square" },
	MANHOLE_PLACES = { "Alternate Lanes", "Right Lanes", "Left Lanes", "Road Middle" },
	DRAIN_STYLES = { "Grate", "Curb Opening", "Grate And Curb Opening" },
	DRAIN_SIDES = { "Both Sides", "Right Side", "Left Side" },
	-- (street furniture, see Furniture: the pieces, in the page's order, which sides of a road a row of one goes on, how a lamp's arm and a tree's crown are)
	FURNITURE = { "Street Lamp", "Tree", "Bench", "Trash Can", "Fire Hydrant", "Bollard" },
	FURNITURE_SIDES = { "Both Sides", "Right Side", "Left Side", "Alternate Sides" },
	FURNITURE_PANEL = { "FurniturePiece", "FurnitureSides", "FurnitureSpacing" },
	LAMP_STYLES = { "Curved Arm", "Straight Arm", "Globe On Top" },
	TREE_SHAPES = { "Mixed", "Round", "Wide", "Tall" },
	KEYS = {
		["Speed Bump"] = {
			"BumpStyle", "BumpHeight", "BumpLength", "BumpTop", "BumpCushion", "BumpGap", "BumpAcross", "BumpSkipBike", "BumpSkipTransit",
			"BumpSkipHOV", "BumpSkipShoulder", "BumpSkipParking", "BumpMarks", "BumpMarkColor", "BumpLook", "BumpMaterial", "BumpColor",
		},
		Crosswalk = {
			"MidblockRaised", "MidblockHeight", "MidblockRamp", "MidblockWidth", "MidblockStyle", "MidblockStripe", "MidblockGap",
			"MidblockMarkColor", "MidblockLines", "MidblockArrows", "MidblockTactile", "MidblockLook", "MidblockMaterial", "MidblockColor",
		},
		Manhole = { "ManholeShape", "ManholeSize", "ManholeMaterial", "ManholeColor" },
		["Storm Drain"] = { "DrainStyle", "DrainLength", "DrainWidth", "DrainMaterial", "DrainColor" },
		["Cul-De-Sac"] = {
			"CulDeSacRadius", "CulDeSacCorner", "CulDeSacIsland", "CulDeSacIslandRadius", "CulDeSacIslandHeight", "CulDeSacIslandCurb",
			"CulDeSacIslandMaterial", "CulDeSacIslandColor",
		},
		["Street Lamp"] = { "FurnitureGap", "LampStyle", "LampHeight", "LampLight", "FurnitureColor", "StreetLampModel" },
		Tree = { "FurnitureGap", "TreeShape", "TreeHeight", "StreetTreeModel" },
		Bench = { "FurnitureGap", "FurnitureColor", "StreetBenchModel" },
		["Trash Can"] = { "FurnitureGap", "FurnitureColor", "TrashCanModel" },
		["Fire Hydrant"] = { "FurnitureGap", "FireHydrantModel" },
		Bollard = { "FurnitureGap", "FurnitureColor", "BollardModel" },
	},
	ROAD_KEYS = {
		"Manholes", "ManholeSpacing", "ManholePlace", "ManholeShape", "ManholeSize", "ManholeMaterial", "ManholeColor", "StormDrains",
		"DrainSpacing", "DrainSides", "DrainStyle", "DrainLength", "DrainWidth", "DrainMaterial", "DrainColor",
	},
	BUMPS = {
		["Speed Bump"] = { BumpHeight = 0.4, BumpLength = 3, BumpTop = 0, BumpMarks = "Yellow And Black" },
		["Speed Hump"] = { BumpHeight = 0.4, BumpLength = 12, BumpTop = 0, BumpMarks = "Arrows" },
		["Speed Table"] = { BumpHeight = 0.4, BumpLength = 22, BumpTop = 10, BumpMarks = "Arrows" },
		["Speed Cushions"] = { BumpHeight = 0.35, BumpLength = 8, BumpTop = 3, BumpMarks = "Arrows" },
	},
}
-- traffic (AI Traffic tab, see Traffic, TrafficScript): what the nodes along a road's lanes are, how each is linked to those that may
-- come next, how the script's cars are moved; and every setting of it (KEYS), and of the arrows on placed points, which shares their
-- image: the panel's alone, no road keeps them
local TRAFFIC = {
	NODES_AS = { "Parts", "Attachments" },
	LINKS = { "Object Values", "Attributes", "None" },
	MOVE_BY = { "Physics", "Anchored" },
	-- (the AI Cars tab, see CarsTab: where cars come in, how often they change lanes, when their headlights are on, who may drive on a road,
	-- what kinds of car there are and how they drive, and what models of one's own stand for as signs)
	COME_IN = { "At Road Ends", "Anywhere", "Near Players" },
	LANE_CHANGES = { "Never", "Now And Then", "Often" },
	HEADLIGHTS = { "Off", "At Night", "Always" },
	ALLOW = { "Everyone", "No Long Vehicles", "Buses And Taxis", "Emergency Only" },
	CAR_KINDS = { "Car", "Truck", "Bus", "Taxi", "Emergency" },
	STYLES = { "Normal", "Calm", "Aggressive" },
	OWN_SIGNS = { "Stop Sign", "Yield Sign", "Speed Limit Sign" },
	-- (emergency vehicles: when AI ones are called somewhere (Never: none of what follows counts for them); what their sirens sound like (Wail and Yelp come
	-- in here once their sounds are uploaded: see SOUNDS in DriverCalls); how their lights flash; and what lights without a siren mean to others)
	CALLS = { "Never", "Now And Then", "Often", "Always", "When A Script Says So" },
	SIREN_SOUNDS = { "None", "My Own Sound" },
	SIREN_LIGHTS = { "Taking Turns", "Double Flash", "Slow" },
	LIGHTS_ONLY = { "Slow Down And Pass Wide", "Make Way", "Nothing" },
	-- (what the driving script goes by, each one of its attributes, and the setting it comes from: see TrafficScript)
	DRIVER = {
		MaxCars = "TrafficCars", SpeedPercent = "TrafficCarSpeed", Gap = "TrafficGap", StopForPlayers = "TrafficStopForPlayers",
		StopForVehicles = "TrafficStopForVehicles", MoveBy = "TrafficCarsMove",
		CarsFolder = "TrafficCarsFolder", ComeIn = "TrafficComeIn", NearPlayers = "TrafficNear", LaneChanges = "TrafficLaneChanges", TurnOnRed = "TrafficTurnOnRed",
		Sirens = "TrafficSirens", TurnSignals = "TrafficSignals", Headlights = "TrafficHeadlights", Honking = "TrafficHonking", HornSound = "TrafficHorn",
		Crashes = "TrafficCrashes", MaxPeople = "TrafficPeople", PeopleSpeed = "TrafficPeopleSpeed", PeopleFolder = "TrafficPeopleFolder",
		Calls = "TrafficCalls", SirenSound = "TrafficSirenSound", SirenSoundId = "TrafficSirenId", SirenVolume = "TrafficSirenVolume",
		SirenLights = "TrafficSirenLights", SirenHeadlights = "TrafficSirenHeads", Flashers = "TrafficFlashers", FindSirens = "TrafficFindSirens",
		LightsOnly = "TrafficLightsOnly",
	},
	KEYS = {
		"TurnNoRed", "TrafficComeIn", "TrafficNear", "TrafficLaneChanges", "TrafficTurnOnRed", "TrafficSirens", "TrafficSignals", "TrafficHeadlights",
		"TrafficHonking", "TrafficHorn", "TrafficCrashes", "TrafficPeople", "TrafficPeopleSpeed", "TrafficPeopleFolder", "TrafficBusy", "TrafficAllow",
		"TrafficCalls", "TrafficSirenSound", "TrafficSirenId", "TrafficSirenVolume", "TrafficSirenLights", "TrafficSirenHeads", "TrafficFlashers",
		"TrafficFindSirens", "TrafficLightsOnly", "CarCalls",
		"CarKind", "CarShare", "CarSpeed", "CarStyle", "CarSiren", "OwnSignKind", "OwnSignSpeed", "RouteName", "RouteVehicles", "RouteModel", "RouteDwell",
		"TrafficNodesAs", "TrafficSpacing", "TrafficNodeSize", "TrafficNodeHeight", "TrafficShow", "TrafficColor", "TrafficArrows",
		"TrafficSpeed", "TrafficBusLanes", "TrafficHOVLanes", "TrafficFollow", "TrafficFolderName", "TrafficRoadName", "TrafficLaneName",
		"TrafficJunctionName", "TrafficTurnName", "TrafficNodeName", "TrafficStartName", "TrafficEndName", "TrafficStopName",
		"TrafficTurnNodeName", "TrafficLinks", "TrafficLinkName", "TrafficOwnName", "TrafficOwnSpeed", "TrafficCars", "TrafficCarSpeed",
		"TrafficGap", "TrafficStopForPlayers", "TrafficStopForVehicles", "TrafficCarsMove", "TrafficCarsFolder", "TrafficScriptName", "ArrowTexture", "PointArrows",
	},
}
-- AI trains and trams (AI Trains tab, see TrainScript): where they run, what comes with the plugin (MODELS; TRAMS: for tram lines), how their cars
-- are moved, what one with its front at one end only does at the end of its line (ENDS), what becomes of a player one hits, when their lights are on and when
-- they sound the horn; how low and high each number may be; what
-- the script in a game goes by, each an attribute of it, and the setting it comes from (DRIVER); what everything of them in a place is found by,
-- whatever it's called, each an attribute (MARKS: the paths' folder, the lines', the models', the script, the running trains' folder in a game);
-- and every setting of it (KEYS): the panel's alone, no road or track keeps them
local TRAINS = {
	RUN = { "Whole Network", "Lines You Made" },
	MODELS = { "Commuter Train", "Metro", "Freight Train", "Steam Train" },
	TRAMS = { "Tram" },
	MOVE_BY = { "Physics", "Anchored" },
	ENDS = { "Turn Round", "Drive Back" },
	HITS = { "Pushed Aside", "Die" },
	LIGHTS = { "Off", "At Night", "Always" },
	HORN = { "Never", "At Crossings", "At Crossings And Stations" },
	RANGES = {
		TrainCount = { 0, 40 }, TrainCars = { 0, 20 }, TrainSpeed = { 10, 300 }, TramSpeed = { 10, 150 }, TrainDwell = { 0, 600 },
		TrainLineTrains = { 1, 20 }, TrainLineCars = { 0, 20 }, TrainLineSpeed = { 0, 300 }, TrainLineDwell = { 0, 600 },
	},
	DRIVER = {
		Run = "TrainRun", Model = "TrainModel", TramModel = "TramModel", Trains = "TrainCount", Cars = "TrainCars", Speed = "TrainSpeed", TramSpeed = "TramSpeed",
		StopAtStations = "TrainStops", Dwell = "TrainDwell", Doors = "TrainDoors", EndOfLine = "TrainEnd", Ride = "TrainRide", StopForThings = "TrainStopFor",
		Hits = "TrainHits",
		Lights = "TrainLights", Horn = "TrainHorn", HornSound = "TrainHornId", RunningSound = "TrainSoundId", DoorSound = "TrainDoorId", MoveBy = "TrainMove",
		TrainsFolder = "TrainsFolder", ModelsFolder = "TrainModelsFolder",
	},
	MARKS = {
		PATHS = "RoadBuilderTrains", LINES = "RoadBuilderTrainLines", MODELS = "RoadBuilderTrainModels", SCRIPT = "RoadBuilderTrainScript",
		RUNNING = "RoadBuilderTrainCars",
	},
	KEYS = {
		"TrainRun", "TrainModel", "TramModel", "TrainCount", "TrainCars", "TrainSpeed", "TramSpeed", "TrainStops", "TrainDwell", "TrainDoors", "TrainEnd", "TrainRide",
		"TrainStopFor", "TrainHits", "TrainLights", "TrainHorn", "TrainHornId", "TrainSoundId", "TrainDoorId", "TrainMove", "TrainsFolder",
		"TrainModelsFolder", "TrainScriptName", "TrainLineName", "TrainLineTrains", "TrainLineModel", "TrainLineCars", "TrainLineSpeed", "TrainLineDwell",
	},
}
-- traffic lights at intersections (Traffic Lights tab, see TrafficLights, LightScript): what the lights hang from (Mast Arms: a pole at the
-- far corner with an arm out over the road; Posts: poles beside it; Span Wires: cables across it), how a light's lamps lie, how many each way
-- in has, how traffic turning across the other way goes, which ways go together, what has them change; the pedestrian signals' look; where bike
-- signals stand, and when bikes go; the names of their parts (see Materials.KINDS; what lights up has the attribute Lamp besides); and the settings each set keeps of its own (KEYS)
local LIGHTS = {
	-- (whose models their pieces are: SR Studios' own, those of a country or a part of the world, see SignalStyles, or built of plain parts)
	MODELS = {
		"SR Studios", "United Kingdom", "Europe", "Germany", "France", "Netherlands", "Nordic", "Australia", "Japan", "South Korea", "China", "Canada", "Quebec",
		"Simple Parts",
	},
	HOLDERS = { "Mast Arms", "Posts", "Span Wires" },
	HEADS = { "Vertical", "Horizontal" },
	EACH = { "Every Lane", "Every Way In" },
	TURNS = { "Automatic", "On Their Own Arrow", "Flashing Arrow", "Give Way" },
	ORDERS = { "Opposite Ways Together", "One Way At A Time" },
	CYCLES = { "On A Timer", "When Someone Waits" },
	WALKS = { "Hand And Person", "Red And Green Person" },
	-- (what people see when they may no longer set out, till those on the road are across)
	WALK_ENDS = { "Flashing Hand", "Flashing Green", "Flashing Red", "Yellow Person", "Nothing" },
	BIKES_AT = { "Across The Intersection", "By The Stop Line", "Both" },
	BIKES_GO = { "With The Cars", "Before The Cars", "On Their Own" },
	POLE_MATERIALS = { "Metal", "DiamondPlate", "CorrodedMetal", "Concrete", "Wood", "SmoothPlastic", "Plastic" },
	PIECES = {
		"LightPole", "LightBase", "LightArm", "LightBrace", "LightHousing", "LightBackplate", "LightVisor", "LightLens", "LightBracket",
		"WalkHousing", "WalkVisor", "WalkBracket", "WalkButton", "ControlBox", "ControlBoxBase", "StreetName", "WarnBack", "WarnEdge", "WarnFace",
	},
	KEYS = {
		"LightsModels", "LightsOn", "LightsHeads", "LightsEach", "LightsHeight", "LightsBackplates", "LightsVisors", "LightsPoleLight", "LightsNearSide",
		"LightsFar", "LightsRedYellow", "LightsGreenFlash", "LightsWalkEnd",
		"LightsPoleMaterial", "LightsPoleColor", "LightsHeadColor", "LightsNames", "LightsBox", "LightsWalk", "LightsWalkStyle",
		"LightsWalkTimer", "LightsWalkButtons", "LightsWorking", "LightsCycle", "LightsTurns", "LightsOrder", "LightsGreen", "LightsArrow",
		"LightsYellow", "LightsAllRed", "LightsWalkTime", "LightsMainRoad", "LightsBike", "LightsBikeAt", "LightsBikeGo", "LightsBikeLead",
		"LightsBikeGreen", "LightsWarn", "LightsWarnStyle", "LightsWarnAhead", "LightsWarnEarly", "LightsWarnBoth", "LightHeadModel",
		"LightArrowModel", "BikeSignalModel", "WalkSignalModel", "LightWarningModel", "LightBoxModel", "LightsAs",
	},
}
-- road signs (Road Signs tab, see Signs, SignScript): the kinds, whose look they have, what they stand on, what a speed is in, which signs an
-- intersection gets at once; the names of their parts; the settings every sign keeps, and each kind's own
local SIGNS = {
	KINDS = { "Stop Sign", "Yield Sign", "Speed Limit Sign", "Speed Reminder Sign", "Speed Camera", "Do Not Enter Sign", "One Way Sign" },
	STYLES = { "United States", "United Kingdom", "Europe", "Japan" },
	POSTS = { "Round", "Square", "Wood" },
	UNITS = { "mph", "km/h" },
	AT = { "Stop Signs On Side Roads", "Stop Signs On Every Road", "Yield Signs On Side Roads", "Yield Signs On Every Road" },
	CAMERAS = { "SR Studios", "Simple Parts" },
	WATCHES = { "Cars Coming Toward It", "Both Ways" },
	PIECES = {
		"SignPost", "SignBase", "SignFace", "SignEdge", "SignBack", "SignPlate", "SignBracket", "ReminderBox", "SolarPanel", "SolarFrame",
	},
	KEYS = { "SignStyle", "SignSize", "SignHeight", "SignGap", "SignBothSides", "SignPost", "SignPostColor", "SignTraffic", "SignsAs" },
	OWN = {
		["Stop Sign"] = { "SignStopText", "SignAllWay", "RoadStopSignModel" },
		["Yield Sign"] = { "SignYieldText", "RoadYieldSignModel" },
		["Speed Limit Sign"] = { "SignSpeed", "SignUnit", "SignStuds", "RoadSpeedSignModel" },
		["Speed Reminder Sign"] = {
			"SignSpeed", "SignUnit", "SignStuds", "ReminderText", "ReminderLights", "ReminderSolar", "ReminderRange", "ReminderWorking",
			"RoadReminderSignModel",
		},
		["Speed Camera"] = {
			"SignUnit", "SignStuds", "CameraModels", "CameraLimit", "CameraGrace", "CameraWays", "CameraFlash", "CameraSign", "CameraAhead", "CameraAI",
			"CameraFine", "CameraFineFrom", "ReminderWorking", "RoadSpeedCameraModel",
		},
		["Do Not Enter Sign"] = { "RoadNoEntrySignModel" },
		["One Way Sign"] = { "RoadOneWaySignModel" },
	},
	-- (the panel's alone: which kind is placed next, and what an intersection gets)
	PANEL = { "SignKind", "SignAt" },
}
-- (all a sign of `kind` keeps)
function SIGNS.keysOf(kind: string): { string }
	local keys = table.clone(SIGNS.KEYS)
	for _, k in SIGNS.OWN[kind] or {} do
		table.insert(keys, k)
	end
	return keys
end
-- a city from OpenStreetMap (Import City tab, see CityTags for what's made of the map): how big a square of it (METERS: how many across each
-- is), what of it is built (ON: what each choice of Build turns on, one of PARTS: bridges and roundabouts in each, as streets that pass over one
-- another would overlap without; Everything On The Map: all of them; My Choice: those switched on), at what scale (STUDS: how many a meter is), the
-- side they drive on (Automatic: as in that country) and where it goes; what there is to switch on and off for My Choice, in the tab's order ({ its
-- setting, its label }); how many streets and parts there's a warning from, and how many streets are too many; and every setting of it (KEYS):
-- the panel's alone, no road keeps them
local CITY = {
	SIZES = { "Small (300 m)", "Medium (600 m)", "Large (1 km)" },
	METERS = { ["Small (300 m)"] = 300, ["Medium (600 m)"] = 600, ["Large (1 km)"] = 1000 },
	BUILDS = { "Streets Only", "Streets And Sidewalks", "Everything On The Map", "My Choice" },
	ON = {
		["Streets Only"] = { "CityBridges", "CityRoundabouts" },
		["Streets And Sidewalks"] = { "CitySidewalks", "CityCrosswalks", "CityBridges", "CityRoundabouts" },
	},
	SCALES = { "Real Size", "Smaller" },
	STUDS = { ["Real Size"] = 1 / 0.28, Smaller = 3 },
	DRIVE_ON = { "Automatic", "Right", "Left" },
	WHERE = { "Middle Of The Place", "In Front Of The Camera" },
	PARTS = {
		{ "CitySidewalks", "Sidewalks" }, { "CityCrosswalks", "Crosswalks" }, { "CityParking", "Street Parking" }, { "CityBikeLanes", "Bike Lanes" },
		{ "CityBusLanes", "Bus Lanes" }, { "CityTurnLanes", "Turn Lanes" }, { "CityRoundabouts", "Roundabouts" },
		{ "CityBridges", "Bridges And Tunnels" }, { "CityRamps", "Ramps" }, { "CityLights", "Traffic Lights" },
		{ "CitySigns", "Stop And Yield Signs" }, { "CitySpeeds", "Speed Limits" }, { "CityBumps", "Speed Bumps" }, { "CityBusStops", "Bus Stops" },
		{ "CityDriveways", "Driveways" }, { "CityServiceRoads", "Service Roads" }, { "CityRails", "Rails" }, { "CityTrams", "Trams" },
		{ "CityFurniture", "Street Furniture" },
	},
	-- (trees, lamps, benches and the like: with sidewalks or without, by a switch of its own; so many of them at the most)
	MOST_FURNITURE = 2000,
	WARN_STREETS = 300,
	WARN_PARTS = 20000,
	MOST_STREETS = 1000,
	KEYS = {
		"CityPlace", "CitySize", "CityBuild", "CityScale", "CitySidewalks", "CityCrosswalks", "CityParking", "CityBikeLanes", "CityBusLanes",
		"CityTurnLanes", "CityRoundabouts", "CityBridges", "CityRamps", "CityLights", "CitySigns", "CitySpeeds", "CityBumps", "CityBusStops",
		"CityDriveways", "CityServiceRoads", "CityRails", "CityTrams", "CityFurniture", "CityFillIn", "CityCountryLooks", "CityDriveOn", "CityGround",
		"CityDetailedSidewalks", "CityWhere", "CityThoseToo",
	},
}
-- the ground under and beside roads and tracks (Terrain tab, see Ground): whether it's left as it is, kept off them (cut away where it stands
-- over one, no grass blades on it or beside it) or fitted to them (that, and a bank under one that floats); what lies under and beside one, in
-- the strip along it, and on the slopes from there on; what happens in water; and how closely points are laid on the ground (see GroundLine);
-- the settings each road and track keeps of its own (KEYS: only where its ground isn't left as it is, see RAIL.forRoad), and the panel's alone
-- (PANEL); the least and the most each number may be (RANGES); and over how many studs the ground is evened out for each of CLOSELY (EVEN)
local GROUND: any = {
	MODES = { "Leave It", "Keep It Off The Road", "Fit It To The Road" },
	MATERIALS = {
		"Ground", "Rock", "Asphalt", "Concrete", "Pavement", "Cobblestone", "Sand", "Mud", "Slate", "Basalt", "Limestone", "Sandstone", "Brick",
		"Snow", "Salt",
	},
	UNDER = { "As It Is But No Blades" },
	STRIPS = { "Same As Under It" },
	SLOPES = { "As The Ground There" },
	WATERS = { "Leave It", "Fill It In (Causeway)" },
	CLOSELY = { "Evenly", "Closely", "Gently" },
	KEYS = {
		"GroundMode", "GroundUnder", "GroundBeside", "GroundStrip", "GroundDepth", "GroundSlope", "GroundSlopeAs", "GroundMost", "GroundWater",
		"GroundKeep",
	},
	PANEL = { "LineSteepest", "LineSmooth" },
	RANGES = {
		GroundBeside = { 6, 60 }, GroundDepth = { 4, 40 }, GroundSlope = { 1, 10 }, GroundMost = { 4, 200 }, LineSteepest = { 1, 30 },
	},
	EVEN = { Evenly = 100, Closely = 40, Gently = 250 },
	-- What was chosen, or goes by how Studio draws terrain (with GroundCells.occupancy: all there is of that): how far under a road's top the
	-- ground lies at its edges, and under its middle, where nobody sees it (from afar terrain is drawn coarser: less of it shows through)
	SINK = 0.5,
	DIP = 3,
	-- (ground with air between it and the road stays from that many studs over it on: a natural arch, a cave's roof, and what they stand on)
	ROOF = 14,
	-- (the thinnest piece that counts as pavement: paint is thinner; how long a piece of road is looked at at once, for Most To Cut Or Fill; what
	-- heights are rounded to before they're kept, so the ground comes out the same each time)
	THICK = 0.3,
	LENGTH = 16,
	ROUND = 1 / 50,
	-- (how far from a cell's middle its look reaches, blades and all; how far past a tunnel's lining the ground over it is left alone)
	LOOK = 6.5,
	LINING = 6,
	-- (what has blades, and what it is without them: nearly the same color)
	BLADES = { Grass = "LeafyGrass" },
	-- (where the ground as it was is kept, in ServerStorage; and how many seconds after a road's model is gone by hand its ground comes back)
	FOLDER = "RoadBuilderGround",
	WAIT = 0.5,
}
for _, list in { GROUND.UNDER, GROUND.STRIPS, GROUND.SLOPES } do
	table.move(GROUND.MATERIALS, 1, #GROUND.MATERIALS, #list + 1, list)
end
-- Whether settings `set` ask for anything to be done with the ground: Leave It doesn't, nor does what was built before there was a choice.
function GROUND.asked(set: any): boolean
	return set.GroundMode ~= nil and set.GroundMode ~= GROUND.MODES[1]
end
-- banked curves (see Banking): how steeply each banks (by its radius, for traffic at Design Speed; or every one at the
-- Bank Angle), and what stays where the road lay unbanked
local BANK_BY = { "Design Speed", "Fixed Angle" }
local BANK_PIVOTS = { "Inside Edge", "Centerline", "Outside Edge" }
-- Whether this copy of the plugin was installed from the Creator Store: Studio names its Plugin object cloud_<asset id>
-- (one loaded from a file in the Plugins folder is user_<file>). Roblox lets only local plugins upload assets
-- (AssetService:CreateAssetAsync), so a store copy has no Generated Mesh and makes no marking texture of its own (see
-- PIECE_CLASSES, noUploads).
local CLOUD_PLUGIN = string.find(string.lower(plugin.Name), "^cloud_") ~= nil
-- what each kind of piece is built from (see RoadAs), and what collides where it's a Generated Mesh (see
-- GeneratedMeshCollision)
local PIECE_CLASSES = { "Part", "Union", "MeshPart" }
if not CLOUD_PLUGIN then
	table.insert(PIECE_CLASSES, "Generated Mesh")
end
-- the settings of what each kind of piece is built from (one of PIECE_CLASSES; see Materials.KINDS): a road's; and those of what's laid
-- along and by roads (tracks, tram lines' too; what stands beside them; what stands at level crossings; stations and stops). And what's on a
-- road's banked curves: as its kind of piece is, or something else than the rest of the road (Banked Curves)
local PIECE_KEYS = {
	"RoadAs", "LinesAs", "BarriersAs", "SidewalksAs", "MedianAs", "ShouldersAs", "BikeLanesAs", "ParkingAs", "TransitLanesAs",
	"PlatformAs", "BridgesAs", "TunnelsAs", "StreetAs",
}
local OTHER_PIECE_KEYS = { "TracksAs", "TracksideAs", "CrossingsAs", "StopsAs", "LightsAs", "SignsAs" }
local BANKED_AS = { "Same As The Rest", table.unpack(PIECE_CLASSES) }
-- railway tracks (Build: Railway, see Rails) and the level crossings where they cross roads (see Crossings): what a track
-- lies on (Ballast: sleepers in a bed of stones; Concrete Slab: rails fixed to a slab; Street: rails flush in paving, as a
-- tram's; Grass: flush in grass; None: sleepers on the ground), its rails' shape (a head, web and foot, or one block), what a
-- crossing is paved with between and beside the rails, whose signs, lights and gates it has, how far the gates reach (across
-- the lanes coming in, or the whole road) and how they stand; the materials there are for them; and the look each bed and
-- surface comes with ({ material, color }: choosing another swaps it for that one's, never one you picked)
local RAIL = {
	BEDS = { "Ballast", "Concrete Slab", "Street", "Grass", "None" },
	SHAPES = { "I-Shaped", "Block" },
	-- (which way a switch is set, and what stands by it to work it: see Switches)
	SWITCH_SETS = { "Straight On", "To The Branch" },
	SWITCH_GEARS = { "None", "Motor", "Lever Stand" },
	-- (what stands beside a track, see Trackside: where the masts holding its overhead wires do, and what they are; its
	-- signals' look, the side of the track they stand on, for the trains going which way, and what they show; its buffer
	-- stops' look, and at which of its ends)
	WIRE_MASTS = { "Side", "Between Tracks", "Portals" },
	MAST_STYLES = { "H-Beam", "Lattice", "Round Pole", "Concrete" },
	SIGNAL_STYLES = { "United States", "United Kingdom", "Europe", "Japan", "Semaphore" },
	SIGNAL_SIDES = { "Automatic", "Right", "Left" },
	SIGNAL_WAYS = { "Both Ways", "Forward Only", "Backward Only" },
	SIGNAL_ASPECTS = { "Green", "Yellow", "Red" },
	BUFFER_STYLES = { "None", "Steel Frame", "Timber", "Concrete Block", "Wheel Stops" },
	BUFFER_ENDS = { "Both Ends", "Start", "Finish" },
	WIRES_AS = { "Rope Constraints", "Parts" },
	-- (tram lines, see Trams: how many tracks, where on the road they run, the paving they have of their own, how their wires
	-- are hung, and on what)
	TRAM_TRACKS = { "Two Tracks", "One Track" },
	TRAM_PLACES = { "Inner Lanes", "Outer Lanes", "Middle" },
	TRAM_PAVINGS = { "None", "Under Each Track", "Across Both Tracks" },
	TRAM_WIRES = { "None", "Span Wires", "Side Poles", "Center Poles" },
	POLE_STYLES = { "Round Pole", "Lattice", "H-Beam", "Concrete" },
	-- (stops, see Stops: which sides of its track a station's platforms are on, what they end in and what's over them, and the
	-- line along a platform's edge; whether a tram stop has one for each direction; what marks a bus stop on the road; what a
	-- shelter's walls are, and the sign at a tram or bus stop)
	STATION_SIDES = { "Both Sides", "Left Side", "Right Side", "Between Tracks" },
	STATION_ENDS = { "Ramps", "Stairs", "None" },
	STATION_ROOFS = { "Shelters", "Canopy", "None" },
	STOP_EDGES = { "Yellow Line", "White Line", "Tactile Paving", "None" },
	TRAM_STOP_SIDES = { "Both Directions", "Clicked Side" },
	BUS_MARKINGS = { "None", "Box", "Box And Words" },
	SHELTER_STYLES = { "Glass", "Solid", "Open" },
	STOP_SIGNS = { "Flag", "Round", "Square", "None" },
	-- (which side of its track a station's building is on, where it has a model for one)
	BUILDING_SIDES = { "Right Side", "Left Side", "Both Sides" },
	SURFACES = { "Concrete Panels", "Rubber Panels", "Timber", "Asphalt" },
	STYLES = { "United States", "United Kingdom", "Europe", "Japan" },
	GATES = { "Half Gates", "Full Gates" },
	GATE_POSES = { "Raised", "Lowered" },
	MATERIALS = {
		"Pebble", "Slate", "Rock", "Ground", "Concrete", "Asphalt", "Pavement", "Cobblestone", "Brick", "Granite", "Limestone",
		"Basalt", "Grass", "LeafyGrass", "Wood", "WoodPlanks", "Metal", "DiamondPlate", "CorrodedMetal", "Rubber", "SmoothPlastic",
		"Plastic",
	},
	BED_LOOKS = {
		Ballast = { "Pebble", { 118, 112, 105 } },
		["Concrete Slab"] = { "Concrete", { 165, 163, 157 } },
		Street = { "Asphalt", { 55, 55, 60 } },
		Grass = { "Grass", { 86, 125, 70 } },
	},
	SURFACE_LOOKS = {
		["Concrete Panels"] = { "Concrete", { 150, 148, 142 } },
		["Rubber Panels"] = { "Rubber", { 48, 48, 50 } },
		Timber = { "WoodPlanks", { 105, 82, 62 } },
		Asphalt = { "Asphalt", { 55, 55, 60 } },
	},
}
-- Models of your own for what's built at stops, along tracks and at level crossings (see OwnModels): each piece's setting (the
-- name of the model it uses; "": the built-in one), what it's called, the folder its models are kept in, and the tab they're
-- picked on
RAIL.MODELS = {
	{ kind = "Station", key = "StationModel", label = "Whole Station", folder = "Stations", tab = "Stops" },
	{ kind = "TramStop", key = "TramStopModel", label = "Whole Tram Stop", folder = "Tram Stops", tab = "Stops" },
	{ kind = "BusStop", key = "BusStopModel", label = "Whole Bus Stop", folder = "Bus Stops", tab = "Stops" },
	{ kind = "Platform", key = "StopPlatformModel", label = "Platform", folder = "Platforms", tab = "Stops" },
	{ kind = "Roof", key = "StationRoofModel", label = "Station Roof", folder = "Station Roofs", tab = "Stops" },
	{ kind = "Building", key = "StationBuildingModel", label = "Station Building", folder = "Station Buildings", tab = "Stops", none = "None" },
	{ kind = "Shelter", key = "StopShelterModel", label = "Shelter", folder = "Shelters", tab = "Stops" },
	{ kind = "Bench", key = "StopBenchModel", label = "Bench", folder = "Benches", tab = "Stops" },
	{ kind = "Light", key = "StopLightModel", label = "Platform Light", folder = "Platform Lights", tab = "Stops" },
	{ kind = "StopSign", key = "StopSignModel", label = "Stop Sign", folder = "Stop Signs", tab = "Stops" },
	{ kind = "NameBoard", key = "StopBoardModel", label = "Name Board", folder = "Name Boards", tab = "Stops" },
	{ kind = "Track", key = "TrackModel", label = "Track", folder = "Tracks", tab = "Rails" },
	{ kind = "SwitchGear", key = "SwitchGearModel", label = "Switch Gear", folder = "Switch Gear", tab = "Rails" },
	{ kind = "Mast", key = "WireMastModel", label = "Wire Mast", folder = "Wire Masts", tab = "Trackside" },
	{ kind = "Signal", key = "SignalModel", label = "Signal", folder = "Signals", tab = "Trackside" },
	{ kind = "BufferStop", key = "BufferStopModel", label = "Buffer Stop", folder = "Buffer Stops", tab = "Trackside" },
	{ kind = "CrossingSign", key = "CrossingSignModel", label = "Crossing Sign", folder = "Crossing Signs", tab = "Crossings" },
	{ kind = "Gate", key = "CrossingGateModel", label = "Gate", folder = "Gates", tab = "Crossings" },
	{ kind = "AheadSign", key = "CrossingAheadModel", label = "Sign Ahead", folder = "Signs Ahead", tab = "Crossings" },
	{ kind = "TramPole", key = "TramPoleModel", label = "Tram Pole", folder = "Tram Poles", tab = "Trams" },
	{ kind = "TrafficLight", key = "LightHeadModel", label = "Traffic Light", folder = "Traffic Lights", tab = "Lights" },
	{ kind = "ArrowLight", key = "LightArrowModel", label = "Arrow Light", folder = "Arrow Lights", tab = "Lights" },
	{ kind = "WalkSignal", key = "WalkSignalModel", label = "Pedestrian Signal", folder = "Pedestrian Signals", tab = "Lights" },
	{ kind = "BikeSignal", key = "BikeSignalModel", label = "Bike Signal", folder = "Bike Signals", tab = "Lights" },
	{ kind = "LightWarning", key = "LightWarningModel", label = "Warning Sign", folder = "Light Warning Signs", tab = "Lights" },
	{ kind = "LightBox", key = "LightBoxModel", label = "Control Box", folder = "Control Boxes", tab = "Lights" },
	{ kind = "RoadStopSign", key = "RoadStopSignModel", label = "Stop Sign", folder = "Road Stop Signs", tab = "Signs" },
	{ kind = "RoadYieldSign", key = "RoadYieldSignModel", label = "Yield Sign", folder = "Yield Signs", tab = "Signs" },
	{ kind = "RoadSpeedSign", key = "RoadSpeedSignModel", label = "Speed Limit Sign", folder = "Speed Limit Signs", tab = "Signs" },
	{ kind = "RoadReminderSign", key = "RoadReminderSignModel", label = "Speed Reminder Sign", folder = "Speed Reminder Signs", tab = "Signs" },
	{ kind = "RoadSpeedCamera", key = "RoadSpeedCameraModel", label = "Speed Camera", folder = "Speed Cameras", tab = "Signs" },
	{ kind = "RoadNoEntrySign", key = "RoadNoEntrySignModel", label = "Do Not Enter Sign", folder = "Do Not Enter Signs", tab = "Signs" },
	{ kind = "RoadOneWaySign", key = "RoadOneWaySignModel", label = "One Way Sign", folder = "One Way Signs", tab = "Signs" },
	{ kind = "StreetLamp", key = "StreetLampModel", label = "Street Lamp", folder = "Street Lamps", tab = "Street" },
	{ kind = "StreetTree", key = "StreetTreeModel", label = "Tree", folder = "Trees", tab = "Street" },
	{ kind = "StreetBench", key = "StreetBenchModel", label = "Bench", folder = "Street Benches", tab = "Street" },
	{ kind = "TrashCan", key = "TrashCanModel", label = "Trash Can", folder = "Trash Cans", tab = "Street" },
	{ kind = "FireHydrant", key = "FireHydrantModel", label = "Fire Hydrant", folder = "Fire Hydrants", tab = "Street" },
	{ kind = "Bollard", key = "BollardModel", label = "Bollard", folder = "Bollards", tab = "Street" },
}
local MESH_COLLISIONS = { "Invisible Parts", "Mesh" }
-- bridges (see Bridges): the kinds, and each one's choices: the girders under the deck, the piers, a truss's place
-- (beside the deck, rising over it; Pony: too low to be braced over it; under it) and pattern, an arch's (over the deck,
-- its feet below it; Tied: its feet on the deck; under it; Viaduct: one between every two piers), a cable-stayed bridge's
-- pylons and how their stays spread
local BRIDGE_TYPES = { "Beam", "Truss", "Arch", "Suspension", "Cable-Stayed", "Cantilever", "Custom" }
local DECK_STYLES = { "Box Girder", "I-Beams", "Slab" }
local PIER_STYLES = { "Hammerhead", "Twin Columns", "Round Columns", "Wall", "None" }
local TRUSS_POSITIONS = { "Through", "Pony", "Deck" }
local TRUSS_PATTERNS = { "Warren", "Warren With Verticals", "Pratt", "Howe" }
local ARCH_STYLES = { "Through", "Tied", "Deck", "Viaduct" }
local PYLON_STYLES = { "H-Frame", "A-Frame", "Inverted Y", "Diamond", "Single Mast", "Twin Masts" }
local STAY_ARRANGEMENTS = { "Fan", "Semi-Fan", "Harp" }
-- a suspension bridge's towers (Portal: legs and cross beams; Art Deco: stepped legs and portal struts; X-Braced: braced
-- in X's over traffic), how many it has (Single Tower: self-anchored, its cables tied to the deck's ends), and how its
-- lines hang (Inclined: in a zigzag, pairs meeting at the deck)
local TOWER_STYLES = { "Portal", "Art Deco", "X-Braced" }
local SUSPENSION_LAYOUTS = { "Two Towers", "Single Tower" }
local HANGER_STYLES = { "Vertical", "Inclined" }
-- what a bridge's cables, suspension lines, hangers and stays are built as (see Bridges): ropes (RopeConstraints, no part
-- each) or cylinder parts
local CABLES_AS = { "Rope Constraints", "Parts" }
local BRIDGE_MATERIALS = {
	"Concrete", "Metal", "DiamondPlate", "CorrodedMetal", "Granite", "Slate", "Limestone", "Sandstone", "Cobblestone", "Brick",
	"Basalt", "Wood", "WoodPlanks", "SmoothPlastic", "Plastic",
}
-- tunnels (see Tunnels): the kinds (their cross-sections: Box, a flat roof on upright walls, as cut and covered; Arch,
-- upright walls under a rounded roof; Horseshoe, walls curving in to the floor under a round crown, as a mountain
-- tunnel's; Circular, a bored tube, the road across it; Gallery, a roof on a wall at the hill side and columns at the
-- other, open; Rock, no lining: the terrain carved out, its faces in a rock material; Custom, a tunnel template of your
-- own), what's looked for over the road, what happens to parts in a tunnel's way (cut out of them with solid modeling,
-- left, or taken away), what walks beside the road inside one (the road's own sidewalks, raised walkways of its own, or
-- nothing), which sides those walkways are on, what stands down the middle, a gallery's open side, the portal at each
-- end (a flat headwall round the opening; the lining run on out of the hill as a hood, or cut back on a slant; or
-- nothing) and the lights
local TUNNEL_TYPES = { "Box", "Arch", "Horseshoe", "Circular", "Gallery", "Rock", "Custom" }
local TUNNEL_DETECTS = { "Terrain And Parts", "Terrain", "Parts" }
local TUNNEL_PART_MODES = { "Cut Out", "Keep", "Remove" }
local TUNNEL_WALKWAYS = { "Road's Sidewalks", "Raised Walkways", "None" }
local WALKWAY_SIDES = { "Both", "Left", "Right" }
local MIDDLE_SUPPORTS = { "None", "Pillars", "Wall" }
local GALLERY_SIDES = { "Auto", "Left", "Right" }
local PORTAL_STYLES = { "Headwall", "Hood", "Bevelled", "None" }
local TUNNEL_LIGHTS = { "Ceiling", "Walls", "None" }
local TUNNEL_MATERIALS = {
	"Concrete", "SmoothPlastic", "Plastic", "Brick", "Cobblestone", "Granite", "Slate", "Limestone", "Sandstone", "Basalt",
	"Rock", "Marble", "Pavement", "Metal", "DiamondPlate", "CorrodedMetal",
}
-- the terrain materials a Rock tunnel's faces can be (As Is: left as they are)
local ROCK_MATERIALS = { "Rock", "Basalt", "Slate", "Limestone", "Sandstone", "Ground", "Mud", "Concrete", "Cobblestone", "As Is" }
-- A tunnel's parts by role, each named by its setting (Tunnel Part Names, Tunnels tab: a game's scripts may look for
-- them by name), its name by default: the walls, the roof, the floor beside the road, the tiles on the walls, the
-- portals, raised walkways, railings, pillars (and a middle wall, a gallery's columns), lights and jet fans.
local TUNNEL_ROLES = {
	{ role = "Wall", key = "TunnelWallName", default = "TunnelWall" },
	{ role = "Roof", key = "TunnelRoofName", default = "TunnelRoof" },
	{ role = "Floor", key = "TunnelFloorName", default = "TunnelFloor" },
	{ role = "Tile", key = "TunnelTileName", default = "TunnelTile" },
	{ role = "Portal", key = "TunnelPortalName", default = "TunnelPortal" },
	{ role = "Walkway", key = "TunnelWalkwayName", default = "TunnelWalkway" },
	{ role = "Railing", key = "TunnelRailingName", default = "TunnelRailing" },
	{ role = "Pillar", key = "TunnelPillarName", default = "TunnelPillar" },
	{ role = "Light", key = "TunnelLightName", default = "TunnelLight" },
	{ role = "Fan", key = "TunnelFanName", default = "TunnelFan" },
}

-- (told of the settings of a road put in force to build it, in place of the panel's: what isn't in the place any more of what
-- it was built from has something stand in for it there, see Templates)
local standIns: { (any) -> () } = {}
-- (a store copy: whatever in the settings needs an upload, as a local copy saves them, is off: kinds set to Generated
-- Mesh are Part, and Bike Lanes In Texture, whose symbols need an image made, is off)
local function noUploads(set: any)
	if CLOUD_PLUGIN then
		for _, list in { PIECE_KEYS, OTHER_PIECE_KEYS } do
			for _, k in list do
				if set[k] == "Generated Mesh" then
					set[k] = "Part"
				end
			end
		end
		if set.BankedAs == "Generated Mesh" then
			set.BankedAs = BANKED_AS[1]
		end
		if set.BikeLanesInTexture ~= nil then
			set.BikeLanesInTexture = false
		end
	end
end
local STOP_LINE_MODES = { "All Approaches", "Minor Road", "None" }
local CROSSWALK_MODES = { "Where Sidewalks", "Always", "Never" }
local CROSSWALK_STYLES = { "Zebra", "Lines" }
local CROSSWALK_PATHS = { "Straight Across", "Follow Intersection", "Corner To Corner" }
-- how a zebra crosswalk's stripes lie where it runs at a slant across the road (Follow Intersection): square to it, or
-- along the road's traffic
local STRIPE_DIRECTIONS = { "Square To Crosswalk", "Along Traffic" }
-- the side traffic keeps to: Right (left-hand drive, as in the US) or Left (right-hand drive, as in the UK, Japan or
-- Australia: see Mirror)
local DRIVE_SIDES = { "Right", "Left" }
-- how placed points show: a bar across the road as wide as it (its footprint before it's built), or a sphere
local POINT_MARKERS = { "Road Width", "Sphere" }
local KEPT_POINTS = { "Panel's Settings", "Road's Own Settings" }

local DEFAULTS = {
	Style = "Generated",
	Template = "Two-Lane Road",
	TemplateAxis = "Z",
	Width = 24,
	Thickness = 1,
	HeightOffset = 0.1,
	RoadMaterial = "Asphalt",
	RoadColor = { 55, 55, 60 },
	Smooth = true,
	CurveTolerance = 0.1,
	SlopeTolerance = 0.25,
	SmoothSlopes = true,
	SmoothAngle = 2,
	Closed = false,
	-- banked curves (Road tab, see Banking; not with texture markings or a road mesh): each of the road's curves leans in,
	-- its outside raised, by Bank Angle at most: as much as traffic going round it at Design Speed (studs a second) needs
	-- (Bank By), or every one tighter than Widest Curve Banked (its radius) by all of it; easing in and out over the
	-- Transition Length (0: as long as its raised edge takes to climb gently; one set, half of that at least), level again
	-- where it meets other roads and at its ends. Banked Around: what stays at the height the level road had. Fill Under
	-- Raised Side: a wall from under its raised side down to there
	BankedCurves = false,
	BankBy = "Design Speed",
	BankAngle = 10,
	BankSpeed = 60,
	BankWidest = 1000,
	BankTransition = 0,
	BankPivot = "Inside Edge",
	BankFill = true,
	BankFillMaterial = "Concrete",
	BankFillColor = { 165, 165, 160 },
	-- what's on its banked curves is built from (BANKED_AS): as the rest of the road's pieces are, each kind's own way (see RoadAs), or
	-- all of it one way: a banked curve is mostly wedges, many more parts than a level one
	BankedAs = BANKED_AS[1],
	CornerFill = true,
	MiterLimit = 50,
	RoadShadows = false,
	TwoWay = true,
	-- the side traffic keeps to (see DRIVE_SIDES): on the left, the road is built as the mirror image of the same road
	-- driving on the right, its own left and right settings (sidewalks, barriers, ...) staying where they are
	DriveOn = "Right",
	LanesPerDirection = 1,
	CenterLine = "Dashed",
	CenterColor = { 245, 195, 30 },
	LaneLines = "Dashed",
	EdgeLines = true,
	-- a one-way road's left edge line: in the Center Color (as on a divided road, carrying on a two-way road's center
	-- line where it splits in two) or the Line Color
	OneWayLeftEdge = "Center Color",
	EdgeInset = 1,
	LineWidth = 0.5,
	-- how wide each kind of line is, where that's not the Line Width (0: it is; see Lanes.lineWidth): center lines (a median's and a
	-- turn lane's down the middle too), lane lines (what parts turn, transit and HOV lanes off too), edge lines (ramps' and
	-- roundabouts' too)
	CenterLineWidth = 0,
	LaneLineWidth = 0,
	EdgeLineWidth = 0,
	DashLength = 8,
	GapLength = 12,
	MarkingColor = { 240, 240, 240 },
	MarkingMaterial = "SmoothPlastic",
	MarkingStyle = "Parts",
	MarkingTextureId = "",
	-- marking parts (lines, crosswalks, stop lines, arrows, bike lane paint and symbols, an emergency lane's own surface)
	-- collide (and raycasts hit them): off, they don't, nothing bumping over them
	MarkingsCollide = false,
	RoadMesh = false,
	RoadMeshId = "",
	MarkingMesh = false,
	MarkingMeshId = "",
	MeshAxis = "Z",
	MeshTile = 0,
	MeshCollision = "Box",
	-- what each kind of piece is built from: "Part"; "Union" (Parts, that kind's plain parts merged into unions after
	-- each build, see Materials.unionFilter); "MeshPart" (a plain MeshPart brick, no mesh of its own, in place of each
	-- block part; wedges and cylinders stay parts); or "Generated Mesh" (Parts, that kind's plain parts made into meshes
	-- after each build, uploaded to Roblox and put in as MeshParts: see GeneratedMeshes)
	RoadAs = "Part",
	LinesAs = "Part",
	BarriersAs = "Part",
	SidewalksAs = "Part",
	MedianAs = "Part",
	ShouldersAs = "Part",
	BikeLanesAs = "Part",
	ParkingAs = "Part",
	TransitLanesAs = "Part",
	PlatformAs = "Part",
	StreetAs = "Part",
	-- what a Generated Mesh of pieces that collide (road, sidewalks, barriers, ...) collides with: "Invisible Parts" (its
	-- parts stay underneath, invisible: just as before, exactly) or "Mesh" (the mesh itself, its parts gone: Roblox's
	-- convex pieces only come close)
	GeneratedMeshCollision = "Invisible Parts",
	MedianBarrier = false,
	LeftBarrier = false,
	RightBarrier = false,
	-- the edge barriers' type (Concrete, Guardrail or Custom), and the median barrier's
	BarrierType = "Concrete",
	MedianBarrierType = "Concrete",
	-- where the median barrier stands: "Sides" (one along each side of the median, facing its lanes) or "Center" (one
	-- down its middle; not on an Open median)
	MedianBarrierPosition = "Sides",
	BarrierHeight = 2.8,
	-- a concrete barrier's width and look
	BarrierWidth = 1.5,
	BarrierMaterial = "Concrete",
	BarrierColor = { 190, 190, 185 },
	-- a guardrail: its style (see GUARDRAIL_STYLES), its height (its top rail's top, Guardrail Height up), how deep each
	-- rail is (0: by style, from the Guardrail Height), the look of its rails and of its posts, a post every Post Spacing
	-- studs (0: none), blockouts (spacer blocks between its posts and rails) and its open ends (see GUARDRAIL_ENDS)
	GuardrailStyle = "W-Beam",
	GuardrailHeight = 2.8,
	RailHeight = 0,
	RailMaterial = "Metal",
	RailColor = { 150, 152, 158 },
	PostMaterial = "Metal",
	PostColor = { 150, 152, 158 },
	PostSpacing = 10,
	GuardrailBlockouts = false,
	GuardrailEnds = "None",
	MedianWidth = 6,
	-- a two-way road's median: "None" (just the center line), "Painted" (two lines Median Width apart), "Raised" /
	-- "Grass" (an island between them), "Open" (nothing between them: no road there, terrain shows through), "Turn Lane"
	-- (a two-way left-turn lane); a Median Barrier stands in any but that
	MedianType = "None",
	MedianMaterial = "Concrete",
	MedianColor = { 170, 170, 165 },
	-- (where a raised or grass median's island meets an intersection's crosswalk: stopping before the stop line, or running
	-- on to the crosswalk, its end paved in the sidewalk's look - and with ramps, on across the crosswalk at its height, a
	-- ramp up onto it from each side)
	MedianEnd = "Before Stop Line",
	BarrierFit = "Stretch",
	RampLanes = 1,
	TaperLength = 60,
	RampLaneLength = 80,
	LeftShoulder = false,
	RightShoulder = false,
	ShoulderWidth = 8,
	ShoulderLook = "Same As Road",
	ShoulderMaterial = "Concrete",
	ShoulderColor = { 120, 120, 125 },
	ShoulderTextureId = "",
	ShoulderTileSize = 8,
	-- bike lanes (Bike Lanes tab): each side, Bike Lane Width out of the road's Width between the edge line (the bike
	-- lane's line, in the Line Color, always drawn) and the emergency lane or road edge; painted (a surface of its own in
	-- Bike Lane Material and Color) or plain road; a bike symbol every Bike Symbol Spacing studs; before an intersection
	-- where traffic turns across it, its line dashed for Bike Dash Length studs (beside an added turn lane, the turn lane
	-- outside it instead: a bike pocket, dashed where traffic weaves across); and (Bike Crossings) dashed lines and paint
	-- across the mouths of roads joining it, and (Bike Crossings Through, on by default) across a junction it crosses.
	-- Bike Conflict Paint: where it's dashed so
	-- (and along a ramp's lanes), "Dashed" paint in dashes beside its lines' or "Solid" paint all through, the lines at its
	-- sides dotted. Bike Lane Position: "Next To Traffic"
	-- (beside the edge line) or "Next To Sidewalk" (past an emergency lane on that side, at the road's edge, with a line
	-- of its own between the two). Bike Lanes In Texture: with texture markings, its paint, lines and symbols painted into
	-- the marking texture (the symbols a second one) instead of built from parts. Left / Right Bike Direction: "One-Way"
	-- (with the traffic beside it) or "Two-Way" (Bike Lane Width for both ways: a dashed line in the Center Color down
	-- its middle, its riders keeping to their own half, a symbol and arrow each way). Bike Buffer Width: a painted buffer
	-- this wide (0: none) between it and the traffic (or the emergency lane, Next To Sidewalk), a line each side and
	-- hatched across, with what Bike Buffer Separator puts in it (see BIKE_BUFFER_SEPARATORS) wherever the bike lane is
	-- painted whole (not where traffic crosses it)
	LeftBikeLane = false,
	RightBikeLane = false,
	BikeLaneWidth = 6,
	BikeLanePaint = true,
	BikeLaneMaterial = "SmoothPlastic",
	BikeLaneColor = { 76, 160, 90 },
	BikeSymbols = true,
	BikeSymbolSpacing = 150,
	BikeDashLength = 40,
	BikeCrossings = true,
	BikeCrossingsThrough = true,
	BikeConflictPaint = "Dashed",
	BikeLanePosition = "Next To Traffic",
	BikeLanesInTexture = false,
	LeftBikeDirection = "One-Way",
	RightBikeDirection = "One-Way",
	BikeBufferWidth = 0,
	BikeBufferSeparator = "None",
	-- parking lanes (Parking tab): each side, out of the road's Width between the edge line (always drawn beside one) and
	-- the road edge (or an edge barrier standing in the road; or the bike lane past it, Bike Lane Position Next To
	-- Sidewalk; an emergency lane lies inside it), as deep as its stalls reach across the road (see Lanes.stallLayout):
	-- each Stall Width wide and Stall Length long, laid as Parking Style says (Angled: Parking Angle degrees to the curb,
	-- driven into as Parking Direction says), marked as Parking Markings says in the Parking Line Color, none within
	-- Parking Setback studs of where the lane opens (a crosswalk or stop line, a road's mouth, a ramp); Wheel Stops: a
	-- concrete stop at the head of each angled or perpendicular stall; its surface plain road (Parking Look Same As Road)
	-- or its own (Custom), in Parking Material and Color
	LeftParking = false,
	RightParking = false,
	ParkingStyle = "Parallel",
	ParkingAngle = 45,
	ParkingDirection = "Front-In",
	StallWidth = 9,
	StallLength = 20,
	ParkingMarkings = "Lines",
	ParkingLineColor = { 240, 240, 240 },
	ParkingSetback = 20,
	WheelStops = false,
	ParkingLook = "Same As Road",
	ParkingMaterial = "Brick",
	ParkingColor = { 150, 100, 85 },
	-- transit (bus) lanes (Transit / HOV tab): one lane of each way you pick reserved (Transit Position: Curbside, the one
	-- by the curb; Center, the one by the road's middle), painted in Transit Material and Color (Transit Paint), its words
	-- (Transit Text, Line Color) about every Transit Text Spacing studs, its line to the lane beside it drawn as Transit Line
	-- says (see TRANSIT_LINES), dashed for Transit Dash Length studs before each intersection by the curb (traffic turning
	-- crosses it there, its paint stopping), with what Transit Separator stands along that line
	LeftTransitLane = false,
	RightTransitLane = false,
	TransitPosition = "Curbside",
	TransitLine = "Wide Solid",
	TransitDashLength = 40,
	TransitSeparator = "None",
	TransitPaint = true,
	TransitMaterial = "SmoothPlastic",
	TransitColor = { 170, 45, 40 },
	TransitText = "BUS ONLY",
	TransitTextSpacing = 200,
	-- HOV lanes (carpool lanes): one lane of each way you pick (HOV Position: Inside, by the road's middle; Outside, by the
	-- curb; a lane a transit lane takes stays its), set off as HOV Separation says (see HOV_SEPARATIONS: a buffer HOV
	-- Buffer Width wide), a diamond (HOV Symbols) and its words (HOV Text) about every HOV Symbol Spacing studs, painted in
	-- HOV Material and Color if HOV Paint is on
	LeftHOVLane = false,
	RightHOVLane = false,
	HOVPosition = "Inside",
	HOVSeparation = "Double Solid",
	HOVBufferWidth = 2,
	HOVSymbols = true,
	HOVText = "None",
	HOVSymbolSpacing = 150,
	HOVPaint = false,
	HOVMaterial = "SmoothPlastic",
	HOVColor = { 60, 95, 170 },
	PointMarker = "Road Width",
	-- on those bars, an arrow in the middle of every lane, the way its traffic goes (see LaneArrows): the built-in image, or one of your
	-- own (Arrow Texture: its ID, "" for none), pointing up
	PointArrows = false,
	ArrowTexture = "",
	-- every road built keeps its points as numbered parts (see SavedPoints), and a road's folder of them selected, Build
	-- Road From Selection rebuilds that road through them, with the settings Kept Points Use says; off, points are only kept
	-- with Save Road Points, and any selected points build a new road
	KeepRoadPoints = false,
	KeptPointsUse = "Panel's Settings",
	-- (a built road's: which models of yours it's built from, see OWN_KEYS; the panel's always "", whichever is in use)
	OwnRoadMesh = "",
	OwnLineMesh = "",
	OwnTemplate = "",
	OwnBarrier = "",
	OwnBridge = "",
	OwnTunnel = "",
	-- a Model Template road's plain parts of one look merged into a few unions after it's built (see Materials.unionModel;
	-- a Generated road's go by what each kind of piece is set to, see RoadAs: every kind Union merges them all)
	TemplateUnionParts = false,
	Simplify = false,
	SimplifyAngle = 12,
	LeftSidewalk = false,
	RightSidewalk = false,
	SidewalkWidth = 6,
	CurbHeight = 0.5,
	SidewalkMaterial = "Pavement",
	SidewalkColor = { 190, 190, 185 },
	CurbWidth = 0,
	CurbMaterial = "Concrete",
	CurbColor = { 160, 160, 155 },
	-- sidewalks' look: Basic (a plain slab and curb) or Detailed: the curb's top edge on the road side rounded (Curb
	-- Rounding studs), grooves (joints) across the slab every Joints Every studs along each straight run, and a ramp down
	-- to the road at each end of a crosswalk (or in the middle of an intersection corner's curb return no crosswalk
	-- reaches: Corner Ramps; and up onto a slip lane's raised island where crosswalks meet it), flared either side, with a
	-- tactile warning pad on it
	-- (Tactile Paving: Textured, one bumpy-looking plate, or Domes, rows of raised bumps on one; None)
	SidewalkStyle = "Basic",
	CurbRounding = 0.25,
	SidewalkJoints = 6,
	CornerRamps = true,
	TactilePaving = "Textured",
	TactileColor = { 245, 200, 30 },
	-- driveway entrances (Sidewalks tab, see DRIVEWAY, Driveways): what the next one placed is like: its sides' slopes Driveway
	-- Sides studs long each (an Open one's rounded curbs that round), a Ramp's top Driveway Depth studs in from the road (0: at
	-- the sidewalk's back), its edge by the road Driveway Lip studs over it, carried on Driveway Length studs past the sidewalk
	DrivewayStyle = "Ramp",
	DrivewaySides = 3,
	DrivewayDepth = 3,
	DrivewayLip = 0.1,
	DrivewayLength = 0,
	DrivewayLook = "Same As Sidewalk",
	DrivewayMaterial = "Concrete",
	DrivewayColor = { 175, 172, 165 },
	DrivewayEdgeLine = "Keep",
	-- what's placed along a road (Street Features tab, see STREET, Street): what the next speed bump placed is like: Bump Height over
	-- the road, Bump Length along it (all of it), a Speed Table's or a cushion's flat top Bump Top long, cushions Bump Cushion wide,
	-- Bump Gap clear of the curbs, and (Keep Clear Of) not into a road's bike, transit, HOV, emergency or parking lanes, each as set;
	-- one every Bump Spacing studs with Place Along Selected Roads
	BumpStyle = "Speed Hump",
	BumpHeight = 0.4,
	BumpLength = 12,
	BumpTop = 0,
	BumpCushion = 6,
	BumpGap = 1,
	BumpAcross = "Whole Road",
	BumpSkipBike = false,
	BumpSkipTransit = false,
	BumpSkipHOV = false,
	BumpSkipShoulder = false,
	BumpSkipParking = false,
	BumpMarks = "Arrows",
	BumpMarkColor = { 240, 240, 240 },
	BumpLook = "Same As Road",
	BumpMaterial = "Asphalt",
	BumpColor = { 70, 70, 74 },
	BumpSpacing = 120,
	-- (the next crosswalk placed along a road: raised, its top Midblock Height over the road (0: level with the sidewalk) between ramps
	-- Midblock Ramp long, or on the road itself; Midblock Width across, along the road, striped as set; what traffic has before it)
	MidblockRaised = true,
	MidblockHeight = 0,
	MidblockRamp = 5,
	MidblockWidth = 8,
	MidblockStyle = "Zebra",
	MidblockStripe = 2,
	MidblockGap = 2,
	MidblockMarkColor = { 240, 240, 240 },
	MidblockLines = "None",
	MidblockArrows = true,
	MidblockTactile = false,
	MidblockLook = "Same As Road",
	MidblockMaterial = "Brick",
	MidblockColor = { 150, 96, 80 },
	-- (manhole covers and storm drains: one every so many studs all along a road, where that's turned on, and what any is like)
	Manholes = false,
	ManholeSpacing = 120,
	ManholePlace = "Alternate Lanes",
	ManholeShape = "Round",
	ManholeSize = 3,
	ManholeMaterial = "DiamondPlate",
	ManholeColor = { 92, 92, 95 },
	StormDrains = false,
	DrainSpacing = 80,
	DrainSides = "Both Sides",
	DrainStyle = "Grate",
	DrainLength = 4,
	DrainWidth = 1.6,
	DrainMaterial = "Metal",
	DrainColor = { 92, 94, 98 },
	-- (the next cul-de-sac: its edge Radius out from the road's end (0: half the road's width and 20 more), its curb turning in to it
	-- Corner round; an Island in the middle where that's on, its own Radius, Height, Curb round its top and look)
	CulDeSacRadius = 0,
	CulDeSacCorner = 20,
	CulDeSacIsland = false,
	CulDeSacIslandRadius = 12,
	CulDeSacIslandHeight = 0.6,
	CulDeSacIslandCurb = 1,
	CulDeSacIslandMaterial = "Grass",
	CulDeSacIslandColor = { 85, 115, 55 },
	-- (street furniture: the piece placed next, its middle Gap out from the curb; a row of them along a road one every Spacing studs, on the sides
	-- set; how a street lamp and a tree are, and what color the metal of lamps, benches, trash cans and bollards has; none along any road by itself)
	FurniturePiece = "Street Lamp",
	FurnitureSides = "Both Sides",
	FurnitureSpacing = 80,
	FurnitureGap = 2.5,
	LampStyle = "Curved Arm",
	LampHeight = 24,
	LampLight = false,
	TreeShape = "Mixed",
	TreeHeight = 22,
	FurnitureColor = { 62, 66, 70 },
	StreetLampModel = "",
	StreetTreeModel = "",
	StreetBenchModel = "",
	TrashCanModel = "",
	FireHydrantModel = "",
	BollardModel = "",
	Platform = false,
	PlatformDepth = 2,
	PlatformOverhang = 0,
	PlatformMaterial = "Concrete",
	PlatformColor = { 150, 150, 145 },
	AutoIntersections = true,
	JoinDistance = 4,
	StopLines = "All Approaches",
	StopLineWidth = 1.5,
	StopLineGap = 2,
	Crosswalks = "Where Sidewalks",
	CrosswalkStyle = "Zebra",
	-- (Straight Across: a road's crosswalks and stop lines square across it; Follow Intersection: those where it meets a
	-- road along that road's edge, slanting and curving with it (round a roundabout's ring, its yield line too), as that
	-- road's bike lane runs where it's carried across the mouth, and those it lays across itself beside a side road along
	-- that road's edge; Corner To Corner: as those, but at the intersection itself, from corner to corner, in line with
	-- the sidewalks along the road crossing it, each corner's own ramp serving them. Roads meeting with different ones:
	-- their intersection the most elaborate of theirs, see BuildJoined's junctionPath)
	CrosswalkPath = "Straight Across",
	-- (a zebra crosswalk's stripes where it lies at a slant across the road, following the intersection: Square To
	-- Crosswalk, each from its one side to the other; Along Traffic, each along the road it crosses)
	StripeDirection = "Square To Crosswalk",
	-- (crosswalks across an intersection where roads join this one on both sides, from each corner to the opposite one,
	-- as well as its others)
	DiagonalCrosswalks = false,
	CrosswalkWidth = 8,
	-- (Raised Crosswalks: a road's crosswalks at intersections flat on top at the sidewalk's height, between ramps Raised Ramp long
	-- (see Street); not those landing on a slip lane's island)
	RaisedCrosswalks = false,
	RaisedRamp = 4,
	RaisedLook = "Same As Road",
	RaisedMaterial = "Brick",
	RaisedColor = { 150, 96, 80 },
	StripeWidth = 2,
	StripeGap = 2,
	CornerRadius = 8,
	CornerSegments = 3,
	LevelBends = true,
	MergeTaper = 6,
	-- (the panel's turn-lane fields, applied to one approach at a time: see the Intersections section)
	TurnLeft = 0,
	TurnRight = 0,
	TurnArrows = false,
	TurnLength = 60,
	TurnStyle = "Existing Lanes",
	-- (and the approach's bike lane design there: "Conventional", "Separated" (a separator between it and the lanes),
	-- "Pocket" (between the lanes going on and a right turn lane), "Mixing Zone" (into a right turn lane shared with
	-- bikes) or "Protected Corner" (separated, with a corner island at each corner); and a slip lane: a channelized right
	-- turn round an island at its corner, its curb return TurnSlipRadius studs in radius (0: automatic, twice the Corner
	-- Radius and at least 4.5 lanes wide; larger makes the island bigger; either grown as the island needs round a
	-- corner wider than a right angle and to reach the side road's crosswalk))
	TurnBikeDesign = "Conventional",
	TurnSlip = false,
	-- (and No Turn On Red: AI cars never turn there at a red light, whatever Turn On Red says: see DriverSignals)
	TurnNoRed = false,
	TurnSlipRadius = 0,
	-- the separator of a Separated or Protected Corner bike lane, and a slip lane's island: "Raised Curb" or painted
	BikeSeparator = "Raised Curb",
	SlipIsland = "Raised Curb",
	-- dashed lines guiding traffic from turn lanes through an intersection (Intersections tab): "None", "Turns" (from the
	-- lines between turn lanes and beside them, into the lanes they turn into) or "Turns And Straight" (and the lines
	-- between lanes going straight on, carried across)
	GuideLines = "None",
	-- roundabouts (Build: Roundabout, see Ring): the ring's outer edge this far from its center (0: its ring's width and 32
	-- more; made bigger where the roads meeting it need room, see Ring.fit), Ring Width wide (0: each lane as wide as the
	-- road's, and 6) with
	-- Ring Lanes, Ring Sides pieces round (0: as many as keep it round); its island Raised (a curb round its top in Island
	-- Material, Island Height over the road) or Flat (none: the road all across), an apron (a ring Apron Width wide, a
	-- little raised) round it; where roads come in, a yield line at the ring (Dashed, Shark Teeth or None), the
	-- crosswalk Crosswalk Setback back from it, and (Entry Arrows) an arrow in each lane coming in: Entry Arrow Style
	-- "Right Turn" (turning onto the ring), "Lane Use" (each lane's ways on round it: every exit it can take, where a road
	-- leads off - the right-most lanes, joining the outer ring lane, every one; each lane further left from the second
	-- exit round on) or "Fish-Hook" (the same, a left turn's arrow hooking round the
	-- island), Entry Arrow Dot: a dot standing for the island beside every arrow's left turn round it, in whichever lane
	-- (Lane Use, Fish-Hook)
	RoundaboutRadius = 0,
	RingWidth = 0,
	RingLanes = 1,
	RingSides = 0,
	IslandStyle = "Raised",
	IslandHeight = 0.6,
	IslandCurbWidth = 1,
	IslandMaterial = "Grass",
	IslandColor = { 85, 115, 55 },
	ApronWidth = 0,
	ApronMaterial = "Cobblestone",
	ApronColor = { 165, 155, 140 },
	YieldLines = "Dashed",
	CrosswalkSetback = 20,
	EntryArrows = false,
	EntryArrowStyle = "Right Turn",
	EntryArrowDot = false,
	-- bridges (Bridges tab, see Bridges): a bridge of Bridge Type under (and over) the road: all along a road built as
	-- one (Build: Bridge, which sets Bridge Whole; never on the panel), and with Auto Bridges wherever its bottom runs
	-- Bridge Clearance or more over the ground (or a road) below. Nothing of it over the road comes lower than Overhead
	-- Clearance (Clearance Over Road) over it: a through truss's or arch's bracing, a tower's beams, stays; nor over a
	-- sidewalk lower than 8 studs (or that clearance, where less). Deck Style: what carries the deck (girders Deck Depth
	-- deep under the road and its platform, a box girder or I-beams hanging from a slab all across it where the road has
	-- no platform); piers every Pier Spacing (Pier Style, Pier Width), down to the ground; a
	-- truss beside the deck (Through, braced over it where tall enough; Pony; or under it: Deck) in a Truss Pattern,
	-- Truss Height tall in panels Panel Length long, of members Member Width thick; a cantilever's truss Cantilever Height
	-- tall over its main piers, Truss Height at its ends and middle; an arch (Arch Style) Arch Rise high (0: by its span)
	-- of ribs Arch Thickness thick; Main Span: how much of the bridge lies between its towers (or main piers, or under its
	-- arch), in percent; towers (or pylons) Tower Height over the road, legs Tower Width thick (a cable-stayed bridge's
	-- Pylon Style, Pylon Count: 1 to 8); a suspension bridge's towers (Tower Style), two of them or one (Suspension Layout:
	-- Single Tower, self-anchored), its main cables dipping to Shortest Suspension Line over the deck, its lines (hangers,
	-- an arch's too) Hanger Spacing apart, upright or inclined (Hanger Style); a cable-stayed bridge's stays (Stay
	-- Arrangement) Stay Spacing apart along the deck; cables Cable Thickness thick, lines and hangers Hanger Thickness, built
	-- as ropes or parts (Cables As); and how each part looks (the deck's girders, the piers and abutments, towers, steel,
	-- cables)
	BridgeType = "Beam",
	AutoBridges = false,
	BridgeWhole = false,
	BridgeClearance = 8,
	OverheadClearance = 17,
	DeckStyle = "Box Girder",
	DeckDepth = 3,
	PierStyle = "Hammerhead",
	PierSpacing = 80,
	PierWidth = 4,
	TrussPosition = "Through",
	TrussPattern = "Warren",
	TrussHeight = 20,
	TrussPanel = 12,
	MemberWidth = 1,
	CantileverHeight = 40,
	ArchStyle = "Through",
	ArchRise = 0,
	ArchWidth = 2.5,
	MainSpan = 60,
	TowerHeight = 60,
	TowerWidth = 4,
	PylonStyle = "H-Frame",
	PylonCount = 2,
	TowerStyle = "Portal",
	SuspensionLayout = "Two Towers",
	HangerStyle = "Vertical",
	SuspensionLine = 3,
	HangerSpacing = 10,
	StayArrangement = "Semi-Fan",
	StaySpacing = 12,
	CableThickness = 1.2,
	HangerThickness = 0.3,
	CablesAs = "Rope Constraints",
	BridgeDeckMaterial = "Concrete",
	BridgeDeckColor = { 165, 165, 160 },
	PierMaterial = "Concrete",
	PierColor = { 175, 175, 170 },
	TowerMaterial = "Concrete",
	TowerColor = { 185, 185, 180 },
	SteelMaterial = "Metal",
	SteelColor = { 95, 105, 115 },
	CableMaterial = "Metal",
	CableColor = { 215, 215, 220 },
	BridgesAs = "Part",
	-- tunnels (Tunnels tab, see Tunnels): a tunnel of Tunnel Type round the road: all along a road built as one (Build:
	-- Tunnel, which sets Tunnel Whole; never on the panel), and with Auto Tunnels wherever something lies over the road
	-- (Detect: the terrain, parts, or both) at least Min Cover deep over the tunnel's roof, for Min Tunnel Length or more;
	-- where something stands only in the way (the cut into a hillside before a portal) it's cleared, with no tunnel.
	-- Clear Terrain carves the terrain out of a tunnel (and its cuts); Parts In The Way: Cut Out (the tunnel's shape cut
	-- out of them with solid modeling), Keep or Remove. Inside, Tunnel Clearance over the lanes (8 over walkways) is kept
	-- clear; the walls stand Wall Gap past what's beside the road (on a low kerb); the lining is Lining Thickness thick;
	-- an arch rises Arch Rise over its walls (0: a half circle). Walkways: the road's own sidewalks run through, Raised
	-- Walkways of the tunnel's own (Walkway Sides, Width, Height; Railings Railing Height tall) take their place, or None;
	-- Middle Support (Pillars every Pillar Spacing, Pillar Width wide, or a Wall) down the middle; a gallery's columns
	-- every Column Spacing along its open side (Gallery Open Side); Portal Style at each end (Hood and Bevelled run Portal
	-- Length out of the hill); lights (Ceiling or Walls, every Light Spacing; with Light Objects real SurfaceLights of
	-- Light Brightness and Range, in Light Color); Jet Fans every Fan Spacing; Wall Tiles up to Tile Height; a Rock
	-- tunnel's faces in Rock Material; and how each part looks and is named (see Config.TUNNEL_ROLES)
	TunnelType = "Arch",
	AutoTunnels = false,
	TunnelWhole = false,
	TunnelDetect = "Terrain And Parts",
	TunnelMinCover = 4,
	TunnelMinLength = 24,
	ClearTerrain = true,
	TunnelParts = "Cut Out",
	TunnelClearance = 17,
	TunnelWallGap = 1,
	LiningThickness = 2,
	TunnelArchRise = 0,
	TunnelWalkways = "Road's Sidewalks",
	WalkwaySides = "Both",
	WalkwayWidth = 3,
	WalkwayHeight = 1.5,
	WalkwayRailings = true,
	RailingHeight = 3.5,
	MiddleSupport = "None",
	PillarSpacing = 16,
	PillarWidth = 2,
	GalleryOpenSide = "Auto",
	ColumnSpacing = 12,
	PortalStyle = "Headwall",
	PortalLength = 8,
	TunnelLights = "Ceiling",
	LightSpacing = 16,
	LightObjects = false,
	LightBrightness = 2,
	LightRange = 24,
	LightColor = { 255, 236, 200 },
	JetFans = false,
	FanSpacing = 100,
	WallTiles = true,
	TileHeight = 8,
	TunnelRockMaterial = "Rock",
	TunnelLiningMaterial = "Concrete",
	TunnelLiningColor = { 165, 165, 160 },
	TunnelTileMaterial = "SmoothPlastic",
	TunnelTileColor = { 228, 224, 212 },
	PortalMaterial = "Concrete",
	PortalColor = { 180, 178, 172 },
	WalkwayMaterial = "Concrete",
	WalkwayColor = { 195, 195, 190 },
	RailingMaterial = "Metal",
	RailingColor = { 125, 130, 135 },
	TunnelPillarMaterial = "Concrete",
	TunnelPillarColor = { 175, 175, 170 },
	FixtureMaterial = "Metal",
	FixtureColor = { 140, 145, 150 },
	TunnelWallName = "TunnelWall",
	TunnelRoofName = "TunnelRoof",
	TunnelFloorName = "TunnelFloor",
	TunnelTileName = "TunnelTile",
	TunnelPortalName = "TunnelPortal",
	TunnelWalkwayName = "TunnelWalkway",
	TunnelRailingName = "TunnelRailing",
	TunnelPillarName = "TunnelPillar",
	TunnelLightName = "TunnelLight",
	TunnelFanName = "TunnelFan",
	TunnelsAs = "Part",
	-- the ground under and beside a road or a track (Terrain tab, see GROUND, Ground): left as it is; or no higher than its underside (and no
	-- blades), and with Fit It To The Road up to it too. What lies there, Ground Depth deep: under it and in a strip Ground Beside wide along it
	-- (or that in another material); from there on slopes, Ground Slope studs out for each one up or down. Where the ground is further off than
	-- Ground Most it's left; Ground Water: water is, or a road through it is built up from the bottom. Ground Keep: the ground as it was is kept in
	-- the place, for when the road goes, or is built again elsewhere
	GroundMode = "Leave It",
	GroundUnder = "As It Is But No Blades",
	GroundBeside = 6,
	GroundStrip = "Same As Under It",
	GroundDepth = 4,
	GroundSlope = 2,
	GroundSlopeAs = "As The Ground There",
	GroundMost = 30,
	GroundWater = "Leave It",
	GroundKeep = true,
	-- (laying points on the ground, see GroundLine: no steeper than that, in percent, and how closely they follow it)
	LineSteepest = 8,
	LineSmooth = "Evenly",
	-- railway tracks (Build: Railway; Rails tab, see Rails): Tracks of them side by side, Track Spacing apart (middle to
	-- middle), the rails of each Gauge apart (inside to inside), on a Track Bed (see RAIL.BEDS) Bed Depth deep, its level top
	-- Bed Shoulder wider each side than the sleepers. Rails Rail Height by Rail Width; sleepers every Sleeper Spacing,
	-- Sleeper Length by Sleeper Width. Banked Track: its curves lean in as a banked road's do (see Banking), up to Max Track
	-- Bank. Kept with a track, never with a road (see TRACK_KEYS)
	TrackCount = 1,
	TrackSpacing = 14,
	TrackGauge = 5,
	TrackBed = "Ballast",
	TrackBedDepth = 1,
	TrackBedShoulder = 2,
	TrackBedMaterial = "Pebble",
	TrackBedColor = { 118, 112, 105 },
	TrackRailShape = "I-Shaped",
	TrackRailHeight = 0.7,
	TrackRailWidth = 0.35,
	TrackRailMaterial = "Metal",
	TrackRailColor = { 128, 120, 113 },
	TrackSleeperSpacing = 3,
	TrackSleeperLength = 8.5,
	TrackSleeperWidth = 1,
	TrackSleeperMaterial = "Wood",
	TrackSleeperColor = { 90, 70, 54 },
	TrackBanked = false,
	TrackBankAngle = 6,
	TrackBankSpeed = 60,
	-- (on a railway bridge: a walkway and railing outside each kerb; its bridges and tunnels are otherwise as the Bridges
	-- and Tunnels tabs have them, see RailWorks)
	TrackDeckWalks = false,
	-- (a track starting or ending on another's side: it branches off it by a switch, its blades set for one way or the
	-- other, with a motor or a lever by it: see Switches)
	TrackSwitches = true,
	TrackSwitchSet = "Straight On",
	TrackSwitchGear = "None",
	-- (models of your own for each piece: see RAIL.MODELS)
	TrackModel = "",
	SwitchGearModel = "",
	TracksAs = "Part",
	-- (and what stands beside them: masts, poles and wires, signals, buffer stops, switch gear)
	TracksideAs = "Part",
	-- what stands beside a track, each off until asked for (Wires / Signals tab, see Trackside). Overhead wires: a contact
	-- wire Wire Height over its rails, held by masts Mast Spacing apart (closer round curves), with a messenger wire and
	-- droppers over it (Catenary). Signals, every Signal Spacing, their heads Signal Height over the rails; Working Signals: a
	-- script that sets them by where trains (anything tagged Signal Train Tag) are. Buffer stops at its open ends. Kept
	-- with the track
	OverheadWires = false,
	WireMasts = "Side",
	WireMastStyle = "H-Beam",
	WireHeight = 18,
	WireSpacing = 60,
	WireCatenary = true,
	WiresAs = "Rope Constraints",
	WireMastMaterial = "Metal",
	WireMastColor = { 138, 142, 145 },
	WireColor = { 45, 45, 47 },
	RailSignals = false,
	SignalStyle = "United States",
	SignalSide = "Automatic",
	SignalWays = "Both Ways",
	SignalSpacing = 400,
	SignalHeight = 13,
	SignalAspect = "Green",
	SignalWorking = false,
	SignalTrainTag = "Train",
	BufferStops = "None",
	BufferEnds = "Both Ends",
	WireMastModel = "",
	SignalModel = "",
	BufferStopModel = "",
	-- tram lines along streets (Build: Tram Line; Trams tab, see Trams): two tracks, one each way, or one, in the lanes
	-- nearest the middle or the curbs, or down the middle; rails Tram Gauge apart, flush in the road; turning from one street
	-- into the next round a curve Turn Radius wide, or as wide as stays on the pavement; a strip of paving of their own
	-- (Track Paving); wires (Tram Wires) Tram Wire Height over the road. Kept with the line
	TramTracks = "Two Tracks",
	TramPosition = "Inner Lanes",
	TramGauge = 5,
	TramRailWidth = 0.3,
	TramTurnRadius = 40,
	TramRailMaterial = "Metal",
	TramRailColor = { 150, 146, 140 },
	TramPaving = "None",
	TramPavingMaterial = "Concrete",
	TramPavingColor = { 146, 144, 138 },
	TramWires = "None",
	TramWireHeight = 18,
	TramPoleSpacing = 70,
	TramPoleStyle = "Round Pole",
	TramPoleMaterial = "Metal",
	TramPoleColor = { 66, 74, 70 },
	TramPoleModel = "",
	-- stops, each placed by a click (Build: Station, Tram Stop, Bus Stop; Stations / Stops tab, see Stops) and kept a record
	-- of its own with these. A station: platforms Platform Length by Platform Width beside its track (or between two), their
	-- floor Platform Height over the rails, on walls down to the ground or on columns; ramps or stairs at their ends;
	-- shelters or a canopy, benches, lamps, name boards and railings. A tram stop: a low platform for each direction. A bus
	-- stop: on the sidewalk, or a pad where there's none. The last ones: how all their furniture looks
	StationSides = "Both Sides",
	StationName = "Station",
	StationLength = 120,
	StationWidth = 14,
	StationHeight = 3.5,
	StationEnds = "Ramps",
	StationEdge = "Yellow Line",
	StationRailing = true,
	StationRoof = "Shelters",
	StationShelters = 2,
	StationBenches = true,
	StationLights = true,
	StationSigns = true,
	TramStopSides = "Both Directions",
	TramStopName = "Tram Stop",
	TramStopLength = 60,
	TramStopWidth = 8,
	TramStopHeight = 1,
	TramStopEdge = "Tactile Paving",
	TramStopShelter = true,
	TramStopBench = true,
	TramStopRailing = true,
	BusStopName = "Bus Stop",
	BusStopLength = 40,
	BusStopShelter = true,
	BusStopBench = true,
	BusStopMarking = "None",
	StopSign = "Flag",
	StopSignColor = { 24, 92, 170 },
	StopShelterStyle = "Glass",
	StopShelterLength = 14,
	StopFrameColor = { 62, 66, 70 },
	StopRoofColor = { 84, 92, 98 },
	StopWallColor = { 170, 196, 205 },
	StopFloorMaterial = "Concrete",
	StopFloorColor = { 172, 170, 164 },
	StationModel = "",
	TramStopModel = "",
	BusStopModel = "",
	StopPlatformModel = "",
	StationRoofModel = "",
	StationBuildingModel = "",
	StationBuildingSide = "Right Side",
	StopShelterModel = "",
	StopBenchModel = "",
	StopLightModel = "",
	StopSignModel = "",
	StopsAs = "Part",
	StopBoardModel = "",
	-- level crossings (Level Crossings tab, see Crossings): on, a track crossing a Generated road on its level makes one: the
	-- road eases up (or down) to the rails over Approach Length (0: as gently as a car needs) and is paved round them in
	-- Crossing Surface. Everything else there is only where asked for: signs, flashing lights, gates (Half Gates or Full
	-- Gates, standing Raised or Lowered), all in Crossing Style; stop lines, markings on the way up to it, a yellow box to
	-- keep clear, tactile paving on the sidewalks; and Working Lights And Gates: a script that lowers and lights them as a
	-- train (anything tagged Train Tag) comes within Warning Distance, with a bell (a sound's ID). Kept with the track
	LevelCrossings = true,
	CrossingSurface = "Concrete Panels",
	CrossingMaterial = "Concrete",
	CrossingColor = { 150, 148, 142 },
	CrossingApproach = 0,
	CrossingStyle = "United States",
	CrossingSigns = false,
	CrossingLights = false,
	CrossingGates = false,
	CrossingGateType = "Half Gates",
	CrossingGatePose = "Raised",
	CrossingStopLines = false,
	CrossingMarkings = false,
	CrossingBox = false,
	CrossingTactile = false,
	CrossingWorking = false,
	CrossingTrainTag = "Train",
	CrossingWarning = 300,
	CrossingBellId = "",
	CrossingSignModel = "",
	CrossingGateModel = "",
	CrossingAheadModel = "",
	-- (what stands there: signs, lights, gates; its paving goes with the track, its sidewalks and markings with the road)
	CrossingsAs = "Part",
	-- traffic (AI Traffic tab, see TRAFFIC). Nodes along every lane of the roads built (see Traffic): Parts or Attachments, Node Spacing
	-- apart on a straight, Node Size big, Height Over Road up, shown or not, in their color, an arrow on each (in the image placed points'
	-- have too: ArrowTexture); the speed limit they carry; whether bus and HOV lanes have them; and made again as roads are built
	TrafficNodesAs = "Parts",
	TrafficSpacing = 25,
	TrafficNodeSize = 1.5,
	TrafficNodeHeight = 0.5,
	TrafficShow = true,
	TrafficColor = { 60, 170, 255 },
	TrafficArrows = true,
	TrafficSpeed = 50,
	TrafficBusLanes = true,
	TrafficHOVLanes = true,
	TrafficFollow = true,
	-- (what they and their folders are called, a number at the end or where {n} is; a first, last, stop or turn node "": as Node Name; and
	-- how each says which may come next, by what name)
	TrafficFolderName = "TrafficNodes",
	TrafficRoadName = "Road",
	TrafficLaneName = "Lane",
	TrafficJunctionName = "Intersection",
	TrafficTurnName = "Turn",
	TrafficNodeName = "Node",
	TrafficStartName = "",
	TrafficEndName = "",
	TrafficStopName = "",
	TrafficTurnNodeName = "",
	TrafficLinks = "Object Values",
	TrafficLinkName = "Next",
	-- (what the selected roads are given of their own; "" and 0: nothing)
	TrafficOwnName = "",
	TrafficOwnSpeed = 0,
	-- (the script that drives cars along the nodes, see TrafficScript, and the folder of the models it takes them from, see TrafficCars)
	TrafficCars = 25,
	TrafficCarSpeed = 100,
	TrafficGap = 8,
	TrafficStopForPlayers = true,
	TrafficStopForVehicles = true,
	TrafficCarsMove = "Physics",
	TrafficCarsFolder = "TrafficCars",
	TrafficScriptName = "TrafficDriver",
	-- (how those cars drive, AI Cars tab: where they come in, within Near studs of players if that's where; lane changes, turning at a red light,
	-- making way for sirens, their lamps, honking (with a sound of that id), standing after a crash; and people walking: how many, how fast,
	-- from which folder)
	TrafficComeIn = "At Road Ends",
	TrafficNear = 500,
	TrafficLaneChanges = "Never",
	TrafficTurnOnRed = false,
	TrafficSirens = true,
	TrafficSignals = false,
	TrafficHeadlights = "Off",
	TrafficHonking = false,
	TrafficHorn = "",
	TrafficCrashes = false,
	TrafficPeople = 0,
	TrafficPeopleSpeed = 8,
	TrafficPeopleFolder = "TrafficPeople",
	-- (emergency vehicles, AI Cars tab: when AI ones are called somewhere; their siren's sound (an id of one's own), how loud it is in percent, how their lights
	-- flash, and whether their headlights do; whether those who make way turn their flashers on; whether players' sirens and light bars are found by
	-- themselves, and what lights without a siren mean; and how often the selected car models are called, in percent of the others)
	TrafficCalls = "Never",
	TrafficSirenSound = "None",
	TrafficSirenId = "",
	TrafficSirenVolume = 50,
	TrafficSirenLights = "Taking Turns",
	TrafficSirenHeads = false,
	TrafficFlashers = false,
	TrafficFindSirens = true,
	TrafficLightsOnly = "Slow Down And Pass Wide",
	CarCalls = 100,
	-- (what the selected roads are given: how much traffic, in percent, and whose; what the selected car models are: how common and how fast in
	-- percent; what selected models stand for as signs; and a route: its name, how many vehicles, of which model ("": any bus), how long they stand)
	TrafficBusy = 100,
	TrafficAllow = "Everyone",
	CarKind = "Car",
	CarShare = 100,
	CarSpeed = 100,
	CarStyle = "Normal",
	CarSiren = false,
	OwnSignKind = "Stop Sign",
	OwnSignSpeed = 30,
	RouteName = "",
	RouteVehicles = 1,
	RouteModel = "",
	RouteDwell = 8,
	-- AI trains and trams (AI Trains tab, see TRAINS, TrainScript): nothing of them is in a place until Run Trains is pressed. Where they run, which
	-- train and which tram; how many at once (0: one for every line), how many cars each (0: as fit the platforms), how fast at the most (studs a
	-- second); whether they stop at stations, for how many seconds, with their doors open; what one with its front at one end only does at the end of its
	-- line; whether players can ride, whether they stop for what's on
	-- the track, what becomes of a player one hits; their lights, horn and sounds (ids; "": silent); how their cars are moved; what it's all called
	TrainRun = "Whole Network",
	TrainModel = "Commuter Train",
	TramModel = "Tram",
	TrainCount = 0,
	TrainCars = 0,
	TrainSpeed = 70,
	TramSpeed = 40,
	TrainStops = true,
	TrainDwell = 12,
	TrainDoors = true,
	TrainEnd = "Turn Round",
	TrainRide = true,
	TrainStopFor = true,
	TrainHits = "Pushed Aside",
	TrainLights = "Always",
	TrainHorn = "At Crossings",
	TrainHornId = "",
	TrainSoundId = "",
	TrainDoorId = "",
	TrainMove = "Physics",
	TrainsFolder = "AITrains",
	TrainModelsFolder = "TrainModels",
	TrainScriptName = "TrainDriver",
	-- (a line one makes by clicking its stops: its name ("": Line 1, ...), how many trains, which ("": the tab's), how many cars, how fast, how long
	-- they stand; 0: as the tab has it)
	TrainLineName = "",
	TrainLineTrains = 1,
	TrainLineModel = "",
	TrainLineCars = 0,
	TrainLineSpeed = 0,
	TrainLineDwell = 0,
	-- traffic lights (Traffic Lights tab, see LIGHTS): what they hang from, how many, how high (the lowest of a light over the road, studs),
	-- what each has (backplates, visors over its lamps, another light on the pole, others on the near side), their poles' and housings' look;
	-- signs with the roads' names and a control box where asked for
	LightsModels = "SR Studios",
	LightsOn = "Mast Arms",
	LightsHeads = "Vertical",
	LightsEach = "Every Lane",
	LightsHeight = 17,
	LightsBackplates = true,
	LightsVisors = true,
	LightsPoleLight = false,
	LightsNearSide = false,
	-- (those on the far side of the intersection; without them there are only those where cars stop)
	LightsFar = true,
	LightsPoleMaterial = "Metal",
	LightsPoleColor = { 128, 131, 134 },
	LightsHeadColor = { 71, 71, 71 },
	LightsNames = false,
	LightsBox = false,
	-- (pedestrian signals: none unless asked for)
	LightsWalk = false,
	LightsWalkStyle = "Hand And Person",
	LightsWalkTimer = true,
	LightsWalkButtons = false,
	-- (bike signals, where a road has a bike lane: none unless asked for; where they stand; when bikes go: the seconds they go before the cars, and how
	-- long they have green by themselves)
	LightsBike = false,
	LightsBikeAt = "Across The Intersection",
	LightsBikeGo = "With The Cars",
	LightsBikeLead = 4,
	LightsBikeGreen = 8,
	-- (warning signs on the way to the lights, with a light that flashes while those are red: none unless asked for; whose look, how many studs before the
	-- stop line, how many seconds before their green is over it begins to flash, and whether there's another at the road's other edge)
	LightsWarn = false,
	LightsWarnStyle = "United States",
	LightsWarnAhead = 150,
	LightsWarnEarly = 3,
	LightsWarnBoth = false,
	-- (how they work in a game: with a script, on a timer or as someone waits; how long each is green, a green arrow is, yellow, all red,
	-- and how long pedestrians have to start; and whether the main road stays green while nobody waits)
	LightsWorking = true,
	LightsCycle = "On A Timer",
	LightsTurns = "Automatic",
	LightsOrder = "Opposite Ways Together",
	LightsGreen = 15,
	LightsArrow = 6,
	LightsYellow = 3,
	LightsAllRed = 1.5,
	-- (seconds of red and yellow together before green, and of green flashing before yellow; and how a walk ends)
	LightsRedYellow = 0,
	LightsGreenFlash = 0,
	LightsWalkEnd = "Flashing Hand",
	LightsWalkTime = 8,
	LightsMainRoad = true,
	LightHeadModel = "",
	LightArrowModel = "",
	BikeSignalModel = "",
	WalkSignalModel = "",
	LightWarningModel = "",
	LightBoxModel = "",
	LightsAs = "Part",
	-- road signs (Road Signs tab, see SIGNS): the kind placed next and what a whole intersection gets; whose look, how big (studs across), how
	-- high its lowest edge is, how far from the road, on one side or both, on what post
	SignKind = "Stop Sign",
	SignAt = "Stop Signs On Side Roads",
	SignStyle = "United States",
	SignSize = 3,
	SignHeight = 7,
	SignGap = 2,
	SignBothSides = false,
	SignPost = "Round",
	SignPostColor = { 150, 153, 156 },
	-- (what's written on them, "": as that country's are; the speed, what it's in, how many studs a second each 1 of it is; AI cars go by them)
	SignStopText = "",
	SignYieldText = "",
	SignAllWay = false,
	SignSpeed = 30,
	SignUnit = "mph",
	SignStuds = 2,
	SignTraffic = true,
	-- (a speed reminder: its words when someone's too fast, its warning lights, its solar panel, how far ahead of it it looks, its script)
	ReminderText = "SLOW DOWN",
	ReminderLights = true,
	ReminderSolar = true,
	ReminderRange = 130,
	ReminderWorking = true,
	-- (a speed camera: its look; how fast one may go there, in what the signs are in (0: as its road has it), and how much faster than that nobody's caught
	-- for yet; whose cars it watches; its flash, the sign on its pole and the one on the way to it (studs before it, 0: none); whether AI cars are caught
	-- too; what it costs, and the value that's paid from. Its script: ReminderWorking)
	CameraModels = "SR Studios",
	CameraLimit = 0,
	CameraGrace = 10,
	CameraWays = "Cars Coming Toward It",
	CameraFlash = true,
	CameraSign = true,
	CameraAhead = 0,
	CameraAI = false,
	CameraFine = 0,
	CameraFineFrom = "Cash",
	RoadStopSignModel = "",
	RoadYieldSignModel = "",
	RoadSpeedSignModel = "",
	RoadReminderSignModel = "",
	RoadSpeedCameraModel = "",
	RoadNoEntrySignModel = "",
	RoadOneWaySignModel = "",
	SignsAs = "Part",
	-- a city from OpenStreetMap (Import City tab, see CITY): the place as it was pasted, how big a square of it, what's built, at what scale
	CityPlace = "",
	CitySize = "Medium (600 m)",
	CityBuild = "Streets And Sidewalks",
	CityScale = "Real Size",
	-- (what's switched on for My Choice: as Streets And Sidewalks, until more is)
	CitySidewalks = true,
	CityCrosswalks = true,
	CityParking = false,
	CityBikeLanes = false,
	CityBusLanes = false,
	CityTurnLanes = false,
	CityRoundabouts = true,
	CityBridges = true,
	CityRamps = false,
	CityLights = false,
	CitySigns = false,
	CitySpeeds = false,
	CityBumps = false,
	CityBusStops = false,
	CityDriveways = false,
	CityServiceRoads = false,
	CityRails = false,
	CityTrams = false,
	CityFurniture = true,
	-- (what the map doesn't say guessed from the kind of street it is; lines, signs and lights as in that country; the side they drive on; flat
	-- ground under it all; sidewalks Detailed; where it goes; and Build It Again: streets changed by hand since built again too)
	CityFillIn = true,
	CityCountryLooks = true,
	CityDriveOn = "Automatic",
	CityGround = true,
	CityDetailedSidewalks = false,
	CityWhere = "Middle Of The Place",
	CityThoseToo = false,
	-- Advanced Settings: the constants above, kept with each road (see applyTuning)
	MarkThickness = 0.12,
	MarkLift = 0.08,
	ShoulderLift = 0.06,
	LevelStep = 0.02,
	LevelGap = 4,
	SmoothStep = 0.004,
	MaxStrips = 8,
	FlatGrade = 0.01,
	FoldGap = 0.03,
	JointHole = 0.002,
	Straighten = 0.05,
	BarrierSink = 0.25,
	MinJoinAngle = 25,
	CurbCap = 2.5,
	PointBarHeight = 0.4,
	PointBarLength = 2,
	-- (which defaults the tuning above, and the settings whose defaults changed since, were saved under: see readRoad and
	-- the panel's saved settings below)
	TuningVersion = 4,
}

-- Detail presets (Advanced tab): the settings each puts on the panel at once, for how much detail roads are built with
-- (every other setting left as it is). Simple: plain sidewalks without ramps, two-line crosswalks, no bike symbols,
-- corners in fewer pieces and simplified curves (Simplify Curves & Inclines): the fewest parts. Standard: those settings
-- at their defaults. Detailed: Detailed sidewalks (rounded curbs, joints, ramps at corners with raised domes), rounder
-- corners and finer curves: the most detail.
local DETAIL_PRESETS: { [string]: { [string]: any } } = {
	Simple = {
		SidewalkStyle = "Basic", CornerRamps = false, TactilePaving = "None", CrosswalkStyle = "Lines", BikeSymbols = false,
		CornerSegments = 2, CurveTolerance = 0.25, SmoothAngle = 4, Simplify = true, MaxStrips = 4,
	},
	Detailed = {
		SidewalkStyle = "Detailed", CurbRounding = 0.25, SidewalkJoints = 6, CornerRamps = true, TactilePaving = "Domes",
		CrosswalkStyle = "Zebra", BikeSymbols = true, CornerSegments = 6, CurveTolerance = 0.05, SmoothAngle = 1,
		Simplify = false, MaxStrips = 12,
	},
}
DETAIL_PRESETS.Standard = {}
for _, preset in { DETAIL_PRESETS.Simple, DETAIL_PRESETS.Detailed } do
	for k in preset do
		DETAIL_PRESETS.Standard[k] = DEFAULTS[k]
	end
end

-- The bike lane settings (the Bike Lanes tab's): what Apply Bike Lane Settings To Selected Roads gives a built road.
local BIKE_KEYS = {
	"LeftBikeLane", "RightBikeLane", "LeftBikeDirection", "RightBikeDirection", "BikeLaneWidth", "BikeLanePosition",
	"BikeBufferWidth", "BikeBufferSeparator", "BikeLanePaint", "BikeLaneMaterial", "BikeLaneColor", "BikeSymbols",
	"BikeSymbolSpacing", "BikeLanesInTexture", "BikeDashLength", "BikeCrossings", "BikeCrossingsThrough",
	"BikeConflictPaint", "BikeSeparator",
}
-- The banked curve settings (Road tab): what Apply Banking To Selected Roads gives a built road.
local BANK_KEYS = {
	"BankedCurves", "BankBy", "BankAngle", "BankSpeed", "BankWidest", "BankTransition", "BankPivot", "BankFill",
	"BankFillMaterial", "BankFillColor", "BankedAs",
}
-- The parking settings (the Parking tab's): what Apply Parking Settings To Selected Roads gives a built road.
local PARKING_KEYS = {
	"LeftParking", "RightParking", "ParkingStyle", "ParkingAngle", "ParkingDirection", "StallWidth", "StallLength",
	"ParkingMarkings", "ParkingLineColor", "ParkingSetback", "WheelStops", "ParkingLook", "ParkingMaterial", "ParkingColor",
}
-- The transit and HOV lane settings (the Transit / HOV tab's): what Apply Transit / HOV Settings To Selected Roads gives
-- a built road.
local TRANSIT_KEYS = {
	"LeftTransitLane", "RightTransitLane", "TransitPosition", "TransitLine", "TransitDashLength", "TransitSeparator",
	"TransitPaint", "TransitMaterial", "TransitColor", "TransitText", "TransitTextSpacing", "LeftHOVLane", "RightHOVLane",
	"HOVPosition", "HOVSeparation", "HOVBufferWidth", "HOVSymbols", "HOVText", "HOVSymbolSpacing", "HOVPaint",
	"HOVMaterial", "HOVColor",
}

-- The track settings (the Rails tab's) and the level crossings' (the Level Crossings tab's): what the Apply buttons there
-- give a built track. They're kept with tracks alone: a road's stored settings have none of them (see forRoad), and a
-- track's nothing of a road's but what lays out its path (PATH_KEYS; see forTrack).
RAIL.TRACK_KEYS = {
	"TrackCount", "TrackSpacing", "TrackGauge", "TrackBed", "TrackBedDepth", "TrackBedShoulder", "TrackBedMaterial",
	"TrackBedColor", "TrackRailShape", "TrackRailHeight", "TrackRailWidth", "TrackRailMaterial", "TrackRailColor",
	"TrackSleeperSpacing", "TrackSleeperLength", "TrackSleeperWidth", "TrackSleeperMaterial", "TrackSleeperColor",
	"TrackBanked", "TrackBankAngle", "TrackBankSpeed", "TrackDeckWalks", "TrackSwitches", "TrackSwitchSet", "TrackSwitchGear", "TracksAs",
	"TrackModel", "SwitchGearModel",
}
-- (those a track takes from the one it branches off, whatever its own: see Switches.fit)
RAIL.SWITCH_KEYS = {
	"TrackGauge", "TrackBed", "TrackBedDepth", "TrackBedShoulder", "TrackBedMaterial", "TrackBedColor", "TrackRailShape",
	"TrackRailHeight", "TrackRailWidth", "TrackRailMaterial", "TrackRailColor", "TrackSleeperSpacing", "TrackSleeperLength",
	"TrackSleeperWidth", "TrackSleeperMaterial", "TrackSleeperColor", "TrackModel",
}
RAIL.CROSSING_KEYS = {
	"LevelCrossings", "CrossingSurface", "CrossingMaterial", "CrossingColor", "CrossingApproach", "CrossingStyle",
	"CrossingSigns", "CrossingLights", "CrossingGates", "CrossingGateType", "CrossingGatePose", "CrossingStopLines",
	"CrossingMarkings", "CrossingBox", "CrossingTactile", "CrossingWorking", "CrossingTrainTag", "CrossingWarning",
	"CrossingBellId", "CrossingSignModel", "CrossingGateModel", "CrossingAheadModel", "CrossingsAs",
}
RAIL.PATH_KEYS = {
	"HeightOffset", "Smooth", "CurveTolerance", "SlopeTolerance", "SmoothSlopes", "SmoothAngle", "Simplify", "SimplifyAngle",
	"Closed", "MiterLimit", "JoinDistance", "GeneratedMeshCollision", "MarkThickness", "MarkLift", "LevelStep", "LevelGap",
	"SmoothStep", "MaxStrips", "FlatGrade", "FoldGap", "JointHole", "Straighten", "TuningVersion",
}
-- (the Wires / Signals tab's, by section)
RAIL.WIRE_KEYS = {
	"OverheadWires", "WireMasts", "WireMastStyle", "WireHeight", "WireSpacing", "WireCatenary", "WiresAs", "WireMastMaterial",
	"WireMastColor", "WireColor", "WireMastModel",
}
RAIL.SIGNAL_KEYS = {
	"RailSignals", "SignalStyle", "SignalSide", "SignalWays", "SignalSpacing", "SignalHeight", "SignalAspect", "SignalWorking",
	"SignalTrainTag", "SignalModel",
}
RAIL.BUFFER_KEYS = { "BufferStops", "BufferEnds", "BufferStopModel" }
RAIL.GEAR_KEYS = { "TracksideAs" }
-- (a tram line's, the Trams tab's and what it shares with railway tracks)
RAIL.TRAM_KEYS = {
	"TramTracks", "TramPosition", "TramGauge", "TramRailWidth", "TramTurnRadius", "TramRailMaterial", "TramRailColor", "TramPaving",
	"TramPavingMaterial", "TramPavingColor", "TramWires", "TramWireHeight", "TramPoleSpacing", "TramPoleStyle", "TramPoleMaterial",
	"TramPoleColor", "TracksAs", "TracksideAs", "WiresAs", "WireColor", "TramPoleModel",
}
-- (each kind of stop's, the Stations / Stops tab's: its own, and those all share)
local STOP_LOOK = {
	"StopSign", "StopSignColor", "StopShelterStyle", "StopShelterLength", "StopFrameColor", "StopRoofColor", "StopWallColor",
	"StopFloorMaterial", "StopFloorColor", "StopShelterModel", "StopBenchModel", "StopSignModel", "StopsAs",
}
RAIL.STATION_KEYS = {
	"StationSides", "StationName", "StationLength", "StationWidth", "StationHeight", "StationEnds", "StationEdge", "StationRailing",
	"StationRoof", "StationShelters", "StationBenches", "StationLights", "StationSigns", "StationModel", "StopPlatformModel",
	"StationRoofModel", "StationBuildingModel", "StationBuildingSide", "StopLightModel", "StopBoardModel", table.unpack(STOP_LOOK),
}
RAIL.TRAM_STOP_KEYS = {
	"TramStopSides", "TramStopName", "TramStopLength", "TramStopWidth", "TramStopHeight", "TramStopEdge", "TramStopShelter",
	"TramStopBench", "TramStopRailing", "TramStopModel", "StopPlatformModel", table.unpack(STOP_LOOK),
}
RAIL.BUS_STOP_KEYS = {
	"BusStopName", "BusStopLength", "BusStopShelter", "BusStopBench", "BusStopMarking", "BusStopModel", table.unpack(STOP_LOOK),
}
-- (OWN[key]: whether a setting is a track's, a tram line's, a stop's, a driveway's, a speed bump's, a placed crosswalk's, street furniture's, a
-- cul-de-sac's, a set of traffic lights' or a sign's alone, or the panel's (traffic's, a city's, laying points on the ground): no road keeps it)
RAIL.OWN = {}
for _, list in {
	RAIL.TRACK_KEYS, RAIL.CROSSING_KEYS, RAIL.WIRE_KEYS, RAIL.SIGNAL_KEYS, RAIL.BUFFER_KEYS, RAIL.GEAR_KEYS, RAIL.TRAM_KEYS, RAIL.STATION_KEYS,
	RAIL.TRAM_STOP_KEYS, RAIL.BUS_STOP_KEYS, DRIVEWAY.KEYS, STREET.KEYS["Speed Bump"], STREET.KEYS.Crosswalk,
	STREET.KEYS["Cul-De-Sac"], { "BumpSpacing" }, STREET.FURNITURE_PANEL, STREET.KEYS["Street Lamp"], STREET.KEYS.Tree, STREET.KEYS.Bench,
	STREET.KEYS["Trash Can"], STREET.KEYS["Fire Hydrant"], STREET.KEYS.Bollard,
	TRAFFIC.KEYS, TRAINS.KEYS, LIGHTS.KEYS, SIGNS.KEYS, SIGNS.PANEL, SIGNS.OWN["Stop Sign"],
	SIGNS.OWN["Yield Sign"], SIGNS.OWN["Speed Limit Sign"], SIGNS.OWN["Speed Reminder Sign"], SIGNS.OWN["Speed Camera"],
	SIGNS.OWN["Do Not Enter Sign"], SIGNS.OWN["One Way Sign"], CITY.KEYS, GROUND.PANEL,
} do
	for _, k in list do
		RAIL.OWN[k] = true
	end
end
-- (TRACKS[key]: whether it's one a railway track keeps, whatever else is asked for)
RAIL.TRACKS = {}
for _, list in {
	RAIL.TRACK_KEYS, RAIL.CROSSING_KEYS, RAIL.WIRE_KEYS, RAIL.SIGNAL_KEYS, RAIL.BUFFER_KEYS, RAIL.GEAR_KEYS, GROUND.KEYS,
} do
	for _, k in list do
		RAIL.TRACKS[k] = true
	end
end
-- (kept by tram lines too, but set on another tab than theirs: what Apply on theirs leaves alone)
RAIL.ELSEWHERE = { WiresAs = true, WireColor = true }
-- Settings `set` as a tram line or a stop keeps them: a copy with those of `keys`, and how what's made meshes of it collides.
function RAIL.keep(set: any, keys: { string }): any
	local out = {}
	for _, list in { keys, { "GeneratedMeshCollision" } } do
		for _, k in list do
			local v = set[k]
			if v == nil then
				v = DEFAULTS[k]
			end
			out[k] = if type(v) == "table" then table.clone(v) else v
		end
	end
	return out
end
-- Settings `set` as a road keeps them, and as a track does: copies. (None about the ground where that's left as it is, nor a kind of line's own
-- width where that's as the Line Width, as they say nothing then: one is kept as it was before there were any.)
local function groundless(out: any): any
	for _, k in if GROUND.asked(out) then {} else GROUND.KEYS do
		out[k] = nil
	end
	return out
end
function RAIL.forRoad(set: any): any
	local out = {}
	for k, v in set do
		if not RAIL.OWN[k] then
			out[k] = v
		end
	end
	for _, k in { "CenterLineWidth", "LaneLineWidth", "EdgeLineWidth" } do
		if out[k] == 0 then
			out[k] = nil
		end
	end
	return groundless(out)
end
function RAIL.forTrack(set: any): any
	local out = {}
	for _, list in {
		RAIL.TRACK_KEYS, RAIL.CROSSING_KEYS, RAIL.PATH_KEYS, RAIL.WORKS_KEYS, RAIL.WIRE_KEYS, RAIL.SIGNAL_KEYS, RAIL.BUFFER_KEYS,
		RAIL.GEAR_KEYS, GROUND.KEYS,
	} do
		for _, k in list do
			local v = set[k]
			out[k] = if type(v) == "table" then table.clone(v) else v
		end
	end
	return groundless(out)
end

-- The look { material, color } an island takes as settings `set` get Median Type `kind`: a raised median's and a grass one's
-- stock looks change places with them; nil where they have one of your own, or already have it.
local MEDIAN_LOOKS = { Raised = { "Concrete", { 170, 170, 165 } }, Grass = { "Grass", { 86, 125, 70 } } }
local function medianLook(set: any, kind: string): any
	local mine = MEDIAN_LOOKS[kind]
	for _, look in if mine then MEDIAN_LOOKS else {} do
		if set.MedianMaterial == look[1] and table.concat(set.MedianColor, ",") == table.concat(look[2], ",") then
			return if look ~= mine then mine else nil
		end
	end
	return nil
end

-- What a bridge template (Bridges tab) holds: the bridge's own settings, not where it goes (Auto Bridges, its clearances)
-- nor what it's built from (Bridges As, Cables As).
local BRIDGE_KEYS = {
	"BridgeType", "DeckStyle", "DeckDepth", "PierStyle", "PierSpacing", "PierWidth", "TrussPosition", "TrussPattern",
	"TrussHeight", "TrussPanel", "MemberWidth", "CantileverHeight", "ArchStyle", "ArchRise", "ArchWidth", "MainSpan",
	"TowerHeight", "TowerWidth", "PylonStyle", "PylonCount", "TowerStyle", "SuspensionLayout", "SuspensionLine", "HangerSpacing",
	"HangerStyle", "StayArrangement",
	"StaySpacing", "CableThickness", "HangerThickness", "BridgeDeckMaterial", "BridgeDeckColor", "PierMaterial", "PierColor",
	"TowerMaterial", "TowerColor", "SteelMaterial", "SteelColor", "CableMaterial", "CableColor",
}
-- The built-in bridge templates (Bridges tab), in order: each sets the bridge settings it names, the rest of
-- BRIDGE_KEYS going back to their defaults.
local BRIDGE_PRESETS: { { name: string, values: { [string]: any } } } = {
	{ name = "Highway Overpass", values = { BridgeType = "Beam", DeckStyle = "Box Girder", PierStyle = "Hammerhead" } },
	{
		name = "Steel Girder Bridge",
		values = {
			BridgeType = "Beam", DeckStyle = "I-Beams", DeckDepth = 3.5, PierStyle = "Twin Columns", PierSpacing = 60,
			PierWidth = 3.5, BridgeDeckMaterial = "Metal", BridgeDeckColor = { 85, 105, 125 },
		},
	},
	{
		name = "Railway Truss",
		values = {
			BridgeType = "Truss", TrussPosition = "Through", TrussPattern = "Pratt", TrussHeight = 22, MemberWidth = 1.2,
			PierStyle = "Wall", PierSpacing = 120, PierWidth = 6, DeckStyle = "I-Beams", BridgeDeckMaterial = "Metal",
			BridgeDeckColor = { 70, 95, 80 }, SteelColor = { 70, 95, 80 }, PierMaterial = "Granite", PierColor = { 150, 145, 140 },
		},
	},
	{
		name = "Pony Truss",
		values = {
			BridgeType = "Truss", TrussPosition = "Pony", TrussPattern = "Warren", TrussHeight = 8, TrussPanel = 8,
			MemberWidth = 0.8, PierStyle = "Twin Columns", PierSpacing = 60, DeckStyle = "I-Beams", BridgeDeckMaterial = "Metal",
			BridgeDeckColor = { 150, 45, 40 }, SteelColor = { 150, 45, 40 },
		},
	},
	{
		name = "Deck Truss",
		values = {
			BridgeType = "Truss", TrussPosition = "Deck", TrussPattern = "Warren With Verticals", TrussHeight = 14,
			TrussPanel = 10, PierStyle = "Twin Columns", PierSpacing = 100, SteelColor = { 110, 115, 120 },
		},
	},
	{
		name = "Steel Deck Arch",
		values = {
			BridgeType = "Arch", ArchStyle = "Deck", MainSpan = 70, ArchWidth = 3, HangerSpacing = 12, DeckStyle = "I-Beams",
			BridgeDeckMaterial = "Metal", BridgeDeckColor = { 120, 125, 130 }, PierStyle = "Twin Columns",
			SteelColor = { 120, 125, 130 },
		},
	},
	{
		name = "Through Arch",
		values = {
			BridgeType = "Arch", ArchStyle = "Through", MainSpan = 70, ArchWidth = 3.5, PierMaterial = "Granite",
			PierColor = { 160, 150, 140 }, SteelColor = { 110, 115, 125 }, CableColor = { 110, 115, 125 },
		},
	},
	{
		name = "Tied Arch (Bowstring)",
		values = {
			BridgeType = "Arch", ArchStyle = "Tied", MainSpan = 50, ArchRise = 26, HangerSpacing = 8,
			SteelColor = { 235, 235, 230 }, CableColor = { 235, 235, 230 },
		},
	},
	{
		name = "Stone Viaduct",
		values = {
			BridgeType = "Arch", ArchStyle = "Viaduct", PierSpacing = 40, PierWidth = 6, ArchWidth = 3, DeckStyle = "Slab",
			DeckDepth = 2, BridgeDeckMaterial = "Sandstone", BridgeDeckColor = { 200, 180, 140 }, PierMaterial = "Sandstone",
			PierColor = { 200, 180, 140 },
		},
	},
	{
		name = "Golden Gate Style",
		values = {
			BridgeType = "Suspension", TowerStyle = "Art Deco", TowerHeight = 90, TowerWidth = 5, MainSpan = 62,
			HangerSpacing = 8, CableThickness = 1.6, HangerThickness = 0.35, TowerMaterial = "Metal",
			TowerColor = { 192, 54, 44 }, BridgeDeckMaterial = "Metal", BridgeDeckColor = { 192, 54, 44 },
			SteelColor = { 192, 54, 44 }, CableColor = { 192, 54, 44 },
		},
	},
	{
		name = "Akashi Style",
		values = {
			BridgeType = "Suspension", TowerStyle = "X-Braced", TowerHeight = 110, TowerWidth = 4.5, MainSpan = 64,
			HangerSpacing = 8, CableThickness = 1.8, HangerThickness = 0.35, TowerMaterial = "Metal",
			TowerColor = { 215, 225, 230 }, BridgeDeckMaterial = "Metal", BridgeDeckColor = { 215, 225, 230 },
			SteelColor = { 215, 225, 230 }, CableColor = { 225, 230, 235 },
		},
	},
	{
		name = "Bay Bridge Style",
		values = {
			BridgeType = "Suspension", SuspensionLayout = "Single Tower", TowerHeight = 80, TowerWidth = 5, MainSpan = 65,
			SuspensionLine = 2, HangerSpacing = 10, CableThickness = 1.6, TowerColor = { 225, 225, 220 },
			BridgeDeckColor = { 200, 200, 195 }, CableColor = { 200, 200, 205 },
		},
	},
	{
		name = "Severn Style",
		values = {
			BridgeType = "Suspension", HangerStyle = "Inclined", TowerHeight = 65, TowerWidth = 4, MainSpan = 60,
			HangerSpacing = 12, TowerMaterial = "Metal", TowerColor = { 175, 180, 180 }, BridgeDeckMaterial = "Metal",
			BridgeDeckColor = { 175, 180, 180 }, CableColor = { 190, 195, 195 },
		},
	},
	{
		name = "Modern Suspension",
		values = {
			BridgeType = "Suspension", TowerHeight = 70, TowerWidth = 4.5, SuspensionLine = 2.5, TowerColor = { 200, 200, 195 },
			BridgeDeckColor = { 200, 200, 195 },
		},
	},
	{
		name = "Cable-Stayed Fan",
		values = {
			BridgeType = "Cable-Stayed", PylonStyle = "H-Frame", PylonCount = 2, StayArrangement = "Fan", TowerHeight = 55,
			CableThickness = 1, TowerColor = { 200, 200, 195 }, CableColor = { 240, 240, 240 },
		},
	},
	{
		name = "Cable-Stayed Harp",
		values = {
			BridgeType = "Cable-Stayed", PylonStyle = "Inverted Y", PylonCount = 1, StayArrangement = "Harp", TowerHeight = 65,
			StaySpacing = 10, CableThickness = 1, CableColor = { 240, 240, 240 },
		},
	},
	{
		name = "Cable-Stayed Semi-Fan",
		values = {
			BridgeType = "Cable-Stayed", PylonStyle = "A-Frame", PylonCount = 2, StayArrangement = "Semi-Fan",
			TowerHeight = 70, CableThickness = 1, CableColor = { 240, 240, 240 },
		},
	},
	{
		name = "Gordie Howe Style",
		values = {
			BridgeType = "Cable-Stayed", PylonStyle = "Inverted Y", PylonCount = 2, StayArrangement = "Semi-Fan",
			TowerHeight = 100, TowerWidth = 4, MainSpan = 70, StaySpacing = 7, CableThickness = 0.8,
			TowerColor = { 228, 228, 222 }, CableColor = { 248, 248, 248 }, BridgeDeckColor = { 205, 205, 200 },
			PierColor = { 210, 210, 205 },
		},
	},
	{
		name = "Ravenel Style",
		values = {
			BridgeType = "Cable-Stayed", PylonStyle = "Diamond", PylonCount = 2, StayArrangement = "Semi-Fan",
			TowerHeight = 80, TowerWidth = 4.5, MainSpan = 60, StaySpacing = 9, CableThickness = 1,
			TowerColor = { 215, 215, 210 }, CableColor = { 245, 245, 245 },
		},
	},
	{
		name = "Sunshine Skyway Style",
		values = {
			BridgeType = "Cable-Stayed", PylonStyle = "Single Mast", PylonCount = 2, StayArrangement = "Semi-Fan",
			TowerHeight = 70, TowerWidth = 4, MainSpan = 60, StaySpacing = 8, CableThickness = 1.2,
			TowerColor = { 230, 230, 225 }, CableColor = { 245, 200, 40 },
		},
	},
	{
		name = "Oresund Style",
		values = {
			BridgeType = "Cable-Stayed", PylonStyle = "Twin Masts", PylonCount = 2, StayArrangement = "Harp",
			TowerHeight = 65, TowerWidth = 4, MainSpan = 55, StaySpacing = 10, CableThickness = 1,
			TowerColor = { 205, 205, 200 }, CableColor = { 235, 235, 235 },
		},
	},
	{
		name = "Millau Style",
		values = {
			BridgeType = "Cable-Stayed", PylonStyle = "Single Mast", PylonCount = 7, StayArrangement = "Semi-Fan",
			TowerHeight = 40, TowerWidth = 3, MainSpan = 90, StaySpacing = 8, CableThickness = 0.8, PierStyle = "Twin Columns",
			TowerColor = { 235, 235, 232 }, CableColor = { 245, 245, 245 }, BridgeDeckMaterial = "Metal",
			BridgeDeckColor = { 225, 225, 222 },
		},
	},
	{
		name = "Cantilever Truss",
		values = {
			BridgeType = "Cantilever", CantileverHeight = 50, TrussHeight = 14, MemberWidth = 1.4, MainSpan = 55,
			PierStyle = "Wall", PierWidth = 8, SteelColor = { 140, 50, 35 }, PierMaterial = "Granite",
			PierColor = { 150, 140, 130 },
		},
	},
}

-- What a tunnel template (Tunnels tab) holds: the tunnel's own settings, not where it goes (Auto Tunnels, what it looks
-- for, Min Cover and Length, Tunnel Clearance), what it clears (Clear Terrain, Parts In The Way), what it's built from
-- (Tunnels As) nor what its parts are named.
local TUNNEL_KEYS = {
	"TunnelType", "TunnelWallGap", "LiningThickness", "TunnelArchRise", "TunnelWalkways", "WalkwaySides", "WalkwayWidth",
	"WalkwayHeight", "WalkwayRailings", "RailingHeight", "MiddleSupport", "PillarSpacing", "PillarWidth", "GalleryOpenSide",
	"ColumnSpacing", "PortalStyle", "PortalLength", "TunnelLights", "LightSpacing", "LightObjects", "LightBrightness",
	"LightRange", "LightColor", "JetFans", "FanSpacing", "WallTiles", "TileHeight", "TunnelRockMaterial",
	"TunnelLiningMaterial", "TunnelLiningColor", "TunnelTileMaterial", "TunnelTileColor", "PortalMaterial", "PortalColor",
	"WalkwayMaterial", "WalkwayColor", "RailingMaterial", "RailingColor", "TunnelPillarMaterial", "TunnelPillarColor",
	"FixtureMaterial", "FixtureColor",
}
-- The Bridges and Tunnels tabs' settings, which a railway track keeps as a road does (see RailWorks): every one of both.
-- (WORKS[key]: whether a setting is one)
RAIL.WORKS_KEYS = {
	"AutoBridges", "BridgeWhole", "BridgeClearance", "OverheadClearance", "BridgesAs", "CablesAs", "AutoTunnels", "TunnelWhole",
	"TunnelDetect", "TunnelMinCover", "TunnelMinLength", "ClearTerrain", "TunnelParts", "TunnelClearance", "TunnelsAs",
	OWN_KEYS.Bridge, OWN_KEYS.Tunnel,
}
for _, list in { BRIDGE_KEYS, TUNNEL_KEYS } do
	table.move(list, 1, #list, #RAIL.WORKS_KEYS + 1, RAIL.WORKS_KEYS)
end
for _, r in TUNNEL_ROLES do
	table.insert(RAIL.WORKS_KEYS, r.key)
end
RAIL.WORKS = {}
for _, k in RAIL.WORKS_KEYS do
	RAIL.WORKS[k] = true
end
-- The built-in tunnel templates (Tunnels tab), in order: each sets the tunnel settings it names, the rest of
-- TUNNEL_KEYS going back to their defaults.
local TUNNEL_PRESETS: { { name: string, values: { [string]: any } } } = {
	{
		name = "Mountain Arch Tunnel",
		values = { TunnelType = "Arch", TunnelWalkways = "Raised Walkways", TunnelLights = "Walls", PortalStyle = "Headwall" },
	},
	{
		name = "Highway Box Tunnel",
		values = {
			TunnelType = "Box", TunnelWalkways = "Raised Walkways", WalkwayWidth = 2.5, JetFans = true, TunnelLights = "Ceiling",
			TunnelTileColor = { 232, 228, 214 }, TileHeight = 10,
		},
	},
	{
		name = "Twin-Cell Box Tunnel",
		values = {
			TunnelType = "Box", MiddleSupport = "Wall", PillarWidth = 2, TunnelWalkways = "Raised Walkways", WalkwayWidth = 2.5,
			JetFans = true, TileHeight = 10,
		},
	},
	{
		name = "Pillared Underpass",
		values = {
			TunnelType = "Box", MiddleSupport = "Pillars", PillarSpacing = 12, PillarWidth = 2, TunnelWalkways = "Road's Sidewalks",
			WallTiles = false, TunnelLights = "Ceiling", TunnelLiningColor = { 150, 150, 148 },
		},
	},
	{
		name = "NATM Horseshoe Tunnel",
		values = {
			TunnelType = "Horseshoe", TunnelWalkways = "Raised Walkways", WalkwayWidth = 2.5, JetFans = true,
			TunnelLights = "Ceiling", PortalStyle = "Hood", PortalLength = 10,
		},
	},
	{
		name = "Double-Arch Tunnel",
		values = {
			TunnelType = "Arch", MiddleSupport = "Wall", PillarWidth = 3, TunnelWalkways = "Raised Walkways", WalkwayWidth = 2.5,
			TunnelLights = "Ceiling", PortalStyle = "Headwall",
		},
	},
	{
		name = "Bored Tunnel (TBM)",
		values = {
			TunnelType = "Circular", TunnelWalkways = "Raised Walkways", WalkwayWidth = 2.5, WalkwayHeight = 2,
			TunnelLights = "Walls", WallTiles = false, TunnelLiningColor = { 150, 152, 155 }, PortalStyle = "Headwall",
		},
	},
	{
		name = "Brick Arch Tunnel",
		values = {
			TunnelType = "Arch", TunnelWalkways = "Road's Sidewalks", WallTiles = false, TunnelLights = "Walls",
			TunnelLiningMaterial = "Brick", TunnelLiningColor = { 150, 85, 65 }, PortalMaterial = "Brick",
			PortalColor = { 140, 80, 62 },
		},
	},
	{
		name = "Rockfall Gallery",
		values = {
			TunnelType = "Gallery", ColumnSpacing = 10, TunnelWalkways = "None", WallTiles = false, TunnelLights = "None",
			PortalStyle = "None",
		},
	},
	{
		name = "Rock Tunnel",
		values = {
			TunnelType = "Rock", TunnelWalkways = "None", WallTiles = false, TunnelLights = "Walls", PortalStyle = "None",
			LightObjects = true,
		},
	},
}

-- Whether v can be setting k's value: of its kind, a number that is one, a color of three.
local function fits(k: string, v: any): boolean
	local default = DEFAULTS[k]
	if default == nil or type(v) ~= type(default) then
		return false
	end
	local function number(n: any): boolean
		return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
	end
	if type(v) == "number" then
		return number(v)
	elseif type(v) == "table" then
		return number(v[1]) and number(v[2]) and number(v[3])
	end
	return true
end

-- (any: a table this size, read everywhere, would cost the type checker more than it allows for the whole script)
local S: any = table.clone(DEFAULTS)
do
	local saved = plugin:GetSetting(SETTINGS_KEY)
	if type(saved) == "table" then
		for k, v in saved do
			if fits(k, v) then
				S[k] = v
			end
		end
		-- (Smooth Step's old default, 0.02, left steps a climbing bend's edges show: the new one replaces it; and Barrier
		-- Joint Hole's, 0.008, slits a close look shows where barriers on a slope bend)
		if saved.TuningVersion == nil and saved.SmoothStep == 0.02 then
			S.SmoothStep = DEFAULTS.SmoothStep
		end
		if (tonumber(saved.TuningVersion) or 1) < 3 and saved.JointHole == 0.008 then
			S.JointHole = DEFAULTS.JointHole
		end
		-- (saved before Bike Crossings Through Intersections was on by default: its old default, off, gives way to it)
		if (tonumber(saved.TuningVersion) or 1) < 4 and saved.BikeCrossingsThrough == false then
			S.BikeCrossingsThrough = true
		end
		S.TuningVersion = DEFAULTS.TuningVersion
		-- (saved before the median barrier had a type of its own: the one the edges have; and before a guardrail had a look
		-- of its own, its rails and posts in the Barrier Material and Color, then a concrete barrier's stock look)
		if saved.MedianBarrierType == nil and table.find(BARRIER_TYPES, S.BarrierType) then
			S.MedianBarrierType = S.BarrierType
		end
		if saved.RailMaterial == nil and S.BarrierType == "Guardrail" then
			S.RailMaterial, S.PostMaterial = S.BarrierMaterial, S.BarrierMaterial
			S.RailColor, S.PostColor = table.clone(S.BarrierColor), table.clone(S.BarrierColor)
			S.BarrierMaterial, S.BarrierColor = DEFAULTS.BarrierMaterial, table.clone(DEFAULTS.BarrierColor)
		end
		-- (saved before a guardrail had a height of its own: the Barrier Height, which it stood to)
		if saved.GuardrailHeight == nil then
			S.GuardrailHeight = S.BarrierHeight
		end
		-- (saved before speed bumps and raised crosswalks had a kind of their own: as the road's were)
		if saved.StreetAs == nil and saved.RoadAs ~= nil then
			S.StreetAs = S.RoadAs
		end
		-- (saved with Union Parts on, before it went: every kind of piece built as parts merged into unions, as it merged
		-- them, and a template road's too)
		if saved.UnionParts == true then
			S.TemplateUnionParts = true
			for _, k in PIECE_KEYS do
				if S[k] == "Part" then
					S[k] = "Union"
				end
			end
		end
		-- (saved with every kind of piece set to Union, before parking and transit / HOV lanes had kinds of their own:
		-- theirs Union too, so every plain part still merges, as it did, see Materials.unionFilter)
		local older = true
		for _, k in PIECE_KEYS do
			if k ~= "ParkingAs" and k ~= "TransitLanesAs" and saved[k] ~= "Union" then
				older = false
			end
		end
		if older then
			for _, k in { "ParkingAs", "TransitLanesAs" } do
				if saved[k] == nil then
					S[k] = "Union"
				end
			end
		end
		noUploads(S)
	end
	-- (only a road built as a bridge has Bridge Whole: the panel never does, see Build: Bridge; nor Tunnel Whole, see
	-- Build: Tunnel)
	S.BridgeWhole = false
	S.TunnelWhole = false
	for _, k in OWN_KEYS do
		S[k] = ""
	end
end

-- How high and how deep what lies on a road goes, by the settings `set` it's built with: this says it for all of it. From below, whatever
-- is set: the road; the lanes' own surfaces (bike, emergency, parking, bus and HOV lanes), their top SHOULDER_TOP over it; the lines and
-- symbols on them, MARK_TOP over it. All of it reaches down into the road, a low, thin line too, never out of its underside.
local function layers(set: any): any
	local L: any = {}
	local function of(key: string): number
		return tonumber(set[key]) or DEFAULTS[key]
	end
	local thick, step = math.max(of("MarkThickness"), 0.01), of("LevelStep")
	local top = math.clamp(of("MarkLift"), 0.002, thick - 0.005)
	-- (a surface at most three quarters as high as the lines, and a hundredth of a stud lower than they are, or half as high)
	local surface = math.max(math.min(of("ShoulderLift"), 0.75 * top, top - math.min(0.01, top / 2)), 0.001)
	L.MARK_TOP, L.SHOULDER_TOP = top, surface
	-- how far down into the road anything may go (never out of its underside), and how far lines and surfaces go at the least (less in a road
	-- thinner than that): see Emit.deepOf
	local road = math.max(of("Thickness"), 0.01)
	L.ROOM = road - math.min(0.05, road / 5)
	L.MARK_LEAST, L.PAINT_LEAST = math.clamp(road / 2 - 0.005, 0, 0.04), math.clamp(road / 2 - 0.005, 0, 0.06)
	-- (in a thin road, what has to reach far stays over its underside before it goes that far)
	L.UNDERSIDE = if road < 0.5 then L.ROOM else math.huge
	-- the most either may dip toward the road where climbing pieces overlap (and so no further out at its underside)
	L.MARK_SINK = math.min(top / 8, surface / 4, 0.8 * (road - L.ROOM))
	-- how thick they are: as set, and as much more as takes them at least 0.1 under the road (0.04 as they come; half as far as they stand over
	-- it, or two Level Steps, if that's more: its pieces may lie that much lower beside them); but no deeper than the road is thick
	local stock = math.abs(top - 0.08) < 1e-6 and math.abs(thick - 0.12) < 1e-6 and math.abs(surface - 0.06) < 1e-6
	local deep = math.max(thick, 0.12, top + math.max(if stock then 0.04 else 0.1, top / 2, 2 * step))
	local most = math.max(L.ROOM - step, math.min(L.ROOM, step + 0.02))
	L.MARK_H = math.min(deep, top + math.max(most, L.MARK_LEAST))
	L.PAINT_H = math.min(deep, surface + math.max(most, L.PAINT_LEAST))
	-- how far under its line a surface reaches before it has to reach further down for a road falling away beside it
	L.PAINT_REACH = math.max(math.min(L.PAINT_H - top, L.PAINT_H - surface - 0.02), 0)
	-- how much is taken of the little steps that keep what crosses out of one plane (given as they are at the stock heights): among surfaces as
	-- much as keeps the highest under the lines, among lines and symbols half at the least
	L.PAINT_FINE = math.min((top - surface) / 0.02, 1)
	L.MARK_FINE = math.max(L.PAINT_FINE, 0.5)
	-- how far what lies on a surface clears it where that stands higher than the road under it (see Emit.topDip): less than the gap between their
	-- tops on flat road, less the most a run of a surface is stepped up (0.01 of PAINT_FINE), so that there it's raised by nothing
	L.TOP_CLEAR = 0.0075 * L.PAINT_FINE
	-- whether any of it is lower than as it comes, so a fold in the road can hide it (see Emit.settle)
	L.LOW = top < 0.08 - 1e-6 or surface < 0.06 - 1e-6
	return L
end

-- Puts the Advanced Settings in force: the constants above take them (a road builds with its own, see withSettings).
local function applyTuning()
	for name, value in layers(S) do
		Tuning[name] = value
	end
	Tuning.LEVEL_STEP = math.max(S.LevelStep, 0.0005)
	Tuning.LEVEL_GAP = math.max(S.LevelGap, 0.1)
	Tuning.SMOOTH_STEP = math.max(S.SmoothStep, 0.0005)
	Tuning.MAX_STRIPS = math.clamp(math.round(S.MaxStrips), 1, 32)
	Tuning.FLAT_GRADE = math.max(S.FlatGrade, 0)
	Tuning.FOLD_GAP = math.max(S.FoldGap, 0.001)
	Tuning.JOINT_HOLE = math.max(S.JointHole, 0)
	Tuning.STRAIGHTEN = math.max(S.Straighten, 0)
	Tuning.BARRIER_SINK = math.max(S.BarrierSink, 0.01)
	Tuning.MIN_JOIN_SIN = math.sin(math.rad(math.clamp(S.MinJoinAngle, 1, 89)))
	Tuning.CURB_CAP = math.max(S.CurbCap, 0.1)
	Tuning.POINT_BAR_HEIGHT = math.max(S.PointBarHeight, 0.01)
	Tuning.POINT_BAR_LENGTH = math.max(S.PointBarLength, 0.05)
end
applyTuning()

-- How much further off one road (or track) lies than another, up or down, for something to be on the nearer: another level, by
-- a deck's height at the most (less where Separate Levels Beyond says so).
local function deckGap(): number
	return math.clamp(tonumber(S.LevelGap) or DEFAULTS.LevelGap, 0.5, 3)
end

-- (told after every save: a window following the settings, see BridgePreview)
local onSave: { () -> () } = {}

-- What Road Builder writes in Studio's Output window (Advanced tab, Output Window: Errors, Warnings, General Logs; this
-- computer's own choice, kept in the plugin's settings like Preview Windows). error(text): an action that failed, with
-- where it happened (on by default); warn(text): something built otherwise than set, as a custom material not found
-- (on); log(text): a line for what each action did, and for each check for updates (off). on[kind]: whether each is
-- written (kinds errors, warnings, logs); set(kind, on) changes it.
local Output: any = { on = {} }
do
	local KEYS = { errors = "RoadBuilder_OutputErrors", warnings = "RoadBuilder_OutputWarnings", logs = "RoadBuilder_OutputLogs" }
	local START = { errors = true, warnings = true, logs = false }
	for kind, key in KEYS do
		local saved = plugin:GetSetting(key)
		Output.on[kind] = if type(saved) == "boolean" then saved else START[kind]
	end
	function Output.set(kind: string, on: boolean)
		Output.on[kind] = on
		plugin:SetSetting(KEYS[kind], on)
	end
	function Output.error(text: string)
		if Output.on.errors then
			warn("[Road Builder] " .. text)
		end
	end
	function Output.warn(text: string)
		if Output.on.warnings then
			warn("Road Builder: " .. text)
		end
	end
	function Output.log(text: string)
		if Output.on.logs then
			print("Road Builder: " .. text)
		end
	end
end

-- The preview windows (the Material Preview and the Bridge Preview, 3D views: see PanelFields' pickers.preview and
-- BridgePreview) on or off (Advanced tab: Preview Windows; off for a computer whose graphics struggle with them). This
-- computer's own choice, kept apart from the settings: never kept with a road, taken from one or reset with them.
-- set(on) keeps it and tells each of changed (a window open closes itself when they're turned off).
local Previews: any = { changed = {} }
do
	local KEY = "RoadBuilder_PreviewWindows"
	Previews.on = plugin:GetSetting(KEY) ~= false
	function Previews.set(on: boolean)
		Previews.on = on
		plugin:SetSetting(KEY, on)
		for _, fn in Previews.changed do
			task.spawn(fn, on)
		end
	end
end

-- A key for a table that's kept with plugin:SetSetting: Studio hands such a table back with every period in its keys made an underscore, so one that has periods is
-- never found again.
local function keptKey(key: string): string
	return (string.gsub(key, "%.", "_"))
end

local function save()
	plugin:SetSetting(SETTINGS_KEY, S)
	applyTuning()
	for _, fn in onSave do
		task.spawn(fn)
	end
end

local function toColor(t: any): any
	return Color3.fromRGB(t[1], t[2], t[3])
end

-- What's changed only while something runs (the settings swapped for a road's, see RoadData.withSettings; the lean of the
-- road being built, see Banking; the side traffic keeps to, see Mirror; no frame given, see hold; an undo step left open, see
-- Templates.record) is changed by during(putBack, fn, ...): runs fn(...), then putBack(), however fn ended; returns fn's
-- results, or passes on its error. putBack may run twice.
-- Studio can also stop a script part way (one running too long without a frame: Script Timeout Length, Studio's settings):
-- its thread ends there, and nothing after it runs. Each frame (and before anything else is done: recover), whatever such a
-- thread left changed is put back (the latest change first: putBack(true)), so the panel never goes on with settings it
-- doesn't show.
local during: (putBack: (stopped: boolean?) -> (), fn: any, ...any) -> ...any
local recover: () -> ()
do
	local open: { any } = {}
	function during(putBack: (stopped: boolean?) -> (), fn: any, ...: any): ...any
		local mine = { thread = coroutine.running(), putBack = putBack }
		table.insert(open, mine)
		local results = table.pack(pcall(fn, ...))
		putBack()
		-- (let go of once it's all back: stopped in the middle of that, it's put back again)
		local at = table.find(open, mine)
		if at then
			table.remove(open, at)
		end
		if not results[1] then
			error(results[2], 0)
		end
		return table.unpack(results, 2, results.n)
	end
	function recover()
		for i = #open, 1, -1 do
			local mine = open[i]
			if coroutine.status(mine.thread) == "dead" then
				table.remove(open, i)
				pcall(mine.putBack, true)
			end
		end
	end
	game:GetService("RunService").Heartbeat:Connect(recover)
end

-- Long work gives Studio a frame now and then (a build rebuilding many roads can take seconds), so Studio never stops
-- it as a script running too long: between roads, between generated meshes, and in the middle of building a road.
-- Anything may run in it (a setting changed on the panel, say), so what the build has changed meanwhile is put aside for it
-- (aside: functions, each putting something aside and returning how it's taken up again: the settings, see
-- RoadData.withSettings, ...). outside(fn, ...) runs fn(...) so, for anything else that waits; returns its results.
-- breathDue() says whether breathe would give one now (a second gone by since the last). hold(fn) runs fn with none (a
-- build that must not let anything else run meanwhile: see SamplePreview); breatheEvery(seconds, fn) with one that often (a whole city).
local aside: { () -> (() -> ()) } = {}
local outside: (fn: any, ...any) -> ...any
local breathe: () -> ()
local breathDue: () -> boolean
local hold: (fn: () -> any) -> any
local breatheEvery: (seconds: number, fn: () -> any) -> any
do
	local last, held, every = os.clock(), 0, 1
	function outside(fn: any, ...: any): ...any
		local back = {}
		for i, put in aside do
			back[i] = put()
		end
		-- (whatever runs meanwhile isn't held)
		local was = held
		held = 0
		local results = table.pack(pcall(fn, ...))
		held = was
		for i = #back, 1, -1 do
			back[i]()
		end
		if not results[1] then
			error(results[2], 0)
		end
		return table.unpack(results, 2, results.n)
	end
	function breathDue(): boolean
		return held == 0 and task ~= nil and os.clock() - last > every
	end
	function breathe()
		if breathDue() then
			outside(task.wait)
			last = os.clock()
		end
	end
	function hold(fn: () -> any): any
		local before = held
		held += 1
		return during(function()
			held = before
		end, fn)
	end
	function breatheEvery(seconds: number, fn: () -> any): any
		local before = every
		every = seconds
		return during(function()
			every = before
		end, fn)
	end
end

-- Uploads (AssetService:CreateAssetAsync: meshes, marking images) refused by Roblox's upload limit (too many too fast,
-- or for now) are tried again after each of UPLOAD_WAITS seconds in turn; others once more after UPLOAD_RETRY.
local UPLOAD_WAITS, UPLOAD_RETRY = { 5, 15, 30 }, 2
-- Whether an upload's refusal reads as Roblox's upload limit.
local function uploadLimited(why: string): boolean
	local low = why:lower()
	for _, words in {
		"429", "too many", "rate limit", "ratelimit", "rate-limit", "rate limited", "throttl", "quota", "cooldown",
		"try again later", "slow down",
	} do
		if low:find(words, 1, true) then
			return true
		end
	end
	return false
end
-- What an upload refused as Studio lets no plugin of this computer's make assets (a setting of Studio's, off till it's turned on) takes: what
-- to turn on, and where. nil for any other refusal.
local UPLOAD_SETTING = "Allow Local Plugins To Create Assets"
local function uploadBarred(why: string): string?
	return if why:find(UPLOAD_SETTING, 1, true)
		then "Studio lets no plugin upload yet: turn on " .. UPLOAD_SETTING .. " in File > Studio Settings (type \"create assets\" in its search box)"
		else nil
end

return {
	ChangeHistoryService = ChangeHistoryService,
	CollectionService = CollectionService,
	Selection = Selection,
	AssetService = AssetService,
	InsertService = InsertService,
	ServerStorage = ServerStorage,
	VERSION = VERSION,
	VERSION_NAME = VERSION_NAME,
	versionName = versionName,
	keptKey = keptKey,
	ICON = ICON,
	POINTS_FOLDER = POINTS_FOLDER,
	ROADS_FOLDER = ROADS_FOLDER,
	LIFT_ATTRIBUTE = LIFT_ATTRIBUTE,
	MAX_PART = MAX_PART,
	ROT_X = ROT_X,
	MATERIALS = MATERIALS,
	MARK_MATERIALS = MARK_MATERIALS,
	ISLAND_MATERIALS = ISLAND_MATERIALS,
	CENTER_STYLES = CENTER_STYLES,
	LANE_STYLES = LANE_STYLES,
	MARKING_STYLES = MARKING_STYLES,
	AXES = AXES,
	COLLISIONS = COLLISIONS,
	STYLES = STYLES,
	TEMPLATES_FOLDER = TEMPLATES_FOLDER,
	TEMPLATE_TAGS = TEMPLATE_TAGS,
	deckGap = deckGap,
	OWN_KEYS = OWN_KEYS,
	OWN_WANTED = OWN_WANTED,
	standIns = standIns,
	BARRIER_TYPES = BARRIER_TYPES,
	GUARDRAIL_STYLES = GUARDRAIL_STYLES,
	GUARDRAIL_ENDS = GUARDRAIL_ENDS,
	BIKE_DIRECTIONS = BIKE_DIRECTIONS,
	BIKE_BUFFER_SEPARATORS = BIKE_BUFFER_SEPARATORS,
	PARKING_STYLES = PARKING_STYLES,
	PARKING_DIRECTIONS = PARKING_DIRECTIONS,
	PARKING_MARKINGS = PARKING_MARKINGS,
	TRANSIT_POSITIONS = TRANSIT_POSITIONS,
	TRANSIT_TEXTS = TRANSIT_TEXTS,
	TRANSIT_LINES = TRANSIT_LINES,
	LANE_SEPARATORS = LANE_SEPARATORS,
	HOV_POSITIONS = HOV_POSITIONS,
	HOV_TEXTS = HOV_TEXTS,
	HOV_SEPARATIONS = HOV_SEPARATIONS,
	MEDIAN_TYPES = MEDIAN_TYPES,
	MEDIAN_ENDS = MEDIAN_ENDS,
	MEDIAN_BARRIER_POSITIONS = MEDIAN_BARRIER_POSITIONS,
	BARRIER_FITS = BARRIER_FITS,
	BARRIER_MATERIALS = BARRIER_MATERIALS,
	SHOULDER_LOOKS = SHOULDER_LOOKS,
	DRIVEWAY = DRIVEWAY,
	STREET = STREET,
	TRAFFIC = TRAFFIC,
	TRAINS = TRAINS,
	LIGHTS = LIGHTS,
	SIGNS = SIGNS,
	CITY = CITY,
	GROUND = GROUND,
	BANK_BY = BANK_BY,
	BANK_PIVOTS = BANK_PIVOTS,
	CLOUD_PLUGIN = CLOUD_PLUGIN,
	PIECE_CLASSES = PIECE_CLASSES,
	PIECE_KEYS = PIECE_KEYS,
	OTHER_PIECE_KEYS = OTHER_PIECE_KEYS,
	-- `keys` without those, and Banked Curves': what Apply on a tab gives what's built already, which stays made of what it is (Apply Piece Settings,
	-- Advanced tab, changes that: see PieceFields)
	butPieces = function(keys: { string }): { string }
		local out = {}
		for _, k in keys do
			if k ~= "BankedAs" and not table.find(PIECE_KEYS, k) and not table.find(OTHER_PIECE_KEYS, k) then
				table.insert(out, k)
			end
		end
		return out
	end,
	BANKED_AS = BANKED_AS,
	RAIL = RAIL,
	MESH_COLLISIONS = MESH_COLLISIONS,
	BRIDGE_TYPES = BRIDGE_TYPES,
	DECK_STYLES = DECK_STYLES,
	PIER_STYLES = PIER_STYLES,
	TRUSS_POSITIONS = TRUSS_POSITIONS,
	TRUSS_PATTERNS = TRUSS_PATTERNS,
	ARCH_STYLES = ARCH_STYLES,
	PYLON_STYLES = PYLON_STYLES,
	STAY_ARRANGEMENTS = STAY_ARRANGEMENTS,
	TOWER_STYLES = TOWER_STYLES,
	SUSPENSION_LAYOUTS = SUSPENSION_LAYOUTS,
	HANGER_STYLES = HANGER_STYLES,
	DRIVE_SIDES = DRIVE_SIDES,
	CABLES_AS = CABLES_AS,
	BRIDGE_MATERIALS = BRIDGE_MATERIALS,
	TUNNEL_TYPES = TUNNEL_TYPES,
	TUNNEL_DETECTS = TUNNEL_DETECTS,
	TUNNEL_PART_MODES = TUNNEL_PART_MODES,
	TUNNEL_WALKWAYS = TUNNEL_WALKWAYS,
	WALKWAY_SIDES = WALKWAY_SIDES,
	MIDDLE_SUPPORTS = MIDDLE_SUPPORTS,
	GALLERY_SIDES = GALLERY_SIDES,
	PORTAL_STYLES = PORTAL_STYLES,
	TUNNEL_LIGHTS = TUNNEL_LIGHTS,
	TUNNEL_MATERIALS = TUNNEL_MATERIALS,
	ROCK_MATERIALS = ROCK_MATERIALS,
	TUNNEL_ROLES = TUNNEL_ROLES,
	noUploads = noUploads,
	STOP_LINE_MODES = STOP_LINE_MODES,
	CROSSWALK_MODES = CROSSWALK_MODES,
	CROSSWALK_STYLES = CROSSWALK_STYLES,
	CROSSWALK_PATHS = CROSSWALK_PATHS,
	STRIPE_DIRECTIONS = STRIPE_DIRECTIONS,
	POINT_MARKERS = POINT_MARKERS,
	KEPT_POINTS = KEPT_POINTS,
	DEFAULTS = DEFAULTS,
	DETAIL_PRESETS = DETAIL_PRESETS,
	BIKE_KEYS = BIKE_KEYS,
	BANK_KEYS = BANK_KEYS,
	PARKING_KEYS = PARKING_KEYS,
	TRANSIT_KEYS = TRANSIT_KEYS,
	BRIDGE_KEYS = BRIDGE_KEYS,
	BRIDGE_PRESETS = BRIDGE_PRESETS,
	TUNNEL_KEYS = TUNNEL_KEYS,
	TUNNEL_PRESETS = TUNNEL_PRESETS,
	S = S,
	applyTuning = applyTuning,
	layers = layers,
	save = save,
	fits = fits,
	medianLook = medianLook,
	onSave = onSave,
	Previews = Previews,
	Output = Output,
	toColor = toColor,
	during = during,
	recover = recover,
	aside = aside,
	rest = function() end, -- (called in the middle of what takes long for one road: gives a frame while a city is built, see CityBuild.build)
	outside = outside,
	breathe = breathe,
	breathDue = breathDue,
	hold = hold,
	breatheEvery = breatheEvery,
	UPLOAD_WAITS = UPLOAD_WAITS,
	UPLOAD_RETRY = UPLOAD_RETRY,
	uploadLimited = uploadLimited,
	uploadBarred = uploadBarred,
	Tuning = Tuning,
}
