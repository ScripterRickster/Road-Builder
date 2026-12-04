--[[
	Templates: Template models: the built-in presets and the templates in use (getTemplate, record, setTemplate,
	currentTemplate).
]]

local Config = require(script.Parent.Config)

local ChangeHistoryService = Config.ChangeHistoryService
local CollectionService = Config.CollectionService
local TEMPLATE_TAGS = Config.TEMPLATE_TAGS
local S = Config.S
local toColor = Config.toColor
local Tuning = Config.Tuning

--------------------------------------------------------------------------------
-- Template models
--------------------------------------------------------------------------------

local ASPHALT, WHITE, YELLOW = { 55, 55, 60 }, { 240, 240, 240 }, { 245, 195, 30 }
local PAVING, CURB, STEEL, GRASS = { 190, 190, 185 }, { 160, 160, 155 }, { 85, 85, 90 }, { 85, 115, 55 }

-- Built-in templates. The path runs along -Z through the origin at road-surface height.
-- x = lateral center, w = width, top/h = top-face height and height (omitted = road marking).
-- Parts with z/len are shorter than the template, so they repeat instead of stretching.
local PRESETS = {
	{
		name = "Two-Lane Road",
		length = 20,
		parts = {
			{ name = "Asphalt", x = 0, w = 24, top = 0, h = 1, mat = "Asphalt", color = ASPHALT },
			{ name = "EdgeLine", x = -11, w = 0.5, color = WHITE },
			{ name = "EdgeLine", x = 11, w = 0.5, color = WHITE },
			{ name = "CenterDash", x = 0, w = 0.5, color = YELLOW, z = 0, len = 8 },
		},
	},
	{
		name = "City Street",
		length = 20,
		parts = {
			{ name = "Asphalt", x = 0, w = 24, top = 0, h = 1, mat = "Asphalt", color = ASPHALT },
			{ name = "Curb", x = -12.5, w = 1, top = 0.6, h = 1.6, mat = "Concrete", color = CURB },
			{ name = "Curb", x = 12.5, w = 1, top = 0.6, h = 1.6, mat = "Concrete", color = CURB },
			{ name = "Sidewalk", x = -17, w = 8, top = 0.6, h = 1.6, mat = "Pavement", color = PAVING },
			{ name = "Sidewalk", x = 17, w = 8, top = 0.6, h = 1.6, mat = "Pavement", color = PAVING },
			{ name = "CenterLine", x = -0.45, w = 0.4, color = YELLOW },
			{ name = "CenterLine", x = 0.45, w = 0.4, color = YELLOW },
		},
		lamps = { x = 19.5, y = 0.6, spacing = 80 },
	},
	{
		name = "Four-Lane Highway",
		length = 20,
		parts = {
			{ name = "Asphalt", x = 0, w = 58, top = 0, h = 1, mat = "Asphalt", color = ASPHALT },
			{ name = "Barrier", x = 0, w = 1.5, top = 2.6, h = 3.6, mat = "Concrete", color = PAVING },
			{ name = "InnerLine", x = -3, w = 0.5, color = YELLOW },
			{ name = "InnerLine", x = 3, w = 0.5, color = YELLOW },
			{ name = "EdgeLine", x = -27, w = 0.5, color = WHITE },
			{ name = "EdgeLine", x = 27, w = 0.5, color = WHITE },
			{ name = "LaneDash", x = -15, w = 0.5, color = WHITE, z = 0, len = 8 },
			{ name = "LaneDash", x = 15, w = 0.5, color = WHITE, z = 0, len = 8 },
		},
	},
	{
		name = "Country Road",
		length = 20,
		parts = {
			{ name = "Asphalt", x = 0, w = 20, top = 0, h = 1, mat = "Asphalt", color = ASPHALT },
			{ name = "Verge", x = -13, w = 6, top = -0.15, h = 1, mat = "Grass", color = GRASS },
			{ name = "Verge", x = 13, w = 6, top = -0.15, h = 1, mat = "Grass", color = GRASS },
			{ name = "EdgeLine", x = -9, w = 0.4, color = WHITE },
			{ name = "EdgeLine", x = 9, w = 0.4, color = WHITE },
			{ name = "CenterDash", x = 0, w = 0.4, color = YELLOW, z = 0, len = 6 },
		},
	},
	{
		name = "Dirt Path",
		length = 20,
		parts = {
			{ name = "Dirt", x = 0, w = 10, top = 0, h = 1, mat = "Ground", color = { 105, 80, 55 } },
		},
	},
	{
		name = "Railway",
		length = 3,
		parts = {
			{ name = "Ballast", x = 0, w = 10, top = 0, h = 1.5, mat = "Pebble", color = { 115, 110, 105 } },
			{ name = "Rail", x = -2.5, w = 0.4, top = 1.1, h = 0.7, mat = "Metal", color = { 110, 105, 100 } },
			{ name = "Rail", x = 2.5, w = 0.4, top = 1.1, h = 0.7, mat = "Metal", color = { 110, 105, 100 } },
			{ name = "Sleeper", x = 0, w = 7.5, top = 0.4, h = 0.4, mat = "Wood", color = { 90, 65, 45 }, z = 0, len = 1.2 },
		},
	},
}

