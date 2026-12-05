--[[
	Colliders: the parts a road's meshes leave underneath to collide (Generated Mesh Collision on Invisible Parts: see
	GeneratedMeshes.convert) made fewer, where nothing a player, a car or a raycast meets changes (Colliders.simplify):
	- the two wedges filling a level bend (each box cut back to the inside of the bend, a wedge out to the bisector: see
	  roadSurface): each box runs on over its own wedge instead, the two boxes overlapping on the inside of the bend
	  just where the wedges met, so they cover just what the four did;
	- boxes in a row, alike across and lined up end to end, touching or at most a groove apart (a Detailed sidewalk's
	  tiles): one box from the first to the last, the grooves (GROOVE wide at most) filled;
	- then a part lying wholly inside another (a tiled sidewalk's groove floor, inside its tiles once they're one).
	Only parts alike where collision tells them apart (colliding, taking raycasts and touches alike, of one collision
	group, material and physical properties: a material sets friction), and only plain ones (nothing on them, no
	attributes or tags).
]]

local Config = require(script.Parent.Config)

local CollectionService = Config.CollectionService
local MAX_PART = Config.MAX_PART

-- how far apart (studs) points may be and still meet, how wide a gap boxes in a row may have between them, and the size
-- of the cells parts are found by
local SLACK, GROOVE, CELL = 1e-3, 0.15, 32

local Colliders = {}

local function plain(p: any): boolean
	return #p:GetChildren() == 0 and next(p:GetAttributes()) == nil and #CollectionService:GetTags(p) == 0
end

-- what tells parts apart to collision
local function physicsOf(p: any): string
	return table.concat({
		tostring(p.CanCollide), tostring(p.CanQuery), tostring(p.CanTouch), p.CollisionGroup, p.Material.Name,
		p.MaterialVariant, tostring(p.CustomPhysicalProperties),
	}, "|")
end

-- a part's frame axes (world)
local function axesOf(cf: any): { any }
	return { cf:VectorToWorldSpace(Vector3.xAxis), cf:VectorToWorldSpace(Vector3.yAxis), cf:VectorToWorldSpace(Vector3.zAxis) }
end

-- whether point q lies in block or wedge p (to within SLACK)
local function inside(p: any, q: any): boolean
	local l = p.CFrame:PointToObjectSpace(q)
	local h = p.Size / 2
	if math.abs(l.X) > h.X + SLACK or math.abs(l.Y) > h.Y + SLACK or math.abs(l.Z) > h.Z + SLACK then
		return false
	end
	-- (a wedge: under its slope, which rises from its front bottom edge to its back top one)
	return p.ClassName ~= "WedgePart" or l.Y * h.Z - l.Z * h.Y <= SLACK * math.sqrt(h.Y * h.Y + h.Z * h.Z)
end

-- whether two lists of 4 corners are the same points (in any order)
local function sameCorners(a: { any }, b: { any }): boolean
	for _, p in a do
		local found = false
		for _, q in b do
			if (p - q).Magnitude <= SLACK then
				found = true
				break
			end
		end
		if not found then
			return false
		end
	end
	return true
end

-- Points by where they are: add(p, value); near(p) = the values added within SLACK of p.
local function newIndex(): any
	local cells: { [number]: { any } } = {}
	local size = 4 * SLACK
	local function key(x: number, y: number, z: number): number
		return x * 73856093 + y * 19349663 + z * 83492791
	end
	local function add(p: any, value: any)
		local k = key(math.floor(p.X / size), math.floor(p.Y / size), math.floor(p.Z / size))
		cells[k] = cells[k] or {}
		table.insert(cells[k], { p, value })
	end
	local function near(p: any): { any }
		local out = {}
		local x, y, z = math.floor(p.X / size), math.floor(p.Y / size), math.floor(p.Z / size)
		for dx = -1, 1 do
			for dy = -1, 1 do
				for dz = -1, 1 do
					for _, e in cells[key(x + dx, y + dy, z + dz)] or {} do
						if (e[1] - p).Magnitude <= SLACK then
							table.insert(out, e[2])
						end
					end
				end
			end
		end
		return out
	end
	return { add = add, near = near }
end

-- A wedge's faces (see emitRightWedge): its back (the leg across, local +Z) and its slope (the hypotenuse), each as
-- { corners, middle, outward normal }.
local function wedgeFaces(w: any): (any, any)
	local cf, h = w.CFrame, w.Size / 2
	local function at(x: number, y: number, z: number): any
		return cf * Vector3.new(x * h.X, y * h.Y, z * h.Z)
	end
	local ax = axesOf(cf)
	local back = { { at(-1, -1, 1), at(1, -1, 1), at(1, 1, 1), at(-1, 1, 1) }, at(0, 0, 1), ax[3] }
	local slope = { { at(-1, -1, -1), at(1, -1, -1), at(1, 1, 1), at(-1, 1, 1) }, cf.Position, (ax[2] * h.Z - ax[3] * h.Y).Unit }
	return back, slope
end

