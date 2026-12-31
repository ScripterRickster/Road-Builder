--[[
	CityPreview: The small map on the Import City tab: what's to be built of a place (a CityPlan, see CityRoads), drawn from above: each road as wide as
	it would be, in the color of its kind, as on a paper map (COLORS), roundabouts, railways, tram lines, traffic lights, bus stops, what can't be built as
	red dots, and a black bar in the corner to tell how big it all is. pixels(plan, made) works the picture out, with nothing of Studio's in it (made: what
	the plan was made from, see CityRoads.plan: how its roads bend; without it they go straight from point to point); draw(plan, image, made) puts it in
	the EditableImage the tab shows; words(plan) says what its colors are, and how long a player walks. Nothing is downloaded or uploaded for it.
]]

local Config = require(script.Parent.Config)

local AssetService = Config.AssetService

local CityPreview: any = {}

-- how many pixels it is across, and how many studs a second a player walks (Roblox's own)
local SIZE, WALK = 480, 16
CityPreview.SIZE = SIZE

-- The colors: by OSM's highway=... (those not here: a small street's), what they're called in words(), and which are drawn over which (the higher).
local GROUND, EDGE, BAR = { 232, 238, 222 }, { 150, 154, 146 }, { 20, 20, 20 }
local BAD, RAIL, TRAM, LIGHT, STOP = { 220, 38, 38 }, { 82, 82, 92 }, { 128, 66, 150 }, { 24, 120, 72 }, { 40, 72, 190 }
local BIG = { color = { 98, 134, 214 }, said = "Blue: motorways", rank = 4 }
local MAIN = { color = { 246, 160, 70 }, said = "Orange: main roads", rank = 3 }
local MIDDLE = { color = { 250, 216, 98 }, said = "Yellow: other through roads", rank = 2 }
local SMALL = { color = { 255, 255, 255 }, said = "White: small streets", rank = 1 }
local BACK = { color = { 206, 208, 202 }, said = "Gray: driveways, alleys and parking lots", rank = 0 }
CityPreview.COLORS = {
	motorway = BIG, trunk = BIG, primary = MAIN, secondary = MIDDLE, tertiary = MIDDLE, service = BACK, track = BACK, pedestrian = BACK,
}

local function kindOf(class: any): any
	return CityPreview.COLORS[string.gsub(tostring(class), "_link$", "")] or SMALL
end

