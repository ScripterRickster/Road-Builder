--[[
	TemplateAnalysis: Analyzing a template Model into what is swept along a road (analyzeTemplate).
]]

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

-- Splits a template into strips (stretched/tiled along each path segment) and repeating items.
local function analyzeTemplate(model, axis): any
	local tf = model:GetPivot()
	if axis == "X" then
		tf *= CFrame.Angles(0, -math.pi / 2, 0)
	end
	local inv = tf:Inverse()

	local units = {}
	local function collect(container)
		for _, c in container:GetChildren() do
			local mode = c:GetAttribute("RoadMode")
			if mode == "Ignore" then
				continue
			end
			mode = if mode == "Stretch" or mode == "Tile" or mode == "Repeat" then mode else nil
			if c:IsA("BasePart") then
				local rel = inv * c.CFrame
				local lo, hi = bounds(rel, c.Size)
				local unit = { proto = c, rel = rel, size = c.Size, lo = lo, hi = hi, mode = mode }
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
				table.insert(units, unit)
			elseif c:IsA("Model") and c:FindFirstChildWhichIsA("BasePart", true) then
				local cf, size = c:GetBoundingBox()
				local lo, hi = bounds(inv * cf, size)
				table.insert(units, { proto = c, rel = inv * c:GetPivot(), lo = lo, hi = hi, mode = mode, isModel = true })
			elseif c:IsA("Folder") then
				collect(c)
			end
		end
	end
	collect(model)
	if #units == 0 then
		error("Template '" .. model.Name .. "' contains no parts.", 0)
	end

	-- Fuse identical axis-aligned blocks that touch, so templates built from many pieces still emit few parts.
	-- Only same-key blocks can fuse; each survivor rescans its bucket until it stops growing.
	local buckets, merged = {}, 0
	for _, u in units do
		if u.key then
			buckets[u.key] = buckets[u.key] or {}
			table.insert(buckets[u.key], u)
		end
	end
	for _, list in buckets do
		for _, a in list do
			local grew = not a.gone
			while grew do
				grew = false
				for _, b in list do
					if b ~= a and not b.gone and mergeable(a, b) then
						a.lo, a.hi = a.lo:Min(b.lo), a.hi:Max(b.hi)
						b.gone = true
						merged += 1
						grew = true
					end
				end
			end
		end
	end
	local kept = {}
	for _, u in units do
		if not u.gone then
			table.insert(kept, u)
		end
	end
	units = kept

	local zMin, zMax = math.huge, -math.huge
	for _, u in units do
		if u.key then
			u.size = u.hi - u.lo
			u.rel = CFrame.new((u.lo + u.hi) / 2)
		end
		zMin, zMax = math.min(zMin, u.lo.Z), math.max(zMax, u.hi.Z)
	end
	local L = zMax - zMin
	if L < 0.1 then
		error("Template '" .. model.Name .. "' has no length along its length axis.", 0)
	end

	local strips, repeats = {}, {}
	local counts = { Stretch = 0, Tile = 0, Repeat = 0 }
	for _, u in units do
		local p: any = u.proto
		local axisIdx: number?
		if not u.isModel then
			for idx, v in { u.rel.XVector, u.rel.YVector, u.rel.ZVector } do
				if math.abs(v.Z) > 0.9999 then
					axisIdx = idx
				end
			end
		end
		local mode = u.mode
		if not mode then
			if u.isModel or u.hi.Z - u.lo.Z < L - math.max(0.05, L * 0.02) then
				mode = "Repeat"
			elseif
				p:FindFirstChildOfClass("Decal")
				or (p:IsA("MeshPart") and (p.TextureID ~= "" or p:FindFirstChildOfClass("SurfaceAppearance")))
			then
				mode = "Tile" -- stretching would smear the image
			else
				mode = "Stretch"
			end
		end
		local resizable = axisIdx ~= nil
			and not p:IsA("TrussPart")
			and not (p:IsA("Part") and (p.Shape == Enum.PartType.Ball or (p.Shape == Enum.PartType.Cylinder and axisIdx ~= 1)))
		if not resizable then
			mode = "Repeat"
		end
		counts[mode] += 1

		local base = p:Clone()
		if not base then
			error("'" .. p:GetFullName() .. "' has Archivable turned off.", 0)
		end
		local partCount = 1
		if u.isModel then
			partCount = 0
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
		end

		local pos = u.rel.Position
		if mode == "Repeat" then
			local spacing = p:GetAttribute("RoadSpacing")
			spacing = if type(spacing) == "number" and spacing > 0.1 then spacing else L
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
				phase = (zMax - pos.Z) % spacing,
				back = u.hi.Z - pos.Z,
				front = pos.Z - u.lo.Z,
				lo = u.lo.X,
				hi = u.hi.X,
				top = u.hi.Y,
				size = u.size,
				axis = axisIdx,
				yAxis = yAxis,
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
			table.insert(strips, {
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
			})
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
		s.under = stripUnder(s)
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

return {
	bounds = bounds,
	analyzeTemplate = analyzeTemplate,
}
