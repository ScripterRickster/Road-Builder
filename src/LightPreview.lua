--[[
	LightPreview: The Traffic Light Preview window (Traffic Lights tab; the window itself, see SamplePreview): the traffic lights the panel's
	settings put at a crossroads, or with a choice the mouse is over in one of KEYS' lists, or in its templates'. The crossroads is a sample
	(see RoadsideSamples), in the road look the panel has: two lanes each way and a turn lane on one road (and bike lanes, with bike signals
	on), a lane each way on the other. The first has green, the other one red, so that both colors are seen as they are in that country. With warning
	signs or bike signals on, it's seen as those who come up to one of them see it.
	show(changes, title, open, fresh) and changed(): see SamplePreview.
]]

local Config = require(script.Parent.Config)
local LightModels = require(script.Parent.LightModels)
local LightParts = require(script.Parent.LightParts)
local RoadsideSamples = require(script.Parent.RoadsideSamples)
local SamplePreview = require(script.Parent.SamplePreview)
local SignalStyles = require(script.Parent.SignalStyles)

-- (what the lights last built say of themselves, for the caption right after)
local said = ""

local ON = { ["Mast Arms"] = "On arms over the road", Posts = "On posts beside the road", ["Span Wires"] = "On wires across the road" }

-- how far round it, and how far up, the crossroads is seen from
local YAW, PITCH = 1.05, 0.36
-- What's best looked at from close by when a choice of one of these is pointed at, or a model of your own (any other: all of the lights).
local ABOUT = {
	LightsWarnStyle = "sign", LightWarningModel = "sign", LightsBikeAt = "bikes", BikeSignalModel = "bikes", LightsTurns = "lights", LightsModels = "lights",
	ArrowLightModel = "lights", TrafficLightModel = "lights",
}
-- (which Models of a set of lights that is; how far aside of straight behind it, to the middle of the road, and how far up it's seen from)
local CLOSE: { [string]: any } = {
	sign = { aside = 0.22, up = 0.1, is = function(m: any): boolean
		return m.Name == "WLight"
	end },
	bikes = { aside = 0.27, up = 0.16, is = function(m: any): boolean
		return m:GetAttribute("bikeSignal") == true
	end },
	lights = { aside = 0.25, up = 0.06, is = function(m: any): boolean
		return m.Name == "Light" and m:GetAttribute("bikeSignal") == nil
	end },
}

-- One of those in sample `model` as whoever comes along the main road sees it (from +x, or where that way has none from -x): the box round it, and how
-- much further round and up than usual that's seen from. nil: there's none.
local function coming(model: any, what: any): (any?, any?, number?, number?)
	for _, from in { 1, -1 } do
		local at, size = SamplePreview.around(model, function(d: any): boolean
			local its, way = false, d.Parent
			while way and way:GetAttribute("Heading") == nil do
				its, way = its or what.is(way), way.Parent
			end
			return its and d.Transparency < 1 and way ~= nil and way:GetAttribute("Heading").X * from < -0.5
		end)
		if at then
			return at, size, from * (math.pi / 2 + what.aside * math.sign(at.Position.Z)) - YAW, what.up - PITCH
		end
	end
	return nil, nil, nil, nil
end

-- Lamp p lit or dark, as a game's script has it (see LightScript): in the colors kept on it (Lit, Dark: a country's), else as it is (theirs: SR
-- Studios' own), else in those plain lamps have.
local function light(p: any, lamp: string, on: boolean, theirs: boolean)
	p.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
	local color = p:GetAttribute(if on then "Lit" else "Dark")
	if typeof(color) == "Color3" then
		p.Color = color
	elseif not theirs then
		p.Color = Config.toColor(LightParts.LAMPS[lamp][if on then 2 else 1])
	end
	for _, d in p:GetDescendants() do
		if d:IsA("Light") and not d:IsA("SpotLight") then
			d.Enabled = on
		end
	end
end
-- Gives the main road in sample `model` green, but its arrows, and has the people who walk along it cross: all of them are built with red lit.
local function green(model: any)
	local mains: { [any]: boolean } = {}
	for _, way in model:GetChildren() do
		local heading = way:GetAttribute("Heading")
		if typeof(heading) == "Vector3" then
			mains[tonumber(way.Name) or way.Name] = math.abs(heading.X) > 0.5
		end
	end
	for _, m in model:GetDescendants() do
		if m.Name == "Light" and m:IsA("Model") and m:GetAttribute("Arrow") == nil then
			local way = m.Parent
			while way ~= model and way:GetAttribute("Heading") == nil do
				way = way.Parent
			end
			for _, p in if way ~= model and mains[tonumber(way.Name) or way.Name] then m:GetDescendants() else {} do
				local lamp = if p:IsA("BasePart") then p:GetAttribute("Lamp") else nil
				if lamp == "Red" or lamp == "Green" then
					light(p, lamp, lamp == "Green", m:GetAttribute("Look") ~= nil)
				end
			end
		elseif m.Name == "PSignal" and mains[m:GetAttribute("Crosses")] == false then
			for name, on in { Walk = true, DWalk = false } do
				local face = m:FindFirstChild(name, true)
				local gui = if face then face:FindFirstChild("Signal") else nil
				if gui and gui:IsA("SurfaceGui") then
					gui.Enabled = on
				end
			end
		end
	end
end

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
		green(model)
		return { model }
	end,
	caption = function(set: any): string
		local lacking = if set.LightsModels ~= "Simple Parts" then LightModels.why() else nil
		if lacking then
			return lacking
		end
		local country = SignalStyles.of(set.LightsModels)
		-- (there's room for two lines: with bike signals or warning signs on, all of them are just counted, in what's said of the lights)
		local walk = if set.LightsBike == true or set.LightsWarn == true then ""
			else string.format(" Pedestrian signals: %s.", if set.LightsWalk ~= true then "none"
				elseif country and not country.people.hand then "red and green person" else string.lower(set.LightsWalkStyle))
		-- (arrows that flash look like any other here)
		local all = if set.LightsTurns == "Flashing Arrow" then (string.gsub(said, "%d+ lights?", "%0 (the arrows flash)", 1)) else said
		return string.format("%s, %.4g studs over it: %s%s.%s Drag to turn it, scroll to zoom.", ON[set.LightsOn] or tostring(set.LightsOn),
			tonumber(set.LightsHeight) or 0, all,
			if set.LightsWarn == true then string.format(" (shown %d studs ahead at most)", RoadsideSamples.AHEAD) else "", walk)
	end,
	focus = function(model: any, changes: any?): (any?, any?, number?, number?)
		-- (one pointed at in a list, with what else that takes; more than that, a template: by what's turned on, as with none)
		local about, count = nil, 0
		for k in changes or {} do
			about, count = about or ABOUT[k], count + 1
		end
		local at, size, turn, tilt = nil, nil, nil, nil
		for _, what in if count > 2 or count == 0 then { "sign", "bikes" } else { about } do
			if not at then
				at, size, turn, tilt = coming(model, CLOSE[what])
				if at and what == "sign" then
					-- (all of it in sight, down to its foot)
					at += Vector3.new(0, 1, 0)
				elseif at and what == "bikes" then
					size *= math.max(1.2, 50 / size.Magnitude)
				end
			end
		end
		if at then
			return at, size, turn, tilt
		end
		return SamplePreview.around(model, function(d: any): boolean
			return d.Transparency < 1 and d:FindFirstAncestor("TrafficLights") ~= nil and d:FindFirstAncestor("WSignals") == nil
		end)
	end,
	yaw = YAW,
	pitch = PITCH,
	zoom = 0.62,
})
-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
LightPreview.KEYS = { "LightsModels", "LightsOn", "LightsTurns", "LightsBikeAt", "LightsWarnStyle" }

return LightPreview
