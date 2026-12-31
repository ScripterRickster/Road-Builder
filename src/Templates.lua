--[[
	Templates: Template models: the built-in presets and the templates in use (getTemplate, record, setTemplate,
	currentTemplate).
]]

local Config = require(script.Parent.Config)

local ChangeHistoryService = Config.ChangeHistoryService
local CollectionService = Config.CollectionService
local TEMPLATE_TAGS = Config.TEMPLATE_TAGS
local OWN_KEYS = Config.OWN_KEYS
local HttpService = game:GetService("HttpService")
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

-- A model of yours in use as a template has a tag saying of which kind (TEMPLATE_TAGS), and an id (OWN_ID), kept with the
-- place. A road built from one keeps its id (OWN_KEYS), so it's built again from that one, whichever is in use by then; one built
-- from a mesh's ID instead, with none in use, NO_OWN: from that again (BY_ID: the settings with it).
local OWN_TAG, OWN_ID = "RoadBuilder_Own", "RoadBuilderOwnId"
local NO_OWN, BY_ID = "-", { Road = "RoadMeshId", Marking = "MarkingMeshId" }

-- (whether inst is one, not a piece of a road built from it: those built before it was seen to had its tags, see plain)
local function yours(inst: any): boolean
	local m = inst.Parent
	while m and m ~= game do
		if m:GetAttribute("RoadBuilderId") then
			return false
		end
		m = m.Parent
	end
	return true
end
local byId: { [string]: any } = {}
local function ownOf(id: string): any
	local t = byId[id]
	if t and t:IsDescendantOf(game) and t:GetAttribute(OWN_ID) == id then
		return t
	end
	byId[id] = nil
	for _, inst in CollectionService:GetTagged(OWN_TAG) do
		if inst:GetAttribute(OWN_ID) == id and yours(inst) then
			byId[id] = inst
			return inst
		end
	end
	return nil
end

