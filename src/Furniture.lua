--[[
	Furniture: Street furniture (Street Features tab, and a city's own from the map, see CityThings): street lamps, trees, benches, trash cans, fire
	hydrants and bollards, each made of a few round and flat parts at its true size (about 3.5 studs a meter), or a model of your own in its place
	(see OwnModels). Here is what each looks like (build) and how much room its foot takes (foot); and, of those standing there, what of a road's
	signs, traffic lights and stops they keep clear of and don't hide (held, hindered), which make way for one put up since (makeWay) and are back once
	that's gone (back), how they follow the ground where that changed (settle), and those away from any road (scatter). Where one stands along its road is
	Street's (see Street.open), and what it stands on there StreetParts'.

	Each is built in a frame: the middle of its foot on what it stands on, y up, its front (-z) to the road. No two trees are quite alike, but the one
	at a place is the same each time (seed: { x, z } of that place).
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local Mirror = require(script.Parent.Mirror)
local OwnModels = require(script.Parent.OwnModels)
local RoadData = require(script.Parent.RoadData)

local CollectionService = Config.CollectionService
local DEFAULTS = Config.DEFAULTS
local toColor = Config.toColor

local Furniture: any = {}

-- what all of a road's stand in, in its Model, and the tag that folder has; what says one stands on the ground, not on the sidewalk
local FOLDER, TAG, GROUND = "StreetFurniture", "RoadBuilderFurniture", "OnGround"
Furniture.FOLDER = FOLDER
-- each piece: the model of your own it may be, the Model it's built as, what it's called, one and several, and how far its foot reaches from its middle
-- along the road and across
Furniture.INFO = {
	["Street Lamp"] = { own = "StreetLamp", model = "StreetLamp", noun = "street lamp", many = "street lamps", along = 0.65, across = 0.65 },
	Tree = { own = "StreetTree", model = "StreetTree", noun = "tree", many = "trees", along = 0.8, across = 0.8 },
	Bench = { own = "StreetBench", model = "StreetBench", noun = "bench", many = "benches", along = 2.9, across = 1.05 },
	["Trash Can"] = { own = "TrashCan", model = "TrashCan", noun = "trash can", many = "trash cans", along = 0.85, across = 0.85 },
	["Fire Hydrant"] = { own = "FireHydrant", model = "FireHydrant", noun = "fire hydrant", many = "fire hydrants", along = 0.75, across = 0.75 },
	Bollard = { own = "Bollard", model = "Bollard", noun = "bollard", many = "bollards", along = 0.45, across = 0.45 },
}
local INFO = Furniture.INFO

local METAL, WOOD, SMOOTH, LEAVES, NEON = Enum.Material.Metal, Enum.Material.Wood, Enum.Material.SmoothPlastic, Enum.Material.LeafyGrass, Enum.Material.Neon
local LIT, BARK, TIMBER, RED, DARK, WHITE = { 255, 238, 206 }, { 104, 80, 60 }, { 150, 106, 68 }, { 184, 40, 34 }, { 30, 31, 33 }, { 236, 236, 230 }
-- a crown's greens, from the shade under it to the light on top
local GREENS = { { 70, 106, 52 }, { 82, 120, 58 }, { 94, 133, 66 }, { 108, 147, 76 } }

-- A tree's shapes, for one 1 high: how high its trunk goes, and the balls of its crown: { x, y, z, how big across, which green }.
local TREES: { [string]: any } = {
	Round = {
		trunk = 0.6, { 0, 0.67, 0, 0.52, 2 }, { 0.15, 0.58, 0.07, 0.4, 1 }, { -0.14, 0.6, -0.11, 0.42, 2 }, { 0.03, 0.79, -0.03, 0.41, 4 },
		{ -0.05, 0.63, 0.16, 0.4, 3 },
	},
	Wide = {
		trunk = 0.6, { 0, 0.68, 0, 0.52, 3 }, { 0.21, 0.63, 0.06, 0.42, 2 }, { -0.18, 0.61, 0.15, 0.42, 1 }, { -0.1, 0.65, -0.21, 0.42, 3 },
		{ 0.05, 0.76, -0.02, 0.44, 4 },
	},
	Tall = {
		trunk = 0.4, { 0, 0.36, 0, 0.29, 1 }, { 0.01, 0.48, 0.01, 0.34, 1 }, { -0.01, 0.61, 0, 0.33, 2 }, { 0.01, 0.74, -0.01, 0.27, 3 }, { 0, 0.86, 0, 0.2, 4 },
	},
}
-- (which of them each of the Mixed ones is: as often as it's in here; and how high one is at the least and at the most, of what it's set to be)
local MIX = { "Round", "Wide", "Round", "Tall", "Round", "Wide" }
local LEAST, MOST = 0.86, 1.14

--------------------------------------------------------------------------------
-- What they look like
--------------------------------------------------------------------------------

-- Parts put into parent in the space of `frame`: rod (a round bar from a to b, d thick), ball (d big), slat (a flat board).
local function kit(parent: any, frame: any): any
	local K: any = { made = 0 }
	local function put(name: string, shape: any, size: any, at: any, color: any, material: any): any
		local p: any = Instance.new("Part")
		p.Name = name
		p.Anchored, p.CanTouch = true, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Shape = shape
		p.Size, p.CFrame = size, frame * at
		p.Color, p.Material = color, material
		p.Parent = parent
		K.made += 1
		return p
	end
	function K.rod(name: string, a: any, b: any, d: number, color: any, material: any): any
		local x = (b - a).Unit
		local z = x:Cross(if math.abs(x.Y) < 0.9 then Vector3.yAxis else Vector3.zAxis).Unit
		return put(name, Enum.PartType.Cylinder, Vector3.new((b - a).Magnitude, d, d), CFrame.fromMatrix((a + b) / 2, x, z:Cross(x), z), color, material)
	end
	function K.ball(name: string, at: any, d: number, color: any, material: any): any
		return put(name, Enum.PartType.Ball, Vector3.one * d, CFrame.new(at), color, material)
	end
	function K.slat(name: string, at: any, size: any, turn: any, color: any, material: any): any
		return put(name, Enum.PartType.Block, size, CFrame.new(at) * turn, color, material)
	end
	-- (one bar bent through points: its pieces reach past each bend as far as closes it; from: the first of them there is, the ones before it something else)
	function K.bent(name: string, points: { any }, d: number, color: any, material: any, first: number)
		for i = first, #points do
			local a, b = points[i - 1], points[i]
			local way = (b - a).Unit
			local function past(other: any): number
				return d / 2 * math.tan(math.acos(math.clamp(way:Dot(other), -1, 1)) / 2)
			end
			local from = if i > 2 then past((a - points[i - 2]).Unit) else 0
			local to = if i < #points then past((points[i + 1] - b).Unit) else 0
			K.rod(name, a - way * from, b + way * to, d, color, material)
		end
	end
	return K
end

-- Numbers from 0 to 1, the same ones in the same order for the same place.
local function chances(seed: any): () -> number
	local n = (math.round(seed[1]) * 73856093 + math.round(seed[2]) * 19349663) % 2147483646 + 1
	local function nextOne(): number
		n = n * 48271 % 2147483647
		return n / 2147483647
	end
	nextOne()
	return nextOne
end

local V = Vector3.new
local BUILD: { [string]: (any, any, () -> number, number) -> () } = {}

-- (deep: how far its foot goes on down, into what it stands on)
BUILD["Street Lamp"] = function(K: any, set: any, _, deep: number)
	local high = math.clamp(set.LampHeight, 6, 150)
	local k = math.clamp(high / 24, 0.55, 2.5)
	local metal, style = toColor(set.FurnitureColor), set.LampStyle
	local globe, curved = style == "Globe On Top", style ~= "Straight Arm"
	local top = high - (if globe then 1.75 elseif curved then 2.95 else 0.7) * k
	K.rod("LampFoot", V(0, -deep, 0), V(0, 0.8 * k, 0), 1.2 * k, metal, METAL)
	-- (thinner toward its top)
	K.rod("LampPole", V(0, 0.7 * k, 0), V(0, 0.42 * top, 0), 0.58 * k, metal, METAL)
	K.rod("LampPole", V(0, 0.4 * top, 0), V(0, top, 0), 0.47 * k, metal, METAL)
	local glass: any, light: any = nil, nil
	if globe then
		K.rod("LampCollar", V(0, top - 0.1 * k, 0), V(0, top + 0.25 * k, 0), 0.95 * k, metal, METAL)
		glass = K.ball("LampGlass", V(0, top + 0.95 * k, 0), 1.6 * k, toColor(LIT), NEON)
	else
		-- (its arm out over the road, up in a bow or straight, and a flat round head at the end of that, lit from under)
		local at: any = nil
		if curved then
			-- (each piece of the bow turned as much from the one before it: its angle up, and how long it is)
			at = V(0, top, 0)
			local points = { at - V(0, k, 0), at }
			for _, one in { { 63, 1.4 }, { 36, 1.7 }, { 9, 2.6 } } do
				local a = math.rad(one[1])
				at += V(0, math.sin(a), -math.cos(a)) * (one[2] * k)
				table.insert(points, at)
			end
			K.bent("LampArm", points, 0.38 * k, metal, METAL, 3)
		else
			at = V(0, top + 0.2 * k, -5 * k)
			K.rod("LampArm", V(0, top - 0.35 * k, 0), at, 0.36 * k, metal, METAL)
			K.ball("LampKnob", V(0, top, 0), 0.6 * k, metal, METAL)
		end
		at += V(0, 0.02 * k, -0.8 * k)
		K.rod("LampHead", at - V(0, 0.2 * k, 0), at + V(0, 0.2 * k, 0), 2 * k, metal, METAL)
		glass = K.rod("LampGlass", at - V(0, 0.28 * k, 0), at - V(0, 0.1 * k, 0), 1.6 * k, toColor(LIT), NEON)
	end
	glass.CanCollide = false
	if set.LampLight == true then
		light = Instance.new(if globe then "PointLight" else "SpotLight")
		light.Range, light.Brightness, light.Color = math.min(high * 1.7, 60), 1.5, toColor(LIT)
		if not globe then
			-- (the glass stands on its own x, up: its light goes down)
			light.Face, light.Angle = Enum.NormalId.Left, 130
		end
		light.Parent = glass
	end
end

BUILD.Tree = function(K: any, set: any, chance: () -> number, deep: number)
	local shape = TREES[set.TreeShape] or TREES[MIX[1 + math.floor(chance() * #MIX) % #MIX]]
	local high = math.clamp(set.TreeHeight, 4, 200) * (LEAST + (MOST - LEAST) * chance())
	local shade = 0.94 + 0.12 * chance()
	K.rod("TreeTrunk", V(0, -deep, 0), V(0, shape.trunk * high, 0), 0.046 * high, toColor(BARK), WOOD)
	for _, one in shape do
		if type(one) == "table" then
			local green = GREENS[one[5]]
			local ball = K.ball("TreeCrown", V(one[1], one[2], one[3]) * high, one[4] * high, toColor({ green[1] * shade, green[2] * shade, green[3] * shade }), LEAVES)
			-- (nobody bumps into leaves)
			ball.CanCollide = false
		end
	end
end

BUILD.Bench = function(K: any, set: any, _, deep: number)
	local metal, wood = toColor(set.FurnitureColor), toColor(TIMBER)
	local wide = 5.2
	for i = -1, 1 do
		K.slat("BenchSlat", V(0, 1.6, -0.08 + 0.52 * i), V(wide, 0.14, 0.44), CFrame.identity, wood, WOOD)
	end
	-- (its back leans the way its rear legs do)
	local lean = CFrame.Angles(math.atan(0.17), 0, 0)
	for _, y in { 2.3, 2.95 } do
		K.slat("BenchSlat", V(0, y, 0.38 + 0.17 * y), V(wide, 0.44, 0.13), lean, wood, WOOD)
	end
	for _, x in { -1, 1 } do
		x *= wide / 2 + 0.07
		K.rod("BenchLeg", V(x, -deep, 0.5 - 0.17 * deep), V(x, 3.2, 0.5 + 0.17 * 3.2), 0.2, metal, METAL)
		K.rod("BenchLeg", V(x, -deep, -0.6), V(x, 2.3, -0.6), 0.2, metal, METAL)
		K.rod("BenchArm", V(x, 2.3, -0.7), V(x, 2.3, 0.5 + 0.17 * 2.3), 0.2, metal, METAL)
	end
end

BUILD["Trash Can"] = function(K: any, set: any, _, deep: number)
	local c = set.FurnitureColor
	local metal, light = toColor(c), toColor({ math.min(c[1] + 40, 255), math.min(c[2] + 40, 255), math.min(c[3] + 40, 255) })
	K.rod("TrashCanFoot", V(0, -deep, 0), V(0, 0.25, 0), 1.2, toColor(DARK), METAL)
	K.rod("TrashCanBody", V(0, 0.18, 0), V(0, 2.6, 0), 1.45, metal, METAL)
	for _, y in { 0.75, 1.85 } do
		K.rod("TrashCanHoop", V(0, y, 0), V(0, y + 0.1, 0), 1.52, light, METAL)
	end
	K.rod("TrashCanRim", V(0, 2.55, 0), V(0, 2.75, 0), 1.62, light, METAL)
	K.rod("TrashCanMouth", V(0, 2.6, 0), V(0, 2.77, 0), 1.2, toColor(DARK), SMOOTH)
end

BUILD["Fire Hydrant"] = function(K: any, _, _, deep: number)
	local red, white = toColor(RED), toColor(WHITE)
	K.rod("HydrantFoot", V(0, -deep, 0), V(0, 0.18, 0), 1.2, red, SMOOTH)
	K.rod("HydrantBody", V(0, 0.1, 0), V(0, 1.95, 0), 0.76, red, SMOOTH)
	K.rod("HydrantCollar", V(0, 1.8, 0), V(0, 1.96, 0), 1, red, SMOOTH)
	K.ball("HydrantTop", V(0, 1.98, 0), 0.86, red, SMOOTH)
	K.rod("HydrantNut", V(0, 2.36, 0), V(0, 2.62, 0), 0.26, white, SMOOTH)
	-- (its hoses go on at either side, and at the road's)
	K.rod("HydrantCap", V(-0.68, 1.42, 0), V(0.68, 1.42, 0), 0.4, white, SMOOTH)
	K.rod("HydrantCap", V(0, 1.2, -0.68), V(0, 1.2, 0), 0.56, white, SMOOTH)
end

BUILD.Bollard = function(K: any, set: any, _, deep: number)
	local metal = toColor(set.FurnitureColor)
	K.rod("BollardFoot", V(0, -deep, 0), V(0, 0.1, 0), 0.84, metal, METAL)
	K.rod("BollardPost", V(0, 0, 0), V(0, 2.8, 0), 0.56, metal, METAL)
	K.ball("BollardTop", V(0, 2.8, 0), 0.56, metal, METAL)
	K.rod("BollardBand", V(0, 2.2, 0), V(0, 2.5, 0), 0.6, toColor(WHITE), SMOOTH)
end

-- Settings `set` with a default for each of kind's own that's missing.
local function whole(kind: string, set: any): any
	local out = {}
	for _, k in Config.STREET.KEYS[kind] do
		out[k] = if set[k] ~= nil then set[k] else DEFAULTS[k]
	end
	return out
end

-- One of `kind` into parent (a Model of its own), standing in `frame`, as settings `set` have it; seed: its place, { x, z }; deep: how far its foot goes
-- on down, into what it stands on. ground(q), for a model of your own: how high the ground is at plan point q, for its feet to reach down to (nil: it
-- stands level). Returns the part count.
function Furniture.build(parent: any, kind: string, frame: any, set: any, seed: any, deep: number, ground: any?): number
	local chance = chances(seed)
	-- (each tree turned another way)
	local at = if kind == "Tree" then frame * CFrame.Angles(0, 2 * math.pi * chance(), 0) else frame
	local own = OwnModels.of(INFO[kind].own, set)
	if own then
		local _, count = OwnModels.stand(parent, own, at, if ground then { ground = ground } else nil)
		return count
	end
	local K = kit(parent, at)
	BUILD[kind](K, whole(kind, set), chance, deep)
	return K.made
end

-- How far the foot of one of `kind` with settings `set` reaches from its middle: along the road, and across.
function Furniture.foot(kind: string, set: any): (number, number)
	local info = INFO[kind]
	local own = OwnModels.of(info.own, set)
	if own then
		local lo, hi = own.foot.lo, own.foot.hi
		local along, across = math.max(-lo.X, hi.X, 0.2), math.max(-lo.Z, hi.Z, 0.2)
		return if kind == "Tree" then math.max(along, across) else along, if kind == "Tree" then math.max(along, across) else across
	end
	return info.along, info.across
end

-- How far a tree's crown reaches from its trunk at the most (set: its settings).
function Furniture.crown(set: any): number
	local own = OwnModels.of(INFO.Tree.own, set)
	if own then
		return math.max(-own.lo.X, own.hi.X, -own.lo.Z, own.hi.Z)
	end
	local wide = 0
	for name, shape in TREES do
		for _, ball in if name == set.TreeShape or not TREES[set.TreeShape] then shape else {} do
			if type(ball) == "table" then
				wide = math.max(wide, math.sqrt(ball[1] ^ 2 + ball[3] ^ 2) + ball[4] / 2)
			end
		end
	end
	return wide * math.clamp(set.TreeHeight, 4, 200) * MOST
end

--------------------------------------------------------------------------------
-- What's round them
--------------------------------------------------------------------------------

-- The folder a road's stand in, in its Model.
function Furniture.folder(model: any): any
	local folder = model:FindFirstChild(FOLDER)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER
		-- (built as they are, whatever the road is made of: see Materials.classes)
		folder:SetAttribute(OwnModels.ATTR, true)
		CollectionService:AddTag(folder, TAG)
		folder.Parent = model
	end
	return folder
end
-- All of those folders: what stands in them makes way for a stop, traffic lights or a sign, so none of those minds it.
function Furniture.folders(): { any }
	return CollectionService:GetTagged(TAG)
end
-- The road's Model such a folder is in (a road built in several stretches has one in each).
local function roadOf(folder: any): any
	local m = folder.Parent
	while m and m ~= workspace and not m:GetAttribute(RoadData.ID_ATTR) do
		m = m.Parent
	end
	return if m ~= workspace then m else nil
end
-- All that stand along the roads whose Models are in `models` ({ [model] = true }).
function Furniture.along(models: any): { any }
	local list = {}
	for _, folder in if next(models) then Furniture.folders() else {} do
		if models[roadOf(folder) or false] then
			table.move(folder:GetChildren(), 1, #folder:GetChildren(), #list + 1, list)
		end
	end
	return list
end
-- Whether inst is part of one along a road.
function Furniture.is(inst: any): boolean
	return inst:FindFirstAncestor(FOLDER) ~= nil
end

-- The models of all that's built (roads, tracks, and what's laid along them), into list: looked for in folders and groups, not in one another.
local function builtIn(folder: any, list: { any }): { any }
	for _, d in if folder then folder:GetChildren() else {} do
		if d:GetAttribute(RoadData.ID_ATTR) then
			table.insert(list, d)
		elseif d:IsA("Folder") or d:IsA("Model") then
			builtIn(d, list)
		end
	end
	return list
end

-- What finds how high the ground is at plan point q, about as high as y: the first solid thing down from a little over that that's no road or track of
-- ours, nor on one; nil: there's none within reach. (In a mirrored build too: see Mirror.)
function Furniture.under(): (any, number) -> number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = builtIn(workspace:FindFirstChild(Config.ROADS_FOLDER), {})
	for _, name in { Config.POINTS_FOLDER, Config.TEMPLATES_FOLDER } do
		table.insert(list, workspace:FindFirstChild(name))
	end
	params.FilterDescendantsInstances = list
	params.IgnoreWater = true
	return function(q: any, y: number): number?
		local p = if Mirror.active then Mirror.point(q) else q
		local from, left = Vector3.new(p.X, y + 5, p.Z), 30
		for _ = 1, 8 do
			local hit = workspace:Raycast(from, Vector3.new(0, -left, 0), params)
			if not hit then
				return nil
			elseif hit.Instance.CanCollide or hit.Instance:IsA("Terrain") then
				return hit.Position.Y
			end
			left -= from.Y - hit.Position.Y + 0.01
			from = hit.Position - Vector3.new(0, 0.01, 0)
			if left <= 0 then
				return nil
			end
		end
		return nil
	end
end

-- What else stands along roads (their stops, traffic lights, signs, tram poles), for furniture to keep clear of and not to hide. How near a piece may come to
-- a part of one, down where one walks round it (LOW studs up) and over that; to what one has to get at: a push button, a control box; and to a stop
local NEAR, OVER, LOW, BUTTON, BOX, STOP = 1.5, 0.5, 6, 3, 2, 1
-- (how high eyes are; how far before where they stop those a signal is for look at it from, and how far before a sign, and off its line; and how near before
-- it, in studs, something counts as standing right in front of it)
local EYES, BACKS, AHEAD, OFF, FRONT = 4.6, { 0, 25, 60 }, 50, { 0, 8, -8 }, 35

-- The parts of `model` one can see, each { cf, half (its size), ball }: a box or a ball.
local function partsOf(model: any): { any }
	local list = {}
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 1 then
			table.insert(list, { cf = p.CFrame, half = p.Size / 2, ball = p.ClassName == "Part" and p.Shape == Enum.PartType.Ball, name = p.Name })
		end
	end
	return list
end

-- What there is to mind, into list `out`: each { at, reach (all of it lies within so far of there, in plan), why } with a box (cf, half, near: how near one may
-- come to it low down: solid) or a line of sight (from: the face of a signal or a sign, to: toward the eyes of who it's for: sight).
local function solid(out: { any }, p: any, near: number, why: string)
	table.insert(out, { at = p.cf.Position, reach = p.half.Magnitude + near, cf = p.cf, half = p.half, near = near, why = why })
end
local function sight(out: { any }, from: any, eye: any)
	local v = eye - from
	local far = Vector3.new(v.X, 0, v.Z).Magnitude
	if far > 0.5 then
		local to = from + v * math.min(FRONT / far, 1)
		table.insert(out, { at = (from + to) / 2, reach = (to - from).Magnitude / 2, from = from, to = to, why = "hides" })
	end
end
-- What there is of add-on `one` (its record: see AddOns; model: its Model) to mind.
local function thingsOf(one: any, model: any): { any }
	local out: { any } = {}
	if one.kind == "stop" then
		-- (all of one, as long as it is along the road: nobody getting on or off walks into anything)
		local list, big: any = partsOf(model), nil
		for _, p in list do
			big = if not big or p.half.X * p.half.Y * p.half.Z > big.half.X * big.half.Y * big.half.Z then p else big
		end
		if big then
			local x = if big.half.X >= big.half.Z then big.cf.XVector else big.cf.ZVector
			x = if math.abs(x.Y) > 0.7 then big.cf.YVector else x
			local frame = CFrame.lookAt(big.cf.Position, big.cf.Position + Vector3.new(x.X, 0, x.Z))
			local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
			for _, p in list do
				for i = 0, 7 do
					local q = frame:PointToObjectSpace(p.cf * Vector3.new(p.half.X * (i % 2 * 2 - 1), p.half.Y * (i // 2 % 2 * 2 - 1), p.half.Z * (i // 4 * 2 - 1)))
					lo, hi = lo:Min(q), hi:Max(q)
				end
			end
			solid(out, { cf = frame * CFrame.new((lo + hi) / 2), half = (hi - lo) / 2 }, STOP, "stop")
		end
		return out
	end
	for _, p in partsOf(model) do
		solid(out, p, if string.find(p.name, "Button") then BUTTON elseif string.find(p.name, "^ControlBox") then BOX else NEAR, "stand")
	end
	if one.kind == "light" then
		-- (where each group's traffic stops: see TrafficLights' detection)
		local stops: { [string]: { any } } = {}
		local zones = model:FindFirstChild("DetectionParts")
		for _, a in if zones then zones:GetDescendants() else {} do
			for _, k in if a:IsA("Attachment") then { "Group", "Also" } else {} do
				local name = a:GetAttribute(k)
				if type(name) == "string" then
					stops[name] = stops[name] or {}
					table.insert(stops[name], a.WorldCFrame)
				end
			end
		end
		local ground = one.points[1].Y
		for _, m in model:GetDescendants() do
			local cf = if m:IsA("Model") then m:GetPivot() else nil
			if not cf then
				continue
			elseif m.Name == "Light" and m:GetAttribute("Group") then
				for _, at in stops[m:GetAttribute("Group")] or {} do
					for _, back in BACKS do
						local eye = at.Position - at.LookVector * back + Vector3.new(0, EYES, 0)
						if cf.LookVector:Dot(eye - cf.Position) > 1 then
							for _, up in { -1.3, 0, 1.3 } do
								sight(out, cf.Position + cf.LookVector * 0.5 + Vector3.new(0, up, 0), eye)
							end
						end
					end
				end
			elseif m.Name == "PSignal" then
				local far = cf.Position + cf.LookVector * 40
				sight(out, cf.Position + cf.LookVector * 0.4, Vector3.new(far.X, math.min(ground + EYES, cf.Position.Y), far.Z))
			elseif m.Name == "WLight" then
				for _, off in OFF do
					for _, up in { 6.5, 9, 11.3 } do
						sight(out, cf * Vector3.new(0, up, -0.5), cf * Vector3.new(off, EYES, -AHEAD))
					end
				end
			end
		end
	elseif one.kind == "sign" then
		-- (each of its plates: what of it is over one's head)
		local at = if type(one.at) == "table" and type(one.at[1]) == "table" then one.at[1].look else nil
		local v = if type(at) == "table" then Vector3.new(tonumber(at[1]) or 0, 0, tonumber(at[2]) or 0) else Vector3.zero
		v = if one.turned then one.turned:VectorToWorldSpace(v) else v
		local apart: { any } = { model:FindFirstChild("OtherSide") or false, model:FindFirstChild("SignAhead") or false }
		for half = 0, if v.Magnitude > 0.5 and one.name ~= "One Way Sign" then 2 else -1 do
			local lo: any, hi: any = nil, nil
			for _, p in if half > 0 and not apart[half] then {} else model:GetDescendants() do
				local its = if apart[1] and p:IsDescendantOf(apart[1]) then 1 elseif apart[2] and p:IsDescendantOf(apart[2]) then 2 else 0
				if p:IsA("BasePart") and p.Transparency < 1 and its == half and p.Position.Y > one.points[1].Y + 4.5 and p.Size.Magnitude > 0.8 then
					lo = if lo then lo:Min(p.Position) else p.Position
					hi = if hi then hi:Max(p.Position) else p.Position
				end
			end
			if lo then
				local way, mid = v.Unit, (lo + hi) / 2
				local out_ = way:Cross(Vector3.yAxis)
				for _, off in OFF do
					sight(out, mid - way * 0.6, Vector3.new(mid.X, one.points[1].Y + EYES, mid.Z) - way * AHEAD + out_ * off)
				end
			end
		end
	end
	return out
end

-- How deep box a (cf, half) comes into box b, `gap` studs round it: whether it does.
local function meet(a: any, b: any, gap: number): boolean
	local v = b.cf.Position - a.cf.Position
	local function parted(axis: any): boolean
		local len = axis.Magnitude
		if len < 1e-4 then
			return false
		end
		local reach = gap * len
		for _, o in { a, b } do
			reach += math.abs(o.cf.XVector:Dot(axis)) * o.half.X + math.abs(o.cf.YVector:Dot(axis)) * o.half.Y + math.abs(o.cf.ZVector:Dot(axis)) * o.half.Z
		end
		return math.abs(v:Dot(axis)) >= reach
	end
	local mine, its = { a.cf.XVector, a.cf.YVector, a.cf.ZVector }, { b.cf.XVector, b.cf.YVector, b.cf.ZVector }
	for i = 1, 3 do
		if parted(mine[i]) or parted(its[i]) then
			return false
		end
		for k = 1, 3 do
			if parted(mine[i]:Cross(its[k])) then
				return false
			end
		end
	end
	return true
end
-- Whether the line from p to q comes nearer than `gap` to part a (see partsOf).
local function crosses(a: any, p: any, q: any, gap: number): boolean
	local o, v = a.cf:PointToObjectSpace(p), a.cf:VectorToObjectSpace(q - p)
	if a.ball then
		local t = math.clamp(-o:Dot(v) / math.max(v:Dot(v), 1e-9), 0, 1)
		return (o + v * t).Magnitude < a.half.X + gap
	end
	local t0, t1 = 0, 1
	for _, k in { "X", "Y", "Z" } do
		local s, d, h = o[k], v[k], a.half[k] + gap
		if math.abs(d) < 1e-9 then
			t1 = if math.abs(s) > h then -1 else t1
		else
			local u, w = (-h - s) / d, (h - s) / d
			t0, t1 = math.max(t0, math.min(u, w)), math.min(t1, math.max(u, w))
		end
	end
	return t0 < t1
end

-- Why a piece of parts `parts` (see partsOf; in the place) can't stand at `at` (its foot) for one of `things` (see thingsOf); nil: it can. A tree's crown may
-- come nearer to them than what one walks into.
local function hinders(parts: { any }, at: any, things: { any }): string?
	local wide, high = 0, 0
	for _, p in parts do
		local v = p.cf.Position - at
		wide, high = math.max(wide, Vector3.new(v.X, 0, v.Z).Magnitude + p.half.Magnitude), math.max(high, v.Y + p.half.Magnitude)
	end
	for _, thing in things do
		local v = thing.at - at
		if v.X * v.X + v.Z * v.Z > (wide + thing.reach) ^ 2 or (thing.from and high < EYES - 0.5) then
			continue
		end
		for _, p in parts do
			if thing.from then
				if crosses(p, thing.from, thing.to, 0.4) then
					return thing.why
				end
			else
				local low = thing.cf.Position.Y - thing.half.Magnitude < at.Y + LOW and p.cf.Position.Y - p.half.Magnitude < at.Y + LOW
				local gap = if low and not p.ball then thing.near else OVER
				if p.ball then
					local q = thing.cf:PointToObjectSpace(p.cf.Position)
					local h = thing.half
					q = Vector3.new(math.max(math.abs(q.X) - h.X, 0), math.max(math.abs(q.Y) - h.Y, 0), math.max(math.abs(q.Z) - h.Z, 0))
					if q.Magnitude < p.half.X + gap then
						return thing.why
					end
				elseif meet(p, thing, gap) then
					return thing.why
				end
			end
		end
	end
	return nil
end

-- What stands along road rec already of its stops, traffic lights, signs and tram poles, for its furniture to keep clear of and not to hide: { along (stretches
-- nothing may stand in: { from, to (how far along it), side, why }: see Network), things (see thingsOf; as a mirrored build has them, in one: see Mirror) }.
function Furniture.held(rec: any): any
	local things: { any } = {}
	for _, model in builtIn(workspace:FindFirstChild(Config.ROADS_FOLDER), {}) do
		-- (only what says that road's name is read)
		local raw = model:GetAttribute(AddOns.ATTR)
		local one = if type(raw) == "string" and string.find(raw, rec.id, 1, true) then AddOns.read(model) else nil
		if one and (one.host == rec.id or (type(one.on) == "table" and table.find(one.on, rec.id))) then
			for _, thing in thingsOf(one, model) do
				if Mirror.active then
					thing.at = Mirror.point(thing.at)
					thing.cf = if thing.cf then Mirror.cframe(thing.cf) else nil
					thing.from, thing.to = thing.from and Mirror.point(thing.from), thing.to and Mirror.point(thing.to)
				end
				table.insert(things, thing)
			end
		end
	end
	return { along = {}, things = things }
end
-- Adds to those (held) what stands at the road's level crossings: stands (see Stands), and looks: { { foot (of a sign or lights), eye (of who comes up to it) } }.
function Furniture.mind(held: any, stands: { any }, looks: { any })
	for _, st in stands do
		local tall = math.max(st[7] - st[6], 1)
		solid(held.things, {
			cf = CFrame.new(st[1], st[6] + tall / 2, st[2]) * CFrame.Angles(0, st[3], 0), half = Vector3.new(st[4], tall / 2, st[5]),
		}, NEAR, "stand")
	end
	for _, look in looks do
		local v = look[2] - look[1]
		local out = Vector3.new(v.X, 0, v.Z).Unit:Cross(Vector3.yAxis)
		for _, off in { -1.3, 0, 1.3 } do
			for _, up in { 6.5, 9, 11 } do
				sight(held.things, look[1] + out * off + Vector3.new(0, up, 0), look[2])
			end
		end
	end
end
-- Why a piece of `kind` with settings `set` can't stand in `frame` for one of `things` (see held); nil: it can. known: its parts are kept in there, for the next
-- place it's tried at (seed: see build).
function Furniture.hindered(kind: string, set: any, seed: any, frame: any, things: { any }, known: any): string?
	local near = false
	for _, thing in things do
		local v = thing.at - frame.Position
		near = near or v.X * v.X + v.Z * v.Z < (thing.reach + 30) ^ 2
	end
	if not near then
		return nil
	end
	if not known.parts then
		local model = Instance.new("Model")
		Furniture.build(model, kind, CFrame.identity, set, seed, 0)
		known.parts = partsOf(model)
		model:Destroy()
	end
	local parts = {}
	for i, p in known.parts do
		parts[i] = { cf = frame * p.cf, half = p.half, ball = p.ball }
	end
	return hinders(parts, frame.Position, things)
end

-- (those that made way for each stop, traffic lights or sign since the plugin was loaded, by its id: { [piece] = { folder (it stood in), road (its Model), pivot
-- (that one's then) } })
local away: { [string]: { [any]: any } } = {}

-- Takes out whatever of the furniture along roads ids ({ [id] = true }) stands in the way of `model` (one: its record), a stop, traffic lights or a sign just
-- put in the place, or right before one of its signals. It's still its road's: it's looked for a place near by the next time the road is built. gone (optional):
-- how many went, by kind, are added to that.
function Furniture.makeWay(model: any, ids: any, one: any, gone: any?)
	local things: any = nil
	-- (and those that had before, but where their road has been built since)
	local mine: { [any]: any } = {}
	for piece, was in away[one.id or ""] or {} do
		mine[piece] = if was.folder:IsDescendantOf(workspace) then was else nil
	end
	for _, folder in Furniture.folders() do
		local road = roadOf(folder)
		if not road or not ids[road:GetAttribute(RoadData.ID_ATTR)] then
			continue
		end
		things = things or thingsOf(one, model)
		for _, piece in folder:GetChildren() do
			local at = piece:GetPivot().Position
			local near = false
			for _, thing in things do
				local v = thing.at - at
				near = near or v.X * v.X + v.Z * v.Z < (thing.reach + 30) ^ 2
			end
			if near and hinders(partsOf(piece), at, things) then
				mine[piece] = { folder = folder, road = road, pivot = road:GetPivot() }
				piece.Parent = nil
				if gone then
					gone[piece.Name] = (gone[piece.Name] or 0) + 1
				end
			end
		end
	end
	away[one.id or ""] = if next(mine) then mine else nil
end
-- Puts those that made way for something that's gone now, or has just been laid again (ids: { [its id] = true }), back where they stood, inside a recording:
-- where nothing else there is in their way, and their road hasn't been built since (then a place has been looked for already). Returns how many, by kind.
function Furniture.back(ids: any): { [string]: number }
	local out, held = {}, {} :: any
	for id in ids do
		for piece, was in away[id] or {} do
			if piece.Parent or not was.folder:IsDescendantOf(workspace) then
				continue
			end
			local road, pivot = was.road:GetAttribute(RoadData.ID_ATTR), was.road:GetPivot()
			held[road] = held[road] or Furniture.held({ id = road }).things
			if pivot ~= was.pivot then
				-- (the road has been moved, and all that stands along it)
				piece:PivotTo(pivot * was.pivot:Inverse() * piece:GetPivot())
				was.pivot = pivot
			end
			if not hinders(partsOf(piece), piece:GetPivot().Position, held[road]) then
				piece.Parent = was.folder
				out[piece.Name] = (out[piece.Name] or 0) + 1
			end
		end
	end
	return out
end
-- How many of each kind, in words (counts: by what each is built as): "2 street lamps and 1 tree"; and how many in all.
local function listed(counts: any): (string, number)
	local list, n = {}, 0
	for _, kind in Config.STREET.FURNITURE do
		local info = INFO[kind]
		local k = counts[info.model] or 0
		n += k
		table.insert(list, if k > 0 then string.format("%d %s", k, if k == 1 then info.noun else info.many) else nil)
	end
	return if #list > 1 then table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list] else list[1] or "", n
end
-- What to say of those that made way (gone: see makeWay), and how to have them again; "": none did.
function Furniture.said(gone: any): string
	local words, n = listed(gone)
	return if n == 0 then "" else string.format(" %s stood in the way, or right before it, and went. To have %s near by, where there's room, or back once this is "
		.. "gone, select the road and press Rebuild Selected Roads (their own settings).", words, if n == 1 then "it" else "them")
end
-- What to say of those that are back (see back); "": none is.
function Furniture.returned(counts: any): string
	local words, n = listed(counts)
	return if n == 0 then "" else string.format(" %s that had made way for them %s back.", words, if n == 1 then "is" else "are")
end

-- Those along roads just built (built: { { model } }, see Network) that stand on the ground, down or up to it where it isn't where it was (the ground
-- under roads has changed: see Ground).
function Furniture.settle(built: { any })
	local under: any, models = nil, {} :: any
	for _, b in built do
		models[b.model] = true
	end
	for _, piece in Furniture.along(models) do
		if piece:GetAttribute(GROUND) then
			under = under or Furniture.under()
			local at = piece:GetPivot().Position
			local y = under(at, at.Y)
			if y and math.abs(y - at.Y) > 0.03 then
				piece:PivotTo(piece:GetPivot() + Vector3.new(0, y - at.Y, 0))
			end
		end
	end
end
Furniture.GROUND = GROUND

-- Those of a city away from its streets, standing on the ground, into parent: list: { { kind, at (Vector3), look ({ x, z }: the way its front faces; nil:
-- any), set } }; floor: how high the ground is where none's found. Returns how many.
function Furniture.scatter(parent: any, list: { any }, floor: number): number
	local under = Furniture.under()
	for _, one in list do
		Config.breathe()
		local at = Vector3.new(one.at.X, under(one.at, one.at.Y) or floor, one.at.Z)
		local seed = { at.X, at.Z }
		local a = 2 * math.pi * chances(seed)()
		local look = one.look or { math.sin(a), math.cos(a) }
		local model = Instance.new("Model")
		model.Name = INFO[one.kind].model
		local frame = CFrame.lookAt(at, at + Vector3.new(look[1], 0, look[2]))
		Furniture.build(model, one.kind, frame, one.set, seed, 1.2)
		model.WorldPivot = frame
		model.Parent = parent
	end
	return #list
end

return Furniture
