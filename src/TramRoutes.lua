--[[
	TramRoutes: Where a tram line runs along the built roads (TramRoutes.new): the way from each of its points to the next, along
	the road both lie on or through the intersections (and ends joined end to end) between them, the shortest there is; and
	each of its tracks' own line along that (lines): in its lane, turning from one road into the next round as wide a curve as
	stays on the pavement. Everything's in the world's own frame, whichever side traffic keeps to; heights are found on
	what's built (see Trams).
]]

local Config = require(script.Parent.Config)
local BankLevels = require(script.Parent.BankLevels)
local Connections = require(script.Parent.Connections)
local Junctions = require(script.Parent.Junctions)
local Lanes = require(script.Parent.Lanes)
local Mirror = require(script.Parent.Mirror)
local RingPaving = require(script.Parent.RingPaving)
local RoadContext = require(script.Parent.RoadContext)
local Street = require(script.Parent.Street)
local TemplateRoads = require(script.Parent.TemplateRoads)

local DEFAULTS = Config.DEFAULTS
local Connect = Connections.Connect
local Ring = RingPaving.Ring
local TemplateRoad = TemplateRoads.TemplateRoad
local edgeLineAt = Lanes.edgeLineAt
local roadContext = RoadContext.roadContext
local roadJunctions = Junctions.roadJunctions
local roadPoint = RoadContext.roadPoint

local TramRoutes: any = {}

-- how much further round a way through an intersection counts than its length; how far off a road a point on it may be; how
-- near one another two tracks side by side may lie (their middles), in gauges; how near a road's open end a line has to start
-- (or finish) to run right to it
local TURN, BESIDE, APART, OUT = 14, 5, 2.1, 8
-- how far a line ends before the island in the middle of a cul-de-sac's circle
local ISLAND = 3
TramRoutes.APART = APART
-- how much further round a way by a road on another level than a point's counts (see levels)
local OTHER = 400
-- how far either side of its track's middle a tram reaches, in gauges
local TRAM = 0.92
TramRoutes.TRAM = TRAM

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end
local function get(set: any, key: string): any
	local v = set[key]
	return if v == nil then DEFAULTS[key] else v
end

-- What a point lies on, `found` ({ id, off (how far past its edge), up (how far over or under it), ... }), the nearest first, those on
-- another level (level: another's nearer its height, by a deck's) last.
function TramRoutes.levels(found: { any }): { any }
	local least = math.huge
	for _, f in found do
		least = math.min(least, f.up)
	end
	for _, f in found do
		f.level = f.up > least + Config.deckGap()
	end
	table.sort(found, function(a: any, b: any): boolean
		if a.level ~= b.level then
			return b.level
		elseif math.abs(a.off - b.off) > 0.01 then
			return a.off < b.off
		end
		return a.id < b.id
	end)
	return found
end

