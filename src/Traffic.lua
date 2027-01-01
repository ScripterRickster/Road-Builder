--[[
	Traffic: Nodes for AI traffic (AI Traffic tab, see TrafficTab): small markers down the middle of every lane of the roads there are, in the
	order they're driven, each linked to those that may come next, through intersections, roundabouts and ramps too (TrafficGraph finds
	where). They lie in one folder in the Workspace, one in it for each road and each intersection, one in those for each lane and each way
	through, all named as the settings say; what each is stands in its attributes, so nothing has to go by a name. A driving script (see
	TrafficScript), or a game's own, goes by those.

	The folder: RoadBuilderTraffic = 1, Links ("Object Values", "Attributes", "None"), LinkName, NodeHeight, DriveOn. A road's: RoadId, SolidLines
	(true: the lines between its lanes are solid, so nobody changes lanes there). A
	lane's: Lane (1: next to the middle of the road, counting out), Direction ("Forward": along the road's points, "Backward"), Kind ("Car",
	"Bus", "HOV"), RoadId, TurnLane ("Left", "Right": a lane only for turning). An intersection's: Junction. A way's through one: Junction,
	Turn ("Straight", "Left", "Right", "UTurn"; "Enter", "Exit": a roundabout; "Merge", "Leave": a ramp, a slip lane; "Join": from one road on
	into another, or over into a lane that begins past the intersection). A node's: Id, Kind ("Lane", "Turn", "Stop": the last before an intersection, a merge or a level crossing, "Start", "End":
	where nothing leads to it, or on from it), SpeedLimit (studs a second), and, for one traffic stops at, Junction, Control ("Stop": it has a
	stop line or a stop sign, "Yield": it gives way, "Free": it needn't), NoTurnOnRed (true: never at a red light) and Crossing (before a level crossing).
	A game sets Stop on one to hold traffic there.
	A node's front is the way traffic goes there, its top the road's surface's.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local Marks = require(script.Parent.Marks)
local Mirror = require(script.Parent.Mirror)
local PlacedPoints = require(script.Parent.PlacedPoints)
local RoadData = require(script.Parent.RoadData)
local Signs = require(script.Parent.Signs)
local Sources = require(script.Parent.Sources)
local Speeds = require(script.Parent.Speeds)
local TrafficGraph = require(script.Parent.TrafficGraph)
local TramRoutes = require(script.Parent.TramRoutes)

local S = Config.S
local DEFAULTS = Config.DEFAULTS
local CollectionService = Config.CollectionService
local HttpService = RoadData.HttpService
local SavedPoints = PlacedPoints.SavedPoints
local breathe = Config.breathe
local toColor = Config.toColor

local Traffic: any = {}

-- how the folder is found, whatever it's called and wherever it's been put: this attribute, and this tag; what it was laid with
local MARK, SET = "RoadBuilderTraffic", "RoadBuilderTrafficSettings"
-- what a folder of nodes was made of, so one that would come out the same is left as it is
local MADE = "RoadBuilderMade"
-- the built-in arrow (white, tinted): pointing down, as a decal's bottom is at the front of a part it's on top of (a gui's right is: see
-- LaneArrows); and the one nodes had in V 1.23, pointing right, which there is the part's left
local ARROW, LEFT_ARROW = "rbxasset://textures/ui/Backpack/ScrollDownArrow.png", "rbxasset://textures/ui/AvatarContextMenu_Arrow.png"

-- The settings nodes are laid with.
local KEYS = {
	"TrafficNodesAs", "TrafficSpacing", "TrafficNodeSize", "TrafficNodeHeight", "TrafficShow", "TrafficColor", "TrafficArrows", "ArrowTexture",
	"TrafficSpeed", "TrafficBusLanes", "TrafficHOVLanes", "TrafficFolderName", "TrafficRoadName", "TrafficLaneName", "TrafficJunctionName",
	"TrafficTurnName", "TrafficNodeName", "TrafficStartName", "TrafficEndName", "TrafficStopName", "TrafficTurnNodeName", "TrafficLinks",
	"TrafficLinkName",
}
Traffic.KEYS = KEYS

-- The nodes' folder in the place (the first there is), or nil.
function Traffic.found(): Instance?
	for _, f in CollectionService:GetTagged(MARK) do
		if f:IsDescendantOf(workspace) and f:GetAttribute(MARK) == 1 and not f:IsA("LuaSourceContainer") then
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

-- What the nodes there are were laid with (nil: none, or it can't be told).
local function laidWith(folder: Instance?): any
	local text = folder and folder:GetAttribute(SET)
	local ok, set = pcall(HttpService.JSONDecode, HttpService, text)
	return if type(text) == "string" and ok and type(set) == "table" then set else nil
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

-- Name `pattern` for the n-th of its kind: the number at its end, or where it has {n}; {lane}, {road} and {kind} as `about` has them.
local function named(pattern: string, n: number, about: any): string
	local text = if string.find(pattern, "{n}", 1, true) then pattern else pattern .. "{n}"
	text = string.gsub(text, "{(%a+)}", function(key: string): string?
		return if key == "n" then tostring(n) else about[key]
	end)
	return text
end
Traffic.named = named

-- What a node of this kind is called (see named).
local function patternFor(set: any, kind: string): string
	local own = if kind == "Start" then set.TrafficStartName
		elseif kind == "End" then set.TrafficEndName
		elseif kind == "Stop" then set.TrafficStopName
		elseif kind == "Turn" then set.TrafficTurnNodeName
		else ""
	return if own ~= "" then own else set.TrafficNodeName
end

-- (what sets nodes of each kind apart by their color; the rest are in the Node Color)
local KIND_COLORS = { Stop = Color3.fromRGB(255, 60, 50), Start = Color3.fromRGB(70, 220, 90), End = Color3.fromRGB(150, 90, 230) }

-- The part (or attachment) nodes are copied from, one for each kind.
local function templates(set: any): (string) -> any
	local kept: { [string]: any } = {}
	return function(kind: string): any
		if kept[kind] then
			return kept[kind]
		end
		local color = toColor(set.TrafficColor)
		color = KIND_COLORS[kind] or (if kind == "Turn" then color:Lerp(Color3.new(1, 1, 1), 0.45) else color)
		local node: any
		if set.TrafficNodesAs == "Attachments" then
			node = Instance.new("Attachment")
			node.Visible = set.TrafficShow
		else
			node = Instance.new("Part")
			node.Anchored = true
			node.CanCollide, node.CanTouch, node.CanQuery, node.CastShadow = false, false, false, false
			node.TopSurface, node.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			node.Size = Vector3.new(set.TrafficNodeSize, math.max(0.2 * set.TrafficNodeSize, 0.05), set.TrafficNodeSize)
			node.Material, node.Color = Enum.Material.Neon, color
			node.Transparency = if set.TrafficShow then 0.15 else 1
			if set.TrafficShow and set.TrafficArrows then
				if set.ArrowTexture ~= "" then
					-- (one of your own points up in its image: turned to run forward)
					local gui = Instance.new("SurfaceGui")
					gui.Name, gui.Face, gui.LightInfluence, gui.Active = "Arrow", Enum.NormalId.Top, 0, false
					gui.SizingMode, gui.CanvasSize = Enum.SurfaceGuiSizingMode.FixedSize, Vector2.new(100, 100)
					local image = Instance.new("ImageLabel")
					image.BackgroundTransparency, image.Image = 1, Sources.assetUri(set.ArrowTexture)
					image.AnchorPoint, image.Position, image.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1)
					image.Rotation = 90
					image.Parent = gui
					gui.Parent = node
				else
					local arrow = Instance.new("Decal")
					arrow.Name, arrow.Face, arrow.Texture = "Arrow", Enum.NormalId.Top, ARROW
					arrow.Color3 = Color3.fromRGB(15, 15, 20)
					arrow.Parent = node
				end
			end
		end
		kept[kind] = node
		return node
	end
end

-- Lays the nodes graph G has as `set` says, in `folder` (the one there is, kept wherever what would lie there is the same): a list of folders to
-- be, `plans`: { key (what it's of), parent (another's, or nil: folder itself), name, attributes, nodes }.
local function layOut(folder: Instance, G: any, set: any)
	local links, linkName, height = set.TrafficLinks, set.TrafficLinkName, set.TrafficNodeHeight
	local attached = set.TrafficNodesAs == "Attachments"
	local copyOf = templates(set)
	-- what's there already, by what it's of
	local old: { [string]: any } = {}
	local top = 0
	for _, f in folder:GetDescendants() do
		-- (a node: its own attributes, the links it has by whatever name, are no folder's)
		local id, key = f:GetAttribute("Id"), f:GetAttribute("Key")
		if type(id) == "number" then
			top = math.max(top, id)
		elseif type(key) == "string" then
			old[key] = f
		end
	end
	-- (each kept under the number it had; new ones, the first free)
	local function numbers(kind: string): (string) -> number
		local by: { [string]: number }, taken: { [number]: boolean } = {}, {}
		for key, f in old do
			local n = f:GetAttribute("Number")
			if string.sub(key, 1, #kind + 1) == kind .. ":" and type(n) == "number" and not taken[n] then
				by[key], taken[n] = n, true
			end
		end
		local nextFree = 1
		return function(key: string): number
			if not by[key] then
				while taken[nextFree] do
					nextFree += 1
				end
				by[key], taken[nextFree] = nextFree, true
			end
			return by[key]
		end
	end
	local plans: { any } = {}
	local roadNumber, placeNumber = numbers("road"), numbers("place")
	local function text(node: any, name: string): string
		local p, d, u = node.p, node.look, node.up
		return string.format("%s;%.2f,%.2f,%.2f;%.3f,%.3f,%.3f;%.3f,%.3f,%.3f;%s;%.1f;%s;%s;%s", name, p.X, p.Y, p.Z, d.X, d.Y, d.Z, u.X, u.Y, u.Z,
			node.kind, node.speed, node.junction or "", node.control or "", if node.crossing then "x" elseif node.noRed then "n" else "")
	end
	-- (what any of its nodes would come out otherwise by)
	local look = table.concat({
		tostring(set.TrafficNodesAs), tostring(set.TrafficNodeSize), tostring(height), tostring(set.TrafficShow), tostring(set.TrafficArrows),
		tostring(set.ArrowTexture), tostring(links), tostring(linkName), HttpService:JSONEncode(set.TrafficColor),
	}, "|")
	local function plan(key: string, parent: any, name: string, attributes: any, nodes: { any }?, about: any?)
		local one: any = { key = key, parent = parent, name = name, attributes = attributes, nodes = nodes }
		local lines = { look }
		for i, node in nodes or {} do
			node.name = named(patternFor(set, node.kind), i, {
				lane = about.lane, road = about.road, kind = node.kind,
			})
			lines[i + 1] = text(node, node.name)
		end
		one.made = if nodes then digest(table.concat(lines, "\n")) else nil
		table.insert(plans, one)
		return one
	end
	for _, road in G.roads do
		if #road.lanes == 0 then
			continue
		end
		local key = "road:" .. road.id
		local n = roadNumber(key)
		local name = road.name or named(set.TrafficRoadName, n, {})
		local own = plan(key, nil, name, { RoadId = road.id, Number = n, Busy = road.busy, Allow = road.allow, Closed = road.closed,
			SolidLines = road.solid })
		for i, lane in road.lanes do
			plan(key .. "/" .. i, own, named(set.TrafficLaneName, i, { lane = tostring(lane.index), road = name, kind = lane.kind }), {
				RoadId = road.id, Lane = lane.index, Direction = if lane.forward then "Forward" else "Backward", Kind = lane.kind,
				TurnLane = if lane.turns == "left" then "Left" elseif lane.turns == "right" then "Right" else nil,
			}, lane.nodes, { lane = tostring(i), road = name })
		end
	end
	for _, place in G.places do
		local key = "place:" .. place.key
		local n = placeNumber(key)
		local name = named(set.TrafficJunctionName, n, {})
		local own = plan(key, nil, name, { Junction = place.key, Number = n })
		for i, turn in place.turns do
			plan(key .. "/" .. i, own, named(set.TrafficTurnName, i, { kind = turn.turn, road = name }), { Junction = place.key, Turn = turn.turn },
				turn.nodes, { lane = tostring(i), road = name })
		end
	end
	-- the folders, and the nodes in them: those there that would come out the same stay
	local wanted: { [Instance]: boolean } = {}
	for _, one in plans do
		breathe()
		local parent = if one.parent then one.parent.at else folder
		local f = old[one.key]
		local class = if one.nodes and attached then "Part" else "Folder"
		local nodes: { any } = {}
		if f and (f.ClassName ~= class or f.Parent ~= parent) then
			f = nil
		end
		if f and one.nodes then
			for _, c in f:GetChildren() do
				if type(c:GetAttribute("Id")) == "number" then
					table.insert(nodes, c)
				end
			end
			table.sort(nodes, function(a: any, b: any): boolean
				return a:GetAttribute("Id") < b:GetAttribute("Id")
			end)
			if f:GetAttribute(MADE) ~= one.made or #nodes ~= #one.nodes then
				f, nodes = nil, {}
			end
			for _, c in nodes do
				local arrow = c:FindFirstChild("Arrow")
				if arrow and arrow:IsA("Decal") and arrow.Texture == LEFT_ARROW then
					arrow.Texture = ARROW
				end
			end
		end
		local new = f == nil
		f = f or Instance.new(class)
		if f.Name ~= one.name then
			f.Name = one.name
		end
		f:SetAttribute("Key", one.key)
		for _, k in { "Busy", "Allow", "Closed", "SolidLines" } do
			if f:GetAttribute(k) ~= one.attributes[k] then
				f:SetAttribute(k, one.attributes[k]) -- (gone, if it has none now)
			end
		end
		for k, v in one.attributes do
			f:SetAttribute(k, v)
		end
		if one.nodes then
			f:SetAttribute(MADE, one.made)
		end
		if new and class == "Part" then
			-- (what attachments hang from: where the first of them is)
			local at = one.nodes[1]
			f.Anchored, f.Transparency, f.Size = true, 1, Vector3.new(0.2, 0.2, 0.2)
			f.CanCollide, f.CanTouch, f.CanQuery, f.CastShadow = false, false, false, false
			f.CFrame = CFrame.new(at.p + at.up * height)
		end
		one.at = f
		wanted[f] = true
		for i, node in one.nodes or {} do
			local inst = nodes[i]
			if not inst then
				inst = copyOf(node.kind):Clone()
				inst.Name = node.name
				local frame = CFrame.fromMatrix(node.p + node.up * height, node.look:Cross(node.up), node.up, -node.look)
				if attached then
					inst.CFrame = f.CFrame:ToObjectSpace(frame)
				else
					inst.CFrame = frame
				end
				top += 1
				inst:SetAttribute("Id", top)
				inst:SetAttribute("Kind", node.kind)
				inst:SetAttribute("SpeedLimit", math.round(node.speed * 10) / 10)
				inst:SetAttribute("Junction", node.junction)
				inst:SetAttribute("Control", node.control)
				inst:SetAttribute("Crossing", node.crossing)
				inst:SetAttribute("NoTurnOnRed", node.noRed)
				inst.Parent = f
			end
			node.at = inst
		end
		if new then
			f.Parent = parent
		end
	end
	-- (one in another that goes stays in it: taken out of that once it's out of the place, it wouldn't be back with it when this is undone)
	for _, f in old do
		if not wanted[f] and (f.Parent == folder or wanted[f.Parent]) then
			f.Parent = nil
		end
	end
	-- which come next
	for _, one in plans do
		breathe()
		for _, node in one.nodes or {} do
			local inst = node.at
			if links == "Attributes" then
				local ids = {}
				for _, to in node.next do
					table.insert(ids, tostring(to.at:GetAttribute("Id")))
				end
				local all = if #ids > 0 then table.concat(ids, ",") else nil
				if inst:GetAttribute(linkName) ~= all then
					inst:SetAttribute(linkName, all)
				end
			elseif links == "Object Values" then
				local have = {}
				for _, c in inst:GetChildren() do
					if c:IsA("ObjectValue") and c.Name == linkName then
						table.insert(have, c)
					end
				end
				for i, to in node.next do
					local v = have[i]
					if not v then
						v = Instance.new("ObjectValue")
						v.Name = linkName
						v.Value = to.at
						v.Parent = inst
					elseif v.Value ~= to.at then
						v.Value = to.at
					end
				end
				for i = #node.next + 1, #have do
					have[i].Parent = nil
				end
			end
		end
	end
end

-- What a road has of its own (see give), as a table to change.
local function ownOf(rec: any): any
	return if type(rec.traffic) == "table" then table.clone(rec.traffic) else {}
end

-- The road signs traffic goes by (see Signs), as TrafficGraph takes them: stop and yield signs, and speed limits; and models of one's own that are used as
-- those (see OwnSigns). recs: the roads; every: those AI cars don't go by, too.
local SIGNS = { ["Stop Sign"] = "Stop", ["Yield Sign"] = "Yield", ["Speed Limit Sign"] = "Speed", ["Speed Reminder Sign"] = "Speed" }
local function signsThere(recs: any, every: boolean?): any
	local by: { [string]: { any } } = require(script.Parent.OwnSigns).along(recs)
	local R: any = nil
	for _, rec in AddOns.stored("sign") do
		-- (one moved, or copied with its road, since it was built: where it is now)
		R = R or (if rec.moved then TramRoutes.new(recs) else nil)
		local kind, at, own = SIGNS[rec.name], Signs.now(rec, R, recs), rec.settings
		if kind and type(at) == "table" and type(at.id) == "string" and type(at.s) == "number" and (every or own.SignTraffic ~= false) then
			local speed = (tonumber(own.SignSpeed) or 0) * (tonumber(own.SignStuds) or DEFAULTS.SignStuds)
			by[at.id] = by[at.id] or {}
			if kind ~= "Speed" then
				table.insert(by[at.id], {
					s = at.s, dir = if at.dir == -1 then -1 else 1, kind = kind, to = if type(at.to) == "table" and #at.to > 0 then at.to else nil,
				})
			elseif speed > 0 then
				table.insert(by[at.id], {
					s = at.s, dir = if at.dir == -1 then -1 else 1, speed = speed,
					says = string.format("%.4g %s", tonumber(own.SignSpeed) or 0, tostring(own.SignUnit or DEFAULTS.SignUnit)),
				})
			end
		end
	end
	return by
end

-- What says how fast one may go on the roads there are (recs; nil: looked for), for limitAt.
function Traffic.limits(recs: any?): any
	local all = recs or RoadData.storedRoads()
	local folder = Traffic.found()
	local kept = if folder then laidWith(folder) else nil
	return { recs = all, signs = signsThere(all, true), speed = tonumber(kept and kept.TrafficSpeed) or S.TrafficSpeed }
end
-- The road that runs on into road `id` at its end e ("start", "finish"), as the other half of one that was split, and which of its ends does; nil: none.
local function runsOn(recs: any, id: string, e: string): (string?, string?)
	local link = recs[id].links and recs[id].links[e]
	if type(link) == "table" and recs[link.id] then
		return link.id, link.at
	end
	for other, rec in recs do
		for its, back in rec.links or {} do
			if type(back) == "table" and back.id == id and back.at == e then
				return other, its
			end
		end
	end
	return nil, nil
end
-- How fast that is s along road `id`, going the way dir along it, in studs a second, as AI cars have it (see TrafficGraph): what the last speed limit sign
-- passed there says; else what the road has of its own; else the last sign on the road it runs on from; else what's set for all roads.
function Traffic.limitAt(limits: any, id: string, s: number, dir: number): number
	local at: string?, seen = id, {}
	while at and limits.recs[at] and not seen[at .. dir] do
		seen[at .. dir] = true
		local rec = limits.recs[at]
		local best: number?, least = nil, math.huge
		for _, sign in limits.signs[at] or {} do
			local before = (s - sign.s) * dir
			if before < 0 and rec.settings.Closed == true then
				-- (all the way round it)
				before += 1e6
			end
			if sign.speed and (sign.dir or dir) == dir and before >= 0 and before < least then
				best, least = sign.speed, before
			end
		end
		local own = if type(rec.traffic) == "table" then tonumber(rec.traffic.speed) else nil
		if best then
			return best
		elseif own and own > 0 then
			return if at == id then own else limits.speed
		end
		local from, e = runsOn(limits.recs, at, if dir > 0 then "start" else "finish")
		at, dir = from, if e == "start" then -1 else 1
		s = dir * 1e6
	end
	return limits.speed
end

-- Where nodes go on the roads there are, as `set` says: on every one (only: where only(id, what it has of its own) says so): { graph (see
-- TrafficGraph), left (whether most of the roads keep left), recs (the roads), on (nil: every one; { [id] = true }), count (how many roads,
-- lanes, intersections and nodes) }.
local function routes(set: any, only: ((string, any) -> boolean)?): any
	local recs = RoadData.storedRoads()
	local on: any, laid = nil, recs
	if only then
		on, laid = {}, {}
		for id, rec in recs do
			-- (the rest as roads with no traffic: they still meet these)
			local copy = table.clone(rec)
			copy.traffic = ownOf(rec)
			on[id] = if only(id, copy.traffic) then true else nil
			copy.traffic.off = copy.traffic.off or not on[id] or nil
			laid[id] = copy
		end
	end
	local left = 0
	for _, rec in recs do
		left += if rec.ramp then 0 elseif Mirror.left(rec.settings) then 1 else -1
	end
	local G = TrafficGraph.new(laid, RoadData.storedTracks(), {
		spacing = set.TrafficSpacing, bus = set.TrafficBusLanes, hov = set.TrafficHOVLanes, speed = set.TrafficSpeed, signs = signsThere(recs),
	})
	local count = { roads = 0, lanes = 0, places = #G.places, nodes = 0 }
	for _, road in G.roads do
		count.roads += if #road.lanes > 0 then 1 else 0
		count.lanes += #road.lanes
		for _, lane in road.lanes do
			count.nodes += #lane.nodes
		end
	end
	for _, place in G.places do
		for _, turn in place.turns do
			count.nodes += #turn.nodes
		end
	end
	return { graph = G, left = left > 0, recs = recs, on = on, count = count }
end

-- Lays those nodes (R: see routes) in place of those there (none: their folder stays, for when there are some again). Returns their folder.
local function lay(set: any, R: any): Instance
	-- (copies of roads keep the ids their nodes name, and so do points copied with them: see RoadData.settle; and where not every road has
	-- nodes, those that have say so themselves (traffic.here): it goes with them as they're split, joined to others, or built again)
	SavedPoints.rekey(RoadData.settle(R.recs, {}))
	local told = {}
	for id, rec in R.recs do
		local own = ownOf(rec)
		local here = if R.on and R.on[id] then true else nil
		if own.here ~= here and rec.model.Parent and rec.model:GetPivot() == rec.pivot then
			own.here = here
			rec.traffic = if next(own) then own else nil
			RoadData.writeRoad(rec.model, rec)
			told[id] = rec
		end
	end
	SavedPoints.traffic(told)
	local folder = Traffic.found()
	local new = folder == nil
	folder = folder or Instance.new("Folder")
	local f = folder :: any
	if new or f.Name ~= set.TrafficFolderName then
		f.Name = set.TrafficFolderName
	end
	local keep = {}
	for _, k in KEYS do
		keep[k] = set[k]
	end
	for k, v in {
		[MARK] = 1, Links = set.TrafficLinks, LinkName = set.TrafficLinkName, NodeHeight = set.TrafficNodeHeight,
		DriveOn = if R.left then "Left" else "Right", Everywhere = R.on == nil, [SET] = HttpService:JSONEncode(keep),
	} do
		f:SetAttribute(k, v)
	end
	CollectionService:AddTag(f, MARK)
	layOut(f, R.graph, set)
	if new then
		f.Parent = workspace
	end
	Signs.limits()
	return f
end

-- (which roads nodes there are for, see routes: nil for every one)
local function covered(folder: Instance): ((string, any) -> boolean)?
	return if folder:GetAttribute("Everywhere") ~= false then nil else function(_: string, own: any): boolean
		return own.here == true
	end
end

local function panelSettings(): any
	local set = {}
	for _, k in KEYS do
		set[k] = if Config.fits(k, S[k]) then S[k] else DEFAULTS[k]
	end
	return set
end

local function counted(n: number, one: string, more: string?): string
	return string.format("%d %s", n, if n == 1 then one else more or one .. "s")
end

-- Lays nodes on every road (ids: on those roads, and those that have some already), in place of those there; one undo step.
function Traffic.make(ui: any, ids: { string }?)
	local had, only = Traffic.found(), nil :: any
	if ids and not (had and had:GetAttribute("Everywhere") ~= false) then
		only = function(id: string, own: any): boolean
			return table.find(ids, id) ~= nil or (had ~= nil and own.here == true)
		end
	end
	local set = panelSettings()
	local R = routes(set, only)
	local count, folder = R.count, nil :: any
	if not next(R.recs) then
		error("There's no road to put traffic nodes on yet: build one first.", 0)
	elseif count.nodes == 0 then
		error(if only
			then "None of those roads has a lane for traffic: they're left out (Let Traffic Back On Selected Roads undoes that)."
			else "No road here has a lane for traffic: every one is left out (Let Traffic Back On Selected Roads undoes that).", 0)
	end
	ui.record("Make Traffic Nodes", function()
		folder = lay(set, R)
		Marks.nodes(set.TrafficShow)
	end)
	-- (what's selected stays so: the roads, for the tab's other buttons)
	ui.setStatus(string.format("Made %s on %s (%s)%s, in Workspace > %s.", counted(count.nodes, "traffic node"), counted(count.roads, "road"),
		counted(count.lanes, "lane"), if count.places > 0 then " and " .. counted(count.places, "place") .. " they meet or merge" else "", folder.Name))
end

-- Takes the nodes away; one undo step.
function Traffic.remove(ui: any)
	if not Traffic.found() then
		error("There are no traffic nodes to remove.", 0)
	end
	ui.record("Remove Traffic Nodes", function()
		local folder = Traffic.found()
		while folder do
			folder.Parent = nil
			folder = Traffic.found()
		end
	end)
	ui.setStatus("Removed the traffic nodes. (Ctrl+Z brings them back.)")
end

-- After roads were built (inside that recording): the nodes there are laid again on them as they now are, with what they were laid with.
-- Returns how many there are now (nil: none, or they're left as they are: Auto Update Nodes), and why not, if they couldn't be.
function Traffic.follow(): (number?, string?)
	local folder = Traffic.found()
	if not folder or S.TrafficFollow == false then
		return nil, nil
	end
	local set, kept = panelSettings(), laidWith(folder)
	for _, k in if kept then KEYS else {} do
		if Config.fits(k, kept[k]) then
			set[k] = kept[k]
		end
	end
	local ok, R = pcall(routes, set, covered(folder))
	if not ok then
		return nil, tostring(R)
	end
	lay(set, R)
	return R.count.nodes, nil
end

-- What the roads with these ids have of their own (own: { name ("": none), speed (0: as the rest), off (no traffic on them), busy (how much traffic,
-- in percent), allow (whose: see Config.TRAFFIC.ALLOW), closed (cars there drive out, no others in) }, each only where given), kept with each road;
-- then the nodes there are laid again; one undo step. Returns what became of those, for the status.
function Traffic.give(ui: any, ids: { string }, own: any): string
	local done = 0
	local nodes: number?, why: string? = nil, nil
	-- (what a speed limit sign on one of them says, if that's another speed than the road's own from now on; and how many do)
	local says, others = "", 0
	ui.record("Traffic On Selected Roads", function()
		local recs = RoadData.storedRoads()
		SavedPoints.rekey(RoadData.settle(recs, {}))
		local told = {}
		for _, id in ids do
			local rec = recs[id]
			if rec and rec.model and rec.model.Parent then
				local kept = ownOf(rec)
				if own.name ~= nil then
					kept.name = if own.name ~= "" then own.name else nil
				end
				if own.speed ~= nil then
					kept.speed = if own.speed > 0 then own.speed else nil
				end
				if own.off ~= nil then
					kept.off = if own.off then true else nil
				end
				if own.busy ~= nil then
					kept.busy = if own.busy ~= 100 then own.busy else nil
				end
				if own.allow ~= nil then
					kept.allow = if own.allow ~= "Everyone" then own.allow else nil
				end
				if own.closed ~= nil then
					kept.closed = if own.closed then true else nil
				end
				rec.traffic = if next(kept) then kept else nil
				RoadData.writeRoad(rec.model, rec)
				told[id] = rec
				done += 1
			end
		end
		if done == 0 then
			error("Select one or more roads this plugin built first (in the viewport, or in Workspace > Roads).", 0)
		end
		SavedPoints.traffic(told)
		Signs.limits()
		for id, signs in if (own.speed or 0) > 0 then signsThere(recs) else {} do
			for _, sign in if told[id] then signs else {} do
				if sign.speed and math.abs(sign.speed - own.speed) > 0.5 then
					says, others = sign.says or Speeds.say(sign.speed), others + 1
				end
			end
		end
		nodes, why = Traffic.follow()
	end)
	local more = if others == 1 then string.format(" A speed limit sign there says %s: cars that pass it go by that.", tostring(says))
		elseif others > 1 then string.format(" %d speed limit signs there say something else: cars that pass them go by those.", others)
		else ""
	return (if nodes == 0 then "There are no traffic nodes now: no road they're for has a lane for traffic."
		elseif nodes then string.format("The traffic nodes were made again: %d now.", nodes)
		elseif why then "The traffic nodes stay as they are: " .. why
		elseif Traffic.found() then "Press a Make Traffic Nodes button for the nodes to have it too."
		else "It's used once there are traffic nodes.") .. more
end

return Traffic
