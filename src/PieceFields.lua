--[[
	PieceFields: What everything is made of: the section Part, Union Or Mesh on the Advanced tab, built apart from buildPanel (at the type checker's
	budget). Each kind of piece has a row there and nowhere else: Part, Union, MeshPart or Generated Mesh (see Config.PIECE_KEYS, Materials, Unions,
	GeneratedMeshes); and with them what else there is to unions and meshes, a mesh of your own for the road and its lines too.
	Apply on any other tab leaves what's built made of what it is (see Config.butPieces, AddOnBuild.dressed): Apply Piece Settings here changes
	that, for roads and tracks, and for what's laid along them.
]]

local Config = require(script.Parent.Config)
local AddOnBuild = require(script.Parent.AddOnBuild)
local AddOns = require(script.Parent.AddOns)
local GeneratedMeshes = require(script.Parent.GeneratedMeshes)
local PluginRef = require(script.Parent.PluginRef)
local RoadData = require(script.Parent.RoadData)

local plugin = PluginRef.plugin
local S = Config.S
local save = Config.save
local CLOUD_PLUGIN = Config.CLOUD_PLUGIN

local PieceFields: any = {}

-- Every kind of piece, in the order the panel has the tabs: what its row says before "Built From", its setting, and whether only Generated roads
-- have it (hidden with the rest of theirs). See Features for which go with a tab that's turned off.
PieceFields.KINDS = {
	{ "Road", "RoadAs", true }, { "Banked Curves", "BankedAs", true }, { "Lines", "LinesAs", true }, { "Median", "MedianAs", true },
	{ "Barriers", "BarriersAs", true }, { "Sidewalks", "SidewalksAs", true }, { "Bike Lanes", "BikeLanesAs", true }, { "Parking", "ParkingAs", true },
	{ "Transit / HOV", "TransitLanesAs", true }, { "Street Features", "StreetAs", true }, { "Emergency Lanes", "ShouldersAs", true },
	{ "Platform", "PlatformAs", true }, { "Bridges", "BridgesAs" }, { "Tunnels", "TunnelsAs" }, { "Tracks", "TracksAs" },
	{ "Signs And Gates", "CrossingsAs" }, { "Wires And Signals", "TracksideAs" }, { "Stops", "StopsAs" }, { "Traffic Lights", "LightsAs" },
	{ "Road Signs", "SignsAs" },
}

