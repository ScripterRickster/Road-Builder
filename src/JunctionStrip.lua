--[[
	JunctionStrip: What the panel's settings make where roads meet, seen from above, for the top of Junctions' list (see Places): the road as it's set (as
	RoadStrip measures it) crossing one like it: its corners as round as set, its crosswalks, stop lines and sidewalks, and on the way in from the left the
	turn lanes and the slip lane, if they're on (each way in has its own: those are what Turn Lanes would give it now). Beside it, where there's room, a
	roundabout as set. Drawn in the road's own colors and proportions; a piece leads to its page and fields at a click (see StripSheet). What's round is drawn
	round, whatever Corner Segments and Ring Sides say; a corner too round for the picture is drawn less so, the words have it as it is.
]]

local Config = require(script.Parent.Config)
local Features = require(script.Parent.Features)
local Mirror = require(script.Parent.Mirror)
local RingPaving = require(script.Parent.RingPaving)
local RoadStrip = require(script.Parent.RoadStrip)
local Street = require(script.Parent.Street)
local StripSheet = require(script.Parent.StripSheet)
-- (what Ring has of a ring's size)
require(script.Parent.Roundabouts)

local S = Config.S
local Ring = RingPaving.Ring
local toColor = Config.toColor

local JunctionStrip: any = {}

-- how high the picture is; how wide it has to be for a roundabout to be in it too, and how much of it that has, with the room between the two
local HIGH = 60
local ROOMY, ROUND, BETWEEN = 340, 158, 10
-- how much of the picture's height a road takes at the least, its corners then drawn less round; a slip lane's curb, by how much of it shows
local LEAST, BEND = 0.2, 1.9
local COLORS = {
	"RoadColor", "CenterColor", "MarkingColor", "SidewalkColor", "CurbColor", "MedianColor", "BarrierColor", "RailColor", "ShoulderColor",
	"BikeLaneColor", "ParkingColor", "TransitColor", "HOVColor", "RaisedColor", "IslandColor", "ApronColor",
}
local PAGE, RINGS = "Intersections", "Roundabouts"

local function shade(color: any, by: number): any
	return Color3.new(math.min(color.R * by, 1), math.min(color.G * by, 1), math.min(color.B * by, 1))
end
local function studs(n: number): string
	n = math.round(n * 10) / 10
	return string.format("%g stud%s", n, if n == 1 then "" else "s")
end

-- What runs along road r on one way in to where roads meet, and across it there. o: { x, y (the middle), px (pixels to a stud), up (along the road that goes
-- up the picture; else the one across it), way (1: below or right of the middle, -1: over or left of it), edge (how far out its edge lines begin), line (its
-- others), to (how far out it goes), bay (added turn lanes: see draw) }.
local function along(sheet: any, r: any, o: any): any
	local half, px = S.Width / 2, o.px
	local A: any = {}
	-- (a box from lo to hi across the road, from u to v out along it, in pixels)
	function A.put(lo: number, hi: number, u: number, v: number, color: any)
		local from = if o.up then o.y else o.x
		local a, b = math.min(from + o.way * u, from + o.way * v), math.max(from + o.way * u, from + o.way * v)
		if b - a < 0.5 then
			return
		elseif o.up then
			sheet.box(o.x + lo, a, o.x + hi, b, color)
		else
			sheet.box(a, o.y + lo, b, o.y + hi, color)
		end
	end
	-- (from where to where across the road traffic comes in here; nil: a one-way road leads away)
	function A.coming(): (number?, number?)
		local lo, hi = math.huge, -math.huge
		for _, lane in r.lanes do
			if lane.dir == (if o.up then o.way else -o.way) then
				lo, hi = math.min(lo, lane.x - lane.width / 2), math.max(hi, lane.x + lane.width / 2)
			end
		end
		if lo > hi then
			return nil, nil
		end
		return lo, hi
	end
	function A.paint()
		local left, right = math.huge, -math.huge
		for _, lane in r.lanes do
			left, right = math.min(left, lane.x - lane.width / 2), math.max(right, lane.x + lane.width / 2)
		end
		local lineA, lineB = 0, 0
		-- (an open median: no road there)
		local first, second = r.paint[1], r.paint[2]
		if first.hi - first.lo < S.Width - 1e-3 and second and not second.line then
			A.put(math.round(math.min(first.hi, second.hi) * px), math.round(math.max(first.lo, second.lo) * px), o.edge, o.to, sheet.back)
		end
		for k, p in r.paint do
			local wide, mid = p.hi - p.lo, (p.lo + p.hi) / 2
			-- (not its surface, its sidewalks, nor what stands here and there along it)
			if (k == 1 and wide > 0) or p.dots or p.bars or p.lo > half - 1e-3 or p.hi < 1e-3 - half then
				continue
			end
			local edge = p.line and (mid < left + 1e-3 or mid > right - 1e-3)
			local from = if edge or not p.line then o.edge else o.line
			local function lay(shift: number, u: number, v: number)
				local a, b = math.round((p.lo + shift) * px), math.round((p.hi + shift) * px)
				if p.line or p.stands or b - a < 1 then
					local w = math.max(math.round(wide * px), if p.stands then 2 else 1)
					a = math.round((mid + shift) * px - w / 2)
					-- (a pixel between two that lie close by one another)
					if p.twin then
						a = if (mid + shift) * px * 2 > lineA + lineB then math.max(a, lineB + 1) else math.min(a, lineA - 1 - w)
					end
					b = a + w
				end
				if p.line then
					lineA, lineB = a, b
				end
				if p.dash then
					local d = math.max(p.dash * px, 2)
					local step = math.max((p.dash + p.gap) * px, d + 2)
					local at = u + math.min(step - d, 4) / 2
					while at < v do
						A.put(a, b, math.round(at), math.min(math.round(at + d), v), p.color)
						at += step
					end
				else
					A.put(a, b, u, v, p.color)
				end
			end
			local moved = if o.bay then o.bay.shift(mid) else 0
			if moved == 0 then
				lay(0, from, o.to)
			else
				lay(moved, from, o.bay.full)
				lay(0, o.bay.from, o.to)
				-- (moving over in between)
				if p.line and o.bay.from > o.bay.full then
					local x0, x1 = o.x + o.way * o.bay.from, o.x + o.way * o.bay.full
					sheet.bar(x0, o.y + mid * px, x1, o.y + (mid + moved) * px, math.max(wide * px, 1), p.color)
				end
			end
		end
	end
	-- (its crosswalk, from u to v out, and the pavement it's on, if that's raised)
	function A.walk(u: number, v: number, from: number, to: number)
		local color = toColor(S.MarkingColor)
		local depth, flat = v - u, S.CrosswalkWidth * px
		if S.RaisedCrosswalks and depth > flat + 1 then
			local top = if S.RaisedLook == "Custom" then toColor(S.RaisedColor) else shade(toColor(S.RoadColor), 1.5)
			A.put(from, to, u, v, shade(top, 0.75))
			u, v = math.round(u + (depth - flat) / 2), math.round(v - (depth - flat) / 2)
			A.put(from, to, u, v, top)
		end
		if S.CrosswalkStyle == "Lines" then
			local thick = math.max(math.round(1.5 * S.LineWidth * px), 1)
			A.put(from, to, u, u + thick, color)
			A.put(from, to, v - thick, v, color)
			return
		end
		-- (as many stripes as are built, the outermost at the road's edges: see BuildJoined's stripes)
		local w, gap, all = S.StripeWidth, S.StripeGap, (to - from) / px
		local n = math.max(math.floor((all + gap) / (w + gap)), 1)
		if n == 1 or math.abs((all - (n + 1) * w) / n - gap) < math.abs((all - n * w) / (n - 1) - gap) then
			n += if all > (n + 1) * w then 1 else 0
		end
		local thick = math.max(math.round(w * px), 1)
		n = math.min(n, math.floor((to - from + 1) / (thick + 1)))
		for k = 0, n - 1 do
			local a = math.round(from + (if n > 1 then k * (to - from - thick) / (n - 1) else (to - from - thick) / 2))
			A.put(a, a + thick, u, v, color)
		end
	end
	return A
end

-- An arrow on a lane about (x, y), long and high so many pixels, for traffic that drives right (way 1) or left (-1); turn: to its left (-1) or right (1).
local function arrow(sheet: any, x: number, y: number, long: number, high: number, way: number, turn: number, color: any)
	local thick = if high >= 9 then 2 else 1
	local head = math.clamp(math.floor((high - thick) / 2) + 1, 2, if turn == 0 then 5 else math.max(math.floor(high * 0.4), 2))
	x, y = math.round(x), math.round(y)
	local function bar(x0: number, y0: number, x1: number, y1: number)
		sheet.box(math.min(x0, x1), math.min(y0, y1), math.max(x0, x1), math.max(y0, y1), color)
	end
	local top, tail = y - math.floor(thick / 2), x - way * math.round(long / 2)
	if turn == 0 then
		local tip = x + way * math.round(long / 2)
		bar(tail, top, tip - way * head, top + thick)
		for k = 1, head do
			bar(tip - way * (k - 1), top - k + 1, tip - way * k, top + thick + k - 1)
		end
		return
	end
	-- (round the bend, its head towards where it goes)
	local down = way * turn
	local from, tip = y - down * math.round(high * 0.28), y + down * math.round(high / 2)
	top = from - math.floor(thick / 2)
	local x0 = x + way * math.round(long / 2 - head)
	bar(tail, top, x0 + math.ceil(thick / 2), top + thick)
	x0 -= math.floor(thick / 2)
	bar(x0, from, x0 + thick, tip - down * head)
	for k = 1, head do
		bar(x0 - k + 1, tip - down * (k - 1), x0 + thick + k - 1, tip - down * k)
	end
end

-- A roundabout as set, between x0 and x1. Returns what's said of it.
local function roundabout(sheet: any, r: any, x0: number, x1: number): string
	local set = Ring.settings(Config.S)
	local width, sides = Ring.width(set), Ring.sides(set)
	local middle = math.max(Ring.radius(set) - width / 2, width / 2 + 3)
	local radius, inner = middle + width / 2, middle * math.cos(math.pi / sides) - width / 2
	local half, walk = S.Width / 2, if S.LeftSidewalk or S.RightSidewalk then S.SidewalkWidth else 0
	local px = (HIGH / 2) / (radius + walk + 5)
	local x, y = math.round((x0 + x1) / 2), HIGH / 2
	local out, a, far = math.round(radius * px), math.max(math.round(half * px), 2), x1 - x
	local road, paint, side, curb = toColor(S.RoadColor), toColor(S.MarkingColor), toColor(S.SidewalkColor), toColor(S.CurbColor)
	sheet.box(x0 - BETWEEN, 0, x1, HIGH, sheet.back)
	-- the roads coming in and the ring, sidewalks and all: the widest first
	local ringWalk = if S.RightSidewalk then walk else 0
	local levels: { any } = { { 0, road } }
	if walk > 0 then
		local w = math.max(math.round(walk * px), 2)
		local cw = math.clamp(math.round(S.CurbWidth * px), 0, w - 1)
		levels = { { w, side }, { 1, shade(if cw > 0 then curb else side, 0.55) }, { 0, road } }
		if cw > 1 then
			table.insert(levels, 2, { cw, curb })
		end
	end
	for _, one in levels do
		local lo, hi = if r.lo < -half then one[1] else 0, if r.hi > half then one[1] else 0
		if one[1] == 0 or lo + hi > 0 then
			sheet.box(x0, y - a - lo, x1, y + a + hi, one[2])
			sheet.box(x - a - lo, 0, x + a + hi, HIGH, one[2])
		end
		if one[1] == 0 or ringWalk > 0 then
			sheet.disc(x, y, out + one[1], one[2])
		end
	end
	-- (the corners where a road comes in, round as far as there's room)
	local bend = math.min(if walk > 0 then walk + 2 else S.CornerRadius, 20) * px
	local across, sum = a + bend, out + bend
	if across < sum and bend >= 1 then
		local off = math.sqrt(sum * sum - across * across)
		local u, v = off * out / sum, across * out / sum
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, turned in { false, true } do
					local on = if turned then (if sx > 0 then r.hi > half else r.lo < -half) else (if sy > 0 then r.hi > half else r.lo < -half)
					local function X(p: number, q: number): (number, number)
						return x + sx * (if turned then q else p), y + sy * (if turned then p else q)
					end
					local ax, ay = X(u, a)
					local bx, by = X(off, v)
					sheet.box(math.min(ax, bx), math.min(ay, by), math.max(ax, bx), math.max(ay, by), road)
					local cx, cy = X(off, across)
					if not (on and ringWalk > 0) then
						sheet.disc(cx, cy, bend, sheet.back)
						continue
					end
					-- (from the arm round to the ring, a third of the way at a time)
					local wide = math.min(math.max(walk * px, 2), bend)
					local at, turn = -math.pi / 2, -math.pi / 2 + math.atan2(across, off)
					for k = 1, 3 do
						local m, n = at + turn * (k - 1.15) / 3, at + turn * (k + 0.15) / 3
						local mx, my = X(off + (bend - wide / 2) * math.cos(m), across + (bend - wide / 2) * math.sin(m))
						local nx, ny = X(off + (bend - wide / 2) * math.cos(n), across + (bend - wide / 2) * math.sin(n))
						sheet.bar(mx, my, nx, ny, wide, side)
					end
				end
			end
		end
	end
	-- its lines: round its edge but where roads come in, and round the island
	local line = math.max(math.round(0.5 * px), 1)
	local near = math.max(math.round(math.max(inner, 0) * px), 0)
	if S.EdgeLines then
		sheet.disc(x, y, out - 1, paint)
		sheet.disc(x, y, out - 1 - line, road)
		sheet.box(x - out, y - a, x + out, y + a, road)
		sheet.box(x - a, y - out, x + a, y + out, road)
		if near > 3 then
			sheet.disc(x, y, near + 1 + line, if S.OneWayLeftEdge == "Center Color" then toColor(S.CenterColor) else paint)
			sheet.disc(x, y, near + 1, road)
		end
	end
	-- (between its lanes)
	local lanes = set.LanesPerDirection
	for k = 1, lanes - 1 do
		local at = near + (out - near) * k / lanes
		local n = math.max(math.floor(2 * math.pi * at / 9), 6)
		for i = 0, n - 1 do
			local b, c = 2 * math.pi * (i + 0.25) / n, 2 * math.pi * (i + 0.7) / n
			sheet.bar(x + at * math.cos(b), y + at * math.sin(b), x + at * math.cos(c), y + at * math.sin(c), 1, paint)
		end
	end
	-- the island, its apron round it
	local function zone(size: number): { any }
		return {
			{ x - size, y - 0.38 * size, x + size, y + 0.38 * size }, { x - 0.71 * size, y - 0.71 * size, x + 0.71 * size, y + 0.71 * size },
			{ x - 0.38 * size, y - size, x + 0.38 * size, y + size },
		}
	end
	sheet.piece({
		name = "Way In", page = RINGS, fields = { "Yield Lines", "Crosswalk Setback" }, says = "A road coming in: it gives way at the ring",
		x0 = x0, y0 = y - a, x1 = x1, y1 = y + a,
	})
	local function disc(name: string, size: number, fields: any, says: string)
		sheet.piece({
			name = name, page = RINGS, fields = fields, says = says, round = true, x0 = x - size, y0 = y - size, x1 = x + size, y1 = y + size,
		}, zone(size))
	end
	disc("Ring", out, { "Outer Radius (0 = auto)", "Ring Width (0 = auto)" },
		string.format("Roundabout, %s across, its ring road %s wide", studs(2 * radius), studs(width)))
	if S.IslandStyle ~= "Flat" and near >= 2 then
		local apron = math.clamp(S.ApronWidth, 0, math.max(inner - 1, 0))
		local island = math.max(math.round((inner - apron) * px), 1)
		if apron > 0.05 then
			sheet.disc(x, y, near, toColor(S.ApronColor))
			disc("Apron", near, { "Apron Width (0 = none)", "Apron Color" }, string.format("Apron, %s wide", studs(apron)))
		end
		local rim = math.clamp(S.IslandCurbWidth, 0, inner - apron)
		sheet.disc(x, y, island, shade(if rim > 0.05 then curb else toColor(S.IslandColor), 0.6))
		if rim > 0.05 then
			sheet.disc(x, y, island - 1, curb)
		end
		sheet.disc(x, y, island - 1 - (if rim > 0.05 then math.max(math.round(rim * px), 1) else 0), toColor(S.IslandColor))
		disc("Island", island, { "Island", "Island Color" }, string.format("Island, %s across", studs(2 * (inner - apron))))
	else
		sheet.piece({
			name = "No Island", page = RINGS, fields = { "Island" }, says = "No island: Island is Flat", round = true,
			x0 = x - 8, y0 = y - 8, x1 = x + 8, y1 = y + 8,
		})
	end
	-- the way it goes round
	local round = if Mirror.left(S) then -1 else 1
	local lane = (out - near) / lanes
	if near > 4 and lane >= 5 then
		for _, over in { -1, 1 } do
			arrow(sheet, x, y + over * (near + (out - near) / 2), 8, math.min(lane - 2, 7), over * round, 0, paint)
		end
	end
	-- what's painted where roads come in
	local marks = Ring.entryMarks(S, S, r.laneW, true, false)
	local walks = S.Crosswalks == "Always" or (S.Crosswalks == "Where Sidewalks" and walk > 0)
	for _, way in { -1, 1 } do
		local from, to = math.round(out + marks.walk[1] * px), math.round(out + marks.walk[2] * px)
		local room = walks and to <= far - 2
		local A = along(sheet, r, {
			x = x, y = y, px = px, up = false, way = way, edge = out + 2, line = (if room then to else out + 3) + 2, to = far,
		})
		A.paint()
		if room then
			A.put(-a, a, from - 1, to + 1, road)
			A.walk(from, to, -a, a)
			sheet.piece({
				name = "Ring Crosswalk", page = RINGS, fields = { "Crosswalk Setback" },
				says = string.format("Crosswalk, %s back from the ring", studs(S.CrosswalkSetback)),
				x0 = x + math.min(way * from, way * to), y0 = y - a, x1 = x + math.max(way * from, way * to), y1 = y + a,
			})
		end
		local lo, hi = A.coming()
		if lo and hi and marks.stop then
			local teeth = S.YieldLines == "Shark Teeth"
			local v, last = math.round(lo * px) + 1, math.round(hi * px) - 1
			while v + (if teeth then 3 else 2) <= last do
				-- (a tooth points at who's coming)
				if teeth then
					A.put(v, v + 3, out, out + 1, paint)
					A.put(v + 1, v + 2, out + 1, out + 3, paint)
				else
					A.put(v, v + 2, out, out + 1, paint)
				end
				v += if teeth then 4 else 3
			end
		end
	end
	return string.format("roundabout %s across", studs(2 * radius))
end

local function draw(sheet: any, w: number): { string }
	local generated = S.Style == "Generated"
	local r = RoadStrip.measured()
	if not generated then
		-- (a model's road: how round its corners are is all that's set here)
		r.paint, r.lo, r.hi, r.lanes = { r.paint[1] }, -S.Width / 2, S.Width / 2, {}
	end
	local joins = S.AutoIntersections and not (generated and S.MarkingStyle == "Texture")
	local half = S.Width / 2
	local road, paint, side, curb = toColor(S.RoadColor), toColor(S.MarkingColor), toColor(S.SidewalkColor), toColor(S.CurbColor)
	local onRight, onLeft = r.hi > half, r.lo < -half
	local walk = if onRight or onLeft then S.SidewalkWidth else 0
	local walks = joins and generated and (S.Crosswalks == "Always" or (S.Crosswalks == "Where Sidewalks" and walk > 0))
	local stops = joins and generated and S.StopLines ~= "None"
	local roomy = w >= ROOMY and generated and Features.on(RINGS)
	local right = if roomy then w - ROUND - BETWEEN else w
	local cx, cy = math.floor(right / 2), HIGH / 2

	-- as large as it all fits; a very round corner less round, for the road to be seen
	local deep, stop = Street.walkDepth(S), S.StopLineGap + S.StopLineWidth
	local round = math.max(S.CornerRadius, if walk > 0 then walk + 2 else 0)
	local turns = if generated then S.TurnLeft + S.TurnRight else 0
	local added = turns > 0 and S.TurnStyle == "Added Lanes"
	local px = math.max(cy / math.max(half + round + deep + stop + 2, if added then half + turns * r.laneW + walk + 3 else 0), LEAST * HIGH / S.Width)
	round = math.min(math.max(cy / px - half - deep - stop - 2, 1), round)
	local function P(v: number): number
		return math.round(v * px)
	end
	local a, bend = math.max(P(half), 1), P(round)
	local wide = if walk > 0 then math.max(P(walk), 2) else 0
	local cw = math.clamp(P(S.CurbWidth), 0, math.max(wide - 1, 0))
	-- (from outside in: the step down to the road, the curb, the sidewalk)
	local levels: { any } = if walk > 0 then { { 0, shade(if cw > 0 then curb else side, 0.55) }, { 1, if cw > 1 then curb else side } } else {}
	if cw > 1 then
		table.insert(levels, { cw, side })
	end

	if not joins then
		-- one just lies over the other
		for _, up in { true, false } do
			local lo, hi = a + (if onLeft then wide else 0), a + (if onRight then wide else 0)
			local function strip(u: number, v: number, color: any)
				if up then
					sheet.box(cx + u, 0, cx + v, HIGH, color)
				else
					sheet.box(0, cy + u, right, cy + v, color)
				end
			end
			strip(-lo, hi, side)
			if walk > 0 then
				strip(-a - (if onLeft then 1 else 0), a + (if onRight then 1 else 0), levels[1][2])
			end
			strip(-a, a, road)
			for _, way in { -1, 1 } do
				along(sheet, r, { x = cx, y = cy, px = px, up = up, way = way, edge = 0, line = S.GapLength * px / 2, to = if up then cy else right }).paint()
			end
		end
		sheet.piece({
			name = "Road", page = "Road", fields = { "Width" }, says = "Road, " .. studs(S.Width) .. " wide", x0 = 0, y0 = cy - a, x1 = right, y1 = cy + a,
		})
		sheet.piece({
			name = "Intersection", page = PAGE, fields = if S.AutoIntersections then { "Auto Intersections" } else { "Auto Intersections", "Join Within (studs)" },
			says = if S.AutoIntersections then "Roads with textured markings don't join" else "These don't join: Auto Intersections is off",
			x0 = cx - a, y0 = 0, x1 = cx + a, y1 = HIGH,
		})
		if roomy then
			roundabout(sheet, r, right + BETWEEN, w)
		end
		return if S.AutoIntersections then { "With Marking Style on Texture, roads don't join", "Roads with textures don't join" }
			else { "Auto Intersections is off: roads don't join", "Auto Intersections is off" }
	end

	-- added turn lanes, on the way in from the left: on the side traffic comes in (hand: 1, below the middle); how many pixels wider, over how long
	local hand = if Mirror.left(S) then -1 else 1
	local lefts, rights = S.TurnLeft, S.TurnRight
	local coming = {}
	for _, lane in r.lanes do
		if lane.dir == 1 then
			table.insert(coming, lane)
		end
	end
	table.sort(coming, function(m: any, n: any): boolean
		return m.x < n.x
	end)
	local laneW = r.laneW
	local slip = generated and S.TurnSlip
	-- (its crosswalks come to its island)
	local boxed = S.CrosswalkPath == "Corner To Corner" or slip
	local near = a + (if walks and boxed then math.max(P(1), 1) else bend)
	local out = near + (if walks then math.max(P(deep), 4) else 0)
	local stopAt = out + math.max(P(S.StopLineGap), 1)
	local stopTo = if stops then stopAt + math.max(P(S.StopLineWidth), 1) else out
	local bay: any, more = nil, 0
	if added and #coming > 0 then
		-- (with the lanes turning across traffic beside the middle: a road that keeps left has those on the right)
		local first, last = coming[1], coming[#coming]
		local inside = if S.TwoWay then (if hand > 0 then first.x - laneW / 2 else last.x + laneW / 2) else -math.huge * hand
		local outside = if hand > 0 then last.x + laneW / 2 else first.x - laneW / 2
		local middle = if hand > 0 then lefts else rights
		-- (what there's room for)
		more = math.clamp(P(turns * laneW), 0, math.max(cy - a - 4, 0))
		local each = more / px / turns
		local room = cx - stopTo
		local long = math.min(P(S.TurnLength), math.floor(room * 0.6))
		bay = {
			full = stopTo + long, from = math.min(stopTo + long + math.max(math.round(2.2 * more), 8), cx - 4), each = each,
			shift = function(v: number): number
				if (v - inside) * hand < 1e-3 then
					return 0
				end
				return hand * each * (if (v - outside) * hand > -1e-3 then turns else middle)
			end,
		}
	end

	-- the pavement, and over it what lies on each corner
	sheet.box(0, cy - a, right, cy + a, road)
	sheet.box(cx - a, 0, cx + a, HIGH, road)
	local slipR, slipL, leg = 0, 0, 0
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			local mine = sx < 0 and sy == hand
			local wx, wy = if sx > 0 then onRight else onLeft, if sy > 0 then onRight else onLeft
			local x, y, turn = cx + sx * a, cy + sy * (a + (if mine then more else 0)), bend
			local island = false
			if slip and mine then
				-- (as much of it as shows, its lane as much narrower)
				local whole = math.max(if S.TurnSlipRadius > 0 then math.max(S.TurnSlipRadius, S.CornerRadius) else math.max(2 * S.CornerRadius, 4.5 * laneW), 2)
				slipR = math.round(math.min(whole * px, BEND * (cy - a - more)))
				slipL = math.max(math.round(math.min(laneW, whole / 4.5) * slipR / whole), 3)
				leg = math.floor(slipR - math.sqrt((slipR + slipL) ^ 2 - slipR ^ 2))
				island, turn = leg >= 3, slipR
			end
			local function corner(u: number, v: number, radius: number, color: any)
				local big = w + 2 * (HIGH + radius)
				sheet.box(math.min(u, u + sx * big), math.min(v, v + sy * big), math.max(u, u + sx * big), math.max(v, v + sy * big), color, radius)
			end
			sheet.box(math.min(x, x + sx * turn), math.min(y, y + sy * turn), math.max(x, x + sx * turn), math.max(y, y + sy * turn), road)
			if mine and more > 0 then
				sheet.box(cx - bay.full, math.min(cy, y), cx, math.max(cy, y), road)
			end
			if island then
				local raised = S.SlipIsland ~= "Painted"
				local i0, i1 = x - leg - 1, x - 1
				local j0, j1 = math.min(y + sy, y + sy * (leg + 1)), math.max(y + sy, y + sy * (leg + 1))
				sheet.box(i0, j0, i1, j1, if raised then shade(curb, 0.6) else paint, 1)
				sheet.box(i0 + 1, j0 + 1, i1 - 1, j1 - 1, if raised then curb else road, 1)
				corner(x + slipL, y - sy * slipL, slipR + slipL, road)
			end
			if wx or wy then
				for _, one in levels do
					corner(x + sx * (if wx then one[1] else 0), y + sy * (if wy then one[1] else 0), math.max(turn - one[1], 1), one[2])
				end
			end
			corner(x + sx * (if wx then wide else 0), y + sy * (if wy then wide else 0), math.max(turn - (if wx or wy then wide else 0), 1), sheet.back)
			if mine and more > 0 then
				-- (the road widening: first as it was, then at a slant)
				local y0, x0, x1 = cy + sy * a, cx - bay.from, cx - bay.full
				sheet.box(0, math.min(y0, y0 + sy * HIGH), x1, math.max(y0, y0 + sy * HIGH), sheet.back)
				local long = math.sqrt((x1 - x0) ^ 2 + more ^ 2)
				local flat, up = (x1 - x0) / long, more / long
				-- (a sidewalk that reaches past the picture's edge: as far as that, as what's turned isn't cut off there)
				local past = wy and a + more + wide > cy
				if past then
					sheet.box(x0, math.min(y0, y0 + sy * HIGH), x1, math.max(y0, y0 + sy * HIGH), side)
				end
				for k, one in if wy then levels else {} do
					local to = if levels[k + 1] then levels[k + 1][1] elseif past then math.max(cy - a - more, one[1] + 1) else wide
					sheet.box(0, math.min(y0 + sy * one[1], y0 + sy * to), x0, math.max(y0 + sy * one[1], y0 + sy * to), one[2])
					local off = sy * (one[1] + to) / 2
					sheet.bar(x0, y0 + off, x1, y0 + sy * more + off, (to - one[1]) * flat + 0.6, one[2])
					if to - one[1] > 2 then
						sheet.disc(x0, y0 + off, (to - one[1]) / 2, one[2])
					end
				end
				local thick = (x1 - x0) * up
				local nx, ny = up * thick / 2, -sy * flat * thick / 2
				sheet.bar(x0 + nx, y0 + ny, x1 + nx, y0 + sy * more + ny, thick, road)
			end
		end
	end

	-- what's pointed at: the sidewalks, the two roads, and over them what's where they meet
	for _, up in { true, false } do
		for _, sign in { -1, 1 } do
			if if sign > 0 then onRight else onLeft then
				local u, v = math.min(sign * a, sign * (a + wide)), math.max(sign * a, sign * (a + wide))
				sheet.piece({
					name = "Sidewalk", page = "Sidewalks", fields = { "Sidewalk Width" }, says = "Sidewalk, " .. studs(walk) .. " wide",
					x0 = if up then cx + u else 0, y0 = if up then 0 else cy + u, x1 = if up then cx + v else right, y1 = if up then HIGH else cy + v,
				})
			end
		end
	end
	for _, up in { true, false } do
		sheet.piece({
			name = "Road", page = "Road", fields = { "Width" }, says = "Road, " .. studs(S.Width) .. " wide",
			x0 = if up then cx - a else 0, y0 = if up then 0 else cy - a, x1 = if up then cx + a else right, y1 = if up then HIGH else cy + a,
		})
	end
	sheet.piece({
		name = "Intersection", page = PAGE, fields = { "Auto Intersections", "Join Within (studs)" }, says = "Roads that cross at one height join here",
		x0 = cx - a, y0 = cy - a, x1 = cx + a, y1 = cy + a,
	})
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			local mine = sx < 0 and sy == hand
			local size = math.max((if mine and slip then slipR else bend), 4) + wide
			local x, y = cx + sx * a, cy + sy * (a + (if mine then more else 0))
			sheet.piece({
				name = if mine and slip then "Slip Lane" else "Corner", page = PAGE,
				fields = if mine and slip then { "Slip Lane", "Slip Lane Island" } else { "Corner Radius", "Corner Segments" },
				says = if mine and slip then (if leg >= 3 then "Slip lane, round its island" else "Slip lane")
					else string.format("Corner, %s round", studs(math.max(S.CornerRadius, if walk > 0 then walk + 2 else 0))),
				x0 = math.min(x, x + sx * size), y0 = math.min(y, y + sy * size), x1 = math.max(x, x + sx * size), y1 = math.max(y, y + sy * size),
			})
		end
	end

	-- each way in: its lines, its crosswalk, its stop line
	for _, up in { true, false } do
		for _, way in { -1, 1 } do
			local turned = not up and way < 0
			local here = if turned then bay else nil
			local minor = up or S.StopLines == "All Approaches"
			local A = along(sheet, r, {
				x = cx, y = cy, px = px, up = up, way = way, edge = out, line = if stops and minor then stopTo else out,
				to = if up then cy else math.max(cx, right - cx), bay = here,
			})
			A.paint()
			local lo, hi = -a, a
			if here then
				lo, hi = if hand < 0 then -a - more else -a, if hand > 0 then a + more else a
			end
			local function box(u: number, v: number, from: number, to: number, p: any)
				local at = if up then cy else cx
				local m, n = math.min(at + way * u, at + way * v), math.max(at + way * u, at + way * v)
				if up then
					p.x0, p.x1, p.y0, p.y1 = cx + from, cx + to, m, n
				else
					p.x0, p.x1, p.y0, p.y1 = m, n, cy + from, cy + to
				end
				p.page = PAGE
				sheet.piece(p)
			end
			if walks then
				A.walk(near, out, lo, hi)
				box(near, out, lo, hi, {
					name = "Crosswalk", fields = { "Crosswalks", "Crosswalk Style" },
					says = string.format("%s: %s, %s wide", if S.RaisedCrosswalks then "Raised crosswalk" else "Crosswalk", S.CrosswalkStyle,
						studs(S.CrosswalkWidth)),
				})
			elseif generated then
				box(near, near + math.max(P(deep), 5), lo, hi, {
					name = "No Crosswalk", fields = { "Crosswalks", "Crosswalk Style" }, says = "No crosswalk: Crosswalks is " .. S.Crosswalks,
				})
			end
			local from, to = A.coming()
			if stops and minor and from and to then
				from, to = P(from), P(to)
				if here then
					from, to = if hand < 0 then from - more else from, if hand > 0 then to + more else to
				end
				A.put(from, to, stopAt, stopTo, paint)
				local least = math.max(stopTo - stopAt, 5)
				box(stopAt - 1, stopAt - 1 + least, from, to, {
					name = "Stop Line", fields = { "Stop Lines", "Stop Line Width" }, says = string.format("Stop line, %s wide", studs(S.StopLineWidth)),
				})
			end
			-- an arrow on each lane, the way it drives; the turn lanes' the way they turn, solid lines between them
			local lanes = {}
			for _, lane in if up then {} else r.lanes do
				if lane.dir ~= -way or not turned then
					table.insert(lanes, { x = lane.x, dir = lane.dir, turn = 0 })
				end
			end
			local long = math.clamp(math.round(1.3 * laneW * px), 10, 16)
			local at, last = stopTo + 4 + long / 2, if here then here.full else math.min(stopTo + P(S.TurnLength), cx - 2)
			if turned and #coming > 0 then
				local count = #coming + (if added then turns else 0)
				local each = if here then here.each else laneW
				local start = if added then (if hand > 0 then coming[1].x - laneW / 2 else coming[1].x - laneW / 2 - turns * here.each) else coming[1].x - laneW / 2
				local edges = start
				for k = 1, count do
					local turning = if k <= lefts then -1 elseif k > count - rights then 1 else 0
					-- (an added one may be drawn narrower than it is)
					local own = if added and turning ~= 0 then each else laneW
					table.insert(lanes, { x = edges + own / 2, dir = 1, turn = turning, wide = own })
					edges += own
					if k < count and turns > 0 and (turning ~= 0 or k >= count - rights) then
						A.put(P(edges), P(edges) + 1, if stops and minor then stopTo else out, last, paint)
					end
				end
				if turns > 0 then
					box(stopTo + 2, last, P(start), P(edges), {
						name = "Turn Lanes", fields = { "Left Turn Lanes", "Right Turn Lanes" },
						says = string.format("Turn lanes: %d left, %d right (%s)", lefts, rights, S.TurnStyle),
					})
				end
			end
			for _, lane in lanes do
				local high = (lane.wide or laneW) * px - 3
				if high >= 3 and at + long / 2 < (if up then cy else cx) then
					arrow(sheet, cx + way * at, cy + lane.x * px, long, math.min(high, 11), lane.dir, lane.turn, paint)
				end
			end
		end
	end
	if walks and S.DiagonalCrosswalks then
		-- (from each corner to the opposite one, as far as they lie clear of the others)
		local reach, flat = (a + (if boxed then 0 else bend * 0.29)) * 1.414 - 2, math.max(P(S.CrosswalkWidth), 3) / 2
		local step = math.max((S.StripeWidth + S.StripeGap) * px, 3)
		local lines = S.CrosswalkStyle == "Lines"
		for _, d in { -1, 1 } do
			local ux, uy = 0.7071, 0.7071 * d
			for _, off in if lines then { -flat, flat } else {} do
				sheet.bar(cx - ux * reach - uy * off, cy - uy * reach + ux * off, cx + ux * reach - uy * off, cy + uy * reach + ux * off, 1, paint)
			end
			for k = -math.floor(reach / step), if lines then -1e3 else math.floor(reach / step) do
				local x, y = cx + ux * k * step, cy + uy * k * step
				sheet.bar(x - uy * flat, y + ux * flat, x + uy * flat, y - ux * flat, math.max(S.StripeWidth * px, 1), paint)
			end
		end
	end

	local corners = "corners " .. studs(math.max(S.CornerRadius, if walk > 0 then walk + 2 else 0))
	local said = { string.format("%s, %s", if walks then "Crosswalks on all sides" else "No crosswalks", corners) }
	if walks then
		table.insert(said, "Crosswalks all round, " .. corners)
	elseif not generated then
		said = { "Your model's roads: " .. corners }
	end
	if turns > 0 then
		table.insert(said, 1, string.format("%s, %d left and %d right turn lane%s", said[1], lefts, rights, if rights == 1 then "" else "s"))
	end
	if roomy then
		table.insert(said, 1, said[1] .. "; " .. roundabout(sheet, r, right + BETWEEN, w))
	end
	return said
end

-- Lays the strip in `parent` (see StripSheet.lay, RoadStrip.lay).
function JunctionStrip.lay(ui: any, parent: any, open: (page: string, fields: any?) -> ()): any
	return StripSheet.lay(ui, parent, open, { name = "JunctionStrip", high = HIGH, colors = COLORS, draw = draw })
end

return JunctionStrip
