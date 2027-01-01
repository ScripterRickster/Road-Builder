--[[
	GroundShape: What shape the ground under and beside a road should have (Terrain tab: Ground Under Roads), worked out from the pieces it's
	just been built of, so every kind of road, intersection, ramp, ring and track works the same way. It neither looks at the terrain nor
	changes it: that's Ground's, GroundBook's and GroundCells'.
	  * plates(model, rec, hold): the upper faces of its surface.
	  * wants(plates, set, hold): from those, for each column of terrain cells (4 by 4 studs) near them: how high the ground may be there at the
	    most (cut), up to where it has to be solid (fill), and what the column is to the road (zone).
	Under a road the ground lies SINK studs under its top: inside its slab, so neither ground nor a gap shows; from 6 studs in from its edges
	DIP studs, where nobody sees it (from far away terrain is drawn coarser, and would come through). Beside it it's level for How Far Beside
	It, then the sides slope.
	hold (optional: see Network) says where its bridges and tunnels are: { hp = its path as it was built (see RoadContext), mirrored = whether that
	was in the mirror image of the place (see Mirror), bridges, tunnels = { { from, to } } along it, reach = how far a tunnel's lining reaches
	out from it }. A bridge has no ground made for it; over and beside a tunnel the hill stays whole: in front of its portals the sides slope, from their
	walls on into the hill nothing is touched.
]]

local Config = require(script.Parent.Config)
local GroundCells = require(script.Parent.GroundCells)
local TemplateRoads = require(script.Parent.TemplateRoads)
-- (what gives TemplateRoad its context)
require(script.Parent.RoadContext)

local TemplateRoad = TemplateRoads.TemplateRoad
local OUTER, EDGE = GroundCells.OUTER, GroundCells.EDGE
-- (a frame for Studio now and then: see Config.breathe)
local breathe = Config.breathe

local GROUND: any = (Config :: any).GROUND or {}
local SINK: number, DIP: number = GROUND.SINK or 0.5, GROUND.DIP or 3

local GroundShape = {}

