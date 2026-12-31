--[[
	OffsetPath: Geometry: piece faces and heights (makeFace, pieceHeight) and offsetPath, a line a set distance to one side
	of a road's centerline (its lanes, edges, barriers and sidewalks), with its corners.
]]

local Config = require(script.Parent.Config)

local S = Config.S
local Tuning = Config.Tuning

-- Height above plan point q of the plane through origin with the given normal.
local function heightOn(origin: any, normal: any, q: any): number
	if normal.Y < 1e-3 then
		return origin.Y
	end
	return origin.Y - ((q.X - origin.X) * normal.X + (q.Z - origin.Z) * normal.Z) / normal.Y
end

-- A flat piece of road surface for height checks: its plan outline (convex, as half-planes nx * x + nz * z <= c),
-- bounding box, and plane y = py - (x - px) * gx - (z - pz) * gz, all as plain numbers. sg = the road piece it
-- belongs to.
local function makeFace(sg: any, pts: any, origin: any, normal: any): any
	if normal.Y < 1e-3 or #pts < 3 then
		return nil
	end
	local n = #pts
	local cx, cz = 0, 0
	for _, q in pts do
		cx += q.X / n
		cz += q.Z / n
	end
	local edges = {}
	local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
	for i, q in pts do
		local r = pts[i % n + 1]
		local ex, ez = r.X - q.X, r.Z - q.Z
		local len = math.sqrt(ex * ex + ez * ez)
		if len > 1e-9 then
			local nx, nz = ez / len, -ex / len
			local c = nx * q.X + nz * q.Z
			if nx * cx + nz * cz > c then
				nx, nz, c = -nx, -nz, -c
			end
			table.insert(edges, { nx, nz, c })
		end
		x0, z0, x1, z1 = math.min(x0, q.X), math.min(z0, q.Z), math.max(x1, q.X), math.max(z1, q.Z)
	end
	return {
		sg = sg, edges = edges, x0 = x0, z0 = z0, x1 = x1, z1 = z1,
		px = origin.X, py = origin.Y, pz = origin.Z, gx = normal.X / normal.Y, gz = normal.Z / normal.Y,
	}
end

-- How far plan point (x, z) lies outside face f (<= 0 inside).
local function faceOutside(f: any, x: number, z: number): number
	local worst = -math.huge
	for _, e in f.edges do
		local d = e[1] * x + e[2] * z - e[3]
		if d > worst then
			worst = d
		end
	end
	return worst
end

local function faceY(f: any, x: number, z: number): number
	return f.py - (x - f.px) * f.gx - (z - f.pz) * f.gz
end

-- Height of road piece s at plan point q: its plane, or for a piece laid as triangles the one under q (or the
-- nearest). s may also be a bare plane { a = point, u = normal }.
local function pieceHeight(s: any, q: any): number
	if s.faces then
		local best, bestOut
		for _, f in s.faces do
			local out = faceOutside(f, q.X, q.Z)
			if not best or out < bestOut then
				best, bestOut = f, out
			end
		end
		if best then
			return faceY(best, q.X, q.Z)
		end
	end
	return heightOn(s.a, s.u, q)
end

-- Chords for an arc turning theta at radius rho within tolerance tol: like the road's own fit they may sag twice
-- that, with the points between pushed out by half the sag (push = radius factor), so the line weaves +-tol around
-- the arc; a single chord must stay within tol by itself. Returns the chord count and push.
local function arcChords(theta: number, rho: number, tol: number): (number, number)
	local function count(t)
		local maxStep = 2 * math.acos(math.clamp(1 - t / rho, -1, 1))
		return math.max(1, math.ceil(theta / math.max(maxStep, math.rad(5))))
	end
	local steps = count(2 * tol)
	if steps == 1 then
		return count(tol), 1
	end
	return steps, 1 + (1 - math.cos(theta / steps / 2)) / 2
end

