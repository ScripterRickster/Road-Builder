--[[
	Ramps: Highway ramps: their barriers, emergency lanes and sidewalks, the openings they make in the road, planning a
	ramp (rampPlan) and building it (emitRamp).
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local CustomMaterials = require(script.Parent.CustomMaterials)
local OffsetPath = require(script.Parent.OffsetPath)
local Emit = require(script.Parent.Emit)
local Barrier = require(script.Parent.Barrier)
local Path = require(script.Parent.Path)
local Lanes = require(script.Parent.Lanes)
local RoadSurface = require(script.Parent.RoadSurface)
local Platform = require(script.Parent.Platform)
local BuildGenerated = require(script.Parent.BuildGenerated)
local PieceTemplates = require(script.Parent.PieceTemplates)
local Sources = require(script.Parent.Sources)
local RoadData = require(script.Parent.RoadData)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)
local RampGeometry = require(script.Parent.RampGeometry)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local pieceHeight = OffsetPath.pieceHeight
local offsetPath = OffsetPath.offsetPath
local emitTriangle = Emit.emitTriangle
local emitPolyline = Emit.emitPolyline
local emitLine = Emit.emitLine
local emitBarrier = Barrier.emitBarrier
local liftedPoints = Path.liftedPoints
local pathData = Path.pathData
local sidewalkOn = Lanes.sidewalkOn
local laneLayout = Lanes.laneLayout
local edgeLineAt = Lanes.edgeLineAt
local markingLines = Lanes.markingLines
local shoulderSpan = Lanes.shoulderSpan
local roadSurface = RoadSurface.roadSurface
local platformRise = Platform.platformRise
local buildGenerated = BuildGenerated.buildGenerated
local sidewalkTemplate = PieceTemplates.sidewalkTemplate
local platformPart = PieceTemplates.platformPart
local finishBase = Sources.finishBase
local partBase = Sources.partBase
local prepareSources = Sources.prepareSources
local withSettings = RoadData.withSettings
local pathHelper = RoadContext.pathHelper
local edgeHeight = RoadContext.edgeHeight
local surfaceHeight = RoadContext.surfaceHeight
local Plan2 = PlanGeometry.Plan2
local meetRoad = RampGeometry.meetRoad
local rampRegion = RampGeometry.rampRegion
local regionLine = RampGeometry.regionLine
local emitRegionSurface = RampGeometry.emitRegionSurface
local rampPath = RampGeometry.rampPath
local levelWithRoads = RampGeometry.levelWithRoads
local rampLine = RampGeometry.rampLine
local Tuning = Config.Tuning

-- Where a road's (ctx's) edge barrier stops for a ramp's region rg and the ramp's outer barrier (line rp, in either
-- order: an exit's runs from the region's start, an entrance's to it) carries on from it: { s, at (rp's end there),
-- into = the ramp barrier's heading from there, away = the road barrier's heading away from the opening }, so each side
-- can mitre the joint (see emitBarrier); nil if rp is short.
local function barrierJoint(ctx: any, rg: any, rp: any): any
	local s0: number = rg.sAt(0)
	local total = ctx.hp.total
	local ahead: number = rg.sAt(math.min(1, rg.Lr)) - s0
	if ctx.pd.closed then
		ahead = (ahead + total / 2) % total - total / 2
	end
	local n = #rp
	if n < 2 then
		return nil
	end
	local function off(p: any): number
		local d = ctx.hp.project(p).s - s0
		return math.abs(if ctx.pd.closed then (d + total / 2) % total - total / 2 else d)
	end
	local first, last, step = 1, n, 1
	if off(rp[n]) < off(rp[1]) then
		first, last, step = n, 1, -1
	end
	for k = first + step, last, step do
		if (rp[k] - rp[first]).Magnitude > 0.5 then
			local sg: any = ctx.pd.segs[(ctx.hp.at(s0))]
			return { s = s0, at = rp[first], into = (rp[k] - rp[first]).Unit, away = if ahead > 0 then -sg.d else sg.d }
		end
	end
	return nil
end

