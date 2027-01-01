--[[
	Marks: What's there only for whoever builds, and never for players. Tabs draw marks over the viewport (lines of trains, of routes and of connected lights,
	the stretch of a driveway), each in a folder in CoreGui: in no place's files or undo steps, and seen through everything. In the Workspace, kept with the
	place, are placed points, saved ones, traffic nodes, walking paths, and the labels on examples.

	In a game started from Studio (Play, Run, a server with players) this plugin runs once more, on the server and on each player's side, its panel open at the
	page it was left at: that one would draw its marks over the game. So all marks go through show, which has none seen where a game runs; and there the plugin
	hides what's in the Workspace, a copy: the place itself stays as it is. A published game has no plugin: in that the script SOURCE does it (see hider).
]]

local Config = require(script.Parent.Config)
local PluginRef = require(script.Parent.PluginRef)

local CollectionService = Config.CollectionService
local CoreGui, RunService, ServerScriptService = game:GetService("CoreGui"), game:GetService("RunService"), game:GetService("ServerScriptService")

local Marks: any = {}

-- Whether this is the plugin in a running game, not the one the place is built with (paused, a game doesn't run, and isn't edited either).
function Marks.playing(): boolean
	local ok, runs = pcall(function(): boolean
		return RunService:IsRunning() or not RunService:IsEdit()
	end)
	return ok and runs
end

--------------------------------------------------------------------------------
-- Over the viewport
--------------------------------------------------------------------------------

-- what the folders are called
local NAMES: { [string]: string } = {
	Trains = "RoadBuilderTrainMarks", Routes = "RoadBuilderRouteMarks", Lights = "RoadBuilderLightLines", Driveway = "RoadBuilderDrivewayMark",
}

-- A new folder for marks of a kind (see NAMES), empty: fill it, then show it. (Not Archivable: nothing that copies or saves takes it along.)
function Marks.folder(kind: string): any
	local folder = Instance.new("Folder")
	folder.Name, folder.Archivable = NAMES[kind], false
	return folder
end

-- Has it seen in the viewport, or not (yes: false). In a running game it never is, whatever page is open.
function Marks.show(folder: any, yes: boolean)
	folder.Parent = if yes and not Marks.playing() then CoreGui else nil
end

--------------------------------------------------------------------------------
-- In the Workspace
--------------------------------------------------------------------------------

