--[[
	DrivewayPreview: The Driveway Preview window (Sidewalks tab; the window itself, see SamplePreview): a driveway entrance as the
	panel's settings build one, or with a choice the mouse is over in one of KEYS' lists or in the templates': a straight road
	SAMPLE_LENGTH studs long, as set (its lanes, lines, sidewalks, bike, transit, HOV and parking lanes), a driveway WIDE studs
	wide through its right sidewalk (there whether it's on or not); no barriers, emergency lanes or platform. Seen from across the
	road, at a slant.
	show(changes, title, open, fresh) and changed(): see SamplePreview.
]]

local Config = require(script.Parent.Config)
local Driveways = require(script.Parent.Driveways)
local SamplePreview = require(script.Parent.SamplePreview)

-- the sample: a straight road this long, its surface this high over the ground, its driveway this wide
local SAMPLE_LENGTH, SAMPLE_HEIGHT, WIDE = 110, 0.5, 14

local DrivewayPreview = SamplePreview.new({
	id = "RoadBuilderDrivewayPreview",
	title = "Driveway Preview",
	default = "Your Driveway Settings",
	points = { Vector3.new(-SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0), Vector3.new(SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0) },
	driveways = function(set: any): { any }
		return { { a = { -WIDE / 2, SAMPLE_HEIGHT, 0 }, b = { WIDE / 2, SAMPLE_HEIGHT, 0 }, out = { 0, 1 }, set = set } }
	end,
	ground = Vector3.new(SAMPLE_LENGTH * 1.3, 1, SAMPLE_LENGTH),
	models = {},
	adjust = function(set: any)
		set.BridgeWhole, set.TunnelWhole = false, false
		set.RightSidewalk = true
		set.LeftBarrier, set.RightBarrier, set.MedianBarrier = false, false, false
		set.LeftShoulder, set.RightShoulder, set.Platform = false, false, false
	end,
	caption = function(set: any): string
		local sides, tail = tonumber(set.DrivewaySides) or 0, ". Drag to turn it, scroll to zoom."
		if set.DrivewayStyle == "Open" then
			return string.format("Open: through the sidewalk at the road's height, its curbs rounded %.4g studs%s",
				math.min(sides, tonumber(set.SidewalkWidth) or 0), tail)
		elseif set.DrivewayStyle == "Lowered Sidewalk" then
			return string.format("Lowered Sidewalk: the sidewalk down at the road's height, sloping down to it over %.4g studs either side%s",
				sides, tail)
		end
		-- (as deep as it's built: past the curb, where that has a look of its own)
		local wide = math.max(tonumber(set.SidewalkWidth) or 0, 0)
		local alike = set.CurbMaterial == set.SidewalkMaterial and Config.toColor(set.CurbColor) == Config.toColor(set.SidewalkColor)
		local curb = if alike then 0 else math.clamp(tonumber(set.CurbWidth) or 0, 0, wide)
		local deep = Driveways.depth(set, Driveways.curb(curb, wide), wide)
		return string.format("Ramp: up to the sidewalk's height %s, its sides sloping over %.4g studs%s", if deep >= wide
			then "at its back" else string.format("%.4g studs in, level behind that", deep), sides, tail)
	end,
	focus = function(model: any): (any?, any?)
		return SamplePreview.around(model, function(d: any): boolean
			return d:FindFirstAncestor("Driveway") ~= nil
		end)
	end,
	yaw = 2.65,
	pitch = 0.5,
	zoom = 0.75,
})
-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
DrivewayPreview.KEYS = { "DrivewayStyle", "DrivewayLook", "DrivewayEdgeLine" }

return DrivewayPreview
