--!nocheck
--[[
	Static check of the plugin's source (src/): every module parses and compiles, and uses no global that isn't one of
	Luau's or Roblox's. Any other global is a name the module forgot to import from another module: Luau would only
	fail on it when that line runs. ModuleScripts must also not use the `plugin` global (only the main script gets it;
	modules take it from PluginRef).

	Run (from the project folder):  tools\bin\lune.exe run tests/lint
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local SRC = "src"
local AST = "tools/bin/luau-ast.exe"
local COMPILE = "tools/bin/luau-compile.exe"

local ALLOWED = {}
for _, name in {
	-- Luau
	"assert", "error", "getmetatable", "ipairs", "next", "pairs", "pcall", "print", "rawequal", "rawget", "rawlen",
	"rawset", "select", "setmetatable", "tonumber", "tostring", "type", "typeof", "unpack", "xpcall", "newproxy",
	"gcinfo", "collectgarbage", "math", "string", "table", "coroutine", "bit32", "utf8", "buffer", "os", "debug",
	"vector", "_G", "_VERSION", "getfenv", "setfenv", "loadstring",
	-- Roblox
	"game", "workspace", "Workspace", "script", "Instance", "Vector3", "Vector2", "Vector3int16", "Vector2int16",
	"CFrame", "Color3", "UDim", "UDim2", "Rect", "Ray", "NumberRange", "NumberSequence", "NumberSequenceKeypoint",
	"ColorSequence", "ColorSequenceKeypoint", "Content", "DockWidgetPluginGuiInfo", "RaycastParams", "OverlapParams",
	"Enum", "task", "settings", "UserSettings", "tick", "time", "wait", "delay", "spawn", "warn", "shared", "require",
	"version", "elapsedTime", "BrickColor", "Font", "PhysicalProperties", "TweenInfo", "Region3", "Random", "DateTime",
	"Axes", "Faces", "PathWaypoint", "SharedTable", "stats",
} do
	ALLOWED[name] = true
end

local problems = 0
local function walk(node, found)
	if type(node) == "table" then
		if node.type == "AstExprGlobal" then
			table.insert(found, { name = node.global, location = node.location })
		end
		for _, v in node do
			walk(v, found)
		end
	end
end

local files = {}
for _, f in fs.readDir(SRC) do
	if f:match("%.luau?$") then
		table.insert(files, f)
	end
end
table.sort(files)

for _, f in files do
	local path = SRC .. "/" .. f
	local compiled = process.exec(COMPILE, { "--null", path })
	if not compiled.ok then
		print(string.format("%s: does not compile:\n%s%s", path, compiled.stdout, compiled.stderr))
		problems += 1
		continue
	end
	local ast = process.exec(AST, { path })
	if not ast.ok then
		print(string.format("%s: luau-ast failed: %s", path, ast.stderr))
		problems += 1
		continue
	end
	local found = {}
	walk(serde.decode("json", ast.stdout), found)
	local isMain = f:match("^init%.")
	for _, g in found do
		local line = tonumber(g.location:match("^(%d+)")) + 1
		if not ALLOWED[g.name] and not (g.name == "plugin" and isMain) then
			if g.name == "plugin" then
				print(string.format("%s:%d: uses the `plugin` global: a ModuleScript should take it from PluginRef "
					.. "(local plugin = require(script.Parent.PluginRef).plugin)", path, line))
			else
				print(string.format("%s:%d: unknown global '%s' (a missing import from another module?)", path, line, g.name))
			end
			problems += 1
		end
	end
end

if problems > 0 then
	print(string.format("lint: %d problem(s)", problems))
	process.exit(1)
end
print(string.format("lint: %d files compile; no unknown globals", #files))
