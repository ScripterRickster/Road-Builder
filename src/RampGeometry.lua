--[[
	RampGeometry: Highway ramps: where a ramp meets a road, the region beside it, its path and lines, levelled with the roads it
	joins.
]]

local Config = require(script.Parent.Config)
local CurveFit = require(script.Parent.CurveFit)
local OffsetPath = require(script.Parent.OffsetPath)
local Emit = require(script.Parent.Emit)
local Lanes = require(script.Parent.Lanes)
local RoadSurface = require(script.Parent.RoadSurface)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)

local S = Config.S
local smoothSlopes = CurveFit.smoothSlopes
local fitOptions = CurveFit.fitOptions
local sampleSpline = CurveFit.sampleSpline
local fitPath = CurveFit.fitPath
local heightOn = OffsetPath.heightOn
local pieceHeight = OffsetPath.pieceHeight
local emitTriangle = Emit.emitTriangle
local edgeLineAt = Lanes.edgeLineAt
local dipReach = RoadSurface.dipReach
local eachSegment = RoadContext.eachSegment
local edgePoint = RoadContext.edgePoint
local edgeHeight = RoadContext.edgeHeight
local Plan2 = PlanGeometry.Plan2
local Tuning = Config.Tuning

-- How far beyond road ctx's edge on `side` (negative: in from it) a ramp of `lanes` lanes may end and still join it:
-- from a lane in from the edge (or from the ramp lanes' centre beside the edge line, if an emergency lane puts that
-- further in) to a little beyond the ramp's width outside it.
local function joinWindow(ctx: any, side: number, lanes: number): (number, number)
	local laneW = ctx.layout.laneW
	local centre = edgeLineAt(ctx.layout, side) + lanes * laneW / 2 - ctx.W / 2
	return math.min(-laneW, centre - laneW), lanes * laneW + 12
end

