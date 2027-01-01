--[[
	TunnelStrip: The strip at the top of Tunnels' list (see Places): the tunnel the panel's settings build, as a picture of it from the front, as one drives
	up to it, in the same style as the road from above (RoadStrip): its portal in the hillside, its lining and tiles running back into the dark, the road
	with its lines, walkways and railings, what stands down the middle, a gallery's columns, lights and fans. Its shape is Tunnels' own (profileOf), so it's
	as wide and high for its road as what's built, in its own colors. A tunnel model of your own is only an opening here. Pointing at a piece names it, a
	click opens what sets it.
]]

local Config = require(script.Parent.Config)
local Lanes = require(script.Parent.Lanes)
local Mirror = require(script.Parent.Mirror)
local PieceTemplates = require(script.Parent.PieceTemplates)
local RoadData = require(script.Parent.RoadData)
local StripPicture = require(script.Parent.StripPicture)
local Templates = require(script.Parent.Templates)
local Tunnels = require(script.Parent.Tunnels)

local S = Config.S
local toColor = Config.toColor
local shade, studs = StripPicture.shade, StripPicture.studs

-- in pixels: the room over the hill, how much of that there is over the portal, the ground before it
local OVER, COVER, FRONT = 3, 6, 11
-- in studs: how far before the mouth one is; how far a headwall reaches past the lining, and its coping's height; a kerb's (as Tunnels has them)
local AWAY, MARGIN, COPING, KERB = 40, 3, 0.6, 0.5
-- how far in it gets darker, and by how much there: lit, and not
local DEPTHS = { 0, 7, 20, 44, 90 }
local LIT, DIM, DARK = { 1, 0.82, 0.66, 0.5, 0.36 }, { 0.84, 0.52, 0.34, 0.22, 0.14 }, Color3.fromRGB(20, 21, 24)
local GROUND = Color3.fromRGB(98, 122, 78)
-- what a rock tunnel's faces look like (As Is: as the ground's own)
local ROCKS = {
	Rock = Color3.fromRGB(122, 118, 112), Basalt = Color3.fromRGB(62, 62, 68), Slate = Color3.fromRGB(96, 104, 110), Limestone = Color3.fromRGB(190, 182, 160),
	Sandstone = Color3.fromRGB(178, 140, 96), Ground = Color3.fromRGB(120, 92, 62), Mud = Color3.fromRGB(88, 68, 50), Concrete = Color3.fromRGB(160, 160, 155),
	Cobblestone = Color3.fromRGB(132, 126, 118), ["As Is"] = Color3.fromRGB(112, 102, 86),
}
-- (a headwall of these shows its stones)
local STONES = { Brick = 3, Cobblestone = 4, Granite = 5, Slate = 4, Limestone = 5, Sandstone = 5, Basalt = 5, Rock = 5 }
-- The colors that show, which the color picker changes before they're saved.
local COLORS = {
	"TunnelLiningColor", "TunnelTileColor", "PortalColor", "WalkwayColor", "RailingColor", "TunnelPillarColor", "FixtureColor", "LightColor", "RoadColor",
	"CenterColor", "MarkingColor", "SidewalkColor", "MedianColor",
}

local TunnelStrip: any = {}

-- The tunnel in words: the longest first (see StripPicture.lay).
local function inWords(high: number): { string }
	local kind = S.TunnelType
	if kind == "Custom" then
		local own = Templates.getTemplate("Tunnel")
		return if own then { "A tunnel model of your own: " .. own.Name, "Your own model: " .. own.Name }
			else { "A tunnel model of your own: none is chosen yet", "Your own model: none chosen yet" }
	end
	local lights = if S.TunnelLights == "None" then "no lights" else "lights on"
	local name = if kind == "Gallery" then "Gallery" else kind .. " tunnel"
	return { string.format("%s, %s high, %s", name, studs(math.round(high)), lights), string.format("%s, %s high", name, studs(math.round(high))) }
end

