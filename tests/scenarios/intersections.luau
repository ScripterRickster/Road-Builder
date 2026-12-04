--!nocheck
-- The Intersections tab: crossroads, T junctions, skewed and three-way junctions, turn lanes, slip lanes, guide
-- lines, a road crossing itself, roads passing over one another, Auto Intersections off.

local Shapes = require("../lib/Shapes")
local V = Shapes.V

local function crossroads(t, half)
	half = half or 200
	t:buildFrom({ V(-half, 0, 0), V(half, 0, 0) })
	t:buildFrom({ V(0, 0, -half), V(0, 0, half) })
end

return {
	{
		name = "junction_crossroads",
		about = "Two streets crossing: Corner Radius 12 in 5 segments, Stop Lines on All Approaches, Crosswalks Always "
			.. "(Zebra, Width 8, stripes 1.2 wide 1.2 apart).",
		run = function(t)
			t:set("Intersections", "Corner Radius", 12)
			t:set("Intersections", "Corner Segments", 5)
			t:set("Intersections", "Stop Lines", "All Approaches")
			t:set("Intersections", "Crosswalks", "Always")
			t:set("Intersections", "Crosswalk Width", 8)
			t:set("Intersections", "Crosswalk Stripe Width", 1.2)
			t:set("Intersections", "Crosswalk Stripe Gap", 1.2)
			crossroads(t, 150)
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1, names = { Crosswalk = 20, StopLine = 4 } },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 0), size = 70, label = "zoom_junction" } },
	},
	{
		name = "junction_t_lines",
		about = "A street ending on a road with sidewalks (T): Crosswalk Style Lines, Stop Lines on the Minor Road only.",
		run = function(t)
			t:set("Intersections", "Crosswalk Style", "Lines")
			t:set("Intersections", "Stop Lines", "Minor Road")
			t:set("Sidewalks", "Left Sidewalk", true)
			t:set("Sidewalks", "Right Sidewalk", true)
			t:buildFrom({ V(-150, 0, 0), V(150, 0, 0) })
			t:set("Sidewalks", "Left Sidewalk", false)
			t:set("Sidewalks", "Right Sidewalk", false)
			t:buildFrom({ V(20, 0, -150), V(20, 0, 0) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "top", center = V(20, 0, -10), size = 80, label = "zoom_junction" } },
	},
	{
		name = "junction_skewed",
		about = "Two roads crossing at 50 degrees, and a third ending on one at a slant: the corners and crosswalks "
			.. "follow the angles.",
		run = function(t)
			t:buildFrom({ V(-180, 0, 0), V(180, 0, 0) })
			t:buildFrom({ V(-120, 0, -140), V(120, 0, 140) })
			t:buildFrom({ V(130, 0, -150), V(100, 0, 0) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 0), size = 90, label = "zoom_junction" } },
	},
	{
		name = "junction_three_roads",
		about = "Three roads crossing at one spot (the widest, 36 studs, carries on; the others stop at it, clear of each "
			.. "other, a curb return between neighbours): one intersection.",
		run = function(t)
			t:set("Road", "Width", 36)
			t:buildFrom({ V(-200, 0, 0), V(200, 0, 0) })
			t:set("Road", "Width", 24)
			t:buildFrom({ V(-120, 0, -200), V(120, 0, 200) })
			t:buildFrom({ V(120, 0, -200), V(-120, 0, 200) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 0), size = 120, label = "zoom_junction" } },
	},
	{
		name = "junction_turn_lanes_added",
		about = "Added turn lanes (Pick Approach, Left 1 and Right 1, Added Lanes, Turn Arrows, Length 50) on a two-lane-"
			.. "each-way road's approach, with Guide Lines: Turns And Straight through the junction.",
		run = function(t)
			t:set("Road", "Width", 48)
			t:set("Markings", "Lanes Per Direction", 2)
			t:set("Intersections", "Guide Lines", "Turns And Straight")
			crossroads(t, 260)
			t:approach(V(-90, 0, 0), {
				{ "Left Turn Lanes", 1 }, { "Right Turn Lanes", 1 }, { "Turn Lane Style", "Added Lanes" },
				{ "Turn Arrows", true }, { "Turn Lane Length", 50 },
			})
			t:expectStatus("^Turn lanes set: 1 left, 1 right")
		end,
		expect = { pavements = 1, names = { TurnArrow = 4, GuideLine = 4 } },
		views = { { kind = "top" }, { kind = "top", center = V(-60, 0, 0), size = 150, label = "zoom_approach", maxPx = 1200 } },
	},
	{
		name = "junction_turn_lanes_existing",
		about = "Existing-lane turn lanes (Left 1, Right 1 of the road's own lanes) on both ways along one road, Guide "
			.. "Lines: Turns.",
		run = function(t)
			t:set("Road", "Width", 48)
			t:set("Markings", "Lanes Per Direction", 2)
			t:set("Intersections", "Guide Lines", "Turns")
			crossroads(t, 220)
			t:approach(V(-80, 0, 0), { { "Left Turn Lanes", 1 }, { "Right Turn Lanes", 1 }, { "Turn Lane Style", "Existing Lanes" } })
			t:approach(V(80, 0, 0), { { "Left Turn Lanes", 1 }, { "Right Turn Lanes", 1 }, { "Turn Lane Style", "Existing Lanes" } })
			t:expectStatus("^Turn lanes set")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 0), size = 160, label = "zoom_junction", maxPx = 1200 } },
	},
	{
		name = "junction_slip_lanes",
		about = "Slip lanes (Pick Approach, Slip Lane on) round triangular raised-curb islands on two corners of a "
			.. "crossroads of streets with sidewalks: crosswalks to the islands and across the slip lanes, yield lines.",
		run = function(t)
			t:set("Road", "Width", 36)
			t:set("Sidewalks", "Left Sidewalk", true)
			t:set("Sidewalks", "Right Sidewalk", true)
			crossroads(t, 220)
			t:approach(V(0, 0, -80), { { "Slip Lane", true } })
			t:expectStatus("a slip lane at its right corner")
			t:approach(V(0, 0, 80), { { "Slip Lane", true } })
			t:expectStatus("a slip lane at its right corner")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 0), size = 150, label = "zoom_junction", maxPx = 1200 },
			{ kind = "iso", center = V(25, 0, -25), size = 60, label = "iso_island" } },
	},
	{
		name = "junction_slip_lanes_painted",
		about = "Slip Lane Island: Painted (a road setting, so set before the roads are built): the slip lane's island "
			.. "is painted as an outline instead of raised.",
		run = function(t)
			t:set("Road", "Width", 36)
			t:set("Intersections", "Slip Lane Island", "Painted")
			crossroads(t, 220)
			t:approach(V(-80, 0, 0), { { "Slip Lane", true } })
			t:expectStatus("a slip lane at its right corner")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top", center = V(0, 0, 0), size = 150, label = "zoom_junction", maxPx = 1200 } },
	},
	{
		name = "junction_self_crossing",
		about = "A road that loops round and crosses itself: it meets itself at an intersection, the pass that comes "
			.. "first carrying on.",
		run = function(t)
			t:buildFrom({ V(-180, 0, 0), V(120, 0, 0), V(150, 0, 110), V(20, 0, 160), V(0, 0, 60), V(0, 0, -160) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 0), size = 80, label = "zoom_junction" } },
	},
	{
		name = "junction_overpass",
		about = "A road climbing 14 studs over another (with a platform under it): too far apart in height to join, "
			.. "they pass over one another.",
		run = function(t)
			t:buildFrom({ V(-180, 0, 0), V(180, 0, 0) })
			t:set("Platform", "Platform Under Road", true)
			t:buildFrom({ V(0, 0, -220), V(0, 14, -50), V(0, 14, 50), V(0, 0, 220) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 2 },
		views = { { kind = "top" }, { kind = "iso" } },
	},
	{
		name = "junction_auto_off",
		about = "Auto Intersections off for the second road: no intersection, and the status says they overlap.",
		run = function(t)
			t:buildFrom({ V(-150, 0, 0), V(150, 0, 0) })
			t:set("Intersections", "Auto Intersections", false)
			t:buildFrom({ V(0, 0, -150), V(0, 0, 150) })
			t:expectStatus("overlap")
		end,
		expect = { pavements = 1 },
	},
}
