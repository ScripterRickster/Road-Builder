--[[
	PreviewText: What SurfaceGuis say and show, made of thin blocks instead (PreviewText.draw), for the preview windows: a ViewportFrame draws none of
	them, so signs would be blank there. A letter is a few strokes; a plain Frame (part of the person on a pedestrian signal, say) one block; an image a
	clear sheet with that on it as a Decal, which one does draw. What a gui that isn't on has stays dark.
]]

local PreviewText: any = {}

-- Each letter's strokes: x0, y0, x1, y1, from 0 to 1 across it and up it.
local GLYPHS: { [string]: { { number } } } = {
	A = { { 0, 0, 0.5, 1 }, { 0.5, 1, 1, 0 }, { 0.2, 0.36, 0.8, 0.36 } },
	B = { { 0, 0, 0, 1 }, { 0, 1, 0.75, 1 }, { 0, 0.52, 0.8, 0.52 }, { 0, 0, 0.75, 0 }, { 0.9, 0.95, 0.9, 0.57 }, { 1, 0.46, 1, 0.06 } },
	C = { { 1, 0.95, 0.2, 1 }, { 0, 0.9, 0, 0.1 }, { 0.2, 0, 1, 0.05 } },
	D = { { 0, 0, 0, 1 }, { 0, 1, 0.65, 1 }, { 0.65, 1, 1, 0.8 }, { 1, 0.8, 1, 0.2 }, { 1, 0.2, 0.65, 0 }, { 0.65, 0, 0, 0 } },
	E = { { 0, 0, 0, 1 }, { 0, 1, 1, 1 }, { 0, 0.52, 0.85, 0.52 }, { 0, 0, 1, 0 } },
	F = { { 0, 0, 0, 1 }, { 0, 1, 1, 1 }, { 0, 0.5, 0.85, 0.5 } },
	G = { { 1, 0.95, 0.2, 1 }, { 0, 0.9, 0, 0.1 }, { 0.2, 0, 1, 0 }, { 1, 0, 1, 0.46 }, { 1, 0.46, 0.55, 0.46 } },
	H = { { 0, 0, 0, 1 }, { 1, 0, 1, 1 }, { 0, 0.5, 1, 0.5 } },
	I = { { 0.5, 0, 0.5, 1 } },
	J = { { 0.9, 1, 0.9, 0.15 }, { 0.9, 0.1, 0.55, 0 }, { 0.55, 0, 0, 0.05 } },
	K = { { 0, 0, 0, 1 }, { 0, 0.4, 0.95, 1 }, { 0.3, 0.55, 1, 0 } },
	L = { { 0, 0, 0, 1 }, { 0, 0, 1, 0 } },
	M = { { 0, 0, 0, 1 }, { 0, 1, 0.5, 0.25 }, { 0.5, 0.25, 1, 1 }, { 1, 1, 1, 0 } },
	N = { { 0, 0, 0, 1 }, { 0, 1, 1, 0 }, { 1, 0, 1, 1 } },
	O = { { 0.2, 1, 0.8, 1 }, { 1, 0.88, 1, 0.12 }, { 0.8, 0, 0.2, 0 }, { 0, 0.12, 0, 0.88 } },
	P = { { 0, 0, 0, 1 }, { 0, 1, 0.8, 1 }, { 1, 0.94, 1, 0.52 }, { 0.8, 0.46, 0, 0.46 } },
	Q = { { 0.2, 1, 0.8, 1 }, { 1, 0.88, 1, 0.12 }, { 0.8, 0, 0.2, 0 }, { 0, 0.12, 0, 0.88 }, { 0.6, 0.28, 1.05, -0.1 } },
	R = { { 0, 0, 0, 1 }, { 0, 1, 0.8, 1 }, { 1, 0.94, 1, 0.54 }, { 0.8, 0.48, 0, 0.48 }, { 0.5, 0.48, 1, 0 } },
	S = { { 0.95, 0.97, 0.2, 1 }, { 0, 0.92, 0, 0.6 }, { 0.12, 0.54, 0.88, 0.48 }, { 1, 0.42, 1, 0.1 }, { 0.8, 0, 0, 0.03 } },
	T = { { 0, 1, 1, 1 }, { 0.5, 1, 0.5, 0 } },
	U = { { 0, 1, 0, 0.12 }, { 0.2, 0, 0.8, 0 }, { 1, 0.12, 1, 1 } },
	V = { { 0, 1, 0.5, 0 }, { 0.5, 0, 1, 1 } },
	W = { { 0, 1, 0.25, 0 }, { 0.25, 0, 0.5, 0.8 }, { 0.5, 0.8, 0.75, 0 }, { 0.75, 0, 1, 1 } },
	X = { { 0, 0, 1, 1 }, { 0, 1, 1, 0 } },
	Y = { { 0, 1, 0.5, 0.46 }, { 1, 1, 0.5, 0.46 }, { 0.5, 0.46, 0.5, 0 } },
	Z = { { 0, 1, 1, 1 }, { 1, 1, 0, 0 }, { 0, 0, 1, 0 } },
	["0"] = { { 0.2, 1, 0.8, 1 }, { 1, 0.88, 1, 0.12 }, { 0.8, 0, 0.2, 0 }, { 0, 0.12, 0, 0.88 } },
	["1"] = { { 0.55, 0, 0.55, 1 }, { 0.55, 1, 0.15, 0.8 } },
	["2"] = { { 0.05, 0.95, 0.8, 1 }, { 1, 0.92, 1, 0.6 }, { 1, 0.6, 0, 0 }, { 0, 0, 1, 0 } },
	["3"] = { { 0, 1, 0.8, 1 }, { 1, 0.94, 1, 0.58 }, { 0.8, 0.52, 0.3, 0.52 }, { 1, 0.46, 1, 0.08 }, { 0.8, 0, 0, 0 } },
	["4"] = { { 0.75, 0, 0.75, 1 }, { 0.75, 1, 0, 0.28 }, { 0, 0.28, 1, 0.28 } },
	["5"] = { { 0.95, 1, 0.1, 1 }, { 0.1, 1, 0.05, 0.56 }, { 0.05, 0.58, 0.8, 0.6 }, { 1, 0.52, 1, 0.1 }, { 0.8, 0, 0, 0.02 } },
	["6"] = { { 0.9, 1, 0.3, 0.98 }, { 0.05, 0.85, 0, 0.12 }, { 0.2, 0, 0.8, 0 }, { 1, 0.1, 1, 0.48 }, { 0.8, 0.58, 0.05, 0.54 } },
	["7"] = { { 0, 1, 1, 1 }, { 1, 1, 0.35, 0 } },
	["8"] = { { 0.2, 1, 0.8, 1 }, { 0.95, 0.94, 0.95, 0.58 }, { 0.05, 0.94, 0.05, 0.58 }, { 0.12, 0.52, 0.88, 0.52 }, { 1, 0.46, 1, 0.08 }, { 0, 0.46, 0, 0.08 }, { 0.2, 0, 0.8, 0 } },
	["9"] = { { 0.1, 0, 0.7, 0.02 }, { 0.95, 0.15, 1, 0.88 }, { 0.8, 1, 0.2, 1 }, { 0, 0.9, 0, 0.52 }, { 0.2, 0.42, 0.95, 0.46 } },
	["-"] = { { 0.1, 0.42, 0.9, 0.42 } },
	["+"] = { { 0, 0.42, 1, 0.42 }, { 0.5, 0.12, 0.5, 0.72 } },
	["/"] = { { 0, -0.1, 1, 1.1 } },
	["."] = { { 0.5, 0, 0.5, 0.1 } },
	[","] = { { 0.55, 0.08, 0.35, -0.14 } },
	["'"] = { { 0.5, 1, 0.5, 0.75 } },
	["&"] = { { 1, 0, 0.2, 0.85 }, { 0.2, 0.85, 0.5, 1 }, { 0.5, 1, 0.7, 0.8 }, { 0.7, 0.8, 0.05, 0.3 }, { 0.05, 0.3, 0.3, 0 }, { 0.3, 0, 1, 0.4 } },
	["!"] = { { 0.5, 1, 0.5, 0.35 }, { 0.5, 0.1, 0.5, 0 } },
}
-- how wide each letter is as a share of the text's size, as in the signs' font (the rest: 0.47); how thick a stroke, how high a capital from the middle
-- of its lowest to that of its highest (0.525 in all, as in that font), and a small letter for it; how far each stroke lies over the one before it, so
-- that none flicker where they cross
local WIDE = {
	[" "] = 0.2, I = 0.25, M = 0.62, W = 0.66, F = 0.43, L = 0.43, ["1"] = 0.42, ["-"] = 0.33, ["/"] = 0.33, ["."] = 0.22, [","] = 0.22, ["'"] = 0.22,
	["!"] = 0.26,
}
local THICK, HIGH, SMALL, OVER = 0.11, 0.415, 0.72, 0.004

