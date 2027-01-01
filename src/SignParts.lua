--[[
	SignParts: What a road sign is made of (see Signs): its post, and on it the sign itself in the look its Sign Style has: a stop sign's
	octagon, a yield sign's triangle, a speed limit's plate or red ring, a speed reminder (that, and under it a display of how fast one is
	going, its words, warning lights and a solar panel), a do not enter and a one way sign. All of it plain parts and lettering, no images. And a
	speed camera, which is made elsewhere (see CameraParts) and only set up here.

	Each is built in a frame of its own: the middle of its post at what it stands on, y up, whoever reads it on the -z side looking along z
	(so x is to their left, and what's written lies on the parts' fronts). Its layers lie one in front of the other, each a hair further out:
	a gray back, the edge's color, the sign's own, and what's on it.
]]

local Config = require(script.Parent.Config)
local CameraParts = require(script.Parent.CameraParts)
local CrossingGear = require(script.Parent.CrossingGear)

local DEFAULTS = Config.DEFAULTS
local toColor = Config.toColor
local kit = CrossingGear.kit

local SignParts: any = {}

local WHITE, RED, BLACK, BLUE = { 240, 240, 237 }, { 186, 22, 34 }, { 24, 24, 26 }, { 20, 78, 162 }
local GRAY, DARK, AMBER, INK = { 158, 161, 164 }, { 14, 14, 15 }, { 255, 176, 32 }, { 22, 58, 150 }
local WOOD, SOLAR, UNLIT = { 122, 92, 66 }, { 22, 32, 62 }, { 70, 46, 10 }
local METAL, PLASTIC, TIMBER = Enum.Material.Metal, Enum.Material.SmoothPlastic, Enum.Material.Wood
SignParts.AMBER, SignParts.UNLIT = AMBER, UNLIT

-- how high an upright sign is for its width; an octagon's side, and an even triangle's height, for theirs; how much narrower a triangle is
-- for each stud its edge is wide, and how much each stud further down it
local TALL = 7 / 6
local SIDE, HIGH = math.tan(math.rad(22.5)), math.sqrt(3) / 2
local INSET, NARROWS = 2 * math.sqrt(3), 2 / math.sqrt(3)
-- how a one way sign's plate, and the solar panel, lie for a sign's width
local FLAT, DEEP, TILT = 0.36, 0.72, 35

-- How wide each letter of the signs' font (SourceSansBold) is, as a share of the text's size, and how high a capital is.
local WIDE = {
	[" "] = 0.159, A = 0.456, B = 0.481, C = 0.463, D = 0.505, E = 0.436, F = 0.417, G = 0.508, H = 0.536, I = 0.239, J = 0.405, K = 0.488,
	L = 0.412, M = 0.606, N = 0.529, O = 0.544, P = 0.474, Q = 0.544, R = 0.488, S = 0.442, T = 0.442, U = 0.529, V = 0.442, W = 0.647,
	X = 0.451, Y = 0.418, Z = 0.43, m = 0.682, k = 0.436, h = 0.454, ["/"] = 0.27,
}
local CAPITAL = 0.525
local function widthOf(text: string): number
	local sum = 0
	for ch in string.gmatch(text, utf8.charpattern) do
		sum += WIDE[ch] or 0.46
	end
	return math.max(sum, 0.2)
end

local function get(set: any, key: string): any
	local v = set[key]
	return if v == nil then DEFAULTS[key] else v
end
local function number(set: any, key: string, least: number, most: number): number
	return math.clamp(tonumber(get(set, key)) or DEFAULTS[key], least, most)
end
SignParts.get, SignParts.number = get, number

-- The number on a speed sign with settings `set`, as it's written.
function SignParts.speed(set: any): string
	return string.format("%.4g", number(set, "SignSpeed", 0, 9999))
end

