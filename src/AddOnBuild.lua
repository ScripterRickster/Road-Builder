--[[
	AddOnBuild: Building what's laid along roads and tracks (see AddOns) and putting it in the place: a tram line
	(AddOnBuild.tram), a station, a tram stop or a bus stop (stop), and laying again whatever lies on roads or tracks just built
	again (follow), in the same undo step; of parts, bricks or unions, as its settings say (see Unions), and of meshes, once they're
	uploaded (AddOnBuild.several, made).
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local CustomMaterials = require(script.Parent.CustomMaterials)
local GeneratedMeshes = require(script.Parent.GeneratedMeshes)
local RoadData = require(script.Parent.RoadData)
local Stands = require(script.Parent.Stands)
local Stops = require(script.Parent.Stops)
local StopSites = require(script.Parent.StopSites)
local Templates = require(script.Parent.Templates)
local Trams = require(script.Parent.Trams)

local ROADS_FOLDER = Config.ROADS_FOLDER
local HttpService = RoadData.HttpService
local Materials = CustomMaterials.Materials

local AddOnBuild: any = {}

-- (a stop's pieces all go by one setting: see Materials.classes)
local function wholeOf(rec: any): string?
	return if rec.kind == "stop" then "StopsAs" else nil
end

-- Puts `model` in the place, in the one it takes the place of (old). done: it's built of what it's to be built of already.
local function put(model: any, old: any, rec: any, done: boolean?)
	if not done then
		Materials.bricks(model, rec.settings, wholeOf(rec))
	end
	local folder = workspace:FindFirstChild(ROADS_FOLDER)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = ROADS_FOLDER
		folder.Parent = workspace
	end
	local parent = if old and old.Parent then old.Parent else folder
	if old then
		RoadData.rescue(old, parent)
		old.Parent = nil
		RoadData.mine(old, true)
	end
	model.Parent = parent
	RoadData.mine(model, true)
	AddOns.write(model, rec)
	rec.model = model
	local keep = if done then nil else Materials.unionFilter(rec.settings, model, wholeOf(rec))
	if keep then
		Materials.unionModel(model, nil, keep)
	end
end
AddOnBuild.put = put

-- Those of `list` (records just put in the place) with pieces that are to be Generated Meshes.
local function meshed(list: { any }): { any }
	local out = {}
	for _, rec in list do
		if rec.model and rec.model.Parent and Materials.kindFilter(rec.settings, "Generated Mesh", rec.model, wholeOf(rec)) then
			table.insert(out, rec)
		end
	end
	return out
end

-- Those records' pieces made into meshes: uploading waits for Roblox, so a copy of each is, and takes its place once it's done, in the undo
-- step before (the one that built them), unless something else has been done since: then in one of its own. ui: record, setStatus. Returns
-- what to say of it ("" for nothing).
local function meshes(ui: any, list: { any }): string
	local session: any = nil
	local copies = {}
	local step = Templates.lastStep()
	for _, rec in meshed(list) do
		local copy = rec.model:Clone()
		session = GeneratedMeshes.convertModel(copy, rec.settings, wholeOf(rec), session, ui.setStatus)
		table.insert(copies, { rec = rec, model = copy, of = rec.model })
	end
	if not session or session.parts + session.kept + session.asked + session.cloud == 0 then
		return ""
	end
	-- (one deleted, or built again, meanwhile stays so)
	local there = {}
	for _, c in copies do
		if c.of.Parent and c.rec.model == c.of then
			table.insert(there, c)
		end
	end
	if #there == 0 then
		return ""
	elseif session.parts > 0 then
		ui.record("Build Meshes", function()
			for _, c in there do
				-- (and one moved, where it is now)
				local at, name = c.of:GetPivot(), c.of.Name
				put(c.model, c.of, c.rec, true)
				c.model.Name = name
				if c.model:GetPivot() ~= at then
					c.model:PivotTo(at)
				end
			end
		end, step)
	end
	return GeneratedMeshes.describe(session)
end

-- (what's been put in the place and is to be made into meshes, held back till the undo step it's part of is done: see several)
local waiting: { any }? = nil
-- What's just been laid again (list: records, see follow) made into meshes, once that undo step is done; held back for the one it's part of,
-- if it is. Returns what to say of it.
function AddOnBuild.made(ui: any, list: { any }): string
	if waiting then
		table.move(list, 1, #list, #waiting + 1, waiting)
		return ""
	end
	return meshes(ui, list)
end
-- Runs fn, which builds one or more of these, as an undo step called `name`, their meshes made once it's done. Returns what to say of those.
function AddOnBuild.several(ui: any, name: string, fn: () -> ()): string
	if waiting then
		ui.record(name, fn)
		return ""
	end
	local mine: { any } = {}
	waiting = mine
	Config.during(function()
		waiting = nil
	end, function()
		ui.record(name, fn)
	end)
	return meshes(ui, mine)
end

-- Lays rec (see AddOns) on what's there now: its model (unparented), part counts and way; nil and why not. world: what it's
-- among, found once for several (see StopSites.world).
local function lay(rec: any, world: any): (any, any, any)
	if rec.kind == "tram" then
		return Trams.build(rec, world.R, world.lines, world.G)
	elseif Stops.KINDS[rec.name] then
		return Stops.build(rec, world)
	end
	return nil, "it can't be laid", nil
end

-- Lays again whatever lies on any of `ids` ({ [id] = true }: roads, tracks, lines just built; or the id of the one it's part
-- of now), inside a recording. One moved by hand since it was laid (or copied, with the road it's on or without) goes by what
-- it's on now, not by what it was laid on: it's laid again there where that's one of them, and else left alone. One that can't be
-- (its road gone, no way left) stays as it was. split (optional): one of them was split in two (see RoadSplit): { id (the first
-- half's), to (the second's), past(p) (whether what's at p goes with that), points (both halves', in order) }. Returns how many were,
-- why any weren't, and their records (for AddOnBuild.made, once that recording is done).
function AddOnBuild.follow(ids: any, split: any?): (number, string?, { any })
	ids = table.clone(ids)
	local list, world = AddOns.dependents(ids), nil :: any
	local moved: { any } = {}
	for _, rec in AddOns.stored() do
		if rec.moved then
			table.insert(moved, rec)
		end
	end
	if #moved > 0 then
		world = StopSites.world()
		local kept, has = {}, {}
		local function add(rec: any)
			if not has[rec.id] then
				has[rec.id] = true
				table.insert(kept, rec)
			end
		end
		for _, rec in list do
			if not rec.moved then
				add(rec)
			end
		end
		-- (the lines first: a stop goes with the one it's on)
		for _, kind in { "tram", "stop" } do
			for _, rec in moved do
				if (rec.kind == "stop") ~= (kind == "stop") then
					continue
				end
				local on: string? = nil
				if kind == "stop" then
					on = StopSites.host(world, rec.name, rec.points[1])
				else
					-- (any road under its points, on their level)
					for _, p in rec.points do
						for _, f in world.R.locate(p) do
							if not f.level then
								on = if ids[f.id] then f.id else on or f.id
							end
						end
					end
				end
				if on and ids[on] then
					rec.host = if kind == "stop" then on else rec.host
					rec.whole = if rec.whole then world.R.whole(rec.points) else nil
					add(rec)
					if kind == "tram" and not ids[rec.id] then
						ids[rec.id] = true
						-- (and what stands along it still)
						for _, other in AddOns.dependents({ [rec.id] = true }) do
							if not other.moved then
								add(other)
							end
						end
					end
				end
			end
		end
		table.sort(kept, function(a: any, b: any): boolean
			if a.kind ~= b.kind then
				return a.kind == "tram"
			end
			return a.id < b.id
		end)
		list = kept
	end
	if #list == 0 then
		return 0, nil, {}
	end
	for _, rec in if split then list else {} do
		-- (by where it lies from now on; one all along the road, along both)
		if rec.host == split.id and rec.points[1] and split.past(rec.points[1]) then
			rec.host = split.to
		end
		if rec.whole == split.id then
			rec.whole, rec.points = nil, table.clone(split.points)
		end
		for _, at in if type(rec.at) == "table" then rec.at else {} do
			if type(at) == "table" and at.id == split.id then
				rec.at = nil
				break
			end
		end
	end
	for _, rec in list do
		for _, k in { "host", "whole" } do
			if type(ids[rec[k]]) == "string" then
				rec[k] = ids[rec[k]]
			end
		end
		-- (by where it lies, then, not how far along that road it was)
		for _, at in if type(rec.at) == "table" then rec.at else {} do
			if type(at) == "table" and type(ids[at.id]) == "string" then
				rec.at = nil
				break
			end
		end
	end
	world = world or StopSites.world()
	local count, failed = 0, nil
	local laid = {}
	for _, rec in list do
		local ok, model, stats = pcall(lay, rec, world)
		if ok and model then
			put(model, rec.model, rec)
			count += 1
			table.insert(laid, rec)
			if rec.kind == "tram" then
				world.lines[rec.id] = rec
			end
		else
			failed = failed or tostring(if ok then stats else model)
			-- (what it was on is part of another now: it's on that)
			if rec.model.Parent then
				AddOns.rehost(rec.model, ids)
			end
		end
	end
	return count, failed, laid
end

-- Tram lines whose poles or wires are in the way of what's just been built ({ { rec, model } }: roads and tracks, in the place), or reach up
-- into it, and those whose wires hung from the deck of one that's been built again, or is gone: a road each is on, { [id] = true }, for it to
-- be laid again too (see follow). ids: those that will be already.
function AddOnBuild.inWay(built: { any }, ids: any): any
	local out: { [string]: boolean } = {}
	local boxes, models = {}, {}
	for _, b in built do
		local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
		for _, p in b.rec.points do
			x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
		end
		table.insert(boxes, { x0 - 80, z0 - 80, x1 + 80, z1 + 80 })
		table.insert(models, b.model)
	end
	-- (what's in the place, by its id: found once)
	local standing: { [string]: boolean }? = nil
	local function there(id: string): boolean
		if not standing then
			local all = {}
			local folder = workspace:FindFirstChild(ROADS_FOLDER)
			for _, m in if folder then folder:GetDescendants() else {} do
				local own = if m:IsA("Model") then m:GetAttribute(RoadData.ID_ATTR) else nil
				if type(own) == "string" then
					all[own] = true
				end
			end
			standing = all
		end
		return (standing :: any)[id] == true
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = models
	local world: any = nil
	for _, rec in AddOns.stored("tram") do
		local again, on = false, rec.on or {}
		for _, id in on do
			again = again or ids[id] ~= nil or out[id] ~= nil
		end
		if again or rec.moved or #on == 0 or (rec.settings.TramWires or Config.DEFAULTS.TramWires) == "None" then
			continue
		end
		local meets = false
		for _, id in rec.held or {} do
			meets = meets or ids[id] ~= nil or not there(id)
		end
		local at, size = rec.model:GetBoundingBox()
		local near = false
		for _, b in boxes do
			near = near or (at.X - size.X / 2 < b[3] and at.X + size.X / 2 > b[1] and at.Z - size.Z / 2 < b[4] and at.Z + size.Z / 2 > b[2])
		end
		if not (meets or near) then
			continue
		end
		-- (its poles: on it, or up into it, or in what stands by it; one laid before they were kept with it: as they stand)
		for _, st in if meets then {} else rec.stands or Stands.found(rec.model) do
			local foot = Vector3.new(st[1], st[6], st[2])
			meets = meets or workspace:Raycast(foot + Vector3.new(0, 6, 0), Vector3.new(0, -7.5, 0), params) ~= nil
				or workspace:Raycast(foot + Vector3.new(0, 3, 0), Vector3.new(0, st[7] - st[6] - 2.5, 0), params) ~= nil
			for _, b in built do
				for _, post in b.rec.stands or {} do
					meets = meets or Stands.touch(st, post, 0)
				end
			end
		end
		if not meets then
			world = world or StopSites.world()
			local way = world.way(rec)
			-- (as far up as they're hung from what's over them: see Trams)
			local up = math.max(tonumber(rec.settings.TramWireHeight) or 18, 6) - 2.4
			for _, t in if way then way.tracks else {} do
				for k = 2, #t.pts do
					local p, v = t.pts[k - 1], t.pts[k] - t.pts[k - 1]
					local n = math.max(math.ceil(v.Magnitude / 3), 1)
					for i = 0, n do
						meets = meets or workspace:Raycast(p + v * (i / n) + Vector3.new(0, 6, 0), Vector3.new(0, up, 0), params) ~= nil
					end
				end
			end
		end
		if meets then
			out[on[1]] = true
		end
	end
	return out
end

-- Those of `there` (stored records), the one a new one takes the place of first: { id, model } of that, as a rebuild (nil:
-- none), and the others, which go.
local function instead(there: { any }): (any, { any })
	local others = table.clone(there)
	local first = table.remove(others, 1)
	return if first then { id = first.id, model = first.model } else nil, others
end
local function clear(others: { any })
	for _, rec in others do
		if rec.model.Parent then
			RoadData.rescue(rec.model, rec.model.Parent)
		end
		rec.model.Parent = nil
	end
end

-- How much of tracks `mine` ({ { pts } }: see Trams.way) lies right on tracks `theirs`, within a stud: 0 to 1.
local function onTop(mine: { any }, theirs: { any }): number
	local total, on = 0, 0
	for _, t in mine do
		for k = 2, #t.pts do
			local p, v = t.pts[k - 1], t.pts[k] - t.pts[k - 1]
			local n = math.max(math.ceil(v.Magnitude / 4), 1)
			for i = 1, n do
				local q = p + v * ((i - 0.5) / n)
				total += v.Magnitude / n
				for _, o in theirs do
					if RoadData.offLine(o.pts, q) < 1 then
						on += v.Magnitude / n
						break
					end
				end
			end
		end
	end
	return if total > 0 then on / total else 0
end

-- The tram lines laid already that one (new: its record; way: its way, see Trams.way) would be laid over again: those through
-- the very same points, the same way, or all along the same road (none of them moved off it since), whatever they're like; and any
-- whose tracks lie right where its would. One on another street, on a deck over it or in the lanes beside it isn't.
local function linesThere(new: any, way: any, world: any): { any }
	local found = {}
	local along: { [string]: boolean } = {}
	for _, l in way.legs do
		along[l.id] = true
	end
	for _, rec in world.lines do
		local same = new.whole ~= nil and rec.whole == new.whole
		if not same and not (new.whole or rec.whole) and #rec.points == #new.points then
			same = true
			for i, p in new.points do
				same = same and (p - rec.points[i]).Magnitude <= 0.1
			end
		end
		if not same then
			local meets = rec.moved == true
			for _, id in rec.on or {} do
				meets = meets or along[id] == true
			end
			local there = if meets then world.way(rec) else nil
			same = there ~= nil and onTop(way.tracks, there.tracks) > 0.9 and onTop(there.tracks, way.tracks) > 0.9
		end
		if same then
			table.insert(found, rec)
		end
	end
	table.sort(found, function(a: any, b: any): boolean
		return a.id < b.id
	end)
	return found
end

-- Builds a tram line through `points` on built roads (or whole: all along that road, by id) with the panel's settings (in place
-- of one laid there already), or builds one again (rebuild: { id, model, settings, at, moved }), as an undo step; ui: the panel's
-- (see AddOnTab). onBuilt: run in it too. own (optional): settings for a new one, not the panel's.
-- Returns its record; an error where it can't be laid.
function AddOnBuild.tram(ui: any, points: { any }, whole: string?, rebuild: any, onBuilt: any?, own: any?): any
	local replaced, others = nil, {}
	local rec: any = {
		id = rebuild and rebuild.id, kind = "tram", points = points, whole = whole,
		settings = Trams.settings((rebuild and rebuild.settings) or own or Config.S), model = rebuild and rebuild.model,
		at = rebuild and rebuild.at, moved = rebuild and rebuild.moved,
	}
	local world = StopSites.world()
	if rec.moved and rec.whole then
		-- (all along the road it's on now)
		rec.whole = world.R.whole(points)
	end
	local ids: { [string]: any } = {}
	-- (nil where it can't run: Trams.build says why)
	local way = if rebuild then nil else Trams.way(rec, world.R, world.G)
	if way then
		replaced, others = instead(linesThere(rec, way, world))
		if replaced then
			rec.id, rec.model = replaced.id, replaced.model
		end
		rec.id = rec.id or HttpService:GenerateGUID(false)
		-- (what stands along those that go, along this one from now on)
		for _, other in others do
			ids[other.id] = rec.id
			world.lines[other.id] = nil
		end
	end
	rec.id = rec.id or HttpService:GenerateGUID(false)
	ids[rec.id] = true
	local model, stats, W = Trams.build(rec, world.R, world.lines, world.G)
	if not model then
		error("The tram line can't be laid: " .. tostring(stats) .. ".", 0)
	end
	local followed, unlaid: string? = 0, nil
	local made = AddOnBuild.several(ui, "Build Tram Line", function()
		clear(others)
		put(model, rec.model, rec)
		AddOnBuild.made(ui, { rec })
		local along
		followed, unlaid, along = AddOnBuild.follow(ids)
		AddOnBuild.made(ui, along)
		if onBuilt then
			onBuilt()
		end
	end)
	local said = string.format("Built tram line, %d parts: %d rail, %d groove%s%s. It runs %d studs along %d road(s).", stats.total,
		stats.rail, stats.groove, if stats.paving > 0 then string.format(", %d track paving", stats.paving) else "",
		if stats.wires > 0 then string.format(", %d overhead wire", stats.wires) else "", math.round(W.length), #rec.on)
	if (rec.settings.TramWires or Config.DEFAULTS.TramWires) ~= "None" and stats.wires == 0 then
		said ..= " There's no room for poles anywhere along it, so it has no wires."
	end
	if W.notes.tight < 20 then
		said ..= string.format(" Its tightest turn is %d studs round, all the pavement there leaves room for (a wider Corner Radius, "
			.. "Intersections tab, gives it more).", math.round(W.notes.tight))
	end
	if W.notes.stands then
		said ..= string.format(" In a turn, %s stands in its trams' way.", W.notes.stands)
	end
	if W.notes.off > 0 then
		said ..= " A turn runs a little off the pavement: the corner there is too tight for it."
	end
	if replaced then
		said ..= " It took the place of the one laid there before."
	end
	if followed > 0 then
		said ..= string.format(" Updated %d stop(s) along it.", followed)
	end
	if unlaid then
		said ..= " A stop along it stayed as it was: " .. unlaid .. "."
	end
	Config.Selection:Set({ rec.model })
	ui.setStatus(said .. made)
	return rec
end

-- Whether railway track rec has to be built again for a station by it: for its masts, signals and bridge's railings to make way,
-- and to lie level along it.
local function gives(rec: any): boolean
	local set = rec.settings
	return set.OverheadWires == true or set.RailSignals == true or set.TrackBanked == true or set.BridgeWhole == true
		or set.AutoBridges == true
end

-- Builds a stop (what: Station, Tram Stop, Bus Stop) where the viewport was clicked, at `point`, with the panel's settings (in
-- place of one of its kind standing there), or one again (rebuild: { id, model, settings, host, at, moved }), as an undo step;
-- ui: as for tram, and track(rec) (builds that railway track again as it is). own (optional): settings for a new one, not the
-- panel's. Returns its record; an error where it can't stand there.
function AddOnBuild.stop(ui: any, what: string, point: any, rebuild: any, own: any?): any
	local world = StopSites.world()
	-- (one moved onto another track, line or road since: by that)
	local host: any = rebuild and rebuild.host
	if not host or rebuild.moved then
		local found, why = StopSites.host(world, what, point)
		if not found and not host then
			error(string.format("No %s built: %s.", string.lower(what), tostring(why)), 0)
		end
		host = found or host
	end
	local replaced, others = nil, {}
	if not rebuild then
		replaced, others = instead(StopSites.there(world, what, host, point, own or Config.S))
		rebuild = replaced
	end
	local rec: any = {
		id = if rebuild then rebuild.id else HttpService:GenerateGUID(false), kind = "stop", name = what, host = host, points = { point },
		settings = Stops.settings(what, (rebuild and rebuild.settings) or own or Config.S), model = rebuild and rebuild.model,
		at = rebuild and rebuild.at, moved = rebuild and rebuild.moved,
	}
	local model, stats = Stops.build(rec, world)
	if not model then
		error(string.format("The %s can't go there: %s.", string.lower(what), tostring(stats)), 0)
	end
	local made = AddOnBuild.several(ui, "Build " .. what, function()
		clear(others)
		put(model, rec.model, rec)
		AddOnBuild.made(ui, { rec })
		local track = if what == "Station" then RoadData.storedTracks()[host] else nil
		if track and gives(track) and ui.track then
			-- (which lays the station again beside it)
			ui.track(track)
		end
	end)
	-- (as it stands now)
	for _, now in AddOns.stored("stop") do
		if now.id == rec.id then
			rec.model = now.model
		end
	end
	Config.Selection:Set({ rec.model })
	ui.setStatus(string.format("Built %s, %d parts: %s.%s%s", string.lower(what), stats.total, stats.said,
		if replaced then " It took the place of the one standing there." else "", made))
	return rec
end

-- What rec is called.
function AddOnBuild.noun(rec: any): string
	return if rec.kind == "tram" then "tram line" else string.lower(rec.name or "stop")
end

-- Builds each of `list` again where it is, with its own settings (or `settings`, or what that gives for its record), in one undo
-- step. Returns their records.
function AddOnBuild.again(ui: any, list: { any }, settings: any?): { any }
	local out = {}
	-- (all as they are now: the panel can be changed in a frame a build gives Studio)
	local sets = {}
	for i, rec in list do
		sets[i] = if type(settings) == "function" then settings(rec) elseif settings then table.clone(settings) else nil
	end
	local said = AddOnBuild.several(ui, "Rebuild Tram Lines And Stops", function()
		for i, rec in list do
			-- (as it now is, where it's still there: the model it had may have been replaced since, by an undo, or with the track or
			-- street it's by)
			local now = if rec.model and rec.model.Parent then AddOns.read(rec.model) else AddOns.stored(rec.kind)[rec.id]
			if now and not (now.model == rec.model or RoadData.mine(now.model) or RoadData.samePoints(now.points, rec.points)) then
				-- (only a copy of it left, elsewhere: that one goes on as one of its own)
				now.model:SetAttribute(RoadData.ID_ATTR, HttpService:GenerateGUID(false))
				now = nil
			end
			now = now or rec
			local again = {
				id = rec.id, model = now.model, settings = sets[i] or now.settings, at = now.at, moved = now.moved, host = now.host,
			}
			table.insert(out, if now.kind == "tram"
				then AddOnBuild.tram(ui, now.points, now.whole, again)
				else AddOnBuild.stop(ui, now.name, now.points[1], again))
		end
	end)
	if #list > 1 then
		ui.setStatus(string.format("Rebuilt %d tram lines or stops. %s", #list, ui.status()))
	end
	if said ~= "" then
		ui.setStatus(ui.status() .. said)
	end
	return out
end

return AddOnBuild
