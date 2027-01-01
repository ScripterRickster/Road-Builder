--[[
	AddOnBuild: Building what's laid along roads and tracks (see AddOns) and putting it in the place: a tram line
	(AddOnBuild.tram), a station, a tram stop or a bus stop (stop), traffic lights (light, lights), road signs (sign, signs), and laying
	again whatever lies on roads or tracks just built again (follow), in the same undo step; of parts, bricks or unions, as its settings
	say (see Unions), and of meshes, once they're uploaded (AddOnBuild.several, made).
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local CameraScript = require(script.Parent.CameraScript)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Furniture = require(script.Parent.Furniture)
local GeneratedMeshes = require(script.Parent.GeneratedMeshes)
local JunctionSites = require(script.Parent.JunctionSites)
local LightScript = require(script.Parent.LightScript)
local RoadData = require(script.Parent.RoadData)
local Signs = require(script.Parent.Signs)
local SignScript = require(script.Parent.SignScript)
local Stands = require(script.Parent.Stands)
local Stops = require(script.Parent.Stops)
local StopSites = require(script.Parent.StopSites)
local Templates = require(script.Parent.Templates)
local TrafficLights = require(script.Parent.TrafficLights)
local TrafficScript = require(script.Parent.TrafficScript)
local Trams = require(script.Parent.Trams)

local ROADS_FOLDER = Config.ROADS_FOLDER
local HttpService = RoadData.HttpService
local Materials = CustomMaterials.Materials

local AddOnBuild: any = {}

-- (the pieces of a stop, of traffic lights and of a sign all go by one setting: see Materials.classes)
local WHOLE = { stop = "StopsAs", light = "LightsAs", sign = "SignsAs" }
local function wholeOf(rec: any): string?
	return WHOLE[rec.kind]
end

-- What's there to lay them on (see StopSites.world), and its intersections (see JunctionSites): sites(ids) those the roads ids ({ [id] =
-- true }) meet at, looked for once for all asked for till then, and site(rec) the one traffic lights or a sign is at: rec.site, if that's been settled
-- (see share), where it stands, or else one that two of the roads it was on meet at; nil: none any more.
-- (found once for all that's built within AddOnBuild.among)
local shared: any = nil
local function worldNow(): any
	if shared then
		-- (what's been built since counts all the same: see Signs.beside, LightWarnings.plan)
		shared.laid, shared.warned, shared.limits = nil, nil, nil
		return shared
	end
	local W = StopSites.world()
	local known: any, asked: any = nil, {}
	function W.sites(ids: any): { any }
		local more = known == nil
		for id in ids do
			more = more or asked[id] == nil
			asked[id] = true
		end
		if more then
			known = JunctionSites.all(asked)
		end
		return known
	end
	function W.site(rec: any): any
		if rec.site ~= nil then
			return rec.site or nil
		end
		local ids = {}
		for _, id in rec.on or {} do
			ids[id] = true
		end
		for _, f in W.R.locate(rec.points[1]) do
			if not f.level then
				ids[f.id] = true
			end
		end
		local sites = W.sites(ids)
		local at = JunctionSites.at(sites, rec.points[1])
		if at or rec.moved then
			return at
		end
		local best: any, least = nil, math.huge
		for _, site in sites do
			local both = 0
			for _, id in rec.on or {} do
				both += if table.find(site.roads, id) then 1 else 0
			end
			local far = (site.middle - rec.points[1]).Magnitude
			if both >= 2 and far < least then
				best, least = site, far
			end
		end
		return best
	end
	return W
end

-- What the attributes of a set of traffic lights and of a speed sign say that's a setting too: the scripts in them go by those, and tell whoever reads
-- them to change them there.
local BY_HAND: any = {
	light = {
		Cycle = "LightsCycle", GreenTime = "LightsGreen", ArrowTime = "LightsArrow", YellowTime = "LightsYellow", AllRedTime = "LightsAllRed",
		WalkTime = "LightsWalkTime", BikeTime = "LightsBikeGreen", BikeHeadStart = "LightsBikeLead", WarnTime = "LightsWarnEarly",
		RedYellowTime = "LightsRedYellow", GreenFlashTime = "LightsGreenFlash", WalkEnd = "LightsWalkEnd",
	},
	sign = { SpeedLimit = "SignSpeed", StudsPerUnit = "SignStuds" },
	["Speed Camera"] = { Grace = "CameraGrace", StudsPerUnit = "SignStuds", Fine = "CameraFine", FineFrom = "CameraFineFrom", AICars = "CameraAI" },
}
-- (those with a choice: which there are)
local CHOICES: any = { Cycle = Config.LIGHTS.CYCLES, WalkEnd = Config.LIGHTS.WALK_ENDS }
-- Rec's own settings, with what's been changed there by hand since it was built.
local function byHand(rec: any): any
	local set = table.clone(rec.settings)
	for name, key in BY_HAND[rec.name] or BY_HAND[rec.kind] or {} do
		local was = if set[key] == nil then Config.DEFAULTS[key] else set[key]
		local now = if rec.model then rec.model:GetAttribute(name) else nil
		if type(now) == type(was) and now == now and now ~= was and (CHOICES[name] == nil or table.find(CHOICES[name], now)) then
			set[key] = now
		end
	end
	-- (a camera's limit may be the one it found on its road: see Signs.limits)
	local at = if rec.name == "Speed Camera" and type(rec.at) == "table" then rec.at[1] else nil
	local limit = if type(at) == "table" and rec.model then rec.model:GetAttribute("SpeedLimit") else nil
	if type(limit) == "number" and limit ~= at.limit then
		set.CameraLimit = limit
	end
	-- (which way it watches: yes or no there, a choice here)
	local both = if rec.name == "Speed Camera" and rec.model then rec.model:GetAttribute("BothWays") else nil
	if type(both) == "boolean" and both ~= (set.CameraWays == "Both Ways") then
		set.CameraWays = Config.SIGNS.WATCHES[if both then 2 else 1]
	end
	return set
end

-- What there's to say of `script`, a set of traffic lights' own, that stays in it as it's built again as `model`: what's in that now which it can't work, as it's
-- one of before V1.26, or V1.28; "": nothing.
local function beyond(model: any, script: any): string
	local ok, text = pcall(function(): any
		return script.Source
	end)
	local function lacks(name: string): boolean
		return not (ok and string.find(text, name, 1, true))
	end
	local old, styled = lacks("BikeHeadStart"), false
	for _, d in if lacks("RedYellowTime") then model:GetDescendants() else {} do
		styled = styled or d:GetAttribute("Lit") ~= nil
	end
	local read, phases = pcall(HttpService.JSONDecode, HttpService, model:GetAttribute("Plan"))
	local flash, early, alone, list = false, false, false, {}
	for _, phase in if read and type(phases) == "table" then phases else {} do
		flash, early, alone = flash or phase.flash ~= nil, early or phase.early ~= nil, alone or phase.time == "Bike"
	end
	for _, one in {
		{ old and flash, "flashing arrows" }, { old and early, "the head start for bikes" }, { old and alone, "the bikes' own green" },
		{ old and model:FindFirstChild("WSignals", true) ~= nil, "warning signs" }, { styled, "the colors of these lamps" },
		{ lacks("RedYellowTime") and model:GetAttribute("RedYellowTime") ~= nil, "red and yellow before green" },
		{ lacks("GreenFlashTime") and model:GetAttribute("GreenFlashTime") ~= nil, "a green that flashes" },
		{ lacks("WalkEnd") and not table.find({ "Flashing Hand", "Flashing Red" }, model:GetAttribute("WalkEnd") or "Flashing Hand"), "how walking ends" },
	} do
		table.insert(list, if one[1] then one[2] else nil)
	end
	local last = table.remove(list)
	return if last then string.format(" That's an older one, which doesn't know %s: they won't work right until it's written anew (allow Script Injection, then build again).",
		if #list > 0 then table.concat(list, ", ") .. " and " .. last else last) else ""
end

-- What `model`, just built for rec, takes on from the one it takes the place of (old): that one's script, where Studio didn't let one be written this
-- time (stats.refused: why); and, built with its own settings again (own), what else was set on it by hand. Returns what there's to say of that
-- script (nil: nothing).
local function carry(model: any, old: any, rec: any, stats: any, own: boolean): string?
	if own and old and rec.kind == "light" then
		LightScript.carry(old, model, rec.settings)
	elseif own and old and rec.kind == "sign" and old:GetAttribute("Working") == false then
		model:SetAttribute("Working", false)
	end
	if type(stats) ~= "table" or not stats.refused then
		return nil
	end
	for _, d in if old then old:GetChildren() else {} do
		if d:IsA("Script") and (d.Name == LightScript.NAME or d.Name == SignScript.NAME or d.Name == CameraScript.NAME) then
			local ok, copy = pcall(function(): any
				return d:Clone()
			end)
			if ok and copy then
				copy.Parent = model
				return "Studio didn't let Road Builder write its script anew, so it keeps the one it had."
					.. (if rec.kind == "light" then beyond(model, copy) else "")
			end
		end
	end
	return stats.refused .. "."
end

-- (how much street furniture made way for what was put in the place since this was last emptied, by what it's built as: see Furniture.makeWay)
local went: { [string]: number } = {}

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
	-- (a street lamp or a tree in its way goes; one that was in the way of the one before, and isn't in this one's, is back)
	local on: any = { [rec.host or ""] = true }
	for _, id in if type(rec.on) == "table" then rec.on else {} do
		on[id] = true
	end
	if old then
		Furniture.back({ [rec.id or ""] = true, [old:GetAttribute(RoadData.ID_ATTR) or ""] = true })
	end
	Furniture.makeWay(model, on, rec, went)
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
		ui.record(name, function()
			local Walks = require(script.Parent.Walks)
			Walks.together(function()
				fn()
				Walks.changed() -- (walking paths go round what stands on a sidewalk now)
				require(script.Parent.TrainPaths).follow() -- (trains' paths have the stations and tram lines there are now)
			end)
		end)
	end)
	return meshes(ui, mine)
end

-- Runs fn, which builds several of these one after another (light, sign, stop), where no road, track or tram line changes meanwhile: what's there, and the
-- intersections, are found once for all of them, not for each anew. They come out the same. list: them all: { { what (its kind, "Traffic Lights" too),
-- at (its point) } }.
function AddOnBuild.among(list: { any }, fn: () -> ())
	-- (where that fails, one of the roads there being broken, each finds what's by it for itself)
	local ok, W = pcall(function(): any
		local world, ids = worldNow(), {}
		for _, one in list do
			Config.rest()
			local on: { string } = {}
			if one.what == "Traffic Lights" then
				for _, f in world.R.locate(one.at) do
					table.insert(on, if f.level then nil else f.id)
				end
			elseif not Stops.KINDS[one.what] then
				table.insert(on, (StopSites.host(world, one.what, one.at)))
			end
			for _, id in on do
				ids[id] = true
				for _, m in world.R.meets(id) do
					ids[m.other] = true
				end
			end
		end
		if next(ids) then
			world.sites(ids)
		end
		return world
	end)
	Config.during(function()
		shared = nil
	end, function()
		shared = if ok then W else nil
		AddOns.among(fn)
	end)
end

-- Lays rec (see AddOns) on what's there now: its model (unparented), part counts and way; nil and why not. world: what it's
-- among, found once for several (see StopSites.world).
local function lay(rec: any, world: any): (any, any, any)
	if rec.kind == "tram" then
		return Trams.build(rec, world.R, world.lines, world.G)
	elseif rec.kind == "light" then
		return TrafficLights.build(rec, world)
	elseif rec.kind == "sign" then
		return Signs.build(rec, world)
	elseif Stops.KINDS[rec.name] then
		return Stops.build(rec, world)
	end
	return nil, "it can't be laid", nil
end

-- Settles which intersection each of `list` (records about to be laid again) is to be at, where its roads still meet: traffic lights, and signs put for one
-- (rec.site; false: none is left for it). Of all that fit, the nearest to where it stands first, and no two of a kind at one: where roads that meet
-- twice were moved along, both would find the same.
local function share(world: any, list: { any })
	local fits: { any } = {}
	for _, rec in list do
		local at = if type(rec.at) == "table" then rec.at[1] else nil
		local to = if rec.kind == "sign" and type(at) == "table" and type(at.to) == "table" and #at.to > 0 then at.to else nil
		if rec.moved or not (rec.kind == "light" or to) then
			continue
		end
		for _, site in world.sites({}) do
			local far: number? = nil
			if rec.kind == "light" then
				local both = 0
				for _, id in rec.on or {} do
					both += if table.find(site.roads, id) then 1 else 0
				end
				far = if both >= 2 then (site.middle - rec.points[1]).Magnitude else nil
			else
				local meets = false
				for _, id in to do
					meets = meets or table.find(site.roads, id) ~= nil
				end
				for _, way in if meets then site.ways else {} do
					if way.road == rec.host and way.dir == at.dir and #way.lanes > 0 then
						far = math.min(far or math.huge, (way.at - rec.points[1]).Magnitude)
					end
				end
			end
			if far then
				table.insert(fits, { rec = rec, site = site, far = far, what = if rec.kind == "light" then "light" else rec.name .. rec.host .. at.dir })
			end
		end
	end
	table.sort(fits, function(a: any, b: any): boolean
		return if a.far ~= b.far then a.far < b.far elseif a.rec.id ~= b.rec.id then a.rec.id < b.rec.id else a.site.key < b.site.key
	end)
	local taken: { [any]: any } = {}
	for _, f in fits do
		local there = taken[f.site] or {}
		taken[f.site] = there
		if not f.rec.site and not there[f.what] then
			f.rec.site, there[f.what] = f.site, true
		elseif f.rec.site == nil then
			f.rec.site = false
		end
	end
end

-- Lays again whatever lies on any of `ids` ({ [id] = true }: roads, tracks, lines just built; or the id of the one it's part
-- of now), inside a recording. One moved by hand since it was laid (or copied, with the road it's on or without) goes by what
-- it's on now, not by what it was laid on: it's laid again there where that's one of them, and else left alone. One that can't be
-- (its road gone, no way left) stays as it was. split (optional): one of them was split in two (see RoadSplit): { id (the first
-- half's), to (the second's), past(p) (whether what's at p goes with that), points (both halves', in order) }. Returns how many were,
-- why any weren't, their records (for AddOnBuild.made, once that recording is done), and what there's to say of their scripts (nil: nothing).
function AddOnBuild.follow(ids: any, split: any?): (number, string?, { any }, string?)
	ids = table.clone(ids)
	local list, world = AddOns.dependents(ids), nil :: any
	local moved: { any } = {}
	for _, rec in AddOns.stored() do
		if rec.moved then
			table.insert(moved, rec)
		end
	end
	if #moved > 0 then
		world = worldNow()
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
				if (rec.kind == "tram") ~= (kind == "tram") then
					continue
				end
				local on: string? = nil
				if rec.kind == "stop" then
					on = StopSites.host(world, rec.name, rec.points[1])
				elseif rec.kind == "sign" then
					on = Signs.host(rec, world.R, world.recs)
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
					rec.host = if rec.kind == "stop" or rec.kind == "sign" then on else rec.host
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
		table.sort(kept, AddOns.before)
		list = kept
	end
	if #list == 0 then
		return 0, nil, {}, nil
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
	world = world or worldNow()
	local count, failed = 0, nil
	local laid = {}
	-- (the intersections all of them are at, looked for once)
	local meeting = {}
	for _, rec in list do
		for i, id in if rec.kind == "light" or rec.kind == "sign" then rec.on or {} else {} do
			rec.on[i] = if type(ids[id]) == "string" then ids[id] else id
			meeting[rec.on[i]] = true
		end
	end
	if next(meeting) then
		world.sites(meeting)
		share(world, list)
	end
	local scripts: string? = nil
	for _, rec in list do
		rec.settings = byHand(rec)
		local ok, model, stats = pcall(lay, rec, world)
		if ok and model then
			local old = rec.model
			scripts = carry(model, old, rec, stats, true) or scripts
			put(model, old, rec)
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
	for _, rec in laid do
		if rec.kind == "sign" then
			Signs.limits()
			break
		end
	end
	return count, failed, laid, scripts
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
			.. "Junctions > Intersections, gives it more).", math.round(W.notes.tight))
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
-- panel's. keep (optional): one standing there stays, and that's an error too. Returns its record; an error where it can't stand there.
function AddOnBuild.stop(ui: any, what: string, point: any, rebuild: any, own: any?, keep: boolean?): any
	-- (a station's track may be laid again for it)
	shared = if what == "Station" then nil else shared
	local world = worldNow()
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
		local there = StopSites.there(world, what, host, point, own or Config.S)
		if keep and #there > 0 then
			error(string.format("There's a %s there already.", string.lower(what)), 0)
		end
		replaced, others = instead(there)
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
	table.clear(went)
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
		if replaced then " It took the place of the one standing there." else "", Furniture.said(went) .. made))
	return rec
end

-- Puts those of `list` in the place, as one undo step: { rec (traffic lights, a sign), model (just made for it), stats, others (those there that go),
-- own (its own settings again) }; and has the traffic nodes there go by them (ui.nodes, optional: see Traffic.follow). Returns what to say of the street
-- furniture that made way, and of their meshes.
local function stand(ui: any, name: string, list: { any }): string
	table.clear(went)
	local made = AddOnBuild.several(ui, name, function()
		local signs = false
		for _, one in list do
			clear(one.others)
			local said = carry(one.model, one.rec.model, one.rec, one.stats, one.own == true)
			one.stats.note = if one.stats.note and said then one.stats.note .. " " .. said else one.stats.note or said
			put(one.model, one.rec.model, one.rec)
			AddOnBuild.made(ui, { one.rec })
			signs = signs or one.rec.kind == "sign"
		end
		if signs then
			Signs.limits()
		end
		if signs and ui.nodes then
			ui.nodes()
		end
	end)
	return Furniture.said(went) .. made
end

-- The traffic lights (or, kind "sign", the signs) standing at intersection `site`.
local function standingAt(site: any, kind: string): { any }
	local found = {}
	for _, rec in AddOns.stored(kind) do
		local off = rec.points[1] - site.middle
		if math.abs(off.Y) < 8 and Vector3.new(off.X, 0, off.Z).Magnitude < math.max(site.reach * 0.6, 12) then
			table.insert(found, rec)
		end
	end
	table.sort(found, AddOns.before)
	return found
end

-- Lights for intersection `site` with settings `set` (those there with their own settings, again: rebuild), not in the place yet:
-- { rec, model, stats, others, replaced }; nil and why not. keep: those there stay, and that's why not.
local function lightsFor(world: any, site: any, set: any, rebuild: any, keep: boolean?): (any, string?)
	local replaced, others = nil, {}
	if not rebuild then
		local there = standingAt(site, "light")
		if keep and #there > 0 then
			return nil, "there are traffic lights there already"
		end
		replaced, others = instead(there)
	end
	local was = rebuild or replaced
	local rec: any = {
		id = if was then was.id else HttpService:GenerateGUID(false), kind = "light", name = "Traffic Lights", points = { site.middle },
		on = table.clone(site.roads), settings = TrafficLights.settings(set), model = was and was.model,
	}
	local model, stats = TrafficLights.build(rec, world)
	if not model then
		return nil, tostring(stats)
	end
	return { rec = rec, model = model, stats = stats, others = others, replaced = replaced ~= nil, own = rebuild ~= nil and rebuild.own }, nil
end

-- The sets of traffic lights at intersections of roads `ids` ({ [id] = true }), by where each stands now (one copied with its roads, at the copies').
-- (Not those that only have a warning sign by one of them: rec.on has that road too, see LightWarnings.)
function AddOnBuild.lightsOn(ids: any): { any }
	local list, world = {}, nil :: any
	local function among(on: any): boolean
		for _, id in on or {} do
			if ids[id] then
				return true
			end
		end
		return false
	end
	for _, rec in AddOns.stored("light") do
		if rec.moved or among(rec.on) then
			world = world or worldNow()
			local site = world.site(rec)
			if among(if site then site.roads elseif rec.moved then nil else rec.on) then
				table.insert(list, rec)
			end
		end
	end
	table.sort(list, AddOns.before)
	return list
end

-- What there's to say where some of `list` have bike signals now, or change in one of the ways other countries' do, and the script that drives the cars
-- there doesn't know that; "": nothing.
local function unknown(list: { any }): string
	local bikes, ways = "", ""
	for _, one in list do
		if one.stats.bikes > 0 then
			bikes = TrafficScript.old(3, "bike signals")
		end
		for _, name in { "RedYellowTime", "GreenFlashTime", "WalkEnd" } do
			if one.rec.model:GetAttribute(name) ~= nil then
				ways = TrafficScript.old(5, "lights that change as these do")
			end
		end
	end
	return if bikes ~= "" then bikes else ways
end

-- Builds traffic lights at the intersection clicked, at `point`, with the panel's settings (or `own`), in place of those there; or a set again
-- (rebuild: { id, model, settings, on, moved, own (they're its own) }), as an undo step; ui: as for tram; keep: as for stop. Returns its record; an error
-- where there can't be any.
function AddOnBuild.light(ui: any, point: any, rebuild: any?, own: any?, keep: boolean?): any
	local world = worldNow()
	local site = world.site({ points = { point }, on = rebuild and rebuild.on, moved = rebuild == nil or rebuild.moved })
	if not site then
		error("That isn't an intersection: click where two of your roads meet.", 0)
	end
	local one, why = lightsFor(world, site, (rebuild and rebuild.settings) or own or Config.S, rebuild, keep)
	if not one then
		error("No traffic lights can go there: " .. tostring(why) .. ".", 0)
	end
	local made = stand(ui, "Build Traffic Lights", { one })
	Config.Selection:Set({ one.rec.model })
	ui.setStatus(string.format("Built traffic lights, %d parts: %s.%s%s%s%s", one.stats.total, one.stats.said,
		if one.replaced then " They took the place of those standing there." else "",
		if one.stats.note then " " .. one.stats.note else "", unknown({ one }), made))
	return one.rec
end

-- What else there is to say of `list` (each { stats }), once each.
local function notesOf(list: { any }): string
	local said, text = {}, ""
	for _, one in list do
		local note = one.stats.note
		if note and not said[note] then
			said[note] = true
			text ..= " " .. note
		end
	end
	return text
end

-- Traffic lights at every intersection the roads `ids` ({ [id] = true }) meet at, as one undo step. Returns how many there are now, how many
-- intersections can't have any, and why the first of those can't.
function AddOnBuild.lights(ui: any, ids: any, own: any?): (number, number, string?)
	local world = worldNow()
	local list, left, first = {}, 0, nil :: string?
	for _, site in world.sites(ids) do
		local mine = false
		for _, id in site.roads do
			mine = mine or ids[id] ~= nil
		end
		if mine then
			local one, why = lightsFor(world, site, own or Config.S, nil)
			if one then
				table.insert(list, one)
			else
				left += 1
				first = first or why
			end
		end
	end
	if #list > 0 then
		local models, total = {}, 0
		local made = stand(ui, "Build Traffic Lights", list)
		for _, one in list do
			table.insert(models, one.rec.model)
			total += one.stats.total
		end
		Config.Selection:Set(models)
		ui.setStatus(string.format("Built traffic lights at %d intersection(s), %d parts.%s%s%s", #list, total, notesOf(list), unknown(list), made))
	end
	return #list, left, first
end

-- Sign `what` (see Signs.KINDS) by road `host`, with settings `set`, at `point` or (to: the ids of the roads it meets there, dir: the way
-- its traffic goes along it) by its stop line at an intersection; or one again: as for lightsFor.
local function signFor(world: any, what: string, host: string, point: any, set: any, rebuild: any, at: any?, keep: boolean?): (any, string?)
	local rec: any = {
		id = if rebuild then rebuild.id else HttpService:GenerateGUID(false), kind = "sign", name = what, host = host, points = { point },
		on = rebuild and rebuild.on, settings = Signs.settings(what, set), model = rebuild and rebuild.model,
		at = if rebuild then rebuild.at else at, moved = rebuild and rebuild.moved, turned = rebuild and rebuild.turned,
	}
	local model, stats = Signs.build(rec, world)
	if not model then
		return nil, tostring(stats)
	end
	local replaced, others = nil, {}
	if not rebuild then
		-- (one of its kind standing right there already)
		local there = {}
		for _, o in AddOns.stored("sign") do
			if o.name == what and (o.points[1] - rec.points[1]).Magnitude < 4 then
				table.insert(there, o)
			end
		end
		if keep and #there > 0 then
			return nil, "there's one there already"
		end
		replaced, others = instead(there)
		if replaced then
			rec.id, rec.model = replaced.id, replaced.model
		end
	end
	return { rec = rec, model = model, stats = stats, others = others, replaced = replaced ~= nil, own = rebuild ~= nil and rebuild.own }, nil
end

-- Builds sign `what` beside the road clicked, at `point`, with the panel's settings (or `own`), or one again (rebuild: { id, model, settings,
-- host, on, at, moved, turned, own (they're its own) }), as an undo step; keep: as for stop. Returns its record; an error where it can't stand there.
function AddOnBuild.sign(ui: any, what: string, point: any, rebuild: any?, own: any?, keep: boolean?): any
	local world = worldNow()
	local host: any = rebuild and rebuild.host
	if not host or (rebuild and rebuild.moved) then
		local found = if rebuild
			then Signs.host({ points = { point }, at = rebuild.at, host = host, turned = rebuild.turned, settings = rebuild.settings or {} }, world.R, world.recs)
			else StopSites.host(world, what, point)
		if not found and not host then
			error(string.format("A %s goes beside a road: click the side of one.", string.lower(what)), 0)
		end
		host = found or host
	end
	local one, why = signFor(world, what, host, point, (rebuild and rebuild.settings) or own or Config.S, rebuild, nil, keep)
	if not one then
		error(string.format("The %s can't go there: %s.", string.lower(what), tostring(why)), 0)
	end
	local made = stand(ui, "Build " .. what, { one })
	Config.Selection:Set({ one.rec.model })
	ui.setStatus(string.format("Built %s, %d parts: %s.%s%s%s", string.lower(what), one.stats.total, one.stats.said,
		if one.replaced then " It took the place of the one standing there." else "",
		if one.stats.note then " " .. one.stats.note else "", made))
	return one.rec
end

-- The stop and yield signs there are for the ways in to `sites`: by a stop line of theirs, put for that intersection or right by it.
local function signsFor(world: any, sites: { any }): { any }
	local list = {}
	for _, rec in AddOns.stored("sign") do
		local at = if rec.name == "Stop Sign" or rec.name == "Yield Sign" then Signs.now(rec, world.R, world.recs) else nil
		local its = false
		for _, site in if at then sites else {} do
			local put = false
			for _, id in at.to or {} do
				put = put or table.find(site.roads, id) ~= nil
			end
			for _, way in if put or not at.to then site.ways else {} do
				its = its or (way.road == at.id and way.dir == at.dir and (way.at - rec.points[1]).Magnitude < (if put then 90 else 45))
			end
		end
		if its then
			table.insert(list, rec)
		end
	end
	return list
end

-- Sign `what` at every way in to the intersections at `where` (a point clicked, or { [id] = true }: every one those roads meet at): on the
-- side roads alone, or (every) on all, each by its stop line, in place of the stop and yield signs there; as one undo step. Returns how many signs, and
-- at how many intersections.
function AddOnBuild.signs(ui: any, what: string, where: any, every: boolean, own: any?): (number, number)
	local world = worldNow()
	local sites: { any } = {}
	if typeof(where) == "Vector3" then
		local site = world.site({ points = { where }, moved = true })
		if not site then
			error("That isn't an intersection: click where two of your roads meet.", 0)
		end
		sites = { site }
	else
		for _, site in world.sites(where) do
			for _, id in site.roads do
				if where[id] then
					table.insert(sites, site)
					break
				end
			end
		end
	end
	local set = table.clone(own or Config.S)
	local list, count, first = {}, 0, nil :: string?
	for _, site in sites do
		local before = #list
		for _, way in site.ways do
			if #way.lanes > 0 and (every or not way.main) then
				local to = {}
				for _, id in site.roads do
					if id ~= way.road then
						table.insert(to, id)
					end
				end
				local one, why = signFor(world, what, way.road, way.at, set, nil, { { id = way.road, dir = way.dir, to = to } })
				if one then
					table.insert(list, one)
				else
					first = first or why
				end
			end
		end
		count += if #list > before then 1 else 0
	end
	if #list == 0 then
		error("No signs could go there: " .. (first or "no road stops there") .. ".", 0)
	end
	local stays, gone = {}, 0
	for _, one in list do
		stays[one.rec.id] = true
		for _, rec in one.others do
			stays[rec.id] = true
		end
	end
	for _, rec in signsFor(world, sites) do
		if not stays[rec.id] then
			table.insert(list[1].others, rec)
			gone += 1
		end
	end
	local made = stand(ui, "Build Road Signs", list)
	local models, total = {}, 0
	for _, one in list do
		table.insert(models, one.rec.model)
		total += one.stats.total
	end
	Config.Selection:Set(models)
	ui.setStatus(string.format("Built %d %s(s) at %d intersection(s), %d parts.%s%s%s", #list, string.lower(what), count, total,
		if gone > 0 then string.format(" %d other stop or yield sign(s) there went.", gone) else "", notesOf(list), made))
	return #list, count
end

-- What rec is called.
function AddOnBuild.noun(rec: any): string
	return if rec.kind == "tram" then "tram line" elseif rec.kind == "light" then "set of traffic lights" else string.lower(rec.name or "stop")
end

-- The settings rec keeps of its own.
function AddOnBuild.keysOf(rec: any): { string }
	return if rec.kind == "tram" then Config.RAIL.TRAM_KEYS
		elseif rec.kind == "light" then Config.LIGHTS.KEYS
		elseif rec.kind == "sign" then Config.SIGNS.keysOf(rec.name)
		else Stops.KINDS[rec.name].keys
end

-- What rec is made of: with settings `set`, what those say, or (its own: set nil) what it was built with.
local function madeOf(rec: any, set: any?): any
	local out = {}
	for _, list in { Config.OTHER_PIECE_KEYS, { "GeneratedMeshCollision" } } do
		for _, k in list do
			local v = (set or rec.settings)[k]
			out[k] = if v == nil then Config.DEFAULTS[k] else v
		end
	end
	return out
end
-- The panel's settings for rec, as Apply on its tab gives it those (see again): it stays made of what it is, though (see Config.butPieces).
function AddOnBuild.dressed(rec: any): any
	local set = table.clone(Config.S)
	for k, v in madeOf(rec) do
		set[k] = v
	end
	return set
end

-- Builds each of `list` again where it is, with its own settings (or `settings`, or what that gives for its record: and whether those are its own all
-- the same, but for what it's made of), in one undo step. Returns their records. Traffic lights whose intersection is gone, and signs whose road is, stay
-- as they are, and that's said; if there's nothing else (nor was anything built with them: more), it's an error.
function AddOnBuild.again(ui: any, list: { any }, settings: any?, more: boolean?): { any }
	local out, left, world = {}, 0, nil :: any
	-- (all as they are now: the panel can be changed in a frame a build gives Studio)
	local sets, owns = {}, {}
	for i, rec in list do
		if type(settings) == "function" then
			sets[i], owns[i] = settings(rec)
		else
			sets[i] = if settings then table.clone(settings) else nil
		end
	end
	local said = AddOnBuild.several(ui, "Rebuild Lines, Stops, Lights And Signs", function()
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
			if now.kind == "light" or now.kind == "sign" then
				world = world or worldNow()
				local there = if now.kind == "light" then world.site(now)
					elseif now.moved then Signs.host(now, world.R, world.recs) or world.R.ctx(now.host)
					else world.R.ctx(now.host)
				if not there then
					left += 1
					continue
				end
			end
			local again = {
				id = rec.id, model = now.model, settings = sets[i] or byHand(now), at = now.at, moved = now.moved, turned = now.turned, host = now.host,
				on = now.on, own = sets[i] == nil or owns[i] == true,
			}
			table.insert(out, if now.kind == "tram"
				then AddOnBuild.tram(ui, now.points, now.whole, again)
				elseif now.kind == "light" then AddOnBuild.light(ui, now.points[1], again)
				elseif now.kind == "sign" then AddOnBuild.sign(ui, now.name, now.points[1], again)
				else AddOnBuild.stop(ui, now.name, now.points[1], again))
		end
	end)
	-- (all of them selected, as they now are: one may have been built again with the next)
	if #out > 1 then
		local models = {}
		for _, rec in out do
			local now = if rec.model.Parent then rec else AddOns.stored(rec.kind)[rec.id]
			table.insert(models, now and now.model)
		end
		Config.Selection:Set(models)
	end
	local why = string.format("the intersection or road %s at is gone", if left == 1 then "it was" else "they were")
	if #out == 0 and left > 0 and not more then
		error(string.format("That can't be built again: %s. Delete it, or put it up at another one.", why), 0)
	end
	if #list - left > 1 then
		ui.setStatus(string.format("Rebuilt %d tram lines, stops, lights or signs. %s", #list - left, ui.status()))
	end
	if left > 0 then
		ui.setStatus(string.format("%s %d set(s) of traffic lights or sign(s) stay as they were: %s.", ui.status(), left, why))
	end
	if said ~= "" then
		ui.setStatus(ui.status() .. said)
	end
	return out
end

-- Builds each of `list` again with its own settings, made of what the panel says now (Apply Piece Settings, see PieceFields); as again.
function AddOnBuild.remade(ui: any, list: { any }, more: boolean?): { any }
	return AddOnBuild.again(ui, list, function(rec: any): (any, boolean)
		local set = byHand(rec)
		for k, v in madeOf(rec, Config.S) do
			set[k] = v
		end
		return set, true
	end, more)
end

return AddOnBuild
