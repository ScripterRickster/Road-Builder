--[[
	CityBuild: Builds a whole city (a CityPlan, see CityRoads): all its roads in one press and one undo step, each once, with frames for Studio, a
	count and a Cancel; then what stands on them (bus stops, traffic lights, signs). What can't be built is left out and said, never an error. It keeps
	what the city was made from, for Build It Again. Nothing here looks at the Import City tab's settings: what it needs is handed to it.
	With Ground Under Roads on (Terrain tab) the ground under all its streets is seen to in that undo step too, once for all of them (see Ground); it's
	as it was again where the city goes.

	What the panel calls (all but count and said wait, giving frames: call them from the thread of a button, as every build):

	CityBuild.count(plan, panel, at, instead) -> { streets, crossings, lights, signs, stops, furniture, bad (streets that can't be built), parts (about how
			many, see CityParts), lightParts (how many of those the traffic lights are) },
			warn (a sentence, or nil: it's many streets or parts), stop (a sentence, or nil: it's too many, build isn't to be called).
			at, instead (optional, as in build's options): warn says what roads and cities are where it would go, too
	CityBuild.build(ui, plan, options) -> result
		ui			the panel's for add-ons (tabs.addOns: record, setStatus, status, track, nodes) with one more: batch = the panel's own batch
		plan		a CityPlan; it isn't changed. Its roads' set are laid over the panel's settings as they are when build is called.
		options		at			Vector3: where the square's middle goes, at the ground's height (nil: where `instead` was, else 0, 0, 0)
					city		the CityData it was planned from, kept for Build It Again (nil: it can't be built again)
					choices		{ [a setting of Config.CITY.KEYS] = its value }: kept with it (nil: none)
					name		what to call it, for the lists (nil: "City"). Players can't see it.
					instead		a city from CityBuild.cities(): it goes in the same undo step (Build It Again)
					those		true: streets of `instead` that were changed by hand go too (Those Too); else they stay, and the new ones there are
								left out
					progress	function(stage, done, total, name): stage "roads" (building street `done` of `total`, called `name`; first, with done
								0, name says how far it is with laying them out), "place" (putting them in), "lights" (what stands on them), "look"
								(it's there: what of yours is in its way; it can't be cancelled any more). Called often: only show it.
					cancelled	function() -> boolean: asked before every road and everything put in; true: it stops, the place as it was
					also		function(folder): run at the end in the same undo step (the credit, the ground): what it puts in folder goes when the
								city goes or is built again
		result		{ cancelled (true: nothing was changed; the rest isn't there then), city (as from cities()), built (streets), of (how many there were
					in the plan), left = { { why (words to go after the name), name ("" for none), at (Vector3), ways } } (first what couldn't be built, bad
					= true, then what there's nothing for, then what of yours is in its way: name, why, at), kept (streets changed by hand that
					stayed), lights, signs, stops, furniture (lamps, trees, benches and the like), over (how many more of those the map has than are
					built at the most), parts, seconds, there = { met (roads of yours that were there and now meet its streets), things (what of
					yours stands on its streets: { Instance }), twice (streets right on a road that was there), deep (streets the ground lies over), open
					(streets with no ground under them, in part) }, ground (what was done to the ground under them, see Ground.apply; nil: nothing was
					to be), terrain (true: Ground Under Roads is on, so the terrain is their ground) }
					An error only where not one road can be built, or Studio stops it: the place is as it was then too.
	CityBuild.said(result) -> the status line: "Built 114 of 118 streets, ..."
	CityBuild.cities() -> the cities in the place, the last built first: { { id, name, folder (Workspace.Roads.<it>), kept (its folder in ServerStorage,
			nil: gone), at, size (meters across), scale, date, choices, again (true: it can be built again) } }
	CityBuild.data(city) -> the CityData it was made from, to plan it again with other choices; or nil and why not
	CityBuild.changed(city) -> how many of its streets were changed, moved or deleted by hand since
	CityBuild.takeOut(ui, city) -> how many roads went: all of it, with what stands on it, as one undo step
	CityBuild.beside(folder, fn): runs fn(folder) in a recording: what it puts in the city's folder goes with the city, as `also`'s
]]

local CityBuild: any = {}

local Config = require(script.Parent.Config)
local CityParts = require(script.Parent.CityParts)
local CurveFit = require(script.Parent.CurveFit)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Templates = require(script.Parent.Templates)
local RoadData = require(script.Parent.RoadData)
local RoadContext = require(script.Parent.RoadContext)
local RingPaving = require(script.Parent.RingPaving)
local Street = require(script.Parent.Street)
local Driveways = require(script.Parent.Driveways)
local Furniture = require(script.Parent.Furniture)
local Network = require(script.Parent.Network)
local AddOns = require(script.Parent.AddOns)
local AddOnBuild = require(script.Parent.AddOnBuild)
local Connections = require(script.Parent.Connections)
local PlacedPoints = require(script.Parent.PlacedPoints)
local Tunnels = require(script.Parent.Tunnels)
local Ground = require(script.Parent.Ground)

local HttpService = RoadData.HttpService
local ServerStorage = game:GetService("ServerStorage")
local DEFAULTS, CITY = Config.DEFAULTS, Config.CITY
local Ring = RingPaving.Ring
local Materials = CustomMaterials.Materials
local SavedPoints = PlacedPoints.SavedPoints
local breathe = Config.breathe

-- what the plugin keeps of its cities: on each road's model the city it's of, the map's ways it was made from and what it was like when it was built
-- (see printOf); in ServerStorage, where players don't get it, a folder for each with what it was made from, in texts of PIECE characters at the most
-- (a StringValue has room for 200,000); on what else was put in its folder as it was built (see `also`), that it goes with the city
local OF, WAYS, AS, BESIDES = "RoadBuilderCity", "RoadBuilderCityWays", "RoadBuilderCityAs", "RoadBuilderCityBesides"
local KEPT, PIECE = "RoadBuilderCities", 199000
-- how often Studio gets a frame meanwhile, in seconds (see Config.breathe); and what a build that's cancelled ends with
local OFTEN, STOP = 0.05, "(the city was cancelled)"
-- (how many of the things in its way the list names, at the most)
local MOST_SAID = 20

--------------------------------------------------------------------------------
-- What there is
--------------------------------------------------------------------------------

-- What a road is like, in a few characters: another where its points or settings were changed since. (Not what meets it: that changes as others do.)
local function printOf(rec: any): string
	local a, b = 7, 11
	local function add(text: string)
		for i = 1, #text do
			local c = string.byte(text, i)
			a = (a * 31 + c) % 4294967291
			b = (b * 37 + c) % 4294967279
		end
	end
	local keys = {}
	for k in rec.settings do
		if DEFAULTS[k] ~= nil then
			table.insert(keys, k)
		end
	end
	table.sort(keys)
	for _, k in keys do
		local v = rec.settings[k]
		if v ~= DEFAULTS[k] then
			add(k .. (if type(v) == "table" then table.concat(v, ",") elseif type(v) == "number" then string.format("%.3f", v) else tostring(v)) .. ";")
		end
	end
	for _, p in rec.points do
		add(string.format("%d,%d,%d;", math.round(p.X), math.round(p.Y), math.round(p.Z)))
	end
	add(string.format("%d %d", #(rec.driveways or {}), #(rec.street or {})))
	return string.format("%08x%08x", a, b)
end

-- Whether `model` is in a copy of `city` somebody made, in a folder of its own: that's theirs, whatever ids it was copied with.
local function copied(model: any, city: any): boolean
	local home = model.Parent
	while home and home:GetAttribute(OF) == nil do
		home = home.Parent
	end
	return home ~= nil and home ~= city.folder and home:GetAttribute(OF) == city.id
end
-- Every road of recs (ramps too) that belongs to `city`.
local function roadsOf(recs: any, city: any): { any }
	local list = {}
	for _, rec in recs do
		if rec.model and rec.model:GetAttribute(OF) == city.id and not copied(rec.model, city) then
			table.insert(list, rec)
		end
	end
	return list
end
local function touched(rec: any): boolean
	return rec.moved == true or rec.model:GetAttribute(AS) ~= printOf(rec)
end

local function folderOf(id: string): any
	local roads = workspace:FindFirstChild(Config.ROADS_FOLDER)
	for _, f in if roads then roads:GetChildren() else {} do
		if f:IsA("Folder") and f:GetAttribute(OF) == id then
			return f
		end
	end
	return nil
end

function CityBuild.cities(): { any }
	local list, seen = {}, {}
	local kept = ServerStorage:FindFirstChild(KEPT)
	for _, f in if kept then kept:GetChildren() else {} do
		local id = f:GetAttribute("Id")
		if type(id) ~= "string" or seen[id] then
			continue
		end
		local folder = folderOf(id)
		if not folder then
			continue
		end
		seen[id] = true
		local ok, choices = pcall(HttpService.JSONDecode, HttpService, f:GetAttribute("Choices") or "{}")
		table.insert(list, {
			id = id, name = f.Name, folder = folder, kept = f, at = f:GetAttribute("At") or Vector3.zero, size = f:GetAttribute("Size"),
			scale = f:GetAttribute("Scale"), date = f:GetAttribute("Date"), choices = if ok and type(choices) == "table" then choices else {},
			again = f:FindFirstChild("Map1") ~= nil, count = tonumber(f:GetAttribute("Count")) or 0, built = tonumber(f:GetAttribute("Built")) or 0,
		})
	end
	-- (one whose folder in ServerStorage is gone is there all the same)
	local roads = workspace:FindFirstChild(Config.ROADS_FOLDER)
	for _, f in if roads then roads:GetChildren() else {} do
		local id = f:GetAttribute(OF)
		if f:IsA("Folder") and type(id) == "string" and not seen[id] then
			seen[id] = true
			table.insert(list, { id = id, name = f.Name, folder = f, at = Vector3.zero, choices = {}, again = false, count = 0, built = 0 })
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		return if a.built ~= b.built then a.built > b.built else a.id < b.id
	end)
	return list
end

function CityBuild.data(city: any): (any, string?)
	local texts = {}
	while city.kept and city.kept:FindFirstChild("Map" .. #texts + 1) do
		table.insert(texts, city.kept["Map" .. #texts + 1].Value)
	end
	if #texts == 0 then
		return nil, "What this city was made from isn't in the place any more (ServerStorage > " .. KEPT .. "): get its streets once more."
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, table.concat(texts))
	if not ok or type(data) ~= "table" or type(data.ways) ~= "table" or type(data.nodes) ~= "table" or type(data.size) ~= "number" then
		return nil, "What this city was made from can't be read any more: get its streets once more."
	end
	return data, nil
end

function CityBuild.changed(city: any): number
	local list = roadsOf(RoadData.storedRoads(), city)
	local n = math.max(city.count - #list, 0)
	for _, rec in list do
		n += if touched(rec) then 1 else 0
	end
	return n
end

--------------------------------------------------------------------------------
-- How much it is
--------------------------------------------------------------------------------

-- What roads and cities there are in a square `size` studs across with its middle at `at`, but for city `instead`: how many roads and railways of nobody's
-- city, and the cities' names.
local function thereNow(at: any, size: number, instead: any): (number, { string })
	local n, of = 0, {}
	for _, list in { RoadData.storedRoads(), RoadData.storedTracks() } do
		for _, rec in list do
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for _, p in rec.points do
				x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
			end
			local city = rec.model and rec.model:GetAttribute(OF)
			if x1 < at.X - size / 2 or x0 > at.X + size / 2 or z1 < at.Z - size / 2 or z0 > at.Z + size / 2 or (instead and city == instead.id) then
				continue
			elseif type(city) == "string" then
				of[city] = true
			else
				n += 1
			end
		end
	end
	local names = {}
	for _, city in if next(of) then CityBuild.cities() else {} do
		table.insert(names, if of[city.id] then city.name else nil)
	end
	return n, names
end

function CityBuild.count(plan: any, panel: any?, at: any?, instead: any?): (any, string?, string?)
	local base = panel or Config.S
	local n = { streets = #plan.roads + #plan.ramps, crossings = 0, lights = #plan.lights, signs = #plan.signs, stops = #plan.stops, bad = 0, parts = 0 }
	-- (street furniture: the streets' own, and that away from them)
	n.furniture = if plan.furnished then plan.furnished.beside + plan.furnished.loose else 0
	for _, l in plan.left do
		n.bad += if l.bad then 1 else 0
	end
	for _, j in plan.joints do
		n.crossings += if j.kind == "cross" or j.kind == "end" or j.kind == "ring" then 1 else 0
	end
	local parts, lights = CityParts.count(plan, base)
	n.lightParts = math.round(lights / 100) * 100
	n.parts = math.round(parts / 100) * 100
	local function commas(v: number): string
		return (string.gsub(string.reverse(string.gsub(string.reverse(tostring(math.round(v))), "(%d%d%d)", "%1,")), "^,", ""))
	end
	local warn, stop = nil :: string?, nil :: string?
	if n.streets > CITY.MOST_STREETS then
		stop = string.format("That's %s streets, more than can be built at once (%s): pick a smaller size, or turn Service Roads off.", commas(n.streets),
			commas(CITY.MOST_STREETS))
	elseif n.streets == 0 then
		stop = "There's no street here that can be built."
	elseif n.streets > CITY.WARN_STREETS or n.parts > CITY.WARN_PARTS then
		-- (with streaming, players' phones hold only what's near them)
		local known, streams = pcall(function(): any
			return (workspace :: any).StreamingEnabled
		end)
		warn = string.format("%s streets, about %s parts: that can be slow on phones. A smaller size, or Streets Only, makes it lighter%s.", commas(n.streets),
			commas(n.parts), if known and streams == false then "; so does StreamingEnabled (click Workspace, then turn it on in Properties)" else "")
		if n.lightParts > n.parts / 5 then
			warn ..= string.format(" Its traffic lights alone are about %s of those: with My Choice you can turn just them off.", commas(n.lightParts))
		end
	end
	if at then
		local yours, cities = thereNow(at, plan.size, instead)
		local said: { any } = { warn }
		if #cities > 0 then
			table.insert(said, string.format("%s is there already, and this one would be built over it: Build It Again takes its place, or pick another spot.",
				table.concat(cities, " and ")))
		end
		if yours > 0 then
			table.insert(said, string.format("%s road%s of yours %s where it goes: %s, and meet%s its streets where they cross.", commas(yours),
				if yours == 1 then "" else "s", if yours == 1 then "is" else "are", if yours == 1 then "it stays" else "they stay", if yours == 1 then "s" else ""))
		end
		warn = if #said > 0 then table.concat(said, " ") else nil
	end
	return n, warn, stop
end

--------------------------------------------------------------------------------
-- Building it
--------------------------------------------------------------------------------

-- The settings every road of a city starts from: the panel's, but for what would build it another way than the plan has it (a model's road, bridges and
-- tunnels it says nothing of), or needs an upload for each of hundreds of roads.
local function baseOf(panel: any): any
	local base = table.clone(panel)
	base.Style, base.MarkingStyle, base.RoadMesh, base.MarkingMesh = "Generated", "Parts", false, false
	base.Closed, base.AutoIntersections, base.AutoBridges, base.AutoTunnels, base.BridgeWhole, base.TunnelWhole = false, true, false, false, false, false
	for _, k in Config.PIECE_KEYS do
		base[k] = if base[k] == "Generated Mesh" then "Part" else base[k]
	end
	for _, k in { "LightsAs", "SignsAs", "StopsAs" } do
		base[k] = if base[k] == "Generated Mesh" then "Part" else base[k]
	end
	base.BankedAs = if base.BankedAs == "Generated Mesh" then DEFAULTS.BankedAs else base.BankedAs
	return base
end
local function over(base: any, set: any): any
	local out = table.clone(base)
	for k, v in set or {} do
		out[k] = if type(v) == "table" then table.clone(v) else v
	end
	return out
end

-- A ramp's points where it ends on a street with its end `e` ("start", "finish"): the last 40 studs before that lie level with it (its way in: see Network's
-- ringLeg), so it's up (or down) there by then, no more than a third steeper than it was, not all at once where that stretch begins.
local ENTRY = 40
local function levelEnd(points: { any }, e: string)
	local n = #points
	local function at(k: number): number
		return if e == "finish" then n + 1 - k else k
	end
	local far, run, steepest = table.create(n, 0), 0, 0
	for k = 2, n do
		local v = points[at(k)] - points[at(k - 1)]
		local flat = Vector3.new(v.X, 0, v.Z).Magnitude
		run += flat
		far[k], steepest = run, math.max(steepest, math.abs(v.Y) / math.max(flat, 1))
	end
	local y, most, level = points[at(1)].Y, math.max(steepest * 4 / 3, 0.02), math.min(ENTRY, run / 2)
	for k = 2, n - 1 do
		local p, room = points[at(k)], most * math.max(far[k] - level, 0)
		points[at(k)] = Vector3.new(p.X, math.clamp(p.Y, y - room, y + room), p.Z)
	end
end

-- The records of what's in `plan`, its middle at `at`, the most important first; names[id] = { key, name, ways, at }; and those the plan has something
-- wrong with ({ { names' entry, why } }). Not those made of ways in `but` ({ [a way's id] = true }). recs: the roads there are, for how much room
-- roundabouts need.
local function recordsOf(plan: any, base: any, at: any, recs: any, but: any): ({ any }, any, { any })
	local wanted = {}
	local function counts(one: any): boolean
		for _, id in one.ways or {} do
			if but[id] then
				return false
			end
		end
		return true
	end
	for _, list in { plan.roads, plan.rings, plan.ramps } do
		for _, one in list do
			if counts(one) then
				table.insert(wanted, one)
			end
		end
	end
	-- (of two roads as wide, the one with the lower id runs through: ids in the plan's order)
	local ids, idOf, names = {}, {}, {}
	for i in wanted do
		ids[i] = HttpService:GenerateGUID(false)
	end
	table.sort(ids)
	for i, one in wanted do
		idOf[one.key] = ids[i]
	end
	local function spot(p: any): any
		return at + Vector3.new(p[1], p[2], p[3])
	end
	local function plain(v: any): any
		return { v.X, v.Y, v.Z }
	end
	local given = 0
	for _, rec in recs do
		given = math.max(given, tonumber(rec.given) or 0, tonumber(rec.givenJoin) or 0)
	end
	local list, byId, rings, wrong = {}, {}, {}, {}
	local function each(one: any, fn: () -> ())
		breathe()
		local ok, why = pcall(fn)
		if not ok then
			local id = idOf[one.key]
			table.insert(wrong, { one = names[id], why = tostring(why) })
			names[id], byId[id] = nil, nil
		end
	end
	local function record(one: any)
		local id = idOf[one.key]
		names[id] = { key = one.key, name = one.name or "", ways = one.ways or {}, at = at }
		names[id].at = spot(one.center or one.points[1 + #one.points // 2])
		if one.center then
			table.insert(rings, one)
			return
		end
		local rec: any = {
			id = id, points = {}, settings = Config.RAIL.forRoad(RoadData.wholeSettings(over(base, one.set))), given = given + 1,
			-- (where nothing's under it yet, the ground it's about to have: see Network's opts.ground)
			floor = at.Y - 0.1,
			traffic = { name = if one.name ~= "" then one.name else nil, speed = one.speed, off = one.off, allow = one.allow },
		}
		rec.traffic = if next(rec.traffic) then rec.traffic else nil
		for i, p in one.points do
			rec.points[i] = spot(p)
		end
		for _, e in { "start", "finish" } do
			local link = one.links and one.links[e]
			if link and idOf[link.key] then
				rec.links = rec.links or {}
				rec.links[e] = { id = idOf[link.key], at = link.at }
			end
		end
		for _, s in one.street or {} do
			rec.street = rec.street or {}
			table.insert(rec.street, {
				kind = s.kind, a = plain(spot(s.a)), b = plain(spot(s.b)), out = table.clone(s.out), x = s.x, e = s.e, set = Street.settings(s.kind, over(base, s.set)),
			})
		end
		for _, d in one.driveways or {} do
			rec.driveways = rec.driveways or {}
			table.insert(rec.driveways, { a = plain(spot(d.a)), b = plain(spot(d.b)), out = table.clone(d.out), set = Driveways.settings(over(base, d.set)) })
		end
		if one.lanes then
			for _, e in { "start", "finish" } do
				if not one[e] then
					levelEnd(rec.points, e)
				end
			end
			rec.ramp = {
				start = idOf[one.start or ""], finish = idOf[one.finish or ""], lanes = one.lanes, taper = base.TaperLength, laneLength = base.RampLaneLength,
			}
		end
		byId[id] = rec
	end
	for _, one in wanted do
		each(one, function()
			record(one)
		end)
	end
	-- (turn lanes: kept by the road they meet there, found by where that is, see TurnSlots)
	local function turnsOf(one: any)
		local rec = byId[idOf[one.key]]
		for k, turn in if rec then one.turns or {} else {} do
			local other, least = nil, 40
			for _, j in plan.joints do
				local far = math.sqrt((j.at[1] - turn.at[1]) ^ 2 + (j.at[3] - turn.at[3]) ^ 2)
				if far < least and #j.roads == 2 and (j.roads[1] == one.key or j.roads[2] == one.key) then
					other, least = if j.roads[1] == one.key then j.roads[2] else j.roads[1], far
				end
			end
			if rec and other and idOf[other] then
				rec.turns = rec.turns or {}
				rec.turns[idOf[other] .. "#" .. k .. "+"] = {
					left = turn.left, right = turn.right, style = turn.style, arrows = turn.arrows, length = turn.length, at = plain(spot(turn.at)),
					way = table.clone(turn.way),
					-- (as Panel keeps them: see RoadJoins' turnOf)
					slip = if turn.slip == true then true else nil, slipRadius = turn.slipRadius, island = turn.island, fit = turn.fit, bike = turn.bike,
				}
			end
		end
	end
	for _, one in wanted do
		each(one, function()
			turnsOf(one)
		end)
		table.insert(list, byId[idOf[one.key]])
	end
	-- (roundabouts last, for the room the roads that meet them need)
	local there = table.clone(recs)
	for _, rec in list do
		there[rec.id] = rec
	end
	local contexts = {}
	local function ctxOf(id: string): any
		if contexts[id] == nil then
			local rec = there[id]
			local ok, c = pcall(RoadContext.roadContext, rec)
			contexts[id] = if rec and not rec.ramp and ok and c then c else false
		end
		return contexts[id] or nil
	end
	local function ring(one: any)
		local set = Ring.settings(over(base, one.set))
		local center = spot(one.center)
		-- (one it can't be worked out for is as big as asked for: what's the matter with it comes out as it's built)
		local ok, radius = pcall(Ring.fit, center, set, there, ctxOf)
		set.RoundaboutRadius = if ok then radius else set.RoundaboutRadius
		table.insert(list, {
			id = idOf[one.key], points = Ring.points(center, set), settings = Config.RAIL.forRoad(RoadData.wholeSettings(set)), roundabout = true, given = given + 1,
			traffic = if one.speed or one.name ~= "" then { speed = one.speed, name = if one.name ~= "" then one.name else nil } else nil,
		})
	end
	for _, one in rings do
		each(one, function()
			ring(one)
		end)
	end
	return list, names, wrong
end

-- What a build says of a road it couldn't, as words to go after its name: what the plugin itself said of it (a sentence), or, where something broke off in
-- the middle of it, no more than that.
local function because(why: string): string
	if string.match(why, "^[%w_.]+:%d+: ") or string.find(why, "attempt to", 1, true) or string.find(why, "invalid argument", 1, true) then
		return "couldn't be built: its shape on the map is one Road Builder can't work out"
	end
	local plain = string.gsub(string.gsub(string.sub(why, 1, 200), "^%u%l", string.lower), "%.$", "")
	return "couldn't be built: " .. plain
end

-- Takes the roads `goes` ({ [id] = record }) of `city` out of the place with all that stands on them (inside a recording). stays (where the whole city goes):
-- whether a road of that id is there still: what's in the city's folder and on none of those goes too (a copy's lights and signs still say they're at the
-- roads they were copied from).
local function clearOut(goes: any, city: any, stays: ((id: string) -> boolean)?)
	for _, kind in { "tram", "stop", "light", "sign" } do
		for _, rec in AddOns.stored(kind) do
			local ids = table.clone(rec.on or {})
			table.insert(ids, rec.host)
			local on, held = false, not stays or not rec.model or rec.model.Parent ~= city.folder
			for _, id in ids do
				on = on or goes[id] ~= nil
				held = held or (stays :: any)(id)
			end
			if (on or not held) and rec.model and not copied(rec.model, city) then
				rec.model.Parent = nil
				RoadData.mine(rec.model, true)
			end
		end
	end
	for _, rec in goes do
		RoadData.rescue(rec.model, rec.model.Parent)
		rec.model.Parent = nil
		RoadData.mine(rec.model, true)
	end
end
-- Those of recs that met one of `goes`, roads of `city`, and aren't of them: they close up where it was.
local function besides(goes: any, recs: any, city: any): { any }
	local list = {}
	for id, rec in recs do
		local met = false
		for _, other in rec.joins or {} do
			met = met or goes[other] ~= nil
		end
		for _, link in rec.links or {} do
			met = met or (type(link) == "table" and goes[link.id or ""] ~= nil)
		end
		if met and not goes[id] and not rec.ramp and not copied(rec.model, city) then
			table.insert(list, rec)
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		return a.id < b.id
	end)
	return list
end

-- Takes a city's folder out of the place (inside a recording), and what CityBuild.build's `also` put in it; the rest (streets that stay, what stands on
-- them, somebody's own things) goes on into folder `into`, as city `id`'s (nil: nobody's).
local function clearFolder(city: any, into: any, id: string?)
	for _, thing in if city.folder then city.folder:GetChildren() else {} do
		if thing:GetAttribute(BESIDES) ~= true then
			if thing:GetAttribute(OF) == city.id then
				thing:SetAttribute(OF, id)
			end
			thing.Parent = into
		end
	end
	for _, f in { city.folder or false, city.kept or false } do
		if f then
			(f :: any).Parent = nil
		end
	end
end

-- Runs fn(folder), a city's (inside a recording): what it puts in there goes when the city goes, or is built again (see clearFolder).
function CityBuild.beside(folder: any, fn: (any) -> ())
	local there: { [any]: boolean } = {}
	for _, thing in folder:GetChildren() do
		there[thing] = true
	end
	fn(folder)
	for _, thing in folder:GetChildren() do
		if not there[thing] then
			thing:SetAttribute(BESIDES, true)
		end
	end
end

-- Puts what was built (see Network.buildSeveral) in the place (inside a recording): new roads in `folder`, others where the one they take the place of was.
local function putIn(built: { any }, folder: any, each: (number, any) -> ())
	for i, b in built do
		each(i, b)
		local old = b.rec.model
		if old then
			local how = if not old.Parent then "deleted" elseif b.rec.pivot and old:GetPivot() ~= b.rec.pivot then "moved" else nil
			if how then
				error(string.format("'%s' was %s while this was being built, so nothing was changed: press it again.", old.Name, how), 0)
			end
			local parent = old.Parent
			-- (its city's, still)
			for _, k in { OF, WAYS, AS } do
				b.model:SetAttribute(k, old:GetAttribute(k))
			end
			b.model.Name = old.Name
			RoadData.rescue(old, parent)
			old.Parent = nil
			RoadData.mine(old, true)
			b.model.Parent = parent
		else
			b.model.Parent = folder
		end
		RoadData.mine(b.model, true)
		local keep = Materials.unionFilter(b.rec.settings, b.model)
		if keep then
			Materials.unionModel(b.model, nil, if keep == true then nil else keep)
		end
	end
end

-- What of somebody's own there is where the new streets among `built` run (names: see recordsOf; recs: all the roads there are now): { things = { { inst,
-- on (the street's name), at } } (what stands on them), deep, open, twice = { { name, at, by } } (streets the ground lies over, by so many studs at the
-- most; with no ground under them within reach; right on top of another road, for so many studs) }. Nothing's changed. Bridges and tunnels are only
-- looked at for the last.
local function lookRound(built: { any }, names: any, recs: any, folder: any): any
	local found = { things = {} :: { any }, deep = {} :: { any }, open = {} :: { any }, twice = {} :: { any } }
	local others, contexts = {}, {}
	for id, rec in recs do
		others[id] = if names[id] or rec.ramp then nil else rec
	end
	for _, b in if next(others) then built else {} do
		breathe()
		local one = names[b.rec.id]
		local on = if not one or b.rec.ramp or b.rec.roundabout then 0 else Connections.Connect.over(b.rec, others, function(id: string): any
			if contexts[id] == nil then
				local ok, c = pcall(RoadContext.roadContext, recs[id])
				contexts[id] = if ok and c then c else false
			end
			return contexts[id] or nil
		end)
		if on >= 24 then
			table.insert(found.twice, { name = one.name, at = one.at, by = on })
		end
	end
	local mine, models = {}, {}
	for _, name in { Config.ROADS_FOLDER, Config.POINTS_FOLDER, Config.TEMPLATES_FOLDER, SavedPoints.FOLDER } do
		table.insert(mine, workspace:FindFirstChild(name))
	end
	-- (traffic nodes, walking paths, trains' paths: each folder of theirs says so)
	for _, thing in workspace:GetChildren() do
		for name in thing:GetAttributes() do
			if string.sub(name, 1, 11) == "RoadBuilder" then
				table.insert(mine, thing)
				break
			end
		end
	end
	for _, thing in folder:GetChildren() do
		table.insert(models, if thing:GetAttribute(BESIDES) == true then nil else thing)
	end
	local over, ground, under = OverlapParams.new(), RaycastParams.new(), RaycastParams.new()
	over.FilterType, over.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, mine
	ground.FilterType, ground.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { workspace.Terrain }
	under.FilterType, under.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, models
	ground.IgnoreWater = true
	-- (whether anything stands among them at all: mostly not)
	local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, b in built do
		for _, p in if names[b.rec.id] then b.rec.points else {} do
			lo, hi = lo:Min(p), hi:Max(p)
		end
	end
	over.MaxParts = 1
	local any = lo.X <= hi.X and #workspace:GetPartBoundsInBox(CFrame.new((lo + hi) / 2 + Vector3.new(0, 4, 0)), hi - lo + Vector3.new(120, 6, 120), over) > 0
	over.MaxParts = 0
	local seen: { [any]: boolean } = {}
	for _, b in built do
		local one = names[b.rec.id]
		local ok, c = pcall(RoadContext.roadContext, b.rec)
		if not one or b.rec.ramp or not (ok and c) or b.rec.settings.AutoBridges == true or b.rec.settings.BridgeWhole == true or b.rec.settings.TunnelWhole == true then
			continue
		end
		breathe()
		local hp, deep, at, bare, looked = c.hp, 0.3, nil :: any, 0, 0
		local n = math.max(math.ceil(hp.total / 40), 1)
		for i = 1, n do
			breathe()
			local p, sg = hp.point((i - 0.5) * hp.total / n)
			local way = Vector3.new(sg.d.X, 0, sg.d.Z).Unit
			local frame = CFrame.lookAt(p + Vector3.new(0, 4, 0), p + Vector3.new(0, 4, 0) + way)
			for _, part in if any then workspace:GetPartBoundsInBox(frame, Vector3.new(c.W - 1, 6, hp.total / n), over) else {} do
				-- (all of what it's part of: the model, or the part itself)
				local thing: any = part
				local up = part.Parent
				while up and up ~= workspace do
					thing = if up:IsA("Model") then up else thing
					up = up.Parent
				end
				if not seen[thing] then
					seen[thing] = true
					table.insert(found.things, { inst = thing, on = one.name, at = p })
				end
			end
			local hit = workspace:Raycast(p + Vector3.new(0, 500, 0), Vector3.new(0, -499.5, 0), ground)
			if hit and hit.Position.Y - p.Y > deep then
				deep, at = hit.Position.Y - p.Y, p
			end
			looked += 1
			bare += if hit or workspace:Raycast(p, Vector3.new(0, -24, 0), under) then 0 else 1
		end
		if at then
			table.insert(found.deep, { name = one.name, at = at, by = deep })
		end
		if bare > 0.2 * looked then
			table.insert(found.open, { name = one.name, at = one.at })
		end
	end
	return found
end

-- Keeps what city `id` was made from in ServerStorage (inside a recording). Returns the folder.
local function keep(id: string, options: any, plan: any, at: any, count: number): any
	local all = ServerStorage:FindFirstChild(KEPT)
	if not all then
		all = Instance.new("Folder")
		all.Name = KEPT
		all.Parent = ServerStorage
	end
	local f = Instance.new("Folder")
	f.Name = options.name or "City"
	local newest = 0
	for _, other in all:GetChildren() do
		newest = math.max(newest, tonumber(other:GetAttribute("Built")) or 0)
	end
	f:SetAttribute("Id", id)
	f:SetAttribute("At", at)
	f:SetAttribute("Size", options.city and options.city.size)
	f:SetAttribute("Scale", plan.scale)
	f:SetAttribute("Date", options.city and options.city.date)
	f:SetAttribute("Choices", HttpService:JSONEncode(options.choices or {}))
	f:SetAttribute("Count", count)
	f:SetAttribute("Built", newest + 1)
	local text = if options.city then HttpService:JSONEncode(options.city) else ""
	for i = 1, math.ceil(#text / PIECE) do
		local v = Instance.new("StringValue")
		v.Name = "Map" .. i
		v.Value = string.sub(text, (i - 1) * PIECE + 1, i * PIECE)
		v.Parent = f
	end
	f.Parent = all
	return f
end

-- What the ground under roads has to do with it (see Ground, as Panel's build does) once `built` (see Network.buildSeveral) are in the place and the roads
-- `goes` ({ [id] = record }) aren't; recs, tracks: all there are then. Called while their pieces are plain parts still. Returns what works the ground out,
-- changing nothing yet, for Ground.apply: every page of it once, however many streets lie there; nil: there's nothing to do.
local function groundFor(built: { any }, goes: any, recs: any, tracks: any): (() -> any)?
	local leaving: { any } = {}
	for _, rec in goes do
		table.insert(leaving, rec)
	end
	local lost = Ground.gone(recs, tracks)
	if #lost == 0 and not Ground.asked(built, leaving) then
		return nil
	end
	local plates = Ground.take(built)
	return function(): any
		return Ground.prepare(plates, built, leaving, lost)
	end
end

-- (the build itself, see build: what it says is in the header)
local function make(ui: any, plan: any, options: any): any
	local started = os.clock()
	local progress, instead = options.progress or function() end, options.instead
	local function goOn()
		if options.cancelled and options.cancelled() then
			error(STOP, 0)
		end
	end
	local at = options.at or (instead and instead.at) or Vector3.zero
	local base = baseOf(RoadData.settingsSnapshot())
	local giveIds: () -> ()
	base, giveIds = Templates.keepOwn(base)
	base = RoadData.wholeSettings(base)
	local quiet = table.clone(ui)
	quiet.nodes = nil -- (the traffic nodes follow once, at the end, not after every sign)
	quiet.setStatus = function() end
	quiet.status = function(): string
		return ""
	end

	-- what's there: the city it takes the place of goes, but for what was changed by hand
	local recs, tracks = RoadData.storedRoads(), RoadData.storedTracks()
	local goes, but, kept = {}, {}, 0
	for _, rec in if instead then roadsOf(recs, instead) else {} do
		if options.those or not touched(rec) then
			goes[rec.id] = rec
		else
			kept += 1
			for way in string.gmatch(tostring(rec.model:GetAttribute(WAYS) or ""), "%-?%d+") do
				but[tonumber(way)] = true
			end
		end
	end
	local close = if instead then besides(goes, recs, instead) else {}
	for id in goes do
		recs[id] = nil
	end

	-- every road, outside the place
	local list, names, wrong = recordsOf(plan, base, at, recs, but)
	local total, begun, seen = #list, 0, {}
	if total == 0 and #wrong == 0 then
		error("There's no street here that can be built.", 0)
	end
	table.move(close, 1, #close, #list + 1, list)
	goOn()
	local built, failed = Network.buildSeveral(list, recs, tracks, function(rec: any, laid: number?)
		goOn()
		if not rec then
			breathe()
			if laid then
				progress("roads", 0, total, string.format("laying them out (%d of %d)", laid, #list))
			end
			return
		end
		local one = names[rec.id]
		if one and not seen[rec.id] then
			seen[rec.id] = true
			begun += 1
			progress("roads", begun, total, one.name)
		end
	end)
	local result: any = {
		built = 0, of = #plan.roads + #plan.rings + #plan.ramps, left = {}, kept = kept, lights = 0, signs = 0, stops = 0, furniture = 0, parts = 0,
		terrain = Config.GROUND.asked(base),
	}
	local first: string? = if wrong[1] then wrong[1].why else nil
	local function leave(why: string, name: string, where: any, ways: any, bad: boolean?)
		table.insert(result.left, { why = why, name = name, at = where, ways = ways or {}, bad = bad })
	end
	for _, x in wrong do
		leave(because(x.why), x.one.name, x.one.at, x.one.ways, true)
	end
	for id, why in failed do
		local one = names[id]
		if one then
			first = first or why
			leave(because(why), one.name, one.at, one.ways, true)
		end
	end
	table.sort(result.left, function(a: any, b: any): boolean
		return if a.name ~= b.name then a.name < b.name elseif a.at.X ~= b.at.X then a.at.X < b.at.X else a.at.Z < b.at.Z
	end)
	for _, bad in { true, false } do
		for _, l in plan.left do
			if (l.bad == true) == bad then
				leave(l.why, l.name, at + Vector3.new(l.at[1], l.at[2], l.at[3]), l.ways, if bad then true else nil)
			end
		end
	end
	for _, x in { { plan.tracks, "Railway" }, { plan.trams, "Tram line" } } do
		for _, line in x[1] do
			local p = line.points[math.ceil(#line.points / 2)]
			leave("isn't built from a map yet", if line.name ~= "" then line.name else x[2], at + Vector3.new(p[1], p[2], p[3]), line.ways)
		end
	end
	local groundOf = groundFor(built, goes, recs, tracks)
	for _, b in built do
		breathe()
		result.built += if names[b.rec.id] then 1 else 0
		pcall(Materials.bricks, b.model, b.rec.settings) -- (it stays of plain parts where that fails)
	end
	if result.built == 0 then
		error("Not one street of it could be built: " .. because(first or "it isn't clear why") .. ".", 0)
	end
	goOn()
	-- (what's in its tunnels' way, cut in the undo step below: see Tunnels.prepare; and the ground under its streets, laid there)
	local jobs = {}
	for _, b in built do
		for _, job in b.stats.tunnelJobs or {} do
			table.insert(jobs, job)
		end
	end
	local clearing = if #jobs > 0 then Tunnels.prepare(jobs) else nil
	goOn()
	local ground: any = if groundOf then groundOf() else nil
	goOn()

	-- all of it into the place, in one undo step
	local id = HttpService:GenerateGUID(false)
	local folder: any, saved: any = nil, nil
	local along: { any } = {} -- (what lies along roads that were there, laid again)
	ui.batch("Import City", function()
		giveIds()
		-- (copies of roads keep the ids they have here, all together: see RoadData.settle)
		local going: { [any]: boolean } = {}
		for _, b in built do
			if b.rec.model then
				going[b.rec.model] = true
			end
		end
		for _, rec in goes do
			going[rec.model] = true
		end
		local copies = RoadData.settle(recs, going)
		for _, copy in RoadData.settle(tracks, going) do
			table.insert(copies, copy)
		end
		SavedPoints.rekey(copies)
		local roads = workspace:FindFirstChild(Config.ROADS_FOLDER)
		if not roads then
			roads = Instance.new("Folder")
			roads.Name = Config.ROADS_FOLDER
			roads.Parent = workspace
		end
		folder = Instance.new("Folder")
		folder.Name = "City"
		folder:SetAttribute(OF, id)
		folder.Parent = roads
		if instead then
			clearOut(goes, instead)
		end
		local others: { [string]: any } = {}
		putIn(built, folder, function(i: number, b: any)
			breathe()
			if i % 5 == 1 then
				goOn()
				progress("place", i, #built, "")
			end
			local one = names[b.rec.id]
			if one then
				b.model:SetAttribute(OF, id)
				b.model:SetAttribute(WAYS, table.concat(one.ways, " "))
				b.model:SetAttribute(AS, printOf(b.rec))
				b.model.Name = if one.name ~= "" then one.name else b.model.Name
			else
				others[b.rec.id] = true
			end
		end)
		if instead then
			clearFolder(instead, folder, id)
		end
		-- (the ground, before anything that stands on it is laid)
		result.ground = if ground then Ground.apply(ground, function()
			goOn()
			breathe()
		end) else nil
		Street.settle(if ground then built else {})
		-- (and the tram lines whose poles or wires are in the new streets' way)
		local sure, hit = pcall(AddOnBuild.inWay, built, others)
		for on in if sure then hit else {} do
			others[on] = true
		end
		if next(others) then
			local _, _, laid = AddOnBuild.follow(others)
			along = laid
		end
		if clearing then
			Tunnels.apply(clearing)
		end

		-- what stands on them, each where the plan has it, by what the panel builds it with; what's there of yours stays
		local stands = {}
		for _, s in plan.stops do
			table.insert(stands, { what = s.kind, one = s, name = s.name })
		end
		for _, l in plan.lights do
			table.insert(stands, { what = "Traffic Lights", one = l, name = "Traffic lights" })
		end
		for _, s in plan.signs do
			table.insert(stands, { what = s.kind, one = s, name = s.kind, sign = true })
		end
		local stood: { any } = {}
		local function stand(i: number, x: any)
			goOn()
			breathe()
			progress("lights", i, #stands, x.name or x.what)
			local own = over(base, x.one.set)
			local ok, rec = pcall(function(): any
				return if x.sign then AddOnBuild.sign(quiet, x.what, x.at, nil, own, true)
					elseif x.what == "Traffic Lights" then AddOnBuild.light(quiet, x.at, nil, own, true)
					else AddOnBuild.stop(quiet, x.what, x.at, nil, own, true)
			end)
			if ok and rec and rec.model then
				rec.model.Parent = folder
				table.insert(stood, x)
				local kind = if x.sign then "signs" elseif x.what == "Traffic Lights" then "lights" else "stops"
				result[kind] += 1
			else
				local why = tostring(rec)
				local already = string.find(why, "there already", 1, true) ~= nil
				for _, o in if already then stood else {} do
					-- (two of the plan's at one intersection: it has them)
					if o.what == x.what and (o.at - x.at).Magnitude < 80 then
						return
					end
				end
				local broke = string.match(why, "^[%w_.]+:%d+: ") or string.find(why, "attempt to", 1, true)
				leave(if broke then "couldn't be worked out there" else string.gsub(string.gsub(why, "^%u%l", string.lower), "%.$", "") :: any, x.name or x.what, x.at, {},
					if already then nil else true)
			end
		end
		for _, x in stands do
			x.at = at + Vector3.new(x.one.at[1], x.one.at[2], x.one.at[3])
		end
		if #stands > 0 then
			goOn()
			AddOnBuild.several(quiet, "Build What Stands There", function()
				AddOnBuild.among(stands, function()
					for i, x in stands do
						stand(i, x)
					end
				end)
			end)
		end
		saved = keep(id, options, plan, at, result.built + kept)
		if options.also then
			CityBuild.beside(folder, options.also)
		end
		-- (what stands away from its streets, on the ground there is by now)
		if #(plan.furniture or {}) > 0 then
			local loose, list = Instance.new("Folder"), {}
			loose.Name = "Street Furniture"
			for i, x in plan.furniture do
				list[i] = { kind = x.kind, at = at + Vector3.new(x.at[1], x.at[2], x.at[3]), look = x.look, set = over(base, x.set) }
			end
			result.furniture += Furniture.scatter(loose, list, at.Y - 0.1)
			loose:SetAttribute(BESIDES, true)
			loose.Parent = folder
		end
		if ui.nodes then
			ui.nodes()
		end
		-- (the last chance: once this step is done it's there, and Undo takes it back)
		goOn()
	end)
	progress("look", #built, #built, "")
	result.over = if plan.furnished then plan.furnished.over else 0
	local own: any = {}
	for _, b in built do
		own[b.model] = if names[b.rec.id] then true else nil
	end
	result.furniture += #Furniture.along(own)
	if #along > 0 then
		AddOnBuild.made({ record = ui.batch, setStatus = quiet.setStatus }, along)
	end
	for _, thing in folder:GetChildren() do
		breathe()
		for _, d in thing:GetDescendants() do
			result.parts += if d:IsA("BasePart") then 1 else 0
		end
	end
	-- (it's built: whatever's the matter with something of somebody's there doesn't stop it any more)
	local met, looked = 0, nil :: any
	for _, b in built do
		local its = if instead and b.rec.model then b.rec.model:GetAttribute(OF) == instead.id else false
		met += if names[b.rec.id] or its then 0 else 1
	end
	local sure, round = pcall(lookRound, built, names, recs, folder)
	looked = if sure then round else { things = {}, deep = {}, open = {}, twice = {} }
	result.there = { met = met, things = {}, deep = #looked.deep, open = #looked.open, twice = #looked.twice }
	for i, x in looked.twice do
		if i <= MOST_SAID then
			leave(string.format("lies right on a road that was there, for about %d studs: delete the one you don't want", math.round(x.by / 5) * 5), x.name, x.at, {})
		end
	end
	for i, x in looked.things do
		table.insert(result.there.things, x.inst)
		if i <= MOST_SAID then
			leave(string.format("is yours, and stands on %s now: move one of them", if x.on ~= "" then x.on else "a street with no name"), x.inst.Name, x.at, {})
		end
	end
	for i, x in looked.deep do
		if i <= MOST_SAID then
			leave(string.format("lies under the ground there, by up to %d studs", math.ceil(x.by)), x.name, x.at, {})
		end
	end
	Config.Selection:Set({ folder })
	for _, city in CityBuild.cities() do
		result.city = if city.id == id then city else result.city
	end
	result.seconds = os.clock() - started
	return result
end

function CityBuild.build(ui: any, plan: any, options: any?): any
	local result: any = nil
	-- (in the middle of a road too, but only for this: what else runs in those frames goes on as ever)
	local mine, before = coroutine.running(), Config.rest
	local ok, why = pcall(function()
		result = Config.during(function()
			Config.rest = before
		end, function(): any
			Config.rest = function()
				if coroutine.running() == mine then
					breathe()
				end
			end
			return Config.breatheEvery(OFTEN, function(): any
				return make(ui, plan, options or {})
			end)
		end)
	end)
	CurveFit.forget()
	if ok then
		return result
	elseif why == STOP then
		return { cancelled = true }
	end
	error(why, 0)
end

function CityBuild.said(result: any): string
	if result.cancelled then
		return "Cancelled: nothing was changed."
	end
	local with = {}
	for _, x in {
		{ "lights", "set%s of traffic lights" }, { "signs", "sign%s" }, { "stops", "bus stop%s" }, { "furniture", "piece%s of street furniture" },
	} do
		local n = result[x[1]] or 0
		if n > 0 then
			table.insert(with, n .. " " .. string.format(x[2], if n == 1 then "" else "s"))
		end
	end
	local bad = 0
	for _, l in result.left do
		bad += if l.bad then 1 else 0
	end
	local there = result.there or { met = 0, things = {}, deep = 0, open = 0, twice = 0 }
	local function many(n: number, one: string, more: string): string
		return if n == 1 then one else string.format("%d %s", n, more)
	end
	-- (of what's left of the ground as it was, each street may have something of its own: the first two)
	local ground = result.ground
	if ground and #ground.left > 2 then
		ground = table.clone(ground)
		ground.left = { ground.left[1], ground.left[2], string.format("And %d more like that.", #ground.left - 2) }
	end
	local function commas(v: number): string
		return (string.gsub(tostring(v), "^(%d+)(%d%d%d)$", "%1,%2"))
	end
	return string.format("Built %s%s%s.%s%s%s%s%s%s%s%s%s",
		if result.built == result.of then "all " .. result.of .. " streets" else string.format("%d of %d streets", result.built, result.of),
		if #with > 0 then ", " .. table.concat(with, ", ", 1, math.max(#with - 1, 1)) .. (if #with > 1 then " and " .. with[#with] else "") else "",
		string.format(", %d parts", result.parts),
		if (result.over or 0) > 0 then string.format(" No more than %s trees, lamps, benches and the like are built: the map has %s more.",
			commas(CITY.MOST_FURNITURE), commas(result.over)) else "",
		if result.kept > 0 then string.format(" %d street%s you've changed %s left alone.", result.kept, if result.kept == 1 then "" else "s",
			if result.kept == 1 then "was" else "were") else "",
		if bad > 0 then string.format(" %d thing%s couldn't be built: see What's Left Out.", bad, if bad == 1 then "" else "s") else "",
		if there.met > 0 then string.format(" %s of yours that %s there already now meet%s its streets.", many(there.met, "A road", "roads"),
			if there.met == 1 then "was" else "were", if there.met == 1 then "s" else "") else "",
		if there.twice > 0 then string.format(" %s right on roads that were there: see What's Left Out.", many(there.twice, "One street lies", "streets lie")) else "",
		if #there.things > 0 then string.format(" %s of yours stand%s on its streets: nothing was taken away, see What's Left Out.",
			many(#there.things, "Something", "things"), if #there.things == 1 then "s" else "") else "",
		if there.deep > 0 then string.format(" The ground lies over %s: build it higher, or lower the ground there.", many(there.deep, "one street", "streets")) else "",
		if there.open > 0 then string.format(" There's no ground under %s: %s, or pick a spot with more room.", many(there.open, "one street", "streets"),
			if result.terrain then "set Ground Under Roads to Leave It and turn Ground on" else "turn Ground on") else "",
		if ground then Ground.describe(ground) else "")
end

function CityBuild.takeOut(ui: any, city: any): number
	local recs, tracks = RoadData.storedRoads(), RoadData.storedTracks()
	local goes, n = {}, 0
	for _, rec in roadsOf(recs, city) do
		goes[rec.id] = rec
		n += 1
	end
	local close = besides(goes, recs, city)
	for id in goes do
		recs[id] = nil
	end
	local built = if #close > 0 then (Network.buildSeveral(close, recs, tracks)) else {}
	local groundOf = groundFor(built, goes, recs, tracks)
	local ground: any = if groundOf then groundOf() else nil
	ui.batch("Take Out City", function()
		clearOut(goes, city, function(id: string): boolean
			return recs[id] ~= nil or tracks[id] ~= nil
		end)
		putIn(built, nil, function() end)
		if ground then
			Ground.apply(ground, breathe)
		end
		local again = {}
		for _, b in built do
			again[b.rec.id] = true
		end
		if next(again) then
			AddOnBuild.follow(again)
		end
		clearFolder(city, workspace:FindFirstChild(Config.ROADS_FOLDER), nil)
		if ui.nodes then
			ui.nodes()
		end
	end)
	return n
end

return CityBuild
