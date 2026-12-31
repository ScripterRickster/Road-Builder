--[[
	Ground: The ground under and beside roads and tracks (Terrain tab): cut away where it stands over one, no grass blades on it or beside it, and with
	Fit It To The Road a bank under one that floats, each by its own settings (see Config.GROUND); and put back as it was when one goes, or is built again
	elsewhere (see GroundBook). A build (see Panel) asks for it four times: take, while the pieces of what it built are still plain parts; prepare, before its undo
	step: that works out what the ground is to be, changing nothing; apply, in that step, once the roads are in the place and before anything that
	stands on the ground is laid; and describe, for the status. With Leave It, on every road there and before, only asked() is.
	What each road wants of the ground: GroundShape; the cells: GroundCells.
]]

local Config = require(script.Parent.Config)
local RoadData = require(script.Parent.RoadData)
local GroundShape = require(script.Parent.GroundShape)
local GroundCells = require(script.Parent.GroundCells)
local GroundBook = require(script.Parent.GroundBook)

local GROUND = Config.GROUND
local DEFAULTS = Config.DEFAULTS
local breathe = Config.breathe
local LAYER, LOW = GroundCells.LAYER, GroundCells.LOW
local floor, min, max, huge = math.floor, math.min, math.max, math.huge

-- how far over a road the ground is looked down on from; how many layers of cells are read more at a time where a page reaches further up or down
local ABOVE, MORE = 1000, 6

local Ground: any = {}

local function get(set: any, key: string): any
	return if set[key] ~= nil then set[key] else DEFAULTS[key]
end

-- Whether anything is to be done with the ground for a build: one of the roads and tracks it built (built: see buildNetwork) has Ground Under Roads on,
-- or one of them, or of those taken into it (takenIn: records), had till now.
function Ground.asked(built: { any }, takenIn: { any }): boolean
	for _, b in built do
		if GROUND.asked(b.rec.settings) or GroundBook.has(b.rec.id) then
			return true
		end
	end
	for _, rec in takenIn do
		if GroundBook.has(rec.id) then
			return true
		end
	end
	return false
end

