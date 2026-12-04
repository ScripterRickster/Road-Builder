--!nocheck
-- Roundabouts: built at a selected part or clicked where roads cross, their options, rebuilding one.

local Shapes = require("../lib/Shapes")
local V = Shapes.V

local function crossing(t, half, at)
	at = at or V(0, 0, 0)
	t:buildFrom({ at + V(-half, 0, 0), at + V(half, 0, 0) })
	t:buildFrom({ at + V(0, 0, -half), at + V(0, 0, half) })
end

return {
	{
		name = "roundabout_at_selection",
		about = "Build: Roundabout, a part selected where its center goes, Build Roundabout At Selection; then two roads "
			.. "built across it come in as four entries (curb returns, crosswalks set back, yield lines; the road inside "
			.. "the ring left out).",
		run = function(t)
			t:kind("Roundabout")
			t:part("TestCenter", V(0, 0.5, 0))
			t:select({ t.rt.workspace:FindFirstChild("TestCenter") })
			t:button("Build Roundabout At Selection", "Build")
			t:expectStatus("^Built roundabout")
			t:kind("Road")
			crossing(t, 220)
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1, names = { YieldLine = 8 } },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 0), size = 160, label = "zoom_ring", maxPx = 1000 } },
	},
	{
		name = "roundabout_placed_on_crossing",
		about = "Two streets with sidewalks cross; Place Roundabouts and a click on their crossing turns it into a "
			.. "roundabout made big enough for them.",
		run = function(t)
			t:set("Sidewalks", "Left Sidewalk", true)
			t:set("Sidewalks", "Right Sidewalk", true)
			crossing(t, 220)
			t:kind("Roundabout")
			t:button("Place Roundabouts (click in viewport)", "Build")
			t:clickAt(V(0, 0, 0))
			t:expectStatus("^Built roundabout")
			t:button("Stop Placing Roundabouts", "Build")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "iso", center = V(0, 0, 0), size = 140, label = "iso_ring" } },
	},
	{
		name = "roundabout_options",
		about = "A two-lane ring (Ring Lanes 2) with a raised island, Island Curb Width 1, Apron Width 5, Shark Teeth "
			.. "yield lines, Entry Arrows (Lane Use) with the Island Dot, and a ring bike lane (Right Bike Lane); four "
			.. "two-lane-each-way roads come in.",
		run = function(t)
			t:set("Roundabouts", "Ring Lanes", 2)
			t:set("Roundabouts", "Island Curb Width", 1)
			t:set("Roundabouts", "Apron Width (0 = none)", 5)
			t:set("Roundabouts", "Yield Lines", "Shark Teeth")
			t:set("Roundabouts", "Entry Arrows", true)
			t:set("Roundabouts", "Entry Arrow Style", "Lane Use")
			t:set("Roundabouts", "Island Dot In Left Lane", true)
			t:set("Bike Lanes", "Right Bike Lane", true)
			t:kind("Roundabout")
			t:part("TestCenter", V(0, 0.5, 0))
			t:select({ t.rt.workspace:FindFirstChild("TestCenter") })
			t:button("Build Roundabout At Selection", "Build")
			t:expectStatus("^Built roundabout")
			t:kind("Road")
			t:set("Road", "Width", 48)
			t:set("Markings", "Lanes Per Direction", 2)
			t:set("Bike Lanes", "Right Bike Lane", false)
			crossing(t, 260)
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 0), size = 200, label = "zoom_ring", maxPx = 1200 } },
	},
	{
		name = "roundabout_flat_fishhook",
		about = "A mini roundabout: Island Flat (paved across), Outer Radius 45, 20 Ring Sides, Crosswalk Setback 12, "
			.. "Entry Arrows Fish-Hook, three roads coming in (a T).",
		run = function(t)
			t:set("Roundabouts", "Island", "Flat")
			t:set("Roundabouts", "Outer Radius (0 = auto)", 45)
			t:set("Roundabouts", "Ring Sides (0 = auto)", 20)
			t:set("Roundabouts", "Crosswalk Setback", 12)
			t:set("Roundabouts", "Entry Arrows", true)
			t:set("Roundabouts", "Entry Arrow Style", "Fish-Hook")
			t:set("Sidewalks", "Left Sidewalk", true)
			t:set("Sidewalks", "Right Sidewalk", true)
			t:kind("Roundabout")
			t:part("TestCenter", V(0, 0.5, 0))
			t:select({ t.rt.workspace:FindFirstChild("TestCenter") })
			t:button("Build Roundabout At Selection", "Build")
			t:kind("Road")
			t:buildFrom({ V(-200, 0, 0), V(200, 0, 0) })
			t:buildFrom({ V(0, 0, 200), V(0, 0, 0) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 0), size = 140, label = "zoom_ring", maxPx = 1000 } },
	},
	{
		name = "roundabout_rebuild",
		about = "A roundabout rebuilt with Rebuild Last Road after its Ring Lanes and Island Material change.",
		run = function(t)
			t:kind("Roundabout")
			t:part("TestCenter", V(0, 0.5, 0))
			t:select({ t.rt.workspace:FindFirstChild("TestCenter") })
			t:button("Build Roundabout At Selection", "Build")
			t:set("Roundabouts", "Ring Lanes", 2)
			t:set("Roundabouts", "Island Material", "Sand")
			t:button("Rebuild Last Road (current settings)", "Build")
			t:expectStatus("^Built roundabout")
			t:expect(#t:roads() == 1, "rebuilding made a second roundabout")
		end,
		expect = { pavements = 1 },
	},
}
