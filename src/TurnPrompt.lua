--[[
	TurnPrompt: The window that asks, where a way into an intersection has turn lanes asked for added and a slip lane
	that don't both fit (see junctionApproaches' majorBays: note.slip, and Panel's turnConflicts), which gives way: a plain
	corner with the turn lanes added, or the slip lane with the road's own lanes turning there. turnPrompt(ui) makes it,
	the window made the first time it's wanted (ui: the panel's theme and newLabel).
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)

local plugin = PluginRef.plugin
local Selection = Config.Selection
local C = Enum.StudioStyleGuideColor

-- The prompt: { ask(conflict, answer), drop(gone) }. ask shows a way in's conflict ({ road, key, run, least, wanted, toEnd,
-- length, asked, at, way, model, left }, see Panel's turnConflicts), selecting its road, and calls answer("lanes") or
-- answer("slip") once it's chosen, answer(nil) once it's left till later (Decide Later, or the window closed). Asked while
-- it's open, each waits its turn; one about a way in already shown or waiting takes its place (as that way in now is).
-- drop lets go of those shown or waiting that gone(conflict) says are no longer so, unanswered.
local function turnPrompt(ui: any): any
	local prompt: any = { queue = {} }
	local current: any = nil
	local labels: { any } = {}
	-- (its road selected, and the camera turned on that way in from behind the traffic coming in)
	local function showWhere(e: any)
		if e.model and e.model.Parent then
			Selection:Set({ e.model })
		end
		local camera = workspace.CurrentCamera
		if camera and e.at then
			local way = if e.way and e.way.Magnitude > 1e-3 then e.way.Unit else Vector3.new(0, 0, -1)
			local back = math.clamp((e.wanted or 0) * 0.6, 120, 600)
			camera.CFrame = CFrame.lookAt(e.at - way * back + Vector3.new(0, back * 0.8, 0), e.at)
			camera.Focus = CFrame.new(e.at)
		end
	end
	local function make()
		local window = plugin:CreateDockWidgetPluginGui(
			"RoadBuilderTurnPrompt",
			DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, true, 440, 430, 340, 330)
		)
		window.Title = "Turn Lanes Or Slip Lane?"
		window.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		prompt.window = window
		local root = Instance.new("Frame")
		root.Name = "Root"
		root.Size = UDim2.fromScale(1, 1)
		root.BorderSizePixel = 0
		ui.theme(root, "BackgroundColor3", C.MainBackground)
		root.Parent = window
		local body = Instance.new("ScrollingFrame")
		body.Name = "Body"
		body.Size = UDim2.new(1, 0, 1, -122)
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
		for i = 1, 4 do
			local l = ui.newLabel("", i == 1)
			l.Name = "Paragraph" .. i
			l.Size = UDim2.new(1, 0, 0, 0)
			l.AutomaticSize = Enum.AutomaticSize.Y
			l.LayoutOrder = i
			l.Parent = body
			labels[i] = l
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
			ui.theme(b, "BackgroundColor3", if main then C.DialogMainButton else C.Button)
			ui.theme(b, "TextColor3", if main then C.DialogMainButtonText else C.ButtonText)
			ui.theme(b, "BorderColor3", if main then C.DialogMainButton else C.ButtonBorder)
			b.Parent = root
			return b
		end
		local function settle(choice: string?)
			local was = current
			current = nil
			if #prompt.queue > 0 then
				prompt.show(table.remove(prompt.queue, 1))
			else
				window.Enabled = false
			end
			if was then
				was.answer(choice)
			end
		end
		local whole = UDim2.new(1, -24, 0, 28)
		local half = UDim2.new(0.5, -16, 0, 28)
		action("PlainCorner", "Plain Corner: Add The Turn Lanes", true, UDim2.new(0, 12, 1, -80), whole).MouseButton1Click:Connect(function()
			settle("lanes")
		end)
		action("KeepSlip", "Keep The Slip Lane (Its Own Lanes Turn)", false, UDim2.new(0, 12, 1, -46), whole).MouseButton1Click:Connect(function()
			settle("slip")
		end)
		action("ShowWhere", "Show Where", false, UDim2.new(0, 12, 1, -12), half).MouseButton1Click:Connect(function()
			if current then
				showWhere(current.conflict)
			end
		end)
		action("Later", "Decide Later", false, UDim2.new(0.5, 4, 1, -12), half).MouseButton1Click:Connect(function()
			settle(nil)
		end)
		-- (closed with its X: each left till later, those waiting too)
		window:GetPropertyChangedSignal("Enabled"):Connect(function()
			if not window.Enabled and current then
				local waiting = { current }
				for _, w in prompt.queue do
					table.insert(waiting, w)
				end
				current, prompt.queue = nil, {}
				for _, w in waiting do
					w.answer(nil)
				end
			end
		end)
	end
	-- (what it says about one: see ask)
	function prompt.show(item: any)
		if not prompt.window then
			make()
		end
		current = item
		local e = item.conflict
		local side = if e.left then "left" else "right"
		labels[1].Text = "Not enough road for both the added turn lanes and the slip lane"
		labels[2].Text = string.format("At a way into an intersection on the selected road (Show Where turns the camera on "
			.. "it), the slip lane round its %s corner needs so big a curb return (its island several lanes wide, and "
			.. "reaching out to take the crosswalk across the road) that it leaves only %.0f studs of road for the turn lanes "
			.. "added there%s. Even shortened as far as they go they need %.0f (%.0f at full length).", side, e.run,
			if e.toEnd then " (that's as far as the road goes)" else "", e.least, e.wanted)
		labels[3].Text = string.format("With a plain corner there instead (no slip lane), they fit: %.0f studs long%s.",
			e.length, if e.length < e.asked - 0.5 then string.format(" (shortened from %g)", e.asked) else "")
		labels[4].Text = string.format("Plain Corner: a plain curb return there, the turn lanes added (the %s turn lane "
			.. "turning at the corner). Keep The Slip Lane: the slip lane and its island stay, and the road's own lanes turn "
			.. "there instead, none added, as it's built now. Decide Later: left as it's built now, and asked again the next "
			.. "time it's built. The choice is kept with that way in: Pick Approach and Apply its turn lanes again to choose "
			.. "again.", side)
		if e.model and e.model.Parent then
			Selection:Set({ e.model })
		end
		prompt.window.Enabled = true
	end
	function prompt.ask(conflict: any, answer: (string?) -> ())
		local function same(other: any): boolean
			return other ~= nil and other.conflict.road == conflict.road and other.conflict.key == conflict.key
		end
		-- (one about a way in already shown or waiting: as it now is)
		if same(current) then
			current.answer = answer
			prompt.show({ conflict = conflict, answer = answer })
			return
		end
		for _, w in prompt.queue do
			if same(w) then
				w.conflict, w.answer = conflict, answer
				return
			end
		end
		local item = { conflict = conflict, answer = answer }
		if current then
			table.insert(prompt.queue, item)
		else
			prompt.show(item)
		end
	end
	function prompt.drop(gone: (any) -> boolean)
		for i = #prompt.queue, 1, -1 do
			if gone(prompt.queue[i].conflict) then
				table.remove(prompt.queue, i)
			end
		end
		if current and gone(current.conflict) then
			current = nil
			if #prompt.queue > 0 then
				prompt.show(table.remove(prompt.queue, 1))
			else
				prompt.window.Enabled = false
			end
		end
	end
	return prompt
end

return {
	turnPrompt = turnPrompt,
}