-- a column's size; how far its look reaches (what's in it shows up to 6 studs from its middle either way); how long a plate may be; how thick a piece has to be
-- to be one (paint isn't), and how near under a thin one's top the ground may come
local CELL, LOOK, LONG, THICK, NEAREST = 4, 6.5, 16, 0.3, 0.4
-- how long the foot is of a slope that has come as far as Most To Cut Or Fill lets it, and how much lower (or higher) that gets by it at the most
local FOOT = 15
-- how much of the foot of what runs out to nothing (a ballast bed) goes into the ground; how far past a tunnel's portal the hill begins (how far out its own
-- face comes there is up to the tunnel: see Tunnels' clearJobs)
local TOE, WALL = 0.07, 0.7
local FIT = "Fit It To The Road"

-- the pieces that make up a surface, by name; and the models in a road's own that aren't on the ground, whatever their parts are called
local TOPS, APART = {}, {}
for _, name in {
	"Road", "RoadTaper", "Part", "Sidewalk", "Curb", "CurbRamp", "Driveway", "Median", "Refuge", "Island", "IslandCurb", "Apron", "Shoulder",
	"RaisedCrosswalk", "Platform", "TrackBed",
} do
	TOPS[name] = true
end
-- (what's paved, by name: for Ground.spare)
GroundShape.TOPS = TOPS
-- (BankFill: the wall that closes a banked road's raised side, down into the ground)
for _, name in { "Bridge", "Tunnel", "OverheadWires", "RailSignals", "BufferStops", "SwitchGear", "BankFill", "StreetFurniture" } do
	APART[name] = true
end

--------------------------------------------------------------------------------
-- Plates
--------------------------------------------------------------------------------

-- A shape here is a list of corners { x, y, z, deep }, deep: how thick the piece is there, straight down.

-- Twice the area shape covers in plan (positive: its corners in the order `wants` goes by).
local function area(shape: { any }): number
	local sum, n = 0, #shape
	for i, a in shape do
		local b = shape[i % n + 1]
		sum += a[1] * b[3] - b[1] * a[3]
	end
	return sum
end

-- What of shape lies before the upright plane x * nx + z * nz = at, and what past it (nil: next to nothing).
local function cut(shape: { any }, nx: number, nz: number, at: number): ({ any }?, { any }?)
	local before, past = {}, {}
	local n = #shape
	for i, a in shape do
		local b = shape[i % n + 1]
		local da, db = a[1] * nx + a[3] * nz - at, b[1] * nx + b[3] * nz - at
		if da <= 1e-6 then
			table.insert(before, a)
		end
		if da >= -1e-6 then
			table.insert(past, a)
		end
		if (da < -1e-6 and db > 1e-6) or (da > 1e-6 and db < -1e-6) then
			local f = da / (da - db)
			local q = { a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f, a[4] + (b[4] - a[4]) * f }
			table.insert(before, q)
			table.insert(past, q)
		end
	end
	return if #before >= 3 and math.abs(area(before)) > 0.02 then before else nil,
		if #past >= 3 and math.abs(area(past)) > 0.02 then past else nil
end

-- The face of part p that looks up most, as a shape (round ones: as several); nil: none looks up, or it's too thin. falls: its top is the
-- slanted side of a wedge, running out to nothing at its foot.
local function topOf(p: any): ({ any }?, boolean?)
	local size, cf = p.Size, p.CFrame
	local o, X, Y, Z = cf.Position, cf.XVector, cf.YVector, cf.ZVector
	local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
	local function corner(x: number, y: number, z: number, deep: number): { number }
		return { o.X + X.X * x + Y.X * y + Z.X * z, o.Y + X.Y * x + Y.Y * y + Z.Y * z, o.Z + X.Z * x + Y.Z * y + Z.Z * z, deep }
	end
	local shape: { any }, falls = {}, false
	if p:IsA("WedgePart") then
		-- (its cross-section is the triangle (-Y, -Z), (-Y, +Z), (+Y, +Z))
		local l = math.sqrt(hy * hy + hz * hz)
		local slant = (Y.Y * hz - Z.Y * hy) / l
		local side, base, back = math.abs(X.Y), -Y.Y, Z.Y
		local up = math.max(side, base, back, slant)
		if up < 0.5 then
			return nil
		elseif side >= up - 1e-6 then
			local x, deep = if X.Y > 0 then hx else -hx, size.X / up
			shape = { corner(x, -hy, -hz, deep), corner(x, -hy, hz, deep), corner(x, hy, hz, deep) }
		elseif slant >= up - 1e-6 then
			local deep = size.Y / math.max(Y.Y, 0.2)
			shape, falls = { corner(-hx, -hy, -hz, 0), corner(hx, -hy, -hz, 0), corner(hx, hy, hz, deep), corner(-hx, hy, hz, deep) }, true
			if deep < THICK then
				return nil
			end
		elseif base >= up - 1e-6 then
			local deep = size.Y / up
			shape = { corner(-hx, -hy, -hz, deep), corner(hx, -hy, -hz, deep), corner(hx, -hy, hz, deep), corner(-hx, -hy, hz, deep) }
		else
			local deep = size.Z / up
			shape = { corner(-hx, -hy, hz, deep), corner(hx, -hy, hz, deep), corner(hx, hy, hz, deep), corner(-hx, hy, hz, deep) }
		end
	else
		local ax, ay, az = math.abs(X.Y), math.abs(Y.Y), math.abs(Z.Y)
		local up = math.max(ax, ay, az)
		if p:IsA("Part") and p.Shape == Enum.PartType.Ball then
			return nil
		elseif p:IsA("Part") and p.Shape == Enum.PartType.Cylinder and ax >= up - 1e-6 then
			-- (standing on end: its round top)
			local x, r, deep = if X.Y > 0 then hx else -hx, math.min(hy, hz), size.X / up
			local n = if r > 6 then 32 else 12
			for i = 0, n - 1 do
				local a = i / n * 2 * math.pi
				shape[i + 1] = corner(x, math.cos(a) * r, math.sin(a) * r, deep)
			end
		elseif ax >= up - 1e-6 then
			local x, deep = if X.Y > 0 then hx else -hx, size.X / up
			shape = { corner(x, -hy, -hz, deep), corner(x, -hy, hz, deep), corner(x, hy, hz, deep), corner(x, hy, -hz, deep) }
		elseif ay >= up - 1e-6 then
			local y, deep = if Y.Y > 0 then hy else -hy, size.Y / up
			shape = { corner(-hx, y, -hz, deep), corner(hx, y, -hz, deep), corner(hx, y, hz, deep), corner(-hx, y, hz, deep) }
		else
			local z, deep = if Z.Y > 0 then hz else -hz, size.Z / up
			shape = { corner(-hx, -hy, z, deep), corner(hx, -hy, z, deep), corner(hx, hy, z, deep), corner(-hx, hy, z, deep) }
		end
	end
	if not falls and shape[1][4] < THICK then
		return nil
	end
	local a = area(shape)
	if math.abs(a) < 0.04 then
		return nil
	elseif a < 0 then
		local turned, n = table.create(#shape), #shape
		for i = 1, n do
			turned[i] = shape[n + 1 - i]
		end
		shape = turned
	end
	return shape, falls
end

-- How far along path hp (in the place; mirrored: laid in its mirror image) a spot is, past its ends too: a function of x, y and z (y: a road may pass
-- under its own bridge). It looks at the few of its pieces near there only.
local function alongOf(hp: any, mirrored: boolean): (number, number, number) -> number
	local SIDE = 40
	local grid: { [string]: { number } } = {}
	for i, sg in hp.segs do
		local a, b = sg.a, sg.b or sg.a + sg.d * sg.len
		for ix = math.floor(math.min(a.X, b.X) / SIDE) - 1, math.floor(math.max(a.X, b.X) / SIDE) + 1 do
			for iz = math.floor(math.min(a.Z, b.Z) / SIDE) - 1, math.floor(math.max(a.Z, b.Z) / SIDE) + 1 do
				local key = ix .. "," .. iz
				local list = grid[key]
				if list then
					table.insert(list, i)
				else
					grid[key] = { i }
				end
			end
		end
	end
	local count = #hp.segs
	return function(x: number, y: number, z: number): number
		x = if mirrored then -x else x
		local best, at = math.huge, 0
		local list = grid[math.floor(x / SIDE) .. "," .. math.floor(z / SIDE)]
		for k = 1, if list then #list else count do
			local i = if list then list[k] else k
			local sg = hp.segs[i]
			local fx, fz = sg.d.X, sg.d.Z
			local flat = fx * fx + fz * fz
			if flat > 1e-12 then
				local dx, dz = x - sg.a.X, z - sg.a.Z
				local t = (dx * fx + dz * fz) / flat
				local on = math.clamp(t, 0, sg.len)
				local d = (dx - fx * on) ^ 2 + (dz - fz * on) ^ 2 + (y - sg.a.Y - sg.d.Y * on) ^ 2
				if d < best - 1e-9 then
					local past = not hp.closed and ((i == 1 and t < 0) or (i == count and t > sg.len))
					best, at = d, hp.cum[i] + (if past then t else on)
				end
			end
		end
		return at
	end
end

-- The upright planes across a road where its bridges and tunnels begin and end: { from, to, a, b (each { nx, nz, at }: past it from `from`, before
-- it from `to`, lies the bridge), bridge }.
local function holesOf(hold: any): { any }
	local out = {}
	local hp = hold.hp
	for _, kind in { "bridges", "tunnels" } do
		for _, r in hold[kind] or {} do
			local from, to = tonumber(r[1]), tonumber(r[2])
			if from and to and to > from then
				local function plane(s: number): { number }
					local p, sg = hp.point(s)
					local fx, fz = sg.d.X, sg.d.Z
					local l = math.max(math.sqrt(fx * fx + fz * fz), 1e-9)
					local flip = if hold.mirrored then -1 else 1
					fx, fz = fx / l * flip, fz / l
					return { fx, fz, p.X * flip * fx + p.Z * fz }
				end
				local a, b = plane(from), plane(to)
				-- (one that runs to the road's end takes all there is there: where it ends is kept to a tenth of a stud, and no sliver may be left)
				if not hp.closed then
					from = if from < 0.3 then -math.huge else from
					to = if to > hp.total - 0.3 then math.huge else to
				end
				table.insert(out, { from = from, to = to, a = a, b = b, bridge = kind == "bridges" })
			end
		end
	end
	return out
end

-- Shape less what of it lies on the bridges and in the tunnels `holes`: { shape, end }, end: the plane where a bridge goes on from it, looking on
-- to that (nil: none does).
local function outsideOf(shape: { any }, holes: { any }, along: (number, number, number) -> number, lap: number?): { any }
	local parts: { any } = { { shape } }
	for _, h in holes do
		local kept = {}
		for _, part in parts do
			local one = part[1]
			local x, y, z, far = 0, 0, 0, 0
			for _, c in one do
				x, y, z = x + c[1] / #one, y + c[2] / #one, z + c[3] / #one
			end
			for _, c in one do
				far = math.max(far, math.sqrt((c[1] - x) ^ 2 + (c[3] - z) ^ 2))
			end
			local s = along(x, y, z)
			for _, more in if lap then { lap, -lap } else {} do
				if math.abs(s + more - (h.from + h.to) / 2) < math.abs(s - (h.from + h.to) / 2) then
					s += more
				end
			end
			-- (whether bridge goes on from piece `q` at plane `p`: it has an edge there)
			local function ends(q: any, p: { number }, way: number): any
				local on = 0
				for _, c in q do
					on += if math.abs(c[1] * p[1] + c[3] * p[2] - p[3]) < 0.05 then 1 else 0
				end
				return if h.bridge and on >= 2 then { p[1] * way, p[2] * way, p[3] * way } else part[2]
			end
			if s + far < h.from - 0.1 or s - far > h.to + 0.1 then
				table.insert(kept, part)
			elseif s - far < h.from or s + far > h.to then
				local rest: { any }? = one
				if s - far < h.from then
					local before, past = cut(one, h.a[1], h.a[2], h.a[3])
					if before then
						table.insert(kept, { before, ends(before, h.a, 1) })
					end
					rest = past
				end
				if rest and s + far > h.to then
					local _, past = cut(rest, h.b[1], h.b[2], h.b[3])
					if past then
						table.insert(kept, { past, ends(past, h.b, -1) })
					end
				end
			end
		end
		parts = kept
	end
	return parts
end

-- Path hp as shapes, one for each of its pieces, from lo to hi out to its right, `deep` deep (mitred at its bends).
local function ribbon(hp: any, lo: number, hi: number, deep: number): { any }
	local segs, count = hp.segs, #hp.segs
	local function across(i: number, j: number, at: any, x: number): { number }
		local r = segs[i].r
		local rx, rz = r.X, r.Z
		local l = math.max(math.sqrt(rx * rx + rz * rz), 1e-9)
		rx, rz = rx / l, rz / l
		local other = segs[if hp.closed then (j - 1) % count + 1 else j]
		if other then
			local ox, oz = other.r.X, other.r.Z
			local m = math.max(math.sqrt(ox * ox + oz * oz), 1e-9)
			local mx, mz = rx + ox / m, rz + oz / m
			local k = math.sqrt(mx * mx + mz * mz)
			if k > 0.7 then
				mx, mz = mx / k, mz / k
				local by = math.max(mx * rx + mz * rz, 0.5)
				rx, rz = mx / by, mz / by
			end
		end
		return { at.X + rx * x, at.Y, at.Z + rz * x, deep }
	end
	local out = {}
	for i, sg in segs do
		local b = sg.a + sg.d * sg.len
		local shape = { across(i, i - 1, sg.a, lo), across(i, i - 1, sg.a, hi), across(i, i + 1, b, hi), across(i, i + 1, b, lo) }
		if area(shape) < 0 then
			shape = { shape[4], shape[3], shape[2], shape[1] }
		end
		if area(shape) > 0.02 then
			table.insert(out, shape)
		end
	end
	return out
end

-- The parts in model (but for APART, and what's in one of those): fn(part).
local function each(model: any, fn: (any) -> ())
	for i, d in model:GetChildren() do
		if i % 256 == 0 then
			breathe()
		end
		if APART[d.Name] then
			continue
		elseif d:IsA("BasePart") then
			fn(d)
		else
			each(d, fn)
		end
	end
end

-- The upper faces of road, ramp or track rec's surface as it was just built (model: before its pieces become unions or meshes):
-- { { pts = { Vector3, ... 3 or 4, in order }, thick = how thick the piece is there, straight down } }, none longer than LONG. Of a road of a
-- model of your own (Model Template), whose pieces can be anything, its path as wide as its deck, and what else of it lies level with that.
-- hold: see above; what's on a bridge or in a tunnel is left out. (Two more for wants: foot = how thick it is at each of its corners, where its top falls
-- away to nothing; past = { nx, nz, at }: a bridge goes on from it beyond that line.)
function GroundShape.plates(model: any, rec: any, hold: any?): { any }
	local set = rec.settings or {}
	local out: { any } = {}
	local holes = if hold and hold.hp then holesOf(hold) else {}
	local along = if #holes > 0 then alongOf(hold.hp, hold.mirrored == true) else nil
	local lap = if hold and hold.hp and hold.hp.closed then hold.hp.total else nil
	-- (a track with no bed lies on its sleepers, the ground showing between them)
	local bare = rec.track and set.TrackBed == "None"

	local function add(shape: { any }, falls: boolean?)
		for _, part in if along then outsideOf(shape, holes, along, lap) else { { shape } } do
			-- (cut into lengths along its longest side)
			local one, past = part[1], part[2]
			local n = #one
			local far, nx, nz = 0, 1, 0
			for i, a in one do
				local b = one[i % n + 1]
				local l = math.sqrt((b[1] - a[1]) ^ 2 + (b[3] - a[3]) ^ 2)
				if l > far + 1e-3 then
					far, nx, nz = l, (b[1] - a[1]) / l, (b[3] - a[3]) / l
				end
			end
			local lo, hi = math.huge, -math.huge
			for _, c in one do
				local s = c[1] * nx + c[3] * nz
				lo, hi = math.min(lo, s), math.max(hi, s)
			end
			local count = math.max(math.ceil((hi - lo) / LONG - 0.01), 1)
			local rest: { any }? = one
			for k = 1, count do
				local piece: { any }? = rest
				if k < count and rest then
					piece, rest = cut(rest, nx, nz, lo + (hi - lo) * k / count)
				end
				if not piece then
					continue
				end
				-- (as pieces of four corners, or three)
				for i = 3, #piece, 2 do
					local corners = { piece[1], piece[i - 1], piece[i], if i < #piece then piece[i + 1] else nil }
					if area(corners) < 0.02 then
						continue
					end
					local pts, foot, thick = table.create(4), table.create(4), 0
					local on = 0
					for j, c in corners do
						pts[j], foot[j] = Vector3.new(c[1], c[2], c[3]), c[4]
						thick = math.max(thick, c[4])
						if past and math.abs(c[1] * past[1] + c[3] * past[2] - past[3]) < 0.05 then
							on += 1
						end
					end
					table.insert(out, {
						pts = pts, thick = thick, foot = if falls then foot else nil, past = if on >= 2 then past else nil,
						bare = if bare then true else nil,
					})
				end
			end
		end
	end

	local own = set.Style == "Model Template"
	local ctx = if own then TemplateRoad.context(rec) else nil
	if ctx then
		for _, shape in ribbon(ctx.hp, ctx.template.dLo, ctx.template.dHi, ctx.template.thick) do
			add(shape)
		end
	end
	local others: { any } = {}
	each(model, function(p: any)
		local name = p.Name
		if own or not (TOPS[name] or (bare and name == "Sleeper")) then
			table.insert(others, p)
			return
		end
		local shape, falls = topOf(p)
		-- (Part: a name anything may have, so only where it lies flat)
		if shape and (name ~= "Part" or shape[1][4] <= math.min(p.Size.X, p.Size.Y, p.Size.Z) * 1.2) then
			add(shape, falls)
		end
	end)
	-- What of it goes by another name (a sidewalk of a model of your own, a template's verge): any slab that lies on from those, about level with them.
	local waiting = {}
	for _, p in others do
		local shape, falls = topOf(p)
		if shape and (falls or shape[1][4] <= 6) then
			local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
			for _, c in shape do
				x0, x1, z0, z1 = math.min(x0, c[1]), math.max(x1, c[1]), math.min(z0, c[3]), math.max(z1, c[3])
			end
			local size = p.Size
			if math.max(math.min(size.X, size.Z), math.min(size.X, size.Y), math.min(size.Y, size.Z)) >= 1.5 then
				table.insert(waiting, { shape = shape, falls = falls, x0 = x0, x1 = x1, z0 = z0, z1 = z1 })
			end
		end
	end
	if #waiting > 0 and #out > 0 then
		local SIDE = 24
		local grid: { [string]: { any } } = {}
		local done = 0
		for _ = 1, 4 do
			for i = done + 1, #out do
				local t = out[i]
				local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
				for _, q in t.pts do
					x0, x1, z0, z1 = math.min(x0, q.X), math.max(x1, q.X), math.min(z0, q.Z), math.max(z1, q.Z)
				end
				for ix = math.floor((x0 - 1) / SIDE), math.floor((x1 + 1) / SIDE) do
					for iz = math.floor((z0 - 1) / SIDE), math.floor((z1 + 1) / SIDE) do
						local key = ix .. "," .. iz
						grid[key] = grid[key] or {}
						table.insert(grid[key], { t, x0, x1, z0, z1 })
					end
				end
			end
			done = #out
			local left = {}
			for _, w in waiting do
				local on = false
				for _, c in w.shape do
					for _, g in grid[math.floor(c[1] / SIDE) .. "," .. math.floor(c[3] / SIDE)] or {} do
						if not on and c[1] > g[2] - 1 and c[1] < g[3] + 1 and c[3] > g[4] - 1 and c[3] < g[5] + 1 then
							-- (as high as that plate is there)
							local a, b, d = g[1].pts[1], g[1].pts[2], g[1].pts[3]
							local n = (b - a):Cross(d - a)
							local y = if math.abs(n.Y) > 1e-6 then a.Y - (n.X * (c[1] - a.X) + n.Z * (c[3] - a.Z)) / n.Y else a.Y
							on = math.abs(c[2] - y) <= 1.1
						end
					end
				end
				if on then
					add(w.shape, w.falls)
				else
					table.insert(left, w)
				end
			end
			waiting = left
			if #out == done then
				break
			end
		end
	end
	return out
end

--------------------------------------------------------------------------------
-- What they want of the ground
--------------------------------------------------------------------------------

local HALF = 131072 -- (columns are numbered from here either way: half a million studs)

-- The columns over hold's tunnels, from portal to portal, out to their lining and 6 studs more: { [number of the column] = how high the road in it is }.
local function overTunnels(hold: any): { [number]: number }
	local over = {}
	local hp = hold.hp
	local reach = (tonumber(hold.reach) or 0) + 6
	local flip = if hold.mirrored then -1 else 1
	for _, r in hold.tunnels or {} do
		local s0, s1 = (tonumber(r[1]) or 0) + WALL, (tonumber(r[2]) or 0) - WALL
		-- (the ends of that: where, and the way into the tunnel, in plan)
		local ends = {}
		for _, e in if s1 > s0 and not (hp.closed and s1 - s0 >= hp.total - 2 * WALL) then { { s0, 1 }, { s1, -1 } } else {} do
			local p, sg = hp.point(e[1])
			table.insert(ends, { p.X, p.Z, sg.d.X * e[2], sg.d.Z * e[2] })
		end
		for i, sg in hp.segs do
			local flat = math.sqrt(sg.d.X * sg.d.X + sg.d.Z * sg.d.Z)
			for _, lap in if hp.closed then { 0, hp.total, -hp.total } else { 0 } do
				local a, b = math.max(s0 - hp.cum[i] - lap, 0), math.min(s1 - hp.cum[i] - lap, sg.len)
				if b - a < 1e-6 or flat < 1e-6 then
					continue
				end
				local px, pz = sg.a.X + sg.d.X * a, sg.a.Z + sg.d.Z * a
				local fx, fz, long = sg.d.X / flat, sg.d.Z / flat, (b - a) * flat
				local qx, qz = px + fx * long, pz + fz * long
				-- (round the outside of a bend: whatever is that near its corner, but not out past a portal near it)
				local on = b >= sg.len - 1e-6 and (hp.closed or i < #hp.segs) and s1 - hp.cum[i] - lap > sg.len + 1e-6
				local near = {}
				for _, e in if on then ends else {} do
					if (e[1] - qx) ^ 2 + (e[2] - qz) ^ 2 <= reach * reach then
						table.insert(near, e)
					end
				end
				local function round(x: number, z: number): boolean
					for _, e in near do
						if (x - e[1]) * e[3] + (z - e[2]) * e[4] < 0 then
							return false
						end
					end
					return (x - qx) ^ 2 + (z - qz) ^ 2 <= reach * reach
				end
				for ix = math.floor((math.min(px, qx) - reach) / CELL), math.floor((math.max(px, qx) + reach) / CELL) do
					for iz = math.floor((math.min(pz, qz) - reach) / CELL), math.floor((math.max(pz, qz) + reach) / CELL) do
						local x, z = CELL * (ix + 0.5), CELL * (iz + 0.5)
						local t, out = (x - px) * fx + (z - pz) * fz, math.abs((z - pz) * fx - (x - px) * fz)
						if (t >= 0 and t <= long and out <= reach) or (on and round(x, z)) then
							local key = (math.floor(x * flip / CELL) + HALF) * 2 * HALF + iz + HALF
							local y = sg.a.Y + sg.d.Y * (a + math.clamp(t / flat, 0, b - a))
							over[key] = math.max(over[key] or -math.huge, y)
						end
					end
				end
			end
		end
	end
	return over
end

-- Where hold's tunnels begin and end on the way: { a, b, way } each: the upright planes of its two portals, { nx, nz, at, x, z }: past it the hill, x, z
-- the middle of the road there (nil: the road ends in it); way: the road in it, in plan, { x, z, the way it goes (two numbers), how long } a piece.
local function portalsOf(hold: any): { any }
	local out = {}
	local hp = hold.hp
	local flip = if hold.mirrored then -1 else 1
	for _, r in hold.tunnels or {} do
		local function plane(s: number, way: number): { number }?
			if hp.closed and (tonumber(r[2]) or 0) - (tonumber(r[1]) or 0) >= hp.total or not hp.closed and (s < 0.5 or s > hp.total - 0.5) then
				return nil
			end
			local p, sg = hp.point(s)
			local l = math.max(math.sqrt(sg.d.X * sg.d.X + sg.d.Z * sg.d.Z), 1e-9)
			local nx, nz = sg.d.X / l * flip * way, sg.d.Z / l * way
			return { nx, nz, p.X * flip * nx + p.Z * nz, p.X * flip, p.Z }
		end
		local way = {}
		for i, sg in hp.segs do
			local flat = math.sqrt(sg.d.X * sg.d.X + sg.d.Z * sg.d.Z)
			for _, lap in if hp.closed then { 0, hp.total, -hp.total } else { 0 } do
				local from = math.max((tonumber(r[1]) or 0) - hp.cum[i] - lap, 0)
				local to = math.min((tonumber(r[2]) or 0) - hp.cum[i] - lap, sg.len)
				if to - from > 1e-6 and flat > 1e-6 then
					table.insert(way, { (sg.a.X + sg.d.X * from) * flip, sg.a.Z + sg.d.Z * from, sg.d.X / flat * flip, sg.d.Z / flat, (to - from) * flat })
				end
			end
		end
		table.insert(out, { a = plane(tonumber(r[1]) or 0, 1), b = plane(tonumber(r[2]) or 0, -1), way = way })
	end
	return out
end

-- What plates (see above) want of the ground, with settings `set` (GroundMode, GroundBeside, GroundSlope, GroundMost): { [page] = { [column] =
-- { cut, fill, zone } } }: page "<i>,<j>", i = floor(x / 128), j = floor(z / 128); column = ix + 32 * iz, ix = floor(x / 4) % 32, iz = floor(z / 4) % 32.
-- cut: no ground over that height there; fill (only with Fit It To The Road): solid up to that; both rounded to 1/50. zone: 1 on a plate, 2 in the
-- strip beside them (its fill 1/50 under its cut where that's further from them than LOOK, 2/50 from 4 studs on: see GroundCells.OUTER, EDGE), 3 on
-- the slope from there.
-- Each plate reaches out like a cone, down (or up) 1 stud every GroundSlope: cut is the lowest of those, fill the highest, and where they
-- disagree cut wins: no road is buried by the bank of another. Only the plates near a column are looked at (LOOK): further out each column takes what its
-- neighbours go by, so how many plates there are doesn't matter.
-- height (optional): how high the ground is now at x, z (nil: none there): the slopes then stop where they meet it, which is much less to work out
-- where they're gentle and Most To Cut Or Fill is high; and where that ends them before they do, their foot is as steep as it takes to meet it.
function GroundShape.wants(plates: { any }, set: any, hold: any?, height: ((number, number) -> number?)?): { [string]: { [number]: any } }
	local beside = math.max(tonumber(set.GroundBeside) or 6, LOOK)
	local slope = math.max(tonumber(set.GroundSlope) or 2, 0.1)
	local fit = set.GroundMode == FIT
	local reach = beside + slope * math.max(tonumber(set.GroundMost) or 30, 0)
	-- (where the foot of a slope begins that hasn't met the ground by there: see 4)
	local bend = reach - math.min(FOOT, (reach - beside) / 4)
	local floor, ceil, sqrt, huge = math.floor, math.ceil, math.sqrt, math.huge

	-- Each plate in numbers: its edges (E, SIX numbers each: where it begins, the way it goes, how long it is, and how far that line is from the
	-- middle of the place, square to it; always four, one twice where it has three), its plane (y = P0 + PX * x + PZ * z), how steep that is, how far
	-- under it the ground goes (SUNK; for one that falls to nothing how thick it is there: F0, FX, FZ, as for the plane), and where a bridge goes on.
	local SIX = 6
	local E: { number } = {}
	local P0, PX, PZ, steep, middle = {}, {}, {}, {}, {}
	local SUNK, F0, FX, FZ, past = {}, {}, {}, {}, {}
	for i, t in plates do
		local pts = t.pts
		local n = #pts
		local mx, my, mz = 0, 0, 0
		for _, p in pts do
			mx, my, mz = mx + p.X / n, my + p.Y / n, mz + p.Z / n
		end
		local nx, ny, nz = 0, 0, 0
		for k = 1, 4 do
			local p, q = pts[if k > n then n else k], pts[if k >= n then 1 else k + 1]
			local ax, ay, az, bx, by, bz = p.X, p.Y, p.Z, q.X, q.Y, q.Z
			local ux, uz = bx - ax, bz - az
			local l = sqrt(ux * ux + uz * uz)
			local e = #E
			if l > 1e-4 then
				ux, uz = ux / l, uz / l
				E[e + 1], E[e + 2], E[e + 3], E[e + 4], E[e + 5], E[e + 6] = ax, az, ux, uz, l, uz * ax - ux * az
			else
				-- (none: every spot is on the inside of it)
				E[e + 1], E[e + 2], E[e + 3], E[e + 4], E[e + 5], E[e + 6] = ax, az, 0, 0, 0, 0
			end
			if k <= n then
				nx += (ay - by) * (az + bz)
				ny += (az - bz) * (ax + bx)
				nz += (ax - bx) * (ay + by)
			end
		end
		local px, pz = if math.abs(ny) > 1e-9 then -nx / ny else 0, if math.abs(ny) > 1e-9 then -nz / ny else 0
		P0[i], PX[i], PZ[i], steep[i], middle[i] = my - px * mx - pz * mz, px, pz, sqrt(px * px + pz * pz), my
		-- (a little more where it leans or climbs: what the cells make of a slope is less exact; never under its underside, but for a thin one)
		local deep = t.thick or 1
		SUNK[i] = math.min(SINK + 0.35 * math.min(steep[i], 0.4), math.max(deep - 0.2, math.min(deep, SINK), NEAREST))
		past[i] = t.past or false
		F0[i], FX[i], FZ[i] = false, 0, 0
		if t.foot then
			-- (how thick it is: 0 along its foot, as much as it rises from there elsewhere)
			local a, b, c = pts[1], pts[2], pts[3]
			local fa, fb, fc = t.foot[1], t.foot[2], t.foot[3]
			local det = (b.X - a.X) * (c.Z - a.Z) - (c.X - a.X) * (b.Z - a.Z)
			if math.abs(det) > 1e-9 then
				local fx = ((fb - fa) * (c.Z - a.Z) - (fc - fa) * (b.Z - a.Z)) / det
				local fz = ((fc - fa) * (b.X - a.X) - (fb - fa) * (c.X - a.X)) / det
				F0[i], FX[i], FZ[i] = fa - fx * a.X - fz * a.Z - TOE, fx, fz
			end
		end
	end

	-- How far column x, z is outside plate i (0: on it), how high the ground may be at the spot of it nearest to that, how much higher the
	-- plate's plane is at the column than at that spot, and the way there from that spot.
	local function see(i: number, x: number, z: number): (number, number, number, number, number)
		local best, qx, qz = huge, x, z
		local from = (i - 1) * 4 * SIX
		for e = from + 1, from + 4 * SIX, SIX do
			local ux, uz = E[e + 2], E[e + 3]
			if ux * z - uz * x + E[e + 5] < 0 then
				local ax, az, l = E[e], E[e + 1], E[e + 4]
				local f = (x - ax) * ux + (z - az) * uz
				f = if f < 0 then 0 elseif f > l then l else f
				ax += ux * f
				az += uz * f
				local d = (x - ax) * (x - ax) + (z - az) * (z - az)
				if d < best then
					best, qx, qz = d, ax, az
				end
			end
		end
		local sunk = SUNK[i]
		if F0[i] then
			local thick = F0[i] + FX[i] * qx + FZ[i] * qz
			sunk = if thick < -TOE then -TOE elseif thick < sunk then thick else sunk
		end
		local px, pz = PX[i], PZ[i]
		return if best == huge then 0 else sqrt(best), P0[i] + px * qx + pz * qz - sunk, px * (x - qx) + pz * (z - qz), x - qx, z - qz
	end
	-- What plate i, d off and seen so from a column whose nearest plate is `least` off, wants there: how high at the most, and up to where. A
	-- road that climbs, or leans, goes on past each plate the way it lies: what's further along it asks for no more than that.
	local function asks(i: number, x: number, z: number, d: number, y: number, rise: number, least: number): (number, number)
		local up, down = 0, 0
		if d > least and rise ~= 0 then
			local by = steep[i] * sqrt(d * d - least * least)
			if rise > 0 then
				up = if rise < by then rise else by
			else
				down = if -rise < by then -rise else by
			end
		end
		local strip = if least < beside then least else beside
		local out = (d - strip) / slope
		local low = y - down - out
		local p = past[i]
		if p and d > 0 then
			-- (under a bridge the bank slopes down from its end on, no strip there)
			local on = x * p[1] + z * p[2] - p[3]
			if on > 0 then
				low -= strip * (if on < d then on / d else 1) / slope
			end
		end
		return if least <= LOOK then y + up else y + up + out, low
	end

	-- The columns, a page's 1024 after another's, as pages are come by (`open` gives the first of page i, j): how far off its nearest plate each is
	-- (off) and which that is (near, 0: none yet); how high the ground may be there, up to where it's solid, and by which plates; and, of those
	-- further out, what `see` gives for the nearest.
	local opened: { [number]: number } = {}
	local I, J = {}, {}
	local off, near, high, low, highBy, lowBy, tried, waits = {}, {}, {}, {}, {}, {}, {}, {}
	local nearY, nearUp, nearX, nearZ = {}, {}, {}, {}
	local function open(i: number, j: number): number
		local at = (i + HALF) * 2 * HALF + j + HALF
		local from = opened[at]
		if not from then
			from = #I * 1024 + 1
			opened[at] = from
			-- (never -0, which would name another page)
			table.insert(I, i + 0)
			table.insert(J, j + 0)
			for c = from, from + 1023 do
				off[c], near[c], high[c], low[c], highBy[c] = huge, 0, huge, -huge, 0
				lowBy[c], tried[c], waits[c] = 0, 0, false
				nearY[c], nearUp[c], nearX[c], nearZ[c] = 0, 0, 0, 0
			end
		end
		return from
	end

	-- 1. The columns on each plate; then those near it (LOOK): how it's seen from there, kept for when it's known how far off their nearest one is.
	local seenFrom, seenOf, seenD, seenY, seenUp, seen = {}, {}, {}, {}, {}, 0
	for turn = 1, 2 do
		for i, t in plates do
			if i % 128 == 0 then
				breathe()
			end
			local x0, x1, z0, z1 = huge, -huge, huge, -huge
			for _, p in t.pts do
				local x, z = p.X, p.Z
				x0, x1 = if x < x0 then x else x0, if x > x1 then x else x1
				z0, z1 = if z < z0 then z else z0, if z > z1 then z else z1
			end
			local e0 = (i - 1) * 4 * SIX
			local p0, px, pz, sunk, f0, fx, fz, lean = P0[i], PX[i], PZ[i], SUNK[i], F0[i], FX[i], FZ[i], steep[i]
			local by = if turn == 1 then 0 else LOOK
			for ix = ceil((x0 - by) / CELL - 0.5), floor((x1 + by) / CELL - 0.5) do
				local x = CELL * (ix + 0.5)
				-- (of this row of columns, those no further than that from the line of any of its edges; and those on it)
				local lo, hi, onLo, onHi = z0 - by, z1 + by, z0, z1
				for e = e0 + 1, e0 + 4 * SIX, SIX do
					local u, k = E[e + 2], E[e + 5] - E[e + 3] * x
					if u > 1e-9 then
						local z = -k / u
						lo = if z - by / u > lo then z - by / u else lo
						onLo = if z > onLo then z else onLo
					elseif u < -1e-9 then
						local z = -k / u
						hi = if z - by / u < hi then z - by / u else hi
						onHi = if z < onHi then z else onHi
					elseif k < 0 then
						onLo = huge
						hi = if k < -by then -huge else hi
					end
				end
				if hi < lo then
					continue
				end
				local from, to = ceil(lo / CELL - 0.5), floor(hi / CELL - 0.5)
				local on0, on1 = if onLo == huge then to + 1 else ceil(onLo / CELL - 0.5), floor(onHi / CELL - 0.5)
				local c, y0, page = 0, p0 + px * x - sunk, ix // 32
				for iz = from, to do
					if iz == from or iz % 32 == 0 then
						c = open(page, iz // 32) + ix % 32 + 32 * (iz % 32)
					else
						c += 32
					end
					if turn == 1 then
						local z = CELL * (iz + 0.5)
						local y = y0 + pz * z
						if f0 then
							local thick = f0 + fx * x + fz * z
							y += sunk - (if thick < -TOE then -TOE elseif thick < sunk then thick else sunk)
						end
						if off[c] > 0 then
							off[c], near[c] = 0, i
						end
						if y < high[c] then
							high[c], highBy[c] = y, i
						end
						if y > low[c] then
							low[c], lowBy[c] = y, i
						end
					elseif iz < on0 or iz > on1 then
						local z = CELL * (iz + 0.5)
						if off[c] > 0 then
							local d, y, rise = see(i, x, z)
							if d <= LOOK then
								if d < off[c] then
									off[c], near[c] = d, i
								end
								seen += 1
								seenFrom[seen], seenOf[seen], seenD[seen], seenY[seen], seenUp[seen] = c, i, d, y, rise
							end
						elseif y0 + pz * z < high[c] - 0.005 and not (f0 and F0[near[c]]) then
							-- (the column is on another one, and this one, gone on with the way it lies, would be lower there)
							local d, y, rise = see(i, x, z)
							local most = if rise <= 0 then y elseif rise < lean * d then y + rise else y + lean * d
							if d <= LOOK and most < high[c] then
								high[c], highBy[c] = most, i
							end
						end
					end
				end
			end
		end
	end
	local list = {}
	for k = 1, seen do
		if k % 8192 == 0 then
			breathe()
		end
		local c, i = seenFrom[k], seenOf[k]
		local least, n = off[c], near[c]
		if not waits[c] then
			waits[c] = true
			table.insert(list, c)
		end
		-- (of pieces that run out to nothing, a ballast bed's foot, only the nearest: further along a climbing one lies lower, and may go into the ground)
		if i ~= n and F0[i] and F0[n] then
			continue
		end
		local page, at = (c - 1) // 1024 + 1, (c - 1) % 1024
		local most, up = asks(i, CELL * (I[page] * 32 + at % 32 + 0.5), CELL * (J[page] * 32 + at // 32 + 0.5), seenD[k], seenY[k], seenUp[k], least)
		if most < high[c] then
			high[c], highBy[c] = most, i
		end
		if up > low[c] then
			low[c], lowBy[c] = up, i
		end
	end

	-- (the column dx, dz from c: nil where no page is open yet, or, asked to, it's opened)
	local function beyond(c: number, dx: number, dz: number, make: boolean?): number?
		local page, at = (c - 1) // 1024 + 1, (c - 1) % 1024
		local ix, iz = I[page] * 32 + at % 32 + dx, J[page] * 32 + at // 32 + dz
		local i, j = ix // 32, iz // 32
		local from = opened[(i + HALF) * 2 * HALF + j + HALF]
		if not from then
			if not make then
				return nil
			end
			from = open(i, j)
		end
		return from + ix % 32 + 32 * (iz % 32)
	end

	-- 2. From there on outwards: each column by the plates its neighbours are nearest to, those on the way there.
	local WAY, DX, DZ = { 1, -1, 32, -32, 33, -31, 31, -33 }, { 1, -1, 0, 0, 1, 1, -1, -1 }, { 0, 0, 1, -1, 1, -1, 1, -1 }
	local border = #list
	local far, fars = {}, 0
	local head = 1
	while head <= #list do
		if head % 4096 == 0 then
			breathe()
		end
		local c = list[head]
		head += 1
		waits[c] = false
		local i = near[c]
		local page, at = (c - 1) // 1024 + 1, (c - 1) % 1024
		local cx, cz = at % 32, at // 32
		local x, z = CELL * (I[page] * 32 + cx + 0.5), CELL * (J[page] * 32 + cz + 0.5)
		local wayX, wayZ = nearX[c], nearZ[c]
		if head - 1 <= border then
			local _
			_, _, _, wayX, wayZ = see(i, x, z)
		elseif height and off[c] > beside then
			-- (met the ground: no further)
			local g, y, out = height(x, z), nearY[c], (off[c] - beside) / slope
			if not g or (g < y + out - 2 and (not fit or g > y - out + 2)) then
				continue
			end
		end
		local inner = cx > 0 and cx < 31 and cz > 0 and cz < 31
		for w = 1, 8 do
			if DX[w] * wayX + DZ[w] * wayZ <= 0 then
				continue
			end
			local n: any = if inner then c + WAY[w] else beyond(c, DX[w], DZ[w], true)
			local was = off[n]
			if was <= LOOK or near[n] == i or tried[n] == i then
				continue
			end
			local d, y, rise, toX, toZ = see(i, x + CELL * DX[w], z + CELL * DZ[w])
			if d < was - 1e-9 and d <= reach then
				if was == huge then
					fars += 1
					far[fars] = n
				end
				off[n], near[n], nearY[n], nearUp[n], nearX[n], nearZ[n] = d, i, y, rise, toX, toZ
				if not waits[n] then
					waits[n] = true
					table.insert(list, n)
				end
			else
				tried[n] = i
			end
		end
	end

	-- 3. How high the ground may be there, and up to where it's solid: by the nearest, and by what the neighbours go by.
	list = table.move(list, 1, border, 1, table.create(border + fars))
	for k = 1, fars do
		local c = far[k]
		local i, d, y = near[c], off[c], nearY[c]
		local out = if d > beside then (d - beside) / slope else 0
		high[c], highBy[c], low[c], lowBy[c] = y + out, i, y - out, i
		if past[i] then
			local page, at = (c - 1) // 1024 + 1, (c - 1) % 1024
			local _, up = asks(i, CELL * (I[page] * 32 + at % 32 + 0.5), CELL * (J[page] * 32 + at // 32 + 0.5), d, y, nearUp[c], d)
			low[c] = up
		end
		list[border + k], waits[c], tried[c] = c, true, 0
	end
	head = 1
	while head <= #list do
		if head % 4096 == 0 then
			breathe()
		end
		local c = list[head]
		head += 1
		waits[c] = false
		local a, b = highBy[c], lowBy[c]
		local at = (c - 1) % 1024
		local cx, cz = at % 32, at // 32
		local inner = cx > 0 and cx < 31 and cz > 0 and cz < 31
		for w = 1, 4 do
			local n: any = if inner then c + WAY[w] else beyond(c, DX[w], DZ[w])
			if not n or off[n] <= LOOK or off[n] == huge then
				continue
			end
			local by, to = highBy[n], lowBy[n]
			if (a == by or a == near[n] or a == tried[n]) and (b == to or b == near[n] or b == tried[n]) then
				continue
			end
			local page = (c - 1) // 1024 + 1
			local x, z = CELL * (I[page] * 32 + cx + DX[w] + 0.5), CELL * (J[page] * 32 + cz + DZ[w] + 0.5)
			local better = false
			for turn = 1, if a == b then 1 else 2 do
				local i = if turn == 1 then a else b
				if i == near[n] or i == tried[n] then
					continue
				end
				tried[n] = i
				local d, y, rise = see(i, x, z)
				local most, up = asks(i, x, z, d, y, rise, off[n])
				if most < high[n] - 1e-6 then
					high[n], highBy[n], better = most, i, true
				end
				if up > low[n] + 1e-6 then
					low[n], lowBy[n], better = up, i, true
				end
			end
			if better and not waits[n] then
				waits[n] = true
				table.insert(list, n)
			end
		end
	end

	-- 4. Written down by page; the dip under what lies well inside a road.
	local bored = hold and hold.hp and hold.tunnels and #hold.tunnels > 0
	local over = if bored then overTunnels(hold) else nil
	local portals = if bored then portalsOf(hold) else {}
	local wide = if bored then tonumber(hold.reach) or 0 else 0
	local aside = wide + 3
	-- (whether x, z is no further from the road in tunnel t than `d`: not so on the slope of the same road's next bend, however it lies to the portals)
	local function byTunnel(t: any, x: number, z: number, d: number): boolean
		for _, w in t.way do
			local f = math.clamp((x - w[1]) * w[3] + (z - w[2]) * w[4], 0, w[5])
			local dx, dz = x - w[1] - w[3] * f, z - w[2] - w[4] * f
			if dx * dx + dz * dz <= (d + wide) * (d + wide) then
				return true
			end
		end
		return false
	end
	-- (whether column c, at x, z, is in the hill round a tunnel: past the wall of a portal, seen from the road's end before it; or, on the slope of
	-- the road anywhere, between the two portals and nearer to the tunnel than to that)
	local function inHill(c: number, x: number, z: number): boolean
		local d = off[c]
		for _, t in portals do
			local a, b = t.a, t.b
			local intoA = if a then x * a[1] + z * a[2] - a[3] else huge
			local intoB = if b then x * b[1] + z * b[2] - b[3] else huge
			if intoA > WALL and intoB > WALL and d > beside and byTunnel(t, x, z, d + 1) then
				return true
			end
			for turn = 1, 2 do
				local p, into = if turn == 1 then a else b, if turn == 1 then intoA else intoB
				if p and into > WALL and into <= d + 1 then
					local toX, toZ = nearX[c], nearZ[c]
					if d <= LOOK then
						local _
						_, _, _, toX, toZ = see(near[c], x, z)
					end
					local qx, qz = x - toX, z - toZ
					if qx * p[1] + qz * p[2] - p[3] > -1 and math.abs((qx - p[4]) * p[2] - (qz - p[5]) * p[1]) <= aside then
						return true
					end
				end
			end
		end
		return false
	end
	-- (sleepers with nothing under them: the ground shows between them, no dip there)
	local bare = plates[1] ~= nil and plates[1].bare == true
	-- (a column on a plate, and all of the twenty round it: what's in it shows up to 6 studs off either way, so none of the dip at the road's edges, however they lie)
	local ROUND = { 1, -1, 32, -32, 33, -31, 31, -33, 2, -2, 64, -64, 34, -30, 30, -34, 65, -63, 63, -65 }
	local RX = { 1, -1, 0, 0, 1, 1, -1, -1, 2, -2, 0, 0, 2, 2, -2, -2, 1, 1, -1, -1 }
	local RZ = { 0, 0, 1, -1, 1, -1, 1, -1, 0, 0, 2, -2, 1, -1, 1, -1, 2, -2, 2, -2 }
	local pages: { [string]: { [number]: any } } = {}
	for page, i in I do
		breathe()
		local j = J[page]
		local from = (page - 1) * 1024 + 1
		local out, some = {}, false
		for at = 0, 1023 do
			local c = from + at
			local d = off[c]
			if d == huge then
				continue
			end
			local cx, cz = at % 32, at // 32
			-- (over a tunnel nothing; but for a road up there, its own further along say)
			local tunnel = if over then over[(i * 32 + cx + HALF) * 2 * HALF + j * 32 + cz + HALF] else nil
			if tunnel and middle[highBy[c]] < tunnel + 10 then
				continue
			end
			if bored and d > 0 then
				local x, z = CELL * (i * 32 + cx + 0.5), CELL * (j * 32 + cz + 0.5)
				if inHill(c, x, z) then
					-- (but where the ground's lower than the road: there a bank before the portal ends)
					local g = if fit and height then height(x, z) else nil
					if not g or g >= low[c] then
						continue
					end
				end
			end
			local most, solid = high[c], low[c]
			if d > bend and height then
				-- (the ground where the slope ends, straight out from the road: still lower than a bank, or higher than a cutting? By as much, bit by bit)
				local on = (reach - d) / d
				local g = height(CELL * (i * 32 + cx + 0.5) + nearX[c] * on, CELL * (j * 32 + cz + 0.5) + nearZ[c] * on)
				if g then
					local part, still = (d - bend) / (reach - bend), (reach - d) / slope
					most += part * math.clamp(g - most - still, 0, FOOT)
					solid -= part * math.clamp(solid - still - g, 0, FOOT)
				end
			end
			if d < 0.05 and not bare then
				local inner, inside = cx > 1 and cx < 30 and cz > 1 and cz < 30, true
				for w = 1, #ROUND do
					local n: any = if inner then c + ROUND[w] else beyond(c, RX[w], RZ[w])
					if not n or off[n] >= 0.05 then
						inside = false
						break
					end
				end
				if inside then
					most -= DIP - SINK
				end
			end
			most = floor(most * 50 + 0.5) / 50
			local fill: number? = nil
			if fit then
				local up = floor(solid * 50 + 0.5) / 50
				-- (where that's as good as the cut: just as high on the road and right beside it; further out in the strip a hair under it, for
				-- GroundCells.together to know how far)
				if up > most - 0.05 then
					up = if d <= CELL or d > beside then most elseif d > LOOK then most - OUTER else most - EDGE
				end
				fill = floor(up * 50 + 0.5) / 50
			end
			out[at], some = { cut = most, fill = fill, zone = if d < 0.05 then 1 elseif d <= beside then 2 else 3 }, true
		end
		if some then
			pages[i .. "," .. j] = out
		end
	end
	return pages
end

return GroundShape
