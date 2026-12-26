--[[
	Roundabouts: Roundabouts (continued, see RingPaving): a ring's size and shape, fitting one where roads meet, its entry
	markings and island.
]]

local Config = require(script.Parent.Config)
local Mirror = require(script.Parent.Mirror)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Lanes = require(script.Parent.Lanes)
local PieceTemplates = require(script.Parent.PieceTemplates)
local RingPaving = require(script.Parent.RingPaving)
local RoadData = require(script.Parent.RoadData)
local Sources = require(script.Parent.Sources)
local Street = require(script.Parent.Street)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local Ring = RingPaving.Ring
local finishBase = Sources.finishBase
local laneLayout = Lanes.laneLayout
local barrierWidths = PieceTemplates.barrierWidths
local withSettings = RoadData.withSettings

-- (Roundabouts, continued: see Ring)

-- How wide a road's lanes are with settings set: its Width shared among them as laid out (see laneLayout: its median,
-- barriers, bike and emergency lanes taking their room).
local function laneWidthOf(set: any): number
	return withSettings(set, function(): number
		-- (a Custom barrier not set yet: as if none)
		local ok, bw, mbw = pcall(barrierWidths)
		return laneLayout(if ok then bw else nil, if ok then mbw else nil).laneW
	end)
end

-- A roundabout's ring width and outer radius with settings set: its Ring Width, or (0) its lanes each as wide as the
-- road's with those settings (laneWidthOf) and 6 more; its Radius, or (0) its ring's width and 32 more (an island
-- about 60 studs across). (A ring road's own settings, see Ring.settings, keep the width they were given.)
function Ring.width(set: any): number
	local w = tonumber(set.RingWidth) or 0
	if w > 0 then
		return math.max(w, 8)
	end
	-- (and room for a bike lane round its outer edge, where it takes one: see Ring.settings)
	local bike = if set.RightBikeLane == true then math.max(tonumber(set.BikeLaneWidth) or DEFAULTS.BikeLaneWidth, 0.5) else 0
	local lanes = math.clamp(math.floor(tonumber(set.RingLanes) or DEFAULTS.RingLanes), 1, 6)
	return math.max(6 + laneWidthOf(set) * lanes + bike, 8)
end
function Ring.radius(set: any): number
	local r = tonumber(set.RoundaboutRadius) or 0
	if r > 0 then
		return math.max(r, 10)
	end
	return Ring.width(set) + 32
end

-- How many pieces round a ring with settings set: its Ring Sides, or (0) as many as keep its outer edge within half a
-- stud of round (24 at the default size; fewer on a small one, more on a big one); always even (an even polygon is
-- symmetric, and its paving takes half the strips: see Ring.pave).
function Ring.sides(set: any): number
	local n = math.floor(tonumber(set.RingSides) or 0)
	if n < 6 then
		local radius = Ring.radius(set)
		n = math.clamp(math.ceil(math.pi / math.acos(math.max(1 - 0.5 / radius, -1))), 12, 64)
	end
	n = math.min(n, 120)
	return n + n % 2
end

-- A roundabout's waypoints round center (on the ground under it): its ring road's centerline, set's Ring Sides round
-- counterclockwise seen from above (the way its traffic goes; where it keeps left, clockwise: the mirror image across
-- its center, built as such, see Mirror), its pavement's outer edge its radius out (Ring.radius).
function Ring.points(center: any, set: any): { any }
	local width = Ring.width(set)
	local rc = math.max(Ring.radius(set) - width / 2, width / 2 + 3)
	local n = Ring.sides(set)
	local turn = if Mirror.left(set) and not Mirror.active then -1 else 1
	local pts = table.create(n)
	for k = 0, n - 1 do
		local a = 2 * math.pi * k / n
		pts[k + 1] = center + Vector3.new(turn * rc * math.cos(a), 0, -rc * math.sin(a))
	end
	return pts
end

-- The settings a roundabout's ring road is built with, from set (the panel's): a one-way loop of Ring Lanes, its ring
-- width wide (Ring.width, kept as its Ring Width so it stays that wide whatever else changes), laid as its points are
-- (no smoothing or simplifying), nothing along its inside (the island) and no median; its outer edge (its right) as the
-- right side of a road would be, a bike lane too (the roads coming in running theirs on to its yield line, see
-- buildJoined).
function Ring.settings(set: any): any
	local s = table.clone(set)
	s.Style, s.Closed, s.TwoWay, s.Smooth, s.Simplify = "Generated", true, false, false, false
	-- (its markings as parts: a ring textured would have no island, nor entries the roads coming in could find)
	s.MarkingStyle = "Parts"
	s.Width = Ring.width(set)
	s.RingWidth = s.Width
	s.LanesPerDirection = math.clamp(math.floor(tonumber(set.RingLanes) or DEFAULTS.RingLanes), 1, 6)
	s.LeftSidewalk, s.LeftBarrier, s.LeftShoulder, s.MedianType, s.MedianBarrier = false, false, false, "None", false
	s.LeftBikeLane = false
	-- (no parking, transit or HOV lanes round it)
	s.LeftParking, s.RightParking = false, false
	s.LeftTransitLane, s.RightTransitLane, s.LeftHOVLane, s.RightHOVLane = false, false, false, false
	return s
