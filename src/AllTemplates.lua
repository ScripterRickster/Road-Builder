--[[
	AllTemplates: The page Templates, under Build: every template there is, of whatever kind, in one place: one's own first, then a name for what's set now
	(Save As Template), then the built-in ones, kind by kind. It has none of its own: they're those of the sections titled "... Templates" on the other
	pages, found there each time this one opens (sources), and applying or saving one is done by those sections' own buttons. So a kind that's new has its
	templates here without a word being said to it. Roads made of a template model are among them (see Templates; ui.road applies one).
]]

local Config = require(script.Parent.Config)
local Features = require(script.Parent.Features)
local SettingTemplates = require(script.Parent.SettingTemplates)

local AllTemplates: any = {}

local OPEN, SHUT = "\u{25BC}", "\u{25B6}"
local MINE = " (yours)"

-- Every kind of template there is now, in the pages' order: { name, names (all of them, one's own marked yours), apply(name), save(name) (nil: none can be) }.
local function sources(ui: any): { any }
	local tabs = ui.tabs
	local list: { any } = { {
		name = "Road", order = 0, names = ui.roads, save = nil,
		apply = function(one: string)
			local was = Config.S.Style
			ui.road(one)
			-- (most of Road's pages are gone with that)
			if was == "Generated" then
				ui.setStatus(ui.status() .. " Road Style is Model Template now: set it to Generated again (Road, Size And Surface) for roads with lanes and sidewalks of "
					.. "their own.")
			end
		end,
	} }
	for k, s in tabs.folds.list do
		local title = if s.group or not Features.on(s.tab) then nil else string.match(s.title, "^(.+) Templates$")
		if not title then
			continue
		end
		local picker: any, kinds: any, box: any, apply: any, save: any = nil, nil, nil, nil, nil
		for _, f in s.body:GetChildren() do
			local label = if f:IsA("Frame") then f:FindFirstChildOfClass("TextLabel") else nil
			local b = if label then f:FindFirstChildOfClass("TextButton") else nil
			if label and label.Text == "Template" then
				picker = tabs.lists[b]
			elseif label and label.Text == "Template For" then
				kinds = tabs.lists[b]
			elseif label and label.Text == "New Template Name" then
				box = f:FindFirstChildOfClass("TextBox")
			end
		end
		for _, a in tabs.places.acts do
			if a.button:IsDescendantOf(s.body) then
				apply = if string.find(a.button.Text, "^Apply .*Template$") then a.press else apply
				save = if string.find(a.button.Text, "^Save .*Template$") then a.press else save
			end
		end
		if not (picker and apply) then
			continue
		end
		local function source(name: string, kind: string?)
			local function pick()
				if kind then
					kinds.set(kind)
				end
			end
			table.insert(list, {
				name = name, order = (table.find(tabs.names, s.tab) or 0) + k / 1000,
				names = function(): { string }
					if not kind then
						return picker.names()
					end
					local out = {}
					for i, t in SettingTemplates.all(SettingTemplates.KINDS[kind]) do
						out[i] = t.name .. (if t.own then MINE else "")
					end
					return out
				end,
				apply = function(one: string)
					pick()
					picker.set(one)
					apply()
				end,
				save = if save and box then function(one: string)
					pick()
					box.Text = one
					save()
					box.Text = ""
				end else nil,
			})
		end
		if kinds then
			for _, kind in kinds.names() do
				source(kind, kind)
			end
		else
			source(title, nil)
		end
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	return list
end

-- Lays the page out, on the tab open: ui has tabs, theme, newLabel, C, add, section, note, row, control, list and button, as the panel has them; roads():
-- the road templates' names; road(name): what applies one. Returns { show }: what's on it as it is now, for when the page opens.
function AllTemplates.page(ui: any): any
	local C = ui.C
	local page: any = {}
	-- (which kinds are unfolded; the one what's set now is saved for; and the name for it)
	local open: { [string]: boolean }, kind: string? = {}, nil
	local all: { any } = {}

	-- A frame whose rows lie one under another.
	local function box(): any
		local f = Instance.new("Frame")
		f.Name = "Listed"
		f.BackgroundTransparency = 1
		f.Size, f.AutomaticSize = UDim2.fromScale(1, 0), Enum.AutomaticSize.Y
		local down = Instance.new("UIListLayout")
		down.SortOrder = Enum.SortOrder.LayoutOrder
		down.Padding = UDim.new(0, 2)
		down.Parent = f
		return ui.add(f)
	end
	local function color(what: any): any
		return settings().Studio.Theme:GetColor(what)
	end
	-- A template's row: its name, what it's of (dim), and Apply. (Colored as they're made: they're made anew each time the page is shown.)
	local function template(at: any, order: number, name: string, of: string?, press: () -> ())
		local f = Instance.new("Frame")
		f.Name = name
		f.LayoutOrder = order
		f.BorderSizePixel = 0
		f.BackgroundColor3 = color(C.CategoryItem)
		f.Size = UDim2.new(1, 0, 0, 24)
		local l = Instance.new("TextLabel")
		l.Name = "Template"
		l.BackgroundTransparency = 1
		l.Font, l.TextSize = Enum.Font.SourceSans, 14
		l.TextColor3 = color(C.MainText)
		l.TextXAlignment, l.TextTruncate = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd
		l.Position, l.Size = UDim2.fromOffset(if of then 7 else 20, 0), UDim2.new(1, if of then -65 else -78, 1, 0)
		l.Text = if of then name .. "  (" .. of .. ")" else name
		l.Parent = f
		-- (in a frame of its own: it's no field)
		local side = Instance.new("Frame")
		side.BackgroundTransparency = 1
		side.Position, side.Size = UDim2.new(1, -54, 0, 2), UDim2.fromOffset(52, 20)
		local b = Instance.new("TextButton")
		b.Name, b.Text = "Apply", "Apply"
		b.Font, b.TextSize = Enum.Font.SourceSansSemibold, 14
		b.BorderSizePixel = 1
		b.BackgroundColor3, b.BorderColor3, b.TextColor3 = color(C.Button), color(C.ButtonBorder), color(C.ButtonText)
		b.Size = UDim2.fromScale(1, 1)
		b.MouseButton1Click:Connect(press)
		b.Parent = side
		side.Parent = f
		f.Parent = at
	end

	ui.section("Your Templates")
	local none = ui.note("None yet. Set things as you like them, then save them under a name below, for every place.")
	local mine = box()
	local kept = ui.note("To delete one of yours, go to the page of its kind: Delete Template is there.")

	ui.section("Save What's Set Now")
	local which = ui.control(ui.row("Template For"), "TextButton")
	-- (those that can be saved)
	local function saved(): { string }
		local list = {}
		for _, s in all do
			if s.save then
				table.insert(list, s.name)
			end
		end
		return list
	end
	ui.list(which, {
		names = saved,
		get = function(): string
			return kind or ""
		end,
		set = function(name: string)
			kind = name
			which.Text = name
		end,
	})
	local name = ui.control(ui.row("New Template Name"), "TextBox")
	name.Text, name.PlaceholderText = "", "My Template"
	name.FocusLost:Connect(function()
		name.Text = string.match(name.Text, "^%s*(.-)%s*$") or ""
	end)
	ui.button("Save As Template", function()
		for _, s in all do
			if s.name == kind and s.save then
				local wanted = string.match(name.Text, "^%s*(.-)%s*$") or ""
				s.save(wanted)
				-- (not if it couldn't be: the status says why)
				if table.find(s.names(), wanted .. MINE) then
					name.Text = ""
					ui.setStatus(string.format("Saved your template '%s' (%s): it's under Your Templates here, and on the page of its kind.", wanted, s.name))
				end
			end
		end
		page.show()
	end)

	ui.section("Built-In Templates")
	ui.note("Each fills in every setting of its kind at once. What you've built stays as it is.")
	local ready = box()

	function page.show()
		all = sources(ui)
		local names = saved()
		kind = if table.find(names, kind or "") then kind else names[1]
		which.Text = kind or "(none)"
		mine:ClearAllChildren()
		ready:ClearAllChildren()
		for _, at in { mine, ready } do
			local down = Instance.new("UIListLayout")
			down.SortOrder = Enum.SortOrder.LayoutOrder
			down.Padding = UDim.new(0, 2)
			down.Parent = at
		end
		local own, order = 0, 0
		for _, s in all do
			local built = {}
			for _, one in s.names() do
				if string.sub(one, -#MINE) == MINE then
					own += 1
					template(mine, own, string.sub(one, 1, -#MINE - 1), s.name, function()
						s.apply(one)
					end)
				else
					table.insert(built, one)
				end
			end
			if #built == 0 then
				continue
			end
			order += 1
			local head = Instance.new("TextButton")
			head.Name, head.Text = s.name, s.name
			head.LayoutOrder = order
			head.Font, head.TextSize = Enum.Font.SourceSansSemibold, 14
			head.TextXAlignment = Enum.TextXAlignment.Left
			head.BorderSizePixel = 0
			head.BackgroundColor3, head.TextColor3 = color(C.CategoryItem), color(C.MainText)
			head.Size = UDim2.new(1, 0, 0, 22)
			local pad = Instance.new("UIPadding")
			pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 20), UDim.new(0, 7)
			pad.Parent = head
			for _, side in { Enum.TextXAlignment.Left, Enum.TextXAlignment.Right } do
				local l = Instance.new("TextLabel")
				local left = side == Enum.TextXAlignment.Left
				l.Name = if left then "Fold" else "Count"
				l.BackgroundTransparency = 1
				l.Font, l.TextSize = Enum.Font.SourceSans, if left then 10 else 13
				l.TextColor3 = color(C.SubText)
				l.TextXAlignment = if left then Enum.TextXAlignment.Center else side
				l.Position, l.Size = UDim2.new(if left then 0 else 1, if left then -20 else -40, 0, 0), UDim2.new(0, if left then 20 else 40, 1, 0)
				l.Text = if left then (if open[s.name] then OPEN else SHUT) else tostring(#built)
				l.Parent = head
			end
			head.MouseButton1Click:Connect(function()
				open[s.name] = not open[s.name]
				page.show()
			end)
			head.Parent = ready
			for _, one in if open[s.name] then built else {} do
				order += 1
				template(ready, order, one, nil, function()
					s.apply(one)
				end)
			end
		end
		none.Visible = own == 0
		mine.Visible, kept.Visible = own > 0, own > 0
	end
	return page
end

return AllTemplates
