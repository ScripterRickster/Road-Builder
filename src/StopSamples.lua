--[[
	StopSamples: A stop or a tram line laid on a sample street or track alone, as if nothing else were there, on flat ground at 0:
	for the preview windows (see StopPreview) and the example models (see ModelExamples). The street runs along X, `STREET` studs
	either way.
]]

local Rails = require(script.Parent.Rails)
local RoadContext = require(script.Parent.RoadContext)
local Stops = require(script.Parent.Stops)
local TramRoutes = require(script.Parent.TramRoutes)
local Trams = require(script.Parent.Trams)

local StopSamples: any = {}

local STREET = 80
StopSamples.STREET = STREET

-- What stops and tram lines are laid on (see StopSites.world) where there's nothing but a sample: road (its record) or track
-- (its record); heights as they lie on flat ground at 0.
function StopSamples.world(road: any?, track: any?): any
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
function StopSamples.plain(set: any)
	set.BankedCurves, set.Closed, set.BridgeWhole, set.TunnelWhole, set.Smooth = false, false, false, false, true
	set.DriveOn = if set.DriveOn == "Left" then "Left" else "Right"
	set.WiresAs = "Parts"
end
StopSamples.POINTS = { Vector3.new(-STREET, 0, 0), Vector3.new(STREET, 0, 0) }

-- A tram line along the street of world W, with settings `set`: its record and Model.
function StopSamples.line(W: any, set: any): (any, any)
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
-- Stop `what` in world W at `at`, by its host (an id): its Model and its plan (see StopSites).
function StopSamples.stop(W: any, what: string, host: string, at: any, set: any): (any, any)
	local rec: any = { id = "RoadBuilderPreviewStop", kind = "stop", name = what, host = host, points = { at }, settings = Stops.settings(what, set) }
	local model, why, plan = Stops.build(rec, W)
	if not model then
		error(tostring(why), 0)
	end
	return model, plan
end

return StopSamples
