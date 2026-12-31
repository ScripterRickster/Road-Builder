--[[
	StreetPreview: The Speed Bump, Crosswalk, Manhole, Storm Drain, Cul-De-Sac and Street Furniture Preview windows (Street Features tab; the windows
	themselves, see SamplePreview): one as the panel's settings build it, or with a choice the mouse is over in one of its lists or in its
	templates', on a straight road SAMPLE_LENGTH studs long (longer for a longer one), as set but for its covers, drains, bridge, tunnel
	and platform, or at the end of one; and why, where a road like that has no room for it. StreetPreview[kind] each, StreetPreview.LIST
	all of them. show(changes, title, open, fresh) and changed(): see SamplePreview.
]]

local Config = require(script.Parent.Config)
local Furniture = require(script.Parent.Furniture)
local SamplePreview = require(script.Parent.SamplePreview)
local Street = require(script.Parent.Street)

-- the sample: a straight road this long, its surface this high over the ground
local SAMPLE_LENGTH, SAMPLE_HEIGHT = 90, 0.5
local TAIL = ". Drag to turn it, scroll to zoom."

local StreetPreview: any = { LIST = {} }

-- One's window: at (where along the road one of them stands, which side of it, and how far out), ends (it stands at the road's end, the
-- road as long as leaves some of it before that), caption(set), its view, and keys, the settings whose lists show each choice pointed at; piece (a
-- setting): which kind it shows, by that.
local function window(kind: string, how: any)
	local function kindOf(set: any): string
		return if not how.piece then kind elseif Furniture.INFO[set[how.piece]] then set[how.piece] else Config.DEFAULTS[how.piece]
	end
	local name = string.gsub(how.title, " Preview$", "")
	local own = SamplePreview.new({
		id = "RoadBuilder" .. string.gsub(how.title, "[ %-]", ""),
		title = how.title,
		default = "Your " .. name .. " Settings",
		points = function(set: any): { any }
			local own = Street.settings(kindOf(set), set)
			local half = math.max(SAMPLE_LENGTH / 2, Street.takes(kindOf(set), own, set) + 25)
			if how.ends then
				local radius, _, corner = Street.circle(own, tonumber(set.Width) or Config.DEFAULTS.Width)
				half = radius + corner + 30
			end
			return { Vector3.new(-half, SAMPLE_HEIGHT, 0), Vector3.new(if how.ends then 0 else half, SAMPLE_HEIGHT, 0) }
		end,
		street = function(set: any): { any }
			local out = {}
			for _, at in how.at do
				local p = { at[1], SAMPLE_HEIGHT, 0 }
				table.insert(out, {
					kind = kindOf(set), a = p, b = table.clone(p), out = { 0, at[2] }, x = at[3], set = set, e = if how.ends then "finish" else nil,
				})
			end
			return out
		end,
		ground = if how.ends then Vector3.new(340, 1, 240) else Vector3.new(SAMPLE_LENGTH * 1.3, 1, SAMPLE_LENGTH),
		models = {},
		adjust = function(set: any, changes: any?)
			set.BridgeWhole, set.TunnelWhole, set.Platform, set.Manholes, set.StormDrains = false, false, false, false, false
			-- (another style pointed at: with the size and markings picking it gives)
			for k, v in if changes and changes.BumpStyle then Street.restyled(Config.S, changes.BumpStyle) else {} do
				if changes[k] == nil then
					set[k] = v
				end
			end
		end,
		caption = function(set: any, _: any, _: any, built: any): string
			local why = Street.outcome(built, 1)
			return if why then string.format("None fits on a road like this: %s%s", why, TAIL) else how.caption(set)
		end,
		focus = function(model: any): (any?, any?)
			return SamplePreview.around(model, function(d: any): boolean
				return if how.piece then Furniture.is(d) else d:FindFirstAncestor(Street.MODEL[kind]) ~= nil
			end)
		end,
		yaw = how.yaw,
		pitch = how.pitch,
		zoom = how.zoom,
		least = how.least,
	})
	own.KEYS = how.keys
	StreetPreview[kind] = own
	table.insert(StreetPreview.LIST, own)
