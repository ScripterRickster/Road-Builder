--[[
	OwnModels: Models of your own for what's built at stops, along tracks and at level crossings (the pieces there are:
	Config.RAIL.MODELS). They're kept in the place, in ServerStorage > RoadBuilderModels, a folder for each piece; a setting
	names the one a piece uses, so each stop, track or tram line keeps its own (and one that's gone leaves the built-in). Taking
	a model in (add), turning it round (turn) and removing it (remove); how one is laid out (of); and putting one in the place:
	standing at a spot (stand), or as a template swept along a line (sweep).

	A model stands on its lowest point, with the middle of what reaches down to that (its feet) at the spot, its pivot's front
	(-Z) facing what the piece faces (a road, a track, a driver). Its RoadPivot attribute (true) has it stand by its pivot
	instead: that says where the spot is in it, as in the examples (see ModelExamples). What has RoadMode = Ignore is left out of
	it, as an example's labels are.
]]

local Config = require(script.Parent.Config)
local Mirror = require(script.Parent.Mirror)
local TemplateAnalysis = require(script.Parent.TemplateAnalysis)
local Templates = require(script.Parent.Templates)

local ServerStorage = Config.ServerStorage
local bounds = TemplateAnalysis.bounds
local record = Templates.record

local OwnModels: any = {}
-- (what says a Model in what's built is a copy of one of the user's own)
OwnModels.ATTR = "RoadBuilderOwn"

local FOLDER, TURNED, PIVOT = "RoadBuilderModels", "RoadTurned", "RoadPivot"
-- how far over a model's lowest point a part of it still counts as one of its feet; the names that say nothing of a model
local FOOT = 0.3
OwnModels.FOLDER, OwnModels.TURNED, OwnModels.PIVOT, OwnModels.FOOT = FOLDER, TURNED, PIVOT, FOOT
local PLAIN = { Model = true, Part = true, MeshPart = true, UnionOperation = true, Union = true, Folder = true, Wedge = true, [""] = true }

local KINDS: { [string]: any } = {}
for _, info in Config.RAIL.MODELS do
	KINDS[info.kind] = info
end
OwnModels.KINDS = KINDS

--------------------------------------------------------------------------------
-- The models there are
--------------------------------------------------------------------------------

-- The folder models for `kind` are kept in (make: made if there's none).
local function shelf(kind: string, make: boolean?): any
	local all: any = ServerStorage:FindFirstChild(FOLDER)
	if not all and make then
		all = Instance.new("Folder")
		all.Name = FOLDER
		all.Parent = ServerStorage
	end
	local name = KINDS[kind].folder
	local one = all and all:FindFirstChild(name)
	if all and not one and make then
		one = Instance.new("Folder")
		one.Name = name
		one.Parent = all
	end
	return one
end

local function usable(inst: any): boolean
	return inst:IsA("Model") or inst:IsA("BasePart")
end

-- The names of the models there are for `kind`, in order.
function OwnModels.names(kind: string): { string }
	local list, seen = {}, {}
	local folder = shelf(kind)
	for _, c in if folder then folder:GetChildren() else {} do
		if usable(c) and not seen[c.Name] then
			seen[c.Name] = true
			table.insert(list, c.Name)
		end
	end
	table.sort(list)
	return list
end

-- The one named `name`; nil if there's none.
function OwnModels.get(kind: string, name: any): any
	local folder = if type(name) == "string" and name ~= "" then shelf(kind) else nil
	for _, c in if folder then folder:GetChildren() else {} do
		if c.Name == name and usable(c) then
			return c
		end
	end
	return nil
end

--------------------------------------------------------------------------------
-- How one is laid out
--------------------------------------------------------------------------------

-- What's said of the models used since fresh() (a missing one, one that can't be used), each once.
local notes: { string } = {}
function OwnModels.note(text: string)
	if not table.find(notes, text) then
		table.insert(notes, text)
	end
