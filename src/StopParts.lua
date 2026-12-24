--[[
	StopParts: What stands on a stop (see Stops): shelters, benches, lamps, name boards, the sign at a tram or bus stop, a canopy's
	columns and railings. Each is built in a frame of its own (K: see CrossingGear's kit): its middle on the floor, x out toward
	the front (the track or the road), y up, z along; in the look the stop's settings have (StopParts.look), or a model of your own
	in its place where they name one (see OwnModels).
]]

local Config = require(script.Parent.Config)
local CrossingGear = require(script.Parent.CrossingGear)
local OwnModels = require(script.Parent.OwnModels)

local DEFAULTS = Config.DEFAULTS
local kit, lettering = CrossingGear.kit, CrossingGear.lettering

local StopParts: any = {}
StopParts.kit, StopParts.lettering = kit, lettering

local WHITE, INK, WOOD, LIGHT = { 240, 240, 237 }, { 34, 36, 40 }, { 122, 92, 66 }, { 255, 244, 214 }
local METAL, PLASTIC, NEON, GLASS = Enum.Material.Metal, Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Glass
-- (turned so that a block's front, where its text is, faces out to the front, to the back, back along z or on along it)
local FRONT, BACK = CFrame.Angles(0, -math.pi / 2, 0), CFrame.Angles(0, math.pi / 2, 0)
local BEHIND, AHEAD = CFrame.identity, CFrame.Angles(0, math.pi, 0)
-- how high a shelter's roof is over its floor
local HIGH = 8.6
StopParts.HIGH = HIGH

-- The colors and looks a stop's furniture has, by its settings, and the models of your own it is instead (own, by kind).
function StopParts.look(set: any): any
	local function get(key: string): any
		local v = set[key]
		return if v == nil then DEFAULTS[key] else v
	end
	-- (each looked for when it's first asked for: one a stop has no use for isn't)
	local own: any = setmetatable({}, {
		__index = function(found: any, kind: string): any
			local one = OwnModels.of(kind, set) or false
			rawset(found, kind, one)
			return one
		end,
	})
	return {
		own = own, frame = get("StopFrameColor"), roof = get("StopRoofColor"), wall = get("StopWallColor"), sign = get("StopSignColor"),
		style = get("StopShelterStyle"), signStyle = get("StopSign"),
	}
end

-- (a model of your own at x, z on K's floor, its front turned from K's by `turn`)
local function put(K: any, own: any, x: number, z: number, turn: any)
	local _, made = OwnModels.stand(K.parent, own, K.frame * CFrame.new(x, 0, z) * turn)
	K.made += made
end

-- A bench `long` studs along, its seat facing the front, its back `x` back.
function StopParts.bench(K: any, look: any, x: number, z: number, long: number)
	local own = look.own.Bench
	if own then
		-- (its back where the built-in one's is)
		put(K, own, if own.pivoted then x else x - 0.88 + own.hi.Z, z, FRONT)
		return
	end
	K.block("Bench", x, 1.55, z, 1.35, 0.18, long, WOOD, Enum.Material.Wood)
	K.block("Bench", x - 0.72, 2.45, z, 0.14, 0.9, long, WOOD, Enum.Material.Wood)
	for _, e in { -1, 1 } do
		K.block("Bench", x - 0.1, 0.73, z + e * (long / 2 - 0.5), 1.1, 1.46, 0.16, look.frame, METAL)
		K.block("Bench", x - 0.82, 1.9, z + e * (long / 2 - 0.5), 0.12, 1.9, 0.16, look.frame, METAL)
	end
end

-- A shelter `long` along and `deep` back from its front, with walls at its back and its ends (Glass, Solid; Open: a roof on
-- posts), a bench along its back and the stop's name along its front (name: nil for none). both: open to both sides, a wall
-- down its middle.
function StopParts.shelter(K: any, look: any, long: number, deep: number, bench: boolean, name: string?, both: boolean?)
	local own = look.own.Shelter
	if own then
		-- (all it covers in the middle)
		local _, made = OwnModels.stand(K.parent, own, K.frame * FRONT * CFrame.new(-(own.lo.X + own.hi.X) / 2, 0, -(own.lo.Z + own.hi.Z) / 2))
		K.made += made
		return
	end
	local style = look.style
	local x0, x1 = -deep / 2, deep / 2
	local bays = math.max(math.round((long - 0.6) / 6), 1)
	local bay = (long - 0.6) / bays
	local back = if both then 0 else x0 + 0.2
	for i = 0, bays do
		local z = -long / 2 + 0.3 + bay * i
		K.block("ShelterPost", back, HIGH / 2, z, 0.3, HIGH, 0.3, look.frame, METAL)
		if not both and (i == 0 or i == bays) then
			K.block("ShelterPost", x1 - 0.5, HIGH / 2, z, 0.3, HIGH, 0.3, look.frame, METAL)
		end
	end
	-- (its roof, falling a little to the back)
	local tilt = if both then CFrame.identity else CFrame.Angles(0, 0, math.rad(2.5))
	local roof = K.block("ShelterRoof", 0.1, HIGH + 0.28, 0, deep + 1.1, 0.3, long + 1.2, look.roof, METAL, tilt)
	roof.CastShadow = true
	-- (its walls: from a little over the floor to under the roof)
	local function wall(x: number, z: number, w: number, d: number)
		local low, high = 0.7, HIGH - 0.9
		local p = K.block("ShelterWall", x, (low + high) / 2, z, w, high - low, d, look.wall, if style == "Glass" then GLASS else PLASTIC)
		if style == "Glass" then
			p.Transparency = 0.55
			p.CastShadow = false
		end
	end
	if style ~= "Open" then
		for i = 1, bays do
			local z = -long / 2 + 0.3 + bay * (i - 0.5)
			wall(back, z, 0.12, bay - 0.3)
		end
		for _, y in { 0.62, HIGH - 0.82 } do
			K.block("ShelterRail", back, y, 0, 0.2, 0.16, long - 0.6, look.frame, METAL)
		end
		if not both then
			local w = math.max((deep - 1) * 0.62, 0.6)
			for _, e in { -1, 1 } do
				wall(back + 0.15 + w / 2, e * (long / 2 - 0.3), w, 0.12)
			end
		end
	end
	if bench then
		local seat = math.max(long * 0.55, 4)
		if both then
			StopParts.bench(K, look, 1.1, 0, seat)
			local other = kit(K.parent, K.frame * CFrame.Angles(0, math.pi, 0))
			StopParts.bench(other, look, 1.1, 0, seat)
			K.made += other.made
		else
			StopParts.bench(K, look, back + 1.15, -long * 0.1, seat)
		end
	end
	if name and name ~= "" then
		local wide = math.min(long - 1, 1.1 * #name + 2)
		for _, e in if both then { 1, -1 } else { 1 } do
			local p = K.block("ShelterName", e * (x1 + 0.72), HIGH + 0.3, 0, wide, 0.82, 0.1, look.sign, PLASTIC, if e > 0 then FRONT else BACK)
			lettering(p, name, WHITE)
		end
	end
end

-- A lamp on a post `high` studs up, its arm out over the front (both: one to each side).
function StopParts.lamp(K: any, look: any, x: number, z: number, high: number, both: boolean?)
	if look.own.Light then
		put(K, look.own.Light, x, z, FRONT)
		return
	end
	K.rod("LampPost", x, high / 2, z, 0.34, high, look.frame, METAL)
	K.rod("LampPost", x, 0.35, z, 0.75, 0.7, look.frame, METAL)
	for _, e in if both then { 1, -1 } else { 1 } do
		K.block("LampPost", x + e * 1.1, high - 0.12, z, 2.2, 0.16, 0.16, look.frame, METAL)
		StopParts.light(K, look, x + e * 2.1, high - 0.3, z, 1.6, 0.5)
	end
end

-- A light with its middle there, w wide and d long: a dark housing, a bright face under it, and what it gives off.
function StopParts.light(K: any, look: any, x: number, y: number, z: number, w: number, d: number)
	K.block("LampHead", x, y + 0.08, z, w, 0.16, d, look.frame, METAL)
	local p = K.block("Lamp", x, y - 0.04, z, w - 0.16, 0.1, d - 0.12, LIGHT, NEON)
	p.CastShadow = false
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 238, 205)
	l.Range = 26
	l.Brightness = 0.8
	l.Shadows = false
	l.Parent = p
end

-- A board with the stop's name on two posts, read from both sides, its middle `high` up.
function StopParts.board(K: any, look: any, x: number, z: number, name: string, high: number?)
	if look.own.NameBoard then
		put(K, look.own.NameBoard, x, z, FRONT)
		return
	end
	local y = high or 7.2
	local wide = math.clamp(0.95 * #name + 1.6, 5, 16)
	for _, e in { -1, 1 } do
		K.rod("NamePost", x, (y + 0.9) / 2, z + e * (wide / 2 - 0.5), 0.26, y + 0.9, look.frame, METAL)
	end
	K.block("NameBoard", x, y, z, 0.12, 1.9, wide, look.sign, PLASTIC)
	for _, side in { { 1, FRONT }, { -1, BACK } } do
		lettering(K.block("NameBoard", x + side[1] * 0.09, y, z, wide - 0.3, 1.6, 0.05, look.sign, PLASTIC, side[2]), name, WHITE)
	end
end

-- How far a stop's sign (see below) reaches out from its pole to the front.
function StopParts.signReach(look: any, name: string, way: number): number
	local own = look.own.StopSign
	if own then
		return if way > 0 then own.hi.X else -own.lo.X
	end
	if look.signStyle == "Flag" then
		return 0.4
	end
	return math.max(1.4, if name ~= "" then math.clamp(0.42 * #name + 0.6, 2.4, 6) / 2 else 0)
end

-- The sign at a stop, on a pole at x, z, read along the road both ways: `word` (BUS, TRAM) and the stop's name; its board on
-- the side away from the front (Flag), or on the pole. way: 1 where the traffic that reads it goes along z, -1: against it (a model
-- of your own faces that).
function StopParts.sign(K: any, look: any, x: number, z: number, word: string, name: string, way: number)
	local style = look.signStyle
	if style == "None" then
		return
	elseif look.own.StopSign then
		put(K, look.own.StopSign, x, z, if way > 0 then BEHIND else AHEAD)
		return
	end
	K.rod("StopPole", x, 4.7, z, 0.26, 9.4, look.frame, METAL)
	K.rod("StopPole", x, 0.12, z, 0.8, 0.24, look.frame, METAL)
	local cx, y, w, h = x, 7.9, 2.4, 2.4
	if style == "Flag" then
		cx, h = x - w / 2 - 0.13, 2.7
	end
	if style == "Round" then
		K.disc("StopSign", cx, y, z, 2.7, 0.3, WHITE)
		K.disc("StopSign", cx, y, z, 2.4, 0.36, look.sign)
		w, h = 1.9, 1
	else
		K.block("StopSign", cx, y, z, w, h, 0.3, look.sign, PLASTIC)
		if style == "Square" then
			K.block("StopSign", cx, y, z, w - 0.36, h - 0.36, 0.34, WHITE, PLASTIC)
			K.block("StopSign", cx, y, z, w - 0.56, h - 0.56, 0.36, look.sign, PLASTIC)
			w, h = w - 0.7, 1
		end
	end
	for _, side in { { -1, BEHIND }, { 1, AHEAD } } do
		lettering(K.block("StopSign", cx, y + (if style == "Flag" then 0.35 else 0), z + side[1] * 0.2, w - 0.2, math.min(h, 1.7) - 0.1, 0.05, look.sign,
			PLASTIC, side[2]), word, WHITE)
	end
	if name ~= "" then
		local wide = math.clamp(0.42 * #name + 0.6, 2.4, 6)
		local nx = if style == "Flag" then x - wide / 2 - 0.13 else x
		for _, side in { { -1, BEHIND }, { 1, AHEAD } } do
			lettering(K.block("StopSign", nx, y - 1.95, z + side[1] * 0.17, wide, 0.8, 0.06, WHITE, PLASTIC, side[2]), name, INK)
		end
	end
end

-- A railing along `line` (points on the floor), into parent: posts 8 studs apart at most, and two rails; met: its last post is
-- another's, there already. Returns the part count.
function StopParts.railing(parent: any, look: any, line: { any }, met: boolean?): number
	local K = kit(parent, CFrame.identity)
	local TALL = 3.5
	local function post(p: any)
		K.rod("StopPost", p.X, p.Y + TALL / 2, p.Z, 0.24, TALL, look.frame, METAL)
	end
	for i = 2, #line do
		local a, b = line[i - 1], line[i]
		local v = b - a
		if v.Magnitude < 0.3 then
			continue
		end
		local n = math.max(math.ceil(v.Magnitude / 8), 1)
		for k = if i == 2 then 0 else 1, if met and i == #line then n - 1 else n do
			post(a + v * (k / n))
		end
		local mid, turn = (a + b) / 2, CFrame.lookAt(Vector3.zero, v)
		for _, y in { TALL - 0.08, TALL * 0.52 } do
			K.block("StopRail", mid.X, mid.Y + y, mid.Z, 0.16, 0.16, v.Magnitude + 0.1, look.frame, METAL, turn)
		end
	end
	return K.made
end

return StopParts
