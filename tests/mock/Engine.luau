--!nocheck
--[[
	Engine behaviour for the mock: services (Selection, ChangeHistoryService, CollectionService, HttpService, AssetService,
	InsertService, TextService), Studio's plugin objects (Plugin, toolbars and buttons, dock widgets, the plugin mouse,
	Studio settings and theme), raycasts, CSG unions and EditableImages. Each registers methods / property getters on
	its class in Instances.
]]

local serde = require("@lune/serde")
local DataTypes = require("./DataTypes")
local Instances = require("./Instances")

local K = Instances.K
local IMPL, GETTERS, SETTERS = Instances.IMPL, Instances.GETTERS, Instances.SETTERS
local Vector3, Vector2, CFrame, Color3 = DataTypes.Vector3, DataTypes.Vector2, DataTypes.CFrame, DataTypes.Color3
local typeOf = DataTypes.typeOf
local isInstance, descendants = Instances.isInstance, Instances.descendants

local Engine = {}

local function impl(c)
	IMPL[c] = IMPL[c] or {}
	return IMPL[c]
end
local function getters(c)
	GETTERS[c] = GETTERS[c] or {}
	return GETTERS[c]
end

local function worldOf(inst)
	return inst[K].world
end
local function extra(inst)
	local st = inst[K]
	st.extra = st.extra or {}
	return st.extra
end
Engine.extra = extra

--------------------------------------------------------------------------------
-- JSON as HttpService (and plugin settings) write it
--------------------------------------------------------------------------------

local function quote(s)
	return '"' .. s:gsub('[%c"\\]', function(c)
		if c == '"' then
			return '\\"'
		elseif c == "\\" then
			return "\\\\"
		elseif c == "\n" then
			return "\\n"
		elseif c == "\r" then
			return "\\r"
		elseif c == "\t" then
			return "\\t"
		end
		return string.format("\\u%04x", string.byte(c))
	end) .. '"'
end

local function encode(v, out, seen)
	local t = type(v)
	if v == nil then
		table.insert(out, "null")
	elseif t == "boolean" then
		table.insert(out, if v then "true" else "false")
	elseif t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then
			error("Can't convert to JSON: a number is NaN or infinite", 0)
		end
		if v == math.floor(v) and math.abs(v) < 2 ^ 53 then
			table.insert(out, string.format("%d", v))
		else
			table.insert(out, string.format("%.17g", v))
		end
	elseif t == "string" then
		table.insert(out, quote(v))
	elseif t == "table" and getmetatable(v) == nil then
		if seen[v] then
			error("Can't convert to JSON: a table contains itself", 0)
		end
		seen[v] = true
		local n, count = #v, 0
		for _ in v do
			count += 1
		end
		if count == n then
			table.insert(out, "[")
			for i = 1, n do
				if i > 1 then
					table.insert(out, ",")
				end
				encode(v[i], out, seen)
			end
			table.insert(out, "]")
		else
			local keys = {}
			for k in v do
				if type(k) ~= "string" then
					error("Can't convert to JSON: a table mixes array and dictionary keys", 0)
				end
				table.insert(keys, k)
			end
			table.sort(keys)
			table.insert(out, "{")
			for i, k in keys do
				if i > 1 then
					table.insert(out, ",")
				end
				table.insert(out, quote(k))
				table.insert(out, ":")
				encode(v[k], out, seen)
			end
			table.insert(out, "}")
		end
		seen[v] = nil
	else
		error("Can't convert to JSON: " .. typeOf(v), 0)
	end
end

function Engine.jsonEncode(v)
	local out = {}
	encode(v, out, {})
	return table.concat(out)
end
function Engine.jsonDecode(s)
	return serde.decode("json", s)
end
local function deepCopy(v)
	if v == nil then
		return nil
	end
	return Engine.jsonDecode(Engine.jsonEncode(v))
end

--------------------------------------------------------------------------------
-- DataModel and services
--------------------------------------------------------------------------------

local SP = impl("ServiceProvider")
function SP.GetService(self, name)
	local world = worldOf(self)
	local s = world.services[name]
	if s then
		return s
	end
	local cls = Instances.classInfo(name)
	if not (cls and cls.service) then
		error(string.format("'%s' is not a valid Service name", tostring(name)), 2)
	end
	s = Instances.create(world, name, true)
	Instances.rawSet(s, "Name", name)
	Instances.reparent(s, self, nil, true)
	world.services[name] = s
	if world.onService then
		world.onService(name, s)
	end
	return s
