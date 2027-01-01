--[[
	ModelExamples: The example models of Insert Example (the Your Own Models sections: see ModelFields), one for each piece a
	model of your own can take the place of (see OwnModels): the built-in one as the panel's settings make it, in plain parts to
	change, or to take as the measure for one of your own. Used as it is, it comes out where the built-in one does: its pivot is
	where that stands (RoadPivot). Its Guide folder (left out of what's built with it: RoadMode = Ignore) has an arrow the way it
	faces and labels saying what matters in it.
]]

local Config = require(script.Parent.Config)
local CrossingGear = require(script.Parent.CrossingGear)
local Examples = require(script.Parent.Examples)
local Furniture = require(script.Parent.Furniture)
local OwnModels = require(script.Parent.OwnModels)
local Rails = require(script.Parent.Rails)
local RoadData = require(script.Parent.RoadData)
local RoadsideSamples = require(script.Parent.RoadsideSamples)
local StopParts = require(script.Parent.StopParts)
local Stops = require(script.Parent.Stops)
local StopSamples = require(script.Parent.StopSamples)
local Switches = require(script.Parent.Switches)
local TemplateAnalysis = require(script.Parent.TemplateAnalysis)
local Templates = require(script.Parent.Templates)
local Trackside = require(script.Parent.Trackside)
local Wires = require(script.Parent.Wires)

local DEFAULTS = Config.DEFAULTS
local LIGHTS = Config.LIGHTS
local RAIL = Config.RAIL
local S = Config.S
local SIGNS = Config.SIGNS
local PanelParts = Examples.PanelParts
local kit, lettering = CrossingGear.kit, CrossingGear.lettering

local ModelExamples: any = {}

local METAL, PLASTIC, CONCRETE, GLASS = Enum.Material.Metal, Enum.Material.SmoothPlastic, Enum.Material.Concrete, Enum.Material.Glass
local STEEL, GREY, WHITE = { 150, 153, 156 }, { 165, 163, 157 }, { 240, 240, 237 }
-- (a stop's frame, x to its front, with that front to -z)
local TOWARD = CFrame.Angles(0, math.pi / 2, 0)

-- The panel's settings, every piece the built-in one, the rest of a road's or a track's its defaults (own: the lists of
-- settings that stay the panel's).
local function plainSettings(own: { { string } }): any
	local out = {}
	for k, v in DEFAULTS do
		out[k] = v
	end
	for _, list in own do
		for _, k in list do
			out[k] = S[k]
		end
	end
	for _, info in RAIL.MODELS do
		out[info.key] = ""
	end
	StopSamples.plain(out)
	out.DriveOn = "Right"
	for _, k in Config.OTHER_PIECE_KEYS do
		out[k] = "Part"
	end
	return out
end

-- What's in `from` into `to`; `from` goes.
local function pour(from: any, to: any)
	for _, c in from:GetChildren() do
		c.Parent = to
	end
	from:Destroy()
end

-- A stop, all of it, as the panel has one of kind `what`: its Model, and its plan.
local function stopSample(what: string, set: any): (any, any)
	local target: any = { id = "RoadBuilderExample", points = table.clone(StopSamples.POINTS), settings = set }
	if what == "Station" then
		local half = set.StationLength / 2 + 44
		target.points, target.track = { Vector3.new(-half, 0, 0), Vector3.new(half, 0, 0) }, true
		return StopSamples.stop(StopSamples.world(nil, target), what, target.id, Vector3.new(0, 0, 0.5), set)
	end
	local W = StopSamples.world(target, nil)
	local host = target.id
	if what == "Tram Stop" then
		local line, tracks = StopSamples.line(W, set)
		tracks:Destroy()
		host = line.id
	end
	return StopSamples.stop(W, what, host, Vector3.new(0, 0, if what == "Bus Stop" then set.Width / 2 + 2 else 1), set)
end

-- Each kind's: make(model, set) builds it into model (its front to -z, set: the settings, in force) and returns where its pivot
-- is; keys: the settings it takes from the panel; tune(set) (optional): what it sets of them first; faces: what its front faces;
-- notes: { text, x, y, z (where from), up }.
local MAKERS: { [string]: any } = {}

MAKERS.BusStop = {
	keys = { RAIL.BUS_STOP_KEYS }, faces = "the road",
	tune = function(set: any)
		set.RightSidewalk, set.SidewalkWidth, set.BusStopMarking, set.BusStopName = true, 10, "None", "{name}"
	end,
	make = function(model: any, set: any): any
		local built, plan = stopSample("Bus Stop", set)
		pour(built.StopFurniture, model)
		built:Destroy()
		return CFrame.new(0, DEFAULTS.HeightOffset + DEFAULTS.CurbHeight, plan.edge + 0.5)
	end,
	notes = {
		{ "All of it is built at once wherever a bus stop goes, this side by the curb. It stands on the sidewalk, or on the ground beside a "
			.. "road without one", 0, 0, 0, 4 },
		{ "{name} in a TextLabel shows the stop's own name", 0, 9, 1, 3 },
	},
}
MAKERS.TramStop = {
	keys = { RAIL.TRAM_STOP_KEYS, { "TramGauge" } }, faces = "the track",
	tune = function(set: any)
		set.Width, set.LanesPerDirection, set.TramTracks, set.TramPosition = 64, 2, "Two Tracks", "Inner Lanes"
		set.TramStopSides, set.TramStopName = "Clicked Side", "{name}"
	end,
	make = function(model: any, set: any): any
		local built, plan = stopSample("Tram Stop", set)
		pour(built.StopFurniture, model)
		pour(built, model)
		return CFrame.new(0, DEFAULTS.HeightOffset, plan.platforms[1].x0)
	end,
	notes = {
		{ "All of it is built at once, one for each direction, this edge as near the track as trams leave it. It stands on the road", 0, 1, 0, 5 },
		{ "{name} in a TextLabel shows the stop's own name", 0, 9, 4, 3 },
	},
}
MAKERS.Station = {
	keys = { RAIL.STATION_KEYS }, faces = "the track",
	tune = function(set: any)
		set.StationSides, set.StationLength, set.StationName = "Right Side", math.clamp(set.StationLength, 30, 160), "{name}"
	end,
	make = function(model: any, set: any): any
		local built, plan = stopSample("Station", set)
		pour(built.StopFurniture, model)
		pour(built, model)
		return CFrame.new(0, DEFAULTS.HeightOffset - 0.05, plan.platforms[1].x0)
	end,
	notes = {
		{ "All of it is built at once beside a track (one each side, with Platforms: Both Sides), this edge as near it as trains leave it. It "
			.. "stands on the ground the track lies on", 0, 4, 0, 5 },
		{ "Parts that reach down to its lowest point go on down to the ground, where that's lower", -20, 1, 0, 3 },
		{ "{name} in a TextLabel shows the station's own name", 20, 9, 8, 4 },
	},
}
MAKERS.Platform = {
	keys = { RAIL.STATION_KEYS }, faces = "along the platform",
	make = function(model: any, set: any): any
		local p = {
			x0 = 0, x1 = math.max(set.StationWidth, 3), line = { Vector3.new(0, 0, 12), Vector3.new(0, 0, -12) }, down = set.StationHeight + 2,
			ends = { start = { kind = "None" }, finish = { kind = "None" } },
		}
		Stops.platform(model, p, StopParts.look(set), set.StationEdge, false, false)
		return CFrame.identity
	end,
	notes = {
		{ "Its left side is the edge by the track, looking along the arrow (at its pivot)", 0, 0, 6, 3 },
		{ "Parts as long as the piece (24 studs) are stretched along the platform; shorter ones, and Models in it, repeat", 5, 0, 0, 6 },
		{ "The widest part's top is the floor: shelters and benches stand on it. The lowest parts go down to the ground", 10, 0, -6, 9 },
	},
}
MAKERS.Roof = {
	keys = { RAIL.STATION_KEYS }, faces = "along the platform",
	make = function(model: any, set: any): any
		local look = StopParts.look(set)
		local w = math.max(set.StationWidth, 5)
		local high = 11.5
		local K = kit(model, CFrame.identity)
		local x0, x1 = -w / 2 + 1, w / 2 + 0.3
		K.block("RoofPanel", (x0 + x1) / 2, high + 0.17, 0, x1 - x0, 0.35, 24, look.roof, METAL)
		K.block("RoofEdge", x0 - 0.06, high + 0.12, 0, 0.12, 0.75, 24, look.frame, METAL)
		K.block("RoofEdge", x1 + 0.06, high + 0.12, 0, 0.12, 0.75, 24, look.frame, METAL)
		-- (a post with its beam, as one: a Model repeats whole)
		local post = Instance.new("Model")
		post.Name = "Post"
		local P = kit(post, CFrame.identity)
		local x = w / 2 - math.min(w * 0.3, 4)
		P.rod("RoofPost", x, high / 2, 0, 0.6, high, look.frame, METAL)
		P.block("RoofBeam", 0, high - 0.2, 0, w - 2.2, 0.4, 0.4, look.frame, METAL)
		post.WorldPivot = CFrame.new(x, 0, 0)
		post.Parent = model
		StopParts.light(K, look, 0, high - 0.15, 6, 0.7, 5)
		return CFrame.identity
	end,
	notes = {
		{ "Its pivot is on the platform's floor, in its middle; the track is on its left, looking along the arrow", 0, 0, 0, 4 },
		{ "Parts as long as the piece (24 studs) are stretched along the platform", -3, 12, 8, 4 },
		{ "The post is a Model: it repeats, every 24 studs (its RoadSpacing attribute to change)", 3, 11, 0, 7 },
	},
}
MAKERS.Building = {
	keys = { RAIL.STATION_KEYS }, faces = "the platform",
	make = function(model: any, set: any): any
		local look = StopParts.look(set)
		local BRICK, TRIM, DARK = { 146, 96, 78 }, { 226, 222, 210 }, { 58, 62, 68 }
		local K = kit(model, CFrame.identity)
		local w, d, h = 26, 12, 9
		-- (its walls, the front one open for a door, windows in the rest)
		K.block("Wall", 0, h / 2, d - 0.3, w, h, 0.6, BRICK, Enum.Material.Brick)
		for _, e in { -1, 1 } do
			K.block("Wall", e * (w / 2 - 0.3), h / 2, d / 2, 0.6, h, d - 1.2, BRICK, Enum.Material.Brick)
			K.block("Wall", e * (w / 4 + 1), 1.4, 0.3, w / 2 - 2, 2.8, 0.6, BRICK, Enum.Material.Brick)
			K.block("Wall", e * (w / 4 + 1), 8, 0.3, w / 2 - 2, 2, 0.6, BRICK, Enum.Material.Brick)
			K.block("Wall", e * (w / 2 - 0.6), 4.9, 0.3, 1.2, 4.2, 0.6, BRICK, Enum.Material.Brick)
			K.block("Wall", e * 2.6, 4.9, 0.3, 1.2, 4.2, 0.6, BRICK, Enum.Material.Brick)
			local pane = K.block("Window", e * 7.5, 4.9, 0.3, 8.6, 4.2, 0.2, look.wall, GLASS)
			pane.Transparency = 0.5
			K.block("WindowSill", e * 7.5, 2.9, 0, 9, 0.24, 0.9, TRIM, CONCRETE)
		end
		K.block("Wall", 0, 8.2, 0.3, 4, 1.6, 0.6, BRICK, Enum.Material.Brick)
		K.block("Doorway", 0, 7.3, 0.1, 4.6, 0.3, 0.9, TRIM, CONCRETE)
		K.block("Floor", 0, 0.05, d / 2, w - 1.2, 0.1, d - 1.2, { 120, 116, 108 }, Enum.Material.Slate)
		-- (its roof, out over the platform a little)
		K.block("Roof", 0, h + 0.2, d / 2 - 0.4, w + 1.6, 0.4, d + 2.4, DARK, METAL)
		K.block("Roof", 0, h + 0.65, d / 2, w - 1, 0.5, d - 1, DARK, METAL)
		lettering(K.block("StationSign", 0, h - 0.55, -0.15, 12, 1.5, 0.2, look.sign, PLASTIC), "{name}", WHITE)
		StopParts.light(K, look, 0, h - 0.1, d / 2, 4, 0.6)
		return CFrame.identity
	end,
	notes = {
		{ "It stands behind the platform, this side to it, level with its floor (on a base down to the ground)", 0, 0, 0, 13 },
		{ "{name} in a TextLabel shows the station's own name", 4, 9, 0, 4 },
	},
}

-- (one built with a stop's own frame, x to the front)
local function furniture(keys: any, faces: string, build: (any, any, any) -> (), notes: any): any
	return {
		keys = keys, faces = faces, notes = notes,
		make = function(model: any, set: any): any
			build(kit(model, TOWARD), StopParts.look(set), set)
			return CFrame.identity
		end,
	}
end
MAKERS.Shelter = furniture({ RAIL.BUS_STOP_KEYS }, "the road or the track", function(K: any, look: any, set: any)
	StopParts.shelter(K, look, math.max(set.StopShelterLength, 5), 5, true, "{name}")
end, {
	{ "Used at bus stops, tram stops and on station platforms. It stands on its lowest point; all it covers goes in the middle of its place", 0, 9, 0, 4 },
	{ "{name} in a TextLabel shows the stop's own name", 4, 9, -3, 2 },
})
MAKERS.Bench = furniture({ RAIL.BUS_STOP_KEYS }, "the road or the track", function(K: any, look: any)
	StopParts.bench(K, look, 0, 0, 5)
end, { { "On platforms and at bus stops, and inside the built-in shelters", 0, 3, 0, 2 } })
MAKERS.Light = furniture({ RAIL.STATION_KEYS }, "the track", function(K: any, look: any)
	StopParts.lamp(K, look, 0, 0, 12)
end, { { "Along station platforms, with its foot at its pivot. A light in it (PointLight, ...) comes with it", 0, 12, 0, 3 } })
MAKERS.NameBoard = furniture({ RAIL.STATION_KEYS }, "the track", function(K: any, look: any)
	StopParts.board(K, look, 0, 0, "{name}")
end, { { "{name} in a TextLabel shows the station's own name ({NAME}: in capitals), on both its faces here", 0, 8.2, 0, 3 } })
MAKERS.StopSign = {
	keys = { RAIL.BUS_STOP_KEYS }, faces = "the bus or tram coming",
	tune = function(set: any)
		set.StopSign = if set.StopSign == "None" then "Flag" else set.StopSign
	end,
	make = function(model: any, set: any): any
		local K = kit(model, CFrame.identity)
		StopParts.sign(K, StopParts.look(set), 0, 0, "BUS", "{name}", 1)
		return CFrame.identity
	end,
	notes = {
		{ "At bus stops and tram stops, its foot at its pivot. Seen from the front, the road is on its left (driving on the right)", 0, 9.4, 0, 3 },
		{ "{name} in a TextLabel shows the stop's own name", -1, 6, 0, 1 },
	},
}

MAKERS.Track = {
	keys = { RAIL.TRACK_KEYS }, faces = "along the track",
	tune = function(set: any)
		set.TrackCount = 1
	end,
	make = function(model: any, set: any): any
		local L = Rails.layout()
		local every = math.max(set.TrackSleeperSpacing, 0.5)
		local n = math.max(math.round(12 / every), 1)
		local long = if L.sleeper then n * every else 12
		local line = { Vector3.new(0, 0, long / 2), Vector3.new(0, 0, -long / 2) }
		local strips = {}
		for _, st in L.strips do
			table.insert(strips, Rails.strip(table.unpack(st)))
		end
		for _, sl in L.slopes do
			table.insert(strips, Rails.slopeStrip(sl))
		end
		Rails.sweep(model, line, false, strips)
		for _, e in { -1, 1 } do
			local x = e * (L.gauge + L.rw) / 2
			Rails.sweep(model, { line[1] + Vector3.new(x, 0, 0), line[2] + Vector3.new(x, 0, 0) }, false, Rails.railStrips(L))
		end
		for i = 1, if L.sleeper then n else 0 do
			local p = Rails.part("Sleeper", "TrackSleeper")
			p.Size = Vector3.new(L.sleeper.length, L.sleeper.height, L.sleeper.width)
			p.CFrame = CFrame.new(0, L.sleeper.top - L.sleeper.height / 2, long / 2 - (i - 0.5) * every)
			p.Parent = model
		end
		return CFrame.identity
	end,
	notes = {
		{ "Rail: the parts named Rail are its rails. How far apart and how high they are decides the gauge, and what crossings pave up to", 2.7, 1.8, 3, 3 },
		{ "Parts as long as the piece are stretched along the track; shorter ones (sleepers), and Models in it, repeat every length of it", -2, 1.2, 0, 7 },
		{ "Its pivot: the middle between the rails, at the height of the ground", 0, 0, -2, 11 },
	},
}
MAKERS.SwitchGear = {
	keys = { RAIL.TRACK_KEYS }, faces = "the track",
	tune = function(set: any)
		set.TrackCount, set.TrackBanked = 1, false
	end,
	make = function(model: any, set: any): any
		local H = Rails.trackContext({ points = { Vector3.new(-30, 0, 0), Vector3.new(30, 0, 0) }, settings = set })
		local holder = Instance.new("Model")
		Switches.gear(holder, {
			H = H, side = -1, w = { x = 0, k = 1, s = 30, dir = 1 },
			onH = function(d: number): number
				return 30 + d
			end,
		}, if set.TrackSwitchGear == "None" then "Motor" else set.TrackSwitchGear)
		-- (its rods to the blades are always built)
		for _, p in holder:GetDescendants() do
			if p.Name == "SwitchRod" then
				p:Destroy()
			end
		end
		local gear = holder.SwitchGear
		local at, size = gear:GetBoundingBox()
		local move = CFrame.new(-at.Position.X, -(at.Position.Y - size.Y / 2), -(at.Position.Z - size.Z / 2))
		for _, p in gear:GetChildren() do
			p.CFrame = move * p.CFrame
		end
		pour(gear, model)
		holder:Destroy()
		return CFrame.identity
	end,
	notes = { { "It stands beside the switch, on the bed, this side to the track. The rods to the blades are built by themselves", 0, 1, 0, 2 } },
}
MAKERS.Mast = {
	keys = { RAIL.WIRE_KEYS }, faces = "the track",
	make = function(model: any, set: any): any
		local K = Wires.kit(model, set)
		local high = 1.9 + set.WireHeight + (if set.WireCatenary then Wires.SYSTEM else 0) + 1
		Wires.mast(K, Vector3.zero, Vector3.zAxis, 0, high, true)
		return CFrame.identity
	end,
	notes = {
		{ "It stands beside the track. Where it's lower than its wires need, what stands through its middle is made longer", 0, 12, 0, 4 },
		{ "The arms to the wires are built by themselves", 0, 20, 0, 2 },
	},
}
MAKERS.Signal = {
	keys = { RAIL.SIGNAL_KEYS }, faces = "the driver",
	make = function(model: any, set: any): any
		local built = Trackside.signal(nil, set.SignalStyle, Vector3.zero, 0, Vector3.zAxis, set.SignalHeight + 1.92, "Red", Trackside.hand(set) > 0, "{number}", true)
		for _, p in built:GetDescendants() do
			local aspect = p:GetAttribute("Aspect")
			if aspect then
				p.Name = aspect
			end
		end
		pour(built, model)
		return CFrame.identity
	end,
	notes = {
		{ "Lamps: the parts named Red, Yellow and Green take that color, lit or dark, and any light in them goes on and off with them", 0, 14, 0, 4 },
		{ "A semaphore: a Model (or part) named Arm turns up from level about its pivot", 0, 9, 0, 3 },
	},
}
MAKERS.BufferStop = {
	keys = { RAIL.TRACK_KEYS, RAIL.BUFFER_KEYS }, faces = "the train",
	make = function(model: any, set: any): any
		local L = Rails.layout()
		local low = L.top - L.lift
		local kind = if set.BufferStops == "None" then "Steel Frame" else set.BufferStops
		Trackside.BUFFERS[kind](kit(model, CFrame.new(0, low, 0)), (L.gauge + L.rw) / 2, low)
		return CFrame.identity
	end,
	notes = { { "Its pivot is at the very end of the track, in its middle, on its bed (the rails stand over that)", 0, 0, 0, 5 } },
}
MAKERS.CrossingSign = {
	keys = { RAIL.CROSSING_KEYS }, faces = "the traffic",
	make = function(model: any, set: any): any
		local style = CrossingGear.STYLES[set.CrossingStyle] or CrossingGear.STYLES["United States"]
		local K = kit(model, CFrame.identity)
		local post = style.post
		K.block("Footing", 0, -0.4, 0, 1.5, 1.24, 1.5, GREY, CONCRETE)
		K.rod("SignalPost", 0, post.high / 2, 0, post.thick, post.high, post.color, METAL)
		style.cross(K, 0, 1)
		style.lights(K, 0, false)
		for _, p in model:GetDescendants() do
			local kind = p:GetAttribute("Lamp")
			if kind then
				p.Name = if kind == "Amber" then "Amber" else "Red" .. tostring(p:GetAttribute("Phase"))
			end
		end
		return CFrame.identity
	end,
	notes = {
		{ "Built with Warning Signs or Flashing Lights on. Red1 and Red2 flash in turn, Amber lights first; a light in one goes with it", 0, 9, 0, 6 },
		{ "Parts that reach down to its lowest point go on down to the ground, where that's lower", 0, 0.3, 0, 2 },
	},
}
MAKERS.Gate = {
	keys = { RAIL.CROSSING_KEYS }, faces = "the traffic",
	make = function(model: any, set: any): any
		local style = CrossingGear.STYLES[set.CrossingStyle] or CrossingGear.STYLES["United States"]
		local holder = Instance.new("Model")
		CrossingGear.gate(holder, CFrame.identity, style, 14, true)
		local gate = holder.Gate
		for _, p in gate:GetDescendants() do
			local kind = p:GetAttribute("Lamp")
			if kind then
				p.Name = "Red" .. tostring(p:GetAttribute("Phase"))
			end
		end
		gate.PrimaryPart = nil
		pour(gate, model)
		holder:Destroy()
		kit(model, CFrame.identity).block("Footing", 0, -0.4, 0, 2, 1.24, 2, GREY, CONCRETE)
		return CFrame.identity
	end,
	notes = {
		{ "Arm: a Model (or part) with this name is what moves. Make it lowered, reaching out over the road; it's made as long as the road asks for",
			9, 4, 0, 4 },
		{ "It turns up about the Arm's own pivot", 0, 4, 0, 2 },
	},
}
MAKERS.AheadSign = {
	keys = { RAIL.CROSSING_KEYS }, faces = "the traffic",
	make = function(model: any, set: any): any
		local style = CrossingGear.STYLES[set.CrossingStyle] or CrossingGear.STYLES["United States"]
		local K = kit(model, CFrame.identity)
		K.block("Footing", 0, -0.4, 0, 1.2, 1.24, 1.2, GREY, CONCRETE)
		K.rod("SignPost", 0, 4.45, 0, 0.32, 8.9, STEEL, METAL)
		style.ahead(K)
		return CFrame.identity
	end,
	notes = { { "Built on the way up to a crossing, with Warning Signs on", 0, 9, 0, 3 } },
}
MAKERS.TramPole = {
	keys = { RAIL.TRAM_KEYS }, faces = "the tracks",
	make = function(model: any, set: any): any
		Wires.pole(Wires.kit(model, set), Vector3.zero, 0, set.TramWireHeight + 2.5, set.TramPoleStyle)
		return CFrame.identity
	end,
	notes = {
		{ "It stands beside the street (or between the tracks). Where it's lower than its wires need, what stands through its middle is made longer", 0, 12, 0, 4 },
		{ "The wires, and the arms to them, are built by themselves", 0, 20, 0, 2 },
	},
}

-- What stands at a crossroads or beside a road (see RoadsideSamples), what it's made of moved so that `at` (its spot, its front to -z) is where
-- the example's pivot goes; what shows nothing (a box a script looks in) left out.
local function settle(from: any, at: any, model: any): any
	for _, d in from:GetDescendants() do
		-- (a clear part may have a picture on it: a sign's face)
		if d:IsA("BasePart") and d.Transparency >= 1 and not (d:FindFirstChildWhichIsA("SurfaceGui") or d:FindFirstChildWhichIsA("Decal")) then
			d:Destroy()
		end
	end
	from.PrimaryPart = nil
	from:PivotTo(at:Inverse() * from:GetPivot())
	pour(from, model)
	return CFrame.identity
end
-- Which way part of a set of traffic lights faces, level: as what shows on it does (a SurfaceGui: what lights up first), or toward the traffic
-- of its way in.
local function facing(one: any): any
	local gui = one:FindFirstChild("Signal", true)
	gui = if gui and gui:IsA("SurfaceGui") then gui else one:FindFirstChildWhichIsA("SurfaceGui", true)
	local look = if gui and gui.Parent:IsA("BasePart")
		then gui.Parent.CFrame:VectorToWorldSpace(Vector3.FromNormalId(gui.Face))
		else one:GetPivot().LookVector
	local m = one.Parent
	while not gui and m do
		local heading = m:GetAttribute("Heading")
		if typeof(heading) == "Vector3" then
			look = -heading
			break
		end
		m = m.Parent
	end
	local flat = Vector3.new(look.X, 0, look.Z)
	return if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, -1)
end
-- One of what a set of traffic lights has, the first `is` picks of those at the sample crossroads, standing on its lowest point (footed: as it stands
-- there, its foot sunk in the ground, the middle of that on its spot, not that of all of it); where there's none, one as `plain` makes it. (is:
-- told each Model there.)
local function light(faces: string, tune: (any) -> (), is: (any) -> boolean, plain: (any) -> (), notes: any, footed: boolean?): any
	return {
		keys = { LIGHTS.KEYS }, faces = faces, notes = notes,
		tune = function(set: any)
			-- (before the roads: bike signals take bike lanes)
			tune(set)
			RoadsideSamples.main(set)
			set.LightsWorking = false
		end,
		make = function(model: any, set: any): any
			local built = RoadsideSamples.lights(RoadsideSamples.crossroads(set), set)
			local one: any = nil
			for _, d in built:GetDescendants() do
				one = one or if d:IsA("Model") and is(d) then d else nil
			end
			if not one then
				built:Destroy()
				plain(kit(model, CFrame.identity))
				return CFrame.identity
			end
			local turn = CFrame.lookAt(Vector3.zero, facing(one))
			-- (the box round those of its parts that reach lower than `low`)
			local function box(low: number): (any, any)
				local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
				for _, p in one:GetDescendants() do
					if p:IsA("BasePart") and p.Transparency < 1 then
						local a, b = TemplateAnalysis.bounds(turn:Inverse() * p.CFrame, p.Size)
						if a.Y < low then
							lo, hi = lo:Min(a), hi:Max(b)
						end
					end
				end
				return lo, hi
			end
			local lo, hi = box(math.huge)
			local y = lo.Y
			if footed then
				-- (its own pivot is at what it stands on)
				lo, hi = box(lo.Y + 0.3)
				y = one:GetPivot().Position.Y
			end
			one.Parent = nil
			built:Destroy()
			-- (one of SR Studios' stays known as one: its lamps keep their colors, see LightScript)
			model:SetAttribute("Look", one:GetAttribute("Look"))
			model:SetAttribute("EndsDark", one:GetAttribute("EndsDark"))
			return settle(one, turn * CFrame.new((lo.X + hi.X) / 2, y, (lo.Z + hi.Z) / 2), model)
		end,
	}
end
local HOUSING, DARK = { 71, 71, 71 }, { 34, 35, 37 }
local LAMPS = { { "red", "Red", { 92, 24, 22 } }, { "yellow", "Yellow", { 96, 76, 20 } }, { "green", "Green", { 18, 72, 48 } } }
local function lamps(green: string): (any) -> ()
	return function(K: any)
		K.block("LightBackplate", 0, 2.1, 0.32, 2.2, 4.2, 0.1, DARK)
		K.block("LightHousing", 0, 2.1, 0, 1.3, 3.7, 0.6, HOUSING)
		for i, lamp in LAMPS do
			local p = K.disc(if i == 3 then green else lamp[1], 0, 4.5 - 1.2 * i, -0.33, 0.94, 0.1, lamp[3])
			p:SetAttribute("Lamp", lamp[2])
			p.CanCollide = false
		end
	end
end
local LAMP_NOTES = {
	{ "Its lamps light up by their names: the parts named red, yellow and green here. A light in one (PointLight, ...) goes on and off with it", 0, 4, 0, 4 },
	{ "It hangs with its lowest point Height Over Road over the road. What holds it is built by itself", 0, 0, 0, 3 },
}
MAKERS.TrafficLight = light("the cars that wait", function() end, function(m: any): boolean
	return m.Name == "Light" and m:GetAttribute("Arrow") == nil and m:GetAttribute("bikeSignal") == nil
end, lamps("green"), LAMP_NOTES)
MAKERS.ArrowLight = light("the cars that wait", function(set: any)
	set.LightsTurns = if set.LightsTurns == "Give Way" then "Automatic" else set.LightsTurns
end, function(m: any): boolean
	return m.Name == "Light" and m:GetAttribute("Arrow") ~= nil
end, lamps("lgreen"), {
	{ "Its lamps light up by their names: the parts named red, yellow and lgreen (rgreen for a right turn). A light in one goes on and off with it",
		0, 4, 0, 4 },
	LAMP_NOTES[2],
})
MAKERS.WalkSignal = light("whoever waits to cross", function(set: any)
	set.LightsWalk = true
end, function(m: any): boolean
	return m.Name == "PSignal"
end, function(K: any)
	K.block("WalkHousing", 0, 1, 0, 1.7, 2, 0.6, HOUSING)
	for i, name in { "DWalk", "Walk" } do
		lettering(K.block(name, 0, 2.4 - 0.95 * i, -0.32, 1.4, 0.8, 0.08, DARK), if i == 1 then "STOP" else "WALK", WHITE)
	end
end, {
	{ "What lights up are the parts named Walk and DWalk (don't walk)", 0, 2, 0, 3 },
	{ "It hangs on a pole beside the crosswalk, which is built by itself", 0, 0, 0, 2 },
})
MAKERS.BikeSignal = light("the bikes that wait", function(set: any)
	set.LightsBike = true
end, function(m: any): boolean
	return m.Name == "Light" and m:GetAttribute("bikeSignal") == true
end, lamps("green"), {
	{ "Its lamps light up by their names: the parts named red, yellow and green, as many of each as you like. A light in one goes on and off "
		.. "with it", 0, 3, 0, 4 },
	{ "Built with Bike Signals on, where a road has a bike lane. What holds it is built by itself", 0, 0, 0, 3 },
})
MAKERS.LightWarning = light("the cars that come", function(set: any)
	set.LightsWarn = true
end, function(m: any): boolean
	return m.Name == "WLight"
end, function(K: any)
	local YELLOW = { 246, 190, 20 }
	K.rod("LightPole", 0, 5.9, 0, 0.3, 11.8, STEEL, METAL)
	local face = K.block("SignFace", 0, 8.7, -0.2, 2.7, 2.7, 0.1, YELLOW)
	face.CFrame *= CFrame.Angles(0, 0, math.pi / 4)
	lettering(K.block("SignPlate", 0, 6, -0.2, 2.6, 1.3, 0.1, YELLOW), "PREPARE TO STOP WHEN FLASHING", DARK)
	local lamp = K.disc("Flasher", 0, 11.3, -0.25, 1, 0.2, { 92, 58, 12 })
	lamp:SetAttribute("Lamp", "Amber")
end, {
	{ "What flashes while the lights are red are the parts named Flasher. A light in one (PointLight, ...) goes on and off with it", 0, 12, 0, 4 },
	{ "Built with Warning Signs Ahead on: all of it at once, beside the road, its foot a little way into the ground", 0, 0, 0, 3 },
}, true)
MAKERS.LightBox = light("the road", function(set: any)
	set.LightsBox = true
end, function(m: any): boolean
	return m.Name == "CBox"
end, function(K: any)
	K.block("ControlBoxBase", 0, 0.2, 0, 3, 0.4, 2, GREY, CONCRETE)
	K.block("ControlBox", 0, 2.5, 0, 2.6, 4.2, 1.6, STEEL, METAL)
end, { { "It stands on the ground beside the road, at a corner of the intersection", 0, 3, 0, 3 } })

-- (each kind of road sign's, all of it: the built-in one as the panel has it)
for kind, what in {
	RoadStopSign = "Stop Sign", RoadYieldSign = "Yield Sign", RoadSpeedSign = "Speed Limit Sign", RoadReminderSign = "Speed Reminder Sign",
	RoadSpeedCamera = "Speed Camera", RoadNoEntrySign = "Do Not Enter Sign", RoadOneWaySign = "One Way Sign",
} do
	local camera = what == "Speed Camera"
	MAKERS[kind] = {
		keys = { SIGNS.keysOf(what) }, faces = if camera then "the cars it watches" else "the cars that are to read it",
		tune = function(set: any)
			set.SignBothSides, set.ReminderWorking, set.CameraAhead = false, false, 0
		end,
		make = function(model: any, set: any): any
			local road = { id = "RoadBuilderExample", points = table.clone(StopSamples.POINTS), settings = RAIL.forRoad(set) }
			local built, at = RoadsideSamples.sign(RoadsideSamples.world({ [road.id] = road }), what, road.id, Vector3.new(0, 0, set.Width / 2 + 2), set)
			-- (those cars come along +x)
			local foot = Vector3.new(at.X, 0, at.Z)
			return settle(built, CFrame.lookAt(foot, foot - Vector3.xAxis), model)
		end,
		notes = {
			{ "All of it is built at once beside a road, standing on its lowest point", 0, 0, 0, 3 },
			if camera
				then { "What flashes is the part named SCStrobe: the SurfaceGui and the light in it go on for a moment", 0, 20, 0, 3 }
				else { "How far it is from the road is Distance From Road. Sign Size and Sign Height don't change a model of your own", 0, 20, 0, 3 },
		},
	}
end

-- (each piece of street furniture)
for what, info in Furniture.INFO do
	MAKERS[info.own] = {
		keys = { Config.STREET.KEYS[what] }, faces = "the road",
		make = function(model: any, set: any): any
			Furniture.build(model, what, CFrame.identity, set, { 0, 0 }, 0)
			return CFrame.identity
		end,
		notes = {
			{ "It stands with its foot at its pivot, How Far From The Curb out from the road" .. (if what == "Tree" then ", each one turned another way"
				elseif what == "Street Lamp" then ". A light in it (SpotLight, ...) comes with it" else ""), 0, 3, 0, 3 },
		},
	}
end

-- The example for `kind`: a Model in no place yet, its front to -z.
function ModelExamples.make(kind: string): any
	local info, how = OwnModels.KINDS[kind], MAKERS[kind]
	local model = Instance.new("Model")
	model.Name = "Example " .. info.label
	local pivot = nil
	local set = plainSettings(how.keys)
	if how.tune then
		how.tune(set)
	end
	RoadData.withSettings(set, function()
		pivot = how.make(model, set)
	end)
	model.PrimaryPart = nil
	model.WorldPivot = pivot
	model:SetAttribute(OwnModels.PIVOT, true)
	-- (nothing of it left locked away, or marked as something built)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end

	-- its guide
	local lo, hi = Vector3.zero, Vector3.zero
	do
		local at, size = model:GetBoundingBox()
		local rel = pivot:ToObjectSpace(at)
		lo, hi = rel.Position - size / 2, rel.Position + size / 2
	end
	local guide = Instance.new("Folder")
	guide.Name = "Guide"
	guide:SetAttribute("RoadMode", "Ignore")
	local big = math.max(hi.X - lo.X, hi.Y - lo.Y, hi.Z - lo.Z)
	local scale = math.clamp(big / 22, 0.4, 1.6)
	local along = string.sub(how.faces, 1, 5) == "along"
	PanelParts.arrow(guide, if along then Vector3.new(lo.X - 2 * scale, 0.3, 5 * scale) else Vector3.new(0, 0.3, lo.Z - 0.5),
		if along then Vector3.new(lo.X - 2 * scale, 0.3, -9 * scale) else Vector3.new(0, 0.3, lo.Z - 0.5 - math.max(9 * scale, 4)))
	PanelParts.label(guide, if along then "It runs along the arrow (its pivot's front, -Z)" else "This side faces " .. how.faces .. " (its pivot's front, -Z)",
		if along then Vector3.new(lo.X - 2 * scale, 0.3, -5 * scale) else Vector3.new(0, 0.3, lo.Z - 0.5 - 5 * scale), 1.2 * scale, false, scale)
	local top = hi.Y
	for _, n in how.notes do
		local from = Vector3.new(math.clamp(n[2], lo.X, hi.X), math.clamp(n[3], lo.Y, hi.Y), math.clamp(n[4], lo.Z, hi.Z))
		PanelParts.label(guide, n[1], from, n[5] * scale + math.max(hi.Y - from.Y, 0), false, scale)
		top = math.max(top, hi.Y + n[5] * scale + 3 * scale)
	end
	PanelParts.label(guide, string.format("EXAMPLE %s\nTo build with it: select it, pick %s in Piece (Your Own Models, %s) and press Use "
		.. "Selected Model. Change anything you like in it first, or make your own to its measure. This Guide folder is left out (RoadMode = "
		.. "Ignore).", string.upper(info.label), info.label, ModelExamples.TABS[info.tab]), Vector3.new(0, 0, 0), top + 2 * scale, true, scale)
	for _, g in guide:GetDescendants() do
		if g:IsA("BasePart") then
			g.CFrame = pivot * g.CFrame
		end
	end
	guide.Parent = model
	return model
end

-- Where on the panel each kind's picked: the place, and the page there.
ModelExamples.TABS = {
	Stops = "Rail > Stations / Stops", Rails = "Rail > Rails", Trackside = "Rail > Wires / Signals", Crossings = "Rail > Level Crossings",
	Trams = "Rail > Trams", Lights = "Lights > Traffic Lights", Signs = "Lights > Road Signs",
	Street = "Road > Street Features",
}

-- Puts the example for `kind` in Workspace > RoadTemplates at the camera's focus, selected, as one undo step; returns what to
-- say about it.
function ModelExamples.insert(kind: string): string
	local model = ModelExamples.make(kind)
	local camera = workspace.CurrentCamera
	local at = if camera then camera.Focus.Position else Vector3.zero
	Templates.record("Insert " .. model.Name, function()
		local folder = workspace:FindFirstChild(Config.TEMPLATES_FOLDER)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = Config.TEMPLATES_FOLDER
			folder.Parent = workspace
		end
		model:PivotTo(CFrame.new(at))
		model.Parent = folder
		require(script.Parent.Marks).hider(false)
	end)
	Config.Selection:Set({ model })
	return string.format("Inserted '%s' in Workspace > %s (selected): the built-in one as the panel has it, labelled. Change what you like in it, "
		.. "then press Use Selected Model.", model.Name, Config.TEMPLATES_FOLDER)
end

return ModelExamples