end

window("Speed Bump", {
	title = "Speed Bump Preview", at = { { 0, 1 } }, yaw = 0.8, pitch = 0.42, zoom = 0.8,
	keys = { "BumpStyle", "BumpAcross", "BumpMarks", "BumpLook" },
	caption = function(set: any): string
		local style, high, long = set.BumpStyle, tonumber(set.BumpHeight) or 0, tonumber(set.BumpLength) or 0
		local top = math.clamp(tonumber(set.BumpTop) or 0, 0, math.max(long - 0.3, 0))
		if style == "Speed Table" or style == "Speed Cushions" then
			return string.format("%s: %.4g studs high, flat for %.4g studs between slopes of %.4g%s", style, high, top, (long - top) / 2, TAIL)
		end
		return string.format("%s: rounded, %.4g studs high and %.4g long%s", style, high, long, TAIL)
	end,
})
window("Crosswalk", {
	title = "Crosswalk Preview", at = { { 0, 1 } }, yaw = 0.75, pitch = 0.45, zoom = 0.75,
	keys = { "MidblockStyle", "MidblockLines", "MidblockLook" },
	caption = function(set: any): string
		local high = Street.crossHeight(set, set)
		local wide = tonumber(set.MidblockWidth) or 0
		local _, ramp = Street.approach(set, set)
		if high <= 0.02 then
			return string.format("On the road itself, %.4g studs wide%s%s", wide, if ramp then ", a ramp down to it in each curb" else "", TAIL)
		end
		local walks = set.LeftSidewalk == true or set.RightSidewalk == true
		return string.format("Raised %.4g studs%s, %.4g wide, between ramps %.4g studs long%s", high,
			if walks and not ramp then " (level with the sidewalk)" else "", wide, tonumber(set.MidblockRamp) or 0, TAIL)
	end,
})
window("Manhole", {
	title = "Manhole Preview", at = { { 0, 1, 5.5 } }, yaw = 0.5, pitch = 0.75, zoom = 0.42,
	keys = { "ManholeShape" },
	caption = function(set: any): string
		return string.format("A %s cover %.4g studs across%s", string.lower(set.ManholeShape), tonumber(set.ManholeSize) or 0, TAIL)
	end,
})
window("Storm Drain", {
	title = "Storm Drain Preview", at = { { 0, 1 } }, yaw = 3.5, pitch = 0.5, zoom = 0.42,
	keys = { "DrainStyle" },
	caption = function(set: any): string
		return string.format("%s, %.4g studs long%s", set.DrainStyle, tonumber(set.DrainLength) or 0, TAIL)
	end,
})
window("Cul-De-Sac", {
	title = "Cul-De-Sac Preview", at = { { 0, 1 } }, ends = true, yaw = -0.9, pitch = 0.75, zoom = 0.95, keys = {},
	caption = function(set: any): string
		local radius, island = Street.circle(Street.settings("Cul-De-Sac", set), tonumber(set.Width) or Config.DEFAULTS.Width)
		return string.format("%.4g studs across%s%s", 2 * radius,
			if island > 0 then string.format(", round an island %.4g studs across", 2 * island) else ", paved right across", TAIL)
	end,
})

window("Street Furniture", {
	title = "Street Furniture Preview", at = { { 0, 1 } }, piece = "FurniturePiece", yaw = 2.5, pitch = 0.16, zoom = 0.8, least = 4,
	keys = { "FurniturePiece", "LampStyle", "TreeShape" },
	caption = function(set: any): string
		local kind = if Furniture.INFO[set.FurniturePiece] then set.FurniturePiece else Config.DEFAULTS.FurniturePiece
		local own = set[Config.STREET.KEYS[kind][#Config.STREET.KEYS[kind]]]
		return string.format("%s%s, %.4g studs from the curb%s", kind, if own ~= "" then " (your model '" .. tostring(own) .. "')" else "",
			tonumber(set.FurnitureGap) or 0, TAIL)
	end,
})

return StreetPreview
