--[[
	LightPreview: The Traffic Light Preview window (Traffic Lights tab; the window itself, see SamplePreview): the traffic lights the panel's
	settings put at a crossroads, or with a choice the mouse is over in one of KEYS' lists, or in its templates'. The crossroads is a sample
	(see RoadsideSamples), in the road look the panel has: two lanes each way and a turn lane on one road, a lane each way on the other.
	show(changes, title, open, fresh) and changed(): see SamplePreview.
]]

local RoadsideSamples = require(script.Parent.RoadsideSamples)
local SamplePreview = require(script.Parent.SamplePreview)

-- (what the lights last built say of themselves, for the caption right after)
local said = ""

local ON = { ["Mast Arms"] = "On arms over the road", Posts = "On posts beside the road", ["Span Wires"] = "On wires across the road" }

local LightPreview = SamplePreview.new({
	id = "RoadBuilderTrafficLightPreview",
	title = "Traffic Light Preview",
	default = "Your Traffic Lights",
	points = RoadsideSamples.POINTS,
	others = RoadsideSamples.others,
	turns = RoadsideSamples.turns,
	ground = Vector3.new(420, 1, 420),
	models = {},
	adjust = function(set: any)
		RoadsideSamples.main(set)
		-- (nothing works in a window: no script for it)
		set.LightsWorking = false
	end,
	extra = function(set: any, target: any, built: { any }): { any }
		local model, stats = RoadsideSamples.lights(RoadsideSamples.crossroads(set, target, built), set)
		said = if type(stats) == "table" then tostring(stats.said) else ""
		return { model }
	end,
	caption = function(set: any): string
		return string.format("%s, %.4g studs over it: %s. Pedestrian signals: %s. Drag to turn it, scroll to zoom.", ON[set.LightsOn] or tostring(set.LightsOn),
			tonumber(set.LightsHeight) or 0, said, if set.LightsWalk == true then string.lower(set.LightsWalkStyle) else "none")
	end,
	focus = function(model: any): (any?, any?)
		return SamplePreview.around(model, function(d: any): boolean
			return d.Transparency < 1 and d:FindFirstAncestor("TrafficLights") ~= nil
		end)
	end,
	yaw = 0.62,
	pitch = 0.36,
	zoom = 0.62,
})
-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
LightPreview.KEYS = { "LightsOn", "LightsTurns" }

return LightPreview
