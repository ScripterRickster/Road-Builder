--[[
	GroundTab: The Terrain tab (GroundTab.tab), built apart from buildPanel (at the type checker's budget): what's done with the ground under and beside
	roads and tracks (see Ground), with templates for that (see SettingTemplates) and a preview (see GroundPreview); points laid on the ground (see
	PlacedPoints.layOnGround); giving built roads these settings; and the ground as it was before them: put back, or kept no longer (see GroundBook). First
	what keeps the grass off a road, and gives that to one that's there: what most come for. A setting that counts for nothing as things are doesn't show.
]]

local Config = require(script.Parent.Config)
local Ground = require(script.Parent.Ground)
local GroundBook = require(script.Parent.GroundBook)
local GroundPreview = require(script.Parent.GroundPreview)
local LightsTab = require(script.Parent.LightsTab)
local PlacedPoints = require(script.Parent.PlacedPoints)
local RoadData = require(script.Parent.RoadData)
local SettingTemplates = require(script.Parent.SettingTemplates)

local S = Config.S
local GROUND = Config.GROUND

local GroundTab: any = {}

local FORGET, SURE = "Forget The Old Ground", "Click Again To Forget It"

-- The tab open laid out with ui's field makers and actions (see StreetTab.tab; and line: see PlacedPoints.layOnGround).
function GroundTab.tab(ui: any)
	local function number(text: string, key: string)
		ui.numberField(text, key, GROUND.RANGES[key][1], GROUND.RANGES[key][2])
	end

	--------------------------------------------------------------------------------
	ui.section("Ground Under Roads")
	ui.choiceField("Ground Under Roads", "GroundMode", GROUND.MODES, function(before: string)
		if S.GroundMode ~= before then
			ui.setStatus("That's for the roads you build next. One that's there already: select it and press Apply Terrain Settings To Selected Roads.")
		end
	end)
	ui.note(
		"What happens to your terrain when you build a road or a railway track. Leave It: nothing. Keep It Off The Road: ground that stands over the "
			.. "road is cut away, and no grass grows through it. Fit It To The Road: that too, and where the road floats, the ground comes up to it. What's 14 "
			.. "studs or more over the road, with air between, stays: a cave's roof, a natural arch. A road that's there already changes once you select it and "
			.. "press Apply Terrain Settings To Selected Roads, below. Stations, stops and platforms don't change the ground.",
		"Grass on your road? Pick Keep It Off The Road. Does it float? Pick Fit It To The Road."
	)
	ui.previewButton("Terrain Preview", GroundPreview)

	ui.applyTab("Terrain", "terrain", nil, nil, { said = "those under Points On The Ground", LineSteepest = true, LineSmooth = true }, true)

	--------------------------------------------------------------------------------
	-- (only there while the ground is changed at all)
	local detail = ui.section("Materials And Slopes")
	local before = ui.refreshField.GroundMode
	ui.refreshField.GroundMode = function()
		before()
		detail.Visible = GROUND.asked(S)
	end
	detail.Visible = GROUND.asked(S)
	ui.choiceField("Under And Beside It", "GroundUnder", GROUND.UNDER)
	number("How Far Beside It (studs)", "GroundBeside")
	ui.choiceField("Strip Beside It", "GroundStrip", GROUND.STRIPS)
	number("How Deep (studs)", "GroundDepth")
	ui.note(
		"Under And Beside It: what the ground there is made of. As It Is But No Blades turns Grass into Leafy Grass, which looks nearly the same but has "
			.. "no blades. The rest stays as it is. (Is your grass another color? Give Leafy Grass the same: click Terrain in the Explorer, then Material "
			.. "Colors in Properties.) How Far Beside It: how wide the flat strip along each side is. Strip Beside It: another material for that strip. How "
			.. "Deep: how thick all this is. You only see that where somebody digs.",
		"What the ground under the road is made of, and the flat strip along each side."
	)
	number("Side Slope (studs out for 1 up)", "GroundSlope")
	ui.choiceField("Slopes Made Of", "GroundSlopeAs", GROUND.SLOPES)
	number("Most To Cut Or Fill (studs)", "GroundMost")
	ui.note(
		"From the strip on, the ground slopes up or down to where it was. Side Slope: how far out it goes for each stud up. 1 is steep, 10 is very gentle. "
			.. "Slopes Made Of: what they're made of. Most To Cut Or Fill: where the ground is further from the road than this, it stays as it is, and the "
			.. "status says so. A tunnel or a bridge is better there. (In a big place with streaming on, thin ground may not show from far away.)",
		"How steep the slopes beside it are, what they're made of, and how high they may get."
	)
	ui.choiceField("In Water", "GroundWater", GROUND.WATERS)
	LightsTab.only(ui, detail, { "GroundMode" }, function(): boolean
		return S.GroundMode == GROUND.MODES[3]
	end)
	ui.toggleField("Put It Back Afterwards", "GroundKeep")
	ui.note(
		"In Water (with Fit It To The Road): Fill It In builds a bank up through the water, for a causeway or a dam. Put It Back Afterwards: your place "
			.. "remembers the ground from before the road (in ServerStorage: players never load it). It comes back when you delete the road, or move it and build "
			.. "it again. What you've changed there by hand since then stays, and so does new terrain you've made there (Clear, Generate, Import). Off: only Undo "
			.. "brings it back.",
		"What happens in water, and whether the old ground comes back when the road goes, or is built again elsewhere."
	)

	SettingTemplates.section(ui, "Terrain Templates", { "Terrain" }, "Apply Terrain Settings To Selected Roads")

	--------------------------------------------------------------------------------
	ui.section("Points On The Ground")
	number("Steepest (%)", "LineSteepest")
	ui.choiceField("How Closely", "LineSmooth", GROUND.CLOSELY)
	ui.button("Lay Points On The Ground", function()
		PlacedPoints.layOnGround(ui)
	end)
	ui.note(
		"Lay Points On The Ground moves points up or down so that your road follows the ground, and little has to be cut away or filled up. It takes the "
			.. "points you've placed, and the road you've built from them. Or select points, or built roads, first: then it takes those. "
			.. "Steepest: how much it may climb. 8 is 8 studs up in 100. How Closely: Closely goes up and down with small bumps, Evenly only with "
			.. "hills, Gently only with big ones.",
		"Makes placed points, or selected roads, follow the ground, but never steeper than you say."
	)

	--------------------------------------------------------------------------------
	ui.section("The Ground As It Was")
	ui.button("Put The Ground Back Under Selected Roads", function()
		ui.run(function()
			local recs = RoadData.selected(Config.Selection:Get())
			if #recs == 0 then
				error("Select a built road or railway track (any part of it) first.", 0)
			end
			local ids = {}
			for _, rec in recs do
				if GroundBook.has(rec.id) then
					table.insert(ids, rec.id)
				end
			end
			-- (kept for a road that hasn't changed any: nothing to put back either)
			local ready, done = if #ids > 0 then Ground.restore(ids) else nil, nil :: any
			if not ready or ready.back == 0 then
				error("There's no old ground to put back there: these roads haven't changed it, or it wasn't kept (see Put It Back Afterwards).", 0)
			end
			ui.record("Put The Ground Back", function()
				done = Ground.apply(ready)
			end)
			local left = if done and done.left then done.left else {}
			ui.setStatus(string.format("The ground is as it was before %s.%s Build %s again, and it's changed again: for that not to happen, set Ground "
				.. "Under Roads to Leave It and press Apply Terrain Settings To Selected Roads.",
				if #ids == 1 then "that road" else string.format("those %d roads", #ids),
				if #left > 0 then " " .. table.concat(left, " ") else "", if #ids == 1 then "it" else "them"))
		end)
	end)
	-- (pressed twice within 4 seconds, as nothing brings it back but Undo)
	local armed, arming = false, 0
	local forget: any
	forget = ui.button(FORGET, function()
		ui.run(function()
			arming += 1
			if not Config.ServerStorage:FindFirstChild(GROUND.FOLDER) then
				armed, forget.Text = false, FORGET
				error("There's no old ground kept in this place.", 0)
			end
			if not armed then
				local mine = arming
				armed, forget.Text = true, SURE
				ui.setStatus("Forget The Old Ground: the ground stays as it is now, and can't be put back any more. Press it again to do it.")
				task.delay(4, function()
					if arming == mine then
						armed, forget.Text = false, FORGET
					end
				end)
				return
			end
			armed, forget.Text = false, FORGET
			ui.record(FORGET, GroundBook.forget)
			ui.setStatus("The old ground is forgotten: your terrain stays as it is now, also when a road goes, or is built again elsewhere.")
		end)
	end)
	ui.note(
		"Put The Ground Back Under Selected Roads: the ground is as it was before them, and the roads stay. Forget The Old Ground (press it twice): what's "
			.. "kept of the ground from before all your roads is thrown away, which makes the place smaller. The ground stays as it is now, but can't be put "
			.. "back any more.",
		"Brings back the ground from before a road, or stops keeping it."
	)
end

return GroundTab