-- A face of part p (a SurfaceGui's): its middle, x to the right and y up as whoever looks at it sees it, z toward them; and how wide and high it is.
local function faceOf(p: any, face: any): (any, number, number)
	local size = p.Size
	-- (on top or underneath, as on a part that lies on its back: a gui's right is -z there)
	if face == Enum.NormalId.Top or face == Enum.NormalId.Bottom then
		local side = if face == Enum.NormalId.Top then 1 else -1
		return p.CFrame * CFrame.fromMatrix(Vector3.new(0, side * size.Y / 2, 0), Vector3.new(0, 0, -1), Vector3.new(-side, 0, 0)), size.Z, size.X
	end
	local turn = if face == Enum.NormalId.Front then math.pi elseif face == Enum.NormalId.Back then 0
		elseif face == Enum.NormalId.Right then math.pi / 2 else -math.pi / 2
	local along = face == Enum.NormalId.Front or face == Enum.NormalId.Back
	return p.CFrame * CFrame.Angles(0, turn, 0) * CFrame.new(0, 0, (if along then size.Z else size.X) / 2), if along then size.X else size.Z, size.Y
end

-- Draws what gui (a SurfaceGui, on) has, on its part, into parent.
local function drawGui(gui: any, parent: any)
	local at, W, H = faceOf(gui.Parent, gui.Face)
	local pps = if gui.SizingMode == Enum.SurfaceGuiSizingMode.PixelsPerStud then gui.PixelsPerStud else gui.CanvasSize.X / math.max(W, 0.01)
	local bright = gui.LightInfluence == 0
	local level = 0
	local function block(frame: any, x: number, y: number, w: number, h: number, turn: number, color: any): any
		level += 1
		local p: any = Instance.new("Part")
		p.Name = "PreviewText"
		p.Anchored, p.CanCollide, p.CastShadow = true, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Material = if bright then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Color = color
		p.Size = Vector3.new(math.max(w, 0.05), math.max(h, 0.05), 0.05)
		p.CFrame = frame * CFrame.new(x, y, -0.01 + OVER * level) * CFrame.Angles(0, 0, turn)
		p.Parent = parent
		return p
	end
	local function text(label: any, frame: any, w: number, h: number)
		local lines = string.split(label.Text, "\n")
		local function widthOf(line: string): number
			local sum = 0
			for ch in string.gmatch(line, utf8.charpattern) do
				sum += WIDE[string.upper(ch)] or 0.47
			end
			return sum
		end
		local widest = 0.1
		for _, line in lines do
			widest = math.max(widest, widthOf(line))
		end
		local size = if label.TextScaled then math.min(h / #lines, w / widest) else label.TextSize / pps
		for i, line in lines do
			local long = widthOf(line) * size
			local x = if label.TextXAlignment == Enum.TextXAlignment.Left then -w / 2
				elseif label.TextXAlignment == Enum.TextXAlignment.Right then w / 2 - long
				else -long / 2
			local y = ((#lines + 1) / 2 - i) * size
			for ch in string.gmatch(line, utf8.charpattern) do
				local big = string.upper(ch)
				local step = (WIDE[big] or 0.47) * size
				local high = HIGH * size * (if ch ~= big then SMALL else 1)
				local wide, foot = math.max(step - 0.17 * size, 0.02), y - HIGH * size / 2
				for _, s in GLYPHS[big] or {} do
					local a = Vector3.new(x + step / 2 + (s[1] - 0.5) * wide, foot + s[2] * high, 0)
					local b = Vector3.new(x + step / 2 + (s[3] - 0.5) * wide, foot + s[4] * high, 0)
					local v = b - a
					block(frame, (a.X + b.X) / 2, (a.Y + b.Y) / 2, v.Magnitude + THICK * size, THICK * size, math.atan2(v.Y, v.X), label.TextColor3)
				end
				x += step
			end
		end
	end
	-- (frame: the middle of what `inst` is in, that being w by h studs)
	local function walk(inst: any, frame: any, w: number, h: number)
		local list, place = {}, {}
		for i, c in inst:GetChildren() do
			if c:IsA("GuiObject") and c.Visible then
				table.insert(list, c)
				place[c] = i
			end
		end
		table.sort(list, function(a, b)
			return if a.ZIndex ~= b.ZIndex then a.ZIndex < b.ZIndex else place[a] < place[b]
		end)
		for _, c in list do
			local cw, ch = w * c.Size.X.Scale + c.Size.X.Offset / pps, h * c.Size.Y.Scale + c.Size.Y.Offset / pps
			local x = w * c.Position.X.Scale + c.Position.X.Offset / pps - c.AnchorPoint.X * cw + cw / 2 - w / 2
			local y = h / 2 - (h * c.Position.Y.Scale + c.Position.Y.Offset / pps - c.AnchorPoint.Y * ch + ch / 2)
			local own = frame * CFrame.new(x, y, 0) * CFrame.Angles(0, 0, -math.rad(c.Rotation))
			if c.BackgroundTransparency < 0.95 and not c:FindFirstChildOfClass("UIGradient") then
				block(own, 0, 0, cw, ch, 0, c.BackgroundColor3)
			end
			if c:IsA("TextLabel") and c.Text ~= "" and c.TextTransparency < 0.95 then
				text(c, own, cw, ch)
			elseif c:IsA("ImageLabel") and c.Image ~= "" and c.ImageTransparency < 0.95 then
				local sheet = block(own, 0, 0, cw, ch, 0, c.ImageColor3)
				local d = Instance.new("Decal")
				d.Face = Enum.NormalId.Back
				d.Texture, d.Color3, d.Transparency = c.Image, c.ImageColor3, c.ImageTransparency
				sheet.Transparency = 1
				d.Parent = sheet
			end
			walk(c, own, cw, ch)
		end
	end
	walk(gui, at, W, H)
end

-- Every SurfaceGui in `model` that's on drawn with blocks, and none left.
function PreviewText.draw(model: any)
	local guis = {}
	for _, d in model:GetDescendants() do
		if d:IsA("SurfaceGui") and d.Parent:IsA("BasePart") then
			table.insert(guis, d)
		end
	end
	for _, gui in guis do
		if gui.Enabled and gui.Parent.Transparency < 1 then
			drawGui(gui, gui.Parent.Parent)
		end
		gui:Destroy()
	end
end

return PreviewText
