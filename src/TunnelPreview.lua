--[[
	TunnelPreview: The Tunnel Preview window (Tunnels tab; the window itself, see SamplePreview): a sample tunnel as the
	panel's settings build one, or with some of them changed (a choice the mouse is over in a tunnel setting's list, a
	tunnel template): a straight road SAMPLE_LENGTH studs long on flat ground, built as Build: Tunnel builds one, a tunnel
	all along, seen from beside a portal. Nothing is cleared for it (a rock tunnel, carved out of the terrain, shows only
	what's built in it). show(changes, title, open, fresh) and changed(): see SamplePreview.
]]

local SamplePreview = require(script.Parent.SamplePreview)

-- the sample: a straight road this long
local SAMPLE_LENGTH = 120

return SamplePreview.new({
	id = "RoadBuilderTunnelPreview",
	title = "Tunnel Preview",
	default = "Your Tunnel Settings",
	points = { Vector3.new(-SAMPLE_LENGTH / 2, 0, 0), Vector3.new(SAMPLE_LENGTH / 2, 0, 0) },
	ground = Vector3.new(SAMPLE_LENGTH * 1.6, 1, SAMPLE_LENGTH),
	models = { "Tunnel", "Barrier" },
	adjust = function(set: any)
		set.TunnelWhole, set.BridgeWhole = true, false
	end,
	caption = function(set: any, parts: number): string
		return string.format("%s tunnel, %d parts: a sample %d studs long%s. Drag to turn it, scroll to zoom.", set.TunnelType,
			parts, SAMPLE_LENGTH, if set.TunnelType == "Rock" then " (carved out of the terrain: only what's built in it shows)" else "")
	end,
	yaw = 1.25,
	pitch = 0.18,
	zoom = 0.8,
})
