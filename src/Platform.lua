--[[
	Platform: The platform slab under a road (emitPlatform).
]]

local Config = require(script.Parent.Config)
local OffsetPath = require(script.Parent.OffsetPath)
local Emit = require(script.Parent.Emit)
local Barrier = require(script.Parent.Barrier)

local S = Config.S
local makeFace = OffsetPath.makeFace
local faceOutside = OffsetPath.faceOutside
local faceY = OffsetPath.faceY
local offsetPath = OffsetPath.offsetPath
local emitStrip = Emit.emitStrip
local emitRightWedge = Emit.emitRightWedge
local emitTriangle = Emit.emitTriangle
local splitLine = Emit.splitLine
local emitBarrier = Barrier.emitBarrier
local Tuning = Config.Tuning

-- Triangle t (3 points) moved `by` along its normal, downward: a road piece's top on its bottom face.
local function lowerTriangle(t: any, by: number): (any, any, any)
	local n = (t[2] - t[1]):Cross(t[3] - t[1])
	if n.Magnitude < 1e-9 then
		return t[1], t[2], t[3]
	end
	n = n.Unit * (if n.Y > 0 then -by else by)
	return t[1] + n, t[2] + n, t[3] + n
end

-- How far a platform's top reaches up into the road's slab when its bottom is raised by base: less than
-- platformOverlap() on a thin road, so it stays under the road's surface (with the levels overlapping runs take).
local function platformRise(pf: any, base: number): number
	return math.min(pf.overlap(), S.Thickness - base - Tuning.LEVEL_STEP - 0.03)
end

