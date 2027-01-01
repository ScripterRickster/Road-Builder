--[[
	LaneEnds: Wide paint along a road (bike, transit, HOV and emergency lanes, parking) brought right up to a level crossing,
	however slanted the track lies across it. Each strip stops square where the first of its width would meet the crossing's
	paving (LaneEnds.cut); what's left between there and the paving is laid on the road as triangles, cut along the paving's
	edge (LaneEnds.fill). The ranges these take are the road's openings (see Emit.splitLine), a crossing's carrying what's
	known of its paving (see Crossings.openings). And what stands along a road kept out from under the arms of a crossing's gates: its
	barriers (LaneEnds.forGates) and its posts (LaneEnds.underGate).
]]

local Emit = require(script.Parent.Emit)
local Config = require(script.Parent.Config)

local Tuning = Config.Tuning
local emitTriangle = Emit.emitTriangle
local sectionPoint = Emit.sectionPoint
local splitLine = Emit.splitLine

local LaneEnds: any = {}

-- how far off the paving paint stops; how wide a strip of it follows the edge of paving that curves straight across; the
-- least of a piece worth laying (square studs)
local CLEAR, STRAIGHT, SPECK = 0.03, 5, 0.01
LaneEnds.CLEAR = CLEAR
-- the least of a barrier worth keeping between a gate and where it's open already
local STUB = 10

-- `gaps` of a barrier standing lo to hi out from the road's middle (ranges, see Emit.splitLine: nil for none), open too where the gates at
-- its crossings (gates: see Crossings.openings) reach over it: a little either side of each, and all the way to the next gap where that
-- would leave no more than a stub of it. The same list where none does.
function LaneEnds.forGates(gaps: any, gates: any, lo: number, hi: number): any
	local out: any = nil
	for _, g in gates or {} do
		if hi > g.lo and lo < g.hi then
			local a, b = g[1], g[2]
			for _, r in gaps or {} do
				if r[1] >= b and r[1] - b < STUB then
					b = r[1] + 0.01
				elseif r[2] <= a and a - r[2] < STUB then
					a = r[2] - 0.01
				end
			end
			out = out or table.clone(gaps or {})
			table.insert(out, { a, b, "Gap" })
		end
	end
	return out or gaps
end

-- Whether a post standing at p would be in the way of one of `gates`' arms.
function LaneEnds.underGate(gates: any, p: any): boolean
	for _, g in gates or {} do
		local v = Vector3.new(g.b.X - g.a.X, 0, g.b.Z - g.a.Z)
		local from = Vector3.new(p.X - g.a.X, 0, p.Z - g.a.Z)
		if (from - v * math.clamp(from:Dot(v) / math.max(v:Dot(v), 1e-9), 0, 1)).Magnitude < g.room then
			return true
		end
	end
	return false
end

-- `ranges` as a strip reaching from lo to hi across the road (out to its right) is to be cut by: a crossing's where the
-- first and the last of its width meet its paving. The same list where there's no crossing.
function LaneEnds.cut(ranges: any, lo: number, hi: number): any
	local out: any = nil
	for k, r in ranges or {} do
		if r.past then
			out = out or table.clone(ranges)
			local a, b = math.huge, -math.huge
			for i = 0, 4 do
				local first, last = r.edges(lo + (hi - lo) * i / 4)
				a, b = math.min(a, first), math.max(b, last)
			end
			out[k] = { r.trim(r.s + a - CLEAR / r.sin, 1), r.trim(r.s + b + CLEAR / r.sin, -1), "Gap", crossing = true, paved = r }
		end
	end
	return out or ranges
end

