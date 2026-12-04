--!nocheck
-- Core building: the ways of giving a road its points, path shapes, rebuilding, undo, settings and connecting roads.

local Shapes = require("../lib/Shapes")
local V = Shapes.V

return {
	{
		name = "core_straight",
		about = "A straight two-lane road from two selected waypoint parts (Build Road From Selection), default settings: "
			.. "one road piece, dashed yellow center line, white edge lines.",
		run = function(t)
			t:buildFrom({ V(-120, 0, 0), V(120, 0, 0) })
			t:expectStatus("^Built %d+ parts")
		end,
		expect = { pavements = 1, names = { Road = 1, Line = 2, Dash = 5 } },
	},
	{
		name = "core_curve_climb",
		about = "A curving road that climbs 10 studs as it turns: Smooth Climbing Bends lays the climbing bends as wedge "
			.. "triangles so the surface stays seamless; markings ride on it.",
		run = function(t)
			t:buildFrom({ V(0, 0, 0), V(120, 0, 0), V(220, 2, 90), V(260, 10, 200) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1, names = { Road = 10 } },
	},
	{
		name = "core_placed_points",
		about = "Place Road Points: three clicks in the viewport (shown as bars across the road, then as spheres with "
			.. "Show Placed Points As), then Build Road From Placed Points; placing again starts afresh, and Clear Placed "
			.. "Points clears them.",
		run = function(t)
			t:place({ V(-80, 0, 40), V(0, 0, 70), V(90, 0, 20) }, true)
			t:expect(t.rt.workspace:FindFirstChild("RoadBuilderPoints") ~= nil, "no placed points folder")
			t:set("Build", "Show Placed Points As", "Sphere")
			t:set("Build", "Show Placed Points As", "Road Width")
			t:button("Build Road From Placed Points", "Build")
			t:expectStatus("^Built")
			t:button("Place Road Points (click in viewport)", "Build")
			t:expectStatus("^Cleared the old points")
			t:clickAt(V(-80, 0, -60))
			t:clickAt(V(60, 0, -90))
			t:button("Clear Placed Points", "Build")
			t:expect(t.rt.workspace:FindFirstChild("RoadBuilderPoints") == nil, "Clear Placed Points left the points")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "core_closed_loop",
		about = "Closed Loop (Advanced tab): eight points round a circle make one ring road joined back to its start.",
		run = function(t)
			t:set("Advanced", "Closed Loop", true)
			t:buildFrom(Shapes.circle(V(0, 0, 0), 90, 8))
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "core_sharp_corners",
		about = "Smooth Curves off: a zigzag with sharp corners, Miter Limit 30 and Fill Sharp Corners on (wedge fills "
			.. "and a bevel at each corner sharper than the limit).",
		run = function(t)
			t:set("Advanced", "Smooth Curves", false)
			t:set("Road", "Miter Limit (degrees)", 30)
			t:set("Road", "Fill Sharp Corners", true)
			t:buildFrom({ V(-150, 0, 0), V(-60, 0, 70), V(20, 0, -40), V(120, 0, 60), V(150, 0, -60) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "core_level_bends_off",
		about = "Level Flat Bends off (Advanced): bends lay mitred, overlapping pieces alternating in height instead of "
			.. "wedge fills.",
		run = function(t)
			t:set("Advanced", "Smooth Curves", false)
			t:set("Advanced", "Level Flat Bends", false)
			t:buildFrom({ V(-150, 0, 0), V(-40, 0, 40), V(60, 0, -20), V(160, 0, 30) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "core_corner_fill_off",
		about = "Fill Sharp Corners off (with Level Flat Bends off): bends sharper than the Miter Limit keep an open "
			.. "notch at their outer corner. The original plugin draws the edge line round the corner over that notch, so "
			.. "those line pieces have no pavement under them (allowed here: existing behaviour of this option).",
		run = function(t)
			t:set("Advanced", "Smooth Curves", false)
			t:set("Advanced", "Level Flat Bends", false)
			t:set("Road", "Fill Sharp Corners", false)
			t:buildFrom({ V(-150, 0, 0), V(-40, 0, 40), V(60, 0, -20), V(160, 0, 30) })
			t:expectStatus("^Built")
		end,
		allow = { marking = true },
		expect = { pavements = 1 },
	},
	{
		name = "core_simplify",
		about = "Simplify Curves & Inclines with a 20 degree step over a hilly S-curve: fewer, longer pieces.",
		run = function(t)
			t:set("Advanced", "Simplify Curves & Inclines", true)
			t:set("Advanced", "Simplified Curve Step (degrees)", 20)
			t:buildFrom({ V(-200, 0, 0), V(-100, 6, 60), V(0, 12, 0), V(100, 4, -60), V(200, 0, 0) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "core_rebuild_last",
		about = "Rebuild Last Road after changing Width, Thickness, Material (from its list), Color and Cast Shadows: the "
			.. "same road, rebuilt with the new look in its place.",
		run = function(t)
			t:buildFrom({ V(-100, 0, 0), V(0, 0, 40), V(100, 0, 0) })
			t:set("Road", "Width", 36)
			t:set("Road", "Thickness", 2)
			t:set("Road", "Material", "Concrete")
			t:set("Road", "Color (R, G, B)", { 120, 110, 100 })
			t:set("Road", "Cast Shadows (bridges)", true)
			t:button("Rebuild Last Road (current settings)", "Build")
			t:expectStatus("^Built")
			t:expect(#t:roads() == 1, "rebuilding made a second road")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "core_undo_redo",
		about = "Every build is one undo step (ChangeHistoryService): Ctrl+Z takes the road away (and the second road's "
			.. "rebuild of the first), Ctrl+Y puts it back.",
		run = function(t)
			local a = t:pointsFolder({ V(-100, 0, 0), V(100, 0, 0) })
			local b = t:pointsFolder({ V(0, 0, -100), V(0, 0, 100) })
			t:select({ a })
			t:button("Build Road From Selection", "Build")
			t:select({ b })
			t:button("Build Road From Selection", "Build")
			t:expect(#t:roads() == 2, "two roads expected")
			t:undo()
			t:expect(#t:roads() == 1, "undo should leave one road, left " .. #t:roads())
			t:undo()
			t:expect(#t:roads() == 0, "undo should leave no road, left " .. #t:roads())
			t:redo()
			t:redo()
			t:expect(#t:roads() == 2, "redo should bring both back")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "core_use_selected_settings",
		about = "Use Selected Road's Settings: a wide road with sidewalks; the panel set back; selecting a part of the "
			.. "first road and pressing the button puts its settings back on the panel; the next road is built like it.",
		run = function(t)
			t:set("Road", "Width", 40)
			t:set("Sidewalks", "Left Sidewalk", true)
			t:set("Sidewalks", "Right Sidewalk", true)
			t:buildFrom({ V(-100, 0, 0), V(100, 0, 0) })
			t:set("Road", "Width", 24)
			t:set("Sidewalks", "Left Sidewalk", false)
			local road = t:roads()[1]
			local part = road:FindFirstChildWhichIsA("BasePart", true)
			t:select({ part })
			t:button("Use Selected Road's Settings", "Build")
			t:expectStatus("The panel has the settings")
			t:expect(t:get("Road", "Width") == "40", "Width field should read 40, reads " .. t:get("Road", "Width"))
			t:buildFrom({ V(-100, 0, 120), V(100, 0, 120) })
		end,
		expect = { pavements = 2 },
	},
	{
		name = "core_keep_points",
		about = "Keep Road Points: each road keeps its points (Workspace > Saved Road Points); moving one and building "
			.. "from its folder rebuilds that road through them; Save Road Points saves every road's.",
		run = function(t)
			t:set("Build", "Keep Road Points", true)
			t:buildFrom({ V(-120, 0, 0), V(0, 0, 0), V(120, 0, 0) })
			local saved = t.rt.workspace:FindFirstChild("Saved Road Points")
			t:expect(saved ~= nil, "no Saved Road Points folder")
			local folder = saved:GetChildren()[1]
			local p2 = folder:FindFirstChild("2")
			t:userEdit("Move point", function()
				p2.Position = p2.Position + V(0, 0, 50)
			end)
			t:select({ folder })
			t:button("Build Road From Selection", "Build")
			t:expectStatus("Rebuilt through the 3 points")
			t:select({})
			t:button("Save Road Points (selected roads, or all)", "Build")
			t:expectStatus("Saved the points of every road")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "core_connect_same",
		about = "A road placed on from another's end with the same settings carries it on: one road.",
		run = function(t)
			t:buildFrom({ V(-200, 0, 0), V(-20, 0, 0) })
			t:place({ V(-21, 0, 0), V(80, 0, 40), V(180, 0, 40) })
			t:expectStatus("one road now")
			t:expect(#t:roads() == 1, "the two should be one road")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "core_connect_lane_merge",
		about = "A wider road (2 lanes each way) placed on from a narrower one's end: joined end to end, the narrower "
			.. "widening into it over the Lane Merge Taper.",
		run = function(t)
			t:buildFrom({ V(-200, 0, 0), V(-20, 0, 0) })
			t:set("Road", "Width", 44)
			t:set("Markings", "Lanes Per Direction", 2)
			t:place({ V(-21, 0, 0), V(100, 0, 30), V(200, 0, 30) })
			t:expectStatus("Joined end to end")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "core_examples",
		about = "Insert Example Roads: a divided highway with barriers and emergency lanes, exit and entrance ramps to a "
			.. "one-way frontage road, T intersections, a left turn lane, a roundabout and labelled signs.",
		run = function(t)
			t:button("Insert Example Roads (labelled)", "Build")
			t:expectStatus("^Built the example roads")
		end,
		views = {
			{ kind = "top", maxPx = 1600 },
			{ kind = "iso", maxPx = 1600 },
			{ kind = "top", center = V(95, 0, 100), size = 240, label = "zoom_roundabout", maxPx = 1000 },
			{ kind = "top", center = V(-390, 0, -200), size = 320, label = "zoom_exit_ramp", maxPx = 1000 },
			{ kind = "top", center = V(-65, 0, 80), size = 160, label = "zoom_left_turn", maxPx = 1000 },
		},
		expect = { pavements = 1 },
	},
	{
		name = "core_examples_studio_ids",
		about = "Insert Example Roads with the road IDs Studio gave them in a real run. Road IDs are random, and where two "
			.. "streets cross, which one runs through depends on their order: here the west street runs through the cross "
			.. "street (with numbered IDs, as in core_examples, the cross street runs through).",
		guids = {
			"e8f9ef7c-9efe-433c-ad0d-b02393d7ab69",
			"6bc00276-4a11-4258-8adf-279c1c431d6e",
			"8dbb818f-f160-4fc9-81c5-d03c16698d54",
			"5951c080-421b-443a-8e41-7fb2fba35940",
			"071313ae-5091-4a6a-9322-500f4768e19d",
			"74c7be10-e7c1-485e-bd04-adfafac1771c",
			"49fca6a5-0828-4ba4-9078-4bd32c34440d",
			"68d22781-d354-414d-a2f2-dac0e20265dc",
		},
		run = function(t)
			t:button("Insert Example Roads (labelled)", "Build")
			t:expectStatus("^Built the example roads")
		end,
		views = {
			{ kind = "top", maxPx = 1600 },
			{ kind = "top", center = V(-65, 0, 80), size = 160, label = "zoom_left_turn", maxPx = 1000 },
		},
		expect = { pavements = 1 },
	},
}
