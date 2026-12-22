--[[
	ParkingPreview: The Parking Preview window (Parking tab; the window itself, see SamplePreview): a sample of the parking
	lanes the panel's settings build (their stalls, markings, wheel stops and surface), or with a choice the mouse is over
	in one of KEYS' lists (Parking Style, Parking Direction, Stall Markings, Parking Surface): a straight road
	SAMPLE_LENGTH studs long, as set (its lanes, lines, sidewalks, bike, transit and HOV lanes; with no parking lane on
	either side, one on its right, the road that much wider), a street crossing its middle (STREET_WIDTH wide, one lane
	each way, nothing beside it), crosswalks across every leg, so the stalls stop short of them (Parking Setback); no
	barriers, emergency lanes or platform. Seen from above at a slant, looking along the road at the crossing.
	show(changes, title, open, fresh) and changed(): see SamplePreview.
]]

local SamplePreview = require(script.Parent.SamplePreview)
local Lanes = require(script.Parent.Lanes)

-- the sample: a straight road this long, its surface this high over the ground; the street crossing its middle, this
-- wide and long; how far round the crossing the view takes in
local SAMPLE_LENGTH, SAMPLE_HEIGHT, STREET_WIDTH, STREET_LENGTH, AROUND = 200, 0.5, 24, 120, 70

local ParkingPreview = SamplePreview.new({
	id = "RoadBuilderParkingPreview",
	title = "Parking Preview",
	default = "Your Parking Settings",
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
	ground = Vector3.new(SAMPLE_LENGTH * 1.2, 1, SAMPLE_LENGTH * 0.8),
	models = {},
	adjust = function(set: any)
		set.BridgeWhole, set.AutoIntersections, set.Crosswalks = false, true, "Always"
		set.LeftBarrier, set.RightBarrier, set.MedianBarrier = false, false, false
		set.LeftShoulder, set.RightShoulder, set.Platform = false, false, false
		-- (none set: one on the right, the road as much wider, its lanes as wide as set)
		if not (set.LeftParking or set.RightParking) then
			set.RightParking = true
			set.Width = (tonumber(set.Width) or 24) + Lanes.stallLayout(set).depth
		end
	end,
	caption = function(set: any, _: number, model: any): string
		local lines, stops = 0, 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				if d.Name == "ParkingLine" then
					lines += 1
				elseif d.Name == "WheelStop" then
					stops += 1
				end
			end
		end
		local style = tostring(set.ParkingStyle)
		if style == "Angled" then
			style = string.format("Angled (%g degrees, %s)", tonumber(set.ParkingAngle) or 45, tostring(set.ParkingDirection))
		end
		local sides = if set.LeftParking and set.RightParking then "both sides"
			elseif set.LeftParking then "the left"
			else "the right"
		return string.format("%s parking on %s, %s: %d line parts%s, stopping %g studs short of the crosswalks. Drag to turn "
			.. "it, scroll to zoom.", style, sides, tostring(set.ParkingMarkings), lines,
			if stops > 0 then string.format(", %d wheel stops", stops) else "", tonumber(set.ParkingSetback) or 0)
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
ParkingPreview.KEYS = { "ParkingStyle", "ParkingDirection", "ParkingMarkings", "ParkingLook" }

return ParkingPreview
