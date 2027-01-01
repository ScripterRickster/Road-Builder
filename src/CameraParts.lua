--[[
	CameraParts: What a speed camera is made of (see Signs): SR Studios' own, as it is in their system: its pole with flange and bolts, the box with its
	supports and glass, the flash on a little pole of its own, the sign on it; and their sign that warns of it further up the road (ahead). The pieces are
	in CameraModelData, a model file written as text (tools\light_models.luau cuts them out); Studio makes them of it once a session, the first time one is
	built or previewed (ready). With Simple Parts a camera is a few plain parts with the same measures, and so is any piece of SR Studios' that can't be had:
	where Studio can't make them, or Roblox doesn't let whoever is signed in use what that piece is drawn with (why says so).

	A camera is a Model, its pivot and the foot of its pole at 0, 0, 0 on the ground, y up, its front to -z: whoever it watches comes from there, and reads its
	sign. (In SR Studios' system the sign is on the box's other side: it looks after whoever has read that.) The road is on its x side, to their left (look.side
	-1: on the other one): the flash stands there, and it and the box are turned a little toward it. It's laid out as in SR Studios' system, so that this can
	work it too:
	    SpeedCameraFull   its attributes IsSPC (true), SpeedLimit, IsBroken (false)
	      Main            (where whoever builds one puts its DetectionPart)
	        PoleStuff     in it Pole, the post
	        Camera        the box
	        Strobe        in it SCStrobe, what flashes: StrobeFlare (a SurfaceGui) and StrobeLight (a SurfaceLight), both off. Without a flash it's empty,
	                      but there: that system's script waits for it
	        PhotoEnforcedSign
	The warning sign is a Model as well, named Sign: Pole and Sign Panel, its foot at 0, 0, 0, its front to -z.
]]

local CameraModelData = require(script.Parent.CameraModelData)
local Config = require(script.Parent.Config)
local CrossingGear = require(script.Parent.CrossingGear)
local LightModels = require(script.Parent.LightModels)

local toColor = Config.toColor
local kit = CrossingGear.kit

local CameraParts: any = {}

