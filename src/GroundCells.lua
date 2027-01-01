--[[
	GroundCells: Terrain read, worked out and written, cell by cell (see Ground): a box of cells, a page at a time (see GroundShape for how pages
	and columns are numbered). Always by its channels where Studio has them, so custom terrain materials and shorelines stay what they are, and only
	the smallest box round what changes is written.
	A box: { x, z (its first column, in cells), y0 (its lowest cell), ny (how many up), mat, occ, water }: the last three buffers, a cell each: its
	material (its slot in the place's terrain materials, a byte; 0: no ground), and how full of ground and how full of water it is (in 256ths, two
	bytes each). Column c (0 to 1023), layer l from the lowest up: cell c + 1024 * l.
	A cell by itself is a number (see value), and where it is in its page another: c + 1024 * (iy + 8192), iy its place on the grid upwards.
]]

local Config = require(script.Parent.Config)

local GroundCells: any = {}

local floor, min, max, huge = math.floor, math.min, math.max, math.huge
local LAYER, LOW = 1024, 8192
GroundCells.LAYER, GroundCells.LOW = LAYER, LOW

-- (Roblox's own terrain materials, for a Studio that can't say which slot each is in)
local OWN = {
	"Asphalt", "Basalt", "Brick", "Cobblestone", "Concrete", "CrackedLava", "Glacier", "Grass", "Ground", "Ice", "LeafyGrass", "Limestone", "Mud",
	"Pavement", "Rock", "Salt", "Sand", "Sandstone", "Slate", "Snow", "WoodPlanks",
}

-- How full a cell is to be for the ground's surface to lie h studs over its middle (0 to 1): with Config.GROUND.SINK and DIP, all there is that goes
-- by how Studio draws terrain. As measured there: a cell with any ground in it has that as far as its middle at least, and from there on 4 studs times how full it
-- is, to every side where the next one has none (so a full one reaches 2 studs beyond its own faces); the surface runs from one such spot to the next.
function GroundCells.occupancy(h: number): number
	return math.clamp(h / 4, 0, 1)
end
local occupancy = GroundCells.occupancy
-- (the other way round: how high over its middle the surface lies in a cell that full, none over it)
local function surface(full: number): number
	return 4 * full
end
GroundCells.surface = surface
-- (how many studs over that it comes here and there in those that Studio draws rough, or in steps: Brick and WoodPlanks have one height a cell)
local ROUGH = { Rock = 1.05, Basalt = 0.75, Slate = 0.4, Ice = 0.5, Concrete = 1, Pavement = 0.5, Cobblestone = 0.3, Brick = 2, WoodPlanks = 2 }
-- How many studs lower than other ground what's made of that (a material; nil: none) has to lie to stay under a road; and how far from a tunnel's bore the
-- middle of a cell may be for some of it to come into that.
function GroundCells.lower(material: any): number
	return if material then max((ROUGH[material.Name] or 0) - Config.GROUND.SINK + 0.1, 0) else 0
