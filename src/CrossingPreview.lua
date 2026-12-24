--[[
	CrossingPreview: The Level Crossing Preview window (Level Crossings tab; the window itself, see SamplePreview): a railway
	track, as the panel's Rails settings build it, crossing a road, as its own do (its lanes, lines, median, sidewalks and
	what runs along it; no banking, bridges or tunnels), with the level crossing the panel's settings make there, or with a
	choice the mouse is over in one of KEYS' lists. show(changes, title, open, fresh) and changed(): see SamplePreview.
]]

local Config = require(script.Parent.Config)
local SamplePreview = require(script.Parent.SamplePreview)

local RAIL = Config.RAIL
-- (how far the road and the track run either way, and how far round the crossing the view takes in)
local ROAD, TRACK, AROUND = 130, 70, 46

local CrossingPreview = SamplePreview.new({
	id = "RoadBuilderCrossingPreview",
	title = "Level Crossing Preview",
	default = "Your Level Crossing",
	track = true,
	points = { Vector3.new(0, 0, -TRACK), Vector3.new(0, 0, TRACK) },
	others = function(set: any): { any }
		return { { points = { Vector3.new(-ROAD, 0, 0), Vector3.new(ROAD, 0, 0) }, settings = set } }
	end,
	ground = Vector3.new(700, 1, 700),
	models = {},
	adjust = function(set: any, changes: any?)
		-- (with Level Crossings off: as it would be)
		set.shownOff = set.LevelCrossings == false
		set.LevelCrossings, set.CrossingWorking = true, false
		set.BankedCurves, set.Closed, set.BridgeWhole, set.TunnelWhole = false, false, false, false
		-- (a gate's choice pointed at shows the gates, a style's all it has)
		if changes and (changes.CrossingGateType or changes.CrossingGatePose) then
			set.CrossingGates = true
		elseif changes and changes.CrossingStyle and not (set.CrossingSigns or set.CrossingLights or set.CrossingGates) then
			set.CrossingSigns, set.CrossingLights, set.CrossingGates = true, true, true
		end
		-- (each surface pointed at in its own look, where the panel's is still one of theirs: see RailTab)
		local look = changes and changes.CrossingSurface and RAIL.SURFACE_LOOKS[changes.CrossingSurface]
		if look then
			for _, own in RAIL.SURFACE_LOOKS do
				if set.CrossingMaterial == own[1] and table.concat(set.CrossingColor, ",") == table.concat(own[2], ",") then
					set.CrossingMaterial, set.CrossingColor = look[1], table.clone(look[2])
					break
				end
			end
		end
	end,
	caption = function(set: any): string
		local what = {}
		for _, k in { { "CrossingSigns", "signs" }, { "CrossingLights", "flashing lights" }, { "CrossingGates", "gates" },
			{ "CrossingStopLines", "stop lines" }, { "CrossingMarkings", "approach markings" }, { "CrossingBox", "a yellow box" },
			{ "CrossingTactile", "tactile paving" } } do
			if set[k[1]] == true then
				table.insert(what, k[2])
			end
		end
		return string.format("%s%s across the rails%s. Drag to turn it, scroll to zoom.",
			if set.shownOff then "Level Crossings is off now: as one would be. " else "", tostring(set.CrossingSurface),
			if #what > 0
				then string.format("; %s, %s style", table.concat(what, ", "), tostring(set.CrossingStyle))
				else "; no signs, lights, gates or markings (turn them on below)")
	end,
	focus = function(model: any): (any?, any?)
		return SamplePreview.around(model, function(d: any): boolean
			return math.abs(d.Position.X) < AROUND and math.abs(d.Position.Z) < AROUND and d.Size.Magnitude < 2 * AROUND
		end)
	end,
	yaw = 0.75,
	pitch = 0.42,
	zoom = 0.7,
})
-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
CrossingPreview.KEYS = { "CrossingStyle", "CrossingSurface", "CrossingGateType", "CrossingGatePose" }

return CrossingPreview