-- The faces of each road piece (see makeFace), and whether any is laid as triangles: a box's top as a rectangle (its
-- extent lo..hi along its heading from its start, halfW to each side) plus any filler wedges in its plane; a piece laid
-- as triangles, those. A box raised above the road's own height (overlapping another at a bend, see roadSurface)
-- counts that much higher, so what lies along it clears it as it clears the road.
local function pieceFaces(segs: any, halfW: number): ({ any }, boolean)
	local faceLists = table.create(#segs)
	local anyTriangles = false
	for i, sg in segs do
		local list = {}
		if sg.faces then
			list = sg.faces
			anyTriangles = true
		else
			local f = Vector3.new(sg.d.X, 0, sg.d.Z)
			local flat = f.Magnitude
			if flat > 1e-6 and sg.u.Y > 1e-3 then
				f /= flat
				local lo, hi = -sg.e0 * flat, (sg.len + sg.e1) * flat
				local corners = {}
				for _, c in { { lo, -halfW }, { hi, -halfW }, { hi, halfW }, { lo, halfW } } do
					table.insert(corners, sg.a + f * c[1] + sg.r * c[2])
				end
				local above = sg.above or 0
				list = { makeFace(sg, corners, sg.a + Vector3.new(0, above, 0), sg.u) }
				for _, extra in sg.extraFaces or {} do
					if above > 0 then
						extra = table.clone(extra)
						extra.py += above
					end
					table.insert(list, extra)
				end
			end
		end
		faceLists[i] = list
	end
	return faceLists, anyTriangles
end

-- The road's own top, for what lies across its lanes (lettering, parking stalls): a function (x, z, near) giving the
-- highest of its pieces' faces (see pieceFaces; with Fill Sharp Corners the cylinders filling its sharp corners too,
-- their tops square to the pieces' average up, as offsetPath has them) over plan point (x, z), within LEVEL_GAP of
-- height `near` (another level is a road passing over itself), or nil where none lies. (Through a grid of them, CELL
-- studs square.)
local CELL = 8
local function surfaceTop(path: any, segs: any, closed: boolean, roundAt: any, halfW: number): (number, number, number) -> number?
	local faces: { any } = {}
	for _, list in (pieceFaces(segs, halfW)) do
		for _, f in list do
			table.insert(faces, f)
		end
	end
	if S.CornerFill then
		local segCount = #segs
		for v in roundAt do
			local prev: any = if v > 1 then segs[v - 1] elseif closed then segs[segCount] else nil
			local nxt: any = segs[v]
			local p = path[v]
			if prev and nxt and p then
				local u = (prev.u + nxt.u).Unit
				if u.Y > 1e-3 then
					table.insert(faces, {
						disc = halfW * halfW, px = p.X, py = p.Y, pz = p.Z, gx = u.X / u.Y, gz = u.Z / u.Y,
						x0 = p.X - halfW, x1 = p.X + halfW, z0 = p.Z - halfW, z1 = p.Z + halfW,
					})
				end
			end
		end
	end
	local grid: { [string]: { any } } = {}
	for _, f in faces do
		for cx = math.floor(f.x0 / CELL), math.floor(f.x1 / CELL) do
			for cz = math.floor(f.z0 / CELL), math.floor(f.z1 / CELL) do
				local key = cx .. ":" .. cz
				grid[key] = grid[key] or {}
				table.insert(grid[key], f)
			end
		end
	end
	return function(x: number, z: number, near: number): number?
		local best: number? = nil
		for _, f in grid[math.floor(x / CELL) .. ":" .. math.floor(z / CELL)] or {} do
			local inside
			if f.disc then
				local dx, dz = x - f.px, z - f.pz
				inside = dx * dx + dz * dz <= f.disc
			else
				inside = x >= f.x0 and x <= f.x1 and z >= f.z0 and z <= f.z1 and faceOutside(f, x, z) <= 1e-6
			end
			if inside then
				local y = faceY(f, x, z)
				if math.abs(y - near) <= Tuning.LEVEL_GAP and (best == nil or y > best) then
					best = y
				end
			end
		end
		return best
	end
end

-- Polyline running parallel to the centerline at a sideways offset (positive = right side), for a line `width`
-- wide resting on the road (pieces halfW to each side). roundAt[v] = signed turn at corners filled with a
-- cylinder: outer-side lines arc around it, inner ones bevel. Where a climbing road turns, the flat pieces at a
-- joint meet with a small step, so each point sits on the higher one; lift[k] is how far that is above the lower
-- one (markings reach down by it, so none float). The third result says whether any of that happened (false on
-- roads that don't climb and turn); the fourth checks a straight chord along the line against the road (walker);
-- the fifth gives each point's distance along the centerline.
local function offsetPath(path, segs, closed, roundAt, off, halfW, width): (any, any, boolean, any, any)
	local n, segCount = #path, #segs
	local out, lift, joints, from = {}, {}, {}, {}
	local faceLists, anyTriangles = pieceFaces(segs, halfW)
	local function facesAt(i: number): any
		return faceLists[if closed then (i - 1) % segCount + 1 else i]
	end
	-- Pieces that can reach a point are found by distance along the road: on a bend no tighter than the road's
	-- half-width they lie within about (pi / 2 + 1) * halfW of it (with their miters), while another level of a
	-- spiral is at least 2 pi halfW away. arcLen[i] = plan distance along the road to vertex i.
	local arcLen = table.create(segCount + 1, 0)
	for i, sg in segs do
		arcLen[i + 1] = arcLen[i] + Vector3.new(sg.b.X - sg.a.X, 0, sg.b.Z - sg.a.Z).Magnitude
	end
	local total, reachArc = arcLen[segCount + 1], 3 * halfW
	local function arcAt(i)
		-- also for indices past either end of a closed road
		local w = (i - 1) % segCount
		return arcLen[w + 1] + total * ((i - 1 - w) // segCount)
	end
	-- first..last = the pieces (indices wrap on a closed road) within reachArc of path vertices v..v2
	local function window(v: number, v2: number): (number, number)
		local minIdx = if closed then v2 - segCount + 1 else 1
		local maxIdx = if closed then v + segCount - 1 else segCount
		local first, last = math.max(v - 1, minIdx), math.min(v2, maxIdx)
		local lowArc, highArc = arcAt(v) - reachArc, arcAt(v2) + reachArc
		while first > minIdx and arcAt(first) >= lowArc do
			first -= 1
		end
		while last < maxIdx and arcAt(last + 1) <= highArc do
			last += 1
		end
		return first, if closed then math.min(last, first + segCount - 1) else last
	end
	-- Highest and lowest road surface at plan point q: the planes s1 and s2 ({ a = point, u = normal }, a road
	-- piece or corner cylinder known to cover q), plus the pieces around path vertex v that reach q too (on the
	-- inside of a bend that is tight for the road's width, a piece's square end can reach past its neighbours). known
	-- (optional): the height of s1 and s2 there.
	local function surfaceAt(q: any, s1: any, s2: any, v: number, known: number?): (number, number)
		Config.rest()
		local base = known or (pieceHeight(s1, q) + (s1.above or 0))
		local highest, lowest = base, base
		if s2 and not known then
			local y = pieceHeight(s2, q) + (s2.above or 0)
			highest, lowest = math.max(highest, y), math.min(lowest, y)
		end
		local first, last = window(v, v)
		local qx, qz = q.X, q.Z
		for i = first, last do
			for _, ft in facesAt(i) do
				if
					ft.sg ~= s1
					and ft.sg ~= s2
					and qx >= ft.x0
					and qx <= ft.x1
					and qz >= ft.z0
					and qz <= ft.z1
					and faceOutside(ft, qx, qz) <= 0
				then
					local y = faceY(ft, qx, qz)
					if math.abs(y - base) <= Tuning.LEVEL_GAP then
						if y > highest then
							highest = y
						end
						if y < lowest then
							lowest = y
						end
					end
				end
			end
		end
		return highest, lowest
	end
	-- (where the road is banked, see Banking: each cross-section leans as it does there, all along the line across it, past
	-- the road's edges too)
	local banked = false
	for _, sg in segs do
		banked = banked or sg.k0 ~= nil
	end
	local function put(q: any, v: number, s1: any, s2: any, on: number?)
		local hi, lo
		local prev, nxt = if v > 1 then segs[v - 1] elseif closed then segs[segCount] else nil, segs[v]
		local k = if not banked then 0 elseif prev and prev.k1 then prev.k1 elseif nxt and nxt.k0 then nxt.k0 else 0
		if k ~= 0 then
			hi, lo = surfaceAt(q, s1, s2, v, path[v].Y + k * off + (on or 0))
		else
			hi, lo = surfaceAt(q, s1, s2, v)
		end
		table.insert(out, Vector3.new(q.X, hi, q.Z))
		table.insert(lift, if hi - lo > 1e-4 then hi - lo else 0)
		table.insert(from, v)
	end
	for v = 1, n do
		local prev: any = if v > 1 then segs[v - 1] elseif closed then segs[segCount] else nil
		local nxt: any = segs[v]
		local p: any = path[v]
		if not (prev and nxt) then
			local sg = prev or nxt
			-- an end cut along another road's edge (an intersection, see roadSurface): the line runs on to that edge
			local cut: any = if prev then prev.endCut else nxt.startCut
			if cut then
				local m = if cut:Dot(sg.r) < 0 then -cut else cut
				local by = m * (off / math.max(m:Dot(sg.r), 0.25))
				-- (on: how much a road that leans there climbs from its middle's end to there)
				put(p + by, v, sg, nil, sg.d.Y * (by.X * sg.d.X + by.Z * sg.d.Z) / math.max(sg.d.X ^ 2 + sg.d.Z ^ 2, 1e-9))
			else
				put(p + sg.r * off, v, sg)
			end
		elseif roundAt[v] then
			local phi, r1, r2 = roundAt[v], prev.r, nxt.r
			if off * phi > 0 then
				local side = Vector3.yAxis:Cross(r1)
				local steps, push = arcChords(math.abs(phi), math.abs(off), S.CurveTolerance)
				-- the arc runs over the corner cylinder, whose top is square to the pieces' average up
				local disc = { a = p, u = (prev.u + nxt.u).Unit }
				for k = 0, steps do
					local a = phi * k / steps
					local edge = if k == 0 then prev elseif k == steps then nxt else nil
					local scale = if edge then 1 else push
					put(p + (r1 * math.cos(a) + side * math.sin(a)) * (off * scale), v, disc, edge)
				end
			elseif math.abs(phi) < math.rad(150)
				and math.abs(off) * math.tan(math.abs(phi) / 2) < 0.9 * math.min(prev.len, nxt.len)
			then
				local m = (r1 + r2).Unit
				put(p + m * (off / m:Dot(r2)), v, prev, nxt)
			else
				-- the inner miter point would land past the segment ends, so bevel across the corner instead
				put(p + r1 * off, v, prev, nxt)
				put(p + r2 * off, v, prev, nxt)
			end
		else
			local m = prev.r + nxt.r
			if m.Magnitude < 1e-3 then
				put(p + nxt.r * off, v, prev, nxt)
			else
				m = m.Unit
				put(p + m * (off / math.max(m:Dot(nxt.r), 0.25)), v, prev, nxt)
			end
			-- only overlapping boxes leave a step to slide past (triangles and cut-back boxes meet edge to edge)
			if not (prev.faces or nxt.faces) and prev.e1 >= 0 and nxt.e0 >= 0 then
				joints[#out] = { prev, nxt, v }
			end
		end
	end

	-- At a joint, the piece on top overlaps the other piece's line before or after the corner (its square end face
	-- crosses that line, far from the corner on the inside of the bend), and a straight marking can't climb that
	-- step in time. So the vertex slides back along the incoming line, or ahead along the outgoing one, just far
	-- enough that the marking clears the step; at a crest both happen and the line gets a short connector.
	local count = #out
	local back, ahead = {}, {}
	-- Slides q toward f (the neighbouring vertex) until a line from f clears top's face at `face` along its heading.
	local function slide(joint, top, face, q, f)
		local heading = Vector3.new(top.d.X, 0, top.d.Z).Unit
		local span = Vector3.new(q.X - f.X, 0, q.Z - f.Z)
		local sF = Vector3.new(f.X - top.a.X, 0, f.Z - top.a.Z):Dot(heading)
		local sQ = sF + span:Dot(heading)
		-- the step the line meets at the crossing, measured from where the line starts
		local step = heightOn(top.a, top.u, f) + (top.above or 0) - f.Y
		if math.abs(sQ - sF) < 1e-6 or step <= Tuning.MARK_SINK then
			return nil
		end
		local tCross = (face - sF) / (sQ - sF)
		-- at most halfway toward f, so slides from neighbouring joints can't cross (the last check covers the rest)
		local t = math.max(tCross * step / (step - Tuning.MARK_SINK), 0.5)
		if tCross <= 0 or tCross >= 1 or t >= 1 then
			return nil
		end
		local v = f + span * t
		local hi, lo = surfaceAt(v, joint[1], joint[2], joint[3])
		return { Vector3.new(v.X, hi, v.Z), if hi - lo > 1e-4 then hi - lo else 0 }
	end
	-- back slides go forward from the vertex before (already placed), ahead slides backward from the one after
	for k = 1, count do
		local joint = joints[k]
		local before = if k > 1 then k - 1 elseif closed then count else nil
		if joint and before then
			local B = joint[2]
			local f = if back[before] then back[before][1] else out[before]
			back[k] = slide(joint, B, -B.e0 * Vector3.new(B.d.X, 0, B.d.Z).Magnitude, out[k], f)
		end
	end
	for k = count, 1, -1 do
		local joint = joints[k]
		local after = if k < count then k + 1 elseif closed then 1 else nil
		if joint and after then
			local A = joint[1]
			local nextFirst = back[after] or ahead[after]
			local f = if nextFirst then nextFirst[1] else out[after]
			ahead[k] = slide(joint, A, (A.len + A.e1) * Vector3.new(A.d.X, 0, A.d.Z).Magnitude, out[k], f)
		end
	end
	local final: { any }, finalLift: { number }, finalFrom: { number }, movable: { any } = {}, {}, {}, {}
	-- straight runs over triangulated pieces cross their folds, so those always get the last check below
	local adjusted = next(back) ~= nil or next(ahead) ~= nil or anyTriangles
	for k = 1, count do
		for _, s in { back[k] or false, ahead[k] or false } do
			if s then
				table.insert(final, s[1])
				table.insert(finalLift, s[2])
				table.insert(finalFrom, from[k])
				movable[#final] = true
			end
		end
		if not (back[k] or ahead[k]) then
			table.insert(final, out[k])
			table.insert(finalLift, lift[k])
			table.insert(finalFrom, from[k])
			movable[#final] = joints[k] ~= nil
			adjusted = adjusted or lift[k] > 0
		end
	end

	-- A run across a piece laid as triangles cuts under their folds or floats over them (most in the middle of a
	-- strip, hardly at its sides); where that would show, the line gets a point on the fold and bends with the surface.
	-- (On a banked road, not a run going back along it, inside a bend tighter than the offset: that is cut out whole, below.)
	if anyTriangles then
		local m = #final
		local fFinal: { any }, fLift: { number }, fFrom: { number }, fMovable: { any } = {}, {}, {}, {}
		for k = 1, m do
			table.insert(fFinal, final[k])
			table.insert(fLift, finalLift[k])
			table.insert(fFrom, finalFrom[k])
			fMovable[#fFinal] = movable[k]
			local k2 = if k < m then k + 1 elseif closed then 1 else nil
			local v = finalFrom[k]
			local sg = segs[v]
			if k2 and sg and sg.folds and finalFrom[k2] == (if closed then v % segCount + 1 else v + 1) then
				local a, b = final[k], final[k2]
				local rx, rz = b.X - a.X, b.Z - a.Z
				local cuts = {}
				for _, fold in if banked and rx * sg.d.X + rz * sg.d.Z < -1e-6 then {} else sg.folds do
					local p, q = fold[1], fold[2]
					local sx, sz = q.X - p.X, q.Z - p.Z
					local den = rx * sz - rz * sx
					if math.abs(den) > 1e-9 then
						local t = ((p.X - a.X) * sz - (p.Z - a.Z) * sx) / den
						local u = ((p.X - a.X) * rz - (p.Z - a.Z) * rx) / den
						if t > 0.01 and t < 0.99 and u >= 0 and u <= 1 then
							table.insert(cuts, t)
						end
					end
				end
				table.sort(cuts)
				for _, t in cuts do
					local c = Vector3.new(a.X + rx * t, 0, a.Z + rz * t)
					local hi, lo = surfaceAt(c, sg, nil, v)
					if math.abs(hi - (a.Y + (b.Y - a.Y) * t)) > Tuning.FOLD_GAP then
						table.insert(fFinal, Vector3.new(c.X, hi, c.Z))
						table.insert(fLift, if hi - lo > 1e-4 then hi - lo else 0)
						table.insert(fFrom, v)
						fMovable[#fFinal] = false
					end
				end
			end
		end
		final, finalLift, finalFrom, movable = fFinal, fLift, fFrom, fMovable
	end

	-- On the inside of a bend, the corners of a piece shorter than the offset times its turn swap over, and slides
	-- from neighbouring joints can pass each other; drop a joint point that makes the line double back. (On a banked road,
	-- or one that's level, only once its folds are cut out, below: one point of a fold gone, the rest is left a hook. Where one
	-- climbs, a fold cut out whole would leave a corner standing over the lower of the two pieces that meet there.)
	local cutFirst = true
	for _, sg in if banked then {} else segs do
		cutFirst = cutFirst and math.abs(sg.d.Y) <= Tuning.FLAT_GRADE
	end
	local function dropDoubling()
		local j = 1
		while adjusted and j <= #final and #final > 3 do
			local m = #final
			local a = final[if j > 1 then j - 1 elseif closed then m else 0]
			local c = final[if j < m then j + 1 elseif closed then 1 else 0]
			local b = final[j]
			if
				movable[j]
				and a
				and c
				and Vector3.new(b.X - a.X, 0, b.Z - a.Z):Dot(Vector3.new(c.X - b.X, 0, c.Z - b.Z)) < 0
			then
				table.remove(final, j)
				table.remove(finalLift, j)
				table.remove(finalFrom, j)
				table.remove(movable, j)
				j = math.max(j - 1, 1)
			else
				j += 1
			end
		end
	end
	if not cutFirst then
		dropDoubling()
	end

	-- Round a bend tighter than the offset (its inside, past the road's own edge there), the line folds over itself: its
	-- points run back along the road, then on again, bunched round the bend's inside corner at the heights of the pieces
	-- they came from. A strip laid along that would double back on itself up and down the slope, its runs' miters
	-- reaching far off the road. So each loop is cut out where the line crosses itself, a sharp corner there (sitting on
	-- the higher of the two runs, reaching down to the lower), and any point still running back goes too. Lines that
	-- never run back (any road whose bends its offset clears) are left as they are.
	-- (a run along several pieces, the points between taken out already: back along every one of them; but not one to the
	-- line's end, which stays where it is: without the point before it, all the run up to there would turn aside)
	local function runsBack(k: number): boolean
		local v, v2 = finalFrom[k], finalFrom[k + 1]
		if v2 <= v or (v2 > v + 1 and k + 1 == #final) then
			return false
		end
		local a, b = final[k], final[k + 1]
		for i = v, v2 - 1 do
			local sg = segs[i]
			if not sg or (b.X - a.X) * sg.d.X + (b.Z - a.Z) * sg.d.Z >= -1e-6 then
				return false
			end
		end
		return true
	end
	-- (or across a sharp corner's inside, too tight to miter: from where the one piece's side ends back to where the other's starts)
	local function jumpsBack(k: number): boolean
		local v = finalFrom[k]
		local before, after = if v > 1 then segs[v - 1] elseif closed then segs[segCount] else nil, segs[v]
		if finalFrom[k + 1] ~= v or not before or not after then
			return false
		end
		local x, z = final[k + 1].X - final[k].X, final[k + 1].Z - final[k].Z
		return x * before.d.X + z * before.d.Z < -1e-6 and x * after.d.X + z * after.d.Z < -1e-6
	end
	local folded = false
	for k = 1, #final - 1 do
		if runsBack(k) or jumpsBack(k) then
			folded = true
			break
		end
	end
	if folded then
		adjusted = true
		local function remove(k: number)
			table.remove(final, k)
			table.remove(finalLift, k)
			table.remove(finalFrom, k)
			table.remove(movable, k)
		end
		-- where runs i (point i to i + 1) and j cross in plan: their parameters, or nil
		local function crossing(i: number, j: number): (number?, number?)
			local a, b, c, d = final[i], final[i + 1], final[j], final[j + 1]
			local rx, rz, sx, sz = b.X - a.X, b.Z - a.Z, d.X - c.X, d.Z - c.Z
			local den = rx * sz - rz * sx
			if math.abs(den) < 1e-12 then
				return nil, nil
			end
			local qx, qz = c.X - a.X, c.Z - a.Z
			local t, u = (qx * sz - qz * sx) / den, (qx * rz - qz * rx) / den
			if t >= 0 and t <= 1 and u >= 0 and u <= 1 then
				return t, u
			end
			return nil, nil
		end
		local LOOP_REACH = 80
		local i = 1
		while i <= #final - 3 do
			local cut = false
			-- (the furthest run within reach that crosses it, with a run going back between: the whole loop)
			for j = math.min(#final - 1, i + LOOP_REACH), i + 2, -1 do
				local t, u = crossing(i, j)
				if t and u then
					local back = false
					for k = i, j do
						if runsBack(k) or jumpsBack(k) then
							back = true
							break
						end
					end
					if back then
						local yi = final[i].Y + (final[i + 1].Y - final[i].Y) * t
						local yj = final[j].Y + (final[j + 1].Y - final[j].Y) * u
						local li = finalLift[i] + (finalLift[i + 1] - finalLift[i]) * t
						local lj = finalLift[j] + (finalLift[j + 1] - finalLift[j]) * u
						local a, b = final[i], final[i + 1]
						local corner = Vector3.new(a.X + (b.X - a.X) * t, math.max(yi, yj), a.Z + (b.Z - a.Z) * t)
						local from = finalFrom[i + 1]
						for _ = i + 1, j do
							remove(i + 1)
						end
						table.insert(final, i + 1, corner)
						table.insert(finalLift, i + 1, math.max(li, lj) + math.abs(yi - yj))
						table.insert(finalFrom, i + 1, from)
						table.insert(movable, i + 1, false)
						cut = true
						break
					end
				end
			end
			if not cut then
				i += 1
			end
		end
		local k = 1
		while k <= #final - 1 and #final > 2 do
			if runsBack(k) then
				remove(if k + 1 < #final then k + 1 else k)
				k = math.max(k - 1, 1)
			else
				k += 1
			end
		end
		-- (two all but on one another, where it was cut, are one: a run that short climbs from the one to the other however steeply)
		k = 1
		while k <= #final - 1 and #final > 2 do
			local a, b = final[k], final[k + 1]
			if (b.X - a.X) ^ 2 + (b.Z - a.Z) ^ 2 < 0.01 then
				local gone = if k + 1 < #final then k + 1 else k
				local stay = 2 * k + 1 - gone
				local y = math.max(a.Y, b.Y)
				finalLift[stay] = math.max(finalLift[stay] + y - final[stay].Y, finalLift[gone] + y - final[gone].Y)
				final[stay] = Vector3.new(final[stay].X, y, final[stay].Z)
				remove(gone)
			else
				k += 1
			end
		end
	end
	if cutFirst then
		dropDoubling()
	end

	-- Last check, for bends tight for the road's width where a piece further along reaches across a run: lift any
	-- run that still dips into the road (along its centre or either edge), and let its ends reach down as far.
	-- Each piece's top is a plane, so over the stretch of a run it covers the dip is largest at an end of it.
	-- Clips the run x0 + dx * t, z0 + dz * t (t in from..to, 0..1 without) to face f; returns t0 > t1 if it misses it.
	local function clipToFace(f, x0, z0, dx, dz, from: number?, to: number?)
		local t0, t1 = from or 0, to or 1
		for _, e in f.edges do
			local room = e[3] - (e[1] * x0 + e[2] * z0)
			local rate = e[1] * dx + e[2] * dz
			if math.abs(rate) < 1e-12 then
				-- running along this edge: on it counts as inside (a strip's edge often lies on the road's)
				if room < -1e-4 then
					return 2, 1
				end
			elseif rate > 0 then
				t1 = math.min(t1, (room + 1e-4) / rate)
			else
				t0 = math.max(t0, (room + 1e-4) / rate)
			end
		end
		return t0, t1
	end
	-- (how a banked road leans at plan point q, on one of its pieces first..last: the one it lies nearest)
	local function leanAt(q: any, first: number, last: number): number
		local best, k = math.huge, 0
		for i = first, last do
			local sg = segs[if closed then (i - 1) % segCount + 1 else i]
			if sg then
				local fx, fz = sg.d.X, sg.d.Z
				local t = math.clamp(((q.X - sg.a.X) * fx + (q.Z - sg.a.Z) * fz) / math.max(fx * fx + fz * fz, 1e-12), 0, sg.len)
				local dx, dz = q.X - sg.a.X - fx * t, q.Z - sg.a.Z - fz * t
				local dist = dx * dx + dz * dz
				if dist < best then
					best = dist
					k = if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * t / math.max(sg.len, 1e-9) else 0
				end
			end
		end
		return k
	end
	-- (on a banked road, whose pieces lean apart past the bisector of each bend: how much of either edge of a wide strip is
	-- its own along run k, from the bisector of its bend with the run before to that with the one after: own[side] = { from,
	-- to } as shares of the run)
	local function ownEdges(k: number): any
		if not banked or width <= 1 then
			return nil
		end
		local m = #final
		local a, b = final[k], final[k % m + 1]
		local wx, wz = b.X - a.X, b.Z - a.Z
		local len = math.sqrt(wx * wx + wz * wz)
		if len < 1e-3 then
			return nil
		end
		-- (the tangent of half the turn, + to the right, between the run and the one `step` on from its end there)
		local function halfTurn(step: number): number
			local from = if step < 0 then k else k % m + 1
			for i = 1, m - 1 do
				local j = from + step * i
				if closed then
					j = (j - 1) % m + 1
				elseif j < 1 or j > m then
					return 0
				end
				local ox, oz = final[j].X - final[from].X, final[j].Z - final[from].Z
				local far = math.sqrt(ox * ox + oz * oz)
				if far > 1e-3 then
					-- (the way it runs, along the line)
					ox, oz = step * ox / far, step * oz / far
					local ux, uz = wx / len, wz / len
					local turned = step * (ux * oz - uz * ox)
					return math.clamp(turned / math.max(1 + ux * ox + uz * oz, 0.1), -2, 2)
				end
			end
			return 0
		end
		local pad = width / 2 / len
		local ta, tb = halfTurn(-1) * pad, halfTurn(1) * pad
		return { [1] = { ta, 1 - tb }, [-1] = { -ta, 1 + tb } }
	end
	-- How far the road stands above the run from a to b under either edge of the line (worst point and where), the line
	-- leaning across it as a banked road does; with below, how far the run stands above the road instead. own: see ownEdges.
	local function worstDip(a, b, v, v2, below, own: any)
		Config.rest()
		local ax, ay, az, by = a.X, a.Y, a.Z, b.Y
		local dx, dz = b.X - ax, b.Z - az
		local dl = math.sqrt(dx * dx + dz * dz)
		local pad = width / 2
		-- sideways to the run; the dip changes linearly across the line, so its edges are the worst places
		local sx, sz = if dl > 1e-6 then -dz / dl * pad else 0, if dl > 1e-6 then dx / dl * pad else 0
		local x0, x1 = math.min(ax, ax + dx) - pad, math.max(ax, ax + dx) + pad
		local z0, z1 = math.min(az, az + dz) - pad, math.max(az, az + dz) + pad
		if own then
			-- (its edges running on past its ends round the outside of its bends)
			local past = 2 * pad
			x0, x1, z0, z1 = x0 - past, x1 + past, z0 - past, z1 + past
		end
		local worst, worstT = -math.huge, 0.5
		local first, last = window(v, v2)
		-- (its lean at each end, as a height at its right edge)
		local la, lb = 0, 0
		if banked then
			la, lb = leanAt(a, v - 1, v2) * pad, leanAt(b, v - 1, v2) * pad
		end
		for i = first, last do
			for _, ft in facesAt(i) do
				if ft.x1 >= x0 and ft.x0 <= x1 and ft.z1 >= z0 and ft.z0 <= z1 then
					for side = -1, 1, 2 do
						local ex0, ez0 = ax + sx * side, az + sz * side
						local t0, t1 = clipToFace(ft, ex0, ez0, dx, dz, if own then own[side][1] else nil, if own then own[side][2] else nil)
						if t0 <= t1 then
							for _, t in { t0, t1 } do
								local over = faceY(ft, ex0 + dx * t, ez0 + dz * t) - (ay + (by - ay) * t)
								if banked then
									over -= side * (la + (lb - la) * t)
								end
								if below then
									over = -over
								end
								if over <= Tuning.LEVEL_GAP and over > worst then
									worst, worstT = over, if own then math.clamp(t, 0, 1) else t
								end
							end
						end
					end
				end
			end
		end
		return worst, worstT
	end
	-- path vertices k1's and k2's points came from (k2's past the end on the closing run of a loop)
	local function spanOf(k1, k2)
		local v, v2 = finalFrom[k1], finalFrom[k2]
		return v, if v2 < v then v2 + segCount else v2
	end
	if adjusted then
		-- Each pass lifts a run's ends just enough to clear its worst point, mostly at the end nearest it, so the line
		-- climbs a staircase of overlapping pieces smoothly; the last pass lifts both ends evenly, which leaves
		-- every run clear. Lifting a point only ever raises the runs on either side of it, so after the first pass
		-- only the runs just lifted (which may have more points to clear) are checked again.
		local m = #final
		local check = {}
		for k = 1, if closed then m else m - 1 do
			table.insert(check, k)
		end
		for pass = 1, 5 do
			local again = {}
			for _, k in check do
				local k2 = k % m + 1
				local a, b = final[k], final[k2]
				local v, v2 = spanOf(k, k2)
				local over, t = worstDip(a, b, v, v2, nil, ownEdges(k))
				local need = over - Tuning.MARK_SINK
				if need > 1e-4 then
					local w = (1 - t) ^ 2 + t ^ 2
					local ua = if pass < 5 then need * (1 - t) / w else need
					local ub = if pass < 5 then need * t / w else need
					final[k], final[k2] = a + Vector3.new(0, ua, 0), b + Vector3.new(0, ub, 0)
					finalLift[k], finalLift[k2] = finalLift[k] + ua, finalLift[k2] + ub
					table.insert(again, k)
				end
			end
			if #again == 0 then
				break
			end
			check = again
		end
		-- a wide strip lies level across, so where the road falls away under one of its edges it would float there:
		-- it reaches down that far (from the gap a marking leaves under itself anyway)
		if width > 1 then
			for k = 1, if closed then m else m - 1 do
				local k2 = k % m + 1
				local v, v2 = spanOf(k, k2)
				local under = worstDip(final[k], final[k2], v, v2, true, ownEdges(k)) - (Tuning.MARK_H - Tuning.MARK_TOP)
				if under > 0 then
					finalLift[k], finalLift[k2] = math.max(finalLift[k], under), math.max(finalLift[k2], under)
				end
			end
		end
	end
	-- For pieces laid straight across several points of the line (dashes): how far the road stands above the
	-- straight chord from a to b, which runs from near point k1 to near point k2.
	local function chordDip(a, b, k1, k2)
		return (worstDip(a, b, spanOf(k1, k2)))
	end
	-- along[k] = distance along the centerline to point k (for cutting the line into pieces): its plan position
	-- projected onto the piece leaving its vertex, or the one arriving there if the point lies before the vertex.
	local cumLen = table.create(segCount + 1, 0)
	for i, sg in segs do
		cumLen[i + 1] = cumLen[i] + sg.len
	end
	local function proj(sg: any, w: any): number
		local f = Vector3.new(sg.d.X, 0, sg.d.Z)
		return if f.Magnitude > 1e-6 then w:Dot(f.Unit) / f.Magnitude else 0
	end
	local along: any = table.create(#final)
	for k, q in final do
		local v = finalFrom[k]
		local leaving: any = segs[v]
		local arriving: any = if v > 1 then segs[v - 1] elseif closed then segs[segCount] else nil
		local w = Vector3.new(q.X - path[v].X, 0, q.Z - path[v].Z)
		-- past an end cut along another road's edge, a line runs on beyond the end's square cross-section
		if leaving and (not arriving or proj(leaving, w) >= 0) then
			along[k] = cumLen[v] + math.clamp(proj(leaving, w), if leaving.startCut then -math.huge else 0, leaving.len)
		elseif arriving then
			along[k] = cumLen[v] + math.clamp(proj(arriving, w), -arriving.len, if arriving.endCut then math.huge else 0)
		else
			along[k] = cumLen[v]
		end
	end
	-- along.runs: where each run (point k to the next) starts and ends along the centerline, for cutting it exactly
	-- on a cross-section. A run from one vertex's points to the next one's is measured square to the piece it runs
	-- beside (per point, the inside corner of a bend would sit off by its setback on one of its two runs), lo..hi
	-- being that piece's stretch; other runs (round corners, connectors past a step) go by their points.
	local fm, length = #final, cumLen[segCount + 1]
	local rFrom: { number }, rTo: { number }, rLo: { number }, rHi: { number } = {}, {}, {}, {}
	for k = 1, if closed then fm else fm - 1 do
		local k2 = k % fm + 1
		local v, v2 = finalFrom[k], finalFrom[k2]
		local sg: any = segs[v]
		if sg and v2 == (if closed then v % segCount + 1 else v + 1) then
			local p0 = path[v]
			rFrom[k] = cumLen[v] + proj(sg, Vector3.new(final[k].X - p0.X, 0, final[k].Z - p0.Z))
			rTo[k] = cumLen[v] + proj(sg, Vector3.new(final[k2].X - p0.X, 0, final[k2].Z - p0.Z))
			rLo[k], rHi[k] = cumLen[v], cumLen[v + 1]
		else
			rFrom[k], rTo[k] = along[k], along[k2] + (if k2 < k then length else 0)
			rLo[k], rHi[k] = -math.huge, math.huge
		end
	end
	along.runs = { from = rFrom, to = rTo, lo = rLo, hi = rHi }
	return final, finalLift, adjusted, chordDip, along
end

return {
	heightOn = heightOn,
	makeFace = makeFace,
	faceOutside = faceOutside,
	faceY = faceY,
	pieceHeight = pieceHeight,
	surfaceTop = surfaceTop,
	offsetPath = offsetPath,
}
