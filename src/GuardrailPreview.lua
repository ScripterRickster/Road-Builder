--[[
	GuardrailPreview: The Guardrail Preview window (Barriers tab; the window itself, see SamplePreview): a sample guardrail
	as the panel's settings build one (Guardrail Style, Guardrail Height, Rail Height, the rails' and posts' look, Post
	Spacing, Blockouts, Guardrail Ends), or with a choice the mouse is over in one of KEYS' lists: along the right edge of
	a straight two-way road SAMPLE_LENGTH studs long and SAMPLE_WIDTH wide, one lane each way and nothing else beside it
	(no sidewalks, bike lanes, emergency lanes or median), both its ends open, so they show the Guardrail Ends. Seen at
	first from across the road, its rails' side. show(changes, title, open, fresh) and changed(): see SamplePreview.
]]

local SamplePreview = require(script.Parent.SamplePreview)

-- the sample: a straight road this long and wide, its surface this high over the ground
local SAMPLE_LENGTH, SAMPLE_WIDTH, SAMPLE_HEIGHT = 40, 20, 0.5
-- (the guardrail's own parts, as PieceTemplates names them: a Tube On Parapet's parapet a Barrier)
local PIECES = { Guardrail = true, Post = true, Bracket = true, Blockout = true, EndMarker = true, Barrier = true }

-- (the box round the guardrail's parts in model, for the view to aim at; nil where it has none)
local function around(model: any): (any?, any?)
	local lo: any, hi: any = nil, nil
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and PIECES[d.Name] then
			local half = d.Size / 2
			for _, x in { -1, 1 } do
				for _, y in { -1, 1 } do
					for _, z in { -1, 1 } do
						local p = d.CFrame:PointToWorldSpace(Vector3.new(x * half.X, y * half.Y, z * half.Z))
						lo = if lo then Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z)) else p
						hi = if hi then Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z)) else p
					end
				end
			end
		end
	end
	if not lo then
		return nil, nil
	end
	return CFrame.new((lo + hi) / 2), hi - lo
end

local GuardrailPreview = SamplePreview.new({
	id = "RoadBuilderGuardrailPreview",
	title = "Guardrail Preview",
	default = "Your Guardrail Settings",
	points = { Vector3.new(-SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0), Vector3.new(SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0) },
	ground = Vector3.new(SAMPLE_LENGTH * 3, 1, SAMPLE_LENGTH * 2),
	models = {},
	adjust = function(set: any)
		set.BridgeWhole = false
		set.Width, set.TwoWay, set.LanesPerDirection, set.MedianType, set.MedianBarrier = SAMPLE_WIDTH, true, 1, "None", false
		set.LeftBarrier, set.RightBarrier, set.BarrierType = false, true, "Guardrail"
		set.LeftSidewalk, set.RightSidewalk, set.LeftBikeLane, set.RightBikeLane = false, false, false, false
		set.LeftShoulder, set.RightShoulder, set.Platform = false, false, false
	end,
	caption = function(set: any, _: number, model: any): string
		local parts = 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and PIECES[d.Name] then
				parts += 1
			end
		end
		return string.format("%s guardrail%s: %d parts, along a road %d studs long. Drag to turn it, scroll to zoom.",
			set.GuardrailStyle, if set.GuardrailEnds ~= "None" then ", " .. set.GuardrailEnds .. " ends" else "", parts,
			SAMPLE_LENGTH)
	end,
	focus = around,
	yaw = 2.6,
	pitch = 0.3,
	zoom = 0.9,
})
-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
GuardrailPreview.KEYS = { "GuardrailStyle", "GuardrailEnds" }

return GuardrailPreview