-- A box's face across axis k (1..3) at side s (1 or -1): { corners, middle, outward normal }.
local function boxFace(b: any, k: number, s: number): any
	local ax, h = axesOf(b.CFrame), b.Size / 2
	local hs = { h.X, h.Y, h.Z }
	local i, j = k % 3 + 1, (k + 1) % 3 + 1
	local mid = b.Position + ax[k] * (s * hs[k])
	local corners = {}
	for _, c in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		table.insert(corners, mid + ax[i] * (c[1] * hs[i]) + ax[j] * (c[2] * hs[j]))
	end
	return { corners, mid, ax[k] * s }
end

-- Box b run on by `by` studs past its face across axis k at side s.
local function lengthen(b: any, k: number, s: number, by: number)
	local ax = axesOf(b.CFrame)
	local size = b.Size
	b.Size = Vector3.new(size.X + (if k == 1 then by else 0), size.Y + (if k == 2 then by else 0), size.Z + (if k == 3 then by else 0))
	b.CFrame = b.CFrame + ax[k] * (s * by / 2)
end

-- the bend's wedges run over by their boxes (see above); returns the parts taken out
local function bends(parts: { any }, gone: { [any]: boolean }): number
	local boxes, slopes = newIndex(), newIndex()
	local wedges = {}
	for _, p in parts do
		if p.ClassName == "Part" and p.Shape == Enum.PartType.Block then
			for k = 1, 3 do
				for _, s in { 1, -1 } do
					local f = boxFace(p, k, s)
					boxes.add(f[2], { part = p, k = k, s = s, face = f })
				end
			end
		elseif p.ClassName == "WedgePart" then
			local back, slope = wedgeFaces(p)
			table.insert(wedges, { part = p, back = back, slope = slope })
			slopes.add(slope[2], wedges[#wedges])
		end
	end
	-- the box a wedge fills out: its face against the wedge's back, facing it
	local function boxOf(w: any): any?
		for _, e in boxes.near(w.back[2]) do
			if not gone[e.part] and e.face[3]:Dot(w.back[3]) < -0.999 and sameCorners(e.face[1], w.back[1])
				and physicsOf(e.part) == physicsOf(w.part)
			then
				return e
			end
		end
		return nil
	end
	local taken = 0
	for _, w in wedges do
		if not gone[w.part] then
			-- (its partner: the wedge across the bisector, sharing its slope face, facing it)
			local other = nil
			for _, o in slopes.near(w.slope[2]) do
				if o ~= w and not gone[o.part] and o.slope[3]:Dot(w.slope[3]) < -0.999 and sameCorners(o.slope[1], w.slope[1]) then
					other = o
					break
				end
			end
			local b1, b2 = other and boxOf(w), other and boxOf(other)
			if other and b1 and b2 and b1.part ~= b2.part and physicsOf(b1.part) == physicsOf(b2.part) then
				-- each box run on over its wedge covers the rest of that run too, past the bisector: there it must lie in
				-- the other wedge or the other box (as it does round a level bend)
				local ok = true
				for _, pair in { { w, b1, other, b2 }, { other, b2, w, b1 } } do
					local wd, bx, ow, ob = pair[1], pair[2], pair[3], pair[4]
					local by = wd.part.Size.Z
					local n = bx.face[3]
					local cf, h = wd.part.CFrame, wd.part.Size / 2
					for _, x in { -1, 1 } do
						local p = cf * Vector3.new(x * h.X, h.Y, h.Z)
						local q = cf * Vector3.new(x * h.X, -h.Y, -h.Z)
						local far = p + n * by
						for _, t in { far, (p + far) / 2, (q + far) / 2, (p + q + far) / 3 } do
							if not (inside(ow.part, t) or inside(ob.part, t)) then
								ok = false
							end
						end
					end
				end
				local function along(e: any): number
					local size = e.part.Size
					return if e.k == 1 then size.X elseif e.k == 2 then size.Y else size.Z
				end
				if ok and along(b1) + w.part.Size.Z <= MAX_PART and along(b2) + other.part.Size.Z <= MAX_PART then
					lengthen(b1.part, b1.k, b1.s, w.part.Size.Z)
					lengthen(b2.part, b2.k, b2.s, other.part.Size.Z)
					for _, x in { w.part, other.part } do
						gone[x] = true
						x:Destroy()
						taken += 1
					end
				end
			end
		end
	end
	return taken
end

-- boxes in a row made one (see above); returns the parts taken out
local function rows(parts: { any }, gone: { [any]: boolean }): number
	local function canon(v: any): any
		local first = if math.abs(v.X) > 1e-6 then v.X elseif math.abs(v.Y) > 1e-6 then v.Y else v.Z
		return if first < 0 then -v else v
	end
	local function fmt(v: any): string
		return string.format("%.3f,%.3f,%.3f", v.X, v.Y, v.Z)
	end
	local taken = 0
	for k = 1, 3 do
		local groups: { [string]: { any } } = {}
		for _, p in parts do
			if not gone[p] and p.ClassName == "Part" and p.Shape == Enum.PartType.Block then
				local ax = axesOf(p.CFrame)
				local hs = { p.Size.X / 2, p.Size.Y / 2, p.Size.Z / 2 }
				local dir = canon(ax[k])
				local across = {}
				for _, j in { k % 3 + 1, (k + 1) % 3 + 1 } do
					table.insert(across, fmt(canon(ax[j])) .. "x" .. string.format("%.3f", hs[j]))
				end
				table.sort(across)
				local at = p.Position:Dot(dir)
				local key = table.concat({ fmt(dir), across[1], across[2], fmt(p.Position - dir * at), physicsOf(p) }, "/")
				groups[key] = groups[key] or {}
				table.insert(groups[key], { part = p, at = at, half = hs[k], k = k, dir = dir })
			end
		end
		for _, list in groups do
			if #list >= 2 then
				table.sort(list, function(a: any, b: any): boolean
					return a.at < b.at
				end)
				local run = list[1]
				local lo, hi = run.at - run.half, run.at + run.half
				local function close()
					local p = run.part
					local len = hi - lo
					local size = p.Size
					p.Size = Vector3.new(if run.k == 1 then len else size.X, if run.k == 2 then len else size.Y, if run.k == 3 then len else size.Z)
					p.CFrame = p.CFrame + run.dir * ((lo + hi) / 2 - run.at)
				end
				for i = 2, #list do
					local e = list[i]
					local elo, ehi = e.at - e.half, e.at + e.half
					if elo - hi <= GROOVE and math.max(hi, ehi) - lo <= MAX_PART then
						hi = math.max(hi, ehi)
						gone[e.part] = true
						e.part:Destroy()
						taken += 1
					else
						close()
						run, lo, hi = e, elo, ehi
					end
				end
				close()
			end
		end
	end
	return taken
end

-- parts lying wholly inside another taken out; returns how many
local function within(parts: { any }, gone: { [any]: boolean }): number
	local cells: { [number]: { any } } = {}
	local function key(x: number, y: number, z: number): number
		return ((x + 32768) * 65536 + (y + 32768)) * 65536 + (z + 32768)
	end
	local live = {}
	for _, p in parts do
		if not gone[p] and (p.ClassName == "WedgePart" or (p.ClassName == "Part" and p.Shape == Enum.PartType.Block)) then
			local cf, h = p.CFrame, p.Size / 2
			local corners = {}
			for _, x in { -1, 1 } do
				for _, y in { -1, 1 } do
					for _, z in { -1, 1 } do
						if not (p.ClassName == "WedgePart" and y > 0 and z < 0) then
							table.insert(corners, cf * Vector3.new(x * h.X, y * h.Y, z * h.Z))
						end
					end
				end
			end
			local lo, hi = corners[1], corners[1]
			for _, c in corners do
				lo, hi = lo:Min(c), hi:Max(c)
			end
			local s = { part = p, corners = corners, lo = lo, hi = hi, mid = (lo + hi) / 2 }
			table.insert(live, s)
			for x = math.floor(lo.X / CELL), math.floor(hi.X / CELL) do
				for y = math.floor(lo.Y / CELL), math.floor(hi.Y / CELL) do
					for z = math.floor(lo.Z / CELL), math.floor(hi.Z / CELL) do
						local kk = key(x, y, z)
						cells[kk] = cells[kk] or {}
						table.insert(cells[kk], s)
					end
				end
			end
		end
	end
	local taken = 0
	for _, s in live do
		local p = s.part
		-- (a part it lies in reaches its middle, so is among those found by the cell there)
		for _, o in cells[key(math.floor(s.mid.X / CELL), math.floor(s.mid.Y / CELL), math.floor(s.mid.Z / CELL))] or {} do
			local q = o.part
			if o ~= s and not gone[q] and (q.CanCollide or not p.CanCollide) and (q.CanQuery or not p.CanQuery)
				and (q.CanTouch or not p.CanTouch) and (q.CollisionGroup == p.CollisionGroup or not p.CanCollide)
				and s.lo.X >= o.lo.X - SLACK and s.lo.Y >= o.lo.Y - SLACK and s.lo.Z >= o.lo.Z - SLACK
				and s.hi.X <= o.hi.X + SLACK and s.hi.Y <= o.hi.Y + SLACK and s.hi.Z <= o.hi.Z + SLACK
			then
				local all = true
				for _, c in s.corners do
					if not inside(q, c) then
						all = false
						break
					end
				end
				if all then
					gone[p] = true
					p:Destroy()
					taken += 1
					break
				end
			end
		end
	end
	return taken
end

-- Makes parts (those left to collide under a road's meshes, invisible) fewer (see above). Returns how many it took
-- out.
function Colliders.simplify(parts: { any }): number
	local list = {}
	for _, p in parts do
		if p.Parent and plain(p) then
			table.insert(list, p)
		end
	end
	local gone: { [any]: boolean } = {}
	local taken = bends(list, gone)
	taken += rows(list, gone)
	taken += within(list, gone)
	return taken
end

return Colliders
