--!nocheck
-- The panel itself: the tutorials, every tab and kind of field, the Material Preview and Color Picker windows.

local DataTypes = require("../mock/DataTypes")
local Shapes = require("../lib/Shapes")
local V = Shapes.V

local function tutorialButton(t, name)
	local card = t:footer():FindFirstChild("Tutorial")
	local b = card and card:FindFirstChild(name, true)
	return if b and t:visible(b) then b else nil
end

return {
	{
		name = "ui_tutorial_quick",
		tutorial = true,
		about = "First time the panel opens: the tutorial is offered (Welcome); Quick runs, its steps watched as time "
			.. "passes, each gone on from with Next until Finish.",
		run = function(t)
			t:advance(0.5)
			local quick = tutorialButton(t, "Next")
			t:expect(quick and quick.Text == "Quick", "the tutorial should be offered when the panel first opens")
			t:click(quick)
			for _ = 1, 60 do
				t:advance(0.6)
				local nextButton = tutorialButton(t, "Next")
				if not nextButton then
					break
				end
				t:click(nextButton)
			end
			t:expectStatus("^Tutorial finished")
		end,
	},
	{
		name = "ui_tutorial_in_depth",
		about = "Start Tutorial (Build tab), In-Depth: through its steps tab by tab, back two, then Quit Tutorial.",
		run = function(t)
			t:button("Start Tutorial", "Build")
			local inDepth = tutorialButton(t, "InDepth")
			t:expect(inDepth ~= nil, "Start Tutorial should offer In-Depth")
			t:click(inDepth)
			for _ = 1, 30 do
				t:advance(0.6)
				local nextButton = tutorialButton(t, "Next")
				if not nextButton or nextButton.Text == "Finish" then
					break
				end
				t:click(nextButton)
			end
			t:click(tutorialButton(t, "Back"))
			t:click(tutorialButton(t, "Back"))
			t:click(tutorialButton(t, "Quit"))
			t:expectStatus("^Tutorial ended")
		end,
	},
	{
		name = "ui_panel_tour",
		about = "Every tab opened; choices cycled forward and back (right-click), the Build kind too; a material list "
			.. "dropped down with the Material Preview following the mouse over it; the Color Picker opened from a "
			.. "swatch, a colour dragged on its square, typed as hex, reverted and typed again, then Done; Road Style "
			.. "Model Template hides the generated-only tabs and Generated shows them again; a road built at the end.",
		run = function(t)
			for _, tab in { "Build", "Road", "Markings", "Median", "Barriers", "Sidewalks", "Bike Lanes", "Intersections",
				"Emergency", "Platform", "Ramps", "Roundabouts", "Unions / MeshParts", "Advanced" } do
				t:tab(tab)
			end
			local center = t:field("Markings", "Center Line")
			t:click(center)
			t:rightClick(center)
			t:rightClick(center)
			t:expect(center.Text == "< None >", "right-clicking a choice should step back, shows " .. center.Text)
			t:set("Markings", "Center Line", "Solid")
			local kind = t:field("Build", "Build")
			t:rightClick(kind)
			t:expect(kind.Text == "< Roundabout >", "right-clicking Build should step back to Roundabout")
			t:click(kind)
			-- the material list and its preview
			local mat = t:field("Road", "Material")
			t:click(mat)
			local list = mat.Parent:FindFirstChild("List")
			t:expect(list ~= nil, "the material list should drop down")
			t.fire(list:FindFirstChild("Slate"), "MouseEnter")
			t:check("hovering a material")
			local preview = t.world.widgets.RoadBuilderMaterialPreview
			t:expect(preview ~= nil and preview.Enabled, "the Material Preview window should open")
			t.fire(list, "MouseLeave")
			t:click(list:FindFirstChild("Granite"))
			t:expect(mat.Text == "Granite", "picking Granite should set it")
			-- the color picker
			local colorRow = t:field("Road", "Color (R, G, B)").Parent
			t:click(colorRow:FindFirstChild("Swatch"))
			local picker = t.world.widgets.RoadBuilderColorPicker
			t:expect(picker ~= nil and picker.Enabled, "the Color Picker should open")
			local square = picker:FindFirstChild("Square", true)
			local at = square.AbsolutePosition + square.AbsoluteSize * 0.3
			local input = { UserInputType = t.rt.Enum.UserInputType.MouseButton1, Position = DataTypes.Vector3.new(at.X, at.Y, 0) }
			t.fire(square, "InputBegan", input)
			t:check("pressing on the colour square")
			t.fire(square, "InputChanged", { UserInputType = t.rt.Enum.UserInputType.MouseMovement,
				Position = DataTypes.Vector3.new(at.X + 20, at.Y + 10, 0) })
			t:check("dragging on the colour square")
			t.fire(square, "InputEnded", input)
			t:check("letting go of the colour square")
			local hex = picker:FindFirstChild("Hex", true)
			hex.Text = "FF8800"
			t.fire(hex, "FocusLost", true)
			t:check("typing a hex colour")
			t.fire(picker:FindFirstChild("Revert", true), "MouseButton1Click")
			t:check("Revert")
			hex.Text = "3366CC"
			t.fire(hex, "FocusLost", true)
			t.fire(picker:FindFirstChild("Done", true), "MouseButton1Click")
			t:check("Done")
			t:expect(t:get("Road", "Color (R, G, B)") == "51, 102, 204", "the road color should be 51, 102, 204, is "
				.. t:get("Road", "Color (R, G, B)"))
			-- the style hides and shows tabs
			t:set("Road", "Road Style", "Model Template")
			local bar = t:widget():FindFirstChild("Frame")
			local markingsTab
			for _, f in t:widget():GetChildren() do
				if f.ClassName == "Frame" and f:FindFirstChild("Markings") then
					markingsTab = f:FindFirstChild("Markings")
				end
			end
			t:expect(markingsTab and not markingsTab.Visible, "the Markings tab should hide for Model Template roads")
			t:set("Road", "Road Style", "Generated")
			t:expect(markingsTab.Visible, "the Markings tab should show again")
			t:buildFrom({ V(-100, 0, 0), V(100, 0, 0) })
			t:expectStatus("^Built")
		end,
		expect = { pavements = 1 },
	},
}
