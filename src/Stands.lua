--[[
	Stands: What stands on the ground by a road or a track, or under it: its bridge's piers and towers, its wires' masts, its
	signals. It's kept with that road or track (its record's `stands`), whatever it's built from, so that what's built there
	later can tell what's in its way: those are built again, and make way (see Network). And what stands by one keeps clear of
	what stands by another (see Trackside, Bridges).

	Each is { x, z, turn, across, along, foot, top }: its middle in plan; how its own x is turned from the world's (about y, in
	radians), how far it reaches either way along that, and along its own z; and the heights of its foot and its top. (To a tenth of
	a stud: a few of them take little room in what's kept.)

	A surface, what a road, ramp or track takes up, is { hp (its path: see RoadContext.pathHelper), lo, hi (how far out it reaches to
	its left and to its right), under (how far under its path what carries it does), cap (how much further the tops of its bridge's piers
	may), at(out, s) (how far it does `out` to its right, s along it), off(q, out, s) (how far over its path it lies there itself, at q: where
	it's banked, or bends on a slope; nil: level with it), more(s, sure) (how much further out it reaches there, to its right and to its left:
	at the most, or for sure; nil: no further anywhere), most (the most of those), runs(s) (whether a bridge carries it there), room (how high
	over it whatever's lower is in its way; nil: 9 studs), corners (the rounded corners at its intersections, past its edges and the other
	road's: { pts (in plan: where those edges meet, then along the curb round to the other), grow (how wide the sidewalk round that is),
	y, s (how high the road is there, and how far along it) }), gear() (what stands beside it at its level crossings, signs and gates: a list like
	`stands`) }.
]]

local Stands: any = {}

-- how far over a surface what's in its way has its foot at the most (higher up, it stands on something over it), and how near
-- two things may stand
local ROOM, APART = 9, 0.3
-- how tall a part has to be to be one of these, and how tall each of those a leg that leans is taken as
local TALL, LEG = 4, 15
-- the sharpest bend a road's edges run on round to meet at a corner (sharper, it's cut off: see the Miter Limit)
local SHARP = math.rad(45)

local function tenth(v: number): number
	return math.round(v * 10) / 10 + 0
end

-- What stands at `at` (in plan), its own x along `right` (level).
function Stands.new(at: any, right: any, across: number, along: number, foot: number, top: number): { number }
	return {
		tenth(at.X), tenth(at.Z), math.round(math.atan2(-right.Z, right.X) * 100) / 100 + 0,
		tenth(across), tenth(along), tenth(foot), tenth(top),
	}
end

-- What's kept with a road (as read: anything) as a list of them, moved by `by` (what its model has been since); nil: none was kept.
function Stands.read(raw: any, by: any): { any }?
	if type(raw) ~= "table" then
		return nil
	end
	local out = {}
	for _, st in raw do
		local ok = type(st) == "table"
		for i = 1, 7 do
			ok = ok and type(st[i]) == "number"
		end
		if ok then
			local at = by * Vector3.new(st[1], st[6], st[2])
			local right = by:VectorToWorldSpace(Vector3.new(math.cos(st[3]), 0, -math.sin(st[3])))
			table.insert(out, Stands.new(at, right, st[4], st[5], at.Y, at.Y + st[7] - st[6]))
		end
	end
	return out
end

-- `list` mirrored across x = 0 (see Mirror): a copy.
function Stands.mirrored(list: any): any
	if type(list) ~= "table" then
		return list
	end
	local out = {}
	for i, st in list do
		out[i] = { -st[1] + 0, st[2], -st[3] + 0, st[4], st[5], st[6], st[7] }
	end
	return out
end

