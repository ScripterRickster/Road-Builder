--[[
	Network: Building roads among the stored ones (buildNetwork): rebuilding the roads a build meets, ramps ending on
	roundabouts or steeply on roads, railway tracks and the roads they cross on the level (see Rails, Crossings); a network
	whose traffic keeps left built as the mirror image of one keeping right (see Mirror).
]]

local Config = require(script.Parent.Config)
local Mirror = require(script.Parent.Mirror)
local Path = require(script.Parent.Path)
local Lanes = require(script.Parent.Lanes)
local TemplateRoads = require(script.Parent.TemplateRoads)
local RoadData = require(script.Parent.RoadData)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)
local RampGeometry = require(script.Parent.RampGeometry)
local Ramps = require(script.Parent.Ramps)
local Junctions = require(script.Parent.Junctions)
local RoadJoins = require(script.Parent.RoadJoins)
local TemplateJoined = require(script.Parent.TemplateJoined)
local Connections = require(script.Parent.Connections)
local Tidy = require(script.Parent.Tidy)
local Bridges = require(script.Parent.Bridges)
local Joints = require(script.Parent.Joints)
local Tunnels = require(script.Parent.Tunnels)
local BankLevels = require(script.Parent.BankLevels)
local BankFill = require(script.Parent.BankFill)
local Rails = require(script.Parent.Rails)
local RailWorks = require(script.Parent.RailWorks)
local AddOns = require(script.Parent.AddOns)
local StopSites = require(script.Parent.StopSites)
local Switches = require(script.Parent.Switches)
local Crossings = require(script.Parent.Crossings)
local CulDeSac = require(script.Parent.CulDeSac)
local Driveways = require(script.Parent.Driveways)
local Street = require(script.Parent.Street)
local CrossingGear = require(script.Parent.CrossingGear)
local Trackside = require(script.Parent.Trackside)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local computePath = Path.computePath
local edgeLineAt = Lanes.edgeLineAt
local TemplateRoad = TemplateRoads.TemplateRoad
local withSettings = RoadData.withSettings
local writeRoad = RoadData.writeRoad
local storedTracks = RoadData.storedTracks
local pathHelper = RoadContext.pathHelper
local roadContext = RoadContext.roadContext
local surfaceHeight = RoadContext.surfaceHeight
local Plan2 = PlanGeometry.Plan2
local joinWindow = RampGeometry.joinWindow
local rampSide = RampGeometry.rampSide
local meetRoad = RampGeometry.meetRoad
local rampPlan = Ramps.rampPlan
local emitRamp = Ramps.emitRamp
local roadJunctions = Junctions.roadJunctions
local roadJoins = RoadJoins.roadJoins
local buildRoadModel = TemplateJoined.buildRoadModel
local Connect = Connections.Connect

-- (see Config.breathe)
local breathe = Config.breathe

-- The roundabout whose ring ramp waypoint q (under the surface by its Height Offset) lies on, or just off its edge
-- (within Plan2.RING_REACH studs: a click by its curb), at its level: its id, context and q's projection onto its
-- ring; nil if none. recs = the stored roads, ctxOf(id) = a road's context (see buildNetwork).
Plan2.RING_REACH = 6
function Plan2.nearRing(q: any, recs: any, ctxOf: any): (any, any, any)
	for id, r in recs do
		local ctx = if r.roundabout then ctxOf(id) else nil
		if ctx and ctx.join then
			local pr = ctx.hp.project(q + Vector3.new(0, ctx.heightOffset, 0))
			if pr.seg and math.abs(pr.lateral) <= ctx.W / 2 + Plan2.RING_REACH
				and math.abs(q.Y + ctx.heightOffset - pr.foot.Y) <= math.max(ctx.reach, ctx.gap)
			then
				return id, ctx, pr
			end
		end
	end
	return nil, nil, nil
end

-- The road ramp rec's end `which` lies by the edge of (where a ramp end joining it would: see meetRoad, its window and
-- level), meeting it too steeply to peel off (or merge) along it - the road it names there, or else the nearest one -
-- for an intersection of its own with it (see Plan2.ringLeg; only where both make intersections, Auto Intersections):
-- its id, context and the end's projection onto it (the end lifted by its Height Offset); nil where it meets one the
-- usual way, or none. recs = the stored roads, rampCtx(id) = a road's context if a ramp can join it.
function Plan2.steepEnd(rec: any, which: string, recs: any, rampCtx: any): (any, any, any)
	local pts = rec.points
	local n = #pts
	local lanes = math.clamp(math.round(tonumber(rec.ramp.lanes) or 1), 1, 6)
	local q = if which == "finish" then pts[n] else pts[1]
	local o = if which == "finish" then pts[n - 1] else pts[2]
	local dir = if which == "finish" then q - o else o - q
	local named = rec.ramp[which]
	local best: any, bestEdge = nil, math.huge
	for id, r in recs do
		if not r.ramp and not r.roundabout and (named == nil or named == id) and #r.points >= 2 then
			-- (only roads whose waypoints come anywhere near: see findRampRoads)
			local width = tonumber(r.settings.Width) or DEFAULTS.Width
			local margin = width / 2 + lanes * width / 2 + 40
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for _, p in r.points do
				x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
			end
			local ctx = if q.X >= x0 - margin and q.X <= x1 + margin and q.Z >= z0 - margin and q.Z <= z1 + margin
				then rampCtx(id)
				else nil
			if ctx and ctx.join then
				local lq = q + Vector3.new(0, ctx.heightOffset, 0)
				local pr = ctx.hp.project(lq)
				if pr.seg then
					local side, edge = rampSide(ctx, pr.lateral)
					local lo, hi = joinWindow(ctx, side, lanes)
					if edge >= lo and edge <= hi and math.abs(lq.Y - pr.foot.Y) <= ctx.gap + ctx.slack then
						if meetRoad(ctx, lq, dir, lanes) then
							return nil, nil, nil
						elseif math.abs(edge) < bestEdge then
							best, bestEdge = { id, ctx, pr }, math.abs(edge)
						end
					end
				end
			end
		end
	end
	if best then
		return best[1], best[2], best[3]
	end
	return nil, nil, nil
end