end
-- (every one laid out, by itself: { own (or false, and why not), print, round, turn (a number of its own for each time it
-- changed) }; each is looked at again, for changes made to it, the first time it's used after fresh())
local kept: { [any]: any } = {}
local round, turns = 0, 0
function OwnModels.fresh()
	round += 1
	table.clear(notes)
	for inst in kept do
		if not inst:IsDescendantOf(ServerStorage) then
			kept[inst] = nil
		end
	end
end
function OwnModels.notes(): { string }
	return table.clone(notes)
end

-- Copy `model`, joined to nothing outside it, with nothing this plugin keeps with what it built or was told to use.
local function strip(model: any)
	local list = model:GetDescendants()
	table.insert(list, model)
	for _, d in list do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			local a, b = d.Part0, d.Part1
			if not (a and b and a:IsDescendantOf(model) and b:IsDescendantOf(model)) then
				d:Destroy()
				continue
			end
		end
		for k in d:GetAttributes() do
			if string.sub(k, 1, 11) == "RoadBuilder" then
				d:SetAttribute(k, nil)
			end
		end
		for _, tag in d:GetTags() do
			if string.sub(tag, 1, 11) == "RoadBuilder" then
				d:RemoveTag(tag)
			end
		end
	end
end

-- A copy of model `inst` as it's built from: a Model, what's to be left out gone, its parts anchored.
local function clean(inst: any): any
	local copy: any = inst:Clone()
	if not copy then
		error(string.format("'%s' can't be copied: it has Archivable turned off", inst.Name), 0)
	end
	local model = copy
	if not copy:IsA("Model") then
		model = Instance.new("Model")
		model.Name = copy.Name
		for k, v in copy:GetAttributes() do
			model:SetAttribute(k, v)
		end
		copy.Parent = model
		model.WorldPivot = copy:GetPivot()
	end
	for _, d in model:GetDescendants() do
		if d:GetAttribute("RoadMode") == "Ignore" then
			d:Destroy()
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	strip(model)
	return model
end

local function partsOf(model: any): { any }
	local list = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

-- Upright, its -z the way `pivot` faces (level), `turned` degrees round from that.
local function facing(pivot: any, turned: number): any
	local look = pivot.LookVector
	local f = Vector3.new(look.X, 0, look.Z)
	if f.Magnitude < 0.5 then
		-- (it faces straight up or down)
		local up = pivot.UpVector * (if look.Y > 0 then -1 else 1)
		f = Vector3.new(up.X, 0, up.Z)
	end
	return CFrame.lookAt(Vector3.zero, f.Unit) * CFrame.Angles(0, math.rad(turned), 0)
end

-- Model `inst` laid out: { name, model (see clean), F (the frame it stands in, in the model's own space: on the ground at its
-- spot, its front -z), lo, hi (the box round it, by that frame), long, deep (that box's size, side to side and front to back),
-- behind (how far back it reaches from where its front goes), foot ({ lo, hi }: what of it reaches the ground), boxes (each part's
-- box by F, in order: { lo, hi, foot }), count (its parts), pivoted (whether its pivot says where its spot is) }.
local function layout(inst: any): any
	local model = clean(inst)
	local parts = partsOf(model)
	if #parts == 0 then
		error(string.format("'%s' has no parts in it", inst.Name), 0)
	end
	local pivot = model:GetPivot()
	local turn = facing(pivot, tonumber(inst:GetAttribute(TURNED)) or 0)
	local inv = turn:Inverse()
	local boxes, shown = {}, 0
	for i, p in parts do
		local lo, hi = bounds(inv * p.CFrame, p.Size)
		-- (nothing to see, a hinge or a hitbox: no part of how big it is)
		local seen = p.Transparency < 0.99 or p:FindFirstChildWhichIsA("Decal") ~= nil
		shown += if seen then 1 else 0
		boxes[i] = { lo = lo, hi = hi, seen = seen }
	end
	local lo: any, hi: any = nil, nil
	for _, b in boxes do
		if b.seen or shown == 0 then
			lo = if lo then lo:Min(b.lo) else b.lo
			hi = if hi then hi:Max(b.hi) else b.hi
		end
	end
	local a: any, b: any = nil, nil
	for _, box in boxes do
		box.foot = (box.seen or shown == 0) and box.lo.Y <= lo.Y + FOOT
		if box.foot then
			a = if a then a:Min(box.lo) else box.lo
			b = if b then b:Max(box.hi) else box.hi
		end
	end
	local at = Vector3.new((a.X + b.X) / 2, lo.Y, (a.Z + b.Z) / 2)
	local q = inv * pivot.Position
	local pivoted = inst:GetAttribute(PIVOT) == true
	if pivoted then
		at = q
	elseif math.abs(q.Y - lo.Y) < 0.05 and q.X > a.X - 0.01 and q.X < b.X + 0.01 and q.Z > a.Z - 0.01 and q.Z < b.Z + 0.01 then
		-- (a pivot put at its foot on purpose: that's its spot)
		at = Vector3.new(q.X, lo.Y, q.Z)
	end
	for _, box in boxes do
		box.lo -= at
		box.hi -= at
	end
	lo -= at
	hi -= at
	return {
		name = inst.Name, model = model, F = turn * CFrame.new(at), lo = lo, hi = hi, long = hi.X - lo.X, deep = hi.Z - lo.Z,
		behind = if pivoted then math.max(hi.Z, 0.1) else hi.Z - lo.Z, foot = { lo = a - at, hi = b - at }, boxes = boxes,
		count = #parts, pivoted = pivoted,
	}
end

-- (for a model that isn't the user's own, but used as if it were: see LightModels)
OwnModels.layout = layout

-- What of a model tells whether it changed since it was laid out.
local function printOf(inst: any): { any }
	local list: { any } = {
		inst:GetPivot(), inst:GetAttribute(TURNED) or 0, inst:GetAttribute(PIVOT) == true, #inst:GetDescendants(),
		if inst:IsA("BasePart") then inst.Size else false,
	}
	local n = #list + 1
	for _, d in inst:GetDescendants() do
		list[n] = d
		n += 1
		if d:IsA("BasePart") then
			list[n], list[n + 1], list[n + 2] = d.CFrame, d.Size, d.Color
			list[n + 3], list[n + 4], list[n + 5] = d.Material, d.Transparency, d.Name
			list[n + 6], list[n + 7], list[n + 8] = d.MaterialVariant, d.Reflectance, d.CanCollide
			n += 9
		elseif d:IsA("TextLabel") then
			list[n] = d.Text
			n += 1
		end
		list[n], list[n + 1] = d:GetAttribute("RoadMode") or false, d:GetAttribute("RoadSpacing") or false
		n += 2
	end
	return list
end
local function same(a: { any }, b: { any }): boolean
	for i = 1, math.max(#a, #b) do
		if a[i] ~= b[i] then
			return false
		end
	end
	return true
end

-- (inst laid out: see kept)
local function look(inst: any): any
	local entry = kept[inst]
	if entry and entry.round == round then
		return entry
	end
	local now = printOf(inst)
	if entry and same(entry.print, now) then
		entry.round = round
		return entry
	end
	local ok, own = pcall(layout, inst)
	turns += 1
	entry = { own = if ok then own else false, why = if ok then nil else tostring(own), print = now, round = round, turn = turns }
	kept[inst] = entry
	return entry
end

-- The model of your own settings `set` have for `kind`, laid out (see layout); nil: the built-in one (the one asked for may be
-- missing, or have nothing in it to build: that's noted).
function OwnModels.of(kind: string, set: any): any
	local info = KINDS[kind]
	local name = set[info.key]
	if type(name) ~= "string" or name == "" then
		return nil
	end
	local inst = OwnModels.get(kind, name)
	if not inst then
		OwnModels.note(string.format("%s model '%s' isn't in this place (ServerStorage > %s > %s): %s.", info.label, name, FOLDER, info.folder,
			if info.none then "there's none" else "the built-in one was used"))
		return nil
	end
	local entry = look(inst)
	if not entry.own then
		OwnModels.note(string.format("%s model %s.", info.label, tostring(entry.why)))
	end
	return entry.own or nil
end

-- Settings `set`'s models of your own as text, another each time one is changed: for what's kept by how it was built.
function OwnModels.stamp(set: any): string
	local out = {}
	for _, info in Config.RAIL.MODELS do
		local name = set[info.key]
		if type(name) == "string" and name ~= "" then
			local inst = OwnModels.get(info.kind, name)
			table.insert(out, info.key .. (if inst then look(inst).turn else "-"))
		end
	end
	return table.concat(out, ",")
end

--------------------------------------------------------------------------------
-- Putting one in the place
--------------------------------------------------------------------------------

-- Own's model as its mirror image would have it (by F's x = 0): built mirrored (see Mirror), it comes out as it was made.
local function flipped(own: any): any
	if not own.flipped then
		own.flipped = own.model:Clone()
		Mirror.tree(own.flipped, own.F)
	end
	return own.flipped
end

-- What a model's texts ask for, put into them: values: { name (a stop's), number (a signal's) }: {name} in a TextLabel's text
-- ({NAME}: in capitals), or all of one named StopName; {number}.
local function fill(model: any, values: { [string]: string })
	for _, d in model:GetDescendants() do
		if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
			if values.name and d.Name == "StopName" then
				d.Text = values.name
			elseif string.find(d.Text, "{", 1, true) then
				local text = d.Text
				for key, value in values do
					local plain, caps = string.gsub(value, "%%", "%%%%"), string.gsub(string.upper(value), "%%", "%%%%")
					text = string.gsub(string.gsub(text, "{" .. key .. "}", plain), "{" .. string.upper(key) .. "}", caps)
				end
				d.Text = text
			end
		end
	end
end
OwnModels.fill = fill

-- Which of part p's own axes stands upright, where it can be made longer along that without changing shape (1, 2 or 3; nil: it
-- can't); meshes and unions too, if asked for.
local function uprightAxis(p: any, meshes: boolean?): number?
	local block = p.ClassName == "Part" and p.Shape == Enum.PartType.Block
	local round = p.ClassName == "Part" and p.Shape == Enum.PartType.Cylinder
	if not (block or round or (meshes and (p:IsA("MeshPart") or p:IsA("PartOperation")))) then
		return nil
	end
	for i, v in { p.CFrame.XVector, p.CFrame.YVector, p.CFrame.ZVector } do
		if math.abs(v.Y) > 0.9999 then
			return if round and i ~= 1 then nil else i
		end
	end
	return nil
end
-- (part p `more` studs longer along that axis: down from where it is, or up)
local function lengthen(p: any, axis: number, more: number, up: boolean)
	local s = p.Size
	local cf = p.CFrame
	p.Size = Vector3.new(s.X + (if axis == 1 then more else 0), s.Y + (if axis == 2 then more else 0), s.Z + (if axis == 3 then more else 0))
	p.CFrame = cf + Vector3.new(0, if up then more / 2 else -more / 2, 0)
end

-- Repeat r of a template (see TemplateAnalysis), its lowest at `low` or higher: a copy whose feet (what of it reaches within a foot
-- of that) go `more` studs further down.
function OwnModels.footed(r: any, low: number, more: number): any
	local out = table.clone(r)
	local base = r.base:Clone()
	local at = CFrame.new(r.x, r.y, 0) * r.rot * r.base:GetPivot():Inverse()
	if r.isModel then
		-- (its pivot stays, whatever part of it that's on)
		local pivot = base:GetPivot()
		base.PrimaryPart = nil
		base.WorldPivot = pivot
	end
	for _, p in if r.isModel then partsOf(base) else { base } do
		local axis = if bounds(at * p.CFrame, p.Size).Y <= low + FOOT then uprightAxis(p) else nil
		if axis then
			lengthen(p, axis, more, false)
			if not r.isModel then
				out.size, out.y = p.Size, r.y - more / 2
			end
		end
	end
	out.base = base
	return out
end

-- Own's copy, its parts by own.boxes from `foot` up, made `tall` studs high where it's lower than that: what stands through its
-- middle that much longer, what's over that up with it.
local function raise(own: any, parts: { any }, tall: number)
	local more = tall - own.hi.Y
	if more < 0.005 then
		return
	end
	local mid = own.hi.Y / 2
	local stretched = false
	for i, p in parts do
		local box = own.boxes[i]
		local axis = if box.lo.Y < mid and box.hi.Y > mid then uprightAxis(p, true) else nil
		if axis then
			lengthen(p, axis, more, true)
			stretched = true
		elseif box.lo.Y >= mid then
			p.CFrame += Vector3.new(0, more, 0)
		end
	end
	if not stretched then
		-- (nothing in it that can be: all of it up, on longer feet)
		for i, p in parts do
			if own.boxes[i].lo.Y < mid then
				p.CFrame += Vector3.new(0, more, 0)
			end
			local axis = if own.boxes[i].foot then uprightAxis(p) else nil
			if axis then
				lengthen(p, axis, more, false)
			end
		end
	end
end

-- One of own into parent, standing in `frame` (at the spot, y up, its front to -z); o (optional): { tall (how high it has to
-- reach over there: see raise), ground(q) (how high what's under plan point q lies: its feet reach down to it), mirrored (true:
-- built mirrored, it comes out so) }. Returns it, and its part count.
function OwnModels.stand(parent: any, own: any, frame: any, o: any?): (any, number)
	local how = o or {}
	local src = if Mirror.active and not how.mirrored then flipped(own) else own.model
	local copy = src:Clone()
	copy.Name = own.name
	-- (built as it is, whatever the rest is made of: see Materials.classes)
	copy:SetAttribute(OwnModels.ATTR, true)
	copy:PivotTo(frame * own.F:Inverse() * src:GetPivot())
	if how.tall or how.ground then
		local parts = partsOf(copy)
		if how.tall then
			raise(own, parts, how.tall)
		end
		for i, p in if how.ground then parts else {} do
			local axis = if own.boxes[i].foot then uprightAxis(p) else nil
			if axis then
				local lo = bounds(p.CFrame, p.Size)
				local y = how.ground(p.Position)
				if y and lo.Y - y > 0.02 then
					lengthen(p, axis, lo.Y - y + 0.1, false)
				end
			end
		end
	end
	copy.Parent = parent
	return copy, own.count
end

-- (what puts own's spot at the middle of its front, on the ground: standing in frame * that, it reaches back from there)
function OwnModels.byFront(own: any): any
	return if own.pivoted then CFrame.identity else CFrame.new(-(own.lo.X + own.hi.X) / 2, 0, -own.lo.Z)
end

-- Own as a template swept along a line (see TemplateAnalysis.analyzeTemplate; pieces one after another in it are one strip): x out to the right of the way
-- its front faces, y over its foot, z along. mirrored: as its mirror image would have it (see flipped).
function OwnModels.sweep(own: any, mirrored: boolean?): any
	local key = if mirrored then "sweptFlipped" else "swept"
	if not own[key] then
		local copy: any = (if mirrored then flipped(own) else own.model):Clone()
		copy.PrimaryPart = nil
		copy.WorldPivot = own.F
		own[key] = TemplateAnalysis.analyzeTemplate(copy, "Z", { rows = true })
	end
	return own[key]
end

-- A copy of strip s of such a template, x further out and y further up; so is each of its pieces, if it's several one after another.
function OwnModels.moved(s: any, x: number, y: number): any
	local c = table.clone(s)
	c.x, c.lo, c.hi, c.y, c.top = s.x + x, s.lo + x, s.hi + x, s.y + y, s.top + y
	if s.row then
		c.row = {}
		for i, p in s.row do
			c.row[i] = OwnModels.moved(p, x, y)
		end
	end
	return c
end

--------------------------------------------------------------------------------
-- Taking models in
--------------------------------------------------------------------------------

-- Takes what's among `objects` (a selection: a Model, parts, folders: several as one Model) as a model for `kind`, in an undo
-- step: a copy, under its own name (in place of one that has it already). Returns its name, and whether it took another's place.
function OwnModels.add(kind: string, objects: { any }): (string, boolean)
	local info = KINDS[kind]
	local folder = shelf(kind)
	local list = {}
	for _, o in objects do
		if folder and o.Parent == folder and usable(o) then
			-- (one of those there already)
			return o.Name, false
		end
		if (usable(o) and not o:IsA("Terrain") and o ~= workspace) or o:IsA("Folder") then
			-- (a road, a track or a line, as built: no piece of one)
			if o:GetAttribute("RoadBuilderData") or o:GetAttribute("RoadBuilderAddOn") then
				error(string.format("'%s' is something Road Builder built, not a model for %s: Insert Example Model gives you one to change.", o.Name,
					string.lower(info.label)), 0)
			end
			table.insert(list, o)
		end
	end
	if #list == 0 then
		error(string.format("Select the model (or part) to use as %s first.", string.lower(info.label)), 0)
	end
	-- (each once: not again as part of another that's selected)
	for i = #list, 1, -1 do
		for _, o in list do
			if o ~= list[i] and list[i]:IsDescendantOf(o) then
				table.remove(list, i)
				break
			end
		end
	end
	local name = string.match(list[1].Name, "^%s*(.-)%s*$") or ""
	if #list > 1 or PLAIN[name] or name == "Built-In" or name == "None" then
		-- (a name of its own, for one without)
		local n = 1
		while OwnModels.get(kind, info.label .. " " .. n) do
			n += 1
		end
		name = info.label .. " " .. n
	end
	local model: any
	if #list == 1 and list[1]:IsA("Model") then
		model = list[1]:Clone()
	else
		model = Instance.new("Model")
		local first = list[1]
		for _, o in list do
			local c = o:Clone()
			if c then
				c.Parent = model
			end
		end
		model.WorldPivot = if first:IsA("Folder") then CFrame.new((model:GetBoundingBox()).Position) else first:GetPivot()
	end
	if not model then
		error(string.format("'%s' can't be copied: it has Archivable turned off.", list[1].Name), 0)
	end
	model.Name = name
	strip(model)
	-- (whatever's wrong with it, said now)
	local ok, why = pcall(layout, model)
	if not ok then
		error(tostring(why) .. ".", 0)
	end
	local before = OwnModels.get(kind, name)
	record("Add " .. info.label .. " Model", function()
		if before then
			before.Parent = nil
		end
		model.Parent = shelf(kind, true)
	end)
	return name, before ~= nil
end

-- Turns `kind`'s model `name` a quarter round where it's built, in an undo step. Returns how far it's turned now, in degrees.
function OwnModels.turn(kind: string, name: string): number
	local inst = OwnModels.get(kind, name)
	if not inst then
		error("There's no such model any more.", 0)
	end
	local now = ((tonumber(inst:GetAttribute(TURNED)) or 0) + 90) % 360
	record("Turn " .. KINDS[kind].label .. " Model", function()
		inst:SetAttribute(TURNED, if now ~= 0 then now else nil)
	end)
	return now
end

-- Takes `kind`'s model `name` out of the place, in an undo step.
function OwnModels.remove(kind: string, name: string)
	local inst = OwnModels.get(kind, name)
	if inst then
		record("Remove " .. KINDS[kind].label .. " Model", function()
			inst.Parent = nil
		end)
	end
end

return OwnModels
