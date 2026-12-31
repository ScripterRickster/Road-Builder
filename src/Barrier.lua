--[[
	Barrier: Barriers laid along a line (emitBarrier): concrete, guardrail or a custom model, stretched or tiled along
	each straight run.
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local CurveFit = require(script.Parent.CurveFit)
local Emit = require(script.Parent.Emit)

local MAX_PART = Config.MAX_PART
local frameFor = CurveFit.frameFor
local leanFrame = Banking.frame
local slopeAt = Banking.slopeAt
local withLength = Emit.withLength
local wedgeOf = Emit.wedgeOf
local plainBlock = Emit.plainBlock
local twistedJoints = Emit.twistedJoints
local sectionPoint = Emit.sectionPoint
local fitsTwisted = Emit.fitsTwisted
local twistedSplit = Emit.twistedSplit
local emitTwisted = Emit.emitTwisted
local emitPrism = Emit.emitPrism
local capReach = Emit.capReach
local Tuning = Config.Tuning

-- Sweeps barrier bt along poly, a line from offsetPath riding the road surface: each strip once per straight run
-- (tiled every bt.length if it tiles), blocks reaching down by the lift where the road steps, and repeats (posts,
-- nested models) every spacing along it, standing upright; on a banked road all of it leaning as the road does there (see
-- Banking), as wide in plan as it is, but for what's bt.rigid (a barrier), turned with it whole. bt is laid out with +x
-- facing away from the road;
-- mirror turns it around for the left side; it stands bt.inset (optional) in toward the road from where the line puts
-- it (a barrier's outer side a level step in from the edge it lines up with, so the two never lie in one plane). Runs
-- overlapping at a bend take levels a hair apart (bt.levelStep, default 0.005): up, and in toward the road unless
-- bt.fixed (a strip spanning both sides of its line, or lined up with others' sides, keeps them where they are); and
-- bt.overreach (optional) runs each one on past a joint, so its ends don't lie in those of another strip on its line.
-- bt.anyDepth (optional: a bridge's girders, see Bridges' sweep): where the road climbs round a bend, every plain block
-- strip of it laid as triangles, however deep (a deep one's sides show the step its top would), fixed or not, split so
-- nothing opens up below (see Emit.emitTwisted's ridge); a box beside them meets them at the strip's top; and where two
-- pieces' ends, each square below its own top, lean apart below the joint they share, a wedge fills between them (the
-- joint wedges, after the runs), so no slot opens below a joint either.
-- joins (optional) = { start, finish }: the heading of a barrier in
-- another model that an open end runs on into (a ramp's, where it leaves the road), so that joint is mitred too, and
-- startAt / finishAt (optional): where that joint is, { p = a point on the plane that joint's mitre lies in (a junction
-- corner's curb point, see buildJoined), d = the way the other strip takes this one to run on from there }, the end
-- moved along its line onto that plane, cut back or carried on, so the two meet there however its line was cut (where
-- it turns round a ring's corners, say, or stops short of where the corner begins);
-- flushStart / flushFinish: that open end runs right to the end of the line, square (where the road carries on into
-- another road, end to end, whose own strip starts there); and followStart / followFinish: this road carries on from
-- that one there (see resolveLinks), so its runs nearer that end sit a fraction of a level step up and in, never in one
-- plane with the other road's strip where they overlap round a bend by the joint (that road keeps its own levels).
-- Its other open ends stop bt.pullBack short (a barrier's end doesn't lie in the end of what it stands on: lines stop
-- a level step short of a road's open end, emergency lanes 2, sidewalks 1 and barriers 3). levelBase
-- (optional): studs every run is raised and moved in toward the road by, so runs joining another strip built apart
-- (whose runs mostly alternate by 0.005 from 0) never lie in one plane with it where they overlap at the joint.
local function emitBarrier(parent: any, bt: any, poly: any, lift: any, closed: boolean, mirror: boolean, joins: any?, levelBase: number?): number
	-- (an open end whose joint lies at a known point: onto the plane of its mitre there, see joins)
	if joins and not closed and (joins.startAt or joins.finishAt) and #poly >= 2 then
		-- pts running away from joint `at` (p: a point on the plane its mitre lies in; d: the way the strip there takes it
		-- to run on from it, away from it), the other strip heading `way` into it: cut where they cross that plane, or
		-- carried back on along the first run to it (no further than 40 studs)
		local function meet(pts: { any }, lifts: { any }, at: any, way: any): ({ any }, { any })
			local w = Vector3.new(way.X, 0, way.Z)
			local d = Vector3.new(at.d.X, 0, at.d.Z)
			if w.Magnitude < 1e-6 or d.Magnitude < 1e-6 or (w.Unit + d.Unit).Magnitude < 1e-3 then
				return pts, lifts
			end
			local n = (w.Unit + d.Unit).Unit
			local function above(q: any): number
				return Vector3.new(q.X - at.p.X, 0, q.Z - at.p.Z):Dot(n)
			end
			for k = 1, #pts - 1 do
				local sa, sb = above(pts[k]), above(pts[k + 1])
				if sb > 0 then
					local v: any = pts[k + 1] - pts[k]
					local f = Vector3.new(v.X, 0, v.Z)
					local p: any, down: number = pts[k], lifts[k]
					if sa <= 0 then
						p, down = pts[k]:Lerp(pts[k + 1], sa / (sa - sb)), math.max(lifts[k], lifts[k + 1])
					elseif k == 1 and f:Dot(n) > 0.2 * f.Magnitude then
						p = pts[1] - v * (sa / f:Dot(n))
					end
					if (p - pts[1]).Magnitude > 40 then
						return pts, lifts
					end
					local out, outLifts = { p }, { down }
					for j = k + 1, #pts do
						table.insert(out, pts[j])
						table.insert(outLifts, lifts[j])
					end
					return out, outLifts
				end
			end
			return pts, lifts
		end
		if joins.startAt and joins.start then
			poly, lift = meet(poly, lift, joins.startAt, joins.start)
		end
		if joins.finishAt and joins.finish then
			local back, backLifts = {}, {}
			for k = #poly, 1, -1 do
				table.insert(back, poly[k])
				table.insert(backLifts, lift[k])
			end
			back, backLifts = meet(back, backLifts, joins.finishAt, -joins.finish)
			poly, lift = table.create(#back), table.create(#back)
			for k = #back, 1, -1 do
				table.insert(poly, back[k])
				table.insert(lift, backLifts[k])
			end
		end
	end
	-- The line without the points where it runs straight to within 0.05, or bt.tol (strip cuts, short connectors past a step),
	-- and how far each of its runs must reach down: the lift at its ends, or more where it now passes above a point
	-- it dropped.
	local line: { any }, downs: { number } = {}, {}
	do
		local tol: number, count = bt.tol or Tuning.STRAIGHTEN, #poly
		local pts: any, lifts: any = poly, lift
		if closed then
			-- open the loop at its sharpest corner, which stays
			local start: number, best: number = 1, -math.huge
			for i = 1, count do
				local d1: any, d2: any = poly[i] - poly[(i - 2) % count + 1], poly[i % count + 1] - poly[i]
				if d1.Magnitude > 1e-6 and d2.Magnitude > 1e-6 and -d1.Unit:Dot(d2.Unit) > best then
					start, best = i, -d1.Unit:Dot(d2.Unit)
				end
			end
			pts, lifts = table.create(count + 1), table.create(count + 1)
			for k = 0, count do
				local i = (start - 1 + k) % count + 1
				pts[k + 1], lifts[k + 1] = poly[i], lift[i]
			end
		end
		local n = #pts
		-- (how a banked road leans at each point, across the line: none is dropped where it leans on along the line by more
		-- than tol's worth over what stands there)
		local leans: { number }? = nil
		if Banking.active() then
			leans = table.create(n, 0)
			for k = 1, n do
				local v: any = pts[math.min(k + 1, n)] - pts[math.max(k - 1, 1)]
				if v.Magnitude > 1e-6 then
					(leans :: { number })[k] = slopeAt(pts[k], (frameFor(v.Unit)))
				end
			end
		end
		local across: number = math.max(math.abs(bt.lo), math.abs(bt.hi), 2)
		line[1] = pts[1]
		-- (a run no longer than a part may be, with room for its ends to reach past bends)
		local longest: number = math.max(MAX_PART - 4 * bt.width, MAX_PART / 2)
		local i = 1
		while i < n do
			local j: number, down: number = i + 1, math.max(lifts[i], lifts[i + 1])
			while j < n do
				local a: any, ab: any = pts[i], pts[j + 1] - pts[i]
				local len2: number = ab:Dot(ab)
				local reach: number, fits: boolean = math.max(lifts[i], lifts[j + 1]), len2 > 1e-8 and len2 <= longest * longest
				if leans and math.abs(leans[j + 1] - leans[i]) * across > 0.3 * tol then
					break
				end
				for k = i + 1, j do
					local p: any = pts[k]
					local q: any = a + ab * math.clamp((p - a):Dot(ab) / math.max(len2, 1e-8), 0, 1)
					local off: any = p - q
					if math.abs(off.Y) > tol or off.X * off.X + off.Z * off.Z > tol * tol then
						fits = false
						break
					end
					reach = math.max(reach, lifts[k] + q.Y - p.Y)
				end
				if not fits then
					break
				end
				j += 1
				down = reach
			end
			table.insert(line, pts[j])
			table.insert(downs, down)
			i = j
		end
		if closed then
			table.remove(line) -- back where it started
		end
	end
	local m, made = #line, 0
	local sx = if mirror then -1 else 1
	local turn = if mirror then CFrame.Angles(0, math.pi, 0) else CFrame.identity
	local runs = if closed then m else m - 1
	local dirs: { any } = table.create(runs)
	for i = 1, runs do
		local v: any = line[i % m + 1] - line[i]
		dirs[i] = if v.Magnitude > 1e-4 then v.Unit else false
	end
	local function flatOf(d: any): any
		return Vector3.new(d.X, 0, d.Z)
	end
	-- the plan turn at the joint between runs heading d1 then d2: tan of half of it (capped, as eachRun) and which way
	-- it goes (1 = toward the runs' right, r), or nil if either has no heading
	local function turnAt(d1: any, d2: any): (number?, number)
		if not (d1 and d2) then
			return nil, 0
		end
		local f1: any, f2: any = flatOf(d1), flatOf(d2)
		if f1.Magnitude < 1e-4 or f2.Magnitude < 1e-4 then
			return nil, 0
		end
		f1, f2 = f1.Unit, f2.Unit
		local c: number = math.clamp(f1:Dot(f2), -1, 1)
		return math.min(math.tan(math.acos(c) / 2), 4), if f1:Cross(f2).Y < 0 then 1 else -1
	end
	-- How far a strip spanning la..lb across the run (along r) reaches past a joint turning by tan t toward `side`: to
	-- the corner of whichever of its edges lies further round the outside of the turn (behind the joint: negative,
	-- for a strip wholly on the inside, like a sidewalk there).
	local function miterOf(t: number, side: number, la: number, lb: number): number
		return math.max(-side * la, -side * lb) * t
	end
	-- How far run `here` reaches past its joint with run `there` (along its own slope), for a strip spanning heights
	-- yLo..yHi (along its up direction) above the line. A box's end faces lean back with its slope, so two runs meet
	-- exactly at one height only: elsewhere one end pokes past the outer corner of a turn (a hair: fine), or, where the
	-- slope changes by more than the turn hides, both fall short of it and open a hole. So they meet half way up,
	-- unless that would open a hole above (a crest: meet at the top) or below (a dip: at the bottom), give or take a
	-- hole too fine to see. atEnd: the joint is at the end of `here`.
	local function reach(here: any, there: any, e: number, yLo: number, yHi: number, atEnd: boolean): number
		local dA: any, dB: any = if atEnd then here else there, if atEnd then there else here
		local sA: number, sB: number = dA.Y, dB.Y
		local c: number = math.clamp(flatOf(dA).Unit:Dot(flatOf(dB).Unit), -1, 1)
		local above: number = math.max(if sA > 0 then sA * c - sB else 0, if sB < 0 then sA - sB * c else 0)
		local below: number = math.max(if sB > 0 then sB * c - sA else 0, if sA < 0 then sB - sA * c else 0)
		local y = (yLo + yHi) / 2
		if above > 1e-6 then
			y = math.max(y, yHi - Tuning.JOINT_HOLE / above)
		elseif below > 1e-6 then
			y = math.min(y, yLo + Tuning.JOINT_HOLE / below)
		end
		local flat: number = math.max(flatOf(here).Magnitude, 0.2)
		return (if atEnd then e + y * here.Y else e - y * here.Y) / flat
	end
	-- Heights a hair apart (in steps of 0.005) so overlapping runs never lie in one plane: alternating along the line
	-- (as levelOf), unless a bend tighter than the strips are wide (a curb return) has runs further apart overlap
	-- too, when a run takes the lowest level none of the runs it overlaps has.
	local levels: { number } = table.create(runs, 0)
	do
		local lo: number, hi: number, top: number = math.huge, -math.huge, 0
		for _, s: any in bt.strips do
			local la: number, lb: number = sx * (s.lo or bt.lo), sx * (s.hi or bt.hi)
			lo, hi = math.min(lo, la, lb), math.max(hi, la, lb)
			local h: number = if s.yAxis == 1 then s.size.X elseif s.yAxis == 2 then s.size.Y else s.size.Z
			top = math.max(top, math.abs(s.y) + h / 2)
		end
		-- each run's footprint (plan corners), out to the furthest its strips' ends reach
		local feet: { any } = table.create(runs, false)
		for i = 1, runs do
			local d: any = dirs[i]
			if d and flatOf(d).Magnitude > 1e-4 then
				local f: any = flatOf(d).Unit
				local r: any = Vector3.new(-f.Z, 0, f.X)
				local t0: number?, side0: number = turnAt(if i > 1 then dirs[i - 1] elseif closed then dirs[runs] else nil, d)
				local t1: number?, side1: number = turnAt(d, if i < runs then dirs[i + 1] elseif closed then dirs[1] else nil)
				local slack: number = math.abs(d.Y) * top
				local a: any = flatOf(line[i]) - f * ((if t0 then miterOf(t0, side0, lo, hi) else 0) + slack)
				local b: any = flatOf(line[i % m + 1]) + f * ((if t1 then miterOf(t1, side1, lo, hi) else 0) + slack)
				feet[i] = { a + r * lo, b + r * lo, b + r * hi, a + r * hi }
			end
		end
		-- whether two footprints overlap by more than a hair (no axis of either separates them)
		local function overlap(A: any, B: any): boolean
			for _, P in { A, B } do
				for k = 1, 2 do
					local e: any = P[k + 1] - P[k]
					if e.Magnitude > 1e-6 then
						local n: any = Vector3.new(-e.Z, 0, e.X).Unit
						local a0: number, a1: number, b0: number, b1: number = math.huge, -math.huge, math.huge, -math.huge
						for _, p in A do
							a0, a1 = math.min(a0, p:Dot(n)), math.max(a1, p:Dot(n))
						end
						for _, p in B do
							b0, b1 = math.min(b0, p:Dot(n)), math.max(b1, p:Dot(n))
						end
						if math.min(a1, b1) - math.max(a0, b0) < 0.01 then
							return false
						end
					end
				end
			end
			return true
		end
		local REACH = 8
		for i = 1, runs do
			local taken: { [number]: boolean } = {}
			local function consider(j: number, next: boolean)
				if next or (feet[i] and feet[j] and overlap(feet[i], feet[j])) then
					taken[levels[j]] = true
				end
			end
			-- the runs before it within reach, the one next to it always
			for j = math.max(1, i - REACH), i - 1 do
				consider(j, j == i - 1)
			end
			-- round a loop, the first ones within reach too (the first is next to the last)
			if closed then
				for j = 1, math.min(i - 1, i + REACH - runs) do
					consider(j, i == runs and j == 1)
				end
			end
			local want: number = i % 2
			local level: number = if not taken[want] then want elseif not taken[1 - want] then 1 - want else 2
			while taken[level] do
				level += 1
			end
			levels[i] = level
		end
	end
	-- (the runs nearer an end carrying on from another road: see joins)
	local shift: { [number]: boolean } = {}
	if joins and not closed and (joins.followStart or joins.followFinish) then
		local along, total = table.create(m, 0), 0
		for k = 2, m do
			total += (line[k] - line[k - 1]).Magnitude
			along[k] = total
		end
		for i = 1, runs do
			local mid = (along[i] + along[i + 1]) / 2
			shift[i] = (joins.followStart == true and (joins.followFinish == true or not joins.flushFinish or mid <= total / 2))
				or (joins.followFinish == true and (not joins.flushStart or mid >= total / 2))
		end
	end
	-- Strips laid as triangles where the road climbs round a bend (see Emit.twistedJoints): a plain block across a
	-- straight template, at least as wide as it is deep, not under the road (a platform's lies in the road's slab), nor
	-- tiled but in grooved tiles (a sidewalk's); with bt.anyDepth, any plain block strip. Each one's joints that step:
	-- twists[s][k].
	local twists: { [any]: { [number]: boolean } }, fits: { [any]: { [number]: boolean } } = {}, {}
	if not bt.fixed or bt.anyDepth then
		for _, s: any in bt.strips do
			local lo: number, hi: number = s.lo or bt.lo, s.hi or bt.hi
			local h: number = if s.yAxis == 1 then s.size.X elseif s.yAxis == 2 then s.size.Y else s.size.Z
			local plain = plainBlock(s.base)
			for _, p: any in s.row or {} do
				plain = plain and p.axis == 3 and p.yAxis == 2 and p.rot == CFrame.identity and plainBlock(p.base)
			end
			if (bt.anyDepth or (not s.whole and hi - lo >= math.max(h, 1))) and (not s.tile or s.groove) and s.axis == 3
				and s.yAxis == 2 and s.rot == CFrame.identity and plain
			then
				local t = twistedJoints(dirs, closed, math.max(math.abs(lo), math.abs(hi)), if bt.rigid then nil else line)
				if next(t) then
					twists[s] = t
				end
			end
		end
	end
	local levelOfRun: { number } = table.create(runs, 0)
	for i = 1, runs do
		local step: number = bt.levelStep or 0.005
		levelOfRun[i] = levels[i] * step + (if shift[i] then math.max(0.3 * step, 0.0025) else 0) + (levelBase or 0)
	end
	-- A guardrail's open ends (bt.ends, see barrierTemplate: not where it carries on into another barrier or road, nor
	-- round a loop). A buried or flared end takes its rails' last cutStart / cutFinish studs along the line (past the
	-- pull back): as long as the end takes, sharing what the barrier has beyond a post's spacing (as the posts are stretched
	-- to fit, so at least one stands under the level rail between them), none where that's less than a stud. It flares
	-- only where the caller says there's room beside it (joins.flareStart / flareFinish: a road's own ends, see
	-- BuildGenerated), else it's buried: a median's, a ramp's or one by a junction would cross what's beside it.
	local ends: any = bt.ends
	local pull0: number = bt.pullBack or 0
	local openStart = not closed and not (joins and (joins.start or joins.flushStart))
	local openFinish = not closed and not (joins and (joins.finish or joins.flushFinish))
	-- (how far along the line each of its points is)
	local along: { number } = table.create(m, 0)
	for k = 2, m do
		along[k] = along[k - 1] + (line[k] - line[k - 1]).Magnitude
	end
	local length: number = along[m]
	-- (of strip s, pieces one after another as a deck's slabs are, those on run i: { piece, from, to (along the line) }, as long as they are in it, cut
	-- where the run ends; the first and the last are to go on to its joints: open, closing)
	local function piecesOn(s: any, i: number): { any }
		local from, to = along[i], along[i] + (line[i % m + 1] - line[i]).Magnitude
		local all = if closed then length + (line[1] - line[m]).Magnitude else length
		local every = all / math.max(1, math.round(all / bt.length))
		local cuts: { any } = {}
		for n = math.floor(from / every + 1e-6), math.floor(to / every - 1e-6) do
			for _, p: any in s.row do
				local x0 = math.max((n + p.from / bt.length) * every, from)
				local x1 = math.min((n + p.to / bt.length) * every, to)
				if x1 - x0 > 0.02 then
					table.insert(cuts, { p, x0, x1, open = false, closing = false })
				end
			end
		end
		if #cuts > 0 then
			cuts[1].open, cuts[#cuts].closing = cuts[1][2] < from + 0.35, cuts[#cuts][3] > to - 0.35
		end
		return cuts
	end
	local cutStart, cutFinish = 0, 0
	local kindStart: string?, kindFinish: string? = ends and ends.kind, ends and ends.kind
	-- (how far a post, and all that stands at it, reaches back and on along the line: they're left out together)
	local postBack, postFront = 0, 0
	if ends and ends.cut > 0 and not closed then
		-- (the posts' spacing as the repeats below stretch it, a whole number of them fitting)
		local total0 = 0
		for k = 2, #poly do
			total0 += (poly[k] - poly[k - 1]).Magnitude
		end
		local keep = 0
		for _, rp: any in bt.repeats do
			if rp.post then
				postBack, postFront = math.max(postBack, rp.back), math.max(postFront, rp.front)
				keep = math.max(keep, total0 / math.max(1, math.round(total0 / rp.spacing)))
			end
		end
		-- (a hair over, so a post right by where an end begins isn't left out by a rounding)
		keep += postBack + postFront + 0.1
		local room = math.max(length - 2 * pull0 - keep, 0)
		local each = math.min(ends.cut, if openStart and openFinish then room / 2 else room)
		if each >= 1 then
			cutStart, cutFinish = if openStart then each else 0, if openFinish then each else 0
		end
		if ends.kind == "Flared" then
			kindStart = if joins and joins.flareStart then "Flared" else "Buried"
			kindFinish = if joins and joins.flareFinish then "Flared" else "Buried"
		end
	end
	-- (the point `x` studs along the line, and the run it's on)
	local function pointAt(x: number): (any, number)
		for k = 1, runs do
			if x <= along[k + 1] or k == runs then
				local len = along[k + 1] - along[k]
				return line[k]:Lerp(line[k + 1], if len > 1e-9 then math.clamp((x - along[k]) / len, 0, 1) else 0), k
			end
		end
		return line[m], runs
	end
	-- The treatment `kind` of the open end at the line's first point (or its last: atFinish), its rails cut back by cut
	-- (see cutStart): an end post just past it with a marker board on it facing out, its stripes sloping down toward the
	-- road; each rail rounded off (a box rail by an upright cylinder, a round one by a ball); or each rail, over the cut,
	-- through the line's points there, sloping from where it was cut down into the road (no lower than ends.floor) or
	-- bending ends.flare away from the road, in a piece a run a hair thinner than the rail (alternately two hairs, and
	-- two more for each rail before it: rails one above another meet low down), so none of their faces lie in one plane
	-- where they overlap. Returns the parts made.
	local function emitEnd(atFinish: boolean, kind: string, cut: number): number
		local run = if atFinish then runs else 1
		local d: any = dirs[run]
		if not d then
			return 0
		end
		local count = 0
		local r: any, u: any = leanFrame(d, if atFinish then line[m] else line[1])
		local level: number = levelOfRun[run]
		local inward: number = level + (bt.inset or 0)
		local out: any = if atFinish then d else -d
		local E: any = (if atFinish then line[m] else line[1]) - out * pull0
		if kind == "Marker" then
			local flatOut = Vector3.new(out.X, 0, out.Z)
			local flatR = Vector3.new(r.X, 0, r.Z)
			if flatOut.Magnitude < 1e-4 or flatR.Magnitude < 1e-4 then
				return 0
			end
			flatOut, flatR = flatOut.Unit, flatR.Unit
			-- (standing up out of a banked road square to it)
			local stand: any = Vector3.yAxis
			local lean = slopeAt(E, flatR)
			if lean ~= 0 then
				stand = Vector3.new(-lean * flatR.X, 1, -lean * flatR.Z).Unit
				flatR = Vector3.new(flatR.X, lean, flatR.Z).Unit
			end
			local down: number = math.max((if atFinish then lift[#lift] else lift[1]) or 0, 0)
			local post: any = ends.post:Clone()
			local pw: number = post.Size.X
			post.Size = Vector3.new(pw, ends.postTop + ends.sink + down, pw)
			local foot: any = E + flatOut * 0.25
			local at: any = foot + flatR * (sx * (ends.postX - inward)) + stand * ((ends.postTop - ends.sink - down) / 2)
			post.CFrame = CFrame.lookAt(at, at + flatOut, stand)
			post.Parent = parent
			local board: any = ends.board:Clone()
			local mid: any = foot + flatOut * (pw / 2 + 0.06) + flatR * (sx * (ends.boardX - inward))
				+ stand * (ends.boardBottom + board.Size.Y / 2)
			board.CFrame = CFrame.lookAt(mid, mid + flatOut, stand)
			-- (seen from the front, its right is the part's left: stripes falling to whichever side the road is on)
			local stripes: any = board:FindFirstChild("UIGradient", true)
			if stripes and (-sx * flatR):Dot(-board.CFrame.RightVector) > 0 then
				stripes.Rotation = -45
			end
			board.Parent = parent
			return 2
		end
		if kind == "Cap" then
			for _, s: any in bt.strips do
				if s.rail then
					local h: number = s.size.Y
					local w: number = if s.round then s.size.Z else s.size.X
					local mid: any = E + r * (sx * (s.x - inward)) + u * (s.y + level)
					local c: any = (if s.round then ends.ball else ends.cap):Clone()
					-- (a hair over the rail, top and bottom, so neither end lies in its top or bottom)
					if s.round then
						c.Size = Vector3.one * (h + 0.02)
						c.CFrame = CFrame.new(mid)
					else
						c.Size = Vector3.new(h + 0.02, w + 0.3, w + 0.3)
						c.CFrame = CFrame.fromMatrix(mid, u, r)
					end
					c.Parent = parent
					count += 1
				end
			end
			return count
		end
		if cut <= 0 then
			return 0
		end
		-- (the stretch it takes, by distance along the line: its points there, from the end in)
		local x0 = if atFinish then length - pull0 - cut else pull0
		local x1 = x0 + cut
		local xs = { x0 }
		for k = 2, m - 1 do
			if along[k] > x0 + 1e-6 and along[k] < x1 - 1e-6 then
				table.insert(xs, along[k])
			end
		end
		table.insert(xs, x1)
		local nth = 0
		for _, s: any in bt.strips do
			if s.rail then
				nth += 1
				local h: number = s.size.Y
				local w: number = if s.round then s.size.Z else s.size.X
				local low: number = math.max(-h / 2 + 0.02, ends.floor + h / 2)
				for j = 1, #xs - 1 do
					local xa, xb = xs[j], xs[j + 1]
					local pa: any, pb: any = pointAt(xa), pointAt(xb)
					local _, k = pointAt((xa + xb) / 2)
					local rr: any, uu: any = leanFrame(dirs[k] or d, (pa + pb) / 2)
					local lv: number = levelOfRun[k]
					local inw: number = lv + (bt.inset or 0)
					-- (how far from the end, 0, to the cut, 1)
					local function at(p: any, x: number): any
						local f = math.clamp((if atFinish then x1 - x else x - x0) / cut, 0, 1)
						local across = s.x - inw + (if kind == "Flared" then (1 - f) * ends.flare else 0)
						local up = lv + (if kind == "Buried" then low + (s.y - low) * f else s.y)
						return p + rr * (sx * across) + uu * up
					end
					local A: any, B: any = at(pa, xa), at(pb, xb)
					local v: any = B - A
					if v.Magnitude > 1e-3 then
						local look: any = v.Unit
						-- (reaching a little on into the rail toward the cut, closing the joint with what it bends from)
						local into: any = if atFinish then -look else look
						local reach: number = if s.round then 0 else w / 4
						local mid: any = (A + B) / 2 + into * (reach / 2)
						local cf: any = if kind == "Buried"
							then CFrame.fromMatrix(mid, rr, (-look):Cross(rr), -look)
							else CFrame.fromMatrix(mid, uu:Cross(-look), uu, -look)
						local thin: number = 0.006 + 0.004 * (j % 2) + 0.008 * (nth - 1)
						local size: any = withLength(s.size, s.axis, v.Magnitude + reach)
						local piece: any = s.base:Clone()
						piece.Size = if s.axis == 1
							then Vector3.new(size.X, size.Y - thin, size.Z - thin)
							else Vector3.new(size.X - thin, size.Y - thin, size.Z)
						piece.CFrame = cf * turn * s.rot
						piece.Parent = parent
						count += 1
					end
				end
			end
		end
		return count
	end
	-- (bt.anyDepth: each strip's runs' ends, for the joint wedges after them: faces[s][i] = { first, last = a run laid as
	-- triangles' ends, downFirst, downLast = the way down each end, depth })
	local faces: { [any]: { [number]: any } } = {}
	-- the way down square below triangle a, b, c (as a wedge laid on it reaches down)
	local function downOf(a: any, b: any, c: any): any
		local n: any = (b - a):Cross(c - a)
		n = if n.Magnitude > 1e-9 then n.Unit else -Vector3.yAxis
		return if n.Y > 0 then -n else n
	end
	for i = 1, runs do
		local d: any = dirs[i]
		if d then
			-- the runs either side (at an open end, the barrier it joins in another model, if any)
			local before: any = if i > 1 then dirs[i - 1] elseif closed then dirs[runs] else joins and joins.start
			local after: any = if i < runs then dirs[i + 1] elseif closed then dirs[1] else joins and joins.finish
			local t0: number?, side0: number = turnAt(before, d)
			local t1: number?, side1: number = turnAt(d, after)
			-- (leaning with a banked road; wide: how much wider it lies along the lean than in plan)
			local r: any, u: any, wide: number = leanFrame(d, (line[i] + line[i % m + 1]) / 2)
			if bt.rigid then
				wide = 1
			end
			-- (then: how far out across it in plan a stud along r and one along u lie)
			local across: number, sway: number = 1, 0
			if Banking.active() and math.abs(r.Y) > 1e-6 then
				local level: any = frameFor(d)
				across, sway = wide * r:Dot(level), u:Dot(level)
			end
			local down: number = downs[i]
			-- overlapping runs sit a hair apart, up and in toward the road (bt.fixed: a hair wider each side instead), so
			-- neither their tops nor (where they meet at a vertical bend) their sides ever z-fight; the whole barrier also
			-- stands bt.inset in from its line
			-- (a run nearer an end carrying on from another road: a fraction of a step more, at least 0.0025 studs, enough not
			-- to flicker: off every level of that road's strips, and of a platform's edge strips, half a step off its own)
			local level = levelOfRun[i]
			local inward: number = (if bt.fixed then 0 else level) + (bt.inset or 0)
			local grow: number = if bt.fixed then levels[i] * (bt.levelStep or 0.005) / 2 else 0
			-- an open end (no join) stops short of the end of what it stands on
			local pull: number = bt.pullBack or 0
			local prevRun: number? = if i > 1 then i - 1 elseif closed then runs else nil
			local nextRun: number? = if i < runs then i + 1 elseif closed then 1 else nil
			for _, s: any in bt.strips do
				local extra: number = if s.thicken then down else 0
				local h: number = if s.yAxis == 1 then s.size.X elseif s.yAxis == 2 then s.size.Y else s.size.Z
				local tw = twists[s]
				-- (laid as triangles where either of its joints steps, and, on a banked road, they fit: see Emit.fitsTwisted)
				local function twisted(j: number): boolean
					local e = if j < runs then j + 1 elseif closed then 1 else nil
					if not (tw ~= nil and (tw[j] == true or (e ~= nil and tw[e] == true))) then
						return false
					end
					if not Banking.active() then
						return true
					end
					fits[s] = fits[s] or {}
					if fits[s][j] == nil then
						local prev = if j > 1 then dirs[j - 1] elseif closed then dirs[runs] else nil
						fits[s][j] = dirs[j] ~= false and fitsTwisted(line[j], line[j % m + 1], dirs[j], prev or nil,
							if e then dirs[e] or nil else nil, sx * (s.lo or bt.lo), sx * (s.hi or bt.hi))
					end
					return fits[s][j]
				end
				if twisted(i) then
					-- its top between the cross-sections at its ends, each along the bisector with the run beyond (square at an
					-- open end, pulled back as a box's is), level across: shared with a run beyond laid as triangles too, at the
					-- higher of their levels (and in toward the road by as much as that is); one meeting a box ends on the
					-- bisector at its own, the box reaching past it as boxes do
					local function section(p: any, other: number?, otherDir: any?): (any, any)
						local lv = levelOfRun[i]
						if other and dirs[other] and twisted(other) then
							lv = math.max(lv, levelOfRun[other])
						end
						-- (bt.fixed: where it lies, half that wider each side instead, as a box)
						local inw = (if bt.fixed then 0 else lv) + (bt.inset or 0)
						local wider = if bt.fixed then lv / 2 else 0
						local up = s.y + h / 2 + lv
						return sectionPoint(p, d, otherDir, sx * ((s.lo or bt.lo) - inw - wider), up),
							sectionPoint(p, d, otherDir, sx * ((s.hi or bt.hi) - inw + wider), up)
					end
					local pA: any, pB: any = line[i], line[i % m + 1]
					if before == nil and not (i == 1 and joins and joins.flushStart) then
						pA += d * pull
					end
					if after == nil and not (i == runs and joins and joins.flushFinish) then
						pB -= d * pull
					end
					local a0, a1 = section(pA, if before then prevRun else nil, before or nil)
					local b0, b1 = section(pB, if after then nextRun else nil, after or nil)
					local len: number = math.max((pB - pA):Dot(d), 0.05)
					local pieces: number = if s.tile then math.max(1, math.round(len / bt.length)) else 1
					local wedge = wedgeOf(s.base)
					local row = if s.row then piecesOn(s, i) else nil
					if bt.anyDepth and pieces == 1 and not s.shrink and (not row or (#row > 0 and row[1].open and row[#row].closing)) then
						-- (its ends and the way down each of the triangles holding them, for the joint wedges)
						local split = twistedSplit(a0, a1, b1, b0, true)
						faces[s] = faces[s] or {}
						faces[s][i] = {
							first = { a0, a1 }, last = { b0, b1 }, depth = h + extra,
							downFirst = downOf(a0, a1, if split then b1 else b0),
							downLast = downOf(if split then a0 else a1, b1, b0),
						}
					end
					if row then
						local whole = (line[i % m + 1] - line[i]).Magnitude
						for _, cut in row do
							local p: any = cut[1]
							local f0 = if cut.open then 0 else (cut[2] - along[i]) / whole
							local f1 = if cut.closing then 1 else (cut[3] - along[i]) / whole
							made += emitTwisted(parent, wedgeOf(p.base), a0:Lerp(b0, f0), a1:Lerp(b1, f0), a1:Lerp(b1, f1), a0:Lerp(b0, f1),
								p.size.Y + extra, p.base.Name, bt.anyDepth)
						end
						continue
					end
					for k = 0, pieces - 1 do
						-- (grooved tiles: a groove apart; a strip a hair short of each end of the run: its shrink)
						local c0 = if k > 0 then (s.groove or 0) / 2 else s.shrink or 0
						local c1 = if k < pieces - 1 then (s.groove or 0) / 2 else s.shrink or 0
						local f0, f1 = (len * k / pieces + c0) / len, (len * (k + 1) / pieces - c1) / len
						if f1 - f0 > 1e-4 then
							made += emitTwisted(parent, wedge, a0:Lerp(b0, f0), a1:Lerp(b1, f0), a1:Lerp(b1, f1), a0:Lerp(b0, f1),
								h + extra, s.base.Name, bt.anyDepth)
						end
					end
					continue
				end
				-- the strip's span across the run, toward r
				local la: number = sx * ((s.lo or bt.lo) - inward - grow)
				local lb: number = sx * ((s.hi or bt.hi) - inward + grow)
				-- (leaning, its sides lie further out at its bottom or its top than by its line: as far as they go, so no slot
				-- opens between two runs at either)
				local ma: number, mb: number = la, lb
				if sway ~= 0 then
					local low, high = (s.y + level - h / 2 - extra) * sway, (s.y + level + h / 2) * sway
					ma = math.min(la, lb) * across + math.min(low, high)
					mb = math.max(la, lb) * across + math.max(low, high)
				end
				local e0: number? = if t0 then miterOf(t0, side0, ma, mb) else nil
				local e1: number? = if t1 then miterOf(t1, side1, ma, mb) else nil
				-- both runs at a joint must aim at the same height: the strip's span above the line (not its reach down),
				-- or all of it for a strip lying wholly under the road (a platform: its bottom must close at a dip too)
				local yHi: number = s.y + h / 2
				local yLo: number = if s.whole then s.y - h / 2 else math.min(math.max(s.y - h / 2, 0), yHi)
				-- (bt.overreach: further on at a joint, hidden in the next run, so its end doesn't lie in another strip's
				-- along the same line)
				local over: number = bt.overreach or 0
				-- (bt.anyDepth: by a run laid as triangles, whose end lies along the bisector at the strip's top, at its top
				-- too, so the two ends meet there; below, see the joint wedges)
				local topBefore = bt.anyDepth and prevRun ~= nil and twisted(prevRun)
				local topAfter = bt.anyDepth and nextRun ~= nil and twisted(nextRun)
				local a: any = line[i]
					- d * (if e0 then capReach(reach(d, before, e0, if topBefore then yHi else yLo, yHi, false), d) + over else 0)
				local b: any = line[i % m + 1]
					+ d * (if e1 then capReach(reach(d, after, e1, if topAfter then yHi else yLo, yHi, true), d) + over else 0)
				if before == nil and not (i == 1 and joins and joins.flushStart) then
					a += d * pull
				end
				if after == nil and not (i == runs and joins and joins.flushFinish) then
					b -= d * pull
				end
				-- (a rail where a buried or flared end takes over: none on a run wholly within it, cut where it begins on
				-- the run it begins on, see emitEnd)
				if s.rail and (cutStart > 0 or cutFinish > 0) then
					local first, last = pull0 + cutStart, length - pull0 - cutFinish
					if (cutStart > 0 and along[i + 1] <= first) or (cutFinish > 0 and along[i] >= last) then
						continue
					end
					if cutStart > 0 and along[i] < first then
						a = line[i] + d * (first - along[i])
					end
					if cutFinish > 0 and along[i + 1] > last then
						b = line[i] + d * (last - along[i])
					end
				end
				local len: number = math.max((b - a):Dot(d), 0.05)
				local pieces: number = if s.tile then math.max(1, math.round(len / bt.length)) else 1
				local pieceLen: number = len / pieces
				local side: any = r * (sx * (s.x - inward) * wide) + u * (s.y + level - extra / 2)
				local function sized(l: number)
					s.base.Size = withLength(if extra > 0 then withLength(s.size, s.yAxis, h + extra) else s.size, s.axis, l)
					if grow > 0 then
						-- (a fixed template's strips lie across x)
						s.base.Size += Vector3.new(2 * grow, 0, 0)
					end
					if wide ~= 1 and s.axis == 3 and s.yAxis == 2 and s.rot == CFrame.identity then
						s.base.Size *= Vector3.new(wide, 1, 1)
					end
				end
				if s.row then
					local from, to = along[i], along[i] + (line[i % m + 1] - line[i]).Magnitude
					for _, cut in piecesOn(s, i) do
						local p: any = cut[1]
						local x0 = if cut.open then from - (line[i] - a):Dot(d) else cut[2]
						local x1 = if cut.closing then to + (b - line[i % m + 1]):Dot(d) else cut[3]
						local c: any = p.base:Clone()
						c.Size = withLength(p.size, p.axis, math.max(x1 - x0, 0.05)) + Vector3.new(2 * grow, 0, 0)
						c.CFrame = CFrame.fromMatrix(line[i] + d * ((x0 + x1) / 2 - from) + r * (sx * (p.x - inward) * wide) + u * (p.y + level), r, u, -d)
							* turn * p.rot
						c.Parent = parent
						made += 1
					end
					continue
				end
				if s.groove or s.shrink then
					-- (a groove between its tiles: a sidewalk's joints; or a hair short of each end of the run, so its end faces
					-- never lie in another strip's)
					for k = 0, pieces - 1 do
						local c0 = if k > 0 then (s.groove or 0) / 2 else s.shrink or 0
						local c1 = if k < pieces - 1 then (s.groove or 0) / 2 else s.shrink or 0
						local l = math.max(pieceLen - c0 - c1, 0.05)
						sized(l)
						local c: any = s.base:Clone()
						c.CFrame = CFrame.fromMatrix(a + d * (pieceLen * k + c0 + l / 2) + side, r, u, -d) * turn * s.rot
						c.Parent = parent
					end
				else
					sized(pieceLen)
					for k = 0, pieces - 1 do
						local c: any = s.base:Clone()
						c.CFrame = CFrame.fromMatrix(a + d * (pieceLen * (k + 0.5)) + side, r, u, -d) * turn * s.rot
						c.Parent = parent
					end
				end
				made += pieces
				if bt.anyDepth and twists[s] then
					-- (its ends, square to the run, run straight down it, for the joint wedges)
					faces[s] = faces[s] or {}
					faces[s][i] = { depth = h + extra, downFirst = -u, downLast = -u }
				end
			end
		end
	end
	-- The joint wedges: where two runs of a strip laid as triangles, or one and a box (bt.anyDepth), meet (their tops along
	-- the same line, level across, see topBefore), each piece's end is square below its own top, so below that line the two
	-- lean apart wherever the one beyond leans on further than the one before it: a wedge fills between them there, its
	-- edges along that line and the two ends' bottom edges (all of it hidden between them but its bottom, which carries the
	-- one before's on to the one beyond's), so nothing opens up below the joint, nor sticks out beside it.
	for _, s: any in (if bt.anyDepth then bt.strips else {}) do
		local list = faces[s]
		for i = 1, (if list then runs else 0) do
			local j: number? = if i < runs then i + 1 elseif closed then 1 else nil
			local A, B = list[i], j and list[j]
			if not (A and B and (A.last or B.first) and dirs[i]) then
				continue
			end
			local edge = A.last or B.first
			local e0, along = edge[1], edge[2] - edge[1]
			local length = along.Magnitude
			local depth = math.max(A.depth, B.depth)
			if length < 1e-3 or depth < 1e-3 then
				continue
			end
			along /= length
			-- (each end's way down, square to the line they share, and the way on from it)
			local function square(v: any): any?
				local w = v - along * v:Dot(along)
				return if w.Magnitude > 1e-6 then w.Unit else nil
			end
			local nA, nB = square(A.downLast), square(B.downFirst)
			local on = Vector3.new(-along.Z, 0, along.X)
			if on:Dot(flatOf(dirs[i])) < 0 then
				on = -on
			end
			if not (nA and nB) or depth * (nB - nA):Dot(on) <= Tuning.JOINT_HOLE or nA:Dot(nB) < 0.5 then
				continue
			end
			local wedge = wedgeOf(s.base)
			local P, Q = e0 + nA * depth, e0 + nB * depth
			local c = nA:Dot(nB)
			if depth * (1 / c - 1) <= Tuning.JOINT_HOLE then
				-- (one wedge, square to the end before's bottom edge: its far corner a hair beyond the other's)
				made += emitPrism(parent, wedge, P, e0, e0 + nB * (depth / c), along, length, s.base.Name)
			else
				local F = P:Lerp(Q, 0.5)
				made += emitPrism(parent, wedge, F, e0, P, along, length, s.base.Name)
					+ emitPrism(parent, wedge, F, e0, Q, along, length, s.base.Name)
			end
		end
	end
	if ends and ends.kind ~= "None" then
		if openStart then
			made += emitEnd(false, kindStart :: string, cutStart)
		end
		if openFinish then
			made += emitEnd(true, kindFinish :: string, cutFinish)
		end
	end
	if #bt.repeats == 0 then
		return made
	end

	local pts: { any } = table.clone(poly)
	if closed then
		table.insert(pts, poly[1])
	end
	local n = #pts
	local csum: { number } = table.create(n, 0)
	for i = 2, n do
		csum[i] = csum[i - 1] + (pts[i] - pts[i - 1]).Magnitude
	end
	local total = csum[n]
	-- plan heading of the run at index i (or the nearest run that has one)
	local function heading(i: number): any
		for j = 0, n do
			for _, k in { i - j, i + j } do
				if k >= 1 and k < n then
					local f = Vector3.new(pts[k + 1].X - pts[k].X, 0, pts[k + 1].Z - pts[k].Z)
					if f.Magnitude > 1e-4 then
						return f.Unit
					end
				end
			end
		end
		return -Vector3.zAxis
	end
	for _, rp: any in bt.repeats do
		-- stretch the spacing slightly so a whole number of repeats fits
		local spacing: number, phase: number = rp.spacing, rp.phase
		-- (one of a model's several posts as far apart from each other: by themselves, where the model's length would have them much nearer to each other, or
		-- further)
		if (rp.inner or rp.follows) and math.abs(total / (math.max(1, math.round(total / spacing)) * spacing) - 1) > 0.08 then
			if rp.follows then
				continue
			end
			spacing /= rp.inner
			phase %= spacing
		end
		local count: number = math.max(1, math.round(total / spacing))
		local scale: number = total / (count * spacing)
		local i = 1
		-- (what's to stand at its very ends as well, wholly on it: one more)
		local ends = rp.ends and not closed
		-- (one that takes up most of its spacing, a panel say, may reach past them by as much as they're pushed together, up to a tenth of that: or there'd
		-- be a hole)
		local over = if rp.back + rp.front > 0.5 * spacing and scale < 1 then math.min(1 - scale, 0.1) * spacing + 0.01 else 0.01
		-- (a panel goes with its spacing on a short run, longer or shorter: there'd be a hole beside it, or no room for it)
		local back: number, front: number, long: number? = rp.back, rp.front, nil
		if rp.fits and back + front > 0.5 * spacing and math.abs(scale - 1) > 0.05 then
			back, front, long = back * scale, front * scale, (back + front) * scale
		end
		-- (and one that sticks out of its template by a little of it, an arch's foot say, by as much as there)
		over = if rp.out and rp.out <= 0.15 * (rp.back + rp.front) then math.max(over, rp.out + 0.01) else over
		for k = 0, if ends then count else count - 1 do
			local s = (phase + k * spacing) * scale
			s = if ends then math.clamp(s, back, math.max(total - front, back)) else s
			-- (a post, or what stands at one, under where a buried or flared end slopes or bends away: left out)
			local cleared = rp.post
				and ((cutStart > 0 and s - postBack < pull0 + cutStart) or (cutFinish > 0 and s + postFront > total - pull0 - cutFinish))
			if not cleared and (closed or (s - back >= -over and s + front <= total + over)) then
				while i < n - 1 and csum[i + 1] < s do
					i += 1
				end
				local span: number = csum[i + 1] - csum[i]
				local p: any = pts[i]:Lerp(pts[i + 1], if span > 1e-9 then (s - csum[i]) / span else 0)
				local f: any = heading(i)
				-- a post reaches down by the step its run stands over, like a block
				local extra: number = if rp.thicken then math.max(lift[i] or 0, lift[i % #poly + 1] or 0) else 0
				-- (upright, or square to a banked road as it leans there)
				local right: any, stand: any = f:Cross(Vector3.yAxis), Vector3.yAxis
				local lean: number = slopeAt(p, right)
				if lean ~= 0 then
					right, stand = Vector3.new(right.X, lean, right.Z).Unit, Vector3.new(-lean * right.X, 1, -lean * right.Z).Unit
				end
				local cf: any = CFrame.fromMatrix(p, right, stand, -f)
					* CFrame.new(sx * (rp.x - (bt.inset or 0)), rp.y - extra / 2, 0)
					* turn
					* rp.rot
				local c: any = rp.base:Clone()
				if rp.isModel then
					c:PivotTo(cf)
				else
					if extra > 0 then
						c.Size += Vector3.new(0, extra, 0)
					end
					if long then
						c.Size = withLength(c.Size, rp.axis, long)
					end
					c.CFrame = cf
				end
				c.Parent = parent
				made += rp.partCount
			end
		end
	end
	return made
end

return {
	emitBarrier = emitBarrier,
}