-- A ramp (rec) whose free end (joining no road) lies on a roundabout's ring (or just off its edge, see Plan2.nearRing)
-- carries on into it as an entry (or out of it, at its start): its last stretch, up to 40 studs (no more than half the
-- ramp), becomes a short straight road of the ramp's own look (its settings as the ramp lays out: see rampPlan) joining
-- the ring as any road does (its end moved onto the ring, a stud in from its edge, if it lay further out), built with
-- the ramp and never stored, the ramp arriving at it along it. The same where its end lies by a road's edge but meets
-- it too steeply to peel off along it (see Plan2.steepEnd): that stretch joins the road at an intersection of its own.
-- recs = the stored roads, ctxOf / rampCtx their contexts (see buildNetwork). Returns { leg = that road's record (id =
-- the ramp's .. "~ring" / "~road", carrying on from the ramp end to end), ring = the id of the ring (or road) it joins,
-- kind = "ring" / "road", at = the ramp's end there ("start" / "finish"), trimmed = the ramp's record without that
-- stretch (flushEnd = { at, t = the leg's heading }), plan = its rampPlan }, or nil.
function Plan2.ringLeg(rec: any, recs: any, ctxOf: any, rampCtx: any): any
	local pts = rec.points
	local n = #pts
	if not rec.ramp or n < 2 then
		return nil
	end
	for _, which in { "finish", "start" } do
		local other = rec.ramp[which]
		local q = if which == "finish" then pts[n] else pts[1]
		local ringId: any, ring: any, pr: any = nil, nil, nil
		if not (other and rampCtx(other)) then
			ringId, ring, pr = Plan2.nearRing(q, recs, ctxOf)
		end
		local kind = "ring"
		if not ringId then
			ringId, ring, pr = Plan2.steepEnd(rec, which, recs, rampCtx)
			kind = "road"
		end
		if ringId and math.abs(pr.lateral) > ring.W / 2 - 1 then
			-- (onto the ring, a stud in from its edge)
			local out = Vector3.new(q.X - pr.foot.X, 0, q.Z - pr.foot.Z)
			if out.Magnitude > 1e-6 then
				local on = pr.foot + out.Unit * math.max(ring.W / 2 - 1, 0)
				q = Vector3.new(on.X, q.Y, on.Z)
			end
		end
		if ringId then
			-- (the ramp's waypoints lie under its surface by the Height Offset of the road whose look it takes)
			local lookId = rec.ramp.start or rec.ramp.finish
			local look = if lookId then rampCtx(lookId) else nil
			if not look then
				return nil
			end
			-- walk back from that end (right on the ring's surface) along the ramp's points to where the leg starts
			local total = 0
			for k = 2, n do
				total += (pts[k] - pts[k - 1]).Magnitude
			end
			local want = math.min(40, total / 2)
			local order = table.create(n)
			for k = 1, n do
				order[k] = if which == "finish" then pts[n + 1 - k] else pts[k]
			end
			order[1] = Vector3.new(q.X, surfaceHeight(ctxOf(ringId), q) - look.heightOffset, q.Z)
			local walked, split, cut = 0, nil, nil
			for k = 2, n do
				local len = (order[k] - order[k - 1]).Magnitude
				if walked + len >= want and len > 1e-6 then
					split, cut = order[k - 1]:Lerp(order[k], (want - walked) / len), k
					break
				end
				walked += len
			end
			if not split or want < 10 then
				return nil
			end
			-- (level with the ring there: the leg's straight run in to it lies on the ring's surface, see stretchPath)
			split = Vector3.new(split.X, order[1].Y, split.Z)
			-- (order[1..cut-1] lie on the leg, from the ring out; the ramp keeps split and order[cut..n]); the leg runs straight
			-- from the ramp's end to the ring, the ramp arriving there along it (rec.flushEnd, see rampPlan)
			local legPts, rampPts = { order[1], split }, { split }
			for k = cut, n do
				table.insert(rampPts, order[k])
			end
			local function reversed(list: { any }): { any }
				local out = table.create(#list)
				for k = #list, 1, -1 do
					table.insert(out, list[k])
				end
				return out
			end
			-- (each in the ramp's own direction of travel)
			if which == "finish" then
				legPts, rampPts = reversed(legPts), reversed(rampPts)
			end
			local way = legPts[2] - legPts[1]
			if way.Magnitude < 1e-3 then
				return nil
			end
			local trimmed = table.clone(rec)
			trimmed.points = rampPts
			trimmed.flushEnd = { at = which, t = way.Unit }
			local ok, plan = pcall(rampPlan, trimmed, rampCtx)
			if not ok or not plan then
				return nil
			end
			local set = table.clone(plan.SR)
			set.Style, set.AutoIntersections, set.MarkingStyle = "Generated", true, "Parts"
			set.BankedCurves = false
			set.LeftBarrier, set.RightBarrier = plan.bt ~= nil, plan.bt ~= nil
			-- (carrying on from the ramp there: leaving it its way, its height there kept, see computePath and stretchPath)
			local joint = if which == "finish" then "start" else "finish"
			local leg = {
				id = rec.id .. "~" .. kind,
				points = legPts,
				settings = set,
				linked = { [joint] = rec.id },
				lead = { [joint] = way.Unit },
				entry = true,
			}
			return { leg = leg, ring = ringId, kind = kind, at = which, trimmed = trimmed, plan = plan }
		end
	end
	return nil
end

-- Builds target (a road or ramp record: id, points, settings, ramp params, model it replaces, links) and rebuilds what
-- it connects to: a road's ramps follow it, the roads a ramp joins get their openings, the roads a road meets (or met
-- before) rebuild their intersections, and the roads it carries on from or into end to end (see resolveLinks) meet it
-- there, those carrying on from it moving with it. recs = every stored road by id, tracks = every railway track: those
-- crossing any road built (or that did) are built again with it, and target may be one itself (track), the roads it
-- crosses (or did) built with it, those pass.wants (the roads of one side of traffic: see buildNetwork), itself only
-- where pass.own; pass.moving, pass.again: the tracks that move with it, and those built again as they are (see
-- Switches.settle). Returns { { rec, model, stats } }
-- for each new model (target first), not yet parented. (As traffic keeps right: see buildNetwork.)
local function buildCore(target: any, recs: any, tracks: any, pass: any?): (any, number)
	-- (each template analyzed once for all of it)
	if not TemplateRoad.kept then
		return TemplateRoad.batch(buildCore, target, recs, tracks, pass)
	end
	local before = recs[target.id]
	-- how each road is laid out before (see Connect.key; worked out on copies, leaving the records as they are), to tell
	-- which change with the target: those it carries on from (their heights run on into it), those carrying on from it,
	-- and so on
	local laidOut = {}
	if not target.track then
		local copies = {}
		for id, rec in recs do
			copies[id] = table.clone(rec)
		end
		Connect.resolve(copies)
		for id, rec in copies do
			laidOut[id] = Connect.key(rec)
		end
	end
	breathe()
	if target.track then
		tracks[target.id] = target
	else
		recs[target.id] = target
	end
	Connect.resolve(recs)
	-- (each road's turn lanes found at its junctions afresh, see Plan2.matchTurns)
	for _, rec in recs do
		rec.turnsBy, rec.turnsTaken = nil, nil
	end
	-- (roads that stand among the others only while this builds, never stored: the circles of the cul-de-sacs at their ends, built
	-- inside them, see CulDeSac; and the entries of ramps, see below)
	local legs, legIds = {}, {}
	local circles, noCircle = CulDeSac.rings(recs)
	local circlesOf: { [string]: { any } }, circleOf: { [string]: string } = {}, {}
	for _, c in circles do
		recs[c.rec.id], legIds[c.rec.id], circleOf[c.rec.id] = c.rec, true, c.of
		circlesOf[c.of] = circlesOf[c.of] or {}
		table.insert(circlesOf[c.of], c)
	end
	breathe()
	local contexts = {}
	-- (where each banked road stays level: worked out from how they all lie unbanked, see BankLevels)
	local replaced = table.clone(target.retired or {})
	table.insert(replaced, target.model)
	local levelsOf, zonesOf, flatOf = BankLevels.new(recs, replaced)
	-- (how railway tracks join one another, and where they cross roads on the level)
	local switches = Switches.new(tracks)
	-- (the stations along them: see StopSites)
	local stations = if next(tracks) then StopSites.stations() else {}
	local crossings = Crossings.new(recs, tracks, zonesOf, flatOf, function(T: any): { any }
		local list = table.clone(replaced)
		table.insert(list, T.rec.model)
		return StopSites.level(stations, T, list)
	end, switches)
	switches.trackOf = crossings.trackOf
	-- (a road's context where it meets others: a Generated road's, banked where its curves are, and risen to the tracks
	-- crossing it, or a template road's)
	local function ctxOf(id)
		if contexts[id] == nil then
			local rec = recs[id]
			if rec and not rec.ramp then
				local level: any = levelsOf(id)
				level = level and table.clone(level)
				local humps = crossings.humps(id, level)
				contexts[id] = roadContext(rec, level, humps) or TemplateRoad.context(rec) or false
			else
				contexts[id] = false
			end
		end
		return contexts[id] or nil
	end
	-- (one a ramp can join: a Generated road's)
	local function rampCtx(id)
		local ctx = ctxOf(id)
		return if ctx and not ctx.template then ctx else nil
	end
	local roads, ramps = {}, {}
	-- intersections: each road's with every other (worked out once per pair)
	local joinCache, joinsOf = {}, {}
	local function joinsFor(id: string): any
		if joinsOf[id] == nil then
			joinsOf[id] = roadJoins(id, recs, ctxOf, joinCache)
		end
		return joinsOf[id]
	end
	-- ramps ending on a roundabout carry on into it as an entry of their own, built with them (see Plan2.ringLeg), as do
	-- those ending by a road too steeply to peel off along it: those roads stand among the others while this builds
	-- (never stored), for the ring (or road) to open for them
	for id, rec in recs do
		if rec.ramp then
			local info = Plan2.ringLeg(rec, recs, ctxOf, rampCtx)
			if info then
				legs[id], legIds[info.leg.id] = info, true
			end
		end
	end
	for _, info in legs do
		recs[info.leg.id] = info.leg
	end
	if target.track then
		-- the roads it crosses, now or before, and those the tracks moving with it do
		local wants: any = pass and pass.wants
		local met = {}
		for _, c in crossings.forTrack(target.id) do
			met[c.road] = true
		end
		for _, id in (pass and pass.moving) or {} do
			for _, c in crossings.forTrack(id) do
				met[c.road] = true
			end
		end
		for _, id in (pass and pass.crossed) or {} do
			met[id] = true
		end
		for id in met do
			if recs[id] and not recs[id].ramp and (not wants or wants(recs[id])) then
				roads[id] = true
			end
		end
	elseif target.ramp then
		ramps[target.id] = true
		for _, which in { "start", "finish" } do
			local id = target.ramp[which]
			if id and rampCtx(id) then
				roads[id] = true
			end
		end
	else
		roads[target.id] = true
		for id, rec in recs do
			if rec.ramp and (rec.ramp.start == target.id or rec.ramp.finish == target.id) then
				ramps[id] = true
				for _, which in { "start", "finish" } do
					local other = rec.ramp[which]
					if other and rampCtx(other) then
						roads[other] = true
					end
				end
			end
		end
		-- the roads it meets now, and those it met before (whose openings for it go); and those its cul-de-sacs do
		for other in joinsFor(target.id).partners do
			roads[other] = true
		end
		for _, c in circlesOf[target.id] or {} do
			for other in joinsFor(c.rec.id).partners do
				roads[other] = true
			end
		end
		for _, other in (before and before.joins) or {} do
			if recs[other] and not recs[other].ramp then
				roads[other] = true
			end
		end
		-- the roads it carries on from or into end to end, now or before (their ends change), and the roads carrying on
		-- from it (and from those, and so on), which move with it
		for _, e in { "start", "finish" } do
			local partner = target.linked and target.linked[e]
			if partner and recs[partner] then
				roads[partner] = true
			end
			-- (and both one-way roads carrying its halves on there)
			for _, id in (target.halves and target.halves[e]) or {} do
				if recs[id] then
					roads[id] = true
				end
			end
			local link = before and before.links and before.links[e]
			if type(link) == "table" and recs[link.id] and not recs[link.id].ramp then
				roads[link.id] = true
			end
		end
		local moving = { [target.id] = true }
		-- (and those that change with it all the same: the other half of a road split in two, see RoadSplit)
		for _, id in target.also or {} do
			if recs[id] then
				moving[id], roads[id] = true, true
			end
		end
		-- (and those it was joined to till one of the two was moved off by hand)
		for id in (before and before.parted) or {} do
			if recs[id] and id ~= target.id then
				moving[id], roads[id] = true, true
			end
		end
		for id, rec in recs do
			if laidOut[id] ~= nil and laidOut[id] ~= Connect.key(rec) and not rec.ramp then
				moving[id], roads[id] = true, true
			end
		end
		local grew = true
		while grew do
			grew = false
			for id, rec in recs do
				if not moving[id] and rec.linked and rec.links then
					for _, e in { "start", "finish" } do
						local link = rec.links[e]
						if type(link) == "table" and moving[link.id] and rec.linked[e] then
							moving[id], roads[id], grew = true, true, true
						end
					end
				end
			end
		end
		-- and what those meet: the roads they meet (or met), their ramps (and the roads those join), the roads they carry
		-- on from or into
		for id in moving do
			local rec = recs[id]
			if id ~= target.id and rec then
				for other in joinsFor(id).partners do
					roads[other] = true
				end
				for _, c in circlesOf[id] or {} do
					for other in joinsFor(c.rec.id).partners do
						roads[other] = true
					end
				end
				for _, other in rec.joins or {} do
					if recs[other] and not recs[other].ramp then
						roads[other] = true
					end
				end
				for _, partner in rec.linked or {} do
					if recs[partner] then
						roads[partner] = true
					end
				end
				for _, ids in rec.halves or {} do
					for _, partner in ids do
						if recs[partner] then
							roads[partner] = true
						end
					end
				end
				for rampId, ramp in recs do
					if ramp.ramp and (ramp.ramp.start == id or ramp.ramp.finish == id) then
						ramps[rampId] = true
						for _, which in { "start", "finish" } do
							local other = ramp.ramp[which]
							if other and rampCtx(other) then
								roads[other] = true
							end
						end
					end
				end
			end
		end
	end
	-- (a ramp with an entry into a roundabout (or a road) rebuilds with that ring, the ring with it: it opens for the entry;
	-- and a roundabout rebuilding with Lane Use or Fish-Hook Entry Arrows, every road joined to it too: their arrows show
	-- the exits round it (see Ring.exits), which a road coming, going or changing there changes. Until neither adds more.)
	local spreading = true
	while spreading do
		spreading = false
		for id, info in legs do
			if (ramps[id] or roads[info.ring]) and not (ramps[id] and roads[info.ring]) then
				ramps[id], roads[info.ring], spreading = true, true, true
			end
		end
		-- (a cul-de-sac's circle with its road, and the road with it)
		for id, of in circleOf do
			if (roads[id] or roads[of]) and not (roads[id] and roads[of]) then
				roads[id], roads[of], spreading = true, true, true
			end
		end
		for id in table.clone(roads) do
			local rset = recs[id] and recs[id].roundabout and recs[id].settings
			if rset and rset.EntryArrows == true and (rset.EntryArrowStyle or DEFAULTS.EntryArrowStyle) ~= "Right Turn" then
				for other in joinsFor(id).partners do
					if not roads[other] and not legIds[other] and recs[other] and not recs[other].ramp then
						roads[other], spreading = true, true
					end
				end
			end
		end
	end
	-- the railway tracks crossing any of those roads, now or before: each gives way to the paving there (see Crossings)
	local railways: { [string]: boolean } = {}
	if next(tracks) ~= nil then
		for id in roads do
			for _, c in crossings.forRoad(id) do
				railways[c.track] = true
			end
			for _, t in (if id == target.id then before and before.crosses else recs[id] and recs[id].crosses) or {} do
				if tracks[t] then
					railways[t] = true
				end
			end
		end
		for _, list in { (pass and pass.moving) or {}, (pass and pass.again) or {} } do
			for _, id in list do
				railways[id] = true
			end
		end
		railways[target.id] = nil
	end
	-- every ramp on a road being rebuilt shapes that road's openings, rebuilt itself or not
	local all = {}
	for id in roads do
		ctxOf(id)
	end
	local plans = {}
	for id, rec in recs do
		if rec.ramp and (ramps[id] or roads[rec.ramp.start or false] or roads[rec.ramp.finish or false]) then
			-- (one carrying on into a roundabout: without its entry, its end there flush with that entry's)
			local plan = if legs[id] then legs[id].plan else rampPlan(rec, rampCtx)
			if plan then
				if legs[id] then
					plan.flush = { [legs[id].at] = true }
				end
				plans[id] = plan
			elseif id == target.id then
				error("The ramp doesn't meet the edge of a Generated road (with part markings) at either end.", 0)
			end
		end
	end
	local function addOpenings(into, from)
		for side, list in from do
			into[side] = into[side] or {}
			table.move(list, 1, #list, #into[side] + 1, into[side])
		end
	end
	-- (a Generated road or ramp just built less the parts that change nothing, counted: see Tidy)
	local function tidy(model: any, stats: any)
		local fewer = Tidy.model(model)
		if type(stats.total) == "number" then
			stats.total -= fewer
		end
		stats.tidied = (tonumber(stats.tidied) or 0) + fewer
	end
	-- What a road's bridge never looks for the ground on (see Bridges.build): the models this build replaces - its own
	-- road's, the target's, those taken into it (see Connect.plan) and the bridges of the roads it rebuilds (those roads
	-- standing where they'll stand again, seen as they are) - and the other roads and ramps it builds, not in the
	-- Workspace yet: their surfaces (others: { hp = path, reach = how far it reaches either side }), ground all the same.
	local gone: { any }? = nil
	local surfaces: { [string]: any } = {}
	local function bridgeGround(id: string): ({ any }, { any })
		if not gone then
			local list = {}
			for _, m in target.retired or {} do
				table.insert(list, m)
			end
			if target.model then
				table.insert(list, target.model)
			end
			for rid in roads do
				local m = recs[rid] and recs[rid].model
				local old = m and m:FindFirstChild("Bridge")
				if old then
					table.insert(list, old)
				end
			end
			-- (nor on what's laid along any of them, laid again after this)
			for _, m in AddOns.models() do
				table.insert(list, m)
			end
			gone = list
			local function add(rid: string)
				local c = ctxOf(rid)
				if c and c.hp and tonumber(c.W) then
					local walk = 0
					for _, side in { 1, -1 } do
						if c.sidewalk and c.sidewalk[side] then
							walk = math.max(walk, tonumber(c.sidewalkW) or 0)
						end
					end
					surfaces[rid] = { hp = c.hp, reach = c.W / 2 + walk + 0.5 }
				end
			end
			for rid in roads do
				add(rid)
			end
			for rid in legIds do
				add(rid)
			end
			for rid, plan in plans do
				if plan.pd and tonumber(plan.rampW) then
					local walk = if plan.walkLines and #plan.walkLines > 0
						then tonumber(plan.SR and plan.SR.SidewalkWidth) or DEFAULTS.SidewalkWidth
						else 0
					surfaces[rid] = { hp = pathHelper(plan.pd), reach = plan.rampW / 2 + walk + 0.5 }
				end
			end
		end
		local exclude = table.clone(gone :: { any })
		local own = recs[id] and recs[id].model
		if own then
			table.insert(exclude, own)
		end
		local others = {}
		for rid, o in surfaces do
			if rid ~= id then
				table.insert(others, o)
			end
		end
		return exclude, others
	end
	local joints = Joints.new(recs, ctxOf, joinsFor, bridgeGround)
	local function emitRoad(id)
		local rec = recs[id]
		local linked = rec.linked or {}
		local opts = {
			lineRanges = {}, barrierGaps = {}, shoulderGaps = {}, sidewalkGaps = {}, bikeRanges = {}, bikePast = {},
			platformGaps = {},
			linkStart = linked.start ~= nil, linkFinish = linked.finish ~= nil,
			followStart = rec.lead ~= nil and rec.lead.start ~= nil, followFinish = rec.lead ~= nil and rec.lead.finish ~= nil,
			-- (how its bridge and its tunnel end where they run on into those of the roads joined to it: see Joints)
			bridgeOn = function(e: string): string?
				return joints.bridge(id, e)
			end,
			tunnelOn = function(e: string): boolean
				return joints.tunnel(id, e)
			end,
		}
		if rec.culdesac then
			-- (no line round its middle)
			opts.lineRanges[-1] = { { -1e9, 1e9, "Gap" } }
		end
		-- the road it carries on into end to end there, as seen from this one (its right on this one's right), for meeting
		-- a wider one (see buildGenerated)
		for _, e in { "start", "finish" } do
			local other = if linked[e] and recs[linked[e]] then ctxOf(linked[e]) else nil
			local link = rec.links and rec.links[e]
			local half = if type(link) == "table" and link.id == linked[e] then link.half else nil
			local ownCtx = if rec.halves and rec.halves[e] then ctxOf(id) else nil
			if ownCtx then
				-- one-way roads carry its halves on there: center lines without a median between them part (or move) to
				-- meet their left edge lines, where those lie (with a median, those meet its lines instead: see below)
				local L, cs = ownCtx.layout, ownCtx.centers
				if #cs >= 1 and L.median <= 1e-3 then
					local function meets(side: number): number
						-- (the partner's edge line toward this road's middle, from the middle of its lanes, at least half a
						-- line's width out; this road's own line there without one)
						local pc = rec.halves[e][side] and ctxOf(rec.halves[e][side])
						for pe, l in (pc and pc.rec.links) or {} do
							if type(l) == "table" and l.id == id and l.at == e and l.half == side then
								local sp = if (pe == "start") == (e == "finish") then 1 else -1
								local _, Wh = Connect.halfSpan(L.center, ownCtx.W, side)
								return math.max(Wh / 2 - edgeLineAt(pc.layout, -sp * side), ownCtx.lw / 2)
							end
						end
						return if #cs >= 2 then (if side > 0 then cs[#cs] else -cs[1]) else 0
					end
					opts.merge = opts.merge or {}
					opts.merge[e] = {
						W = ownCtx.W, edge = { [1] = L.innerR, [-1] = L.innerL }, center = L.center, median = 0, laneW = L.laneW,
						centers = { -meets(-1), meets(1) }, perDir = ownCtx.perDir, twoWay = true, fixed = true,
						sidewalk = ownCtx.sidewalk, barrier = ownCtx.barrier, shoulder = ownCtx.shoulderParts, bike = ownCtx.bike,
						bikeOut = ownCtx.bikeOut, bikeBuffer = ownCtx.bikeBuffer, bikeTwoWay = ownCtx.bikeTwoWay,
						parking = ownCtx.parking, platform = ownCtx.platform,
					}
				end
			elseif other and half and other.twoWay and ctxOf(id) then
				-- this one-way road carries on half `half` of a two-way road there (from the middle of it, see
				-- Connect.halves): that half, as a one-way road seen from this one: its edge line on the outside, and on the
				-- side toward that road's middle its median's line (without one, its center line parts to meet this one's
				-- own edge line there, see above); its lanes theirs
				local own0, path = rec.points[if e == "start" then 1 else #rec.points], other.pd.path
				local function apart(q: any): number
					return Vector3.new(q.X - own0.X, 0, q.Z - own0.Z).Magnitude
				end
				local s = if (e == "start") == (apart(path[#path]) <= apart(path[1])) then 1 else -1
				local L = other.layout
				local c, inner = L.center, edgeLineAt(L, half)
				local mid = (c + half * other.W / 2) / 2
				local P = s * (half * inner - mid)
				-- (k: the side its edge line lies on, as seen from this one)
				local k = if P > 0 then 1 else -1
				local edge = { [k] = math.abs(P) }
				edge[-k] = if L.median > 1e-3
					then math.abs(s * (c + half * L.median - mid))
					else edgeLineAt(ctxOf(id).layout, -k)
				local function outer(t: any): any
					return { [k] = t[half] == true, [-k] = false }
				end
				local buffers = other.bikeBuffer or {}
				opts.merge = opts.merge or {}
				opts.merge[e] = {
					W = other.W / 2 - half * c, edge = edge, center = s * ((c + half * (L.median + inner)) / 2 - mid), median = 0,
					laneW = L.laneW, centers = {}, perDir = other.perDir, twoWay = false, fixed = true,
					sidewalk = outer(other.sidewalk), barrier = outer(other.barrier), shoulder = outer(other.shoulderParts),
					bike = outer(other.bike), bikeOut = outer(other.bikeOut or {}), bikeTwoWay = outer(other.bikeTwoWay or {}),
					bikeBuffer = { [k] = buffers[half] or 0, [-k] = 0 }, parking = outer(other.parking or {}),
					platform = other.platform,
				}
			elseif other then
				local own, path = rec.points[if e == "start" then 1 else #rec.points], other.pd.path
				local function apart(q: any): number
					return Vector3.new(q.X - own.X, 0, q.Z - own.Z).Magnitude
				end
				-- (running the same way: one's start on the other's finish)
				local s = if (e == "start") == (apart(path[#path]) <= apart(path[1])) then 1 else -1
				local L = other.layout
				opts.merge = opts.merge or {}
				opts.merge[e] = {
					W = other.W,
					-- (one just like it, running on the same way: the halves of a road split in two)
					alike = s == 1 and Connect.sameLook(rec.settings, other.rec.settings),
					edge = { [1] = edgeLineAt(L, s), [-1] = edgeLineAt(L, -s) },
					center = s * L.center,
					median = L.median,
					laneW = L.laneW,
					centers = (function(): { number }
						local list = {}
						for _, c in other.centers do
							table.insert(list, s * c)
						end
						table.sort(list)
						return list
					end)(),
					perDir = other.perDir,
					twoWay = other.twoWay,
					sidewalk = { [1] = other.sidewalk[s], [-1] = other.sidewalk[-s] },
					barrier = { [1] = other.barrier[s], [-1] = other.barrier[-s] },
					shoulder = { [1] = other.shoulderParts[s], [-1] = other.shoulderParts[-s] },
					bike = { [1] = other.bike[s], [-1] = other.bike[-s] },
					bikeOut = { [1] = (other.bikeOut or {})[s] == true, [-1] = (other.bikeOut or {})[-s] == true },
					bikeBuffer = { [1] = (other.bikeBuffer or {})[s] or 0, [-1] = (other.bikeBuffer or {})[-s] or 0 },
					bikeTwoWay = { [1] = (other.bikeTwoWay or {})[s] == true, [-1] = (other.bikeTwoWay or {})[-s] == true },
					parking = { [1] = (other.parking or {})[s] == true, [-1] = (other.parking or {})[-s] == true },
					platform = other.platform,
				}
			end
		end
		for _, plan in plans do
			local o = plan.openings[id]
			if o then
				addOpenings(opts.lineRanges, o.lineRanges)
				addOpenings(opts.barrierGaps, o.barrierGaps)
				addOpenings(opts.shoulderGaps, o.shoulderGaps)
				addOpenings(opts.sidewalkGaps, o.sidewalkGaps)
				addOpenings(opts.bikeRanges, o.bikeRanges or {})
				addOpenings(opts.bikePast, o.bikePast or {})
				addOpenings(opts.platformGaps, o.platformGaps or {})
			end
		end
		-- (the tracks crossing it on the level: all along it opens for their paving)
		local crossed: { any } = crossings.forRoad(id)
		if #crossed > 0 then
			Crossings.openings(ctxOf(id), crossed, opts)
		end
		-- (its tunnels, if it has any, found before it's built: its sidewalks open for their walkways, see Tunnels; a ramp's
		-- entry into a roundabout never has)
		local tunnelPlan: any = nil
		if (rec.settings.Style or DEFAULTS.Style) == "Generated" and not legIds[id] then
			tunnelPlan = Tunnels.plan(rec, ctxOf(id), opts, joinsFor(id), (bridgeGround(id)))
			if tunnelPlan then
				Tunnels.openSidewalks(rec, tunnelPlan, opts)
			end
		end
		-- (its driveways: each opens its sidewalk where it fits there, see Driveways)
		local driveways: any = nil
		if rec.driveways and #rec.driveways > 0 then
			opts.driveways, driveways = Driveways.placed(rec, ctxOf(id))
		end
		if opts.driveways and #opts.driveways > 0 then
			-- (what stands behind the sidewalk, in a car's way: the gear of a level crossing, a tunnel's walls, a bridge's trusses)
			opts.standing = Crossings.standing(ctxOf(id), crossed)
			local function stands(list: { any }, why: string)
				for _, r in list do
					for _, side in { 1, -1 } do
						table.insert(opts.standing[side], { r[1], r[2], why = why })
					end
				end
			end
			if tunnelPlan then
				stands(Tunnels.along(rec, tunnelPlan), "tunnel")
			end
			if not legIds[id] then
				stands(Bridges.beside(rec, ctxOf(id), opts, joinsFor(id), (bridgeGround(id))), "bridge")
			end
		end
		-- (what's placed along it, and the covers and drains it has all along: see Street)
		local placed: any
		opts.street, placed = Street.placed(rec, ctxOf(id))
		local model, stats = buildRoadModel(recs[id], ctxOf(id), opts, joinsFor(id))
		stats.driveways, stats.placed = driveways, placed
		-- (whether any curve of it is banked, for the panel to say so where none is)
		local laid = ctxOf(id)
		stats.banked = laid ~= nil and laid.pd ~= nil and laid.pd.leans == true
		if (rec.settings.Style or DEFAULTS.Style) == "Generated" then
			tidy(model, stats)
			-- (what a level crossing has besides the track's paving: its sidewalks over it, and what's asked for of its signs,
			-- lights, gates and markings)
			if #crossed > 0 then
				local made = Crossings.onRoad(model, ctxOf(id), crossed)
				local gear, failed = CrossingGear.build(model, ctxOf(id), crossed)
				made += gear
				stats.crossings, stats.noScript = #crossed, failed
				if type(stats.total) == "number" then
					stats.total += made
				end
				stats.describe = (stats.describe or "") .. (if made > 0 then string.format(", %d level crossing", made) else "")
			end
			-- (its bridge, if it has one: see Bridges; a ramp's entry into a roundabout never has)
			if not legIds[id] then
				local exclude, others = bridgeGround(id)
				local bridge, made, _, spans = Bridges.build(rec, ctxOf(id), opts, joinsFor(id), exclude, others)
				if bridge then
					-- (no wall under a banked road's raised side where it runs on a bridge: see BankFill)
					if spans and (stats.fill or 0) > 0 then
						local fewer = BankFill.clearFill(model, ctxOf(id).hp, spans)
						stats.fill -= fewer
						if type(stats.total) == "number" then
							stats.total -= fewer
						end
					end
					bridge.Parent = model
					stats.bridge = made
					if type(stats.total) == "number" then
						stats.total += made
					end
					stats.describe = (stats.describe or "") .. string.format(", %d bridge", made)
				end
			end
			if tunnelPlan then
				-- (what's in their way cleared once the build is done: see Tunnels.prepare)
				local tunnel, made, jobs = Tunnels.build(rec, ctxOf(id), tunnelPlan)
				if tunnel then
					tunnel.Parent = model
					stats.tunnel = made
					if type(stats.total) == "number" then
						stats.total += made
					end
					stats.describe = (stats.describe or "") .. string.format(", %d tunnel", made)
				end
				if #jobs > 0 then
					stats.tunnelJobs = jobs
				end
			end
		end
		return model, stats
	end
	-- a road with the circles of its cul-de-sacs inside it, each in a Model of its own (see CulDeSac), and the driveways round them
	local function emitWhole(id: string): (any, any)
		local model, stats = emitRoad(id)
		local met = {}
		for _, ap in (if circlesOf[id] then joinsFor(id).cuts else {}) do
			met[ap.major.rec.id] = true
		end
		local why = table.clone(noCircle[id] or {})
		local count = 0
		for _, c in circlesOf[id] or {} do
			if not met[c.rec.id] then
				why[c.index] = "short"
				continue
			end
			local circle, more = emitRoad(c.rec.id)
			circle.Name = Street.MODEL[c.kind]
			circle:SetAttribute(Street.ATTR, c.index)
			circle.Parent = model
			for k, v in more do
				if type(v) == "number" and type(stats[k]) == "number" then
					stats[k] += v
				end
			end
			for _, of in more.driveways or {} do
				stats.driveways = stats.driveways or {}
				table.insert(stats.driveways, of)
			end
			count += 1
		end
		for _, of in stats.placed or {} do
			if of.kind == CulDeSac.KIND then
				of.why = why[of.index]
				of.built = of.why == nil
			end
		end
		if count > 0 then
			stats.describe = (stats.describe or "") .. string.format(", %d cul-de-sac%s", count, if count == 1 then "" else "s")
		end
		return model, stats
	end
	-- a ramp with its entry into a roundabout (or a road it meets too steeply to peel off along) inside it (see
	-- Plan2.ringLeg)
	local function emitRampWithLeg(id: string): (any, any)
		local model, stats = emitRamp(plans[id])
		tidy(model, stats)
		local info = legs[id]
		if info then
			local legModel, legStats = emitRoad(info.leg.id)
			legModel.Name = if info.kind == "road" then "RoadEntry" else "RingEntry"
			legModel.Parent = model
			for k, v in legStats do
				if type(v) == "number" and type(stats[k]) == "number" then
					stats[k] += v
				end
			end
		end
		return model, stats
	end
	-- a railway track, its sleepers left out where roads cross it and its paving there in a Model of its own each, with its
	-- bridges and tunnels (see RailWorks), its switches (see Switches) and what stands beside it (see Trackside)
	local function emitTrack(id: string): (any, any)
		local T, list = crossings.trackOf(id), crossings.forTrack(id)
		if not T then
			error("A railway track needs at least 2 points.", 0)
		end
		local exclude, others = bridgeGround(id)
		if tracks[id].model then
			table.insert(exclude, tracks[id].model)
		end
		local platforms = StopSites.along(stations, T)
		local works = RailWorks.new(T, exclude, others, StopSites.openings(platforms, switches.openings(id)))
		local joins = switches.work(id)
		local model, stats = Rails.build(T, if #list > 0 then Crossings.covers(list, ctxOf) else nil, works.held, joins)
		stats.switches = if joins then joins.count else 0
		works.finish(model, stats)
		for _, c in list do
			local paving = Instance.new("Model")
			paving.Name = "LevelCrossing"
			Crossings.tag(paving, c)
			local made = Crossings.onTrack(paving, T, ctxOf(c.road), c)
			if made > 0 then
				paving.Parent = model
			end
			stats.crossing += made
			stats.total += made
		end
		stats.crossings = #list
		Trackside.build(model, stats, id, T, {
			recs = recs, tracks = tracks, ctxOf = ctxOf, switches = switches, works = works, exclude = exclude, platforms = platforms,
		})
		stats.describe = string.format("%d rail, %d sleeper, %d track bed", stats.rail, stats.sleeper, stats.bed)
			.. (if stats.crossing > 0 then string.format(", %d level crossing", stats.crossing) else "")
			.. (if stats.bridge then string.format(", %d bridge", stats.bridge) else "")
			.. (if stats.tunnel then string.format(", %d tunnel", stats.tunnel) else "")
			.. (if (stats.wires or 0) > 0 then string.format(", %d overhead wire", stats.wires) else "")
			.. (if (stats.signals or 0) > 0 then string.format(", %d signal", stats.signals) else "")
			.. (if (stats.buffers or 0) > 0 then string.format(", %d buffer stop", stats.buffers) else "")
		return model, stats
	end
	if target.track then
		if not pass or pass.own then
			local model, stats = emitTrack(target.id)
			table.insert(all, { rec = target, model = model, stats = stats })
		end
	elseif not target.ramp then
		local model, stats = emitWhole(target.id)
		table.insert(all, { rec = recs[target.id], model = model, stats = stats })
	else
		local model, stats = emitRampWithLeg(target.id)
		table.insert(all, { rec = target, model = model, stats = stats })
	end
	for id in roads do
		if id ~= target.id and not legIds[id] then
			breathe()
			local model, stats = emitWhole(id)
			table.insert(all, { rec = recs[id], model = model, stats = stats })
		end
	end
	for id in ramps do
		if id ~= target.id and plans[id] then
			breathe()
			local model, stats = emitRampWithLeg(id)
			table.insert(all, { rec = recs[id], model = model, stats = stats })
		end
	end
	for id in railways do
		if not (pass and pass.done[id]) then
			breathe()
			local model, stats = emitTrack(id)
			table.insert(all, { rec = tracks[id], model = model, stats = stats })
			if pass then
				pass.done[id] = true
			end
		end
	end
	-- (the entries stand among the roads no longer)
	for legId in legIds do
		recs[legId] = nil
	end
	for _, b in all do
		-- (the tracks a road crosses, and the roads a track does, so either one built again or moved builds the others too)
		local own = b.rec
		local list: { any } = if own.track then crossings.forTrack(own.id) elseif own.ramp then {} else crossings.forRoad(own.id)
		local seen, crosses = {}, {}
		for _, c in list do
			local other = if own.track then c.road else c.track
			if not seen[other] then
				seen[other] = true
				table.insert(crosses, other)
			end
			b.steep = b.steep or c.steep
		end
		table.sort(crosses)
		own.crosses = if #crosses > 0 then crosses else nil
		if own.track then
			own.crossings = Crossings.kept(own, list)
			own.links = switches.kept(own.id)
		end
		b.missed = Crossings.explain(crossings, own.id)
		-- remember who a road meets, so rebuilding it later rebuilds them too even after it has moved away
		if not b.rec.ramp and not b.rec.track then
			-- (and how its intersections were laid out, for the panel: see its turnConflicts)
			b.joins = joinsFor(b.rec.id)
			-- (a cul-de-sac's circle, as the road it's at the end of; those its own meet, as met by it)
			local ids, seen = {}, { [b.rec.id] = true }
			local function meets(joins: any)
				for other in joins.partners do
					local id = circleOf[other] or other
					if not seen[id] and (circleOf[other] or not legIds[other]) then
						seen[id] = true
						table.insert(ids, id)
					end
				end
			end
			meets(b.joins)
			for _, c in circlesOf[b.rec.id] or {} do
				meets(joinsFor(c.rec.id))
			end
			table.sort(ids)
			b.rec.joins = ids
			-- (and its turn lanes as they now lie: see Plan2.settleTurns)
			Plan2.settleTurns(b.rec)
			-- (and how high its deck is, a template road's: its template may be changed since, or gone)
			b.rec.deck = Connect.deckOf(b.rec.settings)
		end
		writeRoad(b.model, b.rec)
	end
	-- The roads the target (a road) crosses or ends on with no intersection there, as roadJunctions would find one were
	-- Auto Intersections on for both: they overlap (it's off for one of them, or one can't make them: a Generated road
	-- with texture markings). Counted, for the panel to say so.
	local overlaps = 0
	if not target.ramp and not target.track then
		local function box(rec: any): (number, number, number, number)
			local pad = TemplateRoad.reach(rec.settings) + (tonumber(rec.settings.JoinDistance) or 4) + 4
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for _, p in rec.points do
				x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
			end
			return x0 - pad, z0 - pad, x1 + pad, z1 + pad
		end
		-- (its layout as one taking part in intersections, whether it does or not)
		local function shape(rec: any): any
			local c = ctxOf(rec.id)
			if not c and #rec.points >= 2 then
				c = withSettings(rec.settings, function(): any
					if S.Style ~= "Generated" then
						return nil
					end
					local halfW = S.Width / 2
					local ok, pd = pcall(computePath, rec.points, halfW * math.tan(math.rad(S.MiterLimit) / 2), halfW, nil, rec.lead)
					return if ok then { rec = rec, pd = pd, hp = pathHelper(pd), W = S.Width, reach = S.JoinDistance } else nil
				end)
			end
			return if c then setmetatable({ join = true }, { __index = c }) else nil
		end
		local own, mine = ctxOf(target.id), nil
		local ax0, az0, ax1, az1 = box(target)
		local linked = target.linked or {}
		for id, rec in recs do
			if id ~= target.id and not rec.ramp and #rec.points >= 2 and linked.start ~= id and linked.finish ~= id
				and not (rec.linked and (rec.linked.start == target.id or rec.linked.finish == target.id))
			then
				local bx0, bz0, bx1, bz1 = box(rec)
				local real = if bx1 >= ax0 and ax1 >= bx0 and bz1 >= az0 and az1 >= bz0 then ctxOf(id) else false
				if real ~= false and not (own and own.join and real and real.join) then
					mine = mine or shape(target)
					local other = shape(rec)
					if mine and other and #roadJunctions(mine, other) > 0 then
						overlaps += 1
					end
				end
			end
		end
	end
	return all, overlaps
end

-- (Drive On: Left, see Mirror: the mirror images of a record's points, the halves of two-way roads it carries on (1:
-- its right, -1: its left), its turn lanes (where each lay and the way its traffic heads; left and right turns
-- swapped), the way it leaves or arrives at its ends and the heights run on past them (see resolveLinks), and the
-- one-way roads carrying its halves on; each a copy, mirrored back the same way)
local function mirrorPoints(points: { any }): { any }
	local out = table.create(#points)
	for i, p in points do
		out[i] = Mirror.point(p)
	end
	return out
end
local function mirrorLinks(links: any): any
	if type(links) ~= "table" then
		return links
	end
	local out = {}
	for e, link in links do
		if type(link) == "table" and (link.half == 1 or link.half == -1) then
			link = table.clone(link)
			link.half = -link.half
		end
		out[e] = link
	end
	return out
end
local function mirrorTurns(turns: any): any
	if type(turns) ~= "table" then
		return turns
	end
	local out = {}
	for key, t in turns do
		if type(t) == "table" then
			local c = table.clone(t)
			if type(t.at) == "table" and type(t.at[1]) == "number" then
				c.at = { -t.at[1], t.at[2], t.at[3] }
			end
			if type(t.way) == "table" and type(t.way[1]) == "number" then
				c.way = { -t.way[1], t.way[2] }
			end
			c.left, c.right = t.right, t.left
			t = c
		end
		out[key] = t
	end
	return out
end
local function mirrorLead(lead: any): any
	if type(lead) ~= "table" then
		return lead
	end
	local out = table.clone(lead)
	for _, e in { "start", "finish" } do
		if typeof(lead[e]) == "Vector3" then
			out[e] = Mirror.point(lead[e])
		end
	end
	if type(lead.beyond) == "table" then
		out.beyond = {}
		for e, v in lead.beyond do
			out.beyond[e] = if typeof(v) == "Vector3" then Mirror.point(v) else v
		end
	end
	return out
end
local function mirrorHalves(halves: any): any
	if type(halves) ~= "table" then
		return halves
	end
	local out = {}
	for e, ids in halves do
		out[e] = { [1] = ids[-1], [-1] = ids[1] }
	end
	return out
end

local function mirrorCrossings(list: any): any
	if type(list) ~= "table" then
		return list
	end
	local out = {}
	for i, own in list do
		if type(own) == "table" and type(own.at) == "table" and type(own.at[1]) == "number" then
			own = table.clone(own)
			own.at = { -own.at[1], own.at[2], own.at[3] }
		end
		out[i] = own
	end
	return out
end

-- (a road's driveways, or what's placed along it: see Driveways, Street)
local function mirrorDriveways(list: any): any
	if type(list) ~= "table" then
		return list
	end
	local out = {}
	for i, d in list do
		if type(d) == "table" and type(d.a) == "table" and type(d.b) == "table" and type(d.out) == "table" then
			d = table.clone(d)
			d.a, d.b, d.out = { -d.a[1], d.a[2], d.a[3] }, { -d.b[1], d.b[2], d.b[3] }, { -d.out[1], d.out[2] }
		end
		out[i] = d
	end
	return out
end

-- (what a road split in two keeps of that one: see RoadSplit)
local function mirrorPart(part: any): any
	if type(part) ~= "table" then
		return part
	end
	local out = table.clone(part)
	out.of, out.lead = mirrorPoints(part.of), mirrorLead(part.lead)
	return out
end

-- Whether a ring's points run clockwise seen from above (its traffic goes round counterclockwise: see Ring.points).
local function clockwise(points: { any }): boolean
	local sum = 0
	for i, p in points do
		local q = points[i % #points + 1]
		sum += p.X * q.Z - q.X * p.Z
	end
	return sum > 0
end

-- Builds as buildCore does, with traffic keeping to the target's side (its Drive On). Keeping left, the network is
-- built as the mirror image of one keeping right (see Mirror): every record mirrored (its settings' sides swapped,
-- but a roundabout's, whose right is its outer edge either way) and built, then the models built mirrored back and the
-- records too (as the build left them: moved, joined, their turn lanes settled), their data written again. Either
-- way, a roundabout runs round the way its traffic goes (turned round where it was built for the other side), and every
-- road rebuilt keeps to the target's side from now on, a network keeping to one. Returns as buildCore does, and how
-- many roads rebuilt were built for the other side. (side, pass: for one side's roads, see below)
local function buildFacing(side: string, target: any, recs: any, tracks: any, pass: any?): (any, number, number)
	local left = side == "Left"
	local list, seen, settings = {}, {}, {}
	local function add(rec: any)
		if rec and not seen[rec] then
			seen[rec] = true
			table.insert(list, rec)
		end
	end
	add(target)
	add(recs[target.id])
	for _, rec in recs do
		add(rec)
	end
	for _, rec in tracks do
		add(rec)
	end
	for _, rec in list do
		settings[rec] = rec.settings
		if left then
			rec.points = mirrorPoints(rec.points)
			rec.links = mirrorLinks(rec.links)
			rec.turns = mirrorTurns(rec.turns)
			rec.crossings = mirrorCrossings(rec.crossings)
			rec.driveways, rec.street = mirrorDriveways(rec.driveways), mirrorDriveways(rec.street)
			rec.part = mirrorPart(rec.part)
			if not rec.roundabout and not rec.track then
				rec.settings = Mirror.swapped(rec.settings)
			end
		end
		if rec.roundabout and #rec.points >= 3 and clockwise(rec.points) then
			rec.points = table.clone(rec.points)
			for i = 1, #rec.points // 2 do
				local j = #rec.points + 1 - i
				rec.points[i], rec.points[j] = rec.points[j], rec.points[i]
			end
		end
	end
	local ok, all, overlaps = pcall(Mirror.building, left, buildCore, target, recs, tracks, pass)
	for _, rec in list do
		rec.settings = settings[rec]
		if left then
			rec.points = mirrorPoints(rec.points)
			rec.links = mirrorLinks(rec.links)
			rec.turns = mirrorTurns(rec.turns)
			rec.crossings = mirrorCrossings(rec.crossings)
			rec.driveways, rec.street = mirrorDriveways(rec.driveways), mirrorDriveways(rec.street)
			rec.part = mirrorPart(rec.part)
			rec.lead = mirrorLead(rec.lead)
			if rec.lead then
				rec.lead.part = rec.part
			end
			rec.halves = mirrorHalves(rec.halves)
		end
	end
	if not ok then
		error(all, 0)
	end
	local converted = 0
	for _, b in all do
		if left then
			Mirror.tree(b.model)
		end
		-- (a track is alike either way)
		local was = if b.rec.track then side elseif Mirror.left(b.rec.settings) then "Left" else "Right"
		if was ~= side then
			b.rec.settings = table.clone(b.rec.settings)
			b.rec.settings.DriveOn = side
			converted += 1
		end
		if left or was ~= side then
			writeRoad(b.model, b.rec)
		end
	end
	return all, overlaps, converted
end

-- Builds target among the stored roads recs and railway tracks (optional: those in the place), as buildCore does, for the
-- side its traffic keeps to (see buildFacing). A railway track is alike either way: the roads it crosses are built each
-- for the side its own traffic keeps to, one side's after the other's.
local function buildNetwork(target: any, recs: any, tracks: any?): (any, number, number)
	local railways: any = tracks or storedTracks()
	if not target.track then
		return buildFacing(if Mirror.left(target.settings) then "Left" else "Right", target, recs, railways)
	end
	local before = railways[target.id]
	local moving, again = Switches.settle(target, railways)
	local pass: any = { own = true, crossed = table.clone((before and before.crosses) or {}), done = {}, moving = moving, again = again }
	local laid = { target }
	for _, id in moving do
		local rec = railways[id]
		table.insert(laid, rec)
		for _, road in rec.crosses or {} do
			table.insert(pass.crossed, road)
		end
	end
	local sides = { Left = false, Right = false }
	for id, rec in recs do
		local met = not rec.ramp and table.find(pass.crossed, id) ~= nil
		for _, track in if met or rec.ramp then {} else laid do
			met = met or Crossings.near(rec, track)
		end
		if met then
			sides[if Mirror.left(rec.settings) then "Left" else "Right"] = true
		end
	end
	local all = {}
	for _, side in { "Right", "Left" } do
		if sides[side] or (side == "Right" and not sides.Left) then
			function pass.wants(rec: any): boolean
				return Mirror.left(rec.settings) == (side == "Left")
			end
			local built = buildFacing(side, target, recs, railways, pass)
			table.move(built, 1, #built, #all + 1, all)
			pass.own = false
		end
	end
	return all, 0, 0
end

return {
	breathe = breathe,
	buildNetwork = buildNetwork,
}
