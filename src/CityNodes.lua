--[[
	CityNodes: The places where a city's streets meet (see CityStreets), made ones the plugin has an intersection for: too close together
	made one (together), arms at too sharp an angle swung round (swing), and which street runs on through each (through): one always has to,
	as two that both end at a point make a corner, no intersection (see Junctions). Then the roads (roads): pieces put end to end.
]]

local CityLines = require(script.Parent.CityLines)
local CityStreets = require(script.Parent.CityStreets)
local CityTags = require(script.Parent.CityTags)

local far, mix, way, between, cross = CityLines.far, CityLines.mix, CityLines.way, CityLines.between, CityLines.cross
local along, backward, at, wayAt, project, stretch = CityLines.along, CityLines.backward, CityLines.at, CityLines.wayAt, CityLines.project,
	CityLines.stretch
local attach, detach, setLine, node, piece, drop = CityStreets.attach, CityStreets.detach, CityStreets.setLine, CityStreets.node, CityStreets.piece,
	CityStreets.drop
local heading, outward, other, flip, lost = CityStreets.heading, CityStreets.outward, CityStreets.other, CityStreets.flip, CityStreets.lost
local SHARP, SWUNG, LEAST = CityStreets.SHARP, CityStreets.SWUNG, CityStreets.LEAST

local CityNodes: any = {}

-- how far straight on two arms may be from one another to be one street running through (degrees): the first pair, and a second crossing it
local BEND, ACROSS = 75, 45

-- Every place there still is, in order.
local function places(C: any): { any }
	local seen, out = {}, {}
	for _, e in C.edges do
		if not e.gone then
			for _, n in { e.a, e.b } do
				if not seen[n] then
					seen[n] = true
					table.insert(out, n)
				end
			end
		end
	end
	return out
end

--------------------------------------------------------------------------------
-- 7: places too close together
--------------------------------------------------------------------------------

