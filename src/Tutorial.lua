--[[
	Tutorial: The tutorial (PanelParts.tutorial): a list of short lessons one picks from, each of which has one do a thing, a step at a time. The
	lessons themselves are in LessonsStart, LessonsStreets, LessonsBigger, LessonsTraffic, LessonsTrains and LessonsCity (how one is written: see T.lessons, below); this is the card they're
	shown in, over the panel's status: the list with its search, the steps, what they name outlined, and what's kept of them.
]]

local PluginRef = require(script.Parent.PluginRef)
local BuildKinds = require(script.Parent.BuildKinds)
local Config = require(script.Parent.Config)
local Features = require(script.Parent.Features)
local PlacedPoints = require(script.Parent.PlacedPoints)
local Places = require(script.Parent.Places)
local Examples = require(script.Parent.Examples)
-- (in the order the list has them)
local LESSONS = {
	require(script.Parent.LessonsStart), require(script.Parent.LessonsStreets), require(script.Parent.LessonsBigger), require(script.Parent.LessonsTrains),
	require(script.Parent.LessonsTraffic), require(script.Parent.LessonsCity),
}

local plugin = PluginRef.plugin
local POINTS_FOLDER = Config.POINTS_FOLDER
local S = Config.S
local Selection = Config.Selection
local SavedPoints = PlacedPoints.SavedPoints
local PanelParts = Examples.PanelParts

-- (T: the tutorial of the panel there is)
local Tutorial: any = { T = nil }

-- What's kept on this computer: whether it has been offered; which lessons are done; those that were left, each at which step, the last one last; and
-- which steps of a lesson were skipped: { done = { [id] = true }, left = { { id, step (its title) } }, skipped = { [id] = { [title] = true } } }.
local SEEN, KEPT = "RoadBuilder_TutorialSeen", "RoadBuilder_Lessons"
-- the card's buttons, from the left (Next is the blue one: what goes on; Skip stands there instead while there's something to be done)
local BUTTONS = { "Back", "Skip", "Next", "Lessons", "Quit" }
local UP, DOWN = "\u{25B2}", "\u{25BC}"
-- how high the list may be, at least and at most; its scroll bar, the room between its rows, and for what's said at a row's right
local LEAST, MOST, BAR, GAP, STATE = 140, 420, 6, 2, 72
-- how long a step that's been done stays (seconds)
local STAYS = 1

local ESCAPES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;" }
local function rich(text: string): string
	return (string.gsub(text, "[&<>]", ESCAPES))
end