end
SP.getService = SP.GetService
SP.service = SP.GetService
function SP.FindService(self, name)
	return worldOf(self).services[name]
end
getters("DataModel").Workspace = function(inst)
	return worldOf(inst).workspace
end

-- Selection
local Sel = impl("Selection")
function Sel.Get(self)
	return table.clone(worldOf(self).selection)
end
function Sel.Set(self, list)
	local world = worldOf(self)
	local kept = {}
	for _, o in list do
		if not isInstance(o) then
			error("Selection:Set expects a table of Instances", 2)
		end
		if o:IsDescendantOf(world.game) and not table.find(kept, o) then
			table.insert(kept, o)
		end
	end
	world.selection = kept
	Instances.signalFor(self, self[K], "SelectionChanged"):_fire()
end
function Sel.Add(self, list)
	local cur = Sel.Get(self)
	for _, o in list do
		table.insert(cur, o)
	end
	Sel.Set(self, cur)
end
function Sel.Remove(self, list)
	local cur = {}
	for _, o in Sel.Get(self) do
		if not table.find(list, o) then
			table.insert(cur, o)
		end
	end
	Sel.Set(self, cur)
end

-- ChangeHistoryService: recordings become undo steps; Cancel rolls one back; Undo / Redo replay them
local CHS = impl("ChangeHistoryService")
function CHS.TryBeginRecording(self, name, displayName)
	local h = worldOf(self).history
	if h.recording then
		return nil
	end
	h.nextId += 1
	h.recording = { id = "Recording" .. h.nextId, name = name, changes = {} }
	return h.recording.id
end
function CHS.IsRecordingInProgress(self, id)
	local h = worldOf(self).history
	if id == nil then
		return h.recording ~= nil
	end
	return h.recording ~= nil and h.recording.id == id
