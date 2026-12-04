--!nocheck
-- The Unions / MeshParts tab: Union Parts, what each kind of piece is built from, custom meshes.

local Shapes = require("../lib/Shapes")
local V = Shapes.V

local function street(t)
	t:set("Sidewalks", "Left Sidewalk", true)
	t:set("Sidewalks", "Right Sidewalk", true)
	t:set("Barriers", "Left Edge Barrier", true)
end

return {
	{
		name = "unions_all",
		about = "Union Parts: after each build the roads' plain parts of one look are merged into unions (about 40 to a "
			.. "union); a crossroads of streets with sidewalks and a barrier.",
		run = function(t)
			street(t)
			t:set("Unions / MeshParts", "Union Parts", true)
			t:buildFrom({ V(-150, 0, 0), V(150, 0, 0) })
			t:buildFrom({ V(0, 0, -150), V(0, 0, 150) })
			t:expectStatus("Unions: %d+ parts merged into %d+ union")
		end,
		views = { { kind = "top" }, { kind = "iso" } },
	},
	{
		name = "unions_by_kind",
		about = "Each kind of piece built from its own: Lines as Unions, the Road and Barriers as MeshParts, Sidewalks & "
			.. "Curbs as Unions (a crossroads).",
		run = function(t)
			street(t)
			t:set("Unions / MeshParts", "Lines (crosswalks, stop lines too)", "Union")
			t:set("Unions / MeshParts", "Road (and intersections, ramps)", "MeshPart")
			t:set("Unions / MeshParts", "Barriers", "MeshPart")
			t:set("Unions / MeshParts", "Sidewalks & Curbs", "Union")
			t:buildFrom({ V(-150, 0, 0), V(150, 0, 0) })
			t:buildFrom({ V(0, 0, -150), V(0, 0, 150) })
			t:expectStatus("Unions:")
		end,
		views = { { kind = "top" } },
	},
	{
		name = "unions_set_all",
		about = "Set All To MeshPart, build; Set All To Union, Rebuild Last Road; Set All To Part, Rebuild Last Road.",
		run = function(t)
			street(t)
			t:button("Set All To MeshPart", "Unions / MeshParts")
			t:buildFrom({ V(-150, 0, 0), V(0, 0, 50), V(150, 0, 0) })
			t:button("Set All To Union", "Unions / MeshParts")
			t:button("Rebuild Last Road (current settings)", "Build")
			t:expectStatus("Unions:")
			t:button("Set All To Part", "Unions / MeshParts")
			t:button("Rebuild Last Road (current settings)", "Build")
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
	},
	{
		name = "custom_mesh_ids",
		about = "Road Uses Custom Mesh and Lines Use Custom Mesh from mesh IDs (loaded with CreateMeshPartAsync), Mesh "
			.. "Length Axis X, the road mesh tiled every 16 studs.",
		run = function(t)
			t:set("Unions / MeshParts", "Road Uses Custom Mesh", true)
			t:set("Unions / MeshParts", "Road Mesh ID", "1234567")
			t:set("Unions / MeshParts", "Lines Use Custom Mesh", true)
			t:set("Unions / MeshParts", "Line Mesh ID", "rbxassetid://7654321")
			t:set("Unions / MeshParts", "Mesh Length Axis", "X")
			t:set("Unions / MeshParts", "Road Mesh Tile Length (0 = stretch)", 16)
			t:buildFrom({ V(-120, 0, 0), V(0, 0, 40), V(120, 0, 0) })
			t:expectStatus("^Built")
		end,
		views = { { kind = "top" } },
	},
	{
		name = "custom_mesh_template",
		about = "Use Selected As Road Mesh Template (a selected part): the road is built from copies of it.",
		run = function(t)
			local p = t:part("TestMeshTemplate", V(0, 20, 0), nil, V(10, 1, 4))
			t:select({ p })
			t:button("Use Selected As Road Mesh Template", "Unions / MeshParts")
			t:expectStatus("Road Mesh Template set to")
			t:buildFrom({ V(-120, 0, 60), V(120, 0, 60) })
			t:expectStatus("^Built")
		end,
		views = { { kind = "top" } },
	},
}
