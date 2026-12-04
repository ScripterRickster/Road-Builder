--!nocheck
--[[
	The Instance system of the mock engine.

	Classes, their members and property defaults come from roblox_api.json (see tests/tools/gen_api.luau), so the mock
	refuses what Roblox refuses: unknown members, read-only or plugin-inaccessible properties, values of the wrong type,
	Instance.new of a class that can't be made, a destroyed instance's Parent. Engine behaviour the plugin relies on is
	implemented per class (IMPL / GETTERS / SETTERS below); calling an engine method the mock doesn't implement fails
	the test loudly rather than doing nothing.

	Every instance belongs to a world (see Runtime): its scheduler (deferred events), change history (undo) and
	services.
]]

local DataTypes = require("./DataTypes")
local Enums = require("./Enums")

local Vector3, Vector2, CFrame, Color3, UDim2 = DataTypes.Vector3, DataTypes.Vector2, DataTypes.CFrame,
	DataTypes.Color3, DataTypes.UDim2
local typeOf, f32 = DataTypes.typeOf, DataTypes.f32

local Instances = {}

local K = setmetatable({}, { __tostring = function()
	return "<instance state>"
end })
Instances.K = K

local API, Enum
local CLASSES = {}
local IMPL, GETTERS, SETTERS = {}, {}, {}
Instances.IMPL, Instances.GETTERS, Instances.SETTERS = IMPL, GETTERS, SETTERS

local function impl(className)
	IMPL[className] = IMPL[className] or {}
	return IMPL[className]
end
local function getters(className)
	GETTERS[className] = GETTERS[className] or {}
	return GETTERS[className]
end
local function setters(className)
	SETTERS[className] = SETTERS[className] or {}
	return SETTERS[className]
end

--------------------------------------------------------------------------------
-- Classes
--------------------------------------------------------------------------------

local function decodeDefault(v)
	if type(v) ~= "table" then
		return v
	end
	local t, a = v.t, v.v
	if t == "Vector3" then
		return Vector3.new(a[1], a[2], a[3])
	elseif t == "Vector2" then
		return Vector2.new(a[1], a[2])
	elseif t == "CFrame" then
		return CFrame.new(table.unpack(a, 1, 12))
	elseif t == "Color3" then
		return Color3.new(a[1], a[2], a[3])
	elseif t == "UDim" then
		return DataTypes.UDim.new(a[1], a[2])
	elseif t == "UDim2" then
		return UDim2.new(a[1], a[2], a[3], a[4])
	elseif t == "EnumItem" then
		local ok, item = pcall(function()
			return Enum[a[1]][a[2]]
		end)
		return if ok then item else nil
	elseif t == "NumberRange" then
		return DataTypes.NumberRange.new(a[1], a[2])
	elseif t == "Rect" then
		return DataTypes.Rect.new(a[1], a[2], a[3], a[4])
	elseif t == "NumberSequence" then
		local kps = {}
		for _, k in a do
			table.insert(kps, DataTypes.NumberSequenceKeypoint.new(k[1], k[2], k[3]))
		end
		return if #kps >= 2 then DataTypes.NumberSequence.new(kps) else DataTypes.NumberSequence.new(0)
	elseif t == "ColorSequence" then
		local kps = {}
		for _, k in a do
			table.insert(kps, DataTypes.ColorSequenceKeypoint.new(k[1], Color3.new(k[2], k[3], k[4])))
		end
		return if #kps >= 2 then DataTypes.ColorSequence.new(kps) else DataTypes.ColorSequence.new(Color3.new())
	elseif t == "Content" then
		return DataTypes.Content.none
	end
	return nil
end

-- Roblox's Instance.new values where the reflection database's (from saved files) differ
local DEFAULT_OVERRIDES = {
	Part = { Size = function()
		return Vector3.new(4, 1, 2)
	end },
	WedgePart = { Size = function()
		return Vector3.new(4, 1, 2)
	end },
}

