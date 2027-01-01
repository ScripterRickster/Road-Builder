--[[
	Examples: Parts of the panel built apart from it (the PanelParts table): example templates, barriers and bridges,
	notes, and Insert Example Roads.
]]

local Config = require(script.Parent.Config)
local Mirror = require(script.Parent.Mirror)
local RingPaving = require(script.Parent.RingPaving)
local Templates = require(script.Parent.Templates)
local RoadData = require(script.Parent.RoadData)
local RoadJoins = require(script.Parent.RoadJoins)
local Connections = require(script.Parent.Connections)
local AddOnBuild = require(script.Parent.AddOnBuild)
local Driveways = require(script.Parent.Driveways)
local Street = require(script.Parent.Street)
local Traffic = require(script.Parent.Traffic)

local Selection = Config.Selection
local TEMPLATES_FOLDER = Config.TEMPLATES_FOLDER
local DEFAULTS = Config.DEFAULTS
local S = Config.S
local toColor = Config.toColor
local Ring = RingPaving.Ring
local ASPHALT = Templates.ASPHALT
local WHITE = Templates.WHITE
local YELLOW = Templates.YELLOW
local PAVING = Templates.PAVING
local CURB = Templates.CURB
local STEEL = Templates.STEEL
local GRASS = Templates.GRASS
local presetPart = Templates.presetPart
local record = Templates.record
local HttpService = RoadData.HttpService
local settingsSnapshot = RoadData.settingsSnapshot
local storedRoads = RoadData.storedRoads
local roadJoins = RoadJoins.roadJoins
local Connect = Connections.Connect
local Tuning = Config.Tuning

--------------------------------------------------------------------------------
-- Example models
--------------------------------------------------------------------------------

-- Parts of the panel built apart from buildPanel (which is at the type checker's budget, and the script at its limit
-- of 200 locals), each given what it needs of the panel: here the example models its Insert Example buttons put in the
-- Workspace (where the tests build with them too), and the tutorial (UI, below).
local PanelParts: any = {}

