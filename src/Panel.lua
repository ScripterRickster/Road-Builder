--[[
	Panel: The panel (buildPanel): what its pages are made with, the order they're laid out in, the build actions, placing points and the Build page. The
	other pages are in modules of their own: RoadPages, JunctionPages, MorePages, and one for each named so (BridgeTab, RailTab, StreetTab ...); the
	fields' makers in PanelFields. (Studio takes no script longer than 199,999 characters from a plugin, as Updates makes them: see tests/lint.)
]]

local PluginRef = require(script.Parent.PluginRef)
local Sections = require(script.Parent.Sections)
local Config = require(script.Parent.Config)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Lanes = require(script.Parent.Lanes)
local RingPaving = require(script.Parent.RingPaving)
local Templates = require(script.Parent.Templates)
local TemplateAnalysis = require(script.Parent.TemplateAnalysis)
local TemplateRoads = require(script.Parent.TemplateRoads)
local MarkingTexture = require(script.Parent.MarkingTexture)
local RoadData = require(script.Parent.RoadData)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)
local Connections = require(script.Parent.Connections)
local Network = require(script.Parent.Network)
local RampChecks = require(script.Parent.RampChecks)
local NoJoins = require(script.Parent.NoJoins)
local PlacedPoints = require(script.Parent.PlacedPoints)
local Examples = require(script.Parent.Examples)
local BridgeTab = require(script.Parent.BridgeTab)
local TunnelTab = require(script.Parent.TunnelTab)
local Tunnels = require(script.Parent.Tunnels)
local Ground = require(script.Parent.Ground)
local OwnModels = require(script.Parent.OwnModels)
local SamplePreview = require(script.Parent.SamplePreview)
local BridgePreview = require(script.Parent.BridgePreview)
local TunnelPreview = require(script.Parent.TunnelPreview)
local BarrierPreview = require(script.Parent.BarrierPreview)
local Banking = require(script.Parent.Banking)
local Rails = require(script.Parent.Rails)
local Switches = require(script.Parent.Switches)
local RailTab = require(script.Parent.RailTab)
local GeneratedMeshes = require(script.Parent.GeneratedMeshes)
local Updates = require(script.Parent.Updates)
local TurnPrompt = require(script.Parent.TurnPrompt)
local BuildKinds = require(script.Parent.BuildKinds)
local PieceFields = require(script.Parent.PieceFields)
local Features = require(script.Parent.Features)
local Finder = require(script.Parent.Finder)
local Places = require(script.Parent.Places)
local PanelFields = require(script.Parent.PanelFields)
local RoadPages = require(script.Parent.RoadPages)
local JunctionPages = require(script.Parent.JunctionPages)
local MorePages = require(script.Parent.MorePages)
local AddOns = require(script.Parent.AddOns)
local AddOnBuild = require(script.Parent.AddOnBuild)
local AddOnTab = require(script.Parent.AddOnTab)
local Traffic = require(script.Parent.Traffic)
local TramRoutes = require(script.Parent.TramRoutes)
local Driveways = require(script.Parent.Driveways)
local DrivewayTab = require(script.Parent.DrivewayTab)
local RoadSplit = require(script.Parent.RoadSplit)
local Street = require(script.Parent.Street)
local LightsTab = require(script.Parent.LightsTab)
local SignsTab = require(script.Parent.SignsTab)
local StreetTab = require(script.Parent.StreetTab)
local TemplateCheck = require(script.Parent.TemplateCheck)
local TrafficTab = require(script.Parent.TrafficTab)

local plugin = PluginRef.plugin
local Selection = Config.Selection
local POINTS_FOLDER = Config.POINTS_FOLDER
local ROADS_FOLDER = Config.ROADS_FOLDER
local CLOUD_PLUGIN = Config.CLOUD_PLUGIN
local POINT_MARKERS = Config.POINT_MARKERS
local DEFAULTS = Config.DEFAULTS
local S = Config.S
local save = Config.save
local Materials = CustomMaterials.Materials
local laneLayout = Lanes.laneLayout
local edgeLineAt = Lanes.edgeLineAt
local Ring = RingPaving.Ring
local TEMPLATE_CHOICES = Templates.TEMPLATE_CHOICES
local getTemplate = Templates.getTemplate
local record = Templates.record
local setTemplate = Templates.setTemplate
local currentTemplate = Templates.currentTemplate
local analyzeRoad = TemplateAnalysis.analyzeRoad
local TemplateRoad = TemplateRoads.TemplateRoad
local HttpService = RoadData.HttpService
local ID_ATTR = RoadData.ID_ATTR
local DATA_ATTR = RoadData.DATA_ATTR
local settingsSnapshot = RoadData.settingsSnapshot
local readRoad = RoadData.readRoad
local storedRoads = RoadData.storedRoads
local roadContext = RoadContext.roadContext
local Plan2 = PlanGeometry.Plan2
local Connect = Connections.Connect
local breathe = Network.breathe
local buildNetwork = Network.buildNetwork
local findRampRoads = RampChecks.findRampRoads
local rampSnap = RampChecks.rampSnap
local explainRampMiss = RampChecks.explainRampMiss
local checkRamp = RampChecks.checkRamp
local sortedParts = PlacedPoints.sortedParts
local SavedPoints = PlacedPoints.SavedPoints
local pointUpdates = PlacedPoints.pointUpdates
local PanelParts = Examples.PanelParts

