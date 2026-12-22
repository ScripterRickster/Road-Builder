--[[
	MarkingsPreview: The Markings Preview window (Markings tab; the window itself, see SamplePreview): a sample road's
	lines as the panel's settings paint them (as parts, whatever Markings As says), or with a choice the mouse is over in
	one of KEYS' lists (Center Line, Lane Lines): a straight road SAMPLE_LENGTH studs long, its width, lanes, median and
	lines as set, nothing beside it (no sidewalks, bike lanes, emergency lanes, barriers or platform). Seen from above it
	at a slant, looking along it. show(changes, title, open, fresh) and changed(): see SamplePreview.
]]

local SamplePreview = require(script.Parent.SamplePreview)

-- the sample: a straight road this long, its surface this high over the ground
local SAMPLE_LENGTH, SAMPLE_HEIGHT = 120, 0.5
-- (its lines' parts: solid lines and dashes, see Materials.KINDS)
local LINES = { Line = true, Dash = true }

local MarkingsPreview = SamplePreview.new({
	id = "RoadBuilderMarkingsPreview",
	title = "Markings Preview",
	default = "Your Marking Settings",
	points = { Vector3.new(-SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0), Vector3.new(SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0) },
	ground = Vector3.new(SAMPLE_LENGTH * 1.5, 1, SAMPLE_LENGTH),
	models = {},
	adjust = function(set: any)
		set.BridgeWhole = false
		set.LeftBarrier, set.RightBarrier, set.MedianBarrier = false, false, false
		set.LeftSidewalk, set.RightSidewalk, set.LeftBikeLane, set.RightBikeLane = false, false, false, false
		set.LeftShoulder, set.RightShoulder, set.Platform = false, false, false
		set.LeftParking, set.RightParking = false, false
		set.LeftTransitLane, set.RightTransitLane, set.LeftHOVLane, set.RightHOVLane = false, false, false, false
	end,
	caption = function(set: any, _: number, model: any): string
		local lines = 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and LINES[d.Name] then
				lines += 1
			end
		end
		local what = {}
		if not set.TwoWay then
			table.insert(what, "One-way")
		elseif set.MedianType == "None" then
			table.insert(what, if set.CenterLine == "None" then "no center line" else set.CenterLine .. " center line")
		else
			-- (a median's lines stand in for the center line: Double Double doubles them)
			table.insert(what, string.format("the %s's lines%s for a center line",
				if set.MedianType == "Turn Lane" then "turn lane" else string.lower(set.MedianType) .. " median",
				if set.CenterLine == "Double Double" then " (doubled)" else ""))
		end
		local lanes = tonumber(set.LanesPerDirection) or 1
		table.insert(what, if lanes < 2
			then (if set.TwoWay then "one lane each way" else "one lane")
			elseif set.LaneLines == "None" then "no lane lines"
			else set.LaneLines .. " lane lines")
		table.insert(what, if set.EdgeLines then "edge lines" else "no edge lines")
		return string.format("%s: %d line parts, along a road %d studs long. Drag to turn it, scroll to zoom.",
			table.concat(what, ", "), lines, SAMPLE_LENGTH)
	end,
	yaw = 1.2,
	pitch = 0.65,
	zoom = 0.75,
})
-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
MarkingsPreview.KEYS = { "CenterLine", "LaneLines" }

return MarkingsPreview
