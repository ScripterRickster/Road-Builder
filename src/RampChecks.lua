--[[
	RampChecks: Checking a ramp's points as they're placed: the roads it joins and what stops it.
]]

local Config = require(script.Parent.Config)
local Lanes = require(script.Parent.Lanes)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)
local RampGeometry = require(script.Parent.RampGeometry)
local Ramps = require(script.Parent.Ramps)

local DEFAULTS = Config.DEFAULTS
local edgeLineAt = Lanes.edgeLineAt
local roadContext = RoadContext.roadContext
local edgeHeight = RoadContext.edgeHeight
local Plan2 = PlanGeometry.Plan2
local joinWindow = RampGeometry.joinWindow
local rampSide = RampGeometry.rampSide
local meetRoad = RampGeometry.meetRoad
local rampPlan = Ramps.rampPlan

-- The roads ramp points meet at their start (exit) and end (entrance): road ids, from the stored roads recs.
-- ctxOf(id) (optional) = that road's context, for reusing ones already worked out.
local function findRampRoads(points: any, lanes: any, recs: any, ctxOf: any?): (any, any)
	local found = {}
	local n = #points
	if n < 2 then
		return nil, nil
	end
	-- only roads whose waypoints come anywhere near either end are worth laying out
	local function near(rec)
		local width = tonumber(rec.settings.Width) or DEFAULTS.Width
		local margin = width / 2 + lanes * width / 2 + 40
		local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
		for _, p in rec.points do
			x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
		end
		for _, q in { points[1], points[n] } do
			if q.X >= x0 - margin and q.X <= x1 + margin and q.Z >= z0 - margin and q.Z <= z1 + margin then
				return true
			end
		end
		return false
	end
	-- (an end on a roundabout, or just off its edge, joins no road: it comes into the ring as an entry, see Plan2.ringLeg)
	local ctxFor = ctxOf or function(id: string): any
		return if recs[id] then roadContext(recs[id]) else nil
	end
	local onRing = {
		start = (Plan2.nearRing(points[1], recs, ctxFor)) ~= nil,
		finish = (Plan2.nearRing(points[n], recs, ctxFor)) ~= nil,
	}
	for _, rec: any in recs do
		if not rec.ramp and not rec.roundabout and near(rec) then
			local ctx: any = if ctxOf then ctxOf(rec.id) else roadContext(rec)
			if ctx then
				local lift = Vector3.new(0, ctx.heightOffset, 0)
				for _, e: any in { { "start", points[1], points[2] - points[1] }, { "finish", points[n], points[n] - points[n - 1] } } do
					local att: any = if onRing[e[1]] then nil else meetRoad(ctx, e[2] + lift, e[3], lanes)
					local edge: number = if att then math.abs(att.edge) else math.huge
					if att and (not found[e[1]] or edge < found[e[1]].edge) then
						found[e[1]] = { id = rec.id, edge = edge }
					end
				end
			end
		end
	end
	return found.start and found.start.id, found.finish and found.finish.id
end