-- The Generated Meshes warning, a window of its own (made the first time it's wanted): what can go wrong (see GeneratedMeshes.WARNING), shown
-- before any kind of piece is set to Generated Mesh. ask(answer) shows it and calls answer(true) once it's accepted, answer(false) once it's
-- cancelled or closed (every answer waiting, when asked again while it's open); at once answer(true) after it was accepted with "Don't show this
-- again" ticked. show() shows it to read (accepted unticked, it shows again from then on). drop() lets go of those waiting, something else picked
-- meanwhile. ui: theme, newLabel, C (the style guide's colors), as the panel has them.
local function meshWarning(ui: any): any
	local theme, newLabel, C = ui.theme, ui.newLabel, ui.C
	local warning: any = { answers = {}, dont = false }
	function warning.drop()
		warning.answers = {}
		if warning.window then
			warning.window.Enabled = false
		end
	end
	local MESH_WARNING_OFF = GeneratedMeshes.WARNING_OFF
	local function settle(yes: boolean)
		local answers = warning.answers
		warning.answers = {}
		if yes then
			plugin:SetSetting(MESH_WARNING_OFF, warning.dont)
			GeneratedMeshes.agree()
		end
		warning.window.Enabled = false
		for _, answer in answers do
			answer(yes)
		end
	end
	local function make()
		local window = plugin:CreateDockWidgetPluginGui(
			"RoadBuilderMeshWarning",
			DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, true, 460, 560, 340, 320)
		)
		window.Title = "Generated Meshes: Read This First"
		window.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		warning.window = window
		local root = Instance.new("Frame")
		root.Name = "Root"
		root.Size = UDim2.fromScale(1, 1)
		root.BorderSizePixel = 0
		theme(root, "BackgroundColor3", C.MainBackground)
		root.Parent = window
		local body = Instance.new("ScrollingFrame")
		body.Name = "Body"
		body.Size = UDim2.new(1, 0, 1, -86)
		body.BorderSizePixel = 0
		body.BackgroundTransparency = 1
		body.ScrollBarThickness = 6
		body.CanvasSize = UDim2.new()
		body.AutomaticCanvasSize = Enum.AutomaticSize.Y
		body.ScrollingDirection = Enum.ScrollingDirection.Y
		body.Parent = root
		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 8)
		layout.Parent = body
		local inset = Instance.new("UIPadding")
		inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 12), UDim.new(0, 16)
		inset.PaddingTop, inset.PaddingBottom = UDim.new(0, 10), UDim.new(0, 10)
		inset.Parent = body
		local paragraphs = {
			"Before you use Generated Meshes",
			"Generated Mesh makes a kind of piece into meshes after every build: its parts are laid out as triangles, "
				.. "uploaded to Roblox as Mesh assets and put in as MeshParts in their place. What can go wrong:",
		}
		for _, text in GeneratedMeshes.WARNING do
			table.insert(paragraphs, "- " .. text)
		end
		for i, text in paragraphs do
			local l = newLabel(text, i == 1)
			l.Name = "Paragraph" .. i
			l.Size = UDim2.new(1, 0, 0, 0)
			l.AutomaticSize = Enum.AutomaticSize.Y
			l.LayoutOrder = i
			l.Parent = body
		end
		local function action(name: string, text: string, main: boolean, at: any, size: any): any
			local b = Instance.new("TextButton")
			b.Name = name
			b.Text = text
			b.AnchorPoint = Vector2.new(0, 1)
			b.Position = at
			b.Size = size
			b.Font = Enum.Font.SourceSansSemibold
			b.TextSize = 15
			b.BorderSizePixel = 1
			theme(b, "BackgroundColor3", if main then C.DialogMainButton else C.Button)
			theme(b, "TextColor3", if main then C.DialogMainButtonText else C.ButtonText)
			theme(b, "BorderColor3", if main then C.DialogMainButton else C.ButtonBorder)
			b.Parent = root
			return b
		end
		local dont = action("DontShow", "", false, UDim2.new(0, 12, 1, -46), UDim2.new(1, -24, 0, 26))
		dont.TextXAlignment = Enum.TextXAlignment.Left
		function warning.paint()
			dont.Text = (if warning.dont then "  [x]" else "  [  ]") .. " Don't show this again"
		end
		dont.MouseButton1Click:Connect(function()
			warning.dont = not warning.dont
			warning.paint()
		end)
		local cancel = action("Cancel", "Cancel", false, UDim2.new(0, 12, 1, -10), UDim2.new(0.5, -16, 0, 28))
		cancel.MouseButton1Click:Connect(function()
			settle(false)
		end)
		local accept = action("Accept", "I Understand: Use Generated Meshes", true, UDim2.new(0.5, 4, 1, -10),
			UDim2.new(0.5, -16, 0, 28))
		accept.MouseButton1Click:Connect(function()
			settle(true)
		end)
		-- (closed with its X: as Cancel)
		window:GetPropertyChangedSignal("Enabled"):Connect(function()
			if not window.Enabled and #warning.answers > 0 then
				settle(false)
			end
		end)
	end
	function warning.show()
		if not warning.window then
			make()
		end
		warning.dont = false
		warning.paint()
		warning.window.Enabled = true
	end
	function warning.ask(answer: (boolean) -> ())
		if plugin:GetSetting(MESH_WARNING_OFF) == true then
			answer(true)
			return
		end
		table.insert(warning.answers, answer)
		warning.show()
	end
	return warning
end

