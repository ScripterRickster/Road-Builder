--[[
	CityJoins: Where a city's roads meet (see CityRoads, CityNodes), from which arms run on into which (joints); a ramp set beside its motorway
	(ramps); all of it cut at the square's edge (cut); the points each road is laid through (points); streets side by side kept clear of one
	another (apart); where one goes over another (crossings), and how high that lifts what's joined to it (heights).
]]

local CityLines = require(script.Parent.CityLines)
local CityNodes = require(script.Parent.CityNodes)
local CityTags = require(script.Parent.CityTags)

local far, mix, way, dot, between, rightOf, off = CityLines.far, CityLines.mix, CityLines.way, CityLines.dot, CityLines.between, CityLines.rightOf,
	CityLines.off
local cross = CityLines.cross
local along, at, wayAt, project, stretch, meet, curve, fit = CityLines.along, CityLines.at, CityLines.wayAt, CityLines.project, CityLines.stretch,
	CityLines.meet, CityLines.curve, CityLines.fit

local CityJoins: any = {}

-- one road over another: how high (studs: 17 to drive under, the slab, a deck), and how steep it gets there
local OVER, SLOPE = 20, 0.08
-- how much of a motorway each lane of a ramp needs to open in (studs)
local OPENS = 140
-- how far streets side by side may be moved to be clear of one another, and the least a lane may be narrowed to (studs)
local MOVED = 14
-- a road that joins nothing is left out under this length; and how much of the road beyond a change is taken to the other side of it, for the
-- change to lie on a straight (studs)
local ALONE, BEYOND = 60, 45

local function joint(C: any, kind: string, n: any, major: any, minor: any, s: number?, t: number?, more: any?)
	local J = { kind = kind, n = n, p = { n[1], n[2] }, major = major, minor = minor, s = s, t = t }
	for k, v in more or {} do
		J[k] = v
	end
	table.insert(C.joints, J)
	table.insert(minor.joins, J)
	if major and major.joins and major ~= minor then
		table.insert(major.joins, J)
	end
	return J
end

