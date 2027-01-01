--[[
	BuildGenerated: Builds a Generated road's model (buildGenerated).
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local Mirror = require(script.Parent.Mirror)
local CustomMaterials = require(script.Parent.CustomMaterials)
local OffsetPath = require(script.Parent.OffsetPath)
local Emit = require(script.Parent.Emit)
local Barrier = require(script.Parent.Barrier)
local Lanes = require(script.Parent.Lanes)
local RoadSurface = require(script.Parent.RoadSurface)
local LaneEnds = require(script.Parent.LaneEnds)
local Platform = require(script.Parent.Platform)
local BankFill = require(script.Parent.BankFill)
local Driveways = require(script.Parent.Driveways)
local RingPaving = require(script.Parent.RingPaving)
local Street = require(script.Parent.Street)
local StreetParts = require(script.Parent.StreetParts)

local S = Config.S
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local pieceHeight = OffsetPath.pieceHeight
local offsetPath = OffsetPath.offsetPath
local surfaceTop = OffsetPath.surfaceTop
local emitStrip = Emit.emitStrip
local emitRightWedge = Emit.emitRightWedge
local emitTriangle = Emit.emitTriangle
local emitPolyline = Emit.emitPolyline
local emitDashed = Emit.emitDashed
local topOver = Emit.topOver
local topDip = Emit.topDip
local splitLine = Emit.splitLine
local gapJoins = Emit.gapJoins
local emitLineRanges = Emit.emitLineRanges
local emitBarrier = Barrier.emitBarrier
local sidewalkOn = Lanes.sidewalkOn
local edgeLineAt = Lanes.edgeLineAt
local markingLines = Lanes.markingLines
local shoulderSpan = Lanes.shoulderSpan
local parkingSpan = Lanes.parkingSpan
local stallLayout = Lanes.stallLayout
local reservedLanes = Lanes.reservedLanes
local reservedReach = Lanes.reservedReach
local ARROW_STROKES = Lanes.BIKE_ARROW
local LANE_GLYPHS = Lanes.LANE_GLYPHS
local roadSurface = RoadSurface.roadSurface
local emitPlatform = Platform.emitPlatform
local emitFill = BankFill.emitFill
local Ring = RingPaving.Ring
local Tuning = Config.Tuning

-- A line of points pts (in plan: a lane's middle) moved `reach` studs out toward `side` (its right: 1, left: -1),
-- mitred at each bend, a sharp one no further out than four times the reach; isClosed: pts[#pts] is pts[1] again, the
-- bend there mitred too; as high as a banked road leans there (see Banking). Also each point's bend there: the angle in
-- radians between the runs either side. Nil where the line has no length.
local function besideLine(pts: { any }, side: number, reach: number, isClosed: boolean): ({ any }?, { number })
	local m = #pts
	local outs: { [number]: any } = {}
	for j = 2, m do
		local v = pts[j] - pts[j - 1]
		local flat = Vector3.new(v.X, 0, v.Z)
		if flat.Magnitude > 1e-6 then
			outs[j] = Vector3.new(-flat.Z, 0, flat.X).Unit * side
		end
	end
	-- (the run before point k, or after it, with a direction: the nearest, on round a loop)
	local function near(k: number, after: boolean): any
		local j = if after then k + 1 else k
		for _ = 1, m do
			if j > m or j < 2 then
				if not isClosed then
					return nil
				end
				j = if j > m then 2 else m
			end
			if outs[j] then
				return outs[j]
			end
			j += if after then 1 else -1
		end
		return nil
	end
	local line, bends = table.create(m), table.create(m, 0)
	for k = 1, m do
		local o1, o2 = near(k, false), near(k, true)
		o1, o2 = o1 or o2, o2 or o1
		if not o1 then
			return nil, bends
		end
		bends[k] = math.acos(math.clamp(o1:Dot(o2), -1, 1))
		local mo = o1 + o2
		if mo.Magnitude < 1e-3 then
			line[k] = pts[k] + Banking.lean(pts[k], o2 * reach)
		else
			mo = mo.Unit
			line[k] = pts[k] + Banking.lean(pts[k], mo * (reach / math.max(mo:Dot(o2), 0.25)))
		end
	end
	return line, bends
end

-- Where a line from a toward b first crosses polyline `line` (in plan, at about the same height: another level of the
-- road passing over or under doesn't count), if it does a hundredth of a stud or more before b: how far along it, as a
-- fraction, the sine and cosine of the angle they cross at, and the index of the point that crossed run starts from;
-- else nil. keep (optional): which of line's runs count (by that index). (Through a grid of line's runs, made the first
-- time it's asked, CROSS_CELL studs square.)
local CROSS_CELL = 16
local function crossingOf(line: { any }, a: any, b: any, keep: ((number) -> boolean)?): (number?, number, number, number)
	local rx, rz = b.X - a.X, b.Z - a.Z
	local rl = math.sqrt(rx * rx + rz * rz)
	local best: number?, sn, cs, at = nil, 1, 0, 0
	if rl < 1e-6 then
		return nil, sn, cs, at
	end
	local grid: any = (line :: any).grid
	if not grid then
		grid = {}
		for j = 1, #line - 1 do
			local p, q = line[j], line[j + 1]
			for cx = math.floor(math.min(p.X, q.X) / CROSS_CELL), math.floor(math.max(p.X, q.X) / CROSS_CELL) do
				for cz = math.floor(math.min(p.Z, q.Z) / CROSS_CELL), math.floor(math.max(p.Z, q.Z) / CROSS_CELL) do
					local key = cx .. ":" .. cz
					grid[key] = grid[key] or {}
					table.insert(grid[key], j)
				end
			end
		end;
		(line :: any).grid = grid
	end
	local seen: { [number]: boolean } = {}
	for cx = math.floor(math.min(a.X, b.X) / CROSS_CELL), math.floor(math.max(a.X, b.X) / CROSS_CELL) do
		for cz = math.floor(math.min(a.Z, b.Z) / CROSS_CELL), math.floor(math.max(a.Z, b.Z) / CROSS_CELL) do
			for _, j in grid[cx .. ":" .. cz] or {} do
				if not seen[j] then
					seen[j] = true
					local p, q = line[j], line[j + 1]
					local sx, sz = q.X - p.X, q.Z - p.Z
					local sl = math.sqrt(sx * sx + sz * sz)
					local den = rx * sz - rz * sx
					if sl > 1e-6 and math.abs(den) > 1e-9 * rl * sl and (keep == nil or keep(j)) then
						local t = ((p.X - a.X) * sz - (p.Z - a.Z) * sx) / den
						local u = ((p.X - a.X) * rz - (p.Z - a.Z) * rx) / den
						local level = math.abs((a.Y + (b.Y - a.Y) * t) - (p.Y + (q.Y - p.Y) * u)) <= Tuning.LEVEL_GAP
						if t > 1e-6 and t < 1 - 0.01 / rl and u >= -1e-6 and u <= 1 + 1e-6 and level and (best == nil or t < best) then
							best, sn, cs, at = t, math.abs(den) / (rl * sl), math.abs(rx * sx + rz * sz) / (rl * sl), j
						end
					end
				end
			end
		end
	end
	return best, sn, cs, at
end

-- opts (all optional): levelBias = whole LEVEL_STEPs to raise every piece by and levelSign = which way overlapping
-- boxes alternate (-1: a ramp's go under), follow / clip = joints lying on another surface / trimmed at its edge (see
-- roadSurface),
-- lineRanges[side] / barrierGaps[side] / shoulderGaps[side] / sidewalkGaps[side] = ranges (see splitLine) restyling
-- the edge line / leaving out the edge barrier / emergency lane / sidewalk on that side (1 = right, -1 = left) for
-- ramp openings and intersections, coreRanges / medianGaps = ranges for the other lines / the median barrier (across
-- an intersection), noMarkings / noBarriers / noShoulders / noSidewalks / noPlatform to leave those out, platformBase /
-- platformMouths = where the platform rises and bridges to another road's (see emitPlatform), linkStart / linkFinish =
-- that open end carries on into another road, end to end (see resolveLinks): everything along the road runs right to it
-- (linkLevels = the heights of the pieces there when the road is laid out whole, for a stretch of it: see roadSurface;
-- followStart / followFinish = this road carries on from that one there, see emitBarrier), bays / midBays = added turn
-- lanes at an end / before a junction it runs through, bayLines / turnRanges = their lines (see buildJoined),
-- bikeRanges[side] = ranges restyling a bike lane's paint after its gaps (shoulderGaps): Dotted, in dashes where
-- traffic crosses it, bikeOuter[side] = where a line runs along its outer side (across a road's mouth), bikePast[side] =
-- where one runs just past that side (a bike pocket's, where traffic weaves across it), and bikeLineGaps[side] = where
-- its own line past an emergency lane (see laneLayout) opens besides (marks across it); the lines beside its dashed
-- paint dash beside its dashes. parkingGaps[side] = where a parking lane is left out besides its emergency lane's gaps
-- (up to a stop line with no crosswalk). driveways = the driveway entrances along it (see Driveways.placed), street = the speed
-- bumps, crosswalks, manhole covers, storm drains and furniture along it (see Street.placed; ground: see StreetParts.lay), gates = where a
-- level crossing's gates come down over it (see Crossings.openings).
-- ring: the road is a roundabout's ring (bike symbols in each stretch of its bike lane between the roads coming in).
-- Returns the model, part counts, and { roundAt, total = centerline length, layout }.
local function buildGenerated(pd: any, src: any, opts: any): (any, any, any)
	opts = opts or {}
	local W, T, lw = S.Width, S.Thickness, S.LineWidth
	-- (lw: how wide a bike lane's lines are, stalls' and what's hatched; those between its lanes and along its edges, see Lanes.lineWidth)
	local laneLineW, edgeLineW = Lanes.lineWidth("Lane"), Lanes.lineWidth("Edge")
	local halfW = W / 2
	local path, closed, segs = pd.path, pd.closed, pd.segs
	local bias = (opts.levelBias or 0) * Tuning.LEVEL_STEP
	if opts.linkStart or opts.linkFinish then
		-- (a stretch ending where the road meets another end to end, its piece there at the height the road laid out whole
		-- gives it: see roadSurface)
		pd.joined = { start = opts.linkStart == true, finish = opts.linkFinish == true, levels = opts.linkLevels }
	end
	local roundAt, corners = roadSurface(pd, halfW, bias, opts.levelSign, opts.follow, opts.clip)

	local model = Instance.new("Model")
	model.Name = "Road"
	local stats = {
		surface = 0, corner = 0, marking = 0, barrier = 0, shoulder = 0, sidewalk = 0, platform = 0, bike = 0, parking = 0,
		lanes = 0, fill = 0, street = 0,
	}
	-- (the road's own parts made for a piece laid level where it would have taken its turn in height, on a road made into
	-- meshes, carry how far it would have stood, should they be left as parts: see roadSurface, GeneratedMeshes.convert)
	local function lifting(sg: any?)
		local v = if sg and sg.lift and sg.lift ~= 0 then sg.u * sg.lift else nil
		for _, base in { src.road.base, src.wedge, src.corner } do
			base:SetAttribute(Config.LIFT_ATTRIBUTE, v)
		end
	end

	if opts.slab and closed then
		-- a roundabout's ring (see Ring): paved all across out to its outer edge (its island stands on that), fewer parts
		-- than its pieces; its platform likewise, under it and out under a sidewalk and the overhang (a cul-de-sac's, turned as its
		-- road runs in to it: in strips across that)
		local along: any = nil
		if opts.slab == "turned" then
			local middle = Vector3.zero
			for _, p in path do
				middle += p / #path
			end
			along = Vector3.new(path[1].X - middle.X, 0, path[1].Z - middle.Z).Unit
		end
		stats.surface += Ring.pave(model, src.road, src.wedge, Ring.outline(path, segs, halfW), T, "Road", along)
		if src.platform and not opts.noPlatform then
			local pf = src.platform
			local band = (if S.RightSidewalk then S.SidewalkWidth else 0) + math.max(S.PlatformOverhang, 0)
			local poly = Ring.outline(path, segs, halfW + band)
			for k, q in poly do
				poly[k] = q - Vector3.new(0, T, 0)
			end
			stats.platform += Ring.pave(model, { base = pf.part(), tile = 0 }, pf.part("Wedge"), poly, math.max(S.PlatformDepth, 0.05),
				"Platform", along)
		end
		opts = table.clone(opts)
		opts.noPlatform = true
		corners = {}
	end
	-- the road's own pieces (see roadSurface) and its sharp corners' cylinders; on a road with an open median, all but its
	-- gap, once the lanes are laid out (see emitOpenSurface)
	local openMedian = S.TwoWay and S.MedianType == "Open" and not (opts.slab and closed)
	local function emitPieces()
		for _, sg in (if opts.slab and closed then {} else segs) do
			lifting(sg)
			if sg.tri then
				for _, t in sg.tri do
					stats.surface += emitTriangle(model, src.wedge, t[1], t[2], t[3], T, "Road")
				end
			else
				stats.surface += emitStrip(model, src.road, sg.a - sg.d * sg.e0, sg.b + sg.d * sg.e1, W, T, sg.raise, "Road")
				for _, t in sg.fillers or {} do
					stats.surface += emitRightWedge(model, src.wedge, t[1], t[2], t[3], T, "Road")
				end
				for _, t in sg.fans or {} do
					stats.surface += emitTriangle(model, src.wedge, t[1], t[2], t[3], T, "Road")
				end
			end
		end
		lifting(nil)
	end
	local function emitCorner(c: any)
		local p = src.corner:Clone()
		p.Size = Vector3.new(T, W, W)
		local side = (c.r - c.u * c.r:Dot(c.u)).Unit
		-- (a level under the pieces reaching over it, or level with them on a road made into meshes: see roadSurface)
		local top = c.top
		p.CFrame = CFrame.fromMatrix(c.pos + c.u * (top - T / 2), c.u, side)
		if c.lift and c.lift ~= 0 then
			p:SetAttribute(Config.LIFT_ATTRIBUTE, c.u * c.lift)
		end
		p.Parent = model
		stats.corner += 1
	end
	if not openMedian then
		emitPieces()
		for _, c in corners do
			emitCorner(c)
		end
	end

	local total = 0
	for _, sg in segs do
		total += sg.len
	end
	local function walked(side: number): boolean
		return src.sidewalk ~= nil and not opts.noSidewalks and sidewalkOn(side)
	end
	-- its driveway entrances, where they fit, and what stands along the road open for them (see Driveways)
	local driveways: { any } = {}
	if opts.driveways then
		opts, driveways = Driveways.open(opts, closed, total, walked)
	end
	-- The pieces a flare (fl: from fl.at on piece fl.i, along fl.into) widens along, as far as `need` studs from fl.at:
	-- { sg, near (where it starts on that piece), into, tA / tB (studs from fl.at along the road at its ends), joint (with
	-- the next: tau = tan of half its turn, sign = the turn's, see pd.turn), stop (the same, of a bend they end at) }, a
	-- piece running straight on at the same height taken in, on to where the road ends, bends sharply (for what widens by
	-- up to `wide` round it) or isn't a box; and how far they reach (need at most).
	local function flarePieces(fl: any, need: number, wide: number): ({ any }, number)
		local n = #segs
		local step = if fl.into:Dot(fl.sg.d) > 0 then 1 else -1
		local i, sg = fl.i, fl.sg
		local tB = if step > 0 then (sg.b - fl.at):Dot(sg.d) else (fl.at - sg.a):Dot(sg.d)
		local list: { any } = { { sg = sg, near = fl.at, into = sg.d * step, tA = 0, tB = tB } }
		local own = tB
		for _ = 1, n - 1 do
			if tB >= need then
				break
			end
			local j, v = i + step, if step > 0 then i + 1 else i
			if closed then
				j, v = (j - 1) % n + 1, (v - 1) % n + 1
			elseif j < 1 or j > n then
				break
			end
			local nxt = segs[j]
			local phi = pd.turn[v] or 0
			local last = list[#list]
			if math.abs(phi) < 1e-4 and nxt.d:Dot(sg.d) > 1 - 1e-9 and nxt.raise == sg.raise and not (nxt.tri or nxt.faces) then
				-- (straight on: one piece)
				last.tB += nxt.len
				own += nxt.len
			else
				-- (each piece cut back to the bend's bisector across what widens: no more than 0.45 of it at either end; but a
				-- bay's first piece before a junction the road runs through is only what lies past that road's edge: it goes on
				-- round the bend however short that is)
				local tau = math.tan(math.abs(phi) / 2)
				local reach = (halfW + wide) * tau / math.max(nxt.flat or 1, 0.2)
				local tight = reach > 0.45 * (if #list == 1 and fl.toward then nxt.len else math.min(own, nxt.len))
				if nxt.tri or nxt.faces or roundAt[v] or math.abs(phi) > math.rad(45) or tight then
					last.stop = if roundAt[v] then nil else { tau = tau, sign = phi }
					break
				end
				last.joint = { tau = tau, sign = phi }
				list[#list + 1] = { sg = nxt, near = if step > 0 then nxt.a else nxt.b, into = nxt.d * step, tA = tB, tB = tB + nxt.len }
				own = nxt.len
			end
			i, sg = j, nxt
			tB += nxt.len
		end
		return list, math.min(tB, need)
	end
	-- Lays what a flare widens the road by on `side` (1: its right), out past `base` studs from the centerline, along its
	-- pieces (see flarePieces): w(t) wide t studs along from fl.at, w up to hold and narrowing to nothing over len past
	-- that, from t0 on. On each piece a box as wide as its narrower end and a right wedge for the rest, meeting the next
	-- piece's along the bisector of the bend between them (as the road's own do on the flat, see roadSurface): a wedge
	-- fills each box out to it, and where it narrows from a bend, the rest is two wedges. box(pc, x0, x1, l0, l1) and
	-- wedge(pc, f, p, q) (points { t, l }: studs along, out from the centerline; right angle at f) make the parts in piece
	-- pc's plane.
	local function widenAlong(pieces: { any }, w: number, hold: number, len: number, t0: number, base: number, side: number, box: any, wedge: any)
		local zoneEnd = hold + len
		local function width(t: number): number
			if t <= hold then
				return w
			end
			return if len > 1e-6 then w * math.max(0, 1 - (t - hold) / len) else 0
		end
		-- (a triangle as two right ones, split at the foot of its altitude onto its longest side)
		local function triangle(pc: any, a: any, b: any, c: any)
			local function d2(p: any, q: any): number
				return (p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2
			end
			local ab, bc, ca = d2(a, b), d2(b, c), d2(c, a)
			if ab >= bc and ab >= ca then
				a, b, c = c, a, b
			elseif ca >= bc and ca >= ab then
				a, b, c = b, c, a
			end
			local sx, sl = c[1] - b[1], c[2] - b[2]
			local len2 = sx * sx + sl * sl
			if len2 > 1e-9 then
				local u = math.clamp(((a[1] - b[1]) * sx + (a[2] - b[2]) * sl) / len2, 0, 1)
				local f = { b[1] + sx * u, b[2] + sl * u }
				wedge(pc, f, a, b)
				wedge(pc, f, a, c)
			end
		end
		for k, pc in pieces do
			-- (the first from t0 even short of where it starts: an end cut at a slant reaches back past its square end)
			local a, b = if k == 1 then t0 else math.max(pc.tA, t0), math.min(pc.tB, zoneEnd)
			if b - a > 1e-3 then
				local flat = math.max(pc.sg.flat or 1, 0.2)
				local cuts = { a }
				if hold > a + 1e-3 and hold < b - 1e-3 then
					table.insert(cuts, hold)
				end
				table.insert(cuts, b)
				for c = 1, #cuts - 1 do
					local ta, tb = cuts[c], cuts[c + 1]
					local wa, wb = width(ta), width(tb)
					local jA = if c == 1 and k > 1 and ta <= pc.tA + 1e-6 then pieces[k - 1].joint else nil
					local jB = if c == #cuts - 1 and tb >= pc.tB - 1e-6 then pc.joint else nil
					local tauA, tauB = if jA then jA.tau / flat else 0, if jB then jB.tau / flat else 0
					local outA, outB = jA ~= nil and side * jA.sign > 0, jB ~= nil and side * jB.sign > 0
					local ha, hb = base + wa, base + wb
					-- (the bisector at l studs out lies from the bend's square line: behind it at a piece's start on the
					-- bend's outside, ahead of it inside; the other way round at its end)
					local xa = ta + (if not jA then 0 elseif outA then -base * tauA else hb * tauA)
					local xb = tb + (if not jB then 0 elseif outB then base * tauB else -hb * tauB)
					if wb > 1e-3 then
						if xb - xa > 1e-3 then
							box(pc, xa, xb, base, hb)
						end
						if jA then
							if outA then
								wedge(pc, { xa, hb }, { xa, base }, { ta - hb * tauA, hb })
							else
								wedge(pc, { xa, base }, { xa, hb }, { ta + base * tauA, base })
							end
						end
						if jB then
							if outB then
								wedge(pc, { xb, hb }, { xb, base }, { tb + hb * tauB, hb })
							else
								wedge(pc, { xb, base }, { xb, hb }, { tb - base * tauB, base })
							end
						end
					end
					if wa - wb > 1e-3 then
						local xB = tb + (if not jB then 0 elseif outB then hb * tauB else -hb * tauB)
						-- (its tip right at a bend it doesn't go on round: on the bend's outside, out to the road's own corner there,
						-- as a sidewalk along it runs)
						if pc.stop and wb <= 1e-3 and tb >= pc.tB - 1e-6 and side * pc.stop.sign > 0 and walked(side) then
							xB = tb + base * pc.stop.tau / flat
						end
						if not jA then
							wedge(pc, { ta, hb }, { ta, ha }, { xB, hb })
						elseif outA then
							triangle(pc, { ta - ha * tauA, ha }, { ta - hb * tauA, hb }, { xB, hb })
						else
							local xA = ta + ha * tauA
							wedge(pc, { xA, hb }, { xA, ha }, { xB, hb })
							wedge(pc, { xA, hb }, { ta + hb * tauA, hb }, { xA, ha })
						end
					end
				end
			end
		end
	end
	-- A flare's full width and its taper (hold, len) made to end right on a bend they'd end just short of or past (its
	-- bisector crossing near where they do, see widenAlong: the bit of taper between would turn in at a slant several
	-- times its own), for what widens by up to w; its full width never ending short of `keep`.
	local function settleFlare(pieces: { any }, w: number, hold: number, len: number, keep: number?): (number, number)
		for _, pc in pieces do
			local jt = pc.joint
			if jt then
				local reach = 3 * (halfW + w) * jt.tau / math.max(pc.sg.flat or 1, 0.2) + 0.5
				if hold > 1e-6 and math.abs(hold - pc.tB) < reach and pc.tB >= (keep or 0) - 1e-6 then
					hold = pc.tB
				end
				if math.abs(hold + len - pc.tB) < reach and pc.tB > hold + 1e-3 then
					len = pc.tB - hold
				end
			end
		end
		return hold, len
	end
	-- Where it carries on end to end into a wider road (opts.merge, see buildNetwork), it widens to meet it: from that
	-- road's edge at the joint back to its own edge Merge Taper studs along per stud wider, within its end piece (clear of
	-- the bend at its other end, on the inside) where that's long enough, else on round its bends (up to half its length),
	-- and what runs along it moves out with its edges (see taper).
	local flares: any, flareTris: { any } = {}, {}
	-- (how much of its length end e's may take: half of it, but nearly all where its other end runs on into a road just like it)
	local function taperRoom(e: string): number
		local far = opts.merge and opts.merge[if e == "start" then "finish" else "start"]
		return if far and far.alike then total - 1 else total / 2 - 0.5
	end
	if opts.merge and not closed and S.MergeTaper > 0 then
		local reach = halfW + (if S.LeftSidewalk or S.RightSidewalk then S.SidewalkWidth else 0) + 2
		for _, e in { "start", "finish" } do
			local first = e == "start"
			local m: any = opts.merge[e]
			local sg = if first then segs[1] else segs[#segs]
			local delta = if m and (if first then opts.linkStart else opts.linkFinish) then m.W / 2 - halfW else 0
			if delta > 0.05 and not (sg.tri or sg.faces) then
				local fl: any = {
					delta = delta, sg = sg, i = if first then 1 else #segs, m = m, at = if first then sg.a else sg.b,
					into = if first then sg.d else -sg.d,
				}
				local turn = math.abs(pd.turn[if first then 2 else #path - 1] or 0)
				local room = sg.len - (reach + delta) * math.tan(math.min(turn, 2.8) / 2) - 1
				if #segs == 1 then
					room = math.min(room, taperRoom(e))
				end
				local want = S.MergeTaper * delta
				local len = math.min(want, room)
				if want > room + 1e-6 then
					local pieces, far = flarePieces(fl, math.min(want, taperRoom(e)), delta)
					if #pieces > 1 then
						len = math.max(far, len)
					end
				end
				-- (steeper than 10 degrees across, squeezed into a short end or a short Merge Taper: its full width held over
				-- its last few studs, so what runs along it meets the other road's square along the joint, its ends' corners
				-- not hanging past it)
				local hold = 0
				if len > 1e-6 and delta / len > math.tan(math.rad(10)) then
					hold = math.min(6, len / 3)
					len -= hold
				end
				fl.pieces = flarePieces(fl, hold + len + 4, delta)
				local held, settled = settleFlare(fl.pieces, delta, hold, len)
				fl.hold, fl.len = held, settled
				if settled >= 1 then
					flares[e] = fl
				end
			end
		end
	end
	-- Added turn lanes at a junction end (opts.bays, see buildJoined): it widens each side by w over hold from its end
	-- (a box, and a wedge where its end is cut at a slant), narrowing back over a taper before that, what runs along it
	-- moving out with its edges (see taper)
	for e, bay in (if closed then {} else opts.bays or {}) do
		local first = e == "start"
		local sg = if first then segs[1] else segs[#segs]
		flares[e] = {
			bay = bay, sg = sg, i = if first then 1 else #segs, at = if first then sg.a else sg.b, into = if first then sg.d else -sg.d,
			cut = if first then sg.startCut else sg.endCut,
		}
	end
	-- and before a junction it runs through (opts.midBays, see buildJoined): the same, from s (the bay's end each side
	-- along the other road's edge, bay.cuts[side] back from there), running back toward `toward` (1: along the road) on the
	-- straight, level piece it lies on (flareKeys: every flare's key, in order)
	local flareKeys = { "start", "finish" }
	for k, mb in opts.midBays or {} do
		local i, from = 1, 0
		while i < #segs and from + segs[i].len <= mb.s + mb.toward * 0.01 do
			from += segs[i].len
			i += 1
		end
		local sg = segs[i]
		if sg and not (sg.tri or sg.faces) then
			local key = "mid" .. k
			flares[key] = {
				bay = mb.bay, sg = sg, i = i, at = sg.a + sg.d * (mb.s - from), into = sg.d * mb.toward, toward = mb.toward,
			}
			table.insert(flareKeys, key)
		end
	end
	-- (a bay round the road's bends: its full width ending at a bend it would end just short of or past, inside it, see
	-- widenAlong; and no further than the road's pieces go on round its bends, its taper shortened first)
	for _, fl in flares do
		if fl.bay then
			local need, wide = 0, 0
			for _, side in { 1, -1 } do
				if fl.bay.w[side] > 0.05 then
					need = math.max(need, fl.bay.hold[side] + fl.bay.lens[side])
					wide = math.max(wide, fl.bay.w[side])
				end
			end
			local pieces, far = flarePieces(fl, need + 4, wide)
			fl.pieces = pieces
			for _, side in { 1, -1 } do
				local w = fl.bay.w[side]
				if w > 0.05 then
					local hold, len = fl.bay.hold[side], fl.bay.lens[side]
					-- (never short of where the junction lays it out at full width, bay.least: past its marks, and where a slip
					-- lane's curb return leaves it, its curb meeting it there; the taper squeezed into what's left instead)
					local keep = math.min(if fl.bay.least then fl.bay.least[side] or 0 else 0, hold, far)
					if hold + len > far then
						len = math.max(far - hold, math.min(w, far))
						hold = math.max(math.min(hold, far - len), keep)
					end
					hold, len = settleFlare(pieces, w, hold, len, keep)
					fl.bay.hold[side], fl.bay.lens[side] = hold, math.max(math.min(len, far - hold), 0)
				end
			end
		end
	end
	for _, fl in flares do
		local sg = fl.sg
		local function P(pc: any, t: number, l: number): any
			return pc.near + pc.into * (t - pc.tA) + pc.sg.r * l + pc.sg.u * pc.sg.raise
		end
		for _, side in { 1, -1 } do
			local w, hold, len, t0 = 0, 0, 0, 0
			if fl.bay then
				w, hold, len = fl.bay.w[side], fl.bay.hold[side], fl.bay.lens[side]
			else
				w, hold, len = fl.delta, fl.hold or 0, fl.len
			end
			if w > 0.05 then
				if fl.bay then
					-- (how far in from the end, along into, that end lies l studs right: cut along the other road's edge)
					local cut: any = if fl.into:Dot(sg.d) > 0 then sg.startCut else sg.endCut
					local intoF, rF = Vector3.new(fl.into.X, 0, fl.into.Z), Vector3.new(sg.r.X, 0, sg.r.Z)
					local function tEnd(l: number): number
						if not cut then
							return 0
						end
						local across = Vector3.new(-cut.Z, 0, cut.X)
						local den = intoF:Dot(across)
						return if math.abs(den) > 1e-6 then -l * rF:Dot(across) / den else 0
					end
					local l1, l2 = side * halfW, side * (halfW + w)
					local t1, t2 = tEnd(l1), tEnd(l2)
					if fl.bay.cuts then
						-- (before a junction it runs through: from where its end meets the road's edge, l1, to the widened one)
						t1, t2 = fl.bay.cuts[side][1], fl.bay.cuts[side][2]
					end
					t0 = math.max(t1, t2)
					if math.abs(t1 - t2) > 1e-3 then
						-- (on the piece it lies along: round a bend, not necessarily the first)
						local pc = fl.pieces[1]
						for _, q in fl.pieces do
							if q.tA <= (t1 + t2) / 2 then
								pc = q
							end
						end
						local t = if t1 < t2 then { P(pc, t2, l1), P(pc, t1, l1), P(pc, t2, l2) } else { P(pc, t1, l2), P(pc, t2, l2), P(pc, t1, l1) }
						lifting(pc.sg)
						stats.surface += emitRightWedge(model, src.wedge, t[1], t[2], t[3], T, "Road")
						lifting(nil)
						table.insert(flareTris, t)
					end
				end
				widenAlong(fl.pieces, w, hold, len, t0, halfW, side, function(pc: any, x0: number, x1: number, l0: number, l1: number)
					local mid = pc.sg.r * (side * (l0 + l1) / 2)
					lifting(pc.sg)
					stats.surface += emitStrip(model, src.road, pc.near + pc.into * (x0 - pc.tA) + mid,
						pc.near + pc.into * (x1 - pc.tA) + mid, l1 - l0, T, pc.sg.raise, "Road", pc.sg.u)
					lifting(nil)
					-- (the platform's: as triangles, see emitPlatform)
					table.insert(flareTris, { P(pc, x0, side * l0), P(pc, x0, side * l1), P(pc, x1, side * l0) })
					table.insert(flareTris, { P(pc, x1, side * l1), P(pc, x1, side * l0), P(pc, x0, side * l1) })
				end, function(pc: any, f: any, p: any, q: any)
					local t = { P(pc, f[1], side * f[2]), P(pc, p[1], side * p[2]), P(pc, q[1], side * q[2]) }
					lifting(pc.sg)
					stats.surface += emitRightWedge(model, src.wedge, t[1], t[2], t[3], T, "Road")
					lifting(nil)
					table.insert(flareTris, t)
				end)
			end
		end
	end
	-- Moves a line from offsetPath (poly, lift, at as it gives them) out with the flares: its end point shift(fl) studs
	-- right, back onto its own line at the flare's length (its points before that in proportion: one slid back from a
	-- bend, see offsetPath), where it gets a point; by a bay, all the way out over its hold from the road's end, then
	-- back in over its taper (a point where each starts). shift's second result: the other road
	-- has the same strip there, so the end gets the heading to give emitBarrier's joins (start / finish) for cutting it
	-- along the joint. half (optional) = half the line's width: where its square end now crosses the joint at a slant,
	-- it is pulled back clear of it (clear of the other road's line), or with the other road's same strip there, run on
	-- to close it (the strip's then raised a hair over that one). Returns the chordDip for the new points and those
	-- headings.
	-- Moves point k of a line (s along the centerline) sideways by d studs: along the road's right there (the bisector at
	-- a joint, as offsetPath sets a line's points), as far above the surface as before.
	local cumLen: { number } = table.create(#segs + 1, 0)
	for i, sg in segs do
		cumLen[i + 1] = cumLen[i] + sg.len
	end
	local function nudge(poly: any, k: number, s: number, d: number)
		local n = #segs
		if closed then
			s %= total
		end
		local i = 1
		while i < n and cumLen[i + 1] <= s - 1e-6 do
			i += 1
		end
		local sg = segs[i]
		local r = sg.r
		local other = if math.abs(s - cumLen[i]) < 1e-3 and (i > 1 or closed) then segs[if i > 1 then i - 1 else n]
			elseif math.abs(s - cumLen[i + 1]) < 1e-3 and (i < n or closed) then segs[if i < n then i + 1 else 1]
			else nil
		if other then
			local mid = sg.r + other.r
			if mid:Dot(sg.r) > 0.25 then
				r = mid / mid:Dot(sg.r)
			end
		end
		local q = poly[k]
		local to = q + Vector3.new(r.X, 0, r.Z) * d
		poly[k] = Vector3.new(to.X, q.Y + pieceHeight(sg, to) - pieceHeight(sg, q), to.Z)
	end
	-- The bend (path vertex) point q of a line lies at, on its bisector (as offsetPath sets a line's points round a bend),
	-- near s along the road; or nil.
	local function bendAt(q: any, s: number): number?
		local n = #segs
		if closed then
			s %= total
		end
		local i = 1
		while i < n and cumLen[i + 1] <= s - 1e-6 do
			i += 1
		end
		for _, v in { i, i + 1 } do
			local a = if v > 1 then v - 1 elseif closed then n else nil
			local b = if v <= n then v elseif closed then 1 else nil
			if a and b and a ~= b and math.abs(pd.turn[if v > n then 1 else v] or 0) >= 1e-4 then
				local m = segs[a].r + segs[b].r
				local p = path[if v > n then 1 else v]
				local mf = Vector3.new(m.X, 0, m.Z)
				if mf.Magnitude > 1e-6 then
					local w = Vector3.new(q.X - p.X, 0, q.Z - p.Z)
					if math.abs(w:Cross(mf.Unit).Y) < 1e-3 and w.Magnitude < 4 * halfW + 40 then
						return v
					end
				end
			end
		end
		return nil
	end
	local function taper(poly: any, lift: any, at: any, chordDip: any, shift: any, half: number?): (any, any)
		local heads: any = {}
		if next(flares) == nil or #poly < 2 then
			return chordDip, heads
		end
		-- the point each one now is, for chordDip: lo as a chord's start, hi as its end
		local lo, hi = table.create(#poly), table.create(#poly)
		for k = 1, #poly do
			lo[k], hi[k] = k, k
		end
		local added = false
		for _, e in flareKeys do
			local fl = flares[e]
			local by: number?, cut: boolean? = nil, nil
			if fl then
				by, cut = shift(fl, e)
			end
			local side = if by and by > 0 then 1 else -1
			if fl and by and math.abs(by) > 1e-3 and (not fl.bay or fl.bay.lens[side] > 1e-3) then
				-- (a bay before a junction the road runs through: from a tip within the line, back toward fl.toward)
				local mid = fl.toward ~= nil
				local first = if mid then fl.toward > 0 else e == "start"
				local runs = at.runs
				-- where point k lies along the road: measured on the piece its run toward the tip lies beside (a point at the
				-- inside corner of a bend would sit off by its setback on the other)
				local function pos(k: number): number
					if runs and first and k > 1 and runs.to[k - 1] then
						return runs.to[k - 1]
					elseif runs and not first and k < #poly and runs.from[k] then
						return runs.from[k]
					end
					return at[k]
				end
				-- (a point at a bend goes by the bend: the road widens to just this much there, along its bisector)
				local function spot(k: number): number
					local s = pos(k)
					local v = bendAt(poly[k], s)
					return if v then cumLen[v] + (if closed and s - cumLen[v] > total / 2 then total else 0) else s
				end
				local step = if first then 1 else -1
				local hold = if fl.bay then fl.bay.hold[side] else fl.hold or 0
				local len = if fl.bay then fl.bay.lens[side] else fl.len
				-- (measured from the road's end on its centerline for a bay, its end being cut at a slant)
				local from = if fl.bay then fl.bay.endS else pos(if first then 1 else #poly)
				-- run r (from point r to r + 1) gets a point at s; returns its index (a mid-road bay's tip, tipAt, moving
				-- along with what is put in before it)
				local tipAt = math.huge
				local function insert(r: number, s: number): number
					local r0 = if runs and runs.from[r] then runs.from[r] else at[r]
					local r1 = if runs and runs.to[r] then runs.to[r] else at[r + 1]
					local t = if math.abs(r1 - r0) > 1e-6 then math.clamp((s - r0) / (r1 - r0), 0, 1) else 0.5
					local i = r + 1
					table.insert(poly, i, poly[r]:Lerp(poly[i], t))
					table.insert(lift, i, lift[r] + (lift[i] - lift[r]) * t)
					table.insert(at, i, s)
					table.insert(lo, i, lo[i - 1])
					table.insert(hi, i, hi[i])
					if runs then
						table.insert(runs.from, i, s)
						table.insert(runs.to, i - 1, s)
						table.insert(runs.lo, i, runs.lo[i - 1])
						table.insert(runs.hi, i, runs.hi[i - 1])
					end
					added = true
					if i <= tipAt then
						tipAt += 1
					end
					return i
				end
				-- the run crossing s (from the last point before it) gets a point there (unless a bend's point lies just there)
				local function cutAt(s: number)
					local m = #poly
					for k = 1, m do
						if math.abs(spot(k) - s) <= 0.05 and bendAt(poly[k], pos(k)) then
							return
						end
					end
					local tip = if mid then tipAt elseif first then 1 else m
					local function before(k: number): boolean
						return if first then pos(k) < s - 0.05 else pos(k) > s + 0.05
					end
					local last = tip
					while last + step >= 1 and last + step <= m and before(last + step) do
						last += step
					end
					local nextK = last + step
					if not (nextK >= 1 and nextK <= m and math.abs(pos(nextK) - s) > 0.05) then
						return
					end
					-- (run r, from point r to r + 1, crosses it)
					insert(math.min(last, nextK), s)
				end
				if mid then
					-- a point at its tip, and one just past it the other way, which stays where it is: the line there lies in
					-- the junction's gaps (see buildJoined)
					local function pointAt(s: number): number?
						for r = 1, #poly - 1 do
							if math.abs(at[r] - s) <= 0.05 then
								return r
							elseif (at[r] - s) * (at[r + 1] - s) < 0 and math.abs(at[r + 1] - s) > 0.05 then
								return insert(r, s)
							end
						end
						return if math.abs(at[#poly] - s) <= 0.05 then #poly else nil
					end
					pointAt(from - step * 0.1)
					local i = pointAt(from)
					if not i then
						continue
					end
					tipAt = i
				end
				for _, d in (if hold > 0.05 then { hold, hold + len } else { len }) do
					cutAt(if first then from + d else from - d)
				end
				-- the points it moves: from its end (tip) to the last before the taper's
				local m = #poly
				local tip = if mid then tipAt elseif first then 1 else m
				local k = tip
				-- (a point at a bend, moved along its bisector, moves along the pieces either side too: where it now lies
				-- along each, for cutting the runs beside them square across, see offsetPath's along.runs)
				local function rerun(j: number)
					for _, r in { j, if j == 1 and closed then #poly else j - 1 } do
						local lo = if r >= 1 then runs.lo[r] else nil
						if lo and lo > -math.huge then
							for i, sg in segs do
								if math.abs(cumLen[i] - lo) < 1e-6 then
									local f = Vector3.new(sg.d.X, 0, sg.d.Z)
									if f.Magnitude > 1e-6 then
										local w = Vector3.new(poly[j].X - path[i].X, 0, poly[j].Z - path[i].Z)
										local a = cumLen[i] + w:Dot(f.Unit) / f.Magnitude
										if r == j then
											runs.from[r] = a
										else
											runs.to[r] = a
										end
									end
									break
								end
							end
						end
					end
				end
				while k >= 1 and k <= m and math.abs(pos(k) - from) < hold + len - 0.05 do
					local s = spot(k)
					local bend = runs ~= nil and bendAt(poly[k], pos(k)) ~= nil
					nudge(poly, k, s, by * math.clamp(1 - (math.abs(s - from) - hold) / len, 0, 1))
					if bend then
						rerun(k)
					end
					k += step
				end
				if mid then
					continue
				end
				if fl.bay and fl.cut then
					-- (its end, on the road's end cut along the other road's edge at a slant, slides along that instead, as
					-- far along the road as that lies where it now is)
					local cutF = Vector3.new(fl.cut.X, 0, fl.cut.Z)
					local rF = Vector3.new(fl.sg.r.X, 0, fl.sg.r.Z)
					local dF = Vector3.new(fl.sg.d.X, 0, fl.sg.d.Z)
					local across = if cutF.Magnitude > 1e-6 then cutF.Unit:Dot(rF) else 0
					if math.abs(across) > 0.05 and dF.Magnitude > 1e-6 then
						local slide = cutF.Unit * (by / across)
						poly[tip] += slide - fl.sg.r * by
						local moved = slide:Dot(dF.Unit)
						at[tip] += moved
						if runs and first and runs.from[1] then
							runs.from[1] += moved
						elseif runs and not first and runs.to[m - 1] then
							runs.to[m - 1] += moved
						end
					end
				end
				local nb = tip + step
				local v = poly[nb] - poly[tip]
				local way = fl.sg.d
				local ahead = math.abs(v:Dot(way))
				if half and ahead > 1e-6 then
					poly[tip] += v.Unit * ((if cut then -half else half) * math.abs(v:Dot(fl.sg.r)) / ahead)
				end
				if cut and v.Magnitude > 1e-6 then
					-- (the run's heading mirrored about the road's: their joint lies square across the road)
					local d = if first then v.Unit else -v.Unit
					heads[e] = way * (2 * d:Dot(way)) - d
				end
			end
		end
		local dip = chordDip
		if added and chordDip then
			dip = function(a: any, b: any, k1: number, k2: number): number
				return chordDip(a, b, lo[k1] or k1, hi[k2] or k2)
			end
		end
		return dip, heads
	end
	-- (the edge barriers' template and the median barrier's, each of its own type)
	local bt, mbt = src.barrier, src.medianBarrier
	local lines, layout = markingLines(bt and bt.width, mbt and mbt.width)
	-- this road's center lines (not a one-way road's left edge line in that color), as offsets from the middle of its lanes
	local ownCenters: { number } = {}
	for _, line in lines do
		if line[3] and not line[4] then
			table.insert(ownCenters, line[1] - layout.center)
		end
	end
	table.sort(ownCenters)
	-- (whether the road it meets as m, see meeting, has a bike lane's buffer on `side` as wide as this one's, or neither has)
	local function sameBuffer(m: any, side: number): boolean
		local own = if layout.spans[side].buffer then S.BikeBufferWidth else 0
		return math.abs(((m.bikeBuffer or {})[side] or 0) - own) < 1e-3
	end
	-- Where its lines meet those of the road it carries on into end to end (m, as seen from this one: see buildNetwork),
	-- as offsets across it ({ edge = [side], center, median, centers (offsets from center), laneW? }): that road's, where
	-- it's wider (this one widens to meet it) or where it is the joint's own (m.fixed: half of a two-way road's end and
	-- the one-way roads carrying its halves on, see buildNetwork); else, the two as wide, the layout both bend their
	-- lines toward (each working it out the same): each edge line where the road whose edge line stands further in has
	-- it (clear of its barrier or emergency lane), the median and its lines where the road with the wider one has them.
	local function meeting(m: any): any
		local theirs: { number } = m.centers or {}
		if m.fixed or m.W / 2 - halfW > 0.05 then
			return { edge = m.edge, center = m.center, median = m.median, centers = theirs, laneW = m.laneW }
		end
		local J: any = { edge = { [1] = math.min(layout.innerR, m.edge[1]), [-1] = math.min(layout.innerL, m.edge[-1]) } }
		if math.abs(m.median - layout.median) <= 1e-3 then
			J.median = layout.median
			J.center = if layout.median > 1e-3 then (layout.center + m.center) / 2 else (J.edge[1] - J.edge[-1]) / 2
			J.centers = if #theirs > #ownCenters then theirs else ownCenters
		elseif m.median > layout.median then
			J.median, J.center, J.centers = m.median, m.center, theirs
		else
			J.median, J.center, J.centers = layout.median, layout.center, ownCenters
		end
		return J
	end
	for _, fl in flares do
		if fl.m and not fl.bay then
			fl.J = meeting(fl.m)
		end
	end
	-- Where line (see markingLines) lies at the joint a flare meets (fl.J, see meeting), less where it lies here: edge
	-- lines on its edge lines, center lines on its center lines (the outermost: a median's; a single one on the right
	-- one, a second line parting from it for the left: line.split), the others in the same lane from the middle (the
	-- lanes this road lacks end there).
	local function lineShift(line: any, fl: any): number
		-- (a bike lane's own line past an emergency lane moves with that lane: see bikeShift)
		if line.bike then
			return 0
		end
		local bay = fl.bay
		if bay then
			-- (a bike lane by the curb swapping with the lanes turning past it, see buildJoined: its line in by their width,
			-- the lines among them out by its own; where they parted from the lanes going on stays, left out there)
			for side, sw in bay.swap or {} do
				if line[4] == side then
					return -side * sw.turn
				elseif not line[3] and not line[4] and side * line[1] > side * sw.at + 1e-3 then
					return side * sw.bike
				end
			end
			-- (by a bay: the edge lines out with the edges, the center lines and the lanes beyond them by as much as the
			-- middle moves, the lanes coming in by as much as they do: see TurnLanes' bayShifts; a bike lane's line
			-- with the lanes beside it, the turn lanes added past the bike lane, a bike pocket (bay.pocket[side], see
			-- Plan2.bikePocket): not one past an emergency lane, nor one staying by the curb, which move out with the edge)
			local pocket = line[4] and (if line[4] > 0 then S.RightBikeLane else S.LeftBikeLane) and not layout.spans[line[4]].out
				and not (bay.pocket and bay.pocket[line[4]] == false)
			if line[4] and not pocket then
				return line[4] * bay.w[line[4]]
			elseif line[3] and not line[4] then
				return bay.centerBy
			elseif line[1] < bay.lo - 1e-3 then
				return -bay.w[-1]
			elseif line[1] > bay.hi + 1e-3 then
				return bay.w[1]
			end
			return bay.laneBy or 0
		end
		local J = fl.J
		if not J then
			return 0
		end
		if line.split then
			return if fl == flares[line.split] then J.center + J.centers[1] - line[1] else 0
		end
		if line[4] then
			return line[4] * J.edge[line[4]] - line[1]
		end
		local a = line[1] - layout.center
		local target
		if line[3] then
			local lo, hi = J.centers[1], J.centers[#J.centers]
			if not lo then
				target = J.center + a
			elseif layout.median > 1e-3 and J.median > 1e-3 then
				target = J.center + a * J.median / layout.median
			elseif #ownCenters == 1 then
				target = J.center + hi
			else
				target = J.center + (if a < 0 then lo else hi)
			end
		elseif math.abs(a) < 1e-6 then
			target = J.center
		else
			local side = if a >= 0 then 1 else -1
			-- (the lanes either side of its median, or all of them on a one-way road)
			local laneW = J.laneW
				or (if S.TwoWay
					then (J.edge[side] - side * J.center - J.median) / S.LanesPerDirection
					else (J.edge[1] + J.edge[-1]) / layout.lanes)
			target = J.center + side * (J.median + (math.abs(a) - layout.median) / layout.laneW * laneW)
		end
		-- (none on top of an edge line there)
		local apart = ((line.width or laneLineW) + edgeLineW) / 2
		if target > J.edge[1] - apart or target < apart - J.edge[-1] then
			return 0
		end
		return target - line[1]
	end
	-- How a bike lane on `side` (its paint, symbols and lines) moves where the road widens or meets another (see taper):
	-- beside the edge line, with the lanes beside it as that line does (see lineShift); past an emergency lane, out with
	-- the edge as that lane does. strip: and whether it runs on over the other road's there, which carries one on in the
	-- same place (as far out: where the other's lies alike, its buffer as wide).
	local function bikeShift(side: number, strip: boolean?): (fl: any) -> (number, boolean)
		local out = layout.spans[side].out
		local edgeLine: any = { side * edgeLineAt(layout, side), "Solid", false, side }
		return function(fl: any): (number, boolean)
			local theirs = strip == true and not fl.bay and fl.m ~= nil and fl.m.bike ~= nil and fl.m.bike[side] == true
				and (fl.m.bikeOut ~= nil and fl.m.bikeOut[side] == true) == out and sameBuffer(fl.m, side)
			if not out then
				return lineShift(edgeLine, fl), theirs
			elseif fl.bay then
				return side * fl.bay.w[side], false
			end
			return side * fl.delta, theirs
		end
	end
	-- Joined end to end to a road as wide whose lines lie elsewhere (barriers, emergency lanes, a median, another kind of
	-- center line: see meeting), its lines bend over to meet theirs, Merge Taper studs along per stud the furthest moves
	-- (no further than taperRoom): a flare of its lines alone (fl.joint).
	if opts.merge and not closed and S.MergeTaper > 0 then
		for _, e in { "start", "finish" } do
			local first = e == "start"
			local m: any = opts.merge[e]
			if m and not flares[e] and (if first then opts.linkStart else opts.linkFinish) and m.twoWay == S.TwoWay
				and (math.abs(m.W / 2 - halfW) <= 0.05 or (m.fixed and m.W / 2 < halfW))
			then
				local sg = if first then segs[1] else segs[#segs]
				local fl: any = {
					delta = 0, joint = true, sg = sg, m = m, at = if first then sg.a else sg.b, into = if first then sg.d else -sg.d,
				}
				fl.J = meeting(m)
				local most = 0
				for _, line in lines do
					most = math.max(most, math.abs(lineShift(line, fl)))
				end
				if #ownCenters == 1 and #fl.J.centers >= 2 then
					most = math.max(most, math.abs(fl.J.center + fl.J.centers[1] - layout.center - ownCenters[1]))
				end
				-- (a joint's own layout: its lines parting over 4 studs at least)
				fl.len = math.min(if m.fixed then math.max(S.MergeTaper * most, 4) else S.MergeTaper * most, taperRoom(e) - 0.5)
				if most > 1e-3 and fl.len >= 2 then
					flares[e] = fl
				end
			end
		end
	end
	-- (how far a line among its lanes `at` out moves at a flare, whichever it is: a lane's boundary)
	local function boundaryShift(at: number, fl: any): number
		for _, line in lines do
			if not line.split and math.abs((line.boundary or line[1]) - at) < 1e-3 then
				return lineShift(line, fl)
			end
		end
		return lineShift({ at, "Solid", false }, fl)
	end
	-- what's placed along it, where it fits, and what makes way for it (see Street): built last, on the road as it's laid
	local street: { any }, streetEnv: any = {}, nil
	if opts.street and #opts.street > 0 and not src.textured then
		local edges: { [number]: any } = {}
		streetEnv = {
			segs = segs, closed = closed, halfW = halfW, layout = layout, lw = lw, road = src.wedge, walk = src.sidewalk, ground = opts.ground,
			walls = Lanes.standing(layout, bt and bt.width, mbt and mbt.width),
			sidewalk = function(side: number): boolean
				return src.sidewalk ~= nil and not opts.noSidewalks and sidewalkOn(side)
			end,
			barrier = function(side: number): number?
				return if bt and (if side > 0 then S.RightBarrier else S.LeftBarrier) then bt.width else nil
			end,
			-- (how far out its edge on `side` is, s along it: further where it widens, see flares)
			reach = function(side: number, s: number): number
				if not next(flares) then
					return halfW
				end
				if not edges[side] then
					local poly, lift, _, _, at = offsetPath(path, segs, closed, roundAt, side * halfW, halfW, 0.05)
					taper(poly, lift, at, nil, function(fl: any): (number, boolean)
						return if fl.bay then side * fl.bay.w[side] else side * fl.delta, false
					end)
					edges[side] = { poly, at }
				end
				local poly, at = edges[side][1], edges[side][2]
				local q, reached = poly[#poly], at[1]
				for k = 2, #poly do
					local before = reached
					reached = math.max(reached, at[k])
					if reached >= s then
						q = poly[k - 1]:Lerp(poly[k], math.clamp((s - before) / math.max(reached - before, 1e-6), 0, 1))
						break
					end
				end
				local i = 1
				while i < #segs and cumLen[i + 1] <= s do
					i += 1
				end
				local sg = segs[i]
				local c = sg.a + sg.d * (s - cumLen[i])
				return math.max(math.abs((q.X - c.X) * sg.r.X + (q.Z - c.Z) * sg.r.Z), halfW)
			end,
			-- (how far what lies `at` out has moved s along it, where it widens or its lines bend, or turn lanes are added (see flares): a line
			-- among its lanes, or with `side` the edge line ("edge"), bike lane ("bike") or edge ("curb") on that side)
			moved = function(at: number, s: number, side: number?, with: string?): number
				local by = 0
				for _, e in flareKeys do
					local fl = flares[e]
					local full = if not fl then 0
						elseif not side then boundaryShift(at, fl)
						elseif with == "bike" then (bikeShift(side)(fl))
						elseif with == "edge" then lineShift({ side * edgeLineAt(layout, side), "Solid", false, side }, fl)
						else side * (if fl.bay then fl.bay.w[side] else fl.delta)
					if math.abs(full) > 1e-3 then
						local bay, k = fl.bay, if full > 0 then 1 else -1
						local first = if fl.toward then fl.toward > 0 else e == "start"
						local hold, len = if bay then bay.hold[k] else fl.hold or 0, if bay then bay.lens[k] else fl.len
						local from = if bay then bay.endS elseif first then 0 else total
						local t = if first then s - from else from - s
						-- (none past a junction it runs through)
						local much = if t < -0.5 and fl.toward then 0 elseif t <= hold then 1 else math.max(1 - (t - hold) / math.max(len, 1e-6), 0)
						by += full * much
					end
				end
				return by
			end,
		}
		opts, street = Street.open(opts, closed, total, streetEnv)
	end
	-- An open median (see laneLayout): the road's own pieces (see roadSurface) laid but for its gap, the band `gap` studs
	-- either side of the middle of the lanes along each piece (its edges parallel to the piece, as the lines either side
	-- run). A box becomes two boxes either side of it, each reaching past a mitred joint only as far as the bisector lies
	-- on its side of the gap (so neither reaches into the next piece's gap), at a sharp corner cut back to the bisector
	-- with triangles out to it; triangles, wedges and a sharp corner's bevel are cut along the gap's edges, and a corner
	-- cylinder becomes the rings of it either side of the gap. The gap is paved where the median opens (opts.medianGaps:
	-- across junctions) and where the middle of the lanes moves (a bay moving it, the lines bending over to meet a road
	-- it carries on into: see flares): each piece's share of it there, a box where that's square to the piece.
	local function emitOpenSurface(gap: number)
		local c0 = layout.center
		local gapLo, gapHi = c0 - gap, c0 + gap
		local n, segCount = #path, #segs
		-- the paved stretches: { from, to, skew } (centerline distances, moving skew studs along per stud right)
		local paved: { any } = {}
		local function pave(from: number, to: number, skew: number)
			table.insert(paved, { from, to, skew })
			if closed then
				table.insert(paved, { from - total, to - total, skew })
				table.insert(paved, { from + total, to + total, skew })
			end
		end
		for _, r in opts.medianGaps or {} do
			if r.shift then
				-- (marks following a junction's edge round a bend: at the slant they lie at across the median, where it lies
				-- at that end of the road)
				local fl = if r.at then flares[r.at] else nil
				local m = c0 + (if fl and fl.bay then fl.bay.centerBy or 0 else 0)
				local k = (r.shift(m + 1) - r.shift(m - 1)) / 2
				local by, spread = r.shift(m) - k * m, r.spread or 0
				-- (and under what the marks' square ends reach past it, see buildJoined's reachPast)
				pave(r[1] + by - spread, r[2] + by + spread, k)
			else
				pave(r[1], r[2], r.skew or 0)
			end
		end
		for e, fl in flares do
			local moves = false
			if fl.bay then
				moves = math.abs(fl.bay.centerBy or 0) > 1e-3
			elseif fl.J then
				moves = fl.m ~= nil and not fl.joint and math.abs(fl.m.center - c0) > 1e-3
				for _, line in lines do
					if line[3] and not line[4] and math.abs(lineShift(line, fl)) > 1e-3 then
						moves = true
					end
				end
			end
			if moves then
				if fl.bay then
					local side = if fl.bay.centerBy > 0 then 1 else -1
					local reach = (fl.bay.hold[side] or 0) + (fl.bay.lens[side] or 0) + 1
					local from = fl.bay.endS
					if (if fl.toward ~= nil then fl.toward > 0 else e == "start") then
						pave(from - 1, from + reach, 0)
					else
						pave(from - reach, from + 1, 0)
					end
				elseif e == "start" then
					pave(-1e9, (fl.hold or 0) + fl.len + 1, 0)
				else
					pave(total - (fl.hold or 0) - fl.len - 1, 1e9, 0)
				end
			end
		end
		-- (in order along the road, so the parts come out the same however the junctions were gone through)
		table.sort(paved, function(a: any, b: any): boolean
			if a[1] ~= b[1] then
				return a[1] < b[1]
			elseif a[2] ~= b[2] then
				return a[2] < b[2]
			end
			return a[3] < b[3]
		end)
		-- each piece's plan frame: across it (right +) and along it (studs along its slope, from its start)
		local acrossOf, alongOf = table.create(segCount), table.create(segCount)
		for i, sg in segs do
			local f = Vector3.new(sg.d.X, 0, sg.d.Z)
			f = if f.Magnitude > 1e-6 then f.Unit else Vector3.zAxis
			local r = Vector3.new(sg.r.X, 0, sg.r.Z)
			r = if r.Magnitude > 1e-6 then r.Unit else Vector3.xAxis
			acrossOf[i], alongOf[i] = r, f / sg.flat
		end
		local function coords(i: number, q: any): (number, number)
			local a, r, f = segs[i].a, acrossOf[i], alongOf[i]
			local wx, wz = q.X - a.X, q.Z - a.Z
			return wx * r.X + wz * r.Z, wx * f.X + wz * f.Z
		end
		-- the part of convex polygon poly where fn (linear in its points) is >= 0
		local function clip(poly: { any }, fn: (any) -> number): { any }
			local out = {}
			local m = #poly
			for k = 1, m do
				local p, q = poly[k], poly[k % m + 1]
				local fp, fq = fn(p), fn(q)
				if fp >= 0 then
					table.insert(out, p)
				end
				if (fp >= 0) ~= (fq >= 0) then
					table.insert(out, p:Lerp(q, fp / (fp - fq)))
				end
			end
			return out
		end
		local function tidy(poly: { any }): { any }
			local pts = {}
			for _, p in poly do
				if #pts == 0 or (p - pts[#pts]).Magnitude > 1e-4 then
					table.insert(pts, p)
				end
			end
			while #pts >= 2 and (pts[1] - pts[#pts]).Magnitude <= 1e-4 do
				table.remove(pts)
			end
			return pts
		end
		-- a convex polygon's top as triangles (T deep)
		local function emitPoly(poly: { any }): number
			local pts = tidy(poly)
			local made = 0
			for k = 2, #pts - 1 do
				made += emitTriangle(model, src.wedge, pts[1], pts[k], pts[k + 1], T, "Road")
			end
			return made
		end
		-- the parts of polygon poly in the paved stretches, each once (toS: a point's x across and centerline distance)
		local function pavedParts(poly: { any }, toS: (any) -> (number, number)): { { any } }
			local parts = {}
			for k, R in paved do
				local pieces = {
					clip(clip(poly, function(q)
						local x, s = toS(q)
						return s - R[3] * x - R[1]
					end), function(q)
						local x, s = toS(q)
						return R[2] + R[3] * x - s
					end),
				}
				-- (less what the stretches before it have)
				for j = 1, k - 1 do
					local Q = paved[j]
					local kept = {}
					for _, pc in pieces do
						if #pc >= 3 then
							table.insert(kept, clip(pc, function(q)
								local x, s = toS(q)
								return Q[1] + Q[3] * x - s
							end))
							table.insert(kept, clip(pc, function(q)
								local x, s = toS(q)
								return s - Q[2] - Q[3] * x
							end))
						end
					end
					pieces = kept
				end
				for _, pc in pieces do
					if #tidy(pc) >= 3 then
						table.insert(parts, pc)
					end
				end
			end
			return parts
		end
		-- a convex polygon (its points on the surface) of piece i: its parts either side of the gap, and in it where paved;
		-- whole() lays it as it is, where it doesn't reach the gap or is paved all over
		local function emitCut(i: number, poly: { any }, whole: () -> number): number
			local function toS(q: any): (number, number)
				local x, t = coords(i, q)
				return x, cumLen[i] + t
			end
			local minX, maxX = math.huge, -math.huge
			for _, q in poly do
				local x = toS(q)
				minX, maxX = math.min(minX, x), math.max(maxX, x)
			end
			if maxX <= gapLo + 1e-6 or minX >= gapHi - 1e-6 then
				return whole()
			end
			for _, R in paved do
				local inside = true
				for _, q in poly do
					local x, s = toS(q)
					if s < R[1] + R[3] * x - 1e-6 or s > R[2] + R[3] * x + 1e-6 then
						inside = false
						break
					end
				end
				if inside then
					return whole()
				end
			end
			local made = emitPoly(clip(poly, function(q)
				return gapLo - (toS(q))
			end)) + emitPoly(clip(poly, function(q)
				return (toS(q)) - gapHi
			end))
			local band = clip(clip(poly, function(q)
				return (toS(q)) - gapLo
			end), function(q)
				return gapHi - (toS(q))
			end)
			if #tidy(band) >= 3 then
				for _, pc in pavedParts(band, toS) do
					made += emitPoly(pc)
				end
			end
			return made
		end
		-- how a box's end at a joint is laid: "miter" (reaching on to the bisector's far end), "round" (square at a sharp
		-- corner's cylinder), or nil (anything else: cut back to a wedge, a dip, a road's end); and tan of half the turn
		local function endKind(i: number, atStart: boolean): (string?, number)
			local sg = segs[i]
			if not closed and (if atStart then i == 1 else i == segCount) then
				return nil, 0
			end
			local v = if atStart then i else i % n + 1
			local phi = pd.turn[v] or 0
			if math.abs(phi) < 1e-3 then
				return nil, 0
			end
			local e, k = if atStart then sg.e0 else sg.e1, math.tan(phi / 2)
			if roundAt[v] then
				return if e == 0 then "round" else nil, k
			end
			return if math.abs(e - halfW * math.abs(k) / sg.flat) < 1e-6 then "miter" else nil, k
		end
		local function emitBox(i: number): number
			local sg = segs[i]
			local made = 0
			local flat, len = sg.flat, sg.len
			local kind0, k0 = endKind(i, true)
			local kind1, k1 = endKind(i, false)
			-- (points across x, along t: as Vector3 (x, 0, t) while cutting; on the box's top)
			local function top(q: any): any
				return sg.a + sg.d * q.Z + sg.r * q.X + sg.u * sg.raise
			end
			local function lay(poly: { any }): number
				local pts = {}
				for k, q in tidy(poly) do
					pts[k] = top(q)
				end
				return emitPoly(pts)
			end
			for _, band in { { -halfW, gapLo }, { gapHi, halfW } } do
				local x0, x1 = band[1], band[2]
				if x1 - x0 > 0.01 then
					local t0, t1 = -sg.e0, len + sg.e1
					if kind0 == "miter" then
						t0 = -math.max(x0 * k0, x1 * k0) / flat
					elseif kind0 == "round" then
						-- (cut back to where the bisector lies furthest in, triangles out to it: the corner is filled beyond)
						t0 = -math.min(0, x0 * k0, x1 * k0) / flat
						made += lay(clip(clip({ Vector3.new(x0, 0, 0), Vector3.new(x1, 0, 0), Vector3.new(x1, 0, t0), Vector3.new(x0, 0, t0) },
							function(q)
								return q.Z + q.X * k0 / flat
							end), function(q)
							return t0 - q.Z
						end))
					end
					if kind1 == "miter" then
						t1 = len + math.max(x0 * k1, x1 * k1) / flat
					elseif kind1 == "round" then
						t1 = len + math.min(0, x0 * k1, x1 * k1) / flat
						made += lay(clip({ Vector3.new(x0, 0, t1), Vector3.new(x1, 0, t1), Vector3.new(x1, 0, len), Vector3.new(x0, 0, len) },
							function(q)
								return len + q.X * k1 / flat - q.Z
							end))
					end
					if t1 - t0 > 1e-3 then
						local mid = sg.r * ((x0 + x1) / 2)
						made += emitStrip(model, src.road, sg.a + sg.d * t0 + mid, sg.a + sg.d * t1 + mid, x1 - x0, T, sg.raise, "Road")
					end
				end
			end
			-- the gap where paved: no further than the bisector at a mitred joint or a sharp corner
			local mid = { Vector3.new(gapLo, 0, -sg.e0), Vector3.new(gapHi, 0, -sg.e0), Vector3.new(gapHi, 0, len + sg.e1),
				Vector3.new(gapLo, 0, len + sg.e1) }
			if kind0 then
				mid = clip(mid, function(q)
					return q.Z + q.X * k0 / flat
				end)
				if kind0 == "round" then
					mid = clip(mid, function(q)
						return q.Z
					end)
				end
			end
			if kind1 then
				mid = clip(mid, function(q)
					return len + q.X * k1 / flat - q.Z
				end)
				if kind1 == "round" then
					mid = clip(mid, function(q)
						return len - q.Z
					end)
				end
			end
			if #tidy(mid) >= 3 then
				for _, pc in pavedParts(mid, function(q)
					return q.X, cumLen[i] + q.Z
				end) do
					local pts = tidy(pc)
					-- (square to the piece: one box)
					local ta, tb, square = math.huge, -math.huge, #pts == 4
					for _, q in pts do
						square = square and (math.abs(q.X - gapLo) < 1e-6 or math.abs(q.X - gapHi) < 1e-6)
						ta, tb = math.min(ta, q.Z), math.max(tb, q.Z)
					end
					for _, q in pts do
						square = square and (math.abs(q.Z - ta) < 1e-6 or math.abs(q.Z - tb) < 1e-6)
					end
					if square then
						local across = sg.r * c0
						made += emitStrip(model, src.road, sg.a + sg.d * ta + across, sg.a + sg.d * tb + across, gapHi - gapLo, T, sg.raise, "Road")
					else
						made += lay(pts)
					end
				end
			end
			return made
		end
		for i, sg in segs do
			lifting(sg)
			if sg.tri then
				for _, t in sg.tri do
					stats.surface += emitCut(i, { t[1], t[2], t[3] }, function(): number
						return emitTriangle(model, src.wedge, t[1], t[2], t[3], T, "Road")
					end)
				end
			else
				stats.surface += emitBox(i)
				for _, t in sg.fillers or {} do
					stats.surface += emitCut(i, { t[1], t[2], t[3] }, function(): number
						return emitRightWedge(model, src.wedge, t[1], t[2], t[3], T, "Road")
					end)
				end
				for _, t in sg.fans or {} do
					-- (a sharp corner's bevel, across the joint at the piece's end: each side of the bisector cut in its own piece)
					local j = i % segCount + 1
					local V0 = path[i % n + 1]
					local nb = alongOf[i] * sg.flat + alongOf[j] * segs[j].flat
					local function past(q: any): number
						return (q.X - V0.X) * nb.X + (q.Z - V0.Z) * nb.Z
					end
					local tri = { t[1], t[2], t[3] }
					local partA, partB = clip(tri, function(q)
						return -past(q)
					end), clip(tri, past)
					local function reaches(k: number, poly: { any }): boolean
						local minX, maxX = math.huge, -math.huge
						for _, q in poly do
							local x = coords(k, q)
							minX, maxX = math.min(minX, x), math.max(maxX, x)
						end
						return #poly >= 3 and maxX > gapLo + 1e-6 and minX < gapHi - 1e-6
					end
					if not (reaches(i, partA) or reaches(j, partB)) then
						stats.surface += emitTriangle(model, src.wedge, t[1], t[2], t[3], T, "Road")
					else
						for _, half in { { i, partA }, { j, partB } } do
							if #tidy(half[2]) >= 3 then
								lifting(segs[half[1]])
								stats.surface += emitCut(half[1], half[2], function(): number
									return emitPoly(half[2])
								end)
							end
						end
						lifting(sg)
					end
				end
			end
		end
		lifting(nil)
		-- a sharp corner's cylinder: where the median is paved there, as it is; else its rings either side of the gap (a
		-- side across the gap at lateral x = side * radius), level with its top, in steps of 15 degrees at most
		for _, c in corners do
			local v = c.v
			local s, open = cumLen[v] or 0, true
			for _, R in paved do
				if s >= R[1] + R[3] * c0 and s <= R[2] + R[3] * c0 then
					open = false
				end
			end
			if not open then
				emitCorner(c)
				continue
			end
			local phi = pd.turn[v] or 0
			local side = if phi > 0 then 1 else -1
			local r1 = Vector3.new(c.s1.r.X, 0, c.s1.r.Z).Unit
			local along = Vector3.yAxis:Cross(r1)
			local center, up = c.pos + c.u * c.top, c.u
			local function at(a: number, rho: number): any
				local q = c.pos + (r1 * math.cos(a) + along * math.sin(a)) * (side * rho)
				return Vector3.new(q.X, center.Y - ((q.X - center.X) * up.X + (q.Z - center.Z) * up.Z) / up.Y, q.Z)
			end
			local spans = {}
			for _, sp in (if side > 0 then { { 0, gapLo }, { gapHi, halfW } } else { { -gapLo, halfW }, { 0, -gapHi } }) do
				local a, b = math.max(sp[1], 0), math.min(sp[2], halfW)
				if b - a > 0.01 then
					table.insert(spans, { a, b })
				end
			end
			local steps = math.max(1, math.ceil(math.abs(phi) / math.rad(15)))
			-- (the road's edge round it reaches past each chord, as the cylinder's round does)
			local out = 1 / math.cos(math.abs(phi) / steps / 2)
			lifting(c)
			for _, sp in spans do
				local rho0, rho1 = sp[1], if sp[2] >= halfW - 1e-6 then sp[2] * out else sp[2]
				for k = 0, steps - 1 do
					local a0, a1 = phi * k / steps, phi * (k + 1) / steps
					if rho0 < 1e-3 then
						stats.corner += emitPoly({ at(0, 0), at(a0, rho1), at(a1, rho1) })
					else
						stats.corner += emitPoly({ at(a0, rho0), at(a0, rho1), at(a1, rho1), at(a1, rho0) })
					end
				end
			end
			lifting(nil)
		end
	end
	if openMedian then
		if layout.gap then
			emitOpenSurface(layout.gap)
		else
			emitPieces()
			for _, c in corners do
				emitCorner(c)
			end
		end
	end
	-- Strips lying on the road stop `by` short of its open ends (not one cut along another road's edge), so their end
	-- faces don't lie in the road's own, where they would flicker. One raised `raise` over the road (on a sidewalk)
	-- ends on a face leaning with the slope as much further out, so it moves by that lean too.
	local function shortOfEnds(poly: any, by: number, raise: number?)
		if closed or #poly < 2 then
			return
		end
		local function pull(k: number, toward: number)
			local v = poly[toward] - poly[k]
			local len = v.Magnitude
			local move = if len > 1e-9 then by - (raise or 0) * v.Y / len else 0
			if math.abs(move) > 1e-6 and len > 4 * math.abs(move) then
				poly[k] += v * (move / len)
			end
		end
		if not (segs[1].startCut or opts.linkStart) then
			pull(1, 2)
		end
		if not (segs[#segs].endCut or opts.linkFinish) then
			pull(#poly, #poly - 1)
		end
	end
	-- A bike lane on `side` (see shoulderSpan), worked out once: its paint's line (along its middle, moving with the lane:
	-- bikeShift) cut by its gaps and ranges (shoulderGaps, bikeRanges: see splitLine), and the cross-sections through the
	-- middle of each of its dashes where traffic crosses it (see emitDashed), which its lines dash beside (painted or not);
	-- nil where there's none.
	local bikePlans: any = {}
	local function bikePlan(side: number): any
		local bikeSrc: any = if opts.noShoulders then nil else src.bike
		local inner, outer = shoulderSpan(layout, side, true)
		if not (bikeSrc and inner and outer) then
			return nil
		end
		if bikePlans[side] then
			return bikePlans[side]
		end
		local width = outer - inner
		local poly, lift, _, chordDip, at = offsetPath(path, segs, closed, roundAt, side * (inner + outer) / 2, halfW, width)
		chordDip = taper(poly, lift, at, chordDip, bikeShift(side, true), width / 2)
		shortOfEnds(poly, 2 * Tuning.LEVEL_STEP)
		local ranges: { any } = {}
		for _, field in { "shoulderGaps", "bikeRanges" } do
			for _, r in (opts[field] and opts[field][side]) or {} do
				table.insert(ranges, r)
			end
		end
		ranges = LaneEnds.cut(ranges, side * inner, side * outer)
		local pieces = if #ranges > 0 then splitLine(poly, lift, at, closed, total, "Solid", ranges) else nil
		local sections: { any } = {}
		for _, pc in pieces or {} do
			if pc.style == "Dotted" then
				local _, secs = emitDashed(nil, nil, pc.poly, false, width, 3.4, 2.6, pc.lift, nil)
				table.move(secs, 1, #secs, #sections + 1, sections)
			end
		end
		local plan = {
			inner = inner, outer = outer, width = width, poly = poly, lift = lift, chordDip = chordDip, at = at, pieces = pieces,
			sections = sections, ranges = ranges,
		}
		bikePlans[side] = plan
		return plan
	end
	-- (the cross-sections a line along a bike lane on `side` dashes beside, if any)
	local function bikeDashes(side: number?): { any }?
		local plan = side and bikePlan(side)
		return plan and plan.sections
	end
	-- The stretches, len studs long, traffic moving `travel` along the road (1, or -1 back) comes over to each junction the
	-- lines stop at (opts.coreRanges' gaps: crosswalks, stop lines, across a junction), as ranges restyling them Dashed
	-- (slanting as those gaps do); with `side`, also to each opening on that side of the road (opts.shoulderGaps[side]:
	-- a side road's mouth, a ramp beside it), which the lines run on across, and across it too.
	local function beforeJunctions(len: number, travel: number, side: number?): { any }
		local out: { any } = {}
		local lists: { any } = { { opts.coreRanges or {}, false } }
		if side then
			table.insert(lists, { (opts.shoulderGaps and opts.shoulderGaps[side]) or {}, true })
		end
		for _, entry in (if len > 0 then lists else {}) do
			local across = entry[2]
			for _, r in entry[1] do
				-- (nobody turns at a level crossing)
				if r[3] == "Gap" and not r.crossing then
					local zone: any = nil
					if travel > 0 and r[1] > -1e8 then
						zone = table.clone(r)
						zone[1], zone[2] = r[1] - len, if across then r[2] else r[1]
					elseif travel < 0 and r[2] < 1e8 then
						zone = table.clone(r)
						zone[1], zone[2] = if across then r[1] else r[2], r[2] + len
					end
					if zone then
						zone[3] = "Dashed"
						table.insert(out, zone)
					end
				end
			end
		end
		return out
	end
	-- (a level crossing's gap r (see Crossings.openings) as it lies for what runs along the road `off` out, w wide: a little
	-- clear of its paving's edges there; among the lanes coming up to it, but not down the middle, on back to their stop line)
	local function atCrossing(r: any, off: number, w: number, middle: boolean?): any
		local m = table.clone(r)
		local a, b = r.edges(off)
		local clear = r.near + math.abs(r.skew) * w / 2
		m[1], m[2] = r.trim(r.s + a - clear, 1), r.trim(r.s + b + clear, -1)
		if r.before and not middle and (not S.TwoWay or off > layout.center) then
			m[1] = math.min(m[1], r.s + r.before)
		end
		if r.after and not middle and S.TwoWay and off < layout.center then
			m[2] = math.max(m[2], r.s + r.after)
		end
		return m
	end
	-- (the junction gaps in `list` - opts.coreRanges', see beforeJunctions - as Gap ranges clear all across a strip w wide
	-- `off` out: where its slanted edge crosses either side of it, see the lines below; moved over at a flare as move says)
	local function acrossStrip(list: { any }, off: number, w: number, move: (any) -> number): { any }
		local out: { any } = {}
		for _, r in list do
			if r.edges then
				-- (a bump that stops short of it: none, see Street)
				local from, to = r.edges(off)
				if to > from then
					table.insert(out, atCrossing(r, off, w))
				end
				continue
			end
			local m = table.clone(r)
			m[3] = "Gap"
			if r.shift then
				local fl = if r.at then flares[r.at] else nil
				local o = off + (if fl then move(fl) else 0)
				local a, b, spread = r.shift(o - w / 2), r.shift(o + w / 2), r.spread or 0
				m[1] += math.min(a, b) - spread
				m[2] += math.max(a, b) + spread
			elseif r.skew and r.skew ~= 0 then
				local spread = (r.spread or 0) + math.abs(r.skew) * w / 2
				m[1] += r.skew * off - spread
				m[2] += r.skew * off + spread
			end
			table.insert(out, m)
		end
		return out
	end
	-- Transit and HOV lanes' paint (Transit Paint, HOV Paint; see Lanes.reservedLanes, none round a roundabout's ring),
	-- laid before the lines so those dashed beside it clear its top where it stands higher than the road under them (laid
	-- as triangles round a climbing bend, where a dash cuts across its corner): moving with the lanes beside them where
	-- the road widens or meets another (as a line down their middle does, see lineShift), between their lines wherever
	-- those run (not across a junction, nor its crosswalks and stop lines: opts.coreRanges), a transit lane by the curb not
	-- over the Transit Dash Length before each junction either (its line dashed there, traffic turning crossing it). For
	-- each lane (what stands on it follows, see below): { rl, junctions (where it's left out), and where it's at least
	-- half a stud wide: width, poly and at (its middle), whole (the stretches painted whole), tops (its paint's) };
	-- reservedTops: every lane's.
	local reserved: { any } = {}
	local reservedTops: { any } = {}
	local reservedList = if opts.ring or not src.lanes then {} else reservedLanes(layout)
	-- (a line two of them share is the first's, as Lanes.markingLines draws it: its reach, and what stands along it)
	local lineOwner: { [number]: any } = {}
	for _, rl in reservedList do
		if rl.line then
			local key = math.round(rl.line * 1000)
			lineOwner[key] = lineOwner[key] or rl
		end
	end
	for _, rl in reservedList do
		local transit = rl.kind == "Transit"
		-- (clear of the lines either side: a transit or HOV lane's own line's reach, a double center line's, or half a
		-- line's)
		local function clear(at: number): number
			local owner = lineOwner[math.round(at * 1000)]
			if owner then
				return reservedReach(owner)
			end
			local paired = S.CenterLine == "Double" or S.CenterLine == "Double Double" or S.CenterLine == "Solid | Dashed"
				or S.CenterLine == "Dashed | Solid"
			if S.TwoWay and layout.median <= 1e-3 and paired and math.abs(at - layout.center) < 1e-3 then
				return 1.375 * Lanes.lineWidth("Center")
			end
			return Lanes.widthAt(layout, at) / 2
		end
		local lo, hi = rl.lo + clear(rl.lo), rl.hi - clear(rl.hi)
		local width = hi - lo
		-- (where it's left out: across junctions, and by the curb over the stretch before each and across a road's mouth on
		-- its side, where traffic turning crosses it)
		local junctions: { any } = {}
		if transit and rl.curbside then
			junctions = beforeJunctions(S.TransitDashLength, rl.travel, rl.side)
			for _, r in (opts.shoulderGaps and opts.shoulderGaps[rl.side]) or {} do
				table.insert(junctions, r)
			end
		end
		table.move(opts.coreRanges or {}, 1, #(opts.coreRanges or {}), #junctions + 1, junctions)
		-- (and over a taper its lines move apart or together on, bending over to meet those of a road it carries on into or
		-- widening to: its paint keeps its width, so it would lie across them, see flares)
		for e, fl in flares do
			if not fl.bay and math.abs(boundaryShift(rl.lo, fl) - boundaryShift(rl.hi, fl)) > 0.05 then
				local reach = (fl.hold or 0) + fl.len + 0.5
				table.insert(junctions, if e == "start" then { -1e9, reach, "Gap" } else { total - reach, 1e9, "Gap" })
			end
		end
		local rec: any = { rl = rl, junctions = junctions }
		if width >= 0.5 then
			local mid = (lo + hi) / 2
			local middle: any = { mid, "Solid", false }
			local function move(fl: any): number
				return (lineShift(middle, fl))
			end
			local poly, lift, _, chordDip, at = offsetPath(path, segs, closed, roundAt, mid, halfW, width)
			taper(poly, lift, at, chordDip, function(fl: any): (number, boolean)
				return move(fl), false
			end, width / 2)
			shortOfEnds(poly, 2 * Tuning.LEVEL_STEP)
			local paint = if opts.noShoulders then nil else src.lanes[rl.kind]
			local name = if transit then "TransitLane" else "HOVLane"
			local ranges = acrossStrip(junctions, mid, width, move)
			local pieces = if #ranges > 0 then splitLine(poly, lift, at, closed, total, "Solid", ranges) else nil
			local tops: { any } = {}
			local whole: { any } = {}
			-- (up to a level crossing's paving, past the stop line there too)
			local crossed = LaneEnds.cut(junctions, lo, hi)
			local painted = pieces
			if crossed ~= junctions then
				crossed = acrossStrip(crossed, mid, width, move)
				painted = splitLine(poly, lift, at, closed, total, "Solid", crossed)
				if paint then
					stats.lanes += LaneEnds.fill(model, paint, { poly = poly, lift = lift, at = at, closed = closed, total = total }, width,
						Tuning.SHOULDER_TOP, name, crossed)
				end
			end
			if pieces then
				for _, pc in if paint then painted or {} else {} do
					stats.lanes += emitPolyline(model, paint, pc.poly, false, width, pc.lift, Tuning.SHOULDER_TOP, name, tops)
				end
				for _, pc in pieces do
					table.insert(whole, { pc.from, pc.to })
				end
			else
				if paint then
					stats.lanes += emitPolyline(model, paint, poly, closed, width, lift, Tuning.SHOULDER_TOP, name, tops)
				end
				local far = at[1]
				for k = 2, #at do
					far = math.max(far, at[k])
				end
				whole = { { at[1], if closed then at[1] + total else far } }
			end
			rec.width, rec.poly, rec.at, rec.whole, rec.tops = width, poly, at, whole, tops
			table.move(tops, 1, #tops, #reservedTops + 1, reservedTops)
		end
		table.insert(reserved, rec)
	end
	if not (src.textured or opts.noMarkings) then
		-- (where a single center line meets two, a second one parts from it over the taper: see lineShift)
		local laid = lines
		for e, fl in flares do
			local J = fl.J
			if J and #ownCenters == 1 and #J.centers >= 2 and J.centers[#J.centers] - J.centers[1] > 1e-3 then
				laid = if laid == lines then table.clone(lines) else laid
				for _, line in lines do
					if line[3] and not line[4] then
						local copy = table.clone(line)
						copy.split = e
						table.insert(laid, copy)
					end
				end
			end
		end
		for _, line in laid do
			-- (a bike lane's own line past an emergency lane: with its lane, below)
			if line.bike then
				continue
			end
			-- (as wide as its kind of line is, a transit or HOV lane's own maybe twice that: see Lanes.markingLines)
			local lwl = line.width
			local poly, lift, _, chordDip, along = offsetPath(path, segs, closed, roundAt, line[1], halfW, lwl)
			chordDip = taper(poly, lift, along, chordDip, function(fl: any): number
				return lineShift(line, fl)
			end, lwl / 2)
			shortOfEnds(poly, Tuning.LEVEL_STEP)
			local lineSrc = if line[3] then src.center else src.white
			local ranges = if line[4] then opts.lineRanges and opts.lineRanges[line[4]] else opts.coreRanges
			if line.split then
				-- (over its taper alone, a hair over the line it parts from, so the two never lie in one plane: clear of both
				-- heights a line's runs take, see emitLine)
				local fl = flares[line.split]
				ranges = if line.split == "start" then { { fl.len, 1e9, "Gap" } } else { { -1e9, total - fl.len, "Gap" } }
				for k, q in poly do
					poly[k] = q + Vector3.new(0, 0.01 * Tuning.MARK_FINE, 0)
				end
			end
			-- (a range ending on a junction's edge crossing at a slant moves along with it: skew studs per stud right, and
			-- wider by spread, what the marks along that edge reach past it across the line's width; or, its marks following
			-- that edge round a bend (shift: how much further along at l across), as far as that moves them at the line; a
			-- line wider than the Line Width, its sides further out, as much more as the slant moves them; a narrower one, less)
			local extra = (lwl - lw) / 2
			local function slanted(list: { any }): { any }
				local moved: any = nil
				for k, r in list do
					if r.edges then
						moved = moved or table.clone(list)
						moved[k] = atCrossing(r, line[1], lwl, line[3])
					elseif r.shift then
						moved = moved or table.clone(list)
						local m = table.clone(r)
						-- (where the line lies at that end of the road: moved over by a bay there, see lineShift)
						local fl = if r.at then flares[r.at] else nil
						local at = line[1] + (if fl then lineShift(line, fl) else 0)
						local by, spread = r.shift(at), r.spread or 0
						if extra ~= 0 then
							spread += math.sign(extra) * math.abs(r.shift(at + extra) - r.shift(at - extra)) / 2
						end
						m[1] += by - spread
						m[2] += by + spread
						moved[k] = m
					elseif r.skew and r.skew ~= 0 then
						moved = moved or table.clone(list)
						local m = table.clone(r)
						local spread = (r.spread or math.abs(r.skew) * lw / 2) + math.abs(r.skew) * extra
						m[1] += r.skew * line[1] - spread
						m[2] += r.skew * line[1] + spread
						moved[k] = m
					end
				end
				return moved or list
			end
			if ranges and not line[4] then
				ranges = slanted(ranges)
			end
			-- (lane lines where turn lanes part from the through lanes: solid before a junction, see buildJoined, or left out
			-- (style Gap); the junction's own ranges, after them, win where they meet)
			if opts.turnRanges and not line[4] and not line[3] then
				local solid: { any } = {}
				local at = line.boundary or line[1]
				for _, tr in opts.turnRanges do
					if math.abs(tr.off - at) < 1e-3 then
						local fl = if tr.at then flares[tr.at] else nil
						local slant = if tr.shift then tr.shift(line[1] + (if fl then lineShift(line, fl) else 0))
							else (tr.skew or 0) * line[1]
						table.insert(solid, { tr.lo + slant, tr.hi + slant, tr.style or "Solid" })
					end
				end
				if #solid > 0 then
					table.move(ranges or {}, 1, #(ranges or {}), #solid + 1, solid)
					ranges = solid
				end
			end
			-- (a transit lane's line by the curb dashed before each junction, where traffic turning crosses it: the turn
			-- lanes' and the junction's own ranges, after these, win where they meet)
			if line.dashBefore and not line[4] then
				local dash = slanted(beforeJunctions(line.dashBefore, line.reserved.travel, line.reserved.side))
				if #dash > 0 then
					table.move(ranges or {}, 1, #(ranges or {}), #dash + 1, dash)
					ranges = dash
				end
			end
			-- (dashed beside a transit or HOV lane's paint, clear of its top where a dash cuts across that, round a corner where
			-- the paint stands higher: see that paint, above; along its middle only - its sides would find the paint of the
			-- next piece, where pieces overlap round a climbing bend, standing higher than its own)
			local dip = chordDip
			if #reservedTops > 0 then
				local own = chordDip
				dip = function(a: any, b: any, k1: number, k2: number): number
					return math.max(if own then own(a, b, k1, k2) else -math.huge, topDip(reservedTops, a, b, 0))
				end
			end
			stats.marking +=
				emitLineRanges(model, lineSrc, poly, lift, along, closed, total, lwl, line[2], ranges, dip,
					-- (beside its bike lane's dashes, unless its buffer lies between them: its own dots)
					if line[4] and layout.spans[line[4]].buffer then nil else bikeDashes(line[4]), pd.joined)
		end
		-- the lines between added turn lanes and the lanes going on, and among them (see buildJoined), over their stretch
		for _, bl in opts.bayLines or {} do
			local poly, lift, _, chordDip, along = offsetPath(path, segs, closed, roundAt, bl.off, halfW, laneLineW)
			local ranges: { any } = { { -1e9, bl.lo, "Gap" }, { bl.hi, 1e9, "Gap" } }
			-- (and across a roundabout's crosswalk, see buildJoined)
			if bl.gap then
				table.insert(ranges, bl.gap)
			end
			stats.marking += emitLineRanges(model, src.white, poly, lift, along, closed, total, laneLineW, bl.style, ranges, chordDip)
		end
		-- along a bike lane's outer side where it crosses the mouth of a road joining this one (opts.bikeOuter[side], see
		-- buildJoined), and just past it where traffic weaves across it to turn lanes added past it (opts.bikePast[side]: a
		-- bike pocket's, its line on that side carried back over the taper from the bay's beside it), moving with the lane
		-- as its line does, dashed beside its paint
		for _, field in { "bikeOuter", "bikePast" } do
			for side, list in opts[field] or {} do
				local inner, outer = shoulderSpan(layout, side, true)
				if inner and outer and #list > 0 then
					-- (a level step in from the lane's outer side, so its own side lies inside the paint's; or where the bay's
					-- line lies, just outside it, as wide as that)
					local wide = if field == "bikeOuter" then lw else laneLineW
					local off = if field == "bikeOuter" then outer - lw / 2 - Tuning.LEVEL_STEP else outer + wide / 2
					local poly, lift, _, chordDip, along = offsetPath(path, segs, closed, roundAt, side * off, halfW, wide)
					chordDip = taper(poly, lift, along, chordDip, bikeShift(side), wide / 2)
					shortOfEnds(poly, Tuning.LEVEL_STEP)
					stats.marking += emitLineRanges(model, src.white, poly, lift, along, closed, total, wide, "Gap", list, chordDip,
						bikeDashes(side))
				end
			end
		end
	end

	-- a strip along the road, left out over the ranges `gaps` (see splitLine), raised by `raise` (on a sidewalk) and
	-- stopping `short` of the road's open ends, moved out with the flares by shift (and half: see taper); emit gets each
	-- piece's centerline range and whether it starts / ends where the whole strip does (an end meeting a junction's
	-- corner that begins past the road's own end, a gap from there on with its joint, see buildJoined: that gap's end)
	-- fill (optional) = { src, top, name }: it's laid on as far as a level crossing's paving, however slanted (see LaneEnds)
	local cutHeads: any = nil
	local function along(off: number, width: number, gaps: any, emit: any, raise: number?, short: number?, shift: any?, half: number?, fill: any?): number
		-- (a gap ending on marks that follow a junction's edge (shift, see buildJoined): kept clear of them all across the
		-- strip where it lies at that end of the road (moved over with a bay there), its ends square to the road)
		local clear: any = nil
		for k, r in gaps or {} do
			if r.shift then
				clear = clear or table.clone(gaps)
				local fl = if r.at then flares[r.at] else nil
				local at = off + (if fl and shift then (shift(fl)) else 0)
				local a, b, m = r.shift(at - width / 2), r.shift(at + width / 2), table.clone(r)
				-- (and of what the marks' square ends reach past it: see buildJoined's reachPast)
				local spread = r.spread or 0
				m[1] += math.min(a, b) - spread
				m[2] += math.max(a, b) + spread
				clear[k] = m
			end
		end
		gaps = LaneEnds.cut(clear or gaps, off - width / 2, off + width / 2)
		local poly, lift, _, _, at = offsetPath(path, segs, closed, roundAt, off, halfW, width)
		cutHeads = nil
		if shift then
			local _, heads = taper(poly, lift, at, nil, shift, half)
			cutHeads = heads
		end
		shortOfEnds(poly, short or 0, raise)
		if raise and raise ~= 0 then
			for k, p in poly do
				poly[k] = p + Banking.up(p) * raise
			end
		end
		local pieces = gaps and splitLine(poly, lift, at, closed, total, "Solid", gaps)
		-- (as splitLine measures them: from the first point's distance to the furthest any reaches)
		local lo, hi = at[1], at[1]
		for k = 2, #at do
			hi = math.max(hi, at[k])
		end
		local before: number?, past: number? = nil, nil
		for _, g in (if closed then {} else gaps or {}) do
			if g.joinHiAt and g[1] < -1e8 and g[2] < lo - 1e-3 then
				before = math.max(before or -math.huge, g[2])
			end
			if g.joinLoAt and g[2] > 1e8 and g[1] > hi + 1e-3 then
				past = math.min(past or math.huge, g[1])
			end
		end
		if not pieces then
			return emit(poly, lift, closed, before, past, true, true)
		end
		local made = 0
		for _, pc in pieces do
			-- (round a loop, cut by gaps, no piece of it ends where a road does: its seam is no end)
			local atStart, atFinish = not closed and pc.from <= lo + 1e-6, not closed and pc.to >= hi - 1e-6
			made += emit(pc.poly, pc.lift, false, if atStart and before then before else pc.from,
				if atFinish and past then past else pc.to, atStart, atFinish)
		end
		if fill then
			made += LaneEnds.fill(model, fill[1], { poly = poly, lift = lift, at = at, closed = closed, total = total }, width, fill[2],
				fill[3], gaps)
		end
		return made
	end
	-- The joins for a strip's piece from..to (see gapJoins), and the ends of it carrying on into another road's, end to
	-- end (atStart / atFinish: the piece starts / ends where the strip does), running right to them.
	local function endJoins(gaps: any, from: number?, to: number?, atStart: boolean?, atFinish: boolean?): any
		local joins: any = gapJoins(gaps, from, to, closed, total)
		local flushStart, flushFinish = opts.linkStart and atStart, opts.linkFinish and atFinish
		if flushStart or flushFinish then
			joins = joins or {}
			joins.flushStart, joins.flushFinish = flushStart, flushFinish
			joins.followStart, joins.followFinish = opts.followStart and atStart, opts.followFinish and atFinish
			-- (an end moved out to meet a wider road's same strip: cut along the joint, see taper)
			if cutHeads then
				joins.start = joins.start or (if flushStart then cutHeads.start else nil)
				joins.finish = joins.finish or (if flushFinish then cutHeads.finish else nil)
			end
		end
		return joins
	end

	if src.shoulder and not opts.noShoulders then
		for _, side in { 1, -1 } do
			local inner, outer = shoulderSpan(layout, side)
			if inner then
				local width = outer - inner
				stats.shoulder += along(side * (inner + outer) / 2, width, Street.under(opts, "shoulderGaps", "shoulderBumps", side),
					function(poly, lift, isClosed)
						-- (run on over the other road's where it widens to meet it: a hair over that, see taper)
						local over = cutHeads ~= nil and (cutHeads.start ~= nil or cutHeads.finish ~= nil)
						return emitPolyline(model, src.shoulder, poly, isClosed, width, lift, Tuning.SHOULDER_TOP + (if over then 0.005 * Tuning.PAINT_FINE else 0),
							"Shoulder")
					end, nil, 2 * Tuning.LEVEL_STEP, function(fl: any): (number, boolean)
						if fl.bay then
							return side * fl.bay.w[side], false
						end
						-- (where the other road's lies in the same place: its bike lane, if any, the same side of it)
						local same = ((fl.m.bikeOut ~= nil and fl.m.bikeOut[side] == true) == layout.spans[side].out)
							and sameBuffer(fl.m, side)
						return side * fl.delta, fl.m.shoulder[side] == true and same
					end, width / 2, { src.shoulder, Tuning.SHOULDER_TOP, "Shoulder" })
			end
		end
	end

	-- Ranges (see splitLine, "Gap") round the bends a strip reaching `off` out from the centerline (signed: + right) can't
	-- follow: where the road turns tighter than that on that side, its inside (the turn's radius at a joint, the shorter
	-- piece there over twice the tangent of half its turn, under |off|; a smoothed bend's joints in a row together), the
	-- strip's line folding over itself there (see offsetPath); as far either side as the inside corner of all it turns
	-- there reaches along the road, |off| times the tangent of half that (half of 150 degrees at most), and 2 studs more.
	local function tightRanges(off: number): { any }
		local out: { any } = {}
		local n = #segs
		local zone: any = nil
		local function finish()
			if zone then
				local reach = math.abs(off) * math.tan(math.min(zone.turn, math.rad(150)) / 2) + 2
				table.insert(out, { zone.from - reach, zone.to + reach, "Gap" })
				zone = nil
			end
		end
		-- (how long the road runs from the joint at vertex v to its next bend `step` that way: the piece there, or, where a
		-- banked road is parted into more to lean on, all those going straight on)
		local function straight(v: number, step: number): number
			local i = if step > 0 then v else v - 1
			local len = 0
			for _ = 1, n do
				if closed then
					i = (i - 1) % n + 1
				end
				if not segs[i] then
					break
				end
				len += segs[i].len
				local ahead = if step > 0 then i + 1 else i
				if not pd.banked or math.abs(pd.turn[if closed then (ahead - 1) % n + 1 else ahead] or 0) > 1e-3 then
					break
				end
				i += step
			end
			return len
		end
		for v = if closed then 1 else 2, n do
			local phi = pd.turn[v] or 0
			local prev, nxt = segs[if v > 1 then v - 1 else n], segs[v]
			local tight = false
			if prev and nxt and phi * off < 0 and math.abs(phi) > 1e-3 then
				tight = math.min(straight(v, -1), straight(v, 1)) / (2 * math.tan(math.abs(phi) / 2)) < math.abs(off)
			end
			if tight then
				if zone then
					zone.to, zone.turn = cumLen[v], zone.turn + math.abs(phi)
				else
					zone = { from = cumLen[v], to = cumLen[v], turn = math.abs(phi) }
				end
			else
				finish()
			end
		end
		finish()
		return out
	end

	-- Where something lying across the lanes (lettering, a parking stall's lines) rests at plan point q (q.Y: about the
	-- height there): on the road's own top (see OffsetPath.surfaceTop; q.Y where there's none of it), or over paint (tops,
	-- see Emit.topOver) so far under the paint's top there that its own top (MARK_TOP over this) clears that by TOP_CLEAR.
	local roadTop: any = nil
	local function restAt(q: any, tops: { any }?): number
		roadTop = roadTop or surfaceTop(path, segs, closed, roundAt, halfW)
		local y = roadTop(q.X, q.Z, q.Y) or q.Y
		if tops and #tops > 0 then
			local t = topOver(tops, q.X, q.Z, q.Y)
			if t then
				y = math.max(y, t + Tuning.TOP_CLEAR - Tuning.MARK_TOP)
			end
		end
		return y
	end
	-- One stroke of something lying across the lanes, from plan point a to b (their heights about the road's there), w
	-- wide and `height` deep (nil: as a line is), its top `top` over where it rests (see emitStrip; up: the road's up about there): its ends
	-- resting where restAt has them (tops: the paint under it). Where what's under it bends away from the line between
	-- them by more than FOLD_GAP (a fold of pieces laid as triangles, a step between pieces), it's laid in two, parted
	-- where that's most (a stroke under a stud long, or already in eight, no more); each piece raised where what's under
	-- it stands higher than its own line and reaching down as far as that lies lower, so none cuts into the road or stands
	-- off it. Returns the part count.
	local function laid(from: any, a: any, b: any, w: number, height: number?, top: number, name: string, up: any, tops: { any }?, split: number?): number
		local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		if flat.Magnitude < 1e-3 then
			return 0
		end
		if not split then
			a, b = Banking.onto(a), Banking.onto(b)
		end
		-- (an end right on the edge of what it lies on - a stall line starts on its parking lane's - rests on that all the
		-- same: as high as it runs on to there from just inside)
		local into = flat.Unit * math.min(0.05, flat.Magnitude / 4)
		local function rest(p: any, way: any): number
			local own, near = restAt(p, tops), restAt(p + way, tops)
			return if near - own > 0.02 then math.max(own, 2 * near - restAt(p + way * 2, tops)) else own
		end
		local A, B = Vector3.new(a.X, rest(a, into), a.Z), Vector3.new(b.X, rest(b, -into), b.Z)
		local across = Vector3.new(-flat.Z, 0, flat.X).Unit * (w / 2)
		-- (how much higher the strip's top stands across it, banked as emitStrip lays it: square to it, toward the road's up)
		local dir = (B - A).Unit
		local u = up - dir * up:Dot(dir)
		u = if u.Magnitude > 1e-6 then u.Unit else Vector3.yAxis
		local bank = if u.Y > 1e-3 then -(u.X * across.X + u.Z * across.Z) / u.Y else 0
		-- (looked at a stud apart; closer where the road's banked, its triangles folding more often than that)
		local steps = if Banking.active() then math.clamp(math.ceil(2 * flat.Magnitude), 3, 60)
			else math.clamp(math.ceil(flat.Magnitude), 1, 40)
		local over, under, worst, worstAt = 0, 0, 0, nil
		for i = 0, steps do
			local p = A:Lerp(B, i / steps)
			for s = -1, 1 do
				local dy = restAt(p + across * s, tops) - (p.Y + bank * s)
				over, under = math.max(over, dy), math.max(under, -dy)
				if s == 0 and i > 0 and i < steps and math.abs(dy) > worst then
					worst, worstAt = math.abs(dy), p
				end
			end
		end
		if worstAt and worst > Tuning.FOLD_GAP and flat.Magnitude >= 1 and (split or 0) < 3 then
			local depth = (split or 0) + 1
			return laid(from, A, worstAt, w, height, top, name, up, tops, depth)
				+ laid(from, worstAt, B, w, height, top, name, up, tops, depth)
		end
		local raise = Vector3.new(0, over, 0)
		return emitStrip(model, from, A + raise, B + raise, w, if height then height + over + under else Emit.deepOf(top, over + under), top, name, up)
	end

	-- Leaves out of a line's points pts (ats: how far along each lies) those it runs straight on through on a banked road,
	-- parted into short pieces where it leans on: for what needs a straight run to lie along (a symbol, a word). None it would
	-- then pass so far over or under that what's laid on it no longer finds the road there (see Banking.onto): where a slope
	-- lies flat across a railway track, say.
	local function straightRuns(pts: { any }, ats: { number })
		local k, dropped = 2, {}
		while Banking.active() and k < #pts do
			local a, p, b = pts[k - 1], pts[k], pts[k + 1]
			local ux, uz = p.X - a.X, p.Z - a.Z
			local vx, vz = b.X - p.X, b.Z - p.Z
			local size = math.sqrt((ux * ux + uz * uz) * (vx * vx + vz * vz))
			local straight = ux * vx + uz * vz > 0 and math.abs(ux * vz - uz * vx) <= 0.002 * size
			if straight then
				table.insert(dropped, p)
				local far = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
				for _, q in dropped do
					local share = Vector3.new(q.X - a.X, 0, q.Z - a.Z).Magnitude / math.max(far, 1e-6)
					if math.abs(q.Y - a.Y - (b.Y - a.Y) * share) > 1.75 * Tuning.LEVEL_GAP then
						straight = false
						break
					end
				end
			end
			if straight then
				table.remove(pts, k)
				table.remove(ats, k)
			else
				k += 1
				dropped = {}
			end
		end
	end

	-- A parking lane's stalls along a stretch of it (poly: the lane's middle, depth wide across it; isClosed: all round a
	-- loop), on `side`: as many as fit (see Lanes.stallLayout) s0 / s1 studs clear of the stretch's start / end, laid
	-- evenly between (round a loop, as many as fit all round), leaning the way its traffic goes (Angled), marked as Parking
	-- Markings says in the Parking Line Color (see PARKING_MARKINGS: each line from the lane's side by the traffic to a
	-- quarter stud short of its other side, a level over the lane's own line beside it and its surface; the lines across a
	-- stall's back and a hairpin's bend a level over those), and (Wheel Stops) a concrete stop across the head of each
	-- angled or perpendicular stall, a little way out from the curb. Round a bend, a line stops short of where the lane's
	-- other side turns across it (the curb on a bend's inside; on its outside, the corner a leaning line would run on
	-- past), its corners clear of that; the lines across the stalls' backs follow the lane round, and a stop that wouldn't
	-- fit there is left out. All of it rests on the road (see laid), or the lane's own surface: tops (see Emit.topOver).
	-- bare: no line runs along the lane's side by the traffic (an emergency or bike lane between it and the edge line):
	-- T-Marks then have a bar along it, Boxes a line of their own there. Counted in stats.
	local park: any = if opts.noShoulders then nil else src.parking
	local function stalls(poly: any, isClosed: boolean, side: number, depth: number, s0: number, s1: number, tops: { any }?, bare: boolean?)
		local style = S.ParkingMarkings
		local stops = park.stop and S.ParkingStyle ~= "Parallel"
		if style == "None" and not stops then
			return
		end
		local pts = table.clone(poly)
		if isClosed then
			table.insert(pts, poly[1])
		end
		-- (each run's frame: along it as it climbs, out from the road on this side, up)
		local acc, frames = { 0 }, {}
		for k = 2, #pts do
			local v = pts[k] - pts[k - 1]
			acc[k] = acc[k - 1] + v.Magnitude
			local flat = Vector3.new(v.X, 0, v.Z)
			if v.Magnitude > 1e-6 and flat.Magnitude > 1e-6 then
				local right = Vector3.new(-flat.Z, 0, flat.X).Unit
				-- (leaning with a banked road: out as far in plan as without)
				local leaning = Banking.lean((pts[k] + pts[k - 1]) / 2, right)
				frames[k] = { dir = v.Unit, out = leaning * side, up = leaning:Cross(v.Unit).Unit }
			end
		end
		local len = acc[#pts]
		local lay = stallLayout()
		local travel = if side > 0 or not S.TwoWay then 1 else -1
		local lean = lay.lean * travel
		local pitch = lay.pitch
		local count, first
		if isClosed then
			count = math.floor(len / pitch + 1e-6)
			if count < 2 then
				return
			end
			pitch = len / count
			first = 0
		else
			local avail = len - s0 - s1 - math.abs(lean)
			count = math.floor(avail / pitch + 1e-6)
			if count < 1 then
				return
			end
			first = s0 + (avail - count * pitch) / 2 + math.max(-lean, 0)
		end
		-- (the stall line d studs along the lane: its end by the traffic, where it would meet the lane's other side, the
		-- lane's up there and its way out toward that side; nil on a run too short to have a frame. Asked for in order
		-- along the lane, each from the run the last was on.)
		local cursor = 2
		local function lineAt(d: number): (any, any, any, any)
			local best: number? = nil
			local k = cursor
			while k <= #pts do
				if frames[k] and (best == nil or d > acc[k - 1] - 1e-9) then
					best = k
				end
				if d <= acc[k] + 1e-9 and best then
					break
				end
				k += 1
			end
			if not best then
				return nil, nil, nil, nil
			end
			cursor = best
			local f = frames[best]
			local a, seg = pts[best - 1], acc[best] - acc[best - 1]
			local p = a:Lerp(pts[best], math.clamp((d - acc[best - 1]) / seg, 0, 1))
			return p - f.out * (depth / 2), p + f.out * (depth / 2) + f.dir * lean, f.up, f.out
		end
		local m = #pts
		local lw2 = S.LineWidth
		local sa, ca = math.sin(math.rad(lay.angle)), math.abs(math.cos(math.rad(lay.angle)))
		-- (how far short of the lane's other side a line ends along it, meeting that at an angle with sine sn and cosine
		-- cs: its corners clear of it by a twentieth of a stud, and with Boxes the line across the stalls' backs, centred on
		-- the lines' ends, too; a quarter stud at least)
		local function gapFor(sn: number, cs: number): number
			local clear = (if style == "Boxes" then lw2 / 2 else lw2 / 2 * cs) + 0.05
			return math.max(0.25, clear / math.max(sn, 0.2))
		end
		-- (the lane's other side: by the curb, or the road's edge; as far in from that as the lines end on a straight run,
		-- along which the lines across the stalls' backs run round bends; and, where no line runs along the lane's side by
		-- the traffic (`bare`: an emergency or bike lane between it and the edge line), half a line in from that, where
		-- a box's own line runs)
		local inset = gapFor(sa, ca) * sa
		local curb = besideLine(pts, side, depth / 2, isClosed)
		local backLine = besideLine(pts, side, depth / 2 - inset, isClosed)
		local frontLine = if bare and style == "Boxes" then besideLine(pts, side, -(depth / 2 - lw2 / 2), isClosed) else nil
		if not (curb and backLine) then
			return
		end
		local function crossing(a: any, b: any): (number?, number, number)
			local t, sn, cs = crossingOf(curb, a, b)
			return t, sn, cs
		end
		-- (a line from A meant to reach `to` on the lane's other side: ending short of that, or of where it crosses that
		-- first, see gapFor)
		local function ending(A: any, to: any): any
			local v = to - A
			local t, sn, cs = crossing(A, to)
			if not t then
				return to - v.Unit * gapFor(sa, ca)
			end
			return A + v * t - v.Unit * gapFor(sn, cs)
		end
		local top1, top2 = Tuning.MARK_TOP + 0.0035 * Tuning.MARK_FINE, Tuning.MARK_TOP + 0.007 * Tuning.MARK_FINE
		local function line(a: any, b: any, top: number, up: any)
			if Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude >= 0.05 then
				stats.marking += laid(park.mark, a, b, lw2, nil, top, "ParkingLine", up, tops)
			end
		end
		-- each line: { its end by the traffic, its other end, up, how far along the lane that lies, where it was meant to
		-- reach, the lane's way out toward its other side there }; none where a bend leaves it under a stud long
		local lines = if isClosed then count - 1 else count
		local ends: { any } = {}
		for k = 0, lines do
			local d = first + k * pitch
			local A, to, up, out = lineAt(d)
			local B = if A then ending(A, to) else nil
			ends[k] = if A and (B - A):Dot((to - A).Unit) >= 1 then { A, B, up, d + lean, to, out } else nil
		end
		for k = 0, lines do
			local e = ends[k]
			if e then
				local A, B, up, out = e[1], e[2], e[3], e[6]
				local v = B - A
				-- (a hairpin's two lines either side of it, joined at the curb: not at the ends of a row)
				local hairpin = style == "Hairpin" and (isClosed or (k > 0 and k < lines))
				if style == "Lines" or style == "Boxes" or (style == "Hairpin" and not hairpin) then
					line(A, B, top1, up)
				elseif style == "T-Marks" then
					line(A, A + v.Unit * math.min(3, v.Magnitude * 0.4), top1, up)
					-- (and its bar along the lane's side, where no line runs there)
					if bare then
						local along = Vector3.new(-out.Z, 0, out.X) * 1.25
						local c = A + out * (lw2 / 2)
						line(c - along, c + along, top2, up)
					end
				elseif hairpin then
					-- (each starting on the lane's side by the traffic, not past it where the stall leans)
					local across = Vector3.new(-v.Z, 0, v.X).Unit * 0.75
					local function start(P: any): any
						local into = (P - A):Dot(out)
						local slant = Vector3.new(v.X, 0, v.Z).Unit:Dot(out)
						return if into < 0 then P + v.Unit * (-into / math.max(slant, 0.2)) else P
					end
					local A1, A2 = start(A - across), start(A + across)
					local B1, B2 = ending(A1, e[5] - across), ending(A2, e[5] + across)
					if (B1 - A1):Dot(v) > 0 and (B2 - A2):Dot(v) > 0 then
						line(A1, B1, top1, up)
						line(A2, B2, top1, up)
						local bend = (B2 - B1).Unit * (lw2 / 2)
						line(B1 - bend, B2 + bend, top2, up)
					end
				end
			end
		end
		-- (a line along the lane from line e's end to line f's: round the bends between, along byLine (a point at each bend:
		-- see besideLine), from e's end at a to f's at b; asked for in order along the lane, each picking up where the last
		-- left off, but round the seam of a loop)
		local function router(byLine: { any }): (any, any, any, any, any) -> { any }
			local nextBend = if isClosed then 1 else 2
			return function(e: any, f: any, a: any, b: any): { any }
				local from, to = e[4], f[4]
				local route = { a }
				if isClosed and to < from then
					for k = 1, m - 1 do
						if acc[k] > from + 1e-6 then
							table.insert(route, byLine[k])
						end
					end
					for k = 1, m - 1 do
						if acc[k] < to - 1e-6 then
							table.insert(route, byLine[k])
						end
					end
				else
					while nextBend <= m - 1 and acc[nextBend] <= from + 1e-6 do
						nextBend += 1
					end
					local k = nextBend
					while k <= m - 1 and acc[k] < to - 1e-6 do
						table.insert(route, byLine[k])
						k += 1
					end
				end
				table.insert(route, b)
				return route
			end
		end
		local backRoute = router(backLine)
		local frontRoute = if frontLine then router(frontLine) else nil
		local function layRoute(route: { any }, up: any)
			for i = 1, #route - 1 do
				local a, b = route[i], route[i + 1]
				local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
				if d.Magnitude > 1e-3 then
					local bend = d.Unit * (lw2 / 2)
					line(a - bend, b + bend, top2, up)
				end
			end
		end
		for k = 0, count - 1 do
			local e, f = ends[k], ends[if isClosed then (k + 1) % count else k + 1]
			if e and f then
				if style == "Boxes" then
					layRoute(backRoute(e, f, e[2], f[2]), e[3])
					if frontRoute then
						layRoute(frontRoute(e, f, e[1] + e[6] * (lw2 / 2), f[1] + f[6] * (lw2 / 2)), e[3])
					end
				end
				if stops then
					-- (across the stall's middle, a fifth of a stud into the road, its ends clear of the curb: as far out from
					-- the curb along the stall as its half length leans out toward it at the stall's angle, and a little more,
					-- 2.2 studs at least; out from the shorter of its lines where one stops short round a bend; and left out
					-- unless all of it lies inside the stall, clear of its lines, its end by the traffic and its other end)
					local axis = (e[5] - e[1]).Unit
					local stall = math.min((e[2] - e[1]).Magnitude, (f[2] - f[1]).Magnitude) + 0.25
					local half = math.min(0.32 * math.max(S.StallWidth, 1), 3)
					local a = math.rad(lay.angle)
					local back = math.max(2.2, half * math.cos(a) / math.sin(a) + 1.2)
					local at = (e[1] + f[1]) / 2 + axis * (stall - back)
					local across = axis:Cross(e[3]).Unit * half
					local flatAxis = Vector3.new(axis.X, 0, axis.Z)
					flatAxis = if flatAxis.Magnitude > 1e-6 then flatAxis.Unit * 0.3 else Vector3.zero
					-- (the stall's outline: line e, its other end, line f, its end by the traffic; inside to the left of each
					-- side, or to the right, as it runs round)
					local outline = { e[1], e[2], f[2], f[1] }
					local area = 0
					for i = 1, 4 do
						local p, q = outline[i], outline[i % 4 + 1]
						area += p.X * q.Z - q.X * p.Z
					end
					local turn = if area >= 0 then 1 else -1
					local fits = true
					for _, c in { at - across - flatAxis, at - across + flatAxis, at + across - flatAxis, at + across + flatAxis } do
						for i = 1, 4 do
							local p, q = outline[i], outline[i % 4 + 1]
							local sx, sz = q.X - p.X, q.Z - p.Z
							local sl = math.sqrt(sx * sx + sz * sz)
							if sl > 1e-6 and turn * (sx * (c.Z - p.Z) - sz * (c.X - p.X)) / sl < lw2 / 2 + 0.05 then
								fits = false
							end
						end
					end
					if fits then
						stats.parking += laid(park.stop, at - across, at + across, 0.6, 0.65, 0.45, "WheelStop", e[3])
					end
				end
			end
		end
	end
	-- parking lanes (see Lanes.parkingSpan): moving out with the road's edge where it widens or meets another, as an
	-- emergency lane does, left out where that lane would be (opts.shoulderGaps: junction mouths, up to the marks across a
	-- way in, beside ramps) and round the inside of bends too tight for them (see tightRanges); their own surface (Parking Look Custom), laid on the road like the emergency lane's, and their
	-- stalls along each stretch of them, none within Parking Setback studs of where they're left out (2 of the road's
	-- own end; none of an end carrying on into another road, nor round a loop: see stalls)
	for _, side in (if park then { 1, -1 } else {}) do
		local inner, outer = parkingSpan(layout, side)
		if inner and outer then
			local width = outer - inner
			-- (left out round bends too tight for it too, on the inside of them: see tightRanges; and up to a stop line with
			-- no crosswalk, opts.parkingGaps, see buildJoined)
			local gaps: any = opts.shoulderGaps and opts.shoulderGaps[side]
			local tight = tightRanges(side * outer)
			local own = Street.under(opts, "parkingGaps", "parkingBumps", side)
			-- (its surface's own: that runs on past the last stall to a level crossing, and past a driveway)
			local bed: any = gaps
			if #tight > 0 or (own and #own > 0) then
				gaps = table.clone(gaps or {})
				table.move(tight, 1, #tight, #gaps + 1, gaps)
				bed = table.clone(gaps)
				for _, r in own or {} do
					table.insert(gaps, r)
					if not (r.crossing or r.driveway) or r.under then
						table.insert(bed, r)
					end
				end
			end
			local function shift(fl: any): (number, boolean)
				if fl.bay then
					return side * fl.bay.w[side], false
				end
				return side * fl.delta, fl.m.parking ~= nil and fl.m.parking[side] == true
			end
			local off = side * (inner + outer) / 2
			-- (the surface's tops, which the stalls' lines clear: see stalls)
			local tops: { any } = {}
			if park.surface then
				stats.parking += along(off, width, bed, function(poly: any, lift: any, isClosed: boolean): number
					-- (run on over the other road's where it widens to meet it: a hair over that, see taper)
					local over = cutHeads ~= nil and (cutHeads.start ~= nil or cutHeads.finish ~= nil)
					return emitPolyline(model, park.surface, poly, isClosed, width, lift,
						Tuning.SHOULDER_TOP + (if over then 0.005 * Tuning.PAINT_FINE else 0), "Parking", tops)
				end, nil, 2 * Tuning.LEVEL_STEP, shift, width / 2, { park.surface, Tuning.SHOULDER_TOP, "Parking" })
			end
			if not opts.noMarkings then
				-- (at: how far along; by a driveway, right up to it)
				local function clear(atEnd: boolean?, linked: boolean?, at: number?): number
					if not atEnd and Driveways.beside(driveways, side, at, closed, total) then
						return 0.5
					end
					return if not atEnd then math.max(S.ParkingSetback, 0) elseif linked then 0.5 else 2
				end
				-- (no line along its side by the traffic where something lies between it and the edge line)
				local bare = inner > edgeLineAt(layout, side) + edgeLineW / 2 + 0.05
				along(off, width, gaps, function(poly: any, _: any, isClosed: boolean, from: number?, to: number?, atStart: boolean?, atFinish: boolean?): number
					stalls(poly, isClosed, side, width, if isClosed then 0 else clear(atStart, opts.linkStart, from),
						if isClosed then 0 else clear(atFinish, opts.linkFinish, to), tops, bare)
					return 0
				end, nil, 2 * Tuning.LEVEL_STEP, shift, width / 2)
			end
		end
	end

	-- bike lanes (see shoulderSpan): moving with the lanes beside them where the road widens or meets another, as their
	-- line does (see lineShift: in a bay the turn lanes lie past them); painted where there's paint, open where the
	-- emergency lane opens (junction mouths, ramps, a minor road's end), in dashes where traffic crosses
	-- (opts.bikeRanges[side], Dotted: see buildJoined); a bike symbol every Bike Symbol Spacing studs along each stretch
	-- of it painted whole, as far apart as that divides into
	local bike: any = if opts.noShoulders then nil else src.bike
	-- Bike symbols along the bike lane on `side` (poly: its middle, centerline distances at; width wide), in each stretch
	-- of it (whole: { from, to } by centerline distance) as many as Bike Symbol Spacing divides it into (one where there's
	-- room for one), each on one straight run of it, upright to its traffic: a bicycle seen side on, wheels across the
	-- lane, its wheels a white disc each with the lane's look over the middle (rings), its frame eight strokes. Their
	-- tops lie at four heights a little apart, so no two that overlap lie in one plane. travelBy: one half of a two-way
	-- bike lane (poly its middle, width its own), the way its riders go along the road (1, or -1 back), an arrow ahead of
	-- each bicycle pointing that way (see Lanes.BIKE_ARROW). tops (optional): its paint's (see Emit.topOver), which each
	-- symbol clears where that stands higher than the road under it. edgeReach (optional): how far the road's edge on
	-- `side` lies out from poly; none is placed reaching past that where the lane turns sharply (by over 15 degrees: round
	-- the inside of a bend tighter than the road is wide, whose curb cuts across the lane there). avoid (optional): ranges
	-- of centerline distance ({ s0, s1 }) none lies in (the others where they'd be without them). Returns the part count.
	local function bikeSymbols(poly: any, at: any, whole: { any }, side: number, width: number, marks: { any }?, travelBy: number?, tops: { any }?, edgeReach: number?, avoid: { any }?): number
		local pts, ats = table.clone(poly), table.create(#at)
		local reached = at[1]
		for k = 1, #at do
			reached = math.max(reached, at[k])
			ats[k] = reached
		end
		if closed then
			table.insert(pts, poly[1])
			table.insert(ats, at[1] + total)
		end
		straightRuns(pts, ats)
		local edge = if edgeReach then (besideLine(pts, side, edgeReach, closed)) else nil
		-- (drawn in units: wheels' middles at x = -1 and 1, rings 0.62 out and 0.2 wide; y up the bicycle; with an arrow
		-- ahead of it, the two together half as long as they reach, centred where it's placed)
		local sc = 0.75 * width / 3.44
		local arrow = travelBy ~= nil
		local half = (if arrow then 1.95 else 0.92) * sc
		local stroke = 0.2 * sc
		local travel = travelBy or (if side > 0 or not S.TwoWay then 1 else -1)
		-- (x0, y0, x1, y1, height level: strokes at one level never touch)
		local strokes = {
			{ -1, 0, -0.1, -0.02, 1 }, -- chain stay
			{ -0.36, 0.74, 0.695, 0.74, 1 }, -- top tube
			{ 0.38, 1.02, 0.7, 1.02, 1 }, -- handlebar
			{ -0.64, 0.96, -0.24, 0.96, 1 }, -- saddle
			{ -1, 0, -0.36, 0.74, 2 }, -- seat stay
			{ -0.1, -0.02, 0.769, 0.56, 2 }, -- down tube
			{ -0.1, -0.02, -0.43, 0.95, 3 }, -- seat tube
			{ 1, 0, 0.6, 1.02, 3 }, -- fork
		}
		-- (a shared-lane mark's two chevrons ahead of the bicycle, pointing the way its traffic goes)
		local chevrons = {
			{ -0.9, 1.6, 0, 2.2, 1 }, { 0, 2.2, 0.9, 1.6, 2 },
			{ -0.9, 2.4, 0, 3.0, 1 }, { 0, 3.0, 0.9, 2.4, 2 },
		}
		local made = 0
		-- (on plain road, a shared-lane mark's wheels are rings round the road's look)
		local roadHub: any = nil
		-- (on a banked road: one lying as what's under it does there, across a fold or a twist of it too: its middle, on the
		-- highest of that, its way ahead and to its right, and how far it reaches down for all of it to lie on it)
		local function fit(c: any, fw: any, shared: boolean?): (any, any, any, number)
			c = Banking.onto(c)
			c = Vector3.new(c.X, restAt(c, tops), c.Z)
			local r = Banking.lean(c, Vector3.new(-fw.Z, 0, fw.X).Unit)
			local flatR, flatF = Vector3.new(r.X, 0, r.Z), Vector3.new(fw.X, 0, fw.Z)
			local ahead = flatF.Unit
			local climb = fw.Y / flatF.Magnitude
			local function rest(x: number, y: number): number
				local q = c + flatR * x + ahead * y
				return restAt(Vector3.new(q.X, c.Y + r.Y * x + climb * y, q.Z), tops)
			end
			local dx, dy = 1.3 * sc, 0.9 * sc
			r = Vector3.new(flatR.X, (rest(dx, 0) - rest(-dx, 0)) / (2 * dx), flatR.Z)
			fw = Vector3.new(ahead.X, (rest(0, dy) - rest(0, -dy)) / (2 * dy), ahead.Z).Unit
			local far = if shared or arrow then 3.1 else 1.1
			local highest, lowest = -math.huge, math.huge
			for i = 0, 8 do
				for j = 0, 8 do
					local q = c + r * ((-1.75 + 3.5 * i / 8) * sc) + fw * ((-0.95 + (far + 0.95) * j / 8) * sc)
					local over = restAt(q, tops) - q.Y
					highest, lowest = math.max(highest, over), math.min(lowest, over)
				end
			end
			return c + Vector3.new(0, highest, 0), fw, r, highest - lowest
		end
		local function place(c: any, fw: any, shared: boolean?)
			-- (leaning with a banked road)
			local r = Banking.lean(c, Vector3.new(-fw.Z, 0, fw.X).Unit)
			local up = r:Cross(fw).Unit
			if edge then
				local own = Vector3.new(fw.X, 0, fw.Z).Unit
				local function sharp(j: number): boolean
					local d = edge[j + 1] - edge[j]
					local flat = Vector3.new(d.X, 0, d.Z)
					return flat.Magnitude > 1e-6 and math.abs(flat.Unit:Dot(own)) < math.cos(math.rad(15))
				end
				for _, x in { -1.75, 1.75 } do
					for _, y in { -0.95, 3.1 } do
						if crossingOf(edge, c, c + r * (x * sc) + fw * (y * sc), sharp) then
							return
						end
					end
				end
			end
			-- (over paint standing higher than the road under it - laid as triangles round a climbing bend, or lifted for its
			-- width - raised so its lowest tops, the wheels', clear the paint's by TOP_CLEAR all over it, bicycle, arrow and
			-- chevrons, its pieces reaching down as far again, so none stands off the paint)
			local raised, under = 0, 0
			if Banking.active() then
				c, fw, r, under = fit(c, fw, shared)
				up = r:Cross(fw).Unit
			elseif tops and #tops > 0 then
				for i = 0, 8 do
					for j = 0, 8 do
						local q = c + r * ((-1.75 + 3.5 * i / 8) * sc) + fw * ((-0.95 + 4.05 * j / 8) * sc)
						local y = topOver(tops, q.X, q.Z, q.Y)
						if y then
							raised = math.max(raised, y + Tuning.TOP_CLEAR - (q.Y + up.Y * Tuning.MARK_TOP))
						end
					end
				end
				c += Vector3.new(0, raised, 0)
			end
			local deep = Emit.deepOf(Tuning.MARK_TOP, raised + under)
			local function P(x: number, y: number): any
				return c + r * (x * sc) + fw * ((y - 0.2) * sc)
			end
			if shared and not roadHub then
				roadHub = src.bike.hub:Clone()
				roadHub.Color, roadHub.Material = src.road.base.Color, src.road.base.Material
				roadHub.MaterialVariant = src.road.base.MaterialVariant
			end
			for _, x in { -1, 1 } do
				for k, disc in { { src.bike.wheel, 0.72, 0 }, { if shared then roadHub else src.bike.hub, 0.52, 0.0035 * Tuning.MARK_FINE } } do
					local p = disc[1]:Clone()
					p.Name = "BikeSymbol"
					local h = deep - 0.006 * k
					p.Size = Vector3.new(h, 2 * disc[2] * sc, 2 * disc[2] * sc)
					p.CFrame = CFrame.fromMatrix(P(x, 0) + up * (Tuning.MARK_TOP + disc[3] - h / 2), up, r.Unit)
					p.Parent = model
					made += 1
				end
			end
			for _, st in strokes do
				local a, b = P(st[1], st[2]), P(st[3], st[4])
				local d = b - a
				if d.Magnitude > 1e-3 then
					local ext = d.Unit * (stroke / 2)
					made += emitStrip(model, src.bike.mark, a - ext, b + ext, stroke, deep, Tuning.MARK_TOP + (0.004 + 0.0035 * st[5]) * Tuning.MARK_FINE,
						"BikeSymbol", up)
				end
			end
			for _, st in (if shared then chevrons else {}) do
				local a, b = P(st[1], st[2]), P(st[3], st[4])
				local ext = (b - a).Unit * (stroke / 2)
				made += emitStrip(model, src.bike.mark, a - ext, b + ext, 1.5 * stroke, deep, Tuning.MARK_TOP + (0.004 + 0.0035 * st[5]) * Tuning.MARK_FINE,
					"BikeSymbol", up)
			end
			-- (a two-way bike lane's arrow: its shaft and its head's two strokes each at a height of its own, as they touch)
			for level, st in (if arrow and not shared then ARROW_STROKES else {}) do
				local a, b = P(st[1], st[2]), P(st[3], st[4])
				local ext = (b - a).Unit * (stroke * 0.75)
				made += emitStrip(model, src.bike.mark, a - ext, b + ext, 1.5 * stroke, deep, Tuning.MARK_TOP + (0.004 + 0.0035 * level) * Tuning.MARK_FINE,
					"BikeSymbol", up)
			end
		end
		local spacing = math.max(S.BikeSymbolSpacing, 10)
		for _, run in whole do
			local from, to = run[1], run[2]
			local len = to - from
			-- (none in a short stretch: between an intersection's crosswalks, say; round a ring, one between each two roads
			-- coming in, where there's room)
			if len >= math.max(2 * half + 6, if opts.ring then 0 else spacing / 2) then
				local count = math.max(1, math.floor(len / spacing + 0.5))
				for i = 1, count do
					local s = from + (i - 0.5) * len / count
					-- (round a loop, on whichever lap of it that lies: a stretch can run on past the loop's seam)
					local lap = 0
					if closed then
						while s + lap > ats[#ats] + 1e-6 do
							lap -= total
						end
						while s + lap < ats[1] - 1e-6 do
							lap += total
						end
					end
					-- (on the straight run it lies on, clear of that run's ends and the stretch's)
					for k = 1, #pts - 1 do
						local A, B = ats[k], ats[k + 1]
						if s + lap >= A and s + lap <= B then
							local v = pts[k + 1] - pts[k]
							local room = half + 0.5
							if B - A > 1e-6 and v.Magnitude >= 2 * room then
								local tLo, tHi = room / v.Magnitude, 1 - room / v.Magnitude
								local t = math.clamp((s + lap - A) / (B - A), tLo, tHi)
								local function spot(share: number): (any, any)
									return pts[k]:Lerp(pts[k + 1], share) - v.Unit * (travel * (if arrow then sc else 0)), v.Unit * travel
								end
								local function free(share: number): boolean
									local sAt = A + share * (B - A) - lap
									for _, r in avoid or {} do
										if sAt + half + 1 > r[1] and sAt - half - 1 < r[2] then
											return false
										end
									end
									return sAt - half - 1 >= from and sAt + half + 1 <= to
								end
								-- (on a banked road, up to 6 studs either way along it, where the road under it bends least)
								local best, least = t, math.huge
								for _, by in if Banking.active() then { 0, 1.5, -1.5, 3, -3, 4.5, -4.5, 6, -6 } else {} do
									local share = t + by / v.Magnitude
									if least > 0.05 and share >= tLo and share <= tHi and free(share) then
										local c, fw = spot(share)
										local _, _, _, under = fit(c, fw)
										if under < least - 0.01 then
											best, least = share, under
										end
									end
								end
								if free(best) then
									place(spot(best))
								end
							end
							break
						end
					end
				end
			end
		end
		-- shared-lane marks (marks: { s, shift }, see buildJoined's mixingZone): the bicycle and two chevrons, shift studs
		-- out from the bike lane's middle, where it merges into a lane shared with bikes
		for _, mk in marks or {} do
			for k = 1, #pts - 1 do
				local A, B = ats[k], ats[k + 1]
				if mk.s >= A and mk.s <= B and B - A > 1e-6 then
					local v = pts[k + 1] - pts[k]
					local fw = Vector3.new(v.X, 0, v.Z).Unit * travel
					local r = Vector3.new(-fw.Z, 0, fw.X)
					local c = pts[k]:Lerp(pts[k + 1], (mk.s - A) / (B - A))
					c += Banking.lean(c, r) * (side * travel * mk.shift)
					place(c - fw * (1.2 * sc), v.Unit * travel, true)
					break
				end
			end
		end
		return made
	end
	-- Separators along a line of points pts (a stretch of a bike lane's buffer's middle, or of a transit or HOV lane's
	-- line), 2 studs clear of its ends: low precast concrete curbs (curbs: cw wide, half a stud tall, 6 studs long with 3
	-- between, in the curb's look, square to the road as it climbs and a tenth of a stud into it), flexible delineator
	-- posts every 10 studs (posts: a dark foot, the white post 3 studs tall, two grey reflective bands near its top, named
	-- postName), or with both a post on each curb. Returns the part count.
	local function separatorRun(pts: { any }, curbs: boolean, posts: boolean, cw: number, postName: string): number
		local made, ch = 0, 0.5
		-- (a curb from A to B; its up, or nil where it's too short)
		local function curb(A: any, B: any): any
			local v = B - A
			local flat = Vector3.new(v.X, 0, v.Z)
			if v.Magnitude < 0.5 or flat.Magnitude < 1e-6 then
				return nil
			end
			local fw = v.Unit
			local right, up = Banking.frame(fw, (A + B) / 2)
			local p: any = Instance.new("Part")
			p.Name = "Separator"
			p.Anchored, p.CanTouch = true, false
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			Materials.paint(p, "CurbMaterial")
			p.Color = toColor(S.CurbColor)
			p.Size = Vector3.new(cw, ch + 0.1, v.Magnitude)
			p.CFrame = CFrame.fromMatrix((A + B) / 2 + up * ((ch - 0.1) / 2), right, up, -fw)
			p.Parent = model
			made += 1
			return up
		end
		-- (a post standing at p, `base` up: none under a level crossing's gate)
		local function post(p: any, up: any, base: number)
			if LaneEnds.underGate(opts.gates, p) then
				return
			end
			local across = up:Cross(Vector3.zAxis)
			across = if across.Magnitude > 1e-3 then across.Unit else Vector3.xAxis
			for _, piece in { { 0.7, 0.12, 0.04, { 45, 45, 48 } }, { 0.3, 3, 1.5, { 240, 240, 240 } },
				{ 0.34, 0.16, 2.28, { 175, 178, 185 } }, { 0.34, 0.16, 2.63, { 175, 178, 185 } } }
			do
				local c: any = Instance.new("Part")
				c.Name = postName
				c.Shape = Enum.PartType.Cylinder
				c.Anchored, c.CanTouch = true, false
				c.TopSurface, c.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
				c.Material = Enum.Material.SmoothPlastic
				c.Color = toColor(piece[4])
				c.Size = Vector3.new(piece[2], piece[1], piece[1])
				c.CFrame = CFrame.fromMatrix(p + up * (base + piece[3]), up, across)
				c.Parent = model
				made += 1
			end
		end
		local acc = { 0 }
		for k = 2, #pts do
			acc[k] = acc[k - 1] + (pts[k] - pts[k - 1]).Magnitude
		end
		local len = acc[#pts]
		-- (the point d studs along it)
		local function pointAt(d: number): any
			for k = 2, #pts do
				if d <= acc[k] or k == #pts then
					local seg = acc[k] - acc[k - 1]
					return pts[k - 1]:Lerp(pts[k], if seg > 1e-9 then math.clamp((d - acc[k - 1]) / seg, 0, 1) else 0)
				end
			end
			return pts[1]
		end
		local room = len - 4
		if curbs then
			local n = math.floor((room + 3) / 9)
			local from = 2 + (room - (9 * n - 3)) / 2
			for i = 0, n - 1 do
				local A, B = pointAt(from + 9 * i), pointAt(from + 9 * i + 6)
				local up = curb(A, B)
				if posts and up then
					post((A + B) / 2, up, ch)
				end
			end
		elseif posts and room >= 0 then
			local n = math.floor(room / 10) + 1
			local from = 2 + (room - 10 * (n - 1)) / 2
			for i = 0, n - 1 do
				local p = pointAt(from + 10 * i)
				post(p, Banking.up(p), 0)
			end
		end
		return made
	end
	-- A bike lane's buffer on `side` (buf = { inner, outer }, see laneLayout), moving with it, wherever the bike lane is
	-- painted whole (see bikePlan's ranges: not where traffic crosses it, nor where it opens, nor where its own lines
	-- open, bikeLineGaps: across a stop line, say): hatched across (Markings As Parts: a line at a slant every three
	-- buffers' widths or so, at least 4 studs, clear of the lines either side and of each stretch's ends) and, Bike
	-- Buffer Separator, down its middle (see separatorRun), a stud clear of an approach's own separator where that's built
	-- (opts.separators, see below), where they're left out. Returns the part count.
	local function bikeBuffer(side: number, buf: any): number
		local made = 0
		local bw = buf[2] - buf[1]
		local poly, lift, _, _, at = offsetPath(path, segs, closed, roundAt, side * (buf[1] + buf[2]) / 2, halfW, bw)
		taper(poly, lift, at, nil, bikeShift(side), bw / 2)
		shortOfEnds(poly, 2 * Tuning.LEVEL_STEP)
		-- (its stretches, as point lists: extra ranges left out too)
		local function stretches(extra: { any }): { any }
			local ranges: { any } = {}
			for _, field in { "shoulderGaps", "bikeRanges", "bikeLineGaps" } do
				for _, r in LaneEnds.cut(opts[field] and opts[field][side], side * buf[1], side * buf[2]) or {} do
					table.insert(ranges, { r[1], r[2], if r[3] == "Solid" then "Solid" else "Gap" })
				end
			end
			table.move(extra, 1, #extra, #ranges + 1, ranges)
			local pieces = if #ranges > 0 then splitLine(poly, lift, at, closed, total, "Solid", ranges) else nil
			if not pieces then
				local pts = table.clone(poly)
				if closed then
					table.insert(pts, poly[1])
				end
				return { pts }
			end
			local list = {}
			for _, pc in pieces do
				if pc.style == "Solid" then
					table.insert(list, pc.poly)
				end
			end
			return list
		end
		if not (src.textured or opts.noMarkings) then
			local every = math.max(4, 3 * bw)
			local reach = (bw / 2 - lw / 2) * 0.95
			for _, pts in stretches({}) do
				local len = 0
				for k = 2, #pts do
					len += (pts[k] - pts[k - 1]).Magnitude
				end
				local run = 0
				for k = 2, #pts do
					local a, b = pts[k - 1], pts[k]
					local seg = (b - a).Magnitude
					local fw = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
					if seg > 1e-6 and fw.Magnitude > 1e-6 then
						-- (along the road as it climbs, out from it on this side, mirrored either side of the road)
						local d = (b - a) / seg
						local right = Banking.lean((a + b) / 2, Vector3.new(-fw.Z, 0, fw.X).Unit)
						local up = right:Cross(d).Unit
						local t = (every / 2 - run) % every
						while t <= seg and run + t <= len - reach - lw do
							local c = a:Lerp(b, t / seg)
							made += emitStrip(model, src.white, c - right * (side * reach) - d * reach, c + right * (side * reach) + d * reach,
								lw, Tuning.MARK_H, Tuning.MARK_TOP, "Line", up)
							t += every
						end
						run += seg
					end
				end
			end
		end
		local kind = S.BikeBufferSeparator
		if opts.noBarriers or not (kind == "Posts" or kind == "Curbs" or kind == "Posts And Curbs") then
			return made
		end
		local curbs, posts = kind ~= "Posts", kind ~= "Curbs"
		local cw = math.clamp(bw * 0.4, 0.5, 1)
		-- (beside an approach's separator, where it's built: a raised strip down the buffer, not a painted one, which is the
		-- buffer itself; nor with texture markings, see below)
		local extra: { any } = {}
		local stripped = bike ~= nil and not (src.textured or opts.noMarkings) and S.BikeSeparator ~= "Painted Buffer"
		for _, r in (if stripped then (opts.separators and opts.separators[side]) or {} else {}) do
			table.insert(extra, { r[1] - 1, r[2] + 1, "Gap" })
		end
		for _, r in Driveways.gaps(driveways, side) do
			table.insert(extra, r)
		end
		for _, pts in stretches(extra) do
			made += separatorRun(pts, curbs, posts, cw, "BikePost")
		end
		return made
	end
	for _, side in (if bike then { 1, -1 } else {}) do
		local plan = bikePlan(side)
		if plan then
			local width = plan.width
			local poly, lift, chordDip, at, pieces = plan.poly, plan.lift, plan.chordDip, plan.at, plan.pieces
			local paint = bike.surface
			-- (its paint's top, run by run and dash by dash, for what lies on it to clear it where it stands higher than
			-- the road under that: laid as triangles round a climbing bend, or lifted for its width, see Emit.topOver)
			local tops: { any } = {}
			local function lay(pts: any, lifts: any, isClosed: boolean, style: string, dip: any): number
				if not paint then
					return 0
				elseif style == "Dotted" then
					-- (a hair over the solid paint, whose run ending where they begin round a bend (a taper's) would cross the
					-- first: in dashes a little longer than the lines', so their ends never lie in one plane (the lines beside
					-- it dash beside these, see bikePlan); or, Bike Conflict Paint Solid, all along, its lines dotted alone)
					if S.BikeConflictPaint == "Solid" then
						return emitPolyline(model, paint, pts, isClosed, width, lifts, Tuning.SHOULDER_TOP + 0.0025 * Tuning.PAINT_FINE, "BikeLane", tops)
					end
					return (emitDashed(model, paint, pts, isClosed, width, 3.4, 2.6, lifts, dip, Tuning.SHOULDER_TOP + 0.0025 * Tuning.PAINT_FINE, "BikeLane",
						nil, tops))
				end
				return emitPolyline(model, paint, pts, isClosed, width, lifts, Tuning.SHOULDER_TOP, "BikeLane", tops)
			end
			-- (by centerline distance, the stretches painted whole)
			local whole: { any } = {}
			if pieces then
				for _, pc in pieces do
					local dip = chordDip and function(a: any, b: any, k1: number, k2: number): number
						return chordDip(a, b, pc.map[k1], pc.map[k2])
					end
					stats.bike += lay(pc.poly, pc.lift, false, pc.style, dip)
					if pc.style == "Solid" then
						table.insert(whole, { pc.from, pc.to })
					end
				end
				if paint then
					stats.bike += LaneEnds.fill(model, paint, { poly = poly, lift = lift, at = at, closed = closed, total = total }, width,
						Tuning.SHOULDER_TOP, "BikeLane", plan.ranges)
				end
			else
				stats.bike += lay(poly, lift, closed, "Solid", chordDip)
				local hi = at[1]
				for k = 2, #at do
					hi = math.max(hi, at[k])
				end
				whole = { { at[1], if closed then at[1] + total else hi } }
			end
			-- (and the shared-lane marks of a mixing zone, see buildJoined, symbols or not; a two-way bike lane's each way in
			-- its own half, its riders keeping to their right: by the road's edge the way the road runs on its right side,
			-- back the other way on its left, the other half the other way, see Lanes.BIKE_ARROW)
			local sp = layout.spans[side]
			local marks = opts.sharrows and opts.sharrows[side]
			if not opts.noMarkings and (S.BikeSymbols or marks) then
				-- (none round the inside of a bend too tight for the bike lane, its line folding over itself there: see
				-- tightRanges)
				local avoid = tightRanges(side * plan.outer)
				local spots = if S.BikeSymbols then whole else {}
				if sp.twoWay then
					local mid = (plan.inner + plan.outer) / 2
					for _, h in { { mid, plan.outer, side }, { plan.inner, mid, -side } } do
						local hw = h[2] - h[1]
						local hpoly, hlift, _, _, hat = offsetPath(path, segs, closed, roundAt, side * (h[1] + h[2]) / 2, halfW, hw)
						taper(hpoly, hlift, hat, nil, bikeShift(side), hw / 2)
						shortOfEnds(hpoly, 2 * Tuning.LEVEL_STEP)
						stats.bike += bikeSymbols(hpoly, hat, spots, side, hw, nil, h[3], tops, halfW - (h[1] + h[2]) / 2, avoid)
					end
				else
					stats.bike += bikeSymbols(poly, at, spots, side, width, marks, nil, tops, halfW - (plan.inner + plan.outer) / 2,
						avoid)
				end
			end
			-- its own lines (opening and dashed with its paint, and where the marks across a junction's end cross them:
			-- opts.bikeLineGaps), moving with it: past an emergency lane or its buffer, the line between them; past an
			-- emergency lane, its buffer's line on that lane's side; down a two-way one's middle, dashed in the Center Color
			if not (src.textured or opts.noMarkings) then
				local lineRanges: { any } = {}
				for _, field in { "shoulderGaps", "bikeRanges", "bikeLineGaps" } do
					for _, r in (opts[field] and opts[field][side]) or {} do
						table.insert(lineRanges, r)
					end
				end
				-- (the buffer's line past it, past an emergency lane, open wherever the bike lane isn't painted whole, as the
				-- buffer is; a two-way one's middle dashed wherever its paint is whole, dotted beside its dashes)
				local bufferRanges: { any } = {}
				local middleRanges: { any } = {}
				for _, field in { "shoulderGaps", "bikeRanges", "bikeLineGaps" } do
					for _, r in (opts[field] and opts[field][side]) or {} do
						-- (r.each: a bump's, each line cut where it runs across it alone, see Street)
						table.insert(bufferRanges, if field == "bikeRanges" and r[3] ~= "Solid" and not r.each then { r[1], r[2], "Gap" } else r)
						table.insert(middleRanges, if r[3] == "Solid" then { r[1], r[2], "Dashed" } else r)
					end
				end
				-- (each beside its paint's dashes where they're dashed, but the buffer's line past it: its own dots)
				local own: { any } = {}
				if sp.line then
					table.insert(own, { sp.line, "Solid", src.white, plan.sections, lineRanges })
				end
				if sp.bufferLine then
					table.insert(own, { sp.bufferLine, "Solid", src.white, nil, bufferRanges })
				end
				if sp.twoWay then
					table.insert(own, { (plan.inner + plan.outer) / 2, "Dashed", src.center, plan.sections, middleRanges, true })
				end
				for _, ln in own do
					-- (each up to a level crossing's paving where it lies)
					local list = ln[5]
					for k, r in list do
						if r.edges then
							list = if list == ln[5] then table.clone(list) else list
							list[k] = atCrossing(r, side * ln[1], lw, true)
						end
					end
					local lpoly, llift, _, ldip, lat = offsetPath(path, segs, closed, roundAt, side * ln[1], halfW, lw)
					ldip = taper(lpoly, llift, lat, ldip, bikeShift(side), lw / 2)
					shortOfEnds(lpoly, Tuning.LEVEL_STEP)
					-- (a two-way one's middle lies on its paint: its dashes clear the paint's top too, see Emit.topDip)
					local dip = ldip
					if ln[6] and #tops > 0 then
						dip = function(a: any, b: any, k1: number, k2: number): number
							return math.max(if ldip then ldip(a, b, k1, k2) else -math.huge, topDip(tops, a, b, lw / 2))
						end
					end
					stats.marking += emitLineRanges(model, ln[3], lpoly, llift, lat, closed, total, lw, ln[2],
						if #list > 0 then list else nil, dip, ln[4], pd.joined)
				end
			end
		end
	end
	-- its buffer (see laneLayout), moving with it, wherever the bike lane is painted whole (not where traffic crosses it,
	-- nor where it opens): hatched across between its lines, a line at a slant every three buffers' widths or so; and
	-- what Bike Buffer Separator puts down its middle (not beside an approach's own separator, see below), painted in or
	-- not
	for _, side in (if opts.noShoulders then {} else { 1, -1 }) do
		local buf = layout.spans[side].buffer
		if buf then
			stats.bike += bikeBuffer(side, buf)
		end
	end

	-- Separators (opts.separators[side] = { { lo, hi, noseLo?, noseHi? } } by centerline distance: an approach's Separated
	-- or Protected Corner bike lane, see buildJoined) along the bike lane's side toward the lanes, moving with it: a
	-- raised strip in the curb's look, its ends rounded (noseLo / noseHi: a corner island's wider round end there, out
	-- into the lanes beside it), or (Bike Lane Separator: Painted Buffer) a buffer two lines wide hatched across. Where
	-- the bike lane has a buffer of its own (see laneLayout), the strip stands down its middle, no wider than it, and a
	-- painted one is that buffer, already there.
	for side, list in (if bike and not (src.textured or opts.noMarkings) then opts.separators or {} else {}) do
		local inner = shoulderSpan(layout, side, true)
		local spans = layout.spans[side]
		local buf = spans.buffer
		local painted = S.BikeSeparator == "Painted Buffer"
		if inner and #list > 0 and not (painted and buf) then
			local lineAt = if buf then (buf[1] + buf[2]) / 2 elseif spans.out and spans.line then spans.line else edgeLineAt(layout, side)
			local sw = if painted then math.clamp(S.BikeLaneWidth / 4, 1, 2) else math.clamp(S.BikeLaneWidth / 5, 0.8, 1.4)
			if buf then
				sw = math.min(sw, math.max(buf[2] - buf[1] - lw, 0.3))
			elseif painted and edgeLineW > lw and not (spans.out and spans.line) then
				-- (its two lines either side of an edge line wider than they are)
				sw = math.max(sw, edgeLineW + lw)
			end
			local h, thick = S.CurbHeight, S.Thickness
			local depth = h + math.max(thick - Tuning.LEVEL_STEP, 0.01)
			local function curbPart(shape: string?): any
				local p: any = Instance.new("Part")
				p.Name = "Separator"
				p.Anchored, p.CanTouch = true, false
				p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
				Materials.paint(p, "CurbMaterial")
				p.Color = toColor(S.CurbColor)
				if shape == "Cylinder" then
					p.Shape = Enum.PartType.Cylinder
				end
				return p
			end
			local strip = curbPart()
			strip.Size = Vector3.new(sw, depth, 1)
			local tpl = {
				strips = { { base = strip, x = 0, y = h - depth / 2, rot = CFrame.identity, size = strip.Size, axis = 3, yAxis = 2,
					thicken = true, tile = false, lo = -sw / 2, hi = sw / 2 } },
				repeats = {}, lo = -sw / 2, hi = sw / 2, width = sw, length = 1, pullBack = Tuning.LEVEL_STEP,
			}
			-- (an upright round end, its middle `inward` in toward the lanes from the strip's end p)
			local function roundEnd(p: any, d: any, radius: number, inward: number)
				local fw = Vector3.new(d.X, 0, d.Z)
				if fw.Magnitude < 1e-6 then
					return
				end
				fw = fw.Unit
				local toLanes = Banking.lean(p, Vector3.new(-fw.Z, 0, fw.X) * -side)
				local up = Banking.up(p)
				local post = curbPart("Cylinder")
				post.Size = Vector3.new(depth, 2 * radius, 2 * radius)
				post.CFrame = CFrame.fromMatrix(p + toLanes * inward + up * (h - depth / 2 - 0.004), up, fw)
				post.Parent = model
				stats.bike += 1
			end
			local nose = math.clamp(layout.laneW / 5, 1.5, 3)
			for _, r in list do
				local gaps = { { -1e9, r[1], "Gap" }, { r[2], 1e9, "Gap" } }
				if painted then
					-- the buffer's two lines and its hatching, every 4 studs across it at a slant
					for _, edge in { -1, 1 } do
						local off = side * (lineAt + edge * sw / 2)
						local poly, lift, _, chordDip, at = offsetPath(path, segs, closed, roundAt, off, halfW, lw)
						chordDip = taper(poly, lift, at, chordDip, bikeShift(side), lw / 2)
						stats.marking += emitLineRanges(model, src.white, poly, lift, at, closed, total, lw, "Solid", gaps, chordDip)
					end
					local poly, lift, _, _, at = offsetPath(path, segs, closed, roundAt, side * lineAt, halfW, sw)
					taper(poly, lift, at, nil, bikeShift(side), sw / 2)
					for _, pc in splitLine(poly, lift, at, closed, total, "Solid", gaps) or {} do
						local pts = pc.poly
						local run = 0
						for k = 2, #pts do
							local a, b = pts[k - 1], pts[k]
							local seg = (b - a).Magnitude
							local fw = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
							if seg > 1e-6 and fw.Magnitude > 1e-6 then
								fw = fw.Unit
								local rr = Banking.lean((a + b) / 2, Vector3.new(-fw.Z, 0, fw.X))
								local up = rr:Cross(fw).Unit
								local t = (4 - run % 4) % 4
								while t <= seg do
									local c = a:Lerp(b, t / seg)
									local half = (sw / 2 - lw / 2) * 0.95
									stats.marking += emitStrip(model, src.white, c - rr * half - fw * half, c + rr * half + fw * half, lw,
										Tuning.MARK_H, Tuning.MARK_TOP, "Line", up)
									t += 4
								end
								run += seg
							end
						end
					end
				else
					-- (open across a driveway)
					for _, g in Driveways.gaps(driveways, side) do
						table.insert(gaps, g)
					end
					stats.bike += along(side * lineAt, sw, gaps, function(poly: any, lift: any, isClosed: boolean, from: number?, to: number?): number
						local made = emitBarrier(model, tpl, poly, lift, isClosed, side < 0, nil)
						if not isClosed and #poly >= 2 then
							-- (rounded ends: a corner island's wider)
							local noseLo = r.noseLo and not Driveways.beside(driveways, side, from, closed, total)
							local noseHi = r.noseHi and not Driveways.beside(driveways, side, to, closed, total)
							roundEnd(poly[1], poly[2] - poly[1], if noseLo then nose else sw / 2, if noseLo then nose - sw / 2 else 0)
							roundEnd(poly[#poly], poly[#poly] - poly[#poly - 1], if noseHi then nose else sw / 2,
								if noseHi then nose - sw / 2 else 0)
						end
						return made
					end, nil, Tuning.LEVEL_STEP, bikeShift(side), sw / 2)
				end
			end
		end
	end

	-- Words (and an HOV lane's diamond) along reserved lane rl's middle (poly, centerline distances at; width: its paint's)
	-- in each stretch of it (whole: { from, to } by centerline distance), as many as Transit Text Spacing / HOV Symbol
	-- Spacing divides it into (one where there's room), each on one straight run of it, upright to its traffic: in rows,
	-- the nearest the traffic coming to them first (HOV Symbols' diamond, then each word of the text in turn, read first),
	-- half a letter's height apart; its letters (see Lanes.LANE_GLYPHS) three times as tall as wide, as wide as the
	-- longest word lets them fit across the lane (at most 2.5 studs), their strokes a fifth as wide, in the Line Color.
	-- Built mirrored (Drive On: Left, see Mirror), drawn mirrored, so they read right once mirrored back. tops: its paint's
	-- (see Emit.topOver), which they clear where that stands higher than the road under it. Returns the part count.
	local function laneMessages(poly: any, at: any, whole: { any }, rl: any, width: number, tops: { any }): number
		local text = if rl.kind == "Transit" then S.TransitText else S.HOVText
		local words: { string } = {}
		if text ~= "None" then
			for word in string.gmatch(text, "%S+") do
				table.insert(words, word)
			end
		end
		local diamond = rl.kind == "HOV" and S.HOVSymbols
		if #words == 0 and not diamond then
			return 0
		end
		-- (a word's width in letter widths, with its strokes (a fifth of one each) and the gaps between its letters)
		local function units(word: string): number
			local w, n = 0, 0
			for ch in string.gmatch(word, ".") do
				local g = LANE_GLYPHS[ch]
				if g then
					w += g.w
					n += 1
				end
			end
			return w + 0.2 * n + 0.35 * math.max(n - 1, 0)
		end
		local widest = 0
		for _, word in words do
			widest = math.max(widest, units(word))
		end
		local cw = if widest > 0 then math.min(math.max(width - 1, 0.5) / widest, 2.5) else 0
		local H, sw, gx = 3 * cw, 0.2 * cw, 0.35 * cw
		local dh, dw, dsw = math.clamp(width * 0.55, 2.5, 6), math.clamp(width * 0.13, 0.6, 1.5), 0.4
		-- (a diamond no wider than fits between the lane's lines: none where that's too narrow)
		dw = math.min(dw, (width - dsw) / 2 - 0.1)
		diamond = diamond and dw >= 0.3
		local rows: { any } = {}
		if diamond then
			table.insert(rows, { len = 2 * dh })
		end
		for _, word in words do
			table.insert(rows, { len = H, word = word })
		end
		if #rows == 0 then
			return 0
		end
		local gap = math.max(0.5 * H, 2)
		local long = -gap
		for _, row in rows do
			long += row.len + gap
		end
		local half = long / 2
		local pts, ats = table.clone(poly), table.create(#at)
		local reached = at[1]
		for k = 1, #at do
			reached = math.max(reached, at[k])
			ats[k] = reached
		end
		if closed then
			table.insert(pts, poly[1])
			table.insert(ats, at[1] + total)
		end
		straightRuns(pts, ats)
		local flip = if Mirror.active then -1 else 1
		local made = 0
		local function place(c: any, fw: any)
			-- (leaning with a banked road)
			c = Banking.onto(c)
			local r = Banking.lean(c, Vector3.new(-fw.Z, 0, fw.X).Unit)
			local up = r:Cross(fw).Unit
			-- (each stroke resting on the road, or on the paint where that stands higher: see laid)
			local function stroke(a: any, b: any, w: number, level: number, name: string)
				local d = b - a
				if d.Magnitude > 1e-3 then
					local ext = d.Unit * (w / 2)
					made += laid(src.lanes.mark, a - ext, b + ext, w, nil, Tuning.MARK_TOP + (0.004 + 0.0035 * level) * Tuning.MARK_FINE,
						name, up, tops)
				end
			end
			local y = -half
			for _, row in rows do
				local mid = y + row.len / 2
				local function P(x: number, along: number): any
					return c + r * (flip * x) + fw * (mid + along)
				end
				if not row.word then
					stroke(P(0, -dh), P(dw, 0), dsw, 1, "LaneSymbol")
					stroke(P(dw, 0), P(0, dh), dsw, 2, "LaneSymbol")
					stroke(P(0, dh), P(-dw, 0), dsw, 1, "LaneSymbol")
					stroke(P(-dw, 0), P(0, -dh), dsw, 2, "LaneSymbol")
				else
					local x = -units(row.word) * cw / 2
					for ch in string.gmatch(row.word, ".") do
						local g = LANE_GLYPHS[ch]
						if g then
							local left = x + sw / 2
							for _, st in g.strokes do
								stroke(P(left + st[1] * g.w * cw, (st[2] - 0.5) * H), P(left + st[3] * g.w * cw, (st[4] - 0.5) * H), sw,
									st[5], "LaneText")
							end
							x += g.w * cw + sw + gx
						end
					end
				end
				y += row.len + gap
			end
		end
		local spacing = math.max(if rl.kind == "Transit" then S.TransitTextSpacing else S.HOVSymbolSpacing, 10)
		for _, run in whole do
			local from, to = run[1], run[2]
			local len = to - from
			-- (one in each stretch with room for it, a block between two intersections say; more along a longer one, as
			-- many as Spacing divides it into but no more than fit end to end with room between)
			if len >= long + 6 then
				local count = math.clamp(math.floor(len / spacing + 0.5), 1, math.max(1, math.floor(len / (long + 6))))
				local placed: { number } = {}
				for i = 1, count do
					local s = from + (i - 0.5) * len / count
					-- (on the straight run with room for it nearest there - round a loop, on whichever lap - clear of that run's
					-- ends and the stretch's, and of those already placed)
					local bestMiss, bestK, bestT, bestS = math.huge, nil, 0, 0
					for k = 1, #pts - 1 do
						local A, B = ats[k], ats[k + 1]
						local v = pts[k + 1] - pts[k]
						local room = half + 0.5
						if B - A > 1e-6 and v.Magnitude >= 2 * room then
							local tLo, tHi = room / v.Magnitude, 1 - room / v.Magnitude
							for _, lap in (if closed then { 0, total, -total } else { 0 }) do
								local lo = math.max(A + tLo * (B - A) + lap, from + half + 1)
								local hi = math.min(A + tHi * (B - A) + lap, to - half - 1)
								if lo <= hi then
									local sAt = math.clamp(s, lo, hi)
									local clear = true
									for _, other in placed do
										if math.abs(other - sAt) < long + 2 then
											clear = false
										end
									end
									if clear and math.abs(sAt - s) < bestMiss then
										bestMiss, bestK, bestT, bestS = math.abs(sAt - s), k, (sAt - lap - A) / (B - A), sAt
									end
								end
							end
						end
					end
					if bestK then
						table.insert(placed, bestS)
						local v = pts[bestK + 1] - pts[bestK]
						place(pts[bestK]:Lerp(pts[bestK + 1], bestT), v.Unit * rl.travel)
					end
				end
			end
		end
		return made
	end
	-- Transit and HOV lanes (see Lanes.reservedLanes; none round a roundabout's ring): their words and an HOV lane's
	-- diamond along each stretch of them painted whole (see laneMessages; their paint is laid before the lines, above);
	-- and what stands along their own line where it's solid (its own, or the transit lane's it shares, see lineOwner;
	-- none along a dashed one, nor where it's dashed): Transit Separator's posts or curbs (see separatorRun), HOV
	-- Separation Posts down its buffer, or Barrier, a concrete barrier, 2 studs clear of each end of a stretch.
	for _, rec in reserved do
		local rl, junctions = rec.rl, rec.junctions
		local transit = rl.kind == "Transit"
		if rec.poly and not opts.noMarkings then
			stats.marking += laneMessages(rec.poly, rec.at, rec.whole, rl, rec.width, rec.tops)
		end
		local stand = if transit then S.TransitSeparator
			elseif S.HOVSeparation == "Posts" or S.HOVSeparation == "Barrier" then S.HOVSeparation
			else "None"
		local barrier = if stand == "Barrier" then src.lanes.barrier else nil
		local owned = rl.line ~= nil and lineOwner[math.round(rl.line * 1000)] == rl
		local dashed = transit and (S.TransitLine == "Dashed" or S.TransitLine == "Wide Dashed")
		if rl.line and owned and not dashed and stand ~= "None" and not opts.noBarriers and (barrier or stand ~= "Barrier") then
			local off = rl.line
			local own: any = { off, "Solid", false }
			local function move(fl: any): number
				return (lineShift(own, fl))
			end
			local w = if barrier then barrier.width else 0.6
			local poly, lift, _, _, at = offsetPath(path, segs, closed, roundAt, off, halfW, w)
			taper(poly, lift, at, nil, function(fl: any): (number, boolean)
				return move(fl), false
			end, w / 2)
			shortOfEnds(poly, 2 * Tuning.LEVEL_STEP)
			local ranges = acrossStrip(junctions, off, w, move)
			if barrier then
				for _, r in ranges do
					r[1] -= 2
					r[2] += 2
				end
			end
			-- (and across a driveway, from the lane by the curb)
			for _, g in if rl.curbside then Driveways.gaps(driveways, rl.side) else {} do
				table.insert(ranges, g)
			end
			if barrier then
				ranges = LaneEnds.forGates(ranges, opts.gates, off - w / 2, off + w / 2)
			end
			local pieces = if #ranges > 0 then splitLine(poly, lift, at, closed, total, "Solid", ranges) else nil
			local runs: { any } = {}
			if pieces then
				for _, pc in pieces do
					table.insert(runs, { pc.poly, pc.lift, false })
				end
			else
				table.insert(runs, { poly, lift, closed })
			end
			for _, run in runs do
				if barrier then
					stats.barrier += emitBarrier(model, barrier, run[1], run[2], run[3], false, nil)
				else
					local pts = table.clone(run[1])
					if run[3] then
						table.insert(pts, run[1][1])
					end
					stats.lanes += separatorRun(pts, stand == "Curbs", stand == "Posts", 0.6, "LanePost")
				end
			end
		end
	end

	-- (the road's edge on `side` from s0 to s1 along it, as points and how far each must reach down: what's laid along its curb)
	local function curbFrom(side: number, s0: number, s1: number): ({ any }, { number })
		local line, lifts = {}, {}
		-- (round a loop, over its start: from less than a lap along)
		local laps = if closed then math.floor(s0 / total) * total else 0
		s0, s1 = s0 - laps, s1 - laps
		along(side * halfW, 0.05, if closed then { { s1, s0 + total, "Gap" } } else { { -1e9, s0, "Gap" }, { s1, 1e9, "Gap" } },
			function(poly: any, lift: any): number
				line, lifts = poly, lift
				return 0
			end, nil, nil, function(fl: any): (number, boolean)
				if fl.bay then
					return side * fl.bay.w[side], false
				end
				return side * fl.delta, fl.m.sidewalk[side] == true
			end)
		return line, lifts
	end
	-- sidewalks: outside the road's edges, on a curb; and the driveways through them
	local walk: any = if opts.noSidewalks then nil else src.sidewalk
	if walk then
		for _, side in { 1, -1 } do
			if sidewalkOn(side) then
				local gaps: any = opts.sidewalkGaps and opts.sidewalkGaps[side]
				local function shift(fl: any): (number, boolean)
					if fl.bay then
						return side * fl.bay.w[side], false
					end
					return side * fl.delta, fl.m.sidewalk[side] == true
				end
				stats.sidewalk += along(side * halfW, 0.05, gaps, function(poly: any, lift: any, isClosed: boolean, from: number?, to: number?, atStart: boolean?, atFinish: boolean?): number
					local joins = endJoins(gaps, from, to, atStart, atFinish)
					-- (right up to a driveway, or a crosswalk's ramp in the curb)
					if Driveways.beside(driveways, side, from, closed, total) or Street.beside(street, side, from, closed, total) then
						joins = joins or {}
						joins.flushStart = true
					end
					if Driveways.beside(driveways, side, to, closed, total) or Street.beside(street, side, to, closed, total) then
						joins = joins or {}
						joins.flushFinish = true
					end
					return emitBarrier(model, walk, poly, lift, isClosed, side < 0, joins)
				end, nil, nil, shift)
				for _, d in driveways do
					if d.side == side then
						stats.sidewalk += Driveways.lay(model, d, walk, src.wedge, function(s0: number, s1: number): ({ any }, { number })
							return curbFrom(side, s0, s1)
						end)
					end
				end
			end
		end
	end

	-- a raised median's island (see prepareSources), open over junctions as the median barrier is, moving with the
	-- middle of the lanes where they move (a bay; a road it widens to meet). With Median End Sidewalk, running on to the
	-- crosswalks instead (opts.islandGaps in place of the median barrier's gaps there, opts.medianGaps' refuge ones; see
	-- buildJoined), its ends there (opts.islandPaved) paved in the sidewalk's look as two halves side by side, each left
	-- out where a ramp up onto it lies on its side (opts.islandRamps[side])
	if src.median and not opts.noMedian then
		local function shiftOf(fl: any): (number, boolean)
			if fl.bay then
				return fl.bay.centerBy, false
			elseif fl.joint then
				return 0, false
			end
			return fl.m.center - layout.center, false
		end
		local islandGaps: any = opts.medianGaps
		if opts.islandGaps then
			islandGaps = {}
			for _, r in opts.medianGaps or {} do
				if not r.refuge then
					table.insert(islandGaps, r)
				end
			end
			table.move(opts.islandGaps, 1, #opts.islandGaps, #islandGaps + 1, islandGaps)
		end
		local paved = src.median.paved
		local pavedAt: { any } = if paved then opts.islandPaved or {} else {}
		local mainGaps: any = islandGaps
		if #pavedAt > 0 then
			mainGaps = table.clone(islandGaps or {})
			table.move(pavedAt, 1, #pavedAt, #mainGaps + 1, mainGaps)
		end
		stats.sidewalk += along(layout.center, src.median.width, mainGaps, function(poly: any, lift: any, isClosed: boolean, from: number?, to: number?, atStart: boolean?, atFinish: boolean?): number
			return emitBarrier(model, src.median, poly, lift, isClosed, false, endJoins(mainGaps, from, to, atStart, atFinish))
		end, nil, nil, shiftOf)
		if #pavedAt > 0 then
			-- (everywhere but its paved ends: round a loop, those wrapped onto it first, as splitLine has them)
			local pieces = {}
			for _, r in pavedAt do
				if closed and r[2] - r[1] < total then
					local a = r[1] % total
					local b = a + (r[2] - r[1])
					table.insert(pieces, { a, math.min(b, total) })
					if b > total then
						table.insert(pieces, { 0, b - total })
					end
				else
					table.insert(pieces, { r[1], r[2] })
				end
			end
			table.sort(pieces, function(a: any, b: any): boolean
				return a[1] < b[1]
			end)
			local reached, last = if closed then 0 else -1e9, if closed then total else 1e9
			local elsewhere = {}
			for _, r in pieces do
				if r[1] > reached then
					table.insert(elsewhere, { reached, r[1], "Gap" })
				end
				reached = math.max(reached, r[2])
			end
			if last > reached then
				table.insert(elsewhere, { reached, last, "Gap" })
			end
			local half = src.median.width / 2
			for _, side in { -1, 1 } do
				local gaps = table.clone(islandGaps or {})
				table.move(elsewhere, 1, #elsewhere, #gaps + 1, gaps)
				local ramps = opts.islandRamps and opts.islandRamps[side] or {}
				table.move(ramps, 1, #ramps, #gaps + 1, gaps)
				stats.sidewalk += along(layout.center + side * half / 2, half, gaps, function(poly: any, lift: any, isClosed: boolean, from: number?, to: number?, atStart: boolean?, atFinish: boolean?): number
					return emitBarrier(model, paved, poly, lift, isClosed, false, endJoins(gaps, from, to, atStart, atFinish))
				end, nil, nil, shiftOf)
			end
		end
	end

	if (bt or mbt) and not opts.noBarriers then
		local function barrier(tpl: any, off: number, mirror: boolean, side: number?, raise: number?)
			local gaps: any = LaneEnds.forGates(if side then opts.barrierGaps and opts.barrierGaps[side] else opts.medianGaps, opts.gates,
				off - tpl.width / 2, off + tpl.width / 2)
			-- (an edge barrier moves out with the edge, cut along the joint where the other road's stands there too)
			local onWalk = side ~= nil and walk ~= nil and sidewalkOn(side)
			stats.barrier += along(off, tpl.width, gaps, function(poly: any, lift: any, isClosed: boolean, from: number?, to: number?, atStart: boolean?, atFinish: boolean?): number
				local joins = endJoins(gaps, from, to, atStart, atFinish)
				-- (an edge barrier's ends at the road's own ends have room beside them to flare, see Barrier's ends; one by a
				-- junction or a median's has another barrier there, as has every end of a loop's: it has none of its own)
				if side and tpl.ends then
					joins = joins or {}
					joins.flareStart, joins.flareFinish = atStart == true and not closed, atFinish == true and not closed
				end
				return emitBarrier(model, tpl, poly, lift, isClosed, mirror, joins)
			end, raise, nil, function(fl: any): (number, boolean)
				if fl.bay then
					return if side then side * fl.bay.w[side] else fl.bay.centerBy, false
				end
				if fl.joint then
					return 0, false
				end
				if not side then
					return fl.m.center - layout.center, false
				end
				return side * fl.delta, fl.m.barrier[side] == true and (fl.m.sidewalk[side] == true) == onWalk
			end)
		end
		-- the outer side of an edge barrier lines up with the road edge, or stands on the sidewalk's outer edge (and
		-- emitBarrier sets it bt.inset in from there, so its side doesn't lie in the side of what it stands on)
		for _, side in { 1, -1 } do
			if bt and (if side > 0 then S.RightBarrier else S.LeftBarrier) then
				local onWalk = walk ~= nil and sidewalkOn(side)
				local edge = if onWalk then halfW + S.SidewalkWidth else halfW
				barrier(bt, side * (edge - bt.hi), side < 0, side, if onWalk then S.CurbHeight else 0)
			end
		end
		if mbt and S.MedianType ~= "Turn Lane" then
			local raise = if src.median then S.CurbHeight else nil
			local face = layout.barrierFace
			if face then
				-- (along each side of the median, its side facing the lanes `face` from their middle (the inset emitBarrier
				-- takes it in by taken off), the right one turned round; on a raised median, on its island)
				local inset = mbt.inset or 0
				barrier(mbt, layout.center + face + mbt.lo - inset, true, nil, raise)
				barrier(mbt, layout.center - face - mbt.lo + inset, false, nil, raise)
			else
				-- (centred: its line set out by the inset emitBarrier takes it back in by; on a raised median, on its island)
				barrier(mbt, layout.center - (mbt.lo + mbt.hi) / 2 + (mbt.inset or 0), false, nil, raise)
			end
		end
	end

	-- the platform under it all (see emitPlatform)
	if src.platform and not opts.noPlatform then
		stats.platform += emitPlatform(model, pd, roundAt, corners, src.platform, function(side: number): boolean
			return walk ~= nil and sidewalkOn(side)
		end, opts, { flares = flares, tris = flareTris, taper = taper, widen = widenAlong })
	end

	-- the wall under its raised side where it's banked, and under both where it rises to a level crossing (a ramp's
	-- sidewalks are laid apart from it, see emitRamp)
	if pd.banked and src.fill and not pd.unfilled then
		stats.fill += emitFill(model, pd, src.fill, src.platform ~= nil and not opts.noPlatform, sidewalkOn)
	end

	-- what's placed along it (see Street)
	if streetEnv and #street > 0 then
		roadTop = roadTop or surfaceTop(path, segs, closed, roundAt, halfW)
		streetEnv.edge = curbFrom
		streetEnv.top = function(q: any): number?
			return roadTop(q.X, q.Z, q.Y)
		end
		for _, it in street do
			local made = StreetParts.lay(model, it, streetEnv)
			stats.street += made
			if made == 0 then
				it.of.built, it.of.why = false, it.why or "blank"
			end
		end
	end

	stats.total = stats.surface + stats.corner + stats.marking + stats.barrier + stats.shoulder + stats.sidewalk + stats.platform
		+ stats.bike + stats.parking + stats.lanes + stats.fill + stats.street
	return model, stats, { roundAt = roundAt, total = total, layout = layout, street = street }
end

-- buildGenerated, all it lays leaning with the road where that's banked (pd.bank: see Banking), and known for it.
local function buildLeaning(pd: any, src: any, opts: any): (any, any, any)
	return Banking.over(pd, function(): (any, any, any)
		local model, stats, more = buildGenerated(pd, src, opts)
		Banking.mark(model)
		return model, stats, more
	end)
end

return {
	buildGenerated = buildLeaning,
}