-- End a of piece e moved to pos, what's by it with it, less and less.
local function drag(e: any, a: number, pos: any)
	local pts = outward(e, a)
	local x, z = pos[1] - pts[1][1], pos[2] - pts[1][2]
	local m = math.sqrt(x * x + z * z)
	if m < 0.01 then
		return
	end
	local cum = along(pts)
	local reach = math.max(math.min(math.max(40, 4 * m), 0.98 * cum[#cum]), 1e-3)
	local out = {}
	for i, p in pts do
		local k = math.max(0, 1 - cum[i] / reach)
		out[i] = { p[1] + x * k, p[2] + z * k }
	end
	setLine(e, if a == 1 then out else backward(out))
end

-- How short piece e has to be for the places at its ends to be too close; nil where neither may move.
local function tooClose(C: any, e: any): number?
	if e.a == e.b or e.group == "motorway" or e.group == "ramp" or e.a.ringOf or e.b.ringOf or #e.a.arms < 3 or #e.b.arms < 3 then
		return nil
	end
	local d = heading(e, 1)
	local function across(n: any): number
		local w = 0
		for _, arm in n.arms do
			if arm.e ~= e then
				local turn = between(heading(arm.e, arm.at), d)
				if turn > 30 and turn < 150 then
					w = math.max(w, arm.e.w)
				end
			end
		end
		return w
	end
	local wa, wb = across(e.a), across(e.b)
	return if wa == 0 or wb == 0 then 10 else (wa + wb) / 2 + C.corner
end

function CityNodes.together(C: any)
	local again = true
	while again do
		again = false
		local list = {}
		for _, e in C.edges do
			if not e.gone and e.len < 160 then
				local need = tooClose(C, e)
				if need and e.len < need then
					table.insert(list, e)
				end
			end
		end
		table.sort(list, function(a: any, b: any): boolean
			return if a.len ~= b.len then a.len < b.len else a.id < b.id
		end)
		for _, e in list do
			local need = if e.gone then nil else tooClose(C, e)
			if not need or e.len >= need then
				continue
			end
			local a, b = e.a, e.b
			drop(e)
			local ra, rb = 0, 0
			for _, arm in a.arms do
				ra = math.max(ra, arm.e.rank)
			end
			for _, arm in b.arms do
				rb = math.max(rb, arm.e.rank)
			end
			local new = node(C, mix(a, b, if ra == rb then 0.5 elseif ra > rb then 0 else 1))
			new.tags, new.box = a.tags or b.tags, a.box or b.box
			for _, n in { a, b } do
				for _, arm in table.clone(n.arms) do
					detach(arm.e, arm.at)
					drag(arm.e, arm.at, new)
					attach(new, arm.e, arm.at)
				end
			end
			for _, arm in table.clone(new.arms) do
				local f = arm.e
				if not f.gone and f.a == f.b and f.len < 120 then
					lost(C, "a loop smaller than its road is wide", f, true)
					drop(f)
				end
			end
			C.merged += 1
			again = true
		end
		C.breathe()
	end
end

-- Dead ends no longer than the road they leave is wide.
function CityNodes.stubs(C: any)
	local again = true
	while again do
		again = false
		for _, e in C.edges do
			if e.gone then
				continue
			end
			for a = 1, 2 do
				local n, o = if a == 1 then e.a else e.b, other(e, a)
				if #n.arms == 1 and not n.ringOf and (#o.arms > 1 or o.ringOf) and not (n.box and #o.arms <= 2) then
					local wide = if #o.arms > 1 then 0 else 40
					for _, arm in o.arms do
						wide = if arm.e ~= e then math.max(wide, arm.e.w) else wide
					end
					if e.len < wide / 2 + C.walk + 14 then
						lost(C, string.format("too short to build (%d m)", math.max(math.round(e.len / C.scale), 1)), e, not n.box)
						drop(e)
						again = true
						break
					end
				end
			end
		end
	end
end

--------------------------------------------------------------------------------
-- 9: which street runs on through a place
--------------------------------------------------------------------------------

-- Whether two arms can be one road: the same way round, one as wide as the other or nearly.
local function fits(a: any, b: any): boolean
	local e, f = a.e, b.e
	if e.one ~= f.one or (e.one and a.at == b.at) or e.group ~= f.group then
		return false
	end
	return math.abs(e.w - f.w) <= 12.5 or math.min(e.len, f.len) < 150
end

-- Whether the sidewalks go on from arm a into arm b as they are; and how many a's piece has.
local function sameWalks(a: any, b: any): boolean
	local e, f = a.e.set, b.e.set
	local l, r = e.LeftSidewalk == true, e.RightSidewalk == true
	if a.at == 1 then
		l, r = r, l
	end
	local l2, r2 = f.LeftSidewalk == true, f.RightSidewalk == true
	if b.at == 2 then
		l2, r2 = r2, l2
	end
	return l == l2 and r == r2
end
local function walksOf(e: any): number
	return (if e.set.LeftSidewalk then 1 else 0) + (if e.set.RightSidewalk then 1 else 0)
end

-- Which of place n's arms run on into one another: { { i, j } }, the one all others end on first. loose: whatever their settings.
local function pairsAt(n: any, loose: boolean?): { any }
	local arms = n.arms
	if #arms == 2 then
		return if arms[1].e ~= arms[2].e and fits(arms[1], arms[2]) then { { 1, 2 } } else {}
	elseif #arms < 2 then
		return {}
	end
	local H, street = {}, false
	for i, arm in arms do
		H[i] = heading(arm.e, arm.at)
		street = street or (arm.e.group ~= "ramp" and arm.e.group ~= "motorway")
	end
	local list = {}
	for i = 1, #arms do
		for j = i + 1, #arms do
			local e, f = arms[i].e, arms[j].e
			-- (where a street is met, a ramp ends: it doesn't run on into the next)
			if e == f or not (loose or fits(arms[i], arms[j])) or (street and (e.group == "ramp" or f.group == "ramp")) then
				continue
			end
			local turn = 180 - between(H[i], H[j])
			local score = turn + 8 * math.abs(e.rank - f.rank) - 4 * math.min(e.rank, f.rank) + (if math.abs(e.w - f.w) > 6 then 6 else 0)
				+ (if e.name and e.name == f.name then -25 elseif e.name and f.name then 12 else 4)
			local same = sameWalks(arms[i], arms[j])
			table.insert(list, { i, j, turn = turn, score = score + (if same then 0 else 10), split = not same and not (e.name and e.name == f.name) })
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		if math.abs(a.score - b.score) > 1e-9 then
			return a.score < b.score
		end
		return if a[1] ~= b[1] then a[1] < b[1] else a[2] < b[2]
	end)
	local out, used = {}, {}
	for _, c in list do
		local i, j = c[1], c[2]
		if used[i] or used[j] then
			continue
		end
		if #out > 0 then
			-- (one crossing the first: its arms on either side of it, none along it)
			local a, b = H[out[1][1]], H[out[1][2]]
			local round = cross(a, b)
			local function side(h: any): boolean
				local r, s = cross(a, h), cross(h, b)
				return if round > 0 then r > 0 and s > 0 else not (r < 0 and s < 0)
			end
			-- (two streets with other sidewalks each end there: both keep theirs)
			if c.split or c.turn > ACROSS or side(H[i]) == side(H[j])
				or math.min(between(H[i], a), between(H[i], b), between(H[j], a), between(H[j], b)) < LEAST
			then
				continue
			end
		elseif c.turn > BEND then
			continue
		end
		table.insert(out, c)
		used[i], used[j] = true, true
	end
	return out
end

--------------------------------------------------------------------------------
-- 8: arms at too sharp an angle
--------------------------------------------------------------------------------

-- Piece e, leaving a place at end a close beside piece f (its end b there), ends on f further out instead, where it's clear of it.
local function swingOne(C: any, e: any, a: number, f: any, b: number): boolean
	local P, T = outward(e, a), outward(f, b)
	local cp, ct = along(P), along(T)
	local want = (e.w + f.w) / 2 + 2 * C.walk + 6
	local s, st, D = 10, 0, 0
	while true do
		if s >= cp[#cp] - 4 then
			return false
		end
		st, D = project(T, ct, at(P, cp, s))
		if D >= want then
			break
		end
		s += 6
	end
	local room = f.w / 2 + 12
	if st >= ct[#ct] - 2 and D > want * 1.5 then
		return false
	end
	local hit = math.max(st - D / math.tan(math.rad(SWUNG)), room)
	if hit > ct[#ct] - room then
		return false
	end
	local pos = at(T, ct, hit)
	local line = stretch(P, cp, s, cp[#cp])
	if between(way(pos, line[1]), wayAt(T, ct, hit)) < LEAST then
		return false
	end
	table.insert(line, 1, { pos[1], pos[2] })
	local new = node(C, pos)
	local beyond = other(f, b)
	detach(e, a)
	attach(new, e, a)
	setLine(e, if a == 1 then line else backward(line))
	-- (f in two there)
	local near, rest = stretch(T, ct, 0, hit), stretch(T, ct, hit, ct[#ct])
	detach(f, 3 - b)
	attach(new, f, 3 - b)
	setLine(f, if b == 1 then near else backward(near))
	piece(C, f, if b == 1 then new else beyond, if b == 1 then beyond else new, if b == 1 then rest else backward(rest))
	return true
end

function CityNodes.swing(C: any)
	local todo = places(C)
	local k, turned = 1, 0
	while todo[k] and turned < 2000 do
		local n = todo[k]
		k += 1
		if #n.arms < 3 or n.ringOf then
			continue
		end
		local mates = {}
		for _, c in pairsAt(n) do
			mates[c[1]], mates[c[2]] = c[2], c[1]
		end
		local done = false
		for i, x in n.arms do
			for j, y in n.arms do
				local e, f = x.e, y.e
				if i == j or mates[i] == j or e == f or e.stuck or (e.group == "ramp" and (f.group == "motorway" or f.group == "ramp")) then
					continue
				end
				local more = if e.rank ~= f.rank then e.rank > f.rank elseif e.w ~= f.w then e.w > f.w else i < j
				if (mates[i] and not mates[j]) or (more and mates[i] and not (mates[j] and not mates[i])) then
					continue
				end
				if between(heading(e, x.at, 60), heading(f, y.at, 60)) >= SHARP then
					continue
				end
				if swingOne(C, e, x.at, f, y.at) then
					done = true
				else
					e.stuck = true
				end
				break
			end
			if done then
				break
			end
		end
		if done then
			turned += 1
			C.swung += 1
			table.insert(todo, n)
		end
		if k % 100 == 0 then
			C.breathe()
		end
	end
	-- (two the square's edge cuts before they've parted: the lesser goes)
	for _, e in C.edges do
		if e.stuck and not e.gone then
			e.stuck = nil
			if (e.a.box or e.b.box) and e.len < 260 then
				lost(C, "cut off by the edge of the map", e)
				drop(e)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- 9, 10: who runs through, and the roads that makes
--------------------------------------------------------------------------------

-- Arm b's piece takes arm a's settings, so a runs on through the place they meet at: all of it where it's short, else its first stretch, the
-- change coming after that, end to end. Returns the places to look at again.
local function lend(C: any, n: any, a: any, b: any, wide: number): { any }
	local e, f = a.e, b.e
	-- (just past the corners, the crosswalk and the stop line)
	local D = wide / 2 + (if walksOf(e) > 0 then 34 else 28)
	local same = a.at ~= b.at
	local function like(g: any)
		g.one, g.group, g.median, g.off, g.allow = e.one, e.group, e.median, e.off, e.allow
		CityStreets.become(g, if same then e.what else CityTags.turned(e.what))
	end
	if f.len < D + 30 then
		local far_ = other(f, b.at)
		like(f)
		if e.one and a.at == b.at then
			flip(f)
		end
		return { n, far_ }
	end
	local T = outward(f, b.at)
	local cum = along(T)
	local m = node(C, at(T, cum, D))
	local near, rest = stretch(T, cum, 0, D), stretch(T, cum, D, cum[#cum])
	local b0 = b.at
	detach(f, b0)
	attach(m, f, b0)
	setLine(f, if b0 == 1 then rest else backward(rest))
	-- (running on from e the way e runs)
	local leaves = a.at == 2
	local g = piece(C, f, if leaves then n else m, if leaves then m else n, if leaves then near else backward(near))
	same = true
	like(g)
	return { n, m, other(f, b0) }
end

function CityNodes.through(C: any)
	local todo, waiting, lent = places(C), {}, {}
	for _, n in todo do
		waiting[n] = true
	end
	local k = 1
	while todo[k] do
		local n = todo[k]
		k += 1
		waiting[n] = nil
		n.pairs = {}
		if n.ringOf or #n.arms < 2 then
			continue
		end
		local list = pairsAt(n)
		if #list == 0 and #n.arms >= 3 then
			list = pairsAt(n, true)
			if #list > 0 then
				local a, b = n.arms[list[1][1]], n.arms[list[1][2]]
				local more = walksOf(a.e) - walksOf(b.e)
				if math.abs(a.e.rank - b.e.rank) <= 1 and more ~= 0 then
					-- (the one with sidewalks, so they go on past the corners)
					if more < 0 then
						a, b = b, a
					end
				elseif a.e.rank < b.e.rank or (a.e.rank == b.e.rank and a.e.w < b.e.w) then
					a, b = b, a
				end
				if lent[b.e] then
					-- (one so short that it's been given another's already: as it is)
					list = { list[1] }
				else
					lent[b.e] = true
					local wide = 0
					for _, arm in n.arms do
						wide = math.max(wide, arm.e.w)
					end
					for _, p in lend(C, n, a, b, wide) do
						if not waiting[p] then
							waiting[p] = true
							table.insert(todo, p)
						end
					end
					C.lent += 1
					continue
				end
			else
				-- (nothing near straight on: the two that bend least)
				local least, H = math.huge, {}
				for i, arm in n.arms do
					H[i] = heading(arm.e, arm.at)
				end
				for i = 1, #n.arms do
					for j = i + 1, #n.arms do
						local turn = 180 - between(H[i], H[j])
						if turn < least and n.arms[i].e ~= n.arms[j].e and fits(n.arms[i], n.arms[j]) then
							least, list = turn, { { i, j } }
						end
					end
				end
			end
		end
		n.pairs = list
		if k % 100 == 0 then
			C.breathe()
		end
	end
end

-- How a road is laid out across, as text: pieces alike in it are one road's.
local function layoutOf(set: any): string
	local out = {}
	for _, k in {
		"Width", "TwoWay", "LanesPerDirection", "MedianType", "MedianWidth", "LeftParking", "RightParking", "ParkingStyle", "LeftBikeLane", "RightBikeLane",
		"LeftShoulder", "RightShoulder", "LeftTransitLane", "RightTransitLane", "LeftHOVLane", "RightHOVLane", "CenterLine", "RoadMaterial",
	} do
		table.insert(out, tostring(set[k]))
	end
	return table.concat(out, "|")
end

-- What's painted on road R: nothing on alleys, service ways, aisles and where people walk; no more than a line down its middle where the map
-- doesn't say how many lanes it has.
function CityNodes.marks(C: any, R: any)
	local set, from = R.set, R.what.from
	if R.group == "motorway" or R.group == "ramp" then
		return
	end
	local bare = R.group ~= "street" or R.what.kind ~= "road" or R.class == "living_street"
	local known = from.LanesPerDirection == "tagged" or from.LanesPerDirection == "beside"
	for _, id in R.ways do
		known = known or C.wayOf[id].tags.lane_markings == "yes"
	end
	if bare then
		set.CenterLine = "None"
	end
	if bare or not known then
		set.LaneLines, set.EdgeLines = "None", false
	end
end

-- The roads: C.roads, a list of { line, spans (where on it is which layer: { from, to, layer }), stops ({ n = a place, s = how far along }),
-- closed, w, one, set, rank, group, class, name, speed, ways, len }, the most important first.
function CityNodes.roads(C: any)
	local mates = {}
	for _, n in places(C) do
		for _, c in n.pairs or {} do
			local a, b = n.arms[c[1]], n.arms[c[2]]
			mates[a], mates[b] = b, a
		end
	end
	local list = {}
	for _, e in C.edges do
		if not e.gone then
			table.insert(list, e)
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		return if a.rank ~= b.rank then a.rank > b.rank else a.id < b.id
	end)
	local seen = {}
	C.roads = {}
	for round = 1, 2 do
		for _, first in list do
			if seen[first] then
				continue
			end
			local from = if not mates[first.arms[1]] then 1 elseif not mates[first.arms[2]] then 2 else nil
			if not from and round == 1 then
				continue
			end
			-- (loops, with no end to begin at, last)
			local chain, closed = {}, false
			local e, a = first, from or 1
			while true do
				if seen[e] then
					closed = true
					break
				end
				seen[e] = true
				table.insert(chain, { e = e, at = a })
				local mate = mates[e.arms[3 - a]]
				if not mate then
					break
				end
				e, a = mate.e, mate.at
			end
			if chain[1].e.one and chain[1].at == 2 then
				local back = {}
				for i = #chain, 1, -1 do
					table.insert(back, { e = chain[i].e, at = 3 - chain[i].at })
				end
				chain = back
			end
			local R: any = { line = {}, spans = {}, stops = {}, ways = {}, len = 0, rank = 0, joins = {} }
			local names, classes, speeds, seenWay = {}, {}, {}, {}
			local walks = { LeftSidewalk = 0, RightSidewalk = 0 }
			local paved, paving = {}, nil :: any
			local layouts, longest = {}, nil
			C.breathe()
			for i, c in chain do
				local x = c.e
				x.road = R
				local pts = outward(x, c.at)
				if i == 1 then
					table.insert(R.line, pts[1])
					table.insert(R.stops, { n = if c.at == 1 then x.a else x.b, s = 0 })
				end
				for q = 2, #pts do
					table.insert(R.line, pts[q])
				end
				table.insert(R.spans, { from = R.len, to = R.len + x.len, layer = x.layer })
				R.len += x.len
				table.insert(R.stops, { n = other(x, c.at), s = R.len })
				local what = if c.at == 1 then x.what else CityTags.turned(x.what)
				for k in walks do
					walks[k] += if what.set[k] then x.len else 0
				end
				local stone = what.set.SidewalkMaterial
				if stone then
					paved[stone] = paved[stone] or { len = 0, set = what.set }
					paved[stone].len += x.len
					paving = if not paving or paved[stone].len > paving.len then paved[stone] else paving
				end
				local text = layoutOf(what.set)
				layouts[text] = layouts[text] or { len = 0, what = what, e = x }
				layouts[text].len += x.len
				if not longest or layouts[text].len > longest.len then
					longest = layouts[text]
				end
				classes[x.class] = (classes[x.class] or 0) + x.len
				if x.name then
					names[x.name] = (names[x.name] or 0) + x.len
				end
				if x.speed then
					speeds[x.speed] = (speeds[x.speed] or 0) + x.len
				end
				R.rank = math.max(R.rank, x.rank)
				R.bridge = R.bridge or x.bridgeSet
				for _, id in x.ways do
					if not seenWay[id] then
						seenWay[id] = true
						table.insert(R.ways, id)
					end
				end
			end
			local function commonest(of: any): any
				local keys = {}
				for v in of do
					table.insert(keys, v)
				end
				table.sort(keys, function(a: any, b: any): boolean
					return if of[a] ~= of[b] then of[a] > of[b] else tostring(a) < tostring(b)
				end)
				return keys[1]
			end
			table.sort(R.ways)
			local x = longest.e
			R.closed = closed and R.stops[1].n == R.stops[#R.stops].n
			R.w, R.one, R.group, R.off, R.allow, R.link = x.w, x.one, x.group, x.off, x.allow, x.link
			R.name, R.class, R.speed = commonest(names), commonest(classes), commonest(speeds)
			-- (its layout is that of most of it; a sidewalk, where most of it has one)
			R.what = table.clone(longest.what)
			R.set = table.clone(longest.what.set)
			for k, on in walks do
				R.set[k] = on > R.len / 2
			end
			local most = paving ~= nil and paving.len > R.len / 2
			R.set.SidewalkMaterial, R.set.SidewalkColor = if most then paving.set.SidewalkMaterial else nil, if most then paving.set.SidewalkColor else nil
			CityNodes.marks(C, R)
			table.insert(C.roads, R)
		end
	end
	for _, r in C.rings do
		if not r.round then
			-- (as wide as its lanes need; nobody walks inside it)
			local what = table.clone(r.like.what)
			local set = table.clone(what.set)
			set.LanesPerDirection, set.TwoWay = r.lanes, false
			set[if C.keepLeft then "RightSidewalk" else "LeftSidewalk"] = false
			set[if C.keepLeft then "LeftSidewalk" else "RightSidewalk"] = r.walked == true
			what.set, what.from = set, table.clone(what.from)
			what.across = { lane = what.across.lane, single = false, bays = {} }
			CityTags.fit(what, C.how)
			local R = {
				line = r.pts, spans = { { from = 0, to = r.cum[#r.cum], layer = 0 } }, stops = {}, ways = r.ways, len = r.cum[#r.cum],
				rank = r.like.rank, joins = {}, closed = true, w = set.Width, one = true, group = "street", what = what, set = set,
				name = r.name,
				class = r.like.class, speed = r.like.speed, ring = r,
			}
			r.road = R
			CityNodes.marks(C, R)
			table.insert(C.roads, R)
		end
	end
	for i, R in C.roads do
		R.order = i
	end
	table.sort(C.roads, function(a: any, b: any): boolean
		if a.rank ~= b.rank then
			return a.rank > b.rank
		elseif math.abs(a.w - b.w) > 1e-6 then
			return a.w > b.w
		elseif math.abs(a.len - b.len) > 1e-6 then
			return a.len > b.len
		end
		return a.order < b.order
	end)
end

CityNodes.places, CityNodes.fits, CityNodes.pairsAt = places, fits, pairsAt

return CityNodes