local TEMPLATE_CHOICES = {}
for _, preset in PRESETS do
	table.insert(TEMPLATE_CHOICES, preset.name)
end
table.insert(TEMPLATE_CHOICES, "Custom")

local function presetPart(parent, name, size, cf, mat, color, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material[mat]
	p.Color = toColor(color)
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

local function buildPreset(preset)
	local model = Instance.new("Model")
	model.Name = preset.name
	for _, d in preset.parts do
		local h, top = d.h or Tuning.MARK_H, d.top or Tuning.MARK_TOP
		local size = Vector3.new(d.w, h, d.len or preset.length)
		local p = presetPart(model, d.name, size, CFrame.new(d.x, top - h / 2, d.z or 0), d.mat or "SmoothPlastic", d.color)
		if not d.h then
			-- (a marking: Markings Can Collide)
			p.CanCollide = S.MarkingsCollide == true
			p.CanQuery = S.MarkingsCollide == true
			p.CastShadow = false
		elseif top <= 0 then
			p.CastShadow = false -- ground-level surface: its shadow would land under itself
		end
	end
	if preset.lamps then
		local x, y = preset.lamps.x, preset.lamps.y
		local side = math.sign(x)
		local lamp = Instance.new("Model")
		lamp.Name = "StreetLamp"
		lamp:SetAttribute("RoadSpacing", preset.lamps.spacing)
		local pole = CFrame.new(x, y + 8, 0) * CFrame.Angles(0, 0, math.pi / 2)
		presetPart(lamp, "Pole", Vector3.new(16, 0.8, 0.8), pole, "Metal", STEEL, Enum.PartType.Cylinder)
		local arm = CFrame.new(x - side * 3.5, y + 15.6, 0)
		presetPart(lamp, "Arm", Vector3.new(7, 0.4, 0.4), arm, "Metal", STEEL).CanCollide = false
		local head = CFrame.new(x - side * 6.6, y + 15.2, 0)
		presetPart(lamp, "Lamp", Vector3.new(2.2, 0.4, 1.2), head, "Neon", { 255, 236, 190 }).CanCollide = false
		lamp.WorldPivot = CFrame.new(x, y, 0)
		lamp.Parent = model
	end
	model.WorldPivot = CFrame.new()
	return model
end

local templates = {}

local function getTemplate(kind): any
	local tag = TEMPLATE_TAGS[kind]
	local t = templates[kind]
	if not (t and t.Parent and t:HasTag(tag)) then
		t = CollectionService:GetTagged(tag)[1]
		templates[kind] = t
	end
	return t
end

-- Wraps fn in one undo step; a failed fn is rolled back. Inside another recording (as when the examples build several
-- roads as one step) it's part of that one.
local function record(name, fn)
	local okNested, nested = pcall(ChangeHistoryService.IsRecordingInProgress, ChangeHistoryService)
	if okNested and nested == true then
		fn()
		return
	end
	local okBegin, id = pcall(ChangeHistoryService.TryBeginRecording, ChangeHistoryService, name)
	if not okBegin then
		id = nil
	end
	local ok, err = pcall(fn)
	if id then
		ChangeHistoryService:FinishRecording(
			id,
			if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
		)
	elseif ok then
		ChangeHistoryService:SetWaypoint(name)
	end
	if not ok then
		error(err, 0)
	end
end

-- The tag is saved with the place, so the choice survives Studio restarts.
local function setTemplate(kind, inst)
	local tag = TEMPLATE_TAGS[kind]
	record("Set Road Template", function()
		for _, old in CollectionService:GetTagged(tag) do
			old:RemoveTag(tag)
		end
		if inst then
			inst:AddTag(tag)
		end
	end)
	templates[kind] = inst
end

local function currentTemplate(): (any, any)
	if S.Template == "Custom" then
		local t: any = getTemplate("Model")
		if not t then
			error("Template is set to Custom, but no custom template model has been chosen.", 0)
		end
		return t, S.TemplateAxis
	end
	for _, preset in PRESETS do
		if preset.name == S.Template then
			-- (each built once, kept with the chosen templates under a key of its own: its markings colliding or not)
			local key = "preset:" .. preset.name .. (if S.MarkingsCollide == true then "|collide" else "")
			templates[key] = templates[key] or buildPreset(preset)
			return templates[key], "Z"
		end
	end
	error("Unknown template '" .. tostring(S.Template) .. "'.", 0)
end

return {
	ASPHALT = ASPHALT,
	WHITE = WHITE,
	YELLOW = YELLOW,
	PAVING = PAVING,
	CURB = CURB,
	STEEL = STEEL,
	GRASS = GRASS,
	TEMPLATE_CHOICES = TEMPLATE_CHOICES,
	presetPart = presetPart,
	getTemplate = getTemplate,
	record = record,
	setTemplate = setTemplate,
	currentTemplate = currentTemplate,
}
