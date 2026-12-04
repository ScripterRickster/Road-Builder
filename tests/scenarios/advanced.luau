--!nocheck
-- The Advanced tab: the path settings and every tuning value. The tuning values are what the split turned into one
-- shared table (Tuning): these scenarios build with them changed, and make a road rebuild with its own (withSettings
-- swapping them for every module) while the panel has others.

local Shapes = require("../lib/Shapes")
local V = Shapes.V

local TUNING = {
	{ "Level Step (overlapping pieces)", 0.05 },
	{ "Smooth Step (climbing bends)", 0.04 },
	{ "Most Strips Per Climbing Bend", 4 },
	{ "Flat Below Grade", 0.02 },
	{ "Separate Levels Beyond (studs)", 6 },
	{ "Marking Thickness", 0.25 },
	{ "Marking Height Above Road", 0.12 },
	{ "Emergency Lane Surface Lift", 0.09 },
	{ "Line Fold Gap", 0.06 },
	{ "Barrier Joint Hole", 0.02 },
	{ "Barrier Line Straightening", 0.12 },
	{ "Barrier Depth Into Road", 0.4 },
	{ "Min Intersection Angle (degrees)", 32 },
	{ "Max Curb Return (corner radii)", 3.5 },
	{ "Placed Point Bar Height", 0.7 },
	{ "Placed Point Bar Depth", 3 },
}

local function setTuning(t)
	for _, f in TUNING do
		t:set("Advanced", f[1], f[2])
	end
end

local function equipped(t)
	t:set("Road", "Width", 44)
	t:set("Markings", "Lanes Per Direction", 2)
	t:set("Median", "Median Type (two-way)", "Painted")
	t:set("Barriers", "Median Barrier (two-way)", true)
	t:set("Barriers", "Left Edge Barrier", true)
	t:set("Barriers", "Right Edge Barrier", true)
	t:set("Emergency", "Left Emergency Lane", true)
	t:set("Emergency", "Emergency Lane Surface", "Custom")
end

local function plain(t)
	t:set("Road", "Width", 24)
	t:set("Markings", "Lanes Per Direction", 1)
	t:set("Median", "Median Type (two-way)", "None")
	t:set("Barriers", "Median Barrier (two-way)", false)
	t:set("Barriers", "Left Edge Barrier", false)
	t:set("Barriers", "Right Edge Barrier", false)
	t:set("Emergency", "Left Emergency Lane", false)
end

return {
	{
		name = "advanced_tuning_all",
		about = "Every tuning value changed (Level Step, Smooth Step, Most Strips, Flat Below Grade, Separate Levels, "
			.. "Marking Thickness and Height, Emergency Lane Surface Lift, Line Fold Gap, Barrier Joint Hole, Straightening "
			.. "and Depth, Min Intersection Angle, Max Curb Return, Placed Point Bar Height and Depth), then a climbing, "
			.. "curving road with barriers and a custom emergency lane, a road crossing it at a slant, and placed points "
			.. "showing as bars.",
		run = function(t)
			setTuning(t)
			equipped(t)
			t:buildFrom({ V(-200, 0, 0), V(-60, 0, 60), V(80, 6, 0), V(200, 10, 70) })
			plain(t)
			t:buildFrom({ V(-110, 0, -150), V(10, 0, 140) })
			t:place({ V(-150, 0, 160), V(-40, 0, 200), V(60, 0, 170) }, true)
		end,
		expect = { pavements = 1 },
		views = { { kind = "top" }, { kind = "iso" }, { kind = "iso", center = V(-30, 1, 45), size = 80, label = "iso_zoom" } },
	},
	{
		name = "advanced_tuning_per_road",
		about = "A road built with changed tuning values; Reset Advanced Settings; a road built across it: the first is "
			.. "rebuilt for the intersection with its own tuning, the second with the defaults. Then Use Selected Road's "
			.. "Settings on the first puts its tuning back on the panel for a third road.",
		run = function(t)
			setTuning(t)
			equipped(t)
			t:buildFrom({ V(-200, 0, 0), V(-60, 0, 60), V(80, 6, 0), V(200, 10, 70) })
			local first = t:roads()[1]
			t:button("Reset Advanced Settings", "Advanced")
			t:expectStatus("Advanced settings back to their defaults")
			t:expect(t:get("Advanced", "Level Step (overlapping pieces)") == "0.02", "Level Step should be back to 0.02")
			plain(t)
			t:buildFrom({ V(-110, 0, -150), V(10, 0, 140) })
			t:expectStatus("Updated 1 connected")
			t:button("Rebuild Last Road (current settings)", "Build")
			local part
			for _, m in t:roads() do
				local data = m:GetAttribute("RoadBuilderData")
				if data and data:find('"LevelStep":0.05') then
					part = m:FindFirstChildWhichIsA("BasePart", true)
				end
			end
			t:expect(part ~= nil, "the first road should keep its own Level Step")
			t:select({ part })
			t:button("Use Selected Road's Settings", "Build")
			t:expect(t:get("Advanced", "Marking Thickness") == "0.25", "the panel should have the first road's tuning")
			t:buildFrom({ V(-200, 0, 260), V(200, 0, 260) })
		end,
		expect = { pavements = 2 },
		views = { { kind = "top" }, { kind = "iso" } },
	},
	{
		name = "advanced_path",
		about = "Path settings: Height Offset 0.5, Curve Tolerance 0.3, Slope Step 0.15 and Smooth Climbing Bends off on a "
			.. "climbing curve (re-fitted to keep its steps within the Slope Step); beside it the same with Smooth "
			.. "Climbing Bends on and a Max Bend of 1 degree.",
		run = function(t)
			t:set("Advanced", "Height Offset", 0.5)
			t:set("Advanced", "Curve Tolerance (studs)", 0.3)
			t:set("Advanced", "Slope Step (studs)", 0.15)
			t:set("Advanced", "Smooth Climbing Bends", false)
			t:buildFrom({ V(-150, 0, 0), V(-40, 6, 70), V(80, 12, 0), V(160, 18, 60) })
			t:set("Advanced", "Smooth Climbing Bends", true)
			t:set("Advanced", "Max Bend Between Pieces (degrees)", 1)
			t:buildFrom({ V(-150, 0, 160), V(-40, 6, 230), V(80, 12, 160), V(160, 18, 220) })
		end,
		expect = { pavements = 2 },
		views = { { kind = "top" }, { kind = "iso" } },
	},
}