-- Which side of road ctx a point `lateral` out from its centerline (+ right) is on, for a ramp to join it there: as the
-- middle of its lanes has it (past its centerline where what lies along one side takes more room, see Lanes.laneLayout:
-- a ramp's lanes beside it can lie past its centerline then); and how far outside its edge on that side it lies
-- (negative: in from it).
local function rampSide(ctx: any, lateral: number): (number, number)
	local side = if lateral >= (if ctx.layout then ctx.layout.center else 0) then 1 else -1
	return side, side * lateral - ctx.W / 2
end

-- Where ramp end q, travelling along dir, meets road ctx: { side (of the road), tau (+1 if travelling the way the
-- road's points run), s (centerline distance), edge (distance outside its edge) }, or nil if q isn't at its edge.
local function meetRoad(ctx: any, q: any, dir: any, lanes: number): any
	local pr = ctx.hp.project(q)
	if not pr.seg then
		return nil
	end
	local side, edge = rampSide(ctx, pr.lateral)
	local lo, hi = joinWindow(ctx, side, lanes)
	-- (ctx.slack: as far again as a banked road may stand off the level one, a point placed on it when it did)
	if edge < lo or edge > hi or math.abs(q.Y - pr.foot.Y) > Tuning.LEVEL_GAP + (ctx.slack or 0) then
		return nil
	end
	local sg = ctx.pd.segs[pr.seg]
	local f, fd = Vector3.new(sg.d.X, 0, sg.d.Z), Vector3.new(dir.X, 0, dir.Z)
	if f.Magnitude < 1e-3 or fd.Magnitude < 1e-3 then
		return nil
	end
	local c = fd.Unit:Dot(f.Unit)
	if math.abs(c) < 0.25 then
		return nil
	end
	return { side = side, tau = if c > 0 then 1 else -1, s = pr.s, edge = edge }
end

-- The stretch of road beside a ramp's junction where its lanes run alongside the road. w measures from the far end
-- of it (where an exit's first lane starts to open, or an entrance's last lane has merged) to the junction at w = Lr:
-- the lanes open one after another, outermost last, each over a taper of length Lt and then running Lp alongside
-- (an entrance is the mirror image), out from `from` (the line they're measured from, see Plan2.rampLanes; default the
-- road's edge line), which lies `shift` further out than the road's edge line would without a bike lane there: over
-- the first lane's taper the lanes' side by the road moves out that far (inner(w)), from where a road without one has
-- it. open(w) = how wide they are there together, outer(w) = width added beyond the road edge (as much, and the
-- shift, less `trim`: the room the road's parking lane takes there, which the lanes open over first, the ramp having
-- none); sAt / wAt convert to and from centerline distance.
local function rampRegion(ctx: any, att: any, lanes: number, laneW: number, taper: number, laneLength: number, isExit: boolean, from: number?, shift: number?, trim: number?): any
	local Lt, Lp = math.max(taper, 1), math.max(laneLength, 0)
	local Lr = lanes * (Lt + Lp)
	local dirR = if isExit then -att.tau else att.tau
	local room = if ctx.pd.closed then ctx.hp.total * 0.45 elseif dirR > 0 then ctx.hp.total - att.s else att.s
	if room < Lr then
		-- squeeze the lanes into the road there is, but not to under half: that would look like a step, not a taper
		local k = room / Lr
		if k < 0.5 or (Lt + Lp) * k < laneW then
			error(
				if isExit
					then "Not enough road before the exit for its lanes to open: start the ramp further along the road, or shorten the taper and lane length."
					else "Not enough road after the entrance for its lanes to merge: end the ramp further back along the road, or shorten the taper and lane length.",
				0
			)
		end
		Lt, Lp, Lr = Lt * k, Lp * k, room
	end
	local rg = {
		ctx = ctx, side = att.side, tau = att.tau, s = att.s, lanes = lanes, laneW = laneW,
		Lt = Lt, Lp = Lp, Lr = Lr, dirR = dirR, isExit = isExit, breaks = {}, shift = shift or 0,
		from = from or edgeLineAt(ctx.layout, att.side),
	}
	function rg.sAt(w)
		return att.s + dirR * (Lr - w)
	end
	function rg.wAt(s)
		return Lr - (s - att.s) * dirR
	end
	function rg.open(w)
		local o = 0
		for k = 1, lanes do
			o += math.clamp((w - (k - 1) * (Lt + Lp)) / Lt, 0, 1)
		end
		return o * laneW
	end
	-- (how far through the first lane's taper w is)
	local function first(w: number): number
		return math.clamp(w / Lt, 0, 1)
	end
	function rg.inner(w)
		return rg.from - rg.shift * (1 - first(w))
	end
	local cut = math.max(trim or 0, 0)
	local function added(w: number): number
		return rg.open(w) + rg.shift * first(w) - cut
	end
	function rg.outer(w)
		if cut > 0 then
			return math.max(added(w), 0)
		end
		return rg.open(w) + rg.shift * first(w)
	end
	for k = 1, lanes do
		table.insert(rg.breaks, (k - 1) * (Lt + Lp))
		table.insert(rg.breaks, (k - 1) * (Lt + Lp) + Lt)
	end
	table.insert(rg.breaks, Lr)
	-- (and where the pavement starts to widen past the parking: added(w) is straight between the breaks, rising)
	if cut > 0 then
		local n = #rg.breaks
		for k = 1, n - 1 do
			local a, b = rg.breaks[k], rg.breaks[k + 1]
			local fa, fb = added(a), added(b)
			if b > a and fa < 0 and fb > 0 then
				table.insert(rg.breaks, a + (b - a) * -fa / (fb - fa))
				break
			end
		end
	end
	return rg
end

-- Polyline beside the road over region positions w0..w1, offAt(w) studs from the centerline on the ramp's side, on
-- the road's surface and the pavement beside it (at a joint on the higher piece, lift = how far above the lower), in
-- the ramp's travel order. width (optional): for a strip that wide, resting on the highest point under it.
local function regionLine(rg: any, w0: number, w1: number, offAt: any, width: number?): (any, any)
	local ctx, hp = rg.ctx, rg.ctx.hp
	local pd, segs = ctx.pd, ctx.pd.segs
	local count, n = #segs, #pd.path
	local ws = { w0, w1 }
	for _, b in rg.breaks do
		if b > w0 and b < w1 then
			table.insert(ws, b)
		end
	end
	local sA, sB = rg.sAt(w0), rg.sAt(w1)
	local lo, hi = math.min(sA, sB), math.max(sA, sB)
	for v = if pd.closed then 1 else 2, if pd.closed then n else n - 1 do
		for shift = if pd.closed then -1 else 0, if pd.closed then 1 else 0 do
			local s = hp.cum[v] + shift * hp.total
			if s > lo and s < hi then
				table.insert(ws, rg.wAt(s))
			end
		end
	end
	table.sort(ws)
	-- Where a run crosses a fold between the triangles of a piece laid as triangles (along its middle, or along
	-- either edge when it is wide), it gets a point there as well, so it bends with the surface instead of cutting
	-- under a ridge or floating over a valley.
	local folded = {}
	for k = 1, #ws - 1 do
		local wa, wb = ws[k], ws[k + 1]
		if wb - wa > 1e-3 then
			local _, sg = hp.point(rg.sAt((wa + wb) / 2))
			if sg.folds then
				local pa, sa = hp.point(rg.sAt(wa))
				local pb, sb = hp.point(rg.sAt(wb))
				for _, d in (if width then { 0, -width / 2, width / 2 } else { 0 }) do
					local qa = pa + sa.r * (rg.side * offAt(wa) + d)
					local qb = pb + sb.r * (rg.side * offAt(wb) + d)
					local rx, rz = qb.X - qa.X, qb.Z - qa.Z
					for _, fold in sg.folds do
						local fp, fq = fold[1], fold[2]
						local sx, sz = fq.X - fp.X, fq.Z - fp.Z
						local den = rx * sz - rz * sx
						if math.abs(den) > 1e-9 then
							local t = ((fp.X - qa.X) * sz - (fp.Z - qa.Z) * sx) / den
							local u = ((fp.X - qa.X) * rz - (fp.Z - qa.Z) * rx) / den
							if t > 0.01 and t < 0.99 and u >= 0 and u <= 1 then
								table.insert(folded, wa + (wb - wa) * t)
							end
						end
					end
				end
			end
		end
	end
	for _, w in folded do
		table.insert(ws, w)
	end
	table.sort(ws)
	local pts, lifts = {}, {}
	local last
	-- a point at lateral offset lat on the cross-section for w (at a road vertex, its miter line), on the pavement there,
	-- and how far it reaches down to the lower of two pieces overlapping there
	local function sample(w, lat)
		local p, sg, i, t = hp.point(rg.sAt(w))
		local atStart = t < 1e-4 and (pd.closed or i > 1)
		local atEnd = sg.len - t < 1e-4 and (pd.closed or i < count)
		if atStart or atEnd then
			-- a road vertex: on the miter line, like the road's own lines
			local prev = if atStart then segs[if i > 1 then i - 1 else count] else sg
			local nxt = if atStart then sg else segs[i % count + 1]
			local m = prev.r + nxt.r
			m = if m.Magnitude > 1e-3 then m.Unit else nxt.r
			local q = p + m * (lat / math.max(m:Dot(nxt.r), 0.25))
			local tri = if nxt.quad then nxt elseif prev.quad then prev else nil
			if tri then
				-- along the cross-section of the piece laid as triangles there, as the road and pavement beside it are
				local c0, c1 = if tri == nxt then tri.quad[1] else tri.quad[4], if tri == nxt then tri.quad[2] else tri.quad[3]
				local span = Vector3.new(c1.X - c0.X, 0, c1.Z - c0.Z)
				local k = Vector3.new(q.X - c0.X, 0, q.Z - c0.Z):Dot(span) / span:Dot(span)
				return Vector3.new(q.X, c0.Y + (c1.Y - c0.Y) * k, q.Z), 0
			end
			local y1, y2 = heightOn(prev.a, prev.u, q), heightOn(nxt.a, nxt.u, q)
			return Vector3.new(q.X, math.max(y1, y2), q.Z), math.abs(y1 - y2)
		elseif sg.quad then
			-- on the triangles over the road, level with its edge beyond it (as the pavement there is)
			local q = p + sg.r * lat
			local y = if math.abs(lat) < ctx.W / 2 then pieceHeight(sg, q) else edgePoint(sg, t, rg.side, ctx.W / 2).Y
			return Vector3.new(q.X, y, q.Z), 0
		end
		return p + sg.r * lat, 0
	end
	for _, w in ws do
		if not last or w - last > 1e-4 then
			last = w
			local lat = rg.side * offAt(w)
			local pt, lift = sample(w, lat)
			if width then
				-- a wide strip lies level across: on the highest point under it, reaching down to the lowest
				local top, bottom = pt.Y, pt.Y - lift
				for _, d in { -width / 2, width / 2 } do
					local q, l = sample(w, lat + d)
					top, bottom = math.max(top, q.Y), math.min(bottom, q.Y - l)
				end
				pt, lift = Vector3.new(pt.X, top, pt.Z), top - bottom
			end
			table.insert(pts, pt)
			table.insert(lifts, lift)
		end
	end
	if not rg.isExit then
		-- an entrance travels from the junction outward
		for k = 1, #pts // 2 do
			local j = #pts - k + 1
			pts[k], pts[j] = pts[j], pts[k]
			lifts[k], lifts[j] = lifts[j], lifts[k]
		end
	end
	return pts, lifts
end

-- The ramp's pavement beside the road: per road segment a strip from the road edge out to the region's outer edge
-- (mitered like template strips, on the road piece's plane), plus a flat wedge where a lane tapers; beside a piece
-- laid as triangles, triangles from its edge. Each sits level with the road piece beside it (whose height takes
-- turns where boxes overlap at a bend on the flat, as these strips do too), so the road's edge shows no step; the
-- ramp's own road starts square at the junction, flush with them. top and thick (optional): the pieces' top this far
-- above the pavement's (0) and their thickness (the road's Thickness): the same layout further down, as a platform.
local function emitRegionSurface(parent, rg: any, flatBase, wedgeBase, top: number?, thick: number?)
	local ctx, hp = rg.ctx, rg.ctx.hp
	local pd, segs = ctx.pd, ctx.pd.segs
	local count = #segs
	local drop: number, T: number = top or 0, thick or ctx.T
	local name: string = flatBase.Name
	local halfW, side = ctx.W / 2, rg.side
	local sA, sB = rg.sAt(0), rg.sAt(rg.Lr)
	local lo, hi = math.min(sA, sB), math.max(sA, sB)
	local made = 0
	local function miter(v, x0, x1, flat)
		local phi = pd.turn[v] or 0
		if math.abs(phi) < 1e-3 then
			-- straight on in plan: at a dip, on past the joint so the undersides meet, as the road's own pieces (from
			-- the pavement's top, so a platform's meet too)
			return dipReach(segs[if v > 1 then v - 1 else count], segs[v], T - drop)
		end
		local t = math.clamp(math.tan(phi / 2), -1, 1)
		return math.max(x0 * t, x1 * t) / flat
	end
	local function place(base, size, cf)
		local p = base:Clone()
		p.Size = size
		p.CFrame = cf
		p.Parent = parent
		made += 1
	end
	local pieces = {}
	eachSegment(hp, lo, hi, function(i, ta, tb, s0)
		table.insert(pieces, { i, ta, tb, s0 })
	end)
	local raises = table.create(#pieces, 0)
	for k, pc in pieces do
		raises[k] = segs[pc[1]].raise or 0
	end
	for k, pc in pieces do
		local i, ta, tb, s0 = pc[1], pc[2], pc[3], pc[4]
		local sg = segs[i]
		local ts = { ta, tb }
		for _, b in rg.breaks do
			local t = rg.sAt(b) - s0
			if t > ta + 1e-4 and t < tb - 1e-4 then
				table.insert(ts, t)
			end
		end
		table.sort(ts)
		local raise = raises[k]
		local startV, endV = i, if pd.closed then i % count + 1 else i + 1
		local interiorStart, interiorEnd = pd.closed or i > 1, pd.closed or i < count
		-- beside a box, the flat strip from the road's edge runs on as one part across the breaks between lanes'
		-- tapers wherever it keeps its width (a lane opening beside one already open), a wedge for each taper
		local pend: any = nil
		local function flush()
			if not pend then
				return
			end
			local x0, x1 = side * halfW, side * (halfW + pend.w)
			x0, x1 = math.min(x0, x1), math.max(x0, x1)
			local atJunction1 = math.abs(s0 + pend.tq - rg.s) < 1e-4
			local e0 = if pend.tp < 1e-4 and interiorStart and not pend.atJunction0 then miter(startV, x0, x1, sg.flat) else 0
			local e1 = if pend.tq > sg.len - 1e-4 and interiorEnd and not atJunction1 then miter(endV, x0, x1, sg.flat) else 0
			local len = pend.tq + e1 - pend.tp + e0
			local center = sg.a + sg.d * ((pend.tp - e0 + pend.tq + e1) / 2) + sg.r * ((x0 + x1) / 2) + sg.u * (raise + drop - T / 2)
			place(flatBase, Vector3.new(pend.w, T, len), CFrame.fromMatrix(center, sg.r, sg.u, -sg.d))
			pend = nil
		end
		for q = 1, #ts - 1 do
			local tp, tq = ts[q], ts[q + 1]
			local op, oq = rg.outer(rg.wAt(s0 + tp)), rg.outer(rg.wAt(s0 + tq))
			local o0, o1 = math.min(op, oq), math.max(op, oq)
			-- no miter at the junction itself: the ramp's road starts square there, flush with this strip
			local atJunction0 = math.abs(s0 + tp - rg.s) < 1e-4
			local atJunction1 = math.abs(s0 + tq - rg.s) < 1e-4
			if sg.quad then
				if math.max(op, oq) < 0.01 then
					-- (nothing added beyond the edge here yet: the ramp's lanes in the room the road's bike lane leaves)
					continue
				end
				-- beside a piece laid as triangles, triangles too: from the road's own edge outward, level along the
				-- road's cross-section at a joint (where the next piece's meet them) and square across elsewhere
				local function cut(t, o, section)
					if section then
						local c, other = sg.quad[section[1]], sg.quad[section[2]]
						local m = Vector3.new(c.X - other.X, 0, c.Z - other.Z)
						local span = m.Magnitude
						m /= span
						local dist = o / math.max(m:Dot(sg.r * side), 0.25)
						return c, Vector3.new(c.X + m.X * dist, c.Y + (c.Y - other.Y) * dist / span, c.Z + m.Z * dist)
					end
					local inner = edgePoint(sg, t, side, halfW)
					local out = sg.r * (side * o)
					return inner, Vector3.new(inner.X + out.X, inner.Y, inner.Z + out.Z)
				end
				local secStart = if tp < 1e-4 and interiorStart and not atJunction0
					then (if side > 0 then { 2, 1 } else { 1, 2 })
					else nil
				local secEnd = if tq > sg.len - 1e-4 and interiorEnd and not atJunction1
					then (if side > 0 then { 3, 4 } else { 4, 3 })
					else nil
				local up = Vector3.new(0, raise + drop, 0)
				local ip, xp = cut(tp, op, secStart)
				local iq, xq = cut(tq, oq, secEnd)
				ip, xp, iq, xq = ip + up, xp + up, iq + up, xq + up
				if op < 0.01 then
					made += emitTriangle(parent, wedgeBase, ip, xq, iq, T, name)
				elseif oq < 0.01 then
					made += emitTriangle(parent, wedgeBase, ip, xp, iq, T, name)
				elseif ip.Y + xq.Y <= xp.Y + iq.Y then
					made += emitTriangle(parent, wedgeBase, ip, xp, xq, T, name)
					made += emitTriangle(parent, wedgeBase, ip, xq, iq, T, name)
				else
					made += emitTriangle(parent, wedgeBase, ip, xp, iq, T, name)
					made += emitTriangle(parent, wedgeBase, xp, xq, iq, T, name)
				end
				continue
			end
			if pend and math.abs(pend.w - o0) > 1e-6 then
				flush()
			end
			if o0 > 0.01 then
				if pend then
					pend.tq = tq
				else
					pend = { tp = tp, tq = tq, w = o0, atJunction0 = atJunction0 }
				end
			end
			if o1 - o0 > 0.01 then
				local x0, x1 = side * (halfW + o0), side * (halfW + o1)
				x0, x1 = math.min(x0, x1), math.max(x0, x1)
				local e0 = if tp < 1e-4 and interiorStart and not atJunction0 then miter(startV, x0, x1, sg.flat) else 0
				local e1 = if tq > sg.len - 1e-4 and interiorEnd and not atJunction1 then miter(endV, x0, x1, sg.flat) else 0
				local len = tq + e1 - tp + e0
				local center = sg.a + sg.d * ((tp - e0 + tq + e1) / 2) + sg.r * ((x0 + x1) / 2) + sg.u * (raise + drop - T / 2)
				-- a WedgePart's triangle spans its Y (across, outward) and Z (along, toward the wide end)
				local across = sg.r * side
				local toWide = if oq > op then sg.d else -sg.d
				place(wedgeBase, Vector3.new(T, o1 - o0, len), CFrame.fromMatrix(center, across:Cross(toWide), across, toWide))
			end
		end
		flush()
	end
	return made
end

-- The ramp's centerline: its waypoints with each joined end moved onto its junction beside the road, leaving (or
-- arriving) exactly along the road so the ramp peels away tangentially; smoothed and fitted like any road.
-- adjust(samples, ctrl), if given, may change the spline samples before the fit (ctrl = the sample index of each
-- waypoint, the junctions included, in order).
local function rampPath(pts: any, startJ: any, endJ: any, halfW: number, adjust: any): any
	local n = #pts
	-- A virtual point past a junction q makes the spline's tangent there exactly t: the neighbouring point turned
	-- half a turn about t (centripetal Catmull-Rom then sees equal spans whose sum lies along t).
	local function beyond(q, t, neighbour, sign)
		local v = (neighbour - q) * sign
		local along = v:Dot(t)
		local mirrored = if along > 1e-3 then t * (2 * along) - v else t * v.Magnitude
		return q - mirrored * sign
	end
	local list = {}
	if startJ then
		table.insert(list, beyond(startJ.q, startJ.t, if endJ and n == 2 then endJ.q else pts[2], 1))
		table.insert(list, startJ.q)
	else
		table.insert(list, pts[1])
	end
	for i = 2, n - 1 do
		table.insert(list, pts[i])
	end
	local last = if endJ then endJ.q else pts[n]
	if endJ then
		table.insert(list, endJ.q)
		table.insert(list, beyond(endJ.q, endJ.t, if startJ and n == 2 then startJ.q else pts[n - 1], -1))
	else
		table.insert(list, last)
	end
	local samples, spanStart = sampleSpline(list, false)
	-- the spans out to the virtual points only shape the tangents
	local first = if startJ then spanStart[2] else 1
	local stop = if endJ then spanStart[#spanStart] else #samples
	local kept = table.move(samples, first, stop, 1, table.create(stop - first + 1))
	if startJ then
		kept[1] = startJ.q
	end
	if endJ then
		kept[#kept] = endJ.q
	end
	if adjust then
		-- where each waypoint (the junctions included) lies among the samples kept
		local ctrl = {}
		for k = if startJ then 2 else 1, if endJ then #list - 1 else #list do
			local idx = if k <= #spanStart then spanStart[k] else #samples
			if idx >= first and idx <= stop then
				table.insert(ctrl, idx - first + 1)
			end
		end
		adjust(kept, ctrl)
	end
	local bend, simple = fitOptions(halfW)
	local path = fitPath(kept, false, S.CurveTolerance, true, if smoothSlopes() then nil else halfW, S.SlopeTolerance,
		bend, simple)
	-- leave (and arrive at) a junction exactly along the road for a short way, so the ramp's square end lines up
	-- with the pavement beside the road, flush and without a sliver of gap or overlap
	if startJ then
		path[1] = startJ.q
		local lead = math.min(halfW, 0.4 * (path[2] - path[1]).Magnitude)
		table.insert(path, 2, startJ.q + startJ.t * lead)
	end
	if endJ then
		local m = #path
		path[m] = endJ.q
		local lead = math.min(halfW, 0.4 * (path[m] - path[m - 1]).Magnitude)
		table.insert(path, m, endJ.q - endJ.t * lead)
	end
	return path
end

-- Keeps a ramp level with the road it joins until its pavement has left the road's (the nose): while they overlap,
-- the ramp's shoulder must stay tucked under the road and its lines on top of it. From the nose it curves smoothly
-- (leaving at the road's grade) to the height of its next waypoint (or, with none in between, the other end's
-- nose), rather than catching up all at once with where its own curve had got to by then. samples = dense spline
-- points in travel order; ctrl = the sample index of each waypoint, in order.
local function levelWithRoads(samples: any, ends: any, rampW: number, ctrl: { number })
	local n = #samples
	local dist: { number } = table.create(n, 0)
	for k = 2, n do
		dist[k] = dist[k - 1] + (samples[k] - samples[k - 1]).Magnitude
	end
	-- the curve's own grade at each waypoint, before anything changes
	local function gradeAt(k: number): number
		local a, b = math.max(k - 1, 1), math.min(k + 1, n)
		local span = dist[b] - dist[a]
		return if span > 1e-6 then (samples[b].Y - samples[a].Y) / span else 0
	end
	local ownGrade = {}
	for _, k in ctrl do
		ownGrade[k] = gradeAt(k)
	end
	local noses = {}
	for _, e in ends do
		local ctx, att = e.ctx, e.att
		-- the ramp's side facing the road, in the ramp's own right-hand terms
		local towardRoad = -att.side * att.tau
		local function clearance(k)
			local a, b = samples[math.max(k - 1, 1)], samples[math.min(k + 1, n)]
			local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			if d.Magnitude < 1e-6 then
				return -math.huge
			end
			local r = Vector3.new(-d.Z, 0, d.X).Unit
			return att.side * ctx.hp.project(samples[k] + r * (towardRoad * rampW / 2)).lateral - ctx.W / 2
		end
		local first, step = if e.isExit then 1 else n, if e.isExit then 1 else -1
		local k, nose = first, nil
		while k + step >= 1 and k + step <= n do
			k += step
			if clearance(k) >= 0 then
				nose = k
				break
			end
		end
		nose = nose or k
		-- level with the road up to the nose
		local j = first
		while true do
			local p = samples[j]
			samples[j] = Vector3.new(p.X, edgeHeight(ctx, ctx.hp.project(p).s, att.side), p.Z)
			if j == nose then
				break
			end
			j += step
		end
		-- the road's grade there, in travel order
		local back = nose - step
		local span = math.abs(dist[nose] - dist[back])
		noses[e.isExit] = {
			k = nose,
			grade = if span > 1e-6 then (samples[nose].Y - samples[back].Y) / (dist[nose] - dist[back]) else 0,
		}
	end
	-- a smooth rise or fall between samples k0 and k1 (heights there kept), leaving k0 at grade m0 and reaching k1 at
	-- m1 (no kink either side), the grades scaled down where they're steep for the rise so it can't swing far past
	-- (Fritsch-Carlson)
	local function ease(k0: number, k1: number, m0: number, m1: number)
		local len = dist[k1] - dist[k0]
		if k1 - k0 < 2 or len < 1e-3 then
			return
		end
		local y0, y1 = samples[k0].Y, samples[k1].Y
		local slope = (y1 - y0) / len
		if math.abs(slope) > 1e-6 then
			local a, b = m0 / slope, m1 / slope
			if a * a + b * b > 9 then
				local tau = 3 / math.sqrt(a * a + b * b)
				m0, m1 = tau * m0, tau * m1
			end
		end
		for k = k0 + 1, k1 - 1 do
			local t = (dist[k] - dist[k0]) / len
			local t2, t3 = t * t, t * t * t
			local y = (2 * t3 - 3 * t2 + 1) * y0 + (t3 - 2 * t2 + t) * len * m0 + (-2 * t3 + 3 * t2) * y1 + (t3 - t2) * len * m1
			local p = samples[k]
			samples[k] = Vector3.new(p.X, y, p.Z)
		end
	end
	local startNose, endNose = noses[true], noses[false]
	local lo, hi = if startNose then startNose.k else 1, if endNose then endNose.k else n
	-- the waypoints strictly between the noses, with room to ease into
	local inner = {}
	for _, k in ctrl do
		if k > lo and k < hi and dist[k] - dist[lo] > 10 and dist[hi] - dist[k] > 10 then
			table.insert(inner, k)
		end
	end
	if startNose and endNose and #inner == 0 then
		ease(lo, hi, startNose.grade, endNose.grade)
	else
		if startNose then
			local k1 = inner[1] or n
			ease(lo, k1, startNose.grade, ownGrade[k1] or gradeAt(k1))
		end
		if endNose then
			local k0 = inner[#inner] or 1
			ease(k0, hi, ownGrade[k0] or gradeAt(k0), endNose.grade)
		end
	end
end

-- Line poly (lifts lift, map = original point indices) from where measure(point) first reaches limit, walking in
-- from its start (or its end if fromEnd), to the other end; nil if it never does.
local function trimFrom(poly, lift, map, fromEnd, measure, limit)
	local n = #poly
	local prevK, prevM
	for step = 1, n do
		local k = if fromEnd then n - step + 1 else step
		local m = measure(poly[k])
		if m >= limit then
			local pts, lifts, idx = {}, {}, {}
			local function add(p, l, i)
				table.insert(pts, p)
				table.insert(lifts, l)
				table.insert(idx, i)
			end
			local cut = if prevK then poly[prevK]:Lerp(poly[k], (limit - prevM) / (m - prevM)) else nil
			if fromEnd then
				for j = 1, k do
					add(poly[j], lift[j], map[j])
				end
				if cut then
					add(cut, math.max(lift[k], lift[prevK]), map[k])
				end
			else
				if cut then
					add(cut, math.max(lift[k], lift[prevK]), map[prevK])
				end
				for j = k, n do
					add(poly[j], lift[j], map[j])
				end
			end
			return pts, lifts, idx
		end
		prevK, prevM = k, m
	end
	return nil
end

-- Joins line parts { pts, lifts, map?, dip? } end to end (a point shared with the previous part is kept once).
-- Returns the points, lifts and a chordDip for walker combining the parts' own (map = their point indices).
local function joinParts(parts: any)
	local pts: { any }, lifts: { number }, ranges = {}, {}, {}
	for pi, part in parts do
		local localAt, first = {}, nil
		for k, p in part.pts do
			if k == 1 and #pts > 0 and (p - pts[#pts]).Magnitude < 0.05 then
				lifts[#lifts] = math.max(lifts[#lifts], part.lifts[1])
			else
				table.insert(pts, p)
				table.insert(lifts, part.lifts[k])
			end
			first = first or #pts
			localAt[#pts] = if part.map then part.map[k] else k
		end
		if first then
			ranges[pi] = { first, #pts, localAt }
		end
	end
	local function dip(a: any, b: any, k1: number, k2: number): number
		local worst = -math.huge
		for pi, part in parts do
			local r: any = ranges[pi]
			if part.dip and r and k2 >= r[1] and k1 <= r[2] then
				local i1, i2 = math.max(k1, r[1]), math.min(k2, r[2])
				worst = math.max(worst, part.dip(a, b, r[3][i1], r[3][i2]))
			end
		end
		return worst
	end
	return pts, lifts, dip
end

-- Continues a line along the ramp (poly from offsetPath on it, with lift and chordDip) at each joined end:
-- besideRoad(e) returns the polyline it continues as beside the road there ({ pts, lifts }), or { measure, limit,
-- onCut } when it must only start once it has left the road (measure(point) >= limit; onCut gets that point), or
-- nil. Returns the joined points, lifts and chordDip, or nil if nothing is left of it.
local function rampLine(plan: any, poly: any, lift: any, dip: any, besideRoad: any): (any, any, any)
	local map = table.create(#poly)
	for k = 1, #poly do
		map[k] = k
	end
	local keep = { pts = poly, lifts = lift, map = map, dip = dip }
	local parts = {}
	for which, e in plan.ends do
		local spec = besideRoad(e)
		if spec and spec.measure then
			if keep then
				local tp, tl, tm = trimFrom(keep.pts, keep.lifts, keep.map, not e.isExit, spec.measure, spec.limit)
				keep = if tp then { pts = tp, lifts = tl, map = tm, dip = dip } else nil
				if tp and spec.onCut then
					spec.onCut(if e.isExit then tp[1] else tp[#tp])
				end
			end
		elseif spec then
			parts[which] = spec
		end
	end
	if not keep then
		return nil
	end
	local list = {}
	if parts.start then
		table.insert(list, parts.start)
	end
	table.insert(list, keep)
	if parts.finish then
		table.insert(list, parts.finish)
	end
	return joinParts(list)
end

-- Line pts (lifts) along a road's (ctx's) side beside it, in either order, set out d studs further from the road square
-- to each of its runs (mitred at its joints; at its ends square to the road), as the outer side of a strip laid along
-- pts lies. At the end where it parts from the road's own line (centerline distance s0), the line moves to where the
-- road's line set out the same meets its first run's, as the outer corner of a mitred joint there does. Returns the
-- points, their lifts and that point's centerline distance (nil if it stayed).
function Plan2.setOut(ctx: any, side: number, pts: { any }, lifts: { number }, d: number, s0: number): ({ any }, { number }, number?)
	local n = #pts
	local function flat(v: any): any
		return Vector3.new(v.X, 0, v.Z)
	end
	-- (the road's own heading and the way away from it there)
	local function frame(p: any): (any, any)
		local _, sg = ctx.hp.point(ctx.hp.project(p).s)
		local r, f = flat(sg.r), flat(sg.d)
		return (if r.Magnitude > 1e-6 then r.Unit else Vector3.xAxis) * side, if f.Magnitude > 1e-6 then f.Unit else Vector3.zAxis
	end
	local runs: { any } = {}
	for k = 1, n - 1 do
		local dir = flat(pts[k + 1] - pts[k])
		if dir.Magnitude > 1e-4 then
			dir = dir.Unit
			local nrm = Vector3.new(-dir.Z, 0, dir.X)
			runs[k] = { dir = dir, n = if nrm:Dot((frame(pts[k]))) < 0 then -nrm else nrm }
		end
	end
	for k = 2, n - 1 do
		runs[k] = runs[k] or runs[k - 1]
	end
	for k = n - 2, 1, -1 do
		runs[k] = runs[k] or runs[k + 1]
	end
	local out, outLifts = table.create(n + 1), table.create(n + 1)
	for k = 1, n do
		local a, b = runs[k - 1], runs[k]
		local off: any
		if k == 1 or k == n or not (a and b) then
			off = (frame(pts[k])) * d
		else
			local m = a.n + b.n
			m = if m.Magnitude > 1e-6 then m.Unit else b.n
			off = m * (d / math.max(m:Dot(b.n), 0.25))
		end
		out[k], outLifts[k] = pts[k] + off, lifts[k]
	end
	local moved: number? = nil
	if n >= 2 then
		local atStart = math.abs(ctx.hp.project(pts[1]).s - s0) <= math.abs(ctx.hp.project(pts[n]).s - s0)
		local e, k2 = if atStart then 1 else n, if atStart then 2 else n - 1
		local run = runs[if atStart then 1 else n - 1]
		local away, ahead = frame(pts[e])
		local span = flat(pts[k2] - pts[e])
		if run and span.Magnitude > 0.02 and away:Dot(run.n) < 0.99999 then
			-- (ahead: along the road into the line; the meeting point lies back from the end, by d tan(half the turn))
			ahead = if ahead:Dot(span) < 0 then -ahead else ahead
			local A, B = flat(out[e]), flat(pts[e]) + run.n * d
			local dir = if run.dir:Dot(span) < 0 then -run.dir else run.dir
			local den = ahead.X * dir.Z - ahead.Z * dir.X
			if math.abs(den) > 1e-4 then
				local t = ((B.X - A.X) * dir.Z - (B.Z - A.Z) * dir.X) / den
				if math.abs(t) < math.max(d, 1) then
					local was = ctx.hp.project(out[e]).s
					out[e] = out[e] + ahead * t
					moved = ctx.hp.project(out[e]).s
					-- (on along the road's grade)
					out[e] += Vector3.new(0, edgeHeight(ctx, moved, side) - edgeHeight(ctx, was, side), 0)
				end
			end
		end
	end
	return out, outLifts, moved
end

return {
	joinWindow = joinWindow,
	rampSide = rampSide,
	meetRoad = meetRoad,
	rampRegion = rampRegion,
	regionLine = regionLine,
	emitRegionSurface = emitRegionSurface,
	rampPath = rampPath,
	levelWithRoads = levelWithRoads,
	rampLine = rampLine,
}