-- A line of points, to look along: { pts, cum (how far along each lies), total }.
local function lineOf(pts: { any }): any
	local cum = table.create(#pts, 0)
	for i = 2, #pts do
		cum[i] = cum[i - 1] + (pts[i] - pts[i - 1]).Magnitude
	end
	return { pts = pts, cum = cum, total = cum[#cum] or 0 }
end
-- The point u along line L, and the way it runs there.
local function along(L: any, u: number): (any, any)
	local pts, cum = L.pts, L.cum
	local i = 1
	while i < #pts - 1 and cum[i + 1] < u do
		i += 1
	end
	local d = (pts[i + 1] - pts[i])
	d = if d.Magnitude > 1e-9 then d.Unit else Vector3.xAxis
	return pts[i] + d * (u - cum[i]), d
end
-- Where along L the point on it nearest q (in plan) lies.
local function nearestOn(L: any, q: any): number
	local best, at = math.huge, 0
	for i = 2, #L.pts do
		local a, v = L.pts[i - 1], flat(L.pts[i] - L.pts[i - 1])
		local f = math.clamp(flat(q - a):Dot(v) / math.max(v:Dot(v), 1e-9), 0, 1)
		local d = (flat(a) + v * f - flat(q)).Magnitude
		if d < best then
			best, at = d, L.cum[i - 1] + (L.cum[i] - L.cum[i - 1]) * f
		end
	end
	return at
end
-- The part of L from u0 to u1, as points.
local function part(L: any, u0: number, u1: number): { any }
	local out = { (along(L, u0)) }
	for i, p in L.pts do
		if L.cum[i] > u0 + 0.05 and L.cum[i] < u1 - 0.05 then
			table.insert(out, p)
		end
	end
	table.insert(out, (along(L, u1)))
	return out
end
TramRoutes.lineOf, TramRoutes.along, TramRoutes.nearestOn, TramRoutes.part = lineOf, along, nearestOn, part

-- Road rec as its lanes are laid with part markings, whatever it draws them with.
local function asParts(rec: any): any
	if (rec.settings.Style or DEFAULTS.Style) ~= "Generated" or not (rec.settings.MarkingStyle == "Texture" or rec.settings.RoadMesh) then
		return rec
	end
	local use = table.clone(rec)
	use.settings = table.clone(rec.settings)
	use.settings.MarkingStyle, use.settings.RoadMesh = "Parts", false
	return use
end

-- recs: the stored roads (see RoadData.storedRoads), resolved (Connect.resolve). levelsOf (optional): where each stays level
-- however it banks (see BankLevels.new); without it, all of them count as unbanked.
function TramRoutes.new(recs: any, levelsOf: any?): any
	local R: any = { recs = recs }

	-- Road id's context (see RoadContext), one with texture markings as if they were parts; nil for a ramp, or one that has none.
	local ctxs: { [string]: any } = {}
	function R.ctx(id: string): any
		if ctxs[id] == nil then
			local rec, ctx = recs[id], nil
			if rec and not rec.ramp and #rec.points >= 2 then
				local ok, c = pcall(roadContext, asParts(rec))
				ctx = if ok and c then c else TemplateRoad.context(rec)
			end
			ctxs[id] = ctx or false
		end
		return ctxs[id] or nil
	end

	-- How high the surface of road id lies at plan point q, leaning as it's built (see BankLevels), and how far off its middle q is;
	-- nil where it isn't banked. reach (optional): how far out it leans on: past that, as high as there.
	local leaning: { [string]: any } = {}
	function R.height(id: string, q: any, reach: number?): (number?, number?)
		if leaning[id] == nil then
			local rec = recs[id]
			local level = if levelsOf and rec and #rec.points >= 2 and BankLevels.wanted(rec) then levelsOf(id) else nil
			local ok, c = false, nil
			if level then
				ok, c = pcall(roadContext, asParts(rec), level)
			end
			leaning[id] = if ok and c then c.hp else false
		end
		local hp = leaning[id]
		local pr = if hp then hp.project(q) else nil
		if not pr or not pr.seg then
			return nil, nil
		end
		local sg = hp.segs[pr.seg]
		local k = if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * (pr.s - hp.cum[pr.seg]) / math.max(sg.len, 1e-9) else 0
		return pr.foot.Y + k * (if reach then math.clamp(pr.lateral, -reach, reach) else pr.lateral), math.abs(pr.lateral)
	end
	-- Points pts along road id, as high as it leans there, with more of them between to follow that.
	local function raised(id: string, pts: { any }): { any }
		if not R.height(id, pts[1]) then
			return pts
		end
		local out = {}
		for i, p in pts do
			local a = pts[i - 1]
			local n = if a then math.ceil(flat(p - a).Magnitude / 6) else 1
			for k = 1, n do
				local q = if a then a:Lerp(p, k / n) else p
				table.insert(out, Vector3.new(q.X, R.height(id, q) or q.Y, q.Z))
			end
		end
		return out
	end

	-- Where road id meets others: { other, s (how far along it), so (along the other) }.
	local meets: { [string]: { any } } = {}
	function R.meets(id: string): { any }
		if meets[id] then
			return meets[id]
		end
		local list: { any } = {}
		meets[id] = list
		local rec, a = recs[id], R.ctx(id)
		if not a then
			return list
		end
		local others = {}
		for _, o in rec.joins or {} do
			others[o] = true
		end
		local function ended(e: string, c: any): number
			return if e == "start" then 0 else c.hp.total
		end
		for oid, o in recs do
			for _, j in o.joins or {} do
				if j == id then
					others[oid] = true
				end
			end
			for e, link in o.links or {} do
				if type(link) == "table" and link.id == id and oid ~= id and R.ctx(oid) then
					table.insert(list, { other = oid, s = ended(link.at, a), so = ended(e, R.ctx(oid)) })
				end
			end
		end
		for e, link in rec.links or {} do
			if type(link) == "table" and recs[link.id] and link.id ~= id and R.ctx(link.id) then
				table.insert(list, { other = link.id, s = ended(e, a), so = ended(link.at, R.ctx(link.id)) })
			end
		end
		local function joining(c: any): any
			return setmetatable({ join = true }, { __index = c })
		end
		for oid in others do
			local b = if oid ~= id and recs[oid] and not recs[oid].ramp then R.ctx(oid) else nil
			for _, j in (if b then roadJunctions(joining(a), joining(b)) else {}) do
				local mine = j.minor.rec.id == id
				local p = roadPoint(j.minor, j.s)
				local over = j.major.hp.project(p).s
				table.insert(list, { other = oid, s = if mine then j.s else over, so = if mine then over else j.s })
			end
		end
		table.sort(list, function(x: any, y: any): boolean
			return if x.s ~= y.s then x.s < y.s else x.other < y.other
		end)
		return list
	end

	-- The stretches of road id inside roundabouts it passes through (or ends in), { from, to } along it: only the ring's paved there.
	local shuts: { [string]: { any } } = {}
	function R.shut(id: string): { any }
		if shuts[id] then
			return shuts[id]
		end
		local list: { any } = {}
		shuts[id] = list
		local c = R.ctx(id)
		if not c or c.roundabout then
			return list
		end
		local by: { [string]: { number } } = {}
		for _, m in R.meets(id) do
			local o = R.ctx(m.other)
			if o and o.roundabout then
				by[m.other] = by[m.other] or { 0, c.hp.total }
				table.insert(by[m.other], m.s)
			end
		end
		for rid, marks in by do
			local ring = Ring.shape(recs[rid])
			table.sort(marks)
			for i = 2, #marks do
				local a, b = marks[i - 1], marks[i]
				if b - a > 1 and flat((c.hp.point((a + b) / 2)) - ring.center).Magnitude < ring.rc - 1 then
					table.insert(list, { a, b })
				end
			end
		end
		return list
	end

	-- Where along road id lines can run: from end to end, but clear of the island in the middle of a cul-de-sac's circle there.
	function R.open(id: string): (number, number)
		local c = R.ctx(id)
		local from, to = 0, c.hp.total
		for _, d in if c.hp.closed or c.roundabout then {} else recs[id].street or {} do
			local _, island = 0, 0
			if type(d) == "table" and d.kind == "Cul-De-Sac" and not (recs[id].linked and recs[id].linked[d.e]) then
				_, island = Street.circle(Street.settings(d.kind, d.set), c.W)
			end
			if island > 0 then
				from = if d.e == "start" then math.min(island + ISLAND, to / 2) else from
				to = if d.e == "start" then to else math.max(to - island - ISLAND, to / 2)
			end
		end
		return from, to
	end

	-- The roads point q lies on (or just beside): { id, s, x (how far out to its right), off (how far past its edge), level (whether
	-- another there lies nearer q's own height, by a deck's: this one passes over or under it) }, the nearest first, those on
	-- another level last.
	function R.locate(q: any): { any }
		local found = {}
		for id, rec in recs do
			if rec.ramp or #rec.points < 2 then
				continue
			end
			local pad = 60 + TemplateRoad.reach(rec.settings) + 2 * (tonumber(rec.settings.SidewalkWidth) or 0)
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for _, p in rec.points do
				x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
			end
			local c = if q.X > x0 - pad and q.X < x1 + pad and q.Z > z0 - pad and q.Z < z1 + pad then R.ctx(id) else nil
			local pr = if c then c.hp.project(q) else nil
			if pr and pr.seg then
				local walk = if c.sidewalk and (c.sidewalk[1] or c.sidewalk[-1]) then tonumber(c.sidewalkW) or 0 else 0
				local off = pr.dist - c.W / 2
				local gone = false
				for _, z in R.shut(id) do
					gone = gone or (pr.s > z[1] + c.W / 2 and pr.s < z[2] - c.W / 2)
				end
				if off <= walk + BESIDE and math.abs(pr.foot.Y - q.Y) < 8 + (tonumber(c.slack) or 0) and not gone then
					local from, to = R.open(id)
					table.insert(found, {
						id = id, s = math.clamp(pr.s, from, to), x = pr.lateral, off = math.max(off, 0), up = math.abs(pr.foot.Y - q.Y),
					})
				end
			end
		end
		return TramRoutes.levels(found)
	end

	-- The road a line laid all along one (its points: that one's) lies all along now that it's been moved: its ends by that road's
	-- own, and all of it on it; nil: none.
	function R.whole(points: { any }): string?
		local best: string?, least = nil, math.huge
		for id, rec in recs do
			local n = #rec.points
			if rec.ramp or n < 2 or #points < 2 then
				continue
			end
			local a, b, p, q = rec.points[1], rec.points[n], points[1], points[#points]
			local off = math.min((p - a).Magnitude + (q - b).Magnitude, (p - b).Magnitude + (q - a).Magnitude)
			local c = if off < 60 and off < least then R.ctx(id) else nil
			local on = c ~= nil
			for _, v in if c then points else {} do
				local pr = c.hp.project(v)
				-- (its points are that one's, which lie under it by its Height Offset)
				local up = pr.foot.Y - v.Y
				on = on and pr.dist < c.W / 2 + BESIDE and math.min(math.abs(up), math.abs(up - (tonumber(rec.settings.HeightOffset) or 0))) < 8
			end
			if on then
				best, least = id, off
			end
		end
		return best
	end

	-- The way from a to b (each { id, s }): its length, and its legs { id, s0, s1 }; math.huge where there's none. (A
	-- roundabout is gone round the way its traffic goes: on along it; a road through one, only up to it.)
	local function run(id: string, s0: number, s1: number): (number, number)
		local c = R.ctx(id)
		local total = c.hp.total
		local function open(to: number): boolean
			local lo, hi = math.min(s0, to), math.max(s0, to)
			for _, z in R.shut(id) do
				for _, lap in if c.hp.closed then { -total, 0, total } else { 0 } do
					if lo < z[2] + lap - 0.5 and hi > z[1] + lap + 0.5 then
						return false
					end
				end
			end
			return true
		end
		if c.hp.closed then
			local on = (s1 - s0) % total
			local back = on - total
			if c.roundabout or (on <= -back and open(s0 + on)) then
				return on, s0 + on
			elseif open(s0 + back) then
				return -back, s0 + back
			end
			return if open(s0 + on) then on else math.huge, s0 + on
		end
		return if open(s1) then math.abs(s1 - s0) else math.huge, s1
	end
	local function way(a: any, b: any): (number, { any })
		if a.id == b.id then
			local len, to = run(a.id, a.s, b.s)
			if len < math.huge then
				return len, { { id = a.id, s0 = a.s, s1 = to } }
			end
		end
		-- (each place two roads meet is come to once, by the shortest way)
		local costs: { [string]: number }, from: { [string]: any } = {}, {}
		local open: { any } = { { id = a.id, s = a.s, cost = 0, key = "a" } }
		costs.a = 0
		local done: { [string]: boolean } = {}
		local best, last = math.huge, nil
		while #open > 0 do
			local k = 1
			for i, n in open do
				if n.cost < open[k].cost then
					k = i
				end
			end
			local n = table.remove(open, k) :: any
			if done[n.key] or n.cost >= best then
				continue
			end
			done[n.key] = true
			if n.id == b.id then
				local len, to = run(n.id, n.s, b.s)
				if n.cost + len < best then
					best, last = n.cost + len, { node = n, s1 = to }
				end
			end
			for _, m in R.meets(n.id) do
				local len, to = run(n.id, n.s, m.s)
				local key = string.format("%s|%.1f", m.other, m.so)
				local cost = n.cost + len + TURN
				if len < math.huge and cost < (costs[key] or math.huge) then
					costs[key] = cost
					from[key] = { node = n, s1 = to }
					table.insert(open, { id = m.other, s = m.so, cost = cost, key = key })
				end
			end
		end
		if not last then
			return math.huge, {}
		end
		local legs = {}
		local at: any = last
		while at do
			table.insert(legs, 1, { id = at.node.id, s0 = at.node.s, s1 = at.s1 })
			at = from[at.node.key]
		end
		return best, legs
	end

	-- The legs { id, s0, s1 } along roads through `points` (or whole: all along that road, round any roundabout it's crossed by), in
	-- order, and where on them each point lies ({ id, s, x }); nil and why not, where there's no way.
	function R.route(points: { any }, whole: string?): (any, any)
		if whole then
			local c = R.ctx(whole)
			if not c then
				return nil, "its road is gone"
			end
			local from, to = R.open(whole)
			if #R.shut(whole) == 0 then
				return { { id = whole, s0 = from, s1 = to, all = true } }, {}
			end
			for _, z in R.shut(whole) do
				from = if z[1] < 0.5 then z[2] else from
				to = if z[2] > c.hp.total - 0.5 then z[1] else to
			end
			local cost, legs = way({ id = whole, s = from }, { id = whole, s = to })
			if cost == math.huge then
				return nil, "there's no way along it round the roundabout on it"
			end
			return legs, {}
		end
		-- (a point in the middle of an intersection may be on either road: whichever makes the shortest way of it all)
		local places = {}
		for i, q in points do
			local found = R.locate(q)
			if #found == 0 then
				return nil, string.format("point %d isn't on a road", i)
			end
			places[i] = found
		end
		local sums: any, back = {}, {}
		for j, p in places[1] do
			sums[j] = p.off + (if p.level then OTHER else 0)
		end
		for i = 2, #places do
			local nextSums = {}
			back[i] = {}
			for j, p in places[i] do
				nextSums[j] = math.huge
				for k, o in places[i - 1] do
					if sums[k] < math.huge then
						local cost, legs = way(o, p)
						cost += 3 * p.off + (if p.level then OTHER else 0)
						if sums[k] + cost < nextSums[j] then
							nextSums[j] = sums[k] + cost
							back[i][j] = { k = k, legs = legs }
						end
					end
				end
			end
			sums = nextSums
			local any = false
			for _, c in sums do
				any = any or c < math.huge
			end
			if not any then
				return nil, string.format("no roads lead from point %d to point %d (roads meet at intersections, with Auto Intersections on)", i - 1, i)
			end
		end
		local j, least = 1, math.huge
		for k, c in sums do
			if c < least then
				j, least = k, c
			end
		end
		local all = {}
		local at = {}
		for i = #places, 1, -1 do
			at[i] = { id = places[i][j].id, s = places[i][j].s, x = places[i][j].x }
			local b = if i > 1 then back[i][j] else nil
			if b then
				for k = #b.legs, 1, -1 do
					table.insert(all, 1, b.legs[k])
				end
				j = b.k
			end
		end
		-- (one leg for each stretch of one road, however many points lie along it)
		local legs: { any } = {}
		for _, l in all do
			local last = legs[#legs]
			if last and last.id == l.id and math.abs(last.s1 - l.s0) < 0.5 then
				local a, b = last.s1 - last.s0, l.s1 - l.s0
				if a * b < 0 and math.abs(a) > 1 and math.abs(b) > 1 then
					return nil, "the line turns back on itself on one road: end it there, and start another"
				end
				last.s1 = l.s1
			elseif not last or last.id ~= l.id or math.abs(l.s1 - l.s0) > 0.5 then
				table.insert(legs, table.clone(l))
			end
		end
		-- (one starting or finishing by a road's open end: right to it)
		local function out(l: any, s: number, away: boolean): number
			local c = R.ctx(l.id)
			local first, final = R.open(l.id)
			local to = if away then first else final
			if c.hp.closed or math.abs(s - to) > OUT then
				return s
			end
			for _, m in R.meets(l.id) do
				if math.abs(m.s - to) < 20 then
					return s
				end
			end
			return to
		end
		local first, last = legs[1], legs[#legs]
		if first and first.s0 ~= first.s1 then
			first.s0 = out(first, first.s0, first.s1 > first.s0)
		end
		if last and last.s0 ~= last.s1 then
			last.s1 = out(last, last.s1, last.s1 < last.s0)
		end
		return legs, at
	end

	-- A line's points moved onto the roads they were on (at: see route), where those have been moved from under them since. held:
	-- the line has been moved itself, onto roads or off them: a point on any road stays there.
	function R.carried(points: { any }, at: any, held: boolean?): { any }
		local out = table.clone(points)
		for i, a in if type(at) == "table" then at else {} do
			local c = if points[i] and type(a) == "table" and recs[a.id] then R.ctx(a.id) else nil
			if c then
				local found = R.locate(points[i])
				local on = held and #found > 0
				for _, f in found do
					on = on or f.id == a.id
				end
				if not on then
					local p, sg = c.hp.point(math.clamp(tonumber(a.s) or 0, 0, c.hp.total))
					out[i] = p + flat(sg.r).Unit * math.clamp(tonumber(a.x) or 0, -c.W / 2, c.W / 2)
				end
			end
		end
		return out
	end

	-- Tracks' middles xs (how far out to road c's right each lies, from the left; need: how far apart), each moved as little as
	-- keeps its trams clear of what stands along the road (see Lanes.standing) between lo and hi; nil where there's no room.
	local function cleared(c: any, xs: { number }, gauge: number, need: number, lo: number, hi: number): { number }?
		local walls = c.walls or {}
		-- (how near one a track's middle may be: a tram passing it, or its wheels a curb)
		local function near(w: any): number
			return if w.low then gauge / 2 + 0.7 else TRAM * gauge + 0.15
		end
		local function fits(x: number): boolean
			for _, w in walls do
				if x > w.lo - near(w) and x < w.hi + near(w) then
					return false
				end
			end
			return true
		end
		if fits(xs[1]) and (not xs[2] or fits(xs[2])) then
			return xs
		end
		local best, least = nil, #xs * c.layout.laneW + 1
		local function try(a: number, b: number?)
			local far = math.abs(a - xs[1]) + (if b then math.abs(b - xs[2]) else 0)
			if far < least and a >= lo and (b or a) <= hi and (not b or b - a > need - 1e-3) and fits(a) and (not b or fits(b)) then
				best, least = { a, b :: any }, far
			end
		end
		local beside = {}
		for _, w in walls do
			table.insert(beside, w.lo - near(w) - 1e-3)
			table.insert(beside, w.hi + near(w) + 1e-3)
		end
		if #xs == 1 then
			for _, a in beside do
				try(a)
			end
			return best
		end
		for _, a in { xs[1], table.unpack(beside) } do
			try(a, a + need)
			for _, b in { xs[2], table.unpack(beside) } do
				try(a, b)
				try(b - need, b)
			end
		end
		return best
	end

	-- How far out to road c's right the track for trams going `dir` along it lies (1: on along it, -1: back), as settings `set`
	-- have it, `count` tracks (one each way, or one alone); nil and why not where there's no room for them.
	function R.lane(c: any, dir: number, set: any, count: number): (number?, string?)
		local L = c.layout
		local place = get(set, "TramPosition")
		local gauge = math.max(tonumber(get(set, "TramGauge")) or 5, 1)
		local hand = if c.template then 1 else Mirror.hand(c.rec.settings)
		local side = hand * dir
		local need = APART * gauge
		local median = (tonumber(L.median) or 0)
		local lanes = math.max(math.floor(L.lanes or 1), 1)
		-- (how far out either way a track's middle may be, its rails on the road)
		local most = c.W / 2 - gauge / 2 - 0.6
		local lo, hi = -most, most
		local xs: { number }
		if c.roundabout then
			xs = { L.center }
		elseif place == "Middle" then
			local shut = L.island or L.gap
			for _, w in c.walls or {} do
				shut = shut or w.median
			end
			if c.twoWay and median > 0.01 and shut then
				return nil, "a road it runs down the middle of has a raised, grass or open median there, or a median barrier: pick Inner Lanes or "
					.. "Outer Lanes, or give that road a flat one (Road > Median)"
			end
			xs = if count == 1 then { L.center } else { L.center - need / 2, L.center + need / 2 }
		elseif c.twoWay then
			local function laneOf(s: number): number
				return if place == "Outer Lanes" then s * (edgeLineAt(L, s) - L.laneW / 2) else L.center + s * (median + L.laneW / 2)
			end
			if count == 1 then
				xs = { math.clamp(laneOf(side), -math.max(most, 0), math.max(most, 0)) }
				-- (on its own side of the road)
				if side > 0 then
					lo = L.center
				else
					hi = L.center
				end
			else
				-- (two as far apart as two trams need, where the lanes are narrower, or lie to one side)
				if 2 * most < need then
					return nil, "a road it runs along is too narrow for two tracks: pick One Track, or widen it"
				end
				local a, b = laneOf(-1), laneOf(1)
				if b - a < need then
					local mid = (a + b) / 2
					a, b = mid - need / 2, mid + need / 2
				end
				local over = math.max(b - most, 0) + math.min(a + most, 0)
				xs = { math.max(a - over, -most), math.min(b - over, most) }
			end
		elseif count == 2 then
			-- (one way: its lanes from the right; two tracks in two of them side by side)
			if L.innerL + L.innerR < need + gauge + 0.6 then
				return nil, "a one-way road it runs along is too narrow for two tracks: pick One Track, and lay another line back along the next street"
			end
			local mid = if place == "Outer Lanes" then L.innerR - math.max(L.laneW, need) else (L.innerR - L.innerL) / 2
			if lanes % 2 == 1 and place ~= "Outer Lanes" and lanes > 1 then
				mid += L.laneW / 2
			end
			local apart = math.max(if lanes > 1 then L.laneW else 0, need)
			mid = math.clamp(mid, -L.innerL + apart / 2 + gauge / 2 + 0.3, L.innerR - apart / 2 - gauge / 2 - 0.3)
			xs = { mid - apart / 2, mid + apart / 2 }
		else
			local k = if place == "Outer Lanes" then 1 else math.ceil(lanes / 2)
			xs = { L.innerR - (k - 0.5) * L.laneW }
		end
		local moved = cleared(c, xs, gauge, need, lo, hi)
		if not moved then
			return nil, "what stands between the lanes of a road it runs along (a barrier, posts or curbs) leaves its trams no room: pick another Run Along or One Track, or take that away"
		end
		-- (a roundabout's ring is laid out with its right on its outside, whichever way round its traffic goes)
		return moved[if #xs == 2 and side > 0 then 2 else 1] * (if c.roundabout then hand else 1), nil
	end

	-- The tracks' own lines along `legs`, as settings `set` have them: each { pts (its middle's points, at about the road's
	-- height), way (1: trams go on along the legs, -1: back) }; nil and why not. onRoad(q, reach): whether plan point q, about
	-- that high, lies on a road's pavement (see Trams). stands(q, r, gauge) (optional): what stands in the way of a tram at q, r
	-- to its right (a name), if anything does. notes: what's said of them ({ tight = the tightest turn laid, off = how many run
	-- off the pavement, stands = what stands in the way in one }).
	function R.lines(legs: { any }, set: any, onRoad: (any) -> boolean, stands: any?): (any, any)
		local count = if get(set, "TramTracks") == "One Track" then 1 else 2
		local gauge = math.max(tonumber(get(set, "TramGauge")) or 5, 1)
		local wanted = math.clamp(tonumber(get(set, "TramTurnRadius")) or 40, 8, 400)
		local notes: any = { tight = math.huge, off = 0 }
		local out = {}
		for _, track in (if count == 2 then { 1, -1 } else { 1 }) do
			local lines, spans = {}, {}
			for i, l in legs do
				local c = R.ctx(l.id)
				local dir = if l.s1 >= l.s0 then 1 else -1
				local from, to = l.s0, l.s1
				if c.roundabout and track < 0 then
					-- (round the rest of the ring, the way its traffic goes: from where the others leave it on to where they come in;
					-- laid from the start of the line on, so backwards)
					local total = c.hp.total
					from, to = l.s1 - total, l.s0
					from, to = to, from
					dir = -1
				end
				local x, why = R.lane(c, if track > 0 then dir else -dir, set, count)
				if not x then
					return nil, why
				end
				-- (its line that far out, and on past both ends for the turns to be found on: but one all the way round a loop)
				local lo, hi = math.min(from, to), math.max(from, to)
				local more = 60
				local pts = {}
				local hp = c.hp
				local round = l.all and hp.closed
				if hp.closed then
					pts = TramRoutes.between(hp, x, lo - (if round then 0 else more), hi + (if round then 0 else more))
					if c.roundabout then
						pts = TramRoutes.rounded(pts, Ring.shape(c.rec).center)
					end
				else
					pts = TramRoutes.between(hp, x, math.max(lo - more, 0), math.min(hi + more, hp.total))
					if lo - more < 0 then
						table.insert(pts, 1, pts[1] + (pts[1] - pts[2]).Unit * (more - lo))
					end
					if hi + more > hp.total then
						local n = #pts
						table.insert(pts, pts[n] + (pts[n] - pts[n - 1]).Unit * (hi + more - hp.total))
					end
				end
				pts = raised(l.id, pts)
				if dir < 0 then
					local back = {}
					for k = #pts, 1, -1 do
						table.insert(back, pts[k])
					end
					pts = back
				end
				local L = lineOf(pts)
				lines[i] = L
				local p0, sg0 = roadPoint(c, from)
				local p1, sg1 = roadPoint(c, to)
				spans[i] = { nearestOn(L, p0 + sg0.r * x), nearestOn(L, p1 + sg1.r * x) }
				if round then
					spans[i] = { 0, L.total }
				end
			end
			-- where each leg's line turns into the next's
			local turns = {}
			for i = 1, #legs - 1 do
				local A, B = lines[i], lines[i + 1]
				local near = roadPoint(R.ctx(legs[i].id), legs[i].s1)
				local best, ua, ub = math.huge, nil, nil
				for m = 2, #A.pts do
					local p, r = A.pts[m - 1], A.pts[m] - A.pts[m - 1]
					for n = 2, #B.pts do
						local q, w = B.pts[n - 1], B.pts[n] - B.pts[n - 1]
						local den = r.X * w.Z - r.Z * w.X
						if math.abs(den) > 1e-6 * r.Magnitude * w.Magnitude then
							local t = ((q.X - p.X) * w.Z - (q.Z - p.Z) * w.X) / den
							local u = ((q.X - p.X) * r.Z - (q.Z - p.Z) * r.X) / den
							if t >= 0 and t <= 1 and u >= 0 and u <= 1 then
								local d = flat(p + r * t - near).Magnitude
								if d < best then
									best, ua, ub = d, A.cum[m - 1] + r.Magnitude * t, B.cum[n - 1] + w.Magnitude * u
								end
							end
						end
					end
				end
				if not ua or best > 90 then
					ua, ub = nearestOn(A, near), nearestOn(B, near)
				end
				turns[i] = { a = ua, b = ub }
			end
			local pts: { any } = {}
			local function push(list: { any })
				for _, p in list do
					if #pts == 0 or flat(p - pts[#pts]).Magnitude > 0.05 then
						table.insert(pts, p)
					end
				end
			end
			local at = spans[1][1]
			for i, L in lines do
				local t = turns[i]
				if not t then
					if spans[i][2] > at + 0.2 then
						push(part(L, at, spans[i][2]))
					end
					break
				end
				-- (how much room each side of the turn has: half the way to the turns before and after it)
				local before = if i == 1 then t.a - at - 0.5 else (t.a - turns[i - 1].b) / 2
				local after = if turns[i + 1] then (turns[i + 1].a - t.b) / 2 else spans[i + 1][2] - t.b - 0.5
				local room = math.max(math.min(before, after), 0.5)
				local _, da = along(L, t.a)
				local _, db = along(lines[i + 1], t.b)
				da, db = flat(da).Unit, flat(db).Unit
				local turned = math.acos(math.clamp(da:Dot(db), -1, 1))
				local function curve(d: number): { any }
					local p, tp = along(L, t.a - d)
					local q, tq = along(lines[i + 1], t.b + d)
					local len = flat(q - p).Magnitude
					local a = math.acos(math.clamp(flat(tp).Unit:Dot(flat(tq).Unit), -1, 1))
					-- (a cubic pulled as far as a circle's arc would be)
					local pull = if a > 0.02 then 4 / 3 * math.tan(a / 4) * len / (2 * math.sin(a / 2)) else len / 3
					local h0, h1 = p + tp * pull, q - tq * pull
					local list = {}
					local n = math.max(math.ceil(len / 1.5), 6)
					for k = 0, n do
						local u = k / n
						local v = 1 - u
						table.insert(list, p * v ^ 3 + h0 * (3 * v * v * u) + h1 * (3 * v * u * u) + q * u ^ 3)
					end
					return list
				end
				local chosen: any, least = nil, math.huge
				local offRoad, inWay = 0, nil
				if turned < math.rad(12) then
					-- (straight on: a gentle shift from one lane to the other)
					local p, q = along(L, t.a), along(lines[i + 1], t.b)
					local shift = flat(q - p).Magnitude
					chosen = curve(math.min(math.clamp(math.sqrt(80 * shift), 8, 45), room))
				else
					local tan = math.tan(turned / 2)
					local tried = {}
					for _, r in { wanted, 60, 52, 45, 40, 36, 32, 28, 25, 22, 19, 17, 15, 13, 11 } do
						if r <= wanted then
							local d = math.min(r * tan, room)
							if not tried[d] then
								tried[d] = true
								local list = curve(d)
								local missed, hits, what = 0, 0, nil
								for k = 2, #list - 1 do
									local v = flat(list[k + 1] - list[k - 1])
									local out2 = Vector3.new(-v.Z, 0, v.X).Unit
									for _, x in { -gauge / 2 - 0.5, gauge / 2 + 0.5 } do
										missed += if onRoad(list[k] + out2 * x) then 0 else 1
									end
									local it = if stands and missed < least then stands(list[k], out2, gauge) else nil
									what = what or it
									hits += if it then 1 else 0
								end
								-- (as wide as stays on the pavement and clear of what stands on it, or strays least)
								if missed + hits < least then
									chosen, least = list, missed + hits
									offRoad, inWay = missed, what
									notes.last = d / math.max(tan, 1e-3)
								end
								if missed + hits == 0 then
									break
								end
							end
						end
					end
					notes.tight = math.min(notes.tight, notes.last or math.huge)
					notes.off += if offRoad > 2 then 1 else 0
					notes.stands = notes.stands or inWay
				end
				local d0 = nearestOn(L, chosen[1])
				if d0 > at + 0.2 then
					push(part(L, at, d0))
				end
				push(chosen)
				at = nearestOn(lines[i + 1], chosen[#chosen])
			end
			table.insert(out, { pts = pts, way = track })
		end
		return out, notes
	end
	return R
end

-- Path hp's line x studs out to its right from s0 to s1 (either may be on another lap of a loop), mitred at its bends.
function TramRoutes.between(hp: any, x: number, s0: number, s1: number): { any }
	local segs, count, total = hp.segs, #hp.segs, hp.total
	local function at(s: number): any
		local p, sg = hp.point(s)
		return p + Vector3.new(sg.r.X, 0, sg.r.Z).Unit * x
	end
	local out = { at(s0) }
	local marks: { any } = {}
	for _, lap in if hp.closed then { -2 * total, -total, 0, total, 2 * total } else { 0 } do
		for i = if hp.closed then 1 else 2, count do
			local s = hp.cum[i] + lap
			if s > s0 + 0.05 and s < s1 - 0.05 then
				local a, b = segs[if i > 1 then i - 1 else count], segs[i]
				local m = Vector3.new(a.r.X + b.r.X, 0, a.r.Z + b.r.Z)
				m = if m.Magnitude > 1e-3 then m.Unit else b.r
				table.insert(marks, { s, b.a + m * (x / math.max(m:Dot(b.r), 0.25)) })
			end
		end
	end
	table.sort(marks, function(a: any, b: any): boolean
		return a[1] < b[1]
	end)
	for _, m in marks do
		table.insert(out, m[2])
	end
	table.insert(out, at(s1))
	return out
end

-- Points pts round `center`, more of them between, so they run round it instead of straight from one to the next.
function TramRoutes.rounded(pts: { any }, center: any): { any }
	local out = { pts[1] }
	for i = 2, #pts do
		local a, b = flat(pts[i - 1] - center), flat(pts[i] - center)
		local turn = math.atan2(a.Z * b.X - a.X * b.Z, a:Dot(b))
		local n = math.max(math.ceil(math.abs(turn) / math.rad(3)), 1)
		for k = 1, n - 1 do
			local f = k / n
			local way = CFrame.Angles(0, turn * f, 0) * a.Unit
			local y = pts[i - 1].Y + (pts[i].Y - pts[i - 1].Y) * f
			table.insert(out, flat(center) + way * (a.Magnitude + (b.Magnitude - a.Magnitude) * f) + Vector3.new(0, y, 0))
		end
		table.insert(out, pts[i])
	end
	return out
end

-- The stored roads as a tram line sees them (see new).
function TramRoutes.now(recs: any): any
	Connect.resolve(recs)
	return TramRoutes.new(recs, (BankLevels.new(recs, {})))
end

return TramRoutes