-- The part of `polygon` where `past` (a plan point's: how far it lies on the side to keep) is more than CLEAR.
local function clipped(polygon: { any }, past: (any) -> number): { any }
	local out = {}
	local n = #polygon
	local far = table.create(n)
	for i, p in polygon do
		far[i] = past(p) - CLEAR
	end
	for i, p in polygon do
		local j = i % n + 1
		local a, b = far[i], far[j]
		if a >= 0 then
			table.insert(out, p)
		end
		if (a >= 0) ~= (b >= 0) then
			-- (the paving's edge may curve: closer in from where it would lie were it straight)
			local q = polygon[j]
			local t0, t1, f0, f1 = 0, 1, a, b
			local t = 0
			for _ = 1, 4 do
				t = t0 + (t1 - t0) * f0 / (f0 - f1)
				local f = past(p:Lerp(q, t)) - CLEAR
				if math.abs(f) < 1e-3 then
					break
				elseif (f >= 0) == (f0 >= 0) then
					t0, f0 = t, f
				else
					t1, f1 = t, f
				end
			end
			table.insert(out, p:Lerp(q, t))
		end
	end
	return out
end

-- Lays polygon (convex, its corners in 3D) as triangles, `thick` deep: from the corner that makes the fewest wedges.
local function lay(parent: any, wedge: any, polygon: { any }, thick: number, name: string): number
	local pts = {}
	for _, p in polygon do
		if #pts == 0 or (p - pts[#pts]).Magnitude > 0.01 then
			table.insert(pts, p)
		end
	end
	while #pts > 1 and (pts[1] - pts[#pts]).Magnitude <= 0.01 do
		table.remove(pts)
	end
	local n = #pts
	local area = 0
	for i = 2, n - 1 do
		area += (pts[i] - pts[1]):Cross(pts[i + 1] - pts[1]).Magnitude / 2
	end
	if n < 3 or area < SPECK then
		return 0
	end
	local function right(a: any, b: any, c: any): boolean
		for _, t in { { a, b, c }, { b, c, a }, { c, a, b } } do
			local u, v = t[2] - t[1], t[3] - t[1]
			if math.abs(u:Dot(v)) < 1e-5 * u.Magnitude * v.Magnitude then
				return true
			end
		end
		return false
	end
	local best, least = 1, math.huge
	for s = 1, n do
		local count = 0
		for k = 1, n - 2 do
			count += if right(pts[s], pts[(s + k - 1) % n + 1], pts[(s + k) % n + 1]) then 1 else 2
		end
		if count < least then
			best, least = s, count
		end
	end
	local made = 0
	for k = 1, n - 2 do
		made += emitTriangle(parent, wedge, pts[best], pts[(best + k - 1) % n + 1], pts[(best + k) % n + 1], thick, name)
	end
	return made
end

-- Lays what a strip cut by `ranges` (see cut) leaves bare up to each crossing's paving, into parent: the strip `width` wide
-- in src's look along line = { poly, lift, at, closed, total } (its middle: see OffsetPath.offsetPath), its top `top` over the
-- road, its parts named name. Returns the part count.
function LaneEnds.fill(parent: any, src: any, line: any, width: number, top: number, name: string, ranges: any): number
	local zones: { any } = {}
	for _, r in ranges or {} do
		if r.paved then
			table.insert(zones, { from = r[1], to = r[2], list = { r.paved } })
		end
	end
	if #zones == 0 or (src.tile or 0) ~= 0 or src.faceUp or not Emit.plainBlock(src.base) then
		return 0
	end
	table.sort(zones, function(a: any, b: any): boolean
		return a.from < b.from
	end)
	-- (those running into one another, tracks side by side, together)
	local joined: { any } = {}
	for _, z in zones do
		local last = joined[#joined]
		if last and z.from <= last.to then
			last.to = math.max(last.to, z.to)
			table.insert(last.list, z.list[1])
		else
			table.insert(joined, z)
		end
	end
	local wedge = Emit.wedgeOf(src.base)
	local made = 0
	for _, z in joined do
		table.sort(z.list, function(a: any, b: any): boolean
			return a.s < b.s
		end)
		local n = 1
		for _, r in z.list do
			n = if r.straight then n else math.max(math.ceil(width / STRAIGHT), 1)
		end
		-- (its stretch of the strip, but what else opens there)
		local gaps: { any } = {}
		for _, r in ranges do
			if not r.paved then
				table.insert(gaps, r)
			end
		end
		if line.closed then
			table.insert(gaps, { z.to, z.from + line.total, "Gap" })
		else
			table.insert(gaps, { -1e9, z.from, "Gap" })
			table.insert(gaps, { z.to, 1e9, "Gap" })
		end
		for _, pc in splitLine(line.poly, line.lift, line.at, line.closed, line.total, "Solid", gaps) or {} do
			local pts = pc.poly
			local dirs = {}
			for i = 1, #pts - 1 do
				local v = pts[i + 1] - pts[i]
				dirs[i] = if v.Magnitude > 1e-4 then v.Unit else false
			end
			for i, d in if pc.style == "Solid" then dirs else {} do
				if not d then
					continue
				end
				local function section(p: any, other: any): (any, any)
					return sectionPoint(p, d, other or nil, -width / 2, top), sectionPoint(p, d, other or nil, width / 2, top)
				end
				local a0, a1 = section(pts[i], dirs[i - 1])
				local b0, b1 = section(pts[i + 1], dirs[i + 1])
				local thick = Emit.deepOf(top, math.max(pc.lift[i], pc.lift[i + 1]))
				for j = 1, n do
					local f, g = (j - 1) / n, j / n
					local quad = { a0:Lerp(a1, f), a0:Lerp(a1, g), b0:Lerp(b1, g), b0:Lerp(b1, f) }
					-- (before the first crossing's paving, between each one's and the next one's, and past the last one's)
					for k = 0, #z.list do
						local piece = quad
						local behind, ahead = z.list[k], z.list[k + 1]
						if behind then
							piece = clipped(piece, function(q: any): number
								return behind.past(q, 1)
							end)
						end
						if ahead and #piece >= 3 then
							piece = clipped(piece, function(q: any): number
								return ahead.past(q, -1)
							end)
						end
						if #piece >= 3 then
							made += lay(parent, wedge, piece, thick, name)
						end
					end
				end
			end
		end
	end
	return made
end

return LaneEnds
