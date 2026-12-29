--[[
	RoadsideSamples: Traffic lights at a sample crossroads, or a sign beside a sample road, on flat ground at 0 as if nothing else were
	there: for the preview windows (see LightPreview, SignPreview) and the example models (see ModelExamples). The crossroads: a main road
	along X with two lanes each way, and one more on either way in for traffic turning across the other; a side road along Z with a lane
	each way; sidewalks along both.
]]

local Config = require(script.Parent.Config)
local JunctionSites = require(script.Parent.JunctionSites)
local RoadContext = require(script.Parent.RoadContext)
local Signs = require(script.Parent.Signs)
local StopSamples = require(script.Parent.StopSamples)
local TrafficGraph = require(script.Parent.TrafficGraph)
local TrafficLights = require(script.Parent.TrafficLights)
local TramRoutes = require(script.Parent.TramRoutes)

local DEFAULTS = Config.DEFAULTS

local RoadsideSamples: any = {}

-- the two roads: what they're called in a preview's sample (see SamplePreview), how far they run either way, how wide they are, and what the
-- signs with their names say
local MAIN, SIDE = "RoadBuilderPreview", "RoadBuilderPreview1"
local MAIN_LONG, SIDE_LONG, MAIN_WIDE, SIDE_WIDE, TURN_LONG = 130, 90, 48, 26, 34
local MAIN_NAME, SIDE_NAME = "Main Street", "Oak Avenue"

RoadsideSamples.POINTS = { Vector3.new(-MAIN_LONG, 0, 0), Vector3.new(MAIN_LONG, 0, 0) }
local SIDE_POINTS = { Vector3.new(0, 0, -SIDE_LONG), Vector3.new(0, 0, SIDE_LONG) }

-- (what a road may have along it that would only be in the way of seeing what stands at the crossroads)
local OFF = {
	"MedianBarrier", "LeftBarrier", "RightBarrier", "LeftShoulder", "RightShoulder", "LeftBikeLane", "RightBikeLane", "LeftParking", "RightParking",
	"LeftTransitLane", "RightTransitLane", "LeftHOVLane", "RightHOVLane", "Platform", "Manholes", "StormDrains", "RaisedCrosswalks",
	"DiagonalCrosswalks",
}

-- Settings `set` made the main road's: the panel's look, its lanes the sample's.
function RoadsideSamples.main(set: any)
	StopSamples.plain(set)
	for _, k in OFF do
		set[k] = false
	end
	set.Style, set.TwoWay, set.LanesPerDirection, set.Width, set.MedianType = "Generated", true, 2, MAIN_WIDE, "None"
	set.LeftSidewalk, set.RightSidewalk = true, true
	set.SidewalkWidth = math.clamp(tonumber(set.SidewalkWidth) or DEFAULTS.SidewalkWidth, 6, 12)
	set.AutoIntersections, set.StopLines, set.Crosswalks = true, DEFAULTS.StopLines, DEFAULTS.Crosswalks
	set.CornerRadius, set.CrosswalkWidth = DEFAULTS.CornerRadius, DEFAULTS.CrosswalkWidth
end

-- The side road, given the main one's settings: as SamplePreview's `others`.
function RoadsideSamples.others(set: any): { any }
	local side = table.clone(set)
	side.LanesPerDirection, side.Width = 1, SIDE_WIDE
	return { { points = table.clone(SIDE_POINTS), settings = side } }
end

-- The main road's turn lanes, one each way in for those turning across the other way (see RoadJoins for how they're kept).
function RoadsideSamples.turns(set: any): any
	local lhd = set.DriveOn == "Left"
	local out = {}
	for _, way in { "+", "-" } do
		out[SIDE .. "#1" .. way] = {
			left = if lhd then 0 else 1, right = if lhd then 1 else 0, arrows = true, length = TURN_LONG, style = "Added Lanes",
		}
	end
	return out
end

