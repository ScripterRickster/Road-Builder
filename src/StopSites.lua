--[[
	StopSites: Where stops go (see Stops), looked at on what's built, in the world's own frame: a station's platforms beside a
	railway track, a tram stop's beside a tram line's tracks, a bus stop beside a road. Each (StopSites.station, tram, bus) gives
	its plan, or nil and why there's no room for it there. What a click is on to put one by: StopSites.host. And what the
	stations along a track mean for the track itself, for its own build (StopSites.along): where it lies level, and nothing
	else stands beside it.

	A platform: { line (points on its floor, along its track's middle), x0, x1 (where it reaches from and to, out to the line's
	right; x0 the nearer to the track), between (a track along both its sides), down (how far its walls go below its floor),
	columns (where it stands on those instead: { at (its floor there), low }), ends = { start, finish } (each { kind (Ramps,
	Stairs, None), run (how long), low (the height it comes down to), line (a ramp's own) }), building (a station's, behind it: see
	OwnStops) }. Where the whole stop is a model of your own (whole, see OwnStops), a platform is only where that stands: { x0, x1,
	frame (the middle of its front, on the ground, its front -z), ground(q) (how high the ground lies at plan point q) }.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local BankLevels = require(script.Parent.BankLevels)
local Crossings = require(script.Parent.Crossings)
local Driveways = require(script.Parent.Driveways)
local Furniture = require(script.Parent.Furniture)
local Street = require(script.Parent.Street)
local Mirror = require(script.Parent.Mirror)
local OwnModels = require(script.Parent.OwnModels)
local OwnStops = require(script.Parent.OwnStops)
local Rails = require(script.Parent.Rails)
local RailWorks = require(script.Parent.RailWorks)
local RoadData = require(script.Parent.RoadData)
local Switches = require(script.Parent.Switches)
local TramRoutes = require(script.Parent.TramRoutes)
local Trams = require(script.Parent.Trams)

local DEFAULTS = Config.DEFAULTS
local lineOf, lineAlong, nearestOn = TramRoutes.lineOf, TramRoutes.along, TramRoutes.nearestOn

local StopSites: any = {}

-- how far out from its track's middle a train (or a tram) reaches, in gauges, and how far off that a platform's edge stands;
-- how high over the ground a platform is solid down to it, and how low one over it may come; how long a ramp is for each stud it
-- falls, and a stair; how near a click has to be to a track; how near an open end, or a crossing, a platform may come
local TRAIN, TRAM, GAP = 1.05, 0.92, 0.45
local SOLID, LEAST = 16, 0.15
local RAMP, STEP, TREAD = 6, 0.9, 1.2
local NEAR, END, CLEAR = 12, 3, 3
StopSites.STEP, StopSites.TREAD = STEP, TREAD

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end
local function get(set: any, key: string): any
	local v = set[key]
	return if v == nil then DEFAULTS[key] else v
end
local function number(set: any, key: string, least: number, most: number): number
	return math.clamp(tonumber(get(set, key)) or DEFAULTS[key], least, most)
end
StopSites.get, StopSites.number = get, number

-- How long a station with settings `set` is, how wide its platforms are, and the model all of it is, if one is.
local function sizes(set: any): (number, number, any)
	local whole = OwnStops.whole("Station", set)
	if whole then
		return whole.long, whole.behind, whole
	end
	local own = OwnStops.floor(set)
	return number(set, "StationLength", 12, 2000), if own then own.wide else number(set, "StationWidth", 3, 100), nil
end

-- Whether road c has a driveway on `side` anywhere from s0 to s1 along it.
local function driveway(c: any, side: number, s0: number, s1: number): boolean
	for _, d in Driveways.taken(c, side) do
		for lap = if c.hp.closed then -1 else 0, if c.hp.closed then 1 else 0 do
			if s1 + lap * c.hp.total > d[1] and s0 + lap * c.hp.total < d[2] then
				return true
			end
		end
	end
	return false
end

-- Where a stop put at q really stands, to keep it by (moved, it's by that): s along hp (a road's or a track's path), x out to its
-- right. pr: where q lies along that (see its project).
local function standing(hp: any, q: any, pr: any, s: number, x: number): any
	if math.abs(s - pr.s) < 0.05 and math.abs(x - pr.lateral) < 0.05 then
		return q
	end
	local at, sg = hp.point(if hp.closed then s % hp.total else s)
	return at + flat(sg.r).Unit * x + Vector3.new(0, math.clamp(q.Y - pr.foot.Y, -3, 3), 0)
end

-- Where something straight, `long` along, stands beside a line with its middle by s: at(s) gives that line's points, out(d) the
-- way out from it toward the thing, square to the way d it runs. Returns the middle (on the line), that way out, how far out from
-- there it has to be for none of the line to come past it, and how far the line falls back from it at the most.
local function beside(at: (number) -> any, s: number, long: number, out: (any) -> any): (any, any, number, number)
	local mid = at(s)
	local d = flat(at(s + 1) - at(s - 1)).Unit
	local r = out(d)
	local most, least = 0, 0
	for u = -long / 2 - 1, long / 2 + 1, math.max(long / 24, 1) do
		local v = at(s + u) - mid
		if math.abs(v:Dot(d)) <= long / 2 + 0.5 then
			most, least = math.max(most, v:Dot(r)), math.min(least, v:Dot(r))
		end
	end
	return mid, r, most, most - least
end

--------------------------------------------------------------------------------
-- Stations along a track
--------------------------------------------------------------------------------

-- Every station's record there is.
function StopSites.stations(): { any }
	local list = {}
	for _, rec in AddOns.stored("stop") do
		if rec.name == "Station" and #rec.points > 0 then
			table.insert(list, rec)
		end
	end
	return list
end

-- How far along track T (as laid out) station rec's platforms reach: from, to; nil where the track's too short for one. Moved
-- along off an open end; a track moved from under it takes it along (see AddOns: at).
local function range(T: any, rec: any): (number?, number?)
	local hp = T.hp
	local q = rec.points[1]
	if Mirror.active then
		q = Mirror.point(q)
	end
	local pr = hp.project(q)
	local s = pr.s
	local was = type(rec.at) == "table" and rec.at[1]
	if not rec.moved and was and was.id == rec.host and flat(q - pr.foot).Magnitude > T.L.half + 4 then
		s = math.clamp(tonumber(was.s) or s, 0, hp.total)
	end
	local long, _, whole = sizes(rec.settings)
	local room = if hp.closed then 0.8 * hp.total else hp.total - 2 * END
	if whole and long > room then
		return nil, nil
	end
	long = math.min(long, room)
	if long < 12 and not whole then
		return nil, nil
	end
	if not hp.closed then
		s = math.clamp(s, END + long / 2, hp.total - END - long / 2)
	end
	return s - long / 2, s + long / 2
end
StopSites.range = range

-- How far out from the middle of the outermost of track T's tracks a platform's edge stands, from s0 to s1 along it: past a
-- train, and more beside a bend (a long car's middle swings to its inside, its ends to its outside).
local function clearance(T: any, s0: number, s1: number): number
	local bend = 0
	for s = s0, s1 - 20, 10 do
		local _, a = T.hp.point(s)
		local _, b = T.hp.point(s + 20)
		bend = math.max(bend, math.acos(math.clamp(flat(a.d).Unit:Dot(flat(b.d).Unit), -1, 1)) / 20)
	end
	return TRAIN * T.L.gauge + GAP + math.min(200 * bend, 1.5)
end

-- What stations (see StopSites.stations) stand along track T: { { from, to } } along it, their ramps with them, each with floor
-- ({ from, to }: their platforms alone), sides ({ [1], [-1] }: how far out the back of the platform on that side of it is;
-- nil: none there) and yours (its Model, where it's a model of yours, or its platforms' floor is: as straight as you made that, however
-- the track bends).
function StopSites.along(stations: { any }, T: any): { any }
	local out = {}
	for _, rec in stations do
		if rec.host == T.rec.id then
			local s0, s1 = range(T, rec)
			if s0 and s1 then
				local which = get(rec.settings, "StationSides")
				local hand = if Mirror.active then -1 else 1
				local _, wide, whole = sizes(rec.settings)
				local far = T.L.centers[#T.L.centers] + clearance(T, s0, s1) + wide
				-- (its ramps as they were built)
				local was = type(rec.at) == "table" and rec.at[1] or {}
				table.insert(out, {
					s0 - 1 - (tonumber(was.before) or 0), s1 + 1 + (tonumber(was.after) or 0), floor = { s0 - 1, s1 + 1 },
					yours = if whole or OwnStops.floor(rec.settings) then rec.model else nil,
					sides = {
						[hand] = if which == "Both Sides" or which == "Right Side" then far else nil,
						[-hand] = if which == "Both Sides" or which == "Left Side" then far else nil,
					},
				})
			end
		end
	end
	return out
end

-- Where a track lies level though it's banked: over its bridges and through its tunnels (see RailWorks.level), and along its
-- stations.
function StopSites.level(stations: { any }, T: any, exclude: { any }): { any }
	local out = RailWorks.level(T, exclude)
	for _, r in StopSites.along(stations, T) do
		table.insert(out, { r.floor[1] - 4, r.floor[2] + 4 })
	end
	return out
end

-- Where a bridge's deck under track T is open to its platforms: `openings` (see Switches.new's: { [1] = { { from, to } }, [-1] })
-- with those; nil where there's none.
function StopSites.openings(platforms: { any }, openings: any): any
	local out = openings
	for _, r in platforms do
		for _, side in { 1, -1 } do
			if r.sides[side] then
				if out == openings then
					out = if openings then table.clone(openings) else {}
					out[1], out[-1] = table.clone(out[1] or {}), table.clone(out[-1] or {})
				end
				table.insert(out[side], { r.floor[1], r.floor[2] })
			end
		end
	end
	return out
end

--------------------------------------------------------------------------------
-- What's there
--------------------------------------------------------------------------------

-- What stops are laid on, as built: { recs, R (see TramRoutes), lines (the tram lines), G (see Trams.ground), track(id) (a
-- railway track's context, and its crossings), tracks() (every one's record), way(line) (see Trams.way) }. (A preview's has
-- rays of its own, and is a sample: see StopPreview.)
function StopSites.world(): any
	local recs = RoadData.storedRoads()
	local W: any = { recs = recs, R = TramRoutes.now(recs), lines = AddOns.stored("tram"), G = Trams.ground() }
	-- (one laid all along a road, and moved since: along the one it's on now)
	for _, line in W.lines do
		if line.moved and line.whole then
			line.whole = W.R.whole(line.points)
		end
	end
	local X: any, tracks: any, switches: any = nil, nil, nil
	function W.tracks(): any
		tracks = tracks or RoadData.storedTracks()
		return tracks
	end
	-- (what stands by the roads and tracks, and other lines' poles, for those of line `id` to keep off: see Stands)
	local posts: { any }? = nil
	function W.G.posts(id: string): { any }
		local function add(all: { any }, list: any, but: string?)
			for of, rec in list do
				if of ~= but and rec.stands then
					table.move(rec.stands, 1, #rec.stands, #all + 1, all)
				end
			end
		end
		if not posts then
			local all: { any } = {}
			add(all, recs)
			add(all, W.tracks())
			posts = all
		end
		local all = table.clone(posts :: any)
		add(all, W.lines, id)
		return all
	end
	local function look()
		if not X then
			local _, zones, flats = BankLevels.new(recs, {})
			local stations = StopSites.stations()
			switches = Switches.new(W.tracks())
			X = Crossings.new(recs, W.tracks(), zones, flats, function(T: any): { any }
				return StopSites.level(stations, T, { T.rec.model })
			end, switches)
			switches.trackOf = X.trackOf
		end
	end
	function W.track(id: string): (any, { any })
		if not W.tracks()[id] then
			return nil, {}
		end
		look()
		return X.trackOf(id), X.forTrack(id)
	end
	local ways: { [string]: any } = {}
	function W.way(line: any): (any, string?)
		if not ways[line.id] then
			local way, why = Trams.way(line, W.R, W.G)
			ways[line.id] = { way, why }
		end
		return ways[line.id][1], ways[line.id][2]
	end
	return W
end

-- Rays down (and up) past what a stop is built on: exclude: { what they never find }; nor the furniture along the streets, which makes way for it.
local function rays(exclude: { any }): any
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = Furniture.folders()
	table.move(exclude, 1, #exclude, #list + 1, list)
	for _, name in { Config.POINTS_FOLDER, Config.TEMPLATES_FOLDER } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(list, folder)
		end
	end
	params.FilterDescendantsInstances = list
	params.IgnoreWater = true
	local Y: any = {}
	-- (the first solid thing from q down, `far` studs at most: its height, and what it is)
	function Y.down(q: any, far: number): (number?, any)
		local from, left = q, far
		for _ = 1, 8 do
			local hit = workspace:Raycast(from, Vector3.new(0, -left, 0), params)
			if not hit then
				return nil, nil
			end
			if hit.Instance.CanCollide or hit.Instance:IsA("Terrain") then
				return hit.Position.Y, hit.Instance
			end
			left -= from.Y - hit.Position.Y + 0.01
			from = hit.Position - Vector3.new(0, 0.01, 0)
			if left <= 0 then
				return nil, nil
			end
		end
		return nil, nil
	end
	-- (what lies over q, less than `high` studs up)
	function Y.over(q: any, high: number): any
		local hit = workspace:Raycast(q, Vector3.new(0, high, 0), params)
		return hit and hit.Instance
	end
	return Y
end

StopSites.rays = rays

-- Whether part p, no plain block (a mesh, a union, a wedge), really reaches into the box `size` big at cf, not just the box round it: by lines through
-- that, each looked along both ways from outside of all of p. Where one comes into p, the other way comes out of it again.
function StopSites.reaches(p: any, cf: any, size: any): boolean
	local only = RaycastParams.new()
	only.FilterType = Enum.RaycastFilterType.Include
	only.FilterDescendantsInstances = { p }
	local far = (p.Position - cf.Position).Magnitude + (p.Size.Magnitude + size.Magnitude) / 2 + 1
	-- (how far along it each surface is that it comes to from outside)
	local function surfaces(from: any, way: any): { number }
		local list, on = {}, 0
		while #list < 12 and on < 2 * far do
			local hit = workspace:Raycast(from + way * on, way * (2 * far - on), only)
			if not hit then
				break
			end
			on = math.max((hit.Position - from):Dot(way), on) + 0.02
			table.insert(list, on - 0.02)
		end
		return list
	end
	local function through(at: any, way: any, half: number): boolean
		local into, back = surfaces(at - way * far, way), surfaces(at + way * far, -way)
		if #into == 0 or #back == 0 then
			return #into + #back > 0 and math.abs((into[1] or 2 * far - back[1]) - far) < half
		end
		-- (where they don't pair up, as with a mesh of several pieces: from the first to the last)
		local even = #into == #back
		for i = 1, if even then #into else 1 do
			local from, to = into[i] - far, far - back[if even then #back + 1 - i else 1]
			if from < half and to > -half then
				return true
			end
		end
		return false
	end
	local x, y, z = cf.XVector, cf.YVector, cf.ZVector
	if through(cf.Position, y, size.Y / 2) then
		return true
	end
	-- (a pole's: its middle will do)
	local overs = if size.X < 2 and size.Z < 2 then { 0 } else { -0.45, 0, 0.45 }
	for _, up in { -0.45, 0, 0.45 } do
		for _, over in overs do
			if through(cf * Vector3.new(over * size.X, up * size.Y, 0), z, size.Z / 2) or through(cf * Vector3.new(0, up * size.Y, over * size.Z), x, size.X / 2) then
				return true
			end
		end
	end
	return false
end

-- What `inst` is part of: a road or railway track ("road"), or nothing of this plugin's.
local function ownOf(inst: any): string?
	local m = inst
	while m and m ~= workspace do
		if m:GetAttribute(RoadData.DATA_ATTR) then
			return "road"
		end
		m = m.Parent
	end
	return nil
end

-- What the click at q is on, or right by, to put stop `what` by: the id of a railway track, a tram line or a road; nil and why
-- not.
function StopSites.host(W: any, what: string, q: any): (string?, string?)
	-- (on a deck, what's on it, not what passes under it: see TramRoutes.levels)
	local found: { any } = {}
	local function add(id: string, p: any, most: number)
		local off = flat(q - p).Magnitude
		if off < most and math.abs(p.Y - q.Y) < 8 then
			table.insert(found, { id = id, off = off, up = math.abs(p.Y - q.Y) })
		end
	end
	local function best(): string?
		local first = TramRoutes.levels(found)[1]
		return if first then first.id else nil
	end
	if what == "Station" then
		for id in W.tracks() do
			local T = W.track(id)
			if T then
				add(id, T.hp.project(q).foot, T.L.half + NEAR)
			end
		end
		return best(), "that isn't on a railway track (to lay one, set Build to Railway on the Build page)"
	elseif what == "Tram Stop" then
		for id, line in W.lines do
			local way = W.way(line)
			for _, t in if way then way.tracks else {} do
				local L = lineOf(t.pts)
				add(id, (lineAlong(L, nearestOn(L, q))), 30)
			end
		end
		return best(), "no tram line runs there (to lay one, set Build to Tram Line on the Build page)"
	end
	for _, f in W.R.locate(q) do
		local rec = W.recs[f.id]
		if rec and not rec.roundabout then
			return f.id, nil
		end
	end
	return nil, "that isn't on a road, or beside one"
end

-- The stops of kind `what` standing by `host` where one with settings `set`, put at q, would: that one's middle within their
-- length, on a side they have too; the nearest first. Where each stands: as it was laid last, along what it's by (at), unless it's
-- been moved by hand since: by what it's by now. All of them clear of an open end, as they're built.
function StopSites.there(W: any, what: string, host: string, q: any, set: any): { any }
	local found: { any } = {}
	local T = if what == "Station" then W.track(host) else nil
	local c = if what == "Bus Stop" then W.R.ctx(host) else nil
	local way = if what == "Tram Stop" and W.lines[host] then W.way(W.lines[host]) else nil
	-- (a tram line's tracks, and the one nearest to p)
	local lines: { any } = {}
	for i, t in if way then way.tracks else {} do
		lines[i] = lineOf(t.pts)
	end
	local function trackBy(p: any): number
		local best, least = 1, math.huge
		for i, L in lines do
			local off = flat(p - (lineAlong(L, nearestOn(L, p)))).Magnitude
			if off < least then
				best, least = i, off
			end
		end
		return best
	end
	-- (the middle of one `long` long put s along something `total` long)
	local function clear(s: number, long: number, total: number): number
		return if total < long + 4 then total / 2 else math.clamp(s, long / 2 + 2, total - long / 2 - 2)
	end
	local function busLength(of: any): number
		local whole = OwnStops.whole("Bus Stop", of)
		return math.max(number(of, "BusStopLength", 6, 400), if whole then whole.long + 1 else 0)
	end
	local function tramLength(of: any): number
		local whole = OwnStops.whole("Tram Stop", of)
		return if whole then whole.long else number(of, "TramStopLength", 8, 600)
	end
	for _, rec in AddOns.stored("stop") do
		local p = rec.points[1]
		if rec.name ~= what or not p or (if rec.moved then StopSites.host(W, what, p) else rec.host) ~= host then
			continue
		end
		local on = false
		local was: any = if not rec.moved and type(rec.at) == "table" then rec.at[1] else nil
		if T then
			local s0, s1 = range(T, rec)
			local n0, n1 = range(T, { points = { q }, settings = set, host = host })
			local s, total = if n0 and n1 then (n0 + n1) / 2 else T.hp.project(q).s, T.hp.total
			local a, b = get(rec.settings, "StationSides"), get(set, "StationSides")
			local sides = a == b or ((a == "Both Sides" or b == "Both Sides") and a ~= "Between Tracks" and b ~= "Between Tracks")
			on = sides and s0 ~= nil and s1 ~= nil
				and ((s >= s0 and s <= s1) or (T.hp.closed and ((s + total >= s0 and s + total <= s1) or (s - total >= s0 and s - total <= s1))))
		elseif c then
			local long = busLength(rec.settings)
			local a, b = c.hp.project(q), c.hp.project(p)
			local s, x = tonumber(was and was.s) or b.s, tonumber(was and was.x) or b.lateral
			local mid = if c.hp.closed then a.s else clear(a.s, busLength(set), c.hp.total)
			local d = math.abs(mid - s)
			on = (if c.hp.closed then math.min(d, c.hp.total - d) else d) <= long / 2 and (a.lateral >= 0) == (x >= 0)
		elseif #lines > 0 then
			local long = tramLength(rec.settings)
			local one = get(rec.settings, "TramStopSides") == "Clicked Side" and get(set, "TramStopSides") == "Clicked Side"
			local k = math.clamp(tonumber(was and was.k) or trackBy(p), 1, #lines)
			local total = lines[k].total
			local s = clear(tonumber(was and was.s) or nearestOn(lines[k], p), long, total)
			on = math.abs(clear(nearestOn(lines[k], q), tramLength(set), total) - s) <= long / 2 and (not one or k == trackBy(q))
		end
		if on then
			table.insert(found, rec)
		end
	end
	table.sort(found, function(a: any, b: any): boolean
		local x, y = (a.points[1] - q).Magnitude, (b.points[1] - q).Magnitude
		return if x ~= y then x < y else a.id < b.id
	end)
	return found
end

--------------------------------------------------------------------------------
-- Platforms
--------------------------------------------------------------------------------

-- How a platform ends: kind asked for; `floor` = the points of its floor's line on past that end (at the floor's height, as
-- the line runs on: far enough for the longest ramp there's room for), x0, x1: across it; low(q): the height of what's there
-- to come down to at plan point q (nil: nothing near); clear(line): whether nothing's in the way along it.
local function ending(kind: string, floor: any, x0: number, x1: number, low: (any) -> number?, clear: (number) -> boolean): any
	local L = lineOf(floor)
	local function at(run: number): (any, number?)
		local p, d = lineAlong(L, run)
		local r = flat(d).Unit:Cross(Vector3.yAxis)
		return p, low(p + r * ((x0 + x1) / 2))
	end
	local first, y0 = at(math.min(0.6, L.total / 2))
	if kind == "None" or L.total < 1 or not y0 or first.Y - y0 < LEAST or first.Y - y0 > SOLID then
		return { kind = "None" }
	end
	if kind == "Ramps" then
		local drop = first.Y - y0
		local run = 0
		for _ = 1, 3 do
			run = math.max(drop * RAMP, 3)
			if run > L.total then
				break
			end
			local _, y = at(run)
			if not y then
				break
			end
			-- (from the floor where the platform ends to what's there where the ramp does)
			drop = math.max(floor[1].Y - y, LEAST)
		end
		if run <= L.total and clear(run) then
			return { kind = "Ramps", run = run, low = floor[1].Y - drop, drop = drop }
		end
	end
	local drop = first.Y - y0
	local n = math.max(math.ceil(drop / STEP), 1)
	if n * TREAD <= L.total and clear(n * TREAD) then
		return { kind = "Stairs", run = n * TREAD, low = y0, drop = drop, steps = n }
	end
	return { kind = "None" }
end

-- The points of line `pts` from u0 to u1 along it, one at least every 8 studs.
local function stretch(L: any, u0: number, u1: number): { any }
	local out = {}
	local part = TramRoutes.part(L, u0, u1)
	for i, p in part do
		if i > 1 then
			local a = part[i - 1]
			local n = math.ceil((p - a).Magnitude / 8)
			for k = 1, n - 1 do
				table.insert(out, a:Lerp(p, k / n))
			end
		end
		table.insert(out, p)
	end
	return out
end

-- How far platform p's walls go down (or what columns it stands on instead), and how it ends (kind: see StationEnds), by the
-- ground Y finds (see rays): room: { start, finish } (how far there's room on past each end), before, after: its floor's line on
-- past them; clear(e, run). Kept in p.
local function settle(p: any, Y: any, kind: string, before: { any }, after: { any }, clear: (string, number) -> boolean)
	local L = lineOf(p.line)
	local deepest, open = 0, false
	local columns = {}
	local n = math.max(math.ceil(L.total / 10), 1)
	for i = 0, n do
		local q, d = lineAlong(L, L.total * i / n)
		local r = flat(d).Unit:Cross(Vector3.yAxis)
		for _, f in { 0.15, 0.85 } do
			local at = q + r * (p.x0 + (p.x1 - p.x0) * f)
			local y, inst = Y.down(at - Vector3.new(0, 0.2, 0), 400)
			local drop = if y then q.Y - y else 2
			deepest = math.max(deepest, drop)
			open = open or drop > SOLID or (inst ~= nil and ownOf(inst) ~= nil and drop > 3)
			if i % 2 == 0 and y and not ownOf(inst) then
				table.insert(columns, { at = at, low = y })
			end
		end
	end
	p.down = deepest + 0.6
	p.columns = if open then columns else nil
	local function low(q: any): number?
		return (Y.down(Vector3.new(q.X, L.pts[1].Y + 3, q.Z), 60))
	end
	p.ends = {
		start = ending(kind, before, -p.x0, -p.x1, low, function(run: number): boolean
			return clear("start", run)
		end),
		finish = ending(kind, after, p.x0, p.x1, low, function(run: number): boolean
			return clear("finish", run)
		end),
	}
	p.before, p.after = before, after
end

-- Station rec's plan: { T, s0, s1, platforms, notes }; nil and why not.
function StopSites.station(W: any, rec: any): (any, string?)
	local T, crossings = W.track(rec.host)
	if not T then
		return nil, "its railway track is gone"
	end
	local set, hp, L = rec.settings, T.hp, T.L
	local s0, s1 = range(T, rec)
	local long, wide, whole = sizes(set)
	if not s0 or not s1 then
		return nil, if whole then string.format("the track's too short for '%s' (%d studs long)", whole.name, math.ceil(long))
			else "the track's too short for a platform"
	end
	-- (clear of the roads crossing it)
	local before, after = if hp.closed then 120 else s0 - 0.5, if hp.closed then 120 else hp.total - s1 - 0.5
	for _, c in crossings do
		local ctx = W.R.ctx(c.road)
		if ctx then
			local s = Rails.along(hp, c.p, c.sT)
			local half = (ctx.W / 2 + (if ctx.sidewalk and (ctx.sidewalk[1] or ctx.sidewalk[-1]) then ctx.sidewalkW else 0)) / c.sin
				+ (L.half + wide) * math.sqrt(math.max(1 - c.sin * c.sin, 0)) / c.sin + CLEAR
			for _, lap in if hp.closed then { -hp.total, 0, hp.total } else { 0 } do
				local a, b = s + lap - half, s + lap + half
				if a < s1 and b > s0 then
					return nil, "a road crosses the track there: a platform has to be clear of a level crossing (a shorter one may fit: "
						.. "Platform Length)"
				elseif b <= s0 then
					before = math.min(before, s0 - b)
				else
					after = math.min(after, a - s1)
				end
			end
		end
	end
	-- (none in a tunnel of its own: its walls stand where they would)
	local tunnel = T.rec.model and T.rec.model:FindFirstChild("Tunnel", true)
	if tunnel then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { tunnel }
		for s = s0, s1, math.max((s1 - s0) / 12, 1) do
			local p = hp.point(if hp.closed then s % hp.total else s)
			if workspace:Raycast(p + Vector3.new(0, L.top + 1, 0), Vector3.new(0, 80, 0), params) then
				return nil, "it's in a tunnel there, with no room for platforms"
			end
		end
	end
	local floor = L.top + number(set, "StationHeight", 0, 30)
	local clear = clearance(T, s0, s1)
	local which = get(set, "StationSides")
	local spans = {}
	local n = #L.centers
	if which == "Between Tracks" then
		local pr = hp.project(rec.points[1])
		local best, least = nil, math.huge
		for j = 1, n - 1 do
			local a, b = L.centers[j] + clear, L.centers[j + 1] - clear
			local off = math.abs((a + b) / 2 - pr.lateral)
			if b - a >= 4 and off < least then
				best, least = { x0 = a, x1 = b, between = true }, off
			end
		end
		if not best then
			return nil, if n < 2 then "a platform between tracks takes two of them side by side (Tracks, Rail > Rails)"
				else string.format("its tracks lie too close for a platform between them: a Track Spacing of %d or more leaves room (Rail > Rails)",
					math.ceil(2 * clear + 8))
		end
		local own = whole or OwnStops.floor(set)
		if own then
			-- (one of your own: in the middle between them, if it fits)
			local spare = (best.x1 - best.x0 - wide) / 2
			if spare < 0 then
				return nil, string.format("'%s' is %.4g studs wide, and there's room for %.4g between the tracks: a Track Spacing of %d or more "
					.. "leaves enough (Rail > Rails)", (whole or own.own).name, wide, best.x1 - best.x0, math.ceil(2 * clear + wide))
			end
			best.x0, best.x1 = best.x0 + spare, best.x1 - spare
		end
		spans = { best }
	else
		for _, e in { 1, -1 } do
			if which == "Both Sides" or (which == "Right Side") == (e > 0) then
				local x0 = L.centers[if e > 0 then n else 1] + e * clear
				table.insert(spans, { x0 = x0, x1 = x0 + e * wide })
			end
		end
	end
	local Y = (W.rays or rays)({ T.rec.model, rec.model })
	local function pointAt(s: number, x: number): any
		local p, sg = hp.point(if hp.closed then s % hp.total else s)
		return p + flat(sg.r).Unit * x
	end
	-- (what's in the way of a platform from a to b along the track, x0 to x1 out; nil: nothing)
	local function inWay(a: number, b: number, x0: number, x1: number, high: number): string?
		local m = math.max(math.ceil((b - a) / 6), 1)
		for i = 0, m do
			for f = 0, 2 do
				local q = pointAt(a + (b - a) * i / m, x0 + (x1 - x0) * f / 2) + Vector3.new(0, high, 0)
				for id in W.tracks() do
					local O = if id ~= rec.host then W.track(id) else nil
					local pr = if O then O.hp.project(q) else nil
					if pr and math.abs(pr.foot.Y - q.Y) < 12 and flat(q - pr.foot).Magnitude < math.abs(pr.lateral) + 1 then
						for _, c in O.L.centers do
							if math.abs(pr.lateral - c) < TRAIN * O.L.gauge + 0.3 then
								return "another track runs there"
							end
						end
					end
				end
				for _, on in W.R.locate(q) do
					if on.off <= 0.3 and math.abs((W.R.ctx(on.id).hp.point(on.s)).Y - q.Y) < 6 then
						return "a road runs there"
					end
				end
				if Y.over(q + Vector3.new(0, 0.6, 0), 9.5) then
					return "there isn't room over it: a tunnel, or something low, lies there"
				end
				local y, inst = Y.down(q + Vector3.new(0, 10, 0), 9.6)
				if y then
					return if inst:IsA("Terrain") then "the ground rises over it there" else string.format("%s stands there", inst.Name)
				end
			end
		end
		return nil
	end
	local platforms, why = {}, nil
	local kind = get(set, "StationEnds")
	local function line(x: number): (number) -> any
		return function(s: number): any
			return pointAt(if hp.closed then s else math.clamp(s, 0, hp.total), x)
		end
	end
	local mid = (s0 + s1) / 2
	if whole then
		-- (one model each side, straight, as near as leaves the trains room all along it)
		for _, sp in spans do
			local e = if sp.x1 > sp.x0 then 1 else -1
			local at, r, more = beside(line(sp.x0), mid, long, function(d: any): any
				return d:Cross(Vector3.yAxis) * e
			end)
			local x0, x1 = sp.x0 + e * more, sp.x1 + e * more
			local blocked = inWay(s0, s1, x0, x1, 0.6)
			if blocked then
				why = blocked
			else
				local q = at + r * more
				local y = q.Y - 0.05
				table.insert(platforms, {
					x0 = x0, x1 = x1, between = sp.between, ends = { start = {}, finish = {} },
					frame = CFrame.lookAt(Vector3.new(q.X, y, q.Z), Vector3.new(q.X, y, q.Z) - r),
					ground = function(v: any): number?
						return (Y.down(Vector3.new(v.X, y + 0.2, v.Z), 60))
					end,
				})
			end
		end
		spans = {}
	end
	for _, sp in spans do
		local blocked = inWay(s0, s1, sp.x0, sp.x1, floor)
		if blocked then
			why = blocked
			continue
		end
		local function floorLine(a: number, b: number): { any }
			local pts = if b - a > 0.2 then Rails.lineBetween(hp, 0, a, b) else {}
			for i, p in pts do
				pts[i] = p + Vector3.new(0, floor, 0)
			end
			return pts
		end
		local p: any = { x0 = sp.x0, x1 = sp.x1, between = sp.between, line = floorLine(s0, s1) }
		local back = floorLine(s0 - math.min(before, 100), s0)
		local turned = {}
		for i = #back, 1, -1 do
			table.insert(turned, back[i])
		end
		settle(p, Y, kind, turned, floorLine(s1, s1 + math.min(after, 100)), function(e: string, run: number): boolean
			local a, b = if e == "start" then s0 - run else s1, if e == "start" then s0 else s1 + run
			return inWay(a, b, sp.x0, sp.x1, floor) == nil
		end)
		table.insert(platforms, p)
	end
	if #platforms == 0 then
		return nil, tostring(why)
	end
	local notes = {}
	if why then
		table.insert(notes, "one side was left out: " .. why)
	end
	local house = if whole then nil else OwnModels.of("Building", set)
	if house then
		-- (behind the platform on its side, or behind the only one there is; its floor on with that one's)
		local want = get(set, "StationBuildingSide")
		local put: string?, built = nil, false
		for _, p in platforms do
			local e = if p.x1 > p.x0 then 1 else -1
			if p.between or not (#platforms == 1 or want == "Both Sides" or (want == "Right Side") == (e > 0)) then
				continue
			end
			local back = p.x1 + e * OwnStops.GAP
			local at, r, more, fall = beside(line(back), mid, house.long, function(d: any): any
				return d:Cross(Vector3.yAxis) * e
			end)
			local blocked = inWay(mid - house.long / 2, mid + house.long / 2, back + e * more, back + e * (more + house.behind), floor)
			local q = at + r * more + Vector3.new(0, floor, 0)
			local frame = CFrame.lookAt(q, q - r)
			local deepest = 0
			for i = -1, 1 do
				for f = 0, 1, 0.5 do
					local v = frame * Vector3.new(i * house.long / 2, 0, f * house.behind)
					local y = Y.down(v - Vector3.new(0, 0.2, 0), 60)
					deepest = math.max(deepest, if y then v.Y - y else 60)
				end
			end
			if blocked or deepest > SOLID then
				put = put or blocked or "the ground lies too far below for it there"
			else
				built = true
				p.building = {
					own = house, frame = frame, long = house.long, deep = house.behind, back = fall + 0.5, down = deepest + 0.6,
					from = mid - house.long / 2 - s0, to = mid + house.long / 2 - s0,
				}
			end
		end
		if not built then
			table.insert(notes, "without its building: " .. (put or "a platform between tracks has no room for one behind it"))
		end
	end
	local first, last = 0, 0
	for _, p in platforms do
		first, last = math.max(first, p.ends.start.run or 0), math.max(last, p.ends.finish.run or 0)
	end
	rec.at = { { id = rec.host, s = (s0 + s1) / 2, before = first, after = last } }
	do
		local q = rec.points[1]
		local pr, most = hp.project(q), T.L.half + NEAR
		rec.points = { standing(hp, q, pr, (s0 + s1) / 2, math.clamp(pr.lateral, -most, most)) }
	end
	return {
		T = T, s0 = s0, s1 = s1, platforms = platforms, whole = whole, note = if #notes > 0 then table.concat(notes, "; ") else nil,
	}, nil
end

-- Tram stop rec's plan: { platforms (each with stop: whether traffic passes behind it, on the road), whole, notes }; nil and why
-- not.
function StopSites.tram(W: any, rec: any): (any, string?)
	local line = W.lines[rec.host]
	if not line then
		return nil, "its tram line is gone"
	end
	local way, reason = W.way(line)
	if not way then
		return nil, reason
	end
	local set, G, R = rec.settings, W.G, W.R
	local gauge = math.max(tonumber(line.settings.TramGauge) or 5, 1)
	local whole = OwnStops.whole("Tram Stop", set)
	local own = if whole then nil else OwnStops.floor(set)
	local long = if whole then whole.long else number(set, "TramStopLength", 8, 600)
	local wide = if whole then whole.behind elseif own then own.wide else number(set, "TramStopWidth", 3, 40)
	local high = number(set, "TramStopHeight", 0.1, 2.9)
	-- (where it is on each track: beside where it was put; along with a line moved from under it)
	local lines, near = {}, {}
	local q = rec.points[1]
	local first, least = 1, math.huge
	for i, t in way.tracks do
		lines[i] = lineOf(t.pts)
		near[i] = nearestOn(lines[i], q)
		local off = flat(q - (lineAlong(lines[i], near[i]))).Magnitude
		if off < least then
			first, least = i, off
		end
	end
	local was = type(rec.at) == "table" and rec.at[1]
	if not rec.moved and least > 30 and was then
		first = math.clamp(tonumber(was.k) or first, 1, #lines)
		local p, d = lineAlong(lines[first], math.clamp(tonumber(was.s) or 0, 0, lines[first].total))
		q = p + flat(d).Unit:Cross(Vector3.yAxis) * (tonumber(was.x) or 0)
		for i, L in lines do
			near[i] = nearestOn(L, q)
		end
	end
	do
		local L = lines[first]
		local p, d = lineAlong(L, near[first])
		rec.at = { { id = rec.host, s = near[first], k = first, x = flat(q - p):Dot(flat(d).Unit:Cross(Vector3.yAxis)) } }
		-- (kept by where it stands: clear of its line's ends)
		local u = if L.total < long + 4 then near[first] else math.clamp(near[first], 2 + long / 2, L.total - 2 - long / 2)
		rec.points = { if math.abs(u - near[first]) > 0.05 then q + (lineAlong(L, u)) - p else q }
	end
	local both = get(set, "TramStopSides") ~= "Clicked Side"
	-- (left: why one side was left out)
	local platforms, left = {}, nil
	for i, L in lines do
		if i ~= first and not both then
			continue
		end
		if L.total < long + 4 then
			return nil, "the tram line's too short for a platform there"
		end
		local u = math.clamp(near[i], 2 + long / 2, L.total - 2 - long / 2)
		local u0, u1 = u - long / 2, u + long / 2
		-- (straight enough)
		local _, d0 = lineAlong(L, u0)
		local before, turned, tight = flat(d0).Unit, 0, false
		for v = u0 + 6, u1, 6 do
			local _, d = lineAlong(L, v)
			local turn = math.acos(math.clamp(before:Dot(flat(d).Unit), -1, 1))
			turned, before = turned + turn, flat(d).Unit
			tight = tight or turn > math.rad(6)
		end
		if tight or turned > math.rad(35) then
			return nil, "the tracks turn too tightly there"
		end
		local p, d = lineAlong(L, u)
		local r = flat(d).Unit:Cross(Vector3.yAxis)
		-- (the road it runs along, and how far that reaches past the platform's edge on the side its trams' doors are)
		local at: any = nil
		for _, f in R.locate(p) do
			at = at or (if table.find(line.on or {}, f.id) then f else nil)
		end
		local c = if at then R.ctx(at.id) else nil
		if not c then
			return nil, "no road is under the tracks there"
		elseif c.roundabout then
			return nil, "a roundabout has no room for one"
		end
		local other = lines[if i == 1 then 2 else 1]
		local out = 0
		if #lines == 2 then
			local v = flat(p - (lineAlong(other, nearestOn(other, p))))
			out = if v:Dot(r) >= 0 then 1 else -1
		else
			local v = flat(q - p):Dot(r)
			local _, sg = c.hp.point(at.s)
			local hand = Mirror.hand(c.rec.settings) * (if flat(sg.r):Dot(r) > 0 then 1 else -1)
			out = if math.abs(v) > 0.6 then (if v > 0 then 1 else -1) else hand
		end
		for _, m in R.meets(at.id) do
			local o = R.ctx(m.other)
			if o and math.abs(m.s - at.s) < long / 2 + o.W / 2 + 6 then
				return nil, string.format("an intersection is too near: it has to be %d studs or more from one (or shorter: Tram Platform Length)",
					math.ceil(long / 2 + o.W / 2 + 6))
			end
		end
		local _, sg = c.hp.point(at.s)
		local side = if flat(sg.r):Dot(r * out) > 0 then 1 else -1
		local edge = c.W / 2 - side * at.x
		local x0 = TRAM * gauge + GAP
		local room = edge - x0
		local walk = if c.sidewalk and c.sidewalk[side] then tonumber(c.sidewalkW) or 0 else 0
		local lane = math.clamp(tonumber(c.layout.laneW) or 11, 8, 12)
		local x1, island = 0, false
		if whole or own then
			-- (one of your own: as wide as it is)
			x1, island = x0 + wide, room >= lane + wide
		elseif room >= lane + 4 then
			x1, island = x0 + math.min(wide, room - lane), true
		else
			-- (to the curb, over what's left of the road there, and a little of the sidewalk)
			x1 = x0 + math.max(wide, room + (if walk > 0 then math.min(3, walk) else 0.3))
			if walk > 0 then
				x1 = math.min(x1, math.max(x0 + room + walk, x0 + 3))
			end
		end
		-- (why it can't stand on this side: a driveway behind it, a crosswalk through it, or something in its way)
		local why: string? = if not island and driveway(c, side, at.s - long / 2, at.s + long / 2) then "a driveway is there"
			else Street.inWay(c, at.s - long / 2, at.s + long / 2)
		if whole then
			-- (straight, as near as leaves the trams room all along it; on the road)
			local base, away, more = beside(function(v: number): any
				local at0, d1 = lineAlong(L, math.clamp(v, 0, L.total))
				return at0 + flat(d1).Unit:Cross(Vector3.yAxis) * (out * x0)
			end, u, long, function(d1: any): any
				return d1:Cross(Vector3.yAxis) * out
			end)
			-- (as high as the road is anywhere along its front: on a slope its feet reach down)
			local v = base + away * more
			local y = -math.huge
			local flatly = CFrame.lookAt(Vector3.new(v.X, 0, v.Z), Vector3.new(v.X, 0, v.Z) - away)
			for _, a in { -0.5, 0, 0.5 } do
				local q1 = flatly * Vector3.new(a * long, 0, 0.3)
				y = math.max(y, G.at(q1, p.Y) or -math.huge)
			end
			y = if y > -math.huge then y else p.Y
			local frame = flatly + Vector3.new(0, y, 0)
			local Y = (W.rays or rays)({ line.model, rec.model })
			for _, a in { -0.45, 0, 0.45 } do
				for _, b in { 0.3, wide / 2, wide - 0.2 } do
					local top, inst = Y.down(frame * Vector3.new(a * long, 9, b), 7.9)
					if top and inst then
						why = why or string.format(if ownOf(inst) then "the road's %s stands there" else "%s stands there", inst.Name)
					end
				end
			end
			left = left or why
			if not why then
				table.insert(platforms, {
					x0 = out * x0, x1 = out * x1, island = island, frame = frame,
					ground = function(q1: any): number?
						return (Y.down(Vector3.new(q1.X, y + 0.2, q1.Z), 20))
					end,
				})
			end
			continue
		end
		-- (its floor: over the road beside the track, and over the curb)
		local function floorOf(a: number, b: number): { any }
			local pts = stretch(L, a, b)
			for k, v in pts do
				local _, dir = lineAlong(L, a + (b - a) * (k - 1) / math.max(#pts - 1, 1))
				local rr = flat(dir).Unit:Cross(Vector3.yAxis)
				local y = G.at(v + rr * (out * (x0 + 0.3)), v.Y) or v.Y
				local over = if not island and walk > 0 then G.at(v + rr * (out * (x0 + room + math.min(walk / 2, 1.5))), v.Y) else nil
				pts[k] = Vector3.new(v.X, math.max(y + high, if over then over + 0.06 else -math.huge), v.Z)
			end
			return pts
		end
		-- (front: the end its trams pull up to, 1 the last of its line: they keep to the side of the road its traffic does)
		local plat: any = { x0 = out * x0, x1 = out * x1, line = floorOf(u0, u1), island = island, high = high,
			front = out * Mirror.hand(c.rec.settings) }
		local Y = (W.rays or rays)({ line.model, rec.model })
		for k, v in plat.line do
			-- (nothing in its way, on the sidewalk or the road, over its floor)
			local dir = if k < #plat.line then plat.line[k + 1] - v else v - plat.line[k - 1]
			local rr = flat(dir).Unit:Cross(Vector3.yAxis) * out
			for _, x in { x0 + 0.3, (x0 + x1) / 2, x1 - 0.2 } do
				local top, inst = Y.down(v + rr * x + Vector3.new(0, 8, 0), 7.9)
				if top and inst then
					why = why or string.format(if ownOf(inst) then "the road's %s stands there" else "%s stands there", inst.Name)
				end
			end
		end
		left = left or why
		if why then
			continue
		end
		local back = floorOf(math.max(u0 - 40, 0.2), u0)
		local reversed = {}
		for k = #back, 1, -1 do
			table.insert(reversed, back[k])
		end
		settle(plat, Y, "Ramps", reversed, floorOf(u1, math.min(u1 + 40, L.total - 0.2)), function(): boolean
			return true
		end)
		if plat.columns then
			return nil, "there's nothing beside the road there for it to stand on"
		end
		table.insert(platforms, plat)
	end
	if #platforms == 0 then
		return nil, tostring(left)
	end
	return { platforms = platforms, whole = whole, long = long, note = if left then "one side was left out: " .. left else nil }, nil
end

-- Bus stop rec's plan: { c (its road's context), s, side, dir (which way its traffic goes along the road), walk (its sidewalk's
-- width, 0: none), pad (a platform of its own, where there's no sidewalk, or not enough of one), front, deep (where its shelter
-- goes, out from the road's middle: its front, and how far back), whole (the model that's all of it) and stand(d) (where that
-- stands, d along the road from s: see a platform's frame), ground }; nil and why not.
function StopSites.bus(W: any, rec: any): (any, string?)
	local R, G, set = W.R, W.G, rec.settings
	local c = R.ctx(rec.host)
	if not c then
		return nil, "its road is gone"
	end
	local q = rec.points[1]
	local pr = c.hp.project(q)
	local s, x = pr.s, pr.lateral
	local was = type(rec.at) == "table" and rec.at[1]
	local walks = c.sidewalk or {}
	if not rec.moved and was and flat(q - pr.foot).Magnitude > c.W / 2 + (tonumber(c.sidewalkW) or 0) + 8 then
		s, x = math.clamp(tonumber(was.s) or s, 0, c.hp.total), tonumber(was.x) or x
	end
	local side = if x >= 0 then 1 else -1
	if c.twoWay == false and math.abs(x) < 0.5 then
		side = Mirror.hand(c.rec.settings)
	end
	local dir = if c.twoWay == false then 1 else side * Mirror.hand(c.rec.settings)
	local whole = OwnStops.whole("Bus Stop", set)
	local long = math.max(number(set, "BusStopLength", 6, 400), if whole then whole.long + 1 else 0)
	if not c.hp.closed then
		if c.hp.total < long + 4 then
			return nil, "the road's too short for one"
		end
		s = math.clamp(s, long / 2 + 2, c.hp.total - long / 2 - 2)
	end
	for _, m in R.meets(rec.host) do
		local o = R.ctx(m.other)
		if o and math.abs(m.s - s) < long / 2 + o.W / 2 + 4 then
			return nil, string.format("an intersection is too near: it has to be %d studs or more from one", math.ceil(long / 2 + o.W / 2 + 4))
		end
	end
	for _, z in R.shut(rec.host) do
		if s > z[1] - long / 2 and s < z[2] + long / 2 then
			return nil, "a roundabout has no room for one"
		end
	end
	local why = if driveway(c, side, s - long / 2, s + long / 2) then "a driveway is there"
		else Street.inWay(c, s - long / 2, s + long / 2)
	if why then
		return nil, why .. ": put it further along"
	end
	rec.at = { { id = rec.host, s = s, x = side * c.W / 2 } }
	rec.points = { standing(c.hp, q, pr, s, x) }
	local walk = if walks[side] then tonumber(c.sidewalkW) or 0 else 0
	local shelter = get(set, "BusStopShelter") == true
	local P: any = { c = c, s = s, side = side, dir = dir, walk = walk, long = long }
	local edge = c.W / 2
	if whole then
		-- (by the curb, facing the road: on the sidewalk, what's too deep for it on the ground behind; or on the ground)
		local Y = (W.rays or rays)({ rec.model })
		local function curb(v: number): any
			local at, sg = c.hp.point(if c.hp.closed then v % c.hp.total else math.clamp(v, 0, c.hp.total))
			return at + flat(sg.r).Unit * (side * edge)
		end
		P.edge, P.whole = edge, whole
		function P.stand(d: number): any
			local at, away, more = beside(curb, s + d, whole.long, function(way: any): any
				return way:Cross(Vector3.yAxis) * side
			end)
			local q = at + away * (more + 0.5)
			local near = R.height(rec.host, q) or at.Y
			local along = away:Cross(Vector3.yAxis)
			-- (as high as what it's on is anywhere along it: on a slope its feet reach down)
			local y = -math.huge
			for _, a in { -0.45, 0, 0.45 } do
				local v = at + along * (a * whole.long)
				if walk > 0 then
					local v1 = v + away * (more + math.min(walk / 2, 1.5))
					y = math.max(y, G.at(v1, R.height(rec.host, v1) or near) or -math.huge)
				else
					-- (the ground there, no higher than a step over the road)
					for _, f in { 0, 0.5, 1 } do
						local v1 = v + away * (more + 0.5 + whole.behind * f)
						local by = R.height(rec.host, v1) or near
						y = math.max(y, Y.down(Vector3.new(v1.X, by + 1.2, v1.Z), 12) or -math.huge)
					end
				end
			end
			y = if y > -math.huge then y else near - 0.1
			P.level = y
			return CFrame.lookAt(Vector3.new(q.X, y, q.Z), Vector3.new(q.X, y, q.Z) - away)
		end
		function P.ground(v: any): number?
			return (Y.down(Vector3.new(v.X, (P.level or v.Y) + 0.2, v.Z), 20))
		end
		return P, nil
	end
	-- (the road's edge, out to its right, as points at the floor's height: `up` over what G finds `at` studs out)
	local function edgeLine(out: number, a: number, b: number, up: number, at: number): { any }
		local pts = {}
		local n = math.max(math.ceil((b - a) / 6), 1)
		for i = 0, n do
			local p, sg = c.hp.point(a + (b - a) * i / n)
			local r = flat(sg.r).Unit * side
			local v = p + r * out
			local q = p + r * at
			local near = R.height(rec.host, q) or p.Y
			local y = G.at(q, near) or near
			table.insert(pts, Vector3.new(v.X, y + up, v.Z))
		end
		return pts
	end
	local Y = (W.rays or rays)({ rec.model })
	local own = if shelter then OwnModels.of("Shelter", set) else nil
	local sLong = if own then own.long else number(set, "StopShelterLength", 5, 60)
	local pad: any = nil
	if walk <= 0 then
		local deep = if own then own.deep else 4.6
		pad = { x0 = 0, x1 = math.max(9, 3.6 + deep + 0.8), line = edgeLine(edge, s - long / 2, s + long / 2, 0.5, edge - 0.4), curb = true }
		P.front, P.deep = edge + 3.6, deep
	elseif shelter then
		-- (room to walk past in front of it)
		local deep = if own then (if walk - 1.8 >= own.deep then own.deep else 0) else math.min(walk - 3.2, 5)
		if deep >= 2.4 or (own and deep > 0) then
			P.front, P.deep = edge + walk - 0.4 - deep, deep
		else
			-- (behind the sidewalk, on a floor of its own)
			local half = math.min(sLong / 2 + 1, long / 2)
			deep = if own then own.deep else 4.4
			pad = { x0 = 0, x1 = deep + 1.2, line = edgeLine(edge + walk - 0.02, s - half, s + half, 0, edge + walk / 2) }
			P.front, P.deep = edge + walk + 0.5, deep
		end
	end
	if pad then
		pad.x0, pad.x1 = side * pad.x0, side * pad.x1
		local function on(a: number, b: number): { any }
			return edgeLine(edge, a, b, 0.5, edge - 0.4)
		end
		local before, after = on(s - long / 2 - 6, s - long / 2), on(s + long / 2, s + long / 2 + 6)
		local back = {}
		for i = #before, 1, -1 do
			table.insert(back, before[i])
		end
		settle(pad, Y, if pad.curb then "Ramps" else "None", back, after, function(): boolean
			return true
		end)
		if pad.columns or pad.down > 8 then
			return nil, "there's no ground beside the road there for it to stand on (give the road a sidewalk: Road > Sidewalks)"
		end
		for _, v in pad.line do
			local top, inst = Y.down(v + Vector3.new(0, 8, 0), 7.8)
			if top and inst then
				return nil, string.format("%s stands along the road there", inst.Name)
			end
		end
		P.pad = pad
	end
	P.edge = edge
	return P, nil
end

return StopSites
