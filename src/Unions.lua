--[[
	Unions: Merging a road's plain parts into unions (Materials.unionModel), and which kinds of piece are built as what
	(Materials.KINDS, Materials.unionFilter).
]]

local Config = require(script.Parent.Config)
local CustomMaterials = require(script.Parent.CustomMaterials)

local DEFAULTS = Config.DEFAULTS
local Materials = CustomMaterials.Materials

-- What stands beside a road or a track, each in a Model of its own, stays as it was built (gates to turn, lamps to light).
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
				-- (a track's paving over a level crossing goes by its kind)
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
-- name Part; speed bumps and raised crosswalks on it), its markings (bike symbols too), barriers, sidewalks and curbs (a
-- raised median's, along its sides, go with the median: see Materials.kindFilter), the median (its paved ends too, see
-- Median End), custom emergency lanes, bike lanes' paint, the platform (and the fill under banked curves, see Banking) and a
-- bridge's parts (see Bridges); a railway track's, with its paving over the roads it crosses (see Rails, Crossings). What's no
-- kind's (islands, bike lane separators, manhole covers and storm drains, a roundabout's apron, a custom barrier's or custom
-- bridge's own parts) is merged only with every kind set to Union (see Materials.unionFilter).
Materials.KINDS = {
	RoadAs = { "Road", "RoadTaper", "Part", "SpeedBump", "RaisedCrosswalk" },
	LinesAs = {
		"Line", "Dash", "StopLine", "Crosswalk", "TurnArrow", "YieldLine", "GuideLine", "BikeSymbol", "ParkingLine", "LaneText",
		"LaneSymbol", "BoxLine", "BumpMarking",
	},
	BarriersAs = { "Barrier", "Guardrail", "Post", "Blockout", "Bracket", "EndMarker", "LaneBarrier" },
	SidewalksAs = { "Sidewalk", "Curb", "CurbRamp", "TactilePaving", "Driveway" },
	MedianAs = { "Median", "Refuge" },
	ShouldersAs = { "Shoulder" },
	BikeLanesAs = { "BikeLane" },
	ParkingAs = { "Parking", "WheelStop" },
	TransitLanesAs = { "TransitLane", "HOVLane" },
	PlatformAs = { "Platform", "BankFill" },
	BridgesAs = {
		"BridgeDeck", "BridgePier", "BridgeAbutment", "BridgeTower", "BridgeTruss", "BridgeArch", "BridgeBracing", "BridgeCable",
		"BridgeHanger", "BridgeRailing",
	},
	TunnelsAs = {},
	TracksAs = { "Rail", "Sleeper", "TrackBed", "TrackBeam", "CrossingPanel", "Flangeway", "CheckRail", "TramRail",
		"TramGroove", "TramPaving" },
}
-- (a tunnel's parts, by role: each role's name is a setting, see Config.TUNNEL_ROLES: these are their defaults, a
-- road's own names besides, see kindFilter)
for _, r in Config.TUNNEL_ROLES do
	table.insert(Materials.KINDS.TunnelsAs, r.default)
end

-- Whether part p is one of a tunnel's: in the Model named Tunnel a road's model holds (see Tunnels.build), not one of
-- the road's own pieces (its model is the first one up with a RoadBuilderId, see RoadData).
local function inTunnel(p: any): boolean
	local a = p.Parent
	while a and a ~= workspace do
		if a:IsA("Model") and a.Name == "Tunnel" then
			return true
		elseif a:GetAttribute("RoadBuilderId") ~= nil then
			return false
		end
		a = a.Parent
	end
	return false
end

-- Which of a Generated road's parts are of the kinds of piece set to `as` ("Union", "Generated Mesh") in the settings
-- set it was built with: a function of the part (see Materials.KINDS), or nil where none is. A tunnel's parts go by its
-- names alone and the road's own by theirs, so one named as the other's are (a tunnel's Wall Parts named WheelStop,
-- say) goes with its own kind.
function Materials.kindFilter(set: any, as: string): any
	if (set.Style or DEFAULTS.Style) ~= "Generated" then
		return nil
	end
	local chosen: { [string]: boolean } = {}
	local tunnel: { [string]: boolean } = {}
	for key, names in Materials.KINDS do
		if set[key] == as then
			local into = if key == "TunnelsAs" then tunnel else chosen
			for _, name in names do
				into[name] = true
			end
		end
	end
	-- (a tunnel's parts by the names that road gave them, see Config.TUNNEL_ROLES)
	if set.TunnelsAs == as then
		for _, r in Config.TUNNEL_ROLES do
			local name = set[r.key]
			if type(name) == "string" and name:match("%S") then
				tunnel[name] = true
			end
		end
	end
	if not next(chosen) and not next(tunnel) then
		return nil
	end
	-- a raised median's curbs (named Curb, as a sidewalk's are) go with the median: told apart by the Median part each
	-- runs beside (in the same run, lying along it, as far across from its middle as half their widths together);
	-- medians: each container's Median parts, found once
	local median = set.MedianAs == as
	local medians: { [any]: { any } } = {}
	return function(p: any): boolean
		if inTunnel(p) then
			return tunnel[p.Name] == true
		end
		if p.Name ~= "Curb" or median == (chosen.Curb == true) then
			return chosen[p.Name] == true
		end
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
				return median
			end
		end
		return chosen.Curb == true
	end
end

-- Which of a road's plain parts are merged into unions once it's built (see Materials.unionModel), by the settings set
-- it was built with: on a Generated road every one (true: those no kind's too) with every kind of piece set to "Union",
-- else those of the kinds set to it (a function of the part, see Materials.kindFilter); on a Model Template road every
-- one with Union Parts (TemplateUnionParts); or none (nil).
function Materials.unionFilter(set: any): any
	if (set.Style or DEFAULTS.Style) ~= "Generated" then
		return if set.TemplateUnionParts == true then true else nil
	end
	for key in Materials.KINDS do
		-- (a road keeps none of a railway track's settings: see Config.RAIL)
		if key ~= "TracksAs" and (set[key] or DEFAULTS[key]) ~= "Union" then
			return Materials.kindFilter(set, "Union")
		end
	end
	return true
end

return {}
