--[[
	CulDeSac: Cul-de-sacs (Street Features tab, see StreetTab): a turning circle round a road's end, paved right across or round an
	island, with the road's curb, edge lines, sidewalk and barrier running on round it. A road keeps which of its ends have one with what
	else is placed along it (rec.street, kind "Cul-De-Sac": see Street; e: "start" or "finish"; a, b: where that end is). While roads are
	built each one stands among them as a roundabout's ring round that end, in the road's own look (rings; rec.culdesac: which road's end
	it is), the road coming in to it there as to any (see Approaches, BuildJoined): never stored, but built into the road's own Model
	(see Network). Driveways on the sidewalk round one are its road's too (rec.driveways, e: at which end; see with, Driveways).
	settle: which end each is at once roads have been joined into one.
]]

local Config = require(script.Parent.Config)
local RingPaving = require(script.Parent.RingPaving)
local RoadContext = require(script.Parent.RoadContext)
local Street = require(script.Parent.Street)
require(script.Parent.Roundabouts)

local DEFAULTS = Config.DEFAULTS
local Ring = RingPaving.Ring
local roadContext = RoadContext.roadContext

local CulDeSac: any = {}
local KIND = "Cul-De-Sac"
CulDeSac.KIND = KIND

-- how round one looks: how far its edge may lie off a true circle (studs); how much of the road is left before it at the least, and
-- between the curbs turning in to one at either end of it
local ROUND, LEFT, BETWEEN = 0.15, 6, 4.5

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end

local function other(e: string): string
	return if e == "start" then "finish" else "start"
end

