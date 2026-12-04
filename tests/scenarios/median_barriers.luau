--!nocheck
-- The Median and Barriers tabs.

local Shapes = require("../lib/Shapes")
local V = Shapes.V

return {
	{
		name = "median_types",
		about = "Every Median Type on a 2-lane-each-way road: Painted, Raised (concrete island with curbs), Grass, Turn "
			.. "Lane (a two-way left-turn lane), Median Width 8.",
		run = function(t)
			t:set("Road", "Width", 52)
			t:set("Markings", "Lanes Per Direction", 2)
			t:set("Median", "Median Width (between its lines)", 8)
			for i, kind in { "Painted", "Raised", "Grass", "Turn Lane" } do
				t:set("Median", "Median Type (two-way)", kind)
				local z = (i - 1) * 90
				t:buildFrom({ V(-150, 0, z), V(0, 0, z + 25), V(150, 0, z) })
				t:expectStatus("^Built")
			end
		end,
		expect = { pavements = 4 },
		views = { { kind = "top" }, { kind = "iso" }, { kind = "top", center = V(0, 0, 115), size = 70, label = "zoom_raised" } },
	},
	{
		name = "barriers_concrete",
		about = "Concrete barriers: a Median Barrier (with a Painted median) and Left and Right Edge Barriers, Height 3.2, "
			.. "Material Granite, on a climbing, curving road: stretched along each straight run, the shoulder widening to "
			.. "keep them off the edge lines.",
		run = function(t)
			t:set("Road", "Width", 50)
			t:set("Markings", "Lanes Per Direction", 2)
			t:set("Median", "Median Type (two-way)", "Painted")
			t:set("Barriers", "Median Barrier (two-way)", true)
			t:set("Barriers", "Left Edge Barrier", true)
			t:set("Barriers", "Right Edge Barrier", true)
			t:set("Barriers", "Barrier Height", 3.2)
			t:set("Barriers", "Barrier Material", "Granite")
			t:buildFrom({ V(-200, 0, 0), V(-60, 4, 60), V(80, 10, 0), V(200, 12, 70) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1, names = { Barrier = 3 } },
		views = { { kind = "top" }, { kind = "iso" }, { kind = "iso", center = V(-60, 4, 60), size = 70, label = "iso_zoom" } },
	},
	{
		name = "barriers_guardrail",
		about = "Guardrail edge barriers (rail and posts every 8 studs) round an S-curve.",
		run = function(t)
			t:set("Barriers", "Left Edge Barrier", true)
			t:set("Barriers", "Right Edge Barrier", true)
			t:set("Barriers", "Barrier Type", "Guardrail")
			t:set("Barriers", "Guardrail Post Spacing (0 = none)", 8)
			t:buildFrom({ V(-150, 0, 0), V(-50, 0, 60), V(50, 0, -60), V(150, 0, 0) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1, names = { Post = 10 } },
		views = { { kind = "top" }, { kind = "iso", center = V(-50, 0, 60), size = 60, label = "iso_zoom" } },
	},
	{
		name = "barriers_custom",
		about = "Insert Example Barrier (labelled), Use Selected As Custom Barrier (Barrier Type turns Custom), Custom "
			.. "Barrier Fit: Tile, on both edges of a curving road.",
		run = function(t)
			t:button("Insert Example Barrier", "Barriers")
			t:button("Use Selected As Custom Barrier", "Barriers")
			t:expect(t:get("Barriers", "Barrier Type") == "< Custom >", "Barrier Type should be Custom now")
			t:set("Barriers", "Left Edge Barrier", true)
			t:set("Barriers", "Right Edge Barrier", true)
			t:set("Barriers", "Custom Barrier Fit", "Tile")
			t:buildFrom({ V(-150, 0, 100), V(0, 0, 150), V(150, 0, 100) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "iso", center = V(0, 0, 150), size = 60, label = "iso_zoom" } },
	},
}