-- A ray that meets the ground alone, no water.
local function look(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	params.IgnoreWater = true
	return params
end

-- Whether there's any terrain where one of those just built lies: where nothing is asked for, their plates are taken for comesThrough only then.
function Ground.there(built: { any }): boolean
	local params = look()
	for _, b in built do
		local points = b.rec.points
		for i, p in points do
			local q = points[i + 1] or p
			for _, at in { p, (p + q) / 2 } do
				if workspace:Raycast(at + Vector3.new(0, ABOVE, 0), Vector3.new(0, -2 * ABOVE, 0), params) then
					return true
				end
			end
		end
	end
	return false
end

-- The plates of each of those just built (see GroundShape.plates; b.stats.hold: what the build knows of it besides), while its pieces are plain parts:
-- what prepare and comesThrough go by.
function Ground.take(built: { any }): any
	local out = {}
	for _, b in built do
		breathe()
		local hold = b.stats and b.stats.hold
		local one: any = { id = b.rec.id, rec = b.rec, hold = hold, plates = GroundShape.plates(b.model, b.rec, hold) }
		if GROUND.asked(b.rec.settings) and hold and hold.bridges and #hold.bridges > 0 then
			-- (and those with what's on its bridges: it stands close over the ground at their ends, see closeUnder)
			local whole = table.clone(hold)
			whole.bridges = {}
			one.decks = GroundShape.plates(b.model, b.rec, whole)
		end
		table.insert(out, one)
	end
	return out
end

-- What the ground is made of for a road with settings `set` (see GroundCells.shape), its materials by the slots they're in.
local function lookOf(set: any, materials: any): any
	local function slot(key: string): number?
		return materials.of[get(set, key)]
	end
	local under = slot("GroundUnder")
	return {
		under = under, strip = if get(set, "GroundStrip") == GROUND.STRIPS[1] then under else slot("GroundStrip"), slope = slot("GroundSlopeAs"),
		depth = max(tonumber(get(set, "GroundDepth")) or 4, 1), wet = get(set, "GroundWater") == GROUND.WATERS[2],
	}
end

-- Whether column ix, iz is open at height y in the ground as it was before any road (its cell there less than half full), with other ground over that:
-- height: how high the ground is. (Where its surface is in that very cell, it's just the top of the hill.)
local function roofed(ix: number, iz: number, y: number, height: (number, number) -> number?): boolean
	if (height(ix * 4 + 2, iz * 4 + 2) or -huge) <= 4 * floor(y / 4) + 4 then
		return false
	end
	local material, full = GroundBook.cellWithout(nil, ix, floor(y / 4), iz)
	return full < 0.5 or material == Enum.Material.Water or material == Enum.Material.Air
end

-- How much plate t covers in plan.
local function area(t: any): number
	local sum, pts = 0, t.pts
	for i, a in pts do
		local b = pts[i % #pts + 1]
		sum += a.X * b.Z - b.X * a.Z
	end
	return math.abs(sum) / 2
end

-- Those of a road's plates the ground is near enough to (Most To Cut Or Fill), what's to be said of the others, and those with a hole deeper than that under
-- their middle (another tunnel's open cut, a gorge) but ground near them round it.
local function within(one: any, set: any, height: (number, number) -> number?): ({ any }, { string }, { any })
	local most, fit = tonumber(get(set, "GroundMost")) or 30, set.GroundMode == GROUND.MODES[3]
	local near, holed, deep, high = {}, {}, 0, 0
	local function beside(t: any): boolean
		for i, p in t.pts do
			for _, q in { p, (p + t.pts[i % #t.pts + 1]) / 2 } do
				local y = height(q.X, q.Z)
				if y and math.abs(q.Y - y) <= most then
					return true
				end
			end
		end
		return false
	end
	for i, t in one.plates do
		if i % 64 == 0 then
			breathe()
		end
		local mid = Vector3.zero
		for _, p in t.pts do
			mid += p / #t.pts
		end
		local y = height(mid.X, mid.Z)
		local ix, iz = floor(mid.X / 4), floor(mid.Z / 4)
		if y and y - mid.Y > GROUND.ROOF and roofed(ix, iz, mid.Y + GROUND.ROOF, height) then
			-- (under an arch, or in a cave: what's under that counts, see roofs)
			y = GroundBook.heightWithout(nil, ix * 4 + 2, iz * 4 + 2, mid.Y + GROUND.ROOF)
		end
		if y and y - mid.Y > most then
			deep += area(t)
		elseif fit and (not y or mid.Y - y > most) then
			if beside(t) then
				table.insert(holed, t)
			else
				high += if y then area(t) else 0
			end
		else
			table.insert(near, t)
		end
	end
	local said = {}
	local wide = max(2 * (tonumber(one.hold and one.hold.reach) or 0), tonumber(one.rec.settings.Width) or 0, 4)
	for _, far in { { deep, "under", "a tunnel is meant for that (Bridges > Tunnels)" }, { high, "over", "a bridge is meant for that (Bridges page)" } } do
		local studs = math.round((far[1] :: number) / wide / 10) * 10
		if studs >= 10 then
			table.insert(said, string.format("For about %d studs it runs more than %g studs %s the ground, which is left as it is there: %s.", studs, most, far[2], far[3]))
		end
	end
	return near, said, holed
end

-- What a road wants with those too (holed: see within): no ground over them, another's bank neither, but none of its own down into the hole. wants: what the
-- others want; set: its settings.
local function round(wants: any, holed: { any }, set: any, hold: any?, height: (number, number) -> number?)
	local keep = table.clone(set)
	keep.GroundMode = GROUND.MODES[2]
	for name, columns in if #holed > 0 then GroundShape.wants(holed, keep, hold, height) else {} do
		local mine = wants[name] or {}
		wants[name] = mine
		for c, w in columns do
			local had = mine[c]
			if had then
				local cut = min(had.cut, w.cut)
				-- (right beside the road as far as others there go: see GroundCells.together)
				local fill = if not had.fill then nil elseif had.fill > cut - 0.05 then cut else had.fill
				mine[c] = { cut = cut, fill = fill, zone = min(had.zone, w.zone) }
			else
				mine[c] = w
			end
		end
	end
end

-- Ground with air between it and the road, ROOF studs over that and higher, stays (a natural arch, a cave's roof), and so does what it stands on: no slope is
-- cut beside the road there, and what of it stands on the road or its strip is cut out as high as that only. wants: what a road wants, by page: columns
-- under such ground get roof = how high it stays from, those of the slopes that are all in it go. height: how high the ground is.
local function roofs(wants: any, height: (number, number) -> number?)
	local down, some = look(), {}
	local function columns(fn: (any, number, any, number, number) -> ())
		for name, list in wants do
			breathe()
			local i, j = string.match(name, "^(%-?%d+),(%-?%d+)$")
			for c, w in list do
				fn(list, c, w, (tonumber(i) :: number) * 32 + c % 32, (tonumber(j) :: number) * 32 + c // 32)
			end
		end
	end
	local function over(ix: number, iz: number, y: number): boolean
		return (height(ix * 4 + 2, iz * 4 + 2) or -huge) > y
	end
	columns(function(_, _, w: any, ix: number, iz: number)
		local y = w.cut + GROUND.SINK + GROUND.ROOF
		-- (a ray first, as there's hardly ever anything)
		if w.zone <= 2 and workspace:Raycast(Vector3.new(ix * 4 + 2, y + ABOVE, iz * 4 + 2), Vector3.new(0, -ABOVE, 0), down) and roofed(ix, iz, y, height) then
			w.roof = y
			table.insert(some, { ix, iz })
		end
	end)
	if #some == 0 then
		return
	end
	local all: { [number]: any }, keys = {}, {}
	local function key(ix: number, iz: number): number
		return (ix + 524288) * 1048576 + iz + 524288
	end
	columns(function(list: any, c: number, w: any, ix: number, iz: number)
		local one: any = { list = list, c = c, w = w, ix = ix, iz = iz, far = huge }
		all[key(ix, iz)] = one
		if w.zone <= 2 then
			one.from, one.far = one, 0
			table.insert(keys, key(ix, iz))
		end
	end)
	for _, at in some do
		for a = at[1] - 3, at[1] + 3 do
			for b = at[2] - 3, at[2] + 3 do
				local one = all[key(a, b)]
				local y = if one then one.w.cut + GROUND.SINK + GROUND.ROOF else 0
				if one and one.w.zone <= 2 and not one.w.roof and over(a, b, y) then
					one.w.roof = y
				end
			end
		end
	end
	-- (each column of the slopes goes by the nearest one of the road or its strip; of two as near, by one under such ground)
	table.sort(keys)
	local at = 1
	while at <= #keys do
		local one = all[keys[at]]
		for a = one.ix - 1, one.ix + 1 do
			for b = one.iz - 1, one.iz + 1 do
				local other, from = all[key(a, b)], one.from
				local far = (a - from.ix) ^ 2 + (b - from.iz) ^ 2
				if other and (far < other.far or (far == other.far and from.w.roof and not other.from.w.roof)) then
					other.from, other.far = from, far
					table.insert(keys, key(a, b))
				end
			end
		end
		at += 1
	end
	for _, one in all do
		local y = if one.from then one.from.w.roof else nil
		if y and one.w.zone == 3 and over(one.ix, one.iz, y) then
			if roofed(one.ix, one.iz, y, height) then
				one.w.roof = y
			else
				one.list[one.c] = nil
			end
		end
	end
end

-- How far outside plate t the middle of a column at x, z is (0: on it), and how high the plate is at the spot nearest to that.
local function nearest(t: any, x: number, z: number): (number, number)
	local pts = t.pts
	local n = #pts
	local best, y, left, right = huge, 0, false, false
	for i, a in pts do
		local b = pts[i % n + 1]
		local ux, uz = b.X - a.X, b.Z - a.Z
		local long = ux * ux + uz * uz
		if long > 1e-8 then
			local dx, dz = x - a.X, z - a.Z
			local side = ux * dz - uz * dx
			left, right = left or side > 0, right or side < 0
			local f = math.clamp((dx * ux + dz * uz) / long, 0, 1)
			local d = (dx - ux * f) ^ 2 + (dz - uz * f) ^ 2
			if d < best then
				best, y = d, a.Y + (b.Y - a.Y) * f
			end
		end
	end
	if left and right then
		return math.sqrt(best), y
	end
	local normal = (pts[2] - pts[1]):Cross(pts[3] - pts[1])
	return 0, if math.abs(normal.Y) > 1e-9 then pts[1].Y - (normal.X * (x - pts[1].X) + normal.Z * (z - pts[1].Z)) / normal.Y else y
end

-- Where what's paved lies close over the ground with no strip of its own there, on a bridge's first studs that is: { [page] = { [column] = how high it
-- is } } (see GroundCells.clip): decks: its plates, those on its bridges too; wants: what it wants of the ground, by page; height: how high that is.
local function closeUnder(decks: { any }, wants: any, height: (number, number) -> number?): any
	local out: { [string]: { [number]: number } } = {}
	for i, t in decks do
		if i % 32 == 0 then
			breathe()
		end
		local x0, x1, z0, z1 = huge, -huge, huge, -huge
		for _, p in t.pts do
			x0, x1, z0, z1 = min(x0, p.X), max(x1, p.X), min(z0, p.Z), max(z1, p.Z)
		end
		for ix = floor((x0 - GROUND.LOOK) / 4), floor((x1 + GROUND.LOOK) / 4) do
			for iz = floor((z0 - GROUND.LOOK) / 4), floor((z1 + GROUND.LOOK) / 4) do
				local name, c = ix // 32 .. "," .. iz // 32, ix % 32 + 32 * (iz % 32)
				local want = wants[name] and wants[name][c]
				if want and want.zone <= 2 then
					continue
				end
				local x, z = ix * 4 + 2, iz * 4 + 2
				local d, y = nearest(t, x, z)
				if d < GROUND.LOOK and max(height(x, z) or -huge, want and want.fill or -huge) > y - 8 then
					local page = out[name] or {}
					out[name] = page
					page[c] = max(page[c] or -huge, floor(y + 0.5))
				end
			end
		end
	end
	return out
end

-- A page's cells, as far down and up as `wants` ({ [id] = { [column] = ... } }) and what the book has of it go: down to the ground a bank stands on, up to
-- the top of all the ground there; and as high as each of `unders` (see closeUnder). deepest: how far down at the most.
local function boxFor(name: string, page: any, wants: any, looks: any, unders: { any }, deepest: number): any
	local lo, hi = huge, -huge
	for key in page.old do
		local l = key // LAYER - LOW
		lo, hi = min(lo, l), max(hi, l)
	end
	local columns: { [number]: number } = {}
	for id, list in wants do
		local depth = looks[id].depth
		for c, w in list do
			local low = min(w.cut, w.fill or huge)
			lo, hi = min(lo, floor((low - depth) / 4) - 2), max(hi, floor(w.cut / 4) + 2)
			columns[c] = max(columns[c] or -huge, w.fill or -huge)
		end
	end
	for _, under in unders do
		for _, y in under do
			lo, hi = min(lo, floor((y - 7) / 4)), max(hi, floor((y + 6) / 4) + 1)
		end
	end
	if lo > hi then
		return nil
	end
	local box = GroundCells.read(name, lo, hi)
	-- (up: while there's ground in its topmost cells)
	for _ = 1, 40 do
		local top = LAYER * (box.ny - 1)
		local more = false
		for c in columns do
			if buffer.readu16(box.occ, 2 * (c + top)) > 0 then
				more = true
				break
			end
		end
		if not more then
			break
		end
		local y = box.y0 + box.ny
		box = GroundCells.join(box, GroundCells.read(name, y, y + MORE - 1))
	end
	-- (down: while some bank has no ground under it yet)
	for _ = 1, math.ceil(deepest / 4 / MORE) + 1 do
		local more = false
		for c, fill in columns do
			if fill > -huge then
				local found = false
				for l = min(floor(fill / 4) - box.y0, box.ny - 1), 0, -1 do
					if buffer.readu16(box.occ, 2 * (c + LAYER * l)) == 256 then
						found = true
						break
					end
				end
				if not found then
					more = true
					break
				end
			end
		end
		if not more then
			break
		end
		box = GroundCells.join(GroundCells.read(name, box.y0 - MORE, box.y0 - 1), box)
	end
	return box
end

-- how far beside a page paved pieces are looked for, how far from one the ground stays level at the least, and how far out for 1 up it rises from there
local BESIDE, LEVEL, RISE, THIN = 40, 8, 1, 2
-- No bank goes over a road or track the book knows nothing of (Put It Back Afterwards off, the old ground forgotten, Leave It, a copy not built again yet):
-- wants ({ [id] = columns }: what's wanted of page `name`) with fill no higher than what's paved there lets it. going: { [model] = true: this build takes
-- it away, or what's been found out of it here }; all: what all those the book knows want there, wants among them (they see to themselves, as their cut
-- wins). Not where more than THIN of ground lies over it and stays there: in a tunnel, or where it was built so. (Where those cut all of that away, a tunnel's
-- opened from above, and it'd be filled up from its road on.) What the book keeps stays as the roads want it: that one may go.
function Ground.spare(name: string, wants: any, going: { [any]: any }, all: any): any
	local most: { [number]: number }, high, low = {}, -huge, huge
	for _, columns in wants do
		for c, w in columns do
			if w.fill then
				most[c] = max(most[c] or -huge, w.fill)
				high, low = max(high, w.fill), min(low, w.fill)
			end
		end
	end
	if high == -huge then
		return wants
	end
	local i, j = string.match(name, "^(%-?%d+),(%-?%d+)$")
	local x0, z0 = (tonumber(i) :: number) * 128, (tonumber(j) :: number) * 128
	low -= 250
	-- (whether all of piece p that lies in this page is where the book has something of its road: a bridge isn't, nor what's too far from the ground)
	local function seen(p: any, columns: any): boolean
		for a = -1, 1 do
			for b = -1, 1 do
				local q = p.CFrame * Vector3.new(a * p.Size.X / 2, 0, b * p.Size.Z / 2)
				local cx, cz = floor((q.X - x0) / 4), floor((q.Z - z0) / 4)
				if cx >= 0 and cx < 32 and cz >= 0 and cz < 32 and columns[cx + 32 * cz] == nil then
					return false
				end
			end
		end
		return true
	end
	-- (the paved pieces there of what isn't going, and whose they are; none that's as the book has it)
	local pieces = {}
	for _, p in workspace:GetPartBoundsInBox(CFrame.new(x0 + 64, (high + low) / 2, z0 + 64), Vector3.new(128 + 2 * BESIDE, high - low, 128 + 2 * BESIDE)) do
		local m: any = if GroundShape.TOPS[p.Name] or p.Size.X * p.Size.Z > 16 then p.Parent else nil
		while m and m ~= workspace and not m:GetAttribute(RoadData.ID_ATTR) do
			m = m.Parent
		end
		if m and m ~= workspace and going[m] == nil then
			-- (own: of a model of your own, its pieces can be called anything)
			local id, rec = tostring(m:GetAttribute(RoadData.ID_ATTR)), RoadData.readRoad(m)
			local known = GroundBook.has(id)
			going[m] = {
				id = id, known = known, own = rec ~= nil and rec.settings.Style == "Model Template",
				sure = known and rec ~= nil and not rec.moved,
			}
		end
		local one: any = if m and m ~= workspace then going[m] else true
		if one ~= true and (one.own or GroundShape.TOPS[p.Name]) and p.Position.Y - p.Size.Magnitude / 2 < high
			and not (one.sure and all[one.id] and seen(p, all[one.id]))
		then
			pieces[p] = one
		end
	end
	local list = {}
	for p in pieces do
		table.insert(list, p)
	end
	if #list == 0 then
		return wants
	end
	local down, ground = RaycastParams.new(), look()
	down.FilterType, down.FilterDescendantsInstances = Enum.RaycastFilterType.Include, list
	local ids, looks = {}, {}
	for id in all do
		table.insert(ids, id)
		looks[id] = true
	end
	table.sort(ids)
	-- (whether more than THIN of ground lies over y at x, z, in column c of this page, and some of it lower than what's cut away there)
	local function buried(x: number, y: number, z: number, c: number?): boolean
		if not workspace:Raycast(Vector3.new(x, y + ABOVE, z), Vector3.new(0, THIN - ABOVE, 0), ground) then
			return false
		end
		local cut = if c then GroundCells.together(all, looks, ids, c) else nil
		if not cut then
			return true
		end
		local from, stays = floor((y + THIN) / 4), false
		local layers = floor(cut / 4) - from + 1
		if layers < 1 then
			return false
		end
		GroundCells.each(floor(x / 4), from, floor(z / 4), 1, layers, 1, function(_, b: number, _, _, solid: number)
			local middle = (from + b) * 4 + 2
			stays = stays or (solid >= 128 and middle > y + THIN and middle < cut)
		end)
		return stays
	end
	-- (how high each is, looked at from above at the middle of each column under it; and at its corners: a narrow one's tip reaches out between those)
	local spots: { any }, done: { [any]: boolean } = {}, {}
	local function at(x: number, z: number)
		local ix, iz, y = floor(x / 4), floor(z / 4), high + 4
		local c = if floor(ix / 32) * 128 == x0 and floor(iz / 32) * 128 == z0 then ix % 32 + 32 * (iz % 32) else nil
		for _ = 1, 8 do
			local hit = workspace:Raycast(Vector3.new(x, y, z), Vector3.new(0, low - y, 0), down)
			if not hit then
				break
			end
			y = hit.Position.Y
			-- (one the book has there has its own say already)
			local whose = pieces[hit.Instance]
			local has = not whose or (whose.known and (not c or (all[whose.id] ~= nil and all[whose.id][c] ~= nil)))
			if not has and not buried(x, y, z, c) then
				table.insert(spots, { x, z, y - GROUND.SINK })
			end
			y -= 0.5
		end
	end
	for _, p in list do
		local cf, half = p.CFrame, p.Size / 2
		local rx = math.abs(cf.XVector.X) * half.X + math.abs(cf.YVector.X) * half.Y + math.abs(cf.ZVector.X) * half.Z
		local rz = math.abs(cf.XVector.Z) * half.X + math.abs(cf.YVector.Z) * half.Y + math.abs(cf.ZVector.Z) * half.Z
		for ix = floor((max(cf.Position.X - rx, x0 - BESIDE) + 2) / 4), floor((min(cf.Position.X + rx, x0 + 128 + BESIDE) - 2) / 4 + 0.999) do
			for iz = floor((max(cf.Position.Z - rz, z0 - BESIDE) + 2) / 4), floor((min(cf.Position.Z + rz, z0 + 128 + BESIDE) - 2) / 4 + 0.999) do
				local key = ix * 4194304 + iz
				if not done[key] then
					done[key] = true
					at(ix * 4 + 2, iz * 4 + 2)
				end
			end
		end
		-- (a hair inside each: towards the middle of a wedge's triangle, that is)
		local middle = if p:IsA("WedgePart") then Vector3.new(0, -half.Y / 3, half.Z / 3) else Vector3.zero
		for i = 0, 7 do
			local corner = Vector3.new(if i % 2 == 0 then half.X else -half.X, if i // 2 % 2 == 0 then half.Y else -half.Y, if i < 4 then half.Z else -half.Z)
			local q = cf * corner:Lerp(middle, 0.04)
			local key = string.format("%.0f,%.0f", q.X, q.Z)
			if not done[key] and max(math.abs(q.X - x0 - 64), math.abs(q.Z - z0 - 64)) < 64 + BESIDE then
				done[key] = true
				at(q.X, q.Z)
			end
		end
	end
	if #spots == 0 then
		return wants
	end
	for c, fill in most do
		local x, z = x0 + 4 * (c % 32) + 2, z0 + 4 * (c // 32) + 2
		local least = huge
		for _, s in spots do
			if s[3] < fill then
				least = min(least, s[3] + max(math.sqrt((x - s[1]) ^ 2 + (z - s[2]) ^ 2) - LEVEL, 0) / RISE)
			end
		end
		most[c] = least
	end
	local out = {}
	for id, columns in wants do
		out[id] = columns
		for c, w in columns do
			if w.fill and w.fill > most[c] then
				if out[id] == columns then
					out[id] = table.clone(columns)
				end
				-- (how near the road it is goes on as it was: see GroundCells.together)
				out[id][c] = { cut = w.cut, fill = most[c], zone = w.zone, roof = w.roof, under = if w.zone == 2 then w.cut - w.fill else 0 }
			end
		end
	end
	return out
end

-- What the ground is to be for that build, worked out: reads the pages those roads are in and were in, a frame for Studio between them. Nothing in the
-- place changes. taken: what take gave; takenIn: the records of the roads taken into the one built; gone: the ids of those that aren't there any more
-- and still have ground of theirs (see GroundBook.gone).
function Ground.prepare(taken: any, built: { any }, takenIn: { any }, gone: { string }): any
	local out: { [string]: boolean }, going: { [any]: any } = {}, {}
	local ready: any = { pages = {}, cut = 0, filled = 0, back = 0, left = {}, gone = gone, out = out }
	for _, b in built do
		out[b.rec.id] = true
		going[b.rec.model or b] = true
	end
	for _, rec in takenIn do
		out[rec.id] = true
		going[rec.model or rec] = true
	end
	for _, id in gone do
		out[id] = true
	end
	local materials = GroundCells.materials()
	local blades = GroundCells.blades(materials, GROUND.BLADES)
	-- What each road wants now, by page: { [page] = { [id] = columns } }.
	local new: { [string]: any }, looks: { [string]: any }, keeps: { [string]: boolean } = {}, {}, {}
	-- (and where its bridges begin close over the ground: likewise, see closeUnder)
	local close: { [string]: any } = {}
	local deepest = 0
	for _, one in taken or {} do
		local set = one.rec.settings
		if GROUND.asked(set) and #one.plates > 0 then
			breathe()
			local top = -huge
			for _, t in one.plates do
				for _, p in t.pts do
					top = max(top, p.Y)
				end
			end
			-- (the ground as it was before any road: so it doesn't matter which was built first)
			local known: { [number]: any } = {}
			local function height(x: number, z: number): number?
				local key = floor(x * 4) * 4194304 + floor(z * 4)
				local y = known[key]
				if y == nil then
					y = GroundBook.heightWithout(nil, x, z, top + ABOVE) or false
					known[key] = y
				end
				return y or nil
			end
			local near, said, holed = within(one, set, height)
			table.move(said, 1, #said, #ready.left + 1, ready.left)
			breathe()
			local all = table.clone(set)
			for _, k in GROUND.KEYS do
				all[k] = get(set, k)
			end
			deepest = max(deepest, tonumber(all.GroundMost) or 30)
			looks[one.id], keeps[one.id] = lookOf(set, materials), all.GroundKeep ~= false
			local wants = if #near > 0 then GroundShape.wants(near, all, one.hold, height) else {}
			round(wants, holed, all, one.hold, height)
			roofs(wants, height)
			for name, columns in wants do
				new[name] = new[name] or {}
				new[name][one.id] = columns
			end
			for name, under in closeUnder(one.decks or {}, wants, height) do
				close[name] = close[name] or {}
				close[name][one.id] = under
				new[name] = new[name] or {}
				new[name][one.id] = new[name][one.id] or {}
			end
		end
	end
	local names: { [string]: boolean } = {}
	for name in new do
		names[name] = true
	end
	for _, name in GroundBook.pages(out) do
		names[name] = true
	end
	local order = {}
	for name in names do
		table.insert(order, name)
	end
	table.sort(order)
	local drowned, lower = false, false
	-- (one page; again, where it's been changed by the time apply gets to it: see there)
	function ready.work(name: string): any
		local text = GroundBook.text(name)
		local page = GroundBook.open(name) or { name = name, old = {}, left = {}, by = {} }
		-- (all that's wanted there from now on, and which columns had something done till now)
		local wants, allLooks, had, unders = {}, {}, {}, {}
		for id, one in page.by do
			if out[id] then
				for c in one.columns do
					had[c] = true
				end
				page.by[id] = nil
			else
				wants[id], allLooks[id] = one.columns, one.look
				table.insert(unders, one.under)
			end
		end
		local off, offLooks = {}, {}
		for id, columns in new[name] or {} do
			wants[id], allLooks[id] = columns, looks[id]
			local under = close[name] and close[name][id]
			table.insert(unders, under)
			if keeps[id] then
				page.by[id] = { look = looks[id], columns = columns, under = under }
			else
				off[id], offLooks[id] = columns, looks[id]
			end
		end
		local box = boxFor(name, page, wants, allLooks, unders, deepest)
		if not box then
			return { page = page, text = text }
		end
		local was = GroundCells.copy(box)
		-- (a column we left ground in where there's none at all any more: the user has cleared it away, and nothing comes back into thin air)
		local bare: { [number]: boolean } = {}
		for key, left in page.left do
			local c = key % LAYER
			if bare[c] == nil and select(2, GroundCells.parts(left)) > 0 then
				bare[c] = not workspace:Raycast(Vector3.new((box.x + c % 32) * 4 + 2, box.y0 * 4 + 2, (box.z + c // 32) * 4 + 2), Vector3.new(0, -5000, 0), look())
				for l = 0, box.ny - 1 do
					bare[c] = bare[c] and buffer.readu16(box.occ, 2 * (c + LAYER * l)) == 0
				end
			end
		end
		-- (as it was before any road; a cell that isn't as it was left has been changed by hand, and stays so; and where the ground's another by now, it all does)
		local own = GroundBook.anew(page, box)
		for key, old in page.old do
			if not bare[key % LAYER] and not own[key % LAYER] and GroundCells.get(box, key) == page.left[key] then
				GroundCells.set(box, key, old)
			end
		end
		-- (what a road does that doesn't keep the ground as it was is for good)
		if next(off) ~= nil then
			GroundCells.compose(box, nil, Ground.spare(name, off, going, wants), offLooks, blades)
			for id in off do
				GroundCells.clip(box, close[name] and close[name][id] or {}, blades)
			end
		end
		local base = GroundCells.copy(box)
		local spared = Ground.spare(name, wants, going, wants)
		local _, done = GroundCells.compose(box, nil, spared, allLooks, blades)
		for id, columns in new[name] or {} do
			for c, w in columns do
				lower = lower or (spared[id][c] ~= w and w.zone <= 2 and w.fill - spared[id][c].fill > 1)
			end
		end
		for _, one in page.by do
			for key, bore in one.bore or {} do
				local v = GroundCells.get(box, key)
				if v then
					GroundCells.set(box, key, GroundCells.bored(v, bore, blades))
				end
			end
		end
		for _, under in unders do
			GroundCells.clip(box, under, blades)
		end
		page.old, page.left = {}, {}
		GroundCells.differ(base, box, function(key: number, before: number, now: number)
			page.old[key], page.left[key] = before, now
		end)
		page.sign = GroundBook.sign(box)
		if next(page.old) == nil and buffer.tostring(box.occ) == string.rep("\0", buffer.len(box.occ)) then
			-- (no ground there at all: nothing to keep)
			page.by = {}
		end
		for _, columns in new[name] or {} do
			for c in columns do
				local d = done[c]
				local least = if d and d[3] == 1 then GROUND.DIP else GROUND.SINK
				if d and d[1] > least + 0.1 then
					ready.cut = max(ready.cut, d[1])
				end
				if d and d[2] > GROUND.SINK then
					ready.filled = max(ready.filled, d[2])
				end
			end
		end
		drowned = drowned or (new[name] ~= nil and done.drowned)
		local backs = {}
		GroundCells.differ(was, box, function(key: number)
			local c = key % LAYER
			if had[c] and not done[c] then
				backs[c] = true
			end
		end)
		for _ in backs do
			ready.back += 1
		end
		return { page = page, text = text, box = box, was = was }
	end
	for _, name in order do
		breathe()
		table.insert(ready.pages, ready.work(name))
	end
	if drowned then
		table.insert(ready.left, "Part of it lies under water, which is left as it is.")
	end
	if lower then
		table.insert(ready.left, "Close by another road there the ground stays lower than it, or it would lie over that one.")
	end
	return ready
end

-- Whether somebody else is in the place too (Team Create).
local function together(): boolean
	local ok, others = pcall(function(): boolean
		return #(game:GetService("Players") :: any):GetPlayers() > 1
	end)
	return ok and others
end
-- (with others there: the pages written last, as they were kept, and when: see watch)
local wrote: { [string]: string }, since = {}, 0

-- The cells of a page as they are now, those that one (see prepare: work) was worked out from.
local function now(one: any): any
	return GroundCells.read(one.page.name, one.was.y0, one.was.y0 + one.was.ny - 1)
end
-- Whether a page isn't what it was any more when that was worked out: the ground or the book changed by hand in a frame given since, by an undo, or in
-- another Studio (Team Create).
local function stale(one: any): boolean
	local changed = GroundBook.text(one.page.name) ~= one.text
	if one.box and not changed then
		GroundCells.differ(one.was, now(one), function()
			changed = true
		end)
	end
	return changed
end

-- Those of the roads that were gone when that was worked out that still are. One that's back in its place since (the user undid its deletion meanwhile) keeps
-- its ground: every page is worked out again then, see apply.
function Ground.still(ready: any): { string }
	local gone, still = {}, {}
	for _, id in if #ready.gone > 0 then GroundBook.gone(RoadData.storedRoads(), nil) else {} do
		gone[id] = true
	end
	for _, id in ready.gone do
		if gone[id] then
			table.insert(still, id)
		else
			ready.out[id], ready.again = nil, true
		end
	end
	ready.gone = still
	return still
end

-- Makes it so, in the undo step it's called in; each (optional) is called before each page of it (a whole city has many: frames for Studio). Returns
-- { cut, filled (the most it was cut down and filled up, in studs; 0: nowhere), back (how many columns are as they were before any road again), left
-- ({ string }: what stayed as it was, and why: a plain sentence each) }.
function Ground.apply(ready: any, each: (() -> ())?): any
	if ready then
		Ground.still(ready)
		if ready.again then
			ready.cut, ready.filled, ready.back = 0, 0, 0
		end
	end
	for _, one in ready and ready.pages or {} do
		if each then
			each()
		end
		if ready.again or stale(one) then
			one = ready.work(one.page.name)
		end
		-- (what's to be put back later is in the book before the ground's changed, and only out of it once that's back)
		local page, goes = one.page, next(one.page.by) == nil
		if not goes then
			GroundBook.put(page)
		end
		local other = goes
		if one.box and GroundCells.write(one.box, one.was) > 0 and not goes then
			-- (as Studio keeps it: were how full a cell is rounded there, it would pass for changed by hand from now on, and never go back)
			local is = now(one)
			for key, left in page.left do
				local v = GroundCells.get(is, key)
				if v ~= left then
					page.left[key], other = v or left, true
				end
			end
			page.sign = if other then GroundBook.sign(is) else page.sign
		end
		if other then
			GroundBook.put(page)
		end
		if together() then
			wrote[page.name], since = GroundBook.text(page.name) :: any, os.clock()
		end
	end
	return {
		cut = ready and ready.cut or 0, filled = ready and ready.filled or 0, back = ready and ready.back or 0, left = ready and ready.left or {},
	}
end

-- What prepare gives, for taking away all that the roads and tracks `ids` did to the ground (Put The Ground Back Under Selected Roads; gone: those deleted by
-- hand, so one that's back in its place by the time that's applied keeps it: see still).
function Ground.restore(ids: { string }, gone: boolean?): any
	local ready = Ground.prepare({}, {}, {}, ids)
	ready.gone = if gone then ids else {}
	return ready
end

-- Whether ground stands over any of those plates (what take gave) whose road leaves it as it is; and whether grass blades come up through them: over a
-- twentieth of them there's Grass (or a material of the place's own made from it) less than 2 studs under their tops, and the place's grass isn't known to
-- have no blades (Terrain > Decoration off). For the status to say so.
function Ground.comesThrough(taken: any): (boolean, boolean)
	local params = look()
	local through, looked, grass = false, 0, 0
	for _, one in taken or {} do
		for i, t in if GROUND.asked(one.rec.settings) then {} else one.plates do
			if i % 64 == 0 then
				breathe()
			end
			local mid = Vector3.zero
			for _, p in t.pts do
				mid += p / #t.pts
			end
			local spots = { mid }
			for _, p in t.pts do
				table.insert(spots, mid + (p - mid) * 0.8)
			end
			for _, p in spots do
				local hit = workspace:Raycast(p + Vector3.new(0, ABOVE, 0), Vector3.new(0, -ABOVE - 3, 0), params)
				local up = if hit then hit.Position.Y - p.Y else -huge
				-- (not ground that hangs over it high up, with air between: a ray up from the road meets that, one that starts in the ground meets nothing)
				local over = up > 0.05 and not workspace:Raycast(p + Vector3.new(0, 0.03, 0), Vector3.new(0, ABOVE, 0), params)
				through = through or over
				looked += 1
				grass += if hit and GROUND.BLADES[hit.Material.Name] and (over or (up > -2 and up <= 0.05)) then 1 else 0
			end
		end
	end
	local known, decorated = pcall(function(): any
		return (workspace.Terrain :: any).Decoration
	end)
	return through, looked > 0 and grass >= 0.05 * looked and not (known and decorated == false)
end

-- What the status says of what apply did: nothing, or a sentence and more for what was left, each with a space before it.
function Ground.describe(done: any): string
	local bits = {}
	if done.cut > 0 then
		table.insert(bits, "cut away where it stood over the road")
	end
	if done.filled > 0 then
		table.insert(bits, string.format("filled up to %.3g studs under it", done.filled))
	end
	if done.back > 0 then
		table.insert(bits, "put back where no road is any more")
	end
	local said = if #bits > 0 then " Ground: " .. table.concat(bits, ", ") .. "." else ""
	for _, why in done.left do
		said ..= " " .. why
	end
	return said
end

-- What GroundBook.gone says, for a build to put back. With others in the place, only what's been gone for a while: a road one of them builds again is gone
-- here till all of the new one has come, and its ground would be put back over it.
local missing: { [string]: number } = {}
function Ground.gone(recs: any, tracks: any?): { string }
	local ids, now, out = GroundBook.gone(recs, tracks), {}, {}
	for _, id in ids do
		now[id] = missing[id] or os.clock()
		if os.clock() - now[id] >= 20 * GROUND.WAIT then
			table.insert(out, id)
		end
	end
	missing = now
	return if together() then out else ids
end

-- From now on, the ground of a road or track deleted by hand is put back, in an undo step of its own, Put The Ground Back: once its model has been gone
-- from the Workspace for Config.GROUND.WAIT seconds, and it wasn't the plugin's doing, nor an undo's. ui: the panel's run, record and setStatus.
function Ground.watch(ui: any)
	-- (in a game being tried out, nothing is put back)
	local ok, running = pcall(function(): boolean
		return game:GetService("RunService"):IsRunning()
	end)
	if ok and running then
		return
	end
	-- (with others in the place: a road one of them builds again is gone here till all of the new one has come)
	local function pause(): number
		return if together() then 10 * GROUND.WAIT else GROUND.WAIT
	end
	-- (and whoever deletes one puts its ground back, nobody else: both would, each with an undo step for it. It's who had it selected)
	local picked: { any }, before: { any } = {}, {}
	Config.Selection.SelectionChanged:Connect(function()
		before, picked = picked, if together() then Config.Selection:Get() else {}
	end)
	local function here(d: any): boolean
		for _, list in if together() then { picked, before } else {} do
			for _, one in list do
				if one == d or one:IsDescendantOf(d) or d:IsDescendantOf(one) then
					return true
				end
			end
		end
		return not together()
	end
	-- (removed: gone in this very moment, which an undo or redo that did it still takes back out; waiting: since when each has been gone)
	local removed: { [string]: boolean }, waiting: { [string]: number } = {}, {}
	local timed = false
	-- (what's kept for roads that are still there goes into the book again where it's gone from that: see GroundBook.mend)
	local function mend(texts: { [string]: string })
		local pages = GroundBook.mend(texts)
		if #pages > 0 then
			ui.record("Keep The Old Ground", function()
				for _, page in pages do
					GroundBook.put(page)
				end
			end)
		end
	end
	-- (the book as it was a second or two ago, with others in the place: an undo takes what they built since out of it. And what was written here a few seconds
	-- ago: another Studio may have written the same page at the same moment, and last)
	local book: any, older: any = { at = 0, texts = {} }, { at = 0, texts = {} }
	local function note()
		task.delay(1, note)
		if together() then
			older, book = book, { at = os.clock(), texts = GroundBook.texts() }
			if next(wrote) ~= nil and os.clock() - since > 3 then
				local mine = wrote
				wrote = {}
				mend(mine)
			end
		end
	end
	note()
	for _, signal in { Config.ChangeHistoryService.OnUndo, Config.ChangeHistoryService.OnRedo } do
		signal:Connect(function()
			table.clear(removed)
			if together() then
				mend((if os.clock() - book.at > 0.3 then book else older).texts)
			end
		end)
	end
	local function putBack()
		timed = false
		local ripe, soon = {}, huge
		for id, since in waiting do
			local left = since + pause() - os.clock()
			if left <= 0.01 then
				ripe[id] = true
			else
				soon = min(soon, left)
			end
		end
		local busy = next(ripe) ~= nil
		if busy then
			ui.run(function()
				busy = false
				for id in ripe do
					waiting[id] = nil
				end
				-- (one built again, or put somewhere else in the place, isn't gone)
				local ids = {}
				for _, id in GroundBook.gone(RoadData.storedRoads(), nil) do
					if ripe[id] then
						table.insert(ids, id)
					end
				end
				if #ids == 0 then
					return
				end
				local ready = Ground.restore(ids, true)
				ids = Ground.still(ready)
				if #ids == 0 then
					return
				end
				ui.record("Put The Ground Back", function()
					Ground.apply(ready)
				end)
				ui.setStatus(string.format("Put the ground back as it was where %s. (Want %s back too? Press Ctrl+Z twice.)",
					if #ids == 1 then "the road was deleted" else #ids .. " roads were deleted", if #ids == 1 then "the road" else "them"))
			end, true)
		end
		-- (something else running: once that's done; a build may have seen to it by then)
		if (busy or soon < huge) and not timed then
			timed = true
			task.delay(if busy then 1 else soon, putBack)
		end
	end
	workspace.DescendantRemoving:Connect(function(d: any)
		local id = if d:IsA("Model") then d:GetAttribute(RoadData.ID_ATTR) else nil
		if type(id) == "string" and not here(d) then
			missing[id] = missing[id] or os.clock()
		elseif type(id) == "string" and GroundBook.has(id) then
			removed[id] = true
			task.defer(function()
				if removed[id] then
					removed[id] = nil
					waiting[id] = os.clock()
					if not timed then
						timed = true
						task.delay(pause(), putBack)
					end
				end
			end)
		end
	end)
end
return Ground
