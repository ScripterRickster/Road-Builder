--!nocheck
-- Highway ramps: exits and entrances placed by clicking, lengths applied to a built ramp, a two-lane ramp, a ramp
-- built from selected points between two highways, and one ending on a roundabout.

local Shapes = require("../lib/Shapes")
local V = Shapes.V

local function highway(t, z, x0, x1)
	t:set("Road", "Width", 50)
	t:set("Markings", "Lanes Per Direction", 2)
	t:set("Emergency", "Right Emergency Lane", true)
	t:set("Barriers", "Right Edge Barrier", true)
	t:buildFrom({ V(x0 or -400, 0, z), V(x1 or 400, 0, z) })
end

return {
	{
		name = "ramp_exit_entrance",
		about = "A highway (2 lanes each way, a right emergency lane and barrier), then Build: Highway Ramp, Place Ramp "
			.. "Points: an exit clicked from beside the highway's edge away from it, and an entrance clicked back onto "
			.. "it. Then the exit is selected and its Taper Length changed with Apply Lengths To Selected Ramps.",
		run = function(t)
			highway(t, 0)
			t:kind("Ramp")
			t:button("Place Ramp Points (click the highway, then the ramp)", "Build")
			t:clickAt(V(-150, 0, 27))
			t:expectStatus("^Point 1 is beside the highway's edge")
			t:clickAt(V(-95, 0, 36))
			t:clickAt(V(-40, 0, 64))
			t:clickAt(V(0, 0, 115))
			t:clickAt(V(15, 0, 175))
			t:button("Build Ramp From Placed Points", "Build")
			t:expectStatus("^Built ramp")
			t:button("Place Ramp Points (click the highway, then the ramp)", "Build")
			t:clickAt(V(70, 0, 175))
			t:clickAt(V(85, 0, 115))
			t:clickAt(V(130, 0, 62))
			t:clickAt(V(190, 0, 36))
			t:clickAt(V(245, 0, 27))
			t:expectStatus("Ready")
			t:button("Build Ramp From Placed Points", "Build")
			t:expectStatus("^Built ramp")
			local exit
			for _, m in t:roads() do
				local data = m:GetAttribute("RoadBuilderData")
				if data and data:find('"ramp"') and m:GetPivot().Position.X < 0 then
					exit = m
				end
			end
			t:expect(exit ~= nil, "no exit ramp found")
			t:select({ exit:FindFirstChildWhichIsA("BasePart", true) })
			t:set("Ramps", "Taper Length (per lane)", 40)
			t:button("Apply Lengths To Selected Ramps", "Ramps")
			t:expectStatus("^Rebuilt 1 ramp")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top", maxPx = 1600 }, { kind = "iso", maxPx = 1600 },
			{ kind = "top", center = V(-170, 0, 40), size = 200, label = "zoom_exit", maxPx = 1000 },
			{ kind = "top", center = V(260, 0, 40), size = 200, label = "zoom_entrance", maxPx = 1000 } },
	},
	{
		name = "ramp_two_lanes",
		about = "A two-lane exit (Ramp Lanes 2): its lanes open one at a time over the taper beside the highway.",
		run = function(t)
			highway(t, 0)
			t:kind("Ramp")
			t:set("Build", "Ramp Lanes", 2)
			t:button("Place Ramp Points (click the highway, then the ramp)", "Build")
			t:clickAt(V(0, 0, 27))
			t:clickAt(V(60, 0, 40))
			t:clickAt(V(120, 0, 80))
			t:clickAt(V(150, 0, 160))
			t:button("Build Ramp From Placed Points", "Build")
			t:expectStatus("^Built ramp")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top", maxPx = 1400 }, { kind = "top", center = V(-60, 0, 40), size = 260, label = "zoom_taper" } },
	},
	{
		name = "ramp_between_highways",
		about = "A ramp from one highway to another built from selected points (Build Ramp From Selection: its ends find "
			.. "the highways themselves).",
		run = function(t)
			highway(t, 0)
			t:set("Emergency", "Right Emergency Lane", false)
			t:set("Barriers", "Right Edge Barrier", false)
			t:buildFrom({ V(-400, 0, 260), V(400, 0, 260) })
			t:kind("Ramp")
			t:buildFrom({ V(-150, 0, 27), V(-90, 0, 40), V(-30, 0, 130), V(30, 0, 220), V(90, 0, 233) })
			t:expectStatus("^Built ramp")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top", maxPx = 1400 }, { kind = "iso", maxPx = 1400 } },
	},
	{
		name = "ramp_to_roundabout",
		about = "A ramp from a highway ending on a roundabout's ring: it comes into the ring as an entry of its own "
			.. "(straight in, with curb returns, a crosswalk and a yield line).",
		run = function(t)
			highway(t, 0)
			t:kind("Roundabout")
			t:part("TestCenter", V(0, 0.5, 220))
			t:select({ t.rt.workspace:FindFirstChild("TestCenter") })
			t:button("Build Roundabout At Selection", "Build")
			t:expectStatus("^Built roundabout")
			t:kind("Ramp")
			t:button("Place Ramp Points (click the highway, then the ramp)", "Build")
			t:clickAt(V(-200, 0, 27))
			t:clickAt(V(-140, 0, 40))
			t:clickAt(V(-70, 0, 90))
			t:clickAt(V(-30, 0, 150))
			t:clickAt(V(-8, 0, 178))
			t:button("Build Ramp From Placed Points", "Build")
			t:expectStatus("^Built ramp")
		end,
		expect = { pavements = 1 },
		views = { { kind = "top", maxPx = 1400 }, { kind = "top", center = V(-20, 0, 190), size = 120, label = "zoom_entry" } },
	},
}
