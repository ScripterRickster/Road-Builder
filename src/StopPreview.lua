--[[
	StopPreview: The preview windows of what's laid along roads and tracks (the windows themselves, see SamplePreview): a station
	beside a short straight track (Station), a tram stop and a bus stop by a street as the panel's own settings have one (Tram
	Stop, Bus Stop), on the Stations / Stops tab, and a tram line along that street (Tram Line), on the Trams tab; each as the
	panel's settings build it, or with a choice the mouse is over in one of its KEYS' lists. Each is laid on the sample alone, on
	the window's flat ground, as if nothing else were there (see StopSamples).
]]

local SamplePreview = require(script.Parent.SamplePreview)
local StopSamples = require(script.Parent.StopSamples)

local StopPreview: any = {}

-- (the furthest a platform, or a stop, shown is long)
local LONGEST = 130
local STREET_POINTS = StopSamples.POINTS
local plain, sampleWorld, lineOn, stopOn = StopSamples.plain, StopSamples.world, StopSamples.line, StopSamples.stop

-- (what the view aims at: the parts of a stop, or what's round the middle of a street)
local function onStop(model: any): (any?, any?)
	return SamplePreview.around(model, function(d: any): boolean
		return d:FindFirstAncestor("Station") ~= nil or d:FindFirstAncestor("TramStop") ~= nil or d:FindFirstAncestor("BusStop") ~= nil
	end)
end
local DRAG = " Drag to turn it, scroll to zoom."

StopPreview.Station = SamplePreview.new({
	id = "RoadBuilderStationPreview", title = "Station Preview", default = "Your Station", track = true,
	points = function(set: any): { any }
		local half = set.StationLength / 2 + 44
		return { Vector3.new(-half, 0, 0), Vector3.new(half, 0, 0) }
	end,
	ground = Vector3.new(700, 1, 700), models = {},
	adjust = function(set: any)
		plain(set)
		set.TrackBanked, set.LevelCrossings, set.OverheadWires, set.RailSignals, set.BufferStops = false, false, false, false, "None"
		set.StationLength = math.clamp(tonumber(set.StationLength) or 120, 12, LONGEST)
		-- (between two tracks: laid with room for it)
		if set.StationSides == "Between Tracks" then
			set.TrackCount = math.max(tonumber(set.TrackCount) or 1, 2)
			set.TrackSpacing = math.max(tonumber(set.TrackSpacing) or 14, 2 * (tonumber(set.TrackGauge) or 5) + 14)
		end
	end,
	extra = function(set: any, target: any): { any }
		return { (stopOn(sampleWorld(nil, target), "Station", target.id, Vector3.new(0, 0, 0.5), set)) }
	end,
	caption = function(set: any, parts: number): string
		if set.StationModel ~= "" then
			return string.format("'%s', all of the station: %d parts with its track.%s", set.StationModel, parts, DRAG)
		end
		return string.format("%s, %.4g studs long and %.4g over the rails; %s: %d parts with its track.%s",
			if set.StationSides == "Both Sides" then "Platforms on both sides" else "A platform (" .. string.lower(set.StationSides) .. ")",
			set.StationLength, tonumber(set.StationHeight) or 0, if set.StationRoof == "None" then "no roof" else string.lower(set.StationRoof), parts, DRAG)
	end,
	focus = onStop, yaw = 0.6, pitch = 0.42, zoom = 0.6,
})
StopPreview.Station.KEYS = { "StationSides", "StationEnds", "StationEdge", "StationRoof", "StopShelterStyle", "StationBuildingSide" }

StopPreview["Tram Stop"] = SamplePreview.new({
	id = "RoadBuilderTramStopPreview", title = "Tram Stop Preview", default = "Your Tram Stop", points = STREET_POINTS,
	ground = Vector3.new(500, 1, 500), models = {},
	adjust = function(set: any)
		plain(set)
		set.TramStopLength = math.min(tonumber(set.TramStopLength) or 60, 110)
	end,
	extra = function(set: any, target: any): { any }
		local W = sampleWorld(target, nil)
		local line, tracks = lineOn(W, set)
		return { tracks, (stopOn(W, "Tram Stop", line.id, Vector3.new(0, 0, 1), set)) }
	end,
	caption = function(set: any): string
		local what = if set.TramStopModel ~= "" then string.format("'%s', all of the stop", set.TramStopModel)
			else string.format("%s, %.4g studs long", if set.TramStopSides == "Clicked Side" then "One platform" else "A platform for each direction",
				set.TramStopLength)
		return string.format("%s, by tracks in the %s of a road as the panel has it (%.4g wide).%s", what, string.lower(set.TramPosition),
			tonumber(set.Width) or 0, DRAG)
	end,
	focus = onStop, yaw = 0.6, pitch = 0.45, zoom = 0.75,
})
StopPreview["Tram Stop"].KEYS = { "TramStopSides", "TramStopEdge" }

StopPreview["Bus Stop"] = SamplePreview.new({
	id = "RoadBuilderBusStopPreview", title = "Bus Stop Preview", default = "Your Bus Stop", points = STREET_POINTS,
	ground = Vector3.new(500, 1, 500), models = {},
	adjust = function(set: any)
		plain(set)
		set.BusStopLength = math.min(tonumber(set.BusStopLength) or 40, 110)
	end,
	extra = function(set: any, target: any): { any }
		local side = if set.DriveOn == "Left" then -1 else 1
		return { (stopOn(sampleWorld(target, nil), "Bus Stop", target.id, Vector3.new(0, 0, side * ((tonumber(set.Width) or 24) / 2 + 2)), set)) }
	end,
	caption = function(set: any): string
		return string.format("%s by a road as the panel has it, %s; %s on the road.%s",
			if set.BusStopModel ~= "" then "'" .. set.BusStopModel .. "', all of the stop," else "A bus stop",
			if set.RightSidewalk or set.LeftSidewalk then "on its sidewalk where there's one"
				elseif set.BusStopModel ~= "" then "on the ground beside it (the road has no sidewalk)"
				else "on a pad of its own (the road has no sidewalk)",
			if set.BusStopMarking == "None" then "nothing" else "a " .. string.lower(set.BusStopMarking), DRAG)
	end,
	focus = onStop, yaw = 2.6, pitch = 0.4, zoom = 0.8,
})
StopPreview["Bus Stop"].KEYS = { "BusStopMarking", "StopSign" }

StopPreview["Tram Line"] = SamplePreview.new({
	id = "RoadBuilderTramPreview", title = "Tram Preview", default = "Your Tram Line", points = STREET_POINTS,
	ground = Vector3.new(500, 1, 500), models = {},
	adjust = function(set: any, changes: any?)
		plain(set)
		-- (a pole's choice pointed at shows the poles)
		if changes and changes.TramPoleStyle and set.TramWires == "None" then
			set.TramWires = "Side Poles"
		end
	end,
	extra = function(set: any, target: any): { any }
		local _, tracks = lineOn(sampleWorld(target, nil), set)
		return { tracks }
	end,
	caption = function(set: any): string
		return string.format("%s in the %s of a road as the panel has it (%.4g wide); %s.%s", set.TramTracks, string.lower(set.TramPosition),
			tonumber(set.Width) or 0, if set.TramWires == "None" then "no wires" else string.lower(set.TramWires), DRAG)
	end,
	focus = function(model: any): (any?, any?)
		return SamplePreview.around(model, function(d: any): boolean
			return math.abs(d.Position.X) < 44 and d.Size.Magnitude < 60
		end)
	end,
	yaw = 0.6, pitch = 0.4, zoom = 0.75,
})
StopPreview["Tram Line"].KEYS = { "TramTracks", "TramPosition", "TramPaving", "TramWires", "TramPoleStyle" }

StopPreview.LIST = { StopPreview.Station, StopPreview["Tram Stop"], StopPreview["Bus Stop"], StopPreview["Tram Line"] }

return StopPreview