-- Surface U's pieces a few at a time, each lot in the box round them: { first, last, x0, z0, x1, z1 }; and its corners, each by itself:
-- { 1, 0, x0, z0, x1, z1, that corner } (worked out once).
local function boxesOf(U: any): { any }
	if not U.boxes then
		local segs = U.hp.segs
		-- (and out to its corners: see cornerOf)
		local reach = (math.max(-U.lo, U.hi, 0) + (if U.more then U.most else 0)) / math.cos(SHARP / 2)
		U.boxes = {}
		for first = 1, #segs, 16 do
			local last = math.min(first + 15, #segs)
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for i = first, last do
				local a, b = segs[i].a, segs[i].b
				x0, x1 = math.min(x0, a.X, b.X), math.max(x1, a.X, b.X)
				z0, z1 = math.min(z0, a.Z, b.Z), math.max(z1, a.Z, b.Z)
			end
			table.insert(U.boxes, { first, last, x0 - reach, z0 - reach, x1 + reach, z1 + reach })
		end
		for _, corner in U.corners or {} do
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for _, q in corner.pts do
				x0, z0, x1, z1 = math.min(x0, q.X), math.min(z0, q.Z), math.max(x1, q.X), math.max(z1, q.Z)
			end
			local grow = corner.grow
			table.insert(U.boxes, { 1, 0, x0 - grow, z0 - grow, x1 + grow, z1 + grow, corner })
		end
	end
	return U.boxes
end

-- Whether plan point (x, z) is on a corner, or within `room` studs of its curb (less than 0: that far in from it).
local function onCorner(corner: any, x: number, z: number, room: number): boolean
	local pts = corner.pts
	local n, inside, near = #pts, false, math.huge
	for i, a in pts do
		local b = pts[i % n + 1]
		if (a.Z > z) ~= (b.Z > z) and x < a.X + (b.X - a.X) * (z - a.Z) / (b.Z - a.Z) then
			inside = not inside
		end
		-- (the first and the last of its sides run along the two roads: it goes on over those)
		if i > 1 and i < n then
			local dx, dz = b.X - a.X, b.Z - a.Z
			local t = math.clamp(((x - a.X) * dx + (z - a.Z) * dz) / math.max(dx * dx + dz * dz, 1e-9), 0, 1)
			near = math.min(near, math.sqrt((x - a.X - dx * t) ^ 2 + (z - a.Z - dz * t) ^ 2))
		end
	end
	return if inside then near >= -room else near <= room
end

-- Whether any of surface U may lie within `room` studs of the line from a to b (in plan): where it doesn't, it's nowhere near.
function Stands.near(U: any, a: any, b: any, room: number): boolean
	local x0, x1, z0, z1 = math.min(a.X, b.X) - room, math.max(a.X, b.X) + room, math.min(a.Z, b.Z) - room, math.max(a.Z, b.Z) + room
	for _, box in boxesOf(U) do
		if box[3] <= x1 and box[5] >= x0 and box[4] <= z1 and box[6] >= z0 then
			return true
		end
	end
	return false
end

-- How much further from a bend of U's path than its half width a corner there reaches on the outside, i the piece before it: its sides run on to
-- meet, or, round a sharper bend, the corner's cut off square.
local function cornerOf(U: any, i: number): number
	local segs = U.hp.segs
	U.bends = U.bends or {}
	if not U.bends[i] then
		local a, b = segs[i].d, (segs[i + 1] or segs[1]).d
		local flat = math.max(math.sqrt((a.X * a.X + a.Z * a.Z) * (b.X * b.X + b.Z * b.Z)), 1e-9)
		local half = math.acos(math.clamp((a.X * b.X + a.Z * b.Z) / flat, -1, 1)) / 2
		U.bends[i] = if half <= SHARP / 2 then 1 / math.cos(half) else math.cos(half)
	end
	return U.bends[i]
end

-- Calls fn with the height of surface U at plan point (x, z), how far out to its right that is and how far along it, and whether that's one
-- of its corners, if it's on it or within `room` studs of its edge (less than 0: that far in from it): at each of its levels there, till fn
-- returns true. Returns whether it did.
function Stands.heights(U: any, x: number, z: number, room: number, fn: (number, number, number, boolean) -> boolean): boolean
	local segs, closed = U.hp.segs, U.hp.closed
	local more = math.max(room, 0)
	for _, box in boxesOf(U) do
		if x < box[3] - more or x > box[5] + more or z < box[4] - more or z > box[6] + more then
			continue
		end
		for i = box[1], box[2] do
			local sg = segs[i]
			local dx, dz = sg.d.X, sg.d.Z
			local flat = dx * dx + dz * dz
			if flat > 1e-12 then
				local on = ((x - sg.a.X) * dx + (z - sg.a.Z) * dz) / flat
				local t = math.clamp(on, 0, sg.len)
				local ox, oz = x - sg.a.X - dx * t, z - sg.a.Z - dz * t
				local out = ox * sg.r.X + oz * sg.r.Z
				local s = U.hp.cum[i] + t
				local lo, hi = U.lo - room, U.hi + room
				if U.more and (out < lo or out > hi) and out > lo - U.most and out < hi + U.most then
					local right, left = U.more(s, room < 0)
					lo, hi = lo - left, hi + right
				end
				-- (past the path's end: not on it, but for the room; round the outside of a bend, between two of its pieces: on it, as far out as
				-- its corner reaches)
				local far = math.abs(on - t)
				local here = out >= lo and out <= hi
				if far > 0.02 then
					if not closed and (i == 1 and on < 0 or i == #segs and on > sg.len) then
						here = here and far * math.sqrt(flat) <= more + 0.02
					else
						local off = math.sqrt(ox * ox + oz * oz)
						here = off <= (if out >= 0 then hi else -lo) * cornerOf(U, if on > sg.len then i elseif i > 1 then i - 1 else #segs)
						out = if out >= 0 then off else -off
					end
				end
				if here and fn(sg.a.Y + sg.d.Y * t, out, s, false) then
					return true
				end
			end
		end
		local corner: any = box[7]
		if corner and onCorner(corner, x, z, room + corner.grow) and fn(corner.y, U.hi, corner.s, true) then
			return true
		end
	end
	return false
end

-- Whether `st` stands in the way of surface U: on it, or under it and up into what carries it.
function Stands.inWay(st: { number }, U: any): boolean
	local reach, near = st[4] + st[5], false
	for _, box in boxesOf(U) do
		near = near or (st[1] > box[3] - reach and st[1] < box[5] + reach and st[2] > box[4] - reach and st[2] < box[6] + reach)
	end
	if not near then
		return false
	end
	local c, s = math.cos(st[3]), math.sin(st[3])
	local function meets(y: number): boolean
		return st[7] > y - U.under - (U.cap or 0) and st[6] < y + (U.room or ROOM)
	end
	local n, m = math.max(math.ceil(st[4] / 0.75), 1), math.max(math.ceil(st[5] / 0.75), 1)
	for i = -n, n do
		for j = -m, m do
			local a, b = st[4] * i / n, st[5] * j / m
			if Stands.heights(U, st[1] + a * c + b * s, st[2] - a * s + b * c, 0, meets) then
				return true
			end
		end
	end
	return false
end

-- Whether a and b stand within `gap` studs of one another.
function Stands.touch(a: { number }, b: { number }, gap: number?): boolean
	if a[6] >= b[7] or b[6] >= a[7] then
		return false
	end
	local room = gap or APART
	local dx, dz = b[1] - a[1], b[2] - a[2]
	local reach = a[4] + a[5] + b[4] + b[5] + room
	if dx * dx + dz * dz > reach * reach then
		return false
	end
	local ac, as, bc, bs = math.cos(a[3]), math.sin(a[3]), math.cos(b[3]), math.sin(b[3])
	for _, u in { { ac, -as }, { as, ac }, { bc, -bs }, { bs, bc } } do
		local mine = a[4] * math.abs(u[1] * ac - u[2] * as) + a[5] * math.abs(u[1] * as + u[2] * ac)
		local yours = b[4] * math.abs(u[1] * bc - u[2] * bs) + b[5] * math.abs(u[1] * bs + u[2] * bc)
		if math.abs(dx * u[1] + dz * u[2]) >= mine + yours + room then
			return false
		end
	end
	return true
end

-- What of a road's or track's model stands so, by its parts as they are (names: which): { those }.
local function among(root: any, names: { [string]: number }): { any }
	local list: { any } = {}
	for _, p in root:GetDescendants() do
		local more = p:IsA("BasePart") and names[p.Name]
		if not more then
			continue
		end
		-- (its long way up, and the other two)
		local cf, size = p.CFrame, p.Size
		local axes = { { cf.XVector, size.X }, { cf.YVector, size.Y }, { cf.ZVector, size.Z } }
		table.sort(axes, function(a: any, b: any): boolean
			return math.abs(a[1].Y) * a[2] > math.abs(b[1].Y) * b[2]
		end)
		local up, long = axes[1][1], axes[1][2]
		up = if up.Y < 0 then -up else up
		local tall = up.Y * long
		if tall < TALL then
			continue
		end
		local low = cf.Position - up * (long / 2)
		-- (one that leans, a few of them one over another, each as far out as it is there)
		local n = if Vector3.new(up.X, 0, up.Z).Magnitude * long > 0.5 then math.clamp(math.ceil(tall / LEG), 1, 8) else 1
		local step = up * (long / n)
		local lean = Vector3.new(step.X, 0, step.Z)
		for i = 1, if lean.Magnitude * n > 0.5 then n else 0 do
			local wide = math.max(axes[2][2], axes[3][2]) / 2
			local foot = low + step * (i - 1)
			table.insert(list, Stands.new(foot + lean / 2, lean.Unit, lean.Magnitude / 2 + wide + more, wide + more, foot.Y, foot.Y + step.Y))
		end
		if lean.Magnitude * n <= 0.5 then
			local a, b = axes[2], axes[3]
			local right = Vector3.new(a[1].X, 0, a[1].Z)
			table.insert(list, Stands.new(cf.Position, if right.Magnitude > 1e-3 then right.Unit else Vector3.xAxis, a[2] / 2 + more, b[2] / 2 + more,
				low.Y, low.Y + tall))
		end
	end
	-- (one on top of another: one)
	table.sort(list, function(a: any, b: any): boolean
		for i, k in { 6, 1, 2, 4, 5, 7, 3 } do
			if a[k] ~= b[k] then
				return a[k] < b[k]
			end
		end
		return false
	end)
	local out = {}
	for _, st in list do
		local on = nil
		for _, o in out do
			if math.abs(o[1] - st[1]) < 1.5 and math.abs(o[2] - st[2]) < 1.5 and st[6] <= o[7] + 0.5 then
				on = o
				break
			end
		end
		if on then
			local off = math.sqrt((on[1] - st[1]) ^ 2 + (on[2] - st[2]) ^ 2)
			off = if off > 0.2 then off else 0
			on[4], on[5], on[7] = math.max(on[4], tenth(st[4] + off)), math.max(on[5], tenth(st[5] + off)), math.max(on[7], st[7])
		else
			table.insert(out, st)
		end
	end
	return out
end

-- The piers, abutments and towers of a bridge just built (its Model, each part still by itself).
-- (a pier's column with its footing round it)
local PIERS = { BridgePier = 0.75, BridgeAbutment = 0, BridgeTower = 0 }
function Stands.ofBridge(bridge: any): { any }
	return among(bridge, PIERS)
end

-- What stands by a road or track built before it was kept with it, found among its parts (those made one union or mesh: in the box
-- round them all).
local OLD = { BridgePier = 0.75, BridgeAbutment = 0, BridgeTower = 0, WireMast = 0.2, SignalPost = 0.6 }
function Stands.found(model: any): { any }
	local out = {}
	for _, name in { "Bridge", "OverheadWires", "RailSignals" } do
		local holder = model and model:FindFirstChild(name)
		if holder then
			for _, st in among(holder, OLD) do
				table.insert(out, st)
			end
		end
	end
	return out
end

return Stands
