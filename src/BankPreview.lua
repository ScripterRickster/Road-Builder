--[[
	BankPreview: The Banking Preview window (Road tab; the window itself, see SamplePreview): a sample of the banked curves
	the panel's settings build (Banked Curves on or not), or with a choice the mouse is over in one of KEYS' lists (Banked
	Around): a road as set (its lanes, lines, sidewalks, barriers and what runs along it) round one quarter turn, with room
	either side for it to ease into its bank and out again; no intersections, bridges or tunnels. Seen from low down, looking
	along it at the turn.
	show(changes, title, open, fresh) and changed(): see SamplePreview.
]]

local SamplePreview = require(script.Parent.SamplePreview)
local Banking = require(script.Parent.Banking)

-- the sample's curve: its radius (or as much more as a wide road needs), its surface's height over the ground, and how much
-- of it before and after the turn the view takes in
local RADIUS, HEIGHT, ROOM = 110, 1.1, 30

local function radiusOf(set: any): number
	return math.max(RADIUS, 1.5 * (tonumber(set.Width) or 24))
end

-- (how far it runs straight before the turn: its transitions, most of each before it, and level at its ends)
local function leadOf(set: any): number
	local _, _, length = Banking.curveOf(set, radiusOf(set))
	return math.clamp(length * 1.2, 60, 700)
end

local BankPreview = SamplePreview.new({
	id = "RoadBuilderBankPreview",
	title = "Banking Preview",
	default = "Your Banked Curves",
	points = function(set: any): { any }
		local R, lead = radiusOf(set), leadOf(set)
		local pts = { Vector3.new(-R - lead, HEIGHT, -R) }
		for k = 0, 6 do
			local a = math.pi / 2 * k / 6
			table.insert(pts, Vector3.new(-R + R * math.sin(a), HEIGHT, -R * math.cos(a)))
		end
		table.insert(pts, Vector3.new(0, HEIGHT, lead))
		return pts
	end,
	ground = Vector3.new(2000, 1, 2000),
	models = {},
	adjust = function(set: any)
		set.BankedCurves, set.Smooth, set.Closed, set.AutoIntersections = true, true, false, false
		set.BridgeWhole, set.TunnelWhole = false, false
	end,
	caption = function(set: any, _: number, _: any): string
		local R = radiusOf(set)
		local angle, rise, length = Banking.curveOf(set, R)
		if angle <= 0 then
			return string.format("A curve %d studs in radius: level with these settings (too wide a curve to bank). Drag to turn "
				.. "it, scroll to zoom.", math.floor(R + 0.5))
		end
		return string.format("A curve %d studs in radius: banked %.1f degrees, its outside %.1f studs over its inside, easing in "
			.. "and out over %d studs. Drag to turn it, scroll to zoom.", math.floor(R + 0.5), angle, rise, math.floor(length + 0.5))
	end,
	focus = function(model: any): (any?, any?)
		return SamplePreview.around(model, function(d: any): boolean
			-- (the turn itself: the sample's far ends lie well outside it)
			return d.Name == "Road" and d.Position.X > -RADIUS - ROOM and d.Position.Z < ROOM
		end)
	end,
	yaw = 4.3,
	pitch = 0.36,
	zoom = 0.74,
})
-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
BankPreview.KEYS = { "BankPivot" }

return BankPreview
