--[[
	BridgePreview: The Bridge Preview window (Bridges tab; the window itself, see SamplePreview): a sample bridge as the
	panel's settings build one, or with some of them changed (a choice the mouse is over in a bridge setting's list, a
	bridge template): a straight road SAMPLE_LENGTH studs long, SAMPLE_HEIGHT over the ground, built as Build: Bridge
	builds one (see Network.buildNetwork), a bridge all along. show(changes, title, open, fresh) and changed(): see
	SamplePreview.
]]

local SamplePreview = require(script.Parent.SamplePreview)

-- the sample: a straight road this long, this high over the ground
local SAMPLE_LENGTH, SAMPLE_HEIGHT = 400, 40

return SamplePreview.new({
	id = "RoadBuilderBridgePreview",
	title = "Bridge Preview",
	default = "Your Bridge Settings",
	points = { Vector3.new(-SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0), Vector3.new(SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0) },
	ground = Vector3.new(SAMPLE_LENGTH * 1.6, 1, SAMPLE_LENGTH),
	models = { "Bridge", "Barrier" },
	adjust = function(set: any)
		set.BridgeWhole = true
	end,
	caption = function(set: any, parts: number): string
		return string.format("%s bridge, %d parts: a sample %d studs long, %d over the ground. Drag to turn it, scroll to "
			.. "zoom.", set.BridgeType, parts, SAMPLE_LENGTH, SAMPLE_HEIGHT)
	end,
	yaw = 0.5,
	pitch = 0.3,
})