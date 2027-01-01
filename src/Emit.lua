--[[
	Emit: Piece emission: strips, wedges and triangles, and lines (solid, dashed, split round gaps) laid along a
	polyline.
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local CurveFit = require(script.Parent.CurveFit)
local Lanes = require(script.Parent.Lanes)

local ROT_X = Config.ROT_X
local MAX_PART = Config.MAX_PART
local S = Config.S
local frameFor = CurveFit.frameFor
local levelOf = CurveFit.levelOf
local smoothSlopes = CurveFit.smoothSlopes
local jointStep = CurveFit.jointStep
local leanFrame = Banking.frame
local slopeAt = Banking.slopeAt
local Tuning = Config.Tuning

--------------------------------------------------------------------------------
-- Piece emission
--------------------------------------------------------------------------------

local function withLength(size: any, axis: number, len: number): any
	return if axis == 1
		then Vector3.new(len, size.Y, size.Z)
		elseif axis == 2 then Vector3.new(size.X, len, size.Z)
		else Vector3.new(size.X, size.Y, len)
end

-- One box (or tiled mesh pieces) from a to b whose top face sits `top` studs above the a-b line; normal (optional):
-- the surface it lies on, which it is banked to where that also slopes across it; without one, leaning as the road being
-- built does there (see Banking), as wide in plan as it says.
local function emitStrip(parent: any, src: any, a: any, b: any, width: number, height: number, top: number, name: string, normal: any?): number
	Config.rest()
	local v = b - a
	local len = v.Magnitude
	if len < 1e-3 then
		return 0
	end
	local d = v / len
	local r, u, wide = leanFrame(d, (a + b) / 2)
	if normal then
		local up = normal - d * normal:Dot(d)
		if up.Magnitude > 1e-6 then
			u = up.Unit
			r = d:Cross(u)
		end
	elseif wide ~= 1 then
		width *= wide
	end
	local pieces = if src.tile > 0 then math.max(1, math.round(len / src.tile)) else 1
	-- (none longer than a part can be: a long straight run in as many as that takes)
	pieces = math.max(pieces, math.ceil(len / MAX_PART))
	local pieceLen = len / pieces
	local base = src.base
	base.Name = name
	for k = 0, pieces - 1 do
		local pos = a + d * (pieceLen * (k + 0.5)) + u * (top - height / 2)
		local p = base:Clone()
		if src.faceUp then
			-- Front face up: a Front-face Texture maps like an upright decal, U across and V along the road
			p.Size = Vector3.new(width, pieceLen, height)
			p.CFrame = CFrame.fromMatrix(pos, r, -d, -u)
			-- whole dash periods per piece keep the pattern symmetric, so either tiling corner lines up
			p:FindFirstChild("Markings").StudsPerTileV = pieceLen / math.max(1, math.round(pieceLen / src.period))
			-- (bike symbols painted in: as many as Symbol Every divides the piece into, none where they'd be stretched or
			-- squeezed by more than a third, see prepareSources)
			local sym = p:FindFirstChild("BikeSymbols")
			if sym then
				local n = math.round(pieceLen / src.symbolTile)
				local fit = if n >= 1 then pieceLen / (n * src.symbolTile) else 0
				if fit >= 0.75 and fit <= 4 / 3 then
					sym.StudsPerTileV = pieceLen / n
				else
					sym:Destroy()
				end
			end
		elseif src.axisX then
			p.Size = Vector3.new(pieceLen, height, width)
			p.CFrame = CFrame.fromMatrix(pos, r, u, -d) * ROT_X
		else
			p.Size = Vector3.new(width, height, pieceLen)
			p.CFrame = CFrame.fromMatrix(pos, r, u, -d)
		end
		p.Parent = parent
	end
	return pieces
end

-- One WedgePart whose top face is the right triangle (f, p, q), right angle at f, `thickness` deep below it (or, given
-- toward, to that side of it: an upright one's). A
-- WedgePart's cross-section (its YZ plane) is the right triangle (-Y/2, +Z/2), (+Y/2, +Z/2), (-Y/2, -Z/2).
local function emitRightWedge(parent: any, base: any, f: any, p: any, q: any, thickness: number, name: string, toward: any?): number
	local yv, zv = p - f, f - q
	local ylen, zlen = yv.Magnitude, zv.Magnitude
	if ylen < 1e-3 or zlen < 1e-3 then
		return 0
	end
	local yAxis, zAxis = yv / ylen, zv / zlen
	-- (squared up where f - p is clearly off right angles to f - q - a sliver's corners a float's width off, or a triangle
	-- not quite right-angled - as a part's rotation can't be skewed: the side along f - q kept, the other made square to it)
	if math.abs(yAxis:Dot(zAxis)) > 5e-4 then
		local square = yv - zAxis * yv:Dot(zAxis)
		ylen = square.Magnitude
		if ylen < 1e-3 then
			return 0
		end
		yAxis = square / ylen
	end
	local xAxis = yAxis:Cross(zAxis)
	local down = if (if toward then xAxis:Dot(toward) < 0 else xAxis.Y > 0) then -xAxis else xAxis
	local w = base:Clone()
	w.Name = name
	w.Size = Vector3.new(thickness, ylen, zlen)
	w.CFrame = CFrame.fromMatrix(f + yAxis * (ylen / 2) - zAxis * (zlen / 2) + down * (thickness / 2), xAxis, yAxis, zAxis)
	w.Parent = parent
	return 1
end

-- Fills triangle (a, b, c): with one WedgePart where it has a right angle, else two, split at the foot of its altitude
-- onto its longest side. toward: see emitRightWedge.
local function emitTriangle(parent: any, base: any, a: any, b: any, c: any, thickness: number, name: string, toward: any?): number
	Config.rest()
	for _, t in { { a, b, c }, { b, c, a }, { c, a, b } } do
		local u, v = t[2] - t[1], t[3] - t[1]
		local lu, lv = u.Magnitude, v.Magnitude
		if lu > 1e-3 and lv > 1e-3 and math.abs(u:Dot(v)) < 1e-5 * lu * lv then
			return emitRightWedge(parent, base, t[1], t[2], t[3], thickness, name, toward)
		end
	end
	local ab, bc, ca = (b - a).Magnitude, (c - b).Magnitude, (a - c).Magnitude
	-- make bc the longest side, so a (the apex) is opposite it
	if ab >= bc and ab >= ca then
		a, b, c = c, a, b
	elseif ca >= bc and ca >= ab then
		a, b, c = b, c, a
	end
	local side = c - b
	local len2 = side:Dot(side)
	if len2 < 1e-9 then
		return 0
	end
	local foot = b + side * math.clamp((a - b):Dot(side) / len2, 0, 1)
	return emitRightWedge(parent, base, foot, a, b, thickness, name, toward)
		+ emitRightWedge(parent, base, foot, a, c, thickness, name, toward)
end

-- Strips laid along a road (sidewalks, a raised median, bike lane paint) are boxes, level across, one per straight run.
-- Where the road climbs round a bend, two such runs meet with a step (their tops tilt apart toward their sides, as the
-- road's own pieces would: see jointStep); wherever that is more than the road allows itself (Smooth Step, with Smooth
-- Climbing Bends), a run is laid as triangles instead, between cross-sections level across along the bisector of each
-- bend, which the runs either side share: so they meet without a step, as the road's surface does there. Only a plain
-- block strip at least as wide as it is deep (a wall's or a rail's top is too narrow for its step to show).

-- A WedgePart in block part p's look, for laying it as triangles (one per part, reused).
local wedgeCache: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
local function wedgeOf(p: any): any
	local w = wedgeCache[p]
	if not w then
		w = Instance.new("WedgePart")
		w.Name = p.Name
		w.Anchored = true
		w.Material, w.MaterialVariant, w.Color = p.Material, p.MaterialVariant, p.Color
		w.Transparency, w.Reflectance = p.Transparency, p.Reflectance
		w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow
		w.CollisionGroup = p.CollisionGroup
		w.TopSurface, w.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		wedgeCache[p] = w
	end
	return w
end

-- Whether part p is a plain block (a Part, or a MeshPart brick with no mesh of its own) with nothing on it, so a wedge
-- in its look can stand in for it.
local function plainBlock(p: any): boolean
	if #p:GetChildren() > 0 then
		return false
	end
	if p:IsA("Part") then
		return p.Shape == Enum.PartType.Block
	end
	return p:IsA("MeshPart") and p.MeshId == ""
end

-- Which joints of a line (runs heading dirs[i], from point i to i + 1) step by more than Smooth Step for a strip
-- reaching `extent` studs to either side of the line: twist[k] for the joint at point k (between runs k - 1 and k; on a
-- closed line, joint 1 between the last run and the first). None without Smooth Climbing Bends. pts: the line's points:
-- on a banked road (see Banking) the joints a run beside leans on to or from too, by more than that from its middle,
-- whatever Smooth Climbing Bends says.
local function twistedJoints(dirs: { any }, closed: boolean, extent: number, pts: { any }?): { [number]: boolean }
	local twist: { [number]: boolean } = {}
	if pts and Banking.active() then
		local m = #pts
		for i, d in dirs do
			if d then
				local a, b = pts[i], pts[i % m + 1]
				local r = frameFor(d)
				local mid = slopeAt((a + b) / 2, r)
				for k, p in { [i] = a, [i % m + 1] = b } do
					if math.abs(slopeAt(p, r) - mid) * extent > Tuning.SMOOTH_STEP then
						twist[k] = true
					end
				end
			end
		end
	end
	if not smoothSlopes() then
		return twist
	end
	local runs = #dirs
	for k = if closed then 1 else 2, runs do
		local prev = if k > 1 then k - 1 else runs
		local d1, d2 = dirs[prev], dirs[k]
		if d1 and d2 and prev ~= k and jointStep(d1, d2, extent) > Tuning.SMOOTH_STEP then
			twist[k] = true
		end
	end
	return twist
end

-- Where the cross-section at point p of a run heading d (along the bisector of its turn to or from the run heading
-- `other`; square across d where there's none) lies x studs toward the run's right, level with p and up studs above it;
-- or, on a banked road (see Banking), leaning as that does at p, and up studs square to that.
local function sectionPoint(p: any, d: any, other: any?, x: number, up: number): any
	local r = frameFor(d)
	local m = r
	if other then
		local r2 = frameFor(other)
		local sum = Vector3.new(r.X + r2.X, 0, r.Z + r2.Z)
		if sum.Magnitude > 1e-3 then
			m = sum.Unit
		end
	end
	local k = slopeAt(p, m)
	if k ~= 0 then
		return p + Vector3.new(m.X, k, m.Z) * (x / math.max(m:Dot(r), 0.25)) + Vector3.new(-k * m.X, 1, -k * m.Z).Unit * up
	end
	return p + m * (x / math.max(m:Dot(r), 0.25)) + Vector3.new(0, up, 0)
end

-- Whether a strip's run from A to B (heading d; before, after: the headings of those beside it, nil where there's none),
-- reaching from x0 to x1 toward its right, has its cross-sections in order as triangles all across: by a corner sharper
-- than it's long (round the inside of a bend tighter than its offset) they'd cross, its triangles running far out past it.
local function fitsTwisted(A: any, B: any, d: any, before: any?, after: any?, x0: number, x1: number): boolean
	for _, x in { x0, x1 } do
		local p, q = sectionPoint(A, d, before, x, 0), sectionPoint(B, d, after, x, 0)
		if (q.X - p.X) * d.X + (q.Z - p.Z) * d.Z <= 0.02 then
			return false
		end
	end
	return true
end

-- How a strip's run as triangles (its top the quad a0, a1, b1, b0, see emitTwisted) is split: along a0 - b1 (true) or
-- a1 - b0. The shorter diagonal; ridge: the one the top falls away from either side of (the triangles' blocks, each
-- square below its own, cross below it however deep: no crack).
local function twistedSplit(a0: any, a1: any, b1: any, b0: any, ridge: boolean?): boolean
	if ridge then
		-- (b0 on or under the plane of a0, a1, b1: a0 - b1 the ridge)
		local n = (a1 - a0):Cross(b1 - a0)
		return (b0 - a0):Dot(if n.Y < 0 then -n else n) <= 0
	end
	return (b1 - a0).Magnitude <= (b0 - a1).Magnitude
end

-- A strip's run as triangles: its top the quad a0, a1 (across its start), b1, b0 (across its end; b0 along from a0),
-- split as twistedSplit has it, `thickness` deep below it.
local function emitTwisted(parent: any, wedge: any, a0: any, a1: any, b1: any, b0: any, thickness: number, name: string, ridge: boolean?): number
	if twistedSplit(a0, a1, b1, b0, ridge) then
		return emitTriangle(parent, wedge, a0, a1, b1, thickness, name) + emitTriangle(parent, wedge, a0, b1, b0, thickness, name)
	end
	return emitTriangle(parent, wedge, a0, a1, b0, thickness, name) + emitTriangle(parent, wedge, a1, b1, b0, thickness, name)
end

-- The four-sided slab under p0, q0 (across one end of it) and p1, q1 (across the other), `deep` deep, named name: one block where
-- they make a rectangle, else triangles. part(class): a part in its look (class nil: a block). Returns the part count.
local function emitSlab(parent: any, part: (class: string?) -> any, p0: any, q0: any, p1: any, q1: any, deep: number, name: string): number
	local across, down = q0 - p0, p1 - p0
	if math.max(across.Magnitude, (q1 - p1).Magnitude) < 0.02 or math.max(down.Magnitude, (q1 - q0).Magnitude) < 0.02 then
		return 0
	end
	if (across - (q1 - p1)).Magnitude < 2e-3 and math.abs(across.Unit:Dot(down.Unit)) < 1e-3 then
		local x, z = across.Unit, down.Unit
		local y = z:Cross(x)
		if y.Y < 0 then
			y = -y
		end
		local p = part()
		p.Size = Vector3.new(across.Magnitude, deep, down.Magnitude)
		p.CFrame = CFrame.fromMatrix((p0 + q1) / 2 - y * (deep / 2), x, y)
		p.Parent = parent
		return 1
	end
	return emitTwisted(parent, part("WedgePart"), p0, q0, q1, p1, deep, name)
end

-- One WedgePart whose cross-section is the right triangle (f, p, q), right angle at f, run on `length` from there along
-- unit `along` (square to it).
local function emitPrism(parent: any, base: any, f: any, p: any, q: any, along: any, length: number, name: string): number
	local yv, zv = p - f, f - q
	local ylen, zlen = yv.Magnitude, zv.Magnitude
	if ylen < 1e-3 or zlen < 1e-3 or length < 1e-3 then
		return 0
	end
	local yAxis, zAxis = yv / ylen, zv / zlen
	local w = base:Clone()
	w.Name = name
	w.Size = Vector3.new(length, ylen, zlen)
	w.CFrame = CFrame.fromMatrix(f + yAxis * (ylen / 2) - zAxis * (zlen / 2) + along * (length / 2), yAxis:Cross(zAxis), yAxis,
		zAxis)
	w.Parent = parent
	return 1
end

-- How far a run heading d may reach past a joint along its own slope: a run steeper than 45 degrees (only where a line
-- turns a bend's inside corner tighter than its offset, up the road's slope there) no further than takes it 1.5 studs
-- up or down, so its end can't reach far off the road.
local function capReach(e: number, d: any): number
	local steep = math.abs(d.Y)
	if steep > 0.7 then
		local cap = 1.5 / steep
		return math.clamp(e, -cap, cap)
	end
	return e
end

-- Calls fn(i, runs, a, b) for each straight run of a polyline, extended so neighbouring runs (width wide) meet
-- without a notch on the outside of the bend. Only bends in plan need that: each run is extended along its own
-- slope by what closes the notch in plan (a run's slope changing at a crest leaves no notch worth filling, and
-- extending steep runs where a line rides over overlapping road pieces would push their ends into the road). Past a
-- right angle, runs extended so would reach past each other's insides; bevel (optional, a function of the runs either
-- side of a joint) says where they stop square at the joint instead (the notch filled otherwise, see emitPolyline).
local function eachRun(poly: any, closed: boolean, width: number, fn: any, bevel: ((number, number) -> boolean)?)
	local m = #poly
	local runs = if closed then m else m - 1
	local dirs, plans = table.create(runs), table.create(runs)
	for i = 1, runs do
		local v = poly[i % m + 1] - poly[i]
		local f = Vector3.new(v.X, 0, v.Z)
		dirs[i] = if v.Magnitude > 1e-4 then v.Unit else false
		plans[i] = if f.Magnitude > 1e-4 then f.Unit else false
	end
	local function miter(i1, i2, d)
		local f1, f2 = plans[i1], plans[i2]
		if not (f1 and f2) then
			return 0
		end
		local cos = math.clamp(f1:Dot(f2), -1, 1)
		if cos < 0 and bevel and bevel(i1, i2) then
			return 0
		end
		local e = width / 2 * math.min(math.tan(math.acos(cos) / 2), 4)
		return capReach(e / math.max(Vector3.new(d.X, 0, d.Z).Magnitude, 0.2), d)
	end
	for i = 1, runs do
		local d = dirs[i]
		if d then
			local prev = if i > 1 then i - 1 elseif closed then runs else nil
			local nxt = if i < runs then i + 1 elseif closed then 1 else nil
			local e0 = if prev then miter(prev, i, d) else 0
			local e1 = if nxt then miter(i, nxt, d) else 0
			fn(i, runs, poly[i] - d * e0, poly[i % m + 1] + d * e1)
		end
	end
end

-- poly (and its lifts) without the points where it carries straight on (a joint without a bend, such as where a ramp is
-- split at the road's edge), so each straight run is one part; a point stays where the run's reach (the larger lift at
-- its ends) wouldn't cover its own, or where a banked road (see Banking) leans on along it by more than a hair over the
-- line's width.
local function straightRuns(poly: any, lift: any, width: number): (any, any)
	local m = #poly
	if m < 3 then
		return poly, lift
	end
	local leaning = Banking.active()
	-- (how the road leans at point k of it, across the run from point k - 1 on to the next)
	local function leanOf(k: number): number
		local v = poly[math.min(k + 1, m)] - poly[math.max(k - 1, 1)]
		return if v.Magnitude > 1e-6 then slopeAt(poly[k], (frameFor(v.Unit))) else 0
	end
	local pts, lifts = { poly[1] }, { lift[1] }
	local from = 1
	for k = 2, m - 1 do
		local a, p, b = pts[#pts], poly[k], poly[k + 1]
		local ab = b - a
		local len = ab.Magnitude
		local straight = len > 1e-6
			and (p - a):Cross(ab).Magnitude / len < 1e-3
			and (p - a):Dot(ab) > 0
			and (b - p):Dot(ab) > 0
			and lift[k] <= math.max(lifts[#lifts], lift[k + 1]) + 1e-6
			and not (leaning and math.abs(leanOf(k + 1) - leanOf(from)) * width > 0.005)
		if not straight then
			table.insert(pts, p)
			table.insert(lifts, lift[k])
			from = k
		end
	end
	table.insert(pts, poly[m])
	table.insert(lifts, lift[m])
	return pts, lifts
end

-- The top of a strip from a to b, width wide, its top `top` over the a-b line (see emitStrip), as one of emitPolyline's
-- tops: its corners across its start (left, right) and across its end; nil where it has no length.
local function stripTop(a: any, b: any, width: number, top: number): any?
	local v = b - a
	if v.Magnitude < 1e-3 then
		return nil
	end
	local r, u, wide = leanFrame(v.Unit, (a + b) / 2)
	local half, up = r * (width / 2 * wide), u * top
	return { a - half + up, a + half + up, b + half + up, b - half + up, split = true }
end

-- How thick what has its top `top` over the road is - a lane's own surface (under the lines), or a line: see Config.layers - where the lowest road
-- under it lies `reach` lower than its line: into that, but never out of the road's underside (a thick one, or one reaching far, no deeper than that
-- leaves room for).
local function deepOf(top: number, reach: number): number
	local thick, least = Tuning.MARK_H, Tuning.MARK_LEAST
	if top < Tuning.MARK_TOP then
		thick, least = Tuning.PAINT_H, Tuning.PAINT_LEAST
	end
	least = math.min(least, math.max(Tuning.UNDERSIDE - reach, 0.01))
	return math.min(thick + reach, top + math.max(Tuning.ROOM, reach + least))
end

-- lift (from offsetPath) = how far each point sits above the lower road piece there; strips reach down by it.
-- top (default MARK_TOP) = how far their tops sit above the line, name the parts' name (default "Line"). A strip wide
-- enough to step where the road climbs round a bend is laid as triangles there (see twistedJoints). tops (optional):
-- each run's top put in it, { a0, a1, b1, b0, split } (across its start, left then right, across its end, right then
-- left; split as twistedSplit has it), so what lies on the strip can clear it where it's laid as triangles, or stands
-- higher than the road under a narrower line (see topOver).
local function emitPolyline(parent: any, src: any, poly: any, closed: boolean, width: number, lift: any, top: number?, name: string?, tops: { any }?): number
	poly, lift = straightRuns(poly, lift, width)
	local m, made = #poly, 0
	local runs = if closed then m else m - 1
	local dirs: { any } = table.create(runs)
	for i = 1, runs do
		local v = poly[i % m + 1] - poly[i]
		dirs[i] = if v.Magnitude > 1e-4 then v.Unit else false
	end
	local leaning = Banking.active()
	local twist: { [number]: boolean } = if width >= 1 and src.tile == 0 and not src.faceUp and plainBlock(src.base)
		then twistedJoints(dirs, closed, width / 2, poly)
		else {}
	local over = top or Tuning.MARK_TOP
	-- (how much it takes of the little steps between its runs: see Config.layers)
	local fine = if over < Tuning.MARK_TOP then Tuning.PAINT_FINE else Tuning.MARK_FINE
	local function levelAt(i: number): number
		return levelOf(i, runs, closed) * 0.005 * fine
	end
	-- (a run is laid as triangles where either of its joints steps, and, on a banked road, they fit; two such runs share the
	-- cross-section between them, at the higher of their levels; one meeting a box ends on the bisector at its own, the box
	-- reaching past as boxes do)
	local fits: { [number]: boolean } = {}
	local function twisted(i: number): boolean
		local e = if i < runs then i + 1 elseif closed then 1 else nil
		if not (twist[i] == true or (e ~= nil and twist[e] == true)) then
			return false
		end
		if not leaning then
			return true
		end
		if fits[i] == nil then
			local before = if i > 1 then dirs[i - 1] elseif closed then dirs[runs] else nil
			fits[i] = dirs[i] ~= false and fitsTwisted(poly[i], poly[i % m + 1], dirs[i], before or nil,
				if e then dirs[e] or nil else nil, -width / 2, width / 2)
		end
		return fits[i]
	end
	-- (a strip wider than two studs turning past a right angle between two boxes - round the inside of a bend tighter than
	-- its offset, where the line folds over itself: see offsetPath - stops square at the joint, the notch on its outside
	-- filled flat from the joint to their outer corners, a bevel: run on as far as their outsides meet, their insides
	-- would reach far past each other's across the road)
	local wide = width > 2 and src.tile == 0 and not src.faceUp and plainBlock(src.base)
	local function bevel(i1: number, i2: number): boolean
		return wide and not twisted(i1) and not twisted(i2)
	end
	eachRun(poly, closed, width, function(i, runs, a, b)
		local runTop = (top or Tuning.MARK_TOP) + levelAt(i)
		local reach = math.max(lift[i], lift[i % m + 1])
		if twisted(i) then
			local d = dirs[i]
			local prev = if i > 1 then i - 1 elseif closed then runs else nil
			local nxt = if i < runs then i + 1 elseif closed then 1 else nil
			local function section(p: any, other: number?): (any, any)
				local shared = other ~= nil and twisted(other)
				local up = (top or Tuning.MARK_TOP) + (if shared then math.max(levelAt(i), levelAt(other :: number)) else levelAt(i))
				local od = if other then dirs[other] or nil else nil
				return sectionPoint(p, d, od, -width / 2, up), sectionPoint(p, d, od, width / 2, up)
			end
			local a0, a1 = section(poly[i], prev)
			local b0, b1 = section(poly[i % m + 1], nxt)
			-- (on a banked road leaning on along it, each pair of triangles standing over an even twist rather than under it,
			-- where the road would show through, in as many strips across as keep that to Banking.twistGap)
			local ridge = leaning
			local across = if leaning
				then math.clamp(math.ceil(math.abs(a1.Y - a0.Y - b1.Y + b0.Y) / 4 / Banking.twistGap() - 0.5), 1, Tuning.MAX_STRIPS)
				else 1
			for j = 1, across do
				local f, g = (j - 1) / across, j / across
				local p0, p1 = if j > 1 then a0:Lerp(a1, f) else a0, if j < across then a0:Lerp(a1, g) else a1
				local q0, q1 = if j > 1 then b0:Lerp(b1, f) else b0, if j < across then b0:Lerp(b1, g) else b1
				if tops then
					table.insert(tops, { p0, p1, q1, q0, split = twistedSplit(p0, p1, q1, q0, ridge) })
				end
				made += emitTwisted(parent, wedgeOf(src.base), p0, p1, q1, q0, deepOf(over, reach), name or "Line", ridge)
			end
		else
			local q = tops and stripTop(a, b, width, runTop)
			if q then
				table.insert(tops :: { any }, q)
			end
			made += emitStrip(parent, src, a, b, width, deepOf(over, reach), runTop, name or "Line")
		end
	end, bevel)
	for i2 = if closed then 1 else 2, runs do
		local i1 = if i2 > 1 then i2 - 1 else runs
		local d1, d2 = dirs[i1], dirs[i2]
		if d1 and d2 and i1 ~= i2 and bevel(i1, i2) then
			local f1, f2 = Vector3.new(d1.X, 0, d1.Z), Vector3.new(d2.X, 0, d2.Z)
			if f1.Magnitude > 1e-4 and f2.Magnitude > 1e-4 and f1.Unit:Dot(f2.Unit) < 0 then
				f1, f2 = f1.Unit, f2.Unit
				local r1, r2 = Vector3.new(-f1.Z, 0, f1.X), Vector3.new(-f2.Z, 0, f2.X)
				local out = if f2:Dot(r1) > 0 then -width / 2 else width / 2
				local V = poly[i2] + Vector3.new(0, (top or Tuning.MARK_TOP) + math.max(levelAt(i1), levelAt(i2)), 0)
				local P1, P2 = V + r1 * out, V + r2 * out
				if tops then
					table.insert(tops, { V, P1, P2, P2, split = true })
				end
				made += emitTriangle(parent, wedgeOf(src.base), V, P1, P2, deepOf(over, lift[i2]), name or "Line")
			end
		end
	end
	return made
end

-- Walks a polyline from offsetPath: returns its length and piece(s0, s1), the ends of a straight piece spanning
-- distances s0..s1 along it plus how far that piece must reach down. A straight piece cuts under the bend of a
-- crest and floats over a dip, so it is raised to clear the corners it spans and reaches down to the lowest of
-- them, as well as by the lift where it touches (on a banked road, the road beside each corner, where the piece cuts
-- across it: lower on the inside of the bend). chordDip (from offsetPath) also raises it where it cuts across
-- the inside of a sharp corner on a slope, whose road can stand higher than the line there.
local function walker(poly, closed, lift, chordDip): (number, any)
	local pts, lifts = table.clone(poly), table.clone(lift)
	if closed then
		table.insert(pts, poly[1])
		table.insert(lifts, lift[1])
	end
	local m = #pts
	local csegm = table.create(m, 0)
	for i = 2, m do
		csegm[i] = csegm[i - 1] + (pts[i] - pts[i - 1]).Magnitude
	end

	local idx = 1
	local function at(s)
		while idx > 1 and csegm[idx] > s do
			idx -= 1
		end
		while idx < m - 1 and csegm[idx + 1] < s do
			idx += 1
		end
		local segLen = csegm[idx + 1] - csegm[idx]
		return pts[idx]:Lerp(pts[idx + 1], if segLen > 0 then (s - csegm[idx]) / segLen else 0)
	end

	local leaning = Banking.active()
	local function piece(s0, s1)
		local a = at(s0)
		local first = idx
		local b = at(s1)
		local reach = 0
		for i = first, idx + 1 do
			reach = math.max(reach, lifts[i])
		end
		local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local rise, dip = 0, 0
		-- where every bend it spans is a crest, a dip or a gentle turn (no connector stepping between pieces at different
		-- heights), the one it strays furthest from: distance along the line and by how much
		local worst, worstAt, regular = 0, nil, true
		if ab.Magnitude > 1e-3 then
			for i = first + 1, idx do
				local t = math.clamp(Vector3.new(pts[i].X - a.X, 0, pts[i].Z - a.Z):Dot(ab) / ab:Dot(ab), 0, 1)
				local above = pts[i].Y - (a.Y + (b.Y - a.Y) * t)
				if leaning then
					above += Banking.lean(pts[i], Vector3.new(a.X + ab.X * t - pts[i].X, 0, a.Z + ab.Z * t - pts[i].Z)).Y
				end
				rise, dip = math.max(rise, above), math.max(dip, -above)
				if csegm[i] > s0 + 1e-3 and csegm[i] < s1 - 1e-3 then
					local inA, outA = pts[i] - pts[i - 1], if i < m then pts[i + 1] - pts[i] else Vector3.zero
					local inP, outP = Vector3.new(inA.X, 0, inA.Z), Vector3.new(outA.X, 0, outA.Z)
					regular = regular
						and inP.Magnitude > 0.05
						and outP.Magnitude > 0.05
						and inP.Unit:Dot(outP.Unit) > 0.866
						and math.abs(inA.Y) < inP.Magnitude
						and math.abs(outA.Y) < outP.Magnitude
					if math.abs(above) > worst then
						worst, worstAt = math.abs(above), csegm[i]
					end
				end
			end
		end
		-- (nor over pieces overlapping by more than a climbing bend's step, where its points sit on the higher one)
		for i = first, math.min(idx + 1, m) do
			regular = regular and lifts[i] <= Tuning.SMOOTH_STEP
		end
		if not regular then
			worst, worstAt = 0, nil
		end
		local up = Vector3.new(0, rise, 0)
		if chordDip then
			local over = chordDip(a + up, b + up, first, if idx + 1 > #poly then 1 else idx + 1) - Tuning.MARK_SINK
			if over > 0 then
				rise += over
				up = Vector3.new(0, rise, 0)
			end
		end
		return a + up, b + up, reach + rise + dip, worst, worstAt
	end
	return csegm[m], piece
end

-- Dashes `dash` studs long and `gap` apart along poly, centred on it (round a closed line, stretched slightly to fit it
-- whole); top, name as for emitStrip (default MARK_TOP, "Dash"). cross (optional): instead one dash centred where the
-- line crosses each of those cross-sections of another line's dashes (as this returns), none where it doesn't within
-- their reach, so lines dashed side by side (a bike lane's paint and its lines) have their dashes side by side, round
-- bends too. Returns how many parts it made and the cross-section through the middle of each dash: { at, across, reach }
-- = a point on it, the plan direction square to the dash, how far beside it another line may cross; parent nil: none
-- made, those alone. tops (optional): each dash's top put in it (see emitPolyline). joined (optional): { start, finish } = whether
-- the line carries on into another road's there: stretched slightly too, for half a gap at its ends, so the dashes run on evenly over
-- there; one too short for that (a few dashes long) from the end that does, as they are.
local function emitDashed(parent: any, src: any, poly: any, closed: boolean, width: number, dash: number, gap: number, lift: any, chordDip: any, top: number?, name: string?, cross: { any }?, tops: { any }?, joined: any?): (number, { any })
	local total, piece = walker(poly, closed, lift, chordDip)
	local period = dash + gap
	-- (where each dash starts along the line)
	local starts: { number } = {}
	if cross then
		local pts = table.clone(poly)
		if closed then
			table.insert(pts, poly[1])
		end
		for _, sec in cross do
			local best, bestT, run = nil, math.huge, 0
			for i = 1, #pts - 1 do
				local a, b = pts[i], pts[i + 1]
				local len = (b - a).Magnitude
				local e = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
				local den = sec.across.X * e.Z - sec.across.Z * e.X
				if math.abs(den) > 1e-9 then
					local w = Vector3.new(a.X - sec.at.X, 0, a.Z - sec.at.Z)
					local t = (w.X * e.Z - w.Z * e.X) / den
					local f = (w.X * sec.across.Z - w.Z * sec.across.X) / den
					if f >= -1e-6 and f <= 1 + 1e-6 and math.abs(t) < math.abs(bestT) then
						best, bestT = run + math.clamp(f, 0, 1) * len, t
					end
				end
				run += len
			end
			if best and math.abs(bestT) <= sec.reach then
				table.insert(starts, best - dash / 2)
			end
		end
	else
		local count, start
		if closed then
			-- stretch the pattern slightly so a loop has no half-dash at the seam
			count = math.max(1, math.round(total / period))
			local scale = total / (count * period)
			dash, period, start = dash * scale, period * scale, 0
		else
			count = math.floor((total + gap) / period)
			start = (total - (count * period - gap)) / 2
			if joined and (joined.start or joined.finish) then
				local fit = math.max(1, math.round(total / period))
				local scale = total / (fit * period)
				local both = joined.start and joined.finish
				if math.abs(scale - 1) < 0.1 or (both and scale > 0.75 and scale < 1.34) then
					count, dash, period, start = fit, dash * scale, period * scale, gap * scale / 2
				elseif not both then
					count = math.floor((total + gap / 2) / period)
					start = if joined.start then gap / 2 else total + gap / 2 - count * period
				end
			end
		end
		for k = 0, count - 1 do
			table.insert(starts, start + k * period)
		end
	end

	-- a dash straight across a crest or dip stands off the road there; where that would show (more than the Line Fold
	-- Gap), it bends with the road at the bend it strays furthest from, and so on
	local function dashPart(s0: number, s1: number, depth: number): number
		local a, b, reach, off, bendAt = piece(s0, s1)
		if off > Tuning.FOLD_GAP and bendAt and depth < 4 then
			return dashPart(s0, bendAt, depth + 1) + dashPart(bendAt, s1, depth + 1)
		end
		local q = tops and stripTop(a, b, width, top or Tuning.MARK_TOP)
		if q then
			table.insert(tops :: { any }, q)
		end
		return emitStrip(parent, src, a, b, width, deepOf(top or Tuning.MARK_TOP, reach), top or Tuning.MARK_TOP, name or "Dash")
	end
	local made, sections = 0, {}
	-- (a line beside them may be an edge line: a bike lane's dashes)
	local beside = math.max(S.LineWidth, Lanes.lineWidth("Edge"))
	for _, s0 in starts do
		local s1 = s0 + dash
		if cross then
			-- (a line running on past the other's ends, or stopping short of them, has its dash there cut short)
			s0, s1 = math.max(s0, 0), math.min(s1, total)
		end
		if not cross or s1 - s0 > 0.25 then
			if not cross then
				local a, b = piece(s0, s1)
				local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
				if d.Magnitude > 1e-6 then
					d = d.Unit
					table.insert(sections, {
						at = (a + b) / 2, across = Vector3.new(-d.Z, 0, d.X), reach = width / 2 + beside + 1,
					})
				end
			end
			if parent then
				made += dashPart(s0, s1, 0)
			end
		end
	end
	return made, sections
end

-- The height of the triangle a, b, c's plane at plan point (x, z), or nil where that lies outside it in plan.
local function triangleAt(a: any, b: any, c: any, x: number, z: number): number?
	local v0x, v0z, v1x, v1z = b.X - a.X, b.Z - a.Z, c.X - a.X, c.Z - a.Z
	local den = v0x * v1z - v1x * v0z
	if math.abs(den) < 1e-9 then
		return nil
	end
	local px, pz = x - a.X, z - a.Z
	local u = (px * v1z - v1x * pz) / den
	local v = (v0x * pz - px * v0z) / den
	if u < -1e-4 or v < -1e-4 or u + v > 1 + 1e-4 then
		return nil
	end
	return a.Y + u * (b.Y - a.Y) + v * (c.Y - a.Y)
end

-- How high the tops emitPolyline or emitDashed put in `tops` stand at plan point (x, z), at the level of `near` (a
-- height there: those more than LEVEL_GAP over it are another level, a road passing over itself, as offsetPath has
-- them): the highest over it, or nil where none is. (Through a grid of them, TOP_CELL studs square, made again once
-- more are put in.)
local TOP_CELL = 8
local function topOver(tops: any, x: number, z: number, near: number): number?
	local count = #tops
	if tops.indexed ~= count then
		local grid = {}
		for n = 1, count do
			local q = tops[n]
			local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
			for k = 1, 4 do
				x0, x1 = math.min(x0, q[k].X), math.max(x1, q[k].X)
				z0, z1 = math.min(z0, q[k].Z), math.max(z1, q[k].Z)
			end
			for cx = math.floor(x0 / TOP_CELL), math.floor(x1 / TOP_CELL) do
				for cz = math.floor(z0 / TOP_CELL), math.floor(z1 / TOP_CELL) do
					local key = cx * 1e6 + cz
					grid[key] = grid[key] or {}
					table.insert(grid[key], n)
				end
			end
		end
		tops.grid, tops.indexed = grid, count
	end
	local best: number? = nil
	for _, n in tops.grid[math.floor(x / TOP_CELL) * 1e6 + math.floor(z / TOP_CELL)] or {} do
		local q = tops[n]
		local a0, a1, b1, b0 = q[1], q[2], q[3], q[4]
		for half = 1, 2 do
			local y = if q.split
				then (if half == 1 then triangleAt(a0, a1, b1, x, z) else triangleAt(a0, b1, b0, x, z))
				else (if half == 1 then triangleAt(a0, a1, b0, x, z) else triangleAt(a1, b1, b0, x, z))
			if y and y <= near + Tuning.LEVEL_GAP and (best == nil or y > best) then
				best = y
			end
		end
	end
	return best
end

-- How far the tops in `tops` (see emitPolyline) stand over a straight piece of a line from a to b, `half` studs to
-- either side of it, lying on them, as a chordDip reckons the road's (see walker: a piece is raised by it less
-- MARK_SINK): so its top (MARK_TOP over it) clears theirs by TOP_CLEAR everywhere (see Config.layers); -inf where it lies over none.
local function topDip(tops: any, a: any, b: any, half: number): number
	local d = b - a
	local flat = Vector3.new(d.X, 0, d.Z)
	local across = if flat.Magnitude > 1e-6 then Vector3.new(-flat.Z, 0, flat.X).Unit * half else Vector3.zero
	local n = math.clamp(math.ceil(flat.Magnitude / 0.25), 1, 400)
	local worst = -math.huge
	for i = 0, n do
		local p = a + d * (i / n)
		for s = -1, 1 do
			local q = p + across * s
			local y = topOver(tops, q.X, q.Z, p.Y)
			if y then
				worst = math.max(worst, y + Tuning.TOP_CLEAR - (p.Y + Tuning.MARK_TOP) + Tuning.MARK_SINK)
			end
		end
	end
	return worst
end

-- A road's own pieces, and what's laid on them by its place from below (see Config.layers): the lanes' surfaces, covers in the road, then lines
-- and symbols (a bike symbol sees to itself: see bikeSymbols).
local PAVED = { Road = true, RoadTaper = true, Part = true }
local COVER = { ManholeFrame = true, ManholeCover = true, DrainGrate = true, DrainSlot = true }
local PLACE = { Shoulder = 1, BikeLane = 1, Parking = 1, TransitLane = 1, HOVLane = 1, ManholeFrame = 2, DrainGrate = 2 }
for _, name in { "Line", "Dash", "StopLine", "Crosswalk", "TurnArrow", "YieldLine", "GuideLine", "ParkingLine", "LaneText", "LaneSymbol" } do
	PLACE[name] = 3
end
-- The most a part is raised: what stands higher over it than this is no fold in the road it lies on.
local MOST_RAISED = 0.3

-- Part p's top, as one of emitPolyline's tops (a wedge's three corners, its last twice), and the way up from it; nil for a wedge lying on another side
-- (a bump's slope).
local function topFace(p: any): (any, any)
	local cf, size = p.CFrame, p.Size
	local x, y, z = cf.XVector * (size.X / 2), cf.YVector * (size.Y / 2), cf.ZVector * (size.Z / 2)
	local flatX, flatY, flatZ = math.abs(cf.XVector.Y), math.abs(cf.YVector.Y), math.abs(cf.ZVector.Y)
	local up, u, v = x, y, z
	if flatY > flatX and flatY >= flatZ then
		up, u = y, x
	elseif flatZ > flatX then
		up, v = z, x
	end
	up = if up.Y < 0 then -up else up
	local c = cf.Position + up
	if p:IsA("WedgePart") then
		if flatX < 0.7 then
			return nil, nil
		end
		return { c - y + z, c + y + z, c - y - z, c - y - z, split = true }, up.Unit
	end
	return { c - u - v, c + u - v, c + u + v, c - u + v, split = true }, up.Unit
end

-- On a road whose lines or surfaces are lower than as they come, what runs straight over a fold or a twist of it, or along another lane's surface
-- standing higher there, can lie under that in places (stock ones stand clear of it): each part of `model` that would is raised until it's clear,
-- reaching down as far as before; a manhole or a drain with all its parts.
local function settle(model: any)
	if not Tuning.LOW then
		return
	end
	local roads: { any }, under: { any } = {}, {}
	local parts: { { any } } = { {}, {}, {} }
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			if PAVED[p.Name] then
				table.insert(roads, (topFace(p)))
			elseif PLACE[p.Name] then
				table.insert(parts[PLACE[p.Name]], p)
			end
		end
	end
	-- (a level road has no folds)
	local low, high = math.huge, -math.huge
	for _, q in roads do
		for k = 1, 4 do
			low, high = math.min(low, q[k].Y), math.max(high, q[k].Y)
		end
	end
	if high - low < 1e-3 then
		return
	end
	for place, list in parts do
		local least = if place == 1 then Tuning.SHOULDER_TOP / 2 else Tuning.MARK_TOP / 2
		local tops: { any } = {}
		for _, p in list do
			Config.rest()
			local q, up = topFace(p)
			if not q then
				continue
			end
			-- (most of it lies over this where two of what's under it meet: at a corner of that, or on a side of this)
			local need = 0
			local function clear(y: number?, over: number, own: number?)
				if y and own and y + over - own > need and y + over - own < MOST_RAISED then
					need = y + over - own
				end
			end
			local wedge = q[3] == q[4]
			local middle = if wedge then (q[1] + q[2] + q[3]) / 3 else (q[1] + q[3]) / 2
			for k = 1, if wedge then 3 else 4 do
				local c, e = q[k], q[if k == (if wedge then 3 else 4) then 1 else k + 1]
				local n = math.clamp(math.ceil((e - c).Magnitude / 0.25), 1, 800)
				for i = 0, n - 1 do
					local o = c:Lerp(e, i / n)
					o += (middle - o) * math.min(0.02 / math.max((middle - o).Magnitude, 0.05), 0.4)
					clear(topOver(roads, o.X, o.Z, o.Y), least, o.Y)
					clear(topOver(under, o.X, o.Z, o.Y), Tuning.TOP_CLEAR, o.Y)
				end
			end
			local x0, x1 = math.min(q[1].X, q[2].X, q[3].X, q[4].X), math.max(q[1].X, q[2].X, q[3].X, q[4].X)
			local z0, z1 = math.min(q[1].Z, q[2].Z, q[3].Z, q[4].Z), math.max(q[1].Z, q[2].Z, q[3].Z, q[4].Z)
			for _, list in { roads, under } do
				for cx = math.floor(x0 / TOP_CELL), math.floor(x1 / TOP_CELL) do
					for cz = math.floor(z0 / TOP_CELL), math.floor(z1 / TOP_CELL) do
						for _, n in list.grid and list.grid[cx * 1e6 + cz] or {} do
							for k = 1, 4 do
								local v = list[n][k]
								if v.X > x0 and v.X < x1 and v.Z > z0 and v.Z < z1 then
									clear(v.Y, if list == roads then least else Tuning.TOP_CLEAR,
										triangleAt(q[1], q[2], q[3], v.X, v.Z) or triangleAt(q[1], q[3], q[4], v.X, v.Z))
								end
							end
						end
					end
				end
			end
			if need > 1e-4 then
				local by = up * (need * up.Y)
				for _, one in if place == 2 then p.Parent:GetChildren() else { p } do
					if place ~= 2 then
						local cf, more = one.CFrame, by.Magnitude
						local size = one.Size
						one.Size = Vector3.new(size.X + (if math.abs(cf.XVector:Dot(up)) > 0.9 then more else 0),
							size.Y + (if math.abs(cf.YVector:Dot(up)) > 0.9 then more else 0),
							size.Z + (if math.abs(cf.ZVector:Dot(up)) > 0.9 then more else 0))
						one.CFrame = cf + by / 2
					elseif COVER[one.Name] then
						one.CFrame += by
					end
				end
				for k = 1, 4 do
					q[k] += by
				end
			end
			table.insert(tops, q)
		end
		table.move(tops, 1, #tops, #under + 1, under)
	end
end

-- Splits a line from offsetPath (points poly, lifts lift, centerline distances along, with along.runs when it has
-- them; total = centerline length)
-- by centerline distance: ranges = { { s0, s1, style } } restyle those stretches (style "Gap" leaves them out; later
-- ranges win where they overlap), the rest keeps style. Returns open pieces { poly, lift, style, map } (map[j] =
-- index of the line point at or before piece point j), or nil if no range touches the line.
local function splitLine(poly, lift, along, closed, total, style, ranges): any
	local pts, lifts, map, at = table.clone(poly), table.clone(lift), table.create(#poly), table.create(#poly)
	for k = 1, #poly do
		-- running max: points on a tight inner bend can project slightly out of order
		at[k] = if k == 1 then along[1] else math.max(at[k - 1], along[k])
		map[k] = k
	end
	if closed then
		table.insert(pts, poly[1])
		table.insert(lifts, lift[1])
		table.insert(at, at[1] + total)
		table.insert(map, 1)
	end
	local m = #pts
	local lo, hi = at[1], at[m]
	local function inside(x, r)
		if closed and total > 0 and r[2] - r[1] < total then
			return (x - r[1]) % total <= r[2] - r[1]
		end
		return x >= r[1] and x <= r[2]
	end
	local cuts = { lo, hi }
	for _, r in ranges do
		for _, s in { r[1], r[2] } do
			for shift = if closed then -1 else 0, if closed then 1 else 0 do
				local x = s + shift * total
				if x > lo and x < hi then
					table.insert(cuts, x)
				end
			end
		end
	end
	table.sort(cuts)
	local spans = {}
	for i = 1, #cuts - 1 do
		local p, q = cuts[i], cuts[i + 1]
		if q - p > 1e-6 then
			local mid, st = (p + q) / 2, style
			for _, r in ranges do
				if inside(mid, r) then
					st = r[3]
				end
			end
			local last = spans[#spans]
			if last and last[3] == st then
				last[2] = q
			else
				table.insert(spans, { p, q, st })
			end
		end
	end
	if #spans <= 1 and (not spans[1] or spans[1][3] == style) then
		return nil
	end

	-- point at centerline distance x (k = the run it lies on): on the run beside the piece whose stretch holds x, where
	-- runs are measured (see offsetPath), else the nearest end of a run (the inside of a bend)
	local runs: any = along.runs
	local function cutAt(x: number): (any, number, number)
		-- (round a closed line, its end is back on its first point, past the run closing it)
		if closed and x >= hi - 1e-9 then
			return pts[m], lifts[m], m - 1
		end
		if runs then
			local bestK, bestT, bestD = 1, 0, math.huge
			for k = 1, m - 1 do
				local a0, a1 = runs.from[k], runs.to[k]
				local lo2, hi2 = math.min(a0, a1), math.max(a0, a1)
				if math.max(lo2, runs.lo[k]) <= math.min(hi2, runs.hi[k]) then
					lo2, hi2 = math.max(lo2, runs.lo[k]), math.min(hi2, runs.hi[k])
				end
				local d = if x < lo2 then lo2 - x elseif x > hi2 then x - hi2 else 0
				if d < bestD - 1e-9 then
					bestK, bestD = k, d
					bestT = if math.abs(a1 - a0) > 1e-9 then math.clamp((x - a0) / (a1 - a0), 0, 1) else 0
				end
			end
			return pts[bestK]:Lerp(pts[bestK + 1], bestT), math.max(lifts[bestK], lifts[bestK + 1]), bestK
		end
		local k = 1
		while k < m - 1 and at[k + 1] < x do
			k += 1
		end
		local span = at[k + 1] - at[k]
		local t = if span > 1e-9 then math.clamp((x - at[k]) / span, 0, 1) else 0
		return pts[k]:Lerp(pts[k + 1], t), math.max(lifts[k], lifts[k + 1]), k
	end
	local pieces = {}
	for _, sp in spans do
		if sp[3] ~= "Gap" then
			local a, liftA, kA = cutAt(sp[1])
			local b, liftB, kB = cutAt(sp[2])
			local piecePts, pieceLift, pieceMap = { a }, { liftA }, { map[kA] }
			for k = kA + 1, kB do
				local keep = if runs then (pts[k] - a).Magnitude > 1e-6 and (pts[k] - b).Magnitude > 1e-6
					else at[k] > sp[1] and at[k] < sp[2]
				if keep then
					table.insert(piecePts, pts[k])
					table.insert(pieceLift, lifts[k])
					table.insert(pieceMap, map[k])
				end
			end
			table.insert(piecePts, b)
			table.insert(pieceLift, liftB)
			table.insert(pieceMap, map[kB])
			local len = 0
			for j = 2, #piecePts do
				len += (piecePts[j] - piecePts[j - 1]).Magnitude
			end
			if len > 0.05 then
				table.insert(pieces, { poly = piecePts, lift = pieceLift, style = sp[3], map = pieceMap, from = sp[1], to = sp[2] })
			end
		end
	end
	-- (round a closed line, the piece running to its end and the one starting it carry on into each other: one piece)
	local first, last = pieces[1], pieces[#pieces]
	if closed and #pieces >= 2 and first.from <= lo + 1e-9 and last.to >= hi - 1e-9 and first.style == last.style then
		local poly2, lift2, map2 = table.clone(last.poly), table.clone(last.lift), table.clone(last.map)
		for k = if (first.poly[1] - poly2[#poly2]).Magnitude < 1e-6 then 2 else 1, #first.poly do
			table.insert(poly2, first.poly[k])
			table.insert(lift2, first.lift[k])
			table.insert(map2, first.map[k])
		end
		pieces[#pieces] = { poly = poly2, lift = lift2, style = last.style, map = map2, from = last.from, to = first.to + total }
		table.remove(pieces, 1)
	end
	return pieces
end

-- The headings of barriers in other models that a piece of a line (centerline distances from..to, see splitLine) runs
-- on into at the ends of gaps: a ramp's barrier carrying on from the road's (see rampOpenings), or a junction corner's
-- (and where that joint is, startAt / finishAt: see buildJoined). For emitBarrier.
local function gapJoins(gaps: any, from: number?, to: number?, closed: boolean, total: number): any
	local joins: any = nil
	local function near(s: number, x: number): boolean
		local d = s - x
		return math.abs(if closed and total > 0 then (d + total / 2) % total - total / 2 else d) < 1e-3
	end
	for _, g: any in gaps or {} do
		if g.joinLo and to and near(to, g[1]) then
			joins = joins or {}
			joins.finish, joins.finishAt = g.joinLo, g.joinLoAt
		end
		if g.joinHi and from and near(from, g[2]) then
			joins = joins or {}
			joins.start, joins.startAt = g.joinHi, g.joinHiAt
		end
	end
	return joins
end

-- A Solid, Dashed or Dotted line along poly (see offsetPath): Dashed with the dash settings, Dotted in short dashes 3
-- studs long and apart (where traffic crosses a bike lane, and lines guiding turns through an intersection; cross: beside
-- the dashes of those cross-sections, see emitDashed). top (optional): how far a solid line's top sits above the line
-- (default MARK_TOP). joined: as for emitDashed.
local function emitLine(parent: any, src: any, poly: any, closed: boolean, width: number, style: string, lift: any, chordDip: any, top: number?, cross: { any }?, joined: any?): number
	if style == "Gap" then
		return 0
	elseif style == "Dashed" then
		return (emitDashed(parent, src, poly, closed, width, S.DashLength, S.GapLength, lift, chordDip, nil, nil, nil, nil, joined))
	elseif style == "Dotted" then
		return (emitDashed(parent, src, poly, closed, width, 3, 3, lift, chordDip, nil, nil, cross))
	end
	return emitPolyline(parent, src, poly, closed, width, lift, top)
end

-- Emits a line from offsetPath whole, or in the pieces ranges cut it into (see splitLine), none a speck left between
-- gaps (under 0.3 studs long); cross: as for emitLine. joined (optional; an open one): { start, finish } = whether it carries on into
-- another road's there.
local function emitLineRanges(parent: any, src: any, poly: any, lift: any, along: any, closed: boolean, total: number, width: number, style: string, ranges: any, chordDip: any, cross: { any }?, joined: any?): number
	local pieces = ranges and splitLine(poly, lift, along, closed, total, style, ranges)
	if not pieces then
		return emitLine(parent, src, poly, closed, width, style, lift, chordDip, nil, cross, joined)
	end
	local made = 0
	for _, pc in pieces do
		local len = 0
		for k = 2, #pc.poly do
			local d = pc.poly[k] - pc.poly[k - 1]
			len += Vector3.new(d.X, 0, d.Z).Magnitude
		end
		if len >= 0.3 then
			local dip = chordDip and function(a, b, k1, k2)
				return chordDip(a, b, pc.map[k1], pc.map[k2])
			end
			made += emitLine(parent, src, pc.poly, false, width, pc.style, pc.lift, dip, nil, cross, if joined
				then { start = joined.start and pc.from <= along[1] + 1e-6, finish = joined.finish and pc.to >= along[#along] - 1e-6 }
				else nil)
		end
	end
	return made
end

return {
	withLength = withLength,
	emitStrip = emitStrip,
	emitRightWedge = emitRightWedge,
	emitTriangle = emitTriangle,
	wedgeOf = wedgeOf,
	plainBlock = plainBlock,
	twistedJoints = twistedJoints,
	sectionPoint = sectionPoint,
	fitsTwisted = fitsTwisted,
	twistedSplit = twistedSplit,
	emitTwisted = emitTwisted,
	emitSlab = emitSlab,
	emitPrism = emitPrism,
	capReach = capReach,
	eachRun = eachRun,
	deepOf = deepOf,
	emitPolyline = emitPolyline,
	walker = walker,
	emitDashed = emitDashed,
	topOver = topOver,
	topDip = topDip,
	settle = settle,
	splitLine = splitLine,
	gapJoins = gapJoins,
	emitLine = emitLine,
	emitLineRanges = emitLineRanges,
}
