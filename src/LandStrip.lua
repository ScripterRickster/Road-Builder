--[[
	LandStrip: What Ground Under Roads does with the panel's settings, for the top of Land's list (see Places): a cut through the ground across the road, with
	a hill on one side of it and a dip on the other. Leave It: the hill comes over the road, grass and all. Keep It Off The Road: it's cut away there, and no
	blades beside it. Fit It To The Road: that, and the dip filled up. In the colors the place's terrain has, as wide, deep and steep as set; what's filled up is
	a little lighter than the ground that was there, and a dotted line shows where that lay before. The road is the panel's own, its lines and all, seen from its
	end. A piece leads to its fields at a click (see StripSheet).
]]

local Config = require(script.Parent.Config)
local RoadStrip = require(script.Parent.RoadStrip)
local StripSheet = require(script.Parent.StripSheet)

local S = Config.S
local GROUND = Config.GROUND
local toColor = Config.toColor

local LandStrip: any = {}

-- how high the picture is, how far down the road's top lies, how far the hill rises over it (and the dip lies under it); how high the rock at the bottom is
local HIGH, TOP, RISE, ROCK = 60, 31, 20, 5
-- the most pixels to a stud; how much of the width the road and the strips beside it take at the most; how thick the grass is
local MOST, PART, GRASS = 2.6, 0.54, 4
-- (the hill of the Terrain Preview is as high, in studs: higher than Most To Cut Or Fill, it's left)
local HILL = 8
local PAGE = "Terrain"
local COLORS = {
	"RoadColor", "CenterColor", "MarkingColor", "SidewalkColor", "CurbColor", "MedianColor", "BarrierColor", "RailColor", "ShoulderColor",
	"BikeLaneColor", "ParkingColor", "TransitColor", "HOVColor",
}

local function shade(color: any, by: number): any
	return Color3.new(math.min(color.R * by, 1), math.min(color.G * by, 1), math.min(color.B * by, 1))
end
-- (the place's own color for a material)
local function ground(material: string): any
	local ok, color = pcall(function(): any
		return workspace.Terrain:GetMaterialColor((Enum.Material :: any)[material])
	end)
	return if ok and color then color else Color3.fromRGB(106, 127, 63)
end
local function studs(n: number): string
	return string.format("%g stud%s", n, if n == 1 then "" else "s")
end

local function draw(sheet: any, w: number): { string }
	local r = RoadStrip.measured()
	local generated = S.Style == "Generated"
	if not generated then
		r.paint, r.lo, r.hi = { r.paint[1] }, -S.Width / 2, S.Width / 2
	end
	local asked = GROUND.asked(S)
	local fit = S.GroundMode == GROUND.MODES[3]
	-- (further off than it may be moved: it's left)
	local left = asked and S.GroundMost < HILL
	local works = asked and not left
	local beside = if works then S.GroundBeside else 6
	local px = math.min(MOST, PART * w / (r.hi - r.lo + 2 * beside))
	local cx = math.round(w / 2 - (r.hi + r.lo) / 2 * px)
	local x0, x1 = cx + math.round(r.lo * px), cx + math.round(r.hi * px)
	local strip, sink = math.round(beside * px), math.max(GROUND.SINK * px, 1)

	-- how high the ground is at each pixel across, over the road's top: as it was, as it is; and what's there: 0: as it was, 1: under the road, 2: beside it,
	-- 3: a slope
	local was, now, zone = {}, {}, {}
	local reach = (x1 - x0) / 2 + 6 * px
	for x = 0, w do
		local z = x - (x0 + x1) / 2
		local before = -RISE * math.sin(math.clamp(z / reach, -1, 1) * math.pi / 2)
		-- (not quite level further out)
		before += 1.5 * math.sin(z / 23) * math.clamp((math.abs(z) - reach) / 20, 0, 1)
		local after, what = before, 0
		if works then
			local off = math.max(x0 - x, x - x1, 0)
			local out = math.max(off - strip, 0) / math.max(S.GroundSlope, 0.1)
			after = math.min(before, out - sink)
			if fit then
				after = math.max(after, -sink - out)
			end
			if off <= strip then
				-- (what lies well under it isn't touched)
				what = if after > -sink - 3 * px then (if off > 0 then 2 else 1) else 0
			elseif math.abs(after - before) > 0.3 then
				what = 3
			end
		end
		was[x], now[x], zone[x] = before, after, what
	end

	-- the ground, in columns: rock, earth, what's filled up; what's on top of it lies over their steps
	local earth = ground("Ground")
	sheet.box(0, HIGH - ROCK, w, HIGH, ground("Rock"))
	local function columns(top: (number) -> number?, bottom: (number) -> number, color: any)
		local from, a, b = 0, nil :: number?, 0
		for x = 0, w do
			local t = if x < w then top(x) else nil
			local u, v = if t then math.round(t) else nil, if t then math.round(bottom(x)) else 0
			if u ~= a or v ~= b then
				if a and b > a then
					sheet.box(from, a, x, b, color)
				end
				from, a, b = x, u, v
			end
		end
	end
	columns(function(x: number): number?
		return TOP - math.min(was[x], now[x]) + 1.5
	end, function(): number
		return HIGH - ROCK
	end, earth)
	columns(function(x: number): number?
		return if now[x] > was[x] + 0.5 then TOP - now[x] + 1 else nil
	end, function(x: number): number
		return math.min(TOP - was[x] + 2, HIGH - ROCK)
	end, shade(earth, 1.35))

	-- what it's covered with: strokes end to end, each as long as keeps to the curve
	local under = if S.GroundUnder == GROUND.UNDER[1] then GROUND.BLADES.Grass else S.GroundUnder
	local covers: any = {
		[0] = { ground("Grass") }, [1] = { ground(under), S.GroundDepth * px },
		[2] = { ground(if S.GroundStrip == GROUND.STRIPS[1] then under else S.GroundStrip), S.GroundDepth * px },
		[3] = { ground(if S.GroundSlopeAs == GROUND.SLOPES[1] then "Grass" else S.GroundSlopeAs) },
	}
	for what = 1, 2 do
		columns(function(x: number): number?
			return if zone[x] == what then TOP - now[x] else nil
		end, function(x: number): number
			-- (running out where the ground falls away from the road)
			return math.min(TOP - now[x] + math.max(covers[what][2] * (1 - math.max(-sink - now[x], 0) / (3 * px)), GRASS), HIGH - ROCK)
		end, covers[what][1])
	end
	local from = 0
	while from < w do
		local to = from + 1
		while to < w and zone[to + 1] == zone[from + 1] and to - from < 60 do
			local straight = true
			for x = from + 1, to do
				straight = straight and math.abs(now[from] + (now[to + 1] - now[from]) * (x - from) / (to + 1 - from) - now[x]) < 0.2
			end
			if not straight then
				break
			end
			to += 1
		end
		sheet.bar(from, TOP - now[from] + GRASS / 2, to, TOP - now[to] + GRASS / 2, GRASS, covers[zone[math.min(from + 1, w)]][1])
		from = to
	end

	-- the road, seen from its end: its slab, its sidewalks, what stands on it, its paint
	local road, deep = toColor(S.RoadColor), math.max(math.round(S.Thickness * px), 4)
	local half = S.Width / 2
	local r0, r1 = cx - math.round(half * px), cx + math.round(half * px)
	local curb = math.max(math.round(S.CurbHeight * px), 1)
	if r.lo < -half then
		sheet.box(x0, TOP - curb, r0, TOP + deep, toColor(S.SidewalkColor))
	end
	if r.hi > half then
		sheet.box(r1, TOP - curb, x1, TOP + deep, toColor(S.SidewalkColor))
	end
	-- (in two parts beside an open median)
	local first, second = r.paint[1], r.paint[2]
	local open = first.hi - first.lo < S.Width - 1e-3 and second ~= nil and not second.line
	for _, p in if open then { first, second } else { { lo = -half, hi = half } } do
		sheet.box(cx + math.round(p.lo * px), TOP, cx + math.round(p.hi * px), TOP + deep, road)
		sheet.box(cx + math.round(p.lo * px), TOP, cx + math.round(p.hi * px), TOP + 1, shade(road, 1.7))
	end
	for k, p in r.paint do
		local a, b = cx + p.lo * px, cx + p.hi * px
		if k == 1 or p.dots or p.bars or p.hi <= p.lo then
			continue
		elseif p.stands then
			sheet.box(a, TOP - math.max(math.round(3 * px), 3), math.max(b, a + 2), TOP, p.color)
		elseif p.lo >= half - 1e-3 or p.hi <= 1e-3 - half then
			continue
		elseif p.line then
			local wide = math.max(math.round(b - a), 2)
			sheet.box((a + b - wide) / 2, TOP, (a + b + wide) / 2, TOP + 2, p.color)
		elseif p.sides then
			sheet.box(a, TOP - curb, b, TOP, p.color)
		else
			sheet.box(a, TOP, b, TOP + 1, p.color)
		end
	end

	-- blades where grass grows (none on leafy grass), and where the ground lay before
	local blade = shade(ground("Grass"), 1.3)
	for k = 1, math.floor(w / 4) - 1 do
		local x = math.round(k * 4 + 1.6 * math.sin(k * 2.4))
		local on = zone[x] == 0 or (zone[x] == 3 and S.GroundSlopeAs == GROUND.SLOPES[1])
		-- (not through the road, where the ground lies under it)
		if on and (x < x0 - 1 or x > x1 or now[x] > 2) then
			local high = 2 + k % 3
			sheet.box(x, TOP - now[x] - high, x + 1, TOP - now[x] + 1, blade)
		end
	end
	if works then
		local dots = blade:Lerp(sheet.back, 0.35)
		for x = 2, w - 3, 5 do
			if math.abs(was[x] - now[x]) > 3 then
				sheet.box(x, TOP - was[x], x + 2, TOP - was[x] + 1, if was[x] > now[x] then dots else shade(earth, 0.6))
			end
		end
	end

	-- what's pointed at
	sheet.piece({ name = "Ground", page = PAGE, fields = { "Ground Under Roads" }, says = "Ground Under Roads: " .. S.GroundMode, x0 = 0, y0 = 0, x1 = w, y1 = HIGH })
	if works then
		for _, side in { -1, 1 } do
			local edge = if side < 0 then x0 else x1
			local a, b = edge + side * strip, edge
			sheet.piece({
				name = "Strip Beside It", page = PAGE, fields = { "Strip Beside It", "How Far Beside It (studs)" },
				says = string.format("Beside it, %s wide: %s", studs(S.GroundBeside), if S.GroundStrip == GROUND.STRIPS[1] then S.GroundUnder else S.GroundStrip),
				x0 = math.min(a, b), y0 = 0, x1 = math.max(a, b), y1 = HIGH,
			})
			local far = a
			while far > 0 and far < w and zone[far + side] == 3 do
				far += side
			end
			if math.abs(far - a) > 3 then
				sheet.piece({
					name = "Slope", page = PAGE, fields = { "Side Slope (studs out for 1 up)", "Slopes Made Of" },
					says = string.format("Slope, %s out for 1 up: %s", studs(S.GroundSlope), S.GroundSlopeAs),
					x0 = math.min(a, far), y0 = 0, x1 = math.max(a, far), y1 = HIGH,
				})
			end
		end
		sheet.piece({
			name = "Under The Road", page = PAGE, fields = { "Under And Beside It", "How Deep (studs)" },
			says = string.format("Under it, %s deep: %s", studs(S.GroundDepth), S.GroundUnder), x0 = x0, y0 = TOP + deep, x1 = x1, y1 = HIGH,
		})
	end
	sheet.piece({ name = "Road", page = PAGE, fields = { "Ground Under Roads" }, says = "Ground Under Roads: " .. S.GroundMode, x0 = x0, y0 = 0, x1 = x1, y1 = TOP + deep })

	if not asked then
		return { "Leave It: the ground stays, over the road too", "Leave It: the ground stays as it is" }
	elseif left then
		return { S.GroundMode .. ": a hill this high stays (Most To Cut Or Fill)", "This hill stays: see Most To Cut Or Fill" }
	end
	local slopes = string.format("slopes %g to 1", S.GroundSlope)
	return {
		string.format("%s: %s, %s", S.GroundMode, if fit then "cut and filled" else "cut away over it", slopes), S.GroundMode .. ": " .. slopes, S.GroundMode,
	}
end

-- Lays the strip in `parent` (see StripSheet.lay, RoadStrip.lay).
function LandStrip.lay(ui: any, parent: any, open: (page: string, fields: any?) -> ()): any
	return StripSheet.lay(ui, parent, open, { name = "LandStrip", high = HIGH, colors = COLORS, draw = draw })
end

return LandStrip
