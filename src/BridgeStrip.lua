--[[
	BridgeStrip: The strip at the top of Bridges' list (see Places): the bridge the panel's settings build, as a picture of it from the side, over the water,
	in the same style as the road from above (RoadStrip), everything as far apart, as high and as thick to one another as Bridges builds it and in its own
	color: the deck, its piers and abutments, a truss's members, an arch, towers, cables and hangers, pylons and their stays. It's seen a little from ahead
	too, so what's on the far side of the road shows to the left of what's near: two columns are two, and an A-frame is one. The settings don't say how long
	a bridge is: this one has the length that shows its type (see measures), and is as high as that needs. A bridge model of your own is only its deck here.
	Pointing at a piece names it, a click opens what sets it.
]]

local Config = require(script.Parent.Config)
local Bridges = require(script.Parent.Bridges)
local Lanes = require(script.Parent.Lanes)
local PieceTemplates = require(script.Parent.PieceTemplates)
local StripPicture = require(script.Parent.StripPicture)
local Templates = require(script.Parent.Templates)

local S = Config.S
local toColor = Config.toColor
local shade, studs = StripPicture.shade, StripPicture.studs

-- in pixels: the room over it, how deep the water is, how much ground there is at each end at the least
local OVER, WATER, BANK = 4, 7, 14
-- an edge girder's top over the road, as Bridges has it
local EDGE = 1.2
local GROUND, LAKE = Color3.fromRGB(98, 122, 78), Color3.fromRGB(88, 136, 172)
-- The colors that show, which the color picker changes before they're saved.
local COLORS = {
	"BridgeDeckColor", "PierColor", "TowerColor", "SteelColor", "CableColor", "RoadColor", "SidewalkColor", "PlatformColor", "BarrierColor", "RailColor",
	"PostColor",
}
local DECKS = { ["Box Girder"] = "Box girder", ["I-Beams"] = "I-beams", Slab = "Slab" }
local PIERS = { Hammerhead = "Hammerhead pier", ["Twin Columns"] = "Twin columns", ["Round Columns"] = "Round columns", Wall = "Wall pier" }

local BridgeStrip: any = {}

local function clearance(): number
	return math.max(tonumber(S.OverheadClearance) or 17, 2)
end