-- The tunnel's cross-section with the settings in force, its road's lines and its layout: as Tunnels builds it, its traffic keeping right.
local function measured(): (any, any, any)
	local ok, edge, middle = pcall(PieceTemplates.barrierWidths)
	local lines, layout = Lanes.markingLines(if ok then edge else nil, if ok then middle else nil)
	return Tunnels.profileOf({ layout = layout }, if S.GalleryOpenSide == "Left" then -1 else 1), lines, layout
end

-- A ring's points and as many between them, out on the curve those lie on (none along a wall, or round a corner).
local function rounder(pts: { any }, closed: boolean): { any }
	local n = #pts
	local function turn(k: number): number
		local a, b, c = pts[(k - 2) % n + 1], pts[k], pts[k % n + 1]
		local by = math.atan2(c[2] - b[2], c[1] - b[1]) - math.atan2(b[2] - a[2], b[1] - a[1])
		by = -((by + math.pi) % (2 * math.pi) - math.pi)
		return if (not closed and (k == 1 or k == n)) or by > math.rad(40) then 0 else math.max(by, 0)
	end
	local out = {}
	for k, p in pts do
		table.insert(out, p)
		local q, by = pts[k % n + 1], math.min(turn(k), turn(k % n + 1))
		if (closed or k < n) and by > 0.01 then
			local far = math.tan(by / 4) / 2
			table.insert(out, { (p[1] + q[1]) / 2 - (q[2] - p[2]) * far, (p[2] + q[2]) / 2 + (q[1] - p[1]) * far })
		end
	end
	return out
end

