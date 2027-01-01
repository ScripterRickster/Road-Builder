--[[
	RailStrip: The track the panel's settings build, seen from above, for the top of Rail's list, as RoadStrip has the road for Road's: everything
	where Rails, Wires and Trackside lay it out across, as wide as it's built and in its own color: its bed (ballast with a few stones in it, its
	sloping sides darker), sleepers as long, wide and far apart as they're set (a stud along the track is as big as one across it; where they'd be
	too thin to be seen there are fewer, each as much wider: see LEAST), rails with a light line on their heads, masts with what they hold the wires
	by, signals with their light; and under it the track in words. Pointing at a piece lights it up and names it in that line; a click opens the page
	that sets it, at its fields. What there's none of (see ADDS) is offered beside it as a "+": that turns it on and opens its page. A track that's a
	model of your own isn't drawn, the strip says which it is; bridges, tunnels, banked track, switches and buffer stops don't show. It's drawn again
	after every change, with the same frames, while it's in sight.
]]

local Config = require(script.Parent.Config)
local Features = require(script.Parent.Features)
local OwnModels = require(script.Parent.OwnModels)
local Rails = require(script.Parent.Rails)
local RoadStrip = require(script.Parent.RoadStrip)
local Trackside = require(script.Parent.Trackside)
local Wires = require(script.Parent.Wires)

local S = Config.S
local toColor = Config.toColor
local C = Enum.StudioStyleGuideColor

-- (as RoadStrip has them) how high the strip is, how far under it the line in words lies, and how high that is; a "+": its size, how wide it is with
-- its name in it, and how wide a strip has room for that; how much of the strip a thin piece has, to point at, where there's room
local HIGH, GAP, LINE = 60, 3, 18
local ADD, NAMED, ROOMY = 16, 72, 380
local THIN = 9
-- the most pixels to a stud: so that three sleepers or more show, as far apart as they're laid
local MOST = 6.5
-- the thinnest a sleeper's drawn
local LEAST = 2
-- ballast has a stone in each square of so many pixels, or of more where that'd be more than so many stones
local STONE, STONES = 6, 240
-- a mast's footing, a signal's head (across and along), in studs (see Wires, Trackside); how far up and down the strip signals stand, of its height
local FOOTING, HEAD_W, HEAD_D, STANDS = 1.7, 1.75, 0.9, 0.3

local WIRING = "Wires / Signals"
-- What's drawn, the lowest first.
local LAYER: { [string]: number } = {}
for i, kind in { "Bed", "Side", "Stone", "Pad", "Sleeper", "Rail", "Light", "Wire", "Footing", "Arm", "Edge", "Mast", "Signal", "Lamp" } do
	LAYER[kind] = i
end
-- What's offered while there's none: on which side of the strip, the setting and what it's put to, its page and fields, in words; of: whose color the "+" has.
local ADDS = {
	{
		name = "Track", side = 1, key = "TrackCount", value = 2, page = "Rails", fields = { "Tracks (side by side)", "Track Spacing (middle to middle)" },
		says = "Add a second track", done = "There are two tracks now.", of = "TrackBedColor",
	},
	{
		name = "Wires", side = -1, key = "OverheadWires", value = true, page = WIRING, fields = { "Overhead Wires" }, says = "Add overhead wires",
		done = "Overhead Wires is on.", of = "WireMastColor",
	},
	{
		name = "Signals", side = -1, key = "RailSignals", value = true, page = WIRING, fields = { "Rail Signals" }, says = "Add signals",
		done = "Rail Signals is on.",
	},
}
-- The colors that show, which the color picker changes before they're saved.
local COLORS = { "TrackBedColor", "TrackRailColor", "TrackSleeperColor", "WireMastColor", "WireColor" }
local BEDS: { [string]: string } = { Ballast = "Ballast", ["Concrete Slab"] = "Concrete slab", Street = "Street", Grass = "Grass" }
local BLACK, GREY = Color3.fromRGB(24, 24, 26), Color3.fromRGB(92, 95, 98)
local CONCRETE, WHITE = Color3.fromRGB(158, 156, 150), Color3.fromRGB(240, 240, 240)