-- How long the bridge in the picture is at the least (so its type shows: a few whole spans, towers and what's between them), how high it stands over the
-- road (over), and how high over the water it has to be (need), L studs long. b: its deck (Bridges.section), with its pylons (see Bridges.pylonOf).
local function measures(b: any): any
	local kind, girder = S.BridgeType, -b.girderBottom
	local spacing = math.max(S.PierSpacing, 8)
	local function spans(near: number): number
		return math.min(spacing * math.clamp(math.round(near / spacing), 2, 40), 480)
	end
	local m: any = { least = if S.PierStyle == "None" then 130 else spans(250) }
	function m.over(_: number): number
		return 4
	end
	function m.need(_: number): number
		return girder + 18
	end
	if kind == "Truss" then
		local h = math.max(S.TrussHeight, 3)
		m.least = math.max(if S.PierStyle == "None" then 130 else spans(250), 3 * h)
		if S.TrussPosition == "Deck" then
			m.need = function(): number
				return h - b.deckBottom + 10
			end
		else
			m.over = function(): number
				return math.max(h + 0.5, 4)
			end
		end
	elseif kind == "Cantilever" then
		local h = math.max(S.CantileverHeight, math.max(S.TrussHeight, 3) + 2)
		m.least = math.max(220, 5.2 * h)
		if S.TrussPosition == "Deck" then
			m.need = function(): number
				return h - b.deckBottom + 10
			end
		else
			m.over = function(): number
				return h + 0.5
			end
		end
	elseif kind == "Arch" then
		local share, thick = math.clamp(S.MainSpan, 20, 100) / 100, math.max(S.ArchWidth, 0.5)
		local function rise(L: number): number
			return if S.ArchRise > 0 then S.ArchRise else math.clamp(0.2 * share * L, 14, 150)
		end
		m.least = if S.ArchStyle == "Viaduct" then spans(250) else math.max(240, if S.ArchRise > 0 then 3.5 * S.ArchRise / share else 0)
		if S.ArchStyle == "Viaduct" then
			m.need = function(L: number): number
				local wide = L / math.max(1, math.round(L / spacing)) - math.max(S.PierWidth, 2)
				return 0.8 - b.deckBottom + thick + (if S.ArchRise > 0 then math.min(S.ArchRise, wide / 2) else wide / 2) + 10
			end
		elseif S.ArchStyle == "Deck" then
			m.need = function(L: number): number
				return girder + thick + (if S.ArchRise > 0 then S.ArchRise + 5 else 0.2 * share * L)
			end
		else
			m.over = function(L: number): number
				return rise(L) + thick
			end
			m.need = function(L: number): number
				return girder + math.max(if S.ArchStyle == "Tied" then 0 else 0.35 * rise(L) + 4, 14)
			end
		end
	elseif kind == "Suspension" then
		local H = math.max(S.TowerHeight, clearance() + 8)
		m.least = math.max(200, (if S.SuspensionLayout == "Single Tower" then 4.6 else 5.6) * H)
		m.over = function(): number
			return H + 2
		end
	elseif kind == "Cable-Stayed" then
		local H, count = b.pylon.H, math.clamp(math.round(S.PylonCount), 1, 8)
		m.least = math.max(200, if count == 1 then 4 * H elseif count == 2 then 5.4 * H else 3.5 * H,
			if count > 2 then 40 * (count - 1) / (math.clamp(S.MainSpan, 20, 90) / 100) + 4 else 0)
		m.over = function(): number
			return H + 2
		end
		if b.pylon.style == "Diamond" then
			m.need = function(): number
				return girder + 9.5 + 1.3 * b.pylon.out
			end
		end
	end
	return m
end

-- The bridge in words: the longest first (see StripPicture.lay).
local function inWords(pylon: any): { string }
	local kind, style = S.BridgeType, S.ArchStyle
	local piers = if S.PierStyle == "None" then "no piers" else string.format("a pier every %s", studs(S.PierSpacing))
	if kind == "Truss" then
		local name = if S.TrussPosition == "Deck" then "Truss bridge, under the deck" else S.TrussPosition .. " truss bridge"
		return { string.format("%s, %s high, %s", name, studs(S.TrussHeight), piers), string.format("%s, %s high", name, studs(S.TrussHeight)) }
	elseif kind == "Cantilever" then
		return { string.format("Cantilever bridge, %s high over its piers", studs(S.CantileverHeight)),
			string.format("Cantilever bridge, %s high", studs(S.CantileverHeight)) }
	elseif kind == "Arch" and style == "Viaduct" then
		return { string.format("Viaduct, a stone arch every %s", studs(S.PierSpacing)), string.format("Viaduct, an arch every %s", studs(S.PierSpacing)) }
	elseif kind == "Arch" then
		local high = if S.ArchRise > 0 then studs(S.ArchRise) .. " high" elseif style == "Deck" then "from the ground up" else "a fifth of its span high"
		return { string.format("%s arch bridge, %s", style, high), string.format("%s arch, %s", style, high) }
	elseif kind == "Suspension" then
		local H = studs(S.TowerHeight)
		return { string.format("Suspension bridge, %s %s high", if S.SuspensionLayout == "Single Tower" then "one tower" else "towers", H),
			string.format("Suspension bridge, %s high", H) }
	elseif kind == "Cable-Stayed" then
		local n = math.clamp(math.round(S.PylonCount), 1, 8)
		return { string.format("Cable-stayed bridge, %d pylon%s %s high", n, if n == 1 then "" else "s", studs(pylon.H)),
			string.format("Cable-stayed bridge, %s high", studs(pylon.H)) }
	elseif kind == "Custom" then
		local own = Templates.getTemplate("Bridge")
		return if own then { "A bridge model of your own: " .. own.Name, "Your own model: " .. own.Name }
			else { "A bridge model of your own: none is chosen yet", "Your own model: none chosen yet" }
	end
	return { "Beam bridge, " .. piers }
end

local function draw(pen: any, w: number, self: any): { string }
	local HIGH = pen.high
	local kind = S.BridgeType
	local b = Bridges.section()
	local clear = clearance()
	local tw = math.max(S.TowerWidth, 1)
	if kind == "Cable-Stayed" then
		local ok, layout = pcall(function(): any
			return Lanes.laneLayout(PieceTemplates.barrierWidths())
		end)
		b.layout = if ok then layout else nil
		local style, H, apex, mast = Bridges.pylonOf(b)
		-- (out: how far out under the deck its legs stand, those that lean: see Bridges' pylon)
		local yd, out = b.girderBottom - 1.5, math.max(b.xo[1], b.xo[-1]) + 0.3 + tw / 2
		for _ = 1, 2 do
			out = math.max(out, (b.halfW + 0.1 + tw / 2 * math.sqrt(1 + (out / math.max(apex - yd, 1)) ^ 2)) * (apex - yd) / math.max(apex - clear, 1))
		end
		b.pylon = { style = style, H = H, apex = apex, mast = mast, yd = yd, out = out }
	end
	local m = measures(b)
	-- (as long as fills the strip, where it's the height that's short)
	local room, tall = w - 2 * BANK, HIGH - OVER - WATER
	local L = m.least
	while L < 3 * m.least and room / L > tall / (m.over(L) + m.need(L)) do
		L *= 1.03
	end
	local px = math.min(room / L, tall / (m.over(L) + m.need(L)))
	local under = math.max(m.need(L), math.min(tall / px - m.over(L), 40))
	self.length, self.height = L, under
	local zero, road = (w - L * px) / 2, HIGH - WATER - under * px
	-- (x: how far across the road, + = near)
	local slant = math.min(0.5, 16 / b.deckW)
	local function X(s: number, x: number?): number
		return zero + (s + slant * (x or 0)) * px
	end
	local function Y(y: number): number
		return road - y * px
	end
	local deckTint, pierTint, steel = toColor(S.BridgeDeckColor), toColor(S.PierColor), toColor(S.SteelColor)
	local cable: any = pen.seen(toColor(S.CableColor))
	-- how high the ground is at s: down from under the deck's ends to the water
	local girder = -b.girderBottom
	local slope = math.min(0.2 * L, 1.2 * under)
	local function floor(s: number): number
		local u = math.clamp((math.min(s, L - s) - 3) / slope, 0, 1)
		return -math.min(girder + 2, under) - math.max(under - girder - 2, 0) * u * u * (3 - 2 * u)
	end
	local whole = pen.piece("Bridge", "Bridges", inWords(b.pylon)[1], { "Bridge Type" })
	whole.add(0, 0, w, HIGH)
	whole.all = true

	-- the water, the ground at each end and the road on that
	pen.box(0, HIGH - WATER, w, HIGH, LAKE)
	pen.box(0, HIGH - WATER, w, HIGH - WATER + 1, shade(LAKE, 1.3))
	local roadPx = math.max(math.round(S.Thickness * px), 1)
	local yRoad = math.round(road)
	for _, side in { 0, 1 } do
		local function at(s: number): number
			return if side == 0 then X(s) else X(L - s)
		end
		pen.box(if side == 0 then 0 else at(0), yRoad, if side == 0 then at(0) else w, HIGH, GROUND)
		local n, points = math.max(math.ceil((3 + slope) * px / 2), 1), {}
		for k = 0, n do
			local s = (3 + slope) * k / n
			if k > 0 then
				local s0 = (3 + slope) * (k - 1) / n
				local x0, x1 = math.round(at(s0)), math.round(at(s))
				pen.box(math.min(x0, x1), Y(floor((s + s0) / 2)) + 1, math.max(x0, x1), HIGH, GROUND)
			end
			if k % 2 == 0 or k == n then
				table.insert(points, { at(s), Y(floor(s)) + 1 })
			end
		end
		pen.curve(points, 2, GROUND)
		pen.box(if side == 0 then 0 else at(0), yRoad, if side == 0 then at(0) else w, yRoad + roadPx, toColor(S.RoadColor))
	end

	local named: { any } = {}
	-- A pier at s, its top at `top`: its columns as it's set, each with the side that's seen from ahead darker, and its cap over them.
	local function pier(s: number, top: number)
		local style = S.PierStyle
		if style == "None" then
			return
		end
		local wide = math.max(S.PierWidth, 0.5)
		local low = floor(s)
		local function post(x: number, across: number, along: number, y1: number, y0: number)
			local x0, x2 = X(s - along / 2, x - across / 2), X(s + along / 2, x + across / 2)
			local x1 = math.min(math.round(X(s - along / 2, x + across / 2)), math.round(x2) - 1)
			if x1 - math.round(x0) >= 1 then
				pen.box(x0, Y(y1), x1, Y(y0), shade(pierTint, 0.72))
			end
			pen.box(x1, Y(y1), x2, Y(y0), pierTint)
		end
		local spread = math.max(b.deckW / 2 - wide / 2 - 1, wide * 0.75)
		local cap = math.clamp(wide * 0.5, 1.5, 3)
		local reach = b.deckW * 0.45
		if style == "Wall" then
			post(b.mid, math.max(b.deckW * 0.85, wide), wide, top, low)
		else
			if style == "Hammerhead" then
				post(b.mid, wide * 1.5, wide, top - cap, low)
			else
				reach = spread + wide / 2 + 0.5
				for _, x in { b.mid - spread, b.mid + spread } do
					if style == "Round Columns" then
						-- (round: darker to both sides)
						local x0, x1 = math.round(X(s - wide / 2, x)), math.round(X(s + wide / 2, x))
						x1 = math.max(x1, x0 + 3)
						pen.box(x0, Y(top - cap), x1, Y(low), shade(pierTint, 0.7))
						pen.box(x0 + 1, Y(top - cap), x1 - 1, Y(low), shade(pierTint, 1.15))
					else
						post(x, wide, wide, top - cap, low)
					end
				end
			end
			post(b.mid, 2 * reach, wide + 0.5, top, top - cap)
		end
		local p = pen.piece("Pier " .. #named + 1, "Bridges", string.format("%s, %s wide, every %s", PIERS[style], studs(wide), studs(S.PierSpacing)),
			{ "Pier Style", "Pier Spacing" })
		p.add(X(s - wide / 2, b.mid - reach), Y(top), X(s + wide / 2, b.mid + reach), Y(low))
		table.insert(named, p)
	end
	local function piers(s0: number, s1: number, top: number)
		if s1 - s0 >= 1 then
			local count = math.max(0, math.ceil((s1 - s0) / math.max(S.PierSpacing, 8)) - 1)
			for k = 1, count do
				pier(s0 + (s1 - s0) * k / (count + 1), top)
			end
		end
	end
	-- (a solid one, an arch's: as wide as the bridge)
	local function solid(s: number, top: number, along: number, tint: any?)
		pen.box(math.floor(X(s - along / 2)), Y(top), math.ceil(X(s + along / 2)), Y(floor(s)), tint or pierTint)
	end
	-- What's in its place behind the deck, and what's drawn over it.
	local behind: { () -> () }, before: { () -> () } = {}, {}
	-- (where the deck has edge girders, and in which color; how far down its abutments show)
	local edge: any, foot = nil, -girder - 2
	local top = b.girderBottom

	-- A truss from a to c: its members as Bridges has them.
	local function web(a: number, c: number, deck: boolean, heightOf: (number) -> number, panels: number?)
		local n = panels or math.max(2, math.round((c - a) / math.max(S.TrussPanel, 2)))
		-- (no more than can be told apart)
		n = math.max(math.min(n, math.floor((c - a) * px / 5)), 2)
		n += n % 2
		local mw = math.max(S.MemberWidth, 0.2)
		local function at(k: number): number
			return a + (c - a) * k / n
		end
		local function full(k: number): any
			return { X(at(k)), Y(if deck then b.deckBottom - mw * 0.65 else EDGE - mw * 0.5) }
		end
		local function short(k: number): any
			local s = if S.TrussPattern == "Warren" then at(k + 0.5) else at(k)
			return { X(s), Y(if deck then b.deckBottom - heightOf(s) + mw * 0.65 else heightOf(s) - mw * 0.65) }
		end
		local chord, members = Bridges.trussMembers(n, full, short, S.TrussPattern)
		local tint: any = pen.seen(steel)
		for _, one in members do
			pen.line(one[1][1], one[1][2], one[2][1], one[2][2], math.max(math.round(mw * px), 1), tint)
		end
		pen.curve(chord, math.max(math.round(mw * 1.3 * px), 2), tint)
	end

	if kind == "Truss" then
		local deck, h = S.TrussPosition == "Deck", math.max(S.TrussHeight, 3)
		local count = if S.PierStyle == "None" then 1 else math.max(1, math.round(L / math.max(S.PierSpacing, 8)))
		local p = pen.piece("Truss", "Bridges", string.format("Truss: %s, %s high", S.TrussPattern, studs(h)), { "Truss Pattern", "Truss Height" })
		p.add(X(0), if deck then Y(b.deckBottom) else Y(h), X(L), if deck then Y(b.deckBottom - h) else Y(EDGE))
		top = if deck then b.deckBottom - math.max(S.MemberWidth, 0.2) * 1.3 else top
		edge = if deck then nil else { 0, L, steel }
		for i = 1, count - 1 do
			pier(L * i / count, top)
		end
		table.insert(before, function()
			for i = 1, count do
				web(L * (i - 1) / count, L * i / count, deck, function(): number
					return h
				end)
			end
		end)
	elseif kind == "Cantilever" then
		local deck, lo = S.TrussPosition == "Deck", math.max(S.TrussHeight, 3)
		local hi = math.max(S.CantileverHeight, lo + 2)
		local n = math.max(4, math.round(L / math.max(S.TrussPanel, 2)))
		n += n % 2
		n = math.max(math.min(n, 2 * math.floor(L * px / 10)), 4)
		local k1 = math.clamp(math.round(n * (1 - math.clamp(S.MainSpan, 20, 90) / 100) / 2), 1, n / 2 - 1)
		local t1, t2 = L / n * k1, L - L / n * k1
		local arm = math.max(0.35 * (t2 - t1), L / n)
		local function heightOf(s: number): number
			if s <= t1 or s >= t2 then
				return lo + (hi - lo) * math.clamp((if s <= t1 then s else L - s) / t1, 0, 1)
			end
			return math.max(lo, hi - (hi - lo) * math.min(s - t1, t2 - s) / arm)
		end
		local p = pen.piece("Truss", "Bridges", string.format("Truss: %s high at its piers, %g at its ends", studs(hi), math.round(lo * 100) / 100),
			{ "Cantilever Height", "Truss Height" })
		for k = 0, 11 do
			local a, c = L * k / 12, L * (k + 1) / 12
			local h = heightOf((a + c) / 2)
			p.add(X(a), if deck then Y(b.deckBottom) else Y(h), X(c), if deck then Y(b.deckBottom - h) else Y(EDGE))
		end
		top = if deck then b.deckBottom - hi else top
		edge = if deck then nil else { 0, L, steel }
		pier(t1, top)
		pier(t2, top)
		table.insert(before, function()
			pen.owner = p
			web(0, L, deck, heightOf, n)
			pen.owner = nil
		end)
	elseif kind == "Arch" and S.ArchStyle == "Viaduct" then
		local count = math.max(1, math.round(L / math.max(S.PierSpacing, 8)))
		local thick, along = math.max(S.ArchWidth, 0.5), math.max(S.PierWidth, 2)
		local cornice = b.deckBottom - 0.8
		local arch = pen.piece("Arch", "Bridges", string.format("Stone arches, one every %s", studs(S.PierSpacing)), { "Arch Style", "Pier Spacing" })
		for i = 1, count do
			local a = L * (i - 1) / count + (if i == 1 then 3 else along / 2)
			local c = L * i / count - (if i == count then 3 else along / 2)
			local wide = math.max(c - a, 1)
			local h = if S.ArchRise > 0 then math.min(S.ArchRise, wide / 2) else wide / 2
			local R, mid = (wide * wide / 4 + h * h) / (2 * h), (a + c) / 2
			local function below(s: number): number
				return cornice - thick - R + math.sqrt(math.max(R * R - (s - mid) ^ 2, 0))
			end
			-- (the wall over it, two pixels at a time, its edge hidden in the ring of stones)
			local x0, x1 = math.round(X(a)), math.round(X(c))
			for x = x0, x1 - 1, 2 do
				local s = a + (math.min(x + 1, x1) - x0) / math.max(x1 - x0, 1) * wide
				pen.box(x, Y(cornice), math.min(x + 2, x1), Y(below(s) + thick * 0.6), shade(pierTint, 0.84))
			end
			pen.owner = arch
			local ring, steps = {}, math.clamp(math.round(wide * px / 3), 8, 40)
			for k = 0, steps do
				local turn = math.asin(math.clamp(wide / 2 / R, -1, 1)) * (2 * k / steps - 1)
				ring[k + 1] = { X(mid + (R + thick / 2) * math.sin(turn)), Y(cornice - thick - R + (R + thick / 2) * math.cos(turn)) }
			end
			pen.curve(ring, math.max(thick * px, 2), pierTint)
			pen.owner = nil
			foot = math.min(foot, cornice - thick - h)
			arch.add(x0, Y(cornice), x1, Y(below(mid + wide * 0.3)))
		end
		for i = 1, count - 1 do
			local s = L * i / count
			solid(s, cornice, along)
			local p = pen.piece("Pier " .. i, "Bridges", string.format("Pier, %s wide, every %s", studs(along), studs(S.PierSpacing)), { "Pier Spacing", "Pier Width" })
			p.add(X(s - along / 2), Y(cornice), X(s + along / 2), Y(floor(s)))
			table.insert(named, p)
		end
		-- (its deck: a cornice all along it)
		edge = { 0, L, pierTint, b.deckBottom + 0.1, cornice }
	elseif kind == "Arch" then
		local style, thick = S.ArchStyle, math.max(S.ArchWidth, 0.5)
		local share = math.clamp(S.MainSpan, 20, 100) / 100
		local a0, a1 = L * (1 - share) / 2, L * (1 + share) / 2
		local span, mid = a1 - a0, L / 2
		local deck = style == "Deck"
		local R = if S.ArchRise > 0 then S.ArchRise else math.clamp(0.2 * span, 14, 150)
		local crown = if deck then b.girderBottom - thick * 0.65 else R
		local low = if not deck then (if style == "Tied" then EDGE else math.max(b.girderBottom - 0.35 * R, floor(a0) + 0.3))
			elseif S.ArchRise > 0 then crown - S.ArchRise else math.min(floor(a0) + 0.3, crown - 4)
		local function rib(s: number): number
			return crown - (crown - low) * ((s - mid) / (span / 2)) ^ 2
		end
		piers(0, a0, top)
		piers(a1, L, top)
		if deck then
			pier(a0, top)
			pier(a1, top)
			for _, s in { a0, a1 } do
				pen.box(X(s - thick), Y(low + thick * 0.4), X(s + thick), Y(math.min(floor(s), low) - 1), pierTint)
			end
		else
			local along = math.max(S.PierWidth, thick * 2)
			for i, s in { a0, a1 } do
				solid(s, top, along)
				local p = pen.piece("Pier " .. #named + 1, "Bridges", string.format("The arch's pier, %s wide", studs(along)), { "Pier Width", "Main Span (% of the bridge)" })
				p.add(X(s - along / 2), Y(top), X(s + along / 2), Y(floor(s)))
				table.insert(named, p)
			end
			edge = { a0, a1, deckTint }
		end
		-- (the far rib first: what's near lies over it)
		local out = if deck then math.max(b.deckW / 2 - 2.5, 1.5) else (b.xc[1] + b.xc[-1]) / 2
		local steps = math.clamp(math.round(span * px / 5), 10, 70)
		local function curve(x: number, tint: any)
			local points = {}
			for k = 0, steps do
				local s = a0 + span * k / steps
				points[k + 1] = { X(s, x), Y(rib(s)) }
			end
			pen.curve(points, math.max(thick * 1.3 * px, 2), tint)
		end
		local hung = math.max(8, math.round(span / math.max(S.HangerSpacing, 2)))
		local every = math.max(math.ceil(3 / (span / hung * px)), 1)
		local p = pen.piece("Arch", "Bridges", string.format("%s arch%s, %s thick", style, if S.ArchRise > 0 then ", " .. studs(S.ArchRise) .. " high" else "", studs(thick)),
			{ "Arch Style", "Arch Rise (0 = auto)" })
		local hangers = pen.piece("Hangers", "Bridges", string.format(if deck then "Columns, every %s" else "Hangers, every %s", studs(S.HangerSpacing)), { "Hanger Spacing", "Hanger Thickness" })
		for k = 0, 15 do
			local a, c = a0 + span * k / 16, a0 + span * (k + 1) / 16
			local y0, y1 = rib(a), rib(c)
			if math.min(y0, y1) > EDGE + 2 or deck then
				hangers.add(X(a), Y(if deck then b.girderBottom else math.min(y0, y1)), X(c), Y(if deck then math.max(y0, y1) else EDGE))
			end
			p.add(X(a), Y(math.max(y0, y1) + thick * 0.65), X(c), Y(math.min(y0, y1) - thick * 0.65))
		end
		table.insert(behind, 1, function()
			pen.owner = p
			curve(-out, pen.far(steel))
			pen.owner = nil
		end)
		table.insert(if deck then behind else before, function()
			pen.owner = hangers
			for j = every, hung - 1, every do
				local s = a0 + span * j / hung
				local y = rib(s)
				if deck and y + thick * 0.65 < b.girderBottom - 0.5 then
					pen.line(X(s), Y(y), X(s), Y(b.girderBottom), math.max(thick * 0.6 * px, 1), steel)
				elseif not deck and y - thick * 0.65 > EDGE + 0.8 then
					pen.line(X(s), Y(y), X(s), Y(EDGE), math.max(S.HangerThickness * px, 1), cable)
				end
			end
			pen.owner = p
			curve(0, (pen.seen(steel)))
			pen.owner = nil
		end)
	elseif kind == "Suspension" or kind == "Cable-Stayed" then
		local share = math.clamp(S.MainSpan, 20, 90) / 100
		local tint = toColor(S.TowerColor)
		local near, far = b.xo[1] + 0.3 + tw / 2, -(b.xo[-1] + 0.3 + tw / 2)
		local thick = math.max(tw * 1.25 * px, 3)
		edge = { 0, L, deckTint }
		-- A tower's (or an H-frame's) legs, beams and braces, H over the road: see Bridges' hTower.
		local function tower(s: number, H: number, style: string)
			local over = clear + 2
			local free = H - 3 - over
			local stepped = style == "Art Deco" and free >= 24
			local function leg(x: number, color: any)
				local low = floor(s)
				local middle = X(s, x)
				for k, y in if stepped then { EDGE + 2 + (H - EDGE - 2) / 3, EDGE + 2 + 2 * (H - EDGE - 2) / 3, H + 1 } else { H + 1 } do
					local wide = if stepped then math.max(math.round(thick) + 2 - k, 2) else math.round(thick)
					local x0 = math.round(middle - wide / 2)
					pen.post(x0, Y(y), x0 + wide, Y(low), color)
					low = y
				end
			end
			local function beam(y: number, deep: number)
				local y0 = math.round(Y(y + deep / 2))
				pen.box(X(s, far), y0, X(s, near), math.max(Y(y - deep / 2), y0 + 1), shade(tint, 0.82))
			end
			table.insert(behind, function()
				leg(far, shade(tint, 0.68))
				beam(b.girderBottom - 1.5, 3)
				if style ~= "Twin Masts" then
					beam(H - 1.5, 3)
				end
				if stepped then
					for k = 1, 3 do
						beam(over + free * k / 4, 2.5)
					end
				elseif style == "X-Braced" and free >= 12 then
					local count = math.max(1, math.round(free / math.max(near - far, 8)))
					for k = 0, count - 1 do
						local y0, y1 = over + free * k / count, over + free * (k + 1) / count
						beam(y0, 2)
						pen.line(X(s, far), Y(y0), X(s, near), Y(y1), math.max(tw * 0.6 * px, 1), shade(tint, 0.82))
						pen.line(X(s, near), Y(y0), X(s, far), Y(y1), math.max(tw * 0.6 * px, 1), shade(tint, 0.82))
					end
				elseif style ~= "Twin Masts" and free >= 30 then
					beam(over + free / 2, 2.5)
				end
			end)
			table.insert(before, function()
				leg(near, tint)
			end)
		end
		if kind == "Suspension" then
			local H = math.max(S.TowerHeight, clear + 8)
			local single = S.SuspensionLayout == "Single Tower"
			local towers = if single then { if share > 0.5 then L * (1 - share) else L / 2 } else { L * (1 - share) / 2, L * (1 + share) / 2 }
			local r = math.max(S.CableThickness, 0.2) / 2
			local low, high, ends = EDGE + math.max(S.SuspensionLine, 0.5) + r, H + r, EDGE + 1.5
			-- (from an end, `from` at height ends, to the tower at t, self-anchored: a parabola that comes as low as the shortest line)
			local function hang(from: number, t: number): (number) -> number
				local ym = math.min(low, ends)
				local da, dt = math.sqrt(math.max(ends - ym, 0)), math.sqrt(math.max(high - ym, 0))
				local at = from + (t - from) * da / math.max(da + dt, 1e-6)
				return function(s: number): number
					return ym + (high - ym) * ((s - at) / (t - at)) ^ 2
				end
			end
			local function hangs(s: number): number
				local y: number
				if single then
					y = hang(if s < towers[1] then 2 else L - 2, towers[1])(s)
				elseif s > towers[1] and s < towers[2] then
					local mid = (towers[1] + towers[2]) / 2
					y = low + (high - low) * ((s - mid) / (towers[2] - mid)) ^ 2
				else
					local far_ = if s <= towers[1] then towers[1] - 2 else L - 2 - towers[2]
					local u = (if s <= towers[1] then s - 2 else L - 2 - s) / math.max(far_, 1)
					y = ends + (high - ends) * u - 0.16 * far_ * u * (1 - u)
				end
				return math.clamp(y, EDGE + r + 0.3, high)
			end
			for i, t in towers do
				tower(t, H, S.TowerStyle)
				local p = pen.piece("Tower " .. i, "Bridges", string.format("%s tower, %s high", S.TowerStyle, studs(H)), { "Tower Style", "Tower Height (over the road)" })
				p.add(X(t, far) - thick / 2, Y(H + 1), X(t, near) + thick / 2, Y(floor(t)))
				table.insert(named, p)
			end
			-- where its lines hang: evenly from each end to the tower, and from tower to tower
			local stops = if single then { 2, towers[1], L - 2 } else { 2, towers[1], towers[2], L - 2 }
			local lines: { any } = {}
			for k = 2, #stops do
				local a, c = stops[k - 1], stops[k]
				local count = math.max(1, math.round((c - a) / math.max(S.HangerSpacing, 2)))
				local every = math.max(math.ceil(3 / ((c - a) / count * px)), 1)
				local run = {}
				for j = every, count - 1, every do
					local s = a + (c - a) * j / count
					if math.min(s - a, c - s) > tw / 2 + 1 and hangs(s) - r > EDGE + 0.4 then
						table.insert(run, s)
					end
				end
				for j, s in run do
					if S.HangerStyle ~= "Inclined" or #run == 1 then
						table.insert(lines, { s, s })
					elseif j % 2 == 0 then
						table.insert(lines, { s, run[j - 1] })
						if run[j + 1] then
							table.insert(lines, { s, run[j + 1] })
						end
					end
				end
			end
			local function curve(x: number, wide: number, color: any, clear_: number?)
				local points, steps = {}, math.clamp(math.round(L * px / 5), 20, 160)
				for k = 2, #stops do
					local a, c = stops[k - 1], stops[k]
					local n = math.max(math.round(steps * (c - a) / L), 3)
					for j = if k == 2 then 0 else 1, n do
						local s = a + (c - a) * j / n
						table.insert(points, { X(s, x), Y(hangs(s)) })
					end
				end
				pen.curve(points, wide, color, clear_)
			end
			local lineP = pen.piece("Hangers", "Bridges", string.format("Suspension lines, every %s", studs(S.HangerSpacing)), { "Hanger Spacing", "Hanger Style" })
			local cableP = pen.piece("Main Cable", "Bridges", string.format("Main cables, %s thick", studs(S.CableThickness)), { "Cable Thickness", "Shortest Suspension Line" })
			table.insert(behind, function()
				pen.owner = cableP
				curve(far, 1, cable, 0.5)
				pen.owner = nil
			end)
			table.insert(before, 1, function()
				pen.owner = lineP
				for _, one in lines do
					pen.line(X(one[1], near), Y(hangs(one[1])), X(one[2], near), Y(EDGE), math.max(S.HangerThickness * px, 1), cable, 0.3)
				end
				pen.owner = cableP
				curve(near, math.max(S.CableThickness * px, 2), cable)
				pen.owner = nil
			end)
			local n = math.clamp(math.round(L * px / 9), 12, 44)
			for k = 0, n - 1 do
				local a, c = 2 + (L - 4) * k / n, 2 + (L - 4) * (k + 1) / n
				local y0, y1 = hangs(a), hangs(c)
				if math.min(y0, y1) > EDGE + 3 then
					lineP.add(X(a, near), Y(math.min(y0, y1)), X(c, near), Y(EDGE))
				end
				cableP.add(X(a, near), Y(math.max(y0, y1)), X(c, near), Y(math.min(y0, y1)))
			end
			-- (what it's anchored in, at each end)
			for _, s in { if single then 1 else 2, if single then L - 1 else L - 2 } do
				table.insert(before, function()
					local half = if single then 2 else 5
					pen.box(X(s - half, near), Y(EDGE + (if single then 2.5 else 4)), X(s + half, near), Y(if single then b.girderBottom else math.min(floor(s), b.girderBottom - 2)), pierTint)
				end)
			end
		else
			local P = b.pylon
			local style, H = P.style, P.H
			local count = math.clamp(math.round(S.PylonCount), 1, 8)
			local towers = { L / 2 }
			if count >= 2 then
				local a, c = L * (1 - share) / 2, L * (1 + share) / 2
				count = if count >= 3 then math.max(2, math.min(count, 1 + math.floor((c - a) / 40))) else count
				for i = 0, count - 1 do
					towers[i + 1] = a + (c - a) * i / (count - 1)
				end
			end
			-- what its stays come from (lo to hi, and the lowest a Harp's may), where across (up), and where they meet the deck (out, at)
			local lo, hi, low = math.max(clear + 1, 0.4 * H), H - 1.5, EDGE + 3
			local up, out, at = near - tw / 2 + 0.2, b.xc[1], EDGE - 0.2
			if style == "Single Mast" then
				hi, low, up, out, at = H - 1, P.mast.y + 3, P.mast.x, P.mast.x, P.mast.y
			elseif style == "Inverted Y" then
				lo = P.apex + 0.25 * (H - P.apex)
				hi, low, up = H - 1, lo, 0
			elseif style ~= "H-Frame" and style ~= "Twin Masts" then
				lo = H - math.max(0.22 * H, 6) + 0.5
				hi, low, up = H - 0.5, lo, 0
			end
			local stayP = pen.piece("Stays", "Bridges", string.format("Stays: %s, every %s", S.StayArrangement, studs(S.StaySpacing)), { "Stay Arrangement", "Stay Spacing" })
			local function stays(t: number, dir: number, reach: number)
				local spacing = math.max(S.StaySpacing, 2)
				local first = math.max(spacing, tw + 3)
				if reach < first then
					return
				end
				local many = math.floor((reach - first) / spacing) + 1
				local farthest = first + (many - 1) * spacing
				local every = math.max(math.ceil(3 / (spacing * px)), 1)
				for k = many, 1, -every do
					local d = first + (k - 1) * spacing
					local u = if many > 1 then (k - 1) / (many - 1) else 1
					local y: number
					if S.StayArrangement == "Fan" then
						y = hi - (1 - u) * math.min(0.12 * (hi - lo), 4)
					elseif S.StayArrangement == "Harp" then
						local bottom = math.max(low, EDGE + (hi - EDGE) * first / farthest)
						y = if many > 1 then bottom + (hi - bottom) * (d - first) / (farthest - first) else hi
					else
						y = hi - (1 - u) * 0.5 * (hi - lo)
					end
					pen.line(X(t, up), Y(y), X(t + dir * d, out), Y(at), math.max(S.CableThickness * 0.5 * px, 1), cable, 0.15)
				end
				for k = 0, 5 do
					local a, c = farthest * k / 6, farthest * (k + 1) / 6
					local y = at + (hi - at) * (1 - (k + 0.5) / 6)
					stayP.add(X(t + dir * (if dir < 0 then c else a), (up + out) / 2), Y(y), X(t + dir * (if dir < 0 then a else c), (up + out) / 2), Y(at))
				end
			end
			for i, t in towers do
				table.insert(before, function()
					pen.owner = stayP
					stays(t, -1, if i == 1 then t - 3 else (t - towers[i - 1]) / 2 - 1)
					stays(t, 1, if i == #towers then L - t - 3 else (towers[i + 1] - t) / 2 - 1)
					pen.owner = nil
				end)
				local x0, x1 = X(t, far), X(t, near)
				if style == "H-Frame" or style == "Twin Masts" then
					tower(t, H, if style == "H-Frame" then "Portal" else style)
				elseif style == "Single Mast" then
					table.insert(before, function()
						pen.post(X(t, P.mast.x) - thick / 2, Y(H + 1), X(t, P.mast.x) + thick / 2, Y(EDGE), tint)
					end)
					table.insert(behind, function()
						pen.post(X(t, P.mast.x) - thick / 2, Y(0), X(t, P.mast.x) + thick / 2, Y(floor(t)), tint)
					end)
				else
					-- (legs that lean: far and near)
					local yv = P.yd - 1.3 * P.out
					local ground = floor(t)
					local function leg(side: number, color: any)
						local points = { { X(t, 0), Y(P.apex + tw * 0.5) } }
						if style == "Diamond" then
							table.insert(points, { X(t, side * P.out), Y(P.yd) })
							table.insert(points, { X(t, side * P.out * math.max(ground - yv, 0) / (P.yd - yv)), Y(math.max(yv, ground)) })
						else
							table.insert(points, { X(t, side * P.out * (P.apex - ground) / (P.apex - P.yd)), Y(ground) })
						end
						pen.curve(points, thick, color)
					end
					table.insert(behind, function()
						leg(-1, shade(tint, 0.68))
						pen.box(X(t, -P.out), Y(P.yd + 1.5), X(t, P.out), Y(P.yd - 1.5), shade(tint, 0.82))
						if style == "Diamond" and yv > ground then
							pen.box(X(t) - thick / 2, Y(yv + tw / 2), X(t) + thick / 2, Y(ground), shade(tint, 0.9))
						end
					end)
					table.insert(before, function()
						leg(1, (pen.seen(tint)))
						local head = if style == "Inverted Y" then P.apex - 1 else H - math.max(0.22 * H, 6) - 1
						pen.post(X(t) - thick / 2, Y(H + 1), X(t) + thick / 2, Y(head), tint)
					end)
					local wide = P.out * (if style == "Diamond" then 1 else (P.apex - ground) / (P.apex - P.yd))
					x0, x1 = X(t, -wide), X(t, wide)
				end
				local p = pen.piece("Pylon " .. i, "Bridges", string.format("%s pylon, %s high", style, studs(H)), { "Pylon Style", "Tower Height (over the road)" })
				p.add(x0 - thick / 2, Y(H + 1), x1 + thick / 2, Y(floor(t)))
				table.insert(named, p)
			end
		end
	elseif kind ~= "Custom" then
		piers(0, L, top)
	end

	for _, fn in behind do
		fn()
	end
	-- the abutments, the deck on them: the road's edge, its platform, its girders
	local abutment = pen.piece("Abutment", "Bridges", "Abutment, in the piers' look", { "Pier Material", "Pier Color" })
	pen.owner = abutment
	for _, s in { 1, L - 1 } do
		pen.box(X(s - 2), Y(b.deckBottom), X(s + 2), Y(foot) + 1, pierTint)
		abutment.add(X(s - 2), Y(b.deckBottom), X(s + 2), Y(foot) + 1)
	end
	pen.owner = nil
	local x0, x1 = math.round(X(0)), math.round(X(L))
	local yBottom = math.max(math.round(Y(b.girderBottom)), yRoad + roadPx + 2)
	local railing = S.RightBarrier or S.LeftBarrier
	if railing then
		local rail = S.BarrierType == "Guardrail"
		local high = if rail then S.GuardrailHeight else S.BarrierHeight
		local yTop = math.min(math.round(Y(high)), yRoad - 2)
		if rail then
			if S.PostSpacing > 0 then
				local step = math.max(S.PostSpacing * px, 4)
				for k = 0, math.floor(w / step) do
					pen.box(step * (k + 0.5), yTop, step * (k + 0.5) + 1, yRoad, (pen.seen(toColor(S.PostColor))))
				end
			end
			pen.box(0, yTop, w, yTop + math.max(math.round(px), 1), (pen.seen(toColor(S.RailColor))))
		else
			pen.box(0, yTop, w, yRoad, toColor(S.BarrierColor))
			pen.box(0, yRoad - 1, w, yRoad, shade(toColor(S.BarrierColor), 0.7))
		end
	end
	local y = yRoad
	local function layer(high: number, tint: any)
		local to = math.min(y + math.max(math.round(high * px), 1), yBottom)
		pen.box(x0, y, x1, to, tint)
		y = to
	end
	layer(S.Thickness, toColor(if S.RightSidewalk then S.SidewalkColor else S.RoadColor))
	if S.Platform then
		layer(math.max(S.PlatformDepth, 0.05), toColor(S.PlatformColor))
	end
	if S.DeckStyle ~= "Slab" and yBottom - y >= 2 then
		layer(if S.Platform then 0.5 else math.clamp(b.depth * 0.3, 0.5, 1.5), deckTint)
		pen.box(x0, y, x1, yBottom, shade(deckTint, if S.DeckStyle == "I-Beams" then 0.58 else 0.78))
		if S.DeckStyle == "I-Beams" and yBottom - y >= 2 then
			pen.box(x0, yBottom - 1, x1, yBottom, deckTint)
		end
	else
		pen.box(x0, y, x1, yBottom, deckTint)
	end
	if edge then
		-- (along it an edge girder each side: what stands on it, or hangs it, is fixed to those)
		local yTop = math.min(math.round(Y(edge[4] or EDGE)), if edge[4] then yRoad + roadPx else yRoad - 1)
		local yEnd = if edge[5] then math.max(math.round(Y(edge[5])), yTop + 2) else yBottom
		pen.box(X(edge[1]), yTop, X(edge[2]), yEnd, edge[3])
		pen.box(X(edge[1]), yTop, X(edge[2]), yTop + 1, shade(edge[3], 1.25))
		pen.box(X(edge[1]), yEnd - 1, X(edge[2]), yEnd, shade(edge[3], 0.7))
		yBottom = yEnd
	end
	local deck = if kind == "Custom" then pen.piece("Deck", "Bridges", "Your own bridge model", { "Bridge Type" })
		else pen.piece("Deck", "Bridges", string.format("Deck: %s, %s deep", DECKS[S.DeckStyle], studs(b.depth)), { "Deck Style", "Deck Depth (under the road)" })
	deck.add(x0, yRoad, x1, yBottom, 7)
	if railing then
		local p = pen.piece("Barrier", "Barriers", string.format(if S.BarrierType == "Guardrail" then "Guardrail, %s high" elseif S.BarrierType == "Custom" then "Barrier of your own"
			else "Concrete barrier, %s high", studs(if S.BarrierType == "Guardrail" then S.GuardrailHeight else S.BarrierHeight)), { "Edge Barrier Type" })
		p.add(0, yRoad - 5, w, yRoad - 1, 4)
	end
	for _, fn in before do
		fn()
	end
	self.piers = #named
	return inWords(b.pylon)
end

-- Lays the strip in `parent`: ui, open and what it returns as RoadStrip.lay has them; and sample: the bridge drawn { length, height (over the water), piers
-- (its towers among them) }.
function BridgeStrip.lay(ui: any, parent: any, open: (page: string, fields: any?) -> ()): any
	local sample: any = {}
	local made = StripPicture.lay(ui, parent, open, { name = "BridgeStrip", colors = COLORS, draw = function(pen: any, w: number): { string }
		return draw(pen, w, sample)
	end })
	made.sample = sample
	return made
end

return BridgeStrip
