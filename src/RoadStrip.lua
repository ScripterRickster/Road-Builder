--[[
	RoadStrip: The road the panel's settings build, seen from above, for the top of Road's list: everything across it where Lanes lays it,
	as wide as it's built and in its own color (sidewalks and their curbs, barriers, parking, emergency, bike, transit and HOV lanes, the
	lanes with an arrow the way each drives, the lines, each kind in its own width, the median), and under it the road in words. Along the
	road it's drawn closer together (see SHOWN), so that dashes and stalls show as such. Pointing at a piece lights it up and names it in that
	line; a click opens the page that sets it, a line's at the fields for its width and color. What a side of the road doesn't have (see ADDS)
	is offered beside it as a "+": that turns it on and opens its page. A Model Template road isn't drawn, the strip says what it's built
	from; banked curves, bridges and tunnels don't show, nor what's placed on a road once it's built (street furniture, speed bumps).
	It's drawn again after every change, with the same frames (see pool).
]]

local Config = require(script.Parent.Config)
local Features = require(script.Parent.Features)
local Lanes = require(script.Parent.Lanes)
local Mirror = require(script.Parent.Mirror)
local PieceTemplates = require(script.Parent.PieceTemplates)
local RoadData = require(script.Parent.RoadData)
local Templates = require(script.Parent.Templates)

local S = Config.S
local toColor = Config.toColor
local C = Enum.StudioStyleGuideColor

-- how high the strip is, how far under it the line in words lies, and how high that is
local HIGH, GAP, LINE = 60, 3, 18
-- the most pixels to a stud (so a narrow road looks narrow); and how many studs of the road show along it, more where its dashes take more for two
local MOST, SHOWN = 12, 40
-- a "+": its size, how wide it is with its name in it, and how wide a strip has room for that
local ADD, NAMED, ROOMY = 16, 72, 380
-- how much of the strip a line has, to point at, where there's room
local THIN = 9
-- a lane narrower than this many pixels has no arrow
local LEAST = 8

-- What's offered where a side of the road has none: its setting (after Left or Right), its page, and in words.
local ADDS = {
	{ key = "Sidewalk", page = "Sidewalks", name = "Sidewalk", says = "a sidewalk" },
	{ key = "BikeLane", page = "Bike Lanes", name = "Bike Lane", says = "a bike lane" },
	{ key = "Parking", page = "Parking", name = "Parking", says = "parking" },
}
-- The colors that show, which the color picker changes before they're saved.
local COLORS = {
	"RoadColor", "CenterColor", "MarkingColor", "SidewalkColor", "CurbColor", "MedianColor", "BarrierColor", "RailColor", "PostColor",
	"ShoulderColor", "BikeLaneColor", "ParkingColor", "ParkingLineColor", "TransitColor", "HOVColor",
}
local MEDIANS = {
	Painted = "Painted median", Raised = "Raised median", Grass = "Grass median", Open = "Open median", ["Turn Lane"] = "Turn lane in the middle",
}
-- A bicycle as it's painted on a bike lane, in its own units (see buildGenerated's bikeSymbols): its wheels' middles at x = -1 and 1.
local BICYCLE = {
	{ -1, 0, -0.1, -0.02 }, { -0.36, 0.74, 0.695, 0.74 }, { 0.38, 1.02, 0.7, 1.02 }, { -0.64, 0.96, -0.24, 0.96 },
	{ -1, 0, -0.36, 0.74 }, { -0.1, -0.02, 0.769, 0.56 }, { -0.1, -0.02, -0.43, 0.95 }, { 1, 0, 0.6, 1.02 },
}
-- Source Sans Bold, Studio's own: a line of it is this many ems high; and in ems, how wide a triangle in it is, how far under the top of its
-- line one pointing up starts, one pointing down, and how high they are.
local EM, TRIANGLE, UP, DOWN, TALL = 1.257, 0.877, 0.237, 0.257, 0.807
local WHITE = Color3.fromRGB(240, 240, 240)

local RoadStrip = {}

-- (fine: to a hundredth, for lines; else to a tenth)
local function wide(n: number, fine: boolean?): string
	local per = if fine then 100 else 10
	n = math.round(n * per) / per
	return string.format("%g stud%s wide", n, if n == 1 then "" else "s")
end

local function shade(color: any, by: number): any
	return Color3.new(color.R * by, color.G * by, color.B * by)
end

-- The road in words.
local function inWords(): string
	local n = S.LanesPerDirection
	return string.format("%d lane%s%s, %s", n, if n == 1 then "" else "s", if S.TwoWay then " each way" else ", one way", wide(S.Width))
end

-- What a Model Template road is built from.
local function modelSays(): string
	if S.Template ~= "Custom" then
		return string.format("This road is built from the model template %s.", S.Template)
	end
	local own = Templates.getTemplate("Model")
	return if own then string.format("This road is built from a model of your own: %s.", own.Name)
		else "This road is built from a model of your own. None is chosen yet."
end

--------------------------------------------------------------------------------
-- What there is across the road
--------------------------------------------------------------------------------

