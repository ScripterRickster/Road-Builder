--[[
	Tunnels: The tunnel round a Generated road. Tunnels.plan finds where one runs: all along a road built as a tunnel
	(Build: Tunnel), and with Auto Tunnels wherever something lies over the road (the terrain, parts, or both: Detect) at
	least Min Cover deep over the tunnel's roof, for Min Tunnel Length or more; never through an intersection, nor where
	a ramp leaves or joins. Where something only stands in the road's way, nothing over it (the cut into a hillside
	before a portal), the road runs through a cut: cleared, with no tunnel. Tunnels.build builds it, by Tunnel Type
	(Tunnels tab):
	  * Box: upright walls under a flat roof (cut and cover);
	  * Arch: upright walls under a rounded roof, Arch Rise over them (0: a half circle);
	  * Horseshoe: walls curving in to the floor under a round crown (a mountain tunnel's);
	  * Circular: a bored tube, the road across it;
	  * Gallery: a roof on a wall at the hill side and on columns every Column Spacing at the other, open (Gallery Open
	    Side; Auto: the side less stands in the way of);
	  * Rock: no lining, the terrain carved out round it, its faces in Rock Material;
	  * Custom: a tunnel template of your own (see customTunnel).
	Each is fitted round the road (see profileOf): Tunnel Clearance over its lanes (and the lights and fans hung over
	them), 8 studs over walkways, walls Wall Gap past what's beside the road (on a low kerb), its lining Lining
	Thickness thick. Beside the road (Walkways): the road's own sidewalks, Raised Walkways of the tunnel's own (Walkway
	Sides, Width, Height; Railings), or None (the road's sidewalks stop at the portals, see Tunnels.openSidewalks). Down
	the middle (Middle Support): Pillars every Pillar Spacing or a Wall, an arch's (or rock tunnel's) two vaults
	springing from it. Lights on the ceiling (over each direction's lanes) or the walls every Light Spacing (Light
	Objects: SurfaceLights on them), Jet Fans in pairs every Fan Spacing, tiles on the walls up to Tile Height. At each
	end a portal (Portal Style): a Headwall round the opening, the lining run Portal Length on out of the hill as a
	Hood, or cut back on a slant (Bevelled). Parts are named by role (see Config.TUNNEL_ROLES: each role's name is a
	setting, for a game's scripts to find them by), in the looks of the lining, tiles, portals, walkways, railings,
	pillars and fixtures (lights glow in Light Color).
	What's in a tunnel's way is cleared once the build is done (Tunnels.prepare, then Tunnels.apply in its undo step):
	with Clear Terrain the terrain in it, and in its cuts, carved out (a rock tunnel's faces left in Rock Material), only the
	cells that change written, so a place's own terrain materials and its shores stay what they are;
	parts by Parts In The Way: Cut Out (the tunnel's shape cut out of them with solid modeling), Remove, or Keep.
	With Ground Under Roads on (Terrain tab) the hill is looked at as it'd be without the road's own work (see Bridges.bare), and the
	terrain of its cuts slopes as the road's own cuttings do.
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local Mirror = require(script.Parent.Mirror)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Path = require(script.Parent.Path)
local Barrier = require(script.Parent.Barrier)
local Templates = require(script.Parent.Templates)
local TemplateAnalysis = require(script.Parent.TemplateAnalysis)
local RoadData = require(script.Parent.RoadData)
local RoadContext = require(script.Parent.RoadContext)
local Stretches = require(script.Parent.Stretches)
local Lanes = require(script.Parent.Lanes)
local PieceTemplates = require(script.Parent.PieceTemplates)
local Bridges = require(script.Parent.Bridges)
local GroundBook = require(script.Parent.GroundBook)
local GroundCells = require(script.Parent.GroundCells)

local S = Config.S
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local computePath = Path.computePath
local emitBarrier = Barrier.emitBarrier
local getTemplate = Templates.getTemplate
local analyzeTemplate = TemplateAnalysis.analyzeTemplate
local wayOf = TemplateAnalysis.wayOf
local withSettings = RoadData.withSettings
-- (a frame for Studio now and then all through a long tunnel)
local breathe = Config.breathe
local pathHelper = RoadContext.pathHelper
local roadStretches = Stretches.roadStretches

-- how far apart along the road what's over it is looked for (Auto Tunnels); headroom kept over a walkway; a kerb's
-- height (where nothing walks beside the road); how far past a tunnel's outside the terrain is carved (a rock tunnel's:
-- past its faces); tiles' thickness; how far a headwall reaches past the lining (each side and over it), and how thick
local STEP, WALK_CLEAR, KERB, PAD, ROCK_PAD, TILE_T, MARGIN, FACADE_T = 4, 8, 0.5, 0.75, 1, 0.12, 3, 2
-- how far under the road a rock tunnel's floor lies (ROCK_PAD: how far off its walls are: rock lies rough, here and there close to a stud out of its place)
local ROCK_FLOOR = 3
-- the room a ceiling light takes under the ceiling; a jet fan's body (across, and along the road) and how far under the
-- ceiling it hangs; how far apart a railing's posts stand; how deep a rock tunnel's faces are left in Rock Material
local LIGHT_ROOM, FAN_DIA, FAN_LEN, FAN_DROP, RAIL_SPACING, ROCK_SHELL = 0.8, 2.2, 7, 0.6, 4, 4.7

local Tunnels = {}

-- A role's parts' name (its setting: Tunnel Part Names, Tunnels tab), or the role's own name where that's empty.
local ROLES: { [string]: any } = {}
for _, r in Config.TUNNEL_ROLES do
	ROLES[r.role] = r
end
local function nameOf(role: string): string
	local r = ROLES[role]
	local v = S[r.key]
	return if type(v) == "string" and v:match("%S") then v else r.default
end
Tunnels.nameOf = nameOf

-- the look (the prefix of its Material and Color settings) each role's parts take: lights glow in the Light Color
local LOOKS = {
	Wall = "TunnelLining", Roof = "TunnelLining", Floor = "TunnelLining", Tile = "TunnelTile", Portal = "Portal",
	Walkway = "Walkway", Railing = "Railing", Pillar = "TunnelPillar", Light = "Light", Fan = "Fixture",
}

-- A part of the tunnel, in role `role`'s look (or `look`'s): a block (a plain MeshPart brick with Tunnels As:
-- MeshPart), or shape "Cylinder" or "Wedge". Lights and fans collide with nothing; lights cast no shadow.
local function newPart(role: string, shape: string?, look: string?): any
	local p: any = Instance.new(if shape == "Wedge"
		then "WedgePart"
		elseif not shape and S.TunnelsAs == "MeshPart" then "MeshPart"
		else "Part")
	p.Name = nameOf(role)
	p.Anchored = true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local lk = look or LOOKS[role]
	if lk == "Light" then
		p.Material = Enum.Material.Neon
		p.Color = toColor(S.LightColor)
		p.CastShadow = false
	else
		Materials.paint(p, lk .. "Material")
		p.Color = toColor(S[lk .. "Color"])
	end
	if shape == "Cylinder" then
		p.Shape = Enum.PartType.Cylinder
	end
	if role == "Light" or role == "Fan" then
		p.CanCollide = false
	end
	return p
end

--------------------------------------------------------------------------------
-- Along the road
--------------------------------------------------------------------------------

-- The road's middle at s along it (on its surface; where it's banked, as it'd lie level: a tunnel never runs there, see
-- BankLevels, and what stands in its way is looked for alike either way), its heading in plan, its right, and its heading
-- (climbing with it).
local function frameAt(t: any, s: number): (any, any, any, any)
	local p, sg, _, along = t.hp.point(s)
	local f = Vector3.new(sg.d.X, 0, sg.d.Z)
	f = if f.Magnitude > 1e-6 then f.Unit else Vector3.new(0, 0, -1)
	if sg.l0 then
		p = Vector3.new(p.X, Banking.levelY(sg, along), p.Z)
	end
	return p, f, f:Cross(Vector3.yAxis), sg.d
end

-- The frame at s, x across and y up from the road's surface (up square to the road where it climbs, as the lining
-- lies), facing along it.
local function pitchedAt(t: any, s: number, x: number, y: number): any
	local p, _, r, d = frameAt(t, s)
	local up = r:Cross(d)
	up = if up.Magnitude > 1e-6 then up.Unit else Vector3.yAxis
	return CFrame.fromMatrix(p + r * x + up * y, r, up, r:Cross(up))
end

-- The frame at s, x across and y straight up from the road's surface, upright, facing along it in plan.
local function uprightAt(t: any, s: number, x: number, y: number): any
	local p, f, r = frameAt(t, s)
	return CFrame.fromMatrix(p + r * x + Vector3.new(0, y, 0), r, Vector3.yAxis, -f)
end

-- The road's centerline from s0 to s1 (on its surface) as a polyline: the points there and every bend between (round a
-- loop, s0..s1 may run on past its start, as far as once round).
local function lineOf(t: any, s0: number, s1: number): { any }
	local hp = t.hp
	local marks: { any } = {}
	local laps = if hp.closed and hp.total > 0 then { -1, 0, 1, 2 } else { 0 }
	for _, lap in laps do
		for i = if hp.closed then 1 else 2, #hp.segs do
			local sv = hp.cum[i] + lap * hp.total
			if sv > s0 + 0.01 and sv < s1 - 0.01 then
				table.insert(marks, { sv, hp.segs[i].a })
			end
		end
	end
	table.sort(marks, function(x: any, y: any): boolean
		return x[1] < y[1]
	end)
	local line: { any } = { (hp.point(s0)) }
	for _, m in marks do
		table.insert(line, m[2])
	end
	local last = (hp.point(s1))
	if (last - line[#line]).Magnitude > 0.01 then
		table.insert(line, last)
	end
	return line
end

-- Strips swept along the road from s0 to s1 (see emitBarrier, as Bridges' girders are: one block each per straight run
-- of road, mitred round its bends, following its climbs; where it climbs round a bend, an upright or level one laid as
-- triangles): each { role, look (optional), x, y (its middle, across and up from the road's surface), w, h (its width
-- and height in the cross-section, or along and square to its slant), angle (its slant in the cross-section, radians,
-- counterclockwise from across) }.
local function sweep(t: any, s0: number, s1: number, strips: { any })
	if s1 - s0 < 0.05 or #strips == 0 then
		return
	end
	local line = lineOf(t, s0, s1)
	if #line < 2 then
		return
	end
	local list, lo, hi = {}, math.huge, -math.huge
	for _, st in strips do
		local w, h, angle = st.w, st.h, st.angle or 0
		local c, sn = math.cos(angle), math.sin(angle)
		local rot, sx, sy = CFrame.identity, w, h
		if math.abs(sn) < 1e-6 then
			-- (level)
			sx, sy = w, h
		elseif math.abs(c) < 1e-6 then
			-- (upright)
			sx, sy = h, w
		else
			rot = CFrame.Angles(0, 0, angle)
		end
		if sx > 0.01 and sy > 0.01 then
			local p = newPart(st.role, nil, st.look)
			p.Size = Vector3.new(sx, sy, 1)
			local ex = if rot == CFrame.identity then sx / 2 else math.abs(c) * w / 2 + math.abs(sn) * h / 2
			table.insert(list, {
				base = p, x = st.x, y = st.y, rot = rot, size = p.Size, axis = 3, yAxis = 2, thicken = false, tile = false,
				lo = st.x - ex, hi = st.x + ex, whole = true,
			})
			lo, hi = math.min(lo, st.x - ex), math.max(hi, st.x + ex)
		end
	end
	if #list == 0 then
		return
	end
	t.made += emitBarrier(t.parent, {
		strips = list, repeats = {}, lo = lo, hi = hi, width = hi - lo, length = 1, pullBack = 0, fixed = true, anyDepth = true,
	}, line, table.create(#line, 0), false, false)
end

-- A part placed at frame cf (size size), in role's look; returns it.
local function place(t: any, role: string, cf: any, size: any, shape: string?, look: string?): any
	local p = newPart(role, shape, look)
	p.Size = size
	p.CFrame = cf
	p.Parent = t.parent
	t.made += 1
	return p
end

-- The places every `spacing` from a to b along the road, none nearer an end than `margin` (spread evenly, the first
-- and last as near their ends as that lets them be: a whole number of spacings between).
local function spots(a: number, b: number, spacing: number, margin: number): { number }
	local out = {}
	local from, to = a + margin, b - margin
	if to < from - 1e-6 then
		return out
	end
	local n = math.max(math.floor((to - from) / math.max(spacing, 1) + 0.5), 0)
	if n == 0 then
		table.insert(out, (from + to) / 2)
		return out
	end
	for k = 0, n do
		table.insert(out, from + (to - from) * k / n)
	end
	return out
end

--------------------------------------------------------------------------------
-- The cross-section
--------------------------------------------------------------------------------

-- Points of an arc round (cx, cy), radius R, from angle a0 to a1 (radians, counterclockwise), the first left out (it's
-- the point before), in steps as long as keeps each chord within 0.12 studs of the arc (2 to 8 studs).
local function arcInto(out: { any }, cx: number, cy: number, R: number, a0: number, a1: number)
	local step = math.clamp(math.sqrt(8 * R * 0.12), 2, 8)
	local n = math.max(2, math.ceil(math.abs(a1 - a0) * R / step))
	for k = 1, n do
		local a = a0 + (a1 - a0) * k / n
		table.insert(out, { cx + R * math.cos(a), cy + R * math.sin(a) })
	end
end

-- The lining round a ring (its points, left to right over the top, or closed, clockwise), T thick on its outside:
-- pieces { x, y (middle), w (along it), h (T), angle, mid (the middle of its inside: x, y), k (which segment) }, each
-- run on past a convex corner far enough to close the outside of it (at a square corner only the piece before it: the
-- one after starts flush with that one's inside, so no two faces lie in one plane).
local function liningOf(pts: { any }, closed: boolean, T: number): { any }
	local n = #pts
	local count = if closed then n else n - 1
	local dirs: { any } = {}
	for k = 1, count do
		local p, q = pts[k], pts[k % n + 1]
		local dx, dy = q[1] - p[1], q[2] - p[2]
		local len = math.sqrt(dx * dx + dy * dy)
		dirs[k] = if len > 1e-6 then { dx / len, dy / len, len } else false
	end
	local before, after = table.create(count, 0), table.create(count, 0)
	for k = 1, count do
		local j = if k > 1 then k - 1 elseif closed then count else nil
		local e1, e2 = j and dirs[j], dirs[k]
		if e1 and e2 then
			local cross = e1[1] * e2[2] - e1[2] * e2[1]
			if cross < -1e-6 then
				local turn = math.acos(math.clamp(e1[1] * e2[1] + e1[2] * e2[2], -1, 1))
				if math.abs(turn - math.pi / 2) < math.rad(1) then
					before[j :: number] = T
				else
					local e = T * math.min(math.tan(turn / 2), 2)
					before[j :: number], after[k] = e, e
				end
			end
		end
	end
	local out = {}
	for k = 1, count do
		local e = dirs[k]
		if e then
			local p = pts[k]
			local nx, ny = -e[2], e[1]
			local mid = e[3] / 2 + (before[k] - after[k]) / 2
			table.insert(out, {
				x = p[1] + e[1] * mid + nx * T / 2, y = p[2] + e[2] * mid + ny * T / 2, w = e[3] + before[k] + after[k], h = T,
				angle = math.atan2(e[2], e[1]), mid = { p[1] + e[1] * e[3] / 2, p[2] + e[2] * e[3] / 2 }, k = k,
				e = e,
			})
		end
	end
	return out
end

-- The tunnel's cross-section (x across, + = right of the road; y up from its surface), fitted round the road (ctx: its
-- layout) as the settings have it; open: a gallery's open side (1 = right, -1 = left). See Tunnels' header. Returns {
-- kind, lined (a lining of parts), C (clearance), T (lining), foot (how far the walls reach down), edge[side] (what's
-- beside the road reaches this far out), walk[side] ({ x0, x1, top, own }: a sidewalk or walkway), kerb[side] (the
-- floor beside the road where nothing walks: { x0, x1 }), rings ({ pts, closed, spring (where its walls give way to
-- its roof) }), polys (the inside, each a closed polygon down to the floor: the space carved out), support ({ kind,
-- x, w, top, beam } down the middle), rows (where ceiling lights and fans hang across), lo, hi, top (its outside's
-- reach), crown (its inside's highest), cover and envelope (where what's over the road and in its way is looked for)
-- }.
local function profileOf(ctx: any, open: number): any
	local kind = S.TunnelType
	local halfW = S.Width / 2
	local C = math.max(S.TunnelClearance, 4)
	local T = math.max(S.LiningThickness, 0.25)
	local lined = kind ~= "Rock" and kind ~= "Custom"
	local foot = math.max(S.Thickness, 0.1) + (if S.Platform then math.max(S.PlatformDepth, 0.05) else 0) + 0.5
	local mode = S.TunnelWalkways
	-- (sunk: how far under its surface what it lies on is, over what it takes on a road: a railway track's bed, see RailWorks)
	local prof: any = {
		kind = kind, lined = lined, C = C, T = if lined then T else 0, foot = foot, halfW = halfW, edge = {}, walk = {},
		kerb = {}, xw = {}, rings = {}, polys = {}, rows = {}, open = open, sunk = (ctx and ctx.sunk) or 0,
		under = ctx and ctx.under,
	}
	for _, side in { 1, -1 } do
		local sidewalk = if side > 0 then S.RightSidewalk else S.LeftSidewalk
		local raised = mode == "Raised Walkways" and (S.WalkwaySides == "Both" or (S.WalkwaySides == "Right") == (side > 0))
		local gap = 0
		if mode == "Road's Sidewalks" and sidewalk then
			prof.edge[side] = halfW + math.max(S.SidewalkWidth, 0)
			prof.walk[side] = { x0 = halfW, x1 = prof.edge[side], top = S.CurbHeight, own = false }
		elseif raised then
			prof.edge[side] = halfW + math.max(S.WalkwayWidth, 0.5)
			prof.walk[side] = { x0 = halfW, x1 = prof.edge[side], top = math.max(S.WalkwayHeight, 0.1), own = true }
		else
			prof.edge[side] = halfW
			gap = math.max(S.TunnelWallGap, 0)
			if gap > 0.01 and kind ~= "Rock" then
				prof.kerb[side] = { x0 = halfW, x1 = halfW + gap }
			end
		end
		prof.xw[side] = prof.edge[side] + gap
	end
	-- what stands down the middle, where (the middle of the lanes: in the median), and where its lanes begin (laid out
	-- from the road's own settings where it has no context, its markings a texture, say)
	local layout = (ctx and ctx.layout)
		or (if S.Style == "Generated" then Lanes.laneLayout(PieceTemplates.barrierWidths()) else nil)
	local xc = if layout then tonumber(layout.center) or 0 else 0
	local laneIn = if layout then math.max(tonumber(layout.median) or 0, 0) else 0
	local wm = math.max(S.PillarWidth, 0.5)
	local support = if kind == "Custom" then "None" else S.MiddleSupport
	local twin = support ~= "None" and (kind == "Arch" or kind == "Rock")
	-- (lights and fans over each direction's lanes, either side of what's down the middle; over the middle of a road
	-- one way, or narrow; their lanes reaching out to the edge, or where a parking lane lies to its edge line)
	local inner = math.max(laneIn, if support ~= "None" then wm / 2 + 0.25 else 0)
	local function reach(side: number): number
		local parked = if side > 0 then S.RightParking else S.LeftParking
		return if layout and parked then Lanes.edgeLineAt(layout, side) else halfW
	end
	if support ~= "None" or (S.TwoWay and halfW >= 10) then
		prof.rows = { (-reach(-1) + xc - inner) / 2, (reach(1) + xc + inner) / 2 }
	elseif layout and (S.LeftParking or S.RightParking) then
		prof.rows = { (reach(1) - reach(-1)) / 2 }
	else
		prof.rows = { 0 }
	end
	-- (a railway track's: beside its wires)
	if ctx and ctx.rows then
		prof.rows = ctx.rows
	end
	-- what must lie under the inside of the lining: the clearance over the lanes, from edge to edge and out from the
	-- middle, and room for the lights and fans over them; headroom over walkways (a round roof's pieces, chords of it,
	-- sag a little under it: each kept a fifth of a stud inside its circle, by the radius, see archSpring)
	local sag = if kind == "Box" or kind == "Gallery" or kind == "Custom" then 0 else 0.2
	local needs: { any } = { { -halfW, C }, { halfW, C } }
	if support ~= "None" then
		table.insert(needs, { xc - inner, C })
		table.insert(needs, { xc + inner, C })
	end
	for _, x in prof.rows do
		if S.TunnelLights == "Ceiling" then
			table.insert(needs, { x - 0.6, C + LIGHT_ROOM })
			table.insert(needs, { x + 0.6, C + LIGHT_ROOM })
		end
		if S.JetFans then
			local reach = FAN_DIA + 0.4
			table.insert(needs, { x - reach, C + FAN_DROP + FAN_DIA + 0.2 })
			table.insert(needs, { x + reach, C + FAN_DROP + FAN_DIA + 0.2 })
		end
	end
	local walkTop = 0
	for _, side in { 1, -1 } do
		local w = prof.walk[side]
		if w then
			table.insert(needs, { side * (w.x0 + w.x1) / 2, w.top + math.min(WALK_CLEAR, C) })
			walkTop = math.max(walkTop, w.top)
		end
	end
	local minWall = math.max(walkTop + 3, 3)
	local left, right = -prof.xw[-1], prof.xw[1]
	local highest = 0
	for _, n in needs do
		highest = math.max(highest, n[2])
	end
	-- (each ring's lining: walls up to its spring line, roof over it)
	local function addRing(pts: { any }, closed: boolean, spring: number)
		table.insert(prof.rings, { pts = pts, closed = closed, spring = spring })
	end
	-- a vault over xa..xb (upright walls up to its spring line, a round roof Arch Rise over them: a half circle at 0):
	-- the spring line its needs between want (each sag inside its circle, by the radius: a chord across it never comes
	-- nearer it than that, however steep the roof is there), and its ring at spring line Hs (wallR: with no wall at its
	-- right, standing on the middle support there; wallL likewise)
	local function archShape(xa: number, xb: number): (number, number, number, number)
		local a, xm = (xb - xa) / 2, (xa + xb) / 2
		local f = if S.TunnelArchRise > 0 then math.min(S.TunnelArchRise, a) else a
		local R = (a * a + f * f) / (2 * f)
		return a, xm, f, R
	end
	local function archSpring(xa: number, xb: number): number
		local a, xm, f, R = archShape(xa, xb)
		local Hs = minWall
		for _, n in needs do
			if n[1] >= xa - 1e-6 and n[1] <= xb + 1e-6 then
				local dx = n[1] - xm
				Hs = math.max(Hs, n[2] - (f - R + math.sqrt(math.max((R - sag) ^ 2 - dx * dx, 0))))
			end
		end
		return Hs
	end
	local function archRing(xa: number, xb: number, Hs: number, wallL: boolean, wallR: boolean): ({ any }, number)
		local a, xm, f, R = archShape(xa, xb)
		local yc = Hs + f - R
		local alpha = math.atan2(Hs - yc, a)
		local pts: { any } = {}
		if wallL then
			table.insert(pts, { xa, 0 })
		end
		table.insert(pts, { xa, Hs })
		arcInto(pts, xm, yc, R, math.pi - alpha, alpha)
		pts[#pts] = { xb, Hs }
		if wallR then
			table.insert(pts, { xb, 0 })
		end
		return pts, Hs + f
	end
	-- (a vault's inside, down to the floor)
	local function polyOf(pts: { any }): { any }
		local poly = table.clone(pts)
		local first, last = pts[1], pts[#pts]
		if last[2] > 1e-6 then
			table.insert(poly, { last[1], 0 })
		end
		if first[2] > 1e-6 then
			table.insert(poly, { first[1], 0 })
		end
		return poly
	end
	local crown = 0
	if kind == "Box" or kind == "Gallery" or kind == "Custom" then
		local Hr = math.max(highest, minWall)
		if kind == "Gallery" then
			-- (a roof on the hill side's wall, out past the open side's columns a stud)
			local o = if open < 0 then -1 else 1
			local reach = prof.xw[o] + wm + 1
			prof.columns = { x0 = prof.xw[o], x1 = prof.xw[o] + wm, side = o }
			local pts = if o > 0
				then { { left, 0 }, { left, Hr }, { reach, Hr } }
				else { { -reach, Hr }, { right, Hr }, { right, 0 } }
			addRing(pts, false, Hr)
			table.insert(prof.polys, if o > 0
				then { { left, 0 }, { left, Hr }, { reach, Hr }, { reach, 0 } }
				else { { -reach, 0 }, { -reach, Hr }, { right, Hr }, { right, 0 } })
		elseif kind == "Box" then
			local pts = { { left, 0 }, { left, Hr }, { right, Hr }, { right, 0 } }
			addRing(pts, false, Hr)
			table.insert(prof.polys, polyOf(pts))
		end
		crown = Hr
		if support ~= "None" and kind ~= "Custom" then
			prof.support = { kind = support, x = xc, w = wm, top = Hr, beam = Hr - 1 }
		end
	elseif kind == "Arch" or kind == "Rock" then
		if twin then
			local xa, xb = xc - wm / 2, xc + wm / 2
			local Hs = math.max(archSpring(left, xa), archSpring(xb, right))
			local p1, c1 = archRing(left, xa, Hs, true, false)
			local p2, c2 = archRing(xb, right, Hs, false, true)
			addRing(p1, false, Hs)
			addRing(p2, false, Hs)
			table.insert(prof.polys, polyOf(p1))
			table.insert(prof.polys, polyOf(p2))
			crown = math.max(c1, c2)
			prof.support = { kind = support, x = xc, w = wm, top = Hs }
			prof.rows = if ctx and ctx.rows then ctx.rows else { (left + xa) / 2, (xb + right) / 2 }
		else
			local Hs = archSpring(left, right)
			local pts, c = archRing(left, right, Hs, true, true)
			addRing(pts, false, Hs)
			table.insert(prof.polys, polyOf(pts))
			crown = c
		end
	elseif kind == "Horseshoe" then
		-- a round crown (radius a, its middle on the spring line) on walls curving in to the floor: arcs 2.5 times as
		-- round, meeting it square to the spring line, reaching the floor at the walls' feet
		local hw, xm = (right - left) / 2, (right + left) / 2
		-- (the spring line under a crown of radius a: its needs under it, each sag inside it by the radius)
		local function springFor(a: number): number
			local Hs = minWall
			for _, n in needs do
				local dx = math.abs(n[1] - xm)
				Hs = math.max(Hs, n[2] - math.sqrt(math.max((a - sag) ^ 2 - dx * dx, 0)))
			end
			return Hs
		end
		-- (how far in from the walls' feet the side arcs reach the floor with a crown of radius a: more than nothing, the
		-- crown's too small for its spring line; the crown's the one where it's nothing, found by halving)
		local function shortBy(a: number): number
			local Hs, R2 = springFor(a), 2.5 * a
			if Hs >= R2 then
				return math.huge
			end
			return hw - a + R2 - math.sqrt(R2 * R2 - Hs * Hs)
		end
		local lo, hi = hw, hw
		for _ = 1, 60 do
			hi *= 2
			if shortBy(hi) <= 0 then
				break
			end
		end
		for _ = 1, 80 do
			local m = (lo + hi) / 2
			if shortBy(m) > 0 then
				lo = m
			else
				hi = m
			end
		end
		local a = hi
		local Hs = springFor(a)
		local R2 = 2.5 * a
		local phi = math.asin(math.clamp(Hs / R2, 0, 1))
		local pts: { any } = { { left, 0 } }
		arcInto(pts, xm - a + R2, Hs, R2, math.pi + phi, math.pi)
		arcInto(pts, xm, Hs, a, math.pi, 0)
		arcInto(pts, xm + a - R2, Hs, R2, 0, -phi)
		pts[#pts] = { right, 0 }
		addRing(pts, false, Hs)
		table.insert(prof.polys, polyOf(pts))
		crown = Hs + a
		if support ~= "None" then
			prof.support = { kind = support, x = xc, w = wm }
		end
	elseif kind == "Circular" then
		-- the smallest circle round the floor (from wall to wall, at the road's surface) and what must lie inside it
		local hw, xm = (right - left) / 2, (right + left) / 2
		local function radius(yc: number): number
			local R = math.sqrt(hw * hw + yc * yc)
			for _, n in needs do
				local dx, dy = n[1] - xm, n[2] - yc
				R = math.max(R, math.sqrt(dx * dx + dy * dy) + sag)
			end
			return R
		end
		local lo, hi = -hw, highest
		for _ = 1, 60 do
			local m1, m2 = lo + (hi - lo) / 3, hi - (hi - lo) / 3
			if radius(m1) < radius(m2) then
				hi = m2
			else
				lo = m1
			end
		end
		local yc = (lo + hi) / 2
		local R = radius(yc)
		local chord = math.sqrt(math.max(R * R - yc * yc, 0))
		-- (round from the floor's left end, over the top and back under, clockwise)
		local beta = math.atan2(yc, chord)
		local pts: { any } = { { xm - chord, 0 } }
		arcInto(pts, xm, yc, R, math.pi + beta, -beta)
		pts[#pts] = { xm + chord, 0 }
		local upper = #pts
		arcInto(pts, xm, yc, R, -beta, -math.pi + beta)
		table.remove(pts)
		addRing(pts, true, yc)
		local poly = {}
		for k = 1, upper do
			table.insert(poly, pts[k])
		end
		table.insert(prof.polys, poly)
		crown = yc + R
		prof.circle = { x = xm, y = yc, R = R, chord = chord }
		-- (the floor reaches out to the tube where it's wider than the walls' feet)
		for _, side in { 1, -1 } do
			local reach = side * xm + chord
			if prof.kerb[side] then
				prof.kerb[side].x1 = reach
			end
			prof.xw[side] = reach
		end
		if support ~= "None" then
			prof.support = { kind = support, x = xc, w = wm }
		end
	end
	prof.crown = crown
	prof.top = crown + prof.T
	-- (the reach of its outside across: past its walls by the lining, or what its rings reach)
	local lo, hi = left - prof.T, right + prof.T
	for _, ring in prof.rings do
		for _, p in ring.pts do
			lo, hi = math.min(lo, p[1] - prof.T), math.max(hi, p[1] + prof.T)
		end
	end
	prof.lo, prof.hi = lo, hi
	-- what's over the road is looked for over its roof, Min Cover up (at least 4 studs, past what clearing it carves
	-- out of the terrain, so a tunnel built is found again when the road is rebuilt): over its middle and half way out
	-- each side
	local cy = prof.top + math.max(S.TunnelMinCover, 4)
	local mid = (lo + hi) / 2
	prof.cover = { { mid - (hi - lo) / 4, cy }, { mid, cy }, { mid + (hi - lo) / 4, cy } }
	-- what's in its way, in the clearance over the road and what's beside it (from 2 studs up: the ground the road lies
	-- on isn't)
	prof.envelope = {}
	local x0, x1 = -(prof.edge[-1] - 0.5), prof.edge[1] - 0.5
	local nx = math.max(1, math.ceil((x1 - x0) / 4))
	local ny = math.max(1, math.ceil((C - 2) / 4))
	for i = 0, nx do
		for j = 0, ny do
			table.insert(prof.envelope, { x0 + (x1 - x0) * i / nx, 2 + (C - 2) * j / ny })
		end
	end
	-- (and parts in its way lower down, from half a stud up, where a cut or a portal's approach ends: see cutsOf)
	prof.low = {}
	for i = 0, nx do
		table.insert(prof.low, { x0 + (x1 - x0) * i / nx, 0.5 - prof.sunk })
	end
	return prof
end
Tunnels.profileOf = profileOf
Tunnels.liningOf = liningOf

--------------------------------------------------------------------------------
-- Building it
--------------------------------------------------------------------------------

-- How far down the floor beside the road reaches at x across (a tube's no further than its inside lets it, so it never
-- shows outside it).
local function footAt(prof: any, x: number): number
	local c = prof.circle
	if c then
		local dx = math.abs(x - c.x)
		return math.min(prof.foot, if dx < c.R then math.max(math.sqrt(c.R * c.R - dx * dx) - c.y, 0.3) else 0.3)
	end
	return prof.foot
end

-- The lining's pieces as strips for sweep (see liningOf): its walls up to each ring's spring line, its roof over it (a
-- tube's lower half walls); thick (optional) thicker, from `inset` out from its inside (a hood's mouth: see hoodFrame).
local function liningStrips(prof: any, list: { any }, thick: number?, inset: number?, role: string?, look: string?)
	if not prof.lined then
		return
	end
	local T = thick or prof.T
	for _, ring in prof.rings do
		for _, el in liningOf(ring.pts, ring.closed, T) do
			local nx, ny = -el.e[2], el.e[1]
			local steep = math.abs(math.sin(el.angle)) > 0.6
			local r = role or (if el.mid[2] < ring.spring - 0.01 or (steep and el.mid[2] < ring.spring + 0.01) then "Wall" else "Roof")
			table.insert(list, {
				role = r, look = look, x = el.x + nx * (inset or 0), y = el.y + ny * (inset or 0), w = el.w, h = el.h,
				angle = el.angle,
			})
		end
	end
end

-- The floor beside the road as strips for sweep: raised walkways of the tunnel's own (out into the wall), and kerbs
-- where nothing walks.
local function floorStrips(prof: any, list: { any })
	local into = if prof.lined then prof.T / 2 else ROCK_PAD + 0.5
	-- (under a railway track's bed, where that's narrower than the tunnel: see RailWorks)
	if prof.under then
		table.insert(list, { role = "Floor", x = 0, y = 0.1 - prof.under - 0.3, w = 2 * prof.halfW, h = 0.6 })
	end
	for _, side in { 1, -1 } do
		local w = prof.walk[side]
		if w and w.own then
			local x0, x1 = w.x0, prof.xw[side] + into
			local bottom = footAt(prof, x1)
			table.insert(list, { role = "Walkway", x = side * (x0 + x1) / 2, y = (w.top - bottom) / 2, w = x1 - x0, h = w.top + bottom })
		end
		local k = prof.kerb[side]
		if k then
			local x0, x1 = k.x0, k.x1 + into
			local bottom = footAt(prof, x1)
			table.insert(list, { role = "Floor", x = side * (x0 + x1) / 2, y = (KERB - bottom) / 2, w = x1 - x0, h = KERB + bottom })
		end
	end
end

-- What the floor beside the road on `side` stands up to (a walkway's or sidewalk's top, a kerb's, the road's).
local function floorTop(prof: any, side: number): number
	local w = prof.walk[side]
	if w then
		return w.top
	end
	return if prof.kerb[side] then KERB else 0
end

-- The wall tiles as strips for sweep: on the lining's inside wherever it stands steeper than a slope, from the floor
-- beside the road up to Tile Height.
local function tileStrips(prof: any, list: { any })
	if not S.WallTiles or not prof.lined then
		return
	end
	local top = math.max(S.TileHeight, 0.5)
	local middle = (prof.lo + prof.hi) / 2
	for _, ring in prof.rings do
		local pts, n = ring.pts, #ring.pts
		for k = 1, if ring.closed then n else n - 1 do
			local p, q = pts[k], pts[k % n + 1]
			local dx, dy = q[1] - p[1], q[2] - p[2]
			local len = math.sqrt(dx * dx + dy * dy)
			if len > 1e-6 and math.abs(dy) / len > 0.3 then
				local side = if (p[1] + q[1]) / 2 < middle then -1 else 1
				local y0 = math.max(math.min(p[2], q[2]), floorTop(prof, side))
				local y1 = math.min(math.max(p[2], q[2]), top)
				if y1 - y0 > 0.05 then
					local t0, t1 = (y0 - p[2]) / dy, (y1 - p[2]) / dy
					local ax, ay = p[1] + dx * t0, p[2] + dy * t0
					local bx, by = p[1] + dx * t1, p[2] + dy * t1
					local ex, ey = dx / len, dy / len
					-- (on its inside, its back a hair into the lining)
					local inward = TILE_T / 2 - 0.02
					table.insert(list, {
						role = "Tile", x = (ax + bx) / 2 + ey * inward, y = (ay + by) / 2 - ex * inward,
						w = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2), h = TILE_T, angle = math.atan2(ey, ex),
					})
				end
			end
		end
	end
end

-- The lining's inside over x: how high (the lowest it comes over x, a tube's top half), and its slant there; nil where
-- none is over x.
local function ceilingAt(prof: any, x: number): (number?, number)
	local best: number?, angle = nil, 0
	for _, ring in prof.rings do
		local pts, n = ring.pts, #ring.pts
		for k = 1, if ring.closed then n else n - 1 do
			local p, q = pts[k], pts[k % n + 1]
			local x0, x1 = math.min(p[1], q[1]), math.max(p[1], q[1])
			if x1 - x0 > 1e-6 and x >= x0 - 1e-6 and x <= x1 + 1e-6 then
				local y = p[2] + (q[2] - p[2]) * (x - p[1]) / (q[1] - p[1])
				if y > 0.5 and (best == nil or y > best) then
					best, angle = y, math.atan2(q[2] - p[2], q[1] - p[1])
				end
			end
		end
	end
	return best, angle
end

Tunnels.ceilingAt = ceilingAt

-- The wall's inside on `side` at height y: how far across, and its slant there (the outermost found on that side of
-- the middle); nil where none.
local function wallAt(prof: any, side: number, y: number): (number?, number)
	local best: number?, angle = nil, 0
	local middle = (prof.lo + prof.hi) / 2
	for _, ring in prof.rings do
		local pts, n = ring.pts, #ring.pts
		for k = 1, if ring.closed then n else n - 1 do
			local p, q = pts[k], pts[k % n + 1]
			if math.abs(q[2] - p[2]) > 1e-6 and y >= math.min(p[2], q[2]) and y <= math.max(p[2], q[2]) then
				local x = p[1] + (q[1] - p[1]) * (y - p[2]) / (q[2] - p[2])
				if side * (x - middle) > 0 and (best == nil or side * x > side * best) then
					best, angle = x, math.atan2(q[2] - p[2], q[1] - p[1])
				end
			end
		end
	end
	return best, angle
end

-- A light at s on the lining's inside at (x, y), slanting `angle` (its face toward the inside: a SurfaceLight on it
-- with Light Objects); size: along the lining, out from it.
local function light(t: any, s: number, x: number, y: number, angle: number, across: number, deep: number)
	local nx, ny = math.sin(angle), -math.cos(angle)
	local into = deep / 2 - 0.02
	local cf = pitchedAt(t, s, x + nx * into, y + ny * into) * CFrame.Angles(0, 0, angle)
	local p = place(t, "Light", cf, Vector3.new(across, deep, 3))
	if S.LightObjects then
		local l: any = Instance.new("SurfaceLight")
		l.Face = Enum.NormalId.Bottom
		l.Brightness = math.max(S.LightBrightness, 0)
		l.Range = math.clamp(S.LightRange, 0, 60)
		l.Angle = 120
		l.Color = toColor(S.LightColor)
		l.Shadows = false
		l.Parent = p
	end
end

-- The lights every Light Spacing from s0 to s1: on the ceiling over each direction's lanes, or on the walls (each side,
-- six tenths of the clearance up, between what's beside the road and the spring line).
local function lights(t: any, prof: any, s0: number, s1: number)
	local where = S.TunnelLights
	if where == "None" then
		return
	end
	local spacing = math.max(S.LightSpacing, 2)
	for _, s in spots(s0, s1, spacing, math.min(spacing / 2, (s1 - s0) / 2)) do
		if where == "Ceiling" then
			for _, x in prof.rows do
				local y, angle = ceilingAt(prof, x)
				if y then
					light(t, s, x, y, angle, 1.2, 0.3)
				end
			end
		else
			for _, side in { -1, 1 } do
				local spring = math.huge
				for _, ring in prof.rings do
					spring = math.min(spring, ring.spring)
				end
				local y = math.clamp(prof.C * 0.6, floorTop(prof, side) + 2.5, math.max(spring - 0.75, floorTop(prof, side) + 2.5))
				local x, angle = wallAt(prof, side, y)
				if x then
					light(t, s, x, y, angle, 0.8, 0.3)
				end
			end
		end
	end
end

-- Jet fans every Fan Spacing (none in a tunnel shorter than that): a pair over each direction's lanes, each hung
-- under the ceiling on two brackets.
local function fans(t: any, prof: any, s0: number, s1: number)
	if not S.JetFans then
		return
	end
	local spacing = math.max(S.FanSpacing, 10)
	for _, s in spots(s0, s1, spacing, spacing / 2) do
		for _, x in prof.rows do
			for _, dx in { -1, 1 } do
				local fx = x + dx * (FAN_DIA / 2 + 0.3)
				local y = ceilingAt(prof, fx)
				if y then
					local cy = y - FAN_DROP - FAN_DIA / 2
					place(t, "Fan", pitchedAt(t, s, fx, cy) * CFrame.Angles(0, math.pi / 2, 0),
						Vector3.new(FAN_LEN, FAN_DIA, FAN_DIA), "Cylinder")
					for _, along in { -FAN_LEN / 2 + 1, FAN_LEN / 2 - 1 } do
						place(t, "Fan", pitchedAt(t, s, fx, cy + FAN_DIA / 2 + FAN_DROP / 2) * CFrame.new(0, 0, along),
							Vector3.new(0.3, FAN_DROP + 0.3, 0.3))
					end
				end
			end
		end
	end
end

-- Railings along raised walkways' road sides (Walkway Railings): a top rail and a middle one on posts.
local function railings(t: any, prof: any, s0: number, s1: number)
	if not S.WalkwayRailings then
		return
	end
	local H = math.max(S.RailingHeight, 0.5)
	for _, side in { 1, -1 } do
		local w = prof.walk[side]
		if w and w.own then
			local x = side * (w.x0 + 0.3)
			sweep(t, s0, s1, {
				{ role = "Railing", x = x, y = w.top + H - 0.1, w = 0.2, h = 0.2 },
				{ role = "Railing", x = x, y = w.top + H * 0.5, w = 0.15, h = 0.15 },
			})
			for _, s in spots(s0, s1, RAIL_SPACING, 0.3) do
				place(t, "Railing", pitchedAt(t, s, x, w.top + (H - 0.1) / 2), Vector3.new(0.25, H - 0.1, 0.25))
			end
		end
	end
end

-- What stands down the middle (Middle Support): a wall, or pillars every Pillar Spacing under a beam, up to the roof
-- (an arch's two vaults spring from it; a rock tunnel's is the rock left between them: no parts).
local function middle(t: any, prof: any, s0: number, s1: number)
	local sp = prof.support
	if not sp or prof.kind == "Rock" then
		return
	end
	-- (what it carries: the roof over it, how far up into that it reaches, how deep a beam under it is)
	local top, into, beam = sp.top, 0.05, 1
	if prof.kind == "Arch" then
		into, beam = prof.T, 1.5
	elseif not top then
		top = ceilingAt(prof, sp.x) or prof.crown
		into = prof.T / 2
	end
	if sp.kind == "Wall" then
		sweep(t, s0, s1, { { role = "Pillar", x = sp.x, y = (top + into - 0.5) / 2, w = sp.w, h = top + into + 0.5 } })
		return
	end
	local wide = if prof.kind == "Arch" then sp.w else sp.w + 0.6
	sweep(t, s0, s1, { { role = "Pillar", x = sp.x, y = top - beam + (beam + into) / 2, w = wide, h = beam + into } })
	local spacing = math.max(S.PillarSpacing, sp.w + 1)
	local h = top - beam + 0.2 + 0.5
	for _, s in spots(s0, s1, spacing, math.min(spacing / 2, (s1 - s0) / 2)) do
		place(t, "Pillar", uprightAt(t, s, sp.x, -0.5 + h / 2), Vector3.new(sp.w, h, sp.w))
	end
end

-- A gallery's open side: columns every Column Spacing from s0 to s1 (one at each end) under a beam along the roof's
-- edge.
local function columns(t: any, prof: any, s0: number, s1: number)
	local cols = prof.columns
	if not cols then
		return
	end
	local o = cols.side
	local Hr = prof.crown
	local x = o * (cols.x0 + cols.x1) / 2
	local w = cols.x1 - cols.x0
	sweep(t, s0, s1, { { role = "Pillar", x = x, y = Hr - 0.6 + 0.025, w = w, h = 1.25 } })
	local h = Hr - 1.2 + 0.2 + prof.foot
	for _, s in spots(s0, s1, math.max(S.ColumnSpacing, w + 1), w / 2) do
		place(t, "Pillar", uprightAt(t, s, x, -prof.foot + h / 2), Vector3.new(w, h, w))
	end
end

-- A wedge in a portal's plane (frame: x across, y up in it; its thickness along the road): its cross-section the
-- right triangle with its square corner at A and legs to P and Q.
local function wedgeIn(t: any, role: string, frame: any, A: { number }, P: { number }, Q: { number }, thick: number)
	local yx, yy = P[1] - A[1], P[2] - A[2]
	local zx, zy = A[1] - Q[1], A[2] - Q[2]
	local hy, hz = math.sqrt(yx * yx + yy * yy), math.sqrt(zx * zx + zy * zy)
	if hy < 0.02 or hz < 0.02 then
		return
	end
	local Y = frame:VectorToWorldSpace(Vector3.new(yx / hy, yy / hy, 0))
	local Z = frame:VectorToWorldSpace(Vector3.new(zx / hz, zy / hz, 0))
	local c = frame * Vector3.new((P[1] + Q[1]) / 2, (P[2] + Q[2]) / 2, 0)
	place(t, role, CFrame.fromMatrix(c, Y:Cross(Z), Y, Z), Vector3.new(thick, hy, hz), "Wedge")
end

-- The highest the inside of poly (closed) reaches over x (its edges that aren't upright), or nil.
local function polyTop(poly: { any }, x: number): number?
	local best: number? = nil
	local n = #poly
	for k = 1, n do
		local p, q = poly[k], poly[k % n + 1]
		local x0, x1 = math.min(p[1], q[1]), math.max(p[1], q[1])
		if x1 - x0 > 1e-6 and x >= x0 - 1e-6 and x <= x1 + 1e-6 then
			local y = p[2] + (q[2] - p[2]) * (math.clamp(x, x0, x1) - p[1]) / (q[1] - p[1])
			if best == nil or y > best then
				best = y
			end
		end
	end
	return best
end

-- The headwall at the portal at s (dirIn: the way into the tunnel along the road): a wall square to the road, Margin
-- past the lining's outside each side and over it, down to the walls' feet, round the opening (the inside, a hair
-- bigger, so its edges hide in the lining); half a stud of it inside the tunnel, the rest out; a coping along its top.
local function headwall(t: any, prof: any, s: number, dirIn: number)
	local x0, x1 = prof.lo - MARGIN, prof.hi + MARGIN
	local top = prof.top + MARGIN
	-- (a tube's: down past its bottom, closed under the road too)
	local c = prof.circle
	local bottom = if c then math.min(-prof.foot, c.y - c.R - prof.T - 0.5) else -prof.foot
	local frame = uprightAt(t, s, 0, 0) * CFrame.new(0, 0, dirIn * (FACADE_T / 2 - 0.5))
	local function block(xa: number, xb: number, ya: number, yb: number, thick: number)
		if xb - xa > 0.02 and yb - ya > 0.02 then
			place(t, "Portal", frame * CFrame.new((xa + xb) / 2, (ya + yb) / 2, 0), Vector3.new(xb - xa, yb - ya, thick))
		end
	end
	local xs = { x0, x1 }
	for _, poly in prof.polys do
		for _, p in poly do
			if p[1] > x0 and p[1] < x1 then
				table.insert(xs, p[1])
			end
		end
	end
	table.sort(xs)
	local GROW = 0.05
	for i = 1, #xs - 1 do
		local xa, xb = xs[i], xs[i + 1]
		if xb - xa > 1e-4 then
			local xm = (xa + xb) / 2
			local open: any = nil
			for _, poly in prof.polys do
				local lo, hi = math.huge, -math.huge
				for _, p in poly do
					lo, hi = math.min(lo, p[1]), math.max(hi, p[1])
				end
				if xm > lo and xm < hi then
					open = poly
				end
			end
			if open then
				local ya, yb = (polyTop(open, xa) or 0) + GROW, (polyTop(open, xb) or 0) + GROW
				local high = math.max(ya, yb)
				block(xa, xb, high, top, FACADE_T)
				if math.abs(ya - yb) > 0.02 then
					local low = if ya < yb then { xa, ya } else { xb, yb }
					local far = if ya < yb then { xb, yb } else { xa, ya }
					wedgeIn(t, "Portal", frame, { low[1], high }, low, far, FACADE_T)
				end
				if c then
					block(xa, xb, bottom, -0.1, FACADE_T)
				end
			else
				block(xa, xb, bottom, top, FACADE_T)
			end
		end
	end
	block(x0 - 0.3, x1 + 0.3, top, top + 0.6, FACADE_T + 0.6)
end

-- A hood's mouth: a frame round the lining's end at sEnd (dirIn: the way into the tunnel), thicker than the lining and
-- a hair past its end (its inside hidden in it).
local function hoodFrame(t: any, prof: any, sEnd: number, dirIn: number)
	local list = {}
	liningStrips(prof, list, prof.T + 0.7, 0.1, "Portal", "Portal")
	local a, b = sEnd - 0.05, sEnd + 1.2
	if dirIn < 0 then
		a, b = sEnd - 1.2, sEnd + 0.05
	end
	sweep(t, a, b, list)
end

-- A bevelled portal: each piece of the lining run on out of the hill from the portal at s (dirIn: the way in), the lower
-- the further (Portal Length at the floor, none at the top): a block as far as its upper end reaches, then a wedge out to
-- where its lower end does, so the mouth is cut on one slant.
local function bevel(t: any, prof: any, lining: { any }, s: number, dirIn: number, len: number)
	if len <= 0.05 then
		return
	end
	local top = math.max(prof.top, 1)
	for _, st in lining do
		local c, sn = math.cos(st.angle), math.sin(st.angle)
		-- (along it toward its higher end, and how far out each end reaches)
		local ex, ey = c, sn
		if sn < 0 then
			ex, ey = -c, -sn
		end
		local low = len * math.clamp(1 - (st.y - ey * st.w / 2) / top, 0, 1)
		local high = len * math.clamp(1 - (st.y + ey * st.w / 2) / top, 0, 1)
		if high > 0.05 then
			if dirIn > 0 then
				sweep(t, s - high, s, { st })
			else
				sweep(t, s, s + high, { st })
			end
		end
		local extra = low - high
		if extra > 0.05 then
			local cf = pitchedAt(t, s - dirIn * (high + extra / 2), st.x, st.y)
			local Y = cf:VectorToWorldSpace(Vector3.new(ex, ey, 0))
			local Z = cf:VectorToWorldSpace(Vector3.new(0, 0, -dirIn))
			place(t, st.role, CFrame.fromMatrix(cf.Position, Y:Cross(Z), Y, Z), Vector3.new(st.h, st.w, extra), "Wedge", st.look)
		end
	end
end

-- The custom tunnel template's (Use Selected As Custom Tunnel, see Templates) bounds in its own frame (its pivot on the
-- road's surface at its middle, facing along the road, as a road template's): how far its parts reach across and up,
-- those it leaves out (RoadMode = Ignore, on them or what holds them) aside.
local function customBounds(tpl: any, frame0: any): (number, number, number)
	local lo, hi, top = math.huge, -math.huge, 0
	local function ignored(d: any): boolean
		while d and d ~= tpl.Parent do
			if d:GetAttribute("RoadMode") == "Ignore" then
				return true
			end
			d = d.Parent
		end
		return false
	end
	local parts = if tpl:IsA("BasePart") then { tpl } else {}
	for _, d in tpl:GetDescendants() do
		if d:IsA("BasePart") and not ignored(d) then
			table.insert(parts, d)
		end
	end
	for _, p in parts do
		local h = p.Size / 2
		for _, x in { -1, 1 } do
			for _, y in { -1, 1 } do
				for _, z in { -1, 1 } do
					local q = frame0:PointToObjectSpace(p.CFrame:PointToWorldSpace(Vector3.new(x * h.X, y * h.Y, z * h.Z)))
					lo, hi, top = math.min(lo, q.X), math.max(hi, q.X), math.max(top, q.Y)
				end
			end
		end
	end
	if lo > hi then
		return -1, 1, 1
	end
	return lo, hi, top
end

-- The custom tunnel template, its frame (mirrored, building mirrored: see Mirror) and its parts by name.
local function customTemplate(): (any, any)
	local tpl: any = getTemplate("Tunnel")
	if not tpl then
		error("Tunnel Type is Custom, but no custom tunnel is set: select a tunnel template model, then press 'Use "
			.. "Selected As Custom Tunnel' (Tunnels page).", 0)
	end
	-- (as its Section runs, if its pivot doesn't look that way)
	local swept = if tpl:IsA("BasePart") then nil else tpl:FindFirstChild("Section")
	local frame0 = if swept or tpl:IsA("BasePart") or not tpl:FindFirstChild("Portal") then wayOf(tpl, swept, true) else tpl:GetPivot()
	if Mirror.active then
		local name = tpl:GetFullName()
		tpl = Mirror.across(tpl, frame0)
		if not tpl then
			error("'" .. name .. "' has Archivable turned off.", 0)
		end
	end
	return tpl, frame0
end

-- One of a custom tunnel's parts (a child of its template, pivot frame0) placed at s as it sits in the template
-- (turned: round the other way). Parts with RoadMode = Ignore are left out.
local function placeCustom(t: any, child: any, frame0: any, s: number, turned: boolean)
	local site = uprightAt(t, s, 0, 0) * (if turned then CFrame.Angles(0, math.pi, 0) else CFrame.identity)
	local c: any, pivot: any
	if child:IsA("BasePart") or child:IsA("Model") then
		c = child:Clone()
		if c then
			Templates.plain(c)
		end
		pivot = if child:IsA("BasePart") then child.CFrame else child:GetPivot()
	else
		c = Instance.new("Model")
		for _, ch in child:GetChildren() do
			local copy = ch:Clone()
			if copy then
				copy.Parent = c
			end
		end
		c.WorldPivot = frame0
		pivot = frame0
	end
	if not c then
		error("'" .. child:GetFullName() .. "' has Archivable turned off.", 0)
	end
	local rel = frame0:Inverse() * pivot
	if c:IsA("BasePart") then
		c.CFrame = site * rel
	else
		c:PivotTo(site * rel)
		for _, d in c:GetDescendants() do
			if d:GetAttribute("RoadMode") == "Ignore" then
				d:Destroy()
			end
		end
	end
	local n = if c:IsA("BasePart") then 1 else 0
	for _, d in c:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			n += 1
		end
	end
	c.Parent = t.parent
	t.made += n
end

-- Custom: the tunnel template (Use Selected As Custom Tunnel). Its Section (a Model, Folder or part) is swept along the
-- tunnel like a custom barrier (parts as long as it stretched along each straight run, shorter ones and Models that only
-- stand there repeated every its length or RoadSpacing: see TemplateAnalysis); its Portal stands at each end (end0 / end1: where that end has
-- one; turned round at the far end). A template with neither is all Section.
local function customTunnel(t: any, s0: number, s1: number, end0: boolean, end1: boolean)
	local tpl, frame0 = customTemplate()
	local function named(name: string): any
		return if tpl:IsA("BasePart") then nil else tpl:FindFirstChild(name)
	end
	local section, portal = named("Section"), named("Portal")
	if not (section or portal) then
		section = tpl
	end
	if section then
		local model: any
		if section == tpl and not tpl:IsA("BasePart") then
			model = tpl:Clone()
			if model then
				model.PrimaryPart = nil
			end
		else
			model = Instance.new("Model")
			for _, ch in (if section:IsA("BasePart") then { section } else section:GetChildren()) do
				local copy = ch:Clone()
				if copy then
					copy.Parent = model
				end
			end
		end
		if not model then
			error("'" .. tpl:GetFullName() .. "' has Archivable turned off.", 0)
		end
		model.WorldPivot = frame0
		local tp = analyzeTemplate(model, "Z", { rows = true })
		local lo, hi = math.huge, -math.huge
		for _, list in { tp.strips, tp.repeats } do
			for _, u in list do
				lo, hi = math.min(lo, u.lo), math.max(hi, u.hi)
			end
		end
		if lo <= hi then
			local line = lineOf(t, s0, s1)
			t.made += emitBarrier(t.parent, {
				strips = tp.strips, repeats = tp.repeats, lo = lo, hi = hi, width = hi - lo, length = tp.length, pullBack = 0,
				fixed = true,
			}, line, table.create(#line, 0), false, false)
		end
	end
	if portal then
		if end0 then
			placeCustom(t, portal, frame0, s0, false)
		end
		if end1 then
			placeCustom(t, portal, frame0, s1, true)
		end
	end
end

-- One piece of tunnel, s0 to s1 along the road, its ends e0 / e1 ("end": a portal; "joined": round a loop to its own
-- start, or on into the tunnel of the road joined there, none). Hood and Bevelled portals run the lining (and the floor inside) Portal
-- Length further out.
local function buildPiece(t: any, prof: any, s0: number, s1: number, e0: string, e1: string)
	if prof.kind == "Custom" then
		customTunnel(t, s0, s1, e0 ~= "joined", e1 ~= "joined")
		return
	end
	local style = S.PortalStyle
	local len = if style == "Hood" or style == "Bevelled" then math.max(S.PortalLength, 0) else 0
	local ext0 = if e0 ~= "joined" then len else 0
	local ext1 = if e1 ~= "joined" then len else 0
	if not t.hp.closed then
		ext0 = math.clamp(ext0, 0, s0)
		ext1 = math.clamp(ext1, 0, t.hp.total - s1)
	end
	local a, b = s0 - ext0, s1 + ext1
	local lining = {}
	liningStrips(prof, lining)
	if style == "Bevelled" then
		sweep(t, s0, s1, lining)
		bevel(t, prof, lining, s0, 1, ext0)
		bevel(t, prof, lining, s1, -1, ext1)
	else
		sweep(t, a, b, lining)
	end
	local inside = {}
	floorStrips(prof, inside)
	tileStrips(prof, inside)
	sweep(t, a, b, inside)
	railings(t, prof, a, b)
	middle(t, prof, s0, s1)
	columns(t, prof, a, b)
	lights(t, prof, s0, s1)
	fans(t, prof, s0, s1)
	for _, e in { { s0, 1, e0, a }, { s1, -1, e1, b } } do
		if e[3] ~= "joined" then
			if style == "Headwall" then
				headwall(t, prof, e[1], e[2])
			elseif style == "Hood" and prof.lined then
				hoodFrame(t, prof, e[4], e[2])
			end
		end
	end
end

--------------------------------------------------------------------------------
-- What's over the road, and in its way
--------------------------------------------------------------------------------

-- The terrain at q (in the world): its occupancy (0 to 1) and material there, read 32 studs (8 cells) a side at a time (with t.bare
-- as it'd be without the road's own cuttings, banks and tunnels: a cell at a time).
local function voxelAt(t: any, q: any): (number, any)
	local terrain = t.terrain
	if not terrain then
		return 0, nil
	end
	if t.bare then
		local ix, iy, iz = math.floor(q.X / 4), math.floor(q.Y / 4), math.floor(q.Z / 4)
		local key = ix .. "," .. iy .. "," .. iz
		local cell = t.voxels[key]
		if not cell then
			local material, full = GroundBook.cellWithout(t.bare, ix, iy, iz)
			cell = { full or 0, material }
			t.voxels[key] = cell
		end
		return cell[1], cell[2]
	end
	local cx, cy, cz = math.floor(q.X / 32), math.floor(q.Y / 32), math.floor(q.Z / 32)
	local key = cx .. "," .. cy .. "," .. cz
	local chunk = t.voxels[key]
	if chunk == nil then
		local lo = Vector3.new(cx * 32, cy * 32, cz * 32)
		local ok, mats, occs = pcall(terrain.ReadVoxels, terrain, Region3.new(lo, lo + Vector3.new(32, 32, 32)), 4)
		chunk = if ok and mats and occs then { mats = mats, occs = occs } else false
		t.voxels[key] = chunk
	end
	if not chunk then
		return 0, nil
	end
	local ix = math.clamp(math.floor((q.X - cx * 32) / 4) + 1, 1, 8)
	local iy = math.clamp(math.floor((q.Y - cy * 32) / 4) + 1, 1, 8)
	local iz = math.clamp(math.floor((q.Z - cz * 32) / 4) + 1, 1, 8)
	return chunk.occs[ix][iy][iz], chunk.mats[ix][iy][iz]
end

-- Whether part p is one a tunnel heeds: one that shows (not wholly clear), no character's.
local function heeded(t: any, p: any): boolean
	local ok = t.partOk[p]
	if ok == nil then
		ok = p:IsA("BasePart") and not p:IsA("Terrain") and p.Transparency < 0.99
		if ok then
			local m = p:FindFirstAncestorOfClass("Model")
			while m do
				if m:FindFirstChildOfClass("Humanoid") then
					ok = false
					break
				end
				m = m:FindFirstAncestorOfClass("Model")
			end
		end
		t.partOk[p] = ok
	end
	return ok
end

-- Whether world point q lies inside part p: by its shape (a block, wedge, cylinder or ball), else (a mesh, a union) by
-- two rays: one down onto it from over it hits it, one up from q doesn't (a ray never hits what it starts inside).
local function insidePart(t: any, p: any, q: any): boolean
	local cf, size = p.CFrame, p.Size
	local l = cf:PointToObjectSpace(q)
	local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
	if math.abs(l.X) > hx or math.abs(l.Y) > hy or math.abs(l.Z) > hz then
		return false
	end
	if p:IsA("WedgePart") then
		return l.Y * hz - l.Z * hy <= 0
	elseif p:IsA("TrussPart") then
		return true
	elseif p:IsA("Part") then
		local shape = p.Shape
		if shape == Enum.PartType.Block then
			return true
		elseif shape == Enum.PartType.Ball then
			return l.Magnitude <= math.min(hx, hy, hz)
		elseif shape == Enum.PartType.Cylinder then
			local r = math.min(hy, hz)
			return l.Y * l.Y + l.Z * l.Z <= r * r
		elseif shape == Enum.PartType.Wedge then
			return l.Y * hz - l.Z * hy <= 0
		end
	end
	local params = t.params[p]
	if not params then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { p }
		t.params[p] = params
	end
	local top = cf.Position.Y + math.abs(cf.XVector.Y) * hx + math.abs(cf.YVector.Y) * hy + math.abs(cf.ZVector.Y) * hz + 1
	if not workspace:Raycast(Vector3.new(q.X, top, q.Z), Vector3.new(0, q.Y - top, 0), params) then
		return false
	end
	return workspace:Raycast(q, Vector3.new(0, top - q.Y, 0), params) == nil
end

-- The parts a tunnel heeds in box cf (as this build sees it: mirrored into the world, building mirrored), size size.
local function partsIn(t: any, cf: any, size: any): { any }
	if Mirror.active then
		cf = Mirror.cframe(cf)
	end
	local list = {}
	for _, p in workspace:GetPartBoundsInBox(cf, size, t.overlap) do
		if heeded(t, p) then
			table.insert(list, p)
		end
	end
	return list
end

-- The parts near s along the road: in the box round the clearance and the cover over it there.
local function partsAt(t: any, s: number): { any }
	local prof = t.prof
	local lo, hi = math.min(prof.lo, -prof.edge[-1]) - 1, math.max(prof.hi, prof.edge[1]) + 1
	local top = prof.cover[1][2] + 1
	return partsIn(t, pitchedAt(t, s, (lo + hi) / 2, top / 2), Vector3.new(hi - lo, top + 1, STEP + 2))
end

-- Whether something solid lies at q (as this build sees it): the terrain (water too, with water), where Detect looks
-- for it; or one of parts.
local function solidAt(t: any, q: any, parts: { any }, water: boolean): boolean
	if Mirror.active then
		q = Mirror.point(q)
	end
	if t.lookTerrain then
		-- (the cells whose middles are next under and over it: see GroundCells.occupancy for how far what's in them reaches)
		local middle = 4 * math.floor((q.Y - 2) / 4) + 2
		local function reach(y: number): number
			local occ, mat = voxelAt(t, Vector3.new(q.X, y, q.Z))
			return if mat ~= nil and mat ~= Enum.Material.Air and (water or mat ~= Enum.Material.Water) then GroundCells.surface(occ) else 0
		end
		local under, over = reach(middle), reach(middle + 4)
		if (under > 0 and over > 0) or q.Y - middle < under or middle + 4 - q.Y < over then
			return true
		end
	end
	for _, p in parts do
		if insidePart(t, p, q) then
			return true
		end
	end
	return false
end

-- What lies at s along the road: whether it's covered (something solid over the tunnel's roof, Min Cover up, at two
-- of the three places looked: see profileOf), whether something stands in its way (in the clearance over it and what's
-- beside it, the terrain's water aside), and which side more of that stands on (+: right).
local function lookAt(t: any, s: number): (boolean, boolean, number)
	local parts = if t.lookParts then partsAt(t, s) else {}
	local covered = 0
	for _, pr in t.prof.cover do
		if solidAt(t, pitchedAt(t, s, pr[1], pr[2]).Position, parts, true) then
			covered += 1
		end
	end
	local blocked, lean = false, 0
	for _, pr in t.prof.envelope do
		if solidAt(t, pitchedAt(t, s, pr[1], pr[2]).Position, parts, false) then
			blocked = true
			lean += if pr[1] > 0.5 then 1 elseif pr[1] < -0.5 then -1 else 0
		end
	end
	return covered >= 2, blocked, lean
end

-- Runs of indices (1..count) where flag[i] holds, a single miss between two bridged: { first, last }.
local function runsWhere(flag: { boolean }, count: number): { any }
	local runs = {}
	local i = 1
	while i <= count do
		if flag[i] then
			local j = i
			while j < count and (flag[j + 1] or (j + 2 <= count and flag[j + 2])) do
				j += 1
			end
			table.insert(runs, { i, j })
			i = j + 1
		else
			i += 1
		end
	end
	return runs
end

-- Where a tunnel goes along the road (Auto Tunnels): sampled every STEP studs (see lookAt), its covered stretches
-- (gaps of a sample bridged), their portals found to within half a stud: { s0, s1, e0, e1 } (e: "end", a portal;
-- "joined", round a loop to its own start). Also each sample's s, whether it's covered or blocked (cleared, where no
-- tunnel runs: see cutsOf), and which side more stands in the way on, along the covered stretches.
local function detect(t: any): ({ any }, { any }, number)
	local hp = t.hp
	local total, closed = hp.total, hp.closed
	local n = math.max(1, math.ceil(total / STEP))
	local count = if closed then n else n + 1
	local samples: { any } = table.create(count)
	local covered: { boolean } = table.create(count, false)
	for k = 1, count do
		breathe()
		local s = total * (k - 1) / n
		local c, b, l = lookAt(t, s)
		samples[k] = { s = s, covered = c, blocked = b, lean = l }
		covered[k] = c
	end
	local base: { any } = {}
	local lean = 0
	-- (the portal between s (covered) and s past it, `out` studs on: found by halving that)
	local function portal(s: number, out: number): number
		local inside, outside = s, s + out
		for _ = 1, 3 do
			local mid = (inside + outside) / 2
			if (lookAt(t, mid)) then
				inside = mid
			else
				outside = mid
			end
		end
		return inside
	end
	local all = true
	for k = 1, count do
		all = all and covered[k]
	end
	if closed and all then
		local best, s0 = -1, 0
		for i, sg in hp.segs do
			if sg.len > best then
				best, s0 = sg.len, hp.cum[i] + sg.len / 2
			end
		end
		table.insert(base, { s0, s0 + total, "joined", "joined" })
	else
		-- (round a loop, from a sample uncovered round to it again)
		local k0 = 0
		if closed then
			for k = 1, count do
				if not covered[k] then
					k0 = k - 1
					break
				end
			end
		end
		local flags = table.create(count, false)
		for j = 1, count do
			flags[j] = covered[(k0 + j - 1) % count + 1]
		end
		for _, r in runsWhere(flags, count) do
			local a = total * (k0 + r[1] - 1) / n
			local c = total * (k0 + r[2] - 1) / n
			local first = not closed and r[1] == 1
			local last = not closed and r[2] == count
			a = if first then 0 else portal(a, -total / n)
			c = if last then total else portal(c, total / n)
			if c - a >= math.max(S.TunnelMinLength, 8) then
				table.insert(base, { a, c, "end", "end" })
				for j = r[1], r[2] do
					lean += samples[(k0 + j - 1) % count + 1].lean
				end
			end
		end
	end
	return base, samples, lean
end

-- The stretches along the road where it runs through a cut: where something stands in its way, or over it, with no
-- tunnel (each sample's half way to the next either side), as { s0, s1 }.
local function cutsOf(t: any, samples: { any }, pieces: { any }): { any }
	local hp = t.hp
	local total, closed = hp.total, hp.closed
	local function inTunnel(s: number): boolean
		for _, pc in pieces do
			for _, lap in if closed then { -1, 0, 1 } else { 0 } do
				local x = s + lap * total
				if x >= pc[1] - 0.5 and x <= pc[2] + 0.5 then
					return true
				end
			end
		end
		return false
	end
	local flags = table.create(#samples, false)
	for k, sm in samples do
		flags[k] = (sm.blocked or sm.covered) and not inTunnel(sm.s)
	end
	local out = {}
	for _, r in runsWhere(flags, #samples) do
		local a, c = samples[r[1]].s - STEP / 2, samples[r[2]].s + STEP / 2
		if not closed then
			a, c = math.max(a, 0), math.min(c, total)
		end
		-- (up to a tunnel's portal, not into it; one ending a step or less short of one run on to it: its samples stop
		-- short of the portal, and nothing may be left standing in front of it)
		for _, pc in pieces do
			if pc[2] <= a + 1e-6 or pc[1] >= c - 1e-6 then
				if pc[1] >= c - 1e-6 and pc[1] - c <= STEP + 1 then
					c = pc[1]
				elseif pc[2] <= a + 1e-6 and a - pc[2] <= STEP + 1 then
					a = pc[2]
				end
				continue
			end
			if pc[1] > a then
				c = math.min(c, pc[1])
			else
				a = math.max(a, pc[2])
			end
		end
		if c - a > 0.5 then
			table.insert(out, { a, c })
		end
	end
	-- (where a part's foot still lies across the road past a cut's end or in front of a portal - the samples look from 2
	-- studs up, and a hill's slope made of wedges runs on lower - the cut goes on half a stud at a time till the road is
	-- clear, up to three samples' worth: see profileOf's low probes)
	local function lowAt(s: number): boolean
		if not t.lookParts or (not closed and (s < 0 or s > total)) then
			return false
		end
		local parts = partsAt(t, s)
		for _, pr in (if #parts > 0 then t.prof.low else {}) do
			local q = pitchedAt(t, s, pr[1], pr[2]).Position
			if Mirror.active then
				q = Mirror.point(q)
			end
			for _, p in parts do
				if insidePart(t, p, q) then
					return true
				end
			end
		end
		return false
	end
	local function onward(s: number, dir: number): number
		local x = s
		while math.abs(x - s) < 3 * STEP and lowAt(x + dir * 0.5) do
			x += dir * 0.5
		end
		return if x ~= s then x + dir * 0.5 else s
	end
	local function atPortal(s: number): boolean
		for _, pc in pieces do
			if math.abs(s - pc[1]) < 1e-3 or math.abs(s - pc[2]) < 1e-3 then
				return true
			end
		end
		return false
	end
	for _, r in out do
		if not atPortal(r[1]) then
			r[1] = onward(r[1], -1)
		end
		if not atPortal(r[2]) then
			r[2] = onward(r[2], 1)
		end
	end
	for _, pc in pieces do
		for _, e in { { pc[1], -1, pc[3] }, { pc[2], 1, pc[4] } } do
			local s, dir = e[1], e[2]
			local taken = false
			for _, r in out do
				if math.abs(r[1] - s) < 1e-3 or math.abs(r[2] - s) < 1e-3 then
					taken = true
				end
			end
			if e[3] == "end" and not taken then
				local reach = onward(s, dir)
				if math.abs(reach - s) > 1e-6 then
					table.insert(out, if dir < 0 then { reach, s } else { s, reach })
				end
			end
		end
	end
	if not closed then
		for _, r in out do
			r[1], r[2] = math.max(r[1], 0), math.min(r[2], total)
		end
	end
	return out
end

-- Pieces of tunnel { s0, s1, e0, e1 } cut where the road meets another (a tunnel never runs through an intersection:
-- only along the road's own stretches between them, see Stretches.roadStretches) and where something opens beside it
-- (round an intersection's curb returns, where a ramp leaves or joins: see Bridges' spansOf); those under `least` long
-- left out.
local function piecesOf(t: any, base: { any }, opts: any, joins: any, least: number): { any }
	local hp = t.hp
	local total, closed = hp.total, hp.closed
	local cuts: { any } = {}
	for _, ap in (joins and joins.cuts) or {} do
		if type(ap.cut) == "number" and (ap.dirIn == 1 or ap.dirIn == -1) then
			table.insert(cuts, ap)
		end
	end
	local pieces: { any } = {}
	if #cuts == 0 then
		pieces = base
	elseif closed and #base == 1 and base[1][3] == "joined" then
		for _, st in roadStretches({ hp = hp }, cuts) do
			table.insert(pieces, { st.s0, st.s1, "end", "end" })
		end
	else
		local stretches = roadStretches({ hp = hp }, cuts)
		for _, sp in base do
			for _, st in stretches do
				for _, k in if closed then { -1, 0, 1, 2 } else { 0 } do
					local a, c = math.max(sp[1], st.s0 + k * total), math.min(sp[2], st.s1 + k * total)
					if c - a > 1e-6 then
						table.insert(pieces, { a, c, if a == sp[1] then sp[3] else "end", if c == sp[2] then sp[4] else "end" })
					end
				end
			end
		end
	end
	-- (where something opens beside the road: round a loop, a lap either way and two on too, as the pieces reach; kept
	-- clear by a hood's or bevel's run-out too, as it runs Portal Length on past a portal there, see buildPiece)
	local runOut = if S.PortalStyle == "Hood" or S.PortalStyle == "Bevelled" then math.max(S.PortalLength, 0) else 0
	local zones: { any } = {}
	local function zone(a: number, c: number)
		a, c = a - runOut, c + runOut
		if closed and total > 0 then
			local lap = math.floor(a / total) * total
			for _, k in { -1, 0, 1, 2 } do
				table.insert(zones, { a - lap + k * total, c - lap + k * total })
			end
		else
			table.insert(zones, { a, c })
		end
	end
	for _, ap in cuts do
		local reach = 0
		for _, c in ap.corners or {} do
			reach = math.max(reach, (tonumber(c.t) or 0) + (tonumber(c.back) or 0))
		end
		if ap.dirIn > 0 then
			zone(ap.cut - reach - 6, ap.cut)
		else
			zone(ap.cut, ap.cut + reach + 6)
		end
	end
	for _, ap in (joins and joins.mouths) or {} do
		if type(ap.sJ) == "number" then
			local sinA = math.max(tonumber(ap.sinA) or 1, 0.4)
			local reach = (if ap.minor and tonumber(ap.minor.W) then ap.minor.W else S.Width) / 2 / sinA
			-- (out to where its curb returns meet the road's edge, as Bridges' spansOf)
			if ap.e and ap.along then
				for _, c in ap.corners or {} do
					if c.tJ then
						reach = math.max(reach, math.abs((c.tJ - ap.e):Dot(ap.along)))
					end
				end
			end
			local m = ap.sJ + ((ap.major and tonumber(ap.major.off)) or 0)
			zone(m - reach - 6, m + reach + 6)
		end
	end
	for _, key in { "barrierGaps", "sidewalkGaps", "shoulderGaps", "platformGaps" } do
		for _, side in { 1, -1 } do
			for _, r in (opts and opts[key] and opts[key][side]) or {} do
				if type(r[1]) == "number" and type(r[2]) == "number" then
					zone(math.min(r[1], r[2]) - 6, math.max(r[1], r[2]) + 6)
				end
			end
		end
	end
	table.sort(zones, function(x: any, y: any): boolean
		return x[1] < y[1]
	end)
	local out: { any } = {}
	for _, pc in pieces do
		local a, e0 = pc[1], pc[3]
		for _, z in zones do
			if z[2] > a and z[1] < pc[2] then
				if z[1] - a >= least then
					table.insert(out, { a, z[1], e0, "end" })
				end
				a, e0 = math.max(a, z[2]), "end"
			end
		end
		if pc[2] - a >= least then
			table.insert(out, { a, pc[2], e0, pc[4] })
		end
	end
	table.sort(out, function(x: any, y: any): boolean
		return x[1] < y[1]
	end)
	return out
end

--------------------------------------------------------------------------------
-- Clearing the way
--------------------------------------------------------------------------------

-- Signed distance from (x, y) to polygon poly (closed), negative inside.
local function polyDistance(poly: { any }, x: number, y: number): number
	local best, inside = math.huge, false
	local n = #poly
	local j = n
	for i = 1, n do
		local ax, ay, bx, by = poly[j][1], poly[j][2], poly[i][1], poly[i][2]
		local ex, ey = bx - ax, by - ay
		local wx, wy = x - ax, y - ay
		local l2 = ex * ex + ey * ey
		local u = if l2 > 1e-12 then math.clamp((wx * ex + wy * ey) / l2, 0, 1) else 0
		local dx, dy = wx - ex * u, wy - ey * u
		best = math.min(best, dx * dx + dy * dy)
		if (ay > y) ~= (by > y) and x < ax + (y - ay) * ex / ey then
			inside = not inside
		end
		j = i
	end
	local d = math.sqrt(best)
	return if inside then -d else d
end

-- What's cleared out of a tunnel (with its cross-section prof): a signed distance (negative inside) from x across and
-- y up from the road's surface at s along it to its inside grown by the lining and PAD (a rock tunnel's by ROCK_PAD),
-- never under the road; how far that reaches across and up; and how far in from it its inside lies.
local function tunnelShape(prof: any): (any, number, number, number, number)
	local grow = if prof.lined then prof.T + PAD elseif prof.kind == "Custom" then PAD else ROCK_PAD
	local polys = prof.polys
	-- (twin vaults: the middle support's place between them too, but where a rock tunnel's rock stands: all along a
	-- wall, at each pillar)
	local sp = prof.support
	local rect: { any }? = nil
	local pillars: { any }? = nil
	if sp and #polys > 1 and not (prof.kind == "Rock" and sp.kind == "Wall") then
		local x0, x1, top = sp.x - sp.w / 2, sp.x + sp.w / 2, (sp.top or prof.crown)
		rect = { { x0, 0 }, { x0, top }, { x1, top }, { x1, 0 } }
		if prof.kind == "Rock" then
			pillars = prof.pillarSpots
		end
	end
	local sdf = function(x: number, y: number, s: number, floor: number?): number
		local d = math.huge
		for _, poly in polys do
			d = math.min(d, polyDistance(poly, x, y))
		end
		if rect then
			local solid = false
			for _, at in pillars or {} do
				if math.abs(s - at) <= sp.w / 2 then
					solid = true
					break
				end
			end
			if not solid then
				d = math.min(d, polyDistance(rect :: { any }, x, y))
			end
		end
		return math.max(d - grow, -(floor or 0.5) - prof.sunk - y)
	end
	return sdf, prof.lo - grow, prof.hi + grow, prof.top + grow + 1, grow
end

-- What's cleared out of a cut (no tunnel): from the road's surface up to past where the cover over a tunnel would be,
-- as wide as a tunnel's outside at the bottom (a portal fits it), its sides sloping out one to one from 2 studs up.
-- Also its middle across and half its width at the bottom (see cutSlices). slope (optional): how many studs out its sides go for one up, as
-- the road's own cuttings do (Ground Under Roads: see GroundShape); its floor a hair higher then than theirs, so where the ground's been
-- cut for the road already, that's how it stays.
local function cutShape(prof: any, slope: number?): (any, number, number, number, number, number)
	local mid = (prof.lo + prof.hi) / 2
	local half = (prof.hi - prof.lo) / 2 + PAD
	local top = prof.cover[1][2] + 4
	if slope then
		local lean = math.sqrt(1 + slope * slope)
		return function(x: number, y: number, _s: number): number
			local out = math.abs(x - mid) - half
			return math.max(math.min(out, (out - (y - 2) * slope) / lean), -0.3 - prof.sunk - y, y - top)
		end, mid - half - top * slope, mid + half + top * slope, top, mid, half
	end
	local sdf = function(x: number, y: number, _s: number): number
		return math.max(math.abs(x - mid) - (half + math.max(y - 2, 0)), -0.5 - prof.sunk - y, y - top)
	end
	return sdf, mid - half - top, mid + half + top, top, mid, half
end

-- The runs of the road's centerline from s0 to s1, as the clearing works through them: each { a, b (its ends), f (its
-- heading in plan), r (its right), grade (rise per stud along f), stretch (studs along the road per stud along f),
-- s0 (how far along the road a lies), n0, n1 (its slice starts and ends on these planes through a and b: the bisectors
-- with the runs either side, square at s0 and s1), k0, k1 (how a banked road leans at a and b: studs up per stud to its
-- right) }, in the world (mirrored back into it, building mirrored).
local function runsOf(t: any, s0: number, s1: number): { any }
	local function leanOf(s: number): number
		local _, sg, _, along = t.hp.point(s)
		return if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * along / math.max(sg.len, 1e-9) else 0
	end
	local line = lineOf(t, s0, s1)
	local runs = {}
	local along = s0
	for i = 1, #line - 1 do
		local a, b = line[i], line[i + 1]
		local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local len = flat.Magnitude
		local len3 = (b - a).Magnitude
		if len > 1e-4 then
			local f = flat / len
			table.insert(runs, {
				a = a, b = b, f = f, r = f:Cross(Vector3.yAxis), grade = (b.Y - a.Y) / len, stretch = len3 / len, s0 = along,
				len = len, k0 = leanOf(along), k1 = leanOf(along + len3),
			})
		end
		along += len3
	end
	for i, run in runs do
		local prev, nxt = runs[i - 1], runs[i + 1]
		local n0 = if prev then prev.f + run.f else run.f
		local n1 = if nxt then run.f + nxt.f else run.f
		run.n0 = if n0.Magnitude > 1e-3 then n0.Unit else run.f
		run.n1 = if n1.Magnitude > 1e-3 then n1.Unit else run.f
	end
	if Mirror.active then
		for _, run in runs do
			for _, k in { "a", "b", "f", "r", "n0", "n1" } do
				run[k] = Mirror.point(run[k])
			end
		end
	end
	return runs
end

-- Where the cross-section's inside (sdf < 0, see tunnelShape) reaches up over x: the highest y found from y0 down to 0
-- in steps of half a stud, or nil.
local function heightOver(sdf: any, x: number, top: number, s: number): number?
	local y = top
	while y >= -0.25 do
		if sdf(x, y, s) < 0 then
			return y
		end
		y -= 0.5
	end
	return nil
end

-- A run's slice in build terms (mirrored back, building mirrored), for blocks cut out of parts: where it starts (run on
-- `reach` back past the bisector at a joint), its direction along, right across and up (square to both), and how long
-- it is (run on as far past the bisector at its other end); nil for a run too short.
local function sliceFrame(run: any, reach: number): (any, any, any, any, number)
	local function plainAway(v: any): any
		return if Mirror.active then Mirror.point(v) else v
	end
	local a, b = plainAway(run.a), plainAway(run.b)
	local d = b - a
	if d.Magnitude < 1e-3 then
		return nil, nil, nil, nil, 0
	end
	d = d.Unit
	local r = Vector3.new(d.X, 0, d.Z)
	r = (if r.Magnitude > 1e-6 then r.Unit else Vector3.new(0, 0, -1)):Cross(Vector3.yAxis)
	local up = r:Cross(d).Unit
	-- (leaning with a banked road, as it does half way)
	local lean = (run.k0 + run.k1) / 2
	if lean ~= 0 then
		up = Vector3.new(r.X, lean, r.Z):Cross(d).Unit
		r = d:Cross(up)
	end
	local first, last = run.n0 == run.f, run.n1 == run.f
	local e0, e1 = if first then 0 else reach, if last then 0 else reach
	return a - d * e0, d, r, up, (b - a).Magnitude + e0 + e1
end

-- Blocks filling what's cleared out of a run's slice (sdf, reaching lo..hi across, up to top): upright slices across
-- it, each as tall as the shape over it (and a quarter stud), run on past the bisectors at its joints; as { cf, size },
-- in the world. For cutting it out of a part (see Tunnels.prepare).
local function slicesOf(sdf: any, lo: number, hi: number, top: number, run: any, sunk: number): { any }
	local out = {}
	local n = math.clamp(math.ceil((hi - lo) / 4), 2, 10)
	local base, d, r, up, len = sliceFrame(run, math.max(math.abs(lo), math.abs(hi)))
	if not base then
		return out
	end
	for k = 0, n - 1 do
		-- (each a little into the next: no hair of the part left between them)
		local xa, xb = lo + (hi - lo) * k / n - 0.05, lo + (hi - lo) * (k + 1) / n + 0.05
		local h = -math.huge
		for _, x in { xa, (xa + xb) / 2, xb } do
			h = math.max(h, heightOver(sdf, x, top, run.s0) or -math.huge)
		end
		if h > -0.25 then
			-- (from the road's surface up: what it lies on stays whole under it)
			local y0, y1 = -0.05 - sunk, h + 0.75
			local cf = CFrame.fromMatrix(base + d * (len / 2) + r * ((xa + xb) / 2) + up * ((y0 + y1) / 2), r, up, -d)
			table.insert(out, { cf = if Mirror.active then Mirror.cframe(cf) else cf, size = Vector3.new(xb - xa, y1 - y0, len) })
		end
	end
	return out
end

-- What's cleared out of a run's slice of a cut (see cutShape: mid, half, top), as blocks to cut out of a part: a block
-- over the bottom (from the road's surface up), and a wedge each side for its slope (from 2 studs up, sloping out one
-- to one), so the part keeps its shape under the slopes; { cf, size, wedge }, in the world.
local function cutSlices(mid: number, half: number, top: number, lo: number, hi: number, run: any, sunk: number): { any }
	local out = {}
	local base, d, r, up, len = sliceFrame(run, math.max(math.abs(lo), math.abs(hi)))
	if not base then
		return out
	end
	local along = base + d * (len / 2)
	local function add(cf: any, size: any, wedge: boolean)
		table.insert(out, { cf = if Mirror.active then Mirror.cframe(cf) else cf, size = size, wedge = wedge })
	end
	-- (from as far down as a banked road leaning on along the run lies under its middle's)
	local y0 = -0.05 - sunk - math.abs(run.k1 - run.k0) / 2 * (math.abs(mid) + half)
	add(CFrame.fromMatrix(along + r * mid + up * ((y0 + top) / 2), r, up, -d), Vector3.new(2 * half + 0.1, top - y0, len), false)
	local L = top - 2
	if L > 0.05 then
		-- (a wedge's right angle at its back and bottom: here at the slope's top, against the block; its slope facing
		-- out and up)
		for _, side in { 1, -1 } do
			local x = mid + side * (half + L / 2)
			add(CFrame.fromMatrix(along + r * x + up * ((2 + top) / 2), d * side, -up, -r * side), Vector3.new(len, L, L), true)
		end
	end
	return out
end

-- How far part p's box reaches along `way` (a unit vector, in the world): from, to.
local function spanOf(p: any, way: any): (number, number)
	local cf, h = p.CFrame, p.Size / 2
	local mid = cf.Position:Dot(way)
	local half = math.abs(cf.XVector:Dot(way)) * h.X + math.abs(cf.YVector:Dot(way)) * h.Y + math.abs(cf.ZVector:Dot(way)) * h.Z
	return mid - half, mid + half
end

-- The parts in a region's way (its runs, sdf: see tunnelShape; Remove: only those reaching its inside, Cut Out: its
-- lining's place too, grow in from that), looked for every 2 studs through it from half a stud over the road up (what
-- the road lies on, as a baseplate, is never in its way): into found (part = { runs (those it's in), inside (whether
-- it reaches the inside itself) }), each part as it's first found onto order.
local function partsInRegion(t: any, region: any, runs: { any }, found: { [any]: any }, order: { any })
	for _, run in runs do
		breathe()
		-- (in build terms: mirrored back, building mirrored)
		local a = if Mirror.active then Mirror.point(run.a) else run.a
		local b = if Mirror.active then Mirror.point(run.b) else run.b
		local f = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		if f.Magnitude < 1e-4 then
			continue
		end
		local flen = f.Magnitude
		f = f.Unit
		local r = f:Cross(Vector3.yAxis)
		local mid = (a + b) / 2
		-- (upright, as tall as the region over the road all along the run: over its low end and its high end too)
		local rise = math.abs(b.Y - a.Y)
		local box = CFrame.fromMatrix(mid + r * ((region.lo + region.hi) / 2) + Vector3.new(0, region.top / 2, 0), r, Vector3.yAxis, -f)
		local near = partsIn(t, box, Vector3.new(region.hi - region.lo + 2, region.top + 4 + rise, flen + 4))
		if #near > 0 then
			local nx = math.max(1, math.ceil((region.hi - region.lo) / 2))
			local foot = 0.5 - t.prof.sunk
			local ny = math.max(1, math.ceil((region.top - foot) / 2))
			local ns = math.max(1, math.ceil(flen / 2))
			-- (whether part p reaches into the region, grown in by `inset`: looked for along the run only where its box lies)
			local start = run.a:Dot(run.f)
			local function reaches(p: any, inset: number): boolean
				local from, to = spanOf(p, run.f)
				for i = math.max(0, math.floor((from - start) / flen * ns)), math.min(ns, math.ceil((to - start) / flen * ns)) do
					breathe()
					local along = flen * i / ns
					for j = 0, nx do
						local x = region.lo + (region.hi - region.lo) * j / nx
						for k = 0, ny do
							local y = foot + (region.top - foot) * k / ny
							if region.sdf(x, y, run.s0 + along * run.stretch) + inset < 0 then
								local lean = run.k0 + (run.k1 - run.k0) * along / flen
								local q = a + f * along + r * x + Vector3.new(0, (b.Y - a.Y) * along / flen + y + lean * x, 0)
								if insidePart(t, p, if Mirror.active then Mirror.point(q) else q) then
									return true
								end
							end
						end
					end
				end
				return false
			end
			-- (no spot looked at lies lower than this: a part all under it, as a baseplate the road lies on, is in no tunnel's way)
			local lowest = math.min(a.Y, b.Y) + foot
				- math.max(math.abs(run.k0), math.abs(run.k1)) * math.max(math.abs(region.lo), math.abs(region.hi))
			for _, p in near do
				local info = found[p]
				local _, top = spanOf(p, Vector3.yAxis)
				if top < lowest or (info and table.find(info.runs, run)) then
					continue
				end
				local inside = reaches(p, region.grow)
				if inside or (S.TunnelParts ~= "Remove" and region.grow > 0 and reaches(p, 0)) then
					if not info then
						info = { runs = {}, inside = false }
						found[p] = info
						table.insert(order, p)
					end
					table.insert(info.runs, run)
					info.inside = info.inside or inside
				end
			end
		end
	end
end

-- Where along cut c (see cutsOf) of a road with Ground Under Roads on the terrain is the tunnel's to clear, { from, to } each: `mouth` studs before
-- each portal, so nothing's left in front of one, and where it stands more than Most To Cut Or Fill over the road, which is left as it is for the
-- road. All the rest of it is cut for the road as it was built (see Ground): by an intersection that can lie well over its path, and with the ground
-- cut down to that there'd be air under it.
local function leftTo(t: any, c: any, pieces: { any }, mouth: number): { any }
	local out: { any } = {}
	local hp = t.hp
	local n = math.max(math.ceil((c[2] - c[1]) / STEP), 1)
	for i = 0, n do
		local s = c[1] + (c[2] - c[1]) * i / n
		local more: number? = nil
		for _, pc in pieces do
			for _, lap in if hp.closed then { -hp.total, 0, hp.total } else { 0 } do
				if math.min(math.abs(s + lap - pc[1]), math.abs(s + lap - pc[2])) < mouth then
					more = STEP
				end
			end
		end
		local p = hp.point(s)
		p = if Mirror.active then Mirror.point(p) else p
		local y = GroundBook.heightWithout(nil, p.X, p.Z, p.Y + 1000)
		if y and y - p.Y > t.most then
			-- (that's looked at by pieces of road as long as this: see GroundShape.plates)
			more = Config.GROUND.LENGTH
		end
		if more then
			local from, to = math.max(s - more, c[1]), math.min(s + more, c[2])
			local last = out[#out]
			if last and from <= last[2] then
				last[1], last[2] = math.min(last[1], from), math.max(last[2], to)
			else
				table.insert(out, { from, to })
			end
		end
	end
	return out
end

-- What clearing plan's tunnels and cuts out of the way takes (none for a preview's): { kind = "carve", runs, sdf, lo,
-- hi, top, low, shell, material, kept } for the terrain in each (with Clear Terrain: see boresOf; kept: the road, where the ground is to come
-- back once it's gone), and { kind = "part", part, mode,
-- slices, inside } for each part in the way (Parts In The Way: Cut Out or Remove; inside: it reaches into the tunnel's
-- inside or a cut, not only its lining's place; see Tunnels.prepare).
local function clearJobs(t: any, plan: any): { any }
	local jobs = {}
	if plan.preview then
		return jobs
	end
	local prof = t.prof
	local regions = {}
	local sdf, lo, hi, top, grow = tunnelShape(prof)
	-- (at the road's very end, in a tunnel: what's in the cells beyond it would reach up to 4 studs in over the road, so the hill begins 2 studs behind it)
	local function ending(s0: number, s1: number, face: number)
		for _, run in if S.ClearTerrain and t.terrain then runsOf(t, s0, s1) else {} do
			run.face, run.room = face, 2
			table.insert(jobs, { kind = "carve", runs = { run }, sdf = sdf, lo = lo, hi = hi, top = top, low = -1 - prof.sunk, kept = t.kept, bare = t.slope ~= nil })
		end
	end
	for _, pc in plan.pieces do
		-- (from portal to portal: a hood or bevel's run too, and a headwall's depth past an open end, so nothing of what
		-- was in the way is left in a portal's mouth, however the face of the hill (or part) there lies)
		local len = if S.PortalStyle == "Hood" or S.PortalStyle == "Bevelled" then math.max(S.PortalLength, 0) else 0
		local a = if pc[3] == "joined" then pc[1] else pc[1] - len - FACADE_T
		local b = if pc[4] == "joined" then pc[2] else pc[2] + len + FACADE_T
		if not t.hp.closed then
			a, b = math.max(a, 0), math.min(b, t.hp.total)
			if a == 0 and pc[3] ~= "joined" then
				ending(0, 0.05, 2)
			end
			if b == t.hp.total and pc[4] ~= "joined" then
				ending(b - 0.05, b, 1)
			end
		end
		-- (the ground at the foot of a wall comes up to 2 studs over its floor, as far as 2 studs out from it, or some came over the road's edges: so where the
		-- tunnel has a floor of its own beside the road, the ground in it lies as low as that reaches down; and a rock one's bare floor lies low)
		local soil: any = nil
		local rock = prof.kind == "Rock"
		if rock or (prof.kerb[1] and prof.kerb[-1] and prof.lined and not prof.circle) then
			local from, to = if pc[3] == "joined" then -math.huge else pc[1] + 3.5, if pc[4] == "joined" then math.huge else pc[2] - 3.5
			local low = if rock then ROCK_FLOOR else math.max(prof.foot, 0.5)
			soil = {
				sdf = function(x: number, y: number, s: number): number
					local inside = s > from and s < to
					if inside and rock then
						-- (its walls straight down to there)
						return math.max(sdf(x, math.max(y, 0.5), s), -low - prof.sunk - y)
					end
					return sdf(x, y, s, if inside then low else nil)
				end, lo = lo, hi = hi,
			}
		end
		table.insert(regions, { s0 = a, s1 = b, sdf = sdf, lo = lo, hi = hi, top = top, grow = grow, rock = rock, soil = soil, low = if rock then ROCK_FLOOR else nil })
	end
	if #plan.cuts > 0 then
		local csdf, clo, chi, ctop, cmid, chalf = cutShape(prof)
		local soil: any = nil
		if t.slope then
			local sloped, slo, shi = cutShape(prof, t.slope)
			soil = { sdf = sloped, lo = slo, hi = shi }
		end
		for _, c in plan.cuts do
			table.insert(regions, {
				s0 = c[1], s1 = c[2], sdf = csdf, lo = clo, hi = chi, top = ctop, grow = 0, soil = soil,
				only = if soil then leftTo(t, c, plan.pieces, chalf + 10) else nil,
				slices = function(run: any): { any }
					return cutSlices(cmid, chalf, ctop, clo, chi, run, prof.sunk)
				end,
			})
		end
	end
	-- (the hill's face at each portal, as wide and high as a cut would be there: no further out than that, or it'd come through the portal's wall)
	if S.ClearTerrain and t.terrain then
		local csdf, clo, chi, ctop = cutShape(prof, t.slope)
		for _, pc in plan.pieces do
			for i, s in { pc[1], pc[2] } do
				if pc[2 + i] ~= "joined" and (t.hp.closed or (s > 0.5 and s < t.hp.total - 0.5)) then
					local runs = runsOf(t, if i == 1 then s - 0.05 else s, if i == 1 then s else s + 0.05)
					local run = runs[if i == 1 then #runs else 1]
					if run then
						run.face = i
						table.insert(jobs, {
							kind = "carve", runs = { run }, sdf = csdf, lo = clo, hi = chi, top = ctop, low = -1 - prof.sunk, kept = t.kept, bare = t.slope ~= nil,
						})
					end
				end
			end
		end
	end
	local material: any = nil
	if prof.kind == "Rock" and S.TunnelRockMaterial ~= "As Is" then
		local ok, m = pcall(function(): any
			return (Enum.Material :: any)[S.TunnelRockMaterial]
		end)
		material = if ok then m else nil
	end
	local found: { [any]: any } = {}
	local order: { any } = {}
	for _, region in regions do
		local runs = runsOf(t, region.s0, region.s1)
		if S.ClearTerrain and t.terrain then
			local by = region.soil or region
			for _, on in region.only or { false } do
				table.insert(jobs, {
					kind = "carve", runs = if on then runsOf(t, on[1], on[2]) else runs, sdf = by.sdf, lo = by.lo, hi = by.hi, top = region.top,
					low = -math.max(region.low or 0, 1) - prof.sunk, shell = if region.rock and material then ROCK_SHELL else nil,
					material = if region.rock then material else nil, kept = t.kept, bare = t.slope ~= nil,
				})
			end
		end
		if S.TunnelParts ~= "Keep" and (t.lookParts or S.TunnelWhole) then
			partsInRegion(t, region, runs, found, order)
			region.runs = runs
		end
	end
	for _, p in order do
		local info = found[p]
		local slices = {}
		if S.TunnelParts == "Cut Out" then
			for _, region in regions do
				for _, run in region.runs or {} do
					if table.find(info.runs, run) then
						breathe()
						local list = if region.slices
							then region.slices(run)
							else slicesOf(region.sdf, region.lo, region.hi, region.top, run, prof.sunk)
						for _, sl in list do
							table.insert(slices, sl)
						end
					end
				end
			end
		end
		table.insert(jobs, { kind = "part", part = p, mode = S.TunnelParts, slices = slices, inside = info.inside })
	end
	return jobs
end

-- What the terrain jobs `jobs` (see clearJobs) take away, by their tunnels' and cuts' shapes alone, whatever ground there is: how far outside
-- the shape (sdf; below 0: in it) the middle of each cell in a run's slice (between its planes) lies, where anything of it may be in that; and a rock
-- tunnel's faces, within `shell` of it: their material. By page, as the ground's kept (see GroundShape: "<i>,<j>", 32 by 32 columns of 4
-- studs): { x, z (its first column, in cells), far = { [column + 1024 * how many cells up] = studs }, rock = { [likewise] = material }, and
-- the box of cells those are in: x0, y0, z0, x1, y1, z1 }.
local FACE = 0.2 -- (how far behind a portal the hill's face lies: in the portal's wall, that reaches from half a stud before it to one and a half behind it)
local function boresOf(jobs: { any }): { [string]: any }
	local pages: { [string]: any } = {}
	for _, job in jobs do
		local sdf, shell = job.sdf, job.shell
		local reach, past = math.max(math.abs(job.lo), math.abs(job.hi)), math.max(GroundCells.FAR, shell or 0)
		for _, run in job.runs do
			local a, b, f, r, n0, n1 = run.a, run.b, run.f, run.r, run.n0, run.n1
			local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
			for _, p in { a - f * reach, b + f * reach } do
				for _, x in { job.lo, job.hi } do
					for _, y in { job.low, job.top } do
						for _, lean in { run.k0, run.k1 } do
							local q = p + r * x + Vector3.new(0, y + lean * x, 0)
							lo, hi = lo:Min(q), hi:Max(q)
						end
					end
				end
			end
			local y0, y1 = math.floor((lo.Y - past) / 4), math.ceil((hi.Y + past) / 4) - 1
			for ix = math.floor((lo.X - past) / 4), math.ceil((hi.X + past) / 4) - 1 do
				if ix % 4 == 0 then
					breathe()
				end
				local ax, bx = ix * 4 + 2 - a.X, ix * 4 + 2 - b.X
				for iz = math.floor((lo.Z - past) / 4), math.ceil((hi.Z + past) / 4) - 1 do
					local az, bz = iz * 4 + 2 - a.Z, iz * 4 + 2 - b.Z
					local x = ax * r.X + az * r.Z
					local early, late = -(ax * n0.X + az * n0.Z), bx * n1.X + bz * n1.Z
					-- (face: what lies past that end of the run, 2 its start, counts too, by how far past it that is)
					local behind = if run.face == 1 then late elseif run.face == 2 then early else -math.huge
					if x < job.lo - past or x > job.hi + past or (early > 0 and run.face ~= 2) or (late >= 0 and run.face ~= 1) or behind > past then
						continue
					end
					local along = ax * f.X + az * f.Z
					local lean = (run.k0 + (run.k1 - run.k0) * math.clamp(along / run.len, 0, 1)) * x
					local on, s = a.Y + along * run.grade, run.s0 + along * run.stretch
					local page: any, column = nil, ix % 32 + 32 * (iz % 32)
					for iy = math.max(y0, math.floor((on + lean + job.low - past) / 4)), math.min(y1, math.ceil((on + lean + job.top + past) / 4)) do
						local d = math.max(sdf(x, iy * 4 + 2 - on - lean, s), behind - (run.room or FACE))
						local face = shell ~= nil and d >= -2 and d <= shell
						if d >= GroundCells.FAR and not face then
							continue
						end
						if not page then
							local name = ix // 32 .. "," .. iz // 32
							page = pages[name]
							if not page then
								page = {
									x = ix // 32 * 32, z = iz // 32 * 32, far = {}, rock = {},
									x0 = ix, y0 = iy, z0 = iz, x1 = ix, y1 = iy, z1 = iz,
								}
								pages[name] = page
							end
						end
						page.x0, page.y0, page.z0 = math.min(page.x0, ix), math.min(page.y0, iy), math.min(page.z0, iz)
						page.x1, page.y1, page.z1 = math.max(page.x1, ix), math.max(page.y1, iy), math.max(page.z1, iz)
						local cell = column + 1024 * iy
						page.far[cell] = math.min(page.far[cell] or math.huge, d)
						if job.bare and d < 4 then
							page.bare = page.bare or {}
							page.bare[cell] = true
						end
						if face then
							page.rock[cell] = job.material
						end
					end
				end
			end
		end
	end
	return pages
end

-- The terrain's channels: a place's own materials have numbers of their own only there (ReadVoxels calls every one of them Grass), and only
-- there can a cell hold ground and water, as shores do.
local CHANNELS = { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" }

-- The number of one of Roblox's own materials there; nil: it isn't known.
local function numberOf(terrain: any, material: any): number?
	for slot = 2, 22 do
		local ok, there = pcall(function(): any
			return terrain:GetMaterialSlot(slot)
		end)
		if ok and there == material then
			return slot
		end
	end
	return nil
end

-- What grows in a bore, and what that becomes ({ [number] = number }): grass, where a road's to have none (one: its job, or a page: bare: Ground Under Roads).
local function bladesOf(one: any): any
	return if one.bare then GroundCells.blades(GroundCells.materials(), Config.GROUND.BLADES) else {}
end

-- How full a cell may be whose middle lies `far` outside what's taken away, made of `material` (nil: none).
local function leaves(far: number, material: any): number
	return GroundCells.occupancy(far - GroundCells.lower(material))
end

-- Takes page (see boresOf) out of the terrain as it is now, by its channels: ground, and water (all of a cell's, once that lies more than
-- half inside); what's left of a cell stays what it was, but for grass where there's to be none (page.bare: see bladesOf). Only the smallest
-- box round what changes is written. Returns how many cells there's less in; nil where Studio has no channels.
local function carve(terrain: any, page: any): number?
	local x0, y0, z0 = page.x0, page.y0, page.z0
	local ok, got = pcall(function(): any
		return terrain:ReadVoxelChannels(Region3.new(Vector3.new(x0, y0, z0) * 4, Vector3.new(page.x1 + 1, page.y1 + 1, page.z1 + 1) * 4), 4, CHANNELS)
	end)
	local kinds, ground, water = nil, nil, nil
	if ok and type(got) == "table" then
		kinds, ground, water = got.SolidMaterialIndex, got.SolidOccupancy, got.LiquidOccupancy
	end
	if not (kinds and ground and water) then
		return nil
	end
	local cells = 0
	local bare, blades, base = page.bare or {}, bladesOf(page), GroundCells.materials().base
	local i0, j0, k0, i1, j1, k1 = math.huge, math.huge, math.huge, -math.huge, -math.huge, -math.huge
	local function at(cell: number): (number, number, number)
		local column = cell % 1024
		return page.x + column % 32 - x0 + 1, (cell - column) / 1024 - y0 + 1, page.z + column // 32 - z0 + 1
	end
	local function changed(i: number, j: number, k: number)
		i0, j0, k0, i1, j1, k1 = math.min(i0, i), math.min(j0, j), math.min(k0, k), math.max(i1, i), math.max(j1, j), math.max(k1, k)
	end
	for cell, far in page.far do
		local i, j, k = at(cell)
		local most = leaves(far, page.rock[cell] or base[kinds[i][j][k]])
		local had, wet = ground[i][j][k], water[i][j][k]
		local dries = most < wet and most < 0.5
		if most < had or dries then
			ground[i][j][k] = math.min(had, most)
			water[i][j][k] = if dries then 0 else wet
			if most <= 0 then
				kinds[i][j][k] = 0
			end
			cells += 1
			changed(i, j, k)
		end
		if bare[cell] and blades[kinds[i][j][k]] and ground[i][j][k] > 0 then
			kinds[i][j][k] = blades[kinds[i][j][k]]
			changed(i, j, k)
		end
	end
	local numbers: { [any]: any } = {}
	for cell, material in page.rock do
		local i, j, k = at(cell)
		numbers[material] = numbers[material] or numberOf(terrain, material) or -1
		if numbers[material] > 0 and ground[i][j][k] > 0 and kinds[i][j][k] ~= numbers[material] then
			kinds[i][j][k] = numbers[material]
			changed(i, j, k)
		end
	end
	if i1 < i0 then
		return cells
	end
	local function part(of: any): any
		local out = table.create(i1 - i0 + 1)
		for i = i0, i1 do
			local slab = table.create(j1 - j0 + 1)
			for j = j0, j1 do
				table.insert(slab, table.move(of[i][j], k0, k1, 1, table.create(k1 - k0 + 1)))
			end
			table.insert(out, slab)
		end
		return out
	end
	local corner = Vector3.new(x0 - 1, y0 - 1, z0 - 1)
	terrain:WriteVoxelChannels(Region3.new((corner + Vector3.new(i0, j0, k0)) * 4, (corner + Vector3.new(i1 + 1, j1 + 1, k1 + 1)) * 4), 4, {
		SolidMaterialIndex = part(kinds), SolidOccupancy = part(ground), LiquidOccupancy = part(water),
	})
	return cells
end

-- Likewise where Studio has no channels: a cell at a time, those that change.
local function carveCells(terrain: any, page: any): number
	local cells = 0
	for cell, far in page.far do
		local column = cell % 1024
		local lo = Vector3.new(page.x + column % 32, (cell - column) / 1024, page.z + column // 32) * 4
		local region = Region3.new(lo, lo + Vector3.one * 4)
		local ok, mats, occs = pcall(terrain.ReadVoxels, terrain, region, 4)
		local had = if ok and mats and occs then occs[1][1][1] else 0
		if had > 0 then
			local material = mats[1][1][1]
			local most = leaves(far, page.rock[cell] or material)
			local wet = material == Enum.Material.Water
			local left = if most >= had then had elseif not wet then most elseif most < 0.5 then 0 else had
			local as = if left <= 0 then Enum.Material.Air elseif wet then material else page.rock[cell] or material
			if left < had or as ~= material then
				cells += if left < had then 1 else 0
				terrain:WriteVoxels(region, 4, { { { as } } }, { { { left } } })
			end
		end
	end
	return cells
end

-- Likewise for a road that keeps the ground as it was (Put It Back Afterwards), once the ground's been shaped for it (see Ground): through the
-- book, so the hole is closed again when the tunnel moves or goes. job: a terrain job, its pages worked out.
local function carveKept(job: any): number
	local cells = 0
	for name, page in job.pages do
		local was = GroundCells.read(name, page.y0, page.y1)
		local box = GroundCells.copy(was)
		cells += GroundCells.carve(box, function(x: number, y: number, z: number): number
			local ix, iy, iz = math.floor(x / 4), math.floor(y / 4), math.floor(z / 4)
			return page.far[ix % 32 + 32 * (iz % 32) + 1024 * iy] or math.huge
		end, {
			lo = Vector3.new(page.x0, page.y0, page.z0) * 4, hi = Vector3.new(page.x1 + 1, page.y1 + 1, page.z1 + 1) * 4,
			shell = job.shell, material = if job.material then job.material.Name else nil, blades = bladesOf(job),
		})
		GroundCells.write(box, was)
		GroundBook.carved(job.kept.id, box, was, job.kept.settings)
	end
	return cells
end

--------------------------------------------------------------------------------
-- Tunnels
--------------------------------------------------------------------------------

-- A tunnel of road rec as Tunnels.plan and Tunnels.build work with it: the road's path (hp), its cross-section (prof: see
-- profileOf; a gallery's open side `open`), the model it's built in (parent), what's never looked at (exclude: what
-- this build replaces, the plugin's own folders), the place's terrain and what's been read of it.
local function newTunnel(rec: any, pd: any, ctx: any, exclude: { any }, open: number): any
	local t: any = { hp = pathHelper(pd), ctx = ctx, made = 0, open = open, voxels = {}, partOk = {}, params = {} }
	t.prof = profileOf(ctx, open)
	t.terrain = workspace:FindFirstChildOfClass("Terrain")
	-- (Ground Under Roads: whose work the ground's looked at without, and how its cuttings slope)
	t.bare = Bridges.bare(rec)
	t.slope = if t.bare and Config.GROUND.asked(rec.settings) then math.max(S.GroundSlope, 1) else nil
	t.most = S.GroundMost
	t.kept = if t.slope and S.GroundKeep and GroundBook.carved then { id = rec.id, settings = rec.settings } else nil
	local list = table.clone(exclude)
	for _, name in { Config.ROADS_FOLDER, Config.POINTS_FOLDER, Config.TEMPLATES_FOLDER, "Saved Road Points" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(list, folder)
		end
	end
	if t.terrain then
		table.insert(list, t.terrain)
	end
	if workspace.CurrentCamera then
		table.insert(list, workspace.CurrentCamera)
	end
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = list
	t.overlap = overlap
	return t
end

-- Where road rec (built with ctx, opts and joins: see buildNetwork's emitRoad) runs through tunnels and cuts, with its
-- own settings: { t, pieces = { { s0, s1, e0, e1 } }, cuts = { { s0, s1 } }, preview }, or nil where it has none to
-- look for (no Auto Tunnels or Tunnel Whole). exclude = what's never looked at (what this build replaces). A preview's
-- sample (rec.previewGround) looks at nothing in the place.
function Tunnels.plan(rec: any, ctx: any, opts: any, joins: any, exclude: { any }?): any
	return withSettings(rec.settings, function(): any
		if S.Style ~= "Generated" or not (S.TunnelWhole or S.AutoTunnels) or rec.roundabout or #rec.points < 2 then
			return nil
		end
		local halfW = S.Width / 2
		local pd = if ctx and ctx.pd
			then ctx.pd
			else computePath(rec.points, halfW * math.tan(math.rad(S.MiterLimit) / 2), halfW, nil, rec.lead)
		local preview = type(rec.previewGround) == "number"
		local open = if S.GalleryOpenSide == "Left" then -1 else 1
		local t = newTunnel(rec, pd, ctx, exclude or {}, open)
		if t.hp.total <= 0 then
			return nil
		end
		t.lookTerrain = S.TunnelDetect ~= "Parts"
		t.lookParts = S.TunnelDetect ~= "Terrain"
		-- (a custom tunnel: as big as its template, where one is set)
		if S.TunnelType == "Custom" then
			local ok, tpl, frame0 = pcall(customTemplate)
			if ok then
				local lo, hi, top = customBounds(tpl, frame0)
				local prof = t.prof
				prof.polys = { { { lo, 0 }, { lo, top }, { hi, top }, { hi, 0 } } }
				prof.lo, prof.hi, prof.top, prof.crown = lo, hi, top, top
				local cy = top + math.max(S.TunnelMinCover, 4)
				prof.cover = { { (3 * lo + hi) / 4, cy }, { (lo + hi) / 2, cy }, { (lo + 3 * hi) / 4, cy } }
			end
		end
		local base, samples, lean = {}, {}, 0
		local least = 16
		-- (whether it runs on into the tunnel of the road joined to that end: see Joints)
		local function onward(e: string): boolean
			return opts ~= nil and opts.tunnelOn ~= nil and opts.tunnelOn(e)
		end
		if S.TunnelWhole then
			local total = t.hp.total
			if t.hp.closed then
				local best, s0 = -1, 0
				for i, sg in t.hp.segs do
					if sg.len > best then
						best, s0 = sg.len, t.hp.cum[i] + sg.len / 2
					end
				end
				base = { { s0, s0 + total, "joined", "joined" } }
			else
				-- (a hood or bevel run on out of its portals, along the road: they stand that far in from its ends)
				local back = if S.PortalStyle == "Hood" or S.PortalStyle == "Bevelled" then math.max(S.PortalLength, 0) else 0
				if total - 2 * back < 16 then
					back = 0
				end
				local on0, on1 = onward("start"), onward("finish")
				base = { {
					if on0 then 0 else back, if on1 then total else total - back, if on0 then "joined" else "end", if on1 then "joined" else "end",
				} }
			end
		elseif not preview then
			base, samples, lean = detect(t)
			least = math.max(S.TunnelMinLength, 8)
			for _, pc in base do
				pc[3] = if pc[3] == "end" and pc[1] == 0 and onward("start") then "joined" else pc[3]
				pc[4] = if pc[4] == "end" and pc[2] == t.hp.total and onward("finish") then "joined" else pc[4]
			end
			-- (Gallery Open Side: Auto, open on the side less stands in the way of)
			if S.TunnelType == "Gallery" and S.GalleryOpenSide == "Auto" and lean > 0 then
				t.open = -1
				t.prof = profileOf(ctx, -1)
			end
		end
		local pieces = piecesOf(t, base, opts, joins, least)
		-- (a rock tunnel's pillars: where its rock is left standing between its vaults)
		if t.prof.kind == "Rock" and t.prof.support and t.prof.support.kind == "Pillars" then
			local spacing = math.max(S.PillarSpacing, t.prof.support.w + 1)
			local at = {}
			for _, pc in pieces do
				for _, s in spots(pc[1], pc[2], spacing, math.min(spacing / 2, (pc[2] - pc[1]) / 2)) do
					table.insert(at, s)
				end
			end
			t.prof.pillarSpots = at
		end
		local cuts = if #samples > 0 then cutsOf(t, samples, pieces) else {}
		if #pieces == 0 and #cuts == 0 then
			return nil
		end
		return { t = t, pieces = pieces, cuts = cuts, preview = preview }
	end)
end

-- Where plan's tunnels run along road rec, portal to portal: { { from, to, "Gap" } }.
function Tunnels.along(rec: any, plan: any): { any }
	return withSettings(rec.settings, function(): { any }
		local style = S.PortalStyle
		local len = if style == "Hood" or style == "Bevelled"
			then math.max(S.PortalLength, 0)
			elseif style == "Headwall" then FACADE_T - 0.5
			else 0
		local total, out = plan.t.hp.total, {}
		for _, pc in plan.pieces do
			table.insert(out, if pc[3] == "joined" and pc[4] == "joined"
				then { -1, total + 1, "Gap" }
				else { pc[1] - (if pc[3] == "joined" then 0 else len), pc[2] + (if pc[4] == "joined" then 0 else len), "Gap" })
		end
		return out
	end)
end

-- Opens road rec's sidewalks where plan's tunnels run, portal to portal (Walkways: Raised Walkways or None: the
-- tunnel's own walkways, or nothing, stand there instead), and its edge barriers standing on them: ranges added to
-- opts' sidewalk and barrier gaps (see buildGenerated).
function Tunnels.openSidewalks(rec: any, plan: any, opts: any)
	withSettings(rec.settings, function()
		if S.TunnelWalkways == "Road's Sidewalks" or S.TunnelType == "Custom" or #plan.pieces == 0 then
			return
		end
		for _, range in Tunnels.along(rec, plan) do
			for _, side in { 1, -1 } do
				if (if side > 0 then S.RightSidewalk else S.LeftSidewalk) then
					opts.sidewalkGaps[side] = opts.sidewalkGaps[side] or {}
					table.insert(opts.sidewalkGaps[side], range)
					if (if side > 0 then S.RightBarrier else S.LeftBarrier) then
						opts.barrierGaps[side] = opts.barrierGaps[side] or {}
						table.insert(opts.barrierGaps[side], range)
					end
				end
			end
		end
	end)
end

-- Road rec's tunnels as plan has them (see Tunnels.plan), with its own settings: a Model named Tunnel (unparented) and
-- how many parts it has, nil (and 0) where it has none; and the jobs clearing their way (see clearJobs), done once the
-- build is (see Tunnels.prepare, Tunnels.apply).
function Tunnels.build(rec: any, _ctx: any, plan: any): (any, number, { any })
	return withSettings(rec.settings, function(): (any, number, { any })
		local t = plan.t
		local model = Instance.new("Model")
		model.Name = "Tunnel"
		t.parent = model
		t.made = 0
		for _, pc in plan.pieces do
			breathe()
			buildPiece(t, t.prof, pc[1], pc[2], pc[3], pc[4])
		end
		local jobs = clearJobs(t, plan)
		if t.made == 0 then
			model:Destroy()
			return nil, 0, jobs
		end
		return model, t.made, jobs
	end)
end

-- What's left of part old with negatives cut out of it (solid modeling, its collisions following the hole): with
-- GeometryService (Parts, unions and MeshParts; what's left in the part's own frame), else BasePart:SubtractAsync
-- (Parts only; centred on what's left). Returns whether it could be cut, and what's left (nil: nothing).
local function subtract(old: any, negatives: { any }): (boolean, any)
	local fidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
	local okGeo, geo = pcall(function(): any
		return game:GetService("GeometryService")
	end)
	if okGeo and geo then
		local ok, out = pcall(function(): any
			return geo:SubtractAsync(old, negatives, { SplitApart = false, CollisionFidelity = fidelity })
		end)
		if ok and type(out) == "table" then
			return true, out[1]
		end
	end
	local ok, out = pcall(function(): any
		return old:SubtractAsync(negatives, fidelity)
	end)
	return ok and out ~= nil, if ok then out else nil
end

-- Whether there's any terrain in the place (many have none: working out what a tunnel takes of it is long work for nothing then).
local function anyTerrain(): boolean
	local ok, cells = pcall(function(): number
		return (workspace:FindFirstChildOfClass("Terrain") :: any):CountCells()
	end)
	return not ok or cells > 0
end

-- Readies the clearing jobs (see clearJobs) before the build's undo step, giving Studio a frame now and then: what
-- goes of the terrain worked out (see boresOf), and each part to cut has what's left of it made now (solid modeling: it takes a
-- while), not yet in the place. A part in more than one road's way (roads built together) is cut once,
-- every tunnel out of it, or removed if any of them removes it. One that can't be cut (solid modeling fails on it) is
-- removed where it reaches into a tunnel's inside (or a cut), else left as it is; one with nothing left of it is
-- removed. Returns what Tunnels.apply does.
function Tunnels.prepare(jobs: { any }): any
	local ready: any = { bores = {}, kept = {}, swaps = {}, removes = {}, failed = 0, uncut = 0 }
	local byPart, order = {}, {}
	local carves = {}
	for _, job in jobs do
		if job.kind == "carve" then
			if job.kept then
				job.pages = boresOf({ job })
			end
			table.insert(if job.kept then ready.kept else carves, job)
		elseif job.kind == "part" and job.part.Parent then
			local m = byPart[job.part]
			if not m then
				m = { part = job.part, mode = job.mode, slices = {}, inside = false }
				byPart[job.part] = m
				table.insert(order, m)
			end
			if job.mode == "Remove" then
				m.mode = "Remove"
			end
			for _, sl in job.slices do
				table.insert(m.slices, sl)
			end
			m.inside = m.inside or job.inside == true
		end
	end
	-- (with none: worked out in apply, should there be any by then)
	if anyTerrain() then
		ready.bores = boresOf(carves)
	else
		ready.carves = carves
	end
	for _, m in order do
		breathe()
		local old = m.part
		if m.mode == "Remove" then
			table.insert(ready.removes, old)
		elseif #m.slices > 0 then
			local negatives = {}
			for _, sl in m.slices do
				local n = Instance.new(if sl.wedge then "WedgePart" else "Part")
				n.Anchored = true
				n.Size = sl.size
				n.CFrame = sl.cf
				-- (the faces of the hole it leaves look as the part does)
				n.Color = old.Color
				n.Material = old.Material
				n.MaterialVariant = old.MaterialVariant
				table.insert(negatives, n)
			end
			local ok, result = subtract(old, negatives)
			for _, n in negatives do
				n:Destroy()
			end
			if ok and result then
				result.Name = old.Name
				result.Anchored = old.Anchored
				result.CanCollide = old.CanCollide
				result.CanQuery = old.CanQuery
				result.CanTouch = old.CanTouch
				result.CastShadow = old.CastShadow
				result.CollisionGroup = old.CollisionGroup
				result.Locked = old.Locked
				result.Transparency = old.Transparency
				result.Reflectance = old.Reflectance
				result.Material = old.Material
				result.MaterialVariant = old.MaterialVariant
				-- (a union of several colors stays so)
				if result:IsA("PartOperation") then
					result.UsePartColor = if old:IsA("PartOperation") then old.UsePartColor else true
				end
				result.Color = old.Color
				-- (its pivot where the part's was)
				result.PivotOffset = result.CFrame:ToObjectSpace(old:GetPivot())
				for k, v in old:GetAttributes() do
					result:SetAttribute(k, v)
				end
				for _, tag in Config.CollectionService:GetTags(old) do
					Config.CollectionService:AddTag(result, tag)
				end
				table.insert(ready.swaps, { old = old, new = result })
			elseif ok or m.inside then
				table.insert(ready.removes, old)
				if not ok then
					ready.uncut += 1
				end
			else
				ready.failed += 1
			end
		end
	end
	return ready
end

-- Clears the way (in the build's undo step, see Tunnels.prepare; nothing here takes long, so it needn't give Studio a
-- frame): carves the terrain as it is by now, puts what's left of each part cut where it was (what's
-- in it moved over to it where it was in the world, the joints holding it holding that), takes away the parts
-- removed. Returns { cells (terrain cells changed), cut, removed, uncut (of those removed, how many couldn't be cut),
-- failed (parts that couldn't be cut, left) }.
function Tunnels.apply(ready: any): any
	local terrain = workspace:FindFirstChildOfClass("Terrain")
	local cells = 0
	if ready.carves and #ready.carves > 0 and anyTerrain() then
		ready.bores = Config.hold(function(): any
			return boresOf(ready.carves)
		end)
	end
	for name, page in if terrain then ready.bores else {} do
		cells += GroundBook.around(name, function(): number
			return carve(terrain, page) or carveCells(terrain, page)
		end)
	end
	for _, job in if terrain then ready.kept else {} do
		cells += carveKept(job)
	end
	local cut = 0
	for _, sw in ready.swaps do
		local old, new = sw.old, sw.new
		if old.Parent then
			-- (old's frame to new's: what's left of a part can stand in a frame of its own)
			local shift = new.CFrame:ToObjectSpace(old.CFrame)
			for _, c in old:GetChildren() do
				if c:IsA("Attachment") then
					c.CFrame = shift * c.CFrame
				end
				c.Parent = new
			end
			local okJ, joints = pcall(function(): any
				return old:GetJoints()
			end)
			for _, j in if okJ then joints else {} do
				if j:IsA("JointInstance") then
					if j.Part0 == old then
						j.Part0, j.C0 = new, shift * j.C0
					end
					if j.Part1 == old then
						j.Part1, j.C1 = new, shift * j.C1
					end
				elseif j:IsA("WeldConstraint") or j:IsA("NoCollisionConstraint") then
					if j.Part0 == old then
						j.Part0 = new
					end
					if j.Part1 == old then
						j.Part1 = new
					end
				end
			end
			new.Parent = old.Parent
			-- (a model built round the old part (its PrimaryPart) round what's left of it)
			local holder = old.Parent
			while holder and holder ~= workspace do
				if holder:IsA("Model") and holder.PrimaryPart == old then
					holder.PrimaryPart = new
				end
				holder = holder.Parent
			end
			old.Parent = nil
			cut += 1
		end
	end
	local removed = 0
	for _, p in ready.removes do
		if p.Parent then
			p.Parent = nil
			removed += 1
		end
	end
	return { cells = cells, cut = cut, removed = removed, uncut = ready.uncut, failed = ready.failed }
end

return Tunnels
