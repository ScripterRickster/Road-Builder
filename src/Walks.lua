--[[
	Walks: Walking paths for AI people (AI Cars tab): the nodes of WalkGraph, laid in the place - a folder in the Workspace, one in it for each road, and
	in those a small marker for each node, linked to those one can walk on to. DriverPeople, in the driving script, or a game's own script goes by
	them; what each is stands in its attributes. They're laid again when roads are built, changed or taken away (follow; changed, by whoever built something: once
	for all of it, see together), what stays the same as it is, and only what's near a change measured anew (see WalkGraph). A tag finds their folder.

	The folder: RoadBuilderWalks = 1, NodeHeight (how high the nodes hang over what's walked on), Everywhere (whether every road has them). A road's: RoadId. A
	node's: Id, Links (the Ids of those next to it, with commas), Width (how wide what's walked on is there, in studs), Kind ("Walk"; "Cross": at the curb, where a
	crosswalk begins), and for one of those Crosses (the Id of the one at the other end of it) and Signal (the number of the way whose pedestrian
	signals are there: the attribute Crosses of a PSignal, see TrafficLights; none: there are no signals). OnRoad = true: on a crosswalk, between its two ends.
]]

local Config = require(script.Parent.Config)
local Marks = require(script.Parent.Marks)
local PlacedPoints = require(script.Parent.PlacedPoints)
local RoadData = require(script.Parent.RoadData)
local WalkGraph = require(script.Parent.WalkGraph)

local S = Config.S
local DEFAULTS = Config.DEFAULTS
local CollectionService = Config.CollectionService
local HttpService = RoadData.HttpService
local SavedPoints = PlacedPoints.SavedPoints
local breathe = Config.breathe

local Walks: any = {}

local NAME, MARK, SET, MADE = "WalkingPaths", "RoadBuilderWalks", "RoadBuilderWalksSettings", "RoadBuilderMade"
-- the settings of the panel they're laid with: the traffic nodes' own
local KEYS = { "TrafficNodesAs", "TrafficSpacing", "TrafficNodeSize", "TrafficNodeHeight", "TrafficShow", "TrafficRoadName" }
local COLORS = { Walk = Color3.fromRGB(255, 205, 70), Cross = Color3.fromRGB(255, 110, 40), Road = Color3.fromRGB(255, 235, 170) }

-- The walking paths' folder in the place, wherever it's been put; nil: there are none.
function Walks.found(): any
	for _, f in CollectionService:GetTagged(MARK) do
		if f:GetAttribute(MARK) == 1 and f:IsDescendantOf(workspace) then
			return f
		end
	end
	for _, f in workspace:GetChildren() do
		if f:IsA("Folder") and f:GetAttribute(MARK) == 1 then
			return f
		end
	end
	return nil
end

local function panelSettings(): any
	local set = {}
	for _, k in KEYS do
		set[k] = if Config.fits(k, S[k]) then S[k] else DEFAULTS[k]
	end
	return set
end

