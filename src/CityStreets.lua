--[[
	CityStreets: From the lines of a map to streets (see CityRoads): the pieces of street between the places where they meet, and what's
	done to them till the plugin can build them: rings found, the two halves of a divided street made one, places too close together made
	one, arms at too sharp an angle swung round, and at every place which street runs on through it. Then the pieces are put end to end
	(roads): as few roads as can be.

	A piece ("edge"): { a, b (the places at its ends), pts (its line, from a to b), len, w (how wide), one (one-way, from a to b), what (what its
	tags mean, walking from a to b: see CityTags' street), set (what's settings), rank, group (what may carry on into what: "street",
	"service", ...), name, speed, layer, ways }. A place ("node") is a point, { x, z }, with arms: { { e = a piece, at = 1 (it begins there) or 2
	(it ends there) } }; a piece knows its two arms (arms[1], arms[2]).
]]

local CityLines = require(script.Parent.CityLines)
local CityTags = require(script.Parent.CityTags)

local far, mix, way, dot, cross, between = CityLines.far, CityLines.mix, CityLines.way, CityLines.dot, CityLines.cross, CityLines.between
local rightOf, along, length, backward = CityLines.rightOf, CityLines.along, CityLines.length, CityLines.backward
local at, wayAt, project = CityLines.at, CityLines.wayAt, CityLines.project

local CityStreets: any = {}

local RANK = {
	motorway = 9, trunk = 8, primary = 7, secondary = 6, tertiary = 5, unclassified = 4, residential = 4, road = 4, busway = 4,
	living_street = 3, pedestrian = 2, service = 2, track = 1,
}
-- the least angle two roads are left to meet at, and what those under it are swung round to (degrees)
local SHARP, SWUNG, LEAST = 35, 45, 28
-- how far apart the halves of a divided street may lie (meters), and from how long on one gets a median (studs)
local APART, SPLIT = 30, 260

--------------------------------------------------------------------------------
-- Pieces and places
--------------------------------------------------------------------------------

local function attach(n: any, e: any, a: number)
	local arm = { e = e, at = a }
	table.insert(n.arms, arm)
	e.arms[a] = arm
	if a == 1 then
		e.a = n
	else
		e.b = n
	end
end
local function detach(e: any, a: number)
	local n = if a == 1 then e.a else e.b
	table.remove(n.arms, table.find(n.arms, e.arms[a]) or #n.arms + 1)
end
local function setLine(e: any, pts: { any })
	e.pts, e.len = pts, length(pts)
end
local function node(C: any, p: any): any
	C.count += 1
	return { p[1], p[2], arms = {}, id = C.count }
end
-- A new piece from a to b, like `like`.
local function piece(C: any, like: any, a: any, b: any, pts: { any }): any
	local e = table.clone(like)
	C.count += 1
	e.id, e.arms, e.gone, e.stuck = C.count, {}, nil, nil
	setLine(e, pts)
	attach(a, e, 1)
	attach(b, e, 2)
	table.insert(C.edges, e)
	return e
end
local function drop(e: any)
	if not e.gone then
		e.gone = true
		detach(e, 1)
		detach(e, 2)
	end
end
-- The way piece e leaves its end a: toward the point `reach` studs along it.
local function heading(e: any, a: number, reach: number?): any
	local pts = e.pts
	local i, step = if a == 1 then 1 else #pts, if a == 1 then 1 else -1
	local p, left = pts[i], reach or 30
	local q = p
	while pts[i + step] do
		local d = far(pts[i], pts[i + step])
		if d >= left then
			q = mix(pts[i], pts[i + step], left / d)
			break
		end
		left -= d
		i += step
		q = pts[i]
	end
	return way(p, q)
end
local function outward(e: any, a: number): { any }
	return if a == 1 then e.pts else backward(e.pts)
end
local function other(e: any, a: number): any
	return if a == 1 then e.b else e.a
end
-- What piece e is from now on.
local function become(e: any, what: any)
	e.what, e.set, e.w = what, what.set, what.core or what.set.Width
end
-- An aisle of a parking lot is worked out as wide as its lanes alone (core), and its stalls, bay studs deep on each side, put beside it where
-- there's room (see CityJoins' stalls).
local function aisle(C: any, look: any)
	local bare = table.clone(look)
	bare.set, bare.from = table.clone(look.set), table.clone(look.from)
	bare.set.LeftParking, bare.set.RightParking = false, false
	CityTags.fit(bare, C.how)
	local sides = (if look.set.LeftParking then 1 else 0) + (if look.set.RightParking then 1 else 0)
	look.core, look.bay = bare.set.Width, if sides > 0 then (look.set.Width - bare.set.Width) / sides else 0
end
-- Piece e, run the other way.
local function flip(e: any)
	setLine(e, backward(e.pts))
	e.a, e.b = e.b, e.a
	e.arms[1], e.arms[2] = e.arms[2], e.arms[1]
	e.arms[1].at, e.arms[2].at = 1, 2
	become(e, CityTags.turned(e.what))
end
local function waysOf(...: any): { any }
	local seen, out = {}, {}
	for _, e in { ... } do
		for _, id in e.ways do
			if not seen[id] then
				seen[id] = true
				table.insert(out, id)
			end
		end
	end
	return out