-- The section laid out on the tab open, with ui's field makers and actions (section, header (gives the group's frame), note, button, choiceField,
-- toggleField, numberField, textField, templateButton, isPart, refreshField, setStatus, status, run, build, record; addOns: the panel's for
-- AddOnBuild; generated: the list of what shows only while roads are Generated). Returns { frame (the section's), warning (see meshWarning),
-- templates (what shows only while they're not) }.
function PieceFields.section(ui: any): any
	local refreshField = ui.refreshField
	local warning = meshWarning(ui)
	local frame = ui.section(if CLOUD_PLUGIN then "Part, Union Or MeshPart" else "Part, Union Or Mesh")
	local keys: { string } = {}
	local function own(key: string): string
		table.insert(keys, key)
		return key
	end

	ui.note(
		"What each kind of piece is made of. Part (the default): plain parts, the easiest to edit. Union: that kind's parts of one look merged after "
			.. "each build, about 40 to a union, each keeping its color: far fewer instances. MeshPart: a MeshPart brick in place of each block, "
			.. "the same size, color and material (wedges and cylinders, as in climbing bends, sharp corners and roundabout islands, stay parts)."
			.. (if CLOUD_PLUGIN then "" else " Generated Mesh: that kind's parts made into meshes after each build, those of one look together, up to "
				.. "20,000 triangles a mesh, uploaded to Roblox and put in as MeshParts in their place (a warning first: the uploads go to your "
				.. "account, Roblox limits how many you can upload, and builds take longer; what can't be uploaded stays as parts; only to give roads "
				.. "to other people, their meshes may need allowing for them).")
			.. " Set All To sets every kind at once. What you've built already stays as it is till you select it and press Apply Piece Settings To "
			.. "Selected Roads, below, or build it again with the panel's settings.",
		if CLOUD_PLUGIN then "What everything you build is made of: parts, merged unions or MeshParts."
			else "What everything you build is made of: parts, merged unions, MeshParts, or meshes uploaded to Roblox."
	)
	for _, class in { "Generated Mesh", "MeshPart", "Union", "Part" } do
		if not table.find(Config.PIECE_CLASSES, class) then
			continue
		end
		ui.button("Set All To " .. class, function()
			local function apply()
				for _, kind in PieceFields.KINDS do
					-- (its banked curves with the rest)
					S[kind[2]] = if kind[2] == "BankedAs" then Config.BANKED_AS[1] else class
					refreshField[kind[2]]()
				end
				save()
				ui.setStatus(string.format("Every kind of piece is built from %s now. What's built already stays as it is till you press Rebuild Last "
					.. "Road (Build page), or select it and press Apply Piece Settings To Selected Roads, below.", if class == "Generated Mesh"
						then "Parts made into meshes after each build (uploaded to Roblox)"
						elseif class == "MeshPart" then "MeshParts (wedges and cylinders stay parts)"
						elseif class == "Union" then "Parts (merged into unions after each build)"
						else "Parts"))
			end
			if class ~= "Generated Mesh" then
				warning.drop()
				apply()
				return
			end
			warning.ask(function(yes)
				if yes then
					apply()
				else
					ui.setStatus("Nothing was set to Generated Mesh (the warning was cancelled).")
				end
			end)
		end)
	end

	for _, kind in PieceFields.KINDS do
		local label, key = kind[1] .. " Built From", own(kind[2])
		-- (set to Generated Mesh once its warning is accepted, nothing built so, or kept, before)
		ui.choiceField(label, key, if key == "BankedAs" then Config.BANKED_AS else Config.PIECE_CLASSES, nil, function(name, go)
			if name ~= "Generated Mesh" then
				warning.drop()
				return false
			end
			warning.ask(function(yes)
				if yes then
					go()
				else
					ui.setStatus(string.format("%s: still %s (Generated Mesh cancelled).", label, tostring(S[key])))
				end
			end)
			return true
		end)
		if kind[3] then
			local rows = frame:FindFirstChild("Rows"):GetChildren()
			table.insert(ui.generated, rows[#rows])
		end
	end
	ui.note(
		"Road: intersections and ramps too. Banked Curves: everything on a banked curve, its road, lines, sidewalks, barriers and all. Same As The Rest "
			.. "(the default) leaves each as its own kind is; a banked curve is mostly wedges, many more parts than a level one, so Union merges a "
			.. "lot there" .. (if CLOUD_PLUGIN then "" else ", and so does Generated Mesh") .. ". Lines: crosswalks and stop lines too. Median: raised "
			.. "or grass, with its curbs, and the islands of roundabouts and cul-de-sacs. Barriers: posts and curbs between lanes too. Sidewalks: "
			.. "curbs and driveways too. Bike Lanes and Transit / HOV: their paint. Parking and Emergency Lanes: where they have a surface of their "
			.. "own, and wheel stops. Street Features: speed bumps, raised crosswalks, manhole covers and storm drains. Bridges and Tunnels: roads' "
			.. "and railways'. Tracks: rails, sleepers, bed and the paving where they cross roads, a tram line's rails and paving too. Signs And "
			.. "Gates: what stands at level crossings. Wires And Signals: masts, poles, wires built as parts (Wires As, Rail > Wires / Signals), "
			.. "signals, buffer stops and switch gear, a tram line's wires and poles too. Stops: stations, tram stops and bus stops. Traffic Lights: "
			.. "poles, arms, lights, signals and warning signs. Road Signs: signs and their posts. What moves, lights up or has text on it stays a "
			.. "part of its own, so all of it still works, and models of your own, a custom barrier or bridge too, keep their own parts.",
		"What moves, lights up or has text stays a part of its own. So do models of your own."
	)

	ui.button("Apply Piece Settings To Selected Roads", function()
		local picked = Config.Selection:Get()
		local lines = AddOns.selected(picked)
		if #RoadData.selectedRoads(picked) + #RoadData.selectedRoads(picked, true) == 0 then
			ui.run(function()
				if #lines == 0 then
					error("Select what you've built (any part of each road, track, tram line, stop, set of traffic lights or sign; not a ramp or "
						.. "roundabout) first.", 0)
				end
				AddOnBuild.remade(ui.addOns, lines)
				ui.setStatus(string.format("Rebuilt %d selected with the panel's piece settings. %s", #lines, ui.status()))
			end)
			return
		end
		RoadData.rebuildSelected({
			run = ui.run, build = ui.build, setStatus = ui.setStatus, status = ui.status,
			-- (what's laid along roads with them, in the same undo step)
			record = function(name: string, fn: () -> (), onto: any, all: boolean?)
				return ui.record(name, function()
					fn()
					if #lines > 0 then
						AddOnBuild.remade(ui.addOns, lines, true)
					end
				end, onto, all)
			end,
		}, function(set: any, rec: any)
			RoadData.give(set, keys)
			-- (a track's crossings with settings of their own as well)
			local crossings = {}
			for i, one in rec.crossings or {} do
				crossings[i] = one
				if type(one) == "table" and type(one.settings) == "table" then
					crossings[i] = table.clone(one)
					crossings[i].settings = table.clone(one.settings)
					crossings[i].settings.CrossingsAs = S.CrossingsAs
				end
			end
			rec.crossings = if rec.crossings then crossings else nil
		end, "Rebuilt %d road(s) or track(s) with the panel's piece settings.", nil, "Both")
	end)
	ui.note(
		"Builds what you've selected (any part of each: roads, railway tracks, tram lines, stops, traffic lights, road signs; not ramps or roundabouts) "
			.. "again, made of what this section says, what's below too. All else about them stays as they were built, and Apply on any other page "
			.. "leaves what they're made of as it is. To give what's selected all of the panel's settings at once: Rebuild Selected Roads (current "
			.. "settings), Build page.",
		"Rebuilds the roads, tracks, stops, lights and signs you've selected, made of what's set here."
	)

	local out: any = { frame = frame, warning = warning }
	-- (a copy from the Creator Store has no Generated Mesh: see Config.CLOUD_PLUGIN)
	if not CLOUD_PLUGIN then
		ui.header("Generated Meshes")
		ui.choiceField("Generated Mesh Collision", own("GeneratedMeshCollision"), Config.MESH_COLLISIONS)
		ui.note(
			"Generated Mesh Collision: what a Generated Mesh of pieces that collide (road, sidewalks, barriers, median, "
				.. "platform) collides with. Invisible Parts (the default): its parts stay underneath, invisible, colliding "
				.. "exactly as before (the meshes only show; the road keeps those instances, fewer where pieces can be one "
				.. "without changing that, as a bend's wedges and a sidewalk's tiles). Mesh: the parts go and the "
				.. "meshes collide themselves: far fewer instances, but Roblox only approximates a mesh's shape with convex "
				.. "pieces, so cars and players may bump, snag or fall through in places. Lines and paint don't collide "
				.. "either way.",
			"What a Generated Mesh collides with: invisible parts under it (exact), or the mesh itself."
		)
		ui.button("Read The Generated Mesh Warning", function()
			warning.show()
		end)
	end

	out.templates = ui.header("Model Template Roads")
	ui.toggleField("Union Parts", own("TemplateUnionParts"))
	ui.note(
		"Union Parts (off by default): after each build, a Model Template road's plain parts of one look (material, "
			.. "transparency, collision) are merged into unions, about 40 parts to a union, each keeping its colors: far "
			.. "fewer instances, at a slower build. Unions can't be edited part by part (rebuild the road instead), and "
			.. "MeshParts or parts carrying a decal or texture stay as they are, as does any batch whose union fails. (A "
			.. "Generated road's parts are merged by what each kind of piece is built from: Union.)",
		"Merges a template road's parts into unions after each build: far fewer instances, slower builds."
	)

	table.insert(ui.generated, ui.header("Your Own Road Mesh"))
	ui.toggleField("Road Uses Custom Mesh", own("RoadMesh"))
	ui.textField("Road Mesh ID", own("RoadMeshId"), "rbxassetid://...")
	ui.templateButton("Road", "Road Mesh Template", ui.isPart, function()
		S.RoadMesh = true
		save()
		refreshField.RoadMesh()
	end)
	ui.toggleField("Lines Use Custom Mesh", own("MarkingMesh"))
	ui.textField("Line Mesh ID", own("MarkingMeshId"), "rbxassetid://...")
	ui.templateButton("Marking", "Line Mesh Template", ui.isPart, function()
		S.MarkingMesh = true
		save()
		refreshField.MarkingMesh()
	end)
	ui.choiceField("Mesh Length Axis", own("MeshAxis"), Config.AXES)
	ui.numberField("Road Mesh Tile Length (0 = stretch)", own("MeshTile"), 0, 2048)
	ui.choiceField("Mesh Collision (ID only)", own("MeshCollision"), Config.COLLISIONS)
	ui.note(
		"A custom mesh (from a mesh ID, or a selected MeshPart as a template) for the road or its lines, in place of what Road and Lines Built From "
			.. "say. A template wins over a Mesh ID and keeps its own look (a line's in the lines' own colors). "
			.. "Meshes are stretched to each piece's size; set the axis the mesh's length runs along. Baking markings into a "
			.. "road mesh texture and setting lines to None gives one part per road piece.",
		"A mesh of your own (by ID, or a selected MeshPart) for the road or its lines."
	)
	return out
end

return PieceFields