-- Everything across a road with the settings in force, its traffic keeping right, in studs from its middle (+ = right): lo, hi: how far
-- out it reaches; laneW: how wide a lane is, lineW: the widest line; paint: what's drawn, the lowest first: { lo, hi, color; line (one of the
-- lines), twin (close by the one before it), dash, gap (drawn in dashes), dots or bars (every so many studs a post, or a line across), sides
-- (a darker edge each side), stands (a barrier: never too thin to be seen), top (stands on the road) }; pieces: what can be pointed at, the
-- lowest first: { lo, hi, name, page, says, side, thin (a line or a barrier), fields (which fields of that page it's about: their labels) };
-- lanes: Lanes.list's; bikes: { x, width, travel, arrow, color }; stalls: { inner, outer, travel }; hatched: { inner, outer }.
local function across(): any
	local half = S.Width / 2
	-- (a Custom barrier with none chosen yet: as if there were none)
	local ok, edge, middle = pcall(PieceTemplates.barrierWidths)
	local bw, mbw = if ok then edge else nil, if ok then middle else nil
	local lines, layout = Lanes.markingLines(bw, mbw)
	local c = layout.center
	local road, line = toColor(S.RoadColor), toColor(S.MarkingColor)
	local r: any = { lo = -half, hi = half, laneW = layout.laneW, lineW = 0, paint = {}, pieces = {}, bikes = {}, stalls = {}, hatched = {} }

	local function fill(lo: number, hi: number, color: any, more: any?)
		local p = more or {}
		p.lo, p.hi, p.color = lo, hi, color
		table.insert(r.paint, p)
	end
	local function piece(lo: number, hi: number, name: string, page: string, says: string, side: number?, thin: boolean?, fields: any?)
		table.insert(r.pieces, { lo = lo, hi = hi, name = name, page = page, says = says, side = side, thin = thin, fields = fields })
	end
	-- (a barrier `w` wide about x)
	local function stand(x: number, w: number, kind: string, median: boolean, name: string, page: string, side: number?)
		local color, posts = toColor(S.BarrierColor), nil
		if kind == "Guardrail" then
			color, posts = toColor(S.RailColor), toColor(S.PostColor)
		elseif kind == "Custom" then
			-- (the widest of what runs along it)
			local most = 0
			for _, s in PieceTemplates.barrierTemplate(median).strips do
				if s.hi - s.lo > most then
					most, color = s.hi - s.lo, s.base.Color
				end
			end
		end
		fill(x - w / 2, x + w / 2, color, { top = true, sides = true, stands = true })
		if posts and S.PostSpacing > 0 then
			fill(x - w / 2, x + w / 2, shade(posts, 0.6), { top = true, dots = S.PostSpacing, stands = true })
		end
		local says = if kind == "Guardrail" then "Guardrail" elseif kind == "Custom" then "Barrier of your own" else "Concrete barrier"
		piece(x - w / 2, x + w / 2, name, page, says .. ", " .. wide(w), side, true)
	end
	-- (posts or low curbs along a line, as buildGenerated's separatorRun stands them)
	local function separator(x: number, posts: boolean, curbs: boolean)
		if curbs then
			fill(x - 0.3, x + 0.3, toColor(S.CurbColor), { top = true, dash = 6, gap = 3 })
		end
		if posts then
			fill(x - 0.35, x + 0.35, WHITE, { top = true, dots = 10 })
		end
	end

	-- the road, open down an open median
	if layout.gap then
		fill(-half, c - layout.gap, road)
		fill(c + layout.gap, half, road)
	else
		fill(-half, half, road)
	end
	piece(-half, half, "Road", "Road", "Road surface, " .. wide(S.Width))

	-- (transit and HOV lanes: whose the line between each and the next is, the first's where two share it; and how far from where a line lies
	-- the paint of one begins, clear of that line or both of two, as buildGenerated lays it)
	local reserved, owner = Lanes.reservedLanes(layout), {} :: { [number]: any }
	for _, rl in reserved do
		if rl.line then
			local key = math.round(rl.line * 1000)
			owner[key] = owner[key] or rl
		end
	end
	local function clear(at: number): number
		local rl = owner[math.round(at * 1000)]
		if rl then
			return Lanes.reservedReach(rl)
		end
		local one = S.CenterLine == "Dashed" or S.CenterLine == "Solid" or S.CenterLine == "None"
		return if S.TwoWay and layout.median <= 1e-3 and not one and math.abs(at - c) < 1e-3 then 1.375 * Lanes.lineWidth("Center")
			else Lanes.widthAt(layout, at) / 2
	end
	local function between(lo: number, hi: number, color: any)
		lo, hi = lo + clear(lo), hi - clear(hi)
		if hi - lo >= 0.5 then
			fill(lo, hi, color)
		end
	end

	-- its lanes
	r.lanes = Lanes.list(layout, 1)
	for _, lane in r.lanes do
		local lo, hi = lane.x - lane.width / 2, lane.x + lane.width / 2
		if lane.kind == "Bus" then
			if S.TransitPaint then
				between(lo, hi, toColor(S.TransitColor))
			end
			piece(lo, hi, "Lane", "Transit / HOV", "Transit lane, " .. wide(lane.width))
		elseif lane.kind == "HOV" then
			if S.HOVPaint then
				between(lo, hi, toColor(S.HOVColor))
			end
			piece(lo, hi, "Lane", "Transit / HOV", "HOV lane, " .. wide(lane.width))
		else
			piece(lo, hi, "Lane", "Markings", "Lane, " .. wide(lane.width))
		end
	end

	-- along each side
	for _, side in { -1, 1 } do
		local sp = layout.spans[side]
		local function band(span: any, name: string, page: string, says: string, color: any?)
			local lo, hi = math.min(side * span[1], side * span[2]), math.max(side * span[1], side * span[2])
			if color then
				fill(lo, hi, color)
			end
			piece(lo, hi, name, page, says .. ", " .. wide(hi - lo), side)
		end
		local travel = if side > 0 or not S.TwoWay then 1 else -1
		if sp.shoulder then
			-- (a barrier in the road stands on its outer part)
			local barrier = if bw and (if side > 0 then S.RightBarrier else S.LeftBarrier) and not Lanes.sidewalkOn(side) then bw else 0
			band({ sp.shoulder[1], math.min(sp.shoulder[2], half - barrier) }, "Emergency Lane", "Emergency", "Emergency lane",
				if S.ShoulderLook == "Custom" then toColor(S.ShoulderColor) else nil)
		end
		if sp.parking then
			band(sp.parking, "Parking", "Parking", S.ParkingStyle .. " parking", if S.ParkingLook == "Custom" then toColor(S.ParkingColor) else nil)
			table.insert(r.stalls, { inner = side * sp.parking[1], outer = side * sp.parking[2], travel = travel })
		end
		if sp.buffer then
			band(sp.buffer, "Bike Buffer", "Bike Lanes", "Bike lane's buffer")
			if S.MarkingStyle ~= "Texture" then
				table.insert(r.hatched, { inner = side * sp.buffer[1], outer = side * sp.buffer[2] })
			end
			local kind = S.BikeBufferSeparator
			separator(side * (sp.buffer[1] + sp.buffer[2]) / 2, kind:find("Posts") ~= nil, kind:find("Curbs") ~= nil)
		end
		if sp.bike then
			local color = if S.BikeLanePaint then toColor(S.BikeLaneColor) else nil
			band(sp.bike, "Bike Lane", "Bike Lanes", if sp.twoWay then "Two-way bike lane" else "Bike lane", color)
			local mid, w = side * (sp.bike[1] + sp.bike[2]) / 2, sp.bike[2] - sp.bike[1]
			-- (a two-way one's riders keep right, as the traffic does)
			for _, way in if S.BikeSymbols then (if sp.twoWay then { -1, 1 } else { 0 }) else {} do
				table.insert(r.bikes, {
					x = mid + way * w / 4, width = if way == 0 then w else w / 2, travel = if way == 0 then travel else way,
					arrow = way ~= 0, color = color or road,
				})
			end
		end
		if Lanes.sidewalkOn(side) then
			local w, color, curb = S.SidewalkWidth, toColor(S.SidewalkColor), toColor(S.CurbColor)
			local function from(width: number, of: any, more: any?)
				fill(math.min(side * half, side * (half + width)), math.max(side * half, side * (half + width)), of, more)
			end
			band({ half, half + w }, "Sidewalk", "Sidewalks", "Sidewalk", color)
			if S.SidewalkStyle == "Detailed" and S.SidewalkJoints >= 1 then
				from(w, shade(color, 0.86), { bars = S.SidewalkJoints })
			end
			local cw = math.clamp(S.CurbWidth, 0, w)
			if cw > 0 then
				from(cw, curb)
			end
			-- (the step down to the road)
			fill(side * half, side * half, shade(if cw > 0 then curb else color, 0.55))
			if side > 0 then
				r.hi = half + w
			else
				r.lo = -half - w
			end
		end
	end

	-- the median
	local m = layout.median
	if m > 0 and S.MedianType ~= "None" then
		piece(c - m, c + m, "Median", "Median", MEDIANS[S.MedianType] .. ", " .. wide(2 * m))
	elseif m > 0 and mbw and S.MedianBarrier then
		piece(c - m, c + m, "Median Barrier", "Barriers", "Median barrier")
	end
	if layout.island and layout.island >= 0.25 then
		local i = layout.island
		local cw = math.clamp(S.CurbWidth, 0, i / 2)
		if cw > 0 then
			fill(c - i, c + i, toColor(S.CurbColor), { sides = true })
			fill(c - i + cw, c + i - cw, toColor(S.MedianColor))
		else
			fill(c - i, c + i, toColor(S.MedianColor), { sides = true })
		end
	end

	-- the lines (two side by side are one piece), each leading to the fields of its width and its color
	local last: any = nil
	for _, l in lines do
		local lo, hi = l[1] - l.width / 2, l[1] + l.width / 2
		local dashed = l[2] == "Dashed"
		r.lineW = math.max(r.lineW, l.width)
		-- (twin: the second of two close by one another)
		local before = r.paint[#r.paint]
		local twin = before.line and math.max(lo - before.hi, before.lo - hi) < 2 * l.width
		fill(lo, hi, if l[3] or l.centerColor then toColor(S.CenterColor) else line, {
			line = true, twin = twin, dash = if dashed then S.DashLength else nil, gap = if dashed then S.GapLength else nil,
		})
		local name, page, says, side = "Lane Line", "Markings", "Lane lines: " .. S.LaneLines, nil
		local fields = { "Lane Line Width", if l[3] then "Center Color" else "Line Color" }
		if l.reserved then
			-- (what it's like says how wide it is, too)
			local transit = l.reserved.kind == "Transit"
			page, fields = "Transit / HOV", { if transit then "Transit Lane Line" else "HOV Separation" }
			says = if transit then "Transit line: " .. S.TransitLine else "HOV line: " .. S.HOVSeparation
		elseif l[4] then
			name, says, side, fields[1] = "Edge Line", "Edge line", l[4], "Edge Line Width"
		elseif l[3] then
			-- (along a median, and a barrier down the middle, they're solid, whichever Center Line is)
			name, fields[1], says = "Center Line", "Center Line Width", "Center line: " .. S.CenterLine
			if m > 0 and S.MedianType ~= "None" then
				says = if layout.doubled > 0 then "Median's line: Double" else "Median's line"
			elseif m > 0 and layout.doubled == 0 then
				says = "Center line"
			end
		end
		says ..= ", " .. wide(l.width, true)
		-- (a bike lane's own lines and a turn lane's go with it)
		if not (l.bike or (l[3] and S.MedianType == "Turn Lane" and m > 0)) then
			if last and last.says == says and last.side == side and math.max(lo - last.hi, last.lo - hi) < 4 * l.width then
				last.lo, last.hi = math.min(last.lo, lo), math.max(last.hi, hi)
			else
				piece(lo, hi, name, page, says, side, true, fields)
				last = r.pieces[#r.pieces]
			end
		end
	end

	-- what stands on it: along transit and HOV lanes' lines, in the median, at the edges
	for _, rl in reserved do
		if rl.line and owner[math.round(rl.line * 1000)] == rl then
			local transit = rl.kind == "Transit"
			local kind = if transit then S.TransitSeparator else S.HOVSeparation
			if kind == "Barrier" then
				stand(rl.line, math.max(S.BarrierWidth, 0.2), "Concrete", false, "HOV Barrier", "Transit / HOV")
			elseif not (transit and (S.TransitLine == "Dashed" or S.TransitLine == "Wide Dashed")) then
				separator(rl.line, kind == "Posts", kind == "Curbs")
			end
		end
	end
	if mbw and m > 0 and S.TwoWay and S.MedianBarrier and S.MedianType ~= "Turn Lane" then
		for _, side in if layout.barrierFace then { -1, 1 } else { 0 } do
			stand(c + side * ((layout.barrierFace or 0) - mbw / 2), mbw, S.MedianBarrierType, true, "Median Barrier", "Barriers")
		end
	end
	for _, side in { -1, 1 } do
		if bw and (if side > 0 then S.RightBarrier else S.LeftBarrier) then
			stand(side * ((if side > 0 then r.hi else -r.lo) - bw / 2), bw, S.BarrierType, false, "Barrier", "Barriers", side)
		end
	end
	return r
end

-- The same as the panel's settings build it: with Drive On: Left the mirror image of a road whose traffic keeps right (see Mirror).
local function measured(): any
	if not Mirror.left(S) then
		return across()
	end
	local r = RoadData.withSettings(Mirror.swapped(S), across)
	r.lo, r.hi = -r.hi, -r.lo
	for _, list in { r.paint, r.pieces } do
		for _, p in list do
			p.lo, p.hi = -p.hi, -p.lo
			p.side = p.side and -p.side
		end
	end
	for _, list in { r.lanes, r.bikes } do
		for _, p in list do
			p.x = -p.x
		end
	end
	for _, list in { r.stalls, r.hatched } do
		for _, st in list do
			st.inner, st.outer = -st.inner, -st.outer
		end
	end
	return r
end
-- (what JunctionStrip and LandStrip draw the road by)
RoadStrip.measured = measured

--------------------------------------------------------------------------------
-- The strip
--------------------------------------------------------------------------------

-- Whether something of the panel's is in sight: what it's in is, and the panel's open.
function RoadStrip.seen(at: any): boolean
	while at and at:IsA("GuiObject") do
		if not at.Visible then
			return false
		end
		at = at.Parent
	end
	return not (at and at:IsA("LayerCollector")) or at.Enabled
end

-- Lays the strip in `parent`, as wide as that: ui has theme (the panel's) and, each if there is one, refreshField, shows and setStatus;
-- open(page, fields) opens a page, by the name its tab has, and shows where those fields of it are, by their labels (nil: just the page).
-- Returns { frame, height, refresh (draws it as the settings now are; it does so by itself after each change, while it's in sight), show(anew) (it's
-- in sight now: draws it, if something has changed since, or anew) }.
function RoadStrip.lay(ui: any, parent: any, open: (page: string, fields: any?) -> ()): any
	local frame = Instance.new("Frame")
	frame.Name = "RoadStrip"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, HIGH + GAP + LINE)
	local road = Instance.new("Frame")
	road.Name = "Road"
	road.ClipsDescendants = true
	road.BorderSizePixel = 1
	road.Size = UDim2.new(1, 0, 0, HIGH)
	ui.theme(road, "BackgroundColor3", C.InputFieldBackground)
	ui.theme(road, "BorderColor3", C.Border)
	road.Parent = frame

	local function label(name: string, bold: boolean?, layer: number): any
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.Font = if bold then Enum.Font.SourceSansBold else Enum.Font.SourceSans
		l.TextSize = 14
		l.ZIndex = layer
		return l
	end
	local says = label("Says", false, 1)
	says.Position = UDim2.fromOffset(0, HIGH + GAP)
	says.Size = UDim2.new(1, 0, 0, LINE)
	says.TextXAlignment = Enum.TextXAlignment.Left
	says.TextTruncate = Enum.TextTruncate.AtEnd
	ui.theme(says, "TextColor3", C.MainText)
	says.Parent = frame
	local model = label("Model", false, 1)
	model.Position, model.Size = UDim2.fromOffset(8, 4), UDim2.new(1, -16, 1, -8)
	model.TextWrapped = true
	ui.theme(model, "TextColor3", C.MainText)
	model.Parent = road

	-- (what's pointed at: lit up)
	local glow = Instance.new("Frame")
	glow.Name = "Glow"
	glow.BorderSizePixel = 0
	glow.BackgroundTransparency = 0.7
	glow.ZIndex = 4
	glow.Visible = false
	local ring = Instance.new("UIStroke")
	ring.Thickness = 2
	ring.Parent = glow
	ui.theme(glow, "BackgroundColor3", C.DialogMainButton)
	ui.theme(ring, "Color", C.DialogMainButton)
	glow.Parent = road

	-- Things of one kind, kept from one drawing to the next: take() gives the next of them, done() hides those not taken.
	local function pool(make: () -> any): any
		local list, n = {}, 0
		return {
			take = function(): any
				n += 1
				if not list[n] then
					list[n] = make()
					list[n].Parent = road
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
	local function plain(layer: number, round: boolean?): any
		return pool(function(): any
			local f = Instance.new("Frame")
			f.Name = "Paint"
			f.BorderSizePixel = 0
			f.ZIndex = layer
			if round then
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(1, 0)
				corner.Parent = f
			end
			return f
		end)
	end
	local flat, discs, over = plain(1), plain(2, true), plain(3)
	local words = pool(function(): any
		return label("Words", true, 3)
	end)

	-- The line under the strip: what's pointed at (link: a click does something), or else the road in words.
	local function tell(text: string?, link: boolean?)
		says.Text = text or (if S.Style == "Generated" then inWords() else "The model has its own lanes and lines.")
		says.TextColor3 = settings().Studio.Theme:GetColor(if link then C.LinkText else C.MainText)
	end
	local pieceOf: { [any]: any } = {}
	local pointed: any = nil
	local function point(b: any)
		pointed = b
		local p = b and pieceOf[b]
		glow.Visible = p ~= nil
		if p then
			glow.Position = UDim2.fromOffset(p.x0 + 2, 2)
			glow.Size = UDim2.fromOffset(math.max(p.x1 - p.x0 - 4, 1), HIGH - 4)
			tell(p.says, Features.on(p.page))
		else
			tell(nil)
		end
	end
	local function pointing(b: any, enter: () -> (), leave: () -> ())
		b.MouseEnter:Connect(enter)
		b.MouseLeave:Connect(function()
			-- (the next one may have been entered before this is left)
			if pointed == b then
				leave()
			end
		end)
	end
	local zones = pool(function(): any
		local b = Instance.new("TextButton")
		b.BackgroundTransparency = 1
		b.AutoButtonColor = false
		b.Text = ""
		b.ZIndex = 5
		pointing(b, function()
			point(b)
		end, function()
			point(nil)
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

	local refresh: () -> ()
	-- the "+" buttons, by side and what each adds
	local adds: { any } = {}
	for _, side in { -1, 1 } do
		for _, of in ADDS do
			local hand = if side < 0 then "Left" else "Right"
			local b = Instance.new("TextButton")
			b.Name = "Add " .. hand .. " " .. of.name
			b.AutoButtonColor = false
			b.BorderSizePixel = 1
			b.Font = Enum.Font.SourceSansSemibold
			ui.theme(b, "BorderColor3", C.Border)
			b.Parent = road
			local add = { button = b, side = side, of = of, key = hand .. of.key }
			-- (in the color of what it adds)
			function add.paint()
				local color = toColor(S[
					if of.key == "Parking" then (if S.ParkingLook == "Custom" then "ParkingColor" else "RoadColor") else of.key .. "Color"
				])
				local light = 0.3 * color.R + 0.59 * color.G + 0.11 * color.B > 0.55
				local th = settings().Studio.Theme
				b.BackgroundColor3 = if pointed == b then th:GetColor(C.DialogMainButton) else color
				b.TextColor3 = if pointed == b then th:GetColor(C.DialogMainButtonText) elseif light then Color3.fromRGB(40, 40, 40) else WHITE
			end
			pointing(b, function()
				point(nil)
				pointed = b
				add.paint()
				tell(string.format("Add %s on the %s", of.says, hand:lower()), true)
			end, function()
				point(nil)
				add.paint()
			end)
			b.MouseButton1Click:Connect(function()
				Config.recover()
				S[add.key] = true
				Config.save()
				if ui.refreshField and ui.refreshField[add.key] then
					ui.refreshField[add.key]()
				end
				point(nil)
				refresh()
				if ui.setStatus then
					local takes = if of.key == "Parking" then Lanes.stallLayout().depth elseif of.key == "BikeLane" then S.BikeLaneWidth else nil
					ui.setStatus(string.format("%s %s is on.%s", hand, of.name, if takes then string.format(
						" It takes %g studs of the road's Width (%g): make that wider by as much to keep the lanes as wide as they were.",
						math.round(takes * 100) / 100, S.Width) else ""))
				end
				open(of.page)
			end)
			table.insert(adds, add)
		end
	end

	local function bar(from: any, x0: number, y0: number, x1: number, y1: number, color: any): any
		local f = from.take()
		f.Position, f.Size = UDim2.fromOffset(x0, y0), UDim2.fromOffset(x1 - x0, y1 - y0)
		f.BackgroundColor3, f.Rotation = color, 0
		return f
	end
	-- (a stroke from a to b, a bar turned: Studio doesn't cut what's turned off at the strip's edges, so it has to end within them)
	local function stroke(ax: number, ay: number, bx: number, by: number, thick: number, color: any)
		local dx, dy = bx - ax, by - ay
		local x, y, half = (ax + bx) / 2, (ay + by) / 2, math.sqrt(dx * dx + dy * dy) / 2
		bar(over, x - half, y - thick / 2, x + half, y + thick / 2, color).Rotation = math.deg(math.atan2(dy, dx))
	end
	local function write(x: number, top: number, w: number, h: number, text: string, size: number, color: any, turned: boolean?)
		local l = words.take()
		l.Position, l.Size = UDim2.fromOffset(x - w / 2, top), UDim2.fromOffset(w, h)
		l.Text, l.TextSize, l.TextColor3 = text, size, color
		l.Rotation = if turned then 180 else 0
	end
	-- (how wide a word is, for each pixel of its size)
	local widths: { [string]: number } = {}
	local function widthOf(word: string): number
		widths[word] = widths[word]
			or game:GetService("TextService"):GetTextSize(word, 50, Enum.Font.SourceSansBold, Vector2.new(2000, 100)).X / 50
		return widths[word]
	end

	-- Along the strip, every `step` pixels, the same above its middle as below: at(y).
	local function every(step: number, at: (y: number) -> ())
		local n = math.floor((HIGH / 2 - 1) / step)
		for k = -n, n do
			at(HIGH / 2 + k * step)
		end
	end
	-- What's painted: zero: where across the strip the road's middle lies; px, long: pixels to a stud across the road and along it; first, last:
	-- where across the strip all of it begins and ends.
	local lineA, lineB = 0, 0
	local function paint(p: any, zero: number, px: number, long: number, first: number, last: number)
		local a, b, mid = math.round(zero + p.lo * px), math.round(zero + p.hi * px), zero + (p.lo + p.hi) / 2 * px
		local to = if p.top then over else flat
		if p.line or b - a < 1 then
			-- (lines equally wide wherever they lie)
			local w = math.max(math.round((p.hi - p.lo) * px), 1)
			a = math.round(mid - w / 2)
			-- (a pixel between two that lie close by one another, so they're seen to be two)
			if p.twin then
				a = if mid * 2 > lineA + lineB then math.max(a, lineB + 1) else math.min(a, lineA - 1 - w)
			end
			b = a + w
			if p.line then
				lineA, lineB = a, b
			end
		elseif p.stands and b - a < 4 then
			-- (wide enough to be seen for what it is, and not past the road's edge)
			a = math.max(math.min(math.round(mid) - 2, last - 4), first)
			b = a + 4
		end
		if p.dash then
			local k = math.max(long, 5 / (p.dash + p.gap))
			local d, step = math.max(p.dash * k, 2), (p.dash + p.gap) * k
			-- (a gap in the middle, the same above it as below)
			local y = (HIGH + step - d) / 2
			y -= math.floor((y + d) / step) * step
			while y < HIGH do
				local top, bottom = math.max(math.round(y), 0), math.min(math.round(y + d), HIGH)
				if bottom > top then
					bar(to, a, top, b, bottom, p.color)
				end
				y += step
			end
		elseif p.dots then
			local size = math.clamp(b - a, 3, 5)
			local x = math.round((a + b - size) / 2)
			every(math.max(p.dots * long, size + 3), function(y: number)
				y = math.round(y - size / 2)
				bar(to, x, y, x + size, y + size, p.color)
			end)
		elseif p.bars then
			every(math.max(p.bars * long, 5), function(y: number)
				bar(to, a, math.floor(y), b, math.floor(y) + 1, p.color)
			end)
		else
			bar(to, a, 0, b, HIGH, p.color)
			if p.sides and b - a >= 4 then
				local dark = shade(p.color, 0.6)
				bar(to, a, 0, a + 1, HIGH, dark)
				bar(to, b - 1, 0, b, HIGH, dark)
			end
		end
	end
	-- A bike lane's buffer (inner, outer: in pixels), hatched as it's built: lines at a slant, out and ahead.
	local function hatches(inner: number, outer: number, px: number, long: number)
		local width = math.abs(outer - inner)
		local reach = math.max((width - S.LineWidth * px) / 2, 1)
		local way = if outer > inner then reach else -reach
		local x, thick, color = (inner + outer) / 2, math.clamp(S.LineWidth * px * 0.8, 1, math.max(reach, 1)), toColor(S.MarkingColor)
		every(math.max(math.max(4, 3 * width / px) * long, 2 * reach + 3), function(y: number)
			if y - reach >= thick and y + reach <= HIGH - thick then
				stroke(x - way, y + reach, x + way, y - reach, thick, color)
			end
		end)
	end
	-- A parking lane's stalls: st.inner, st.outer in pixels here; the lines at their own angle, as far apart as they are along the road.
	local function stalls(st: any, px: number, long: number)
		local style, lay = S.ParkingMarkings, Lanes.stallLayout()
		if style == "None" then
			return
		end
		local color, thick = toColor(S.ParkingLineColor), math.max(S.LineWidth * px, 1)
		local dx, dy = (st.outer - st.inner) * 0.97, -lay.lean * px * st.travel
		local whole = math.sqrt(dx * dx + dy * dy)
		local step = math.max(lay.pitch * long, 9)
		thick = math.min(thick, step / 3)
		-- (what's of a line within the strip, its corners too)
		local margin = 1 + thick / 2 * math.abs(dx) / math.max(whole, 1)
		local function line(y: number, part: number)
			local from, to = 0, part
			if math.abs(dy) > 0.01 then
				local t0, t1 = (margin - y) / dy, (HIGH - margin - y) / dy
				from, to = math.max(from, math.min(t0, t1)), math.min(to, math.max(t0, t1))
			elseif y < margin or y > HIGH - margin then
				return
			end
			if to - from > 0.02 then
				stroke(st.inner + dx * from, y + dy * from, st.inner + dx * to, y + dy * to, thick, color)
			end
		end
		local n = math.ceil((HIGH + math.abs(dy)) / step / 2)
		for k = -n, n - 1 do
			local y = HIGH / 2 - dy / 2 + (k + 0.5) * step
			if style == "T-Marks" then
				line(y, math.min(3 * px / math.max(whole, 1), 0.4))
			elseif style == "Hairpin" then
				local apart = math.max(0.6 * long, thick / 2 + 1)
				line(y - apart, 1)
				line(y + apart, 1)
				if y + dy > apart + 1 and y + dy < HIGH - apart - 1 then
					bar(over, st.inner + dx - thick / 2, y + dy - apart, st.inner + dx + thick / 2, y + dy + apart, color)
				end
			else
				line(y, 1)
			end
		end
		if style == "Boxes" then
			bar(over, st.inner + dx - thick / 2, 0, st.inner + dx + thick / 2, HIGH, color)
		end
	end
	-- A bicycle on a bike lane w pixels wide about x, upright for who rides there (travel: 1 up the strip, -1 down); arrow: one ahead of it.
	local function bicycle(x: number, w: number, travel: number, arrow: boolean, ground: any)
		-- (as big as it's painted, bigger on a lane that's narrow here, and none where it would be a blot)
		local unit = math.clamp(0.28 * w, math.min(0.218 * w, HIGH / 5), math.max(0.218 * w, 5.4))
		unit = math.min(unit, HIGH / 5)
		if unit < 4 then
			return
		end
		local color = toColor(S.MarkingColor)
		-- (its wheels on whole pixels: each is a disc on a disc, and no ring if those are rounded apart)
		local d, thick = math.max(math.round(1.24 * unit), 5), math.max(math.round(0.2 * unit), 1)
		local left, right = math.round(x - unit - d / 2), math.round(x + unit - d / 2)
		local top = math.round(HIGH / 2 + travel * (if arrow then 1.2 else 0.25) * unit - d / 2)
		for _, at in { left, right } do
			bar(discs, at, top, at + d, top + d, color)
			bar(discs, at + thick, top + thick, at + d - thick, top + d - thick, ground)
		end
		local y = top + d / 2
		x = (left + right + d) / 2
		for _, list in { BICYCLE, if arrow then Lanes.BIKE_ARROW else {} } do
			for _, l in list do
				stroke(x + travel * l[1] * unit, y - travel * l[2] * unit, x + travel * l[3] * unit, y - travel * l[4] * unit,
					math.max(0.2 * unit, 1), color)
			end
		end
	end
	-- A lane's arrow, w pixels wide about x, and a transit or HOV lane's words (and its diamond), read by the traffic coming to them.
	local function laneMarks(lane: any, x: number, w: number)
		local color, dir = toColor(S.MarkingColor), lane.dir
		local rows: { string } = {}
		if lane.kind == "HOV" and S.HOVSymbols then
			table.insert(rows, "\u{25CA}")
		end
		local text = if lane.kind == "Bus" then S.TransitText elseif lane.kind == "HOV" then S.HOVText else "None"
		for word in string.gmatch(if text == "None" then "" else text, "%S+") do
			table.insert(rows, word)
		end
		local size = math.min(15, (HIGH - 6) / math.max(#rows, 1))
		for _, word in rows do
			size = math.min(size, (w - 3) / widthOf(word))
		end
		size = math.floor(size)
		if #rows > 0 and size >= 8 then
			-- (with three or more, no room for the arrow: they show the way themselves)
			local mid = HIGH / 2 - (if #rows < 3 then dir * HIGH * 0.21 else 0)
			for k, word in rows do
				local y = mid + dir * ((#rows + 1) / 2 - k) * size * 0.88
				write(x, y - size / 2, w, size, word, if word == "\u{25CA}" then size + 4 else size, color, dir < 0)
			end
			if #rows >= 3 then
				return
			end
		elseif #rows > 0 then
			rows = {}
		end
		if w < LEAST then
			return
		end
		local head = math.clamp(math.round(w * 0.3), 5, 12)
		local size2 = math.round(head * EM / TRIANGLE)
		local em = size2 / EM
		local tall, half = TALL * em, math.min(head * 1.15, HIGH * (if #rows > 0 then 0.17 else 0.24))
		local y = HIGH / 2 + (if #rows > 0 then dir * HIGH * 0.27 else 0)
		-- (its shaft, reaching into its head)
		local thick = math.max(math.round(head * 0.3), 1)
		local x0 = math.round(x - thick / 2)
		local tip, tail = y - dir * half, y + dir * half
		local neck = tip + dir * tall * 0.6
		bar(flat, x0, math.round(math.min(neck, tail)), x0 + thick, math.round(math.max(neck, tail)), color)
		write(x0 + thick / 2, if dir > 0 then tip - UP * em else tip - (DOWN + TALL) * em, head + 6, size2,
			if dir > 0 then "\u{25B2}" else "\u{25BC}", size2, color)
	end

	-- What can be pointed at: each pixel across the strip is the uppermost piece's there, each run of them a button (never one over another: the
	-- mouse would be in both).
	local function pieces(r: any, w: number, px: number, X: (v: number) -> number)
		local owner: { [number]: any } = {}
		for _, p in r.pieces do
			local a, b = X(p.lo), X(p.hi)
			if p.thin then
				local least = math.floor(math.clamp(r.laneW * px / 3, math.max(b - a, 1), math.max(b - a, THIN)))
				-- (none of it past the road's edges, where a barrier or an edge line lies)
				a = math.max(math.min(math.round((a + b - least) / 2), X(r.hi) - least), X(r.lo))
				b = a + least
			end
			p.x0, p.x1 = math.max(a, 0), math.min(b, w)
			for x = p.x0, p.x1 - 1 do
				owner[x] = p
			end
		end
		local lanes, from = 0, 0
		for x = 1, w do
			local p = owner[from]
			if owner[x] ~= p or x == w then
				if p then
					if p.name == "Lane" then
						lanes += 1
						p.name = "Lane " .. lanes
					end
					local b = zones.take()
					b.Name = (if p.side then (if p.side < 0 then "Left " else "Right ") else "") .. p.name
					b.Position, b.Size = UDim2.fromOffset(from, 0), UDim2.fromOffset(x - from, HIGH)
					pieceOf[b] = p
				end
				from = x
			end
		end
	end

	-- (stale: something has changed since it was drawn; drawn: how wide it was then)
	local stale, drawn = false, 0
	local function wideNow(): number
		return math.max(math.floor(road.AbsoluteSize.X), 40)
	end
	function refresh()
		local w = wideNow()
		local built = S.Style == "Generated"
		stale, drawn = false, w
		table.clear(pieceOf)
		-- the "+" buttons, one under another at each edge, and the room they take
		local roomy = w >= ROOMY
		local each, count = if roomy then NAMED else ADD, { [-1] = 0, [1] = 0 }
		for _, add in adds do
			add.button.Visible = built and not S[add.key] and Features.on(add.of.page)
			if add.button.Visible then
				count[add.side] += 1
				add.at = count[add.side]
			end
		end
		for _, add in adds do
			if add.button.Visible then
				local n = count[add.side]
				local top = math.floor((HIGH - n * (ADD + 3) + 3) / 2) + (add.at - 1) * (ADD + 3)
				add.button.Position = UDim2.fromOffset(if add.side < 0 then 4 else w - 4 - each, top)
				add.button.Size = UDim2.fromOffset(each, ADD)
				add.button.Text = if roomy then "+ " .. add.of.name else "+"
				add.button.TextSize = if roomy then 13 else 16
			end
		end
		model.Visible = not built
		if built then
			local r = measured()
			local left, right = if count[-1] > 0 then each + 9 else 0, if count[1] > 0 then each + 9 else 0
			local room = w - left - right
			local px = math.min(room / (r.hi - r.lo), MOST)
			local zero = left + (room - (r.hi - r.lo) * px) / 2 - r.lo * px
			local long = math.min(px, HIGH / math.max(SHOWN, 2 * (S.DashLength + S.GapLength)))
			local function X(v: number): number
				return math.round(zero + v * px)
			end
			-- (first: what stands in a buffer stands on it)
			for _, h in r.hatched do
				hatches(zero + h.inner * px, zero + h.outer * px, px, long)
			end
			for _, p in r.paint do
				paint(p, zero, px, long, X(r.lo), X(r.hi))
			end
			for _, st in r.stalls do
				stalls({ inner = zero + st.inner * px, outer = zero + st.outer * px, travel = st.travel }, px, long)
			end
			for _, b in r.bikes do
				bicycle(zero + b.x * px, b.width * px, b.travel, b.arrow, b.color)
			end
			for _, lane in r.lanes do
				laneMarks(lane, zero + lane.x * px, math.max(lane.width - r.lineW, 0) * px)
			end
			pieces(r, w, px, X)
		else
			model.Text = modelSays()
			local b = zones.take()
			b.Name, b.Position, b.Size = "Model", UDim2.fromOffset(0, 0), UDim2.fromOffset(w, HIGH)
			pieceOf[b] = { name = "Model", page = "Road", says = "Road Style: Model Template", x0 = 0, x1 = w }
		end
		for _, kind in { flat, discs, over, words, zones } do
			kind.done()
		end
		-- (still pointed at, if it's still there: what it is now)
		if not (pointed and pointed.Visible) then
			point(nil)
		elseif pieceOf[pointed] then
			point(pointed)
		end
		for _, add in adds do
			add.paint()
		end
	end

	-- After each change (one drawing for all of those made at once; while a build has other settings in force, it can't come in between). While nobody sees it
	-- (another page or place is open, or the panel's closed), not before it's in sight again: see show, below.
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
	for _, key in if ui.refreshField then COLORS else {} do
		local before = ui.refreshField[key]
		ui.refreshField[key] = function()
			if before then
				before()
			end
			later()
		end
	end
	road:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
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

return RoadStrip