end

-- The outer radius a roundabout with settings set needs, centered at center (on the ground under it), for the roads that
-- would come in to it there (recs; ctxOf(id): their contexts, see roadContext): each where its centerline crosses that
-- circle, level with it, taking up the arc of it between where its edges cross it. Its own radius (Ring.radius), or as
-- much more as leaves room along its edge between each two neighbors for both their curb returns (Corner Radius each)
-- and 4 studs more (none overlapping, and none as wide as the circle).
function Ring.fit(center: any, set: any, recs: any, ctxOf: any): number
	local own = Ring.radius(set)
	-- (the ring's own Corner Radius, the one its corners are rounded with till a road there is given another: see
	-- TemplateRoad.shaper)
	local turn = math.max(tonumber(set.CornerRadius) or DEFAULTS.CornerRadius, 0.5)
	local level = center.Y + (tonumber(set.HeightOffset) or DEFAULTS.HeightOffset)
	local near: { any } = {}
	for id, rec in recs do
		if not rec.ramp and not rec.roundabout and #rec.points >= 2 then
			local ctx = ctxOf(id)
			if ctx and ctx.join and ctx.hp.project(center).dist < own + 600 then
				table.insert(near, ctx)
			end
		end
	end
	-- (the arcs of the circle R out the roads take up, as angles round the center: { at, lo, hi, room }; nil if one's
	-- edge misses it)
	local function arms(R: number): { any }?
		local out: { any } = {}
		for _, ctx in near do
			local h = ctx.W / 2
			local segs = ctx.pd.segs
			for i, sg in segs do
				local a = Vector3.new(sg.a.X - center.X, 0, sg.a.Z - center.Z)
				local d = Vector3.new(sg.b.X - sg.a.X, 0, sg.b.Z - sg.a.Z)
				local len = d.Magnitude
				if len > 1e-6 then
					local u = d / len
					local au = a:Dot(u)
					local disc = au * au - (a:Dot(a) - R * R)
					if disc >= 0 then
						for _, t in { -au - math.sqrt(disc), -au + math.sqrt(disc) } do
							local y = sg.a.Y + (sg.b.Y - sg.a.Y) * t / len
							-- (on this piece: from its start up to the next one's)
							if t >= 0 and (t < len or (i == #segs and t <= len)) and math.abs(y - level) <= ctx.reach + 1 then
								local p = a + u * t
								local n = Vector3.new(-u.Z, 0, u.X)
								local at = math.atan2(p.Z, p.X)
								local lo, hi = 0, 0
								for _, side in { 1, -1 } do
									local o = p + n * (side * h)
									local ou = o:Dot(u)
									local dd = ou * ou - (o:Dot(o) - R * R)
									if dd < 0 then
										return nil
									end
									local s1, s2 = -ou - math.sqrt(dd), -ou + math.sqrt(dd)
									local q = o + u * (if math.abs(s1) < math.abs(s2) then s1 else s2)
									local off = (math.atan2(q.Z, q.X) - at + math.pi) % (2 * math.pi) - math.pi
									lo, hi = math.min(lo, off), math.max(hi, off)
								end
								table.insert(out, { at = at, lo = at + lo, hi = at + hi, room = math.max(ctx.corner.radius, turn) })
							end
						end
					end
				end
			end
		end
		return out
	end
	local function fits(R: number): boolean
		local list = arms(R)
		if not list then
			return false
		end
		table.sort(list, function(x: any, y: any): boolean
			return x.at < y.at
		end)
		for k, x in list do
			local y = list[k % #list + 1]
			local gap = y.lo + (if k == #list then 2 * math.pi else 0) - x.hi
			if #list >= 2 and gap * R < x.room + y.room + 4 then
				return false
			end
		end
		return true
	end
	-- (in 8-stud steps, then back to the least whole stud that fits)
	local R = own
	while R < own + 600 and not fits(R) do
		R += 8
	end
	if R > own then
		local least = math.max(R - 7, own)
		while least < R and not fits(least) do
			least += 1
		end
		R = least
	end
	return R
end

-- Where the marks lie on a road (settings set, its lanes laneW wide) coming in to a roundabout (rset: its ring's
-- settings), in studs back from just in from its end (see buildJoined): { yield (its Yield Lines), stop (a yield line
-- at all), yieldDepth, zone (the yield line and the gap behind it, where the lines along the road stop), walk = { near,
-- far } (with walks: its crosswalk, Crosswalk Setback back, clear of the yield line), arrows (where its turn arrows are
-- laid back from, see buildJoined's turnArrows: behind the yield line, or behind the crosswalk where they wouldn't clear
-- it in front; skew = how far the road's end runs on along it per stud across; spread, where given, how much further
-- either way than that the arrows reach across the end's slant: 0 where the crosswalk slants with it, see Crosswalk
-- Path), arrowsTo (with arrows: how far back they reach), reach (how far back all of them reach) }.
function Ring.entryMarks(set: any, rset: any, laneW: number, walks: boolean, arrows: boolean, skew: number?, spread: number?): any
	local yield = rset.YieldLines or DEFAULTS.YieldLines
	local slw = tonumber(set.StopLineWidth) or DEFAULTS.StopLineWidth
	local depth = if yield == "Shark Teeth" then 2.5 else slw
	local stop = yield ~= "None"
	local zone = (if stop then depth else 0) + 0.5
	local out: any = { yield = yield, stop = stop, yieldDepth = depth, zone = zone, arrows = zone, reach = zone }
	-- (the arrows from tip to tail, behind where they're laid back from; across a slanted end, up to a lane's width more
	-- either way as well, at most where the end slants most)
	local size = math.clamp((laneW - (tonumber(set.LineWidth) or DEFAULTS.LineWidth)) * 0.55 / 3.15, 0.25, 2.5)
	local slant = math.abs(skew or 1)
	local lead = (tonumber(set.StopLineGap) or DEFAULTS.StopLineGap) + slw + 2 + (1.9 + 1.6 * slant) * size
	local across = if spread ~= nil then spread else slant * (tonumber(set.Width) or DEFAULTS.Width)
	local tip, tail = lead - 2.9 * size - across, lead + 3 * size + across
	if walks then
		local near = math.max(math.max(tonumber(rset.CrosswalkSetback) or DEFAULTS.CrosswalkSetback, 0), zone + 0.5)
		local far = near + Street.walkDepth(set)
		out.walk, out.reach = { near, far }, far
		if arrows and near < zone + tail + 1 and far > zone + tip - 1 then
			out.arrows = far
		end
	end
	if arrows then
		out.arrowsTo = out.arrows + tail
		out.reach = math.max(out.reach, out.arrowsTo)
	end
	return out
end

-- A roundabout's island (rb: see roadContext's roundabout). Raised: Island Height over the road, a curb round its
-- top (Island Curb Width, in the Curb Material) and an apron round that (Apron Width, in its own material, a little over
-- the road); Flat: none, the road all across. Cylinders standing in the road's slab (see buildGenerated's opts.slab),
-- each one's bottom a hair under the last's, so none lie in one plane. Returns the parts made.
function Ring.island(parent: any, rb: any): number
	if S.IslandStyle == "Flat" then
		return 0
	end
	local made = 0
	local top = rb.center.Y
	local function disc(name: string, radius: number, y0: number, y1: number, key: string, color: any)
		if radius < 0.1 or y1 - y0 < 0.01 then
			return
		end
		local p = finishBase(Instance.new("Part"), false)
		p.Name = name
		p.Shape = Enum.PartType.Cylinder
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		Materials.paint(p, key)
		p.Color = toColor(color)
		-- (its axis, X, up)
		p.Size = Vector3.new(y1 - y0, 2 * radius, 2 * radius)
		p.CFrame = CFrame.fromMatrix(Vector3.new(rb.center.X, (y0 + y1) / 2, rb.center.Z), Vector3.yAxis, Vector3.xAxis)
		p.Parent = parent
		made += 1
	end
	local outer = rb.inner - 0.05
	local apron = math.clamp(S.ApronWidth, 0, math.max(outer - 1, 0))
	local island = outer - apron
	local sink = math.clamp(S.Thickness - 0.05, 0.05, 0.5)
	if apron > 0.05 then
		disc("Apron", outer, top - sink, top + 0.12, "ApronMaterial", S.ApronColor)
	end
	local curb = math.clamp(S.IslandCurbWidth, 0, island)
	local h = math.max(S.IslandHeight, 0.05)
	if curb > 0.05 then
		disc("IslandCurb", island, top - sink - 0.01, top + h, "CurbMaterial", S.CurbColor)
	end
	disc("Island", island - curb, top - sink - 0.02, top + h + (if curb > 0.05 then 0.01 else 0), "IslandMaterial", S.IslandColor)
	return made
end

-- Ring road rec's shape from its waypoints (they move with it): { center (on the ground), rc (its centerline's
-- distance out to its points), sides }.
function Ring.shape(rec: any): any
	local c = Vector3.zero
	for _, p in rec.points do
		c += p
	end
	c /= math.max(#rec.points, 1)
	return { center = c, rc = if rec.points[1] then (rec.points[1] - c).Magnitude else 0, sides = #rec.points }
end

return {}
