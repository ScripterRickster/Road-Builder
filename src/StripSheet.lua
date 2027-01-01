--[[
	StripSheet: What the pictures over Junctions' and Land's lists are drawn on (see JunctionStrip, LandStrip), like the road's over Road's (RoadStrip): a
	frame as wide as its list with a line of words under it, and what draws on it with plain frames: boxes and discs in whole pixels, strokes at a slant
	(short ones end to end make a curve), and the pieces of it, each named and lit up as it's pointed at and leading to its page at a click. It's drawn
	again after every change, with the same frames, and only while it's in sight.
]]

local Config = require(script.Parent.Config)
local Features = require(script.Parent.Features)
local RoadStrip = require(script.Parent.RoadStrip)

local C = Enum.StudioStyleGuideColor

local StripSheet: any = {}

-- how far under the picture the line in words lies, and how high that is (as the road's)
local GAP, LINE = 3, 18

-- Lays a picture in `parent` (ui, open, and what's returned: as RoadStrip.lay has them). of: { name (the frame's), high, colors (the settings a color
-- picker changes before they're saved), draw(sheet, w) (draws it, w pixels wide; returns the line in words: several, the longest first, of which the first
-- that fits is shown) }.
function StripSheet.lay(ui: any, parent: any, open: (page: string, fields: any?) -> (), of: any): any
	local high: number = of.high
	local frame = Instance.new("Frame")
	frame.Name = of.name
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, high + GAP + LINE)
	local picture = Instance.new("Frame")
	picture.Name = "Picture"
	picture.ClipsDescendants = true
	picture.BorderSizePixel = 1
	picture.Size = UDim2.new(1, 0, 0, high)
	ui.theme(picture, "BackgroundColor3", C.InputFieldBackground)
	ui.theme(picture, "BorderColor3", C.Border)
	picture.Parent = frame
	local says = Instance.new("TextLabel")
	says.Name = "Says"
	says.BackgroundTransparency = 1
	says.Font, says.TextSize = Enum.Font.SourceSans, 14
	says.TextXAlignment, says.TextTruncate = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd
	says.Position, says.Size = UDim2.fromOffset(0, high + GAP), UDim2.new(1, 0, 0, LINE)
	ui.theme(says, "TextColor3", C.MainText)
	says.Parent = frame

	-- (what's pointed at: lit up)
	local glow = Instance.new("Frame")
	glow.Name = "Glow"
	glow.BorderSizePixel = 0
	glow.BackgroundTransparency = 0.7
	glow.ZIndex = 4
	glow.Visible = false
	local ring, bend = Instance.new("UIStroke"), Instance.new("UICorner")
	ring.Thickness = 2
	ring.Parent, bend.Parent = glow, glow
	ui.theme(glow, "BackgroundColor3", C.DialogMainButton)
	ui.theme(ring, "Color", C.DialogMainButton)
	glow.Parent = picture

	local sheet: any = {}

	-- The frames there are, kept from one drawing to the next: each lies over those before it.
	local kept: { any }, used = {}, 0
	local function take(round: number): any
		used += 1
		local one = kept[used]
		if not one then
			one = { frame = Instance.new("Frame"), corner = nil }
			one.frame.Name = "Paint"
			one.frame.BorderSizePixel = 0
			one.frame.Parent = picture
			kept[used] = one
		end
		if round > 0 and not one.corner then
			one.corner = Instance.new("UICorner")
			one.corner.Parent = one.frame
		end
		if one.corner then
			one.corner.CornerRadius = UDim.new(0, round)
		end
		one.frame.Visible = true
		return one.frame
	end
	-- A box between two corners, in whole pixels, at least one each way; round: how round its corners are.
	function sheet.box(x0: number, y0: number, x1: number, y1: number, color: any, round: number?)
		x0, y0 = math.round(x0), math.round(y0)
		x1, y1 = math.max(math.round(x1), x0 + 1), math.max(math.round(y1), y0 + 1)
		if x0 >= sheet.wide or x1 <= 0 or y0 >= high or y1 <= 0 then
			return
		end
		local f = take(math.max(math.round(round or 0), 0))
		f.AnchorPoint, f.Rotation = Vector2.zero, 0
		f.Position, f.Size = UDim2.fromOffset(x0, y0), UDim2.fromOffset(x1 - x0, y1 - y0)
		f.BackgroundColor3 = color
	end
	function sheet.disc(x: number, y: number, radius: number, color: any)
		local size = math.max(math.round(2 * radius), 1)
		x, y = math.round(x - size / 2), math.round(y - size / 2)
		sheet.box(x, y, x + size, y + size, color, math.ceil(size / 2))
	end
	-- A stroke from a to b (placed by parts of the picture's size, which may be parts of a pixel). Studio doesn't cut what's turned off at the picture's
	-- edges: it has to end within them.
	function sheet.bar(ax: number, ay: number, bx: number, by: number, thick: number, color: any)
		local dx, dy = bx - ax, by - ay
		if math.abs(dy) < 0.05 then
			sheet.box(math.min(ax, bx), ay - thick / 2, math.max(ax, bx), ay + thick / 2, color)
			return
		end
		local f = take(0)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale((ax + bx) / 2 / sheet.wide, (ay + by) / 2 / high)
		f.Size = UDim2.fromScale(math.sqrt(dx * dx + dy * dy) / sheet.wide, math.max(thick, 1) / high)
		f.BackgroundColor3, f.Rotation = color, math.deg(math.atan2(dy, dx))
	end

	-- The line under the picture: what's pointed at (link: a click does something), or else what it says of itself.
	local rest = ""
	local function tell(text: string?, link: boolean?)
		says.Text = text or rest
		says.TextColor3 = settings().Studio.Theme:GetColor(if link then C.LinkText else C.MainText)
	end
	local pieceOf: { [any]: any } = {}
	local pointed: any = nil
	local function point(b: any)
		pointed = b
		local p = b and pieceOf[b]
		glow.Visible = p ~= nil
		if p then
			local x0, y0, x1, y1 = math.max(p.x0, 0), math.max(p.y0, 0), math.min(p.x1, sheet.wide), math.min(p.y1, high)
			glow.Position = UDim2.fromOffset(x0 + 2, y0 + 2)
			glow.Size = UDim2.fromOffset(math.max(x1 - x0 - 4, 1), math.max(y1 - y0 - 4, 1))
			bend.CornerRadius = UDim.new(0, if p.round then math.ceil((x1 - x0) / 2) else 0)
			tell(p.says, Features.on(p.page))
		else
			tell(nil)
		end
	end
	local zones, taken = {} :: { any }, 0
	local function zone(): any
		taken += 1
		local b = zones[taken]
		if not b then
			b = Instance.new("TextButton")
			b.BackgroundTransparency = 1
			b.AutoButtonColor = false
			b.Text = ""
			b.ZIndex = 5
			b.MouseEnter:Connect(function()
				point(b)
			end)
			b.MouseLeave:Connect(function()
				-- (the next one may have been entered before this is left)
				if pointed == b then
					point(nil)
				end
			end)
			b.MouseButton1Click:Connect(function()
				local p = pieceOf[b]
				if p and Features.on(p.page) then
					point(nil)
					open(p.page, p.fields)
				end
			end)
			b.Parent = picture
			zones[taken] = b
		end
		b.Visible = true
		return b
	end
	-- What can be pointed at: p: { name, page, says, fields (which of that page's it's about: their labels), round (lit up as a disc), x0, y0, x1, y1 }, over
	-- what was there before; parts: the boxes it's made of, where it isn't one. None lies over another in the end (the mouse would be in both).
	local areas: { any } = {}
	function sheet.piece(p: any, parts: { any }?)
		for _, k in { "x0", "y0", "x1", "y1" } do
			p[k] = math.round(p[k])
		end
		for _, part in parts or { { p.x0, p.y0, p.x1, p.y1 } } do
			local x0, y0 = math.max(math.round(part[1]), 0), math.max(math.round(part[2]), 0)
			local x1, y1 = math.min(math.round(part[3]), sheet.wide), math.min(math.round(part[4]), high)
			if x1 <= x0 or y1 <= y0 then
				continue
			end
			local left = {}
			for _, a in areas do
				if a[3] <= x0 or a[1] >= x1 or a[4] <= y0 or a[2] >= y1 then
					table.insert(left, a)
					continue
				end
				-- (what's left of it over, under and beside the new one)
				local top, bottom = math.max(a[2], y0), math.min(a[4], y1)
				for _, s in { { a[1], a[2], a[3], top }, { a[1], bottom, a[3], a[4] }, { a[1], top, x0, bottom }, { x1, top, a[3], bottom } } do
					if s[3] > s[1] and s[4] > s[2] then
						table.insert(left, { s[1], s[2], s[3], s[4], a[5] })
					end
				end
			end
			table.insert(left, { x0, y0, x1, y1, p })
			areas = left
		end
	end

	-- (stale: something has changed since it was drawn; drawn: how wide it was then)
	local stale, drawn = false, 0
	local function wideNow(): number
		return math.max(math.floor(picture.AbsoluteSize.X), 120)
	end
	local function refresh()
		local w = wideNow()
		stale, drawn = false, w
		used, taken, areas = 0, 0, {}
		table.clear(pieceOf)
		sheet.wide = w
		sheet.back = settings().Studio.Theme:GetColor(C.InputFieldBackground)
		local lines: { string } = of.draw(sheet, w)
		rest = lines[#lines]
		for k = #lines, 1, -1 do
			local long = game:GetService("TextService"):GetTextSize(lines[k], 14, Enum.Font.SourceSans, Vector2.new(2000, 100)).X
			rest = if long <= w then lines[k] else rest
		end
		for _, a in areas do
			local b = zone()
			b.Name = a[5].name
			b.Position, b.Size = UDim2.fromOffset(a[1], a[2]), UDim2.fromOffset(a[3] - a[1], a[4] - a[2])
			pieceOf[b] = a[5]
		end
		for k = used + 1, #kept do
			kept[k].frame.Visible = false
		end
		for k = taken + 1, #zones do
			zones[k].Visible = false
		end
		-- (still pointed at, if it's still there: what it is now)
		point(if pointed and pointed.Visible then pointed else nil)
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
	if ui.shows then
		table.insert(ui.shows, later)
	end
	-- (a color while it's being picked)
	for _, key in if ui.refreshField then of.colors else {} do
		local before = ui.refreshField[key]
		ui.refreshField[key] = function()
			if before then
				before()
			end
			later()
		end
	end
	picture:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if wideNow() ~= drawn then
			later()
		end
	end)
	settings().Studio.ThemeChanged:Connect(later)
	frame.Parent = parent
	refresh()
	return { frame = frame, height = high + GAP + LINE, refresh = refresh, show = function(anew: boolean?)
		if anew or stale then
			refresh()
		end
	end }
end

return StripSheet
