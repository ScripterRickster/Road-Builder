--[[
	Panel: The panel (buildPanel): its tabs and fields, the build actions and placing points.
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
local RoadJoins = require(script.Parent.RoadJoins)
local Connections = require(script.Parent.Connections)
local Network = require(script.Parent.Network)
local RampChecks = require(script.Parent.RampChecks)
local PlacedPoints = require(script.Parent.PlacedPoints)
local Examples = require(script.Parent.Examples)
local BridgeTab = require(script.Parent.BridgeTab)
local TunnelTab = require(script.Parent.TunnelTab)
local Tunnels = require(script.Parent.Tunnels)
local Ground = require(script.Parent.Ground)
local GroundPreview = require(script.Parent.GroundPreview)
local OwnModels = require(script.Parent.OwnModels)
local SamplePreview = require(script.Parent.SamplePreview)
local BridgePreview = require(script.Parent.BridgePreview)
local TunnelPreview = require(script.Parent.TunnelPreview)
local GuardrailPreview = require(script.Parent.GuardrailPreview)
local BarrierPreview = require(script.Parent.BarrierPreview)
local MarkingsPreview = require(script.Parent.MarkingsPreview)
local MedianPreview = require(script.Parent.MedianPreview)
local ParkingPreview = require(script.Parent.ParkingPreview)
local LanePreview = require(script.Parent.LanePreview)
local Banking = require(script.Parent.Banking)
local Rails = require(script.Parent.Rails)
local Switches = require(script.Parent.Switches)
local BankPreview = require(script.Parent.BankPreview)
local RailTab = require(script.Parent.RailTab)
local RailPreview = require(script.Parent.RailPreview)
local CrossingPreview = require(script.Parent.CrossingPreview)
local StopPreview = require(script.Parent.StopPreview)
local GeneratedMeshes = require(script.Parent.GeneratedMeshes)
local Updates = require(script.Parent.Updates)
local TurnPrompt = require(script.Parent.TurnPrompt)
local BuildKinds = require(script.Parent.BuildKinds)
local PieceFields = require(script.Parent.PieceFields)
local Features = require(script.Parent.Features)
local AddOns = require(script.Parent.AddOns)
local AddOnBuild = require(script.Parent.AddOnBuild)
local AddOnTab = require(script.Parent.AddOnTab)
local Traffic = require(script.Parent.Traffic)
local TramRoutes = require(script.Parent.TramRoutes)
local Driveways = require(script.Parent.Driveways)
local DrivewayTab = require(script.Parent.DrivewayTab)
local DrivewayPreview = require(script.Parent.DrivewayPreview)
local RoadSplit = require(script.Parent.RoadSplit)
local Street = require(script.Parent.Street)
local LightPreview = require(script.Parent.LightPreview)
local LightsTab = require(script.Parent.LightsTab)
local SignPreview = require(script.Parent.SignPreview)
local SignsTab = require(script.Parent.SignsTab)
local StreetTab = require(script.Parent.StreetTab)
local StreetPreview = require(script.Parent.StreetPreview)
local TemplateCheck = require(script.Parent.TemplateCheck)
local TrafficTab = require(script.Parent.TrafficTab)

local plugin = PluginRef.plugin
local Selection = Config.Selection
local POINTS_FOLDER = Config.POINTS_FOLDER
local ROADS_FOLDER = Config.ROADS_FOLDER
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
local STOP_LINE_MODES = Config.STOP_LINE_MODES
local CROSSWALK_MODES = Config.CROSSWALK_MODES
local CROSSWALK_STYLES = Config.CROSSWALK_STYLES
local POINT_MARKERS = Config.POINT_MARKERS
local DEFAULTS = Config.DEFAULTS
local S = Config.S
local save = Config.save
local toColor = Config.toColor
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
local uploadMarkingTexture = MarkingTexture.uploadMarkingTexture
local HttpService = RoadData.HttpService
local ID_ATTR = RoadData.ID_ATTR
local DATA_ATTR = RoadData.DATA_ATTR
local withSettings = RoadData.withSettings
local settingsSnapshot = RoadData.settingsSnapshot
local readRoad = RoadData.readRoad
local storedRoads = RoadData.storedRoads
local roadContext = RoadContext.roadContext
local Plan2 = PlanGeometry.Plan2
local roadJoins = RoadJoins.roadJoins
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
	local themed = {}
	local function theme(inst, prop, color)
		table.insert(themed, { inst, prop, color })
		inst[prop] = settings().Studio.Theme:GetColor(color)
	end
	settings().Studio.ThemeChanged:Connect(function()
		local th = settings().Studio.Theme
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

	-- The settings come in tabs: the buttons along the top (in as many rows as the panel's width needs) each show one
	-- page of them below, which scrolls on its own, and the status shows along the bottom whichever page is open.
	tabs = {
		names = { "Build", "Road", "Markings", "Median", "Barriers", "Sidewalks", "Bike Lanes", "Parking", "Transit / HOV",
			"Intersections", "Street Features", "Emergency", "Platform", "Bridges", "Tunnels", "Terrain", "Ramps", "Roundabouts", "Rails", "Level Crossings",
			"Wires / Signals", "Trams", "Stations / Stops", "Traffic Lights", "Road Signs", "AI Traffic", "AI Cars", "Advanced" },
		buttons = {},
		pages = {},
		widths = {},
		drawn = {},
		bar = Instance.new("ScrollingFrame"),
		footer = Instance.new("Frame"),
	}
	do
		local bar, footer = tabs.bar, tabs.footer
		local PAD, GAP, HEIGHT, BAR = 6, 4, 24, 6
		-- (what a page has left at least, where the panel is short: see tabs.lay)
		local PAGE = 150
		bar.Name = "Tabs"
		bar.ScrollBarThickness = BAR
		bar.ScrollingDirection = Enum.ScrollingDirection.Y
		bar.CanvasSize = UDim2.new()
		-- (each with a border, drawn outside it, so only the line toward the page shows)
		bar.BorderSizePixel = 1
		bar.Size = UDim2.new(1, 0, 0, HEIGHT + 2 * PAD)
		theme(bar, "BackgroundColor3", C.MainBackground)
		theme(bar, "BorderColor3", C.Border)
		bar.Parent = widget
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
		local TextService = game:GetService("TextService")
		for i, name in tabs.names do
			local b = Instance.new("TextButton")
			b.Name = name
			b.Text = name
			b.Font = Enum.Font.SourceSansSemibold
			b.TextSize = 14
			b.BorderSizePixel = 1
			b.Parent = bar
			b.MouseButton1Click:Connect(function()
				tabs.show(name)
			end)
			tabs.buttons[name] = b
			tabs.widths[name] = math.ceil(
				TextService:GetTextSize(name, 14, Enum.Font.SourceSansSemibold, Vector2.new(1000, 100)).X
			) + 10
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
		-- (one more at the end of the bar while tabs are turned off, see Features: how many, and the way to where they're turned on again)
		local more = tabs.buttons[tabs.names[1]]:Clone()
		more.Name = "More"
		more.MouseButton1Click:Connect(function()
			tabs.show("Advanced")
			tabs.folds.reveal(tabs.using)
		end)
		function tabs.more()
			local n = Features.count()
			more.Text = string.format("More (%d)", n)
			tabs.widths.More = math.ceil(TextService:GetTextSize(more.Text, 14, Enum.Font.SourceSansSemibold, Vector2.new(1000, 100)).X) + 10
			tabs.buttons.More = if n > 0 then more else nil
			more.Parent = if n > 0 then bar else nil
			tabs.paint()
		end
		-- The shown buttons (each as wide as its name) in rows `width` wide, as few as fit them, in order, shared out as evenly
		-- as can be (no lone button on a row of its own).
		local function rowsFor(width: number): { any }
			local list, rows = {}, {}
			for _, name in tabs.names do
				if tabs.buttons[name].Visible then
					table.insert(list, name)
				end
			end
			if tabs.buttons.More then
				table.insert(list, "More")
			end
			local count, used = 0, math.huge
			for _, name in list do
				if used + GAP + tabs.widths[name] > width then
					count, used = count + 1, tabs.widths[name]
				else
					used += GAP + tabs.widths[name]
				end
			end
			if width > 0 and count > 0 then
				-- cost[r][i]: the least sum of squared spare widths laying the first i buttons in r rows (a row too
				-- wide only for a button wider than the bar on its own); from[r][i]: where its last row starts
				local cost, from = { [0] = { [0] = 0 } }, {}
				for r = 1, count do
					cost[r], from[r] = {}, {}
					for i = r, #list do
						local span = -GAP
						for j = i - 1, r - 1, -1 do
							span += GAP + tabs.widths[list[j + 1]]
							if span > width and j < i - 1 then
								break
							end
							local c = cost[r - 1][j] and cost[r - 1][j] + (width - span) ^ 2
							if c and (not cost[r][i] or c < cost[r][i]) then
								cost[r][i], from[r][i] = c, j
							end
						end
					end
				end
				local i = #list
				for r = count, 1, -1 do
					rows[r] = table.move(list, from[r][i] + 1, i, 1, {})
					i = from[r][i]
				end
			end
			return rows
		end
		-- Lays them out, each row's spare width shared among its buttons; the page fills what's left between the bar and the
		-- status. In a panel too short for them all and a page worth the name, the bar is a few rows high (the last half
		-- showing, so it's plain there are more) and scrolls.
		function tabs.lay()
			-- (whole pixels, so the buttons' edges stay sharp)
			local width = math.floor(bar.AbsoluteSize.X) - 2 * PAD
			local rows = rowsFor(width)
			local function high(): number
				return 2 * PAD + math.max(#rows, 1) * (HEIGHT + GAP) - GAP
			end
			local tall = widget.AbsoluteSize.Y
			local room = tall - math.ceil(footer.AbsoluteSize.Y) - PAGE
			local seen = high()
			if tall > 0 and seen > room then
				local cut = PAD + math.max(math.floor((room - PAD - HEIGHT / 2) / (HEIGHT + GAP)), 1) * (HEIGHT + GAP) + HEIGHT / 2
				if cut < seen then
					width -= BAR
					rows, seen = rowsFor(width), cut
				end
			end
			for r, row in rows do
				local spare = width - GAP * (#row - 1)
				for _, name in row do
					spare -= tabs.widths[name]
				end
				local x = PAD
				for k, name in row do
					local w = tabs.widths[name] + math.floor(spare * k / #row) - math.floor(spare * (k - 1) / #row)
					tabs.buttons[name].Position = UDim2.fromOffset(x, PAD + (r - 1) * (HEIGHT + GAP))
					tabs.buttons[name].Size = UDim2.fromOffset(w, HEIGHT)
					x += w + GAP
				end
			end
			bar.CanvasSize = UDim2.fromOffset(0, high())
			-- (no lower while tabs are being turned off, so what one clicks next stays where it is: see Tabs You Use)
			seen = math.max(seen, math.min(tabs.least or 0, room))
			bar.Size = UDim2.new(1, 0, 0, seen)
			if tabs.current then
				tabs.reveal(tabs.current)
			end
			-- (clear of the bar's border and the status's)
			scroll.Position = UDim2.fromOffset(0, seen + 1)
			scroll.Size = UDim2.new(1, 0, 1, -seen - 2 - math.ceil(footer.AbsoluteSize.Y))
		end
		-- (a tab's button brought in sight, all of it, where the bar scrolls: under the row before it, where there's room)
		function tabs.reveal(name: string)
			local top, seen, at = tabs.buttons[name].Position.Y.Offset, bar.Size.Y.Offset, bar.CanvasPosition.Y
			if top < at or top + HEIGHT > at + seen then
				local least = math.min(top + HEIGHT + PAD - seen, top - PAD)
				bar.CanvasPosition = Vector2.new(0, math.max(top - PAD - HEIGHT - GAP, least, 0))
			end
		end
		bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(tabs.lay)
		widget:GetPropertyChangedSignal("AbsoluteSize"):Connect(tabs.lay)
		footer:GetPropertyChangedSignal("AbsoluteSize"):Connect(tabs.lay)
		-- the open tab's button stands out, in the theme's colors (again when it changes)
		function tabs.paint()
			local th = settings().Studio.Theme
			for name, b in tabs.buttons do
				local on = name == tabs.current
				b.BackgroundColor3 = th:GetColor(if on then C.DialogMainButton else C.Button)
				b.TextColor3 = th:GetColor(if on then C.DialogMainButtonText else C.ButtonText)
				b.BorderColor3 = th:GetColor(if on then C.DialogMainButton else C.ButtonBorder)
			end
		end
		settings().Studio.ThemeChanged:Connect(tabs.paint)
		-- Shows a tab's page from its top (the first tab's if that tab is hidden or unknown), and remembers it for
		-- next time.
		function tabs.show(name)
			local b = tabs.buttons[name]
			if not (b and b.Visible) then
				name = tabs.names[1]
			end
			-- (a dropdown left open on the tab going out of sight closes: see pickers.list)
			if tabs.closeList then
				tabs.closeList()
			end
			tabs.current = name
			if tabs.least then
				tabs.least = nil
				tabs.lay()
			end
			for n, page in tabs.pages do
				page.Visible = n == name
			end
			if tabs.fresh then
				tabs.fresh()
			end
			scroll.CanvasPosition = Vector2.new(0, 0)
			tabs.reveal(name)
			tabs.paint()
			plugin:SetSetting("RoadBuilder_PanelTab", name)
			-- (its summary follows other tabs' settings too: the road's lanes give its ring's width)
			if name == "Roundabouts" and tabs.ringSummary then
				tabs.ringSummary()
			end
			-- (the settings of the Bridge Type set, which a template or a road's settings may have changed; the Tunnel
			-- Type's likewise)
			if name == "Bridges" and tabs.bridges then
				tabs.bridges.show()
			end
			if name == "Tunnels" and tabs.tunnels then
				tabs.tunnels.show()
			end
			if name == "Traffic Lights" then
				LightsTab.shown()
			end
		end
		-- what's laid out next goes on this tab's page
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
	local function section(title)
		container = tabs.at
		local f, rows = tabs.folds.add(title)
		add(f)
		container, tabs.rows = rows, rows
		return f
	end
	-- A group of rows in it under a smaller heading of its own, folding likewise: up to the next one, or tabs.ungroup. Returns it.
	local function header(text)
		tabs.ungroup()
		local f, rows = tabs.folds.add(text, true)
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
		local l = newLabel(text, false, C.DimmedText)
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
		return c
	end

	local refreshField = {}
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
	-- (the settings with a field on each tab, by its name: see applyTab)
	tabs.fields = {}
	local function fielded(key: string)
		local name = tabs.at.Name
		tabs.fields[name] = tabs.fields[name] or {}
		table.insert(tabs.fields[name], key)
	end

	-- The material fields' lists, with the Material Preview window showing each material in them, and the Color Picker
	-- window opened by the color fields' swatches (each window made the first time it's wanted): see materialField and
	-- colorField. (One table, for the panel's locals: a function has room for 200.)
	local pickers: any = { preview = {}, color = { h = 0, s = 0, v = 0, rgb = { 0, 0, 0 }, original = { 0, 0, 0 } } }

	-- A field's name in a window of its own: its label without a note in brackets, after the name of the tab being laid
	-- out where that leaves one word (on Road, "Material" is "Road Material").
	function pickers.name(text: string): string
		local name = text:gsub("%s*%b()$", "")
		return if name:find(" ") then name else tabs.at.Name .. " " .. name
	end

	-- The Material Preview window: a material on a sample (a slab, like a piece of road, and a ball) in its field's color.
	-- show(field, name, open) shows material name (built-in, or custom: on its base material, as Materials.paint gives a
	-- part) for field = { key, color, name } (its setting's key, its color setting's, and what it's called), opening the
	-- window with open; changed(key) shows it again when the field's setting or its color changes. (Nothing listens to
	-- the window itself: it's closed with its own X, or with the list that opened it, see materialField.)
	do
		local pv = pickers.preview
		local function make()
			local window = plugin:CreateDockWidgetPluginGui(
				"RoadBuilderMaterialPreview",
				DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, true, 260, 300, 180, 200)
			)
			window.Title = "Material Preview"
			local view = Instance.new("ViewportFrame")
			view.Size = UDim2.new(1, 0, 1, -46)
			view.BorderSizePixel = 0
			theme(view, "BackgroundColor3", C.ViewPortBackground)
			view.Ambient = Color3.fromRGB(140, 140, 140)
			view.LightColor = Color3.fromRGB(255, 255, 255)
			view.LightDirection = Vector3.new(-0.7, -1, -0.3)
			local camera = Instance.new("Camera")
			camera.FieldOfView = 40
			camera.CFrame = CFrame.lookAt(Vector3.new(10, 8.5, 12.5), Vector3.new(0, -0.4, 0))
			camera.Parent = view
			view.CurrentCamera = camera
			pv.sample = {}
			for k, name in { "Slab", "Ball" } do
				local p = Instance.new("Part")
				p.Name = name
				p.Anchored = true
				if k == 1 then
					p.Size = Vector3.new(8, 1, 8)
					p.CFrame = CFrame.new(0, -0.5, 0)
				else
					p.Shape = Enum.PartType.Ball
					p.Size = Vector3.one * 3.5
					p.CFrame = CFrame.new(0.5, 1.75, 0.5)
				end
				p.Parent = view
				pv.sample[k] = p
			end
			view.Parent = window
			-- (below it: the material's name, and what kind it is)
			local strip = Instance.new("Frame")
			strip.AnchorPoint = Vector2.new(0, 1)
			strip.Position = UDim2.fromScale(0, 1)
			strip.Size = UDim2.new(1, 0, 0, 46)
			strip.BorderSizePixel = 0
			theme(strip, "BackgroundColor3", C.MainBackground)
			strip.Parent = window
			pv.label = newLabel("", true)
			pv.kind = newLabel("", false, C.DimmedText)
			for k, l in { pv.label, pv.kind } do
				l.Position = UDim2.fromOffset(8, k * 20 - 16)
				l.Size = UDim2.new(1, -16, 0, 18)
				l.TextWrapped = false
				l.TextTruncate = Enum.TextTruncate.AtEnd
				l.Parent = strip
			end
			pv.window = window
		end
		function pv.show(field: any, name: string, open: boolean?)
			-- (none with the preview windows off: see Config.Previews)
			if not Config.Previews.on then
				return
			end
			if not pv.window then
				if not open then
					return
				end
				make()
			end
			pv.field, pv.name = field, name
			local mat, variant, kind = Materials.builtin(name), "", "Built-in material"
			if not mat then
				for _, v in Materials.custom() do
					if v.Name == name then
						mat, variant = v.BaseMaterial, v.Name
						kind = "Custom material: a MaterialVariant on " .. v.BaseMaterial.Name
						break
					end
				end
			end
			if not mat then
				mat = Materials.builtin(DEFAULTS[field.key])
				kind = "Not found: builds as " .. DEFAULTS[field.key] .. ", the default"
			end
			local color = S[field.color]
			for _, p in pv.sample do
				-- (the material first, as Materials.paint: a custom material only shows on a part in its base material)
				p.Material = mat
				p.MaterialVariant = variant
				p.Color = if type(color) == "table" then toColor(color) else Color3.fromRGB(163, 162, 165)
			end
			pv.window.Title = "Material Preview: " .. field.name
			pv.label.Text = name
			pv.kind.Text = kind
			if open then
				pv.window.Enabled = true
			end
		end
		function pv.changed(key: string)
			local field = pv.field
			if field and (key == field.key or key == field.color) then
				pv.show(field, if key == field.key then S[key] else pv.name)
			end
		end
		-- (the preview windows turned off: closed)
		table.insert(Config.Previews.changed, function(on: boolean)
			if not on and pv.window then
				pv.window.Enabled = false
			end
		end)
	end

	-- A dropdown, for every field picking one of three or more (choices, materials, what to build, templates): button b, a
	-- control in its row (22 tall), shows the value and, clicked, drops a list of how.names() down under the row (the row
	-- growing round it, so the rows below move down), the value (how.get()) highlighted and in sight; clicked again,
	-- another list opened (pickers.close), one picked or another tab shown, it closes. Clicking one picks it:
	-- how.set(name) (not for the value itself: how.again(), if given). Each entry is named its name; optional: how.entry(name),
	-- the entry's text (else the name); how.heading(name), what stands over it where a group of them begins (such a list is long: more of it
	-- shows at once); how.hover(name), told as the mouse passes over one; how.leave(), as it leaves the list;
	-- how.opened(), once it's open; how.closed(), once it's closed again.
	function pickers.list(b: any, how: any)
		local f = b.Parent
		local LINE, MOST = 20, 8
		b.Size = UDim2.new(b.Size.X.Scale, b.Size.X.Offset, 0, 22)
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.TextTruncate = Enum.TextTruncate.AtEnd
		-- (the row's label stays at its top as it grows)
		for _, c in f:GetChildren() do
			if c:IsA("TextLabel") then
				c.Size = UDim2.new(c.Size.X.Scale, c.Size.X.Offset, 0, 22)
			end
		end
		local inset = Instance.new("UIPadding")
		inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 6), UDim.new(0, 20)
		inset.Parent = b
		-- (in the padding on its right)
		local arrow = Instance.new("TextLabel")
		arrow.Name = "Arrow"
		arrow.BackgroundTransparency = 1
		arrow.Position = UDim2.new(1, 4, 0, 0)
		arrow.Size = UDim2.new(0, 12, 1, 0)
		arrow.Font = Enum.Font.SourceSans
		arrow.TextSize = 10
		arrow.Text = "\u{25BC}"
		theme(arrow, "TextColor3", C.DimmedText)
		arrow.Parent = b
		local drop: any = nil
		local function close()
			local was = drop ~= nil
			if drop then
				drop:Destroy()
				drop = nil
			end
			arrow.Text = "\u{25BC}"
			f.Size = UDim2.new(1, 0, 0, 22)
			if pickers.close == close then
				pickers.close = nil
			end
			if was and how.closed then
				how.closed()
			end
		end
		local function open()
			if pickers.close then
				pickers.close()
			end
			local th = settings().Studio.Theme
			local list = how.names()
			local at = table.find(list, how.get())
			-- (which line each is on, from 0, and the headings between them)
			local lines, heads, count = {}, {}, 0
			for i, name in list do
				local text = if how.heading then how.heading(name) else nil
				if text then
					heads[count] = text
					count += 1
				end
				lines[i] = count
				count += 1
			end
			local most = if next(heads) then 12 else MOST
			drop = Instance.new("ScrollingFrame")
			drop.Name = "List"
			-- (under its label, however many lines that takes)
			local under = 24
			for _, c in f:GetChildren() do
				under = if c:IsA("TextLabel") then math.max(under, math.ceil(c.AbsoluteSize.Y) + 2) else under
			end
			drop.Position = UDim2.fromOffset(0, under)
			drop.Size = UDim2.new(1, 0, 0, math.min(count, most) * LINE)
			drop.CanvasSize = UDim2.fromOffset(0, count * LINE)
			drop.ScrollBarThickness = 6
			drop.ScrollingDirection = Enum.ScrollingDirection.Y
			drop.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
			drop.BorderSizePixel = 1
			drop.BackgroundColor3 = th:GetColor(C.InputFieldBackground)
			drop.BorderColor3 = th:GetColor(C.Border)
			for line, text in heads do
				local h = Instance.new("TextLabel")
				h.Name = "Heading"
				h.Position = UDim2.fromOffset(0, line * LINE)
				h.Size = UDim2.new(1, 0, 0, LINE)
				h.BorderSizePixel = 0
				h.Font = Enum.Font.SourceSansBold
				h.TextSize = 14
				h.TextXAlignment = Enum.TextXAlignment.Left
				h.Text = " " .. text
				h.BackgroundColor3 = th:GetColor(C.CategoryItem)
				h.TextColor3 = th:GetColor(C.MainText)
				h.Parent = drop
			end
			for i, name in list do
				local e = Instance.new("TextButton")
				e.Name = name
				e.Position = UDim2.fromOffset(0, lines[i] * LINE)
				e.Size = UDim2.new(1, 0, 0, LINE)
				e.BorderSizePixel = 0
				e.Font = Enum.Font.SourceSans
				e.TextSize = 14
				e.TextXAlignment = Enum.TextXAlignment.Left
				e.TextTruncate = Enum.TextTruncate.AtEnd
				e.Text = if how.entry then how.entry(name) else name
				e.BackgroundColor3 = th:GetColor(if i == at then C.DialogMainButton else C.InputFieldBackground)
				e.TextColor3 = th:GetColor(if i == at then C.DialogMainButtonText else C.MainText)
				local pad = Instance.new("UIPadding")
				pad.PaddingLeft = UDim.new(0, 6)
				pad.Parent = e
				if how.hover then
					e.MouseEnter:Connect(function()
						how.hover(name)
					end)
				end
				e.MouseButton1Click:Connect(function()
					Config.recover()
					close()
					if name ~= how.get() then
						how.set(name)
					elseif how.again then
						how.again()
					end
				end)
				e.Parent = drop
			end
			if how.leave then
				drop.MouseLeave:Connect(function()
					how.leave()
				end)
			end
			drop.Parent = f
			-- (the value in sight, toward the middle where it can be)
			drop.CanvasPosition = Vector2.new(0, math.clamp(((lines[at or 1] or 0) + 1 - most / 2) * LINE, 0, math.max(count - most, 0) * LINE))
			arrow.Text = "\u{25B2}"
			f.Size = UDim2.new(1, 0, 0, under + drop.Size.Y.Offset)
			pickers.close = close
			if how.opened then
				how.opened()
			end
		end
		b.MouseButton1Click:Connect(function()
			Config.recover()
			if drop then
				close()
			else
				open()
			end
		end)
	end
	function tabs.closeList()
		if pickers.close then
			pickers.close()
		end
	end

	-- The Color Picker window, opened by a color field's swatch (see colorField) and kept for whichever was clicked last.
	-- A square of saturation (across) and value (up) in the hue picked on the bar beside it, both dragged on; the color
	-- as HTML (hex) and as R, G and B, typed in; swatches of the new color and the original (as it was when the picker
	-- opened for the field), Revert (to that) and Done. Each kept in step as any one changes, the setting and its field
	-- too (saved as a drag ends, a box is left, on Revert and on Done). open(key, name) opens it for color setting key
	-- (its field called name); changed(key) follows a change made elsewhere (each refreshField). The color is kept as
	-- rgb (whole, 0-255) and h, s, v (0-1) apart, so the hue stays put through greys and black, which have none, and the
	-- saturation through black; key: the setting it's picked for; win: the window's parts.
	do
		local cp = pickers.color
		local win: any = {}
		local function whole(rgb: any): { number }
			local out = {}
			for i = 1, 3 do
				local n = tonumber(rgb[i]) or 0
				out[i] = if n == n then math.clamp(math.round(n), 0, 255) else 0
			end
			return out
		end
		local function same(a: { number }, b: { number }): boolean
			return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
		end
		local function fromHSV(): { number }
			local c = Color3.fromHSV(cp.h, cp.s, cp.v)
			return whole({ c.R * 255, c.G * 255, c.B * 255 })
		end
		-- (from R, G and B: only what they decide changes)
		local function setRGB(rgb: any)
			cp.rgb = whole(rgb)
			if same(cp.rgb, fromHSV()) then
				return
			end
			local h, s, v = Color3.fromRGB(cp.rgb[1], cp.rgb[2], cp.rgb[3]):ToHSV()
			if v > 0 and s > 0 then
				cp.h = h
			end
			if v > 0 then
				cp.s = s
			end
			cp.v = v
		end
		-- the setting takes the color and its field shows it (saved, with commit)
		local function apply(commit: boolean?)
			Config.recover()
			S[cp.key] = table.clone(cp.rgb)
			if commit then
				save()
			end
			refreshField[cp.key]()
		end
		-- Everything shows the color but the box being typed in (left as typed), quietly: their own changes aren't
		-- typing.
		local function paint(typing: any?)
			local rgb = cp.rgb
			cp.quiet = true
			win.square.BackgroundColor3 = Color3.fromHSV(cp.h, 1, 1)
			win.dot.Position = UDim2.fromScale(cp.s, 1 - cp.v)
			win.ring.Color = if cp.v > 0.6 and cp.s < 0.4 then Color3.new(0, 0, 0) else Color3.new(1, 1, 1)
			win.marker.Position = UDim2.fromScale(0.5, cp.h)
			win.new.BackgroundColor3 = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
			win.old.BackgroundColor3 = toColor(cp.original)
			if typing ~= win.hex then
				win.hex.Text = string.format("#%02X%02X%02X", rgb[1], rgb[2], rgb[3])
			end
			for i, box in win.boxes do
				if typing ~= box then
					box.Text = tostring(rgb[i])
				end
			end
			cp.quiet = false
		end
		-- "#RRGGBB" or "#RGB" (the # optional, in either case) as R, G and B; nil if it isn't one
		local function hexColor(text: string): any
			local digits = text:match("^%s*#?(%x+)%s*$")
			if digits and #digits == 3 then
				digits = digits:gsub("%x", "%0%0")
			end
			if not digits or #digits ~= 6 then
				return nil
			end
			return { tonumber(digits:sub(1, 2), 16), tonumber(digits:sub(3, 4), 16), tonumber(digits:sub(5, 6), 16) }
		end
		-- a color typed in a field: "R, G, B" (three numbers with commas or spaces between), or "#RRGGBB"; nil if it's neither
		function cp.read(text: string): any
			if text:find("#") then
				return hexColor(text)
			end
			local out = {}
			for word in text:gmatch("[^%s,;]+") do
				local n = tonumber(word)
				if not n or n ~= n or #out == 3 then
					return nil
				end
				table.insert(out, n)
			end
			return if #out == 3 then whole(out) else nil
		end
		local function make()
			local window = plugin:CreateDockWidgetPluginGui(
				"RoadBuilderColorPicker",
				DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, true, 372, 200, 372, 200)
			)
			window.Title = "Color Picker"
			window.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			win.window = window
			-- (all of it: a drag is followed over it, and ends on leaving it)
			local root = Instance.new("Frame")
			root.Name = "Root"
			root.Size = UDim2.fromScale(1, 1)
			root.BorderSizePixel = 0
			theme(root, "BackgroundColor3", C.MainBackground)
			root.Parent = window
			local function frame(name: string, x: number, y: number, w: number, h: number): any
				local fr = Instance.new("Frame")
				fr.Name = name
				fr.Position = UDim2.fromOffset(x, y)
				fr.Size = UDim2.fromOffset(w, h)
				fr.BorderSizePixel = 1
				theme(fr, "BorderColor3", C.Border)
				fr.Parent = root
				return fr
			end
			-- saturation across and value up: the hue (its background) whitened toward the left, darkened toward the
			-- bottom
			local square = frame("Square", 10, 10, 180, 180)
			for k, fade in { NumberSequence.new(0, 1), NumberSequence.new(1, 0) } do
				local layer = Instance.new("Frame")
				layer.Size = UDim2.fromScale(1, 1)
				layer.BorderSizePixel = 0
				layer.BackgroundColor3 = if k == 1 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
				layer.ZIndex = k
				local gradient = Instance.new("UIGradient")
				gradient.Transparency = fade
				gradient.Rotation = if k == 1 then 0 else 90
				gradient.Parent = layer
				layer.Parent = square
			end
			local dot = Instance.new("Frame")
			dot.Name = "Dot"
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.Size = UDim2.fromOffset(12, 12)
			dot.BackgroundTransparency = 1
			dot.ZIndex = 3
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(1, 0)
			round.Parent = dot
			local ring = Instance.new("UIStroke")
			ring.Thickness = 2
			ring.Parent = dot
			dot.Parent = square
			-- the hues down the bar: red, yellow, green, cyan, blue, magenta and red again
			local bar = frame("Hue", 200, 10, 20, 180)
			bar.BackgroundColor3 = Color3.new(1, 1, 1)
			local keys = {}
			for i = 0, 6 do
				keys[i + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i % 6) / 6, 1, 1))
			end
			local hues = Instance.new("UIGradient")
			hues.Color = ColorSequence.new(keys)
			hues.Rotation = 90
			hues.Parent = bar
			local marker = Instance.new("Frame")
			marker.Name = "Marker"
			marker.AnchorPoint = Vector2.new(0.5, 0.5)
			marker.Size = UDim2.new(1, 6, 0, 4)
			marker.BorderSizePixel = 1
			marker.BackgroundColor3 = Color3.new(1, 1, 1)
			marker.BorderColor3 = Color3.new(0, 0, 0)
			marker.Parent = bar
			win.square, win.dot, win.ring, win.marker = square, dot, ring, marker

			-- Dragging: begun on the square or the bar, followed over the window, ended on letting go or leaving it.
			local function follow(input: any)
				local at = cp.drag
				if not at then
					return
				end
				local size = at.AbsoluteSize
				local x = math.clamp((input.Position.X - at.AbsolutePosition.X) / math.max(size.X, 1), 0, 1)
				local y = math.clamp((input.Position.Y - at.AbsolutePosition.Y) / math.max(size.Y, 1), 0, 1)
				if at == square then
					cp.s, cp.v = x, 1 - y
				else
					cp.h = y
				end
				cp.rgb = fromHSV()
				apply()
				paint()
			end
			local function stop()
				if cp.drag then
					cp.drag = nil
					save()
				end
			end
			for _, g in { square, bar } do
				g.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 then
						cp.drag = g
						follow(input)
					end
				end)
			end
			for _, g in { root, square, bar } do
				g.InputChanged:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseMovement then
						follow(input)
					end
				end)
				g.InputEnded:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 then
						stop()
					end
				end)
			end
			root.MouseLeave:Connect(stop)
			window:GetPropertyChangedSignal("Enabled"):Connect(function()
				if not window.Enabled then
					stop()
				end
			end)

			-- down the right: the swatches, the boxes and the buttons
			local function caption(text: string, y: number)
				local l = newLabel(text)
				l.Position = UDim2.fromOffset(230, y)
				l.Size = UDim2.fromOffset(58, 22)
				l.Parent = root
			end
			caption("New", 10)
			win.new = frame("New", 290, 11, 72, 20)
			caption("Original", 36)
			win.old = frame("Original", 290, 37, 72, 20)
			local function boxAt(name: string, text: string, y: number): any
				caption(text, y)
				local b = Instance.new("TextBox")
				b.Name = name
				b.Position = UDim2.fromOffset(290, y)
				b.Size = UDim2.fromOffset(72, 22)
				b.Font = Enum.Font.SourceSans
				b.TextSize = 14
				b.BorderSizePixel = 1
				b.ClearTextOnFocus = false
				theme(b, "TextColor3", C.MainText)
				theme(b, "BorderColor3", C.Border)
				theme(b, "BackgroundColor3", C.InputFieldBackground)
				b.Parent = root
				return b
			end
			-- typed: the color as soon as it's one (the box typed in left as it is), the box tidied once it's left
			local function typed(b: any, rgb: any)
				if cp.quiet or not rgb then
					return
				end
				rgb = whole(rgb)
				if not same(rgb, cp.rgb) then
					setRGB(rgb)
					apply()
					paint(b)
				end
			end
			local function left()
				save()
				paint()
			end
			local hex = boxAt("Hex", "HTML", 62)
			hex:GetPropertyChangedSignal("Text"):Connect(function()
				typed(hex, hexColor(hex.Text))
			end)
			hex.FocusLost:Connect(left)
			win.hex, win.boxes = hex, {}
			for i, name in { "R", "G", "B" } do
				local b = boxAt(name, name, 62 + 26 * i)
				b:GetPropertyChangedSignal("Text"):Connect(function()
					local n = tonumber(b.Text)
					if n and n == n then
						local rgb = table.clone(cp.rgb)
						rgb[i] = n
						typed(b, rgb)
					end
				end)
				b.FocusLost:Connect(left)
				win.boxes[i] = b
			end
			local function action(text: string, x: number, main: boolean): any
				local b = Instance.new("TextButton")
				b.Name = text
				b.Text = text
				b.Position = UDim2.fromOffset(x, 168)
				b.Size = UDim2.fromOffset(62, 22)
				b.Font = Enum.Font.SourceSansSemibold
				b.TextSize = 14
				b.BorderSizePixel = 1
				theme(b, "BackgroundColor3", if main then C.DialogMainButton else C.Button)
				theme(b, "TextColor3", if main then C.DialogMainButtonText else C.ButtonText)
				theme(b, "BorderColor3", if main then C.DialogMainButton else C.ButtonBorder)
				b.Parent = root
				return b
			end
			action("Revert", 230, false).MouseButton1Click:Connect(function()
				setRGB(cp.original)
				apply(true)
				paint()
			end)
			action("Done", 300, true).MouseButton1Click:Connect(function()
				cp.drag = nil
				save()
				window.Enabled = false
			end)
		end
		function cp.open(key: string, name: string)
			if not win.window then
				make()
			end
			-- (opened again for the field it's open for, it keeps the original)
			if key ~= cp.key or not win.window.Enabled then
				cp.original = whole(S[key])
			end
			cp.key, cp.drag = key, nil
			setRGB(S[key])
			win.window.Title = "Color: " .. name
			win.window.Enabled = true
			paint()
		end
		function cp.changed(key: string)
			if key == cp.key and win.window and not same(whole(S[key]), cp.rgb) then
				setRGB(S[key])
				paint()
			end
		end
		-- (the tab with the fields of `keys` turned off: see Features)
		function cp.close(keys: { string })
			if win.window and table.find(keys, cp.key) then
				win.window.Enabled = false
			end
		end
	end

	-- (each field below first puts back whatever a build Studio stopped has left in force, so it never reads or saves a road's
	-- settings for the panel's: see Config.during)
	-- (per, if given: how much of the setting each 1 typed is, as for a speed: see Speeds. Returns its label)
	local function numberField(text, key, min, max, integer, onChange, per)
		fielded(key)
		local line, label = row(text)
		local box = control(line, "TextBox")
		local function shown(): string
			return if per then string.format("%.5g", S[key] / per()) else tostring(S[key])
		end
		box.Text = shown()
		-- a setting can have a field in two places: each shows what is set in the other
		local others = refreshField[key]
		refreshField[key] = function()
			box.Text = shown()
			if others then
				others()
			end
		end
		box.FocusLost:Connect(function()
			Config.recover()
			local v = tonumber(box.Text)
			if per then
				v = if v and box.Text ~= shown() then v * per() else nil
			end
			-- (a number only: not "nan" or "inf", which tonumber takes and nothing can use or save)
			if v and v == v and v ~= math.huge and v ~= -math.huge then
				local before = S[key]
				S[key] = math.clamp(if integer then math.round(v) else v, min, max)
				save()
				if onChange and S[key] ~= before then
					onChange()
				end
			end
			refreshField[key]()
		end)
		return label
	end

	-- (fix(typed), if given: what the setting is to be, where what's typed isn't right as it is)
	local function textField(text, key, placeholder, fix)
		fielded(key)
		local box = control(row(text), "TextBox")
		box.PlaceholderText = placeholder
		-- (a setting can have a field in two places: each shows what is set in the other)
		local others = refreshField[key]
		refreshField[key] = function()
			box.Text = S[key]
			if others then
				others()
			end
		end
		refreshField[key]()
		box.FocusLost:Connect(function()
			Config.recover()
			local typed = box.Text:match("^%s*(.-)%s*$")
			S[key] = if fix then fix(typed) else typed
			save()
			refreshField[key]()
		end)
	end

	local function toggleField(text, key, onChange)
		fielded(key)
		local b = control(row(text), "TextButton")
		-- (a setting can have a field in two places: each shows what is set in the other)
		local others = refreshField[key]
		refreshField[key] = function()
			b.Text = if S[key] then "On" else "Off"
			if others then
				others()
			end
		end
		refreshField[key]()
		b.MouseButton1Click:Connect(function()
			Config.recover()
			-- (what it shows, turned over)
			S[key] = b.Text ~= "On"
			save()
			refreshField[key]()
			if onChange then
				onChange()
			end
		end)
	end

	-- A choice. Of two (a fixed list): a button showing "< value >", switching to the other when clicked (right click
	-- back, as left: a list would only hide the one other). Of more: a dropdown of the options (see pickers.list), a
	-- bridge setting's (see Config.BRIDGE_KEYS) shown in the Bridge Preview window as the mouse passes over them, a
	-- guardrail's, a barrier type, a line's or a median's in its own preview window (opening the list opens it).
	-- options: the list, or a function giving it (asked each time the list opens, for lists that change: always a
	-- dropdown; a value missing from such a list is kept and shown as missing). onChange(before) is told what it was.
	-- first(name, go): asked before `name` is taken, if given: true, and it isn't till go() is called.
	local function choiceField(text, key, options, onChange, first)
		fielded(key)
		local live = type(options) == "function"
		local function list()
			return if live then options() else options
		end
		if not live and not table.find(options, S[key]) then
			S[key] = DEFAULTS[key]
		end
		local b = control(row(text), "TextButton")
		local switch = not live and #options == 2
		-- (a setting can have a field in two places: each shows what is set in the other)
		local others = refreshField[key]
		refreshField[key] = function()
			local missing = live and not table.find(list(), S[key])
			local shown = S[key] .. (if missing then " (not found)" else "")
			b.Text = if switch then "< " .. shown .. " >" else shown
			if others then
				others()
			end
		end
		local function set(name, sure: boolean?)
			Config.recover()
			if first and not sure and first(name, function()
				set(name, true)
			end) then
				return
			end
			local before = S[key]
			S[key] = name
			save()
			refreshField[key]()
			if onChange then
				onChange(before)
			end
		end
		if switch then
			for step, clicked in { [1] = b.MouseButton1Click, [-1] = b.MouseButton2Click } do
				clicked:Connect(function()
					Config.recover()
					local at = table.find(options, S[key]) or (if step > 0 then 0 else 1)
					set(options[(at + step - 1) % #options + 1])
				end)
			end
			refreshField[key]()
			return
		end
		local how: any = {
			names = list,
			get = function()
				return S[key]
			end,
			set = set,
		}
		-- (a setting a preview window shows each choice pointed at of: a bridge setting's, a guardrail's, a barrier type,
		-- a line's or a median's, opening its list opening that window, and closing it closing the window again where
		-- opening the list opened it and its Show button wasn't pressed since; see SamplePreview)
		local preview = if table.find(Config.BRIDGE_KEYS, key)
			then BridgePreview
			elseif table.find(Config.TUNNEL_KEYS, key) then TunnelPreview
			else nil
		for _, list in { { GuardrailPreview, BarrierPreview, MarkingsPreview, MedianPreview, ParkingPreview, LanePreview, BankPreview,
			RailPreview, CrossingPreview, DrivewayPreview, LightPreview, SignPreview, GroundPreview }, StopPreview.LIST, StreetPreview.LIST } do
			for _, p in list do
				if not preview and table.find(p.KEYS, key) then
					preview = p
				end
			end
		end
		if preview then
			local name = pickers.name(text)
			local openedIt = false
			function how.hover(value)
				preview.show({ [key] = value }, name .. ": " .. value)
			end
			function how.leave()
				preview.show()
			end
			function how.opened()
				openedIt = not preview.isOpen()
				preview.show(nil, nil, true)
			end
			function how.closed()
				if openedIt then
					preview.close()
				end
				openedIt = false
				-- (kept open: the settings again, not the choice last pointed at)
				preview.show()
			end
		end
		pickers.list(b, how)
		refreshField[key]()
	end

	-- A material setting: a dropdown (see pickers.list) of the built-in materials, then every custom material
	-- (MaterialVariant) in MaterialService, each shown in the Material Preview window as the mouse passes over it, in the
	-- matching color setting (see pickers.preview); the window closed with the list where opening the list opened it.
	local function materialField(text, key, builtin)
		fielded(key)
		local b = control(row(text), "TextButton")
		local field = { key = key, color = (key:gsub("Material$", "Color")), name = pickers.name(text) }
		local openedIt = false
		local function names()
			local list = table.clone(builtin)
			for _, name in { DEFAULTS[key], S[key] } do
				if Materials.builtin(name) and not table.find(list, name) then
					table.insert(list, name)
				end
			end
			local custom = {}
			for _, v in Materials.custom() do
				if not table.find(custom, v.Name) then
					table.insert(custom, v.Name)
				end
			end
			table.sort(custom)
			table.move(custom, 1, #custom, #list + 1, list)
			return list
		end
		pickers.list(b, {
			names = names,
			get = function()
				return S[key]
			end,
			set = function(name)
				-- (a custom one taken out of the place since the list opened)
				if not table.find(names(), name) then
					tabs.say("'" .. tostring(name) .. "' isn't in MaterialService any more: pick another material.")
					return
				end
				S[key] = name
				save()
				refreshField[key]()
			end,
			again = function()
				refreshField[key]()
			end,
			-- (the setting takes the plain name)
			entry = function(name)
				return name .. (if Materials.builtin(name) then "" else " (custom)")
			end,
			hover = function(name)
				pickers.preview.show(field, name)
			end,
			leave = function()
				pickers.preview.show(field, S[key])
			end,
			opened = function()
				openedIt = not (pickers.preview.window and pickers.preview.window.Enabled)
				pickers.preview.show(field, S[key], true)
			end,
			closed = function()
				if openedIt and pickers.preview.window then
					pickers.preview.window.Enabled = false
				end
				openedIt = false
				pickers.preview.show(field, S[key])
			end,
		})
		local others = refreshField[key]
		refreshField[key] = function()
			b.Text = S[key] .. (if table.find(names(), S[key]) then "" else " (not found)")
			pickers.preview.changed(key)
			if others then
				others()
			end
		end
		refreshField[key]()
		table.insert(tabs.shows, refreshField[key])
	end

	-- A color setting: typed as R, G, B (or #RRGGBB), or picked in the Color Picker window its swatch opens (see pickers.color).
	local function colorField(text, key)
		fielded(key)
		local f = row(text)
		local box = control(f, "TextBox")
		box.Size = UDim2.new(0.45, -26, 0, 22)
		local swatch = Instance.new("TextButton")
		swatch.Name = "Swatch"
		swatch.Text = ""
		swatch.AutoButtonColor = false
		swatch.Size = UDim2.fromOffset(20, 20)
		swatch.Position = UDim2.new(1, -20, 0, 1)
		theme(swatch, "BorderColor3", C.Border)
		swatch.Parent = f
		local others = refreshField[key]
		local function show()
			local c = S[key]
			box.Text = string.format("%d, %d, %d", math.floor(c[1]), math.floor(c[2]), math.floor(c[3]))
			swatch.BackgroundColor3 = toColor(c)
			if others then
				others()
			end
			-- (the windows showing it follow)
			pickers.color.changed(key)
			pickers.preview.changed(key)
		end
		refreshField[key] = show
		show()
		local name = pickers.name(text)
		swatch.MouseButton1Click:Connect(function()
			pickers.color.open(key, name)
		end)
		box.FocusLost:Connect(function()
			Config.recover()
			local rgb = pickers.color.read(box.Text)
			if rgb then
				S[key] = rgb
				save()
			end
			show()
		end)
	end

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
		b.MouseButton1Click:Connect(function()
			Config.recover()
			-- (a list left open might no longer say what there is)
			tabs.closeList()
			onClick()
		end)
		return add(b)
	end

	local statusLabel = newLabel("Ready.", false, C.DimmedText)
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
				error("Bridges are built under Generated roads: set Road Style (Road tab) to Generated first.", 0)
			end
			using = table.clone(using)
			using.BridgeWhole, using.TunnelWhole = true, false
		end
		if tunnel then
			if not track and using.Style ~= "Generated" then
				error("Tunnels are built round Generated roads: set Road Style (Road tab) to Generated first.", 0)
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
					.. "change Main Span (Bridges tab), or move the road under them.", blocked)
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
		-- (roads meeting with no intersection laid out there, Auto Intersections on for both: see roadJoins)
		local unjoined = 0
		for _, b in built do
			unjoined += tonumber(b.stats.unjoined) or 0
		end
		if unjoined > 0 then
			joined ..= " Roads here meet at too shallow an angle for an intersection (under Min Intersection Angle, Advanced "
				.. "tab), or one bends too sharply right there, so they overlap: have them meet more squarely, any bend further "
				.. "from where they do."
		end
		if (overlaps or 0) > 0 then
			joined ..= string.format(" It crosses (or ends on) %d road(s) with no intersection there, so they overlap and show "
				.. "through one another: turn Auto Intersections (Intersections tab) on for both (a Generated road needs part "
				.. "markings), or move them apart.", overlaps)
		end
		-- (right on top of another road for a good way: that one shows through it)
		if not track and not rampParams and not ring and afresh and not instead and unjoined == 0 then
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
				.. "Road tab): roads that meet keep to one side.", converted, if side == "left" then "right" else "left",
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
				joined ..= string.format(" %s up through it. To keep it off, set Ground Under Roads (Terrain tab) to Keep It Off The Road, and build it again.",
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
		setStatus(string.format("Built %s%d parts: %s.%s%s", if rampParams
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
			if not workspace:FindFirstChild(POINTS_FOLDER) then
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
				setStatus("Preview windows are off: turn Preview Windows on (Advanced tab) to see the " .. name .. ".")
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
			"Gives roads you've built the settings " .. (if long then "under Path and Fine Tuning" elseif keys then "above" else "on this tab")
				.. (if apart then " (but " .. apart.said .. ")" else "") .. (if tracks then ", railway tracks too" else "")
				.. ": select them (any part of each; not ramps or roundabouts) and "
				.. "press it. Everything else stays as each was built; the roads joining them are rebuilt with them. To give what's "
				.. "selected all of the panel's settings at once: Rebuild Selected Roads (current settings), Build tab.",
			"Gives the roads you've selected these settings, rebuilding them."
		)
	end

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
			setStatus(PanelParts.snapNote(snap, index, recs))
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

		-- the plugin's own options for this computer first (how the notes read, the preview windows, updates), then the
		-- presets, what everything is made of (laid out further down: see PieceFields), and Advanced Settings: how the points become a path,
		-- and the fine tuning
		tabs.open("Advanced")
		section("Tabs You Use")
		do
			-- (which tabs there are: see Features; a row each, switched by a click anywhere on it. Not a road setting)
			local rows = {}
			local function paint()
				for name, r in rows do
					local needs = r.tab.needs
					r.button.Visible = needs == nil or Features.on(needs)
					r.shows.Text = if Features.on(name) then "On" else "Off"
				end
			end
			-- (what `fn` changes on the Build tab, as the status says it: which kinds come or go in its list (all: that's plain), and that
			-- it's not on one of those any more)
			local function kinds(fn: () -> (), all: boolean?): string
				local was, building = BuildKinds.names(), tabs.kind
				fn()
				local now, list = BuildKinds.names(), {}
				for _, k in BuildKinds.LIST do
					if (table.find(was, k.kind) == nil) ~= (table.find(now, k.kind) == nil) then
						table.insert(list, BuildKinds.shown(k.kind))
					end
				end
				return (if #list == 0 or all then ""
					else string.format(" %s the Build list: %s.", if #now > #was then "Back in" else "Gone from", table.concat(list, ", ")))
					.. (if tabs.kind ~= building then " Build is on Road again." else "")
			end
			tabs.using = note(
				"Turn off the tabs you don't use: a click on one, and it's gone from the top of the panel. What it adds to the Build list is gone "
					.. "too, and nothing of it is built by itself any more: with Bike Lanes off, say, the roads you build have none. What you've "
					.. "built already stays, and keeps its own settings when you rebuild it with those. Turn a tab on again and everything on it is "
					.. "as you left it. While some are off, More, at the end of the tabs, brings you here. Basics Only leaves Build, Road, Markings, "
					.. "Sidewalks, Intersections and Advanced. Build and Advanced are always there. Level Crossings and Wires / Signals go with "
					.. "Rails, and AI Cars with AI Traffic. Kept for this computer, like Preview Windows (no road keeps it, and Reset All Settings "
					.. "leaves it).",
				"Click the tabs you don't use: they're off then. What you've built stays."
			)
			button("Turn All Tabs On", function()
				Features.only(nil)
				setStatus("Every tab is on again, as you left it.")
			end)
			button("Basics Only", function()
				tabs.least = nil
				local said = kinds(function()
					Features.only(Features.BASICS)
				end, true)
				setStatus("Only the basic tabs are on now." .. said .. " What you've built stays. To turn others on again, press More, at the end of the "
					.. "tabs.")
			end)
			for _, t in Features.LIST do
				local b = Instance.new("TextButton")
				b.Name, b.Text = t.name, ""
				b.AutoButtonColor, b.BackgroundTransparency = false, 1
				b.Size = UDim2.new(1, 0, 0, 22)
				local l = newLabel(t.name)
				l.Size = UDim2.new(0.55, -6, 1, 0)
				l.Parent = b
				local shows = control(b, "TextButton")
				rows[t.name] = { button = b, shows = shows, tab = t }
				add(b)
				local function switch()
					local on = not Features.on(t.name)
					tabs.least = tabs.bar.Size.Y.Offset
					local listed = kinds(function()
						Features.set(t.name, on)
					end)
					setStatus(if on
						then string.format("The %s tab is on again, as you left it.%s%s", t.name, listed, if tabs.buttons[t.name].Visible then ""
							else " It shows while Road Style (Road tab) is Generated.")
						else string.format("The %s tab is off.%s %s. To turn it on again, press More, at the end of the tabs.", t.name, listed,
							if t.stays then "Its settings stay as they are" else "What you've built stays"))
				end
				b.MouseButton1Click:Connect(switch)
				shows.MouseButton1Click:Connect(switch)
			end
			paint()
			table.insert(Features.changed, paint)
		end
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
					.. "when the panel opens (at most every 6 hours) it asks GitHub (api.github.com) for the latest release, "
					.. "and while that's newer than this copy (" .. Config.VERSION_NAME .. ") a banner slides up at the bottom "
					.. "of the panel to say so. Its Download Update gets it and opens a save window: save it in your Plugins "
					.. "folder (on Windows, type %LOCALAPPDATA%\\Roblox\\Plugins as the file name and press Enter) as Roblox "
					.. "XML Model Files (*.rbxmx), in place of this copy's file, then restart Studio; its Details show how to "
					.. "get it by hand, and × hides it until a newer version. Nothing but the requests is sent. "
					.. "Studio may ask whether Road Builder may reach GitHub (and, downloading, write scripts): allow it "
					.. "(Plugins tab > Manage Plugins changes it later). Check For Updates Now looks at once. Kept for this "
					.. "computer, like Preview Windows.",
				"Tells you when a newer Road Builder is out, and gets it (it asks GitHub: allow api.github.com)."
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
					setStatus("Reset All Settings puts every setting on every tab back to its default: press it again to do it.")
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
		note("Reset All Settings: every setting on every tab back to its default (press it twice). Roads built already "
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
			"An emergency lane's own surface sits its lift above the road. Line Fold Gap: a line crossing the fold "
				.. "of a piece laid as triangles, or a dash across a crest or dip, bends with the road where it would "
				.. "sit further off than this. (How thick markings are: Markings tab.)",
			"How far above the road an emergency lane's surface sits, and how closely lines follow bends in its height."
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
			"Placed points shown as bars (Show Placed Points As, Build tab) are Placed Point Bar Height thick and Placed Point Bar Depth "
				.. "along the road. Arrow Texture ID: an image of your own for the arrows on them (Lane Arrows On Points, Build tab) and "
				.. "on traffic nodes (AI Traffic tab), drawn pointing up. It shows in its own colors, so make it dark: the points' bars "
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
				error("Select at least 2 parts, or a Model/Folder containing them.", 0)
			end
			return positions(parts)
		end

		local function placedPoints(): (any, any)
			local folder: any = workspace:FindFirstChild(POINTS_FOLDER)
			local pts: { any } = if folder then positions(sortedParts(folder)) else {}
			if #pts < 2 then
				error("Place at least 2 points first.", 0)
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
						made = if now.bridge then "the bridge as the Bridges tab has it" else "the tunnel as the Tunnels tab has it"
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
				.. "(Advanced tab). To use an image of your own, put its ID in Arrow Texture ID there.",
			"An arrow on every lane of the points you place, showing which way its traffic will go."
		)

		button("Rebuild Last Road (current settings)", function()
			run(function()
				if not lastBuild then
					error("Nothing has been built this session: select a road and press Rebuild Selected Roads (current settings) "
						.. "instead.", 0)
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
					error(string.format("The %s tab is off: turn it on first (Advanced tab, Tabs You Use).", own), 0)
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
					error("That's a roundabout: its own settings are on the Roundabouts tab. Select a road or a ramp instead.", 0)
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
						.. " tabs; the Height Offset and the rest of Advanced stay as they were): set Build to "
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

	tabs.open("Road")
	choiceField("Road Style", "Style", STYLES, function()
		updateStyle()
		updatePoints()
	end)
	note(
		"Generated: built from parts, with the settings on these tabs. Model Template: a template model swept along "
			.. "the path (the tabs only generated roads use are hidden then). Insert Example Road Template puts a working "
			.. "one (a street, a divided road or a highway, as picked) in the Workspace, its parts labelled with what each "
			.. "does, to look at or copy.",
		"Generated: built from these tabs' settings. Model Template: a model swept along the path."
	)
	choiceField("Drive On", "DriveOn", DRIVE_SIDES)
	note(
		"Drive On: the side traffic keeps to. Right, as in the US; Left, as in the UK, Japan or Australia: roads are "
			.. "built as the mirror image of the same roads driving on the right, so what traffic decides swaps sides: which "
			.. "way a two-way road's lanes run, which turns cross traffic (see Turn Lanes, Intersections tab), the side ramps "
			.. "leave and join on, the way round a roundabout, a one-way road's Left Edge Line (on its right). What you put "
			.. "on a side stays there (sidewalks, barriers, emergency lanes, bike lanes), and template roads and custom "
			.. "bridges come out as you made them. Roads that meet keep to one side: building one rebuilds those it meets "
			.. "for its side."
			-- (a copy from the Creator Store can't upload the image it makes: see Config.CLOUD_PLUGIN)
			.. (if CLOUD_PLUGIN then "" else " Texture markings need an image made for each side (Create Marking Texture)."),
		"Right, or Left as in the UK, Japan or Australia: roads built as the mirror image."
	)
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
			.. "window (unless Preview Windows is off, Advanced tab), on a sample in the matching Color; click it to pick it. "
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
				.. "(Markings tab) and turn Road Uses Custom Mesh off (Advanced tab). Until then its curves lie level.")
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
			.. "(Level Crossings tab).",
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
			.. "Bend, Advanced tab, for fewer).",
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

	tabs.open("Markings")
	table.insert(generatedSections, section("Markings"))
	choiceField("Markings As", "MarkingStyle", MARKING_STYLES)
	toggleField("Two-Way", "TwoWay")
	numberField("Lanes Per Direction", "LanesPerDirection", 1, 16, true)
	choiceField("Center Line", "CenterLine", CENTER_STYLES)
	colorField("Center Color", "CenterColor")
	note(
		"Center Line (two-way): Dashed or Solid, one line; Double, two solid lines side by side; Solid | Dashed and "
			.. "Dashed | Solid, two lines with one of them dashed (left | right as you look along the road from its first "
			.. "point; traffic on the dashed line's side may pass); Double Double, two double solid lines with a narrow painted "
			.. "median between them (on a road with a Painted, Raised, Grass or Open median, each of its lines doubled "
			.. "instead). Otherwise a median's lines (see Median) stand in for the center line.",
		"A two-way road's center line: dashed, solid, double, one of each, double double or none."
	)
	choiceField("Lane Lines", "LaneLines", LANE_STYLES)
	toggleField("Edge Lines", "EdgeLines")
	choiceField("Left Edge Line (one-way)", "OneWayLeftEdge", { "Center Color", "Line Color" })
	numberField("Edge Line Inset", "EdgeInset", 0, 1024)
	numberField("Line Width", "LineWidth", 0.05, 10)
	numberField("Center Line Width", "CenterLineWidth", 0, 10)
	numberField("Lane Line Width", "LaneLineWidth", 0, 10)
	numberField("Edge Line Width", "EdgeLineWidth", 0, 10)
	note(
		"How thick the lines are, in studs. Line Width is for every line. Center, Lane and Edge Line Width give one kind of line "
			.. "a width of its own; at 0 (the default) it's as wide as Line Width. Center: a two-way road's center line, each of "
			.. "the two of a Double one (the wider they are, the further apart), and the lines of a median or of a turn lane down "
			.. "the middle (Median tab). Lane: the lines between lanes going the same way, and those beside added turn lanes, bus "
			.. "lanes and HOV lanes. Edge: the lines along both edges of the road, of ramps and of roundabouts, and round a slip "
			.. "lane's painted island. A bike lane's own lines and parking stalls' are always as wide as Line Width.",
		"How thick each kind of line is, in studs (0: as Line Width)."
	)
	numberField("Dash Length", "DashLength", 0.5, 500)
	numberField("Gap Length", "GapLength", 0.5, 500)
	colorField("Line Color", "MarkingColor")
	materialField("Line Material", "MarkingMaterial", MARK_MATERIALS)
	numberField("Marking Thickness", "MarkThickness", 0.02, 2)
	numberField("Marking Height Above Road", "MarkLift", 0.005, 1)
	note(
		"Line Width: how thick the lines are, seen from above (stop lines have a width of their own: Intersections tab). Marking Thickness: how "
			.. "thick the paint itself is. Lines, arrows and crosswalks are boxes that thick, whose tops sit Marking Height Above Road over the "
			.. "road, no further than they're thick (the rest reaches into it).",
		"Line Width: how thick lines are from above. Marking Thickness and Height: how much they stand out from the side."
	)
	previewButton("Markings Preview", MarkingsPreview)
	note(
		"Markings Preview: a window showing a sample road's lines as these settings paint them (along a straight road 120 "
			.. "studs long, its lanes and median as set, nothing beside it; as parts, whatever Markings As says), kept up "
			.. "to date as they change. Pointing at a choice in Center Line or Lane Lines shows that one instead; opening "
			.. "either list opens the window. Drag in it to turn it, scroll to zoom. Preview Windows (Advanced tab) turns it "
			.. "off on a computer whose graphics struggle with it.",
		"A 3D preview of the lines; point at a Center Line or Lane Lines choice to see it."
	)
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
	note(
		"One-way roads (Two-Way off): every lane runs the way the road was placed, the left edge line in Left Edge Line's "
			.. "color (the Center Color: yellow, as on a divided road). To split a two-way road into two one-way roads, "
			.. "build each one from its end: a first (or last) point placed on one half of that end snaps onto it, and the "
			.. "road carries that half's lanes on (or into them), running the way they do (turned round if placed the "
			.. "other way), no wider there than that half and with no sidewalk on the side toward the other half. Its lines "
			.. "bend over to meet the two-way road's, whose center line parts in two for their left edge lines. Build the "
			.. "two-way road first.",
		"One-way: every lane runs the way the points were placed. Split two-way roads from an end."
	)
	note(if CLOUD_PLUGIN
		then "Texture markings add no parts for the lines along the road: each road piece gets one Texture, the image whose "
			.. "ID is in Marking Texture ID: one tile = full road width x one Dash + Gap length, centered and symmetric. "
			.. "Parking stalls' lines, and transit and HOV lanes' words and diamonds, stay parts."
		else "Texture markings add no parts for the lines along the road: each road piece gets one Texture. The image is "
			.. "generated from these settings "
			.. "and uploaded to your Roblox account once per combination (reused after that; at Roblox's upload limit it "
			.. "waits and tries again, as Generated Mesh does). Your own image also works: "
			.. "one tile = full road width x one Dash + Gap length, centered and symmetric. With Bike Lanes In Texture (Bike "
			.. "Lanes tab), bike lanes are painted in too, their symbols in a second image made with it. Parking stalls' "
			.. "lines, and transit and HOV lanes' words and diamonds, stay parts. Only if you give "
			.. "these roads to other people: with Asset Privacy on (Creator Dashboard settings) images upload Restricted "
			.. "and show only in your own games until you set them to Open Use or grant permission (the image's "
			.. "Permissions page in the Creator Dashboard).",
		if CLOUD_PLUGIN
			then "Texture: no parts for the lines, using the image in Marking Texture ID."
			else "Texture: no parts for the lines; Create Marking Texture makes the image (or use your own ID).")
	toggleField("Markings Can Collide", "MarkingsCollide")
	note(
		"Off (the default): marking parts (lines, crosswalks, stop and yield lines, arrows, bike lane paint and symbols, an "
			.. "emergency lane's own surface) don't collide and raycasts pass through them, so nothing bumps over them: "
			.. "characters and vehicles ride on the road under them. On: they collide like the road (and raycasts hit them). "
			.. "The stock template roads' markings follow it too.",
		"Off: markings never collide, so nothing bumps over them. On: they collide like the road."
	)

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
			.. "(three quarters of a crosswalk's width) paved in the Sidewalks tab's look, the crosswalk crossing the road "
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
			.. "scroll to zoom. Preview Windows (Advanced tab) turns it off on a computer whose graphics struggle with it.",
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
			.. "turn it, scroll to zoom. Preview Windows (Advanced tab) turns it off on a computer whose graphics struggle "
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
			.. "to turn it, scroll to zoom. Preview Windows (Advanced tab) turns it off on a computer whose graphics "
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

	tabs.open("Intersections")
	-- (for both styles: template roads meet roads too)
	section("Intersections")
	toggleField("Auto Intersections", "AutoIntersections")
	numberField("Join Within (studs)", "JoinDistance", 0, 100)
	numberField("Corner Radius", "CornerRadius", 0.5, 200)
	numberField("Corner Segments", "CornerSegments", 1, 12, true)
	note(
		"Roads built with this plugin (Generated roads with part markings, and Model Template roads; Auto Intersections "
			.. "on in both) join where they cross with their surfaces within Join Within studs of each other in height, or "
			.. "where one ends within that of the other (a T: the ending road is carried on or cut back to meet it). Roads "
			.. "further apart in height just pass over one another. The wider road (at a T, the one running through) "
			.. "carries on; the other stops at its edge, flush with it. Lines stop at the junction, edge lines, barriers, "
			.. "sidewalks and emergency lanes open over its mouth, and the corners round off (Corner Radius, in Corner "
			.. "Segments pieces: of the two, those of the one built with the panel's settings last) with the sidewalks "
			.. "following them (and an edge barrier, where both roads have one there): "
			.. "with a sidewalk round it, a corner is at least 2 studs rounder than the sidewalk is wide, so the sidewalk "
			.. "can follow it (where one has to be made smaller to fit, the two roads' sidewalks meet at a sharp corner "
			.. "instead). "
			.. "A template road's deck (its road surface: the parts "
			.. "level with its widest near its pivot) is what roads meet: stopping at another road, everything on its deck "
			.. "runs on to that road's edge and what lies beyond its deck (a verge, a sidewalk) follows the corners round; "
			.. "carrying on, it opens what lies beyond its deck and by its edges over the mouth and what lies in its middle "
			.. "(lines, a median, a barrier: the deck filled in under them) across the junction, and leaves out what repeats "
			.. "along it there. Template roads keep level across a junction: where the road they stop at climbs along its "
			.. "edge, they meet it a little out of level. Building or moving a road rebuilds the roads it meets (or met). A "
			.. "road crossing itself (or ending on its own side) meets itself the same way, the pass that comes first "
			.. "carrying on. Where three or more roads cross at one spot (the narrower ones crossing one another inside the "
			.. "widest), they make one intersection: the widest carries on and each of the others stops at it, clear of the "
			.. "others, with a curb return between neighbors. Roads crossing one another just outside it are separate "
			.. "intersections, too close together to lay out cleanly (the status says so): move them so they cross inside "
			.. "it, or apart. A road that crosses another with no intersection (Auto Intersections off for one) overlaps "
			.. "it: the status says so.",
		"Roads crossing at about the same height join at an intersection, its corners rounded."
	)
	table.insert(generatedSections, section("Stop Lines & Crosswalks"))
	choiceField("Stop Lines", "StopLines", STOP_LINE_MODES)
	numberField("Stop Line Width", "StopLineWidth", 0.2, 20)
	numberField("Stop Line Gap", "StopLineGap", 0, 50)
	choiceField("Crosswalks", "Crosswalks", CROSSWALK_MODES)
	choiceField("Crosswalk Style", "CrosswalkStyle", CROSSWALK_STYLES)
	choiceField("Crosswalk Path", "CrosswalkPath", Config.CROSSWALK_PATHS)
	choiceField("Stripe Direction", "StripeDirection", Config.STRIPE_DIRECTIONS)
	toggleField("Diagonal Crosswalks", "DiagonalCrosswalks")
	numberField("Crosswalk Width", "CrosswalkWidth", 1, 100)
	numberField("Crosswalk Stripe Width", "StripeWidth", 0.2, 20)
	numberField("Crosswalk Stripe Gap", "StripeGap", 0.2, 20)
	note(
		"Stop lines: on every approach, the minor road's only, or none. Crosswalks: Zebra stripes or two Lines, Where "
			.. "Sidewalks are on either road (or a template road's verge), Always or Never. Generated roads only. Each road's "
			.. "settings count for its own sides of an intersection: to have crosswalks on every side, select both roads and press "
			.. "Apply Intersection Settings To Selected Roads. Crosswalk "
			.. "Path, Straight Across: a road's crosswalk and stop line lie square across it, the crosswalk curb to curb "
			.. "just past both corners' curb returns (sidewalk to sidewalk, even where turn lanes or a slanting road move a "
			.. "corner out; into a roundabout, Crosswalk Setback back from the ring). Follow Intersection: they lie along "
			.. "the edge of the road it meets instead, as that road's bike lane runs where it's carried across the mouth, "
			.. "slanting where the roads meet at a slant and curving round a bend in it (round a roundabout's ring, the "
			.. "yield line too), still clear of the curb returns; and those a road lays across itself either side of a side "
			.. "road lie along that road's edge, at its slant (straight across where a slip lane's island lies at that "
			.. "corner, or where it widens into added turn lanes there; where the roads meeting it either side run at "
			.. "different angles, as a road bending as it crosses, straight from the corner on one side to the corner on "
			.. "the other). Corner To Corner: as Follow Intersection, but at "
			.. "the intersection itself, each crosswalk from one corner to the next in line with the sidewalks along the "
			.. "road it crosses, each corner's own ramp serving both crosswalks there (round a roundabout, or a slip lane's "
			.. "island, as Follow Intersection). Where roads with different Crosswalk Paths meet, their intersection takes "
			.. "the most elaborate (Corner To Corner, then Follow Intersection, then Straight Across), so its crosswalks "
			.. "lie alike all round it. Stripe Direction: where a Zebra crosswalk lies at "
			.. "a slant, its stripes Square To Crosswalk (each straight across it, from one side to the other) or Along "
			.. "Traffic (each along the road it crosses, slanting across it). Diagonal Crosswalks (the road running "
			.. "through's): where roads join it on both sides, crosswalks across the intersection too, from each corner's "
			.. "ramp (Detailed sidewalks lay one at every corner for them) to the opposite one, as far as they lie clear of "
			.. "the other crosswalks and stop lines (Corner To Corner: from where those meet at each corner).",
		"Each road's settings are for its own sides of an intersection: for crosswalks on every side, select both roads."
	)
	toggleField("Raised Crosswalks", "RaisedCrosswalks")
	numberField("Raised Crosswalk Ramps (length)", "RaisedRamp", 0.5, 100)
	choiceField("Raised Crosswalk Surface", "RaisedLook", Config.STREET.LOOKS)
	materialField("Raised Crosswalk Material", "RaisedMaterial", MATERIALS)
	colorField("Raised Crosswalk Color", "RaisedColor")
	note(
		"Raised Crosswalks (off by default): the crosswalks at a road's intersections (and where it comes into a roundabout) lie flat "
			.. "on top at the sidewalk's height, traffic going over each by a ramp either side, Raised Crosswalk Ramps long; the stop line "
			.. "moves back for it, and the sidewalks need no ramps down. Raised Crosswalk Surface: the road's own, or a material and color "
			.. "of its own. Those landing on a slip lane's island stay on the road, as does the other one across that road there, and so do "
			.. "diagonal ones. For a crosswalk anywhere else along a road: Street Features tab.",
		"Raises the crosswalks at intersections to the sidewalk's height, with a ramp either side for traffic."
	)
	choiceField("Guide Lines", "GuideLines", { "None", "Turns", "Turns And Straight" })
	note(
		"Dashed lines through an intersection showing each lane its way across. Turns: from turn lanes (Turn Lanes, below: "
			.. "one or more, added or existing), from the lines between them and between them and a lane beside them, "
			.. "curving into the lanes they turn into, both for a road stopping there and the road running through. Turns "
			.. "And Straight: the lines between lanes going straight on are carried across too. None by default. Each "
			.. "road's own setting marks the ways in along it.",
		"Dashed lines guiding turning (or all) lanes through intersections. None by default."
	)

	-- Turn lanes, one approach at a time: the way into an intersection along one road, picked by clicking that road just
	-- before it (stored with the road: rec.turns[junction key .. "+" / "-"], see roadJoins).
	table.insert(generatedSections, section("Turn Lanes"))
	do
		local SLIP_ISLANDS = { "Raised Curb", "Painted" }
		local picked: any = nil
		local PICK = "Pick Approach (click a road before an intersection)"
		local pick: any = nil
		local function pickApproach(hit: any)
			-- (none, should this one fail)
			picked = nil
			local m: any = hit.Instance and hit.Instance:FindFirstAncestorWhichIsA("Model")
			while m and not m:GetAttribute(ID_ATTR) do
				m = m:FindFirstAncestorWhichIsA("Model")
			end
			local recs = storedRoads()
			Connect.resolve(recs)
			local id = nil
			for rid, r in recs do
				if m and r.model == m then
					id = rid
				end
			end
			if not id or recs[id].ramp then
				error("Click a road built with this plugin, on the way into an intersection.", 0)
			elseif recs[id].roundabout then
				error("That's a roundabout's ring: traffic on it keeps going. Click the road coming in to it instead.", 0)
			end
			local ctxOf: any = contextsFor(recs, true)
			local ctx = ctxOf(id)
			if not ctx or ctx.template then
				error("Turn lanes need a Generated road with part markings.", 0)
			end
			local s = ctx.hp.project(hit.Position).s
			local best, key = PanelParts.approach(id, recs, ctxOf, ctx, s)
			if not best then
				error("No intersection ahead on that road near there: click the road just before one.", 0)
			end
			-- its turn lanes, to change (one with none yet keeps the fields as they are, for Apply to give it); where roads
			-- stop at this one at one spot, the way along it there has one set, kept under any of their junctions' keys (the
			-- first by key that has one: see roadJoins' adjust), the others cleared when they're set
			local turn = recs[id].turns and recs[id].turns[key]
			local others = {}
			local hubKeys = if best.as == best.ap.major then best.ap.j.hubKeys else nil
			if hubKeys then
				local sign = if best.dir > 0 then "+" else "-"
				local used = nil
				for _, k in hubKeys do
					local t = recs[id].turns and recs[id].turns[k .. sign]
					if type(t) == "table" and not used then
						used = t
					end
					if k .. sign ~= key then
						table.insert(others, k .. sign)
					end
				end
				turn = used
			end
			-- (a one-way road, turned round since it had turn lanes the other way there: they go too when these are set)
			if recs[id].settings.TwoWay == false then
				table.insert(others, string.sub(key, 1, -2) .. (if string.sub(key, -1) == "+" then "-" else "+"))
			end
			if type(turn) == "table" then
				S.TurnLeft, S.TurnRight = tonumber(turn.left) or 0, tonumber(turn.right) or 0
				S.TurnArrows, S.TurnLength = turn.arrows == true, tonumber(turn.length) or DEFAULTS.TurnLength
				S.TurnStyle = if turn.style == "Added Lanes" then "Added Lanes" else "Existing Lanes"
				S.TurnBikeDesign = if table.find(Plan2.BIKE_DESIGNS, turn.bike) then turn.bike else "Conventional"
				S.TurnSlip, S.TurnNoRed = turn.slip == true, turn.noRed == true
				S.TurnSlipRadius = math.max(tonumber(turn.slipRadius) or 0, 0)
				if S.TurnSlip then
					local island = turn.island or recs[id].settings.SlipIsland
					S.SlipIsland = if table.find(SLIP_ISLANDS, island) then island else DEFAULTS.SlipIsland
				end
				for _, k in { "TurnLeft", "TurnRight", "TurnArrows", "TurnLength", "TurnStyle", "TurnBikeDesign", "TurnSlip", "TurnSlipRadius",
					"SlipIsland", "TurnNoRed" } do
					if refreshField[k] then
						refreshField[k]()
					end
				end
				save()
			end
			picked = { id = id, key = key, model = recs[id].model, others = others }
			Selection:Set({ recs[id].model })
			setStatus(if type(turn) == "table"
				then "Picked the way into that intersection along the selected road: its turn lanes are below. Change them and "
					.. "press Apply."
				else "Picked the way into that intersection along the selected road (no turn lanes there yet): set them below "
					.. "and press Apply.")
		end
		-- (till one is picked: a click on anything else says what's wrong with it, and it goes on)
		tabs.modes.approach = {
			click = function(hit: any)
				pickApproach(hit)
				setPlacing(nil)
			end,
			ended = function()
				pick.Text = PICK
			end,
		}
		pick = button(PICK, function()
			if placing == "approach" then
				setPlacing(nil)
				setStatus("Stopped picking.")
				return
			end
			setPlacing("approach")
			pick.Text = "Stop Picking"
			setStatus("Click a road just before an intersection, on the side traffic comes in from.")
		end)
		numberField("Left Turn Lanes", "TurnLeft", 0, 8, true)
		numberField("Right Turn Lanes", "TurnRight", 0, 8, true)
		numberField("Turn Lane Length", "TurnLength", 5, 2000)
		choiceField("Turn Lane Style", "TurnStyle", { "Existing Lanes", "Added Lanes" })
		toggleField("Turn Arrows", "TurnArrows")
		choiceField("Bike Lane Design", "TurnBikeDesign", Plan2.BIKE_DESIGNS)
		toggleField("Slip Lane", "TurnSlip")
		numberField("Slip Lane Radius (0 = auto)", "TurnSlipRadius", 0, 2000)
		choiceField("Slip Lane Island", "SlipIsland", SLIP_ISLANDS)
		toggleField("No Turn On Red", "TurnNoRed")
		button("Apply Turn Lanes To Picked Approach", function()
			run(function()
				if not (picked and picked.model and picked.model.Parent) then
					error("Pick an approach first: press Pick Approach, then click a road before an intersection.", 0)
				end
				local rec = readRoad(picked.model)
				if not rec then
					error("That road's data is gone: pick the approach again.", 0)
				end
				local turns = table.clone(rec.turns or {})
				for _, k in picked.others or {} do
					turns[k] = nil
				end
				local design = S.TurnBikeDesign ~= "Conventional" or S.TurnSlip
				if S.TurnLeft + S.TurnRight > 0 or design or S.TurnNoRed then
					turns[picked.key] = {
						left = S.TurnLeft, right = S.TurnRight, arrows = S.TurnArrows, length = S.TurnLength, style = S.TurnStyle,
						bike = if S.TurnBikeDesign ~= "Conventional" then S.TurnBikeDesign else nil,
						slip = if S.TurnSlip then true else nil,
						slipRadius = if S.TurnSlip and S.TurnSlipRadius > 0 then S.TurnSlipRadius else nil,
						island = if S.TurnSlip then S.SlipIsland else nil, noRed = if S.TurnNoRed then true else nil,
					}
				else
					turns[picked.key] = nil
				end
				picked.model = build(rec.points, {
					id = rec.id, model = picked.model, pivot = rec.pivot, settings = rec.settings, turns = turns,
				})
				local msg = if S.TurnLeft + S.TurnRight > 0
					then string.format("Turn lanes set: %d left, %d right (%s) over %g studs before the stop line.", S.TurnLeft,
						S.TurnRight, string.lower(S.TurnStyle), S.TurnLength)
					elseif design or S.TurnNoRed then "No turn lanes on that approach."
					else "Turn lanes removed from that approach."
				if design then
					msg ..= string.format(" Bike lane: %s%s.", S.TurnBikeDesign,
						if S.TurnSlip then "; a slip lane at its " .. (if rec.settings.DriveOn == "Left" then "left" else "right") .. " corner"
							else "")
				end
				if S.TurnNoRed then
					msg ..= " No turn on red there: AI cars wait for green."
				end
				-- (the approach as built, and the road running through's there: see roadJoins; and its turn lanes as laid,
				-- for how its slip lane came out, see junctionApproaches)
				local found, through, laidTurn = nil, nil, nil
				if (S.TurnLeft + S.TurnRight > 0 and S.TurnStyle == "Added Lanes") or S.TurnSlip then
					local recs = storedRoads()
					Connect.resolve(recs)
					local ctxOf: any = contextsFor(recs, true)
					local joins: any = if recs[picked.id] then roadJoins(picked.id, recs, ctxOf, {}) else { cuts = {}, mouths = {} }
					for _, ap in joins.cuts do
						local k = ap.j.keys and ap.j.keys[ap.minor.rec.id]
						if k and k .. (if ap.dirIn > 0 then "+" else "-") == picked.key then
							found = ap
							laidTurn = ap.j.turn and ap.j.turn[ap.minor.rec.id] and ap.j.turn[ap.minor.rec.id][ap.dirIn]
						end
					end
					-- (on the road running through the intersection: see majorBays)
					for _, ap in joins.mouths do
						local k = ap.j.keys and ap.j.keys[ap.major.rec.id]
						for _, dir in { 1, -1 } do
							if k and k .. (if dir > 0 then "+" else "-") == picked.key then
								through = { bay = ap.j.majorBay and ap.j.majorBay[dir], note = ap.j.majorNote and ap.j.majorNote[dir] or {} }
								laidTurn = ap.j.turn and ap.j.turn[ap.major.rec.id] and ap.j.turn[ap.major.rec.id][dir]
							end
						end
					end
				end
				-- (a slip lane with a road bending round into the corner soon after it, or no room for its island: smaller
				-- to fit, or none, its turn lanes then laid as if none were asked for)
				local dropped, shrunk = laidTurn and laidTurn.slipDropped, laidTurn and laidTurn.slipShrunk
				if S.TurnSlip and dropped then
					msg ..= if dropped.why == "bend"
						then " No room for the slip lane's island: a road bends round into its corner soon after the "
							.. "intersection, where its curb would go, so it's a plain corner (the turn lanes as without one). "
							.. "Straighten the roads there, or narrow their lanes."
						else " No room for the slip lane's island at that corner, so it's a plain corner (the turn lanes as "
							.. "without one)."
				elseif S.TurnSlip and shrunk then
					msg ..= " Its slip lane's curb return is smaller, to fit: a road bends round into its corner soon after "
						.. "the intersection."
				end
				if S.TurnLeft + S.TurnRight > 0 and S.TurnStyle == "Added Lanes" then
					-- (how the added lanes came out: see junctionApproaches, and PanelParts.bayNote; or the slip lane taking the
					-- road they'd need, where a plain corner there would leave room for them: the window asks which gives way,
					-- see turnConflicts)
					local function slipTakes(note: any): string
						return string.format(" Not enough road for both these added lanes and the slip lane: it leaves only "
							.. "%.0f studs for them (even shortened as far as they go they need %.0f), but with a plain corner "
							.. "there instead they'd fit, %.0f studs long. For now its own lanes turn there: the window that "
							.. "opened asks which gives way.", note.run, note.least, note.slip.length)
					end
					if through then
						local note = through.note
						if through.bay then
							if note.short then
								msg ..= PanelParts.bayNote(note, through.bay.length, through.bay.ratio)
							end
							if note.noRoad then
								msg ..= " Only on the side a road leaves from: there's no road on the other side to turn into."
							end
						elseif note.slip then
							msg ..= slipTakes(note)
						elseif note.run then
							msg ..= string.format(" No room to add lanes: %s, and even shortened as far as they go they need %.0f "
								.. "(%.0f at full length), so its own lanes turn there. Lengthen the road there, or add fewer lanes.",
								PanelParts.bayNote(note), note.least, note.wanted)
						elseif note.noRoad then
							msg ..= " No lanes added: there's no road on that side to turn into, so its own lanes turn there."
						else
							msg ..= " No lanes added: the road must be level (without sharp bends) where they'd go, so its own "
								.. "lanes turn there."
						end
					elseif not found then
						msg ..= " That approach isn't at an intersection any more: pick it again."
					elseif not found.bay then
						local note = found.bayNote
						msg ..= if note and note.slip
							then slipTakes(note)
							elseif note and note.run < note.least
							then string.format(" No room to add lanes: %s, and even shortened as far as they go they need %.0f "
								.. "(%.0f at full length), so its own lanes turn there. Lengthen the road there, or add fewer lanes.",
								PanelParts.bayNote(note), note.least, note.wanted)
							else " No lanes added: both roads must be level where they meet, so its own lanes turn there."
					elseif found.bayNote then
						msg ..= PanelParts.bayNote(found.bayNote, found.bayLength, found.bayRatio)
					end
				end
				setStatus(msg)
			end)
		end)
		note(
			"Turn lanes: press Pick Approach and click a road just before an intersection, on the side traffic comes in "
				.. "from (each way into each intersection is set on its own). Set how many lanes turn left and right there, "
				.. "and press Apply; 0 and 0 removes them. Existing Lanes: that many of its own lanes, from the left and from "
				.. "the right, turn, the lines parting them from the lanes going straight on solid over the Turn Lane Length "
				.. "before the stop line. Added Lanes: the road widens by that many lanes over the Turn Lane Length (left turns "
				.. "beside its middle, the lanes going on moved out past them, right turns past those: on a two-way road it "
				.. "widens on the side traffic arrives on alone, its median staying put and lined up across the intersection; "
				.. "where there isn't room for that, or no road leaves on that side, the lanes coming the other way move out "
				.. "for the left turns instead), narrowing "
				.. "back over a taper of Lane Merge Taper studs per stud before that, following the road round its bends. "
				.. "Either road can have them, where both roads are level and the road runs on level, without sharp bends, "
				.. "for their length and taper (shortened to fit where it doesn't); on a road running through, only toward a "
				.. "side another road leaves from (where roads end on it from both sides at one spot, both: its turn lanes there "
				.. "cover them all). Elsewhere its own lanes turn. On a curve they take a few more parts (a wedge "
				.. "each side at every bend they pass). Turn Arrows: an arrow in each turning lane (4 parts each). Turn lanes "
				.. "stay with their intersection when either road is rebuilt, moved, carried on or taken into another.",
			"Pick Approach, click a road just before an intersection, set its turn lanes, then Apply."
		)
		note(
			"Each approach also has a Bike Lane Design (see the Bike Lanes tab: Separated, Pocket, Mixing Zone or "
				.. "Protected Corner; Pocket and Mixing Zone add a right turn lane if it has none) and a Slip Lane: the corner on "
				.. "its right rounded wide, a lane's width round a triangular island (Slip Lane Island: a raised curb, or "
				.. "Painted as an outline) with a crosswalk across it and a yield line where it meets the other road, so "
				.. "traffic turning right there skips the intersection (with Detailed sidewalks, a ramp down to that "
				.. "crosswalk where it lands on the corner, and up onto a raised island where each crosswalk meets it). "
				.. "Slip Lane Radius: its curb return's radius (0: "
				.. "automatic, twice the Corner Radius and at least 4.5 lanes wide); larger makes the island bigger, and "
				.. "either grows as the island needs round a corner wider than a right angle, and to reach the crosswalks "
				.. "across the roads (at a crossroads, the other road's too, past the corner across from it), but smaller "
				.. "where a road bends round into its corner soon after the intersection (its pavement would run through the "
				.. "island), and no slip lane where no island fits (the turn lanes then as without one; the status bar says "
				.. "so). Where a slip lane leaves no room for the turn lanes asked for added there but a plain corner would "
				.. "(wide lanes need a big curb return), a window asks which gives way: Plain Corner (the turn lanes added) "
				.. "or Keep The Slip Lane (the road's own lanes turning), kept with that way in; Decide Later asks again the "
				.. "next time it's built, and applying its turn lanes again asks again. Right turn lanes go on round the "
				.. "island as the slip lane, added ones or the road's own (Existing "
				.. "Lanes; past a bike lane by the curb the bike lane moves in past them before the turn lanes, on between "
				.. "them and the lanes going on, the road no wider; on the road running through they're added instead; "
				.. "where all its lanes turn, the bike lane goes round with them, ending at the curb return), the stop "
				.. "line then crossing only the lanes going on. Set them, then Apply (0 and 0 turn lanes keeps them on their "
				.. "own).",
			"Each approach's bike lane design, and a slip lane turning right round an island."
		)
		note(
			"Drive On: Left (Road tab) mirrors all of this, left turns being the ones that cross traffic: right turn "
				.. "lanes beside the middle, left turns by the curb; the Slip Lane on the corner to the left, for left turns, "
				.. "as Pocket and Mixing Zone are (adding a left turn lane).",
			"With Drive On: Left all of this is mirrored (left turns by the curb)."
		)
		note(
			"No Turn On Red is for AI cars: with Turn On Red (AI Cars tab) they may turn right at a red light once they've stopped (left where you drive on "
				.. "the left). On an approach with No Turn On Red they wait for green. It's kept with that approach like its turn lanes. Set it, then Apply. "
				.. "The traffic nodes there are know it at once.",
			"No Turn On Red: AI cars wait for green on this approach, even with Turn On Red (AI Cars tab)."
		)
	end

	applyTab("Intersection", "intersection", nil, nil, {
		said = "each approach's turn lanes, see Turn Lanes", TurnLeft = true, TurnRight = true, TurnLength = true, TurnStyle = true,
		TurnArrows = true, TurnBikeDesign = true, TurnSlip = true, TurnSlipRadius = true, SlipIsland = true, TurnNoRed = true,
	})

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
			.. "road's Width, so widen the road (Road tab) by as much to keep the traffic lanes as wide. A roundabout's ring "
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
			.. "curb), 2 studs clear of each stretch's ends. An approach's Separated or Protected Corner design (Intersections "
			.. "tab) puts its raised curb strip down the buffer instead; its Painted Buffer separator is the buffer. With "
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
				.. "Markings As: Texture (Markings tab), the paint, its lines and the symbols are painted into the marking texture "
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
			.. "intersection, so drivers move over into it to turn. With added turn lanes (Turn Lanes, Intersections tab) "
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
		"Each way into an intersection can have a bike lane design of its own (Intersections tab, Turn Lanes: Pick "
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
		"Each approach can have its own bike lane design (Intersections tab), and a separator style."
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
			.. "every setting on this tab, everything else staying as each was built, and are rebuilt (and the roads joining "
			.. "them with them). Roads built before Bike Crossings Through Intersections was on by default keep it off until "
			.. "given it so.",
		"Give the selected roads this tab's settings, rebuilding them."
	)

	tabs.open("Parking")
	table.insert(generatedSections, section("Parking"))
	-- (turned on: how much of the road's Width the lane takes, see Lanes.stallLayout)
	local function parkingOn(key: string)
		return function()
			if S[key] then
				setStatus(string.format("A parking lane takes %g studs of the road's Width (%g): widen the road (Road tab) by "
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
			.. "Like a bike lane, it comes out of the road's Width, so widen the road (Road tab) by as much to keep the "
			.. "traffic lanes as wide: the Parking Preview shows how deep it is. Parking Style: Parallel (stalls end to end "
			.. "along the curb, Stall Width deep and Stall Length long: the lane is a Stall Width wide), Angled (stalls at "
			.. "Parking Angle degrees to the curb, each Stall Width across, its lines Stall Length long: the lane is as deep "
			.. "as those reach across it; Front-In: driven into nose first, the lines leaning the way traffic goes; Back-In: "
			.. "reversed into, leaning back) or Perpendicular (square to the curb, a Stall Length deep). With a bike lane on "
			.. "that side, Bike Lane Position Next To Traffic puts the bike lane between the traffic and the parking; Next To "
			.. "Sidewalk puts it by the curb, the parking between it and the traffic (a parking-protected bike lane), its "
			.. "buffer (Bike Lanes tab) between the two. Off by default.",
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
			.. "every setting on this tab, everything else staying as each was built, and are rebuilt (and the roads joining "
			.. "them with them).",
		"Give the selected roads this tab's settings, rebuilding them."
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
			.. "Markings tab) to keep as many for the rest of the traffic. Its line to the lane beside it is its own (Transit "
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
			.. "down its middle) or Barrier (a concrete barrier in the Barriers tab's concrete look, between two solid lines). "
			.. "HOV Diamonds: the diamond in the Line Color about every Diamond Every studs, HOV Lane Text just past it; Paint "
			.. "HOV Lanes (off by default) gives it a surface of its own. Transit / HOV Preview: a window showing a sample of "
			.. "these settings (pointing at a choice in the lines', separators' and words' lists shows that one instead; "
			.. "opening such a list opens it; the two Positions switch when clicked, the open window showing the new one). "
			.. "Drive On: Left (Road tab) mirrors it all, the words still reading the right way round.",
		"Carpool lanes: diamonds, words, and a line, buffer, posts or barrier of their own."
	)
	table.insert(generatedSections, section("Built Roads"))
	button("Apply Transit / HOV Settings To Selected Roads", function()
		applyKeys(Config.TRANSIT_KEYS, "Rebuilt %d road(s) with the panel's transit and HOV lane settings.",
			"transit and HOV lanes are built on Generated roads.")
	end)
	note(
		"Apply Transit / HOV Settings To Selected Roads: the selected roads (any part of each; not ramps or roundabouts) "
			.. "take every setting on this tab, everything else staying as each was built, and are rebuilt (and the roads "
			.. "joining them with them).",
		"Give the selected roads this tab's settings, rebuilding them."
	)

	tabs.open("Platform")
	table.insert(generatedSections, section("Platform"))
	toggleField("Platform Under Road", "Platform")
	numberField("Platform Depth (below the road)", "PlatformDepth", 0.1, 500)
	numberField("Platform Overhang (each side)", "PlatformOverhang", -100, 100)
	materialField("Platform Material", "PlatformMaterial", MATERIALS)
	colorField("Platform Color", "PlatformColor")
	note(
		"A platform is a slab under the road, for bridges, ramps and other raised or climbing roads, so they don't look "
			.. "like a thin sheet from below. It runs Platform Depth below the road's bottom, out under the sidewalks, and "
			.. "Overhang past the outer edge on each side. On straights, flat bends and bridges it is one part per straight "
			.. "run of road. Where the road climbs through bends, turns a sharp corner or ends at an intersection, it "
			.. "follows the road's own pieces instead (about as many parts as the road surface, plus a strip along each "
			.. "edge for sidewalks or overhang, and never narrower than the road), so it never shows through, sticks out "
			.. "or leaves a gap; intersection corners get one under them too. A ramp with it on gets one, carried "
			.. "on under its lanes beside the highway and out under its sidewalks; the highway's own stops at its edge there "
			.. "(or under its sidewalk) until the ramp is clear of its reach. Leave it off for roads on the ground.",
		"A slab under the road, for bridges and raised roads (leave it off on the ground)."
	)

	applyTab("Platform", "platform", nil, true)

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

	tabs.open("Ramps")
	section("Highway Ramps")
	numberField("Ramp Lanes", "RampLanes", 1, 6, true, updatePoints)
	numberField("Taper Length (per lane)", "TaperLength", 5, 2000)
	numberField("Merge / Exit Lane Length (per lane)", "RampLaneLength", 0, 5000)
	button("Apply Lengths To Selected Ramps", applyRampLengths)
	note(
		"To build a ramp, set Build (Build tab) to Highway Ramp and follow the steps there. A ramp's points go in "
			.. "driving order: an exit's first point is beside the highway, an entrance's last. Beside the highway the "
			.. "ramp's lanes open one at a time (an entrance's merge, outermost first): each widens over the Taper Length, "
			.. "then runs alongside for the Merge / Exit Lane Length, so an exit takes (Taper + Lane Length) x Ramp Lanes of highway "
			.. "before its first point, and an entrance as much after its last. The highway's edge line turns dashed beside "
			.. "those lanes, and its edge barrier and emergency lane open for the ramp. The ramp copies the highway's look "
			.. "and lane width; rebuilding the highway rebuilds its ramps. An exit's last point (or an entrance's first) "
			.. "on a roundabout's ring, or clicked just off its edge (within 6 studs: it joins no other road there), takes the "
			.. "ramp into it as an entry (out of it as an exit), like any road coming "
			.. "in: its last 40 studs run straight in, with curb returns, a crosswalk and a yield line. The same where that end "
			.. "comes straight at another road's edge (more than 75 degrees off it), a street's say: it joins that road at an intersection of its "
			.. "own, the road's sidewalk, barrier and bike lane opening for it. But its other end has to run along a highway: a ramp that "
			.. "goes straight off the only road it meets isn't built. Build a road there instead (Build: Road): it makes an intersection.",
		"Set Build (Build tab) to Highway Ramp, then place the ramp's points in driving order."
	)

	tabs.open("Roundabouts")
	section("Roundabouts")
	do
		note(
			"To build one: on the Build tab set Build to Roundabout, press Place Roundabouts and click where its center goes "
				.. "(on the ground, or right where roads cross to turn that intersection into a roundabout), or select a part "
				.. "and press Build Roundabout At Selection. Traffic goes round it counterclockwise (clockwise with Drive On: "
				.. "Left, Road tab, which mirrors everything below: the Right Turn arrow turning left onto the ring, Lane "
				.. "Use and Fish-Hook swapping right for left, the Island Dot beside right turns instead).",
			"Set Build (Build tab) to Roundabout, press Place Roundabouts and click where each goes."
		)
		-- (what the settings below make, kept up to date as they change)
		local summary = note("")
		local function describe()
			local set = Ring.settings(settingsSnapshot())
			local width, n = Ring.width(set), Ring.sides(set)
			local rc = math.max(Ring.radius(set) - width / 2, width / 2 + 3)
			local radius = rc + width / 2
			local island = rc * math.cos(math.pi / n) - width / 2
			local laneW = withSettings(set, function(): number
				return laneLayout(nil).laneW
			end)
			local lanes = set.LanesPerDirection
			local text = string.format(
				"With these settings: a ring road %g studs wide (%d lane%s, %.1f studs each) going round, its outer edge %g studs "
					.. "from the center (%g across)",
				math.round(width * 10) / 10, lanes, if lanes == 1 then "" else "s", laneW, math.round(radius * 10) / 10,
				math.round(radius * 20) / 10
			)
			if S.IslandStyle == "Flat" then
				text ..= ", paved all across (no island)."
			else
				text ..= string.format(", round an island %d studs across.", math.max(math.round(2 * island), 0))
				if island < 8 then
					text ..= " That island is very small: raise the Outer Radius or lower the Ring Width (or set them to 0)."
				end
			end
			text ..= " Placed where roads meet, it's made bigger if they need more room."
			summary.Text = text
		end
		header("Size")
		numberField("Outer Radius (0 = auto)", "RoundaboutRadius", 0, 1000, false, describe)
		note("From the center to the ring's outer edge. Auto: room for its lanes round an island about 60 studs across.")
		numberField("Ring Lanes", "RingLanes", 1, 6, true, describe)
		note("How many lanes go round it.")
		numberField("Ring Width (0 = auto)", "RingWidth", 0, 120, false, describe)
		note("The road going round, all its lanes together. Auto: each lane as wide as the road's (its Width on the Road "
			.. "tab, shared among its lanes), plus 6 (and room for a bike lane round its outer edge, with Right Bike Lane on: "
			.. "Bike Lanes tab). A wider ring leaves less island.",
			"The ring's width. Auto: each lane as wide as the road's, plus 6.")
		numberField("Ring Sides (0 = auto)", "RingSides", 0, 120, true, describe)
		note("Straight pieces round it, about 1.5 parts each: more look rounder (an even number, 6 or more). Auto: enough to look "
			.. "round at its size.")
		header("Island")
		choiceField("Island", "IslandStyle", { "Raised", "Flat" }, describe)
		note("Raised: an island in the middle, standing over the road with a curb round it. Flat: none, the road paved all "
			.. "across (a mini roundabout).")
		numberField("Island Height", "IslandHeight", 0.05, 20)
		note("How far a raised island stands above the road.")
		numberField("Island Curb Width", "IslandCurbWidth", 0, 20)
		note("The curb round the island's edge, in the Curb Material and Color (Sidewalks tab). 0 = none.")
		materialField("Island Material", "IslandMaterial", Config.ISLAND_MATERIALS)
		colorField("Island Color", "IslandColor")
		note("The island's top (grass by default).")
		numberField("Apron Width (0 = none)", "ApronWidth", 0, 60)
		note("A ring round the island, just above the road, that long vehicles can drive over: this wide, in the Apron "
			.. "Material and Color below.")
		materialField("Apron Material", "ApronMaterial", MATERIALS)
		colorField("Apron Color", "ApronColor")
		header("Where Roads Come In")
		choiceField("Yield Lines", "YieldLines", { "Dashed", "Shark Teeth", "None" })
		note("Marked across each road's lanes coming in, at the ring's edge: dashed bars, or shark teeth (triangles pointing "
			.. "at the traffic).")
		numberField("Crosswalk Setback", "CrosswalkSetback", 0, 200)
		note("How far back from the ring each road's crosswalk is (roads get one as set by Crosswalks, Intersections tab).")
		toggleField("Entry Arrows", "EntryArrows")
		choiceField("Entry Arrow Style", "EntryArrowStyle", { "Right Turn", "Lane Use", "Fish-Hook" })
		toggleField("Island Dot On Left Turns", "EntryArrowDot")
		note("Arrows in the lanes of every road coming in, just behind the yield line. Right Turn: in each lane, one turning "
			.. "right onto the ring (the way its traffic goes round): 4 parts each; a lane with a turn arrow of its own (Turn "
			.. "Lanes, Intersections tab) keeps that one. Lane Use: each lane's ways on round the ring, as one arrow: a turn "
			.. "lane's turn, the others every exit they can take (where a road leads off; one-way roads in don't count): the "
			.. "right-most lanes join the ring's outer lane, from which every exit can be reached (right, straight on, or on "
			.. "round to the left), each lane further left the next ring lane in, which takes the exits from the second one "
			.. "round on; with more lanes coming in than the ring has (two into a one-lane ring, say), every lane can take "
			.. "every exit. Fish-Hook: the "
			.. "same, a left turn's arrow hooking "
			.. "round the island (straight on branching off it). Island Dot On Left Turns: a dot standing for the island beside "
			.. "every arrow's left turn round it, in whichever lane (the outer lane's too, where it can go on round to the "
			.. "left; Lane Use, Fish-Hook). Off by default.",
			"Arrows in each lane coming in: a right turn, the exits it leads to, or fish-hooks. Off by default.")
		tabs.ungroup()
		note(
			"Roads crossing a roundabout or ending on it join it (Auto Intersections on): each stops at its edge with a curb "
				.. "return each side, and a road crossing its middle loses the part inside. Its ring also takes the other "
				.. "tabs' right-side settings for its outside edge (edge line, barrier, sidewalk, emergency lane, bike lane) and "
				.. "the platform. A road's turn lanes work on its way in. These settings are kept with each roundabout; Rebuild "
				.. "Last Road rebuilds the last one with the panel's.",
			"Roads crossing or ending on a roundabout join it; each roundabout keeps its own settings."
		)
		describe()
		-- (again when settings are loaded all at once: Use Selected Road's Settings)
		tabs.ringSummary = describe
	end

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
		local function called(e: any): any
			for _, n in if e.note then tabs.notes.list else {} do
				if string.sub(n.short, 1, #e.note) == e.note and n.label:IsDescendantOf(tabs.pages[e.on]) then
					return n.label.Parent
				end
			end
			for _, d in tabs.pages[e.on]:GetDescendants() do
				if d:IsA("TextLabel") and (if e.note then string.sub(d.Text, 1, #e.note) == e.note else d.Text == (e.row or e.section))
					and (d.Name == "Title") == (e.section ~= nil) then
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
		tabs.more()
		-- the tabs only generated roads use (Intersections stays: template roads meet roads too; Bridges and Tunnels: railways take
		-- those too)
		for _, name in { "Markings", "Median", "Barriers", "Sidewalks", "Bike Lanes", "Parking", "Transit / HOV", "Street Features",
			"Emergency", "Platform", "Ramps", "Roundabouts" } do
			tabs.buttons[name].Visible = generated and Features.on(name)
		end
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

	-- (a road deleted by hand: the ground it had changed)
	Ground.watch({ run = run, record = batch, setStatus = setStatus })

	updateStyle()
	tabs.show(plugin:GetSetting("RoadBuilder_PanelTab") or tabs.names[1])
end

return {
	buildPanel = buildPanel,
}