-- 11: where roads meet, from which arms run on into which.
local function joints(C: any)
	local roadAt = {}
	for _, R in C.roads do
		for i, stop in R.stops do
			local n = stop.n
			roadAt[n] = roadAt[n] or {}
			table.insert(roadAt[n], { R = R, s = stop.s, ends = if R.closed then nil elseif i == 1 then 1 elseif i == #R.stops then 2 else nil })
		end
	end
	for i, n in CityNodes.places(C) do
		if i % 40 == 0 then
			C.breathe()
		end
		local on = roadAt[n] or {}
		if n.ringOf then
			local r = n.ringOf
			for _, x in on do
				joint(C, if r.round then "ring" else "end", n, if r.round then r else r.road, x.R,
					if r.round then nil else (project(r.pts, r.cum, n)), x.s, { ends = x.ends })
			end
			continue
		end
		-- (the one running through is the first of the pairs')
		local first = n.pairs and n.pairs[1]
		local through, major = {}, nil
		for _, x in on do
			if not x.ends then
				table.insert(through, x)
			end
		end
		if first and #n.arms >= 3 then
			local e = n.arms[first[1]].e
			for _, x in through do
				major = major or (if x.R == e.road then x else nil)
			end
			major = major or through[1]
		end
		if #n.arms >= 3 and not major then
			for _, x in on do
				if x.ends then
					table.insert(C.left, {
						why = "no street here runs on for it to join", name = x.R.name or "", at = { n[1], n[2] }, ways = x.R.ways, bad = true,
					})
				end
			end
		end
		for _, x in on do
			if #n.arms == 2 and x.ends and #on == 2 then
				-- (a ramp at the very end of a motorway: that goes on, but the map given doesn't)
				local one, two = on[1].R.group, on[2].R.group
				local M = if one == "motorway" and two == "ramp" then 1 elseif two == "motorway" and one == "ramp" then 2 else nil
				if x ~= on[1] then
					continue
				elseif M then
					joint(C, "ramp", n, on[M].R, on[3 - M].R, on[M].s, on[3 - M].s, { ends = on[3 - M].ends })
				else
					joint(C, "link", n, on[1].R, on[2].R, on[1].s, on[2].s, { ends = on[2].ends, majorEnds = on[1].ends })
				end
			elseif #n.arms == 1 then
				joint(C, if n.box then "box" else "free", n, nil, x.R, nil, x.s, { ends = x.ends })
			elseif major and x ~= major and not (x.R == major.R and not x.ends) then
				local ramp = x.ends and x.R.group == "ramp" and major.R.group == "motorway"
				joint(C, if ramp then "ramp" elseif x.ends then "end" else "cross", n, major.R, x.R, major.s, x.s, { ends = x.ends })
			end
		end
	end
end

-- Road R's line from one end on (ends: 1 its start, 2 its finish) made to begin with `pts` in place of its first s studs.
local function begin(R: any, ends: number, s: number, pts: { any })
	local line = if ends == 1 then R.line else CityLines.backward(R.line)
	local cum = along(line)
	local total = cum[#cum]
	local rest = stretch(line, cum, s, total)
	local out = table.clone(pts)
	table.move(rest, 1, #rest, #out + 1, out)
	local was = R.len
	R.line = if ends == 1 then out else CityLines.backward(out)
	R.len = CityLines.length(out)
	local by = R.len - was
	for _, span in if ends == 1 then R.spans else {} do
		span.from, span.to = math.max(span.from + by, 0), math.max(span.to + by, 0)
	end
	for _, J in R.joins do
		if ends == 1 then
			if J.major == R then
				J.s = math.max(J.s + by, 0)
			else
				J.t = math.max(J.t + by, 0)
			end
		elseif J.minor == R and J.ends == 2 then
			J.t = R.len
		end
	end
end

-- 12: a ramp begins beside the motorway's edge, where it has room for its lanes to open; at a street it ends square, by its edge.
local function ramps(C: any)
	for _, J in C.joints do
		local r, M = J.minor, J.major
		if r.group ~= "ramp" or not J.ends then
			continue
		end
		if J.kind == "box" then
			local k = #r.line
			local p = r.line[if J.ends == 1 then 1 else k]
			local d = if J.ends == 1 then way(r.line[1], r.line[2]) else way(r.line[k - 1], r.line[k])
			for _, R in C.roads do
				if R.group == "motorway" then
					local cum = along(R.line)
					local s, D = project(R.line, cum, p)
					if D < R.w / 2 + 24 and dot(wayAt(R.line, cum, s), d) > 0.9 then
						J.kind, J.major, J.s, M = "ramp", R, s, R
						table.insert(R.joins, J)
						break
					end
				end
			end
		end
		local line = if J.ends == 1 then r.line else CityLines.backward(r.line)
		local cum = along(line)
		local total = cum[#cum]
		if J.kind == "ramp" then
			local lanes = r.set.LanesPerDirection or 1
			local mc = along(M.line)
			local clear, s, where = M.w / 2 + r.w / 2, 0, 0
			while s < 0.7 * total do
				local D
				where, D = project(M.line, mc, at(line, cum, s))
				if D >= clear and (if J.ends == 1 then where else mc[#mc] - where) >= OPENS * lanes then
					break
				end
				s += 3
			end
			begin(r, J.ends, s, {})
			J.p, J.s, J.room = at(line, cum, s), where, if J.ends == 1 then where else mc[#mc] - where
		elseif J.kind == "end" then
			local mc = along(M.line)
			local s = 0
			while s < total / 2 and select(2, project(M.line, mc, at(line, cum, s))) < M.w / 2 + 40 do
				s += 3
			end
			local q = at(line, cum, s)
			local where = project(M.line, mc, q)
			local foot = at(M.line, mc, where)
			local p = off(foot, way(foot, q), M.w / 2 - 1)
			begin(r, J.ends, s, { p })
			J.p, J.s, J.square = p, where, true
		end
	end
end

-- Cut at the square's edge, now that all is worked out: each road from where it comes in to where it goes out, and as far past its last
-- intersection as that needs. What's left of roads and joints outside goes.
local function cut(C: any)
	local half = C.half
	local function inside(p: any): boolean
		return math.abs(p[1]) <= half and math.abs(p[2]) <= half
	end
	for _, r in C.rings do
		r.gone = not (math.abs(r.c[1]) <= half and math.abs(r.c[2]) <= half)
	end
	for _, R in C.roads do
		C.breathe()
		local cum = along(R.line)
		local total = cum[#cum]
		if R.ring then
			R.gone, R.from, R.to = R.ring.gone, 0, total
			continue
		end
		local from, to = nil, nil
		local n = math.max(1, math.ceil(total / 10))
		for k = 0, n do
			local s = total * k / n
			if inside(at(R.line, cum, s)) then
				from, to = from or s, s
			end
		end
		if not from then
			R.gone = true
			continue
		end
		from = if from < 10 then 0 else from
		to = if (to :: number) > total - 10 then total else to
		for _, J in R.joins do
			if inside(J.p) and (J.kind == "end" or J.kind == "cross" or J.kind == "ring" or J.kind == "ramp") then
				local s = if J.major == R then J.s else J.t
				-- (past the corner, the crosswalk and the stop line)
				local need = if J.kind == "ramp" then OPENS + 10 elseif J.major == R then math.max(J.minor.w + 8, J.minor.w / 2 + 52) elseif J.kind == "ring" then 60
					else J.major.w / 2 + 40
				from, to = math.min(from, math.max(s - need, 0)), math.max(to, math.min(s + need, total))
			end
		end
		if R.closed and (from > 0 or to < total) then
			-- (a loop part of which is outside: a road from where it comes in)
			R.closed = nil
		end
		R.from, R.to = from, to
	end
	-- (a ramp the edge cuts while it runs beside its motorway joins it there, the motorway going on as far as its lanes need)
	for _, J in C.joints do
		local R, M = J.minor, J.major
		if J.kind ~= "ramp" or inside(J.p) or R.gone or M.gone then
			continue
		end
		local cum, mc = along(R.line), along(M.line)
		local s = if J.ends == 1 then R.from else R.to
		local where, D = project(M.line, mc, at(R.line, cum, s))
		if D <= M.w / 2 + 24 and dot(wayAt(M.line, mc, where), wayAt(R.line, cum, s)) > 0.9 then
			J.p, J.s, J.t = at(R.line, cum, s), where, s
			local need = OPENS * (R.set.LanesPerDirection or 1) + 10
			M.from = math.min(M.from, math.max(where - (if J.ends == 1 then need else 20), 0))
			M.to = math.max(M.to, math.min(where + (if J.ends == 1 then 20 else need), mc[#mc]))
		end
	end
	local kept = {}
	for _, J in C.joints do
		local m, M = J.minor, J.major
		local t = J.t
		local fine = not m.gone and (not t or (t >= m.from - 1 and t <= m.to + 1))
		if fine and M then
			fine = not M.gone and (not J.s or not M.from or (J.s >= M.from - 1 and J.s <= M.to + 1))
		end
		if fine then
			table.insert(kept, J)
		end
	end
	C.joints = kept
	local roads = {}
	for _, R in C.roads do
		R.joins = {}
		if not R.gone then
			if R.from > 0 or R.to < R.len - 0.01 then
				local cum = along(R.line)
				R.line = stretch(R.line, cum, R.from, math.min(R.to, cum[#cum]))
				for _, span in R.spans do
					span.from -= R.from
					span.to -= R.from
				end
				R.len = R.to - R.from
			end
			table.insert(roads, R)
		end
	end
	for _, J in kept do
		if J.t then
			J.t -= J.minor.from
			table.insert(J.minor.joins, J)
		end
		if J.major and J.s and J.major.from then
			J.s -= J.major.from
			table.insert(J.major.joins, J)
		elseif J.major and J.major.from == nil then
			J.major.arms = J.major.arms or {}
			table.insert(J.major.arms, J)
		end
	end
	-- (a bit of road the edge left, too short for what it meets)
	C.roads = {}
	for _, R in roads do
		local meets, wide = 0, 0
		for _, J in R.joins do
			if J.kind ~= "box" and J.kind ~= "free" then
				meets += 1
				wide = math.max(wide, if J.minor == R and J.major and J.major.w and not J.major.c then J.major.w else 0)
			end
		end
		if (R.len < wide / 2 + C.walk + 14 and meets <= 1) or (meets == 0 and R.len < ALONE) then
			R.gone = true
			if meets == 0 then
				table.insert(C.left, { why = "a short bit that joins nothing", name = R.name or "", at = R.line[1], ways = R.ways })
			end
		else
			table.insert(C.roads, R)
		end
	end
	local still = {}
	for _, J in C.joints do
		if not J.minor.gone and not (J.major and J.major.gone) then
			table.insert(still, J)
		end
	end
	C.joints = still
	for _, R in C.roads do
		local list = {}
		for _, J in R.joins do
			if not J.minor.gone and not (J.major and J.major.gone) then
				table.insert(list, J)
			end
		end
		R.joins = list
	end
end

-- How far what road R has beside it on `side` (1: its right, -1) reaches out: its sidewalk, or an aisle's stalls (see CityStreets).
local function walkOf(C: any, R: any, side: number): number
	if R.group == "aisle" then
		return if R.set[if side > 0 then "RightParking" else "LeftParking"] then R.what.bay or 0 else 0
	end
	local on = R.set[if side > 0 then "RightSidewalk" else "LeftSidewalk"]
	if on == nil then
		on = C.base[if side > 0 then "RightSidewalk" else "LeftSidewalk"]
	end
	return if on then R.set.SidewalkWidth or C.walk else 0
end

-- Nothing beside road R there.
local function without(R: any, side: number)
	R.set[(if side > 0 then "Right" else "Left") .. (if R.group == "aisle" then "Parking" else "Sidewalk")] = false
end

-- The curve through road R's points: where it runs (curve), how far along it each place on that lies (cum), and which way it runs there (dirs).
local function bend(R: any)
	R.curve = if R.set.Smooth == false then CityLines.sampled(R.points, R.closed) else curve(R.points, R.closed)
	R.cum = along(R.curve)
	local n = #R.curve
	R.dirs = table.create(n)
	for k, _ in R.curve do
		R.dirs[k] = way(R.curve[math.max(k - 1, 1)], R.curve[math.min(k + 1, n)])
	end
end
local function lay(C: any, R: any)
	local right, left = R.w / 2 + walkOf(C, R, 1), R.w / 2 + walkOf(C, R, -1)
	R.points = fit(R.line, math.max(right, left), R.closed, false, C.breathe)
	bend(R)
	-- (in a bend so tight that its inner edge comes back on itself: laid closer to the arc it's meant to turn in, if that helps)
	local function folded(): number
		local n = 0
		for side, reach in { right, [-1] = left } do
			local from, to = CityLines.folds(R.curve, R.cum, side, reach + 1)
			n += if from then (to :: number) - from + 1 else 0
		end
		return n
	end
	local was = if R.group ~= "ramp" then folded() else 0
	if was > 0 then
		local points = R.points
		R.points = fit(R.line, math.max(right, left), R.closed, true, C.breathe)
		bend(R)
		if folded() >= was then
			R.points = points
			bend(R)
		end
	end
	C.breathe()
end

-- Jogs no road can follow taken out of the lines (CityLines.eased), and what ends on such a line brought to where it is now.
local function ease(C: any)
	for _, R in C.roads do
		local line, any = R.line, false
		C.breathe()
		if not R.closed and R.group ~= "motorway" and R.group ~= "ramp" then
			line, any = CityLines.eased(R.line, R.w)
		end
		if any then
			local len = CityLines.length(line)
			for _, span in R.spans do
				span.from, span.to = span.from * len / R.len, span.to * len / R.len
			end
			R.line, R.len, R.eased = line, len, true
		end
	end
	for _, J in C.joints do
		local m, M = J.minor, J.major
		if (J.kind == "end" or J.kind == "cross") and M.eased and m ~= M then
			local cum = along(M.line)
			local p = at(M.line, cum, (project(M.line, cum, J.p)))
			if far(p, J.p) > 1 then
				J.p = { p[1], p[2] }
				if J.kind == "end" and J.ends then
					m.line[if J.ends == 1 then 1 else #m.line] = J.p
					m.len = CityLines.length(m.line)
				end
			end
		end
	end
end

-- Two roads end to end where the line bends: the change is moved on past the bend, so one of them has all of it.
local function relink(C: any)
	for _, J in C.joints do
		if J.kind ~= "link" or J.major == J.minor then
			continue
		end
		C.breathe()
		local function outward(R: any, ends: number): { any }
			return if ends == 1 then R.line else CityLines.backward(R.line)
		end
		local la, lb = outward(J.major, J.majorEnds), outward(J.minor, J.ends)
		local ca, cb = along(la), along(lb)
		if between(way(at(la, ca, 20), la[1]), way(lb[1], at(lb, cb, 20))) < 12 then
			continue
		end
		-- (from: the one that gives its first stretch; not one others meet there)
		local function gives(R: any, cum: { number }): boolean
			for _, K in R.joins do
				if K ~= J and K.kind ~= "box" and K.kind ~= "free" and far(K.p, J.p) < BEYOND + 30 then
					return false
				end
			end
			return cum[#cum] > 2 * BEYOND + 20
		end
		local from, to, ends, others, lf, cf, lt = J.minor, J.major, J.ends, J.majorEnds, lb, cb, la
		if not gives(from, cf) then
			from, to, ends, others, lf, cf, lt = J.major, J.minor, J.majorEnds, J.ends, la, ca, lb
			if not gives(from, cf) then
				continue
			end
		end
		local longer = CityLines.backward(stretch(lf, cf, 0, BEYOND))
		for i = 2, #lt do
			table.insert(longer, lt[i])
		end
		local shorter = stretch(lf, cf, BEYOND, cf[#cf])
		to.line = if others == 1 then longer else CityLines.backward(longer)
		from.line = if ends == 1 then shorter else CityLines.backward(shorter)
		to.len, from.len = CityLines.length(longer), CityLines.length(shorter)
		J.p = { shorter[1][1], shorter[1][2] }
	end
end

-- Whether end `ends` of road M is nobody's: nothing it joins, nothing that carries on from it.
local function freeEnd(M: any, ends: number): boolean
	for _, K in M.joins do
		if (K.minor == M and K.ends == ends and K.kind ~= "box" and K.kind ~= "free") or (K.major == M and K.majorEnds == ends) then
			return false
		end
	end
	return true
end
-- Road R's line carried on past its end by `by` studs.
local function onward(R: any, ends: number, by: number)
	local line = R.line
	local n = #line
	if ends == 1 then
		line[1] = off(line[1], way(line[2], line[1]), by)
	else
		line[n] = off(line[n], way(line[n - 1], line[n]), by)
	end
	R.len += by
end

-- Road m, ending on M at its end `ends`, runs straight into it as far as the plugin has it do so (Approaches): a bend right by it moved out to there.
local function straight(m: any, M: any, ends: number)
	local line = if ends == 1 then m.line else CityLines.backward(m.line)
	local cum, mc = along(line), along(M.line)
	local total = cum[#cum]
	local there = wayAt(M.line, mc, (project(M.line, mc, line[1])))
	local function angle(d: any): number
		local a = between(d, there)
		return math.min(a, 180 - a)
	end
	local room = M.w / 2 + m.w / 2 / math.max(math.tan(math.rad(angle(way(line[1], line[2])))), 0.47) + 28
	if total < room + 12 then
		return
	end
	local d = way(line[1], at(line, cum, room))
	local worst = 0
	for k = 1, 9 do
		local p = at(line, cum, room * k / 10)
		worst = math.max(worst, math.abs(dot({ p[1] - line[1][1], p[2] - line[1][2] }, rightOf(d))))
	end
	if worst > 0.3 * m.w and angle(d) >= 28 then
		local out = stretch(line, cum, room, total)
		table.insert(out, 1, line[1])
		m.line = if ends == 1 then out else CityLines.backward(out)
		m.len = CityLines.length(out)
	end
end

-- Road R isn't built after all: why, and where. What ended on it ends there; what it joined is as if it weren't there.
function CityJoins.leave(C: any, R: any, why: string, p: any)
	R.gone = true
	table.insert(C.left, { why = why, name = R.name or "", at = p, ways = R.ways, bad = true })
	local at_ = table.find(C.roads, R)
	if at_ then
		table.remove(C.roads, at_)
	end
	for i = #C.joints, 1, -1 do
		local J = C.joints[i]
		if J.minor == R then
			table.remove(C.joints, i)
			local k = if J.major and J.major.joins then table.find(J.major.joins, J) else nil
			if k then
				table.remove(J.major.joins, k)
			end
		elseif J.major == R then
			J.kind, J.major, J.s = "free", nil, nil
			if not J.ends then
				table.remove(C.joints, i)
				table.remove(J.minor.joins, table.find(J.minor.joins, J) or #J.minor.joins + 1)
			end
		end
	end
end

-- 13: the points each road is laid through. One that ends on another goes on a little past its middle line, as then the plugin sees them cross
-- there (Junctions) and asks for less room; and the other goes on far enough past it both ways, or they'd be two that end at one place.
local PAST = 1.5
local function points(C: any)
	for _, J in C.joints do
		local m, M = J.minor, J.major
		if J.kind ~= "end" or m == M or not J.ends then
			continue
		end
		C.breathe()
		if not J.square then
			straight(m, M, J.ends)
			onward(m, J.ends, PAST)
		end
		if M.closed then
			continue
		end
		local n = #m.line
		local d = if J.ends == 1 then way(m.line[1], m.line[2]) else way(m.line[n - 1], m.line[n])
		local cum = along(M.line)
		local s = project(M.line, cum, J.p)
		local there = wayAt(M.line, cum, s)
		local sin = math.max(math.abs(cross(d, there)), 0.4)
		for ends, have in { s, cum[#cum] - s } do
			-- (m's side toward that end of M, and its stalls there)
			local side = if dot(rightOf(d), there) * (if ends == 1 then -1 else 1) > 0 then 1 else -1
			local bay = if m.group == "aisle" then walkOf(C, m, side) else 0
			local need = (m.w / 2 + bay) / sin + 8
			if have >= need then
				continue
			elseif freeEnd(M, ends) then
				onward(M, ends, need - have)
			elseif bay > 0 then
				without(m, side)
			end
		end
	end
	for _, R in C.roads do
		lay(C, R)
		C.breathe()
	end
end

-- Whether roads A and B meet near p: what's side by side there does so for an intersection.
local function meeting(A: any, B: any, p: any, reach: number): boolean
	for _, J in A.joins do
		if far(J.p, p) < reach then
			if J.minor == B or J.major == B then
				return true
			end
			for _, K in B.joins do
				if K.n == J.n or (K.major and K.major == J.major and far(K.p, p) < reach) then
					return true
				end
			end
		end
	end
	return false
end

-- Streets side by side too near for their widths: no sidewalks between them, then the lesser moved off the other, away from its joints.
local function apart(C: any)
	for round = 1, 3 do
		local G = CityLines.grid(40)
		local widest = 0
		for _, R in C.roads do
			widest = math.max(widest, R.w / 2 + math.max(walkOf(C, R, 1), walkOf(C, R, -1)))
			for k, p in R.curve do
				G.put(p, { R = R, k = k })
			end
		end
		local found, order = {}, {}
		for i, R in C.roads do
			R.rankIn = i
		end
		for _, R in C.roads do
			for k, p in R.curve do
				if k % 12 == 0 then
					C.breathe()
				end
				local d = R.dirs[k]
				local most = math.max(walkOf(C, R, 1), walkOf(C, R, -1))
				G.near(p, R.w / 2 + widest + most + 4, function(v: any, D: number)
					local O = v.R
					if O == R or O.rankIn > R.rankIn or O.group == "ramp" or R.group == "ramp" then
						return
					end
					local e = O.dirs[v.k]
					if D > (R.w + O.w) / 2 + most + math.max(walkOf(C, O, 1), walkOf(C, O, -1)) + 1 or math.abs(dot(d, e)) < 0.85 then
						return
					end
					local q = O.curve[v.k]
					local mine = if dot({ q[1] - p[1], q[2] - p[2] }, rightOf(d)) > 0 then 1 else -1
					local its = if dot({ p[1] - q[1], p[2] - q[2] }, rightOf(e)) > 0 then 1 else -1
					local lacks = (R.w + O.w) / 2 + walkOf(C, R, mine) + walkOf(C, O, its) + 1 - D
					if lacks <= 0.5 or meeting(R, O, p, (R.w + O.w) / 2 * 1.45 + 34) then
						return
					end
					local key = R.rankIn .. "|" .. O.rankIn
					local F = found[key]
					if not F then
						-- (lo, hi: from where to where along R as it's now, which is laid anew where it's moved off another first)
						F = { R = R, O = O, mine = mine, its = its, lacks = 0, spots = {}, at = p, lo = math.huge, hi = 0 }
						found[key] = F
						table.insert(order, F)
					end
					F.lacks = math.max(F.lacks, lacks)
					F.lo, F.hi = math.min(F.lo, R.cum[k]), math.max(F.hi, R.cum[k])
					F.spots[k] = math.max(F.spots[k] or 0, lacks)
				end)
			end
			C.breathe()
		end
		if #order == 0 then
			break
		end
		for _, F in order do
			local R, O = F.R, F.O
			local n = 0
			for _ in F.spots do
				n += 1
			end
			if n < 3 or R.gone or O.gone then
				continue
			end
			local w1, w2 = walkOf(C, R, F.mine), walkOf(C, O, F.its)
			if w1 + w2 > 0 and round == 1 then
				-- (between them there's no room to walk, or to park: that goes from the lesser one's side, and the other's where it has to)
				if w1 > 0 then
					without(R, F.mine)
				end
				if F.lacks > w1 + 0.5 and w2 > 0 then
					without(O, F.its)
				end
			elseif round < 3 and F.lacks <= MOVED and R.len > 60 then
				-- (moved where they're too near, less and less to either side of that; not where it meets others)
				local cum, line = along(R.line), {}
				local lo, hi = F.lo, F.hi
				local count = math.max(2, math.ceil(R.len / 20))
				for i = 0, count do
					local s = R.len * i / count
					local by = F.lacks * math.clamp(1 - math.max(lo - s, s - hi, 0) / 60, 0, 1)
					for _, J in R.joins do
						local at_ = if J.minor == R then J.t else J.s
						if at_ and J.kind ~= "box" and J.kind ~= "free" then
							by *= math.clamp((math.abs(s - at_) - 10) / 60, 0, 1)
						end
					end
					table.insert(line, off(at(R.line, cum, s), rightOf(wayAt(R.line, cum, s)), -F.mine * by))
				end
				R.line = line
				lay(C, R)
				C.moved += 1
			elseif round == 3 then
				-- (never one on the other: narrower, as far as its lanes let it be, or left out)
				local lanes = (R.set.LanesPerDirection or 1) * (if R.one then 1 else 2)
				if R.w - 2 * F.lacks >= 10 * lanes and R.group ~= "aisle" then
					R.w -= 2 * F.lacks
					R.set.Width = R.w
					lay(C, R)
				else
					CityJoins.leave(C, R, string.format("too close to %s: there's no room for both", if O.name then O.name else "the street beside it"), F.at)
				end
			end
		end
	end
end

-- Whether aisle R has no room for its stalls on `side`: it folds over itself there, or lies side by side with a part of itself that far off.
local function cramped(C: any, R: any, side: number): boolean
	local reach = R.w / 2 + (R.what.bay or 0)
	if CityLines.folds(R.curve, R.cum, side, reach) then
		return true
	end
	local total, n = R.cum[#R.cum], #R.curve
	for i = 1, n, 2 do
		local p, d = R.curve[i], R.dirs[i]
		for j = i + 2, n, 2 do
			local apart_ = R.cum[j] - R.cum[i]
			if R.closed then
				apart_ = math.min(apart_, total - apart_)
			end
			local q = R.curve[j]
			local D = far(p, q)
			if apart_ > 1.5 * reach and D < 2 * reach and D < 0.75 * apart_ then
				local e = R.dirs[j]
				local mine = if dot({ q[1] - p[1], q[2] - p[2] }, rightOf(d)) > 0 then 1 else -1
				local its = if dot({ p[1] - q[1], p[2] - q[2] }, rightOf(e)) > 0 then 1 else -1
				local need = R.w + walkOf(C, R, mine) + walkOf(C, R, its) - 1
				if D < need and (mine == side or its == side) then
					return true
				end
			end
		end
	end
	return false
end

-- An aisle as wide as it is with the stalls there's room for; with some on one side alone, its middle lies that much further over there.
local function stalls(C: any)
	for _, R in C.roads do
		if R.group ~= "aisle" then
			continue
		end
		C.breathe()
		if (R.what.bay or 0) > 0 then
			-- (one shorter than it's wide has nobody parking along it)
			local free, wide = R.len, 0
			for _, J in R.joins do
				if J.minor == R and J.major and J.major.w then
					wide = math.max(wide, J.major.w)
				end
			end
			free -= wide / 2
			for _, side in { 1, -1 } do
				if walkOf(C, R, side) > 0 and (free < R.w + 2 * R.what.bay or cramped(C, R, side)) then
					without(R, side)
					lay(C, R)
				end
			end
		end
		R.what = table.clone(R.what)
		R.what.set, R.what.from = R.set, table.clone(R.what.from)
		CityTags.fit(R.what, C.how)
		R.w = R.set.Width
		local left, right = R.set.LeftParking == true, R.set.RightParking == true
		if left ~= right and (R.what.bay or 0) > 0 then
			local cum, line = along(R.line), {}
			for i, p in R.line do
				line[i] = off(p, rightOf(wayAt(R.line, cum, cum[i])), (if right then 1 else -1) * R.what.bay / 2)
			end
			local was = R.line
			R.line = line
			lay(C, R)
			if CityLines.folds(R.curve, R.cum, 1, R.w / 2) or CityLines.folds(R.curve, R.cum, -1, R.w / 2) then
				-- (over there it turns too tightly for them)
				without(R, 1)
				without(R, -1)
				CityTags.fit(R.what, C.how)
				R.line, R.w = was, R.set.Width
				lay(C, R)
			end
			-- (where it ends on others went over there with it)
			for _, J in R.joins do
				local M = J.major
				if J.minor == R and J.kind == "end" and J.ends and M ~= R and M.curve then
					local p = at(M.curve, M.cum, (project(M.curve, M.cum, R.curve[if J.ends == 1 then 1 else #R.curve])))
					J.p = { p[1], p[2] }
				end
			end
		end
	end

	-- (where an aisle carries on from a narrower road it's as wide as with its stalls only from where that's clear of the other roads: till there
	-- it's the narrower one's)
	local G, widest = CityLines.grid(40), 0
	for _, R in C.roads do
		widest = math.max(widest, R.w)
		for _, p in R.curve do
			G.put(p, R)
		end
		C.breathe()
	end
	for _, J in C.joints do
		for _, x in if J.kind == "link" and J.major ~= J.minor then { { J.minor, J.ends, J.major, J.majorEnds }, { J.major, J.majorEnds, J.minor, J.ends } } else {} do
			local R, ends, O, others = x[1], x[2], x[3], x[4]
			if R.group ~= "aisle" or R.w < O.w + 8 then
				continue
			end
			C.breathe()
			local line = if ends == 1 then R.line else CityLines.backward(R.line)
			local cum = along(line)
			local total = cum[#cum]
			local function free(s: number): boolean
				local p, side = at(line, cum, s), rightOf(wayAt(line, cum, s))
				local clear = true
				for k = -2, 2 do
					G.near(off(p, side, k * R.w / 4), widest / 2 + 8, function(X: any, D: number)
						clear = clear and (X == R or X == O or D >= X.w / 2 + 8)
					end)
				end
				return clear
			end
			-- (as far as nothing else meets it)
			local most = total - 60
			for _, K in R.joins do
				if K ~= J and K.kind ~= "box" and K.kind ~= "free" then
					most = math.min(most, (project(line, cum, K.p)) - (if K.major == R then K.minor.w / 2 + 10 else 60))
				end
			end
			local s = 0
			while s < most and not free(s) do
				s += 4
			end
			if s >= most and not free(s) then
				without(R, 1)
				without(R, -1)
				CityTags.fit(R.what, C.how)
				R.w = R.set.Width
				lay(C, R)
			elseif s > 0 then
				local longer = CityLines.backward(stretch(line, cum, 0, s))
				local its = if others == 1 then O.line else CityLines.backward(O.line)
				for i = 2, #its do
					table.insert(longer, its[i])
				end
				local shorter = stretch(line, cum, s, total)
				O.line = if others == 1 then longer else CityLines.backward(longer)
				R.line = if ends == 1 then shorter else CityLines.backward(shorter)
				O.len, R.len = CityLines.length(longer), CityLines.length(shorter)
				J.p = { shorter[1][1], shorter[1][2] }
				lay(C, O)
				lay(C, R)
			end
		end
	end
end

-- 16: every place two roads' middle lines cross: C.over (one over the other), C.stray (level, and no joint there).
local function crossings(C: any)
	local G = CityLines.grid(24)
	for i, R in C.roads do
		R.rankIn = i
		for k = 1, #R.curve - 1 do
			G.put(mix(R.curve[k], R.curve[k + 1], 0.5), { R = R, k = k })
		end
		C.breathe()
	end
	local function layerAt(R: any, p: any): number
		local cum = along(R.line)
		local s = project(R.line, cum, p)
		for _, span in R.spans do
			if s >= span.from - 1 and s <= span.to + 1 and span.layer ~= 0 then
				return span.layer
			end
		end
		return 0
	end
	C.over, C.stray = {}, {}
	for _, R in C.roads do
		for k = 1, #R.curve - 1 do
			local a, b = R.curve[k], R.curve[k + 1]
			if k % 40 == 0 then
				C.breathe()
			end
			G.near(mix(a, b, 0.5), 9, function(v: any)
				local O = v.R
				if O.rankIn <= R.rankIn then
					return
				end
				local t = meet(a, b, O.curve[v.k], O.curve[v.k + 1])
				if not t then
					return
				end
				local p = mix(a, b, t)
				for _, list in { C.over, C.stray } do
					for _, x in list do
						if x.a == R and x.b == O and far(x.p, p) < 6 then
							return
						end
					end
				end
				local angle = between(way(a, b), way(O.curve[v.k], O.curve[v.k + 1]))
				local x = { a = R, b = O, p = p, angle = math.min(angle, 180 - angle), la = layerAt(R, p), lb = layerAt(O, p) }
				if meeting(R, O, p, 60 + (R.w + O.w) / 2) then
					return
				end
				table.insert(if x.la ~= x.lb then C.over else C.stray, x)
			end)
		end
		C.breathe()
	end
end

-- 17: heights: the ground is flat (the map doesn't say); a road over another is lifted there, and it and all it's joined to go down from
-- there no steeper than SLOPE, a ring all level. As wide as another road's mouth is, one climbs evenly: with a bend in its height there, the other's
-- pavement, which lies in one plane, would be a step higher or lower than its own.
local function heights(C: any)
	local function spot(R: any, p: any): number
		local _, _, _, k = project(R.curve, R.cum, p)
		return if far(R.curve[k], p) < far(R.curve[k + 1], p) then k else k + 1
	end
	for _, R in C.roads do
		R.y = table.create(#R.curve, 0)
		R.ties = {}
	end
	if #C.over == 0 then
		return
	end
	local function tie(A: any, i: number, B: any, j: number)
		A.ties[i] = A.ties[i] or {}
		table.insert(A.ties[i], { B, j })
	end
	-- (each { R, a, b }: from its point a to its point b)
	local mouths: { any } = {}
	local function mouth(R: any, i: number, O: any, j: number)
		local u, v = math.min(i, #R.curve - 1), math.min(j, #O.curve - 1)
		local angle = between(way(R.curve[u], R.curve[u + 1]), way(O.curve[v], O.curve[v + 1]))
		local wide = (O.w / 2 + 14) / math.max(math.sin(math.rad(angle)), 0.5)
		local a, b = i, i
		while a > 1 and R.cum[i] - R.cum[a] < wide do
			a -= 1
		end
		while b < #R.curve and R.cum[b] - R.cum[i] < wide do
			b += 1
		end
		table.insert(mouths, { R, a, b })
	end
	for _, J in C.joints do
		if J.major and J.major.curve then
			local i, j = spot(J.major, J.p), spot(J.minor, J.p)
			tie(J.major, i, J.minor, j)
			tie(J.minor, j, J.major, i)
			mouth(J.major, i, J.minor, j)
			if not J.ends then
				mouth(J.minor, j, J.major, i)
			end
		end
	end
	for _, r in C.rings do
		for _, J in r.arms or {} do
			for _, K in r.arms do
				if K ~= J then
					tie(J.minor, spot(J.minor, J.p), K.minor, spot(K.minor, K.p))
				end
			end
		end
	end
	local todo: { any } = {}
	local function raise(R: any, k: number, h: number)
		if h > R.y[k] + 0.05 then
			R.y[k] = h
			table.insert(todo, { R, k })
		end
	end
	for _ = 1, 25 do
		for _, m in mouths do
			local R, a, b = m[1], m[2], m[3]
			local y0, y1, s0, s1 = R.y[a], R.y[b], R.cum[a], R.cum[b]
			for k = a + 1, b - 1 do
				raise(R, k, y0 + (y1 - y0) * (R.cum[k] - s0) / math.max(s1 - s0, 1e-6))
			end
		end
		for _, x in C.over do
			local up, low = if x.la > x.lb then x.a else x.b, if x.la > x.lb then x.b else x.a
			local i = spot(up, x.p)
			local h = low.y[spot(low, x.p)] + OVER
			local reach = (low.w / 2 + 6) / math.max(math.sin(math.rad(x.angle)), 0.3)
			for k = 1, #up.curve do
				if math.abs(up.cum[k] - up.cum[i]) <= reach then
					raise(up, k, h)
				end
			end
		end
		if #todo == 0 then
			break
		end
		local first = 1
		while todo[first] and first < 400000 do
			local R, k = todo[first][1], todo[first][2]
			first += 1
			local h, n = R.y[k], #R.curve
			local slope = if R.ring then 0 else SLOPE
			for _, m in { k - 1, k + 1 } do
				if R.closed then
					m = (m - 1) % n + 1
				end
				if m >= 1 and m <= n then
					raise(R, m, h - slope * far(R.curve[m], R.curve[k]))
				end
			end
			for _, t in R.ties[k] or {} do
				raise(t[1], t[2], h)
			end
		end
		table.clear(todo)
		C.breathe()
	end
end

CityJoins.lay, CityJoins.bend = lay, bend
CityJoins.steps = { joints = joints, ramps = ramps, cut = cut, ease = ease, relink = relink,
	points = points, apart = apart, stalls = stalls, crossings = crossings, heights = heights }
CityJoins.walkOf, CityJoins.OVER, CityJoins.SLOPE = walkOf, OVER, SLOPE

return CityJoins