local function draw(pen: any, w: number): { string }
	local HIGH = pen.high
	local flip, prof, lines, layout = 1, nil :: any, nil :: any, nil :: any
	if Mirror.left(S) then
		flip = -1
		prof, lines, layout = RoadData.withSettings(Mirror.swapped(S), measured)
	else
		prof, lines, layout = measured()
	end
	local kind, style, halfW = S.TunnelType, S.PortalStyle, prof.halfW
	local rings, polys = prof.rings, prof.polys
	if #polys == 0 then
		-- (a model of one's own: what's kept clear in it)
		local a, c = -prof.xw[-1], prof.xw[1]
		rings = { { pts = { { a, 0 }, { a, prof.crown }, { c, prof.crown }, { c, 0 } }, closed = false, spring = prof.crown } }
		polys = { { { a, 0 }, { a, prof.crown }, { c, prof.crown }, { c, 0 } } }
		style = "None"
	elseif kind == "Rock" then
		style = "None"
	end
	local lo, hi = prof.lo, prof.hi
	local open = if kind == "Gallery" then prof.open else nil
	if open then
		lo, hi = if open > 0 then lo else -prof.columns.x1 - 1, if open > 0 then prof.columns.x1 + 1 else hi
	end
	local round = kind == "Arch" or kind == "Rock" or kind == "Horseshoe" or kind == "Circular"
	local support = prof.support
	-- where one looks from: the road's middle, or the lanes one drives in, where something stands in that; (ahead: how far a hood's or a bevel's lining runs
	-- on out of the hill)
	local vx, vy = if support then support.x + (halfW - support.x) * 0.5 else 0, math.max(prof.crown * 0.38, 2)
	local ahead = if style == "Hood" or style == "Bevelled" then math.clamp(S.PortalLength, 0.5, 12) else 0
	local function scale(d: number): number
		return AWAY / (AWAY + d)
	end
	local most = scale(-ahead)
	local up = if style == "Headwall" then prof.top + MARGIN + COPING elseif style == "Hood" then vy + (prof.top + 0.7 - vy) * most else prof.top
	local wide = if style == "Headwall" then hi - lo + 2 * MARGIN + 1 else (hi - lo) * most + 1
	local px = math.min((HIGH - FRONT - OVER - COVER) / up, (w - 36) / wide, 5)
	local base = HIGH - FRONT
	local middle = w / 2 - flip * (lo + hi) / 2 * px
	-- (x across, y up from the road, f: how much smaller things look where that is)
	local function X(x: number, f: number?): number
		return middle + flip * (vx + (x - vx) * (f or 1)) * px
	end
	local function Y(y: number, f: number?): number
		return base - (vy + (y - vy) * (f or 1)) * px
	end
	-- (a box from x0 to x1, whichever of the two is on the left)
	local function box(x0: number, y0: number, x1: number, y1: number, tint: any, clear: number?)
		pen.box(math.min(x0, x1), math.min(y0, y1), math.max(x0, x1), math.max(y0, y1), tint, clear)
	end
	local lit = if S.TunnelLights == "None" then DIM else LIT
	local function dark(f: number): number
		local d = AWAY / math.max(f, 1e-3) - AWAY
		for k = 2, #DEPTHS do
			if d < DEPTHS[k] then
				return lit[k - 1] + (lit[k] - lit[k - 1]) * math.max(d - DEPTHS[k - 1], 0) / (DEPTHS[k] - DEPTHS[k - 1])
			end
		end
		return lit[#lit]
	end
	local liningTint = if kind == "Rock" then ROCKS[S.TunnelRockMaterial] or ROCKS.Rock elseif kind == "Custom" then Color3.fromRGB(120, 120, 120)
		else toColor(S.TunnelLiningColor)
	local portalTint, pillarTint = toColor(S.PortalColor), if kind == "Rock" then liningTint else toColor(S.TunnelPillarColor)
	local tiles = S.WallTiles and prof.lined
	local tileTint, tileTop = toColor(S.TunnelTileColor), math.max(S.TileHeight, 0.5)
	-- How far across poly reaches at height y.
	local function across(poly: any, y: number): (number, number)
		local a, c = math.huge, -math.huge
		for k, p in poly do
			local q = poly[k % #poly + 1]
			if (p[2] - y) * (q[2] - y) <= 0 and math.abs(p[2] - q[2]) > 1e-6 then
				local x = p[1] + (q[1] - p[1]) * (y - p[2]) / (q[2] - p[2])
				a, c = math.min(a, x), math.max(c, x)
			end
		end
		return a, c
	end
	-- Fills poly (round, or with upright sides) as it looks at f, a row of pixels at a time (those alike in one box), each in tintAt(its height)'s color,
	-- and of that piece. floor: how low it goes (else to the road).
	local function fill(poly: any, f: number, tintAt: (y: number) -> (any, any), floor: number?)
		local high = 0
		for _, p in poly do
			high = math.max(high, p[2])
		end
		local run: any = nil
		local low = floor or 0
		local to = math.round(Y(low, f))
		for r = math.round(Y(high, f)), to do
			local y = vy + ((base - r - 0.5) / px - vy) / f
			local a, c = across(poly, math.clamp(y, low + 1e-3, high - 1e-3))
			local tint, piece = tintAt(y)
			local x0, x1 = math.round(math.min(X(a, f), X(c, f))), math.round(math.max(X(a, f), X(c, f)))
			if run and (r == to or run[1] ~= x0 or run[2] ~= x1 or run[4] ~= tint) then
				pen.owner = run[5]
				pen.box(run[1], run[3], run[2], r, run[4])
				pen.owner = nil
				run = nil
			end
			run = run or { x0, x1, r, tint, piece }
		end
	end
	-- (floor: where it stands, as above)
	local function outline(pts: { any }, closed: boolean, thick: number, tintAt: (k: number) -> any, floor: number?)
		for k, e in Tunnels.liningOf(pts, closed, thick) do
			if e.mid[2] > (floor or 0) - 0.3 then
				local u, v = math.cos(e.angle) * e.w / 2, math.sin(e.angle) * e.w / 2
				pen.line(X(e.x - u), Y(e.y - v), X(e.x + u), Y(e.y + v), math.max(e.h * px, 1), tintAt(k), nil, round and math.abs(math.cos(e.angle)) > 1e-3)
			end
		end
	end

	-- the hill: a round one over all of it; a gallery's comes down to its roof, open at the other side
	local whole = pen.piece("Tunnel", "Tunnels", inWords(prof.crown)[1], { "Tunnel Type" })
	whole.add(0, 0, w, HIGH)
	whole.all = true
	if open then
		local side = open * flip
		local xe, high = X(if open > 0 then hi else lo), math.max(Y(prof.top) - OVER, 4)
		local far = math.max(if side > 0 then xe else w - xe, 20) * 0.8
		local R = (far * far + high * high) / (2 * high)
		pen.disc(xe - side * far, OVER + R, 2 * R, GROUND)
		box(xe, 0, if side > 0 then w else 0, HIGH, settings().Studio.Theme:GetColor(Enum.StudioStyleGuideColor.InputFieldBackground))
	else
		local high = base - OVER - 6
		local R = (w * w / 4 + high * high) / (2 * high)
		pen.disc(w / 2, OVER + R, 2 * R, GROUND)
	end
	pen.box(0, base, w, HIGH, shade(GROUND, 0.84))

	-- the portal
	local portal = if style == "None" then nil else pen.piece("Portal", "Tunnels", string.format("Portal: %s, %s", style, if style == "Headwall" then S.PortalMaterial
		else studs(S.PortalLength) .. " long"), { "Portal Style", "Portal Color" })
	if style == "Headwall" then
		local x0, x1 = math.min(X(lo - MARGIN), X(hi + MARGIN)), math.max(X(lo - MARGIN), X(hi + MARGIN))
		local y0 = math.round(Y(prof.top + MARGIN))
		pen.box(x0, y0, x1, base, portalTint)
		local course = STONES[S.PortalMaterial]
		if course then
			local joint = shade(portalTint, 0.8)
			for k = 1, math.ceil((base - y0) / course) do
				local y = base - k * course
				if y > y0 then
					pen.box(x0, y, x1, y + 1, joint)
				end
				for x = math.round(x0) + (if k % 2 == 0 then course else 2 * course), x1 - 2, 2 * course do
					pen.box(x, math.max(y, y0), x + 1, y + course, joint)
				end
			end
		end
		local coping = math.max(math.round(COPING * px), 2)
		pen.box(x0 - 1, y0 - coping, x1 + 1, y0, shade(portalTint, 1.3))
		pen.box(x0, y0, x1, y0 + 1, shade(portalTint, 0.72))
		portal.add(x0, y0 - coping, x1, base)
	end

	-- the inside: its lining (tiles up its walls), darker the further in
	local lining = pen.piece("Lining", "Tunnels", if kind == "Rock" then "Carved out of the rock: " .. S.TunnelRockMaterial elseif kind == "Custom" then "Your own tunnel model"
		else string.format("Lining, %s thick", studs(prof.T)), if kind == "Rock" then { "Rock Material (terrain)" } elseif kind == "Custom" then { "Tunnel Type" }
		else { "Lining Thickness", "Lining Color" })
	local inside = pen.piece("Inside", "Tunnels", string.format("Clear for %s over the road", studs(prof.C)), { "Tunnel Clearance (over the road)" })
	local tiled = if tiles then pen.piece("Tiles", "Tunnels", string.format("Wall tiles, %s high", studs(tileTop)), { "Wall Tiles", "Tile Height" }) else nil
	for i, poly in polys do
		local mouth, ring = poly, rings[i].pts
		if round and kind ~= "Rock" then
			ring = rounder(rounder(ring, rings[i].closed), rings[i].closed)
		end
		if ahead > 0 then
			-- (out of the hill: each of its points as near as its lining ends there)
			local function out(p: any): any
				local f = scale(-ahead * (if style == "Bevelled" then math.clamp(1 - p[2] / prof.top, 0, 1) else 1))
				return { vx + (p[1] - vx) * f, vy + (p[2] - vy) * f }
			end
			local pts, edge = {}, {}
			mouth = {}
			for k, p in rings[i].pts do
				pts[k] = out(p)
			end
			for k, p in ring do
				edge[k] = out(p)
			end
			for k, p in poly do
				mouth[k] = out(p)
			end
			local low = math.huge
			for _, p in mouth do
				low = math.min(low, p[2])
			end
			fill(mouth, 1, function(): (any, any)
				return shade(liningTint, 0.9), lining
			end, low)
			pen.owner = portal
			outline(edge, rings[i].closed, prof.T * most + (if style == "Hood" then 0.7 else 0), function(): any
				return portalTint
			end, low)
			pen.owner = nil
			for k = 2, #pts do
				local a, c = pts[k - 1], pts[k]
				local nx, ny = -(c[2] - a[2]), c[1] - a[1]
				local long = math.max(math.sqrt(nx * nx + ny * ny), 1e-3)
				nx, ny = nx / long * prof.T, ny / long * prof.T
				if math.max(a[2], c[2]) > 0 then
					portal.add(math.min(X(a[1] + nx), X(a[1]), X(c[1]), X(c[1] + nx)), math.min(Y(a[2]), Y(a[2] + ny), Y(c[2]), Y(c[2] + ny)),
						math.max(X(a[1] + nx), X(a[1]), X(c[1]), X(c[1] + nx)), math.max(Y(a[2]), Y(a[2] + ny), Y(c[2]), Y(c[2] + ny)), 4)
				end
			end
		elseif style == "None" and prof.lined then
			pen.owner = lining
			outline(ring, rings[i].closed, prof.T, function(): any
				return liningTint
			end)
			pen.owner = nil
		elseif kind == "Rock" then
			-- (its edge as rough as rock is)
			pen.owner = lining
			outline(rings[i].pts, rings[i].closed, 2.2, function(k: number): any
				return shade(liningTint, ({ 1, 0.8, 0.92, 0.72, 1.08 })[k % 5 + 1])
			end)
			pen.owner = nil
		end
		for k, d in DEPTHS do
			local plain, tile = shade(liningTint, lit[k] * 0.9), shade(tileTint, lit[k])
			fill(poly, scale(d), function(y: number): (any, any)
				if tiles and y < tileTop then
					return tile, tiled
				end
				return plain, lining
			end)
		end
		fill(poly, scale(190), function(): (any, any)
			return DARK, nil
		end)
		if style == "Headwall" then
			outline(ring, rings[i].closed, 1 / px, function(): any
				return shade(portalTint, 0.62)
			end)
		end
		-- (what can be pointed at: its walls and roof in bands, the dark in the middle)
		local high = 0
		for _, p in poly do
			high = math.max(high, p[2])
		end
		for k = 0, 5 do
			local a, c = across(poly, high * (k + 0.5) / 6)
			lining.add(math.min(X(a), X(c)), Y(high * (k + 1) / 6), math.max(X(a), X(c)), Y(high * k / 6))
		end
		local a, c = across(poly, high * 0.4)
		local f = scale(20)
		inside.add(math.min(X(a, f), X(c, f)), Y(high * 0.92, f), math.max(X(a, f), X(c, f)), Y(0, f))
		if tiled then
			for _, x in { a, c } do
				if not (open and open * x > halfW) and not (support and math.abs(x - support.x) < support.w) then
					tiled.add(math.min(X(x), X(x, f)), Y(math.min(tileTop, high)), math.max(X(x), X(x, f)), Y(0))
				end
			end
		end
	end
	local function back(f: number): any
		return shade(pillarTint, math.max(dark(f), if open then 0.7 else 0))
	end
	if open then
		-- (the side it's open at: what's outside shows between its columns)
		local ground = settings().Studio.Theme:GetColor(Enum.StudioStyleGuideColor.InputFieldBackground)
		local inner = open * prof.columns.x0
		local x0, x1 = math.round(X(inner, scale(70))), math.round(X(open * (prof.columns.x1 + 1)))
		for x = x0, x1 - flip * open, flip * open do
			local f = math.clamp((x + 0.5 * flip * open - X(vx)) / (X(inner) - X(vx)), 0.01, 1)
			box(x, Y(prof.crown, f), x + flip * open, Y(0, f), ground)
		end
		local posts = pen.piece("Columns", "Tunnels", string.format("Columns, %s wide, every %s", studs(support and support.w or S.PillarWidth), studs(S.ColumnSpacing)),
			{ "Column Spacing", "Pillar Width" })
		pen.line(X(inner, scale(190)), Y(prof.crown - 0.6, scale(190)), X(inner), Y(prof.crown - 0.6), math.max(1.1 * px, 1), back(0.6))
		local spacing = math.max(S.ColumnSpacing, 3)
		for k = math.min(math.floor(120 / spacing), 12), 0, -1 do
			local f = scale(k * spacing)
			box(X(inner, f), Y(prof.crown - 1, f), X(open * prof.columns.x1, f), Y(-0.2, f), back(f))
			-- (each with its edge, so those far off are seen to be several)
			box(X(inner, f), Y(prof.crown - 1, f), X(inner, f) + flip * open, Y(-0.2, f), shade(pillarTint, 0.45))
		end
		box(X(inner), Y(prof.crown), X(open * prof.columns.x1), Y(prof.crown - 1.25), pillarTint)
		posts.add(math.min(X(inner, scale(40)), X(open * prof.columns.x1)), Y(prof.crown), math.max(X(inner, scale(40)), X(open * prof.columns.x1)), Y(0))
	end

	-- the road, from before the mouth on into the dark, a row of pixels at a time
	local eye = base - vy * px
	local roadTint, kerbTint = toColor(S.RoadColor), shade(liningTint, 0.8)
	local function rows(y: number, from: number, fn: (r: number, f: number) -> ())
		for r = math.round(Y(y, scale(150))), HIGH - 1 do
			local f = (r + 0.5 - eye) / ((vy - y) * px)
			if f <= from then
				fn(r, f)
			end
		end
	end
	rows(0, 99, function(r: number, f: number)
		local dim = if f > 1 then 1 else dark(f)
		if f <= 1 then
			box(X(-prof.xw[-1], f), r, X(prof.xw[1], f), r + 1, shade(kerbTint, dim))
		end
		box(X(-halfW, f), r, X(halfW, f), r + 1, shade(roadTint, math.max(dim, 0.55)))
		if layout.island and layout.island >= 0.25 then
			box(X(layout.center - layout.island, f), r, X(layout.center + layout.island, f), r + 1, shade(toColor(S.MedianColor), dim))
		end
	end)
	local nearest = (HIGH - 1 - eye) / (vy * px)
	-- (an edge at a slant before the mouth, made smooth)
	local function smooth(x: number, y: number, tint: any)
		pen.line(X(x), Y(y), X(x, nearest), Y(y, nearest), 1.6, tint)
	end
	smooth(-halfW, 0, roadTint)
	smooth(halfW, 0, roadTint)
	local road = pen.piece("Road", "Road", string.format("Road surface, %s wide", studs(S.Width)), { "Width" })
	road.add(math.min(X(-halfW, 1.25), X(halfW, 1.25)), Y(0, scale(25)), math.max(X(-halfW, 1.25), X(halfW, 1.25)), HIGH)
	for _, l in lines do
		local tint = if l[3] or l.centerColor then toColor(S.CenterColor) else toColor(S.MarkingColor)
		local thick = math.max(l.width * px * 0.8, 1)
		local start, last = AWAY / nearest - AWAY, 110
		local long, step = last - start, last - start
		if l[2] == "Dashed" then
			long, step = math.max(S.DashLength, 1), math.max(S.DashLength + S.GapLength, 6)
			start = -step * math.ceil(-start / step)
		end
		for d = start, last, step do
			-- (before the mouth, just inside, further in)
			for _, part in { { -AWAY, 0, 1 }, { 0, 22, 0.9 }, { 22, last, 0.6 } } do
				local d0, d1 = math.max(d, part[1], AWAY / nearest - AWAY), math.min(d + long, part[2])
				if d1 - d0 > 0.5 then
					local f0, f1 = scale(d0), scale(d1)
					if math.abs(Y(0, f0) - Y(0, f1)) > 0.7 then
						pen.line(X(l[1], f0), Y(0, f0), X(l[1], f1), Y(0, f1), if d0 > 15 then 1 else thick, shade(tint, if lit == DIM and part[1] >= 0 then part[3] * 0.7 else part[3]))
					end
				end
			end
		end
	end

	-- what's beside it
	for _, side in { -1, 1 } do
		local walk = prof.walk[side]
		local hand = if side * flip < 0 then "Left" else "Right"
		if walk then
			local tint = toColor(if walk.own then S.WalkwayColor else S.SidewalkColor)
			local outer = prof.xw[side]
			if walk.top < vy - 0.5 then
				rows(0, if walk.own then 1 else 99, function(r: number, f: number)
					-- (its side, to the road)
					local near = math.min((r + 0.5 - eye) / ((vy - walk.top) * px), if walk.own then 1 else 99)
					box(X(side * walk.x0, f), r, X(side * walk.x0, near), r + 1, shade(tint, math.min(dark(f), 1) * 0.62))
				end)
				rows(walk.top, if walk.own then 1 else 99, function(r: number, f: number)
					box(X(side * walk.x0, f), r, X(side * outer, f), r + 1, shade(tint, if f > 1 then 1 else dark(f)))
				end)
				if not walk.own then
					smooth(side * outer, walk.top, tint)
					smooth(side * walk.x0, walk.top / 2, shade(tint, 0.62))
				end
			end
			if walk.own then
				box(X(side * walk.x0), Y(walk.top), X(side * outer), Y(0), shade(tint, 0.84))
			end
			local p = pen.piece(hand .. " Walkway", if walk.own then "Tunnels" else "Sidewalks", string.format(if walk.own then "Raised walkway, %s wide" else "Sidewalk, %s wide",
				studs(walk.x1 - walk.x0)), if walk.own then { "Walkways", "Walkway Width" } else { "Sidewalk Width" })
			local f = scale(25)
			p.add(math.min(X(side * walk.x0, f), X(side * outer)), Y(walk.top, f), math.max(X(side * walk.x0, f), X(side * outer)), Y(0) + 1)
			if walk.own and S.WalkwayRailings then
				local rail, H = toColor(S.RailingColor), math.max(S.RailingHeight, 0.5)
				local x = side * (walk.x0 + 0.3)
				for k = 9, 0, -1 do
					local g = scale(0.3 + 4 * k)
					box(X(x, g) - 0.5, Y(walk.top + H, g), X(x, g) + 0.5, Y(walk.top, g), shade(rail, dark(g)))
				end
				for _, y in { walk.top + H * 0.5, walk.top + H } do
					pen.line(X(x), Y(y), X(x, scale(16)), Y(y, scale(16)), 1, shade(rail, 1.1))
					pen.line(X(x, scale(16)), Y(y, scale(16)), X(x, scale(90)), Y(y, scale(90)), 1, shade(rail, dark(scale(40))))
				end
				local q = pen.piece(hand .. " Railing", "Tunnels", string.format("Railing, %s high", studs(H)), { "Walkway Railings", "Railing Height" })
				q.add(math.min(X(x), X(x, f)), Y(walk.top + H), math.max(X(x), X(x, f)), Y(walk.top + 0.3))
			end
		end
	end

	-- what stands down the middle
	if support then
		local high = support.top or Tunnels.ceilingAt(prof, support.x) or prof.crown
		local x0, x1 = support.x - support.w / 2, support.x + support.w / 2
		local near = X(x1, scale(190))
		if support.kind == "Wall" then
			for x = math.round(math.min(near, X(x1))), math.round(math.max(near, X(x1))) - 1 do
				local f = math.clamp((x + 0.5 - X(vx)) / (X(x1) - X(vx)), 0.01, 1)
				box(x, Y(high, f), x + 1, Y(0, f), shade(pillarTint, dark(f) * 0.72))
			end
			box(X(x0), Y(high), X(x1), Y(0), pillarTint)
		else
			local spacing = math.max(S.PillarSpacing, support.w + 1)
			pen.line(X(x1), Y(high - 0.5), X(x1, scale(150)), Y(high - 0.5, scale(150)), math.max(px, 1), shade(pillarTint, 0.6))
			for k = math.min(math.floor(120 / spacing), 10), 0, -1 do
				local f = scale((k + 0.5) * spacing)
				box(X(x0, f), Y(high, f), X(x1, f), Y(0, f), shade(pillarTint, math.max(dark(f), 0.3)))
			end
			box(X(x0 - 0.3), Y(high), X(x1 + 0.3), Y(high - 1.2), pillarTint)
		end
		local p = pen.piece("Middle Support", "Tunnels", string.format(if support.kind == "Wall" then "A wall down the middle, %s wide" else "Pillars down the middle, %s wide",
			studs(support.w)), { "Middle Support", "Pillar Width" })
		p.add(math.min(X(x0), X(x1)), Y(high), math.max(X(x0), X(x1)), Y(0))
	end

	-- lights and fans, the farthest first
	if S.JetFans and kind ~= "Custom" then
		local p = pen.piece("Jet Fans", "Tunnels", string.format("Jet fans, a pair every %s", studs(S.FanSpacing)), { "Jet Fans", "Fan Spacing" })
		local f = scale(8)
		for _, x in prof.rows do
			for _, dx in { -1.4, 1.4 } do
				local y = Tunnels.ceilingAt(prof, x + dx)
				if y then
					pen.owner = p
					local d = math.max(math.round(2.2 * px * f), 3)
					pen.disc(X(x + dx, f), Y(y - 1.7, f), d, toColor(S.FixtureColor))
					if d >= 4 then
						pen.disc(X(x + dx, f), Y(y - 1.7, f), d - 2, DARK)
					end
					pen.owner = nil
					p.add(X(x + dx, f) - d / 2, Y(y - 1.7, f) - d / 2, X(x + dx, f) + d / 2, Y(y - 1.7, f) + d / 2)
				end
			end
		end
	end
	if S.TunnelLights ~= "None" and kind ~= "Custom" then
		local glow, spacing = toColor(S.LightColor), math.max(S.LightSpacing, 2)
		local p = pen.piece("Lights", "Tunnels", string.format("Lights on the %s, every %s", if S.TunnelLights == "Ceiling" then "ceiling" else "walls", studs(S.LightSpacing)),
			{ "Lights", "Light Spacing" })
		local spots: { any } = {}
		if S.TunnelLights == "Ceiling" then
			for _, x in prof.rows do
				local y = Tunnels.ceilingAt(prof, x)
				if y then
					table.insert(spots, { x, y - 0.2, 1.8, 0.8 })
				end
			end
		else
			for _, side in { -1, 1 } do
				local poly = if side > 0 then polys[#polys] else polys[1]
				local low = (if prof.walk[side] then prof.walk[side].top else 0) + 2.5
				local y = math.clamp(prof.C * 0.6, low, math.max(rings[1].spring - 0.75, low))
				local a, c = across(poly, y)
				if not (open and side == open) then
					table.insert(spots, { if side > 0 then c - 0.2 else a + 0.2, y, 0.8, 1.4 })
				end
			end
		end
		-- (as many as can be told apart)
		local first = math.min(spacing / 2, 12)
		pen.owner = p
		for k = math.min(math.floor(130 / spacing), 14), 0, -1 do
			local f = scale(first + k * spacing)
			for _, one in spots do
				local x, y = X(one[1], f), Y(one[2], f)
				local across_, high = math.max(one[3] * px * f, 2), math.max(one[4] * px * f, 1)
				pen.box(x - across_ / 2, y - high / 2, x + across_ / 2, y + high / 2, glow)
			end
		end
		pen.owner = nil
		for _, one in spots do
			local f0, f1 = scale(first), scale(first + 2 * spacing)
			local x0, x1, y0, y1 = X(one[1], f0), X(one[1], f1), Y(one[2], f0), Y(one[2], f1)
			p.add(math.min(x0, x1) - 2, math.min(y0, y1) - 2, math.max(x0, x1) + 2, math.max(y0, y1) + 2, 6)
		end
	end
	return inWords(prof.crown)
end

-- Lays the strip in `parent`: ui, open and what it returns as RoadStrip.lay has them.
function TunnelStrip.lay(ui: any, parent: any, open: (page: string, fields: any?) -> ()): any
	return StripPicture.lay(ui, parent, open, { name = "TunnelStrip", colors = COLORS, draw = draw })
end

return TunnelStrip
