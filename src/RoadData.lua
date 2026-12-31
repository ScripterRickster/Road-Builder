--[[
	RoadData: Stored roads: every road keeps its waypoints and settings in attributes (readRoad, writeRoad, storedRoads);
	withSettings builds with a road's own settings; rebuildSelected rebuilds the selected roads with their settings changed.
]]

local Config = require(script.Parent.Config)
local Stands = require(script.Parent.Stands)

local ROADS_FOLDER = Config.ROADS_FOLDER
local DEFAULTS = Config.DEFAULTS
local S = Config.S
local applyTuning = Config.applyTuning

--------------------------------------------------------------------------------
-- Stored roads and highway ramps
--------------------------------------------------------------------------------

local HttpService = game:GetService("HttpService")
local ID_ATTR, DATA_ATTR = "RoadBuilderId", "RoadBuilderData"

-- (each withSettings in progress, outermost first: { saved: the settings it swapped out - the first's, the panel's own, see
-- Config.aside -, now: those it put in force, aside: while something else runs in the middle of it, the panel's own in force,
-- back: its own put back }, and edits, see withSettings)
local swappedOut: { any } = {}

-- (the settings in force are values from now on)
local function put(values: any)
	table.clear(S)
	for k, v in values do
		S[k] = v
	end
	applyTuning()
end

