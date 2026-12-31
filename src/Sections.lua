--[[
	Sections: The panel's sections, each under a heading that folds it away or opens it again at a click, and the smaller groups in
	one likewise; over a tab with several, Collapse All (Expand All with none open). All are open to start with; which are folded is
	kept on this computer (like Preview Windows: no road keeps it), by their tab and title. The tutorial opens those holding what a
	step is about (reveal), which changes nothing kept; and in the same row as Collapse All, on each tab it has a lesson for, is its Show Me
	How (how).
]]

local PluginRef = require(script.Parent.PluginRef)
local plugin = PluginRef.plugin

local Sections: any = {}

local KEY = "RoadBuilder_Folded"
local OPEN, FOLDED = "\u{25B2}", "\u{25BC}"
-- the fewest sections on a tab worth a Collapse All; how high a heading is, and a group's
local SEVERAL, HIGH, LOW = 3, 26, 22

-- ui: tabs (pages, at: the one being laid out, closeList), theme, newLabel, C (the style guide's colors), all as the panel has them.
function Sections.new(ui: any): any
	local tabs, theme, newLabel, C = ui.tabs, ui.theme, ui.newLabel, ui.C
	local saved = plugin:GetSetting(KEY)
	local folded: { [string]: boolean } = if type(saved) == "table" then saved else {}
	-- (every section and group: { key, tab, group, frame, body, arrow, open }; the row over each tab, by its name: { frame, all (Collapse All),
	-- how (Show Me How, if it has that) })
	local M: any = { list = {} }
	local tops: { [string]: any } = {}
	local last: any = nil

	-- The sections shown on a tab, and whether any of them is open.
	local function on(tab: string): ({ any }, boolean)
		local list, open = {}, false
		for _, s in M.list do
			if s.tab == tab and not s.group and s.frame.Visible then
				table.insert(list, s)
				open = open or s.open
			end
		end
		return list, open
	end

	-- (again whenever which are shown, or open, may have changed)
	function M.paint()
		for tab, top in tops do
			local list, open = on(tab)
			top.all.Visible = #list >= SEVERAL
			top.all.Text = if open then "Collapse All " .. OPEN else "Expand All " .. FOLDED
			top.frame.Visible = top.all.Visible or top.how ~= nil
		end
	end

	local function set(s: any, open: boolean)
		s.open = open
		s.body.Visible = open
		s.arrow.Text = if open then OPEN else FOLDED
	end
	-- (as the user has it: remembered)
	local function choose(list: { any }, open: boolean)
		-- (a dropdown left open on what folds away closes: see pickers.list)
		if tabs.closeList then
			tabs.closeList()
		end
		for _, s in list do
			set(s, open)
			folded[s.key] = if open then nil else true
		end
		plugin:SetSetting(KEY, folded)
		M.paint()
	end

	local function rows(parent: any): any
		local f = Instance.new("Frame")
		f.BackgroundTransparency = 1
		f.Size = UDim2.new(1, 0, 0, 0)
		f.AutomaticSize = Enum.AutomaticSize.Y
		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 4)
		layout.Parent = f
		f.Parent = parent
		return f
	end

	-- (a link in the row over a tab, at its left or right)
	local function link(parent: any, name: string, right: boolean): any
		local b = Instance.new("TextButton")
		b.Name = name
		b.BackgroundTransparency = 1
		b.Position = UDim2.fromScale(if right then 0.4 else 0, 0)
		b.Size = UDim2.new(if right then 0.6 else 0.4, 0, 1, 0)
		b.Font = Enum.Font.SourceSansSemibold
		b.TextSize = 13
		b.TextXAlignment = if right then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
		theme(b, "TextColor3", C.LinkText)
		b.Parent = parent
		return b
	end
	local function topOf(tab: string): any
		if tops[tab] then
			return tops[tab]
		end
		local f = Instance.new("Frame")
		f.Name = "Top"
		f.LayoutOrder = 0
		f.BackgroundTransparency = 1
		f.Size = UDim2.new(1, 0, 0, 16)
		f.Parent = tabs.pages[tab]
		local b = link(f, "CollapseAll", true)
		b.MouseButton1Click:Connect(function()
			local list, open = on(tab)
			if not open then
				-- (the groups in them too)
				for _, s in M.list do
					if s.tab == tab and s.group then
						table.insert(list, s)
					end
				end
			end
			choose(list, not open)
		end)
		tops[tab] = { frame = f, all = b, how = nil }
		return tops[tab]
	end

	-- Puts Show Me How over a tab: press: what a click does.
	function M.how(tab: string, press: () -> ())
		local top = topOf(tab)
		if not top.how then
			top.how = link(top.frame, "ShowMeHow", false)
			top.how.Text = "Show Me How"
			top.how.MouseButton1Click:Connect(press)
		end
	end

	-- A section of the tab being laid out, headed `title`, or a group of the section laid out last: its frame, to put on the tab or in that
	-- section, and what its rows go in.
	function M.add(title: string, group: boolean?): (any, any)
		local tab = tabs.at.Name
		topOf(tab)
		local f = rows(nil)
		local high = if group then LOW else HIGH
		-- (its text a label's, so no button is found by it)
		local bar = Instance.new("TextButton")
		bar.Name = "Heading"
		bar.Text = ""
		bar.LayoutOrder = 1
		bar.Size = UDim2.new(1, 0, 0, high)
		bar.AutomaticSize = Enum.AutomaticSize.Y
		bar.BorderSizePixel = if group then 0 else 1
		theme(bar, "BackgroundColor3", if group then C.MainBackground else C.CategoryItem)
		theme(bar, "BorderColor3", C.Border)
		local name = newLabel(title, true)
		name.Name = "Title"
		name.TextSize = if group then 15 else 16
		name.Position = UDim2.fromOffset(if group then 0 else 6, 0)
		name.Size = UDim2.new(1, -30, 0, high)
		name.AutomaticSize = Enum.AutomaticSize.Y
		name.Parent = bar
		local arrow = newLabel("", false, C.DimmedText)
		arrow.Name = "Arrow"
		arrow.AnchorPoint = Vector2.new(1, 0)
		arrow.Position = UDim2.new(1, -6, 0, 0)
		arrow.Size = UDim2.fromOffset(16, high)
		arrow.TextSize = 13
		arrow.TextXAlignment = Enum.TextXAlignment.Right
		arrow.Parent = bar
		bar.Parent = f
		local body = rows(f)
		body.Name = "Rows"
		body.LayoutOrder = 2
		local s = {
			key = (if group and last then last.key else tab) .. "/" .. title, tab = tab, group = group == true, frame = f, body = body,
			arrow = arrow,
		}
		if not group then
			last = s
		end
		set(s, folded[s.key] ~= true)
		table.insert(M.list, s)
		bar.MouseButton1Click:Connect(function()
			choose({ s }, not s.open)
		end)
		return f, body
	end

	-- Opens what inst (a row, or a part of one) lies in, for now.
	function M.reveal(inst: any)
		for _, s in M.list do
			if not s.open and inst:IsDescendantOf(s.body) then
				set(s, true)
			end
		end
		M.paint()
	end

	return M
end

return Sections
