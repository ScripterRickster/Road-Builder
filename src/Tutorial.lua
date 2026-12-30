--[[
	Tutorial: The tutorial (PanelParts.tutorial).
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)
local PlacedPoints = require(script.Parent.PlacedPoints)
local Examples = require(script.Parent.Examples)
local Driveways = require(script.Parent.Driveways)
local LightsTab = require(script.Parent.LightsTab)
local RoadSplit = require(script.Parent.RoadSplit)
local SignsTab = require(script.Parent.SignsTab)
local Street = require(script.Parent.Street)

local plugin = PluginRef.plugin
local POINTS_FOLDER = Config.POINTS_FOLDER
local S = Config.S
local SavedPoints = PlacedPoints.SavedPoints
local PanelParts = Examples.PanelParts

--------------------------------------------------------------------------------
-- UI
--------------------------------------------------------------------------------

-- The tutorial: a card above the status that shows round the panel a step at a time, outlining what each step is about
-- and asking for it to be tried (it sees when it has been, and goes on by itself). Two of them (T.lists): Quick, the
-- basics, and In-Depth, every tab and what each part of it does. The choice is offered the first time the panel opens
-- (or Skip) and by Start Tutorial (Build tab) any time after (offer); Quit Tutorial ends either at any step (stop). ui:
-- the panel's tabs, theme, newLabel, statusLabel, setStatus, scroll, widget and placeButton, and its last build and
-- what it builds (built(), kind(): lastBuild, buildKind).
function PanelParts.tutorial(ui: any): any
	local tabs, theme, scroll, widget = ui.tabs, ui.theme, ui.scroll, ui.widget
	local C = Enum.StudioStyleGuideColor
	local T: any = { at = 0, visit = 0, gen = 0, ticks = 0, strokes = {}, marked = {} }
	local SEEN = "RoadBuilder_TutorialSeen"
	local stack = Instance.new("UIListLayout")
	stack.SortOrder = Enum.SortOrder.LayoutOrder
	stack.Padding = UDim.new(0, 6)
	stack.Parent = tabs.footer
	ui.statusLabel.LayoutOrder = 2
	local card = Instance.new("Frame")
	card.Name = "Tutorial"
	card.LayoutOrder = 1
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BorderSizePixel = 1
	card.Visible = false
	theme(card, "BackgroundColor3", C.Titlebar)
	theme(card, "BorderColor3", C.DialogMainButton)
	card.Parent = tabs.footer
	T.card = card
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	inset.PaddingTop, inset.PaddingBottom = UDim.new(0, 6), UDim.new(0, 8)
	inset.Parent = card
	local lines = Instance.new("UIListLayout")
	lines.SortOrder = Enum.SortOrder.LayoutOrder
	lines.Padding = UDim.new(0, 4)
	lines.Parent = card
	-- its title, what to do, how far along that is, then its buttons
	for k, name in { "title", "body", "hint" } do
		local l = ui.newLabel("", k == 1, if k == 3 then C.DimmedText else C.MainText)
		l.Name = name
		l.LayoutOrder = k
		l.Size = UDim2.fromScale(1, 0)
		l.AutomaticSize = Enum.AutomaticSize.Y
		l.Parent = card
		T[name] = l
	end
	local strip = Instance.new("Frame")
	strip.BackgroundTransparency = 1
	strip.LayoutOrder = 4
	strip.Size = UDim2.new(1, 0, 0, 24)
	strip.Parent = card
	local across = Instance.new("UIListLayout")
	across.FillDirection = Enum.FillDirection.Horizontal
	across.SortOrder = Enum.SortOrder.LayoutOrder
	across.Padding = UDim.new(0, 6)
	across.Parent = strip
	for k, name in { "Back", "Next", "InDepth", "Quit" } do
		local b = Instance.new("TextButton")
		b.Name = name
		b.LayoutOrder = k
		b.Font = Enum.Font.SourceSansSemibold
		b.TextSize = 14
		b.BorderSizePixel = 1
		local main = name == "Next"
		theme(b, "BackgroundColor3", if main then C.DialogMainButton else C.Button)
		theme(b, "TextColor3", if main then C.DialogMainButtonText else C.ButtonText)
		theme(b, "BorderColor3", if main then C.DialogMainButton else C.ButtonBorder)
		b.Parent = strip
		T[name] = b
	end

	-- (found by walking GetChildren: the first, depth first, that ok holds for)
	function T.find(root: any, ok: (any) -> boolean): any
		for _, k in root:GetChildren() do
			if ok(k) then
				return k
			end
			local d = T.find(k, ok)
			if d then
				return d
			end
		end
		return nil
	end
	-- a tab's button whose text has this pattern; its row with this label (the label and its field)
	function T.button(tab: string, pattern: string): any
		return T.find(tabs.pages[tab], function(d)
			return d:IsA("TextButton") and d.Text:find(pattern) ~= nil
		end)
	end
	function T.row(tab: string, label: string): any
		local l = T.find(tabs.pages[tab], function(d)
			if not (d:IsA("TextLabel") and d.Text == label and d.Parent) then
				return false
			end
			-- (a row's own label, beside its field: not a heading of the same name)
			return d.Parent.Name ~= "Heading"
		end)
		return l and l.Parent
	end
	-- placed points not built into a road yet
	function T.placed(): number
		local folder = workspace:FindFirstChild(POINTS_FOLDER)
		local n = 0
		if folder and folder:GetAttribute("RoadPointsBuilt") ~= true then
			for _, p in folder:GetChildren() do
				if p:IsA("BasePart") then
					n += 1
				end
			end
		end
		return n
	end
	function T.saved(): { any }
		local folder = workspace:FindFirstChild(SavedPoints.FOLDER)
		return if folder then folder:GetChildren() else {}
	end

	-- outlines these (until the step changes or the tutorial ends)
	function T.mark(list: { any })
		for _, s in T.strokes do
			s:Destroy()
		end
		table.clear(T.strokes)
		T.marked = list
		for _, g in list do
			local s = Instance.new("UIStroke")
			s.Name = "TutorialHighlight"
			s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			s.Color = Color3.fromRGB(255, 150, 0)
			s.Thickness = 2
			s.Parent = g
			table.insert(T.strokes, s)
		end
	end
	-- shows the buttons given a text, as wide as each other across the card; hides the others
	function T.buttons(texts: { [string]: string })
		local shown = 0
		for _, name in { "Back", "Next", "InDepth", "Quit" } do
			T[name].Visible = texts[name] ~= nil
			T[name].Text = texts[name] or ""
			shown += if texts[name] then 1 else 0
		end
		for _, name in { "Back", "Next", "InDepth", "Quit" } do
			T[name].Size = UDim2.new(1 / shown, -6 * (shown - 1) / shown, 1, 0)
		end
	end
	-- (no step for the tabs only generated roads use while they're hidden, nor for what only template roads have while
	-- that's hidden)
	function T.applies(step: any): boolean
		return not (step.generated and S.Style ~= "Generated") and not (step.template and S.Style == "Generated")
	end
	function T.paint()
		local step = T.steps[T.at]
		-- (numbered among the steps that apply)
		local count, at = 0, 0
		for k, s in T.steps do
			if T.applies(s) then
				count += 1
				at += if k <= T.at then 1 else 0
			end
		end
		T.title.Text = string.format("Tutorial %d of %d: %s", at, count, step.title)
		T.body.Text = step.text
		local hint = T.progress
		if T.done then
			hint = if T.auto then "Done! On to the next step..." else "Done! Press Next."
		end
		T.hint.Text = hint or ""
		T.hint.Visible = hint ~= nil
		T.hint.Font = if T.done then Enum.Font.SourceSansBold else Enum.Font.SourceSans
		T.buttons({
			Back = if T.at > 1 then "< Back" else nil,
			Next = if T.at == #T.steps then "Finish" elseif step.done and not T.done then "Skip Step" else "Next >",
			Quit = "Quit Tutorial",
		})
	end
	-- Whether the step has been done, and how far along it is. Done while it's up, it goes on by itself; done
	-- already when it came up (as on going back to it), it waits for Next.
	function T.check(first: boolean?)
		local step = T.steps[T.at]
		if not step then
			return
		end
		if step.done and not T.done then
			local ok, finished = pcall(step.done, T.state)
			if ok and finished then
				T.done, T.auto = true, not first
				local visit = T.visit
				if T.auto then
					task.delay(1, function()
						if T.active and T.visit == visit then
							T.go(T.at + 1, 1)
						end
					end)
				end
			end
		end
		if step.progress and not T.done then
			local ok, text = pcall(step.progress, T.state)
			T.progress = if ok then text else nil
		end
		T.paint()
	end
	-- (what the step left connected)
	function T.leave()
		if T.state and T.state.conn then
			T.state.conn:Disconnect()
		end
		T.state = nil
	end
	-- Step i (or the next that applies, on in direction dir), on its tab, with what it's about outlined.
	function T.go(i: number, dir: number)
		while T.steps[i] and not T.applies(T.steps[i]) do
			i += dir
		end
		i = math.clamp(i, 1, #T.steps)
		T.leave()
		T.visit += 1
		T.at, T.state, T.done, T.auto, T.progress, T.shown = i, {}, false, false, nil, nil
		local step = T.steps[i]
		if step.tab and tabs.current ~= step.tab and tabs.buttons[step.tab].Visible then
			tabs.show(step.tab)
		end
		if step.start then
			pcall(step.start, T.state)
		end
		local ok, list = pcall(step.targets)
		T.mark(if ok and list then list else {})
		-- (what it's about opened, where the user has folded that away)
		for _, g in T.marked do
			tabs.folds.reveal(g)
		end
		-- (the first tab's button among them in sight)
		for _, g in T.marked do
			if tabs.buttons[g.Name] == g then
				tabs.reveal(g.Name)
				break
			end
		end
		T.check(true)
	end
	-- Every quarter second while it runs: the outlines pulse, the open page scrolls to the step's first outlined
	-- control on it (once each time it's opened, laid out by then), and the step is checked.
	function T.tick()
		T.ticks += 1
		-- (what it's about hidden since: on to the next that isn't)
		if T.steps[T.at] and not T.applies(T.steps[T.at]) then
			T.go(T.at, 1)
			return
		end
		for _, s in T.strokes do
			s.Transparency = if T.ticks % 4 < 2 then 0 else 0.5
		end
		if T.shown ~= tabs.current then
			T.shown = tabs.current
			local page = tabs.pages[tabs.current]
			for _, g in T.marked do
				local at = g
				while at and at ~= page do
					at = at.Parent
				end
				if at then
					pcall(function()
						local top = g.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y
						local y, h = scroll.CanvasPosition.Y, scroll.AbsoluteWindowSize.Y
						if top < y or top + g.AbsoluteSize.Y > y + h then
							scroll.CanvasPosition = Vector2.new(0, math.max(top - 40, 0))
						end
					end)
					break
				end
			end
		end
		T.check()
	end
	-- (which: "quick" or "deep", see T.lists)
	function T.start(which: string)
		plugin:SetSetting(SEEN, true)
		T.steps = T.lists[which] or T.lists.quick
		T.active = true
		T.gen += 1
		T.card.Visible = true
		T.go(1, 1)
		local gen = T.gen
		task.spawn(function()
			while T.active and T.gen == gen do
				task.wait(0.25)
				if T.active and T.gen == gen and widget.Enabled then
					T.tick()
				end
			end
		end)
	end
	-- (no step up any more: nothing outlined or checked)
	function T.halt()
		T.leave()
		T.active = false
		T.gen += 1
		T.visit += 1
		T.at = 0
		T.mark({})
	end
	function T.stop(message: string)
		plugin:SetSetting(SEEN, true)
		T.halt()
		T.card.Visible = false
		ui.setStatus(message)
	end
	-- The choice of tutorial, Quick or In-Depth: offered the first time the panel shows (or Skip), and when asked (Start
	-- Tutorial, Build tab: or Cancel; one running stops).
	function T.offer(asked: boolean?)
		if not asked and (T.active or T.card.Visible or plugin:GetSetting(SEEN) == true) then
			return
		end
		T.halt()
		T.title.Text = if asked then "Which Tutorial?" else "Welcome to Road Builder!"
		T.body.Text = (if asked then "" else "New here? ")
			.. "Quick shows you round the panel a step at a time, asking you to try the basics as you go (a few minutes). "
			.. "In-Depth goes through every tab and what each part of it does, trying the main ones (longer). You can quit "
			.. "either at any step, and start one again any time with Start Tutorial on the Build tab."
		T.hint.Visible = false
		T.buttons({ Next = "Quick", InDepth = "In-Depth", Quit = if asked then "Cancel" else "Skip" })
		T.card.Visible = true
	end
	T.Next.MouseButton1Click:Connect(function()
		if not T.active then
			T.start("quick")
		elseif T.at >= #T.steps then
			T.stop("Tutorial finished. Start Tutorial (Build tab) runs it again.")
		else
			T.go(T.at + 1, 1)
		end
	end)
	T.InDepth.MouseButton1Click:Connect(function()
		if not T.active then
			T.start("deep")
		end
	end)
	T.Back.MouseButton1Click:Connect(function()
		if T.active and T.at > 1 then
			T.go(T.at - 1, -1)
		end
	end)
	T.Quit.MouseButton1Click:Connect(function()
		T.stop(if T.active
			then "Tutorial ended. Start Tutorial (Build tab) runs it again."
			else "Tutorial skipped. Start Tutorial (Build tab) runs it any time.")
	end)
	plugin.Unloading:Connect(function()
		T.active = false
	end)

	-- Each step: its title and text, the tab it opens (tab), what it outlines (targets), and for one asking for
	-- something to be done: its baseline (start), whether it has been (done) and how far along (progress), all given
	-- the step's state. generated: only for generated roads (skipped while their tabs are hidden). These are the Quick
	-- tutorial's (T.steps: the running tutorial's, see T.start).
	T.steps = {
		{
			title = "The Panel",
			text = "Road Builder builds roads, ramps, roundabouts, bridges, tunnels, railways, tram lines and stops, from points you "
				.. "place. Its settings are in tabs: each button along the top (outlined) shows one page (in a short panel they "
				.. "scroll). Click a section's heading to fold it away, and again to open it; Collapse All, over a tab with several, "
				.. "folds them all. A grey note under the settings says what they do in a line: More under it shows the rest. Messages "
				.. "show along the bottom. Next goes on; Quit Tutorial ends the tutorial at any step.",
			targets = function()
				return { tabs.bar }
			end,
		},
		{
			title = "What To Build",
			tab = "Build",
			text = "This is the Build tab. Its Build row (outlined) sets what the buttons under it make: a Road, a "
				.. "Highway Ramp, a Roundabout, a Bridge, a Tunnel, a Railway, a Tram Line, a Station, stops and more. Click it for "
				.. "the list and pick another, then set it back to Road.",
			targets = function()
				return { T.row("Build", "Build") }
			end,
			start = function(st)
				-- (seen as it changes: clicked round and back between checks still counts)
				local row = T.row("Build", "Build")
				local b = row and T.find(row, function(d)
					return d:IsA("TextButton")
				end)
				if b then
					st.conn = b:GetPropertyChangedSignal("Text"):Connect(function()
						st.away = st.away or ui.kind() ~= "Road"
					end)
				end
			end,
			done = function(st)
				st.away = st.away or ui.kind() ~= "Road"
				return st.away and ui.kind() == "Road"
			end,
			progress = function(st)
				return if st.away then "Now set it back to Road." else nil
			end,
		},
		{
			title = "Place Points",
			tab = "Build",
			text = "Press Place Road Points (outlined), then click in the viewport, on the ground or on parts, where the "
				.. "road should go, point after point in order. Place at least 3, with a bend, to see it curve. Each "
				.. "point shows its number.",
			targets = function()
				return { ui.placeButton }
			end,
			done = function()
				return T.placed() >= 3
			end,
			progress = function()
				return string.format("Points placed: %d of 3.", math.min(T.placed(), 3))
			end,
		},
		{
			title = "Build It",
			tab = "Build",
			text = "Press Build Road From Placed Points (outlined). Your road is built through the points, with every setting as "
				.. "the panel has it now, and selected. (Pressed again with the points where they are, it takes that road's place.)",
			targets = function()
				return { T.button("Build", "From Placed Points$") }
			end,
			start = function(st)
				st.last = ui.built()
			end,
			done = function(st)
				return ui.built() ~= st.last
			end,
		},
		{
			title = "Undo And Rebuild",
			tab = "Build",
			text = "Ctrl+Z undoes a build, like any change in Studio. A road keeps the settings it was built with: changing one on the "
				.. "panel changes no road till it's built again. Rebuild Last Road (outlined) builds the last one again with the "
				.. "panel's settings as they are now: change a setting, press it, and see. Rebuild Selected Roads (current settings) "
				.. "does that for any you select. The one with (their own settings) keeps each as it was built: for after you've "
				.. "moved a road by hand, or deleted one it met.",
			targets = function()
				return { T.button("Build", "^Rebuild Last Road"), T.button("Build", "^Rebuild Selected Roads %(current") }
			end,
		},
		{
			title = "Open The Road Tab",
			text = "Click the Road tab (outlined). It has the road's own look: its width, thickness, material and color "
				.. "(and Road Style, for building from a model template instead: Insert Example Road Template there puts "
				.. "a labelled one in the Workspace to look at).",
			targets = function()
				return { tabs.buttons.Road }
			end,
			done = function()
				return tabs.current == "Road"
			end,
		},
		{
			title = "Change The Width",
			tab = "Road",
			generated = true,
			text = "Type a new Width (outlined), say 40, and press Enter. Settings are saved as soon as you change them, "
				.. "and go into the next road you build or rebuild.",
			targets = function()
				return { T.row("Road", "Width") }
			end,
			start = function(st)
				st.width = S.Width
			end,
			done = function(st)
				return S.Width ~= st.width
			end,
		},
		{
			title = "Rebuild",
			tab = "Build",
			text = "Press Rebuild Last Road (outlined): your road is built again with the panel's settings.",
			targets = function()
				return { T.button("Build", "^Rebuild Last Road") }
			end,
			start = function(st)
				st.last = ui.built()
			end,
			done = function(st)
				return ui.built() ~= st.last
			end,
		},
		{
			title = "Open The Sidewalks Tab",
			generated = true,
			text = "Most tabs add something to the road: Markings (its lines and lanes), Median, Barriers, Sidewalks and "
				.. "more. Click the Sidewalks tab (outlined).",
			targets = function()
				return { tabs.buttons.Sidewalks }
			end,
			done = function()
				return tabs.current == "Sidewalks"
			end,
		},
		{
			title = "Add A Sidewalk",
			tab = "Sidewalks",
			generated = true,
			text = "Turn on Left Sidewalk or Right Sidewalk (outlined), and pick a Sidewalk Material if you like, then go back to "
				.. "the Build tab (outlined) and press Rebuild Last Road.",
			targets = function()
				return { T.row("Sidewalks", "Left Sidewalk"), T.row("Sidewalks", "Right Sidewalk"), tabs.buttons.Build }
			end,
			start = function(st)
				st.last = ui.built()
			end,
			done = function(st)
				local built = ui.built()
				local set = built ~= st.last and built and built.settings
				return set and (set.LeftSidewalk or set.RightSidewalk) == true
			end,
			progress = function(st)
				return string.format("Sidewalk on: %s. Rebuilt since: %s.",
					if S.LeftSidewalk or S.RightSidewalk then "yes" else "no",
					if ui.built() ~= st.last then "yes (without one)" else "not yet")
			end,
		},
		{
			title = "Cross It With Another Road",
			tab = "Build",
			text = "Place points for a second road that crosses the first (start and finish away from it), then press "
				.. "Build Road From Placed Points. Where roads cross, they join at an intersection, with curb returns, "
				.. "crosswalks and stop lines.",
			targets = function()
				return { ui.placeButton, T.button("Build", "From Placed Points$") }
			end,
			start = function(st)
				local built = ui.built()
				st.last, st.first = built, built and built.id
			end,
			done = function(st)
				local built = ui.built()
				return built ~= st.last and built ~= nil and built.id ~= st.first
			end,
			progress = function()
				local n = T.placed()
				return if n > 0 then string.format("Points placed: %d.", n) else nil
			end,
		},
		{
			title = "Open The Intersections Tab",
			generated = true,
			text = "Click the Intersections tab (outlined): how roads join where they cross.",
			targets = function()
				return { tabs.buttons.Intersections }
			end,
			done = function()
				return tabs.current == "Intersections"
			end,
		},
		{
			title = "Intersections And Turn Lanes",
			tab = "Intersections",
			generated = true,
			text = "With Auto Intersections on (outlined), roads join wherever they cross; the fields under it set their "
				.. "stop lines, crosswalks and corners. For turn lanes, press Pick Approach (outlined), click a road just "
				.. "before an intersection, set Left / Right Turn Lanes (Added Lanes widens the road for them) and press "
				.. "Apply Turn Lanes To Picked Approach.",
			targets = function()
				return { T.row("Intersections", "Auto Intersections"), T.button("Intersections", "^Pick Approach") }
			end,
		},
		{
			title = "Ramps, Roundabouts, Bridges And Tunnels",
			generated = true,
			text = "For a highway exit or entrance, set Build (Build tab) to Highway Ramp and follow the steps it "
				.. "shows; the Ramps tab has its lanes. For a roundabout, set Build to Roundabout, press Place "
				.. "Roundabouts and click where each goes (on an intersection, its roads join it); the Roundabouts tab "
				.. "has its size and look. For a bridge, set Build to Bridge and place its points like a road's; the "
				.. "Bridges tab has its type (beam, truss, arch, suspension, cable-stayed, ...), templates, look and a "
				.. "preview. A tunnel's the same with Build set to Tunnel; the Tunnels tab has its type (box, arch, "
				.. "horseshoe, circular, gallery, rock), Auto Tunnels (one wherever terrain or parts lie over a road, "
				.. "what's in its way cleared), templates, look and a preview. (The four tabs outlined.)",
			targets = function()
				return { tabs.buttons.Ramps, tabs.buttons.Roundabouts, tabs.buttons.Bridges, tabs.buttons.Tunnels }
			end,
		},
		{
			title = "Railways And Level Crossings",
			text = "For a railway track, set Build (Build tab) to Railway and place its points like a road's, straight on over "
				.. "any road it crosses. There the road rises to the rails and is paved across them: a level crossing. The Rails "
				.. "tab (outlined) has what the track's made of; on the Level Crossings tab, turn on signs, flashing lights, "
				.. "gates and markings if you want them (in US, UK, European or Japanese style), and a script that works them "
				.. "as trains come. Rail Bridge and Rail Tunnel (Build) put a track on a bridge or through a tunnel; start a track "
				.. "on another one's side, and it branches off by a switch.",
			targets = function()
				return { tabs.buttons.Rails, tabs.buttons["Level Crossings"] }
			end,
		},
		{
			title = "Wires, Trams And Stops",
			text = "Wires / Signals: overhead wires, signals and buffer stops for your tracks, each off until you turn it on. "
				.. "Trams: set Build to Tram Line and click along your streets; its tracks run in their lanes, turning at "
				.. "intersections. Stations / Stops: set Build to Station, Tram Stop or Bus Stop and click where each goes: on a "
				.. "railway track, a tram line's street, or the side of a road. All of them follow what they're built on. Each of "
				.. "these tabs has templates to start from, and Your Own Models, for models of yours in place of any piece. (The "
				.. "three tabs outlined.)",
			targets = function()
				return { tabs.buttons["Wires / Signals"], tabs.buttons.Trams, tabs.buttons["Stations / Stops"] }
			end,
		},
		{
			title = "Traffic Lights And Road Signs",
			text = "Traffic Lights: press Place Traffic Lights there and click an intersection. The lights fit its lanes and work by themselves "
				.. "in your game (Studio asks once whether Road Builder may write scripts: allow it). Road Signs: pick a sign (stop, yield, "
				.. "speed limit, speed reminder, do not enter or one way), press Place Signs and click the side of a road, or put stop signs at a "
				.. "whole intersection at once. Both follow their roads when you change those, and both tabs have templates and Your Own "
				.. "Models too. (The two tabs outlined.)",
			targets = function()
				return { tabs.buttons["Traffic Lights"], tabs.buttons["Road Signs"] }
			end,
		},
		{
			title = "Cars That Drive By Themselves",
			text = "AI Traffic: press Make Traffic Nodes On All Roads there, then Add Traffic Script, and cars drive along your roads when you press "
				.. "Play. They stop at your traffic lights and go by your signs. AI Cars: how they drive (lane changes, turn signals, headlights, "
				.. "honking), with templates to start from; busy roads and closed ones; traffic lights and signs Road Builder didn't make; buses "
				.. "that drive from stop to stop; and people on the sidewalks. None of it does anything until you set it. (The two tabs outlined.)",
			targets = function()
				return { tabs.buttons["AI Traffic"], tabs.buttons["AI Cars"] }
			end,
		},
		{
			title = "Save Road Points",
			tab = "Build",
			text = "Press Save Road Points (outlined): each road's points are saved as numbered parts in Workspace > "
				.. "Saved Road Points, a folder per road. With Keep Road Points on (outlined), every road keeps its own: "
				.. "move some, select the road's folder and press Build Road From Selection to rebuild it through them, with the "
				.. "panel's settings, or its own if Kept Points Use (outlined) says so.",
			targets = function()
				return { T.button("Build", "^Save Road Points"), T.row("Build", "Keep Road Points"), T.row("Build", "Kept Points Use") }
			end,
			start = function(st)
				st.had = {}
				for _, f in T.saved() do
					st.had[f] = true
				end
			end,
			done = function(st)
				for _, f in T.saved() do
					if not st.had[f] then
						return true
					end
				end
				return false
			end,
		},
		{
			title = "The Other Tabs",
			text = "Markings, Median and Barriers: lines and lanes, what divides the two ways, and barriers (your own too: "
				.. "Insert Example Barrier shows how). Sidewalks: driveways through them too, from a point A to a point B. Bike "
				.. "Lanes: a lane for bikes along either side. Parking: parking lanes "
				.. "and their stalls. Transit / HOV: bus and carpool lanes. Street Features: speed bumps, crosswalks anywhere, manholes, "
				.. "storm drains and cul-de-sacs. Emergency: emergency lanes. Platform: a base under "
				.. "the road. Unions / MeshParts: "
				.. (if Config.CLOUD_PLUGIN then "unions or MeshParts" else "unions, MeshParts or generated meshes")
				.. " instead of Parts, or custom meshes. Advanced: how the points become a path (smooth curves, height, closed "
				.. "loops) and fine tuning (the defaults suit nearly every road). The In-Depth tutorial goes through each.",
			targets = function()
				local list = {}
				for _, name in { "Markings", "Median", "Barriers", "Sidewalks", "Bike Lanes", "Parking", "Transit / HOV",
					"Street Features", "Emergency", "Platform", "Unions / MeshParts", "Advanced" } do
					if tabs.buttons[name].Visible then
						table.insert(list, tabs.buttons[name])
					end
				end
				return list
			end,
		},
		{
			title = "All Done",
			tab = "Build",
			text = "That's the tour! Press Finish to close it. Insert Example Roads (Build tab) builds a set of every kind of "
				.. "road, with signs saying what made each, to look at. Start Tutorial (outlined, at the bottom of the Build "
				.. "tab) runs either tutorial again any time. Happy building!",
			targets = function()
				return { T.button("Build", "^Start Tutorial") }
			end,
		},
	}

	-- The In-Depth tutorial: through every tab and what each part of it does, the quick tutorial's steps (by title)
	-- among its own. (Their targets: rows by label, and these, each found: else an error, outlining nothing, see T.go.)
	function T.rows(tab: string, labels: { string }): { any }
		local list = {}
		for k, label in labels do
			list[k] = T.row(tab, label)
			if not list[k] then
				error("no row " .. label)
			end
		end
		return list
	end
	function T.each(...: any): { any }
		local list = { ... }
		for i = 1, select("#", ...) do
			if list[i] == nil then
				error("not found")
			end
		end
		return list
	end
	-- (the last road built again since the step came up, with settings ok holds for: st.last, see start)
	function T.rebuilt(st: any, ok: (any) -> boolean): boolean
		local built = ui.built()
		return built ~= st.last and built ~= nil and built.settings ~= nil and ok(built.settings)
	end
	local quick: any = {}
	for _, s in T.steps do
		quick[s.title] = s
	end
	T.lists = { quick = T.steps }
	T.lists.deep = {
		quick["The Panel"],
		quick["What To Build"],
		quick["Place Points"],
		quick["Build It"],
		{
			title = "Placed Points",
			tab = "Build",
			text = "The points stay once built from: move one and build again, or start new ones and they go by themselves. Clear "
				.. "Placed Points (outlined) takes them away. Show Placed Points As sets how each shows: a bar as wide as what's to be "
				.. "built (Road Width) or a Sphere; Lane Arrows On Points puts an arrow on every lane of those bars, the way its traffic "
				.. "will go. To join a road that's built already, start or finish on it: on its end the new "
				.. "road carries it on, on its side it branches off at an intersection.",
			targets = function()
				return T.each(T.button("Build", "^Clear Placed Points"), T.row("Build", "Show Placed Points As"),
					T.row("Build", "Lane Arrows On Points"))
			end,
		},
		quick["Undo And Rebuild"],
		{
			title = "Build From Selection",
			tab = "Build",
			text = "Instead of placing points, select parts as waypoints in order (Ctrl+Click), or one Model or Folder of "
				.. "numbered parts, and press Build Road From Selection (outlined).",
			targets = function()
				return T.each(T.button("Build", "Selection$"))
			end,
		},
		{
			title = "Use A Road's Settings",
			tab = "Build",
			text = "Every road keeps the settings it was built with. Select any part of one and press Use Selected Road's "
				.. "Settings (outlined): the panel takes them on, to build more roads like it. Railway tracks, tram lines, stops, traffic "
				.. "lights and signs too: each gives its own settings, the rest of the panel staying as it is.",
			targets = function()
				return T.each(T.button("Build", "^Use Selected Road's Settings"))
			end,
		},
		{
			title = "Split A Road",
			tab = "Build",
			text = "To change just a piece of a road, split it: press Split Roads (outlined), then click the road where it should be cut. "
				.. "It becomes two, joined end to end right where it lay, everything on each half staying with it. Then select one half "
				.. "and give it other settings, or delete it.",
			targets = function()
				return T.each(T.button("Build", "^Split Roads") or T.button("Build", "^Stop Splitting Roads"))
			end,
			start = function(st)
				st.n = RoadSplit.count
			end,
			done = function(st)
				return RoadSplit.count > st.n
			end,
			progress = function()
				return "Road split: not yet."
			end,
		},
		quick["Open The Road Tab"],
		quick["Change The Width"],
		quick["Rebuild"],
		{
			title = "The Road's Look",
			tab = "Road",
			generated = true,
			text = "Thickness, Material and Color (outlined) are the road's own look. Click a Material for its list (the "
				.. "built-in materials, then your own MaterialVariants): the Material Preview window shows each one you point "
				.. "at, and a click picks it. Click a Color's swatch for the Color Picker. Lane Merge Taper "
				.. "sets how gently a narrower road widens where it's joined end to end to a wider one.",
			targets = function()
				return T.rows("Road", { "Thickness", "Material", "Color (R, G, B)", "Lane Merge Taper (along per stud wider)" })
			end,
		},
		{
			title = "Road Templates",
			tab = "Road",
			text = "Road Style (outlined): Generated builds the road from parts with the settings on these tabs; Model "
				.. "Template sweeps a model along the path instead (its Template, or a model of your own: select it and press "
				.. "Use Selected As Custom Template, both showing once Road Style is Model Template). Pick an Example Template "
				.. "(a Street, Divided Road or Highway) and press Insert Example Road Template to put it in the Workspace, its "
				.. "parts labelled with what each does.",
			targets = function()
				local list = T.each(T.row("Road", "Road Style"), T.row("Road", "Example Template"),
					T.button("Road", "^Insert Example Road Template"))
				-- (the template's own, while they show)
				if S.Style ~= "Generated" then
					table.move(T.each(T.row("Road", "Template"), T.button("Road", "Custom Template")), 1, 2, #list + 1, list)
				end
				return list
			end,
		},
		{
			title = "Banked Curves",
			tab = "Road",
			generated = true,
			text = "Banked Curves (outlined) lean the road into its curves, like a racetrack's: its outside raised, everything "
				.. "along it leaning with it, level again at intersections, ramps and its ends. Bank By sets how steeply: Design "
				.. "Speed (tighter curves bank more, up to Max Bank Angle) or Fixed Angle (each by all of it). They take many more "
				.. "parts than level ones: Banked Curves Built From makes them " .. (if Config.CLOUD_PLUGIN then "unions" else "unions or meshes")
				.. ", the rest of the road staying as it is. Show Banking "
				.. "Preview shows a sample curve; Apply Banking To Selected Roads changes roads you've built.",
			targets = function()
				return T.rows("Road", { "Banked Curves", "Bank By", "Max Bank Angle (degrees)", "Banked Curves Built From" })
			end,
		},
		{
			title = "Drive On",
			tab = "Road",
			text = "Drive On (outlined): the side traffic keeps to. Right, as in the US; Left, as in the UK, Japan or "
				.. "Australia: roads are built as the mirror image (which way the lanes run, which turns cross traffic, the "
				.. "side ramps leave on, roundabouts going round clockwise), while sidewalks, barriers and the like stay on "
				.. "the side you put them. Roads that meet keep to one side.",
			targets = function()
				return { T.row("Road", "Drive On") }
			end,
		},
		{
			title = "More Lanes",
			tab = "Markings",
			generated = true,
			text = "The Markings tab has the road's lanes and lines. Change Lanes Per Direction (outlined), to 2 say, then "
				.. "press Rebuild Last Road (Build tab, outlined). Two-Way off makes a one-way road.",
			targets = function()
				return T.each(T.row("Markings", "Lanes Per Direction"), T.row("Markings", "Two-Way"), tabs.buttons.Build)
			end,
			start = function(st)
				st.last, st.lanes = ui.built(), S.LanesPerDirection
			end,
			done = function(st)
				return T.rebuilt(st, function(set)
					return set.LanesPerDirection ~= st.lanes
				end)
			end,
			progress = function(st)
				return string.format("Lanes per direction: %s (was %s). Rebuilt since: %s.", tostring(S.LanesPerDirection),
					tostring(st.lanes), if ui.built() ~= st.last then "yes (with the lanes as they were)" else "not yet")
			end,
		},
		{
			title = "Line Styles",
			tab = "Markings",
			generated = true,
			text = "Center Line, Lane Lines and Edge Lines (outlined) set each line's style (dashed, solid, double, a passing "
				.. "pair dashed on one side, double double, or none); "
				.. "Line Width, Dash Length, Gap Length and Line Color their look. Markings As: Parts, or Texture (painted onto "
				.. "the road: no parts for its lines at all, but no intersections or ramps either"
				.. (if Config.CLOUD_PLUGIN then "" else "; press Create Marking Texture first, and the line under it says when there's one")
				.. "). Show Markings Preview "
				.. "opens a window showing a sample road's lines as these settings paint them (point at a Center Line or Lane "
				.. "Lines choice to see that one).",
			targets = function()
				return T.rows("Markings", { "Center Line", "Lane Lines", "Edge Lines", "Markings As" })
			end,
		},
		{
			title = "Medians",
			tab = "Median",
			generated = true,
			text = "On a two-way road, Median Type (outlined) sets what divides the two ways: None (just the center line), "
				.. "Painted (two solid lines), Raised (a curbed island), Grass, Open (nothing between them: no road there, so "
				.. "terrain shows through), or a Turn Lane both ways turn left from. "
				.. "Median Width sets how far apart; Median Material and Color, an island's look. Median End: where an island "
				.. "meets an intersection's crosswalk, stopping Before Stop Line, ending in a paved Sidewalk nose at the "
				.. "crosswalk, or Sidewalk With Ramps, the paved end carried across the crosswalk with a ramp up from each side. "
				.. "Show Median Preview opens a window showing the median where a street crosses it (point at a Median Type "
				.. "or Median End choice to see that one).",
			targets = function()
				return T.rows("Median", { "Median Type (two-way)", "Median Width (between its lines)", "Median End (raised, grass)" })
			end,
		},
		{
			title = "Barriers",
			tab = "Barriers",
			generated = true,
			text = "Median Barrier, Left Edge Barrier and Right Edge Barrier (outlined) add barriers along the road; Median "
				.. "Barrier Position stands a median barrier along each side of the median (Sides) or down its middle (Center). "
				.. "Median Barrier Type and Edge Barrier Type: Concrete, Guardrail (rails on a post every Guardrail Post Spacing, in "
				.. "the Guardrail Style: W-Beam, Thrie-Beam, Double Rail, Cable, Box Beam, Thrie-Beam With Top Rail, Multi-Rail "
				.. "or Tube On Parapet, Guardrail Height tall, with Blockouts and Guardrail Ends if you like) or Custom, each its "
				.. "own; the "
				.. "fields under them set their size and look. At an intersection an edge barrier follows the corner round "
				.. "where both roads have one. Show Barrier Preview opens a window showing the edge and median barriers as "
				.. "these settings build them (point at an Edge or Median Barrier Type choice to see that one), and Show "
				.. "Guardrail Preview one showing a guardrail (point at a Guardrail Style or Guardrail Ends choice).",
			targets = function()
				return T.rows("Barriers", { "Median Barrier (two-way)", "Left Edge Barrier", "Right Edge Barrier",
					"Median Barrier Type", "Median Barrier Position", "Edge Barrier Type" })
			end,
		},
		{
			title = "Custom Barriers",
			tab = "Barriers",
			generated = true,
			text = "Any part, MeshPart, union or Model can be a barrier: select it and press Use Selected As Custom Barrier "
				.. "(outlined). Insert Example Barrier puts a working one in the Workspace, its parts labelled with what each "
				.. "does; Custom Barrier Fit stretches it along the road, or tiles it.",
			targets = function()
				return T.each(T.button("Barriers", "Custom Barrier"), T.button("Barriers", "^Insert Example Barrier"),
					T.row("Barriers", "Custom Barrier Fit"))
			end,
		},
		quick["Open The Sidewalks Tab"],
		quick["Add A Sidewalk"],
		{
			title = "Roads You've Built",
			tab = "Sidewalks",
			generated = true,
			text = "To change just this on roads you've built, select them (any part of each) and press Apply Sidewalk Settings To "
				.. "Selected Roads (outlined): they take this tab's settings, everything else staying as each was built. Every tab "
				.. "about roads has a button like it at the bottom, under Built Roads. For all of the panel's settings at once: "
				.. "Rebuild Selected Roads (current settings), Build tab.",
			targets = function()
				return T.each(T.button("Sidewalks", "^Apply Sidewalk Settings"))
			end,
		},
		{
			title = "Detailed Sidewalks",
			tab = "Sidewalks",
			generated = true,
			text = "Sidewalk Style (outlined): Basic, a plain slab and curb (the fewest parts), or Detailed: the curb's edge "
				.. "rounded (Curb Rounding), grooves across the slab (Joints Every), and ramps down to the road at crosswalks "
				.. "and corners (Corner Ramps) with a tactile pad for people with canes (Tactile Paving).",
			targets = function()
				return T.rows("Sidewalks", { "Sidewalk Style", "Curb Rounding (studs)", "Joints Every (studs, 0 = none)",
					"Corner Ramps", "Tactile Paving" })
			end,
		},
		{
			title = "Driveways",
			tab = "Sidewalks",
			generated = true,
			text = "A driveway turns a piece of sidewalk into a way in for cars. Press Place Driveways (outlined), click your road's "
				.. "sidewalk where it starts (point A), then where it ends (point B). Driveway Style: a ramp up to the sidewalk, the "
				.. "whole sidewalk lowered, or an opening at the road's height (Show Driveway Preview shows each); Driveway Templates "
				.. "has ready-made ones. To change one later, click it with Pick Driveway, change its settings and press Apply "
				.. "Driveway Settings To Selected Driveways, or Remove Selected Driveways.",
			targets = function()
				return T.each(T.button("Sidewalks", "^Place Driveways") or T.button("Sidewalks", "^Stop Placing Driveways"),
					T.row("Sidewalks", "Driveway Style"), T.button("Sidewalks", "^Pick Driveway"))
			end,
			start = function(st)
				st.n = Driveways.count
			end,
			done = function(st)
				return Driveways.count > st.n
			end,
			progress = function()
				return "Driveway placed: not yet."
			end,
		},
		{
			title = "Bike Lanes",
			tab = "Bike Lanes",
			generated = true,
			text = "Turn on Left Bike Lane or Right Bike Lane (outlined), then press Rebuild Last Road (Build tab, outlined). "
				.. "A bike lane runs inside the road's Width beside its edge line (or, Bike Lane Position: Next To Sidewalk, "
				.. "past an emergency lane at the road's edge), in a color of its own with a bike symbol every Symbol Every "
				.. "studs; before an intersection its line turns to dashes where traffic turns across it. Each can be Two-Way "
				.. "(a line down its middle, riders each way in their own half), and a Buffer can keep it from the traffic, "
				.. "with posts or curbs in it.",
			targets = function()
				return T.each(T.row("Bike Lanes", "Left Bike Lane"), T.row("Bike Lanes", "Right Bike Lane"), tabs.buttons.Build)
			end,
			start = function(st)
				st.last = ui.built()
			end,
			done = function(st)
				return T.rebuilt(st, function(set)
					return (set.LeftBikeLane or set.RightBikeLane) == true
				end)
			end,
			progress = function(st)
				return string.format("Bike lane on: %s. Rebuilt since: %s.",
					if S.LeftBikeLane or S.RightBikeLane then "yes" else "no",
					if ui.built() ~= st.last then "yes (without one)" else "not yet")
			end,
		},
		{
			title = "Parking",
			tab = "Parking",
			generated = true,
			text = "Left Parking and Right Parking (outlined) add a parking lane along that side, inside the road's Width "
				.. "(widen the road by as much). Parking Style lays its stalls Parallel, Angled (Front-In or Back-In) or "
				.. "Perpendicular; Stall Markings draws them as lines, T-marks, hairpins or boxes, none within No Parking Near "
				.. "Intersections studs of a crosswalk or a side road. A bike lane Next To Sidewalk goes between the parking "
				.. "and the curb. Show Parking Preview shows it all.",
			targets = function()
				return T.rows("Parking", { "Left Parking", "Right Parking", "Parking Style", "Stall Markings" })
			end,
		},
		{
			title = "Transit And HOV Lanes",
			tab = "Transit / HOV",
			generated = true,
			text = "A transit (bus) lane or an HOV (carpool) lane keeps one of the road's own lanes (outlined): a transit lane "
				.. "painted red with BUS ONLY on it, an HOV lane marked with diamonds, each set off from the lane beside it by "
				.. "a line of its own (wide, double, a buffer with posts, or a barrier). Add a lane (Lanes Per Direction, "
				.. "Markings tab) to keep as many for the other traffic. Show Transit / HOV Preview shows them.",
			targets = function()
				return T.rows("Transit / HOV", { "Left Transit Lane", "Right Transit Lane", "Left HOV Lane", "Right HOV Lane" })
			end,
		},
		quick["Cross It With Another Road"],
		quick["Open The Intersections Tab"],
		{
			title = "Intersection Corners",
			tab = "Intersections",
			text = "With Auto Intersections on (outlined), roads join where they cross, or where one ends on another, with "
				.. "their surfaces within Join Within studs in height (further apart, one passes over the other). Corner "
				.. "Radius and Corner Segments round off the corners: as the one of the two built last has them.",
			targets = function()
				return T.rows("Intersections", { "Auto Intersections", "Join Within (studs)", "Corner Radius", "Corner Segments" })
			end,
		},
		{
			title = "Stop Lines And Crosswalks",
			tab = "Intersections",
			generated = true,
			text = "Stop Lines (outlined): on every approach, the minor road's only, or none. Crosswalks: Where Sidewalks are, "
				.. "Always or Never, as Zebra stripes or two Lines (Crosswalk Style), each running from curb to curb, "
				.. "Straight Across the road, following the intersection's edge, or from corner to corner at it (Crosswalk "
				.. "Path), a slanted one's stripes square to it or along the traffic (Stripe Direction), and diagonal ones "
				.. "across it (Diagonal Crosswalks). Raised Crosswalks lifts those on the ways in to the sidewalk's height, with a ramp "
				.. "either side for traffic; diagonal ones stay on the road.",
			targets = function()
				return T.rows("Intersections", {
					"Stop Lines", "Crosswalks", "Crosswalk Style", "Crosswalk Path", "Stripe Direction", "Diagonal Crosswalks",
					"Raised Crosswalks",
				})
			end,
		},
		{
			title = "Turn Lanes",
			tab = "Intersections",
			generated = true,
			text = "Each way into an intersection can have turn lanes of its own. Press Pick Approach (outlined) and click a "
				.. "road just before an intersection, on the side traffic comes in from; set Left Turn Lanes, Right Turn Lanes "
				.. "and Turn Lane Style (Existing Lanes marks the road's own lanes, Added Lanes widens the road for them), its "
				.. "Bike Lane Design (Separated, Pocket, Mixing Zone or Protected Corner) and a Slip Lane (a right turn round an "
				.. "island at its corner, a raised one or Painted: Slip Lane Island; Slip Lane Radius makes it bigger), then press "
				.. "Apply Turn Lanes To Picked Approach.",
			targets = function()
				return T.each(T.button("Intersections", "^Pick Approach"), T.row("Intersections", "Left Turn Lanes"),
					T.row("Intersections", "Right Turn Lanes"), T.row("Intersections", "Turn Lane Style"),
					T.row("Intersections", "Bike Lane Design"), T.row("Intersections", "Slip Lane"),
					T.button("Intersections", "^Apply Turn Lanes"))
			end,
		},
		{
			title = "Guide Lines",
			tab = "Intersections",
			generated = true,
			text = "Guide Lines (outlined) dash lines through an intersection from turn lanes (one or more), between them and "
				.. "beside them, curving into the lanes they turn into. Turns And Straight carries the lines between "
				.. "lanes going straight on across too.",
			targets = function()
				return T.rows("Intersections", { "Guide Lines" })
			end,
		},
		{
			title = "Speed Bumps",
			tab = "Street Features",
			generated = true,
			text = "Press Place Speed Bumps (outlined) and click a road: a bump goes across it there. Bump Style: a short Speed Bump, a "
				.. "Speed Hump, a flat-topped Speed Table, or Speed Cushions a bus can straddle; Keep Clear Of keeps it out of bike, "
				.. "transit, HOV, emergency or parking lanes, whichever you turn on. Place Speed Bumps Along Selected Roads puts one every so many studs. Show "
				.. "Speed Bump Preview shows it as set.",
			targets = function()
				return T.each(T.button("Street Features", "^Place Speed Bumps %(") or T.button("Street Features", "^Stop Placing Speed Bumps"),
					T.row("Street Features", "Bump Style"), T.row("Street Features", "Keep Clear Of Bike Lanes"),
					T.button("Street Features", "^Place Speed Bumps Along"))
			end,
			start = function(st)
				st.n = Street.count["Speed Bump"]
			end,
			done = function(st)
				return Street.count["Speed Bump"] > st.n
			end,
			progress = function()
				return "Speed bump placed: not yet."
			end,
		},
		{
			title = "Crosswalks, Manholes And Drains",
			tab = "Street Features",
			generated = true,
			text = "Further down: Place Crosswalks (outlined) puts one anywhere along a road with a click, Raised to the sidewalk's height "
				.. "or painted on the road. Manholes Along Roads and Storm Drains Along Roads (outlined, both off to begin with) give every "
				.. "road you build covers in its lanes and drains by its curbs, or place them one at a time. To change one you've placed: "
				.. "Pick Street Feature, click it, change its settings, then Apply Settings To Selected Street Features. To change those a "
				.. "road has all along it: select the road, then Apply Manhole And Drain Settings To Selected Roads.",
			targets = function()
				return T.each(T.button("Street Features", "^Place Crosswalks") or T.button("Street Features", "^Stop Placing Crosswalks"),
					T.row("Street Features", "Manholes Along Roads"), T.row("Street Features", "Storm Drains Along Roads"),
					T.button("Street Features", "^Pick Street Feature") or T.button("Street Features", "^Stop Picking"))
			end,
		},
		{
			title = "Cul-De-Sacs",
			tab = "Street Features",
			generated = true,
			text = "Place Cul-De-Sacs (outlined), then a click near a road's end, finishes it in a circle to turn round in: paved right "
				.. "across, or round an island (Island In The Middle), its sidewalk carried on round it. Driveways go round it too. Carry the "
				.. "road on from that end and the circle goes.",
			targets = function()
				return T.each(T.button("Street Features", "^Place Cul%-De%-Sacs") or T.button("Street Features", "^Stop Placing Cul%-De%-Sacs"),
					T.row("Street Features", "Island In The Middle"))
			end,
		},
		{
			title = "Emergency Lanes",
			tab = "Emergency",
			generated = true,
			text = "Left Emergency Lane and Right Emergency Lane (outlined) add an empty lane between the edge line and the "
				.. "road's edge, Emergency Lane Width wide: the same as the road, or a Custom surface with a material, color "
				.. "and texture of its own (Emergency Lane Surface).",
			targets = function()
				return T.rows("Emergency", { "Left Emergency Lane", "Right Emergency Lane", "Emergency Lane Surface" })
			end,
		},
		{
			title = "Platform",
			tab = "Platform",
			generated = true,
			text = "Platform Under Road (outlined) puts a slab under the road, for bridges, ramps and raised roads: Platform "
				.. "Depth below it, reaching Platform Overhang past each side.",
			targets = function()
				return T.rows("Platform",
					{ "Platform Under Road", "Platform Depth (below the road)", "Platform Overhang (each side)" })
			end,
		},
		{
			title = "Bridges",
			tab = "Bridges",
			generated = true,
			text = "Build: Bridge (Build tab) builds a road that's a bridge all along, of the Bridge Type (outlined): Beam, "
				.. "Truss, Arch, Suspension, Cable-Stayed, Cantilever, or Custom (your own model). Auto Bridges gives every road "
				.. "a bridge wherever it runs high over the ground. Bridge Templates fill in every bridge setting at once "
				.. "(Golden Gate Style, a railway truss, ...), and you can save your own. Each type's settings (tower height, "
				.. "suspension lines, truss pattern, arch rise, ...) show for the type chosen. Piers and towers stand clear of the roads, "
				.. "tracks and crossing gates below, ones you build later too. "
				.. "Show Bridge Preview opens a window with a sample bridge as the settings build one; pointing at a choice "
				.. "in a bridge list, or at a template, shows that one.",
			targets = function()
				return T.each(T.row("Bridges", "Bridge Type"), T.row("Bridges", "Auto Bridges (where raised)"),
					T.button("Bridges", "^Show Bridge Preview"), T.row("Bridges", "Template"),
					T.button("Bridges", "^Apply Bridge Template"))
			end,
		},
		{
			title = "Tunnels",
			tab = "Tunnels",
			generated = true,
			text = "Build: Tunnel (Build tab) builds a road that's a tunnel all along, of the Tunnel Type (outlined): Box, "
				.. "Arch, Horseshoe, Circular, Gallery, Rock (carved out of the terrain), or Custom (your own model). Auto "
				.. "Tunnels gives every road a tunnel wherever terrain or parts lie over it. What's in its way is cleared as "
				.. "it's built (Parts In The Way: Cut Out cuts the tunnel's shape out of parts; Undo puts it all back). "
				.. "Further down: walkways, a middle support, portals, lights and fans, looks, and what each kind of tunnel "
				.. "part is named. Tunnel Templates fill in every tunnel setting at once, and you can save your own. Show "
				.. "Tunnel Preview opens a window with a sample tunnel as the settings build one.",
			targets = function()
				return T.each(T.row("Tunnels", "Tunnel Type"), T.row("Tunnels", "Auto Tunnels (where covered)"),
					T.row("Tunnels", "Parts In The Way"), T.button("Tunnels", "^Show Tunnel Preview"),
					T.row("Tunnels", "Template"), T.button("Tunnels", "^Apply Tunnel Template"))
			end,
		},
		{
			title = "Highway Ramps",
			tab = "Ramps",
			generated = true,
			text = "For an exit or entrance, set Build (Build tab) to Highway Ramp, press Place Ramp Points, click the "
				.. "highway near its edge where the ramp leaves it, then along the ramp in driving order (an entrance finishes "
				.. "on the highway instead), and press Build Ramp From Placed Points. Ramp Lanes, Taper Length and Merge / Exit "
				.. "Lane Length (outlined) set the lanes it adds beside the highway; Apply Lengths To Selected Ramps changes "
				.. "built ones. A ramp looks as the highway it joins does (its material, sidewalks, barriers): change that one, and its "
				.. "ramps follow.",
			targets = function()
				return T.each(T.row("Ramps", "Ramp Lanes"), T.row("Ramps", "Taper Length (per lane)"),
					T.row("Ramps", "Merge / Exit Lane Length (per lane)"), T.button("Ramps", "^Apply Lengths To Selected Ramps"))
			end,
		},
		{
			title = "Roundabouts",
			tab = "Roundabouts",
			generated = true,
			text = "Set Build (Build tab) to Roundabout, press Place Roundabouts and click where each goes: on an "
				.. "intersection, its roads join it as entries, with yield lines. Outer Radius, Ring Lanes and Island "
				.. "(outlined) set its size and look; Entry Arrows marks an arrow in each lane coming in (Entry Arrow Style: "
				.. "Right Turn, Lane Use or Fish-Hook).",
			targets = function()
				return T.rows("Roundabouts", { "Outer Radius (0 = auto)", "Ring Lanes", "Island", "Yield Lines", "Entry Arrows",
					"Entry Arrow Style" })
			end,
		},
		{
			title = "Rails",
			tab = "Rails",
			text = "Set Build (Build tab) to Railway to build a track through points you place. Here: how many Tracks run side "
				.. "by side, how far apart, and their Gauge; the Track Bed (outlined): ballast and sleepers, a concrete slab, "
				.. "street paving as a tram's, grass, or the bare ground; then the rails' and sleepers' shapes and looks. Banked "
				.. "Track leans it into its curves, as steeply as Track Design Speed needs. Show "
				.. "Rail Preview opens a window with a piece of it. Apply Rail Settings To Selected Tracks changes built ones.",
			targets = function()
				return T.each(T.row("Rails", "Tracks (side by side)"), T.row("Rails", "Gauge (between the rails)"),
					T.row("Rails", "Banked Track"), T.row("Rails", "Track Bed"), T.button("Rails", "^Show Rail Preview"),
					T.button("Rails", "^Apply Rail Settings To Selected Tracks"))
			end,
		},
		{
			title = "Level Crossings",
			tab = "Level Crossings",
			text = "Where a track crosses a road at its height, the road rises to the rails and is paved across them in Crossing "
				.. "Surface. Everything else there is yours to turn on (outlined): Warning Signs, Flashing Lights and Gates, in "
				.. "the Style you pick; below them, stop lines, approach markings, a yellow box and tactile paving; and Working "
				.. "Lights And Gates, a script that closes the crossing when something tagged as a train comes near. Apply To "
				.. "Selected Crossing Only gives one crossing settings of its own.",
			targets = function()
				return T.each(T.row("Level Crossings", "Crossing Surface"), T.row("Level Crossings", "Style"),
					T.row("Level Crossings", "Warning Signs"), T.row("Level Crossings", "Flashing Lights"),
					T.row("Level Crossings", "Gates"), T.button("Level Crossings", "^Show Level Crossing Preview"),
					T.row("Level Crossings", "Working Lights And Gates"))
			end,
		},
		{
			title = "Rail Bridges, Tunnels And Switches",
			tab = "Rails",
			text = "Build: Rail Bridge or Rail Tunnel (Build tab) builds a track that's one all along, of the type on the Bridges or "
				.. "Tunnels tab; with Auto Bridges and Auto Tunnels on, plain tracks get them where they run high, or under something. "
				.. "Walkways On Bridges (outlined) adds a walkway and railing each side. To join tracks, start one on another's end, and "
				.. "it goes on from it, or on its side: it branches off by a switch, set the way Switches Set says, with a motor or lever "
				.. "by it if you pick one.",
			targets = function()
				return T.rows("Rails", { "Walkways On Bridges", "Track Switches", "Switches Set", "Switch Gear" })
			end,
		},
		{
			title = "Wires And Signals",
			tab = "Wires / Signals",
			text = "What stands beside your tracks, each off until you turn it on (outlined): Overhead Wires, on masts beside the "
				.. "tracks, between them or as portals; Rail Signals in five looks, which can work by themselves in your game (Working "
				.. "Signals); and Buffer Stops at the end of the line. They keep off roads, crossings and platforms, and make way for "
				.. "what you build there later. The Apply buttons give them to tracks you've built.",
			targets = function()
				return T.each(T.row("Wires / Signals", "Overhead Wires"), T.row("Wires / Signals", "Masts"),
					T.row("Wires / Signals", "Rail Signals"), T.row("Wires / Signals", "Signal Style"),
					T.row("Wires / Signals", "Buffer Stops"), T.button("Wires / Signals", "^Apply Wires To Selected Tracks"))
			end,
		},
		{
			title = "Tram Lines",
			tab = "Trams",
			text = "Set Build (Build tab) to Tram Line and click along the streets it follows, or select roads and press Lay Tram "
				.. "Tracks Along Selected Roads (outlined). Its rails lie flush in the lanes Run Along picks, turning at intersections; "
				.. "Track Paving and Tram Wires are None until you pick one. Build a street again and its tracks follow. To leave the "
				.. "street, start a railway on the line's end.",
			targets = function()
				return T.each(T.row("Trams", "Tracks"), T.row("Trams", "Run Along"), T.button("Trams", "^Lay Tram Tracks"),
					T.row("Trams", "Track Paving"), T.row("Trams", "Tram Wires"), T.button("Trams", "^Show Tram Preview"))
			end,
		},
		{
			title = "Stations",
			tab = "Stations / Stops",
			text = "Set Build (Build tab) to Station, press Place Stations and click on a railway track where each goes. Here "
				.. "(outlined): its name, which sides its Platforms are on, how long and high, ramps or stairs at their ends, and "
				.. "Shelters or a Canopy over them; below, benches, lights and name boards. Each keeps its own; Show Station Preview "
				.. "opens a window with one as set.",
			targets = function()
				return T.each(T.row("Stations / Stops", "Station Name"), T.row("Stations / Stops", "Platforms"),
					T.row("Stations / Stops", "Platform Length"), T.row("Stations / Stops", "Platform Ends"),
					T.row("Stations / Stops", "Platform Roof"), T.button("Stations / Stops", "^Show Station Preview"))
			end,
		},
		{
			title = "Tram And Bus Stops",
			tab = "Stations / Stops",
			text = "Build: Tram Stop, then click on a street with a tram line: a low platform for each direction, by the curb or as an "
				.. "island. Build: Bus Stop, then click on the side of a road: a sign, shelter and bench on its sidewalk, or on a pad of "
				.. "their own; Bus Stop Marking (outlined) paints a box on the road, None until you pick one. Shelter Walls and the "
				.. "colors under it are for every stop. Apply Stop Settings To Selected Stops changes built ones.",
			targets = function()
				return T.each(T.row("Stations / Stops", "Tram Platforms"), T.row("Stations / Stops", "Bus Stop Shelter"),
					T.row("Stations / Stops", "Bus Stop Marking"), T.row("Stations / Stops", "Shelter Walls"),
					T.button("Stations / Stops", "^Apply Stop Settings"))
			end,
		},
		{
			title = "Templates And Your Own Models",
			tab = "Stations / Stops",
			text = "On this tab and each of the rail tabs: Template (outlined) fills in every setting at once, and Save As Template "
				.. "keeps yours. Under Your Own Models, pick what you have a model for in Piece (a shelter, a whole bus stop, ...), select "
				.. "it in the Workspace and press Use Selected Model: it's built from then on. Turn Model turns it if it faces the wrong "
				.. "way; Insert Example Model gives you the built-in one to change, labelled with what matters.",
			targets = function()
				return T.each(T.row("Stations / Stops", "Template"), T.button("Stations / Stops", "^Save As Template"),
					T.row("Stations / Stops", "Piece"), T.button("Stations / Stops", "^Use Selected Model"),
					T.button("Stations / Stops", "^Turn Model"), T.button("Stations / Stops", "^Insert Example Model"))
			end,
		},
		{
			title = "Traffic Lights",
			tab = "Traffic Lights",
			text = "Press Place Traffic Lights (outlined) and click an intersection: it gets lights that fit its lanes. For every intersection "
				.. "of some roads, select those and press Put Traffic Lights On Selected Roads. Lights On: arms over the road, posts beside it, or "
				.. "wires across it. Further down (outlined): Pedestrian Signals, off until you turn them on, and Working Lights, a script that "
				.. "changes the lights while your game is played; under it, how long each light lasts. Show Traffic Light Preview shows them as "
				.. "set. The templates at the top of the tab have ready-made ones, for several countries.",
			targets = function()
				return T.each(T.button("Traffic Lights", "^Place Traffic Lights") or T.button("Traffic Lights", "^Stop Placing Traffic Lights"),
					T.button("Traffic Lights", "^Put Traffic Lights On Selected Roads"), T.row("Traffic Lights", "Lights On"),
					T.row("Traffic Lights", "Pedestrian Signals"), T.row("Traffic Lights", "Working Lights"),
					T.button("Traffic Lights", "^Show Traffic Light Preview"))
			end,
			start = function(st)
				st.n = LightsTab.count
			end,
			done = function(st)
				return LightsTab.count > st.n
			end,
			progress = function()
				return "Traffic lights placed: not yet."
			end,
		},
		{
			title = "Road Signs",
			tab = "Road Signs",
			text = "Pick a kind in Sign (outlined), press Place Signs and click the side of a road where each one goes: it faces the cars that "
				.. "come along that side. Below that: stop or yield signs for a whole intersection at once, the settings of the kind you've "
				.. "picked, and those of every sign (its style, its size, how far it is from the road). A Speed Reminder Sign shows drivers how "
				.. "fast they're going while your game is played. Show Road Sign Preview shows the one you've picked.",
			targets = function()
				return T.each(T.row("Road Signs", "Sign"), T.button("Road Signs", "^Place Signs") or T.button("Road Signs", "^Stop Placing Signs"),
					T.row("Road Signs", "Signs For An Intersection"),
					T.button("Road Signs", "^Put Signs At An Intersection") or T.button("Road Signs", "^Stop Putting Signs"),
					T.row("Road Signs", "Sign Style"), T.button("Road Signs", "^Show Road Sign Preview"))
			end,
			start = function(st)
				st.n = SignsTab.count
			end,
			done = function(st)
				return SignsTab.count > st.n
			end,
			progress = function()
				return "Sign placed: not yet."
			end,
		},
		{
			title = "AI Traffic",
			tab = "AI Traffic",
			text = "Cars that drive along your roads by themselves. Make Traffic Nodes On All Roads (outlined) puts small markers along every "
				.. "lane of the roads you've built, each leading to the next, through intersections, roundabouts and ramps too. Then Add "
				.. "Traffic Script puts in a script, and a few example cars, that drives them along when you press Play. For cars of your own, "
				.. "select their models and press Use Selected Models As Cars. Speed Limit is how fast they go; under Selected Roads you can give "
				.. "a road a limit of its own, or keep traffic off it. They stop at your traffic lights, and go by your stop, yield and speed limit "
				.. "signs.",
			targets = function()
				return T.each(T.row("AI Traffic", "Speed Limit (studs / second)"), T.button("AI Traffic", "^Make Traffic Nodes On All Roads"),
					T.button("AI Traffic", "^Keep Traffic Off Selected Roads"), T.row("AI Traffic", "Cars At Once"),
					T.button("AI Traffic", "^Add Traffic Script"), T.button("AI Traffic", "^Use Selected Models As Cars"))
			end,
		},
		{
			title = "How AI Cars Drive",
			tab = "AI Cars",
			text = "This tab says how the cars of the AI Traffic tab drive. Pick a Template (outlined) and press Apply Template for a quiet town or "
				.. "a busy city, or set each thing yourself: Cars Come In (where they start), Lane Changes, Turn Signals And Brake Lights, "
				.. "Headlights and more. Then press Update Traffic Script: only then do the cars in your place drive that way.",
			targets = function()
				return T.each(T.row("AI Cars", "Template"), T.row("AI Cars", "Cars Come In"), T.row("AI Cars", "Lane Changes"),
					T.row("AI Cars", "Turn Signals And Brake Lights"), T.row("AI Cars", "Headlights"),
					T.button("AI Cars", "^Update Traffic Script"))
			end,
		},
		{
			title = "Car Models And Busy Roads",
			tab = "AI Cars",
			text = "Selected Car Models: select one or more of your car models in ServerStorage, say what each is (Kind) and how common it is "
				.. "(outlined), then press Apply To Selected Car Models. Selected Roads: select roads and give them more traffic or less with Traffic "
				.. "Amount, let only some kinds of car in with Who May Drive Here, or press Close Selected Roads: no cars drive in there until you "
				.. "open them again.",
			targets = function()
				return T.each(T.row("AI Cars", "Kind"), T.row("AI Cars", "How Common (%)"), T.button("AI Cars", "^Apply To Selected Car Models"),
					T.row("AI Cars", "Traffic Amount (%)"), T.row("AI Cars", "Who May Drive Here"), T.button("AI Cars", "^Close Selected Roads"))
			end,
		},
		{
			title = "Lights And Signs You Have Already",
			tab = "AI Cars",
			text = "AI cars can stop at traffic lights Road Builder didn't make: select them and press Connect Selected Traffic Lights (outlined). "
				.. "Each finds its lanes by itself. Did one get them wrong? Select it, press Pick Lanes and click a lane to add it or take it away. "
				.. "For a sign model of your own, select it, pick what it is in Use Them As and press Use Selected Models As Signs. The lights and "
				.. "signs you've built with Road Builder need none of this.",
			targets = function()
				return T.each(T.button("AI Cars", "^Connect Selected Traffic Lights"),
					T.button("AI Cars", "^Pick Lanes") or T.button("AI Cars", "^Stop Picking Lanes"), T.row("AI Cars", "Use Them As"),
					T.button("AI Cars", "^Use Selected Models As Signs"))
			end,
		},
		{
			title = "Bus Routes And People",
			tab = "AI Cars",
			text = "Routes: type a name, press New Route (outlined), click the stops in order, bus stops or places on a road, then press Finish Route: "
				.. "a bus drives from one to the next, over and over. People: press Make Walking Paths On All Roads, then Insert Example People, set "
				.. "People At Once and press Update Traffic Script: they walk along your sidewalks and wait at the crosswalks. At the very bottom, for "
				.. "those who write scripts: Insert Example Script shows how a script of yours can work the traffic.",
			targets = function()
				return T.each(T.row("AI Cars", "Route Name"),
					T.button("AI Cars", "^New Route") or T.button("AI Cars", "^Cancel This Route") or T.button("AI Cars", "^Go On With This Route"),
					T.button("AI Cars", "^Finish Route"), T.button("AI Cars", "^Make Walking Paths On All Roads"),
					T.button("AI Cars", "^Insert Example People"), T.row("AI Cars", "People At Once"), T.button("AI Cars", "^Insert Example Script"))
			end,
		},
		{
			title = "Union Parts",
			tab = "Unions / MeshParts",
			template = true,
			text = "Union Parts (outlined, off by default) merges a Model Template road's parts of one look into unions after "
				.. "it's built: far fewer instances, at a slower build. A union can't be edited part by part: change a road by "
				.. "rebuilding it. (A Generated road's pieces are merged by setting their kinds to Union instead.)",
			targets = function()
				return T.each(T.row("Unions / MeshParts", "Union Parts"))
			end,
		},
		-- (a copy from the Creator Store has no Generated Mesh: see Config.CLOUD_PLUGIN)
		if Config.CLOUD_PLUGIN then {
			title = "Part, Union Or MeshPart",
			tab = "Unions / MeshParts",
			generated = true,
			text = "Each kind of piece (road, lines, barriers, sidewalks and the rest) can be built from Parts, Parts merged "
				.. "into unions after it's built (Union: the fewest instances) or plain "
				.. "MeshParts (outlined), and so can tracks, tram lines, wires, signals, crossing gates, stops, traffic lights and road signs, "
				.. "under Rails, Stops, Lights And Signs (each on its own tab too: Part, Union Or MeshPart there). Set All To ... sets every "
				.. "kind. Road Uses Custom Mesh "
				.. "and Lines Use Custom Mesh build them from a mesh of your own instead.",
			targets = function()
				return T.each(T.row("Unions / MeshParts", "Road (and intersections, ramps)"), T.row("Unions / MeshParts", "Railway Tracks"),
					T.button("Unions / MeshParts", "^Set All To Union"),
					T.button("Unions / MeshParts", "^Set All To MeshPart"),
					T.row("Unions / MeshParts", "Road Uses Custom Mesh"))
			end,
		} else {
			title = "Part, Union, MeshPart Or Generated Mesh",
			tab = "Unions / MeshParts",
			generated = true,
			text = "Each kind of piece (road, lines, barriers, sidewalks and the rest) can be built from Parts, Parts merged "
				.. "into unions after it's built (Union: the fewest instances), plain MeshParts (outlined) or "
				.. "Generated Mesh: its parts made into meshes after each build and uploaded to Roblox (a warning shows what "
				.. "can go wrong first: uploads to your account, upload limits; Generated Mesh Collision keeps the parts "
				.. "underneath for collision or lets the meshes collide). So can tracks, tram lines, wires, signals, crossing gates, stops, "
				.. "traffic lights and road signs, under Rails, Stops, Lights And Signs (each on its own tab too: Part, Union Or Mesh there). "
				.. "Set All To ... sets every kind. "
				.. "Road Uses Custom Mesh and Lines Use Custom Mesh build them from a mesh of your own instead.",
			targets = function()
				return T.each(T.row("Unions / MeshParts", "Road (and intersections, ramps)"), T.row("Unions / MeshParts", "Railway Tracks"),
					T.button("Unions / MeshParts", "^Set All To Generated Mesh"),
					T.button("Unions / MeshParts", "^Set All To Union"),
					T.button("Unions / MeshParts", "^Set All To MeshPart"),
					T.row("Unions / MeshParts", "Generated Mesh Collision"),
					T.row("Unions / MeshParts", "Road Uses Custom Mesh"))
			end,
		},
		{
			title = "Detail Presets",
			tab = "Advanced",
			text = "Detail Preset (outlined) sets how much detail roads are built with, several settings on several tabs at once: "
				.. "Simple for the fewest parts, Detailed for the most detail, Standard as they come. The next road you build or "
				.. "rebuild has it.",
			targets = function()
				return T.each(T.button("Advanced", "^Detail Preset: Simple"), T.button("Advanced", "^Detail Preset: Standard"),
					T.button("Advanced", "^Detail Preset: Detailed"))
			end,
		},
		{
			title = "Path Settings",
			tab = "Advanced",
			text = "On Advanced, under Advanced Settings (Path): how the points become a path. Smooth Curves (outlined) "
				.. "rounds the road through "
				.. "them (off: straight pieces between them); Simplify Curves & Inclines builds it from far fewer parts; Smooth "
				.. "Climbing Bends keeps hills and climbing bends free of steps; Closed Loop joins the last point back to the "
				.. "first; Height Offset is how far above the points the road's surface lies.",
			targets = function()
				return T.rows("Advanced",
					{ "Smooth Curves", "Simplify Curves & Inclines", "Smooth Climbing Bends", "Closed Loop", "Height Offset" })
			end,
		},
		{
			title = "Advanced",
			tab = "Advanced",
			text = "Fine tuning (under Path): levels, marking heights, barrier joints, intersection angles, placed point bars and "
				.. "more, kept with each road like its other settings. The defaults suit nearly every road; Reset Advanced "
				.. "Settings (outlined) puts them back. Changed too much to find your way back? Reset All Settings (outlined) puts "
				.. "every setting on every tab back to its default. At the top of the tab: Descriptions (outlined) shows each note in a line "
				.. "(Short) or in full (Full); Preview Windows (outlined) turns all the preview windows off, for a computer whose "
				.. "graphics struggle with them; "
				-- (a copy from the Creator Store has no Check For Updates: see Updates)
				.. (if Config.CLOUD_PLUGIN
					then ""
					else "Check For Updates (outlined) has the panel tell you when a newer Road Builder is out, and get it "
						.. "(Check For Updates Now looks at once); ")
				.. "and the Output Window's Errors, Warnings and General Logs (outlined) set what Road Builder writes in "
				.. "Studio's Output.",
			targets = function()
				if Config.CLOUD_PLUGIN then
					return T.each(T.row("Advanced", "Descriptions"), T.row("Advanced", "Preview Windows"),
						T.row("Advanced", "Errors"), T.row("Advanced", "Warnings"), T.row("Advanced", "General Logs"),
						T.row("Advanced", "Level Flat Bends"), T.button("Advanced", "^Reset Advanced Settings"),
						T.button("Advanced", "^Reset All Settings"))
				end
				return T.each(T.row("Advanced", "Descriptions"), T.row("Advanced", "Preview Windows"),
					T.row("Advanced", "Check For Updates"), T.row("Advanced", "Errors"), T.row("Advanced", "Warnings"),
					T.row("Advanced", "General Logs"), T.row("Advanced", "Level Flat Bends"),
					T.button("Advanced", "^Reset Advanced Settings"), T.button("Advanced", "^Reset All Settings"))
			end,
		},
		quick["Save Road Points"],
		{
			title = "Example Roads",
			tab = "Build",
			text = "Insert Example Roads (outlined) builds a set of every kind of road round the camera's focus: a divided "
				.. "highway with an exit and an entrance, intersections with turn lanes, a roundabout, a street with a speed hump, a raised "
				.. "crosswalk and a cul-de-sac, traffic lights and road signs, a tram line, bus and tram stops, "
				.. "and a railway over two level crossings with a station, and labels saying what made each. Select any part of one and "
				.. "press Use Selected Road's Settings to build like it. They're a good place to try AI Traffic and AI Cars too: there's a busy "
				.. "road, a closed one and a bus route among them.",
			targets = function()
				return T.each(T.button("Build", "^Insert Example Roads"))
			end,
		},
		quick["All Done"],
	}

	widget:GetPropertyChangedSignal("Enabled"):Connect(function()
		if widget.Enabled then
			T.offer()
		end
	end)
	if widget.Enabled then
		T.offer()
	end
	return T
end

return {}
