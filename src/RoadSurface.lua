--[[
	RoadSurface: A Generated road's surface (roadSurface): mitred and levelled bends, and climbing bends laid as triangles.
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local CurveFit = require(script.Parent.CurveFit)
local OffsetPath = require(script.Parent.OffsetPath)

local S = Config.S
local smoothSlopes = CurveFit.smoothSlopes
local smoothBend = CurveFit.smoothBend
local fitOptions = CurveFit.fitOptions
local jointStep = CurveFit.jointStep
local heightOn = OffsetPath.heightOn
local makeFace = OffsetPath.makeFace
local Tuning = Config.Tuning

-- Whether a road's surface is made into meshes once built (its Road set to Generated Mesh, see GeneratedMeshes), with
-- its settings in force: only plain pieces are (not textured, nor meshes of their own), and only by a copy of the plugin
-- that can upload them (see Config.CLOUD_PLUGIN).
local function meshSurface(): boolean
	return S.Style == "Generated" and S.RoadAs == "Generated Mesh" and S.MarkingStyle ~= "Texture" and not S.RoadMesh
		and not Config.CLOUD_PLUGIN
end

-- How far two straight pieces T thick meeting at a dip (s2 climbing more steeply than s1, straight on in plan) run on
-- past their joint, each along its own slope, so their undersides meet there: with their ends square to their slopes
-- they would part below the joint, opening a notch right through the road (their tops cross inside each other).
local function dipReach(s1: any, s2: any, T: number): number
	if s2.d.Y <= s1.d.Y + 1e-6 then
		return 0
	end
	return T * math.tan(math.acos(math.clamp(s1.d:Dot(s2.d), -1, 1)) / 2)
end

-- Mitered joins: extending both pieces by halfW*tan(turn/2) makes their outer corners meet exactly (sets each
-- segment's e0/e1); a dip straight on in plan gets its dipReach instead. Turns sharper than the Miter Limit are
-- returned in roundAt (vertex -> signed turn) and, with Fill Sharp Corners on, get a corner cylinder.
local function miterJoins(pd: any, halfW: number): (any, any)
	local path, segs = pd.path, pd.segs
	local segCount = #segs
	local roundAt, corners = {}, {}
	local miterLimit = math.rad(S.MiterLimit)
	for v, phi in pd.turn do
		local theta = math.abs(phi)
		if theta >= 1e-3 then
			local s1, s2 = segs[if v > 1 then v - 1 else segCount], segs[v]
			if theta <= miterLimit then
				local e = halfW * math.tan(theta / 2)
				s1.e1, s2.e0 = e / s1.flat, e / s2.flat
			else
				roundAt[v] = phi
				if S.CornerFill then
					table.insert(corners, { pos = path[v], u = (s1.u + s2.u).Unit, r = s1.r, s1 = s1, s2 = s2, v = v })
				end
			end
		elseif (v > 1 or pd.closed) and v <= segCount then
			local s1, s2 = segs[if v > 1 then v - 1 else segCount], segs[v]
			local e = dipReach(s1, s2, S.Thickness)
			s1.e1, s2.e0 = e, e
		end
	end
	return roundAt, corners
end

-- Lays out a Generated road's surface. Where the road turns while it climbs, flat pieces would meet with a step
-- (see jointStep); with Smooth Slopes, the pieces on either side of such a joint are laid as triangles (wedges)
-- between cross-sections along the bisector of each turn, level across, so the surface runs on without a step,
-- in strips across the road where it twists enough for the triangles' shading to show (see Max Bend); so are a banked
-- road's (pd.bank, see Banking) wherever it leans, its cross-sections leaning as it does there. Other pieces
-- stay boxes, mitered into each other; where one meets a triangulated piece it is cut back to the inside of the
-- bend, and a wedge in its own plane fills out to the bisector. Boxes whose ends overlap on the flat (mitered
-- joints, sharp corners) alternate height by LEVEL_STEP (upward, or downward with levelSign -1) so they don't
-- flicker, a third or fourth height where a tight curve has one overlap a box before the last too; at an end joined to
-- another road's, downward from that end (see pd.joined). On an incline they do so only where their surfaces lie within
-- a Level Step of each other (further apart they cross at a slant), and no other pieces overlap. On a road made into
-- meshes they're laid level instead (see meshSurface), but near such an end. bias = studs every piece is raised by.
-- Sets on each segment: raise (studs its top sits above its chord), level (its height in LEVEL_STEPs, a box's), lift
-- (studs along u it would have stood higher, laid level for a mesh), and
-- either tri (triangles to emit, 3 points each) with faces (for height checks), folds (the plan diagonal each strip's
-- two triangles share) and quad (its
-- corners without raise: left and right at its start, right and left at its end), or fillers (right triangles to
-- emit, right angle first) with extraFaces. follow (optional, path vertex -> function(plan point) -> height): joints
-- whose cross-section lies on another surface instead (a ramp where it still overlaps the road it joins); the
-- pieces meeting there are laid as triangles. clip (optional, path vertex -> function(left, right) -> left, right):
-- joints whose cross-section is trimmed (a ramp's side still over the road it joins stops at that road's edge); the
-- pieces meeting there are laid as triangles too (or, too short for that, sit a level under).
-- Returns roundAt and the corner cylinders as miterJoins.
local function roadSurface(pd: any, halfW: number, bias: number?, levelSign: number?, follow: any?, clip: any?): (any, any)
	bias, levelSign = bias or 0, levelSign or 1
	local path: any, segs: any, closed: boolean, turn: any = pd.path, pd.segs, pd.closed, pd.turn
	local n: number, segCount: number = #path, #segs
	for _, sg in segs do
		sg.e0, sg.e1 = 0, 0
		sg.tri, sg.faces, sg.folds, sg.quad, sg.fillers, sg.extraFaces, sg.fans = nil, nil, nil, nil, nil, nil, nil
	end
	local roundAt: any, corners: any = miterJoins(pd, halfW)
	-- the pieces meeting at vertex v (before, after), or nil at the ends of an open road
	local function joint(v: number): (number?, number?)
		local before = if v > 1 then v - 1 elseif closed then segCount else nil
		if before and v <= segCount then
			return before, v
		end
		return nil, nil
	end
	local function turns(v)
		return math.abs(turn[v] or 0) >= 1e-3
	end

	local tri = table.create(segCount, false)
	-- (how the road leans at each vertex: see Banking)
	local bank: any = pd.bank or {}
	if pd.banked then
		for i = 1, segCount do
			if (bank[i] or 0) ~= 0 or (bank[i % n + 1] or 0) ~= 0 then
				tri[i] = true
			end
		end
	end
	-- whether a joint's cross-section lying on another surface (lie) would lie just where a level one does, needing no
	-- triangles (a junction or ramp on the flat)
	local function liesLevel(v: number, lie: any): boolean
		local a, b = joint(v)
		if not a then
			return false
		end
		local p = path[v]
		local m = segs[a].r + segs[b].r
		m = Vector3.new(m.X, 0, m.Z)
		m = if m.Magnitude > 1e-6 then m.Unit else segs[b].r
		local reach = halfW / math.max(m:Dot(segs[b].r), 0.25)
		for _, q in { p - m * reach, p, p + m * reach } do
			if math.abs(lie(q) - p.Y) > 1e-4 then
				return false
			end
		end
		return true
	end
	if smoothSlopes() then
		for v = 1, n do
			local a, b = joint(v)
			if a and not roundAt[v] and turns(v) and jointStep(segs[a].d, segs[b].d, halfW) > Tuning.SMOOTH_STEP then
				tri[a], tri[b] = true, true
			end
		end
		for v, lie in follow or {} do
			local a, b = joint(v)
			if a and not liesLevel(v, lie) then
				tri[a], tri[b] = true, true
			end
		end
	end
	-- an open road's end cut along another road's edge and lying on its surface (an intersection): pd.ends[v] =
	-- { along = plan direction of that edge, follow = function(plan point) -> height }; the end piece is triangles,
	-- unless that surface lies just where the piece's own plane runs (a level junction: then it stays a box, see below)
	local ends: any = if closed then {} else pd.ends or {}
	local squareEnds = {}
	for v, cut in ends do
		local i = if v == 1 then 1 else segCount
		local sg, p = segs[i], path[v]
		local m = if cut.along:Dot(sg.r) < 0 then -cut.along else cut.along
		local reach = halfW / math.max(m:Dot(sg.r), 0.25)
		local onPlane = cut.follow ~= nil
		for _, q in { p - m * reach, p, p + m * reach } do
			onPlane = onPlane and math.abs(cut.follow(q) - heightOn(sg.a, sg.u, q)) <= 1e-4
		end
		if onPlane then
			squareEnds[v] = true
		else
			tri[i] = true
		end
	end
	local clips: any = clip or {}
	local clipped = table.create(segCount, false)
	for v in clips do
		local a, b = joint(v)
		for _, i in (if a then { a, b } elseif v == 1 then { 1 } else { segCount }) do
			tri[i], clipped[i] = true, true
		end
	end

	-- The cross-section of piece i at vertex v (one of its ends) as plan points left and right of the centerline:
	-- square to the piece at the road's ends and sharp corners, square to the box across a joint that doesn't
	-- turn (its end), else along the bisector of the turn (or the edge an end is cut along); trimmed where clipped.
	local function untrimmed(v, i)
		local sg, p = segs[i], path[v]
		local a, b = joint(v)
		local cut = ends[v]
		if cut then
			local m = if cut.along:Dot(sg.r) < 0 then -cut.along else cut.along
			local reach = halfW / math.max(m:Dot(sg.r), 0.25)
			return p - m * reach, p + m * reach
		end
		if not a or roundAt[v] then
			return p - sg.r * halfW, p + sg.r * halfW
		end
		local other = if a == i then b else a
		if not tri[other] and not turns(v) then
			local r = segs[other].r
			return p - r * halfW, p + r * halfW
		end
		local m = segs[a].r + segs[b].r
		m = Vector3.new(m.X, 0, m.Z)
		if m.Magnitude < 1e-6 then
			return p - sg.r * halfW, p + sg.r * halfW
		end
		m = m.Unit
		local reach = halfW / math.max(m:Dot(segs[b].r), 0.25)
		return p - m * reach, p + m * reach
	end
	local function section(v, i)
		local l, r = untrimmed(v, i)
		local trim = clips[v]
		if trim then
			l, r = trim(l, r)
		end
		return l, r
	end
	-- a piece too short for its bends (the cross-sections at its ends would cross) stays a box
	local function fitsAsTriangles(i)
		local sg = segs[i]
		local f = Vector3.new(sg.d.X, 0, sg.d.Z)
		if f.Magnitude < 1e-3 then
			return false
		end
		f = f.Unit
		local ls, rs = section(i, i)
		local le, re = section(i % n + 1, i)
		return (le - ls):Dot(f) > 0.05 and (re - rs):Dot(f) > 0.05
	end
	local changed = true
	while changed do
		changed = false
		for i = 1, segCount do
			if tri[i] and not fitsAsTriangles(i) then
				tri[i], changed = false, true
			end
		end
	end

	-- heights: boxes only need to differ where their ends overlap on the flat
	local level = table.create(segCount, 0)
	local function sloped(sg)
		return math.abs(sg.d.Y) > Tuning.FLAT_GRADE * sg.flat
	end
	-- Boxes meeting at a bend are cut back to the inside corner, each with a wedge out to the bisector, so nothing
	-- overlaps and on the flat the road stays level (Level Flat Bends; with Smooth Climbing Bends, on a grade too, where
	-- the two wedges meet along the bisector with no more step than the boxes would). Textured or mesh pieces carry a
	-- look a plain wedge can't continue, so they overlap at the bisector instead and take turns in height, as do sharp
	-- corners, bends too tight for their pieces' length, and climbing bends of plain boxes.
	local levelBends = S.LevelBends and S.MarkingStyle ~= "Texture" and not S.RoadMesh
	local climbing = smoothSlopes()
	local function flatBend(v: number): boolean
		local a, b = joint(v)
		if not (levelBends and a and b and not roundAt[v] and turns(v) and not tri[a] and not tri[b]) then
			return false
		end
		local sa, sb = segs[a], segs[b]
		if (sloped(sa) or sloped(sb)) and not (climbing and jointStep(sa.d, sb.d, halfW) <= Tuning.SMOOTH_STEP) then
			return false
		end
		local e = halfW * math.tan(math.abs(turn[v]) / 2)
		return e <= 0.45 * math.min(sa.len * sa.flat, sb.len * sb.flat)
	end
	-- Likewise a sharp corner on the flat (past the Miter Limit, where a cylinder would fill the outside below the road):
	-- both boxes are cut back to the inside corner, a wedge each fills out to where the round would start, and a
	-- triangle bevels the outside (tangent to that round, so lines arcing round it stay on the road): 4 level parts for
	-- the 1. Only where the pieces lie level enough for their planes to meet across all that; not on a road with an open
	-- median (its lines arcing round the corner either side of the gap, the road there is the cylinder's rings, see
	-- buildGenerated).
	local openMedian = S.TwoWay and S.MedianType == "Open"
	local function flatCorner(v: number): boolean
		local a, b = joint(v)
		if openMedian or not (levelBends and S.CornerFill and a and b and roundAt[v] and not tri[a] and not tri[b]) then
			return false
		end
		local sa, sb = segs[a], segs[b]
		local theta = math.abs(turn[v])
		if theta > math.rad(170) then
			return false
		end
		local e = halfW * math.tan(theta / 2)
		local grades = math.abs(sa.d.Y) / sa.flat + math.abs(sb.d.Y) / sb.flat
		return grades * (e + 2 * halfW) <= 0.005 and e <= 0.45 * math.min(sa.len * sa.flat, sb.len * sb.flat)
	end
	local function plan(q: any): any
		return Vector3.new(q.X, 0, q.Z)
	end
	-- The part of convex polygon `poly` (plan points) inside convex polygon `clip` (either winding): nil where they
	-- overlap by less than a hair.
	local function common(poly: { any }, clip: { any }): { any }?
		local area = 0
		for k = 1, #clip do
			local p, q = clip[k], clip[k % #clip + 1]
			area += p.X * q.Z - q.X * p.Z
		end
		local sense = if area >= 0 then 1 else -1
		local out = poly
		for k = 1, #clip do
			local p, q = clip[k], clip[k % #clip + 1]
			local kept = {}
			for m = 1, #out do
				local s, t = out[m], out[m % #out + 1]
				local ss = sense * ((q.X - p.X) * (s.Z - p.Z) - (q.Z - p.Z) * (s.X - p.X))
				local st = sense * ((q.X - p.X) * (t.Z - p.Z) - (q.Z - p.Z) * (t.X - p.X))
				if ss >= 0 then
					table.insert(kept, s)
				end
				if (ss >= 0) ~= (st >= 0) then
					table.insert(kept, s + (t - s) * (ss / (ss - st)))
				end
			end
			out = kept
			if #out < 3 then
				return nil
			end
		end
		local left = 0
		for k = 1, #out do
			local p, q = out[k], out[k % #out + 1]
			left += p.X * q.Z - q.X * p.Z
		end
		return if math.abs(left) / 2 > 0.01 then out else nil
	end
	-- the most the planes of boxes i and j (without raise) lie apart over polygon poly
	local function apart(i: number, j: number, poly: { any }): number
		local most = 0
		for _, q in poly do
			most = math.max(most, math.abs(heightOn(segs[i].a, segs[i].u, q) - heightOn(segs[j].a, segs[j].u, q)))
		end
		return most
	end
	-- Whether the boxes meeting at vertex v overlap there, needing different heights: on the flat, always; on a grade,
	-- where their surfaces lie within a Level Step of each other over all their overlap, so that raising one clears it
	-- (further apart, they cross at a slant, raised or not).
	local overlapAt: { [number]: boolean } = {}
	local function overlaps(v)
		local got = overlapAt[v]
		if got ~= nil then
			return got
		end
		local a, b = joint(v)
		got = a ~= nil
			and not tri[a]
			and not tri[b]
			and (roundAt[v] ~= nil or turns(v))
			and not flatBend(v)
			and not flatCorner(v)
		if got and (sloped(segs[a]) or sloped(segs[b])) then
			-- (as mitred, before any cut back)
			local function rect(sg: any): { any }
				local p0, p1 = sg.a - sg.d * sg.e0, sg.b + sg.d * sg.e1
				return { plan(p0 - sg.r * halfW), plan(p0 + sg.r * halfW), plan(p1 + sg.r * halfW), plan(p1 - sg.r * halfW) }
			end
			local both = common(rect(segs[a]), rect(segs[b]))
			got = both ~= nil and apart(a, b, both) <= Tuning.LEVEL_STEP
		end
		overlapAt[v] = got
		return got
	end
	-- Where box i lies in plan, as it will be laid (its corners in order): where it overlaps the next piece, square across
	-- as far past the vertex as its mitre reaches; where it meets the next flush, out to the bisector (cut back to the
	-- inside corner, its wedge filling out to there: see below), or at a sharp corner laid level to the bevel.
	local foot: { [number]: any } = {}
	local function footprint(i: number): any
		local got = foot[i]
		if got then
			return got
		end
		local sg = segs[i]
		local f = Vector3.new(sg.d.X, 0, sg.d.Z)
		f = if f.Magnitude > 1e-6 then f.Unit else Vector3.xAxis
		local function flat(q: any): any
			return Vector3.new(q.X, 0, q.Z)
		end
		-- its cross-section at vertex v (dir: 1 its start, -1 its end), the -r side first
		local function across(v: number, dir: number): (any, any)
			if flatCorner(v) then
				local phi, p = turn[v], path[v]
				local outer = sg.r * (if phi > 0 then 1 else -1)
				local inside = flat(p + f * (dir * halfW * math.tan(math.abs(phi) / 2)) - outer * halfW)
				local tip = flat(p + outer * halfW - f * (dir * halfW * math.tan(math.abs(phi) / 4)))
				if phi > 0 then
					return inside, tip
				end
				return tip, inside
			elseif overlaps(v) then
				local p = if dir < 0 then sg.b + sg.d * sg.e1 else sg.a - sg.d * sg.e0
				return flat(p - sg.r * halfW), flat(p + sg.r * halfW)
			end
			local l, r = untrimmed(v, i)
			return flat(l), flat(r)
		end
		local sl, sr = across(i, 1)
		local el, er = across(i % n + 1, -1)
		got = { sl, sr, er, el }
		foot[i] = got
		return got
	end
	-- whether boxes i and j overlap in plan (round a curve tighter than about one and a half road widths, mitred corners
	-- reach past the pieces between on the inside), needing different heights (on a grade, as overlaps)
	local function crossing(i: number, j: number): boolean
		local A, B = footprint(i), footprint(j)
		if sloped(segs[i]) or sloped(segs[j]) then
			local both = common(A, B)
			return both ~= nil and apart(i, j, both) <= Tuning.LEVEL_STEP
		end
		for _, poly in { A, B } do
			for k = 1, 4 do
				local edge = poly[k % 4 + 1] - poly[k]
				local axis = Vector3.new(-edge.Z, 0, edge.X)
				if axis.Magnitude > 1e-6 then
					axis = axis.Unit
					local a0, a1, b0, b1 = math.huge, -math.huge, math.huge, -math.huge
					for _, q in A do
						a0, a1 = math.min(a0, q:Dot(axis)), math.max(a1, q:Dot(axis))
					end
					for _, q in B do
						b0, b1 = math.min(b0, q:Dot(axis)), math.max(b1, q:Dot(axis))
					end
					if math.min(a1, b1) - math.max(a0, b0) < 0.01 then
						return false
					end
				end
			end
		end
		return true
	end
	-- Heights (in LEVEL_STEPs) laid from piece `first` (at `base`) on along `step` (1 or -1) into into[], each `sign` (1:
	-- up, -1: down) from it: a box overlapping the one before it at a bend takes the other height (1 or 0 away from the
	-- base), and with it the boxes on from it meeting flush (they stay level); where one of those also overlaps a box
	-- before that (round a tight curve, mitred corners reach past the pieces between) another (2, 3). So every box
	-- overlapping the first lies to `sign` of it. A piece laid as triangles starts afresh (at 0 away from the base).
	local function lay(into: { number }, first: number, step: number, sign: number, base: number)
		local mag = { [first] = 0 }
		into[first] = base
		local i = first + step
		while i >= 1 and i <= segCount do
			local p = i - step
			local v = if step > 0 then i else p
			if tri[i] or tri[p] then
				mag[i] = 0
			elseif not overlaps(v) then
				mag[i] = mag[p]
			else
				local run = { i }
				while true do
					local last = run[#run]
					local nxt = last + step
					if nxt < 1 or nxt > segCount or tri[nxt] or overlaps(if step > 0 then nxt else last) then
						break
					end
					table.insert(run, nxt)
				end
				-- (how many pieces apart each height lies on one before overlapping one of those: the one before it, then
				-- those up to 8 back that cross)
				local near: { [number]: number } = { [mag[p]] = 1 }
				for k, r in run do
					for back = if k == 1 then 2 else 1, 8 do
						local q = i - step * back
						if mag[q] == nil or tri[q] then
							break
						end
						local apart = back + k - 1
						if (near[mag[q]] == nil or apart < near[mag[q]]) and crossing(q, r) then
							near[mag[q]] = apart
						end
					end
				end
				local pick = -1
				for _, candidate in if mag[p] <= 1 then { 1 - mag[p], 2, 3, 0, 1 } else { 0, 1, 2, 3 } do
					if near[candidate] == nil then
						pick = candidate
						break
					end
				end
				if pick < 0 then
					-- (every height taken, round a curve about as tight as the road is wide: the one lying farthest back,
					-- on the piece it overlaps least)
					pick = 0
					for candidate = 1, 3 do
						if (near[candidate] or 0) > (near[pick] or 0) then
							pick = candidate
						end
					end
				end
				mag[i] = pick
			end
			into[i] = base + sign * mag[i]
			i += step
		end
	end
	-- An end meeting another road's (pd.joined) is laid from there, down: its piece stays at the road's height, so it
	-- meets the other road's flush, and the next ones, overlapping it at a bend, reach over it (past the end where it is
	-- short) below it, and so below the other road too. A stretch of a road cut by junctions (joined.levels, see
	-- buildJoined) is laid from its joined end, that piece at the height the road laid out whole gives it (the other road
	-- was matched to that).
	local joined = if closed then nil else pd.joined
	local wanted = joined and joined.levels
	if wanted and joined.finish and not joined.start then
		lay(level, segCount, -1, -1, wanted.finish or 0)
	elseif wanted and joined.start then
		lay(level, 1, 1, -1, wanted.start or 0)
	elseif joined and joined.finish and not joined.start then
		lay(level, segCount, -1, -1, 0)
	else
		lay(level, 1, 1, if joined and joined.start then -1 else 1, 0)
		if joined and joined.start and joined.finish and segCount >= 2 then
			-- both: the finish's pieces as laid from there, the two ways meeting at a piece near the middle laid to suit
			-- both sides (another height where they disagree); failing that, as laid from the start, with the finish's piece
			-- raised over any it overlaps
			local back = table.create(segCount, 0)
			lay(back, segCount, -1, -1, 0)
			-- the boxes on from piece i along step, meeting at overlapping bends (up to 4)
			local function run(i: number, step: number): { number }
				local out = {}
				local q = i
				for _ = 1, 4 do
					local nxt = q + step
					if nxt < 1 or nxt > segCount or tri[nxt] or not overlaps(if step > 0 then nxt else q) then
						break
					end
					q = nxt
					table.insert(out, q)
				end
				return out
			end
			-- piece m's height with pieces 1..m - 1 as laid from the start and m + 1.. from the finish, or nil if none suits
			local function seam(m: number): number?
				if tri[m] then
					return 0
				end
				local avoid: { [number]: boolean } = {}
				local need: number? = nil
				local clash = false
				for _, side in { { m - 1, level, -1 }, { m + 1, back, 1 } } do
					local nb: number, from: { number }, step: number = side[1], side[2], side[3]
					if not tri[nb] then
						if not overlaps(if step > 0 then nb else m) then
							-- (flush: the same height)
							clash = clash or (need ~= nil and need ~= from[nb])
							need = from[nb]
						else
							avoid[from[nb]] = true
							for _, q in run(nb, step) do
								if crossing(m, q) then
									avoid[from[q]] = true
								end
							end
						end
					end
				end
				-- (pieces either side of it that overlap each other must differ already)
				if not tri[m - 1] and not tri[m + 1] and overlaps(m) and overlaps(m + 1) then
					local left, right = run(m - 1, -1), run(m + 1, 1)
					table.insert(left, 1, m - 1)
					table.insert(right, 1, m + 1)
					for _, a in left do
						for _, b in right do
							if b - a <= 4 and crossing(a, b) and level[a] == back[b] then
								clash = true
							end
						end
					end
				end
				if clash then
					return nil
				elseif need ~= nil then
					return if avoid[need] then nil else need
				end
				for _, mag in { 0, 1, 2, 3 } do
					if not avoid[-mag] then
						return -mag
					end
				end
				return nil
			end
			local found = false
			if segCount >= 3 then
				local mid = math.clamp(segCount // 2, 2, segCount - 1)
				for d = 0, segCount do
					for _, m in { mid + d, mid - d } do
						if not found and m >= 2 and m <= segCount - 1 then
							local height = seam(m)
							if height ~= nil then
								found = true
								level[m] = height
								for i = m + 1, segCount do
									level[i] = back[i]
								end
							end
						end
					end
					if found then
						break
					end
				end
			end
			if not found and not tri[segCount] then
				local top = nil
				local others = run(segCount, -1)
				for k, q in others do
					if k == 1 or crossing(q, segCount) then
						top = math.max(top or -math.huge, level[q])
					end
				end
				if top and level[segCount] <= top then
					level[segCount] = top + 1
				end
			end
		end
	end
	if closed and segCount > 2 then
		-- Round a loop the last pieces meet the first again (an odd number of overlapping joints, or a tight curve's
		-- pieces crossing those past the first): where they clash, the few either side of where it closes are laid
		-- again, the way clashing least, then changing least. Where every height is taken (a curve tighter still), the
		-- clash goes two pieces apart, under a higher one between hiding where they overlap, not next to each other.
		local function wrap(i: number): number
			return (i - 1) % segCount + 1
		end
		-- the pieces piece i must lie apart from (false: overlapping it, as lay keeps them) or level with (true: meeting
		-- it flush), as { piece, flush, way round (1 on, -1 back), how many pieces apart }: each the shorter way round
		local function ties(i: number): { any }
			local out = {}
			if tri[i] then
				return out
			end
			for _, step in { 1, -1 } do
				local q = i
				for k = 1, math.min(8, if step > 0 then segCount // 2 else (segCount - 1) // 2) do
					local nxt = wrap(q + step)
					if tri[nxt] then
						break
					end
					if k == 1 then
						table.insert(out, { nxt, not overlaps(if step > 0 then nxt else q), step, 1 })
					elseif crossing(nxt, i) then
						table.insert(out, { nxt, false, step, k })
					end
					q = nxt
				end
			end
			return out
		end
		local order: { number } = {}
		for _, i in (if segCount <= 6 then { 1, 2, 3, 4, 5, 6 } else { segCount - 2, segCount - 1, segCount, 1, 2, 3 }) do
			if i <= segCount and not tri[i] then
				table.insert(order, i)
			end
		end
		local tied, at = {}, {}
		for k, i in order do
			tied[k], at[i] = ties(i), k
		end
		local trial = table.clone(level)
		-- what piece i and tie t clashing at height h costs: next to each other, the most; further apart less, and least
		-- where every piece between lies higher
		local function clash(i: number, t: any, h: number): number
			local apart = t[4]
			if apart <= 1 then
				return 1000
			end
			for k = 1, apart - 1 do
				if levelSign * trial[wrap(i + t[3] * k)] <= levelSign * h then
					return 1000 / apart
				end
			end
			return 20
		end
		-- what the heights in trial of the first upTo pieces laid again cost: their clashes and differences with the
		-- pieces they're tied to before them in order or not laid again, and each one changed. Not exact (each clash
		-- apart taken as hidden): at least that.
		local function cost(upTo: number, exact: boolean): number
			local sum = 0
			for k = 1, upTo do
				local i = order[k]
				if trial[i] ~= level[i] then
					sum += 1
				end
				for _, t in tied[k] do
					local j = t[1]
					if at[j] == nil or at[j] < k then
						if t[2] then
							sum += 10 * math.abs(trial[i] - trial[j])
						elseif trial[i] == trial[j] then
							sum += if exact then clash(i, t, trial[i]) elseif t[4] <= 1 then 1000 else 20
						end
					end
				end
			end
			return sum
		end
		local best = cost(#order, true)
		if best > 0 then
			local bestSet = nil
			local function search(k: number)
				if cost(k - 1, false) >= best then
					return
				end
				if k > #order then
					local exact = cost(#order, true)
					if exact < best then
						best, bestSet = exact, table.clone(trial)
					end
					return
				end
				local i = order[k]
				for h = 0, 3 do
					trial[i] = h
					search(k + 1)
				end
				trial[i] = level[i]
			end
			search(1)
			if bestSet then
				for _, i in order do
					level[i] = bestSet[i]
				end
			end
		end
	end
	-- On a road made into meshes (see meshSurface), boxes overlapping at bends needn't take turns in height: faces lying
	-- in one plane in one mesh don't flicker against each other. So they're laid level, the surface running on with no
	-- step (and what lies along it with it), except on a ramp (laid under the road it joins) and within a road width and
	-- a little of an end joined to another road's end to end (that one's pieces, in a mesh of their own, overlap these
	-- there, laid to suit them: see pd.joined). lifted[i]: how far piece i would have stood (in LEVEL_STEPs), for its
	-- parts should they be left as parts after all; held[i]: piece i keeps its height.
	local levelled = levelSign > 0 and not (clip and next(clip)) and meshSurface()
	local lifted, held = table.create(segCount, 0), table.create(segCount, false)
	if levelled then
		local near = 2 * halfW + 8
		local fromStart, fromFinish = joined ~= nil and joined.start, joined ~= nil and joined.finish
		local total = 0
		for _, sg in segs do
			total += sg.len
		end
		local s = 0
		for i, sg in segs do
			local s0, s1 = s, s + sg.len
			s = s1
			held[i] = (fromStart and s0 < near) or (fromFinish and total - s1 < near)
			if not held[i] and not tri[i] and level[i] ~= 0 then
				lifted[i], level[i] = level[i], 0
			end
		end
	end
	for i, sg in segs do
		sg.level = if tri[i] then nil else level[i]
		-- a trimmed piece too short for triangles stays a box, a level under the road it overlaps
		local under = if clipped[i] and not tri[i] then Tuning.LEVEL_STEP else 0
		sg.raise = bias + levelSign * (if tri[i] then 0 else level[i]) * Tuning.LEVEL_STEP - under
		-- (how far it stands above the road's own height: what lies along it sits that much higher, see offsetPath)
		sg.above = math.max(sg.raise - bias, 0)
		-- (how much higher it would have stood, along sg.u: see above)
		sg.lift = levelSign * lifted[i] * Tuning.LEVEL_STEP
	end

	local function onPlane(sg, q, raise)
		return Vector3.new(q.X, heightOn(sg.a + sg.u * raise, sg.u, q), q.Z)
	end
	-- a box meeting a triangulated piece at a bend (or another box on the flat): cut back to the inside corner, wedge
	-- out to the bisector (at a sharp corner, to the bevel)
	for v = 1, n do
		local a, b = joint(v)
		local bothBoxes = flatBend(v)
		local corner = flatCorner(v)
		if a and (corner or (not roundAt[v] and turns(v) and (tri[a] ~= tri[b] or bothBoxes))) then
			local phi = turn[v]
			local e = halfW * math.tan(math.abs(phi) / 2)
			-- how far past the vertex a sharp corner's wedges reach along the outside: to the bevel's ends
			local bevel = halfW * math.tan(math.abs(phi) / 4)
			local tips, inside = {}, nil
			for _, boxIdx in (if bothBoxes or corner then { a, b } elseif tri[a] then { b } else { a }) do
				local box = segs[boxIdx]
				local f = Vector3.new(box.d.X, 0, box.d.Z).Unit
				local outer = box.r * (if phi > 0 then 1 else -1)
				-- -1: the box ends at v, so it is cut back behind the vertex; 1: it starts there
				local dir = if boxIdx == a then -1 else 1
				if dir < 0 then
					box.e1 = -e / box.flat
				else
					box.e0 = -e / box.flat
				end
				local p = path[v]
				local cutCorner = p + f * (dir * e) + outer * halfW
				local insideCorner = p + f * (dir * e) - outer * halfW
				local tip = if corner then p + outer * halfW - f * (dir * bevel) else p - f * (dir * e) + outer * halfW
				tips[boxIdx], inside = tip, insideCorner
				box.fillers = box.fillers or {}
				table.insert(box.fillers, { cutCorner, insideCorner, tip })
			end
			if corner then
				segs[a].fans = { { inside, tips[a], tips[b] } }
			end
		end
	end
	-- a box ending on another road's edge where that lies just as the box does (a level junction, see endOnPlane): it
	-- stops at the edge, square to it, or where the edge crosses at a slant, back at the nearer corner with a wedge
	-- filling out to the edge
	for v in squareEnds do
		local i = if v == 1 then 1 else segCount
		local box = segs[i]
		if not tri[i] then
			local cut, p = ends[v], path[v]
			local f = Vector3.new(box.d.X, 0, box.d.Z).Unit
			local m = if cut.along:Dot(box.r) < 0 then -cut.along else cut.along
			local reach = halfW / math.max(m:Dot(box.r), 0.25)
			local l, r = p - m * reach, p + m * reach
			local tl, tr = (l - p):Dot(f), (r - p):Dot(f)
			local atStart = v == 1
			local keep = if atStart then math.max(tl, tr) else math.min(tl, tr)
			if atStart then
				box.e0 = -keep / box.flat
			else
				box.e1 = keep / box.flat
			end
			if math.abs(tl - tr) > 1e-3 then
				local farRight = if atStart then tr < tl else tr > tl
				local corner = p + f * keep + box.r * (if farRight then halfW else -halfW)
				box.fillers = box.fillers or {}
				table.insert(box.fillers, { corner, if farRight then l else r, if farRight then r else l })
			end
		end
	end
	-- a box meeting triangles at a dip straight on in plan: their ends can't run on past the joint as a box's do (see
	-- dipReach), so the box alone reaches on far enough to close the notch under it
	for v = 1, n do
		local a, b = joint(v)
		if a and b and not turns(v) and tri[a] ~= tri[b] and segs[b].d.Y > segs[a].d.Y + 1e-6 then
			local on = 1.1 * S.Thickness * math.sin(math.acos(math.clamp(segs[a].d:Dot(segs[b].d), -1, 1)))
			if tri[a] then
				segs[b].e0 = math.max(segs[b].e0, on)
			else
				segs[a].e1 = math.max(segs[a].e1, on)
			end
		end
	end
	for _, sg in segs do
		if sg.fillers then
			local emit, faces = {}, {}
			for _, t in sg.fillers do
				table.insert(emit, { onPlane(sg, t[1], sg.raise), onPlane(sg, t[2], sg.raise), onPlane(sg, t[3], sg.raise) })
				table.insert(faces, makeFace(sg, { t[1], t[2], t[3] }, sg.a, sg.u))
			end
			sg.fillers, sg.extraFaces = emit, faces
		end
		if sg.fans then
			local emit = {}
			sg.extraFaces = sg.extraFaces or {}
			for _, t in sg.fans do
				table.insert(emit, { onPlane(sg, t[1], sg.raise), onPlane(sg, t[2], sg.raise), onPlane(sg, t[3], sg.raise) })
				table.insert(sg.extraFaces, makeFace(sg, { t[1], t[2], t[3] }, sg.a, sg.u))
			end
			sg.fans = emit
		end
	end

	-- the corners of triangulated pieces: on the plane of a box across a joint, else level with the vertex (or on the
	-- surface the joint follows)
	local function sectionPoint(v, i, q, withRaise)
		local a, b = joint(v)
		local cut = ends[v]
		if cut and cut.follow then
			return Vector3.new(q.X, cut.follow(q) + (if withRaise then bias else 0), q.Z)
		end
		local lie = follow and follow[v]
		if lie and a and tri[a] and tri[b] then
			return Vector3.new(q.X, lie(q) + (if withRaise then bias else 0), q.Z)
		end
		if a and not roundAt[v] then
			local other = if a == i then b else a
			if not tri[other] then
				local box = segs[other]
				return onPlane(box, q, if withRaise then box.raise else 0)
			end
		end
		local k = bank[v] or 0
		if k ~= 0 then
			-- (leaning: as far up as q lies out to the right, square to the piece)
			k *= (q.X - path[v].X) * segs[i].r.X + (q.Z - path[v].Z) * segs[i].r.Z
		end
		return Vector3.new(q.X, path[v].Y + k + (if withRaise then bias else 0), q.Z)
	end
	-- the most a piece's triangles may fold (a simplified road allows more, see fitOptions)
	local bendLimit: number = fitOptions(halfW) or smoothBend()
	local function upNormal(a: any, b: any, c: any): any
		local nrm = (b - a):Cross(c - a)
		if nrm.Magnitude < 1e-9 then
			return nil
		end
		nrm = nrm.Unit
		return if nrm.Y < 0 then -nrm else nrm
	end
	-- Triangulated piece i between its cross-sections (plan points ls, rs at its start, le, re at its end), cut into
	-- strips across it at fractions startCuts / endCuts (from 0 on the left to 1 on the right) of its start / end:
	-- the corners of each strip, left and right at its start then right and left at its end.
	local function stripCornersOf(
		i: number,
		startCuts: { number },
		endCuts: { number },
		withRaise: boolean
	): { { any } }
		local v1, v2 = i, i % n + 1
		local ls: any, rs: any = section(v1, i)
		local le: any, re: any = section(v2, i)
		local out = {}
		for j = 1, #startCuts - 1 do
			out[j] = {
				sectionPoint(v1, i, ls:Lerp(rs, startCuts[j]), withRaise),
				sectionPoint(v1, i, ls:Lerp(rs, startCuts[j + 1]), withRaise),
				sectionPoint(v2, i, le:Lerp(re, endCuts[j + 1]), withRaise),
				sectionPoint(v2, i, le:Lerp(re, endCuts[j]), withRaise),
			}
		end
		return out
	end
	-- Where `strips` strips cut piece i's cross-sections: evenly, or (narrow) narrower towards the inside of a bend. A
	-- climbing bend's edges climb steeper the nearer they run to its centre (where the two cross-sections meet), so
	-- strips spaced evenly in 1 / distance from it share the twist out evenly between them. Strips leaning on edges
	-- nearer the inside meet the next piece at sharper angles where the bend tightens or eases though, so they're only
	-- for pieces that need them.
	local function cutsFor(i: number, strips: number, narrow: boolean): ({ number }, { number })
		local ls: any, rs: any = section(i, i)
		local le: any, re: any = section(i % n + 1, i)
		local d1x, d1z, d2x, d2z = rs.X - ls.X, rs.Z - ls.Z, re.X - le.X, re.Z - le.Z
		local cross = d1x * d2z - d1z * d2x
		-- the centre's place along each cross-section (as a fraction of it), if they meet
		local atStart, atEnd = math.huge, math.huge
		if narrow and math.abs(cross) > 1e-6 * math.sqrt((d1x * d1x + d1z * d1z) * (d2x * d2x + d2z * d2z)) then
			local wx, wz = le.X - ls.X, le.Z - ls.Z
			atStart, atEnd = (wx * d2z - wz * d2x) / cross, (wx * d1z - wz * d1x) / cross
		end
		local function cuts(centre: number): { number }
			local t = table.create(strips + 1, 0)
			for j = 1, strips - 1 do
				t[j + 1] = j / strips
			end
			t[strips + 1] = 1
			if centre > -0.05 and centre < 1.05 or math.abs(centre) > 1e6 then
				return t
			end
			local near, far = math.abs(centre), math.abs(centre - 1)
			for j = 1, strips - 1 do
				local d = 1 / (1 / near + (j / strips) * (1 / far - 1 / near))
				t[j + 1] = if centre < 0 then centre + d else centre - d
			end
			return t
		end
		return cuts(atStart), cuts(atEnd)
	end
	-- Each strip is two triangles, the one along its start (first) and the one along its end, split on one diagonal
	-- or the other. The diagonal alternates from strip to strip, so the triangles either side of a strip boundary
	-- share a level cross-section line as well as the boundary and lie in one plane; the piece's phase says which
	-- one its first strip takes.
	local SPLIT_A, SPLIT_B = { { 1, 2, 3 }, { 1, 3, 4 } }, { { 1, 2, 4 }, { 2, 3, 4 } }
	local function splitOf(phase: number, j: number): { { number } }
		return if (phase + j) % 2 == 1 then SPLIT_A else SPLIT_B
	end
	local function angleBetween(na: any, nb: any): number
		if not (na and nb) then
			return 0
		end
		return math.acos(math.clamp(na:Dot(nb), -1, 1))
	end
	local function triangleNormal(c: { any }, t: { number }): any
		return upNormal(c[t[1]], c[t[2]], c[t[3]])
	end
	-- the sharpest angle between the two triangles of a strip
	local function foldOf(corners: { { any } }, phase: number): number
		local worst = 0
		for j, c in corners do
			local split = splitOf(phase, j - 1)
			worst = math.max(worst, angleBetween(triangleNormal(c, split[1]), triangleNormal(c, split[2])))
		end
		return worst
	end
	-- The inner edge of a climbing bend is shorter than the outer, so it climbs steeper: two triangles across the
	-- whole road meet at an angle of about that difference (more on wide roads, steep grades and tight bends). Cut
	-- into strips across the road, each strip's pair meets at that angle over the number of strips, so a piece gets
	-- as many as keep it within the Max Bend (or as many as still help, and within reason: steep tight spirals would
	-- want dozens). A simplified road takes a second strip at most, where a piece would fold beyond its bend.
	-- A banked road's piece leaning on from its start to its end: its triangles stray from an even twist by a quarter of
	-- how much that lifts one side of a strip over the other, most in a strip's middle; into as many strips as keep that
	-- within Banking.twistGap, so what lies along it (a bike lane's paint, laid as triangles of its own) never cuts into them.
	local maxStrips = if S.Simplify then 2 else math.clamp(math.ceil(8 / math.deg(bendLimit) - 1e-3), 1, Tuning.MAX_STRIPS)
	local stripsOf, cutsOf = table.create(segCount, 0), {}
	for i = 1, segCount do
		if tri[i] then
			-- the cuts for that many strips (even ones if they do) and the sharpest fold they leave
			local function layout(strips: number): ({ { number } }, number)
				local best, bestFold = nil, math.huge
				for _, narrow in { false, true } do
					if strips > 1 or not narrow then
						local s, e = cutsFor(i, strips, narrow)
						local corners = stripCornersOf(i, s, e, true)
						local fold = math.max(foldOf(corners, 0), foldOf(corners, 1))
						if fold < bestFold then
							best, bestFold = { s, e }, fold
						end
						if fold <= bendLimit then
							break
						end
					end
				end
				return best, bestFold
			end
			local strips = 1
			local cuts, angle = layout(1)
			local twist = math.abs((segs[i].k1 or 0) - (segs[i].k0 or 0)) * 2 * halfW / 4
			local least = if twist > 0 then math.min(math.ceil(twist / Banking.twistGap()), Banking.mostStrips(halfW)) else 1
			while (angle > bendLimit and strips < maxStrips) or strips < least do
				local more, moreAngle = layout(strips + 1)
				if moreAngle > 0.95 * angle and strips >= least then
					break
				end
				strips, cuts, angle = strips + 1, more, moreAngle
			end
			stripsOf[i], cutsOf[i] = strips, cuts
		end
	end

	-- runs of triangulated pieces meeting at shared cross-sections, in order (loop = all the way round a loop)
	local function linked(v: number): boolean
		local a, b = joint(v)
		return a ~= nil and tri[a] and tri[b] and not roundAt[v]
	end
	local runs, seen = {}, {}
	for i = 1, segCount do
		if tri[i] and not seen[i] then
			local first = i
			while linked(first) do
				local before = if first > 1 then first - 1 else segCount
				if before == i then
					break
				end
				first = before
			end
			local run, k = {}, first
			while true do
				seen[k] = true
				table.insert(run, k)
				local nxt = if k < segCount then k + 1 elseif closed then 1 else nil
				if not (nxt and linked(k % n + 1) and not seen[nxt]) then
					break
				end
				k = nxt
			end
			table.insert(runs, { pieces = run, loop = closed and #run == segCount and linked(run[1]) })
		end
	end

	local built, flat = {}, {}
	for i = 1, segCount do
		if tri[i] then
			local s, e = cutsOf[i][1], cutsOf[i][2]
			built[i], flat[i] = stripCornersOf(i, s, e, true), stripCornersOf(i, s, e, false)
		end
	end
	-- the triangle of strip j (from 0) of piece i along its start or end
	local function edgeNormal(i: number, j: number, phase: number, atEnd: boolean): any
		return triangleNormal(built[i][j + 1], splitOf(phase, j)[if atEnd then 2 else 1])
	end
	-- the strip (from 0) that cuts hold fraction w of the way across in
	local function stripAt(cuts: { number }, w: number): number
		local j = 1
		while j < #cuts - 1 and w > cuts[j + 1] do
			j += 1
		end
		return j - 1
	end
	-- the sharpest angle across the cross-section between pieces p and q (in phases cp, cq), wherever their strips
	-- meet
	local function sectionJump(p: number, cp: number, q: number, cq: number): number
		local before, after = cutsOf[p][2], cutsOf[q][1]
		local cuts = table.clone(before)
		for _, t in after do
			table.insert(cuts, t)
		end
		table.sort(cuts)
		local worst = 0
		for c = 1, #cuts - 1 do
			if cuts[c + 1] - cuts[c] > 1e-6 then
				local w = (cuts[c] + cuts[c + 1]) / 2
				local na = edgeNormal(p, stripAt(before, w), cp, true)
				local nb = edgeNormal(q, stripAt(after, w), cq, false)
				worst = math.max(worst, angleBetween(na, nb))
			end
		end
		return worst
	end
	-- the sharpest angle between piece i (in a phase) and a box across the joint at its start or end, if there is one
	local function boxJump(i: number, phase: number, atEnd: boolean): number
		local v = if atEnd then i % n + 1 else i
		local a, b = joint(v)
		if not a or roundAt[v] then
			return 0
		end
		local other = if a == i then b else a
		if tri[other] then
			return 0
		end
		local worst = 0
		for j = 0, stripsOf[i] - 1 do
			worst = math.max(worst, angleBetween(segs[other].u, edgeNormal(i, j, phase, atEnd)))
		end
		return worst
	end
	-- The triangles either side of a cross-section each lean on an edge of their strip (inner or outer, which climb
	-- at different rates), so they meet at the change in grade alone where they lean on the same one and up to the
	-- difference between the edges where they don't. Alternating phases from piece to piece lines them up where the
	-- strips do; where pieces have different numbers of strips, whichever phases fit best. Chosen along each run to
	-- keep the sharpest of those angles (and box joints) down.
	local phaseOf = table.create(segCount, 0)
	local function cost(angle: number): number
		return angle ^ 4
	end
	for _, run in runs do
		local pieces, m = run.pieces, #run.pieces
		local bestTotal, bestPhases = math.huge, nil
		for _, start in (if run.loop then { 0, 1 } else { -1 }) do
			local total = {}
			for c = 0, 1 do
				total[c] = if start >= 0 and c ~= start then math.huge else cost(boxJump(pieces[1], c, false))
			end
			local back = {}
			for r = 2, m do
				local nextTotal, from = {}, {}
				for c = 0, 1 do
					nextTotal[c], from[c] = math.huge, 0
					for b = 0, 1 do
						if total[b] < math.huge then
							local t = total[b] + cost(sectionJump(pieces[r - 1], b, pieces[r], c))
							if t < nextTotal[c] then
								nextTotal[c], from[c] = t, b
							end
						end
					end
				end
				total, back[r] = nextTotal, from
			end
			for c = 0, 1 do
				if total[c] < math.huge then
					local t = total[c]
						+ cost(
							if run.loop
								then sectionJump(pieces[m], c, pieces[1], start)
								else boxJump(pieces[m], c, true)
						)
					if t < bestTotal then
						bestTotal, bestPhases = t, table.create(m, 0)
						bestPhases[m] = c
						for r = m, 2, -1 do
							bestPhases[r - 1] = back[r][bestPhases[r]]
						end
					end
				end
			end
		end
		for r, i in pieces do
			phaseOf[i] = bestPhases[r]
		end
	end

	-- three points in a straight line (m between a and c), so triangles meeting along it can be one
	local function inLine(a: any, m: any, c: any): boolean
		local ac = c - a
		local len = ac.Magnitude
		return len > 1e-6 and (m - a):Cross(ac).Magnitude / len < 1e-3
	end
	for i, sg in segs do
		if tri[i] then
			local strips, phase, b, f = stripsOf[i], phaseOf[i], built[i], flat[i]
			sg.quad = stripCornersOf(i, { 0, 1 }, { 0, 1 }, false)[1]
			sg.tri, sg.faces, sg.folds = {}, {}, {}
			-- Triangles as { strip, corner } pairs. Where the diagonals alternate, the triangles either side of a strip
			-- boundary lie in one plane, sharing the boundary and a straight cross-section: they're laid as one
			-- triangle, so a piece cut into k strips takes k + 1 triangles rather than 2k.
			local list, startDone, endDone = {}, {}, {}
			for j = 1, strips - 1 do
				if splitOf(phase, j - 1) == SPLIT_A then
					if inLine(b[j][1], b[j][2], b[j + 1][2]) then
						table.insert(list, { { j, 1 }, { j + 1, 2 }, { j, 3 } })
						startDone[j], startDone[j + 1] = true, true
					end
				elseif inLine(b[j][4], b[j][3], b[j + 1][3]) then
					table.insert(list, { { j, 2 }, { j + 1, 3 }, { j, 4 } })
					endDone[j], endDone[j + 1] = true, true
				end
			end
			for j = 1, strips do
				local split = splitOf(phase, j - 1)
				table.insert(sg.folds, if split == SPLIT_A then { f[j][1], f[j][3] } else { f[j][2], f[j][4] })
				for k, t in split do
					if not (if k == 1 then startDone[j] else endDone[j]) then
						table.insert(list, { { j, t[1] }, { j, t[2] }, { j, t[3] } })
					end
				end
			end
			for _, t in list do
				table.insert(sg.tri, { b[t[1][1]][t[1][2]], b[t[2][1]][t[2][2]], b[t[3][1]][t[3][2]] })
				local q1, q2, q3 = f[t[1][1]][t[1][2]], f[t[2][1]][t[2][2]], f[t[3][1]][t[3][2]]
				local nrm = upNormal(q1, q2, q3)
				if nrm then
					local face = makeFace(sg, { q1, q2, q3 }, q1, nrm)
					if face then
						table.insert(sg.faces, face)
					end
				end
			end
		end
	end
	-- Sharp corners laid level (see flatCorner) take no cylinder. The others' tops (c.top, along c.u from c.pos) lie a
	-- level under every box reaching over them (not only the two they join: round a short piece, one past those, at
	-- another height, can), and apart from any other cylinder they overlap, so no faces lie in one plane; on a road made
	-- into meshes, level with the lowest of those boxes instead (see levelled), but where either piece it joins keeps its
	-- height: c.lift, how far along c.u it would have lain from there (below it: less than 0).
	local kept = {}
	for _, c in corners do
		if not flatCorner(c.v) then
			local top = math.min(c.s1.raise, c.s2.raise)
			local at = Vector3.new(c.pos.X, 0, c.pos.Z)
			for k = -6, 5 do
				local j = if closed then (c.v + k - 1) % segCount + 1 else c.v + k
				local sg = segs[j]
				if sg and not tri[j] then
					local f = Vector3.new(sg.d.X, 0, sg.d.Z)
					f = if f.Magnitude > 1e-6 then f.Unit else Vector3.xAxis
					local p0, p1 = sg.a - sg.d * sg.e0, sg.b + sg.d * sg.e1
					local off = at - Vector3.new((p0.X + p1.X) / 2, 0, (p0.Z + p1.Z) / 2)
					local along = math.max(math.abs(off:Dot(f)) - Vector3.new(p1.X - p0.X, 0, p1.Z - p0.Z).Magnitude / 2, 0)
					local across = math.max(math.abs(off:Dot(Vector3.new(-f.Z, 0, f.X))) - halfW, 0)
					if along * along + across * across < (halfW - 0.01) ^ 2 then
						top = math.min(top, sg.raise)
					end
				end
			end
			local level = top
			top -= Tuning.LEVEL_STEP
			local moved = true
			while moved do
				moved = false
				for _, o in kept do
					local gap = Vector3.new(o.pos.X - c.pos.X, 0, o.pos.Z - c.pos.Z).Magnitude
					if gap < 2 * halfW - 0.01 and math.abs((o.pos + o.u * o.top).Y - (c.pos + c.u * top).Y) < 1e-3 then
						top -= Tuning.LEVEL_STEP
						moved = true
					end
				end
			end
			local a, b = joint(c.v)
			c.lift = 0
			if levelled and a and not held[a] and not held[b] then
				c.lift, top = top - level, level
			end
			c.top = top
			table.insert(kept, c)
		end
	end
	return roundAt, kept
end

return {
	dipReach = dipReach,
	roadSurface = roadSurface,
}