-- A part of an example's guide (in folder guide): anchored, nothing touching it or casting a shadow, neon orange.
function PanelParts.guidePart(guide: any, name: string, size: any, cf: any, class: string?): any
	local p = Instance.new(class or "Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(255, 150, 0)
	p.Size = size
	p.CFrame = cf
	p.Parent = guide
	return p
end

-- A label in guide: text on a dark board height studs over point `from` (a thin line joining them), facing the camera,
-- drawn over the model and sized in studs (so it shrinks with distance, like the model), scale times the usual. A title
-- is bolder and wider, with no line.
function PanelParts.label(guide: any, text: string, from: any, height: number, title: boolean?, scale: number?)
	local k = scale or 1
	local width = (if title then 16 else 9) * k
	local tall = (math.ceil(#text / (if title then 44 else 28)) * (if title then 0.85 else 0.7) + 0.4) * k
	if not title then
		PanelParts.guidePart(guide, "Leader", Vector3.new(0.12 * k, height, 0.12 * k),
			CFrame.new(from + Vector3.new(0, height / 2, 0)))
	end
	local anchor = PanelParts.guidePart(guide, "Label", Vector3.one * 0.2, CFrame.new(from + Vector3.new(0, height + tall / 2, 0)))
	anchor.Transparency = 1
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(width, tall)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 400 * k
	local board = Instance.new("TextLabel")
	board.Size = UDim2.fromScale(1, 1)
	board.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	board.BackgroundTransparency = 0.15
	board.BorderSizePixel = 0
	board.TextColor3 = if title then Color3.fromRGB(255, 190, 90) else Color3.new(1, 1, 1)
	board.Font = if title then Enum.Font.SourceSansBold else Enum.Font.SourceSans
	board.TextScaled = true
	board.TextWrapped = true
	board.Text = text
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0.03, 0), UDim.new(0.03, 0)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0.08, 0), UDim.new(0.08, 0)
	pad.Parent = board
	board.Parent = gui
	gui.Parent = anchor
end

-- An arrow in guide lying level from tail to tip: a shaft, and a head of two wedges back to back along its middle.
function PanelParts.arrow(guide: any, tail: any, tip: any)
	local frame = CFrame.lookAt(tail, tip)
	local length, head, wide, thick = (tip - tail).Magnitude, 2.5, 2.4, 0.3
	PanelParts.guidePart(guide, "Arrow", Vector3.new(0.4, thick, length - head), frame * CFrame.new(0, 0, -(length - head) / 2))
	for _, side in { -1, 1 } do
		PanelParts.guidePart(guide, "Arrow", Vector3.new(thick, wide / 2, head),
			frame * CFrame.new(side * wide / 4, 0, -(length - head / 2)) * CFrame.Angles(0, 0, -side * math.pi / 2), "WedgePart")
	end
end

-- An example road template (Insert Example Road Template), kind "Street", "Divided Road" or "Highway": a working
-- template (Model Template) showing what each kind of part does, labelled. Its labels, arrow and pivot ball are in a
-- Guide folder that roads leave out (RoadMode = Ignore). As in the presets, the path runs along -Z through its pivot, on
-- the road's surface at its middle; each is 20 studs long.
function PanelParts.exampleTemplate(kind: string?): any
	local which = kind or "Street"
	local model = Instance.new("Model")
	model.Name = "Example " .. which .. " Template"
	local guide = Instance.new("Folder")
	guide.Name = "Guide"
	guide:SetAttribute("RoadMode", "Ignore")
	local label = PanelParts.label
	local function mark(name: string, x: number, len: number, color: any)
		local p = presetPart(model, name, Vector3.new(0.5, Tuning.MARK_H, len), CFrame.new(x, Tuning.MARK_TOP - Tuning.MARK_H / 2, 0), "SmoothPlastic",
			color)
		p.CanCollide, p.CanQuery, p.CastShadow = S.MarkingsCollide == true, S.MarkingsCollide == true, false
	end
	-- (a block from x0 to x1 across, bottom to top, the whole length)
	local function slab(name: string, x0: number, x1: number, bottom: number, top: number, material: string, color: any)
		local p = presetPart(model, name, Vector3.new(x1 - x0, top - bottom, 20), CFrame.new((x0 + x1) / 2, (top + bottom) / 2, 0),
			material, color)
		-- (a surface on the ground: its shadow would land under itself)
		p.CastShadow = top > 0
	end
	-- (where the arrow runs, the path's way, and the pivot's label stands, in the stack of labels over the middle)
	local arrowX, pivotAt = -5, 10.2
	if which == "Divided Road" then
		for _, side in { -1, 1 } do
			slab("Road", if side > 0 then 4 else -28, if side > 0 then 28 else -4, -1, 0, "Asphalt", ASPHALT)
			slab("Curb", if side > 0 then 3.5 else -4, if side > 0 then 4 else -3.5, -1, 0.6, "Concrete", CURB)
			slab("Sidewalk", if side > 0 then 28 else -34, if side > 0 then 34 else -28, -1, 0.6, "Pavement", PAVING)
			mark("EdgeLine", side * 27, 20, WHITE)
			mark("InnerLine", side * 4.75, 20, YELLOW)
			mark("LaneDash", side * 16, 8, WHITE)
		end
		slab("Median", -3.5, 3.5, -1, 0.6, "Grass", GRASS)
		local tree = Instance.new("Model")
		tree.Name = "Tree"
		tree:SetAttribute("RoadSpacing", 40)
		presetPart(tree, "Trunk", Vector3.new(6, 0.8, 0.8), CFrame.new(0, 3.6, 5) * CFrame.Angles(0, 0, math.pi / 2), "Wood",
			{ 105, 80, 55 }, Enum.PartType.Cylinder)
		presetPart(tree, "Leaves", Vector3.one * 6, CFrame.new(0, 8.6, 5), "Grass", { 75, 130, 60 }, Enum.PartType.Ball)
		tree.WorldPivot = CFrame.new(0, 0.6, 5)
		tree.Parent = model
		arrowX, pivotAt = -16, 15.4
		label(guide, "Two roads, one each way of the median: a Road part each side, each the whole length (20 studs), "
			.. "so stretched, as are the lines and sidewalks", Vector3.new(-16, 0, 6), 2)
		label(guide, "Lane dashes: shorter than the template, so they repeat, every template length (20 studs)",
			Vector3.new(16, Tuning.MARK_TOP, -4), 2)
		label(guide, "Median: grass between two curbs, raised: blocks the whole length, so stretched", Vector3.new(0, 0.6, -7), 6)
		label(guide, "Tree: a nested Model, so it repeats: every 40 studs, from its RoadSpacing attribute",
			Vector3.new(0, 11.6, 5), 0.6)
	elseif which == "Highway" then
		for _, side in { -1, 1 } do
			slab("Road", if side > 0 then 0.75 else -36, if side > 0 then 36 else -0.75, -1, 0, "Asphalt", ASPHALT)
			slab("Guardrail", if side > 0 then 34.65 else -35, if side > 0 then 35 else -34.65, 1.6, 2.4, "Metal", { 150, 152, 158 })
			local post = presetPart(model, "Post", Vector3.new(0.45, 2.75, 0.45), CFrame.new(side * 35.225, 0.875, 0), "Metal", STEEL)
			post:SetAttribute("RoadSpacing", 10)
			mark("InnerLine", side * 3.25, 20, YELLOW)
			mark("LaneDash", side * 15.5, 8, WHITE)
			mark("EdgeLine", side * 27.75, 20, WHITE)
		end
		slab("Barrier", -0.75, 0.75, -1, 2.6, "Concrete", PAVING)
		arrowX = -21
		label(guide, "Lanes: the Road part each side spans the whole length (20 studs), so it's stretched; the shoulder "
			.. "is the road past the edge line", Vector3.new(-31, 0, 6), 2)
		label(guide, "Lane dashes: shorter, so they repeat, every template length (20 studs); the other lines stretch",
			Vector3.new(15.5, Tuning.MARK_TOP, -4), 2)
		label(guide, "Median barrier: a concrete block the whole length, so stretched", Vector3.new(0, 2.6, -6), 3.3)
		label(guide, "Guardrail: the rail spans the whole length, so it's stretched; its posts repeat every 10 studs (their "
			.. "RoadSpacing attribute)", Vector3.new(35, 2.4, 5), 3.6)
	else
		slab("Road", -12, 12, -1, 0, "Asphalt", ASPHALT)
		for _, side in { -1, 1 } do
			mark("EdgeLine", side * 11, 20, WHITE)
			slab("Sidewalk", if side > 0 then 12 else -18, if side > 0 then 18 else -12, -1, 0.6, "Pavement", PAVING)
		end
		mark("CenterDash", 0, 8, YELLOW)
		local lamp = Instance.new("Model")
		lamp.Name = "StreetLamp"
		lamp:SetAttribute("RoadSpacing", 60)
		presetPart(lamp, "Pole", Vector3.new(16, 0.8, 0.8), CFrame.new(16.5, 8.6, 0) * CFrame.Angles(0, 0, math.pi / 2), "Metal",
			STEEL, Enum.PartType.Cylinder)
		presetPart(lamp, "Arm", Vector3.new(7, 0.4, 0.4), CFrame.new(13, 16.2, 0), "Metal", STEEL).CanCollide = false
		presetPart(lamp, "Lamp", Vector3.new(2.2, 0.4, 1.2), CFrame.new(9.9, 15.8, 0), "Neon", { 255, 236, 190 }).CanCollide =
			false
		lamp.WorldPivot = CFrame.new(16.5, 0.6, 0)
		lamp.Parent = model
		label(guide, "Road, edge lines and sidewalks: each spans the whole length (20 studs), so it's stretched along the "
			.. "road, one part per bend", Vector3.new(-10, 0, 7), 5.8)
		label(guide, "Center dash: shorter than the template, so it repeats, every template length (20 studs)",
			Vector3.new(0, Tuning.MARK_TOP, -4), 2)
		label(guide, "Street lamp: a nested Model, so it repeats: every 60 studs, from its RoadSpacing attribute",
			Vector3.new(16.5, 16.6, 0), 4.8)
	end
	-- (the pivot, its label stacked over the middle, then the title over it)
	PanelParts.guidePart(guide, "Pivot", Vector3.one * 1.2, CFrame.new(), "Part").Shape = Enum.PartType.Ball
	PanelParts.arrow(guide, Vector3.new(arrowX, 0.4, 7), Vector3.new(arrowX, 0.4, -15))
	label(guide, "PIVOT: the path runs through here, where this line starts (the road's middle, at its surface), along "
		.. "the arrow (the pivot's front, -Z)", Vector3.zero, pivotAt)
	label(guide, "EXAMPLE TEMPLATE: " .. string.upper(which) .. "\nTo build with it: select it, press Use Selected As Custom Template (Road "
		.. "> Size And Surface). To make your own, edit a copy. This Guide folder has RoadMode = Ignore: roads leave it out (Stretch, Tile or Repeat set how a "
		.. "part is used).", Vector3.zero, pivotAt + 4.5, true)
	guide.Parent = model
	model.WorldPivot = CFrame.new()
	return model
end

-- The example custom barrier (Insert Example Barrier): a working barrier showing what each kind of part does,
-- labelled; its guide (labels, arrow, the road beside it) in a folder the barrier leaves out (RoadMode = Ignore). It
-- runs along its pivot's front (-Z) and stands on its bottom; its left side (-X) faces the road.
function PanelParts.exampleBarrier(): any
	local model = Instance.new("Model")
	model.Name = "Example Barrier"
	local RAIL, WOOD = { 150, 152, 158 }, { 105, 80, 55 }
	presetPart(model, "Rail", Vector3.new(0.3, 0.6, 12), CFrame.new(-0.3, 2.4, 0), "Metal", RAIL)
	presetPart(model, "Rail", Vector3.new(0.3, 0.5, 12), CFrame.new(-0.3, 1.2, 0), "Metal", RAIL)
	presetPart(model, "Post", Vector3.new(0.6, 3, 0.6), CFrame.new(0.15, 1.5, 0), "Wood", WOOD)
	local reflector = presetPart(model, "Reflector", Vector3.new(0.1, 0.3, 0.6), CFrame.new(-0.5, 2.4, -3), "Neon",
		{ 255, 170, 0 })
	reflector.CanCollide = false
	reflector:SetAttribute("RoadSpacing", 36)

	local guide = Instance.new("Folder")
	guide.Name = "Guide"
	guide:SetAttribute("RoadMode", "Ignore")
	local label = PanelParts.label
	local road = PanelParts.guidePart(guide, "RoadSide", Vector3.new(8, 0.2, 12), CFrame.new(-3.55, -0.1, 0))
	road.Material, road.Color, road.Transparency = Enum.Material.SmoothPlastic, toColor(ASPHALT), 0.5
	PanelParts.arrow(guide, Vector3.new(-4, 0.25, 5), Vector3.new(-4, 0.25, -9))
	-- (stacked, each at a height of its own)
	label(guide, "EXAMPLE BARRIER\nTo build with it: select it, press Use Selected As Custom Barrier (Road > Barriers), turn on "
		.. "an edge or median barrier. It stands on its lowest point. To make your own, edit a copy. This Guide folder has "
		.. "RoadMode = Ignore: the barrier leaves it out.", Vector3.zero, 15, true)
	label(guide, "ROAD SIDE: the road is on its left, looking along the arrow (turn the model round to face the other way)",
		Vector3.new(-6, 0, 3), 1)
	label(guide, "Rails: they span its whole length (12 studs), so they're stretched along each straight run (or tiled: "
		.. "Custom Barrier Fit)", Vector3.new(-0.3, 2.7, 4.5), 2)
	label(guide, "Reflector: shorter, so it repeats, but every 36 studs: its RoadSpacing attribute",
		Vector3.new(-0.55, 2.55, -3), 6.6)
	label(guide, "Post: shorter than the barrier, so it repeats, every barrier length (12 studs)",
		Vector3.new(0.15, 3, 0), 9.2)
	guide.Parent = model
	model.WorldPivot = CFrame.new()
	return model
end

-- The example custom bridge (Insert Example Bridge Template): a working bridge template for a 24-stud road showing
-- what each part does, labelled; its guide (labels, arrow, the road) in a folder bridges leave out (RoadMode = Ignore).
-- As a road template's, its pivot is on the road's surface at its middle, the road running along its front (-Z): its
-- Span is swept along the bridge, its Pier stands every Pier Spacing, its Abutment at each end.
function PanelParts.exampleBridge(): any
	local model = Instance.new("Model")
	model.Name = "Example Bridge Template"
	local STEEL_BLUE, STONE, LAMP = { 70, 90, 110 }, { 170, 165, 155 }, { 255, 236, 190 }
	local span = Instance.new("Model")
	span.Name = "Span"
	for _, side in { -1, 1 } do
		presetPart(span, "Girder", Vector3.new(1.5, 4, 16), CFrame.new(side * 12.75, -1, 0), "Metal", STEEL_BLUE)
		presetPart(span, "Rail", Vector3.new(0.6, 0.6, 16), CFrame.new(side * 12.75, 3.3, 0), "Metal", STEEL_BLUE)
		local post = presetPart(span, "Post", Vector3.new(0.5, 2.3, 0.5), CFrame.new(side * 12.75, 2.15, 0), "Metal", STEEL_BLUE)
		post:SetAttribute("RoadSpacing", 8)
	end
	presetPart(span, "Underdeck", Vector3.new(20, 2.1, 16), CFrame.new(0, -1.95, 0), "Concrete", STONE)
	local lamp = Instance.new("Model")
	lamp.Name = "StreetLamp"
	lamp:SetAttribute("RoadSpacing", 48)
	presetPart(lamp, "Pole", Vector3.new(10, 0.5, 0.5), CFrame.new(12.75, 8.6, 0) * CFrame.Angles(0, 0, math.pi / 2), "Metal",
		STEEL, Enum.PartType.Cylinder)
	presetPart(lamp, "Arm", Vector3.new(3, 0.3, 0.3), CFrame.new(11.4, 13.4, 0), "Metal", STEEL).CanCollide = false
	presetPart(lamp, "Lamp", Vector3.new(1.6, 0.4, 0.8), CFrame.new(10.1, 13.1, 0), "Neon", LAMP).CanCollide = false
	lamp.WorldPivot = CFrame.new(12.75, 3.6, 0)
	lamp.Parent = span
	span.Parent = model
	local pier = Instance.new("Model")
	pier.Name = "Pier"
	presetPart(pier, "Cap", Vector3.new(22, 2, 5), CFrame.new(0, -4, 0), "Concrete", STONE)
	presetPart(pier, "Column", Vector3.new(4, 20, 4), CFrame.new(0, -15, 0), "Concrete", STONE)
	pier.Parent = model
	local abutment = Instance.new("Model")
	abutment.Name = "Abutment"
	presetPart(abutment, "Abutment", Vector3.new(28, 8.1, 6), CFrame.new(0, -4.95, 1), "Concrete", STONE)
	abutment.Parent = model

	local guide = Instance.new("Folder")
	guide.Name = "Guide"
	guide:SetAttribute("RoadMode", "Ignore")
	local label = PanelParts.label
	local road = PanelParts.guidePart(guide, "Road", Vector3.new(24, 0.2, 16), CFrame.new(0, -0.1, 0))
	road.Material, road.Color, road.Transparency = Enum.Material.SmoothPlastic, toColor(ASPHALT), 0.5
	PanelParts.guidePart(guide, "Pivot", Vector3.one * 1.2, CFrame.new(), "Part").Shape = Enum.PartType.Ball
	PanelParts.arrow(guide, Vector3.new(-5, 0.3, 7), Vector3.new(-5, 0.3, -14))
	label(guide, "EXAMPLE BRIDGE TEMPLATE\nTo build with it: select it, press Use Selected As Custom Bridge (Bridges page), "
		.. "then build a bridge (Build: Bridge). Made for a 24-stud road: to make your own, edit a copy. This Guide folder "
		.. "has RoadMode = Ignore: bridges leave it out.", Vector3.zero, 22, true)
	label(guide, "PIVOT: on the road's surface at its middle; the road runs along the arrow (the pivot's front, -Z)",
		Vector3.zero, 17.5)
	label(guide, "SPAN: swept along the bridge. Girders, rails, the underdeck: its whole length (16 studs), so stretched "
		.. "along each straight run; posts repeat every 8 studs (RoadSpacing), the lamp (a nested Model) every 48",
		Vector3.new(12.75, 3.6, 4), 5.5)
	label(guide, "PIER: stands every Pier Spacing (Bridges page); the column reaches its lowest point, so it's stretched "
		.. "down to the ground, the cap stays under the deck", Vector3.new(0, -25, 0), 4)
	label(guide, "ABUTMENT: at each end of the bridge (turned round at the far end), stretched down to the ground. A Tower "
		.. "(optional) would stand at each end of the Main Span", Vector3.new(0, -1, 4), 9)
	guide.Parent = model
	model.WorldPivot = CFrame.new()
	return model
end

-- The example custom tunnel (Insert Example Tunnel Template): a working tunnel template for a 24-stud road showing what
-- each part does, labelled; its guide (labels, arrow, the road) in a folder tunnels leave out (RoadMode = Ignore). As a
-- road template's, its pivot is on the road's surface at its middle, the road running along its front (-Z): its
-- Section is swept along the tunnel, its Portal stands at each end (behind the pivot: out of the tunnel).
function PanelParts.exampleTunnel(): any
	local model = Instance.new("Model")
	model.Name = "Example Tunnel Template"
	local CONCRETE, TILE, LAMP, BRICK = { 165, 165, 160 }, { 228, 224, 212 }, { 255, 236, 190 }, { 150, 85, 65 }
	local section = Instance.new("Model")
	section.Name = "Section"
	for _, side in { -1, 1 } do
		presetPart(section, "TunnelWall", Vector3.new(2, 20, 16), CFrame.new(side * 15, 8, 0), "Concrete", CONCRETE)
		presetPart(section, "TunnelTile", Vector3.new(0.2, 7, 16), CFrame.new(side * 13.9, 4, 0), "SmoothPlastic", TILE)
		presetPart(section, "TunnelFloor", Vector3.new(2, 2, 16), CFrame.new(side * 13, -0.5, 0), "Concrete", CONCRETE)
	end
	presetPart(section, "TunnelRoof", Vector3.new(32, 2, 16), CFrame.new(0, 19, 0), "Concrete", CONCRETE)
	local light = presetPart(section, "TunnelLight", Vector3.new(1.2, 0.3, 3), CFrame.new(0, 17.85, 0), "Neon", LAMP)
	light.CanCollide = false
	light:SetAttribute("RoadSpacing", 16)
	section.Parent = model
	local portal = Instance.new("Model")
	portal.Name = "Portal"
	for _, side in { -1, 1 } do
		presetPart(portal, "TunnelPortal", Vector3.new(6, 26, 2), CFrame.new(side * 17, 11, 1), "Brick", BRICK)
	end
	presetPart(portal, "TunnelPortal", Vector3.new(28, 6, 2), CFrame.new(0, 21, 1), "Brick", BRICK)
	portal.Parent = model

	local guide = Instance.new("Folder")
	guide.Name = "Guide"
	guide:SetAttribute("RoadMode", "Ignore")
	local label = PanelParts.label
	local road = PanelParts.guidePart(guide, "Road", Vector3.new(24, 0.2, 16), CFrame.new(0, -0.1, 0))
	road.Material, road.Color, road.Transparency = Enum.Material.SmoothPlastic, toColor(ASPHALT), 0.5
	PanelParts.guidePart(guide, "Pivot", Vector3.one * 1.2, CFrame.new(), "Part").Shape = Enum.PartType.Ball
	PanelParts.arrow(guide, Vector3.new(-5, 0.3, 7), Vector3.new(-5, 0.3, -14))
	label(guide, "EXAMPLE TUNNEL TEMPLATE\nTo build with it: select it, press Use Selected As Custom Tunnel (Tunnels page), "
		.. "then build a tunnel (Build: Tunnel). Made for a 24-stud road: to make your own, edit a copy. This Guide folder "
		.. "has RoadMode = Ignore: tunnels leave it out.", Vector3.new(0, 20, 0), 12, true)
	label(guide, "PIVOT: on the road's surface at its middle; the road runs along the arrow (the pivot's front, -Z)",
		Vector3.zero, 17.5)
	label(guide, "SECTION: swept along the tunnel. Walls, tiles, kerbs, the roof: its whole length (16 studs), so "
		.. "stretched along each straight run; the light repeats every 16 studs (RoadSpacing)", Vector3.new(15, 18, 0), 8)
	label(guide, "PORTAL: at each end of the tunnel, behind the pivot (out of the tunnel), turned round at the far end",
		Vector3.new(-17, 24, 1), 6)
	guide.Parent = model
	model.WorldPivot = CFrame.new()
	return model
end

-- Puts an example (kind "Road": a road template, which: its kind, see exampleTemplate; "Barrier": the barrier;
-- "Bridge": the bridge template; "Tunnel": the tunnel template) in Workspace > RoadTemplates at the camera's focus,
-- selected, as one undo step; returns what to say about it.
function PanelParts.insert(kind: string, which: string?): string
	local model = if kind == "Barrier"
		then PanelParts.exampleBarrier()
		elseif kind == "Bridge" then PanelParts.exampleBridge()
		elseif kind == "Tunnel" then PanelParts.exampleTunnel()
		else PanelParts.exampleTemplate(which)
	local camera = workspace.CurrentCamera
	local at = if camera then camera.Focus.Position else Vector3.zero
	record("Insert " .. model.Name, function()
		local folder = workspace:FindFirstChild(TEMPLATES_FOLDER)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = TEMPLATES_FOLDER
			folder.Parent = workspace
		end
		model:PivotTo(CFrame.new(at))
		model.Parent = folder
		require(script.Parent.Marks).hider(false)
	end)
	Selection:Set({ model })
	return string.format("Inserted '%s' in Workspace > %s (selected): its labels say what each part does. ", model.Name,
		TEMPLATES_FOLDER) .. if kind == "Barrier"
		then "To build with it, press Use Selected As Custom Barrier and turn on an edge or median barrier; to make your "
			.. "own, edit a copy."
		elseif kind == "Bridge" then "To build with it, press Use Selected As Custom Bridge and build a bridge (Build: "
			.. "Bridge); to make your own, edit a copy."
		elseif kind == "Tunnel" then "To build with it, press Use Selected As Custom Tunnel and build a tunnel (Build: "
			.. "Tunnel); to make your own, edit a copy."
		else "To build roads with it, press Use Selected As Custom Template; to make your own, edit a copy."
end

-- The Sidewalks tab's settings for Detailed sidewalks (see sidewalkTemplate), made with ui's field makers
-- (choiceField, numberField, toggleField, colorField, note).
function PanelParts.sidewalkFields(ui: any)
	ui.choiceField("Sidewalk Style", "SidewalkStyle", { "Basic", "Detailed" })
	ui.numberField("Curb Rounding (studs)", "CurbRounding", 0, 5)
	ui.numberField("Joints Every (studs, 0 = none)", "SidewalkJoints", 0, 500)
	ui.toggleField("Corner Ramps", "CornerRamps")
	ui.choiceField("Tactile Paving", "TactilePaving", { "Textured", "Domes", "None" })
	ui.colorField("Tactile Paving Color", "TactileColor")
	ui.note(
		"Sidewalk Style: Basic (a plain slab and curb, the fewest parts: the default) or Detailed: the curb's top edge on "
			.. "the road side rounded (Curb Rounding: two parts more per straight run), grooves (joints) across the slab "
			.. "every Joints Every studs along each straight run (a part more per joint), and a ramp down to the road at "
			.. "each end of a crosswalk, or in the middle of an intersection corner's curb return where no crosswalk "
			.. "reaches it (Corner Ramps: about five parts each), the sidewalk "
			.. "either side sloping smoothly down into it and level behind it, with a tactile warning "
			.. "pad on its foot for people with canes: Textured (one bumpy plate), Domes (rows of raised bumps on one, a "
			.. "part each) or None.",
		"Basic (the fewest parts) or Detailed: rounded curbs, joints and ramps at crosswalks."
	)
end

-- What the status says after a road point is placed (point `index`): where it landed (snap, see Connect.snap; recs: the
-- stored roads) and what the road built through it will do there.
function PanelParts.snapNote(snap: any, index: number, recs: any): string
	if snap and snap.half then
		return string.format("Point %d is on the %s half of a two-way road's %s: this one-way road carries its lanes on "
			.. "from there (or, as its last point, into them), running the way they do, its lines meeting theirs.", index,
			if snap.half > 0 then "right" else "left", if snap.at == "start" then "start" else "end")
	elseif snap and snap.at and S.Style == "Model Template" then
		return string.format("Point %d is on the %s of a road built with the same template: the new road carries it on from "
			.. "there (or, as its last point, runs into it) as part of it: one road, seamless, the fewest parts.", index,
			if snap.at == "start" then "start" else "end")
	elseif snap and snap.at then
		return string.format("Point %d is on the %s of a road: the new road carries on from it there (or, as its last point, "
			.. "runs into it). Built with the same settings it becomes part of that road (seamless, the fewest parts); "
			.. "otherwise the two are joined end to end.", index, if snap.at == "start" then "start" else "end")
	elseif snap then
		-- (roads with settings set make intersections: Generated ones with part markings, and template roads)
		local function joins(set: any): boolean
			return set.AutoIntersections ~= false
				and (set.Style == "Model Template" or (set.MarkingStyle or DEFAULTS.MarkingStyle) == "Parts")
		end
		return string.format("Point %d is on a road (snapped onto its middle)%s", index,
			if joins(S) and joins(recs[snap.id].settings)
				then ": the new road meets it at an intersection (a T where it ends on it)."
				else ". Turn on Auto Intersections (for both roads; a Generated road needs part markings) to join them there.")
	end
	return "Placed point " .. index .. "."
end

-- Added turn lanes as they came out at an approach (see the Turn Lanes section): why there's only so much room for them
-- (note: junctionApproaches' bayNote, or majorBays' note; note.run: how far the road runs before the intersection as they
-- need it, note.toEnd: that's as far as it goes); or, given how long they came out and their taper (studs along per stud
-- wider), what was shortened to fit.
function PanelParts.bayNote(note: any, length: number?, ratio: number?): string
	local room = if note.toEnd
		then string.format("the road only runs %.0f studs before the intersection (that's as far as it goes)", note.run)
		else string.format("there are only %.0f studs of level road (without sharp bends) before the intersection", note.run)
	if not length then
		return room
	end
	return string.format(" Shortened to fit: %s, so %s.%s", room,
		if length < S.TurnLength - 0.5
			then string.format("they're %.0f studs long (not %g), tapering over %.1f studs per stud wider", length,
				S.TurnLength, ratio or 1)
			else string.format("they taper more steeply, over %.1f studs per stud wider", ratio or 1),
		if note.toEnd then " Lengthen the road there for longer ones." else "")
end

-- The way into an intersection along road id (ctx: its context) just ahead of centerline distance s: where it stops at
-- the other road (its own way in), or each side of where the other stops at it, within 250 studs and both roads' widths
-- (wide roads' corners lie that much further out from where they meet). Returns { ap, dir,
-- as } (see roadJoins: as = the approach's road, the one stopping or the one carrying on; where a road meets itself, the
-- pass carrying on has its own) and its turn lanes' key (the junction's key on the road, and "+" / "-": the way along
-- it), or nil.
function PanelParts.approach(id: string, recs: any, ctxOf: any, ctx: any, s: number): (any, string?)
	local best, bestD = nil, math.huge
	local joins = roadJoins(id, recs, ctxOf, {})
	for _, ap in joins.cuts do
		local d = (ap.cut - s) * ap.dirIn
		if d > -4 and d < bestD then
			best, bestD = { ap = ap, dir = ap.dirIn, as = ap.minor }, d
		end
	end
	for _, ap in joins.mouths do
		local d = ap.sJ + (ap.major.off or 0) - s
		if ctx.hp.closed then
			d = (d + ctx.hp.total / 2) % ctx.hp.total - ctx.hp.total / 2
		end
		if math.abs(d) < bestD then
			best, bestD = { ap = ap, dir = if d >= 0 then 1 else -1, as = ap.major }, math.abs(d)
		end
	end
	local jKey = best and best.ap.j.keys and best.ap.j.keys[best.as.rec.id]
	if not best or not jKey or bestD > 250 + best.ap.major.W + best.ap.minor.W then
		return nil, nil
	end
	return best, jKey .. (if best.dir > 0 then "+" else "-")
