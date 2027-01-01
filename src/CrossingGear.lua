--[[
	CrossingGear: What stands and lies at a level crossing besides its paving (see Crossings), each only where its track's
	settings (or that crossing's own) ask for it: warning signs, flashing lights and gates beside the road, in the look of
	Crossing Style; stop lines, markings on the way up to it, a yellow box to keep clear and tactile paving on the sidewalks;
	and the script working its lights and gates (see CrossingScript). All of it is the road's: it stands for the side the
	road's traffic keeps to, in a Model of its own named LevelCrossing in the road's.

	What stands beside the road is built in a frame of its own: x in toward the road's middle, y up from its surface, z on the
	way its traffic goes, so whatever that traffic reads faces -z. A gate (Gate) turns about its Hinge (its primary part):
	its Arm, a Model pivoting there too, turned about the hinge's own z by nothing where it's lowered and by RAISED up where
	it's raised, times Side (-1 where it was built mirrored: see Mirror). The sign and lights at the crossing, the sign on the way
	up to it and the gates can be models of your own (see OwnGear).
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local CrossingScript = require(script.Parent.CrossingScript)
local Crossings = require(script.Parent.Crossings)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Driveways = require(script.Parent.Driveways)
local Emit = require(script.Parent.Emit)
local Lanes = require(script.Parent.Lanes)
local Mirror = require(script.Parent.Mirror)
local OwnGear = require(script.Parent.OwnGear)
local OwnModels = require(script.Parent.OwnModels)
local RoadContext = require(script.Parent.RoadContext)
local RoadData = require(script.Parent.RoadData)
local Sources = require(script.Parent.Sources)
local Stands = require(script.Parent.Stands)

local S = Config.S
local DEFAULTS = Config.DEFAULTS
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local Tuning = Config.Tuning
local emitStrip = Emit.emitStrip
local partBase = Sources.partBase
local shoulderSpan = Lanes.shoulderSpan
local edgeLineAt = Lanes.edgeLineAt
local withSettings = RoadData.withSettings
local surfaceHeight = RoadContext.surfaceHeight

local CrossingGear: any = {}

-- how far up a raised arm turns, in degrees; how far before the gates, along the road, a warning sign on the way up to them
-- stands, and the least it may; how far before the stop line the markings on the way up to it end
local RAISED, AHEAD, LEAST_AHEAD, MARKS_AHEAD = 86, 60, 25, 14
CrossingGear.RAISED = RAISED

local WHITE, RED, BLACK, YELLOW = { 238, 238, 235 }, { 196, 30, 36 }, { 26, 26, 28 }, { 245, 196, 28 }
local STEEL, GREY, PALE, CONCRETE = { 150, 153, 156 }, { 92, 95, 98 }, { 205, 207, 205 }, { 165, 163, 157 }
local PLASTIC, METAL, NEON = Enum.Material.SmoothPlastic, Enum.Material.Metal, Enum.Material.Neon
-- (a lamp's color, dark and lit)
local LAMPS = { Red = { { 74, 14, 17 }, { 255, 45, 40 } }, Amber = { { 92, 58, 12 }, { 255, 170, 30 } } }
CrossingGear.LAMPS = LAMPS

-- (a cylinder's own length runs along its x: stood up, and turned to face along z)
local STANDING, FACING = CFrame.Angles(0, 0, math.pi / 2), CFrame.Angles(0, math.pi / 2, 0)
local function roll(degrees: number): any
	return CFrame.Angles(0, 0, math.rad(degrees))
end

-- Parts put into parent in the space of `frame`: block, rod (a cylinder standing d across), disc (one facing along z),
-- each at x, y, z (their middle); triangle (upright, facing along z, w wide at its foot and h high from there); lamp (kind:
-- Red or Amber, phase: which of two lamps flashing in turn it is, 0 for one that lights first alone).
local function kit(parent: any, frame: any): any
	local K: any = { made = 0, parent = parent, frame = frame }
	local function put(name: string, shape: any?, x: number, y: number, z: number, size: any, turn: any?, color: any, material: any?): any
		local p: any = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanTouch = false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.CFrame = frame * CFrame.new(x, y, z) * (turn or CFrame.identity)
		p.Color = toColor(color)
		p.Material = material or PLASTIC
		p.Parent = K.parent
		K.made += 1
		return p
	end
	function K.block(name: string, x: number, y: number, z: number, w: number, h: number, d: number, color: any, material: any?, turn: any?): any
		return put(name, nil, x, y, z, Vector3.new(w, h, d), turn, color, material)
	end
	function K.rod(name: string, x: number, y: number, z: number, d: number, h: number, color: any, material: any?): any
		return put(name, Enum.PartType.Cylinder, x, y, z, Vector3.new(h, d, d), STANDING, color, material)
	end
	function K.disc(name: string, x: number, y: number, z: number, d: number, thick: number, color: any, material: any?): any
		return put(name, Enum.PartType.Cylinder, x, y, z, Vector3.new(thick, d, d), FACING, color, material)
	end
	-- (along the arm: a round one)
	function K.tube(name: string, x: number, y: number, z: number, d: number, long: number, color: any, material: any?): any
		return put(name, Enum.PartType.Cylinder, x, y, z, Vector3.new(long, d, d), nil, color, material)
	end
	function K.triangle(name: string, x: number, y: number, z: number, w: number, h: number, thick: number, color: any)
		for _, e in { -1, 1 } do
			local p: any = Instance.new("WedgePart")
			p.Name = name
			p.Anchored = true
			p.CanTouch = false
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			p.Size = Vector3.new(thick, h, w / 2)
			-- (its high side, +z, at the middle; its slope down out to that side)
			local zAxis = Vector3.new(-e, 0, 0)
			p.CFrame = frame * CFrame.fromMatrix(Vector3.new(x + e * w / 4, y + h / 2, z), Vector3.yAxis:Cross(zAxis), Vector3.yAxis, zAxis)
			p.Color = toColor(color)
			p.Material = PLASTIC
			p.Parent = K.parent
			K.made += 1
		end
	end
	function K.lamp(kind: string, x: number, y: number, z: number, d: number, phase: number, lit: boolean, name: string?): any
		local p = K.disc(name or "SignalLamp", x, y, z, d, 0.2, LAMPS[kind][if lit then 2 else 1], if lit then NEON else PLASTIC)
		p:SetAttribute("Lamp", kind)
		p:SetAttribute("Phase", phase)
		p.CanCollide = false
		return p
	end
	return K
end

CrossingGear.kit = kit

-- Text across the front of block p, as big as fits a little in from its edges. second (optional): another word, on the other half of it: each in the middle of its own half,
-- `clear` studs or more from p's middle (where another board crosses in front of it), both `high` studs high (a line of it).
local PIXELS = 50
local function lettering(p: any, text: string, color: any, second: string?, clear: number?, high: number?)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Text"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PIXELS
	gui.LightInfluence = 1
	local function put(word: string): any
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.SourceSansBold
		label.TextColor3 = toColor(color)
		label.Text = word
		label.Parent = gui
		return label
	end
	if second and clear and high then
		local half = 0.5 - clear / p.Size.X
		for i, word in { text, second } do
			local label = put(word)
			label.Size = UDim2.fromScale(half, 1)
			label.Position = UDim2.fromScale(if i == 1 then 0 else 1 - half, 0)
			label.TextSize = math.floor(high * PIXELS)
		end
	else
		local label = put(text)
		label.Size, label.Position = UDim2.fromScale(0.92, 0.92), UDim2.fromScale(0.04, 0.04)
		label.TextScaled = true
	end
	gui.Parent = p
end

CrossingGear.lettering = lettering

-- The four looks. Each: cross(K, x, tracks): the sign at the crossing, on the post at x; lights(K, x, lit): its flashing
-- lights there; ahead(K): the warning sign on the way up to it, on its own post; post: the post's color, how high it stands and
-- how thick (bands: striped, and in what); stand(K): what a gate turns on; hinge: where it does; arm: { its colors, how
-- high and thick it is, how long each band is, round (a pole), lamps along it, weight (how far back it's balanced) }.
local STYLES: any = {}

STYLES["United States"] = {
	post = { color = STEEL, high = 12.5, thick = 0.5 },
	cross = function(K: any, x: number, tracks: number)
		-- (a crossbuck: RAILROAD CROSSING, no letter of it where its boards cross, the one over the other; and how many tracks where
		-- there's more than one)
		local wide = 0.86
		for i, arm in { { 45, "RAIL", "ROAD", -0.42 }, { -45, "CROSS", "ING", -0.33 } } do
			local p = K.block("CrossingSign", x, 11, arm[4], 4.9, wide, 0.08, WHITE, PLASTIC, roll(arm[1]))
			lettering(p, arm[2], BLACK, arm[3], wide / 2, 0.73)
			p:SetAttribute("Arm", i)
		end
		if tracks > 1 then
			lettering(K.block("CrossingSign", x, 8.68, -0.36, 2.3, 0.75, 0.08, WHITE), tracks .. " TRACKS", BLACK)
		end
	end,
	lights = function(K: any, x: number, lit: boolean)
		K.block("SignalBar", x, 7.1, -0.3, 2.6, 0.22, 0.22, GREY, METAL)
		for i, e in { -1, 1 } do
			K.disc("SignalBoard", x + e * 1.35, 7.1, -0.42, 2.1, 0.08, BLACK)
			K.disc("SignalHood", x + e * 1.35, 7.1, -0.62, 1.36, 0.4, BLACK)
			K.lamp("Red", x + e * 1.35, 7.1, -0.75, 1.14, i, lit)
		end
		K.disc("Bell", x, 12.75, 0, 0.8, 0.5, STEEL, METAL)
	end,
	ahead = function(K: any)
		K.disc("WarningSign", 0, 7.4, -0.25, 3.3, 0.08, BLACK)
		K.disc("WarningSign", 0, 7.4, -0.3, 3.05, 0.08, YELLOW)
		for _, turn in { 45, -45 } do
			K.block("WarningSign", 0, 7.4, if turn > 0 then -0.36 else -0.37, 3, 0.3, 0.06, BLACK, PLASTIC, roll(turn))
		end
		for _, e in { -1, 1 } do
			lettering(K.block("WarningSign", e * 0.95, 7.4, -0.36, 0.7, 0.95, 0.05, YELLOW), "R", BLACK)
		end
	end,
	stand = function(K: any)
		K.rod("GatePost", 0, 1.6, 0, 0.6, 3.2, STEEL, METAL)
		K.block("GateMachine", 0, 3.6, 0, 1.1, 1.6, 1, STEEL, METAL)
	end,
	hinge = Vector3.new(0, 3.7, -0.72),
	arm = { WHITE, RED, high = 0.42, thick = 0.22, band = 1.6, lamps = 3, weight = 1.7 },
}

-- (a St Andrew's cross lying wide, edged in red: Britain's and most of Europe's)
local function andrews(K: any, x: number, y: number)
	for i, turn in { 32, -32 } do
		local z = -0.36 - 0.12 * (i - 1)
		K.block("CrossingSign", x, y, z, 5, 0.86, 0.06, RED, PLASTIC, roll(turn))
		K.block("CrossingSign", x, y, z - 0.04, 4.7, 0.5, 0.06, WHITE, PLASTIC, roll(turn))
	end
end
-- (a red-edged triangle, a gate drawn on it)
local function triangle(K: any)
	K.triangle("WarningSign", 0, 6, -0.25, 3.9, 3.38, 0.08, RED)
	K.triangle("WarningSign", 0, 6.3, -0.3, 2.86, 2.48, 0.08, WHITE)
	for i = -1, 1 do
		K.block("WarningSign", i * 0.55, 6.98, -0.37, 0.16, 0.95, 0.05, BLACK)
	end
	for _, y in { 6.75, 7.2 } do
		K.block("WarningSign", 0, y, -0.38, 1.4, 0.15, 0.05, BLACK)
	end
end

STYLES["United Kingdom"] = {
	post = { color = PALE, high = 10.6, thick = 0.45 },
	cross = function(K: any, x: number)
		andrews(K, x, 10)
	end,
	lights = function(K: any, x: number, lit: boolean)
		-- (two red lamps over an amber one, on a white-edged board)
		K.block("SignalBoard", x, 6.9, -0.3, 3.9, 3.3, 0.1, WHITE)
		K.block("SignalBoard", x, 6.9, -0.36, 3.6, 3, 0.1, BLACK)
		for i, l in { { -0.95, 7.55, "Red" }, { 0.95, 7.55, "Red" }, { 0, 6.15, "Amber" } } do
			K.disc("SignalHood", x + l[1], l[2], -0.5, 1.3, 0.3, BLACK)
			K.lamp(l[3], x + l[1], l[2], -0.58, 1.1, if i == 3 then 0 else i, lit and i < 3)
		end
	end,
	ahead = triangle,
	stand = function(K: any)
		K.block("GateMachine", 0, 2.1, 0, 1.5, 4.2, 1.5, PALE, METAL)
		K.block("GateMachine", 0, 4.27, 0, 1.6, 0.14, 1.6, GREY, METAL)
	end,
	hinge = Vector3.new(0, 3.55, -0.98),
	arm = { WHITE, RED, high = 0.55, thick = 0.3, band = 2, lamps = 2, weight = 1.3 },
}

STYLES.Europe = {
	post = { color = STEEL, high = 10.4, thick = 0.42 },
	cross = function(K: any, x: number)
		andrews(K, x, 9.8)
	end,
	lights = function(K: any, x: number, lit: boolean)
		K.block("SignalBoard", x, 7.1, -0.3, 3.7, 1.9, 0.1, WHITE)
		K.block("SignalBoard", x, 7.1, -0.36, 3.4, 1.6, 0.1, BLACK)
		for i, e in { -1, 1 } do
			K.disc("SignalHood", x + e * 0.85, 7.1, -0.5, 1.3, 0.3, BLACK)
			K.lamp("Red", x + e * 0.85, 7.1, -0.58, 1.1, i, lit)
		end
	end,
	ahead = triangle,
	stand = function(K: any)
		K.block("GateMachine", 0, 2, 0, 1.3, 4, 1.1, PALE, METAL)
		K.block("GateMachine", 0, 3.1, 0, 1.34, 0.5, 1.14, RED)
	end,
	hinge = Vector3.new(0, 3.5, -0.76),
	arm = { WHITE, RED, high = 0.38, thick = 0.38, band = 2.2, round = true, lamps = 0, weight = 1.6 },
}

STYLES.Japan = {
	post = { color = YELLOW, high = 11, thick = 0.5, bands = BLACK },
	cross = function(K: any, x: number)
		for i, turn in { 45, -45 } do
			local z = -0.38 - 0.1 * (i - 1)
			K.block("CrossingSign", x, 9.9, z, 4.6, 0.62, 0.08, YELLOW, PLASTIC, roll(turn))
			for _, at in { -1.72, -0.62, 0.62, 1.72 } do
				local t = math.rad(turn)
				K.block("CrossingSign", x + at * math.cos(t), 9.9 + at * math.sin(t), z - 0.01, 0.58, 0.64, 0.1, BLACK, PLASTIC, roll(turn))
			end
		end
	end,
	lights = function(K: any, x: number, lit: boolean)
		K.block("SignalBar", x, 7.2, -0.3, 2.6, 0.2, 0.2, BLACK, METAL)
		for i, e in { -1, 1 } do
			K.disc("SignalBoard", x + e * 1.25, 7.2, -0.4, 2, 0.08, BLACK)
			K.disc("SignalHood", x + e * 1.25, 7.2, -0.58, 1.3, 0.36, BLACK)
			K.lamp("Red", x + e * 1.25, 7.2, -0.7, 1.1, i, lit)
		end
		K.block("Bell", x, 11.25, 0, 0.9, 0.5, 0.9, GREY, METAL)
	end,
	ahead = function(K: any)
		-- (a yellow diamond, a train's front drawn on it)
		K.block("WarningSign", 0, 7.4, -0.25, 2.9, 2.9, 0.08, BLACK, PLASTIC, roll(45))
		K.block("WarningSign", 0, 7.4, -0.3, 2.65, 2.65, 0.08, YELLOW, PLASTIC, roll(45))
		K.block("WarningSign", 0, 7.55, -0.36, 1.3, 1.3, 0.06, BLACK)
		K.block("WarningSign", 0, 7.8, -0.4, 0.95, 0.42, 0.05, YELLOW)
		K.block("WarningSign", 0, 6.76, -0.36, 1.6, 0.14, 0.06, BLACK)
	end,
	stand = function(K: any)
		K.block("GateMachine", 0, 1.9, 0, 1.2, 3.8, 1.1, YELLOW, METAL)
		for _, y in { 0.75, 1.65 } do
			K.block("GateMachine", 0, y, 0, 1.23, 0.42, 1.13, BLACK, METAL)
		end
	end,
	hinge = Vector3.new(0, 3.35, -0.76),
	arm = { YELLOW, BLACK, high = 0.34, thick = 0.34, band = 1.6, round = true, lamps = 0, weight = 1.5 },
}
CrossingGear.STYLES = STYLES

-- A gate into parent, turning on its stand in `frame`, its arm reaching `length` in over the road: standing lowered or raised,
-- its own lamps lit or dark. Returns its part count.
local function gate(parent: any, frame: any, style: any, length: number, lowered: boolean): number
	local model = Instance.new("Model")
	model.Name = "Gate"
	local K = kit(model, frame)
	style.stand(K)
	local at = style.hinge
	local hinge = K.block("Hinge", at.X, at.Y, at.Z, 0.3, 0.3, 0.3, GREY, METAL)
	model.PrimaryPart = hinge
	model:SetAttribute("Side", if Mirror.active then -1 else 1)
	model:SetAttribute("Raised", RAISED)
	local arm = Instance.new("Model")
	arm.Name = "Arm"
	local pivot = hinge.CFrame * roll(if lowered then 0 else RAISED)
	local A, look = kit(arm, pivot), style.arm
	local function bar(name: string, x0: number, x1: number, more: number, color: any): any
		if look.round then
			return A.tube(name, (x0 + x1) / 2, 0, 0, look.high + more, x1 - x0, color)
		end
		return A.block(name, (x0 + x1) / 2, 0, 0, x1 - x0, look.high + more, look.thick + more, color)
	end
	-- (one bar in its first color, bands in its second round it, the last at its tip)
	bar("GateArm", 0.2, length, 0, look[1])
	local count = math.max(math.floor((length - 1) / (2 * look.band)), 1)
	local step = (length - 1) / count
	for i = 1, count do
		local x1 = 1 + i * step
		bar("GateArm", x1 - step / 2, x1 + (if i == count then 0.01 else 0), 0.03, look[2])
	end
	for i = 1, look.lamps do
		local x = length * (if look.lamps == 1 then 1 else 0.35 + 0.63 * (i - 1) / (look.lamps - 1))
		local lamp = A.block("SignalLamp", x, look.high / 2 + 0.16, 0, 0.32, 0.32, 0.32, LAMPS.Red[if lowered then 2 else 1],
			if lowered then NEON else PLASTIC)
		lamp:SetAttribute("Lamp", "Red")
		lamp:SetAttribute("Phase", (i - 1) % 2 + 1)
		lamp.CanCollide = false
	end
	if look.weight > 0 then
		A.block("GateWeight", -look.weight / 2, 0, 0, look.weight, 0.26, 0.2, GREY, METAL)
		A.block("GateWeight", -look.weight, 0, 0, 0.85, 0.85, 0.5, GREY, METAL)
	end
	arm.WorldPivot = pivot
	arm.Parent = model
	model.Parent = parent
	return K.made + A.made
end
CrossingGear.gate = gate

-- How far back the road is its own from where the gear of crossing c stands, for its traffic coming the way `w` says (see Crossings.ways).
local function roomFor(c: any, w: any): number
	return (if w.dir > 0 then c.s - c.lo else c.hi - c.s) - math.abs(w.gear - w.s) - 1
end
-- How far out from the road's edge, past where a gate stands, a crossing's sign does (own: the model of your own it is): clear of a gate's
-- arm standing up by it.
local function signOut(own: any, gates: boolean): number
	if not gates then
		return 0
	end
	return if own then math.max((if Mirror.active then -own.lo.X else own.hi.X) + 0.6, 3) else 3
end
-- How far before the gear of a crossing its warning sign stands on the way up, w and room as there: clear of a driveway, further back past
-- it, or nearer. Nil where the road isn't its own far enough.
local function aheadAt(ctx: any, w: any, room: number): number?
	local ahead = math.min(AHEAD, room)
	if ahead < LEAST_AHEAD then
		return nil
	end
	local taken = Driveways.taken(ctx, w.side)
	for _ = 1, #taken do
		for _, d in taken do
			for lap = if ctx.hp.closed then -1 else 0, if ctx.hp.closed then 1 else 0 do
				local a, b = (w.gear - d[1] + lap * ctx.hp.total) * w.dir, (w.gear - d[2] + lap * ctx.hp.total) * w.dir
				local near, far = math.min(a, b) - 1.5, math.max(a, b) + 1.5
				if ahead > near and ahead < far then
					ahead = if far <= room then far elseif near > 5 then near else ahead
				end
			end
		end
	end
	return ahead
end

-- What stands beside road ctx for its traffic coming up to crossing c the way `w` says (see Crossings.ways), into parent. room:
-- how far back the road is its own, for a warning sign on the way up. Returns the part count.
local function beside(parent: any, ctx: any, c: any, w: any, room: number): number
	local set = c.set
	local style = STYLES[set.CrossingStyle] or STYLES["United States"]
	local signs, lights, gates = set.CrossingSigns == true, set.CrossingLights == true, set.CrossingGates == true
	local lowered = gates and set.CrossingGatePose == "Lowered" and set.CrossingWorking ~= true
	local lit = lights and set.CrossingGatePose == "Lowered" and set.CrossingWorking ~= true
	local made = 0
	-- (a post's place `out` studs out from the road's edge or its sidewalk's on `side`, facing the traffic going the way dir:
	-- its frame at the road's height there, and how far down the ground lies under that)
	local function placeAt(s: number, side: number, dir: number): (any, number)
		local p, sg, _, t = ctx.hp.point(s)
		local f = Vector3.new(sg.d.X, 0, sg.d.Z).Unit
		local right = f:Cross(Vector3.yAxis)
		local l = side * (Crossings.reach(ctx, side) + Crossings.POST)
		local k = if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * t / math.max(sg.len, 1e-9) else 0
		local at = p + right * l
		-- (the road's surface carried on out there: where it leans, no lower than its edge)
		at = Vector3.new(at.X, p.Y + k * l, at.Z)
		local down = at.Y - (Banking.levelY(sg, t) - ctx.heightOffset)
		local x = right * -side
		return CFrame.fromMatrix(at, x, Vector3.yAxis, x:Cross(Vector3.yAxis)), math.max(down, 0)
	end
	-- (its foot: a block down into the ground, as high as the road)
	local function footing(K: any, x: number, wide: number, down: number)
		K.block("Footing", x, 0.12 - (down + 1) / 2, 0, wide, down + 1.24, wide, CONCRETE, Enum.Material.Concrete)
	end
	local frame, down = placeAt(w.gear, w.side, w.dir)
	local own = if signs or lights then OwnModels.of("CrossingSign", set) else nil
	if own then
		made += OwnGear.sign(parent, own, frame * CFrame.new(-signOut(own, gates), 0, 0), down, lights, lit, LAMPS)
	elseif signs or lights then
		local K = kit(parent, frame)
		local x = -signOut(nil, gates)
		local post = style.post
		footing(K, x, 1.5, down)
		K.rod("SignalPost", x, post.high / 2, 0, post.thick, post.high, post.color, METAL)
		if post.bands then
			for y = 1, 5, 2 do
				K.rod("SignalPost", x, y, 0, post.thick + 0.03, 1, post.bands, METAL)
			end
		end
		if signs then
			style.cross(K, x, c.tracks or 1)
		end
		if lights then
			style.lights(K, x, lit)
		end
		made += K.made
	end
	if gates then
		local barrier = OwnModels.of("Gate", set)
		for _, g in Crossings.gates(ctx, c, w) do
			local fr, deep = placeAt(g.s, g.side, w.dir)
			local length = math.max(math.abs(g.post - g.to), 3)
			if barrier then
				made += OwnGear.gate(parent, barrier, fr, deep, length, lowered, RAISED, LAMPS)
			else
				local K = kit(parent, fr)
				footing(K, 0, 2, deep)
				made += K.made + gate(parent, fr, style, length, lowered)
			end
		end
	end
	-- (a warning sign on the way up to it, where the road runs on far enough)
	if signs then
		local ahead = aheadAt(ctx, w, room)
		if ahead then
			local fr, deep = placeAt(w.gear - w.dir * ahead, w.side, w.dir)
			local board = OwnModels.of("AheadSign", set)
			if board then
				made += OwnGear.sign(parent, board, fr, deep, false, false, LAMPS)
			else
				local K = kit(parent, fr)
				footing(K, 0, 1.2, deep)
				K.rod("SignPost", 0, 4.45, 0, 0.32, 8.9, STEEL, METAL)
				style.ahead(K)
				made += K.made
			end
		end
	end
	return made
end

-- Where what stands beside road ctx for its crossings `list` does, as it's built (see Stands): signs and gates, and the signs on the way up. looks (optional):
-- the foot of each sign, and where the eyes of a driver are on his way up to it, are added to that: { foot, eye }.
function CrossingGear.stands(ctx: any, list: { any }, looks: { any }?): { any }
	local out = {}
	for _, c in list do
		local set = c.set
		local signs, gates = set.CrossingSigns == true, set.CrossingGates == true
		local sign = OwnModels.of("CrossingSign", set)
		local barrier, board = OwnModels.of("Gate", set), OwnModels.of("AheadSign", set)
		for _, w in Crossings.ways(ctx, c) do
			local function stand(s: number, side: number, more: number, own: any?, least: number)
				local p, sg = ctx.hp.point(s)
				local right = Vector3.new(sg.d.X, 0, sg.d.Z).Unit:Cross(Vector3.yAxis)
				local wide = if own then math.max(-own.lo.X, own.hi.X, -own.lo.Z, own.hi.Z, least) else least
				table.insert(out, Stands.new(p + right * (side * (Crossings.reach(ctx, side) + Crossings.POST + more)), right, wide, wide, p.Y - 2, p.Y + 14))
			end
			local function look(s: number, more: number)
				if looks then
					local p, sg = ctx.hp.point(s)
					local d = Vector3.new(sg.d.X, 0, sg.d.Z).Unit
					local right = d:Cross(Vector3.yAxis)
					local foot = p + right * (w.side * (Crossings.reach(ctx, w.side) + Crossings.POST + more))
					for _, back in { 25, 40, 60 } do
						table.insert(looks, { foot, p + right * ((w.l0 + w.l1) / 2) - d * (w.dir * back) + Vector3.new(0, 4.6, 0) })
					end
				end
			end
			if signs or set.CrossingLights == true then
				stand(w.gear, w.side, signOut(sign, gates), sign, 0.75)
				look(w.gear, signOut(sign, gates))
			end
			for _, g in Crossings.gates(ctx, c, w) do
				-- (of its own model, what stands by the road: its arm reaches in over that)
				stand(g.s, g.side, 0, nil, if barrier then 1.5 else 1)
			end
			local ahead = if signs then aheadAt(ctx, w, roomFor(c, w)) else nil
			if ahead then
				stand(w.gear - w.dir * ahead, w.side, 0, board, 0.6)
				look(w.gear - w.dir * ahead, 0)
			end
		end
	end
	return out
end

-- Paint on road ctx: strip(a, b, width, name, level) from a to b (each { s, l }: along the road, across it), its top a
-- marking's (level: so many hairs higher, for strokes crossing one another; and clear of the paint of lanes it lies over, where
-- the road has any), its color `color`. height (optional): how high the road lies at a plan point, as found on what's built. least (optional): how high
-- its top is at the least.
local function painter(parent: any, ctx: any, color: any, height: ((any) -> number)?, least: number?): any
	local mat, variant = Materials.forKey("MarkingMaterial")
	local src = { base = partBase(toColor(color), mat, true, nil, variant, S.LinesAs == "MeshPart"), tile = 0 }
	local P = { made = 0 }
	local function on(s: number, l: number): any
		local p, sg = ctx.hp.point(s)
		local q = p + sg.r * l
		return Vector3.new(q.X, if height then height(Vector3.new(q.X, p.Y, q.Z)) else surfaceHeight(ctx, q), q.Z)
	end
	local painted = (S.BikeLanePaint and ctx.bike and (ctx.bike[1] or ctx.bike[-1])) or (S.TransitPaint and (S.LeftTransitLane or S.RightTransitLane))
		or (S.HOVPaint and (S.LeftHOVLane or S.RightHOVLane))
	local over = math.max(Tuning.MARK_TOP + (if painted then 0.02 * Tuning.MARK_FINE else 0), least or 0)
	P.on = on
	local function normal(s: number, l: number): any
		local n = (on(s, l + 0.5) - on(s, l - 0.5)):Cross(on(s + 0.5, l) - on(s - 0.5, l))
		return if n.Y < 0 then -n.Unit else n.Unit
	end
	function P.strip(a: { number }, b: { number }, width: number, name: string, level: number?)
		-- (in runs short enough to follow the road as it rises and falls)
		local far = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
		local n = math.max(math.ceil(math.abs(b[1] - a[1]) / 5), 1)
		if far < 0.05 then
			return
		end
		for i = 0, n - 1 do
			local s0, l0 = a[1] + (b[1] - a[1]) * i / n, a[2] + (b[2] - a[2]) * i / n
			local s1, l1 = a[1] + (b[1] - a[1]) * (i + 1) / n, a[2] + (b[2] - a[2]) * (i + 1) / n
			P.made += emitStrip(parent, src, on(s0, l0), on(s1, l1), width, Tuning.MARK_H, over + 0.0035 * (level or 0) * Tuning.MARK_FINE, name,
				normal((s0 + s1) / 2, (l0 + l1) / 2))
		end
	end
	-- (letters of `word`, read by traffic going the way dir, middle at { s, l }, wide in all and high; built mirrored, drawn
	-- mirrored: see Mirror)
	function P.word(word: string, s: number, l: number, dir: number, wide: number, high: number)
		local units, n = 0, 0
		for ch in string.gmatch(word, ".") do
			local g = Lanes.LANE_GLYPHS[ch]
			if g then
				units += g.w
				n += 1
			end
		end
		local cw = wide / math.max(units + 0.2 * n + 0.35 * math.max(n - 1, 0), 0.2)
		local sw = 0.2 * cw
		local flip = if Mirror.active then -1 else 1
		local x = -wide / 2
		for ch in string.gmatch(word, ".") do
			local g = Lanes.LANE_GLYPHS[ch]
			for _, st in (if g then g.strokes else {}) do
				local function at(u: number, v: number): { number }
					return { s + dir * (v - 0.5) * (high - sw), l + dir * flip * (x + sw / 2 + u * g.w * cw) }
				end
				local a, b = at(st[1], st[2]), at(st[3], st[4])
				local d = math.max(math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2), 1e-6)
				local us, ul = (b[1] - a[1]) / d * sw / 2, (b[2] - a[2]) / d * sw / 2
				P.strip({ a[1] - us, a[2] - ul }, { b[1] + us, b[2] + ul }, sw, "LaneText", st[5])
			end
			if g then
				x += g.w * cw + sw + 0.35 * cw
			end
		end
	end
	return P
end
CrossingGear.painter = painter

-- The lanes, across, traffic coming up the way w has, clear of the lines either side of them; and those with a bike lane beside
-- them, for a stop line across both.
local function laneSpan(ctx: any, w: any): (number, number, number, number)
	local function clear(at: number): number
		return if ctx.edgeLines then Lanes.widthAt(ctx.layout, at, ctx.rec.settings) / 2 + Tuning.LEVEL_STEP else 0
	end
	local l0, l1 = w.l0 + clear(w.l0), w.l1 - clear(w.l1)
	local out0, out1 = l0, l1
	local _, outer = shoulderSpan(ctx.layout, w.dir, true)
	if ctx.bike[w.dir] and outer then
		if w.dir > 0 then
			out1 = math.max(out1, outer - ctx.lw - Tuning.LEVEL_STEP)
		else
			out0 = math.min(out0, -outer + ctx.lw + Tuning.LEVEL_STEP)
		end
	end
	return l0, l1, out0, out1
end

-- The markings on the way up to crossing c in each lane coming up to it the way w, ending MARKS_AHEAD before its stop line, no
-- further back than `room` allows: the United States' R X R between two bars, Spain's P X N for Europe, SLOW elsewhere.
local function approachMarks(P: any, ctx: any, c: any, w: any, room: number)
	local lanes = math.max(if ctx.twoWay then ctx.perDir else ctx.layout.lanes, 1)
	local laneW = (w.l1 - w.l0) / lanes
	local wide = math.min(laneW - 2.2, 8.5)
	local style = c.set.CrossingStyle
	local crossed = style == "United States" or style == "Europe"
	local long = if crossed then 13 else 9
	local far = (if w.to then math.abs(w.to - w.gear) else 0) + MARKS_AHEAD
	if wide < 3 or far + long + 4 > room then
		return
	end
	local s = w.gear - w.dir * (far + long / 2)
	local reserved = Lanes.reservedLanes(ctx.layout)
	for i = 1, lanes do
		local l = w.l0 + laneW * (i - 0.5)
		-- (a transit or HOV lane has paint and words of its own)
		local taken = false
		for _, rl in reserved do
			taken = taken or (l > rl.lo and l < rl.hi)
		end
		if taken then
			continue
		end
		if crossed then
			local sw = 0.09 * wide
			local hs, hl = long / 2, wide / 2 - sw / 2
			for level, e in { 1, -1 } do
				P.strip({ s - hs, l - e * hl }, { s + hs, l + e * hl }, sw, "LaneSymbol", level)
			end
			local letters = if style == "Europe" then { "P", "N" } else { "R", "R" }
			for k, e in { -1, 1 } do
				P.word(letters[k], s, l + w.dir * (if Mirror.active then -e else e) * wide * 0.33, w.dir, wide * 0.2, wide * 0.42)
			end
			if style == "United States" then
				for _, e in { -1, 1 } do
					P.strip({ s + e * (hs + 1.6), l - wide / 2 }, { s + e * (hs + 1.6), l + wide / 2 }, 1, "LaneSymbol")
				end
			end
		else
			P.word("SLOW", s, l, w.dir, wide, long)
		end
	end
end

-- A yellow box over crossing c from l0 to l1 across the road and as far as its paving either side, a crossed pattern in it,
-- none of it over a rail or beside it.
local function yellowBox(P: any, ctx: any, c: any, l0: number, l1: number)
	local s = Crossings.at(ctx, c)
	-- (short of what stands along the road before it: see Crossings.openings)
	local far = c.along + 1.4
	local lw = 0.45
	-- (a line from a to b in the box's own space - u along the road from the crossing, as the track slants; l across - where it
	-- runs clear of the rails)
	local function line(a: { number }, b: { number }, level: number)
		local cuts = {}
		-- (how far out from the track's middle each end lies)
		local function out(q: { number }): number
			return q[1] * c.dR:Dot(c.rT) + (c.skew * q[2]) * c.dR:Dot(c.rT) + q[2] * c.rR:Dot(c.rT)
		end
		local xa, xb = out(a), out(b)
		for _, x in c.rails or {} do
			local r0, r1 = x - c.railRoom, x + c.railRoom
			local lo, hi = 0, 1
			if math.abs(xb - xa) < 1e-6 then
				if xa <= r0 or xa >= r1 then
					continue
				end
			else
				local f0, f1 = (r0 - xa) / (xb - xa), (r1 - xa) / (xb - xa)
				lo, hi = math.max(math.min(f0, f1), 0), math.min(math.max(f0, f1), 1)
			end
			if hi > lo then
				table.insert(cuts, { lo, hi })
			end
		end
		table.sort(cuts, function(p: any, q: any): boolean
			return p[1] < q[1]
		end)
		table.insert(cuts, { 1, 1 })
		local from = 0
		for _, cut in cuts do
			if cut[1] > from + 1e-4 then
				local function at(f: number): { number }
					local u, l = a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f
					return { s + u + c.skew * l, l }
				end
				P.strip(at(from), at(cut[1]), lw, "BoxLine", level)
			end
			from = math.max(from, cut[2])
		end
	end
	line({ -far, l0 }, { -far, l1 }, 1)
	line({ far, l0 }, { far, l1 }, 1)
	line({ -far, l0 }, { far, l0 }, 2)
	line({ -far, l1 }, { far, l1 }, 2)
	-- (its two sets of slanting lines, as near 5 studs apart as fits it)
	local width = l1 - l0
	local count = math.max(math.round((width + 2 * far) / 6.5), 2)
	local step = (width + 2 * far) / count
	for way, e in { 1, -1 } do
		for i = 1, count - 1 do
			-- (u + e l = k, clipped to the box)
			local k = -far - (if e > 0 then -l0 else l1) + i * step
			local lo, hi = l0, l1
			local a, b = (k - far) * e, (k + far) * e
			lo, hi = math.max(lo, math.min(a, b)), math.min(hi, math.max(a, b))
			if hi - lo > 0.5 then
				line({ k - e * lo, lo }, { k - e * hi, hi }, 2 + way)
			end
		end
	end
end

-- Tactile paving across each sidewalk of road ctx before crossing c, either side of it. Returns the part count.
local function tactile(parent: any, ctx: any, c: any): number
	local made = 0
	local s = Crossings.at(ctx, c)
	for _, side in { 1, -1 } do
		if ctx.sidewalk[side] then
			local l0, l1 = side * (ctx.W / 2 + 0.25), side * (Crossings.reach(ctx, side) - 0.25)
			for _, e in { 1, -1 } do
				-- (square to the sidewalk, clear of the paving at its slant, on its level stretch before that)
				local first, last = Crossings.span(c, l0, l1)
				local at = s + (if e > 0 then last else first) + e * 1.2
				local p, sg, _, t = ctx.hp.point(at)
				local k = if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * t / math.max(sg.len, 1e-9) else 0
				local right = Vector3.new(sg.r.X, k, sg.r.Z).Unit
				local mid = p + Vector3.new(sg.r.X, k, sg.r.Z) * ((l0 + l1) / 2)
				local up = right:Cross(sg.d).Unit
				local pad: any = Instance.new(if S.SidewalksAs == "MeshPart" then "MeshPart" else "Part")
				pad.Name = "TactilePaving"
				pad.Anchored, pad.CanTouch, pad.CanCollide, pad.CanQuery, pad.CastShadow = true, false, false, false, false
				pad.TopSurface, pad.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
				pad.Material = if S.TactilePaving == "Domes" then PLASTIC else Enum.Material.DiamondPlate
				pad.Color = toColor(S.TactileColor)
				pad.Size = Vector3.new(math.abs(l1 - l0), 0.12, 1.6)
				pad.CFrame = CFrame.fromMatrix(mid, up:Cross(-sg.d).Unit, up, -sg.d)
				pad.Parent = parent
				made += 1
			end
		end
	end
	return made
end

-- Everything crossings `list` of road ctx have besides their paving (as built: see Crossings.new), into parent. Returns the
-- part count, and why the script working one couldn't be put in, if it couldn't.
local function build(parent: any, ctx: any, list: { any }): (number, string?)
	local made, failed = 0, nil
	for _, c in list do
		local set = c.set
		local ways = Crossings.ways(ctx, c)
		local holder = Instance.new("Model")
		holder.Name = "LevelCrossing"
		Crossings.tag(holder, c)
		-- (the track's own to say, of what's built with the road: see Materials.classes)
		if set.CrossingsAs ~= nil and set.CrossingsAs ~= DEFAULTS.CrossingsAs then
			holder:SetAttribute(Materials.FROM, set.CrossingsAs)
		end
		local white = painter(parent, ctx, S.MarkingColor)
		for _, w in ways do
			local room = roomFor(c, w)
			made += beside(holder, ctx, c, w, room)
			if set.CrossingStopLines == true and w.to then
				local _, _, l0, l1 = laneSpan(ctx, w)
				local at = (w.from + w.to) / 2
				white.strip({ at, l0 }, { at, l1 }, math.abs(w.to - w.from), "StopLine")
			end
			if set.CrossingMarkings == true then
				approachMarks(white, ctx, c, w, room)
			end
		end
		if set.CrossingBox == true then
			-- (from edge line to edge line: one each side of a median nobody drives on; over the crossing's paving too, which stands 0.06 over the
			-- road: see Crossings' DROP and PAVED)
			local yellow = painter(parent, ctx, S.CenterColor, nil, 0.06 + 0.02 * Tuning.MARK_FINE)
			local layout, clear, middle = ctx.layout, ctx.lineW.Edge / 2 + 0.3, ctx.lineW.Center / 2 + 0.3
			local l0, l1 = -edgeLineAt(layout, -1) + clear, edgeLineAt(layout, 1) - clear
			if ctx.twoWay and layout.median > 0.5 and S.MedianType ~= "Turn Lane" then
				yellowBox(yellow, ctx, c, l0, layout.center - layout.median - middle)
				yellowBox(yellow, ctx, c, layout.center + layout.median + middle, l1)
			else
				yellowBox(yellow, ctx, c, l0, l1)
			end
			made += yellow.made
		end
		made += white.made
		if set.CrossingTactile == true then
			made += tactile(parent, ctx, c)
		end
		if set.CrossingWorking == true and (set.CrossingLights == true or set.CrossingGates == true) then
			failed = CrossingScript.install(holder, c) or failed
		end
		if #holder:GetChildren() > 0 then
			holder.Parent = parent
		end
	end
	return made, failed
end
function CrossingGear.build(parent: any, ctx: any, list: { any }): (number, string?)
	return withSettings(ctx.rec.settings, function(): (number, string?)
		return Banking.over(ctx.pd, build, parent, ctx, list)
	end)
end

return CrossingGear
