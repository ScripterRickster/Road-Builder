--!nocheck
--[[
	Roblox's Enum global for the mock engine, from the API data: Enum.X is an Enum (GetEnumItems, FromName, FromValue)
	and Enum.X.Y an EnumItem (Name, Value, EnumType). Indexing a name that doesn't exist errors, as in Roblox.
]]

local Enums = {}

local EnumItemMT = { __type = "EnumItem" }
local EnumMT = { __type = "Enum" }
local EnumsMT = { __type = "Enums" }

EnumItemMT.__index = function(item, k)
	if k == "IsA" then
		return function(self, name)
			return tostring(rawget(self, "EnumType")) == name
		end
	end
	error(string.format("%s is not a valid member of \"%s\"", tostring(k), tostring(item)), 2)
end
EnumItemMT.__newindex = function(_, k)
	error(string.format("%s cannot be assigned to", tostring(k)), 2)
end
EnumItemMT.__tostring = function(item)
	return "Enum." .. tostring(rawget(item, "EnumType")) .. "." .. rawget(item, "Name")
end

EnumMT.__tostring = function(e)
	return rawget(e, "_name")
end
EnumMT.__index = function(e, k)
	local items = rawget(e, "_byName")
	local item = items[k]
	if item then
		return item
	end
	if k == "GetEnumItems" then
		return function(self)
			return table.clone(rawget(self, "_list"))
		end
	elseif k == "FromName" then
		return function(self, name)
			return rawget(self, "_byName")[name]
		end
	elseif k == "FromValue" then
		return function(self, value)
			for _, it in rawget(self, "_list") do
				if it.Value == value then
					return it
				end
			end
			return nil
		end
	end
	error(string.format("%s is not a valid member of \"Enum.%s\"", tostring(k), rawget(e, "_name")), 2)
end
EnumMT.__newindex = function(_, k)
	error(string.format("%s cannot be assigned to", tostring(k)), 2)
end

function Enums.build(api)
	local byName = {}
	for name, items in api.enums do
		local e = setmetatable({ _name = name, _byName = {}, _list = {} }, EnumMT)
		for _, pair in items do
			local item = table.freeze(setmetatable({ Name = pair[1], Value = pair[2], EnumType = e }, EnumItemMT))
			rawget(e, "_byName")[pair[1]] = item
			table.insert(rawget(e, "_list"), item)
		end
		byName[name] = e
	end
	local root = setmetatable({}, {
		__type = "Enums",
		__index = function(_, k)
			local e = byName[k]
			if e then
				return e
			end
			if k == "GetEnums" then
				return function()
					local list = {}
					for _, v in byName do
						table.insert(list, v)
					end
					return list
				end
			end
			error(string.format("%s is not a valid member of \"Enum\"", tostring(k)), 2)
		end,
		__newindex = function()
			error("Enum cannot be assigned to", 2)
		end,
		__tostring = function()
			return "Enums"
		end,
	})
	return root
end

function Enums.isItem(v)
	return type(v) == "table" and getmetatable(v) == EnumItemMT
end

return Enums
