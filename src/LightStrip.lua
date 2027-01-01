--[[
	LightStrip: The strip at the top of Lights' list (see Places): the traffic lights the panel's settings build, seen from the front, as they change: one
	head after another, each as it is at that moment, in the colors of the country picked in Light Models (see SignalStyles), its backplate, its housing's
	color and which way it lies as set. Drawn with frames, like the road from above (RoadStrip); a click opens the page Traffic Lights.
]]

local Config = require(script.Parent.Config)
local RoadStrip = require(script.Parent.RoadStrip)
local SignalStyles = require(script.Parent.SignalStyles)

local S, DEFAULTS = Config.S, Config.DEFAULTS

local LightStrip: any = {}

-- how high the picture is, the room under it, and the line of words
local HIGH, GAP, LINE = 60, 3, 18
-- SR Studios' own, and plain ones (which SignalStyles has no record of)
local PLAIN = {
	lamps = { Red = { { 58, 22, 24 }, { 255, 44, 38 } }, Yellow = { { 64, 48, 22 }, { 255, 190, 36 } }, Green = { { 18, 50, 30 }, { 40, 255, 130 } } },
	head = { lamp = 1.29, apart = 1.6, wide = 1.7, high = 4.9, board = { 2.6, 5.8, 0.2, 0, { 20, 20, 22 } } },
}
local ROW = { "Red", "Yellow", "Green" }

local function rgb(c: any): any
	return Color3.fromRGB(c[1], c[2], c[3])
end
local function same(a: any, b: any): boolean
	return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
end

-- What's lit, one moment after another: { lamps lit }, and how it's said.
local function moments(): ({ any }, string)
	local list, said = { { "Red" } }, "red"
	if S.LightsRedYellow > 0 then
		table.insert(list, { "Red", "Yellow" })
		said ..= ", red and yellow"
	end
	table.insert(list, { "Green" })
	table.insert(list, { "Yellow" })
	return list, said .. ", green, yellow"
end