-- The tutorial of a panel. ui: the panel's tabs, theme, newLabel, statusLabel, setStatus, scroll and widget, and its last build and what it builds
-- (built(), kind(): lastBuild, buildKind; shown(kind): what that's called there).
function PanelParts.tutorial(ui: any): any
	local tabs, theme, scroll, widget = ui.tabs, ui.theme, ui.scroll, ui.widget
	local TextService = game:GetService("TextService")
	local C = Enum.StudioStyleGuideColor
	-- face: what the card shows: "welcome", "list", "step", "steps" (those of the lesson that's on) or "end"; nil: it's hidden
	-- lesson, at, step, state: the lesson that's on, which of its steps is up (of lesson.all), and what that keeps; names: what its text names
	-- (see T.read); done, auto: whether it's been done, and since it came up; seen: the steps that have been up, which stay in the lesson; refused:
	-- the tabs that are off (see Features) and weren't wanted on for it; did: the steps that have been done; skipped: those that were skipped, each
	-- with its state; again: whether it's just those one goes through; lack: the step to go back to first (see T.ground)
	local T: any = {
		face = nil, lesson = nil, at = 0, step = nil, state = nil, names = {}, seen = {}, refused = {}, did = {}, skipped = {}, again = false, lack = nil,
		visit = 0, gen = 0, ticks = 0, strokes = {}, marked = {}, press = {}, pool = {}, entries = {},
	}
	Tutorial.T = T

	--------------------------------------------------------------------------------
	-- The card
	--------------------------------------------------------------------------------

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
	do
		-- (which lesson, and step: a link that lists its steps)
		local where = Instance.new("TextButton")
		where.Name = "where"
		where.LayoutOrder = 1
		where.BackgroundTransparency = 1
		where.Size = UDim2.fromScale(1, 0)
		where.AutomaticSize = Enum.AutomaticSize.Y
		where.Font = Enum.Font.SourceSansSemibold
		where.TextSize = 13
		where.TextWrapped = true
		where.TextXAlignment = Enum.TextXAlignment.Left
		theme(where, "TextColor3", C.LinkText)
		where.Parent = card
		T.where = where
		-- its title, what to do, and how far along that is
		for k, name in { "title", "body", "hint" } do
			local l = ui.newLabel("", k == 1)
			l.Name = name
			l.LayoutOrder = if k == 1 then 2 else 3 + k
			l.Size = UDim2.fromScale(1, 0)
			l.AutomaticSize = Enum.AutomaticSize.Y
			l.RichText = k == 2
			l.Parent = card
			T[name] = l
		end
		T.hint.Font = Enum.Font.SourceSansSemibold
		local search = Instance.new("TextBox")
		search.Name = "search"
		search.LayoutOrder = 3
		search.Size = UDim2.new(1, 0, 0, 22)
		search.Font = Enum.Font.SourceSans
		search.TextSize = 14
		search.TextXAlignment = Enum.TextXAlignment.Left
		search.BorderSizePixel = 1
		search.ClearTextOnFocus = false
		search.Text = ""
		search.PlaceholderText = "Search, for example: custom model"
		theme(search, "TextColor3", C.MainText)
		theme(search, "BorderColor3", C.Border)
		theme(search, "BackgroundColor3", C.InputFieldBackground)
		local side = Instance.new("UIPadding")
		side.PaddingLeft, side.PaddingRight = UDim.new(0, 6), UDim.new(0, 6)
		side.Parent = search
		search.Parent = card
		T.search = search
		local list = Instance.new("ScrollingFrame")
		list.Name = "list"
		list.LayoutOrder = 4
		list.BackgroundTransparency = 1
		list.BorderSizePixel = 0
		list.ScrollBarThickness = BAR
		list.ScrollingDirection = Enum.ScrollingDirection.Y
		list.Size = UDim2.new(1, 0, 0, LEAST)
		list.CanvasSize = UDim2.new()
		local down = Instance.new("UIListLayout")
		down.SortOrder = Enum.SortOrder.LayoutOrder
		down.Padding = UDim.new(0, GAP)
		down.Parent = list
		list.Parent = card
		T.list = list
		local strip = Instance.new("Frame")
		strip.Name = "buttons"
		strip.BackgroundTransparency = 1
		strip.LayoutOrder = 7
		strip.Size = UDim2.new(1, 0, 0, 28)
		strip.Parent = card
		local over = Instance.new("UIPadding")
		over.PaddingTop = UDim.new(0, 4)
		over.Parent = strip
		local across = Instance.new("UIListLayout")
		across.FillDirection = Enum.FillDirection.Horizontal
		across.SortOrder = Enum.SortOrder.LayoutOrder
		across.Padding = UDim.new(0, 6)
		across.Parent = strip
		for k, name in BUTTONS do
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
			b.MouseButton1Click:Connect(function()
				if T.press[name] then
					T.press[name]()
				end
			end)
			b.Parent = strip
			T[name] = b
		end
	end

	-- Shows the card as `face`: with these texts, and nothing where there's none; and these buttons: { [name] = { what it says, what it does } }, as
	-- wide as each other across it.
	function T.show(face: string?, texts: { [string]: string }?, buttons: { [string]: { any } }?)
		T.face = face
		card.Visible = face ~= nil
		for _, name in { "where", "title", "body", "hint" } do
			local text = texts and texts[name]
			T[name].Visible = text ~= nil
			T[name].Text = text or ""
		end
		-- (what's said at a lesson's end stands over the steps that were skipped)
		T.body.LayoutOrder = if face == "end" then 3 else 5
		T.list.Visible = face == "list" or face == "steps"
		T.search.Visible = face == "list" and T.only == nil
		local shown = 0
		for _, name in BUTTONS do
			local b = buttons and buttons[name]
			T[name].Visible = b ~= nil
			T[name].Text = if b then b[1] else ""
			T.press[name] = if b then b[2] else nil
			shown += if b then 1 else 0
		end
		for _, name in BUTTONS do
			T[name].Size = UDim2.new(1 / math.max(shown, 1), -6 * (shown - 1) / math.max(shown, 1), 1, 0)
		end
	end

	-- The list's rows, made as they're needed and used again: { button, state (the label at its right), pad, press }.
	local function rowAt(k: number): any
		if T.pool[k] then
			return T.pool[k]
		end
		local b = Instance.new("TextButton")
		b.Name = "Row"
		b.LayoutOrder = k
		b.BorderSizePixel = 0
		b.TextSize = 14
		b.TextWrapped = true
		b.TextXAlignment = Enum.TextXAlignment.Left
		theme(b, "BackgroundColor3", C.MainBackground)
		theme(b, "TextColor3", C.MainText)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 6)
		pad.Parent = b
		local state = ui.newLabel("", false, C.LinkText)
		state.Name = "State"
		state.TextSize = 13
		state.TextXAlignment = Enum.TextXAlignment.Right
		state.Position = UDim2.fromScale(1, 0)
		state.Size = UDim2.new(0, STATE, 1, 0)
		state.Parent = b
		b.Parent = T.list
		local r: any = { button = b, state = state, pad = pad, press = nil }
		b.MouseButton1Click:Connect(function()
			if r.press then
				r.press()
			end
		end)
		T.pool[k] = r
		return r
	end
	-- How high each row is, for all of its text; and the list, as high as the panel allows.
	function T.fit()
		local wide = widget.AbsoluteSize.X - 32 - BAR
		local all = GAP * math.max(#T.entries - 1, 0)
		for k, e in T.entries do
			local b = T.pool[k].button
			local room = wide - 12 - (if e.state then STATE else 0)
			local high = TextService:GetTextSize(e.text, 14, b.Font, Vector2.new(math.max(room, 40), 10000)).Y
			high = math.max(math.ceil(high / 14 - 0.1), 1) * 14 + 8
			b.Size = UDim2.new(1, -BAR, 0, high)
			all += high
		end
		T.list.CanvasSize = UDim2.fromOffset(0, all)
		T.list.Size = UDim2.new(1, 0, 0, math.min(all, math.clamp(math.floor(widget.AbsoluteSize.Y / 2), LEAST, MOST)))
	end
	-- Puts these in it: each { text, state (nil: nothing is said at its right), press (what a click does; nil: a heading, or if it's a note, just
	-- that) }.
	function T.fill(entries: { any })
		T.entries = entries
		for k, e in entries do
			local r = rowAt(k)
			r.press = e.press
			r.button.Text = e.text
			r.button.Font = if e.press or e.note then Enum.Font.SourceSans else Enum.Font.SourceSansBold
			r.button.BackgroundTransparency = if e.press then 0 else 1
			r.button.AutoButtonColor = e.press ~= nil
			r.button.Visible = true
			r.state.Text = e.state or ""
			r.state.Visible = e.state ~= nil
			r.pad.PaddingRight = UDim.new(0, if e.state then STATE + 6 else 6)
		end
		for k = #entries + 1, #T.pool do
			T.pool[k].button.Visible = false
		end
		T.list.CanvasPosition = Vector2.new(0, 0)
		T.fit()
	end
	widget:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if T.list.Visible then
			T.fit()
		end
	end)

	--------------------------------------------------------------------------------
	-- What lessons are made with
	--------------------------------------------------------------------------------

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
	-- what's selected in Studio: the first of that class (without: the first of all)
	function T.selected(class: string?): any
		for _, inst in Selection:Get() do
			if not class or inst:IsA(class) then
				return inst
			end
		end
		return nil
	end
	-- whether something has been built, or built again, since the step came up (st: its state): with settings ok holds for
	function T.rebuilt(st: any, ok: ((any) -> boolean)?): boolean
		local built = ui.built()
		return built ~= st.last and built ~= nil and (ok == nil or (built.settings ~= nil and ok(built.settings)))
	end
	-- whether any of these settings has been changed since then
	function T.changed(st: any, ...: string): boolean
		for _, key in { ... } do
			if S[key] ~= st.was[key] then
				return true
			end
		end
		return false
	end

	-- Has steps of a lesson (by their titles) say text while what they go by isn't there (see lacks, below).
	T.lost = {}
	function T.needs(lesson: any, there: () -> boolean, text: string, titles: { string })
		for _, title in titles do
			local found = false
			for _, step in lesson.steps do
				if step.title == title then
					found = true
					step.lacks = function(): string?
						return if there() then nil else text
					end
				end
			end
			-- (one that isn't there: a test says so)
			table.insert(T.lost, if found then nil else lesson.id .. " > " .. title)
		end
	end

	-- What a page is called where one clicks it: its row in the list of its place, or that place's own name, if it's the same. (A text says where it is itself:
	-- "Rail > {Trams}", as every text on the panel does.)
	local called: { [string]: string } = {}
	for _, place in Places.LIST do
		for _, page in place.pages do
			called[page[1]] = called[page[1]] or (if page.part or page[1] == place.name then nil else page.shown) or nil
		end
	end
	-- A step's text read: as it's shown (rich text, the names in it bold), as it's searched and counted (plain), and those names, in order:
	--   [Label]: a control on the step's tab, `tab`: { tab, labels }: a button whose text begins so, or the row with that label; [A|B]: one that
	--   goes by either, shown as the first; [Tab:Label]: one on another tab
	--   {Tab}: the way to that page: its place in the column, then its row: { tab, button = true }
	function T.read(text: string, tab: string?): (string, string, { any })
		local shown, plain, names, i = "", "", {}, 1
		while true do
			local a = string.find(text, "[%[{]", i)
			local b = a and string.find(text, if string.sub(text, a, a) == "[" then "]" else "}", a + 1, true)
			if not (a and b) then
				break
			end
			local name = string.sub(text, a + 1, b - 1)
			if string.sub(text, a, a) == "{" then
				table.insert(names, { tab = name, button = true, shown = called[name] or name })
				name = called[name] or name
			else
				local other, label = string.match(name, "^([^:]+):(.+)$")
				local away = other ~= nil and tabs.buttons[other] ~= nil
				local labels = string.split(if away then label :: string else name, "|")
				name = labels[1]
				table.insert(names, { tab = if away then other else tab, labels = labels, shown = name })
			end
			local before = string.sub(text, i, a - 1)
			shown ..= rich(before) .. "<b>" .. rich(name) .. "</b>"
			plain ..= before .. name
			i = b + 1
		end
		local rest = string.sub(text, i)
		return shown .. rich(rest), plain .. rest, names
	end

	-- (whether it shows, once its tab is open: no part of the page it's in is hidden)
	local function inSight(inst: any, page: any): boolean
		while inst and inst ~= page do
			-- (what's folded away counts: it's opened as it's outlined)
			if inst:IsA("GuiObject") and not inst.Visible and inst.Name ~= "Rows" then
				return false
			end
			inst = inst.Parent
		end
		return true
	end
	-- What goes by one of `labels` on a tab: the button, or the row. One that's called exactly so before one whose text only begins so (for a row:
	-- goes on with something in brackets), and one that shows before one that's hidden. Nil: there's none.
	function T.control(tab: string, labels: { string }): any
		local page = tabs.pages[tab]
		local best: any, least = nil, math.huge
		for _, d in if page then page:GetDescendants() else {} do
			local button = d:IsA("TextButton")
			-- (not a field's own button, which shows its value, nor what a list drops down)
			if not (button and d.Position.X.Scale == 0 and d.Parent.Name ~= "List") and not (d:IsA("TextLabel") and d.Parent.Name ~= "Heading") then
				continue
			end
			for _, label in labels do
				local how = if d.Text == label then 0
					elseif button and string.sub(d.Text, 1, #label) == label then 1
					elseif not button and string.sub(d.Text, 1, #label + 2) == label .. " (" then 1
					else nil
				if how then
					local it = if button then d else d.Parent
					local rank = how + if inSight(it, page) then 0 else 2
					if rank < least then
						best, least = it, rank
					end
				end
			end
		end
		return best
	end

	--------------------------------------------------------------------------------
	-- The lessons
	--------------------------------------------------------------------------------

	-- All of them, in the order of the list. Each: id (what it's kept by: never changes), group, title, words (what else one may search for), tabs
	-- (whose Show Me How leads to it), learned (what's said at its end), steps; style, build (optional): what Road Style, and Build, have to be all
	-- through it: where they aren't, a step that asks for it comes first. Each step:
	--   title, text (one thing to do: see T.read for what's in brackets), tab (the page opened as the step comes up; optional), part (just that section
	--   of it, where it has a row of its own: see Places; optional)
	--   done(st): whether it's been done: looked at four times a second; it goes on by itself then. Without it, Next goes on
	--   progress(st): what's still missing, to be said under the text (nil: nothing)
	--   already(st): what's said there, looked at again and again, if it was done when it came up, as with something the user has selected before
	--   (nil: "Done already. Press Next.")
	--   start(st): called as it comes up. st, its state, has last (what had been built last) and was (all settings as they were), for T.rebuilt
	--   and T.changed; what's put in st.conn is disconnected as the step goes
	--   when(): whether the lesson has this step at all (looked at as it comes up; one that has been up stays)
	--   targets(): what else to outline, where names in the text aren't enough
	--   kind: what Build is set to for it, where its text doesn't say: set to something else, Build is what's outlined first
	--   lacks(): what it goes by that an earlier step makes, while that isn't there: "There's no road yet" (nil: it is). The card says so, and leads
	--   back to the last step before it that builds something; or, with true after that, to the one that places points. (For a step that builds from
	--   placed points, or builds the last road again, that's looked at without it.)
	-- One that's skipped has its lesson end with that, not done; but not if its text, or what it says is missing, offers Skip Step.
	-- Tabs may be turned off (see Features). Once all of a lesson's are, it isn't offered. A step on one that's off that only tells something is left
	-- out; one with something to be done there has another before it, which asks to turn that tab on, and is left out as well if that's skipped.
	T.lessons = {}
	-- (the engine's own steps before a lesson's: lead; needed: until what they ask for is so, the lesson can't go on)
	local function needs(title: string, tab: string, text: string, ok: () -> boolean): any
		return { title = title, tab = tab, text = text, done = ok, needed = true, lead = true, when = function(): boolean
			return not ok()
		end }
	end
	-- (the one that asks for a tab: asks, for the step before which it comes)
	local function asking(tab: string, step: any): any
		return {
			title = string.format("Turn The %s Page On", tab), tab = "Advanced", asks = tab, before = step, lead = step.lead, tabs = {},
			text = string.format("What comes next needs the %s page, which you've turned off. Click [%s] here, and it's on again.", tab, tab)
				.. (if step.lead then "" else " Or press Skip Step: the lesson goes on without that."),
			done = function(): boolean
				return Features.on(tab)
			end,
		}
	end
	-- (the tabs a step needs on: its own, those of its kind and, if there's something to be done, those with what its text names; first what one of
	-- them goes with)
	local function tabsFor(step: any, names: { any }): { string }
		local list = {}
		local function put(tab: string?)
			for _, f in if tab then Features.LIST else {} do
				if f.name == tab and not table.find(list, f.name) then
					-- (of several it takes one: the first, where none is on)
					put(if type(f.needs) ~= "table" then f.needs elseif Features.met(f) then nil else f.needs[1])
					table.insert(list, f.name)
				end
			end
		end
		put(step.tab)
		for _, f in Features.LIST do
			put(if f.kinds and table.find(f.kinds, step.kind or "") then f.name else nil)
		end
		for _, name in if step.done then names else {} do
			put(if name.button then nil else name.tab)
		end
		return list
	end
	-- What a step does on the Build tab, by the buttons it names: places (points), builds (from those), rebuilds (the last road), sets (Build itself);
	-- and its kind, if it doesn't say.
	local function building(step: any, names: { any })
		for _, name in names do
			local label = if name.tab == "Build" and not name.button then name.labels[1] else ""
			step.places = step.places or string.find(label, "^Place .+ Points$") ~= nil
			step.builds = step.builds or string.find(label, "^Build .+ From Placed Points$") ~= nil
			step.rebuilds = step.rebuilds or label == "Rebuild Last Road"
			step.sets = step.sets or label == "Build"
			for _, kind in if label ~= "" and step.done then BuildKinds.LIST else {} do
				local own = string.sub(kind.place, 1, #label) == label or string.sub(kind.placed or "", 1, #label) == label
				step.kind = step.kind or (if own and #label > 6 then kind.kind else nil)
			end
		end
	end
	-- Takes lessons in: each gets all (its steps, with the engine's own among them; each step gets tabs: those it needs on) and found (what the
	-- search looks in).
	function T.add(list: { any })
		for _, lesson in list do
			lesson.all = {}
			local function put(step: any): string
				local _, plain, names = T.read(step.text, step.tab)
				building(step, names)
				step.tabs = tabsFor(step, names)
				for _, tab in step.tabs do
					table.insert(lesson.all, asking(tab, step))
				end
				table.insert(lesson.all, step)
				return plain
			end
			if lesson.style then
				put(needs("Set The Road Style", "Road", string.format("This lesson is for roads %s. Set [Road Style] to %s.",
					if lesson.style == "Generated" then "built from the panel's settings" else "built from a model", lesson.style), function(): boolean
					return S.Style == lesson.style
				end))
			end
			if lesson.build then
				put(needs("Set What To Build", "Build", string.format("Set [Build] to %s: that's what this lesson builds.",
					ui.shown(lesson.build)), function(): boolean
					return ui.kind() == lesson.build
				end))
			end
			local texts = { lesson.title, lesson.words or "" }
			for _, step in lesson.steps do
				table.insert(texts, step.title .. " " .. put(step))
			end
			lesson.found = string.lower(table.concat(texts, " "))
			table.insert(T.lessons, lesson)
			for _, tab in lesson.tabs or {} do
				tabs.folds.how(tab, function()
					T.help(tab)
				end)
			end
		end
	end

	-- What's kept (see KEPT): read once, and written as it changes.
	do
		local saved = plugin:GetSetting(KEPT)
		saved = if type(saved) == "table" then saved else {}
		local function list(name: string): any
			return if type(saved[name]) == "table" then saved[name] else {}
		end
		T.kept = { done = list("done"), left = list("left"), skipped = list("skipped") }
		-- (as it was kept while just one lesson's was)
		T.kept.left = if T.kept.left.id then { T.kept.left } else T.kept.left
	end
	function T.keep()
		plugin:SetSetting(KEPT, T.kept)
	end
	-- Whether a lesson is one to offer: any of its tabs is on.
	function T.offered(lesson: any): boolean
		local tabs_ = lesson.tabs or {}
		for _, tab in tabs_ do
			if Features.on(tab) then
				return true
			end
		end
		return #tabs_ == 0
	end
	-- At which of its steps a lesson was left; nil: it wasn't, or has no such step any more. (leftAt: keeps that; title nil: it isn't left any more.)
	function T.place(lesson: any): number?
		for _, one in T.kept.left do
			for i, step in if one.id == lesson.id then lesson.all else {} do
				if step.title == one.step then
					return i
				end
			end
		end
		return nil
	end
	function T.leftAt(lesson: any, title: string?)
		for k, one in T.kept.left do
			if one.id == lesson.id then
				table.remove(T.kept.left, k)
				break
			end
		end
		if title then
			table.insert(T.kept.left, { id = lesson.id, step = title })
		end
		T.keep()
	end
	-- (the lesson that was left last, of those that are offered now; nil: none was)
	function T.left(): any
		for k = #T.kept.left, 1, -1 do
			for _, lesson in T.lessons do
				if lesson.id == T.kept.left[k].id and T.offered(lesson) and T.place(lesson) then
					return lesson
				end
			end
		end
		return nil
	end

	-- (whether a step is left out for a tab that's off: it isn't wanted on, or there's nothing to be done there)
	local function without(step: any): boolean
		for _, tab in step.tabs do
			if not Features.on(tab) and (T.refused[tab] or not step.done) then
				return true
			end
		end
		return false
	end
	-- Whether a step is one of its lesson's now.
	function T.applies(step: any): boolean
		if step.asks then
			return T.seen[step] or (not Features.on(step.asks) and not T.refused[step.asks] and T.applies(step.before))
		elseif without(step) then
			return false
		elseif T.seen[step] or not step.when then
			return true
		end
		local ok, yes = pcall(step.when)
		return ok and yes == true
	end
	-- Those a lesson has now, `at` among them in any case: where in lesson.all each is. (A tab is asked for once: before the first that needs it.)
	function T.steps(lesson: any, at: number): { number }
		local list, asked = {}, {}
		for i, step in lesson.all do
			if i == at or (T.applies(step) and not (step.asks and asked[step.asks])) then
				table.insert(list, i)
				asked[step.asks or ""] = true
			end
		end
		return list
	end
	-- Those that were skipped and still want doing: where in lesson.all each is.
	function T.skips(lesson: any): { number }
		local titles, list = T.kept.skipped[lesson.id] or {}, {}
		for i, step in if next(titles) then lesson.all else {} do
			local ok, yes = true, titles[step.title] == true and not without(step)
			if yes and step.when then
				ok, yes = pcall(step.when)
			end
			if ok and yes then
				table.insert(list, i)
			end
		end
		return list
	end
	-- Which step `at` is of those, and how many there are.
	function T.number(lesson: any, at: number): (number, number)
		local list = T.steps(lesson, at)
		return table.find(list, at) or 0, #list
	end
	-- (whether anything's left of what a lesson's own tabs are for, now that one isn't wanted on)
	local function worth(lesson: any): boolean
		for _, step in lesson.steps do
			local own = table.find(lesson.tabs, step.tab or "") ~= nil
			for _, tab in step.tabs do
				own = own or table.find(lesson.tabs, tab) ~= nil
			end
			if own and not without(step) then
				return true
			end
		end
		return false
	end

	-- The first time the panel shows: the tutorial offered.
	function T.offer()
		if T.face or plugin:GetSetting(SEEN) == true then
			return
		end
		T.welcome()
	end
	function T.welcome()
		T.show("welcome", {
			title = "Welcome to Road Builder!",
			body = "New here? The first lesson shows you where things are, the second has you build a road. After that, pick the lessons you need: "
				.. "<b>?</b> at the top right has them all, and most pages have <b>Show Me How</b> at their top.",
		}, {
			Next = { "First Lesson", function()
				T.pick(T.lessons[1])
			end },
			Lessons = { "All Lessons", function()
				T.open()
			end },
			Quit = { "Skip", function()
				T.close("Skipped. The ? at the top right has all the lessons; Show Me How, at the top of a page, has those about it.")
			end },
		})
	end

	-- The list: every lesson; or those of a tab.
	function T.open(tab: string?)
		plugin:SetSetting(SEEN, true)
		T.halt()
		T.only = tab
		T.face = nil
		T.search.Text = ""
		T.paintList()
	end
	function T.paintList()
		-- (out: how many are left out, as the tabs they're about are off)
		local entries: { any }, group, out = {}, nil, 0
		local left = T.left()
		for _, lesson in T.lessons do
			local fits = T.only == nil or table.find(lesson.tabs or {}, T.only) ~= nil
			for word in string.gmatch(string.lower(T.search.Text), "%S+") do
				fits = fits and string.find(lesson.found, word, 1, true) ~= nil
			end
			if fits and not T.offered(lesson) then
				out += 1
			elseif fits then
				if lesson.group ~= group and not T.only then
					table.insert(entries, { text = lesson.group })
				end
				group = lesson.group
				local at, skipped = T.place(lesson), 0
				for _, step in lesson.all do
					skipped += if (T.kept.skipped[lesson.id] or {})[step.title] then 1 else 0
				end
				local state = if at then string.format("Step %d of %d", T.number(lesson, at))
					elseif T.kept.done[lesson.id] then "Done"
					elseif skipped > 0 then skipped .. " skipped"
					else nil
				table.insert(entries, { text = lesson.title, state = state, press = function()
					T.pick(lesson)
				end })
			end
		end
		if out > 0 then
			table.insert(entries, { note = true, text = string.format("%d %s about pages you've turned off (More > What You Use).", out, if #entries == 0
				then (if out == 1 then "lesson is" else "lessons are") else (if out == 1 then "more is" else "more are")) })
		end
		T.show("list", {
			title = T.only or "What Do You Want To Do?",
			body = if #entries == 0 then "Nothing found. Try another word." else nil :: any,
		}, {
			Next = if left and not T.only then { "Continue", function()
				T.pick(left)
			end } else nil :: any,
			Lessons = if T.only then { "All Lessons", function()
				T.open()
			end } else nil :: any,
			Quit = { "Close", function()
				T.close()
			end },
		})
		T.fill(entries)
	end
	T.search:GetPropertyChangedSignal("Text"):Connect(function()
		if T.face == "list" then
			T.paintList()
		end
	end)

	-- Show Me How, on a tab: its one lesson, or the list of its lessons.
	function T.help(tab: string)
		local list = {}
		for _, lesson in T.lessons do
			if table.find(lesson.tabs or {}, tab) then
				table.insert(list, lesson)
			end
		end
		if #list == 1 then
			T.pick(list[1])
		else
			T.open(tab)
		end
	end

	-- What the tutorial says in the panel's status, till it goes on.
	function T.say(message: string)
		T.said = message
		ui.setStatus(message)
	end
	-- The card hidden, and what the status says then (nil: what it said).
	function T.close(message: string?)
		plugin:SetSetting(SEEN, true)
		T.halt()
		T.show(nil)
		if message then
			T.say(message)
		end
	end

	--------------------------------------------------------------------------------
	-- A lesson, step by step
	--------------------------------------------------------------------------------

	-- Outlines these, and nothing else.
	function T.mark(list: { any })
		for _, s in T.strokes do
			local whole = if s.Name == "TutorialHighlight" then s else s.Parent
			if whole then
				whole:Destroy()
			end
		end
		table.clear(T.strokes)
		T.marked = list
		for _, g in list do
			local s = Instance.new("UIStroke")
			s.Name = "TutorialHighlight"
			s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			s.Color = Color3.fromRGB(255, 150, 0)
			s.Thickness = 2
			local at = g
			if g:FindFirstAncestor("Column") or g:FindFirstAncestor("Line") then
				-- (a place: the column cuts off what's drawn round it, and the next one covers the rest, so it's drawn inside; so is what leads back, under
				-- the search's strip)
				at = Instance.new("Frame")
				at.Name, s.Name = "TutorialHighlight", "Line"
				at.BackgroundTransparency = 1
				local side = if g:FindFirstAncestor("Line") then 0 else 2
				at.Position, at.Size = UDim2.fromOffset(side, 2), UDim2.new(1, -2 * side, 1, -4)
				at.Parent = g
			end
			s.Parent = at
			table.insert(T.strokes, s)
		end
	end
	-- Whether Build is set to something else than the step that's up is for: the buttons it names aren't there then.
	function T.away(): boolean
		local step = T.step
		return step.kind ~= nil and not (step.sets or T.done or T.did[step]) and ui.kind() ~= step.kind
	end
	-- What step i of the lesson goes by that isn't there, to be said; and the step to go back to for it, the first of those that lead there. Nil:
	-- nothing's missing.
	function T.ground(i: number): (string?, number?)
		local all = T.lesson.all
		local step, points = all[i], T.placed()
		local text: string?, placing = nil, false
		if step.lacks then
			local ok, said, how = pcall(step.lacks)
			text, placing = if ok then said else nil, how == true
		end
		-- (built from them since the step came up, there are none any more: then it's what was built that isn't right)
		if text == nil and step.builds and not step.places and points < 2 and not (i == T.at and T.rebuilt(T.state)) then
			text, placing = if points == 0 then "No points are placed yet" else "Just one point is placed yet", true
		elseif text == nil and step.rebuilds and not step.places and ui.built() == nil then
			text = "No road has been built since Studio was opened"
		end
		for k = if text then i - 1 else 0, 1, -1 do
			if (if placing then all[k].places else all[k].builds) and T.applies(all[k]) then
				local _, first = T.ground(k)
				return text, first or k
			end
		end
		return text, nil
	end

	-- What the step names outlined, as the panel is now: each control on the tab that's open; for one on another tab, the way there: its place in the
	-- column, then its row (see tabs.way). (Build first,
	-- if that's set wrong for it; and if there's a step to go back to, the button that does.) As that
	-- changes, what's outlined comes in sight: sections folded away opened for it, the column or the list scrolled to it (the page: see T.bring).
	function T.outline()
		local list, has = {}, {}
		local function put(g: any)
			if g and not has[g] then
				has[g] = true
				table.insert(list, g)
			end
		end
		local away = T.away()
		if away then
			put(if tabs.current == "Build" then T.row("Build", "Build") else tabs.way("Build"))
		elseif T.lack then
			put(T.Back)
		end
		for _, name in if away or T.lack then {} else T.names do
			if name.button or name.tab ~= tabs.current then
				put(tabs.way(name.tab))
			else
				put(T.control(name.tab, name.labels))
			end
		end
		if T.step.targets and not (away or T.lack) then
			local ok, more = pcall(T.step.targets)
			for _, g in if ok and more then more else {} do
				put(g)
			end
		end
		local same = #list == #T.marked
		for k, g in list do
			same = same and T.marked[k] == g
		end
		if not same then
			T.mark(list)
			for _, g in list do
				tabs.folds.reveal(g)
			end
			for _, g in list do
				if tabs.sight(g) then
					break
				end
			end
		end
	end
	-- (what leads to a page, for the tests)
	T.way = tabs.way
	-- (the open page scrolled to the first outlined control on it: once, as it comes up, laid out by then; at its bottom edge isn't near enough, as
	-- the card may still grow)
	function T.bring()
		local page, first = tabs.pages[tabs.current], nil
		for _, g in T.marked do
			if page and not first and g:IsDescendantOf(page) then
				first = g
			end
		end
		if first and first ~= T.shown then
			pcall(function()
				local top = first.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y
				local y, h = scroll.CanvasPosition.Y, scroll.AbsoluteWindowSize.Y
				if top < y or top + first.AbsoluteSize.Y > y + h - 30 then
					scroll.CanvasPosition = Vector2.new(0, math.max(top - 40, 0))
				end
			end)
		end
		T.shown = first
	end

	function T.paint()
		local step, lesson = T.step, T.lesson
		local n, count = T.number(lesson, T.at)
		local hint, last = T.progress, n == count
		if T.again then
			local more = T.skips(lesson)
			last = #more == 0 or more[#more] <= T.at
		end
		if T.done then
			hint = if not T.auto then hint or (if last then "Done already. Press Finish." else "Done already. Press Next.")
				elseif last then "Done! That was the last step."
				else "Done! On to the next step..."
		end
		local skip = step.done ~= nil and not T.done
		-- (the step to go back to, by its number)
		local back = if T.lack then table.find(T.steps(lesson, T.at), T.lack) else nil
		T.show("step", {
			where = string.format("%s: step %d of %d %s", lesson.title, n, count, DOWN),
			title = step.title,
			body = T.text,
			hint = hint,
		}, {
			Back = if back then { "< Step " .. back, function()
				T.to(T.lack)
			end } elseif n > 1 then { "< Back", function()
				T.again = false
				T.go(T.at - 1, -1)
			end } else nil :: any,
			-- (what the whole lesson needs can't be skipped: it would come right back)
			Skip = if skip and not step.lead then { "Skip Step", function()
				-- (the tab stays off: what's on it is left out, and if that's all there was to do, so is the lesson)
				if step.asks then
					T.refused[step.asks] = true
					if not worth(lesson) then
						T.open()
						return
					end
				elseif not (T.did[step] or string.find(T.plain .. (T.progress or ""), "Skip Step", 1, true)) then
					local titles = T.kept.skipped[lesson.id] or {}
					titles[step.title] = true
					T.kept.skipped[lesson.id], T.skipped[step] = titles, T.state
					T.keep()
				end
				T.onward()
			end } else nil :: any,
			Next = if not skip then { if last then "Finish" else "Next >", T.onward } else nil :: any,
			Lessons = { "Lessons", function()
				T.open()
			end },
			Quit = { "Quit", function()
				T.close(if T.place(lesson) then "Stopped. The ? at the top right goes on with the lesson where you left it."
					else "Stopped. The ? at the top right has all the lessons.")
			end },
		})
	end
	-- Its steps listed, to go to any of them.
	function T.paintSteps()
		local lesson, entries = T.lesson, {}
		local n, count = T.number(lesson, T.at)
		local skipped = T.kept.skipped[lesson.id] or {}
		for k, i in T.steps(lesson, T.at) do
			local title = lesson.all[i].title
			table.insert(entries, { text = k .. ". " .. title, state = if i == T.at then "Now" elseif skipped[title] then "Skipped" else nil, press = function()
				T.again = T.again and skipped[title] == true
				T.to(i)
			end })
		end
		T.show("steps", { where = string.format("%s: step %d of %d %s", lesson.title, n, count, UP) }, {
			Next = { "Back To Step " .. n, T.paint },
			Lessons = { "Lessons", function()
				T.open()
			end },
		})
		T.fill(entries)
	end
	T.where.MouseButton1Click:Connect(function()
		if T.face == "step" then
			T.paintSteps()
		elseif T.face == "steps" then
			T.paint()
		end
	end)

	-- Whether the step has been done, and how far along it is. Done while it's up, it goes on by itself; done already when it came up (as on going
	-- back to it), it waits for Next. (A step may take its time to look, and give Studio some: it isn't asked again meanwhile; and if another is
	-- up by then, or something else in the card, what it says counts for nothing.)
	function T.check(first: boolean?)
		local step, visit, state = T.step, T.visit, T.state
		if T.looking == visit then
			return
		end
		T.looking = visit
		local function ask(fn: any): any
			local ok, said = pcall(fn, state)
			return if ok then said else nil
		end
		local function up(): boolean
			return T.visit == visit and T.face == "step"
		end
		if step.done and not T.done and ask(step.done) and up() then
			T.done, T.auto = true, not first
			T.settle()
			if T.auto then
				task.delay(STAYS, function()
					if T.step and T.visit == visit then
						T.onward()
					end
				end)
			end
		end
		-- (what it goes by has to be there first)
		local text: string?, lack = nil, nil
		if up() and T.away() then
			text = string.format("Build is set to %s now. Set it to %s.", ui.shown(ui.kind()), ui.shown(step.kind))
		elseif up() and not (T.done or T.did[step]) then
			text, lack = T.ground(T.at)
			local n = if lack then table.find(T.steps(T.lesson, T.at), lack) else nil
			text = if text then text .. (if n then string.format(": go back to step %d.", n) else ".") else nil
		end
		local says = if text or not up() then nil elseif not T.done then step.progress elseif not T.auto then step.already else nil
		text = if says then ask(says) else text
		if up() then
			T.progress, T.lack = text, lack
			T.paint()
			T.outline()
		end
		if T.looking == visit then
			T.looking = nil
		end
	end
	-- The step that's up has been done: it wasn't skipped, then; nor were others that what's been done since does as well. (One that takes its time to
	-- say so stays.) And what there was at that moment is what the next one goes by: who's quick does that before the card has gone on.
	function T.settle()
		local was = {}
		for key, value in S do
			was[key] = value
		end
		T.since = { last = if T.step.places and not T.step.builds then T.state.last else ui.built(), was = was }
		T.did[T.step] = true
		local titles = T.kept.skipped[T.lesson.id]
		if not titles then
			return
		end
		titles[T.step.title] = nil
		for step, state in T.skipped do
			task.spawn(function()
				local ok, yes = pcall(step.done, state)
				titles[step.title] = if ok and yes then nil else titles[step.title]
			end)
		end
		T.kept.skipped[T.lesson.id] = if next(titles) then titles else nil
		T.keep()
	end
	-- (what the step left connected)
	function T.leave()
		if T.state and T.state.conn then
			T.state.conn:Disconnect()
		end
		T.state = nil
	end
	-- Step i of the lesson, or the next one in direction dir that it has now, on its tab, what it names outlined. Past the last: its end.
	function T.go(i: number, dir: number)
		local lesson = T.lesson
		-- (what the lesson needed again is so: on to what else it needs that isn't, or else back to where it was)
		if T.back and T.step.lead and i == T.at + 1 then
			while lesson.all[i] and lesson.all[i].lead and (not T.applies(lesson.all[i]) or lesson.all[i].done()) do
				i += 1
			end
			if not (lesson.all[i] and lesson.all[i].lead) then
				i = T.back
				T.back = nil
			end
		end
		while lesson.all[i] and not T.applies(lesson.all[i]) do
			i += dir
		end
		local step = lesson.all[i]
		if not step then
			if i > 0 and T.offered(lesson) then
				T.finish()
			elseif i > 0 then
				T.open()
			end
			return
		end
		T.leave()
		T.visit += 1
		local visit = T.visit
		local since = if T.done and i > T.at then T.since else nil
		T.at, T.step, T.done, T.auto, T.progress, T.lack, T.shown = i, step, false, false, nil, nil, nil
		T.seen[step] = true
		T.text, T.plain, T.names = T.read(step.text, step.tab)
		-- (left at its first step, it hasn't begun; and going through what was skipped, it starts with that again)
		T.leftAt(lesson, if T.number(lesson, i) > 1 and not T.again then (step.before or step).title else nil)
		if step.tab and (tabs.current ~= step.tab or tabs.part ~= step.part) and tabs.buttons[step.tab].Visible then
			tabs.show(step.tab, step.part)
		end
		local was = {}
		for key, value in S do
			was[key] = value
		end
		T.state = since or { last = ui.built(), was = was }
		if step.start then
			pcall(step.start, T.state)
		end
		if T.visit == visit then
			T.outline()
			T.paint()
			task.spawn(T.check, true)
		end
	end
	-- On from the step that's up: to the next one, or, going through those that were skipped, to the next of those. Past the last: the lesson's end.
	function T.onward()
		if not T.again or T.step.lead or T.step.asks then
			T.go(T.at + 1, 1)
			return
		end
		for _, i in T.skips(T.lesson) do
			if i > T.at then
				T.to(i)
				return
			end
		end
		T.finish()
	end
	-- To step i itself; if a tab it needs is off, to what asks for that.
	function T.to(i: number)
		local all, k = T.lesson.all, i
		while all[k - 1] and all[k - 1].before == all[i] do
			k -= 1
		end
		while k < i and Features.on(all[k].asks) do
			k += 1
		end
		T.go(k, 1)
	end
	-- Every quarter second while a lesson's on: the outlines pulse, and the step is looked at again.
	function T.tick()
		T.ticks += 1
		for _, s in T.strokes do
			s.Transparency = if T.ticks % 4 < 2 then 0 else 0.5
		end
		if T.face ~= "step" then
			return
		end
		-- (Road Style, or what's built, isn't what the lesson needs any more: that first)
		for i, step in T.lesson.all do
			if step.needed and step ~= T.step and not T.step.lead and T.applies(step) and not step.done() then
				T.back = T.at
				T.seen[step] = true
				T.to(i)
				return
			end
		end
		-- (a tab it needs has been turned off: that's asked for, or it's left out)
		for _, tab in T.step.tabs do
			if not Features.on(tab) then
				T.to(T.at)
				return
			end
		end
		T.outline()
		T.bring()
		task.spawn(T.check)
	end
	-- A lesson: from step i of those that were skipped; without, from where it was left; or it starts with what was skipped, or else at its start.
	function T.pick(lesson: any, i: number?)
		plugin:SetSetting(SEEN, true)
		-- (one that's up gives way to it, and keeps its place)
		local other = if T.step and T.lesson ~= lesson and T.place(T.lesson) then T.lesson else nil
		T.halt()
		local at = i or T.place(lesson)
		T.again = i ~= nil
		if at == nil and not T.kept.done[lesson.id] then
			at = T.skips(lesson)[1]
			T.again = at ~= nil
		end
		at = at or 1
		if at > 1 then
			T.seen[lesson.all[at]] = true
		elseif not T.again then
			T.kept.skipped[lesson.id] = nil
		end
		T.lesson, T.back = lesson, nil
		if other then
			T.say(string.format("%s keeps its place: press Lessons to go on with it.", other.title))
		end
		local gen = T.gen
		task.spawn(function()
			while T.gen == gen do
				task.wait(0.25)
				if T.gen == gen and widget.Enabled then
					T.tick()
				end
			end
		end)
		T.to(at)
	end
	-- (no step up any more: nothing outlined or looked at; and which steps a lesson has is looked at anew)
	function T.halt()
		T.leave()
		T.gen += 1
		T.visit += 1
		T.step, T.at, T.names, T.seen, T.refused, T.did, T.skipped, T.lack = nil, 0, {}, {}, {}, {}, {}, nil
		T.mark({})
		-- (what it said last is no longer so)
		if T.said and ui.statusLabel.Text == T.said then
			ui.setStatus("Ready.")
		end
		T.said = nil
	end
	-- The lesson's end: it's done, and what may come next: the next one in the list that isn't.
	-- (With steps skipped it isn't done: those are listed, to go to.)
	function T.finish()
		local lesson, titles = T.lesson, {}
		for _, i in T.skips(lesson) do
			titles[lesson.all[i].title] = true
		end
		T.halt()
		T.kept.skipped[lesson.id] = if next(titles) then titles else nil
		T.kept.done[lesson.id] = T.kept.done[lesson.id] or (if next(titles) then nil else true)
		T.leftAt(lesson, nil)
		T.paintEnd()
	end
	function T.paintEnd()
		local lesson = T.lesson
		local after: any, at = nil, table.find(T.lessons, lesson) or 0
		for k = 1, #T.lessons - 1 do
			local other = T.lessons[(at + k - 1) % #T.lessons + 1]
			after = after or (if T.kept.done[other.id] or not T.offered(other) then nil else other)
		end
		local entries, steps = {}, T.steps(lesson, 0)
		for _, i in T.skips(lesson) do
			table.insert(entries, { text = (table.find(steps, i) or i) .. ". " .. lesson.all[i].title, press = function()
				T.pick(lesson, i)
			end })
		end
		T.show("end", {
			title = if #entries == 0 then "Lesson done!" elseif #entries == 1 then "One Step Was Skipped" else #entries .. " Steps Were Skipped",
			body = (if #entries == 0 then rich(lesson.learned) elseif #entries == 1 then "Click it to do it now: then this lesson is done."
				else "Click one to do it now. With all of them done, this lesson is done.")
				.. if after then " Next lesson: <b>" .. rich(after.title) .. "</b>." else "",
		}, {
			Next = if after then { "Next Lesson", function()
				T.pick(after)
			end } else nil :: any,
			Lessons = { "All Lessons", function()
				T.open()
			end },
			Quit = { "Close", function()
				T.close()
			end },
		})
		T.list.Visible = #entries > 0
		T.fill(entries)
	end
	plugin.Unloading:Connect(function()
		T.gen += 1
		T.visit += 1
	end)
	-- (tabs turned on or off: which lessons there are is looked at again; a step does that by itself, see T.tick)
	table.insert(Features.changed, function()
		if T.face == "list" and T.only and not Features.on(T.only) then
			T.open()
		elseif T.face == "list" then
			T.paintList()
		elseif T.face == "steps" then
			T.paintSteps()
		elseif T.face == "end" then
			T.paintEnd()
		end
	end)

	for _, lessons in LESSONS do
		T.add(lessons(T, ui))
	end
	tabs.folds.paint()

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

return Tutorial
