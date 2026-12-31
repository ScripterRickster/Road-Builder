--[[
	CityRoads: What's to be built of a place on the map: a CityData (its streets as they're drawn, in meters, see CitySource) made into a
	CityPlan (roads, rings and ramps as the plugin keeps them: points and settings, in studs), each step in a module of its own: the lines in
	pieces from place to place, rings, the halves of divided streets made one (CityStreets); places too close together made one, sharp arms
	swung round, which street runs on through each, and the roads that makes (CityNodes); where those meet, ramps, all of it cut at the square's
	edge, the points each road is laid through, streets side by side kept apart, and one lifted over another (CityJoins); what stands and lies
	along them (CityThings). Here: all of that in order (plan), what the plugin's own rules say of the intersections meant (check), and the plan
	as a table of plain values.

	What the tags mean comes from CityTags. Nothing of Studio's is used here, and the same map gives the same plan each time.
]]

local CityLines = require(script.Parent.CityLines)
local CityStreets = require(script.Parent.CityStreets)
local CityNodes = require(script.Parent.CityNodes)
local CityJoins = require(script.Parent.CityJoins)
local CityTags = require(script.Parent.CityTags)
local CityThings = require(script.Parent.CityThings)
local Config = require(script.Parent.Config)
local RoadContext = require(script.Parent.RoadContext)
local RoadJoins = require(script.Parent.RoadJoins)

local far, dot, between, rightOf = CityLines.far, CityLines.dot, CityLines.between, CityLines.rightOf
local along, at, wayAt, project, way = CityLines.along, CityLines.at, CityLines.wayAt, CityLines.project, CityLines.way

local CityRoads: any = {}

-- the least angle roads meet at, and how far a road may lie off its straight run into an intersection, as a share of its width (see Approaches)
local LEAST, STRAY = 25, 0.4
-- how much of a street a roundabout needs clear between its edge and the next intersection's: its crosswalk set back from it, and that one's (studs)
local MINI = 34

