--[[
	RoadPages: The pages about a road and what lies along it: Road, Markings, Median, Barriers and Sidewalks (road; its driveways are DrivewayTab's), Emergency,
	Bike Lanes, Parking and Transit / HOV (lanes). Laid out by the panel in this order, with the Intersections page between the two (see JunctionPages).
	ui: what the panel has for its pages: tabs, its field makers (see PanelFields), section, header, note, row, control and button, and what they work with
	(run, build, setStatus ...), each under the name it has in Panel.
]]

local Config = require(script.Parent.Config)
local Lanes = require(script.Parent.Lanes)
local Templates = require(script.Parent.Templates)
local TemplateAnalysis = require(script.Parent.TemplateAnalysis)
local MarkingTexture = require(script.Parent.MarkingTexture)
local RoadData = require(script.Parent.RoadData)
local Examples = require(script.Parent.Examples)
local GuardrailPreview = require(script.Parent.GuardrailPreview)
local BarrierPreview = require(script.Parent.BarrierPreview)
local MarkingsPreview = require(script.Parent.MarkingsPreview)
local MedianPreview = require(script.Parent.MedianPreview)
local ParkingPreview = require(script.Parent.ParkingPreview)
local LanePreview = require(script.Parent.LanePreview)
local BankPreview = require(script.Parent.BankPreview)

local Selection = Config.Selection
local MATERIALS = Config.MATERIALS
local MARK_MATERIALS = Config.MARK_MATERIALS
local CENTER_STYLES = Config.CENTER_STYLES
local LANE_STYLES = Config.LANE_STYLES
local MARKING_STYLES = Config.MARKING_STYLES
local DRIVE_SIDES = Config.DRIVE_SIDES
local AXES = Config.AXES
local STYLES = Config.STYLES
local TEMPLATES_FOLDER = Config.TEMPLATES_FOLDER
local TEMPLATE_TAGS = Config.TEMPLATE_TAGS
local BARRIER_TYPES = Config.BARRIER_TYPES
local GUARDRAIL_STYLES = Config.GUARDRAIL_STYLES
local MEDIAN_TYPES = Config.MEDIAN_TYPES
local MEDIAN_BARRIER_POSITIONS = Config.MEDIAN_BARRIER_POSITIONS
local BARRIER_FITS = Config.BARRIER_FITS
local BARRIER_MATERIALS = Config.BARRIER_MATERIALS
local SHOULDER_LOOKS = Config.SHOULDER_LOOKS
local CLOUD_PLUGIN = Config.CLOUD_PLUGIN
local S = Config.S
local save = Config.save
local TEMPLATE_CHOICES = Templates.TEMPLATE_CHOICES
local record = Templates.record
local currentTemplate = Templates.currentTemplate
local analyzeRoad = TemplateAnalysis.analyzeRoad
local uploadMarkingTexture = MarkingTexture.uploadMarkingTexture
local PanelParts = Examples.PanelParts

local RoadPages: any = {}

-- Returns the section Model Template: it shows only with that Road Style.
function RoadPages.road(ui: any): any
	local tabs, section, header, note, row, control = ui.tabs, ui.section, ui.header, ui.note, ui.row, ui.control
	local refreshField, pickers, numberField, textField = ui.refreshField, ui.pickers, ui.numberField, ui.textField
	local toggleField, choiceField, materialField, colorField = ui.toggleField, ui.choiceField, ui.materialField, ui.colorField
	local button, setStatus, run, updatePoints, updateStyle = ui.button, ui.setStatus, ui.run, ui.updatePoints, ui.updateStyle
	local generatedSections, previewButton, applyKeys, applyTab = ui.generatedSections, ui.previewButton, ui.applyKeys, ui.applyTab
	local describeTemplate, templateButton = ui.describeTemplate, ui.templateButton

	tabs.open("Road")
	choiceField("Road Style", "Style", STYLES, function()
		updateStyle()
		updatePoints()
	end)
	note(
		"Generated: built from parts, with the settings on these pages. Model Template: a template model swept along "
			.. "the path (the pages only generated roads use are hidden then). Insert Example Road Template puts a working "
			.. "one (a street, a divided road or a highway, as picked) in the Workspace, its parts labelled with what each "
			.. "does, to look at or copy.",
		"Generated: built from these pages' settings. Model Template: a model swept along the path."
	)
	choiceField("Drive On", "DriveOn", DRIVE_SIDES)
	note(
		"Drive On: the side traffic keeps to. Right, as in the US; Left, as in the UK, Japan or Australia: roads are "
			.. "built as the mirror image of the same roads driving on the right, so what traffic decides swaps sides: which "
			.. "way a two-way road's lanes run, which turns cross traffic (see Turn Lanes, Junctions > Intersections), the side ramps "
			.. "leave and join on, the way round a roundabout, a one-way road's Left Edge Line (on its right). What you put "
			.. "on a side stays there (sidewalks, barriers, emergency lanes, bike lanes), and template roads and custom "
			.. "bridges come out as you made them. Roads that meet keep to one side: building one rebuilds those it meets "
			.. "for its side."
			-- (a copy from the Creator Store can't upload the image it makes: see Config.CLOUD_PLUGIN)
			.. (if CLOUD_PLUGIN then "" else " Texture markings need an image made for each side (Create Marking Texture)."),
		"Right, or Left as in the UK, Japan or Australia: roads built as the mirror image."
	)
	-- (put after the road's own settings, below)
	local ownModel = section("Your Own Road Model")
	do
		-- (which example to insert, picked from a list)
		local kinds, pick = { "Street", "Divided Road", "Highway" }, "Street"
		local choice = control(row("Example Template"), "TextButton")
		choice.Text = pick
		pickers.list(choice, {
			names = function()
				return kinds
			end,
			get = function()
				return pick
			end,
			set = function(name: string)
				pick = name
				choice.Text = pick
			end,
		})
		button("Insert Example Road Template", function()
			run(function()
				setStatus(PanelParts.insert("Road", pick))
			end)
		end)
	end
	templateButton("Model", "Custom Template", function(inst)
		return inst:IsA("Model")
	end, function()
		-- (one that can't be a template isn't taken)
		local tpl = analyzeRoad(Selection:Get()[1], S.TemplateAxis)
		S.Template, S.Style = "Custom", "Model Template"
		save()
		refreshField.Template()
		refreshField.Style()
		updateStyle()
		describeTemplate(tpl)
	end, updatePoints)
	note("To build roads out of a model of your own: select it, then press this. It sets Road Style to Model Template.")
	local templateSection = section("Model Template")
	choiceField("Template", "Template", TEMPLATE_CHOICES, function()
		run(describeTemplate, true)
		updatePoints()
	end)
	toggleField("Markings Can Collide", "MarkingsCollide")
	choiceField("Custom Length Axis", "TemplateAxis", AXES, function()
		run(describeTemplate, true)
		updatePoints()
	end)
	button("Insert Template Copy Into Workspace", function()
		run(function()
			local copy = currentTemplate():Clone()
			if not copy then
				error("The template has Archivable turned off.", 0)
			end
			copy:RemoveTag(TEMPLATE_TAGS.Model)
			record("Insert Road Template", function()
				local folder = workspace:FindFirstChild(TEMPLATES_FOLDER)
				if not folder then
					folder = Instance.new("Folder")
					folder.Name = TEMPLATES_FOLDER
					folder.Parent = workspace
				end
				copy:PivotTo(CFrame.new(workspace.CurrentCamera.Focus.Position))
				copy.Parent = folder
			end)
			Selection:Set({ copy })
			setStatus("Inserted '" .. copy.Name .. "'. Edit it, then press 'Use Selected As Custom Template'.")
		end)
	end)
	note(
		"The path runs through the template's pivot, the way its road lies: Road Builder finds that by itself (if it can't be told, "
			.. "as with a square piece, Custom Length Axis says it). What's as long as its road, in one part or in several, in "
			.. "Models or not, follows every bend (tiled if it carries a Decal or is a textured mesh); what's shorter, as a dash, and "
			.. "Models that only stand there, as a lamp or a tree, repeat. Optional attributes on a part or Model: RoadMode = "
			.. "Stretch / Tile / Repeat / Ignore, RoadSpacing = studs between repeats.",
		"The template runs along its pivot's -Z axis (or X): long parts stretch, short ones repeat."
	)

	table.insert(generatedSections, section("Road"))
	numberField("Width", "Width", 1, 2048, nil, updatePoints)
	numberField("Thickness", "Thickness", 0.05, 100)
	materialField("Material", "RoadMaterial", MATERIALS)
	colorField("Color (R, G, B)", "RoadColor")
	numberField("Miter Limit (degrees)", "MiterLimit", 0, 80)
	toggleField("Fill Sharp Corners", "CornerFill")
	toggleField("Cast Shadows (bridges)", "RoadShadows")
	numberField("Lane Merge Taper (along per stud wider)", "MergeTaper", 0, 100)
	note(
		"Click a Material to drop its list down: the built-in materials, then your custom materials (MaterialVariants "
			.. "made in the Material Manager, kept in MaterialService). Point at one to see it in the Material Preview "
			.. "window (unless More > Preview Windows is off), on a sample in the matching Color; click it to pick it. "
			.. "Click a Color's swatch (beside its R, G, B) "
			.. "for the Color Picker: drag in its square and along its hue bar, or type an HTML (hex) color or R, G and B; "
			.. "Revert goes back to the color it opened with.",
		"Click a Material for its list (previewed); a Color's swatch opens a color picker."
	)
	note(
		"Lane merges: where a road is joined end to end to a wider one (say 2 lanes each way into 1), the narrower road "
			.. "widens at the joint to meet it. Its edges, edge lines, sidewalks, barriers, emergency lanes and platform run "
			.. "out at a slant over Lane Merge Taper studs along per stud of width (raise it for a longer, gentler merge), "
			.. "following the road round its bends up to half its length, its lane lines run on into the wider road's, and "
			.. "the lanes it lacks end at the joint. That costs about two parts for the road plus one per line and strip at "
			.. "each such joint (round a bend, a few more: each piece it widens along takes a box and a wedge or two each "
			.. "side). 0 leaves a step instead.",
		"How gently a narrower road widens to meet a wider one it's joined to (0: a step)."
	)

	applyTab("Road", "road", { "Width", "Thickness", "RoadMaterial", "RoadColor", "MiterLimit", "CornerFill", "RoadShadows",
		"MergeTaper" }, true, { said = "not Road Style, its Template or Drive On" })

	table.insert(generatedSections, section("Banked Curves"))
	toggleField("Banked Curves", "BankedCurves", function()
		if S.BankedCurves and (S.MarkingStyle == "Texture" or S.RoadMesh) then
			setStatus("Banked curves are built only with part markings and the road's own pieces: set Markings As to Parts "
				.. "(Road > Markings) and turn Road Uses Custom Mesh off (More > Part, Union Or Mesh). Until then its curves lie level.")
		end
	end)
	choiceField("Bank By", "BankBy", Config.BANK_BY)
	numberField("Max Bank Angle (degrees)", "BankAngle", 0.5, 45)
	numberField("Design Speed (studs / second)", "BankSpeed", 1, 2000)
	numberField("Widest Curve Banked (radius, Fixed Angle)", "BankWidest", 10, 100000)
	numberField("Transition Length (studs, 0 = automatic)", "BankTransition", 0, 2000)
	choiceField("Banked Around", "BankPivot", Config.BANK_PIVOTS)
	note(
		"Banked Curves: each of the road's curves leans in, its outside raised, like a racetrack's or a highway ramp's, "
			.. "everything along the road leaning with it: lanes, lines, sidewalks, barriers, medians, bike, parking, transit "
			.. "and HOV lanes, its platform and a girder bridge under it. Bank By: Design Speed (the default) banks each curve "
			.. "as steeply as traffic going round it at Design Speed needs to stay in its lane by itself (at Roblox's own "
			.. "gravity: tighter curves bank more), up to Max Bank Angle; Fixed Angle banks every curve tighter than Widest "
			.. "Curve Banked by all of Max Bank Angle. The road eases into each bank and out of it over Transition Length "
			.. "studs, most of that before the curve (0: as long as its raised edge takes to climb gently, about 1 in 6 at the "
			.. "most; a length you set is kept to at least half of that). Banked Around: what stays where the level road lay: its "
			.. "Inside Edge (the default: nothing sinks into the ground, the outside rises), its Centerline, or its Outside Edge "
			.. "(the inside sinks).",
		"Curves that lean in, like a racetrack's: how steeply, how gently, and what stays put. Off by default."
	)
	toggleField("Fill Under Raised Side", "BankFill")
	materialField("Fill Material", "BankFillMaterial", MATERIALS)
	colorField("Fill Color", "BankFillColor")
	note(
		"Fill Under Raised Side: a wall from under a banked curve's raised side down to where the level road would lie, so "
			.. "you never see under it (none where the road runs on a bridge); the same under a road rising to a railway track "
			.. "(Rail > Level Crossings).",
		"A wall under the raised side."
	)
	previewButton("Banking Preview", BankPreview)
	note(
		"The road is level where it meets other roads, where ramps leave or join it, at its ends, "
			.. "round bends sharper than the Miter Limit or too tight for its width, through tunnels and over any bridge but "
			.. "plain girders (Beam), easing out of its bank before them: a curve with "
			.. "an intersection in its middle banks either side of it. A ramp takes the banking of the road it joins, on its own "
			.. "curves. Roundabouts, Model Template roads, and roads with texture markings or a custom road mesh stay level. A "
			.. "banked curve is built of wedges, so it takes more parts than a level one, most over its transitions (raise Max "
			.. "Bend, More > Path And Fine Tuning, for fewer).",
		"The road stays level at intersections, ramps, ends and tunnels."
	)
	button("Apply Banking To Selected Roads", function()
		applyKeys(Config.butPieces(Config.BANK_KEYS), "Rebuilt %d road(s) with the panel's banked curve settings.",
			"only Generated roads have banked curves.")
	end)
	note(
		"Apply Banking To Selected Roads: the selected roads (any part of each; not ramps or roundabouts) take these banked "
			.. "curve settings, on or off, everything else staying as each was built, and are rebuilt (and the roads joining them "
			.. "with them).",
		"Give the selected roads these banked curve settings, rebuilding them."
	)

	ui.last(ownModel)

	tabs.open("Markings")
	table.insert(generatedSections, section("Markings"))
	numberField("Lanes Per Direction", "LanesPerDirection", 1, 16, true)
	toggleField("Two-Way", "TwoWay")
	note(
		"One-way roads (Two-Way off): every lane runs the way the road was placed, the left edge line in Left Edge Line's "
			.. "color (the Center Color: yellow, as on a divided road). To split a two-way road into two one-way roads, "
			.. "build each one from its end: a first (or last) point placed on one half of that end snaps onto it, and the "
			.. "road carries that half's lanes on (or into them), running the way they do (turned round if placed the "
			.. "other way), no wider there than that half and with no sidewalk on the side toward the other half. Its lines "
			.. "bend over to meet the two-way road's, whose center line parts in two for their left edge lines. Build the "
			.. "two-way road first.",
		"Off: a one-way road. All its lanes run the way you placed its points."
	)
	choiceField("Center Line", "CenterLine", CENTER_STYLES)
	choiceField("Lane Lines", "LaneLines", LANE_STYLES)
	toggleField("Edge Lines", "EdgeLines")
	colorField("Center Color", "CenterColor")
	colorField("Line Color", "MarkingColor")
	numberField("Line Width", "LineWidth", 0.05, 10)
	note(
		"Center Line (two-way): Dashed or Solid, one line; Double, two solid lines side by side; Solid | Dashed and "
			.. "Dashed | Solid, two lines with one of them dashed (left | right as you look along the road from its first "
			.. "point; traffic on the dashed line's side may pass); Double Double, two double solid lines with a narrow painted "
			.. "median between them (on a road with a Painted, Raised, Grass or Open median, each of its lines doubled "
			.. "instead). Otherwise a median's lines (see Median) stand in for the center line.",
		"A two-way road's center line: dashed, solid, double, one of each, double double or none."
	)
	previewButton("Markings Preview", MarkingsPreview)
	note(
		"Markings Preview: a window showing a sample road's lines as these settings paint them (along a straight road 120 "
			.. "studs long, its lanes and median as set, nothing beside it; as parts, whatever Markings As says), kept up "
			.. "to date as they change. Pointing at a choice in Center Line or Lane Lines shows that one instead; opening "
			.. "either list opens the window. Drag in it to turn it, scroll to zoom. More > Preview Windows turns it "
			.. "off on a computer whose graphics struggle with it.",
		"A 3D preview of the lines; point at a Center Line or Lane Lines choice to see it."
	)
	header("Line Details", true)
	numberField("Center Line Width", "CenterLineWidth", 0, 10)
	numberField("Lane Line Width", "LaneLineWidth", 0, 10)
	numberField("Edge Line Width", "EdgeLineWidth", 0, 10)
	note(
		"How thick the lines are, in studs. Line Width is for every line. Center, Lane and Edge Line Width give one kind of line "
			.. "a width of its own; at 0 (the default) it's as wide as Line Width. Center: a two-way road's center line, each of "
			.. "the two of a Double one (the wider they are, the further apart), and the lines of a median or of a turn lane down "
			.. "the middle (Road > Median). Lane: the lines between lanes going the same way, and those beside added turn lanes, bus "
			.. "lanes and HOV lanes. Edge: the lines along both edges of the road, of ramps and of roundabouts, and round a slip "
			.. "lane's painted island. A bike lane's own lines and parking stalls' are always as wide as Line Width.",
		"A width of its own for each kind of line, in studs. 0: as wide as Line Width."
	)
	numberField("Dash Length", "DashLength", 0.5, 500)
	numberField("Gap Length", "GapLength", 0.5, 500)
	numberField("Edge Line Inset", "EdgeInset", 0, 1024)
	choiceField("Left Edge Line (one-way)", "OneWayLeftEdge", { "Center Color", "Line Color" })
	materialField("Line Material", "MarkingMaterial", MARK_MATERIALS)
	numberField("Marking Thickness", "MarkThickness", 0.02, 2)
	numberField("Marking Height Above Road", "MarkLift", 0.005, 1)
	note(
		"Marking Height Above Road: how far the tops of lines, arrows, crosswalks and symbols sit over the road; never further than Marking Thickness, how "
			.. "thick they are. However thin, they always reach down into the road, so none hangs over it; however thick, never out of its underside. The surfaces of bike lanes, bus and HOV lanes, "
			.. "emergency lanes and parking go along: at most three quarters as high as the lines, so they lie flatter with lower lines, and always under them. "
			.. "Very low ones (under about 0.02) can flicker seen from far above. How wide lines are, seen from above, is Line Width; stop lines have a width of "
			.. "their own: Junctions > Intersections.",
		"How much the paint stands out, seen from the side. How wide lines are is Line Width."
	)
	toggleField("Markings Can Collide", "MarkingsCollide")
	note(
		"Off (the default): marking parts (lines, crosswalks, stop and yield lines, arrows, bike lane paint and symbols, an "
			.. "emergency lane's own surface) don't collide and raycasts pass through them, so nothing bumps over them: "
			.. "characters and vehicles ride on the road under them. On: they collide like the road (and raycasts hit them). "
			.. "The stock template roads' markings follow it too.",
		"Off: markings never collide, so nothing bumps over them. On: they collide like the road."
	)
	header("Lines As A Texture", true)
	choiceField("Markings As", "MarkingStyle", MARKING_STYLES)
	-- (a copy from the Creator Store can't upload the image it makes: only your own, by its ID; see Config.CLOUD_PLUGIN)
	textField("Marking Texture ID (optional)", "MarkingTextureId", if CLOUD_PLUGIN then "rbxassetid://..." else "auto")
	if not CLOUD_PLUGIN then
		button("Create Marking Texture (uploads image)", function()
			run(function()
				setStatus("Uploading marking texture...")
				local uri, symbolsUri = uploadMarkingTexture(setStatus)
				setStatus("Uploaded " .. uri .. (if symbolsUri then " (and the bike symbols, " .. symbolsUri .. ")" else "")
					.. " for these settings. New images can take a minute to appear while Roblox reviews them.")
			end)
			tabs.texture()
		end)
		-- (whether there's one for the settings as they are: Markings As Texture alone)
		local there = note("")
		local SAY = {
			none = "No texture for these settings yet: press Create Marking Texture, then build.",
			made = "Ready: there's a texture for these settings.", pasted = "Using the image in Marking Texture ID.",
		}
		function tabs.texture()
			if tabs.current == "Markings" then
				local now, why = MarkingTexture.state()
				local say = if now == "unset" then "No texture for these settings yet. " .. tostring(why) else SAY[now]
				there.Visible, there.Text = say ~= nil, say or ""
			end
		end
		there.Name, there.Visible = "TextureState", false
		table.insert(tabs.shows, tabs.texture)
		table.insert(Config.onSave, tabs.texture)
	end
	note(if CLOUD_PLUGIN
		then "Texture markings add no parts for the lines along the road: each road piece gets one Texture, the image whose "
			.. "ID is in Marking Texture ID: one tile = full road width x one Dash + Gap length, centered and symmetric. "
			.. "Parking stalls' lines, and transit and HOV lanes' words and diamonds, stay parts."
		else "Texture markings add no parts for the lines along the road: each road piece gets one Texture. The image is "
			.. "generated from these settings "
			.. "and uploaded to your Roblox account once per combination (reused after that; at Roblox's upload limit it "
			.. "waits and tries again, as Generated Mesh does). Your own image also works: "
			.. "one tile = full road width x one Dash + Gap length, centered and symmetric. With Bike Lanes In Texture (Road > Bike Lanes"
			.. "), bike lanes are painted in too, their symbols in a second image made with it. Parking stalls' "
			.. "lines, and transit and HOV lanes' words and diamonds, stay parts. Only if you give "
			.. "these roads to other people: with Asset Privacy on (Creator Dashboard settings) images upload Restricted "
			.. "and show only in your own games until you set them to Open Use or grant permission (the image's "
			.. "Permissions page in the Creator Dashboard).",
		if CLOUD_PLUGIN
			then "Texture: no parts for the lines, using the image in Marking Texture ID."
			else "Texture: no parts for the lines; Create Marking Texture makes the image (or use your own ID).")

	applyTab("Marking", "marking", nil, true)

	tabs.open("Median")
	table.insert(generatedSections, section("Median"))
	choiceField("Median Type (two-way)", "MedianType", MEDIAN_TYPES, function()
		-- (switching between a raised median and a grass one swaps their stock look, never one you picked)
		local look = Config.medianLook(S, S.MedianType)
		if look then
			S.MedianMaterial, S.MedianColor = look[1], table.clone(look[2])
			save()
			refreshField.MedianMaterial()
			refreshField.MedianColor()
		end
	end)
	numberField("Median Width (between its lines)", "MedianWidth", 0, 1000)
	materialField("Median Material (raised, grass)", "MedianMaterial", Config.ISLAND_MATERIALS)
	colorField("Median Color", "MedianColor")
	note(
		"What separates the two directions of a two-way road, Median Width apart between the middles of its lines (the "
			.. "lanes share what's left): None, just the Center Line; Painted, two solid lines (Center Color); Raised, a "
			.. "curbed island between them, Curb Height tall, in the Median Material (curbs of Curb Width along it in the "
			.. "Curb Material); Grass, the same in grass; Open, nothing at all between them: the road stops past each line "
			.. "as it does past its edge lines (Edge Line Inset), so terrain (or whatever you put there) shows through, "
			.. "paved over across intersections and where the lanes move over (added turn lanes, a road it carries on into); "
			.. "Turn Lane, a lane both ways turn left from, a solid line and a dashed one each side (about a lane wide, 10 "
			.. "studs or so). A Median Barrier (Barriers) stands along both sides of any but a turn lane, facing its lanes (on "
			.. "a raised one's island, by its curbs; an open one's at the pavement's edge), or with Median Barrier Position: "
			.. "Center, one down its middle. Medians open across intersections, and where a road with one carries on into "
			.. "one without, its lines bend over to meet. An island costs one part per bend (three with curbs); an open "
			.. "median, a few more parts for the road on bends. Open needs Parts markings (Markings As).",
		"What divides a two-way road: lines, a raised or grass island, open ground or a turn lane."
	)
	choiceField("Median End (raised, grass)", "MedianEnd", Config.MEDIAN_ENDS)
	note(
		"Where a raised or grass median's island meets an intersection's crosswalk: Before Stop Line, it stops short of "
			.. "the stop line, as the median barrier does; Sidewalk, it runs on past the stop line to the crosswalk, its end "
			.. "(three quarters of a crosswalk's width) paved as your sidewalks are (Road > Sidewalks), the crosswalk crossing the road "
			.. "in front of it; Sidewalk With Ramps, the same, but the paved end carries on across the crosswalk at its "
			.. "height, the crosswalk's stripes either side of it, and a ramp up onto it from the crosswalk on each side (a "
			.. "landing between them, the tactile paving's pad on each ramp's foot). A median barrier still stops before "
			.. "the stop line.",
		"How a raised or grass median ends at a crosswalk: before the stop line, paved, or with ramps."
	)
	previewButton("Median Preview", MedianPreview)
	note(
		"Median Preview: a window showing a sample median as these settings build it (along a straight two-way road 160 "
			.. "studs long, its lanes and lines as set, a street crossing its middle with a crosswalk across each leg, so "
			.. "the Median End shows; nothing beside them), kept up to date as they change. Pointing at a choice in Median "
			.. "Type or Median End shows that one instead; opening either list opens the window. Drag in it to turn it, "
			.. "scroll to zoom. More > Preview Windows turns it off on a computer whose graphics struggle with it.",
		"A 3D preview of the median where a street crosses; point at a Median Type or End to see it."
	)

	applyTab("Median", "median", nil, true)

	tabs.open("Barriers")
	table.insert(generatedSections, section("Barriers"))
	toggleField("Median Barrier (two-way)", "MedianBarrier")
	toggleField("Left Edge Barrier", "LeftBarrier")
	toggleField("Right Edge Barrier", "RightBarrier")
	choiceField("Median Barrier Type", "MedianBarrierType", BARRIER_TYPES)
	choiceField("Median Barrier Position", "MedianBarrierPosition", MEDIAN_BARRIER_POSITIONS)
	choiceField("Edge Barrier Type", "BarrierType", BARRIER_TYPES)
	numberField("Barrier Height (concrete)", "BarrierHeight", 0.2, 100)
	numberField("Barrier Width (concrete)", "BarrierWidth", 0.1, 50)
	materialField("Barrier Material (concrete)", "BarrierMaterial", BARRIER_MATERIALS)
	colorField("Barrier Color (concrete)", "BarrierColor")
	previewButton("Barrier Preview", BarrierPreview)
	note(
		"Barrier Preview: a window showing a sample road's barriers as these settings build them (a straight two-way road "
			.. "60 studs long, its lanes and median as set, a barrier along both edges and the median barrier, whichever of "
			.. "them are on; nothing else beside it), kept up to date as they change. Pointing at a choice in Edge Barrier "
			.. "Type or Median Barrier Type shows that one instead; opening either list opens the window. Drag in it to "
			.. "turn it, scroll to zoom. More > Preview Windows turns it off on a computer whose graphics struggle "
			.. "with it.",
		"A 3D preview of the edge and median barriers; point at a barrier type to see it."
	)
	choiceField("Guardrail Style", "GuardrailStyle", GUARDRAIL_STYLES)
	numberField("Guardrail Height", "GuardrailHeight", 0.2, 100)
	numberField("Rail Height (0 = auto)", "RailHeight", 0, 100)
	materialField("Rail Material", "RailMaterial", BARRIER_MATERIALS)
	colorField("Rail Color", "RailColor")
	materialField("Post Material", "PostMaterial", BARRIER_MATERIALS)
	colorField("Post Color", "PostColor")
	numberField("Guardrail Post Spacing (0 = none)", "PostSpacing", 0, 500)
	toggleField("Blockouts", "GuardrailBlockouts")
	choiceField("Guardrail Ends", "GuardrailEnds", Config.GUARDRAIL_ENDS)
	previewButton("Guardrail Preview", GuardrailPreview)
	note(
		"Guardrail Preview: a window showing a sample guardrail as these settings build one (along the right edge of a "
			.. "straight road 40 studs long, both its ends open), kept up to date as they change. Pointing at a choice in "
			.. "Guardrail Style or Guardrail Ends shows that one instead; opening either list opens the window. Drag in it "
			.. "to turn it, scroll to zoom. More > Preview Windows turns it off on a computer whose graphics "
			.. "struggle with it.",
		"A 3D preview of the guardrail settings; point at a style or end to see it."
	)
	templateButton("Barrier", "Custom Barrier", function(inst)
		return inst:IsA("BasePart") or inst:IsA("Model")
	end, function()
		-- (the barriers in use take it: the edges' (or, with none of them on but a median barrier, just the median's)
		if S.MedianBarrier and S.TwoWay then
			S.MedianBarrierType = "Custom"
		end
		if S.LeftBarrier or S.RightBarrier or not (S.MedianBarrier and S.TwoWay) then
			S.BarrierType = "Custom"
		end
		save()
		refreshField.MedianBarrierType()
		refreshField.BarrierType()
	end)
	button("Insert Example Barrier", function()
		run(function()
			setStatus(PanelParts.insert("Barrier"))
		end)
	end)
	choiceField("Custom Barrier Fit", "BarrierFit", BARRIER_FITS)
	note(
		"Barriers are stretched along each straight run of the road: one part per bend (guardrail posts add one each). "
			.. "Edge barriers stand at the road edge, and the shoulder widens to keep them off the edge lines. A median "
			.. "barrier stands between two solid lines (Center Color) at least Median Width apart (see Median): Median "
			.. "Barrier Position Sides puts one along each side of the median, facing its lanes (on a raised median's "
			.. "island, a little in from its curbs; along an open median, at the pavement's edge), Center one down its "
			.. "middle (an open median always takes Sides). Median "
			.. "Barrier Type and Edge Barrier Type set each kind: Concrete, a wall Barrier Height tall in the concrete "
			.. "width, material and color; Guardrail, rails facing the road on posts every Guardrail Post Spacing, the top "
			.. "rail's top Guardrail Height up, in the Rail and Post Material and Color. Guardrail Style: W-Beam, one rail; "
			.. "Thrie-Beam, a deeper one; Double Rail, two, one under the other; Cable, three cables on slim posts; Box "
			.. "Beam, a square tube; Thrie-Beam With Top Rail, a thrie-beam with a round rail over it on arms curving up "
			.. "from its posts; Multi-Rail, several rails on posts with base plates (a bridge railing); Tube On Parapet, a "
			.. "concrete parapet (in the concrete width, material and color, about two thirds of the Guardrail Height) "
			.. "with a round rail along its top on curved brackets (one every Guardrail Post Spacing). Rail Height sets how "
			.. "deep each rail is (a cable barrier's spread, top to bottom); 0 picks one to suit the Guardrail Height. "
			.. "Blockouts (W-Beam, Thrie-Beam, Double Rail, Thrie-Beam With Top Rail) set the beams out from their posts, "
			.. "a black block behind them at every post. Guardrail Ends, where a guardrail stops (not where it carries on "
			.. "into another barrier or road): None; Marker, an end post with a yellow and black striped board facing "
			.. "out; Buried, its rails sloping down into the ground over the last few studs; Flared, its rails bending "
			.. "away from the road there at a road's own ends (by a junction or a ramp, or on a median, where another "
			.. "barrier stands beside it, buried instead; no posts under either, but always at least one between its ends); "
			.. "Cap, each rail rounded off (a Tube On Parapet's rail is rounded off for Buried and Flared too). Custom: "
			.. "select any part, "
			.. "MeshPart, union or Model and press 'Use Selected As Custom Barrier'. It stands on its lowest point and runs "
			.. "along its longer side; parts as long as it, in Models or not, stretch along the road (or repeat at their own "
			.. "length with Fit: Tile, or when textured), shorter parts and Models that only stand there repeat every model length "
			.. "(RoadSpacing attribute to change; RoadMode works as on a road template). Turn the model around to face it "
			.. "the other way. Insert Example Barrier puts a working one in the Workspace, its parts labelled with what "
			.. "each does, to look at or copy.",
		"Concrete barriers, guardrails (many styles, blockouts, end treatments) or your own model, at the edges and median."
	)

	applyTab("Barrier", "barrier", nil, true)

	tabs.open("Sidewalks")
	table.insert(generatedSections, section("Sidewalks"))
	toggleField("Left Sidewalk", "LeftSidewalk")
	toggleField("Right Sidewalk", "RightSidewalk")
	numberField("Sidewalk Width", "SidewalkWidth", 0.5, 200)
	numberField("Curb Height", "CurbHeight", 0, 20)
	materialField("Sidewalk Material", "SidewalkMaterial", MATERIALS)
	colorField("Sidewalk Color", "SidewalkColor")
	numberField("Curb Width (0 = none)", "CurbWidth", 0, 20)
	materialField("Curb Material", "CurbMaterial", MATERIALS)
	colorField("Curb Color", "CurbColor")
	note(
		"A sidewalk runs outside the road's Width on each side that has one, its top Curb Height above the road: one "
			.. "part per straight run of road (two with a Curb Width: a curb strip of its own along the road). An edge "
			.. "barrier on that side stands on the sidewalk's outer edge instead of inside the road. Sidewalks open "
			.. "where a ramp leaves the road, and at an intersection they follow its rounded corners round onto the "
			.. "other road (see Intersections).",
		"A sidewalk outside the road on each side you pick, its top Curb Height above the road."
	)
	PanelParts.sidewalkFields({
		choiceField = choiceField, numberField = numberField, toggleField = toggleField, colorField = colorField, note = note,
	})

	do
		local apart: any = { said = "each driveway's own, see Driveways" }
		for _, k in Config.DRIVEWAY.KEYS do
			apart[k] = true
		end
		applyTab("Sidewalk", "sidewalk", nil, true, apart)
	end

	return templateSection
end

function RoadPages.lanes(ui: any)
	local tabs, section, header, note, numberField, textField = ui.tabs, ui.section, ui.header, ui.note, ui.numberField, ui.textField
	local toggleField, choiceField, materialField, colorField = ui.toggleField, ui.choiceField, ui.materialField, ui.colorField
	local button, statusLabel, setStatus, run, batch, build = ui.button, ui.statusLabel, ui.setStatus, ui.run, ui.batch, ui.build
	local generatedSections, previewButton, applyKeys, applyTab = ui.generatedSections, ui.previewButton, ui.applyKeys, ui.applyTab

	tabs.open("Emergency")
	table.insert(generatedSections, section("Emergency Lanes"))
	toggleField("Left Emergency Lane", "LeftShoulder")
	toggleField("Right Emergency Lane", "RightShoulder")
	numberField("Emergency Lane Width", "ShoulderWidth", 0.5, 1000)
	choiceField("Emergency Lane Surface", "ShoulderLook", SHOULDER_LOOKS)
	materialField("Emergency Lane Material", "ShoulderMaterial", MATERIALS)
	colorField("Emergency Lane Color", "ShoulderColor")
	textField("Emergency Lane Texture ID (optional)", "ShoulderTextureId", "rbxassetid://...")
	numberField("Texture Tile Size (studs)", "ShoulderTileSize", 0.1, 1000)
	note(
		"An emergency lane (hard shoulder) is an empty lane between the edge line and the road edge. Its width is "
			.. "added to the edge line's inset on that side, so the traffic lanes keep clear of it. Same As Road leaves it "
			.. "plain road surface: no extra parts. Custom lays its own surface over it (one thin part per straight run) "
			.. "in the material and color here, and an optional Texture ID (hatching, rumble strips, ...) repeats every "
			.. "Tile Size studs. An edge barrier stands on its outer edge. A ramp gets the emergency lanes of the side it "
			.. "joins, and beside the ramp the road's emergency lane gives way to the ramp's lanes.",
		"An empty lane (hard shoulder) between the edge line and the road edge, plain or surfaced."
	)

	applyTab("Emergency Lane", "emergency lane", nil, true)

	tabs.open("Bike Lanes")
	table.insert(generatedSections, section("Bike Lanes"))
	toggleField("Left Bike Lane", "LeftBikeLane")
	toggleField("Right Bike Lane", "RightBikeLane")
	choiceField("Left Bike Lane Direction", "LeftBikeDirection", Config.BIKE_DIRECTIONS)
	choiceField("Right Bike Lane Direction", "RightBikeDirection", Config.BIKE_DIRECTIONS)
	numberField("Bike Lane Width", "BikeLaneWidth", 0.5, 100)
	choiceField("Bike Lane Position", "BikeLanePosition", { "Next To Traffic", "Next To Sidewalk" })
	note(
		"A bike lane runs along each side you pick. Next To Traffic: between the edge line (its white line, always drawn) "
			.. "and the road edge, or an emergency lane outside it. Next To Sidewalk: past an emergency lane on that side, "
			.. "at the road's edge (by the curb or sidewalk, or an edge barrier), a white line of its own between the two; "
			.. "with no emergency lane there, the same as Next To Traffic. Like an emergency lane its width comes out of the "
			.. "road's Width, so widen the road (Road > Size And Surface) by as much to keep the traffic lanes as wide. A roundabout's ring "
			.. "takes the Right Bike Lane for its outer edge. Off by default. Direction: One-Way (the default: its riders "
			.. "going the way the traffic beside it goes) or Two-Way (both ways within the Bike Lane Width, so make it wider: "
			.. "a dashed line in the Center Color down its middle, each way's riders keeping to their own half, a bicycle and "
			.. "an arrow each way; at an intersection, no Pocket or Mixing Zone design for it, Conventional instead).",
		"Bike lanes on the sides you pick: one-way or two-way, next to traffic or by the sidewalk. Off by default."
	)
	header("Buffer")
	numberField("Buffer Width (0 = none)", "BikeBufferWidth", 0, 50)
	choiceField("Buffer Separator", "BikeBufferSeparator", Config.BIKE_BUFFER_SEPARATORS)
	note(
		"Buffer Width: a painted buffer this wide (0, the default: none) between each bike lane and the traffic beside "
			.. "it (Next To Sidewalk, past an emergency lane: between it and that lane, as by a parking lane), a white line "
			.. "each side and hatched across at a slant; like the bike lane it comes out of the road's Width. Wherever the "
			.. "bike lane is painted whole (not where it's dashed for traffic crossing it, nor across a junction or a road's "
			.. "mouth), the Buffer Separator stands down its middle: Posts (white flexible delineator posts every 10 studs), "
			.. "Curbs (low concrete curbs in the Curb look, 6 studs long and 3 apart) or Posts And Curbs (a post on each "
			.. "curb), 2 studs clear of each stretch's ends. An approach's Separated or Protected Corner design (Junctions > Intersections"
			.. ") puts its raised curb strip down the buffer instead; its Painted Buffer separator is the buffer. With "
			.. "Markings As: Texture, the buffer's lines are painted into the texture, but not its hatching.",
		"A painted, hatched buffer between bike lane and traffic, with posts or curbs in it if you like."
	)
	header("Look")
	toggleField("Paint Bike Lanes", "BikeLanePaint")
	materialField("Bike Lane Material", "BikeLaneMaterial", MATERIALS)
	colorField("Bike Lane Color", "BikeLaneColor")
	toggleField("Bike Symbols", "BikeSymbols")
	numberField("Symbol Every (studs)", "BikeSymbolSpacing", 10, 5000)
	-- (its symbols need an image made and uploaded, which a copy from the Creator Store can't: see Config.CLOUD_PLUGIN)
	if not CLOUD_PLUGIN then
		toggleField("Bike Lanes In Texture", "BikeLanesInTexture")
	end
	note(
		"Painted: its own surface in the material and color here, one thin part per straight run (off: plain road, its "
			.. "line and symbols alone). Bike symbols: a bicycle in the lane, upright to the traffic using it, about every "
			.. "Symbol Every studs along each stretch of it (12 parts each; a two-way lane's each way in its own half, with "
			.. "an arrow ahead of it)."
			.. (if CLOUD_PLUGIN then "" else " Bike Lanes In Texture (off by default): with "
				.. "Markings As: Texture (Road > Markings), the paint, its lines and the symbols are painted into the marking texture "
				.. "instead (no parts at all; the symbols in a second image, made along with it by Create Marking Texture: one on "
				.. "each straight piece of road long enough for it, about Symbol Every studs apart)."),
		if CLOUD_PLUGIN
			then "Painted: its own surface, with bicycle symbols along it."
			else "Painted: its own surface, with bicycle symbols; or painted into the marking texture."
	)
	header("Intersections")
	numberField("Dashed Before Turns (studs, 0 = none)", "BikeDashLength", 0, 1000)
	toggleField("Bike Crossings At Side Roads", "BikeCrossings")
	toggleField("Bike Crossings Through Intersections", "BikeCrossingsThrough")
	choiceField("Paint Where Traffic Crosses", "BikeConflictPaint", { "Dashed", "Solid" })
	choiceField("Bike Lane Separator", "BikeSeparator", { "Raised Curb", "Painted Buffer" })
	note(
		"Where traffic turns across a bike lane, its line and paint turn to short dashes for this many studs before the "
			.. "intersection, so drivers move over into it to turn. With added turn lanes (Turn Lanes, Junctions > Intersections) "
			.. "the turn lane goes past a bike lane Next To Traffic instead (a bike pocket), dashed where traffic crosses to "
			.. "reach it (on both sides, once the turn lane opens up beside it); one Next To Sidewalk moves out with the "
			.. "road's edge, the turn lanes inside it. Bike Crossings At Side Roads "
			.. "carries the lane across the mouth of each road joining it (curving over where added turn lanes move it over "
			.. "on either side); Bike Crossings Through Intersections (on by default) also carries it across a road it "
			.. "crosses (from its crosswalk on the one side to the other's, straight on to that road's edge before curving "
			.. "over), in dashed lines and "
			.. "paint, each dash of its lines beside one of its paint. Stop lines reach across the bike lane too. Into a "
			.. "roundabout the bike lane ends before the crosswalk (its riders join the traffic going round), unless its ring "
			.. "has a bike lane: then it runs on to the yield line and the ring's crosses each road's mouth. At a highway ramp "
			.. "it carries on past the ramp's lanes, which start outside it: dashed all along them (taper and lane), so "
			.. "traffic may cross it to or from them anywhere there. Paint Where Traffic Crosses: everywhere it's dashed so, "
			.. "Dashed (the default) paints it in dashes beside its lines' dashes; Solid keeps its paint (in the Bike Lane "
			.. "Color) solid all through, the lines at its sides dotted (fewer parts).",
		"Where traffic crosses a bike lane it turns dashed; Bike Crossings carry it across side roads (or junctions)."
	)
	note(
		"Each way into an intersection can have a bike lane design of its own (Junctions > Intersections, Turn Lanes: Pick "
			.. "Approach, then Bike Lane Design): Conventional (as above), Separated (a separator between the bike lane "
			.. "and the lanes beside it over the Turn Lane Length, up to the dashes before the intersection, and on past it "
			.. "the same way), Pocket (a right turn lane added, the bike lane between it and the lanes going on), Mixing "
			.. "Zone (a right turn lane added that bikes share: the bike lane merges into it, a shared-lane mark in it) or "
			.. "Protected Corner (separated right up to the side road, a corner island at each of its corners). Right turn "
			.. "lanes added where it's Conventional, Separated or Protected Corner go inside the bike lane, which stays by "
			.. "the curb, traffic turning across it at the corner (only Pocket puts it between them and the lanes going on; "
			.. "round a slip lane's island it's always there; there the road's own lanes turning (Existing Lanes) swap with a "
			.. "bike lane by the curb, the bike lane moving in past them before the turn lanes). Bike Lane "
			.. "Separator: a raised curb strip, or a painted buffer (two lines, hatched between). A two-way bike lane takes "
			.. "no Pocket or Mixing Zone (Conventional instead), nor goes between turn lanes and the lanes going on.",
		"Each approach can have its own bike lane design (Junctions > Intersections), and a separator style."
	)
	-- (the panel's bike lane settings onto each selected road's, see RoadData.rebuildSelected)
	table.insert(generatedSections, section("Built Roads"))
	button("Apply Bike Lane Settings To Selected Roads", function()
		RoadData.rebuildSelected({
			run = run, build = build, setStatus = setStatus, record = batch,
			status = function(): string
				return statusLabel.Text
			end,
		}, function(set: any)
			RoadData.give(set, Config.BIKE_KEYS)
		end, "Rebuilt %d road(s) with the panel's bike lane settings.", "bike lanes are built on Generated roads.")
	end)
	note(
		"Apply Bike Lane Settings To Selected Roads: the selected roads (any part of each; not ramps or roundabouts) take "
			.. "every setting on this page, everything else staying as each was built, and are rebuilt (and the roads joining "
			.. "them with them). Roads built before Bike Crossings Through Intersections was on by default keep it off until "
			.. "given it so.",
		"Give the selected roads this page's settings, rebuilding them."
	)

	tabs.open("Parking")
	table.insert(generatedSections, section("Parking"))
	-- (turned on: how much of the road's Width the lane takes, see Lanes.stallLayout)
	local function parkingOn(key: string)
		return function()
			if S[key] then
				setStatus(string.format("A parking lane takes %g studs of the road's Width (%g): widen the road (Road > Size And Surface) by "
					.. "as much to keep its traffic lanes as wide.", math.floor(Lanes.stallLayout().depth * 100 + 0.5) / 100,
					S.Width))
			end
		end
	end
	toggleField("Left Parking", "LeftParking", parkingOn("LeftParking"))
	toggleField("Right Parking", "RightParking", parkingOn("RightParking"))
	choiceField("Parking Style", "ParkingStyle", Config.PARKING_STYLES)
	numberField("Parking Angle (degrees, Angled)", "ParkingAngle", 20, 89)
	choiceField("Parking Direction (Angled)", "ParkingDirection", Config.PARKING_DIRECTIONS)
	numberField("Stall Width", "StallWidth", 1, 100)
	numberField("Stall Length", "StallLength", 1, 200)
	note(
		"A parking lane runs along each side you pick, between the edge line (always drawn beside it: the lane's own line) "
			.. "and the road's edge (or an edge barrier standing in the road; an emergency lane on that side lies inside it). "
			.. "Like a bike lane, it comes out of the road's Width, so widen the road (Road > Size And Surface) by as much to keep the "
			.. "traffic lanes as wide: the Parking Preview shows how deep it is. Parking Style: Parallel (stalls end to end "
			.. "along the curb, Stall Width deep and Stall Length long: the lane is a Stall Width wide), Angled (stalls at "
			.. "Parking Angle degrees to the curb, each Stall Width across, its lines Stall Length long: the lane is as deep "
			.. "as those reach across it; Front-In: driven into nose first, the lines leaning the way traffic goes; Back-In: "
			.. "reversed into, leaning back) or Perpendicular (square to the curb, a Stall Length deep). With a bike lane on "
			.. "that side, Bike Lane Position Next To Traffic puts the bike lane between the traffic and the parking; Next To "
			.. "Sidewalk puts it by the curb, the parking between it and the traffic (a parking-protected bike lane), its "
			.. "buffer (Road > Bike Lanes) between the two. Off by default.",
		"Parking lanes on the sides you pick: parallel, angled (front-in or back-in) or perpendicular stalls."
	)
	header("Markings")
	choiceField("Stall Markings", "ParkingMarkings", Config.PARKING_MARKINGS)
	colorField("Stall Line Color", "ParkingLineColor")
	numberField("No Parking Near Intersections (studs)", "ParkingSetback", 0, 1000)
	toggleField("Wheel Stops (Angled, Perpendicular)", "WheelStops")
	note(
		"Stall Markings: Lines (a line between each two stalls, the default), T-Marks (a short line in from the lane's own "
			.. "line at each, the top of the T), Hairpin (two lines joined at the curb between each two stalls, single lines "
			.. "at a row's ends), Boxes (each stall outlined, along its back too) or None (the lane's own line alone), in the "
			.. "Stall Line Color (as parts, whatever Markings As says). Stalls are laid evenly along each stretch of the lane, "
			.. "as many as fit, none within No Parking Near Intersections studs of a crosswalk or stop line, a road's mouth "
			.. "joining it, or a highway ramp beside it (2 studs of the road's own end). Wheel Stops: a concrete stop across "
			.. "the head of each angled or perpendicular stall, a little way out from the curb (it collides).",
		"How the stalls are marked, how far they stop short of intersections, and wheel stops."
	)
	header("Look")
	choiceField("Parking Surface", "ParkingLook", SHOULDER_LOOKS)
	materialField("Parking Material", "ParkingMaterial", MATERIALS)
	colorField("Parking Color", "ParkingColor")
	previewButton("Parking Preview", ParkingPreview)
	note(
		"Parking Surface: Same As Road (the default: no extra parts) or Custom, a surface of its own laid on the road over "
			.. "the lane (one thin part per straight run), in the Parking Material and Color (brick pavers, say). Parking "
			.. "Preview: a window showing a sample of these settings, a street crossing it (pointing at a choice in Parking "
			.. "Style or Stall Markings shows that one instead; opening the list opens the window; Parking Direction and "
			.. "Parking Surface switch when clicked, the open window showing the new one). Drag in it to turn it, scroll to "
			.. "zoom.",
		"The parking lane's own surface, and a preview of it all."
	)
	table.insert(generatedSections, section("Built Roads"))
	button("Apply Parking Settings To Selected Roads", function()
		applyKeys(Config.PARKING_KEYS, "Rebuilt %d road(s) with the panel's parking settings.",
			"parking lanes are built on Generated roads.")
	end)
	note(
		"Apply Parking Settings To Selected Roads: the selected roads (any part of each; not ramps or roundabouts) take "
			.. "every setting on this page, everything else staying as each was built, and are rebuilt (and the roads joining "
			.. "them with them).",
		"Give the selected roads this page's settings, rebuilding them."
	)

	tabs.open("Transit / HOV")
	table.insert(generatedSections, section("Transit Lanes"))
	toggleField("Left Transit Lane", "LeftTransitLane")
	toggleField("Right Transit Lane", "RightTransitLane")
	choiceField("Transit Lane Position", "TransitPosition", Config.TRANSIT_POSITIONS)
	choiceField("Transit Lane Line", "TransitLine", Config.TRANSIT_LINES)
	numberField("Dashed Before Intersections (studs, 0 = none)", "TransitDashLength", 0, 1000)
	choiceField("Transit Separator", "TransitSeparator", Config.LANE_SEPARATORS)
	toggleField("Paint Transit Lanes", "TransitPaint")
	materialField("Transit Lane Material", "TransitMaterial", MATERIALS)
	colorField("Transit Lane Color", "TransitColor")
	choiceField("Transit Lane Text", "TransitText", Config.TRANSIT_TEXTS)
	numberField("Text Every (studs)", "TransitTextSpacing", 10, 5000)
	note(
		"A transit (bus) lane is one of the road's own lanes kept for buses: on each side you pick, one lane of the traffic "
			.. "on that side (Transit Lane Position: Curbside, the lane by the curb; Center, the lane by the road's middle; on "
			.. "a one-way road, the lane at that side's edge). It takes no room of its own: add a lane (Lanes Per Direction, "
			.. "Road > Markings) to keep as many for the rest of the traffic. Its line to the lane beside it is its own (Transit "
			.. "Lane Line: Wide Solid, the default, twice as wide as a lane line; Solid; Wide Dashed; Dashed; or Double Solid), and by "
			.. "the curb it turns dashed for Dashed Before Intersections studs before each intersection, where traffic "
			.. "turning crosses it (its paint stopping there). Transit Separator stands along that line wherever it isn't "
			.. "dashed: Posts (white delineator posts every 10 studs) or Curbs (low concrete curbs, 6 studs long and 3 apart). "
			.. "Paint Transit Lanes (on by default): its own surface in the material and color here (red, the default), and "
			.. "Transit Lane Text in the Line Color about every Text Every studs along each stretch of it, upright to its "
			.. "traffic, the first word nearest the traffic coming to it. All stop before each intersection's crosswalks and "
			.. "stop lines, as the lines do.",
		"Bus lanes: one lane of each side's traffic kept for buses, painted, with words and a line of their own."
	)
	table.insert(generatedSections, section("HOV Lanes"))
	toggleField("Left HOV Lane", "LeftHOVLane")
	toggleField("Right HOV Lane", "RightHOVLane")
	choiceField("HOV Lane Position", "HOVPosition", Config.HOV_POSITIONS)
	choiceField("HOV Separation", "HOVSeparation", Config.HOV_SEPARATIONS)
	numberField("HOV Buffer Width", "HOVBufferWidth", 0.25, 12)
	toggleField("HOV Diamonds", "HOVSymbols")
	choiceField("HOV Lane Text", "HOVText", Config.HOV_TEXTS)
	numberField("Diamond Every (studs)", "HOVSymbolSpacing", 10, 5000)
	toggleField("Paint HOV Lanes", "HOVPaint")
	materialField("HOV Lane Material", "HOVMaterial", MATERIALS)
	colorField("HOV Lane Color", "HOVColor")
	previewButton("Transit / HOV Preview", LanePreview)
	note(
		"An HOV (carpool) lane is one of the road's own lanes kept for vehicles carrying more people: on each side you "
			.. "pick, HOV Lane Position Inside (the default: the lane by the road's middle) or Outside (by the curb; on a "
			.. "one-way road, the lane at that side's edge). A lane a transit lane takes stays the transit lane's. HOV "
			.. "Separation, between it and the lane beside it: Wide Dashed (traffic may move in and out anywhere), Double "
			.. "Solid (the default), Buffer (two solid lines HOV Buffer Width apart), Posts (the buffer with delineator posts "
			.. "down its middle) or Barrier (a concrete barrier, looking as set under Road > Barriers, between two solid lines). "
			.. "HOV Diamonds: the diamond in the Line Color about every Diamond Every studs, HOV Lane Text just past it; Paint "
			.. "HOV Lanes (off by default) gives it a surface of its own. Transit / HOV Preview: a window showing a sample of "
			.. "these settings (pointing at a choice in the lines', separators' and words' lists shows that one instead; "
			.. "opening such a list opens it; the two Positions switch when clicked, the open window showing the new one). "
			.. "Drive On: Left (Road > Size And Surface) mirrors it all, the words still reading the right way round.",
		"Carpool lanes: diamonds, words, and a line, buffer, posts or barrier of their own."
	)
	table.insert(generatedSections, section("Built Roads"))
	button("Apply Transit / HOV Settings To Selected Roads", function()
		applyKeys(Config.TRANSIT_KEYS, "Rebuilt %d road(s) with the panel's transit and HOV lane settings.",
			"transit and HOV lanes are built on Generated roads.")
	end)
	note(
		"Apply Transit / HOV Settings To Selected Roads: the selected roads (any part of each; not ramps or roundabouts) "
			.. "take every setting on this page, everything else staying as each was built, and are rebuilt (and the roads "
			.. "joining them with them).",
		"Give the selected roads this page's settings, rebuilding them."
	)
end

return RoadPages
