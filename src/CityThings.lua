--[[
	CityThings: What a city's roads have on them and beside them (see CityRoads), from the dots of the map and its lines to walk along: sidewalks
	drawn as lines of their own, and which sides of a street have one (walks: before it's put together to roads), then, on the roads as they'll lie (place):
	crosswalks and speed bumps between intersections, traffic lights, stop and yield signs, bus stops, the lanes that turn at intersections, and street
	furniture (lamps, trees, benches: beside a street that street's own, elsewhere by itself).
	What each dot is comes from CityTags.node; here is where: on which road, how far along it, at which intersection, for which way.
]]

local CityLines = require(script.Parent.CityLines)
local CityStreets = require(script.Parent.CityStreets)
local CityTags = require(script.Parent.CityTags)
local Config = require(script.Parent.Config)

local far, way, dot, rightOf, off, between = CityLines.far, CityLines.way, CityLines.dot, CityLines.rightOf, CityLines.off, CityLines.between
local along, at, wayAt, project = CityLines.along, CityLines.at, CityLines.wayAt, CityLines.project

local CityThings: any = {}

-- a line to walk along is a street's sidewalk where it runs its way (COS: the cosine of the angle between them), no further than BESIDE studs
-- off its edge, for ALONG of its length; a side has a sidewalk where such lines cover COVERED of it, and none where they cover less than BARE
-- of its length; between a street and a service way it's the street's, unless that's so many studs further off (STREETS)
local COS, BESIDE, ALONG, COVERED, BARE, STREETS = 0.85, 50, 0.6, 0.4, 0.15, 30
-- how far past the edge of the road crossed a crosswalk is still the intersection's; how far before it lights and signs are its (studs)
local CORNER, BEFORE = 45, 160
-- how far off a street's edge a bus stop may be drawn (studs), and how near one another two are one
local STOP, SAME = 60, 60

--------------------------------------------------------------------------------
-- Sidewalks drawn as lines of their own
--------------------------------------------------------------------------------

-- Which side of each street has a sidewalk: a street (the pieces of one name and class, end to end) has it all along, where most of it has.
function CityThings.walks(C: any)
	local want = C.how.want.Sidewalks
	local half = C.half
	local G = CityLines.grid(30)
	local list, of = {}, {}
	local pieces = table.clone(C.edges)
	for _, r in C.rings do
		-- (a ring that isn't round is a road, too)
		if not r.round then
			local far_ = { arms = {} }
			table.insert(pieces, {
				pts = r.pts, len = r.cum[#r.cum], w = r.w, group = "street", class = r.like.class, a = far_, b = far_, ways = r.ways, ring = r, set = {},
				what = { from = {} },
			})
		end
	end
	for _, e in pieces do
		if e.gone or (e.group ~= "street" and e.group ~= "walk" and e.group ~= "service") then
			continue
		end
		-- (n: how much of it is in the square, in tens of studs; got: how much of that, on its left (-1) and right (1), has such a line by it)
		local one = { e = e, n = 0, hit = { [-1] = {}, [1] = {} }, got = { [-1] = 0, [1] = 0 } }
		local cum = along(e.pts)
		for s = math.min(5, e.len / 2), e.len, 10 do
			local q = at(e.pts, cum, s)
			if math.abs(q[1]) <= half and math.abs(q[2]) <= half then
				one.n += 1
				G.put(q, { one = one, k = one.n, q = q, d = wayAt(e.pts, cum, s) })
			end
		end
		table.insert(list, one)
		of[e] = one
		C.breathe()
	end
	C.walked = { along = 0, apart = 0 }
	for _, f in C.footways do
		local used, any = false, false
		for _, run in if want then CityStreets.runs(C, f.w, half) else {} do
			local cum = along(run)
			local long = cum[#cum]
			if #run < 2 or long < 3 then
				continue
			end
			any = true
			local n, hits = math.max(2, long // 10), {}
			for k = 1, n do
				local s = long * (k - 0.5) / n
				local p, d = at(run, cum, s), wayAt(run, cum, s)
				local best: any, least = nil, math.huge
				-- (gap: how far off its edge)
				local gap = 0
				G.near(p, 110, function(v: any, D: number)
					local e = v.one.e
					local far_ = D - e.w / 2 + (if e.group == "street" then 0 else STREETS)
					if far_ < least and math.abs(dot(d, v.d)) > COS then
						best, least, gap = v, far_, D - e.w / 2
					end
				end)
				if best and gap < BESIDE and gap > -8 then
					local q = best.q
					table.insert(hits, { one = best.one, side = if dot({ p[1] - q[1], p[2] - q[2] }, rightOf(best.d)) > 0 then 1 else -1, k = best.k })
				end
			end
			if #hits / n >= ALONG then
				used = true
				for _, h in hits do
					if not h.one.hit[h.side][h.k] then
						h.one.hit[h.side][h.k] = true
						h.one.got[h.side] += 1
					end
				end
			end
		end
		if used then
			C.walked.along += 1
		elseif any or not want then
			C.walked.apart += 1
			CityStreets.passed(C, f.w, "path")
		end
		C.breathe()
	end
	if not want then
		return
	end

	local function key(side: number): string
		return if side > 0 then "RightSidewalk" else "LeftSidewalk"
	end
	local seen = {}
	for _, first in list do
		if seen[first] then
			continue
		end
		seen[first] = true
		-- (way: 1 where the piece runs the way the street does, -1 against it)
		local street, i = { { one = first, way = 1 } }, 1
		while street[i] do
			local g = street[i]
			local e = g.one.e
			i += 1
			for a, n in { e.a, e.b } do
				for _, arm in n.arms do
					local f = arm.e
					local o = of[f]
					if o and not seen[o] and f.class == e.class and f.name == e.name and (e.name or f.ways[1] == e.ways[1]) then
						seen[o] = true
						table.insert(street, { one = o, way = if arm.at ~= a then g.way else -g.way })
					end
				end
			end
		end
		local total = 0
		local sums: any = { [-1] = { yes = 0, no = 0, guess = 0, got = 0 }, [1] = { yes = 0, no = 0, guess = 0, got = 0 } }
		for _, g in street do
			local e, n = g.one.e, math.max(g.one.n, 0.01)
			total += n
			for side, sum in sums do
				local k = key(side * g.way)
				local from = e.what.from[k]
				if from == "guess" or from == "missing" then
					sum.guess += if e.set[k] then n else 0
				elseif e.set[k] then
					sum.yes += n
				else
					sum.no += n
				end
				sum.got += g.one.got[side * g.way]
			end
		end
		local has = {}
		for side, sum in sums do
			has[side] = if sum.got >= COVERED * total then true
				elseif sum.yes + sum.no > total / 2 then sum.yes >= sum.no
				-- (only guessed, and whoever drew the other side's drew none here)
				elseif sum.got < BARE * total and sums[-side].got >= COVERED * total then false
				else sum.yes + sum.guess > total / 2
		end
		if first.e.ring then
			first.e.ring.walked = if C.keepLeft then has[-1] else has[1]
			continue
		elseif first.e.group == "walk" then
			-- (all of it is for walking)
			has[-1], has[1] = false, false
		end
		for _, g in street do
			local e = g.one.e
			local left, right = has[-g.way], has[g.way]
			if e.set.LeftSidewalk ~= left or e.set.RightSidewalk ~= right then
				local what = table.clone(e.what)
				what.set = table.clone(what.set)
				what.set.LeftSidewalk, what.set.RightSidewalk = left, right
				CityStreets.become(e, what)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- What the dots are
--------------------------------------------------------------------------------

-- The intersections each road goes through: R.places = { { n (its node), p, s (how far along R), reach (half as wide as the widest other road
-- there), ring } }, and all of them, each with its roads: a list.
local function placesOf(C: any): { any }
	local all, byNode = {}, {}
	for _, R in C.roads do
		R.places = {}
	end
	for _, J in C.joints do
		if J.kind ~= "cross" and J.kind ~= "end" and J.kind ~= "ring" then
			continue
		end
		C.breathe()
		local key = if J.kind == "ring" and J.major.c then J.major else J.n
		local P = byNode[key]
		if not P then
			P = { n = J.n, p = if key == J.n then J.p else J.major.c, ring = J.kind == "ring", roads = {} }
			byNode[key] = P
			table.insert(all, P)
		end
		for _, R in { J.major, J.minor } do
			if not R.curve then
				continue
			end
			local O = if R == J.major then J.minor else J.major
			local mine = nil
			for _, x in R.places do
				mine = mine or (if x.P == P then x else nil)
			end
			if not mine then
				mine = { P = P, s = (project(R.curve, R.cum, J.p)), reach = 0 }
				table.insert(R.places, mine)
				table.insert(P.roads, { R = R, x = mine })
			end
			mine.reach = math.max(mine.reach, (O.w or 24) / 2)
		end
	end
	return all
end
-- Road R's intersection nearest s along it: it, and how far past the edge of what it meets there s lies.
local function nearest(R: any, s: number): (any, number)
	local best, least = nil, math.huge
	for _, x in R.places do
		local d = math.abs(x.s - s) - x.reach
		if d < least then
			best, least = x, d
		end
	end
	return best, least
end

local function placed(C: any, R: any, kind: string, s: number, set: any)
	for _, x in R.things do
		if x.kind == kind and math.abs(x.s - s) < 30 then
			return
		end
	end
	table.insert(R.things, { kind = kind, s = s, p = at(R.curve, R.cum, s), out = rightOf(wayAt(R.curve, R.cum, s)), set = set })
end

-- A sign for traffic going `dir` along road R (1: up it, -1: down), before its intersection x: C.signs = { R, p (on the ground beside the road,
-- on the side that traffic keeps to), d (its way), kind, set }.
local function sign(C: any, R: any, x: any, dir: number, kind: string, set: any)
	local s = x.s - dir * (x.reach + 17)
	if s < 4 or s > R.cum[#R.cum] - 4 or (R.one and dir < 0) then
		return
	elseif R.group == "ramp" then
		-- (nothing is put beside a ramp)
		local said = string.format("a %s on a ramp: there's none beside those", string.lower(kind))
		table.insert(C.left, { why = said, name = R.name or "", at = at(R.curve, R.cum, s), ways = {} })
		return
	end
	for _, o in C.signs do
		if o.R == R and o.x == x and o.dir == dir then
			-- (one there already: a stop sign says more)
			if kind == "Stop Sign" then
				o.kind, o.set = kind, set
			end
			return
		end
	end
	local d = wayAt(R.curve, R.cum, s)
	d = { d[1] * dir, d[2] * dir }
	local side = if C.keepLeft then -1 else 1
	table.insert(C.signs, { R = R, x = x, dir = dir, p = off(at(R.curve, R.cum, s), rightOf(d), side * (R.w / 2 + 4)), d = d, kind = kind, set = set })
end

-- Speed limit signs on the streets whose limit the map has as a number (where its signs stand, it doesn't say): for traffic each way soon after it
-- comes into the street, and again every AGAIN studs of a long one. None on streets shorter than LONG, at an end where the street before it has the
-- same limit, or within CLEAR studs of an intersection, a bus stop or what's placed along the street.
local LONG, AGAIN, CLEAR = 300, 1400, 40
local function limitSigns(C: any)
	local limits: any = {}
	for _, e in C.edges do
		local R, what = e.road, e.what
		local posted = false
		for _, id in if not e.gone and R and not R.gone and R.group == "street" and what.limit then e.ways else {} do
			posted = posted or string.match(C.wayOf[id].tags.maxspeed or "", "^%s*%d") ~= nil
		end
		if posted then
			local mine = limits[R] or { by = {} }
			limits[R] = mine
			local key = what.limit .. what.unit
			local one = mine.by[key] or { key = key, len = 0, limit = what.limit, unit = what.unit }
			mine.by[key] = one
			one.len += e.len
			mine.most = if not mine.most or one.len > mine.most.len then one else mine.most
		end
	end
	for _, R in C.roads do
		local one = limits[R] and limits[R].most
		local total = R.cum[#R.cum]
		if not one or R.closed or R.class == "living_street" or total < LONG or one.len < 0.6 * total then
			continue
		end
		for _, dir in if R.one then { 1 } else { 1, -1 } do
			C.breathe()
			-- (d: how far on from the end this traffic comes in at)
			local d = 60
			for _, J in R.joins do
				if J.kind == "link" and (if J.major == R then J.majorEnds else J.ends) == (if dir > 0 then 1 else 2) then
					local before = limits[if J.major == R then J.minor else J.major]
					d = if before and before.most.key == one.key then AGAIN / 2 else d
				end
			end
			while d < total - 100 do
				local s = if dir > 0 then d else total - d
				local way_ = wayAt(R.curve, R.cum, s)
				way_ = { way_[1] * dir, way_[2] * dir }
				local p = off(at(R.curve, R.cum, s), rightOf(way_), (if C.keepLeft then -1 else 1) * (R.w / 2 + 4))
				local _, beyond = nearest(R, s)
				local free = beyond > CLEAR
				for _, x in R.things do
					free = free and math.abs(x.s - s) > CLEAR
				end
				for _, o in C.stops do
					free = free and far(o.p, p) > CLEAR
				end
				if free then
					table.insert(C.signs, {
						R = R, dir = dir, p = p, d = way_, kind = "Speed Limit Sign", set = {
							SignStyle = C.how.looks.SignStyle, SignSpeed = one.limit, SignUnit = one.unit, SignStuds = CityTags.STUDS[one.unit],
						},
					})
				end
				d += if free then AGAIN else 12
			end
		end
	end
end

-- Street furniture: how far off a street's edge a piece is still that street's own (studs); how far in from its edge (streets are built a little wider than
-- they're drawn) it's put back out to the curb: further in, it's on the road; and how far apart the trees of a row stand, where it's drawn as a line (meters)
local BY, INTO, ROW = 18, 14, 8

-- Where the trees of row `w` (a way of CityData `city`) stand, in studs.
function CityThings.row(city: any, w: any, scale: number): { any }
	local pts, out = {}, {}
	for i, id in w.nodes do
		pts[i] = { city.nodes[id].x * scale, city.nodes[id].z * scale }
	end
	local cum = along(pts)
	local n = math.max(1, math.floor(cum[#cum] / (ROW * scale) + 0.5))
	for k = 0, n do
		out[k + 1] = at(pts, cum, cum[#cum] * k / n)
	end
	return out
end

-- The lamps, trees, benches and the like of the map (dots: see place): beside a street that road's, at its place along it and as far out as it is there
-- (R.furniture = { { kind, s, side (1: its right, -1), gap (from its edge), set } }); elsewhere by itself (C.loose = { { kind, p, look (the way it faces: to
-- the nearest street), set } }). No more than CITY.MOST_FURNITURE: the streets' own first, then those nearest the middle. C.furnished = { beside, loose, over
-- (how many more there are) }.
local function furniture(C: any, dots: { any })
	C.loose, C.furnished = {}, { beside = 0, loose = 0, over = 0 }
	for _, R in C.roads do
		R.furniture = {}
	end
	if not C.how.want.Furniture then
		return
	end
	local list, trees = {}, CityLines.grid(20)
	local function add(p: any, is: any)
		if math.abs(p[1]) <= C.half and math.abs(p[2]) <= C.half then
			table.insert(list, { p = p, kind = is.kind, set = is.set })
		end
	end
	for _, D in dots do
		if D.is.furniture then
			add(D.p, D.is.furniture)
			trees.put(D.p, if D.is.furniture.kind == "Tree" then true else false)
		end
	end
	for _, w in C.city.ways do
		local is = if w.tags.natural == "tree_row" then (CityTags.way(w.tags, C.how)) else nil
		for _, p in if is and is.furniture then CityThings.row(C.city, w, C.scale) else {} do
			-- (drawn one by one too)
			local twice = false
			trees.near(p, ROW * C.scale / 2, function(tree: any)
				twice = twice or tree
			end)
			if not twice then
				add(p, is.furniture)
			end
		end
	end
	local G = CityLines.grid(40)
	for _, R in if #list > 0 then C.roads else {} do
		local total = R.cum[#R.cum]
		local n = math.max(math.ceil(total / 12), 1)
		for k = 0, n do
			G.put(at(R.curve, R.cum, total * k / n), R)
		end
		C.breathe()
	end
	-- (where along its road each bus stop is, and how much of that it takes)
	local stops = {}
	for i, o in C.stops do
		stops[i] = { R = o.R, side = o.side, s = (project(o.R.curve, o.R.cum, o.p)), half = (tonumber(C.how.set.BusStopLength) or 40) / 2 + 5 }
	end
	local kept, lost = {}, {}
	for _, x in list do
		C.breathe()
		local best: any, least = nil, math.huge
		G.near(x.p, 90, function(R: any, D: number)
			if D - R.w / 2 < least then
				best, least = R, D - R.w / 2
			end
		end)
		local on = false
		for _, r in C.rings do
			on = on or (r.round and not r.gone and far(r.c, x.p) < r.r + 30)
		end
		if best then
			local s, D, side = project(best.curve, best.cum, x.p)
			local gap, total = D - best.w / 2, best.cum[#best.cum]
			local past = not best.closed and (s < 1 or s > total - 1)
			local q = at(best.curve, best.cum, s)
			x.look = if D > 1 then way(x.p, q) else nil
			-- (past a road's end there's none)
			on = on or gap < -INTO or (past and D < 4) or (best.group == "ramp" and gap < 8)
			if gap <= BY and not past and best.group ~= "ramp" then
				-- (right before or behind a stop, not in it)
				for _, o in stops do
					if o.R == best and o.side == side and math.abs(s - o.s) < o.half then
						s = o.s + (if s >= o.s then o.half else -o.half)
					end
				end
				x.R, x.s, x.side, x.gap = best, math.clamp(s, math.min(1, total / 2), math.max(total - 1, total / 2)), side, math.max(gap, 0.5)
			end
		end
		table.insert(if on then lost else kept, x)
	end
	local most = Config.CITY.MOST_FURNITURE
	if #kept > most then
		for i, x in kept do
			x.i, x.far = i, far(x.p, { 0, 0 }) + (if x.R then 0 else 1e6)
		end
		table.sort(kept, function(a: any, b: any): boolean
			return if a.far ~= b.far then a.far < b.far else a.i < b.i
		end)
		C.furnished.over = #kept - most
		table.insert(C.left, {
			why = string.format("%d more trees, lamps, benches and the like: no more than %d are built", #kept - most, most), name = "Street furniture",
			at = kept[most + 1].p, ways = {},
		})
	end
	for i, x in kept do
		if i > most then
			break
		elseif x.R then
			table.insert(x.R.furniture, x)
			C.furnished.beside += 1
		else
			table.insert(C.loose, x)
			C.furnished.loose += 1
		end
	end
	if #lost > 0 then
		table.insert(C.left, {
			why = string.format("%d of the map's lamps, trees and the like %s on a street, as wide as it's built here", #lost, if #lost == 1 then "is" else "are"),
			name = "Street furniture", at = lost[1].p, ways = {},
		})
	end
end

function CityThings.place(C: any)
	local how = C.how
	local places = placesOf(C)
	C.lights, C.signs, C.stops, C.turns = {}, {}, {}, {}
	local of, through = {}, {}
	for _, R in C.roads do
		R.things = {}
		for _, id in R.ways do
			of[id] = of[id] or {}
			table.insert(of[id], R)
		end
	end
	local byId = {}
	for _, w in C.city.ways do
		byId[w.id] = w
		if of[w.id] then
			for i, id in w.nodes do
				through[id] = through[id] or {}
				table.insert(through[id], { w = w, i = i })
			end
		end
	end
	-- The road the dot `id` is on: it, how far along, and which way its way is drawn there along the road (1, -1).
	local function on(id: number, p: any): (any, number, number)
		local best, least, s0, dir = nil, math.huge, 0, 1
		for _, t in through[id] or {} do
			for _, R in of[t.w.id] do
				local s, D = project(R.curve, R.cum, p)
				if D < least and D <= R.w / 2 + 14 then
					local a, b = C.city.nodes[t.w.nodes[math.max(t.i - 1, 1)]], C.city.nodes[t.w.nodes[math.min(t.i + 1, #t.w.nodes)]]
					best, least, s0 = R, D, s
					dir = if dot(way({ a.x, a.z }, { b.x, b.z }), wayAt(R.curve, R.cum, s)) >= 0 then 1 else -1
				end
			end
		end
		return best, s0, dir
	end
	local walkers, dots, marks = {}, {}, {}
	for id, n in C.city.nodes do
		if id % 200 == 0 then
			C.breathe()
		end
		local p = if n.tags then { n.x * C.scale, n.z * C.scale } else nil
		if not p or math.abs(p[1]) > C.half or math.abs(p[2]) > C.half then
			continue
		end
		local is, why = CityTags.node(n.tags, how)
		if why then
			table.insert(C.left, { why = CityTags.WHY[why], name = "", at = p, ways = {} })
		end
		if is then
			table.insert(dots, { id = id, p = p, is = is, tags = n.tags })
		end
	end
	for _, D in dots do
		C.breathe()
		local is, p = D.is, D.p
		local R, s, dir = on(D.id, p)
		local x: any, beyond: number = nil, math.huge
		if R then
			x, beyond = nearest(R, s)
		end
		-- (lights and a crosswalk in one, where only a way in or an alley meets the street: they're the crosswalk's)
		local walking = is.lights and is.crossing and x and beyond < BEFORE and not x.P.ring
		for _, one in if walking then x.P.roads else {} do
			walking = walking and (one.R == R or one.R.group ~= "street")
		end
		if walking then
			table.insert(C.left, { why = CityTags.WHY.walkLights, name = R.name or "", at = p, ways = {} })
		elseif is.lights then
			if x and beyond < BEFORE and not x.P.ring then
				local L = x.P.lights
				if not L then
					L = { P = x.P, set = is.lights.set }
					x.P.lights = L
					table.insert(C.lights, L)
				end
			elseif R then
				table.insert(C.left, {
					why = if x and x.P.ring and beyond < BEFORE then "traffic lights at a roundabout: they go at crossings alone"
						else "traffic lights with no intersection by them",
					name = R.name or "", at = p, ways = {},
				})
			end
		end
		-- (what's said of a crosswalk without lights farther off is said of that one alone)
		if (is.walkLights ~= nil or is.walkButtons ~= nil) and x and beyond < (if is.walkLights or is.lights then BEFORE else CORNER) then
			table.insert(walkers, { P = x.P, says = { LightsWalk = is.walkLights, LightsWalkButtons = is.walkButtons } })
		end
		if is.crossing and R then
			if beyond < CORNER then
				for k, v in is.crossing.corner do
					marks[R] = marks[R] or {}
					local text = k .. "|" .. tostring(v)
					marks[R][text] = marks[R][text] or { k = k, v = v, n = 0 }
					marks[R][text].n += 1
				end
				R.crossed = (R.crossed or 0) + 1
			elseif is.crossing.between then
				placed(C, R, "Crosswalk", s, is.crossing.between.set)
				if table.find(is.left, "walkLights") then
					table.insert(C.left, { why = CityTags.WHY.walkLights, name = R.name or "", at = p, ways = {} })
				end
			end
		end
		if is.bump and R and beyond > 25 then
			placed(C, R, "Speed Bump", s, is.bump.set)
		end
		if is.sign and x and beyond < BEFORE then
			local kind, set = is.sign.kind, is.sign.set
			if math.abs(x.s - s) < 12 then
				-- (on the intersection itself: for every way in, or those that don't run on)
				for _, one in x.P.roads do
					local ends = false
					for _, J in one.R.joins do
						ends = ends or (J.minor == one.R and J.n == x.P.n)
					end
					if ends or is.sign.every then
						for _, d in { 1, -1 } do
							sign(C, one.R, one.x, d, kind, set)
						end
					end
				end
			else
				local d = if is.sign.way then is.sign.way * dir else (if x.s > s then 1 else -1)
				-- (for traffic going the other way than to the nearest one: the one ahead of it)
				if (x.s - s) * d < 0 then
					x = nil
					for _, o in R.places do
						local ahead = (o.s - s) * d
						if ahead > 0 and ahead < BEFORE + o.reach and (not x or ahead < (x.s - s) * d) then
							x = o
						end
					end
				end
				if x then
					sign(C, R, x, d, kind, set)
				end
			end
		end
		if is.stop then
			if is.stop.kind ~= "Bus Stop" then
				table.insert(C.left, { why = "a tram stop or a station: not built yet", name = is.stop.name or "", at = p, ways = {} })
				continue
			end
			-- (beside the street it's drawn by; on it: the side traffic there keeps to)
			local best, least, sb, side = nil, STOP, 0, 1
			for _, O in C.roads do
				if O.group == "street" then
					local t, D, on_ = project(O.curve, O.cum, p)
					if D - O.w / 2 < least then
						best, least, sb, side = O, D - O.w / 2, t, if D < 4 then (if C.keepLeft then -dir else dir) else on_
					end
				end
			end
			if not best then
				table.insert(C.left, { why = "a bus stop with no street beside it", name = is.stop.name or "", at = p, ways = {} })
				continue
			end
			-- (at the nearest place along it with room for one: clear of intersections and of ways in through the sidewalk)
			for k = 0, 24 do
				local s = sb + 8 * ((k + 1) // 2) * (if k % 2 == 1 then 1 else -1)
				local _, beyond = nearest(best, s)
				local free = beyond > 28 and s > 24 and s < best.cum[#best.cum] - 24
				for _, d in if free then C.entrances else {} do
					free = free and far(d.p, at(best.curve, best.cum, s)) > 24 + d.w / 2
				end
				if free then
					sb = s
					break
				end
			end
			local q = off(at(best.curve, best.cum, sb), rightOf(wayAt(best.curve, best.cum, sb)), side * (best.w / 2 + 3.6))
			local twice = false
			for _, o in C.stops do
				twice = twice or (o.R == best and o.side == side and far(o.p, q) < SAME)
			end
			if not twice then
				table.insert(C.stops, { R = best, side = side, p = q, name = is.stop.name, set = is.stop.set })
			end
		end
	end
	-- (whether people have lights, and buttons, at an intersection: yes where the map says so of any crosswalk there, no where it only says no; else as in
	-- that country)
	for _, w in walkers do
		local L = w.P.lights
		for k, v in if L then w.says else {} do
			L.says = L.says or {}
			L.says[k] = L.says[k] or v
		end
	end
	for _, L in C.lights do
		for k, v in L.says or {} do
			L.set[k] = v
		end
	end
	furniture(C, dots)
	if how.want.Speeds and how.want.Signs then
		limitSigns(C)
	end
	-- (how a road's crosswalks at intersections look: as most of those drawn on it)
	for _, R in C.roads do
		local list = {}
		for _, m in marks[R] or {} do
			table.insert(list, m)
		end
		table.sort(list, function(a: any, b: any): boolean
			return if a.n ~= b.n then a.n > b.n else tostring(a.v) < tostring(b.v)
		end)
		for _, m in list do
			if m.n > R.crossed / 2 then
				R.set[m.k] = m.v
			end
		end
	end
	-- (a bump the whole street is said to have: in its middle)
	for _, w in C.city.ways do
		local what = C.whats[w.id]
		for _, R in if what and what.bump then of[w.id] or {} else {} do
			local a = C.city.nodes[w.nodes[(#w.nodes + 1) // 2]]
			local s, D = project(R.curve, R.cum, { a.x * C.scale, a.z * C.scale })
			local _, beyond = nearest(R, s)
			if D < R.w and beyond > 25 then
				placed(C, R, "Speed Bump", s, what.bump.set)
			end
		end
	end

	-- the lanes that turn, for each way in: at the intersection the way that has them ends at, and at any with lights (a way may go on past many)
	local function meant(e: any, P: any): boolean
		if P.lights then
			return true
		end
		for _, id in e.ways do
			local what = C.whats[id]
			local w = if what and what.turns then byId[id] else nil
			for go, k in if w then { forward = #w.nodes, backward = 1 } else {} do
				local n = C.city.nodes[w.nodes[if what.turned then #w.nodes + 1 - k else k]]
				if what.turns[go] and far({ n.x * C.scale, n.z * C.scale }, P.p) < 70 then
					return true
				end
			end
		end
		return false
	end
	for _, P in places do
		for _, arm in if P.ring then {} else P.n.arms do
			local e = arm.e
			local R, turns = e.road, e.what.turns
			local t = turns and (if arm.at == 2 then turns.forward else turns.backward)
			if not t or not R or R.gone or not R.curve or (e.one and arm.at == 1) or not meant(e, P) then
				continue
			end
			local lanes, per = e.what.lanes, R.set.LanesPerDirection or 1
			local more = (if arm.at == 2 then lanes.forward else lanes.backward) - per
			local left, right = t.left, t.right
			if more > 0 then
				-- (more than the road has all along: added there)
				left = math.min(left, more)
				right = math.min(right, more - left)
			end
			if left + right > 0 then
				local h = CityStreets.heading(e, arm.at, 60)
				table.insert(C.turns, {
					R = R, p = P.p, d = { -h[1], -h[2] }, left = left, right = right, arrows = t.arrows,
					style = if more > 0 then "Added Lanes" else "Existing Lanes", length = math.clamp(math.round(e.len), 40, 120),
				})
			end
		end
	end

	-- the slip lanes, each at the intersection by the corner it cuts, for the way in it leaves
	for _, S in C.slips do
		local best, least, arm_ = nil, 90, nil
		for _, P in places do
			for _, arm in if P.ring then {} else P.n.arms do
				local R = arm.e.road
				if not R or R.gone or not R.curve or R.group ~= "street" or (R.one and arm.at == 1 and arm.e.one) then
					continue
				end
				local h = CityStreets.heading(arm.e, arm.at, 60)
				local D = far(P.p, S.p)
				if D < least and between({ -h[1], -h[2] }, S.d) < 40 and select(2, project(R.curve, R.cum, S.from)) < R.w / 2 + 40 then
					best, least, arm_ = P, D, arm
				end
			end
		end
		local mine: any = nil
		for _, x in if best then C.turns else {} do
			local h = CityStreets.heading(arm_.e, arm_.at, 60)
			mine = mine or (if x.R == arm_.e.road and x.p == best.p and dot(x.d, h) < -0.9 then x else nil)
		end
		if best and not mine then
			local h = CityStreets.heading(arm_.e, arm_.at, 60)
			mine = {
				R = arm_.e.road, p = best.p, d = { -h[1], -h[2] }, left = 0, right = 0, arrows = false, style = "Existing Lanes",
				length = math.clamp(math.round(far(S.from, S.p)), 40, 120),
			}
			table.insert(C.turns, mine)
		end
		if mine then
			mine.slip, mine.slipRadius = true, S.radius
		else
			table.insert(C.left, {
				why = "a lane for turning, cut across the corner: the corner is built without it", name = S.name or "", at = S.p, ways = S.ways,
			})
		end
		C.breathe()
	end
end

return CityThings