-- The Platform under a Generated road (pd laid out by roadSurface, with its roundAt and corner cylinders): a slab from
-- the outer edge of the road (or its sidewalk, where walkOn(side)) on one side to the other's, past them by the
-- Overhang, its bottom Platform Depth below the road's. pf = its makers (see prepareSources). opts.platformBase =
-- studs its bottom is raised by (a ramp's, where it starts over its road's; a road's ending on another's: their
-- bottoms never lie in one plane); opts.platformMouths[side] = centerline ranges where another road with a platform
-- meets that edge (see below).
-- On a road of boxes it is one box per straight run of road (see platformTemplate), under the road's own and
-- overlapping at bends as they do, its top up into the road's slab (flush with the road's edges, a hair in, so its
-- sides don't lie in theirs; where another road meets that edge, a strip along it bridges that hair to the other
-- road's platform, which ends on the edge). Boxes can't follow a road twisting through climbing bends, though (its
-- cross-section level along the bisector at each joint, twisting between: a level box strays from it, mitred to meet
-- the next one round the outside of a turn it overshoots on the inside over road a joint lower, and the bottoms of two
-- that overlap there cross at a slant, flickering along the line where they meet), nor its sharp corners (cut square,
-- round or bevelled, where a mitred box pokes out past them) or an end cut along another road's edge. So on such a
-- road the platform is the road's own pieces again, each lowered by its thickness (its top on the road's bottom,
-- exactly), with a strip along each edge out under a sidewalk and the overhang. flare (optional): where the road
-- widens to meet a wider one (see buildGenerated: its flares, their triangles and taper), the platform widens with it.
-- Returns the part count.
local function emitPlatform(parent: any, pd: any, roundAt: any, corners: any, pf: any, walkOn: any, opts: any, flare: any?): number
	local path, segs, closed = pd.path, pd.segs, pd.closed
	local T, halfW = S.Thickness, S.Width / 2
	local depth = math.max(S.PlatformDepth, 0.05)
	local base = opts.platformBase or 0
	local rise = platformRise(pf, base)
	-- (where the road carries on into another, end to end: running right to that end, to meet its platform)
	local flush: any = if opts.linkStart or opts.linkFinish
		then {
			flushStart = opts.linkStart,
			flushFinish = opts.linkFinish,
			followStart = opts.followStart,
			followFinish = opts.followFinish,
		}
		else nil
	-- how far past the road's edge on side it reaches: out under a sidewalk and the overhang (flush with the outer
	-- edge: a hair in from it, so their sides don't lie in one plane)
	local function band(side: number): number
		local walk = if walkOn(side) then S.SidewalkWidth else 0
		return walk + (if math.abs(S.PlatformOverhang) < 0.05 then -0.05 else S.PlatformOverhang)
	end
	local total = 0
	for _, sg in segs do
		total += sg.len
	end
	-- Where a ramp leaves or joins it beside it, opts.platformGaps[side] = centerline ranges where it reaches no further
	-- out than each one's `out` past the edge (see rampOpenings): as ranges for splitLine, none overlapping, each styled
	-- "left|right" with how far each side reaches there (the least of the ranges there, or the band); nil where none.
	local function cuts(): any
		local gaps = opts.platformGaps
		if not gaps or not ((gaps[1] and #gaps[1] > 0) or (gaps[-1] and #gaps[-1] > 0)) then
			return nil
		end
		local function inside(x: number, r: any): boolean
			if closed and total > 0 and r[2] - r[1] < total then
				return (x - r[1]) % total <= r[2] - r[1]
			end
			return x >= r[1] and x <= r[2]
		end
		local function reach(side: number, x: number): number
			local out = band(side)
			for _, r in gaps[side] or {} do
				if inside(x, r) then
					out = math.min(out, r.out or -0.05)
				end
			end
			return out
		end
		local marks = { 0, total }
		for _, side in { 1, -1 } do
			for _, r in gaps[side] or {} do
				for _, s in { r[1], r[2] } do
					local x = if closed and total > 0 then s % total else s
					if x > 0 and x < total then
						table.insert(marks, x)
					end
				end
			end
		end
		table.sort(marks)
		local ranges = {}
		for i = 1, #marks - 1 do
			local a, b = marks[i], marks[i + 1]
			if b - a > 1e-3 then
				local l, r = reach(-1, (a + b) / 2), reach(1, (a + b) / 2)
				if l < band(-1) - 1e-6 or r < band(1) - 1e-6 then
					table.insert(ranges, { a, b, string.format("%.4f|%.4f", l, r) })
				end
			end
		end
		return if #ranges > 0 then ranges else nil
	end
	local follow = next(roundAt) ~= nil or next(if closed then {} else pd.ends or {}) ~= nil
	for _, sg in segs do
		if sg.faces then
			follow = true
			break
		end
	end
	-- (and where it widens into added turn lanes: under their pavement too, see buildGenerated)
	for _, fl in (if flare then flare.flares else {}) do
		follow = follow or fl.bay ~= nil
	end
	if not follow then
		local lo, hi = -math.max(halfW + band(-1), 0.25), math.max(halfW + band(1), 0.25)
		local mid = (lo + hi) / 2
		local made = 0
		local cutRanges = cuts()
		if cutRanges then
			-- (in pieces, each out as far as it reaches there, the line's ends carrying on as it does)
			local poly, lift, _, _, at = offsetPath(path, segs, closed, roundAt, mid, halfW, hi - lo)
			for _, pc in splitLine(poly, lift, at, closed, total, "Solid", cutRanges) or {} do
				local l2, h2 = lo, hi
				local a, b = pc.style:match("^(.-)|(.-)$")
				if a and b then
					l2, h2 = -math.max(halfW + tonumber(a), 0.25), math.max(halfW + tonumber(b), 0.25)
				end
				local ends: any = nil
				if flush and not closed then
					ends = {}
					if (pc.poly[1] - poly[1]).Magnitude < 1e-3 then
						ends.flushStart, ends.followStart = flush.flushStart, flush.followStart
					end
					if (pc.poly[#pc.poly] - poly[#poly]).Magnitude < 1e-3 then
						ends.flushFinish, ends.followFinish = flush.flushFinish, flush.followFinish
					end
				end
				made += emitBarrier(parent, pf.template(l2 - mid, h2 - mid, rise), pc.poly, table.create(#pc.poly, 0), false,
					false, ends, base)
			end
		else
			-- along the centerline, or set out to its middle
			local line: { any } = if math.abs(mid) > 1e-6
				then (offsetPath(path, segs, closed, roundAt, mid, halfW, hi - lo))
				else table.clone(path)
			made = emitBarrier(parent, pf.template(lo - mid, hi - mid, rise), line, table.create(#line, 0), closed, false, flush, base)
		end
		-- where the road widens (see flare), a wedge each side out past the slab under what widens, its top in the slab's
		-- plane and its bottom a hair under the slab's
		if flare then
			local wedge, slab = pf.part("Wedge"), { base = pf.part(), tile = 0 }
			local top, thick = rise - T + base, rise + depth + 0.01
			for _, fl in flare.flares do
				for _, side in (if fl.delta and fl.delta > 0 and fl.pieces then { 1, -1 } else {}) do
					local function P(pc: any, t: number, l: number): any
						return pc.near + pc.into * (t - pc.tA) + pc.sg.r * (side * l) + pc.sg.u * top
					end
					flare.widen(fl.pieces, fl.delta, fl.hold or 0, fl.len, 0, halfW + band(side), side, function(pc: any, x0: number, x1: number, l0: number, l1: number)
						local mid = pc.sg.r * (side * (l0 + l1) / 2)
						made += emitStrip(parent, slab, pc.near + pc.into * (x0 - pc.tA) + mid, pc.near + pc.into * (x1 - pc.tA) + mid,
							l1 - l0, thick, top, "Platform", pc.sg.u)
					end, function(pc: any, f: any, p: any, q: any)
						made += emitRightWedge(parent, wedge, P(pc, f[1], f[2]), P(pc, p[1], p[2]), P(pc, q[1], q[2]), thick, "Platform")
					end)
				end
			end
		end
		-- where another road ends on an edge it stands in from, a strip along that edge reaches from inside it to a hair
		-- past the edge, under that road's end (and its corners), bridging to its platform; its bottom between theirs
		for _, side in { 1, -1 } do
			local mouths: any = opts.platformMouths and opts.platformMouths[side]
			local b = band(side)
			if mouths and #mouths > 0 and b < 0.02 then
				local poly, lift, _, _, at = offsetPath(path, segs, closed, roundAt, side * halfW, halfW, 0.05)
				local ranges = {}
				for _, r in mouths do
					table.insert(ranges, { r[1], r[2], "Solid" })
				end
				local strip = pf.template(b - 0.1, 0.06, platformRise(pf, base + 0.025))
				for _, pc in splitLine(poly, lift, at, closed, total, "Gap", ranges) or {} do
					made += emitBarrier(parent, strip, pc.poly, table.create(#pc.poly, 0), false, side < 0, nil, base + 0.025)
				end
			end
		end
		return made
	end

	-- the road's own pieces again, lowered by their thickness along their own up (each top on the road's bottom), and
	-- their bottoms Platform Depth further down (less the base)
	local height = math.max(depth - base, 0.05)
	local flatSrc = { base = pf.part(), tile = 0 }
	local wedge = pf.part("Wedge")
	local function lowered(t: any): (any, any, any)
		return lowerTriangle(t, T)
	end
	-- Copies lowered along their own up part under a fold that rises into the next piece (a valley), opening a slot
	-- that widens all the way down; so each triangle's copy grows across such an edge, to where the fold's bisector
	-- crosses its bottom (D under the road's top), meeting the next copy grown likewise, or (next to a piece whose copy
	-- doesn't grow: a box) on far enough to close the slot by itself. The road's tops in
	-- plan, to look across an edge for the next piece:
	local D = T + height + 0.01
	local tops: { any } = {}
	local function addTop(sg: any, pts: any, normal: any?, grows: boolean)
		local n = normal or (pts[2] - pts[1]):Cross(pts[3] - pts[1])
		if n.Magnitude > 1e-9 then
			local f = makeFace(sg, pts, pts[1], if n.Y < 0 then -n.Unit else n.Unit)
			if f then
				f.grows = grows
				table.insert(tops, f)
			end
		end
	end
	for _, sg in segs do
		if sg.tri then
			for _, t in sg.tri do
				addTop(sg, t, nil, true)
			end
		else
			local up, half = sg.u * sg.raise, sg.r * halfW
			local a, b = sg.a - sg.d * sg.e0 + up, sg.b + sg.d * sg.e1 + up
			addTop(sg, { a - half, b - half, b + half, a + half }, sg.u, false)
			-- (the wedges filling out a bend, and their copies, grow like triangles')
			for _, t in sg.fillers or {} do
				addTop(sg, t, nil, true)
			end
			for _, t in sg.fans or {} do
				addTop(sg, t, nil, true)
			end
		end
	end
	-- the highest top over plan point q within 0.5 of height y, and whether its copy grows
	local function topNear(q: any, y: number): (number?, boolean)
		local best: number?, grows = nil, false
		for _, f in tops do
			if q.X >= f.x0 - 1e-6 and q.X <= f.x1 + 1e-6 and q.Z >= f.z0 - 1e-6 and q.Z <= f.z1 + 1e-6
				and faceOutside(f, q.X, q.Z) <= 1e-6
			then
				local h = faceY(f, q.X, q.Z)
				if math.abs(h - y) <= 0.5 and (best == nil or h > best) then
					best, grows = h, f.grows
				end
			end
		end
		return best, grows
	end
	local function grown(t: any): any
		local n = (t[2] - t[1]):Cross(t[3] - t[1])
		if n.Magnitude < 1e-9 then
			return t
		end
		n = n.Unit
		-- edge k runs between the corners other than k; out[k] points across it, away from corner k
		local by, out, dirs = { 0, 0, 0 }, {}, {}
		local grows = false
		for k = 1, 3 do
			local p, q = t[k % 3 + 1], t[(k + 1) % 3 + 1]
			local dir = q - p
			dirs[k] = if dir.Magnitude > 1e-9 then dir.Unit else Vector3.zero
			local o = dirs[k]:Cross(n)
			out[k] = if o:Dot(t[k] - p) > 0 then -o else o
			if dir.Magnitude > 1e-4 then
				local mid = (p + q) / 2
				local slope, nextGrows = 0, false
				for _, step in { 0.05, 0.3 } do
					local x = mid + out[k] * step
					local h, g = topNear(x, x.Y)
					if not h then
						-- (right across it: the road's edge)
						break
					end
					if step == 0.05 then
						nextGrows = g
					end
					slope = math.max(slope, (h - x.Y) / step)
				end
				if slope > 1e-4 then
					local bend = math.atan(slope)
					by[k] = math.min(if nextGrows then D * math.tan(bend / 2) else 1.1 * D * math.sin(bend), D) + 0.005
					grows = true
				end
			end
		end
		if not grows then
			return t
		end
		-- each corner where the lines of its two edges, moved out, meet (a very sharp one kept near)
		local cap = 4 * math.max(by[1], by[2], by[3])
		local res = table.create(3)
		for k = 1, 3 do
			local i, j = k % 3 + 1, (k + 1) % 3 + 1
			local pi, pj = t[(i % 3) + 1] + out[i] * by[i], t[(j % 3) + 1] + out[j] * by[j]
			local c = dirs[i]:Cross(dirs[j])
			local den = c:Dot(c)
			local v = t[k]
			if den > 1e-10 then
				v = pi + dirs[i] * ((pj - pi):Cross(dirs[j]):Dot(c) / den)
			end
			local move = v - t[k]
			res[k] = if move.Magnitude > cap then t[k] + move.Unit * cap else v
		end
		return res
	end
	local made = 0
	-- (neighbouring triangles' bottoms overlap a little under a fold that rises: every other one reaches a hair
	-- deeper, so they cross clear of where they overlap instead of flickering there)
	local odd = false
	local function deep(): number
		odd = not odd
		return height + (if odd then 0.01 else 0)
	end
	-- How far box piece i's copy runs on past its end (atEnd) or start: as the road's own, except at a dip straight on in
	-- plan, where those only close the road's own thickness under the joint (see dipReach). Its copy reaches T + height
	-- under the road's top, and closes all of that: with the next piece's copy, both running on, where that is a box
	-- too; by itself where the next is triangles (which can't run on).
	local segCount, nPath = #segs, #path
	local function onward(i: number, atEnd: boolean): number
		local sg = segs[i]
		local own: number = if atEnd then sg.e1 else sg.e0
		local j: number? = if atEnd
			then (if i < segCount then i + 1 elseif closed then 1 else nil)
			else (if i > 1 then i - 1 elseif closed then segCount else nil)
		if not j or math.abs(pd.turn[if atEnd then i % nPath + 1 else i] or 0) >= 1e-3 then
			return own
		end
		local s1: any, s2: any = if atEnd then sg else segs[j], if atEnd then segs[j] else sg
		if s2.d.Y <= s1.d.Y + 1e-6 then
			return own
		end
		local bend = math.acos(math.clamp(s1.d:Dot(s2.d), -1, 1))
		local D = T + height + 0.01
		return math.max(own, if segs[j].tri then 1.1 * D * math.sin(bend) else D * math.tan(bend / 2))
	end
	for i, sg in segs do
		if sg.tri then
			for _, t in sg.tri do
				local a, b, c = lowered(grown(t))
				made += emitTriangle(parent, wedge, a, b, c, deep(), "Platform")
			end
		else
			made += emitStrip(parent, flatSrc, sg.a - sg.d * onward(i, false), sg.b + sg.d * onward(i, true), S.Width, height,
				sg.raise - T, "Platform")
			for _, t in sg.fillers or {} do
				local a, b, c = lowered(grown(t))
				made += emitRightWedge(parent, wedge, a, b, c, deep(), "Platform")
			end
			for _, t in sg.fans or {} do
				local a, b, c = lowered(grown(t))
				made += emitTriangle(parent, wedge, a, b, c, deep(), "Platform")
			end
		end
	end
	for _, t in if flare then flare.tris else {} do
		local a, b, c = lowered(t)
		made += emitRightWedge(parent, wedge, a, b, c, deep(), "Platform")
	end
	for _, c in corners do
		local p = pf.part("Cylinder")
		p.Size = Vector3.new(height, S.Width, S.Width)
		local side = (c.r - c.u * c.r:Dot(c.u)).Unit
		-- (right under the road's corner cylinder)
		local top = c.top - T
		p.CFrame = CFrame.fromMatrix(c.pos + c.u * (top - height / 2), c.u, side)
		p.Parent = parent
		made += 1
	end
	-- out under a sidewalk and the overhang: a strip along each edge (flush with a sidewalk's outer side, a hair in from
	-- it, so the two don't lie in one plane), reaching in under the road a little too (where the road's pieces lean
	-- across on a climbing bend, its edge leans with them, off the strip's straight side), its bottom a hair over the
	-- copies' so they never lie in one plane
	for _, side in { 1, -1 } do
		local walk = if walkOn(side) then S.SidewalkWidth else 0
		local w = walk + (if walk > 0 and math.abs(S.PlatformOverhang) < 0.05 then -0.05 else S.PlatformOverhang)
		if w > 0.05 then
			local edge, edgeLift, _, _, at = offsetPath(path, segs, closed, roundAt, side * halfW, halfW, 0.05)
			local joins: any = flush
			if flare then
				-- (out with the road's edge where it widens: cut along the joint where the other road has a platform too)
				local _, heads = flare.taper(edge, edgeLift, at, nil, function(fl: any): (number, boolean)
					if fl.bay then
						return side * fl.bay.w[side], false
					end
					return side * fl.delta, fl.m.platform == true
				end)
				if flush and (heads.start or heads.finish) then
					joins = table.clone(flush)
					joins.start = if flush.flushStart then heads.start else nil
					joins.finish = if flush.flushFinish then heads.finish else nil
				end
			end
			local under = math.min(1, halfW / 2)
			-- (where a ramp leaves or joins it, no further out than the range there says: see cuts)
			local ranges: { any } = {}
			for _, r in (opts.platformGaps and opts.platformGaps[side]) or {} do
				table.insert(ranges, { r[1], r[2], string.format("%.4f", math.min(r.out or -0.05, w)) })
			end
			local pieces = if #ranges > 0 then splitLine(edge, edgeLift, at, closed, total, "Solid", ranges) else nil
			if pieces then
				for _, pc in pieces do
					local w2 = if pc.style == "Solid" then w else tonumber(pc.style) or w
					if w2 > 0.05 then
						made += emitBarrier(parent, pf.edge(w2, platformRise(pf, base + 0.005), under), pc.poly,
							table.create(#pc.poly, 0), false, side < 0, nil, base + 0.005)
					end
				end
			else
				made += emitBarrier(parent, pf.edge(w, platformRise(pf, base + 0.005), under), edge, table.create(#edge, 0), closed,
					side < 0, joins, base + 0.005)
			end
		end
	end
	return made
end

return {
	lowerTriangle = lowerTriangle,
	platformRise = platformRise,
	emitPlatform = emitPlatform,
}