-- The road a ramp's end at q would join, for placing ramp points by clicking: q is on a road's surface or the ground
-- beside it (or with waypoint, q is a ramp waypoint: below the surface by the road's Height Offset), within a ramp's
-- reach of its edge (as for meetRoad, its direction aside). ctxOf(id) = that road's context, nil if a ramp can't join
-- it. Returns { id, side, s, loop (its length if a loop), point = the junction as a waypoint (centred on the ramp's
-- lanes beside the edge, level with the road's edge there), heading (unit, along the road), width (the ramp's) }, or
-- nil.
local function rampSnap(q: any, lanes: number, recs: any, ctxOf: any, waypoint: boolean?): any
	-- (on a roundabout, or just off its edge, it joins none: it comes into the ring, see Plan2.ringLeg)
	if Plan2.nearRing(q, recs, ctxOf) then
		return nil
	end
	local best, bestEdge = nil, math.huge
	for id, rec in recs do
		local ctx = if rec.ramp or rec.roundabout then nil else ctxOf(id)
		if ctx then
			local pr = ctx.hp.project(q)
			local side, edge = rampSide(ctx, pr.lateral)
			local lo, hi = joinWindow(ctx, side, lanes)
			-- a click lands on the road's surface, or on the ground where its waypoints lie
			local level = pr.seg ~= nil
				and (math.abs(q.Y + ctx.heightOffset - pr.foot.Y) <= ctx.gap
					or (not waypoint and math.abs(q.Y - pr.foot.Y) <= ctx.gap))
			if level and edge >= lo and edge <= hi and math.abs(edge) < bestEdge then
				local laneW = ctx.layout.laneW
				local base, sg = ctx.hp.point(pr.s)
				local line = edgeLineAt(ctx.layout, side)
				-- (its lanes past a bike lane there, see Plan2.rampLanes)
				local from = Plan2.rampLanes(ctx, side)
				local onLine = base + sg.r * (side * (from + lanes * laneW / 2))
				local flat = Vector3.new(sg.d.X, 0, sg.d.Z)
				best, bestEdge = {
					id = id,
					side = side,
					s = pr.s,
					loop = if ctx.hp.closed then ctx.hp.total else nil,
					point = Vector3.new(onLine.X, edgeHeight(ctx, pr.s, side) - ctx.heightOffset, onLine.Z),
					heading = if flat.Magnitude > 1e-6 then flat.Unit else Vector3.xAxis,
					-- (its edges as wide as the road's would be without a bike lane or parking there, as the ramp is built, see
					-- Plan2.bikeRoom)
					width = lanes * laneW + 2 * (ctx.W / 2 - line
						- Plan2.bikeRoom(ctx.rec.settings, ctx.bt and ctx.bt.width, side, ctx.layout, true)),
				}, math.abs(edge)
			end
		end
	end
	return best
end

-- Why ramp points meet no road's edge (for the error): what's off at each end, against the nearest road a ramp can
-- join (ctxOf(id) = its context, nil if a ramp can't join it).
local function explainRampMiss(points: any, lanes: number, recs: any, ctxOf: any): string
	local roads, others = {}, 0
	for id, rec in recs do
		if not rec.ramp then
			local ctx = ctxOf(id)
			if ctx then
				table.insert(roads, ctx)
			else
				others += 1
			end
		end
	end
	if #roads == 0 then
		return if others > 0
			then "A ramp joins a highway built as Road Style: Generated with Markings As: Parts, and none of the roads "
				.. "here is one. Build (or rebuild) the highway that way first."
			else "There's no highway for the ramp to join: build the highway first (Road Style: Generated, Markings As: "
				.. "Parts), then the ramp."
	end
	local n = #points
	local notes = {}
	-- the first point leaves a road (an exit), the last joins one (an entrance)
	for _, e in { { 1, 2, true }, { n, n - 1, false } } do
		local k, other, leaves = e[1], e[2], e[3]
		local q = points[k]
		local best, bestOff = nil, math.huge
		for _, ctx in roads do
			local lq = q + Vector3.new(0, ctx.heightOffset, 0)
			local pr = ctx.hp.project(lq)
			if pr.seg then
				local side, edge = rampSide(ctx, pr.lateral)
				local lo, hi = joinWindow(ctx, side, lanes)
				local dy = lq.Y - pr.foot.Y
				-- roughly how far it is from joining that road
				local off = math.max(edge - hi, lo - edge, 0) + math.max(math.abs(dy) - ctx.gap, 0)
				if off < bestOff then
					best, bestOff = { ctx = ctx, pr = pr, edge = edge, dy = dy, lo = lo, hi = hi }, off
				end
			end
		end
		if best then
			if best.edge > best.hi then
				table.insert(notes, string.format(
					"point %d is %.1f studs out from the nearest highway's edge (at most %.1f)", k, best.edge, best.hi))
			elseif best.edge < best.lo then
				table.insert(notes, string.format(
					"point %d is %.1f studs in from the nearest highway's edge, over its inner lanes (at most %.1f)",
					k, -best.edge, -best.lo))
			elseif math.abs(best.dy) > best.ctx.gap then
				table.insert(notes, string.format("point %d is %.1f studs %s the highway (at most %g)", k,
					math.abs(best.dy), if best.dy > 0 then "above" else "below", best.ctx.gap))
			else
				local sg = best.ctx.pd.segs[best.pr.seg]
				local d = if leaves then points[other] - q else q - points[other]
				local f, fd = Vector3.new(sg.d.X, 0, sg.d.Z), Vector3.new(d.X, 0, d.Z)
				local angle = 90
				if f.Magnitude > 1e-3 and fd.Magnitude > 1e-3 then
					angle = math.deg(math.acos(math.clamp(math.abs(f.Unit:Dot(fd.Unit)), 0, 1)))
				end
				table.insert(notes, string.format(
					"at point %d the ramp %s the highway at %.0f degrees, but it has to run along it there (within "
						.. "75): move point %d further along the highway",
					k, if leaves then "leaves" else "joins", angle, other))
			end
		end
	end
	return "The ramp doesn't start or end at a highway's edge: " .. table.concat(notes, "; ") .. ". (Placing ramp "
		.. "points by clicking the highway near its edge puts them in the right spot.)"
end

-- Where ramp points meet the roads params names (start, finish; ctxOf(id) = its context): fn(ctx, its settings, how it meets it: see meetRoad, or
-- nil, whether that's for its direction alone, whether it leaves there) for each end that has one, till it returns something, which is returned.
local function atEnds(points: any, params: any, ctxOf: any, fn: (any, any, any, boolean, boolean) -> any): any
	local n = #points
	for _, leaves in { true, false } do
		local id = if leaves then params.start else params.finish
		local ctx = if id and n >= 2 then ctxOf(id) else nil
		if ctx then
			local q, o = points[if leaves then 1 else n], points[if leaves then 2 else n - 1]
			local at = q + Vector3.new(0, ctx.heightOffset, 0)
			local lanes = math.clamp(math.round(tonumber(params.lanes) or 1), 1, 6)
			local att = meetRoad(ctx, at, if leaves then o - q else q - o, lanes)
			local seg = ctx.hp.project(at).seg
			local across = att == nil and seg ~= nil and meetRoad(ctx, at, ctx.pd.segs[seg].d, lanes) ~= nil
			local said = fn(ctx, ctx.rec.settings, att, across, leaves)
			if said ~= nil then
				return said
			end
		end
	end
	return nil
end

-- What to do about a ramp that goes straight off the edge it starts at, or comes straight at the one it ends at, and runs along none: it can't be
-- built. nil: it can.
local function straight(points: any, params: any, ctxOf: any): string?
	local along = atEnds(points, params, ctxOf, function(_, _, att: any): any
		return if att then true else nil
	end)
	return if along then nil else atEnds(points, params, ctxOf, function(_, _, _, across: boolean, leaves: boolean): any
		return if not across then nil
			elseif leaves then "The ramp goes straight off the highway's edge, but it has to run along it first. Press Ctrl+Z till only point 1 is left, "
				.. "then click further along the highway, beside its edge, before you turn away."
			else "The ramp comes straight at the highway's edge, but it has to run along it to join. Press Ctrl+Z, then click beside the highway some way "
				.. "before the spot where it joins, and that spot again."
	end)
end

-- What to say of a ramp that leaves or joins a road against the cars by that edge of it: it's built all the same. nil: it doesn't.
local function against(points: any, params: any, ctxOf: any): string?
	return atEnds(points, params, ctxOf, function(_, set: any, att: any): any
		if not att then
			return nil
		end
		-- (which way they drive there: on a one-way road, the way its points run)
		local way = if set.TwoWay == false then 1 elseif (set.DriveOn or DEFAULTS.DriveOn) == "Left" then -att.side else att.side
		return if att.tau ~= way
			then "On that side of the highway the cars drive the other way: press Ctrl+Z and place the ramp the other way along it, or on its other side."
			else nil
	end)
end

-- Whether ramp points would build, without building anything: true and what the ramp does, or false and the
-- problem. params = { lanes, taper, laneLength, start?, finish? } as for build: the ids of the roads its ends join,
-- else found from the points. recs and ctxOf as for findRampRoads.
local function checkRamp(points: any, params: any, recs: any, ctxOf: any): (boolean, string)
	local lanes = math.clamp(math.round(tonumber(params.lanes) or 1), 1, 6)
	local start: any, finish: any = params.start, params.finish
	if not (start or finish) then
		start, finish = findRampRoads(points, lanes, recs, ctxOf)
	end
	if not (start or finish) then
		return false, explainRampMiss(points, lanes, recs, ctxOf)
	end
	local ok: boolean, plan: any = pcall(rampPlan, {
		id = "",
		points = points,
		settings = {},
		ramp = { lanes = lanes, taper = params.taper, laneLength = params.laneLength, start = start, finish = finish },
	}, ctxOf)
	if not ok then
		return false, tostring(plan)
	end
	local ends = { lanes = lanes, start = start, finish = finish }
	if not plan then
		return false, straight(points, ends, ctxOf) or explainRampMiss(points, lanes, recs, ctxOf)
	end
	local said = {}
	local plural = if lanes > 1 then "s" else ""
	for _, which in { "start", "finish" } do
		local e: any = plan.ends[which]
		if e then
			-- which way it turns off (or comes in), as the driver on the ramp sees it
			local side = if e.att.side * e.att.tau > 0 then "right" else "left"
			table.insert(said, if e.isExit
				then string.format("leaves the highway to the %s, its lane%s opening along the %.0f studs of highway before "
					.. "point 1", side, plural, e.rg.Lr)
				else string.format("joins the highway from the %s, its lane%s merging along the %.0f studs of highway after "
					.. "point %d", side, plural, e.rg.Lr, #points))
		elseif (Plan2.steepEnd({ points = points, ramp = { lanes = lanes, [which] = if which == "start" then start else finish } },
			which, recs, ctxOf)) ~= nil
		then
			-- (by a road's edge, too steep there to run along it: an intersection of its own, see Plan2.ringLeg)
			table.insert(said, string.format("%s the road by point %d at an intersection of its own (it meets it too "
				.. "steeply there to %s along it)", if which == "start" then "leaves" else "joins",
				if which == "start" then 1 else #points, if which == "start" then "peel off" else "merge"))
		end
	end
	local wrong = against(points, ends, ctxOf)
	return true, "The ramp " .. table.concat(said, ", and ") .. "." .. if wrong then " " .. wrong else ""
end

return {
	findRampRoads = findRampRoads,
	rampSnap = rampSnap,
	explainRampMiss = explainRampMiss,
	straight = straight,
	against = against,
	checkRamp = checkRamp,
}