end
GroundCells.FAR = 5.6
-- (the same of a slot, in 256ths of a cell's ground)
local lowers: { [number]: number } = {}
local function lower(slot: number): number
	local by = lowers[slot]
	if not by then
		by = math.ceil(GroundCells.lower(GroundCells.madeOf(slot)) * 64)
		lowers[slot] = by
	end
	return by
end
GroundCells.rough = lower
local function level(full: number): number
	return floor(full * 256 + 0.5)
end

-- A cell as a number, and back: its material's slot, how full of ground and of water it is, in 256ths.
function GroundCells.value(slot: number, solid: number, water: number): number
	return slot + 64 * solid + 32768 * water
end
function GroundCells.parts(v: number): (number, number, number)
	return v % 64, v // 64 % 512, v // 32768
end

-- The place's terrain materials: of (a material's name: its slot), base (a slot: the material it's made from), known: whether the slots are Studio's own
-- (else they're numbered here, and there are no custom ones).
function GroundCells.materials(): any
	local terrain: any = workspace.Terrain
	local found: any = { of = {}, base = {}, known = false }
	pcall(function()
		for slot = 2, 63 do
			local base = terrain:GetMaterialSlot(slot)
			if base then
				found.base[slot] = base
				if slot <= 22 and not found.of[base.Name] then
					found.of[base.Name], found.known = slot, true
				end
			end
		end
	end)
	if not found.known then
		for i, name in OWN do
			found.of[name], found.base[i + 1] = i + 1, (Enum.Material :: any)[name]
		end
	end
	return found
end

-- (whether Studio says which slot each material is in: asked once, it doesn't change)
local slots: boolean? = nil
local function knows(): boolean
	if slots == nil then
		slots = GroundCells.materials().known
	end
	return slots == true
end
-- The material a cell's is made from, by its slot (Grass where that can't be told, as ReadVoxels says).
function GroundCells.madeOf(slot: number): any
	if knows() then
		local ok, base = pcall(function(): any
			return (workspace.Terrain :: any):GetMaterialSlot(slot)
		end)
		return if ok and base then base else Enum.Material.Grass
	end
	return GroundCells.materials().base[slot] or Enum.Material.Grass
end

-- (terrain ends that many cells from the middle of the world, 128,000 studs: further out there's none, and Studio can't be asked)
local ENDS = 32000
-- Calls put(a, b, c, slot, solid, water) for each cell with anything in it of nx by ny by nz from x, y, z (on the grid; a, b, c from 0).
function GroundCells.each(x: number, y: number, z: number, nx: number, ny: number, nz: number, put: any)
	if min(x, y, z) < -ENDS or max(x + nx, y + ny, z + nz) > ENDS then
		return
	end
	local terrain: any = workspace.Terrain
	local lo = Vector3.new(x * 4, y * 4, z * 4)
	local region = Region3.new(lo, lo + Vector3.new(nx * 4, ny * 4, nz * 4))
	local known = knows()
	local ok, got = pcall(function(): any
		return terrain:ReadVoxelChannels(region, 4, { if known then "SolidMaterialIndex" else "SolidMaterial", "SolidOccupancy", "LiquidOccupancy" })
	end)
	if known and not ok then
		-- (never by ReadVoxels then: it calls the place's own materials Grass, and that would be written back)
		error("Studio couldn't read the terrain there, so nothing was changed: " .. tostring(got), 0)
	end
	local mats: any, solids: any, waters: any
	if ok then
		mats, solids, waters = if known then got.SolidMaterialIndex else got.SolidMaterial, got.SolidOccupancy, got.LiquidOccupancy
	else
		mats, solids = terrain:ReadVoxels(region, 4)
	end
	local named = not (ok and known)
	local of = if named then GroundCells.materials().of else nil
	for a = 1, nx do
		for b = 1, ny do
			local ms, ss, ws = mats[a][b], solids[a][b], waters and waters[a][b]
			for c = 1, nz do
				local slot, solid, water = ms[c], level(ss[c]), if ws then level(ws[c]) else 0
				if named then
					if slot == Enum.Material.Water then
						water, solid = max(water, solid), 0
					end
					slot = of[slot.Name] or 0
				end
				if solid == 0 or slot < 2 then
					slot, solid = 0, 0
				end
				if solid > 0 or water > 0 then
					put(a - 1, b - 1, c - 1, slot, solid, water)
				end
			end
		end
	end
end

local function placeOf(page: string): (number, number)
	local i, j = string.match(page, "^(%-?%d+),(%-?%d+)$")
	return (tonumber(i) :: number) * 32, (tonumber(j) :: number) * 32
end

-- The cells of `page` from cell y0 up to y1, as they are now: a box.
function GroundCells.read(page: string, y0: number, y1: number): any
	local x, z = placeOf(page)
	local ny = max(y1 - y0 + 1, 1)
	local mat, occ, wet = buffer.create(LAYER * ny), buffer.create(2 * LAYER * ny), buffer.create(2 * LAYER * ny)
	GroundCells.each(x, y0, z, 32, ny, 32, function(a: number, b: number, c: number, slot: number, solid: number, water: number)
		local i = a + 32 * c + LAYER * b
		buffer.writeu8(mat, i, slot)
		buffer.writeu16(occ, 2 * i, solid)
		buffer.writeu16(wet, 2 * i, water)
	end)
	return { x = x, z = z, y0 = y0, ny = ny, mat = mat, occ = occ, water = wet }
end

-- A box on top of another right under it, as one.
function GroundCells.join(low: any, high: any): any
	local function both(a: buffer, b: buffer): buffer
		local out = buffer.create(buffer.len(a) + buffer.len(b))
		buffer.copy(out, 0, a)
		buffer.copy(out, buffer.len(a), b)
		return out
	end
	return {
		x = low.x, z = low.z, y0 = low.y0, ny = low.ny + high.ny, mat = both(low.mat, high.mat), occ = both(low.occ, high.occ),
		water = both(low.water, high.water),
	}
end

function GroundCells.copy(box: any): any
	local function same(a: buffer): buffer
		local out = buffer.create(buffer.len(a))
		buffer.copy(out, 0, a)
		return out
	end
	return { x = box.x, z = box.z, y0 = box.y0, ny = box.ny, mat = same(box.mat), occ = same(box.occ), water = same(box.water) }
end

-- The cell of box at `key` in its page, as a number (nil: it's outside it); and making it v.
function GroundCells.get(box: any, key: number): number?
	local i = key - LAYER * (box.y0 + LOW)
	if i < 0 or i >= LAYER * box.ny then
		return nil
	end
	return GroundCells.value(buffer.readu8(box.mat, i), buffer.readu16(box.occ, 2 * i), buffer.readu16(box.water, 2 * i))
end
function GroundCells.set(box: any, key: number, v: number)
	local i = key - LAYER * (box.y0 + LOW)
	if i >= 0 and i < LAYER * box.ny then
		local slot, solid, water = GroundCells.parts(v)
		buffer.writeu8(box.mat, i, slot)
		buffer.writeu16(box.occ, 2 * i, solid)
		buffer.writeu16(box.water, 2 * i, water)
	end
end

-- Calls fn(key, was, now) for each cell that differs between two boxes of the same place.
function GroundCells.differ(was: any, now: any, fn: (number, number, number) -> ())
	local first = LAYER * (now.y0 + LOW)
	for i = 0, LAYER * now.ny - 1 do
		if buffer.readu16(was.occ, 2 * i) ~= buffer.readu16(now.occ, 2 * i) or buffer.readu8(was.mat, i) ~= buffer.readu8(now.mat, i)
			or buffer.readu16(was.water, 2 * i) ~= buffer.readu16(now.water, 2 * i) then
			fn(first + i, GroundCells.get(was, first + i) :: number, GroundCells.get(now, first + i) :: number)
		end
	end
end

-- How high each column's ground lies in a page (layers y0 and on, ny of them), in 256ths of a cell from the bottom of those, two bytes each: 0: there's none;
-- ALL: up to the top of them, or higher. Kept with a page as it was written, to know that ground again by (SAME: were it ever kept a hair different).
local ALL, SAME = 65535, 2
GroundCells.SAME = SAME
function GroundCells.marks(box: any, y0: number, ny: number): buffer
	local out, from = buffer.create(2 * LAYER), y0 - box.y0
	for c = 0, LAYER - 1 do
		for l = min(from + ny, box.ny) - 1, max(from, 0), -1 do
			local solid = buffer.readu16(box.occ, 2 * (c + LAYER * l))
			if solid > 0 then
				buffer.writeu16(out, 2 * c, if solid == 256 and l == from + ny - 1 then ALL else min(256 * (l - from) + solid, ALL - 1))
				break
			end
		end
	end
	return out
end

-- Which columns of a page have other ground by now, the user's own from the bottom up (the terrain cleared, generated or imported anew, all of it or a part):
-- { [column] = true }. was, now: its marks when it was written, and now. Who sculpts beside a road changes a patch here and there; where next to nothing within
-- AROUND columns is as it was, it's other ground, and so is all that isn't as it was and hangs together with that.
local AROUND, LEAST, SHARE = 8, 60, 0.85
function GroundCells.anew(was: buffer, now: buffer): { [number]: boolean }
	local out: { [number]: boolean } = {}
	local function odd(c: number): boolean
		return math.abs(buffer.readu16(was, 2 * c) - buffer.readu16(now, 2 * c)) > SAME
	end
	-- (whether column c says for sure that it's as it was: it ends somewhere in a cell, and just there)
	local function sure(c: number): boolean
		local v = buffer.readu16(now, 2 * c)
		return v ~= ALL and v % 256 ~= 0 and not odd(c)
	end
	-- (sums from the page's corner on: of those columns that have anything to tell, and of those that aren't as they were)
	local W = 33
	local told, other = table.create(W * W, 0), table.create(W * W, 0)
	for z = 0, 31 do
		local t, o = 0, 0
		for x = 0, 31 do
			local c, i = x + 32 * z, x + 2 + W * (z + 1)
			local a, b = buffer.readu16(was, 2 * c), buffer.readu16(now, 2 * c)
			t += if a % ALL ~= 0 or b % ALL ~= 0 or a ~= b then 1 else 0
			o += if odd(c) then 1 else 0
			told[i], other[i] = told[i - W] + t, other[i - W] + o
		end
	end
	if other[W * W] < LEAST then
		return out
	end
	local list: { number } = {}
	for c = 0, LAYER - 1 do
		if odd(c) then
			local x0, z0, x1, z1 = max(c % 32 - AROUND, 0), max(c // 32 - AROUND, 0), min(c % 32 + AROUND + 1, 32), min(c // 32 + AROUND + 1, 32)
			local function sum(of: { number }): number
				return of[x1 + W * z1 + 1] - of[x0 + W * z1 + 1] - of[x1 + W * z0 + 1] + of[x0 + W * z0 + 1]
			end
			local n = sum(other)
			if n >= LEAST and n >= SHARE * sum(told) then
				out[c] = true
				table.insert(list, c)
			end
		end
	end
	if #list == 0 then
		return out
	end
	local function round(c: number, fn: (number) -> ())
		local x, z = c % 32, c // 32
		for a = max(x - 1, 0), min(x + 1, 31) do
			for b = max(z - 1, 0), min(z + 1, 31) do
				if a ~= x or b ~= z then
					fn(a + 32 * b)
				end
			end
		end
	end
	local at = 1
	while at <= #list do
		round(list[at], function(n: number)
			if not out[n] and odd(n) then
				out[n] = true
				table.insert(list, n)
			end
		end)
		at += 1
	end
	-- (a few in the middle of it that are as high as it was by chance, where the new ground runs through the old one's surface)
	local more = true
	while more do
		more = false
		for c = 0, LAYER - 1 do
			if not out[c] and sure(c) then
				local n, of = 0, 0
				round(c, function(k: number)
					n, of = n + (if out[k] then 1 else 0), of + 1
				end)
				if n >= 0.6 * of then
					out[c], more = true, true
					table.insert(list, c)
				end
			end
		end
	end
	-- One of full and empty cells only says little (new ground just as high as the road's cut, say): it goes by the nearest that says more.
	local seen: { [number]: boolean } = table.clone(out)
	for c = 0, LAYER - 1 do
		if not out[c] and (odd(c) or sure(c)) then
			seen[c] = true
			table.insert(list, c)
		end
	end
	at = 1
	while at <= #list do
		local c = list[at]
		round(c, function(n: number)
			if not seen[n] then
				seen[n] = true
				out[n] = out[c]
				table.insert(list, n)
			end
		end)
		at += 1
	end
	return out
end

-- How a road's strip says how near it a column is (see GroundShape.wants), by how far under its cut its fill is: OUTER: so far off that the ground there
-- has nothing to do with whether any gets over the road; EDGE: so far that a little more there (OVER, in studs) doesn't get over it either. (under: how far
-- that was, where the fill's been lowered since: see Ground.spare.)
GroundCells.OUTER, GroundCells.EDGE = 0.02, 0.04
local OVER = 1.1

-- What all the roads `ids` (in order) want of column c together, and how high the ground stays from (nil: nowhere; see Ground.roofs: roof): wants: { [id] =
-- { [column] = { cut, fill, zone, roof } } }. No ground over any road comes first:
-- what lies on one, or right beside it, is cut as low as the lowest of those wants it. Only where there's none of that does the rest of a strip count,
-- and only where there's no strip the slopes: so a road that climbs away from another, or passes over it, has its own ground under it from there on, and
-- none's strip or slope is dug out from under another. The one it lies nearest to says what it's made of (its look).
function GroundCells.together(wants: any, looks: any, ids: { string }, c: number): (number?, number, number, any, number?)
	local close, edge, strip, slope, fill, zone, by, look = huge, huge, huge, huge, -huge, 4, huge, nil
	-- (none stays over a road or its strip that has none over it to stay)
	local roof, sky = -huge, false
	for _, id in ids do
		local w = wants[id][c]
		if w then
			local under = w.under or (if w.zone == 2 and w.fill then w.cut - w.fill else 0)
			roof, sky = max(roof, w.roof or -huge), sky or (w.zone <= 2 and not w.roof)
			if w.zone == 3 then
				slope = min(slope, w.cut)
			elseif math.abs(under - GroundCells.OUTER) < 0.005 then
				strip = min(strip, w.cut)
			elseif math.abs(under - GroundCells.EDGE) < 0.005 then
				edge = min(edge, w.cut)
			else
				close = min(close, w.cut)
			end
			fill = max(fill, w.fill or -huge)
			if w.zone < zone or (w.zone == zone and w.cut < by) then
				zone, by, look = w.zone, w.cut, looks[id]
			end
		end
	end
	if not look then
		return nil, 0, 0, nil
	end
	local cut = if close < huge then min(close, edge + OVER) elseif edge < huge then edge elseif strip < huge then strip else slope
	return cut, min(fill, cut), zone, look, if sky or roof == -huge then nil else roof
end
-- (how many of the ny layers from y0 on are under ground that stays from height roof on)
function GroundCells.under(roof: number?, y0: number, ny: number): number
	-- (what stays reaches 2 studs down out of its lowest cells)
	return if roof then math.clamp(math.ceil((roof + 2) / 4) - y0, 0, ny) else ny
end

-- Makes a column what's wanted of it (see together): m, o, w: the material, ground and water of its cells, from the lowest (1) up to ny, y0 where that is.
-- look: { under, strip, slope (slots; nil: what the column was at its top, without blades under and beside a road), depth, wet (filled up in water too) };
-- blades: { [slot of what has them] = the slot of what it becomes }. Returns how far it was cut down and filled up, in studs, and whether water stands over it.
function GroundCells.shape(m: { number }, o: { number }, w: { number }, ny: number, y0: number, cut: number, fill: number, zone: number, look: any,
	materials: any, blades: any): (number, number, boolean)
	local top = 0
	for l = ny, 1, -1 do
		if o[l] > 0 then
			top = l
			break
		end
	end
	local high = if top > 0 then (y0 + top) * 4 - 2 + surface(o[top] / 256) else -huge
	local own = if top > 0 then m[top] else materials.of.Ground
	if zone <= 2 then
		-- (by what it's going to be made of: what's rough lies as much lower as it takes to stay under the road)
		local slot = (if zone == 1 then look.under else look.strip) or own
		cut -= GroundCells.lower(materials.base[blades[slot] or slot])
		fill = min(fill, cut)
	end
	local drowned = false
	for l = ny, 1, -1 do
		drowned = drowned or (w[l] > 0 and (y0 + l) * 4 - 4 > cut)
	end
	-- Filled up from the first ground under that on (none there, or water that's to stay: not at all).
	local filled = 0
	if fill > high + 0.02 and top > 0 then
		local from, clear = nil, true
		for l = ny, 1, -1 do
			if occupancy(fill - ((y0 + l) * 4 - 2)) > 0 then
				clear = clear and (look.wet or w[l] == 0)
				if o[l] == 256 then
					from = l
					break
				end
			end
		end
		if from and clear then
			filled = fill - high
			for l = from + 1, ny do
				local full = level(occupancy(fill - ((y0 + l) * 4 - 2)))
				if full > o[l] then
					m[l], o[l] = if m[l] > 0 then m[l] elseif zone == 3 then look.slope or own else own, full
				end
			end
		end
	end
	for l = 1, ny do
		local full = level(occupancy(cut - ((y0 + l) * 4 - 2)))
		if o[l] > full then
			o[l] = full
		end
		if o[l] == 0 then
			m[l] = 0
		elseif o[l] == 256 then
			w[l] = 0
		end
	end
	local lowered = if high > cut + 0.02 then high - cut else 0
	-- What it's made of now, as deep as that goes from its new surface down.
	local now = min(cut, if filled > 0 then fill else high)
	local new = if zone == 1 then look.under elseif zone == 2 then look.strip else nil
	if not new and (lowered > 0 or filled > 0) then
		new = if zone == 3 then look.slope or own else blades[own] or own
	end
	if new or zone <= 2 then
		for l = 1, ny do
			if o[l] > 0 and (y0 + l) * 4 - 2 > now - look.depth - 0.01 then
				m[l] = new or blades[m[l]] or m[l]
			end
		end
	end
	return lowered, filled, drowned
end

-- What has blades in this place: { [slot] = the slot of what it becomes }, for shape: custom materials made from it too.
function GroundCells.blades(materials: any, turns: { [string]: string }): any
	local out = {}
	for slot, base in materials.base do
		local to = turns[base.Name]
		if to then
			out[slot] = materials.of[to]
		end
	end
	return out
end

-- Makes box what the roads there want of it: old: { [key] = value }: its cells as they were before any road (nil: as they are); wants: { [road's id] =
-- { [column] = { cut, fill, zone } } } (see GroundShape.wants, together); looks: { [road's id] = what each zone is made of } (see shape); blades: see
-- there. Returns how many cells that changed, and { [column] = { lowered, filled (studs), zone }, drowned = whether water stands over a road }.
function GroundCells.compose(box: any, old: any, wants: any, looks: any, blades: any?): (number, any)
	for key, v in old or {} do
		GroundCells.set(box, key, v)
	end
	local materials = GroundCells.materials()
	local turned = blades or {}
	local ids = {}
	for id in wants do
		table.insert(ids, id)
	end
	table.sort(ids)
	local changed, done: any = 0, { drowned = false }
	local mat, occ, wet, ny = box.mat, box.occ, box.water, box.ny
	-- (columns of slopes in a material of their own where the ground happened to lie right between cut and fill)
	local spared: { [number]: any } = {}
	local m, o, w = table.create(ny, 0), table.create(ny, 0), table.create(ny, 0)
	for c = 0, LAYER - 1 do
		local cut, fill, zone, look, roof = GroundCells.together(wants, looks, ids, c)
		if cut then
			for l = 1, ny do
				local i = c + LAYER * (l - 1)
				m[l], o[l], w[l] = buffer.readu8(mat, i), buffer.readu16(occ, 2 * i), buffer.readu16(wet, 2 * i)
			end
			local lowered, filled, drowned = GroundCells.shape(m, o, w, GroundCells.under(roof, box.y0, ny), box.y0, cut, fill, zone, look, materials, turned)
			done[c] = { lowered, filled, zone }
			if zone == 3 and look.slope and lowered == 0 and filled == 0 and not roof then
				spared[c] = look
			end
			done.drowned = done.drowned or (drowned and zone == 1)
			for l = 1, ny do
				local i = c + LAYER * (l - 1)
				if buffer.readu8(mat, i) ~= m[l] or buffer.readu16(occ, 2 * i) ~= o[l] or buffer.readu16(wet, 2 * i) ~= w[l] then
					buffer.writeu8(mat, i, m[l])
					buffer.writeu16(occ, 2 * i, o[l])
					buffer.writeu16(wet, 2 * i, w[l])
					changed += 1
				end
			end
		end
	end
	-- One of those with changed ones on three of its four sides is made of the same, not to be left a speck in it. (At a page's border: on all its sides in
	-- this page; what's beyond isn't read, so it comes out the same whichever pages are worked out.)
	for c, look in spared do
		local x, sides, there = c % 32, 0, 0
		for way, n in { c - 1, c + 1, c - 32, c + 32 } do
			if (way > 1 or x > 0) and (way ~= 2 or x < 31) and n >= 0 and n < LAYER then
				local d = done[n]
				there += 1
				sides += if d and (d[1] > 0 or d[2] > 0) then 1 else 0
			end
		end
		if sides >= min(there, 3) then
			local high: number? = nil
			for l = ny - 1, 0, -1 do
				local i = c + LAYER * l
				local solid, middle = buffer.readu16(occ, 2 * i), (box.y0 + l) * 4 + 2
				if solid > 0 then
					high = high or middle + surface(solid / 256)
					if middle > (high :: number) - look.depth - 0.01 and buffer.readu8(mat, i) ~= look.slope then
						buffer.writeu8(mat, i, look.slope)
						changed += 1
					end
				end
			end
		end
	end
	return changed, done
end

-- Writes box into the place, the smallest box round what differs from `was` (as it was read). Returns how many cells differ.
function GroundCells.write(box: any, was: any): number
	local x0, x1, y0, y1, z0, z1, count = huge, -huge, huge, -huge, huge, -huge, 0
	GroundCells.differ(was, box, function(key: number)
		local c, l = key % LAYER, key // LAYER - LOW
		local x, z = c % 32, c // 32
		x0, x1, y0, y1, z0, z1 = min(x0, x), max(x1, x), min(y0, l), max(y1, l), min(z0, z), max(z1, z)
		count += 1
	end)
	if count == 0 then
		return 0
	end
	local terrain: any = workspace.Terrain
	local materials = GroundCells.materials()
	local mats, solids, waters = {}, {}, {}
	for a = x0, x1 do
		local ma, sa, wa = {}, {}, {}
		for b = y0, y1 do
			local mb, sb, wb = {}, {}, {}
			for c = z0, z1 do
				local i = a + 32 * c + LAYER * (b - box.y0)
				local slot = buffer.readu8(box.mat, i)
				local k = c - z0 + 1
				mb[k] = if materials.known then slot elseif slot > 0 then materials.base[slot] else Enum.Material.Air
				sb[k], wb[k] = buffer.readu16(box.occ, 2 * i) / 256, buffer.readu16(box.water, 2 * i) / 256
			end
			ma[b - y0 + 1], sa[b - y0 + 1], wa[b - y0 + 1] = mb, sb, wb
		end
		mats[a - x0 + 1], solids[a - x0 + 1], waters[a - x0 + 1] = ma, sa, wa
	end
	local lo = Vector3.new((box.x + x0) * 4, y0 * 4, (box.z + z0) * 4)
	local region = Region3.new(lo, lo + Vector3.new(x1 - x0 + 1, y1 - y0 + 1, z1 - z0 + 1) * 4)
	local ok, why = pcall(function()
		terrain:WriteVoxelChannels(region, 4, {
			[if materials.known then "SolidMaterialIndex" else "SolidMaterial"] = mats, SolidOccupancy = solids, LiquidOccupancy = waters,
		})
	end)
	if materials.known and not ok then
		error("Studio couldn't change the terrain there, so nothing was changed: " .. tostring(why), 0)
	elseif not ok then
		-- (a Studio without channels: a cell is ground or water there)
		for a, ma in mats do
			for b, mb in ma do
				for c, material in mb do
					if solids[a][b][c] == 0 and waters[a][b][c] > 0 then
						material, solids[a][b][c] = Enum.Material.Water, waters[a][b][c]
					end
					mb[c] = material
				end
			end
		end
		terrain:WriteVoxels(region, 4, mats, solids)
	end
	return count
end

-- What a tunnel's bore leaves of cell v (a number: see value), and what of that's made of: bore: how full of ground it may be at the most (in 256ths; over 256:
-- only what's rough there is to be less than full; under 128: no water in it either), and 512 times what it's made of: 0: what it is; 1: that, but for what has
-- blades (see blades); more: that slot.
function GroundCells.bored(v: number, bore: number, blades: any): number
	local slot, solid, water = GroundCells.parts(v)
	local most, made = bore % 512, bore // 512
	if solid > 0 then
		slot = if made > 1 then made elseif made == 1 then blades[slot] or slot else slot
		solid = math.clamp(most - lower(slot), 0, solid)
	end
	return GroundCells.value(if solid > 0 then slot else 0, solid, if most < 128 then 0 else water)
end

-- No blades on the ground close under what's paved on a bridge: under: { [column] = how high that is there }: none on what lies less than 3 studs under it
-- (whatever's in the cells that show there), and higher.
function GroundCells.clip(box: any, under: { [number]: number }, blades: any)
	for c, y in under do
		for l = max(floor((y - 7) / 4) - box.y0, 0), box.ny - 1 do
			local i = c + LAYER * l
			local to = blades[buffer.readu8(box.mat, i)]
			if to and (box.y0 + l) * 4 + 2 > y - 7 then
				buffer.writeu8(box.mat, i, to)
			end
		end
	end
end

-- Takes a tunnel's bore out of box, for whoever has it written then: sdf(x, y, z): how far outside the bore a place in the world is, in studs (below 0: in
-- it). Each cell is looked at by its middle, and left as full as the ground's surface is to lie where sdf is 0; water in the bore goes too. how
-- (optional): { lo, hi: Vector3 (only cells with their middles between those are looked at, FAR round the bore among them), shell (studs), material
-- (a material's name): the ground up to that far outside the bore becomes that; blades ({ [slot] = slot }, see there): what lies round the bore (up to 4
-- studs: what's in a cell shows that far) has none, they'd come up through the road in it }. Returns how many cells that changed. All of the bore, whatever
-- there is in its cells now, is kept with the box (bore: { [key] = see bored }): for the ground to come back when that tunnel's road goes, and for the bore to
-- stay what it is while others come and go there, tell the book: GroundBook.carved.
function GroundCells.carve(box: any, sdf: (number, number, number) -> number, how: any?): number
	local lo, hi = how and how.lo, how and how.hi
	local function from(at: number, first: number, count: number): number
		return math.clamp(math.ceil((at - 2) / 4 - 1e-6) - first, 0, count)
	end
	local a0, a1, b0, b1, c0, c1 = 0, 31, 0, box.ny - 1, 0, 31
	if lo then
		a0, b0, c0 = from(lo.X, box.x, 32), from(lo.Y, box.y0, box.ny), from(lo.Z, box.z, 32)
	end
	if hi then
		a1, b1, c1 = from(hi.X + 4, box.x, 32) - 1, from(hi.Y + 4, box.y0, box.ny) - 1, from(hi.Z + 4, box.z, 32) - 1
	end
	local shell = how and how.shell
	local new = if shell and how.material then GroundCells.materials().of[how.material] else nil
	local blades = how and how.blades
	local first, kept = LAYER * (box.y0 + LOW), box.bore or {}
	box.bore = kept
	local changed = 0
	for b = b0, b1 do
		for c = c0, c1 do
			for a = a0, a1 do
				local d = sdf((box.x + a) * 4 + 2, (box.y0 + b) * 4 + 2, (box.z + c) * 4 + 2)
				local made = if new and d <= shell then new elseif blades and d < 4 then 1 else 0
				if d >= GroundCells.FAR and made == 0 then
					continue
				end
				local key = first + a + 32 * c + LAYER * b
				local bore, had = math.clamp(floor(d * 64 + 0.5), 0, 511) + 512 * made, kept[key]
				-- (where two of its bores meet: as little as either leaves)
				bore = if had then min(had % 512, bore % 512) + 512 * max(had // 512, made) else bore
				kept[key] = bore
				local was = GroundCells.get(box, key) :: number
				local now = GroundCells.bored(was, bore, blades or {})
				if now ~= was then
					GroundCells.set(box, key, now)
					changed += 1
				end
			end
		end
	end
	return changed
end

return GroundCells
