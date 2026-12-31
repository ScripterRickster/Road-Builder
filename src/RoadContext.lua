--[[
	RoadContext: A built road's context (roadContext): its path, edges and surface, for ramps and intersections to find and
	follow it; and a template road's (TemplateRoad.context).
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local OffsetPath = require(script.Parent.OffsetPath)
local Path = require(script.Parent.Path)
local Lanes = require(script.Parent.Lanes)
local RoadSurface = require(script.Parent.RoadSurface)
local RingPaving = require(script.Parent.RingPaving)
local Templates = require(script.Parent.Templates)
local PieceTemplates = require(script.Parent.PieceTemplates)
local TemplateRoads = require(script.Parent.TemplateRoads)
local RoadData = require(script.Parent.RoadData)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local pieceHeight = OffsetPath.pieceHeight
local computePath = Path.computePath
local markingLines = Lanes.markingLines
local roadSurface = RoadSurface.roadSurface
local Ring = RingPaving.Ring
local currentTemplate = Templates.currentTemplate
local barrierTemplate = PieceTemplates.barrierTemplate
local sidewalkTemplate = PieceTemplates.sidewalkTemplate
local edgeBarriersOn = PieceTemplates.edgeBarriersOn
local medianBarrierOn = PieceTemplates.medianBarrierOn
local TemplateRoad = TemplateRoads.TemplateRoad
local withSettings = RoadData.withSettings
local Tuning = Config.Tuning

-- and how far into it (s wraps around a loop, else clamps); point(s) = that point, segment, index and distance;
-- project(q) = nearest centerline point to q in plan: { s, lateral (+ = right of the road), seg, foot }.
local function pathHelper(pd: any): any
	local segs, closed = pd.segs, pd.closed
	local count = #segs
	local cum: { number } = table.create(count + 1, 0)
	for i, sg in segs do
		cum[i + 1] = cum[i] + sg.len
	end
	local total = cum[count + 1]
	local function at(s)
		s = if closed then s % total else math.clamp(s, 0, total)
		local lo, hi = 1, count
		while lo < hi do
			local mid = (lo + hi + 1) // 2
			if cum[mid] <= s then
				lo = mid
			else
				hi = mid - 1
			end
		end
		return lo, math.min(s - cum[lo], segs[lo].len)
	end
	local function point(s)
		local i, t = at(s)
		local sg = segs[i]
		return sg.a + sg.d * t, sg, i, t
	end
	-- (round the outside of a sharp bend, past both pieces' ends at its corner and as far from either, as far out as the
	-- further of the lines they run along: so offsets from it meet at that corner mitred, as the road's edges do there,
	-- rather than jumping where the nearer piece changes)
	-- (first, last: the only pieces to look at; nil: all of them)
	local function project(q, first: number?, last: number?)
		Config.rest()
		local best = { s = 0, lateral = 0, dist = math.huge }
		for i = first or 1, last or count do
			local sg = segs[i]
			local fx, fz = sg.d.X, sg.d.Z
			local fl2 = fx * fx + fz * fz
			if fl2 > 1e-12 then
				local t = math.clamp(((q.X - sg.a.X) * fx + (q.Z - sg.a.Z) * fz) / fl2, 0, sg.len)
				local foot = sg.a + sg.d * t
				local dx, dz = q.X - foot.X, q.Z - foot.Z
				local dist = math.sqrt(dx * dx + dz * dz)
				local lateral = dx * sg.r.X + dz * sg.r.Z
				-- (as near as the nearest yet, to within float error: whichever lies further out across it, its foot square
				-- to it rather than at the corner)
				local tie = math.abs(dist - best.dist) < 1e-3
				if (tie and math.abs(lateral) > math.abs(best.lateral)) or (not tie and dist < best.dist) then
					best = { s = cum[i] + t, lateral = lateral, dist = dist, seg = i, foot = foot }
				end
			end
		end
		return best
	end
	return { pd = pd, segs = segs, closed = closed, cum = cum, total = total, at = at, point = point, project = project }
end

-- Calls fn(i, t0, t1, s0) for each piece of the centerline between distances lo <= hi: segment i from t0 to t1
-- along it, s0 = distance of its start in the range's terms (on a loop the range may run past either end).
local function eachSegment(hp: any, lo: number, hi: number, fn: any)
	local count: number, total: number, cum: { number } = #hp.segs, hp.total, hp.cum
	local j: number
	if hp.closed then
		local laps = math.floor(lo / total)
		j = hp.at(lo - laps * total) + laps * count
	else
		j = hp.at(lo)
	end
	while hp.closed or j <= count do
		local w = (j - 1) % count
		local s0 = cum[w + 1] + total * ((j - 1 - w) // count)
		if s0 >= hi then
			break
		end
		local len = hp.segs[w + 1].len
		local t0, t1 = math.max(lo - s0, 0), math.min(hi - s0, len)
		if t1 - t0 > 1e-6 then
			fn(w + 1, t0, t1, s0)
		end
		j += 1
	end
end

-- A road a ramp can join: its path and lane layout from its stored settings (nil unless Generated with part markings).
-- level (optional; none: as it lies unbanked): the stretches of it that stay level, its curves otherwise banked where its
-- Banked Curves are on (see Banking.bankPath, BankLevels). humps (optional): where it rises to level crossings (see
-- Crossings), or comes up or down to the roads it stops at (see JoinHeights).
local function roadContext(rec: any, level: { any }?, humps: { any }?): any
	return withSettings(rec.settings, function()
		if S.Style ~= "Generated" or S.MarkingStyle ~= "Parts" or #rec.points < 2 then
			return nil
		end
		local halfW = S.Width / 2
		local reach = halfW * math.tan(math.rad(S.MiterLimit) / 2)
		local pd = computePath(rec.points, reach, halfW, nil, rec.lead)
		if (level and Banking.on()) or humps then
			pd = Banking.bankPath(pd, halfW, reach, level, humps)
		end
		-- how its pieces are laid (triangulated bends, heights), for following its surface
		roadSurface(pd, halfW)
		-- (its edge barriers' template, and as its lanes are laid out the median barrier's width too)
		local bt = if edgeBarriersOn() then barrierTemplate() else nil
		local mbw = if medianBarrierOn() then barrierTemplate(true).width else nil
		local lines, layout = markingLines(bt and bt.width, mbw)
		local shoulderSurface = S.ShoulderLook == "Custom"
		-- (its center lines, as offsets from the middle of its lanes)
		local centers = {}
		for _, line in lines do
			if line[3] and not line[4] then
				table.insert(centers, line[1] - layout.center)
			end
		end
		table.sort(centers)
		-- (a transit lane by the curb on either side: see Lanes.reservedLanes)
		local transitCurb = { [1] = false, [-1] = false }
		for _, rl in Lanes.reservedLanes(layout) do
			if rl.kind == "Transit" and rl.curbside then
				transitCurb[rl.side] = true
			end
		end
		return {
			rec = rec,
			pd = pd,
			hp = pathHelper(pd),
			layout = layout,
			-- (what stands along it, within its edges: see Lanes.standing)
			walls = Lanes.standing(layout, bt and bt.width, mbw),
			centers = centers,
			perDir = S.LanesPerDirection,
			twoWay = S.TwoWay,
			W = S.Width,
			T = S.Thickness,
			-- (its Line Width, and how wide its lines of each kind are: see Lanes.lineWidth)
			lw = S.LineWidth,
			lineW = { Center = Lanes.lineWidth("Center"), Lane = Lanes.lineWidth("Lane"), Edge = Lanes.lineWidth("Edge") },
			edgeLines = S.EdgeLines,
			heightOffset = S.HeightOffset,
			bt = bt,
			barrier = { [1] = S.RightBarrier and bt ~= nil, [-1] = S.LeftBarrier and bt ~= nil },
			shoulder = { [1] = S.RightShoulder, [-1] = S.LeftShoulder },
			-- parking lanes (see Lanes.parkingSpan): which sides
			parking = { [1] = S.RightParking, [-1] = S.LeftParking },
			-- transit lanes by the curb (a ramp's opening crosses them: see Ramps' rampOpenings): which sides
			transitCurb = transitCurb,
			-- bike lanes (see shoulderSpan): which sides, and how wide
			bike = { [1] = S.RightBikeLane, [-1] = S.LeftBikeLane },
			bikeW = math.max(S.BikeLaneWidth, 0.5),
			-- (past an emergency lane on that side, at the road's edge: see laneLayout)
			bikeOut = { [1] = layout.spans[1].out, [-1] = layout.spans[-1].out },
			-- (its buffer's width, 0 for none, and whether it's two-way: where it lies across the road, and what's on it)
			bikeBuffer = { [1] = layout.spans[1].buffer and S.BikeBufferWidth or 0, [-1] = layout.spans[-1].buffer and S.BikeBufferWidth or 0 },
			bikeTwoWay = { [1] = layout.spans[1].twoWay == true, [-1] = layout.spans[-1].twoWay == true },
			-- sidewalks (outside the road's edge, where a ramp's pavement goes: they open for it)
			sidewalk = { [1] = S.RightSidewalk, [-1] = S.LeftSidewalk },
			sidewalkW = S.SidewalkWidth,
			platform = S.Platform,
			-- intersections with other roads (see roadJunctions)
			join = S.AutoIntersections,
			reach = S.JoinDistance,
			-- (the Advanced Settings where it meets others, in force only while it's built: the shallowest angle roads join at, how far
			-- apart in height are separate levels; and which of two was given the panel's settings last, see TemplateRoad.shaper)
			joinSin = Tuning.MIN_JOIN_SIN,
			gap = Tuning.LEVEL_GAP,
			given = tonumber(rec.given) or 0,
			givenJoin = tonumber(rec.givenJoin) or tonumber(rec.given) or 0,
			-- (how far its surface, banked, may stand off where it lies level where others meet it: see Banking.most)
			slack = Banking.most(rec.settings),
			corner = {
				radius = math.max(S.CornerRadius, 0.5), segments = math.clamp(math.round(S.CornerSegments), 1, 12), cap = Tuning.CURB_CAP,
			},
			-- emergency lanes with their own surface (parts that ramps have to open)
			shoulderParts = { [1] = S.RightShoulder and shoulderSurface, [-1] = S.LeftShoulder and shoulderSurface },
			-- a roundabout's ring: { center (at its surface), radius (its outer edge's reach), inner (its inner edge's,
			-- square to its pieces) }, see Ring
			roundabout = if rec.roundabout
				then (function(): any
					local shape = Ring.shape(rec)
					local rc, n = shape.rc, math.max(shape.sides, 3)
					return {
						center = shape.center + Vector3.new(0, S.HeightOffset, 0), radius = rc + halfW / math.cos(math.pi / n),
						inner = rc * math.cos(math.pi / n) - halfW,
					}
				end)()
				else nil,
		}
	end)
end

-- Template road rec's context where it meets other roads, as roadContext's for a Generated road (its settings in
-- force): pd its centerline raised to its deck's top (pieces at the heights the template lays them: raise), buildPd as
-- the template is swept along it, W its deck's width, template its profile (see TemplateRoad.profile), tpl the template,
-- sidewalk[side] whether it has a verge that side (laid round a corner, verge[side]); no lanes, lines or barriers of a
-- Generated road's. humps (optional): where it comes up or down to the roads it stops at, as high as its surface is to lie there (see JoinHeights). Nil unless it
-- is a template road whose template has a deck (or can be found).
function TemplateRoad.context(rec: any, humps: { any }?): any
	return withSettings(rec.settings, function(): any
		if S.Style ~= "Model Template" or #rec.points < 2 then
			return nil
		end
		local ok, tpl = pcall(TemplateRoad.analyze)
		local prof = ok and tpl.profile
		if not prof then
			return nil
		end
		local okPath, pd = pcall(computePath, rec.points, tpl.reach, tpl.halfWidth, tpl.halfWidth, TemplateRoad.lead(rec))
		if not okPath then
			return nil
		end
		if humps then
			local under = {}
			for i, h in humps do
				under[i] = table.clone(h)
				under[i].at = function(d: number): number
					return h.at(d) - prof.top
				end
			end
			pd = Banking.bankPath(pd, tpl.halfWidth, tpl.reach, nil, under)
		end
		local level = TemplateRoad.levels(pd)
		local lift = Vector3.new(0, prof.top, 0)
		local path, segs = table.create(#pd.path), table.create(#pd.segs)
		for i, p in pd.path do
			path[i] = p + lift
		end
		for i, sg in pd.segs do
			local c = table.clone(sg)
			c.a, c.b, c.raise = sg.a + lift, sg.b + lift, level[i] * Tuning.LEVEL_STEP
			segs[i] = c
		end
		local surface = { path = path, closed = pd.closed, segs = segs, turn = pd.turn }
		local halfW, no = prof.halfW, { [1] = false, [-1] = false }
		return {
			rec = rec, pd = surface, hp = pathHelper(surface), buildPd = pd, tpl = tpl, template = prof,
			layout = { laneW = halfW, lanes = 2, center = 0, median = 0, innerL = halfW, innerR = halfW }, centers = {},
			perDir = 1, twoWay = true, W = 2 * halfW, T = prof.thick, lw = 0, edgeLines = false, heightOffset = S.HeightOffset,
			lineW = { Center = 0, Lane = 0, Edge = 0 }, slack = 0,
			barrier = no, shoulder = no, shoulderParts = no, parking = no, transitCurb = no, bike = no, bikeW = 0, bikeOut = no,
			bikeBuffer = { [1] = 0, [-1] = 0 },
			bikeTwoWay = no, platform = false,
			sidewalk = { [1] = prof.verge[1] ~= nil, [-1] = prof.verge[-1] ~= nil },
			sidewalkW = math.max(prof.vergeW[1], prof.vergeW[-1]), verge = prof.verge,
			join = S.AutoIntersections, reach = S.JoinDistance,
			joinSin = Tuning.MIN_JOIN_SIN, gap = Tuning.LEVEL_GAP, given = tonumber(rec.given) or 0,
			givenJoin = tonumber(rec.givenJoin) or tonumber(rec.given) or 0,
			-- (round enough that its verges swept round a corner never fold: see emitCorner)
			corner = {
				radius = math.max(S.CornerRadius, 0.5, if prof.verge[1] then prof.vergeW[1] + 2 else 0,
					if prof.verge[-1] then prof.vergeW[-1] + 2 else 0),
				segments = math.clamp(math.round(S.CornerSegments), 1, 12), cap = Tuning.CURB_CAP,
			},
		}
	end)
end

-- What of its lead (see Connect.resolve) a template road is laid by: only that it's part of one split in two.
function TemplateRoad.lead(rec: any): any
	return if rec.lead and rec.lead.part then { part = rec.lead.part } else nil
end

-- The sidewalk laid round a junction's corner from road ctx's side `side`: its Sidewalk settings', or a template road's
-- verge that side (see TemplateRoad.profile); walkWidth: how wide that is.
function TemplateRoad.walk(ctx: any, side: number): any
	if ctx.verge then
		return ctx.verge[side] or ctx.verge[-side]
	end
	return withSettings(ctx.rec.settings, sidewalkTemplate)
end
function TemplateRoad.walkWidth(ctx: any, side: number): number
	if ctx.verge then
		local bt = ctx.verge[side] or ctx.verge[-side]
		return if bt then bt.hi else 0
	end
	return tonumber(ctx.rec.settings.SidewalkWidth) or 0
end

-- Which of roads m and J (contexts), m stopping at J, shapes the corners where they meet, with its Corner Radius and Corner
-- Segments (joins: with its Max Curb Return and Min Intersection Angle): the one given the panel's later (built with its settings,
-- or given those by the tab they're on, see Panel's build), so those are what the panel said then, and stay so however either is
-- built again since; m, where neither's known to be; a cul-de-sac its own (see CulDeSac).
function TemplateRoad.shaper(m: any, J: any, joins: boolean?): any
	if J.rec.culdesac then
		return J
	end
	local a, b = m.given or 0, J.given or 0
	if joins then
		a, b = m.givenJoin or a, J.givenJoin or b
	end
	return if b > a then J else m
end

-- The curb return's radius at a junction's corner where road m stops at road J (on J's side `side`), m's side
-- walkSide there: the Corner Radius (see shaper), or more, round enough not to fold the sidewalk swept round it - a template road's
-- verge, or a Generated road's sidewalk (m's own, or J's where m has no sidewalk there: see emitCorner).
function TemplateRoad.cornerRadius(m: any, J: any, walkSide: number, side: number): number
	local corner = TemplateRoad.shaper(m, J).corner
	local road, s = nil, nil
	if m.sidewalk[walkSide] then
		road, s = m, walkSide
	elseif J.sidewalk[side] then
		road, s = J, side
	end
	if not road then
		return corner.radius
	end
	if road.verge then
		local bt = road.verge[s]
		return if bt then math.max(corner.radius, bt.hi + 2) else corner.radius
	end
	return math.max(corner.radius, TemplateRoad.walkWidth(road, s) + 2)
end

-- How far a road with stored settings `set` reaches either side of its centerline, roughly, for telling which roads
-- come near one another: half its Width (a template road: as far as its template's parts reach).
function TemplateRoad.reach(set: any): number
	local half = (tonumber(set.Width) or DEFAULTS.Width) / 2
	if set.Style ~= "Model Template" then
		return half
	end
	local ok, tpl = pcall(withSettings, set, TemplateRoad.analyze)
	return if ok and tpl then math.max(tpl.halfWidth, 1) else half
end

-- Settings set (as stored with a road), with the custom template in force named in them (TemplateName) where they're a
-- template road's built with it: roads built with custom templates of other names never carry one another on (see
-- Connect.sameLook). A copy where that's added.
function TemplateRoad.named(set: any): any
	if set.Style ~= "Model Template" or set.Template ~= "Custom" then
		return set
	end
	local ok, model = pcall(withSettings, set, currentTemplate)
	local copy = table.clone(set)
	copy.TemplateName = if ok and model then model.Name else nil
	return copy
end

-- Road piece sg's own surface (without its raise) at its edge on `side` (1 = right, -1 = left), t studs along it and
-- square to it: on its plane, or for a piece laid as triangles, along its edge from corner to corner.
local function edgePoint(sg, t, side, halfW)
	local base = sg.a + sg.d * t
	local p = base + sg.r * (side * halfW)
	if not sg.quad then
		return p
	end
	local c0, c1 = sg.quad[if side > 0 then 2 else 1], sg.quad[if side > 0 then 3 else 4]
	local f = Vector3.new(sg.d.X, 0, sg.d.Z).Unit
	local x0 = Vector3.new(c0.X - sg.a.X, 0, c0.Z - sg.a.Z):Dot(f)
	local x1 = Vector3.new(c1.X - sg.a.X, 0, c1.Z - sg.a.Z):Dot(f)
	local x = Vector3.new(base.X - sg.a.X, 0, base.Z - sg.a.Z):Dot(f)
	local k = if math.abs(x1 - x0) > 1e-6 then math.clamp((x - x0) / (x1 - x0), 0, 1) else 0
	return Vector3.new(p.X, c0.Y + (c1.Y - c0.Y) * k, p.Z)
end

-- Height of road ctx's surface at its edge on `side`, centerline distance s along it (see edgePoint).
local function edgeHeight(ctx: any, s: number, side: number): number
	local i, t = ctx.hp.at(s)
	return edgePoint(ctx.pd.segs[i], t, side, ctx.W / 2).Y
end

local function flatUnit(v: any): any
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-9 then f.Unit else Vector3.zero
end

-- The point at distance s along road ctx's centerline (carried on straight past an open road's ends) and its piece.
local function roadPoint(ctx: any, s: number): (any, any)
	if not ctx.hp.closed then
		local segs = ctx.pd.segs
		if s < 0 then
			return segs[1].a + segs[1].d * s, segs[1]
		elseif s > ctx.hp.total then
			local last = segs[#segs]
			return last.a + last.d * (last.len + s - ctx.hp.total), last
		end
	end
	local p, sg = ctx.hp.point(s)
	return p, sg
end

-- The top of road ctx's surface at plan point q (past its edge: level with the edge beside it). ctx may be any
-- { pd (laid out by roadSurface), hp, W }. (first, last: the only pieces of it q can be by; nil: any)
local function surfaceHeight(ctx: any, q: any, first: number?, last: number?): number
	local pr = ctx.hp.project(q, first, last)
	local sg = ctx.pd.segs[pr.seg or 1]
	local raise = if sg.quad then 0 else sg.raise or 0
	if math.abs(pr.lateral) <= ctx.W / 2 then
		return pieceHeight(sg, q) + raise
	end
	return edgeHeight(ctx, pr.s, if pr.lateral > 0 then 1 else -1) + raise
end

return {
	pathHelper = pathHelper,
	eachSegment = eachSegment,
	roadContext = roadContext,
	edgePoint = edgePoint,
	edgeHeight = edgeHeight,
	flatUnit = flatUnit,
	roadPoint = roadPoint,
	surfaceHeight = surfaceHeight,
}