end

-- The example roads (Insert Example Roads, Build tab): real roads, built as the panel builds them, each with settings
-- of its own (the defaults, changed as its sign says), laid out round the camera's focus (past the roads already there,
-- if any are, so none joins them): a divided highway with barriers and emergency lanes; a one-way frontage road beside
-- it, with a bike lane, an exit ramp from the highway onto it and an entrance ramp back on; two side streets off it (T
-- intersections), and a cross street meeting one at an intersection (a left turn lane on the way in) and the other at
-- a roundabout, past that a driveway; a speed hump, a raised crosswalk, manholes, storm drains and, at its end, a cul-de-sac on the
-- first of them; traffic lights where the second meets the frontage road, for people and bikes too, a stop sign where the first does, a speed
-- limit sign and a speed reminder beside it; a tram line along the cross street, round the roundabout, with a stop; a bus stop by the frontage
-- road; a bus route round the four streets, with a stop of its own; a third street off the frontage road that's closed to AI cars, and the
-- highway busy; and a railway over both side streets, a level crossing on each, with overhead wires, a station and a siding that branches off it
-- by a switch.
-- (Nothing drives: that takes a traffic script, see TrafficTab.)
-- Labels (Workspace > Example Road Signs) say what made each. All one undo step. ui: the panel's build and contextsFor, and addOns
-- (AddOnBuild's). Returns what to say about it.
function PanelParts.exampleRoads(ui: any): string
	-- (Drive On: Left: all of it the mirror image, see Mirror: laid out mirrored, the sides things are on swapped to
	-- stay as mirrored, the turn lane a right turn)
	local lhd = S.DriveOn == "Left"
	local L, R = if lhd then "Right" else "Left", if lhd then "Left" else "Right"
	local function look(changes: any): any
		local s = {}
		for k, v in DEFAULTS do
			s[k] = if type(v) == "table" then table.clone(v) else v
		end
		for k, v in changes do
			s[k] = v
		end
		if lhd then
			s = Mirror.swapped(s)
			s.DriveOn = "Left"
		end
		return s
	end
	local highway = look({ Width = 74, LanesPerDirection = 2, MedianBarrier = true, MedianBarrierPosition = "Center",
		LeftBarrier = true, RightBarrier = true, LeftShoulder = true, RightShoulder = true })
	-- (on the frontage road's side the ramps join, an emergency lane and a barrier as on the highway: a ramp takes on
	-- those of the side it leaves, so each end meets the same)
	local frontage = look({ Width = 41, TwoWay = false, LanesPerDirection = 2, RightSidewalk = true, RightBikeLane = true, LeftShoulder = true,
		LeftBarrier = true })
	local street = look({ Width = 26, LeftSidewalk = true, RightSidewalk = true })
	-- (laid out over x -600..850, z 0..765 from o; if a road built already reaches in there, past them all along x)
	local camera = workspace.CurrentCamera
	local o = (if camera then camera.Focus.Position else Vector3.zero) - Vector3.new(125, 0, 260)
	local lo, hi = -700, 950
	local maxX, clash = -math.huge, false
	local function inside(p: any, w: number): boolean
		return p.X + w > o.X + lo and p.X - w < o.X + hi and p.Z + w > o.Z - 100 and p.Z - w < o.Z + 860
	end
	local there = {}
	for _, list in { storedRoads(), RoadData.storedTracks() } do
		for _, rec in list do
			table.insert(there, rec)
		end
	end
	for _, rec in there do
		local w = (tonumber(rec.settings.Width) or DEFAULTS.Width) / 2 + 60
		local pts = rec.points
		for i, p in pts do
			maxX = math.max(maxX, p.X + w)
			local nxt = pts[i + 1] or (if rec.settings.Closed or rec.roundabout then pts[1] else nil)
			local n = if nxt then math.max(1, math.ceil((nxt - p).Magnitude / 20)) else 0
			for k = 0, n do
				clash = clash or inside(if nxt then p:Lerp(nxt, k / n) else p, w)
			end
		end
	end
	if clash then
		o = Vector3.new(maxX + 100 - lo, o.Y, o.Z)
	end
	local function at(x: number, z: number): any
		return o + Vector3.new(if lhd then lo + hi - x else x, 0, z)
	end
	local ids: any = {}
	require(script.Parent.Walks).recorded(record, "Insert Example Roads", function()
		local function road(name: string, points: { any }, set: any, ramp: any?)
			ids[name] = HttpService:GenerateGUID(false)
			ui.build(points, { id = ids[name], settings = set }, ramp)
		end
		road("highway", { at(-600, 0), at(850, 0) }, highway)
		road("frontage", { at(-600, 160), at(850, 160) }, frontage)
		road("cross", { at(-100, 360), at(420, 360) }, street)
		road("west", { at(60, 160), at(60, 725) },
			look({ Width = 26, LeftSidewalk = true, RightSidewalk = true, Manholes = true, StormDrains = true }))
		road("east", { at(220, 160), at(220, 680) }, street)
		-- the roundabout where the cross street and the east street cross, as big as they need (as Place Roundabouts)
		local recs = storedRoads()
		Connect.resolve(recs)
		local ring = Ring.settings(street)
		ring.RoundaboutRadius = Ring.fit(at(220, 360), ring, recs, ui.contextsFor(recs))
		ui.build(Ring.points(at(220, 360), ring), { id = HttpService:GenerateGUID(false), settings = ring }, nil, nil, recs, nil, ring)
		-- an exit from the highway's edge to the frontage road's, and an entrance back on
		-- (each end coming in nearly along the road it joins, as real ramps do)
		road("exit", { at(-330, 39), at(-295, 41), at(-245, 55), at(-185, 104), at(-135, 135), at(-100, 140) }, highway,
			{ lanes = 1, taper = 50, laneLength = 60, start = ids.highway, finish = ids.frontage })
		road("entrance", { at(420, 140), at(455, 138), at(505, 124), at(565, 75), at(615, 43), at(650, 39) }, highway,
			{ lanes = 1, taper = 50, laneLength = 60, start = ids.frontage, finish = ids.highway })
		-- (for AI cars, as the AI Cars tab gives it to the selected roads)
		road("closed", { at(600, 160), at(600, 300) }, street)
		Traffic.give(ui.addOns, { ids.closed }, { closed = true })
		Traffic.give(ui.addOns, { ids.highway }, { busy = 200 })
		-- a left turn lane on the west street's way north into the cross street (as Pick Approach and Apply; a right turn
		-- where traffic keeps left)
		recs = storedRoads()
		Connect.resolve(recs)
		local ctxOf = ui.contextsFor(recs)
		local west, ctx = recs[ids.west], ctxOf(ids.west)
		local _, key = PanelParts.approach(ids.west, recs, ctxOf, ctx, ctx.hp.project(at(60, 320)).s)
		if key then
			ui.build(west.points, { id = ids.west, model = west.model, settings = west.settings,
				turns = { [key] = { left = if lhd then 0 else 1, right = if lhd then 1 else 0, arrows = true, length = 60,
					style = "Added Lanes" } } })
		end
		-- a driveway through the east street's sidewalk (as Place Driveways), on a little way behind it
		recs = storedRoads()
		Connect.resolve(recs)
		local east, eastCtx = recs[ids.east], ui.contextsFor(recs)(ids.east)
		local from, to = eastCtx.hp.project(at(236, 452)), eastCtx.hp.project(at(236, 468))
		ui.build(east.points, { id = ids.east, model = east.model, settings = east.settings, driveways = {
			Driveways.new(eastCtx, from.s, to.s, if from.lateral >= 0 then 1 else -1, look({ DrivewayLength = 8 })),
		} })

		-- a speed hump, a raised crosswalk and a cul-de-sac on the west street (as placed on the Street Features tab)
		recs = storedRoads()
		Connect.resolve(recs)
		west, ctx = recs[ids.west], ui.contextsFor(recs)(ids.west)
		local placed = {}
		for _, one in { { "Speed Bump", 425 }, { "Crosswalk", 505 }, { "Cul-De-Sac", 725 } } do
			table.insert(placed, Street.new(ctx, one[1], ctx.hp.project(at(60, one[2])).s, 1, look({ BumpStyle = "Speed Hump" })))
		end
		placed[3].e = "finish"
		ui.build(west.points, { id = ids.west, model = west.model, settings = west.settings, street = placed })

		-- the railway over both streets, its crossings with signs, lights, gates and stop lines (the rest of their settings the
		-- defaults, in the style of the side traffic keeps to)
		local function track(points: { any }, changes: any)
			changes.CrossingStyle = if lhd then "United Kingdom" else "United States"
			ui.build(points, {
				id = HttpService:GenerateGUID(false), settings = Config.RAIL.forTrack(look(changes)),
			}, nil, nil, nil, nil, nil, nil, nil, true)
		end
		track({ at(-190, 590), at(480, 590) }, {
			TrackCount = 2, CrossingSigns = true, CrossingLights = true, CrossingGates = true, CrossingStopLines = true,
			CrossingTactile = true, OverheadWires = true,
		})
		-- (a siding off the nearer of its tracks, a buffer stop at its end)
		track({ at(-5, 597), at(-80, 614), at(-160, 660) }, { BufferStops = "Steel Frame", BufferEnds = "Finish", TrackSwitchGear = "Lever Stand" })
		AddOnBuild.stop(ui.addOns, "Station", at(355, 590), nil, look({ StationName = "Example Station", StationLength = 100 }))
		-- the tram line, a stop on it, and a bus stop
		AddOnBuild.tram(ui.addOns, { at(-98, 360), at(418, 360) }, nil, nil, nil, look({ TramWires = "Span Wires" }))
		AddOnBuild.stop(ui.addOns, "Tram Stop", at(-42, 360), nil, look({ TramStopName = "Cross Street" }))
		AddOnBuild.stop(ui.addOns, "Bus Stop", at(-350, 184), nil, look({ BusStopName = "Frontage Road", BusStopMarking = "Box And Words" }))
		-- a bus route, kept as New Route on the AI Cars tab keeps one: up the west street, a place on it the first stop, along the frontage
		-- road, down the east street, a bus stop there the second, and back round the roundabout and along the cross street
		local east2 = AddOnBuild.stop(ui.addOns, "Bus Stop", at(204, 250), nil, look({ BusStopName = "East Street" }))
		local first = at(66, 250)
		local routes: any = workspace:FindFirstChild("TrafficRoutes") or Instance.new("Folder")
		local name, count = "Example Bus", 1
		while routes:FindFirstChild(name) do
			count += 1
			name = "Example Bus " .. count
		end
		local route: any = Instance.new("Configuration")
		route.Name = name
		local stops = { { x = first.X, y = first.Y, z = first.Z, lookX = 0, lookZ = -1 }, { id = east2.id } } :: { any }
		for k, v in { Vehicles = 1, Model = "", Dwell = 8, Loop = true, Stops = HttpService:JSONEncode(stops) } :: { [string]: any } do
			route:SetAttribute(k, v)
		end
		route.Parent = routes
		routes.Name = "TrafficRoutes"
		routes:SetAttribute("RoadBuilderRoutes", 1)
		routes.Parent = workspace
		-- traffic lights where the east street ends on the frontage road, a stop sign where the west one does, and two signs beside that road
		AddOnBuild.light(ui.addOns, at(220, 160), nil, look({ LightsWalk = true, LightsBike = true }))
		AddOnBuild.signs(ui.addOns, "Stop Sign", at(60, 160), false, look({}))
		AddOnBuild.sign(ui.addOns, "Speed Limit Sign", at(-250, 183), nil, look({}))
		AddOnBuild.sign(ui.addOns, "Speed Reminder Sign", at(-60, 183), nil, look({}))

		local signs = Instance.new("Folder")
		signs.Name = "Example Road Signs"
		local function sign(text: string, x: number, z: number, height: number)
			PanelParts.label(signs, text, at(x, z), height, false, 3)
		end
		PanelParts.label(signs, "ROAD BUILDER EXAMPLES\nEvery road here is a real one, built with settings of its own: the "
			.. "labels say what made each. Select any part of one and press Use Selected Road's Settings (Build page) to build "
			.. "roads like it. Ctrl+Z takes them all away." .. (if lhd
				then "\nTraffic keeps left here (Drive On: Left, Road > Size And Surface): the same roads, mirrored."
				else ""), at(125, 260), 55, true, 4)
		sign("DIVIDED HIGHWAY: Width 74, Lanes Per Direction 2 (Road > Size And Surface, Road > Markings); Median Barrier, Left and Right Edge "
			.. "Barrier (Road > Barriers); Left and Right Emergency Lane (Road > Emergency Lanes). A BUSY ROAD: twice as many AI cars, Traffic Amount 200 "
			.. "(Traffic > AI Cars)", -450, 0, 12)
		sign("ONE-WAY FRONTAGE ROAD: Two-Way off, 2 lanes (Road > Markings); on the ramps' side a " .. L .. " Emergency Lane "
			.. "and " .. L .. " Edge Barrier (Road > Emergency Lanes, Road > Barriers); " .. R .. " Bike Lane (Road > Bike Lanes) and " .. R
			.. " Sidewalk (Road > Sidewalks). A ramp can join either side of a road", -450, 160, 8)
		sign("EXIT RAMP: Build: Highway Ramp (Build page), 1 lane, Taper 50, Lane 60 (Junctions > Ramps). It starts at the highway's "
			.. "edge and finishes at the frontage road's: a ramp joins a road at each end", -215, 85, 10)
		sign("ENTRANCE RAMP: from the frontage road back onto the highway, its lane merging over the Taper Length", 530, 85, 10)
		sign("AI TRAFFIC: to see cars drive on all of these, press Make Traffic Nodes On All Roads and Add Traffic Script (Traffic > AI Traffic"
			.. "), then Play. How they drive is under Traffic > AI Cars", 330, 85, 16)
		sign("CLOSED ROAD: no AI cars drive in here. Select the road, then press Close Selected Roads (Traffic > AI Cars); Open Selected Roads lets "
			.. "them in again", 600, 240, 12)
		sign("BUS ROUTE: New Route (Traffic > AI Cars), a click on each stop (a bus stop, or a road), then Finish Route. This one goes round these four "
			.. "streets, with two stops. A bus drives it once there's a traffic script", 140, 250, 14)
		sign("T INTERSECTION: a street ending on another road joins it, with crosswalks where there are sidewalks "
			.. "(Junctions > Intersections: Auto Intersections)", 60, 205, 8)
		sign(string.upper(L) .. " TURN LANE: Pick Approach (Junctions > Turn Lanes), click the road before the intersection, "
			.. L .. " Turn Lanes 1, Turn Lane Style: Added Lanes, then Apply", 60, 290, 10)
		sign("INTERSECTION: streets crossing join by themselves, with stop lines and crosswalks (Junctions > Intersections)", 60, 360,
			24)
		sign("ROUNDABOUT: Build: Roundabout (Build page), placed where the two streets cross: they join it, and it's made big "
			.. "enough for them (Junctions > Roundabouts)", 220, 360, 30)
		sign("TWO-WAY STREET: Width 26, 1 lane each way, Left and Right Sidewalk (Road > Sidewalks)", 60, 470, 10)
		sign("SPEED HUMP: Place Speed Bumps (Road > Street Features), then click the road; Bump Style: Speed Hump", 60, 425, 14)
		sign("RAISED CROSSWALK: Place Crosswalks (Road > Street Features), then click the road; Raised on. MANHOLES AND STORM DRAINS: Manholes "
			.. "Along Roads and Storm Drains Along Roads on, as it was built", 60, 505, 14)
		sign("CUL-DE-SAC: Place Cul-De-Sacs (Road > Street Features), then click near the road's end", 60, 725, 16)
		sign("DRIVEWAY: Place Driveways (Road > Driveways), then click the sidewalk where it starts (point A) and where it ends (point B); "
			.. "Length Past The Sidewalk 8", 244, 480, 12)
		sign("RAILWAY AND LEVEL CROSSINGS: Build: Railway (Build page), Tracks 2 (Rail > Rails), straight over both streets: they "
			.. "rise to the rails by themselves. Turned on there (Rail > Level Crossings): Warning Signs, Flashing Lights, Gates, "
			.. "Crossing Stop Lines, Tactile Paving; and Overhead Wires (Rail > Wires / Signals)", 140, 590, 30)
		sign("SWITCH: a railway started on another's side branches off it there (Track Switches, Rail > Rails); a Buffer Stop at its "
			.. "end (Rail > Wires / Signals)", -90, 618, 12)
		sign("STATION: Build: Station (Build page), one click on the track. Its platforms, shelters and name are under Rail > Stations / Stops",
			355, 590, 34)
		sign("TRAM LINE: Build: Tram Line (Build page), a click at each end of this street: two tracks in its lanes, round the "
			.. "roundabout as traffic goes; Span Wires (Rail > Trams)", 340, 360, 26)
		sign("TRAM STOP: Build: Tram Stop, one click on the street (Rail > Stations / Stops)", -42, 382, 18)
		sign("BUS STOP: Build: Bus Stop, one click on this side of the road; Bus Stop Marking: Box And Words (Rail > Stations / Stops)",
			-350, 190, 16)
		sign("TRAFFIC LIGHTS: Place Traffic Lights (Lights > Traffic Lights), then click the intersection; Pedestrian Signals on, and Bike Signals, as "
			.. "the one-way road has a bike lane. They change by themselves when you press Play", 254, 196, 28)
		sign("STOP SIGN: Put Signs At An Intersection (Lights > Road Signs), then click it; Signs For An Intersection: Stop Signs On Side Roads", 92,
			190, 16)
		sign("SPEED LIMIT SIGN: Place Signs (Lights > Road Signs), then click the side of the road; Sign: Speed Limit Sign", -250, 186, 16)
		sign("SPEED REMINDER: Sign: Speed Reminder Sign (Lights > Road Signs). It shows how fast whoever comes along goes, once you press Play", -60,
			186, 16)
		signs.Parent = workspace
	end)
	return "Built the example roads round the camera's focus"
		.. (if clash then " (past the roads already there, so they join none of them)" else "")
		.. ": a divided highway with an exit and an entrance ramp to a one-way frontage road with a bike lane, T intersections, an "
		.. "intersection with a " .. string.lower(L) .. " turn lane, a roundabout, a driveway, a speed hump, a raised crosswalk, a "
		.. "cul-de-sac, traffic lights, road signs, a tram line and a railway over two level crossings, with a station, a switch, and tram and "
		.. "bus stops, and for AI cars a bus route, a busy road and a closed one" .. (if lhd
			then ", traffic keeping left"
			else "")
		.. ". Labels (Workspace > Example Road Signs) say what made each; "
		.. "select any part of a road and press Use Selected Road's Settings to build like it. Ctrl+Z takes them all away."
end

return {
	PanelParts = PanelParts,
}