end
CityStreets.waysOf = waysOf
-- Something not built: why, and where.
local function lost(C: any, why: string, e: any, bad: boolean?)
	table.insert(C.left, { why = why, name = e.name or "", at = mix(e.pts[1], e.pts[#e.pts], 0.5), ways = table.clone(e.ways), bad = bad })
end
-- A way left out, for reason `key` (one of CityTags.WHY; or in words): at the middle of what's of it inside the square.
local function passed(C: any, w: any, key: string)
	local inside = {}
	for _, id in w.nodes do
		local n = C.city.nodes[id]
		local p = { n.x * C.scale, n.z * C.scale }
		if math.abs(p[1]) <= C.half and math.abs(p[2]) <= C.half then
			table.insert(inside, p)
		end
	end
	if #inside > 0 then
		table.insert(C.left, { why = CityTags.WHY[key] or key, name = CityTags.written(w.tags, "name") or "", at = inside[(#inside + 1) // 2], ways = { w.id } })
	end
end
CityStreets.lost, CityStreets.passed = lost, passed

--------------------------------------------------------------------------------
-- 1, 2: read, and the pieces between places
--------------------------------------------------------------------------------

-- The stretches of a way inside the square `half` studs to each side, as places; where it's cut, a place of its own (box).
local function runs(C: any, w: any, half: number): { { any } }
	local out: { { any } }, now: { any }? = {}, nil
	local function inside(p: any): boolean
		return math.abs(p[1]) <= half and math.abs(p[2]) <= half
	end
	local function cutAt(p: any, q: any): any
		local lo, hi = 0, 1
		for _ = 1, 30 do
			local m = (lo + hi) / 2
			if inside(mix(p, q, m)) then
				lo = m
			else
				hi = m
			end
		end
		local n = node(C, mix(p, q, lo))
		n.box = true
		return n
	end
	local before = nil
	for _, id in w.nodes do
		local p = C.places[id]
		if not p then
			local from = C.city.nodes[id]
			p = node(C, { from.x * C.scale, from.z * C.scale })
			p.tags, p.uses = from.tags, 0
			C.places[id] = p
		end
		if inside(p) then
			if not now then
				now = if before then { cutAt(p, before) } else {}
			end
			table.insert(now :: any, p)
		elseif now then
			table.insert(now, cutAt(now[#now], p))
			table.insert(out, now)
			now = nil
		end
		before = p
	end
	if now then
		table.insert(out, now)
	end
	return out
end
CityStreets.runs = runs

-- The same street next door to each way (its name and class, end to end with it), the nearest first, as CityTags.way takes them: what one has no
-- tag for, the next may say.
local NEXT = 4
local function besides(C: any): (any) -> any
	local at = {}
	for _, w in C.city.ways do
		if w.tags.highway and not w.area then
			for i, id in { w.nodes[1], w.nodes[#w.nodes] } do
				at[id] = at[id] or {}
				table.insert(at[id], { w = w, first = i == 1 })
			end
		end
	end
	return function(w: any): any
		if not w.tags.name then
			return nil
		end
		local out, seen = {}, { [w] = true }
		-- (from either end on, a step at a time; turned: drawn the other way round from w)
		local todo = { { w = w, first = true, turned = false }, { w = w, first = false, turned = false } }
		local k = 1
		while todo[k] and #out < NEXT do
			local from = todo[k]
			k += 1
			for _, o in at[if from.first then from.w.nodes[1] else from.w.nodes[#from.w.nodes]] or {} do
				if not seen[o.w] and o.w.tags.name == w.tags.name and o.w.tags.highway == w.tags.highway then
					seen[o.w] = true
					local turned = (o.first == from.first) ~= from.turned
					table.insert(out, { tags = o.w.tags, turned = turned })
					table.insert(todo, { w = o.w, first = not o.first, turned = turned })
				end
			end
		end
		return out
	end
end

-- The parking lots drawn as outlines, but for those under or over the ground: { w, pts (its corners, in studs), x0, z0, x1, z1 (what they lie in) }.
local function lotsOf(C: any): { any }
	local out = {}
	for _, w in C.city.ways do
		local kind = w.tags.parking
		if w.area and w.tags.amenity == "parking" and #w.nodes >= 4 and (not kind or kind == "surface") then
			local L: any = { w = w, pts = {}, x0 = math.huge, z0 = math.huge, x1 = -math.huge, z1 = -math.huge }
			for i, id in w.nodes do
				local n = C.city.nodes[id]
				local x, z = n.x * C.scale, n.z * C.scale
				L.pts[i] = { x, z }
				L.x0, L.z0, L.x1, L.z1 = math.min(L.x0, x), math.min(L.z0, z), math.max(L.x1, x), math.max(L.z1, z)
			end
			table.insert(out, L)
		end
	end
	return out
end
local function within(L: any, p: any): boolean
	if p[1] < L.x0 or p[1] > L.x1 or p[2] < L.z0 or p[2] > L.z1 then
		return false
	end
	local inside = false
	for i, a in L.pts do
		local b = L.pts[if i > 1 then i - 1 else #L.pts]
		if (a[2] > p[2]) ~= (b[2] > p[2]) and p[1] < (b[1] - a[1]) * (p[2] - a[2]) / (b[2] - a[2]) + a[1] then
			inside = not inside
		end
	end
	return inside
end

-- A driveway or service way that runs through a parking lot is a lane of that lot in there: with stalls on each side the outline has room for them on.
-- Returns what the run (its places) comes to: { { run, look } }; it alone where no lot has at least LOT studs of it, or room on neither side.
-- (what's left of it before or after that is the lane's too where it's shorter than STUB: no road of its own)
local LOT, ROOMY, STUB = 64, 0.6, 50
local function throughLots(C: any, lots: { any }, w: any, look: any, run: { any }): { any }
	if (look.kind ~= "driveway" and look.kind ~= "service") or w.tags.highway ~= "service" then
		return { { run = run, look = look } }
	end
	local cum = along(run)
	local total = cum[#cum]
	for _, L in if total >= LOT then lots else {} do
		-- (the longest stretch of it in there)
		local from, to, began: number? = 0, -1, nil
		local n = math.ceil(total / 3)
		for k = 0, n do
			local on = within(L, at(run, cum, total * k / n))
			if on then
				began = began or total * k / n
			end
			if began and (not on or k == n) then
				local finish = total * (if on then k else k - 1) / n
				if finish - began > to - from then
					from, to = began, finish
				end
				began = nil
			end
		end
		-- (one that goes on past it at both ends leads somewhere else: no lane of it)
		if from >= STUB and total - to >= STUB then
			continue
		end
		local lane = if to - from >= LOT then CityTags.way({ highway = "service", service = "parking_aisle", oneway = w.tags.oneway }, C.how) else nil
		if not lane then
			continue
		end
		aisle(C, lane)
		for side, key in { "RightParking", [-1] = "LeftParking" } do
			local hits, many = 0, 0
			for s = from + 3, to - 3, 6 do
				local p = CityLines.off(at(run, cum, s), rightOf(wayAt(run, cum, s)), side * (lane.core / 2 + 0.75 * lane.bay))
				many += 1
				hits += if within(L, p) then 1 else 0
			end
			lane.set[key] = hits >= ROOMY * many
		end
		if not (lane.set.LeftParking or lane.set.RightParking) then
			continue
		end
		L.built, lane.lot = true, true
		from, to = if from < STUB then 0 else from, if total - to < STUB then total else to
		-- (its places in there, from one near where it comes in, or a new one, to where it goes out)
		local spots = {}
		for i, p in run do
			spots[i] = { s = cum[i], p = p }
		end
		local function spot(s: number): number
			local best, least = 1, math.huge
			for i, x in spots do
				if math.abs(x.s - s) < least then
					best, least = i, math.abs(x.s - s)
				end
			end
			if least > 14 then
				best = 1
				while spots[best].s < s do
					best += 1
				end
				table.insert(spots, best, { s = s, p = node(C, at(run, cum, s)) })
			end
			return best
		end
		local i = spot(from)
		local k = spot(to)
		local out = {}
		for _, x in { { 1, i, look }, { i, k, lane }, { k, #spots, look } } do
			local some = {}
			for q = x[1], x[2] do
				table.insert(some, spots[q].p)
			end
			if #some >= 2 then
				table.insert(out, { run = some, look = x[3] })
			end
		end
		return out
	end
	return { { run = run, look = look } }
end

-- What of the kinds of way there are is driven on, and as what it's joined up: a street by its class, the others only to their like.
local DRIVEN = { road = "", service = "service", alley = "service", aisle = "aisle", driveway = "driveway" }

function CityStreets.read(C: any)
	local parts = {}
	local beside, lots = besides(C), lotsOf(C)
	for _, w in C.city.ways do
		local look, why = CityTags.way(w.tags, C.how, beside(w))
		if not look or not DRIVEN[look.kind] or w.area then
			local kind = look and look.kind
			if kind == "sidewalk" or why == "path" then
				-- (a line to walk along: a street's sidewalk, if it's by one, see CityThings)
				table.insert(C.footways, { w = w, sidewalk = kind == "sidewalk" })
			elseif kind == "track" or kind == "tram" then
				passed(C, w, if kind == "track" then "a railway: not built yet" else "a tram line: not built yet")
			elseif w.area and look and DRIVEN[kind] then
				passed(C, w, "square")
			elseif kind == "lot" then
				-- (once it's known which of them have a lane: below)
				continue
			elseif why or (look and look.why) then
				passed(C, w, why or look.why)
			end
			continue
		end
		if look.kind == "aisle" then
			aisle(C, look)
		elseif look.link and not C.how.want.Ramps and string.match(look.class, "^motorway") then
			passed(C, w, "a ramp: those are turned off")
			continue
		end
		C.whats[w.id] = look
		for _, whole in runs(C, w, C.reach) do
			for _, part in if #whole >= 2 then throughLots(C, lots, w, look, whole) else {} do
				table.insert(parts, { w = w, look = part.look, run = part.run })
				for i, p in part.run do
					p.uses = (p.uses or 0) + (if i == 1 or i == #part.run then 2 else 1)
				end
				if part.look.kind == "aisle" then
					local cum = along(part.run)
					for _, L in lots do
						L.built = L.built or within(L, at(part.run, cum, cum[#cum] / 2))
					end
				end
			end
		end
		C.breathe()
	end
	local built = {}
	for _, L in lots do
		built[L.w] = L.built
	end
	for _, w in C.city.ways do
		if w.area and w.tags.amenity == "parking" and not w.tags.highway and not built[w] then
			passed(C, w, "lot")
		end
	end
	-- (two places in one spot are one: a piece between them would be nothing long, and what's either side of it not joined)
	local same = {}
	local function one(n: any): any
		while same[n] do
			n = same[n]
		end
		return n
	end
	for _, part in parts do
		for i = 2, #part.run do
			local a, b = one(part.run[i - 1]), one(part.run[i])
			if a ~= b and far(a, b) < 0.5 then
				same[b] = a
				a.uses += b.uses
				a.tags, a.box = a.tags or b.tags, a.box or b.box
			end
		end
	end
	for _, part in if next(same) then parts else {} do
		local run = {}
		for _, n in part.run do
			if one(n) ~= run[#run] then
				table.insert(run, one(n))
			end
		end
		part.run = run
	end
	for _, part in parts do
		C.breathe()
		local w, look, run = part.w, part.look, part.run
		local tags = w.tags
		local class = tags.highway or "road"
		local link = string.match(class, "^(.*)_link$")
		local base = link or class
		local fast = base == "motorway" or base == "trunk"
		local set = look.set
		local from = 1
		for i = 2, #run do
			if run[i].uses >= 2 or i == #run then
				local pts = {}
				for k = from, i do
					table.insert(pts, { run[k][1], run[k][2] })
				end
				local a, b = run[from], run[i]
				from = i
				if length(pts) < 0.5 then
					continue
				end
				if look.turned then
					a, b, pts = b, a, backward(pts)
				end
				local layer = look.layer or tonumber(tags.layer) or 0
				if look.layer then
					layer = look.layer
				elseif tags.tunnel == "building_passage" then
					layer = 0
				elseif layer == 0 then
					layer = if tags.bridge and tags.bridge ~= "no" then 1 elseif tags.tunnel and tags.tunnel ~= "no" then -1 else 0
				end
				local group = DRIVEN[look.kind]
				if group == "" then
					group = if link and fast then "ramp" elseif fast then "motorway" elseif base == "service" or base == "track" then "service"
						elseif base == "pedestrian" then "walk" else "street"
				end
				if group == "driveway" then
					-- (a way in; a road only where it leads on to another)
					look = table.clone(look)
					look.width = nil
					local lane = CityTags.way({ highway = "service", oneway = tags.oneway }, C.everything)
					look.ways, look.set = look.set, lane.set
					look.across, look.from, look.left, look.lanes, look.walks, look.parking = lane.across, lane.from, {}, lane.lanes, {}, {}
					set = look.set
				end
				piece(C, {
					w = look.core or set.Width, one = set.TwoWay == false, what = look, set = set, class = class, link = link ~= nil,
					rank = if look.kind == "driveway" then 1.2 elseif look.kind == "aisle" then 1
						else look.rank or (RANK[base] or 2) - (if link then 0.5 else 0),
					group = group, bridgeSet = look.bridge,
					name = look.name, speed = look.speed, off = look.off, allow = look.allow, layer = layer, ways = { w.id }, median = 0,
					ring = tags.junction == "roundabout" or tags.junction == "circular", bridge = layer > 0,
				}, a, b, pts)
			end
		end
	end
	table.clear(C.places)
end

-- 3: a driveway that ends nowhere is a way in at the street, no road; the others are service roads.
function CityStreets.driveways(C: any)
	local again = true
	while again do
		again = false
		for _, e in C.edges do
			if e.gone or e.group ~= "driveway" then
				continue
			end
			for a = 1, 2 do
				local n = if a == 1 then e.a else e.b
				if #n.arms == 1 and not n.box then
					local o = other(e, a)
					for _, arm in o.arms do
						if arm.e.group ~= "driveway" then
							table.insert(C.entrances, {
								p = { o[1], o[2] }, out = heading(e, 3 - a), w = C.whats[e.ways[1]].width or e.w, ways = e.ways, set = e.what.ways or {},
							})
							break
						end
					end
					lost(C, "a driveway: only its way through the sidewalk is built", e)
					drop(e)
					again = true
					break
				end
			end
		end
	end
	for _, e in C.edges do
		if e.group == "driveway" then
			e.group = "service"
		end
	end
end

--------------------------------------------------------------------------------
-- 4: rings
--------------------------------------------------------------------------------

function CityStreets.rings(C: any)
	for _, first in C.edges do
		if first.gone or not first.ring or first.looked then
			continue
		end
		local loop, e: any = {}, first
		while e and not e.looked do
			e.looked = true
			table.insert(loop, e)
			local onward = nil
			for _, arm in e.b.arms do
				if arm.at == 1 and arm.e.ring and not arm.e.looked then
					onward = arm.e
					break
				end
			end
			e = onward
		end
		if loop[#loop].b ~= first.a then
			continue
		end
		local pts, lanes = { loop[1].pts[1] }, 1
		for _, x in loop do
			for i = 2, #x.pts do
				table.insert(pts, x.pts[i])
			end
			lanes = math.max(lanes, x.set.LanesPerDirection or 1)
		end
		local cum = along(pts)
		local total = cum[#cum]
		local n = math.max(24, total // 8)
		local x, z = 0, 0
		for k = 0, n - 1 do
			local p = at(pts, cum, total * k / n)
			x += p[1] / n
			z += p[2] / n
		end
		local c = { x, z }
		local least, most, sum = math.huge, 0, 0
		for k = 0, n - 1 do
			local r = far(at(pts, cum, total * k / n), c)
			least, most, sum = math.min(least, r), math.max(most, r), sum + r / n
		end
		local R: any = {
			c = c, r = sum, pts = pts, cum = cum, round = (most - least) / sum < 0.25, lanes = lanes, w = lanes * C.lane + 6,
			ways = waysOf(table.unpack(loop)), name = first.name, like = first, box = false, pieces = {},
		}
		for i, y in loop do
			R.pieces[i] = y.what
		end
		if R.round and not C.how.want.Roundabouts then
			-- (turned off: its streets cross in its middle)
			local n = node(C, c)
			for _, y in loop do
				drop(y)
			end
			for _, y in loop do
				for _, arm in table.clone(y.a.arms) do
					local line = table.clone(arm.e.pts)
					table.insert(line, if arm.at == 1 then 1 else #line + 1, { c[1], c[2] })
					detach(arm.e, arm.at)
					attach(n, arm.e, arm.at)
					setLine(arm.e, line)
				end
			end
			continue
		end
		table.insert(C.rings, R)
		for _, y in loop do
			y.a.ringOf, y.b.ringOf = R, R
			R.box = R.box or y.a.box == true
			drop(y)
		end
	end
end

--------------------------------------------------------------------------------
-- 5: the halves of a divided street
--------------------------------------------------------------------------------

-- One-way pieces of one name put end to end: { { pieces } }.
local function chains(C: any): { { any } }
	local onward, came = {}, {}
	for _, e in C.edges do
		if e.gone or not e.one or e.group == "motorway" or e.group == "ramp" or e.group == "aisle" or e.b.ringOf then
			continue
		end
		local best, least = nil, 50
		for _, arm in e.b.arms do
			local f = arm.e
			if arm.at == 1 and f ~= e and f.one and f.group == e.group and f.name == e.name and not came[f] then
				local turn = 180 - between(heading(e, 2), heading(f, 1))
				if turn < least then
					best, least = f, turn
				end
			end
		end
		if best then
			onward[e], came[best] = best, true
		end
	end
	local out = {}
	for _, e in C.edges do
		if not e.gone and e.one and not came[e] and (e.group == "street" or e.group == "service" or e.group == "walk") then
			local chain, x = { e }, onward[e]
			while x and not table.find(chain, x) do
				table.insert(chain, x)
				x = onward[x]
			end
			table.insert(out, chain)
		end
	end
	return out
end
local function lineOf(chain: { any }): any
	local pts, starts = table.clone(chain[1].pts), { 0 }
	for i = 2, #chain do
		table.insert(starts, length(pts))
		for k = 2, #chain[i].pts do
			table.insert(pts, chain[i].pts[k])
		end
	end
	local cum = along(pts)
	table.insert(starts, cum[#cum])
	local L = { pts = pts, cum = cum, starts = starts, x0 = math.huge, z0 = math.huge, x1 = -math.huge, z1 = -math.huge }
	for _, p in pts do
		L.x0, L.z0, L.x1, L.z1 = math.min(L.x0, p[1]), math.min(L.z0, p[2]), math.max(L.x1, p[1]), math.max(L.z1, p[2])
	end
	return L
end
-- Whether two lines come anywhere near one another.
local function near(L: any, M: any, d: number): boolean
	return L.x0 - d <= M.x1 and M.x0 - d <= L.x1 and L.z0 - d <= M.z1 and M.z0 - d <= L.z1
end
-- The longest run of pieces of chain P (its line L) that the other chain's line M runs back along, on the side the other traffic is: from, to.
local function alongside(C: any, L: any, M: any, need: number): (number, number)
	local from, to, now = 0, -1, nil
	for i = 1, #L.starts do
		local good = false
		if L.starts[i + 1] then
			local n, hits = math.max(2, (L.starts[i + 1] - L.starts[i]) // 12), 0
			for k = 1, n do
				local s = L.starts[i] + (L.starts[i + 1] - L.starts[i]) * (k - 0.5) / n
				local p, d = at(L.pts, L.cum, s), wayAt(L.pts, L.cum, s)
				local t, gap = project(M.pts, M.cum, p)
				if gap < APART * C.scale and dot(d, wayAt(M.pts, M.cum, t)) < -0.7 then
					local q = at(M.pts, M.cum, t)
					local side = dot({ q[1] - p[1], q[2] - p[2] }, rightOf(d)) * (if C.keepLeft then 1 else -1)
					hits += if side > -2 then 1 else 0
				end
			end
			good = hits / n >= need
		end
		if good and not now then
			now = i
		elseif not good and now then
			if i - 1 - now > to - from then
				from, to = now, i - 1
			end
			now = nil
		end
	end
	return from, to
end

-- Pieces P and Q (each end to end), the two ways of one street, made one piece between each two places on it.
local function zip(C: any, P: { any }, Q: { any })
	local L, M = lineOf(P), lineOf(Q)
	local total = L.cum[#L.cum]
	local n = math.max(2, total // 12)
	local middle, spots, gaps = {}, {}, {}
	for k = 0, n do
		local s = total * k / n
		local p = at(L.pts, L.cum, s)
		local t, gap = project(M.pts, M.cum, p)
		table.insert(middle, mix(p, at(M.pts, M.cum, t), 0.5))
		table.insert(spots, s)
		table.insert(gaps, gap)
	end
	middle[1], middle[#middle] = mix(L.pts[1], M.pts[#M.pts], 0.5), mix(L.pts[#L.pts], M.pts[1], 0.5)
	local widest = math.max(table.unpack(gaps))
	table.sort(gaps)
	local gap = gaps[#gaps // 2 + 1]
	-- where along it each place on either half lies; those that are one place
	local list, spot, up = {}, {}, {}
	local own = {}
	local function add(p: any, s: number)
		if not spot[p] then
			spot[p], up[p] = s, p
			table.insert(list, p)
		end
	end
	for i, e in P do
		add(e.a, L.starts[i])
		own[e] = true
	end
	add(P[#P].b, total)
	for _, e in Q do
		add(e.a, (project(L.pts, L.cum, e.a)))
		add(e.b, (project(L.pts, L.cum, e.b)))
		own[e] = true
	end
	local function top(p: any): any
		while up[p] ~= p do
			p = up[p]
		end
		return p
	end
	local function join(a: any, b: any)
		up[top(a)] = top(b)
	end
	join(P[1].a, Q[#Q].b)
	join(P[#P].b, Q[1].a)
	for _, p in table.clone(list) do
		for _, arm in p.arms do
			local e = arm.e
			if not own[e] and spot[e.a] and spot[e.b] and e.len <= 2 * widest + 40 then
				own[e] = true
				join(e.a, e.b)
			end
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		return if spot[a] ~= spot[b] then spot[a] < spot[b] else a.id < b.id
	end)
	for i = 2, #list do
		if spot[list[i]] - spot[list[i - 1]] <= 14 + 0.3 * gap then
			join(list[i], list[i - 1])
		end
	end
	local sets, order = {}, {}
	for _, p in list do
		local t = top(p)
		if not sets[t] then
			sets[t] = {}
			table.insert(order, t)
		end
		table.insert(sets[t], p)
	end
	local first, last = top(P[1].a), top(P[#P].b)
	local like, back = P[1], Q[1]
	for _, e in P do
		like = if e.len > like.len then e else like
	end
	for _, e in Q do
		back = if e.len > back.len then e else back
	end
	local ways = waysOf(table.unpack(P))
	ways = waysOf({ ways = ways }, table.unpack(Q))
	local stops = {}
	for _, t in order do
		local s = 0
		for _, p in sets[t] do
			s += spot[p] / #sets[t]
		end
		s = if t == first then 0 elseif t == last then total else s
		local pos = at(middle, spots, s)
		local ring = nil
		for _, p in sets[t] do
			ring = ring or p.ringOf
		end
		if ring then
			pos = at(ring.pts, ring.cum, (project(ring.pts, ring.cum, pos)))
		end
		local new = node(C, pos)
		new.ringOf = ring
		for _, p in sets[t] do
			new.box = new.box or p.box
			new.tags = new.tags or p.tags
			for _, arm in table.clone(p.arms) do
				if not own[arm.e] then
					local e, a = arm.e, arm.at
					detach(e, a)
					attach(new, e, a)
					if far(pos, e.pts[if a == 1 then 1 else #e.pts]) > 1 then
						local pts = table.clone(e.pts)
						table.insert(pts, if a == 1 then 1 else #pts + 1, { pos[1], pos[2] })
						setLine(e, pts)
					end
				end
			end
		end
		table.insert(stops, { s = s, n = new, p = { pos[1], pos[2] } })
	end
	for _, e in C.edges do
		if own[e] then
			drop(e)
		end
	end
	table.sort(stops, function(a: any, b: any): boolean
		return if a.s ~= b.s then a.s < b.s else a.n.id < b.n.id
	end)
	local left = gap - (like.w + back.w) / 2
	local median = if total >= SPLIT and left > 4 then left else 0
	local what = CityTags.joined(like.what, back.what, median, C.how)
	for i = 2, #stops do
		local a, b = stops[i - 1], stops[i]
		local pts = { a.p }
		for k, s in spots do
			if s > a.s + 4 and s < b.s - 4 then
				table.insert(pts, middle[k])
			end
		end
		table.insert(pts, b.p)
		local new = piece(C, like, a.n, b.n, pts)
		become(new, what)
		new.one, new.ways, new.median = false, ways, median
	end
end

function CityStreets.halves(C: any)
	for _ = 1, 200 do
		local list = chains(C)
		local lines, byName = {}, {}
		for i, chain in list do
			lines[i] = lineOf(chain)
			C.breathe()
			local key = (chain[1].name or "") .. "|" .. chain[1].group
			byName[key] = byName[key] or {}
			table.insert(byName[key], i)
		end
		local best: any = nil
		for i, P in list do
			C.breathe()
			for _, k in byName[(P[1].name or "") .. "|" .. P[1].group] do
				local Q = list[k]
				if k <= i or not near(lines[i], lines[k], APART * C.scale) then
					continue
				end
				local shared = P[1].a == Q[#Q].b or P[#P].b == Q[1].a
				if not P[1].name and not shared then
					continue
				end
				local need = if shared then 0.35 else 0.55
				local from, to = alongside(C, lines[i], lines[k], need)
				if to < from then
					continue
				end
				local from2, to2 = alongside(C, lines[k], lines[i], need)
				if to2 < from2 then
					continue
				end
				local l1 = lines[i].starts[to + 1] - lines[i].starts[from]
				local l2 = lines[k].starts[to2 + 1] - lines[k].starts[from2]
				local l = math.min(l1, l2)
				if l >= 25 and (not best or l > best.l) then
					best = { l = l, P = table.move(P, from, to, 1, {}), Q = table.move(Q, from2, to2, 1, {}) }
				end
			end
		end
		if not best then
			break
		end
		zip(C, best.P, best.Q)
		C.breathe()
	end
end

-- A loop to turn round in at a street's end - a way that comes back to where it began, or a ring with one street coming in - is a bulb there.
-- (STEM: how much of the street has to be left between it and the street that comes from, for its corners and a crosswalk)
local BULB, STEM = 330, 48
function CityStreets.bulbs(C: any)
	local function bulb(n: any, arm: any, c: any, r: number, w: number)
		local radius = math.max(r + w / 2, arm.e.w / 2 + 12)
		local line = outward(arm.e, arm.at)
		line = table.move(line, 1, #line, 2, { c })
		-- (one right by the street it's on goes straight there, and further out)
		local start, wide = line[#line], 0
		for _, other_ in other(arm.e, arm.at).arms do
			wide = if other_.e ~= arm.e then math.max(wide, other_.e.w) else wide
		end
		local need = radius + wide / 2 + STEM
		if wide > 0 and far(start, c) < need then
			c = CityLines.off(start, way(start, c), need)
			line = { c, start }
		end
		line[1] = { c[1], c[2] }
		setLine(arm.e, if arm.at == 1 then line else backward(line))
		n[1], n[2] = c[1], c[2]
		n.bulb = { radius = radius, island = r - w / 2 }
		C.bulbs += 1
	end
	for _, e in C.edges do
		if e.gone or e.a ~= e.b or e.len > BULB or #e.a.arms ~= 3 then
			continue
		end
		-- (as round as a loop to turn in is; not a long thin one)
		local area, x, z = 0, 0, 0
		for i = 2, #e.pts do
			local p, q = e.pts[i - 1], e.pts[i]
			local d = far(p, q)
			area += (p[1] * q[2] - q[1] * p[2]) / 2
			x += (p[1] + q[1]) / 2 * d / e.len
			z += (p[2] + q[2]) / 2 * d / e.len
		end
		if 4 * math.pi * math.abs(area) / (e.len * e.len) > 0.55 then
			local n = e.a
			drop(e)
			bulb(n, n.arms[1], { x, z }, e.len / (2 * math.pi), e.w)
		end
	end
	for i = #C.rings, 1, -1 do
		local r = C.rings[i]
		local n, arms = nil, 0
		for _, e in C.edges do
			if not e.gone then
				for _, p in { e.a, e.b } do
					if p.ringOf == r then
						n = p
						arms += 1
					end
				end
			end
		end
		if r.round and arms == 1 and r.r < 60 then
			n.ringOf = nil
			table.remove(C.rings, i)
			bulb(n, n.arms[1], r.c, r.r, r.w)
		end
	end
end

-- Where one gets from piece e's end a by going straight on along up to three other pieces, no further than `most` studs and never against a
-- one-way street (back: coming to there instead): { [place] = how far }, in order as a list too.
local function ahead(e: any, a: number, most: number, back: boolean): ({ [any]: number }, { any })
	local n = if a == 1 then e.a else e.b
	local seen, order = { [n] = 0 }, { n }
	local now = { { n = n, s = 0, d = nil :: any } }
	for _ = 1, 3 do
		local next_ = {}
		for _, x in now do
			for _, arm in x.n.arms do
				local f = arm.e
				local o = other(f, arm.at)
				if f == e or f.group ~= "street" or seen[o] or x.s + f.len > most or (f.one and arm.at ~= (if back then 2 else 1)) then
					continue
				end
				local d = heading(f, arm.at)
				if not x.d or between(d, x.d) < 35 then
					seen[o] = x.s + f.len
					table.insert(order, o)
					local h = heading(f, 3 - arm.at)
					table.insert(next_, { n = o, s = x.s + f.len, d = { -h[1], -h[2] } })
				end
			end
		end
		now = next_
	end
	return seen, order
end

-- Piece e, one-way, as a slip lane: { p (the corner it cuts), d (the way traffic comes to that), from, to (where it leaves and joins), radius
-- (of its curb round the corner) }, if that's what it is: it leaves a street before an intersection and joins the other one after it, on the side
-- they drive on. nil otherwise; and whether it's a link by an intersection all the same (for turning across the other traffic, say).
local SLIP = 90
local TURNING = "a lane for turning, cut across the corner: the corner is built without it"
local function slipOf(C: any, e: any): (any, boolean)
	if not e.one or e.a == e.b or e.len > SLIP * C.scale or (not e.link and (e.name or e.len > 70 * C.scale)) then
		return nil, false
	end
	local most = 1.3 * e.len + 20
	local to = ahead(e, 1, most, false)
	local from, order = ahead(e, 2, most, true)
	local best, least = nil, math.huge
	for _, n in order do
		local s = to[n]
		if s and s > 8 and from[n] > 8 and #n.arms >= 3 and s + from[n] < least then
			best, least = n, s + from[n]
		end
	end
	if not best then
		return nil, false
	end
	local p = { best[1], best[2] }
	local d, out = way(e.pts[1], p), way(p, e.pts[#e.pts])
	local turn = between(d, out)
	if turn < 40 or turn > 140 or (cross(d, out) > 0) == (C.keepLeft == true) then
		return nil, e.link
	end
	local wide = 0
	for _, arm in best.arms do
		wide = math.max(wide, arm.e.w)
	end
	local reach = math.min(far(e.pts[1], p), far(p, e.pts[#e.pts])) - wide / 2
	return { p = p, d = d, from = e.pts[1], to = e.pts[#e.pts], radius = math.clamp(math.round(reach / math.tan(math.rad(turn) / 2)), 12, 60), ways = e.ways,
		name = e.name }, true
end

-- A lane cut across a corner on the side they drive on: a slip lane of the street it leaves, no road of its own (see CityThings.place).
function CityStreets.slips(C: any)
	for _, e in C.edges do
		local slip, by = nil, false
		if not e.gone and e.group == "street" then
			slip, by = slipOf(C, e)
		end
		if slip then
			table.insert(C.slips, slip)
			drop(e)
		elseif by then
			lost(C, TURNING, e)
			drop(e)
		end
		C.breathe()
	end
end

-- 6: any other lane cut across a corner for turning: no road of its own either.
function CityStreets.turningLanes(C: any)
	for _, e in C.edges do
		if e.gone or not e.link or e.group ~= "street" or e.len > 90 * C.scale then
			continue
		end
		local seen, corner = {}, false
		for _, arm in e.a.arms do
			seen[other(arm.e, arm.at)] = arm.e ~= e
		end
		for _, arm in e.b.arms do
			corner = corner or (arm.e ~= e and seen[other(arm.e, arm.at)] == true)
		end
		if corner or e.len < 60 * C.scale then
			lost(C, TURNING, e)
			drop(e)
		end
	end
end

-- A dead end right beside a street, which the map has no way on from: where people walk, it's joined to that; any other stops clear of it.
local NEAR = 14
function CityStreets.dangling(C: any)
	local G = CityLines.grid(60)
	for _, e in C.edges do
		if not e.gone and (e.group == "street" or e.group == "walk" or e.group == "service") then
			local cum = along(e.pts)
			for k = 0, math.ceil(e.len / 20) do
				G.put(at(e.pts, cum, math.min(k * 20, e.len)), e)
			end
		end
	end
	for _, e in table.clone(C.edges) do
		for a = 1, if e.gone or e.group == "motorway" or e.group == "ramp" or e.group == "aisle" then 0 else 2 do
			local n = if a == 1 then e.a else e.b
			if #n.arms ~= 1 or n.box or n.ringOf or n.bulb then
				continue
			end
			local f, least, t = nil, math.huge, 0
			G.near(n, 90, function(o: any)
				if not o.gone and o ~= e then
					local s, D = project(o.pts, along(o.pts), n)
					local gap = D - (o.w + e.w) / 2 - C.walk
					-- (not one it's by for having left it a moment ago)
					if gap < NEAR and gap < least and other(e, a) ~= o.a and other(e, a) ~= o.b then
						f, least, t = o, gap, s
					end
				end
			end)
			if not f then
				continue
			end
			local pts = outward(e, a)
			if e.group == "walk" or f.group == "walk" then
				local ends = if t < 12 then 1 elseif t > f.len - 12 then 2 else nil
				local new = if ends == 1 then f.a elseif ends == 2 then f.b else nil
				local line = table.clone(pts)
				if new and new.ringOf then
					continue
				elseif not new then
					local cum = along(f.pts)
					new = node(C, at(f.pts, cum, t))
					local rest, b = CityLines.stretch(f.pts, cum, t, f.len), f.b
					detach(f, 2)
					setLine(f, CityLines.stretch(f.pts, cum, 0, t))
					attach(new, f, 2)
					piece(C, f, new, b, rest)
				end
				table.insert(line, 1, { new[1], new[2] })
				detach(e, a)
				attach(new, e, a)
				setLine(e, if a == 1 then line else backward(line))
			else
				local cum, fc = along(pts), along(f.pts)
				local s = 0
				while s < e.len - 40 and select(2, project(f.pts, fc, at(pts, cum, s))) < (f.w + e.w) / 2 + C.walk + NEAR do
					s += 3
				end
				if s < e.len - 40 then
					local rest = CityLines.stretch(pts, cum, s, e.len)
					n[1], n[2] = rest[1][1], rest[1][2]
					setLine(e, if a == 1 then rest else backward(rest))
				end
			end
		end
		C.breathe()
	end
end

CityStreets.attach, CityStreets.detach, CityStreets.setLine = attach, detach, setLine
CityStreets.node, CityStreets.piece, CityStreets.drop = node, piece, drop
CityStreets.become = become
CityStreets.heading, CityStreets.outward, CityStreets.other, CityStreets.flip = heading, outward, other, flip
CityStreets.SHARP, CityStreets.SWUNG, CityStreets.LEAST = SHARP, SWUNG, LEAST

return CityStreets
