--!nocheck
-- The Sidewalks and Bike Lanes tabs.

local Shapes = require("../lib/Shapes")
local V = Shapes.V

local function crossroads(t, half)
	half = half or 200
	t:buildFrom({ V(-half, 0, 0), V(half, 0, 0) })
	t:buildFrom({ V(0, 0, -half), V(0, 0, half) })
end

return {
	{
		name = "sidewalks_basic",
		about = "Left and Right Sidewalks (Width 10, Curb Height 0.8, Curb Width 1.2, Brick sidewalk, Concrete curb) "
			.. "round a curve, and a street ending on it (T): the sidewalks follow the curb returns round the corners.",
		run = function(t)
			t:set("Sidewalks", "Left Sidewalk", true)
			t:set("Sidewalks", "Right Sidewalk", true)
			t:set("Sidewalks", "Sidewalk Width", 10)
			t:set("Sidewalks", "Curb Height", 0.8)
			t:set("Sidewalks", "Curb Width (0 = none)", 1.2)
			t:set("Sidewalks", "Sidewalk Material", "Brick")
			t:set("Sidewalks", "Curb Material", "Concrete")
			t:buildFrom({ V(-180, 0, 0), V(-40, 0, 50), V(100, 0, 0), V(200, 0, 60) })
			t:buildFrom({ V(30, 0, 200), V(30, 0, 40) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1, names = { Sidewalk = 4, Curb = 4 } },
		views = { { kind = "top" }, { kind = "iso" }, { kind = "top", center = V(30, 0, 40), size = 90, label = "zoom_t" } },
	},
	{
		name = "sidewalks_detailed",
		about = "Sidewalk Style Detailed at a crossroads of two streets with sidewalks: rounded curbs (Curb Rounding 0.4), "
			.. "joints every 12 studs, Corner Ramps down to each crosswalk with Domes tactile paving.",
		run = function(t)
			t:set("Sidewalks", "Left Sidewalk", true)
			t:set("Sidewalks", "Right Sidewalk", true)
			t:set("Sidewalks", "Sidewalk Style", "Detailed")
			t:set("Sidewalks", "Curb Rounding (studs)", 0.4)
			t:set("Sidewalks", "Joints Every (studs, 0 = none)", 12)
			t:set("Sidewalks", "Corner Ramps", true)
			t:set("Sidewalks", "Tactile Paving", "Domes")
			crossroads(t, 160)
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1, names = { CurbRamp = 4, TactilePaving = 4 } },
		views = { { kind = "top" }, { kind = "iso", center = V(0, 0, 0), size = 80, label = "iso_zoom" },
			{ kind = "top", center = V(-20, 0, -20), size = 30, label = "zoom_corner_ramp", maxPx = 900 } },
	},
	{
		name = "sidewalks_detailed_t",
		about = "Detailed sidewalks with Textured tactile paving at a T intersection, and a corner no crosswalk reaches "
			.. "(a ramp in the middle of its curb return).",
		run = function(t)
			t:set("Sidewalks", "Left Sidewalk", true)
			t:set("Sidewalks", "Right Sidewalk", true)
			t:set("Sidewalks", "Sidewalk Style", "Detailed")
			t:set("Sidewalks", "Tactile Paving", "Textured")
			t:set("Intersections", "Crosswalks", "Never")
			t:buildFrom({ V(-160, 0, 0), V(160, 0, 0) })
			t:buildFrom({ V(0, 0, 160), V(0, 0, 0) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "iso", center = V(0, 0, 20), size = 70, label = "iso_zoom" } },
	},
	{
		name = "bike_lanes",
		about = "Left and Right Bike Lanes (Width 5, painted, a symbol every 40 studs, dashed 30 studs before turns, "
			.. "crossings at side roads) on two crossing roads.",
		run = function(t)
			t:set("Road", "Width", 36)
			t:set("Bike Lanes", "Left Bike Lane", true)
			t:set("Bike Lanes", "Right Bike Lane", true)
			t:set("Bike Lanes", "Bike Lane Width", 5)
			t:set("Bike Lanes", "Symbol Every (studs)", 40)
			t:set("Bike Lanes", "Dashed Before Turns (studs, 0 = none)", 30)
			t:set("Bike Lanes", "Bike Crossings At Side Roads", true)
			crossroads(t, 200)
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1, names = { BikeLane = 4, BikeSymbol = 12 } },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 0), size = 100, label = "zoom_junction", maxPx = 1000 } },
	},
	{
		name = "bike_next_to_sidewalk",
		about = "Bike Lane Position Next To Sidewalk: past an emergency lane, by the curb, with a line of its own.",
		run = function(t)
			t:set("Road", "Width", 50)
			t:set("Sidewalks", "Left Sidewalk", true)
			t:set("Sidewalks", "Right Sidewalk", true)
			t:set("Emergency", "Left Emergency Lane", true)
			t:set("Emergency", "Right Emergency Lane", true)
			t:set("Bike Lanes", "Left Bike Lane", true)
			t:set("Bike Lanes", "Right Bike Lane", true)
			t:set("Bike Lanes", "Bike Lane Position", "Next To Sidewalk")
			t:set("Bike Lanes", "Bike Lane Color", { 200, 60, 60 })
			t:buildFrom({ V(-160, 0, 0), V(0, 0, 40), V(160, 0, 0) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 40), size = 80, label = "zoom" } },
	},
	{
		name = "bike_designs",
		about = "A crossroads of streets with sidewalks and bike lanes, each way in with its own Bike Lane Design (Pick "
			.. "Approach + Apply): Separated (Painted Buffer separator), Pocket, Mixing Zone and Protected Corner.",
		run = function(t)
			t:set("Road", "Width", 40)
			t:set("Sidewalks", "Left Sidewalk", true)
			t:set("Sidewalks", "Right Sidewalk", true)
			t:set("Bike Lanes", "Left Bike Lane", true)
			t:set("Bike Lanes", "Right Bike Lane", true)
			t:set("Bike Lanes", "Bike Lane Separator", "Painted Buffer")
			crossroads(t, 240)
			t:approach(V(0, 0, -70), { { "Bike Lane Design", "Separated" } })
			t:expectStatus("Bike lane: Separated")
			t:approach(V(0, 0, 70), { { "Bike Lane Design", "Pocket" } })
			t:expectStatus("Bike lane: Pocket")
			t:approach(V(-70, 0, 0), { { "Bike Lane Design", "Mixing Zone" } })
			t:expectStatus("Bike lane: Mixing Zone")
			t:approach(V(70, 0, 0), { { "Bike Lane Design", "Protected Corner" } })
			t:expectStatus("Bike lane: Protected Corner")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 0), size = 160, label = "zoom_junction", maxPx = 1200 } },
	},
}
