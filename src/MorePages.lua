--[[
	MorePages: What's under More: What You Use, Descriptions, Preview Windows, Updates, Output Window, Presets and Advanced Settings (how the points become a
	path, and the fine tuning), all on one page, Advanced. (Part, Union Or Mesh is put among them later: see PieceFields.)
	ui: what the panel has for its pages: tabs, its field makers (see PanelFields), section, header, note, row, control and button, and what they work with
	(run, build, setStatus ...), each under the name it has in Panel.
]]

local Config = require(script.Parent.Config)
local Updates = require(script.Parent.Updates)
local Features = require(script.Parent.Features)
local Places = require(script.Parent.Places)

local CLOUD_PLUGIN = Config.CLOUD_PLUGIN
local DEFAULTS = Config.DEFAULTS
local S = Config.S
local save = Config.save

local MorePages: any = {}

function MorePages.lay(ui: any)
	local tabs, add, newLabel, section, header, note, row = ui.tabs, ui.add, ui.newLabel, ui.section, ui.header, ui.note, ui.row
	local control, refreshField, numberField, textField = ui.control, ui.refreshField, ui.numberField, ui.textField
	local toggleField, button, setStatus, run, updatePoints = ui.toggleField, ui.button, ui.setStatus, ui.run, ui.updatePoints
	local updateStyle, applyTab = ui.updateStyle, ui.applyTab

	-- the plugin's own options for this computer first (how the notes read, the preview windows, updates), then the
	-- presets, what everything is made of (laid out further down: see PieceFields), and Advanced Settings: how the points become a path,
	-- and the fine tuning
	tabs.open("Advanced")
	-- (which pages there are: see Places.using, and Features)
	Places.using({
		tabs = tabs, section = section, header = header, note = note, button = button, control = control, newLabel = newLabel, add = add,
		setStatus = setStatus,
	})
	section("Descriptions")
	do
		-- (a choice of two, switched by a click either way; not a road setting: see tabs.notes)
		local descriptions = control(row("Descriptions"), "TextButton")
		local function show()
			descriptions.Text = if tabs.notes.full then "< Full >" else "< Short >"
		end
		show()
		for _, clicked in { descriptions.MouseButton1Click, descriptions.MouseButton2Click } do
			clicked:Connect(function()
				tabs.notes.set(not tabs.notes.full)
				show()
				setStatus(if tabs.notes.full
					then "Descriptions: Full. Every note under the settings shows in full."
					else "Descriptions: Short. Each note shows a line (More under it shows the rest).")
			end)
		end
	end
	note(
		"Descriptions: Short (the default) shows a line about each setting, More under it the whole note (Less folds "
			.. "it again); Full shows every note in full. Kept for this computer, like Preview Windows (no road keeps it, "
			.. "and Reset All Settings leaves it).",
		"Short: a line each (More shows the rest). Full: every note in full."
	)
	section("Preview Windows")
	do
		-- (not a road setting: see Config.Previews)
		local previews = control(row("Preview Windows"), "TextButton")
		previews.Text = if Config.Previews.on then "On" else "Off"
		previews.MouseButton1Click:Connect(function()
			Config.Previews.set(not Config.Previews.on)
			previews.Text = if Config.Previews.on then "On" else "Off"
			setStatus(if Config.Previews.on
				then "Preview windows on: all of the previews show again."
				else "Preview windows off: all of the previews stay closed (every list works as before).")
		end)
	end
	note(
		"Preview Windows (on by default): the Material Preview (a material pointed at in a list), and every preview a Show ... Preview "
			.. "button opens (banking, markings, medians, barriers and guardrails, driveways, parking, transit and HOV lanes, speed "
			.. "bumps, crosswalks, manholes, storm drains and cul-de-sacs, bridges, tunnels, rails, level crossings, trams and "
			.. "stops), each a 3D view. Turn it off if your computer's graphics struggle "
			.. "with them: they close and stay closed, and nothing is built for them. Kept for this computer, apart from the "
			.. "settings (no road keeps it, and Reset All Settings leaves it).",
		"3D preview windows (materials, bridges, tunnels, barriers, markings, lanes, rails and more): turn them off if "
			.. "graphics struggle."
	)
	-- (a copy from the Creator Store is kept up to date by Studio: no Updates section, see Updates)
	if not CLOUD_PLUGIN then
		section("Updates")
		do
			-- (not a road setting either: see Updates)
			local updates = control(row("Check For Updates"), "TextButton")
			updates.Text = if Updates.enabled() then "On" else "Off"
			updates.MouseButton1Click:Connect(function()
				Updates.setEnabled(not Updates.enabled())
				updates.Text = if Updates.enabled() then "On" else "Off"
				setStatus(if Updates.enabled()
					then "Check For Updates on: the panel tells you when a newer Road Builder is out."
					else "Check For Updates off: Road Builder won't look for a newer version by itself (Check For "
						.. "Updates Now still does).")
			end)
		end
		button("Check For Updates Now", function()
			run(function()
				Updates.checkNow(setStatus)
			end)
		end)
		note(
			"Check For Updates (on by default): a copy of Road Builder installed from a file never updates itself, so "
				.. "when the panel opens (at most every 6 hours) it asks SR Studios' website (sr-studios.onrender.com) for the "
				.. "latest release, or GitHub (api.github.com) if the website doesn't answer, and while that's newer than this "
				.. "copy (" .. Config.VERSION_NAME .. ") a banner slides up at the bottom of the panel to say so. Its Download Update gets it from GitHub and opens a save window: save it in your Plugins "
				.. "folder (on Windows, type %LOCALAPPDATA%\\Roblox\\Plugins as the file name and press Enter) as Roblox "
				.. "XML Model Files (*.rbxmx), in place of this copy's file, then restart Studio; its Details show how to "
				.. "get it by hand, and × hides it until a newer version. Nothing but the requests is sent. "
				.. "Studio may ask whether Road Builder may reach those two (downloading: release-assets.githubusercontent.com "
				.. "too, and whether it may write scripts): allow it (Plugins tab > Manage Plugins changes it later). Check For Updates Now looks at once. Kept for this "
				.. "computer, like Preview Windows.",
			"Tells you when a newer Road Builder is out, and gets it. Allow sr-studios.onrender.com and api.github.com if Studio asks."
		)
	end
	section("Output Window")
	-- (each kind of line Road Builder writes in Studio's Output on or off: see Config.Output)
	for _, kind in { { "Errors", "errors" }, { "Warnings", "warnings" }, { "General Logs", "logs" } } do
		local toggle = control(row(kind[1]), "TextButton")
		toggle.Text = if Config.Output.on[kind[2]] then "On" else "Off"
		toggle.MouseButton1Click:Connect(function()
			Config.Output.set(kind[2], not Config.Output.on[kind[2]])
			toggle.Text = if Config.Output.on[kind[2]] then "On" else "Off"
			setStatus(string.format("%s in the Output window: %s.", kind[1],
				if Config.Output.on[kind[2]] then "on" else "off"))
		end)
	end
	note(
		"What Road Builder writes in Studio's Output window (View > Output). Errors (on by default): an action that "
			.. "failed, with where it happened (the status says what went wrong either way). Warnings (on): something "
			.. "built otherwise than set, as a custom material that can't be found (the default used instead). General "
			.. "Logs (off): a line for what each action did (its last status) and for each check for updates. Kept for "
			.. "this computer, like Preview Windows.",
		"What Road Builder writes in the Output window: errors, warnings, and a log of what it did."
	)
	section("Presets")
	-- Puts values (setting -> value) on the panel at once: each field showing it, kept, and what follows from them
	-- (the placed points' bars, which tabs show, the roundabout summary) brought up to date.
	local function setMany(values: any)
		-- (a Generated Mesh picked before, its warning still open: not any more)
		if tabs.meshWarning then
			tabs.meshWarning.drop()
		end
		for k, v in values do
			if DEFAULTS[k] ~= nil then
				S[k] = if type(v) == "table" then table.clone(v) else v
			end
		end
		-- (what's of a tab that's turned off stays off; everything reset, it comes back so too)
		if values == DEFAULTS then
			Features.reset()
		end
		Features.hold()
		Config.noUploads(S)
		for k in DEFAULTS do
			if refreshField[k] then
				refreshField[k]()
			end
		end
		save()
		updateStyle()
		updatePoints()
		if tabs.ringSummary then
			tabs.ringSummary()
		end
	end
	note(
		"Detail presets set how much detail roads are built with, several settings at once (the rest stay as they "
			.. "are). Simple: plain sidewalks without ramps, two-line crosswalks, no bike symbols, corners in fewer pieces "
			.. "and simplified curves, for the fewest parts. Standard: those settings back at their defaults. Detailed: "
			.. "Detailed sidewalks (rounded curbs, joints, ramps at corners with raised domes), rounder corners and finer "
			.. "curves, for the most detail. Roads built already keep their own: rebuild one to give it the panel's.",
		"Sets how much detail roads get, several settings at once: Simple (fewest parts) to Detailed."
	)
	for _, name in { "Simple", "Standard", "Detailed" } do
		button("Detail Preset: " .. name, function()
			run(function()
				setMany(Config.DETAIL_PRESETS[name])
				setStatus(string.format("Detail preset %s: the next road you build (or Rebuild Last Road) has %s.", name,
					if name == "Simple" then "the least detail, in the fewest parts"
						elseif name == "Detailed" then "the most detail"
						else "the default detail"))
			end)
		end)
	end
	-- (Advanced Settings: every setting on every tab back to its default; how the points become a path; then the fine
	-- tuning, each under a heading of its own)
	tabs.advanced = section("Advanced Settings")
	header("Reset Everything")
	-- (pressed twice within 4 seconds, so one stray click changes nothing)
	local armed, arming = false, 0
	local resetAll: any
	resetAll = button("Reset All Settings", function()
		run(function()
			arming += 1
			if not armed then
				armed = true
				local mine = arming
				resetAll.Text = "Click Again To Reset Every Setting"
				setStatus("Reset All Settings puts every setting on every page back to its default: press it again to do it.")
				task.delay(4, function()
					if arming == mine then
						armed = false
						resetAll.Text = "Reset All Settings"
					end
				end)
				return
			end
			armed = false
			resetAll.Text = "Reset All Settings"
			setMany(DEFAULTS)
			setStatus("Every setting is back to its default. Roads built already keep their own settings.")
		end)
	end)
	note("Reset All Settings: every setting on every page back to its default (press it twice). Roads built already "
		.. "keep their own settings.")
	header("Path")
	numberField("Height Offset", "HeightOffset", -100, 100)
	toggleField("Smooth Curves", "Smooth", updatePoints)
	numberField("Curve Tolerance (studs)", "CurveTolerance", 0.01, 10, nil, updatePoints)
	toggleField("Simplify Curves & Inclines", "Simplify", updatePoints)
	numberField("Simplified Curve Step (degrees)", "SimplifyAngle", 1, 45, nil, updatePoints)
	toggleField("Smooth Climbing Bends", "SmoothSlopes")
	numberField("Max Bend Between Pieces (degrees)", "SmoothAngle", 0.25, 30)
	numberField("Slope Step (studs)", "SlopeTolerance", 0.01, 10)
	toggleField("Closed Loop", "Closed", updatePoints)
	note(
		"Smooth Climbing Bends (Generated roads with part markings): no steps on hills and climbing bends. A road that "
			.. "turns while it climbs is twisted, so its pieces there are laid as triangles (wedges) instead of flat parts, "
			.. "and every piece meets the next at no more than the Max Bend, so crests, dips and climbing bends shade "
			.. "smoothly. Lower it for an even smoother look at more parts (steep, tight bends such as spiral ramps cost "
			.. "the most: their inner edge climbs much steeper than the outer, and the triangles are cut into strips to "
			.. "follow that); raise it for fewer. Flat roads and even grades get no extra parts. With it off, and for "
			.. "templates, custom-mesh roads and texture markings, Slope Step is the largest step allowed where flat parts "
			.. "meet. Heights between waypoints never swing past them, so a road on the ground stays on it up to a bridge; "
			.. "and round a bend too tight for the road's width (its inside, sidewalks too, running less than half as far "
			.. "as its middle, or folding into a sharp corner) a Smooth Curves road climbs less and climbs more on the "
			.. "straighter ground either side instead, so the inside never stands up steep.",
		"Smooth Climbing Bends keeps hills and turning climbs free of steps (a few more parts there)."
	)
	note(
		"Simplify Curves & Inclines: far fewer parts (often a third to half), still without gaps or steps. Each piece "
			.. "takes up to the Simplified Curve Step of a bend whatever its radius, cutting the curve by up to a sixteenth "
			.. "of the road's width; crests and climbing bends may fold by up to half the step between pieces, and climbing "
			.. "bends get at most one extra strip. Heights still stay within the Curve Tolerance. A smaller step looks "
			.. "rounder (10 is close to realistic on tight curves), a larger one saves more parts.",
		"Simplify Curves & Inclines: far fewer parts on curves and slopes, a little less round."
	)
	header("Fine Tuning")
	note(
		"Fine tuning, kept with each road like its other settings (a road rebuilds with its own). The defaults "
			.. "suit nearly every road."
	)
	local ADVANCED_KEYS = {
		"LevelBends", "ShoulderLift", "LevelStep", "LevelGap", "SmoothStep",
		"MaxStrips", "FlatGrade", "FoldGap", "JointHole", "Straighten", "BarrierSink", "MinJoinAngle", "CurbCap",
		"PointBarHeight", "PointBarLength", "ArrowTexture",
	}
	toggleField("Level Flat Bends", "LevelBends")
	note(
		"On: where the road bends (on the flat, or climbing with Smooth Climbing Bends), its pieces are cut back to "
			.. "the inside of the bend and a wedge fills each side out to the corner, so nothing overlaps and on the "
			.. "flat the surface stays perfectly level (2 parts more per bend; a sharp "
			.. "corner past the Miter Limit takes 4 wedges instead of its cylinder). Off: the pieces overlap there "
			.. "instead, every other one a Level Step higher so they don't flicker (fewer parts; round a tight curve, "
			.. "where a piece's corner reaches past the next, a third or fourth height too).",
		"Level Flat Bends on: bends perfectly level (2 parts more each); off: overlapping pieces."
	)
	numberField("Level Step (overlapping pieces)", "LevelStep", 0.001, 0.5)
	numberField("Smooth Step (climbing bends)", "SmoothStep", 0.001, 1)
	numberField("Most Strips Per Climbing Bend", "MaxStrips", 1, 32, true)
	numberField("Flat Below Grade", "FlatGrade", 0, 0.2)
	numberField("Separate Levels Beyond (studs)", "LevelGap", 0.5, 100)
	note(
		"Level Step: how far apart pieces that overlap are set (sharp corners and bends with Level Flat Bends off, "
			.. "textured roads"
			.. (if CLOUD_PLUGIN
				then ""
				else "; a road made into meshes, Road Built From set to Generated Mesh, lays them level instead, as faces in one mesh "
					.. "don't flicker")
			.. "). Smooth Step: the biggest step a climbing bend may leave before its pieces are laid as "
			.. "triangles (and a strip along it, a sidewalk, a raised median, bike lane paint, before its runs are too). "
			.. "Most Strips: how finely those triangles may be cut across the road (finer on a banked road over 192 "
			.. "studs wide, by as much as it's wider). Flat Below Grade: "
			.. "pieces climbing less than this (rise over run) count as flat. Separate Levels Beyond: road "
			.. "surfaces further apart in height than this are separate levels (bridges, spirals, overpasses).",
		"How overlapping pieces are layered and climbing bends cut. The defaults suit nearly every road."
	)
	numberField("Emergency Lane Surface Lift", "ShoulderLift", 0.005, 1)
	numberField("Line Fold Gap", "FoldGap", 0.005, 1)
	note(
		"Emergency Lane Surface Lift: how far over the road an emergency lane's own surface sits, and a bike lane's, a bus or HOV lane's and parking's; at "
			.. "most three quarters as high as the lines (Marking Height Above Road), which always lie over them. Line Fold Gap: a line crossing the fold "
			.. "of a piece laid as triangles, or a dash across a crest or dip, bends with the road where it would "
			.. "sit further off than this. (How high and thick markings are: Road > Markings.)",
		"How high lane surfaces (bike, bus, parking) sit, and how closely lines follow a road's ups and downs."
	)
	numberField("Barrier Joint Hole", "JointHole", 0, 0.2)
	numberField("Barrier Line Straightening", "Straighten", 0, 1)
	numberField("Barrier Depth Into Road", "BarrierSink", 0.01, 10)
	note(
		"Barrier Joint Hole: on slopes, barrier boxes can only meet exactly at one height; this is the widest slit "
			.. "allowed at a joint before they meet higher or lower instead. Barrier Line Straightening: a barrier "
			.. "(or sidewalk) skips bends in its line smaller than this, for fewer parts. Barrier Depth Into Road: how "
			.. "far concrete barriers and guardrail posts reach down into the road under them (more where it steps), "
			.. "never further than a hair above its bottom, so they never show underneath it.",
		"How barriers meet on slopes, skip tiny bends and reach into the road."
	)
	numberField("Min Intersection Angle (degrees)", "MinJoinAngle", 5, 85)
	numberField("Max Curb Return (corner radii)", "CurbCap", 0.5, 10)
	note(
		"Roads crossing at a shallower angle than Min Intersection Angle make no intersection. A curb return at a "
			.. "sharp corner reaches at most Max Curb Return corner radii along each edge.",
		"Roads meeting at a shallower angle don't join; a sharp corner's curb return is capped."
	)
	numberField("Placed Point Bar Height", "PointBarHeight", 0.05, 5, false, updatePoints)
	numberField("Placed Point Bar Depth", "PointBarLength", 0.2, 20, false, updatePoints)
	textField("Arrow Texture ID (optional)", "ArrowTexture", "rbxassetid://...")
	note(
		"Placed points shown as bars (Show Placed Points As, Build page: Point Settings) are Placed Point Bar Height thick and Placed Point Bar Depth "
			.. "along the road. Arrow Texture ID: an image of your own for the arrows on them (Lane Arrows On Points, there too) and "
			.. "on traffic nodes (Traffic > AI Traffic), drawn pointing up. It shows in its own colors, so make it dark: the points' bars "
			.. "are white.",
		"The bars placed points show as, and an image of your own for their arrows."
	)
	tabs.ungroup()
	button("Reset Advanced Settings", function()
		for _, key in ADVANCED_KEYS do
			S[key] = DEFAULTS[key]
			if refreshField[key] then
				refreshField[key]()
			end
		end
		save()
		updatePoints()
		setStatus("Advanced settings back to their defaults.")
	end)
	applyTab("Path And Fine Tuning", "path and fine tuning", table.clone(tabs.fields.Advanced), nil, nil, nil, true)
end

return MorePages
