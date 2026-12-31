--[[
	Bridges: The bridge under (and over) a Generated road (Bridges.build). It runs all along a road built as a bridge
	(Build: Bridge), and with Auto Bridges wherever the road's bottom is Bridge Clearance or more over the ground (or a
	road) below, on out to where it comes down within a stud of it; never through an intersection, nor (what stands
	beside the deck) where a ramp leaves or joins the road. By Bridge Type (Bridges tab):
	  * Beam: girders under the deck (Deck Style) on piers every Pier Spacing (Pier Style), down to the ground;
	  * Truss: a truss each side of the deck, rising over it (Through: braced overhead where that clears traffic; Pony),
	    or under it (Deck), in a Truss Pattern, a span of it between each two piers;
	  * Arch: over the middle Main Span of the bridge, ribs over the deck with hangers down to it, their feet below it
	    (Through) or on it (Tied), or ribs under it on columns (Deck), piers under the rest; or a stone arch between every
	    two piers (Viaduct);
	  * Suspension: two towers (Tower Style: Portal, Art Deco or X-Braced) with a main cable each side over them, dipping
	    to Shortest Suspension Line over the deck halfway between them, the deck hung from them on lines every Hanger
	    Spacing (Hanger Style: upright, or Inclined in a zigzag), anchored at the bridge's ends; or (Suspension Layout:
	    Single Tower) one tower, the cables self-anchored, tied to the deck's ends;
	  * Cable-Stayed: one to eight pylons (H-Frame; Twin Masts, an H-Frame with no beam over the road; A-Frame, Diamond or
	    Inverted Y, their stays leaning in to the top, the deck's edges reaching out far enough for the stays to clear
	    traffic; Single Mast, in the median, its stays in one plane down the middle) with stays to the deck every Stay
	    Spacing (Fan: all near the top; Semi-Fan: spread over its top half; Harp: parallel);
	  * Cantilever: a truss deepest (Cantilever Height) over two main piers, Truss Height at its ends and middle;
	  * Custom: a bridge template of your own (see customBridge).
	Under a road without a platform, a box girder or I-beams hang from a slab all across the deck, out under the
	sidewalks: no thin sheet of road shows from below (see deckStrips).
	An abutment closes each end down to the ground. Piers stand on the ground below, moved along the road off any road
	under them (or left out). A road with Ground Under Roads on (Terrain tab) looks for the ground as it'd be without its own
	cuttings and banks (see Bridges.bare). Parts are named by role (BridgeDeck, BridgePier, BridgeAbutment, BridgeTower, BridgeTruss,
	BridgeArch, BridgeBracing, BridgeCable, BridgeHanger: the kind Bridges As sets, see Materials.KINDS), in the looks
	of the deck, the piers, the towers, steel and cables. Cables and hangers (stays, suspension lines) are ropes with
	Cables As: Rope Constraints (the default; RopeConstraints named the same, see makeRopes), else cylinder parts.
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
local PieceTemplates = require(script.Parent.PieceTemplates)
local Lanes = require(script.Parent.Lanes)
local Stands = require(script.Parent.Stands)
local GroundBook = require(script.Parent.GroundBook)

local S = Config.S
local DEFAULTS = Config.DEFAULTS
local toColor = Config.toColor
local MAX_PART = Config.MAX_PART
local Materials = CustomMaterials.Materials
local computePath = Path.computePath
local emitBarrier = Barrier.emitBarrier
local getTemplate = Templates.getTemplate
local analyzeTemplate = TemplateAnalysis.analyzeTemplate
local wayOf = TemplateAnalysis.wayOf
local withSettings = RoadData.withSettings
local pathHelper = RoadContext.pathHelper
local roadStretches = Stretches.roadStretches
local barrierWidths = PieceTemplates.barrierWidths
local laneLayout = Lanes.laneLayout

-- an edge girder's top over the road (a low parapet past its sidewalk or barrier); how high over a sidewalk is kept clear
-- at the least (walkers; or as high as over the road, where Clearance Over Road is lower: see headroom); how far apart the
-- ground is looked for along the road (Auto Bridges), and how far down; the plan grid the roads built with a bridge are
-- found in (see newBridge)
local EDGE_TOP, WALK_CLEAR, STEP, DROP, CELL = 1.2, 8, 4, 4000, 32
-- how much of Deck Depth a box girder's or I-beams' own slab takes up (see deckStrips)
local DECK_SLAB = 0.3

local Bridges = {}

-- Whose work on the ground is left out where the ground is looked for before road or track rec is built (again): its own id, with Ground Under Roads on
-- or where the ground still has something of it (see GroundBook) - it'd take its own bank for the ground, and lose its bridge the second time. nil:
-- the ground is looked at as it is.
function Bridges.bare(rec: any): string?
	if rec.id == nil or rec.previewGround then
		return nil
	end
	return if Config.GROUND.asked(rec.settings) or GroundBook.has(rec.id) then rec.id else nil
end

-- How high the terrain lies under q (as this build sees it) without anything road or track `id` did to it; nil: there's none. Then whether q is in it
-- (nil then too: from in there a ray finds nothing either).
function Bridges.soil(id: string, q: any): (number?, boolean)
	local p = if Mirror.active then Mirror.point(q) else q
	-- (how full it is there, from the middles of the eight cells round it: its surface is where that passes a half)
	local u, v, w = (p.X - 2) / 4, (p.Y - 2) / 4, (p.Z - 2) / 4
	local i, j, k = math.floor(u), math.floor(v), math.floor(w)
	local full = 0
	for n = 0, 7 do
		local a, b, c = n % 2, n // 2 % 2, n // 4
		local share = math.abs(1 - a - u + i) * math.abs(1 - b - v + j) * math.abs(1 - c - w + k)
		if share > 0 then
			local material, occ = GroundBook.cellWithout(id, i + a, j + b, k + c)
			full += if material == Enum.Material.Water or material == Enum.Material.Air then 0 else share * (occ or 0)
		end
	end
	if full > 0.5 then
		return nil, true
	end
	return GroundBook.heightWithout(id, p.X, p.Z, p.Y), false
end

-- How high over the road nothing of a bridge comes (Clearance Over Road, the road's own: bracing over the deck, cross
-- beams, an A-frame's legs, stays over its edge), for anything travelling along it; and over its sidewalks (walkers).
local function headroom(): (number, number)
	local clear = math.max(tonumber(S.OverheadClearance) or 17, 2)
	return clear, math.min(WALK_CLEAR, clear)
end

-- A bridge's deck's cross-section, by the settings in force (x across, + = right of the road; y up from its surface): halfW, half the
-- road's Width; outer[side] = how far the deck reaches out that side (sidewalk, platform overhang), deckBottom = the bottom of the road (or
-- its platform), girderBottom = Deck Depth under that; edge girders, ew wide, from xi[side] to xo[side] out from the middle, their middle
-- xc[side] (where a truss, cables and hangers stand); mid, deckW: its own middle and width.
local function section(): any
	local halfW = S.Width / 2
	local over = if S.Platform then math.max(S.PlatformOverhang, 0) else 0
	local b: any = {
		halfW = halfW,
		outer = {
			[1] = halfW + (if S.RightSidewalk then S.SidewalkWidth else 0) + over,
			[-1] = halfW + (if S.LeftSidewalk then S.SidewalkWidth else 0) + over,
		},
		deckBottom = -(S.Thickness + (if S.Platform then math.max(S.PlatformDepth, 0.05) else 0)),
		depth = math.max(S.DeckDepth, 0.5),
		-- (wide enough for what stands on it: a cable, a truss's members, a Through or Tied arch's ribs)
		ew = math.max(1.2, S.CableThickness + 0.4, S.MemberWidth + 0.2,
			if S.BridgeType == "Arch" and (S.ArchStyle == "Through" or S.ArchStyle == "Tied") then math.max(S.ArchWidth, 0.5) + 0.2 else 0),
	}
	b.girderBottom = b.deckBottom - b.depth
	b.mid = (b.outer[1] - b.outer[-1]) / 2
	b.deckW = b.outer[1] + b.outer[-1]
	b.xi, b.xo, b.xc = {}, {}, {}
	for _, side in { 1, -1 } do
		b.xi[side] = b.outer[side] - 0.25
		b.xo[side] = b.xi[side] + b.ew
		b.xc[side] = b.xi[side] + b.ew / 2
	end
	return b
end

