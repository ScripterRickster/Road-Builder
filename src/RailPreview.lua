--[[
	RailPreview: The Rail Preview window (Rails and Wires / Signals tabs; the window itself, see SamplePreview): a short piece of
	railway track as the panel's settings build it, with its wires, signals and buffer stops where they're on, or with a choice
	the mouse is over in one of KEYS' lists, running straight and then round a gentle bend. show(changes, title, open, fresh) and
	changed(): see SamplePreview.
]]

local Config = require(script.Parent.Config)
local OwnModels = require(script.Parent.OwnModels)
local SamplePreview = require(script.Parent.SamplePreview)

local RailPreview = SamplePreview.new({
	id = "RoadBuilderRailPreview",
	title = "Rail Preview",
	default = "Your Track",
	track = true,
	points = {
		Vector3.new(-46, 0, 8), Vector3.new(-16, 0, 6), Vector3.new(14, 0, 0), Vector3.new(42, 0, -12),
	},
	ground = Vector3.new(400, 1, 400),
	models = {},
	adjust = function(set: any, changes: any?)
		set.Smooth, set.Closed = true, false
		-- (what stands beside it closer together than it would, for some to be in view; what a choice pointed at is of, shown)
		set.WireSpacing, set.SignalSpacing, set.SignalWorking = math.min(tonumber(set.WireSpacing) or 60, 40), 46, false
		if changes then
			set.OverheadWires = set.OverheadWires or changes.WireMasts ~= nil or changes.WireMastStyle ~= nil
			set.RailSignals = set.RailSignals or changes.SignalStyle ~= nil or changes.SignalAspect ~= nil or changes.SignalWays ~= nil
			if changes.WireMasts == "Between Tracks" then
				set.TrackCount = math.max(tonumber(set.TrackCount) or 1, 2)
			end
		end
		-- (each bed pointed at in its own look, where the panel's is still one of theirs: see RailTab)
		local look = changes and changes.TrackBed and Config.RAIL.BED_LOOKS[changes.TrackBed]
		if look then
			for _, own in Config.RAIL.BED_LOOKS do
				if set.TrackBedMaterial == own[1] and table.concat(set.TrackBedColor, ",") == table.concat(own[2], ",") then
					set.TrackBedMaterial, set.TrackBedColor = look[1], table.clone(look[2])
					break
				end
			end
		end
	end,
	caption = function(set: any, parts: number): string
		local tracks = math.clamp(math.round(tonumber(set.TrackCount) or 1), 1, 8)
		return string.format("%d track%s, %s: %d parts for 95 studs. Drag to turn it, scroll to "
			.. "zoom.", tracks, if tracks == 1 then "" else "s side by side",
			if set.TrackModel ~= "" and OwnModels.get("Track", set.TrackModel) then "'" .. set.TrackModel .. "'"
				else string.format("%s, %.4g studs between the rails%s", tostring(set.TrackBed), tonumber(set.TrackGauge) or 5,
					if set.TrackModel ~= "" then " ('" .. set.TrackModel .. "' isn't in this place)" else ""), parts)
	end,
	yaw = 0.5,
	pitch = 0.5,
	zoom = 0.62,
})
-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
RailPreview.KEYS = { "TrackBed", "WireMasts", "WireMastStyle", "SignalStyle", "SignalAspect", "SignalWays", "BufferStops" }

return RailPreview
