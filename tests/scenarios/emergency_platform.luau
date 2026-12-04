--!nocheck
-- The Emergency and Platform tabs.

local Shapes = require("../lib/Shapes")
local V = Shapes.V

return {
	{
		name = "emergency_same_as_road",
		about = "Left and Right Emergency Lanes 8 wide, Same As Road: the edge lines move in, no extra parts.",
		run = function(t)
			t:set("Road", "Width", 50)
			t:set("Markings", "Lanes Per Direction", 2)
			t:set("Emergency", "Left Emergency Lane", true)
			t:set("Emergency", "Right Emergency Lane", true)
			t:set("Emergency", "Emergency Lane Width", 8)
			t:buildFrom({ V(-180, 0, 0), V(0, 0, 60), V(180, 0, 0) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "emergency_custom",
		about = "Emergency Lane Surface Custom: its own Concrete surface in its own color, with a tiled Texture (ID set, "
			.. "Tile Size 4), on a climbing curve.",
		run = function(t)
			t:set("Road", "Width", 40)
			t:set("Emergency", "Left Emergency Lane", true)
			t:set("Emergency", "Right Emergency Lane", true)
			t:set("Emergency", "Emergency Lane Surface", "Custom")
			t:set("Emergency", "Emergency Lane Material", "Concrete")
			t:set("Emergency", "Emergency Lane Color", { 120, 120, 125 })
			t:set("Emergency", "Emergency Lane Texture ID (optional)", "rbxassetid://123456")
			t:set("Emergency", "Texture Tile Size (studs)", 4)
			t:buildFrom({ V(-180, 0, 0), V(-40, 3, 50), V(100, 8, 0), V(200, 8, 50) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1, names = { Shoulder = 6 } },
		views = { { kind = "top" }, { kind = "iso" } },
	},
	{
		name = "platform_bridge",
		about = "Platform Under Road (Depth 4, Overhang 1.5) on a road with sidewalks that climbs 16 studs over a hump "
			.. "and back down, crossing over a road on the ground.",
		run = function(t)
			t:buildFrom({ V(-50, 0, -200), V(-50, 0, 200) })
			t:set("Platform", "Platform Under Road", true)
			t:set("Platform", "Platform Depth (below the road)", 4)
			t:set("Platform", "Platform Overhang (each side)", 1.5)
			t:set("Platform", "Platform Material", "Concrete")
			t:set("Sidewalks", "Left Sidewalk", true)
			t:set("Sidewalks", "Right Sidewalk", true)
			t:buildFrom({ V(-220, 0, 0), V(-120, 10, 20), V(-50, 16, 0), V(30, 10, -20), V(140, 0, 0) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 2, names = { Platform = 3 } },
		views = { { kind = "top" }, { kind = "iso" }, { kind = "iso", center = V(-50, 16, 0), size = 80, label = "iso_zoom" } },
	},
	{
		name = "platform_junction",
		about = "Platforms under a crossroads: the roads' own and one under each intersection corner.",
		run = function(t)
			t:set("Platform", "Platform Under Road", true)
			t:set("Sidewalks", "Left Sidewalk", true)
			t:set("Sidewalks", "Right Sidewalk", true)
			t:buildFrom({ V(-150, 0, 0), V(150, 0, 0) })
			t:buildFrom({ V(0, 0, -150), V(0, 0, 150) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "iso", center = V(0, 0, 0), size = 80, label = "iso_zoom" } },
	},
}
