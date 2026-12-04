--!nocheck
-- Roads joined end to end and the rest of what connects roads: linking two roads with a third, a one-way road carrying
-- on half of a two-way road, a moved road rebuilt where it now is, a template road carried on, a ramp meeting a street
-- too steeply (an intersection of its own), a spiral passing over itself, the example templates.

local Shapes = require("../lib/Shapes")
local V = Shapes.V

return {
	{
		name = "connect_link_two_roads",
		about = "A road placed from one road's end to another's start links the two: with the same settings all three "
			.. "become one road.",
		run = function(t)
			t:buildFrom({ V(-220, 0, 0), V(-40, 0, 0) })
			t:buildFrom({ V(40, 0, 0), V(220, 0, 20) })
			t:place({ V(-41, 0, 0), V(0, 0, 18), V(41, 0, 0) })
			t:expectStatus("one road now")
			t:expect(#t:roads() == 1, "the three should be one road, are " .. #t:roads())
		end,
		expect = { pavements = 1 },
	},
	{
		name = "connect_one_way_half",
		about = "A one-way road (Two-Way off, Width 12) placed from a two-way road's end on its right half carries on that "
			.. "half's lanes, the way they run there: its lines bend over to meet the two-way road's.",
		run = function(t)
			t:buildFrom({ V(-220, 0, 0), V(0, 0, 0) })
			t:set("Markings", "Two-Way", false)
			t:set("Road", "Width", 12)
			t:place({ V(-1, 0, 6), V(100, 0, 6), V(200, 0, 50) })
			t:expectStatus("half of the two%-way road")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 3), size = 70, label = "zoom_joint" } },
	},
	{
		name = "connect_moved_road",
		about = "A road moved after it was built (its model pivoted 40 studs over, as dragging it in Studio) and a road "
			.. "built across it: the moved road is read and rebuilt where it now is, meeting the new one there.",
		run = function(t)
			t:buildFrom({ V(-150, 0, 0), V(150, 0, 0) })
			local a = t:roads()[1]
			t:userEdit("Move", function()
				a:PivotTo(a:GetPivot() + V(0, 0, 40))
			end)
			t:buildFrom({ V(0, 0, -150), V(0, 0, 150) })
			t:expectStatus("Updated 1 connected")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 40), size = 70, label = "zoom_junction" } },
	},
	{
		name = "connect_template_carry_on",
		about = "A Country Road template road placed on from another one's end (the same template): one road.",
		run = function(t)
			t:set("Road", "Road Style", "Model Template")
			t:set("Road", "Template", "Country Road")
			t:buildFrom({ V(-200, 0, 0), V(0, 0, 0) })
			t:place({ V(-1, 0, 0), V(100, 0, 40), V(200, 0, 40) })
			t:expectStatus("one road now")
		end,
	},
	{
		name = "connect_steep_ramp_end",
		about = "An exit ramp from a highway ending on a street's edge at nearly a right angle: too steep to merge, it "
			.. "joins the street at an intersection of its own.",
		run = function(t)
			t:set("Road", "Width", 50)
			t:set("Markings", "Lanes Per Direction", 2)
			t:buildFrom({ V(-400, 0, 0), V(400, 0, 0) })
			t:set("Road", "Width", 24)
			t:set("Markings", "Lanes Per Direction", 1)
			t:buildFrom({ V(150, 0, 80), V(150, 0, 320) })
			t:set("Road", "Width", 50)
			t:set("Markings", "Lanes Per Direction", 2)
			t:kind("Ramp")
			t:button("Place Ramp Points (click the highway, then the ramp)", "Build")
			t:clickAt(V(-60, 0, 27))
			t:clickAt(V(0, 0, 40))
			t:clickAt(V(60, 0, 90))
			t:clickAt(V(110, 0, 170))
			t:clickAt(V(139, 0, 185))
			t:button("Build Ramp From Placed Points", "Build")
			t:expectStatus("^Built ramp")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top", maxPx = 1400 }, { kind = "top", center = V(135, 0, 180), size = 90, label = "zoom_end" } },
	},
	{
		name = "levels_spiral",
		about = "A road spiralling up round one and a half turns (16 studs a turn) with a platform: where it passes over "
			.. "itself the surfaces are separate levels, not an intersection.",
		run = function(t)
			t:set("Platform", "Platform Under Road", true)
			local pts = {}
			for i = 0, 12 do
				local a = i / 8 * 2 * math.pi
				table.insert(pts, V(math.cos(a) * 90, i * 2, -math.sin(a) * 90))
			end
			t:buildFrom(pts)
			t:expectStatus("^Built")
		end,
		views = { { kind = "top" }, { kind = "iso" } },
	},
	{
		name = "examples_templates",
		about = "Insert Example Road Template for the Street and the Highway (each labelled, in Workspace > "
			.. "RoadTemplates).",
		run = function(t)
			t:set("Road", "Example Template", "Street")
			t:button("Insert Example Road Template", "Road")
			t:set("Road", "Example Template", "Highway")
			t:button("Insert Example Road Template", "Road")
			t:expect(#t.rt.workspace:FindFirstChild("RoadTemplates"):GetChildren() == 2, "two templates should be in RoadTemplates")
		end,
		views = { { kind = "iso" } },
	},
}