-- Draws a line r pixels wide to each side from x0, y0 to x1, y1 (a dot, where that's one place), its ends round and its edges soft.
local function line(px: buffer, x0: number, y0: number, x1: number, y1: number, r: number, color: { number })
	local dx, dy = x1 - x0, y1 - y0
	local long = dx * dx + dy * dy
	-- (along the way it runs most, and at each step the pixels across it)
	local flat = math.abs(dx) >= math.abs(dy)
	local a0, a1 = if flat then x0 else y0, if flat then x1 else y1
	local b0, slope = if flat then y0 else x0, if long < 1e-6 then 0 elseif flat then dy / dx else dx / dy
	local across = (r + 1) * math.sqrt(1 + slope * slope)
	local whole = bit32.bor(color[1], bit32.lshift(color[2], 8), bit32.lshift(color[3], 16), bit32.lshift(255, 24))
	local inner, outer = math.max(r - 0.5, 0) ^ 2, (r + 0.5) ^ 2
	for a = math.max(math.floor(math.min(a0, a1) - r - 1), 0), math.min(math.ceil(math.max(a0, a1) + r + 1), SIZE - 1) do
		local mid = b0 + (math.clamp(a, math.min(a0, a1), math.max(a0, a1)) - a0) * slope
		for b = math.max(math.floor(mid - across), 0), math.min(math.ceil(mid + across), SIZE - 1) do
			local x, y = if flat then a else b, if flat then b else a
			local t = if long < 1e-6 then 0 else math.clamp(((x - x0) * dx + (y - y0) * dy) / long, 0, 1)
			local ex, ey = x - x0 - t * dx, y - y0 - t * dy
			local d = ex * ex + ey * ey
			if d <= inner then
				buffer.writeu32(px, (y * SIZE + x) * 4, whole)
			elseif d < outer then
				-- (at its edge: a part of what's there)
				local much, o = math.min(r + 0.5 - math.sqrt(d), 1), (y * SIZE + x) * 4
				for k = 0, 2 do
					buffer.writeu8(px, o + k, math.round(buffer.readu8(px, o + k) * (1 - much) + color[k + 1] * much))
				end
			end
		end
	end
end

-- How long the bar is, in studs: about a fifth of the way across, a round number.
local function barOf(plan: any): number
	local best = 10
	for _, n in { 20, 50, 100, 200, 500, 1000 } do
		best = if n <= plan.size / 4 then n else best
	end
	return best
end

-- The picture of `plan`: SIZE by SIZE pixels, four bytes each (red, green, blue, 255), from its north west corner, row by row.
function CityPreview.pixels(plan: any, made: any?): buffer
	local bends: { [any]: any } = {}
	for _, R in if made then made.roads else {} do
		if R.plan then
			bends[R.plan] = R.curve
		end
	end
	local px = buffer.create(SIZE * SIZE * 4)
	for o = 0, SIZE * SIZE * 4 - 4, 4 do
		buffer.writeu32(px, o, bit32.bor(GROUND[1], bit32.lshift(GROUND[2], 8), bit32.lshift(GROUND[3], 16), bit32.lshift(255, 24)))
	end
	local scale = SIZE / plan.size
	-- (a point of the plan's, { x, y, z }, or of a bend, { x, z })
	local function at(p: any): (number, number)
		return SIZE / 2 + p[1] * scale, SIZE / 2 + (p[3] or p[2]) * scale
	end
	-- Draws a line through points (joined up again where it's a loop): a straight in one go, however many of them lie on it, as where two pieces
	-- meet their soft edges add up.
	local function along(points: { any }, closed: any, r: number, color: { number }, dashes: number?)
		local function piece(a: any, b: any)
			local x0, y0, dx, dy = a[1], a[2], b[1] - a[1], b[2] - a[2]
			local long = math.sqrt(dx * dx + dy * dy)
			for s = 0, if dashes then long else 0, 2 * (dashes or 1) do
				local f, g = s / math.max(long, 1e-6), if dashes then math.min((s + dashes) / math.max(long, 1e-6), 1) else 1
				line(px, x0 + dx * f, y0 + dy * f, x0 + dx * g, y0 + dy * g, r, color)
			end
		end
		local run = { { at(points[1]) } }
		for i = 2, #points + (if closed then 1 else 0) do
			local p = { at(points[(i - 1) % #points + 1]) }
			local a, bent = run[1], #run > 40
			local dx, dy = p[1] - a[1], p[2] - a[2]
			local long = math.max(math.sqrt(dx * dx + dy * dy), 1e-6)
			for k = 2, #run do
				bent = bent or math.abs((run[k][1] - a[1]) * dy - (run[k][2] - a[2]) * dx) / long > 0.3
			end
			if bent then
				piece(a, run[#run])
				run = { run[#run] }
			end
			table.insert(run, p)
		end
		piece(run[1], run[#run])
	end
	-- everything that's driven on: { points, closed, how wide (pixels to each side), kind }, the small ones first
	local list = {}
	for n, some in { plan.roads, plan.ramps } do
		for _, r in some do
			local kind = if n == 2 then kindOf(if r.class then r.class else "motorway") else kindOf(r.class)
			table.insert(list, {
				points = bends[r] or r.points, closed = r.closed, r = math.max((r.set.Width or 24) / 2 * scale, 1.5), kind = kind, n = #list,
			})
		end
	end
	for _, r in plan.rings do
		local points, out = {}, r.set.RoundaboutRadius or 40
		local wide = math.min(12 * (r.set.RingLanes or 1) + 6, out)
		for k = 0, 23 do
			local a = k * math.pi / 12
			points[k + 1] = { r.center[1] + (out - wide / 2) * math.cos(a), 0, r.center[3] + (out - wide / 2) * math.sin(a) }
		end
		table.insert(list, { points = points, closed = true, r = math.max(wide / 2 * scale, 1.5), kind = MIDDLE, n = #list })
	end
	table.sort(list, function(a: any, b: any): boolean
		if a.kind.rank ~= b.kind.rank then
			return a.kind.rank < b.kind.rank
		end
		return a.n < b.n
	end)
	for _, r in list do
		along(r.points, r.closed, r.r + 1.2, EDGE)
		Config.breathe()
	end
	for _, r in list do
		along(r.points, r.closed, r.r, r.kind.color)
		Config.breathe()
	end
	for _, r in plan.tracks do
		along(r.points, nil, 2.4, RAIL)
		along(r.points, nil, 1.2, GROUND, 6)
	end
	for _, r in plan.trams do
		along(r.points, nil, 1.2, TRAM)
	end
	for k, some in { plan.stops, plan.lights } do
		for _, one in some do
			local x, y = at(one.at)
			line(px, x, y, x, y, 4.5, SMALL.color)
			line(px, x, y, x, y, 3.2, if k == 1 then STOP else LIGHT)
		end
	end
	for _, one in plan.left do
		if one.bad then
			local x, y = at(one.at)
			line(px, x, y, x, y, 7, SMALL.color)
			line(px, x, y, x, y, 5.5, BAD)
		end
	end
	-- the bar, on a piece of plain ground
	local long, x, y = barOf(plan) * scale, 14, SIZE - 14
	line(px, x, y - 3, x + long, y - 3, 9, GROUND)
	line(px, x, y, x + long, y, 1.5, BAR)
	line(px, x, y - 7, x, y, 1.5, BAR)
	line(px, x + long, y - 7, x + long, y, 1.5, BAR)
	return px
end

-- `image`, or a new one where there's none, with the picture of `plan` in it; nil where Studio makes none (out of memory).
function CityPreview.draw(plan: any, image: any?, made: any?): any
	local px = CityPreview.pixels(plan, made)
	local ok, made = pcall(function(): any
		local img: any = image or AssetService:CreateEditableImage({ Size = Vector2.new(SIZE, SIZE) })
		img:WritePixelsBuffer(Vector2.zero, Vector2.new(SIZE, SIZE), px)
		return img
	end)
	return if ok then made else nil
end

-- (how long a player walks for so many studs: "13 seconds", "2 minutes")
local function walk(studs: number): string
	local s = math.max(math.round(studs / WALK), 1)
	if s < 90 then
		return string.format("%d second%s", s, if s == 1 then "" else "s")
	end
	return string.format("%d minutes", math.round(s / 60))
end

-- What there is to say under the picture: what its colors are (those that are there), and how big it all is next to a player.
function CityPreview.words(plan: any): string
	local kinds, seen = {}, {} :: { [any]: boolean }
	for n, some in { plan.roads, plan.ramps } do
		for _, r in some do
			local kind = if n == 2 then kindOf(if r.class then r.class else "motorway") else kindOf(r.class)
			if not seen[kind] then
				seen[kind] = true
				table.insert(kinds, kind)
			end
		end
	end
	table.sort(kinds, function(a: any, b: any): boolean
		return a.rank > b.rank
	end)
	local list = {}
	for _, kind in kinds do
		table.insert(list, kind.said)
	end
	local bad = false
	for _, one in plan.left do
		bad = bad or one.bad == true
	end
	for _, one in {
		{ "Striped: railways", #plan.tracks > 0 }, { "Purple: tram lines", #plan.trams > 0 }, { "Green dots: traffic lights", #plan.lights > 0 },
		{ "Blue dots: bus stops", #plan.stops > 0 }, { "Red dots: can't be built", bad },
	} do
		table.insert(list, if one[2] then one[1] else nil)
	end
	return string.format("%sThe black bar is %d studs: a player walks that in %s, and all the way across the map in %s.",
		if #list > 0 then table.concat(list, ". ") .. ". " else "", barOf(plan), walk(barOf(plan)), walk(plan.size))
end

return CityPreview