-- The settings its ring is built with: the road's (road), and its own.
local function ringSettings(road: any, set: any, radius: number, island: number, corner: number, sides: number, rise: number): any
	local s = table.clone(road)
	for _, k in {
		"AutoBridges", "BridgeWhole", "AutoTunnels", "TunnelWhole", "BankedCurves", "Manholes", "StormDrains", "RaisedCrosswalks",
		"EntryArrows", "RightBikeLane", "RightShoulder",
	} do
		s[k] = false
	end
	s.YieldLines, s.StopLines, s.Crosswalks = "None", "None", "Never"
	s.RoundaboutRadius, s.RingLanes, s.RingSides = radius, 1, sides
	-- (paved right across, all but a spot at its middle that its slab covers)
	s.RingWidth = if island > 0 then radius - island else radius - 3.2
	s.IslandStyle, s.ApronWidth = if island > 0 then "Raised" else "Flat", 0
	s.IslandHeight, s.IslandCurbWidth = set.CulDeSacIslandHeight, set.CulDeSacIslandCurb
	s.IslandMaterial, s.IslandColor = set.CulDeSacIslandMaterial, set.CulDeSacIslandColor
	s.CornerRadius, s.CornerSegments = corner, math.clamp(math.ceil(0.45 * corner), 4, 12)
	-- (however steeply the road climbs to it, they meet: it eases to the circle's level)
	s.JoinDistance = math.max(tonumber(road.JoinDistance) or DEFAULTS.JoinDistance, rise + 2)
	s.RightSidewalk = road.LeftSidewalk == true or road.RightSidewalk == true
	s.RightBarrier = road.LeftBarrier == true or road.RightBarrier == true
	return Ring.settings(s)
end

-- How the road ctx (its context) comes in to a circle `radius` out round its end `e`, its curb turning in to it `corner` round: nil where
-- it never gets that far from there; else { from: the angle round the middle that each side of it meets the circle at, to: the other;
-- rise: how far it climbs or falls inside it; left: how much of it is left outside }. (Angles as ringPoints has them.)
local function comingIn(ctx: any, e: string, radius: number, corner: number): any
	local hp = ctx.hp
	local function at(s: number): any
		return (hp.point(if e == "start" then s else hp.total - s))
	end
	local center = at(0)
	local s = 0
	while s < hp.total and flat(at(s) - center).Magnitude < radius do
		s += 1
	end
	if s >= hp.total then
		return nil
	end
	local lo, hi = math.max(s - 1, 0), s
	for _ = 1, 20 do
		local mid = (lo + hi) / 2
		if flat(at(mid) - center).Magnitude < radius then
			lo = mid
		else
			hi = mid
		end
	end
	-- (it runs straight in over as far back as its curb returns reach: see Approaches)
	local half = ctx.W / 2
	local turned = math.acos(math.clamp((half + corner) / (radius + corner), 0, 1))
	local edge = at(hi)
	local back = flat(at(math.min(hi + math.max(corner * math.tan(turned / 2) + 2, 4), hp.total)) - edge)
	local way = if back.Magnitude > 1e-3 then back.Unit else flat(edge - center).Unit
	local angles = {}
	for k, side in { 1, -1 } do
		-- (h: how far off the middle this edge of it runs)
		local out = Vector3.new(-way.Z, 0, way.X) * side
		local h = flat(edge - center):Dot(out) + half
		local o = out * (h + corner) + way * math.sqrt(math.max((radius + corner) ^ 2 - (h + corner) ^ 2, 0))
		angles[k] = math.atan2(-o.Z, o.X)
	end
	return { from = angles[1], to = angles[2], rise = math.abs(edge.Y - center.Y), left = hp.total - hi }
end

-- Its ring's points, counterclockwise round center: `width` wide, its outer edge `radius` out, in as many sides as keep that round, and
-- so that the curb returns, which meet it at angles `from` and `to` round its middle, each end amid a side: laid to that very side, with
-- no seam. Also how many.
local function ringPoints(center: any, radius: number, width: number, from: number, to: number): ({ any }, number)
	local least = math.clamp(math.ceil(math.pi / math.acos(1 - ROUND / radius)), 16, 64)
	least += least % 2
	local apart = (to - from + math.pi) % (2 * math.pi) - math.pi
	local n, best = least, math.huge
	for more = 0, 10, 2 do
		-- (how many sides from the one to the other: as near a whole number as can be)
		local x = math.abs(apart) * (least + more) / (2 * math.pi)
		local off = math.abs(x - math.floor(x + 0.5)) + 0.005 * more
		if off < best then
			n, best = least + more, off
		end
	end
	local side = 2 * math.pi / n
	local across = math.floor(math.abs(apart) / side + 0.5)
	-- (the middle of the side at the one of them: as far off that as the other's is off that)
	local first = from + apart / 2 - across * side / 2 + side / 2
	local rc = math.max(radius - width / 2, width / 2 + 3)
	local pts = table.create(n)
	for k = 0, n - 1 do
		local a = first + side * k
		pts[k + 1] = center + Vector3.new(rc * math.cos(a), 0, -rc * math.sin(a))
	end
	return pts, n
end

-- Whether road rec is a loop (as it's laid: see Path.computePath): it has no ends.
local function loops(rec: any): boolean
	local closed = rec.settings.Closed
	if closed == nil then
		closed = DEFAULTS.Closed
	end
	local pts = rec.points
	return (closed == true and #pts >= 3) or (#pts > 3 and (pts[1] - pts[#pts]).Magnitude <= 0.05)
end

-- Whether another of the stored roads recs runs on past point p (on the ground under it), which road `id` ends on: it ends at that one's
-- side there, or in the middle of it.
local function onAnother(recs: any, id: string, p: any, of: any): boolean
	for otherId, r in recs do
		if otherId == id or r.ramp or r.roundabout or #r.points < 2 then
			continue
		end
		local pad = (tonumber(r.settings.Width) or DEFAULTS.Width) / 2 + 30
		local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
		for _, q in r.points do
			x0, z0, x1, z1 = math.min(x0, q.X), math.min(z0, q.Z), math.max(x1, q.X), math.max(z1, q.Z)
		end
		if p.X < x0 - pad or p.X > x1 + pad or p.Z < z0 - pad or p.Z > z1 + pad then
			continue
		end
		local ctx = of[otherId]
		if ctx == nil then
			ctx = roadContext(r) or false
			of[otherId] = ctx
		end
		if ctx then
			local at = ctx.hp.project(p)
			local most = ctx.W / 2 + 1
			if at.seg and math.abs(at.lateral) <= most and at.dist <= most and math.abs(at.foot.Y - p.Y) <= math.max(ctx.reach, 1) + 1
				and (ctx.hp.closed or (at.s > most and ctx.hp.total - at.s > most))
			then
				return true
			end
		end
	end
	return false
end

-- The rings of the cul-de-sacs the stored roads recs have, resolved (see Connect.resolve), to stand among them while they're built: a
-- list of { rec (the ring's record), of (its road's id), index (which of that road's rec.street it is) }; and, for each road, why any
-- of its others has none: { [road's id] = { [index] = why } } (see Street.WHY). Each road's kept end is put where that end is now, and
-- while they're built it knows which of its ends have one (rec.rounded: { start = true, finish = true }).
function CulDeSac.rings(recs: any): ({ any }, any)
	local ids, list, none, laid = {}, {}, {}, {}
	for id, rec in recs do
		rec.rounded = nil
		if type(rec.street) == "table" and not rec.ramp and not rec.roundabout then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	for _, id in ids do
		local rec = recs[id]
		local taken: { [string]: boolean } = {}
		-- (how far from its end the curbs start turning in to each: the ones placed first)
		local mouths: { [string]: number } = {}
		for i, d in rec.street do
			if type(d) ~= "table" or d.kind ~= KIND then
				continue
			end
			none[id] = none[id] or {}
			local e = if d.e == "start" then "start" else "finish"
			local road = rec.settings
			local width = tonumber(road.Width) or DEFAULTS.Width
			local set = Street.settings(KIND, d.set)
			local radius, island, corner = Street.circle(set, width)
			local why: string? = nil
			if (road.Style or DEFAULTS.Style) ~= "Generated" then
				why = "style"
			elseif (road.MarkingStyle or DEFAULTS.MarkingStyle) ~= "Parts" then
				why = "texture"
			elseif loops(rec) then
				why = "loop"
			elseif (rec.linked and rec.linked[e]) or (rec.halves and rec.halves[e]) then
				why = "carried"
			elseif taken[e] then
				why = "other"
			end
			local p = rec.points[if e == "start" then 1 else #rec.points]
			local way: any = nil
			if not why then
				if laid[id] == nil then
					laid[id] = roadContext(rec) or false
				end
				way = if laid[id] then comingIn(laid[id], e, radius, corner) else nil
				-- (one placed before it at its other end needs its room of it too: some of the road has to be left between them)
				local far = mouths[other(e)]
				if not way or way.left < LEFT or (far and laid[id].hp.total < far + Street.mouth(set, laid[id]) + BETWEEN) then
					why = "short"
				elseif onAnother(recs, id, p + Vector3.new(0, tonumber(road.HeightOffset) or DEFAULTS.HeightOffset, 0), laid) then
					why = "junction"
				end
			end
			if why then
				none[id][i] = why
				continue
			end
			taken[e] = true
			mouths[e] = Street.mouth(set, laid[id])
			local ringWidth = if island > 0 then radius - island else radius - 3.2
			local pts, sides = ringPoints(p, radius, math.max(ringWidth, 8), way.from, way.to)
			local ring = {
				id = id .. "~" .. e, points = pts, settings = ringSettings(road, set, radius, island, corner, sides, way.rise),
				roundabout = true, culdesac = { of = id, at = e, index = i }, driveways = rec.driveways, previewGround = rec.previewGround,
			}
			rec.rounded = taken
			local up = tonumber(road.HeightOffset) or DEFAULTS.HeightOffset
			local at = { p.X, p.Y + up, p.Z }
			if type(d.a) ~= "table" or math.abs(at[1] - d.a[1]) + math.abs(at[2] - d.a[2]) + math.abs(at[3] - d.a[3]) > 1e-3 then
				rec.street = table.clone(rec.street)
				d = table.clone(d)
				d.a, d.b = at, table.clone(at)
				rec.street[i] = d
			end
			table.insert(list, { rec = ring, of = id, index = i, kind = KIND })
		end
	end
	return list, none
end

-- Which of a road's ends (ctx: its context) s along it is nearest; nil where it's a loop.
function CulDeSac.nearest(ctx: any, s: number): string?
	if ctx.hp.closed then
		return nil
	end
	return if s < ctx.hp.total / 2 then "start" else "finish"
end

-- The road among recs with an end right by q (a point clicked on the ground just past it): its id, or nil.
function CulDeSac.by(recs: any, q: any): string?
	local best: string?, least = nil, math.huge
	for id, rec in recs do
		if rec.ramp or rec.roundabout or #rec.points < 2 or loops(rec) then
			continue
		end
		for _, p in { rec.points[1], rec.points[#rec.points] } do
			local far = flat(p - q).Magnitude
			if far < least and far < (tonumber(rec.settings.Width) or DEFAULTS.Width) / 2 + 8 and math.abs(p.Y - q.Y) < 6 then
				best, least = id, far
			end
		end
	end
	return best
end

-- The stored roads recs (resolved) with the rings of their cul-de-sacs among them, and their contexts (ctxOf: the roads' own): to find
-- where on the sidewalk round one something clicked lies.
function CulDeSac.with(recs: any, ctxOf: any): (any, any)
	local all, contexts = table.clone(recs), {}
	for _, one in CulDeSac.rings(recs) do
		all[one.rec.id] = one.rec
		one.rec.model, one.rec.pivot = recs[one.of].model, recs[one.of].pivot
	end
	return all, function(id: string): any
		local rec = all[id]
		if not (rec and rec.culdesac) then
			return ctxOf(id)
		end
		contexts[id] = contexts[id] or roadContext(rec)
		return contexts[id]
	end
end

-- Once roads have been joined into one, rec, through `points` (road: its settings; see Connections): each of its cul-de-sacs at the end
-- it's now at, and any left along it, where it carries on now, taken out; and the driveways round them likewise.
function CulDeSac.settle(rec: any, points: { any }, road: any)
	local width = tonumber(road.Width) or DEFAULTS.Width
	local function plan(p: any): any
		return if type(p) == "table" and tonumber(p[1]) and tonumber(p[3]) then Vector3.new(p[1], 0, p[3]) else nil
	end
	-- (list with each one that at(d) is told of put at the end that says, or taken out)
	local function settled(list: any, at: (any) -> (boolean, string?)): any
		if type(list) ~= "table" then
			return list
		end
		local out, changed = {}, false
		for _, d in list do
			local mine, e = false, nil :: string?
			if type(d) == "table" then
				mine, e = at(d)
			end
			if mine and e ~= d.e then
				changed = true
				d = if e then table.clone(d) else nil
				if d then
					d.e = e
				end
			end
			if d then
				table.insert(out, d)
			end
		end
		return if not changed then list elseif #out > 0 then out else nil
	end
	local circles: { any } = {}
	rec.street = settled(rec.street, function(d: any): (boolean, string?)
		if d.kind ~= KIND then
			return false, nil
		end
		local q = plan(d.a)
		local e = if not q then nil
			elseif (flat(points[1]) - q).Magnitude < 3 then "start"
			elseif (flat(points[#points]) - q).Magnitude < 3 then "finish"
			else nil
		if e then
			table.insert(circles, { e = e, at = q, reach = (Street.circle(Street.settings(KIND, d.set), width)) + 5 })
		end
		return true, e
	end)
	rec.driveways = settled(rec.driveways, function(d: any): (boolean, string?)
		local q = plan(d.a)
		if d.e == nil or not q then
			return false, nil
		end
		local e, least = nil, math.huge
		for _, c in circles do
			local far = (c.at - q).Magnitude
			if far < c.reach and far < least then
				e, least = c.e, far
			end
		end
		return true, e
	end)
end

return CulDeSac
