--[[
	StopPreview: The preview windows of what's laid along roads and tracks (the windows themselves, see SamplePreview): a station
	beside a short straight track (Station), a tram stop and a bus stop by a street as the panel's own settings have one (Tram
	Stop, Bus Stop), on the Stations / Stops tab, and a tram line along that street (Tram Line), on the Trams tab; each as the
	panel's settings build it, or with a choice the mouse is over in one of its KEYS' lists. Each is laid on the sample alone, on
	the window's flat ground, as if nothing else were there.
]]

local Config = require(script.Parent.Config)
local Rails = require(script.Parent.Rails)
local RoadContext = require(script.Parent.RoadContext)
local SamplePreview = require(script.Parent.SamplePreview)
local Stops = require(script.Parent.Stops)
local TramRoutes = require(script.Parent.TramRoutes)
local Trams = require(script.Parent.Trams)

local StopPreview: any = {}

local ROAD_ID = "RoadBuilderPreview"
-- (how far the street runs either way, and the furthest a platform, or a stop, shown is long)
local STREET, LONGEST = 80, 130

-- What stops and tram lines are laid on (see StopSites.world) where there's nothing but a sample: road (its record) or track
-- (its record); heights as they lie on flat ground at 0.
local function sampleWorld(road: any?, track: any?): any
	local recs = if road then { [road.id] = road } else {}
	local W: any = { recs = recs, R = TramRoutes.new(recs), lines = {}, sample = true }
	local ctx = if road then W.R.ctx(road.id) else nil
	local curb = road and tonumber(road.settings.CurbHeight) or 0
	W.G = {
		at = function(q: any, _: number): (number?, any, boolean)
			local pr = if ctx then ctx.hp.project(q) else nil
			if not pr or math.abs(q.X) > STREET + 0.1 then
				return nil, nil, false
			end
			local out = math.abs(pr.lateral)
			local walk = if ctx.sidewalk and ctx.sidewalk[if pr.lateral > 0 then 1 else -1] then tonumber(ctx.sidewalkW) or 0 else 0
			local top = RoadContext.surfaceHeight(ctx, q)
			if out <= ctx.W / 2 + 0.01 then
				return top, nil, true
			end
			return if out <= ctx.W / 2 + walk then top + curb else nil, nil, false
		end,
		ground = function(): number
			return 0
		end,
	}
	function W.G.paved(q: any): boolean
		local _, _, paved = W.G.at(q, q.Y)
		return paved
	end
	-- (rays: the window's ground under everything)
	function W.rays(): any
		return {
			down = function(q: any, far: number): (number?, any)
				local y = W.G.at(q, q.Y) or 0
				return if q.Y >= y and q.Y - y <= far then y else nil, nil
			end,
			over = function(): any
				return nil
			end,
		}
	end
	function W.tracks(): any
		return if track then { [track.id] = track } else {}
	end
	function W.track(id: string): (any, { any })
		return if track and track.id == id then Rails.trackContext(track) else nil, {}
	end
	function W.way(line: any): (any, string?)
		return Trams.way(line, W.R, W.G)
	end
	return W
end

-- A street's settings for a sample: the panel's road, level and straight, nothing of its own in the way.
local function plain(set: any)
	set.BankedCurves, set.Closed, set.BridgeWhole, set.TunnelWhole, set.Smooth = false, false, false, false, true
	set.DriveOn = if set.DriveOn == "Left" then "Left" else "Right"
	set.WiresAs = "Parts"
end
local STREET_POINTS = { Vector3.new(-STREET, 0, 0), Vector3.new(STREET, 0, 0) }

local function lineOn(W: any, set: any): any
	local rec: any = {
		id = "RoadBuilderPreviewLine", kind = "tram", points = { Vector3.new(-STREET, 0, 0), Vector3.new(STREET, 0, 0) },
		settings = Trams.settings(set),
	}
	local model, why = Trams.build(rec, W.R, {}, W.G)
	if not model then
		error(tostring(why), 0)
	end
	W.lines[rec.id] = rec
	return rec, model
end
local function stopOn(W: any, what: string, host: string, at: any, set: any): any
	local rec: any = { id = "RoadBuilderPreviewStop", kind = "stop", name = what, host = host, points = { at }, settings = Stops.settings(what, set) }
	local model, why = Stops.build(rec, W)
	if not model then
		error(tostring(why), 0)
	end
	return model
end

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
		return { stopOn(sampleWorld(nil, target), "Station", target.id, Vector3.new(0, 0, 0.5), set) }
	end,
	caption = function(set: any, parts: number): string
		return string.format("%s, %.4g studs long and %.4g over the rails; %s: %d parts with its track.%s",
			if set.StationSides == "Both Sides" then "Platforms on both sides" else "A platform (" .. string.lower(set.StationSides) .. ")",
			set.StationLength, tonumber(set.StationHeight) or 0, if set.StationRoof == "None" then "no roof" else string.lower(set.StationRoof), parts, DRAG)
	end,
	focus = onStop, yaw = 0.6, pitch = 0.42, zoom = 0.6,
})
StopPreview.Station.KEYS = { "StationSides", "StationEnds", "StationEdge", "StationRoof", "StopShelterStyle" }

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
		return { tracks, stopOn(W, "Tram Stop", line.id, Vector3.new(0, 0, 1), set) }
	end,
	caption = function(set: any): string
		return string.format("%s, %.4g studs long, by tracks in the %s of a road as the panel has it (%.4g wide).%s",
			if set.TramStopSides == "Clicked Side" then "One platform" else "A platform for each direction", set.TramStopLength,
			string.lower(set.TramPosition), tonumber(set.Width) or 0, DRAG)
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
		return { stopOn(sampleWorld(target, nil), "Bus Stop", target.id, Vector3.new(0, 0, side * ((tonumber(set.Width) or 24) / 2 + 2)), set) }
	end,
	caption = function(set: any): string
		return string.format("A bus stop by a road as the panel has it, %s; %s on the road.%s",
			if set.RightSidewalk or set.LeftSidewalk then "on its sidewalk where there's one" else "on a pad of its own (the road has no sidewalk)",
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