-- The stones in ballast, the same each time: where in its square each lies (from 0 to 1), how wide and high it is, how much darker or lighter.
local GRAIN: { { number } } = {}
do
	local seed = 1231
	local function roll(n: number): number
		seed = seed * 16807 % 2147483647
		return seed % n
	end
	local tones = { 0.78, 0.86, 1.1, 1.18 }
	for k = 1, 331 do
		GRAIN[k] = { roll(101) / 100, roll(101) / 100, 1 + roll(3), 1 + roll(2), tones[1 + roll(4)] }
	end
end

local RailStrip = {}

local function round(n: number): number
	return math.round(n * 100) / 100
end
local function studs(n: number): string
	return string.format("%g stud%s", round(n), if round(n) == 1 then "" else "s")
end
-- (by: darker under 1, lighter over it)
local function tone(color: any, by: number): any
	return if by <= 1 then Color3.new(color.R * by, color.G * by, color.B * by) else color:Lerp(Color3.new(1, 1, 1), by - 1)
end
-- (what Rails gives the pieces of a bed that have no color to set)
local looks: { [string]: any } = {}
local function colorOf(look: string): any
	looks[look] = looks[look] or Rails.part("TrackBeam", look).Color
	return looks[look]
end

--------------------------------------------------------------------------------
-- What there is across the track
--------------------------------------------------------------------------------

-- In studs, out to the right of its middle: L (see Rails.layout), lo and hi (where all of it ends), beds ({ lo, hi, color, stones, sides (raised: with
-- dark edges) }), pad (what each rail lies on there: { wide, color }; nil: nothing of its own), apart (how far from one sleeper to the next), held (what
-- holds its wires up: see Wires.across; nil: it has none), signals ({ x, lo, hi, dir }); and what's to be said of each kind of piece: of[name] = { page,
-- says, fields }.
local function measured(): any
	local L = Rails.layout()
	local count, bed = #L.centers, toColor(S.TrackBedColor)
	local r: any = { L = L, lo = -L.half, hi = L.half, beds = {}, signals = {}, of = {} }
	local function reach(a: number, b: number)
		r.lo, r.hi = math.min(r.lo, a), math.max(r.hi, b)
	end
	for _, sl in L.slopes do
		table.insert(r.beds, { lo = math.min(sl.x0, sl.x1), hi = math.max(sl.x0, sl.x1), color = tone(bed, 0.76), stones = true })
	end
	for i, st in L.strips do
		if st[2] == "TrackBed" then
			table.insert(r.beds, { lo = st[3], hi = st[4], color = bed, stones = L.bed == "Ballast", sides = i > 1 })
		else
			r.pad = { wide = st[4] - st[3], color = colorOf(st[2]) }
		end
	end
	local of = r.of
	of.Bed = {
		page = "Rails", fields = { "Track Bed", "Bed Shoulder (each side)", "Bed Color" },
		says = string.format("%s: %s wide", BEDS[L.bed] or "Track bed", studs(2 * L.flat)),
	}
	of.Rail = {
		page = "Rails", fields = { "Gauge (between the rails)", "Rail Width", "Rail Color" },
		says = string.format("Rails: %s apart, %g wide", studs(L.gauge), round(L.rw)),
	}
	if L.sleeper then
		r.apart = math.max(S.TrackSleeperSpacing, L.sleeper.width + 0.05)
		of.Sleeper = {
			page = "Rails", fields = { "Sleeper Spacing", "Sleeper Length", "Sleeper Width", "Sleeper Color" },
			says = string.format("Sleepers: %s long, one every %g", studs(L.sleeper.length), round(r.apart)),
		}
	end
	if count > 1 then
		of.Between = {
			page = "Rails", fields = { "Track Spacing (middle to middle)" },
			says = string.format("Tracks: %s, middle to middle", studs(L.centers[2] - L.centers[1])),
		}
	end
	if S.OverheadWires then
		r.held = Wires.across(L, S)
		for _, post in r.held.posts do
			reach(post.x - FOOTING / 2, post.x + FOOTING / 2)
		end
		if r.held.beam then
			reach(r.held.beam[1], r.held.beam[2])
		end
		of.Wire = {
			page = WIRING, fields = { "Wire Height (over the rails)", "Wire Color" }, says = string.format("Wires: %s over the rails", studs(S.WireHeight)),
		}
		of.Mast = {
			page = WIRING, fields = { "Masts", "Mast Style", "Mast Spacing (at most)", "Mast Color" },
			says = string.format("Masts: %s apart at most", studs(S.WireSpacing)),
		}
	end
	if S.RailSignals then
		local style = Trackside.styleOf(S)
		local at = Trackside.standing(L, S, style, Trackside.hand(S))
		-- (how far its head reaches toward its track, and away from it)
		local near, far = math.min(style.near, HEAD_W / 2), math.min(style.far, HEAD_W / 2)
		for j in L.centers do
			for _, dir in { 1, -1 } do
				local one = at(j, dir)
				if one then
					local lo, hi = one.x - (if one.right > 0 then near else far), one.x + (if one.right > 0 then far else near)
					reach(lo, hi)
					table.insert(r.signals, { x = one.x, lo = lo, hi = hi, dir = dir })
				end
			end
		end
		of.Signal = {
			page = WIRING, fields = { "Signal Style", "Signal Spacing", "Showing" },
			says = string.format("Signals: one every %s, %s", studs(S.SignalSpacing), string.lower(S.SignalAspect)),
		}
	end
	return r
