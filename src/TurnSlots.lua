--[[
	TurnSlots: Intersections: keeping each way in's turn lanes with its junction as roads are rebuilt, moved or joined
	(Plan2.junctionSlots, matchTurns, settleTurns, anchorTurns).
]]

local TemplateRoads = require(script.Parent.TemplateRoads)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)
local Junctions = require(script.Parent.Junctions)

local TemplateRoad = TemplateRoads.TemplateRoad
local roadContext = RoadContext.roadContext
local flatUnit = RoadContext.flatUnit
local roadPoint = RoadContext.roadPoint
local Plan2 = PlanGeometry.Plan2
local roadJunctions = Junctions.roadJunctions

-- Turn lanes are kept with a road (rec.turns) by each way into each of its junctions with another road: key = that
-- road's id, "#", which of their junctions it is counting along this one, and "+" / "-" (traffic heading forward / back
-- along it); each { left, right, style, arrows, length } and where it lay when last built (at = { x, y, z }: the
-- junction; way = { x, z }: the way that traffic heads), so it's found again however the road changes (carried on,
-- taken into another, turned round). Road c's junctions with another (js, see roadJunctions) as the slots they go in:
-- { j, k (its number along c), s (where along c), p (where it lies), fwd (c's heading there) }, in order along c.
function Plan2.junctionSlots(c: any, js: { any }): { any }
	local slots: { any } = {}
	for _, j in js do
		local p = roadPoint(j.minor, j.s)
		local s = if c == j.minor then j.s else c.hp.project(p).s
		local _, sg = roadPoint(c, s)
		local f = flatUnit(sg.d)
		table.insert(slots, { j = j, s = s, p = p, fwd = if f.Magnitude > 0.5 then f else Vector3.xAxis })
	end
	table.sort(slots, function(x: any, y: any): boolean
		return x.s < y.s
	end)
	for k, sl in slots do
		sl.k = k
	end
	return slots
end

-- The turn lanes road rec keeps (see junctionSlots) at its junctions with road oId (slots): each found where it lay (the
-- junction nearest that within `near` studs that traffic heads into the same way), or else by its key (saved before it
-- kept where it lay, or the other road has moved), each once. Returns found[slot][dir] = the entry; and keeps on rec,
-- for Plan2.settleTurns, the entries as they now are (turnsBy[oId]: under the keys they have now, with where that is) and
-- the keys taken (turnsTaken).
function Plan2.matchTurns(rec: any, oId: string, slots: { any }, near: number): any
	local found: any = {}
	local placed: any = {}
	rec.turnsBy = rec.turnsBy or {}
	rec.turnsBy[oId] = placed
	rec.turnsTaken = rec.turnsTaken or {}
	local turns = rec.turns
	if type(turns) ~= "table" then
		return found
	end
	local used: any = {}
	local function vec(t: any, n: number): any?
		if type(t) ~= "table" or type(t[1]) ~= "number" or type(t[2]) ~= "number" or (n == 3 and type(t[3]) ~= "number") then
			return nil
		end
		return if n == 3 then Vector3.new(t[1], t[2], t[3]) else Vector3.new(t[1], 0, t[2])
	end
	local function take(sl: any, dir: number, key: string, raw: any)
		found[sl] = found[sl] or {}
		found[sl][dir] = raw
		used[key] = true
		rec.turnsTaken[key] = true
		local kept = table.clone(raw)
		local way = sl.fwd * dir
		kept.at, kept.way = { sl.p.X, sl.p.Y, sl.p.Z }, { way.X, way.Z }
		placed[oId .. "#" .. sl.k .. (if dir > 0 then "+" else "-")] = kept
	end
	-- by where they lay, the nearest first
	local near2: { any } = {}
	for key, raw in turns do
		local other = if type(key) == "string" then string.match(key, "^(.*)#") else nil
		local at, way = vec(type(raw) == "table" and raw.at, 3), vec(type(raw) == "table" and raw.way, 2)
		if at and way and other == oId then
			for _, sl in slots do
				local d = Vector3.new(at.X - sl.p.X, 0, at.Z - sl.p.Z).Magnitude
				for _, dir in { 1, -1 } do
					if d <= near and (sl.fwd * dir):Dot(way) > 0.3 then
						table.insert(near2, { d = d, sl = sl, dir = dir, key = key, raw = raw })
					end
				end
			end
		end
	end
	table.sort(near2, function(x: any, y: any): boolean
		return x.d < y.d
	end)
	for _, c in near2 do
		if not used[c.key] and not (found[c.sl] and found[c.sl][c.dir]) then
			take(c.sl, c.dir, c.key, c.raw)
		end
	end
	-- by key, the rest (heading the way it did, where it says)
	for _, sl in slots do
		for _, dir in { 1, -1 } do
			local key = oId .. "#" .. sl.k .. (if dir > 0 then "+" else "-")
			local raw = turns[key]
			if type(raw) == "table" and not used[key] and not (found[sl] and found[sl][dir]) then
				local way = vec(raw.way, 2)
				if not way or (sl.fwd * dir):Dot(way) > 0 then
					take(sl, dir, key, raw)
				end
			end
		end
	end
	return found
end

-- Road rec's turn lanes as they are now, its junctions all worked out (see matchTurns): those found under the keys they
-- now have, with where they lie; those with a road whose junctions with it were worked out but found at none gone (as
-- is their junction), and any with itself; the rest as they were.
function Plan2.settleTurns(rec: any)
	local by = rec.turnsBy
	if not by then
		return
	end
	local out: any = {}
	for key, raw in (if type(rec.turns) == "table" then rec.turns else {}) do
		local other = if type(key) == "string" then string.match(key, "^(.*)#") else nil
		if not rec.turnsTaken[key] and not (other and (by[other] or other == rec.id)) then
			out[key] = raw
		end
	end
	for _, placed in by do
		for key, raw in placed do
			out[key] = raw
		end
	end
	rec.turns = if next(out) then out else nil
	rec.turnsBy, rec.turnsTaken = nil, nil
end

-- Road rec's turn lanes (a copy) with those saved before they kept where they lay given where that is as the roads lie
-- now (recs), so they're found again once it changes (see junctionSlots).
function Plan2.anchorTurns(rec: any, recs: any): any
	if type(rec.turns) ~= "table" then
		return rec.turns
	end
	local out: any, others: any = {}, {}
	for key, raw in rec.turns do
		out[key] = raw
		local other = if type(key) == "string" then string.match(key, "^(.*)#%d+[%+%-]$") else nil
		if type(raw) == "table" and raw.at == nil and other and other ~= rec.id and recs[other] and not recs[other].ramp then
			others[other] = true
		end
	end
	local mine = if next(others) then roadContext(rec) or TemplateRoad.context(rec) else nil
	for other in (if mine then others else {}) do
		local them = roadContext(recs[other]) or TemplateRoad.context(recs[other])
		if them then
			local slots = Plan2.junctionSlots(mine, if rec.id < other then roadJunctions(mine, them) else roadJunctions(them, mine))
			for key, raw in rec.turns do
				local o, k, sign = string.match(key, "^(.*)#(%d+)([%+%-])$")
				local sl = if o == other and type(raw) == "table" and raw.at == nil then slots[tonumber(k) or 0] else nil
				if sl then
					local way = sl.fwd * (if sign == "+" then 1 else -1)
					local kept = table.clone(raw)
					kept.at, kept.way = { sl.p.X, sl.p.Y, sl.p.Z }, { way.X, way.Z }
					out[key] = kept
				end
			end
		end
	end
	return out
end

return {}
