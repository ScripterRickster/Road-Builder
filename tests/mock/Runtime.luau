--!nocheck
--[[
	A mock Roblox Studio session for running the plugin headless.

	Runtime.new() makes a place (DataModel, Workspace with a camera, services on demand) and Studio's side of a plugin
	(the Plugin object, its settings, toolbars, dock widgets and mouse). loadScript / loadPluginFile run the plugin the
	way Studio does: the original single script, or the built plugin model (build/RoadBuilder.rbxmx) whose main Script
	requires its ModuleScripts. Everything the plugin prints or warns, and every error in its threads, is collected.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local DataTypes = require("./DataTypes")
local Enums = require("./Enums")
local Scheduler = require("./Scheduler")
local Instances = require("./Instances")
local Engine = require("./Engine")

local K = Instances.K
local Runtime = {}
Runtime.__index = Runtime

local API_PATH = "tests/mock/roblox_api.json"
local loaded = false
local Enum

local function loadApi()
	if loaded then
		return
	end
	local api = serde.decode("json", fs.readFile(API_PATH))
	Enum = Enums.build(api)
	Instances.load(api, Enum)
	loaded = true
end

-- opts.pluginSettings: the plugin's saved settings (kept across plugin reloads); opts.focus: the camera's focus;
-- opts.guids: the IDs HttpService:GenerateGUID returns first, in order (then numbered ones)
function Runtime.new(opts)
	loadApi()
	opts = opts or {}
	local world = {
		nextId = 0,
		sched = Scheduler.new(),
		trackedRoots = {},
		services = {},
		selection = {},
		guid = 0,
		guids = opts.guids,
		nextAssetId = 9000000000,
		assets = {},
		unions = 0,
		clamped = {},
		widgets = {},
		toolbars = {},
		toolbarButtons = {},
		pluginSettings = opts.pluginSettings or {},
		log = {},
		Enum = Enum,
		history = { recording = nil, pending = {}, outside = 0, undo = {}, redo = {}, nextId = 0, cancelled = 0 },
	}
	local self = setmetatable({ world = world, Enum = Enum }, Runtime)

	local game = Instances.create(world, "DataModel", true)
	Instances.rawSet(game, "Name", "Place1")
	world.game = game
	local workspace = game:GetService("Workspace")
	world.workspace = workspace
	world.trackedRoots[workspace] = true
	world.onService = function(name, s)
		if name == "MaterialService" or name == "ReplicatedStorage" or name == "ServerStorage" or name == "Lighting" then
			world.trackedRoots[s] = true
		end
	end
	world.onService("MaterialService", game:GetService("MaterialService"))
	local camera = Instances.create(world, "Camera", true)
	Instances.rawSet(camera, "Name", "Camera")
	local focus = opts.focus or DataTypes.Vector3.zero
	Instances.rawSet(camera, "CFrame", DataTypes.CFrame.lookAt(focus + DataTypes.Vector3.new(0, 80, 160), focus))
	Instances.rawSet(camera, "Focus", DataTypes.CFrame.new(focus))
	Instances.reparent(camera, workspace, nil, true)
	Instances.rawSet(workspace, "CurrentCamera", camera)
	world.pluginGuiService = game:GetService("PluginGuiService")

	local settingsRoot = Instances.create(world, "GlobalSettings", true)
	local studio = Instances.create(world, "Studio", true)
	Instances.rawSet(studio, "Name", "Studio")
	Instances.reparent(studio, settingsRoot, nil, true)
	world.globalSettings = settingsRoot
	world.studioTheme = Instances.create(world, "StudioTheme", true)

	self.game, self.workspace, self.camera = game, workspace, camera
	self:newPlugin()
	return self
end

-- A fresh Plugin object (as when Studio loads the plugin), its widgets and toolbars forgotten.
function Runtime:newPlugin()
	local world = self.world
	world.widgets, world.toolbars, world.toolbarButtons, world.mouse, world.activated = {}, {}, {}, nil, false
	for _, c in world.pluginGuiService:GetChildren() do
		Instances.reparent(c, nil, nil, true)
	end
	self.plugin = Instances.create(world, "Plugin", true)
	Instances.rawSet(self.plugin, "Name", "RoadBuilder")
	self.modules = {}
	return self.plugin
end

local function makeLog(world, kind)
	return function(...)
		local parts = table.pack(...)
		for i = 1, parts.n do
			parts[i] = tostring(parts[i])
		end
		table.insert(world.log, { kind = kind, text = table.concat(parts, " ", 1, parts.n), at = world.sched.now })
	end
end

-- The globals a script of the plugin sees (script: that script).
function Runtime:env(scriptInst)
	local world, rt = self.world, self
	local env = {}
	for _, name in {
		"assert", "error", "getmetatable", "ipairs", "next", "pairs", "pcall", "rawequal", "rawget", "rawlen", "rawset",
		"select", "setmetatable", "tonumber", "tostring", "unpack", "xpcall", "newproxy", "gcinfo",
	} do
		env[name] = _G[name] or getfenv(0)[name]
	end
	env.math, env.string, env.table, env.coroutine, env.bit32, env.utf8, env.buffer, env.vector =
		math, string, table, coroutine, bit32, utf8, buffer, vector
	env.debug = { traceback = debug.traceback, info = debug.info }
	env.os = {
		clock = function()
			return world.sched.now
		end,
		time = function()
			return 1764800000 + math.floor(world.sched.now)
		end,
		date = os.date,
		difftime = os.difftime,
	}
	env.type = DataTypes.typeRaw
	env.typeof = DataTypes.typeOf
	env.print = makeLog(world, "print")
	env.warn = makeLog(world, "warn")
	env.tick = env.os.time
	env.time = env.os.clock
	env.elapsedTime = env.os.clock
	env.task = world.sched.task
	env.wait = world.sched.task.wait
	env.delay = world.sched.task.delay
	env.spawn = world.sched.task.defer
	env.shared, env._G = world.shared or {}, world.globals or {}
	world.shared, world.globals = env.shared, env._G
	env.version = function()
		return "0.749.0.7491426"
	end
	env.settings = function()
		return world.globalSettings
	end
	env.game, env.Game = world.game, world.game
	env.workspace, env.Workspace = world.workspace, world.workspace
	env.plugin = rt.plugin
	env.script = scriptInst
	env.Enum = Enum
	env.Instance = table.freeze({
		new = function(className, parent)
			local inst = Instances.create(world, className)
			if parent ~= nil then
				inst.Parent = parent
			end
			return inst
		end,
		fromExisting = function(inst)
			return inst:Clone()
		end,
	})
	for _, name in {
		"Vector3", "Vector2", "CFrame", "Color3", "UDim", "UDim2", "Rect", "Ray", "NumberRange", "NumberSequence",
		"NumberSequenceKeypoint", "ColorSequence", "ColorSequenceKeypoint", "Content", "DockWidgetPluginGuiInfo",
	} do
		env[name] = DataTypes[name]
	end
	env.RaycastParams = table.freeze({
		new = function()
			return DataTypes.newRaycastParams(Enum.RaycastFilterType.Exclude)
		end,
	})
	env.require = function(m)
		return rt:require(m)
	end
	return env
end

function Runtime:compile(source, name, scriptInst)
	local ok, fn = pcall(luau.load, source, {
		debugName = name,
		environment = self:env(scriptInst),
		injectGlobals = false,
	})
	if not ok then
		error(string.format("%s failed to compile: %s", name, tostring(fn)), 0)
	end
	return fn
end

-- require, as Roblox does it: each ModuleScript runs once, returning exactly one value
function Runtime:require(m)
	if not (Instances.isInstance(m) and m:IsA("ModuleScript")) then
		error("Attempted to call require with invalid argument(s).", 2)
	end
	local cached = self.modules[m]
	if cached then
		if cached.loading then
			error("Requested module was required recursively: " .. m:GetFullName(), 2)
		end
		return cached.value
	end
	self.modules[m] = { loading = true }
	local fn = self:compile(m.Source, m:GetFullName(), m)
	local results = table.pack(pcall(fn))
	if not results[1] then
		self.modules[m] = nil
		error("Requested module experienced an error while loading: " .. m:GetFullName() .. ": " .. tostring(results[2]), 2)
	end
	if results.n ~= 2 then
		self.modules[m] = nil
		error("Module code did not return exactly one value: " .. m:GetFullName(), 2)
	end
	self.modules[m] = { value = results[2] }
	return results[2]
end

local function makeScript(world, className, name, source, parent)
	local s = Instances.create(world, className, true)
	Instances.rawSet(s, "Name", name)
	s[K].p.Source = source
	if parent then
		Instances.reparent(s, parent, nil, true)
	end
	return s
end

-- Runs a plugin's main Script (in a thread of its own, as Studio runs plugin scripts).
function Runtime:runMain(scriptInst)
	local fn = self:compile(scriptInst.Source, scriptInst:GetFullName(), scriptInst)
	self.world.sched:spawn(fn)
	self:flush()
end

-- The original single-file plugin (a .lua file).
function Runtime:loadScript(path)
	local source = fs.readFile(path)
	local s = makeScript(self.world, "Script", "Script", source, self.plugin)
	self.mainScript = s
	self:runMain(s)
end

-- A built plugin model (.rbxm / .rbxmx): its Script(s) and ModuleScripts under the Plugin object, as Studio loads it.
function Runtime:loadPluginFile(path)
	local roots = roblox.deserializeModel(fs.readFile(path))
	local world = self.world
	local mains = {}
	local function copy(src, parent)
		local class = src.ClassName
		local inst
		if class == "Script" or class == "ModuleScript" or class == "LocalScript" then
			inst = makeScript(world, class, src.Name, src.Source, parent)
			if class == "Script" then
				table.insert(mains, inst)
			end
		else
			inst = Instances.create(world, class, true)
			Instances.rawSet(inst, "Name", src.Name)
			Instances.reparent(inst, parent, nil, true)
		end
		for _, c in src:GetChildren() do
			copy(c, inst)
		end
	end
	for _, r in roots do
		copy(r, self.plugin)
	end
	assert(#mains >= 1, "the plugin model has no Script to run")
	self.mainScript = mains[1]
	for _, s in mains do
		self:runMain(s)
	end
end

-- Studio unloading the plugin (closing the place, reloading plugins): Unloading fires, the plugin lets go.
function Runtime:unload()
	Instances.signalFor(self.plugin, self.plugin[K], "Unloading"):_fire()
	self:flush()
	self.world.activated = false
end

function Runtime:flush()
	self.world.sched:flush()
end

function Runtime:advance(seconds)
	self.world.sched:advance(seconds)
end

-- The errors raised in the plugin's threads (as Studio's Output shows them) and its warnings.
function Runtime:errors()
	return self.world.sched.errors
end

return Runtime
