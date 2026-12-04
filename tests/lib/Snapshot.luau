--!nocheck
--[[
	A canonical text dump of what the plugin made in the place, for comparing runs: every instance under the roots
	(path, class, every property the plugin set, attributes and tags; a union's pieces), one line each, children in
	order. Numbers in full (precise: two runs must match bit for bit) or to 4 decimals (goldens). A road's
	RoadBuilderData JSON is re-encoded with its keys sorted and numbers formatted the same way.
]]

local serde = require("@lune/serde")
local DataTypes = require("../mock/DataTypes")
local Instances = require("../mock/Instances")
local Enums = require("../mock/Enums")

local K = Instances.K
local typeOf = DataTypes.typeOf

local Snapshot = {}

local function numFormatter(precise)
	if precise then
		return function(x)
			if x ~= x then
				return "nan"
			end
			if x == 0 then
				return "0"
			end
			return string.format("%.17g", x)
		end
	end
	return function(x)
		if x ~= x then
			return "nan"
		elseif x == math.huge then
			return "inf"
		elseif x == -math.huge then
			return "-inf"
		end
		local s = string.format("%.4f", x)
		s = s:gsub("0+$", ""):gsub("%.$", "")
		if s == "-0" then
			s = "0"
		end
		return s
	end
end

local function jsonCanonical(v, num)
	local t = type(v)
	if t == "table" then
		local n, count = #v, 0
		for _ in v do
			count += 1
		end
		local parts = {}
		if count == n then
			for i = 1, n do
				parts[i] = jsonCanonical(v[i], num)
			end
			return "[" .. table.concat(parts, ",") .. "]"
		end
		local keys = {}
		for k in v do
			table.insert(keys, tostring(k))
		end
		table.sort(keys)
		for _, k in keys do
			table.insert(parts, k .. ":" .. jsonCanonical(v[k] == nil and v[tonumber(k)] or v[k], num))
		end
		return "{" .. table.concat(parts, ",") .. "}"
	elseif t == "number" then
		return num(v)
	elseif t == "string" then
		return string.format("%q", v)
	end
	return tostring(v)
end

local function valueString(v, num, pathOf)
	local t = typeOf(v)
	if t == "number" then
		return num(v)
	elseif t == "string" then
		local s = v:gsub("\n", "\\n")
		if s:sub(1, 1) == "{" and #s > 2 then
			local ok, decoded = pcall(serde.decode, "json", v)
			if ok and type(decoded) == "table" then
				return "json" .. jsonCanonical(decoded, num)
			end
		end
		return string.format("%q", s)
	elseif t == "boolean" then
		return tostring(v)
	elseif t == "Vector3" then
		return string.format("(%s,%s,%s)", num(v.X), num(v.Y), num(v.Z))
	elseif t == "Vector2" then
		return string.format("(%s,%s)", num(v.X), num(v.Y))
	elseif t == "CFrame" then
		local c = { v:GetComponents() }
		for i = 1, 12 do
			c[i] = num(c[i])
		end
		return "[" .. table.concat(c, ",", 1, 3) .. "|" .. table.concat(c, ",", 4, 12) .. "]"
	elseif t == "Color3" then
		return string.format("rgb(%s,%s,%s)", num(v.R * 255), num(v.G * 255), num(v.B * 255))
	elseif t == "EnumItem" then
		return tostring(v)
	elseif t == "UDim2" then
		return string.format("{%s,%d,%s,%d}", num(v.X.Scale), v.X.Offset, num(v.Y.Scale), v.Y.Offset)
	elseif t == "UDim" then
		return string.format("{%s,%d}", num(v.Scale), v.Offset)
	elseif t == "Instance" then
		return "ref:" .. pathOf(v)
	elseif t == "Content" then
		return "content:" .. tostring(v.Uri or "none")
	elseif t == "NumberRange" then
		return string.format("range(%s,%s)", num(v.Min), num(v.Max))
	end
	return t .. ":" .. tostring(v)
end

-- Lines describing everything under roots (instances). opts.precise: numbers in full.
function Snapshot.capture(roots, opts)
	opts = opts or {}
	local num = numFormatter(opts.precise)
	local lines = {}
	local paths = {}
	local function pathOf(inst)
		return paths[inst] or ("<outside>" .. inst:GetFullName())
	end
	local function name(inst)
		local st = inst[K]
		return st.p.Name or st.cls.name
	end
	local function assign(inst, prefix)
		local seen = {}
		for _, c in inst[K].children do
			local n = name(c)
			seen[n] = (seen[n] or 0) + 1
			paths[c] = prefix .. "/" .. n .. "#" .. seen[n]
			assign(c, paths[c])
		end
	end
	local rootSeen = {}
	for _, r in roots do
		local n = name(r)
		rootSeen[n] = (rootSeen[n] or 0) + 1
		paths[r] = n .. "#" .. rootSeen[n]
		assign(r, paths[r])
	end
	local function emit(inst)
		local st = inst[K]
		local props = {}
		local keys = {}
		for k in st.p do
			if k ~= "Source" then
				table.insert(keys, k)
			end
		end
		if st.cls.isA.BasePart then
			for _, k in { "CFrame", "Size" } do
				if st.p[k] == nil then
					table.insert(keys, k)
				end
			end
		end
		table.sort(keys)
		for _, k in keys do
			local v = st.p[k]
			if v == nil then
				v = if k == "CFrame" then Instances.partCFrame(inst) else Instances.partSize(inst)
			end
			table.insert(props, k .. "=" .. valueString(v, num, pathOf))
		end
		if st.attrs then
			local names = {}
			for k in st.attrs do
				table.insert(names, k)
			end
			table.sort(names)
			for _, k in names do
				table.insert(props, "@" .. k .. "=" .. valueString(st.attrs[k], num, pathOf))
			end
		end
		if st.tags and #st.tags > 0 then
			local tags = table.clone(st.tags)
			table.sort(tags)
			table.insert(props, "#tags=" .. table.concat(tags, ","))
		end
		table.insert(lines, paths[inst] .. " | " .. st.cls.name .. " | " .. table.concat(props, "; "))
		if st.extra and st.extra.pieces then
			for i, piece in st.extra.pieces do
				table.insert(lines, string.format("%s ~piece%d | %s | %s %s %s", paths[inst], i, piece.shape,
					valueString(piece.cf, num, pathOf), valueString(piece.size, num, pathOf),
					valueString(piece.color, num, pathOf)))
			end
		end
		for _, c in st.children do
			emit(c)
		end
	end
	for _, r in roots do
		emit(r)
	end
	return lines
end

-- What a dump has in it: instances by class, parts by name (for the report).
function Snapshot.summary(roots)
	local byClass, byName, parts = {}, {}, 0
	for _, r in roots do
		for _, d in { r, table.unpack(r:GetDescendants()) } do
			local c = d.ClassName
			byClass[c] = (byClass[c] or 0) + 1
			if d:IsA("BasePart") then
				parts += 1
				byName[d.Name] = (byName[d.Name] or 0) + 1
			end
		end
	end
	return { byClass = byClass, byName = byName, parts = parts }
end

-- The first differences between two dumps (nil when equal).
function Snapshot.diff(a, b, limit)
	limit = limit or 12
	if #a == #b then
		local same = true
		for i = 1, #a do
			if a[i] ~= b[i] then
				same = false
				break
			end
		end
		if same then
			return nil
		end
	end
	local out = { string.format("%d lines vs %d lines", #a, #b) }
	local n = 0
	for i = 1, math.max(#a, #b) do
		if a[i] ~= b[i] then
			n += 1
			if n <= limit then
				table.insert(out, string.format("line %d:\n    - %s\n    + %s", i, tostring(a[i]):sub(1, 400),
					tostring(b[i]):sub(1, 400)))
			end
		end
	end
	table.insert(out, string.format("%d differing lines", n))
	return table.concat(out, "\n")
end

return Snapshot
