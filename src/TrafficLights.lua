--[[
	TrafficLights: The traffic lights of an intersection (Traffic Lights tab), a record of their own (see AddOns, kind "light") laid again
	whenever one of its roads is. TrafficLights.plan works all of it out without building any of it: the numbers of its ways (main ones odd,
	the others even), which lanes go together (a group: "1", all of way 1's; "1L", those of it that only turn left, by an arrow), in what
	order they do (the phases, for LightScript), and where every pole, arm, cable and light goes; TrafficLights.build builds that of
	LightParts' pieces.

	Lights hang across the intersection from the traffic they're for (its far side), one over each lane, from an arm on a pole at the far
	corner on that traffic's outer side (Mast Arms) or from a cable between two of them (Span Wires); or stand on posts beside the road
	(Posts). A pole stands off the pavement, wherever there's room by the spot it belongs at (ground: rays down onto what's built), out of
	every crosswalk's way and clear of whatever stands there; on a bridge with no room on it, on a bracket off its side.

	Bikes have signals of their own where they're asked for (Bike Signals) and a road has a bike lane: a group for each way they come in on ("1B"),
	in the phases its cars go in, or in one for bikes alone. Those are put in last, on the poles there are or on thin posts, so that all else is
	what it is without them.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Furniture = require(script.Parent.Furniture)
local JunctionSites = require(script.Parent.JunctionSites)
local LightModels = require(script.Parent.LightModels)
local LightParts = require(script.Parent.LightParts)
local LightScript = require(script.Parent.LightScript)
local LightWarnings = require(script.Parent.LightWarnings)
local OwnModels = require(script.Parent.OwnModels)
local RoadData = require(script.Parent.RoadData)
local SignalStyles = require(script.Parent.SignalStyles)
local StopSites = require(script.Parent.StopSites)

local DEFAULTS = Config.DEFAULTS
local LIGHTS = Config.LIGHTS
local RAIL = Config.RAIL
local HttpService = RoadData.HttpService
local KINDS = CustomMaterials.Materials.KINDS

local TrafficLights: any = {}

-- how far before its stop line traffic stops (see TrafficGraph); how far ahead of whoever's first there a light should be, at the least and at
-- the most; how long an arm may be by itself, and one of two that meet
local BEFORE, NEAREST, FURTHEST, ARM, LONGEST = 1.5, 25, 200, 84, 108
-- how high a light over a sidewalk hangs, at the least (its lowest), and a pedestrian signal, and its button; how far down a pole may reach to
-- the ground
local EYE, SIGNAL, BUTTON, DEEP = 7.6, 7.05, 3.5, 8
-- how far back along its lanes a way's detection box reaches, and how high it is
local ZONE, TALL = 45, 8
-- a bike signal: how high its lowest is over what its pole stands on, across the intersection (by the stop line: EYE); how far off it may be there; how
-- near to where it belongs a pole has to be for it to go on that, there and by the stop line; how high a rider's eyes are
local BIKE, SEEN, BY, BESIDE, RIDER = 9, 130, 10, 6, 4.8

-- Settings `set` as a set of lights keeps them: a copy with those of LIGHTS.KEYS. (One from before there was a choice of models is built of plain parts, and
-- stays so until it's told otherwise.)
function TrafficLights.settings(set: any): any
	local own = RAIL.keep(set, LIGHTS.KEYS)
	own.LightsModels = if set.LightsModels == nil then "Simple Parts" else own.LightsModels
	return own
end

local function get(set: any, key: string): any
	local v = set[key]
	return if v == nil then DEFAULTS[key] else v
end
local function number(set: any, key: string, least: number, most: number): number
	return math.clamp(tonumber(get(set, key)) or DEFAULTS[key], least, most)
end
local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end
local function unit(v: any): any
	local f = flat(v)
	return if f.Magnitude > 1e-6 then f.Unit else Vector3.zAxis
end
local function rightOf(d: any): any
	return Vector3.new(-d.Z, 0, d.X)
end
local function at(q: any, y: number): any
	return Vector3.new(q.X, y, q.Z)
end

--------------------------------------------------------------------------------
-- What there is to stand on
--------------------------------------------------------------------------------

-- What's built, by name: pavement; what one may stand on; and what's neither (a ramp, a curb, rails).
local PAVED, ROOM, NEITHER = {}, {}, {}
for _, key in { "RoadAs", "LinesAs", "ShouldersAs", "BikeLanesAs", "ParkingAs", "TransitLanesAs", "StreetAs" } do
	for _, name in KINDS[key] do
		PAVED[name] = name ~= "Part" or nil
	end
end
for _, key in { "SidewalksAs", "MedianAs", "TracksAs", "BarriersAs", "StopsAs" } do
	for _, name in KINDS[key] do
		NEITHER[name] = true
	end
end
for _, name in { "Sidewalk", "Median", "Island", "Platform", "BridgeDeck", "BankFill" } do
	ROOM[name], NEITHER[name] = true, nil
end

-- (the spots tried round where something belongs: how far out from the road, how far on along it, the nearest first; and further off)
local function spots(a0: number, a1: number, b0: number, b1: number, step: number): { any }
	local list = {}
	for a = a0, a1, step do
		for b = b0, b1, step do
			table.insert(list, { a, b, (if a < 0 then -1.5 * a else 1.2 * a) + (if b < 0 then -b else 0.5 * b) })
		end
	end
	table.sort(list, function(p: any, q: any): boolean
		if p[3] ~= q[3] then
			return p[3] < q[3]
		end
		return if p[1] ~= q[1] then p[1] < q[1] else p[2] < q[2]
	end)
	return list
end
-- (over three thousand of them: put in order the first time any are tried, not as Studio starts)
local NEAR: { any }?, FAR: { any }?
local RING = {}
for i = 0, 7 do
	RING[i + 1] = Vector3.new(math.cos(i * math.pi / 4), 0, math.sin(i * math.pi / 4))
end

-- What's there round `site`, looked at with rays Y (see StopSites.rays): G.at(q, ref): how high what's under plan point q is (ref: about how
-- high the road is there), and what it is: "road", "room" (to stand on), "none" (neither); nil where there's nothing near. G.find: see there.
-- ours: what never counts, { rec.model } (nil: only rays, as in a preview); stripes: the crosswalks' there.
local function groundOf(site: any, Y: any, ours: { any }?, stripes: { any }): any
	local G: any = { taken = {}, walks = {} }
	-- (beside the ways' pavement, or on it: for a road's own pieces with names of their own, as a Model Template road's)
	local function beside(q: any): boolean
		local found = false
		for _, way in site.ways do
			local v = flat(q - way.at)
			local back = -v:Dot(way.look)
			if back > -way.clear - 1 and back < 150 then
				local r = rightOf(way.look)
				local x = v:Dot(r)
				local hi, lo = flat(way.edge(1, back) - way.at):Dot(r), flat(way.edge(-1, back) - way.at):Dot(r)
				if x > lo - 0.1 and x < hi + 0.1 then
					return false
				end
				found = found or math.abs(x) < 60
			end
		end
		return found
	end
	local function kindOf(inst: any, q: any): string
		local name = inst.Name
		if inst:IsA("Terrain") then
			return "room"
		elseif PAVED[name] then
			return "road"
		elseif ROOM[name] then
			return "room"
		elseif NEITHER[name] then
			return "none"
		end
		local m = inst.Parent
		while m and m ~= workspace do
			if m:GetAttribute(RoadData.DATA_ATTR) then
				return if name ~= "Part" and beside(q) then "room" else "road"
			elseif m:GetAttribute(AddOns.ATTR) then
				return "none"
			end
			m = m.Parent
		end
		return "room"
	end
	function G.at(q: any, ref: number): (number?, string?)
		local y, inst = Y.down(at(q, ref + 4), 4 + DEEP)
		if not y then
			return nil, nil
		end
		return y, kindOf(inst, q)
	end
	-- (in a crosswalk, or where one steps off it)
	function G.walked(q: any, r: number): boolean
		for _, w in G.walks do
			local v = flat(q - w.a)
			local u, x = v:Dot(w.along), math.abs(v:Dot(w.across))
			if x < w.half + r and u > -w.land - r and u < w.long + w.land + r then
				return true
			end
		end
		return false
	end
	-- (one the site says nothing of, as across a slip lane: by its stripes, each lying the way traffic goes)
	local function striped(q: any, r: number): boolean
		for _, p in stripes do
			local v, s = p.CFrame:PointToObjectSpace(q), p.Size
			local u, x, long, wide = v.Z, v.X, s.Z, s.X
			if wide > long then
				u, x, long, wide = x, u, wide, long
			end
			if math.abs(v.Y) < 6 and math.abs(u) < long / 2 + r and math.abs(x) < wide / 2 + r + 5 then
				return true
			end
		end
		return false
	end
	-- (by something of ours)
	function G.beside(q: any, r: number): boolean
		for _, t in G.taken do
			if flat(q - t.at).Magnitude < r + t.r + 0.3 then
				return true
			end
		end
		return false
	end
	if ours then
		local params: any = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		-- (and street furniture, which makes way for them)
		local list = Furniture.folders()
		table.move(ours, 1, #ours, #list + 1, list)
		for _, name in { Config.POINTS_FOLDER, Config.TEMPLATES_FOLDER } do
			local folder = workspace:FindFirstChild(name)
			if folder then
				table.insert(list, folder)
			end
		end
		params.FilterDescendantsInstances = list
		G.params = params
	end
	-- Whether anything stands in the box `size` big at cf.
	function G.crowded(cf: any, size: any): boolean
		for _, p in if G.params then workspace:GetPartBoundsInBox(cf, size, G.params) else {} do
			if not p:IsA("Terrain") and (p.Transparency < 1 or p.CanCollide)
				and ((p.ClassName == "Part" and p.Shape == Enum.PartType.Block) or StopSites.reaches(p, cf, size)) then
				return true
			end
		end
		return false
	end
	-- What's r round q (a base), with a pole `high` studs high on it, d across: where it'd stand: { at (on the highest ground under it), low (the
	-- lowest) }; nil where it can't. u: the way out from the road: on a deck with nothing beside it, off its side (off; deck: where it's fixed).
	local function fits(q: any, r: number, ref: number, high: number, d: number, u: any, off: boolean): any
		local y, kind = G.at(q, ref)
		if (y and (kind ~= "room" or y > ref + 2.5)) or G.beside(q, r) or G.walked(q, r) then
			return nil
		end
		local spot: any
		if y then
			local lo, hi = y, y
			for _, v in RING do
				local y1, kind1 = G.at(q + v * r, y)
				if kind1 ~= "room" then
					return nil
				end
				lo, hi = math.min(lo, y1 :: number), math.max(hi, y1 :: number)
			end
			if hi - lo > 0.7 then
				return nil
			end
			spot = { at = at(q, hi), low = lo }
		elseif not off then
			return nil
		else
			-- (nothing under it all round, and the deck right by it)
			if G.at(q + u * r, ref) or G.at(q + rightOf(u) * r, ref) or G.at(q - rightOf(u) * r, ref) then
				return nil
			end
			for s = r, r + 1.6, 0.4 do
				local y1, kind1 = G.at(q - u * s, ref)
				if y1 then
					-- (or the barrier along its edge)
					local level = math.abs(y1 - ref) < 1.6
					if not level and kind1 ~= "none" then
						return nil
					end
					y1 = if level then y1 else ref
					spot = { at = at(q, y1 :: number), low = y1, deck = at(q - u * (s + 0.8), y1 :: number) }
					break
				end
			end
			if not spot then
				return nil
			end
		end
		local y0 = spot.at.Y
		if G.crowded(CFrame.new(at(q, y0 + 0.7)), Vector3.new(2 * r, 1.1, 2 * r))
			or G.crowded(CFrame.new(at(q, y0 + 0.4 + high / 2)), Vector3.new(d + 0.5, high, d + 0.5)) or striped(spot.at, r) then
			return nil
		end
		return spot
	end
	-- The spot nearest p with room for a base r round, a pole `high` high and d across on it: out along u from the road, on along v; ref: how high
	-- the road is by p; ok(q): whether it may be there at all; also(spot): nor anything else against it; far: looking further and further off.
	-- nil: there's none.
	function G.find(p: any, u: any, v: any, o: any): any
		NEAR = NEAR or spots(-3, 18, -14, 34, 1)
		FAR = FAR or (if o.far then spots(-6, 90, -60, 120, 3) else nil)
		for _, list in { NEAR :: { any }, if o.far then FAR else nil } do
			for _, s in list do
				local q = p + u * s[1] + v * s[2]
				if not o.ok or o.ok(q) then
					local spot = fits(q, o.r, o.ref or p.Y, o.high or 20, o.d or 1, u, not o.ground)
					if spot and (not o.also or o.also(spot)) then
						spot.cost, spot.u = s[3], u
						return spot
					end
				end
			end
		end
		return nil
	end
	-- Whether any of plan points `list` is over pavement (ref: how high about).
	function G.overRoad(list: { any }, ref: number): boolean
		for _, q in list do
			local _, kind = G.at(q, ref)
			if kind == "road" then
				return true
			end
		end
		return false
	end
	return G
end

-- Where the crosswalks across the ways of `site` lie: { way (its number in ways), a, b (its ends, on the pavement's edges), along (from a to
-- b), across, long, half (half as deep as it is), land (how far past its ends one steps off it) }.
local function crosswalksOf(site: any, G: any): { any }
	local list = {}
	for i, way in site.ways do
		if way.walk <= 0 then
			continue
		end
		local r = rightOf(way.look)
		local from = if #way.lanes == 0 then 1 elseif way.line > 0 then way.line else BEFORE
		local half = (way.walk - from) / 2
		-- (its middle in each lane)
		local pts = {}
		for _, l in way.lanes do
			table.insert(pts, l.at + l.look * (from + half))
		end
		for _, l in way.out do
			table.insert(pts, l.at - l.look * (1 + half))
		end
		table.sort(pts, function(p: any, q: any): boolean
			return p:Dot(r) < q:Dot(r)
		end)
		local first, last = pts[1], pts[#pts]
		local along = if flat(last - first):Dot(r) > 4 then unit(last - first) else r
		local ends = {}
		for _, side in { -1, 1 } do
			local q0 = if side < 0 then first else last
			local edge = way.edge(side, -(from + half))
			local most = math.max(flat(edge - q0):Dot(along * side), 0) + 10
			local y, stop = q0.Y, nil
			for s = 0, most, 0.5 do
				local q = q0 + along * (side * s)
				local y1, kind = G.at(q, y)
				if kind ~= "road" then
					stop = q
					break
				end
				y = y1 :: number
			end
			ends[side] = at(stop or q0 + along * (side * (most - 10)), y)
		end
		local a, b = ends[-1], ends[1]
		table.insert(list, {
			way = i, a = a, b = b, along = unit(b - a), across = rightOf(unit(b - a)), long = flat(b - a).Magnitude, half = half,
			land = math.max(way.sidewalk[1], way.sidewalk[-1], 4),
		})
	end
	return list
end

--------------------------------------------------------------------------------
-- Who goes when
--------------------------------------------------------------------------------

-- The way from a, going along lookA, to b, going along lookB there: points in plan.
local function curve(a: any, lookA: any, b: any, lookB: any): { any }
	local reach = (b - a).Magnitude * 0.4
	local c, d = a + unit(lookA) * reach, b - unit(lookB) * reach
	local pts = {}
	for s = 0, 16 do
		local t = s / 16
		pts[s + 1] = a * (1 - t) ^ 3 + c * (3 * t * (1 - t) ^ 2) + d * (3 * t * t * (1 - t)) + b * t ^ 3
	end
	return pts
end
-- The way a car goes from lane `lane` of way i of `site` on to way `to`, turning `turn`: points in plan.
local function pathOf(site: any, i: number, lane: any, turn: string, to: number): { any }
	local out = site.ways[to].out
	local target: any = nil
	if turn == "Straight" then
		local least = math.huge
		for _, o in out do
			local off = math.abs(flat(o.at - lane.at):Dot(rightOf(lane.look)))
			if off < least then
				target, least = o, off
			end
		end
	else
		-- (of those turning that way, the one nearest that side into the lane nearest it)
		local k, n = 0, 0
		for _, l in site.ways[i].lanes do
			if l.goes[turn] == to then
				n += 1
				k = if l == lane then n else k
			end
		end
		local across = turn == "UTurn" or (turn == "Right") == site.left
		target = if across then out[math.min(k, #out)] else out[math.max(#out - (n - k), 1)]
	end
	if not target then
		return {}
	end
	return curve(flat(lane.at), lane.look, flat(target.at), target.look)
end
local function meets(p: { any }, q: { any }): boolean
	local function turned(a: any, b: any, c: any): number
		return (b.X - a.X) * (c.Z - a.Z) - (b.Z - a.Z) * (c.X - a.X)
	end
	if #p == 0 or #q == 0 then
		return false
	elseif (p[#p] - q[#q]).Magnitude < 2 then
		return true
	end
	for i = 2, #p do
		for k = 2, #q do
			local a, b, c, d = p[i - 1], p[i], q[k - 1], q[k]
			if turned(a, b, c) * turned(a, b, d) < 0 and turned(c, d, a) * turned(c, d, b) < 0 then
				return true
			end
		end
	end
	return false
end

-- Whether traffic of groups A and B (see groupsOf) gets in each other's way, but for what turns across the other on an ordinary light: that
-- gives way.
local function cross(P: any, A: any, B: any): boolean
	if not A or not B then
		return false
	end
	local function ways(g: any): { any }
		local list = {}
		for _, lane in g.lanes do
			for turn, to in lane.goes do
				if turn ~= "UTurn" and (g.arrow or turn ~= P.across) then
					table.insert(list, pathOf(P.site, g.w.i, lane, turn, to))
				end
			end
		end
		return list
	end
	local theirs = ways(B)
	for _, p in ways(A) do
		for _, q in theirs do
			if meets(p, q) then
				return true
			end
		end
	end
	return false
end

-- The ways of P.site with traffic coming in, numbered: main ones odd, the others even (one with none has a number too where there's a
-- crosswalk with signals across it; and, after all of those, where only bikes come in, if they have signals). Each: { i (its number in site.ways),
-- n, way, d (the way its traffic goes), o (out to that traffic's outer side), lanes, front, rear (how far on from way.at the first and the last of them
-- stop), most (how far on from the first a light may be), x0, x1 (how far out its innermost and outermost lane lie), far (the way across from it,
-- where there is one), bikesOnly (it has its number for bikes alone) }.
local function numbered(P: any)
	local site = P.site
	local odd, even = 1, 2
	for pass = 1, if P.biking then 3 else 2 do
		for i, way in site.ways do
			local comes = #way.lanes > 0
			if comes ~= (pass == 1) or (pass == 2 and not (P.walking and way.walk > 0)) or (pass == 3 and (P.by[i] or #way.bikes == 0)) then
				continue
			end
			local n = if way.main then odd else even
			if way.main then
				odd += 2
			else
				even += 2
			end
			local d = way.look
			for k, l in way.lanes do
				d = if k == 1 then unit(l.look) else d + unit(l.look)
			end
			d = unit(d)
			local w: any = {
				i = i, n = n, way = way, d = d, o = rightOf(d) * P.hand, lanes = way.lanes, front = 0, rear = 0, x0 = math.huge, x1 = -math.huge,
				bikesOnly = pass == 3 or nil,
			}
			for k, l in way.lanes do
				local v = flat(l.at - way.at)
				w.front = if k == 1 then v:Dot(d) else math.max(w.front, v:Dot(d))
				w.rear = if k == 1 then v:Dot(d) else math.min(w.rear, v:Dot(d))
				w.x0, w.x1 = math.min(w.x0, v:Dot(w.o)), math.max(w.x1, v:Dot(w.o))
			end
			-- (how far it is at the most for whoever stops furthest back)
			w.most = FURTHEST - (w.front - w.rear)
			local best = 0.7
			for k, other in site.ways do
				local by = -other.look:Dot(way.look)
				if k ~= i and by > best then
					w.far, best = k, by
				end
			end
			P.by[i] = w
			table.insert(P.ways, w)
		end
	end
	table.sort(P.ways, function(a: any, b: any): boolean
		return a.n < b.n
	end)
end

-- What each way's lanes go by: w.main (its lanes in general), w.turn (those that only turn across the other way, by an arrow of their own):
-- { name, w, lanes, arrow }. With On Their Own Arrow, a lane that goes on as well as turning across has an arrow beside its light (shares:
-- that lane), and its way goes without the one across.
local function groupsOf(P: any)
	local how = get(P.set, "LightsTurns")
	local letter = string.sub(P.across, 1, 1)
	for _, w in P.ways do
		local main: any = { name = tostring(w.n), w = w, lanes = {} }
		local turn: any = { name = w.n .. letter, w = w, lanes = {}, arrow = P.across }
		for _, l in w.lanes do
			table.insert((if l.only == P.across and how ~= "Give Way" then turn else main).lanes, l)
		end
		w.main = if #main.lanes > 0 then main else nil
		w.turn = if #turn.lanes > 0 then turn else nil
	end
	for _, w in if how == "On Their Own Arrow" then P.ways else {} do
		local other = if w.far then P.by[w.far] else nil
		if w.main and not w.turn and other and #other.lanes > 0 then
			for _, l in w.main.lanes do
				if l.goes[P.across] then
					w.turn = { name = w.n .. letter, w = w, lanes = {}, arrow = P.across, shares = l }
					break
				end
			end
		end
	end
	for _, w in P.ways do
		for _, g in { w.main or false, w.turn or false } do
			if g then
				P.groups[g.name] = g
				for _, l in g.lanes do
					P.groupOf[l] = g.name
				end
			end
		end
	end
end

-- The phases, in order (see LightScript): { go (groups), walk (numbers of ways one may walk across), time, flash (those of go whose arrow flashes: they
-- give way; nil: none) }; and P.rest. (Bikes: see bikePhases.)
local function phasesOf(P: any)
	local site, phases = P.site, P.phases
	local alone, flashing = get(P.set, "LightsOrder") == "One Way At A Time", get(P.set, "LightsTurns") == "Flashing Arrow"
	local function add(time: string, ...: any)
		local go = {}
		for _, g in { ... } do
			if g then
				table.insert(go, g.name)
			end
		end
		if #go > 0 then
			table.insert(phases, { go = go, walk = {}, time = time })
		end
	end
	-- (which go together: those across from each other, the straightest first)
	local facing, with = {}, {}
	for _, w in P.ways do
		local over = if #w.lanes > 0 then JunctionSites.across(site, w.i) or w.far else nil
		local other = if over then P.by[over] else nil
		if other and #other.lanes > 0 then
			table.insert(facing, { a = w, b = other, by = -w.d:Dot(other.d) })
		end
	end
	table.sort(facing, function(p: any, q: any): boolean
		if math.abs(p.by - q.by) > 1e-3 then
			return p.by > q.by
		end
		return p.a.n < q.a.n
	end)
	for _, p in if alone then {} else facing do
		if not with[p.a] and not with[p.b] and p.by > 0.3 then
			with[p.a], with[p.b] = p.b, p.a
		end
	end
	local done = {}
	for _, w in P.ways do
		local other = with[w]
		if done[w] or #w.lanes == 0 then
			continue
		end
		done[w] = true
		local a, b = w.turn or false, other and other.turn or false
		if not other then
			add("Green", a, w.main or false)
			continue
		end
		done[other] = true
		if (a and a.shares) or (b and b.shares) or cross(P, w.main, other.main) then
			add("Green", a, w.main or false)
			add("Green", b, other.main or false)
			continue
		end
		if flashing and (a or b) and (w.main or other.main) then
			-- (all at once: those who turn across give way, as their arrow tells them by flashing)
			add("Green", w.main or false, other.main or false, a, b)
			local flash = {}
			for _, one in { a, b } do
				if one then
					table.insert(flash, one.name)
				end
			end
			phases[#phases].flash = flash
			continue
		end
		if a and b and not cross(P, a, b) then
			add("Arrow", a, b)
		else
			for _, one in { a, b } do
				if one then
					-- (its own way with it, unless that's all it is)
					local mine = one.w.main
					add(if mine then "Arrow" else "Green", one, if cross(P, one, mine) then false else mine or false)
				end
			end
		end
		add("Green", w.main or false, other.main or false)
	end
	-- (walking: across what nobody drives straight through, or into on an arrow)
	local walked, mayWalk = {}, {}
	for _, w in P.ways do
		if w.way.walk > 0 and not w.bikesOnly then
			table.insert(mayWalk, w)
		end
	end
	for _, ph in phases do
		for _, w in if ph.time == "Arrow" or (alone and P.walking) then {} else mayWalk do
			local free = true
			for _, name in ph.go do
				local g = P.groups[name]
				local gives = ph.flash and table.find(ph.flash, name) ~= nil
				free = free and g.w ~= w
				for _, l in if g.shares then { g.shares } else g.lanes do
					for turn, to in l.goes do
						if to == w.i and (turn == "Straight" or (g.arrow and turn == g.arrow and not gives)) then
							free = false
						end
					end
				end
			end
			if free then
				table.insert(ph.walk, w.n)
				walked[w.n] = true
			end
		end
	end
	local left = {}
	for _, w in mayWalk do
		if not walked[w.n] then
			table.insert(left, w.n)
		end
	end
	if P.walking and #left > 0 then
		table.insert(phases, { go = {}, walk = left, time = "Walk" })
	end
	P.rest = 0
	if get(P.set, "LightsMainRoad") == true then
		for k, ph in phases do
			for _, name in if ph.time == "Green" then ph.go else {} do
				if P.rest == 0 and P.groups[name].w.way.main then
					P.rest = k
				end
			end
		end
	end
end

-- The number of a way that's green while way n may be walked across (see LightScript); where none is, of one of those that take turns with it.
local function greenBy(P: any, n: number): number
	for _, ph in P.phases do
		if table.find(ph.walk, n) and ph.go[1] then
			return P.groups[ph.go[1]].w.n
		end
	end
	for _, w in P.ways do
		if w.n % 2 ~= n % 2 and not w.bikesOnly then
			return w.n
		end
	end
	return n
end

-- The ways bikes from way w go: from where each of its bike lanes stops straight on to the other side, as far from the edge there as here; where its cars
-- can't go straight on (from the side road of a T), turning as those do: { { points, to (the way they come out by), straight } }.
local function ridesOf(P: any, w: any): { any }
	local site = P.site
	local on: number?, turns = nil, {}
	for _, l in w.lanes do
		for turn, to in l.goes do
			if turn == "Straight" then
				on = to
			elseif turn ~= "UTurn" then
				turns[to] = true
			end
		end
	end
	if #w.lanes == 0 then
		on = JunctionSites.across(site, w.i) or w.far
		for i, way in site.ways do
			turns[i] = (i ~= w.i and #way.out > 0) or nil
		end
	end
	local list = {}
	for _, b in w.way.bikes do
		local inside = flat(b.at - (w.way.edge(b.side, 0))).Magnitude
		for i, way in site.ways do
			if if on then i == on else turns[i] then
				local e, out, look = way.edge(if on then -b.side else -P.hand, 0)
				table.insert(list, { points = curve(flat(b.at), b.look, flat(e - out * inside), -look), to = i, straight = on ~= nil })
			end
		end
	end
	return list
end

-- Whether bikes from way w, going the ways `rides` (see ridesOf), would be in the way in phase ph: of who turns across them on an arrow that doesn't flash,
-- who comes straight on from another way, or who walks across where they come from or go straight on to. (Others who turn give way.)
local function inTheWay(P: any, ph: any, w: any, rides: { any }): boolean
	local function walked(i: number): boolean
		local o = P.by[i]
		return o ~= nil and table.find(ph.walk, o.n) ~= nil
	end
	local crossed = walked(w.i)
	for _, ride in rides do
		crossed = crossed or (ride.straight and walked(ride.to))
	end
	for _, name in if crossed then {} else ph.go do
		local g = P.groups[name]
		local gives = ph.flash and table.find(ph.flash, name) ~= nil
		for _, l in if g.bike then {} elseif g.shares then { g.shares } else g.lanes do
			for turn, to in l.goes do
				if if g.arrow then turn == g.arrow and not gives else turn == "Straight" and g.w ~= w then
					local path = pathOf(P.site, g.w.i, l, turn, to)
					for _, ride in rides do
						crossed = crossed or meets(path, ride.points)
					end
				end
			end
		end
	end
	return crossed
end

-- Has bikes go (Bikes Get Green): each way's group (w.bike) in every phase its cars go in, where only bikes come in, those across from it, unless they'd be
-- in somebody's way then; early (those that go first): all of a phase's, with Before The Cars. Those left without one get one of their own together
-- (time "Bike"), as all of them do with On Their Own.
local function bikePhases(P: any)
	local how = get(P.set, "LightsBikeGo")
	local alone = {}
	for _, w in P.ways do
		if not w.bike then
			continue
		end
		local with = w.main or w.turn
		if not with then
			local over = JunctionSites.across(P.site, w.i) or w.far
			local other = if over then P.by[over] else nil
			with = other and (other.main or other.turn)
		end
		local rides, goes = ridesOf(P, w), false
		for _, ph in if with and how ~= "On Their Own" then P.phases else {} do
			if table.find(ph.go, with.name) and not inTheWay(P, ph, w, rides) then
				goes = true
				table.insert(ph.go, w.bike.name)
				if how == "Before The Cars" then
					ph.early = ph.early or {}
					table.insert(ph.early, w.bike.name)
				end
			end
		end
		if not goes then
			table.insert(alone, w.bike.name)
		end
	end
	if #alone > 0 then
		table.insert(P.phases, { go = alone, walk = {}, time = "Bike" })
	end
end

--------------------------------------------------------------------------------
-- Where they stand
--------------------------------------------------------------------------------

-- The lights way w is to have over it: { at (a point of its lane), look, group, arrow, x (how far out) }, from its innermost lane out. alone: there are
-- none across the intersection, only these, close to who waits: then one for every two lanes, at the least.
local function wanted(P: any, w: any, alone: boolean?): { any }
	local list: { any } = {}
	local function add(g: any, l: any, m: any?, f: number?)
		local p, look = l.at, unit(l.look)
		if m then
			p, look = p:Lerp(m.at, f :: number), unit(look:Lerp(unit(m.look), f :: number))
		end
		table.insert(list, { at = p, look = look, group = g.name, arrow = g.arrow, x = flat(p - w.way.at):Dot(w.o) })
	end
	for _, g in { w.turn or false, w.main or false } do
		if g and g.shares then
			add(g, g.shares)
		elseif g and P.each == "Every Lane" then
			for _, l in g.lanes do
				add(g, l)
			end
		elseif g then
			-- (each in the middle of its share of the lanes)
			local n = #g.lanes
			local count = if n == 1 or (g.arrow and not alone) then 1 elseif alone then math.max(math.ceil(n / 2), if g.arrow then 1 else 2) else 2
			for k = 1, count do
				local f = math.clamp(0.5 + n * (k - 0.5) / count, 1, n)
				local i = math.min(math.floor(f), math.max(n - 1, 1))
				add(g, g.lanes[i], g.lanes[i + 1], f - i)
			end
		end
	end
	return list
end
-- (how far a light reaches: an arrow light of your own may be another size; on: "post": one on a post, which a country may have smaller ones on than over
-- the road, see SignalStyles)
local function reachOf(P: any, arrow: any, on: string?): any
	local reach = if on == "post" then P.reach.post or P.reach else P.reach
	return if arrow then reach.arrow else reach.light
end

-- Where a pole for way w belongs across the intersection from it, on its traffic's outer side (side 1) or its inner one (-1): the point, the way
-- out from the pavement there and the way on along that. By the way across: at its corner, right before what's marked across it; at a T: on
-- the far side of the road running through.
local function corner(o: any, side: number): (any, any, any)
	local e, out, look = o.edge(side, -(math.max(o.walk, o.line, 2) + 2.3))
	return e + out * 2.5, out, -look
end
local function across(P: any, w: any, side: number): (any, any, any)
	local s = w.o * side
	local function by(o: any, way: any): (any, any, any)
		return corner(o, if rightOf(o.look):Dot(way) > 0 then 1 else -1)
	end
	if w.far then
		return by(P.site.ways[w.far], s)
	end
	local other: any = nil
	for k, o in P.site.ways do
		if k ~= w.i and math.abs(o.look:Dot(w.d)) < 0.9 then
			local on = flat(o.at - w.way.at):Dot(s)
			if on > 0 then
				return by(o, w.d)
			end
			other = other or o
		end
	end
	local want = w.way.edge(side * P.hand, 0) + s * 3
	if other then
		-- (nothing comes in on that side: on along the far side of what's on the other)
		local p, u, v = by(other, w.d)
		local lead = -v
		local far = flat(want - p):Dot(s) / math.max(lead:Dot(s), 0.3)
		return p + lead * math.max(far, 0), u, s
	end
	return want + w.d * (w.way.clear + 40), w.d, s
end

-- (how far on from where way w's first traffic stops plan point q is; and how far out)
local function ahead(w: any, q: any): number
	return flat(q - w.way.at):Dot(w.d) - w.front
end
local function out(w: any, q: any): number
	return flat(q - w.way.at):Dot(w.o)
end

-- A pole of ours at spot: { n (whose), at, low, deck, u, d (across), r (its base), top, kind }.
local function pole(P: any, w: any, spot: any, d: number, r: number, kind: string): any
	d = if P.theirs and (kind == "arm" or kind == "wire") then math.max(d, LightParts.MAST) else d
	local one = { n = w.n, at = spot.at, low = spot.low, deck = spot.deck, u = spot.u, d = d, r = r, top = spot.at.Y, kind = kind, faces = {} }
	table.insert(P.poles, one)
	table.insert(P.G.taken, one)
	return one
end

-- One light for each group of way w, side by side as on a post: { group, arrow, x (how far out from the middle), r (see reachOf) }, and half as wide
-- as they are.
local function row(P: any, w: any): ({ any }, number)
	local list, wide = {}, 0
	-- (what turns across on the road's side)
	for _, g in { w.turn or false, w.main or false } do
		if g then
			local r = reachOf(P, g.arrow, "post")
			table.insert(list, { group = g.name, arrow = g.arrow, x = wide + r.side, r = r })
			wide += 2 * r.side + 0.2
		end
	end
	for _, l in list do
		l.x -= (wide - 0.2) / 2
	end
	return list, (wide - 0.2) / 2
end
local POST = 0.55
-- That row on a pole d thick with its foot at `foot`, facing the traffic coming along `look`: { group, arrow, cf, back, aside (see LightParts.head),
-- r }; and how high it reaches.
local function rowOn(P: any, w: any, foot: any, d: number, look: any): ({ any }, number)
	local list = row(P, w)
	local down, up = 0, 0
	for _, l in list do
		down, up = math.max(down, l.r.down), math.max(up, l.r.up)
	end
	-- (over a pedestrian signal: one with three lamps is higher)
	local y = foot.Y + EYE + down + (if P.walking then 2.3 + math.max(P.walk.high - LightParts.WALK.Y, 0) else 0)
	for _, l in list do
		-- (the pole lies to a light's own +x, its traffic's left, as far as that hangs out to its right)
		l.back, l.aside = LightParts.BACK + 0.15 + d / 2, l.x * P.hand
		local q = at(flat(foot) - look * l.back + rightOf(look) * l.aside, y)
		l.cf = CFrame.lookAt(q, q - look)
	end
	return list, y + up
end
-- Whether plan point q is within r of any light on a post.
local function byLight(P: any, q: any, r: number): boolean
	for _, l in P.lights do
		if l.on == "post" then
			local v = l.cf:PointToObjectSpace(at(q, l.cf.Position.Y))
			if math.abs(v.X) < reachOf(P, l.arrow, "post").side + r and v.Z > -LightParts.VISOR - r and v.Z < LightParts.BACK + r then
				return true
			end
		end
	end
	return false
end
-- Whether there's room for it there: none of it out over the road, or in anything else (own: the pole it's on, where that's there already).
local function rowFits(P: any, w: any, foot: any, d: number, look: any, own: any?): boolean
	if byLight(P, foot, d / 2 + 0.1) then
		return false
	end
	for _, l in (rowOn(P, w, foot, d, look)) do
		for x = -1, 1, 0.5 do
			for _, z in { -LightParts.VISOR - 0.3, -0.9, -0.2, 0.3 } do
				local q = l.cf * Vector3.new(x * (l.r.side + 0.15), 0, z)
				local high, kind = P.G.at(q, foot.Y)
				-- (nor over a barrier along it, those of a country's style)
				if kind == "road" or (P.style and kind == "none" and high > foot.Y + 0.6) or byLight(P, q, 0.1) then
					return false
				end
			end
		end
		for _, one in P.poles do
			local v = l.cf:PointToObjectSpace(at(one.at, l.cf.Position.Y))
			local r = one.d / 2 + 0.15
			if one ~= own and one.kind ~= "walk" and math.abs(v.X) < l.r.side + r and v.Z > -LightParts.VISOR - r and v.Z < LightParts.BACK + r then
				return false
			end
		end
		if P.G.crowded(l.cf * CFrame.new(0, (l.r.up - l.r.down) / 2, -0.43), Vector3.new(2 * l.r.side, l.r.up + l.r.down, 1.9)) then
			return false
		end
	end
	return true
end
-- (which way one across the intersection faces: to where its traffic waits, a little before the stop line in the middle of its lanes)
local function toward(w: any, spot: any): any
	return unit(spot - (w.way.at + w.o * ((w.x0 + w.x1) / 2) - w.d * 20))
end
-- (how far out from its outermost lane, or in from its innermost, a pole for way w's lights is at the least)
local function aside(P: any, w: any, d: number): number
	return math.max(P.reach.light.side + d / 2 + 0.5, w.lanes[1].width / 2 + 0.8)
end

-- Whether a tall pole at q (own: one that's there already), and an arm from there to x out over way w's lanes, keep clear of the other poles, arms
-- and cables there are.
local function clearOf(P: any, w: any, q: any, x: number, own: any?): boolean
	local function off(p: any, a: any, b: any): number
		local v = flat(b - a)
		local f = math.clamp(flat(p - a):Dot(v) / math.max(v:Dot(v), 1e-6), 0, 1)
		return flat(p - a - v * f).Magnitude
	end
	-- (their lights hang a little before them)
	for _, a in if own then {} else P.arms do
		if off(q, a.a, a.b) < 3.4 then
			return false
		end
	end
	for _, c in if own then {} else P.cables do
		if off(q, c.a.at, c.b.at) < 2.4 then
			return false
		end
	end
	for _, one in P.poles do
		if one ~= own and (one.kind == "arm" or one.kind == "wire") and off(one.at, q, q + w.o * (x - out(w, q))) < 3.4 then
			return false
		end
	end
	return own ~= nil or not byLight(P, q, 0.8)
end

-- The spot for one across from way w on `side` (see across); o: { d, r, high, line (how far ahead it has to be, to a stud), share (one that's there
-- already will do), plain (without room for another light on it) }.
local function farSpot(P: any, w: any, side: number, o: any): any
	local p, u, v = across(P, w, side)
	local late = false
	local off = aside(P, w, o.d)
	local function ok(q: any): boolean
		local on, x = ahead(w, q), out(w, q)
		return on - P.back >= NEAREST and (late or on <= w.most) and (not o.line or math.abs(on - o.line) < 1)
			and (if side > 0 then x >= w.x1 + off else x <= w.x0 - off)
	end
	local function clear(s: any): boolean
		return clearOf(P, w, s.at, if side > 0 then w.x0 else w.x1)
	end
	if o.share then
		for _, one in P.poles do
			if one.kind == "wire" and flat(one.at - p).Magnitude < 9 and ok(one.at) then
				return one
			end
		end
	end
	-- (with room for one more on the pole, where that's to have one: if there's any such spot)
	local more = side > 0 and get(P.set, "LightsPoleLight") == true and get(P.set, "LightsOn") ~= "Posts" and not o.plain
	local how: any = {
		r = o.r, d = o.d, high = o.high, ok = ok, also = function(s: any): boolean
			return clear(s) and (not more or rowFits(P, w, s.at, 1.2, w.d))
		end,
	}
	local spot = if ahead(w, p) < w.most + 10 then P.G.find(p, u, v, how) else nil
	if not spot then
		-- (another corner that lies better for it, where the roads bend or cross at a slant: near the right distance out, not too far ahead)
		local list = {}
		for _, way in P.site.ways do
			for _, e in { 1, -1 } do
				local p1, u1, v1 = corner(way, e)
				local on, x = ahead(w, p1), (out(w, p1) - (if side > 0 then w.x1 + off else w.x0 - off)) * side
				if on > NEAREST - 10 and on < w.most + 10 and x > -20 and x < 70 then
					table.insert(list, { p1, u1, v1, math.abs(x) + 0.25 * math.abs(on - 90) })
				end
			end
		end
		table.sort(list, function(a: any, b: any): boolean
			return a[4] < b[4]
		end)
		for _, c in list do
			spot = spot or P.G.find(c[1], c[2], c[3], how)
		end
	end
	for _, far in if spot then {} else { false, true } do
		late, how.far = true, far
		spot = spot or P.G.find(p, u, v, how)
	end
	if not spot and more then
		local plain = table.clone(o)
		plain.plain = true
		return farSpot(P, w, side, plain)
	end
	return spot
end

-- The spot on the raised median of the way across from w: nil where there's none wide enough.
local function medianSpot(P: any, w: any, r: number, d: number, also: any?): any
	local o = if w.far then P.site.ways[w.far] else nil
	local m = o and o.median
	if not m or not (m.kind == "Raised" or m.kind == "Grass") or m.width < 2 * r + 0.2 then
		return nil
	end
	local p, look = o.middle(0)
	local side = rightOf(look)
	return P.G.find(p, side, -look, {
		r = r, d = d, high = P.height + 5, ok = function(q: any): boolean
			return math.abs(flat(q - p):Dot(side)) <= m.width / 2 - r + 0.05 and ahead(w, q) - P.back >= NEAREST
		end, also = also,
	})
end

-- Light `l` (see wanted) of way w, its middle at plan point q and y high, facing the traffic coming along `look`; o: see LightParts.head.
local function hang(P: any, w: any, l: any, q: any, y: number, look: any, o: any)
	local cf = CFrame.lookAt(at(q, y), at(q, y) - look)
	table.insert(P.lights, { n = w.n, cf = cf, group = l.group, arrow = l.arrow, back = o.back, aside = o.aside, hang = o.hang, on = o.on })
end

-- Lights `list` of way w in a line from a to b (in plan), each where its lane's own line comes to that, `off` before it: gives each l.q (its
-- middle), l.u (how far along from a). Those too near each other are put right beside each other, an arrow on the road's side.
local function inLine(P: any, w: any, list: { any }, a: any, b: any, off: number)
	local e = unit(b - a)
	local n = rightOf(e)
	n = if n:Dot(w.d) < 0 then -n else n
	for _, l in list do
		local t = flat(a - n * off - l.at):Dot(n) / math.max(l.look:Dot(n), 0.2)
		l.u = flat(l.at + l.look * t - a):Dot(e) - (if l.arrow then 0.01 * e:Dot(w.o) else 0)
	end
	table.sort(list, function(p: any, q: any): boolean
		return p.u < q.u
	end)
	for _ = 1, 12 do
		for k = 2, #list do
			local p, q = list[k - 1], list[k]
			local more = reachOf(P, p.arrow).side + reachOf(P, q.arrow).side + 0.2 - (q.u - p.u)
			if more > 0 then
				p.u -= more / 2
				q.u += more / 2
			end
		end
	end
	for _, l in list do
		l.q = flat(a) + e * l.u - n * off
	end
end

-- How high the middle of lights `list` (each with its q) has to be for the lowest of them to clear what's under it, and what they hang from:
-- from a (at about ref) on to b; and clear of whatever else is up there.
local function heightOver(P: any, list: { any }, a: any, b: any, ref: number): number
	local G, y = P.G, -math.huge
	local long = flat(b - a).Magnitude
	local h = ref
	for s = 0, long, 4 do
		local q = a:Lerp(b, s / math.max(long, 1))
		local y1, kind = G.at(q, h)
		if y1 and kind == "road" then
			h = y1
			y = math.max(y, y1 + P.height + 0.7)
		end
	end
	for _, l in list do
		local r = reachOf(P, l.arrow)
		for _, k in { 0, 1, -1 } do
			local y1 = G.at(l.q + rightOf(l.look) * (k * r.side), h)
			y = math.max(y, (y1 or h) + P.height + r.down)
		end
	end
	local function clear(y1: number): boolean
		for _, l in list do
			local r = reachOf(P, l.arrow)
			local q = at(l.q, y1 + (r.up - r.down) / 2)
			if G.crowded(CFrame.lookAt(q, q - l.look), Vector3.new(2 * r.side, r.up + r.down, 2.4)) then
				return false
			end
		end
		return true
	end
	for up = 0, 8 do
		if clear(y + up) then
			return y + up
		end
	end
	return y
end

-- An arm from pole `one` out over lights `list` of way w.
local function arm(P: any, w: any, one: any, list: { any })
	local far = 0
	for _, l in list do
		far = math.max(far, math.abs(l.x - out(w, one.at)))
	end
	local d0 = math.clamp(0.5 + far * 0.0095, if P.theirs then LightParts.BOOM else 0.55, 1.3)
	local back = LightParts.BACK + 0.2 + d0 / 2
	local e = w.o * (if list[1].x < out(w, one.at) then -1 else 1)
	local a = flat(one.at)
	inLine(P, w, list, a, a + e, back)
	local b = a + e * (list[#list].u + 0.35)
	local y = heightOver(P, list, a, b, one.at.Y)
	-- (clear of an arm of another's that it passes over)
	for _ = 1, 3 do
		for _, other in P.arms do
			if math.abs(other.y - y) < 1.5 and meets({ a, b }, { flat(other.a), flat(other.b) }) then
				y = other.y + 1.7
			end
		end
	end
	one.d = math.max(one.d, d0 + 0.35)
	one.top = math.max(one.top, y + 0.9)
	table.insert(P.arms, {
		n = w.n, a = at(a, y), b = at(b, y), y = y, d0 = d0, d1 = math.max(d0 * 0.62, if P.theirs then LightParts.BOOM else 0.42), long = far,
		first = list[1].u, pole = one,
	})
	for _, l in list do
		hang(P, w, l, l.q, y, l.look, { back = back, on = "arm" })
	end
end

-- A beam from pole a to pole b, over lights `list` of way w: where an arm would be too long.
local function beam(P: any, w: any, a: any, b: any, list: { any })
	local pa, pb = flat(a.at), flat(b.at)
	local d = 0.9
	local back = LightParts.BACK + 0.2 + d / 2
	inLine(P, w, list, pa, pb, back)
	local y = heightOver(P, list, pa, pb, a.at.Y)
	for _, one in { a, b } do
		one.d = math.max(one.d, 1.7)
		one.top = math.max(one.top, y + 4.2)
	end
	table.insert(P.arms, {
		n = w.n, a = at(pa, y), b = at(pb, y), y = y, d0 = d, d1 = d, long = (pb - pa).Magnitude, first = list[1].u, pole = a, beam = b,
	})
	for _, l in list do
		hang(P, w, l, l.q, y, l.look, { back = back, on = "arm" })
	end
end

-- A cable from pole a to pole b, lights `list` of way w hanging from it.
local function cable(P: any, w: any, a: any, b: any, list: { any })
	local pa, pb = flat(a.at), flat(b.at)
	local long = (pb - pa).Magnitude
	inLine(P, w, list, pa, pb, 0)
	local y = heightOver(P, list, pa, pb, a.at.Y)
	local up = 0
	for _, l in list do
		up = math.max(up, reachOf(P, l.arrow).up)
	end
	local sag = math.clamp(long * 0.045, 0.8, 6)
	local low = y + up + 0.8
	-- (over one that's hung between them already)
	for _, c in P.cables do
		low += if (c.a == a and c.b == b) or (c.a == b and c.b == a) then 0.7 else 0
	end
	local function over(u: number): number
		return low + sag * (2 * u / long - 1) ^ 2
	end
	local pts = { at(pa, over(0)) }
	for _, l in list do
		table.insert(pts, at(pa + (pb - pa).Unit * l.u, over(l.u)))
	end
	table.insert(pts, at(pb, over(long)))
	table.insert(P.cables, { n = w.n, points = pts, a = a, b = b })
	for _, one in { a, b } do
		one.top = math.max(one.top, low + sag + 0.7)
	end
	for _, l in list do
		-- (its housing right under the cable)
		hang(P, w, l, l.q - l.look * LightParts.BEHIND, y, l.look, { hang = over(l.u) - y, on = "cable" })
	end
end

-- Way w's lights over its lanes from across the intersection (wires: on cables); false where there's nowhere for a pole.
local function overhead(P: any, w: any, wires: boolean?): boolean
	local list = wanted(P, w)
	local high = P.height + 6
	if wires then
		local o = { d = 1, r = 1.35, high = high + 6, share = true }
		local a: any = farSpot(P, w, 1, o)
		a = if a and not a.kind then pole(P, w, a, 1, 1.35, "wire") else a
		local b = if a then farSpot(P, w, -1, o) else nil
		if a and b then
			cable(P, w, a, if b.kind then b else pole(P, w, b, 1, 1.35, "wire"), list)
		elseif a then
			arm(P, w, a, list)
		end
		return a ~= nil
	end
	local r = 1.35
	local spot = farSpot(P, w, 1, { d = 1, r = r, high = high })
	if not spot then
		return false
	end
	local x = out(w, spot.at)
	-- (how long the longest arm would be, with another from that far out)
	local function long(from: number?): number
		local most = 0
		for _, l in list do
			most = math.max(most, math.min(x - l.x, if from then math.abs(l.x - from) else math.huge))
		end
		return most
	end
	if long(nil) <= ARM then
		arm(P, w, pole(P, w, spot, 1, r, "arm"), list)
		return true
	end
	-- (too long for one: half of them from the median, or from the other side; or a beam all the way across)
	local other = medianSpot(P, w, r, 1, function(s: any): boolean
		return clearOf(P, w, s.at, w.x1)
	end)
	if not other or long(out(w, other.at)) > LONGEST then
		local o = farSpot(P, w, -1, { d = 1.6, r = 1.8, high = high })
		if (o and long(out(w, o.at)) > ARM) or (other and not o) then
			-- (square across, if there's room right over there)
			local even = if other then nil else farSpot(P, w, -1, { d = 1.6, r = 1.8, high = high, line = ahead(w, spot.at) })
			beam(P, w, pole(P, w, spot, 1.6, 1.8, "arm"), pole(P, w, other or even or o, 1.6, 1.8, "arm"), list)
			return true
		end
		other = o
	end
	local mine, its = {}, {}
	for _, l in list do
		table.insert(if not other or x - l.x <= math.abs(l.x - out(w, other.at)) then mine else its, l)
	end
	for _, half in { { spot, mine }, { other, its } } do
		if half[1] and #half[2] > 0 then
			arm(P, w, pole(P, w, half[1], 1, r, "arm"), half[2])
		end
	end
	return true
end

-- Way w's row of lights on a post of its own at `spot`, or on pole `on`, facing the traffic coming along `look`.
local function post(P: any, w: any, spot: any, look: any, kind: string, on: any?)
	local one = on or pole(P, w, spot, POST, 0.85, kind)
	local list, top = rowOn(P, w, one.at, one.d, look)
	for _, l in list do
		table.insert(P.lights, {
			n = w.n, cf = l.cf, group = l.group, arrow = l.arrow, back = l.back, aside = l.aside, on = "post", by = on, foot = one.at.Y,
		})
	end
	if not on then
		one.top = math.max(one.top, top + 0.25)
	end
end

-- Whether whoever stops first in each of way w's lanes has what's at plan point q before him, not too far to a side (he sits some 3 studs further back).
local function seen(w: any, q: any): boolean
	for _, lane in w.lanes do
		local v = flat(q - lane.at)
		if math.abs(v:Dot(rightOf(lane.look))) > 0.7 * (v:Dot(lane.look) + 3) then
			return false
		end
	end
	return true
end

-- A post by way w's stop line, on its traffic's outer side; or (alone: there are none across the intersection) as far past that as its first car needs to
-- see it, past the crosswalk, and only if each of its lanes does. False where there's no room.
local function nearPost(P: any, w: any, alone: boolean?): boolean
	local way = w.way
	local _, half = row(P, w)
	-- (as far on as it may be before the crosswalk)
	local on = if way.walk > 0 then math.min(3.2, (if way.line > 0 then way.line else BEFORE) - 1.3) else 3.2
	if alone then
		on = math.max(way.walk + 2.3, 13)
	end
	local e, u, look = way.edge(P.hand, -on)
	local spot = P.G.find(e + u * (half + 0.9), u, if alone then look else -look, {
		r = 0.85, d = POST, high = 14, ref = e.Y, also = function(s: any): boolean
			return (not alone or (seen(w, s.at) and ahead(w, s.at) < on + 6)) and rowFits(P, w, s.at, POST, w.d)
		end,
	})
	if spot then
		post(P, w, spot, w.d, "near")
	end
	return spot ~= nil
end

-- An arm over way w's lanes from its own near corner, right past its crosswalk (or a cable, where there are poles for one on both sides of it):
-- besides those across an intersection too wide to see them well; or (alone) instead of any there, then a beam to the road's other side where an arm
-- would be too long.
local function nearArm(P: any, w: any, alone: boolean?): boolean
	local way = w.way
	local past = math.max(way.walk, way.line, 2)
	local ends = {}
	for _, one in P.poles do
		for k, side in { P.hand, -P.hand } do
			local far = flat(one.at - (corner(way, side))).Magnitude
			if one.kind == "wire" and far < 16 and ahead(w, one.at) > past and (not ends[k] or far < ends[k].far) then
				ends[k] = { one = one, far = far }
			end
		end
	end
	if ends[1] and ends[2] and ends[1].one ~= ends[2].one then
		cable(P, w, ends[1].one, ends[2].one, wanted(P, w, alone))
		return true
	end
	local e, u, look = way.edge(P.hand, -(past + 2.3))
	local off = aside(P, w, 1)
	local p = e + u * 2.5
	local function ok(q: any): boolean
		return out(w, q) >= w.x1 + off and ahead(w, q) >= past + 1
	end
	-- (from one that's there already, if it's a tall one)
	local one: any = nil
	for _, o in P.poles do
		if not one and (o.kind == "arm" or o.kind == "wire") and flat(o.at - p).Magnitude < 9 and ahead(w, o.at) < past + 14 and ok(o.at)
			and clearOf(P, w, o.at, w.x0, o) then
			one = o
		end
	end
	local spot = if one then nil else P.G.find(p, u, look, {
		r = 1.35, d = 1, high = P.height + 6, ok = ok, also = function(s: any): boolean
			return clearOf(P, w, s.at, w.x0)
		end,
	})
	if alone and (one or spot) and out(w, (one or spot).at) - w.x0 > LONGEST then
		local e1, u1, look1 = way.edge(-P.hand, -(past + 2.3))
		local other = P.G.find(e1 + u1 * 2.5, u1, look1, { r = 1.8, d = 1.6, high = P.height + 6, ok = function(q: any): boolean
			return ahead(w, q) >= past + 1
		end })
		if other then
			beam(P, w, one or pole(P, w, spot, 1.6, 1.8, "arm"), pole(P, w, other, 1.6, 1.8, "arm"), wanted(P, w, true))
		end
		return other ~= nil
	end
	if one or spot then
		arm(P, w, one or pole(P, w, spot, 1, 1.35, "arm"), wanted(P, w, alone))
	end
	return one ~= nil or spot ~= nil
end

-- An arm over way w's lanes from beside its own road further on, where that runs along the intersection for a while: where there's no corner
-- across from it to stand on.
local function sideArm(P: any, w: any): boolean
	local off = aside(P, w, 1)
	for _, on in { 45, 65, 30, 90, 120 } do
		local e, u, look = w.way.edge(P.hand, -on)
		local spot = P.G.find(e + u * 2.5, u, look, {
			r = 1.35, d = 1, high = P.height + 6,
			ok = function(q: any): boolean
				local far, x = ahead(w, q), out(w, q)
				return x >= w.x1 + off and x - w.x0 <= LONGEST and far - P.back >= NEAREST and far <= w.most
			end,
			also = function(s: any): boolean
				return clearOf(P, w, s.at, w.x0)
			end,
		})
		if spot then
			arm(P, w, pole(P, w, spot, 1, 1.35, "arm"), wanted(P, w))
			return true
		end
	end
	return false
end

-- Posts: one by the stop line, one across the intersection (or on the median there); an arm over the lanes instead of that, for three or more, or
-- where one of them would see it too far off to the side.
local function posts(P: any, w: any): boolean
	local near = nearPost(P, w)
	local _, half = row(P, w)
	local function clear(s: any): boolean
		return rowFits(P, w, s.at, POST, toward(w, s.at))
	end
	local spot: any = nil
	if P.each ~= "Every Lane" or #w.lanes < 3 then
		spot = if #w.lanes > 1 then medianSpot(P, w, 0.85, POST, clear) else nil
		local p, u, v = across(P, w, 1)
		spot = spot or P.G.find(p + u * math.max(half - 1.4, 0), u, v, {
			r = 0.85, d = POST, high = 14, also = clear, ok = function(q: any): boolean
				local on = ahead(w, q)
				return on - P.back >= NEAREST and on <= w.most and out(w, q) >= w.x1 + half * 0.6
			end,
		})
		for _, x in if spot then { w.x0, w.x1 } else {} do
			if spot and math.abs(out(w, spot.at) - x) > 0.67 * ahead(w, spot.at) then
				spot = nil
			end
		end
	end
	if spot then
		post(P, w, spot, toward(w, spot.at), "far")
		return true
	end
	return overhead(P, w) or near
end

--------------------------------------------------------------------------------
-- What touches what
--------------------------------------------------------------------------------

-- An upright box: what fills lo to hi in frame cf (turned about y alone): { c (its middle), x, z (which way its sides lie), hx, hy, hz (half its size), of
-- (the pole it's part of; nil: none) }.
local function solid(cf: any, lo: any, hi: any, of: any?): any
	local h = (hi - lo) / 2
	return { c = cf * ((lo + hi) / 2), x = cf.XVector, z = cf.ZVector, hx = h.X, hy = h.Y, hz = h.Z, of = of }
end
-- (one round something d thick from a to b)
local function round(a: any, b: any, d: number): any
	local x = unit(b - a)
	return {
		c = (a + b) / 2, x = x, z = rightOf(x), hx = (flat(b - a).Magnitude + d) / 2, hy = (math.abs(b.Y - a.Y) + d) / 2, hz = d / 2,
	}
end
-- Whether two of those come nearer each other than `gap`.
local function clash(a: any, b: any, gap: number): boolean
	local v = b.c - a.c
	if math.abs(v.Y) > a.hy + b.hy + gap or math.max(math.abs(v.X), math.abs(v.Z)) > a.hx + a.hz + b.hx + b.hz + gap then
		return false
	end
	for _, n in { a.x, a.z, b.x, b.z } do
		local reach = a.hx * math.abs(a.x:Dot(n)) + a.hz * math.abs(a.z:Dot(n)) + b.hx * math.abs(b.x:Dot(n)) + b.hz * math.abs(b.z:Dot(n))
		if math.abs(v:Dot(n)) > reach + gap then
			return false
		end
	end
	return true
end
-- (a straight one from a to b, w wide and h high)
local function bar(a: any, b: any, w: number, h: number): any
	local x = unit(b - a)
	return { c = (a + b) / 2, x = x, z = rightOf(x), hx = flat(b - a).Magnitude / 2, hy = (math.abs(b.Y - a.Y) + h) / 2, hz = w / 2 }
end

-- What arm a is built of: { { name, from, to, how thick } }: thinner further out, in as many lengths as that takes; a beam: two of them, one over the
-- other, braced.
local function armLines(a: any): { any }
	local list = {}
	local function line(name: string, from: any, to: any, d: number)
		table.insert(list, { name, from, to, d })
	end
	local v = a.b - a.a
	if a.beam then
		local up = Vector3.new(0, 3.2, 0)
		line("LightArm", a.a, a.b, a.d0)
		line("LightArm", a.a + up, a.b + up, a.d0)
		local n = math.max(math.round(v.Magnitude / 14), 2)
		for k = 1, n do
			local p, q = a.a + v * ((k - 1) / n), a.a + v * (k / n)
			line("LightBrace", if k % 2 == 1 then p else p + up, if k % 2 == 1 then q + up else q, 0.45)
		end
		return list
	end
	local n = if a.long < 20 then 1 elseif a.long < 48 then 2 else 3
	for k = 1, n do
		local f = if n == 1 then 0.4 else (k - 1) / (n - 1)
		line("LightArm", a.a + v * ((k - 1) / n), a.a + v * (k / n) + (if k < n then v.Unit * 0.1 else Vector3.zero), a.d0 + (a.d1 - a.d0) * f)
	end
	-- (where it's bolted to the pole; and a long one, held up by a rod from the top of that)
	local e = v.Unit
	line("LightBracket", a.a + e * (a.pole.d / 2 - 0.1), a.a + e * (a.pole.d / 2 + 0.22), a.d0 + 0.5)
	if a.long > 50 then
		line("LightBrace", at(a.a, a.rod or a.pole.top - 0.3), a.a + v * 0.55 + Vector3.new(0, a.d0 / 2 - 0.1, 0), 0.25)
	end
	return list
end

-- Has pole `one` reach up to `top` for what's put on it: the rods from its top to its arms stay where they are (a.rod).
local function raise(P: any, one: any, top: number)
	for _, a in if one.top < top then P.arms else {} do
		if a.pole == one then
			a.rod = a.rod or one.top - 0.3
		end
	end
	one.top = math.max(one.top, top)
end

-- What light l (see P.lights) fills, and no more: boxes: its body, its lamps and visors before that, and what holds it (`short` studs of that left out
-- at its end).
local function fills(P: any, l: any, short: number): { any }
	local V, r = Vector3.new, reachOf(P, l.arrow, l.on)
	local list = { solid(l.cf, V(-r.side, -r.down, -(r.front or 0.05)), V(r.side, r.up, r.back or LightParts.BACK)) }
	if not r.front then
		local x, y = 0.87, 2.22
		if get(P.set, "LightsHeads") == "Horizontal" then
			x, y = 2.35, 0.75
		end
		table.insert(list, solid(l.cf, V(-x, -y, if get(P.set, "LightsVisors") == true then -LightParts.VISOR else -0.42), V(x, y, 0)))
	end
	if l.hang then
		table.insert(list, solid(l.cf, V(-0.15, 0, LightParts.BEHIND - 0.18), V(0.15, l.hang + 0.16, LightParts.BEHIND + 0.18)))
	elseif l.back then
		local a, b = l.cf * V(0, 0, r.back or LightParts.BACK), l.cf * V(l.aside or 0, 0, l.back)
		table.insert(list, bar(a, b - (b - a).Unit * math.min(short, (b - a).Magnitude * 0.9), 0.34, 0.5))
	end
	return list
end

-- What of ours is up there, each no bigger than it is: arms with what holds them up, cables, lights, poles: boxes; of: the light or the pole each is of.
local function builtOf(P: any): { any }
	local list = {}
	-- (in short lengths: a box round all of a slanting one would be mostly air)
	local function line(a: any, b: any, d: number)
		local n = math.max(math.ceil((b - a).Magnitude / 2), 1)
		for k = 1, n do
			table.insert(list, bar(a:Lerp(b, (k - 1) / n), a:Lerp(b, k / n), d, d))
		end
	end
	for _, a in P.arms do
		for _, l in armLines(a) do
			line(l[2], l[3], l[4])
		end
	end
	for _, c in P.cables do
		for k = 2, #c.points do
			line(c.points[k - 1], c.points[k], 0.14)
		end
	end
	for _, l in P.lights do
		for _, b in fills(P, l, 0) do
			b.of = l
			table.insert(list, b)
		end
	end
	for _, one in P.poles do
		table.insert(list, solid(CFrame.new(flat(one.at)), Vector3.new(-one.d / 2, one.at.Y, -one.d / 2), Vector3.new(one.d / 2, one.top, one.d / 2), one))
	end
	return list
end

-- (where else on its pole a light may go: how far out from the road, how much higher; the nearest first)
local ELSEWHERE = {}
for k = -8, 16 do
	for up = 0, 4, 0.5 do
		if k ~= 0 or up > 0 then
			table.insert(ELSEWHERE, { 0.25 * k, up, (if k < 0 then -0.4 else 0.25) * k + 1.2 * up })
		end
	end
end
table.sort(ELSEWHERE, function(a: any, b: any): boolean
	return if a[3] ~= b[3] then a[3] < b[3] else a[1] < b[1]
end)

-- Once all else is up: has every light put on a pole besides (see onPole) keep clear of the arms, rods, cables and lights there are, its own way's and the
-- others', and hang nowhere out over the road or a barrier along it. One that doesn't moves out from the road or up its pole; where that won't do either,
-- it's left out.
local function settle(P: any)
	for _, w in P.ways do
		local mine, built = {}, {}
		for _, l in P.lights do
			if l.n == w.n and l.by then
				table.insert(mine, l)
			end
		end
		if #mine == 0 then
			continue
		end
		local one = mine[1].by
		for _, b in builtOf(P) do
			if b.of ~= one and not table.find(mine, b.of) then
				table.insert(built, b)
			end
		end
		-- (light l so far out and up from where it is; once they're all past the pole, beside it instead of before it)
		local function moved(l: any, x: number, up: number): any
			local past, back = math.huge, l.back
			for _, m in mine do
				past = math.min(past, m.aside * P.hand + x - reachOf(P, m.arrow, m.on).side)
			end
			if past > one.d / 2 + 0.12 then
				back = (reachOf(P, l.arrow, l.on).back or LightParts.BACK) + 0.1
			end
			return { cf = l.cf + w.o * x + w.d * (l.back - back) + Vector3.new(0, up, 0), back = back, aside = l.aside + x * P.hand, arrow = l.arrow }
		end
		-- (whether there's road, or a barrier, under the edges of box b made `more` bigger all round, looked at every `step`: it can't be under its middle alone)
		local function over(b: any, more: number, step: number): boolean
			local hx, hz = b.hx + more, b.hz + more
			for _, side in { { b.x * hx, b.z * hz, hx }, { b.z * hz, b.x * hx, hz } } do
				local n = math.ceil(2 * side[3] / step)
				for i = 0, n do
					for _, e in { -1, 1 } do
						local y, kind = P.G.at(b.c + side[1] * (2 * i / n - 1) + side[2] * e, one.at.Y)
						if kind == "road" or (kind == "none" and (y :: number) > one.at.Y + 0.6) then
							return true
						end
					end
				end
			end
			return false
		end
		local function free(x: number, up: number, gap: number): boolean
			local boxes = {}
			for _, l in mine do
				for _, b in fills(P, moved(l, x, up), one.d / 2 + 0.1) do
					table.insert(boxes, b)
				end
			end
			for _, b in boxes do
				for _, other in built do
					if clash(b, other, gap) then
						return false
					end
				end
			end
			for _, l in if gap > 0 then mine else {} do
				local r = reachOf(P, l.arrow, l.on)
				if P.G.crowded(moved(l, x, up).cf * CFrame.new(0, (r.up - r.down) / 2, -0.43), Vector3.new(2 * r.side, r.up + r.down, 1.9)) then
					return false
				end
			end
			-- (closely only where there's any near)
			for _, b in boxes do
				if over(b, 0.3, 0.2) and over(b, gap + 0.01, 0.05) then
					return false
				end
			end
			return true
		end
		local x, up, room = 0, 0, free(0, 0, 0)
		for _, o in if room then {} else ELSEWHERE do
			if free(o[1], o[2], 0.12) then
				x, up, room = o[1], o[2], true
				break
			end
		end
		if room then
			for _, l in if x ~= 0 or up ~= 0 then mine else {} do
				local to = moved(l, x, up)
				l.cf, l.back, l.aside = to.cf, to.back, to.aside
			end
			raise(P, one, mine[1].cf.Y + 0.3)
		else
			for _, l in mine do
				table.remove(P.lights, table.find(P.lights, l))
			end
		end
	end
end

-- Another light on the pole way w's lights are on, at about eye level: none where it would hang out over the road (and see settle).
local function onPole(P: any, w: any)
	local one: any = nil
	for _, list in { P.arms, P.cables } do
		for _, a in list do
			one = one or (a.n == w.n and (a.pole or a.a)) or nil
		end
	end
	w.hangs = one ~= nil
	if one and rowFits(P, w, one.at, one.d, w.d, one) then
		post(P, w, nil, w.d, "arm", one)
	end
end

-- (and which of them have none, though it was asked for)
local function withoutOne(P: any)
	local ways, none = 0, 0
	for _, w in P.ways do
		if w.hangs then
			local has = false
			for _, l in P.lights do
				has = has or (l.n == w.n and l.by ~= nil)
			end
			ways += 1
			none += if has then 0 else 1
		end
	end
	if none > 0 then
		table.insert(P.notes, string.format("There was no room for the extra light on %s.",
			if none == ways then "any of its poles" elseif none == 1 then "one of its poles" else none .. " of its poles"))
	end
end

--------------------------------------------------------------------------------
-- What goes with them
--------------------------------------------------------------------------------

-- The pedestrian signals: one at each end of every crosswalk, facing along it to who comes across: on a pole within 6 studs, or a post of its
-- own.
local function signalsOf(P: any)
	for _, c in P.walks do
		local w = P.by[c.way]
		if not w then
			continue
		end
		local number = greenBy(P, w.n)
		local mid = (c.a + c.b) / 2
		for _, e in { { c.a, -c.along, c.b }, { c.b, c.along, c.a } } do
			local E, o = e[1], e[2]
			local toward = -o
			-- (whether one would hang out over the road on a pole r thick at p: its hoods' front, side to side)
			local function out(p: any, r: number, y: number): boolean
				local q = flat(p) + toward * (r + P.walk.front)
				return P.G.overRoad({ q, q + c.across * 0.7, q - c.across * 0.7 }, y)
			end
			local best: any, least = nil, 6
			for _, one in P.poles do
				local v = flat(one.at - E)
				local off = Vector2.new(math.max(math.abs(v:Dot(c.across)) - c.half, 0), math.max(v:Dot(o), 0)).Magnitude
				local free = v:Dot(o) > 0 and math.abs(one.at.Y - E.Y) < 3
				for _, f in one.faces do
					free = free and f:Dot(toward) < 0.6
				end
				if free and off < least and not out(one.at, one.d / 2, one.at.Y) then
					best, least = one, off
				end
			end
			if not best then
				-- (beside the crosswalk, nearer the intersection if there's room)
				local on = flat(P.site.middle - mid)
				local side = if on:Dot(c.across) > 0 then c.across else -c.across
				for _, s in { side, -side } do
					local spot = P.G.find(at(flat(E) + o * 1.9 + s * (c.half + 0.95), E.Y), o, s, {
						r = 0.6, d = 0.45, high = 9.5, ref = E.Y, also = function(q: any): boolean
							return not out(q.at, 0.22, q.at.Y)
						end,
					})
					if spot and (not best or spot.cost < best.cost) then
						best = spot
					end
				end
				if not best then
					continue
				end
				best = pole(P, w, best, 0.45, 0.6, "walk")
			end
			table.insert(best.faces, toward)
			local back = best.d / 2 + 0.15 + P.walk.deep
			local y = best.at.Y + SIGNAL + P.walk.high / 2
			best.top = math.max(best.top, y + P.walk.high / 2 - 0.3)
			local q = flat(best.at) + toward * back
			-- (its button to where they wait)
			local to = unit(flat(E) + o * 2 - flat(best.at))
			local b = flat(best.at) + to * (best.d / 2 - 0.02)
			table.insert(P.signals, {
				n = w.n, cf = CFrame.lookAt(at(q, y), at(q, y) + toward), crosses = w.n, number = number, back = back, from = e[3],
				button = CFrame.lookAt(at(b, best.at.Y + BUTTON), at(b, best.at.Y + BUTTON) + to),
			})
		end
	end
end

-- Where the control box stands: behind one of the poles, facing the road.
local function boxOf(P: any)
	local r = P.boxSize.X / 2 + 0.1
	for _, one in P.poles do
		if one.u and not one.deck and one.kind ~= "walk" then
			local v = rightOf(one.u)
			local best: any = nil
			for _, s in { v, -v } do
				local spot = P.G.find(one.at + one.u * 1.2 + s * (r + 2.6), one.u, s, {
					r = r, d = P.boxSize.X, high = P.boxSize.Y, ground = true,
				})
				if spot and (not best or spot.cost < best.cost) then
					best = spot
				end
			end
			if best then
				table.insert(P.G.taken, { at = best.at, r = r })
				P.box = { cf = CFrame.lookAt(best.at, best.at - one.u), low = best.low }
				return
			end
		end
	end
	table.insert(P.notes, "There was no room for a control box beside it.")
end

-- The signs with the names of the roads that cross (names: { [road's id] = its name }): on each way's arm by the pole, on a post's top, or on
-- the pole its cable hangs from.
local function namesOf(P: any, names: any)
	local any = false
	for _, w in P.ways do
		local text: string?, least = nil, 0.8
		for _, o in P.site.ways do
			local by = math.abs(o.look:Dot(w.d))
			if names[o.road] and by < least then
				text, least = names[o.road], by
			end
		end
		if not text or #w.lanes == 0 then
			continue
		end
		local wide, high = LightParts.streetSize(text, P.street)
		local done = false
		local function put(q: any, y: number, k: number)
			table.insert(P.names, {
				n = w.n, text = text, wide = wide * k, high = math.max(high * k, 0.8), cf = CFrame.lookAt(at(q, y), at(q, y) - w.d),
			})
			done = true
		end
		-- (the lights on pole `one` besides, where they hang before a sign y up on it)
		local function before(one: any, y: number): { any }
			local list = {}
			for _, l in P.lights do
				local r = reachOf(P, l.arrow, l.on)
				if l.by == one and l.cf.Y - r.down < y + high / 2 and l.cf.Y + r.up > y - high / 2 then
					table.insert(list, { cf = l.cf, side = r.side, up = r.up })
				end
			end
			return list
		end
		for _, a in P.arms do
			if not done and a.n == w.n then
				-- (as big as fits between the pole, or a light on it, and the first light over the road)
				local e = unit(a.b - a.a)
				-- (SR Studios' sign has its last word right at its end: further from what holds the arm)
				local from = a.pole.d / 2 + (if P.street then 0.6 else 0.3)
				for _, l in before(a.pole, a.y) do
					local wide1 = math.abs(l.cf.XVector:Dot(e)) * l.side + math.abs(l.cf.ZVector:Dot(e)) * LightParts.VISOR
					from = math.max(from, flat(l.cf.Position - a.a):Dot(e) + wide1 + 0.15)
				end
				local room = a.first - P.reach.light.side - 0.3 - from
				if room > 2.4 then
					local k = math.min(room / wide, 1)
					put(flat(a.a) + e * (from + wide * k / 2) - w.d * (a.d0 / 2 + 0.1), a.y, k)
				end
			end
		end
		-- (else over the top of its post, or up its pole; out from the road, where it would hang over that)
		for _, one in if done then {} else P.poles do
			if not done and one.n == w.n and one.kind ~= "walk" then
				local q = flat(one.at)
				if one.kind == "arm" or one.kind == "wire" then
					local y = one.at.Y + math.max(P.height + 1.2, 14)
					for _, l in before(one, y) do
						y = math.max(y, l.cf.Y + l.up + high / 2 + 0.15)
					end
					put(q - w.d * (one.d / 2 + 0.08), y, 1)
					-- (where the pole ends lower: that up to it)
					if one.top < y + 0.2 then
						raise(P, one, y + high / 2)
					end
				else
					local over = P.G.overRoad({ q + w.o * (wide / 2), q - w.o * (wide / 2) }, one.at.Y)
					put(if over then q + w.o * (wide / 2 - 0.3) else q, one.top + high / 2 + 0.05, 1)
				end
			end
		end
		any = any or done
	end
	if not any then
		table.insert(P.notes, "None of its roads has a name for a sign (Traffic > AI Traffic: Name), so it has none.")
	end
end

--------------------------------------------------------------------------------
-- Bike signals
--------------------------------------------------------------------------------

-- Whether one of them comes nearer than `gap` to the line from p to q.
local function hides(a: any, p: any, q: any, gap: number): boolean
	local o, v, t0, t1 = p - a.c, q - p, 0, 1
	for _, side in { { a.x, a.hx }, { Vector3.yAxis, a.hy }, { a.z, a.hz } } do
		local s, d, h = o:Dot(side[1]), v:Dot(side[1]), side[2] + gap
		if math.abs(d) < 1e-9 then
			t1 = if math.abs(s) > h then -1 else t1
		else
			local u, w = (-h - s) / d, (h - s) / d
			t0, t1 = math.max(t0, math.min(u, w)), math.min(t1, math.max(u, w))
		end
	end
	return t0 < t1
end

-- What there is of ours that a bike signal has to keep clear of: boxes (see solid).
local function thingsOf(P: any): { any }
	local list = {}
	local V = Vector3.new
	for _, l in P.lights do
		local r = reachOf(P, l.arrow, l.on)
		table.insert(list, solid(l.cf, V(-r.side, -r.down, -LightParts.VISOR - 0.05), V(r.side, r.up, LightParts.BACK)))
		if l.back then
			table.insert(list, round(l.cf * V(0, 0, LightParts.BACK), l.cf * V(l.aside or 0, 0, l.back), 0.45))
		end
	end
	local own = LightParts.model("WalkSignal", P.set)
	local h = if own then LightParts.WALK / 2 else Vector3.new(LightParts.WALK.X, P.walk.high, LightParts.WALK.Z) / 2
	for _, s in P.signals do
		local lo, hi = V(-h.X, -h.Y, -h.Z - 0.55), V(h.X, h.Y, s.back)
		if own then
			lo = lo:Min(if own.pivoted then own.lo else V(-own.long / 2, (own.lo.Y - own.hi.Y) / 2, h.Z - own.deep))
			hi = hi:Max(if own.pivoted then own.hi else V(own.long / 2, (own.hi.Y - own.lo.Y) / 2, h.Z))
		end
		table.insert(list, solid(s.cf, lo, hi))
	end
	for _, s in P.names do
		table.insert(list, solid(s.cf, V(-s.wide / 2, -s.high / 2, -0.1), V(s.wide / 2, s.high / 2, 0.1)))
	end
	for _, a in P.arms do
		local up = V(0, 3.2, 0)
		for _, off in if a.beam then { Vector3.zero, up / 2, up } else { Vector3.zero } do
			table.insert(list, round(a.a + off, a.b + off, a.d0 + 0.5))
		end
		if not a.beam and a.long > 50 then
			-- (the rod that holds up a long one)
			table.insert(list, round(at(a.a, a.pole.top - 0.3), a.a + (a.b - a.a) * 0.55, 0.3))
		end
	end
	for _, c in P.cables do
		for k = 2, #c.points do
			table.insert(list, round(c.points[k - 1], c.points[k], 0.3))
		end
	end
	if P.box then
		local b = P.boxSize
		table.insert(list, solid(P.box.cf, V(-b.X / 2, 0, -b.Z / 2), V(b.X / 2, b.Y, b.Z / 2)))
	end
	for _, one in P.poles do
		table.insert(list, solid(CFrame.new(flat(one.at)), V(-one.d / 2, one.at.Y, -one.d / 2), V(one.d / 2, one.top, one.d / 2), one))
	end
	return list
end

-- What has to stay in sight: lines, { from, to }: from where each lane's traffic stops, and a way before that, to the lamps of its lights that are ahead of
-- it, and to each pedestrian signal from the other side.
local function sightsOf(P: any): { any }
	local list = {}
	local apart = Vector3.new(0, 1.475, 0)
	for _, w in P.ways do
		for _, l in w.lanes do
			local name, also = P.groupOf[l], if w.turn and w.turn.shares == l then w.turn.name else nil
			for _, light in P.lights do
				if light.n ~= w.n or (light.group ~= name and light.group ~= also) then
					continue
				end
				local over = if get(P.set, "LightsHeads") == "Horizontal" then light.cf.XVector * 1.475 else apart
				local v = flat(light.cf.Position - l.at)
				for _, back in { 0, 25 } do
					local on, off = v:Dot(l.look) + back, math.abs(v:Dot(rightOf(l.look)))
					if on > 5 and off < (if light.on == "post" or P.each ~= "Every Lane" then 0.75 * on else 6) then
						for k = -1, 1 do
							table.insert(list, { l.at - l.look * back + Vector3.new(0, RIDER, 0), light.cf.Position + over * k - light.cf.ZVector * 0.5 })
						end
					end
				end
			end
		end
	end
	for _, s in P.signals do
		table.insert(list, { s.from + s.cf.LookVector * 2 + Vector3.new(0, RIDER, 0), s.cf.Position + s.cf.LookVector * 0.4 })
	end
	return list
end

-- (where on a pole one may hang: how far to a side, how much higher than it should be; the best first)
local MOUNTS = {}
for k = -12, 12 do
	for up = 0, 4.9, 0.35 do
		table.insert(MOUNTS, { 0.3 * k, up, 0.3 * math.abs(k) + up + (if k ~= 0 then 0.4 else 0) })
	end
end
table.sort(MOUNTS, function(a: any, b: any): boolean
	if math.abs(a[3] - b[3]) > 1e-6 then
		return a[3] < b[3]
	end
	return a[1] < b[1]
end)

-- Where the bike signals stand (see Where They Stand): P.bikes: { n, group, cf, back, aside (see LightParts.bike) }: for each bike lane that comes in one
-- across the intersection, at the corner on its side, or by the stop line, or both; by the other where there's no room at the one. Each on a pole that's
-- there already, clear of what's on that, or on a thin one of its own; never over the road, nor between anybody and their own light. Gives each way that
-- has any its group (w.bike), and leaves out those that have a number for them alone and got none.
local function bikesOf(P: any)
	local G, r = P.G, P.reach.bike
	local where = get(P.set, "LightsBikeAt")
	local things, sights = thingsOf(P), sightsOf(P)

	-- (from where lane b's riders see one in frame cf: at the line, and further back)
	local function linesTo(b: any, cf: any): { any }
		local list = {}
		for _, back in { 0, 20 } do
			for _, y in r.lamps do
				table.insert(list, { b.at - b.look * back + Vector3.new(0, RIDER, 0), cf * Vector3.new(0, y, -0.4) })
			end
		end
		return list
	end
	-- (what holds one in frame cf, but for what of that is at the pole itself, d thick)
	local function bracket(cf: any, back: number, aside: number, d: number): any
		local a, b = cf * Vector3.new(0, 0, r.back + 0.03), cf * Vector3.new(aside, 0, back)
		return round(a, b - (b - a).Unit * math.min(d / 2 + 0.3, (b - a).Magnitude * 0.9), 0.3)
	end
	-- (whether one for lane b may be in frame cf, held by `arm`, on a pole that stands foot high; more: what's new of that pole; near: what's near enough
	-- to touch)
	local function room(b: any, cf: any, arm: any, foot: number, more: any, near: { any }): boolean
		local box = solid(cf, Vector3.new(-r.side, -r.down, -r.front), Vector3.new(r.side, r.up, r.back))
		for _, t in near do
			if clash(box, t, 0.06) or clash(arm, t, 0) or (more and clash(more, t, 0.06)) then
				return false
			end
		end
		for x = -1, 1, 0.5 do
			for _, z in { -r.front - 0.2, -r.front / 2, 0, r.back + 0.1 } do
				-- (nor over a barrier along it)
				local y, kind = G.at(cf * Vector3.new(x * (r.side + 0.15), 0, z), foot)
				if kind == "road" or (kind == "none" and (y :: number) > foot + 0.6) then
					return false
				end
			end
		end
		if G.crowded(cf * CFrame.new(0, (r.up - r.down) / 2, (r.back - r.front) / 2), Vector3.new(2 * r.side, r.up + r.down, r.front + r.back)) then
			return false
		end
		for _, l in linesTo(b, cf) do
			for _, t in things do
				if hides(t, l[1], l[2], 0.12) then
					return false
				end
			end
		end
		for _, l in sights do
			if hides(box, l[1], l[2], 0.1) or (more and hides(more, l[1], l[2], 0.1)) then
				return false
			end
		end
		return true
	end
	-- (its frame on a pole at q, d thick, its lowest `low` over the foot of that, facing plan point aim, that pole `aside` to a side; how far behind its
	-- middle that is)
	local function frame(q: any, d: number, low: number, aim: any, aside: number): (any, number)
		local back = r.back + 0.12 + d / 2
		local p, look = q, nil :: any
		for _ = 1, 3 do
			look = unit(p - aim)
			p = at(flat(q) - look * back + rightOf(look) * aside, q.Y + low + r.down)
		end
		return CFrame.lookAt(p, p - look), back
	end
	-- One for way w's lane b, its lowest `low` high, by p (u, v: see G.find), where ok(q) says; aim: the point it faces; far: how near p a pole that's there
	-- has to be. False where there's no room.
	local function place(w: any, b: any, p: any, u: any, v: any, low: number, aim: any, far: number, ok: (any) -> boolean): boolean
		local best: any, least = nil, math.huge
		for _, one in P.poles do
			local off = flat(one.at - p).Magnitude
			if off > far or math.abs(one.at.Y - p.Y) > 3 then
				continue
			end
			local hull, near = solid(CFrame.new(one.at), Vector3.new(-6, -1, -6), Vector3.new(6, 40, 6)), {}
			for _, t in things do
				if t.of ~= one and clash(hull, t, 0) then
					table.insert(near, t)
				end
			end
			for _, m in MOUNTS do
				if 0.3 * off + m[3] >= least then
					break
				end
				local cf, back = frame(one.at, one.d, low + m[2], aim, m[1])
				local top = cf.Y + 0.25
				if top > one.top and (one.kind == "arm" or one.kind == "wire") then
					continue
				end
				local more = if top > one.top
					then solid(CFrame.new(flat(one.at)), Vector3.new(-one.d / 2, one.top, -one.d / 2), Vector3.new(one.d / 2, top, one.d / 2), one)
					else nil
				if ok(cf.Position) and room(b, cf, bracket(cf, back, m[1], one.d), one.at.Y, more, near) then
					best, least = { cf = cf, back = back, aside = m[1], one = one, more = more, top = top }, 0.3 * off + m[3]
				end
			end
		end
		if not best then
			local d = 0.45
			local spot = G.find(p, u, v, {
				r = 0.6, d = d, high = low + r.down + r.up, ref = p.Y, ok = function(q: any): boolean
					return flat(q - p).Magnitude < 16 and ok(q)
				end, also = function(s: any): boolean
					local cf, back = frame(s.at, d, low, aim, 0)
					local top = cf.Y + 0.25
					local more = solid(CFrame.new(flat(s.at)), Vector3.new(-d / 2, s.at.Y, -d / 2), Vector3.new(d / 2, top, d / 2))
					if not ok(cf.Position) or not room(b, cf, bracket(cf, back, 0, d), s.at.Y, more, things) then
						return false
					end
					best = { cf = cf, back = back, aside = 0, more = more, top = top }
					return true
				end,
			})
			if not spot then
				return false
			end
			best.one = pole(P, w, spot, d, 0.6, "bike")
		end
		if best.more then
			best.more.of = best.one
			table.insert(things, best.more)
		end
		best.one.top = math.max(best.one.top, best.top)
		table.insert(things, solid(best.cf, Vector3.new(-r.side, -r.down, -r.front), Vector3.new(r.side, r.up, r.back)))
		table.insert(things, bracket(best.cf, best.back, best.aside, best.one.d))
		for _, l in linesTo(b, best.cf) do
			table.insert(sights, l)
		end
		table.insert(P.bikes, { n = w.n, group = w.n .. "B", cf = best.cf, back = best.back, aside = best.aside })
		return true
	end

	-- Across the intersection: at the far corner on its side, or another one that lies well ahead of it.
	local function far(w: any, b: any): boolean
		local corners = {}
		-- (past the middle of the intersection, no more than 30 degrees to a side)
		local least = math.max(flat(P.site.middle - b.at):Dot(b.look), 15)
		local function ok(q: any): boolean
			local v = flat(q - b.at)
			local on = v:Dot(b.look)
			return on > least and v.Magnitude < SEEN and math.abs(v:Dot(rightOf(b.look))) < 0.6 * on
		end
		local function add(first: boolean, p: any, u: any, v: any)
			local o = flat(p - b.at)
			local on, x = o:Dot(b.look), o:Dot(rightOf(b.look)) * b.side
			if on > least - 4 and on < SEEN + 10 and math.abs(x) < 0.6 * on + 6 then
				table.insert(corners, { p, u, v, if first then 0 else 1 + (if x > -4 then x else 15 - x) + 0.25 * on })
			end
		end
		add(true, across(P, w, b.side * P.hand))
		for _, way in P.site.ways do
			for _, e in if way == w.way then {} else { 1, -1 } do
				add(false, corner(way, e))
			end
		end
		table.sort(corners, function(a: any, c: any): boolean
			return a[4] < c[4]
		end)
		for _, c in corners do
			if place(w, b, at(c[1], c[1].Y), c[2], c[3], BIKE, b.at - b.look * 4, BY, ok) then
				return true
			end
		end
		return false
	end
	-- By the stop line: off the pavement beside its lane; `most` studs off at the most.
	local function near(w: any, b: any, most: number): boolean
		local way = w.way
		local on = if way.walk > 0 then math.min(3.2, (if way.line > 0 then way.line else BEFORE) - 1.3) else 3.2
		local side = rightOf(b.look) * b.side
		local from, y = b.at + b.look * on, b.at.Y
		local p: any = nil
		for x = b.width / 2, 24, 0.5 do
			local y1, kind = G.at(from + side * x, y)
			if kind ~= "road" then
				p = at(from + side * (x + 0.9), y)
				break
			end
			y = y1 :: number
		end
		return p ~= nil and place(w, b, p, side, b.look, EYE, b.at - b.look * 6, BESIDE, function(q: any): boolean
			local v = flat(q - b.at)
			local ahead1, x = v:Dot(b.look), v:Dot(side)
			return ahead1 > 1 and v.Magnitude < most and x > b.width / 2 and x < 2 + 2 * ahead1
		end)
	end

	local lanes, without = 0, 0
	for _, w in P.ways do
		for _, b in w.way.bikes do
			lanes += 1
			local done = where ~= "By The Stop Line" and far(w, b)
			if where ~= "Across The Intersection" or not done then
				done = near(w, b, 15) or done
			end
			-- (or past the lanes that turn, where those lie between its lane and the edge)
			done = done or (where == "By The Stop Line" and far(w, b)) or near(w, b, 30)
			if done and not w.bike then
				w.bike = { name = w.n .. "B", w = w, lanes = w.way.bikes, bike = true }
				P.groups[w.bike.name] = w.bike
			end
			without += if done then 0 else 1
		end
	end
	for k = #P.ways, 1, -1 do
		local w = P.ways[k]
		if w.bikesOnly and not w.bike then
			table.remove(P.ways, k)
			P.by[w.i] = nil
		end
	end
	if lanes == 0 then
		table.insert(P.notes, "No bike lane comes in on any of its roads, so it has no bike signals.")
	elseif without > 0 then
		table.insert(P.notes, string.format("There was no room for a bike signal for %s.",
			if without == lanes then "any of its bike lanes" elseif without == 1 then "one of its bike lanes" else without .. " of its bike lanes"))
	end
end

--------------------------------------------------------------------------------
-- All of it
--------------------------------------------------------------------------------

-- Everything about the lights of `site` (see JunctionSites) with settings `set`, nothing built: { ways (see numbered), groups, groupOf (each
-- lane's group), phases, rest (the phase it rests in; 0: none), poles, arms, cables, lights, bikes (its bike signals), signals, names, box, walks (its
-- crosswalks), notes };
-- nil and why there can't be any. more (optional): { Y (rays: see StopSites.rays), ours (what never counts as standing there; nil: nothing's
-- looked for but by rays), stripes (the parts crosswalks are painted with), names (the roads', by id), over (how high whatever else hangs over
-- them is) }.
function TrafficLights.plan(site: any, set: any, more: any?): (any, string?)
	local o = more or {}
	if site.ring then
		return nil, "a roundabout has none: traffic gives way there"
	end
	local coming = 0
	for _, way in site.ways do
		coming += if #way.lanes > 0 then 1 else 0
	end
	if coming < 2 then
		return nil, "traffic only comes in on one side there"
	end
	local own, ownArrow = LightParts.model("TrafficLight", set), LightParts.model("ArrowLight", set)
	local lying, plates = get(set, "LightsHeads") == "Horizontal", get(set, "LightsBackplates") == true
	-- (a style's: see SignalStyles)
	local style = if own then nil else SignalStyles.of(set.LightsModels)
	local light = if style and style.head then LightParts.styleReach(style, true, lying, plates, false) else LightParts.reach(lying, plates, own)
	local biking = get(set, "LightsBike") == true
	local P: any = {
		site = site, set = set, hand = if site.left then -1 else 1, across = if site.left then "Right" else "Left", ways = {}, by = {}, groups = {},
		groupOf = {}, phases = {}, poles = {}, arms = {}, cables = {}, lights = {}, bikes = {}, signals = {}, names = {}, notes = {},
		walking = get(set, "LightsWalk") == true, biking = biking, each = get(set, "LightsEach"),
		height = math.max(number(set, "LightsHeight", 8, 60), o.over or 0), back = LightParts.BACK + 0.9,
		reach = {
			light = light, arrow = if ownArrow then LightParts.reach(lying, plates, ownArrow)
				elseif style and style.head then LightParts.styleReach(style, true, lying, plates, true)
				else light,
			post = if style and style.over then {
				light = LightParts.styleReach(style, false, lying, plates, false),
				arrow = if ownArrow then LightParts.reach(lying, plates, ownArrow) else LightParts.styleReach(style, false, lying, plates, true),
			} else nil,
			bike = LightParts.bikeReach(plates, get(set, "LightsVisors") == true, if biking then LightParts.model("BikeSignal", set) else nil),
		},
		-- (with SR Studios' models: poles and arms as thick as theirs; how big the other pieces are)
		theirs = LightParts.their("Light", set) ~= nil, street = LightParts.their("Street", set), style = style,
		walk = LightParts.walkSize(LightParts.model("WalkSignal", set), get(set, "LightsWalkEnd") == "Yellow Person"),
		boxSize = LightParts.boxSize(LightParts.model("LightBox", set)),
	}
	P.G = groundOf(site, o.Y or StopSites.rays({}), o.ours, o.stripes or {})
	P.walks = crosswalksOf(site, P.G)
	P.G.walks = P.walks
	numbered(P)
	groupsOf(P)
	phasesOf(P)
	local on = get(set, "LightsOn")
	local near = 0
	-- (none across the intersection: they're where cars stop, but where there's no room for that)
	local far = get(set, "LightsFar") ~= false
	for _, w in P.ways do
		if not far and #w.lanes > 0 then
			-- (a post, if that's what they're on and each of its lanes sees it there; else an arm over those, with another light on its pole; where there's no
			-- room for that: what there's room for by the stop line, and those across the intersection)
			if on == "Posts" and nearPost(P, w, true) then
				continue
			elseif nearArm(P, w, true) then
				if on == "Posts" then
					onPole(P, w)
					w.hangs = nil
				end
				continue
			elseif on ~= "Posts" and get(set, "LightsNearSide") ~= true then
				nearPost(P, w)
			end
		end
		if #w.lanes > 0 and not (if on == "Posts" then posts(P, w) else overhead(P, w, on == "Span Wires")) then
			-- (no room for a pole across from it, as where two wide roads lie on one another for a while: on its own side)
			if not (sideArm(P, w) or nearArm(P, w) or nearPost(P, w)) then
				return nil, "there's no room beside the road for their poles"
			end
			near += 1
		end
	end
	if near > 0 then
		table.insert(P.notes, string.format("Those of %s hang from its own side: there's no room for a pole across from it.",
			if near == 1 then "one way in" else near .. " ways in"))
	end
	for _, w in P.ways do
		local late = false
		for _, l in P.lights do
			late = late or (l.n == w.n and ahead(w, l.cf.Position) > w.most)
		end
		if late then
			nearArm(P, w)
		end
		if #w.lanes > 0 and on ~= "Posts" and get(set, "LightsPoleLight") == true then
			onPole(P, w)
		end
	end
	for _, w in P.ways do
		if #w.lanes > 0 and on ~= "Posts" and get(set, "LightsNearSide") == true then
			nearPost(P, w)
		end
	end
	settle(P)
	withoutOne(P)
	if P.walking then
		signalsOf(P)
		if #P.walks == 0 then
			table.insert(P.notes, "None of its roads has a crosswalk, so it has no pedestrian signals: select them, set Crosswalks to Always "
				.. "(Junctions > Intersections) and press Apply Intersection Settings To Selected Roads.")
		end
	end
	if get(set, "LightsBox") == true then
		boxOf(P)
	end
	if get(set, "LightsNames") == true then
		namesOf(P, o.names or {})
	end
	if biking then
		bikesOf(P)
		bikePhases(P)
	end
	return P, nil
end

-- A box nothing shows of, called `name`, size big at cf (locked: a click in Studio goes through it to the road).
local function zone(parent: any, name: string, cf: any, size: any): any
	local p: any = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	p.Transparency, p.Locked = 1, true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size, p.CFrame = size, cf
	p.Parent = parent
	return p
end

-- Where those who come in on way w wait (see LightScript), into parent: a box over `lanes` (those of its cars, or its bikes'), with where each stops;
-- mark(a, l, k): that attachment's name and attributes.
local function detection(w: any, parent: any, lanes: { any }, mark: (any, any, number) -> ())
	local way = w.way
	local first, last = lanes[1], lanes[#lanes]
	local mid = (first.at + last.at) / 2
	local p0, l0 = way.middle(0)
	local x, f = flat(mid - p0):Dot(rightOf(l0)), flat(mid - p0):Dot(l0)
	local function behind(back: number): any
		local p, look = way.middle(back - f)
		return p + rightOf(look) * x
	end
	-- (as far back as its road goes; round a bend, as wide as takes its lanes in)
	local tail = behind(ZONE)
	if (tail - mid).Magnitude < 4 then
		tail = mid - w.d * 4
	end
	local bent = math.abs(flat(behind(ZONE / 2) - (mid + tail) / 2):Dot(rightOf(unit(mid - tail))))
	local wide = math.abs(flat(last.at - first.at):Dot(rightOf(w.d))) + (first.width + last.width) / 2 + 2 * bent
	local cf = CFrame.lookAt((mid + tail) / 2, mid)
	cf += cf.UpVector * (TALL / 2)
	local box = zone(parent, tostring(w.n), cf, Vector3.new(wide, TALL, (mid - tail).Magnitude))
	for k, l in lanes do
		local a: any = Instance.new("Attachment")
		a.CFrame = cf:ToObjectSpace(CFrame.lookAt(l.at, l.at + l.look))
		mark(a, l, k)
		a.Parent = box
	end
end

-- The same over all of the intersection, from stop line to stop line.
local function radius(P: any, parent: any)
	local site = P.site
	local first = P.ways[1]
	for _, w in P.ways do
		first = if first.bikesOnly then w else first
	end
	local d = first.d
	local r = rightOf(d)
	local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, way in site.ways do
		for _, p in { way.at, (way.edge(1, 0)), (way.edge(-1, 0)) } do
			local v = p - site.middle
			local q = Vector3.new(v:Dot(r), v.Y, v:Dot(d))
			lo, hi = lo:Min(q), hi:Max(q)
		end
	end
	local mid = (lo + hi) / 2
	local c = site.middle + r * mid.X + d * mid.Z + Vector3.new(0, mid.Y + TALL / 2, 0)
	zone(parent, "IntersectionRadius", CFrame.lookAt(c, c + d), Vector3.new(hi.X - lo.X, TALL + hi.Y - lo.Y, hi.Z - lo.Z))
end

-- Pole `one` into parent: on its base, or on a bracket off the deck.
local function standPole(parent: any, one: any, look: any)
	local foot = one.at.Y
	-- (one as thick as SR Studios' own has what goes with that; square to the road)
	local mast = (one.kind == "arm" or one.kind == "wire") and math.abs(one.d - LightParts.MAST) < 0.02
	local square = CFrame.lookAt(Vector3.zero, if one.u then unit(one.u) else Vector3.zAxis)
	if one.deck then
		local a, b = at(one.deck, foot - 0.45), at(one.at, foot - 0.45)
		LightParts.bar(parent, "LightBase", a, b + unit(b - a) * one.r, 2 * one.r, 0.7, look.foot, true)
	elseif mast and look.own.base then
		-- (its plate with the bolts in it, on its concrete; that down to the lowest ground under it)
		local own = look.own.base
		LightParts.fitting(parent, "LightBase", own, square + one.at, look)
		if foot - one.low > 0.03 then
			local deep = foot - one.low + 0.2
			LightParts.piece(parent, "LightBase", Vector3.new(own.hi.X - own.lo.X, deep, own.hi.Z - own.lo.Z), square + at(one.at, foot + 0.02 - deep / 2), look.foot, true)
		end
	else
		LightParts.tube(parent, "LightBase", at(one.at, one.low - 0.3), at(one.at, foot + 0.3), 2 * one.r, look.foot, true)
	end
	LightParts.tube(parent, "LightPole", at(one.at, foot - 0.2), at(one.at, one.top), one.d, look.pole, true)
	if mast and look.own.cap then
		LightParts.fitting(parent, "LightCap", look.own.cap, square + at(one.at, one.top), look)
	end
end

-- What of theirs is on arm a: a ring round it where each light hangs, and its end.
local function armFittings(P: any, parent: any, a: any, look: any)
	local e = (a.b - a.a).Unit
	for _, l in if look.own.ring then P.lights else {} do
		local v = l.cf * Vector3.new(0, 0, l.back or 0) - a.a
		local u = v:Dot(e)
		if l.on == "arm" and l.n == a.n and u > 0 and (v - e * u).Magnitude < 0.3 and (a.a + e * u - a.b).Magnitude < a.long + 1 then
			LightParts.fitting(parent, "LightRing", look.own.ring, CFrame.lookAt(a.a + e * u, a.b + e), look)
		end
	end
	if look.own.tip then
		LightParts.fitting(parent, "LightCap", look.own.tip, CFrame.lookAt(a.b, a.b + e), look)
	end
end

-- Builds the lights of rec (see AddOns; its settings) at the intersection it's at (W.site), on what's there (W: see StopSites.world; W.rays: a
-- preview's own): the Model (unparented), and { total (parts), said, note, refused (why it has no script, if it was to have one) }; or nil and why there
-- can't be any.
function TrafficLights.build(rec: any, W: any): (any, any)
	local site = W.site(rec)
	if not site then
		return nil, "there's no intersection there any more"
	end
	local set = rec.settings
	-- (SR Studios' models, read the first time any are wanted: those of the world are made of them)
	local lacking = (set.LightsModels == "SR Studios" or SignalStyles.of(set.LightsModels) ~= nil) and not Config.outside(LightModels.ready)
	-- (trams' wires over its roads: the lights hang over those)
	local over, names, stripes = 0, {}, {}
	for _, line in W.lines or {} do
		local its = line.settings or {}
		for _, id in if get(its, "TramWires") ~= "None" then line.on or {} else {} do
			if table.find(site.roads, id) then
				over = math.max(over, (tonumber(get(its, "TramWireHeight")) or 0) + 1)
			end
		end
	end
	for _, id in site.roads do
		local r = W.recs and W.recs[id]
		local name = r and type(r.traffic) == "table" and r.traffic.name
		names[id] = if type(name) == "string" and string.match(name, "%S") then name else nil
		for _, p in if r and r.model then r.model:GetDescendants() else {} do
			if p.Name == "Crosswalk" and p.ClassName == "Part" and math.max(p.Size.X, p.Size.Z) < 20
				and flat(p.Position - site.middle).Magnitude < site.reach + 60 then
				table.insert(stripes, p)
			end
		end
	end
	local P, why = TrafficLights.plan(site, set, {
		Y = (W.rays or StopSites.rays)({ rec.model }), ours = if W.rays then nil else { rec.model }, names = names, over = over, stripes = stripes,
	})
	if not P then
		return nil, why
	end
	if lacking then
		table.insert(P.notes, LightModels.why())
	end
	rec.points, rec.on = { site.middle }, table.clone(site.roads)
	P.warnings = if get(set, "LightsWarn") == true then LightWarnings.plan(P, rec, W) else {}
	local model = Instance.new("Model")
	local refused: string? = nil
	model.Name = "TrafficLights"
	RoadData.withSettings(set, function()
		local look = LightParts.look(set)
		local holder = {}
		for _, w in P.ways do
			local m = Instance.new("Model")
			m.Name = tostring(w.n)
			m:SetAttribute("Way", w.n)
			m:SetAttribute("Road", w.way.road)
			m:SetAttribute("Heading", w.way.look)
			m.WorldPivot = CFrame.lookAt(w.way.at, w.way.at + w.way.look)
			m.Parent = model
			holder[w.n] = m
		end
		local how = {
			look = look, flat = get(set, "LightsHeads") == "Horizontal", hand = P.hand, plates = get(set, "LightsBackplates") == true,
			visors = get(set, "LightsVisors") == true,
		}
		for _, l in P.lights do
			l.thick = if l.by then l.by.d else POST
			LightParts.head(holder[l.n], l.cf, setmetatable(l, { __index = how }))
		end
		for _, b in P.bikes do
			LightParts.bike(holder[b.n], b.cf, setmetatable(b, { __index = how }))
		end
		for _, one in P.poles do
			standPole(holder[one.n], one, look)
		end
		for _, a in P.arms do
			for _, l in armLines(a) do
				LightParts.tube(holder[a.n], l[1], l[2], l[3], l[4], look.pole)
			end
			if not a.beam and math.abs(a.d0 - LightParts.BOOM) < 0.02 then
				armFittings(P, holder[a.n], a, look)
			end
		end
		for _, c in P.cables do
			for k = 2, #c.points do
				LightParts.tube(holder[c.n], "LightArm", c.points[k - 1], c.points[k], 0.14, look.cable)
			end
		end
		for _, s in P.names do
			LightParts.street(holder[s.n], s.cf, s.wide, s.high, s.text, look.own.street)
		end
		for _, s in P.signals do
			local folder: any = holder[s.n]:FindFirstChild("PSignals")
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = "PSignals"
				folder.Parent = holder[s.n]
			end
			local m = LightParts.walk(folder, s.cf, {
				look = look, crosses = s.crosses, number = s.number, style = get(set, "LightsWalkStyle"), timer = get(set, "LightsWalkTimer") == true,
				back = s.back,
			})
			if get(set, "LightsWalkButtons") == true then
				LightParts.button(m, s.button, look)
			end
		end
		for _, one in P.warnings do
			local folder: any = holder[one.n]:FindFirstChild("WSignals")
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = "WSignals"
				folder.Parent = holder[one.n]
			end
			LightWarnings.build(folder, one, P, look)
		end
		local zones = Instance.new("Model")
		zones.Name = "DetectionParts"
		for _, w in P.ways do
			if #w.lanes > 0 then
				detection(w, zones, w.lanes, function(a: any, l: any, k: number)
					a.Name = "Lane" .. k
					a:SetAttribute("Group", P.groupOf[l])
					-- (the arrow for those who turn there, where they share the lane)
					a:SetAttribute("Also", if w.turn and w.turn.shares == l then w.turn.name else nil)
				end)
			end
		end
		for _, w in P.ways do
			if w.bike then
				detection(w, zones, w.bike.lanes, function(a: any, l: any, k: number)
					a.Name = "Bike" .. k
					a:SetAttribute("Group", w.bike.name)
					a:SetAttribute("Bike", true)
					a:SetAttribute("Width", l.width)
				end)
			end
		end
		zones.Parent = model
		radius(P, model)
		if P.box then
			LightParts.box(model, P.box.cf, P.box.low, look)
		end
		-- (what LightScript goes by)
		model:SetAttribute("RoadBuilderLights", 1)
		model:SetAttribute("Junction", site.key)
		model:SetAttribute("Plan", HttpService:JSONEncode(P.phases))
		model:SetAttribute("Working", true)
		model:SetAttribute("Cycle", get(set, "LightsCycle"))
		for name, key in {
			GreenTime = "LightsGreen", ArrowTime = "LightsArrow", YellowTime = "LightsYellow", AllRedTime = "LightsAllRed", WalkTime = "LightsWalkTime",
		} do
			model:SetAttribute(name, get(set, key))
		end
		-- (these only where they're on)
		local both, blinks, ends = tonumber(get(set, "LightsRedYellow")) or 0, tonumber(get(set, "LightsGreenFlash")) or 0, get(set, "LightsWalkEnd")
		model:SetAttribute("RedYellowTime", if both > 0 then both else nil)
		model:SetAttribute("GreenFlashTime", if blinks > 0 then blinks else nil)
		model:SetAttribute("WalkEnd", if ends ~= "Flashing Hand" then ends else nil)
		if P.biking then
			model:SetAttribute("BikeTime", get(set, "LightsBikeGreen"))
			model:SetAttribute("BikeHeadStart", get(set, "LightsBikeLead"))
		end
		if get(set, "LightsWarn") == true then
			model:SetAttribute("WarnTime", get(set, "LightsWarnEarly"))
		end
		model:SetAttribute("RestPhase", P.rest)
		if get(set, "LightsWorking") == true then
			refused = LightScript.install(model, set)
		end
	end)
	local total, ways = 0, 0
	for _, d in model:GetDescendants() do
		total += if d:IsA("BasePart") then 1 else 0
	end
	for _, w in P.ways do
		ways += if #w.lanes > 0 then 1 else 0
	end
	local said = string.format("%d ways, %d lights", ways, #P.lights)
	if #P.signals > 0 then
		said ..= string.format(", %d pedestrian signals", #P.signals)
	end
	for _, more in { { #P.bikes, "bike signal" }, { #P.warnings, "warning sign" } } do
		if more[1] > 0 then
			said ..= string.format(", %d %s%s", more[1], more[2], if more[1] == 1 then "" else "s")
		end
	end
	return model, { total = total, said = said, note = if #P.notes > 0 then table.concat(P.notes, " ") else nil, refused = refused, bikes = #P.bikes }
end

return TrafficLights