-- The outer radius a roundabout needs for the roads coming in to it (ways: { { the direction each goes away in, how wide it is } }): room between
-- each two for both their curb returns and 4 studs more, as Roundabouts' Ring.fit has it.
local function ringNeeds(ways: { any }, corner: number): number
	local list = {}
	for _, w in ways do
		table.insert(list, { math.atan2(w[1][2], w[1][1]), w[2] })
	end
	table.sort(list, function(a: any, b: any): boolean
		return a[1] < b[1]
	end)
	for R = 27, 400 do
		local fine = true
		for i, a in list do
			local b = list[i % #list + 1]
			if a[2] / 2 >= 0.95 * R then
				fine = false
			elseif #list > 1 then
				local gap = (b[1] - a[1]) % (2 * math.pi)
				gap = if gap < 1e-6 then 2 * math.pi else gap
				fine = fine and b[2] / 2 < 0.95 * R and (gap - math.asin(a[2] / 2 / R) - math.asin(b[2] / 2 / R)) * R >= 2 * corner + 4
			end
		end
		if fine then
			return R
		end
	end
	return 400
end

-- Why the plugin wouldn't join road m to road M, going away from p along m (sgn: 1 up along it, -1 down); nil: it would (Approaches: the angle of
-- its straight run in, and how far off that it lies).
-- more (optional): how much further back that run goes than it does by itself, for a crosswalk; most (optional): how far off it may lie, in place
-- of STRAY.
local function refused(m: any, M: any, p: any, sgn: number, more: number?, most: number?): (string?, number?)
	local total = m.cum[#m.cum]
	local s = project(m.curve, m.cum, p)
	-- (looked at close by alone)
	local _, _, _, here = project(M.curve, M.cum, p)
	local from, to = here - 40, here + 40
	while s >= 0 and s <= total and select(2, project(M.curve, M.cum, at(m.curve, m.cum, s), from, to)) < M.w / 2 do
		s += 2 * sgn
	end
	if s < 0 or s > total then
		return "inside", nil
	end
	local c = at(m.curve, m.cum, s)
	local there = wayAt(M.curve, M.cum, (project(M.curve, M.cum, c, from, to)))
	local function sharp(d: any): number
		local a = between(d, there)
		return math.min(a, 180 - a)
	end
	local room = math.min(m.w / 2 / math.max(math.tan(math.rad(sharp(wayAt(m.curve, m.cum, s)))), 0.47) + 26 + (more or 0),
		if sgn < 0 then s else total - s)
	if room < 6 then
		return nil, nil
	end
	local out = at(m.curve, m.cum, s + sgn * room)
	local d = way(out, c)
	for k = 1, 9 do
		local q = at(m.curve, m.cum, s + sgn * room * k / 10)
		if math.abs(dot({ q[1] - out[1], q[2] - out[2] }, rightOf(d))) > (most or STRAY) * m.w then
			return "bends", nil
		end
	end
	return if sharp(d) < LEAST then "sharp" else nil, sharp(d)
end

-- How else the end of joint J's minor road could be laid, one after another: fine(road, p) says whether one will do (road: it so, p: where it meets
-- the other then), and the first that does is taken. straight: with a longer run straight in, first; then bent to come in more squarely, from where
-- it's clear of the other. Whether any did.
local function turnedIn(C: any, J: any, straight: boolean, fine: (any, any) -> boolean): boolean
	local M, m = J.major, J.minor
	local line = if J.ends == 1 then m.line else CityLines.backward(m.line)
	local cum = along(line)
	local total = cum[#cum]
	-- (as far as nothing else meets it)
	local most = total - 20
	for _, K in m.joins do
		if K ~= J and K.kind ~= "box" and K.kind ~= "free" then
			most = math.min(most, (project(line, cum, K.p)) - (if K.major == m then K.minor.w / 2 + 20 else 30))
		end
	end
	local function take(new: { any }, p: any): boolean
		local set = table.clone(m.set)
		set.Smooth = nil
		local try: any = { line = if J.ends == 1 then new else CityLines.backward(new), w = m.w, set = set, group = m.group, what = m.what }
		CityJoins.lay(C, try)
		if not fine(try, p) then
			return false
		end
		m.line, m.len = try.line, CityLines.length(try.line)
		m.points, m.curve, m.cum, m.dirs, m.set = try.points, try.curve, try.cum, try.dirs, set
		m.what.set = set
		C.bent += 1
		return true
	end
	for _, s in if straight then { 45, 60, 75, 90, 110 } else {} do
		if s < most then
			local new = CityLines.stretch(line, cum, s, total)
			table.insert(new, 1, line[1])
			if take(new, J.p) then
				return true
			end
		end
	end
	local clear = (M.w + m.w) / 2
	for _, angle in { 60, 50, 42, 36 } do
		for s = 10, math.min(most, 170), if straight then 16 else 8 do
			C.breathe()
			local q = at(line, cum, s)
			local where, D = project(M.curve, M.cum, q)
			if D < clear + 3 then
				continue
			end
			local on = way(q, at(line, cum, math.max(s - 12, 0)))
			local hit = where + (if dot(on, wayAt(M.curve, M.cum, where)) >= 0 then 1 else -1) * D / math.tan(math.rad(angle))
			if not M.closed and (hit < m.w + 8 or hit > M.cum[#M.cum] - m.w - 8) then
				continue
			end
			local p = at(M.curve, M.cum, hit)
			local new = CityLines.stretch(line, cum, s, total)
			table.insert(new, 1, { p[1], p[2] })
			if take(new, p) then
				J.p, J.n = { p[1], p[2] }, { p[1], p[2], arms = {}, id = 0 }
				return true
			end
		end
	end
	return false
end

-- Joint J's minor road, which can't be joined to the other: stopped short of it, or left out. Never one on the other.
local function stopped(C: any, J: any, why: string)
	local M, m = J.major, J.minor
	local line = if J.ends == 1 then m.line else CityLines.backward(m.line)
	local cum = along(line)
	local total = cum[#cum]
	local most = total - 20
	for _, K in m.joins do
		if K ~= J and K.kind ~= "box" and K.kind ~= "free" then
			most = math.min(most, (project(line, cum, K.p)) - (if K.major == m then K.minor.w / 2 + 20 else 30))
		end
	end
	local function gap(s: number): number
		return (select(2, project(M.curve, M.cum, at(line, cum, s))))
	end
	local to = if M.name then M.name else "the street there"
	local s, clear = 0, (M.w + m.w) / 2 + 2 * C.walk + 4
	while s < most and math.min(gap(s), gap(s + 12), gap(s + 24)) < clear do
		s += 4
	end
	if s < most and total - s > 40 then
		table.insert(C.left, {
			why = string.format("stops short of %s: they'd meet %s", to, why), name = m.name or "", at = J.p, ways = m.ways, bad = true,
		})
		local rest = CityLines.stretch(line, cum, s, total)
		m.line, m.len = if J.ends == 1 then rest else CityLines.backward(rest), total - s
		CityJoins.lay(C, m)
		table.remove(M.joins, table.find(M.joins, J) or #M.joins + 1)
		J.kind, J.major, J.s, J.p, J.n = "free", nil, nil, { rest[1][1], rest[1][2] }, { rest[1][1], rest[1][2], arms = {}, id = 0 }
		C.short += 1
	else
		CityJoins.leave(C, m, string.format("runs into %s %s, with no room to bend it", to, why), J.p)
	end
end

-- Two that would meet at too sharp an angle, or with a bend right by it, for the plugin to join them: the lesser one's end bent to come in more
-- squarely; or, where there's no room for that, stopped short of it, or left out.
local function cure(C: any)
	for _, J in table.clone(C.joints) do
		C.breathe()
		local M, m = J.major, J.minor
		if J.kind ~= "end" or J.square or not J.ends or M == m or m.group == "ramp" or m.gone or M.gone then
			continue
		end
		local up = if J.ends == 1 then 1 else -1
		local why, sharp_ = refused(m, M, J.p, up)
		-- (one that only just meets it squarely enough is bent too, if that goes)
		if not why and (sharp_ or 90) >= LEAST + 5 then
			continue
		end
		local walk = if CityJoins.walkOf(C, M, 1) + CityJoins.walkOf(C, M, -1) > 0 then 14 else 0
		local done = turnedIn(C, J, false, function(try: any, p: any): boolean
			return not refused(try, M, p, up, walk)
		end)
		if not done and why then
			stopped(C, J, string.format("at too sharp an angle (%d degrees)", math.floor(sharp_ or 0)))
		end
	end
end

-- What still lies on another's pavement where the two don't meet: the lesser one without its stalls, else cut short of the other, else left out.
local function clear(C: any)
	for round = 1, 4 do
		local G, place_ = CityLines.grid(30), {}
		for i, R in C.roads do
			place_[R] = i
			for k, p in R.curve do
				G.put(p, { R = R, k = k })
			end
			C.breathe()
		end
		local found = {}
		for i, R in C.roads do
			local mine, order = {}, {}
			for k, p in R.curve do
				if k % 8 == 0 then
					C.breathe()
				end
				G.near(p, R.w / 2 + 60, function(v: any, D: number)
					local O = v.R
					if D > (R.w + O.w) / 2 * 0.95 or place_[O] >= i or R.group == "ramp" or O.group == "ramp" then
						return
					end
					-- (a road is as wide as it is to its sides, not on past its end)
					local q = O.curve[v.k]
					local to = { q[1] - p[1], q[2] - p[2] }
					for one, d in { [R] = R.dirs[k], [O] = O.dirs[v.k] } do
						local past = math.max(math.abs(dot(to, rightOf(d))) - one.w / 2 * 0.95, 0)
						if past * past + dot(to, d) ^ 2 > ((R.w + O.w - one.w) / 2 * 0.95) ^ 2 then
							return
						end
					end
					-- (over or under it: not in its way)
					for _, x in { R, O } do
						for _, span in x.spans do
							if span.layer ~= 0 then
								return
							end
						end
					end
					for _, J in R.joins do
						if far(J.p, p) < (R.w + O.w) / 2 * 1.6 + 24 then
							for _, K in O.joins do
								if K.n == J.n then
									return
								end
							end
						end
					end
					local F = mine[O]
					if not F then
						F = { R = R, O = O, n = 0, lo = math.huge, hi = 0, p = p }
						mine[O] = F
						table.insert(order, F)
					end
					F.n += 1
					F.lo, F.hi = math.min(F.lo, R.cum[k]), math.max(F.hi, R.cum[k])
				end)
			end
			for _, F in order do
				-- (two that cross squarely enough: the plugin has them meet there, whatever the map says)
				local crosses = false
				for k = 1, if F.n > 2 then #R.curve - 1 else 0 do
					C.breathe()
					for q = 1, if R.cum[k] > F.lo - 20 and R.cum[k] < F.hi + 20 then #F.O.curve - 1 else 0 do
						local a, b, c, d = R.curve[k], R.curve[k + 1], F.O.curve[q], F.O.curve[q + 1]
						if CityLines.meet(a, b, c, d) then
							local angle = between(way(a, b), way(c, d))
							crosses = crosses or math.min(angle, 180 - angle) >= LEAST + 3
						end
					end
				end
				if F.n > 2 and not crosses then
					table.insert(found, F)
				end
			end
			C.breathe()
		end
		if #found == 0 then
			break
		end
		local touched = {}
		for _, F in found do
			C.breathe()
			local R, O = F.R, F.O
			if touched[R] or touched[O] or R.gone or O.gone then
				continue
			end
			touched[R] = true
			local bare = nil
			for _, x in { R, O } do
				bare = bare or (if x.group == "aisle" and (x.set.LeftParking or x.set.RightParking) then x else nil)
			end
			if bare then
				touched[bare] = true
				bare.what = table.clone(bare.what)
				bare.what.set, bare.what.from = bare.set, table.clone(bare.what.from)
				bare.set.LeftParking, bare.set.RightParking = false, false
				CityTags.fit(bare.what, C.how)
				bare.w = bare.set.Width
				CityJoins.lay(C, bare)
				continue
			end
			local total = R.cum[#R.cum]
			local first = F.hi < total - F.lo
			local s = if first then F.hi + 8 else F.lo - 8
			local left = if first then total - s else s
			local free = left > 40
			for _, K in R.joins do
				local t = project(R.curve, R.cum, K.p)
				-- (its joint at that very end goes; any other in the way of that stays)
				local inside = if first then t < s + 20 else t > s - 20
				free = free and not (inside and not (K.minor == R and K.ends == (if first then 1 else 2)))
			end
			local to = if O.name then O.name else "the street there"
			if not free then
				CityJoins.leave(C, R, string.format("runs into %s: there's no room for both", to), F.p)
				continue
			end
			local cum = along(R.line)
			local k = R.len / math.max(total, 1)
			R.line = if first then CityLines.stretch(R.line, cum, s * k, cum[#cum]) else CityLines.stretch(R.line, cum, 0, s * k)
			R.len = CityLines.length(R.line)
			CityJoins.lay(C, R)
			local p = R.line[if first then 1 else #R.line]
			for _, K in R.joins do
				if K.minor == R and K.ends == (if first then 1 else 2) then
					if K.major and K.major.joins then
						table.remove(K.major.joins, table.find(K.major.joins, K) or #K.major.joins + 1)
					end
					K.kind, K.major, K.s, K.p, K.n = "free", nil, nil, { p[1], p[2] }, { p[1], p[2], arms = {}, id = 0 }
				end
			end
			table.insert(C.left, {
				why = string.format("stops short of %s: there's no room for both", to), name = R.name or "", at = { p[1], p[2] }, ways = R.ways, bad = true,
			})
			C.short += 1
		end
	end
end

-- Whether the plugin lays each road where it's meant to be. Its curve has ways of its own at a road's ends (CurveFit): with a bend there tighter
-- than a quarter more than the road reaches to a side, it may turn round the other way, in a loop. One that would is laid straight from point to
-- point (Smooth off), with more points round its bends. Asked of it only for roads with such a bend by an end, as it takes a while.
local TIGHT, OFF = 1.2, 5
local function laid(C: any, roads: { any }?)
	for _, R in roads or C.roads do
		local outer = R.w / 2 + math.max(CityJoins.walkOf(C, R, 1), CityJoins.walkOf(C, R, -1))
		if R.group == "ramp" or #R.points < 3 then
			continue
		end
		local tight = false
		local s0 = project(R.curve, R.cum, R.points[3])
		local s1 = project(R.curve, R.cum, R.points[#R.points - 2])
		for k = 2, #R.curve - 1 do
			if R.cum[k] <= s0 or R.cum[k] >= s1 then
				local a, b, c = R.curve[k - 1], R.curve[k], R.curve[k + 1]
				tight = tight or math.rad(between(way(a, b), way(b, c))) * TIGHT * outer > (far(a, b) + far(b, c)) / 2
			end
		end
		if not tight then
			continue
		end
		local set = table.clone(R.set)
		set.Width, set.Closed = R.w, R.closed == true
		local worst = 0
		-- (each end by itself, with a few points more than are looked at: a long road all at once takes it too long)
		local n = #R.points
		local whole = R.closed or n <= 9
		for _, span in if whole then { { 1, n, 1, n } } else { { 1, 6, 1, 4 }, { n - 5, n, n - 3, n } } do
			C.breathe()
			local points = {}
			for i = span[1], span[2] do
				table.insert(points, Vector3.new(R.points[i][1], 0, R.points[i][2]))
			end
			-- (frames in the middle of it, too)
			local rest = Config.rest
			Config.rest = C.breathe
			local ok, ctx = pcall(RoadContext.roadContext, { id = "", points = points, settings = set })
			Config.rest = rest
			if not ok or not ctx then
				worst = math.huge
				break
			end
			local from, to = R.points[span[3]], R.points[span[4]]
			local lo, hi = 1, #ctx.pd.path
			if not whole then
				local line = {}
				for i, v in ctx.pd.path do
					line[i] = { v.X, v.Z }
				end
				local cum = along(line)
				lo = if span[1] == 1 then 1 else select(4, project(line, cum, from))
				hi = if span[1] == 1 then select(4, project(line, cum, to)) else hi
			end
			local before = nil
			for i = lo, hi do
				local v = ctx.pd.path[i]
				local p = { v.X, v.Z }
				for _, q in { p, if before then CityLines.mix(before, p, 0.5) else p } do
					local _, d = project(R.curve, R.cum, q)
					worst = math.max(worst, d)
				end
				before = p
			end
		end
		if worst > OFF then
			R.points = CityLines.thin(CityLines.rounded(R.line, outer + 4, 10), 0.2)
			if R.closed and far(R.points[1], R.points[#R.points]) < 1 then
				table.remove(R.points)
			end
			R.set.Smooth = false
			CityJoins.bend(R)
			C.stiff += 1
		end
	end
end

-- Whether the plugin itself has an intersection for joint J: asked (RoadJoins) with the stretch of each road by it alone, m in place of the minor one
-- and p in place of where they meet, as another way to lay its end.
local STRETCH = 240
local function makes(C: any, J: any, m: any, p: any): boolean
	local recs: any = {}
	-- (of two as wide, the plugin has the one whose id comes first run through)
	for id, R in { ["1"] = J.major, ["2"] = m } do
		local s = project(R.curve, R.cum, p)
		local points, first, last = {}, nil, nil
		for i, q in R.points do
			if R.closed or math.abs((project(R.curve, R.cum, q)) - s) < STRETCH then
				first, last = first or i, i
			end
		end
		for i = math.max((first or 1) - 1, 1), math.min((last or #R.points) + 1, #R.points) do
			table.insert(points, Vector3.new(R.points[i][1], 0, R.points[i][2]))
		end
		local set = table.clone(R.set)
		set.Width, set.Closed = R.w, R.closed == true
		recs[id] = { id = id, points = points, settings = set }
	end
	local contexts: any = {}
	local rest = Config.rest
	Config.rest = C.breathe
	local ok, joins = pcall(RoadJoins.roadJoins, "2", recs, function(id: string): any
		contexts[id] = contexts[id] or RoadContext.roadContext(recs[id])
		return contexts[id]
	end, {})
	Config.rest = rest
	return ok and #joins.cuts + #joins.mouths > 0
end

-- The intersections that only just are what the plugin asks for by the rule above (refused), which is its own near enough but not to the last stud:
-- it's asked about those itself, and an end it wouldn't join is laid another way.
local DOUBT = 0.22
local function made(C: any)
	for _, J in table.clone(C.joints) do
		C.breathe()
		local M, m = J.major, J.minor
		if (J.kind ~= "end" and J.kind ~= "cross") or J.square or M == m or m.group == "ramp" or M.group == "ramp" or m.gone or M.gone then
			continue
		end
		local doubt = false
		for _, up in if J.kind == "cross" then { 1, -1 } elseif J.ends == 1 then { 1 } else { -1 } do
			local why, angle = refused(m, M, J.p, up, 20, DOUBT)
			doubt = doubt or why ~= nil or (angle or 90) < 38
		end
		C.asked += if doubt then 1 else 0
		if not doubt then
			continue
		end
		-- (sure: the plugin's own word, which goes before the rule above)
		J.sure = makes(C, J, m, J.p)
		if J.sure then
			continue
		end
		if J.kind == "cross" then
			J.why = "bends"
			continue
		end
		local done = turnedIn(C, J, true, function(try: any, p: any): boolean
			return makes(C, J, try, p)
		end)
		J.sure = done
		if done then
			laid(C, { m })
		else
			stopped(C, J, "with a bend right by it")
		end
	end
end

-- A parking lot's lane that nothing leads to after all, its driveway left out: that goes too.
local function adrift(C: any)
	for _, R in table.clone(C.roads) do
		local led = not R.what.lot
		for _, J in R.joins do
			led = led or (J.kind ~= "free" and J.kind ~= "box")
		end
		if not led then
			CityJoins.leave(C, R, "a parking lot's lane with no way in to it that can be built", R.line[1])
		end
	end
end

-- Each intersection meant (a road ending on another, or crossing it), as the plugin's rules have it: J.why where it wouldn't be made.
local function check(C: any)
	for _, J in C.joints do
		local M, m = J.major, J.minor
		if (J.kind ~= "end" and J.kind ~= "cross") or J.square or J.sure or M == m or m.group == "ramp" then
			continue
		end
		C.breathe()
		local said = J.why
		local t, D = project(M.curve, M.cum, J.p)
		if J.kind == "end" then
			local e = m.curve[if J.ends == 1 then 1 else #m.curve]
			local _, gap = project(M.curve, M.cum, e)
			if gap > M.w / 2 + 4 then
				J.why = "apart"
			elseif not M.closed and math.min(t, M.cum[#M.cum] - t) <= m.w / 2 / math.max(math.sin(math.rad(between(wayAt(m.curve, m.cum,
				if J.ends == 1 then 0 else m.cum[#m.cum]), wayAt(M.curve, M.cum, t)))), 0.4) + 4
			then
				-- (nearer its end than half as wide as what ends on it: to the plugin both end there)
				J.why = "room"
			else
				J.why, J.angle = refused(m, M, J.p, if J.ends == 1 then 1 else -1)
			end
		else
			J.why, J.angle = refused(m, M, J.p, 1)
			if not J.why then
				J.why, J.angle = refused(m, M, J.p, -1)
			end
			if D > M.w / 2 then
				J.why = "apart"
			end
		end
		J.why = J.why or said
		if J.why then
			local to = if M.name then M.name else "the street there"
			table.insert(C.left, {
				why = if J.why == "sharp" then string.format("meets %s at too sharp an angle (%d degrees): they overlap", to, math.floor(J.angle or 0))
					elseif J.why == "bends" then string.format("bends right by %s: they overlap", to)
					elseif J.why == "room" then string.format("meets %s too near its end: they overlap", to)
					elseif J.why == "inside" then string.format("too short to get out of %s", to)
					else string.format("doesn't reach %s", to),
				name = m.name or "", at = J.p, ways = m.ways, bad = true, joint = true,
			})
		end
	end
	for _, x in C.stray do
		table.insert(C.left, {
			why = string.format("crosses %s, but the map doesn't say they meet: they overlap", if x.a.name then x.a.name else "a street"),
			name = x.b.name or "", at = x.p, ways = x.b.ways, bad = true,
		})
	end
end

local function tenth(v: number): number
	return math.round(v * 10) / 10
end
local function place(p: any, y: number?): any
	return { tenth(p[1]), tenth(y or 0), tenth(p[2]) }
end

-- Road R's points with their heights, and more of them where it begins to climb or is level again.
local function lifted(R: any): { any }
	local top = 0
	for _, y in R.y do
		top = math.max(top, y)
	end
	local out = {}
	if top < 0.5 then
		for i, p in R.points do
			out[i] = place(p)
		end
		return out
	end
	R.top = top
	local spots, from = {}, 1
	for i, p in R.points do
		local s, _, _, k = project(R.curve, R.cum, p, from)
		-- (the next is further on, and no nearer place beyond counts)
		if i > 1 and s < spots[#spots].s then
			s = spots[#spots].s
		end
		from = k
		table.insert(spots, { s = s, p = p })
	end
	local profile = {}
	for k, s in R.cum do
		profile[k] = { s, R.y[k] }
	end
	for _, q in CityLines.thin(profile, 0.4) do
		local near = false
		for _, x in spots do
			near = near or math.abs(x.s - q[1]) < 12
		end
		if not near then
			table.insert(spots, { s = q[1], p = at(R.curve, R.cum, q[1]) })
		end
	end
	table.sort(spots, function(a: any, b: any): boolean
		return a.s < b.s
	end)
	for i, x in spots do
		local k = 1
		while R.cum[k + 1] and R.cum[k + 1] <= x.s do
			k += 1
		end
		local y = R.y[k]
		if R.cum[k + 1] then
			y += (R.y[k + 1] - y) * (x.s - R.cum[k]) / math.max(R.cum[k + 1] - R.cum[k], 1e-6)
		end
		out[i] = place(x.p, y)
	end
	return out
end

-- What's to be built of `city` (a CityData). options: { how (what goes for all of it: CityTags.how(the panel's settings, city); nil: with the
-- panel's as they are now), breathe (called now and then: Config.breathe) }. Returns the CityPlan, and what it was made from (for tests and the
-- preview).
function CityRoads.plan(city: any, options: any?): (any, any)
	local how = (options and options.how) or CityTags.how(nil, city)
	local base = how.set
	local C: any = {
		city = city, how = how, base = base, scale = how.scale, breathe = (options and options.breathe) or function() end,
		everything = setmetatable({ want = setmetatable({}, { __index = function() return true end }) }, { __index = how }),
		whats = {}, footways = {}, keepLeft = how.left, lane = 12, walk = base.SidewalkWidth or 6,
		corner = base.CornerRadius or 8, places = {}, edges = {}, rings = {}, joints = {}, entrances = {}, roads = {}, left = {},
		over = {}, stray = {}, slips = {}, count = 0, merged = 0, swung = 0, lent = 0, moved = 0, bulbs = 0, bent = 0, short = 0, stiff = 0, asked = 0, wayOf = {},
	}
	for _, w in city.ways do
		C.wayOf[w.id] = w
	end
	C.half = city.size * C.scale / 2
	C.reach = C.half + (city.margin or 60) * C.scale
	local J = CityJoins.steps
	for _, step in {
		CityStreets.read, CityStreets.driveways, CityStreets.rings, CityStreets.slips, CityStreets.halves, CityStreets.bulbs, CityStreets.turningLanes,
		CityStreets.dangling,
		CityNodes.together, CityNodes.stubs,
		CityNodes.swing, CityNodes.together, CityNodes.stubs, CityThings.walks, CityNodes.through, CityNodes.roads, J.joints, J.ramps, J.cut, J.ease,
		J.relink, J.points, J.apart, J.stalls, cure, clear, laid, made, adrift, J.crossings, J.heights, check, CityThings.place,
	} do
		step(C)
		C.breathe()
	end

	-- (of two as wide, the plugin has the earlier run through: the one meant to goes before those it meets)
	for _ = 1, 20 do
		local place_, moved = {}, false
		for i, R in C.roads do
			place_[R] = i
		end
		for _, x in C.joints do
			local M, m = x.major, x.minor
			if (x.kind == "cross" or x.kind == "end") and M ~= m and math.abs(M.w - m.w) < 1e-6 and place_[M] > place_[m] then
				table.remove(C.roads, place_[M])
				table.insert(C.roads, place_[m], M)
				moved = true
				break
			end
		end
		if not moved then
			break
		end
	end

	local plan: any = {
		size = tenth(2 * C.half), scale = C.scale, roads = {}, rings = {}, ramps = {}, tracks = {}, trams = {}, lights = {}, signs = {}, stops = {},
		joints = {}, left = {}, furniture = {}, furnished = C.furnished,
	}
	-- (those away from the streets; the others each street has)
	for _, x in C.loose do
		table.insert(plan.furniture, { kind = x.kind, at = place(x.p), look = x.look, set = x.set })
	end
	local ends = { "start", "finish" }
	-- (keys first: they name one another)
	local roads, ramps = 0, 0
	for _, R in C.roads do
		R.ramp = false
		for _, x in R.joins do
			R.ramp = R.ramp or (x.kind == "ramp" and x.minor == R)
		end
		if R.ramp then
			ramps += 1
			R.key = "p" .. ramps
		else
			roads += 1
			R.key = "r" .. roads
		end
	end
	for _, R in C.roads do
		C.breathe()
		-- (only what isn't the panel's; its width always)
		R.set.Width = tenth(R.w)
		local set = CityTags.differing(R.set, base)
		local one: any = {
			key = R.key, name = R.name or "", class = R.class, points = lifted(R), closed = R.closed or nil, set = set, speed = R.speed, off = R.off,
			allow = R.allow, turns = {}, street = {}, driveways = {}, ways = R.ways,
		}
		if (R.top or 0) >= 8 then
			-- (a bridge where it's high, of the type the map says)
			set.AutoBridges = true
			for k, v in R.bridge or {} do
				set[k] = if k ~= "BridgeWhole" and base[k] ~= v then v else set[k]
			end
		end
		if R.closed then
			set.Closed = true
			if far(R.points[1], R.points[#R.points]) < 1 then
				table.remove(one.points)
			end
		end
		for _, x in R.joins do
			if x.kind == "link" and x.minor == R and x.major ~= R then
				one.links = one.links or {}
				one.links[ends[x.ends]] = { key = x.major.key, at = ends[x.majorEnds] }
			elseif x.kind == "free" and (x.n.tags or x.n.bulb) then
				local bulb = x.n.bulb
				local is = if bulb then nil else CityTags.node(x.n.tags, how)
				local own = if bulb then {
						CulDeSacRadius = math.ceil(bulb.radius), CulDeSacIsland = bulb.island > 8,
						CulDeSacIslandRadius = math.max(math.floor(bulb.island), 4),
					}
					elseif is and is.turning then is.turning.set
					else nil
				if own then
					local p = place(x.p)
					table.insert(one.street, { kind = "Cul-De-Sac", a = p, b = p, out = { 1, 0 }, e = ends[x.ends], set = CityTags.differing(own, base) })
				end
			end
		end
		for _, x in R.things do
			local p = place(x.p, R.y[select(4, project(R.curve, R.cum, x.p))])
			table.insert(one.street, { kind = x.kind, a = p, b = p, out = way({ 0, 0 }, x.out), set = CityTags.differing(x.set, base) })
		end
		for _, x in R.furniture do
			local q, r = at(R.curve, R.cum, x.s), rightOf(wayAt(R.curve, R.cum, x.s))
			local p, own = place(q, R.y[select(4, project(R.curve, R.cum, q))]), table.clone(x.set)
			own.FurnitureGap = tenth(x.gap)
			table.insert(one.street, { kind = x.kind, a = p, b = p, out = { r[1] * x.side, r[2] * x.side }, set = own })
		end
		for _, key in R.what.left do
			table.insert(C.left, { why = CityTags.WHY[key], name = R.name or "", at = at(R.curve, R.cum, R.cum[#R.cum] / 2), ways = R.ways })
		end
		if R.ramp then
			one.lanes = R.set.LanesPerDirection or 1
			for _, x in R.joins do
				if x.kind == "ramp" and x.minor == R then
					one[ends[x.ends]] = x.major.key
				end
			end
			table.insert(plan.ramps, one)
		else
			table.insert(plan.roads, one)
		end
		R.plan = one
	end

	local rings = 0
	-- (roads: those that come in to it. Where one of them has a sidewalk there's one all round, or theirs would end in stubs there. A ring's outside is
	-- its right, whichever side they drive on: see Ring.settings)
	local function ring(center: any, y: number, radius: number, set: any, name: string?, ways: { any }, roads: { any }): any
		rings += 1
		local walked = false
		for _, R in roads do
			walked = walked or (R.group ~= "aisle" and CityJoins.walkOf(C, R, 1) + CityJoins.walkOf(C, R, -1) > 0)
		end
		local all = table.clone(set)
		all.RightSidewalk = walked
		local own = CityTags.differing(all, base)
		own.RoundaboutRadius, own.RingLanes = math.ceil(radius), set.RingLanes
		local r = { key = "c" .. rings, name = name or "", center = place(center, y), set = own, ways = ways }
		table.insert(plan.rings, r)
		return r
	end
	for _, r in C.rings do
		if r.round and not r.gone then
			local ways, roads = {}, {}
			local y = 0
			for _, x in r.arms or {} do
				table.insert(roads, x.minor)
				table.insert(ways, { way(r.c, x.p), x.minor.w })
				y = math.max(y, x.minor.y[if x.ends == 1 then 1 else #x.minor.y])
			end
			local set = CityTags.ring(r.pieces, r.r, how)
			local one = ring(r.c, y, math.max(set.RoundaboutRadius, ringNeeds(ways, C.corner)), set, r.name, r.ways, roads)
			one.speed = r.like.speed
			r.key = one.key
		end
	end
	-- (a mini roundabout: a ring put where its streets meet, as small as they let it be)
	local mini = {}
	for _, x in C.joints do
		local n = x.n
		local is = if n.tags and n.tags.highway == "mini_roundabout" then CityTags.node(n.tags, how) else nil
		if is and is.ring and mini[n] == nil and (x.kind == "end" or x.kind == "cross") then
			local ways, roads = {}, {}
			for _, arm in n.arms do
				table.insert(ways, { CityStreets.heading(arm.e, arm.at), arm.e.w })
			end
			-- (free: how far on the nearest other intersection of its streets begins)
			local free = math.huge
			for _, J in C.joints do
				for _, R in if J.n == n then { J.major, J.minor } else {} do
					if not R.curve or table.find(roads, R) then
						continue
					end
					table.insert(roads, R)
					local s0 = project(R.curve, R.cum, J.p)
					for _, K in R.joins do
						if K.n ~= n and (K.kind == "end" or K.kind == "cross" or K.kind == "ring") then
							local O = if K.major == R then K.minor else K.major
							free = math.min(free, math.abs((project(R.curve, R.cum, K.p)) - s0) - (O.w or 24) / 2)
						end
					end
				end
			end
			local radius = ringNeeds(ways, C.corner)
			if free >= radius + MINI then
				mini[n] = ring(n, 0, radius, is.ring.set, nil, {}, roads)
			else
				mini[n] = false
				table.insert(C.left, {
					why = "a mini roundabout too near the next intersection: an ordinary one instead", name = "", at = { n[1], n[2] }, ways = {},
				})
			end
		end
	end

	for _, x in C.joints do
		C.breathe()
		if x.kind ~= "box" and x.kind ~= "free" then
			local of = if x.major.plan then x.major.key else (x.major.key or x.major.road and x.major.road.key)
			local y = x.minor.y[select(4, project(x.minor.curve, x.minor.cum, x.p))]
			local r = mini[x.n]
			if r and not r.through then
				-- (the street running on across it comes in to it too)
				r.through = true
				table.insert(plan.joints, { kind = "ring", at = place(x.p, y), roads = { r.key, of } })
			end
			table.insert(plan.joints, { kind = if r then "ring" else x.kind, at = place(x.p, y), roads = { if r then r.key else of, x.minor.key } })
		end
	end
	for _, r in plan.rings do
		r.through = nil
	end
	for _, x in C.over do
		local up, low = if x.la > x.lb then x.a else x.b, if x.la > x.lb then x.b else x.a
		table.insert(plan.joints, { kind = "over", at = place(x.p, up.y[select(4, project(up.curve, up.cum, x.p))]), roads = { up.key, low.key } })
	end

	-- ways in through a sidewalk, where there's one on that side
	local G = CityLines.grid(40)
	for _, R in if #C.entrances > 0 then C.roads else {} do
		if R.group ~= "aisle" and R.group ~= "ramp" then
			for k, p in R.curve do
				G.put(p, { R = R, k = k })
			end
		end
	end
	for _, d in C.entrances do
		local best, least, s0, side = nil, 40, 0, 1
		G.near(d.p, 40, function(v: any, D: number)
			if D < least then
				best, least, s0 = v.R, D, v.R.cum[v.k]
			end
		end)
		if best then
			local r = rightOf(wayAt(best.curve, best.cum, s0))
			side = if dot(r, d.out) > 0 then 1 else -1
			if CityJoins.walkOf(C, best, side) > 0 then
				table.insert(best.plan.driveways, {
					a = place(at(best.curve, best.cum, s0 - d.w / 2)), b = place(at(best.curve, best.cum, s0 + d.w / 2)),
					out = { tenth(r[1] * side * 10) / 10, tenth(r[2] * side * 10) / 10 }, set = CityTags.differing(d.set, base),
				})
			end
		end
	end
	local function high(R: any, p: any): number
		return R.y[select(4, project(R.curve, R.cum, p))]
	end
	for _, L in C.lights do
		local R = L.P.roads[1].R
		table.insert(plan.lights, { at = place(L.P.p, high(R, L.P.p)), set = CityTags.differing(L.set, base) })
	end
	for _, x in C.signs do
		table.insert(plan.signs, { kind = x.kind, road = x.R.key, at = place(x.p, high(x.R, x.p)), way = x.d, set = CityTags.differing(x.set, base) })
	end
	for _, x in C.stops do
		table.insert(plan.stops, {
			kind = "Bus Stop", road = x.R.key, at = place(x.p, high(x.R, x.p)), name = x.name or "", set = CityTags.differing(x.set, base),
		})
	end
	for _, x in C.turns do
		if x.R.plan then
			table.insert(x.R.plan.turns, {
				at = place(x.p, high(x.R, x.p)), way = x.d, left = x.left, right = x.right, style = x.style, arrows = x.arrows, length = x.length,
				slip = x.slip, slipRadius = x.slipRadius,
			})
		end
	end
	for _, l in C.left do
		if math.abs(l.at[1]) <= C.half and math.abs(l.at[2]) <= C.half then
			table.insert(plan.left, { why = l.why, name = l.name, at = place(l.at), ways = l.ways, bad = l.bad })
		end
	end
	return plan, C
end

CityRoads.ringNeeds, CityRoads.refused = ringNeeds, refused

return CityRoads
