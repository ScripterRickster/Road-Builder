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

local SETTINGS_KEY = "RoadBuilder_Settings_v1"
-- The plugin's version, MAJOR.MINOR.PATCH: every change to it raises one (and its release on GitHub is named after it,
-- see .github/workflows/release.yml): MAJOR for significant changes (V 1.4 -> V 2), MINOR for major features (V 1.4 ->
-- V 1.5), PATCH for minor changes and fixes (V 1.0 -> V 1.0.1).
local VERSION = "1.1.0"
-- (as it's shown: "V 1", "V 1.5", "V 1.0.8", the trailing zeros left off)
local VERSION_NAME = (function(): string
	local major, minor, patch = string.match(VERSION, "^(%d+)%.(%d+)%.(%d+)$")
	if not major then
		return "V " .. VERSION
	elseif tonumber(patch) ~= 0 then
		return string.format("V %s.%s.%s", major, minor, patch)
	elseif tonumber(minor) ~= 0 then
		return string.format("V %s.%s", major, minor)
	end
	return "V " .. major
end)()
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
Tuning.MARK_H, Tuning.MARK_TOP = 0.12, 0.08 -- marking thickness, and how far its top sits above the road surface
Tuning.MARK_SINK = Tuning.MARK_TOP / 8 -- the most a marking may dip toward the road where climbing pieces overlap
Tuning.LEVEL_GAP = 4 -- road surfaces further apart than this vertically are separate levels (spiral turns, bridges)
-- With Smooth Climbing Bends, joints where flat pieces would meet with a step over this are filled with wedges instead
Tuning.SMOOTH_STEP = 0.02
-- most strips a piece laid as triangles is cut into across the road (see roadSurface; fewer at larger Max Bends)
Tuning.MAX_STRIPS = 8
-- pieces climbing more than this (rise over run) are on an incline: where they overlap at a bend they take turns in
-- height only where their surfaces lie within a Level Step of each other (further apart they cross at a slant)
Tuning.FLAT_GRADE = 0.01
-- a line crossing the fold of a piece laid as two triangles bends with it where it would sit further off it than this
Tuning.FOLD_GAP = 0.03
-- emergency lane surfaces sit just above the highest road piece (3 levels) and below the markings
Tuning.SHOULDER_TOP = 0.06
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
}
local BARRIER_TYPES = { "Concrete", "Guardrail", "Custom" }
-- a guardrail's rails (see barrierTemplate): one W-beam, a deeper thrie-beam, two beams one over the other, three
-- cables, or a square tube
local GUARDRAIL_STYLES = { "W-Beam", "Thrie-Beam", "Double Rail", "Cable", "Box Beam" }
-- a two-way road's median (see MedianType), and where a median barrier stands on it (see MedianBarrierPosition)
local MEDIAN_TYPES = { "None", "Painted", "Raised", "Grass", "Open", "Turn Lane" }
local MEDIAN_BARRIER_POSITIONS = { "Sides", "Center" }
local BARRIER_FITS = { "Stretch", "Tile" }
local BARRIER_MATERIALS = {
	"Concrete", "Metal", "DiamondPlate", "CorrodedMetal", "Brick", "Granite", "Slate", "Wood", "WoodPlanks",
	"SmoothPlastic", "Plastic",
}
local SHOULDER_LOOKS = { "Same As Road", "Custom" }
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
local MESH_COLLISIONS = { "Invisible Parts", "Mesh" }

-- (a store copy: whatever in the settings needs an upload, as a local copy saves them, is off: kinds set to Generated
-- Mesh are Part, and Bike Lanes In Texture, whose symbols need an image made, is off)
local function noUploads(set: any)
	if CLOUD_PLUGIN then
		for k, v in set do
			if v == "Generated Mesh" then
				set[k] = "Part"
			end
		end
		set.BikeLanesInTexture = false
	end
