--[[
	SignPreview: The Road Sign Preview window (Road Signs tab; the window itself, see SamplePreview): the kind of sign the panel has picked, as
	its settings make one, or with a choice the mouse is over in one of KEYS' lists, or in its templates', close up beside a short piece of
	road as the panel has it, seen as the traffic it's for comes up to it (see RoadsideSamples). show(changes, title, open, fresh) and
	changed(): see SamplePreview.
]]

local CameraParts = require(script.Parent.CameraParts)
local Mirror = require(script.Parent.Mirror)
local RoadsideSamples = require(script.Parent.RoadsideSamples)
local SamplePreview = require(script.Parent.SamplePreview)
local StopSamples = require(script.Parent.StopSamples)

local LONG = 45

local SignPreview = SamplePreview.new({
	id = "RoadBuilderSignPreview",
	title = "Road Sign Preview",
	default = "Your Road Sign",
	points = { Vector3.new(-LONG, 0, 0), Vector3.new(LONG, 0, 0) },
	ground = Vector3.new(320, 1, 320),
	models = {},
	adjust = function(set: any)
		StopSamples.plain(set)
		-- (nothing works in a window: no script for it; and what stands far before a camera stands right by it, to be seen)
		set.ReminderWorking = false
		set.CameraAhead = if (tonumber(set.CameraAhead) or 0) > 0 then 9 else 0
	end,
	extra = function(set: any, target: any, built: { any }): { any }
		-- (on the side the traffic going along +x keeps to)
		local at = Vector3.new(0, 0, Mirror.hand(set) * ((tonumber(set.Width) or 24) / 2 + 2))
		return { (RoadsideSamples.sign(RoadsideSamples.world({ [target.id] = target }, built), set.SignKind, target.id, at, set)) }
	end,
	caption = function(set: any): string
		if set.SignKind == "Speed Camera" then
			local lacking = if set.CameraModels ~= "Simple Parts" then CameraParts.why() else nil
			if lacking then
				return lacking
			end
			return string.format("Speed Camera, %s: %.4g from the road.%s Drag to turn it, scroll to zoom.", tostring(set.CameraModels), tonumber(set.SignGap) or 0,
				if (tonumber(set.CameraAhead) or 0) > 0 then string.format(" Its warning sign stands %.4g before it.", set.CameraAhead) else "")
		end
		return string.format("%s, %s style: %.4g studs across, its lower edge %.4g up, %.4g from the road. Drag to turn it, scroll to zoom.",
			tostring(set.SignKind), tostring(set.SignStyle), tonumber(set.SignSize) or 0, tonumber(set.SignHeight) or 0, tonumber(set.SignGap) or 0)
	end,
	focus = function(model: any): (any?, any?, number?)
		local at, size = SamplePreview.around(model, function(d: any): boolean
			return d.Transparency < 1 and d:FindFirstAncestor("RoadSign") ~= nil
		end)
		-- (one that stands along the road: seen from across that)
		local sign = model:FindFirstChild("RoadSign", true)
		local along = at and sign and sign:GetAttribute("RoadBuilderSign") == "One Way Sign"
		return at, size, if along then (if at.Position.Z > 0 then -0.8 else 1.55) else nil
	end,
	least = 4,
	yaw = -1.95,
	pitch = 0.16,
	zoom = 1.35,
})
-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
SignPreview.KEYS = { "SignKind", "SignStyle", "SignPost", "CameraModels", "CameraWays" }

return SignPreview
