--[[
	OwnStops: Models of your own at stops (see OwnModels): how big they are, for where a stop goes (see StopSites), and building
	them there (see Stops): a whole station, tram stop or bus stop standing as one model (whole); a platform (floor) and a
	station's roof (roof), swept along the platform's line; and its building (building), behind a platform.

	A platform's and a roof's left side (-X, looking the way its pivot's front faces) is the one toward the track. A platform's
	floor is the top of its widest part; its lowest parts go down to the ground. With RoadPivot its pivot is on its edge by the
	track, on its floor; a roof's is on the platform's floor, in its middle; a whole station's or stop's is at the middle of its
	front (by the track, or the road), on the ground; a building's at the middle of its front, on its floor.
]]

local Config = require(script.Parent.Config)
local OwnModels = require(script.Parent.OwnModels)
local Rails = require(script.Parent.Rails)
local TemplateAnalysis = require(script.Parent.TemplateAnalysis)

local toColor = Config.toColor
local bounds = TemplateAnalysis.bounds

local OwnStops: any = {}

-- how far off the platform's edge a roof keeps on its track's side; how much floor lies between a platform and its building (the
-- wires' masts stand on it)
local INSIDE, GAP = 0.5, 2.2
OwnStops.GAP = GAP

local KIND = { Station = "Station", ["Tram Stop"] = "TramStop", ["Bus Stop"] = "BusStop" }

-- The model that's all of stop `what`, with settings `set`; nil: it's built from its pieces.
function OwnStops.whole(what: string, set: any): any
	return OwnModels.of(KIND[what], set)
end

-- (how high a template's strip or repeat is that stands upright)
local function heightOf(s: any): number
	return if s.yAxis == 1 then s.size.X elseif s.yAxis == 2 then s.size.Y else s.size.Z
end

-- Where repeat r of a template stands on the ground: its middle across, how wide that is, and how high over it (0: on it).
local function footOf(r: any): (number, number, number)
	if not r.isModel then
		return r.x, r.hi - r.lo, if r.size and r.yAxis then r.top - heightOf(r) else 0
	end
	local at = CFrame.new(r.x, r.y, 0) * r.rot * r.base:GetPivot():Inverse()
	local x, wide, low = r.x, 1, math.huge
	for _, p in r.base:GetDescendants() do
		if p:IsA("BasePart") then
			local lo, hi = bounds(at * p.CFrame, p.Size)
			if lo.Y < low - 0.05 then
				x, wide, low = (lo.X + hi.X) / 2, hi.X - lo.X, lo.Y
			end
		end
	end
	return x, wide, low
end

-- Where a swept model of your own lies across: its strips and repeats, how far left and right they reach, their lowest point.
local function spread(tpl: any): (number, number, number)
	local lo, hi, low = math.huge, -math.huge, math.huge
	for _, list in { tpl.strips, tpl.repeats } do
		for _, s in list do
			lo, hi = math.min(lo, s.lo), math.max(hi, s.hi)
			if s.isModel then
				-- (a Model beside what's swept has the feet, maybe; where all of them are Models, their pivots say where the ground is)
				local _, _, foot = footOf(s)
				low = if #tpl.strips > 0 then math.min(low, foot) else low
			elseif s.size and s.yAxis then
				low = math.min(low, s.top - heightOf(s))
			end
		end
	end
	return lo, hi, if low < math.huge then low else 0
end

-- The platform of your own settings `set` have: { own, tpl, edge (its side by the track), top (its floor), low (its lowest), wide,
-- look (the part its floor is) }; nil: the built-in one.
function OwnStops.floor(set: any): any
	local own = OwnModels.of("Platform", set)
	if not own then
		return nil
	end
	if not own.floor then
		local tpl = OwnModels.sweep(own)
		local widest: any = nil
		for _, list in { tpl.strips, tpl.repeats } do
			for _, s in list do
				local more = if widest then (s.hi - s.lo) - (widest.hi - widest.lo) else 1
				if more > 0.01 or (more > -0.01 and s.top > widest.top) then
					widest = s
				end
			end
		end
		local lo, hi, low = spread(tpl)
		local edge, top = if own.pivoted then 0 else lo, if own.pivoted then 0 else widest.top
		own.floor = {
			own = own, tpl = tpl, edge = edge, top = top, low = low - top, wide = math.max(hi - edge, 0.5),
			look = if widest.isModel then widest.base:FindFirstChildWhichIsA("BasePart", true) else widest.base,
		}
	end
	return own.floor
end

-- Points `line` the other way round.
local function reversed(line: { any }): { any }
	local out = table.create(#line)
	for i = #line, 1, -1 do
		table.insert(out, line[i])
	end
	return out
end

-- Template tpl along platform p's line, moved `out` across and `up`: along the way that has the track on its left. down
-- (optional): how far below the floor its lowest strips (within a foot of `low`) go. Returns the part count.
local function sweep(parent: any, p: any, tpl: any, out: number, up: number, low: number?, down: number?): number
	local strips, repeats = {}, {}
	for _, s in tpl.strips do
		local one = OwnModels.moved(s, out, up)
		one.whole = true
		for _, c in { one, table.unpack(one.row or {}) } do
			-- (a plain block, upright: longer downward)
			local bottom = if c.thicken then c.top - heightOf(c) else math.huge
			if low and down and bottom <= low + OwnModels.FOOT and -down < bottom then
				local h, size = c.top + down, c.size
				c.size = Vector3.new(if c.yAxis == 1 then h else size.X, if c.yAxis == 2 then h else size.Y, if c.yAxis == 3 then h else size.Z)
				c.base = c.base:Clone()
				c.base.Size = c.size
				c.y = c.top - h / 2
			end
		end
		table.insert(strips, one)
	end
	-- (what repeats goes down there too, on its feet)
	local more = if low and down then down + low else 0
	for _, r in tpl.repeats do
		local c = if low and more > 0.05 then OwnModels.footed(r, low - up, more) else table.clone(r)
		c.x, c.lo, c.hi, c.y, c.top = r.x + out, r.lo + out, r.hi + out, c.y + up, r.top + up
		table.insert(repeats, c)
	end
	local line = if p.x1 > p.x0 then p.line else reversed(p.line)
	return Rails.sweep(parent, line, false, strips, true, { repeats = repeats, length = tpl.length })
end

-- (where platform p starts and ends across, out from the line's middle along the way sweep goes: the track on its left)
local function span(p: any): (number, number)
	local e = if p.x1 > p.x0 then 1 else -1
	return e * p.x0, e * p.x1
end

-- Platform f (see floor) into parent under p (see StopSites). Returns the part count.
function OwnStops.platform(parent: any, p: any, f: any): number
	local near = span(p)
	return sweep(parent, p, f.tpl, near - f.edge, -f.top, f.low, if p.columns then nil else p.down)
end

-- What of a platform (a ramp, say) goes with its floor painted as that is.
function OwnStops.paint(part: any, f: any)
	part.Material, part.Color = f.look.Material, f.look.Color
	part.MaterialVariant = f.look.MaterialVariant
end

-- The roof of your own `own` over platform p, into parent. Returns the part count, and where along the line ({ d, x (across),
-- half, deep }) something of it stands on the floor.
function OwnStops.roof(parent: any, p: any, own: any, total: number): (number, { any })
	local tpl = OwnModels.sweep(own)
	local lo, hi = spread(tpl)
	local near, far = span(p)
	local out = (near + far) / 2 - (if own.pivoted then 0 else (lo + hi) / 2)
	-- (never out over the track)
	out = math.max(out, near + INSIDE - lo)
	local stands = {}
	for _, r in tpl.repeats do
		local x, wide, low = footOf(r)
		if low < 1 then
			-- (where emitBarrier puts them)
			local spacing, phase = r.spacing, r.phase
			if (r.inner or r.follows) and math.abs(total / (math.max(1, math.round(total / spacing)) * spacing) - 1) > 0.08 then
				if r.follows then
					continue
				end
				spacing /= r.inner
				phase %= spacing
			end
			local count = math.max(1, math.round(total / spacing))
			for k = 0, if r.ends then count else count - 1 do
				local s = (phase + k * spacing) * total / (count * spacing)
				s = if r.ends then math.clamp(s, r.back, math.max(total - r.front, r.back)) else s
				table.insert(stands, {
					d = if p.x1 > p.x0 then s else total - s, x = (if p.x1 > p.x0 then 1 else -1) * (x + out), half = 0.8, deep = math.min(wide, 2),
				})
			end
		end
	end
	return sweep(parent, p, tpl, out, 0), stands
end

-- The building of your own `own`, standing at b (see StopSites.station: { frame (the middle of its front, on the floor, its front
-- -z), long, deep, back (how far the floor under it reaches in under the platform's), down (how far that goes down) }), into
-- parent. Returns the part count.
function OwnStops.building(parent: any, own: any, b: any, color: any, material: any): number
	local base: any = Instance.new("Part")
	base.Name = "StationFloor"
	base.Anchored = true
	base.TopSurface, base.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	base.Color, base.Material = toColor(color), material
	local long, deep = b.long + 1, b.deep + b.back + GAP + 0.5
	-- (a hair under the platform's floor, where it reaches in under that)
	base.Size = Vector3.new(long, b.down, deep)
	base.CFrame = b.frame * CFrame.new(0, -0.03 - b.down / 2, deep / 2 - b.back - GAP)
	base.Parent = parent
	local _, made = OwnModels.stand(parent, own, b.frame * CFrame.new(0, -0.03, 0) * OwnModels.byFront(own))
	return made + 1
end

return OwnStops
