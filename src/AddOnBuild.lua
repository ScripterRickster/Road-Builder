--[[
	AddOnBuild: Building what's laid along roads and tracks (see AddOns) and putting it in the place: a tram line
	(AddOnBuild.tram), a station, a tram stop or a bus stop (stop), and laying again whatever lies on roads or tracks just built
	again (follow), in the same undo step.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local RoadData = require(script.Parent.RoadData)
local Stops = require(script.Parent.Stops)
local StopSites = require(script.Parent.StopSites)
local Trams = require(script.Parent.Trams)

local ROADS_FOLDER = Config.ROADS_FOLDER
local HttpService = RoadData.HttpService

local AddOnBuild: any = {}

-- Puts `model` in the place, in the one it takes the place of (old).
local function put(model: any, old: any, rec: any)
	local folder = workspace:FindFirstChild(ROADS_FOLDER)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = ROADS_FOLDER
		folder.Parent = workspace
	end
	local parent = if old and old.Parent then old.Parent else folder
	if old then
		old.Parent = nil
	end
	model.Parent = parent
	AddOns.write(model, rec)
	rec.model = model
end
AddOnBuild.put = put

-- Lays rec (see AddOns) on what's there now: its model (unparented), part counts and way; nil and why not. world: what it's
-- among, found once for several (see StopSites.world).
local function lay(rec: any, world: any): (any, any, any)
	if rec.kind == "tram" then
		return Trams.build(rec, world.R, world.lines)
	elseif Stops.KINDS[rec.name] then
		return Stops.build(rec, world)
	end
	return nil, "it can't be laid", nil
end

-- Lays again whatever lies on any of `ids` ({ [id] = true }: roads, tracks, lines just built), inside a recording. One that
-- can't be (its road gone, no way left) stays as it was. Returns how many were, and why any weren't.
function AddOnBuild.follow(ids: any): (number, string?)
	local list = AddOns.dependents(ids)
	if #list == 0 then
		return 0, nil
	end
	local world = StopSites.world()
	local count, failed = 0, nil
	for _, rec in list do
		local ok, model, stats = pcall(lay, rec, world)
		if ok and model then
			put(model, rec.model, rec)
			count += 1
			if rec.kind == "tram" then
				Trams.unite(model, rec.settings)
				world.lines[rec.id] = rec
			end
		else
			failed = failed or tostring(if ok then stats else model)
		end
	end
	return count, failed
end

-- Builds a tram line through `points` on built roads (or whole: all along that road, by id) with the panel's settings, or
-- builds one again (rebuild: { id, model, settings, at, moved }), as an undo step; ui: the panel's (see AddOnTab). onBuilt: run in
-- it too. own (optional): settings for a new one, not the panel's.
-- Returns its record; an error where it can't be laid.
function AddOnBuild.tram(ui: any, points: { any }, whole: string?, rebuild: any, onBuilt: any?, own: any?): any
	local rec: any = {
		id = if rebuild then rebuild.id else HttpService:GenerateGUID(false), kind = "tram", points = points, whole = whole,
		settings = Trams.settings((rebuild and rebuild.settings) or own or Config.S), model = rebuild and rebuild.model,
		at = rebuild and rebuild.at, moved = rebuild and rebuild.moved,
	}
	local world = StopSites.world()
	local model, stats, W = Trams.build(rec, world.R, world.lines)
	if not model then
		error("The tram line can't be laid: " .. tostring(stats) .. ".", 0)
	end
	local followed = 0
	ui.record("Build Tram Line", function()
		put(model, rec.model, rec)
		Trams.unite(model, rec.settings)
		followed = AddOnBuild.follow({ [rec.id] = true })
		if onBuilt then
			onBuilt()
		end
	end)
	Config.Selection:Set({ model })
	local said = string.format("Built tram line, %d parts: %d rail, %d groove%s%s. It runs %d studs along %d road(s).", stats.total,
		stats.rail, stats.groove, if stats.paving > 0 then string.format(", %d track paving", stats.paving) else "",
		if stats.wires > 0 then string.format(", %d overhead wire", stats.wires) else "", math.round(W.length), #rec.on)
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
	if followed > 0 then
		said ..= string.format(" Updated %d stop(s) along it.", followed)
	end
	ui.setStatus(said)
	return rec
end

-- Whether railway track rec has to be built again for a station by it: for its masts, signals and bridge's railings to make way,
-- and to lie level along it.
local function gives(rec: any): boolean
	local set = rec.settings
	return set.OverheadWires == true or set.RailSignals == true or set.TrackBanked == true or set.BridgeWhole == true
		or set.AutoBridges == true
end

-- Builds a stop (what: Station, Tram Stop, Bus Stop) where the viewport was clicked, at `point`, with the panel's settings, or
-- one again (rebuild: { id, model, settings, host, at, moved }), as an undo step; ui: as for tram, and track(rec) (builds that
-- railway track again as it is). own (optional): settings for a new one, not the panel's. Returns its record; an error where it
-- can't stand there.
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
	local rec: any = {
		id = if rebuild then rebuild.id else HttpService:GenerateGUID(false), kind = "stop", name = what, host = host, points = { point },
		settings = Stops.settings(what, (rebuild and rebuild.settings) or own or Config.S), model = rebuild and rebuild.model,
		at = rebuild and rebuild.at, moved = rebuild and rebuild.moved,
	}
	local model, stats = Stops.build(rec, world)
	if not model then
		error(string.format("The %s can't go there: %s.", string.lower(what), tostring(stats)), 0)
	end
	ui.record("Build " .. what, function()
		put(model, rec.model, rec)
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
	ui.setStatus(string.format("Built %s, %d parts: %s.", string.lower(what), stats.total, stats.said))
	return rec
end

-- What rec is called.
function AddOnBuild.noun(rec: any): string
	return if rec.kind == "tram" then "tram line" else string.lower(rec.name or "stop")
end

-- Builds each of `list` again where it is, with its own settings (or `settings`), in one undo step. Returns their records.
function AddOnBuild.again(ui: any, list: { any }, settings: any?): { any }
	local out = {}
	ui.record("Rebuild Tram Lines And Stops", function()
		for _, rec in list do
			-- (as it now is, where it's still there)
			local now = if rec.model and rec.model.Parent then AddOns.read(rec.model) or rec else rec
			local again = {
				id = rec.id, model = rec.model, settings = settings or now.settings, at = now.at, moved = now.moved, host = now.host,
			}
			table.insert(out, if now.kind == "tram"
				then AddOnBuild.tram(ui, now.points, now.whole, again)
				else AddOnBuild.stop(ui, now.name, now.points[1], again))
		end
	end)
	if #list > 1 then
		ui.setStatus(string.format("Rebuilt %d tram lines or stops. %s", #list, ui.status()))
	end
	return out
end

return AddOnBuild
