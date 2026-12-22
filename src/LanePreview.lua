--[[
	LanePreview: The Transit / HOV Preview window (Transit / HOV tab; the window itself, see SamplePreview): a sample of the
	transit and HOV lanes the panel's settings build (their lines, paint, words, diamonds and what stands along them), or
	with a choice the mouse is over in one of KEYS' lists: a straight road SAMPLE_LENGTH studs long, as set (its lanes,
	lines, median, sidewalks, bike and parking lanes; with neither a transit lane nor an HOV lane on either side, one of
	the kind a choice pointed at is of on its right (else a transit lane), two lanes each way where it has one, the road
	as much wider), a street crossing its middle
	(STREET_WIDTH wide, one lane each way, nothing beside it), crosswalks across every leg, so they stop short of them
	(and a transit lane's line dashes before them); no barriers, emergency lanes or platform. Seen from above at a slant,
	looking along the road at the crossing. show(changes, title, open, fresh) and changed(): see SamplePreview.
]]

local SamplePreview = require(script.Parent.SamplePreview)

-- the sample: a straight road this long, its surface this high over the ground; the street crossing its middle, this
-- wide and long; how far round the crossing the view takes in
local SAMPLE_LENGTH, SAMPLE_HEIGHT, STREET_WIDTH, STREET_LENGTH, AROUND = 280, 0.5, 24, 120, 90
-- (the parts of what marks them out, see Materials.KINDS)
local MARKS = { LaneText = true, LaneSymbol = true, TransitLane = true, HOVLane = true, LanePost = true, LaneBarrier = true }

local LanePreview = SamplePreview.new({
	id = "RoadBuilderLanePreview",
	title = "Transit / HOV Preview",
	default = "Your Transit / HOV Settings",
	points = { Vector3.new(-SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0), Vector3.new(SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0) },
	others = function(set: any): { any }
		local street = table.clone(set)
		street.Width, street.LanesPerDirection, street.MedianType, street.TwoWay = STREET_WIDTH, 1, "None", true
		street.LeftParking, street.RightParking, street.LeftBikeLane, street.RightBikeLane = false, false, false, false
		street.LeftTransitLane, street.RightTransitLane, street.LeftHOVLane, street.RightHOVLane = false, false, false, false
		return {
			{
				points = { Vector3.new(0, SAMPLE_HEIGHT, -STREET_LENGTH / 2), Vector3.new(0, SAMPLE_HEIGHT, STREET_LENGTH / 2) },
				settings = street,
			},
		}
	end,
	ground = Vector3.new(SAMPLE_LENGTH * 1.15, 1, SAMPLE_LENGTH * 0.6),
	models = {},
	adjust = function(set: any, changes: any?)
		set.BridgeWhole, set.AutoIntersections, set.Crosswalks = false, true, "Always"
		set.LeftBarrier, set.RightBarrier, set.MedianBarrier = false, false, false
		set.LeftShoulder, set.RightShoulder, set.Platform = false, false, false
		-- (none set: a lane of the kind a choice pointed at is of (an HOV lane for HOV Separation's, say; else a transit
		-- lane) on the right, two lanes each way where it has one, the road as much wider)
		if not (set.LeftTransitLane or set.RightTransitLane or set.LeftHOVLane or set.RightHOVLane) then
			local hov = false
			for k in changes or {} do
				if type(k) == "string" and k:sub(1, 3) == "HOV" then
					hov = true
				end
			end
			if hov then
				set.RightHOVLane = true
			else
				set.RightTransitLane = true
			end
			local lanes = math.max(math.floor(tonumber(set.LanesPerDirection) or 1), 1)
			if lanes < 2 then
				set.LanesPerDirection = 2
				set.Width = (tonumber(set.Width) or 24) * 2
			end
		end
	end,
	caption = function(set: any, _: number, model: any): string
		local parts = 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and MARKS[d.Name] then
				parts += 1
			end
		end
		local what = {}
		for _, kind in { "Transit", "HOV" } do
			local left, right = set["Left" .. kind .. "Lane"], set["Right" .. kind .. "Lane"]
			if left or right then
				local sides = if left and right then "both sides" elseif left then "the left" else "the right"
				local line = if kind == "Transit" then set.TransitLine else set.HOVSeparation
				local text = if kind == "Transit" then set.TransitText else set.HOVText
				table.insert(what, string.format("%s lane (%s) on %s, %s line%s", kind, tostring(set[kind .. "Position"]), sides,
					tostring(line), if text ~= "None" then string.format(", \"%s\"", tostring(text)) else ""))
			end
		end
		return string.format("%s: %d parts mark them out, where a street crosses. Drag to turn it, scroll to zoom.",
			table.concat(what, "; "), parts)
	end,
	focus = function(model: any): (any?, any?)
		return SamplePreview.around(model, function(d: any): boolean
			return math.abs(d.Position.X) < AROUND and math.abs(d.Position.Z) < AROUND
		end)
	end,
	yaw = 0.9,
	pitch = 0.8,
	zoom = 0.85,
})
-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
LanePreview.KEYS = {
	"TransitPosition", "TransitLine", "TransitSeparator", "TransitText", "HOVPosition", "HOVSeparation", "HOVText",
}

return LanePreview