-- What the text of a sign says: the user's own, or else its style's; on up to two lines (parted at the space nearest its middle).
local function linesOf(own: any, usual: { string }): { string }
	local text = string.match(tostring(own or ""), "^%s*(.-)%s*$") or ""
	if text == "" then
		return usual
	end
	local best: number?, least = nil, math.huge
	for at in string.gmatch(text, "()%s") do
		local off = math.abs((at :: any) - (#text + 1) / 2)
		if off < least then
			best, least = at :: any, off
		end
	end
	if not best then
		return { text }
	end
	return { string.sub(text, 1, best - 1), (string.gsub(string.sub(text, best + 1), "^%s+", "")) }
end

--------------------------------------------------------------------------------
-- Lettering
--------------------------------------------------------------------------------

-- A text on the front of block p, its middle at x (to the right of whoever reads it) and y (up) from that front's, its capitals `high` studs
-- high, or as high as fits across `wide` studs. o (optional): { gui (its SurfaceGui's name), label (its TextLabel's), frame (true: in a
-- Frame of its own), lit (true: it shines by itself) }. Each has a SurfaceGui of its own, as fine as that text needs. Returns the label.
local function write(p: any, text: string, x: number, y: number, wide: number, high: number, color: any, o: any?): any
	local how = o or {}
	local W, H = p.Size.X, p.Size.Y
	-- (a line of text as high as one with capitals that high, a little wider than it needs)
	local size = math.min(high / CAPITAL, wide / widthOf(text))
	local across = math.min(widthOf(text) * size * 1.04, wide * 1.04)
	if how.fixed then
		-- (what it says changes: all the room there is)
		size, across = high / CAPITAL, wide
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = how.gui or "Text"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = math.clamp(80 / size, 4, 800)
	gui.LightInfluence = if how.lit then 0 else 1
	if how.lit then
		gui.Brightness = 2
	end
	local label = Instance.new("TextLabel")
	label.Name = how.label or "TextLabel"
	label.Size = UDim2.fromScale(across / W, size / H)
	label.Position = UDim2.fromScale(0.5 + (x - across / 2) / W, 0.5 - (y + size / 2) / H)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.SourceSansBold
	label.TextColor3 = toColor(color)
	label.TextScaled = true
	label.Text = text
	if how.frame then
		local frame = Instance.new("Frame")
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundTransparency = 1
		frame.Parent = gui
		label.Parent = frame
	else
		label.Parent = gui
	end
	gui.Parent = p
	return label
end
SignParts.write = write

--------------------------------------------------------------------------------
-- Layers
--------------------------------------------------------------------------------

-- A sign's shapes into parent in the space of `frame`, `size` studs across, on a post `post` thick: each on a layer (0: the back; 1, 2, ...
-- each a little nearer whoever reads it), its middle x to their left and y up. made: how many parts.
local function sheet(parent: any, frame: any, size: number, post: number): any
	local K = kit(parent, frame)
	local L: any = { K = K, size = size, post = post }
	local back, step = math.clamp(0.03 * size, 0.08, 0.3), math.clamp(0.011 * size, 0.03, 0.1)
	L.step = step
	-- (where the front of a layer lies)
	function L.front(n: number): number
		return -(post / 2 + 0.02 + back + n * step)
	end
	local function depth(n: number): (number, number)
		local thick = if n <= 0 then back else math.max(step + 0.02, 0.05)
		return L.front(n) + thick / 2, thick
	end
	local function plain(p: any): any
		p.CanCollide = false
		p.CastShadow = string.match(p.Name, "Back$") ~= nil
		return p
	end
	function L.block(name: string, n: number, x: number, y: number, w: number, h: number, color: any, turn: number?): any
		local z, thick = depth(n)
		return plain(K.block(name, x, y, z, w, h, thick, color, PLASTIC, if turn then CFrame.Angles(0, 0, math.rad(turn)) else nil))
	end
	function L.disc(name: string, n: number, x: number, y: number, d: number, color: any): any
		local z, thick = depth(n)
		return plain(K.disc(name, x, y, z, d, thick, color, PLASTIC))
	end
	-- (four blocks across one another, each from side to side of it. words: the level one of them a hair nearer, for what's written on it)
	function L.octagon(name: string, n: number, x: number, y: number, w: number, color: any, words: boolean?): any
		for i = 1, 3 do
			L.block(name, n, x, y, w, w * SIDE, color, 45 * i)
		end
		return L.block(name, n + (if words then 0.35 else 0), x, y, w, w * SIDE, color)
	end
	-- (`base` studs wide where it's widest, its middle there at x, y, and its tip `high` studs from that, `turn` degrees round from up)
	function L.triangle(name: string, n: number, x: number, y: number, base: number, high: number, turn: number, color: any)
		local z, thick = depth(n)
		local T = kit(parent, frame * CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.rad(turn)))
		local before = #parent:GetChildren()
		T.triangle(name, 0, 0, 0, base, high, thick, color)
		for i, p in parent:GetChildren() do
			if i > before then
				plain(p)
			end
		end
		K.made += T.made
	end
	-- (straps that hold a plate `h` high, its middle at y, to the post)
	function L.straps(y: number, h: number)
		for _, e in { -1, 1 } do
			local z = L.front(0) + back
			local p = K.block("SignBracket", 0, y + e * h * 0.3, z / 2, post * 1.4, math.max(0.035 * size, 0.08), -z, GRAY, METAL)
			p.CanCollide, p.CastShadow = false, false
		end
	end
	return L
end

SignParts.sheet = sheet

-- A plate of a sign lying upright, w by h, in white with a black line along its edge. Returns what's written on: its white middle.
local function lined(L: any, y: number, w: number, h: number): any
	local e = L.size * 0.03
	L.block("SignBack", 0, 0, y, w, h, GRAY)
	L.block("SignEdge", 1, 0, y, w, h, WHITE)
	L.block("SignEdge", 2, 0, y, w - 2 * e, h - 2 * e, BLACK)
	return L.block("SignFace", 3, 0, y, w - 4 * e, h - 4 * e, WHITE)
end

-- A triangle pointing down, its top at y: its edge in one color, `edge` wide, and its middle in another; and lines of text in it, as big as fits each.
local function pennant(L: any, y: number, edge: number, outside: any, inside: any, lines: { string }, color: any)
	local w = L.size
	L.triangle("SignBack", 0, 0, y, w, w * HIGH, 180, GRAY)
	L.triangle("SignEdge", 1, 0, y, w, w * HIGH, 180, outside)
	local inner = w - INSET * edge
	L.triangle("SignFace", 2, 0, y - edge, inner, inner * HIGH, 180, inside)
	-- (each line under the one before it, where the triangle's narrower)
	local down = 0.045 * w
	for _, text in lines do
		local wide = widthOf(text) / CAPITAL
		local cap = math.min((inner - NARROWS * down - 0.05 * w) / (wide + NARROWS), 0.2 * w)
		if cap < 0.01 * w then
			break
		end
		local tall = cap * 1.24
		local p = L.block("SignFace", 3, 0, y - edge - down - cap / 2, math.max(wide * cap + 0.02 * w, 0.05), math.max(tall, 0.05), inside)
		write(p, text, 0, 0, wide * cap, cap, color)
		down += cap + 0.045 * w
	end
end

--------------------------------------------------------------------------------
-- The kinds
--------------------------------------------------------------------------------

-- Each kind: high(set, size): how high the sign is from its lowest edge up; draw(L, set, low, o): it, on layers L, its lowest edge at low.
local KINDS: any = {}
SignParts.KINDS = KINDS

local function american(set: any): boolean
	local style = get(set, "SignStyle")
	return not (style == "United Kingdom" or style == "Europe" or style == "Japan")
end

-- (the plate under a stop sign at a crossing where everybody stops)
local PLATE = 0.2
KINDS["Stop Sign"] = {
	high = function(set: any, w: number): number
		return (if get(set, "SignStyle") == "Japan" then w * HIGH else w) + (if get(set, "SignAllWay") == true then (PLATE + 0.03) * w else 0)
	end,
	draw = function(L: any, set: any, low: number)
		local w = L.size
		local y = low
		if get(set, "SignAllWay") == true then
			local h = PLATE * w
			L.block("SignBack", 0, 0, y + h / 2, 0.62 * w, h, GRAY)
			L.block("SignPlate", 1, 0, y + h / 2, 0.62 * w, h, WHITE)
			local p = L.block("SignPlate", 2, 0, y + h / 2, 0.59 * w, h - 0.03 * w, RED)
			write(p, "ALL WAY", 0, 0, 0.53 * w, 0.1 * w, WHITE)
			y += h + 0.03 * w
		end
		if get(set, "SignStyle") == "Japan" then
			pennant(L, y + w * HIGH, 0.04 * w, WHITE, RED, linesOf(get(set, "SignStopText"), { "STOP", "TOMARE" }), WHITE)
			L.straps(y + w * 0.62, w * 0.55)
			return
		end
		local mid = y + w / 2
		L.octagon("SignBack", 0, 0, mid, w, GRAY)
		L.octagon("SignEdge", 1, 0, mid, w, WHITE)
		local face = L.octagon("SignFace", 2, 0, mid, 0.92 * w, RED, true)
		local lines = linesOf(get(set, "SignStopText"), { "STOP" })
		if #lines == 1 then
			write(face, lines[1], 0, 0, 0.8 * w, 0.24 * w, WHITE)
		else
			write(face, lines[1], 0, 0.085 * w, 0.74 * w, 0.125 * w, WHITE)
			write(face, lines[2], 0, -0.085 * w, 0.74 * w, 0.125 * w, WHITE)
		end
		L.straps(mid, w)
	end,
}

KINDS["Yield Sign"] = {
	high = function(_: any, w: number): number
		return w * HIGH
	end,
	draw = function(L: any, set: any, low: number)
		local w, style = L.size, get(set, "SignStyle")
		local own = get(set, "SignYieldText")
		local top = low + w * HIGH
		if style == "Japan" then
			pennant(L, top, 0.04 * w, WHITE, RED, linesOf(own, { "SLOW" }), WHITE)
		elseif style == "United Kingdom" then
			pennant(L, top, 0.085 * w, RED, WHITE, linesOf(own, { "GIVE", "WAY" }), BLACK)
		elseif style == "Europe" then
			pennant(L, top, 0.095 * w, RED, WHITE, linesOf(own, {}), BLACK)
		else
			pennant(L, top, 0.085 * w, RED, WHITE, linesOf(own, { "YIELD" }), RED)
		end
		L.straps(low + w * 0.62, w * 0.55)
	end,
}

-- A speed limit, its lowest edge at low: SPEED LIMIT over the number on a white plate, or the number in a red ring. shown: the number is what a
-- script may change (a speed reminder's), on a part of its own named SpeedLimitDisplay.
local function limitHigh(set: any, w: number): number
	return if american(set) then w * TALL else w
end
local function limit(L: any, set: any, low: number, shown: boolean?)
	local w, h = L.size, limitHigh(set, L.size)
	local mid = low + h / 2
	local text = SignParts.speed(set)
	local label = { gui = "SurfaceGui", label = "SpeedLimitText", frame = true, fixed = shown }
	if american(set) then
		local face = lined(L, mid, w, h)
		local metric = get(set, "SignUnit") == "km/h"
		local cap = if metric then 0.33 * w else 0.39 * w
		local y = (if metric then 0.425 else 0.39) * w
		write(face, "SPEED", 0, y - 0.065 * w, 0.8 * w, 0.13 * w, BLACK)
		write(face, "LIMIT", 0, y - 0.245 * w, 0.8 * w, 0.13 * w, BLACK, { gui = "Text2" })
		local at = y - 0.375 * w - cap / 2
		if shown then
			face = L.block("SpeedLimitDisplay", 4, 0, mid + at, 0.84 * w, cap * 1.2, WHITE)
			at = 0
		end
		write(face, text, 0, at, 0.8 * w, cap, BLACK, label)
		if metric then
			write(if shown then L.block("SignFace", 4, 0, mid - 0.415 * w, 0.4 * w, 0.12 * w, WHITE) else face, "km/h", 0,
				if shown then 0 else -0.415 * w, 0.4 * w, 0.08 * w, BLACK, { gui = "Unit" })
		end
	else
		L.disc("SignBack", 0, 0, mid, w, GRAY)
		L.disc("SignEdge", 1, 0, mid, w, RED)
		L.disc("SignFace", 2, 0, mid, 0.8 * w, WHITE)
		-- (as big as fits in the ring)
		local cap = math.min(0.36 * w, 0.66 * w / widthOf(text) * CAPITAL)
		local wide = if shown then 0.64 * w else widthOf(text) * cap / CAPITAL
		local p = L.block(if shown then "SpeedLimitDisplay" else "SignFace", 3, 0, mid, wide + 0.03 * w, cap * 1.22, WHITE)
		write(p, text, 0, 0, wide, cap, if get(set, "SignStyle") == "Japan" then INK else BLACK, label)
	end
	L.straps(mid, h)
end
KINDS["Speed Limit Sign"] = {
	high = limitHigh,
	draw = function(L: any, set: any, low: number)
		limit(L, set, low)
	end,
}

-- (the board of a speed reminder; how far over the limit's top its post goes on to the solar panel)
local BETWEEN, OVER = 0.03, 0.3
KINDS["Speed Reminder Sign"] = {
	high = function(set: any, w: number): number
		return w * TALL + BETWEEN * w + limitHigh(set, w)
	end,
	-- (what it has over that)
	more = function(set: any, w: number): number
		return if get(set, "ReminderSolar") == true then (OVER + DEEP / 2 * math.sin(math.rad(TILT)) + 0.05) * w else 0
	end,
	draw = function(L: any, set: any, low: number, o: any)
		local w, K = L.size, L.K
		local h = w * TALL
		local mid = low + h / 2
		local face = lined(L, mid, w, h)
		local top = h / 2 - 0.06 * w
		write(face, "YOUR SPEED", 0, top - 0.09 * w, 0.8 * w, 0.095 * w, BLACK)
		-- (the display: dark till somebody comes)
		local function display(name: string, y: number, high: number, text: string, label: string, cap: number): (any, any)
			local p = L.block(name, 4, 0, mid + y, 0.82 * w, high, DARK)
			local t = write(p, text, 0, 0, 0.78 * w, cap, AMBER, { gui = "SurfaceGui", label = label, frame = true, lit = true, fixed = text == "" })
			return p, t.Parent.Parent
		end
		display("TargetSpeedDisplay", top - 0.41 * w, 0.46 * w, "", "SpeedText", 0.36 * w)
		local lights = get(set, "ReminderLights") == true
		local words = string.match(tostring(get(set, "ReminderText") or ""), "^%s*(.-)%s*$") or ""
		local tall = if lights then 0.16 * w else 0.28 * w
		local _, gui = display("SlowDownDisplay", top - 0.675 * w - tall / 2, tall, words, "SlowDownText", if lights then 0.1 * w else 0.14 * w)
		gui.Enabled = false
		if lights then
			local folder = Instance.new("Folder")
			folder.Name = "WarningLights"
			for i = 1, 3 do
				local p = L.block(tostring(i), 4, (2 - i) * 0.285 * w, mid + top - 0.915 * w, 0.25 * w, 0.085 * w, UNLIT)
				p:SetAttribute("Lamp", "Amber")
				local glow = Instance.new("SurfaceGui")
				glow.Name = "Light Flare"
				glow.Face = Enum.NormalId.Front
				glow.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				glow.PixelsPerStud = 50
				glow.LightInfluence, glow.Brightness = 0, 4
				glow.Enabled = false
				local fill = Instance.new("Frame")
				fill.Name = "Glare"
				fill.Size = UDim2.fromScale(1, 1)
				fill.BorderSizePixel = 0
				fill.BackgroundColor3 = toColor(AMBER)
				fill.Parent = glow
				glow.Parent = p
				p.Parent = folder
			end
			folder.Parent = K.parent
		end
		L.straps(mid, h)
		limit(L, set, low + h + BETWEEN * w, true)
		-- (what works it, on the back of its post)
		local box = K.block("ReminderBox", 0, mid + 0.1 * w, L.post / 2 + 0.11 * w, 0.42 * w, 0.52 * w, 0.22 * w, GRAY, METAL)
		box.CanCollide = false
		if get(set, "ReminderSolar") == true then
			local at = CFrame.new(0, o.top, 0) * CFrame.Angles(math.rad(-TILT), 0, 0)
			local function lay(name: string, x: number, y: number, z: number, wide: number, thick: number, deep: number, color: any, mat: any)
				local spot = at * CFrame.new(x, y, z)
				local p = K.block(name, spot.X, spot.Y, spot.Z, wide, thick, deep, color, mat, at.Rotation)
				p.CanCollide = false
			end
			local thin = math.max(0.02 * w, 0.05)
			lay("SolarFrame", 0, 0, 0, w, thin * 2, DEEP * w, GRAY, METAL)
			lay("SolarPanel", 0, thin * 0.8, 0, w * 0.94, thin, (DEEP - 0.06) * w, SOLAR, PLASTIC)
			-- (its cells)
			local line = math.max(0.012 * w, 0.05)
			lay("SolarFrame", 0, thin * 0.95, 0, line, thin, (DEEP - 0.06) * w, GRAY, METAL)
			for _, e in { -1, 1 } do
				lay("SolarFrame", 0, thin * 0.95, e * 0.11 * w, w * 0.94, thin, line, GRAY, METAL)
			end
		end
	end,
}

KINDS["Do Not Enter Sign"] = {
	high = function(_: any, w: number): number
		return w
	end,
	draw = function(L: any, set: any, low: number)
		local w = L.size
		local mid = low + w / 2
		if american(set) then
			L.block("SignBack", 0, 0, mid, w, w, GRAY)
			L.block("SignEdge", 1, 0, mid, w, w, WHITE)
			L.disc("SignFace", 2, 0, mid, 0.94 * w, RED)
			-- (its words over and under the bar)
			local p = L.block("SignFace", 3, 0, mid, 0.74 * w, 0.52 * w, RED)
			write(p, "DO NOT", 0, 0.17 * w, 0.68 * w, 0.12 * w, WHITE)
			write(p, "ENTER", 0, -0.17 * w, 0.68 * w, 0.12 * w, WHITE, { gui = "Text2" })
			L.block("SignPlate", 4, 0, mid, 0.74 * w, 0.14 * w, WHITE)
		else
			L.disc("SignBack", 0, 0, mid, w, GRAY)
			L.disc("SignEdge", 1, 0, mid, w, WHITE)
			L.disc("SignFace", 2, 0, mid, 0.95 * w, RED)
			L.block("SignPlate", 3, 0, mid, 0.72 * w, 0.16 * w, WHITE)
		end
		L.straps(mid, w)
	end,
}

KINDS["One Way Sign"] = {
	high = function(_: any, w: number): number
		return FLAT * w
	end,
	-- (o.arrow: which way its arrow points, 1: along x)
	draw = function(L: any, set: any, low: number, o: any)
		local w, h = L.size, FLAT * L.size
		local mid = low + h / 2
		local us = american(set)
		L.block("SignBack", 0, 0, mid, w, h, GRAY)
		L.block("SignEdge", 1, 0, mid, w, h, WHITE)
		L.block("SignFace", 2, 0, mid, 0.97 * w, h - 0.03 * w, if us then BLACK else BLUE)
		local e = o.arrow or 1
		local thick, head, wide = if us then 0.15 * w else 0.1 * w, 0.2 * w, 0.28 * w
		-- (from its tail to its head, that reaching a hair into it)
		local tail, neck, tip = -0.43 * w, 0.23 * w, 0.43 * w
		local shaft = L.block("SignPlate", 3, e * (tail + neck) / 2, mid, neck - tail, thick, WHITE)
		L.triangle("SignPlate", 3, e * (tip - head), mid, wide, head, -90 * e, WHITE)
		if us then
			write(shaft, "ONE WAY", 0, 0, 0.6 * w, 0.1 * w, BLACK)
		end
		L.straps(mid, h * 0.9)
	end,
}

--------------------------------------------------------------------------------
-- Speed cameras
--------------------------------------------------------------------------------

local CAMERA = "Speed Camera"

-- What CameraParts is asked for with settings `set`; side: which way along x the road is; foot: how far what it stands on goes on down. (Its pole has its
-- own color, unless it was given another than the signs' posts'.)
function SignParts.camera(set: any, side: number?, foot: number?): any
	local color = get(set, "SignPostColor")
	return {
		models = get(set, "CameraModels"), sign = get(set, "CameraSign") == true, flash = get(set, "CameraFlash") == true, side = side, foot = foot,
		pole = if table.concat(color, ",") == table.concat(DEFAULTS.SignPostColor, ",") then nil else color,
	}
end

-- How big a Model of CameraParts is: { lo, hi (the box round it, over its foot), low (how high what its pole carries begins), post (how wide it is at its
-- foot), pole (how thick that is) }.
function SignParts.measure(model: any): any
	local lo, hi, low, post, thick = Vector3.zero, Vector3.zero, math.huge, 0.3, 0.3
	for _, p in model:GetDescendants() do
		if not p:IsA("BasePart") then
			continue
		end
		local h, x, y, z = p.Size / 2, p.CFrame.XVector, p.CFrame.YVector, p.CFrame.ZVector
		local e = Vector3.new(
			math.abs(x.X) * h.X + math.abs(y.X) * h.Y + math.abs(z.X) * h.Z,
			math.abs(x.Y) * h.X + math.abs(y.Y) * h.Y + math.abs(z.Y) * h.Z,
			math.abs(x.Z) * h.X + math.abs(y.Z) * h.Y + math.abs(z.Z) * h.Z
		)
		local a, b = p.Position - e, p.Position + e
		lo, hi = lo:Min(a), hi:Max(b)
		if p.Name == "Pole" then
			thick = math.max(thick, 2 * math.min(e.X, e.Z))
		elseif a.Y > 2 then
			low = math.min(low, a.Y)
		end
		if a.Y < 0.5 then
			post = math.max(post, 2 * math.max(e.X, e.Z))
		end
	end
	return { lo = lo, hi = hi, low = math.min(low, hi.Y), post = post, pole = thick }
end
-- (a camera's with settings `set`, each look's once: of simple parts, which have SR Studios' measures and are there from the start)
local measured: { [string]: any } = {}
local function cameraSize(set: any): any
	local look = SignParts.camera(set)
	local key = string.format("%s %s", tostring(look.sign), tostring(look.flash))
	if not measured[key] then
		look.models = "Simple Parts"
		local model = CameraParts.build(look)
		measured[key] = SignParts.measure(model)
		model:Destroy()
	end
	return measured[key]
end

-- Puts what a Model of CameraParts holds into parent, `up` studs over `frame`. Returns how many parts.
function SignParts.setUp(parent: any, frame: any, model: any, up: number): number
	local made = 0
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CFrame = frame * CFrame.new(0, up, 0) * p.CFrame
			made += 1
		end
	end
	local main = model:FindFirstChild("Main")
	for _, from in if main then { main, model } else { model } do
		for _, c in from:GetChildren() do
			c.Parent = if c == main then nil else parent
		end
	end
	model:Destroy()
	return made
end

--------------------------------------------------------------------------------
-- All of one
--------------------------------------------------------------------------------

-- How thick the post of a sign of kind `what` with settings `set` is (a speed reminder's carries more).
local function postOf(what: string, set: any): number
	if what == CAMERA then
		return cameraSize(set).pole
	end
	local size, high = number(set, "SignSize", 1, 20), number(set, "SignHeight", 1, 40)
	return math.clamp(math.max(0.085 * size, 0.022 * high), 0.18, 1.4) * (if get(set, "SignPost") == "Wood" then 1.35 else 1)
		* (if what == "Speed Reminder Sign" then 1.3 else 1)
end

-- How big a sign of kind `what` with settings `set` is: { half (from the middle of its post out to either side), front, back (how far it
-- reaches from there toward whoever reads it, and away), low (how high its lowest edge is over what it stands on), top, post }.
function SignParts.size(what: string, set: any): any
	if what == CAMERA then
		local z = cameraSize(set)
		return { half = math.max(z.hi.X, -z.lo.X), front = -z.lo.Z, back = z.hi.Z, low = z.low, top = z.hi.Y, post = z.post }
	end
	local kind = KINDS[what]
	local w, low, post = number(set, "SignSize", 1, 20), number(set, "SignHeight", 1, 40), postOf(what, set)
	local L = sheet(nil, CFrame.identity, w, post)
	local front, back = -L.front(5), post / 2
	if what == "Speed Reminder Sign" then
		back += 0.22 * w
		if get(set, "ReminderSolar") == true then
			front = math.max(front, DEEP / 2 * w)
			back = math.max(back, DEEP / 2 * w)
		end
	end
	local top = low + kind.high(set, w)
	return { half = w / 2, front = front, back = back, low = low, top = top + (if kind.more then kind.more(set, w) else 0), post = post }
end

-- A sign of kind `what` with settings `set` into parent, in `frame` (see above); o: { up (how much higher than Sign Height has it, over the
-- frame), foot (how far its post goes on down), base (true: a collar where that goes in), arrow (a one way sign's: which way along x), side (a speed
-- camera's: which way along x the road is) }. Where main is given, all but the post goes in there. Returns how many parts.
function SignParts.build(parent: any, frame: any, what: string, set: any, o: any, main: any?): number
	if what == CAMERA then
		-- (where the ground lies far under the road, what it stands on is as much higher)
		local up = o.up or 0
		return SignParts.setUp(main or parent, frame, CameraParts.build(SignParts.camera(set, o.side, up + (o.foot or 0.5))), up)
	end
	local kind = KINDS[what]
	local w, post = number(set, "SignSize", 1, 20), postOf(what, set)
	local low = number(set, "SignHeight", 1, 40) + (o.up or 0)
	local high = kind.high(set, w)
	local L = sheet(main or parent, frame, w, post)
	-- (its post: up behind the sign, or on to what stands on top of it)
	local top = low + high * (if what == "Yield Sign" or get(set, "SignStyle") == "Japan" then 0.97 else 0.95)
	if kind.more and kind.more(set, w) > 0 then
		top = low + high + OVER * w
	end
	local style, color = get(set, "SignPost"), get(set, "SignPostColor")
	-- (its end inside the solar panel's frame)
	local tip = if kind.more and kind.more(set, w) > 0 then top - 0.05 * w else top
	if style == "Wood" and table.concat(color, ",") == table.concat(DEFAULTS.SignPostColor, ",") then
		-- (wood's own color, unless it was given another than the metal posts')
		color = WOOD
	end
	local P = kit(parent, frame)
	local foot = o.foot or 0.5
	if style == "Square" or style == "Wood" then
		P.block("SignPost", 0, (tip - foot) / 2, 0, post, tip + foot, post, color, if style == "Wood" then TIMBER else METAL)
	else
		P.rod("SignPost", 0, (tip - foot) / 2, 0, post, tip + foot, color, METAL)
	end
	if o.base then
		local tall = math.clamp(post * 0.7, 0.15, 0.6)
		local p = P.rod("SignBase", 0, tall / 2 - 0.04, 0, post * 2.1, tall, GRAY, METAL)
		p.CanCollide = false
	end
	kind.draw(L, set, low, { arrow = o.arrow, top = top })
	return L.K.made + P.made
end

-- What holds the post of a sign of kind `what` beside a deck: an arm from the deck's side, `reach` studs off, to it, and a plate there, `down`
-- under the frame (nil: right under it).
-- toward: which way along x the deck is, or along z for a sign read from the road: { x, z }. Returns how many parts.
function SignParts.arm(parent: any, frame: any, what: string, set: any, reach: number, down: number?, toward: { number }): number
	local K = kit(parent, frame)
	local post = postOf(what, set)
	local thick = math.clamp(post * 0.8, 0.2, 0.8)
	local x, z, y = toward[1], toward[2], -(down or thick / 2)
	local long = math.max(reach + 0.15, 0.1)
	local turn = CFrame.Angles(0, if x ~= 0 then math.pi / 2 else 0, 0)
	K.block("SignBracket", x * long / 2, y, z * long / 2, thick, thick, long, GRAY, METAL, turn).CanCollide = false
	K.block("SignBracket", x * reach, y, z * reach, thick * 2.2, thick * 2.2, 0.12, GRAY, METAL, turn).CanCollide = false
	return K.made
end

return SignParts
