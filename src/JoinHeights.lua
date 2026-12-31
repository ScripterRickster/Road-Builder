--[[
	JoinHeights: Where a road stops at another at an intersection that lies higher or lower than it does there, or that climbs across it: how it comes to that
	one's height and to lean as that one climbs, and back to its own, as humps of it (see Banking.bankPath). It's worked out for a road as a whole before
	anything is laid on it, so that whatever else meets it close by, another intersection or a ramp, finds it as it's built.
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local RoadContext = require(script.Parent.RoadContext)
local TemplateRoads = require(script.Parent.TemplateRoads)
local Junctions = require(script.Parent.Junctions)
local Street = require(script.Parent.Street)

local DEFAULTS = Config.DEFAULTS
local TemplateRoad = TemplateRoads.TemplateRoad
local roadContext, roadPoint, surfaceHeight, flatUnit = RoadContext.roadContext, RoadContext.roadPoint, RoadContext.surfaceHeight, RoadContext.flatUnit

-- (a difference in height this small is none; and a road running through where others stop at it may be this far off climbing evenly there)
local NONE, UNEVEN = 0.02, 0.2
-- How far along a road takes to come up or down by a stud: gently; or, to be back at its own height by the next of its own points, this much at the least.
-- And the least it takes in all.
local GENTLE, BRISK, LEAST = 26, 12, 12
-- How much of a road lies in the other's plane before an intersection's corners: its crosswalk and stop line. And the most a joint of what comes up or down bends.
local MARKS, BEND = 12, math.rad(6)
-- How many roads on it's followed: one that comes to the height of another, which comes to a third's close by, and so on.
local ROUNDS = 4

local JoinHeights: any = {}

-- What's kept with a road of its lifts (as JoinHeights.new's `lifts` gives them), and lifts made of that again: where it meets the other road; from where to where
-- it lies in that one's plane, or level on from there; how far either side of where they meet it's that plane; how long it takes to ease into it and out; and
-- the plane: its height there, how it climbs a stud along this road, before and after, and across it to its right (nothing in what V1.27 kept).
local FIELDS = { "at", "from", "to", "half", "before", "after", "y", "down", "up", "lean" }
local function kept(lifts: { any }?): { any }?
	if not lifts then
		return nil
	end
	local out = {}
	for i, h in lifts :: { any } do
		local one = {}
		for k, name in FIELDS do
			local parts = if name == "lean" then 1e5 else 1000
			one[k] = math.round(h.own[name] * parts) / parts
		end
		out[i] = one
	end
	return out
end
local function lift(v: any): any
	local at, half = v.at, v.half
	local h = { s = (v.from + v.to) / 2, half = math.max((v.to - v.from) / 2, 0.5), before = v.before, after = v.after, k = v.lean, grade = 0, bend = BEND, own = v }
	local on = h.s - at
	function h.at(d: number): number
		local x = math.clamp(on + d, -half, half)
		return v.y + x * (if x < 0 then v.down else v.up)
	end
	local marks: { number } = {}
	if math.abs(v.up - v.down) * half > NONE then
		table.insert(marks, -on)
	end
	for w, slope in { [-1] = v.down, [1] = v.up } do
		if math.abs(slope) * half > NONE and (if w < 0 then at - half - v.from else v.to - at - half) > 1 then
			table.insert(marks, w * half - on)
		end
	end
	h.marks = marks
	return h
end
local function lifted(list: any): { any }?
	local out = {}
	for _, one in if type(list) == "table" then list else {} do
		local v, whole = {}, type(one) == "table"
		for k, name in FIELDS do
			v[name] = if whole then tonumber(one[k]) or (if name == "lean" then 0 else nil) else nil
			whole = whole and v[name] ~= nil
		end
		if whole then
			table.insert(out, lift(v))
		end
	end
	return if #out > 0 then out else nil
end

-- For the stored roads recs (by id, their links resolved): { plain(id) (road id's context as its own points have it, nil for none), lifts(id) (its humps where it
-- comes to others' heights, nil where it has none), rise(id, s) (how much higher it lies for them than its own points have it, s studs along it), kept(id) (its
-- lifts, to keep with it), changed(id, was) (nil where they're as `was`, what was kept with it, had them; else a function telling how much the
-- road's height has changed s studs along it) }.
-- crossings: the level crossings on them (see Crossings.new). asBuilt: for roads as they stand (see TrafficGraph): one built before roads leaned here doesn't.
function JoinHeights.new(recs: any, crossings: any, asBuilt: boolean?): any
	local X: any = {}
	local contexts: { [string]: any }, plans: { [string]: any } = {}, {}
	-- (why a road can't be laid out, its barriers' model gone, say: that's for the build to say if it's one of those it builds)
	local failed: { [string]: any } = {}
	function X.plain(id: string): any
		if contexts[id] == nil then
			local rec = recs[id]
			local ok, c = true, nil
			if rec and not rec.ramp and #rec.points >= 2 then
				ok, c = pcall(function(): any
					return roadContext(rec) or TemplateRoad.context(rec)
				end)
			end
			failed[id] = if ok then nil else c
			contexts[id] = if ok and c then c else false
		end
		return contexts[id] or nil
	end
	local plain = X.plain
	-- (how far along it in plan, as humps count)
	local function planOf(id: string): (number) -> number
		if not plans[id] then
			local c = plain(id)
			plans[id] = Banking.planOf(c.pd, c.hp)
		end
		return plans[id]
	end

	-- (all of one kind at one height: none has to come up or down)
	local ids: { string } = {}
	local even, first = true, nil :: any
	for id, rec in recs do
		if not rec.ramp and #rec.points >= 2 then
			table.insert(ids, id)
			local set = rec.settings
			local kind = tostring(set.Style) .. "|" .. (if set.Style == "Model Template" then tostring(set.Template) .. "|" .. tostring(set.TemplateName) else "")
				.. "|" .. tostring(set.HeightOffset or DEFAULTS.HeightOffset)
			first = first or { kind = kind, y = rec.points[1].Y }
			even = even and kind == first.kind
			for _, p in rec.points do
				even = even and math.abs(p.Y - first.y) < NONE / 2
			end
		end
	end
	table.sort(ids)

	local boxes: { [string]: { number } } = {}
	local function near(a: string, b: string): boolean
		for _, id in { a, b } do
			if not boxes[id] then
				local rec = recs[id]
				local pad = TemplateRoad.reach(rec.settings) + (tonumber(rec.settings.JoinDistance) or DEFAULTS.JoinDistance) + 20
				local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
				for _, p in rec.points do
					x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
				end
				boxes[id] = { x0 - pad, z0 - pad, x1 + pad, z1 + pad }
			end
		end
		local m, n = boxes[a], boxes[b]
		return n[3] >= m[1] and m[3] >= n[1] and n[4] >= m[2] and m[4] >= n[2]
	end

	-- Where road id stops at others: { to (the other's id), J (its context), at (how far along this one), s (the same in plan), half (how much of
	-- this one lies in its plane, either side), least (that, where there's no room for so much), way (1: this one's finish meets it, -1: its start;
	-- nil: it crosses it), run (least, before a railway track) }. And where others stop at it: { s, half (how far either side of that their corners reach) }.
	local stops: { [string]: { any } }, mouths: { [string]: { any } } = {}, {}
	local function stopsOf(id: string): ({ any }, { any })
		if stops[id] then
			return stops[id], mouths[id]
		end
		local list: { any }, open: { any } = {}, {}
		stops[id], mouths[id] = list, open
		local c = plain(id)
		if not c or c.roundabout then
			return list, open
		end
		for _, other in ids do
			local o = if other ~= id and near(id, other) then plain(other) else nil
			for _, j in if not o then {} elseif id < other then Junctions.roadJunctions(c, o) else Junctions.roadJunctions(o, c) do
				local p, sg = roadPoint(j.minor, j.s)
				local pr = j.major.hp.project(p)
				local d, across = flatUnit(sg.d), flatUnit(j.major.pd.segs[pr.seg or 1].d)
				local sin, cos = math.max(math.abs(d:Cross(across).Y), 0.3), math.abs(d:Dot(across))
				local radius = math.max(c.corner.radius, o.corner.radius)
				local corner = radius * math.min((1 + cos) / sin, math.max(c.corner.cap, o.corner.cap))
				if j.minor == c then
					table.insert(list, {
						to = other, J = o, at = j.s, s = planOf(id)(j.s), half = (o.W / 2 + c.W / 2 * cos) / sin + corner + MARKS,
						least = (o.W / 2 + c.W / 2 * cos) / sin + corner / 2 + 1, run = (o.W / 2 + c.W / 2 * cos) / sin + corner + 2,
						way = if j.kind == "T" then j.dirIn else nil,
					})
				else
					table.insert(open, { s = planOf(id)(pr.s), half = (o.W / 2 + c.W / 2 * cos) / sin + corner + 1 })
				end
			end
		end
		return list, open
	end

	-- (how high a road's own points have it, s studs along it in plan)
	local lies: { [string]: any } = {}
	local function heightOf(id: string, s: number): number
		if not lies[id] then
			lies[id] = Banking.heightsAlong(plain(id).pd)
		end
		return lies[id](s)
	end

	-- (where along it, in plan, a road's own points lie)
	local own: { [string]: { number } } = {}
	local function pointsOf(id: string): { number }
		if not own[id] then
			local c, plan, list = plain(id), planOf(id), {}
			for _, p in recs[id].points do
				table.insert(list, plan(c.hp.project(p).s))
			end
			table.sort(list)
			own[id] = list
		end
		return own[id]
	end

	-- (the road that one's end e, "start" or "finish", carries on from or into, and which end of that; nil: none, or a one-way road on each half of it)
	local function partnerOf(id: string, e: string): (string?, string?)
		local rec = recs[id]
		local other = rec.linked and rec.linked[e]
		local o = if type(other) == "string" and other ~= id then plain(other) else nil
		if not o or o.hp.closed or plain(id).hp.closed or (rec.halves and rec.halves[e]) then
			return nil, nil
		end
		for k, back in recs[other].linked or {} do
			local halves = recs[other].halves and recs[other].halves[k]
			if if halves then halves[1] == id or halves[-1] == id else back == id then
				return other, k
			end
		end
		return nil, nil
	end
	-- (whether what carries on there goes on as this one lies: a one-way road on a half does, but a two-way one doesn't follow that)
	local function goesOn(id: string, e: string): boolean
		local halves = recs[id].halves and recs[id].halves[e]
		if halves then
			for _, one in halves do
				if not partnerOf(one, "start") and not partnerOf(one, "finish") then
					return false
				end
			end
			return true
		end
		local other, k = partnerOf(id, e)
		return other ~= nil and not (recs[other].halves and recs[other].halves[k])
	end

	-- On its way out from there, w: how far it stays as high as it's there, and how long it then takes back to its own height. That's by the next of its own
	-- points, if that isn't too steep; by an end that carries on into another road, where that doesn't go on as this one lies (see allOf); and before it comes
	-- to where others stop at it, or, with no room for that, once it's past them: they'd have to follow it as it climbs.
	-- (lean: how much higher or lower its edges lie there for how it leans, which goes with the rest. A road that leans stands level where others stop at it
	-- if it can, its crosswalk and stop line lying on what leans less and less for that, no further in than `spare`.)
	local function easing(id: string, s0: number, half: number, rise: number, high: number, w: number, lean: number, spare: number): (number, number)
		local c, _, open = plain(id), stopsOf(id)
		local from = s0 + w * half
		local long = 0
		for turn = 1, 8 do
			local by = math.abs(rise) + lean
			long = math.clamp(GENTLE * by, LEAST, math.max(30, 4 * c.W, LEAST))
			local nearest = math.huge
			for _, s in pointsOf(id) do
				local on = (s - from) * w
				nearest = if on > 1 then math.min(nearest, on) else nearest
			end
			if nearest < long and nearest >= BRISK * by then
				long = nearest
			end
			local past, room = nil :: any, long
			for _, m in if by > NONE then open else {} do
				local starts, ends = (m.s - from) * w - m.half, (m.s - from) * w + m.half
				if ends > 0.5 and starts < room and (m.s - s0) * w > 0 then
					past, room = m, starts
				end
			end
			if not past then
				break
			elseif room >= BRISK * by then
				long = room
				break
			elseif turn == 1 and lean > NONE and room + spare >= BRISK * by then
				local give = math.clamp(GENTLE * by - room, 0, spare)
				from, long = from - w * give, room + give
				break
			end
			from = past.s + w * past.half
			rise = high - heightOf(id, from)
		end
		local joined = if c.hp.closed then nil else c.pd.joined
		if joined and (if w > 0 then joined.finish else joined.start) and not goesOn(id, if w > 0 then "finish" else "start") then
			local last = planOf(id)(if w > 0 then c.hp.total else 0)
			long = math.min(long, math.max((last - from) * w, 1))
		end
		return from, long
	end

	-- Road id's lifts, others' own followed n roads on; and how much higher it lies for them, s studs along it in plan.
	-- (own: those of its own stops alone; all: with what it takes over from a road it carries on from, see allOf)
	local known: { { [string]: any } }, alls: { { [string]: any } }, profiles: { [any]: any } = {}, {}, {}
	local liftsOf: (string, number) -> { any }?
	local allOf: (string, number) -> { any }?
	-- (and how it leans there for them)
	local function riseBy(id: string, s: number, list: { any }?): (number, number)
		if not list then
			return 0, 0
		end
		profiles[list] = profiles[list] or Banking.humpProfile(plain(id).pd, list)
		local k, up = profiles[list](s)
		return up, k
	end
	local function riseAt(id: string, s: number, n: number): (number, number)
		return riseBy(id, s, allOf(id, n))
	end
	local function current(id: string): boolean
		local list = recs[id].lifts
		local one = if type(list) == "table" then list[1] else nil
		return not asBuilt or (type(one) == "table" and one[#FIELDS] ~= nil)
	end
	-- (whether a road can lean at all: see Banking.on; nor does one in a tunnel all along)
	local function leans(id: string): boolean
		local set = recs[id].settings
		return (set.Style or DEFAULTS.Style) == "Generated" and (set.MarkingStyle or DEFAULTS.MarkingStyle) ~= "Texture" and not set.RoadMesh
			and set.TunnelWhole ~= true and current(id)
	end
	function liftsOf(id: string, n: number): { any }?
		if even or n <= 0 then
			return nil
		end
		known[n] = known[n] or {}
		if known[n][id] ~= nil then
			return known[n][id] or nil
		end
		known[n][id] = false
		local list, any: { any }, boolean = {}, false
		local c = plain(id)
		if not c then
			return nil
		end
		local mine, open = stopsOf(id)
		for _, st in mine do
			-- (how high the other road lies, or its edge beside it, d studs on along this one; and how much higher than this one's own points have it)
			-- (across: that many studs to its right)
			local function there(d: number, across: number?): (number, number)
				local p, sg = roadPoint(c, st.at + d)
				local q = if across then p + sg.r * across else p
				local pr = st.J.hp.project(q)
				local up, k = riseAt(st.to, planOf(st.to)(pr.s), n - 1)
				local y = surfaceHeight(st.J, q) + up + k * math.clamp(pr.lateral, -st.J.W / 2, st.J.W / 2)
				return y, y - q.Y
			end
			local half, lean = st.half, 0
			if leans(id) then
				lean = (there(0, c.W / 2) - there(0, -c.W / 2)) / c.W
				lean = if math.abs(lean) * c.W / 2 > NONE then lean else 0
			end
			local edge = math.abs(lean) * c.W / 2
			if lean ~= 0 then
				-- (its crosswalk and stop line in that plane, whatever they are)
				local set = recs[id].settings
				half = math.max(half, st.run + Street.walkDepth(set) + (tonumber(set.StopLineGap) or DEFAULTS.StopLineGap)
					+ (tonumber(set.StopLineWidth) or DEFAULTS.StopLineWidth))
			end
			local y, off = there(0)
			local y0, off0 = y, 0
			local y1, off1 = y, 0
			if st.way ~= -1 then
				y0, off0 = there(-half)
			end
			if st.way ~= 1 then
				y1, off1 = there(half)
			end
			any = any or math.max(math.abs(off), math.abs(off0), math.abs(off1), edge) > NONE
			local down, up = (y - y0) / half, (y1 - y) / half
			local from, before = easing(id, st.s, half, off0, y0, -1, edge, half - st.run)
			local to, after = easing(id, st.s, half, off1, y1, 1, edge, half - st.run)
			table.insert(list, {
				at = st.s, from = from, to = to, half = half, before = before, after = after, y = y, down = if st.way == -1 then up else down,
				up = if st.way == 1 then down else up, lean = lean, spare = half - math.min(st.least, half), clear = half - math.min(st.run, half),
			})
		end
		-- (where others stop at it, whose ends run straight across: it climbs evenly from one side of that to the other, if it starts to climb, or stops, in there)
		local _, total = Banking.heightsAlong(c.pd)
		local through: { { number } } = {}
		for _, m in if current(id) then open else {} do
			local a, b = m.s - m.half, m.s + m.half
			if not c.hp.closed then
				a, b = math.max(a, 0), math.min(b, total)
			end
			local clear = a >= 0 and b <= total and b - a > 4
			local y0, y1, off = if clear then heightOf(id, a) else 0, if clear then heightOf(id, b) else 0, 0
			for k = 1, if clear then 15 else 0 do
				off = math.max(off, math.abs(heightOf(id, a + (b - a) * k / 16) - y0 - (y1 - y0) * k / 16))
			end
			if off > UNEVEN then
				table.insert(through, { a, b })
			end
		end
		table.sort(through, function(p: any, q: any): boolean
			return p[1] < q[1]
		end)
		for i, r in through do
			-- (two of them side by side as one)
			local nxt = through[i + 1]
			if nxt and nxt[1] < r[2] + 4 then
				nxt[1], nxt[2] = r[1], math.max(r[2], nxt[2])
				continue
			end
			local a, b, clear = r[1], r[2], true
			for _, v in list do
				clear = clear and (v.through or v.to < a or v.from > b)
			end
			if clear then
				any = true
				local y0, y1 = heightOf(id, a), heightOf(id, b)
				local climb = (y1 - y0) / (b - a)
				table.insert(list, {
					at = (a + b) / 2, from = a, to = b, half = (b - a) / 2, before = 1, after = 1, y = (y0 + y1) / 2, down = climb, up = climb, lean = 0, spare = 0,
					clear = 0, through = true,
				})
			end
		end
		-- (two close to each other, one higher than the other: each stays level less far out, so there's room to climb between them)
		table.sort(list, function(a: any, b: any): boolean
			return a.at < b.at
		end)
		for i, b in list do
			local a, lap = list[i - 1], 0
			if i == 1 and c.hp.closed and #list > 1 then
				local _, total = Banking.heightsAlong(c.pd)
				a, lap = list[#list], total
			end
			if a then
				local ya = a.y + math.clamp(a.to - a.at, -a.half, a.half) * a.up
				local yb = b.y + math.clamp(b.from - b.at, -b.half, b.half) * b.down
				-- (one that leans keeps its lean as far as its corners go: they lie in the other road's plane)
				local ga = if a.to > a.at + a.half + 0.01 then 0 elseif a.lean ~= 0 then a.clear else a.spare
				local gb = if b.from < b.at - b.half - 0.01 then 0 elseif b.lean ~= 0 then b.clear else b.spare
				local between = b.from + lap - a.to
				local far = math.abs(yb - ya) + math.abs(b.lean - a.lean) * c.W / 2
				local need = math.max(GENTLE * far, LEAST) - between
				-- (further apart, each is back at the road's own height before the other)
				if between < a.after + b.before and far > NONE and need > 0 and ga + gb > 0 then
					local share = math.min(need / (ga + gb), 1)
					a.to -= ga * share
					b.from += gb * share
					local gap = b.from + lap - a.to
					a.after, b.before = math.max(a.after, gap), math.max(b.before, gap)
				end
			end
		end
		-- (and by a railway track that crosses it close by it's level with that one's rails)
		for _, h in if any then crossings.humps(id) or {} else {} do
			for _, v in list do
				local w = if h.s > v.at then 1 else -1
				local edge = if w > 0 then v.to else v.from
				local gap = (h.s - edge) * w - h.half
				if gap < (if w > 0 then v.after else v.before) then
					local x = math.clamp(edge - v.at, -v.half, v.half)
					local rise = math.abs(h.y - w * h.half * h.grade - v.y - x * (if x < 0 then v.down else v.up))
					local spare = if (edge - v.at) * w > v.half + 0.01 then 0 else v.clear
					local give = math.clamp(math.max(GENTLE * rise, LEAST) - gap, 0, spare)
					if w > 0 then
						v.to, v.after = v.to - give, math.max(gap + give, 1)
					else
						v.from, v.before = v.from + give, math.max(gap + give, 1)
					end
				end
			end
		end
		for i, v in list do
			list[i] = lift(v)
		end
		known[n][id] = if any then list else false
		return if any then list else nil
	end
	-- Those, and where one of its ends carries on from another road, or into one, that still lies higher or lower there for those it stops at, and more so than
	-- this one does by itself: it goes on as high as that one, and eases back from there. (So of two only one follows the other.)
	function allOf(id: string, n: number): { any }?
		if even or n <= 0 then
			return nil
		end
		alls[n] = alls[n] or {}
		if alls[n][id] ~= nil then
			return alls[n][id] or nil
		end
		alls[n][id] = false
		local mine = liftsOf(id, n)
		local list: { any } = if mine then table.clone(mine) else {}
		for _, e in if plain(id) and recs[id].linked then { "start", "finish" } else {} do
			local other, oe = partnerOf(id, e)
			local theirs = if other then liftsOf(other, n) else nil
			if other and theirs then
				local c, o = plain(id), plain(other)
				local last, so = planOf(id)(if e == "start" then 0 else c.hp.total), planOf(other)(if oe == "start" then 0 else o.hp.total)
				local up, k = riseBy(other, so, theirs)
				local mineUp, mineK = riseBy(id, last, mine)
				-- (laid the other way round, its right is this one's left)
				local lean = if not leans(id) then 0 elseif e == oe then -k else k
				local edge = math.abs(lean) * c.W / 2
				local high0 = math.abs(up) + edge
				if high0 > NONE and high0 > math.abs(mineUp) + math.abs(mineK) * c.W / 2 + NONE then
					-- (w: the way into this road; v: the way back into the other. on: how far on from there it'd still lie in the plane it's in; and
					-- how it climbs there)
					local w, v = if e == "start" then 1 else -1, if oe == "start" then 1 else -1
					local on = 1
					for _, h in theirs do
						if h.own.from <= so + 0.01 and h.own.to >= so - 0.01 then
							on = math.max(on, if v > 0 then so - h.own.from else h.own.to - so)
						end
					end
					local y = heightOf(other, so) + up
					local climb = (y - heightOf(other, so + 2 * v) - riseBy(other, so + 2 * v, theirs)) / 2
					local high = y + climb * on
					local to, long = easing(id, last, on, high - heightOf(id, last + w * on), high, w, edge, 0)
					table.insert(list, lift({
						at = last, from = if w > 0 then last - 1 else to, to = if w > 0 then to else last + 1, half = on, before = if w > 0 then 1 else long,
						after = if w > 0 then long else 1, y = y, down = w * climb, up = w * climb, lean = lean,
					}))
				end
			end
		end
		alls[n][id] = if #list > 0 then list else false
		return if #list > 0 then list else nil
	end

	-- Road id's context as it's built: banked but where it stays level (level: see BankLevels), risen to the tracks crossing it (see Crossings) and to the roads it
	-- stops at. Nil for none.
	function X.lay(id: string, level: { any }?, crossings: any): any
		level = if level then table.clone(level) else nil
		local humps, lifts = crossings.humps(id, level), allOf(id, ROUNDS)
		if not level and not humps and not lifts then
			local ctx = plain(id)
			if failed[id] then
				error(failed[id], 0)
			end
			return ctx
		end
		-- (to rails right behind where it leaves another road's plane it comes up, or down, over all the way there is: out of the one plane and into the other)
		local rails: { any }? = nil
		if lifts and humps then
			rails, lifts = humps, table.clone(lifts)
			for _, h in humps do
				for i, l in lifts :: { any } do
					local v, way, back = l.own, "before", "after"
					local gap = h.s - v.to - h.half
					if h.s < v.at then
						way, back, gap = back, way, v.from - h.s - h.half
					end
					if gap > 0 and gap < v[back] + 0.1 then
						local own = table.clone(l)
						own[back], own.firm = gap, table.clone(l.firm or {})
						h[way], h.firm = gap, h.firm or {}
						own.firm[back], h.firm[way] = true, true;
						(lifts :: { any })[i] = own
					end
				end
			end
			humps = table.clone(humps)
		end
		humps = if lifts then table.move(lifts, 1, #lifts, #(humps or {}) + 1, humps or {}) else humps
		local ctx = roadContext(recs[id], level, humps)
		if ctx and rails then
			ctx.meets = { lifts = lifts, rails = rails } -- (how it lies between its intersections and the tracks crossing it: see stretchPath)
		end
		for _, l in if ctx then lifts or {} else {} do
			ctx.tilted = ctx.tilted or l.own.lean ~= 0
			ctx.uneven = ctx.uneven or ctx.tilted or l.own.through -- (its stripes may lie where it bends for that: see buildJoined)
		end
		if ctx and lifts and not level and #humps == #lifts then
			ctx.pd.unfilled = true -- (no wall under where it lies higher than its own points: see buildGenerated's emitFill)
		end
		return ctx or TemplateRoad.context(recs[id], lifts)
	end
	function X.rise(id: string, s: number): number
		return riseAt(id, planOf(id)(s), ROUNDS)
	end
	function X.kept(id: string): { any }?
		return kept(allOf(id, ROUNDS))
	end
	function X.changed(id: string, was: any): ((number) -> number)?
		local c = plain(id)
		local now, old = kept(allOf(id, ROUNDS)), lifted(was)
		if not c or (not now and not old) then
			return nil
		end
		local same = now ~= nil and old ~= nil and #(now :: any) == #(old :: any)
		for i, one in if same then now :: any else {} do
			for k, name in FIELDS do
				same = same and math.abs(one[k] - (old :: any)[i].own[name]) < (if name == "lean" then 0.008 / c.W else 0.004)
			end
		end
		if same then
			return nil
		end
		local before = if old then Banking.humpProfile(c.pd, old) else nil
		return function(s: number): number
			local at = planOf(id)(s)
			local k, up = 0, 0
			if before then
				k, up = before(at)
			end
			local upNow, kNow = riseAt(id, at, ROUNDS)
			return math.abs(upNow - up) + math.abs(kNow - k) * c.W / 2
		end
	end
	return X
end

return JoinHeights