-- The model of yours of this kind the settings in force are for: the one a road was built from (where it's still in the place),
-- else the one in use now; nil: none.
local function getTemplate(kind): any
	local own = S[OWN_KEYS[kind]]
	if own == NO_OWN then
		return nil
	elseif type(own) == "string" and own ~= "" then
		local t = ownOf(own)
		if t then
			return t
		end
	end
	local tag = TEMPLATE_TAGS[kind]
	local t = templates[kind]
	if not (t and t:IsDescendantOf(game) and t:HasTag(tag)) then
		t = nil
		for _, inst in CollectionService:GetTagged(tag) do
			if yours(inst) then
				t = inst
				break
			end
		end
		templates[kind] = t
	end
	return t
end

-- copy, of a model of yours, made plain: nothing on it says it's the one in use.
local function plain(copy: any): any
	for _, tag in { OWN_TAG, TEMPLATE_TAGS.Road, TEMPLATE_TAGS.Marking, TEMPLATE_TAGS.Model, TEMPLATE_TAGS.Barrier, TEMPLATE_TAGS.Bridge,
		TEMPLATE_TAGS.Tunnel } do
		copy:RemoveTag(tag)
	end
	copy:SetAttribute(OWN_ID, nil)
	return copy
end

-- Settings `set`, for a road about to be built, with the ids of the models of yours it's built from (those it has already
-- stay); what gives one to those in use with none yet, to do in the build's undo step; and the kinds of those it had that
-- aren't in the place any more (it's built from the one in use now instead).
local function keepOwn(set: any): (any, () -> (), { string })
	local out, gone = table.clone(set), {}
	local wanted: { [string]: boolean } = {}
	for key, kind in Config.OWN_WANTED do
		wanted[kind] = wanted[kind] or set[key] == true or set[key] == "Custom"
	end
	wanted.Model = wanted.Model and set.Style == "Model Template"
	wanted.Barrier = wanted.Barrier and set.Style ~= "Model Template"
	local fresh: { [any]: string } = {}
	for kind, key in OWN_KEYS do
		if set[key] == nil and not wanted[kind] then
			continue
		elseif not wanted[kind] then
			out[key] = ""
		elseif set[key] == NO_OWN and BY_ID[kind] and string.match(tostring(set[BY_ID[kind]]), "%S") then
			continue
		elseif (set[key] or "") == "" or not ownOf(set[key]) then
			if (set[key] or "") ~= "" and set[key] ~= NO_OWN then
				table.insert(gone, kind)
			end
			local tag = TEMPLATE_TAGS[kind]
			local t = templates[kind]
			if not (t and t:IsDescendantOf(game) and t:HasTag(tag)) then
				t = getTemplate(kind)
			end
			local id = t and (fresh[t] or t:GetAttribute(OWN_ID))
			-- (none yet, or one another has: it's a copy of that)
			if t and (type(id) ~= "string" or id == "" or (not fresh[t] and ownOf(id) ~= t)) then
				id = HttpService:GenerateGUID(false)
				fresh[t] = id
			end
			-- (none in use either: the built-in kind stands in for it, see below)
			local was = if (set[key] or "") ~= NO_OWN then set[key] or "" else ""
			out[key] = id or (if BY_ID[kind] and (was == "" or string.match(tostring(set[BY_ID[kind]]), "%S")) then NO_OWN else was)
		end
	end
	return out, function()
		for t, id in fresh do
			t:SetAttribute(OWN_ID, id)
			t:AddTag(OWN_TAG)
			byId[id] = t
		end
	end, gone
end

-- A road built from a model of yours that isn't in the place any more, with none of that kind in use either: the built-in kind
-- stands in for it as it's built (the road keeps its settings as they were).
local BUILT_IN: { [string]: any } = {
	RoadMesh = false, MarkingMesh = false, BarrierType = "Concrete", MedianBarrierType = "Concrete",
	BridgeType = Config.DEFAULTS.BridgeType, TunnelType = Config.DEFAULTS.TunnelType,
}
table.insert(Config.standIns, function(set: any)
	for key, kind in Config.OWN_WANTED do
		local id = set[OWN_KEYS[kind]]
		if BUILT_IN[key] ~= nil and (set[key] == true or set[key] == "Custom") and type(id) == "string" and id ~= "" and id ~= NO_OWN
			and not getTemplate(kind) and not (BY_ID[kind] and string.match(tostring(set[BY_ID[kind]]), "%S")) then
			set[key] = BUILT_IN[key]
		end
	end
end)

-- The kinds of model of yours a road with settings `set` was built from that aren't in the place any more.
local function missing(set: any): { string }
	local gone = {}
	local wanted: { [string]: boolean } = {}
	for key, kind in Config.OWN_WANTED do
		wanted[kind] = wanted[kind] or set[key] == true or set[key] == "Custom"
	end
	-- (and has any of that kind)
	wanted.Barrier = wanted.Barrier and (set.LeftBarrier == true or set.RightBarrier == true or set.MedianBarrier == true)
	wanted.Bridge = wanted.Bridge and (set.BridgeWhole == true or set.AutoBridges == true)
	wanted.Tunnel = wanted.Tunnel and (set.TunnelWhole == true or set.AutoTunnels == true)
	for kind, key in OWN_KEYS do
		local id = set[key]
		if wanted[kind] and type(id) == "string" and id ~= "" and id ~= NO_OWN and not ownOf(id)
			and (kind == "Model") == (set.Style == "Model Template") then
			table.insert(gone, kind)
		end
	end
	table.sort(gone)
	return gone
end

-- The last step there is to undo, by its name; nil where there's none, or Studio doesn't say.
local function lastStep(): string?
	local ok, can, name = pcall(ChangeHistoryService.GetCanUndo, ChangeHistoryService)
	return if ok and can == true and type(name) == "string" and name ~= "" then name else nil
end

-- Wraps fn in one undo step; a failed fn is rolled back (one Studio stopped part way too: see Config.during). Inside
-- another recording (as when the examples build several roads as one step) it's part of that one. onto: part of the step of that name (what
-- that was still waiting for: see lastStep), as long as that's the last one still; one of its own otherwise.
local function record(name, fn, onto: string?)
	local okNested, nested = pcall(ChangeHistoryService.IsRecordingInProgress, ChangeHistoryService)
	if okNested and nested == true then
		fn()
		return
	end
	local part = onto ~= nil and lastStep() == onto
	local okBegin, id = pcall(ChangeHistoryService.TryBeginRecording, ChangeHistoryService, name)
	if not okBegin then
		id = nil
	end
	local left = id
	local function finish(how: any)
		if left then
			local mine = left
			left = nil
			ChangeHistoryService:FinishRecording(mine, how)
		end
	end
	Config.during(function()
		finish(Enum.FinishRecordingOperation.Cancel)
	end, function()
		fn()
		if id then
			finish(if part then Enum.FinishRecordingOperation.Append else Enum.FinishRecordingOperation.Commit)
		else
			ChangeHistoryService:SetWaypoint(name)
		end
	end)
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

-- (looks for the ones chosen afresh: what was, undone)
local function forget()
	for kind in TEMPLATE_TAGS do
		templates[kind] = nil
	end
end

local function currentTemplate(): (any, any)
	if S.Template == "Custom" then
		local t: any = getTemplate("Model")
		if not t and (S[OWN_KEYS.Model] or "") ~= "" then
			error("A road here was built from a template model of yours that isn't in the place any more, and none is in use: put it back "
				.. "(Undo), or pick one (Use Selected As Custom Template, Road > Size And Surface), and try again.", 0)
		elseif not t then
			error("Template is set to Custom, but no custom template model has been chosen.", 0)
		end
		return t, S.TemplateAxis
	end
	for _, preset in PRESETS do
		if preset.name == S.Template then
			-- (each built once, kept with the chosen templates under a key of its own: its markings as thick, as high and
			-- colliding or not)
			local key = string.format("preset:%s|%g|%g|%s", preset.name, Tuning.MARK_H, Tuning.MARK_TOP, tostring(S.MarkingsCollide == true))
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
	lastStep = lastStep,
	setTemplate = setTemplate,
	ownOf = ownOf,
	NO_OWN = NO_OWN,
	keepOwn = keepOwn,
	missing = missing,
	plain = plain,
	forget = forget,
	currentTemplate = currentTemplate,
}
