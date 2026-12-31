--[[
	TemplateAnalysis: Analyzing a template Model into what is swept along a road (analyzeTemplate), whichever way it was made: what runs through it may be
	in Models in it, askew to its pivot, in several pieces one after another, or shorter than something else that sticks out. Taken as it stands, all
	that would only repeat, each copy straight and stiff, with gaps between them round a bend.
]]

-- How much of a template's length pieces in a row have to fill to be what runs through it; how much of all of it that has to be; how thin something in a
-- Model has to be, across or upward, to be taken for that where it doesn't start and end right where that does (studs, or a tenth of its length); how far
-- apart two pieces that are one may lie (studs: a groove between two boards is wider); and how far two may that a road goes on from one to the other over.
local FILLS, MOST, SLIM, APART, JOINT = 0.9, 0.4, 1.5, 0.02, 0.3
-- How long something that lies on a road may be to go round a bend stiff, as a dash does (studs).
local BENDS = 20
-- How far from each other two things in a Model are at least that are no one thing (studs).
local LOOSE = 2

-- Axis-aligned min/max corners of a box whose CFrame is given in template space.
local function bounds(rel, size)
	local h = size / 2
	local X, Y, Z = rel.XVector, rel.YVector, rel.ZVector
	local ext = Vector3.new(
		math.abs(X.X) * h.X + math.abs(Y.X) * h.Y + math.abs(Z.X) * h.Z,
		math.abs(X.Y) * h.X + math.abs(Y.Y) * h.Y + math.abs(Z.Y) * h.Z,
		math.abs(X.Z) * h.X + math.abs(Y.Z) * h.Y + math.abs(Z.Z) * h.Z
	)
	return rel.Position - ext, rel.Position + ext
end

local function mergeKey(p)
	return table.concat({
		p.Material.Name, p.MaterialVariant, p.Color:ToHex(), p.Transparency, p.Reflectance,
		tostring(p.CanCollide), tostring(p.CanQuery), tostring(p.CanTouch), tostring(p.CastShadow),
		p.CollisionGroup, tostring(p:GetAttribute("RoadMode")), tostring(p:GetAttribute("RoadSpacing")),
	}, "|")
end

-- Two boxes form one box when they match on two axes and touch or overlap on the third.
local PLANES = { { "X", "Y" }, { "Y", "Z" }, { "X", "Z" } }
local function mergeable(a, b)
	local same = 0
	for _, k in { "X", "Y", "Z" } do
		if math.abs(a.lo[k] - b.lo[k]) < 0.01 and math.abs(a.hi[k] - b.hi[k]) < 0.01 then
			same += 1
		elseif a.lo[k] > b.hi[k] + 0.01 or b.lo[k] > a.hi[k] + 0.01 then
			return false
		end
	end
	return same >= 2
end

-- Which of its own axes a part lies along the template with (rel: its CFrame there); nil: with none.
local function axisOf(rel: any): number?
	for idx, v in { rel.XVector, rel.YVector, rel.ZVector } do
		if math.abs(v.Z) > 0.9999 then
			return idx
		end
	end
	return nil
end
-- Whether it can be made longer along that (one that shows a mesh file can't: that stays as big as it is, whatever its part's size).
local function resizes(p: any, axis: number?): boolean
	if axis == nil or p:IsA("TrussPart") or (p:IsA("Part") and (p.Shape == Enum.PartType.Ball or (p.Shape == Enum.PartType.Cylinder and axis ~= 1))) then
		return false
	end
	local mesh = p:FindFirstChildWhichIsA("FileMesh")
	return mesh == nil or (mesh:IsA("SpecialMesh") and mesh.MeshType ~= Enum.MeshType.FileMesh)
end
local function lengthened(size: any, axis: number, long: number): any
	return Vector3.new(if axis == 1 then long else size.X, if axis == 2 then long else size.Y, if axis == 3 then long else size.Z)
end

-- rel (a part's CFrame in the template), turned to lie right along it where it does but for a degree or two, as parts set by hand may.
local function straightened(rel: any): any
	for _, v in { rel.XVector, rel.YVector, rel.ZVector } do
		if math.abs(v.Z) > 0.9986 then
			local off = v:Cross(if v.Z > 0 then Vector3.zAxis else -Vector3.zAxis)
			return if math.abs(v.Z) > 0.9999 or off.Magnitude < 1e-6 then rel
				else CFrame.new(rel.Position) * CFrame.fromAxisAngle(off.Unit, math.asin(math.min(off.Magnitude, 1))) * rel.Rotation
		end
	end
	return rel
end

local function holdsParts(one: any): boolean
	return one:FindFirstChildWhichIsA("BasePart", true) ~= nil
end
-- What in a part stands in one place of it, as a lamp's light does: were it stretched along a road with that, there'd be one of it to a whole stretch.
local PLACED = { "Light", "Attachment", "Beam", "Trail", "ParticleEmitter", "Fire", "Smoke", "Sparkles", "Sound", "SurfaceGui", "BillboardGui", "ProximityPrompt" }
local function placed(d: any): boolean
	for _, class in PLACED do
		if d:IsA(class) then
			return true
		end
	end
	return false
end
local function modeOf(c: any): string?
	local mode = c:GetAttribute("RoadMode")
	return if mode == "Stretch" or mode == "Tile" or mode == "Repeat" then mode else nil
end

-- Part c of a template, and Model c in it as one, as frame inv is the inverse of sees it. crooked: a part that's off by a degree or two is straightened.
local function partUnit(c: any, inv: any, crooked: boolean?): any
	local rel = if crooked then straightened(inv * c.CFrame) else inv * c.CFrame
	local lo, hi = bounds(rel, c.Size)
	local unit: any = { proto = c, rel = rel, size = c.Size, lo = lo, hi = hi, mode = modeOf(c) }
	local X, Y = rel.XVector, rel.YVector
	if
		c.ClassName == "Part"
		and c.Shape == Enum.PartType.Block
		and #c:GetChildren() == 0
		and math.max(math.abs(X.X), math.abs(X.Y), math.abs(X.Z)) > 0.9999
		and math.max(math.abs(Y.X), math.abs(Y.Y), math.abs(Y.Z)) > 0.9999
	then
		unit.key = mergeKey(c)
	end
	return unit
end
local function modelUnit(c: any, inv: any): any
	local cf, size = c:GetBoundingBox()
	local lo, hi = bounds(inv * cf, size)
	local rel = inv * c:GetPivot()
	-- (one left behind where it was made says nothing of where along the road it stands: its middle does)
	local far = rel.Position.Z < lo.Z - LOOSE or rel.Position.Z > hi.Z + LOOSE
	rel = if far then CFrame.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2) else rel
	return { proto = c, rel = rel, lo = lo, hi = hi, mode = modeOf(c), isModel = true, pivot = if far then inv:Inverse() * rel else nil }
end

-- Whether d is a script, or has one in it.
local function holdsScript(d: any): boolean
	return d:IsA("LuaSourceContainer") or d:FindFirstChildWhichIsA("LuaSourceContainer", true) ~= nil
end
-- What script s says, but for its comments; nil: it can't be read.
local function sourceOf(s: any): string?
	local ok, text = pcall(function(): any
		return s.Source
	end)
	if not ok or type(text) ~= "string" then
		return nil
	end
	text = string.gsub(text, "%-%-%[%[.-%]%]", "")
	text = string.gsub(text, "%-%-[^\n]*", "")
	return text