-- What the script in the place says. (hideAll, below, does the same where the plugin runs.)
Marks.SOURCE = [==[
--[[
	Keeps players from seeing what's there only for building with Road Builder: placed points, saved road points, traffic nodes, walking paths, and the labels
	on examples. Road Builder put it here. It starts with the game: in Studio, while you build, all of that stays as it is. To see it in a game too, turn this
	script off (Enabled, in its Properties). Where the script that drives AI cars is, that one hides the nodes and paths, or not: its attribute HideNodes says.
]]

local CollectionService = game:GetService("CollectionService")

local function hide(top)
	for _, d in top:GetDescendants() do
		if d:IsA("BasePart") then
			d.Transparency, d.CanQuery = 1, false -- (nor does what's shot or clicked there hit it)
		elseif d:IsA("Decal") then
			d.Transparency = 1
		elseif d:IsA("LayerCollector") then
			d.Enabled = false
		elseif d:IsA("Attachment") then
			d.Visible = false
		end
	end
end

local function driven()
	for _, place in { game:GetService("ServerScriptService"), workspace } do
		for _, d in place:GetDescendants() do
			if d:IsA("Script") and d.Enabled and d:GetAttribute("RoadBuilderTraffic") ~= nil then
				return true
			end
		end
	end
	return false
end

for _, top in workspace:GetChildren() do
	if top.Name == "RoadBuilderPoints" or top.Name == "Saved Road Points" then
		hide(top)
	elseif top.Name == "RoadTemplates" then
		for _, d in top:GetDescendants() do
			if d.Name == "Guide" and d:GetAttribute("RoadMode") == "Ignore" then
				hide(d)
			end
		end
	end
end
for _, tag in if driven() then {} else { "RoadBuilderTraffic", "RoadBuilderWalks" } do
	for _, top in CollectionService:GetTagged(tag) do
		if top:IsA("Folder") and top:IsDescendantOf(workspace) then
			hide(top)
		end
	end
end
]==]

local function hide(top: any)
	for _, d in top:GetDescendants() :: { any } do
		if d:IsA("BasePart") then
			d.Transparency, d.CanQuery = 1, false -- (nor does what's shot or clicked there hit it)
		elseif d:IsA("Decal") then
			d.Transparency = 1
		elseif d:IsA("LayerCollector") then
			d.Enabled = false
		elseif d:IsA("Attachment") then
			d.Visible = false
		end
	end
end
-- (whether the script that drives AI cars is there, and on: it hides the nodes and paths itself, or not, see HideNodes in TrafficScript)
local function driven(): boolean
	for _, place in { ServerScriptService, workspace } :: { any } do
		for _, d in place:GetDescendants() do
			if d:IsA("Script") and d.Enabled and d:GetAttribute("RoadBuilderTraffic") ~= nil then
				return true
			end
		end
	end
	return false
end
local function hideAll()
	for _, top in workspace:GetChildren() do
		if top.Name == Config.POINTS_FOLDER or top.Name == "Saved Road Points" then
			hide(top)
		elseif top.Name == Config.TEMPLATES_FOLDER then
			for _, d in top:GetDescendants() do
				if d.Name == "Guide" and d:GetAttribute("RoadMode") == "Ignore" then
					hide(d)
				end
			end
		end
	end
	for _, tag in if driven() then {} else { "RoadBuilderTraffic", "RoadBuilderWalks" } do
		for _, top in CollectionService:GetTagged(tag) do
			if top:IsA("Folder") and top:IsDescendantOf(workspace) then
				hide(top)
			end
		end
	end
end

-- how the script is known, whatever it's called; and that Studio has let this plugin write scripts
local MARK, ALLOWED = "RoadBuilderHider", "RoadBuilder_WritesScripts"

-- Puts the script that hides all that in a game in ServerScriptService, inside whoever's recording, where there's none yet. Studio asks whether a plugin may
-- write scripts, the first time it does: not to have that over somebody's first point, it's only put in with a point (asked: false) once that's known to be allowed.
function Marks.hider(asked: boolean)
	local plugin = PluginRef.plugin
	local may = asked or (plugin ~= nil and plugin:GetSetting(ALLOWED) == true)
	for _, d in ServerScriptService:GetChildren() do
		if d:IsA("Script") then
			if d:GetAttribute(MARK) ~= nil then
				return
			end
			may = may or d:GetAttribute("RoadBuilderTraffic") ~= nil or d:GetAttribute(Config.TRAINS.MARKS.SCRIPT) ~= nil
		end
	end
	if not may then
		return
	end
	local made: any = Instance.new("Script")
	made.Name = "HideRoadPoints"
	local ok = pcall(function()
		made.Source = Marks.SOURCE
	end)
	if not ok then
		made:Destroy() -- (not allowed: they're seen in a published game, as they always were)
		return
	end
	made:SetAttribute(MARK, 1)
	made.Parent = ServerScriptService
	if plugin then
		plugin:SetSetting(ALLOWED, true)
	end
end
-- The same for traffic nodes or walking paths just made (shown: whether they're to be seen in Studio): needless where the cars' own script sees to them.
function Marks.nodes(show: boolean)
	if show and not driven() then
		Marks.hider(true)
	end
end

--------------------------------------------------------------------------------

-- (this is a running game: nothing of it is seen here. What's in the Workspace the server hides, for its players too)
if Marks.playing() then
	for _, name in NAMES do
		local old = CoreGui:FindFirstChild(name)
		while old do
			old:Destroy()
			old = CoreGui:FindFirstChild(name)
		end
	end
	local ok, serves = pcall(function(): boolean
		return RunService:IsServer()
	end)
	if not ok or serves then
		hideAll()
	end
end

return Marks