-- Runs fn with the settings replaced by values (defaults for anything missing or mistyped), then restores the
-- panel's settings. Returns fn's results. (A copy from the Creator Store builds with what needs an upload off: see
-- Config.noUploads; the road keeps its own settings as they were.)
-- Where Studio stops it part way (see Config.during), what's been changed on the panel since stays changed: all of it, where
-- the panel's own were in force then (aside); else what isn't as this put it, set in the moment before it's found out.
local function withSettings(values: any, fn: any): ...any
	local frame: any = { saved = table.clone(S) }
	table.insert(swappedOut, frame)
	return Config.during(function(stopped: boolean?)
		local first = swappedOut[1]
		if stopped and first and frame.now and not (frame.aside or frame.back) then
			for k, v in S do
				if v ~= frame.now[k] then
					first.edits = first.edits or {}
					first.edits[k] = v
				end
			end
		end
		if not (stopped and frame.aside) then
			frame.back = true
			put(frame.saved)
		end
		local at = table.find(swappedOut, frame)
		if at then
			table.remove(swappedOut, at)
		end
		if stopped and frame.edits and #swappedOut == 0 then
			for k, v in frame.edits do
				S[k] = v
			end
			Config.save()
		end
	end, function(): ...any
		table.clear(S)
		for k, v in DEFAULTS do
			local given = values[k]
			S[k] = if given ~= nil and type(given) == type(v) and (type(v) ~= "table" or #given >= 3) then given else v
		end
		Config.noUploads(S)
		for _, standIn in Config.standIns do
			standIn(S)
		end
		applyTuning()
		frame.now = table.clone(S)
		return fn()
	end)
end

-- (while something else runs in the middle of that, as in a frame given to Studio (see Config.breathe): the panel's own
-- settings, so it sees, changes and saves those; then the road's again, and the panel's, changed or not, are what
-- withSettings puts back once it's done)
table.insert(Config.aside, function(): () -> ()
	local mine: { any } = {}
	for _, frame in swappedOut do
		if not frame.aside then
			table.insert(mine, frame)
		end
	end
	local panel = mine[1]
	if not panel then
		return function() end
	end
	local own = table.clone(S)
	put(panel.saved)
	for _, frame in mine do
		frame.aside = true
	end
	return function()
		for _, frame in mine do
			frame.aside = nil
		end
		panel.saved = table.clone(S)
		put(own)
	end
end)

-- A road's stored settings with every one there is (one it has no record of, or that can't be, the default), as copies.
local function wholeSettings(set: any): any
	local t = {}
	for k, default in DEFAULTS do
		local v = if Config.fits(k, set[k]) then set[k] else default
		t[k] = if type(v) == "table" then table.clone(v) else v
	end
	return t
end
-- The panel's as they are now, so.
local function settingsSnapshot(): any
	return wholeSettings(S)
end

-- A road's stored settings brought up to what this version means by them, as it was built.
local function migrate(kept: any)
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
	-- (built before speed bumps and raised crosswalks had a kind of piece of their own: as the road's, as built)
	if kept.StreetAs == nil then
		kept.StreetAs = kept.RoadAs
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
end

-- What a road split in two keeps of that one (part: see RoadSplit), from its kept data `raw`, moved with it; and as it's kept.
local function readPart(raw: any, moved: any): any
	local function point(p: any, way: boolean?): any
		if type(p) ~= "table" or not (tonumber(p[1]) and tonumber(p[2]) and tonumber(p[3])) then
			return nil
		end
		local v = Vector3.new(p[1], p[2], p[3])
		return if way then moved:VectorToWorldSpace(v) else moved * v
	end
	if type(raw) ~= "table" or type(raw.of) ~= "table" then
		return nil
	end
	local of = {}
	for i, p in raw.of do
		of[i] = point(p)
	end
	for _, k in { "from", "to", "first", "count" } do
		if not tonumber(raw[k]) then
			return nil
		end
	end
	local lead: any = nil
	if type(raw.lead) == "table" then
		local beyond = if type(raw.lead.beyond) == "table" then raw.lead.beyond else {}
		lead = {
			start = point(raw.lead.start, true), finish = point(raw.lead.finish, true),
			beyond = { start = point(beyond.start), finish = point(beyond.finish) },
			straight = if type(raw.lead.straight) == "table" then raw.lead.straight else nil,
		}
	end
	return if #of >= 2 and #of == #raw.of
		then { of = of, from = raw.from, to = raw.to, first = raw.first, count = raw.count, lead = lead }
		else nil
end
local function partText(part: any): any
	if type(part) ~= "table" then
		return nil
	end
	local function text(v: any): any
		return if v then { v.X, v.Y, v.Z } else nil
	end
	local of = {}
	for i, p in part.of do
		of[i] = text(p)
	end
	local lead = part.lead
	local beyond = lead and lead.beyond or {}
	return {
		of = of, from = part.from, to = part.to, first = part.first, count = part.count,
		lead = if lead
			then {
				start = text(lead.start), finish = text(lead.finish), beyond = { start = text(beyond.start), finish = text(beyond.finish) },
				straight = lead.straight,
			}
			else nil,
	}
end

-- Every built road keeps its waypoints and settings (a ramp: its lanes and the ids of the roads it joins) in
-- attributes, so ramps can find and follow the road they join, and anything can be rebuilt exactly. The model's
-- pivot is kept too, so a road that was moved or rotated since is read where it now is. A railway track (Build: Railway,
-- see Rails) is kept the same way (track), but found apart from the roads: see storedTracks; its links: what its ends join
-- (see Switches). crosses: the tracks a road crosses on the level, or the roads a track does (see Crossings). given: which of
-- them was given the panel's settings later, the higher (givenJoin: some of them, where another time: see TemplateRoad.shaper).
-- driveways: its driveway entrances (see Driveways). street: what's placed along it, speed bumps and such (see Street). part: the road it
-- was split from, and how much of that it is (see RoadSplit). deck: how high over its points the top of a Model Template road's template
-- was, as it was built (nil: not known). stands: what stands on the ground by it or under it (see Stands; nil: not known). spans: where
-- its bridges run, { { from, to } } along it, for one that may have any (nil: not known). held: the ids of the roads and tracks over a track
-- that its wires hang from. traffic: what its traffic nodes have of their own, { name, speed, off (none on it), here (it has some, where not
-- every road does) } (see Traffic); a track's: { off (no AI trains on it: see TrainLines.keepOff) }. pivot: the model's as it's read; moved: whether
-- that's been moved since it was built.
-- (what each model's text said when it was last read, so the same text isn't decoded again: every build reads every road there is, a city's
-- hundreds too. Whoever reads it gets a copy, to do with as he likes)
local remembered: { [Instance]: { raw: string, data: any } } = setmetatable({}, { __mode = "k" }) :: any
local function copyOf(v: any): any
	local t = table.clone(v)
	for k, w in t do
		if type(w) == "table" then
			t[k] = copyOf(w)
		end
	end
	return t
end
local function dataOf(model: any, raw: string): any
	local known = remembered[model]
	if not known or known.raw ~= raw then
		local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
		known = { raw = raw, data = if ok and type(data) == "table" then data else false }
		remembered[model] = known
	end
	return if known.data then copyOf(known.data) else nil
end

local function readRoad(model)
	local id, raw = model:GetAttribute(ID_ATTR), model:GetAttribute(DATA_ATTR)
	if type(id) ~= "string" or type(raw) ~= "string" then
		return nil
	end
	local data = dataOf(model, raw)
	if not data or type(data.points) ~= "table" then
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
			id = id, model = model, points = points, settings = kept, track = true, pivot = model:GetPivot(),
			moved = moved.Position.Magnitude > 0.05 or moved.XVector.X < 0.9999,
			crosses = if type(data.crosses) == "table" then data.crosses else nil, crossings = crossings,
			links = if type(data.links) == "table" then data.links else nil,
			stands = Stands.read(data.stands, moved), spans = if type(data.spans) == "table" then data.spans else nil,
			held = if type(data.held) == "table" then data.held else nil,
			traffic = if type(data.traffic) == "table" then data.traffic else nil,
		}
	end
	migrate(kept)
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
	-- (its driveways, and what's placed along it, see Driveways, Street: moved with it)
	local driveways: any = if type(data.driveways) == "table" then data.driveways else nil
	local street: any = if type(data.street) == "table" then data.street else nil
	for _, list in if moved ~= CFrame.identity then { driveways or {}, street or {} } else {} do
		local function turned(p: any): any
			local at = moved * Vector3.new(tonumber(p[1]) or 0, tonumber(p[2]) or 0, tonumber(p[3]) or 0)
			return { at.X, at.Y, at.Z }
		end
		for _, d in list do
			if type(d) == "table" and type(d.a) == "table" and type(d.b) == "table" and type(d.out) == "table" then
				local out = moved:VectorToWorldSpace(Vector3.new(tonumber(d.out[1]) or 0, 0, tonumber(d.out[2]) or 0))
				d.a, d.b, d.out = turned(d.a), turned(d.b), { out.X, out.Z }
			end
		end
	end
	return {
		id = id,
		model = model,
		pivot = model:GetPivot(),
		moved = moved.Position.Magnitude > 0.05 or moved.XVector.X < 0.9999,
		points = points,
		part = readPart(data.part, moved),
		cut = if type(data.cut) == "table" then data.cut else nil,
		settings = kept,
		driveways = driveways,
		street = street,
		traffic = if type(data.traffic) == "table" then data.traffic else nil,
		ramp = if type(data.ramp) == "table" then data.ramp else nil,
		joins = if type(data.joins) == "table" then data.joins else nil,
		lifts = if type(data.lifts) == "table" then data.lifts else nil,
		links = if type(data.links) == "table" then data.links else nil,
		turns = turns,
		given = tonumber(data.given),
		givenJoin = tonumber(data.givenJoin),
		deck = tonumber(data.deck),
		roundabout = if data.roundabout == true then true else nil,
		crosses = if type(data.crosses) == "table" then data.crosses else nil,
		stands = Stands.read(data.stands, moved),
		spans = if type(data.spans) == "table" then data.spans else nil,
	}
end

-- What's kept with road rec, as text: its model's pivot then being `pivot`.
local function encode(rec: any, pivot: any): string
	local points = table.create(#rec.points)
	for i, p in rec.points do
		points[i] = { p.X, p.Y, p.Z }
	end
	return HttpService:JSONEncode({
		v = 1,
		points = points,
		pivot = { pivot:GetComponents() },
		settings = rec.settings,
		ramp = rec.ramp,
		joins = rec.joins,
		lifts = rec.lifts,
		links = rec.links,
		turns = rec.turns,
		given = rec.given,
		givenJoin = rec.givenJoin,
		deck = rec.deck,
		part = partText(rec.part),
		cut = rec.cut,
		roundabout = rec.roundabout,
		track = rec.track,
		crosses = if rec.crosses and #rec.crosses > 0 then rec.crosses else nil,
		crossings = if rec.crossings and #rec.crossings > 0 then rec.crossings else nil,
		driveways = if rec.driveways and #rec.driveways > 0 then rec.driveways else nil,
		street = if rec.street and #rec.street > 0 then rec.street else nil,
		traffic = rec.traffic,
		stands = if rec.stands and #rec.stands > 0 then rec.stands else nil,
		spans = rec.spans,
		held = if rec.held and #rec.held > 0 then rec.held else nil,
	})
end

local function writeRoad(model, rec)
	-- an explicit pivot (at the first waypoint), so it only ever changes when the road is moved
	model.WorldPivot = CFrame.new(rec.points[1] or Vector3.zero)
	model:SetAttribute(ID_ATTR, rec.id)
	model:SetAttribute(DATA_ATTR, encode(rec, model:GetPivot()))
end

-- (what a railway track's kept data has in it, as text: a place's roads needn't all be read to find its tracks)
local TRACK_MARK = '"track":true'

-- The models this plugin has put in the place this session, roads' and those of what's laid along them (mine(model, true): one
-- it's putting there now). A copy made of one in Studio isn't one of them, though it has all that's kept with it, its id too.
local made: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local function mine(model: any, now: boolean?): boolean
	if now then
		made[model] = true
	end
	return made[model] == true
end

-- Whether points a and b are the same, each within half a stud, in order or the other way round.
local function samePoints(a: { any }, b: { any }): boolean
	if #a ~= #b or #a == 0 then
		return false
	end
	for _, back in { false, true } do
		local same = true
		for i, p in a do
			same = same and (p - b[if back then #b + 1 - i else i]).Magnitude <= 0.5
		end
		if same then
			return true
		end
	end
	return false
end

-- How far q lies from the line through points.
local function offLine(points: { any }, q: any): number
	local best = if points[1] then (q - points[1]).Magnitude else math.huge
	for i = 2, #points do
		local a, v = points[i - 1], points[i] - points[i - 1]
		local f = math.clamp((q - a):Dot(v) / math.max(v:Dot(v), 1e-6), 0, 1)
		best = math.min(best, (a + v * f - q).Magnitude)
	end
	return best
end

-- Copies: roads (or tracks) duplicated in Studio keep all of what they were copied from: the id it has, and the ids of what it's
-- joined to. In list (every one there is, ids of their own given by now: see stored), each is joined to what lies by it: a
-- road's ends to those of the copy there, a ramp to the highway it's on, turn lanes to the road crossing there. One that isn't by
-- what it was joined to, another copy of it being there, isn't joined to that. told: whether that changed anything of it.
local function tellApart(list: { any })
	local same: { [string]: { any } } = {}
	local copied = false
	for _, rec in list do
		local id = rec.model:GetAttribute(ID_ATTR)
		same[id] = same[id] or {}
		table.insert(same[id], rec)
		copied = copied or #same[id] > 1
	end
	if not copied then
		return
	end
	local function endOf(rec: any, e: string): any
		return rec.points[if e == "start" then 1 else #rec.points]
	end
	-- (of those saved under `id`, the one `far` says is nearest, and how near)
	local function nearest(id: any, far: (any) -> number): (any, number)
		local best, least = nil, math.huge
		for _, rec in (if type(id) == "string" then same[id] else nil) or {} do
			local d = far(rec)
			if d < least then
				best, least = rec, d
			end
		end
		return best, least
	end
	for id, group in same do
		for _, rec in group do
			if rec.ramp then
				for _, e in { "start", "finish" } do
					local on, off = nearest(rec.ramp[e], function(r: any): number
						return offLine(r.points, endOf(rec, e))
					end)
					if on then
						-- (another copy of this ramp nearer it: that one's on it)
						local _, least = nearest(id, function(r: any): number
							return offLine(on.points, endOf(r, e))
						end)
						local keeps = if off <= least + 1 then on.id else nil
						if keeps ~= rec.ramp[e] then
							rec.ramp = table.clone(rec.ramp)
							rec.ramp[e] = keeps
							rec.told = true
						end
					end
				end
			end
			for _, e in { "start", "finish" } do
				local link = if rec.links then rec.links[e] else nil
				local at = type(link) == "table" and link.at
				local on, off = nil :: any, 0
				if at == "start" or at == "finish" or at == "side" then
					local function apart(host: any, r: any): number
						local q = endOf(r, e)
						return if at == "side" then offLine(host.points, q) else (endOf(host, at) - q).Magnitude
					end
					on, off = nearest(link.id, function(r: any): number
						return apart(r, rec)
					end)
					if on then
						local _, least = nearest(id, function(r: any): number
							return apart(on, r)
						end)
						local keeps = if off <= least + 1 then on.id else nil
						if keeps ~= link.id then
							rec.links = table.clone(rec.links)
							link = table.clone(link)
							link.id = keeps
							rec.links[e] = if keeps then link else nil
							rec.told = true
						end
					end
				end
			end
			if type(rec.turns) == "table" then
				local turns = {}
				for key, raw in rec.turns do
					local other, rest = string.match(tostring(key), "^(.*)#(.*)$")
					local at = type(raw) == "table" and raw.at
					if other and type(at) == "table" and #(same[other] or {}) > 1 then
						local q = Vector3.new(tonumber(at[1]) or 0, tonumber(at[2]) or 0, tonumber(at[3]) or 0)
						local on = nearest(other, function(r: any): number
							return offLine(r.points, q)
						end)
						key = on.id .. "#" .. rest
						rec.told = rec.told or on.id ~= other
					end
					turns[key] = raw
				end
				rec.turns = turns
			end
		end
	end
end

-- Every road (or, tracks, every railway track) built into the Roads folder that kept its data, by id (a duplicated one
-- gets an id of its own: the same one each time it's asked for, till it's rebuilt and keeps it, so a build and what picked
-- it agree on which is which; see tellApart).
local duplicateIds: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
-- Gives each of list (records read) an id of its own, into recs by it: of several under one, it's the one this plugin put there
-- this session, else one not moved since it was built (moved(rec)), that keeps it; ids: those given to copies before.
local function apart(list: { any }, recs: any, ids: { [Instance]: string }, moved: (any) -> boolean)
	local rank: { [any]: number } = {}
	for i, rec in list do
		rank[rec] = i + (if made[rec.model] then 0 else 2e6) + (if moved(rec) then 1e6 else 0)
	end
	table.sort(list, function(a: any, b: any): boolean
		return rank[a] < rank[b]
	end)
	-- (a copy already given its own id keeps it, whichever comes first)
	for _, rec in list do
		local own = ids[rec.model]
		if own and not recs[own] then
			rec.id = own
			recs[own] = rec
		end
	end
	for _, rec in list do
		if recs[rec.id] ~= rec then
			if recs[rec.id] then
				rec.id = ids[rec.model] or HttpService:GenerateGUID(false)
				ids[rec.model] = rec.id
			end
			recs[rec.id] = rec
		end
	end
end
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
		apart(list, recs, duplicateIds, function(rec: any): boolean
			return rec.moved == true
		end)
		tellApart(list)
	end
	return recs
end

local function storedRoads(): any
	return stored(false)
end
local function storedTracks(): any
	return stored(true)
end

-- Copies among the stored roads (or tracks) recs, but those whose models are in `but`, kept under the ids of their own they're
-- read with, each joined to what lies by it (see tellApart): all of them together, or one built again would leave the others
-- naming what they were copied from. Returns them: { was (the id they had), rec }.
local function settle(recs: any, but: { [Instance]: boolean }): { any }
	local settled = {}
	for id, rec in recs do
		local m = rec.model
		if m and not but[m] and m.Parent and (rec.told or m:GetAttribute(ID_ATTR) ~= id) and m:GetPivot() == rec.pivot then
			table.insert(settled, { was = m:GetAttribute(ID_ATTR), rec = rec })
			-- (its pivot as it is)
			m:SetAttribute(ID_ATTR, id)
			m:SetAttribute(DATA_ATTR, encode(rec, rec.pivot))
		end
	end
	return settled
end

-- Road (or track) rec, read before, as it now is: moved since, where it is now; or, built again since (with one it meets, say),
-- the one in its place. nil: it's gone.
local function again(rec: any): any
	local m = rec.model
	if m and m.Parent then
		if m:GetPivot() == rec.pivot then
			return rec
		end
		local now = readRoad(m)
		if now then
			now.id = rec.id
		end
		return now
	end
	local now = stored(rec.track == true)[rec.id]
	return if now and (made[now.model] or samePoints(now.points, rec.points)) then now else nil
end

-- Everything built as a road or a railway track among objects (a selection: any part of each, each once), ramps and roundabouts
-- too, wherever in the place it is: each as stored (a duplicated one under its own id, see stored).
local function selected(objects: { any }): { any }
	local found, seen = {}, {}
	local byModel: { [Instance]: any }? = nil
	for _, o in objects do
		local m = o
		while m and m ~= workspace and not (m:IsA("Model") and m:GetAttribute(ID_ATTR) and m:GetAttribute(DATA_ATTR)) do
			m = m.Parent
		end
		if m and m ~= workspace and not seen[m] then
			seen[m] = true
			if not byModel then
				byModel = {}
				for _, recs in { stored(false), stored(true) } do
					for _, rec in recs do
						(byModel :: any)[rec.model] = rec
					end
				end
			end
			local rec = (byModel :: any)[m] or readRoad(m)
			if rec and #rec.points >= 2 then
				table.insert(found, rec)
			end
		end
	end
	return found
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
			-- (the one it's part of; the other: the nearest, the one it says where it's about as near: a copy still names what it
			-- was copied from)
			local function which(recs: any, said: any): any
				local best: any, near = nil, 40
				for id, rec in recs do
					if m:IsDescendantOf(rec.model) then
						return rec
					end
					local d = apart(rec.points, at)
					d -= if id == said and d < 40 then 3 else 0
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

-- What else is in `model`, a road's about to go (another built in its place), grouped into it by hand: other roads, tracks, tram
-- lines and stops, moved out into `parent`, to stay; the folder or model of yours one's in there with it, where that holds no more
-- than such. (Anything more goes with it, pieces of its own grouped by hand too: nothing of what it was may be left.)
local function rescue(model: any, parent: any)
	local function built(m: any): boolean
		return m:IsA("Model") and m:GetAttribute(ID_ATTR) ~= nil
	end
	local function mixed(group: any): boolean
		for _, p in group:GetDescendants() do
			if p:IsA("BasePart") then
				local m = p
				while m ~= group and not built(m) do
					m = m.Parent
				end
				if not built(m) then
					return true
				end
			end
		end
		return false
	end
	for _, d in model:GetDescendants() do
		if built(d) and d:IsDescendantOf(model) then
			local top = d
			while top.Parent ~= model do
				top = top.Parent
			end
			(if mixed(top) then d else top).Parent = parent
		end
	end
end

-- The settings that shape the corners where a road meets others, of the two's the one's given the panel's later (see
-- TemplateRoad.shaper): those given counts for, and givenJoin.
local SHAPING = { given = { "CornerRadius", "CornerSegments" }, givenJoin = { "CurbCap", "MinJoinAngle" } }

-- Gives settings `set` the panel's for each of `keys` (one that says to build from a model of yours: from the one in use now).
local function give(set: any, keys: { string })
	for _, k in keys do
		local v = S[k]
		set[k] = if type(v) == "table" then table.clone(v) else v
		local kind = Config.OWN_WANTED[k]
		if kind then
			set[Config.OWN_KEYS[kind]] = ""
		end
	end
end

-- Each selected road (see selectedRoads) rebuilt with its own settings, changed by change(its settings, its record), through
-- ui's run and build (the panel's), all in one undo step (ui.record: a failure in any puts every one back as it was); then
-- says done (with how many) before what the builds said; they're all still selected. generatedOnly: why a Model Template road can't take them (none
-- is rebuilt then); without it, any road. tracks: each selected railway track instead, or as well ("Both"). after: said last.
-- shaping: which of SHAPING's are among what they're given ({ given, givenJoin }, each true).
local function rebuildSelected(ui: any, change: (any, any) -> (), done: string, generatedOnly: string?, tracks: any?, after: string?, shaping: any?)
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
		-- (all worked out at once, as the panel is now: it can be changed in the frames a build gives Studio)
		local sets = {}
		for i, rec in list do
			sets[i] = table.clone(rec.settings)
			change(sets[i], rec)
		end
		local function all()
			for i, was in list do
				local rec = again(was)
				if not rec then
					error(string.format("'%s' was deleted while this was running, so nothing was changed.", was.model.Name), 0)
				end
				ui.build(rec.points, {
					id = rec.id, model = rec.model, pivot = rec.pivot, settings = sets[i], crossings = was.crossings, shaping = shaping,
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
				else "Apply Settings To Selected Roads", all, nil, true)
		else
			all()
		end
		ui.setStatus(string.format(done, #list) .. " " .. ui.status() .. (after or ""))
	end)
end

return {
	HttpService = HttpService,
	ID_ATTR = ID_ATTR,
	DATA_ATTR = DATA_ATTR,
	withSettings = withSettings,
	settingsSnapshot = settingsSnapshot,
	wholeSettings = wholeSettings,
	migrate = migrate,
	readRoad = readRoad,
	readPart = readPart,
	encode = encode,
	writeRoad = writeRoad,
	offLine = offLine,
	samePoints = samePoints,
	mine = mine,
	settle = settle,
	apart = apart,
	again = again,
	storedRoads = storedRoads,
	storedTracks = storedTracks,
	selected = selected,
	selectedRoads = selectedRoads,
	selectedCrossings = selectedCrossings,
	give = give,
	rescue = rescue,
	SHAPING = SHAPING,
	rebuildSelected = rebuildSelected,
}
