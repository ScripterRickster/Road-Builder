--[[
	PlanGeometry: Plan geometry (the Plan2 table): cross products, where lines meet, triangulation and road edges. Many modules
	add to Plan2.
]]

local Config = require(script.Parent.Config)
local RoadContext = require(script.Parent.RoadContext)

local DEFAULTS = Config.DEFAULTS
local eachSegment = RoadContext.eachSegment
local flatUnit = RoadContext.flatUnit

-- Plan geometry (x / z), as one table (the script's main chunk has room for only so many locals): cross(a, b) = the cross
-- product of a and b; meet(p1, d1, p2, d2) = where lines p1 + d1 t and p2 + d2 u meet (nil if parallel); triangulate
-- and edge below; and what's laid round an intersection's corners: cornerBarrier and cornerRamp (see emitCorner).
local Plan2: any = {}
-- (an approach's bike lane designs, see roadJoins' turnOf)
Plan2.BIKE_DESIGNS = { "Conventional", "Separated", "Pocket", "Mixing Zone", "Protected Corner" }

-- The Crosswalk Path where roads meet at a junction (ap: one of its ways in, see junctionApproaches): the most elaborate
-- of theirs, the road running through's and every road's stopping at it there (Corner To Corner, then Follow
-- Intersection, then Straight Across), so its crosswalks and stop lines lie alike all round it, whichever road asked
-- for that, as each road meeting there lays them out.
local PATH_RANK = { ["Straight Across"] = 1, ["Follow Intersection"] = 2, ["Corner To Corner"] = 3 }
function Plan2.junctionPath(ap: any): string
	local best = DEFAULTS.CrosswalkPath
	local function consider(set: any)
		local path = (set and set.CrosswalkPath) or DEFAULTS.CrosswalkPath
		if (PATH_RANK[path] or 0) > (PATH_RANK[best] or 0) then
			best = path
		end
	end
	consider(ap.major.rec.settings)
	for _, a in ap.j.hubAps or { ap } do
		consider(a.minor.rec.settings)
	end
	return best
end
function Plan2.cross(a: any, b: any): number
	return a.X * b.Z - a.Z * b.X
end
function Plan2.meet(p1: any, d1: any, p2: any, d2: any): any
	local den = Plan2.cross(d1, d2)
	if math.abs(den) < 1e-9 then
		return nil
	end
	return p1 + d1 * (Plan2.cross(p2 - p1, d2) / den)
end

-- Triangles (plan points) covering simple polygon poly (plan points, either way round): a fan from its first point
-- where that sees all of it, else by clipping ears. (Any thinner than 0.005 studs are left out: no gap they'd fill
-- would show, and they'd only make slivers of parts.)
function Plan2.triangulate(poly: { any }): { any }
	local cross2 = Plan2.cross
	local pts: { any } = {}
	for _, q in poly do
		if #pts == 0 or (q - pts[#pts]).Magnitude > 1e-4 then
			table.insert(pts, q)
		end
	end
	if #pts > 1 and (pts[1] - pts[#pts]).Magnitude <= 1e-4 then
		table.remove(pts)
	end
	local tris: { any } = {}
	local function keep(a: any, b: any, c: any)
		local longest = math.max((b - a).Magnitude, (c - b).Magnitude, (a - c).Magnitude)
		if math.abs(cross2(b - a, c - a)) > 0.005 * longest then
			table.insert(tris, { a, b, c })
		end
	end
	local area = 0
	for i = 1, #pts do
		area += cross2(pts[i], pts[i % #pts + 1])
	end
	if #pts < 3 or math.abs(area) < 1e-6 then
		return tris
	end
	local sgn = if area > 0 then 1 else -1
	local fan = true
	for i = 2, #pts - 1 do
		if cross2(pts[i] - pts[1], pts[i + 1] - pts[1]) * sgn < -1e-7 then
			fan = false
		end
	end
	if fan then
		for i = 2, #pts - 1 do
			keep(pts[1], pts[i], pts[i + 1])
		end
		return tris
	end
	local idx: { number } = {}
	for i = 1, #pts do
		idx[i] = i
	end
	while #idx > 3 do
		local n, clipped = #idx, false
		for k = 1, n do
			local ia, ib, ic = idx[(k - 2) % n + 1], idx[k], idx[k % n + 1]
			local a, b, c = pts[ia], pts[ib], pts[ic]
			if cross2(b - a, c - b) * sgn > 1e-7 then
				local clear = true
				for _, w in idx do
					if w ~= ia and w ~= ib and w ~= ic then
						local q = pts[w]
						if cross2(b - a, q - a) * sgn >= -1e-7 and cross2(c - b, q - b) * sgn >= -1e-7
							and cross2(a - c, q - c) * sgn >= -1e-7
						then
							clear = false
							break
						end
					end
				end
				if clear then
					keep(a, b, c)
					table.remove(idx, k)
					clipped = true
					break
				end
			end
		end
		if not clipped then
			-- (only flat corners left: drop the flattest)
			local least, at = math.huge, 1
			for k = 1, n do
				local a, b, c = pts[idx[(k - 2) % n + 1]], pts[idx[k]], pts[idx[k % n + 1]]
				local turn = math.abs(cross2(b - a, c - b))
				if turn < least then
					least, at = turn, k
				end
			end
			table.remove(idx, at)
		end
	end
	keep(pts[idx[1]], pts[idx[2]], pts[idx[3]])
	return tris
end

-- Road ctx's edge on `side` between distances lo and hi along it: the plan polyline its pieces' edges make, mitred at
-- each joint as they meet there ({ p, s = distance along the road }), or nil round a sharp corner.
function Plan2.edge(ctx: any, side: number, lo: number, hi: number): { any }?
	local cross2, lineMeet = Plan2.cross, Plan2.meet
	local off = side * ctx.W / 2
	local pts: { any } = {}
	local prev: any = nil
	local sharp = false
	eachSegment(ctx.hp, lo, hi, function(i: number, t0: number, t1: number, s0: number)
		local sg = ctx.pd.segs[i]
		local r, d = Vector3.new(sg.r.X, 0, sg.r.Z), flatUnit(sg.d)
		local a, b = sg.a + sg.d * t0, sg.a + sg.d * t1
		local pa = Vector3.new(a.X, 0, a.Z) + r * off
		local pb = Vector3.new(b.X, 0, b.Z) + r * off
		if prev then
			if d:Dot(prev.d) < math.cos(math.rad(45)) then
				sharp = true
			end
			local hit = if math.abs(cross2(prev.d, d)) > 1e-6 then lineMeet(prev.p, prev.d, pa, d) else nil
			pts[#pts] = { p = hit or pa, s = s0 + t0 }
		else
			table.insert(pts, { p = pa, s = s0 + t0 })
		end
		table.insert(pts, { p = pb, s = s0 + t1 })
		prev = { p = pa, d = d }
	end)
	if sharp or #pts < 2 then
		return nil
	end
	return pts
end

return {
	Plan2 = Plan2,
}
