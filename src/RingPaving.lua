--[[
	RingPaving: Roundabouts: the Ring table, and paving a ring as one slab (Ring.outline, Ring.pave). Roundabouts and
	Junctions add the rest of it.
]]

local Emit = require(script.Parent.Emit)

local emitStrip = Emit.emitStrip
local emitRightWedge = Emit.emitRightWedge

-- Roundabouts: a ring road (rec.roundabout) round a central island, one way, its traffic going round it counterclockwise
-- seen from above (keeping right, round to the right of the island). Its waypoints are a regular polygon at one height;
-- roads crossing it or ending on it join it as entries (see roadJunctions), each a T on its outside.
local Ring: any = {}

-- The polygon `off` studs out to the right (the outside of a loop running counterclockwise) of a closed path's pieces,
-- its corners on the bisector of each bend (as the road's own edge runs round them).
function Ring.outline(path: any, segs: any, off: number): { any }
	local n = #segs
	local poly = table.create(n)
	for v = 1, n do
		local a, b = segs[if v > 1 then v - 1 else n], segs[v]
		local rb = Vector3.new(b.r.X, 0, b.r.Z).Unit
		local m = Vector3.new(a.r.X + b.r.X, 0, a.r.Z + b.r.Z)
		m = if m.Magnitude > 1e-6 then m.Unit else rb
		poly[v] = path[v] + m * (off / math.max(m:Dot(rb), 0.2))
	end
	return poly
end

-- Paves convex polygon poly (its corners at one height, in order) with strips along X between the heights in Z its
-- corners lie at: in each, a box (one box over strips running on as wide) and a right wedge each side for the edges
-- slanting across it, `thickness` deep below the polygon (boxes from boxSrc, see emitStrip; wedges cloned from
-- wedgeBase). Returns the parts made. along (a unit way in plan; optional): the strips run along that instead of X - toward a corner
-- of a ring turned some way, so they're half as many, its corners at the same heights across it in pairs.
function Ring.pave(parent: any, boxSrc: any, wedgeBase: any, poly: { any }, thickness: number, name: string, along: any?): number
	local y = poly[1].Y
	local first, u, v = poly[1], along, nil :: any
	if u then
		v = Vector3.new(-u.Z, 0, u.X)
		local turned = table.create(#poly)
		for i, p in poly do
			turned[i] = Vector3.new((p - first):Dot(u), y, (p - first):Dot(v))
		end
		poly = turned
	end
	local zs = {}
	for _, p in poly do
		table.insert(zs, p.Z)
	end
	table.sort(zs)
	local levels = {}
	for _, z in zs do
		if #levels == 0 or z - levels[#levels] > 1e-3 then
			table.insert(levels, z)
		end
	end
	-- (where it runs across at z: from x = lo to hi)
	local function span(z: number): (number, number)
		local lo, hi = math.huge, -math.huge
		for i, a in poly do
			local b = poly[i % #poly + 1]
			local dz = b.Z - a.Z
			if math.abs(a.Z - z) <= 1e-3 then
				lo, hi = math.min(lo, a.X), math.max(hi, a.X)
			elseif math.abs(dz) > 1e-9 and (a.Z - z) * (b.Z - z) < 0 then
				local x = a.X + (b.X - a.X) * (z - a.Z) / dz
				lo, hi = math.min(lo, x), math.max(hi, x)
			end
		end
		return lo, hi
	end
	local function P(x: number, z: number): any
		if u then
			local p = first + u * x + v * z
			return Vector3.new(p.X, y, p.Z)
		end
		return Vector3.new(x, y, z)
	end
	local made = 0
	-- (a box running on over strips where the polygon is as wide, as across its middle when a corner lies there)
	local box: any = nil
	local function flush()
		if box then
			made += emitStrip(parent, boxSrc, P(box[1], (box[3] + box[4]) / 2), P(box[2], (box[3] + box[4]) / 2), box[4] - box[3],
				thickness, 0, name)
			box = nil
		end
	end
	for i = 1, #levels - 1 do
		local z0, z1 = levels[i], levels[i + 1]
		local l0, r0 = span(z0)
		local l1, r1 = span(z1)
		local bl, br = math.max(l0, l1), math.min(r0, r1)
		if br - bl > 1e-3 then
			if box and math.abs(box[1] - bl) < 1e-4 and math.abs(box[2] - br) < 1e-4 and math.abs(box[4] - z0) < 1e-4 then
				box[4] = z1
			else
				flush()
				box = { bl, br, z0, z1 }
			end
		else
			flush()
		end
		if math.abs(l0 - l1) > 1e-3 then
			made += if l0 < l1
				then emitRightWedge(parent, wedgeBase, P(bl, z0), P(l0, z0), P(bl, z1), thickness, name)
				else emitRightWedge(parent, wedgeBase, P(bl, z1), P(l1, z1), P(bl, z0), thickness, name)
		end
		if math.abs(r0 - r1) > 1e-3 then
			made += if r0 > r1
				then emitRightWedge(parent, wedgeBase, P(br, z0), P(r0, z0), P(br, z1), thickness, name)
				else emitRightWedge(parent, wedgeBase, P(br, z1), P(r1, z1), P(br, z0), thickness, name)
		end
	end
	flush()
	return made
end

return {
	Ring = Ring,
}