end
function CHS.FinishRecording(self, id, op, finalOptions)
	local h = worldOf(self).history
	local rec = h.recording
	if not rec or rec.id ~= id then
		error("FinishRecording: no recording " .. tostring(id) .. " in progress", 2)
	end
	h.recording = nil
	local name = op and op.Name or "Commit"
	if name == "Cancel" then
		Instances.revert(rec.changes)
		h.cancelled += 1
	elseif name == "Append" and #h.undo > 0 then
		table.move(rec.changes, 1, #rec.changes, #h.undo[#h.undo].changes + 1, h.undo[#h.undo].changes)
	elseif #rec.changes > 0 then
		table.insert(h.undo, { name = rec.name, changes = rec.changes })
		h.redo = {}
	end
end
function CHS.SetWaypoint(self, name)
	local h = worldOf(self).history
	if #h.pending > 0 then
		table.insert(h.undo, { name = name, changes = h.pending })
		h.pending = {}
		h.redo = {}
	end
end
function CHS.Undo(self)
	local h = worldOf(self).history
	if #h.pending > 0 then
		CHS.SetWaypoint(self, "(unrecorded)")
	end
	local step = table.remove(h.undo)
	if step then
		Instances.revert(step.changes)
		table.insert(h.redo, step)
		Instances.signalFor(self, self[K], "OnUndo"):_fire(step.name)
	end
end
function CHS.Redo(self)
	local h = worldOf(self).history
	local step = table.remove(h.redo)
	if step then
		Instances.replay(step.changes)
		table.insert(h.undo, step)
		Instances.signalFor(self, self[K], "OnRedo"):_fire(step.name)
	end
end
function CHS.GetCanUndo(self)
	return #worldOf(self).history.undo > 0
end
function CHS.GetCanRedo(self)
	return #worldOf(self).history.redo > 0
end
function CHS.ResetWaypoints(self)
	local h = worldOf(self).history
	h.undo, h.redo, h.pending = {}, {}, {}
end
function CHS.SetEnabled() end

-- CollectionService
local CS = impl("CollectionService")
function CS.GetTagged(self, tag)
	local out = {}
	for _, d in descendants(worldOf(self).game, {}) do
		local tags = d[K].tags
		if tags and table.find(tags, tag) then
			table.insert(out, d)
		end
	end
	return out
end
function CS.HasTag(self, inst, tag)
	return inst:HasTag(tag)
end
function CS.AddTag(self, inst, tag)
	inst:AddTag(tag)
end
function CS.RemoveTag(self, inst, tag)
	inst:RemoveTag(tag)
end
function CS.GetTags(self, inst)
	return inst:GetTags()
end
function CS.GetAllTags(self)
	local set, out = {}, {}
	for _, d in descendants(worldOf(self).game, {}) do
		for _, t in d[K].tags or {} do
			if not set[t] then
				set[t] = true
				table.insert(out, t)
			end
		end
	end
	return out
end
function CS.GetInstanceAddedSignal(self, tag)
	return Instances.signalFor(self, self[K], "InstanceAdded:" .. tag)
end
function CS.GetInstanceRemovedSignal(self, tag)
	return Instances.signalFor(self, self[K], "InstanceRemoved:" .. tag)
end

-- HttpService
local HS = impl("HttpService")
function HS.JSONEncode(self, v)
	return Engine.jsonEncode(v)
end
function HS.JSONDecode(self, s)
	if type(s) ~= "string" then
		error("Can't parse JSON", 2)
	end
	local ok, v = pcall(Engine.jsonDecode, s)
	if not ok then
		error("Can't parse JSON", 2)
	end
	return v
end
function HS.GenerateGUID(self, wrap)
	local world = worldOf(self)
	world.guid += 1
	local g = (world.guids and world.guids[world.guid])
		or string.format("%08X-0000-4000-8000-%012X", 0x5EED0000 + world.guid, world.guid)
	return if wrap == false then g else "{" .. g .. "}"
end
function HS.UrlEncode(self, s)
	return (s:gsub("[^%w%-_%.~]", function(c)
		return string.format("%%%02X", string.byte(c))
	end))
end

-- TextService: text as wide as half its size a character
local TS = impl("TextService")
function TS.GetTextSize(self, text, size, font, frame)
	local lines, longest = 0, 0
	for line in (text .. "\n"):gmatch("(.-)\n") do
		lines += 1
		longest = math.max(longest, #line)
	end
	local w = longest * size * 0.5
	if frame and frame.X > 0 then
		w = math.min(w, frame.X)
	end
	return Vector2.new(w, lines * size)
end

--------------------------------------------------------------------------------
-- AssetService / InsertService: images, uploads and meshes
--------------------------------------------------------------------------------

local AS = impl("AssetService")
function AS.CreateEditableImage(self, options)
	local size = (options and options.Size) or Vector2.new(512, 512)
	local w, h = math.floor(size.X), math.floor(size.Y)
	if w < 1 or h < 1 or w > 1024 or h > 1024 then
		error("EditableImage size must be between 1 and 1024 in each direction", 2)
	end
	local img = Instances.create(worldOf(self), "EditableImage", true)
	local e = extra(img)
	e.w, e.h = w, h
	e.pixels = buffer.create(w * h * 4)
	return img
end
getters("EditableImage").Size = function(inst)
	local e = extra(inst)
	return Vector2.new(e.w, e.h)
end
local EI = impl("EditableImage")
function EI.DrawRectangle(self, position, size, color, transparency, combineType)
	local e = extra(self)
	if e.destroyed then
		error("EditableImage was destroyed", 2)
	end
	local x0, y0 = math.max(math.floor(position.X), 0), math.max(math.floor(position.Y), 0)
	local x1, y1 = math.min(math.floor(position.X + size.X), e.w), math.min(math.floor(position.Y + size.Y), e.h)
	local r, g, b = math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255)
	local a = math.round((1 - transparency) * 255)
	local blend = combineType and combineType.Name == "BlendSourceOver"
	local px = e.pixels
	for y = y0, y1 - 1 do
		for x = x0, x1 - 1 do
			local o = (y * e.w + x) * 4
			if blend then
				local sa = a / 255
				buffer.writeu8(px, o, math.round(r * sa + buffer.readu8(px, o) * (1 - sa)))
				buffer.writeu8(px, o + 1, math.round(g * sa + buffer.readu8(px, o + 1) * (1 - sa)))
				buffer.writeu8(px, o + 2, math.round(b * sa + buffer.readu8(px, o + 2) * (1 - sa)))
				buffer.writeu8(px, o + 3, math.max(a, buffer.readu8(px, o + 3)))
			else
				buffer.writeu8(px, o, r)
				buffer.writeu8(px, o + 1, g)
				buffer.writeu8(px, o + 2, b)
				buffer.writeu8(px, o + 3, a)
			end
		end
	end
end
function EI.WritePixelsBuffer(self, position, size, buf)
	local e = extra(self)
	local x0, y0, w, h = math.floor(position.X), math.floor(position.Y), math.floor(size.X), math.floor(size.Y)
	for y = 0, h - 1 do
		buffer.copy(e.pixels, ((y0 + y) * e.w + x0) * 4, buf, y * w * 4, w * 4)
	end
end
function EI.ReadPixelsBuffer(self, position, size)
	local e = extra(self)
	local x0, y0, w, h = math.floor(position.X), math.floor(position.Y), math.floor(size.X), math.floor(size.Y)
	local out = buffer.create(w * h * 4)
	for y = 0, h - 1 do
		buffer.copy(out, y * w * 4, e.pixels, ((y0 + y) * e.w + x0) * 4, w * 4)
	end
	return out
end
function EI.Destroy(self)
	extra(self).destroyed = true
end

function AS.CreateAssetAsync(self, object, assetType, params)
	local world = worldOf(self)
	world.nextAssetId += 1
	local id = world.nextAssetId
	local e = isInstance(object) and object[K].extra
	world.assets[id] = {
		type = assetType and assetType.Name,
		name = params and params.Name,
		w = e and e.w,
		h = e and e.h,
		pixels = e and e.pixels and buffer.fromstring(buffer.tostring(e.pixels)),
	}
	return world.Enum.CreateAssetResult.Success, id
end

local function meshPart(world, uri, collision, render)
	local p = Instances.create(world, "MeshPart", true)
	local st = p[K]
	st.p.MeshId = uri
	st.p.MeshContent = DataTypes.Content.fromUri(uri)
	if collision then
		st.p.CollisionFidelity = collision
	end
	if render then
		st.p.RenderFidelity = render
	end
	st.p.Size = Vector3.new(4, 1, 4)
	extra(p).meshSize = Vector3.new(4, 1, 4)
	return p
end
function AS.CreateMeshPartAsync(self, content, options)
	local uri = if type(content) == "string" then content else content.Uri
	if type(uri) ~= "string" or uri == "" then
		error("CreateMeshPartAsync: no mesh content", 2)
	end
	return meshPart(worldOf(self), uri, options and options.CollisionFidelity, options and options.RenderFidelity)
end
impl("InsertService").CreateMeshPartAsync = function(self, uri, collision, render)
	return meshPart(worldOf(self), uri, collision, render)
end
getters("MeshPart").MeshSize = function(inst, st)
	return (st.extra and st.extra.meshSize) or st.p.Size or Vector3.new(4, 1, 2)
end

--------------------------------------------------------------------------------
-- CSG unions: the union keeps the pieces it was made of (for raycasts, snapshots and pictures)
--------------------------------------------------------------------------------

local function shapeOf(p)
	local st = p[K]
	local c = st.cls.name
	if c == "Part" then
		local s = st.p.Shape
		return if s then s.Name else "Block"
	elseif c == "WedgePart" then
		return "Wedge"
	elseif c == "CornerWedgePart" then
		return "CornerWedge"
	end
	return "Block"
end
Engine.shapeOf = shapeOf

local function piecesOf(p)
	local st = p[K]
	if st.extra and st.extra.pieces then
		return st.extra.pieces
	end
	return { {
		shape = shapeOf(p),
		cf = Instances.partCFrame(p),
		size = Instances.partSize(p),
		color = st.p.Color or Color3.fromRGB(163, 162, 165),
	} }
end
Engine.piecesOf = piecesOf

impl("BasePart").UnionAsync = function(self, others, collision, render)
	local world = worldOf(self)
	local all = { self }
	for _, o in others do
		if not (isInstance(o) and o:IsA("BasePart")) then
			error("UnionAsync: every part must be a BasePart", 2)
		end
		table.insert(all, o)
	end
	local pieces = {}
	for _, p in all do
		if p:IsA("MeshPart") then
			error("UnionAsync: MeshParts can't be unioned", 2)
		end
		for _, piece in piecesOf(p) do
			table.insert(pieces, piece)
		end
	end
	local frame = Instances.partCFrame(self).Rotation
	local inv = frame:Inverse()
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, piece in pieces do
		local s = piece.size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local c = inv * (piece.cf * Vector3.new(sx * s.X, sy * s.Y, sz * s.Z))
					lo, hi = lo:Min(c), hi:Max(c)
				end
			end
		end
	end
	local u = Instances.create(world, "UnionOperation", true)
	local ust = u[K]
	ust.p.CFrame = frame + frame * ((lo + hi) / 2)
	ust.p.Size = hi - lo
	ust.p.Color = self[K].p.Color
	ust.p.Material = self[K].p.Material
	ust.p.Transparency = self[K].p.Transparency
	if collision then
		ust.p.CollisionFidelity = collision
	end
	extra(u).pieces = pieces
	world.unions += 1
	return u
end

--------------------------------------------------------------------------------
-- Raycasts against parts (blocks, wedges, cylinders, balls; anything else by its box)
--------------------------------------------------------------------------------

-- planes { nx, ny, nz, d }: inside where n . p <= d (+ eps: a hair's tolerance, for checks across seams)
local function convexHit(planes, ox, oy, oz, dx, dy, dz, eps)
	eps = eps or 0
	local tin, tout, nin = -math.huge, math.huge, nil
	for _, pl in planes do
		local nd = pl[1] * dx + pl[2] * dy + pl[3] * dz
		local dist = pl[4] + eps - (pl[1] * ox + pl[2] * oy + pl[3] * oz)
		if math.abs(nd) < 1e-12 then
			if dist < 0 then
				return nil
			end
		else
			local t = dist / nd
			if nd < 0 then
				if t > tin then
					tin, nin = t, pl
				end
			else
				tout = math.min(tout, t)
			end
		end
	end
	if tin > tout or tin < 0 or not nin then
		return nil
	end
	return tin, nin
end

local CYL_SIDES = 24
local function planesFor(shape, s)
	local hx, hy, hz = s.X / 2, s.Y / 2, s.Z / 2
	if shape == "Wedge" then
		local m = math.sqrt(hz * hz + hy * hy)
		return {
			{ 1, 0, 0, hx }, { -1, 0, 0, hx }, { 0, -1, 0, hy }, { 0, 0, 1, hz }, { 0, 1, 0, hy }, { 0, 0, -1, hz },
			{ 0, hz / m, -hy / m, 0 },
		}
	elseif shape == "Cylinder" then
		local r = math.min(hy, hz)
		local planes = { { 1, 0, 0, hx }, { -1, 0, 0, hx } }
		for i = 0, CYL_SIDES - 1 do
			local a = i / CYL_SIDES * 2 * math.pi
			table.insert(planes, { 0, math.cos(a), math.sin(a), r })
		end
		return planes
	end
	return { { 1, 0, 0, hx }, { -1, 0, 0, hx }, { 0, 1, 0, hy }, { 0, -1, 0, hy }, { 0, 0, 1, hz }, { 0, 0, -1, hz } }
end
Engine.planesFor = planesFor

local function pieceHit(piece, origin, dir, eps)
	local inv = piece.cf:Inverse()
	local o = inv * origin
	local d = inv:VectorToWorldSpace(dir)
	if piece.shape == "Ball" then
		local r = math.min(piece.size.X, piece.size.Y, piece.size.Z) / 2 + (eps or 0)
		local b = o.X * d.X + o.Y * d.Y + o.Z * d.Z
		local a = d.X * d.X + d.Y * d.Y + d.Z * d.Z
		local c = o.X * o.X + o.Y * o.Y + o.Z * o.Z - r * r
		local disc = b * b - a * c
		if disc < 0 or c < 0 then
			return nil
		end
		local t = (-b - math.sqrt(disc)) / a
		if t < 0 then
			return nil
		end
		local p = o + d * t
		return t, piece.cf:VectorToWorldSpace(p.Unit)
	end
	local t, pl = convexHit(planesFor(piece.shape, piece.size), o.X, o.Y, o.Z, d.X, d.Y, d.Z, eps)
	if not t then
		return nil
	end
	return t, piece.cf:VectorToWorldSpace(Vector3.new(pl[1], pl[2], pl[3]))
end
Engine.pieceHit = pieceHit

local W = impl("WorldRoot")
function W.Raycast(self, origin, direction, params)
	local world = worldOf(self)
	local include = false
	local list = {}
	if params then
		include = params.FilterType ~= nil and (params.FilterType.Name == "Include" or params.FilterType.Name == "Whitelist")
		list = params.FilterDescendantsInstances or {}
	end
	local function listed(p)
		for _, f in list do
			if p == f or p:IsDescendantOf(f) then
				return true
			end
		end
		return false
	end
	local best, bestT, bestN
	for _, d in descendants(self, {}) do
		local st = d[K]
		if st.cls.isA.BasePart and st.p.CanQuery ~= false and listed(d) == include then
			for _, piece in piecesOf(d) do
				local t, n = pieceHit(piece, origin, direction)
				if t and t <= 1 and (not bestT or t < bestT) then
					best, bestT, bestN = d, t, n
				end
			end
		end
	end
	if not best then
		return nil
	end
	return DataTypes.newRaycastResult(best, origin + direction * bestT, bestN, best.Material, bestT * direction.Magnitude)
end

--------------------------------------------------------------------------------
-- Studio: the plugin, its toolbar, widgets and mouse; settings() and the theme
--------------------------------------------------------------------------------

local PL = impl("Plugin")
function PL.CreateToolbar(self, name)
	local world = worldOf(self)
	local tb = Instances.create(world, "PluginToolbar", true)
	Instances.rawSet(tb, "Name", name)
	table.insert(world.toolbars, tb)
	return tb
end
impl("PluginToolbar").CreateButton = function(self, id, tooltip, icon, text)
	local world = worldOf(self)
	local b = Instances.create(world, "PluginToolbarButton", true)
	Instances.rawSet(b, "Name", id)
	local e = extra(b)
	e.tooltip, e.icon, e.text, e.active = tooltip, icon, text, false
	table.insert(world.toolbarButtons, b)
	return b
end
impl("PluginToolbarButton").SetActive = function(self, active)
	extra(self).active = active == true
end
function PL.CreateDockWidgetPluginGui(self, id, info)
	local world = worldOf(self)
	if world.widgets[id] then
		error(string.format("A plugin gui with id %s already exists", id), 2)
	end
	local w = Instances.create(world, "DockWidgetPluginGui", true)
	local st = w[K]
	st.p.Name = id
	st.p.Enabled = info.InitialEnabled == true
	extra(w).absSize = Vector2.new(math.max(info.FloatingXSize, 1), math.max(info.FloatingYSize, 1))
	extra(w).info = info
	Instances.reparent(w, world.pluginGuiService, nil, true)
	world.widgets[id] = w
	return w
end
function PL.GetMouse(self)
	local world = worldOf(self)
	if not world.mouse then
		local m = Instances.create(world, "PluginMouse", true)
		extra(m).unitRay = DataTypes.Ray.new(Vector3.new(0, 500, 0), Vector3.new(0, -1, 0))
		world.mouse = m
	end
	return world.mouse
end
function PL.Activate(self, exclusive)
	local world = worldOf(self)
	world.activated = true
	world.exclusiveMouse = exclusive == true
end
function PL.Deactivate(self)
	local world = worldOf(self)
	if world.activated then
		world.activated = false
		Instances.signalFor(self, self[K], "Deactivation"):_fire()
	end
end
function PL.IsActivated(self)
	return worldOf(self).activated == true
end
function PL.GetSetting(self, key)
	return deepCopy(worldOf(self).pluginSettings[key])
end
function PL.SetSetting(self, key, value)
	worldOf(self).pluginSettings[key] = deepCopy(value)
end
getters("Mouse").UnitRay = function(inst)
	return extra(inst).unitRay
end
getters("Mouse").Hit = function(inst)
	local ray = extra(inst).unitRay
	local hit = worldOf(inst).workspace:Raycast(ray.Origin, ray.Direction * 5000)
	return CFrame.new(if hit then hit.Position else ray.Origin + ray.Direction * 5000)
end
getters("Mouse").Target = function(inst)
	local ray = extra(inst).unitRay
	local hit = worldOf(inst).workspace:Raycast(ray.Origin, ray.Direction * 5000)
	return hit and hit.Instance
end

getters("Studio").Theme = function(inst)
	return worldOf(inst).studioTheme
end
impl("StudioTheme").GetColor = function(self, color, modifier)
	-- (a fixed colour per guide colour and modifier: tests compare runs, not looks)
	local v = (color and color.Value or 0) * 7 + (modifier and modifier.Value or 0) * 3
	return Color3.fromRGB(40 + (v * 37) % 180, 40 + (v * 53) % 180, 40 + (v * 71) % 180)
end

local TB = impl("TextBox")
function TB.CaptureFocus(self)
	extra(self).focused = true
	Instances.signalFor(self, self[K], "Focused"):_fire()
end
function TB.ReleaseFocus(self, submitted)
	if extra(self).focused then
		extra(self).focused = false
		Instances.signalFor(self, self[K], "FocusLost"):_fire(submitted == true, nil)
	end
end
function TB.IsFocused(self)
	return extra(self).focused == true
end

return Engine