-- The panel, built in a function of its own: its many locals get registers of their own (a chunk has 200).
local function buildPanel()
	local toolbar = plugin:CreateToolbar("Road Builder")
	local openButton = toolbar:CreateButton("RoadBuilder", "Open the Road Builder panel (" .. Config.VERSION_NAME .. ")",
		Config.ICON, "Road Builder")
	openButton.ClickableWhenViewportHidden = true

	local widget = plugin:CreateDockWidgetPluginGui(
		"RoadBuilderPanel",
		DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 320, 640, 260, 300)
	)
	widget.Title = "Road Builder " .. Config.VERSION_NAME
	local tabs: any = {}
	openButton:SetActive(widget.Enabled)
	openButton.Click:Connect(function()
		widget.Enabled = not widget.Enabled
	end)
	widget:GetPropertyChangedSignal("Enabled"):Connect(function()
		openButton:SetActive(widget.Enabled)
		-- (closed: clicks in the viewport place nothing more, and what a tab has drawn there is hidden till it's open again)
		if not widget.Enabled and tabs.stopPlacing then
			tabs.stopPlacing()
		end
		for _, show in tabs.drawn or {} do
			show(widget.Enabled)
		end
	end)

	local C = Enum.StudioStyleGuideColor
	-- (shades: the theme's colors, each asked for once: the panel has thousands of things in a few of them)
	local themed, shades = {}, {}
	local function theme(inst, prop, color)
		table.insert(themed, { inst, prop, color })
		shades[color] = shades[color] or settings().Studio.Theme:GetColor(color)
		inst[prop] = shades[color]
	end
	settings().Studio.ThemeChanged:Connect(function()
		local th = settings().Studio.Theme
		table.clear(shades)
		for _, t in themed do
			t[1][t[2]] = th:GetColor(t[3])
		end
	end)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Pages"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	theme(scroll, "BackgroundColor3", C.MainBackground)
	scroll.Parent = widget

	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 4)
	listLayout.Parent = scroll

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 14)
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.Parent = scroll

	local order = 0
	local container = scroll
	local function add(inst)
		order += 1
		inst.LayoutOrder = order
		inst.Parent = container
		return inst
	end

	-- The settings come in pages (called tabs: what they were), each in one of the places in the column at the left: see Places, which lays all of
	-- that out, and has tabs.show open them. The status shows along the bottom whichever is open.
	tabs = {
		names = { "Build", "Road", "Markings", "Median", "Barriers", "Sidewalks", "Bike Lanes", "Parking", "Transit / HOV",
			"Intersections", "Street Features", "Emergency", "Platform", "Bridges", "Tunnels", "Terrain", "Ramps", "Roundabouts", "Rails", "Level Crossings",
			"Wires / Signals", "Trams", "Stations / Stops", "Traffic Lights", "Road Signs", "AI Traffic", "AI Cars", "AI Trains", "Import City", "Templates", "Advanced" },
		buttons = {},
		pages = {},
		drawn = {},
		-- (what each list there is to pick from has, by the button that drops it down: see Finder)
		lists = {},
		footer = Instance.new("Frame"),
	}
	do
		local footer = tabs.footer
		footer.BorderSizePixel = 1
		footer.AnchorPoint = Vector2.new(0, 1)
		footer.Position = UDim2.fromScale(0, 1)
		footer.Size = UDim2.fromScale(1, 0)
		footer.AutomaticSize = Enum.AutomaticSize.Y
		theme(footer, "BackgroundColor3", C.MainBackground)
		theme(footer, "BorderColor3", C.Border)
		footer.Parent = widget
		local inset = Instance.new("UIPadding")
		inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
		inset.PaddingTop, inset.PaddingBottom = UDim.new(0, 5), UDim.new(0, 5)
		inset.Parent = footer
		for i, name in tabs.names do
			local page = Instance.new("Frame")
			page.Name = name
			page.BackgroundTransparency = 1
			page.Size = UDim2.fromScale(1, 0)
			page.AutomaticSize = Enum.AutomaticSize.Y
			page.LayoutOrder = i
			page.Visible = false
			local layout = Instance.new("UIListLayout")
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Padding = UDim.new(0, 4)
			layout.Parent = page
			page.Parent = scroll
			tabs.pages[name] = page
		end
		-- what's laid out next goes on this page
		function tabs.open(name)
			tabs.at = tabs.pages[name]
			container = tabs.at
		end
		tabs.open(tabs.names[1])
	end

	local function newLabel(text, bold, color)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = if bold then Enum.Font.SourceSansBold else Enum.Font.SourceSans
		l.TextSize = if bold then 16 else 14
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextWrapped = true
		l.Text = text
		theme(l, "TextColor3", color or C.MainText)
		return l
	end

	-- Starts a section on the tab being laid out (see tabs.open): the rows laid out next, which can be shown or hidden together, and
	-- folded away under its heading by the user (see Sections). Returns it.
	tabs.folds = Sections.new({ tabs = tabs, theme = theme, newLabel = newLabel, C = C })
	tabs.places = Places.new({
		widget = widget, tabs = tabs, scroll = scroll, theme = theme, newLabel = newLabel, C = C,
		opened = function(name)
			-- (its summary follows other pages' settings too: the road's lanes give its ring's width)
			if name == "Roundabouts" and tabs.ringSummary then
				tabs.ringSummary()
			end
			-- (the settings of the Bridge Type set, which a template or a road's settings may have changed; the Tunnel Type's likewise)
			if name == "Bridges" and tabs.bridges then
				tabs.bridges.show()
			end
			if name == "Tunnels" and tabs.tunnels then
				tabs.tunnels.show()
			end
			if name == "Traffic Lights" then
				LightsTab.shown()
			end
			if name == "Road Signs" then
				SignsTab.shown()
			end
			if name == "Templates" and tabs.templates then
				tabs.templates.show()
			end
		end,
	})
	-- Find A Setting, over the tabs: everything on them, and the lessons, found by a word (see Finder).
	tabs.find = Finder.new({ widget = widget, tabs = tabs, scroll = scroll, theme = theme, newLabel = newLabel })
	local function section(title)
		container = tabs.at
		local f, rows = tabs.folds.add(title)
		add(f)
		container, tabs.rows = rows, rows
		return f
	end
	-- A group of rows in it under a smaller heading of its own, folding likewise: up to the next one, or tabs.ungroup. Returns it. shut: it comes folded.
	local function header(text, shut: boolean?)
		tabs.ungroup()
		local f, rows = tabs.folds.add(text, true, shut)
		add(f)
		container = rows
		return f
	end
	function tabs.ungroup()
		container = tabs.rows
	end

	-- The notes under the fields (their descriptions), Short or Full (Descriptions, Advanced tab: this computer's own
	-- choice, kept in the plugin's settings like Preview Windows; Short by default). A note with a short version shows
	-- that while they're Short, More under it showing the whole of it (Less folding it again), and the whole while
	-- they're Full; one without (short already, or a text that changes: the roundabout's summary), the whole either way.
	-- tabs.notes: full (whether they're Full), list (every note with a short version: { label, more, text, short,
	-- open }), paint(note) and set(full).
	tabs.notes = { full = plugin:GetSetting("RoadBuilder_Descriptions") == "Full", list = {} }
	function tabs.notes.paint(n: any)
		local full = tabs.notes.full or n.open
		n.label.Text = if full then n.text else n.short
		n.more.Visible = not tabs.notes.full
		n.more.Text = if n.open then "Less \u{25B2}" else "More \u{25BC}"
	end
	function tabs.notes.set(full: boolean)
		tabs.notes.full = full
		plugin:SetSetting("RoadBuilder_Descriptions", if full then "Full" else "Short")
		for _, n in tabs.notes.list do
			n.open = false
			tabs.notes.paint(n)
		end
	end
	-- Returns the note's label, and what's kept of it in that list.
	local function note(text, short): (any, any)
		local l = newLabel(text, false, C.SubText)
		l.Size = UDim2.new(1, 0, 0, 0)
		l.AutomaticSize = Enum.AutomaticSize.Y
		if not short then
			return add(l), nil
		end
		local f = Instance.new("Frame")
		f.Name = "Note"
		f.BackgroundTransparency = 1
		f.Size = UDim2.new(1, 0, 0, 0)
		f.AutomaticSize = Enum.AutomaticSize.Y
		local lines = Instance.new("UIListLayout")
		lines.SortOrder = Enum.SortOrder.LayoutOrder
		lines.Parent = f
		l.LayoutOrder = 1
		l.Parent = f
		local more = Instance.new("TextButton")
		more.Name = "More"
		more.LayoutOrder = 2
		more.BackgroundTransparency = 1
		more.Size = UDim2.fromOffset(0, 16)
		more.AutomaticSize = Enum.AutomaticSize.X
		more.Font = Enum.Font.SourceSansSemibold
		more.TextSize = 13
		theme(more, "TextColor3", C.LinkText)
		more.Parent = f
		local n = { label = l, more = more, text = text, short = short, open = false }
		more.MouseButton1Click:Connect(function()
			n.open = not n.open
			tabs.notes.paint(n)
		end)
		table.insert(tabs.notes.list, n)
		tabs.notes.paint(n)
		add(f)
		return l, n
	end

	-- (a label too long for its line goes on to a second, its row growing with it: the control beside it stays as high as a row is)
	local function row(text)
		local f = Instance.new("Frame")
		f.BackgroundTransparency = 1
		f.Size, f.AutomaticSize = UDim2.new(1, 0, 0, 22), Enum.AutomaticSize.Y
		local l = newLabel(text)
		l.Size, l.AutomaticSize = UDim2.new(0.55, -6, 0, 22), Enum.AutomaticSize.Y
		l.Parent = f
		return add(f), l
	end

	local function control(parent, class)
		local c = Instance.new(class)
		c.Size = UDim2.new(0.45, 0, 0, 22)
		c.Position = UDim2.fromScale(0.55, 0)
		c.Font = Enum.Font.SourceSans
		c.TextSize = 14
		c.BorderSizePixel = 1
		theme(c, "TextColor3", C.MainText)
		theme(c, "BorderColor3", C.Border)
		theme(c, "BackgroundColor3", if class == "TextBox" then C.InputFieldBackground else C.Button)
		if class == "TextBox" then
			c.ClearTextOnFocus = false
		end
		c.Parent = parent
		if class == "TextButton" then
			tabs.places.control(c)
		end
		return c
	end

	local refreshField = {}
	tabs.refreshField = refreshField
	-- (what fields and buttons show of the place itself, which materials and models of yours it has: each a function showing it
	-- as it now is, all called as that may have changed: undone, a tab opened, a material added or taken away)
	tabs.shows = { tabs.folds.paint }
	function tabs.fresh()
		for _, show in tabs.shows do
			show()
		end
	end
	for _, signal in { Config.ChangeHistoryService.OnUndo, Config.ChangeHistoryService.OnRedo } do
		signal:Connect(tabs.fresh)
	end
	do
		local MaterialService = game:GetService("MaterialService")
		local waiting = false
		local function later()
			if not waiting then
				waiting = true
				task.defer(function()
					waiting = false
					tabs.fresh()
				end)
			end
		end
		MaterialService.DescendantAdded:Connect(later)
		MaterialService.DescendantRemoving:Connect(later)
	end
	-- (how each field is made, and the lists and windows some have: see PanelFields)
	local fields = PanelFields.new({ tabs = tabs, C = C, theme = theme, newLabel = newLabel, row = row, control = control, refreshField = refreshField })
	local pickers, numberField, textField, toggleField = fields.pickers, fields.numberField, fields.textField, fields.toggleField
	local choiceField, materialField, colorField = fields.choiceField, fields.materialField, fields.colorField

	local function button(text, onClick)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, 0, 0, 28)
		b.Font = Enum.Font.SourceSansSemibold
		b.TextSize = 15
		b.BorderSizePixel = 1
		b.Text = text
		theme(b, "TextColor3", C.ButtonText)
		theme(b, "BackgroundColor3", C.Button)
		theme(b, "BorderColor3", C.Border)
		local function press()
			Config.recover()
			-- (a list left open might no longer say what there is)
			tabs.closeList()
			onClick()
		end
		b.MouseButton1Click:Connect(press)
		tabs.places.button(b, press)
		return add(b)
	end

	local statusLabel = newLabel("Ready.", false, C.SubText)
	statusLabel.Size = UDim2.new(1, 0, 0, 0)
	statusLabel.AutomaticSize = Enum.AutomaticSize.Y

	-- (the thread running an action: another waits its turn; one that died without finishing, as when Studio stops a
	-- script that ran too long, frees it, so the panel never stays stuck; an error shows here and in the Output, with
	-- where it happened: see run)
	local busy: thread? = nil

	-- The status, said (tabs.said counts them), and in the Output's General Logs (see Config.Output): as it's said,
	-- outside an action; an action's, its last once it's done (see run).
	tabs.said = 0
	local function setStatus(msg)
		statusLabel.Text = msg
		tabs.said += 1
		if not (busy and coroutine.status(busy) ~= "dead") then
			Config.Output.log(msg)
		end
	end
	tabs.say = setStatus

	-- (a ring turning to the left of the status while an action runs, so it's plain it's still going: making meshes,
	-- waiting out Roblox's upload limit, ...: in the status, the text moved over for it)
	local SPIN = 12
	local statusInset = Instance.new("UIPadding")
	statusInset.Parent = statusLabel
	local spinner = Instance.new("Frame")
	spinner.Name = "Working"
	spinner.BackgroundTransparency = 1
	spinner.Size = UDim2.fromOffset(SPIN, SPIN)
	spinner.Position = UDim2.fromOffset(-(SPIN + 5), 3)
	spinner.Visible = false
	local spinRound = Instance.new("UICorner")
	spinRound.CornerRadius = UDim.new(0.5, 0)
	spinRound.Parent = spinner
	local spinLine = Instance.new("UIStroke")
	spinLine.Thickness = 2
	theme(spinLine, "Color", C.MainButton)
	spinLine.Parent = spinner
	-- (fading out round one side: turned, it reads as a spinning ring)
	local spinFade = Instance.new("UIGradient")
	spinFade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.55, 0.35), NumberSequenceKeypoint.new(1, 1),
	})
	spinFade.Parent = spinLine
	spinner.Parent = statusLabel

	--------------------------------------------------------------------------------
	-- Actions
	--------------------------------------------------------------------------------

	-- the spinner shown (the status moved over for it) or hidden; it turns each frame while shown. Should the action's
	-- thread have died without finishing (Studio stopped it: what it had changed is put back by now, see Config.during), it
	-- hides itself and says so.
	local turning: any = nil
	local function working(on: boolean)
		spinner.Visible = on
		statusInset.PaddingLeft = UDim.new(0, if on then SPIN + 6 else 0)
		if on and not turning then
			turning = game:GetService("RunService").Heartbeat:Connect(function(dt: number)
				if not busy or coroutine.status(busy) == "dead" then
					working(false)
					if busy then
						busy = nil
						setStatus("Studio stopped that part way: it ran longer than Studio lets a script run without a break. Your settings are as "
							.. "you set them, and nothing half built is left. Try fewer or shorter roads at a time, or give scripts longer "
							.. "(Script Timeout Length, in Studio's settings).")
						Config.Output.error(statusLabel.Text)
					end
					return
				end
				spinner.Rotation = (spinner.Rotation + 330 * dt) % 360
			end)
		elseif not on and turning then
			turning:Disconnect()
			turning = nil
		end
	end
	-- (quiet: one that isn't a button's, let go of without a word while another runs)
	local function run(fn, quiet: boolean?)
		if busy and coroutine.status(busy) ~= "dead" then
			if not quiet and busy ~= coroutine.running() then
				statusLabel.Text = "Still working on the last thing you pressed: press it again once that's done."
			end
			return
		end
		busy = coroutine.running()
		Config.recover()
		working(true)
		-- (models of your own as they now are; what's said of them, after what it did: see OwnModels.note)
		OwnModels.fresh()
		local said = tabs.said
		local ok, err = xpcall(fn, function(e: any): any
			return { e, debug.traceback(tostring(e), 2) }
		end)
		-- (said while still busy: an error goes to the Output as an error, not a log too)
		if not ok then
			setStatus("Error: " .. tostring(err[1]))
		elseif #OwnModels.notes() > 0 then
			setStatus(statusLabel.Text .. " " .. table.concat(OwnModels.notes(), " "))
		end
		busy = nil
		working(false)
		if not ok then
			Config.Output.error(tostring(err[2]))
		elseif tabs.said ~= said then
			Config.Output.log(statusLabel.Text)
		end
		-- (what a setting changed meanwhile asked for: see updatePoints)
		if tabs.late then
			tabs.late()
		end
	end
	-- (the preview windows build nothing while an action runs: see SamplePreview.busy)
	function SamplePreview.busy(): boolean
		return busy ~= nil and coroutine.status(busy) ~= "dead"
	end

	-- lastBuild = the last road built with the panel's settings (not one built again with its own: see build), for Rebuild
	-- Last Road: { id, points, model, ramp = params or nil, settings = what it was built with, roundabout, track, carried };
	-- or { addOn } (see AddOnBuild). carried: what the panel had for each setting that was the road's own even so (where its
	-- points lie, one that carried another road on: see Connect.plan).
	local lastBuild: any

	-- (the panel's settings as they were when an action building several began: what each of them goes by, see build)
	local frozen: any = nil

	-- (the traffic nodes there are, laid again on the roads as they now are, inside the recording that built those: one that builds several,
	-- at its end. late: they're to be; why: what stopped it, if anything did: see Traffic)
	local nodes: any = { late = false, why = nil }
	local function layNodes()
		if frozen then
			nodes.late = true
			return
		end
		nodes.late = false
		local _, why = Traffic.follow()
		nodes.why = why
		require(script.Parent.Walks).changed()
		require(script.Parent.TrainPaths).follow()
	end

	-- Several builds as one undo step (see Templates.record), by the panel as it is now: failing (or stopped part way by Studio),
	-- the last road built, and what's selected, are what they were too. all: what it was asked to build is all selected then, not just the last
	-- (tabs.several: the ids of those so far, in order, and each one's model as it now is: one may be built again with the next, see build).
	local function batch(name: string, fn: () -> (), onto: string?, all: boolean?)
		local last, picked, done, before, outer = lastBuild, Selection:Get(), false, frozen, tabs.several
		tabs.several = if all then { ids = {}, models = {} } else outer
		Config.during(function()
			frozen, tabs.several = before, outer
			if not done then
				lastBuild = last
				Selection:Set(picked)
			end
		end, function()
			frozen = frozen or settingsSnapshot()
			record(name, function()
				-- (the walking paths once, at the end of it all)
				require(script.Parent.Walks).together(function()
					fn()
					if nodes.late and not before then
						frozen = nil
						layNodes()
					end
				end)
			end, onto)
			if all then
				-- (and what's selected by now: tram lines, stops, lights and signs built after them)
				local list: { any }, now = {}, Selection:Get()
				for _, id in tabs.several.ids do
					table.insert(now, tabs.several.models[id])
				end
				for i = #now, 1, -1 do
					if now[i].Parent and not table.find(list, now[i]) then
						table.insert(list, 1, now[i])
					end
				end
				Selection:Set(list)
			end
			done = true
		end)
	end
	-- (rec, read when a batch began, as it now is: see RoadData.again)
	local function still(rec: any): any
		return RoadData.again(rec) or error(string.format("'%s' was deleted while this was running, so nothing was changed.",
			rec.model.Name), 0)
	end

	-- The panel's settings as they are now, for road rec (its settings, track, carried) built again: all but what isn't on the
	-- panel, whether it's a bridge or a tunnel all along (see Build), and, for one that carried another road on, where its
	-- points lie while the panel's is as it was then.
	local function panelFor(rec: any): any
		local was, set = rec.settings or {}, settingsSnapshot()
		local roomy = rec.track == true or set.Style == "Generated"
		set.BridgeWhole, set.TunnelWhole = roomy and was.BridgeWhole == true, roomy and was.TunnelWhole == true
		for k, v in rec.carried or {} do
			if Connect.same(set[k], v) then
				set[k] = if was[k] == nil then DEFAULTS[k] else was[k]
			end
		end
		return set
	end

	-- Road contexts (see roadContext) of the stored roads recs, by id, for snapping and checking ramps: each is kept
	-- while its road's data and position stay the same, so clicking along a ramp doesn't lay the highway out each time.
	-- all: template roads' too (see TemplateRoad.context), for where they meet roads (no ramp joins one).
	local contextsFor
	do
		local contextCache = {}
		function contextsFor(recs: any, all: boolean?): any
			for id in contextCache do
				if not recs[id] then
					contextCache[id] = nil
				end
			end
			return function(id)
				local rec = recs[id]
				if not rec or rec.ramp then
					return nil
				end
				local model = rec.model
				local key = if model
					then tostring(model:GetAttribute(DATA_ATTR)) .. tostring(model:GetPivot()) .. Connect.key(rec)
					else nil
				local kept = contextCache[id]
				local ctx
				if key and kept and kept.key == key and kept.model == model then
					ctx = kept.ctx or nil
				else
					ctx = roadContext(rec) or TemplateRoad.context(rec)
					if key then
						contextCache[id] = { key = key, model = model, ctx = ctx or false }
					end
				end
				return if ctx and (all or not ctx.template) then ctx else nil
			end
		end
	end

	-- Where ways into intersections on the roads just built (built: see buildNetwork, each with its intersections, joins)
	-- have turn lanes asked for added and a slip lane that don't both fit, which gives way not chosen yet (see
	-- junctionApproaches' majorBays: note.slip; a turn lanes entry's fit, see roadJoins' turnOf): each { road, key (its
	-- turn lanes' key on that road), run (studs there are for them with the slip lane), least, wanted (what they'd take at
	-- the least, at full length), toEnd (that's as far as the road goes), length (how long they'd be with a plain corner
	-- instead), asked (as long as asked for) }.
	local function turnConflicts(built: { any }): { any }
		local found, seen = {}, {}
		local function add(turn: any, note: any)
			if not (turn and note and note.slip and turn.fit == nil and turn.road and turn.key) then
				return
			end
			local k = turn.road .. "\0" .. turn.key
			if not seen[k] then
				seen[k] = true
				table.insert(found, {
					road = turn.road, key = turn.key, run = tonumber(note.run) or 0, least = tonumber(note.least) or 0,
					wanted = tonumber(note.wanted) or 0, toEnd = note.toEnd == true, length = note.slip.length,
					asked = turn.length,
				})
			end
		end
		for _, b in built do
			local joins = b.joins
			-- (its own ways in where it stops at a road, and where it runs through)
			for _, ap in (if joins then joins.cuts else {}) do
				local turns = ap.j.turn and ap.j.turn[ap.minor.rec.id]
				add(turns and turns[ap.dirIn], ap.bayNote)
			end
			for _, ap in (if joins then joins.mouths else {}) do
				local turns = ap.j.turn and ap.j.turn[ap.major.rec.id]
				for dir, note in ap.j.majorNote or {} do
					add(turns and turns[dir], note)
				end
			end
		end
		return found
	end
	-- (asked about once a build is done, see TurnPrompt; answered, see decideTurns)
	local turnPrompt = TurnPrompt.turnPrompt({ theme = theme, newLabel = newLabel })
	local askTurns: (built: { any }) -> ()
	-- (ways in answered while an action was still running, to be built as chosen once it's done: road .. "\0" .. key ->
	-- the choice, so the builds still to come in it don't ask about them again)
	local decided: { [string]: string } = {}

	-- (whether the status has said that grass comes up through a road: once is enough)
	local toldOfGrass = false

	-- Builds a road from waypoints, or a ramp with rampParams = { lanes, taper, laneLength, start?, finish? } (start /
	-- finish = ids of the roads its first / last point joins; found from the points when missing), with the panel's settings.
	-- One already there through the same points is replaced (see Connect.takeOver). rebuild: one to build again, or that has
	-- an id already: { id (nil: a new one, whatever else is given), model (what it replaces; pivot: as that lay when points were
	-- read from it), settings (to build it with, not the
	-- panel's; last: they are the panel's, see panelFor), turns, crossings, driveways, street, links, shaping (which of its settings that
	-- shape its corners are the panel's, see RoadData.SHAPING), folder (the kept points it's built from, see SavedPoints), check
	-- (called with what's built, before any of it is in the place: an error there leaves everything as it was), split (it's the first
	-- half of a road split in two, the other among recs: see RoadSplit.plan) }.
	-- Returns its model. Everything is built first, so the undo step
	-- only swaps the new models in (and runs onBuilt(its id), if given).
	-- recs (optional) = the stored roads to build among, when start / finish came from them (a copied road gets a new id
	-- each time they're read). ends (optional, a road) = the built roads' ends its first / last point was snapped onto
	-- ({ start, finish } = { id, at }, see Connect.plan).
	-- ring: a roundabout's (see Ring): points round it, built with the panel's settings as its ring needs them (or with
	-- ring's, a table of them). bridge: a bridge all along (Build: Bridge, see Bridges); tunnel: a tunnel all along
	-- (Build: Tunnel, see Tunnels). track: a railway track (Build: Railway, see Rails), the roads it crosses with it; a road
	-- keeps none of a track's settings, nor a track a road's (see Config.RAIL).
	local function build(points: any, rebuild: any, rampParams: any, onBuilt: any?, recs: any?, ends: any?, ring: any?, bridge: boolean?, tunnel: boolean?, track: boolean?): any
		-- (the panel as it is now, before it can be changed in a frame this gives Studio; or as it was when a batch of them began)
		local panel = frozen or settingsSnapshot()
		-- (whether what it's to replace is there now, before it can be deleted in one)
		local present = rebuild ~= nil and rebuild.model ~= nil and rebuild.model.Parent ~= nil
		local own = rebuild ~= nil and rebuild.settings ~= nil and not rebuild.last
		local using = if rebuild and rebuild.settings then RoadData.wholeSettings(rebuild.settings) else panel
		if not track then
			-- (a marking texture asked for that Roblox refused then: see MarkingTexture)
			MarkingTexture.makeOwed(using, setStatus)
		end
		recs = recs or storedRoads()
		Connect.resolve(recs)
		breathe()
		if ring then
			-- (as the panel has them, or ring: a table of them as Ring.settings gives, sized to fit, see buildRing)
			using = if type(ring) == "table" then ring else Ring.settings(panel)
		end
		-- (with the custom template's name, for a template road: see TemplateRoad.named)
		using = if track then Config.RAIL.forTrack(using) else Config.RAIL.forRoad(TemplateRoad.named(using))
		if bridge then
			if not track and using.Style ~= "Generated" then
				error("Bridges are built under Generated roads: set Road Style (Road > Size And Surface) to Generated first.", 0)
			end
			using = table.clone(using)
			using.BridgeWhole, using.TunnelWhole = true, false
		end
		if tunnel then
			if not track and using.Style ~= "Generated" then
				error("Tunnels are built round Generated roads: set Road Style (Road > Size And Surface) to Generated first.", 0)
			end
			using = table.clone(using)
			using.TunnelWhole, using.BridgeWhole = true, false
		end
		-- (with which models of yours it's built from: see Templates.keepOwn)
		local giveIds: () -> ()
		local goneModels: { string }
		using, giveIds, goneModels = Templates.keepOwn(using)
		-- (built again right where one is: in its place, and that of any more stacked there)
		local tracks: any = nil
		local instead: any, stacked: { any } = nil, {}
		local afresh = not (rebuild and rebuild.id)
		local turned = false
		if ends and not rampParams then
			points, ends, turned = Connect.driven(points, ends, using)
		end
		if afresh and not ring then
			tracks = if track then RoadData.storedTracks() else nil
			instead, stacked = Connect.takeOver(points, using, tracks or recs, rampParams ~= nil)
			for k, v in if instead then rebuild or {} else {} do
				instead[k] = if instead[k] == nil then v else instead[k]
			end
			rebuild = instead or rebuild
			-- (snapped onto an end of one of those: they're gone)
			for _, rec in if instead and ends then { instead, table.unpack(stacked) } else {} do
				for _, e in { "start", "finish" } do
					ends[e] = if ends[e] and ends[e].id ~= rec.id then ends[e] else nil
				end
			end
		end
		local id = if rebuild and rebuild.id then rebuild.id else HttpService:GenerateGUID(false)
		local model = rebuild and rebuild.model
		-- (as it lay when these points were read from it)
		local lay = rebuild and rebuild.pivot
		if present and not model.Parent then
			error(string.format("'%s' was deleted while this was being built, so nothing was changed: press it again.", model.Name), 0)
		elseif rebuild and not (model and model.Parent) then
			tracks = tracks or (if track then RoadData.storedTracks() else nil)
			local all = tracks or recs
			local back = all[id]
			if back and (RoadData.mine(back.model) or RoadData.samePoints(back.points, points)) then
				-- (undone since, or built again: the road back in its place under that id is the one replaced)
				model, lay = back.model, nil
			elseif back then
				-- (only a copy of it left, elsewhere: that one goes on as a road of its own)
				back.id = HttpService:GenerateGUID(false)
				all[id], all[back.id] = nil, back
			end
		end
		-- (whether there's one to replace, and where its points were till now: its kept points, unless they've been moved since, are there)
		local there: any, wasAt: { [string]: any } = nil, {}
		local target: any = {
			id = id, points = points, settings = using, model = model, roundabout = if ring then true else nil,
			track = if track then true else nil,
		}
		if model and model.Parent then
			-- (still joined end to end where it was, with its turn lanes; a track's crossings still with their own settings: as
			-- it's stored, a copy's to what lies by it, see RoadData)
			tracks = tracks or (if track then RoadData.storedTracks() else nil)
			local stored = (tracks or recs)[id]
			stored = if stored and stored.model == model then stored else readRoad(model)
			there = model
			wasAt[id] = if rebuild and rebuild.split then rebuild.split.rec.points else stored and stored.points
			target.pivot = lay or (stored and stored.pivot)
			target.moved = stored and stored.moved
			target.links = stored and stored.links
			target.turns = stored and stored.turns
			target.crossings = stored and stored.crossings
			target.driveways = stored and stored.driveways
			target.street = stored and stored.street
			target.traffic = stored and stored.traffic
			target.part, target.cut = stored and stored.part, stored and stored.cut
			target.given = stored and stored.given
			target.givenJoin = stored and stored.givenJoin
		end
		if instead then
			target.links = instead.links
		end
		if rebuild and rebuild.links then
			target.links = target.links or rebuild.links
		end
		target.part, target.cut = target.part or (rebuild and rebuild.part), target.cut or (rebuild and rebuild.cut)
		if not (model and model.Parent) and target.cut then
			-- (split from another that's there: joined to it again)
			target.links = RoadSplit.rejoin(target.links, target.cut, points, recs)
		end
		if rebuild and rebuild.crossings then
			target.crossings = rebuild.crossings
		end
		for _, k in { "driveways", "street", "traffic" } do
			if rebuild and rebuild[k] then
				target[k] = rebuild[k]
			end
		end
		if rebuild and rebuild.turns then
			target.turns = if next(rebuild.turns) then rebuild.turns else nil
		end
		if rebuild and rebuild.given then
			target.given, target.givenJoin = rebuild.given, rebuild.givenJoin
		end
		local taken: { any } = {}
		if ends and not rampParams and (ends.start or ends.finish) then
			-- (one there in its place aside meanwhile: the ends it's joined to are free for this one)
			local old, was = recs[id], target
			recs[id] = nil
			target, taken = Connect.plan(points, ends, target.settings, recs, id)
			target.turned = turned or nil
			if target.id == id then
				recs[id] = old
				target.model, target.turns, target.crossings, target.driveways = was.model, was.turns, was.crossings, was.driveways
				target.street, target.part, target.cut = was.street, was.part, was.cut
				target.traffic = was.traffic
				target.given, target.givenJoin, target.pivot = was.given, was.givenJoin, was.pivot
				for e, link in was.links or {} do
					target.links = target.links or {}
					target.links[e] = target.links[e] or link
				end
			elseif old then
				-- (the one there, with what it had from any stacked on it, goes with it into the road it carries on, what's joined to
				-- it to that)
				Connect.handOver(was, target, recs, Connect.endsOn(was, target))
				table.insert(stacked, old)
			end
			there = there or target.model
		end
		-- (the last given the panel's settings: its corners are as the panel says where it meets others, see TemplateRoad.shaper)
		-- (given some of them, the corners' or how it joins: those as the panel says, the others as they were)
		local shaping = if own then rebuild.shaping else { given = true, givenJoin = true }
		if shaping and not track then
			local latest = 0
			for _, rec in recs do
				latest = math.max(latest, tonumber(rec.given) or 0, tonumber(rec.givenJoin) or 0)
			end
			local given, join = target.given or 0, target.givenJoin or target.given or 0
			given, join = if shaping.given then latest + 1 else given, if shaping.givenJoin then latest + 1 else join
			target.given, target.givenJoin = given, if join ~= given then join else nil
		end
		table.move(stacked, 1, #stacked, #taken + 1, taken)
		-- (the roads it takes in go with this build: no bridge stands on them, see Bridges)
		if #taken > 0 then
			target.retired, target.took = {}, {}
			for _, rec in taken do
				table.insert(target.retired, rec.model)
				target.took[rec.id] = true
			end
		end
		-- (no wider where it carries on half of a two-way road than that half)
		local wide = tonumber(target.settings.Width) or DEFAULTS.Width
		if not rampParams and not track then
			target.settings = Connect.fit(target.settings, target.links, recs)
		end
		local narrowed = target.narrowed or (tonumber(target.settings.Width) or DEFAULTS.Width) < wide - 0.05
		local joined = recs[target.id] and recs[target.id].linked
		if ((target.links and next(target.links)) or (joined and next(joined))) and target.settings.Closed then
			-- (a road joined end to end, whichever of the two carries on from the other, runs on from there: not a loop of its own)
			target.settings = table.clone(target.settings)
			target.settings.Closed = false
		end
		if rampParams then
			if not (rampParams.start or rampParams.finish) then
				local ctxOf: any = contextsFor(recs)
				rampParams.start, rampParams.finish = findRampRoads(points, rampParams.lanes, recs, ctxOf)
				if not (rampParams.start or rampParams.finish) then
					error(explainRampMiss(points, rampParams.lanes, recs, ctxOf), 0)
				end
			end
			target.ramp = rampParams
		end
		local split = rebuild and rebuild.split
		target.also = if split then { split.right.id } else nil
		table.clear(Banking.leaning)
		local built: any, overlaps: number, converted: number = buildNetwork(target, recs, if split then split.tracks else tracks)
		if rebuild and rebuild.check then
			rebuild.check(built)
		end
		-- (the ground under them, see Ground: `digs`: something's to be done with it, as one of them asks for that, or one of them, or one that's
		-- gone, had it so. Their plates are taken now, while their pieces are plain parts; with nothing to do, only where there's terrain, to say so
		-- where it stands over them)
		local lost = Ground.gone(recs, tracks)
		local digs = #lost > 0 or Ground.asked(built, taken)
		local plates: any = if digs or Ground.there(built) then Ground.take(built) else nil
		-- (what's to be of MeshPart bricks and isn't laid so: see Materials.bricks)
		for _, b in built do
			Materials.bricks(b.model, b.rec.settings)
		end
		-- (Generated Mesh: those kinds of piece made into meshes, uploaded, now: the undo step after only swaps the roads in;
		-- see GeneratedMeshes)
		local meshed = GeneratedMeshes.convertBuilt(built, setStatus)
		-- (what's in the tunnels' way, cleared in the same undo step: the parts to cut cut now, see Tunnels.prepare)
		local jobs = {}
		for _, b in built do
			for _, job in b.stats.tunnelJobs or {} do
				table.insert(jobs, job)
			end
		end
		local clearing = if #jobs > 0 then Tunnels.prepare(jobs) else nil
		local cleared: any = nil
		-- (what the ground is to be, worked out now, as late as can be: nothing in the place changes yet)
		local ground: any = if digs then Ground.prepare(plates, built, taken, lost) else nil
		-- (Union Parts, or the kinds of piece set to Union: parts taken into unions, and the unions made; and the tram lines and
		-- stops laid again, and why any weren't)
		local unitedParts, unions = 0, 0
		local relaid, unlaid: string?, scripts: string? = 0, nil, nil
		local along: { any } = {}
		-- (Keep Road Points: whether its points were left as they are, changed since they were saved)
		local edited = false
		record(if rampParams
				then "Build Ramp"
				elseif track then BuildKinds.track(bridge, tunnel).record
				elseif ring then "Build Roundabout"
				elseif bridge then "Build Bridge"
				elseif tunnel then "Build Tunnel"
				else "Build Road", function()
			local folder = workspace:FindFirstChild(ROADS_FOLDER)
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = ROADS_FOLDER
				folder.Parent = workspace
			end
			-- (none that goes has been moved since it was read - it would go from where it is now - or deleted: it would be back)
			local goes: { [Instance]: boolean } = {}
			for _, one in { built, taken } do
				for _, b in one do
					local rec = b.rec or b
					local m = rec.model
					if m then
						goes[m] = true
					end
					local how = if not m or (rec == target and not there) then nil
						elseif not m.Parent then "deleted"
						elseif rec.pivot and m:GetPivot() ~= rec.pivot then "moved"
						else nil
					if how then
						error(string.format("'%s' was %s while this was being built, so nothing was changed: press it again.", m.Name, how), 0)
					end
				end
			end
			giveIds()
			-- (copies of roads and tracks keep the ids they have here, all together, and so do points copied with them: see
			-- RoadData.settle)
			local copies = RoadData.settle(recs, goes)
			for _, copy in RoadData.settle(tracks or RoadData.storedTracks(), goes) do
				table.insert(copies, copy)
			end
			for _, b in built do
				local was = b.rec.model and b.rec.model:GetAttribute(ID_ATTR)
				if was and was ~= b.rec.id then
					table.insert(copies, { was = was, rec = { id = b.rec.id, points = wasAt[b.rec.id] or b.rec.points } })
				end
			end
			SavedPoints.rekey(copies)
			-- (what lies along a road taken into this one, along this one from now on)
			local ids: { [string]: any } = {}
			for _, b in built do
				local old = b.rec.model
				local parent = if old and old.Parent then old.Parent
					elseif split and b.rec == split.right and split.right.place then split.right.place
					else folder
				if old then
					RoadData.rescue(old, parent)
					old.Parent = nil
					-- (back in its place by an undo, it's this one again)
					RoadData.mine(old, true)
				end
				b.model.Parent = parent
				RoadData.mine(b.model, true)
				ids[b.rec.id] = true
			end
			-- roads taken into the one built (see Connect.plan)
			for _, rec in taken do
				if rec.model then
					if rec.model.Parent then
						RoadData.rescue(rec.model, rec.model.Parent)
					end
					rec.model.Parent = nil
					RoadData.mine(rec.model, true)
				end
				ids[rec.id] = target.id
			end
			-- (the ground, before anything that stands on it is laid; and what was done to it, for the status)
			ground = if digs then Ground.apply(ground) else nil
			Street.settle(if ground then built else {})
			-- (tram lines and stops along any of them, laid again on them as they now are: see AddOns; and the lines whose poles or wires are in
			-- their way)
			for on in AddOnBuild.inWay(built, ids) do
				ids[on] = true
			end
			relaid, unlaid, along, scripts = AddOnBuild.follow(ids, split and split.follow)
			for _, b in built do
				-- (as each was built: every plain part, or those of some kinds of piece, see Materials.unionFilter)
				local keep = b.rec.settings and Materials.unionFilter(b.rec.settings, b.model)
				if keep then
					local p, u = Materials.unionModel(b.model, nil, if keep == true then nil else keep)
					unitedParts += p
					unions += u
				end
			end
			if clearing then
				cleared = Tunnels.apply(clearing)
			end
			if onBuilt then
				onBuilt(target.id)
			end
			-- (Keep Road Points: its points kept as numbered parts, those of roads it took in let go, see SavedPoints)
			-- (those of a road split in two, where it had them: each half's)
			local kept = workspace:FindFirstChild(SavedPoints.FOLDER)
			local halves = false
			for _, f in if split and kept then kept:GetChildren() else {} do
				halves = halves or f:GetAttribute("RoadPointsOf") == id
			end
			if (panel.KeepRoadPoints or halves) and not ring and built[1] then
				if not kept then
					kept = Instance.new("Folder")
					kept.Name = SavedPoints.FOLDER
					kept.Parent = workspace
				end
				for _, rec in taken do
					for _, f in kept:GetChildren() do
						if f:GetAttribute("RoadPointsOf") == rec.id and not SavedPoints.edited(f, rec.points) then
							f.Parent = nil
						end
					end
				end
				local models = { built[1].model }
				for _, b in if split then built else {} do
					if b.rec == split.right then
						table.insert(models, b.model)
					end
				end
				local _, _, left = SavedPoints.save(models, kept, {
					from = rebuild and rebuild.folder, read = points, at = wasAt,
				})
				edited = left > 0
			end
			if split and kept then
				SavedPoints.split(kept, id, split.right.id, split.follow.past)
			end
			-- (the points that stay in the place aren't seen in a game: see Marks)
			if kept or workspace:FindFirstChild(POINTS_FOLDER) then
				require(script.Parent.Marks).hider(kept ~= nil and panel.KeepRoadPoints == true)
			end
			layNodes()
		end)
		table.clear(Banking.leaning)
		local relaidMeshes = AddOnBuild.made({ record = batch, setStatus = setStatus }, along)
		local main = built[1]
		if not own or (lastBuild and lastBuild.id == target.id) then
			local carried: any = if own then lastBuild.carried else {}
			for _, k in if own or ring then {} else { "HeightOffset", "Closed" } do
				if not Connect.same(target.settings[k], panel[k]) then
					carried[k] = panel[k]
				end
			end
			lastBuild = {
				id = target.id, points = target.points, model = main.model, ramp = rampParams, settings = target.settings,
				carried = carried, roundabout = if ring then true else nil, track = if track then true else nil,
				driveways = target.driveways, street = target.street, turns = target.turns, links = target.links, part = target.part,
				cut = target.cut, traffic = target.traffic,
			}
		end
		Selection:Set({ main.model })
		if tabs.several then
			table.insert(tabs.several.ids, target.id)
			for _, b in built do
				tabs.several.models[b.rec.id] = b.model
			end
		end
		local st: any = main.stats
		local what = if st.describe
			then st.describe
			else string.format("%d road, %d marking", st.surface, st.marking)
				.. (if st.barrier > 0 then string.format(", %d barrier", st.barrier) else "")
				.. (if (st.shoulder or 0) > 0 then string.format(", %d emergency lane", st.shoulder) else "")
		-- (see Tidy)
		if (tonumber(st.tidied) or 0) > 0 then
			what ..= string.format("; %d hidden inside other parts left out", st.tidied)
		end
		local others = ""
		do
			local rails, clear = 0, 0
			for i = 2, #built do
				if built[i].madeWay then
					clear += 1
				elseif built[i].rec.track then
					rails += 1
				end
			end
			local roads = #built - 1 - rails - clear
			if roads > 0 then
				others = string.format(if track then " Updated %d road(s) it crosses." else " Updated %d connected road(s)/ramp(s).", roads)
			end
			if rails > 0 then
				others ..= string.format(" Updated %d railway track(s).", rails)
			end
			if clear > 0 then
				others ..= string.format(" Built %d other road(s) or track(s) again: their piers, masts, signals and wires keep clear of it.", clear)
			end
			local blocked = 0
			for _, b in built do
				blocked += tonumber(b.stats.blocked) or 0
			end
			if blocked > 0 then
				others ..= string.format(" %d bridge tower(s) or arch end(s) here stand on a road or track under them, with no clear place near by: "
					.. "change Main Span (Bridges page), or move the road under them.", blocked)
			end
			if (tonumber(st.switches) or 0) > 0 then
				others ..= if st.switches > 1
					then " It branches off other track at both ends, by switches, built as the track it leaves is."
					else " It branches off another track by a switch, built as that track is."
			end
			-- (where tracks cross roads on the level: see Crossings)
			local crossed = tonumber(st.crossings) or 0
			if crossed > 0 then
				others ..= string.format(" %d level crossing%s.", crossed, if crossed == 1 then "" else "s")
				if main.steep then
					others ..= " The road is steep up to one of them: there's little room before what's next to it."
				end
			end
			if main.missed then
				others ..= " No level crossing where they meet elsewhere: " .. main.missed .. "."
			end
			for _, b in built do
				if b.stats.noScript then
					others ..= " " .. b.stats.noScript .. "."
					break
				end
			end
		end
		local joined = ""
		local took = #taken - #stacked
		if target.id ~= id then
			joined = " It carries on the road it starts (or ends) on: one road now" .. (if took > 0
				then string.format(", taking in %d more at its other end.", took)
				else ".")
		elseif took > 0 then
			joined = string.format(" It took in %d road(s) it runs into: one road now.", took)
		end
		if instead then
			local noun = if track then "railway" elseif rampParams then "ramp" else "road"
			joined = (if #stacked > (if target.id ~= id then 1 else 0)
				then string.format(" It took the place of the %ss stacked there, built through the same points before.", noun)
				else string.format(" It took the place of the %s built there before, through the same points.", noun)) .. joined
		end
		if track and target.links then
			for _, link in target.links do
				if link.at ~= "side" then
					joined ..= " It goes on from another track's end."
					break
				end
			end
		elseif target.links and next(target.links) then
			local half = false
			for _, link in target.links do
				half = half or (type(link) == "table" and link.half ~= nil)
			end
			joined ..= if half
				then " It carries on the lanes of half of the two-way road it starts or ends on, the way they run there"
					.. (if target.turned then " (turned round to)" else "")
					.. (if narrowed then string.format(", narrowed to %.4g studs (that half's width)", target.settings.Width) else "")
					.. ": its lines bend over to meet that road's, whose center line parts in two."
				else " Joined end to end with the road(s) it starts or ends on (they look different, so they stay apart)."
		end
		if rampParams then
			local wrong = if rebuild then nil else RampChecks.against(points, rampParams, contextsFor(recs))
			joined ..= if wrong then " " .. wrong else ""
			joined ..= " A ramp looks as the road it joins does (its lines, sidewalks, barriers and banking), not as the panel has them: "
				.. "change that road to change it."
		end
		-- (driveways left out, or made narrower, and what's placed along it left out: see Driveways, Street)
		joined ..= Driveways.explain(built, target.id) .. Street.explain(built, target.id)
		if nodes.why then
			joined ..= " The traffic nodes stay as they were: " .. nodes.why
			nodes.why = nil
		end
		-- (Banked Curves on, and none of its curves banked: see Banking)
		if target.settings.BankedCurves == true and not ring and not rampParams and st.banked == false
			and Banking.turns(target.points)
		then
			joined ..= if (target.settings.MarkingStyle or DEFAULTS.MarkingStyle) == "Texture" or target.settings.RoadMesh == true
				then " Its curves lie level: they bank only with part markings and no custom road mesh."
				else " None of its curves is banked: they're too gentle to need it, too sharp (over the Miter Limit, or too tight "
					.. "for the road's width), or too near its ends, an intersection, a ramp or a tunnel to ease into a bank (see "
					.. "Transition Length)."
		end
		-- (intersections too close together: a stretch between them left out, see buildJoined)
		local crowded = 0
		for _, b in built do
			crowded += tonumber(b.stats.crowded) or 0
		end
		if crowded > 0 then
			joined ..= " Some intersections here are too close together to lay out cleanly, so a short piece of road "
				.. "between them was left out: move the roads so they cross one another inside the widest road there (one "
				.. "intersection), or further apart."
		end
		-- (a road ending inside the intersection it makes: built on past its end, see junctionApproaches' stubEnd)
		local lengthened = 0
		for _, b in built do
			lengthened += tonumber(b.stats.lengthened) or 0
		end
		if lengthened > 0 then
			joined ..= " A road's end lies so close to the road it meets that its corner there would fold back into that "
				.. "road, so it's built a little longer, to clear it: move its end further out for it to end where you put it."
		end
		-- (roads meeting with no intersection laid out there, Auto Intersections on for both: said first, see roadJoins)
		local unjoined = NoJoins.tell(built)
		if (overlaps or 0) > 0 then
			joined ..= string.format(" It crosses (or ends on) %d road(s) with no intersection there, so they overlap and show "
				.. "through one another: turn Auto Intersections (Junctions > Intersections) on for both (a Generated road needs part "
				.. "markings), or move them apart.", overlaps)
		end
		-- (right on top of another road for a good way: that one shows through it)
		if not track and not rampParams and not ring and afresh and not instead and unjoined == "" then
			-- (it's built by now: whatever's the matter with one of those by it - one whose model of yours is gone, say)
			local ok, on = pcall(Connect.over, target, recs, contextsFor(recs, true))
			if ok and on >= 24 then
				joined ..= string.format(" About %d studs of it lie right on top of another road, so both show there: delete the one "
					.. "you don't want.", math.round(on / 5) * 5)
			end
		end
		if (converted or 0) > 0 then
			local side = if target.settings.DriveOn == "Left" then "left" else "right"
			joined ..= string.format(" %d road(s) it meets, built for traffic on the %s, now drive on the %s too (Drive On, "
				.. "Road > Size And Surface): roads that meet keep to one side.", converted, if side == "left" then "right" else "left",
				side)
		end
		if unions > 0 then
			joined ..= string.format(" Unions: %d parts merged into %d union(s).", unitedParts, unions)
		end
		if cleared then
			local bits = {}
			if cleared.cells > 0 then
				table.insert(bits, "carved the terrain out of the way")
			end
			if cleared.cut > 0 then
				table.insert(bits, string.format("cut the tunnel's shape out of %d part(s)", cleared.cut))
			end
			if cleared.removed > 0 then
				table.insert(bits, string.format("removed %d part(s)", cleared.removed))
			end
			if #bits > 0 then
				joined ..= " Tunnels: " .. table.concat(bits, ", ") .. " (Undo puts it all back)."
			end
			if (cleared.uncut or 0) > 0 then
				joined ..= string.format(" %d of the parts removed couldn't be cut (solid modeling failed on them, as on "
					.. "some MeshParts), and stood in a tunnel's way.", cleared.uncut)
			end
			if cleared.failed > 0 then
				joined ..= string.format(" %d part(s) reaching into a tunnel's lining couldn't be cut (solid modeling failed "
					.. "on them): they're left as they were.", cleared.failed)
			end
		end
		if ground then
			joined ..= Ground.describe(ground)
		end
		if plates and not Config.GROUND.asked(target.settings) and Features.on("Terrain") then
			local through, grass = Ground.comesThrough(plates)
			if through or (grass and not toldOfGrass) then
				joined ..= string.format(" %s up through it. To keep it off, set Ground Under Roads (Land > Terrain) to Keep It Off The Road, and build it again.",
					if through then "The ground comes" else "Grass may come")
			end
			toldOfGrass = toldOfGrass or grass == true
		end
		if relaid > 0 then
			joined ..= string.format(" Laid %d tram line(s), traffic lights, sign(s) or stop(s) along them again.", relaid)
		end
		if unlaid then
			joined ..= " A tram line, a stop, traffic lights or a sign there stayed as it was: " .. unlaid .. "."
		end
		if scripts then
			joined ..= " " .. scripts
		end
		local MODELS = { Road = "road mesh", Marking = "line mesh", Model = "template", Barrier = "barrier", Bridge = "bridge", Tunnel = "tunnel" }
		local function standing(kind: string, set: any): string
			local id = if kind == "Road" then set.RoadMeshId elseif kind == "Marking" then set.MarkingMeshId else nil
			return if getTemplate(kind) then "the one in use now"
				elseif type(id) == "string" and string.match(id, "%S") then "the mesh whose ID it has"
				else "the built-in one"
		end
		for _, kind in goneModels do
			joined ..= string.format(" The %s of yours it was built from isn't in the place any more, so it's built from %s.",
				MODELS[kind] or "model", standing(kind, target.settings))
		end
		local without: { [string]: number } = {}
		for _, b in built do
			for _, kind in if b.rec ~= target and not b.rec.track then Templates.missing(b.rec.settings) else {} do
				local what = string.format("a %s of yours that isn't in the place any more: %s", MODELS[kind] or "model",
					standing(kind, b.rec.settings))
				without[what] = (without[what] or 0) + 1
			end
		end
		for what, n in without do
			joined ..= string.format(" %d road(s) it meets had %s stands in for it there.", n, what)
		end
		if edited then
			joined ..= " Its kept points have been changed since they were saved, so they stay as they are: build from them to use them, "
				.. "or press Save Road Points to save them as the road is now."
		end
		if meshed then
			joined ..= GeneratedMeshes.describe(meshed)
		end
		if relaidMeshes ~= "" then
			joined ..= " What's laid along it:" .. relaidMeshes
		end
		setStatus(unjoined .. string.format("Built %s%d parts: %s.%s%s", if rampParams
				then "ramp, "
				elseif track then BuildKinds.track(target.settings.BridgeWhole, target.settings.TunnelWhole).noun .. ", "
				elseif ring then "roundabout, "
				elseif bridge then "bridge, "
				elseif tunnel then "tunnel, "
				else "",
			st.total, what, others, joined))
		askTurns(built)
		return main.model
	end
	-- (a railway track again, as it is: for a station by it, see AddOnBuild)
	function tabs.trackAgain(rec: any)
		build(rec.points, {
			id = rec.id, model = rec.model, pivot = rec.pivot, settings = rec.settings, crossings = rec.crossings,
		}, nil, nil, nil, nil, nil, nil, nil, true)
	end

	-- Way in c (see turnConflicts) as chosen: its road built again with its turn lanes there kept so (fit: "lanes", the slip
	-- lane giving way; "slip", the turn lanes), once whatever is running is done.
	local function decideTurns(c: any, choice: string)
		local k = c.road .. "\0" .. c.key
		if busy and coroutine.status(busy) ~= "dead" then
			decided[k] = choice
			task.delay(0.25, decideTurns, c, choice)
			return
		end
		decided[k] = nil
		run(function()
			local rec = storedRoads()[c.road]
			local raw = rec and rec.turns and rec.turns[c.key]
			if type(raw) ~= "table" then
				error("That road (or its turn lanes there) has changed since: Pick Approach and Apply its turn lanes again.", 0)
			end
			local turns = table.clone(rec.turns)
			local entry = table.clone(raw)
			entry.fit = choice
			turns[c.key] = entry
			build(rec.points, { id = rec.id, model = rec.model, pivot = rec.pivot, settings = rec.settings, turns = turns })
			setStatus((if choice == "lanes"
					then "A plain corner there (the slip lane gave way) and the turn lanes added, as chosen. "
					else "The slip lane kept there, its own lanes turning (none added), as chosen. ")
				.. statusLabel.Text)
		end)
	end
	function askTurns(built: { any })
		local found = turnConflicts(built)
		-- (one shown or waiting about a way in on a road just built that's no longer so: asked about no more)
		local rebuilt, still = {}, {}
		for _, b in built do
			if b.joins then
				rebuilt[b.rec.id] = true
			end
		end
		for _, c in found do
			still[c.road .. "\0" .. c.key] = true
		end
		turnPrompt.drop(function(c: any): boolean
			return rebuilt[c.road] == true and not still[c.road .. "\0" .. c.key]
		end)
		if #found == 0 then
			return
		end
		local recs = storedRoads()
		for _, c in found do
			if decided[c.road .. "\0" .. c.key] then
				continue
			end
			local rec = recs[c.road]
			local raw = rec and rec.turns and rec.turns[c.key]
			local at, way = type(raw) == "table" and raw.at, type(raw) == "table" and raw.way
			c.model = rec and rec.model
			c.left = rec ~= nil and rec.settings.DriveOn == "Left"
			c.at = if type(at) == "table" and type(at[1]) == "number" then Vector3.new(at[1], at[2] or 0, at[3] or 0) else nil
			c.way = if type(way) == "table" and type(way[1]) == "number" then Vector3.new(way[1], 0, way[2] or 0) else nil
			turnPrompt.ask(c, function(choice: string?)
				if choice then
					decideTurns(c, choice)
				end
			end)
		end
	end

	-- (set: the panel's settings as they were, where given)
	local function currentRampParams(set: any?): any
		local now = set or S
		return { lanes = now.RampLanes, taper = now.TaperLength, laneLength = now.RampLaneLength }
	end

	-- Rebuilds the selected ramps (or the ramps the selected parts belong to) with the panel's Taper Length and Merge /
	-- Exit Lane Length, everything else as they were built: their lanes beside the highway lengthen or shorten.
	local function applyRampLengths()
		run(function()
			-- (as they are now: the panel can be changed in a frame a build gives Studio)
			local taper, laneLength = S.TaperLength, S.RampLaneLength
			local ramps = {}
			for _, rec in RoadData.selected(Selection:Get()) do
				if rec.ramp then
					table.insert(ramps, rec)
				end
			end
			if #ramps == 0 then
				error("Select a built ramp (or any part of one) first.", 0)
			end
			batch("Apply Lengths To Selected Ramps", function()
				for _, was in ramps do
					local rec = still(was)
					local params, set = table.clone(rec.ramp), table.clone(rec.settings)
					params.taper, params.laneLength = taper, laneLength
					set.TaperLength, set.RampLaneLength = taper, laneLength
					build(rec.points, { id = rec.id, model = rec.model, pivot = rec.pivot, settings = set }, params)
				end
			end, nil, true)
			setStatus(string.format("Rebuilt %d ramp(s) with Taper Length %g and Merge / Exit Lane Length %g (per lane).", #ramps, taper,
				laneLength))
		end)
	end

	local function positions(parts: { any }): { any }
		local pts: { any } = {}
		for i, p in parts do
			pts[i] = p.Position
		end
		return pts
	end

	-- storedRoadsAndContexts() = the stored roads and a context lookup for them; linePointsUp() lines the placed points up
	-- (see pointUpdates), inside a recording; updatePoints() does that as its own undo step after a setting their look
	-- depends on changed, if they need it.
	local storedRoadsAndContexts: any, linePointsUp: any, updatePoints: any
	do
		-- the width the placed points' bars show for a road: as wide as the panel would build it (a railway track: its bed)
		local function roadWidthNow(): number
			if BuildKinds.of(tabs.kind).track then
				return 2 * Rails.layout().half
			elseif BuildKinds.of(tabs.kind).tram then
				return 2 * S.TramGauge
			end
			if S.Style == "Generated" then
				return S.Width
			end
			local ok: boolean, tpl: any = pcall(function()
				return analyzeRoad(currentTemplate())
			end)
			return if ok and tpl and tpl.halfWidth > 0 then 2 * tpl.halfWidth else S.Width
		end

		-- a ramp's width before it's known which highway it joins: as if it joined one built with the panel's settings
		local function rampWidthGuess(): number
			local layout: any = laneLayout()
			return S.RampLanes * layout.laneW
				+ 2 * (S.Width / 2 - edgeLineAt(layout, 1) - Plan2.bikeRoom(settingsSnapshot(), nil, 1, layout, true))
		end

		function storedRoadsAndContexts(): (any, any)
			local recs = storedRoads()
			Connect.resolve(recs)
			return recs, contextsFor(recs)
		end

		local function changesNeeded(): { any }
			local folder: any = workspace:FindFirstChild(POINTS_FOLDER)
			if not folder then
				return {}
			end
			local changes: { any } = pointUpdates(folder, storedRoadsAndContexts, roadWidthNow(), rampWidthGuess(), BuildKinds.of(tabs.kind))
			return changes
		end

		function linePointsUp()
			for _, change in changesNeeded() do
				change()
			end
		end

		function updatePoints()
			-- (in a running game they stay as they are: hidden, see Marks)
			if not workspace:FindFirstChild(POINTS_FOLDER) or require(script.Parent.Marks).playing() then
				return
			end
			local function line()
				tabs.late = nil
				if #changesNeeded() > 0 then
					record("Update Road Points", linePointsUp)
				end
			end
			if busy == coroutine.running() then
				-- (part of what's running: settings put on the panel all at once)
				line()
			else
				-- (or once that's done)
				tabs.late = if busy and coroutine.status(busy) ~= "dead" then updatePoints else nil
				run(line, true)
			end
		end
		table.insert(Config.onSave, updatePoints)
	end

	-- Adds a numbered point part to the placed points (attrs = attributes to give it), lying across the camera's view
	-- until a road through it says otherwise. Call inside a recording; returns its number.
	local function addPoint(pos: any, attrs: any?): number
		local folder = workspace:FindFirstChild(POINTS_FOLDER)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = POINTS_FOLDER
			folder.Parent = workspace
		end
		local index = 0
		for _, c in folder:GetChildren() do
			index = math.max(index, c:GetAttribute("RoadPointIndex") or 0)
		end
		index += 1

		local p = Instance.new("Part")
		p.Name = "Point" .. index
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * 2
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(255, 140, 0)
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CastShadow = false
		local camera = workspace.CurrentCamera
		local view = if camera then camera.CFrame.LookVector else Vector3.zAxis
		local flat = Vector3.new(view.X, 0, view.Z)
		p.CFrame = if flat.Magnitude > 1e-3 then CFrame.lookAt(pos, pos + flat.Unit) else CFrame.new(pos)
		p:SetAttribute("RoadPointIndex", index)
		for name, value in attrs or {} do
			p:SetAttribute(name, value)
		end
		SavedPoints.label(p, index)

		p.Parent = folder
		require(script.Parent.Marks).hider(false)
		return index
	end

	local mouse = plugin:GetMouse()
	-- "road" or "ramp" while clicking in the viewport places points ("roundabout": builds one where clicked)
	local placing: string? = nil
	-- what the panel's build and place buttons make: one of BuildKinds'
	local buildKind = "Road"
	-- shows the panel's tabs and sections for the road style and what's to be built, once laid out
	local updateStyle: any
	local placeButton: any
	-- (what a click in the viewport does in a mode a tab has of its own: { click(hit), moved(hit) (optional: the mouse moved over
	-- hit), ended() }, see DrivewayTab; and, noted here, the tab it's on: put away with that, see Features)
	tabs.modes = setmetatable({}, {
		__newindex = function(list: any, mode: string, how: any)
			how.tab = tabs.at.Name
			rawset(list, mode, how)
		end,
	})

	local function setPlacing(mode: string?)
		local was = placing and tabs.modes[placing]
		placing = mode
		if was then
			was.ended()
		end
		local now = BuildKinds.of(buildKind)
		placeButton.Text = if mode and not tabs.modes[mode] then now.stop or "Stop Placing Points" else now.place
		if mode then
			if not plugin:IsActivated() then
				plugin:Activate(true)
			end
			mouse.Icon = "rbxasset://SystemCursors/Cross"
		else
			mouse.Icon = ""
			if plugin:IsActivated() then
				plugin:Deactivate()
			end
		end
	end

	function tabs.stopPlacing()
		if placing then
			setPlacing(nil)
		end
	end
	plugin.Deactivation:Connect(tabs.stopPlacing)

	-- (what shows only while roads are Generated: sections, and rows)
	local generatedSections = {}
	-- A button opening a preview window (see SamplePreview), unless the preview windows are off: kept open as a dropdown
	-- that opened it closes (pin). (tabs.previews: the tabs each is opened from, closed once those are turned off)
	tabs.previews = { [BridgePreview] = { "Bridges" }, [TunnelPreview] = { "Tunnels" } }
	local function previewButton(name, preview)
		tabs.previews[preview] = tabs.previews[preview] or {}
		table.insert(tabs.previews[preview], tabs.at.Name)
		button("Show " .. name, function()
			if not Config.Previews.on then
				setStatus("Preview windows are off: turn them on (More > Preview Windows) to see the " .. name .. ".")
				return
			end
			preview.show(nil, nil, true)
			preview.pin()
		end)
	end

	-- (a tab's settings onto each selected road's, see RoadData.rebuildSelected: keys, then what the status says; why a Model
	-- Template road can't take them (nil: it can); tracks: railway tracks too)
	local function applyKeys(keys: { string }, done: string, why: string?, tracks: boolean?)
		local shaping: any = nil
		for of, list in RoadData.SHAPING do
			for _, k in list do
				if table.find(keys, k) then
					shaping = shaping or {}
					shaping[of] = true
				end
			end
		end
		RoadData.rebuildSelected({
			run = run, build = build, setStatus = setStatus, record = batch,
			status = function(): string
				return statusLabel.Text
			end,
		}, function(set: any)
			RoadData.give(set, keys)
		end, done, why, if tracks then "Both" else nil, nil, shaping)
	end
	-- "Apply <what> Settings To Selected Roads" (long: without "Settings", for it to fit), in a section of its own on the tab being laid out: `keys`,
	-- or every setting with a field on it but those `apart` ({ said = what they are, each true }: kept some other way than with a road). generated:
	-- only Generated roads have them (and see it); tracks: railway tracks have them too.
	local function applyTab(what: string, said: string, keys: { string }?, generated: boolean?, apart: any?, tracks: boolean?, long: boolean?)
		local name = tabs.at.Name
		local at = section("Built Roads")
		if generated then
			table.insert(generatedSections, at)
		end
		button("Apply " .. what .. (if long then "" else " Settings") .. " To Selected Roads", function()
			local list = keys or {}
			for _, k in if keys then {} else tabs.fields[name] do
				-- (nor a switch put off with another tab, its field hidden: see Features)
				if not (apart and apart[k]) and not Features.held(k) then
					table.insert(list, k)
				end
			end
			applyKeys(list, "Rebuilt %d road(s)" .. (if tracks then " or track(s)" else "") .. " with the panel's " .. said .. " settings.",
				if generated then "only Generated roads have " .. said .. " settings." else nil, tracks)
		end)
		note(
			"Gives roads you've built the settings " .. (if long then "under Path and Fine Tuning" elseif keys then "above" else "on this page")
				.. (if apart then " (but " .. apart.said .. ")" else "") .. (if tracks then ", railway tracks too" else "")
				.. ": select them (any part of each; not ramps or roundabouts) and "
				.. "press it. Everything else stays as each was built; the roads joining them are rebuilt with them. To give what's "
				.. "selected all of the panel's settings at once: Rebuild Selected Roads (current settings), Build page.",
			"Gives the roads you've selected these settings, rebuilding them."
		)
	end

	-- What the pages in modules of their own are laid out with (RoadPages, JunctionPages, MorePages): all of it by the names it has here.
	local pages: any = {
		tabs = tabs, add = add, newLabel = newLabel, section = section, header = header, note = note, row = row, control = control,
		refreshField = refreshField, pickers = pickers, numberField = numberField, textField = textField, toggleField = toggleField,
		choiceField = choiceField, materialField = materialField, colorField = colorField, button = button, statusLabel = statusLabel,
		setStatus = setStatus, run = run, batch = batch, contextsFor = contextsFor, build = build, applyRampLengths = applyRampLengths,
		updatePoints = updatePoints, setPlacing = setPlacing, generatedSections = generatedSections, previewButton = previewButton,
		applyKeys = applyKeys, applyTab = applyTab,
		-- (set further down)
		updateStyle = function()
			updateStyle()
		end,
		-- what a click in the viewport does just now
		placing = function(): string?
			return placing
		end,
		-- (put after all that's been laid out so far)
		last = function(inst: any)
			order += 1
			inst.LayoutOrder = order
		end,
	}

	-- placing points by clicking, and the Build tab: what to build, how, and the buttons for it
	do
		-- Ramp params for the placed points, with the roads its ends join as they were placed (an end beside a road
		-- joins it, any other end doesn't) when every point was placed for the ramp and one of its ends joins a road;
		-- otherwise those are left for the build to find from the points.
		local function placedRampParams(parts: { any }, recs: any, ctxOf: any): any
			local params = currentRampParams()
			local n = #parts
			local placedForRamp, joinsAny = n > 0, false
			for _, p in parts do
				placedForRamp = placedForRamp and p:GetAttribute("RoadPointRamp") == true
			end
			local function joins(p: any): string?
				if not p:GetAttribute("RoadPointJoins") then
					return nil
				end
				local snap = rampSnap(p.CFrame.Position, params.lanes, recs, ctxOf, true)
				joinsAny = joinsAny or snap ~= nil
				return if snap then snap.id else nil
			end
			if placedForRamp then
				local start, finish = joins(parts[1]), if n > 1 then joins(parts[n]) else nil
				if joinsAny then
					params.start, params.finish = start, finish
				end
			end
			return params
		end

		local RAMP_START = "Click the highway near its edge where the ramp should leave it (an exit): the point snaps beside "
			.. "the edge. For an entrance, click where the ramp starts instead. Then click along the ramp in driving order."

		-- Starts placing points for a road or a ramp ("road" / "ramp"). Points left over from a road already built from them,
		-- or (for a ramp) from a road rather than a ramp, are cleared first (Ctrl+Z brings them back).
		local function startPlacing(mode: string)
			run(function()
				local folder = workspace:FindFirstChild(POINTS_FOLDER)
				local parts = if folder then sortedParts(folder) else {}
				local rampPoints = 0
				for _, p in parts do
					if p:GetAttribute("RoadPointRamp") then
						rampPoints += 1
					end
				end
				local stale = folder ~= nil
					and #parts > 0
					and (folder:GetAttribute("RoadPointsBuilt") == true or (mode == "ramp" and rampPoints == 0))
				if stale then
					record("Clear Road Points", function()
						folder.Parent = nil
					end)
				end
				setPlacing(mode)
				-- (what's there already, of a road that has been undone since, say, or placed for something else)
				local kept = if stale then 0 else #parts
				local start = if stale then "Cleared the old points (Ctrl+Z brings them back). "
					elseif kept > 0 then string.format("%s placed already: new ones go on from there. To start anew, press Clear Placed Points. ",
						if kept == 1 then "1 point is" else kept .. " points are")
					else ""
				if mode == "ramp" then
					setStatus(start .. (if kept > 0 then "Click on along the ramp in driving order." else RAMP_START))
				else
					setStatus(start
						.. (if mode == "track"
							then "Click in the viewport to place the track's points in order, straight on over any road it crosses."
							elseif mode == "tram" then "Click along the streets the line should follow, in order."
							else "Click in the viewport to place the road's points in order."))
				end
			end)
		end

		-- a stored road's centerline (see Connect.linkPath), kept until the road changes or moves
		local pathCache = setmetatable({}, { __mode = "k" })
		local function cachedPath(rec: any): any
			local model = rec.model
			if not model then
				return Connect.linkPath(rec)
			end
			local key = tostring(model:GetAttribute(DATA_ATTR)) .. tostring(model:GetPivot()) .. Connect.key(rec)
			local kept = pathCache[model]
			if kept and kept.key == key then
				return kept.pd or nil
			end
			local pd = Connect.linkPath(rec)
			pathCache[model] = { key = key, pd = pd or false }
			return pd
		end

		-- The road model (built by this plugin) an instance belongs to, if any.
		local function roadModelOf(inst: any): any
			while inst and inst ~= workspace do
				if inst:IsA("Model") and inst:GetAttribute(ID_ATTR) then
					return inst
				end
				inst = inst.Parent
			end
			return nil
		end

		-- Where the viewport was clicked: on a built road or railway track, at the height its own points lie at there (its
		-- surface is over them, and higher where it has risen to a level crossing); and that one's record, if any.
		local function onPoints(hit: any): (any, any)
			local model = roadModelOf(hit.Instance)
			local rec = model and readRoad(model)
			local at, near = hit.Position, math.huge
			for i = 2, (if rec then #rec.points else 0) do
				local a, b = rec.points[i - 1], rec.points[i]
				local v = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
				local f = math.clamp(Vector3.new(at.X - a.X, 0, at.Z - a.Z):Dot(v) / math.max(v:Dot(v), 1e-6), 0, 1)
				local q = a:Lerp(b, f)
				local d = Vector3.new(q.X - at.X, 0, q.Z - at.Z).Magnitude
				if d < near then
					near, at = d, Vector3.new(at.X, q.Y, at.Z)
				end
			end
			return at, rec
		end

		-- Places a road point where the viewport was clicked: onto a built road's free end when clicked on or just past it
		-- (the new road carries on from it there), onto its centerline when clicked on its side (they meet at a junction),
		-- else where clicked.
		local function placeRoadPoint(hit: any)
			-- (on a railway track: at the height of its own points, the road rising to its rails by itself, see Crossings)
			local spot, on = onPoints(hit)
			local clicked = if on and on.track then spot else hit.Position
			local recs = storedRoads()
			-- (laid out as built: joined roads meet where resolveLinks puts them)
			Connect.resolve(recs)
			-- (a one-way road: onto half of a two-way road's end; only onto an end it can carry on, see Connect.joinable)
			local snap: any = Connect.snap(clicked, recs, cachedPath, S.Style == "Generated" and not S.TwoWay,
				TemplateRoad.named(settingsSnapshot()))
			local index
			record("Add Road Point", function()
				index = addPoint(
					if snap then snap.point else clicked,
					if snap and snap.at
						then { RoadPointLinkId = snap.id, RoadPointLinkEnd = snap.at, RoadPointLinkHalf = snap.half }
						else nil
				)
				linePointsUp()
			end)
			-- (one like any other: what comes next)
			setStatus(PanelParts.snapNote(snap, index, recs) .. (if snap then "" elseif index < 2 then " Click where it goes from there."
				else string.format(" Keep clicking, or press %s.", tostring(BuildKinds.of(buildKind).placed))))
		end

		-- Places a railway track's point where the viewport was clicked: on a track's end by there (the new track goes on from
		-- it), or the middle of the track clicked on (it branches off that one there: see Switches); on a road, at the height of
		-- that road's own points (it rises to the rails where they cross, see Crossings); else where clicked.
		local function placeTrackPoint(hit: any)
			local at, rec = onPoints(hit)
			local on = Switches.snap(hit.Position, RoadData.storedTracks(), 8, rec ~= nil and rec.track == true)
			at = if on then on.p else at
			local index
			record("Add Track Point", function()
				index = addPoint(at)
				linePointsUp()
			end)
			local what = ""
			if on and on.at == "side" then
				what = if S.TrackSwitches == false
					then " on a track"
					elseif index < 2 then " on a track: the new one branches off it here, by a switch, along the way you click next"
					else " on a track: the new one joins it here, by a switch, if this is its last point"
			elseif on then
				local of = if on.tram then " on the end of a tram line: the track " else " on the end of a track: the new one "
				what = of .. (if index < 2 then "goes on from it" else "runs into it")
			elseif rec and not rec.track then
				what = " on a road: the track crosses it there"
			end
			setStatus(string.format("Point %d placed%s. %s", index, what,
				if index < 2 then "Keep clicking along the track." else "Keep clicking, or press Build Railway From Placed Points."))
		end

		-- Places a tram line's point on the road clicked on, and says how the line runs so far.
		local function placeTramPoint(hit: any)
			local R = TramRoutes.now(storedRoads())
			if #R.locate(hit.Position) == 0 then
				setStatus("That isn't on a road: a tram line runs along built roads. Click on one (not a ramp).")
				return
			end
			local index
			record("Add Tram Point", function()
				index = addPoint(hit.Position)
				linePointsUp()
			end)
			local said = "Keep clicking along the streets."
			if index >= 2 then
				local legs, why = R.route(positions(sortedParts(workspace:FindFirstChild(POINTS_FOLDER))))
				local length = 0
				for _, l in legs or {} do
					length += math.abs(l.s1 - l.s0)
				end
				said = if legs
					then string.format("The line runs %d studs along %d road(s) so far. Keep clicking, or press Build Tram Line From Placed Points.",
						math.round(length), #legs)
					else "It can't run there: " .. tostring(why) .. ". Ctrl+Z takes the point back."
			end
			setStatus(string.format("Point %d placed. %s", index, said))
		end

		-- Places a ramp point where the viewport was clicked: beside the edge of a highway clicked on or next to (its
		-- junction there), else where clicked. Says what the ramp does so far, or what still stands in its way.
		local function placeRampPoint(hit: any)
			local recs: any, ctxOf: any = storedRoadsAndContexts()
			local folder = workspace:FindFirstChild(POINTS_FOLDER)
			local before: { any } = if folder then sortedParts(folder) else {}
			local lanes: number = S.RampLanes
			local snap: any = rampSnap(hit.Position, lanes, recs, ctxOf)
			local note = ""
			if snap and #before > 0 and before[1]:GetAttribute("RoadPointJoins") then
				-- still running beside the highway it leaves: part of the ramp, not where it joins a highway again
				local first: any = rampSnap(before[1].CFrame.Position, lanes, recs, ctxOf, true)
				if first and first.id == snap.id and first.side == snap.side then
					local gap: number = math.abs(first.s - snap.s)
					if snap.loop then
						gap = math.min(gap, snap.loop - gap)
					end
					if gap < 2 * lanes * (S.TaperLength + S.RampLaneLength) then
						snap = nil
						note = "That's still beside the highway the ramp leaves, so it's an ordinary point of the ramp. "
					end
				end
			end
			if not snap and note == "" then
				local model = roadModelOf(hit.Instance)
				local rec
				for _, r in recs do
					if model and r.model == model then
						rec = r
					end
				end
				if rec and rec.ramp then
					note = "That's a ramp, and ramps join highways, so it's an ordinary point. "
				elseif rec and not ctxOf(rec.id) then
					note = "That road can't take ramps (only Road Style: Generated with Markings As: Parts can), so it's an "
						.. "ordinary point. "
				elseif rec then
					note = "That's too far in from the highway's edge to join it, so it's an ordinary point (click its outer "
						.. "lane or just beside it to join it). "
				end
			end
			local index
			-- (on a roundabout, or by its edge: the ramp comes into it there, see Plan2.ringLeg)
			local ringEnd = not snap and #before > 0 and (Plan2.nearRing(hit.Position, recs, ctxOf)) ~= nil
			record("Add Ramp Point", function()
				index = addPoint(if snap then snap.point else hit.Position, {
					RoadPointRamp = true,
					RoadPointJoins = if snap then true else nil,
				})
				linePointsUp()
			end)
			local msg
			local over = index > 1 and (snap ~= nil or ringEnd)
			if snap and index == 1 then
				msg = "Point 1 is beside the highway's edge: the ramp leaves it here, its lanes opening along the highway "
					.. "before this point. Now click further along that edge, then away from the highway, in driving order."
			elseif snap then
				msg = string.format("Point %d is beside the highway's edge: the ramp joins it here.", index)
			elseif ringEnd then
				msg = string.format("Point %d is on a roundabout: the ramp ends there, coming into it as an entry of its own "
					.. "(its last stretch straight, level with the ring).", index)
			elseif index == 1 then
				msg = note .. "Point 1 isn't beside a highway, so the ramp is an entrance: click along it in driving order and "
					.. "finish on the highway, near its edge, where it joins. (For an exit, Ctrl+Z and click the highway first.)"
			else
				msg = note .. string.format("Point %d placed.", index)
			end
			-- once an end is beside a highway, say whether the ramp will build
			local parts = sortedParts(workspace:FindFirstChild(POINTS_FOLDER))
			local joined = false
			for _, p in parts do
				if p:GetAttribute("RoadPointJoins") then
					joined = true
				end
			end
			if joined and #parts >= 2 then
				local ok, what = checkRamp(positions(parts), placedRampParams(parts, recs, ctxOf), recs, ctxOf)
				-- (its end clicked, but it can't be built so: that's still to be put right)
				over = over and ok
				msg ..= if ok
					then " Ready: " .. what .. " Press Build Ramp From Placed Points" .. (if over then "." else ", or keep clicking.")
					else " Not ready yet: " .. what
			end
			if over then
				setPlacing(nil)
			end
			setStatus(msg)
		end

		-- Builds a roundabout centered at center (on the ground under it) with the panel's settings, made as big as the
		-- roads that would come in to it there need (see Ring.fit), or (rebuild: { id, model }) rebuilds that one so; the
		-- status says when that's bigger than its settings alone make it. One placed on the island of another takes its place.
		-- (panel: its settings, where they were taken before)
		local function buildRing(center: any, rebuild: any?, panel: any?)
			local recs = storedRoads()
			Connect.resolve(recs)
			local instead: any = nil
			local gap, lowest, highest = math.clamp((panel or S).LevelGap, 0.5, 4), math.huge, -math.huge
			for _, rec in (if rebuild then {} else recs) do
				if rec.roundabout then
					local at = Ring.shape(rec)
					-- (from its surface to this one's)
					local up = (panel or S).HeightOffset - (tonumber(rec.settings.HeightOffset) or DEFAULTS.HeightOffset)
					local d = center - at.center + Vector3.new(0, up, 0)
					if math.abs(d.Y) < gap and Vector3.new(d.X, 0, d.Z).Magnitude < at.rc - rec.settings.Width / 2 then
						lowest, highest = math.min(lowest, d.Y), math.max(highest, d.Y)
						if not instead or math.abs(d.Y) < instead.off then
							instead = { id = rec.id, model = rec.model, pivot = rec.pivot, off = math.abs(d.Y) }
						end
					end
				end
			end
			-- (between two on levels of their own: neither, but for one right at its own)
			if instead and highest - lowest >= gap and instead.off > 0.5 then
				instead = nil
			end
			rebuild = rebuild or instead
			local set = Ring.settings(panel or settingsSnapshot())
			local own = Ring.radius(set)
			local radius = Ring.fit(center, set, recs, contextsFor(recs, true))
			set.RoundaboutRadius = radius
			build(Ring.points(center, set), rebuild, nil, nil, recs, nil, set)
			if instead then
				statusLabel.Text ..= " It took the place of the roundabout there."
			end
			if radius > own + 0.5 then
				statusLabel.Text ..= string.format(" Made bigger than its settings make it (its outer edge %d studs from the "
					.. "center, not %d) so the roads meeting it there fit.", math.round(radius), math.round(own))
			end
		end

		-- Builds rec (a stored road, ramp, roundabout or railway track, or lastBuild) again where it is, with the panel's settings
		-- as they are now (or set: as they were).
		local function againWithPanel(rec: any, set: any?)
			if rec.roundabout then
				-- (round its center, where it now is)
				buildRing(Ring.shape(rec).center, { id = rec.id, model = rec.model, pivot = rec.pivot }, set)
				return
			end
			local params = nil
			if rec.ramp then
				params = currentRampParams(set)
				params.start, params.finish = rec.ramp.start, rec.ramp.finish
			end
			-- (gone: with what it had, as it was built; else as it's stored)
			local gone = rec.gone
			build(rec.points, {
				id = rec.id, model = rec.model, pivot = rec.pivot, settings = set or panelFor(rec), last = true, crossings = rec.crossings,
				driveways = if gone then rec.driveways else nil, street = if gone then rec.street else nil,
				turns = if gone then rec.turns else nil, links = if gone then rec.links else nil, part = if gone then rec.part else nil,
				cut = if gone then rec.cut else nil, traffic = if gone then rec.traffic else nil,
			}, params, nil, nil, nil, nil, nil, nil, rec.track)
		end

		-- Builds a roundabout centered where the viewport was clicked (on a road: at that road's level, under its surface by
		-- its Height Offset, as its waypoints lie).
		local function placeRoundabout(hit: any)
			local center = hit.Position
			local model = roadModelOf(hit.Instance)
			if model then
				local rec = readRoad(model)
				center -= Vector3.new(0, tonumber(rec and rec.settings.HeightOffset) or S.HeightOffset, 0)
			end
			buildRing(center)
		end

		-- (for what's laid along roads and tracks: see AddOnBuild)
		local addOnUi = {
			record = record, setStatus = setStatus,
			status = function(): string
				return statusLabel.Text
			end,
			track = tabs.trackAgain, nodes = layNodes,
		}
		tabs.addOns = addOnUi

		-- (what the mouse is over in the viewport)
		local function pointedAt(): any
			local ray = mouse.UnitRay
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local folder = workspace:FindFirstChild(POINTS_FOLDER)
			local past = if folder then { folder } else {}
			params.FilterDescendantsInstances = past
			local hit = workspace:Raycast(ray.Origin, ray.Direction * 5000, params)
			-- (through wires hung over what's clicked on)
			while hit do
				local wires = hit.Instance:FindFirstAncestor("OverheadWires")
				if not wires or #past > 200 then
					break
				end
				table.insert(past, wires)
				params.FilterDescendantsInstances = past
				hit = workspace:Raycast(ray.Origin, ray.Direction * 5000, params)
			end
			return hit
		end
		mouse.Move:Connect(function()
			local mode = placing and tabs.modes[placing]
			if mode and mode.moved and not SamplePreview.busy() then
				local hit = pointedAt()
				if hit then
					mode.moved(hit)
				end
			end
		end)
		mouse.Button1Down:Connect(function()
			if not placing then
				return
			end
			local hit = pointedAt()
			if not hit then
				return
			end
			run(function()
				if tabs.modes[placing] then
					tabs.modes[placing].click(hit)
				elseif placing == "roundabout" then
					placeRoundabout(hit)
				elseif placing == "ramp" then
					placeRampPoint(hit)
				elseif placing == "track" then
					placeTrackPoint(hit)
				elseif placing == "tram" then
					placeTramPoint(hit)
				elseif placing == "stop" then
					lastBuild = { addOn = AddOnBuild.stop(addOnUi, buildKind, hit.Position, nil) }
				else
					placeRoadPoint(hit)
				end
			end)
		end)

		--------------------------------------------------------------------------------
		-- Layout
		--------------------------------------------------------------------------------

		MorePages.lay(pages)

		tabs.open("Build")
		local kindButton = control(row("Build"), "TextButton")
		local _, help = note("", "")

		-- a ramp's lanes, right under its steps while building one (the same settings as on the Ramps tab)
		local rampFields = section("Ramp Lanes")
		numberField("Ramp Lanes", "RampLanes", 1, 6, true, updatePoints)
		numberField("Taper Length (per lane)", "TaperLength", 5, 2000)
		numberField("Merge / Exit Lane Length (per lane)", "RampLaneLength", 0, 5000)
		button("Apply Lengths To Selected Ramps", applyRampLengths)
		note(
			"The lanes the ramp adds beside the highway. They open one at a time (an entrance's merge, outermost first): "
				.. "each widens over the Taper Length, then runs alongside for the Merge / Exit Lane Length. An exit needs "
				.. "(Taper + Lane Length) x Ramp Lanes of highway before its first point; an entrance as much after its last. "
				.. "To lengthen or shorten a built ramp's lanes, set these, select the ramp and press Apply.",
			"The lanes the ramp adds beside the highway: how many, and how long each tapers and runs."
		)
		container = tabs.at

		local function selectedPoints(): { any }
			local sel: { any } = Selection:Get()
			local parts: { any } = {}
			if #sel == 1 and not sel[1]:IsA("BasePart") then
				parts = sortedParts(sel[1])
			else
				for _, o in sel do
					if o:IsA("BasePart") then
						table.insert(parts, o)
					end
				end
			end
			if #parts < 2 then
				error(string.format("Select at least 2 parts that mark the way, or a Model/Folder of them. There are none? Press %s and click the way instead.",
					BuildKinds.press(buildKind)), 0)
			end
			return positions(parts)
		end

		local function placedPoints(): (any, any)
			local folder: any = workspace:FindFirstChild(POINTS_FOLDER)
			local pts: { any } = if folder then positions(sortedParts(folder)) else {}
			if #pts < 2 then
				error(if #pts == 1 then "One point isn't enough to build from: place another first."
					else string.format("There are no points to build from yet. Press %s, then click where it should go.", BuildKinds.press(buildKind)), 0)
			end
			if buildKind == "Ramp" then
				-- (one that can't be built so: its points go on being placed, to be put right)
				local recs, ctxOf = storedRoadsAndContexts()
				local why = RampChecks.straight(pts, placedRampParams(sortedParts(folder), recs, ctxOf), ctxOf)
				if why then
					if placing ~= "ramp" then
						setPlacing("ramp")
					end
					error(why, 0)
				end
			end
			if placing then
				setPlacing(nil)
			end
			return pts, folder
		end

		local function kindParams(): any
			return if buildKind == "Ramp" then currentRampParams() else nil
		end
		local selectionButton = button("", function()
			run(function()
				-- (Keep Road Points: a road's saved points, see SavedPoints, build that road again through them, back again if it's
				-- been deleted since, with the panel's settings or its own (Kept Points Use), with Build: Road whatever it was,
				-- else if it's of that kind; else any points build a new one)
				local chosen: { any } = Selection:Get()
				local now = BuildKinds.of(buildKind)
				local saved = if S.KeepRoadPoints and #chosen == 1 then SavedPoints.folderOf(chosen[1]) else nil
				local info = if saved then SavedPoints.read(saved) else nil
				if info and (now.stopAt or now.tram or buildKind == "Roundabout" or (buildKind ~= "Road"
					and ((info.track == true) ~= (now.track == true) or (info.ramp ~= nil) ~= (buildKind == "Ramp"))))
				then
					info = nil
				end
				if saved and info then
					if #info.points < 2 then
						error(string.format("%s has %d point(s): a road needs at least 2.", saved.Name, #info.points), 0)
					end
					local recs = storedRoads()
					Connect.resolve(recs)
					-- (still there, gone, or - moved clear of there, or only a copy of it left - somewhere else: a new one then)
					local rec, elsewhere = SavedPoints.road(info, if info.track then RoadData.storedTracks() else recs, saved)
					local ramp = (rec and rec.ramp) or info.ramp
					local was = (rec and rec.settings) or info.settings or {}
					local own = S.KeptPointsUse == "Road's Own Settings"
					local params = if ramp then table.clone(ramp) else nil
					for k, v in if params and not own then currentRampParams() else {} do
						params[k] = v
					end
					local set, made = if own then was else panelFor({ settings = was, track = info.track }), nil :: string?
					-- (its own, but built as a bridge or a tunnel it wasn't: that as the panel has it)
					if own and ((now.bridge and was.BridgeWhole ~= true) or (now.tunnel and was.TunnelWhole ~= true)) then
						set = table.clone(was)
						RoadData.give(set, if now.bridge then Config.BRIDGE_KEYS else Config.TUNNEL_KEYS)
						made = if now.bridge then "the bridge as set on the Bridges page" else "the tunnel as set on the Tunnels page"
					end
					build(info.points, {
						id = if rec then rec.id elseif elsewhere then nil else info.id, model = rec and rec.model,
						pivot = rec and rec.pivot, folder = saved,
						settings = set, last = not own,
						turns = if rec then nil else info.turns, crossings = if rec then nil else info.crossings,
						driveways = SavedPoints.beside(info, rec, "driveways"), street = SavedPoints.beside(info, rec, "street"),
						links = if rec or elsewhere then nil else info.links, part = info.part, given = if rec then nil else info.given,
						cut = if rec or elsewhere then nil else info.cut,
						givenJoin = if rec then nil else info.givenJoin, traffic = if rec or elsewhere then nil else info.traffic,
					}, params, function(id: string)
						saved:SetAttribute("RoadPointsOf", id)
					end, recs, nil, nil, now.bridge, now.tunnel, info.track)
					statusLabel.Text ..= string.format(" (%s through the %d points saved in %s, with %s: see Kept Points Use.)%s",
						if rec then "Rebuilt" else "Built again", #info.points, saved.Name,
						if own then "its own settings, not the panel's" .. (if made then ", " .. made else "") else "the panel's settings",
						if elsewhere and not rec
							then " The road they were saved from (or a copy of it) is somewhere else now: that one stays as it is."
							else "")
					return
				end
				if buildKind == "Roundabout" or now.stopAt then
					-- (centered on the selected part, on the ground under it, or a model's pivot; or on the first of a folder of them)
					local sel: any = Selection:Get()[1]
					sel = if sel and now.stopAt and sel:IsA("Folder") then sel:FindFirstChildWhichIsA("BasePart") else sel
					if not sel or not (sel:IsA("BasePart") or sel:IsA("Model")) then
						error(if now.stopAt then string.format("Select a part (or model) where the %s goes.", now.noun)
							else "Select a part (or model) where the roundabout's center goes.", 0)
					end
					local center = if sel:IsA("BasePart")
						then sel.Position - Vector3.new(0, sel.Size.Y / 2, 0)
						else sel:GetPivot().Position
					if now.stopAt then
						lastBuild = { addOn = AddOnBuild.stop(addOnUi, buildKind, center, nil) }
					else
						buildRing(center)
					end
					return
				end
				if now.tram then
					lastBuild = { addOn = AddOnBuild.tram(addOnUi, selectedPoints(), nil, nil) }
					return
				end
				build(selectedPoints(), nil, kindParams(), nil, nil, nil, nil, now.bridge, now.tunnel, now.track)
			end)
		end)

		placeButton = button("", function()
			-- (another tab's tool at work, picking an approach or placing driveways: this one takes over)
			if placing and not tabs.modes[placing] then
				setPlacing(nil)
			elseif buildKind == "Roundabout" then
				setPlacing("roundabout")
				setStatus("Click in the viewport where each roundabout's center goes. Press Stop Placing Roundabouts when done.")
			elseif BuildKinds.of(buildKind).stopAt then
				local now = BuildKinds.of(buildKind)
				setPlacing(now.mode)
				setStatus(string.format("%s Press %s when done.", now.asks, tostring(now.stop)))
			else
				startPlacing(BuildKinds.of(buildKind).mode)
			end
		end)

		local placedButton = button("", function()
			run(function()
				local pts, folder = placedPoints()
				local params, recs, ends = nil, nil, nil
				local now = BuildKinds.of(buildKind)
				if now.tram then
					lastBuild = {
						addOn = AddOnBuild.tram(addOnUi, pts, nil, nil, function()
							folder:SetAttribute("RoadPointsBuilt", true)
						end),
					}
					return
				end
				if buildKind == "Ramp" then
					local ctxOf
					recs, ctxOf = storedRoadsAndContexts()
					params = placedRampParams(sortedParts(folder), recs, ctxOf)
				elseif not now.track then
					-- points snapped onto built roads' ends (the first and last carry the road on from / into them) while
					-- still on them (the road these points made before may be the one there); they sit on those ends, so as
					-- waypoints they are the Height Offset under them
					local parts, before = sortedParts(folder), folder:GetAttribute("RoadPointsRoad")
					for k, p in parts do
						local linkId, linkEnd = p:GetAttribute("RoadPointLinkId"), p:GetAttribute("RoadPointLinkEnd")
						if linkId then
							if not recs then
								recs = storedRoads()
								Connect.resolve(recs)
							end
							local half = p:GetAttribute("RoadPointLinkHalf")
							if Connect.endAt(recs, linkId, linkEnd, p.Position, half, TemplateRoad.named(settingsSnapshot()), before) then
								pts[k] -= Vector3.new(0, S.HeightOffset, 0)
								if k == 1 or k == #parts then
									ends = ends or {}
									ends[if k == 1 then "start" else "finish"] = { id = linkId, at = linkEnd, half = half }
								end
							end
						end
					end
				end
				-- these points have made their road: placing again starts afresh
				build(pts, nil, params, function(id: string)
					folder:SetAttribute("RoadPointsBuilt", true)
					folder:SetAttribute("RoadPointsRoad", id)
				end, recs, ends, nil, now.bridge, now.tunnel, now.track)
			end)
		end)
		-- (what one does first comes first; and both are in the bar at the bottom of every other page)
		selectionButton.LayoutOrder, placeButton.LayoutOrder, placedButton.LayoutOrder = placedButton.LayoutOrder, selectionButton.LayoutOrder,
			placeButton.LayoutOrder
		tabs.places.building(placeButton, placedButton, kindButton)

		button("Clear Placed Points", function()
			run(function()
				local folder = workspace:FindFirstChild(POINTS_FOLDER)
				if folder then
					record("Clear Road Points", function()
						folder.Parent = nil
					end)
					setStatus("Cleared placed points.")
				end
			end)
		end)

		-- every selected road's waypoints (any part of a road selects it), or every road's, saved as numbered points
		button("Save Road Points (selected roads, or all)", function()
			run(function()
				local models, seen = {}, {}
				for _, o in Selection:Get() do
					local m = roadModelOf(o)
					if m and not seen[m] and m:GetAttribute(DATA_ATTR) then
						seen[m] = true
						table.insert(models, m)
					end
				end
				local which = "the selected roads"
				if #models == 0 then
					which = "every road"
					for _, list in { storedRoads(), RoadData.storedTracks() } do
						for _, rec in list do
							table.insert(models, rec.model)
						end
					end
				end
				if #models == 0 then
					error("No roads built with this plugin to save the points of.", 0)
				end
				local saved, skipped, count = {}, 0, 0
				record("Save Road Points", function()
					local parent = workspace:FindFirstChild(SavedPoints.FOLDER)
					if not parent then
						parent = Instance.new("Folder")
						parent.Name = SavedPoints.FOLDER
						parent.Parent = workspace
					end
					saved, skipped = SavedPoints.save(models, parent)
					require(script.Parent.Marks).hider(true)
				end)
				for _, f in saved do
					count += #f:GetChildren()
				end
				setStatus(string.format("Saved the points of %s (%d road(s), %d points) in Workspace > %s, a folder for each, "
					.. "numbered in order%s. %s", which, #saved, count, SavedPoints.FOLDER,
					if skipped > 0 then string.format(" (%d roundabout(s) left out)", skipped) else "",
					if S.KeepRoadPoints
						then "To build a road through them again (moved, added to or taken from: name a new one 3.5 to go "
							.. "between 3 and 4), select its folder and press Build Road From Selection (with the settings Kept "
							.. "Points Use says)."
						else "With Keep Road Points on, selecting a road's folder and pressing Build Road From Selection "
							.. "rebuilds that road through them; off, they build a road like any selected points (in place of one "
							.. "through the very same ones)."))
			end)
		end)
		-- (set once, if ever: folded, but where one of them isn't as it came)
		local plain = true
		for _, k in { "KeepRoadPoints", "KeptPointsUse", "PointMarker", "PointArrows" } do
			plain = plain and S[k] == Config.DEFAULTS[k]
		end
		tabs.rows = container
		header("Point Settings", plain)
		toggleField("Keep Road Points", "KeepRoadPoints")
		choiceField("Kept Points Use", "KeptPointsUse", Config.KEPT_POINTS)

		choiceField("Show Placed Points As", "PointMarker", POINT_MARKERS, updatePoints)
		toggleField("Lane Arrows On Points", "PointArrows", function()
			updatePoints()
			if S.PointArrows and S.PointMarker ~= "Road Width" then
				setStatus("The arrows go on bars: set Show Placed Points As to Road Width to see them.")
			end
		end)
		note(
			"Lane Arrows On Points: puts an arrow on every lane of the points you place, showing which way its traffic will go, so you "
				.. "can tell before you build. The bars turn white so the arrows stand out, and the arrows keep up as you change your "
				.. "lanes, median, parking or Drive On. Roads, bridges, tunnels and ramps have them; railways, tram lines, stops and Model "
				.. "Template roads don't. They're only a guide: nothing of them is built. Want them bigger? Raise Placed Point Bar Depth "
				.. "(More > Path And Fine Tuning). To use an image of your own, put its ID in Arrow Texture ID there.",
			"An arrow on every lane of the points you place, showing which way its traffic will go."
		)
		tabs.ungroup()

		button("Rebuild Last Road (current settings)", function()
			run(function()
				if not lastBuild then
					error("Nothing has been built this session: build something first, or select a road and press Rebuild Selected Roads "
						.. "(current settings) instead.", 0)
				end
				if lastBuild.addOn then
					lastBuild = { addOn = AddOnBuild.again(addOnUi, { lastBuild.addOn }, S)[1] }
					return
				end
				-- (as it is now, where it's still there: moved since, or built again; else as it was built)
				local now = RoadData.again(lastBuild)
				local last = table.clone(lastBuild)
				last.gone = not now
				if now and #now.points >= 2 then
					last.model, last.points, last.settings, last.crossings = now.model, now.points, now.settings, now.crossings
					last.pivot = now.pivot
					last.ramp = now.ramp or last.ramp
				end
				againWithPanel(last)
			end)
		end)

		-- everything selected this plugin built (any part of each), built again where it is with the panel's settings as they are
		-- now: how a road built before gets what's been changed on the panel since
		button("Rebuild Selected Roads (current settings)", function()
			run(function()
				local picked = Selection:Get()
				local list, lines = RoadData.selected(picked), AddOns.selected(picked)
				if #list + #lines == 0 then
					error("Select what you've built with this plugin (any part of each road, ramp, roundabout, track, tram line, stop, set of traffic lights "
						.. "or sign) first.", 0)
				end
				-- (all as the panel is now: it can be changed in the frames a build gives Studio)
				local sets = {}
				for i, rec in list do
					sets[i] = panelFor(rec)
				end
				local laid = settingsSnapshot()
				batch("Rebuild Selected Roads", function()
					for i, rec in list do
						againWithPanel(still(rec), sets[i])
					end
					if #lines > 0 then
						local again = AddOnBuild.again(addOnUi, lines, laid, #list > 0)
						if #list == 0 then
							lastBuild = { addOn = again[#again] }
						end
					end
				end, nil, true)
				setStatus(string.format("Rebuilt %d selected with the panel's settings as they are now. ", #list + #lines) .. statusLabel.Text)
			end)
		end)

		-- everything selected this plugin built, built again where it is, with its own settings: moved by hand, say, or with one it
		-- met deleted since (an intersection there closes up, a road a track crossed lies level again)
		button("Rebuild Selected Roads (their own settings)", function()
			run(function()
				local picked = Selection:Get()
				local list, lines = RoadData.selected(picked), AddOns.selected(picked)
				if #list + #lines == 0 then
					error("Select what you've built with this plugin (any part of each road, ramp, roundabout, track, tram line, stop, set of traffic lights "
						.. "or sign) first.", 0)
				end
				local count = #list + #lines
				batch("Rebuild Selected Roads", function()
					local ids = {}
					for _, was in list do
						local rec = still(was)
						ids[rec.id] = true
						build(rec.points, {
							id = rec.id, model = rec.model, pivot = rec.pivot, settings = rec.settings, crossings = rec.crossings,
						}, if rec.ramp then table.clone(rec.ramp) else nil, nil, nil, nil, if rec.roundabout then rec.settings else nil, nil, nil,
							rec.track)
					end
					-- (what's laid along those has followed them)
					local followed = {}
					for _, rec in if #list > 0 then AddOns.dependents(ids) else {} do
						followed[rec.id] = true
					end
					local rest = {}
					for _, rec in lines do
						if not followed[rec.id] then
							table.insert(rest, rec)
						else
							local now = AddOns.stored(rec.kind)[rec.id]
							table.insert(tabs.several.ids, rec.id)
							tabs.several.models[rec.id] = now and now.model
						end
					end
					if #rest > 0 then
						AddOnBuild.again(addOnUi, rest, nil, #list > 0)
					end
				end, nil, true)
				setStatus(string.format("Rebuilt %d %s, each with its own settings. %s (To give them the panel's settings: Rebuild "
					.. "Selected Roads (current settings).)", count, if #lines == 0 then "road(s) or track(s)" else "selected", statusLabel.Text))
			end)
		end)

		-- (one road made two: see RoadSplit)
		RoadSplit.button({
			button = button, note = note, modes = tabs.modes, setPlacing = setPlacing, build = build, record = batch, setStatus = setStatus,
			contextsFor = contextsFor, placing = function(): string?
				return placing
			end,
		})

		-- the settings a road was built with onto the panel (any part of it selected), to build roads like it (a railway
		-- track's own, the road's staying as they are; and the other way round)
		button("Use Selected Road's Settings", function()
			run(function()
				local model = roadModelOf(Selection:Get()[1])
				local rec = model and readRoad(model)
				local laid = if model and not rec then AddOns.read(model) else nil
				-- (one whose own tab is turned off: nothing on the panel to show it on, see Features)
				local own = if rec and rec.track then "Rails"
					elseif laid then ({ tram = "Trams", stop = "Stations / Stops", light = "Traffic Lights", sign = "Road Signs" })[laid.kind]
					else nil
				if own and not Features.on(own) then
					error(string.format("The %s page is off: turn it on first (More > What You Use).", own), 0)
				end
				-- (what's read is checked before any of it is put on the panel; what's to be a Generated Mesh, and isn't on it,
				-- once its warning is accepted: see tabs.meshWarning)
				local meshed: { string } = {}
				if (rec or laid) and tabs.meshWarning then
					tabs.meshWarning.drop()
				end
				local function take(set: any, takes: (string) -> boolean)
					for k, v in RoadData.wholeSettings(set) do
						if takes(k) and v == "Generated Mesh" and S[k] ~= v and not CLOUD_PLUGIN
							and (k == "BankedAs" or table.find(Config.OTHER_PIECE_KEYS, k) or table.find(Config.PIECE_KEYS, k)) then
							table.insert(meshed, k)
						elseif takes(k) then
							S[k] = v
						end
					end
				end
				local function askMeshed()
					if #meshed == 0 or not tabs.meshWarning then
						return
					end
					tabs.meshWarning.ask(function(yes: boolean)
						for _, k in if yes then meshed else {} do
							S[k] = "Generated Mesh"
							if refreshField[k] then
								refreshField[k]()
							end
						end
						if yes then
							save()
						end
						setStatus(string.format("%d kind(s) of piece it has as Generated Meshes: %s.", #meshed, if yes
							then "the panel's too now" else "the panel's stay as they were (cancelled)"))
					end)
				end
				if laid then
					local keys = table.clone(AddOnBuild.keysOf(laid))
					take(laid.settings, function(k: string): boolean
						return table.find(keys, k) ~= nil
					end)
					if laid.kind == "sign" then
						S.SignKind = laid.name
						table.insert(keys, "SignKind")
					end
					Config.noUploads(S)
					for _, k in keys do
						if refreshField[k] then
							refreshField[k]()
						end
					end
					save()
					setStatus("The panel has the settings that " .. AddOnBuild.noun(laid) .. " was built with now.")
					askMeshed()
					return
				end
				if not rec then
					error("Select a road built with this plugin (any part of it) first.", 0)
				elseif rec.roundabout then
					error("That's a roundabout: its own settings are under Junctions > Roundabouts. Select a road or a ramp instead.", 0)
				end
				-- (a ramp looks as the road it joins does: that one's, and its own lanes)
				local joins = rec.ramp and storedRoads()[rec.ramp.start or rec.ramp.finish or ""]
				local from = if joins then joins.settings else rec.settings
				take(from, function(k: string): boolean
					-- (a track's: its own, the ground's, and the Bridges and Tunnels tabs' it was built with; a road's: all but a track's)
					if rec.track then
						return Config.RAIL.TRACKS[k] == true or (Config.RAIL.WORKS[k] == true and rec.settings[k] ~= nil)
					end
					return not Config.RAIL.OWN[k]
				end)
				-- (but what's of a tab that's turned off)
				local left = Features.hold()
				-- (and the models of yours it's built from in use again, where they're still in the place; none in use where it's built
				-- from a mesh's ID instead, which one would go before)
				local chosen, let = {}, ""
				for kind, key in Config.OWN_KEYS do
					local id = from[key]
					local own = if type(id) == "string" and id ~= "" and id ~= Templates.NO_OWN then Templates.ownOf(id) else nil
					S[key] = ""
					if own and own ~= getTemplate(kind) then
						table.insert(chosen, { kind, own })
					elseif id == Templates.NO_OWN and getTemplate(kind) then
						table.insert(chosen, { kind })
						let ..= string.format(" The %s Mesh Template in use was cleared: that road is made from its mesh ID.",
							if kind == "Road" then "Road" else "Line")
					end
				end
				if #chosen > 0 then
					record("Use Road's Own Models", function()
						for _, c in chosen do
							setTemplate(c[1], c[2])
						end
					end)
					tabs.fresh()
				end
				-- (read as this version reads them, see readRoad: an older road's Tuning Version kept, the panel's saved
				-- settings would be brought up to date again the next time it opens, its Bike Crossings Through turned on)
				S.TuningVersion = DEFAULTS.TuningVersion
				-- (a road built as a bridge: Build: Bridge builds more like it, see Bridges; as a tunnel, Build: Tunnel)
				local wasBridge = S.BridgeWhole == true
				local wasTunnel = S.TunnelWhole == true
				S.BridgeWhole = false
				S.TunnelWhole = false
				-- (nor can more like it be built with that tab turned off)
				for name, was in { Bridges = wasBridge, Tunnels = wasTunnel } do
					if was and not Features.on(name) and not table.find(left, name) then
						table.insert(left, name)
					end
				end
				wasBridge, wasTunnel = wasBridge and Features.on("Bridges"), wasTunnel and Features.on("Tunnels")
				Config.noUploads(S)
				if rec.ramp then
					S.RampLanes = tonumber(rec.ramp.lanes) or S.RampLanes
					S.TaperLength = tonumber(rec.ramp.taper) or S.TaperLength
					S.RampLaneLength = tonumber(rec.ramp.laneLength) or S.RampLaneLength
				end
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
				askMeshed()
				if rec.track then
					setStatus("The panel has the settings that railway track was built with now (Rails, Level Crossings, Bridges"
						.. (if Config.GROUND.asked(from) then ", Tunnels and Terrain" else " and Tunnels")
						.. " pages; the Height Offset and the rest of Path And Fine Tuning stay as they were): set Build to "
						.. BuildKinds.track(wasBridge, wasTunnel).kind .. " to build more like it." .. Features.leftOut(left))
					return
				end
				setStatus((if joins
						then "The panel has the settings of the road that ramp joins, which it takes its look from, and the ramp's own lanes "
							.. "and lengths now"
						else "The panel has the settings that " .. (if rec.ramp then "ramp" else "road") .. " was built with now")
					.. ": the next road you build (or Rebuild Last Road) uses them."
					.. (if wasBridge then " It's a bridge all along: set Build to Bridge to build more like it." else "")
					.. (if wasTunnel then " It's a tunnel all along: set Build to Tunnel to build more like it." else "") .. let
					.. Features.leftOut(left))
			end)
		end)

		-- (see PanelParts.exampleRoads)
		button("Insert Example Roads (labelled)", function()
			run(function()
				setStatus(PanelParts.exampleRoads({ build = build, contextsFor = contextsFor, addOns = addOnUi }))
			end)
		end)

		-- (the tutorial: see the end of buildPanel)
		button("Start Tutorial", function()
			tabs.tutorial.open()
		end)

		-- (what Build makes, picked from a list: see BuildKinds)
		local function refreshKind(first: boolean?)
			local now = BuildKinds.of(buildKind)
			tabs.kind = buildKind
			kindButton.Text = BuildKinds.shown(buildKind)
			if help.text ~= now.help then
				help.text, help.short, help.open = now.help, now.brief, false
				tabs.notes.paint(help)
			end
			selectionButton.Text = now.select
			placedButton.Text = now.placed or ""
			placedButton.Visible = now.placed ~= nil
			rampFields.Visible = buildKind == "Ramp"
			setPlacing(nil)
			-- (the tabs what's built uses; the placed points as wide as that will be)
			if not first then
				updateStyle()
				updatePoints()
			end
		end
		pickers.list(kindButton, {
			names = BuildKinds.names,
			get = function()
				return buildKind
			end,
			entry = BuildKinds.shown,
			set = function(kind: string)
				buildKind = kind
				refreshKind()
				setStatus(BuildKinds.of(kind).says)
			end,
		})
		refreshKind(true)
		-- (tabs turned on or off, see Features: what's of one that's gone put away, and the fields of what changed with it)
		table.insert(Features.changed, function()
			tabs.closeList()
			local tool = if placing and tabs.modes[placing] then tabs.modes[placing].tab else nil
			if tool and not Features.on(tool) then
				setPlacing(nil)
			end
			for preview, from in tabs.previews do
				local on = false
				for _, name in from do
					on = on or Features.on(name)
				end
				if not on then
					preview.close(true)
				end
			end
			for name, keys in tabs.fields do
				if not Features.on(name) then
					pickers.color.close(keys)
				end
			end
			for k in Features.SWITCHES do
				if refreshField[k] then
					refreshField[k]()
				end
			end
			if Features.builds(buildKind) then
				updateStyle()
			else
				buildKind = "Road"
				refreshKind()
			end
		end)
	end
	statusLabel.Parent = tabs.footer

	-- (tpl: it analyzed, where that's been done just now)
	local function describeTemplate(tpl: any?)
		local it = if type(tpl) == "table" then tpl else analyzeRoad(currentTemplate())
		-- (and what's wrong with one of the user's own: see TemplateCheck)
		setStatus(it.info .. (if S.Template == "Custom" then TemplateCheck.said(getTemplate("Model"), it) else ""))
	end

	-- "Use Selected As <label>", or "Clear <label>" while one is set. accepts(inst): whether it can be one; onSet(): once it is
	-- (an error in it: it isn't); afterRun (optional): called once the button's work is done (outside run, so it may run work of
	-- its own).
	local function isPart(inst)
		return inst:IsA("BasePart")
	end
	local function templateButton(kind, label, accepts, onSet, afterRun)
		local b
		local function refresh()
			local t = getTemplate(kind)
			b.Text = if t then "Clear " .. label .. " (" .. t.Name .. ")" else "Use Selected As " .. label
		end
		b = button("", function()
			-- (another set or cleared since, by an undo say: shown first, so it never does the opposite of what it says)
			local said = b.Text
			refresh()
			if b.Text ~= said then
				setStatus("That has changed since: the button says what it does now.")
				return
			end
			run(function()
				local before = getTemplate(kind)
				if before then
					setTemplate(kind, nil)
					setStatus(label .. " cleared.")
				else
					local sel = Selection:Get()[1]
					if not (sel and sel ~= workspace and accepts(sel)) then
						local _, why = TemplateCheck.selected(if kind == "Model" then "model" elseif accepts == isPart then "part" else "piece",
							if kind == "Model" then "roads" elseif accepts == isPart then "meshes" else string.lower(kind) .. "s")
						error(why or "Select a model first.", 0)
					end
					local ok, err = pcall(function()
						record("Use " .. label, function()
							setTemplate(kind, sel)
							setStatus(label .. " set to " .. sel:GetFullName() .. ".")
							onSet()
						end)
					end)
					if not ok then
						-- (undone: none is set)
						Templates.forget()
						refresh()
						error(err, 0)
					end
				end
				refresh()
			end)
			-- (the Bridge, Tunnel and Barrier Previews build with the custom bridge, tunnel or barrier set: see BridgePreview,
			-- TunnelPreview, BarrierPreview)
			BridgePreview.changed()
			TunnelPreview.changed()
			BarrierPreview.changed()
			if afterRun then
				afterRun()
			end
		end)
		refresh()
		table.insert(tabs.shows, refresh)
	end

	pages.describeTemplate, pages.templateButton = describeTemplate, templateButton
	local templateSection = RoadPages.road(pages)

	JunctionPages.intersections(pages)

	RoadPages.lanes(pages)

	JunctionPages.platform(pages)

	tabs.open("Bridges")
	tabs.bridges = BridgeTab.bridgeTab({
		section = section, note = note, row = row, control = control, button = button, choiceField = choiceField,
		numberField = numberField, toggleField = toggleField, materialField = materialField, colorField = colorField,
		templateButton = templateButton, refreshField = refreshField, run = run, setStatus = setStatus, build = build,
		list = pickers.list, record = batch,
		status = function(): string
			return statusLabel.Text
		end,
	})

	tabs.open("Tunnels")
	tabs.tunnels = TunnelTab.tunnelTab({
		section = section, note = note, row = row, control = control, button = button, choiceField = choiceField,
		numberField = numberField, toggleField = toggleField, textField = textField, materialField = materialField,
		colorField = colorField, templateButton = templateButton, refreshField = refreshField, run = run,
		setStatus = setStatus, build = build, list = pickers.list, record = batch,
		status = function(): string
			return statusLabel.Text
		end,
	})

	JunctionPages.ramps(pages)

	-- (railway tracks, the level crossings where they cross roads and what stands beside them: see RailTab; and what's laid
	-- along built roads: see AddOnTab)
	do
		local ui = {
			section = section, header = header, note = note, button = button, previewButton = previewButton, choiceField = choiceField,
			numberField = numberField, toggleField = toggleField, textField = textField, materialField = materialField,
			colorField = colorField, refreshField = refreshField, run = run, build = build, record = batch, setStatus = setStatus,
			status = function(): string
				return statusLabel.Text
			end,
			track = tabs.trackAgain, row = row, control = control, list = pickers.list, shows = tabs.shows,
			-- (a tram line laid from there: the last thing built)
			built = function(rec: any)
				lastBuild = { addOn = rec }
			end,
		}
		-- (driveways: on the Sidewalks tab, for Generated roads alone as all on it)
		tabs.open("Sidewalks")
		local walks: any = table.clone(ui)
		walks.modes, walks.setPlacing, walks.contextsFor = tabs.modes, setPlacing, contextsFor
		function walks.section(title: string): any
			local at = section(title)
			table.insert(generatedSections, at)
			return at
		end
		function walks.placing(): string?
			return placing
		end
		function walks.hint(text: string)
			statusLabel.Text = text
		end
		DrivewayTab.section(walks)
		-- (speed bumps, crosswalks, covers and drains along a road: for Generated roads alone too)
		tabs.open("Street Features")
		walks.applyTab = applyTab
		StreetTab.tab(walks)
		tabs.open("Rails")
		RailTab.railsTab(ui)
		tabs.open("Level Crossings")
		RailTab.crossingsTab(ui)
		tabs.open("Wires / Signals")
		RailTab.tracksideTab(ui)
		tabs.open("Trams")
		AddOnTab.tramsTab(ui)
		tabs.open("Stations / Stops")
		AddOnTab.stopsTab(ui)
		-- (what stands at intersections and beside roads: placed by a click, as what the Street Features tab has)
		walks.section, walks.nodes, walks.drawn, walks.line = section, layNodes, tabs.drawn, linePointsUp
		-- (the ground under roads and tracks, each Road Style's: see GroundTab)
		tabs.open("Terrain")
		require(script.Parent.GroundTab).tab(walks)
		tabs.open("Traffic Lights")
		LightsTab.tab(walks)
		tabs.open("Road Signs")
		SignsTab.tab(walks)
		-- (traffic for the roads built: see TrafficTab)
		tabs.open("AI Traffic")
		TrafficTab.tab(ui)
		tabs.open("AI Cars")
		require(script.Parent.CarsTab).tab(walks)
		tabs.open("AI Trains")
		require(script.Parent.TrainTab).tab(walks)
		-- (the streets of a real place, all of them in one go: see CityTab; addOns: what CityBuild builds with)
		tabs.open("Import City")
		local city: any = table.clone(ui)
		city.add, city.theme, city.C, city.fold, city.addOns = add, theme, C, tabs.folds.paint, table.clone(tabs.addOns)
		city.addOns.batch = batch
		require(script.Parent.CityTab).tab(city)
		-- (every kind's templates in one place)
		tabs.open("Templates")
		city.tabs, city.newLabel = tabs, newLabel
		function city.roads(): { string }
			-- (not the user's own model: that's no template to pick by name)
			return table.move(TEMPLATE_CHOICES, 1, #TEMPLATE_CHOICES - 1, 1, {})
		end
		function city.road(name: string)
			S.Template, S.Style = name, "Model Template"
			save()
			refreshField.Template()
			refreshField.Style()
			updateStyle()
			run(describeTemplate, true)
		end
		tabs.templates = require(script.Parent.AllTemplates).page(city)
	end

	-- (what everything is made of, on the Advanced tab: see PieceFields; laid out only here, as it needs templateButton, and put in its place there,
	-- before how the points become a path)
	tabs.open("Advanced")
	tabs.piecing = PieceFields.section({
		section = section, header = header, note = note, button = button, choiceField = choiceField, toggleField = toggleField,
		numberField = numberField, textField = textField, templateButton = templateButton, isPart = isPart, refreshField = refreshField,
		run = run, build = build, record = batch, setStatus = setStatus, addOns = tabs.addOns, generated = generatedSections,
		theme = theme, newLabel = newLabel, C = C,
		status = function(): string
			return statusLabel.Text
		end,
	})
	tabs.meshWarning = tabs.piecing.warning
	do
		local at = tabs.advanced.LayoutOrder
		for _, c in tabs.pages.Advanced:GetChildren() do
			if c:IsA("GuiObject") and c.LayoutOrder >= at then
				c.LayoutOrder += 1
			end
		end
		tabs.piecing.frame.LayoutOrder = at
	end

	-- (what stands on one tab but is about another: see Features.ELSEWHERE)
	tabs.elsewhere = {}
	do
		local labels: { [string]: { any } } = {}
		local function called(e: any): any
			for _, n in if e.note then tabs.notes.list else {} do
				if string.sub(n.short, 1, #e.note) == e.note and n.label:IsDescendantOf(tabs.pages[e.on]) then
					return n.label.Parent
				end
			end
			-- (each page looked through once, however many of these are on it)
			local list = labels[e.on]
			if not list then
				list = {}
				labels[e.on] = list
				for _, d in tabs.pages[e.on]:GetDescendants() do
					if d:IsA("TextLabel") then
						table.insert(list, { label = d, text = d.Text, title = d.Name == "Title" })
					end
				end
			end
			for _, one in list do
				if (if e.note then string.sub(one.text, 1, #e.note) == e.note else one.text == (e.row or e.section)) and one.title == (e.section ~= nil) then
					local d = one.label
					return if e.section then d.Parent.Parent elseif e.note then d else d.Parent
				end
			end
			return nil
		end
		for _, e in Features.ELSEWHERE do
			local inst = called(e)
			tabs.elsewhere[e] = inst
			if inst and e.set then
				local before = refreshField[e.set]
				refreshField[e.set] = function()
					before()
					inst.Visible = Features.shows(e)
				end
			end
		end
	end

	updateStyle = function()
		-- (a roundabout is built as Generated roads are, whatever the Road Style)
		local generated = S.Style == "Generated" or buildKind == "Roundabout"
		templateSection.Visible = S.Style ~= "Generated"
		tabs.piecing.templates.Visible = S.Style ~= "Generated"
		for _, f in generatedSections do
			f.Visible = generated
		end
		-- (a tool of a tab that's hidden now: put away)
		if not generated and placing and tabs.modes[placing] then
			setPlacing(nil)
		end
		-- (those that are turned off, and what's about them elsewhere: see Features)
		for _, name in tabs.names do
			tabs.buttons[name].Visible = Features.on(name)
		end
		for e, inst in tabs.elsewhere do
			inst.Visible = Features.shows(e) and (generated or not table.find(generatedSections, inst))
		end
		-- the tabs only generated roads use (Intersections stays: template roads meet roads too; Bridges and Tunnels: railways take
		-- those too)
		for _, name in { "Markings", "Median", "Barriers", "Sidewalks", "Bike Lanes", "Parking", "Transit / HOV", "Street Features",
			"Emergency", "Platform", "Ramps", "Roundabouts" } do
			tabs.buttons[name].Visible = generated and Features.on(name)
		end
		tabs.more()
		tabs.folds.paint()
		if tabs.current and not tabs.buttons[tabs.current].Visible then
			-- (hidden by the Road Style: to where that is)
			tabs.show(if Features.on(tabs.current) then "Road" else tabs.names[1])
		end
		tabs.lay()
	end

	-- the banner telling of a newer release, below the tutorial and the status (see Updates)
	Updates.notice({
		footer = tabs.footer, theme = theme, newLabel = newLabel, setStatus = setStatus, run = run, widget = widget,
	})

	-- the tutorial (see PanelParts.tutorial)
	tabs.tutorial = PanelParts.tutorial({
		tabs = tabs, theme = theme, newLabel = newLabel, statusLabel = statusLabel, setStatus = setStatus, scroll = scroll,
		widget = widget,
		built = function()
			return lastBuild
		end,
		-- (what was built last was a lesson's, and gone with it)
		forget = function()
			lastBuild = nil
		end,
		kind = function()
			return buildKind
		end,
		shown = BuildKinds.shown,
	})

	-- (what the bar says goes by the points there are: again whenever something's said, done or undone)
	statusLabel:GetPropertyChangedSignal("Text"):Connect(tabs.places.bar)
	statusLabel:GetPropertyChangedSignal("Text"):Connect(tabs.places.next)
	table.insert(tabs.shows, tabs.places.bar)
	table.insert(tabs.shows, tabs.places.next)
	-- (a road deleted by hand: the ground it had changed)
	Ground.watch({ run = run, record = batch, setStatus = setStatus })

	updateStyle()
	tabs.show(plugin:GetSetting("RoadBuilder_PanelTab") or tabs.names[1])
end

return {
	buildPanel = buildPanel,
}