-- The ramp's barriers, when a road side it leaves has them: the outer one carries on from the road's barrier
-- along the region's outer edge, the inner one starts at the nose, where the ramp's pavement has left the road's
-- (e.nose = centerline distance on the road there, where the road's barrier resumes). With sidewalks (see
-- rampSidewalkLines) they stand on their outer edges, the inner one starting where its sidewalk does.
local function rampBarrierLines(plan: any, bt: any)
	local lines = {}
	for _, sideR in { 1, -1 } do
		-- (lined up with the edge, or the outer edge of the sidewalk it stands on: emitBarrier sets it bt.inset in)
		local walk = if sidewalkOn(sideR) then S.SidewalkWidth else 0
		local off = sideR * (plan.rampW / 2 + walk - bt.hi)
		local poly, lift = offsetPath(plan.pd.path, plan.pd.segs, false, plan.roundAt, off, plan.rampW / 2, bt.width)
		local joints: { any } = {}
		local pts, lifts = rampLine(plan, poly, lift, nil, function(e: any): any
			local ctx, att = e.ctx, e.att
			local theirs = if walk > 0 and ctx.sidewalk[att.side] then ctx.sidewalkW else 0
			if att.side * att.tau * sideR < 0 then
				return {
					measure = function(p: any): number
						return att.side * ctx.hp.project(p).lateral - bt.hi - ctx.W / 2 - theirs
					end,
					limit = if walk > 0 then 0.5 else 0.25,
					onCut = function(p)
						e.nose = ctx.hp.project(p).s
					end,
				}
			elseif ctx.barrier[att.side] then
				local rg: any = e.rg
				local rp: any, rl: any
				if theirs > 0 then
					-- on the sidewalk along the region's outer edge (see rampSidewalkLines): its line set out square to
					-- that sidewalk's, so its face stays flush with the sidewalk's outer side where the edge tapers
					local wp: any, wl: any = regionLine(rg, 0, rg.Lr, function(w: number): number
						return ctx.W / 2 + rg.outer(w)
					end, 0.05)
					rp, rl, e.barrierFrom = Plan2.setOut(ctx, att.side, wp, wl, theirs - bt.hi, rg.sAt(0))
				else
					rp, rl = regionLine(rg, 0, rg.Lr, function(w: number): number
						return ctx.W / 2 + rg.outer(w) - bt.hi
					end, bt.width)
				end
				-- the road's barrier stops where this one starts: note the joint so each side mitres it
				local joint: any = barrierJoint(ctx, rg, rp)
				if joint then
					e.barrierJoint = joint
					table.insert(joints, joint)
				end
				return { pts = rp, lifts = rl }
			end
			return nil
		end)
		if pts then
			local joins
			for _, j in joints do
				if (pts[1] - j.at).Magnitude < 0.05 then
					joins = joins or {}
					joins.start = -j.away
				elseif (pts[#pts] - j.at).Magnitude < 0.05 then
					joins = joins or {}
					joins.finish = j.away
				end
			end
			-- (on a sidewalk, standing on it: its curb's height up, as a road's)
			table.insert(lines, {
				pts = pts, lifts = lifts, mirror = sideR < 0, joins = joins, raise = if walk > 0 then S.CurbHeight else 0,
			})
		end
	end
	return lines
end

-- The ramp's emergency lanes (S = the ramp's settings): the outer one carries on from the road's along the region's
-- outer edge (the road's own lane opens over the region), the inner one starts where it has left the road's
-- pavement (e.shoulderNose = centerline distance on the road there). Returns { pts, lifts, width } per lane.
local function rampShoulderLines(plan: any): any
	local lines: { any } = {}
	local _, layout: any = markingLines()
	for _, sideR in { 1, -1 } do
		local inner, outer = shoulderSpan(layout, sideR)
		if inner then
			local width = outer - inner
			local off = sideR * (inner + outer) / 2
			local poly, lift = offsetPath(plan.pd.path, plan.pd.segs, false, plan.roundAt, off, plan.rampW / 2, width)
			local pts, lifts = rampLine(plan, poly, lift, nil, function(e: any): any
				local ctx, att = e.ctx, e.att
				if att.side * att.tau * sideR < 0 then
					return {
						measure = function(p)
							return att.side * ctx.hp.project(p).lateral - width / 2 - ctx.W / 2
						end,
						limit = 0,
						onCut = function(p)
							e.shoulderNose = ctx.hp.project(p).s
						end,
					}
				elseif ctx.shoulder[att.side] then
					-- (its outer side along the road's edge, over the road's own emergency lane and whatever lies between
					-- that and its edge line (a bike lane, opening there too: see rampOpenings), as wide as the ramp's own)
					local mid = (ctx.W / 2 - 2 * Tuning.LEVEL_STEP) - width / 2
					local rp, rl = regionLine(e.rg, 0, e.rg.Lr, function(w)
						return mid + e.rg.outer(w)
					end, width)
					return { pts = rp, lifts = rl }
				end
				return nil
			end)
			if pts then
				table.insert(lines, { pts = pts, lifts = lifts, width = width })
			end
		end
	end
	return lines
end

-- Where ramp end e's pavement has cleared the sidewalk beside the road it joins (centerline distance on that road),
-- or nil if it never does: going out from the junction, the first joint whose side facing the road lies past it.
local function sidewalkClear(plan: any, e: any): number?
	local ctx: any, side: number = e.ctx, e.att.side
	local path, segs = plan.pd.path, plan.pd.segs
	local n = #path
	local towardRoad = -side * e.att.tau
	local beyond = ctx.W / 2 + ctx.sidewalkW
	local v = if e.isExit then 1 else n
	while v >= 1 and v <= n do
		local before, after = segs[math.max(v - 1, 1)].r, segs[math.min(v, #segs)].r
		local m = before + after
		m = if m.Magnitude > 1e-3 then m.Unit else after
		local q = path[v] + m * (towardRoad * plan.rampW / 2 / math.max(m:Dot(after), 0.25))
		local pr = ctx.hp.project(q)
		if side * pr.lateral >= beyond then
			return pr.s
		end
		v += if e.isExit then 1 else -1
	end
	return nil
end

-- Where ramp end e's pavement has left the road's (centerline distance on that road, and along the ramp; nil if it
-- never does): going out along the ramp from the junction a stud at a time, the first spot whose side facing the road
-- lies past the road's edge (the gore), or `beyond` studs out from that (optional).
local function paveClear(plan: any, e: any, beyond: number?): (number?, number?)
	local hp = pathHelper(plan.pd)
	local out = e.ctx.W / 2 + (beyond or 0)
	local side = e.att.side
	local towardRoad = -side * e.att.tau
	local s, step = if e.isExit then 0 else hp.total, if e.isExit then 1 else -1
	while s >= 0 and s <= hp.total do
		local p, sg = hp.point(s)
		local r = Vector3.new(sg.r.X, 0, sg.r.Z)
		local pr = e.ctx.hp.project(p + (if r.Magnitude > 1e-6 then r.Unit else r) * (towardRoad * plan.rampW / 2))
		if side * pr.lateral >= out then
			return pr.s, s
		end
		s += step
	end
	return nil, nil
end

-- How much of the road ramp end e joins its lanes and pavement there take up (centerline distances on that road): from
-- where the first opens beside it to where the ramp's pavement, and any sidewalk and barrier between the two, have left it.
local function rampReach(plan: any, e: any): (number, number)
	local rg, hp = e.rg, e.ctx.hp
	local near = rg.sAt(rg.Lr)
	local lo, hi = near, near
	for _, s in { rg.sAt(0), (paveClear(plan, e)) or near, e.nose or near, e.shoulderNose or near, if e.walk then e.walk.s else near } do
		if hp.closed and hp.total > 0 then
			s = near + ((s - near + hp.total / 2) % hp.total - hp.total / 2)
		end
		lo, hi = math.min(lo, s), math.max(hi, s)
	end
	return lo - 6, hi + 6
end

-- Openings in the roads a ramp joins (by road id): no edge line where its first lane tapers, a dashed one beside the
-- lanes running alongside, and no edge barrier, emergency lane or sidewalk from where the region starts to where the
-- ramp has left the road, or its sidewalk (or to the ramp's far end). Past a bike lane (a bike pocket, see
-- Plan2.rampLanes) the bike lane carries on instead, its lines and paint in short dashes wherever traffic may weave
-- across it - the whole of the region, from the first lane's taper on beside the lanes running alongside up to the
-- junction (bikeRanges) - with a line of its own just outside it between it and the ramp's lanes (bikePast: from where
-- the region's pavement has room for it on to where the ramp's own line facing the road parts from it); an emergency
-- lane outside it opens, one inside it (Next To Sidewalk) stays.
local function rampOpenings(plan: any, pts)
	local openings = {}
	local function range(s1, s2, style)
		return { math.min(s1, s2), math.max(s1, s2), style }
	end
	for _, e in plan.ends do
		local rg, side = e.rg, e.att.side
		local id = e.ctx.rec.id
		local o = openings[id]
			or {
				lineRanges = {}, barrierGaps = {}, shoulderGaps = {}, sidewalkGaps = {}, bikeRanges = {}, bikePast = {},
				platformGaps = {},
			}
		openings[id] = o
		local sp = e.ctx.layout.spans and e.ctx.layout.spans[side]
		local pocket = e.ctx.bike ~= nil and e.ctx.bike[side] == true and sp ~= nil and sp.bike ~= nil
		local weave = range(rg.sAt(0), rg.sAt(rg.Lr), "Dotted")
		o.lineRanges[side] = o.lineRanges[side] or {}
		if pocket then
			table.insert(o.lineRanges[side], weave)
		else
			table.insert(o.lineRanges[side], range(rg.sAt(0), rg.sAt(rg.Lt), "Gap"))
			table.insert(o.lineRanges[side], range(rg.sAt(rg.Lt), rg.sAt(rg.Lr), "Dashed"))
		end
		local farEnd = e.ctx.hp.project(if e.isExit then pts[#pts] else pts[1]).s
		-- (the road's strip runs on into the ramp's at the region's start, see rampBarrierLines / rampSidewalkLines)
		local function joined(gap: any, j: any)
			if j then
				if math.abs(gap[1] - j.s) <= math.abs(gap[2] - j.s) then
					gap.joinLo = j.into
				else
					gap.joinHi = -j.into
				end
			end
		end
		-- (the road's sidewalk carries on past the gore where the ramp's own does, see rampIsland)
		local walkEnd = if e.ctx.sidewalk[side] then (if e.walk then e.walk.s else sidewalkClear(plan, e)) or farEnd else nil
		if walkEnd then
			o.sidewalkGaps[side] = o.sidewalkGaps[side] or {}
			local gap = range(rg.sAt(0), walkEnd, "Gap")
			joined(gap, e.walkJoint)
			table.insert(o.sidewalkGaps[side], gap)
		end
		if e.ctx.barrier[side] then
			o.barrierGaps[side] = o.barrierGaps[side] or {}
			-- on a sidewalk, the road's barrier opens until the ramp has left that too (from where the ramp's meets it,
			-- see Plan2.setOut)
			local gap = range(e.barrierFrom or rg.sAt(0), walkEnd or e.nose or farEnd, "Gap")
			-- (standing on the sidewalk the ramp carries on, it carries on too)
			if not walkEnd or e.walkJoint then
				joined(gap, e.barrierJoint)
			end
			table.insert(o.barrierGaps[side], gap)
		end
		local gapEnd = e.shoulderNose or e.nose or farEnd
		-- (a parking lane, or a transit lane by the curb, the ramp's lanes taking its room over: open over the whole region
		-- and on to where the ramp's pavement has left the road's (the gore) - with no emergency lane on that side, not as
		-- far as the ramp's far end)
		local laneSide = (e.ctx.parking ~= nil and e.ctx.parking[side] == true)
			or (e.ctx.transitCurb ~= nil and e.ctx.transitCurb[side] == true)
		if laneSide and not e.shoulderNose then
			gapEnd = paveClear(plan, e) or gapEnd
		end
		-- Its platform (see emitPlatform) reaches no further out than its edge (out: a hair in) over the region and on
		-- until its sidewalk carries on (or the ramp has left its edge), then no further than that sidewalk until the
		-- ramp's side toward it (and the ramp's sidewalk there) has cleared the platform's reach by half a stud: the
		-- ramp's own platform runs under its pavement, which drops away below the road's beside it.
		do
			local set: any = e.ctx.rec.settings
			local overhang = tonumber(set.PlatformOverhang) or DEFAULTS.PlatformOverhang
			local walkW = if e.ctx.sidewalk[side] then e.ctx.sidewalkW else 0
			local reach = walkW + (if math.abs(overhang) < 0.05 then -0.05 else overhang)
			local hp = pathHelper(plan.pd)
			local half = plan.rampW / 2 + walkW
			local towardRoad = -side * e.att.tau
			local clear: number? = nil
			local s, step = if e.isExit then 0 else hp.total, if e.isExit then 1 else -1
			while not clear and s >= 0 and s <= hp.total do
				local p, sg = hp.point(s)
				local r = Vector3.new(sg.r.X, 0, sg.r.Z)
				local pr = e.ctx.hp.project(p + (if r.Magnitude > 1e-6 then r.Unit else r) * (towardRoad * half))
				if side * pr.lateral - e.ctx.W / 2 >= reach + 0.5 then
					clear = pr.s
				end
				s += step
			end
			local cutTo = walkEnd or e.nose or farEnd
			-- (on the far side of cutTo from the region, if it's further out than that)
			local away = rg.sAt(0) - cutTo
			if clear and walkW <= 0 and (cutTo - clear) * away > 0 then
				cutTo, clear = clear, nil
			end
			o.platformGaps[side] = o.platformGaps[side] or {}
			local edgeOnly = range(rg.sAt(0), cutTo, "Gap")
			edgeOnly.out = -0.05
			table.insert(o.platformGaps[side], edgeOnly)
			if clear and walkW > 0 and (cutTo - clear) * away > 0 then
				local walkOnly = range(cutTo, clear, "Gap")
				walkOnly.out = walkW - 0.05
				table.insert(o.platformGaps[side], walkOnly)
			end
		end
		local open = range(rg.sAt(0), gapEnd, "Gap")
		if laneSide then
			open[1], open[2] = math.min(open[1], rg.sAt(rg.Lr)), math.max(open[2], rg.sAt(rg.Lr))
		end
		if (e.ctx.shoulderParts[side] and not (pocket and sp.out)) or laneSide then
			o.shoulderGaps[side] = o.shoulderGaps[side] or {}
			table.insert(o.shoulderGaps[side], open)
		end
		if pocket then
			-- (whole over the emergency lane's opening, in short dashes over the weave: all along the ramp's lanes)
			o.bikeRanges[side] = o.bikeRanges[side] or {}
			table.insert(o.bikeRanges[side], { open[1], open[2], "Solid" })
			table.insert(o.bikeRanges[side], weave)
			-- its outer line, on the road or on the region's pavement past its edge once that reaches far enough, on to where
			-- the ramp's line facing the road parts from it (see emitRamp), walking out along the ramp from the junction
			local lw = e.ctx.lineW.Lane
			local need = rg.from + lw / 2 + 0.1 - e.ctx.W / 2
			local w0 = if need > 0 then math.min(need * rg.Lt / math.max(rg.laneW + rg.shift, 1e-3), rg.Lt) else 0
			local part: number? = nil
			local hp = pathHelper(plan.pd)
			local towardRoad, half = -side * e.att.tau, plan.lanes * plan.laneW / 2
			local s, step = if e.isExit then 0 else hp.total, if e.isExit then 1 else -1
			while not part and s >= 0 and s <= hp.total do
				local p, sg = hp.point(s)
				local r = Vector3.new(sg.r.X, 0, sg.r.Z)
				local pr = e.ctx.hp.project(p + (if r.Magnitude > 1e-6 then r.Unit else r) * (towardRoad * half))
				if side * pr.lateral - rg.from >= (lw + Lanes.lineWidth("Edge")) / 2 then
					part = pr.s
				end
				s += step
			end
			o.bikePast[side] = o.bikePast[side] or {}
			table.insert(o.bikePast[side], range(rg.sAt(w0), rg.sAt(rg.Lr), "Dotted"))
			table.insert(o.bikePast[side], range(rg.sAt(rg.Lr), part or rg.sAt(rg.Lr), "Solid"))
		end
	end
	return openings
end

-- The ramp's joints (path vertices) between a junction and the nose whose cross-section still reaches over the road
-- it joins: there the ramp lies on that road's surface (and its level extension beyond the edge) instead of level
-- across, so where it turns away across the road's grade it neither pokes up through the road nor leaves a step at
-- its edge, and its side over the road stops at the road's edge flush with it (see rampClip). Returns vertex ->
-- function(plan point) -> height (see roadSurface).
local function rampFollow(plan: any): any
	local follow = {}
	local path, segs = plan.pd.path, plan.pd.segs
	local n = #path
	for _, e in plan.ends do
		local ctx, side = e.ctx, e.att.side
		-- the ramp's side facing the road, in the ramp's own right-hand terms
		local towardRoad = -side * e.att.tau
		local function height(q)
			local pr = ctx.hp.project(q)
			if pr.seg and math.abs(pr.lateral) <= ctx.W / 2 then
				return pieceHeight(ctx.pd.segs[pr.seg], q)
			end
			return edgeHeight(ctx, pr.s, side)
		end
		-- the junction's own section stays level, flush with the pavement beside the road
		local step = if e.isExit then 1 else -1
		local v = if e.isExit then 2 else n - 1
		while v > 1 and v < n do
			local m = segs[v - 1].r + segs[v].r
			m = if m.Magnitude > 1e-3 then m.Unit else segs[v].r
			local reach = plan.rampW / 2 / math.max(m:Dot(segs[v].r), 0.25)
			local inner = path[v] + m * (towardRoad * reach)
			local past = side * ctx.hp.project(inner).lateral - ctx.W / 2
			if past >= -1e-3 then
				-- the joint where it leaves the road's pavement (see splitWhereClear) lies on it too, where a section level
				-- across would miss the road's edge (on a grade, as it crosses it at a slant)
				local outer = path[v] - m * (towardRoad * reach)
				local off = math.max(math.abs(height(inner) - path[v].Y), math.abs(height(outer) - path[v].Y))
				if past < 0.01 and off > 1e-3 then
					follow[v] = height
				end
				break
			end
			follow[v] = height
			v += step
		end
	end
	return follow
end

-- A ramp starts with its side facing the road it joins over that road's pavement: its edge line carries on the
-- road's, so its margin outside that line overlaps the road's edge. Returns its centerline with a point added where
-- that side leaves the road's pavement (none if it's within a few hundredths of a joint), so the pieces up to there
-- can stop at the road's edge (rampClip) and the rest are clear of it.
local function splitWhereClear(path: { any }, plan: any): { any }
	local out = table.clone(path)
	for _, e in plan.ends do
		local ctx, side = e.ctx, e.att.side
		local towardRoad = -side * e.att.tau
		-- how far piece a..b's side facing the road lies past the road's edge at fraction t along it
		local function clear(a: any, b: any, t: number): number
			local f = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Unit
			local q = a:Lerp(b, t) + Vector3.new(-f.Z, 0, f.X) * (towardRoad * plan.rampW / 2)
			return side * ctx.hp.project(q).lateral - ctx.W / 2
		end
		local n = #out
		local k = if e.isExit then 1 else n - 1
		local near, far = if e.isExit then 0 else 1, if e.isExit then 1 else 0
		while k >= 1 and k <= n - 1 do
			local a, b = out[k], out[k + 1]
			local len = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
			if len < 1e-3 or clear(a, b, near) >= -1e-3 then
				break
			end
			if clear(a, b, far) > 0 then
				local lo, hi = near, far
				for _ = 1, 40 do
					local mid = (lo + hi) / 2
					if clear(a, b, mid) > 0 then
						hi = mid
					else
						lo = mid
					end
				end
				-- level with the road's edge there, as the ramp's curve is until it leaves (see levelWithRoads)
				local q = a:Lerp(b, hi)
				local at = Vector3.new(q.X, edgeHeight(ctx, ctx.hp.project(q).s, side), q.Z)
				-- (a joint within 2 studs of it moves there instead: a piece that short would be cut back past its own
				-- length at the next bend, see roadSurface)
				local nearAt, farAt = if e.isExit then k else k + 1, if e.isExit then k + 1 else k
				local toNear, toFar = math.abs(hi - near) * len, math.abs(far - hi) * len
				if toNear <= 2 and nearAt > 1 and nearAt < n then
					out[nearAt] = at
				elseif toFar <= 2 and farAt > 1 and farAt < n then
					out[farAt] = at
				elseif toNear > 0.05 and toFar > 0.05 then
					table.insert(out, k + 1, at)
				end
				break
			end
			k += if e.isExit then 1 else -1
		end
	end
	return out
end

-- The ramp's joints from each junction up to where its side facing the road has left that road's pavement (see
-- splitWhereClear): their cross-sections stop at the road's edge, so the ramp meets the road edge to edge, flush,
-- instead of overlapping it. Returns vertex -> function(left, right) -> left, right (see roadSurface).
local function rampClip(plan: any): any
	local clip = {}
	local path, segs = plan.pd.path, plan.pd.segs
	local n = #path
	for _, e in plan.ends do
		local ctx, side = e.ctx, e.att.side
		local towardRoad = -side * e.att.tau
		local function over(q: any): number
			return side * ctx.hp.project(q).lateral - ctx.W / 2
		end
		local function trim(l: any, r: any): (any, any)
			local inner, outer = if towardRoad > 0 then r else l, if towardRoad > 0 then l else r
			if over(inner) < 0 and over(outer) > 0 then
				-- from the outer point (clear) toward the inner one, to the road's edge
				local lo, hi = 0, 1
				for _ = 1, 40 do
					local mid = (lo + hi) / 2
					if over(outer:Lerp(inner, mid)) > 0 then
						lo = mid
					else
						hi = mid
					end
				end
				inner = outer:Lerp(inner, lo)
			end
			if towardRoad > 0 then
				return outer, inner
			end
			return inner, outer
		end
		local v = if e.isExit then 1 else n
		while v >= 1 and v <= n do
			local a, b = segs[v - 1], segs[v]
			local m, reach = (a or b).r, plan.rampW / 2
			if a and b then
				local sum = a.r + b.r
				m = if sum.Magnitude > 1e-3 then sum.Unit else b.r
				reach /= math.max(m:Dot(b.r), 0.25)
			end
			if over(path[v] + m * (towardRoad * reach)) >= -1e-3 then
				-- the joint where it leaves: its pieces are laid as triangles too where it lies on the road (rampFollow)
				if plan.follow[v] then
					clip[v] = trim
				end
				break
			end
			clip[v] = trim
			v += if e.isExit then 1 else -1
		end
	end
	return clip
end

-- The room a road's bike lane on `side` takes beside its edge line (set = its settings, bw = its barriers' width as
-- for laneLayout, layout = its layout): a ramp has none, its lanes taking that room over beside the road (see
-- rampRegion), its own edges as wide as the road's would be without it. parking: the room its bike lane and parking
-- lane take together (a ramp has no parking lane either).
function Plan2.bikeRoom(set: any, bw: number?, side: number, layout: any, parking: boolean?): number
	local parked = parking == true and (if side > 0 then set.RightParking else set.LeftParking) == true
	if not ((if side > 0 then set.RightBikeLane else set.LeftBikeLane) or parked) then
		return 0
	end
	local plain = table.clone(set)
	plain.LeftBikeLane, plain.RightBikeLane = false, false
	if parking then
		plain.LeftParking, plain.RightParking = false, false
	end
	local edge: number = withSettings(plain, function(): number
		return edgeLineAt(laneLayout(bw), side)
	end)
	return math.max(edge - edgeLineAt(layout, side), 0)
end

-- Where a ramp's lanes start beside road ctx on `side`: the (unsigned) offset of the line they're measured from, its
-- edge line, or past a bike lane there the line just outside that (a bike pocket: the bike lane carries on beside the
-- road's lanes, the ramp's opening past it, traffic weaving across it to reach them, see rampOpenings); and how much
-- further out that lies than the road's edge line would without the bike lane (where the ramp's own margin starts).
function Plan2.rampLanes(ctx: any, side: number): (number, number)
	local edge = edgeLineAt(ctx.layout, side)
	local sp = ctx.layout.spans and ctx.layout.spans[side]
	if not (ctx.bike and ctx.bike[side] and sp and sp.bike) then
		return edge, 0
	end
	local plain = edge + Plan2.bikeRoom(ctx.rec.settings, ctx.bt and ctx.bt.width, side, ctx.layout)
	local from = math.max(plain, sp.bike[2] + ctx.lineW.Lane / 2)
	return from, from - plain
end

-- Plans ramp rec against the roads it joins (getCtx(id) = road context or nil): its centerline, the regions beside
-- each joined road and the openings those roads need (edge line and barrier ranges). nil if it joins no road any more.
local function rampPlan(rec: any, getCtx): any
	-- The ramp's sidewalks (S = the ramp's settings: those of the road side it joins), along its edges: the outer one carrying
	-- on from the road's along the region's outer edge (e.walkJoint, see barrierJoint), the inner one starting where it has
	-- cleared the road's sidewalk (or edge) by half a stud (e.walk = { at = its start on the ramp's edge, out = its far
	-- corner there, s = centerline distance on the road abreast of that, where the road's sidewalk carries on }). Returns
	-- { pts, lifts, mirror, joins } per side.
	local function rampSidewalkLines(plan: any): { any }
		local lines: { any } = {}
		local walkW = S.SidewalkWidth
		local hp = pathHelper(plan.pd)
		for _, sideR in { 1, -1 } do
			if sidewalkOn(sideR) then
				local poly, lift = offsetPath(plan.pd.path, plan.pd.segs, false, plan.roundAt, sideR * plan.rampW / 2, plan.rampW / 2, 0.05)
				local joints: { any } = {}
				local pts, lifts = rampLine(plan, poly, lift, nil, function(e: any): any
					local ctx, att = e.ctx, e.att
					local theirs = if ctx.sidewalk[att.side] then ctx.sidewalkW else 0
					if att.side * att.tau * sideR < 0 then
						return {
							measure = function(p: any): number
								return att.side * ctx.hp.project(p).lateral - walkW - ctx.W / 2 - theirs
							end,
							limit = 0.5,
							onCut = function(p: any)
								local sg = plan.pd.segs[hp.project(p).seg or 1]
								local out = p + Vector3.new(sg.r.X, 0, sg.r.Z).Unit * (sideR * walkW)
								e.walk = { at = p, out = out, s = ctx.hp.project(out).s }
							end,
						}
					elseif theirs > 0 then
						local rg: any = e.rg
						local rp: any, rl: any = regionLine(rg, 0, rg.Lr, function(w: number): number
							return ctx.W / 2 + rg.outer(w)
						end, 0.05)
						local joint: any = barrierJoint(ctx, rg, rp)
						if joint then
							e.walkJoint = joint
							table.insert(joints, joint)
						end
						return { pts = rp, lifts = rl }
					end
					return nil
				end)
				if pts then
					local joins
					for _, j in joints do
						if (pts[1] - j.at).Magnitude < 0.05 then
							joins = joins or {}
							joins.start = -j.away
						elseif (pts[#pts] - j.at).Magnitude < 0.05 then
							joins = joins or {}
							joins.finish = j.away
						end
					end
					-- (inner: facing the road at an end, starting where it has left the road's sidewalk)
					local inner = false
					for _, e in plan.ends do
						inner = inner or e.att.side * e.att.tau * sideR < 0
					end
					table.insert(lines, { pts = pts, lifts = lifts, mirror = sideR < 0, joins = joins, inner = inner })
				end
			end
		end
		return lines
	end

	-- The raised island filling the gore where ramp end e parts from a road with a sidewalk on that side: between the
	-- road's edge and the ramp's, from where those part to where the road's sidewalk and the ramp's carry on (e.walk, see
	-- rampSidewalkLines), its top Curb Height over the road or ramp beside it. Returns its triangles (top points), or nil.
	local function rampIsland(plan: any, e: any): { any }?
		local ctx, att = e.ctx, e.att
		local triangulate = Plan2.triangulate
		if not (e.walk and ctx.sidewalk[att.side]) then
			return nil
		end
		local sideR = -att.side * att.tau
		local poly = offsetPath(plan.pd.path, plan.pd.segs, false, plan.roundAt, sideR * plan.rampW / 2, plan.rampW / 2, 0.05)
		if not e.isExit then
			local rev = {}
			for k = #poly, 1, -1 do
				table.insert(rev, poly[k])
			end
			poly = rev
		end
		local function flat(v: any): any
			return Vector3.new(v.X, 0, v.Z)
		end
		local function past(q: any): number
			return att.side * ctx.hp.project(q).lateral - ctx.W / 2
		end
		-- the ramp's edge from where it leaves the road's to where its sidewalk starts, from the junction out
		local at = flat(e.walk.at)
		local chain: { any } = {}
		for k = 2, #poly do
			local a, b = flat(poly[k - 1]), flat(poly[k])
			if #chain == 0 then
				local pa, pb = past(a), past(b)
				if pb >= 0 then
					table.insert(chain, if pa < 0 then a:Lerp(b, -pa / (pb - pa)) else a)
				end
			end
			if #chain > 0 then
				-- (the sidewalk's start on this run: the chain ends there)
				local ab = b - a
				local len2 = ab:Dot(ab)
				local t = if len2 > 1e-9 then (at - a):Dot(ab) / len2 else 0
				if t >= -1e-3 and t <= 1 + 1e-3 and (a + ab * math.clamp(t, 0, 1) - at).Magnitude < 0.05 then
					table.insert(chain, at)
					break
				end
				table.insert(chain, b)
			end
		end
		if #chain < 2 or (chain[#chain] - at).Magnitude > 0.05 then
			return nil
		end
		-- the road's edge between the same two, and the road sidewalk's start
		local s0, s1 = ctx.hp.project(chain[1]).s, e.walk.s
		local edge = Plan2.edge(ctx, att.side, math.min(s0, s1), math.max(s0, s1))
		if not edge then
			return nil
		end
		if s1 < s0 then
			local rev = {}
			for k = #edge, 1, -1 do
				table.insert(rev, edge[k])
			end
			edge = rev
		end
		local road: { any } = {}
		for _, q in edge do
			table.insert(road, q.p)
		end
		local _, sg = ctx.hp.point(s1)
		local outward = Vector3.new(sg.r.X, 0, sg.r.Z).Unit * (att.side * ctx.sidewalkW)
		local outline: { any } = table.clone(road)
		table.insert(outline, road[#road] + outward)
		table.insert(outline, flat(e.walk.out))
		for k = #chain, 1, -1 do
			table.insert(outline, chain[k])
		end
		local tris = triangulate(outline)
		if #tris == 0 then
			return nil
		end
		-- (each corner on whichever of the two it lies nearer the edge of, a curb's height up)
		local rampGeo = { pd = plan.pd, hp = pathHelper(plan.pd), W = plan.rampW }
		local function top(q: any): any
			local fromRoad = math.abs(past(q))
			local fromRamp = math.abs(math.abs(rampGeo.hp.project(q).lateral) - plan.rampW / 2)
			local y = if fromRoad <= fromRamp then surfaceHeight(ctx, q) else surfaceHeight(rampGeo, q)
			return Vector3.new(q.X, y + S.CurbHeight, q.Z)
		end
		local out: { any } = {}
		for _, t in tris do
			table.insert(out, { top(t[1]), top(t[2]), top(t[3]) })
		end
		return out
	end

	local params = rec.ramp
	local lanes = math.clamp(math.round(tonumber(params.lanes) or 1), 1, 6)
	local ends = {}
	for _, which in { "start", "finish" } do
		local ctx = params[which] and getCtx(params[which])
		if ctx then
			ends[which] = { ctx = ctx, isExit = which == "start" }
		end
	end
	local lookEnd = ends.start or ends.finish
	if not lookEnd then
		return nil
	end
	local look = lookEnd.ctx
	-- which side of that road the ramp joins (its lanes there take the layout of that side)
	local lookSide = 1
	do
		local raw, liftV = rec.points, Vector3.new(0, look.heightOffset, 0)
		local endPt = if lookEnd.isExit then raw[1] else raw[#raw]
		local nextPt = if lookEnd.isExit then raw[2] else raw[#raw - 1]
		if endPt and nextPt then
			local q, o = endPt + liftV, nextPt + liftV
			local att0 = meetRoad(look, q, if lookEnd.isExit then o - q else q - o, lanes)
			lookSide = if att0 then att0.side else 1
		end
	end
	local laneW = look.layout.laneW
	local inset = look.W / 2 - edgeLineAt(look.layout, lookSide)
		- Plan2.bikeRoom(look.rec.settings, look.bt and look.bt.width, lookSide, look.layout, true)
	local SR = table.clone(look.rec.settings)
	SR.Width = lanes * laneW + 2 * inset
	SR.EdgeInset = inset
	SR.LanesPerDirection = lanes
	SR.TwoWay, SR.Closed, SR.Smooth = false, false, true
	-- (its left edge line in the Line Color, as a ramp's always was)
	SR.OneWayLeftEdge = "Line Color"
	SR.LeftBarrier, SR.RightBarrier, SR.MedianBarrier, SR.MedianType = false, false, false, "None"
	SR.LeftShoulder, SR.RightShoulder = look.shoulder[lookSide], look.shoulder[lookSide]
	SR.LeftBikeLane, SR.RightBikeLane = false, false
	-- (no parking, transit or HOV lanes of its own)
	SR.LeftParking, SR.RightParking = false, false
	SR.LeftTransitLane, SR.RightTransitLane, SR.LeftHOVLane, SR.RightHOVLane = false, false, false, false
	-- (and the sidewalks of that side, drawn by rampSidewalkLines, its barriers standing on them)
	SR.LeftSidewalk, SR.RightSidewalk = look.sidewalk[lookSide] == true, look.sidewalk[lookSide] == true
	SR.MarkingStyle = "Parts"
	-- (what its banked curves are built from, as the rest of it: its own; the road's where that's given it anew, see Network.buildNetwork)
	SR.BankedAs = rec.settings.BankedAs

	return withSettings(SR, function(): any
		local rampW = S.Width
		local pts: { any } = liftedPoints(rec.points)
		if #pts < 2 then
			error("A ramp needs at least 2 distinct points.", 0)
		end
		local plan: any = { rec = rec, SR = SR, lanes = lanes, laneW = laneW, rampW = rampW, ends = {} }
		for which, e: any in ends do
			local q = if e.isExit then pts[1] else pts[#pts]
			local other = if e.isExit then pts[2] else pts[#pts - 1]
			local att = meetRoad(e.ctx, q, if e.isExit then other - q else q - other, lanes)
			if att then
				e.att = att
				-- (its lanes past the road's bike lane there, if it has one: see Plan2.rampLanes; its pavement past the road's
				-- only once they're past the room the road's parking lane there takes, the ramp having none)
				local from, shift = Plan2.rampLanes(e.ctx, att.side)
				local set, bw = e.ctx.rec.settings, e.ctx.bt and e.ctx.bt.width
				local trim = Plan2.bikeRoom(set, bw, att.side, e.ctx.layout, true) - Plan2.bikeRoom(set, bw, att.side, e.ctx.layout)
				e.rg = rampRegion(e.ctx, att, lanes, laneW, tonumber(params.taper) or 60, tonumber(params.laneLength) or 80, e.isExit,
					from, shift, trim)
				local base, sg = e.ctx.hp.point(att.s)
				e.c = from + lanes * laneW / 2
				-- level with the road's own edge there, where the pavement beside it meets the ramp
				local onLine = base + sg.r * (att.side * e.c)
				e.q = Vector3.new(onLine.X, edgeHeight(e.ctx, att.s, att.side), onLine.Z)
				e.t = sg.d * att.tau
				plan.ends[which] = e
			end
		end
		if not next(plan.ends) then
			return nil
		end
		-- (a free end carrying on into a roundabout's entry arrives along it, see Plan2.ringLeg)
		local startJ: any, finishJ: any = plan.ends.start, plan.ends.finish
		local fe = rec.flushEnd
		if fe and fe.at == "finish" and not finishJ then
			finishJ = { q = pts[#pts], t = fe.t }
		elseif fe and fe.at == "start" and not startJ then
			startJ = { q = pts[1], t = fe.t }
		end
		local path: any = rampPath(pts, startJ, finishJ, rampW / 2, function(samples: any, ctrl: any)
			levelWithRoads(samples, plan.ends, rampW, ctrl)
		end)
		path = splitWhereClear(path, plan)
		local reach = rampW / 2 * math.tan(math.rad(S.MiterLimit) / 2)
		plan.pd = pathData(path, false, reach)
		if Banking.on() then
			-- (its own curves banked as the road's are, level from each road it joins on to where it and its sidewalks have
			-- left that one's: see Banking)
			local along, length = Banking.planOf(plan.pd, pathHelper(plan.pd))
			local level = {}
			for _, e in plan.ends do
				local walks = (if e.ctx.sidewalk[e.att.side] then e.ctx.sidewalkW else 0) + (if S.LeftSidewalk then S.SidewalkWidth else 0)
				local _, clear = paveClear(plan, e, walks)
				if e.isExit then
					table.insert(level, { -1e9, if clear then along(clear) + 4 else length })
				else
					table.insert(level, { if clear then along(clear) - 4 else 0, 1e9 })
				end
			end
			plan.pd = Banking.bankPath(plan.pd, rampW / 2, reach, level)
		end
		plan.follow = rampFollow(plan)
		plan.clip = rampClip(plan)
		-- the ramp meets the road it joins edge to edge (see rampClip), level with it
		plan.roundAt = roadSurface(plan.pd, rampW / 2, 0, -1, plan.follow, plan.clip)
		for _, e in plan.ends do
			if e.ctx.barrier[e.att.side] then
				plan.bt = plan.bt or e.ctx.bt
			end
		end
		plan.barrierLines = if plan.bt then rampBarrierLines(plan, plan.bt) else {}
		plan.shoulderLines = rampShoulderLines(plan)
		plan.walkLines = rampSidewalkLines(plan)
		for _, e in plan.ends do
			e.island = rampIsland(plan, e)
		end
		plan.openings = rampOpenings(plan, pts)
		return plan
	end)
end

-- Builds a planned ramp: its own road (meeting the road it joins edge to edge, level with it), the pavement and
-- tapers beside the road (flush with the ramp where they meet), its lines continuing into those beside the road, its
-- barriers and its emergency lanes.
local function emitRamp(plan: any)
	local function emit(): (any, any)
		local src = prepareSources()
		local model, stats = buildGenerated(plan.pd, src, {
			levelSign = -1,
			follow = plan.follow,
			clip = plan.clip,
			noMarkings = true,
			noBarriers = true,
			noShoulders = true,
			noSidewalks = true,
			-- (its bottom clear of the road's platform where it starts over it, so their faces never lie in one plane)
			platformBase = 0.1,
			-- (where it carries on into a roundabout's entry, see Plan2.ringLeg)
			linkStart = plan.flush ~= nil and plan.flush.start == true,
			linkFinish = plan.flush ~= nil and plan.flush.finish == true,
		})
		model.Name = "Ramp"
		local flatBase = partBase(src.road.base.Color, src.road.base.Material, false, nil, src.road.base.MaterialVariant,
			S.RoadAs == "MeshPart")
		flatBase.Name = "Road"
		local wedgeBase = Instance.new("WedgePart")
		wedgeBase.Name = "RoadTaper"
		wedgeBase.TopSurface = Enum.SurfaceType.Smooth
		wedgeBase.BottomSurface = Enum.SurfaceType.Smooth
		wedgeBase.Color = src.road.base.Color
		wedgeBase.Material = src.road.base.Material
		wedgeBase.MaterialVariant = src.road.base.MaterialVariant
		finishBase(wedgeBase, false)
		for _, e in plan.ends do
			stats.surface += emitRegionSurface(model, e.rg, flatBase, wedgeBase)
		end
		if src.platform then
			-- the platform carries on under the ramp's lanes beside the road, piece for piece, from their bottom down to
			-- clear of the bottoms of the road's own platform (reaching out under their start) and the ramp's (0.1 up), so
			-- none of them lie in one plane
			local platformFlat = finishBase(platformPart(), false)
			local platformWedge = finishBase(platformPart("Wedge"), false)
			for _, e in plan.ends do
				stats.platform += emitRegionSurface(model, e.rg, platformFlat, platformWedge, -e.rg.ctx.T,
					math.max(S.PlatformDepth - 0.05, 0.05))
			end
		end

		local lanes: number, laneW: number = plan.lanes, plan.laneW
		-- strips on the ramp stop short of its free ends (joined to no road), so their end faces don't lie in the
		-- pavement's (as shortOfEnds in buildGenerated: lines a level step, emergency lanes 2); not where it carries on
		-- into a roundabout's entry (plan.flush, see Plan2.ringLeg), whose own run on from there flush
		local flush: any = plan.flush or {}
		local function shortOfFree(pts: any, by: number)
			local function pull(k: number, toward: number)
				local v = pts[toward] - pts[k]
				if v.Magnitude > 4 * by then
					pts[k] += v * (by / v.Magnitude)
				end
			end
			if #pts >= 2 then
				if not plan.ends.start and not flush.start then
					pull(1, 2)
				end
				if not plan.ends.finish and not flush.finish then
					pull(#pts, #pts - 1)
				end
			end
		end
		-- (and a barrier's or sidewalk's end there runs right to it, square)
		local function flushJoins(joins: any): any
			if not (flush.start or flush.finish) then
				return joins
			end
			local out = if joins then table.clone(joins) else {}
			out.flushStart = out.flushStart or flush.start
			out.flushFinish = out.flushFinish or flush.finish
			return out
		end
		local lines: any = markingLines()
		for _, line in lines do
			local off: number, lw: number = line[1], line.width
			local poly, lift, _, chordDip = offsetPath(plan.pd.path, plan.pd.segs, false, plan.roundAt, off, S.Width / 2, lw)
			local pts, lifts, dip = rampLine(plan, poly, lift, chordDip, function(e: any): any
				local ctx, att, rg = e.ctx, e.att, e.rg
				-- (the line its lanes are measured from beside the road: its edge line, or past a bike lane, see
				-- Plan2.rampLanes)
				local inner: number = rg.from
				-- which lane boundary this line is beside the road: 0 = the road's edge line, lanes = the outer edge
				local kappa: number = math.round(lanes / 2 + att.side * att.tau * off / laneW)
				if kappa <= 0 then
					-- the road's own (dashed) edge line runs here, or past a bike lane the line just outside that; this one starts
					-- where the two have parted
					local sp = ctx.layout.spans and ctx.layout.spans[att.side]
					local theirs = if ctx.bike and ctx.bike[att.side] and sp and sp.bike then ctx.lineW.Lane else ctx.lineW.Edge
					return {
						measure = function(p)
							return att.side * ctx.hp.project(p).lateral - inner
						end,
						limit = (theirs + lw) / 2,
					}
				elseif kappa >= lanes then
					-- the outer edge carries on from where the road's edge line stops, at the start of the taper
					local rp, rl = regionLine(rg, 0, rg.Lr, function(w)
						return rg.inner(w) + rg.open(w)
					end)
					return { pts = rp, lifts = rl }
				end
				local rp, rl = regionLine(rg, kappa * (rg.Lt + rg.Lp) + rg.Lt, rg.Lr, function()
					return inner + kappa * laneW
				end)
				return { pts = rp, lifts = rl }
			end)
			if pts then
				shortOfFree(pts, Tuning.LEVEL_STEP)
				-- the ramp's boxes overlapping at a sharp bend sit a level step apart (downward): its lines reach that far
				for k, l in lifts do
					lifts[k] = l + Tuning.LEVEL_STEP
				end
				local lineSrc = if line[3] then src.center else src.white
				-- (raised a hair over the road's lines it carries on from, so their joint never lies in one plane)
				stats.marking += emitLine(model, lineSrc, pts, false, lw, line[2], lifts, dip, Tuning.MARK_TOP + 0.01 * Tuning.MARK_FINE)
			end
		end

		if plan.bt then
			for _, bl in plan.barrierLines do
				-- (on a sidewalk, its curb's height up)
				local pts = bl.pts
				if bl.raise > 0 then
					pts = table.create(#bl.pts)
					for k, p in bl.pts do
						pts[k] = p + Banking.up(p) * bl.raise
					end
				end
				-- raised a hair over the road's barrier it runs on from, so their joint never lies in one plane
				stats.barrier += emitBarrier(model, plan.bt, pts, bl.lifts, false, bl.mirror, flushJoins(bl.joins), 0.01)
			end
		end
		if #(plan.walkLines or {}) > 0 then
			local walk = sidewalkTemplate()
			for _, wl in plan.walkLines do
				-- (as the barriers, a hair over the road's sidewalk it runs on from)
				stats.sidewalk += emitBarrier(model, walk, wl.pts, wl.lifts, false, wl.mirror, flushJoins(wl.joins), 0.01)
			end
			-- the gore's island, in the sidewalk's look, down through the road as a sidewalk reaches
			local island: any = Instance.new("WedgePart")
			island.Anchored = true
			island.CanTouch = false
			island.TopSurface = Enum.SurfaceType.Smooth
			island.BottomSurface = Enum.SurfaceType.Smooth
			Materials.paint(island, "SidewalkMaterial")
			island.Color = toColor(S.SidewalkColor)
			local depth = S.CurbHeight + math.max(S.Thickness - Tuning.LEVEL_STEP, 0.01)
			for _, e in plan.ends do
				for _, t in e.island or {} do
					stats.sidewalk += emitTriangle(model, island, t[1], t[2], t[3], depth, "Sidewalk")
				end
			end
			if src.platform then
				-- the platform out under its sidewalks too, as a road's (from where each starts; its bottom clear of the
				-- ramp's platform's and the road's, so none of them lie in one plane), with no overhang past one facing the
				-- road, which starts only half a stud past the road's sidewalk
				local over = if math.abs(S.PlatformOverhang) < 0.05 then -0.05 else S.PlatformOverhang
				for _, wl in plan.walkLines do
					-- (emitBarrier sets it in by its base raise too: out to a hair inside the road's platform beside it)
					local w = S.SidewalkWidth + (if wl.inner then -0.05 else over) + 0.1
					local strip = src.platform.edge(w, platformRise(src.platform, 0.15), math.min(1, plan.rampW / 4))
					stats.platform += emitBarrier(model, strip, wl.pts, wl.lifts, false, wl.mirror, flushJoins(wl.joins), 0.15)
				end
			end
		end
		if src.shoulder then
			for _, sl in plan.shoulderLines do
				local lifts = table.create(#sl.lifts)
				for k, l in sl.lifts do
					lifts[k] = l + Tuning.LEVEL_STEP
				end
				local pts = table.clone(sl.pts)
				shortOfFree(pts, 2 * Tuning.LEVEL_STEP)
				stats.shoulder += emitPolyline(model, src.shoulder, pts, false, sl.width, lifts, Tuning.SHOULDER_TOP, "Shoulder")
			end
		end
		Emit.settle(model)
		stats.total = stats.surface + stats.corner + stats.marking + stats.barrier + stats.shoulder + stats.sidewalk + stats.platform
			+ stats.fill
		return model, stats
	end
	return withSettings(plan.SR, function(): (any, any)
		-- (all of it leaning as the ramp does, where that's banked: see Banking)
		return Banking.over(plan.pd, function(): (any, any)
			local model, stats = emit()
			Banking.mark(model)
			return model, stats
		end)
	end)
end

return {
	rampPlan = rampPlan,
	rampReach = rampReach,
	emitRamp = emitRamp,
}
