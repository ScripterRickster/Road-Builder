--[[
	JunctionLegs: A Generated road where others stop at it or cross it: its legs either side of each junction, where its crosswalks and stop lines lie on them,
	and what that opens in its edges, lines, sidewalks and median (laid by buildJoined).
]]

local Config = require(script.Parent.Config)
local Lanes = require(script.Parent.Lanes)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)
local Stretches = require(script.Parent.Stretches)

local S = Config.S
local edgeLineAt = Lanes.edgeLineAt
local shoulderSpan = Lanes.shoulderSpan
local flatUnit = RoadContext.flatUnit
local roadPoint = RoadContext.roadPoint
local Plan2 = PlanGeometry.Plan2
local curbLine = Stretches.curbLine
local cornerWalk = Stretches.cornerWalk
local Tuning = Config.Tuning
local junctionPath = Plan2.junctionPath

local JunctionLegs = {}

-- Road ctx's legs at the junctions where it's the major road (joins.mouths, see roadJoins), in the order they lie along it: { aps, lo, hi (where its marks
-- before and after it begin), cw, stop, ... }; what they open in it goes to own.add, one range after another (see buildJoined's `all`). own: what buildJoined
-- has worked out of the road by then, by its names there. Then what tells where on it something by a junction lies, for the marks on them and the lines through.
function JunctionLegs.lay(ctx: any, src: any, joins: any, stats: any, own: any): ({ any }, any, any, any, any, any, any)
	local total, closed, endLayout, sideLineW = own.total, own.closed, own.endLayout, own.sideLineW
	local rise, riseRamp, cwDepth, stopDepth = own.rise, own.riseRamp, own.cwDepth, own.stopDepth
	local add, shiftedMouths, bikeFields = own.add, own.shiftedMouths, own.bikeFields
	local marksReach, reachPast, wantCrosswalk = own.marksReach, own.reachPast, own.wantCrosswalk
	local function unwrap(s: number, near: number): number
		return if closed then near + ((s - near + total / 2) % total - total / 2) else s
	end
	-- Where marks laid through s on this road's centreline reach l across it, as a distance along it: a junction leg's
	-- marks lie straight across the road as it lies at the leg's end ref (see acrossAt), so round a bend in it they reach
	-- the lines along it further along or back than s, the further the more it bends between ref and s.
	local function laidAt(s: number, l: number, ref: number): number
		if math.abs(l) < 1e-6 or math.abs(s - ref) < 1e-6 then
			return s
		end
		local p = roadPoint(ctx, s)
		local _, sgRef = roadPoint(ctx, ref)
		local r = Vector3.new(sgRef.r.X, 0, sgRef.r.Z)
		if r.Magnitude < 1e-6 then
			return s
		end
		local at = unwrap(ctx.hp.project(p + r.Unit * l).s, s)
		return if math.abs(at - s) < 1e-3 then s else at
	end
	-- Distance along this road of plan point q, by approach ap's major road (this one, or where it meets itself a stretch
	-- of it standing in for the pass carrying on, off its start: see roadJoins), near that junction.
	local function alongMajor(ap: any, q: any): number
		local J = ap.major
		local off = J.off or 0
		local near = ap.sJ + off
		Config.rest()
		return unwrap(J.hp.project(q).s + off, if closed then near % total else near)
	end
	-- Crosswalk Path Follow Intersection, where this road is the major one: its marks either side of a junction lie along
	-- the edge of the way in at that end (ap's road, coming in along ap.dIn), at a slant across this road where that runs
	-- across it (sg: this road's frame there): studs further along per stud right (none where it runs nearly along it,
	-- within 15 degrees or so: nil from wayIn, 0 from legSlant).
	local function wayIn(ap: any, sg: any): number?
		local d = flatUnit(ap.dIn)
		local across = d:Dot(flatUnit(sg.r))
		if math.abs(across) < 0.25 then
			return nil
		end
		return d:Dot(flatUnit(sg.d)) / across
	end
	local function legSlant(ap: any, sg: any): number
		return wayIn(ap, sg) or 0
	end
	-- (whether the road running through junction j widens into added turn lanes there for its traffic moving dir)
	local function widensAt(j: any, dir: number): boolean
		local mb = (j.majorBay or {})[dir]
		return mb ~= nil and ((mb.w[1] or 0) > 0.05 or (mb.w[-1] or 0) > 0.05)
	end
	-- (whether a way in has a slip lane round either corner)
	local function hasSlip(ap: any): boolean
		for _, c in ap.corners do
			if c.slip then
				return true
			end
		end
		return false
	end
	-- (the marks at one end of a junction along this road (dir 1: where its traffic moving forward arrives, ends = the
	-- corners there, see the mouths below): their slant, and where they lie on its centreline, each corner's side clear
	-- of it; straight across round a slip lane's corner, landing on its island, and where this road widens into added
	-- turn lanes there (square: see the mouths). With ways in either side, from one side's corner nearest the end to the
	-- other's (each where the marks must clear it: see legCorners), so they reach from corner to corner where those ways
	-- in run at different angles (a road bending as it crosses, or two meeting it there at different slants): but never
	-- slanting further than either way in does (as where one widens at its mouth), so lined up across it, along them
	-- both; else along the way in at the end. frame: the road's frame at s, if not this one's (see the Guide Lines). And
	-- whether a slip lane's corner is among them.
	local function legEnd(ends: { any }, dir: number, frame: ((number) -> any)?): (number, number, boolean)
		local first, slip = ends[1], false
		for _, e in ends do
			if dir * (e.s - first.s) < 0 then
				first = e
			end
			slip = slip or e.slip == true
		end
		for _, e in ends do
			if e.square then
				return 0, first.s, slip
			end
		end
		local sg = if frame then frame(first.s) else select(2, roadPoint(ctx, first.s))
		local nearest: { [number]: any } = {}
		for _, e in ends do
			local had = nearest[e.ap.side]
			if e.xs and (not had or dir * (e.xs - had.xs) < 0) then
				nearest[e.ap.side] = e
			end
		end
		local k: number? = nil
		local a, b = nearest[1], nearest[-1]
		if a and b and math.abs(a.xl - b.xl) > 1 then
			local ka, kb = wayIn(a.ap, sg), wayIn(b.ap, sg)
			if ka and kb then
				k = math.clamp((a.xs - b.xs) / (a.xl - b.xl), math.min(ka, kb), math.max(ka, kb))
			end
		end
		local slant = k or legSlant(first.ap, sg)
		if slant == 0 then
			return 0, first.s, slip
		end
		local at: number? = nil
		for _, e in ends do
			local c = e.s - slant * e.ap.major.hp.project(e.q).lateral
			at = if at == nil then c elseif dir > 0 then math.min(at, c) else math.max(at, c)
		end
		return slant, at :: number, slip
	end
	-- (whether marks across the road way in ap meets, reaching its curb on ap's side from s0 to s1 along it (along(ap, q):
	-- how far along that road q lies), lie over corner c's curb return there: between where the return leaves that road's
	-- edge and where the roads' edges meet; not a slip lane's, nor one between two roads stopping side by side)
	local function overReturn(ap: any, c: any, s0: number, s1: number, along: (any, any) -> number): boolean
		if c.between or c.slip then
			return false
		end
		local a, b = along(ap, c.tJ), along(ap, c.xBay or c.x)
		return math.max(s0, s1) > math.min(a, b) + 0.05 and math.min(s0, s1) < math.max(a, b) - 0.05
	end
	-- (the corners of ways in aps nearest either end along the road they meet (lows: by its start), as the mouths below
	-- have them: where the marks there must clear, see legEnd; along(ap, q): how far along that road q lies; boxed: from
	-- corner to corner (Crosswalk Path Corner To Corner), where the minor's edge meets the major's (widened into a bay),
	-- the intersection itself, not past the curb return. Each with where that is (xs along, xl across: not a slip lane's
	-- corner nor a curb return's between two roads stopping side by side), for the marks' slant, see legEnd.
	local function legCorners(aps: { any }, along: (any, any) -> number, boxed: boolean?): ({ any }, { any })
		local lows, highs = {}, {}
		for _, ap in aps do
			local ends = {}
			for _, c in ap.corners do
				local q = if c.between then c.between.Q elseif boxed and not c.slip then c.xBay or c.x else c.tJ
				table.insert(ends, { s = along(ap, q), c = c, q = q })
			end
			table.sort(ends, function(x, y)
				return x.s < y.s
			end)
			for i, list in (if #ends > 0 then { lows, highs } else {}) do
				local en = ends[if i == 1 then 1 else #ends]
				local c = en.c
				-- (overlapping the next one's by a hair, as the mouths do; round a slip lane's corner (straight across, see
				-- legEnd), as round the plain one it stands for)
				local s = en.s
				if c.markJ then
					s = along(ap, c.markJ)
				elseif c.between then
					s = if i == 1 then s - 0.01 else s + 0.01
				end
				local plain = not (c.between or c.slip)
				table.insert(list, {
					s = s, ap = ap, q = c.markJ or en.q, slip = c.slip ~= nil,
					square = c.slip ~= nil or widensAt(ap.j, if i == 1 then 1 else -1),
					xs = if plain then en.s else nil, xl = if plain then ap.major.hp.project(en.q).lateral else nil,
				})
			end
		end
		return lows, highs
	end
	-- (how far along this road the marks either side of way in ap must lie clear of, as the mouths below have them (m0
	-- and m1 there): its corners nearest either end, round a slip lane's corner as round the plain one it stands for, and
	-- where a crosswalk across this road lands on a slip lane's island)
	local function mouthMarks(ap: any): (number, number)
		local ends = {}
		for _, c in ap.corners do
			table.insert(ends, { s = alongMajor(ap, if c.between then c.between.Q else c.tJ), c = c })
		end
		table.sort(ends, function(x, y)
			return x.s < y.s
		end)
		local first, last = ends[1], ends[#ends]
		local m0 = if first.c.markJ then alongMajor(ap, first.c.markJ) else first.s - (if first.c.between then 0.01 else 0)
		local m1 = if last.c.markJ then alongMajor(ap, last.c.markJ) else last.s + (if last.c.between then 0.01 else 0)
		for i, en in (if wantCrosswalk(ap.minor) then { first, last } else {}) do
			local c = en.c
			local shape = if c.slip and not c.between then Plan2.slipShape(ap, c) else nil
			if shape then
				local sK = alongMajor(ap, shape.outline[1])
				local sI = alongMajor(ap, (if c.slip == "minor" then shape.exit else shape.entry).p)
				local u, K2, d = nil, nil, nil
				if (sI - sK) * (en.s - sK) > 0 then
					u, K2, d = Plan2.islandCross(ap, c, cwDepth)
				end
				if u then
					local at = alongMajor(ap, K2 + d * u)
					if i == 1 then
						m0 = at
					else
						m1 = at
					end
				end
			end
		end
		return m0, m1
	end

	-- as the major road
	local legs: { any } = {}
	-- (each junction's, in the order they lie along it: where two reach into each other, the later one's lines win)
	local byJunction: { any } = {}
	do
		local at = {}
		for _, ap in joins.mouths do
			local aps = at[ap.j]
			if not aps then
				aps = {}
				at[ap.j] = aps
				table.insert(byJunction, aps)
			end
			table.insert(aps, ap)
		end
	end
	-- (where roads stop at this one at one spot from either side (a hub, see roadJoins' hubs), their junctions' legs merge
	-- into one either side of them all, see below: each of those junctions laid out from there, so nothing one of them
	-- lays along this road reaches into the marks laid clear of another's corners)
	local hubEnds: { [any]: any } = {}
	for _, aps in (if ctx.roundabout then {} else byJunction) do
		local hub = aps[1].j.hubAps
		if hub then
			local e = hubEnds[hub] or { lo = math.huge, hi = -math.huge }
			for _, ap in aps do
				local m0, m1 = mouthMarks(ap)
				e.lo, e.hi = math.min(e.lo, m0), math.max(e.hi, m1)
			end
			hubEnds[hub] = e
		end
	end
	for _, aps in byJunction do
		local lo, hi, other = math.huge, -math.huge, nil
		-- (the sides roads join this one on, here; those where its traffic turns off into a slip lane first; and those with
		-- a slip lane's island beside it)
		local mouthSides: { [number]: boolean } = {}
		local slipFirst: { [number]: boolean } = {}
		local slipSides: { [number]: boolean } = {}
		-- (each side's corners nearest the start and the end of the road: where the minor's edge meets the major's and its
		-- edge widened into a bay, if any, see approachCorners)
		local cutLo, cutHi = {}, {}
		-- (where crosswalks across it land on slip lanes' islands: { side, s, the crosswalk's side by the junction })
		local isles: { any } = {}
		-- (its mouths' bike crossings curving from one side's bays to the other's, from here on, see below)
		local shiftedFrom = #shiftedMouths + 1
		for _, ap in aps do
			local ends = {}
			for _, c in ap.corners do
				-- (a curb return between two roads stopping here side by side doesn't meet this one's edge: their mouths
				-- part at the foot of where their edges meet, see roadJoins)
				table.insert(ends, { s = alongMajor(ap, if c.between then c.between.Q else c.tJ), c = c })
			end
			table.sort(ends, function(x, y)
				return x.s < y.s
			end)
			local mouth = { ends[1].s, ends[#ends].s, "Gap" }
			-- (overlapping the next one's there by a hair, so nothing's left between them)
			if ends[1].c.between then
				mouth[1] -= 0.01
			end
			if ends[#ends].c.between then
				mouth[2] += 0.01
			end
			for i, cut in { cutLo, cutHi } do
				local c = ends[if i == 1 then 1 else #ends].c
				local foot = if c.between then c.between.Q else nil
				-- (widened into a bay round a curve: from where the minor's edge crosses the major's own, see approachCorners;
				-- its pavement, by a bend, from a little further out, the mouth filling up to there: see Approaches' bayMouth)
				local from = if c.xBay and c.meet then c.meet.p else c.c
				cut[ap.side] = {
					alongMajor(ap, foot or from), alongMajor(ap, foot or c.xBay or c.x), if c.bayFrom then alongMajor(ap, c.bayFrom) else nil,
				}
			end
			-- Round a slip lane's corner (see Plan2.slipShape) the mouth reaches on out along its curb return: there the slip
			-- lane leaves this road or joins it, crossing its edge line and a bike lane (in short dashes there; not where
			-- turn lanes go on round the island past a bike pocket: quiet), then its island runs beside it (nothing crossing
			-- them), then the minor road's own mouth (inner). Turn lanes going on round it with no bike pocket leave the edge
			-- line out past them: as a plain mouth.
			local mbs = ap.j.majorBay or {}
			local inner = { mouth[1], mouth[2] }
			local slipped: { any } = {}
			-- (and where a slip lane's island lies along this road at either end of the mouth: { by the junction, far end })
			local islandAt: { [number]: any } = {}
			-- (a bike lane going on round an island with the turn lanes there, by the curb (all its lanes turning, or past an
			-- emergency lane: see roadJoins' laid), ends where the curb return leaves the edge: nothing goes on straight from
			-- it past the island, its crosswalks lying across any way it could, so it doesn't carry on across the mouth)
			local rounding = false
			for i, en in { ends[1], ends[#ends] } do
				local c = en.c
				local shape = if c.slip and not c.between then Plan2.slipShape(ap, c) else nil
				local turning = shape ~= nil and c.slip == "major" and (c.turnW or 0) > 0.05
				local quiet = turning and ctx.bike[ap.side] == true and mbs[-c.sgn] ~= nil
					and Plan2.bikePocket(mbs[-c.sgn].lanes, mbs[-c.sgn].w, ap.side, -c.sgn, endLayout.laneW)
				rounding = rounding or (turning and not quiet)
				local sK = if shape then alongMajor(ap, shape.outline[1]) else 0
				local sI = if shape then alongMajor(ap, (if c.slip == "minor" then shape.exit else shape.entry).p) else 0
				if shape and (sI - sK) * (en.s - sK) > 0 then
					islandAt[i] = { sK, sI }
				end
				if shape and (quiet or not turning) then
					-- (from the island's corner by the junction: the minor's own mouth, past turn lanes going on round it)
					if (sI - sK) * (en.s - sK) > 0 and math.abs(en.s - sK) > math.abs(sI - sK) then
						inner[i] = sK
						table.insert(slipped, {
							island = { math.min(sI, sK), math.max(sI, sK) }, open = { math.min(en.s, sI), math.max(en.s, sI) },
							quiet = quiet,
						})
					end
				end
			end
			-- (its edge line opens a level step wider, so its ends don't lie in the crosswalks')
			add("lineRanges", ap.side, { inner[1] - Tuning.LEVEL_STEP, inner[2] + Tuning.LEVEL_STEP, "Gap" })
			add("shoulderGaps", ap.side, mouth)
			for _, sl in slipped do
				slipSides[ap.side] = true
				if ctx.bike[ap.side] then
					-- (its paint goes with the emergency lane's gaps: painted on beside the island, and where the slip lane is)
					add("bikeRanges", ap.side, { sl.island[1], sl.island[2], "Solid" })
					add("bikeRanges", ap.side, { sl.open[1], sl.open[2], if sl.quiet then "Solid" else "Dotted" })
				end
				for _, field in (if sl.quiet then {} elseif ctx.bike[ap.side] then { "lineRanges", "bikeOuter" } else { "lineRanges" }) do
					add(field, ap.side, { sl.open[1], sl.open[2], "Dotted" })
				end
			end
			-- (a bike lane carries on across the mouth (Bike Crossings): its lines and paint in short dashes; where added
			-- turn lanes move it over at either side of the mouth, along a curve from the one to the other instead, see the
			-- Bike Crossings at the end)
			if ctx.bike[ap.side] and S.BikeCrossings and not rounding then
				if Plan2.bikeShifted(mbs[1], ap.side, 1) or Plan2.bikeShifted(mbs[-1], ap.side, -1) then
					table.insert(shiftedMouths, { side = ap.side, s0 = inner[1], s1 = inner[2], mbs = mbs })
				else
					-- (its buffer's line on the traffic's side, the edge line, open across it: the bike lane's own line carries
					-- on beside its paint instead)
					local fields = if endLayout.spans[ap.side].buffer then { "bikeRanges" } else bikeFields(ap.side)
					table.insert(fields, "bikeOuter")
					for _, field in fields do
						add(field, ap.side, { inner[1], inner[2], "Dotted" })
					end
				end
			end
			mouthSides[ap.side] = true
			-- (traffic turning off into a slip lane before the junction doesn't cross a bike lane by the marks, see below)
			for _, c in ap.corners do
				if c.slip == "major" then
					slipFirst[ap.side] = true
				end
			end
			-- (its marks laid out round a slip lane's corner as round the plain one it stands for, see approachCorners)
			local m0 = if ends[1].c.markJ then alongMajor(ap, ends[1].c.markJ) else mouth[1]
			local m1 = if ends[#ends].c.markJ then alongMajor(ap, ends[#ends].c.markJ) else mouth[2]
			-- (but the crosswalk across this road there lands on the island, see Plan2.islandCross: it lies from m0 / m1 out
			-- from the junction; no sidewalk's ramp at its end on that side, the island's instead, see Plan2.islandLandings)
			if wantCrosswalk(ap.minor) then
				for i in islandAt do
					local u, K2, d = Plan2.islandCross(ap, ends[if i == 1 then 1 else #ends].c, cwDepth)
					if u then
						local at = alongMajor(ap, K2 + d * u)
						if i == 1 then
							m0 = at
						else
							m1 = at
						end
						table.insert(isles, { side = ap.side, s = at })
					end
				end
			end
			-- the sidewalk runs on into each corner's curb return (and an edge barrier, where it runs on round it too, stopping
			-- where that one meets it: see Plan2.barrierSetback)
			local walkGap: any, barrierGap: any = table.clone(mouth), table.clone(mouth)
			for i, en in ends do
				local line = if not en.c.between then curbLine(ap, en.c) else nil
				-- (or, round a curb return too tight for it, on to where it meets the minor road's: see Plan2.barrierFold)
				local fold = if not en.c.between and ctx.bt and Plan2.cornerBarrier(ap, en.c) then Plan2.barrierFold(ap, en.c) else nil
				if fold then
					local key = if i == 1 then "joinLo" else "joinHi"
					barrierGap[key], barrierGap[key .. "At"] = if i == 1 then en.c.dirM else -en.c.dirM, { p = fold, d = en.c.dirJ }
				end
				if line and #line >= 2 then
					local k = #line
					local key = if i == 1 then "joinLo" else "joinHi"
					local join = if i == 1 then (line[k - 1] - line[k]).Unit else (line[k] - line[k - 1]).Unit
					-- (round a return too tight for the sidewalk, on to where it meets the minor road's: Plan2.walkFold)
					local walkFold = Plan2.walkFold(ap, en.c)
					if walkFold then
						walkGap[key], walkGap[key .. "At"] = if i == 1 then -en.c.dirJ else en.c.dirJ, { p = walkFold, d = en.c.dirJ }
						-- (its own ending where the flat corner does, along this road's edge from the curb's corner)
						local dJ = flatUnit(en.c.dirJ)
						local x = Vector3.new(en.c.x.X, 0, en.c.x.Z)
						walkGap[if i == 1 then 1 else 2] = alongMajor(ap, x + dJ * (walkFold - x):Dot(dJ))
					elseif cornerWalk(ap, en.c) then
						walkGap[key], walkGap[key .. "At"] = join, { p = line[k], d = en.c.dirJ }
					end
					if ctx.bt and Plan2.cornerBarrier(ap, en.c) and not fold then
						barrierGap[key], barrierGap[key .. "At"] = join, { p = line[k], d = en.c.dirJ }
						local h = (if ctx.sidewalk[ap.side] then ctx.sidewalkW else 0) - ctx.bt.hi
						local back = Plan2.barrierSetback(h, if i == 1 then -en.c.dirJ else en.c.dirJ, join)
						if i == 1 then
							barrierGap[1] -= back
						else
							barrierGap[2] += back
						end
					end
				end
			end
			add("barrierGaps", ap.side, barrierGap)
			add("sidewalkGaps", ap.side, walkGap)
			-- (the minor road's platform ends on this edge: this one's reaches over to it, see emitPlatform)
			if ap.minor.platform then
				add("platformMouths", ap.side, mouth)
			end
			lo, hi, other = math.min(lo, m0), math.max(hi, m1), ap.minor
		end
		-- (round a roundabout traffic keeps going: no marks across it, its lines running on past each entry)
		if ctx.roundabout then
			continue
		end
		local hubEnd = if aps[1].j.hubAps then hubEnds[aps[1].j.hubAps] else nil
		if hubEnd then
			lo, hi = math.min(lo, hubEnd.lo), math.max(hi, hubEnd.hi)
		end
		local cw, stop = wantCrosswalk(other), S.StopLines == "All Approaches"
		local zone = (if cw then cwDepth else 0) + (if stop then stopDepth else 0)
		-- (Crosswalk Path Follow Intersection: its marks either side along the edge of the way in at that end, see legEnd;
		-- lo and hi then where they lie on its centreline, kLo and kHi their slants. Clear of every corner of the roads
		-- stopping at it at one spot, alike for each of their junctions, whose legs merge below: see roadJoins' hubs. Corner
		-- To Corner: at the intersection itself, where their edges meet this one's (boxLo, boxHi), but round a slip lane)
		local kLo, kHi = 0, 0
		local boxLo, boxHi = false, false
		local path = junctionPath(aps[1])
		if path ~= "Straight Across" then
			local boxed = path == "Corner To Corner"
			local lows, highs = legCorners(aps[1].j.hubAps or aps, alongMajor, boxed)
			local k, at, slip = legEnd(lows, 1)
			if k ~= 0 or (boxed and not slip) then
				kLo, lo, boxLo = k, at, boxed and not slip
			end
			k, at, slip = legEnd(highs, -1)
			if k ~= 0 or (boxed and not slip) then
				kHi, hi, boxHi = k, at, boxed and not slip
			end
		end
		-- (a range at one end of the junction (dir 1: lo's) along it from l0 to l1 across, at that end's slant: a gap
		-- reaching over the marks all across there, or (clear) one kept short of them all across; the marks' square ends,
		-- and a line's own, reaching past that slant, see reachPast. Round a bend, where the marks lying straight across it
		-- reach there: see laidAt)
		local function slanted(r: any, dir: number, l0: number, l1: number, clear: boolean?): any
			local k = if dir > 0 then kLo else kHi
			local ref = if dir > 0 then lo else hi
			-- (the least and the most along it the marks laid through s reach across l0..l1)
			local function spread(s: number): (number, number)
				local a, b = math.huge, -math.huge
				for _, l in { l0, (l0 + l1) / 2, l1 } do
					local at = laidAt(s + k * l, l, ref)
					a, b = math.min(a, at), math.max(b, at)
				end
				return a, b
			end
			local a0, b0 = spread(r[1])
			local a1, b1 = spread(r[2])
			if k == 0 and a0 == r[1] and b0 == r[1] and a1 == r[2] and b1 == r[2] then
				return r
			end
			-- (their slant there, studs along per stud across, the most at either end of either side)
			local tilt = 0
			for _, s in { r[1], r[2] } do
				for _, l in { l0, l1 } do
					local by = laidAt(s + k * (l + 1), l + 1, ref) - laidAt(s + k * (l - 1), l - 1, ref)
					tilt = math.max(tilt, math.abs(by) / 2)
				end
			end
			local reach = tilt * sideLineW / 2 + math.max(marksReach(tilt, cw, false), marksReach(tilt, false, stop))
			local moved = table.clone(r)
			if clear then
				local by = if dir > 0 then a1 - r[2] - reach else b0 - r[1] + reach
				moved[1] += by
				moved[2] += by
			else
				moved[1], moved[2] = a0 - reach, b1 + reach
			end
			return moved
		end
		-- Traffic coming up to a side road on its side turns across a bike lane there: the lane's line and paint in short
		-- dashes over Bike Dash Length before the junction's marks, so it moves over into it to turn (not where it turns from
		-- an added lane past the bike lane: a bike pocket, see bikePocket)
		for side in mouthSides do
			local dash = math.max(S.BikeDashLength, 0)
			local dir = if S.TwoWay then side else 1
			local mb = (aps[1].j.majorBay or {})[dir]
			-- (nor where its approach has a Protected Corner: traffic crosses it at the corner alone)
			local turn = ((aps[1].j.turn and aps[1].j.turn[aps[1].major.rec.id]) or {})[dir]
			if ctx.bike[side] and dash > 0.05 and not (mb and Plan2.bikePocket(mb.lanes, mb.w, side, dir, endLayout.laneW))
				and not (turn and turn.bike == "Protected Corner") and not (slipFirst[side] and dir == side)
			then
				local near = if dir > 0 then lo - zone - Tuning.LEVEL_STEP else hi + zone + Tuning.LEVEL_STEP
				local inner, outer = shoulderSpan(endLayout, side, true)
				local edgeAt = edgeLineAt(endLayout, side)
				-- (clear of the marks from the edge line out, where they restyle it too, see bikeFields)
				local from = if endLayout.spans[side].out then inner or edgeAt else edgeAt
				local dashes = slanted({ math.min(near, near - dir * dash), math.max(near, near - dir * dash), "Dotted" }, dir,
					side * from, side * (outer or edgeAt), true)
				for _, field in bikeFields(side) do
					add(field, side, table.clone(dashes))
				end
			end
		end
		-- (following the ways in's edges, the median, raised, cut back as far as the marks slant across it, and their square
		-- ends reach past that)
		local medianBy = endLayout.median + math.abs(endLayout.center)
		local function medianCut(k: number): number
			return math.abs(k) * medianBy + math.max(marksReach(k, cw, false), marksReach(k, false, stop))
		end
		add("medianGaps", nil, {
			lo - zone - medianCut(kLo), hi + zone + medianCut(kHi), "Gap",
			-- (Median End Sidewalk: the island's own gaps instead, running on to the crosswalks, see refugeAt)
			refuge = if src.median and src.median.paved and cw and not ctx.roundabout then true else nil,
		})
		-- (its crosswalks run curb to curb: the edge lines and emergency lanes either side open over them and the stop lines -
		-- a stop line's depth only beside the lanes coming in there, everything carrying on from the crosswalk beside those
		-- leaving; round a slip lane's island, a bike lane's paint and outer line painted on beside it, see above, too)
		if cw then
			for _, side in { 1, -1 } do
				local dir = if S.TwoWay then side else 1
				local loDepth = if dir > 0 then zone else cwDepth
				local hiDepth = if dir < 0 then zone else cwDepth
				-- (at a slant: the edge line where it runs, the rest from there out to the curb)
				local lE, lC = side * edgeLineAt(endLayout, side), side * ctx.W / 2
				for _, field in (if slipSides[side] then { "lineRanges", "shoulderGaps", "bikeRanges", "bikeOuter" } else { "lineRanges", "shoulderGaps" }) do
					local l1 = if field == "lineRanges" then lE else lC
					add(field, side, slanted({ lo - loDepth - Tuning.LEVEL_STEP, lo + Tuning.LEVEL_STEP, "Gap" }, 1, lE, l1))
					add(field, side, slanted({ hi - Tuning.LEVEL_STEP, hi + hiDepth + Tuning.LEVEL_STEP, "Gap" }, -1, lE, l1))
				end
				-- (following the ways in's edges, at a slant reaching into a mouth beside them, or from corner to corner, lying in
				-- it: a bike lane's paint and outer line, crossing the mouth in dashes after their gaps, open over them too)
				if ctx.bike[side] and not slipSides[side] then
					for _, field in { "bikeRanges", "bikeOuter" } do
						if kLo ~= 0 or boxLo then
							add(field, side, slanted({ lo - loDepth - Tuning.LEVEL_STEP, lo + Tuning.LEVEL_STEP, "Gap" }, 1, lE, lC))
						end
						if kHi ~= 0 or boxHi then
							add(field, side, slanted({ hi - Tuning.LEVEL_STEP, hi + hiDepth + Tuning.LEVEL_STEP, "Gap" }, -1, lE, lC))
						end
					end
				end
			end
		elseif stop then
			-- (a bike lane's line opens where the stop line reaches across it, beside the lanes coming in: see marks; past
			-- an emergency lane, the stop line reaches across that too, and both lines open; so do a bike lane's own lines,
			-- past its buffer and down a two-way one's middle)
			for _, side in { 1, -1 } do
				-- (and a parking lane stops short of it beside them, Parking Setback back: past an emergency lane or a bike
				-- lane the stop line reaches across it too)
				if ctx.parking and ctx.parking[side] then
					local dir = if S.TwoWay then side else 1
					add("parkingGaps", side, slanted(if dir > 0
						then { lo - zone - Tuning.LEVEL_STEP, lo + Tuning.LEVEL_STEP, "Gap" }
						else { hi - Tuning.LEVEL_STEP, hi + zone + Tuning.LEVEL_STEP, "Gap" }, dir,
						side * edgeLineAt(endLayout, side), side * ctx.W / 2))
				end
				if ctx.bike[side] then
					local dir = if S.TwoWay then side else 1
					local inner, outer = shoulderSpan(endLayout, side, true)
					local edgeAt = edgeLineAt(endLayout, side)
					-- (from the edge line out: it opens too, see the dashes before the marks above)
					local gap = slanted(if dir > 0
						then { lo - zone - Tuning.LEVEL_STEP, lo + Tuning.LEVEL_STEP, "Gap" }
						else { hi - Tuning.LEVEL_STEP, hi + zone + Tuning.LEVEL_STEP, "Gap" }, dir, side * edgeAt,
						side * (outer or edgeAt))
					add("lineRanges", side, gap)
					if endLayout.spans[side].line or endLayout.spans[side].twoWay then
						add("bikeLineGaps", side, table.clone(gap))
					end
					-- (and its outer line, where it has one: in short dashes across a mouth the marks slant into, or by a slip
					-- lane's island)
					add("bikeOuter", side, table.clone(gap))
				end
			end
		end
		-- (a parking lane on a side no road comes in from stops short of the junction as well, across from the mouth: none
		-- in the box between its ends, where traffic turns, its stalls Parking Setback back from them)
		for _, side in { 1, -1 } do
			if ctx.parking and ctx.parking[side] and not mouthSides[side] then
				local l0, l1 = side * edgeLineAt(endLayout, side), side * ctx.W / 2
				local a = slanted({ lo - Tuning.LEVEL_STEP, lo + Tuning.LEVEL_STEP, "Gap" }, 1, l0, l1)
				local b = slanted({ hi - Tuning.LEVEL_STEP, hi + Tuning.LEVEL_STEP, "Gap" }, -1, l0, l1)
				add("parkingGaps", side, { math.min(a[1], b[1]), math.max(a[2], b[2]), "Gap" })
			end
		end
		-- (and where the bays move a bike lane over at a mouth, its crossing curving over it begins and ends clear of the
		-- marks, at the bike lane's own place there: unmoved at an end with no bays, the only one at a slant or from corner
		-- to corner; without crosswalks, at the end whose stop line reaches across it alone, beside the lanes coming in there)
		for i = (if zone > 0 then shiftedFrom else #shiftedMouths + 1), #shiftedMouths do
			local sm = shiftedMouths[i]
			local inner, outer = shoulderSpan(endLayout, sm.side, true)
			local dir = if S.TwoWay then sm.side else 1
			if inner and outer then
				local a, b = sm.side * inner, sm.side * outer
				if (kLo ~= 0 or boxLo) and (cw or dir > 0) then
					local reach = math.abs(kLo) * sideLineW / 2 + math.max(marksReach(kLo, cw, false), marksReach(kLo, false, stop))
					sm.s0 = math.max(sm.s0, lo + math.max(kLo * a, kLo * b) + reach)
				end
				if (kHi ~= 0 or boxHi) and (cw or dir < 0) then
					local reach = math.abs(kHi) * sideLineW / 2 + math.max(marksReach(kHi, cw, false), marksReach(kHi, false, stop))
					sm.s1 = math.min(sm.s1, hi + math.min(kHi * a, kHi * b) - reach)
				end
			end
		end
		-- the lines stop before each leg's marks, which lie across the road as it runs at the junction (see onSurface):
		-- round a bend that's at a slant to where it runs at their far side (and, following a way in's edge, at its slant
		-- too)
		for _, leg in { { lo, hi, -1 }, { lo, hi, 1 } } do
			local edge = if leg[3] < 0 then lo else hi
			local _, atEdge = roadPoint(ctx, edge)
			local _, atFar = roadPoint(ctx, edge + leg[3] * zone)
			local r, d = Vector3.new(atEdge.r.X, 0, atEdge.r.Z), Vector3.new(atFar.d.X, 0, atFar.d.Z)
			local skew = if r.Magnitude > 1e-6 and d.Magnitude > 1e-6 then r.Unit:Dot(d.Unit) else 0
			skew += if leg[3] < 0 then kLo else kHi
			local core: any = if leg[3] < 0 then { lo - zone, hi, "Gap" } else { lo, hi + zone, "Gap" }
			core.skew, core.spread = skew, reachPast(skew, cw, stop)
			add("coreRanges", nil, core)
		end
		-- (its turn lanes: this road's, or where it meets itself the pass carrying on's, see roadJoins)
		local j = aps[1].j
		table.insert(legs, {
			lo = lo, hi = hi, cw = cw, stop = stop, turn = j.turn and j.turn[aps[1].major.rec.id] or {}, bays = j.majorBay or {},
			cutLo = cutLo, cutHi = cutHi, aps = table.clone(aps), zone = zone, isles = isles, kLo = kLo, kHi = kHi,
			boxLo = boxLo, boxHi = boxHi,
		})
	end
	-- (where three or more roads cross at one spot, the junctions of those stopping at this one overlap: one leg either
	-- side of them all)
	table.sort(legs, function(x: any, y: any): boolean
		return x.lo < y.lo
	end)
	local merged: { any } = {}
	for _, leg in legs do
		Config.rest()
		local last = merged[#merged]
		if last and leg.lo <= last.hi + 1 then
			local turn, bays = {}, {}
			for _, dir in { 1, -1 } do
				turn[dir], bays[dir] = last.turn[dir] or leg.turn[dir], last.bays[dir] or leg.bays[dir]
			end
			for side, cut in leg.cutLo do
				local had = last.cutLo[side]
				if not had or math.min(cut[1], cut[2]) < math.min(had[1], had[2]) then
					last.cutLo[side] = cut
				end
			end
			for side, cut in leg.cutHi do
				local had = last.cutHi[side]
				if not had or math.max(cut[1], cut[2]) > math.max(had[1], had[2]) then
					last.cutHi[side] = cut
				end
			end
			-- (the merged ends' slants those of the ends kept)
			if leg.lo < last.lo then
				last.kLo, last.boxLo = leg.kLo, leg.boxLo
			end
			if leg.hi > last.hi then
				last.kHi, last.boxHi = leg.kHi, leg.boxHi
			end
			last.lo, last.hi = math.min(last.lo, leg.lo), math.max(last.hi, leg.hi)
			last.cw, last.stop, last.turn, last.bays = last.cw or leg.cw, last.stop or leg.stop, turn, bays
			last.zone = math.max(last.zone, leg.zone)
			for _, a in leg.aps do
				table.insert(last.aps, a)
			end
			for _, q in leg.isles do
				table.insert(last.isles, q)
			end
		else
			table.insert(merged, leg)
		end
	end
	legs = merged
	-- (Detailed sidewalks' ramps where its legs' crosswalks meet them, either side, the sidewalk cut round each: see
	-- Plan2.walkRamp; not where one lands on a slip lane's island, which has its own, see Plan2.slipIsland)
	local walkRamps: any = src.sidewalk and src.sidewalk.ramp
	for _, leg in legs do
		Config.rest()
		leg.ramps = {}
		-- (raised, but where any here lands on a slip lane's island: level with the sidewalks, no ramps down to it)
		leg.risen = rise > 0
		for _, ap in leg.aps do
			leg.risen = leg.risen and not hasSlip(ap)
		end
		for _, band in (if walkRamps and leg.cw and not leg.risen then {
			{ leg.lo - cwDepth + riseRamp, leg.lo - riseRamp, 1 }, { leg.hi + riseRamp, leg.hi + cwDepth - riseRamp, -1 },
		} else {}) do
			for _, side in { 1, -1 } do
				-- (at a slant, see legEnd: where its crosswalk meets the curb that side)
				local by = (if band[3] > 0 then leg.kLo else leg.kHi) * side * ctx.W / 2
				local r0, r1, F = Plan2.rampSpan(band[1] + by, band[2] + by)
				if not (r0 and r1 and F) then
					continue
				end
				local isle = false
				for _, q in leg.isles do
					isle = isle or (q.side == side and math.abs(q.s - (if band[3] > 0 then leg.lo else leg.hi)) < 0.5)
				end
				-- (Corner To Corner: not where it lands on a corner's curb return, whose own ramp serves it, see emitCorner and
				-- boxedOnto; on the straight curb past them, as a road stopping beside a wider one has it)
				local boxedHere = if band[3] > 0 then leg.boxLo else leg.boxHi
				local cornered = false
				for _, ap in (if boxedHere then leg.aps else {}) do
					for _, c in (if ap.side == side then ap.corners else {}) do
						cornered = cornered or overReturn(ap, c, band[1] + by, band[2] + by, alongMajor)
					end
				end
				if ctx.sidewalk[side] and not isle and not cornered then
					local keep = if ctx.barrier[side] and ctx.bt then ctx.bt.width else 0
					-- (stopping square either side: running straight on)
					local _, sg = roadPoint(ctx, ((r0 :: number) + (r1 :: number)) / 2)
					local a = flatUnit(sg.d)
					add("sidewalkGaps", side, {
						(r0 :: number) - (F :: number), (r1 :: number) + (F :: number), "Gap", joinLo = a, joinHi = a,
					})
					table.insert(leg.ramps, { r0 = r0, r1 = r1, F = F, side = side, keep = keep, dir = band[3] })
				end
			end
		end
	end
	-- Intersections too close together along it, the marks or curb returns of one reaching into another's (or a stretch
	-- between them left out, below): counted in stats.crowded, for the panel to say so. Each reaches from its ends back
	-- along the road over its crosswalk and stop line or its curb returns, whichever reach further.
	do
		local spans, spanOf = {}, {}
		for _, ap in joins.cuts do
			local reach = (if wantCrosswalk(ap.major) then cwDepth else 0) + (if S.StopLines ~= "None" then stopDepth else 0)
			for _, c in ap.corners do
				reach = math.max(reach, c.t + (c.back or 0))
			end
			local a, b = ap.cut, ap.cut - ap.dirIn * reach
			local span = spanOf[ap.j]
			if span then
				span[1], span[2] = math.min(span[1], a, b), math.max(span[2], a, b)
			else
				span = { math.min(a, b), math.max(a, b) }
				spanOf[ap.j] = span
				table.insert(spans, span)
			end
		end
		for _, leg in legs do
			local zone = (if leg.cw then cwDepth else 0) + (if leg.stop then stopDepth else 0)
			table.insert(spans, {
				leg.lo - zone - math.abs(leg.kLo) * ctx.W / 2, leg.hi + zone + math.abs(leg.kHi) * ctx.W / 2,
			})
		end
		table.sort(spans, function(x: any, y: any): boolean
			return x[1] < y[1]
		end)
		local reached = -math.huge
		for _, span in spans do
			if span[1] < reached - 0.5 then
				stats.crowded += 1
			end
			reached = math.max(reached, span[2])
		end
	end
	return legs, unwrap, alongMajor, hasSlip, legEnd, overReturn, legCorners
end

return JunctionLegs