-- how long Roblox's answers to whether the pieces may be used are waited for, in seconds
local WAIT = 6
-- how far the box and the flash are turned toward the road, in degrees; where the flash's own little pole stands; how far further out than in their system
-- the sign hangs (there its picture is inside the pole's front by a hair)
local BOX_TURN, FLASH_TURN, FLASH_AT, SIGN_OUT = 22, 20, Vector3.new(2.166, 0, -0.007), 0.03
-- (what each piece is called in a sentence, in order)
local WORDS = {
	{ "CameraPole", "pole" }, { "CameraBox", "box" }, { "CameraArm", "flash" }, { "CameraStrobe", "flash" }, { "CameraSign", "sign" },
	{ "CameraAhead", "warning sign" },
}

local METAL, CONCRETE, PLASTIC = Enum.Material.Metal, Enum.Material.Concrete, Enum.Material.SmoothPlastic
local GRAY, PAD, BOLT, STAKE = { 173, 173, 173 }, { 154, 154, 154 }, { 154, 154, 154 }, { 159, 161, 172 }
local BLACK, LENS, WHITE, PLATE, AMBER = { 17, 17, 17 }, { 44, 46, 50 }, { 248, 248, 248 }, { 150, 152, 154 }, { 255, 184, 10 }

--------------------------------------------------------------------------------
-- SR Studios' pieces (see LightModels, which does the same with their traffic lights)
--------------------------------------------------------------------------------

-- what there is, by name; whether they're made (nil: not asked for yet), and what went wrong with that
local pieces: { [string]: any } = {}
local made: boolean? = nil
local wrong: string? = nil
-- what Roblox last said of each (nil: nothing yet), which it's being asked about, whether it was given time to answer, whether somebody is being waited for
local may: { [string]: boolean } = {}
local asking: { [string]: any } = {}
local asked, busy = false, false

local function load()
	local found, service = pcall(function(): any
		return game:GetService("SerializationService" :: any)
	end)
	if not (found and service) then
		error("this version of Studio can't read model files", 0)
	end
	for _, model in service:DeserializeInstancesAsync(LightModels.decode(CameraModelData)) do
		pieces[model.Name] = model
	end
end

-- Has Studio fetch what piece `name` is drawn with, in a thread of its own: a no to any of it is a no to the piece.
local function ask(name: string)
	local mark = {}
	asking[name] = mark
	local function answered(yes: boolean?)
		if asking[name] == mark then
			asking[name] = nil
		end
		may[name] = if yes == nil then may[name] else yes
	end
	task.spawn(function()
		local no = false
		local ok = pcall(function()
			(game:GetService("ContentProvider") :: any):PreloadAsync({ pieces[name] }, function(_: any, status: any)
				if status == Enum.AssetFetchStatus.Failure then
					no = true
					answered(false)
				end
			end)
		end)
		if not no then
			answered(if ok then true else nil)
		end
	end)
end

-- Has them made, if they aren't yet, and asks whether they may be used, each till that was answered with yes (both may take a moment, WAIT at most).
-- Returns whether all of them can be had.
function CameraParts.ready(): boolean
	while busy do
		task.wait()
	end
	busy = true
	if made == nil then
		local ok, err = pcall(load)
		made = ok and pieces.CameraPole ~= nil
		if not made then
			table.clear(pieces)
			wrong = if ok then "the plugin has none" else tostring(err)
		end
	end
	local now = {}
	for name in pieces do
		if not may[name] and not asking[name] then
			table.insert(now, name)
			ask(name)
		end
	end
	local waited = 0
	local function open(): boolean
		for _, name in now do
			if asking[name] then
				return true
			end
		end
		return false
	end
	while waited < WAIT and open() do
		waited += task.wait(0.1)
	end
	asked, busy = true, false
	return CameraParts.why() == nil
end

-- What can't be had, and why, as a sentence for the status; nil: it's all there, or nobody asked for it yet.
function CameraParts.why(): string?
	if wrong then
		return string.format("SR Studios' speed camera can't be used here (%s), so a simple one is built.", wrong)
	end
	local list: { string } = {}
	for _, w in WORDS do
		if may[w[1]] == false and not table.find(list, w[2]) then
			table.insert(list, w[2])
		end
	end
	local last = table.remove(list)
	return if last then string.format("The %s%s of SR Studios' speed camera couldn't be loaded (no connection, or Roblox doesn't let this account use it), so "
		.. "that's built of simple parts. Restart Studio to try again.", if #list > 0 then table.concat(list, ", ") .. " and " else "", last) else nil
end

--------------------------------------------------------------------------------
-- The same of plain parts
--------------------------------------------------------------------------------

-- A side of a hood: `deep` at its top, nothing at its foot.
local function fin(K: any, name: string, x: number, y: number, z: number, thick: number, high: number, deep: number, color: any, material: any)
	K.block(name, x, y, z, thick, high, deep, color, material, CFrame.Angles(0, 0, math.pi)).Shape = Enum.PartType.Wedge
end

-- A sign, w by h, its middle at y, z: a camera that flashes, SPEED CAMERA under it, and PHOTO ENFORCED on amber at its foot.
local function plate(K: any, name: string, y: number, z: number, w: number, h: number)
	local p = K.block(name, 0, y, z, w, h, 0.06, PLATE, METAL)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Text"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 120
	gui.LightInfluence = 1
	-- (all of it in shares of its width, from its middle to the right and up)
	local function put(class: string, at: { number }, size: { number }, color: any, round: number?, turn: number?): any
		local f: any = Instance.new(class)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5 + at[1], 0.5 - at[2] * w / h)
		f.Size = UDim2.fromScale(size[1], size[2] * w / h)
		f.Rotation = turn or 0
		f.BorderSizePixel = 0
		if class == "TextLabel" then
			f.BackgroundTransparency = 1
			f.Font = Enum.Font.SourceSansBold
			f.TextScaled = true
			f.TextColor3 = toColor(color)
		else
			f.BackgroundColor3 = toColor(color)
		end
		if round then
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(round, 0)
			corner.Parent = f
		end
		f.Parent = gui
		return f
	end
	local half = h / w / 2
	local foot = 0.27
	put("Frame", { 0, 0 }, { 1, 2 * half }, WHITE, 0.07)
	put("Frame", { 0, 0 }, { 0.96, 2 * half - 0.04 }, BLACK, 0.055)
	put("Frame", { 0, 0 }, { 0.92, 2 * half - 0.08 }, AMBER, 0.04)
	-- (a hair over the black line round it, so that no amber shows between them)
	put("Frame", { 0, foot / 2 + 0.003 }, { 0.926, 2 * half - 0.074 - foot }, WHITE, 0.04)
	put("Frame", { 0, foot + 0.1 - half }, { 0.92, 0.12 }, WHITE)
	put("Frame", { 0, foot + 0.04 - half }, { 0.92, 0.02 }, BLACK)
	-- (the camera: its body, the bump on it, its lens, and the light it throws)
	put("Frame", { 0, 0.285 }, { 0.36, 0.2 }, BLACK, 0.12)
	put("Frame", { 0, 0.395 }, { 0.16, 0.06 }, BLACK, 0.3)
	put("Frame", { 0, 0.285 }, { 0.155, 0.155 }, WHITE, 0.5)
	put("Frame", { 0, 0.285 }, { 0.125, 0.125 }, BLACK, 0.5)
	for _, turn in { -54, -19, 19, 54 } do
		local a = math.rad(turn)
		put("Frame", { 0.215 * math.sin(a), 0.345 + 0.14 * math.cos(a) }, { 0.022, 0.075 }, BLACK, nil, turn)
	end
	put("TextLabel", { 0, 0.07 }, { 0.74, 0.29 }, BLACK).Text = "SPEED"
	put("TextLabel", { 0, -0.12 }, { 0.84, 0.29 }, BLACK).Text = "CAMERA"
	put("TextLabel", { 0, 0.04 + foot / 2 - half }, { 0.86, 0.16 }, BLACK).Text = "PHOTO ENFORCED"
	gui.Parent = p
end

-- What flashes, on the front of part p, off: as SR Studios' has it, its glare of round fields instead of pictures.
local function flash(p: any)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "StrobeFlare"
	gui.Enabled = false
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(100, 100)
	gui.LightInfluence, gui.Brightness, gui.ZOffset = 0, 10, 2
	gui.ClipsDescendants = false
	for _, e in { { "Color2", 1.4, 0.1 }, { "Glare", 3, 0.75 } } do
		local f = Instance.new("Frame")
		f.Name = e[1]
		f.AnchorPoint, f.Position, f.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(e[2], e[2])
		f.BorderSizePixel = 0
		f.BackgroundColor3, f.BackgroundTransparency = Color3.new(1, 1, 1), e[3]
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = f
		f.Parent = gui
	end
	gui.Parent = p
	local light = Instance.new("SurfaceLight")
	light.Name = "StrobeLight"
	light.Enabled = false
	light.Face = Enum.NormalId.Front
	light.Range, light.Angle, light.Brightness = 5, 180, 15
	light.Shadows = false
	light.Parent = p
end

-- Each piece of plain parts, by kit K (see CrossingGear), in the frame SR Studios' has (see tools\light_models.luau); metal: its pole's color.
local SIMPLE: { [string]: any } = {
	CameraPole = { folder = "PoleStuff", draw = function(K: any, metal: any)
		K.rod("Foot", 0, 0.1375, 0, 1.9, 0.275, PAD, CONCRETE)
		K.rod("Flange", 0, 0.3375, 0, 1.8, 0.125, metal, METAL)
		K.rod("Collar", 0, 0.67, 0, 1.225, 0.56, metal, METAL)
		for i = 0, 3 do
			local a = math.rad(45 + 90 * i)
			K.rod("Bolt", 0.75 * math.cos(a), 0.47, 0.75 * math.sin(a), 0.2, 0.2, BOLT, METAL)
		end
		K.rod("Pole", 0, 6.3, 0, 1.147, 11.84, metal, METAL)
	end },
	CameraBox = { folder = "Camera", draw = function(K: any, metal: any)
		K.rod("BoxSupport", 0, 11.02, 0, 1.275, 0.16, metal, METAL)
		K.rod("BoxSupport", 0, 11.95, 0, 1.75, 0.44, metal, METAL)
		K.block("Box", 0, 13.777, -0.01, 2.66, 3.246, 2.252, GRAY, METAL)
		K.block("BoxHood", 0, 15.445, -0.359, 2.66, 0.118, 2.951, GRAY, METAL)
		for _, e in { -1, 1 } do
			fin(K, "BoxHood", 1.249 * e, 13.767, -1.475, 0.162, 3.236, 0.706, GRAY, METAL)
		end
		K.block("BoxGlass", 0, 13.77, -1.14, 1.56, 2.2, 0.06, BLACK, PLASTIC)
		K.disc("BoxLens", 0, 14.24, -1.17, 0.96, 0.08, LENS, PLASTIC)
		K.disc("BoxLens", 0, 14.24, -1.19, 0.7, 0.08, BLACK, PLASTIC).Reflectance = 0.12
	end },
	CameraArm = { folder = "Support", draw = function(K: any, metal: any)
		local x, y = FLASH_AT.X, 10.114
		K.block("ArmPlate", 0.551, y, 0, 0.153, 0.545, 0.381, metal, METAL)
		K.tube("Arm", (0.6 + x) / 2, y, 0, 0.245, x - 0.6, metal, METAL)
		K.block("Arm", x, y, 0, 0.245, 0.245, 0.245, metal, METAL).Shape = Enum.PartType.Ball
		K.rod("Arm", x, y + 0.255, 0, 0.245, 0.51, metal, METAL)
	end },
	CameraStrobe = { folder = "Strobe", draw = function(K: any)
		K.block("Flash", 0, 11.016, 0.011, 0.768, 0.809, 0.447, GRAY, METAL)
		K.block("FlashFront", 0, 11.016, -0.222, 0.756, 0.809, 0.05, BLACK, PLASTIC)
		K.block("FlashHood", 0, 11.43, -0.43, 0.82, 0.05, 0.46, BLACK, PLASTIC)
		for _, e in { -1, 1 } do
			fin(K, "FlashHood", 0.385 * e, 11.015, -0.43, 0.05, 0.822, 0.45, BLACK, PLASTIC)
		end
		flash(K.block("SCStrobe", 0, 11.016, -0.24, 0.595, 0.637, 0.05, WHITE, PLASTIC))
	end },
	CameraSign = { draw = function(K: any)
		plate(K, "PhotoEnforcedSign", 8.103, -0.58, 2.516, 3.042)
	end },
	CameraAhead = { draw = function(K: any, metal: any?)
		K.rod("Pole", 0, 5, 0, 0.25, 10, metal or STAKE, METAL)
		plate(K, "Sign Panel", 8.222, -0.15, 2.815, 3.355)
	end },
}

--------------------------------------------------------------------------------
-- All of one
--------------------------------------------------------------------------------

local function folder(parent: any, name: string): any
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Piece `name` into parent, in frame cf, its pole's metal in color `metal` (nil: its own); theirs: SR Studios', if that can be had.
local function put(parent: any, name: string, cf: any, theirs: boolean, metal: any?)
	local own = if theirs and asked and may[name] ~= false then pieces[name] else nil
	if not own then
		local one = SIMPLE[name]
		one.draw(kit(if one.folder then folder(parent, one.folder) else parent, cf), metal or (if name ~= "CameraAhead" then GRAY else nil))
		return
	end
	local copy = own:Clone()
	for _, p in copy:GetDescendants() do
		if p:IsA("BasePart") then
			-- (a pole's metal: not its bolts, the box or the flash)
			if metal and p.Material == METAL and (p.Name == "Pole" or p.Parent.Name == "Support" or (name == "CameraPole" and p.Size.Magnitude > 0.5)) then
				p.Color = toColor(metal)
				if p:IsA("PartOperation") then
					p.UsePartColor = true
				end
			end
			p.CFrame = cf * p.CFrame
		end
	end
	for _, c in copy:GetChildren() do
		c.Parent = parent
	end
	copy:Destroy()
end

-- What look asks for: a table as build has it, or only what the models are.
local function asks(look: any): (any, boolean, any?)
	local how = if type(look) == "table" then look else { models = look }
	local c, usual = how.pole, Config.DEFAULTS.SignPostColor
	-- (as a sign's post is unless that was changed: then it's its own)
	local own = c == nil or (c[1] == usual[1] and c[2] == usual[2] and c[3] == usual[3])
	return how, how.models ~= "Simple Parts", if own then nil else c
end

-- Model as it's given out: nothing in it moves, only what `solid` says can be walked into; what of it stands in the ground (what's lowest) `deeper` studs
-- further down.
local function finish(model: any, deeper: number?, solid: (any) -> boolean): any
	local foot: any, low = nil, math.huge
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored, p.CanTouch = true, false
			p.CanCollide = solid(p)
			local cf, s = p.CFrame, p.Size / 2
			local y = cf.Y - math.abs(cf.XVector.Y) * s.X - math.abs(cf.YVector.Y) * s.Y - math.abs(cf.ZVector.Y) * s.Z
			if y < low then
				foot, low = p, y
			end
		end
	end
	if deeper and deeper > 0 then
		local cf = foot.CFrame
		foot.Size += Vector3.new(math.round(math.abs(cf.XVector.Y)), math.round(math.abs(cf.YVector.Y)), math.round(math.abs(cf.ZVector.Y))) * deeper
		foot.CFrame = cf - Vector3.new(0, deeper / 2, 0)
	end
	model.WorldPivot = CFrame.identity
	return model
end

-- A speed camera (see at the top), unparented. look: { models ("SR Studios", or "Simple Parts"), pole (its pole's color, { r, g, b }), sign, flash (false: none),
-- side (1: the road is on its x side; -1: on the other), limit (its SpeedLimit), foot (how far what it stands on goes on down, in studs) }, or models alone.
-- SR Studios' are there once ready was called; till then, and where they can't be had, it's built of simple parts.
function CameraParts.build(look: any): any
	local how, theirs, metal = asks(look)
	local side = if how.side == -1 then -1 else 1
	local function toRoad(degrees: number): any
		return CFrame.Angles(0, -side * math.rad(degrees), 0)
	end
	local model: any = Instance.new("Model")
	model.Name = "SpeedCameraFull"
	model:SetAttribute("IsSPC", true)
	model:SetAttribute("SpeedLimit", tonumber(how.limit) or 30)
	model:SetAttribute("IsBroken", false)
	local main = folder(model, "Main")
	put(main, "CameraPole", CFrame.identity, theirs, metal)
	put(main, "CameraBox", toRoad(BOX_TURN), theirs, metal)
	local strobe = folder(main, "Strobe")
	if how.flash ~= false then
		local arm = CFrame.Angles(0, if side == 1 then 0 else math.pi, 0)
		put(strobe, "CameraArm", arm, theirs, metal)
		put(strobe, "CameraStrobe", CFrame.new(arm * FLASH_AT) * toRoad(FLASH_TURN), theirs)
	end
	if how.sign ~= false then
		put(main, "CameraSign", CFrame.new(0, 0, -SIGN_OUT), theirs)
	end
	local box: any, most = nil, 0
	for _, p in main:FindFirstChild("Camera"):GetDescendants() do
		if p:IsA("BasePart") and p.Size.X * p.Size.Y * p.Size.Z > most then
			box, most = p, p.Size.X * p.Size.Y * p.Size.Z
		end
	end
	return finish(model, how.foot, function(p: any): boolean
		return p == box or p.Name == "Pole"
	end)
end

-- The sign that warns of one further up the road, unparented; look: as in build (models, pole and foot count).
function CameraParts.ahead(look: any): any
	local how, theirs, metal = asks(look)
	local model = Instance.new("Model")
	model.Name = "Sign"
	put(model, "CameraAhead", CFrame.identity, theirs, metal)
	return finish(model, how.foot, function(p: any): boolean
		return p.Name == "Pole"
	end)
end

return CameraParts
