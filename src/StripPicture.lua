--[[
	StripPicture: What the pictures over Bridges' and Tunnels' lists are drawn with (see BridgeStrip, TunnelStrip): RoadStrip's frame, highlight, line of
	words and clicks, for a picture that isn't cut into columns. Flat shapes, each over those before it (pen: box, line, disc), kept from one drawing to
	the next; and the pieces that can be pointed at (pen.piece), each of one or more boxes, a later one over those before it. A piece that's one box lights
	up as one of the road does; one along a curve, by what's drawn of it (pen.owner) itself.
]]

local Config = require(script.Parent.Config)
local Features = require(script.Parent.Features)
local RoadStrip = require(script.Parent.RoadStrip)

local C = Enum.StudioStyleGuideColor

local StripPicture: any = {}

-- how high the picture is, how far under it the line in words lies, and how high that is (as the road's)
local HIGH, GAP, LINE = 60, 3, 18
StripPicture.HIGH = HIGH

-- A color, darker (by under 1) or lighter (over 1: the rest of the way to white).
function StripPicture.shade(color: any, by: number): any
	if by > 1 then
		return color:Lerp(Color3.new(1, 1, 1), by - 1)
	end
	return Color3.new(color.R * by, color.G * by, color.B * by)
end

-- How many studs, in words.
function StripPicture.studs(n: number): string
	n = math.round(n * 100) / 100
	return string.format("%g stud%s", n, if n == 1 then "" else "s")
end

-- Lays a strip in `parent`, as RoadStrip.lay does (ui, open: see there). of: name; colors: the settings of the colors that show, which the color picker
-- changes before they're saved; draw(pen, w): draws what's set, w pixels wide, and gives it in words: the longest first, of which the first that fits is
-- shown. Returns what RoadStrip.lay does.
function StripPicture.lay(ui: any, parent: any, open: (page: string, fields: any?) -> (), of: any): any
	local frame = Instance.new("Frame")
	frame.Name = of.name
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, HIGH + GAP + LINE)
	local picture = Instance.new("Frame")
	picture.Name = "Picture"
	picture.ClipsDescendants = true
	picture.BorderSizePixel = 1
	picture.Size = UDim2.new(1, 0, 0, HIGH)
	ui.theme(picture, "BackgroundColor3", C.InputFieldBackground)
	ui.theme(picture, "BorderColor3", C.Border)
	picture.Parent = frame
	local says = Instance.new("TextLabel")
	says.Name = "Says"
	says.BackgroundTransparency = 1
	says.Font, says.TextSize = Enum.Font.SourceSans, 14
	says.Position, says.Size = UDim2.fromOffset(0, HIGH + GAP), UDim2.new(1, 0, 0, LINE)
	says.TextXAlignment, says.TextTruncate = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd
	ui.theme(says, "TextColor3", C.MainText)
	says.Parent = frame

	local function pool(make: () -> any): any
		local list, n = {}, 0
		return {
			take = function(): any
				n += 1
				if not list[n] then
					list[n] = make()
					list[n].Parent = picture
				end
				list[n].Visible = true
				return list[n]
			end,
			done = function()
				for k = n + 1, #list do
					list[k].Visible = false
				end
				n = 0
			end,
		}
	end
	local shapes = pool(function(): any
		local f = Instance.new("Frame")
		f.Name = "Paint"
		f.BorderSizePixel = 0
		return f
	end)
	-- (what's pointed at: lit up)
	local glows = pool(function(): any
		local f = Instance.new("Frame")
		f.Name = "Glow"
		f.BorderSizePixel = 0
		f.ZIndex = 4
		local ring = Instance.new("UIStroke")
		ring.Thickness = 2
		ring.Parent = f
		ui.theme(f, "BackgroundColor3", C.DialogMainButton)
		ui.theme(ring, "Color", C.DialogMainButton)
		return f
	end)

	local function color(what: any): any
		return settings().Studio.Theme:GetColor(what)
	end
	local rest = ""
	local function tell(text: string?, link: boolean?)
		says.Text = text or rest
		says.TextColor3 = color(if link then C.LinkText else C.MainText)
	end
	local pieceOf: { [any]: any } = {}
	local pointed: any = nil
	-- (the shapes lit up, and the color each has else)
	local lit: { [any]: any } = {}
	local function point(b: any)
		pointed = b
		local p = b and pieceOf[b]
		for f, tint in lit do
			f.BackgroundColor3 = tint
		end
		table.clear(lit)
		local drawn = p ~= nil and #p.boxes > 1 and #p.shapes > 0
		for _, f in if drawn then p.shapes else {} do
			lit[f] = f.BackgroundColor3
			f.BackgroundColor3 = f.BackgroundColor3:Lerp(color(C.DialogMainButton), 0.8)
		end
		for _, at in if p and not drawn then p.boxes else {} do
			local f = glows.take()
			local inset = math.min(2, math.floor((math.min(at[3] - at[1], at[4] - at[2]) - 1) / 2))
			f.Position = UDim2.fromOffset(at[1] + inset, at[2] + inset)
			f.Size = UDim2.fromOffset(math.max(at[3] - at[1] - 2 * inset, 1), math.max(at[4] - at[2] - 2 * inset, 1))
			-- (all of the picture: just its edge)
			f.BackgroundTransparency = if p.all then 1 else 0.7
		end
		glows.done()
		if p then
			tell(p.says, Features.on(p.page))
		else
			tell(nil)
		end
	end
	local zones = pool(function(): any
		local b = Instance.new("TextButton")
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
		return b
	end)

	-- (owner: the piece that what's drawn from here on is of)
	local pen: any = { high = HIGH, owner = nil }
	local wide, pieces = 0, {}
	local function shape(tint: any, clear: number?, round: number?): any
		local f = shapes.take()
		f.BackgroundColor3, f.BackgroundTransparency = tint, clear or 0
		if pen.owner then
			table.insert(pen.owner.shapes, f)
		end
		local corner = f:FindFirstChildOfClass("UICorner")
		if round and not corner then
			corner = Instance.new("UICorner")
			corner.Parent = f
		end
		if corner then
			corner.CornerRadius = UDim.new(0, round or 0)
		end
		return f
	end
	-- A box from one corner to the other, in whole pixels, a pixel wide and high at the least; what's past the picture's edges left out.
	function pen.box(x0: number, y0: number, x1: number, y1: number, tint: any, clear: number?)
		x0, y0 = math.round(x0), math.round(y0)
		x1, y1 = math.max(math.round(x1), x0 + 1), math.max(math.round(y1), y0 + 1)
		x0, y0, x1, y1 = math.max(x0, 0), math.max(y0, 0), math.min(x1, wide), math.min(y1, HIGH)
		if x1 > x0 and y1 > y0 then
			local f = shape(tint, clear)
			f.AnchorPoint, f.Rotation = Vector2.zero, 0
			f.Position, f.Size = UDim2.fromOffset(x0, y0), UDim2.fromOffset(x1 - x0, y1 - y0)
		end
	end
	-- A round one, d across, about its middle (one cut off by the picture's edges too: Studio does that).
	function pen.disc(x: number, y: number, d: number, tint: any, clear: number?)
		d = math.max(math.round(d), 1)
		local f = shape(tint, clear, math.ceil(d / 2))
		f.AnchorPoint, f.Rotation = Vector2.zero, 0
		f.Position, f.Size = UDim2.fromOffset(math.round(x - d / 2), math.round(y - d / 2)), UDim2.fromOffset(d, d)
	end
	-- A line from a to b. (At a slant it's a bar turned about its middle, in parts of the picture's size, as an offset has whole pixels only; and Studio
	-- doesn't cut what's turned off at the picture's edges, so it ends within them. An upright or a level one is in whole pixels; but free: part of a curve,
	-- it lies where that goes, turned a hair, as what's turned isn't moved to those.)
	function pen.line(ax: number, ay: number, bx: number, by: number, thick: number, tint: any, clear: number?, free: boolean?)
		thick = math.max(thick, 1)
		local dx, dy = bx - ax, by - ay
		if not free and (math.abs(dx) < 0.4 or math.abs(dy) < 0.4) then
			thick = math.round(thick)
			if math.abs(dx) < math.abs(dy) then
				local x = math.round((ax + bx - thick) / 2)
				pen.box(x, math.min(ay, by), x + thick, math.max(ay, by), tint, clear)
			else
				local y = math.round((ay + by - thick) / 2)
				pen.box(math.min(ax, bx), y, math.max(ax, bx), y + thick, tint, clear)
			end
			return
		end
		local from, to, edge = 0, 1, thick / 2 + 0.5
		for _, one in { { ax, dx, wide }, { ay, dy, HIGH } } do
			if math.abs(one[2]) < 1e-3 then
				if one[1] < edge or one[1] > one[3] - edge then
					return
				end
				continue
			end
			local t0, t1 = (edge - one[1]) / one[2], (one[3] - edge - one[1]) / one[2]
			from, to = math.max(from, math.min(t0, t1)), math.min(to, math.max(t0, t1))
		end
		if to - from < 1e-3 then
			return
		end
		ax, ay, bx, by = ax + dx * from, ay + dy * from, ax + dx * to, ay + dy * to
		local f = shape(tint, clear)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale((ax + bx) / 2 / wide, (ay + by) / 2 / HIGH)
		f.Size = UDim2.fromScale(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / wide, thick / HIGH)
		local turn = math.deg(math.atan2(dy, dx))
		f.Rotation = if math.abs(turn) < 0.05 then 0.05 else turn
	end
	-- A line through points, each { x, y }: a curve, in turned bars that reach into one another.
	function pen.curve(points: { any }, thick: number, tint: any, clear: number?)
		for k = 2, #points do
			local a, b = points[k - 1], points[k]
			local dx, dy = b[1] - a[1], b[2] - a[2]
			local long = math.max(math.sqrt(dx * dx + dy * dy), 1e-3)
			local more = math.min(thick * 0.3, 1) / long
			pen.line(a[1] - dx * more, a[2] - dy * more, b[1] + dx * more, b[2] + dy * more, thick, tint, clear, true)
		end
	end
	-- A thin thing's color: the one it has, or where it would hardly show on the picture's ground, one that does. Returns whether it's its own, too.
	function pen.seen(tint: any): (any, boolean)
		local ground = color(C.InputFieldBackground)
		if math.max(math.abs(tint.R - ground.R), math.abs(tint.G - ground.G), math.abs(tint.B - ground.B)) > 0.25 then
			return tint, true
		end
		return tint:Lerp(if ground.G > 0.5 then Color3.fromRGB(70, 75, 80) else Color3.fromRGB(235, 235, 235), 0.45), false
	end
	-- The color of a thin thing on the far side: paler.
	function pen.far(tint: any): any
		return (pen.seen(tint)):Lerp(color(C.InputFieldBackground), 0.42)
	end
	-- An upright box in its own color; where that hardly shows, with an edge down each side that does.
	function pen.post(x0: number, y0: number, x1: number, y1: number, tint: any)
		x0 = math.round(x0)
		x1 = math.max(math.round(x1), x0 + 1)
		pen.box(x0, y0, x1, y1, tint)
		local edge, own = pen.seen(tint)
		if not own then
			pen.box(x0, y0, x0 + 1, y1, edge)
			pen.box(x1 - 1, y0, x1, y1, edge)
		end
	end
	-- What can be pointed at: its name, the page that sets it, what it's called in words, and which fields of that page it's about (their labels). The boxes
	-- it takes up: add(x0, y0, x1, y1), as many as it likes, each `least` pixels wide and high at the least.
	function pen.piece(name: string, page: string, text: string, fields: any?): any
		local p: any = { name = name, page = page, says = text, fields = fields, boxes = {}, shapes = {} }
		function p.add(x0: number, y0: number, x1: number, y1: number, least: number?)
			local function span(a: number, b: number, most: number): (number, number)
				a, b = math.round(a), math.round(b)
				local lack = math.max((least or 5) - (b - a), 0)
				a -= lack // 2
				b += lack - lack // 2
				if a < 0 then
					a, b = 0, b - a
				elseif b > most then
					a, b = a - (b - most), most
				end
				return math.max(a, 0), math.min(b, most)
			end
			x0, x1 = span(x0, x1, wide)
			y0, y1 = span(y0, y1, HIGH)
			table.insert(p.boxes, { x0, y0, x1, y1 })
		end
		table.insert(pieces, p)
		return p
	end
	-- The buttons for those: each box without what a later one's lies over (never one over another: the mouse would be in both).
	local function lay()
		local list: { any } = {}
		for _, p in pieces do
			for _, at in p.boxes do
				local left = {}
				for _, r in list do
					if at[1] >= r[3] or at[3] <= r[1] or at[2] >= r[4] or at[4] <= r[2] then
						table.insert(left, r)
						continue
					end
					local y0, y1 = math.max(r[2], at[2]), math.min(r[4], at[4])
					for _, one in { { r[1], r[2], r[3], at[2] }, { r[1], at[4], r[3], r[4] }, { r[1], y0, at[1], y1 }, { at[3], y0, r[3], y1 } } do
						if one[3] > one[1] and one[4] > one[2] then
							table.insert(left, { one[1], one[2], one[3], one[4], r[5] })
						end
					end
				end
				table.insert(left, { at[1], at[2], at[3], at[4], p })
				list = left
			end
		end
		for _, r in list do
			local b = zones.take()
			b.Name = r[5].name
			b.Position, b.Size = UDim2.fromOffset(r[1], r[2]), UDim2.fromOffset(r[3] - r[1], r[4] - r[2])
			pieceOf[b] = r[5]
		end
	end

	-- (stale: something has changed since it was drawn; drawn: how wide it was then)
	local stale, drawn = false, 0
	local function wideNow(): number
		return math.max(math.floor(picture.AbsoluteSize.X), 40)
	end
	local function refresh()
		wide = wideNow()
		stale, drawn = false, wide
		-- (still pointed at, if there's still such a piece: what it is now)
		local was = pointed and pieceOf[pointed] and pieceOf[pointed].name
		table.clear(pieceOf)
		table.clear(pieces)
		table.clear(lit)
		pen.owner = nil
		local words = of.draw(pen, wide)
		lay()
		shapes.done()
		zones.done()
		rest = words[#words]
		for k = #words, 1, -1 do
			if game:GetService("TextService"):GetTextSize(words[k], 14, Enum.Font.SourceSans, Vector2.new(4000, 100)).X <= wide then
				rest = words[k]
			end
		end
		local now = pointed and pieceOf[pointed]
		point(if now and pointed.Visible and now.name == was then pointed else nil)
	end

	-- (again after each change, once all that belongs to it is set; while nobody sees it, not before it's in sight again: see RoadStrip)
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
	return { frame = frame, height = HIGH + GAP + LINE, refresh = refresh, show = function(anew: boolean?)
		if anew or stale then
			refresh()
		end
	end }
end

return StripPicture
