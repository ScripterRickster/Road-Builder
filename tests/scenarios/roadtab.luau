--!nocheck
-- The Road tab: a Generated road's look, Model Template roads (every preset, a custom template, where they meet
-- roads) and custom materials.

local Shapes = require("../lib/Shapes")
local V = Shapes.V

local PRESETS = { "Two-Lane Road", "City Street", "Four-Lane Highway", "Country Road", "Dirt Path", "Railway" }

return {
	{
		name = "road_look",
		about = "Road tab: Width 30, Thickness 2, Material Cobblestone (from its list), Color 150, 80, 60, Miter Limit 40, "
			.. "Lane Merge Taper 10, Cast Shadows on.",
		run = function(t)
			t:set("Road", "Width", 30)
			t:set("Road", "Thickness", 2)
			t:set("Road", "Material", "Cobblestone")
			t:set("Road", "Color (R, G, B)", { 150, 80, 60 })
			t:set("Road", "Miter Limit (degrees)", 40)
			t:set("Road", "Lane Merge Taper (along per stud wider)", 10)
			t:set("Road", "Cast Shadows (bridges)", true)
			t:buildFrom({ V(-150, 0, 0), V(-30, 0, 60), V(90, 0, 20), V(160, 0, 90) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "road_template_presets",
		about = "Road Style: Model Template, each built-in template (Two-Lane Road, City Street, Four-Lane Highway, Country "
			.. "Road, Dirt Path, Railway) swept along a curving, climbing path.",
		run = function(t)
			t:set("Road", "Road Style", "Model Template")
			for i, name in PRESETS do
				t:set("Road", "Template", name)
				local z = (i - 1) * 110
				t:buildFrom({ V(-180, 0, z), V(-60, 0, z + 30), V(60, 4, z), V(180, 8, z + 40) })
				t:expectStatus("^Built")
			end
		end,
		views = { { kind = "top", maxPx = 1400 }, { kind = "iso", maxPx = 1400 },
			{ kind = "top", center = V(-60, 0, 250), size = 90, label = "zoom_highway", maxPx = 900 } },
	},
	{
		name = "road_template_custom",
		about = "Insert Example Road Template (Divided Road, labelled), Use Selected As Custom Template (Road Style and "
			.. "Template switch to it), a road built with it, and Insert Template Copy Into Workspace.",
		run = function(t)
			t:set("Road", "Example Template", "Divided Road")
			t:button("Insert Example Road Template", "Road")
			t:set("Road", "Road Style", "Model Template")
			t:button("Use Selected As Custom Template", "Road")
			t:expect(t:get("Road", "Template") == "< Custom >", "the Template should be Custom now")
			t:buildFrom({ V(-150, 0, 120), V(0, 0, 160), V(150, 0, 120) })
			t:expectStatus("^Built")
			t:button("Insert Template Copy Into Workspace", "Road")
			t:expectStatus("^Inserted")
		end,
	},
	{
		name = "road_template_junctions",
		about = "Two Two-Lane Road template roads crossing (a template intersection), then a Generated road ending on "
			.. "one of them (template and generated roads meeting at a T).",
		run = function(t)
			t:set("Road", "Road Style", "Model Template")
			t:set("Road", "Template", "City Street")
			t:buildFrom({ V(-150, 0, 0), V(150, 0, 0) })
			t:buildFrom({ V(0, 0, -150), V(0, 0, 150) })
			t:set("Road", "Road Style", "Generated")
			t:buildFrom({ V(80, 0, 150), V(80, 0, 0) })
			t:expectStatus("^Built")
		end,
		views = { { kind = "top" }, { kind = "iso" }, { kind = "top", center = V(0, 0, 0), size = 80, label = "zoom_junction" } },
	},
	{
		name = "road_custom_material",
		about = "A custom material (a MaterialVariant in MaterialService) picked from the Material list: the road's parts "
			.. "take its base material and MaterialVariant. Then it's deleted and the road rebuilt: the setting falls back "
			.. "to the default material (with a warning).",
		run = function(t)
			local variant = t:materialVariant("MyAsphalt", t.rt.Enum.Material.Asphalt)
			t:set("Road", "Material", "MyAsphalt")
			t:buildFrom({ V(-120, 0, 0), V(120, 0, 0) })
			t:expectStatus("^Built")
			t:userEdit("Delete Material", function()
				variant:Destroy()
			end)
			t:button("Rebuild Last Road (current settings)", "Build")
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
	},
}
