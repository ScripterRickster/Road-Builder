--[[
	Barrier: Barriers laid along a line (emitBarrier): concrete, guardrail or a custom model, stretched or tiled along
	each straight run.
]]

local Config = require(script.Parent.Config)
local CurveFit = require(script.Parent.CurveFit)
local Emit = require(script.Parent.Emit)

local MAX_PART = Config.MAX_PART
local frameFor = CurveFit.frameFor
local withLength = Emit.withLength
local wedgeOf = Emit.wedgeOf
local plainBlock = Emit.plainBlock
local twistedJoints = Emit.twistedJoints
local sectionPoint = Emit.sectionPoint
local emitTwisted = Emit.emitTwisted
local capReach = Emit.capReach
local Tuning = Config.Tuning

-- Sweeps barrier bt along poly, a line from offsetPath riding the road surface: each strip once per straight run
-- (tiled every bt.length if it tiles), blocks reaching down by the lift where the road steps, and repeats (posts,
-- nested models) every spacing along it, standing upright. bt is laid out with +x facing away from the road;
-- mirror turns it around for the left side; it stands bt.inset (optional) in toward the road from where the line puts
-- it (a barrier's outer side a level step in from the edge it lines up with, so the two never lie in one plane). Runs
-- overlapping at a bend take levels a hair apart (bt.levelStep, default 0.005): up, and in toward the road unless
-- bt.fixed (a strip spanning both sides of its line, or lined up with others' sides, keeps them where they are); and
-- bt.overreach (optional) runs each one on past a joint, so its ends don't lie in those of another strip on its line.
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
	-- The line without the points where it runs straight to within 0.05 (strip cuts, short connectors past a step),
	-- and how far each of its runs must reach down: the lift at its ends, or more where it now passes above a point
	-- it dropped.
	local line: { any }, downs: { number } = {}, {}
	do
		local tol, count = Tuning.STRAIGHTEN, #poly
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
	-- tiled but in grooved tiles (a sidewalk's). Each one's joints that step: twists[s][k].
	local twists: { [any]: { [number]: boolean } } = {}
	if not bt.fixed then
		for _, s: any in bt.strips do
			local lo: number, hi: number = s.lo or bt.lo, s.hi or bt.hi
			local h: number = if s.yAxis == 1 then s.size.X elseif s.yAxis == 2 then s.size.Y else s.size.Z
			if not s.whole and (not s.tile or s.groove) and s.axis == 3 and s.yAxis == 2 and s.rot == CFrame.identity
				and hi - lo >= math.max(h, 1) and plainBlock(s.base)
			then
				local t = twistedJoints(dirs, closed, math.max(math.abs(lo), math.abs(hi)))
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
	for i = 1, runs do
		local d: any = dirs[i]
		if d then
			-- the runs either side (at an open end, the barrier it joins in another model, if any)
			local before: any = if i > 1 then dirs[i - 1] elseif closed then dirs[runs] else joins and joins.start
			local after: any = if i < runs then dirs[i + 1] elseif closed then dirs[1] else joins and joins.finish
			local t0: number?, side0: number = turnAt(before, d)
			local t1: number?, side1: number = turnAt(d, after)
			local r: any, u: any = frameFor(d)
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
				-- (laid as triangles where either of its joints steps)
				local function twisted(j: number): boolean
					local e = if j < runs then j + 1 elseif closed then 1 else nil
					return tw ~= nil and (tw[j] == true or (e ~= nil and tw[e] == true))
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
						local inw = lv + (bt.inset or 0)
						local up = s.y + h / 2 + lv
						return sectionPoint(p, d, otherDir, sx * ((s.lo or bt.lo) - inw), up),
							sectionPoint(p, d, otherDir, sx * ((s.hi or bt.hi) - inw), up)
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
					for k = 0, pieces - 1 do
						-- (grooved tiles: a groove apart; a strip a hair short of each end of the run: its shrink)
						local c0 = if k > 0 then (s.groove or 0) / 2 else s.shrink or 0
						local c1 = if k < pieces - 1 then (s.groove or 0) / 2 else s.shrink or 0
						local f0, f1 = (len * k / pieces + c0) / len, (len * (k + 1) / pieces - c1) / len
						if f1 - f0 > 1e-4 then
							made += emitTwisted(parent, wedge, a0:Lerp(b0, f0), a1:Lerp(b1, f0), a1:Lerp(b1, f1), a0:Lerp(b0, f1),
								h + extra, s.base.Name)
						end
					end
					continue
				end
				-- the strip's span across the run, toward r
				local la: number = sx * ((s.lo or bt.lo) - inward - grow)
				local lb: number = sx * ((s.hi or bt.hi) - inward + grow)
				local e0: number? = if t0 then miterOf(t0, side0, la, lb) else nil
				local e1: number? = if t1 then miterOf(t1, side1, la, lb) else nil
				-- both runs at a joint must aim at the same height: the strip's span above the line (not its reach down),
				-- or all of it for a strip lying wholly under the road (a platform: its bottom must close at a dip too)
				local yHi: number = s.y + h / 2
				local yLo: number = if s.whole then s.y - h / 2 else math.min(math.max(s.y - h / 2, 0), yHi)
				-- (bt.overreach: further on at a joint, hidden in the next run, so its end doesn't lie in another strip's
				-- along the same line)
				local over: number = bt.overreach or 0
				local a: any = line[i] - d * (if e0 then capReach(reach(d, before, e0, yLo, yHi, false), d) + over else 0)
				local b: any = line[i % m + 1] + d * (if e1 then capReach(reach(d, after, e1, yLo, yHi, true), d) + over else 0)
				if before == nil and not (i == 1 and joins and joins.flushStart) then
					a += d * pull
				end
				if after == nil and not (i == runs and joins and joins.flushFinish) then
					b -= d * pull
				end
				local len: number = math.max((b - a):Dot(d), 0.05)
				local pieces: number = if s.tile then math.max(1, math.round(len / bt.length)) else 1
				local pieceLen: number = len / pieces
				local side: any = r * (sx * (s.x - inward)) + u * (s.y + level - extra / 2)
				local function sized(l: number)
					s.base.Size = withLength(if extra > 0 then withLength(s.size, s.yAxis, h + extra) else s.size, s.axis, l)
					if grow > 0 then
						-- (a fixed template's strips lie across x)
						s.base.Size += Vector3.new(2 * grow, 0, 0)
					end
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
			end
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
		local count: number = math.max(1, math.round(total / rp.spacing))
		local scale: number = total / (count * rp.spacing)
		local i = 1
		for k = 0, count - 1 do
			local s = (rp.phase + k * rp.spacing) * scale
			if closed or (s - rp.back >= -0.01 and s + rp.front <= total + 0.01) then
				while i < n - 1 and csum[i + 1] < s do
					i += 1
				end
				local span: number = csum[i + 1] - csum[i]
				local p: any = pts[i]:Lerp(pts[i + 1], if span > 1e-9 then (s - csum[i]) / span else 0)
				local f: any = heading(i)
				-- a post reaches down by the step its run stands over, like a block
				local extra: number = if rp.thicken then math.max(lift[i] or 0, lift[i % #poly + 1] or 0) else 0
				local cf: any = CFrame.fromMatrix(p, f:Cross(Vector3.yAxis), Vector3.yAxis, -f)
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