-- Lays the strip in `parent`: ui has theme (the panel's); open(page) opens a page. Returns { frame, height, refresh (draws it as the settings now are; it
-- does so by itself after each change, while it's in sight), show(anew) (it's in sight now: draws it, if something has changed since, or anew) }: as
-- RoadStrip.lay does.
function LightStrip.lay(ui: any, parent: any, open: (page: string) -> ()): any
	local C = Enum.StudioStyleGuideColor
	local frame = Instance.new("Frame")
	frame.Name = "LightStrip"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, HIGH + GAP + LINE)
	local picture = Instance.new("TextButton")
	picture.Name, picture.Text = "Lights", ""
	picture.AutoButtonColor = false
	picture.ClipsDescendants = true
	picture.BorderSizePixel = 1
	picture.Size = UDim2.new(1, 0, 0, HIGH)
	ui.theme(picture, "BackgroundColor3", C.InputFieldBackground)
	ui.theme(picture, "BorderColor3", C.Border)
	picture.MouseButton1Click:Connect(function()
		open("Traffic Lights")
	end)
	picture.Parent = frame
	local says = Instance.new("TextLabel")
	says.Name = "Says"
	says.BackgroundTransparency = 1
	says.Font, says.TextSize = Enum.Font.SourceSans, 14
	says.TextXAlignment, says.TextTruncate = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd
	says.Position, says.Size = UDim2.fromOffset(0, HIGH + GAP), UDim2.new(1, 0, 0, LINE)
	ui.theme(says, "TextColor3", C.MainText)
	says.Parent = frame

	-- (the frames there are, kept from one drawing to the next)
	local kept, used = {}, 0
	-- A box about its middle, turned, its corners round by so many pixels.
	local function box(x: number, y: number, w: number, h: number, color: any, round: number, turn: number?, layer: number)
		used += 1
		local f = kept[used]
		if not f then
			f = Instance.new("Frame")
			f.Name = "Icon"
			f.BorderSizePixel = 0
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			Instance.new("UICorner").Parent = f
			f.Parent = picture
			kept[used] = f
		end
		f.Visible = true
		f.ZIndex = layer
		-- (whole pixels, an even number across: one thing's middle is exactly over the other's)
		f.Position = UDim2.fromOffset(math.round(x), math.round(y))
		f.Size = UDim2.fromOffset(math.max(math.round(w / 2), 1) * 2, math.max(math.round(h / 2), 1) * 2)
		f.BackgroundColor3, f.Rotation = color, turn or 0
		f:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, math.round(round))
	end

	-- (stale: something has changed since it was drawn; drawn: how wide it was then)
	local stale, drawn = false, 0
	local function refresh()
		used = 0
		stale, drawn = false, picture.AbsoluteSize.X
		local style = SignalStyles.of(S.LightsModels) or PLAIN
		-- (over the road, or on a post beside it)
		local head = (if S.LightsOn ~= "Posts" then style.over else nil) or style.head or PLAIN.head
		local lying = S.LightsHeads ~= "Vertical"
		local list, said = moments()
		local board = if S.LightsBackplates then head.board else nil
		-- (the housing's own color, but one that's been set goes before it)
		local housing = rgb(if style.color and same(S.LightsHeadColor, DEFAULTS.LightsHeadColor) then style.color else S.LightsHeadColor)
		local wide, high = if board then math.max(board[1], head.wide) else head.wide, if board then math.max(board[2], head.high) else head.high
		if lying then
			wide, high = high, wide
		end
		local across = math.max(picture.AbsoluteSize.X, 120)
		local px = math.min((HIGH - 8) / high, (across - 16) / (#list * wide * 1.35))
		local step = wide * px * 1.35
		local row, shapes = head.row or ROW, head.shapes or {}
		for k, lit in list do
			local x, y = across / 2 + (k - (#list + 1) / 2) * step, HIGH / 2
			local function put(w: number, h: number, color: any, round: number, layer: number)
				box(x, y, (if lying then h else w) * px, (if lying then w else h) * px, color, round * px, nil, layer)
			end
			if board then
				if board[4] > 0 then
					put(board[1], board[2], rgb({ 235, 235, 235 }), board[3], 2)
				end
				put(board[1] - 2 * board[4], board[2] - 2 * board[4], rgb(board[5]), board[3], 3)
			end
			put(head.wide, head.high, housing, if head.round then head.wide / 2 else 0.12, 4)
			for i, lamp in row do
				local colors = style.lamps[lamp]
				local on = colors ~= nil and table.find(lit, lamp) ~= nil
				local off = (i - (#row + 1) / 2) * head.apart * px
				local size = head.lamp * px
				local shape = shapes[i]
				local color = rgb(if not colors then { 30, 32, 32 } elseif on then colors[2] else colors[1])
				local function disc(more: number, of: any, layer: number)
					local s = (if shape == "Diamond" then size * 0.75 else size) + more
					box(x + (if lying then off else 0), y + (if lying then 0 else off), s, s, of, if shape == "Square" or shape == "Diamond" then 0 else s / 2,
						if shape == "Diamond" then 45 else nil, layer)
				end
				if on and math.abs(color.R - housing.R) + math.abs(color.G - housing.G) + math.abs(color.B - housing.B) < 0.5 then
					-- (a yellow lamp in a yellow housing: with a dark rim, or nobody sees it lit)
					disc(4, rgb({ 30, 30, 30 }), 5)
				end
				disc(0, color, 6)
			end
		end
		for k = used + 1, #kept do
			kept[k].Visible = false
		end
		-- (a long name and all four don't fit side by side; what it's called is on the row under it too)
		says.Text = if #list > 3 and #S.LightsModels > 12 then string.upper(string.sub(said, 1, 1)) .. string.sub(said, 2) else S.LightsModels .. ": " .. said
	end
	-- (again after each change, once all that belongs to it is set; while nobody sees it, not before it's in sight again: see show)
	local waiting = false
	local function later()
		stale = true
		if not waiting then
			waiting = true
			task.defer(function()
				waiting = false
				if stale and RoadStrip.seen(frame) then
					refresh()
				end
			end)
		end
	end
	table.insert(Config.onSave, later)
	picture:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if picture.AbsoluteSize.X ~= drawn then
			later()
		end
	end)
	frame.Parent = parent
	refresh()
	return { frame = frame, height = HIGH + GAP + LINE, refresh = refresh, show = function(anew: boolean?)
		if anew or stale then
			refresh()
		end
	end }
end

return LightStrip
