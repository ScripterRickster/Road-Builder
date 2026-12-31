--[[
	GroundPreview: The Terrain Preview window (Terrain tab; a SamplePreview): a short road across a hillside, the hill standing over it on one side and
	falling away under it on the other, and its ground as the panel's settings shape it: worked out as a real road's is (see GroundShape.wants), but
	made of blocks, so no terrain is touched. With water at the hill's foot where In Water fills that in.
]]

local Config = require(script.Parent.Config)
local GroundShape = require(script.Parent.GroundShape)
local SamplePreview = require(script.Parent.SamplePreview)

local GROUND = Config.GROUND
local FIT = "Fit It To The Road"

-- the sample: how long the road is, how high it lies over the bottom of the land; how far the hill rises over it and falls away under it; how far
-- under it the water stands; and how far out the land goes at the most
local LENGTH, HIGH, RISE, WET, FAR = 40, 30, 8, 3, 112
-- a column's size, and how many blades of grass each row of them has
local CELL, BLADES = 4, 14
local TAIL = ". Drag to turn it, scroll to zoom."

-- (what the sample built last came out as, for its caption)
local last: any = {}

local function piece(name: string, material: string, size: any, frame: any): any
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Material = (Enum.Material :: any)[material]
	-- (the place's own color for it)
	local ok, color = pcall(function(): any
		return workspace.Terrain:GetMaterialColor(p.Material)
	end)
	p.Color = if ok and color then color else Color3.fromRGB(106, 127, 63)
	p.Size, p.CFrame = size, frame
	return p
end

-- The land round the sample road just built (see spec.extra in SamplePreview), as one Model: a row of columns every CELL studs across it, all along alike.
local function land(set: any, target: any, built: { any }): { any }
	local plates = GroundShape.plates(built[1].model, target)
	local half = 0
	for _, plate in plates do
		for _, p in plate.pts do
			half = math.max(half, math.abs(p.Z))
		end
	end
	local function was(z: number): number
		return HIGH + RISE * math.sin(math.clamp(z / (half + 6), -1, 1) * math.pi / 2)
	end
	local fit = set.GroundMode == FIT
	local wet = fit and set.GroundWater ~= GROUND.WATERS[1]
	local wants = if GROUND.asked(set) then GroundShape.wants(plates, set, nil, function(_: number, z: number): number?
		return was(z)
	end) else {}
	local function want(z: number): any
		local page = wants[string.format("0,%d", math.floor(z / 128))]
		return if page then page[32 * (math.floor(z / CELL) % 32)] else nil
	end
	local rows = math.ceil(math.min(half + (tonumber(set.GroundBeside) or 6) + RISE * (tonumber(set.GroundSlope) or 2) + 8, FAR) / CELL)
	-- (further off than it may be moved, under it or right beside it: then it's left)
	local off = 0
	for k = -rows, rows - 1 do
		local z = CELL * (k + 0.5)
		local w = want(z)
		if w and w.zone ~= 3 then
			off = math.max(off, was(z) - w.cut, if fit and w.fill then w.fill - was(z) else 0)
		end
	end
	if off > (tonumber(set.GroundMost) or 30) then
		wants = {}
	end

	local high, what, zone, cut, filled = {}, {}, {}, 0, 0
	for k = -rows, rows - 1 do
		local z = CELL * (k + 0.5)
		local before, w = was(z), want(z)
		local now = before
		if w then
			-- (under its middle a road's ground lies deeper: that shows at the sample's ends only, so it's left out)
			local least = if w.zone == 1 then HIGH - GROUND.SINK else -math.huge
			now = math.min(now, math.max(w.cut, least))
			if fit and w.fill then
				now = math.max(now, w.fill, least)
			end
			cut, filled = math.max(cut, before - now), math.max(filled, now - before)
		end
		high[k], what[k], zone[k] = now, "Grass", 0
		if w and w.zone == 3 and math.abs(now - before) > 0.05 then
			what[k], zone[k] = if set.GroundSlopeAs == GROUND.SLOPES[1] then "Grass" else set.GroundSlopeAs, 3
		elseif w and w.zone ~= 3 and now > w.cut - 3 then
			local own = if w.zone == 2 and set.GroundStrip ~= GROUND.STRIPS[1] then set.GroundStrip else set.GroundUnder
			what[k], zone[k] = if own == GROUND.UNDER[1] then GROUND.BLADES.Grass else own, w.zone
		end
	end

	local model = Instance.new("Model")
	model.Name = "Land"
	-- (the blades scattered, but the same way each time: numbers from 0 to 1)
	local n = 0
	local function chance(): number
		n += 1
		return (math.sin(n * 12.9898) * 43758.5453) % 1
	end
	for k = -rows, rows - 1 do
		local a = Vector3.new(0, (high[k] + (high[k - 1] or high[k])) / 2, CELL * k)
		local b = Vector3.new(0, (high[k] + (high[k + 1] or high[k])) / 2, CELL * (k + 1))
		local low = math.min(a.Y, b.Y)
		-- (a slanted block on top, as thick as it's laid; and the earth under it, a little shorter, for no two faces to lie in one plane)
		local thick = math.min(if zone[k] == 0 then CELL else math.max(tonumber(set.GroundDepth) or CELL, CELL), low - 1)
		local long = LENGTH - 0.3 - 0.06 * zone[k]
		local frame = CFrame.lookAt((a + b) / 2, b)
		piece(what[k], what[k], Vector3.new(long, thick, (b - a).Magnitude + 0.02), frame * CFrame.new(0, -thick / 2, 0)).Parent = model
		piece("Earth", "Ground", Vector3.new(LENGTH - 0.7, low - 0.3, CELL), CFrame.new(0, (low - 0.3) / 2, CELL * (k + 0.5))).Parent = model
		for _ = 1, if what[k] == "Grass" then BLADES else 0 do
			local x, along = (chance() - 0.5) * (LENGTH - 2), chance()
			local blade = piece("Blade", "Grass", Vector3.new(0.3, 1.8, 0.1), CFrame.new(a:Lerp(b, along) + Vector3.new(x, 0.7, 0))
				* CFrame.Angles((chance() - 0.5) * 0.6, chance() * math.pi, 0))
			blade.Color = blade.Color:Lerp(Color3.new(1, 1, 0.6), 0.12 + 0.12 * chance())
			blade.Parent = model
		end
	end
	if wet then
		-- (up to where the hill comes out of it: what's in the ground doesn't show)
		local to = -rows
		while to < rows and high[to] < HIGH - WET do
			to += 1
		end
		local from = -rows
		if to > from then
			local water = piece("Water", "SmoothPlastic", Vector3.new(LENGTH - 0.9, RISE - WET + 1, CELL * (to - from)),
				CFrame.new(0, HIGH - WET - (RISE - WET + 1) / 2, CELL * (from + to) / 2))
			water.Color, water.Transparency = Color3.fromRGB(62, 122, 158), 0.35
			water.Parent = model
		end
	end
	last = { cut = cut, filled = filled, off = off, left = next(wants) == nil }
	return { model }
end

local GroundPreview: any = SamplePreview.new({
	id = "RoadBuilderTerrainPreview",
	title = "Terrain Preview",
	default = "Your Terrain Settings",
	points = { Vector3.new(-LENGTH / 2, HIGH, 0), Vector3.new(LENGTH / 2, HIGH, 0) },
	extra = land,
	-- (hidden under the land)
	ground = Vector3.new(4, 1, 4),
	models = {},
	adjust = function(set: any)
		set.BridgeWhole, set.TunnelWhole, set.Platform, set.Manholes, set.StormDrains, set.HeightOffset = false, false, false, false, false, 0
	end,
	caption = function(set: any): string
		if not GROUND.asked(set) then
			return "The ground as it is: on one side it comes through the road, on the other the road floats" .. TAIL
		elseif last.left then
			return string.format("The ground is %.3g studs off the road here: more than Most To Cut Or Fill, so it's left%s", last.off, TAIL)
		end
		local said = string.format("Cut away %.3g studs deep on one side", last.cut)
		if set.GroundMode ~= FIT then
			return said .. ". On the other it stays, so the road floats there" .. TAIL
		end
		return string.format("%s, filled up %.3g studs on the other%s", said, last.filled, TAIL)
	end,
	focus = function(model: any): (any?, any?)
		local own = model:FindFirstChild("Land")
		local across = if own then own:GetExtentsSize().Z else 80
		return CFrame.new(0, HIGH - 3, 0), Vector3.new(LENGTH, 2 * RISE, across)
	end,
	-- (from its end, on the low side)
	yaw = 2.25,
	pitch = 0.4,
	zoom = 0.72,
})
GroundPreview.KEYS = { "GroundMode", "GroundUnder", "GroundStrip", "GroundSlopeAs" }

return GroundPreview
