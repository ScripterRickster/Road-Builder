--[[
	PanelFields: The makers of the panel's fields: numberField, textField, toggleField, choiceField, materialField and colorField, each a row with its label
	and what's typed or clicked, that shows a setting and changes it; and pickers: the lists dropped down, the Material Preview and the Color Picker window.
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)
local CustomMaterials = require(script.Parent.CustomMaterials)
local GroundPreview = require(script.Parent.GroundPreview)
local BridgePreview = require(script.Parent.BridgePreview)
local TunnelPreview = require(script.Parent.TunnelPreview)
local GuardrailPreview = require(script.Parent.GuardrailPreview)
local BarrierPreview = require(script.Parent.BarrierPreview)
local MarkingsPreview = require(script.Parent.MarkingsPreview)
local MedianPreview = require(script.Parent.MedianPreview)
local ParkingPreview = require(script.Parent.ParkingPreview)
local LanePreview = require(script.Parent.LanePreview)
local BankPreview = require(script.Parent.BankPreview)
local RailPreview = require(script.Parent.RailPreview)
local CrossingPreview = require(script.Parent.CrossingPreview)
local StopPreview = require(script.Parent.StopPreview)
local DrivewayPreview = require(script.Parent.DrivewayPreview)
local LightPreview = require(script.Parent.LightPreview)
local SignPreview = require(script.Parent.SignPreview)
local StreetPreview = require(script.Parent.StreetPreview)

local plugin = PluginRef.plugin
local DEFAULTS = Config.DEFAULTS
local S = Config.S
local save = Config.save
local toColor = Config.toColor
local Materials = CustomMaterials.Materials

local PanelFields: any = {}

-- Those for a panel: ui has tabs (at: the page being laid out), theme, newLabel, C (the style guide's colors), row, control and refreshField, as the panel
-- has them. Returns them by their names.
function PanelFields.new(ui: any): any
	local tabs, C, theme, newLabel, row, control, refreshField = ui.tabs, ui.C, ui.theme, ui.newLabel, ui.row, ui.control, ui.refreshField

	-- (the settings with a field on each tab, by its name: see Panel's applyTab)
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
			pv.kind = newLabel("", false, C.SubText)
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
		tabs.lists[b] = how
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
		theme(arrow, "TextColor3", C.SubText)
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
		tabs.lists[b] = { names = list }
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
			-- (one of Roblox's own is always there: the custom ones are looked through only for one of those)
			b.Text = S[key] .. (if Materials.builtin(S[key]) or table.find(names(), S[key]) then "" else " (not found)")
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

	return {
		pickers = pickers, numberField = numberField, textField = textField, toggleField = toggleField, choiceField = choiceField, materialField = materialField,
		colorField = colorField,
	}
end

return PanelFields
