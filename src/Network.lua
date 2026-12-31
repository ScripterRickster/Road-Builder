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
local JoinHeights = require(script.Parent.JoinHeights)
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
local Furniture = require(script.Parent.Furniture)
local Street = require(script.Parent.Street)
local CrossingGear = require(script.Parent.CrossingGear)
local Stands = require(script.Parent.Stands)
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

-- (the settings that say how much room a road or a track takes up, and what carries it)
local SPACE = {
	"Width", "LeftSidewalk", "RightSidewalk", "SidewalkWidth", "Platform", "PlatformOverhang", "PlatformDepth", "Thickness", "HeightOffset",
	"AutoBridges", "BridgeWhole", "BridgeType", "DeckDepth", "TrussPosition", "TrussHeight", "CantileverHeight", "TrackCount", "TrackSpacing",
	"TrackGauge", "TrackBed", "TrackBedDepth", "TrackDeckWalks", "Smooth",
}

-- How far over its path road c's surface lies at q, by how far that is out to its right and how far along it: where it's banked, or bends on a
-- slope (a surface's `off`: see Stands).
local function overPath(c: any): (any, number, number) -> number
	local hp = c.hp
	-- (where it may: { from, to } along it; anywhere else it's level right across)
	local rough: { { number } } = {}
	for i, sg in hp.segs do
		if sg.k0 or math.abs(sg.d.Y) > 1e-6 then
			local last = rough[#rough]
			if last and last[2] >= hp.cum[i] then
				last[2] = hp.cum[i + 1]
			else
				table.insert(rough, { hp.cum[i], hp.cum[i + 1] })
			end
		end
	end
	return function(q: any, out: number, s: number): number
		local room = 2 * math.abs(out) + 8
		for _, r in rough do
			if hp.closed then
				return surfaceHeight(c, q) - q.Y
			elseif s + room > r[1] and s - room < r[2] then
				return surfaceHeight(c, q, (hp.at(s - room)), (hp.at(s + room))) - q.Y
			end
		end
		local sg = hp.segs[(hp.at(s))]
		return if sg.quad then 0 else sg.raise or 0
	end
end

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
-- Switches.settle); pass.was: that track, as it was. pass.others: where to put the roads that make way for it and keep to the other side of
-- traffic, by id; pass.only: those alone are built, target built already (see buildNetwork). Returns { { rec, model, stats, madeWay
-- (built again for what stood in the way alone) } } for each new model (target first), not yet parented. (As traffic keeps right: see
-- buildNetwork.)
local function buildCore(target: any, recs: any, tracks: any, pass: any?): (any, number)
	-- (each template analyzed once for all of it)
	if not TemplateRoad.kept then
		return TemplateRoad.batch(buildCore, target, recs, tracks, pass)
	end
	local before = recs[target.id]
	local only: { [string]: boolean }? = pass and pass.only
	-- (a whole set of them, the target too: see buildSeveral)
	local several: any = pass and pass.several
	-- how each road is laid out before (see Connect.key; worked out on copies, leaving the records as they are), to tell
	-- which change with the target: those it carries on from (their heights run on into it), those carrying on from it,
	-- and so on
	local laidOut = {}
	if not target.track and not only then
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
	-- (and where roads come up or down to the height of those they stop at)
	local heights = JoinHeights.new(recs, crossings)
	-- (a road's context where it meets others: a Generated road's, banked where its curves are, and risen to the tracks
	-- crossing it and to the roads it stops at, or a template road's)
	local function ctxOf(id)
		if contexts[id] == nil then
			local rec = recs[id]
			if rec and not rec.ramp then
				contexts[id] = heights.lay(id, levelsOf(id), crossings) or false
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
	-- (those of them that lie somewhere new, or may)
	local placed: { [string]: boolean } = { [target.id] = true }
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
	if only then
		for id in only do
			roads[id] = true
		end
		-- (and what any of a whole set meets, or carries on from: roads that were there before)
		for id in if several then only else {} do
			several.next()
			for other in joinsFor(id).partners do
				roads[other] = true
			end
			for _, other in recs[id].linked or {} do
				roads[other] = if recs[other] then true else nil
			end
		end
		for id in (several and several.ramps) or {} do
			ramps[id] = true
			for _, which in { "start", "finish" } do
				local other = recs[id].ramp[which]
				if other and rampCtx(other) then
					roads[other] = true
				end
			end
		end
	elseif target.track then
		-- the roads it crosses, now or before, and those the tracks moving with it do
		local wants: any = pass and pass.wants
		local met = {}
		for _, c in crossings.forTrack(target.id) do
			met[c.road] = true
		end
		for _, id in (pass and pass.moving) or {} do
			placed[id] = true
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
			placed[id] = true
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
	-- (a road that takes no part in intersections lies there all the same: one with texture markings as it would with part markings; one of
	-- a template with no deck to be found along its path, as far out as that reaches)
	local function plain(rec: any): any
		if #rec.points < 2 then
			return nil
		end
		local as = table.clone(rec)
		as.settings = table.clone(rec.settings)
		as.settings.MarkingStyle = "Parts"
		local ok, c = pcall(roadContext, as)
		if ok and c then
			return c
		end
		return withSettings(rec.settings, function(): any
			local halfW = TemplateRoad.reach(rec.settings)
			local okPath, pd = pcall(computePath, rec.points, halfW * math.tan(math.rad(S.MiterLimit) / 2), halfW, nil, rec.lead)
			return if okPath then { hp = pathHelper(pd), W = 2 * halfW } else nil
		end)
	end
	-- (whether a road, as it is or was, has turn lanes or a slip lane anywhere)
	local function turnLanes(rec: any): boolean
		for _, t in if type(rec.turns) == "table" then rec.turns else {} do
			if type(t) == "table" and (t.slip == true or (tonumber(t.left) or 0) + (tonumber(t.right) or 0) > 0) then
				return true
			end
		end
		return false
	end
	-- (ramp `id` laid out; nil: one that can't be any more, no business of this build's)
	local rampPlans: { [string]: any } = {}
	local function planOf(id: string): any
		if rampPlans[id] == nil then
			local ok, found = pcall(rampPlan, recs[id], rampCtx)
			rampPlans[id] = if ok and found then found else false
		end
		return rampPlans[id] or nil
	end
	-- How much further out than its own edges road `id` (rec, its context c) reaches, s along it: the edge girders of a bridge that carries
	-- it (see Bridges.past), where it widens to meet a wider road it carries on into, for turn lanes added at its junctions, and beside it a
	-- ramp's lanes, where those join it or leave (see RampGeometry's rampRegion). Returns
	-- more(s, sure) (that, to its right and to its left; sure: no more than it does for certain; nil: never any further), the most of it, and
	-- whether the road itself gets wider anywhere.
	local function widening(id: string, rec: any, c: any): (any, number, boolean)
		local set, hp = rec.settings, c.hp
		local function num(key: string): number
			return tonumber(set[key]) or DEFAULTS[key]
		end
		local past: any = if rec.roundabout then nil else Bridges.past(set)
		local most, girders = 0, if past then math.max(past[1], past[-1]) else 0
		-- ({ from, to (all that much wider), taper (narrowing past either), right, left; near, far (where it is for certain: from the junction or
		-- the end it's at, and as far as that; narrowing past far), away (which way that is along the road) })
		local spots: { any } = {}
		local function spot(a: number, b: number, taper: number, right: number, left: number, near: number, far: number, away: number)
			if math.max(right, left) > 0.05 then
				table.insert(spots, { math.min(a, b), math.max(a, b), math.max(taper, 1), right, left, near, far, away })
				most = math.max(most, right, left)
			end
		end
		for e, partner in if hp.closed then {} else rec.linked or {} do
			local link = rec.links and rec.links[e]
			local other = if recs[partner] and not (type(link) == "table" and link.half) then ctxOf(partner) else nil
			local wide = if other and tonumber(other.W) then (other.W - c.W) / 2 else 0
			local at = if e == "start" then 0 else hp.total
			spot(at, at, math.min(num("MergeTaper") * wide, hp.total / 2), wide, wide, at, at, if e == "start" then 1 else -1)
		end
		local added = turnLanes(rec)
		for _, ap in if added then joinsFor(id).cuts else {} do
			if ap.bay then
				local need = math.max(tonumber(ap.room) or 0, if ap.bayFollow then tonumber(ap.bayNeed) or 0 else 0)
				local taper = tonumber(ap.taper) or 0
				local full = math.max(need - taper, 0)
				spot(ap.cut, ap.cut - ap.dirIn * full, taper, ap.bay[ap.dirIn] or 0, ap.bay[-ap.dirIn] or 0,
					ap.cut, ap.cut - ap.dirIn * math.max(full - 3, 0), -ap.dirIn)
			end
		end
		for _, ap in if added then joinsFor(id).mouths else {} do
			local mid = ap.sJ + (tonumber(ap.major.off) or 0)
			for dir, bay in ap.j.majorBay or {} do
				local w = math.max(bay.w[1] or 0, bay.w[-1] or 0)
				local run = ap.minor.W / 2 / math.max(ap.sinA, 0.3) + (if ap.minor.corner then ap.minor.corner.radius else 0) + Street.walkDepth(set) + num("StopLineGap") + num("StopLineWidth")
					+ (tonumber(bay.length) or 0) + 6
				local full = bay.back + (tonumber(bay.length) or 0)
				spot(mid, mid - dir * math.max(run, full + 4), (tonumber(bay.ratio) or 0) * w, bay.w[1] or 0, bay.w[-1] or 0,
					bay.mid - dir * ap.minor.W / 2, bay.mid - dir * full, -dir)
			end
		end
		local lanes: { any } = {}
		for other, ramp in recs do
			local plan = if ramp.ramp and (ramp.ramp.start == id or ramp.ramp.finish == id) then planOf(other) else nil
			for _, e in if plan then plan.ends else {} do
				if e.rg and e.ctx.rec.id == id then
					table.insert(lanes, e.rg)
					most = math.max(most, e.rg.outer(e.rg.Lr))
				end
			end
		end
		if not past and #spots == 0 and #lanes == 0 then
			return nil, 0, false
		end
		return function(s: number, sure: boolean?): (number, number)
			local right, left = 0, 0
			for _, one in spots do
				for _, lap in if hp.closed then { -hp.total, 0, hp.total } else { 0 } do
					local share
					if sure then
						local past = (s + lap - one[7]) * one[8]
						share = if (s + lap - one[6]) * one[8] < 0 then 0 else math.min(1 - past / one[3], 1)
					else
						-- (a few studs on: how a junction's marks slant can move it that much)
						share = math.min(1 - (math.max(one[1] - s - lap, s + lap - one[2], 0) - 3) / one[3], 1)
					end
					right, left = math.max(right, one[4] * share), math.max(left, one[5] * share)
				end
			end
			for _, rg in lanes do
				for _, lap in if hp.closed then { -hp.total, 0, hp.total } else { 0 } do
					local w, on = rg.wAt(s + lap), if sure then 0 else 3
					local out = if w > -on and w < rg.Lr + on then rg.outer(math.clamp(w + on, 0, rg.Lr)) else 0
					right, left = math.max(right, if rg.side > 0 then out else 0), math.max(left, if rg.side > 0 then 0 else out)
				end
			end
			if past and Bridges.runs(rec, hp, s) then
				right, left = right + past[1], left + past[-1]
			end
			return right, left
		end, most + girders, #spots > 0 or #lanes > 0
	end
	-- The rounded corners of road `id`'s intersections (a surface's `corners`: see Stands), its slip lanes' too.
	local function cornersOf(id: string, c: any): { any }
		local list, joins = {}, joinsFor(id)
		for _, ways in { joins.cuts, joins.mouths } do
			for _, ap in ways do
				local m, J = ap.minor, ap.major
				local at = if ways == joins.cuts then ap.cut else ap.sJ + (tonumber(J.off) or 0)
				for _, corner in ap.corners or {} do
					if corner.arc and #corner.arc >= 2 then
						local grow = 0
						for _, one in { { m, corner.mSide * ap.dirIn }, { J, ap.side } } do
							if one[1].sidewalk and one[1].sidewalk[one[2]] then
								grow = math.max(grow, tonumber(one[1].sidewalkW) or 0)
							end
						end
						local pts = { corner.x }
						table.move(corner.arc, 1, #corner.arc, 2, pts)
						table.insert(list, { pts = pts, grow = grow, y = c.hp.point(at).Y, s = at })
					end
				end
			end
		end
		return list
	end
	-- What road, ramp or track `id` takes up (see Stands), and deck: what carries it, over whatever is under it. Nil where it has no path.
	-- (Its corners only where it's built here: the rest stand in the place, to be found by looking down on them.)
	local surfaces: { [string]: any } = {}
	local function surfaceOf(id: string): any
		if surfaces[id] == nil then
			local rec, U = recs[id], nil
			if tracks[id] then
				local T = crossings.trackOf(id)
				U = if T then RailWorks.surface(T) else nil
			elseif rec and rec.ramp then
				local plan = planOf(id)
				if plan and plan.pd and tonumber(plan.rampW) then
					local set = plan.SR or rec.settings
					local half = plan.rampW / 2
						+ (if plan.walkLines and #plan.walkLines > 0 then tonumber(set.SidewalkWidth) or DEFAULTS.SidewalkWidth else 0)
					U = { hp = pathHelper(plan.pd), lo = -half, hi = half, under = (tonumber(set.Thickness) or DEFAULTS.Thickness) }
				end
			elseif rec then
				local c = ctxOf(id) or plain(rec)
				if c and c.hp and tonumber(c.W) then
					local set = rec.settings
					local walk, past, depth = tonumber(c.sidewalkW) or 0, 0, 0
					if set.Platform == true then
						past = math.max(tonumber(set.PlatformOverhang) or DEFAULTS.PlatformOverhang, 0)
						depth = math.max(tonumber(set.PlatformDepth) or DEFAULTS.PlatformDepth, 0.05)
					end
					local lo = -c.W / 2 - past - (if c.sidewalk and c.sidewalk[-1] then walk else 0)
					local hi = c.W / 2 + past + (if c.sidewalk and c.sidewalk[1] then walk else 0)
					local thick = (tonumber(set.Thickness) or DEFAULTS.Thickness) + depth
					local more, most, wider = widening(id, rec, c)
					local bridges = not rec.roundabout and Bridges.depth(set) > 0
					local gear: { any }? = nil
					U = {
						hp = c.hp, lo = lo, hi = hi, under = thick + (if rec.roundabout then 0 else Bridges.depth(set)),
						cap = if rec.roundabout then 0 else Bridges.cap(set),
						at = function(out: number, s: number): number
							return thick + (if rec.roundabout or not Bridges.runs(rec, c.hp, s) then 0 else Bridges.depth(set, out, lo, hi))
						end,
						off = if c.pd then overPath(c) else nil,
						more = more, most = most, wider = wider, corners = if roads[id] then cornersOf(id, c) else nil,
						runs = function(s: number): boolean
							return bridges and Bridges.runs(rec, c.hp, s)
						end,
						gear = function(): { any }
							if not gear then
								local crossed = crossings.forRoad(id)
								gear = if #crossed > 0 then CrossingGear.stands(ctxOf(id), crossed) else {}
							end
							return gear :: { any }
						end,
					}
				end
			end
			if U then
				U.deck = U.deck or U
			end
			surfaces[id] = U or false
		end
		return surfaces[id] or nil
	end
	-- What stands by road or track rec (see Stands), as it was last built.
	local older: { [any]: { any } } = {}
	local function standsOf(rec: any): { any }
		if rec.stands then
			return rec.stands
		end
		if not older[rec] then
			local found = Stands.found(rec.model)
			older[rec] = if Mirror.active then Stands.mirrored(found) else found
		end
		return older[rec]
	end
	-- What stands by, or under, a road or track right where this build puts one makes way for it - masts, signals, a bridge's piers -
	-- and so do masts and signals under one put over them too low, and wires hung from one that's over them no more: whatever they belong to
	-- is built again too, as it is.
	local madeWay: { [string]: boolean } = {}
	if not only then
		local fresh = {}
		for id in placed do
			table.insert(fresh, id)
			for _, c in circlesOf[id] or {} do
				table.insert(fresh, c.rec.id)
			end
		end
		for id in ramps do
			if not placed[id] then
				table.insert(fresh, id)
			end
		end
		-- (and what one of them carries on into, or did, or a ramp joins: that's wider there, to meet a wider road, or for the ramp's lanes)
		local function wider(ids: any)
			for _, id in ids or {} do
				if roads[id] and not table.find(fresh, id) then
					table.insert(fresh, id)
				end
			end
		end
		for id in placed do
			wider(recs[id] and recs[id].linked)
		end
		wider(before and before.linked)
		for id in ramps do
			wider({ recs[id].ramp.start or nil, recs[id].ramp.finish or nil })
		end
		table.sort(fresh)
		-- (one built again just where it was, as wide all along and as thick: whatever's under it has seen to that)
		local was: any = if target.track then pass and pass.was else before
		local as = was and not was.moved and #was.points == #target.points and not target.ramp
		if as and not target.track then
			local U = surfaceOf(target.id)
			as = not (U and U.wider) and not turnLanes(was)
		end
		for i, q in (if as then was.points else {}) do
			as = as and (q - target.points[i]).Magnitude < 0.01
		end
		for _, k in if as then SPACE else {} do
			as = as and was.settings[k] == target.settings[k]
		end
		-- (and its ramps with it, where nothing else goes along)
		local alone = as
		for id in placed do
			alone = alone and id == target.id
		end
		local moved: { string }, isNew = {}, {}
		for _, id in fresh do
			if not (alone or (as and (id == target.id or circleOf[id] == target.id))) then
				table.insert(moved, id)
				isNew[id] = true
			end
		end
		-- (whether surface U may come anywhere near a track through `points`, however it bends between them)
		local function near(points: { any }, U: any): boolean
			local lo, hi, leg = points[1], points[1], 0
			for i, q in points do
				lo, hi = lo:Min(q), hi:Max(q)
				leg = math.max(leg, if i > 1 then (q - points[i - 1]).Magnitude else 0)
			end
			return lo ~= nil and Stands.near(U, lo, hi, 40 + leg / 2)
		end
		local gone: any = target.took or {}
		local wants: any = pass and pass.wants
		-- (and the signs and gates of its level crossings, a bridge's piers)
		local gear = {}
		for id in roads do
			local U = surfaceOf(id)
			for _, g in if U and U.gear then U.gear() else {} do
				table.insert(gear, g)
			end
		end
		for _, list in { recs, tracks } do
			for id, rec in list do
				if placed[id] or roads[id] or legIds[id] or rec.ramp or (wants and not rec.track and not wants(rec)) then
					continue
				end
				for _, st in standsOf(rec) do
					for _, other in fresh do
						local U = surfaceOf(other)
						if U and (Stands.inWay(st, U) or (U.deck ~= U and Stands.inWay(st, U.deck))) then
							madeWay[id] = true
							break
						end
					end
					for _, g in if Bridges.depth(rec.settings) > 0 then gear else {} do
						madeWay[id] = madeWay[id] or Stands.touch(st, g) or nil
					end
					if madeWay[id] then
						break
					end
				end
				local wired = rec.track and rec.settings.OverheadWires == true
				for _, by in if wired then rec.held or {} else {} do
					if isNew[by] or gone[by] or not (recs[by] or tracks[by]) then
						madeWay[id] = true
					end
				end
				local over = if rec.stands then moved else fresh
				for _, other in if wired and not madeWay[id] then over else {} do
					local U = surfaceOf(other)
					local T = if U and near(rec.points, U.deck) then crossings.trackOf(id) else nil
					if T and Trackside.low(T, U.deck) then
						madeWay[id] = true
						break
					end
				end
				if madeWay[id] and not rec.track then
					if pass and pass.others and Mirror.left(rec.settings) ~= Mirror.active then
						pass.others[id], madeWay[id] = true, nil
					else
						roads[id] = true
					end
				end
			end
		end
	end
	-- (a ramp with an entry into a roundabout (or a road) rebuilds with that ring, the ring with it: it opens for the entry;
	-- and a roundabout rebuilding with Lane Use or Fish-Hook Entry Arrows, every road joined to it too: their arrows show
	-- the exits round it (see Ring.exits), which a road coming, going or changing there changes. Until neither adds more.)
	local spreading = true
	local risen: { [string]: boolean } = {}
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
		-- (one that comes up or down to the roads it stops at otherwise than it was built: what meets it where it lies higher or lower for that,
		-- see JoinHeights)
		for id in if only then {} else table.clone(roads) do
			if not risen[id] and recs[id] and not recs[id].ramp then
				risen[id] = true
				local was = if id == target.id then before else recs[id]
				local change = heights.changed(id, was and was.lifts)
				for _, ap in if change then joinsFor(id).mouths else {} do
					local other = ap.minor.rec.id
					if not roads[other] and recs[other] and math.abs((change :: any)(ap.sJ)) > 0.004 then
						roads[other], spreading = true, true
					end
				end
				-- (and one that carries on from an end of it: that follows it there)
				local its = if change then heights.plain(id) else nil
				for e, first in if its and not its.hp.closed then recs[id].linked or {} else {} do
					for _, other in recs[id].halves and recs[id].halves[e] or { first } do
						if type(other) == "string" and not roads[other] and recs[other]
							and math.abs((change :: any)(if e == "start" then 0 else (its :: any).hp.total)) > 0.004 then
							roads[other], spreading = true, true
						end
					end
				end
				for rampId, ramp in if change then recs else {} do
					if ramp.ramp and not ramps[rampId] and (ramp.ramp.start == id or ramp.ramp.finish == id) then
						ramps[rampId], spreading = true, true
					end
				end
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
		for id in madeWay do
			railways[id] = if tracks[id] then true else nil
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
				plans[id], rampPlans[id], surfaces[id] = plan, plan, nil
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
	-- Workspace yet: their surfaces (others: { hp = path, reach = how far it reaches either side, U = all of it: see surfaceOf }), ground
	-- all the same.
	-- And the parts of yours it was built from, one placed at each of its points, where they're there still (looked for only where it can have
	-- a bridge or a tunnel, or masts).
	local gone: { any }? = nil
	local grounds: { [string]: any } = {}
	local marked: { [string]: { any } } = {}
	local function markers(id: string): { any }
		local list = marked[id]
		if not list then
			list = {}
			local rec = recs[id] or tracks[id]
			local set = rec.settings
			local asked = tracks[id] ~= nil or Bridges.depth(set) > 0 or set.AutoTunnels == true or set.TunnelWhole == true
			for _, q in if asked then rec.points else {} do
				local p = if Mirror.active then Mirror.point(q) else q
				for _, part in workspace:GetPartBoundsInBox(CFrame.new(p), Vector3.one * 0.1) do
					if (part.Position - p).Magnitude < 0.05 and part.Size.Magnitude < 14 then
						table.insert(list, part)
					end
				end
			end
			marked[id] = list
		end
		return list
	end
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
				local U = surfaceOf(rid)
				if U then
					grounds[rid] = { hp = U.hp, reach = math.max(-U.lo, U.hi) + 0.5, U = U }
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
					grounds[rid] = { hp = pathHelper(plan.pd), reach = plan.rampW / 2 + walk + 0.5, U = surfaceOf(rid) }
				end
			end
			-- (and the tracks that lie somewhere new)
			for rid in placed do
				local U = if tracks[rid] then surfaceOf(rid) else nil
				if U then
					grounds[rid] = { hp = U.hp, reach = U.bed + 0.5, U = U }
				end
			end
		end
		local exclude = table.clone(gone :: { any })
		local own = recs[id] and recs[id].model
		if own then
			table.insert(exclude, own)
		end
		table.move(markers(id), 1, #markers(id), #exclude + 1, exclude)
		local others = {}
		for rid, o in grounds do
			if rid ~= id then
				table.insert(others, o)
			end
		end
		-- (with a bridge of its own: the rest near it that's in the Workspace as well, by their surfaces and what stands by them, so its
		-- piers keep as far off those as off the ones built with it; never by their bridges, masts and signals as they are)
		local rec = recs[id] or tracks[id]
		if rec and Bridges.depth(rec.settings) > 0 then
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for _, q in rec.points do
				x0, z0, x1, z1 = math.min(x0, q.X), math.min(z0, q.Z), math.max(x1, q.X), math.max(z1, q.Z)
			end
			for _, list in { recs, tracks } do
				for rid, other in list do
					if rid == id or #other.points < 2 then
						continue
					end
					local a0, b0, a1, b1 = math.huge, math.huge, -math.huge, -math.huge
					for _, q in other.points do
						a0, b0, a1, b1 = math.min(a0, q.X), math.min(b0, q.Z), math.max(a1, q.X), math.max(b1, q.Z)
					end
					if not (a1 >= x0 - 80 and a0 <= x1 + 80 and b1 >= z0 - 80 and b0 <= z1 + 80) then
						continue
					end
					for _, name in if other.model then { "Bridge", "OverheadWires", "RailSignals" } else {} do
						local holder = other.model:FindFirstChild(name)
						if holder then
							table.insert(exclude, holder)
						end
					end
					local U = if grounds[rid] then nil else surfaceOf(rid)
					if U then
						grounds[rid] = { hp = U.hp, reach = (U.bed or math.max(-U.lo, U.hi)) + 0.5, U = U }
						table.insert(others, grounds[rid])
					end
				end
			end
		end
		return exclude, others
	end
	-- What stands by every other road and track than `id` (see Stands): as this build leaves those it has built so far.
	local function postsFor(id: string): { any }
		local out = {}
		for _, list in { recs, tracks } do
			for rid, rec in list do
				if rid ~= id and not legIds[rid] and not rec.ramp then
					for _, st in standsOf(rec) do
						table.insert(out, st)
					end
				end
			end
		end
		return out
	end
	-- What's handed on with a road, ramp or track built (stats.hold), for the ground under it (see GroundShape), besides its pieces: hp, its path, as it's
	-- laid out here; mirrored: that's its mirror image (see Mirror: its model is put right after this, this isn't; heights, and how far along it, are
	-- the same either way); bridges and tunnels: where it runs on or through one, { { from, to } } along that path; and reach, how far it lies out to
	-- either side of it, sidewalks and platform too.
	local function holdOf(hp: any, reach: number, bridges: { any }?, tunnels: { any }?): any
		return { hp = hp, mirrored = Mirror.active, bridges = bridges or {}, tunnels = tunnels or {}, reach = reach }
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
								return math.max(Wh / 2 - edgeLineAt(pc.layout, -sp * side), math.max(ownCtx.lineW.Center, pc.lineW.Edge) / 2)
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
		for _, one in opts.street do
			if one.seed and not opts.ground then
				-- (what its furniture stands on where there's no sidewalk: a preview's own ground; under a city, that it's about to have)
				local under = if rec.previewGround then nil else Furniture.under()
				-- (nor any of it in its tunnels)
				for _, r in if tunnelPlan then Tunnels.along(rec, tunnelPlan) else {} do
					table.insert(one.held.along, { r[1] - 8, r[2] + 8, 1, "tunnel" })
					table.insert(one.held.along, { r[1] - 8, r[2] + 8, -1, "tunnel" })
				end
				-- (and clear of the signs, lights and gates at its level crossings)
				if #crossed > 0 then
					local looks = {}
					local gear = CrossingGear.stands(ctxOf(id), crossed, looks)
					Furniture.mind(one.held, gear, looks)
				end
				opts.ground = function(q: any, y: number): number?
					return if under then under(q, y) or rec.floor else rec.previewGround
				end
			end
		end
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
				local bridge, made, _, spans, stands, blocked = Bridges.build(rec, ctxOf(id), opts, joinsFor(id), exclude, others, postsFor(id))
				rec.stands, rec.spans = stands or {}, Bridges.kept(rec, spans)
				if bridge then
					stats.blocked = blocked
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
		local on = laid or plain(rec)
		if on then
			local walk = if on.sidewalk and (on.sidewalk[1] or on.sidewalk[-1]) then tonumber(on.sidewalkW) or 0 else 0
			local past = if on.platform then math.max(tonumber(rec.settings.PlatformOverhang) or DEFAULTS.PlatformOverhang, 0) else 0
			stats.hold = holdOf(on.hp, on.W / 2 + walk + past, rec.spans, if tunnelPlan then Tunnels.along(rec, tunnelPlan) else nil)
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
		local plan = plans[id]
		local model, stats = emitRamp(plan)
		tidy(model, stats)
		if plan.pd and tonumber(plan.rampW) then
			local walk = if plan.walkLines and #plan.walkLines > 0 then tonumber(plan.SR and plan.SR.SidewalkWidth) or DEFAULTS.SidewalkWidth else 0
			stats.hold = holdOf(pathHelper(plan.pd), plan.rampW / 2 + walk)
		end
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
		local posts = postsFor(id)
		local works = RailWorks.new(T, exclude, others, StopSites.openings(platforms, switches.openings(id)), posts)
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
		local stands, held = Trackside.build(model, stats, id, T, {
			recs = recs, tracks = tracks, surfaceOf = surfaceOf, switches = switches, works = works, exclude = exclude, platforms = platforms,
			posts = posts,
		})
		table.move(works.stands, 1, #works.stands, #stands + 1, stands)
		tracks[id].stands, tracks[id].spans, tracks[id].held = stands, Bridges.kept(tracks[id], works.spans), held
		stats.hold = holdOf(T.hp, T.L.half, tracks[id].spans, works.tunnels)
		stats.describe = string.format("%d rail, %d sleeper, %d track bed", stats.rail, stats.sleeper, stats.bed)
			.. (if stats.crossing > 0 then string.format(", %d level crossing", stats.crossing) else "")
			.. (if stats.bridge then string.format(", %d bridge", stats.bridge) else "")
			.. (if stats.tunnel then string.format(", %d tunnel", stats.tunnel) else "")
			.. (if (stats.wires or 0) > 0 then string.format(", %d overhead wire", stats.wires) else "")
			.. (if (stats.signals or 0) > 0 then string.format(", %d signal", stats.signals) else "")
			.. (if (stats.buffers or 0) > 0 then string.format(", %d buffer stop", stats.buffers) else "")
		return model, stats
	end
	if several and several.dry then
		-- (whether they can be laid out was all that's asked)
		return {}, 0
	end
	if target.track then
		if not pass or pass.own then
			local model, stats = emitTrack(target.id)
			table.insert(all, { rec = target, model = model, stats = stats })
		end
	elseif only then
		-- (it's built: these are what made way for it)
	elseif not target.ramp then
		local model, stats = emitWhole(target.id)
		table.insert(all, { rec = recs[target.id], model = model, stats = stats })
	else
		local model, stats = emitRampWithLeg(target.id)
		table.insert(all, { rec = target, model = model, stats = stats })
	end
	-- (one of a whole set that can't be built is left out, and why; whether to go on is asked before each, in their order)
	local function inTurn(ids: any): { string }
		local list = {}
		for id in ids do
			table.insert(list, id)
		end
		if several then
			local place = several.place
			table.sort(list, function(a: string, b: string): boolean
				local i, k = place[a] or 0, place[b] or 0
				return if i ~= k then i < k else a < b
			end)
		end
		return list
	end
	local function emitted(emit: any, id: string): (any, any)
		if not several then
			return emit(id)
		end
		several.next(recs[id])
		local ok, model, stats = pcall(emit, id)
		if not ok then
			several.failed[id] = tostring(model)
			return nil, nil
		end
		return model, stats
	end
	for _, id in inTurn(roads) do
		if (id ~= target.id or several) and not legIds[id] then
			breathe()
			local model, stats = emitted(emitWhole, id)
			if model then
				table.insert(all, { rec = recs[id], model = model, stats = stats, madeWay = madeWay[id] or (only and only[id]) })
			end
		end
	end
	for _, id in inTurn(ramps) do
		if id ~= target.id and plans[id] then
			breathe()
			local model, stats = emitted(emitRampWithLeg, id)
			if model then
				table.insert(all, { rec = recs[id], model = model, stats = stats })
			end
		elseif several and not plans[id] then
			several.failed[id] = "it doesn't run along the edge of a road at either end"
		end
	end
	-- (and what stands right where a tower, or an abutment, of those just built has come to stand makes way for that)
	local new: { any } = {}
	for _, b in all do
		if not b.rec.track then
			table.move(b.rec.stands or {}, 1, #(b.rec.stands or {}), #new + 1, new)
		end
	end
	for _, list in if #new > 0 then { recs, tracks } else {} do
		for id, rec in table.clone(list) do
			local other = not rec.track and pass and pass.others and Mirror.left(rec.settings) ~= Mirror.active
			if id == target.id or roads[id] or railways[id] or legIds[id] or rec.ramp or (pass and (pass.done[id] or (pass.others and pass.others[id])))
				or (only and only[id]) or (pass and pass.wants and not rec.track and not pass.wants(rec)) then
				continue
			end
			local meets = false
			for _, st in standsOf(rec) do
				for _, post in new do
					meets = meets or Stands.touch(st, post, 0)
				end
			end
			if not meets then
				continue
			elseif rec.track then
				railways[id], madeWay[id] = true, true
			elseif other then
				pass.others[id] = true
			else
				breathe()
				roads[id], gone = true, nil
				local model, stats = emitWhole(id)
				table.insert(all, { rec = rec, model = model, stats = stats, madeWay = true })
			end
		end
	end
	for id in railways do
		if not (pass and pass.done[id]) then
			breathe()
			local model, stats = emitTrack(id)
			table.insert(all, { rec = tracks[id], model = model, stats = stats, madeWay = madeWay[id] })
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
		breathe()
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
			b.rec.joins, b.rec.lifts = ids, heights.kept(b.rec.id)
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
	if not target.ramp and not target.track and not only then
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

-- Lays record rec out, in place, for a network whose traffic keeps left (left: mirrored) or right: see buildFacing.
local function face(rec: any, left: boolean)
	if left then
		rec.points = mirrorPoints(rec.points)
		rec.links = mirrorLinks(rec.links)
		rec.turns = mirrorTurns(rec.turns)
		rec.crossings = mirrorCrossings(rec.crossings)
		rec.driveways, rec.street = mirrorDriveways(rec.driveways), mirrorDriveways(rec.street)
		rec.part, rec.stands = mirrorPart(rec.part), Stands.mirrored(rec.stands)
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

-- Copies of records recs laid out so: for looking at a network as it's built, building nothing (see TrafficGraph).
local function faced(recs: any, left: boolean): any
	local out = {}
	for id, rec in recs do
		out[id] = table.clone(rec)
		face(out[id], left)
	end
	return out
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
		face(rec, left)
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
			rec.part, rec.stands = mirrorPart(rec.part), Stands.mirrored(rec.stands)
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
-- What makes way for a road is built again as it is, roads whose traffic keeps to the other side after the rest, for theirs.
local function buildNetwork(target: any, recs: any, tracks: any?): (any, number, number)
	local railways: any = tracks or storedTracks()
	local before = if target.track then railways[target.id] else recs[target.id]
	if not target.track then
		-- (what a road's banked curves are built from, given it anew: its ramps' too, which bank as it does)
		local as = target.settings.BankedAs or DEFAULTS.BankedAs
		if before and not target.ramp and (before.settings.BankedAs or DEFAULTS.BankedAs) ~= as then
			for _, rec in recs do
				if rec.ramp and (rec.ramp.start or rec.ramp.finish) == target.id then
					rec.settings = table.clone(rec.settings)
					rec.settings.BankedAs = as
				end
			end
		end
		local left = Mirror.left(target.settings)
		local pass: any = { own = true, done = {}, others = {} }
		local all, overlaps, converted = buildFacing(if left then "Left" else "Right", target, recs, railways, pass)
		for _, b in all do
			pass.others[b.rec.id] = nil
		end
		if next(pass.others) ~= nil then
			local more = buildFacing(if left then "Right" else "Left", target, recs, railways, { own = false, done = pass.done, only = pass.others })
			table.move(more, 1, #more, #all + 1, all)
		end
		return all, overlaps, converted
	end
	local moving, again = Switches.settle(target, railways)
	local pass: any = {
		own = true, crossed = table.clone((before and before.crosses) or {}), done = {}, moving = moving, again = again, was = before,
	}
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

-- Builds many roads, roundabouts and ramps at once (a city, see CityBuild) among the stored ones recs and the railway tracks (optional: those in the
-- place): each once, with the others all there, where buildNetwork builds a road and again all it meets. list: their records, each with an id of its
-- own, the most important first (they're put in recs); all for the side of the first. Next(rec) (optional) is called before each is built, and before that
-- next(nil, i) for the i-th of list as it's laid out and next() as it's worked out what each meets: an error it throws ends it all, nothing being in
-- the place yet. Returns { { rec, model, stats } } as buildNetwork does (roads that were there and meet any of them
-- too: rec.model is the one it takes the place of), and what couldn't be built: { [id] = why }; those that would have met one of these are built without it,
-- wherever it was that it failed: on its own, where it meets another, or (found by halves then) as all of them are laid out.
local function buildSeveral(list: { any }, recs: any, tracks: any?, next_: any?): (any, { [string]: string })
	local railways: any = tracks or storedTracks()
	local failed: { [string]: string } = {}
	local place: { [string]: number } = {}
	local only, ramps = {}, {}
	local stopped: any = nil
	local function step(rec: any, i: number?)
		local ok, why = pcall(next_ or function() end, rec, i)
		if not ok then
			stopped = why
			error(why, 0)
		end
	end
	-- (a pass over roads `some` and ramps `more` of all those in recs, `all`; dry: laying them out only)
	local function pass(all: any, some: any, more: any, failing: any, dry: boolean?): (boolean, any)
		local first: any = nil
		for id in some do
			first = if first == nil or (place[id] or 0) < (place[first] or 0) then id else first
		end
		return pcall(buildFacing, if Mirror.left(all[first].settings) then "Left" else "Right", all[first], all, railways, {
			own = true, done = {}, others = {}, only = some, several = { ramps = more, place = place, failed = failing, next = step, dry = dry },
		})
	end
	-- (which one it is that stops roads `some` and ramps `more` from being laid out, whatever's the matter with it: the last of the fewest that can't be,
	-- counted from the most important on, so of two that can't be where they meet the lesser; nil: all of them can. fine: how many are known to be)
	local fine = 0
	local function culprit(some: any, more: any): (string?, any)
		local ids: { string } = {}
		for _, set in { some, more } do
			for id in set do
				table.insert(ids, id)
			end
		end
		table.sort(ids, function(a: string, b: string): boolean
			return (place[a] or 0) < (place[b] or 0)
		end)
		local why: any = nil
		local function can(n: number): boolean
			local all, roads, along = table.clone(recs), {}, {}
			for i, id in ids do
				all[id] = if i > n then nil else all[id]
				roads[id] = if i <= n and some[id] then true else nil
				along[id] = if i <= n and more[id] then true else nil
			end
			if not next(roads) then
				return true
			end
			local ok, no = pass(all, roads, along, {}, true)
			if stopped ~= nil then
				error(stopped, 0)
			end
			why = if ok then why else no
			return ok
		end
		if can(#ids) then
			return nil, nil
		end
		local good, bad = math.min(fine, #ids - 1), #ids
		while bad - good > 1 do
			local mid = (good + bad) // 2
			if can(mid) then
				good = mid
			else
				bad = mid
			end
		end
		fine = good
		return ids[bad], why
	end
	for i, rec in list do
		place[rec.id] = i
		step(nil, i)
		-- (one with no way through its points fails here, not in the middle of all the others)
		local ok, why = true, nil :: any
		if not rec.ramp then
			ok, why = pcall(roadContext, rec)
		end
		if ok then
			recs[rec.id] = rec
			if rec.ramp then
				ramps[rec.id] = true
			else
				only[rec.id] = true
			end
		else
			failed[rec.id] = tostring(why)
		end
	end
	local built: { [string]: any } = {}
	local broke = 0
	while true do
		if not next(only) then
			break
		end
		local lost: { [string]: string }, before = {}, table.clone(recs)
		local ok, all = pass(recs, only, ramps, lost)
		if stopped ~= nil then
			error(stopped, 0)
		elseif not ok then
			-- (nothing of this pass is there: the same once more, without the one that broke it off. So many of them: it's none of theirs, but something
			-- that was there)
			table.clear(recs)
			for id, rec in before do
				recs[id] = rec
			end
			broke += 1
			local id, why = nil :: string?, nil :: any
			if broke <= 8 then
				id, why = culprit(only, ramps)
			end
			if not id then
				error(all, 0)
			end
			failed[id] = tostring(why)
			built[id], recs[id], only[id], ramps[id] = nil, nil, nil, nil
			continue
		end
		for _, b in all do
			built[b.rec.id] = b
		end
		if next(lost) == nil then
			break
		end
		-- (those that met one that can't be built: again, without it)
		only, ramps, fine = {}, {}, 0
		for id, why in lost do
			failed[id] = why
			built[id], recs[id] = nil, nil
		end
		for id, b in built do
			local rec = b.rec
			local met = rec.ramp ~= nil and (lost[rec.ramp.start or ""] or lost[rec.ramp.finish or ""]) ~= nil
			for _, other in rec.joins or {} do
				met = met or lost[other] ~= nil
			end
			for _, link in rec.links or {} do
				met = met or (type(link) == "table" and lost[link.id or ""] ~= nil)
			end
			if met then
				if rec.ramp then
					ramps[id] = true
				else
					only[id] = true
				end
			end
		end
	end
	local out = {}
	for _, b in built do
		table.insert(out, b)
	end
	table.sort(out, function(a: any, b: any): boolean
		local i, k = place[a.rec.id] or 0, place[b.rec.id] or 0
		return if i ~= k then i < k else a.rec.id < b.rec.id
	end)
	return out, failed
end

return {
	breathe = breathe,
	buildNetwork = buildNetwork,
	buildSeveral = buildSeveral,
	faced = faced,
}
