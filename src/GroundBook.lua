--[[
	GroundBook: The ground as it was before any road (Put It Back Afterwards, Terrain tab): one book for all roads and tracks, a folder in
	ServerStorage (Config.GROUND.FOLDER; players never get it) with a StringValue for each page that has something (see GroundShape for pages). In
	it: every changed cell as it was, and what each road there wants, by its id. The ground is always the old one and what all the roads there want,
	so it doesn't matter which was built first: one that's built again, moved or gone takes its own out, and where nobody wants anything any more the
	old cells go back. What's been changed by hand since is the user's: it counts as old from then on (a cell that isn't what was left there).
	A page: { name, old, left = { [key of a cell] = the cell as it was, as we left it } (numbers: see GroundCells), by = { [a road's id] = { look =
	what the ground is made of for it (see GroundCells.shape), columns = { [column] = { cut, fill, zone } } (see GroundShape.wants), bore = { [key] =
	what its tunnel leaves of the cell (see GroundCells.bored) }, under = { [column] = how high what's paved on its bridge is there, where that's close over
	the ground (see GroundCells.clip) } (nil: none) } }, sign = { y0, ny, marks } = how all of its ground lay, changed or not, when it was written (see
	GroundCells.marks): by that it's known where the user has made other ground since (see anew). Nothing old comes back there.
]]

local Config = require(script.Parent.Config)
local RoadData = require(script.Parent.RoadData)
local GroundCells = require(script.Parent.GroundCells)

local GROUND = Config.GROUND
local HttpService = RoadData.HttpService
local LAYER, LOW = GroundCells.LAYER, GroundCells.LOW
local floor, min, max, huge = math.floor, math.min, math.max, math.huge

local GroundBook: any = {}

-- how far down the ground is looked for; the attribute that says whose ground a page has
local DEEP, WHOSE = 5000, "Roads"

--------------------------------------------------------------------------------
-- As text
--------------------------------------------------------------------------------

local LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local letterOf, numberOf = {}, {}
for i = 0, 63 do
	letterOf[i] = string.sub(LETTERS, i + 1, i + 1)
	numberOf[string.byte(LETTERS, i + 1)] = i
end

local function toText(b: buffer): string
	-- (packed by Studio where it can)
	local ok, packed = pcall(function(): string
		local service: any = game:GetService("EncodingService" :: any)
		return "z" .. buffer.tostring(service:Base64Encode(service:CompressBuffer(b, (Enum :: any).CompressionAlgorithm.Zstd, 5)))
	end)
	if ok and #packed > 1 then
		return packed
	end
	local out, n, len = table.create(buffer.len(b) // 3 + 2), 1, buffer.len(b)
	out[1] = "p"
	for i = 0, len - 1, 3 do
		local v = buffer.readu8(b, i) * 65536 + (if i + 1 < len then buffer.readu8(b, i + 1) * 256 else 0) + (if i + 2 < len then buffer.readu8(b, i + 2) else 0)
		n += 1
		out[n] = letterOf[v // 262144] .. letterOf[v // 4096 % 64] .. (if i + 1 < len then letterOf[v // 64 % 64] else "") .. (if i + 2 < len then letterOf[v % 64] else "")
	end
	return table.concat(out)
end

local function fromText(text: string): buffer
	if string.sub(text, 1, 1) == "z" then
		local service: any = game:GetService("EncodingService" :: any)
		return service:DecompressBuffer(service:Base64Decode(buffer.fromstring(string.sub(text, 2))), (Enum :: any).CompressionAlgorithm.Zstd)
	end
	local chars = #text - 1
	local out, at = buffer.create(chars * 3 // 4), 0
	for i = 2, #text, 4 do
		local a, b, c, d = string.byte(text, i, i + 3)
		local v = numberOf[a] * 262144 + numberOf[b] * 4096 + (if c then numberOf[c] * 64 else 0) + (if d then numberOf[d] else 0)
		buffer.writeu8(out, at, v // 65536)
		if c then
			buffer.writeu8(out, at + 1, v // 256 % 256)
		end
		if d then
			buffer.writeu8(out, at + 2, v % 256)
		end
		at += 3
	end
	return out
end

local function sorted(t: any): { any }
	local list = {}
	for k in t do
		table.insert(list, k)
	end
	table.sort(list)
	return list
end

-- A page as text: heights in steps of 1/50 from the lowest of each road's there; cells column by column, from the lowest up.
local function pack(page: any): string
	local b, n = buffer.create(8192), 0
	local function room(k: number)
		if n + k > buffer.len(b) then
			local more = buffer.create(2 * buffer.len(b) + k)
			buffer.copy(more, 0, b, 0, n)
			b = more
		end
	end
	local function u8(v: number)
		room(1)
		buffer.writeu8(b, n, v)
		n += 1
	end
	local function u16(v: number)
		room(2)
		buffer.writeu16(b, n, v)
		n += 2
	end
	local function i32(v: number)
		room(4)
		buffer.writei32(b, n, v)
		n += 4
	end
	local function i16(v: number)
		room(2)
		buffer.writei16(b, n, v)
		n += 2
	end
	-- (cells, by their keys, column by column, each from the lowest up: the column, the lowest, how many on from there; and what one says of each)
	local function cells(of: any, one: (number) -> ())
		local keys = {}
		for key in of do
			table.insert(keys, key % LAYER * 65536 + key // LAYER)
		end
		table.sort(keys)
		i32(#keys)
		local i = 1
		while i <= #keys do
			local count = 1
			while count < 255 and keys[i + count] == keys[i] + count do
				count += 1
			end
			local c, l = keys[i] // 65536, keys[i] % 65536
			u16(c)
			u16(l)
			u8(count)
			for k = 0, count - 1 do
				one(c + LAYER * (l + k))
			end
			i += count
		end
	end
	local function text(s: string)
		u16(#s)
		room(#s)
		buffer.writestring(b, n, s)
		n += #s
	end
	local function cell(v: number)
		local slot, solid, water = GroundCells.parts(v)
		u8(slot + (if solid == 256 then 64 else 0) + (if water > 0 then 128 else 0))
		if slot > 0 and solid < 256 then
			u8(solid - 1)
		end
		if water > 0 then
			u8(water - 1)
		end
	end
	u8(3)
	local ids = sorted(page.by)
	u16(#ids)
	for _, id in ids do
		local one = page.by[id]
		text(id)
		text(HttpService:JSONEncode(one.look))
		local columns = sorted(one.columns)
		local base = huge
		for _, c in columns do
			local w = one.columns[c]
			base = min(base, floor(w.cut * 50 + 0.5), if w.fill then floor(w.fill * 50 + 0.5) else huge)
		end
		base = if base == huge then 0 else base
		u16(#columns)
		i32(base)
		local last = -2
		for _, c in columns do
			local w = one.columns[c]
			local cut, fill = floor(w.cut * 50 + 0.5) - base, if w.fill then floor(w.fill * 50 + 0.5) - base else nil
			local wide = cut > 65535
			u8(w.zone + (if c == last + 1 then 4 else 0) + (if fill then 8 else 0) + (if fill == cut then 16 else 0) + (if wide then 32 else 0)
				+ (if w.roof then 64 else 0))
			if c ~= last + 1 then
				u16(c)
			end
			for _, v in { cut, if fill and fill ~= cut then fill else nil } do
				if wide then
					i32(v)
				else
					u16(v)
				end
			end
			if w.roof then
				i32(floor(w.roof * 50 + 0.5) - base)
			end
			last = c
		end
		cells(one.bore or {}, function(key: number)
			u16(one.bore[key])
		end)
		local under = sorted(one.under or {})
		u16(#under)
		for _, c in under do
			u16(c)
			i16(floor(one.under[c] + 0.5))
		end
	end
	cells(page.old, function(key: number)
		cell(page.old[key])
		cell(page.left[key])
	end)
	local sign = page.sign
	i32(if sign then sign.y0 else 0)
	u16(if sign then sign.ny else 0)
	if sign then
		room(2 * LAYER)
		buffer.copy(b, n, sign.marks)
		n += 2 * LAYER
	end
	local out = buffer.create(n)
	buffer.copy(out, 0, b, 0, n)
	return toText(out)
end

local function unpack(name: string, packed: string): any
	-- (kept by a newer version, in a way this one doesn't know: see open)
	local later: any = { name = name, old = {}, left = {}, by = {}, later = true }
	if not string.find(packed, "^[zp]") then
		return later
	end
	local b, n = fromText(packed), 0
	local function u8(): number
		n += 1
		return buffer.readu8(b, n - 1)
	end
	local function u16(): number
		n += 2
		return buffer.readu16(b, n - 2)
	end
	local function i32(): number
		n += 4
		return buffer.readi32(b, n - 4)
	end
	local function i16(): number
		n += 2
		return buffer.readi16(b, n - 2)
	end
	local function cells(one: (number) -> ())
		local rest = i32()
		while rest > 0 do
			local c, l, count = u16(), u16(), u8()
			for k = 0, count - 1 do
				one(c + LAYER * (l + k))
			end
			rest -= count
		end
	end
	local function text(): string
		local len = u16()
		n += len
		return buffer.readstring(b, n - len, len)
	end
	local function cell(): number
		local head = u8()
		local slot = head % 64
		local solid = if head // 64 % 2 == 1 then 256 elseif slot > 0 then u8() + 1 else 0
		return GroundCells.value(slot, solid, if head >= 128 then u8() + 1 else 0)
	end
	local page: any = { name = name, old = {}, left = {}, by = {} }
	-- (2: before a page had a sign)
	local version = u8()
	if version ~= 2 and version ~= 3 then
		return later
	end
	for _ = 1, u16() do
		local id = text()
		local one: any = { look = HttpService:JSONDecode(text()), columns = {} }
		local count, base = u16(), i32()
		local last = -2
		for _ = 1, count do
			local head = u8()
			local c = if head // 4 % 2 == 1 then last + 1 else u16()
			local read = if head // 32 % 2 == 1 then i32 else u16
			local cut = read()
			local fill = if head // 8 % 2 == 0 then nil elseif head // 16 % 2 == 1 then cut else read()
			local roof = if head // 64 % 2 == 1 then (i32() + base) / 50 else nil
			one.columns[c] = { cut = (cut + base) / 50, fill = if fill then (fill + base) / 50 else nil, zone = head % 4, roof = roof }
			last = c
		end
		local bore, under = {}, {}
		cells(function(key: number)
			bore[key] = u16()
		end)
		for _ = 1, u16() do
			local c = u16()
			under[c] = i16()
		end
		one.bore, one.under = if next(bore) ~= nil then bore else nil, if next(under) ~= nil then under else nil
		page.by[id] = one
	end
	cells(function(key: number)
		page.old[key] = cell()
		page.left[key] = cell()
	end)
	local y0, ny = if version == 3 then i32() else 0, if version == 3 then u16() else 0
	if ny > 0 then
		local marks = buffer.create(2 * LAYER)
		buffer.copy(marks, 0, b, n, 2 * LAYER)
		page.sign = { y0 = y0, ny = ny, marks = marks }
	end
	return page
end

--------------------------------------------------------------------------------
-- The folder
--------------------------------------------------------------------------------

local function folderOf(): any
	return Config.ServerStorage:FindFirstChild(GROUND.FOLDER)
end
-- Every page kept: that folder's, and those of any other of its name (in Team Create, two Studios that build at the same moment make one each). more: the
-- others, as they were when that was last asked, which each build does first.
local more: { any } = {}
local function all(): { any }
	local out = {}
	more = {}
	for _, folder in Config.ServerStorage:GetChildren() do
		if folder.Name == GROUND.FOLDER then
			table.insert(more, folder)
			for _, kept in folder:GetChildren() do
				if kept:IsA("StringValue") then
					table.insert(out, kept)
				end
			end
		end
	end
	return out
end
-- What page `name` is kept as; nil: it isn't.
local function keptAs(name: string): any
	local folder = folderOf()
	local kept: any = folder and folder:FindFirstChild(name)
	for i = 1, if kept or #more < 2 then 0 else #more do
		kept = kept or more[i]:FindFirstChild(name)
	end
	return if kept and kept:IsA("StringValue") then kept else nil
end
function GroundBook.text(name: string): string?
	local kept = keptAs(name)
	return if kept then kept.Value else nil
end

-- (pages read last, by the text they're kept as: only looked at, never changed)
local seen: { [string]: any } = {}
local function peek(name: string): any
	local kept = keptAs(name)
	if not kept or kept.Value == "" then
		return nil
	end
	local one = seen[name]
	if not one or one.text ~= kept.Value then
		-- (one that can't be read, cut short by hand say: as if it weren't there)
		local ok, page = pcall(unpack, name, kept.Value)
		one = { text = kept.Value, page = if ok then page else nil }
		if one.page then
			-- (which layers of each column were changed)
			local span = {}
			for key in one.page.old do
				local c, l = key % LAYER, key // LAYER - LOW
				local s = span[c]
				if s then
					s[1], s[2] = min(s[1], l), max(s[2], l)
				else
					span[c] = { l, l }
				end
			end
			one.page.span = span
		end
		seen[name] = one
	end
	return one.page
end

-- What the book has of `page`, to be changed and put back (see put); nil: nothing.
function GroundBook.open(name: string): any
	local page = peek(name)
	if not page then
		return nil
	elseif page.later then
		error(string.format("The old ground kept in this place (ServerStorage > %s > %s) is from a newer version of this plugin, so nothing was "
			.. "changed: update it. Or press Forget The Old Ground (Land > Terrain).", GROUND.FOLDER, name), 0)
	end
	local by = {}
	for id, one in page.by do
		by[id] = { look = one.look, columns = one.columns, bore = one.bore, under = one.under }
	end
	return { name = name, old = table.clone(page.old), left = table.clone(page.left), by = by, sign = page.sign }
end

-- How all the ground of a page lies in box (see GroundCells.marks), to be kept with it.
function GroundBook.sign(box: any): any
	return { y0 = box.y0, ny = box.ny, marks = GroundCells.marks(box, box.y0, box.ny) }
end
-- Which columns of page (as open gives it) the user has made anew since that was written, { [column] = true } (see GroundCells.anew), and its marks now: of the
-- old ground nothing comes back there, neither into the air nor into what's there now. box: how the page is now, where that's been read.
function GroundBook.anew(page: any, box: any?): ({ [number]: boolean }, buffer?)
	local sign = page.sign
	if not sign then
		return {}, nil
	end
	local is: any = if box and box.y0 <= sign.y0 and box.y0 + box.ny >= sign.y0 + sign.ny then box
		else GroundCells.read(page.name, sign.y0, sign.y0 + sign.ny - 1)
	local marks = GroundCells.marks(is, sign.y0, sign.ny)
	return GroundCells.anew(sign.marks, marks), marks
end
-- (what's the user's own by now is none of the book's any more)
local function settle(page: any, box: any?)
	local own = GroundBook.anew(page, box)
	for key in if next(own) ~= nil then page.old else {} do
		if own[key % LAYER] then
			page.old[key], page.left[key] = nil, nil
		end
	end
end

-- Keeps what open gave, changed since, as `page` (nobody wanting anything there: gone from the book).
function GroundBook.put(page: any)
	local folder = folderOf()
	local kept = keptAs(page.name)
	if next(page.by) == nil then
		local from = kept and kept.Parent
		if from then
			kept.Parent = nil
			from.Parent = if #from:GetChildren() == 0 then nil else from.Parent
		end
		return
	end
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = GROUND.FOLDER
		folder.Parent = Config.ServerStorage
	end
	if not kept then
		kept = Instance.new("StringValue")
		kept.Name = page.name
	end
	kept.Value = pack(page)
	kept:SetAttribute(WHOSE, table.concat(sorted(page.by), ","))
	kept.Parent = kept.Parent or folder
end

-- The names of the pages with anything of one of `ids` ({ [id] = true }; nil: every page there is).
function GroundBook.pages(ids: { [string]: boolean }?): { string }
	local out = {}
	for _, kept in all() do
		local found = ids == nil
		for id in string.gmatch(tostring(kept:GetAttribute(WHOSE) or ""), "[^,]+") do
			found = found or (ids :: any)[id] == true
		end
		if found and not table.find(out, kept.Name) then
			table.insert(out, kept.Name)
		end
	end
	table.sort(out)
	return out
end

-- Whether the book has anything of road or track `id`.
function GroundBook.has(id: string): boolean
	return folderOf() ~= nil and #GroundBook.pages({ [id] = true }) > 0
end

-- The ids of those it has something of that aren't there any more: recs, tracks: the stored roads and tracks, by id (tracks nil: not read yet; it
-- reads them itself where it needs them, so with an empty book this costs nothing).
function GroundBook.gone(recs: any, tracks: any?): { string }
	local out, told, there = {}, {}, nil :: any
	for _, kept in all() do
		for id in string.gmatch(tostring(kept:GetAttribute(WHOSE) or ""), "[^,]+") do
			if recs[id] then
				continue
			end
			tracks = tracks or RoadData.storedTracks()
			if (tracks :: any)[id] then
				continue
			end
			if not there then
				-- (one that's in the place, but not in the Roads folder - put in one of the user's own, say - or whose data can't be read, isn't gone)
				local known = {}
				there = {}
				for _, list in { recs, tracks :: any } do
					for _, rec in list do
						known[rec.model or rec] = true
					end
				end
				for _, m in workspace:GetDescendants() do
					if m:IsA("Model") and not known[m] then
						there[m:GetAttribute(RoadData.ID_ATTR) or ""] = true
					end
				end
			end
			-- (nor is anything of a page this version can't read to be seen to: see open)
			local page = peek(kept.Name)
			told[id] = told[id] or there[id] or (page ~= nil and page.later == true)
			if told[id] == false then
				told[id] = true
				table.insert(out, id)
			end
		end
	end
	table.sort(out)
	return out
end

-- Team Create: undoing takes a page back to what it was before that step, without what others have built there since: their old ground would be gone from the
-- book for good. texts: every page as it was kept. mend(was: what texts gave just before the undo): the pages that lack a road that's still in the place, with
-- it in them again, and the cells still as it left them: for put.
function GroundBook.texts(): { [string]: string }
	local out = {}
	for _, kept in all() do
		out[kept.Name] = out[kept.Name] or kept.Value
	end
	return out
end
function GroundBook.mend(was: { [string]: string }): { any }
	local out, there = {}, nil :: any
	for name, text in was do
		if GroundBook.text(name) == text then
			continue
		end
		local ok, old = pcall(unpack, name, text)
		local page = GroundBook.open(name) or { name = name, old = {}, left = {}, by = {} }
		local lo, hi = huge, -huge
		for key in if ok then old.old else {} do
			lo, hi = min(lo, key // LAYER - LOW), max(hi, key // LAYER - LOW)
		end
		local box = if lo <= hi then GroundCells.read(name, lo, hi) else nil
		local back: { [string]: boolean } = {}
		for id, one in if box then old.by else {} do
			if not there then
				there = {}
				for _, m in workspace:GetDescendants() do
					if m:IsA("Model") then
						there[m:GetAttribute(RoadData.ID_ATTR) or ""] = true
					end
				end
			end
			if there[id] and not page.by[id] then
				-- (only while the ground is as it left it there: where it was that road's own build that's been undone, the one that's back never had that. By what's
				-- under and right beside it, if there's any here: its slopes may be another's too)
				local still, slopes = 0, 0
				for key, left in old.left do
					local w = one.columns[key % LAYER]
					local as = if GroundCells.get(box, key) == left then 1 else -1
					if (w and w.zone <= 2) or (one.bore and one.bore[key]) then
						still += as
					elseif w then
						slopes += as
					end
				end
				if (if still ~= 0 then still else slopes) > 0 then
					page.by[id], back[id] = one, true
					out[page] = true
				end
			end
		end
		for key, first in if out[page] then old.old else {} do
			if page.old[key] == nil and GroundCells.get(box, key) == old.left[key] then
				page.old[key], page.left[key] = first, old.left[key]
			end
		end
		if out[page] and old.sign then
			-- (all of it lies as it did then, but for what the undo has changed: where the others of then are, or were)
			local sign = { y0 = old.sign.y0, ny = old.sign.ny, marks = buffer.create(2 * LAYER) }
			buffer.copy(sign.marks, 0, old.sign.marks)
			local is = GroundBook.sign(GroundCells.read(name, sign.y0, sign.y0 + sign.ny - 1)).marks
			for _, by in { old.by, page.by } do
				for id, one in by do
					for c in if back[id] then {} else one.columns do
						buffer.writeu16(sign.marks, 2 * c, buffer.readu16(is, 2 * c))
					end
					for key in if back[id] then {} else one.bore or {} do
						buffer.writeu16(sign.marks, 2 * (key % LAYER), buffer.readu16(is, 2 * (key % LAYER)))
					end
				end
			end
			page.sign = sign
		end
	end
	local list = {}
	for page in out do
		table.insert(list, page)
	end
	return list
end

-- Throws the book away: nothing can be put back any more, the ground stays as it is now. In the undo step of whoever calls it.
function GroundBook.forget()
	all()
	for _, folder in more do
		folder.Parent = nil
	end
end

-- Keeps what a tunnel of road or track `id` took out of the ground, to be put back when that goes: box as it was carved (see GroundCells.carve: its bore goes
-- with it), was: the same place before that. Once the box is written, in the same undo step: what's kept is what Studio has there by then. Only where that
-- road keeps the ground as it was (set: its settings). No cell that's changed is ever left out, whatever the box says of a bore.
function GroundBook.carved(id: string, box: any, was: any, set: any)
	if not GROUND.asked(set) or set.GroundKeep == false then
		return
	end
	local name = box.x // 32 .. "," .. box.z // 32
	local page = GroundBook.open(name) or { name = name, old = {}, left = {}, by = {} }
	-- (all of the page as it is now, as far as it's kept how that lies; and as it was before)
	local lo, hi = was.y0, was.y0 + was.ny - 1
	if page.sign then
		lo, hi = min(lo, page.sign.y0), max(hi, page.sign.y0 + page.sign.ny - 1)
	end
	local is = GroundCells.read(name, lo, hi)
	local before = GroundCells.copy(is)
	local skip = LAYER * (was.y0 - lo)
	buffer.copy(before.mat, skip, was.mat)
	buffer.copy(before.occ, 2 * skip, was.occ)
	buffer.copy(before.water, 2 * skip, was.water)
	settle(page, before)
	local one = page.by[id] or { look = { depth = 0 }, columns = {} }
	local bore = table.clone(one.bore or {})
	for key, b in box.bore or {} do
		local had = bore[key]
		bore[key] = if had then math.min(had % 512, b % 512) + 512 * math.max(had // 512, b // 512) else b
	end
	-- (were how full a cell is rounded there, it would pass for changed by hand from now on, and never go back)
	GroundCells.differ(before, is, function(key: number, had: number, now: number)
		if not bore[key] then
			local slot, solid = GroundCells.parts(now)
			local as, full = GroundCells.parts(had)
			bore[key] = (if solid < full then solid + GroundCells.rough(slot) else 511) + (if solid > 0 and slot ~= as then 512 * slot else 0)
		end
		-- (changed by hand since: that's what it was. As it was first: nothing to keep)
		local first = if page.old[key] and page.left[key] == had then page.old[key] else had
		page.old[key], page.left[key] = if first ~= now then first else nil, if first ~= now then now else nil
	end)
	if next(bore) ~= nil then
		one.bore = bore
		page.by[id], page.sign = one, GroundBook.sign(is)
		GroundBook.put(page)
	end
end

-- Does fn, which changes ground in page `name` for good (a tunnel with Leave It): how that lies then is what the book goes by from there on.
function GroundBook.around(name: string, fn: () -> any): any
	local kept = peek(name)
	local page = if kept and kept.sign then GroundBook.open(name) else nil
	if page then
		settle(page)
	end
	local out = fn()
	if page then
		page.sign = GroundBook.sign(GroundCells.read(name, page.sign.y0, page.sign.y0 + page.sign.ny - 1))
		GroundBook.put(page)
	end
	return out
end

--------------------------------------------------------------------------------
-- The ground without a road's own work
--------------------------------------------------------------------------------

-- Page `page` of column ix, iz, and which column it is there.
local function columnOf(ix: number, iz: number): (any, number)
	return peek(ix // 32 .. "," .. iz // 32), ix % 32 + 32 * (iz % 32)
end
-- Whether road `id` (nil: any) did anything to column c of page.
local function touched(page: any, c: number, id: string?): boolean
	if not page then
		return false
	elseif not id then
		return page.span[c] ~= nil
	end
	local one = page.by[id]
	return one ~= nil and (one.columns[c] ~= nil or ((one.bore ~= nil or one.under ~= nil) and page.span[c] ~= nil))
end

-- Whether column c of a page, as peek gives it, is the user's own by now: asked for one at a time, so what anew says is kept: in the same frame, as nobody
-- changes any ground in the middle of one, and a second long, but where a column isn't as it was left (odd) that was so then. (The frames are counted from
-- the first time on that's asked: with Ground Under Roads never used, nothing runs for it.)
local made: { [string]: any }, frame, counts = {}, 0, false
local function theirs(page: any, c: number, odd: boolean): boolean
	if not counts then
		counts = true
		game:GetService("RunService").Heartbeat:Connect(function()
			frame += 1
		end)
	end
	local one = made[page.name]
	if not one or one.page ~= page or (one.frame ~= frame and (os.clock() - one.at > 1 or (odd and one.marks ~= nil
		and math.abs(buffer.readu16(one.marks, 2 * c) - buffer.readu16(page.sign.marks, 2 * c)) <= GroundCells.SAME))) then
		local set, marks = GroundBook.anew(page)
		one = { page = page, at = os.clock(), frame = frame, set = set, marks = marks }
		made[page.name] = one
	end
	return one.set[c] == true
end

-- Columns ix, iz and on (nx by nz of them), from cell lo up to hi, without anything road `id` (nil: any) did to them: { [a + nx * c] = { m, o, w } }, a and c
-- from 0: the material, ground and water of each cell (see GroundCells), from the lowest (1) up.
local function without(id: string?, ix: number, iz: number, nx: number, nz: number, lo: number, hi: number): any
	local out = {}
	local ny = hi - lo + 1
	for i = 0, nx * nz - 1 do
		out[i] = { m = table.create(ny, 0), o = table.create(ny, 0), w = table.create(ny, 0) }
	end
	GroundCells.each(ix, lo, iz, nx, ny, nz, function(a: number, b: number, c: number, slot: number, solid: number, water: number)
		local one = out[a + nx * c]
		one.m[b + 1], one.o[b + 1], one.w[b + 1] = slot, solid, water
	end)
	local materials, blades = nil :: any, nil :: any
	for i = 0, nx * nz - 1 do
		local one = out[i]
		local page, c = columnOf(ix + i % nx, iz + i // nx)
		if page and page.span[c] then
			local odd = false
			for l = 1, ny do
				local left = page.left[c + LAYER * (lo + l - 1 + LOW)]
				odd = odd or (left ~= nil and math.abs(select(2, GroundCells.parts(left)) - one.o[l]) > GroundCells.SAME)
			end
			local own = theirs(page, c, odd)
			for l = 1, ny do
				local key = c + LAYER * (lo + l - 1 + LOW)
				local old = page.old[key]
				if old and not own and page.left[key] == GroundCells.value(one.m[l], one.o[l], one.w[l]) then
					one.m[l], one.o[l], one.w[l] = GroundCells.parts(old)
				end
			end
			-- (and what the others there want)
			local wants, looks, ids = {}, {}, {}
			for other, w in if id then page.by else {} do
				if other ~= id then
					wants[other], looks[other] = w.columns, w.look
					table.insert(ids, other)
				end
			end
			table.sort(ids)
			local cut, fill, zone, look, roof = GroundCells.together(wants, looks, ids, c)
			if cut then
				materials = materials or GroundCells.materials()
				blades = blades or GroundCells.blades(materials, GROUND.BLADES)
				GroundCells.shape(one.m, one.o, one.w, GroundCells.under(roof, lo, ny), lo, cut, fill, zone, look, materials, blades)
			end
			for _, other in ids do
				for l = 1, if page.by[other].bore then ny else 0 do
					local bore = page.by[other].bore[c + LAYER * (lo + l - 1 + LOW)]
					if bore then
						one.m[l], one.o[l], one.w[l] = GroundCells.parts(GroundCells.bored(GroundCells.value(one.m[l], one.o[l], one.w[l]), bore, {}))
					end
				end
			end
		end
	end
	return out
end

-- How high Studio draws the ground at u, v (0 to 1) of the way from column 1, 1 of `columns` to the next ones (nx by nz of them, from 0, as without gives them:
-- their ny cells from lo up), looking down from `from`; nil: it isn't in those. In each cube between the middles of 2 by 2 by 2 cells that aren't all ground nor
-- all air is a point, at the mean of where the cube's edges come out of the ground (see GroundCells.occupancy); and round each edge that does, the points of the
-- four cubes there make two triangles.
local function drawn(columns: any, nx: number, nz: number, ny: number, lo: number, u: number, v: number, from: number): number?
	local function full(a: number, l: number, c: number): number
		return columns[a + nx * c].o[l]
	end
	-- (in cells: across from column 0, up from the middle of an imagined one under the lowest)
	local points: { [number]: { number } } = {}
	local function point(a: number, l: number, c: number): { number }
		local key = a + 4 * c + 16 * l
		if points[key] then
			return points[key]
		end
		local x, y, z, n = 0, 0, 0, 0
		for e = 0, 11 do
			local way, s, t = e // 4, e % 2, e // 2 % 2
			local p, q, r = if way == 0 then 0 else s, if way == 0 then s elseif way == 1 then 0 else t, if way == 2 then 0 else t
			local one = full(a + p, l + q, c + r)
			local two = full(a + p + (if way == 0 then 1 else 0), l + q + (if way == 1 then 1 else 0), c + r + (if way == 2 then 1 else 0))
			if (one > 0) ~= (two > 0) then
				local f = if one > 0 then one / 256 else 1 - two / 256
				x, y, z, n = x + p + (if way == 0 then f else 0), y + q + (if way == 1 then f else 0), z + r + (if way == 2 then f else 0), n + 1
			end
		end
		points[key] = { a + x / n, l + y / n, c + z / n }
		return points[key]
	end
	local px, pz, top = 1 + u, 1 + v, (from - 2) / 4 - lo + 1 + 1e-3
	local best: number? = nil
	-- (a triangle, its corners in order as seen from outside: met from above only where it faces up)
	local function met(a: { number }, b: { number }, c: { number })
		local d = (b[1] - a[1]) * (c[3] - a[3]) - (c[1] - a[1]) * (b[3] - a[3])
		if d > -1e-9 then
			return
		end
		local s = ((px - a[1]) * (c[3] - a[3]) - (c[1] - a[1]) * (pz - a[3])) / d
		local t = ((b[1] - a[1]) * (pz - a[3]) - (px - a[1]) * (b[3] - a[3])) / d
		if s > -1e-6 and t > -1e-6 and s + t < 1 + 1e-6 then
			local y = a[2] + s * (b[2] - a[2]) + t * (c[2] - a[2])
			if y <= top and y > (best or -huge) then
				best = y
			end
		end
	end
	-- (always cut in two from b to d, whatever its shape)
	local function piece(turned: boolean, a: { number }, b: { number }, c: { number }, d: { number })
		if turned then
			met(d, c, b)
			met(d, b, a)
		else
			met(b, c, d)
			met(b, d, a)
		end
	end
	for l = ny - 1, 1, -1 do
		for a = 1, nx - 2 do
			for c = 1, nz - 2 do
				if full(a, l, c) > 0 and full(a, l + 1, c) == 0 then
					piece(false, point(a - 1, l, c - 1), point(a - 1, l, c), point(a, l, c), point(a, l, c - 1))
				end
				-- (the walls between columns)
				local one = full(a, l, c) > 0
				if l > 1 and a == 1 and nx > 3 and one ~= (full(2, l, c) > 0) then
					piece(not one, point(1, l - 1, c - 1), point(1, l, c - 1), point(1, l, c), point(1, l - 1, c))
				end
				if l > 1 and c == 1 and nz > 3 and one ~= (full(a, l, 2) > 0) then
					piece(not one, point(a - 1, l - 1, 1), point(a, l - 1, 1), point(a, l, 1), point(a - 1, l, 1))
				end
			end
		end
		-- (what's further down is lower)
		if best and best >= l then
			break
		end
	end
	return if best then (best - 1 + lo) * 4 + 2 else nil
end

-- How high the ground lies at x, z without anything road or track `id` did to it (nil: any), looking down from `from`: what bridges, tunnels and points
-- laid on the ground go by, or a road would take its own bank for the ground. nil: there's no ground.
function GroundBook.heightWithout(id: string?, x: number, z: number, from: number): number?
	local look = RaycastParams.new()
	look.FilterType = Enum.RaycastFilterType.Include
	look.FilterDescendantsInstances = { workspace.Terrain }
	look.IgnoreWater = true
	local hit = workspace:Raycast(Vector3.new(x, from, z), Vector3.new(0, -DEEP, 0), look)
	local now = if hit then hit.Position.Y else nil
	if not folderOf() then
		return now
	end
	local fx, fz = x / 4 - 0.5, z / 4 - 0.5
	local ix, iz = floor(fx + 1e-4), floor(fz + 1e-4)
	local ax, az = max(fx - ix, 0), max(fz - iz, 0)
	-- (right over the middle of a column, only it and those round it have a say)
	local nx, nz = if ax < 1e-3 then 3 else 4, if az < 1e-3 then 3 else 4
	local lo, hi, any = huge, -huge, false
	for i = 0, nx * nz - 1 do
		local page, c = columnOf(ix - 1 + i % nx, iz - 1 + i // nx)
		any = any or touched(page, c, id)
		local span = page and page.span[c]
		if span then
			lo, hi = min(lo, span[1]), max(hi, span[2])
		end
	end
	if not any or lo > hi then
		return now
	end
	if now then
		lo, hi = min(lo, floor(now / 4)), max(hi, floor(now / 4))
	end
	-- (as a ray does: the first ground met coming down from there, out of what it starts in first)
	lo, hi = lo - 3, min(hi + 3, floor(from / 4) + 1)
	if hi <= lo then
		return now
	end
	return drawn(without(id, ix - 1, iz - 1, nx, nz, lo, hi), nx, nz, hi - lo + 1, lo, ax, az, from)
end

-- Likewise the cell ix, iy, iz (its place on the grid of 4 studs): its material (Water where there's only that; Air: nothing), and how full it is (0 to 1).
function GroundBook.cellWithout(id: string?, ix: number, iy: number, iz: number): (any, number)
	local page, c = columnOf(ix, iz)
	local lo, hi = iy, iy
	if touched(page, c, id) then
		local span = page.span[c]
		lo, hi = min(iy, if span then span[1] else iy) - 3, max(iy, if span then span[2] else iy) + 3
	end
	local one
	if lo == hi then
		one = { m = { 0 }, o = { 0 }, w = { 0 } }
		GroundCells.each(ix, iy, iz, 1, 1, 1, function(_, _, _, slot: number, solid: number, water: number)
			one.m[1], one.o[1], one.w[1] = slot, solid, water
		end)
	else
		one = without(id, ix, iz, 1, 1, lo, hi)[0]
	end
	local l = iy - lo + 1
	if one.o[l] > 0 then
		return GroundCells.madeOf(one.m[l]), one.o[l] / 256
	elseif one.w[l] > 0 then
		return Enum.Material.Water, one.w[l] / 256
	end
	return Enum.Material.Air, 0
end

-- Whether height y is in the ground of column ix, iz, without what road or track `id` did to it (nil: any): see GroundCells.occupancy for how far that reaches.
function GroundBook.within(id: string?, ix: number, iz: number, y: number): boolean
	local iy = floor((y - 2) / 4)
	local function full(at: number): number
		local material, o = GroundBook.cellWithout(id, ix, at, iz)
		return if material == Enum.Material.Water or material == Enum.Material.Air then 0 else o
	end
	local under, over = full(iy), full(iy + 1)
	local up = y - 4 * iy - 2
	return (under > 0 and over > 0) or up < GroundCells.surface(under) or 4 - up < GroundCells.surface(over)
end

return GroundBook
