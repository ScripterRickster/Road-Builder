--[[
	MedianPreview: The Median Preview window (Median tab; the window itself, see SamplePreview): a sample of the median
	the panel's settings build (Median Type, Median Width, its look, and Median End where it meets a crosswalk), or with
	a choice the mouse is over in one of KEYS' lists (Median Type, Median End): a straight two-way road SAMPLE_LENGTH
	studs long, its width, lanes, lines and median as set, a street crossing its middle (STREET_WIDTH wide, one lane each
	way, no median), crosswalks across every leg of the crossing, nothing beside either (no sidewalks, bike lanes,
	emergency lanes, barriers or platform). Seen from above at a slant, looking along the road at the crossing.
	show(changes, title, open, fresh) and changed(): see SamplePreview.
]]

local Config = require(script.Parent.Config)
local SamplePreview = require(script.Parent.SamplePreview)

-- the sample: a straight road this long, its surface this high over the ground; the street crossing its middle, this
-- wide and long; how far round the crossing the view takes in
local SAMPLE_LENGTH, SAMPLE_HEIGHT, STREET_WIDTH, STREET_LENGTH, AROUND = 160, 0.5, 24, 120, 45
-- (the median's own parts: its island and curbs, a paved end, ramps and their pads, see Materials.KINDS)
local ISLAND = { Median = true, Curb = true, Refuge = true, CurbRamp = true, TactilePaving = true }
-- (how each Median End ends an island)
local ENDS = {
	["Before Stop Line"] = "ending before the stop lines",
	Sidewalk = "ending paved at the crosswalks",
	["Sidewalk With Ramps"] = "ending paved across the crosswalks, ramps up onto it",
}

local MedianPreview = SamplePreview.new({
	id = "RoadBuilderMedianPreview",
	title = "Median Preview",
	default = "Your Median Settings",
	points = { Vector3.new(-SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0), Vector3.new(SAMPLE_LENGTH / 2, SAMPLE_HEIGHT, 0) },
	others = function(set: any): { any }
		local street = table.clone(set)
		street.Width, street.LanesPerDirection, street.MedianType = STREET_WIDTH, 1, "None"
		return {
			{
				points = { Vector3.new(0, SAMPLE_HEIGHT, -STREET_LENGTH / 2), Vector3.new(0, SAMPLE_HEIGHT, STREET_LENGTH / 2) },
				settings = street,
			},
		}
	end,
	ground = Vector3.new(SAMPLE_LENGTH * 1.3, 1, SAMPLE_LENGTH * 1.1),
	models = {},
	adjust = function(set: any, changes: any?)
		set.BridgeWhole, set.TwoWay, set.AutoIntersections, set.Crosswalks = false, true, true, "Always"
		-- (a type pointed at in the look it would take)
		local look = changes and changes.MedianType and Config.medianLook(set, changes.MedianType)
		if look then
			set.MedianMaterial, set.MedianColor = look[1], table.clone(look[2])
		end
		set.LeftBarrier, set.RightBarrier, set.MedianBarrier = false, false, false
		set.LeftSidewalk, set.RightSidewalk, set.LeftBikeLane, set.RightBikeLane = false, false, false, false
		set.LeftShoulder, set.RightShoulder, set.Platform = false, false, false
		set.LeftParking, set.RightParking = false, false
		set.LeftTransitLane, set.RightTransitLane, set.LeftHOVLane, set.RightHOVLane = false, false, false, false
	end,
	caption = function(set: any, _: number, model: any): string
		local parts = 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and ISLAND[d.Name] then
				parts += 1
			end
		end
		local kind, width = set.MedianType, string.format("%g", tonumber(set.MedianWidth) or 0)
		local ending = ENDS[set.MedianEnd] or tostring(set.MedianEnd)
		local what = if kind == "None"
			then "No median, just the center line (" .. set.CenterLine .. ")"
			elseif kind == "Raised" or kind == "Grass"
			then string.format("%s median %s wide, %s: %d parts of it", kind, width, ending, parts)
			elseif kind == "Painted" then "Painted median " .. width .. " wide: two solid lines"
			elseif kind == "Open" then "Open median " .. width .. " wide: no road between its lines"
			else "Turn lane " .. width .. " wide"
		return what .. ", where a street crosses. Drag to turn it, scroll to zoom."
	end,
	focus = function(model: any): (any?, any?)
		return SamplePreview.around(model, function(d: any): boolean
			return math.abs(d.Position.X) < AROUND and math.abs(d.Position.Z) < AROUND
		end)
	end,
	yaw = 1.0,
	pitch = 0.75,
	zoom = 0.9,
})
-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
MedianPreview.KEYS = { "MedianType", "MedianEnd" }

return MedianPreview