-- What one bridge is built with: the road's path (hp), the model it goes in, and its deck's cross-section (see section).
-- exclude = what the ground is never looked for on; others = the other roads built with this one ({ hp = its path, reach =
-- how far it reaches either side of it, U = all it takes up: see Stands }), not in the Workspace yet (or left out of raycasts): their
-- surfaces count as ground (a road's) too, as do this road's own other levels (see cellsOf). posts (optional): what stands by other
-- roads and tracks (see Stands), for its piers to keep clear of. stands: what of it stands on the ground besides its piers and towers;
-- blocked: how many of its towers (or arch's feet) are in the way of what's under it all the same (see clearOf). bare (optional): whose
-- work on the terrain is left out (see Bridges.bare).
local function newBridge(pd: any, parent: any, exclude: { any }, others: { any }, posts: { any }?, bare: string?): any
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	local terrain = if bare then workspace:FindFirstChildOfClass("Terrain") else nil
	if terrain then
		-- (looked at by itself then: see ground)
		local list = table.clone(exclude)
		table.insert(list, terrain)
		params.FilterDescendantsInstances = list
	end
	params.IgnoreWater = true
	local b = section()
	b.hp, b.parent, b.made, b.params = pathHelper(pd), parent, 0, params
	b.bare = if terrain then bare else nil
	b.roads = workspace:FindFirstChild(Config.ROADS_FOLDER)
	-- (Cables As: Rope Constraints: the cables and hangers to make ropes of, see makeRopes)
	b.ropes = if S.CablesAs == "Parts" then nil else {}
	-- (what lies flush with the ground found under a point: the roads only, less those never looked at, see ground)
	b.flushParams = RaycastParams.new()
	b.flushParams.FilterType = Enum.RaycastFilterType.Include
	b.flushParams.FilterDescendantsInstances = if b.roads then { b.roads } else {}
	b.flushParams.IgnoreWater = true
	function b.excluded(inst: any): boolean
		for _, m in exclude do
			if inst == m or inst:IsDescendantOf(m) then
				return true
			end
		end
		return false
	end
	-- (its own surface near a point under it is this level's, not another: within `near` along it, see cellsOf)
	b.near = 2 * math.max(b.outer[1], b.outer[-1]) + 16
	b.cells = {}
	local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
	for _, sg in b.hp.segs do
		x0, x1 = math.min(x0, sg.a.X - b.near, sg.b.X - b.near), math.max(x1, sg.a.X + b.near, sg.b.X + b.near)
		z0, z1 = math.min(z0, sg.a.Z - b.near, sg.b.Z - b.near), math.max(z1, sg.a.Z + b.near, sg.b.Z + b.near)
	end
	local function add(hp: any, reach: number, own: boolean)
		for i, sg in hp.segs do
			local fx, fz = sg.b.X - sg.a.X, sg.b.Z - sg.a.Z
			local plen = math.sqrt(fx * fx + fz * fz)
			if plen > 1e-4 then
				local e = {
					ax = sg.a.X, az = sg.a.Z, ux = fx / plen, uz = fz / plen, plen = plen, y0 = sg.a.Y, dy = (sg.b.Y - sg.a.Y) / plen,
					reach = reach, own = own, s0 = hp.cum[i], k = sg.len / plen,
				}
				for cx = math.floor((math.min(sg.a.X, sg.b.X) - reach) / CELL), math.floor((math.max(sg.a.X, sg.b.X) + reach) / CELL) do
					for cz = math.floor((math.min(sg.a.Z, sg.b.Z) - reach) / CELL), math.floor((math.max(sg.a.Z, sg.b.Z) + reach) / CELL) do
						local key = cx * 65536 + cz
						local list = b.cells[key]
						if not list then
							list = {}
							b.cells[key] = list
						end
						table.insert(list, e)
					end
				end
			end
		end
	end
	add(b.hp, math.max(b.outer[1], b.outer[-1]) + 0.5, true)
	-- (what they take up, and half a stud past it: by their surfaces alone, as one level with the bridge is in no pier's way, though what
	-- carries it is)
	-- (trains: the way of those on the tracks among them)
	b.under, b.trains = {}, {}
	for _, o in others do
		add(o.hp, o.reach, false)
		local U = o.U
		for _, one in if U then (if U.deck ~= U then { U, U.deck } else { U }) else {} do
			table.insert(b.under, {
				hp = one.hp, lo = one.lo - 0.5, hi = one.hi + 0.5, under = 0, more = one.more, most = one.most, corners = one.corners,
			})
		end
		if U and U.trains then
			table.insert(b.trains, U.trains)
		end
	end
	b.stands, b.blocked = {}, 0
	b.posts = {}
	-- (those anywhere near it)
	local function stands(list: { any })
		for _, post in list do
			local reach = post[4] + post[5]
			if post[1] > x0 - reach and post[1] < x1 + reach and post[2] > z0 - reach and post[2] < z1 + reach then
				table.insert(b.posts, post)
			end
		end
	end
	stands(posts or {})
	-- (and the signs and gates of the level crossings on roads by it)
	for _, o in others do
		if o.U and o.U.gear then
			stands(o.U.gear())
		end
	end
	return b
end

-- The road's middle at s along it (on its surface), its heading in plan and its right.
local function frameAt(b: any, s: number): (any, any, any)
	local p, sg = b.hp.point(s)
	local f = Vector3.new(sg.d.X, 0, sg.d.Z)
	f = if f.Magnitude > 1e-6 then f.Unit else Vector3.new(0, 0, -1)
	return p, f, f:Cross(Vector3.yAxis)
end

-- The point x across (+ = right) and y up from the road's surface at s; atY: at height y in the world.
local function at(b: any, s: number, x: number, y: number): any
	local p, _, r = frameAt(b, s)
	return p + r * x + Vector3.new(0, y, 0)
end
local function atY(b: any, s: number, x: number, y: number): any
	local p, _, r = frameAt(b, s)
	local q = p + r * x
	return Vector3.new(q.X, y, q.Z)
end

-- The road's surface's height at s.
local function topAt(b: any, s: number): number
	return (b.hp.point(s)).Y
end

-- How the road leans at s, banked (see Banking): studs up per stud across to its right. Only a Beam bridge's deck leans:
-- through any other the road runs level (see BankLevels).
local function leanOf(b: any, s: number): number
	local _, sg, _, t = b.hp.point(s)
	return if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * t / math.max(sg.len, 1e-9) else 0
end

-- The ground straight under q: its height and whether it's a road (any part of one); nil if there's none. s: where along
-- the bridge's road q lies under (its own surface there, within b.near along it, is the level q is under, not ground).
-- Besides what a raycast finds, the surfaces of the roads built with this one and of its own other levels (a spiral's
-- turn below), within their reach of q in plan (see newBridge). grade (optional): roads above that height don't count
-- (those level with this one, where they meet it), what lies under them does. Then, with b.bare, whether q is in the ground as it'd be
-- without this road (in a cutting of its own, say).
local function ground(b: any, q: any, s: number, grade: number?): (number?, boolean, boolean)
	-- (a preview's: flat ground at that height, nothing else looked for; see BridgePreview)
	if b.flat then
		return b.flat, false, false
	end
	local y: number?, onRoad = nil, false
	-- (a road whose top lies flush with what was found, as one on a baseplate: a raycast may find either)
	local function flushAt(high: number): boolean
		local flush = Mirror.raycast(Vector3.new(q.X, high + 0.05, q.Z), Vector3.new(0, -0.1, 0), b.flushParams)
		return flush ~= nil and not b.excluded(flush.Instance)
	end
	local from = q
	for _ = 1, 8 do
		local hit = Mirror.raycast(from, Vector3.new(0, -DROP, 0), b.params)
		if not hit then
			break
		end
		local road = b.roads ~= nil and hit.Instance:IsDescendantOf(b.roads)
		if road and grade and hit.Position.Y > grade then
			-- (looked for again from inside it: a raycast never finds what it starts in)
			from = Vector3.new(q.X, hit.Position.Y - 0.05, q.Z)
		else
			y, onRoad = hit.Position.Y, road
			if not road and b.roads then
				onRoad = flushAt(hit.Position.Y)
			end
			break
		end
	end
	local buried = false
	if b.bare then
		local soil: number? = nil
		soil, buried = Bridges.soil(b.bare, q)
		if soil and (y == nil or soil > y) then
			y, onRoad = soil, b.roads ~= nil and flushAt(soil)
		end
	end
	local total, closed = b.hp.total, b.hp.closed
	for _, e in b.cells[math.floor(q.X / CELL) * 65536 + math.floor(q.Z / CELL)] or {} do
		local dx, dz = q.X - e.ax, q.Z - e.az
		local t = math.clamp(dx * e.ux + dz * e.uz, 0, e.plen)
		local px, pz = dx - e.ux * t, dz - e.uz * t
		if px * px + pz * pz <= e.reach * e.reach then
			local h = e.y0 + e.dy * t
			-- (a road's surface counts where it's the highest found, or within a stud under that: one flush with the
			-- ground, or sunk into it)
			if h < q.Y - 0.05 and not (grade and h > grade) and (y == nil or h > y - 1) then
				local far = true
				if e.own then
					local apart = math.abs(e.s0 + t * e.k - s)
					if closed and total > 0 then
						apart %= total
						apart = math.min(apart, total - apart)
					end
					far = apart > b.near
				end
				if far then
					if y == nil or h > y then
						y = h
					end
					onRoad = true
				end
			end
		end
	end
	return y, onRoad, buried
end

-- A part of the bridge named by its role, in look `look` (the prefix of its Material and Color settings): a block (a
-- plain MeshPart brick with Bridges As: MeshPart), or shape "Cylinder" or "Wedge". Cables and hangers collide with
-- nothing.
local function newPart(name: string, look: string, shape: string?): any
	local p: any = Instance.new(if shape == "Wedge"
		then "WedgePart"
		elseif not shape and S.BridgesAs == "MeshPart" then "MeshPart"
		else "Part")
	p.Name = name
	p.Anchored = true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	Materials.paint(p, look .. "Material")
	p.Color = toColor(S[look .. "Color"])
	if shape == "Cylinder" then
		p.Shape = Enum.PartType.Cylinder
	end
	if name == "BridgeCable" or name == "BridgeHanger" then
		p.CanCollide = false
	end
	return p
end

-- A unit vector square to d, as near `across` as can be.
local function squareTo(across: any, d: any): any
	local x = across - d * across:Dot(d)
	if x.Magnitude < 1e-4 then
		x = d:Cross(Vector3.yAxis)
		if x.Magnitude < 1e-4 then
			x = d:Cross(Vector3.xAxis)
		end
	end
	return x.Unit
end

-- A block from a to c (the middles of its ends), w across (toward `across`) and h deep, run on past them by e0 / e1 (in
-- pieces no longer than a part may be).
local function block(b: any, name: string, look: string, a: any, c: any, w: number, h: number, across: any, e0: number?, e1: number?)
	local v = c - a
	if v.Magnitude < 1e-3 or w < 0.01 or h < 0.01 then
		return
	end
	local d = v.Unit
	a -= d * (e0 or 0)
	c += d * (e1 or 0)
	local len = (c - a):Dot(d)
	if len < 0.02 then
		return
	end
	local x = squareTo(across, d)
	local z = -d
	local y = z:Cross(x)
	local pieces = math.ceil(len / MAX_PART)
	local each = len / pieces
	for k = 0, pieces - 1 do
		local p = newPart(name, look)
		p.Size = Vector3.new(w, h, each)
		p.CFrame = CFrame.fromMatrix(a + d * (each * (k + 0.5)), x, y, z)
		p.Parent = b.parent
	end
	b.made += pieces
end

-- A cylinder dia thick from a to c (run on past them by e0 / e1); a cable or hanger with Cables As: Rope Constraints a
-- rope from a to c instead (made with the rest, see makeRopes).
local function rod(b: any, name: string, look: string, a: any, c: any, dia: number, e0: number?, e1: number?)
	local v = c - a
	if v.Magnitude < 1e-3 or dia < 0.01 then
		return
	end
	if b.ropes and (name == "BridgeCable" or name == "BridgeHanger") then
		table.insert(b.ropes, { name = name, a = a, c = c, dia = dia })
		return
	end
	local d = v.Unit
	a -= d * (e0 or 0)
	c += d * (e1 or 0)
	local len = (c - a):Dot(d)
	if len < 0.02 then
		return
	end
	local z = squareTo(Vector3.yAxis, d):Cross(d)
	local y = z:Cross(d)
	local pieces = math.ceil(len / MAX_PART)
	local each = len / pieces
	for k = 0, pieces - 1 do
		local p = newPart(name, look, "Cylinder")
		p.Size = Vector3.new(each, dia, dia)
		p.CFrame = CFrame.fromMatrix(a + d * (each * (k + 0.5)), d, y, z)
		p.Parent = b.parent
	end
	b.made += pieces
end

-- Cables As: Rope Constraints: the cables and hangers rod was given (b.ropes) made ropes, no part each: RopeConstraints
-- as long as from end to end (so each runs straight), drawn as thick as its cylinder would be in the Cable Color (the
-- nearest BrickColor), between attachments (one where ropes meet) on one invisible, locked part in the middle of them
-- all, BridgeRopes (with StreamingEnabled, a part streams in with what's on it).
local function makeRopes(b: any)
	if not b.ropes or #b.ropes == 0 then
		return
	end
	local lo, hi = b.ropes[1].a, b.ropes[1].a
	for _, r in b.ropes do
		lo, hi = lo:Min(r.a):Min(r.c), hi:Max(r.a):Max(r.c)
	end
	local center = (lo + hi) / 2
	local holder = Instance.new("Part")
	holder.Name = "BridgeRopes"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.Transparency = 1
	holder.Locked = true
	holder.Size = Vector3.one
	holder.CFrame = CFrame.new(center)
	b.made += 1
	local color = BrickColor.new(toColor(S.CableColor))
	local ends: { [string]: any } = {}
	local function attach(p: any): any
		local key = string.format("%.3f,%.3f,%.3f", p.X, p.Y, p.Z)
		local att = ends[key]
		if not att then
			att = Instance.new("Attachment")
			att.Name = "CableEnd"
			att.CFrame = CFrame.new(p - center)
			att.Parent = holder
			ends[key] = att
		end
		return att
	end
	for _, r in b.ropes do
		local rope = Instance.new("RopeConstraint")
		rope.Name = r.name
		rope.Attachment0 = attach(r.a)
		rope.Attachment1 = attach(r.c)
		rope.Length = (r.c - r.a).Magnitude
		rope.Thickness = r.dia
		rope.Color = color
		rope.Visible = true
		rope.Parent = holder
	end
	holder.Parent = b.parent
	table.clear(b.ropes)
end

-- A wedge filling the triangle over a slope that runs along the road from lo (its lower end) up to hi: up to hi's
-- height, back to lo's place, w across.
local function wedgeOver(b: any, name: string, look: string, lo: any, hi: any, w: number)
	local dy = hi.Y - lo.Y
	local flat = Vector3.new(lo.X - hi.X, 0, lo.Z - hi.Z)
	if dy < 0.02 or flat.Magnitude < 0.02 then
		return
	end
	local back, down = flat.Unit, Vector3.new(0, -1, 0)
	local p = newPart(name, look, "Wedge")
	p.Size = Vector3.new(w, dy, flat.Magnitude)
	p.CFrame = CFrame.fromMatrix((lo + hi) / 2, down:Cross(back), down, back)
	p.Parent = b.parent
	b.made += 1
end

-- What stands under a leaning deck (k: see leanOf), `wide` across the road (its right r) round plan point q and `along`
-- studs thick along it, its top level at `base`, just under the deck's lower side: a wedge on that up to the rest of the
-- deck.
local function leanWedge(b: any, name: string, look: string, q: any, base: number, k: number, wide: number, along: number, r: any)
	local h = math.abs(k) * wide
	if h < 0.02 then
		return
	end
	local z = r * (if k > 0 then 1 else -1)
	local p = newPart(name, look, "Wedge")
	p.Size = Vector3.new(along, h, wide)
	p.CFrame = CFrame.fromMatrix(Vector3.new(q.X, base + h / 2, q.Z), Vector3.yAxis:Cross(z), Vector3.yAxis, z)
	p.Parent = b.parent
	b.made += 1
end

-- A member through points pts in order (each { p = where, across = the way across it }): one block w by h (or a
-- cylinder dia thick) per straight run, the points lying within 0.03 of the line between a run's ends left out; each
-- run carried on past its joints just far enough to close round the outside of the bend there.
local function chain(b: any, name: string, look: string, pts: { any }, w: number, h: number, dia: number?)
	local n = #pts
	if n < 2 then
		return
	end
	local keep: { number } = { 1 }
	local i = 1
	while i < n do
		local j = i + 1
		while j < n do
			local a, c = pts[i].p, pts[j + 1].p
			local ac = c - a
			local len2 = ac:Dot(ac)
			local fits = len2 > 1e-8 and len2 <= MAX_PART * MAX_PART
			for k = i + 1, j do
				local q = pts[k].p
				local t = math.clamp((q - a):Dot(ac) / math.max(len2, 1e-8), 0, 1)
				if (a + ac * t - q).Magnitude > 0.03 then
					fits = false
					break
				end
			end
			if not fits then
				break
			end
			j += 1
		end
		table.insert(keep, j)
		i = j
	end
	-- how far a run heading d1 (across it `across`) reaches past its joint with one heading d2: its half-depth across
	-- the bend times the tangent of half the turn
	local function past(d1: any, d2: any, across: any): number
		local turn = math.acos(math.clamp(d1:Dot(d2), -1, 1))
		local axis = d1:Cross(d2)
		if turn < 1e-3 or axis.Magnitude < 1e-6 then
			return 0
		end
		local e = d1:Cross(axis.Unit)
		local half: number
		if dia then
			half = dia / 2
		else
			local x = squareTo(across, d1)
			local y = (-d1):Cross(x)
			half = w / 2 * math.abs(x:Dot(e)) + h / 2 * math.abs(y:Dot(e))
		end
		return half * math.min(math.tan(turn / 2), 2) + 0.005
	end
	for k = 1, #keep - 1 do
		local p0, p1 = pts[keep[k]], pts[keep[k + 1]]
		local d = p1.p - p0.p
		if d.Magnitude > 1e-4 then
			d = d.Unit
			local across = p0.across + p1.across
			across = if across.Magnitude > 1e-4 then across.Unit else p0.across
			local e0 = if k > 1 then past((p0.p - pts[keep[k - 1]].p).Unit, d, across) else 0
			local e1 = if k < #keep - 1 then past(d, (pts[keep[k + 2]].p - p1.p).Unit, across) else 0
			if dia then
				rod(b, name, look, p0.p, p1.p, dia, e0, e1)
			else
				block(b, name, look, p0.p, p1.p, w, h, across, e0, e1)
			end
		end
	end
end

-- The road's centerline from s0 to s1 (on its surface) as a polyline: the points there and every bend between (round a
-- loop, s0..s1 may run on past its start, as far as once round).
local function lineOf(b: any, s0: number, s1: number): { any }
	local hp = b.hp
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

-- Strips swept along the road from s0 to s1 (see emitBarrier: one block each per straight run of road, mitred round its
-- bends, following its climbs; where it climbs round a bend, laid as triangles, as the road's surface is there, so the
-- girders' sides meet without a step): each { name, look, x0, x1 (across), top, bottom (up from the road's surface) }.
local function sweep(b: any, s0: number, s1: number, strips: { any })
	if s1 - s0 < 0.1 or #strips == 0 then
		return
	end
	local line = lineOf(b, s0, s1)
	if #line < 2 then
		return
	end
	local list, lo, hi = {}, math.huge, -math.huge
	for _, st in strips do
		local x0, x1, top, bottom = st[3], st[4], st[5], st[6]
		if x1 - x0 > 0.01 and top - bottom > 0.01 then
			local size = Vector3.new(x1 - x0, top - bottom, 1)
			local p = newPart(st[1], st[2])
			p.Size = size
			table.insert(list, {
				base = p, x = (x0 + x1) / 2, y = (top + bottom) / 2, rot = CFrame.identity, size = size, axis = 3, yAxis = 2,
				thicken = false, tile = false, lo = x0, hi = x1, whole = true,
			})
			lo, hi = math.min(lo, x0), math.max(hi, x1)
		end
	end
	if #list == 0 then
		return
	end
	b.made += emitBarrier(b.parent, {
		strips = list, repeats = {}, lo = lo, hi = hi, width = hi - lo, length = 1, pullBack = 0, fixed = true, anyDepth = true,
	}, line, table.create(#line, 0), false, false)
end

-- The deck's girders (Deck Style) as strips for sweep, under the road (and its platform), Deck Depth deep, their tops a
-- little up into the road's slab: a box girder narrower than the deck; I-beams (flanges and a web) about every 7 studs
-- across; or a slab as wide as the deck. Under a road without a platform, a box girder or I-beams hang from a slab of
-- their own all across the deck (DECK_SLAB of Deck Depth deep, 0.5 to 1.5 studs), so nothing of the road (its bike and
-- emergency lanes) or its sidewalks shows from below as a thin sheet past them: the bridge's platform.
local function deckStrips(b: any, list: { any })
	local top, bottom = b.deckBottom + 0.1, b.girderBottom
	local lo, hi = -b.outer[-1], b.outer[1]
	local slab = if S.Platform then 0 else math.clamp(b.depth * DECK_SLAB, 0.5, 1.5)
	if S.DeckStyle == "Slab" or b.depth - slab < 0.25 then
		table.insert(list, { "BridgeDeck", "BridgeDeck", lo + 0.15, hi - 0.15, top, bottom })
		return
	end
	-- (the girders' tops half way up into that slab)
	local hang = top
	if slab > 0 then
		table.insert(list, { "BridgeDeck", "BridgeDeck", lo + 0.15, hi - 0.15, top, b.deckBottom - slab })
		hang = b.deckBottom - slab / 2
	end
	if S.DeckStyle == "I-Beams" then
		local count = math.max(2, math.floor(b.deckW / 7) + 1)
		local fw = math.clamp(0.35 * b.depth + 0.5, 0.6, 1.6)
		local ft = math.clamp(0.1 * b.depth, 0.15, 0.4)
		local web = math.clamp(0.1 * b.depth, 0.2, 0.5)
		for i = 0, count - 1 do
			local x = lo + 1.5 + (b.deckW - 3) * i / (count - 1)
			-- (a top flange of its own only under the road's slab: else within the deck's)
			if slab == 0 then
				table.insert(list, { "BridgeDeck", "BridgeDeck", x - fw / 2, x + fw / 2, top, b.deckBottom - ft })
			end
			table.insert(list, { "BridgeDeck", "BridgeDeck", x - web / 2, x + web / 2, math.min(hang, b.deckBottom - ft), bottom + ft })
			table.insert(list, { "BridgeDeck", "BridgeDeck", x - fw / 2, x + fw / 2, bottom + ft, bottom })
		end
	else
		local w = math.max(b.deckW * 0.7, 2)
		table.insert(list, { "BridgeDeck", "BridgeDeck", b.mid - w / 2, b.mid + w / 2, hang, bottom })
	end
end

-- The edge girders each side (see newBridge), from EDGE_TOP over the road down to the girders' bottom, as strips: where
-- a truss stands on the deck, cables and hangers hang it, an arch's ties run.
local function edgeStrips(b: any, list: { any }, name: string?, look: string?)
	for _, side in { 1, -1 } do
		local x0, x1 = side * b.xi[side], side * b.xo[side]
		table.insert(list, { name or "BridgeDeck", look or "BridgeDeck", math.min(x0, x1), math.max(x0, x1), EDGE_TOP, b.girderBottom })
	end
end

-- What stands along a railway bridge's deck from s0 to s1 (deck: { inner, kerb, walk, gaps }, see RailWorks): a kerb each side
-- of the track's bed, `inner` out from the middle, holding its ballast in; and with walk, a walkway outside that out to the
-- deck's edge, a railing along it. gaps[side]: the stretches { from, to } where that side has none (another track parts there).
local function trackDeck(b: any, deck: any, s0: number, s1: number)
	local floor, H = 0.15, 3.5
	for _, side in { 1, -1 } do
		local strips = {}
		local function add(name: string, look: string, x0: number, x1: number, top: number, bottom: number)
			table.insert(strips, { name, look, math.min(side * x0, side * x1), math.max(side * x0, side * x1), top, bottom })
		end
		add("BridgeDeck", "BridgeDeck", deck.inner, deck.inner + deck.kerb, 0.35, b.deckBottom - 0.1)
		local edge = b.outer[side]
		if deck.walk then
			add("BridgeDeck", "BridgeDeck", deck.inner + deck.kerb, edge - 0.02, floor, b.deckBottom - 0.1)
			add("BridgeRailing", "Steel", edge - 0.4, edge - 0.2, floor + H, floor + H - 0.2)
			add("BridgeRailing", "Steel", edge - 0.38, edge - 0.22, floor + H * 0.52, floor + H * 0.52 - 0.15)
		end
		-- (what's left of it outside the gaps)
		local runs, from = {}, s0
		local gaps = table.clone((deck.gaps and deck.gaps[side]) or {})
		table.sort(gaps, function(x: any, y: any): boolean
			return x[1] < y[1]
		end)
		for _, g in gaps do
			if g[1] > from + 0.5 and g[1] < s1 then
				table.insert(runs, { from, g[1] })
			end
			from = math.max(from, g[2])
		end
		if s1 > from + 0.5 then
			table.insert(runs, { from, s1 })
		end
		for _, run in runs do
			sweep(b, run[1], run[2], strips)
			if deck.walk then
				local count = math.max(math.round((run[2] - run[1] - 0.6) / 6), 1)
				for k = 0, count do
					local s = run[1] + 0.3 + (run[2] - run[1] - 0.6) * k / count
					local _, _, r = frameAt(b, s)
					local lean, x = leanOf(b, s), side * (edge - 0.3)
					block(b, "BridgeRailing", "Steel", at(b, s, x, floor + lean * x - 0.05), at(b, s, x, floor + H - 0.1 + lean * x), 0.25, 0.25, r)
				end
			end
		end
	end
end

-- Whether what stands so (list: see Stands) is in the way of what's under the bridge: 2, on a road or track there; 1, in what stands by
-- those (b.posts); 0, clear of both.
local function inWay(b: any, list: { any }): number
	local worst = 0
	for _, st in list do
		for _, U in b.under do
			if Stands.inWay(st, U) then
				return 2
			end
		end
		for _, post in if worst == 0 then b.posts else {} do
			if Stands.touch(st, post) then
				worst = 1
				break
			end
		end
	end
	return worst
end

-- Whether what fn(a bridge like b) builds near s along it would be in the way of what's under b (see inWay), or on a road in the place all
-- the same (its intersections' corners, say): it's built apart, and goes again. (Its piers stand where they're put then, whatever's there:
-- anywhere.)
local function meets(b: any, s: number, fn: (any) -> ()): number
	if #b.under == 0 and #b.posts == 0 then
		return 0
	end
	local t: any = setmetatable({
		parent = Instance.new("Model"), made = 0, ropes = if b.ropes then {} else nil, stands = {}, anywhere = true,
	}, { __index = b })
	fn(t)
	local list = Stands.ofBridge(t.parent)
	table.move(t.stands, 1, #t.stands, #list + 1, list)
	t.parent:Destroy()
	local worst = inWay(b, list)
	local deck = topAt(b, s) + b.deckBottom
	for _, st in if worst < 2 then list else {} do
		local c, n = math.cos(st[3]), math.sin(st[3])
		for _, k in { { 0, 0 }, { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } } do
			local x, z = st[4] * k[1], st[5] * k[2]
			local _, onRoad = ground(b, Vector3.new(st[1] + x * c + z * n, math.min(st[7], deck) - 0.05, st[2] - x * n + z * c), s)
			if onRoad then
				return 2
			end
		end
	end
	return worst
end

-- Where the towers (or an arch's feet) that would be at `list` along a bridge, in order, can stand clear of what's under it: as they are; or
-- moved out from its middle, or in toward it, all alike; or each by itself. By no more than `room`, none past lo or hi; one that's on a
-- road all the same stays where it is (b.blocked). build(t, s, i): builds the i-th at s, for t (see meets).
local function clearOf(b: any, list: { number }, lo: number, hi: number, room: number, build: (any, number, number) -> ()): { number }
	local known: { [string]: number } = {}
	local function at(i: number, s: number): number
		local key = string.format("%d %.3f", i, s)
		known[key] = known[key] or meets(b, s, function(t: any)
			build(t, s, i)
		end)
		return known[key]
	end
	local n = #list
	local mid, half = (list[1] + list[n]) / 2, (list[n] - list[1]) / 2
	local tries = 2 * math.floor(math.max(room, 0) / 2)
	local function step(try: number): number
		return (if try % 2 == 1 then 2 else -2) * math.ceil(try / 2)
	end
	-- (the nearest place for one, by itself)
	local function near(i: number, most: number): number?
		for try = 0, tries do
			local s = list[i] + step(try)
			if s >= lo and s <= hi and at(i, s) <= most then
				return s
			end
		end
		return nil
	end
	-- (clear of everything; else of the roads and tracks at least)
	for most = 0, 1 do
		for try = 0, if n > 1 then tries else 0 do
			local out, ok = {}, true
			for i, s in list do
				out[i] = if try == 0 then s else mid + (s - mid) * (half + step(try)) / half
				ok = ok and out[i] >= lo and out[i] <= hi and at(i, out[i]) <= most
			end
			if ok then
				return out
			end
		end
		local out, ok = {}, true
		for i in list do
			out[i] = near(i, most)
			ok = ok and out[i] ~= nil
		end
		if ok then
			return out
		end
	end
	local out = {}
	for i, s in list do
		local found = near(i, 1)
		out[i] = found or s
		b.blocked += if found then 0 else 1
	end
	return out
end

-- Where a pier's columns can stand near s (its top topRel up from the road's surface): moved along the road by up to
-- `room` either way (never past lo..hi) off any road under it, and clear of what stands there (b.posts: masts, signals, other
-- bridges' piers). feet: each column's footing, { x = its middle across, ax, az = half its width across and along the road }, the
-- ground looked for under its corners and middle. cap (optional): what's across their tops, { wide, along, deep }: over a track, that
-- clears its trains, if there's a place where it does. Returns where, and the lowest ground under each column; nil where nothing is
-- clear, or there's no ground (or the road is on it). (b.anywhere: right there, whatever it's on: see meets)
local function pierSite(b: any, s: number, feet: { any }, topRel: number, lo: number, hi: number, room: number, cap: any?): (number?, { number }?)
	local second: number?, below: { number }? = nil, nil
	for try = 0, 2 * math.floor(room / 2) do
		local s2 = s + (if try % 2 == 1 then 1 else -1) * 2 * math.ceil(try / 2)
		if s2 >= lo - 1e-6 and s2 <= hi + 1e-6 then
			local p, f, r = frameAt(b, s2)
			local k = leanOf(b, s2)
			local grounds, ok = {}, true
			for i, foot in feet do
				local low = math.huge
				for _, c in { { 0, 0 }, { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } } do
					local q = p + r * (foot.x + c[1] * foot.ax) + f * (c[2] * foot.az)
						+ Vector3.new(0, topRel - 0.05 + k * (foot.x + c[1] * foot.ax), 0)
					local g, onRoad = ground(b, q, s2)
					if not g or (onRoad and not b.anywhere) or p.Y + topRel + k * foot.x - g < 0.5 then
						ok = false
						break
					end
					low = math.min(low, g)
				end
				if ok and not b.anywhere then
					ok = inWay(b, { Stands.new(p + r * foot.x, r, foot.ax, foot.az, low, p.Y + topRel) }) == 0
				end
				if not ok then
					break
				end
				grounds[i] = low
			end
			local low = false
			if ok and cap and not b.anywhere then
				local top = p.Y + topRel + k * b.mid
				local st = Stands.new(p + r * b.mid, r, cap.wide / 2, cap.along / 2, top - cap.deep - math.abs(k) * cap.wide / 2, top)
				for _, way in b.trains do
					low = low or Stands.inWay(st, way)
				end
			end
			if ok and not low then
				return s2, grounds
			elseif ok and not second then
				second, below = s2, grounds
			end
		end
	end
	return second, below
end

-- A pier (Pier Style, Pier Width) near s under the deck, its top topRel up from the road's surface, down to the ground:
-- a column under a cap as wide as the deck (Hammerhead), two square or round ones under a cap (Twin / Round Columns), or
-- a wall; each on a footing. Moved by up to `room` (within lo..hi) off a road under it; left out if none is clear.
local function pier(b: any, s: number, topRel: number, lo: number, hi: number, room: number)
	Config.rest()
	local style = S.PierStyle
	if style == "None" then
		return
	end
	local w = math.max(S.PierWidth, 0.5)
	local spread = math.max(b.deckW / 2 - w / 2 - 1, w * 0.75)
	local wallW = math.max(b.deckW * 0.85, w)
	local across = if style == "Hammerhead" then w * 1.5 elseif style == "Wall" then wallW else w
	local xs: { number } = if style == "Twin Columns" or style == "Round Columns" then { b.mid - spread, b.mid + spread } else { b.mid }
	local feet = {}
	for i, x in xs do
		feet[i] = { x = x, ax = across / 2 + 0.75, az = w / 2 + 0.75 }
	end
	local capDepth = math.clamp(w * 0.5, 1.5, 3)
	local capW = if style == "Hammerhead" then b.deckW * 0.9 else 2 * spread + w + 1
	local site, grounds = pierSite(b, s, feet, topRel, lo, hi, room,
		if style == "Wall" then nil else { wide = capW, along = w + 0.5, deep = capDepth })
	if not site or not grounds then
		return
	end
	local p, f, r = frameAt(b, site)
	-- (under a leaning deck: its cap leaning with it, each column up to that)
	local lean = leanOf(b, site)
	local top = p.Y + topRel
	local function post(x: number, bottom: number, colTop: number, wide: number, along: number, round: boolean?)
		local q = p + r * x
		local a, c = Vector3.new(q.X, bottom, q.Z), Vector3.new(q.X, colTop, q.Z)
		if round then
			rod(b, "BridgePier", "Pier", a, c, wide)
		else
			block(b, "BridgePier", "Pier", a, c, wide, along, r)
		end
	end
	if style == "Wall" then
		local g = grounds[1]
		local low = top + lean * b.mid - math.abs(lean) * wallW / 2
		post(b.mid, g - 1, low, wallW, w)
		leanWedge(b, "BridgePier", "Pier", p + r * b.mid, low, lean, wallW, w, r)
		post(b.mid, g - 1, g + 0.5, wallW + 1.5, w + 1.5)
		return
	end
	local c0 = p + r * (b.mid - capW / 2) + Vector3.new(0, topRel - capDepth / 2 + lean * (b.mid - capW / 2), 0)
	local c1 = p + r * (b.mid + capW / 2) + Vector3.new(0, topRel - capDepth / 2 + lean * (b.mid + capW / 2), 0)
	block(b, "BridgePier", "Pier", c0, c1, w + 0.5, capDepth, f)
	for i, x in xs do
		-- (under a leaning cap, to its lower side there and a wedge on that; a round one up into it)
		local round = style == "Round Columns"
		local skew = math.abs(lean) * across / 2
		local colTop = top - capDepth + 0.05 + lean * x + (if round then math.min(skew, capDepth / 2 - 0.05) else -skew)
		local bottom = grounds[i] - 1
		if colTop - bottom >= 1 then
			post(x, bottom, colTop, across, w, round)
			if not round then
				leanWedge(b, "BridgePier", "Pier", p + r * x, colTop, lean, across, w, r)
			end
			post(x, bottom, grounds[i] + 0.5, across + 1.5, w + 1.5)
		end
	end
end

-- Piers every Pier Spacing (evenly) between s0 and s1, each moved up to 40% of the way to the next off a road under it.
local function piersAlong(b: any, s0: number, s1: number, topRel: number)
	if S.PierStyle == "None" or s1 - s0 < 1 then
		return
	end
	local count = math.max(0, math.ceil((s1 - s0) / math.max(S.PierSpacing, 8)) - 1)
	local step = (s1 - s0) / (count + 1)
	for k = 1, count do
		pier(b, s0 + step * k, topRel, s0 + 6, s1 - 6, step * 0.4)
	end
end

-- A solid pier across x0..x1 at s (along studs thick along the road), from topRel up from the road's surface down to
-- the lowest ground under it (an arch's, a viaduct's: it can't move).
local function solidPier(b: any, s: number, topRel: number, x0: number, x1: number, along: number)
	local p, _, r = frameAt(b, s)
	local top = p.Y + topRel
	local low = math.huge
	for _, x in { x0 + 0.5, (x0 + x1) / 2, x1 - 0.5 } do
		local g = ground(b, p + r * x + Vector3.new(0, topRel - 0.05, 0), s)
		if g then
			low = math.min(low, g)
		end
	end
	if low == math.huge or top - low < 0.5 then
		return
	end
	local q = p + r * ((x0 + x1) / 2)
	block(b, "BridgePier", "Pier", Vector3.new(q.X, low - 1, q.Z), Vector3.new(q.X, top, q.Z), x1 - x0, along, r)
end

-- Whether a solid pier like that would stand on a road or track under the bridge, or in what stands there (b.posts).
local function pierMeets(b: any, s: number, topRel: number, x0: number, x1: number, along: number): boolean
	local p, f, r = frameAt(b, s)
	for k = 0, 4 do
		for _, d in { -along / 2 - 0.3, 0, along / 2 + 0.3 } do
			local g, onRoad = ground(b, p + r * (x0 + (x1 - x0) * k / 4) + f * d + Vector3.new(0, topRel - 0.05, 0), s)
			if g and onRoad then
				return true
			end
		end
	end
	return inWay(b, { Stands.new(p + r * ((x0 + x1) / 2), r, (x1 - x0) / 2, along / 2, p.Y + topRel - DROP, p.Y + topRel) }) > 0
end

-- s moved d along the road: round a loop as far as it likes, else no further than its ends.
local function alongRoad(b: any, s: number, d: number): number
	return if b.hp.closed then s + d else math.clamp(s + d, 0, b.hp.total)
end

-- An abutment where the bridge ends at s (dir: the way the bridge runs on from it): a block under the deck's end, from
-- a stud past it to 3 in, a little wider than the deck, from under the road down to the ground; none where a road is
-- under it.
local function abutment(b: any, s: number, dir: number)
	local c = alongRoad(b, s, dir)
	local p, _, r = frameAt(b, c)
	local q = p + r * b.mid
	-- (up to the lower side of a leaning deck, a wedge on it to the rest)
	local lean, wide = leanOf(b, c), b.deckW + 0.4
	local top = p.Y + b.deckBottom + lean * b.mid - math.abs(lean) * wide / 2
	local g, onRoad = ground(b, Vector3.new(q.X, top - 0.05, q.Z), c)
	if not g or onRoad or top - g < 0.3 then
		return
	end
	block(b, "BridgeAbutment", "Pier", Vector3.new(q.X, g - 1, q.Z), Vector3.new(q.X, top, q.Z), wide, 4, r)
	leanWedge(b, "BridgeAbutment", "Pier", q, top, lean, wide, 4, r)
end

-- Beam: girders under the deck on piers.
local function beam(b: any, s0: number, s1: number)
	local strips = {}
	deckStrips(b, strips)
	sweep(b, s0, s1, strips)
	piersAlong(b, s0, s1, b.girderBottom)
end

-- A truss's members, panel by panel (n of them, an even number): through the points full(k) (the chord at the deck, k =
-- 0..n) and short(k) (the other chord: k = 1..n-1; a Warren truss's at the panels' middles, k = 0..n-1). Warren:
-- diagonals alternating, no verticals; Warren With Verticals: verticals too; Pratt: verticals, diagonals sloping down
-- toward the middle; Howe: verticals, diagonals sloping up toward it (the last three with sloping end posts). Returns the
-- other chord's points in order, and the members (pairs of points).
local function trussMembers(n: number, full: (number) -> any, short: (number) -> any, pattern: string): ({ any }, { any })
	local chord, members = {}, {}
	if pattern == "Warren" then
		for k = 0, n - 1 do
			table.insert(chord, short(k))
			table.insert(members, { full(k), short(k) })
			table.insert(members, { short(k), full(k + 1) })
		end
		return chord, members
	end
	for k = 1, n - 1 do
		table.insert(chord, short(k))
		table.insert(members, { full(k), short(k) })
	end
	table.insert(members, { full(0), short(1) })
	table.insert(members, { short(n - 1), full(n) })
	for k = 1, n - 2 do
		local left = k < n / 2
		local up: boolean
		if pattern == "Pratt" then
			up = not left
		elseif pattern == "Howe" then
			up = left
		else
			up = k % 2 == 0
		end
		-- (up: from the chord at the deck at k to the other at k + 1)
		table.insert(members, if up then { full(k), short(k + 1) } else { short(k), full(k + 1) })
	end
	return chord, members
end

-- A truss span from s = a to c each side of the deck (deck: under it, inside its edges), heightOf(s) tall there, in
-- panels about Panel Length long (or `panels` of them), members Member Width thick: the chord at the deck is the edge
-- girder beside it (or under it, a chain of its own). Across between the two trusses: struts over the deck at the other
-- chord's points where they clear traffic (braced), or under a deck truss floor beams and struts along its bottom (none
-- at its start where it follows on from another span: joined, that span's last floor beam is there).
local function trussSpan(b: any, a: number, c: number, deck: boolean, heightOf: (number) -> number, braced: boolean, panels: number?, joined: boolean?)
	local L = c - a
	local n = panels or math.max(2, math.round(L / math.max(S.TrussPanel, 2)))
	if n % 2 == 1 then
		n += 1
	end
	local mw = math.max(S.MemberWidth, 0.2)
	local pattern = S.TrussPattern
	local function sAt(k: number): number
		return a + L * k / n
	end
	local fullY = if deck then b.deckBottom - mw * 0.65 else EDGE_TOP - mw * 0.5
	local nodes = {}
	for _, side in { 1, -1 } do
		local x = if deck then b.mid + side * math.max(b.deckW / 2 - 1.5, 1) else side * b.xc[side]
		local function node(s: number, y: number): any
			local _, _, r = frameAt(b, s)
			return { p = at(b, s, x, y), across = r, s = s }
		end
		local function full(k: number): any
			return node(sAt(k), fullY)
		end
		local function short(k: number): any
			local s = if pattern == "Warren" then sAt(k + 0.5) else sAt(k)
			local h = heightOf(s)
			return node(s, if deck then b.deckBottom - h + mw * 0.65 else h - mw * 0.65)
		end
		local chord, members = trussMembers(n, full, short, pattern)
		chain(b, "BridgeTruss", "Steel", chord, mw * 1.3, mw * 1.3)
		for _, m in members do
			block(b, "BridgeTruss", "Steel", m[1].p, m[2].p, mw, mw, m[1].across, mw * 0.3, mw * 0.3)
		end
		local fulls = {}
		for k = 0, n do
			table.insert(fulls, full(k))
		end
		if deck then
			chain(b, "BridgeTruss", "Steel", fulls, mw * 1.3, mw * 1.3)
		end
		nodes[side] = { chord = chord, fulls = fulls }
	end
	local function strut(p: any, q: any, w: number)
		block(b, "BridgeBracing", "Steel", p.p, q.p, w, w, Vector3.yAxis)
	end
	if deck then
		for k, p in nodes[-1].fulls do
			if k > 1 or not joined then
				strut(p, nodes[1].fulls[k], mw)
			end
		end
		for k, p in nodes[-1].chord do
			strut(p, nodes[1].chord[k], mw * 0.8)
		end
	elseif braced then
		local clear = headroom()
		for k, p in nodes[-1].chord do
			if heightOf(p.s) - mw * 1.3 >= clear then
				strut(p, nodes[1].chord[k], mw)
			end
		end
	end
end

-- How many spans, about `ideal`, a bridge from s0 to s1 has: that many, or a few more or fewer where one of the piers between them would stand
-- in the way of what's under it (bad(s, c): whether one at s would, c apart); as near as can be, where one always does. least: the shortest a
-- span may be. Returns that, and how many of those piers still do.
local function spansFor(s0: number, s1: number, ideal: number, least: number, bad: (number, number) -> boolean): (number, number)
	local L = s1 - s0
	local best, fewest = ideal, math.huge
	for try = 0, 2 * math.clamp(math.ceil(ideal * 0.4), 1, 6) do
		local count = ideal + (if try % 2 == 1 then 1 else -1) * math.ceil(try / 2)
		if fewest > 0 and count >= 1 and (count == ideal or L / count >= least) then
			local n = 0
			for i = 1, count - 1 do
				n += if bad(s0 + L * i / count, L / count) then 1 else 0
			end
			if n < fewest then
				best, fewest = count, n
			end
		end
	end
	return best, fewest
end

-- Truss: a truss span between each two piers (one span with Pier Style None); a few more or fewer where one would stand on a road.
local function truss(b: any, s0: number, s1: number)
	local deck = S.TrussPosition == "Deck"
	local L = s1 - s0
	-- (under a deck truss, up to its chord at the deck)
	local top = if deck then b.deckBottom - math.max(S.MemberWidth, 0.2) * 1.3 else b.girderBottom
	local count = if S.PierStyle == "None"
		then 1
		else spansFor(s0, s1, math.max(1, math.round(L / math.max(S.PierSpacing, 8))), 16, function(s: number): boolean
			return meets(b, s, function(t: any)
				pier(t, s, top, s, s, 0)
			end) > 0
		end)
	if not deck then
		local strips = {}
		deckStrips(b, strips)
		edgeStrips(b, strips, "BridgeTruss", "Steel")
		sweep(b, s0, s1, strips)
	end
	local H = math.max(S.TrussHeight, 3)
	local function height(): number
		return H
	end
	for i = 1, count do
		local a, c = s0 + L * (i - 1) / count, s0 + L * i / count
		trussSpan(b, a, c, deck, height, S.TrussPosition == "Through", nil, i > 1)
		if i > 1 then
			pier(b, a, top, a, a, 0)
		end
	end
end

-- Cantilever: one truss the bridge's length, Truss Height at its ends and over the middle of its main span, rising to
-- Cantilever Height over two main piers (on panel points, Main Span apart; the nearest where neither would stand on a road): straight up
-- from each end to them, and down from them over a cantilever arm 35% of the main span long each way.
local function cantilever(b: any, s0: number, s1: number)
	local L = s1 - s0
	local deck = S.TrussPosition == "Deck"
	local n = math.max(4, math.round(L / math.max(S.TrussPanel, 2)))
	if n % 2 == 1 then
		n += 1
	end
	local step = L / n
	local share = math.clamp(S.MainSpan, 20, 90) / 100
	local lo = math.max(S.TrussHeight, 3)
	local hi = math.max(S.CantileverHeight, lo + 2)
	local top = if deck then b.deckBottom - hi else b.girderBottom
	local k1 = math.clamp(math.round(n * (1 - share) / 2), 1, n / 2 - 1)
	local set = k1
	local function clear(s: number): boolean
		return meets(b, s, function(t: any)
			pier(t, s, top, s, s, 0)
		end) == 0
	end
	for try = 0, math.ceil(0.8 * set) do
		local k = set + (if try % 2 == 1 then 1 else -1) * math.ceil(try / 2)
		if k >= 1 and k <= n / 2 - 1 and clear(s0 + step * k) and clear(s1 - step * k) then
			k1 = k
			break
		end
	end
	local t1, t2 = s0 + step * k1, s1 - step * k1
	local arm = math.max(0.35 * (t2 - t1), step)
	local function heightOf(s: number): number
		if s <= t1 then
			return lo + (hi - lo) * math.clamp((s - s0) / (t1 - s0), 0, 1)
		elseif s >= t2 then
			return lo + (hi - lo) * math.clamp((s1 - s) / (s1 - t2), 0, 1)
		end
		return math.max(lo, hi - (hi - lo) * math.min(s - t1, t2 - s) / arm)
	end
	if not deck then
		local strips = {}
		deckStrips(b, strips)
		edgeStrips(b, strips, "BridgeTruss", "Steel")
		sweep(b, s0, s1, strips)
	end
	trussSpan(b, s0, s1, deck, heightOf, not deck, n)
	for _, t in { t1, t2 } do
		pier(b, t, top, t, t, 0)
	end
end

-- Viaduct: a stone arch between every two piers (Pier Spacing apart, Pier Width thick): a barrel as wide as the deck,
-- semicircular (or Arch Rise high) under a cornice along the deck, Arch Thickness deep, the spandrels over it filled
-- solid up to the cornice; all in the piers' look. A few arches more or fewer where one of its piers would stand on a road; where one
-- always would, that one moved along, or left out, one wider arch over the road, no higher than the rest.
local function viaduct(b: any, s0: number, s1: number)
	local L = s1 - s0
	local pt = math.max(S.PierWidth, 2)
	local ad = math.max(S.ArchWidth, 0.5)
	local bw = math.max(b.deckW - 0.6, 1)
	local cornice = b.deckBottom - 0.8
	-- (how far out from its face, at s, the arches on a pier come down as low as the road there, the piers c apart: they stand there too)
	local function flank(s: number, c: number): (number, number?)
		local p, _, r = frameAt(b, s)
		local q = p + r * b.mid
		local g = ground(b, Vector3.new(q.X, p.Y + cornice, q.Z), s)
		local cl = c - pt
		local h = if S.ArchRise > 0 then math.min(S.ArchRise, cl / 2) else cl / 2
		local foot = p.Y + cornice - ad - h
		if not g or cl <= 2 or foot >= g + 0.8 then
			return 0, g
		end
		local R = (cl * cl / 4 + h * h) / (2 * h)
		local K = math.clamp(math.round(cl / 4), 6, 24)
		local y0 = foot
		for j = 1, K // 2 do
			local d = cl * j / K
			local y = foot + h - R + math.sqrt(math.max(R * R - (cl / 2 - d) ^ 2, 0))
			if y >= g + 0.8 then
				return d - cl / K * (y - g - 0.8) / math.max(y - y0, 1e-6), g
			end
			y0 = y
		end
		return cl / 2, g
	end
	local function bad(s: number, c: number): boolean
		return pierMeets(b, s, cornice + 0.4, b.mid - bw / 2 - 0.15, b.mid + bw / 2 + 0.15, pt + 2 * flank(s, c))
	end
	local short = math.max(8, pt + 4)
	local count, still = spansFor(s0, s1, math.max(1, math.round(L / math.max(S.PierSpacing, 8))), short, bad)
	local c = L / count
	short = math.min(short, c)
	-- (its piers, along it: evenly; else each that's in the way as near by as it isn't)
	local piers = {}
	for i = 1, count - 1 do
		local s = s0 + c * i
		local before, after = piers[#piers] or s0, s + c
		for try = 0, if still == 0 then 0 else 2 * math.floor(0.4 * c) do
			local at = s + (if try % 2 == 1 then 1 else -1) * math.ceil(try / 2)
			if still == 0 or (at - before > short - 0.01 and after - at > short - 0.01 and not bad(at, c)) then
				table.insert(piers, at)
				break
			end
		end
	end
	local n = #piers + 1
	piers[0], piers[n] = s0, s1
	sweep(b, s0, s1, { { "BridgeDeck", "Pier", -b.outer[-1] - 0.3, b.outer[1] + 0.3, b.deckBottom + 0.1, cornice } })
	-- (where the arches either side of s come down, `along` past it)
	local function comesDown(s: number, along: number)
		local out, g = flank(s, c)
		if g and out > 0 then
			local p, _, r = frameAt(b, s)
			table.insert(b.stands, Stands.new(p + r * b.mid, r, bw / 2 + 0.15, along + out, g - 1, g + 1))
		end
	end
	for i = 1, n - 1 do
		solidPier(b, piers[i], cornice + 0.4, b.mid - bw / 2 - 0.15, b.mid + bw / 2 + 0.15, pt)
		comesDown(piers[i], pt / 2)
	end
	comesDown(s0 + 3, 0)
	comesDown(s1 - 3, 0)
	for i = 1, n do
		local a = piers[i - 1] + (if i == 1 then 3 else pt / 2)
		local e = piers[i] - (if i == n then 3 else pt / 2)
		local cl = e - a
		if cl > 2 then
			local m = (a + e) / 2
			local yci = topAt(b, m) + cornice - ad
			local h = if S.ArchRise > 0 then math.min(S.ArchRise, cl / 2) else cl / 2
			-- (a wider one, no taller than the rest, and up off the road it's over; so where one would come down on a road at the bridge's end)
			local up = piers[i] - piers[i - 1] > c + 0.01
			for _, s in { if i == 1 then a else false, if i == n then e else false } do
				up = up or (s ~= false and pierMeets(b, s :: any, cornice + 0.4, b.mid - bw / 2 - 0.15, b.mid + bw / 2 + 0.15, 1 + 2 * flank(s :: any, c)))
			end
			if up then
				local low = -math.huge
				for _, s in { a, e } do
					local _, g = flank(s, c)
					low = math.max(low, g or low)
				end
				h = math.min(h, math.max(c - pt, 2) / 2, math.max(yci - low - 5, 3))
			end
			local R = (cl * cl / 4 + h * h) / (2 * h)
			local cy = yci - R
			-- the underside's height at s (a circle through both springings and the crown)
			local function under(s: number): number
				local dx = s - m
				return cy + math.sqrt(math.max(R * R - dx * dx, 0))
			end
			-- (what stands under it - a signal, a mast - stands clear of it as high as that is: either side of it, a few studs of its height at a
			-- time; well over a road under it, that's none of these)
			for _, side in { -1, 1 } do
				local foot, face = 0, m + side * cl / 2
				local p, _, r = frameAt(b, face)
				local g = ground(b, Vector3.new(p.X + r.X * b.mid, p.Y + cornice, p.Z + r.Z * b.mid), face)
				foot = math.max((g or yci - h) + 9.2, yci - h)
				while foot < yci - 0.5 do
					local top = math.min(foot + 4, yci)
					local far = cl / 2 - math.sqrt(math.max(R * R - (top - cy) ^ 2, 0))
					if far > 0.2 then
						local q, _, rq = frameAt(b, face - side * far / 2)
						table.insert(b.stands, Stands.new(q + rq * b.mid, rq, bw / 2 + 0.15, far / 2, foot, top))
					end
					foot = top
				end
			end
			local K = math.clamp(math.round(cl / 4), 6, 24)
			local pts, ext = {}, {}
			for j = 0, K do
				local s = a + cl * j / K
				local _, _, r = frameAt(b, s)
				pts[j + 1] = { p = atY(b, s, b.mid, under(s) + ad / 2), across = r, s = s }
				ext[j + 1] = under(s) + ad
			end
			chain(b, "BridgeArch", "Pier", pts, bw, ad)
			-- the spandrel over the ring, up into the cornice, a hair wider: blocks over as many of the ring's pieces as
			-- stay within 60% of its depth of one another (a block's bottom never showing under the ring); over a steeper
			-- piece, a wedge on it up to its higher end, the block on that
			local j = 1
			while j <= K do
				local k, lo, hi = j, math.min(ext[j], ext[j + 1]), math.max(ext[j], ext[j + 1])
				while k < K do
					local lo2, hi2 = math.min(lo, ext[k + 2]), math.max(hi, ext[k + 2])
					if hi2 - lo2 > 0.6 * ad or pts[k + 2].s - pts[j].s > 24 then
						break
					end
					lo, hi, k = lo2, hi2, k + 1
				end
				local sa, sb = pts[j].s, pts[k + 1].s
				local sm = (sa + sb) / 2
				local bottom = lo - 0.05
				if hi - lo > 0.6 * ad then
					local low, high = j, k + 1
					if ext[j] > ext[k + 1] then
						low, high = k + 1, j
					end
					wedgeOver(b, "BridgeArch", "Pier", atY(b, pts[low].s, b.mid, ext[low]), atY(b, pts[high].s, b.mid, ext[high]),
						bw + 0.1)
					bottom = hi - 0.02
				end
				local q0 = atY(b, sm, b.mid, bottom)
				local q1 = atY(b, sm, b.mid, topAt(b, sm) + cornice + 0.4)
				local _, _, r = frameAt(b, sm)
				block(b, "BridgeArch", "Pier", q0, q1, bw + 0.1, sb - sa, r)
				j = k + 1
			end
		end
	end
end

-- Arch: over the middle Main Span of the bridge (Arch Style; Viaduct: see viaduct), the rest on piers. Ribs Arch
-- Thickness thick, as parabolas: Through and Tied over the deck (Arch Rise high over it; 0: a fifth of the span) in line
-- with its edge girders, hangers down to them every Hanger Spacing, a Through arch's feet below the deck (columns up to
-- it where under it) on wide piers, a Tied arch's on the deck; Deck: under the deck, its crown up under the girders, its
-- feet on the ground (or Arch Rise below the crown, on blocks down to it), columns up to the deck. Braced between the
-- ribs where that clears traffic (under the deck, always). A little longer or shorter where its feet would stand on a road (see clearOf).
local function arch(b: any, s0: number, s1: number)
	local style = S.ArchStyle
	if style == "Viaduct" then
		viaduct(b, s0, s1)
		return
	end
	local L = s1 - s0
	local share = math.clamp(S.MainSpan, 20, 100) / 100
	local a0, a1 = s0 + L * (1 - share) / 2, s1 - L * (1 - share) / 2
	if a1 - a0 < 24 then
		beam(b, s0, s1)
		return
	end
	local deck = style == "Deck"
	local ad = math.max(S.ArchWidth, 0.5)
	local xr: { [number]: number } = {}
	local along = math.max(S.PierWidth, ad * 2)
	if deck then
		local half = math.max(b.deckW / 2 - 2.5, 1.5)
		xr[1], xr[-1] = b.mid + half, b.mid - half
	else
		xr[1], xr[-1] = b.xc[1], -b.xc[-1]
	end
	local x0, x1 = xr[-1] - ad, xr[1] + ad
	-- (a deck arch's rib at its foot, at s, to where it's well over what runs under it, on the way `dir` to its crown, `half` a span off: it
	-- stands there too)
	local function rib(b: any, s: number, dir: number, half: number, side: number, y: number, crown: number)
		local far = half * (1 - math.sqrt(math.clamp(1 - 9 / math.max(crown - y, 0.1), 0, 1)))
		local _, _, r = frameAt(b, s + dir * far / 2)
		table.insert(b.stands, Stands.new(atY(b, s + dir * far / 2, xr[side], y), r, ad / 2, (far + ad) / 2, y - 0.5, y + 9))
	end
	-- where one of its feet stands under rib `side` at s, its crown at height `crown`: how high, and the ground there
	local function footAt(b: any, s: number, side: number, crown: number, span: number): (number, number?, any)
		local q = atY(b, s, xr[side], 0)
		local g = ground(b, Vector3.new(q.X, topAt(b, s) + b.girderBottom - 0.1, q.Z), s)
		return (if S.ArchRise > 0 then crown - S.ArchRise elseif g and g < crown - 4 then g + 0.3 else crown - 0.25 * span), g, q
	end
	do
		local at0, at1 = a0, a1
		local crown = topAt(b, (at0 + at1) / 2) + b.girderBottom - ad * 0.65
		local room = 0.5 * math.min((at1 - at0) / 2, math.max(at0 - s0, 12))
		local held = clearOf(b, { at0, at1 }, s0, s1, room, function(t: any, s: number, i: number)
			if not deck then
				solidPier(t, s, b.girderBottom, x0, x1, along)
				return
			end
			for _, side in { 1, -1 } do
				local y, g, q = footAt(t, s, side, crown, at1 - at0)
				rib(t, s, if i == 1 then 1 else -1, (at1 - at0) / 2, side, y, crown)
				if g and y - g > 0.5 then
					block(t, "BridgePier", "Pier", Vector3.new(q.X, g - 1, q.Z), Vector3.new(q.X, y + ad * 0.4, q.Z), ad * 1.6, ad * 2,
						(select(3, frameAt(t, s))))
				end
			end
			pier(t, s, b.girderBottom, s, s, 0)
		end)
		a0, a1 = held[1], held[2]
	end
	local strips = {}
	deckStrips(b, strips)
	sweep(b, s0, s1, strips)
	piersAlong(b, s0, a0, b.girderBottom)
	piersAlong(b, a1, s1, b.girderBottom)
	local span = a1 - a0
	local m = (a0 + a1) / 2
	local K = math.max(8, math.round(span / math.max(S.HangerSpacing, 2)))
	local yc: number
	-- each rib's feet: their heights (world), per side
	local feet: { [number]: { number } } = {}
	if deck then
		yc = topAt(b, m) + b.girderBottom - ad * 0.65
		for _, side in { 1, -1 } do
			feet[side] = {}
			for i, s in { a0, a1 } do
				local y, g, q = footAt(b, s, side, yc, span)
				feet[side][i] = y
				rib(b, s, if i == 1 then 1 else -1, span / 2, side, y, yc)
				-- (on a block down to the ground, where it stands over it)
				if g and y - g > 0.5 then
					block(b, "BridgePier", "Pier", Vector3.new(q.X, g - 1, q.Z), Vector3.new(q.X, y + ad * 0.4, q.Z), ad * 1.6,
						ad * 2, (select(3, frameAt(b, s))))
				end
			end
		end
		pier(b, a0, b.girderBottom, a0, a0, 0)
		pier(b, a1, b.girderBottom, a1, a1, 0)
	else
		local e = {}
		edgeStrips(b, e)
		sweep(b, a0, a1, e)
		local R = if S.ArchRise > 0 then S.ArchRise else math.clamp(0.2 * span, 14, 150)
		yc = topAt(b, m) + R
		for _, side in { 1, -1 } do
			feet[side] = {}
			for i, s in { a0, a1 } do
				local y = topAt(b, s) + (if style == "Tied" then EDGE_TOP else b.girderBottom - 0.35 * R)
				if style ~= "Tied" then
					local q = atY(b, s, xr[side], 0)
					local g = ground(b, Vector3.new(q.X, topAt(b, s) + b.girderBottom - 0.1, q.Z), s)
					if g and g + 0.3 > y then
						y = g + 0.3
					end
				end
				feet[side][i] = y
			end
		end
		solidPier(b, a0, b.girderBottom, x0, x1, along)
		solidPier(b, a1, b.girderBottom, x0, x1, along)
	end
	local hanger = math.max(S.HangerThickness, 0.1)
	local ribs = {}
	for _, side in { 1, -1 } do
		local x = xr[side]
		local ya, yb = feet[side][1], feet[side][2]
		local function y(s: number): number
			return ya * (s - m) * (s - a1) / ((a0 - m) * (a0 - a1)) + yc * (s - a0) * (s - a1) / ((m - a0) * (m - a1))
				+ yb * (s - a0) * (s - m) / ((a1 - a0) * (a1 - m))
		end
		local pts = {}
		for j = 0, K do
			local s = a0 + span * j / K
			local _, _, r = frameAt(b, s)
			pts[j + 1] = { p = atY(b, s, x, y(s)), across = r, s = s, y = y(s) }
		end
		ribs[side] = pts
		chain(b, "BridgeArch", "Steel", pts, ad, ad * 1.3)
		for j = 2, K do
			local pt = pts[j]
			local top = topAt(b, pt.s)
			local bottom, upper = pt.y - ad * 0.65, pt.y + ad * 0.65
			if not deck and bottom > top + EDGE_TOP + 0.8 then
				rod(b, "BridgeHanger", "Cable", atY(b, pt.s, x, bottom + 0.2), at(b, pt.s, x, EDGE_TOP - 0.2), hanger)
			elseif upper < top + b.girderBottom - 0.5 then
				block(b, "BridgeArch", "Steel", atY(b, pt.s, x, upper - 0.2), at(b, pt.s, x, b.girderBottom + 0.1), ad * 0.6, ad * 0.6,
					pt.across)
			end
		end
	end
	local clear = headroom()
	for j = 3, K - 1, 2 do
		local p, q = ribs[-1][j], ribs[1][j]
		local top = topAt(b, p.s)
		local over = math.min(p.y, q.y) - ad * 0.65 >= top + clear
		local under = math.max(p.y, q.y) + ad * 0.65 < top + b.girderBottom - 1
		if over or under then
			block(b, "BridgeBracing", "Steel", p.p, q.p, ad * 0.5, ad * 0.5, Vector3.yAxis)
		end
	end
end

-- A tower (or an H-frame pylon) at s: a leg each side outside the edge girders, from the ground up to H over the road,
-- cross beams under the deck (the deck on it) and every 40 studs under that; over traffic (clear of it), by style
-- (Tower Style): Portal, a beam at the top and one halfway up where it's tall; Art Deco, the legs narrowing in two steps
-- over the deck, struts at the top and at quarters of the way up from over traffic (as the Golden Gate's); X-Braced, X's
-- between the legs from over traffic up to a beam at the top, each about as tall as the legs are apart (as the Akashi
-- Kaikyo's); Twin Masts, none (two masts standing free over the deck). Returns its top's height (world) and its legs'
-- middles across.
local function hTower(b: any, s: number, H: number, style: string?): (number, { [number]: number })
	local tw = math.max(S.TowerWidth, 1)
	local p, f, r = frameAt(b, s)
	local top = p.Y + H
	local legX = { [1] = b.xo[1] + 0.3 + tw / 2, [-1] = -(b.xo[-1] + 0.3 + tw / 2) }
	local under = p.Y + b.girderBottom
	local clearTop = p.Y + headroom() + 2
	local free = (top - 3) - clearTop
	local stepped = style == "Art Deco" and free >= 24
	local lowest = math.huge
	for _, side in { 1, -1 } do
		local q = p + r * legX[side]
		local g = ground(b, Vector3.new(q.X, under - 0.1, q.Z), s)
		local bottom = (g or (under - 40)) - 1
		lowest = math.min(lowest, bottom)
		if stepped then
			-- (each step centred on the leg, as the cable rides its middle)
			local deck = p.Y + EDGE_TOP + 2
			local y1, y2 = deck + (top - deck) / 3, deck + 2 * (top - deck) / 3
			block(b, "BridgeTower", "Tower", Vector3.new(q.X, bottom, q.Z), Vector3.new(q.X, y1, q.Z), tw, tw * 1.25, r)
			block(b, "BridgeTower", "Tower", Vector3.new(q.X, y1, q.Z), Vector3.new(q.X, y2, q.Z), tw * 0.85, tw * 1.1, r)
			block(b, "BridgeTower", "Tower", Vector3.new(q.X, y2, q.Z), Vector3.new(q.X, top + 1, q.Z), tw * 0.7, tw * 0.95, r)
		else
			block(b, "BridgeTower", "Tower", Vector3.new(q.X, bottom, q.Z), Vector3.new(q.X, top + 1, q.Z), tw, tw * 1.25, r)
		end
	end
	local a, c = p + r * legX[-1], p + r * legX[1]
	local function crossBeam(y: number, deep: number)
		block(b, "BridgeTower", "Tower", Vector3.new(a.X, y, a.Z), Vector3.new(c.X, y, c.Z), tw * 0.9, deep, f)
	end
	crossBeam(under - 1.5, 3)
	if style ~= "Twin Masts" then
		crossBeam(top - 1.5, 3)
	end
	if stepped then
		for k = 1, 3 do
			crossBeam(clearTop + free * k / 4, 2.5)
		end
	elseif style == "X-Braced" and free >= 12 then
		local count = math.max(1, math.round(free / math.max(legX[1] - legX[-1], 8)))
		local bar = tw * 0.6
		crossBeam(clearTop, 2)
		for k = 0, count - 1 do
			local y0, y1 = clearTop + free * k / count, clearTop + free * (k + 1) / count
			if k > 0 then
				crossBeam(y0, 2)
			end
			block(b, "BridgeTower", "Tower", Vector3.new(a.X, y0, a.Z), Vector3.new(c.X, y1, c.Z), bar, bar, f)
			block(b, "BridgeTower", "Tower", Vector3.new(c.X, y0, c.Z), Vector3.new(a.X, y1, a.Z), bar, bar, f)
		end
	elseif style ~= "Twin Masts" and free >= 30 then
		crossBeam(clearTop + free / 2, 2.5)
	end
	local y = under - 43
	while y > lowest + 12 do
		crossBeam(y, 2.5)
		y -= 40
	end
	return top, legX
end

-- Suspension: towers (Tower Style, see hTower) at the ends of the middle Main Span, a main cable each side (Cable
-- Thickness) from an anchorage beside the deck at each end of the bridge up over both towers' tops: a parabola between
-- them dipping to Shortest Suspension Line over the edge girders halfway, sagging a little over each side span. Single
-- Tower: one tower, Main Span of the bridge from the far end (or halfway), the cables self-anchored, tied to the deck's
-- ends (no anchorages on the ground) and hanging from the tower's top to them, dipping to Shortest Suspension Line where
-- they hang lowest (or lowest at the deck's end, where that's higher). Lines (Hanger Thickness) down to the edge girders
-- every Hanger Spacing: upright, or (Inclined) in a zigzag, every other station hanging two, leaning down to the deck
-- under the stations either side. Its towers further out or in where they'd stand on a road (see clearOf). Too short a bridge (under 80
-- studs) is a Beam bridge.
local function suspension(b: any, s0: number, s1: number)
	local L = s1 - s0
	if L < 80 then
		beam(b, s0, s1)
		return
	end
	local share = math.clamp(S.MainSpan, 20, 90) / 100
	local single = S.SuspensionLayout == "Single Tower"
	local towers = if single
		then { if share > 0.5 then s0 + L * (1 - share) else (s0 + s1) / 2 }
		else { s0 + L * (1 - share) / 2, s1 - L * (1 - share) / 2 }
	local H = math.max(S.TowerHeight, headroom() + 8)
	local room = 0.6 * math.min(towers[1] - s0, if single then s1 - towers[1] else (towers[2] - towers[1]) / 2)
	towers = clearOf(b, towers, s0, s1, room, function(t: any, s: number)
		hTower(t, s, H, S.TowerStyle)
	end)
	local tw = math.max(S.TowerWidth, 1)
	local cr = math.max(S.CableThickness, 0.2) / 2
	local strips = {}
	deckStrips(b, strips)
	edgeStrips(b, strips)
	sweep(b, s0, s1, strips)
	local tops = {}
	for i, t in towers do
		tops[i] = hTower(b, t, H, S.TowerStyle) + cr
	end
	local sp = math.max(S.HangerSpacing, 2)
	local sA0, sA1 = s0 + 2, s1 - 2
	local yA0, yA1 = topAt(b, sA0) + EDGE_TOP + 1.5, topAt(b, sA1) + EDGE_TOP + 1.5
	local function nearTower(s: number): boolean
		for _, t in towers do
			if math.abs(s - t) < tw / 2 + 1 then
				return true
			end
		end
		return false
	end
	-- the stations along it: { s, cable height, whether a line hangs there }
	local stations = {}
	local function range(a: number, c: number, yOf: (number) -> number, from: number)
		local count = math.max(1, math.round(math.abs(c - a) / sp))
		for k = from, count do
			local s = a + (c - a) * k / count
			local y = math.max(yOf(s), topAt(b, s) + EDGE_TOP + cr + 0.3)
			table.insert(stations, { s = s, y = y, line = k > 0 and k < count and not nearTower(s) })
		end
	end
	-- (the far span, laid from the tower t out to its end, so its stations run on in order)
	local function farSpan(t: number, yOf: (number) -> number)
		local count = math.max(1, math.round((sA1 - t) / sp))
		for k = 1, count do
			local s = t + (sA1 - t) * k / count
			local y = math.max(yOf(s), topAt(b, s) + EDGE_TOP + cr + 0.3)
			table.insert(stations, { s = s, y = y, line = k < count and not nearTower(s) })
		end
	end
	if single then
		local t, yt = towers[1], tops[1]
		-- (a span's cable from its end, sa at height ya, to the tower's top: a parabola as low as Shortest Suspension Line
		-- over the deck where it hangs lowest, or lowest at the end)
		local function hang(sa: number, ya: number): (number) -> number
			local ym = math.min(topAt(b, (sa + t) / 2) + EDGE_TOP + math.max(S.SuspensionLine, 0.5) + cr, ya)
			local da, dt = math.sqrt(math.max(ya - ym, 0)), math.sqrt(math.max(yt - ym, 0))
			local sv = sa + (t - sa) * da / math.max(da + dt, 1e-6)
			local k = if math.abs(t - sv) > 1e-6 then (yt - ym) / ((t - sv) * (t - sv)) else 0
			return function(s: number): number
				return ym + k * (s - sv) * (s - sv)
			end
		end
		range(sA0, t, hang(sA0, yA0), 0)
		stations[#stations].y = yt
		farSpan(t, hang(sA1, yA1))
	else
		local t1, t2 = towers[1], towers[2]
		local y1, y2 = tops[1], tops[2]
		local m = (t1 + t2) / 2
		local ym = topAt(b, m) + EDGE_TOP + math.max(S.SuspensionLine, 0.5) + cr
		local function mainY(s: number): number
			return y1 * (s - m) * (s - t2) / ((t1 - m) * (t1 - t2)) + ym * (s - t1) * (s - t2) / ((m - t1) * (m - t2))
				+ y2 * (s - t1) * (s - m) / ((t2 - t1) * (t2 - m))
		end
		local function sideY(s: number, sa: number, ya: number, st: number, yt: number): number
			local u = (s - sa) / (st - sa)
			return ya + (yt - ya) * u - 0.04 * math.abs(st - sa) * 4 * u * (1 - u)
		end
		range(sA0, t1, function(s: number): number
			return sideY(s, sA0, yA0, t1, y1)
		end, 0)
		stations[#stations].y = y1
		range(t1, t2, mainY, 1)
		stations[#stations].y = y2
		farSpan(t2, function(s: number): number
			return sideY(s, sA1, yA1, t2, y2)
		end)
	end
	stations[#stations].y = yA1
	stations[1].y = yA0
	-- the lines, each { the station it hangs from, where it meets the deck }: straight down; or (Inclined) a zigzag along
	-- each run of stations between the towers, every other one hanging two lines, one leaning each way down to the deck
	-- under the stations either side (a run of one hangs straight)
	local hangs, lines = {}, {}
	for _, st in stations do
		if st.line and st.y - cr > topAt(b, st.s) + EDGE_TOP + 0.4 then
			table.insert(hangs, st)
		end
	end
	if S.HangerStyle == "Inclined" then
		local run = {}
		local function zigzag()
			if #run == 1 then
				table.insert(lines, { run[1], run[1].s })
			end
			for j = 2, #run, 2 do
				table.insert(lines, { run[j], run[j - 1].s })
				if run[j + 1] then
					table.insert(lines, { run[j], run[j + 1].s })
				end
			end
			run = {}
		end
		for _, st in hangs do
			local prev = run[#run]
			if prev then
				local across = st.s - prev.s > sp * 1.6
				for _, t in towers do
					across = across or (prev.s - t) * (st.s - t) < 0
				end
				if across then
					zigzag()
				end
			end
			table.insert(run, st)
		end
		zigzag()
	else
		for _, st in hangs do
			table.insert(lines, { st, st.s })
		end
	end
	local line = math.max(S.HangerThickness, 0.1)
	for _, side in { 1, -1 } do
		local x = side * b.xc[side]
		local pts = {}
		for _, st in stations do
			local _, _, r = frameAt(b, st.s)
			table.insert(pts, { p = atY(b, st.s, x, st.y), across = r })
		end
		for _, l in lines do
			rod(b, "BridgeHanger", "Cable", atY(b, l[1].s, x, l[1].y - cr * 0.5), at(b, l[2], x, EDGE_TOP - 0.2), line)
		end
		chain(b, "BridgeCable", "Cable", pts, 0, 0, cr * 2)
	end
	if single then
		-- self-anchored: a block on each edge girder at each end, the cable going into it (its inner face the girder's,
		-- clear of the road)
		for _, e in { { sA0, yA0 }, { sA1, yA1 } } do
			local _, _, r = frameAt(b, e[1])
			for _, side in { 1, -1 } do
				local x = side * (b.xc[side] + 0.3)
				block(b, "BridgeAbutment", "Pier", at(b, e[1], x, b.girderBottom), atY(b, e[1], x, e[2] + cr + 1), b.ew + 0.6, 4, r)
			end
		end
		return
	end
	-- the anchorages: a block each side of each end, beside the deck, out to the towers' legs, the cable going into it
	for _, e in { { s0, 1 }, { s1, -1 } } do
		local s, dir = e[1], e[2]
		local c = alongRoad(b, s, dir * 2)
		local p, _, r = frameAt(b, c)
		for _, side in { 1, -1 } do
			local xIn, xOut = b.xi[side] - 0.1, b.xo[side] + 0.3 + tw
			local q = p + r * (side * (xIn + xOut) / 2)
			local g = ground(b, Vector3.new(q.X, p.Y + b.girderBottom - 0.1, q.Z), c)
			local bottom = (g or (p.Y + b.girderBottom - 10)) - 1
			block(b, "BridgeAbutment", "Pier", Vector3.new(q.X, bottom, q.Z), Vector3.new(q.X, p.Y + EDGE_TOP + 4, q.Z), xOut - xIn,
				10, r)
		end
	end
end

-- Where a Single Mast pylon can stand: in the road's median, wide enough for it (Tower Width, a quarter stud clear each
-- side of the median's lines, its island's edges or the median barriers along its sides): { x = its middle across, y =
-- how high over the road its stays meet the deck there: the island's top, the road's, or the deck's in an open median's
-- gap }; nil where the road has no such median.
local function medianMast(b: any): any?
	local L = b.layout
	if not (L and S.TwoWay) or S.MedianType == "None" or S.MedianType == "Turn Lane" then
		return nil
	end
	local clear = if L.island then L.island elseif L.gap then L.gap else L.median - L.doubled - Lanes.lineWidth("Center") / 2
	if L.barrierFace then
		local _, mbw = barrierWidths()
		clear = math.min(clear, L.barrierFace - (mbw or 0))
	end
	if clear < math.max(S.TowerWidth, 1) / 2 + 0.25 then
		return nil
	end
	return { x = L.center, y = if L.island then math.max(S.CurbHeight, 0) elseif L.gap then b.deckBottom + 0.2 else 0.1 }
end

-- A cable-stayed bridge's pylon at s, H over the road (Pylon Style): H-Frame, a tower (see hTower), its stays from each
-- leg's inner face; Twin Masts, the same with no beam over the road; A-Frame, two legs leaning in from the ground past
-- the deck's edges (far enough out to clear traffic) to meet at the top, a cross beam under the deck, a head at the top
-- the stays come from; Diamond, the same over the deck, its legs leaning back in under it to meet under its middle (on a
-- column down to the ground, or each standing on the ground where that's higher); Inverted Y, an A-Frame up to just over
-- half its height, then one mast to the top, the stays from it; Single Mast, one mast in the median (mast: see
-- medianMast) from the ground up, its stays in one plane down the middle. Returns where its stays come from: the height
-- (world) they spread over, lo..hi; their planes, each { top = x across at the pylon, x, y = where they meet the deck
-- (across, and up from the road's surface) }; and the lowest a Harp's may come from (just over the deck where they keep
-- off the road, else lo).
local function pylon(b: any, s: number, H: number, style: string, apexOf: number, mast: any?): (number, number, { any }, number)
	local tw = math.max(S.TowerWidth, 1)
	local p, f, r = frameAt(b, s)
	local clear, walkClear = headroom()
	-- (to the edge girders: a plane each side, from top(side) across at the pylon)
	local function edges(top: (number) -> number): { any }
		local planes = {}
		for _, side in { 1, -1 } do
			table.insert(planes, { top = top(side), x = side * b.xc[side], y = EDGE_TOP - 0.2 })
		end
		return planes
	end
	if style == "H-Frame" or style == "Twin Masts" then
		local top, legX = hTower(b, s, H, if style == "Twin Masts" then style else "Portal")
		return p.Y + math.max(clear + 1, 0.4 * H), top - 1.5, edges(function(side: number): number
			return legX[side] - side * (tw / 2 - 0.2)
		end), p.Y + EDGE_TOP + 3
	end
	if style == "Single Mast" and mast then
		local q = p + r * mast.x
		local g = ground(b, Vector3.new(q.X, p.Y + b.girderBottom - 0.1, q.Z), s)
		local bottom = (g or (p.Y + b.girderBottom - 40)) - 1
		block(b, "BridgeTower", "Tower", Vector3.new(q.X, bottom, q.Z), Vector3.new(q.X, p.Y + H + 1, q.Z), tw, tw * 1.3, r)
		return p.Y + math.max(clear + 1, 0.4 * H), p.Y + H - 1, { { top = mast.x, x = mast.x, y = mast.y } }, p.Y + mast.y + 3
	end
	local apex = apexOf
	local yd = b.girderBottom - 1.5
	local xD = math.max(b.xo[1], b.xo[-1]) + 0.3 + tw / 2
	-- (its legs' inner faces, as they lean, outside the road's edge up to Clearance Over Road; and out past a sidewalk's
	-- outer edge as high as walkers need over it)
	local walls = { { x = b.halfW, y = clear } }
	for _, side in { 1, -1 } do
		if (if side > 0 then S.RightSidewalk else S.LeftSidewalk) and S.SidewalkWidth > 1 then
			table.insert(walls, { x = b.halfW + S.SidewalkWidth, y = walkClear + math.max(S.CurbHeight, 0) })
		end
	end
	for _, w in walls do
		for _ = 1, 2 do
			local lean = math.sqrt(1 + (xD / math.max(apex - yd, 1)) ^ 2)
			xD = math.max(xD, (w.x + 0.1 + tw / 2 * lean) * (apex - yd) / math.max(apex - w.y, 1))
		end
	end
	-- (a Diamond's legs meet again as far under its cross beam as they lean out over it: there, on a column down to the
	-- ground, unless the ground is higher)
	local diamond = style == "Diamond"
	local yv = yd - 1.3 * xD
	local column: number? = nil
	if diamond then
		local g = ground(b, Vector3.new(p.X, p.Y + yd - 0.1, p.Z), s)
		if g and g < p.Y + yv - 1 then
			column = g
		end
	end
	for _, side in { 1, -1 } do
		-- (where a leg's foot meets the ground, x(y) across y up from the road along it: looked for again as it spreads
		-- further out further down)
		local function foot(x: (number) -> number): any
			local gy = p.Y + yd - 20
			for _ = 1, 3 do
				local q = p + r * x(gy - p.Y)
				local g = ground(b, Vector3.new(q.X, p.Y + yd - 0.1, q.Z), s)
				gy = (g or (p.Y + yd - 40)) - 1
			end
			local q = p + r * x(gy - p.Y)
			return Vector3.new(q.X, gy, q.Z)
		end
		local head = p + Vector3.new(0, apex + tw * 0.5, 0)
		if diamond then
			local low = if column
				then p + Vector3.new(0, yv, 0)
				else foot(function(y: number): number
					return side * xD * math.max(y - yv, 0) / (yd - yv)
				end)
			local knee = p + r * (side * xD) + Vector3.new(0, yd, 0)
			chain(b, "BridgeTower", "Tower", { { p = low, across = f }, { p = knee, across = f }, { p = head, across = f } },
				tw * 1.25, tw)
		else
			block(b, "BridgeTower", "Tower", foot(function(y: number): number
				return side * xD * (apex - y) / (apex - yd)
			end), head, tw * 1.25, tw, f)
		end
	end
	if column then
		block(b, "BridgeTower", "Tower", Vector3.new(p.X, column - 1, p.Z), p + Vector3.new(0, yv + tw * 0.5, 0), tw * 1.25,
			tw * 1.25, r)
	end
	local a, c = p + r * -xD, p + r * xD
	block(b, "BridgeTower", "Tower", Vector3.new(a.X, p.Y + yd, a.Z), Vector3.new(c.X, p.Y + yd, c.Z), tw * 0.9, 3, f)
	local middle = edges(function(_: number): number
		return 0
	end)
	if style == "Inverted Y" then
		block(b, "BridgeTower", "Tower", p + Vector3.new(0, apex - 1, 0), p + Vector3.new(0, H + 1, 0), tw, tw * 1.3, r)
		local lo = p.Y + apex + 0.25 * (H - apex)
		return lo, p.Y + H - 1, middle, lo
	end
	local head = math.max(0.22 * H, 6)
	block(b, "BridgeTower", "Tower", p + Vector3.new(0, H - head - 1, 0), p + Vector3.new(0, H + 1.5, 0), tw, tw * 1.25, r)
	return p.Y + H - head + 0.5, p.Y + H - 0.5, middle, p.Y + H - head + 0.5
end

-- Stays from a pylon at t one way along the road (dir), out to `reach`: one in each of its planes (see pylon) every Stay
-- Spacing (the first a little clear of the pylon), from the pylon's anchors (lo..hi) to the deck, by Stay Arrangement:
-- Fan, from just under the top; Semi-Fan, spread over its top half, the farthest highest; Harp, parallel, each as high
-- as it reaches far (where the nearest would come from under `low`, spread evenly from there up instead).
local function stays(b: any, t: number, dir: number, reach: number, lo: number, hi: number, planes: { any }, low: number)
	local sp = math.max(S.StaySpacing, 2)
	local first = math.max(sp, math.max(S.TowerWidth, 1) + 3)
	if reach < first then
		return
	end
	local count = math.floor((reach - first) / sp) + 1
	local farthest = first + (count - 1) * sp
	local base = topAt(b, t) + EDGE_TOP
	local dia = math.max(S.CableThickness * 0.5, 0.2)
	for k = 1, count do
		local d = first + (k - 1) * sp
		local u = if count > 1 then (k - 1) / (count - 1) else 1
		local y: number
		if S.StayArrangement == "Fan" then
			y = hi - (1 - u) * math.min(0.12 * (hi - lo), 4)
		elseif S.StayArrangement == "Harp" then
			local bottom = math.max(low, base + (hi - base) * first / farthest)
			y = if count > 1 then bottom + (hi - bottom) * (d - first) / (farthest - first) else hi
		else
			y = hi - (1 - u) * 0.5 * (hi - lo)
		end
		local s = t + dir * d
		for _, plane in planes do
			rod(b, "BridgeCable", "Cable", atY(b, t, plane.top, y), at(b, s, plane.x, plane.y), dia)
		end
	end
end

-- What a cable-stayed bridge's pylons are, on deck b (its layout, for a mast in the median): their style, how high they stand, how high their
-- legs meet (apex), and a Single Mast's place (see medianMast). The deck's edge girders are moved out as far as their stays need.
local function pylonOf(b: any): (string, number, number, any?)
	local clear, walkClear = headroom()
	local H = math.max(S.TowerHeight, clear + 8)
	local style = S.PylonStyle
	-- (a Single Mast stands in the median: without one wide enough for it, it's an Inverted Y)
	local mast = if style == "Single Mast" then medianMast(b) else nil
	if style == "Single Mast" and not mast then
		style = "Inverted Y"
	end
	-- (an A-Frame's, Diamond's or Inverted Y's stays lean in to its middle over the road: they pass over the road's edge
	-- no lower than Clearance Over Road, and over a sidewalk no lower than walkers need out to its outer edge (see
	-- headroom), where the deck's edges reach out far enough; else, or where too short for its legs to clear traffic
	-- (leaning in from under the deck, yd, to meet at its apex, outside the road's edges up to the clearance: no more than
	-- 3 times as far out under the deck as there), it's an H-Frame. An Inverted Y's legs meet high enough over the road
	-- to lean no more than 2.5 times out; one too short for a mast over that (12 studs at the least) is an A-Frame.)
	local yd = b.girderBottom - 1.5
	local apex = H
	if style == "Inverted Y" then
		apex = math.max(0.55 * H, clear + 12, (2.5 * clear - yd) / 1.5)
		if H - apex < 12 then
			style, apex = "A-Frame", H
		end
	end
	if style == "A-Frame" or style == "Inverted Y" or style == "Diamond" then
		local lowest = if style == "Inverted Y" then apex + 0.25 * (H - apex) else H - math.max(0.22 * H, 6) + 0.5
		-- (the stays' radius and their feet's height, see stays and pylon)
		local rad, foot = math.max(S.CableThickness * 0.5, 0.2) / 2, EDGE_TOP - 0.2
		-- (how far out the deck's edge must reach for its stays, from `lowest` over the middle down to it, to pass over a
		-- point `edge` out with their undersides no lower than `over`: the steeper a stay, the further its underside lies
		-- under its middle there; none past 40 times as far out)
		local function reach(edge: number, over: number): number
			local function underside(x: number): number
				return lowest - (lowest - foot) * edge / x - rad * math.sqrt(1 + ((lowest - foot) / x) ^ 2)
			end
			local lo, hi = edge, edge * 40
			if underside(hi) < over then
				return math.huge
			end
			for _ = 1, 40 do
				local mid = (lo + hi) / 2
				if underside(mid) >= over then
					hi = mid
				else
					lo = mid
				end
			end
			return hi
		end
		local need, walkW = {}, {}
		local fits = apex - clear >= 8 and apex - yd <= 3 * (apex - clear)
		for _, side in { 1, -1 } do
			-- (over the road's edge no lower than the clearance; and over a sidewalk, out to its outer edge, walkers')
			walkW[side] = if (if side > 0 then S.RightSidewalk else S.LeftSidewalk) then math.max(S.SidewalkWidth, 0) else 0
			need[side] = reach(b.halfW, clear)
			if walkW[side] > 1 then
				need[side] = math.max(need[side], reach(b.halfW + walkW[side], walkClear + math.max(S.CurbHeight, 0)))
			end
			fits = fits and need[side] <= b.halfW + walkW[side] + 14
		end
		if not fits then
			style = "H-Frame"
		else
			for _, side in { 1, -1 } do
				if need[side] > b.xc[side] then
					b.xc[side] = need[side]
					b.xo[side] = need[side] + b.ew / 2
				end
			end
		end
	end
	return style, H, apex, mast
end

-- Cable-Stayed: one pylon in the middle (Pylon Count 1), two at the ends of the middle Main Span, or more (up to 8)
-- spread evenly from one end of it to the other (no closer together than 40 studs: fewer, where they would be; moved along a little where
-- one would stand on a road, see clearOf), each with stays both ways: halfway to the next pylon, or to the bridge's end. Under 50 studs, a
-- Beam bridge.
local function cableStayed(b: any, s0: number, s1: number)
	local L = s1 - s0
	if L < 50 then
		beam(b, s0, s1)
		return
	end
	local share = math.clamp(S.MainSpan, 20, 90) / 100
	local count = math.clamp(math.round(S.PylonCount), 1, 8)
	local towers = { (s0 + s1) / 2 }
	if count >= 2 then
		local a, c = s0 + L * (1 - share) / 2, s1 - L * (1 - share) / 2
		if count >= 3 then
			count = math.max(2, math.min(count, 1 + math.floor((c - a) / 40)))
		end
		towers = {}
		for i = 0, count - 1 do
			table.insert(towers, a + (c - a) * i / (count - 1))
		end
	end
	local style, H, apex, mast = pylonOf(b)
	local room = 0.45 * math.min(towers[1] - s0, if #towers > 1 then towers[2] - towers[1] else s1 - towers[1])
	towers = clearOf(b, towers, s0, s1, room, function(t: any, s: number)
		pylon(t, s, H, style, apex, mast)
	end)
	local strips = {}
	deckStrips(b, strips)
	edgeStrips(b, strips)
	sweep(b, s0, s1, strips)
	for i, t in towers do
		local back = if i == 1 then t - s0 - 3 else (t - towers[i - 1]) / 2 - 1
		local ahead = if i == #towers then s1 - t - 3 else (towers[i + 1] - t) / 2 - 1
		local lo, hi, planes, low = pylon(b, t, H, style, apex, mast)
		stays(b, t, -1, back, lo, hi, planes, low)
		stays(b, t, 1, ahead, lo, hi, planes, low)
	end
end

-- One of a custom bridge's parts (child of its template, pivot frame0) placed at s as it sits in the template (turned:
-- round the other way), the parts reaching down to its lowest point (upright ones) stretched on down to the ground (or
-- shortened to it). Parts with RoadMode = Ignore are left out.
local function placeCustom(b: any, child: any, frame0: any, s: number, turned: boolean?)
	local p, f, r = frameAt(b, s)
	local site = CFrame.fromMatrix(p, r, Vector3.yAxis, -f) * (if turned then CFrame.Angles(0, math.pi, 0) else CFrame.identity)
	-- (a part or Model as it is; a Folder's contents in a Model pivoted where the template is)
	local c: any, pivot: any
	if child:IsA("BasePart") or child:IsA("Model") then
		c = child:Clone()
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
	local parts: { any } = if c:IsA("BasePart") then { c } else {}
	for _, d in c:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	local function bottomOf(q: any): number
		local h = q.Size / 2
		local cf = q.CFrame
		return cf.Position.Y - (math.abs(cf.XVector.Y) * h.X + math.abs(cf.YVector.Y) * h.Y + math.abs(cf.ZVector.Y) * h.Z)
	end
	local lowest = math.huge
	for _, q in parts do
		q.Anchored = true
		lowest = math.min(lowest, bottomOf(q))
	end
	for _, q in parts do
		local cf = q.CFrame
		local axis: number? = nil
		for i, v in { cf.XVector, cf.YVector, cf.ZVector } do
			if math.abs(v.Y) > 0.999 then
				axis = i
			end
		end
		-- (blocks, MeshParts and the like upright on any axis; a cylinder only along its length)
		local shape = if q:IsA("Part") then q.Shape else Enum.PartType.Block
		local stretches = shape == Enum.PartType.Block or (shape == Enum.PartType.Cylinder and axis == 1)
		if axis and stretches and bottomOf(q) <= lowest + 0.05 then
			local g = ground(b, Vector3.new(cf.Position.X, lowest - 0.05, cf.Position.Z), s)
			if g then
				local size = q.Size
				local tall = if axis == 1 then size.X elseif axis == 2 then size.Y else size.Z
				local top = bottomOf(q) + tall
				local bottom = g - 0.5
				if top - bottom > 0.1 then
					q.Size = if axis == 1
						then Vector3.new(top - bottom, size.Y, size.Z)
						elseif axis == 2 then Vector3.new(size.X, top - bottom, size.Z)
						else Vector3.new(size.X, size.Y, top - bottom)
					q.CFrame = cf + Vector3.new(0, (top + bottom) / 2 - cf.Position.Y, 0)
				end
			end
		end
	end
	c.Parent = b.parent
	b.made += #parts
end

-- Custom: the bridge template (Use Selected As Custom Bridge, see Templates), its pivot on the road's surface at its
-- middle, facing along the road (as a road template's). Its Span (a Model, Folder or part) is swept along the bridge
-- like a custom barrier (parts as long as it stretched along each straight run, shorter ones and Models that only stand
-- there repeated every its length or RoadSpacing: see TemplateAnalysis); its Pier stands every Pier Spacing, its Tower at each end of the middle
-- Main Span, its Abutment at each end of the bridge (end0 / end1: where that end is one; turned round at the far end),
-- each as it sits in the template, stretched down to the ground. A template with none of these is all Span. Without a
-- Pier (or Abutment) of its own, the bridge has the panel's (Pier Style). Returns whether it has an Abutment of its own.
local function customBridge(b: any, s0: number, s1: number, end0: boolean, end1: boolean): boolean
	local tpl: any = getTemplate("Bridge")
	if not tpl then
		error("Bridge Type is Custom, but no custom bridge is set: select a bridge template model, then press 'Use "
			.. "Selected As Custom Bridge' (Bridges page).", 0)
	end
	-- (as its Span runs, if its pivot doesn't look that way; all of it is Span without any of the names below)
	local others = not tpl:IsA("BasePart") and (tpl:FindFirstChild("Pier") or tpl:FindFirstChild("Tower") or tpl:FindFirstChild("Abutment"))
	local swept = if tpl:IsA("BasePart") then nil else tpl:FindFirstChild("Span")
	local frame0 = if swept or not others then wayOf(tpl, swept) else tpl:GetPivot()
	-- (built mirrored, see Mirror: mirrored first, across its middle, so it comes out as it was made)
	if Mirror.active then
		local name = tpl:GetFullName()
		tpl = Mirror.across(tpl, frame0)
		if not tpl then
			error("'" .. name .. "' has Archivable turned off.", 0)
		end
	end
	local function named(name: string): any
		return if tpl:IsA("BasePart") then nil else tpl:FindFirstChild(name)
	end
	local spanPart, pierPart, towerPart, endPart = named("Span"), named("Pier"), named("Tower"), named("Abutment")
	if not (spanPart or pierPart or towerPart or endPart) then
		spanPart = tpl
	end
	if spanPart then
		local model: any
		if spanPart == tpl and not tpl:IsA("BasePart") then
			model = tpl:Clone()
			if model then
				model.PrimaryPart = nil
			end
		else
			model = Instance.new("Model")
			local list = if spanPart:IsA("BasePart") then { spanPart } else spanPart:GetChildren()
			for _, ch in list do
				local copy = ch:Clone()
				if copy then
					Templates.plain(copy)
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
		local line = lineOf(b, s0, s1)
		b.made += emitBarrier(b.parent, {
			strips = tp.strips, repeats = tp.repeats, lo = lo, hi = hi, width = hi - lo, length = tp.length, pullBack = 0,
			fixed = true,
		}, line, table.create(#line, 0), false, false)
	end
	local L = s1 - s0
	if pierPart then
		local count = math.max(0, math.ceil(L / math.max(S.PierSpacing, 8)) - 1)
		for k = 1, count do
			placeCustom(b, pierPart, frame0, s0 + L * k / (count + 1))
		end
	else
		piersAlong(b, s0, s1, b.girderBottom)
	end
	if towerPart and L >= 40 then
		local share = math.clamp(S.MainSpan, 20, 90) / 100
		placeCustom(b, towerPart, frame0, s0 + L * (1 - share) / 2)
		placeCustom(b, towerPart, frame0, s1 - L * (1 - share) / 2, true)
	end
	if endPart then
		if end0 then
			placeCustom(b, endPart, frame0, s0)
		end
		if end1 then
			placeCustom(b, endPart, frame0, s1, true)
		end
		return true
	end
	return false
end

-- Where the bridge runs: pieces { s0, s1, e0, e1 } of the road's centerline (in order), e0 / e1 how each end ends: "end"
-- on an abutment; "open" where it stops at an intersection it's the minor road of (the road it meets carrying on past
-- it), on a pier; "joined" round a loop to its own start, on one pier at that seam (or to the bridge another road carries it on over,
-- see Joints). All along the road (Bridge Whole;
-- round a loop, from the middle of its longest straight round to it), or with Auto Bridges each stretch whose bottom is
-- Bridge Clearance or more over what lies below (roads level with it, within 3 studs, left out: those it meets), on out
-- to where it comes within a stud of it (stretches less than 3 samples apart taken as one, those under 24 studs left
-- out; round a loop, never over where it's lowest unless it's clear all round); never across a road it's the minor road
-- of (see Stretches.roadStretches). Pieces under 16 studs are left out. Also returns the ranges along the road where
-- nothing may stand beside the deck (see Bridges.build): round each intersection's curb returns (as far as they reach
-- back along the minor road, or along the major), and round where a ramp leaves or joins the road.
local function spansOf(b: any, opts: any, joins: any): ({ any }, { any })
	local hp = b.hp
	local total, closed = hp.total, hp.closed
	if total <= 0 then
		return {}, {}
	end
	local function whole(): { any }
		if not closed then
			return { { 0, total, "end", "end" } }
		end
		local best, s0 = -1, 0
		for i, sg in hp.segs do
			if sg.len > best then
				best, s0 = sg.len, hp.cum[i] + sg.len / 2
			end
		end
		return { { s0, s0 + total, "joined", "joined" } }
	end
	local base: { any } = {}
	if S.BridgeWhole then
		base = whole()
	else
		local need = math.max(S.BridgeClearance, 0.5)
		local n = math.max(1, math.ceil(total / STEP))
		local raw = table.create(n + 1, 0)
		for k = 0, if closed then n - 1 else n do
			-- (looked for from the road's surface: from under it, a road on the ground would look from inside it, and
			-- find nothing)
			-- (a banked road as it'd lie level: a bridge starts where it would without)
			local s = total * k / n
			local p, sg, _, t = hp.point(s)
			local level = Banking.levelY(sg, t)
			local g, _, buried = ground(b, Vector3.new(p.X, math.max(p.Y, level) + 0.05, p.Z), s, level - 3)
			-- (in a cutting it's over nothing, whatever lies under the ground there)
			raw[k + 1] = if buried then 0 elseif g then level + b.deckBottom - g else math.huge
		end
		-- (round a loop, its samples from the lowest round to it again)
		local k0 = 0
		if closed then
			local lo, hi = math.huge, -math.huge
			for k = 1, n do
				if raw[k] < lo then
					lo, k0 = raw[k], k - 1
				end
				hi = math.max(hi, raw[k])
			end
			if lo > 1 and hi >= need then
				base = whole()
			end
		end
		if #base == 0 then
			local clear = table.create(n + 1, 0)
			for j = 1, n + 1 do
				clear[j] = if closed then raw[(k0 + j - 1) % n + 1] else raw[j]
			end
			local runs: { any } = {}
			local k = 1
			while k <= n + 1 do
				if clear[k] >= need then
					local lo, hi = k, k
					while hi <= n and clear[hi + 1] >= need do
						hi += 1
					end
					k = hi
					while lo > 1 and clear[lo - 1] > 1 do
						lo -= 1
					end
					while hi <= n and clear[hi + 1] > 1 do
						hi += 1
					end
					local last = runs[#runs]
					if last and lo <= last[2] + 3 then
						last[2] = math.max(last[2], hi)
					else
						table.insert(runs, { lo, hi })
					end
					k = math.max(k, hi)
				end
				k += 1
			end
			for _, r in runs do
				local a, c = total * (k0 + r[1] - 1) / n, total * (k0 + r[2] - 1) / n
				if c - a >= 24 then
					table.insert(base, { a, c, "end", "end" })
				end
			end
		end
	end
	-- (where it's the minor road at an intersection: only along its own stretches between them, open where they stop)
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
			table.insert(pieces, { st.s0, st.s1, "open", "open" })
		end
	else
		local stretches = roadStretches({ hp = hp }, cuts)
		for _, sp in base do
			for _, st in stretches do
				for _, k in if closed then { -1, 0, 1, 2 } else { 0 } do
					local a, c = math.max(sp[1], st.s0 + k * total), math.min(sp[2], st.s1 + k * total)
					if c - a > 1e-6 then
						table.insert(pieces, { a, c, if a == sp[1] then sp[3] else "open", if c == sp[2] then sp[4] else "open" })
					end
				end
			end
		end
	end
	local out: { any } = {}
	for _, pc in pieces do
		if pc[2] - pc[1] >= 16 then
			table.insert(out, pc)
		end
	end
	table.sort(out, function(x: any, y: any): boolean
		return x[1] < y[1]
	end)
	-- the ranges where nothing may stand beside the deck (round a loop, a lap either way and two on too: the pieces
	-- reach as far)
	local zones: { any } = {}
	local function zone(a: number, c: number)
		if closed then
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
	return out, zones
end

-- Piece s0..s1 of a bridge in stretches { a, c, free } in order: free where nothing stops what stands beside the deck
-- (no zone over it; each at least 16 studs long, shorter ones joining the stretches round them), the rest plain girders.
local function sidesOf(s0: number, s1: number, zones: { any }): { any }
	local over = {}
	for _, z in zones do
		local a, c = math.max(z[1], s0), math.min(z[2], s1)
		if c > a then
			table.insert(over, { a, c })
		end
	end
	table.sort(over, function(x: any, y: any): boolean
		return x[1] < y[1]
	end)
	local subs, at = {}, s0
	for _, z in over do
		if z[2] > at then
			if z[1] > at then
				table.insert(subs, { at, z[1], true })
				at = z[1]
			end
			table.insert(subs, { at, z[2], false })
			at = z[2]
		end
	end
	if s1 > at then
		table.insert(subs, { at, s1, true })
	end
	local out = {}
	for _, sub in subs do
		if sub[3] and sub[2] - sub[1] < 16 then
			sub[3] = false
		end
		local last = out[#out]
		if last and last[3] == sub[3] then
			last[2] = sub[2]
		else
			table.insert(out, sub)
		end
	end
	return out
end

-- Whether a bridge as set has something standing beside its deck.
local function standsBeside(): boolean
	local kind = S.BridgeType
	return kind == "Suspension" or kind == "Cable-Stayed" or kind == "Custom"
		or ((kind == "Truss" or kind == "Cantilever") and S.TrussPosition ~= "Deck")
		or (kind == "Arch" and (S.ArchStyle == "Through" or S.ArchStyle == "Tied"))
end

-- (Bridges.build's bridge, the road's settings in force)
local function buildOf(rec: any, ctx: any, opts: any, joins: any, exclude: { any }, others: { any }?, posts: { any }?): (any, number, number, { any }?, { any }?, number?)
	if S.Style ~= "Generated" or not (S.BridgeWhole or S.AutoBridges) or rec.roundabout or #rec.points < 2 then
		return nil, 0, 0
	end
	local halfW = S.Width / 2
	local pd = if ctx and ctx.pd
		then ctx.pd
		else computePath(rec.points, halfW * math.tan(math.rad(S.MiterLimit) / 2), halfW, nil, rec.lead)
	local list = table.clone(exclude)
	for _, name in { Config.POINTS_FOLDER, Config.TEMPLATES_FOLDER } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(list, folder)
		end
	end
	local model = Instance.new("Model")
	model.Name = "Bridge"
	local b = newBridge(pd, model, list, others or {}, posts, Bridges.bare(rec))
	-- (a Bridge Preview's sample stands on flat ground of its own: see BridgePreview)
	b.flat = if type(rec.previewGround) == "number" then rec.previewGround else nil
	-- (its lanes, median and lines: where a Single Mast pylon can stand, see medianMast; laid out from its own settings
	-- where it has no context, its markings a texture, say)
	b.layout = (ctx and ctx.layout) or (if S.Style == "Generated" then laneLayout(barrierWidths()) else nil)
	local kind, beside = S.BridgeType, standsBeside()
	-- (a pier's top where the bridge stops on one: up under a deck truss's chord at the deck, into a viaduct's cornice,
	-- else under the girders)
	b.endTop = if (kind == "Truss" or kind == "Cantilever") and S.TrussPosition == "Deck"
		then b.deckBottom - math.max(S.MemberWidth, 0.2) * 1.3
		elseif kind == "Arch" and S.ArchStyle == "Viaduct" then b.deckBottom - 0.4
		else b.girderBottom
	local pieces, zones = spansOf(b, opts, joins)
	-- (one that runs on into the bridge of the road joined to its end: one pier between the two, see Joints)
	local onward = opts and opts.bridgeOn
	for _, pc in (if onward then pieces else {}) do
		pc[3] = if pc[3] == "end" and pc[1] < 2 then onward("start") or "end" else pc[3]
		pc[4] = if pc[4] == "end" and pc[2] > b.hp.total - 2 then onward("finish") or "end" else pc[4]
	end
	-- (a railway bridge another track's goes on from, or that goes on from one: no abutment between the two, see RailWorks)
	local ends = ctx and ctx.deck and ctx.deck.ends
	for _, pc in (if ends then pieces else {}) do
		pc[3] = if pc[1] < 2 and ends.start then ends.start else pc[3]
		pc[4] = if pc[2] > b.hp.total - 2 and ends.finish then ends.finish else pc[4]
	end
	for _, pc in pieces do
		local s0, s1, e0, e1 = pc[1], pc[2], pc[3], pc[4]
		local subs = if beside then sidesOf(s0, s1, zones) else { { s0, s1, true } }
		-- (a custom bridge's own abutment at either end)
		local own0, own1 = false, false
		for i, sub in subs do
			local a, c = sub[1], sub[2]
			if not sub[3] then
				beam(b, a, c)
			elseif kind == "Truss" then
				truss(b, a, c)
			elseif kind == "Cantilever" then
				if c - a < 60 then
					truss(b, a, c)
				else
					cantilever(b, a, c)
				end
			elseif kind == "Arch" then
				arch(b, a, c)
			elseif kind == "Suspension" then
				suspension(b, a, c)
			elseif kind == "Cable-Stayed" then
				-- (its deck's edges may reach further out for the stays: each stretch afresh)
				local xc, xo = table.clone(b.xc), table.clone(b.xo)
				cableStayed(b, a, c)
				b.xc, b.xo = xc, xo
			elseif kind == "Custom" then
				local own = customBridge(b, a, c, i == 1 and e0 == "end", i == #subs and e1 == "end")
				own0 = own0 or (own and i == 1)
				own1 = own1 or (own and i == #subs)
			else
				beam(b, a, c)
			end
			-- (where it changes: on a pier, under both)
			if i > 1 then
				pier(b, a, b.girderBottom, a - 6, a + 6, 6)
			end
		end
		if ctx and ctx.deck then
			trackDeck(b, ctx.deck, s0, s1)
		end
		local top0 = if subs[1][3] then b.endTop else b.girderBottom
		local top1 = if subs[#subs][3] then b.endTop else b.girderBottom
		if e0 == "end" then
			if not own0 then
				abutment(b, s0, 1)
			end
		elseif e0 == "joined" then
			pier(b, s0, math.min(top0, top1), s0 - 6, s0 + 6, 6)
		elseif e0 ~= "none" then
			pier(b, s0, top0, s0, s0 + 6, 6)
		end
		if e1 == "end" then
			if not own1 then
				abutment(b, s1, -1)
			end
		elseif e1 == "open" then
			pier(b, s1, top1, s1 - 6, s1, 6)
		elseif e1 == "joined" and not b.hp.closed then
			pier(b, s1, math.min(top0, top1), s1 - 6, s1 + 6, 6)
		end
	end
	makeRopes(b)
	if b.made == 0 then
		return nil, 0, 0
	end
	local stands = Stands.ofBridge(model)
	table.move(b.stands, 1, #b.stands, #stands + 1, stands)
	return model, b.made, #pieces, pieces, stands, b.blocked
end

-- Whether bridges with settings `set` have edge girders beside their deck, for what stands on those.
local function edged(set: any): boolean
	local kind, over = set.BridgeType or DEFAULTS.BridgeType, set.TrussPosition or DEFAULTS.TrussPosition
	local style = set.ArchStyle or DEFAULTS.ArchStyle
	return kind == "Suspension" or kind == "Cable-Stayed" or ((kind == "Truss" or kind == "Cantilever") and over ~= "Deck")
		or (kind == "Arch" and (style == "Through" or style == "Tied"))
end

-- How far past the edges of a road with settings `set` those reach, to its right [1] and its left [-1]; nil where it has none.
function Bridges.past(set: any): any
	if Bridges.depth(set) == 0 or not edged(set) then
		return nil
	end
	return withSettings(set, function(): any
		local b = section()
		if S.BridgeType == "Cable-Stayed" then
			local ok, layout = pcall(function(): any
				return laneLayout(barrierWidths())
			end)
			b.layout = if ok then layout else nil
			pylonOf(b)
		end
		return { [1] = b.xo[1] - b.outer[1], [-1] = b.xo[-1] - b.outer[-1] }
	end)
end

-- How far under a road (its platform too) what carries it on bridges with settings `set` reaches: the deck, and a truss under that; 0
-- where they ask for none. out (optional): how far that does `out` to the road's right, its deck lying from lo to hi: beside a box
-- girder, and between I-beams, no lower than their slab (see deckStrips); an edge girder, all the way.
function Bridges.depth(set: any, out: number?, lo: number?, hi: number?): number
	local function get(key: string): any
		local v = set[key]
		return if v == nil then DEFAULTS[key] else v
	end
	if get("BridgeWhole") ~= true and get("AutoBridges") ~= true then
		return 0
	end
	local depth = math.max(tonumber(get("DeckDepth")) or 0, 0.5)
	if out and lo and hi then
		local slab = if get("Platform") == true then 0 else math.clamp(depth * DECK_SLAB, 0.5, 1.5)
		local wide, near = hi - lo, get("DeckStyle") == "Slab" or depth - slab < 0.25 or ((out > hi - 0.25 or out < lo + 0.25) and edged(set))
		if get("DeckStyle") == "I-Beams" then
			local count = math.max(2, math.floor(wide / 7) + 1)
			for i = 0, count - 1 do
				local x = lo + 1.5 + (wide - 3) * i / (count - 1)
				near = near or math.abs(out - x) < math.clamp(0.35 * depth + 0.5, 0.6, 1.6) / 2 + 0.1
			end
		else
			near = near or math.abs(out - (lo + hi) / 2) < math.max(wide * 0.7, 2) / 2 + 0.05
		end
		return if near then depth else slab
	end
	local kind = get("BridgeType")
	if (kind == "Truss" or kind == "Cantilever") and get("TrussPosition") == "Deck" then
		depth += math.max(tonumber(get(if kind == "Truss" then "TrussHeight" else "CantileverHeight")) or 0, 0)
	end
	return depth
end

-- How much further down than its deck the caps of such a bridge's piers come (see pier).
function Bridges.cap(set: any): number
	local style = set.PierStyle or DEFAULTS.PierStyle
	if Bridges.depth(set) == 0 or style == "None" or style == "Wall" then
		return 0
	end
	return math.clamp((tonumber(set.PierWidth) or DEFAULTS.PierWidth) * 0.5, 1.5, 3)
end
-- Where road or track rec's bridges run, as kept with it (see RoadData): pieces as Bridges.build gives them. Nil where its settings ask
-- for none.
function Bridges.kept(rec: any, pieces: { any }?): { any }?
	if Bridges.depth(rec.settings) == 0 then
		return nil
	end
	local out = {}
	for i, pc in pieces or {} do
		out[i] = { math.round(pc[1] * 10) / 10 + 0, math.round(pc[2] * 10) / 10 + 0 }
	end
	return out
end
-- Whether one of them runs at s along it, its path being hp (as far as that's known).
function Bridges.runs(rec: any, hp: any, s: number): boolean
	if not rec.spans then
		return true
	end
	for _, pc in rec.spans do
		if type(pc) == "table" and type(pc[1]) == "number" and type(pc[2]) == "number" then
			-- (round a loop, on past its end)
			for _, lap in if hp.closed then { 0, hp.total, -hp.total } else { 0 } do
				if s + lap > pc[1] - 0.5 and s + lap < pc[2] + 0.5 then
					return true
				end
			end
		end
	end
	return false
end

-- The bridge under (and over) road rec (built with ctx, opts and joins: see buildNetwork's emitRoad), with its own
-- settings: a Model named Bridge (unparented), the parts in it, and how many pieces it spans; nil (and 0) where it has
-- none. exclude = what the ground is never looked for on (what this build replaces); others = the other roads (and
-- ramps) this build makes ({ hp = its path, reach = how far it reaches either side of it }): not in the Workspace yet,
-- their surfaces count as ground (a road's) all the same. posts (optional): see newBridge. Then come the pieces it spans, what
-- of it stands on the ground (see Stands), and how many of its towers are in the way of what's under it (see clearOf). Along each piece (see spansOf) the bridge is of its Bridge
-- Type, but plain girders (Beam, on a pier where it changes) where nothing may stand beside the deck, for a bridge with
-- something there: round an intersection's curb returns, where a ramp leaves or joins.
function Bridges.build(rec: any, ctx: any, opts: any, joins: any, exclude: { any }, others: { any }?, posts: { any }?): (any, number, number, { any }?, { any }?, number?)
	return withSettings(rec.settings, function(): (any, number, number, { any }?, { any }?, number?)
		-- (its girders leaning with the road where that's banked: see Banking)
		return Banking.over(ctx and ctx.pd, buildOf, rec, ctx, opts, joins, exclude, others, posts)
	end)
end

-- Where along road rec something of its bridges stands beside their deck (see Bridges.build: trusses, arches, cables), with its own
-- settings: { { from, to } } along it, worked out alone. exclude = what the ground is never looked for on.
function Bridges.beside(rec: any, ctx: any, opts: any, joins: any, exclude: { any }): { any }
	return withSettings(rec.settings, function(): { any }
		local out = {}
		if S.Style ~= "Generated" or not (S.BridgeWhole or S.AutoBridges) or rec.roundabout or #rec.points < 2 or not standsBeside() then
			return out
		end
		local pieces, zones = spansOf(newBridge(ctx.pd, nil, exclude, {}, nil, Bridges.bare(rec)), opts, joins)
		for _, pc in pieces do
			for _, sub in sidesOf(pc[1], pc[2], zones) do
				if sub[3] then
					table.insert(out, { sub[1], sub[2] })
				end
			end
		end
		return out
	end)
end

-- Where road rec's bridges run (see Bridges.build), with its own settings: { { from, to } } along it, worked out alone (for
-- where it stays level: see BankLevels). exclude = what the ground is never looked for on; others (optional): see Bridges.build.
function Bridges.spans(rec: any, ctx: any, opts: any, joins: any, exclude: { any }, others: { any }?): { any }
	return withSettings(rec.settings, function(): { any }
		if S.Style ~= "Generated" or not (S.BridgeWhole or S.AutoBridges) or rec.roundabout or #rec.points < 2 then
			return {}
		end
		local b = newBridge(ctx.pd, nil, exclude, others or {}, nil, Bridges.bare(rec))
		b.flat = if type(rec.previewGround) == "number" then rec.previewGround else nil
		return (spansOf(b, opts, joins))
	end)
end

return Bridges
