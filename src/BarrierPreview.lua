--[[
	BarrierPreview: The Barrier Preview window (Barriers tab; the window itself, see SamplePreview): a sample road's
	barriers as the panel's settings build them (Edge Barrier Type, Median Barrier Type and Position, a concrete
	barrier's size and look, a guardrail's, a custom barrier and how it fits), or with a choice the mouse is over in one
	of KEYS' lists (Edge Barrier Type, Median Barrier Type): a straight two-way road SAMPLE_LENGTH studs long, its width,
	lanes and median as set, a barrier along both its edges and a median barrier (whichever of them are on), nothing else
	beside it (no sidewalks, bike lanes, emergency lanes or platform). Seen from one end, along it. show(changes, title,
	open, fresh) and changed(): see SamplePreview.
]]

local SamplePreview = require(script.Parent.SamplePreview)

-- the sample: a straight road this long, its surface this high over the ground
local SAMPLE_LENGTH, SAMPLE_HEIGHT = 60, 0.5
-- (what's of the road itself, not its barriers: its surface, lines and median, see Materials.KINDS)
local ROAD = { Road = true, RoadTaper = true, Part = true, Line = true, Dash = true, Median = true, Curb = true }

-- (a barrier type as the caption says it)
local function named(set: any, kind: string): string
	return if kind == "Guardrail" then set.GuardrailStyle .. " guardrail" else kind
end

local BarrierPreview = SamplePreview.new({
	id = "RoadBuilderBarrierPreview",
	title = "Barrier Preview",
	default = "Your Barrier Settings",
	points = { Vector3.new(-SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0), Vector3.new(SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0) },
	ground = Vector3.new(SAMPLE_LENGTH * 3, 1, SAMPLE_LENGTH * 2),
	models = { "Barrier" },
	adjust = function(set: any)
		set.BridgeWhole, set.TwoWay = false, true
		set.LeftBarrier, set.RightBarrier, set.MedianBarrier = true, true, true
		set.LeftSidewalk, set.RightSidewalk, set.LeftBikeLane, set.RightBikeLane = false, false, false, false
		set.LeftShoulder, set.RightShoulder, set.Platform = false, false, false
		set.LeftParking, set.RightParking = false, false
		set.LeftTransitLane, set.RightTransitLane, set.LeftHOVLane, set.RightHOVLane = false, false, false, false
	end,
	caption = function(set: any, _: number, model: any): string
		local parts = 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and not ROAD[d.Name] then
				parts += 1
			end
		end
		local median = if set.MedianType == "Turn Lane"
			then "none in a turn lane"
			else named(set, set.MedianBarrierType)
				.. (if set.MedianBarrierPosition == "Center" then ", down its middle" else ", both sides")
		return string.format("Edge barriers: %s; median barrier: %s. %d barrier parts. Drag to turn it, scroll to zoom.",
			named(set, set.BarrierType), median, parts)
	end,
	yaw = 1.15,
	pitch = 0.32,
	zoom = 0.8,
})
-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
BarrierPreview.KEYS = { "BarrierType", "MedianBarrierType" }

return BarrierPreview