end
-- Whether script s, in `home` (a part, or a Model), looks for something outside that: goes further up (script.Parent.Parent, or from a name it gave to one
-- of those), or asks for what it's in by name. (One that can't be read may.)
local function looksOut(s: any, home: any): boolean
	local text = sourceOf(s)
	if not text or string.find(text, "FindFirstAncestor", 1, true) then
		return true
	end
	local far, at = 0, s
	while at and at ~= home do
		far += 1
		at = at.Parent
	end
	-- (how far up from it what has a name is; nil: that's something else)
	local ups: { [string]: number } = { script = 0 }
	local function up(name: string, chain: string): (number?, boolean)
		local n, all = ups[name], true
		for step in string.gmatch(chain, "[%w_]+") do
			if step ~= "Parent" then
				all = false
				break
			end
			n = if n then n + 1 else nil
		end
		return n, all
	end
	text = string.gsub(text, "(local%s+[%a_][%w_]*)%s*:[^=\n]*=", "%1 =")
	for name, from, chain, after in string.gmatch(text, "([%a_][%w_]*)[ \t]*=[ \t]*([%a_][%w_]*)([%.%w_]*)[ \t]*([^%s]?[^%s]?)") do
		local n, all = up(from, chain)
		if n and all and (after == "::" or not string.find(after, "^[:%[]")) and name ~= "script" then
			ups[name] = n
		end
	end
	for name, chain in string.gmatch(text, "([%a_][%w_]*)(%.[%.%w_]*)") do
		local n = up(name, chain)
		if n and n > far then
			return true
		end
	end
	return false
end
-- Whether Model m has a tag or an attribute (but the plugin's own): by those a script elsewhere knows it, and what's in it.
local function marked(m: any): boolean
	for k in m:GetAttributes() do
		if string.sub(k, 1, 4) ~= "Road" then
			return true
		end
	end
	for _, tag in m:GetTags() do
		if string.sub(tag, 1, 4) ~= "Road" then
			return true
		end
	end
	return false
end

-- Model `top` of a template as units (see unitsOf), what runs through it (takes: those parts) taken out of it: each of them by itself; what only lies on the
-- ground, a dash say, or says by an attribute how it goes on, too; and the rest as the things it's made up of, a lamp, a bench: what touches or holds on to
-- each other is one, and all of it is where a script or a value is with it (or one in a part or a Model of it looks for the rest: see looksOut; or it has a tag:
-- see marked). What stands in one place of a part taken out (see PLACED) stays there, in a part that can't be seen, and with a script all of those do, for it to
-- find them. opens: the Models that are taken apart so, those in it too ("loose": see severalOf); ground: how high the road lies (nil: there's none).
local function leftOf(top: any, inv: any, opens: { [any]: any }, takes: { [any]: boolean }, ground: number?): { any }
	local copy = top:Clone()
	if not copy then
		error("'" .. top:GetFullName() .. "' has Archivable turned off.", 0)
	end
	-- (each thing in it, and what it is in the copy)
	local twin: { [any]: any } = {}
	local function match(a: any, b: any)
		twin[a] = b
		local list, k = b:GetChildren(), 0
		for _, c in a:GetChildren() do
			if c.Archivable then
				k += 1
				if list[k] then
					match(c, list[k])
				end
			end
		end
	end
	match(top, copy)

	local units, things, taken, out = {}, {}, {}, {}
	local thingOf: { [any]: any }, unitOf: { [any]: any } = {}, {}
	local flat, flatOf: { [any]: any } = {}, {}
	local whole, scripted = false, false
	local function thing(c: any, lo: any, hi: any, loose: any?): any
		local t: any = { one = c, lo = lo, hi = hi, loose = loose, z0 = lo.Z, z1 = hi.Z }
		thingOf[c] = t
		table.insert(things, t)
		return t
	end
	local function lies(c: any): boolean
		if not ground then
			return false
		end
		local lo, hi = bounds(inv * c.CFrame, c.Size)
		local high, least = hi.Y - lo.Y, math.min(hi.X - lo.X, hi.Z - lo.Z)
		return (high <= 0.35 and lo.Y >= ground - 0.3 and hi.Y <= ground + 0.4) or (least >= 3 and high <= least / 3 and hi.Y <= ground + 1)
	end
	-- (loose: the Model of several things it's in, the outermost)
	local function from(container: any, loose: any?)
		for _, c in container:GetChildren() do
			local told = c:GetAttribute("RoadMode") ~= nil or c:GetAttribute("RoadSpacing") ~= nil
			if not twin[c] then
				continue
			elseif c:GetAttribute("RoadMode") == "Ignore" then
				table.insert(out, twin[c])
			elseif c:IsA("BasePart") then
				if takes[c] or told or (not loose and lies(c)) then
					local u = partUnit(c, inv, true)
					if takes[c] then
						table.insert(units, u)
						unitOf[c] = u
						table.insert(taken, c)
					else
						u.left, u.told, flatOf[c] = true, told, u
						table.insert(flat, c)
					end
					if holdsParts(c) then
						from(c, loose)
					end
				else
					local lo, hi = bounds(inv * c.CFrame, c.Size)
					for _, d in if holdsParts(c) then c:GetDescendants() else {} do
						if d:IsA("BasePart") then
							local a, b = bounds(inv * d.CFrame, d.Size)
							lo, hi = lo:Min(a), hi:Max(b)
						end
					end
					thing(c, lo, hi, loose)
				end
			elseif c:IsA("Model") and not opens[c] then
				if holdsParts(c) then
					local u = modelUnit(c, inv)
					if told then
						flatOf[c] = u
						table.insert(flat, c)
					else
						thing(c, u.lo, u.hi, loose).unit = u
					end
				end
			elseif c:IsA("Model") or holdsParts(c) then
				from(c, loose or (if opens[c] == "loose" then c else nil))
			elseif not (container:IsA("BasePart") or c:IsA("JointInstance") or c:IsA("WeldConstraint") or c:IsA("Camera") or c:IsA("PackageLink")) then
				whole, scripted = true, scripted or holdsScript(c)
			end
		end
	end
	from(top, if opens[top] == "loose" then top else nil)
	for m in opens do
		if (m == top or m:IsDescendantOf(top)) and marked(m) then
			whole, scripted = true, true
		end
	end
	local says: { any } = {}
	for _, s in top:GetDescendants() do
		if s:IsA("LuaSourceContainer") and twin[s] then
			local home = s.Parent
			while home ~= top and not thingOf[home] and not unitOf[home] and not flatOf[home] do
				home = home.Parent
			end
			if home ~= top and looksOut(s, home) then
				whole, scripted = true, true
				local u = unitOf[home] or flatOf[home]
				if u then
					u.asks = true
				end
			end
			table.insert(says, sourceOf(s) or false)
		end
	end
	-- (what lies there stays with a script that has its name, that's the one it works, or that's in it)
	for _, c in flat do
		local u = flatOf[c]
		local stay = u.asks == true
		for _, text in if scripted and not u.isModel and not u.told then says else {} do
			stay = stay or not text or string.find(text, c.Name, 1, true) ~= nil
		end
		if stay then
			thing(c, u.lo, u.hi)
		else
			table.insert(units, u)
			table.insert(out, twin[c])
		end
	end

	-- (a part taken out that has to stay all the same, for what's in it, or holds on to it)
	local function stays(p: any): any
		local t = thingOf[p]
		if not t then
			local u, c = unitOf[p], twin[p]
			t = thing(p, u.lo, u.hi)
			t.unseen, u.bare = true, true
			c.Transparency, c.CanCollide, c.CanQuery, c.CanTouch, c.CastShadow = 1, false, false, false, false
			for _, d in c:GetChildren() do
				if not placed(d) and not holdsParts(d) and not d:IsA("BasePart") and not (u.asks and holdsScript(d)) then
					d:Destroy()
				end
			end
		end
		return t
	end
	for _, p in taken do
		local has = scripted
		for _, d in p:GetChildren() do
			has = has or placed(d)
		end
		if has then
			stays(p)
		end
	end
	local function rootOf(t: any): any
		while t.with do
			t = t.with
		end
		return t
	end
	local function join(a: any, b: any)
		a, b = rootOf(a), rootOf(b)
		if a ~= b then
			b.with, a.z0, a.z1 = a, math.min(a.z0, b.z0), math.max(a.z1, b.z1)
		end
	end
	for _, d in top:GetDescendants() :: { any } do
		local ends: any = if d:IsA("Beam") or d:IsA("Trail") or d:IsA("Constraint") then { d, d.Attachment0 or false, d.Attachment1 or false }
			elseif d:IsA("SurfaceGui") or d:IsA("BillboardGui") or d:IsA("Highlight") then { d, d.Adornee or false }
			elseif d:IsA("ObjectValue") then { d, d.Value or false }
			else nil
		if ends then
			local last: any = nil
			for _, at in ends do
				while at and at ~= top and not thingOf[at] and not unitOf[at] do
					at = at.Parent
				end
				local t = if not at or at == top then nil elseif thingOf[at] then thingOf[at] elseif twin[at] and unitOf[at] then stays(at) else nil
				if t and last then
					join(last, t)
				end
				last = t or last
			end
		end
	end
	if whole then
		if #things == 0 and #taken > 0 then
			stays(taken[1])
		end
		local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, t in things do
			lo, hi = lo:Min(t.lo), hi:Max(t.hi)
		end
		for _, p in taken do
			if not thingOf[p] then
				table.insert(out, twin[p])
			end
		end
		local pivot = copy:GetPivot()
		-- (what's in one that goes stays)
		local goes: { [any]: boolean } = {}
		for _, c in out do
			goes[c] = true
		end
		for _, t in things do
			local at, to = twin[t.one].Parent, nil
			while at and at ~= copy do
				to = if goes[at] then at.Parent else to
				at = at.Parent
			end
			if to then
				twin[t.one].Parent = to
			end
		end
		for _, c in out do
			if copy.PrimaryPart and (copy.PrimaryPart == c or copy.PrimaryPart:IsDescendantOf(c)) then
				copy.PrimaryPart = nil
			end
			c:Destroy()
		end
		if not copy.PrimaryPart then
			copy.WorldPivot = pivot
		end
		if #things > 0 then
			table.insert(units, { proto = copy, rel = inv * pivot, lo = lo, hi = hi, isModel = true })
		end
		return units
	end
	table.sort(things, function(a: any, b: any): boolean
		return a.lo.Z < b.lo.Z
	end)
	-- (what's near each other is one, too, a tree and its leaves: in a Model of several things by themselves all but those of a kind one after another, posts or
	-- dashes; else what's beside each other, up to BENDS long. A crosswalk's stripes may lie further apart)
	local function goes(a: any, b: any): boolean
		if a.loose and a.loose == b.loose then
			return b.lo.Z < a.hi.Z - 0.05 or ((a.hi - a.lo) - (b.hi - b.lo)).Magnitude > 0.1
		end
		local p, q = rootOf(a), rootOf(b)
		return b.lo.Z < a.hi.Z - 0.05 and math.max(p.z1, q.z1) - math.min(p.z0, q.z0) <= math.max(BENDS, p.z1 - p.z0, q.z1 - q.z0)
	end
	for i, a in things do
		for k = i + 1, if a.unseen then 0 else #things do
			local b = things[k]
			local stripes = a.hi.Y - a.lo.Y <= 0.35 and b.hi.Y - b.lo.Y <= 0.35 and math.abs(a.lo.Z - b.lo.Z) < 0.05 and math.abs(a.hi.Z - b.hi.Z) < 0.05
			local near = if stripes then 2 * LOOSE else LOOSE
			if b.lo.Z > a.hi.Z + LOOSE then
				break
			elseif not b.unseen and b.lo.X <= a.hi.X + near and a.lo.X <= b.hi.X + near then
				if b.lo.Z <= a.hi.Z + 0.05 and b.lo.X <= a.hi.X + 0.05 and a.lo.X <= b.hi.X + 0.05 and b.lo.Y <= a.hi.Y + 0.05 and a.lo.Y <= b.hi.Y + 0.05 then
					join(a, b)
				elseif goes(a, b) then
					join(a, b)
				end
			end
		end
	end
	local groups, order = {}, {}
	for _, t in things do
		local root = rootOf(t)
		if not groups[root] then
			groups[root] = {}
			table.insert(order, root)
		end
		table.insert(groups[root], t)
	end
	for _, root in order do
		local group = groups[root]
		local one = group[1].one
		if #group == 1 and group[1].unit then
			table.insert(units, group[1].unit)
		elseif #group == 1 and not group[1].unseen and not holdsParts(one) then
			local u = partUnit(one, inv, true)
			u.left = true
			table.insert(units, u)
		else
			local m: any = Instance.new("Model")
			m.Name = top.Name
			local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
			for _, t in group do
				twin[t.one].Parent = m
				lo, hi = lo:Min(t.lo), hi:Max(t.hi)
			end
			-- (what holds a part in it to one that isn't goes; a person's stay)
			for _, d in m:GetDescendants() :: { any } do
				if (d:IsA("JointInstance") or d:IsA("WeldConstraint"))
					and not (d.Part0 and d.Part0:IsDescendantOf(m) and d.Part1 and d.Part1:IsDescendantOf(m)) then
					d:Destroy()
				end
			end
			local at = CFrame.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
			m.WorldPivot = inv:Inverse() * at
			table.insert(units, { proto = m, rel = at, lo = lo, hi = hi, isModel = true })
		end
	end
	return units
end

-- Which Models of a template, and in those, are several things that stand apart along the way, all its lamps in one say: { [Model] = "loose" } (see leftOf). As
-- one they'd stand in a straight row, beside the road where that bends. units: what it's made of (see unitsOf); inv, ground: as there.
local function severalOf(units: { any }, inv: any, ground: number?): { [any]: any }
	local out: { [any]: any } = {}
	local function look(m: any)
		local n = 0
		local function from(container: any)
			for _, c in container:GetChildren() do
				if c:IsA("BasePart") then
					n += 1
				elseif holdsParts(c) then
					if c:IsA("Model") then
						look(c)
						n += if out[c] then 2 else 1
					else
						from(c)
					end
				end
			end
		end
		from(m)
		local u = if n > 1 then modelUnit(m, inv) else nil
		if u and not u.mode and m:GetAttribute("RoadSpacing") == nil and m:GetAttribute("RoadMode") == nil and u.hi.Z - u.lo.Z > 4 * LOOSE then
			out[m] = "loose"
			out[m] = if #leftOf(m, inv, out, {}, ground) > 1 then "loose" else nil
		end
	end
	for _, u in units do
		if u.isModel and u.hi.Z - u.lo.Z > 4 * LOOSE then
			look(u.proto)
		end
	end
	return out
end

-- What a template is made of, as frame inv is the inverse of sees it: each part, and each Model in it as one, but for those in `opens`: what runs through them
-- (takes) apart from the rest (see leftOf; ground: as there); without takes, all their parts by themselves. (With opens, what's a little crooked is
-- straightened, too.)
local function unitsOf(model: any, inv: any, opens: { [any]: any }?, takes: { [any]: boolean }?, ground: number?): { any }
	local units = {}
	local function collect(container)
		for _, c in container:GetChildren() do
			if c:GetAttribute("RoadMode") == "Ignore" then
				continue
			elseif c:IsA("BasePart") then
				table.insert(units, partUnit(c, inv, opens ~= nil))
				-- (parts in it, not in a Model of their own)
				if holdsParts(c) then
					collect(c)
				end
			elseif c:IsA("Model") and not (opens and opens[c]) then
				if holdsParts(c) then
					table.insert(units, modelUnit(c, inv))
				end
			elseif c:IsA("Model") and opens and takes then
				local list = leftOf(c, inv, opens, takes, ground)
				table.move(list, 1, #list, #units + 1, units)
			elseif holdsParts(c) then
				collect(c)
			end
		end
	end
	collect(model)
	if #units == 0 then
		error("Template '" .. model.Name .. "' contains no parts.", 0)
	end
	return units
end

-- Fuse identical axis-aligned blocks that touch, so templates built from many pieces still emit few parts.
-- Only same-key blocks can fuse; each survivor rescans its bucket until it stops growing. Returns those left, and how many went into others.
local function fused(units: { any }): ({ any }, number)
	local buckets, merged = {}, 0
	for _, u in units do
		if u.key then
			buckets[u.key] = buckets[u.key] or {}
			table.insert(buckets[u.key], u)
		end
	end
	for _, list in buckets do
		-- (a template may have thousands: each is only held against those that match it on two axes, by where they start and end there)
		local cells: { [string]: { number } } = {}
		local function cell(v: number): number
			return math.floor(v / 0.05)
		end
		local function file(i: number)
			local u = list[i]
			for n, axes in PLANES do
				local p, q = axes[1], axes[2]
				local key = table.concat({ n, cell(u.lo[p]), cell(u.hi[p]), cell(u.lo[q]), cell(u.hi[q]) }, "|")
				cells[key] = cells[key] or {}
				table.insert(cells[key], i)
			end
		end
		-- (the first after `from` that goes with a; nil: none does)
		local function nextOf(a: any, from: number): number?
			local best: number? = nil
			for n, axes in PLANES do
				local p, q = axes[1], axes[2]
				local seen = {}
				-- (a hair's difference may put it in the next one)
				for _, k in { -0.01, 0.01 } do
					for _, l in { -0.01, 0.01 } do
						for _, m in { -0.01, 0.01 } do
							for _, o in { -0.01, 0.01 } do
								local key = table.concat({ n, cell(a.lo[p] + k), cell(a.hi[p] + l), cell(a.lo[q] + m), cell(a.hi[q] + o) }, "|")
								for _, i in if seen[key] then {} else cells[key] or {} do
									local b = list[i]
									if i > from and (best == nil or i < best) and b ~= a and not b.gone and mergeable(a, b) then
										best = i
									end
								end
								seen[key] = true
							end
						end
					end
				end
			end
			return best
		end
		for i = 1, if #list > 1 then #list else 0 do
			file(i)
		end
		for i, a in if #list > 1 then list else {} do
			local grew, any = not a.gone, false
			while grew do
				grew = false
				local at = nextOf(a, 0)
				while at do
					local b = list[at]
					a.lo, a.hi = a.lo:Min(b.lo), a.hi:Max(b.hi)
					b.gone = a
					merged += 1
					grew, any = true, true
					at = nextOf(a, at)
				end
			end
			if any then
				file(i)
			end
		end
	end
	local kept = {}
	for _, u in units do
		if not u.gone then
			table.insert(kept, u)
		end
	end
	for _, u in kept do
		if u.key then
			u.size = u.hi - u.lo
			u.rel = CFrame.new((u.lo + u.hi) / 2)
		end
	end
	return kept, merged
end

-- (how much shorter than `long` something may be that's taken to be as long)
local function slack(long: number): number
	return math.max(0.05, long * 0.02)
end
-- (thin, across or upward: a rail, a wall or a sheet, not a tree's crown)
local function slim(u: any, long: number): boolean
	return math.min(u.hi.X - u.lo.X, u.hi.Y - u.lo.Y) <= math.max(SLIM, long / 10)
end
local function extent(units: { any }): (number, number)
	local zMin, zMax = math.huge, -math.huge
	for _, u in units do
		zMin, zMax = math.min(zMin, u.lo.Z), math.max(zMax, u.hi.Z)
	end
	return zMin, zMax
end

-- What lies one after another along a template: those of `list` (each has lo and hi) that are as wide as each other, in the same place across and as high:
-- { list (in order), z0, z1 (from where to where), filled (how much of that) }; and which of them each is in.
local function rowsOf(list: { any }): ({ any }, { [any]: any })
	local rows, of = {}, {}
	-- (a template may have a thousand parts: each is only held against the rows that begin near it, across and upward)
	local near: { [number]: { any } } = {}
	local function cell(i: number, k: number): number
		return (i + 1048576) * 2097152 + k + 1048576
	end
	for _, u in list do
		local slop = math.min(0.25, (u.hi.X - u.lo.X) / 4)
		local a, b = math.floor(u.lo.X / 0.25), math.floor(u.hi.Y / 0.1)
		local into: any = nil
		for i = a - 1, a + 1 do
			for k = b - 1, b + 1 do
				for _, r in near[cell(i, k)] or {} do
					if (into == nil or r.n < into.n) and math.abs(r.lo.X - u.lo.X) <= slop and math.abs(r.hi.X - u.hi.X) <= slop
						and math.abs(r.hi.Y - u.hi.Y) <= 0.1 then
						into = r
					end
				end
			end
		end
		if not into then
			into = { list = {}, lo = u.lo, hi = u.hi, z0 = 0, z1 = 0, filled = 0, n = #rows + 1 }
			table.insert(rows, into)
			local key = cell(a, b)
			near[key] = near[key] or {}
			table.insert(near[key], into)
		end
		table.insert(into.list, u)
		of[u] = into
	end
	for _, r in rows do
		table.sort(r.list, function(a: any, b: any): boolean
			return if a.lo.Z ~= b.lo.Z then a.lo.Z < b.lo.Z else a.hi.Z < b.hi.Z
		end)
		local at = r.list[1].lo.Z
		r.z0 = at
		for _, u in r.list do
			r.filled += math.max(u.hi.Z - math.max(u.lo.Z, at), 0)
			at = math.max(at, u.hi.Z)
		end
		r.z1 = at
	end
	return rows, of
end

-- Which of units (see fused) are pieces of a road that's made of several one after another, in a template L long: { [unit] = its row (see rowsOf) }. Those in
-- a row that fills it; and what's flat, wherever others go on from it at both its ends, wider or narrower than it is (a road that widens, bricks). None of
-- them is as long as all of it, or told what to be.
local function piecesOf(units: { any }, L: number): { [any]: any }
	local pieces: { [any]: any } = {}
	local short, flat, isFlat, open = {}, {}, {}, {}
	for _, u in units do
		if not u.isModel and u.mode ~= "Repeat" then
			local wide, high = u.hi.X - u.lo.X, u.hi.Y - u.lo.Y
			if wide >= 3 and high <= wide / 3 then
				table.insert(flat, u)
				isFlat[u] = true
			end
			if not u.mode and u.hi.Z - u.lo.Z < L - slack(L) and resizes(u.proto, axisOf(u.rel)) then
				table.insert(short, u)
			end
		end
	end
	for _, r in (rowsOf(short)) do
		for _, u in if r.filled >= FILLS * L then r.list else {} do
			pieces[u] = r
		end
	end
	-- (how much of its width others meet at its end: atLo: the one that's nearest to the template's front)
	local function met(u: any, atLo: boolean): boolean
		local share, z = 0, if atLo then u.lo.Z else u.hi.Z
		for _, v in flat do
			-- (what it lies on, all of it, doesn't go on from it)
			if v ~= u and math.abs(v.hi.Y - u.hi.Y) <= JOINT and (v.lo.Z > u.lo.Z + 0.01 or v.hi.Z < u.hi.Z - 0.01) then
				for k = -1, 1 do
					local a, b = v.lo.Z + k * L, v.hi.Z + k * L
					if if atLo then a < z - 0.01 and b >= z - JOINT else b > z + 0.01 and a <= z + JOINT then
						share += math.max(math.min(u.hi.X, v.hi.X) - math.max(u.lo.X, v.lo.X), 0)
						break
					end
				end
			end
		end
		return share >= 0.5 * (u.hi.X - u.lo.X)
	end
	for _, u in short do
		if not pieces[u] and isFlat[u] and met(u, true) and met(u, false) then
			table.insert(open, u)
		end
	end
	for _, r in (rowsOf(open)) do
		for _, u in r.list do
			pieces[u] = r
		end
	end
	-- (a line or a strip by itself that's long: it bends with the road, it doesn't cut its corners)
	for _, u in short do
		if not pieces[u] and u.hi.Z - u.lo.Z > BENDS and u.hi.Y - u.lo.Y <= 0.5 and u.proto:IsA("Part") and u.proto.Shape == Enum.PartType.Block then
			pieces[u] = rowsOf({ u })[1]
		end
	end
	return pieces
end

-- Splits a template into strips (stretched/tiled along each path segment) and repeating items: units (see fused) of `model`; z0, z1: from where to where
-- what runs through it goes (nil: from end to end of all there is); rows: pieces one after another (see piecesOf) make strips too (row: { a piece, as a strip
-- is, from, to (how far along the template it goes) }). A unit's bare: what stands in one place of it isn't in the strip (see leftOf); ends: it's to stand
-- at a road's very ends as well. look: only whether each is swept (u.swept), nothing's made yet.
local function splitUp(model: any, units: { any }, merged: number, z0: number?, z1: number?, rows: boolean?, look: boolean?): any
	local zMin, zMax = extent(units)
	if z0 and z1 then
		zMin, zMax = z0, z1
	end
	local L = zMax - zMin
	if L < 0.1 then
		error("Template '" .. model.Name .. "' has no length along its length axis.", 0)
	end
	local pieces: { [any]: any } = if rows then piecesOf(units, L) else {}

	local strips, repeats = {}, {}
	local counts = { Stretch = 0, Tile = 0, Repeat = 0 }
	for _, u in units do
		local p: any = u.proto
		local axisIdx: number? = if u.isModel then nil else axisOf(u.rel)
		local mode = if pieces[u] then "Row" else u.mode
		if not mode then
			local long = u.hi.Z - u.lo.Z
			if u.isModel or long < L - slack(L) or (z0 and long > L + slack(L) and not slim(u, L)) then
				mode = "Repeat"
			elseif
				p:FindFirstChildOfClass("Decal")
				or (p:IsA("MeshPart") and (p.TextureID ~= "" or p:FindFirstChildOfClass("SurfaceAppearance")))
			then
				mode = "Tile" -- stretching would smear the image
			else
				mode = if u.tiles then "Tile" else "Stretch"
			end
		end
		if not resizes(p, axisIdx) then
			mode = "Repeat"
		end
		counts[if mode == "Row" then "Stretch" else mode] += 1
		if look then
			u.swept = mode ~= "Repeat"
			continue
		end

		local base = p:Clone()
		if not base then
			error("'" .. p:GetFullName() .. "' has Archivable turned off.", 0)
		end
		local partCount = 1
		if u.isModel then
			partCount = 0
			if u.pivot then
				base.PrimaryPart = nil
				base.WorldPivot = u.pivot
			end
			for _, d in base:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
					partCount += 1
				end
			end
		else
			base.Anchored = true
			base.Size = u.size
			for _, d in base:GetDescendants() do
				if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
					d:Destroy() -- would still point at the template's parts
				end
			end
			for _, d in base:GetChildren() do
				-- (parts in it are units of their own)
				if d:IsA("BasePart") or holdsParts(d) or (u.bare and placed(d)) or (u.asks and holdsScript(d)) then
					d:Destroy()
				end
			end
		end

		local pos = u.rel.Position
		if mode == "Repeat" then
			local spacing = p:GetAttribute("RoadSpacing")
			spacing = if type(spacing) == "number" and spacing > 0.1 then spacing else L
			local out = math.max(u.hi.Z - zMax, zMin - u.lo.Z, 0)
			local yAxis
			if not u.isModel then
				for idx, v in { u.rel.XVector, u.rel.YVector, u.rel.ZVector } do
					if math.abs(v.Y) > 0.9999 then
						yAxis = idx
					end
				end
			end
			table.insert(repeats, {
				base = base,
				isModel = u.isModel,
				partCount = partCount,
				x = pos.X,
				y = pos.Y,
				rot = u.rel.Rotation,
				spacing = spacing,
				phase = if u.ends then (u.lo.Z + u.hi.Z) / 2 - pos.Z else (zMax - pos.Z) % spacing,
				at = zMax - pos.Z,
				out = out, -- (how far it sticks out of the template's ends)
				ends = u.ends,
				back = u.hi.Z - pos.Z,
				front = pos.Z - u.lo.Z,
				lo = u.lo.X,
				hi = u.hi.X,
				top = u.hi.Y,
				size = u.size,
				axis = axisIdx,
				yAxis = yAxis,
				fits = not u.isModel and not u.mode and p:GetAttribute("RoadSpacing") == nil and resizes(p, axisIdx), -- (it may be made longer or shorter)
				-- a lying block (like a dash) can bend with the road between its ends; anything else stays rigid
				lying = axisIdx ~= nil and yAxis ~= nil and base:IsA("Part") and base.Shape == Enum.PartType.Block,
			})
		else
			local yAxis
			for idx, v in { u.rel.XVector, u.rel.YVector, u.rel.ZVector } do
				if math.abs(v.Y) > 0.9999 then
					yAxis = idx
				end
			end
			local strip: any = {
				base = base,
				x = pos.X,
				y = pos.Y,
				rot = u.rel.Rotation,
				lo = u.lo.X,
				hi = u.hi.X,
				top = u.hi.Y,
				size = u.size,
				axis = axisIdx,
				yAxis = yAxis,
				-- blocks can grow downward to bridge a step without changing shape
				thicken = yAxis ~= nil and base:IsA("Part") and base.Shape == Enum.PartType.Block,
				tile = mode == "Tile",
			}
			u.swept = true
			local r = pieces[u]
			if r then
				-- (all of a row is one strip, in the looks of its longest piece)
				local piece = table.clone(strip)
				piece.from, piece.to = zMax - u.hi.Z, zMax - u.lo.Z
				if not r.strip then
					strip.row = {}
					r.strip, r.long = strip, piece.to - piece.from
					table.insert(strips, strip)
				elseif piece.to - piece.from > r.long + 0.01 then
					local row = r.strip.row
					for k, v in strip do
						r.strip[k] = v
					end
					r.strip.row, r.long = row, piece.to - piece.from
				end
				table.insert(r.strip.row, piece)
			else
				table.insert(strips, strip)
			end
		end
	end
	for _, s in strips do
		if s.row then
			table.sort(s.row, function(a: any, b: any): boolean
				return a.from < b.from
			end)
		end
	end

	-- Things of a kind as far apart as each from the next all along it, from its last to the next one's first too (lamps, dashes: three of them or more):
	-- the first has how many there are (inner), the others say which that is (follows). On a road much shorter or longer than so many templates they go
	-- by themselves, not by the template's length. (Red ones and white ones by turns are two kinds.)
	-- (Nor are two signs, or two lamps, with other pictures, words or lights on them, or another script.)
	local alike = {}
	for _, r in repeats do
		if r.spacing == L and not r.ends then
			local list = { string.format("%.1f|%.1f|%.1f|%.1f|%.1f|%d|%s", r.lo, r.hi, r.top, r.back, r.front, r.partCount, r.base.Name) }
			local all = r.base:GetDescendants()
			table.insert(all, r.base)
			for _, d in all do
				table.insert(list, d.ClassName .. (if d:IsA("BasePart") then d.Material.Name .. d.Color:ToHex() .. (if d:IsA("MeshPart") then d.MeshId .. d.TextureID else "")
					elseif d:IsA("Decal") then d.Texture elseif d:IsA("TextLabel") then d.Text elseif d:IsA("ImageLabel") then d.Image
					elseif d:IsA("Light") then d.Color:ToHex() elseif d:IsA("ValueBase") then tostring(d.Value)
					elseif d:IsA("LuaSourceContainer") then sourceOf(d) or "" else ""))
			end
			local key = table.concat(list, "|")
			alike[key] = alike[key] or {}
			table.insert(alike[key], r)
		end
	end
	for _, list in alike do
		local n, step, even = #list, L / #list, #list >= 3
		table.sort(list, function(a: any, b: any): boolean
			return a.phase < b.phase
		end)
		for k, r in list do
			local after = if k < n then list[k + 1].phase else list[1].phase + L
			even = even and math.abs(after - r.phase - step) < 0.15 * step
		end
		for k, r in if even then list else {} do
			r.inner, r.follows = if k == 1 then n else nil, if k > 1 then list[1] else nil
		end
	end

	-- Overlays are thin strips or lying blocks on a wider, lower strip (painted lines, dashes and the like, but not
	-- one of several flush strips). Where the road climbs while turning they follow the road's steps along their
	-- own line.
	local function stripUnder(s)
		local under
		for _, b in strips do
			if
				b ~= s
				and b.lo <= s.lo + 0.01
				and b.hi >= s.hi - 0.01
				and b.hi - b.lo > s.hi - s.lo + 0.01
				and b.top < s.top - 1e-3
				and s.top - b.top <= 0.5
				and (not under or b.top > under.top)
			then
				under = b
			end
		end
		for _, c in strips do
			if under and c ~= s and c ~= under and math.abs(c.top - s.top) < 0.01 and c.lo <= s.hi + 0.01 and c.hi >= s.lo - 0.01 then
				under = nil
			end
		end
		return under
	end
	for _, s in strips do
		s.under = if s.row then nil else stripUnder(s)
	end
	for _, r in repeats do
		r.under = if r.lying then stripUnder(r) else nil
	end

	local halfWidth = 0
	for _, s in strips do
		halfWidth = math.max(halfWidth, math.abs(s.lo), math.abs(s.hi))
	end

	return {
		name = model.Name,
		length = L,
		halfWidth = halfWidth,
		reach = halfWidth * 4, -- buildFromTemplate clamps tan(turn / 2) to 4
		strips = strips,
		repeats = repeats,
		info = string.format(
			"Template '%s' (length %.3g): %d stretched, %d tiled, %d repeating%s.",
			model.Name,
			L,
			counts.Stretch,
			counts.Tile,
			counts.Repeat,
			if merged > 0 then string.format("; merged %d touching parts", merged) else ""
		),
	}
end

--------------------------------------------------------------------------------
-- What runs through it
--------------------------------------------------------------------------------

-- Every part of a template but what it says is to be left out (RoadMode = Ignore), however deep in Models: { p, cf, size, nested (it's in one), told (it, or what
-- it's in, says by an attribute that it repeats, or how often), clear (it can't be seen), rigid (it can't be made longer), round, ball, flat (it lies flat, at
-- least 3 studs wide, as a road's surface does), high, area (of its top; or of its biggest side), top (how high up that is) }.
local function partsOf(model: any): { any }
	local list = {}
	local function from(container: any, nested: boolean, told: boolean)
		for _, c in container:GetChildren() do
			local mode, spacing = c:GetAttribute("RoadMode"), c:GetAttribute("RoadSpacing")
			if mode == "Ignore" then
				continue
			elseif c:IsA("BasePart") then
				local cf, size = c.CFrame, c.Size
				local shape = if c:IsA("Part") then c.Shape else Enum.PartType.Block
				local round = shape ~= Enum.PartType.Block
				local up, high, a, b = 0, size.X, size.Y, size.Z
				for _, one in { { cf.XVector, size.X, size.Y, size.Z }, { cf.YVector, size.Y, size.X, size.Z }, { cf.ZVector, size.Z, size.X, size.Y } } do
					if math.abs(one[1].Y) > up then
						up, high, a, b = math.abs(one[1].Y), one[2], one[3], one[4]
					end
				end
				local least, most = math.min(size.X, size.Y, size.Z), math.max(size.X, size.Y, size.Z)
				local flat = up > 0.85 and not round and math.min(a, b) >= 3 and high <= math.min(a, b) / 3
				table.insert(list, {
					p = c, cf = cf, size = size, nested = nested, told = told or mode == "Repeat" or spacing ~= nil, clear = c.Transparency > 0.95,
					rigid = not resizes(c, 1), round = round and shape == Enum.PartType.Cylinder, ball = shape == Enum.PartType.Ball, flat = flat, high = high,
					area = if flat then a * b else most * (size.X + size.Y + size.Z - least - most), top = cf.Y + high / 2,
				})
			end
			if not c:IsA("BasePart") or #c:GetChildren() > 0 then
				local isModel = c:IsA("Model")
				from(c, nested or isModel, told or (not c:IsA("BasePart") and (mode ~= nil or spacing ~= nil)))
			end
		end
	end
	from(model, false, false)
	return list
end
-- Those of list (see partsOf) as frame tf sees them: { r, proto, rel, lo, hi, runs (it lies along that, and may be made longer) }. crooked: what lies along it
-- but for a degree or two counts, too. Returns whether there's any of that as well.
local function seenFrom(list: { any }, tf: any, crooked: boolean?): ({ any }, boolean)
	local inv, out, off = tf:Inverse(), table.create(#list), false
	for i, r in list do
		local rel = inv * r.cf
		local axis = axisOf(rel)
		if not axis then
			local near = straightened(rel)
			local along = axisOf(near)
			off = off or along ~= nil
			if crooked then
				rel, axis = near, along
			end
		end
		local lo, hi = bounds(rel, r.size)
		out[i] = { r = r, proto = r.p, rel = rel, lo = lo, hi = hi, runs = axis ~= nil and not r.told and not r.rigid and (not r.round or axis == 1) }
	end
	return out, off
end

-- The parts that may make most of it, the likeliest first: those lying lowest (a road's surface), the widest first; then the rest, those with the biggest
-- side first (a barrier's rail); what can't be seen only after what can. among (optional): only those; much (optional): how big each of them counts, its area
-- else.
local function mainsOf(list: { any }, among: { [any]: any }?, much: { [any]: number }?): { any }
	local lying, all = {}, {}
	for _, r in list do
		if not r.ball and (not among or among[r]) then
			table.insert(if r.flat then lying else all, r)
		end
	end
	local big: { [any]: number } = {}
	for _, r in list do
		big[r] = much and much[r] or r.area
	end
	local function first(a: any, b: any): boolean
		if a.clear ~= b.clear then
			return b.clear
		end
		return big[a] > big[b]
	end
	table.sort(lying, first)
	table.sort(all, first)
	-- (a roof over it, or a tree's flat crown, lies higher)
	local low = math.huge
	for _, r in lying do
		low = if r.clear == lying[1].clear and big[r] >= big[lying[1]] / 4 then math.min(low, r.top) else low
	end
	local out = {}
	for _, r in lying do
		if r.top <= low + 3 then
			table.insert(out, r)
		end
	end
	table.move(all, 1, #all, #out + 1, out)
	return out
end

-- frame, where it is, turned to run along `main` (see partsOf): upright, along that one of its axes that's nearest to the way it runs; frame itself, where
-- that's the way it runs.
local function along(frame: any, main: any): any
	local cf, sizes = main.cf, { main.size.X, main.size.Y, main.size.Z }
	-- (which way a sheet, a road's surface say, is thin: nothing runs that way)
	local thin: any = nil
	for i, v in { cf.XVector, cf.YVector, cf.ZVector } do
		local a, b = sizes[i % 3 + 1], sizes[(i + 1) % 3 + 1]
		thin = if sizes[i] <= math.min(a, b) / 3 then v else thin
	end
	-- (nor does a road stand on its side: a pivot may, that of an upright round pole say)
	if axisOf(frame:Inverse() * cf) and not (thin and (math.abs(thin:Dot(frame.ZVector)) > 0.7 or (main.flat and math.abs(thin:Dot(frame.XVector)) > 0.7))) then
		return frame
	end
	local up = if frame.YVector.Y > 0.7 or (thin and math.abs(thin:Dot(frame.YVector)) > 0.7) then frame.YVector else Vector3.yAxis
	local best: any, most = nil, -1
	for i, v in { cf.XVector, cf.YVector, cf.ZVector } do
		if math.abs(v:Dot(up)) < 0.7 then
			-- (a pivot on its side says nothing of where it goes: the longest way then)
			local near = v:Dot(frame.ZVector)
			local by = if math.abs(frame.ZVector:Dot(up)) > 0.7 then sizes[i] else math.abs(near)
			if by > most then
				best, most = if near < 0 then -v else v, by
			end
		end
	end
	if not best then
		return frame
	end
	local right = up:Cross(best).Unit
	return CFrame.fromMatrix(frame.Position, right, best:Cross(right), best)
end

-- What two parts are painted and marked as; nil: something is on one that can't go on from one to the next (a picture, a mesh's texture).
local function lookOf(p: any): string?
	if p.ClassName ~= "Part" and p.ClassName ~= "WedgePart" then
		return nil
	end
	local list = { p.ClassName, if p.ClassName == "Part" then p.Shape.Name else "", mergeKey(p) }
	for _, c in p:GetChildren() do
		if c.ClassName == "Texture" then
			table.insert(list, table.concat({ "Texture", c.Texture, c.Face.Name, c.StudsPerTileU, c.StudsPerTileV, c.OffsetStudsU, c.OffsetStudsV,
				c.Transparency, c.Color3:ToHex() }, "|"))
		elseif not (c:IsA("JointInstance") or c:IsA("WeldConstraint")) then
			return nil
		end
	end
	table.sort(list)
	return table.concat(list, ";")
end
-- Whether b goes on from a, one after the other in a row, as if they were one part.
local function goesOn(a: any, b: any): boolean
	local look = lookOf(a.proto)
	return look ~= nil and b.lo.Z - a.hi.Z <= APART and b.hi.Z > a.hi.Z and look == lookOf(b.proto)
		and a.rel.XVector:Dot(b.rel.XVector) > 0.999 and a.rel.YVector:Dot(b.rel.YVector) > 0.999
end
-- Units (see fused) with those in a row that fills `long` made one where they go on from each other, and how many went into others.
local function joined(units: { any }, long: number): ({ any }, number)
	local list, gone, count = {}, {}, 0
	for _, u in units do
		if not u.isModel and not u.mode and u.hi.Z - u.lo.Z < long - slack(long) and resizes(u.proto, axisOf(u.rel)) then
			table.insert(list, u)
		end
	end
	for _, r in (rowsOf(list)) do
		local a = r.list[1]
		for k = 2, if r.filled >= FILLS * long then #r.list else 1 do
			local b = r.list[k]
			if goesOn(a, b) then
				local from, to = a.lo.Z, b.hi.Z
				a.hi = Vector3.new(a.hi.X, a.hi.Y, to)
				a.size = lengthened(a.size, axisOf(a.rel) :: number, to - from)
				a.rel += Vector3.new(0, 0, (from + to) / 2 - a.rel.Position.Z)
				gone[b] = true
				count += 1
			else
				a = b
			end
		end
	end
	local kept = {}
	for _, u in units do
		if not gone[u] then
			table.insert(kept, u)
		end
	end
	return kept, count
end

-- How much of the way across from x0 to x1 those of units cover.
local function covered(units: { any }, x0: number, x1: number): number
	local sum, at = 0, x0
	table.sort(units, function(a: any, b: any): boolean
		return a.lo.X < b.lo.X
	end)
	for _, u in units do
		if u.hi.X > at then
			sum += math.max(math.min(u.hi.X, x1) - math.max(u.lo.X, at), 0)
			at = math.min(u.hi.X, x1)
		end
	end
	return sum / math.max(x1 - x0, 1e-3)
end
-- From where to where a surface goes on along the way: unit `mine`, from z0 to z1 so far, and what lies level with it before and after that, most of its width
-- (with what's beside it). Returns that; whether more of the kind follows further off, with a gap between; and all those that are in it (nil: it doesn't go on).
local function goesOnTo(units: { any }, mine: any, z0: number, z1: number): (number, number, boolean, { any }?)
	local level = {}
	for _, u in units do
		local wide = u.hi.X - u.lo.X
		if not u.r.clear and wide >= 3 and u.hi.Y - u.lo.Y <= wide / 3 and math.abs(u.hi.Y - mine.hi.Y) <= JOINT then
			table.insert(level, u)
		end
	end
	local x0, x1, grew = mine.lo.X, mine.hi.X, true
	while grew do
		grew = false
		for _, u in level do
			if u.lo.X <= x1 + JOINT and u.hi.X >= x0 - JOINT and (u.lo.X < x0 - 0.01 or u.hi.X > x1 + 0.01)
				and math.min(u.hi.Z, z1) - math.max(u.lo.Z, z0) >= 0.5 * (z1 - z0) then
				x0, x1, grew = math.min(x0, u.lo.X), math.max(x1, u.hi.X), true
			end
		end
	end
	local from, to, past = z0, z1, false
	for _, side in { 1, -1 } do
		-- (along the way out: from its end on, to where each of those reaches)
		local function out(u: any): (number, number)
			return if side > 0 then u.lo.Z else -u.hi.Z, if side > 0 then u.hi.Z else -u.lo.Z
		end
		local at = if side > 0 then to else -from
		local more = true
		while more do
			more = false
			local list = {}
			for _, u in level do
				local a, b = out(u)
				if a <= at + JOINT and b > at + slack(z1 - z0) then
					table.insert(list, u)
				end
			end
			if covered(list, x0, x1) >= 0.7 then
				-- (as far as most of them do)
				table.sort(list, function(a: any, b: any): boolean
					local _, ea = out(a)
					local _, eb = out(b)
					return ea > eb
				end)
				local some = {}
				for _, u in list do
					table.insert(some, u)
					if covered(table.clone(some), x0, x1) >= 0.7 then
						local _, b = out(u)
						at, more = b, true
						break
					end
				end
			end
		end
		local rest = {}
		for _, u in level do
			if (out(u)) >= at - slack(z1 - z0) then
				table.insert(rest, u)
			end
		end
		past = past or covered(rest, x0, x1) >= 0.5
		if side > 0 then
			to = at
		else
			from = -at
		end
	end
	if to - from <= z1 - z0 + slack(z1 - z0) then
		return z0, z1, past, nil
	end
	local all = {}
	for _, u in level do
		if u.lo.X >= x0 - JOINT and u.hi.X <= x1 + JOINT and u.lo.Z >= from - JOINT and u.hi.Z <= to + JOINT then
			table.insert(all, u)
		end
	end
	return from, to, past, all
end

-- What of list (see partsOf) runs through the template along frame tf; nil: nothing does. z0, z1: from where to where (by the part that makes most of what
-- lies that way, and those in a row with it: a curb or a lamp may stick out); whole, pieces ({ [part] = true }): those as long as that, and those in a row
-- that fills it; lines: what each of those, or a row of them, takes up ({ lo, hi, list, main: it's that part, or in a row with it }); area: how much of it they
-- are; main, mine, top: that part, as tf sees it, and how high it reaches. crooked: see seenFrom (off: whether anything is). rows: where a road is wider or
-- narrower from one part to the next, it's all of them.
local function running(list: { any }, tf: any, crooked: boolean?, rows: boolean?): any
	local units, off = seenFrom(list, tf, crooked)
	local lying, by = {}, {}
	local lo, hi, least, most = math.huge, -math.huge, math.huge, -math.huge
	for _, u in units do
		lo, hi = math.min(lo, u.lo.Z), math.max(hi, u.hi.Z)
		least, most = math.min(least, u.hi.Z), math.max(most, u.lo.Z)
		if u.runs then
			by[u.r] = u
			table.insert(lying, u)
		end
	end
	local all, rowOf = rowsOf(lying)
	local R: any, its: any, tried = nil, nil, 0
	local band: { [any]: boolean } = {}
	-- (one of several in a row counts for all of them)
	local much: { [any]: number } = {}
	for r, u in by do
		much[r] = r.area * rowOf[u].filled / math.max(u.hi.Z - u.lo.Z, 0.01)
	end
	-- (whether something else that runs through it, a quarter as big or more, goes on a good deal further than from z0 to z1 both ways or the one: a rail does,
	-- past a mesh of several posts)
	local function shorter(z0: number, z1: number, big: number): boolean
		for _, r in all do
			local long = r.z1 - r.z0
			if long > 1.25 * (z1 - z0) and r.filled >= FILLS * long and r.z0 <= z0 + slack(long) and r.z1 >= z1 - slack(long)
				and long * math.max(r.hi.X - r.lo.X, r.hi.Y - r.lo.Y) >= big / 4 then
				return true
			end
		end
		return false
	end
	local mains, later = mainsOf(list, by, much), {}
	for at = 1, 2 * #mains do
		-- (those that are shorter than that after all others)
		local r = if at <= #mains then mains[at] else later[at - #mains]
		if not r then
			break
		end
		local mine = by[r]
		local row = rowOf[mine]
		local full = row.filled >= FILLS * (row.z1 - row.z0)
		local z0, z1 = if full then row.z0 else mine.lo.Z, if full then row.z1 else mine.hi.Z
		-- (not one of several that stand apart, posts or planks)
		if (not full and #row.list > 1) or tried > 40 then
			continue
		end
		if at <= #mains and shorter(z0, z1, much[r]) then
			table.insert(later, r)
			continue
		end
		local past = false
		if r.flat then
			-- (where more of the kind follows further off, or isn't to be one with it, they're pieces that are to follow each other as they stand)
			tried += 1
			local a, b, further, with = goesOnTo(units, mine, z0, z1)
			past = further or (with ~= nil and not rows)
			if with and not past then
				z0, z1 = a, b
				for _, u in with do
					band[u] = u.runs or nil
				end
			end
		else
			-- (a post after a panel, too: that's how they're to follow each other)
			past = most >= z1 - slack(z1 - z0) or least <= z0 + slack(z1 - z0)
		end
		if not past and z1 - z0 >= MOST * (hi - lo) then
			R, its = { z0 = z0, z1 = z1, whole = {}, pieces = {}, lines = {}, area = 0, main = r, mine = mine, top = mine.hi.Y, off = off }, row
			break
		end
		band = {}
	end
	if not R then
		return nil
	end
	local z0, z1 = R.z0, R.z1
	local L = z1 - z0
	-- (in a Model it may be a thing by itself, a bench that's about as long: only what goes from end to end, or is thin and just as long. A tree's crown may
	-- happen to)
	local function counts(u: any): boolean
		local long, reaches = u.hi.Z - u.lo.Z, u.lo.Z <= z0 + slack(L) and u.hi.Z >= z1 - slack(L)
		if not u.r.nested then
			return long <= L + slack(L) or slim(u, L)
		elseif slim(u, L) then
			return long <= L + slack(L) or (reaches and (u.r.flat or long <= 1.15 * L))
		end
		local wide, high = u.hi.X - u.lo.X, u.hi.Y - u.lo.Y
		return reaches and (u.r.flat or long <= L + slack(L))
			and not (R.main.flat and u.lo.Y > R.top + 3 and math.min(wide, high) >= 4 and 2 * wide <= R.mine.hi.X - R.mine.lo.X)
	end
	local function line(list2: { any }, r: any)
		local a, b = list2[1].lo, list2[1].hi
		for _, u in list2 do
			a, b = a:Min(u.lo), b:Max(u.hi)
		end
		R.area += (b.X - a.X) * L
		table.insert(R.lines, { lo = a, hi = b, list = list2, main = r == its or band[list2[1]] == true })
	end
	for _, r in all do
		local short = {}
		for _, u in r.list do
			if u.hi.Z - u.lo.Z < L - slack(L) then
				table.insert(short, u)
				R.pieces[u.proto] = band[u] or nil
			elseif r == its or band[u] or counts(u) then
				R.whole[u.proto] = true
				line({ u }, r)
			end
		end
		local rest = if #short > 1 then rowsOf(short)[1] else nil
		if rest and rest.filled >= FILLS * L then
			local ends = rest.z0 <= z0 + math.max(slack(L), JOINT) and rest.z1 >= z1 - math.max(slack(L), JOINT)
			-- (cars parked one after another are no pieces of one thing: there's room between them; and what isn't cut at bends in pieces is taken out of
			-- its Models only where all of it becomes one part. A post that stands in a rail, as high as that, is none of it)
			local joins, one, at = true, true, rest.z0
			local last: any, adds: { [any]: boolean } = nil, {}
			for _, u in rest.list do
				if last == nil or u.hi.Z > at + 0.01 then
					joins = joins and u.lo.Z - at <= JOINT + 0.01
					one = one and (last == nil or goesOn(last, u))
					last, at, adds[u] = u, math.max(at, u.hi.Z), true
				end
			end
			local some = {}
			for _, u in rest.list do
				if band[u] or not u.r.nested or (adds[u] and (rows or one) and (r == its or (joins and (ends or slim(u, L))))) then
					R.pieces[u.proto] = true
					table.insert(some, u)
				end
			end
			if #some > 0 then
				line(some, r)
			end
		end
	end
	return R
end

-- What grows, or lies loose, beside a road.
local GROUND = { Grass = true, LeafyGrass = true, Ground = true, Mud = true, Sand = true, Snow = true }
-- Whether a template lies across frame `set`, and so runs along `other`, the pivot's other axis: along set there's nothing but its surface, and along other, at
-- both sides of that, what only a road's sides are: a curb, a rail or a wall; a walk, or grass, beside it; a line brighter than it is. (What's laid across a
-- road says nothing of the kind: joints, planks, humps, beams under it, a gantry over it.) roof: it's a tunnel's, the widest of it over the walls.
local function sideways(list: { any }, set: any, other: any, roof: boolean?, A: any): boolean
	local function light(r: any): number
		local c = r.p.Color
		return 0.3 * c.R + 0.59 * c.G + 0.11 * c.B
	end
	-- (whether something of what runs along set, R, and is no wider than `most` says that the road goes that way: a walk, a verge or another lane beside it, a
	-- curb, a rail, a wall or a median, a line brighter than it is. A joint, a hump, a beam over or under it, and the next piece of the same surface may as well
	-- lie across one that goes the other way)
	local function tells(R: any, most: number): boolean
		local a, b, key, rest = R.mine.lo.X, R.mine.hi.X, mergeKey(R.main.p), {}
		for _, l in R.lines do
			if l.main or (math.abs(l.hi.Y - R.top) <= 0.05 and mergeKey(l.list[1].r.p) == key) then
				a, b = math.min(a, l.lo.X), math.max(b, l.hi.X)
			else
				table.insert(rest, l)
			end
		end
		for _, l in rest do
			local r, wide = l.list[1].r, l.hi.X - l.lo.X
			if wide <= most and not r.clear and l.lo.Y <= R.top + 5 and l.hi.Y > R.mine.lo.Y + 0.05 and (l.lo.X >= b - 0.05 or l.hi.X <= a + 0.05
				or l.hi.Y - R.top > 0.5 or (wide <= 2 and light(r) >= light(R.main) + 0.15)) then
				return true
			end
		end
		return false
	end
	-- (most have a line, a curb or a rail along them: there's no more to look at)
	if A and tells(A, (A.mine.hi.X - A.mine.lo.X) / 3) then
		return false
	end
	local B = running(list, other, true, true)
	-- (its surface: the widest that lies flat, in however many pieces)
	local flats: { any }, ground = {}, nil :: any
	for _, l in if B then B.lines else {} do
		local wide, r = l.hi.X - l.lo.X, l.list[1].r
		if not r.clear and wide >= 3 and l.hi.Y - l.lo.Y <= wide / 3 then
			table.insert(flats, { r = r, lo = l.lo, hi = l.hi })
			ground = if l.hi.Y <= B.top + 3 and (not ground or wide > ground.hi.X - ground.lo.X) then flats[#flats] else ground
		end
	end
	if not ground then
		return false
	end
	-- (from where to where the surface goes across, all that lies level with it)
	local function surface(tf: any): (number, number, { any })
		local units = seenFrom(list, tf, true)
		local a, b, top, lie = 0, 0, 0, if tf == other then table.clone(flats) else {}
		for _, u in units do
			if u.r == ground.r then
				a, b, top = u.lo.X, u.hi.X, u.hi.Y
			end
			if u.r.flat and not u.r.clear then
				table.insert(lie, u)
			end
		end
		local grew = true
		while grew do
			grew = false
			for _, u in lie do
				if math.abs(u.hi.Y - top) <= 0.1 and u.lo.X <= b + JOINT and u.hi.X >= a - JOINT
					and (u.hi.X > b + 0.01 or u.lo.X < a - 0.01) then
					a, b, grew = math.min(a, u.lo.X), math.max(b, u.hi.X), true
				end
			end
		end
		return a, b, if tf == other then lie else units
	end
	A = if A and not A.off then A else running(list, set, true, true)
	if A then
		local a, b = surface(set)
		if tells(A, 0.6 * (b - a)) then
			return false
		end
	end
	-- (nor do dashes lie across a road: what's darker than it, a joint, may)
	local here, there = 0, 0
	for _, r in list do
		local long = math.max(r.size.X, r.size.Y, r.size.Z)
		local least = math.min(r.size.X, r.size.Y, r.size.Z)
		local middle = r.size.X + r.size.Y + r.size.Z - long - least
		if not r.clear and least <= 0.3 and middle <= 2.5 and long >= 2.5 * middle and math.abs(r.top - ground.r.top) <= 0.3
			and light(r) >= light(ground.r) + 0.1 then
			local v = if long == r.size.X then r.cf.XVector elseif long == r.size.Y then r.cf.YVector else r.cf.ZVector
			here += if math.abs(v:Dot(set.ZVector)) > 0.9 then long else 0
			there += if math.abs(v:Dot(other.ZVector)) > 0.9 then long else 0
		end
	end
	if here > there / 3 then
		return false
	end

	local x0, x1, lie = surface(other)
	local top, under = ground.hi.Y, ground.lo.Y
	-- (a tunnel without a floor: its roof is the widest of it. Only walls say which way that goes, frames over it or at its ends don't)
	local low = under
	for _, u in (seenFrom(list, other, true)) do
		low = math.min(low, u.lo.Y)
	end
	local hangs = roof == true and low < under - 6
	local alike = {}
	local function kind(l: any): string
		return string.format("%.1f|%.1f", l.hi.X - l.lo.X, l.hi.Y)
	end
	local lines = {}
	for _, l in B.lines do
		if not l.list[1].r.clear then
			alike[kind(l)] = (alike[kind(l)] or 0) + 1
			table.insert(lines, l)
		end
	end
	table.sort(lines, function(a: any, b: any): boolean
		return a.lo.X + a.hi.X < b.lo.X + b.hi.X
	end)
	local left, right = math.huge, -math.huge
	for k, l in lines do
		local r, x, wide = l.list[1].r, (l.lo.X + l.hi.X) / 2, l.hi.X - l.lo.X
		local side = 0
		-- (at which side of what it stands on it is, if near that; or beside all of it)
		local on: any = nil
		for _, u in lie do
			if u.r ~= r and u.lo.X <= x and u.hi.X >= x and u.hi.Y <= math.max(l.hi.Y, top) + 0.05 and u.hi.X - u.lo.X > wide
				and (not on or u.hi.Y > on.hi.Y) then
				on = u
			end
		end
		local a, b = if on then on.lo.X else x0, if on then on.hi.X else x1
		if x <= a + (b - a) / 4 then
			side = -1
		elseif x >= b - (b - a) / 4 then
			side = 1
		end
		local floor = if on then on.hi.Y else top
		local over = l.hi.Y - math.max(l.lo.Y, floor)
		local is = false
		if alike[kind(l)] > 3 then
			is = false
		elseif hangs then
			is = l.lo.Y < under - 3 and l.hi.Y - l.lo.Y >= 4 and l.hi.Y <= top + 1 and wide <= (x1 - x0) / 4
		elseif r ~= ground.r and l.hi.Y > under + 0.05 and l.lo.Y <= top + 5 then
			-- (a curb, a rail, a wall; a line)
			is = (l.hi.Y - floor >= 0.4 and wide <= 4 * over)
				or (on ~= nil and math.abs(l.hi.Y - floor) <= 0.25 and wide <= 2 and light(r) >= light(on.r) + 0.15)
		end
		if not is and not hangs and #lines > 2 and ((k == 1 and l.lo.X <= x0 + 1.5) or (k == #lines and l.hi.X >= x1 - 1.5)) and wide >= 2 and l.hi.Y > under + 0.05
			and math.abs(l.hi.Y - top) <= 2.5 then
			-- (a walk or a verge, the last there is to that side)
			local c = r.p.Color
			local green = GROUND[r.p.Material.Name] or (c.G > c.R + 0.05 and c.G > c.B + 0.05)
			-- (one that isn't green: beside the surface, and no more than two of a kind. What lies on it at either end may be a hump, or a raised crossing)
			is = green or (alike[kind(l)] <= 2 and r ~= ground.r and math.abs(l.hi.Y - top) >= 0.1 and wide <= 0.6 * (x1 - x0)
				and (l.lo.X >= x1 - 0.1 or l.hi.X <= x0 + 0.1))
			side = if k == 1 then -1 else 1
		end
		if is and side < 0 then
			left = math.min(left, x)
		elseif is and side > 0 then
			right = math.max(right, x)
		end
	end
	return right - left >= 5
end

-- The way a template runs: its frame, by its pivot and `axis` ("Z" or "X"), but along what makes most of it where that's askew to those; and, if it may be
-- turned, along the other axis where it plainly lies that way (see sideways; roof: as there). Returns it, what runs through along it (see running), and all
-- its parts (see partsOf).
local function frameOf(model: any, axis: string?, turn: boolean?, roof: boolean?): (any, any, { any })
	local list = partsOf(model)
	local pivot = model:GetPivot()
	local across = pivot * CFrame.Angles(0, -math.pi / 2, 0)
	local set, other = if axis == "X" then across else pivot, if axis == "X" then pivot else across
	local main = mainsOf(list)[1]
	-- (one that's off by less than a degree from what makes most of it: as that lies, if more of it lies just so. Or what's narrow would seem to stop short of
	-- what's wide)
	for _, v in if main then { main.cf.XVector, main.cf.YVector, main.cf.ZVector } else {} do
		local d = v:Dot(set.ZVector)
		if math.abs(d) > 0.9999 and math.abs(d) < 0.9999999 then
			local z = if d < 0 then -v else v
			local x = set.YVector:Cross(z).Unit
			local near = CFrame.fromMatrix(set.Position, x, z:Cross(x), z)
			local more = 0
			for _, r in list do
				for i, tf in { set, near } do
					local w = tf.ZVector
					if math.max(math.abs(r.cf.XVector:Dot(w)), math.abs(r.cf.YVector:Dot(w)), math.abs(r.cf.ZVector:Dot(w))) > 0.9999999 then
						more += if i == 1 then -1 else 1
					end
				end
			end
			if more > 0 then
				set, other = near, near * (set:Inverse() * other)
			end
		end
	end
	local R = running(list, set, false, turn)
	if not main then
		return set, R, list
	end
	-- (as it's set, if about as much runs through that way)
	local straight = along(set, main)
	if straight ~= set then
		-- (how many lie along a frame; about: but for a degree or two)
		local function lie(tf: any, about: boolean?): number
			local n, inv = 0, tf:Inverse()
			for _, r in list do
				n += if axisOf(if about then straightened(inv * r.cf) else inv * r.cf) then 1 else 0
			end
			return n
		end
		local askew = running(list, straight, false, turn)
		local better = askew ~= nil and (not R or R.area < 0.4 * askew.area)
		if not R and not askew then
			-- (posts, say, that nothing runs along: the way most of them stand)
			better = lie(straight) > lie(set)
		end
		if better and askew then
			-- (each part a little crooked in its own way: then its pivot says better which way it goes than any of them)
			local here, there = running(list, set, true, turn), running(list, straight, true, turn)
			if here and there and askew.area < 0.5 * there.area and here.area >= there.area then
				better, R = false, here
			end
		end
		local steep = math.abs(straight.ZVector.Y - set.ZVector.Y)
		if better and steep > 0.02 and math.abs(set.ZVector.Y) < 0.5 then
			-- (uphill only with a road's surface, or with most of it, posts too: not along a slanted brace)
			better = steep < 0.35 and (main.flat or (steep < 0.17 and lie(straight, true) > lie(set, true) and lie(straight, true) > #list / 2))
		end
		if better then
			set, R, other = straight, askew, along(other, main)
		end
	end
	if turn and sideways(list, set, other, roof, R) then
		return other, running(list, other, false, turn), list
	end
	return set, R, list
end

--------------------------------------------------------------------------------
-- Where nothing runs through it: things that only stand there
--------------------------------------------------------------------------------

-- How such a template goes on, so that they stand as far apart from one to the next as in it: from where to where it goes; and which of `units` to leave out:
-- the last of those with one at either end of it, as posts at both ends of a panel, whose place the next one's first takes (at the road's very end that one
-- stands as well: its ends). Nil: there's no telling, it goes from end to end.
local function evenly(units: { any }): (number?, number?, any)
	local row: any = nil
	for _, r in (rowsOf(units)) do
		local first, alike = r.list[1], #r.list > 1 and r.filled < FILLS * (r.z1 - r.z0)
		for _, u in r.list do
			alike = alike and not u.mode and u.isModel == first.isModel and math.abs((u.hi.Z - u.lo.Z) - (first.hi.Z - first.lo.Z)) < 0.1
				and u.proto:GetAttribute("RoadSpacing") == nil
		end
		row = if alike and (row == nil or #r.list > #row.list) then r else row
	end
	if not row then
		return nil, nil, nil
	end
	local n = #row.list
	local function middle(k: number): number
		return (row.list[k].lo.Z + row.list[k].hi.Z) / 2
	end
	local step, lo, hi = (middle(n) - middle(1)) / (n - 1), extent(units)
	for k = 2, n do
		if math.abs(middle(k) - middle(k - 1) - step) > math.max(0.1, step * 0.05) then
			return nil, nil, nil
		end
	end
	-- (what stands between them)
	local between = {}
	for _, u in units do
		if not table.find(row.list, u) then
			table.insert(between, { lo = Vector3.new(0, 0, math.max(u.lo.Z, middle(1))), hi = Vector3.new(0, 0, math.min(u.hi.Z, middle(n))) })
		end
	end
	local filled = if #between > 0 then rowsOf(between)[1].filled else 0
	if filled > 0.6 * (middle(n) - middle(1)) then
		if lo > row.z0 - 0.1 and hi < row.z1 + 0.1 then
			row.list[1].ends = true
			return middle(1), middle(n), row.list[n]
		end
		return nil, nil, nil
	end
	local z0, z1 = middle(1) - step / 2, middle(n) + step / 2
	if lo < z0 - 0.1 or hi > z1 + 0.1 then
		return nil, nil, nil
	end
	return z0, z1, nil
end

-- Of what repeats in tpl (see splitUp), things of a kind just its length apart, as posts at both ends of a rail with their caps are: they'd stand in one
-- another wherever two of it meet. One of each two goes; where they're at its ends, one stands at the very ends of what's built as well (its ends).
local function onceAtEnds(tpl: any)
	local kinds: { [string]: any }, gone: { [any]: boolean } = {}, {}
	for _, r in tpl.repeats do
		if r.spacing == tpl.length and not r.ends then
			local list = { string.format("%.1f|%.1f|%.1f|%.1f|%.1f|%d", r.lo, r.hi, r.top, r.back, r.front, r.partCount) }
			for _, d in if r.isModel then r.base:GetDescendants() else { r.base } do
				if d:IsA("BasePart") then
					table.insert(list, d.ClassName .. d.Material.Name .. d.Color:ToHex())
				end
			end
			local key = table.concat(list, "|")
			kinds[key] = kinds[key] or {}
			table.insert(kinds[key], r)
		end
	end
	for _, list in kinds do
		for _, a in list do
			for _, b in list do
				local long = a.back + a.front
				if not gone[a] and not gone[b] and a.at < b.at and math.abs(b.at - a.at - tpl.length) <= math.max(0.05, math.min(long, tpl.length) / 4) then
					gone[b] = true
					-- (where its middle is; a Model's pivot may be anywhere)
					local middle = a.at - (a.back - a.front) / 2
					if math.abs(middle) <= long / 2 + 0.05 then
						a.ends, a.phase = true, a.at - math.min(middle, 0)
					end
				end
			end
		end
	end
	for i = #tpl.repeats, 1, -1 do
		if gone[tpl.repeats[i]] then
			table.remove(tpl.repeats, i)
		end
	end
end

-- Analyzes a template model along `axis` of its pivot ("Z": its front, or "X") into what is swept along a road: strips and repeats, as frame (its way,
-- see frameOf) sees them: x across it, y up from its pivot. how (optional): turn: it may as well lie along the other axis, if that's how it's made; rows:
-- pieces one after another make one strip, where they aren't one part (see splitUp).
local function analyzeTemplate(model: any, axis: string?, how: any?): any
	local rows = how ~= nil and how.rows == true
	local tf, R, list = frameOf(model, axis, how ~= nil and how.turn == true)
	local inv = tf:Inverse()
	if R and (R.off or rows ~= (how ~= nil and how.turn == true)) then
		R = running(list, tf, true, rows) or R
	end
	-- As it stands; and that's it, if all that runs through it does so there.
	local all = unitsOf(model, inv)
	local units, merged = fused(all)
	local tpl: any = splitUp(model, units, merged, nil, nil, nil, true)
	local opens: { [any]: any }, takes: { [any]: boolean }, left, swept = {}, {}, false, {}
	local ground = if R and R.main.flat then R.top else nil
	if R then
		opens = severalOf(all, inv, ground)
		for _, u in all do
			local whole = u
			while whole.gone do
				whole = whole.gone
			end
			swept[u.proto] = whole.swept
		end
		for _, set in { R.whole, R.pieces } do
			for p in set do
				takes[p] = true
				if not swept[p] then
					left = true
					local m = p.Parent
					while m and m ~= model do
						opens[m] = if m:IsA("Model") then true else nil
						m = m.Parent
					end
				end
			end
		end
	end
	if left then
		units, merged = fused(unitsOf(model, inv, opens, takes, ground))
		-- (a mesh or a union may be more than a plain bar: one after another, unless it has been stretched all along)
		for _, u in units do
			u.tiles = not u.isModel and not swept[u.proto] and u.proto.ClassName ~= "Part" and u.proto.ClassName ~= "WedgePart"
		end
		-- (as long as what runs through it, where something else sticks out)
		local lo, hi = extent(units)
		local long = R.z1 - R.z0
		local z0: number?, z1: number? = R.z0, R.z1
		if long >= hi - lo - slack(hi - lo) then
			z0, z1, long = nil, nil, hi - lo
		end
		for _, u in units do
			u.mode = u.mode or (if u.left and u.hi.Z - u.lo.Z >= long - slack(long) then "Repeat" else nil)
		end
		local kept, more = joined(units, long)
		tpl = splitUp(model, kept, merged + more, z0, z1, rows)
	end
	if not left then
		if next(opens) then
			local list = {}
			for _, u in units do
				local some = if u.isModel and opens[u.proto] then leftOf(u.proto, inv, opens, {}, ground) else { u }
				table.move(some, 1, #some, #list + 1, list)
			end
			units = list
		end
		-- (the road itself runs through as it stands; a walk beside it, or what lies on it, may be in pieces)
		tpl = splitUp(model, units, merged, nil, nil, rows and next(piecesOf(units, tpl.length)) ~= nil)
	end
	if not R and #tpl.strips == 0 then
		-- (they may be in a Model that's as long as all of it, or in one in that)
		local open: { [any]: boolean } = {}
		for _ = 1, 4 do
			local list = unitsOf(model, inv, open)
			local z0, z1, without = evenly(list)
			if z0 and z1 then
				table.remove(list, table.find(list, without) or #list + 1)
				tpl = splitUp(model, list, 0, z0, z1)
				break
			end
			local lo, hi = extent(list)
			local more = false
			for _, u in list do
				if u.isModel and not u.mode and u.proto:GetAttribute("RoadSpacing") == nil and u.hi.Z - u.lo.Z > 0.6 * (hi - lo) then
					open[u.proto], more = true, true
				end
			end
			if not more then
				break
			end
		end
	end
	if not (how and how.turn) then
		onceAtEnds(tpl)
	end
	tpl.frame = tf
	return tpl
end

-- The way template tpl of a bridge or a tunnel (roof) runs, where it stands: its pivot's, or that of what runs along it, where that's askew to it or lies along
-- the pivot's other axis. swept: the part, Model or Folder in it that's swept along; nil: all of it is.
local function wayOf(tpl: any, swept: any?, roof: boolean?): any
	local pivot = if tpl:IsA("BasePart") then tpl.CFrame else tpl:GetPivot()
	local one = swept or tpl
	if one:IsA("BasePart") then
		return if one == tpl then pivot else along(pivot, { cf = one.CFrame, size = one.Size })
	elseif one == tpl then
		return (frameOf(tpl, "Z", true, roof))
	end
	-- (a Model's own pivot says nothing here: the template's does)
	local model: any = Instance.new("Model")
	for _, c in one:GetChildren() do
		local copy = c:Clone()
		if copy then
			copy.Parent = model
		end
	end
	model.WorldPivot = pivot
	return (frameOf(model, "Z", true, roof))
end

-- A road's template analyzed: whichever way it lies, and pieces one after another in it as one strip.
local function analyzeRoad(model: any, axis: string?): any
	return analyzeTemplate(model, axis, { turn = true, rows = true })
end

return {
	bounds = bounds,
	analyzeTemplate = analyzeTemplate,
	analyzeRoad = analyzeRoad,
	frameOf = frameOf,
	wayOf = wayOf,
}
