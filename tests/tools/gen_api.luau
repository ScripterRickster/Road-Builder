--!nocheck
--[[
	Generates tests/mock/roblox_api.json, the Roblox API the mock engine enforces: every class (superclass, members and
	whether a plugin may read / write each, creatable or not), per-class property defaults, and every enum.

	Run (from the project folder):  tools\bin\lune.exe run tests/tools/gen_api
	It downloads Roblox's full API dump (Roblox-Client-Tracker) and takes defaults from Lune's reflection database.
]]

local fs = require("@lune/fs")
local net = require("@lune/net")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")

local DUMP_URL = "https://raw.githubusercontent.com/MaximumADHD/Roblox-Client-Tracker/roblox/Full-API-Dump.json"
local OUT = "tests/mock/roblox_api.json"

print("Downloading " .. DUMP_URL)
local res = net.request(DUMP_URL)
assert(res.ok, "download failed: " .. tostring(res.statusCode))
local dump = serde.decode("json", res.body)
local versionRes = net.request("https://raw.githubusercontent.com/MaximumADHD/Roblox-Client-Tracker/roblox/version.txt")

-- what a plugin may touch: None and PluginSecurity (not RobloxScript / Roblox / NotAccessible / LocalUser security)
local function open(sec)
	return sec == "None" or sec == "PluginSecurity"
end
local function hasTag(tags, tag)
	for _, t in tags or {} do
		if t == tag then
			return true
		end
	end
	return false
end

local db = roblox.getReflectionDatabase()

local function encodeValue(v)
	local t = typeof(v)
	if t == "string" and utf8.len(v) == nil then
		return nil -- (binary data: nothing a test reads)
	elseif t == "number" or t == "string" or t == "boolean" then
		return v
	elseif t == "Vector3" then
		return { t = "Vector3", v = { v.X, v.Y, v.Z } }
	elseif t == "Vector2" then
		return { t = "Vector2", v = { v.X, v.Y } }
	elseif t == "CFrame" then
		return { t = "CFrame", v = { v:GetComponents() } }
	elseif t == "Color3" then
		return { t = "Color3", v = { v.R, v.G, v.B } }
	elseif t == "UDim" then
		return { t = "UDim", v = { v.Scale, v.Offset } }
	elseif t == "UDim2" then
		return { t = "UDim2", v = { v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset } }
	elseif t == "EnumItem" then
		local enumName = tostring(v.EnumType):gsub("^Enum%.", "")
		return { t = "EnumItem", v = { enumName, v.Name } }
	elseif t == "NumberRange" then
		return { t = "NumberRange", v = { v.Min, v.Max } }
	elseif t == "Rect" then
		return { t = "Rect", v = { v.Min.X, v.Min.Y, v.Max.X, v.Max.Y } }
	elseif t == "NumberSequence" then
		local k = {}
		for _, kp in v.Keypoints do
			table.insert(k, { kp.Time, kp.Value, kp.Envelope })
		end
		return { t = "NumberSequence", v = k }
	elseif t == "ColorSequence" then
		local k = {}
		for _, kp in v.Keypoints do
			table.insert(k, { kp.Time, kp.Value.R, kp.Value.G, kp.Value.B })
		end
		return { t = "ColorSequence", v = k }
	elseif t == "Content" then
		return { t = "Content", v = {} }
	end
	return nil
end

local classes = {}
for _, c in dump.Classes do
	local props, events, funcs = {}, {}, {}
	for _, m in c.Members do
		local tags = m.Tags or {}
		if m.MemberType == "Property" then
			local sec = m.Security
			props[m.Name] = {
				m.ValueType.Category,
				m.ValueType.Name,
				-- read / write: 1 = a plugin may, 0 = it may not
				if open(sec.Read) and not hasTag(tags, "NotScriptable") then 1 else 0,
				if open(sec.Write) and not hasTag(tags, "NotScriptable") and not hasTag(tags, "ReadOnly") then 1 else 0,
			}
		elseif m.MemberType == "Event" then
			events[m.Name] = if open(m.Security) then 1 else 0
		elseif m.MemberType == "Function" then
			funcs[m.Name] = if open(m.Security) then 1 else 0
		end
	end
	local entry = {
		super = c.Superclass,
		creatable = not hasTag(c.Tags, "NotCreatable"),
		service = hasTag(c.Tags, "Service"),
		props = props,
		events = events,
		funcs = funcs,
	}
	local dbClass = db:GetClass(c.Name)
	if dbClass and entry.creatable then
		local defaults = {}
		for name, value in dbClass.DefaultProperties do
			local e = encodeValue(value)
			if e ~= nil then
				defaults[name] = e
			end
		end
		entry.defaults = defaults
	end
	classes[c.Name] = entry
end

local enums = {}
for _, e in dump.Enums do
	local items = {}
	for _, item in e.Items do
		table.insert(items, { item.Name, item.Value })
	end
	enums[e.Name] = items
end

fs.writeFile(OUT, serde.encode("json", {
	version = if versionRes.ok then versionRes.body else "?",
	classes = classes,
	enums = enums,
}))
print(string.format("Wrote %s", OUT))