-- (the ground's stand-in, for what a ray down onto it meets)
local ground: any = nil

-- Rays down on `parts` where they stand, over flat ground at 0 (see StopSites.rays, which finds what's in the place).
local function raysOn(parts: { any }): any
	if not ground then
		ground = Instance.new("Part")
		ground.Name = "Baseplate"
	end
	local boxes = {}
	for _, p in parts do
		if p.CanCollide then
			local cf, h = p.CFrame, p.Size / 2
			local x, y, z, at = cf.XVector, cf.YVector, cf.ZVector, cf.Position
			local rx = math.abs(x.X) * h.X + math.abs(y.X) * h.Y + math.abs(z.X) * h.Z
			local rz = math.abs(x.Z) * h.X + math.abs(y.Z) * h.Y + math.abs(z.Z) * h.Z
			table.insert(boxes, { p = p, x0 = at.X - rx, x1 = at.X + rx, z0 = at.Z - rz, z1 = at.Z + rz })
		end
	end
	-- (how far below q part p is met, no further than `far`; nil: it isn't, or q is in it)
	local function meets(p: any, q: any, far: number): number?
		local o, d, h = p.CFrame:PointToObjectSpace(q), p.CFrame:VectorToObjectSpace(Vector3.new(0, -1, 0)), p.Size / 2
		local t0, t1 = -math.huge, far
		-- (where a + v * t is no more than most, for the t it's left with)
		local function under(a: number, v: number, most: number)
			if math.abs(v) < 1e-9 then
				t1 = if a > most + 1e-6 then -math.huge else t1
			elseif v > 0 then
				t1 = math.min(t1, (most - a) / v)
			else
				t0 = math.max(t0, (most - a) / v)
			end
		end
		for _, axis in { "X", "Y", "Z" } do
			local a, v, most = (o :: any)[axis], (d :: any)[axis], (h :: any)[axis]
			under(a, v, most)
			under(-a, -v, most)
		end
		if p:IsA("WedgePart") then
			under(o.Y * h.Z - o.Z * h.Y, d.Y * h.Z - d.Z * h.Y, 0)
		end
		return if t0 <= t1 and t0 > 0 then t0 else nil
	end
	return {
		down = function(q: any, far: number): (number?, any)
			local best, what: any = nil, nil
			for _, b in boxes do
				if q.X >= b.x0 and q.X <= b.x1 and q.Z >= b.z0 and q.Z <= b.z1 then
					local t = meets(b.p, q, far)
					if t and (not best or t < best) then
						best, what = t, b.p
					end
				end
			end
			if best then
				return q.Y - best, what
			elseif q.Y >= 0 and q.Y <= far then
				return 0, ground
			end
			return nil, nil
		end,
		over = function(): any
			return nil
		end,
	}
end

-- What stands on a sample is laid on (see AddOnBuild's own): recs ({ [id] = record }): its roads; built (optional): them as built (see
-- Network.buildNetwork); without, there's only the ground.
function RoadsideSamples.world(recs: any, built: { any }?): any
	local W: any = { recs = recs, R = TramRoutes.new(recs), lines = {}, sample = true }
	local sites: any = nil
	function W.sites(): { any }
		sites = sites or TrafficGraph.sites(recs, {}, nil)
		return sites
	end
	function W.site(rec: any): any
		return JunctionSites.at(W.sites(), rec.points[1])
	end
	-- (the highest road or sidewalk at a spot, as they're laid on the flat: see StopSites.world)
	W.G = {
		at = function(q: any, _: number): (number?, any, boolean)
			local best: number?, paved = nil, false
			for id in recs do
				local ctx = W.R.ctx(id)
				local pr = ctx.hp.project(q)
				local out, ends = math.abs(pr.lateral), pr.s <= 0.01 or pr.s >= ctx.hp.total - 0.01
				local on = out <= ctx.W / 2 + 0.01
				local walk = if ctx.sidewalk and ctx.sidewalk[if pr.lateral > 0 then 1 else -1] then tonumber(ctx.sidewalkW) or 0 else 0
				if out <= ctx.W / 2 + (if on then 0.01 else walk) and not (ends and pr.dist > out + 0.01) then
					local top = RoadContext.surfaceHeight(ctx, q) + (if on then 0 else tonumber(ctx.rec.settings.CurbHeight) or 0)
					if on == paved and (not best or top > best) or (on and not paved) then
						best, paved = top, on
					end
				end
			end
			return best, nil, paved
		end,
		ground = function(): number
			return 0
		end,
	}
	function W.G.paved(q: any): boolean
		local _, _, paved = W.G.at(q, q.Y)
		return paved
	end
	local parts = {}
	for _, b in built or {} do
		for _, d in b.model:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(parts, d)
			end
		end
	end
	local rays = raysOn(parts)
	function W.rays(): any
		return rays
	end
	return W
end

-- The crossroads' world, settings `set` the main road's (see main); target, built (optional): that road's record and both as built, where a
-- preview has them.
function RoadsideSamples.crossroads(set: any, target: any?, built: { any }?): any
	local side = RoadsideSamples.others(set)[1]
	local main = if target
		then table.clone(target)
		else { id = MAIN, points = table.clone(RoadsideSamples.POINTS), settings = Config.RAIL.forRoad(set), turns = RoadsideSamples.turns(set) }
	main.traffic = { name = MAIN_NAME }
	return RoadsideSamples.world({
		[main.id] = main,
		[SIDE] = { id = SIDE, points = side.points, settings = Config.RAIL.forRoad(side.settings), traffic = { name = SIDE_NAME } },
	}, built)
end

-- Traffic lights with settings `set` at the crossroads of world W: their Model, and what's said of them.
function RoadsideSamples.lights(W: any, set: any): (any, any)
	local model, stats = TrafficLights.build({
		id = "RoadBuilderPreviewLights", kind = "light", name = "Traffic Lights", points = { Vector3.zero }, on = { MAIN, SIDE },
		settings = TrafficLights.settings(set),
	}, W)
	if not model then
		error(tostring(stats), 0)
	end
	return model, stats
end

-- Sign `what` beside road `host` of world W, as a click at `at` would put it there: its Model, and where it stands.
function RoadsideSamples.sign(W: any, what: string, host: string, at: any, set: any): (any, any)
	local rec: any = {
		id = "RoadBuilderPreviewSign", kind = "sign", name = what, host = host, points = { at }, settings = Signs.settings(what, set),
	}
	local model, why = Signs.build(rec, W)
	if not model then
		error(tostring(why), 0)
	end
	return model, rec.points[1]
end

return RoadsideSamples