-- The pedestrian signals there are: { number (the way whose road they're across), road (its id), heading (the way its traffic goes), at }.
local function signalsThere(): { any }
	local list = {}
	for _, lights in workspace:GetDescendants() do
		if lights:IsA("Model") and lights:GetAttribute("RoadBuilderLights") ~= nil then
			for _, m in lights:GetDescendants() do
				local number = if m:IsA("Model") then tonumber(m:GetAttribute("Crosses")) else nil
				local way = if number then lights:FindFirstChild(tostring(number)) else nil
				if way then
					table.insert(list, { number = number, road = way:GetAttribute("Road"), heading = way:GetAttribute("Heading"), at = m:GetPivot().Position })
				end
			end
		end
	end
	return list
end

-- Which of them is for crossing road `over` from p to q: its number, or nil.
local function signalAt(signals: { any }, over: string, p: any, q: any): number?
	local v = Vector3.new(q.X - p.X, 0, q.Z - p.Z)
	local best: number?, least = nil, 14
	for _, s in signals do
		local far = Vector3.new(s.at.X - p.X, 0, s.at.Z - p.Z).Magnitude
		local across = typeof(s.heading) ~= "Vector3" or v.Magnitude < 0.1 or math.abs(s.heading:Dot(v.Unit)) < 0.6
		if far < least and across and (s.road == nil or s.road == over) and math.abs(s.at.Y - p.Y) < 25 then
			best, least = s.number, far
		end
	end
	return best
end

-- A short stand-in for text.
local function digest(text: string): string
	local a, b = 5381, 52711
	for i = 1, #text do
		local c = string.byte(text, i)
		a = (a * 33 + c) % 4294967296
		b = (b * 31 + c) % 4294967291
	end
	return string.format("%08x%08x", a, b)
end

-- A node's marker, for one of `kind` ("Walk", "Cross", "Road": on a crosswalk).
local function marker(set: any, kind: string): any
	if set.TrafficNodesAs == "Attachments" then
		local a = Instance.new("Attachment")
		a.Visible = set.TrafficShow
		return a
	end
	local p: any = Instance.new("Part")
	local wide = 0.7 * set.TrafficNodeSize
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size = Vector3.new(wide, math.max(0.2 * wide, 0.05), wide)
	p.Material, p.Color, p.Transparency = Enum.Material.Neon, COLORS[kind], if set.TrafficShow then 0.15 else 1
	return p
end

-- Lays graph G (see WalkGraph) as `set` says, in place of the paths there are: a road's folder whose nodes would come out the same stays. everywhere:
-- whether they're on every road. Returns their folder.
local function lay(set: any, G: any, recs: any, everywhere: boolean): any
	local folder = Walks.found()
	local new = folder == nil
	folder = folder or Instance.new("Folder")
	folder.Name = if new then NAME else folder.Name
	local keep = {}
	for _, k in KEYS do
		keep[k] = set[k]
	end
	for k, v in { [MARK] = 1, NodeHeight = set.TrafficNodeHeight, Everywhere = everywhere, [SET] = HttpService:JSONEncode(keep) } do
		if folder:GetAttribute(k) ~= v then
			folder:SetAttribute(k, v)
		end
	end
	CollectionService:AddTag(folder, MARK)
	-- (those there: by the road they're of; and the highest Id, and Number, there's been)
	local old: { [string]: any }, top, number = {}, 0, 0
	for _, f in folder:GetChildren() do
		local id = f:GetAttribute("RoadId")
		if type(id) == "string" then
			old[id] = f
			number = math.max(number, tonumber(f:GetAttribute("Number")) or 0)
		end
		for _, d in f:GetDescendants() do
			top = math.max(top, tonumber(d:GetAttribute("Id")) or 0)
		end
	end
	local roads: { string }, by: { [string]: { any } } = {}, {}
	for _, node in G.nodes do
		if not by[node.road] then
			by[node.road] = {}
			table.insert(roads, node.road)
		end
		table.insert(by[node.road], node)
	end
	table.sort(roads)
	local height, attached = set.TrafficNodeHeight, set.TrafficNodesAs == "Attachments"
	local copies: { [string]: any } = {}
	for _, id in roads do
		breathe()
		local nodes = by[id]
		local lines = { tostring(set.TrafficNodesAs), tostring(set.TrafficNodeSize), tostring(height), tostring(set.TrafficShow) }
		for _, node in nodes do
			table.insert(lines, string.format("%.2f,%.2f,%.2f;%s;%s;%.1f", node.p.X, node.p.Y, node.p.Z, node.kind, tostring(node.onRoad == true), node.width))
		end
		local made = digest(table.concat(lines, "\n"))
		local f = old[id]
		local there = {}
		for _, d in if f and f:GetAttribute(MADE) == made then f:GetDescendants() else {} do
			if tonumber(d:GetAttribute("Id")) then
				table.insert(there, d)
			end
		end
		table.sort(there, function(a: any, b: any): boolean
			return a:GetAttribute("Id") < b:GetAttribute("Id")
		end)
		local own = recs[id] and recs[id].traffic
		local name = type(own) == "table" and type(own.name) == "string" and own.name ~= "" and own.name
		if f and #there == #nodes then
			for i, node in nodes do
				node.at = there[i]
			end
			if name and f.Name ~= name then
				f.Name = name
			end
			continue
		end
		local n = if f then tonumber(f:GetAttribute("Number")) else nil
		if not n then
			number += 1
			n = number
		end
		f = Instance.new("Folder")
		f.Name = name or (tostring(set.TrafficRoadName) .. tostring(n))
		f:SetAttribute("RoadId", id)
		f:SetAttribute("Number", n)
		f:SetAttribute(MADE, made)
		local holder: any = f
		if attached then
			holder = Instance.new("Part")
			holder.Name, holder.Anchored, holder.Transparency, holder.Size = "Nodes", true, 1, Vector3.new(0.2, 0.2, 0.2)
			holder.CanCollide, holder.CanTouch, holder.CanQuery, holder.CastShadow = false, false, false, false
			holder.CFrame = CFrame.new(nodes[1].p)
			holder.Parent = f
		end
		for i, node in nodes do
			local look = if node.onRoad then "Road" else node.kind
			copies[look] = copies[look] or marker(set, look)
			local m = copies[look]:Clone()
			m.Name = (if node.onRoad then "Crosswalk" else node.kind) .. i
			local p = node.p + Vector3.new(0, height, 0)
			local to = node.links[1] and node.links[1].p - node.p or Vector3.zero
			local frame = if to.X ^ 2 + to.Z ^ 2 > 0.01 then CFrame.lookAt(p, p + Vector3.new(to.X, 0, to.Z)) else CFrame.new(p)
			m.CFrame = if attached then holder.CFrame:ToObjectSpace(frame) else frame
			top += 1
			m:SetAttribute("Id", top)
			m:SetAttribute("Kind", node.kind)
			m:SetAttribute("Width", math.round(node.width * 10) / 10)
			m:SetAttribute("OnRoad", if node.onRoad then true else nil)
			m.Parent = holder
			node.at = m
		end
		if old[id] then
			old[id].Parent = nil
		end
		old[id] = nil
		f.Parent = folder
	end
	for id, f in old do
		if not by[id] then
			f.Parent = nil
		end
	end
	-- which come next, and what's across
	local signals = signalsThere()
	for _, node in G.nodes do
		local ids = {}
		for _, to in node.links do
			table.insert(ids, to.at:GetAttribute("Id"))
		end
		table.sort(ids)
		for k, v in {
			Links = table.concat(ids, ","), Crosses = if node.crosses then node.crosses.at:GetAttribute("Id") else false,
			Signal = if node.crosses then signalAt(signals, node.over, node.p, node.crosses.p) or false else false,
		} do
			local value: any = if v == false then nil else v
			if node.at:GetAttribute(k) ~= value then
				node.at:SetAttribute(k, value)
			end
		end
	end
	if new then
		folder.Parent = workspace
	end
	return folder
end

-- (whether road rec has walking paths of its own, where not every road does: kept with it, as it's split, joined to others or built again)
local function has(rec: any): boolean
	return type(rec.traffic) == "table" and rec.traffic.walk == true
end

local function counted(n: number, one: string): string
	return string.format("%d %s%s", n, one, if n == 1 then "" else "s")
end

-- Makes walking paths on every road that has a sidewalk (ids: on those roads, and those that have some already), in place of those there; one undo step.
function Walks.make(ui: any, ids: { string }?)
	local recs = RoadData.storedRoads()
	if not next(recs) then
		error("There's no road to walk beside yet: build one with a sidewalk first.", 0)
	elseif ids and #ids == 0 then
		error("Select one or more roads this plugin built first (in the viewport, or in Workspace > Roads).", 0)
	end
	local had, only = Walks.found(), nil :: any
	if ids and not (had and had:GetAttribute("Everywhere") ~= false) then
		only = {}
		for id, rec in recs do
			only[id] = if table.find(ids, id) or (had ~= nil and has(rec)) then true else nil
		end
	end
	local set = panelSettings()
	WalkGraph.forget() -- (all of it measured anew: with whatever's been put on the sidewalks by hand)
	local G = WalkGraph.new(recs, RoadData.storedTracks(), { spacing = set.TrafficSpacing, only = only })
	if #G.nodes == 0 then
		error((if only then "None of those roads has a sidewalk to walk on" else "No road here has a sidewalk to walk on")
			.. ": turn on Left Sidewalk or Right Sidewalk (Road > Sidewalks), then build it again.", 0)
	end
	local folder: any = nil
	ui.record("Make Walking Paths", function()
		SavedPoints.rekey(RoadData.settle(recs, {}))
		local told = {}
		for id, rec in recs do
			local want = if only and only[id] then true else nil
			if has(rec) ~= (want == true) and rec.model and rec.model.Parent then
				local own = if type(rec.traffic) == "table" then table.clone(rec.traffic) else {}
				own.walk = want
				rec.traffic = if next(own) then own else nil
				RoadData.writeRoad(rec.model, rec)
				told[id] = rec
			end
		end
		SavedPoints.traffic(told)
		folder = lay(set, G, recs, only == nil)
		Marks.nodes(set.TrafficShow)
	end)
	local along = 0
	for _, f in folder:GetChildren() do
		along += if only == nil or only[f:GetAttribute("RoadId")] then 1 else 0
	end
	ui.setStatus(string.format("Made walking paths along %s: %s, over %s, in Workspace > %s. (People walk there once the traffic script has People At Once "
		.. "above 0.)", counted(along, "road"), counted(#G.nodes, "node"), counted(#G.crossings, "crosswalk"), folder.Name))
end

-- Takes the walking paths away; one undo step.
function Walks.remove(ui: any)
	if not Walks.found() then
		error("There are no walking paths to remove.", 0)
	end
	ui.record("Remove Walking Paths", function()
		local folder = Walks.found()
		while folder do
			folder.Parent = nil
			folder = Walks.found()
		end
	end)
	ui.setStatus("Removed the walking paths. (Ctrl+Z brings them back.)")
end

-- After roads were built (inside that recording): the paths there are laid again on them as they now are, with what they were laid with. Returns
-- how many nodes there are now (nil: there are none, or they're left as they are: Auto Update Nodes), and why not, if they couldn't be.
function Walks.follow(): (number?, string?)
	local folder = Walks.found()
	if not folder or S.TrafficFollow == false then
		return nil, nil
	end
	local set = panelSettings()
	local text = folder:GetAttribute(SET)
	local ok, kept = pcall(HttpService.JSONDecode, HttpService, text)
	for _, k in if type(text) == "string" and ok and type(kept) == "table" then KEYS else {} do
		if Config.fits(k, kept[k]) then
			set[k] = kept[k]
		end
	end
	local recs = RoadData.storedRoads()
	local everywhere, only = folder:GetAttribute("Everywhere") ~= false, nil :: any
	if not everywhere then
		only = {}
		for id, rec in recs do
			only[id] = if has(rec) then true else nil
		end
	end
	local done, G = pcall(WalkGraph.new, recs, RoadData.storedTracks(), { spacing = set.TrafficSpacing, only = only })
	if not done then
		return nil, tostring(G)
	end
	lay(set, G, recs, everywhere)
	return #G.nodes, nil
end

-- Something was built, or taken away, that they may run by (inside that recording): they follow it; or, while several things are being built as one (see
-- together), once all of that is done.
local together, late = 0, false
function Walks.changed()
	if together > 0 then
		late = true
	else
		Walks.follow()
	end
end
-- Runs fn, which builds several things in one recording.
function Walks.together(fn: () -> ())
	together += 1
	local done = false
	Config.during(function()
		together -= 1
		if together == 0 and not done then
			late = false
		end
	end, function()
		fn()
		done = true
	end)
	if together == 0 and late then
		late = false
		Walks.follow()
	end
end
-- The same with `record` (see Templates.record) starting that recording, called `name`.
function Walks.recorded(record: any, name: string, fn: () -> ())
	record(name, function()
		Walks.together(fn)
	end)
end

return Walks
