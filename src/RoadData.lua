--[[
	RoadData: Stored roads: every road keeps its waypoints and settings in attributes (readRoad, writeRoad, storedRoads);
	withSettings builds with a road's own settings (breathe gives Studio a frame in the middle of that); rebuildSelected
	rebuilds the selected roads with their settings changed.
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)

local ROADS_FOLDER = Config.ROADS_FOLDER
local DEFAULTS = Config.DEFAULTS
local S = Config.S
local applyTuning = Config.applyTuning

--------------------------------------------------------------------------------
-- Stored roads and highway ramps
--------------------------------------------------------------------------------

local HttpService = game:GetService("HttpService")
local ID_ATTR, DATA_ATTR = "RoadBuilderId", "RoadBuilderData"

-- (the settings each withSettings in progress swapped out, outermost first: the first, the panel's own, see breathe)
local swappedOut: { any } = {}

-- Runs fn with the settings replaced by values (defaults for anything missing or mistyped), then restores the
-- panel's settings. Returns fn's results. (A copy from the Creator Store builds with what needs an upload off: see
-- Config.noUploads; the road keeps its own settings as they were.)
local function withSettings(values: any, fn: any): ...any
	local frame = { saved = table.clone(S) }
	table.insert(swappedOut, frame)
	table.clear(S)
	for k, v in DEFAULTS do
		local given = values[k]
		S[k] = if given ~= nil and type(given) == type(v) then given else v
	end
	Config.noUploads(S)
	applyTuning()
	local results = table.pack(pcall(fn))
	table.remove(swappedOut, table.find(swappedOut, frame))
	table.clear(S)
	for k, v in frame.saved do
		S[k] = v
	end
	applyTuning()
	if not results[1] then
		error(results[2], 0)
	end
	return table.unpack(results, 2, results.n)
end

-- Gives Studio a frame where one's due (see Config.breathe), in the middle of building with a road's settings too
-- (withSettings): for it, the panel's own settings (and tuning) are put back, so whatever runs meanwhile sees, changes
-- and saves the panel's as it would between roads; then the road's again, and the panel's (changed or not) are what
-- withSettings puts back once it's done.
local function breathe()
	if not Config.breathDue() then
		return
	end
	local panel = swappedOut[1]
	if not panel then
		Config.breathe()
		return
	end
	local mine = table.clone(S)
	table.clear(S)
	for k, v in panel.saved do
		S[k] = v
	end
	applyTuning()
	-- (nor does anything else run leaning as the road being built does: see Banking)
	local resume = Banking.pause()
	Config.breathe()
	resume()
	panel.saved = table.clone(S)
	table.clear(S)
	for k, v in mine do
		S[k] = v
	end
	applyTuning()
end

local function settingsSnapshot()
	local t = {}
	for k in DEFAULTS do
		t[k] = S[k]
	end
	return t
end

-- Every built road keeps its waypoints and settings (a ramp: its lanes and the ids of the roads it joins) in
-- attributes, so ramps can find and follow the road they join, and anything can be rebuilt exactly. The model's
-- pivot is kept too, so a road that was moved or rotated since is read where it now is. A railway track (Build: Railway,
-- see Rails) is kept the same way (track), but found apart from the roads: see storedTracks; its links: what its ends join
-- (see Switches). crosses: the tracks a road crosses on the level, or the roads a track does (see Crossings).
local function readRoad(model)
	local id, raw = model:GetAttribute(ID_ATTR), model:GetAttribute(DATA_ATTR)
	if type(id) ~= "string" or type(raw) ~= "string" then
		return nil
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" or type(data.points) ~= "table" then
		return nil
	end
	local moved = CFrame.identity
	if type(data.pivot) == "table" and #data.pivot == 12 then
		local okPivot, built = pcall(CFrame.new, table.unpack(data.pivot))
		if okPivot then
			moved = model:GetPivot() * built:Inverse()
		end
	end
	local points = {}
	for _, p in data.points do
		if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" and type(p[3]) == "number" then
			table.insert(points, moved * Vector3.new(p[1], p[2], p[3]))
		end
	end
	local kept = if type(data.settings) == "table" then data.settings else {}
	if data.track == true then
		-- (where each crossing with settings of its own lay, see Crossings: moved with it)
		local crossings: any = if type(data.crossings) == "table" then data.crossings else nil
		for _, own in crossings or {} do
			if type(own) == "table" and type(own.at) == "table" then
				local at = moved * Vector3.new(tonumber(own.at[1]) or 0, tonumber(own.at[2]) or 0, tonumber(own.at[3]) or 0)
				own.at = { at.X, at.Y, at.Z }
			end
		end
		return {
			id = id, model = model, points = points, settings = kept, track = true,
			crosses = if type(data.crosses) == "table" then data.crosses else nil, crossings = crossings,
			links = if type(data.links) == "table" then data.links else nil,
		}
	end
	-- (built before Smooth Step's default changed: its old default, 0.02, left steps a climbing bend's edges show; and
	-- Barrier Joint Hole's, 0.008, slits a close look shows where barriers on a slope bend)
	if kept.TuningVersion == nil and kept.SmoothStep == 0.02 then
		kept.SmoothStep = DEFAULTS.SmoothStep
	end
	if (tonumber(kept.TuningVersion) or 1) < 3 and kept.JointHole == 0.008 then
		kept.JointHole = DEFAULTS.JointHole
	end
	-- (a one-way road built before its left edge line could take the Center Color: in the Line Color, as built)
	if kept.TwoWay == false and kept.OneWayLeftEdge == nil then
		kept.OneWayLeftEdge = "Line Color"
	end
	-- (built before the median barrier had a type of its own and a guardrail a look of its own: as built, the median's
	-- the edges' type, and the rails and posts in the Barrier Material and Color; a guardrail's then a concrete barrier's
	-- stock look, as on the panel, see Config)
	if kept.MedianBarrierType == nil then
		kept.MedianBarrierType = kept.BarrierType or DEFAULTS.BarrierType
	end
	-- (built before a median barrier could stand along the median's sides: in its middle, as built)
	if kept.MedianBarrierPosition == nil then
		kept.MedianBarrierPosition = "Center"
	end
	if kept.RailMaterial == nil then
		local material, color = kept.BarrierMaterial or DEFAULTS.BarrierMaterial, kept.BarrierColor or DEFAULTS.BarrierColor
		kept.RailMaterial, kept.RailColor, kept.PostMaterial, kept.PostColor = material, color, material, color
		if kept.BarrierType == "Guardrail" and kept.MedianBarrierType == "Guardrail" then
			kept.BarrierMaterial, kept.BarrierColor = DEFAULTS.BarrierMaterial, table.clone(DEFAULTS.BarrierColor)
		end
	end
	-- (built before a guardrail had a height of its own: the Barrier Height, as built)
	if kept.GuardrailHeight == nil then
		kept.GuardrailHeight = kept.BarrierHeight or DEFAULTS.BarrierHeight
	end
	-- (built before Bike Crossings Through Intersections, now on by default: none ran through, as built)
	if kept.BikeCrossingsThrough == nil then
		kept.BikeCrossingsThrough = false
	end
	-- (built with Union Parts on, before it went: every plain part merged, as every kind of piece set to Union merges them
	-- on a Generated road, and Union Parts a Model Template road's; see Materials.unionFilter)
	if kept.UnionParts == true then
		kept.TemplateUnionParts = true
		for _, k in Config.PIECE_KEYS do
			if (kept[k] or DEFAULTS[k]) == "Part" then
				kept[k] = "Union"
			end
		end
	end
	kept.UnionParts = nil
	-- (built with every kind of piece set to Union, before parking and transit / HOV lanes had kinds of their own: theirs
	-- Union too, so every plain part still merges, as it did, see Materials.unionFilter)
	local older = true
	for _, k in Config.PIECE_KEYS do
		if k ~= "ParkingAs" and k ~= "TransitLanesAs" and kept[k] ~= "Union" then
			older = false
		end
	end
	if older then
		for _, k in { "ParkingAs", "TransitLanesAs" } do
			kept[k] = kept[k] or "Union"
		end
	end
	-- (where each way into a junction with turn lanes lay, see Plan2.junctionSlots: moved with it)
	local turns: any = if type(data.turns) == "table" then data.turns else nil
	if turns and moved ~= CFrame.identity then
		for key, t in turns do
			if type(t) == "table" and type(t.at) == "table" and type(t.way) == "table" then
				local at = moved * Vector3.new(tonumber(t.at[1]) or 0, tonumber(t.at[2]) or 0, tonumber(t.at[3]) or 0)
				local way = moved:VectorToWorldSpace(Vector3.new(tonumber(t.way[1]) or 0, 0, tonumber(t.way[2]) or 0))
				local copy = table.clone(t)
				copy.at, copy.way = { at.X, at.Y, at.Z }, { way.X, way.Z }
				turns[key] = copy
			end
		end
	end
	return {
		id = id,
		model = model,
		points = points,
		settings = kept,
		ramp = if type(data.ramp) == "table" then data.ramp else nil,
		joins = if type(data.joins) == "table" then data.joins else nil,
		links = if type(data.links) == "table" then data.links else nil,
		turns = turns,
		roundabout = if data.roundabout == true then true else nil,
		crosses = if type(data.crosses) == "table" then data.crosses else nil,
	}
end

local function writeRoad(model, rec)
	local points = table.create(#rec.points)
	for i, p in rec.points do
		points[i] = { p.X, p.Y, p.Z }
	end
	-- an explicit pivot (at the first waypoint), so it only ever changes when the road is moved
	model.WorldPivot = CFrame.new(rec.points[1] or Vector3.zero)
	model:SetAttribute(ID_ATTR, rec.id)
	model:SetAttribute(DATA_ATTR, HttpService:JSONEncode({
		v = 1,
		points = points,
		pivot = { model:GetPivot():GetComponents() },
		settings = rec.settings,
		ramp = rec.ramp,
		joins = rec.joins,
		links = rec.links,
		turns = rec.turns,
		roundabout = rec.roundabout,
		track = rec.track,
		crosses = if rec.crosses and #rec.crosses > 0 then rec.crosses else nil,
		crossings = if rec.crossings and #rec.crossings > 0 then rec.crossings else nil,
	}))
end

-- (what a railway track's kept data has in it, as text: a place's roads needn't all be read to find its tracks)
local TRACK_MARK = '"track":true'

-- Every road (or, tracks, every railway track) built into the Roads folder that kept its data, by id (a duplicated one
-- gets an id of its own: the same one each time it's asked for, till it's rebuilt and keeps it, so a build and what picked
-- it agree on which is which).
local duplicateIds: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
local function stored(tracks: boolean): any
	local recs = {}
	local folder = workspace:FindFirstChild(ROADS_FOLDER)
	if folder then
		local list = {}
		for _, m in folder:GetDescendants() do
			local raw = if m:IsA("Model") then m:GetAttribute(DATA_ATTR) else nil
			if type(raw) == "string" and (not tracks or string.find(raw, TRACK_MARK, 1, true)) then
				local rec = readRoad(m)
				if rec and (rec.track == true) == tracks then
					table.insert(list, rec)
				end
			end
		end
		-- (a copy already given its own id keeps it, whichever comes first)
		for _, rec in list do
			local own = duplicateIds[rec.model]
			if own and not recs[own] then
				rec.id = own
				recs[own] = rec
			end
		end
		for _, rec in list do
			if recs[rec.id] ~= rec then
				if recs[rec.id] then
					rec.id = duplicateIds[rec.model] or HttpService:GenerateGUID(false)
					duplicateIds[rec.model] = rec.id
				end
				recs[rec.id] = rec
			end
		end
	end
	return recs
end

local function storedRoads(): any
	return stored(false)
end
local function storedTracks(): any
	return stored(true)
end

-- The built roads among objects (a selection: any part of each, each once), not ramps or roundabouts (tracks: the railway
-- tracks among them instead): each as stored (a duplicated one under its own id, see stored).
local function selectedRoads(objects: { any }, tracks: boolean?): { any }
	local found, seen = {}, {}
	local byModel: { [Instance]: any }? = nil
	for _, o in objects do
		local m = o
		while m and m ~= workspace and not (m:IsA("Model") and m:GetAttribute(ID_ATTR)) do
			m = m.Parent
		end
		if m and m ~= workspace and not seen[m] then
			seen[m] = true
			if not byModel then
				byModel = {}
				for _, rec in stored(tracks == true) do
					(byModel :: any)[rec.model] = rec
				end
			end
			local rec = (byModel :: any)[m] or readRoad(m)
			if rec and (rec.track == true) == (tracks == true) and not rec.ramp and not rec.roundabout and #rec.points >= 2 then
				table.insert(found, rec)
			end
		end
	end
	return found
end

-- The level crossings among objects (a selection: any part of a track's paving there, or of what stands by the road: see
-- Crossings.tag), each once: { track (the railway track's record), road (that road's id), at (where they cross) }.
local function selectedCrossings(objects: { any }): { any }
	-- (how far q lies from the line through points, in plan)
	local function apart(points: { any }, q: any): number
		local best = math.huge
		for i = 2, #points do
			local a, b = points[i - 1], points[i]
			local v = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local f = math.clamp(Vector3.new(q.X - a.X, 0, q.Z - a.Z):Dot(v) / math.max(v:Dot(v), 1e-6), 0, 1)
			best = math.min(best, Vector3.new(a.X + v.X * f - q.X, 0, a.Z + v.Z * f - q.Z).Magnitude)
		end
		return best
	end
	local found, seen = {}, {}
	local tracks: any, roads: any = nil, nil
	for _, o in objects do
		local m = o
		while m and m ~= workspace and not (m:IsA("Model") and m.Name == "LevelCrossing" and m:GetAttribute("CrossingTrack")) do
			m = m.Parent
		end
		if m and m ~= workspace then
			tracks, roads = tracks or stored(true), roads or stored(false)
			local at = m:GetPivot().Position
			-- (the one it's part of; the other: the one it says, or where that's not by there - in a copy, which still names what
			-- it was copied from - the nearest)
			local function which(recs: any, said: any): any
				local best: any, near = nil, 40
				for id, rec in recs do
					if m:IsDescendantOf(rec.model) then
						return rec
					end
					local d = apart(rec.points, at)
					if id == said and d < 40 then
						d = -1
					end
					if d < near then
						best, near = rec, d
					end
				end
				return best
			end
			local track, road = which(tracks, m:GetAttribute("CrossingTrack")), which(roads, m:GetAttribute("CrossingRoad"))
			if track and road then
				local key = string.format("%s|%s|%d|%d", track.id, road.id, math.round(at.X / 4), math.round(at.Z / 4))
				if not seen[key] then
					seen[key] = true
					table.insert(found, { track = track, road = road.id, at = at })
				end
			end
		end
	end
	return found
end

-- Each selected road (see selectedRoads) rebuilt with its own settings, changed by change(its settings, its record), through
-- ui's run and build (the panel's), all in one undo step (ui.record: a failure in any puts every one back as it was); then
-- says done (with how many) before what the builds said. generatedOnly: why a Model Template road can't take them (none
-- is rebuilt then); without it, any road. tracks: each selected railway track instead, or as well ("Both").
local function rebuildSelected(ui: any, change: (any, any) -> (), done: string, generatedOnly: string?, tracks: any?)
	ui.run(function()
		local picked = Config.Selection:Get()
		local list = selectedRoads(picked, tracks == true)
		if tracks == "Both" then
			for _, rec in selectedRoads(picked, true) do
				table.insert(list, rec)
			end
		end
		if #list == 0 then
			error(if tracks == true
				then "Select a built railway track (any part of one) first."
				elseif tracks then "Select a built road or railway track (any part of one; not a ramp or roundabout) first."
				else "Select a built road (any part of one; not a ramp or roundabout) first.", 0)
		end
		for _, rec in (if generatedOnly then list else {}) do
			if (rec.settings.Style or DEFAULTS.Style) ~= "Generated" then
				error(string.format("'%s' is a Model Template road: %s", rec.model.Name, generatedOnly :: string), 0)
			end
		end
		local function all()
			for _, rec in list do
				local set = table.clone(rec.settings)
				change(set, rec)
				ui.build(rec.points, {
					id = rec.id, model = rec.model, settings = set, panel = settingsSnapshot(), crossings = rec.crossings,
				}, nil, nil, nil, nil, nil, nil, nil, rec.track)
			end
		end
		-- (settings for both, given to some of each)
		for _, rec in (if tracks == "Both" and generatedOnly then list else {}) do
			if rec.track then
				done = string.gsub(done, "road%(s%)", "road(s) or track(s)")
				break
			end
		end
		if ui.record then
			ui.record(if tracks == "Both" and not generatedOnly
				then "Rebuild Selected Roads"
				elseif tracks == true then "Apply Settings To Selected Tracks"
				else "Apply Settings To Selected Roads", all)
		else
			all()
		end
		ui.setStatus(string.format(done, #list) .. " " .. ui.status())
	end)
end

return {
	HttpService = HttpService,
	ID_ATTR = ID_ATTR,
	DATA_ATTR = DATA_ATTR,
	withSettings = withSettings,
	breathe = breathe,
	settingsSnapshot = settingsSnapshot,
	readRoad = readRoad,
	writeRoad = writeRoad,
	storedRoads = storedRoads,
	storedTracks = storedTracks,
	selectedRoads = selectedRoads,
	selectedCrossings = selectedCrossings,
	rebuildSelected = rebuildSelected,
}
