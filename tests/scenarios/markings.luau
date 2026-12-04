--!nocheck
-- The Markings tab: lane and line layouts, marking textures, colliding markings.

local Shapes = require("../lib/Shapes")
local V = Shapes.V

return {
	{
		name = "markings_one_way",
		about = "A one-way road: Two-Way off, 3 lanes, Lane Lines Solid, Left Edge Line in the Line Color, Edge Line Inset "
			.. "1.5, Line Width 0.6, Line Color 250, 250, 200, Line Material Neon, Width 40.",
		run = function(t)
			t:set("Road", "Width", 40)
			t:set("Markings", "Two-Way", false)
			t:set("Markings", "Lanes Per Direction", 3)
			t:set("Markings", "Lane Lines", "Solid")
			t:set("Markings", "Left Edge Line (one-way)", "Line Color")
			t:set("Markings", "Edge Line Inset", 1.5)
			t:set("Markings", "Line Width", 0.6)
			t:set("Markings", "Line Color", { 250, 250, 200 })
			t:set("Markings", "Line Material", "Neon")
			t:buildFrom({ V(-160, 0, 0), V(0, 0, 50), V(160, 0, 0) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "markings_two_way_double",
		about = "A two-way road, 2 lanes each way: Center Line Double in a picked Center Color, dashed lane lines 6 on 6 "
			.. "off; beside it a road with Center Line None, Lane Lines None and Edge Lines off.",
		run = function(t)
			t:set("Road", "Width", 48)
			t:set("Markings", "Lanes Per Direction", 2)
			t:set("Markings", "Center Line", "Double")
			t:set("Markings", "Center Color", { 255, 170, 0 })
			t:set("Markings", "Dash Length", 6)
			t:set("Markings", "Gap Length", 6)
			t:buildFrom({ V(-160, 0, 0), V(0, 0, 40), V(160, 0, 0) })
			t:set("Markings", "Center Line", "None")
			t:set("Markings", "Lane Lines", "None")
			t:set("Markings", "Edge Lines", false)
			t:buildFrom({ V(-160, 0, 120), V(160, 0, 120) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 2 },
	},
	{
		name = "markings_texture",
		about = "Markings As: Texture. Create Marking Texture bakes the lines into an image and uploads it (an "
			.. "EditableImage), then the road is built with no marking parts: one Texture per road piece. The uploaded "
			.. "image is saved beside the pictures.",
		run = function(t)
			t:set("Markings", "Markings As", "Texture")
			t:button("Create Marking Texture (uploads image)", "Markings")
			t:expectStatus("rbxassetid://")
			t:buildFrom({ V(-150, 0, 0), V(0, 0, 60), V(150, 0, 0) })
			t:expectStatus("^Built")
		end,
		views = { { kind = "top" }, { kind = "top", center = V(0, 0, 58), size = 60, label = "zoom_texture", maxPx = 900 } },
	},
	{
		name = "markings_texture_bikes",
		about = "Markings As: Texture with bike lanes painted in (Bike Lanes In Texture, Bike Symbols): two images are "
			.. "made, the lines and the bike symbols.",
		run = function(t)
			t:set("Road", "Width", 34)
			t:set("Markings", "Markings As", "Texture")
			t:set("Bike Lanes", "Left Bike Lane", true)
			t:set("Bike Lanes", "Right Bike Lane", true)
			t:set("Bike Lanes", "Bike Lanes In Texture", true)
			t:button("Create Marking Texture (uploads image)", "Markings")
			t:buildFrom({ V(-150, 0, 0), V(150, 0, 0) })
			t:expectStatus("^Built")
		end,
		views = { { kind = "top" }, { kind = "top", center = V(-75, 0, 0), size = 50, label = "zoom_texture", maxPx = 900 } },
	},
	{
		name = "markings_collide",
		about = "Markings Can Collide: lines and dashes collide and take raycasts.",
		run = function(t)
			t:set("Markings", "Markings Can Collide", true)
			t:buildFrom({ V(-100, 0, 0), V(100, 0, 0) })
			t:expectStatus("^Built")
			local line = t:roads()[1]:FindFirstChild("Line")
			t:expect(line and line.CanCollide == true and line.CanQuery == true, "lines should collide and take raycasts")
		end,
		expect = { pavements = 1 },
	},
}
