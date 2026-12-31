--[[
	RoadSplit: Splitting a road in two where it's clicked (Build tab, Split Roads): one road becomes two, the second carrying on from the
	first end to end (see Connections), so either can be changed, moved or deleted alone. plan works all of it out, changing nothing in
	the place: where the cut goes (along one of the road's straight pieces, and clear of what `taken` finds), each half's points
	(halves), and what goes with which: its ramps, the roads joined to its ends, turn lanes, level crossings' own settings, driveways,
	what's placed along it, tram lines and stops. The panel builds both at once (see its build); button: the Build tab's, and what a
	click does while it's on. A half keeps the points of the road it was cut from and how far along that it runs (rec.part), and is laid
	as that much of it (see Path.computePath), so nothing moves by a hair; once its own points are moved, it's laid through those as any
	road. It keeps too (rec.cut) which road was the other half (pair: { start / finish = its id }: joined to that again once both are back,
	one of them deleted and built again meanwhile, see rejoin), and how the covers and drains all along the road were spread (along: see
	Street.spread).
]]

local Config = require(script.Parent.Config)
local BankLevels = require(script.Parent.BankLevels)
local Banking = require(script.Parent.Banking)
local Connections = require(script.Parent.Connections)
local Crossings = require(script.Parent.Crossings)
local Driveways = require(script.Parent.Driveways)
local DrivewayTab = require(script.Parent.DrivewayTab)
local PlacedPoints = require(script.Parent.PlacedPoints)
local PlanGeometry = require(script.Parent.PlanGeometry)
local Ramps = require(script.Parent.Ramps)
local RoadContext = require(script.Parent.RoadContext)
local RoadData = require(script.Parent.RoadData)
local RoadJoins = require(script.Parent.RoadJoins)
local Street = require(script.Parent.Street)

local DEFAULTS = Config.DEFAULTS
local Connect = Connections.Connect
local Plan2 = PlanGeometry.Plan2
local SavedPoints = PlacedPoints.SavedPoints
local pathHelper, roadContext = RoadContext.pathHelper, RoadContext.roadContext
local rampPlan, rampReach = Ramps.rampPlan, Ramps.rampReach
local roadJoins = RoadJoins.roadJoins

local RoadSplit: any = {}
-- how many have been split since Studio opened, for the tutorial
RoadSplit.count = 0

-- how far from where it's clicked the cut may go (studs along it); how near a cut a point of the road's own is left out, where its path
-- doesn't need it; how far either side of a joint a banked road lies level (see BankLevels)
local FAR, NEAR, LEVEL = 14, 4, 8

local function number(set: any, k: string): number
	return tonumber(set[k]) or DEFAULTS[k]
end

local function pointOf(p: any): any
	return if type(p) == "table" and tonumber(p[1]) and tonumber(p[2]) and tonumber(p[3]) then Vector3.new(p[1], p[2], p[3]) else nil
end

-- What's in the way of cutting road `id` along it: a function giving what a cut s along it would go through (nil: nothing). ask: as
-- plan's; hp: its path.
function RoadSplit.taken(ask: any, id: string, hp: any): (number) -> string?
	local recs, rec = ask.recs, ask.recs[id]
	local ctx = ask.ctxOf(id)
	local set, total, closed = rec.settings, hp.total, hp.closed
	if not ctx then
		return function()
			return nil
		end
	end
	local ranges: { any } = {}
	local function add(a: number, b: number, why: string)
		table.insert(ranges, { math.min(a, b), math.max(a, b), why })
	end
	local W = ctx.W
	local marks = Street.walkDepth(set) + number(set, "StopLineGap") + number(set, "StopLineWidth") + 2
	local joins = roadJoins(id, recs, ask.ctxOf, {})
	for _, ap in joins.cuts do
		add(ap.cut - ap.dirIn * (math.max(tonumber(ap.room) or 0, W / 2) + 2), ap.cut + ap.dirIn * (ap.major.W / math.max(ap.sinA, 0.3) + 4),
			"an intersection is there")
	end
	for _, ap in joins.mouths do
		local mid = ap.sJ + (tonumber(ap.major.off) or 0)
		local half = ap.minor.W / 2 / math.max(ap.sinA, 0.3)
		local lo, hi = mid - half, mid + half
		for _, c in ap.corners do
			for _, q in { c.tJ, c.x, c.xBay, c.markJ } do
				if q then
					local at = hp.project(q).s
					at = if closed then mid + ((at - mid + total / 2) % total - total / 2) else at
					lo, hi = math.min(lo, at), math.max(hi, at)
				end
			end
		end
		local before, after = marks, marks
		for dir, bay in ap.j.majorBay or {} do
			local w = math.max(bay.w[1] or 0, bay.w[-1] or 0)
			local need = marks + (tonumber(bay.length) or 0) + (tonumber(bay.ratio) or 0) * w + w + 6
			before, after = if dir > 0 then math.max(before, need) else before, if dir > 0 then after else math.max(after, need)
		end
		add(lo - before, hi + after, "an intersection is there")
	end
	for _, ramp in recs do
		if ramp.ramp and (ramp.ramp.start == id or ramp.ramp.finish == id) then
			local ok, plan = pcall(rampPlan, ramp, function(other: string): any
				local c = ask.ctxOf(other)
				return if c and not c.template then c else nil
			end)
			for _, e in if ok and plan then plan.ends else {} do
				if e.ctx.rec.id == id then
					local a, b = rampReach(plan, e)
					add(a, b, "a ramp joins it there")
				end
			end
		end
	end
	local bankedOf, zonesOf, flatOf = BankLevels.new(recs, {})
	if type(rec.crosses) == "table" and #rec.crosses > 0 then
		for _, c in Crossings.new(recs, ask.tracks, zonesOf, flatOf).forRoad(id) do
			local a, b = Crossings.span(c, -W / 2, W / 2)
			add(c.sR + a - 20, c.sR + b + 20, "a level crossing is there")
		end
	end
	for _, d in rec.driveways or {} do
		local a, b = nil :: number?, nil :: number?
		if type(d) == "table" and not d.e then
			a, b = Driveways.at(ctx, d)
		end
		if a and b then
			local sides = math.max(Driveways.settings(d.set).DrivewaySides, 0) + 1
			add(a - sides, b + sides, "a driveway is there")
		end
	end
	for _, d in rec.street or {} do
		local a: number? = nil
		-- (street furniture stands beside it: a piece right there steps aside)
		if type(d) == "table" and Street.NOUN[d.kind] and not table.find(Street.FURNITURE, d.kind) then
			a = Driveways.at(ctx, d)
		end
		if a then
			local own = Street.settings(d.kind, d.set)
			local half = if d.kind == "Cul-De-Sac" then Street.mouth(own, ctx) + 4 else Street.takes(d.kind, own, set) + 1
			add(a - half, a + half, string.format("a %s is there", Street.NOUN[d.kind]))
		end
	end
	-- (the covers and drains it has all along it, where they stand)
	for _, m in if rec.model and not ctx.template then rec.model:GetDescendants() else {} do
		for _, kind in if m:IsA("Model") and not m:GetAttribute(Street.ATTR) then { "Manhole", "Storm Drain" } else {} do
			if m.Name == Street.MODEL[kind] then
				local a = hp.project((m:GetBoundingBox()).Position).s
				local half = Street.half(kind, Street.settings(kind, set), set) + 1
				add(a - half, a + half, string.format("a %s is there", Street.NOUN[kind]))
			end
		end
	end
	-- (where it widens to meet a wider road it's joined to: see buildGenerated's flares)
	local linked = if closed then {} else rec.linked or {}
	for _, e in { "start", "finish" } do
		local other = linked[e] and recs[linked[e]] and ask.ctxOf(linked[e])
		if other and not (rec.halves and rec.halves[e]) then
			local link = rec.links and rec.links[e]
			local half = type(link) == "table" and link.id == linked[e] and link.half ~= nil
			local by = ((if half then other.W / 2 else other.W) - W) / 2
			local long = math.min(number(set, "MergeTaper") * by, total - 1) + 3
			if by > 0.05 then
				add(if e == "start" then 0 else total - long, if e == "start" then long else total, "it widens there to meet the road it's joined to")
			end
		end
	end
	-- (where it leans into its curves)
	local zones = if ctx.template then nil else bankedOf(id)
	local leaning = if zones then roadContext(rec, zones) else nil
	local banked = if leaning and leaning.pd.banked then leaning.hp else nil
	return function(s: number): string?
		for _, r in ranges do
			for lap = if closed then -1 else 0, if closed then 1 else 0 do
				if s > r[1] + lap * total and s < r[2] + lap * total then
					return r[3]
				end
			end
		end
		for _, side in { 1, -1 } do
			local stop = DrivewayTab.stopAt(id, ctx, side, s - 2, s + 2)
			if stop then
				return stop .. " stands there"
			end
		end
		for step = -LEVEL, if banked then LEVEL else -LEVEL - 1, 2 do
			local _, sg, _, t = banked.point(s * banked.total / total + step)
			local k = (sg.k0 or 0) + ((sg.k1 or 0) - (sg.k0 or 0)) * t / math.max(sg.len, 1e-9)
			if math.abs(k) * W / 2 > 0.03 then
				return "it leans into a curve there (Banked Curves), and roads join end to end level"
			end
		end
		return nil
	end
end

-- Where nearest to s, within FAR of it, path pd (hp: its helper) can be cut (nil: nowhere): along one of its straight pieces, clear of
-- what the bends at that one's ends take of a road reaching `outer` to either side, so both halves run the same way there.
local function square(pd: any, hp: any, s: number, outer: number): number?
	local function room(v: number): number
		local phi = math.abs(pd.turn[v] or 0)
		return if phi < 1e-3 then 0 else outer * math.tan(math.min(phi, 2.8) / 2) + 0.25
	end
	local best, off = nil :: number?, FAR
	for i, sg in hp.segs do
		local a, b = room(i), room(i % #pd.path + 1)
		local lo, hi = hp.cum[i] + a, hp.cum[i] + sg.len - b
		if lo > hi then
			lo = hp.cum[i] + sg.len * a / (a + b)
			hi = lo
		end
		for lap = if hp.closed then -1 else 0, if hp.closed then 1 else 0 do
			local at = math.clamp(s, lo + lap * hp.total, hi + lap * hp.total)
			if math.abs(at - s) < off then
				best, off = at - lap * hp.total, math.abs(at - s)
			end
		end
	end
	return best
end

-- How far along path hp each of `points` lies, in order (up: how far over them it is). A loop's path may begin anywhere along it, not at
-- the first of them: they're counted from there on round it, into its next lap.
local function places(hp: any, points: { any }, up: any): { number }
	local n = #hp.segs
	-- (how far off its i-th segment q lies, and how far along it the spot nearest is)
	local function off(i: number, q: any): (number, number)
		local k = (i - 1) % n + 1
		local sg = hp.segs[k]
		local t = math.clamp((q - sg.a):Dot(sg.d), 0, sg.len)
		return (q - sg.a - sg.d * t).Magnitude, hp.cum[k] + (i - k) / n * hp.total + t
	end
	local out, from, last = { 0 }, 1, n
	if hp.closed then
		local best = math.huge
		for i = 1, n do
			local far, s = off(i, points[1] + up)
			if far < best - 1e-6 then
				best, out[1], from = far, s, i
			end
		end
		last = from + n
	end
	for k = 2, #points do
		local q = points[k] + up
		if k == #points and not hp.closed then
			out[k] = hp.total
			break
		end
		-- (the first of it from the last one's on that passes right by it: it may come past again)
		local best, at, index = math.huge, out[k - 1], from
		for i = from, last do
			local far, s = off(i, q)
			if s >= out[k - 1] and far < best - 1e-6 then
				best, at, index = far, s, i
			elseif best < 0.6 and far > best + 2 then
				break
			end
		end
		out[k], from = at, index
	end
	return out
end

-- Both halves of road rec (resolved: see Connect.resolve) cut s along its path pd (hp: its helper), and at `from` where that's a loop:
-- { left, right (each its points: the road's own that lie along it, between its ends), at (how long the first is), parts (what each half
-- is laid by, so it lies just where the road did, see Path.computePath's lead.part: nil where its points alone do that) }.
function RoadSplit.halves(rec: any, pd: any, hp: any, s: number, from: number?): any
	local up = Vector3.new(0, number(rec.settings, "HeightOffset"), 0)
	local total, closed = hp.total, hp.closed
	local start = if closed then from :: number else 0
	local points = rec.points
	if closed and #points > 3 and (points[1] - points[#points]).Magnitude <= 0.05 then
		points = table.clone(points)
		table.remove(points)
	end
	local cut = if closed then (s - start) % total else s
	local lead: any = rec.lead
	local set = rec.settings
	-- (whether it's laid otherwise than straight from point to point)
	local bends = (if set.Smooth == nil then DEFAULTS.Smooth else set.Smooth) == true
		and (#points >= 3 or (lead ~= nil and (lead.start ~= nil or lead.finish ~= nil)))
	-- (whether it turns `at` along it)
	local function corner(at: number): boolean
		for v = 1, #pd.path do
			local by = (hp.cum[v] or total) - at
			if math.abs(pd.turn[v] or 0) > 1e-3 and math.abs(if closed then (by + total / 2) % total - total / 2 else by) < 0.1 then
				return true
			end
		end
		return false
	end
	-- Its own points between its ends, in order along it: { k (which), s (from its start on) }.
	local list = {}
	for k, at in places(hp, points, up) do
		local along = if closed then (at - start) % total else at
		if not closed and (k == 1 or k == #points) then
			continue
		end
		local near = math.min(math.abs(along - cut), if closed then math.min(along, total - along) else math.huge)
		if near > NEAR or (near > 0.05 and not bends and corner(at)) then
			table.insert(list, { k = k, s = along })
		end
	end
	table.sort(list, function(a, b): boolean
		return a.s < b.s
	end)
	local here = hp.point(s) - up
	local far = if closed then hp.point(start) - up else nil
	local left, right = { far or points[1] }, { here }
	local firsts: { any }, counts = {}, { 0, 0 }
	for _, one in list do
		local half = if one.s < cut then 1 else 2
		table.insert(if half == 1 then left else right, points[one.k])
		firsts[half] = firsts[half] or one.k
		counts[half] += 1
	end
	table.insert(left, here)
	table.insert(right, far or points[#points])

	local parts: { any } = {}
	if bends then
		-- (one that's such a part already: of the same road)
		local was = lead and lead.part
		local of, before, skip = nil :: any, 0, 0
		if was then
			of, before, skip, lead = was.of, was.from, was.first - 2, was.lead
		else
			of = table.clone(points)
			if closed then
				table.insert(of, points[1])
			end
			lead = if lead
				then { start = lead.start, finish = lead.finish, beyond = lead.beyond, straight = lead.straight }
				else nil
		end
		for i, r in { { start, start + cut }, { start + cut, start + total } } do
			parts[i] = { of = of, from = before + r[1], to = before + r[2], first = (firsts[i] or 1) + skip, count = counts[i], lead = lead }
		end
	end
	return { left = left, right = right, at = cut, parts = parts }
end

-- Splits road ask.id where the viewport was clicked (ask: { recs: the stored roads, resolved, changed here; ctxOf: their contexts; id; at:
-- the point clicked; newId: the second half's; tracks: the stored railway tracks }): { rec (the road as it was), left, right (the
-- records of its halves, among recs from now on: left's keeps its id and model; right's goes in the same place, `place`), long (how
-- long each is), tracks (as they are with it split), follow (for AddOnBuild.follow) }; an error saying why it can't be split there.
function RoadSplit.plan(ask: any): any
	local recs, id = ask.recs, ask.id
	local rec = id and recs[id]
	if not rec then
		error("Click a road built with this plugin, right where it should be split.", 0)
	elseif rec.ramp then
		error("That's a highway ramp: only roads can be split.", 0)
	elseif rec.roundabout then
		error("That's a roundabout: only roads can be split. Click a road coming in to it.", 0)
	end
	local pd = Connect.linkPath(rec)
	if not pd then
		error("That road can't be split: the template it was built from isn't in the place any more.", 0)
	end
	local hp = pathHelper(pd)
	local total = hp.total
	local wide = if pd.halfW then 2 * pd.halfW else number(rec.settings, "Width")
	local outer = pd.outer or wide / 2 + math.max(number(rec.settings, "SidewalkWidth"), 0)
	local clicked = Driveways.spot({ hp = hp }, ask.at).s
	local s = square(pd, hp, clicked, outer)
	local least = math.max(wide / 2 + 6, 16)
	if total < 2 * least then
		error(string.format("That road is too short to split: each half has to be %d studs long at the least.", math.ceil(least)), 0)
	elseif not hp.closed and (clicked < least or clicked > total - least) then
		error(string.format("That's too close to the road's end: click at least %d studs from it.", math.ceil(least)), 0)
	elseif not s or (not hp.closed and (s < least - FAR or s > total - least + FAR)) then
		error("It can't be split there: it turns a sharp corner there. Click further along the road, clear of it.", 0)
	end
	local taken = RoadSplit.taken(ask, id, hp)
	local why = taken(s)
	if why then
		error("It can't be split there: " .. why .. ". Click further along the road, clear of it.", 0)
	end
	-- (a loop: across from there as well, or as near to that as it can)
	local from: number? = nil
	for k = 0, if hp.closed then math.floor((total / 2 - least) / 6) else -1 do
		for _, way in { 1, -1 } do
			local at = square(pd, hp, (s + total / 2 + way * 6 * k) % total, outer)
			if not from and at and math.abs((at - s + total / 2) % total - total / 2) >= least and not taken(at) then
				from = at
			end
		end
	end
	if hp.closed and not from then
		error("That loop can't be split there: it's cut in a second place too, across from there, and nowhere along it is clear for that.", 0)
	end
	local cut = RoadSplit.halves(rec, pd, hp, s, from)
	local start = from or 0
	-- (whether point p, on it or by it, goes with the second half)
	local function past(p: any): boolean
		local u = Driveways.spot({ hp = hp }, p).s
		return (if from then (u - from) % total else u) > cut.at
	end
	local function kept(p: any): boolean
		local q = pointOf(p)
		return q ~= nil and past(q)
	end
	local to = ask.newId

	local settings = rec.settings
	if hp.closed then
		settings = table.clone(settings)
		settings.Closed = false
	end
	local left, right = table.clone(rec), table.clone(rec)
	left.points, left.settings, left.part = cut.left, settings, cut.parts[1]
	right.id, right.model, right.pivot, right.moved, right.points, right.settings = to, nil, nil, nil, cut.right, settings
	right.part = cut.parts[2]
	right.place = rec.model.Parent
	for _, half in { left, right } do
		half.lead, half.linked, half.halves, half.turnsBy, half.turnsTaken = nil, nil, nil, nil, nil
		-- (what stood under the whole of it goes: neither keeps clear of that)
		half.stands, half.spans, half.held = nil, nil, nil
	end
	-- What it's joined to at its ends, and what's joined to those.
	local links = rec.links or {}
	left.links, right.links = {}, {}
	left.links.start = links.start
	right.links.finish = links.finish
	if (settings.Style or DEFAULTS.Style) == "Generated" then
		right.links.start = { id = id, at = "finish" }
		if hp.closed then
			right.links.finish = { id = id, at = "start" }
		end
	end
	left.links = if next(left.links) then left.links else nil
	right.links = if next(right.links) then right.links else nil
	-- Which road the other half is, and how the covers and drains it has all along were spread.
	local pair = type(rec.cut) == "table" and type(rec.cut.pair) == "table" and rec.cut.pair or {}
	left.cut = { pair = { start = if hp.closed then to else pair.start, finish = to }, along = {} }
	right.cut = { pair = { start = id, finish = if hp.closed then id else pair.finish }, along = {} }
	for kind, k in { Manhole = { "Manholes", "ManholeSpacing" }, ["Storm Drain"] = { "StormDrains", "DrainSpacing" } } do
		if rec.settings[k[1]] == true then
			local every = number(rec.settings, k[2])
			local whole, before = Street.spread(rec, kind, every, total)
			left.cut.along[kind] = { whole = whole, from = before + start, every = every, long = cut.at }
			right.cut.along[kind] = { whole = whole, from = before + start + cut.at, every = every, long = total - cut.at }
		end
	end
	-- Its turn lanes, and those of the roads it meets, saved where they lie, so each is found again at the half it's on.
	local function anchored(r: any): any
		return Plan2.anchorTurns(r, recs)
	end
	local turns = anchored(rec)
	if type(turns) == "table" then
		left.turns, right.turns = {}, {}
		for key, raw in turns do
			local half = if type(raw) == "table" and kept(raw.at) then right else left
			half.turns[key] = raw
		end
		left.turns = if next(left.turns) then left.turns else nil
		right.turns = if next(right.turns) then right.turns else nil
	end
	for rid, r in recs do
		if rid == id then
			continue
		end
		for _, e in if r.links then { "start", "finish" } else {} do
			local link = r.links[e]
			if type(link) == "table" and link.id == id and link.at == "finish" then
				r.links = table.clone(r.links)
				r.links[e] = table.clone(link)
				r.links[e].id = to
			end
		end
		for _, e in if r.ramp then { "start", "finish" } else {} do
			if r.ramp[e] == id and past(r.points[if e == "start" then 1 else #r.points]) then
				r.ramp = table.clone(r.ramp)
				r.ramp[e] = to
			end
		end
		local with = false
		for key in if type(r.turns) == "table" then r.turns else {} do
			with = with or string.match(tostring(key), "^(.*)#") == id
		end
		if with then
			local out = {}
			for key, raw in anchored(r) do
				local other, rest = string.match(tostring(key), "^(.*)(#.*)$")
				out[if other == id and type(raw) == "table" and kept(raw.at) then to .. rest else key] = raw
			end
			r.turns = out
		end
	end
	-- What's along it.
	for _, field in { "driveways", "street" } do
		local list = rec[field]
		if type(list) == "table" then
			local a, b = {}, {}
			for _, d in list do
				local second = if type(d) == "table" and d.e then d.e == "finish" else type(d) == "table" and kept(d.a)
				table.insert(if second then b else a, d)
			end
			left[field], right[field] = if #a > 0 then a else nil, if #b > 0 then b else nil
		end
	end
	recs[id], recs[to] = left, right
	-- (the settings a track's crossing with it has of its own)
	local tracks = table.clone(ask.tracks)
	for tid, track in tracks do
		for i, own in track.crossings or {} do
			if type(own) == "table" and own.road == id and kept(own.at) then
				if tracks[tid] == track then
					tracks[tid] = table.clone(track)
					tracks[tid].crossings = table.clone(track.crossings)
				end
				own = table.clone(own)
				own.road = to
				tracks[tid].crossings[i] = own
			end
		end
	end
	local whole = table.clone(cut.left)
	table.move(cut.right, 2, #cut.right, #whole + 1, whole)
	return {
		rec = rec, left = left, right = right, long = { cut.at, total - cut.at }, tracks = tracks,
		follow = { id = id, to = to, past = past, points = whole },
	}
end

-- What a road about to be built again, gone from the place till now, is joined to at its ends (links: as it was last), with the other half
-- of the road it was split from where that's still there, its end right by this one's and free. cut: its own (see above); points; recs: the
-- stored roads, resolved. The links from then on.
function RoadSplit.rejoin(links: any, cut: any, points: { any }, recs: any): any
	local pair = type(cut) == "table" and type(cut.pair) == "table" and cut.pair or {}
	local out = links
	for _, e in { "start", "finish" } do
		local other = pair[e] and recs[pair[e]]
		local at = if e == "start" then "finish" else "start"
		if other and not (out and out[e]) and not (other.linked and other.linked[at])
			and (other.points[if at == "start" then 1 else #other.points] - points[if e == "start" then 1 else #points]).Magnitude < 0.3
		then
			out = if out then table.clone(out) else {}
			out[e] = { id = other.id, at = at }
		end
	end
	return out
end

local TEXT = "Split Roads (click where to cut one)"

-- Its button and note on the tab open, with the panel's functions, ui: { button, note, modes, placing, setPlacing, build, record,
-- setStatus, contextsFor }.
function RoadSplit.button(ui: any)
	local split: any = nil
	ui.modes.split = {
		click = function(hit: any)
			local recs, tracks = RoadData.storedRoads(), RoadData.storedTracks()
			Connect.resolve(recs)
			local ctxOf = ui.contextsFor(recs, true)
			-- (a ramp, a roundabout or a road with none of its own to look up: said by plan)
			local id = Street.clicked(recs, ctxOf, hit.Instance, hit.Position, "only roads can be split")
			local plan = RoadSplit.plan({
				recs = recs, ctxOf = ctxOf, id = id, at = hit.Position, newId = RoadData.HttpService:GenerateGUID(false), tracks = tracks,
			})
			local rec, second = plan.rec, nil
			-- (its kept points moved and not built from yet: which half would they be?)
			local kept = workspace:FindFirstChild(SavedPoints.FOLDER)
			for _, f in if kept then kept:GetChildren() else {} do
				if f:GetAttribute("RoadPointsOf") == rec.id and SavedPoints.edited(f, rec.points) then
					error(string.format("It can't be split yet: its road points (%s, in Workspace > %s) were moved and not built from since. Select "
						.. "that folder and press Build Road From Selection first, or delete it.", f.Name, SavedPoints.FOLDER), 0)
				end
			end
			ui.record("Split Road", function()
				ui.build(plan.left.points, {
					id = plan.left.id, model = rec.model, pivot = rec.pivot, settings = plan.left.settings, split = plan, check = function(built: any)
						for _, b in built do
							second = if b.rec.id == plan.right.id then b.model else second
						end
						if not second then
							error("It can't be split there: its second half couldn't be built.", 0)
						end
					end,
				}, nil, nil, recs)
			end)
			RoadSplit.count += 1
			Config.Selection:Set({ second })
			ui.setStatus(string.format("Split that road in two, %d and %d studs long, joined end to end where you clicked. The second one is "
				.. "selected: change its settings and apply them, or delete it. Click where to split the next one, or press Stop Splitting "
				.. "Roads.", math.round(plan.long[1]), math.round(plan.long[2])))
		end,
		ended = function()
			split.Text = TEXT
		end,
	}
	split = ui.button(TEXT, function()
		if ui.placing() == "split" then
			ui.setPlacing(nil)
			ui.setStatus("Stopped splitting roads.")
			return
		end
		ui.setPlacing("split")
		split.Text = "Stop Splitting Roads"
		ui.setStatus("Click a road right where it should be cut in two.")
	end)
	ui.note(
		"Split Roads: press it, then click a road where it should be cut. It becomes two roads joined end to end there, lying just where it "
			.. "did, what's on each half staying with it: intersections, ramps, turn lanes, driveways, street features, tram lines and "
			.. "stops. Then either can have settings of its own, or be deleted. A loop is cut across from there too. It can't be cut right "
			.. "at an intersection, a ramp, a level crossing, on a banked curve or through anything placed on the road: click clear of it.",
		"Click a road to cut it in two there; each half can then be changed on its own."
	)
end

return RoadSplit