local function classInfo(name)
	local c = CLASSES[name]
	if c then
		return c
	end
	local data = API.classes[name]
	if not data then
		return nil
	end
	local super = if data.super and data.super ~= "<<<ROOT>>>" then classInfo(data.super) else nil
	c = {
		name = name,
		super = super,
		creatable = data.creatable,
		service = data.service,
		members = if super then table.clone(super.members) else {},
		isA = if super then table.clone(super.isA) else {},
		impl = if super then table.clone(super.impl) else {},
		getters = if super then table.clone(super.getters) else {},
		setters = if super then table.clone(super.setters) else {},
		defaults = {},
	}
	c.isA[name] = true
	for pname, p in data.props do
		c.members[pname] = { kind = "prop", name = pname, cat = p[1], typ = p[2], read = p[3] == 1, write = p[4] == 1 }
	end
	for ename, open in data.events do
		c.members[ename] = { kind = "event", name = ename, open = open == 1 }
	end
	for fname, open in data.funcs do
		c.members[fname] = { kind = "func", name = fname, open = open == 1 }
	end
	for mname, fn in IMPL[name] or {} do
		c.impl[mname] = fn
		if not c.members[mname] then
			-- (a mock-only helper, e.g. on the plugin's own objects)
			c.members[mname] = { kind = "func", name = mname, open = true }
		end
	end
	for pname, fn in GETTERS[name] or {} do
		c.getters[pname] = fn
	end
	for pname, fn in SETTERS[name] or {} do
		c.setters[pname] = fn
	end
	if data.defaults then
		for pname, v in data.defaults do
			c.defaults[pname] = decodeDefault(v)
		end
	end
	if super then
		for pname, v in super.defaults do
			if c.defaults[pname] == nil then
				c.defaults[pname] = v
			end
		end
	end
	for k, fn in DEFAULT_OVERRIDES[name] or {} do
		c.defaults[k] = fn()
	end
	CLASSES[name] = c
	return c
end
Instances.classInfo = classInfo

local function zeroFor(m)
	local cat, typ = m.cat, m.typ
	if cat == "Primitive" then
		if typ == "bool" then
			return false
		elseif typ == "string" then
			return ""
		end
		return 0
	elseif cat == "Enum" then
		local ok, e = pcall(function()
			return Enum[typ]
		end)
		if ok then
			return e:GetEnumItems()[1]
		end
		return nil
	elseif cat == "DataType" then
		if typ == "Vector3" then
			return Vector3.zero
		elseif typ == "Vector2" then
			return Vector2.zero
		elseif typ == "CFrame" then
			return CFrame.identity
		elseif typ == "Color3" then
			return Color3.new(0, 0, 0)
		elseif typ == "UDim2" then
			return UDim2.new()
		elseif typ == "UDim" then
			return DataTypes.UDim.new(0, 0)
		elseif typ == "Content" then
			return DataTypes.Content.none
		elseif typ == "ContentId" then
			return ""
		elseif typ == "NumberRange" then
			return DataTypes.NumberRange.new(0)
		elseif typ == "Rect" then
			return DataTypes.Rect.new(0, 0, 0, 0)
		end
	end
	return nil
end

function Instances.load(api, enumRoot)
	API, Enum = api, enumRoot
end

--------------------------------------------------------------------------------
-- Instances
--------------------------------------------------------------------------------

local InstanceMT = { __type = "Instance" }
Instances.MT = InstanceMT

local function isInstance(v)
	return type(v) == "table" and rawget(v, K) ~= nil
end
Instances.isInstance = isInstance

local function fullName(inst)
	local names = {}
	local p = inst
	while p do
		local st = p[K]
		if st.cls.name == "DataModel" then
			break
		end
		table.insert(names, 1, st.p.Name or st.cls.name)
		p = st.parent
	end
	return table.concat(names, ".")
end
Instances.fullName = fullName

local function newInstance(world, cls)
	world.nextId += 1
	local inst = setmetatable({}, InstanceMT)
	rawset(inst, K, {
		cls = cls,
		world = world,
		p = {},
		children = {},
		parent = nil,
		id = world.nextId,
	})
	return inst
end
Instances.newInstance = newInstance

-- Creates an instance of a class, as Instance.new does (internal: also classes scripts can't create).
function Instances.create(world, className, internal)
	local cls = classInfo(className)
	if not cls then
		error(string.format("Unable to create an Instance of type \"%s\"", tostring(className)), 3)
	end
	if not internal and not cls.creatable then
		error(string.format("Unable to create an Instance of type \"%s\"", className), 3)
	end
	return newInstance(world, cls)
end

-- whether changes to inst go into the change history (it's in the place: under a tracked service)
local function tracked(world, inst)
	local p = inst
	while p do
		if world.trackedRoots[p] then
			return true
		end
		p = p[K].parent
	end
	return false
end
Instances.tracked = tracked

local function journal(world, change)
	local h = world.history
	if not h then
		return
	end
	if h.recording then
		table.insert(h.recording.changes, change)
	else
		table.insert(h.pending, change)
		h.outside += 1
	end
end

local function fireChanged(inst, st, name)
	local ps = st.psig
	if ps then
		local s = ps[name]
		if s then
			s:_fire()
		end
	end
	local sig = st.sig
	if sig and sig.Changed then
		sig.Changed:_fire(name)
	end
end
Instances.fireChanged = fireChanged

local function getProp(inst, st, m)
	local g = st.cls.getters[m.name]
	if g then
		return g(inst, st)
	end
	local v = st.p[m.name]
	if v == nil then
		v = st.cls.defaults[m.name]
		if v == nil then
			v = zeroFor(m)
		end
	end
	return v
end
Instances.getProp = getProp

local function valueError(m, value, want)
	error(string.format("Unable to assign property %s. %s expected, got %s", m.name, want or m.typ, typeOf(value)), 4)
end

local function coerce(m, value)
	local cat, typ = m.cat, m.typ
	if cat == "Primitive" then
		if typ == "bool" then
			if type(value) ~= "boolean" then
				valueError(m, value, "bool")
			end
			return value
		elseif typ == "string" then
			if type(value) == "number" then
				return tostring(value)
			elseif type(value) ~= "string" then
				valueError(m, value, "string")
			end
			return value
		elseif typ == "float" or typ == "double" or typ == "int" or typ == "int64" then
			local n = if type(value) == "number" then value elseif type(value) == "string" then tonumber(value) else nil
			if n == nil then
				valueError(m, value, "number")
			end
			if typ == "float" then
				return f32(n)
			elseif typ == "int" or typ == "int64" then
				return (math.modf(n))
			end
			return n
		end
		return value
	elseif cat == "Enum" then
		if Enums.isItem(value) then
			if tostring(value.EnumType) ~= typ then
				error(string.format("Unable to assign property %s. EnumItem of type %s expected, got an EnumItem of type %s",
					m.name, typ, tostring(value.EnumType)), 4)
			end
			return value
		end
		local e = Enum[typ]
		for _, item in e:GetEnumItems() do
			if item.Name == value or item.Value == value then
				return item
			end
		end
		error(string.format("Unable to assign property %s. EnumItem, number, or string expected, got %s", m.name,
			typeOf(value)), 4)
	elseif cat == "Class" then
		if value == nil then
			return nil
		end
		if not isInstance(value) or not value[K].cls.isA[typ] then
			valueError(m, value, typ)
		end
		return value
	elseif cat == "DataType" then
		if typ == "ContentId" then
			if type(value) ~= "string" then
				valueError(m, value, "string")
			end
			return value
		elseif typ == "Content" then
			if type(value) == "string" then
				return DataTypes.Content.fromUri(value)
			elseif not DataTypes.isContent(value) then
				valueError(m, value, "Content")
			end
			return value
		elseif typ == "OptionalCoordinateFrame" then
			if value ~= nil and typeOf(value) ~= "CFrame" then
				valueError(m, value, "CFrame")
			end
			return value
		elseif typ == "Vector3" or typ == "Vector2" or typ == "CFrame" or typ == "Color3" or typ == "UDim2"
			or typ == "UDim" or typ == "Rect" or typ == "NumberRange" or typ == "NumberSequence"
			or typ == "ColorSequence" then
			if typeOf(value) ~= typ then
				valueError(m, value, typ)
			end
			return value
		end
		return value
	end
	return value
end

local function sameValue(a, b)
	return a == b
end

local function setProp(inst, st, m, value)
	if not m.write then
		if not m.read then
			error(string.format("The current thread cannot write '%s' (lacking capability Plugin)", m.name), 3)
		end
		error(string.format("Unable to assign property %s. Property is read only", m.name), 3)
	end
	value = coerce(m, value)
	local s = st.cls.setters[m.name]
	if s then
		s(inst, st, value, m)
		return
	end
	local name = m.name
	local old = st.p[name]
	if old == nil then
		old = getProp(inst, st, m)
	end
	if sameValue(old, value) then
		st.p[name] = value
		return
	end
	st.p[name] = value
	if st.world.history and tracked(st.world, inst) then
		journal(st.world, { kind = "prop", inst = inst, name = name, old = old, new = value })
	end
	fireChanged(inst, st, name)
end
Instances.setProp = setProp

-- (mock-internal) sets a property's stored value, recording it as a change like any other set
function Instances.rawSet(inst, name, value)
	local st = inst[K]
	local old = st.p[name]
	st.p[name] = value
	if old ~= value then
		if st.world.history and tracked(st.world, inst) then
			journal(st.world, { kind = "prop", inst = inst, name = name, old = old, new = value })
		end
		fireChanged(inst, st, name)
	end
end

local function signalFor(inst, st, name)
	st.sig = st.sig or {}
	local s = st.sig[name]
	if not s then
		s = st.world.sched:newSignal(name)
		st.sig[name] = s
	end
	return s
end
Instances.signalFor = signalFor

local function notImplemented(cls, name)
	return function()
		error(string.format("mock engine: %s:%s() is not implemented (add it to tests/mock)", cls.name, name), 2)
	end
end

InstanceMT.__index = function(inst, key)
	local st = inst[K]
	local m = st.cls.members[key]
	if m then
		local kind = m.kind
		if kind == "prop" then
			if not m.read then
				error(string.format("The current thread cannot access '%s' (lacking capability Plugin)", key), 2)
			end
			return getProp(inst, st, m)
		elseif kind == "func" then
			if not m.open then
				error(string.format("The current thread cannot call '%s' (lacking capability Plugin)", key), 2)
			end
			return st.cls.impl[key] or notImplemented(st.cls, key)
		else
			if not m.open then
				error(string.format("The current thread cannot access '%s' (lacking capability Plugin)", key), 2)
			end
			return signalFor(inst, st, key)
		end
	end
	if type(key) == "string" then
		for _, c in st.children do
			if (c[K].p.Name or c[K].cls.name) == key then
				return c
			end
		end
	end
	error(string.format("%s is not a valid member of %s \"%s\"", tostring(key), st.cls.name, fullName(inst)), 2)
end

InstanceMT.__newindex = function(inst, key, value)
	local st = inst[K]
	local m = st.cls.members[key]
	if m and m.kind == "prop" then
		setProp(inst, st, m, value)
		return
	end
	error(string.format("%s is not a valid member of %s \"%s\"", tostring(key), st.cls.name, fullName(inst)), 2)
end

InstanceMT.__tostring = function(inst)
	local st = inst[K]
	return st.p.Name or st.cls.name
end

--------------------------------------------------------------------------------
-- Hierarchy
--------------------------------------------------------------------------------

local function isDescendantOf(inst, ancestor)
	local p = inst[K].parent
	while p do
		if p == ancestor then
			return true
		end
		p = p[K].parent
	end
	return false
end

-- Moves inst under newParent (nil: out of the tree), as setting Parent does; at: an index in the new parent's
-- children (undo puts an instance back where it was).
local function reparent(inst, newParent, at, quiet)
	local st = inst[K]
	local old = st.parent
	if old == newParent then
		return
	end
	local world = st.world
	local record = world.history and not quiet and (
		(old and tracked(world, old)) or (newParent and tracked(world, newParent)))
	local oldIndex
	if old then
		local list = old[K].children
		oldIndex = table.find(list, inst)
		if oldIndex then
			table.remove(list, oldIndex)
		end
	end
	st.parent = newParent
	if newParent then
		local list = newParent[K].children
		if at and at <= #list then
			table.insert(list, at, inst)
		else
			table.insert(list, inst)
		end
	end
	if record then
		journal(world, { kind = "parent", inst = inst, old = old, new = newParent, oldIndex = oldIndex })
	end
	if not quiet then
		if old and old[K].sig and old[K].sig.ChildRemoved then
			old[K].sig.ChildRemoved:_fire(inst)
		end
		if newParent and newParent[K].sig and newParent[K].sig.ChildAdded then
			newParent[K].sig.ChildAdded:_fire(inst)
		end
		if st.sig and st.sig.AncestryChanged then
			st.sig.AncestryChanged:_fire(inst, newParent)
		end
		fireChanged(inst, st, "Parent")
	end
end
Instances.reparent = reparent

getters("Instance").Parent = function(inst, st)
	return st.parent
end
setters("Instance").Parent = function(inst, st, value)
	if st.locked then
		error(string.format("The Parent property of %s is locked, current parent: NULL, new parent %s",
			tostring(inst), tostring(value)), 3)
	end
	if value ~= nil then
		if value == inst or isDescendantOf(value, inst) then
			error(string.format("Attempt to set parent of %s to %s would result in circular reference",
				fullName(inst), fullName(value)), 3)
		end
	end
	reparent(inst, value)
end
getters("Instance").Name = function(inst, st)
	return st.p.Name or st.cls.name
end
getters("Instance").ClassName = function(inst, st)
	return st.cls.name
end
getters("Instance").className = getters("Instance").ClassName

local I = impl("Instance")

function I.GetChildren(self)
	return table.clone(self[K].children)
end
I.getChildren = I.GetChildren
I.children = I.GetChildren

local function descendants(inst, out)
	for _, c in inst[K].children do
		table.insert(out, c)
		descendants(c, out)
	end
	return out
end
Instances.descendants = descendants
function I.GetDescendants(self)
	return descendants(self, {})
end

local function nameOf(c)
	local s = c[K]
	return s.p.Name or s.cls.name
end

function I.FindFirstChild(self, name, recursive)
	for _, c in self[K].children do
		if nameOf(c) == name then
			return c
		end
	end
	if recursive then
		for _, c in self[K].children do
			local f = I.FindFirstChild(c, name, true)
			if f then
				return f
			end
		end
	end
	return nil
end
I.findFirstChild = I.FindFirstChild
function I.FindFirstDescendant(self, name)
	for _, d in descendants(self, {}) do
		if nameOf(d) == name then
			return d
		end
	end
	return nil
end
function I.FindFirstChildOfClass(self, className)
	for _, c in self[K].children do
		if c[K].cls.name == className then
			return c
		end
	end
	return nil
end
function I.FindFirstChildWhichIsA(self, className, recursive)
	for _, c in self[K].children do
		if c[K].cls.isA[className] then
			return c
		end
	end
	if recursive then
		for _, c in self[K].children do
			local f = I.FindFirstChildWhichIsA(c, className, true)
			if f then
				return f
			end
		end
	end
	return nil
end
function I.FindFirstAncestor(self, name)
	local p = self[K].parent
	while p do
		if nameOf(p) == name then
			return p
		end
		p = p[K].parent
	end
	return nil
end
function I.FindFirstAncestorOfClass(self, className)
	local p = self[K].parent
	while p do
		if p[K].cls.name == className then
			return p
		end
		p = p[K].parent
	end
	return nil
end
function I.FindFirstAncestorWhichIsA(self, className)
	local p = self[K].parent
	while p do
		if p[K].cls.isA[className] then
			return p
		end
		p = p[K].parent
	end
	return nil
end
function I.IsA(self, className)
	return self[K].cls.isA[className] == true
end
I.isA = I.IsA
function I.IsDescendantOf(self, ancestor)
	return isDescendantOf(self, ancestor)
end
function I.IsAncestorOf(self, descendant)
	return isDescendantOf(descendant, self)
end
function I.GetFullName(self)
	return fullName(self)
end
function I.GetDebugId(self)
	return tostring(self[K].id)
end
function I.GetActor()
	return nil
end
function I.WaitForChild(self, name)
	local c = I.FindFirstChild(self, name)
	if not c then
		error(string.format("mock engine: WaitForChild(%q) on %s would wait forever", name, fullName(self)), 2)
	end
	return c
end

-- Clone: properties, attributes, tags and Archivable children; references inside the copy point into the copy.
local cloneExtra
local function cloneInto(inst, map)
	local st = inst[K]
	if st.p.Archivable == false then
		return nil
	end
	local copy = newInstance(st.world, st.cls)
	local cs = copy[K]
	cs.p = table.clone(st.p)
	if st.attrs then
		cs.attrs = table.clone(st.attrs)
		cs.attrOrder = table.clone(st.attrOrder)
	end
	if st.tags then
		cs.tags = table.clone(st.tags)
	end
	if st.extra then
		cs.extra = cloneExtra(st.extra)
	end
	map[inst] = copy
	for _, c in st.children do
		local cc = cloneInto(c, map)
		if cc then
			cc[K].parent = copy
			table.insert(cs.children, cc)
		end
	end
	return copy
end
function cloneExtra(extra)
	local c = table.clone(extra)
	if c.pixels then
		c.pixels = buffer.fromstring(buffer.tostring(c.pixels))
	end
	return c
end
function I.Clone(self)
	local map = {}
	local copy = cloneInto(self, map)
	if not copy then
		return nil
	end
	for _, c in map do
		local p = c[K].p
		for k, v in p do
			if isInstance(v) and map[v] then
				p[k] = map[v]
			end
		end
	end
	return copy
end
I.clone = I.Clone

function I.Destroy(self)
	local st = self[K]
	-- (only what was in the place is an undoable change)
	local wasTracked = st.world.history ~= nil and not st.locked and tracked(st.world, self)
	for _, c in table.clone(st.children) do
		I.Destroy(c)
	end
	if not st.locked then
		reparent(self, nil)
	end
	st.locked = true
	if wasTracked then
		journal(st.world, { kind = "lock", inst = self })
	end
	if st.sig then
		for _, s in st.sig do
			s:_disconnectAll()
		end
	end
	if st.psig then
		for _, s in st.psig do
			s:_disconnectAll()
		end
	end
end
I.destroy = I.Destroy
I.Remove = function(self)
	reparent(self, nil)
end
function I.ClearAllChildren(self)
	for _, c in table.clone(self[K].children) do
		I.Destroy(c)
	end
end

function I.GetPropertyChangedSignal(self, name)
	local st = self[K]
	local m = st.cls.members[name]
	if not (m and m.kind == "prop") then
		error(string.format("%s is not a valid property name.", tostring(name)), 2)
	end
	st.psig = st.psig or {}
	local s = st.psig[name]
	if not s then
		s = st.world.sched:newSignal(name .. "Changed")
		st.psig[name] = s
	end
	return s
end

-- Attributes
local ATTRIBUTE_TYPES = {
	boolean = true, number = true, string = true, UDim = true, UDim2 = true, BrickColor = true, Color3 = true,
	Vector2 = true, Vector3 = true, CFrame = true, NumberSequence = true, ColorSequence = true, NumberRange = true,
	Rect = true, Font = true, EnumItem = true,
}
function I.SetAttribute(self, name, value)
	if type(name) ~= "string" or #name > 100 or not name:match("^[%w_]+$") or name:sub(1, 3) == "RBX" then
		error(string.format("Attribute name '%s' is invalid", tostring(name)), 2)
	end
	if value ~= nil and not ATTRIBUTE_TYPES[typeOf(value)] then
		error(string.format("%s is not a supported attribute type", typeOf(value)), 2)
	end
	if type(value) == "number" and value ~= value then
		error("NaN is not a supported attribute value", 2)
	end
	local st = self[K]
	st.attrs = st.attrs or {}
	st.attrOrder = st.attrOrder or {}
	local old = st.attrs[name]
	if old == value then
		return
	end
	if old == nil then
		table.insert(st.attrOrder, name)
	end
	st.attrs[name] = value
	if value == nil then
		local i = table.find(st.attrOrder, name)
		if i then
			table.remove(st.attrOrder, i)
		end
	end
	if st.world.history and tracked(st.world, self) then
		journal(st.world, { kind = "attr", inst = self, name = name, old = old, new = value })
	end
	if st.sig and st.sig.AttributeChanged then
		st.sig.AttributeChanged:_fire(name)
	end
	if st.asig and st.asig[name] then
		st.asig[name]:_fire()
	end
end
function I.GetAttribute(self, name)
	local a = self[K].attrs
	return if a then a[name] else nil
end
function I.GetAttributes(self)
	local a = self[K].attrs
	return if a then table.clone(a) else {}
end
function I.GetAttributeChangedSignal(self, name)
	local st = self[K]
	st.asig = st.asig or {}
	st.asig[name] = st.asig[name] or st.world.sched:newSignal(name .. "AttributeChanged")
	return st.asig[name]
end

-- Tags
function I.AddTag(self, tag)
	local st = self[K]
	st.tags = st.tags or {}
	if table.find(st.tags, tag) then
		return
	end
	table.insert(st.tags, tag)
	if st.world.history and tracked(st.world, self) then
		journal(st.world, { kind = "tag", inst = self, tag = tag, added = true })
	end
end
function I.RemoveTag(self, tag)
	local st = self[K]
	local i = st.tags and table.find(st.tags, tag)
	if i then
		table.remove(st.tags, i)
		if st.world.history and tracked(st.world, self) then
			journal(st.world, { kind = "tag", inst = self, tag = tag, added = false })
		end
	end
end
function I.HasTag(self, tag)
	local t = self[K].tags
	return t ~= nil and table.find(t, tag) ~= nil
end
function I.GetTags(self)
	local t = self[K].tags
	return if t then table.clone(t) else {}
end

-- Object (EditableImage etc. are Objects, not Instances)
local O = impl("Object")
O.IsA = I.IsA
O.isA = I.IsA
O.GetPropertyChangedSignal = I.GetPropertyChangedSignal
getters("Object").ClassName = getters("Instance").ClassName
getters("Object").className = getters("Instance").ClassName

--------------------------------------------------------------------------------
-- Change history (undo), applied by ChangeHistoryService
--------------------------------------------------------------------------------

local function applyChange(c, undo)
	local inst = c.inst
	local st = inst[K]
	if c.kind == "prop" then
		st.p[c.name] = if undo then c.old else c.new
		fireChanged(inst, st, c.name)
	elseif c.kind == "parent" then
		local target = if undo then c.old else c.new
		reparent(inst, target, if undo then c.oldIndex else nil, true)
	elseif c.kind == "lock" then
		st.locked = not undo
	elseif c.kind == "attr" then
		st.attrs = st.attrs or {}
		st.attrOrder = st.attrOrder or {}
		local v = if undo then c.old else c.new
		if v ~= nil and st.attrs[c.name] == nil then
			table.insert(st.attrOrder, c.name)
		elseif v == nil then
			local i = table.find(st.attrOrder, c.name)
			if i then
				table.remove(st.attrOrder, i)
			end
		end
		st.attrs[c.name] = v
	elseif c.kind == "tag" then
		st.tags = st.tags or {}
		local add = if undo then not c.added else c.added
		local i = table.find(st.tags, c.tag)
		if add and not i then
			table.insert(st.tags, c.tag)
		elseif not add and i then
			table.remove(st.tags, i)
		end
	end
end

function Instances.revert(changes)
	for i = #changes, 1, -1 do
		applyChange(changes[i], true)
	end
end
function Instances.replay(changes)
	for _, c in changes do
		applyChange(c, false)
	end
end

--------------------------------------------------------------------------------
-- Parts and models
--------------------------------------------------------------------------------

local function partSizeClamp(v)
	local function c(x)
		return math.clamp(x, 0.001, 2048)
	end
	return Vector3.new(c(v.X), c(v.Y), c(v.Z))
end

local BP = getters("BasePart")
local BPs = setters("BasePart")
BP.Position = function(inst, st)
	return (st.p.CFrame or st.cls.defaults.CFrame or CFrame.identity).Position
end
BPs.Position = function(inst, st, value)
	local cf = st.p.CFrame or st.cls.defaults.CFrame or CFrame.identity
	Instances.rawSet(inst, "CFrame", cf.Rotation + value)
end
local function orientation(cf)
	local x, y, z = cf:ToEulerAnglesYXZ()
	return Vector3.new(math.deg(x), math.deg(y), math.deg(z))
end
BP.Orientation = function(inst, st)
	return orientation(st.p.CFrame or CFrame.identity)
end
BPs.Orientation = function(inst, st, value)
	local cf = st.p.CFrame or CFrame.identity
	Instances.rawSet(inst, "CFrame", CFrame.new(cf.Position)
		* CFrame.fromEulerAnglesYXZ(math.rad(value.X), math.rad(value.Y), math.rad(value.Z)))
end
BP.Rotation = function(inst, st)
	local x, y, z = (st.p.CFrame or CFrame.identity):ToEulerAnglesXYZ()
	return Vector3.new(math.deg(x), math.deg(y), math.deg(z))
end
BPs.Rotation = function(inst, st, value)
	local cf = st.p.CFrame or CFrame.identity
	Instances.rawSet(inst, "CFrame", CFrame.new(cf.Position)
		* CFrame.Angles(math.rad(value.X), math.rad(value.Y), math.rad(value.Z)))
end
BPs.Size = function(inst, st, value)
	-- (Roblox clamps part sizes silently: a size it would clamp means geometry that isn't what was meant, so the tests
	-- hear about it)
	local function bad(x)
		return x ~= x or x > 2048 or x < 0.001
	end
	if bad(value.X) or bad(value.Y) or bad(value.Z) then
		table.insert(st.world.clamped, { name = st.p.Name or st.cls.name, size = value })
	end
	Instances.rawSet(inst, "Size", partSizeClamp(value))
end
BPs.Color = function(inst, st, value)
	-- (parts keep 8-bit colors)
	Instances.rawSet(inst, "Color", Color3.fromRGB(math.round(math.clamp(value.R, 0, 1) * 255),
		math.round(math.clamp(value.G, 0, 1) * 255), math.round(math.clamp(value.B, 0, 1) * 255)))
end
BP.Color3uint8 = BP.Color
BP.AssemblyMass = function(inst, st)
	local s = st.p.Size or Vector3.new(4, 1, 2)
	return s.X * s.Y * s.Z * 0.7
end
BP.Mass = BP.AssemblyMass

local function partCFrame(p)
	local st = p[K]
	return st.p.CFrame or CFrame.identity
end
local function partSize(p)
	local st = p[K]
	return st.p.Size or st.cls.defaults.Size or Vector3.new(4, 1, 2)
end
Instances.partCFrame, Instances.partSize = partCFrame, partSize

local PV = impl("PVInstance")
local function modelPivot(model)
	local st = model[K]
	local primary = st.p.PrimaryPart
	if primary and isDescendantOf(primary, model) then
		return partCFrame(primary) * (primary[K].p.PivotOffset or CFrame.identity)
	end
	if st.p.WorldPivot then
		return st.p.WorldPivot
	end
	-- (never set: the middle of its parts' bounding box)
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	local any = false
	for _, d in descendants(model, {}) do
		if d[K].cls.isA.BasePart then
			any = true
			local cf, s = partCFrame(d), partSize(d) / 2
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local c = cf * Vector3.new(sx * s.X, sy * s.Y, sz * s.Z)
						lo, hi = lo:Min(c), hi:Max(c)
					end
				end
			end
		end
	end
	return if any then CFrame.new((lo + hi) / 2) else CFrame.identity
end
function PV.GetPivot(self)
	local st = self[K]
	if st.cls.isA.BasePart then
		return partCFrame(self) * (st.p.PivotOffset or CFrame.identity)
	elseif st.cls.isA.Model then
		return modelPivot(self)
	end
	return CFrame.identity
end
function PV.PivotTo(self, cf)
	local st = self[K]
	if st.cls.isA.BasePart then
		Instances.rawSet(self, "CFrame", cf * (st.p.PivotOffset or CFrame.identity):Inverse())
		return
	end
	local delta = cf * modelPivot(self):Inverse()
	for _, d in descendants(self, {}) do
		local ds = d[K]
		if ds.cls.isA.BasePart then
			Instances.rawSet(d, "CFrame", delta * partCFrame(d))
		elseif ds.cls.isA.Model and ds.p.WorldPivot then
			Instances.rawSet(d, "WorldPivot", delta * ds.p.WorldPivot)
		end
	end
	if not (st.p.PrimaryPart and isDescendantOf(st.p.PrimaryPart, self)) then
		Instances.rawSet(self, "WorldPivot", cf)
	end
end
getters("Model").WorldPivot = function(inst, st)
	return modelPivot(inst)
end

local M = impl("Model")
function M.GetBoundingBox(self)
	local pivot = modelPivot(self)
	local frame = pivot.Rotation
	local inv = frame:Inverse()
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	local any = false
	for _, d in descendants(self, {}) do
		if d[K].cls.isA.BasePart then
			any = true
			local cf, s = partCFrame(d), partSize(d) / 2
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local c = inv * (cf * Vector3.new(sx * s.X, sy * s.Y, sz * s.Z))
						lo, hi = lo:Min(c), hi:Max(c)
					end
				end
			end
		end
	end
	if not any then
		return pivot, Vector3.zero
	end
	return frame + frame * ((lo + hi) / 2), hi - lo
end
function M.GetExtentsSize(self)
	local _, size = M.GetBoundingBox(self)
	return size
end

--------------------------------------------------------------------------------
-- GUI geometry: sizes from Size/Position against the parent (no layouts or automatic sizes)
--------------------------------------------------------------------------------

local function absSize(inst)
	local st = inst[K]
	if st.cls.isA.LayerCollector then
		return (st.extra and st.extra.absSize) or Vector2.new(320, 640)
	end
	local parent = st.parent
	local ps = if parent and parent[K].cls.isA.GuiBase2d then absSize(parent) else Vector2.new(1024, 768)
	local size = st.p.Size
	if not size then
		size = st.cls.defaults.Size or UDim2.new()
	end
	if typeOf(size) ~= "UDim2" then
		return ps
	end
	return Vector2.new(ps.X * size.X.Scale + size.X.Offset, ps.Y * size.Y.Scale + size.Y.Offset)
end
local function absPosition(inst)
	local st = inst[K]
	if st.cls.isA.LayerCollector then
		return Vector2.zero
	end
	local parent = st.parent
	if not (parent and parent[K].cls.isA.GuiBase2d) then
		return Vector2.zero
	end
	local ps, pp = absSize(parent), absPosition(parent)
	local pos = st.p.Position or UDim2.new()
	if typeOf(pos) ~= "UDim2" then
		return pp
	end
	return pp + Vector2.new(ps.X * pos.X.Scale + pos.X.Offset, ps.Y * pos.Y.Scale + pos.Y.Offset)
end
getters("GuiBase2d").AbsoluteSize = function(inst)
	return absSize(inst)
end
getters("GuiBase2d").AbsolutePosition = function(inst)
	return absPosition(inst)
end
getters("GuiBase2d").AbsoluteRotation = function()
	return 0
end
local function textBounds(inst, st)
	local text = tostring(st.p.Text or "")
	local size = st.p.TextSize or 14
	local lines = 1
	for _ in text:gmatch("\n") do
		lines += 1
	end
	return Vector2.new(math.min(#text * size * 0.5, 4000), size * lines)
end
for _, c in { "TextLabel", "TextButton", "TextBox" } do
	getters(c).TextBounds = textBounds
	getters(c).TextFits = function()
		return true
	end
end
getters("UIListLayout").AbsoluteContentSize = function(inst, st)
	local parent = st.parent
	if not parent then
		return Vector2.zero
	end
	local w, h = 0, 0
	for _, c in parent[K].children do
		if c[K].cls.isA.GuiObject then
			local s = absSize(c)
			w, h = math.max(w, s.X), h + s.Y
		end
	end
	return Vector2.new(w, h)
end
getters("ScrollingFrame").AbsoluteCanvasSize = function(inst)
	return absSize(inst)
end
getters("ScrollingFrame").AbsoluteWindowSize = function(inst)
	return absSize(inst)
end

return Instances