end
local STOP_LINE_MODES = { "All Approaches", "Minor Road", "None" }
local CROSSWALK_MODES = { "Where Sidewalks", "Always", "Never" }
local CROSSWALK_STYLES = { "Zebra", "Lines" }
-- how placed points show: a bar across the road as wide as it (its footprint before it's built), or a sphere
local POINT_MARKERS = { "Road Width", "Sphere" }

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
	CornerFill = true,
	MiterLimit = 50,
	RoadShadows = false,
	TwoWay = true,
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
	PlatformAs = "Part",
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
	-- a guardrail: its style (see GUARDRAIL_STYLES), how deep each rail is (0: by style, from the Barrier Height, the
	-- top rail's top), the look of its rails and of its posts, a post every Post Spacing studs (0: none)
	GuardrailStyle = "W-Beam",
	RailHeight = 0,
	RailMaterial = "Metal",
	RailColor = { 150, 152, 158 },
	PostMaterial = "Metal",
	PostColor = { 150, 152, 158 },
	PostSpacing = 10,
	MedianWidth = 6,
	-- a two-way road's median: "None" (just the center line), "Painted" (two lines Median Width apart), "Raised" /
	-- "Grass" (an island between them), "Open" (nothing between them: no road there, terrain shows through), "Turn Lane"
	-- (a two-way left-turn lane); a Median Barrier stands in any but that
	MedianType = "None",
	MedianMaterial = "Concrete",
	MedianColor = { 170, 170, 165 },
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
	-- across the mouths of roads joining it, and across a junction it crosses. Bike Lane Position: "Next To Traffic"
	-- (beside the edge line) or "Next To Sidewalk" (past an emergency lane on that side, at the road's edge, with a line
	-- of its own between the two). Bike Lanes In Texture: with texture markings, its paint, lines and symbols painted into
	-- the marking texture (the symbols a second one) instead of built from parts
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
	BikeLanePosition = "Next To Traffic",
	BikeLanesInTexture = false,
	PointMarker = "Road Width",
	-- every road built keeps its points as numbered parts (see SavedPoints), and a road's folder of them selected, Build
	-- Road From Selection rebuilds that road through them; off, points are only kept with Save Road Points, and any
	-- selected points build a new road
	KeepRoadPoints = false,
	-- after building, each road's plain parts of one look are merged into a few unions (see Materials.unionModel): every
	-- kind of piece's, whatever each is set to (off, only those of the kinds set to "Union": see RoadAs)
	UnionParts = false,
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
	CrosswalkWidth = 8,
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
	-- island), Entry Arrow Dot: in the left-most lane, a dot standing for the island beside its left turn's arrow (Lane
	-- Use, Fish-Hook)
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
	-- (which defaults the tuning above was stored under: see readRoad)
	TuningVersion = 3,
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

-- (any: a table this size, read everywhere, would cost the type checker more than it allows for the whole script)
local S: any = table.clone(DEFAULTS)
do
	local saved = plugin:GetSetting(SETTINGS_KEY)
	if type(saved) == "table" then
		for k, v in saved do
			if DEFAULTS[k] ~= nil and type(v) == type(DEFAULTS[k]) then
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
		noUploads(S)
	end
end

-- Puts the Advanced Settings in force: the constants above take them (a road builds with its own, see withSettings).
local function applyTuning()
	Tuning.MARK_H = math.max(S.MarkThickness, 0.01)
	Tuning.MARK_TOP = math.clamp(S.MarkLift, 0.001, Tuning.MARK_H - 0.005)
	Tuning.MARK_SINK = Tuning.MARK_TOP / 8
	Tuning.SHOULDER_TOP = math.max(S.ShoulderLift, 0.001)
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

local function save()
	plugin:SetSetting(SETTINGS_KEY, S)
	applyTuning()
end

local function toColor(t: any): any
	return Color3.fromRGB(t[1], t[2], t[3])
end

-- Long work gives Studio a frame now and then (a build rebuilding many roads can take seconds), so Studio never stops
-- it as a script running too long: between roads, every setting as the panel has it, and between generated meshes.
local breathe: () -> ()
do
	local last = os.clock()
	function breathe()
		if task and os.clock() - last > 1 then
			task.wait()
			last = os.clock()
		end
	end
end

return {
	ChangeHistoryService = ChangeHistoryService,
	CollectionService = CollectionService,
	Selection = Selection,
	AssetService = AssetService,
	InsertService = InsertService,
	VERSION = VERSION,
	VERSION_NAME = VERSION_NAME,
	ICON = ICON,
	POINTS_FOLDER = POINTS_FOLDER,
	ROADS_FOLDER = ROADS_FOLDER,
	LIFT_ATTRIBUTE = LIFT_ATTRIBUTE,
	MAX_PART = MAX_PART,
	ROT_X = ROT_X,
	MATERIALS = MATERIALS,
	MARK_MATERIALS = MARK_MATERIALS,
	CENTER_STYLES = CENTER_STYLES,
	LANE_STYLES = LANE_STYLES,
	MARKING_STYLES = MARKING_STYLES,
	AXES = AXES,
	COLLISIONS = COLLISIONS,
	STYLES = STYLES,
	TEMPLATES_FOLDER = TEMPLATES_FOLDER,
	TEMPLATE_TAGS = TEMPLATE_TAGS,
	BARRIER_TYPES = BARRIER_TYPES,
	GUARDRAIL_STYLES = GUARDRAIL_STYLES,
	MEDIAN_TYPES = MEDIAN_TYPES,
	MEDIAN_BARRIER_POSITIONS = MEDIAN_BARRIER_POSITIONS,
	BARRIER_FITS = BARRIER_FITS,
	BARRIER_MATERIALS = BARRIER_MATERIALS,
	SHOULDER_LOOKS = SHOULDER_LOOKS,
	CLOUD_PLUGIN = CLOUD_PLUGIN,
	PIECE_CLASSES = PIECE_CLASSES,
	MESH_COLLISIONS = MESH_COLLISIONS,
	noUploads = noUploads,
	STOP_LINE_MODES = STOP_LINE_MODES,
	CROSSWALK_MODES = CROSSWALK_MODES,
	CROSSWALK_STYLES = CROSSWALK_STYLES,
	POINT_MARKERS = POINT_MARKERS,
	DEFAULTS = DEFAULTS,
	DETAIL_PRESETS = DETAIL_PRESETS,
	S = S,
	applyTuning = applyTuning,
	save = save,
	toColor = toColor,
	breathe = breathe,
	Tuning = Tuning,
}