end

-- The track in words.
local function inWords(): string
	local L = Rails.layout()
	local n = #L.centers
	return string.format("%d track%s, %s between the rails", n, if n == 1 then "" else "s", studs(L.gauge))
end

--------------------------------------------------------------------------------
-- The strip
--------------------------------------------------------------------------------

-- Lays the strip in `parent`, as wide as that: ui, open and what's returned as RoadStrip.lay has them.
function RailStrip.lay(ui: any, parent: any, open: (page: string, fields: any?) -> ()): any
	local frame = Instance.new("Frame")
	frame.Name = "RailStrip"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, HIGH + GAP + LINE)
	local track = Instance.new("Frame")
	track.Name = "Track"
	track.ClipsDescendants = true
	track.BorderSizePixel = 1
	track.Size = UDim2.new(1, 0, 0, HIGH)
	ui.theme(track, "BackgroundColor3", C.InputFieldBackground)
	ui.theme(track, "BorderColor3", C.Border)
	track.Parent = frame

	local function label(name: string): any
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.SourceSans
		l.TextSize = 14
		ui.theme(l, "TextColor3", C.MainText)
		return l
	end
	local says = label("Says")
	says.Position = UDim2.fromOffset(0, HIGH + GAP)
	says.Size = UDim2.new(1, 0, 0, LINE)
	says.TextXAlignment = Enum.TextXAlignment.Left
	says.TextTruncate = Enum.TextTruncate.AtEnd
	says.Parent = frame
	local model = label("Model")
	model.Position, model.Size = UDim2.fromOffset(8, 4), UDim2.new(1, -16, 1, -8)
	model.TextWrapped = true
	model.Parent = track

	-- (what's pointed at: lit up)
	local glow = Instance.new("Frame")
	glow.Name = "Glow"
	glow.BorderSizePixel = 0
	glow.BackgroundTransparency = 0.7
	glow.ZIndex = 20
	glow.Visible = false
	local ring = Instance.new("UIStroke")
	ring.Thickness = 2
	ring.Parent = glow
	ui.theme(glow, "BackgroundColor3", C.DialogMainButton)
	ui.theme(ring, "Color", C.DialogMainButton)
	glow.Parent = track

	-- Things of one kind, kept from one drawing to the next: take() gives the next of them, done() hides those not taken.
	local pools: { any } = {}
	local function pool(make: () -> any): any
		local list, n = {}, 0
		local one = {
			take = function(): any
				n += 1
				if not list[n] then
					list[n] = make()
					list[n].Parent = track
				end
				list[n].Visible = true
				return list[n]
			end,
			done = function()
				for k = n + 1, #list do
					list[k].Visible = false
				end
				n = 0
			end,
		}
		table.insert(pools, one)
		return one
	end
	local paint: { [string]: any } = {}
	for kind, layer in LAYER do
		paint[kind] = pool(function(): any
			local f = Instance.new("Frame")
			f.Name = kind
			f.BorderSizePixel = 0
			f.ZIndex = layer
			if kind == "Lamp" then
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(1, 0)
				corner.Parent = f
			end
			return f
		end)
	end
	local function bar(kind: string, x0: number, y0: number, x1: number, y1: number, color: any)
		if x1 > x0 and y1 > y0 then
			local f = paint[kind].take()
			f.Position, f.Size = UDim2.fromOffset(x0, y0), UDim2.fromOffset(x1 - x0, y1 - y0)
			f.BackgroundColor3 = color
		end
	end

	-- (stale: something has changed since it was drawn; drawn: how wide it was then)
	local stale, drawn = false, 0
	-- What can be pointed at, one over another as they're drawn: the mouse is in all of those at once (inside), and points at the uppermost.
	local zoneOf: { [any]: any } = {}
	local inside: { [any]: boolean } = {}
	local pointed: any = nil
	-- The line under the strip: what's pointed at (link: a click does something), or else the track in words.
	local function tell(text: string?, link: boolean?)
		says.Text = text or (if OwnModels.of("Track", S) then "The model has its own rails and bed." else inWords())
		says.TextColor3 = settings().Studio.Theme:GetColor(if link then C.LinkText else C.MainText)
	end
	local function point(b: any)
		pointed = b
		local z = b and zoneOf[b]
		glow.Visible = z ~= nil
		if z then
			-- (its edge within the piece, or right round one that's small; never past the strip's)
			local dx, dy = if z.x1 - z.x0 > 12 then 2 else 0, if z.y1 - z.y0 > 12 then 2 else 0
			local x, y = math.max(z.x0 + dx, 2), math.max(z.y0 + dy, 2)
			glow.Position = UDim2.fromOffset(x, y)
			glow.Size = UDim2.fromOffset(math.max(math.min(z.x1 - dx, drawn - 2) - x, 1), math.max(math.min(z.y1 - dy, HIGH - 2) - y, 1))
			tell(z.of.says, Features.on(z.of.page))
		else
			tell(nil)
		end
	end
	local function uppermost()
		local top = nil
		for b in inside do
			if b.Visible and zoneOf[b] and (not top or zoneOf[b].rank > zoneOf[top].rank) then
				top = b
			end
		end
		point(top)
	end
	local zones = pool(function(): any
		local b = Instance.new("TextButton")
		b.BackgroundTransparency = 1
		b.AutoButtonColor = false
		b.Text = ""
		b.MouseEnter:Connect(function()
			-- (out of all it can't be in as well, if it wasn't told that it left them)
			local z = zoneOf[b]
			for other in inside do
				local o = zoneOf[other]
				if not (z and o) or o.left >= z.right or z.left >= o.right or o.top >= z.bottom or z.top >= o.bottom then
					inside[other] = nil
				end
			end
			inside[b] = true
			uppermost()
		end)
		b.MouseLeave:Connect(function()
			if inside[b] then
				inside[b] = nil
				uppermost()
			end
		end)
		b.MouseButton1Click:Connect(function()
			local z = zoneOf[b]
			if z and Features.on(z.of.page) then
				table.clear(inside)
				point(nil)
				open(z.of.page, z.of.fields)
			end
		end)
		return b
	end)
	-- (rank: how far up it lies; where it's thinner than `least` pixels either way it has that much to point at)
	local function zone(name: string, of: any, rank: number, x0: number, y0: number, x1: number, y1: number, least: number?)
		x0, y0, x1, y1 = math.max(x0, 0), math.max(y0, 0), math.min(x1, drawn), math.min(y1, HIGH)
		if not of or x1 <= x0 or y1 <= y0 then
			return
		end
		local more = math.floor(math.clamp(least or 1, 1, THIN))
		local left, top, right, bottom = x0, y0, x1, y1
		if right - left < more then
			left = math.clamp(math.round((x0 + x1 - more) / 2), 0, math.max(drawn - more, 0))
			right = left + more
		end
		if bottom - top < more then
			top = math.clamp(math.round((y0 + y1 - more) / 2), 0, HIGH - more)
			bottom = top + more
		end
		local b = zones.take()
		b.Name, b.ZIndex = name, 20 + rank
		b.Position, b.Size = UDim2.fromOffset(left, top), UDim2.fromOffset(right - left, bottom - top)
		zoneOf[b] = { of = of, rank = rank, x0 = x0, y0 = y0, x1 = x1, y1 = y1, left = left, top = top, right = right, bottom = bottom }
	end

	local refresh: () -> ()
	-- the "+" buttons
	local adds: { [any]: any } = {}
	for _, of in ADDS :: { any } do
		local b = Instance.new("TextButton")
		b.Name = "Add " .. of.name
		b.AutoButtonColor = false
		b.BorderSizePixel = 1
		b.Font = Enum.Font.SourceSansSemibold
		b.ZIndex = 40
		ui.theme(b, "BorderColor3", C.Border)
		b.Parent = track
		-- (in the color of what it adds)
		local function dress()
			local color = if of.of then toColor(S[of.of]) else BLACK
			local light = 0.3 * color.R + 0.59 * color.G + 0.11 * color.B > 0.55
			local th = settings().Studio.Theme
			b.BackgroundColor3 = if pointed == b then th:GetColor(C.DialogMainButton) else color
			b.TextColor3 = if pointed == b then th:GetColor(C.DialogMainButtonText) elseif light then Color3.fromRGB(40, 40, 40) else WHITE
		end
		adds[b] = dress
		b.MouseEnter:Connect(function()
			table.clear(inside)
			point(nil)
			pointed = b
			dress()
			tell(of.says, true)
		end)
		b.MouseLeave:Connect(function()
			-- (the next one may have been entered before this is left)
			if pointed == b then
				point(nil)
			end
			dress()
		end)
		b.MouseButton1Click:Connect(function()
			Config.recover()
			S[of.key] = of.value
			Config.save()
			if ui.refreshField and ui.refreshField[of.key] then
				ui.refreshField[of.key]()
			end
			table.clear(inside)
			point(nil)
			refresh()
			if ui.setStatus then
				ui.setStatus(of.done)
			end
			open(of.page, of.fields)
		end)
		of.button = b
	end

	-- Ballast's stones between x0 and x1, px pixels to a stud, one in each square of `every` pixels; skip: which of them it begins with.
	local function stones(x0: number, x1: number, px: number, color: any, every: number, skip: number)
		local cols, rows = math.max(math.floor((x1 - x0) / every), 1), math.max(math.floor(HIGH / every), 1)
		local dx, dy, most = (x1 - x0) / cols, HIGH / rows, math.clamp(math.round(px * 0.45), 1, 3)
		for i = 0, cols - 1 do
			for j = 0, rows - 1 do
				local g = GRAIN[(i * 37 + j * 101 + skip) % #GRAIN + 1]
				local w, h = math.min(g[3], most, x1 - x0), math.min(g[4], most)
				local x, y = math.floor(x0 + i * dx + g[1] * math.max(dx - w, 0)), math.floor(j * dy + g[2] * math.max(dy - h, 0))
				bar("Stone", x, y, math.min(x + w, x1), y + h, tone(color, g[5]))
			end
		end
	end

	-- Draws what's been measured, as big as there's room for between `left` and `right`, pixels across the strip.
	local function draw(r: any, left: number, right: number)
		local L, of = r.L, r.of
		local px = math.min((right - left) / (r.hi - r.lo), MOST)
		-- (all of it on whole pixels, and the same either side of the middle, as of each track's)
		local zero = math.round((left + right - (r.lo + r.hi) * px) / 2)
		local function X(v: number): number
			return zero + math.round(v * px)
		end
		local area = 0
		for _, b in r.beds do
			area += if b.stones then (b.hi - b.lo) * px * HIGH else 0
		end
		local every = math.max(STONE, math.sqrt(area / STONES))
		for i, b in r.beds do
			local x0, x1 = X(b.lo), X(b.hi)
			bar("Bed", x0, 0, x1, HIGH, b.color)
			if b.stones then
				stones(x0, x1, px, b.color, every, i * 53)
			elseif b.sides and x1 - x0 > 6 then
				local dark = tone(b.color, 0.75)
				bar("Side", x0, 0, x0 + 1, HIGH, dark)
				bar("Side", x1 - 1, 0, x1, HIGH, dark)
			end
		end
		if #r.beds > 0 then
			zone("Track Bed", of.Bed, 1, X(-L.half), 0, X(L.half), HIGH)
		end

		-- the sleepers' width and how far it is from one to the next, in pixels
		local sl = L.sleeper
		local thick, pitch = 0, 1
		if sl then
			local more = math.max(LEAST / (sl.width * px), 1)
			thick = math.round(sl.width * px * more)
			pitch = math.max(math.round(r.apart * px * more), thick + 1)
		end
		local wood, steel = toColor(S.TrackSleeperColor), toColor(S.TrackRailColor)
		local shine = tone(steel, 1.45)
		local foot, head = math.max(math.round(Rails.footOf(L) * px), 1), math.max(math.round(L.rw * px), 1)
		-- (how far out from the track's middle a rail's foot begins; what a thin piece has to point at: no more than a third of the gauge)
		local inner = math.floor((L.gauge + L.rw) / 2 * px - foot / 2 + 0.5)
		local room = L.gauge * px / 3
		for j, c in L.centers do
			local m, next = X(c), L.centers[j + 1]
			local half = math.round((if sl then sl.length / 2 else L.gauge / 2 + L.rw) * px)
			if next then
				-- (from this track's sleepers to the next one's)
				zone("Between Tracks", of.Between, 2, m + half, 0, X(next) - half, HIGH)
			end
			if sl then
				local n, shown = math.ceil(HIGH / pitch / 2), false
				local function sleeper(y: number)
					-- (not a mere line of one at the strip's edges)
					if math.min(y + thick, HIGH) - math.max(y, 0) >= LEAST then
						shown = true
						bar("Sleeper", m - half, y, m + half, y + thick, wood)
						if thick >= 5 then
							zone("Sleepers", of.Sleeper, 3, m - half, y, m + half, y + thick)
						end
					end
				end
				for k = -n, n - 1 do
					-- (none in the strip's middle, where a mast stands)
					sleeper(math.floor(HIGH / 2 + (k + 0.5) * pitch - thick / 2 + 0.5))
				end
				if not shown then
					-- (further apart than the strip is long: one of them all the same)
					sleeper(math.floor((HIGH / 2 - thick) / 2))
				end
				if thick < 5 then
					zone("Sleepers", of.Sleeper, 3, m - half, 0, m + half, HIGH)
				end
			end
			for _, x in { m - inner - foot, m + inner } do
				if r.pad then
					-- (as far out on either side of the rail)
					local more = math.max(math.round((r.pad.wide * px - foot) / 2), 1)
					bar("Pad", x - more, 0, x + foot + more, HIGH, r.pad.color)
				end
				bar("Rail", x, 0, x + foot, HIGH, steel)
				-- (the light on its head, which leaves something of its own color where it's one block, unless it's a mere line)
				local w = if head >= foot then math.max(foot - 1, 1) else head
				local at = x + math.floor((foot - w) / 2)
				bar("Light", at, 0, at + w, HIGH, shine)
				zone("Rails", of.Rail, 4, x, 0, x + foot, HIGH, room)
			end
		end

		local held = r.held
		if held then
			local pole, wire, mid = toColor(S.WireMastColor), toColor(S.WireColor), HIGH / 2
			local w = math.max(math.round(Wires.THICK * px), 1)
			for _, c in L.centers do
				local x = X(c) - math.floor(w / 2)
				bar("Wire", x, 0, x + w, HIGH, wire)
				zone("Wires", of.Wire, 5, x, 0, x + w, HIGH, room)
			end
			local function across(x0: number, x1: number, wide: number)
				local t = math.max(math.round(wide * px), 1)
				local top = mid - math.floor(t / 2)
				bar("Arm", x0, top, x1, top + t, pole)
				zone("Masts", of.Mast, 6, x0, top, x1, top + t, room)
			end
			for _, arm in held.arms do
				-- (a little past the wire)
				local from, to = X(arm.post.x), X(L.centers[arm.j])
				across(math.min(from, to - 1), math.max(from, to + 2), 0.17)
			end
			if held.beam then
				across(X(held.beam[1]), X(held.beam[2]), 0.42)
			end
			for _, post in held.posts do
				local x, f = X(post.x), math.max(math.round(FOOTING * px / 2), 2)
				bar("Footing", x - f, mid - f, x + f, mid + f, CONCRETE)
				-- (the mast, with a dark edge round it where there's room)
				local a = math.max(math.round(0.36 * px), 1)
				bar("Mast", x - a, mid - a, x + a, mid + a, pole)
				if f > a + 1 then
					bar("Edge", x - a - 1, mid - a - 1, x + a + 1, mid + a + 1, tone(pole, 0.45))
				end
				zone("Masts", of.Mast, 7, x - f, mid - f, x + f, mid + f, THIN)
			end
		end

		local lit = toColor((Trackside.LAMPS[S.SignalAspect] or Trackside.LAMPS.Green)[2])
		for _, one in r.signals do
			-- (each with its face to the trains that come to it: those going up the strip from below)
			local y = math.round(HIGH * (0.5 + one.dir * STANDS))
			local wide = math.max(X(one.hi) - X(one.lo), 4)
			local x0 = math.clamp(X(one.lo) + math.floor((X(one.hi) - X(one.lo) - wide) / 2), left, right - wide)
			local x1, deep, size = x0 + wide, math.max(math.round(HEAD_D * px), 3), math.clamp(math.round(0.9 * px), 4, wide)
			local top = y - math.floor(deep / 2)
			-- (with an edge where there's room, to be seen over a dark ground)
			local edge = if wide >= 8 and deep >= 5 then 1 else 0
			bar("Edge", x0, top, x1, top + deep, GREY)
			bar("Signal", x0 + edge, top + edge, x1 - edge, top + deep - edge, BLACK)
			local x = math.floor((x0 + x1 - size) / 2)
			local at = if one.dir > 0 then top + deep - math.floor(size / 2) else top + math.floor(size / 2) - size
			bar("Lamp", x, at, x + size, at + size, lit)
			zone("Signals", of.Signal, 8, x0, math.min(top, at), x1, math.max(top + deep, at + size), THIN)
		end
	end

	local function wideNow(): number
		return math.max(math.floor(track.AbsoluteSize.X), 40)
	end
	function refresh()
		local w = wideNow()
		local own = OwnModels.of("Track", S)
		stale, drawn = false, w
		table.clear(zoneOf)
		-- the "+" buttons, one under another at each edge, and the room they take
		local roomy = w >= ROOMY
		local each, sides = if roomy then NAMED else ADD, { [-1] = {}, [1] = {} } :: { [number]: { any } }
		for _, of in ADDS :: { any } do
			of.button.Visible = not own and Features.on(of.page) and (if of.key == "TrackCount" then math.round(S.TrackCount) < 2 else not S[of.key])
			if of.button.Visible then
				table.insert(sides[of.side], of)
			end
		end
		for side, list in sides do
			for k, of in list do
				of.button.Position = UDim2.fromOffset(if side < 0 then 4 else w - 4 - each, math.floor((HIGH - #list * (ADD + 3) + 3) / 2) + (k - 1) * (ADD + 3))
				of.button.Size = UDim2.fromOffset(each, ADD)
				of.button.Text = if roomy then "+ " .. of.name else "+"
				of.button.TextSize = if roomy then 13 else 16
			end
		end
		model.Visible = own ~= nil
		if own then
			model.Text = string.format("This track is built from a model of your own: %s.", own.name)
			zone("Your Model", { page = "Rails", fields = { "Piece", "Model" }, says = "A model of your own" }, 1, 0, 0, w, HIGH)
		else
			draw(measured(), if #sides[-1] > 0 then each + 9 else 0, w - (if #sides[1] > 0 then each + 9 else 0))
		end
		for _, one in pools do
			one.done()
		end
		-- (still pointed at, if it's still there: what it is now)
		if not (pointed and adds[pointed] and pointed.Visible) then
			uppermost()
		end
		for _, dress in adds do
			dress()
		end
	end

	-- After each change, one drawing for all of those made at once, and none before it's in sight (see RoadStrip).
	local waiting = false
	local function later()
		stale = true
		if not waiting then
			waiting = true
			task.defer(function()
				waiting = false
				if stale and RoadStrip.seen(frame) then
					refresh()
				end
			end)
		end
	end
	table.insert(Config.onSave, later)
	if ui.shows then
		table.insert(ui.shows, later)
	end
	-- (a color while it's being picked)
	for _, key in if ui.refreshField then COLORS else {} do
		local before = ui.refreshField[key]
		ui.refreshField[key] = function()
			if before then
				before()
			end
			later()
		end
	end
	track:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if wideNow() ~= drawn then
			later()
		end
	end)
	settings().Studio.ThemeChanged:Connect(later)
	frame.Parent = parent
	refresh()
	return { frame = frame, height = HIGH + GAP + LINE, refresh = refresh, show = function(anew: boolean?)
		if anew or stale then
			refresh()
		end
	end }
end

return RailStrip
