--[[
	Junctions: Intersections: where two roads meet (roadJunctions), and the ways on round a roundabout (Ring.exits).
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local RingPaving = require(script.Parent.RingPaving)
local RoadContext = require(script.Parent.RoadContext)

local Ring = RingPaving.Ring
local levelY = Banking.levelY
local flatUnit = RoadContext.flatUnit
local roadPoint = RoadContext.roadPoint

--------------------------------------------------------------------------------
-- Intersections
--------------------------------------------------------------------------------

-- Two Generated roads (part markings, Auto Intersections on in both) meet where their centerlines cross within Join
-- Distance of each other in height, or where one ends within Join Distance of the other. The road ending there (or,
-- where they cross, the narrower one; ties by id) is the minor road: it stops at the major's edge with its last
-- cross-section laid along that edge and on its surface, so the two meet edge to edge and flush. The major road
-- opens its edge (line, barrier, sidewalk, emergency lane) over the mouth and its lines over the junction; corners
-- round off with curb returns that sidewalks follow, and approaches get stop lines and crosswalks.

-- Which ways traffic coming in by each of roundabout J's entries (aps: every road's that meets it) can go on round it:
-- ap.ringWays = { left, straight, right }, each true where an entry it may leave by (a two-way road's, or a one-way
-- road's heading away) lies that way - by how far that road turns from the way this one comes in (straight on within 45
-- degrees either side), told which way round by how far round the ring it lies (its traffic going round
-- counterclockwise, the first exits to the right) - and ap.ringExits = those exits in the order it reaches them going
-- round ({ way, round = degrees round }). Its own road's way back (a U-turn) isn't one.
function Ring.exits(J: any, aps: { any })
	local total = J.hp.total
	for _, ap in aps do
		local ways = { left = false, straight = false, right = false }
		local order: { any } = {}
		local d = flatUnit(ap.dIn)
		local r = d:Cross(Vector3.yAxis)
		for _, o in aps do
			if o ~= ap and (o.minor.rec.settings.TwoWay ~= false or o.dirIn < 0) then
				local out = -flatUnit(o.dIn)
				local turn = math.deg(math.atan2(out:Dot(r), out:Dot(d)))
				local round = ((o.sJ - ap.sJ) % total) / total * 360
				local expect = 180 - round
				if turn - expect > 180 then
					turn -= 360
				elseif expect - turn > 180 then
					turn += 360
				end
				local way = if turn > 45 then "right" elseif turn < -45 then "left" else "straight"
				ways[way] = true
				table.insert(order, { way = way, round = round })
			end
		end
		table.sort(order, function(a: any, b: any): boolean
			return a.round < b.round
		end)
		ap.ringWays, ap.ringExits = ways, order
	end
end

-- Where roads a and b (contexts) meet: { minor, major, kind = "X" (crossing) or "T" (the minor ends there), s =
-- distance along the minor of the crossing or its end, dirIn = for a T, 1 if the minor's finish meets the major,
-- -1 its start }.
local function roadJunctions(a: any, b: any): { any }
	local out: { any } = {}
	-- (a road and the circle at its own end: whatever its Auto Intersections says, see CulDeSac)
	local own = (a.rec.culdesac and a.rec.culdesac.of == b.rec.id) or (b.rec.culdesac and b.rec.culdesac.of == a.rec.id)
	if not (own or (a.join and b.join)) or a.rec.id == b.rec.id or (a.roundabout and b.roundabout) then
		return out
	end
	local reach: number = math.max(a.reach, b.reach)
	-- (a roundabout's ring is the major road wherever a road meets it, that road coming in from its outside)
	local ring: any = if a.roundabout then a elseif b.roundabout then b else nil
	local function box(c: any): (number, number, number, number)
		local pad = c.W / 2 + reach
		local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
		for _, p in c.pd.path do
			x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
		end
		return x0 - pad, z0 - pad, x1 + pad, z1 + pad
	end
	local ax0, az0, ax1, az1 = box(a)
	local bx0, bz0, bx1, bz1 = box(b)
	if ax1 < bx0 or bx1 < ax0 or az1 < bz0 or bz1 < az0 then
		return out
	end
	local function wider(x: any, y: any): boolean
		if math.abs(x.W - y.W) > 1e-6 then
			return x.W > y.W
		end
		return x.rec.id < y.rec.id
	end
	-- which end of road c lies within lim of distance s along it: 1 its finish, -1 its start
	local function endNear(c: any, s: number, lim: number): number?
		if c.hp.closed then
			return nil
		elseif s <= lim then
			return -1
		elseif c.hp.total - s <= lim then
			return 1
		end
		return nil
	end
	-- centerline crossings (sA, sB, sine of the angle between them); one at a waypoint is found on the pieces each side of
	-- it, and on a loop its first waypoint lies at both 0 and its length
	local function same(c: any, s1: number, s2: number): boolean
		local d = math.abs(s1 - s2)
		return (if c.hp.closed then math.min(d, math.abs(c.hp.total - d)) else d) < 1
	end
	local crossings: { any } = {}
	for i, sa in a.pd.segs do
		Config.rest()
		for j, sb in b.pd.segs do
			local p, r = sa.a, sa.b - sa.a
			local q, w = sb.a, sb.b - sb.a
			local den = r.X * w.Z - r.Z * w.X
			if math.abs(den) > 1e-9 then
				local t = ((q.X - p.X) * w.Z - (q.Z - p.Z) * w.X) / den
				local u = ((q.X - p.X) * r.Z - (q.Z - p.Z) * r.X) / den
				-- (banked roads as they'd lie level, as where they meet: see BankLevels)
				if t >= 0 and t <= 1 and u >= 0 and u <= 1 and math.abs(levelY(sa, sa.len * t) - levelY(sb, sb.len * u)) <= reach then
					local sA, sB = a.hp.cum[i] + sa.len * t, b.hp.cum[j] + sb.len * u
					local seen = false
					for _, c in crossings do
						seen = seen or (same(a, c[1], sA) and same(b, c[2], sB))
					end
					if not seen then
						table.insert(crossings, { sA, sB, math.abs(flatUnit(r):Cross(flatUnit(w)).Y) })
					end
				end
			end
		end
	end
	local taken = {}
	for _, c in crossings do
		local sinA = math.max(c[3], 0.3)
		local endA = endNear(a, c[1], b.W / 2 / sinA + reach)
		local endB = endNear(b, c[2], a.W / 2 / sinA + reach)
		if endA and endB then
			-- both end there: a corner, not an intersection
			continue
		elseif endA or endB then
			local m, J = if endA then a else b, if endA then b else a
			local e: number = endA or endB :: number
			taken[m.rec.id .. e] = true
			if m ~= ring then
				table.insert(out, { minor = m, major = J, kind = "T", s = if endA then c[1] else c[2], dirIn = e })
			end
		elseif ring then
			-- a road crossing the ring: it comes in there (an entry, a T), the way it runs in to the center
			local m = if ring == a then b else a
			local s = if m == a then c[1] else c[2]
			local p, sg = roadPoint(m, s)
			local inward = Vector3.new(ring.roundabout.center.X - p.X, 0, ring.roundabout.center.Z - p.Z)
			table.insert(out, { minor = m, major = ring, kind = "T", s = s, dirIn = if flatUnit(sg.d):Dot(inward) >= 0 then 1 else -1 })
		else
			local J, m = if wider(a, b) then a else b, if wider(a, b) then b else a
			table.insert(out, { minor = m, major = J, kind = "X", s = if m == a then c[1] else c[2] })
		end
	end
	-- a road ending just short of the other, or on it short of its centerline
	for _, pair in { { a, b }, { b, a } } do
		local x, y = pair[1], pair[2]
		if not x.hp.closed and x ~= ring then
			for _, e in { -1, 1 } do
				if not taken[x.rec.id .. e] then
					local path, segs = x.pd.path, x.pd.segs
					local p = if e > 0 then path[#path] else path[1]
					local outward = flatUnit((if e > 0 then segs[#segs] else segs[1]).d) * e
					local pr = y.hp.project(p)
					local toward = Vector3.new(pr.foot.X - p.X, 0, pr.foot.Z - p.Z)
					local heading = math.abs(pr.lateral) <= y.W / 2 or outward:Dot(toward.Unit) > 0.3
					local roomy = y.hp.closed or (pr.s > x.W and y.hp.total - pr.s > x.W)
					-- (a banked road as it'd lie level; an end placed on it as it was banked, as far off that again)
					local _, sgY, _, tY = y.hp.point(pr.s)
					local own = if e > 0 then levelY(segs[#segs], segs[#segs].len) else levelY(segs[1], 0)
					local level = math.abs(own - levelY(sgY, tY)) <= reach + (y.slack or 0)
					if pr.dist <= y.W / 2 + reach and heading and roomy and level then
						table.insert(out, { minor = x, major = y, kind = "T", s = if e > 0 then x.hp.total else 0, dirIn = e })
					end
				end
			end
		end
	end
	return out
end

return {
	roadJunctions = roadJunctions,
}
