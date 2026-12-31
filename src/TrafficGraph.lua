--[[
	TrafficGraph: Where traffic drives on the stored roads (TrafficGraph.new): the middle of every lane, the way its traffic goes, and the
	ways from each lane into the next: through intersections, roundabouts and cul-de-sacs, along on and off ramps, and where roads run on
	into one another - as nodes, each knowing those that may come next. The roads are looked at as they're built (see Network), those of one
	side of traffic at a time, ones keeping left as the mirror image of ones keeping right (see Mirror). Nothing's made of it here: see
	Traffic.
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local BankLevels = require(script.Parent.BankLevels)
local Connections = require(script.Parent.Connections)
local Crossings = require(script.Parent.Crossings)
local CulDeSac = require(script.Parent.CulDeSac)
local Lanes = require(script.Parent.Lanes)
local Mirror = require(script.Parent.Mirror)
local Network = require(script.Parent.Network)
local Path = require(script.Parent.Path)
local PieceTemplates = require(script.Parent.PieceTemplates)
local PlanGeometry = require(script.Parent.PlanGeometry)
local Ramps = require(script.Parent.Ramps)
local RingPaving = require(script.Parent.RingPaving)
local RoadContext = require(script.Parent.RoadContext)
local RoadData = require(script.Parent.RoadData)
local RoadJoins = require(script.Parent.RoadJoins)
local JoinHeights = require(script.Parent.JoinHeights)
local RoadSurface = require(script.Parent.RoadSurface)
local StopSites = require(script.Parent.StopSites)
local Street = require(script.Parent.Street)
local Stretches = require(script.Parent.Stretches)
local Switches = require(script.Parent.Switches)
local TemplateRoads = require(script.Parent.TemplateRoads)
local TrafficLines = require(script.Parent.TrafficLines)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local breathe = Config.breathe
local Connect = Connections.Connect
local Plan2 = PlanGeometry.Plan2
local Ring = RingPaving.Ring
local TemplateRoad = TemplateRoads.TemplateRoad
local pathHelper = RoadContext.pathHelper
local roadContext = RoadContext.roadContext
local surfaceHeight = RoadContext.surfaceHeight
local withSettings = RoadData.withSettings
local flat, unit, rightOf, turning, smooth = TrafficLines.flat, TrafficLines.unit, TrafficLines.rightOf, TrafficLines.turning, TrafficLines.smooth

local TrafficGraph: any = {}

-- how long a road's end sticking out past an intersection has to be to have traffic; how near two nodes of one lane may lie; how far before
-- a line traffic stops; how hard it may be thrown sideways round a curve (studs a second a second), and the slowest a curve makes it go
-- how wide a corner it goes round at the least; how much of a roundabout there is at the least between two ways into it; and how far along a
-- lane moves over by a stud; and how far before where traffic stops a stop or yield sign counts for that
local STUB, NEAR, BEFORE, SIDEWAYS, SLOWEST, TIGHT, APART, OVER, SIGN = 34, 2.5, 1.5, 34, 9, 6, 2, 3, 45
-- how far past the end of the middle of a road W wide its lanes may go on: where it ends at a slant, its outer ones do
local function pastEnd(W: number): number
	return math.max(40, 1.3 * W)
end

local function get(set: any, key: string): any
	local v = set[key]
	return if v == nil then DEFAULTS[key] else v
end

--------------------------------------------------------------------------------
-- The roads as they're built
--------------------------------------------------------------------------------

-- The records recs and tracks (laid out for one side of traffic: see Network.faced) as a build of them all sees them (see Network's
-- buildCore): { recs (with the circles of cul-de-sacs, and the entries of ramps that end on a roundabout), owner (whose each of those is),
-- ctx(id), rampCtx(id), joins(id) (see RoadJoins), crossings, legs (see Plan2.ringLeg) }.
local function viewOf(recs: any, tracks: any): any
	Connect.resolve(recs)
	local owner = {}
	for _, rec in recs do
		rec.turnsBy, rec.turnsTaken = nil, nil
	end
	for _, c in CulDeSac.rings(recs) do
		recs[c.rec.id], owner[c.rec.id] = c.rec, c.of
	end
	breathe()
	local levelsOf, zonesOf, flatOf = BankLevels.new(recs, {})
	local switches = Switches.new(tracks)
	local stations = if next(tracks) then StopSites.stations() else {}
	local crossings = Crossings.new(recs, tracks, zonesOf, flatOf, function(T: any): { any }
		return StopSites.level(stations, T, { T.rec.model })
	end, switches)
	switches.trackOf = crossings.trackOf
	local heights = JoinHeights.new(recs, crossings, true)
	local N: any = { recs = recs, owner = owner, crossings = crossings, legs = {} }
	local built, shown, joins, cache = {}, {}, {}, {}
	local function builtCtx(id: string): any
		if built[id] == nil then
			local rec = recs[id]
			local ctx = nil
			if rec and not rec.ramp and #rec.points >= 2 then
				ctx = heights.lay(id, levelsOf(id), crossings)
			end
			built[id] = ctx or false
		end
		return built[id] or nil
	end
	-- (one with texture markings, which takes no part in intersections, as one with part markings lies, its lanes where its texture has them)
	function N.ctx(id: string): any
		if shown[id] == nil then
			local ctx, rec = builtCtx(id), recs[id]
			if not ctx and rec and not rec.ramp and #rec.points >= 2 then
				local as = table.clone(rec)
				as.settings = table.clone(rec.settings)
				as.settings.MarkingStyle, as.settings.RoadMesh = "Parts", false
				local ok, c = pcall(roadContext, as)
				if ok and c then
					ctx = c
					ctx.rec = rec
					ctx.layout = withSettings(rec.settings, function(): any
						return Lanes.laneLayout(PieceTemplates.barrierWidths())
					end)
				end
			end
			shown[id] = ctx or false
		end
		return shown[id] or nil
	end
	function N.rampCtx(id: string): any
		local ctx = builtCtx(id)
		return if ctx and not ctx.template then ctx else nil
	end
	function N.joins(id: string): any
		if joins[id] == nil then
			breathe()
			joins[id] = RoadJoins.roadJoins(id, recs, builtCtx, cache)
		end
		return joins[id]
	end
	for id, rec in recs do
		if rec.ramp then
			N.legs[id] = Plan2.ringLeg(rec, recs, builtCtx, N.rampCtx)
		end
	end
	for id, info in N.legs do
		recs[info.leg.id], owner[info.leg.id] = info.leg, id
	end
	return N
end

--------------------------------------------------------------------------------
-- Lanes
--------------------------------------------------------------------------------

-- The lanes of a Model Template road (ctx: see TemplateRoad.context), as Lanes.list has a Generated one's: between the lines painted down its
-- template and what stands on it, wherever that leaves as much as a lane; with no lines, one each way. A railway's has none.
local LEAST, WIDE = 6.5, 20
local function templateLanes(ctx: any): { any }
	local tpl, half = ctx.tpl, ctx.W / 2
	if string.lower(tostring(tpl.name)) == "railway" then
		return {}
	end
	local marks: { any } = { { -math.huge, -half }, { half, math.huge } }
	for _, list in { tpl.strips, tpl.repeats } do
		for _, u in list do
			local wide = u.hi - u.lo
			if (u.under and wide < 1.5) or (list == tpl.strips and not u.under and u.top > ctx.template.top + 0.3 and u.lo > -half and u.hi < half) then
				table.insert(marks, { u.lo, u.hi })
			end
		end
	end
	table.sort(marks, function(a: any, b: any): boolean
		return a[1] < b[1]
	end)
	local out: { any } = {}
	local function lane(a: number, b: number)
		table.insert(out, { x = (a + b) / 2, dir = if a + b > 0 then 1 else -1, width = b - a, kind = "Car", index = 1 })
	end
	local at = -half
	for _, m in marks do
		if m[1] - at >= LEAST then
			if m[1] - at > WIDE and at < -3 and m[1] > 3 then
				lane(at, 0)
				lane(0, m[1])
			else
				lane(at, m[1])
			end
		end
		at = math.max(at, m[2])
	end
	if #out == 0 then
		lane(-half, 0)
		lane(0, half)
	end
	-- (counted from the middle out)
	for _, dir in { 1, -1 } do
		local mine = {}
		for _, l in out do
			if l.dir == dir then
				table.insert(mine, l)
			end
		end
		table.sort(mine, function(a: any, b: any): boolean
			return math.abs(a.x) < math.abs(b.x)
		end)
		for i, l in mine do
			l.index = i
		end
	end
	return out
end

-- The lanes of road id (ctx: its context) traffic drives in, as opts has it (its bus and HOV lanes or not), from the left: see Lanes.list.
local function lanesOf(ctx: any, opts: any): { any }
	local out = {}
	local list = if ctx.template
		then templateLanes(ctx)
		else withSettings(ctx.rec.settings, function(): any
			return Lanes.list(ctx.layout, 1)
		end)
	for _, l in list do
		if (l.kind ~= "Bus" or opts.bus) and (l.kind ~= "HOV" or opts.hov) then
			table.insert(out, l)
		end
	end
	return out
end

-- Lane line L (driven from u0 on), which should be at point q, heading d, by u1: as it is; or, where its road bends so sharply right before
-- there that the lane, on the inside, would have come round only past q, in a curve of its own from further back. s: how far along the road q
-- is. Returns the line, and how far along it q is.
local function upTo(L: any, u0: number, u1: number, q: any, d: any, s: number): (any, number)
	if flat((TrafficLines.at(L, u1)) - q).Magnitude < 0.75 then
		return L, u1
	end
	-- (from where that curve is widest)
	local near = TrafficLines.near(L, q, u0, u1)
	local back: number?, bend: any, widest = nil, nil, 0
	for off = 12, 48, 6 do
		local u = math.max(near - off, u0)
		local p, heading = TrafficLines.at(L, u)
		local curve, radius = TrafficLines.bend(p, heading, q, d)
		if near - u > 4 and (radius or math.huge) > widest then
			back, bend, widest = u, curve, radius or math.huge
		end
	end
	if not back then
		return L, u1
	end
	local from, _, s0 = TrafficLines.at(L, back)
	local first = TrafficLines.part(L, 0, back)
	local pts, at = table.clone(first.pts), table.clone(first.s)
	for i = 2, #bend.pts do
		local f = bend.cum[i] / bend.total
		table.insert(pts, Vector3.new(bend.pts[i].X, from.Y + (q.Y - from.Y) * f, bend.pts[i].Z))
		table.insert(at, s0 + (s - s0) * f)
	end
	local own = TrafficLines.new(pts, at)
	return own, own.total
end

-- One part of a lane that's driven from one end to the other: along line L from u0 to u1; its stations: nodes that have to lie just there.
local function newRun(lane: any, L: any, u0: number, u1: number, height: (any, number?) -> number): any
	local run: any = { lane = lane, line = L, u0 = u0, u1 = math.max(u1, u0), stations = {}, height = height }
	table.insert(lane.runs, run)
	return run
end
-- The station of a run u along its line: one there already, or a new one.
local function stationAt(run: any, u: number, near: number?): any
	u = math.clamp(u, run.u0, run.u1)
	local best: any = nil
	for _, st in run.stations do
		if math.abs(st.u - u) <= (near or 0.75) and (not best or math.abs(st.u - u) < math.abs(best.u - u)) then
			best = st
		end
	end
	if not best then
		best = { run = run, u = u, to = {}, fed = false }
		table.insert(run.stations, best)
	end
	return best
end
local function placeOf(st: any): (any, any)
	local p, d = TrafficLines.at(st.run.line, st.u)
	return p, d
end
-- How far along its road station st lies.
local function alongOf(st: any): number
	local _, _, s = TrafficLines.at(st.run.line, st.u)
	return s
end
-- How fast traffic may go s along a lane's road: as the last speed limit sign it has passed there says (lane.limits: in the order it passes
-- them), or else as the road does; round a loop, the last one's from there on.
local function limitAt(lane: any, s: number): number
	local list = lane.limits
	if not list or #list == 0 then
		return lane.speed
	end
	local speed = if lane.loop then list[#list].speed else lane.speed
	for _, l in list do
		if (s - l.s) * lane.dir >= 0 then
			speed = l.speed
		end
	end
	return speed
end
-- Traffic may go from station a to station b, along `via` ({ line, place (which intersection or such it's in), turn, speed, height }; nil:
-- straight to it).
local function tie(a: any, b: any, via: any?)
	for _, t in a.to do
		if t.st == b then
			return
		end
	end
	table.insert(a.to, { st = b, via = via })
	b.fed = true
end

--------------------------------------------------------------------------------
-- Intersections
--------------------------------------------------------------------------------

-- Whether road m stopping at road J has a crosswalk there, with settings `set` (the one of the two whose it is: see BuildJoined).
local function walksAt(set: any, m: any, J: any): boolean
	local mode = get(set, "Crosswalks")
	if J.rec.culdesac or mode == "Never" then
		return false
	end
	return mode == "Always" or (m.sidewalk[1] or m.sidewalk[-1] or J.sidewalk[1] or J.sidewalk[-1]) == true
end

-- How far along road ctx point q, by where way in ap meets it, lies.
local function alongBy(ctx: any, ap: any, q: any): number
	local total = ctx.hp.total
	local off = tonumber(ap.major.off) or 0
	local near = ap.sJ + off
	local s = ap.major.hp.project(q).s + off
	return if ctx.hp.closed then near + ((s - near + total / 2) % total - total / 2) else s
end

-- Where roads meet along road id (ctx), the ones there stopping at it: { lo, hi (from where to where along it), aps (their ways in: see
-- Approaches), legs }, those reaching into each other as one, or as close as makes them one intersection (see roadJoins' hubs), in order along it.
local function placesOn(N: any, id: string, ctx: any): { any }
	local list: { any } = {}
	local total, closed = ctx.hp.total, ctx.hp.closed
	for _, ap in N.joins(id).mouths do
		local near = ap.sJ + (tonumber(ap.major.off) or 0)
		local lo, hi = near, near
		for _, c in ap.corners do
			local s = alongBy(ctx, ap, if c.slip and c.markJ then c.markJ elseif c.between then c.c else c.tJ)
			lo, hi = math.min(lo, s), math.max(hi, s)
		end
		if closed then
			local lap = math.floor(lo / total) * total
			lo, hi = lo - lap, hi - lap
		end
		table.insert(list, { lo = lo, hi = hi, aps = { ap } })
	end
	if ctx.roundabout then
		-- (round a roundabout each way in is one of its own, traffic going round from one to the next: where two reach into each other, up to
		-- halfway between them)
		for _, h in list do
			local ap = h.aps[1]
			h.mid = h.lo + ((ap.sJ - h.lo) % total)
		end
		table.sort(list, function(a: any, b: any): boolean
			return a.mid % total < b.mid % total
		end)
		for i, h in list do
			local after = list[i % #list + 1]
			local lap = if i == #list then total else 0
			local from, to = h.mid % total, after.mid % total + lap
			local hi, lo = from + (h.hi - h.mid), to - (after.mid - after.lo)
			if #list > 1 and lo - hi < 2 * APART then
				local half = math.clamp((hi + lo) / 2, from + APART, math.max(to - APART, from + APART))
				h.hi, after.lo = h.mid + (half - APART / 2 - from), after.mid - (to - half - APART / 2)
			end
		end
		return list
	end
	table.sort(list, function(a: any, b: any): boolean
		return a.lo < b.lo
	end)
	local out: { any } = {}
	local function take(into: any, h: any, lap: number)
		into.lo, into.hi = math.min(into.lo, h.lo + lap), math.max(into.hi, h.hi + lap)
		table.move(h.aps, 1, #h.aps, #into.aps + 1, into.aps)
	end
	for _, h in list do
		local last = out[#out]
		if last and (h.lo <= last.hi + 1 or (h.aps[1].j.hubAps ~= nil and h.aps[1].j.hubAps == last.aps[#last.aps].j.hubAps)) then
			take(last, h, 0)
		else
			table.insert(out, h)
		end
	end
	if closed and #out > 1 and out[1].lo + total <= out[#out].hi + 1 then
		take(out[#out], table.remove(out, 1), total)
	end
	return out
end

-- What's marked across the road coming in at ap (see Approaches), as BuildJoined lays it with `room` studs of the road for it: { back (how far
-- back from its end it starts, at the road's middle), lean(deep, x) (how much further back than there marks that far back lie x out to the
-- road's right), walk, stop (how deep its crosswalk is, and its stop line and the gap before it), reach (into a roundabout: how far back
-- everything there reaches), past (how far past its end its lanes may go on) }.
local function marksAt(ap: any, room: number): any
	local m, J, dir = ap.minor, ap.major, ap.dirIn
	local set = m.rec.settings
	local fwd, e = ap.dIn * dir, flat(ap.e)
	local right = rightOf(fwd)
	local across = ap.along:Dot(right)
	local skew = if math.abs(across) > 0.05 then ap.along:Dot(fwd) / across else 0
	local walks, stops = walksAt(set, m, J), get(set, "StopLines") ~= "None" and not m.template
	local path = Plan2.junctionPath(ap)
	local follow = path ~= "Straight Across"
	-- (following the edge of the road it meets, round its bends, or round a roundabout: as far off its middle as they are at the road's own;
	-- else as slanted as that crosses its end; or, but into a roundabout, square across)
	local center = J.roundabout and J.roundabout.center
	local function off(deep: number, x: number): number
		local q = e - ap.dIn * deep + right * x
		return if center then flat(q - center).Magnitude else ap.side * J.hp.project(q).lateral
	end
	local function lean(deep: number, x: number): number
		local by = if follow or J.roundabout then dir * skew * x else 0
		if not follow or math.abs(x) < 1e-6 then
			return -by
		end
		local want, most = off(deep, 0), m.W + (J.W or 0) + 50
		local function short(u: number): boolean
			return off(deep - u, x) >= want
		end
		-- (by to by2: from short of it to past it, or the other way)
		local way = if short(by) then 1 else -1
		local step = math.max(1, math.abs(x) / 4)
		local a, b = by, by + way * step
		while short(b) == (way > 0) do
			a, step = b, step * 2
			if step > most then
				return -by
			end
			b = a + way * step
		end
		for _ = 1, 16 do
			local mid = (a + b) / 2
			if short(mid) == (way > 0) then
				a = mid
			else
				b = mid
			end
		end
		return -(a + b) / 2
	end
	local walk, stop = Street.walkDepth(set), get(set, "StopLineGap") + get(set, "StopLineWidth")
	local wide = { [1] = m.W / 2, [-1] = m.W / 2 }
	for _, side in if ap.bay then { 1, -1 } else {} do
		wide[side] += ap.bay[if side == dir then 1 else -1] or 0
	end
	-- (how far back they start, with a crosswalk or not. One clear of the corners' curb returns: but one from corner to corner, unless there's
	-- a slip lane; round a slip lane's corner it lands on the island there)
	local boxed = path == "Corner To Corner"
	for _, c in ap.corners do
		boxed = boxed and not c.slip
	end
	local function startOf(crosswalk: boolean): number
		local back = 1
		if J.roundabout then
			return back
		end
		for _, side in if follow then {} else { 1, -1 } do
			back = math.max(back, 1 - dir * skew * side * wide[side])
		end
		local corners: { any } = {}
		for _, c in if crosswalk and not boxed then ap.corners else {} do
			local u, K, d = nil, nil, nil
			if c.slip then
				u, K, d = Plan2.islandCross(ap, c, walk, true)
			end
			local q = flat(if u then K + d * u else c.markM or c.tM) - e
			table.insert(corners, { deep = q:Dot(-ap.dIn), x = q:Dot(right) })
		end
		for _ = 1, if #corners == 0 then 0 elseif follow then 3 else 1 do
			local least = if follow then 1 else back
			for _, c in corners do
				least = math.max(least, c.deep - lean(back, c.x))
			end
			back = least
		end
		return back
	end
	-- (where the road's too short for them: no stop line, then no crosswalk)
	local function tooLong(): boolean
		local zone, most = (if walks then walk else 0) + (if stops then stop else 0), 0
		if J.roundabout then
			most = math.abs(skew) * m.W / 2
		else
			zone += startOf(walks) - 1
			for k = 0, if follow then 8 else -1 do
				most = math.max(most, lean(zone + 1, -wide[-1] + (wide[1] + wide[-1]) * k / 8))
			end
		end
		return zone + most > room
	end
	if stops and tooLong() then
		stops = false
	end
	if walks and tooLong() then
		walks = false
	end
	if J.roundabout then
		local marks = Ring.entryMarks(set, J.rec.settings, m.layout.laneW, walks, false, if follow then 0 else skew)
		return { back = 1, lean = lean, walk = 0, stop = marks.zone, reach = marks.reach, past = pastEnd(m.W) }
	end
	return {
		back = startOf(walks), lean = lean, walk = if walks then walk else 0, stop = if stops then stop else 0, past = pastEnd(m.W),
	}
end

-- How far back from the end of a road with marks m there (see marksAt) traffic in the lane x out to its right stops, and how far out from there
-- it's past the intersection on the way out: behind what's marked across it there, and past its crosswalk.
local function waitsAt(m: any, x: number): (number, number)
	local walk = m.back + m.walk
	local stop = walk + m.stop
	return math.max(stop + m.lean(stop, x) + BEFORE, -m.past), math.max(walk + m.lean(walk, x) + (if m.reach then 2 else 1), -m.past)
end

-- Where what's marked across the road running through (ctx) starts at the end of place H that its traffic going the way dir comes to: how far
-- along it on its centerline, and how much further along per stud out to its right (see JunctionLegs' legEnd).
local function legMarks(ctx: any, H: any, dir: number): (number, number)
	local edge = if dir > 0 then H.lo else H.hi
	if ctx.roundabout then
		return edge, 0
	end
	-- (round a slip lane's corner its crosswalk lands on the island there)
	for _, ap in H.aps do
		for _, c in ap.corners do
			local shape = if c.slip and c.sgn == -dir and walksAt(ctx.rec.settings, ap.minor, ctx) then Plan2.slipShape(ap, c) else nil
			if shape then
				local by = alongBy(ctx, ap, shape.outline[1])
				local out = alongBy(ctx, ap, (if c.slip == "minor" then shape.exit else shape.entry).p)
				local u, K, d = Plan2.islandCross(ap, c, Street.walkDepth(ctx.rec.settings))
				if u and (out - by) * (alongBy(ctx, ap, c.tJ) - by) > 0 then
					edge = alongBy(ctx, ap, K + d * u)
					-- (no nearer than another road's corners there, on the other side)
					for _, other in if #H.aps > 1 then H.aps else {} do
						for _, c2 in if other ~= ap then other.corners else {} do
							if c2.sgn == -dir and not c2.slip then
								local s = alongBy(ctx, other, if c2.between then c2.between.Q else c2.tJ)
								edge = if dir > 0 then math.min(edge, s) else math.max(edge, s)
							end
						end
					end
				end
			end
		end
	end
	local path = Plan2.junctionPath(H.aps[1])
	if path == "Straight Across" then
		return edge, 0
	end
	-- (straight across where it widens into turn lanes there)
	local ends: { any }, square = {}, false
	for _, ap in H.aps do
		local mb = (ap.j.majorBay or {})[dir]
		square = square or (mb ~= nil and math.max(mb.w[1] or 0, mb.w[-1] or 0) > 0.05)
		for _, c in ap.corners do
			if c.sgn == -dir then
				if c.slip then
					return edge, 0
				end
				local q = if c.between then c.between.Q elseif path == "Corner To Corner" then c.xBay or c.x else c.tJ
				table.insert(ends, { ap = ap, s = alongBy(ctx, ap, q), x = ctx.hp.project(q).lateral, plain = c.between == nil })
			end
		end
	end
	table.sort(ends, function(a: any, b: any): boolean
		return a.s * dir < b.s * dir
	end)
	if #ends == 0 or square then
		return if #ends > 0 and path == "Corner To Corner" then ends[1].s else edge, 0
	end
	local _, sg = ctx.hp.point(ends[1].s)
	local ahead = unit(sg.d)
	local function wayIn(ap: any): number?
		local across = ap.dIn:Dot(rightOf(ahead))
		return if math.abs(across) < 0.25 then nil else ap.dIn:Dot(ahead) / across
	end
	local k = wayIn(ends[1].ap) or 0
	-- (from one side's corner to the other's, where roads come in on both)
	local a, b = nil, nil
	for _, e in ends do
		a = if e.plain and e.ap.side > 0 then a or e else a
		b = if e.plain and e.ap.side < 0 then b or e else b
	end
	if a and b and math.abs(a.x - b.x) > 1 then
		local ka, kb = wayIn(a.ap), wayIn(b.ap)
		if ka and kb then
			k = math.clamp((a.s - b.s) / (a.x - b.x), math.min(ka, kb), math.max(ka, kb))
		end
	end
	local at = math.huge
	for _, e in ends do
		at = math.min(at, (e.s - k * e.x) * dir)
	end
	return at * dir, k
end

-- Where marks across road ctx, laid through s on its centerline straight across it as it runs at `ref`, reach x out to its right, as a
-- distance along it: round a bend, further on or back than s (as JunctionLegs' laidAt has it).
local function laidAt(ctx: any, s: number, x: number, ref: number): number
	if math.abs(x) < 1e-6 or math.abs(s - ref) < 1e-6 then
		return s
	end
	local p = ctx.hp.point(s)
	local _, sg = ctx.hp.point(ref)
	local at, total = ctx.hp.project(p + unit(sg.r) * x).s, ctx.hp.total
	at = if ctx.hp.closed then s + ((at - s + total / 2) % total - total / 2) else at
	-- (not onto another stretch of it that lies by there)
	return if math.abs(at - s) < math.max(15, 0.2 * ctx.W) then at else s
end

-- What's added to road ctx for turning, on the way in dir at a place (bay: { w = { [side] = studs }, lanes = { left, right, keep } }: see
-- Approaches), as its lanes lie there: by(x): how far the lane at x moves over; left, right: the lanes added, from the left, where each lies.
local function addedLanes(ctx: any, dir: number, w: any, lanes: any): any
	return withSettings(ctx.rec.settings, function(): any
		local layout = ctx.layout
		local a, b = -layout.innerL, layout.innerR
		if S.TwoWay then
			a = if dir > 0 then layout.center + layout.median else a
			b = if dir < 0 then layout.center - layout.median else b
		end
		local laneW = layout.laneW
		local keep = lanes.keep == true
		local function beyond(side: number): number
			local _, outer = Lanes.shoulderSpan(layout, side, true)
			return if outer and not layout.spans[side].out and Plan2.bikePocket(lanes, w, side, dir, laneW)
				then outer + Lanes.lineWidth("Lane") / 2 - Lanes.edgeLineAt(layout, side)
				else 0
		end
		local edge = if keep then (if dir > 0 then a else b) elseif dir > 0 then a - w[-1] else b + w[1]
		if not S.TwoWay and lanes.left > 0 then
			edge -= dir * beyond(-dir)
		end
		local n = (if S.TwoWay then math.max(math.floor(S.LanesPerDirection), 1) else layout.lanes) + lanes.left + lanes.right
		local out: any = { left = {}, right = {} }
		for k = 1, lanes.left do
			table.insert(out.left, edge + dir * (k - 0.5) * laneW)
		end
		for k = n - lanes.right + 1, n do
			table.insert(out.right, edge + dir * ((k - 0.5) * laneW + beyond(dir)))
		end
		function out.by(x: number): number
			if x < a - 1e-3 then
				return -w[-1]
			elseif x > b + 1e-3 then
				return w[1]
			end
			return if keep then dir * lanes.left * laneW else 0
		end
		return out
	end)
end

-- The stretches road id (ctx) is built in between the places it stops at (see Stretches), each a road of its own: { geo ({ pd, hp, W }), s0
-- (how far along the road it starts), len, start, finish (its ways in to what's at its ends, nil: the road's own end), loop }.
local function stretchesOf(N: any, id: string, ctx: any): { any }
	local cuts = N.joins(id).cuts
	if #cuts == 0 then
		return { { geo = ctx, s0 = 0, len = ctx.hp.total, loop = ctx.hp.closed } }
	end
	local out = {}
	for _, st in Stretches.roadStretches(ctx, cuts) do
		withSettings(ctx.rec.settings, function()
			local ok, pts, twisting = pcall(Stretches.stretchPath, ctx, st, ctx.template ~= nil)
			if ok and pts and #pts >= 2 then
				local pd = Path.pathData(pts, false, ctx.W / 2 * math.tan(math.rad(S.MiterLimit) / 2))
				Banking.carry(pd, ctx.pd)
				-- (lying as the roads it stops at do at either end, and twisting into that before: see BuildJoined)
				local follow = {}
				for _, tw in twisting do
					for v, p in pd.path do
						if (p - tw.at).Magnitude < 1e-3 then
							follow[v] = function(q: any): number
								return p.Y + tw.share * (surfaceHeight(tw.ap.major, q) - p.Y)
							end
						end
					end
				end
				local n = #pd.path
				pd.ends = {}
				for _, e in if ctx.template then {} else { { st.start, 1, 2 }, { st.finish, n, n - 1 } } do
					local ap = e[1]
					if ap then
						local function onMajor(q: any): number
							return surfaceHeight(ap.major, q)
						end
						pd.ends[e[2]] = { along = ap.along, follow = onMajor }
						if e[3] > 1 and e[3] < n and not Stretches.leavesPlane(pd, e[3], e[2], ap.major, ctx.W) then
							follow[e[3]] = onMajor
						end
					end
				end
				RoadSurface.roadSurface(pd, ctx.W / 2, nil, nil, follow)
				local geo = { pd = pd, hp = pathHelper(pd), W = ctx.W }
				table.insert(out, { geo = geo, s0 = st.s0, len = geo.hp.total, start = st.start, finish = st.finish })
			end
		end)
	end
	return out
end

-- How high road (or stretch) geo lies at plan point q, about s along it (not where it passes over or under itself there).
local function heightBy(geo: any, q: any, s: number): number
	local i = geo.hp.at(s)
	return surfaceHeight(geo, q, math.max(i - 2, 1), math.min(i + 2, #geo.hp.segs))
end

-- How high the road lies at plan point q where roads meet, sites: { { geo, s } }, each one and how far along it that is, the first of them
-- running on through: on that one, or whichever it's on (or nearest).
local function heightAmong(sites: { any }): (any) -> number
	local list: { any } = {}
	for _, site in sites do
		local hp = site.geo.hp
		-- (its pieces near there; round a loop's start, all of them)
		local lo, hi = site.s - 120, site.s + 120
		local whole = hp.closed and (lo < 0 or hi > hp.total)
		table.insert(list, {
			geo = site.geo, first = if whole then nil else (hp.at(math.max(lo, 0))), last = if whole then nil else (hp.at(math.min(hi, hp.total))),
		})
	end
	return function(q: any): number
		local best, least = list[1], math.huge
		for i, one in list do
			local off = math.max(one.geo.hp.project(q, one.first, one.last).dist - one.geo.W / 2, 0) + (if i == 1 then 0 else 0.5)
			if off < least then
				best, least = one, off
			end
		end
		return surfaceHeight(best.geo, q, best.first, best.last)
	end
end

--------------------------------------------------------------------------------
-- The ways through an intersection
--------------------------------------------------------------------------------

-- How slow a curve `radius` round makes traffic that may go `speed`.
local function curveSpeed(radius: number?, speed: number): number
	return if radius then math.min(speed, math.max(math.sqrt(SIDEWAYS * radius), SLOWEST)) else speed
end

-- The corner of place H that traffic turning right from leg `from` into leg `to` goes round, or nil.
local function cornerOf(from: any, to: any): (any, any)
	if from.ap then
		for _, c in from.ap.corners do
			if c.mSide == 1 then
				return c, from.ap
			end
		end
	elseif to.ap then
		for _, c in to.ap.corners do
			if c.sgn == -from.dirIn then
				return c, to.ap
			end
		end
	end
	return nil, nil
end

-- The line from slot a coming in to slot b going out (see joinPlace), turning `way`, and how tight it is.
local function wayThrough(from: any, a: any, to: any, b: any, way: string): (any, number?)
	local p0, d0 = placeOf(a.st)
	local p3, d3 = placeOf(b.st)
	if way == "Straight" and a.st.run.line == b.st.run.line then
		-- (right on along the same lane)
		return TrafficLines.part(a.st.run.line, a.st.u, b.st.u), nil
	elseif way == "Straight" and a.lane == b.lane then
		-- (the same lane, but it came to its stop line in a curve of its own: on along the lane from beside there)
		local L = b.st.run.line
		local u, off = TrafficLines.near(L, p0, 0, b.st.u)
		if off < 0.75 and b.st.u - u > 1 then
			return TrafficLines.part(L, u, b.st.u), nil
		end
	end
	local by = turning(d0, d3)
	local most: number? = nil
	if way == "Right" and by > 0 then
		local c = cornerOf(from, to)
		if c and c.t and c.t > 0 then
			local beta = math.acos(math.clamp(c.dirM:Dot(c.dirJ), -1, 1))
			most = (c.t * math.tan(beta / 2) + math.min(a.lane.edge, b.lane.edge)) * math.tan(math.abs(by) / 2)
		end
	elseif way == "Left" then
		-- (not before what's marked across the road it comes from is behind it, nor on over what's across the one it goes into)
		local den = d0.X * d3.Z - d0.Z * d3.X
		if math.abs(den) > 1e-3 then
			local gap = flat(p3 - p0)
			local t = (gap.X * d3.Z - gap.Z * d3.X) / den
			local u = (d0.X * gap.Z - d0.Z * gap.X) / den
			most = math.max(math.min(t - a.clear, u - b.clear), 4)
		end
	end
	return TrafficLines.bend(p0, d0, p3, d3, most)
end

-- Which of lanes `out` each of lanes `on`, going straight on, runs on into (both from the left as they're driven): its own, where its road
-- runs on through; else the same one counting from the left, wherever they lie across from each other (at a slant or in a bend the next lane
-- over is straight ahead). Where there aren't as many on either side: the row as far over as it's nearest, those past its ends into the last
-- one there. own: the road's own lanes, without those added for turning.
local function onInto(on: { any }, own: { any }, out: { any }): { [any]: any }
	local over, least = 0, math.huge
	if #own ~= #out then
		for by = math.min(#out - #on, 0), math.max(#out - #on, 0) do
			local far = 0
			for i, a in on do
				local p0, d0 = placeOf(a.st)
				local p3, d3 = placeOf(out[math.clamp(i + by, 1, #out)].st)
				local along = d0 + d3
				far += if along.Magnitude > 1e-3 then math.abs(flat(p3 - p0):Dot(rightOf(along.Unit))) else 0
			end
			if far < least - 1e-3 then
				over, least = by, far
			end
		end
	end
	local into: { [any]: any } = {}
	for i, a in on do
		local at = if #own ~= #out then i + over elseif a.role == "right" then #out else table.find(own, a) or 1
		into[a] = out[math.clamp(at, 1, #out)]
		for _, b in out do
			if b.lane == a.lane then
				into[a] = b
			end
		end
	end
	return into
end

-- Has those going into lane a out of place H go over into lane b beside it once they're through, along the road, b starting there. false:
-- the road meets another too soon for that.
local function moveOver(H: any, a: any, b: any): boolean
	local r, q = a.st.run, b.st.run
	local p, _, s = TrafficLines.at(r.line, a.st.u)
	local u, by = TrafficLines.near(q.line, p, q.u0, q.u1)
	local room = math.min(r.u1 - a.st.u, q.u1 - u)
	local far = math.min(math.max(5 * by, 16), 0.6 * room)
	if far < OVER * by then
		return false
	end
	local to = stationAt(q, u + far, NEAR)
	local _, _, s1 = TrafficLines.at(q.line, to.u)
	local pts, n = {}, math.max(math.ceil(far / 4), 6)
	for i = 0, n do
		local at = s + (s1 - s) * i / n
		local from, onto = TrafficLines.at(r.line, TrafficLines.of(r.line, at)), TrafficLines.at(q.line, TrafficLines.of(q.line, at))
		pts[i + 1] = from:Lerp(onto, smooth(i / n))
	end
	tie(a.st, to, {
		line = TrafficLines.new(pts), place = H, turn = "Join", height = heightAmong({ { geo = r.geo, s = (s + s1) / 2 - r.shift } }),
		speed = math.min(limitAt(a.lane, alongOf(a.st)), limitAt(b.lane, alongOf(to))),
	})
	return true
end

-- From one road that stops at place H to another that does a little further along the same one (see roadJoins' hubs), by leg: out into its lanes, along it, and
-- off again, not over what lies between them: a point halfway in the lane that takes, and its heading. nil: it isn't so (there's nothing between them, or
-- they're nearly across from one another); false: that road's traffic doesn't go that way.
local function between(H: any, from: any, to: any): any
	local a, b = from.ap, to.ap
	if H.ring or not (a and b) or a.j == b.j or a.major ~= b.major then
		return nil
	end
	local dir = if b.sJ > a.sJ then 1 else -1
	-- (the corner of ap toward the other one, and how far along that road it lets go of its edge)
	local function edge(ap: any, sgn: number): (any, number?)
		for _, c in ap.corners do
			if c.sgn == sgn then
				return c, alongBy(ap.major, ap, if c.slip and c.markJ then c.markJ else c.tJ)
			end
		end
		return nil, nil
	end
	local c1, a1 = edge(a, dir)
	local c2, b1 = edge(b, -dir)
	if not (a1 and b1) or c1.between or c2.between or (b1 - a1) * dir < (if a.side == b.side then -0.5 else 1) then
		return nil
	end
	local q = a.major.hp.point((a1 + b1) / 2)
	for _, leg in H.legs do
		if not leg.ap and leg.dirIn == dir and #leg.arr > 0 then
			-- (the lane on the side it turns off to, of its own ones)
			local own: any = nil
			for _, lane in leg.arr do
				own = if lane.role == nil and (own == nil or b.side == dir) then lane else own
			end
			own = own or leg.arr[1]
			local L = own.st.run.line
			local p, d = TrafficLines.at(L, (TrafficLines.near(L, q, own.st.u, L.total)))
			return { p = p, d = unit(d) }
		end
	end
	return false
end

-- Ties the lanes coming in to place H to those going out (H.legs: { road, ctx, dirIn (the way its traffic coming in goes along it), side
-- ("lo", "hi": the road running through, before it and after; "ap": one stopping there), ap, arr, dep (its lanes coming in and going out,
-- from the left as they're driven: { lane, st (the station at this end), role ("left", "right": one added for turning), clear (how much of
-- the way from there is still before the crossing itself) }), turn ({ left, right }: how many of its own lanes turn) }).
local function joinPlace(H: any)
	local round = H.ring
	local fed: { any } = {}
	H.fed = fed
	local function link(from: any, a: any, to: any, b: any, way: string)
		local at = table.find(to.dep, b) or 1
		-- (a tight corner right where the lane out starts: into it a little further on)
		local p0, d0 = placeOf(a.st)
		local p3, d3 = placeOf(b.st)
		local by = math.abs(turning(d0, d3))
		if way ~= "Straight" and by > math.rad(35) and by < math.rad(150) then
			local gap = flat(p3 - p0)
			local u = (d0.X * gap.Z - d0.Z * gap.X) / (d0.X * d3.Z - d0.Z * d3.X)
			local short = TIGHT * math.tan(by / 2) - u
			if short > 0.5 then
				local st = stationAt(b.st.run, b.st.u + math.min(short, 0.4 * (b.st.run.u1 - b.st.u)), 1)
				b = table.clone(b)
				b.st = st
			end
		end
		local line, radius = nil, nil
		local mid = between(H, from, to)
		if mid then
			local first, r1 = TrafficLines.bend(p0, d0, mid.p, mid.d)
			local after, r2 = TrafficLines.bend(mid.p, mid.d, placeOf(b.st))
			line, radius = TrafficLines.joined(first, after), math.min(r1 or math.huge, r2 or math.huge)
		else
			line, radius = wayThrough(from, a, to, b, way)
		end
		local turn = way
		if round then
			turn = if from.ap and to.ap then way elseif from.ap then "Enter" elseif to.ap then "Exit" else "Straight"
		end
		tie(a.st, b.st, {
			line = line, place = H, turn = turn, height = H.height,
			speed = curveSpeed(radius, math.min(limitAt(a.lane, alongOf(a.st)), limitAt(b.lane, alongOf(b.st)))),
		})
		table.insert(fed, { from = from, a = a, to = to, b = b, way = way, at = at, beside = if mid and to.ap.side == from.ap.side then true else nil })
	end
	-- (out of lanes `list`, those cars use, or, bus: a bus lane if there is one)
	local function usable(list: { any }, bus: boolean): { any }
		local out = {}
		for _, b in list do
			if (b.lane.kind == "Bus") == bus then
				table.insert(out, b)
			end
		end
		return if #out > 0 then out else list
	end
	for _, from in H.legs do
		if #from.arr == 0 then
			continue
		end
		local _, heading = placeOf(from.arr[1].st)
		local exits: { any } = {}
		local straight: any = nil
		for _, to in H.legs do
			if to ~= from and #to.dep > 0 then
				local _, away = placeOf(to.dep[1].st)
				local mid = between(H, from, to)
				if mid == false then
					continue
				end
				-- (back beside where it came from: by the way it goes along the other road)
				local by = math.deg(turning(heading, if mid and to.ap.side == from.ap.side then mid.d else away))
				local on = (from.side ~= "ap" and to.side ~= "ap") or (from.ap and to.ap and from.ap.j == to.ap.j and not round)
				local e = { leg = to, by = by, way = if on then "Straight" elseif by > 0 or round then "Right" else "Left" }
				straight = if on then e else straight
				table.insert(exits, e)
			end
		end
		if not straight and not round then
			for _, e in exits do
				if math.abs(e.by) < 30 and (not straight or math.abs(e.by) < math.abs(straight.by)) then
					straight = e
				end
			end
			if straight then
				straight.way = "Straight"
			end
		end
		local has: any = {}
		for _, e in exits do
			has[e.way] = true
		end
		-- (which ways each lane goes: those added for turning just that way; its own by its arrows, or the outer ones turning too)
		local own, ways = {}, {}
		for _, a in from.arr do
			if a.role == "left" then
				ways[a] = if has.Left then { Left = true } else { Straight = has.Straight, Right = not has.Straight }
			elseif a.role == "right" then
				ways[a] = if has.Right then { Right = true } else { Straight = has.Straight, Left = not has.Straight }
			else
				table.insert(own, a)
			end
		end
		local nLeft, nRight = from.turn.left, from.turn.right
		nLeft = if has.Left then math.min(nLeft, #own) else 0
		nRight = if has.Right then math.min(nRight, #own - nLeft) else 0
		local cars = {}
		for _, a in own do
			if a.lane.kind ~= "Bus" then
				table.insert(cars, a)
			end
		end
		for k, a in own do
			local w: any = {}
			if round then
				-- (onto a roundabout from any lane; round it in any, and off it: not round again where there's but one way off)
				w = { Right = true, Straight = has.Straight and not (H.only and has.Right) }
			elseif k <= nLeft then
				w.Left = true
			elseif k > #own - nRight then
				w.Right = true
			else
				local line = if a.lane.kind == "Bus" then { a } else cars
				local i = table.find(line, a) or 1
				w.Straight = has.Straight
				-- (no way straight on: half of them each way, one in the middle either)
				w.Left = has.Left and not from.addsLeft and nLeft == 0 and i <= (if has.Straight then 1 else math.ceil(#line / 2))
				w.Right = has.Right and not from.addsRight and nRight == 0 and i > (if has.Straight then #line - 1 else math.floor(#line / 2))
				if not (w.Straight or w.Left or w.Right) then
					w.Left, w.Right = has.Left, has.Right
				end
			end
			ways[a] = w
		end
		local turningLeft, turningRight = {}, {}
		for _, a in from.arr do
			if ways[a].Left then
				table.insert(turningLeft, a)
			end
			if ways[a].Right then
				table.insert(turningRight, 1, a)
			end
		end
		for _, a in from.arr do
			for _, e in exits do
				if not ways[a][e.way] then
					continue
				end
				local out = usable(e.leg.dep, a.lane.kind == "Bus")
				if e.way == "Straight" then
					local bus = a.lane.kind == "Bus"
					local on, all = {}, {}
					for _, o in from.arr do
						if (o.lane.kind == "Bus") == bus then
							if ways[o].Straight then
								table.insert(on, o)
							end
							if not o.role then
								table.insert(all, o)
							end
						end
					end
					link(from, a, e.leg, onInto(on, all, out)[a] or out[1], "Straight")
				else
					-- (each into its own, counting from the side it turns to; from a road of one lane, or onto a roundabout, the last of
					-- them into any of those further over too: so it can get where only those go)
					local turners = if e.way == "Left" then turningLeft else turningRight
					local k = table.find(turners, a) or 1
					local last = if k == #turners and (if round then from.ap ~= nil else #own == 1) then #out else k
					for i = math.min(k, #out), math.max(math.min(last, #out), math.min(k, #out)) do
						link(from, a, e.leg, out[if e.way == "Left" then i else #out + 1 - i], e.way)
					end
				end
			end
		end
		-- (no way on at all: back the way it came)
		if #exits == 0 and #from.dep > 0 then
			for _, a in from.arr do
				if #a.st.to == 0 then
					link(from, a, from, from.dep[1], "UTurn")
				end
			end
		end
	end
	-- (lanes going out nothing leads to yet: from whoever goes into the one nearest it)
	for _, to in H.legs do
		-- (those going into one do a little further on, some of them: it starts there, where nothing else goes into it before)
		local function starts(b: any): boolean
			local r = b.st.run
			local later: any = nil
			for _, st in if b.st.fed then {} else r.stations do
				later = if st.fed and (not later or st.u < later.u) then st else later
			end
			if later then
				r.u0, r.first, b.st = later.u, later, later
				for k = #r.stations, 1, -1 do
					if r.stations[k].u < later.u - 1e-6 then
						table.remove(r.stations, k)
					end
				end
			end
			return b.st.fed
		end
		local empty: { number } = {}
		for i, b in to.dep do
			if not starts(b) then
				table.insert(empty, i)
			end
		end
		-- (the nearest to one that is first: the next from there)
		while #empty > 0 do
			local best: any, which, least = nil, 1, math.huge
			for k, i in empty do
				local b = to.dep[i]
				for _, f in fed do
					if f.to == to and (f.b.lane.kind == "Bus") == (b.lane.kind == "Bus" and f.b.lane.kind == "Bus") then
						local far = math.abs(f.at - i) + (if f.way == "Straight" then 0 else 0.5)
						if far < least then
							best, which, least = f, k, far
						end
					end
				end
			end
			if not best then
				break
			end
			local i = table.remove(empty, which) :: number
			local b = to.dep[i]
			-- (going straight on, each keeps its lane till it's through)
			if best.way == "Straight" and moveOver(H, best.b, b) then
				table.insert(fed, { from = best.from, a = best.a, to = to, b = b, way = best.way, at = i })
			else
				link(best.from, best.a, to, b, best.way)
			end
			starts(b)
		end
	end
end

--------------------------------------------------------------------------------
-- A road's lanes, between the places it meets others
--------------------------------------------------------------------------------

-- The lanes of road id, laid out in runs between the places on it (P.places: every place roads meet at, by the way in; see placesOn), its
-- ends left open (P.open).
local function layRoad(N: any, P: any, id: string)
	local ctx = N.ctx(id)
	local rec = N.recs[id]
	local mine = P.roads[id]
	local list = lanesOf(ctx, P.opts)
	local lanes: { any } = {}
	for i, l in list do
		lanes[i] = {
			road = id, index = l.index, dir = l.dir, kind = l.kind, x = l.x, speed = mine.enter[l.dir] or mine.speed, limits = mine.limits[l.dir],
			loop = ctx.hp.closed, runs = {},
			edge = ctx.W / 2 - l.dir * l.x,
		}
	end
	mine.ctx, mine.lanes, mine.added = ctx, lanes, {}
	local total = ctx.hp.total
	mine.stretches = stretchesOf(N, id, ctx)
	for _, st in mine.stretches do
		local geo, len = st.geo, st.len
		local function height(q: any, s: number?): number
			return heightBy(geo, q, (s or st.s0) - st.s0)
		end
		-- the places along it, in its own distances
		local here: { any } = {}
		for _, H in mine.places do
			local middle = (H.lo + H.hi) / 2
			for _, lap in if st.loop then { -math.floor(middle / total) * total } elseif ctx.hp.closed then { -total, 0, total } else { 0 } do
				local mid = middle + lap - st.s0
				if mid >= 0 and mid < len then
					H.main = { geo = geo, s = mid }
					table.insert(here, { H = H, lo = H.lo + lap - st.s0, hi = H.hi + lap - st.s0 })
				end
			end
		end
		table.sort(here, function(a: any, b: any): boolean
			return a.lo < b.lo
		end)
		-- (round a loop with any: from the middle of the first, once round)
		local from, to = 0, len
		if st.loop and #here > 0 then
			from = (here[1].lo + here[1].hi) / 2
			to = from + len
			table.insert(here, { H = here[1].H, lo = here[1].lo + len, hi = here[1].hi + len, again = true })
		end
		-- its ends, and each side of every place on it: { at, leg } or { at, open }
		local marks: { any } = {}
		local bays: { any } = {}
		local function legOf(H: any, side: string, dirIn: number, ap: any?): any
			for _, leg in H.legs do
				if leg.road == id and leg.side == side and leg.ap == ap then
					return leg
				end
			end
			local turns = if ap then ap.j.turn and ap.j.turn[id] else nil
			if not ap then
				for _, a in H.aps do
					turns = turns or (a.j.turn and a.j.turn[a.major.rec.id])
				end
			end
			local t = turns and turns[dirIn]
			-- (No Turn On Red: kept with the way in, whether or not it has turn lanes: see RoadJoins)
			local noRed = false
			for _, a in if ap then { ap } else H.aps do
				local kept = if type(rec.turns) == "table" and a.j.keys then a.j.keys[rec.id] else nil
				local raw = if kept then rec.turns[kept .. (if dirIn > 0 then "+" else "-")] else nil
				noRed = noRed or (type(raw) == "table" and raw.noRed == true)
			end
			local leg = {
				road = id, ctx = ctx, side = side, dirIn = dirIn, ap = ap, arr = {}, dep = {}, noRed = if noRed then true else nil,
				turn = { left = if t and not t.added then t.left else 0, right = if t and not t.added then t.right else 0 },
			}
			table.insert(H.legs, leg)
			return leg
		end
		-- (what's marked across it at a place: how deep the crosswalk is, and its stop line)
		local function acrossAt(H: any): (number, number)
			local set, walks = rec.settings, false
			for _, ap in H.aps do
				walks = walks or walksAt(set, ap.minor, ctx)
			end
			return if walks and not ctx.roundabout then Street.walkDepth(set) else 0,
				if get(set, "StopLines") == "All Approaches" and not ctx.template and not ctx.roundabout
					then get(set, "StopLineGap") + get(set, "StopLineWidth")
					else 0
		end
		-- (lanes added for turning on the way in dir at `edge`, w[side] studs each side: as wide as that back to reach[side] before it, narrowing
		-- over `ratio` times as far as that is wide; and across the place there back to nothing, by far)
		local function bay(leg: any, dir: number, w: any, lanes2: any, edge: number, reach: any, ratio: number, far: number)
			local add = addedLanes(ctx, dir, w, lanes2)
			leg.addsLeft, leg.addsRight, leg.wider, leg.added = #add.left > 0, #add.right > 0, w, { lanes = lanes2, by = add.by }
			local full = { [1] = edge - dir * reach[1], [-1] = edge - dir * reach[-1] }
			table.insert(bays, {
				leg = leg, dir = dir, w = w, add = add, edge = edge, full = full, far = far,
				taper = { [1] = full[1] - dir * math.max(ratio * w[1], 0.1), [-1] = full[-1] - dir * math.max(ratio * w[-1], 0.1) },
				-- (which side its left turn lanes widen it on: with the lanes going on past them, the one its traffic's on)
				leftSide = if lanes2.keep then dir else -dir,
			})
		end
		local function wayIn(ap: any?, at: number, e: string): any
			local H = ap and P.byWay[ap]
			if not H then
				return { at = at, open = if rec.roundabout or st.loop then nil else e }
			end
			local dirIn = (ap :: any).dirIn
			local leg = legOf(H, "ap", dirIn, ap)
			table.insert(H.geos, { geo = geo, s = at })
			-- (what's at its other end has half of it)
			local m = marksAt(ap, geo.hp.total * (if (if e == "start" then st.finish else st.start) then 0.5 else 1) - 1)
			leg.walk, leg.stop = m.walk, m.stop
			if (ap :: any).bay then
				local a = ap :: any
				local reach = m.back + m.walk + m.stop + a.bayLength
				reach = if m.reach then math.max(reach, m.reach + 2) else reach
				local slip = reach
				for _, c in a.corners do
					if c.slip == "minor" then
						slip = math.max(slip, (flat(c.tM) - flat(a.e)):Dot(-a.dIn) + 1)
					end
				end
				bay(leg, dirIn, { [1] = a.bay[dirIn] or 0, [-1] = a.bay[-dirIn] or 0 }, a.bayLanes, at, { [dirIn] = slip, [-dirIn] = reach },
					a.bayRatio, at)
			end
			return { at = at, leg = leg, waits = function(x: number): (number, number)
				return waitsAt(m, x)
			end }
		end
		table.insert(marks, if st.loop then { at = from } else wayIn(st.start, 0, "start"))
		for _, h in here do
			local walk, stop = acrossAt(h.H)
			-- (how far before it traffic waits, and how far past it it's out of the way)
			local function waits(dir: number): (number) -> (number, number)
				local at, k = legMarks(ctx, h.H, dir)
				local edge = if dir > 0 then h.H.lo else h.H.hi
				-- (none where they'd reach past the end of the road)
				local far = at + h.lo - h.H.lo - dir * (walk + stop + math.abs(k) * ctx.W / 2)
				local walk, stop = walk, stop
				if not st.loop and (far < 0 or far > len) then
					walk, stop = 0, 0
				end
				-- (`deep` before those marks begin: how far before the place's edge that is, in the lane x out)
				local function back(x: number, deep: number): number
					local s = at + k * x - dir * deep
					return dir * (edge - (if ctx.roundabout then s else laidAt(ctx, s, x, at)))
				end
				return function(x: number): (number, number)
					return back(x, walk + stop) + BEFORE, back(x, walk) + 1
				end
			end
			local lo = { at = h.lo, leg = legOf(h.H, "lo", 1), waits = waits(1) }
			local hi = { at = h.hi, leg = legOf(h.H, "hi", -1), waits = waits(-1), across = lo }
			for _, m in { lo, hi } do
				m.leg.walk, m.leg.stop = walk, stop
			end
			for _, ap in if h.again then {} else h.H.aps do
				for dir, mb in ap.j.majorBay or {} do
					local leg = if dir > 0 then lo.leg else hi.leg
					if not (leg.addsLeft or leg.addsRight) and mb.lanes then
						local reach = walk + stop + 1 + mb.length
						local slip = reach
						for _, a in h.H.aps do
							for _, c in a.corners do
								if c.slip == "major" and c.sgn == -dir then
									slip = math.max(slip, dir * ((if dir > 0 then h.H.lo else h.H.hi) - alongBy(ctx, a, c.tJ)) + 1)
								end
							end
						end
						bay(leg, dir, { [1] = mb.w[1] or 0, [-1] = mb.w[-1] or 0 }, mb.lanes, if dir > 0 then h.lo else h.hi,
							{ [dir] = slip, [-dir] = reach }, mb.ratio, if dir > 0 then h.hi else h.lo)
					end
				end
			end
			if h.again then
				table.insert(marks, lo)
			elseif st.loop and h == here[1] then
				marks = { hi }
			else
				table.insert(marks, lo)
				table.insert(marks, hi)
			end
		end
		if not st.loop then
			table.insert(marks, wayIn(st.finish, len, "finish"))
		end
		-- each lane's line, moving over where turn lanes are added: as the road widens for them, on `side` of it; where that's sharp for how far it
		-- moves (by), a little sooner and later too, easing over
		local function over(b: any, side: number, by: number): (number, number)
			local from, to = b.taper[side], b.full[side]
			local more = math.max(OVER * math.abs(by) - math.abs(to - from), 0)
			from -= b.dir * 0.35 * more
			to += b.dir * 0.65 * more
			local least = b.edge - b.dir * 2
			return from, if b.dir > 0 then math.max(math.min(to, least), from + 0.1) else math.min(math.max(to, least), from - 0.1)
		end
		local function eased(f: number, by: number, along: number): number
			f = math.clamp(f, 0, 1)
			return f + (smooth(f) - f) * math.clamp((math.abs(by / along) - 0.12) / 0.15, 0, 1)
		end
		local function xOf(x: number): (number) -> number
			local moves = {}
			for _, b in bays do
				local by = b.add.by(x)
				if by ~= 0 then
					local from, to = over(b, if by > 0 then 1 else -1, by)
					table.insert(moves, { b = b, by = by, from = from, to = to })
				end
			end
			return function(s: number): number
				local at = x
				for _, m in moves do
					local b = m.b
					local here = if st.loop then b.edge + ((s - b.edge + len / 2) % len - len / 2) else s
					local past = (here - b.edge) * b.dir
					-- (and back again across the place there)
					at += m.by * (if past > 0
						then (if b.far == b.edge then 1 else 1 - smooth(past / math.max((b.far - b.edge) * b.dir, 0.1)))
						else eased((here - m.from) / (m.to - m.from), m.by, m.to - m.from))
				end
				return at
			end
		end
		local moving: { any } = {}
		for _, b in bays do
			for _, lap in if st.loop then { 0, len, -len } else { 0 } do
				for _, side in { 1, -1 } do
					if b.w[side] > 0.05 then
						local from, to = over(b, side, b.w[side])
						table.insert(moving, { from + lap, to + lap })
					end
				end
				table.insert(moving, { b.edge + lap, b.far + lap })
			end
		end
		local lines: { [any]: any } = {}
		local first, last = marks[1], marks[#marks]
		for _, lane in lanes do
			lines[lane] = TrafficLines.lane(geo, xOf(lane.x), if first.leg and not st.loop then from - pastEnd(ctx.W) else from,
				if last.leg and not st.loop then to + pastEnd(ctx.W) else to, lane.dir, moving, st.s0, st.loop)
		end
		-- the runs between them
		local function run(lane: any, L: any, a: any, b: any, xAt: (number) -> number, role: string?)
			local x0, x1 = xAt(a.at), xAt(b.at)
			local function inset(m: any, arriving: boolean): number
				if m.leg then
					local wait, clear = m.waits(if arriving then x1 else x0)
					return if arriving then wait else clear
				end
				return if m.open and not arriving and mine.joined[m.open] then 4 else 0
			end
			local first, last = inset(a, false), inset(b, true)
			local room = math.abs(b.at - a.at)
			local f = if first + last > room - 1 then math.max(room - 1, 0) / (first + last) else 1
			local s0, s1 = a.at + lane.dir * first * f, b.at - lane.dir * last * f
			local u0, u1 = TrafficLines.of(L, s0 + st.s0), TrafficLines.of(L, s1 + st.s0)
			if b.leg and not st.loop and s1 > 0 and s1 < geo.hp.total then
				local p, sg = geo.hp.point(s1)
				local q = p + unit(sg.r) * x1
				L, u1 = upTo(L, u0, u1, Vector3.new(q.X, heightBy(geo, q, s1), q.Z), unit(sg.d) * lane.dir, s1 + st.s0)
			end
			local r = newRun(lane, L, u0, u1, height)
			r.geo, r.shift = geo, st.s0
			-- (at the very start of a loop's line, that's its end)
			if st.loop and r.u1 <= r.u0 then
				r.u1 = L.total
			end
			local one, two = stationAt(r, r.u0, 0), stationAt(r, r.u1, 0)
			r.first, r.last = one, two
			if a.leg and not role then
				table.insert(a.leg.dep, { lane = lane, st = one, x = x0, clear = first * f })
			elseif a.open then
				P.open(id, a.open, "dep", lane, one)
			end
			if b.leg then
				table.insert(b.leg.arr, { lane = lane, st = two, x = x1, role = role, clear = last * f - BEFORE })
			elseif b.open then
				P.open(id, b.open, "arr", lane, two)
			end
			return r
		end
		if st.loop and #here == 0 then
			for _, lane in lanes do
				local L = lines[lane]
				local r = newRun(lane, L, 0, L.total, height)
				r.geo, r.round = geo, true
				r.first = stationAt(r, 0, 0)
				r.last = r.first
				r.first.fed = true
			end
		end
		for i = 1, #marks - 1 do
			local A, B = marks[i], marks[i + 1]
			-- (a bit of road sticking out past a place it meets others at goes nowhere)
			local stub = B.at - A.at < STUB
				and ((A.open and not mine.joined[A.open] and B.leg) or (B.open and not mine.joined[B.open] and A.leg))
			if stub or B.across == A or B.at - A.at < 0.5 then
				continue
			end
			local through: { [any]: any } = {}
			for _, lane in lanes do
				local a, b = if lane.dir > 0 then A else B, if lane.dir > 0 then B else A
				through[lane] = run(lane, lines[lane], a, b, xOf(lane.x))
			end
			-- the lanes added for turning at either end, each parting from the one beside it
			for _, b in bays do
				local M = if b.dir > 0 then B else A
				if M.leg ~= b.leg then
					continue
				end
				local own: { any } = {}
				for _, lane in lanes do
					if lane.dir == b.dir then
						table.insert(own, lane)
					end
				end
				if b.dir < 0 then
					for k = 1, #own // 2 do
						own[k], own[#own + 1 - k] = own[#own + 1 - k], own[k]
					end
				end
				if #own == 0 then
					continue
				end
				local besides, sides = { left = own[1], right = own[#own] }, { left = b.leftSide, right = b.dir }
				-- (all that part from one lane do so at the same spot: where the first of them starts to, or that lane itself starts to move over)
				local froms: { [any]: number } = {}
				local function startsBy(beside: any, side: number, by: number)
					local from, first = over(b, side, by), froms[beside]
					froms[beside] = if not first then from elseif b.dir > 0 then math.min(first, from) else math.max(first, from)
				end
				for role, beside in besides do
					for _, x in b.add[role] do
						startsBy(beside, sides[role], x - beside.x)
					end
					local by = b.add.by(beside.x)
					if by ~= 0 then
						startsBy(beside, if by > 0 then 1 else -1, by)
					end
				end
				for _, role in { "left", "right" } do
					local beside, side = besides[role], sides[role]
					for k, x in b.add[role] do
						local lane = {
							road = id, index = #own + #mine.added + 1, dir = b.dir, kind = "Car", x = x, speed = mine.enter[b.dir] or mine.speed,
							limits = mine.limits[b.dir], loop = ctx.hp.closed, runs = {},
							edge = ctx.W / 2 + (b.w[b.dir] or 0) - b.dir * x, turns = role, added = true,
						}
						table.insert(mine.added, lane)
						-- (from where the lane beside it starts to move over, or as far back as that goes, over into its own)
						local by = through[beside]
						local _, _, first = TrafficLines.at(by.line, by.u0)
						local begin = first - st.s0 + b.dir * 0.5
						local _, to = over(b, side, x - beside.x)
						local start = if b.dir > 0 then math.max(froms[beside], begin) else math.min(froms[beside], begin)
						-- (that lane may be on its way over already there, where the road widens right after another intersection: from where it is)
						local x0 = xOf(beside.x)(start)
						local move = x - x0
						-- (then its own line lies back on road that's there: it needn't wait for more)
						local back = math.abs(x0 - beside.x) > 0.05 and move * side < 0
						to = if back then start else to
						local least = math.min((if back then 2 else 1) * OVER * math.abs(move), 0.7 * math.abs(M.at - start))
						local full = if b.dir > 0 then math.max(to, start + math.max(least, 1)) else math.min(to, start - math.max(least, 1))
						local function x2(s: number): number
							return x0 + move * eased((s - start) / (full - start), move, full - start)
						end
						local on = M.at + b.dir * pastEnd(ctx.W)
						local L = TrafficLines.lane(geo, x2, math.min(start, on), math.max(start, on), b.dir, { { start, full } }, st.s0)
						local begins = { at = start + b.dir * math.min(8, math.abs(full - start) / 2) }
						local r = run(lane, L, begins, M, x2, role)
						local at = stationAt(by, TrafficLines.of(by.line, start + st.s0), 1)
						if at ~= by.last then
							tie(at, r.first)
						end
						lane.order = k
					end
				end
			end
		end
	end
end

-- What a stop or yield sign by the way in to place H along leg has its traffic do ("Stop", "Yield"; nil: none stands there): one for that
-- traffic, from SIGN studs before where it stops to a little past that; or one put for that intersection (see Signs), however far before its
-- line it had to stand. The last of them.
local function signBy(P: any, H: any, leg: any): string?
	local outer = leg.arr[#leg.arr]
	local best: any, least = nil, math.huge
	for _, sign in if outer then P.roads[leg.road].signs else {} do
		local before = (alongOf(outer.st) - sign.s) * leg.dirIn
		local mine = sign.dir == leg.dirIn and before > (if sign.to then -30 else -10) and before < (if sign.to then 3 * SIGN else SIGN)
		if mine and sign.to then
			mine = false
			for _, other in H.aps do
				mine = mine or table.find(sign.to, P.owner[other.minor.rec.id] or other.minor.rec.id) ~= nil
					or table.find(sign.to, P.owner[other.major.rec.id] or other.major.rec.id) ~= nil
			end
		end
		if mine and math.abs(before) < least then
			best, least = sign.kind, math.abs(before)
		end
	end
	return best
end

-- Puts the lanes at each leg of place H in order from the left, as they're driven, and says where its traffic stops, and for whom: by the signs
-- there (then the road running through goes first where it has none, whatever's painted on it), or else by the lines.
local function settlePlace(P: any, H: any)
	local geos = { H.main }
	table.move(H.geos, 1, #H.geos, #geos + 1, geos)
	H.height = heightAmong(geos)
	local signs: { [any]: string } = {}
	for _, leg in H.legs do
		local dir = leg.dirIn
		local function side(list: { any }, way: number)
			table.sort(list, function(a: any, b: any): boolean
				return a.x * way < b.x * way
			end)
		end
		side(leg.arr, dir)
		side(leg.dep, -dir)
		signs[leg] = signBy(P, H, leg)
	end
	for _, leg in H.legs do
		local set = leg.ctx.rec.settings
		local control = "Free"
		if leg.ap then
			control = if H.ring or get(set, "StopLines") == "None" or leg.ctx.template then "Yield" else "Stop"
		elseif not H.ring and not leg.ctx.template and get(set, "StopLines") == "All Approaches" and not next(signs) then
			control = "Stop"
		end
		control = signs[leg] or control
		for _, a in leg.arr do
			a.st.kind, a.st.control, a.st.place, a.st.noRed = "Stop", control, H, leg.noRed
		end
	end
end

--------------------------------------------------------------------------------
-- Slip lanes
--------------------------------------------------------------------------------

-- Where the yield line across the slip lane round corner c of ap (shape: its island, see Plan2.slipShape) lies, as an angle round the middle of
-- its curve, and which way round traffic goes there (1 or -1).
local function yieldOf(ap: any, c: any, shape: any): (number, number)
	local set = ap.minor.rec.settings
	local function wrapped(a: number): number
		return (a + math.pi) % (2 * math.pi) - math.pi
	end
	local function angleOf(q: any): number
		return math.atan2(q.Z - shape.o.Z, q.X - shape.o.X)
	end
	local a0, depth = angleOf(shape.entry.q), get(set, "CrosswalkWidth")
	local sweep = wrapped(angleOf(shape.exit.q) - a0)
	local cross = if walksAt(set, ap.minor, ap.major) and Stretches.cornerWalk(ap, c) then Plan2.slipCrossing(ap, c, depth) else nil
	return a0 + sweep * Plan2.slipYield(shape, sweep, depth, if cross then wrapped(cross - a0) / sweep else nil), math.sign(sweep)
end

-- Slip lanes round an intersection's islands (see SlipLanes), for traffic turning right there: a lane of its own from beside where it
-- leaves the road, round behind the island, giving way at its yield line, and on into the other road.
local function slipWays(P: any, H: any)
	for _, from in H.legs do
		if #from.arr == 0 then
			continue
		end
		for _, to in H.legs do
			local c, ap = cornerOf(from, to)
			local kind = if from.ap then "minor" else "major"
			if to == from or #to.dep == 0 or not c or c.slip ~= kind then
				continue
			end
			local _, heading = placeOf(from.arr[1].st)
			local _, away = placeOf(to.dep[1].st)
			local by = turning(heading, away)
			if by <= 0.1 or (from.ap and to.ap and from.ap.j == to.ap.j) then
				continue
			end
			local shape = Plan2.slipShape(ap, c)
			if not shape then
				continue
			end
			-- those turning there: the lanes added for it, its own that do, or its outer one
			local turners: { any } = {}
			for i = #from.arr, 1, -1 do
				local a = from.arr[i]
				if a.role == "right" or (not from.addsRight and #from.arr - i < math.max(from.turn.right, 1) and a.lane.kind ~= "Bus") then
					table.insert(turners, a)
				end
			end
			local deps = {}
			for i = #to.dep, 1, -1 do
				if to.dep[i].lane.kind ~= "Bus" then
					table.insert(deps, to.dep[i])
				end
			end
			deps = if #deps > 0 then deps else to.dep
			local yields, goes = yieldOf(ap, c, shape)
			for k, a in turners do
				local b = deps[math.min(k, #deps)]
				local wide = (shape.Ri - shape.rho) / #turners
				local R = shape.rho + (k - 0.5) * wide
				local _, d0 = placeOf(a.st)
				local _, d3 = placeOf(b.st)
				local rFrom, rTo = a.st.run, b.st.run
				-- (round behind the island: its points, and the way it runs at each)
				local arc, ways = {}, {}
				local n = math.max(math.ceil(by / math.rad(5)), 2)
				local out0 = -rightOf(d0) * R
				for i = 0, n do
					local turned = CFrame.Angles(0, -by * i / n, 0)
					arc[i + 1], ways[i + 1] = flat(shape.o) + flat(turned * out0), unit(turned * d0)
				end
				-- (from the lane into it, and out of it into the other: each far enough before it, or after, to ease over)
				local function eases(p: any, d: any, q: any, room: number): boolean
					local gap = flat(q - p)
					return gap:Dot(d) >= room + 2 * math.abs(gap:Dot(rightOf(d)))
				end
				local u1, off1 = TrafficLines.near(rFrom.line, arc[1], rFrom.u0, rFrom.line.total)
				local uA = math.clamp(u1 - math.max(10, 3 * off1), rFrom.u0, rFrom.u1)
				local pA, dA = TrafficLines.at(rFrom.line, uA)
				local first = 1
				while first < n // 2 and not eases(pA, dA, arc[first], 4) do
					first += 1
				end
				-- (from further back, or to further round it, where that curve would be tighter than the one behind the island: as on a bend)
				local into, tight = TrafficLines.bend(pA, dA, arc[first], ways[first])
				local widest, from0, first0 = tight or math.huge, uA, first
				for back = 0, 24, 8 do
					local u = math.max(from0 - back, rFrom.u0)
					local p, d = TrafficLines.at(rFrom.line, u)
					for i = first0, n // 2 do
						if widest < R and eases(p, d, arc[i], 4) then
							local line, radius = TrafficLines.bend(p, d, arc[i], ways[i])
							if (radius or math.huge) > widest + 1 then
								into, widest, uA, first = line, radius or math.huge, u, i
							end
						end
					end
				end
				local u2, off2 = TrafficLines.near(rTo.line, arc[n + 1], 0, rTo.u1)
				local uB = math.clamp(u2 + math.max(12, 3 * off2), rTo.u0, rTo.u1)
				local pB, dB = TrafficLines.at(rTo.line, uB)
				local last = n + 1
				while last > first + 1 and last > n // 2 + 1 and not eases(-pB, dB, -arc[last], 4) do
					last -= 1
				end
				local round = table.move(arc, first, last, 1, {})
				local lane = {
					road = from.road, index = 90 + k, dir = from.dirIn, kind = "Car", x = a.lane.x,
					speed = curveSpeed(R, limitAt(a.lane, alongOf(a.st))),
					runs = {}, edge = 0, turns = "right", added = true,
				}
				table.insert(P.roads[from.road].added, lane)
				local L = TrafficLines.joined(into, TrafficLines.new(round))
				-- (giving way just before the yield line)
				local ang = yields - goes * (0.5 + BEFORE) / R
				local stop = TrafficLines.near(L, shape.o + Vector3.new(math.cos(ang), 0, math.sin(ang)) * R)
				stop = if stop > into.total + 2 and stop < L.total - 1 then stop else L.total
				local r = newRun(lane, L, math.min(6, into.total / 2), stop, H.height)
				r.first, r.last = stationAt(r, r.u0, 0), stationAt(r, r.u1, 0)
				local place = P.newPlace(H.key .. "/" .. from.road .. from.side .. from.dirIn)
				r.last.kind, r.last.control, r.last.place = "Stop", "Yield", place
				-- (a lane that only turns there goes no further; another's carries on)
				if a.role == "right" or from.turn.right > 0 then
					rFrom.u1 = uA
					for i = #rFrom.stations, 1, -1 do
						if rFrom.stations[i].u > uA + 1e-6 then
							table.remove(rFrom.stations, i)
						end
					end
					rFrom.last = stationAt(rFrom, uA, 0)
					tie(rFrom.last, r.first)
					a.gone = true
				else
					tie(stationAt(rFrom, uA, 1), r.first)
				end
				local out = TrafficLines.bend(arc[last], ways[last], pB, dB)
				out = if stop < L.total then TrafficLines.joined(TrafficLines.part(L, stop, L.total), out) else out
				tie(r.last, stationAt(rTo, uB, NEAR), {
					line = out, place = place, turn = "Merge", height = H.height, speed = math.min(lane.speed, b.lane.speed),
				})
			end
			from.slipped = true
		end
		if from.slipped then
			for i = #from.arr, 1, -1 do
				if from.arr[i].gone then
					table.remove(from.arr, i)
				end
			end
			from.addsRight, from.turn.right = true, 0
		end
	end
end

--------------------------------------------------------------------------------
-- Ramps
--------------------------------------------------------------------------------

-- The lane of road `mine` running the way tau along its side `side` that's nearest that edge: where a ramp's traffic comes from, or goes.
local function outerLane(mine: any, side: number, tau: number): any
	local best: any = nil
	for _, lane in mine.lanes or {} do
		if lane.dir == tau and lane.kind ~= "Bus" and (not best or side * lane.x > side * best.x) then
			best = lane
		end
	end
	return best
end
-- The station on that lane s along its road (or as near as one of its runs gets to that: after it, for traffic coming in; before it).
local function stationOn(lane: any, s: number, after: boolean, total: number?): any
	local best: any, least, bestU = nil, math.huge, 0
	for _, r in lane.runs do
		for _, lap in if total then { 0, total, -total } else { 0 } do
			local u = TrafficLines.of(r.line, s + lap)
			local _, _, at = TrafficLines.at(r.line, math.clamp(u, r.u0, r.u1))
			local by = (at - s - lap) * lane.dir
			-- (a little either way will do; past an intersection, the run on the right side of it)
			local far = math.abs(by) + (if (after and by < -1) or (not after and by > 1) then 1000 else 0)
			if far < least then
				best, least, bestU = r, far, u
			end
		end
	end
	return if best and least < 200 then stationAt(best, bestU, NEAR) else nil
end

local function append(into: { any }, list: { any })
	table.move(list, 1, #list, #into + 1, into)
end

local function layRamp(N: any, P: any, id: string)
	local rec, mine = N.recs[id], P.roads[id]
	local info = N.legs[id]
	local plan = info and info.plan
	if not plan then
		local ok, found = pcall(Ramps.rampPlan, rec, N.rampCtx)
		plan = if ok then found else nil
	end
	if not plan then
		return
	end
	local geo = { pd = plan.pd, hp = pathHelper(plan.pd), W = plan.rampW }
	local laneW, count = plan.laneW, plan.lanes
	local lanes: { any } = {}
	mine.lanes, mine.added = lanes, {}
	mine.ctx = { rec = { settings = plan.SR }, W = plan.rampW, hp = geo.hp }
	local ends = plan.ends
	-- (how high it lies: on the ramp, or beside the road it joins)
	local function height(q: any): number
		local pr = geo.hp.project(q)
		local off = pr.dist - geo.W / 2
		local best, least = geo, if pr.s > 0.5 and pr.s < geo.hp.total - 0.5 then off else math.max(off, 0) + 1
		for _, e in ends do
			local d = e.ctx.hp.project(q).dist - e.ctx.W / 2
			if d < least then
				best, least = e.ctx, d
			end
		end
		return surfaceHeight(best, q)
	end
	-- its lane i beside the road at end e: which one it is there, counting out from that road; and the point w along where it runs beside it,
	-- `out` out from the middle of the road
	local function numberAt(e: any, i: number): number
		return if e.att.side * e.att.tau > 0 then i else count + 1 - i
	end
	local function beside(e: any, w: number, out: number): any
		local ctx, rg = e.ctx, e.rg
		local p, sg = ctx.hp.point(rg.sAt(w))
		local q = p + unit(sg.r) * (e.att.side * out)
		return Vector3.new(q.X, surfaceHeight(ctx, q), q.Z)
	end
	local function lateral(e: any, k: number): number
		return e.rg.from + (k - 0.5) * laneW
	end
	local function over(e: any, k: number, w0: number, w1: number, fromOut: number, toOut: number): { any }
		local pts = {}
		local n = math.max(math.ceil(math.abs(w1 - w0) / 4), 2)
		for i = 0, n do
			local f = i / n
			table.insert(pts, beside(e, w0 + (w1 - w0) * f, fromOut + (toOut - fromOut) * smooth(f)))
		end
		return pts
	end
	for i = 1, count do
		local x = (i - (count + 1) / 2) * laneW
		local lane = { road = id, index = i, dir = 1, kind = "Car", x = x, speed = mine.speed, runs = {}, edge = plan.rampW / 2 - x }
		lanes[i] = lane
		local pts = {}
		if ends.start then
			local e = ends.start
			local k = numberAt(e, i)
			local w = (k - 1) * (e.rg.Lt + e.rg.Lp) + e.rg.Lt
			append(pts, over(e, k, w, e.rg.Lr, lateral(e, k), lateral(e, k)))
		end
		local own = TrafficLines.lane(geo, function(): number
			return x
		end, if ends.start then 1 else 0, geo.hp.total - (if ends.finish then 1 else 0), 1, {}, 0)
		append(pts, own.pts)
		if ends.finish then
			local e = ends.finish
			local k = numberAt(e, i)
			local w = (k - 1) * (e.rg.Lt + e.rg.Lp) + e.rg.Lt
			append(pts, over(e, k, e.rg.Lr, w, lateral(e, k), lateral(e, k)))
		end
		local L = TrafficLines.new(pts)
		local r = newRun(lane, L, if not ends.start and mine.joined.start then 4 else 0, L.total, height)
		r.geo = geo
		r.first, r.last = stationAt(r, r.u0, 0), stationAt(r, r.u1, 0)
		if not ends.start then
			P.open(id, "start", "dep", lane, r.first)
		end
		if not ends.finish then
			P.open(id, "finish", "arr", lane, r.last)
		end
	end
	-- on and off the roads it joins: its lane beside the road from (or into) that one's outer lane, each further out from (or into) the one
	-- inside it
	for which, e in ends do
		local road = P.roads[e.ctx.rec.id]
		local rg = e.rg
		local place = P.newPlace(id .. "/" .. which)
		local by: { any } = {}
		for i = 1, count do
			by[numberAt(e, i)] = lanes[i]
		end
		for k, lane in by do
			local r = lane.runs[1]
			local w = (k - 1) * (rg.Lt + rg.Lp)
			local from: any = nil
			if k == 1 then
				local outer = if road and road.lanes then outerLane(road, e.att.side, e.att.tau) else nil
				from = if outer then stationOn(outer, rg.sAt(w), not e.isExit, if e.ctx.hp.closed then e.ctx.hp.total else nil) else nil
			else
				local inner = by[k - 1].runs[1]
				from = stationAt(inner, (TrafficLines.near(inner.line, beside(e, w, lateral(e, k - 1)))), NEAR)
			end
			if from then
				local p, d = placeOf(from)
				local p3, d3 = placeOf(if e.isExit then r.first else r.last)
				if e.isExit then
					tie(from, r.first, { line = TrafficLines.bend(p, d, p3, d3), place = place, turn = "Leave", height = height, speed = lane.speed })
				else
					r.last.kind, r.last.control, r.last.place = "Stop", "Yield", place
					tie(r.last, from, { line = TrafficLines.bend(p3, d3, p, d), place = place, turn = "Merge", height = height, speed = lane.speed })
				end
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Roads running on into one another
--------------------------------------------------------------------------------

-- Ties what comes to an end where roads run on into one another end to end (J: { arr, dep }, each { lane, st, W, taper }): each lane into the
-- one it runs on into, or, where there's none, over into the one nearest it.
local function joinEnds(P: any, J: any, key: string)
	if #J.arr == 0 or #J.dep == 0 then
		return
	end
	local place: any = nil
	local done: { [any]: boolean } = {}
	local function off(a: any, b: any): number?
		local p, d = placeOf(a.st)
		local q, d2 = placeOf(b.st)
		if d:Dot(d2) < 0.3 or (a.road == b.road and a.e == b.e) then
			return nil
		end
		return flat(q - p):Dot(rightOf(d))
	end
	local function link(a: any, b: any, by: number, merging: boolean)
		if math.abs(by) < 0.75 then
			tie(a.st, b.st)
			return
		end
		place = place or P.newPlace(key)
		-- (over the narrower of the two, as far as it widens to meet the other)
		local wide = math.abs(a.W - b.W) / 2
		local onto = a.W > b.W + 0.01
		local road = if onto then b else a
		local far = math.max(if wide > 0.05 then road.taper * wide else 0, 5 * math.abs(by), 16)
		far = math.min(far, 0.45 * (road.st.run.u1 - road.st.run.u0))
		local from, to = a.st, b.st
		if onto then
			to = stationAt(b.st.run, b.st.u + far, NEAR)
		else
			from = stationAt(a.st.run, a.st.u - far, NEAR)
		end
		-- (into one another goes into already: giving way to it)
		if merging then
			from.kind, from.control, from.place = "Stop", "Yield", place
		end
		-- (along that one's own lane, round its curves with it, over from the one's line to the other's)
		local L, u0, u1 = road.st.run.line, if onto then b.st.u else from.u, if onto then to.u else a.st.u
		local n = math.max(math.ceil((u1 - u0) / 4), 6)
		local pts = { (placeOf(from)) }
		for i = 1, n - 1 do
			local p, d = TrafficLines.at(L, u0 + (u1 - u0) * i / n)
			-- (a long way over: straighter, as the pavement narrows there)
			local moved = i / n + (TrafficLines.smooth(i / n) - i / n) * math.min(40 / math.abs(by), 1)
			local q = p + rightOf(d) * (by * (if onto then moved - 1 else moved))
			-- (none back past the one before it, inside a bend that tight)
			if flat(q - pts[#pts]):Dot(d) > 0.05 then
				table.insert(pts, q)
			end
		end
		table.insert(pts, (placeOf(to)))
		tie(from, to, {
			line = TrafficLines.new(pts), place = place, turn = "Join", height = heightAmong({ a.site, b.site }),
			speed = math.min(limitAt(a.lane, alongOf(from)), limitAt(b.lane, alongOf(to))),
		})
		-- (what's left of a lane past where it moves over, or before: gone, unless something else goes on along it)
		done[if onto then b else a] = true
	end
	local fed: { [any]: boolean } = {}
	local ways: { any } = {}
	for _, a in J.arr do
		local best: any, least, by = nil, math.huge, 0
		for _, b in J.dep do
			local x = off(a, b)
			if x then
				local far = math.abs(x) + (if (a.lane.kind == "Bus") ~= (b.lane.kind == "Bus") then 3 else 0)
				if far < least then
					best, least, by = b, far, x
				end
			end
		end
		if best then
			table.insert(ways, { a, best, by })
		end
	end
	-- (those that run straight on first)
	table.sort(ways, function(x: any, y: any): boolean
		return math.abs(x[3]) < math.abs(y[3])
	end)
	for _, p in ways do
		link(p[1], p[2], p[3], fed[p[2]] == true)
		fed[p[2]] = true
	end
	for _, b in J.dep do
		if not fed[b] then
			local best: any, least, by = nil, math.huge, 0
			for _, a in J.arr do
				local x = off(a, b)
				if x and math.abs(x) < least then
					best, least, by = a, math.abs(x), x
				end
			end
			if best then
				link(best, b, by, false)
			end
		end
	end
	for x in done do
		local r = x.st.run
		if x.st == r.last and #x.st.to == 0 then
			-- (as far as it goes: to the last thing leading on from it)
			local far = r.u0
			for _, st in r.stations do
				far = if #st.to > 0 then math.max(far, st.u) else far
			end
			r.u1 = far
		elseif x.st == r.first and not x.st.fed then
			local far = r.u1
			for _, st in r.stations do
				far = if st.fed then math.min(far, st.u) else far
			end
			r.u0 = far
		end
		for i = #r.stations, 1, -1 do
			local st = r.stations[i]
			if st.u < r.u0 - 1e-6 or st.u > r.u1 + 1e-6 then
				table.remove(r.stations, i)
			end
		end
		r.first, r.last = stationAt(r, r.u0, 0), stationAt(r, r.u1, 0)
	end
end

--------------------------------------------------------------------------------
-- Places, as what stands at them sees them
--------------------------------------------------------------------------------

-- Place H, its lanes tied (see joinPlace), as TrafficGraph.sites gives it. (Mirrored, where traffic keeps left: right is left there.)
local function siteOf(H: any, left: boolean): any
	local function world(v: any): any
		return if left then Mirror.point(v) else v
	end
	local function named(way: string): string
		return if left and way == "Left" then "Right" elseif left and way == "Right" then "Left" else way
	end
	local main = H.main.geo.hp.point(H.main.s)
	local site: any = {
		key = H.key, roads = {}, middle = world(Vector3.new(main.X, H.height(main), main.Z)), ring = H.ring == true, left = left, ways = {}, reach = 0,
	}
	local of: { [any]: any } = {}
	for _, leg in H.legs do
		local ctx, dir = leg.ctx, leg.dirIn
		local outer = leg.arr[#leg.arr] or leg.dep[#leg.dep]
		if not outer then
			continue
		end
		if not table.find(site.roads, leg.road) then
			table.insert(site.roads, leg.road)
		end
		local run = outer.st.run
		local geo = run.geo
		local _, _, s0 = TrafficLines.at(run.line, outer.st.u)
		s0 -= run.shift
		local function at(x: number, back: number): (any, any)
			local s = s0 - dir * back
			s = if geo.hp.closed then s % geo.hp.total else math.clamp(s, 0, geo.hp.total)
			local q, sg = geo.hp.point(s)
			q += unit(sg.r) * x
			return Vector3.new(q.X, heightBy(geo, q, s), q.Z), unit(sg.d) * dir
		end
		local function lanes(list: { any }): { any }
			local out = {}
			for _, a in list do
				local q, d = placeOf(a.st)
				table.insert(out, {
					at = world(Vector3.new(q.X, a.st.run.height(q, (select(3, TrafficLines.at(a.st.run.line, a.st.u)))), q.Z)), look = world(d),
					width = ctx.layout and ctx.layout.laneW or 12, kind = a.lane.kind, index = a.lane.index, st = a.st,
				})
			end
			return out
		end
		local set, layout = ctx.rec.settings, ctx.layout
		local twoWay = ctx.twoWay ~= false and not ctx.template
		local middle = if layout and twoWay then layout.center or 0 else 0
		-- (how far on from `at` what's marked across it reaches: traffic stops BEFORE its stop line, and starts a stud past its crosswalk)
		local comes = leg.arr[1] ~= nil
		local before, stop, walk = if comes then BEFORE else 1, if comes then leg.stop or 0 else 0, leg.walk or 0
		local way: any = {
			road = leg.road, main = leg.ap == nil, dir = dir, lanes = lanes(leg.arr), out = lanes(leg.dep),
			control = if comes then leg.arr[1].st.control else nil, slip = leg.slipped == true,
			line = if stop > 0 then before + stop else 0, walk = if walk > 0 then before + stop + walk else 0,
			clear = math.max(outer.clear + (if comes then BEFORE else 0), 0), twoWay = twoWay,
			median = if twoWay and layout and (layout.median or 0) > 0.05 then { width = 2 * layout.median, kind = get(set, "MedianType") } else nil,
		}
		local function wide(side: number): number
			local on = side * dir
			return ctx.W / 2 + (leg.wider and leg.wider[on] or 0)
		end
		-- (sides as they are in the place: mirrored, the other way round)
		local function sideOf(side: number): number
			return if left then -side else side
		end
		function way.edge(side: number, back: number?): (any, any, any)
			local own = sideOf(side)
			local q, d = at(own * dir * wide(own), back or 0)
			return world(q), world(rightOf(d) * own), world(d)
		end
		function way.middle(back: number?): (any, any)
			local q, d = at(middle, back or 0)
			return world(q), world(d)
		end
		way.sidewalk = {}
		for _, side in { 1, -1 } do
			local on = sideOf(side) * dir
			way.sidewalk[side] = if ctx.sidewalk and ctx.sidewalk[on] then tonumber(ctx.sidewalkW) or 0 else 0
		end
		-- (how far out a bike lane on `on`, a side of the road, lies moved over there: as BuildJoined's crossShift has it)
		local function moved(on: number): number
			return withSettings(set, function(): number
				local w, own = leg.wider, on == (if twoWay then dir else 1)
				if not w then
					-- (swapping with the lanes that turn past it round a slip lane's island)
					return if own and leg.ap and leg.ap.slipSwapM == true and not leg.ap.major.roundabout and not layout.spans[on].out
						then -on * (leg.ap.slipLanesM or 0) * layout.laneW
						else 0
				elseif layout.spans[on].out or not Plan2.bikePocket(leg.added.lanes, w, on, dir, layout.laneW) then
					return on * (w[on] or 0)
				end
				return leg.added.by(on * Lanes.edgeLineAt(layout, on))
			end)
		end
		way.bikes = {}
		for _, side in { 1, -1 } do
			local on = sideOf(side) * dir
			local span = if layout and ctx.bike and ctx.bike[on] then layout.spans[on] else nil
			-- (a one-way one runs as the traffic beside it; in a two-way one each way keeps to its own half)
			if span and span.bike and (span.twoWay or (if twoWay then on == dir else dir == 1)) then
				local x, wide = on * (span.bike[1] + span.bike[2]) / 2 + moved(on), span.bike[2] - span.bike[1]
				if span.twoWay then
					x, wide = x + dir * wide / 4, wide / 2
				end
				local q, d = at(x, 0)
				table.insert(way.bikes, { at = world(q), look = world(d), width = wide, side = side, twoWay = span.twoWay == true })
			end
		end
		way.long = 0
		for _, a in leg.arr do
			way.long = math.max(way.long, a.st.u - a.st.run.u0)
		end
		way.at = way.middle(0)
		way.look = select(2, way.middle(0))
		site.reach = math.max(site.reach, flat(way.at - site.middle).Magnitude)
		of[leg] = way
		table.insert(site.ways, way)
	end
	table.sort(site.ways, function(a: any, b: any): boolean
		local function turned(w: any): number
			local v = w.at - site.middle
			return math.atan2(v.X, -v.Z) % (2 * math.pi)
		end
		return turned(a) < turned(b)
	end)
	-- (which way out each lane goes on by, by which turn)
	for _, way in site.ways do
		for _, l in way.lanes do
			l.goes = {}
		end
	end
	for _, f in H.fed or {} do
		-- (not the way back into the road beside it: that turns out into the other road as those do who go on along it)
		local from, to = of[f.from], if f.beside then nil else of[f.to]
		for _, l in if from and to then from.lanes else {} do
			if l.st == f.a.st then
				l.goes[named(f.way)] = table.find(site.ways, to)
			end
		end
	end
	for _, way in site.ways do
		for _, l in way.lanes do
			local only = next(l.goes)
			l.only = if (only == "Left" or only == "Right") and next(l.goes, only) == nil then only else nil
			l.st = nil
		end
		for _, l in way.out do
			l.st = nil
		end
	end
	return site
end

--------------------------------------------------------------------------------
-- Nodes
--------------------------------------------------------------------------------

-- Every lane's and every way's nodes, put in graph G (see new), as world(v) turns what's found into the place's own frame.
local function nodesOf(P: any, G: any, left: boolean)
	local opts = P.opts
	local function world(v: any): any
		return if left then Mirror.point(v) else v
	end
	local function newNode(p: any, d: any, height: (any, number?) -> number, kind: string, speed: number, s: number?): any
		local r = rightOf(d)
		local y = height(p, s)
		-- (how the surface climbs along v there: where one side alone goes up or down that much, that's over an edge of the road, or a step)
		local function slope(v: any): number
			local ahead, behind = (height(p + v * 1.5, s) - y) / 1.5, (y - height(p - v * 1.5, s)) / 1.5
			if math.abs(ahead - behind) > 0.5 then
				return if math.abs(ahead) < math.abs(behind) then ahead else behind
			end
			return (ahead + behind) / 2
		end
		local rise, lean = slope(d), slope(r)
		local look = Vector3.new(d.X, rise, d.Z).Unit
		local up = Vector3.new(r.X, lean, r.Z):Cross(look).Unit
		local node = {
			p = world(Vector3.new(p.X, y, p.Z)), look = world(look), up = world(up), kind = kind, speed = speed, next = {},
		}
		return node
	end
	-- (how fast it may be at u along line L: slower round a bend)
	local function fastest(L: any, u: number, speed: number): number
		local from, to = math.max(u - 6, 0), math.min(u + 6, L.total)
		local by = TrafficLines.turnedBy(L, to) - TrafficLines.turnedBy(L, from)
		return if by > 0.01 then curveSpeed((to - from) / by, speed) else speed
	end
	-- (a name for a side, or a way, in the place's own frame)
	local function sideOf(name: string?): string?
		local other = { left = "right", right = "left", Left = "Right", Right = "Left" }
		return if left and name then other[name] or name else name
	end
	local ids = {}
	for id in P.roads do
		table.insert(ids, id)
	end
	table.sort(ids)
	local made: { any } = {}
	for _, id in ids do
		local mine = P.roads[id]
		local owner = P.owner[id] or id
		local out = G.byRoad[owner]
		if not out then
			local its = P.recs[owner] or {}
			out = { id = owner, name = its.name, busy = its.busy, allow = its.allow, closed = its.closed, solid = its.solid, lanes = {} }
			G.byRoad[owner] = out
			table.insert(G.roads, out)
		end
		for _, list in { mine.lanes or {}, mine.added or {} } do
			for _, lane in list do
				local nodes = {}
				for _, r in lane.runs do
					breathe()
					table.sort(r.stations, function(a: any, b: any): boolean
						return a.u < b.u
					end)
					local last: any = nil
					local function put(u: number, st: any?)
						local p, d, s = TrafficLines.at(r.line, u)
						local node = newNode(p, d, r.height, st and st.kind or "Lane", fastest(r.line, u, limitAt(lane, s)), s)
						if st then
							st.node = node
							table.insert(made, st)
							if st.kind == "Stop" then
								node.control, node.crossing, node.noRed = st.control, st.crossing, st.noRed
								node.junction = if st.place then st.place.key else nil
							end
						end
						if last then
							table.insert(last.next, node)
						end
						table.insert(nodes, node)
						last = node
					end
					for i, st in r.stations do
						put(st.u, st)
						local after = r.stations[i + 1]
						local to = if after then after.u elseif r.round then r.u1 else st.u
						for _, u in TrafficLines.sample(r.line, st.u, to, opts.spacing) do
							put(u)
						end
					end
					if r.round and last then
						table.insert(last.next, r.first.node)
					end
				end
				if #nodes > 0 then
					table.insert(out.lanes, {
						index = lane.index, forward = lane.dir > 0, kind = lane.kind, nodes = nodes, turns = sideOf(lane.turns), own = owner == id,
					})
				end
			end
		end
	end
	for _, st in made do
		for _, t in st.to do
			local to = t.st.node
			if not to then
				continue
			end
			local via = t.via
			if not via then
				table.insert(st.node.next, to)
				continue
			end
			local L = via.line
			local us = TrafficLines.sample(L, 0, L.total, opts.spacing)
			if #us == 0 then
				us = { L.total / 2 }
			end
			local nodes = {}
			local last = st.node
			for _, u in us do
				local p, d = TrafficLines.at(L, u)
				local node = newNode(p, d, via.height, "Turn", via.speed)
				table.insert(last.next, node)
				table.insert(nodes, node)
				last = node
			end
			table.insert(last.next, to)
			local place = G.byPlace[via.place.key]
			if not place then
				place = { key = via.place.key, turns = {} }
				G.byPlace[via.place.key] = place
				table.insert(G.places, place)
			end
			table.insert(place.turns, { turn = sideOf(via.turn), nodes = nodes })
		end
	end
end

--------------------------------------------------------------------------------
-- All of it
--------------------------------------------------------------------------------

-- The lanes of the roads that keep to one side of traffic, put in G: recs, tracks: all there are (their own records), left: which side.
local function oneSide(G: any, recs: any, tracks: any, left: boolean, opts: any)
	local mineOnly = {}
	for id, rec in recs do
		if Mirror.left(rec.settings) == left then
			mineOnly[id] = rec
		end
	end
	if not next(mineOnly) then
		return
	end
	local N = viewOf(Network.faced(mineOnly, left), Network.faced(tracks, left))
	local P: any = { opts = opts, roads = {}, byWay = {}, owner = N.owner, recs = {}, ends = {} }
	local places: { [string]: any } = {}
	function P.newPlace(key: string): any
		local n, name = 1, key
		while places[name] do
			n += 1
			name = key .. "#" .. n
		end
		local H = { key = name, legs = {}, geos = {}, aps = {} }
		places[name] = H
		return H
	end
	local ids = {}
	for id, rec in N.recs do
		local own = recs[N.owner[id] or id]
		local kept = own and own.traffic
		kept = if type(kept) == "table" then kept else {}
		P.recs[N.owner[id] or id] = {
			name = if type(kept.name) == "string" and kept.name ~= "" then kept.name else nil, busy = tonumber(kept.busy),
			allow = if type(kept.allow) == "string" then kept.allow else nil, closed = if kept.closed == true then true else nil,
			solid = if own and get(own.settings, "LaneLines") == "Solid" then true else nil, -- (nobody changes lanes over those)
		}
		if kept.off ~= true and #rec.points >= 2 then
			table.insert(ids, id)
			local mine: any = {
				speed = if (tonumber(kept.speed) or 0) > 0 then kept.speed else opts.speed, places = {}, joined = {}, signs = {},
				limits = { [1] = {}, [-1] = {} }, own = (tonumber(kept.speed) or 0) > 0, enter = {},
			}
			P.roads[id] = mine
			for _, sign in opts.signs and opts.signs[id] or {} do
				table.insert(if sign.speed then mine.limits[sign.dir] else mine.signs, sign)
			end
			for dir, list in mine.limits do
				table.sort(list, function(a: any, b: any): boolean
					return a.s * dir < b.s * dir
				end)
			end
		end
	end
	table.sort(ids)
	-- where roads meet, along each (one with no traffic of its own too: others cross it)
	local all, met: { any } = {}, {}
	for id, rec in N.recs do
		if not rec.ramp and #rec.points >= 2 then
			table.insert(all, id)
		end
	end
	table.sort(all)
	for _, id in all do
		breathe()
		local ctx, first = N.ctx(id), #met + 1
		for _, H in if ctx then placesOn(N, id, ctx) else {} do
			local others, any = {}, P.roads[id] ~= nil
			for _, ap in H.aps do
				local other = ap.minor.rec.id
				any = any or P.roads[other] ~= nil
				if not table.find(others, other) then
					table.insert(others, other)
				end
			end
			if not any then
				continue
			end
			table.sort(others)
			local made = P.newPlace(id .. "+" .. table.concat(others, "+"))
			made.lo, made.hi, made.aps, made.ring = H.lo, H.hi, H.aps, ctx.roundabout ~= nil
			made.main = { geo = ctx, s = (H.lo + H.hi) / 2 }
			made.circle = ctx.rec.culdesac ~= nil
			table.insert(met, made)
			if P.roads[id] then
				table.insert(P.roads[id].places, made)
			end
			for _, ap in H.aps do
				P.byWay[ap] = made
			end
		end
		if #met == first then
			met[first].only = true
		end
	end
	-- which ends run on into others: { [road's id .. "|" .. end] = whose group it's in }
	local group: { [string]: string } = {}
	local before: { [string]: any } = {} -- ({ road's id, its end } each runs on from, the same way)
	local function root(k: string): string
		while group[k] and group[k] ~= k do
			k = group[k]
		end
		return k
	end
	local function same(a: string, ea: string, b: string, eb: string)
		if P.roads[a] and P.roads[b] then
			local x, y = root(a .. "|" .. ea), root(b .. "|" .. eb)
			group[x], group[y] = x, x
			P.roads[a].joined[ea], P.roads[b].joined[eb] = true, true
			before[a .. "|" .. ea] = before[a .. "|" .. ea] or { b, eb }
			before[b .. "|" .. eb] = before[b .. "|" .. eb] or { a, ea }
		end
	end
	-- (the speed limit traffic brings along onto road id, going along it dir, from the last sign on what that runs on from, as from one half of a road
	-- that was split; nil: none, or the road has one of its own)
	local function brought(id: string, dir: number, seen: any): number?
		local from = before[id .. "|" .. (if dir > 0 then "start" else "finish")]
		if not from or seen[id .. dir] or P.roads[id].own then
			return nil
		end
		seen[id .. dir] = true
		local on = if from[2] == "finish" then 1 else -1
		local list = P.roads[from[1]].limits[on]
		return if #list > 0 then list[#list].speed else brought(from[1], on, seen)
	end
	for _, id in ids do
		local rec = N.recs[id]
		for e, link in rec.links or {} do
			if type(link) == "table" and type(link.id) == "string" and N.recs[link.id] then
				local other = N.recs[link.id]
				local held = (rec.linked and rec.linked[e] == link.id) or (other.halves and other.halves[link.at] and table.find({
					other.halves[link.at][1] or "", other.halves[link.at][-1] or "",
				}, id) ~= nil)
				if held then
					same(id, e, link.id, link.at)
				end
			end
		end
	end
	for id, info in N.legs do
		same(id, info.at, info.leg.id, if info.at == "finish" then "start" else "finish")
	end
	for _, id in ids do
		P.roads[id].enter = { [1] = brought(id, 1, {}), [-1] = brought(id, -1, {}) }
	end
	function P.open(id: string, e: string, way: string, lane: any, st: any)
		local key = root(id .. "|" .. e)
		local J = P.ends[key]
		if not J then
			J = { arr = {}, dep = {} }
			P.ends[key] = J
		end
		local ctx = P.roads[id].ctx or N.ctx(id)
		local geo = st.run.geo
		table.insert(J[way], {
			lane = lane, st = st, road = id, e = e, W = ctx.W, site = { geo = geo, s = if e == "start" then 0 else geo.hp.total },
			taper = tonumber(ctx.rec.settings.MergeTaper) or DEFAULTS.MergeTaper,
		})
	end
	for _, id in ids do
		breathe()
		if not N.recs[id].ramp and N.ctx(id) then
			layRoad(N, P, id)
		end
	end
	for _, H in met do
		breathe()
		settlePlace(P, H)
		slipWays(P, H)
		joinPlace(H)
	end
	if opts.sites then
		for _, H in met do
			if #H.legs > 0 and not H.circle then
				table.insert(opts.sites, siteOf(H, left))
			end
		end
		return
	end
	for _, id in ids do
		if N.recs[id].ramp then
			layRamp(N, P, id)
		end
	end
	local keys = {}
	for key in P.ends do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in keys do
		joinEnds(P, P.ends[key], key)
	end
	-- (and what traffic stops at before railway tracks)
	for _, id in ids do
		local mine = P.roads[id]
		for _, c in if mine.lanes and not N.recs[id].ramp and next(tracks) then N.crossings.forRoad(id) else {} do
			for _, w in Crossings.ways(mine.ctx, c) do
				local s = (w.to or w.gear) - w.dir * BEFORE
				for _, lane in mine.lanes do
					local st = if lane.dir == w.dir then stationOn(lane, s, false, if mine.ctx.hp.closed then mine.ctx.hp.total else nil) else nil
					if st then
						st.kind, st.crossing = "Stop", true
					end
				end
			end
		end
	end
	nodesOf(P, G, left)
end

-- The places the stored roads recs meet at, as what stands there needs to know them (see JunctionSites), in the place's own frame. ids
-- (optional, { [id] = true }): only those any of these roads meet at. A list of {
--   key (as on the nodes there: Junction), roads (the ids of those that meet there), middle (on the surface), reach (how far from there the
--   furthest way in stops), ring (a way in to a roundabout), left (traffic keeps left),
--   ways = { {                      (each road's part leading there, clockwise as seen from above)
--     road, main (it runs on through there; else it stops there), dir (the way its traffic comes in goes along it: 1, or -1 back), twoWay,
--     at (the middle of its lanes, abreast of where its outer lane stops), look (the way traffic comes in there, in plan),
--     lanes = { { at (where it stops, on the surface), look, width, kind ("Car", "Bus", "HOV"), index, goes ({ Straight, Left, Right, UTurn =
--       the way out it leads to by that turn, its number in ways }), only ("Left", "Right": all it does) } } (in, from the middle out),
--     out (the lanes out, the same without goes and only), control ("Stop": a stop line, "Yield", "Free"), slip (a slip lane leaves it before),
--     line, walk (how far its stop line and crosswalk reach on from where traffic stops; 0: none), clear (how far on the crossing itself starts),
--     median ({ width, kind (Median Type) } between its two ways), sidewalk = { [1], [-1] } (how wide it is on either side; 0: none),
--     bikes = { { at (the middle of the bike lane, abreast of where cars stop), look, width, side (1: right of traffic coming in, -1: left), twoWay
--       (riders come the other way in it too: at and width are those of the half of who comes in) } } (the bike lanes whose riders come in there),
--     long (how far back from there its lanes run, to the last place roads meet or its road's start; 0: none come in),
--     edge(side, back) (the edge of its pavement to the right (1) or left (-1) of traffic coming in, `back` studs before where that stops:
--       the point, the way out from the road, the way traffic comes in), middle(back) (the middle of its lanes there, and that way) } } }
function TrafficGraph.sites(recs: any, tracks: any, ids: any?): { any }
	local function box(rec: any): any
		local more = (tonumber(rec.settings.Width) or DEFAULTS.Width) + 20
		local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
		for _, p in rec.points do
			x0, z0, x1, z1 = math.min(x0, p.X - more), math.min(z0, p.Z - more), math.max(x1, p.X + more), math.max(z1, p.Z + more)
		end
		return { x0, z0, x1, z1 }
	end
	local mine: { any } = {}
	for id in ids or {} do
		if recs[id] then
			table.insert(mine, box(recs[id]))
		end
	end
	-- (with what lies near them: other intersections close by count; and whether or not they have traffic of their own)
	local near = {}
	for id, rec in recs do
		local on = ids == nil or ids[id] ~= nil
		local b = if on then nil else box(rec)
		for _, a in if on then {} else mine do
			on = on or (a[1] < b[3] and a[3] > b[1] and a[2] < b[4] and a[4] > b[2])
		end
		if on then
			near[id] = table.clone(rec)
			near[id].traffic = nil
		end
	end
	local found: { any } = {}
	for _, left in { false, true } do
		Mirror.building(left, oneSide, {}, near, tracks, left, { spacing = 25, bus = true, hov = true, speed = 50, sites = found })
	end
	local out = {}
	for _, site in found do
		local on = ids == nil
		for _, id in if ids then site.roads else {} do
			on = on or ids[id] ~= nil
		end
		if on then
			table.insert(out, site)
		end
	end
	return out
end

-- (how the roads are laid out for that, for those who walk beside them: see WalkGraph)
TrafficGraph.layout = {
	viewOf = viewOf, stretchesOf = stretchesOf, placesOn = placesOn, marksAt = marksAt, legMarks = legMarks, laidAt = laidAt, walksAt = walksAt,
	alongBy = alongBy,
}

-- Where traffic drives on the stored roads recs (see RoadData.storedRoads), over railway tracks `tracks`, as opts has it ({ spacing (the
-- furthest apart nodes lie), bus, hov (whether those lanes count), speed (a road's speed limit, unless it has its own), signs (optional: the
-- road signs it goes by, { [road's id] = { { s (how far along it), dir (the way the traffic it's for goes), kind ("Stop", "Yield"; to: the ids of
-- the roads of the intersection it's put for, if it is) or speed } } }) }): {
--   roads = { { id, name (its own, if it has one), lanes = { { index, forward, kind, turns ("left", "right": one only for turning), nodes } } } },
--   places = { { key, turns = { { turn, nodes } } } } (where roads meet, and what else traffic changes lanes at),
-- }, each node { p (on the road's surface), look (the way traffic goes), up, kind, speed, next = { node }, junction (the key of the place
-- it's before), control, crossing, noRed (No Turn On Red) } (see Traffic for what those mean).
function TrafficGraph.new(recs: any, tracks: any, opts: any): any
	local G = { roads = {}, places = {}, byRoad = {}, byPlace = {} }
	for _, left in { false, true } do
		Mirror.building(left, oneSide, G, recs, tracks, left, opts)
	end
	-- (which lanes begin and end in the open)
	local fed = {}
	local function each(fn: (any) -> ())
		for _, road in G.roads do
			for _, lane in road.lanes do
				for _, node in lane.nodes do
					fn(node)
				end
			end
		end
	end
	local function feed(node: any)
		for _, n in node.next do
			fed[n] = true
		end
	end
	each(feed)
	for _, place in G.places do
		for _, turn in place.turns do
			for _, node in turn.nodes do
				feed(node)
			end
		end
	end
	each(function(node: any)
		if #node.next == 0 then
			node.kind = "End"
			node.control, node.junction = nil, nil
		elseif not fed[node] and node.kind == "Lane" then
			node.kind = "Start"
		end
	end)
	return G
end

return TrafficGraph
