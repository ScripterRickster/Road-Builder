--[[
	Unions: Which kinds of piece what's built is made of (Materials.KINDS), and what each part is to be built from (Materials.classes); merging
	plain parts into unions (Materials.unionModel, unionFilter), and MeshPart bricks for those whose makers lay plain parts
	(Materials.bricks). Generated Meshes: see GeneratedMeshes.
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local CustomMaterials = require(script.Parent.CustomMaterials)
local OwnModels = require(script.Parent.OwnModels)

local DEFAULTS = Config.DEFAULTS
local Materials = CustomMaterials.Materials

-- What stands beside a road or a track, each in a Model of its own, stays as it was built (gates to turn, lamps to light), but for what
-- `keep` takes (see Materials.unionModel).
local APART = {
	LevelCrossing = true, OverheadWires = true, RailSignals = true, BufferStops = true, SwitchGear = true, StopFurniture = true,
}

-- Union Parts: model's plain parts (blocks, wedges, cylinders; not MeshParts, nor parts carrying anything such as a decal
-- or texture) merged into unions, model by model (sub-models and folders each on their own): those of one look
-- (material, variant, transparency, reflectance, collision, shadows; each keeps its own color) in batches of up to 40
-- lying near one another, each batch's union taking the name most of them had. A batch whose union fails stays as parts.
-- op(first, others) makes a union (default first:UnionAsync(others), precise collisions where they collide); keep
-- (optional): which plain parts to take (a function of the part, see Materials.unionFilter; else every one). Returns
-- the parts taken in and the unions made.
function Materials.unionModel(model: any, op: any?, keep: any?): (number, number)
	local unite: any = op
		or function(first: any, others: { any }): any
			return first:UnionAsync(others, if first.CanCollide
				then Enum.CollisionFidelity.PreciseConvexDecomposition
				else Enum.CollisionFidelity.Box)
		end
	local taken, made = 0, 0
	local function visit(container: any)
		local groups: { [string]: { any } } = {}
		for _, c in container:GetChildren() do
			if c:IsA("Model") or c:IsA("Folder") then
				if not APART[c.Name] or keep then
					visit(c)
				end
			elseif (c.ClassName == "Part" or c.ClassName == "WedgePart" or c.ClassName == "CornerWedgePart")
				and #c:GetChildren() == 0
				and (not keep or keep(c))
			then
				local key = table.concat({
					tostring(c.Material), tostring(c.MaterialVariant), tostring(c.Transparency), tostring(c.Reflectance),
					tostring(c.CanCollide), tostring(c.CastShadow), tostring(c.CanQuery), tostring(c.CanTouch),
				}, "|")
				groups[key] = groups[key] or {}
				table.insert(groups[key], c)
			end
		end
		for _, list in groups do
			if #list >= 2 then
				-- (near one another: in order along the way they spread furthest)
				local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
				for _, p in list do
					lo, hi = lo:Min(p.CFrame.Position), hi:Max(p.CFrame.Position)
				end
				local span = hi - lo
				local axis = if span.X >= span.Z then Vector3.xAxis else Vector3.zAxis
				table.sort(list, function(a: any, b: any): boolean
					return a.CFrame.Position:Dot(axis) < b.CFrame.Position:Dot(axis)
				end)
				for first = 1, #list, 40 do
					local batch = table.move(list, first, math.min(first + 39, #list), 1, {})
					if #batch >= 2 then
						local names: { [string]: number } = {}
						local name, most = batch[1].Name, 0
						for _, p in batch do
							names[p.Name] = (names[p.Name] or 0) + 1
							if names[p.Name] > most then
								name, most = p.Name, names[p.Name]
							end
						end
						local ok, union = pcall(unite, batch[1], table.move(batch, 2, #batch, 1, {}))
						if ok and union then
							union.Name = name
							union.UsePartColor = false
							union.Anchored = true
							union.Material, union.MaterialVariant = batch[1].Material, batch[1].MaterialVariant
							union.CanCollide, union.CanTouch, union.CanQuery = batch[1].CanCollide, batch[1].CanTouch, batch[1].CanQuery
							union.CastShadow = batch[1].CastShadow
							union.Parent = container
							for _, p in batch do
								p:Destroy()
							end
							taken += #batch
							made += 1
						end
					end
				end
			end
		end
	end
	visit(model)
	return taken, made
end

-- The kinds of piece a Generated road is built of, each by its setting ("Part", "Union", "MeshPart" or "Generated Mesh",
-- see RoadAs): the names of the parts it's made of. The road (and intersections, ramps; a sharp corner's fill keeps the
-- name Part), its markings (bike symbols too), barriers (posts and curbs between lanes too), sidewalks and curbs (a
-- raised median's, along its sides, go with the median: see Materials.classes; driveways too), the median (its paved ends too, see
-- Median End; roundabouts', cul-de-sacs' and slip lanes' islands), custom emergency lanes, bike lanes' paint, the platform (and the fill
-- under banked curves, see Banking), what's placed along it (speed bumps, raised crosswalks, manhole covers, storm drains) and a
-- bridge's parts (see Bridges); a railway track's, with its paving over the roads it crosses (see Rails, Crossings), and a tram line's; a
-- station's or a stop's. What stands beside a track, or at a level crossing, goes by where it is (see PLACES). What's no
-- kind's (a custom barrier's or custom bridge's own parts) is merged only with every kind set to Union (see Materials.unionFilter).
Materials.KINDS = {
	RoadAs = { "Road", "RoadTaper", "Part" },
	LinesAs = {
		"Line", "Dash", "StopLine", "Crosswalk", "TurnArrow", "YieldLine", "GuideLine", "BikeSymbol", "ParkingLine", "LaneText",
		"LaneSymbol", "BoxLine", "BumpMarking",
	},
	BarriersAs = {
		"Barrier", "Guardrail", "Post", "Blockout", "Bracket", "EndMarker", "LaneBarrier", "LanePost", "BikePost", "Separator",
	},
	SidewalksAs = { "Sidewalk", "Curb", "CurbRamp", "TactilePaving", "Driveway" },
	MedianAs = { "Median", "Refuge", "Island", "IslandCurb", "Apron" },
	ShouldersAs = { "Shoulder" },
	BikeLanesAs = { "BikeLane" },
	ParkingAs = { "Parking", "WheelStop" },
	TransitLanesAs = { "TransitLane", "HOVLane" },
	PlatformAs = { "Platform", "BankFill" },
	StreetAs = {
		"SpeedBump", "RaisedCrosswalk", "ManholeCover", "ManholeFrame", "DrainCover", "DrainGrate", "DrainOpening", "DrainSlot",
	},
	BridgesAs = {
		"BridgeDeck", "BridgePier", "BridgeAbutment", "BridgeTower", "BridgeTruss", "BridgeArch", "BridgeBracing", "BridgeCable",
		"BridgeHanger", "BridgeRailing",
	},
	TunnelsAs = {},
	TracksAs = { "Rail", "Sleeper", "TrackBed", "TrackBeam", "CrossingPanel", "Flangeway", "CheckRail", "TramRail",
		"TramGroove", "TramPaving" },
	StopsAs = {
		"Bench", "CanopyBeam", "CanopyPost", "CanopyRoof", "LampHead", "LampPost", "NameBoard", "NamePost", "RoofEdge", "RoofPanel",
		"ShelterName", "ShelterPost", "ShelterRail", "ShelterRoof", "ShelterWall", "StopBase", "StopColumn", "StopEdge", "StopPlatform",
		"StopPole", "StopPost", "StopRail", "StopRamp", "StopSign", "StopStep",
	},
}
Materials.KINDS.LightsAs, Materials.KINDS.SignsAs = Config.LIGHTS.PIECES, Config.SIGNS.PIECES
-- (a tunnel's parts, by role: each role's name is a setting, see Config.TUNNEL_ROLES: these are their defaults, a
-- road's own names besides, see Materials.classes)
for _, r in Config.TUNNEL_ROLES do
	table.insert(Materials.KINDS.TunnelsAs, r.default)
end
-- (what stands beside a track or a tram line, in Models of these names: all of it by this setting)
local PLACES = { OverheadWires = "TracksideAs", RailSignals = "TracksideAs", BufferStops = "TracksideAs", SwitchGear = "TracksideAs" }
-- (a level crossing's signs, lights and gates are built with the road, but as its track says: kept on their Model, LevelCrossing, by this
-- attribute; none: plain parts)
Materials.FROM = "BuiltFrom"
-- (those by name whose makers know no MeshPart bricks: see Materials.bricks)
local PLAIN = { LanePost = true, BikePost = true, Separator = true, Island = true, IslandCurb = true, Apron = true }
-- (a bus stop's box and words on the road: its own)
local STOP_PAINT = { BoxLine = true, LaneText = true }
-- (the kinds that lie along a road and lean with it)
local ALONG: { [string]: boolean } = {}
for key, names in Materials.KINDS do
	if table.find(Config.PIECE_KEYS, key) and key ~= "BridgesAs" and key ~= "TunnelsAs" then
		for _, name in names do
			ALONG[name] = true
		end
	end
end

-- What each part of a model built with settings `set` is to be built from: a function of the part, giving "Part", "Union", "MeshPart" or
-- "Generated Mesh"; "" where it stays as it was built, whatever the rest is (what moves or lights up by itself, the user's own models); nil
-- for one that's no kind's. And whether that isn't by its name alone, as its maker takes it. A part goes by its name (see Materials.KINDS);
-- a tunnel's by its names alone and the road's own by theirs, so one named as the other's are (a tunnel's Wall Parts named WheelStop,
-- say) goes with its own kind; what stands beside a track or at a crossing by where it is (see PLACES, Materials.FROM); what lies on a
-- banked curve by Banked Curves, where that's set apart from the rest (see Banking.mark). whole ("StopsAs", "LightsAs", "SignsAs"): a stop's, traffic
-- lights' or a sign's, all by that.
function Materials.classes(set: any, whole: string?): (any) -> (string?, boolean?)
	local function get(key: string): string
		return set[key] or DEFAULTS[key]
	end
	local byName: { [string]: string } = {}
	local tunnel: { [string]: string } = {}
	for key, names in Materials.KINDS do
		-- (traffic lights' and signs' go by their own model alone, see whole: a level crossing has a SignPost too)
		local into = if key == "TunnelsAs" then tunnel else byName
		for _, name in if key == "LightsAs" or key == "SignsAs" then {} else names do
			into[name] = get(key)
		end
	end
	-- (a tunnel's parts by the names that road gave them, see Config.TUNNEL_ROLES)
	for _, r in Config.TUNNEL_ROLES do
		local name = set[r.key]
		if type(name) == "string" and name:match("%S") then
			tunnel[name] = get("TunnelsAs")
		end
	end
	local banked = get("BankedAs")
	local leaning = if banked ~= Config.BANKED_AS[1] then Banking.leaning else {}
	-- (each model's place: { own, key, gear (what a crossing's is built from), tunnel }, found once; up to the road's or the track's
	-- own model, the first one up with a RoadBuilderId, see RoadData)
	local places: { [any]: any } = {}
	local function placeOf(c: any): any
		if not places[c] then
			local at: any = {}
			local a = c
			while a and a ~= workspace do
				if a:GetAttribute(OwnModels.ATTR) then
					at.own = true
				elseif a:IsA("Model") and PLACES[a.Name] then
					at.key = PLACES[a.Name]
				elseif a:IsA("Model") and a.Name == "LevelCrossing" then
					at.gear = a:GetAttribute(Materials.FROM) or DEFAULTS.CrossingsAs
				elseif a:IsA("Model") and a.Name == "Tunnel" then
					at.tunnel = true
				elseif a:GetAttribute("RoadBuilderId") == nil then
					a = a.Parent
					continue
				end
				break
			end
			places[c] = at
		end
		return places[c]
	end
	-- a raised median's curbs (named Curb, as a sidewalk's are) go with the median: told apart by the Median part each
	-- runs beside (in the same run, lying along it, as far across from its middle as half their widths together);
	-- medians: each container's Median parts, found once
	local medians: { [any]: { any } } = {}
	local function byMedian(p: any): boolean
		local list = medians[p.Parent]
		if not list then
			list = {}
			for _, m in p.Parent:GetChildren() do
				if m.Name == "Median" and m:IsA("BasePart") then
					table.insert(list, m)
				end
			end
			medians[p.Parent] = list
		end
		for _, m in list do
			local q = m.CFrame:PointToObjectSpace(p.CFrame.Position)
			if math.abs(p.CFrame.LookVector:Dot(m.CFrame.LookVector)) > 0.999 and math.abs(q.Z) <= (m.Size.Z + p.Size.Z) / 2
				and math.abs(q.X) <= (m.Size.X + p.Size.X) / 2 + 0.01
			then
				return true
			end
		end
		return false
	end
	return function(p: any): (string?, boolean?)
		local c = p.Parent
		local at = placeOf(c)
		if at.own then
			return "", true
		elseif at.tunnel then
			return tunnel[p.Name], false
		elseif at.key or whole or (at.gear and not byName[p.Name]) then
			-- (a lamp the scripts light up, by its attribute; what a gate or a signal's arm turns on)
			if p:GetAttribute("Lamp") ~= nil or p:GetAttribute("Aspect") ~= nil or (c:IsA("Model") and c.PrimaryPart == p) then
				return "", true
			elseif at.key then
				return get(at.key), true
			elseif whole then
				return if table.find(Materials.KINDS[whole], p.Name) or STOP_PAINT[p.Name] then get(whole) else "", true
			end
			return at.gear, true
		elseif leaning[p] and ALONG[p.Name] then
			return banked, true
		elseif p.Name == "Curb" and get("MedianAs") ~= get("SidewalksAs") and byMedian(p) then
			return get("MedianAs"), false
		end
		return byName[p.Name], PLAIN[p.Name] == true
	end
end

-- Whether any of a model's parts may be built from `as`, by the settings `set` it was built with (see Materials.classes).
local function asks(set: any, as: string, model: any, whole: string?): boolean
	for key in Materials.KINDS do
		if (set[key] or DEFAULTS[key]) == as and (whole == nil or key == whole) then
			return true
		end
	end
	if not whole and ((set.TracksideAs or DEFAULTS.TracksideAs) == as or (set.BankedAs == as and next(Banking.leaning) ~= nil)) then
		return true
	end
	for _, c in if whole then {} else model:GetChildren() do
		if c.Name == "LevelCrossing" and c:GetAttribute(Materials.FROM) == as then
			return true
		end
	end
	return false
end

-- Which of model's parts are to be built from `as` ("Union", "Generated Mesh"), by the settings `set` it was built with: a function of the
-- part (see Materials.classes), or nil where none is. whole: see there.
function Materials.kindFilter(set: any, as: string, model: any, whole: string?): any
	if (set.Style or DEFAULTS.Style) ~= "Generated" or not asks(set, as, model, whole) then
		return nil
	end
	local class = Materials.classes(set, whole)
	return function(p: any): boolean
		return class(p) == as
	end
end

-- Which of model's plain parts are merged into unions once it's built (see Materials.unionModel), by the settings set
-- it was built with: on a Generated road those of the kinds set to "Union" (a function of the part, see Materials.kindFilter), and what's
-- no kind's too with every one of a road's kinds set so; on a Model Template road every
-- one with Union Parts (TemplateUnionParts: true); or none (nil).
function Materials.unionFilter(set: any, model: any, whole: string?): any
	if (set.Style or DEFAULTS.Style) ~= "Generated" then
		return if set.TemplateUnionParts == true then true else nil
	end
	for _, key in Config.PIECE_KEYS do
		if (set[key] or DEFAULTS[key]) ~= "Union" then
			return Materials.kindFilter(set, "Union", model, whole)
		end
	end
	local class = Materials.classes(set, whole)
	return function(p: any): boolean
		local as = class(p)
		return as == "Union" or as == nil
	end
end

-- Swaps model's plain blocks for MeshPart bricks (no mesh of their own), or bricks for plain blocks, where that's what they're to be built
-- from by the settings `set` it was built with and what laid them doesn't see to it (see Materials.classes).
function Materials.bricks(model: any, set: any, whole: string?)
	if (set.Style or DEFAULTS.Style) ~= "Generated" or not asks(set, "MeshPart", model, whole) then
		return
	end
	local class = Materials.classes(set, whole)
	for _, p in model:GetDescendants() do
		local brick = p.ClassName == "MeshPart" and p.MeshId == ""
		if not (brick or (p.ClassName == "Part" and p.Shape == Enum.PartType.Block)) or #p:GetChildren() > 0 then
			continue
		end
		local as, apart = class(p)
		if apart and as and as ~= "" and (as == "MeshPart") ~= brick then
			local q: any = Instance.new(if brick then "Part" else "MeshPart")
			for _, k in {
				"Name", "Anchored", "CanCollide", "CanTouch", "CanQuery", "CastShadow", "TopSurface", "BottomSurface", "Material", "MaterialVariant",
				"Color", "Transparency", "Reflectance", "Size", "CFrame",
			} do
				q[k] = p[k]
			end
			for k, v in p:GetAttributes() do
				q:SetAttribute(k, v)
			end
			Banking.leaning[q], Banking.leaning[p] = Banking.leaning[p], nil
			q.Parent = p.Parent
			p:Destroy()
		end
	end
end

return {}
