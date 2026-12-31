--[[
	BuildJoined: Builds a Generated road where it meets other roads (buildJoined).
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local Emit = require(script.Parent.Emit)
local Path = require(script.Parent.Path)
local Lanes = require(script.Parent.Lanes)
local RingPaving = require(script.Parent.RingPaving)
local BuildGenerated = require(script.Parent.BuildGenerated)
local Sources = require(script.Parent.Sources)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)
local Stretches = require(script.Parent.Stretches)
local Corners = require(script.Parent.Corners)
local Street = require(script.Parent.Street)
local StreetParts = require(script.Parent.StreetParts)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local emitStrip = Emit.emitStrip
local emitTriangle = Emit.emitTriangle
local emitPolyline = Emit.emitPolyline
local emitDashed = Emit.emitDashed
local pathData = Path.pathData
local laneLayout = Lanes.laneLayout
local edgeLineAt = Lanes.edgeLineAt
local markingLines = Lanes.markingLines
local shoulderSpan = Lanes.shoulderSpan
local parkingSpan = Lanes.parkingSpan
local Ring = RingPaving.Ring
local buildGenerated = BuildGenerated.buildGenerated
local finishBase = Sources.finishBase
local pathHelper = RoadContext.pathHelper
local flatUnit = RoadContext.flatUnit
local roadPoint = RoadContext.roadPoint
local surfaceHeight = RoadContext.surfaceHeight
local Plan2 = PlanGeometry.Plan2
local roadStretches = Stretches.roadStretches
local stubOf = Stretches.stubOf
local stretchPath = Stretches.stretchPath
local curbLine = Stretches.curbLine
local cornerWalk = Stretches.cornerWalk
local emitJunctionFill = Stretches.emitJunctionFill
local emitCorner = Corners.emitCorner
local emitCornerPlatform = Corners.emitCornerPlatform
local Tuning = Config.Tuning

-- The Crosswalk Path where roads meet at a junction: see Plan2.junctionPath.
local junctionPath = Plan2.junctionPath

-- Builds road ctx (its settings in force, src from prepareSources) where it meets other roads (joins, see roadJoins).
-- As the minor road: the stretches between the junctions it stops at, each ending on the major road's edge with its
-- corners, crosswalk and stop line. As the major road: its edge (line, barrier, emergency lane, sidewalk) open over
-- each mouth, its lines across the junction, and crosswalks and stop lines on its legs. openings = its ramp openings
-- (see buildGenerated). Returns the model and part counts.
local function buildJoined(ctx: any, src: any, openings: any, joins: any): (any, any)
	local model = Instance.new("Model")
	model.Name = "Road"
	-- (crowded: stretches left out, between junctions too close together for the straight runs into them; lengthened:
	-- ends built on past where they lie inside the road they meet, see junctionApproaches' stubEnd)
	local stats: any = {
		surface = 0, corner = 0, marking = 0, barrier = 0, shoulder = 0, sidewalk = 0, platform = 0, junction = 0, crowded = 0,
		bike = 0, lengthened = 0, parking = 0, lanes = 0, fill = 0, street = 0,
	}
	local total, closed = ctx.hp.total, ctx.hp.closed
	-- (Raised Crosswalks, see Street.risen: how high they lie, and how long their ramps are, which their depth takes in)
	local rise, riseRamp = Street.risen(S)
	local cwDepth, stopDepth = Street.walkDepth(S), S.StopLineGap + S.StopLineWidth
	-- (how wide the lines between its lanes are, those carried on through a junction too, and its edge lines: see Lanes.lineWidth; and the
	-- widest along its sides, a bike lane's own with them, for what all of those keep clear of)
	local laneLineW, edgeLineW = Lanes.lineWidth("Lane"), Lanes.lineWidth("Edge")
	local sideLineW = math.max(edgeLineW, S.LineWidth)
	-- (the lanes across the road, as buildGenerated lays them out)
	local endLayout = laneLayout(src.barrier and src.barrier.width, src.medianBarrier and src.medianBarrier.width)
	-- (the ranges restyling a bike lane's line on `side` with its paint: beside the edge line, that line's (lineRanges)
	-- and the paint's (bikeRanges); past an emergency lane its own line goes with its paint, see buildGenerated)
	local function bikeFields(side: number): { string }
		return if endLayout.spans[side].out then { "bikeRanges" } else { "lineRanges", "bikeRanges" }
	end
	-- A bike pocket's weave on `side` (see Plan2.bikePocket), from s0 (where the bay begins to widen) to s1 (at its full
	-- width): its line and paint in short dashes there, and the line past it the bay's line beside it carries on in (see
	-- buildGenerated's bikePast), dashed from where the road's edge has moved out from beside the lane far enough to clear
	-- it (by w there, the lane by laneBy, alike along the taper), solid on from s1 to solidTo where the bay's starts later.
	local function pocketWeave(o: any, side: number, s0: number, s1: number, w: number, laneBy: number, solidTo: number?)
		for _, field in { "lineRanges", "bikeRanges", "bikePast" } do
			o[field][side] = o[field][side] or {}
			table.insert(o[field][side], { math.min(s0, s1), math.max(s0, s1), "Dotted" })
		end
		local _, outer = shoulderSpan(endLayout, side, true)
		local grow, need = w - side * laneBy, (outer or 0) + laneLineW + 0.5 - ctx.W / 2
		local f = if need <= 0 then 0 elseif grow > 0.05 then math.min(need / grow, 1) else 1
		local from = s0 + (s1 - s0) * f
		if f > 0 then
			table.insert(o.bikePast[side], { math.min(s0, from), math.max(s0, from), "Gap" })
		end
		if solidTo and math.abs(solidTo - s1) > 0.05 then
			table.insert(o.bikePast[side], { math.min(s1, solidTo), math.max(s1, solidTo), "Solid" })
		end
	end
	-- A mixing zone on `side` (an approach's Mixing Zone design, see roadJoins' turnOf) where a pocket's weave would be
	-- (s0..s1, see pocketWeave): the bike lane merges into the right turn lane instead, its line and paint in short dashes
	-- over the weave, its paint ending there and no line past it on to sEnd (the stop line): the bike lane and the turn
	-- lane beside it one lane from there, shared with bikes, a shared-lane mark in it every 40 studs or so.
	local function mixingZone(o: any, side: number, s0: number, s1: number, sEnd: number)
		for _, field in bikeFields(side) do
			o[field][side] = o[field][side] or {}
			table.insert(o[field][side], { math.min(s0, s1), math.max(s0, s1), "Dotted" })
		end
		o.bikeRanges[side] = o.bikeRanges[side] or {}
		table.insert(o.bikeRanges[side], { math.min(s1, sEnd), math.max(s1, sEnd), "Gap" })
		o.bikePast[side] = o.bikePast[side] or {}
		table.insert(o.bikePast[side], { math.min(s0, sEnd), math.max(s0, sEnd), "Gap" })
		o.sharrows = o.sharrows or {}
		o.sharrows[side] = o.sharrows[side] or {}
		local len = math.abs(sEnd - s1)
		local count = math.max(1, math.floor(len / 40 + 0.5))
		for i = 1, (if len > 8 then count else 0) do
			table.insert(o.sharrows[side], { s = s1 + (sEnd - s1) * (i - 0.5) / count, shift = endLayout.laneW / 2 })
		end
	end
	-- A separator along the bike lane on `side` (an approach's Separated or Protected Corner design) from s0 to s1 (stretch
	-- distances, within 0..len), nose: a corner island's round end at s1 (see buildGenerated's separators).
	local function separator(o: any, side: number, s0: number, s1: number, len: number, nose: boolean)
		local lo, hi = math.max(math.min(s0, s1), 0), math.min(math.max(s0, s1), len)
		if hi - lo < 4 then
			return
		end
		o.separators = o.separators or {}
		o.separators[side] = o.separators[side] or {}
		local r: any = { lo, hi }
		if nose then
			if s1 >= s0 then
				r.noseHi = s1 <= len
			else
				r.noseLo = s1 >= 0
			end
		end
		table.insert(o.separators[side], r)
	end
	-- marks across the road (crosswalks, stop lines) stop a level step inside its edge lines, never lying over them (an
	-- edge line's runs take two heights round a bend, one of them theirs)
	local edgeClear = if S.EdgeLines then edgeLineW / 2 + Tuning.LEVEL_STEP else 0
	local markLo, markHi = -endLayout.innerL + edgeClear, endLayout.innerR - edgeClear
	-- At a slant (skew studs further along per stud right) the marks reach further back than their zone across a line's
	-- width: the outermost, a stop line or the crosswalk's bars, as a box turned along the slant, deeper along the road
	-- than it is wide; zebra stripes square across the road. (marksReach: theirs alone, in the look of the road with
	-- settings set, this one's by default)
	local function marksReach(skew: number, cw: boolean, stop: boolean, set: any?): number
		local look: any = set or S
		local slant = math.sqrt(1 + skew * skew) - 1
		return if stop then (tonumber(look.StopLineWidth) or DEFAULTS.StopLineWidth) / 2 * slant
			elseif not cw then 0
			elseif (look.CrosswalkStyle or DEFAULTS.CrosswalkStyle) == "Lines"
				then (tonumber(look.LineWidth) or DEFAULTS.LineWidth) * 0.75 * slant
			else math.abs(skew) * (tonumber(look.StripeWidth) or DEFAULTS.StripeWidth) / 2
	end
	-- (wide: that line's width, the Line Width by default: what the lines among the lanes are given their gaps by, each making up for its
	-- own there, see buildGenerated)
	local function reachPast(skew: number, cw: boolean, stop: boolean, wide: number?): number
		return math.abs(skew) * (wide or S.LineWidth) / 2 + marksReach(skew, cw, stop)
	end
	local function wantCrosswalk(other: any): boolean
		if other.rec.culdesac then
			-- (none into a cul-de-sac)
			return false
		elseif S.Crosswalks == "Always" then
			return true
		elseif S.Crosswalks == "Never" then
			return false
		end
		return (ctx.sidewalk[1] or ctx.sidewalk[-1] or other.sidewalk[1] or other.sidewalk[-1]) == true
	end
	-- every range in the road's own distances (see buildGenerated): its ramp openings, then its junctions'
	local all: any = {
		lineRanges = {}, barrierGaps = {}, shoulderGaps = {}, sidewalkGaps = {}, coreRanges = {}, medianGaps = {}, platformMouths = {},
		bikeRanges = {}, bikeOuter = {}, bikeLineGaps = {}, bikePast = {}, platformGaps = {}, parkingGaps = {}, standing = {},
		gates = {},
	}
	-- (side roads' mouths its bike lane crosses moved over at either side, see the Bike Crossings at the end)
	local shiftedMouths: { any } = {}
	local function add(field: string, side: number?, range: any)
		local list = all[field]
		if side then
			list[side] = list[side] or {}
			list = list[side]
		end
		table.insert(list, range)
	end
	for _, field in { "lineRanges", "barrierGaps", "shoulderGaps", "sidewalkGaps", "bikeRanges", "bikePast", "platformGaps" } do
		for side, list in (openings and openings[field]) or {} do
			for _, r in list do
				add(field, side, r)
			end
		end
	end
	-- (and what opens over the railway tracks crossing it, and stands by them: see Crossings.openings, standing)
	for _, field in { "bikeOuter", "bikeLineGaps", "parkingGaps", "standing" } do
		for side, list in (openings and openings[field]) or {} do
			for _, r in list do
				add(field, side, r)
			end
		end
	end
	for _, field in { "coreRanges", "medianGaps", "gates" } do
		for _, r in (openings and openings[field]) or {} do
			add(field, nil, r)
		end
	end
	-- (its driveways, and what's placed along it: see Driveways, Street)
	all.driveways = openings and openings.driveways
	all.street = openings and openings.street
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

	-- (how far over the road the marks being laid lie: on a raised crosswalk's top, see crosswalk)
	local lifted = 0
	-- marks on a stretch geo ({ pd, hp, W, across? }) at distance s along it (carried on straight past an open end: a
	-- junction's edge crossing at a slant lies past it on one side), `lateral` across (along geo.across where given: the
	-- marks at one junction lie across the road one way, never fanning out round a bend in it into one another)
	local function onSurface(geo: any, s: number, lateral: number): any
		local p, sg = roadPoint(geo, s)
		local q = p + (geo.across or sg.r) * lateral
		return Vector3.new(q.X, surfaceHeight(geo, q) + lifted, q.Z)
	end
	-- geo with its marks across the road as it lies at s
	local function acrossAt(geo: any, s: number): any
		local _, sg = roadPoint(geo, s)
		local r = Vector3.new(sg.r.X, 0, sg.r.Z)
		return { pd = geo.pd, hp = geo.hp, W = geo.W, across = if r.Magnitude > 1e-6 then r.Unit else nil, street = geo.street }
	end
	-- the surface's normal there (a marking lies on it, banked where it slopes across)
	local function normalAt(geo: any, s: number, lateral: number): any
		local across = onSurface(geo, s, lateral + 0.5) - onSurface(geo, s, lateral - 0.5)
		local along = onSurface(geo, s + 0.5, lateral) - onSurface(geo, s - 0.5, lateral)
		local n = across:Cross(along)
		if n.Y < 0 then
			n = -n
		end
		return if n.Magnitude > 1e-9 then n.Unit else Vector3.yAxis
	end
	-- How far a box from a to b (on the surface), width wide, strays past markLo at its a end and past markHi at its b end
	-- the road's own way across (round a bend, or turned along a slant, its corners can): what to take off each end.
	local function strays(geo: any, a: any, b: any, width: number): (number, number)
		local axis = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		if axis.Magnitude < 1e-6 then
			return 0, 0
		end
		local n = Vector3.new(-axis.Z, 0, axis.X).Unit * (width / 2)
		local lo, hi = math.huge, -math.huge
		for _, q in { a + n, a - n, b + n, b - n } do
			local l = geo.hp.project(q).lateral
			lo, hi = math.min(lo, l), math.max(hi, l)
		end
		return math.max(markLo - lo, 0), math.max(hi - markHi, 0)
	end
	-- (round an end's corner whose curb runs straight across to the major's edge - its edge passing that by, see
	-- junctionApproaches' approachCorners - while its marks are laid: { p, u, len, n (toward the sidewalk along it) }; none
	-- of them laid within half its width of that curb, or past it)
	local markClip: { any } = {}
	-- (whether any of points pts, of a mark width wide, lies past such a curb or within half that of it)
	local function nearCurb(pts: { any }, width: number): boolean
		for _, h in markClip do
			for _, q in pts do
				local v = Vector3.new(q.X - h.p.X, 0, q.Z - h.p.Z)
				local along = v:Dot(h.u)
				if along > -width and along < h.len + width and v:Dot(h.n) > -(width / 2 + 0.25) then
					return true
				end
			end
		end
		return false
	end
	-- A mark from a to b, width wide (see emitStrip), unless it reaches such a curb.
	local function markStrip(a: any, b: any, width: number, name: string, normal: any): number
		if nearCurb({ a, b }, width) then
			return 0
		end
		return emitStrip(model, src.white, a, b, width, Tuning.MARK_H, Tuning.MARK_TOP, name, normal)
	end
	-- a bar across the road from l0 to l1, depth along it, centred at s (where a junction's edge crosses at a slant,
	-- skew studs further along per stud right; or, skew a function following that edge round a bend, see slantFor: in
	-- pieces a few studs across, each straight between its ends on it), following the surface across
	local function bar(geo: any, s: number, depth: number, l0: number, l1: number, name: string, skew: any): number
		l0, l1 = math.max(l0, markLo), math.min(l1, markHi)
		if type(skew) == "function" then
			local function P(l: number): any
				return onSurface(geo, s + skew(s, l), l)
			end
			for _ = 1, 2 do
				local w = math.min(4, l1 - l0)
				if w < 0.05 then
					return 0
				end
				local cut0 = strays(geo, P(l0), P(l0 + w), depth)
				local _, cut1 = strays(geo, P(l1 - w), P(l1), depth)
				l0, l1 = l0 + cut0, l1 - cut1
			end
			if l1 - l0 < 0.05 then
				return 0
			end
			-- (one strip where it runs straight across, as along a straight road's edge)
			local mid = (l0 + l1) / 2
			local n = if math.abs(skew(s, mid) - (skew(s, l0) + skew(s, l1)) / 2) < 0.01
				then 1
				else math.max(1, math.ceil((l1 - l0) / 4))
			local made = 0
			for i = 0, n - 1 do
				local la, lb = l0 + (l1 - l0) * i / n, l0 + (l1 - l0) * (i + 1) / n
				local m = (la + lb) / 2
				made += markStrip(P(la), P(lb), depth, name, normalAt(geo, s + skew(s, m), m))
			end
			return made
		end
		local k = skew or 0
		for _ = 1, 2 do
			local cut0, cut1 = strays(geo, onSurface(geo, s + k * l0, l0), onSurface(geo, s + k * l1, l1), depth)
			l0, l1 = l0 + cut0, l1 - cut1
		end
		if l1 - l0 < 0.05 then
			return 0
		end
		local a, b = onSurface(geo, s + k * l0, l0), onSurface(geo, s + k * l1, l1)
		local mid = (l0 + l1) / 2
		return markStrip(a, b, depth, name, normalAt(geo, s + k * mid, mid))
	end
	-- (Stripe Direction Square To Crosswalk, it lying at a slant: each stripe square to it, from its one side to the other,
	-- spaced along it as Zebra stripes are straight across the road, none reaching past markLo or markHi; along(s, l):
	-- where its side through s on the centreline lies l across, see crosswalk)
	local function squareStripes(geo: any, s0: number, s1: number, l0: number, l1: number, along: (number, number) -> number): number
		local w, sm = S.StripeWidth, (s0 + s1) / 2
		local function flatAt(s: number, l: number): any
			local q = onSurface(geo, s, l)
			return Vector3.new(q.X, 0, q.Z)
		end
		-- (its middle across the road, finely: each point, the lateral there and how far along the middle it lies)
		local n = math.max(2, math.ceil((l1 - l0) / 0.25))
		local ls, pts, run = {}, {}, { 0 }
		for i = 0, n do
			local l = l0 + (l1 - l0) * i / n
			ls[i + 1], pts[i + 1] = l, flatAt(along(sm, l), l)
			if i > 0 then
				run[i + 1] = run[i] + (pts[i + 1] - pts[i]).Magnitude
			end
		end
		local total = run[n + 1]
		-- (t along its middle: the lateral there, the point, its way along it and across it (toward s1's side), and how
		-- deep it is square to it)
		local function at(t: number): (number, any, any, any, number)
			local i = 1
			while i < n and run[i + 1] < t do
				i += 1
			end
			local span = run[i + 1] - run[i]
			local f = if span > 1e-9 then math.clamp((t - run[i]) / span, 0, 1) else 0
			local l = ls[i] + (ls[i + 1] - ls[i]) * f
			local v = pts[i + 1] - pts[i]
			local T = if v.Magnitude > 1e-9 then v.Unit else Vector3.xAxis
			local N = Vector3.new(-T.Z, 0, T.X)
			local e = flatAt(along(s1, l), l) - flatAt(along(s0, l), l)
			if e:Dot(N) < 0 then
				N = -N
			end
			return l, pts[i]:Lerp(pts[i + 1], f), T, N, math.abs(e:Dot(N))
		end
		-- (how far a stripe at t would reach past markLo, and past markHi: its corners')
		local function past(t: number): (number, number)
			local _, p, T, N, depth = at(t)
			local lo, hi = math.huge, -math.huge
			for _, a in { -1, 1 } do
				for _, b in { -1, 1 } do
					local lat = geo.hp.project(p + T * (a * w / 2) + N * (b * depth / 2)).lateral
					lo, hi = math.min(lo, lat), math.max(hi, lat)
				end
			end
			return markLo - lo, hi - markHi
		end
		-- (the first and the last places along it one fits, by halving)
		local a, b = 0, total
		for _ = 1, 30 do
			local m = (a + b) / 2
			if (past(m)) <= 0 then
				b = m
			else
				a = m
			end
		end
		local tA = b
		a, b = 0, total
		for _ = 1, 30 do
			local m = (a + b) / 2
			if select(2, past(m)) <= 0 then
				a = m
			else
				b = m
			end
		end
		local tB = a
		if tB < tA then
			return 0
		end
		-- (spaced to fill it, the outermost where they first fit: as many as keep the gaps nearest Stripe Gap)
		local gap, width = S.StripeGap, tB - tA + w
		local count = math.max(1, math.floor((width + gap) / (w + gap)))
		if (width - (count + 1) * w) / count > 0 then
			local over, under = (width - count * w) / math.max(count - 1, 1), (width - (count + 1) * w) / count
			if count == 1 or math.abs(under - gap) < math.abs(over - gap) then
				count += 1
			end
		end
		if count > 1 then
			gap = (width - count * w) / (count - 1)
		end
		local first = tA + (width - (count * w + (count - 1) * gap)) / 2
		local made = 0
		for k = 0, count - 1 do
			local l, p, _, N, depth = at(first + k * (w + gap))
			local p0, p1 = p - N * (depth / 2), p + N * (depth / 2)
			made += markStrip(Vector3.new(p0.X, surfaceHeight(geo, p0) + lifted, p0.Z), Vector3.new(p1.X, surfaceHeight(geo, p1) + lifted, p1.Z),
				w, "Crosswalk", normalAt(geo, along(sm, l), l))
		end
		return made
	end
	-- (skew: as for bar, a number or a function)
	local function stripes(geo: any, s0: number, s1: number, l0: number, l1: number, skew: any): number
		local slant = skew or 0
		if S.CrosswalkStyle == "Lines" then
			local depth = S.LineWidth * 1.5
			return bar(geo, s0 + depth / 2, depth, l0, l1, "Crosswalk", slant)
				+ bar(geo, s1 - depth / 2, depth, l0, l1, "Crosswalk", slant)
		end
		-- (where a stripe through s on the centreline lies l across: at the slant, or following the edge)
		local function along(s: number, l: number): number
			return if type(slant) == "function" then s + slant(s, l) else s + slant * l
		end
		if S.StripeDirection ~= "Along Traffic" and (type(slant) == "function" or slant ~= 0) then
			return squareStripes(geo, s0, s1, l0, l1, along)
		end
		local w, gap, width = S.StripeWidth, S.StripeGap, l1 - l0
		-- (spaced to fill it, the outermost at its ends: as many as keep the gaps nearest Stripe Gap)
		local count = math.max(1, math.floor((width + gap) / (w + gap)))
		if count >= 1 and (width - (count + 1) * w) / count > 0 then
			local over, under = (width - count * w) / math.max(count - 1, 1), (width - (count + 1) * w) / count
			if count == 1 or math.abs(under - gap) < math.abs(over - gap) then
				count += 1
			end
		end
		if count > 1 then
			gap = (width - count * w) / (count - 1)
		end
		local start = l0 + (width - (count * w + (count - 1) * gap)) / 2 + w / 2
		local made = 0
		for k = 0, count - 1 do
			local lo, hi = math.max(start + k * (w + gap) - w / 2, markLo), math.min(start + k * (w + gap) + w / 2, markHi)
			-- (kept inside the edge lines all along, a straight stripe round a bend)
			for _ = 1, 2 do
				local l = (lo + hi) / 2
				if hi - lo <= 0.05 then
					break
				end
				local a, b = onSurface(geo, along(s0, l), l), onSurface(geo, along(s1, l), l)
				local axis = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
				local side = if axis.Magnitude > 1e-6 then Vector3.new(-axis.Z, 0, axis.X).Unit * ((hi - lo) / 2) else Vector3.zero
				-- (along both its sides: a bend in the road under it lies between its ends)
				local least, most = math.huge, -math.huge
				for t = 0, 1, 0.125 do
					for _, q in { a:Lerp(b, t) + side, a:Lerp(b, t) - side } do
						local at = geo.hp.project(q).lateral
						least, most = math.min(least, at), math.max(most, at)
					end
				end
				lo, hi = lo + math.max(markLo - least, 0), hi - math.max(most - markHi, 0)
			end
			if hi - lo > 0.05 then
				local l = (lo + hi) / 2
				made += markStrip(onSurface(geo, along(s0, l), l), onSurface(geo, along(s1, l), l), hi - lo, "Crosswalk",
					normalAt(geo, along((s0 + s1) / 2, l), l))
			end
		end
		return made
	end
	-- A crosswalk, all its depth from s0 to s1 (with Raised Crosswalks its ramps too: see Street.risen), from l0 to l1 across: raised, its
	-- stripes on top of that, from out0 to out1 across (out to the curbs: see curbSide) - or, `level`, on the road itself.
	local function curbSide(l: number, side: number): number
		-- (into the curb by a hair, or short of the road's own side)
		return l + side * (if ctx.sidewalk[side] then 0.02 else -2 * Tuning.LEVEL_STEP)
	end
	local function crosswalk(geo: any, s0: number, s1: number, l0: number, l1: number, skew: any, out0: number, out1: number, level: boolean?): number
		if rise <= 0 then
			return stripes(geo, s0, s1, l0, l1, skew)
		end
		local made = 0
		if not level then
			local slant = skew or 0
			made += StreetParts.raised(model, src.wedge, function(s: number, l: number): any
				return onSurface(geo, if type(slant) == "function" then s + slant(s, l) else s + slant * l, l)
			end, s0, s1, out0, out1, riseRamp, rise)
			lifted = rise
		end
		made += stripes(geo, s0 + riseRamp, s1 - riseRamp, l0, l1, skew)
		lifted = 0
		return made
	end
	-- the lanes traffic coming in moving `dir` along the road (1: forward) uses, across, or nil if none comes that way
	local function arriving(layout: any, dir: number): (number?, number?)
		if not S.TwoWay then
			if dir > 0 then
				return -layout.innerL, layout.innerR
			end
			return nil, nil
		end
		if dir > 0 then
			return layout.center + layout.median, layout.innerR
		end
		return -layout.innerL, layout.center - layout.median
	end
	-- Turn lanes on the approach where traffic arrives moving `dir` along the road (turn = { left, right, arrows, length },
	-- see roadJoins): its leftmost and rightmost lanes (as the drivers see them), counted from `edge` (the lateral offset
	-- of the arriving lanes' left side) toward `toRight` (the lateral sign of their right); nil if none.
	local function turnSpans(turn: any, dir: number): any
		local a, b = arriving(endLayout, dir)
		if not (turn and a and b) then
			return nil
		end
		local n = if S.TwoWay then S.LanesPerDirection else endLayout.lanes
		local left = math.clamp(math.floor(turn.left or 0), 0, n)
		local right = math.clamp(math.floor(turn.right or 0), 0, n - left)
		if left + right == 0 then
			return nil
		end
		return {
			left = left, right = right, n = n, w = endLayout.laneW, edge = if dir > 0 then a else b, toRight = dir,
			length = turn.length or 60, arrows = turn.arrows == true,
		}
	end
	-- the same with the lanes turning added on, bays widen's studs out each side (see junctionApproaches), `lanes` =
	-- { left, right, keep } of them: the left turns beside the middle (keep: the lanes going on moved out past them, the
	-- middle staying put; else the middle moved out for them), the right turns on the right
	local function bayTurns(turn: any, dir: number, widen: any, lanes: any): any
		local a, b = arriving(endLayout, dir)
		if not (turn and a and b) then
			return nil
		end
		local w = endLayout.laneW
		local left = if lanes then lanes.left else math.round(widen[-dir] / w)
		local right = if lanes then lanes.right else math.round(widen[dir] / w)
		local n = (if S.TwoWay then S.LanesPerDirection else endLayout.lanes) + left + right
		local edge = if lanes and lanes.keep then (if dir > 0 then a else b) elseif dir > 0 then a - widen[-1] else b + widen[1]
		-- (the turn lanes past a bike lane, a bike pocket (see Plan2.bikePocket): it lies between them and the lanes going
		-- on, bikeGaps = { after = how many lanes in from the edge, by = how wide })
		local gaps: { any } = {}
		local function beyond(side: number): number
			local _, outer = shoulderSpan(endLayout, side, true)
			return if outer and not endLayout.spans[side].out then outer + laneLineW / 2 - edgeLineAt(endLayout, side) else 0
		end
		if right > 0 and beyond(dir) > 0 and Plan2.bikePocket(lanes, widen, dir, dir, w) then
			table.insert(gaps, { after = n - right, by = beyond(dir) })
		end
		if not S.TwoWay and left > 0 and beyond(-dir) > 0 and Plan2.bikePocket(lanes, widen, -dir, dir, w) then
			edge -= dir * beyond(-dir)
			table.insert(gaps, { after = left, by = beyond(-dir) })
		end
		return {
			left = left, right = right, n = n, w = w, edge = edge, toRight = dir, length = turn.length or 60,
			arrows = turn.arrows == true, bikeGaps = gaps,
		}
	end
	-- Where the lines of those bays lie (lateral offsets: { off, style, side, group }, side = the side of the road it's on,
	-- group = "left" / "right", the bays' it parts): the one parting them from the lanes going on Solid, those among them
	-- lane lines (traffic moving dir arriving over a..b).
	local function bayLineOffsets(a: number, b: number, dir: number, widen: any, lanes: any): { any }
		local w, out = endLayout.laneW, {}
		-- (past a bike lane on that side, from its line out over it and the line of its own its outer side takes: a bike
		-- pocket, see Plan2.bikePocket; none past an emergency lane, nor beside one staying by the curb)
		local function past(side: number): number
			local _, outer = shoulderSpan(endLayout, side, true)
			return if outer and not endLayout.spans[side].out and Plan2.bikePocket(lanes, widen, side, dir, w)
				then outer + laneLineW / 2 - edgeLineAt(endLayout, side)
				else 0
		end
		if lanes and lanes.keep then
			local lt = lanes.left * w
			for k = 1, lanes.left do
				table.insert(out, {
					off = (if dir > 0 then a else b) + dir * k * w, style = if k == lanes.left then "Solid" else S.LaneLines, side = dir,
					group = "left",
				})
			end
			for k = 0, lanes.right - 1 do
				table.insert(out, {
					off = (if dir > 0 then b else a) + dir * (lt + past(dir) + k * w), style = if k == 0 then "Solid" else S.LaneLines,
					side = dir, group = "right",
				})
			end
			return out
		end
		for _, side in { 1, -1 } do
			local beyond = if side == dir or not S.TwoWay then past(side) else 0
			for k = 0, math.round(widen[side] / w) - 1 do
				table.insert(out, {
					off = (if side > 0 then b else a) + side * (beyond + k * w), style = if k == 0 then "Solid" else S.LaneLines,
					side = side, group = if side == dir then "right" else "left",
				})
			end
		end
		return out
	end
	-- (how far the middle of the road, and the lanes going on, move over by bays: see lineShift in buildGenerated)
	local function bayShifts(widen: any, dir: number, lanes: any): (number, number)
		if lanes and lanes.keep then
			return 0, dir * lanes.left * endLayout.laneW
		end
		return if S.TwoWay then (if dir > 0 then -widen[-1] else widen[1]) else 0, 0
	end
	-- (how far a line between two lanes `off` across the road moves over in bays widen's for traffic moving dir, as
	-- buildGenerated's lineShift has it)
	local function bayShiftAt(widen: any, dir: number, lanes: any, off: number): number
		local a, b = arriving(endLayout, dir)
		if not (widen and a and b) then
			return 0
		end
		local _, laneBy = bayShifts(widen, dir, lanes)
		return if off < a - 1e-3 then -widen[-1] elseif off > b + 1e-3 then widen[1] else laneBy
	end
	-- the lane lines where turn lanes part from the through lanes (lateral offsets)
	local function turnLines(sp: any): { number }
		local out = {}
		if sp.left > 0 and sp.left < sp.n then
			table.insert(out, sp.edge + sp.toRight * sp.left * sp.w)
		end
		if sp.right > 0 and sp.right < sp.n and sp.n - sp.right ~= sp.left then
			table.insert(out, sp.edge + sp.toRight * (sp.n - sp.right) * sp.w)
		end
		return out
	end
	-- (the arrows' heads: a wedge in the line's look)
	local arrowWedge: any = nil
	local function whiteWedge(): any
		if not arrowWedge then
			local base = src.white.base
			arrowWedge = Instance.new("WedgePart")
			arrowWedge.Color, arrowWedge.Material = base.Color, base.Material
			arrowWedge.MaterialVariant = base.MaterialVariant
			arrowWedge.TopSurface = Enum.SurfaceType.Smooth
			arrowWedge.BottomSurface = Enum.SurfaceType.Smooth
			arrowWedge = finishBase(arrowWedge, true)
		end
		return arrowWedge
	end
	-- Lane-use arrow shapes (Entry Arrow Style, see turnArrows), in units: u along the way traffic moves, v toward its
	-- left; strips { u0, v0, u1, v1 } and bent strokes (polylines) 0.5 wide, heads (triangles), branches (strokes leaving a
	-- bent one, a little over it where they overlap) and where the island's dot goes { u, v, radius }. A straight branch
	-- leaves a stroke square from its side, so the two don't overlap.
	-- (a fish-hook, hook / hookHead: the stem bulging right, then curling left round the island's dot into a head
	-- pointing left)
	local LANE_SHAPES: any = {
		left = {
			strips = { { -3, 0, 1.25, 0 }, { 1, 0.25, 1, 1.6 } },
			heads = { { { 0.1, 1.6 }, { 1.9, 1.6 }, { 1, 2.9 } } },
			dot = { -1, 1, 0.45 },
		},
		hookStem = { { -2.4, 0 }, { -1.2, 0 }, { -0.3, -0.45 }, { 0.9, -0.5 }, { 1.7, -0.2 }, { 2.2, 0.3 }, { 2.2, 0.75 } },
		hookHead = { { 1.3, 0.75 }, { 3.1, 0.75 }, { 2.2, 2.05 } },
	}
	LANE_SHAPES.hook = { polys = { LANE_SHAPES.hookStem }, heads = { LANE_SHAPES.hookHead }, dot = { 0.4, 0.55, 0.4 } }
	-- (the shaft going on, a straight head on it, and a branch each way it may turn (side 1: left), square off it; with no
	-- way straight on, the turns branching off its end instead; the hooked kind's left turn the fish-hook, straight on
	-- branching off it from its bulge)
	local function laneShape(left: boolean, right: boolean, hooked: boolean, straight: boolean): any
		local shape: any = { strips = {}, polys = {}, heads = {}, branches = {} }
		local function branch(u: number, v0: number, side: number)
			table.insert(shape.strips, { u, v0 + side * 0.25, u, v0 + side * 1.6 })
			table.insert(shape.heads, { { u - 0.9, v0 + side * 1.6 }, { u + 0.9, v0 + side * 1.6 }, { u, v0 + side * 2.9 } })
		end
		if hooked and left then
			table.insert(shape.polys, LANE_SHAPES.hookStem)
			table.insert(shape.heads, LANE_SHAPES.hookHead)
			if straight then
				table.insert(shape.branches, { { 0.9, -0.5 }, { 2.6, -0.5 } })
				table.insert(shape.heads, { { 2.6, -1.4 }, { 2.6, 0.4 }, { 3.9, -0.5 } })
			end
			shape.dot = { 0.4, 0.55, 0.4 }
			if right then
				branch(-1.9, 0, -1)
			end
			return shape
		end
		local at = if straight then -0.9 else 1
		table.insert(shape.strips, { -3, 0, if straight then 0.6 else 1.25, 0 })
		if straight then
			table.insert(shape.heads, { { 0.6, -0.9 }, { 0.6, 0.9 }, { 1.9, 0 } })
		end
		if left then
			branch(at, 0, 1)
			shape.dot = if straight then { -2.4, 1, 0.4 } else LANE_SHAPES.left.dot
		end
		if right then
			branch(at, 0, -1)
		end
		return shape
	end
	local dotBase: any = nil
	-- an arrow in each turn lane a little back from the stop line at `back` (traffic moving dir; skew: see bar, a number or
	-- a function): a shaft, then a bar and a head toward the way it turns, lying on the surface (geo, see onSurface),
	-- centred in the lane and sized to it; and (sp.entry: into a roundabout with Entry Arrows) by its style (sp.style):
	-- Right Turn, one turning right onto the ring, the way its traffic goes round, in each lane coming in without one of
	-- its own; Lane Use, in every lane coming in one showing its ways on round it (a turn lane its turn, the others every
	-- exit they can take, see the lanes below: one arrow, a branch for each), Fish-Hook the
	-- same with a left turn's arrow hooking round the island, and (sp.dot) the island's dot beside every arrow's left turn
	-- round it, whichever lane it's in (the outer lanes' too, where they can go on round to the left)
	local function turnArrows(geo: any, sp: any, back: number, dir: number, skew: any): number
		if not (sp.arrows or sp.entry) then
			return 0
		end
		whiteWedge()
		local made = 0
		-- (drawn 3.15 wide and 4.9 long at size 1: the shaft at v = -1.3, the head's tip at v = 1.6)
		local size = math.clamp((sp.w - laneLineW) * 0.55 / 3.15, 0.25, 2.5)
		local slant = skew or 0
		local laneUse = sp.entry and (sp.style == "Lane Use" or sp.style == "Fish-Hook")
		local lanes = {}
		for k = 1, sp.n do
			local way = if (sp.arrows or laneUse) and k <= sp.left then -1
				elseif (sp.arrows or laneUse) and k > sp.n - sp.right then 1
				elseif laneUse then 0
				elseif sp.entry then 1
				else nil
			if way then
				-- (a lane going on: the ways on round the ring it can take (sp.exits, see Ring.exits): the right-most lanes join
				-- its outer lane, from which every exit can be reached, each lane further left the next lane in (lanes past its
				-- innermost that one), from which the exits from the next one round on can, crossing those outside it; but
				-- those a turn lane of its own takes; a lane left none of its own takes whichever there are, and with no way
				-- on at all the arrow turning onto the ring. With no ring to go by: straight on, and left / right where it's
				-- the outermost going on and no turn lane does)
				local shape: any = nil
				if laneUse and way == 0 then
					local left, right, straight = k == 1 and sp.left == 0, k == sp.n and sp.right == 0, true
					local ways, exits = sp.ways, sp.exits
					if ways and exits and #exits > 0 then
						local from = math.min(sp.n - k + 1, math.max(sp.ringLanes or 1, 1), #exits)
						local can: any = { left = false, straight = false, right = false }
						for i, e in exits do
							can[e.way] = can[e.way] or i >= from
						end
						left, right, straight = can.left and sp.left == 0, can.right and sp.right == 0, can.straight
						if not (left or right or straight) then
							left, right, straight = can.left, can.right, can.straight
						end
					elseif ways then
						left, right, straight = left and ways.left, right and ways.right, ways.straight
						if not (left or right or straight) then
							left, right = ways.left, ways.right
						end
					end
					if left or right or straight then
						shape = laneShape(left, right, sp.style == "Fish-Hook", straight)
					else
						way = 1
					end
				elseif laneUse and way < 0 then
					shape = if sp.style == "Fish-Hook" then LANE_SHAPES.hook else LANE_SHAPES.left
				end
				table.insert(lanes, { k, way, shape })
			end
		end
		for _, lane in lanes do
			-- (and past any bike lane between it and the edge, see bayTurns)
			local past = 0
			for _, g in sp.bikeGaps or {} do
				past += if lane[1] > g.after then g.by else 0
			end
			local mid, way, shape = sp.edge + sp.toRight * ((lane[1] - 0.5) * sp.w + past), lane[2], lane[3]
			-- (following a junction's edge round a bend, see slantFor: where it lies across this lane, and its slant there)
			local at = if type(slant) == "function"
				then back + slant(back, mid) - dir * (S.StopLineGap + S.StopLineWidth + 2
					+ (1.9 + 1.6 * math.abs(slant(back, mid + 0.5) - slant(back, mid - 0.5))) * size)
				else back + slant * mid - dir * (S.StopLineGap + S.StopLineWidth + 2 + (1.9 + 1.6 * math.abs(slant)) * size)
			-- (clear of a crosswalk or a speed bump placed there: back before it, where its lane still is one)
			local room = true
			for _ = 1, 4 do
				room = true
				for _, it in geo.street or {} do
					local lo, hi = math.min(at - dir * 3.3 * size, at + dir * 2.2 * size), math.max(at - dir * 3.3 * size, at + dir * 2.2 * size)
					for _, r in if it.kind == "Crosswalk" or it.kind == "Speed Bump" then it.spans else {} do
						if room and it.from < hi and it.to > lo and r[1] < mid + sp.w / 2 and r[2] > mid - sp.w / 2 then
							at, room = (if dir > 0 then it.from else it.to) - dir * (2.2 * size + 0.5), false
						end
					end
				end
			end
			if not room or math.abs(at - back) > math.max(tonumber(sp.length) or 60, 20) then
				continue
			end
			local function lifted(q: any): any
				return q + Vector3.yAxis * Tuning.MARK_TOP
			end
			if shape then
				-- (scaled to the room the turn arrows take, no longer and lane-width wide at most, its front where theirs is
				-- and its middle in the lane's)
				local uLo, uHi, vLo, vHi = math.huge, -math.huge, math.huge, -math.huge
				local function reach(u: number, v: number, r: number?)
					uLo, uHi = math.min(uLo, u - (r or 0)), math.max(uHi, u + (r or 0))
					vLo, vHi = math.min(vLo, v - (r or 0.25)), math.max(vHi, v + (r or 0.25))
				end
				for _, s in shape.strips or {} do
					reach(s[1], s[2])
					reach(s[3], s[4])
				end
				for _, list in { shape.polys or {}, shape.heads or {}, shape.branches or {} } do
					for _, pts in list do
						for _, q in pts do
							reach(q[1], q[2])
						end
					end
				end
				local dot = if sp.dot then shape.dot else nil
				if dot then
					reach(dot[1], dot[2], dot[3])
				end
				local f = math.min(size, size * 4.9 / (uHi - uLo), math.max(sp.w - laneLineW, 0.5) * 0.8 / (vHi - vLo))
				local vMid = (vLo + vHi) / 2
				local function P(u: number, v: number): any
					return onSurface(geo, at + dir * (1.9 * size + (u - uHi) * f), mid - sp.toRight * (v - vMid) * f)
				end
				local normal = normalAt(geo, at, mid)
				for _, s in shape.strips or {} do
					made += emitStrip(model, src.white, P(s[1], s[2]), P(s[3], s[4]), 0.5 * f, Tuning.MARK_H, Tuning.MARK_TOP, "TurnArrow", normal)
				end
				for k, list in { shape.polys or {}, shape.branches or {} } do
					for _, pts in list do
						local poly = table.create(#pts)
						for i, q in pts do
							poly[i] = P(q[1], q[2])
						end
						-- (a branch a little over the stroke it leaves, clear of both heights that one's runs take)
						made += emitPolyline(model, src.white, poly, false, 0.5 * f, table.create(#poly, 0),
							Tuning.MARK_TOP + (if k == 2 then 0.0025 else 0), "TurnArrow")
					end
				end
				for _, t in shape.heads or {} do
					made += emitTriangle(model, arrowWedge, lifted(P(t[1][1], t[1][2])), lifted(P(t[2][1], t[2][2])),
						lifted(P(t[3][1], t[3][2])), Tuning.MARK_H, "TurnArrow")
				end
				if dot then
					if not dotBase then
						local base = src.white.base
						dotBase = finishBase(Instance.new("Part"), true)
						dotBase.Shape = Enum.PartType.Cylinder
						dotBase.Color, dotBase.Material, dotBase.MaterialVariant = base.Color, base.Material, base.MaterialVariant
						dotBase.TopSurface, dotBase.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
					end
					local c = P(dot[1], dot[2])
					local up = normal
					local r0 = Vector3.new(-up.Z, 0, up.X)
					local across = if r0.Magnitude > 1e-6 then r0.Unit else Vector3.xAxis
					local p = dotBase:Clone()
					p.Name = "TurnArrow"
					p.Size = Vector3.new(Tuning.MARK_H, 2 * dot[3] * f, 2 * dot[3] * f)
					p.CFrame = CFrame.fromMatrix(c + up * (Tuning.MARK_TOP - Tuning.MARK_H / 2), up, across)
					p.Parent = model
					made += 1
				end
				continue
			end
			-- (u along the way traffic moves, v toward the way it turns)
			local function P(u: number, v: number): any
				return onSurface(geo, at + dir * u * size, mid + sp.toRight * way * (v - 1.3) * size)
			end
			made += emitStrip(model, src.white, P(-3, 0), P(1.25, 0), 0.5 * size, Tuning.MARK_H, Tuning.MARK_TOP, "TurnArrow",
				normalAt(geo, at, mid))
			made += emitStrip(model, src.white, P(1, 0.25), P(1, 1.6), 0.5 * size, Tuning.MARK_H, Tuning.MARK_TOP, "TurnArrow",
				normalAt(geo, at + dir * size, mid))
			made += emitTriangle(model, arrowWedge, lifted(P(0.1, 1.6)), lifted(P(1.9, 1.6)), lifted(P(1, 2.9)), Tuning.MARK_H, "TurnArrow")
		end
		return made
	end

	-- Guide Lines: dashed lines through a junction, each from where this road's marks begin across one of its ways in,
	-- at a boundary between two of its lanes going the same way, along a curve (Plan2.guideCurve) to the boundary
	-- between the lanes they go on in on the road they go into, where that road's marks begin. A little over the other
	-- marks (level: how far, each kind its own), so none lie in one plane with them where they cross.
	local guides = S.GuideLines ~= "None" and not src.textured
	-- (the lanes traffic moving dir along road c uses: across it, their side on its left and on its right, how many and
	-- how wide; nil where none go that way)
	local function lanesOf(c: any, dir: number): (number?, number?, number, number)
		local L = c.layout
		if not L or c.template then
			return nil, nil, 0, 0
		elseif c.twoWay then
			if dir > 0 then
				return L.center + L.median, L.innerR, c.perDir, L.laneW
			end
			return L.center - L.median, -L.innerL, c.perDir, L.laneW
		elseif dir > 0 then
			return -L.innerL, L.innerR, L.lanes, L.laneW
		end
		return nil, nil, 0, 0
	end
	local function guideLine(J: any, p0: any, d0: any, p1: any, d1: any, level: number): number
		local pts = Plan2.guideCurve(J, p0, d0, p1, d1)
		if #pts < 2 then
			return 0
		end
		return (emitDashed(model, src.white, pts, false, laneLineW, 3, 3, table.create(#pts, 0), nil, Tuning.MARK_TOP + 0.003 * level,
			"GuideLine"))
	end
	-- (across this road, the boundary between two of its turn lanes, sp: see turnSpans: the k-th from their side by the
	-- middle, left turns, or from their side by the edge, right turns: way > 0)
	local function turnBoundary(sp: any, k: number, way: number): number
		local i = if way < 0 then k else sp.n - k
		local past = 0
		for _, g in sp.bikeGaps or {} do
			past += if i > g.after then g.by else 0
		end
		return sp.edge + sp.toRight * (i * sp.w + past)
	end
	-- (how far back from its end the marks of a road stopping here at approach ap begin, its crosswalk's near side: past
	-- both its corners' curb returns, or its end's slant, see the stretch loop; or without one, where its lines go on;
	-- with its Crosswalk Path Follow Intersection, along this road's edge, at l1 across it (to its right, its traffic
	-- going out), as far back as clears its corners there; Corner To Corner, a stud in from that edge, but round a slip
	-- lane's island. near: where its marks begin even without a crosswalk, its stop line's near side, not where its lines
	-- go on past that)
	local function marksBack(ap: any, l1: number?, near: boolean?): number
		local m, mset = ap.minor, ap.minor.rec.settings
		local mode = mset.Crosswalks or DEFAULTS.Crosswalks
		local walks = mode == "Always" or (mode ~= "Never"
			and (m.sidewalk[1] or m.sidewalk[-1] or ctx.sidewalk[1] or ctx.sidewalk[-1]) == true)
		local stopsAt = if (mset.StopLines or DEFAULTS.StopLines) ~= "None"
			then (tonumber(mset.StopLineGap) or DEFAULTS.StopLineGap) + (tonumber(mset.StopLineWidth) or DEFAULTS.StopLineWidth)
			else 0
		local path = junctionPath(ap)
		if path ~= "Straight Across" and l1 then
			local fwd = ap.dIn * ap.dirIn
			local rM, away, along = Vector3.new(-fwd.Z, 0, fwd.X), -flatUnit(ap.dIn), flatUnit(ap.along)
			local cross = along:Dot(rM)
			if math.abs(cross) > 0.25 then
				-- (the marks' near side a line along this road's edge, ratio studs further back per stud across; clear of the
				-- crosswalk's stripes' or bars' square ends there, and the line's own, reaching past that slant: see reachPast)
				local ratio = along:Dot(away) / cross
				local e = Vector3.new(ap.e.X, 0, ap.e.Z)
				local d0 = 1
				local boxed = path == "Corner To Corner" and not ctx.roundabout and not hasSlip(ap)
				for _, c in (if walks and not boxed then ap.corners else {}) do
					local q = Vector3.new(c.tM.X, 0, c.tM.Z) - e
					d0 = math.max(d0, q:Dot(away) - q:Dot(rM) * ratio)
				end
				return d0 + l1 * ratio
					+ (if walks then -(math.abs(ratio) * laneLineW / 2 + marksReach(ratio, true, false, mset))
						elseif near then 0
						else stopsAt)
			end
		end
		local across = math.abs(ap.along:Dot(Vector3.new(-ap.dIn.Z, 0, ap.dIn.X)))
		local back = 1 + (if across > 0.05 then math.abs(ap.along:Dot(ap.dIn)) / across * m.W / 2 else 0)
		if walks then
			for _, c in ap.corners do
				back = math.max(back, (Vector3.new(c.tM.X, 0, c.tM.Z) - Vector3.new(ap.e.X, 0, ap.e.Z)):Dot(-ap.dIn))
			end
			return back
		end
		return back + (if near then 0 else stopsAt)
	end
	-- (Diagonal Crosswalks, the road running through's: whether they cross the junction way in ap meets it at, where roads
	-- join that road on both sides there, none with a slip lane, and it lays crosswalks there (see wantCrosswalk); every
	-- corner there then has its own ramp, for them, see emitCorner)
	local function diagonalsAt(ap: any): boolean
		local J = ap.major
		local set = J.rec.settings
		if set.DiagonalCrosswalks ~= true or J.roundabout then
			return false
		end
		local mode = set.Crosswalks or DEFAULTS.Crosswalks
		local sides, walks = {}, mode == "Always"
		for _, a in ap.j.hubAps or { ap } do
			if hasSlip(a) then
				return false
			end
			sides[a.side] = true
			walks = walks
				or (mode ~= "Never" and (J.sidewalk[1] or J.sidewalk[-1] or a.minor.sidewalk[1] or a.minor.sidewalk[-1]) == true)
		end
		return walks and sides[1] == true and sides[-1] == true
	end
	-- (Crosswalk Path Corner To Corner, the road running through's: whether its crosswalk at an end of the junction way in
	-- ap meets it at lands on corner c's curb return, where its side meets that road's curb (see overReturn), as its legs
	-- lay them (see legCorners and legEnd: not at an end round a slip lane's island, straight across there): then the
	-- corner's own ramp serves it, not one along that road's straight curb (see the legs' ramps), whatever the way in's
	-- own Crosswalk Path; only where that road lays crosswalks there (see wantCrosswalk))
	local function boxedOnto(ap: any, c: any): boolean
		local J = ap.major
		local set = J.rec.settings
		if junctionPath(ap) ~= "Corner To Corner" or J.roundabout or c.between or c.slip then
			return false
		end
		local aps = ap.j.hubAps or { ap }
		local mode = set.Crosswalks or DEFAULTS.Crosswalks
		local walks = mode == "Always"
		for _, a in aps do
			walks = walks
				or (mode ~= "Never" and (J.sidewalk[1] or J.sidewalk[-1] or a.minor.sidewalk[1] or a.minor.sidewalk[-1]) == true)
		end
		if not walks then
			return false
		end
		local totalJ = J.hp.total
		local function along(_: any, q: any): number
			local s = J.hp.project(q).s
			if J.hp.closed then
				s = ap.sJ + ((s - ap.sJ + totalJ / 2) % totalJ - totalJ / 2)
			end
			return s
		end
		local depth = Street.walkDepth(set)
		local l = ap.side * J.W / 2
		local lows, highs = legCorners(aps, along, true)
		for i, ends in { lows, highs } do
			local dir = if i == 1 then 1 else -1
			if #ends == 0 then
				continue
			end
			local k, at, slip = legEnd(ends, dir, function(s: number): any
				local _, sg = J.hp.point(s)
				return sg
			end)
			if not slip and overReturn(ap, c, at + k * l, at - dir * depth + k * l, along) then
				return true
			end
		end
		return false
	end
	-- Median End Sidewalk (refuge: the setting, where this road has an island, see prepareSources): where its island stops
	-- by a crosswalk across it from `edge` back (traffic moving dir reaching the junction there; by(s, l): how much further
	-- along than s the crosswalk's side through s lies l across), the island's middle c0 across the road there (moved over
	-- with any bays): short of the crosswalk, its end paved; With Ramps, on across it (its stripes either side, see marks)
	-- and its end paved from as far back, each side a ramp up onto it from the crosswalk (Plan2.rampSpan's span along that
	-- side), its half of the paved end left out there. Past where it stops, a gap on to `inner`; all clear of the marks'
	-- slant across the island and what their square ends reach past it (reach, see marksReach). Into opts, as buildGenerated
	-- has them; returns { ramps = { side, r0, r1, F, l }, gap = the island's span across the road, and the half stud its
	-- ramps' flares reach past its sides under the road, With Ramps }.
	local refuge: string? = if src.median and src.median.paved then S.MedianEnd else nil
	local function refugeAt(opts: any, edge: number, dir: number, by: (number, number) -> number, c0: number, inner: number, reach: number): any
		local isl = endLayout.island :: number
		local raised = refuge == "Sidewalk With Ramps"
		-- (where the crosswalk's side through s reaches furthest out from the junction across the island, or furthest in)
		local function extreme(s: number, outward: boolean): number
			local a, b = s + by(s, c0 - isl), s + by(s, c0 + isl)
			return if (dir > 0) == outward then math.min(a, b) else math.max(a, b)
		end
		local outS = extreme(edge - dir * cwDepth, true) - dir * (reach + 0.05)
		local stopAt = if raised then extreme(edge, false) + dir * (reach + 0.05) else outS
		table.insert(opts.islandGaps, { math.min(stopAt, inner), math.max(stopAt, inner), "Gap" })
		local far = outS - dir * 0.75 * cwDepth
		table.insert(opts.islandPaved, { math.min(far, stopAt), math.max(far, stopAt), "Gap" })
		local out: any = {
			ramps = {}, gap = if raised then { c0 - isl - 0.75, c0 + isl + 0.75, sides = { c0 - isl + 0.02, c0 + isl - 0.02 } } else nil,
		}
		-- (where a ramp fits: half the island's width at least a stud, see Plan2.walkRamp)
		local rampable = raised and rise <= 0 and src.median.ramp and Plan2.rampDepth(src.median.ramp, 0) >= 0.5
		for _, sd in (if rampable then { -1, 1 } else {}) do
			local l = c0 + sd * isl
			local b0, b1 = edge - dir * cwDepth, edge
			b0, b1 = b0 + by(b0, l), b1 + by(b1, l)
			local r0, r1, F = Plan2.rampSpan(math.min(b0, b1), math.max(b0, b1))
			if r0 and r1 and F then
				opts.islandRamps[sd] = opts.islandRamps[sd] or {}
				table.insert(opts.islandRamps[sd], { r0 - F, r1 + F, "Gap" })
				table.insert(out.ramps, { side = sd, r0 = r0, r1 = r1, F = F, l = l })
			end
		end
		return out
	end
	-- (this road's ends at junctions, for its lines carried straight across them: { en, geo }; those lines: the ones
	-- between lanes going the same way)
	local crossing: { any } = {}
	-- (where an end's marks begin l across it: at its base, or following the edge, as far along as they slant there and
	-- clear of them, the outermost's square ends and a line's own reaching past that slant: see reachPast)
	local function marksFrom(en: any, l: number): number
		return if en.follow then en.base + en.slant(en.base, l) + en.dir * en.reachIn else en.base
	end
	local throughLines: { number } = {}
	for _, line in (if guides and S.GuideLines == "Turns And Straight" then markingLines(src.barrier and src.barrier.width,
		src.medianBarrier and src.medianBarrier.width) else {}) do
		-- (a transit or HOV lane's own line once, where the lane line lies: see Lanes.reservedLines)
		if not line[3] and not line[4] and not line.bike and not line.extra then
			table.insert(throughLines, line.boundary or line[1])
		end
	end

	local stretches: { any } = if #joins.cuts > 0 then roadStretches(ctx, joins.cuts) else { { s0 = 0, whole = true } }
	local reach = S.Width / 2 * math.tan(math.rad(S.MiterLimit) / 2)
	for _, st in stretches do
		local spd: any = ctx.pd
		local twisting: { any } = {}
		if not st.whole then
			local pts, tw = stretchPath(ctx, st)
			if not pts then
				stats.crowded += 1
				continue
			end
			if stubOf(ctx, st) then
				stats.lengthened += 1
			end
			spd = pathData(pts, false, reach)
			-- (banked as the road is there: see Banking)
			Banking.carry(spd, ctx.pd)
			twisting = tw
		end
		local hp2 = if st.whole then ctx.hp else pathHelper(spd)
		local len, shiftBy = hp2.total, if st.whole then 0 else st.s0
		local loops = if closed and not st.whole then { -total, 0, total } else { 0 }
		local opts: any = {
			lineRanges = {}, barrierGaps = {}, shoulderGaps = {}, sidewalkGaps = {}, coreRanges = {}, medianGaps = {},
			platformMouths = {}, follow = {}, turnRanges = {}, bayLines = {}, slab = openings and openings.slab,
			bikeRanges = {}, bikeOuter = {}, bikeLineGaps = {}, bikePast = {}, platformGaps = {}, parkingGaps = {}, standing = {},
			ring = ctx.roundabout ~= nil,
			-- (Median End Sidewalk: see refugeAt)
			islandGaps = if refuge then {} else nil, islandPaved = if refuge then {} else nil,
			islandRamps = if refuge then {} else nil,
		}
		-- an open end of the road's carrying on into another road, end to end (see resolveLinks): a stretch cut short by a
		-- junction lays its piece there as the road laid out whole does (the other road was matched to that)
		if openings and not closed then
			if not st.start and st.s0 <= 1e-6 then
				opts.linkStart, opts.followStart = openings.linkStart, openings.followStart
			end
			if not st.finish and (st.s1 or total) >= total - 1e-6 then
				opts.linkFinish, opts.followFinish = openings.linkFinish, openings.followFinish
			end
			opts.merge = openings.merge
			if not st.whole and (opts.linkStart or opts.linkFinish) then
				local segs = ctx.pd.segs
				opts.linkLevels = { start = segs[1].level, finish = segs[#segs].level }
			end
		end
		-- the joints twisting the road into a major road's fall across a junction end (see stretchPath): each
		-- cross-section takes its share of that fall
		for _, tw in twisting do
			for v, p in spd.path do
				if (p - tw.at).Magnitude < 1e-3 then
					local J, share, level = tw.ap.major, tw.share, p.Y
					opts.follow[v] = function(q: any): number
						return level + share * (surfaceHeight(J, q) - level)
					end
					break
				end
			end
		end
		local function place(into: any, r: any)
			for _, k in loops do
				local lo, hi = r[1] - shiftBy + k, r[2] - shiftBy + k
				if hi > 0 and lo < len then
					local copy = table.clone(r)
					copy[1], copy[2] = lo, hi
					-- (a level crossing's: where the track lies along this stretch, see Crossings.openings)
					if r.s then
						local by = k - shiftBy
						copy.s = r.s + by
						if by ~= 0 then
							copy.trim = function(to: number, way: number): number
								return r.trim(to - by, way) + by
							end
						end
					end
					table.insert(into, copy)
				end
			end
		end
		for field, value in all do
			if field == "coreRanges" or field == "medianGaps" or field == "gates" or field == "driveways" or field == "street" then
				opts[field] = opts[field] or {}
				for _, r in value do
					place(opts[field], r)
				end
			else
				for side, list in value do
					opts[field][side] = opts[field][side] or {}
					for _, r in list do
						place(opts[field][side], r)
					end
				end
			end
		end
		-- its junction ends: the edge stops at each corner's curb return, the lines before the crosswalk and stop
		-- line, and its last piece lies on the major road's surface, its end along that road's edge
		local ends: { any } = {}
		if not st.whole then
			spd.ends = {}
			local nP = #spd.path
			-- distance along the stretch of a point beside its end piece (on past the end, where a line runs on to the
			-- major road's edge)
			local function alongEnd(q: any, atEnd: boolean): number
				local sg = if atEnd then spd.segs[#spd.segs] else spd.segs[1]
				local fx, fz = sg.d.X, sg.d.Z
				local t = ((q.X - sg.a.X) * fx + (q.Z - sg.a.Z) * fz) / math.max(fx * fx + fz * fz, 1e-9)
				return (if atEnd then hp2.cum[#spd.segs] else 0) + t
			end
			-- Where marks across the stretch through s (on its centreline) lie l studs right of it, as how much further along
			-- than s: at the end's slant skew; or, following the edge of the road ap meets (Crosswalk Path Follow
			-- Intersection), round a bend in it too: where that road's centreline lies as far off as from s (a roundabout's
			-- middle, its ring a circle), looked for from the slant's guess on (traffic moving dir comes nearer it going
			-- along), then halving the span it's in (the slant's guess where it isn't found within reach)
			local function slantFor(ap: any, dir: number, skew: number, follow: boolean): (number, number) -> number
				if not follow then
					return function(_: number, l: number): number
						return skew * l
					end
				end
				local J, side = ap.major, ap.side
				-- (round a roundabout, the ring as the circle it stands for, not its sides: as far from its middle)
				local center = J.roundabout and J.roundabout.center
				local geoEnd = { pd = spd, hp = hp2, W = ctx.W }
				local reachJ = ctx.W + (J.W or 0) + 50
				local memo: { [string]: number } = {}
				local function off(s: number, l: number): number
					local p, sg = roadPoint(geoEnd, s)
					local q = p + sg.r * l
					if center then
						return Vector3.new(q.X - center.X, 0, q.Z - center.Z).Magnitude
					end
					return side * J.hp.project(q).lateral
				end
				return function(s: number, l: number): number
					if math.abs(l) < 1e-6 then
						return 0
					end
					local key = s .. "|" .. l
					local known = memo[key]
					if known then
						return known
					end
					local want = off(s, 0)
					-- (u: studs further along, toward the road it meets; gap(u) > 0 short of it, < 0 past it)
					local function gap(u: number): number
						return off(s + dir * u, l) - want
					end
					local u = dir * skew * l
					local step = math.max(1, math.abs(l) / 4)
					local a, b = u, u
					if gap(u) >= 0 then
						b = u + step
						while gap(b) > 0 do
							a, step = b, step * 2
							if step > reachJ then
								return skew * l
							end
							b = a + step
						end
					else
						a = u - step
						while gap(a) < 0 do
							b, step = a, step * 2
							if step > reachJ then
								return skew * l
							end
							a = b - step
						end
					end
					for _ = 1, 40 do
						local m = (a + b) / 2
						if gap(m) >= 0 then
							a = m
						else
							b = m
						end
						if b - a < 1e-4 then
							break
						end
					end
					local by = dir * (a + b) / 2
					memo[key] = by
					return by
				end
			end
			for _, info in { { st.start, -1 }, { st.finish, 1 } } do
				local ap, dir = info[1], info[2]
				if ap then
					-- The major road's edge crosses the end at a slant: at l studs right of the centerline it lies skew * l
					-- further along than the end. Into a roundabout its yield line and the lines' ends follow it, a stud back from
					-- it (see Ring.entryMarks). Elsewhere the crosswalk and stop line lie square across the road, clear of it
					-- (base moved back), and a crosswalk past both corners' curb returns too, so it runs curb to curb from the
					-- one corner to the other however they lie (one moved out by turn lanes, the roads meeting at a slant), the
					-- lines stopping square before them. With Crosswalk Path Follow Intersection they all follow the major
					-- road's edge instead, round its bends too (slant, see slantFor): into a roundabout its crosswalk curving
					-- round the ring as well; elsewhere a stud in from its end, a crosswalk's sides past the curb returns.
					local sgE = if dir > 0 then spd.segs[#spd.segs] else spd.segs[1]
					local across = ap.along:Dot(flatUnit(sgE.r))
					local skew = if math.abs(across) > 0.05 then ap.along:Dot(flatUnit(sgE.d)) / across else 0
					local base = (if dir > 0 then hp2.total else 0) - dir
					local cw, stop = wantCrosswalk(ap.major), S.StopLines ~= "None"
					-- added turn lanes (ap.bay, see junctionApproaches): how far it widens each side (1: its right)
					local widen: any = if ap.bay then { [1] = ap.bay[dir] or 0, [-1] = ap.bay[-dir] or 0 } else nil
					local path = junctionPath(ap)
					local follow = path ~= "Straight Across"
					local square = not ap.major.roundabout and not follow
					-- (Corner To Corner: the marks at the intersection itself, a stud in from the edge, from corner to corner;
					-- round a roundabout or a slip lane's island, as Follow Intersection)
					local boxed = path == "Corner To Corner" and not ap.major.roundabout and not hasSlip(ap)
					local slant = slantFor(ap, dir, skew, follow)
					-- (this end of the stretch, as buildGenerated has its bays: see opts.bays below)
					local endKey = if dir > 0 then "finish" else "start"
					-- (where a corner's crosswalk side must lie past, and the point there: past a slip lane's corner as past the
					-- plain one it stands for, see approachCorners, its crosswalk landing on the island there, see
					-- Plan2.islandCross)
					local function cornerAt(cn: any): (number, any)
						local u, K2, d = nil, nil, nil
						if cn.slip then
							u, K2, d = Plan2.islandCross(ap, cn, cwDepth, true)
						end
						local q = if u then K2 + d * u else cn.markM or cn.tM
						return alongEnd(q, dir > 0), q
					end
					-- (how much further back than base the marks start: square across, with a crosswalk or not; following the
					-- edge, with one, its sides past the curb returns where they meet them)
					local function setback(c: boolean): number
						local back = 0
						for _, sd in (if square then { 1, -1 } else {}) do
							back = math.max(back, -dir * skew * sd * (ctx.W / 2 + (if widen then widen[sd] else 0)))
						end
						for _, cn in (if square and c then ap.corners else {}) do
							back = math.max(back, dir * (base - cornerAt(cn)))
						end
						for _ = 1, (if follow and c and not ap.major.roundabout and not boxed then 3 else 0) do
							local need = 0
							for _, cn in ap.corners do
								-- (at that point's own lateral: on the island, inside the curb, round a slip lane's corner)
								local at, q = cornerAt(cn)
								local l = (Vector3.new(q.X, 0, q.Z) - Vector3.new(sgE.a.X, 0, sgE.a.Z)):Dot(flatUnit(sgE.r))
								need = math.max(need, dir * (base + slant(base - dir * back, l) - at))
							end
							back = need
						end
						return back
					end
					-- (following the edge: how much further back than at its middle the marks through s reach across the road,
					-- bays and all, and the most they slant there, studs along per stud across)
					local function bow(s: number): (number, number)
						local wl, wr = if widen then widen[-1] else 0, if widen then widen[1] else 0
						local most, steepest, last = 0, 0, nil
						for k = 0, 8 do
							local l = -ctx.W / 2 - wl + (ctx.W + wl + wr) * k / 8
							local by = slant(s, l)
							most = math.max(most, -dir * by)
							if last then
								steepest = math.max(steepest, math.abs(by - last[2]) / math.max(l - last[1], 1e-6))
							end
							last = { l, by }
						end
						return most, steepest
					end
					-- (on a stub too short for them, no stop line, then no crosswalk, rather than marks past its end; a stretch
					-- with a junction at its other end too shares itself between the two)
					local avail = (if (if dir > 0 then st.start else st.finish) then hp2.total / 2 else hp2.total) - 1
					local function reaches(c: boolean, s: boolean): number
						if follow and not ap.major.roundabout then
							local back = setback(c)
							local zoneHere = (if c then cwDepth else 0) + (if s then stopDepth else 0)
							local most, steepest = bow(base - dir * (back + zoneHere))
							return zoneHere + back + most + reachPast(steepest, c, s)
						end
						return (if c then cwDepth else 0) + (if s then stopDepth else 0)
							+ (if square then setback(c) else math.abs(skew) * ctx.W / 2 + reachPast(skew, c, s))
					end
					if stop and reaches(cw, stop) > avail then
						stop = false
					end
					if cw and reaches(cw, stop) > avail then
						cw = false
					end
					if square then
						base -= dir * setback(cw)
						skew = 0
					elseif follow and not ap.major.roundabout then
						base -= dir * setback(cw)
					end
					local zone = (if cw then cwDepth else 0) + (if stop then stopDepth else 0)
					-- (following the edge: the most its marks slant across the road, for how far past them a line's width
					-- reaches, as skew is straight across: see reachPast)
					local tilt = if follow then select(2, bow(base - dir * zone)) else skew
					-- (how much further along at l across the marks through s lie: at the slant left, or following the edge)
					local function slantBy(s: number, l: number): number
						return if follow then slant(s, l) else skew * l
					end
					-- (coming in to a roundabout, see Ring: a yield line just in from its edge, the ring's Yield Lines, and
					-- the crosswalk its Crosswalk Setback back from that, square across the road, the lines broken by both)
					local turnMine = ap.j.turn and ap.j.turn[ctx.rec.id]
					local turnHere = turnMine and turnMine[ap.dirIn]
					-- (its own lanes turning round a slip lane's island past a bike lane by the curb, which swaps with them: see
					-- below)
					local swapSide = if S.TwoWay then dir else 1
					local swapping = ap.slipSwapM == true and not widen and not ap.major.roundabout and turnHere ~= nil
						and ctx.bike[swapSide] == true and not endLayout.spans[swapSide].out
					-- (how far the edge line on `side`, and a bike lane beside it, lies moved over at this end, as buildGenerated's
					-- lineShift and bikeShift have it: out with the edge by the bays, but with the lanes beside it where turn
					-- lanes are added past a bike lane (a bike pocket); in by the lanes turning past a bike lane by the curb
					-- swapping with them, see below)
					local function edgeShift(side: number): number
						local turning = if swapping and side == swapSide then turnSpans(turnHere, dir) else nil
						if turning and turning.right > 0 then
							return -side * turning.right * turning.w
						elseif not widen then
							return 0
						elseif ctx.bike[side] and not endLayout.spans[side].out
							and Plan2.bikePocket(ap.bayLanes, widen, side, dir, endLayout.laneW)
						then
							return bayShiftAt(widen, dir, ap.bayLanes, side * edgeLineAt(endLayout, side))
						end
						return side * widen[side]
					end
					-- (where the marks' far side crosses the edge line on `side`, as it lies there: following the edge, at their
					-- slant there; else on the centreline)
					local function marksEndAt(side: number): number
						local s0 = base - dir * zone
						return if follow then s0 + slant(s0, side * edgeLineAt(endLayout, side) + edgeShift(side)) else s0
					end
					-- (into a roundabout with Entry Arrows: an arrow turning onto it in each lane coming in, none on a stub
					-- too short for them)
					local entryArrows = ap.major.roundabout ~= nil and ap.major.rec.settings.EntryArrows == true
						and (arriving(endLayout, dir)) ~= nil
					local function entryOf(arrows: boolean): any
						-- (following the ring, its crosswalk curves with the yield line: the arrows between them reaching no
						-- further across the end's slant than that, but on back where the marks curve back across the road)
						if follow then
							local e = Ring.entryMarks(S, ap.major.rec.settings, endLayout.laneW, cw, arrows, tilt, 0)
							if e.arrowsTo then
								e.arrowsTo += (bow(base - dir * e.arrows))
								e.reach = math.max(e.reach, e.arrowsTo)
							end
							return e
						end
						return Ring.entryMarks(S, ap.major.rec.settings, endLayout.laneW, cw, arrows, skew)
					end
					local entry: any = if ap.major.roundabout
						then entryOf((turnHere ~= nil and turnHere.arrows == true) or entryArrows)
						else nil
					if entryArrows and entry.arrowsTo > avail then
						entryArrows = false
						entry = entryOf(turnHere ~= nil and turnHere.arrows == true)
					end
					local walkBand: any = nil
					if entry then
						stop, zone = entry.stop, entry.zone
						if entry.walk then
							local s0, s1 = base - dir * entry.walk[1], base - dir * entry.walk[2]
							walkBand = { math.min(s0, s1) - Tuning.LEVEL_STEP, math.max(s0, s1) + Tuning.LEVEL_STEP, "Gap" }
						end
					end
					local reachOut = reachPast(tilt, cw and not entry, stop)
					-- (where a bike lane's dashes before the marks start, each side; see below)
					local dashFrom: { [number]: number } = {}
					-- (and where one going on round a slip lane's island with the lanes turning there ends, by the curb return)
					local slipEnd: { [number]: number } = {}
					-- (round a slip lane's corner, see Plan2.slipShape: where its island's nose lies along the stretch, and
					-- how far out its side lies (by the turn lanes going on round it), each side; and where the turn lanes'
					-- arrows end, before both it and what's laid across the slip lane, past the curb across from it)
					local slipNose: { [number]: number } = {}
					local slipCut: { [number]: number } = {}
					local slipArrow: { [number]: number } = {}
					-- (where its edge line stops, each side)
					local lineEnd: { [number]: number } = {}
					for _, c in ap.corners do
						local side = c.mSide * dir
						local sT = alongEnd(c.tM, dir > 0)
						local gap: any = if dir > 0 then { sT, 1e9, "Gap" } else { -1e9, sT, "Gap" }
						-- (its edge line stops at the curb return or where the crosswalk and stop line begin beside it, a level
						-- step sooner, so its end doesn't lie in theirs: beside the lanes leaving (a two-way road's left side
						-- going in), at the crosswalk, the stop line reaching across the lanes coming in alone)
						local leaving = S.TwoWay and side ~= dir and not entry
						local depth = if leaving
							then (if cw then cwDepth else 0) + reachPast(tilt, cw, false, sideLineW)
							else zone + reachPast(tilt, cw and not entry, stop, sideLineW)
						-- (where the edge line runs, bays and all)
						local edgeL = side * edgeLineAt(endLayout, side) + (if follow then edgeShift(side) else 0)
						local zoneAt = if follow then base - dir * depth + slant(base - dir * depth, edgeL)
							else base + skew * side * (edgeLineAt(endLayout, side) + (if widen then widen[side] else 0))
								- dir * depth
						local stopAt = if dir > 0 then math.min(sT, zoneAt) else math.max(sT, zoneAt)
						-- (round a slip lane's corner the edge line and a bike lane inside the island's side (all of them, with no
						-- turn lanes going on round it; else one between the lanes going on and the turn lanes: a bike pocket)
						-- run on beside it to the marks; with none, traffic crosses them to the slip lane between where the curb
						-- return leaves the edge and the island's nose, where they're in short dashes)
						local shape = if c.slip == "minor" and not entry then Plan2.slipShape(ap, c) else nil
						local inside, slipCross = false, nil
						if shape then
							slipNose[side] = alongEnd(shape.entry.p, dir > 0)
							local curbAt = alongEnd(shape.curbIn, dir > 0)
							slipArrow[side] = if dir * (curbAt - slipNose[side]) < 0 then curbAt else slipNose[side]
							local turnW = c.turnW or 0
							if turnW > 0.05 then
								slipCut[side] = ctx.W / 2 + (if widen then widen[side] else 0) - turnW
							end
							inside = turnW <= 0.05 or (swapping and side == swapSide)
								or (ctx.bike[side] == true and widen ~= nil and Plan2.bikePocket(ap.bayLanes, widen, side, dir, endLayout.laneW))
							-- (up to the nose, or the marks where it lies past them)
							local crossTo = if dir * (slipNose[side] - zoneAt) > 0 then zoneAt else slipNose[side]
							if turnW <= 0.05 and dir * (crossTo - sT) > 1 then
								slipCross = { math.min(sT, crossTo), math.max(sT, crossTo), "Dotted" }
							end
						elseif c.slip == "minor" and not entry then
							-- (with no island, a bike lane moved in past the turn lanes, or one between them and the lanes going on,
							-- runs on to the marks all the same: they turn across nothing to reach the curb return)
							inside = (swapping and side == swapSide)
								or (ctx.bike[side] == true and widen ~= nil and Plan2.bikePocket(ap.bayLanes, widen, side, dir, endLayout.laneW))
						end
						local lineStop = if inside then zoneAt else stopAt
						lineEnd[side] = lineStop
						if c.slip == "minor" and not entry and not inside then
							slipEnd[side] = stopAt
						end
						local lineGap: any = if dir > 0
							then { lineStop - Tuning.LEVEL_STEP, 1e9, "Gap" }
							else { -1e9, lineStop + Tuning.LEVEL_STEP, "Gap" }
						-- (its paint goes with the emergency lane's gaps, which stop at the curb return: painted on past that)
						if inside and ctx.bike[side] and dir * (lineStop - stopAt) > 0.05 then
							opts.bikeRanges[side] = opts.bikeRanges[side] or {}
							table.insert(opts.bikeRanges[side], { math.min(stopAt, lineStop), math.max(stopAt, lineStop), "Solid" })
						end
						if slipCross then
							for _, field in (if ctx.bike[side] then bikeFields(side) else { "lineRanges" }) do
								opts[field][side] = opts[field][side] or {}
								table.insert(opts[field][side], table.clone(slipCross))
							end
							if ctx.bike[side] then
								opts.bikeOuter[side] = opts.bikeOuter[side] or {}
								table.insert(opts.bikeOuter[side], table.clone(slipCross))
							end
							dashFrom[side] = sT
						end
						-- (a bike lane where traffic comes in (both sides, one way): its line and paint in short dashes over Bike
						-- Dash Length before the marks, traffic moving over into it to turn, but for one turning from an added
						-- lane past it (a bike pocket); into a roundabout both sides' end before the crosswalk, the one coming in
						-- merging over that, unless the ring has a bike lane round it: then they run on to the yield line, as
						-- the ring's carries on across them, see roundabout entries in the mouths above)
						if ctx.bike[side] then
							local function put(field: string, r: any)
								opts[field][side] = opts[field][side] or {}
								table.insert(opts[field][side], r)
							end
							local ringBike = entry ~= nil and ap.major.bike ~= nil and ap.major.bike[ap.side] == true
							local bikeEnd = lineStop
							if entry and entry.walk and not ringBike then
								local before = base - dir * (entry.walk[2] + Tuning.LEVEL_STEP)
								if follow then
									-- (round the ring: where the crosswalk's far side crosses it, the furthest back across it)
									local inner, outer = shoulderSpan(endLayout, side, true)
									local most = math.huge
									for _, off in { inner or edgeLineAt(endLayout, side), outer or edgeLineAt(endLayout, side) } do
										local l = side * off + edgeShift(side)
										most = math.min(most, dir * (before + slant(before, l)))
									end
									before = dir * most
								end
								bikeEnd = if dir > 0 then math.min(before, stopAt) else math.max(before, stopAt)
								for _, field in bikeFields(side) do
									put(field, if dir > 0 then { bikeEnd, 1e9, "Gap" } else { -1e9, bikeEnd, "Gap" })
								end
							end
							local dash = math.max(S.BikeDashLength, 0)
							-- (none beside a Protected Corner's separator, see below; nor round a slip lane's corner: traffic
							-- turns off there before the marks, see above)
							local protected = turnHere ~= nil and turnHere.bike == "Protected Corner"
								and side == (if S.TwoWay then dir else 1)
							if (side == dir or not S.TwoWay) and dash > 0.05 and not ringBike and not protected and not shape
								and not (widen and Plan2.bikePocket(ap.bayLanes, widen, side, dir, endLayout.laneW))
							then
								local near = bikeEnd - dir * Tuning.LEVEL_STEP
								for _, field in bikeFields(side) do
									put(field, { math.min(near, near - dir * dash), math.max(near, near - dir * dash), "Dotted" })
								end
								dashFrom[side] = near - dir * dash
							end
							-- (its own lines, past an emergency lane or its buffer and down a two-way one's middle, stop where the
							-- edge line does)
							if endLayout.spans[side].line or endLayout.spans[side].twoWay then
								put("bikeLineGaps", table.clone(lineGap))
							end
							-- (following the edge, its paint and its own lines, whatever restyles them, stop clear of the marks all
							-- across it as it lies there, see edgeShift)
							if follow then
								local inner, outer = shoulderSpan(endLayout, side, true)
								local paintStop = lineStop
								for _, off in (if inner and outer then { inner, outer } else {}) do
									local z = base - dir * depth + slant(base - dir * depth, side * off + edgeShift(side))
									paintStop = if dir > 0 then math.min(paintStop, z) else math.max(paintStop, z)
								end
								for _, field in { "bikeRanges", "bikeLineGaps" } do
									put(field, if dir > 0
										then { paintStop - Tuning.LEVEL_STEP, 1e9, "Gap" }
										else { -1e9, paintStop + Tuning.LEVEL_STEP, "Gap" })
								end
							end
						end
						-- (the sidewalk runs on into the curb return, mitred there, and an edge barrier where it runs on round
						-- it too, stopping where that one meets it: see emitCorner, Plan2.barrierSetback)
						local line = curbLine(ap, c)
						local walkGap: any, barrierGap: any = table.clone(gap), table.clone(gap)
						-- (or, round a curb return too tight for it, on to where it meets the major road's: Plan2.barrierFold)
						local fold = if ctx.bt and Plan2.cornerBarrier(ap, c) then Plan2.barrierFold(ap, c) else nil
						if fold then
							local key = if dir > 0 then "joinLo" else "joinHi"
							barrierGap[key], barrierGap[key .. "At"] = if dir > 0 then c.dirJ else -c.dirJ, { p = fold, d = c.dirM }
						end
						if c.open then
							-- (left open, crossing a neighbour's (see RoadJoins' adjust): on square to halfway between them, where
							-- that one's meet them)
							local to = alongEnd(c.open, dir > 0)
							walkGap[if dir > 0 then 1 else 2], barrierGap[if dir > 0 then 1 else 2] = to, to
						elseif line and #line >= 2 then
							local key = if dir > 0 then "joinLo" else "joinHi"
							local join = if dir > 0 then (line[2] - line[1]).Unit else (line[1] - line[2]).Unit
							-- (round a return too tight for the sidewalk, on to where it meets the major road's: Plan2.walkFold)
							local walkFold = Plan2.walkFold(ap, c)
							-- (or, its end further out along this edge than the return reaches, stopping square where the corner
							-- carries it on along that from: see Plan2.edgeRuns)
							local runs = Plan2.edgeRuns(ap, c)
							if runs.from then
								local runDir = flatUnit(runs.to - runs.from)
								local runJoin = if dir > 0 then runDir else -runDir
								local from = alongEnd(runs.from, dir > 0)
								walkGap[if dir > 0 then 1 else 2] = from
								walkGap[key], walkGap[key .. "At"] = runJoin, { p = runs.from, d = c.dirM }
								if ctx.bt and Plan2.cornerBarrier(ap, c) and not fold then
									barrierGap[if dir > 0 then 1 else 2] = from
									barrierGap[key], barrierGap[key .. "At"] = runJoin, { p = runs.from, d = c.dirM }
								end
							elseif walkFold then
								walkGap[key], walkGap[key .. "At"] = if dir > 0 then -c.dirM else c.dirM, { p = walkFold, d = c.dirM }
								-- (its own ending where the flat corner does, along its edge from the curb's corner)
								local dM = flatUnit(c.dirM)
								local x = Vector3.new(c.x.X, 0, c.x.Z)
								walkGap[if dir > 0 then 1 else 2] = alongEnd(x + dM * (walkFold - x):Dot(dM), dir > 0)
							elseif cornerWalk(ap, c) then
								walkGap[key], walkGap[key .. "At"] = join, { p = line[1], d = c.dirM }
							end
							if ctx.bt and Plan2.cornerBarrier(ap, c) and not fold and not runs.from then
								barrierGap[key], barrierGap[key .. "At"] = join, { p = line[1], d = c.dirM }
								local h = (if ctx.sidewalk[side] then ctx.sidewalkW else 0) - ctx.bt.hi
								local back = Plan2.barrierSetback(h, if dir > 0 then -c.dirM else c.dirM, join)
								if dir > 0 then
									barrierGap[1] -= back
								else
									barrierGap[2] += back
								end
							end
						end
						-- (the emergency lane, a parking lane and a bike lane's paint, following the edge: clear of the marks all across
						-- them, as they lie there, see edgeShift; not one going on inside a slip lane's island, painted on to the marks)
						local laneStop = stopAt
						if follow and not inside then
							for _, kind in { "shoulder", "bike", "parking" } do
								local inner, outer
								if kind == "parking" then
									inner, outer = parkingSpan(endLayout, side)
								else
									inner, outer = shoulderSpan(endLayout, side, kind == "bike")
								end
								local by = if kind == "bike" then edgeShift(side) else side * (if widen then widen[side] else 0)
								for _, off in (if inner and outer then { inner, outer } else {}) do
									local z = base - dir * depth + slant(base - dir * depth, side * off + by)
									laneStop = if dir > 0 then math.min(laneStop, z) else math.max(laneStop, z)
								end
							end
						end
						for field, g in { lineRanges = lineGap, barrierGaps = barrierGap, shoulderGaps = if dir > 0 then { laneStop, 1e9, "Gap" } else { -1e9, laneStop, "Gap" } } do
							opts[field][side] = opts[field][side] or {}
							table.insert(opts[field][side], g)
						end
						if walkBand then
							-- (round the ring: where the crosswalk crosses the edge line, and all across the emergency lane)
							local lineBand, laneBand = walkBand, walkBand
							if follow then
								lineBand, laneBand = table.clone(walkBand), table.clone(walkBand)
								-- (and as far as it slants across the line's own width)
								local function reach(s: number): number
									return math.abs(slant(s, edgeL + edgeLineW / 2) - slant(s, edgeL - edgeLineW / 2)) / 2
								end
								lineBand[1] += slant(walkBand[1], edgeL) - reach(walkBand[1])
								lineBand[2] += slant(walkBand[2], edgeL) + reach(walkBand[2])
								local outerL = side * (ctx.W / 2 + (if widen then widen[side] else 0))
								laneBand[1] = math.min(lineBand[1], walkBand[1] + slant(walkBand[1], outerL))
								laneBand[2] = math.max(lineBand[2], walkBand[2] + slant(walkBand[2], outerL))
							end
							table.insert(opts.lineRanges[side], lineBand)
							table.insert(opts.shoulderGaps[side], laneBand)
						end
						opts.sidewalkGaps[side] = opts.sidewalkGaps[side] or {}
						table.insert(opts.sidewalkGaps[side], walkGap)
					end
					-- Detailed sidewalks' ramps where its crosswalk meets them (past the corner that side: the corner's own
					-- ramp left out, see emitCorner), the sidewalk cut round each (see Plan2.walkRamp)
					local band: any = nil
					if entry and entry.walk then
						local s0, s1 = base - dir * entry.walk[1], base - dir * entry.walk[2]
						band = { math.min(s0, s1), math.max(s0, s1) }
					elseif cw and not entry then
						band = { math.min(base, base - dir * cwDepth), math.max(base, base - dir * cwDepth) }
					end
					-- (raised, level with the sidewalks: none; but where one lands on a slip lane's island, on the road itself)
					local risen = rise > 0 and not hasSlip(ap)
					if band then
						band = { band[1] + riseRamp, band[2] - riseRamp }
					end
					local walked, ramps = {}, {}
					local wr: any = src.sidewalk and src.sidewalk.ramp
					for _, c in (if band and wr then ap.corners else {}) do
						local side = c.mSide * dir
						local sT = alongEnd(c.tM, dir > 0)
						-- (following the edge: where the crosswalk's sides meet the curb, at its slant there)
						local b0, b1 = band[1], band[2]
						if follow then
							local curbL = side * (ctx.W / 2 + (if widen then widen[side] else 0))
							b0, b1 = band[1] + slant(band[1], curbL), band[2] + slant(band[2], curbL)
						end
						local r0, r1, F = Plan2.rampSpan(b0, b1)
						if risen then
							walked[c] = true
						elseif ctx.sidewalk[side] and r0 and r1 and F and dir * (sT - (if dir > 0 then b1 else b0)) >= -1e-3 then
							local keep = if ctx.barrier[side] and ctx.bt then ctx.bt.width else 0
							-- (stopping square either side: running straight on)
							local _, sg = roadPoint({ pd = spd, hp = hp2, W = ctx.W }, (r0 + r1) / 2)
							local a = flatUnit(sg.d)
							table.insert(opts.sidewalkGaps[side], { r0 - F, r1 + F, "Gap", joinLo = a, joinHi = a })
							table.insert(ramps, { r0 = r0, r1 = r1, F = F, side = side, keep = keep })
							walked[c] = true
						end
					end
					local core: any = if dir > 0 then { base - zone, 1e9, "Gap" } else { -1e9, base + zone, "Gap" }
					if follow then
						-- (each line stopping where the marks' far side crosses it, as it lies there, moved over by any bays: see
						-- buildGenerated; the median's island and barriers, all across them, see its along)
						local from = base - dir * zone
						core.shift, core.spread, core.at = function(l: number): number
							return slant(from, l)
						end, reachOut, endKey
					else
						core.skew, core.spread = skew, reachOut
					end
					table.insert(opts.coreRanges, core)
					table.insert(opts.medianGaps, core)
					-- (Median End Sidewalk: the island running on to the crosswalk, its own gaps from there on, see refugeAt)
					local refugeHere: any = nil
					if refuge and cw and not ap.major.roundabout then
						core.refuge = true
						local centerBy = if widen then (bayShifts(widen, dir, ap.bayLanes)) else 0
						refugeHere = refugeAt(opts, base, dir, slantBy, endLayout.center + centerBy, dir * 1e9,
							marksReach(tilt, true, false))
					end
					if walkBand then
						local band2 = walkBand
						if follow then
							-- (round the ring: each line broken where the crosswalk crosses it)
							band2 = table.clone(walkBand)
							local mid = (walkBand[1] + walkBand[2]) / 2
							band2.shift, band2.spread, band2.at = function(l: number): number
								return slant(mid, l)
							end, math.abs(tilt) * S.LineWidth / 2, endKey
						end
						table.insert(opts.coreRanges, band2)
						table.insert(opts.medianGaps, band2)
					end
					local J = ap.major
					local function onMajor(q: any): number
						return surfaceHeight(J, q)
					end
					spd.ends[if dir > 0 then nP else 1] = { along = ap.along, follow = onMajor }
					-- its platform's bottom a hair over the major road's, so the two never lie in one plane where its end
					-- runs over that road's platform reaching out past its edge
					opts.platformBase = 0.05
					-- (and the lines along it run on to that edge, see offsetPath)
					if dir > 0 then
						spd.segs[#spd.segs].endCut = ap.along
					else
						spd.segs[1].startCut = ap.along
					end
					local before = if dir > 0 then nP - 1 else 2
					if before > 1 and before < nP then
						opts.follow[before] = onMajor
					end
					-- (its turn lanes: the lines where they part solid back from the junction's marks)
					local spans = if widen then bayTurns(turnHere, dir, widen, ap.bayLanes) else turnSpans(turnHere, dir)
					if spans and widen then
						-- (as long as it had room for, see junctionApproaches)
						spans.length = ap.bayLength or spans.length
					end
					-- (its arrows: the turn lanes', and into a roundabout with Entry Arrows one in every lane coming in that
					-- has none of its own, see turnArrows)
					local arrowSpans: any = spans
					if entryArrows then
						local a, b = arriving(endLayout, dir)
						arrowSpans = if spans
							then table.clone(spans)
							else {
								left = 0, right = 0, n = if S.TwoWay then S.LanesPerDirection else endLayout.lanes,
								w = endLayout.laneW, edge = if dir > 0 then a else b, toRight = dir,
							}
						arrowSpans.entry = true
						-- (the ring's Entry Arrow Style, whether the left-most lane's shows the island's dot, and the ways on
						-- round it there are from here, see Ring.exits)
						local rset = ap.major.rec.settings
						arrowSpans.style = rset.EntryArrowStyle or DEFAULTS.EntryArrowStyle
						arrowSpans.dot = rset.EntryArrowDot == true
						arrowSpans.ways, arrowSpans.exits = ap.ringWays, ap.ringExits
						arrowSpans.ringLanes = if ap.major.layout then ap.major.layout.lanes else 1
					end
					if spans and not widen then
						local near, far = base - dir * zone, base - dir * (zone + spans.length)
						for _, off in turnLines(spans) do
							local range: any = { off = off, lo = math.min(near, far), hi = math.max(near, far) }
							if follow then
								range.shift, range.at = function(l: number): number
									return slant(near, l)
								end, endKey
							else
								range.skew = skew
							end
							table.insert(opts.turnRanges, range)
						end
						-- (those among its own lanes turning, going on round a slip lane's island: end at its nose)
						local keep = if S.TwoWay then dir else 1
						local nose = if slipCut[keep] then slipNose[keep] else nil
						if nose and dir * (near - nose) > 0 then
							for j = 1, spans.right - 1 do
								table.insert(opts.turnRanges, {
									off = spans.edge + spans.toRight * (spans.n - spans.right + j) * spans.w,
									lo = math.min(nose, near), hi = math.max(nose, near), style = "Gap",
								})
							end
						end
					end
					-- (where traffic weaves across a bike lane to added turn lanes past it, each side: see pocketWeave)
					local weaveAt: { [number]: number } = {}
					if widen and spans then
						-- the bays: full width from the end back over the marks and the turn length (square across from where
						-- the line parting them from the lanes going on starts, and clear of the slanted end all across them),
						-- narrowing over a taper before that; the lines between them solid, those among them as lane lines
						local a, b = arriving(endLayout, dir)
						local endS = if dir > 0 then len else 0
						local centerBy, laneBy = bayShifts(widen, dir, ap.bayLanes)
						local bay: any = {
							w = widen, hold = { [1] = 0, [-1] = 0 }, lens = { [1] = 0, [-1] = 0 }, lo = a, hi = b, endS = endS,
							centerBy = centerBy, laneBy = laneBy, least = { [1] = 0, [-1] = 0 },
							pocket = {
								[1] = Plan2.bikePocket(ap.bayLanes, widen, 1, dir, endLayout.laneW),
								[-1] = Plan2.bikePocket(ap.bayLanes, widen, -1, dir, endLayout.laneW),
							},
						}
						local lines = bayLineOffsets(a, b, dir, widen, ap.bayLanes)
						-- (the marks start this far back from the end)
						local lead = dir * (endS - base)
						for _, side in { 1, -1 } do
							local w = widen[side]
							if w > 0.05 then
								-- (clear of the slanted end all across them, and into a roundabout on past its crosswalk and turn
								-- arrows, see junctionApproaches: at the least)
								local least = 0
								for _, l in { side * ctx.W / 2, side * (ctx.W / 2 + w) } do
									least = math.max(least, lead - dir * slantBy(base - dir * zone, l) + zone + 1)
								end
								if entry then
									least = math.max(least, entry.reach + 2)
								end
								-- (and on past where a slip lane's wide curb return leaves the widened edge, its curb meeting it there)
								for _, cn in ap.corners do
									if cn.slip == "minor" and cn.mSide * dir == side then
										least = math.max(least, dir * (endS - alongEnd(cn.tM, dir > 0)) + 1)
									end
								end
								-- (each group of lines, a bay's own, from where the one parting it from the lanes going on starts:
								-- the turn length back from the marks there, at their slant; the edge out that far for them all)
								local starts: any = {}
								local turnFrom = base - dir * (zone + spans.length)
								local h = math.max(lead + zone + spans.length - dir * slantBy(turnFrom, if side > 0 then b else a), least)
								for _, bl in lines do
									if bl.side == side and bl.style == "Solid" then
										starts[bl.group] = math.max(lead + zone + spans.length - dir * slantBy(turnFrom, bl.off), least)
										h = math.max(h, starts[bl.group])
									end
								end
								-- (and the edge itself on to where any other corner's leaves it)
								for _, cn in ap.corners do
									if cn.mSide * dir == side and not cn.between then
										least = math.max(least, dir * (endS - alongEnd(cn.tM, dir > 0)))
									end
								end
								h = math.max(h, least)
								bay.hold[side], bay.lens[side] = h, (ap.bayRatio or math.max(S.MergeTaper, 2)) * w
								-- (at full width at least that far, however the road bends: see buildGenerated's flares)
								bay.least[side] = least
								-- (a bike pocket: traffic for the turn lane weaves across the bike lane where the bay widens, its
								-- lines and paint in short dashes there; the line past it the bay's one parting the turn lanes
								-- off, which starts at its group's start; or with a Mixing Zone, the bike lane merging into the
								-- turn lane there, the line parting them left out)
								local mixing = side == dir and turnHere ~= nil and turnHere.bike == "Mixing Zone"
									and ctx.bike[side] == true and Plan2.bikePocket(ap.bayLanes, widen, side, dir, endLayout.laneW)
								-- (round a slip lane's corner, the turn lanes going on round its island from its nose: their lines
								-- end there, and a mixing zone's shared lane with them, the bike lane going on beside the island)
								local nose = if side == dir and slipCut[side] then slipNose[side] else nil
								if mixing then
									mixingZone(opts, side, endS - dir * (h + bay.lens[side]), endS - dir * h, nose or marksEndAt(side))
									weaveAt[side] = endS - dir * (h + bay.lens[side])
								elseif ctx.bike[side] and Plan2.bikePocket(ap.bayLanes, widen, side, dir, endLayout.laneW) then
									local s0, s1 = endS - dir * (h + bay.lens[side]), endS - dir * h
									local group = if side == dir then "right" else "left"
									pocketWeave(opts, side, s0, s1, w, laneBy, endS - dir * (starts[group] or h))
									weaveAt[side] = s0
								end
								for _, bl in lines do
									if bl.side == side and not (mixing and bl.group == "right" and bl.style == "Solid") then
										-- (clear of the marks at a slant across its width, as the lines ending there are)
										local back = zone + reachPast(tilt, cw and not entry, stop, laneLineW)
										local stopAt = base - dir * back + slantBy(base - dir * back, bl.off)
										if nose and bl.group == "right" and dir * (stopAt - nose) > 0 then
											stopAt = nose
										end
										local hl = starts[bl.group] or h
										local startAt = endS - dir * hl
										if entry and entry.walk and hl - 1 - entry.walk[2] < 4 then
											-- (none left in a stub past a roundabout's crosswalk)
											startAt = base - dir * entry.walk[1]
											if follow then
												startAt += slant(startAt, bl.off)
											end
										end
										-- (and none over its crosswalk: following the ring, where that crosses this line)
										local gap = walkBand
										if follow and walkBand then
											gap = { walkBand[1] + slant(walkBand[1], bl.off), walkBand[2] + slant(walkBand[2], bl.off), "Gap" }
										end
										table.insert(opts.bayLines, {
											off = bl.off, lo = math.min(stopAt, startAt), hi = math.max(stopAt, startAt), style = bl.style,
											gap = gap,
										})
									end
								end
							end
						end
						opts.bays = opts.bays or {}
						opts.bays[if dir > 0 then "finish" else "start"] = bay
					end
					-- Its own lanes turning round a slip lane's island past a bike lane by the curb (Existing Lanes, see roadJoins'
					-- laid): the bike lane moves in past them over a taper before the marks and the turn length (traffic crossing
					-- it there, its line and paint in short dashes, a line along its other side too), on beside the lanes going on
					-- and past the island, the lanes turning out past it by the curb, the line parting them from it solid to the
					-- island's nose (where they parted from the lanes going on left out: the bike lane's line lies there); no wider
					-- (see roadJoins' laid)
					local swapBy: any = nil
					if swapping and spans and spans.right > 0 then
						local inner = edgeLineAt(endLayout, swapSide)
						local _, outer = shoulderSpan(endLayout, swapSide, true)
						local T, B = spans.right * spans.w, (outer or inner) - inner
						local a, b = arriving(endLayout, dir)
						local endS = if dir > 0 then len else 0
						-- (full over the marks and the turn length, and on past where the slip lane's curb return leaves the edge)
						local h = dir * (endS - base) + zone + spans.length
						for _, cn in ap.corners do
							if cn.slip == "minor" and cn.mSide * dir == swapSide then
								h = math.max(h, dir * (endS - alongEnd(cn.tM, dir > 0)) + 1)
							end
						end
						h = math.min(h, avail - 1)
						local l = math.max(math.min(math.max(S.MergeTaper, 2) * T, avail - h), 1)
						local at = spans.edge + spans.toRight * (spans.n - spans.right) * spans.w
						opts.bays = opts.bays or {}
						opts.bays[if dir > 0 then "finish" else "start"] = {
							w = { [1] = 0, [-1] = 0 }, hold = { [1] = h, [-1] = h }, lens = { [1] = l, [-1] = l }, lo = a, hi = b,
							endS = endS, centerBy = 0, laneBy = 0, swap = { [swapSide] = { turn = T, bike = B, at = at } },
						}
						local s0, s1 = endS - dir * (h + l), endS - dir * h
						-- (its line along its outer side, the lane turning past it: within its paint's outer side, as across a
						-- mouth - the road no wider, nothing lies past it where it starts moving in)
						for _, field in { "lineRanges", "bikeRanges", "bikeOuter" } do
							opts[field][swapSide] = opts[field][swapSide] or {}
							table.insert(opts[field][swapSide], { math.min(s0, s1), math.max(s0, s1), "Dotted" })
						end
						local to = slipNose[swapSide] or base - dir * zone
						-- (from a hair past where the taper ends, its end not in the paint's starting there)
						local s1b = s1 + dir * 0.05
						table.insert(opts.bikeOuter[swapSide], { math.min(s1b, to), math.max(s1b, to), "Solid" })
						-- (that line left out from where the edge line moving in comes within a line's width of it)
						local from = s1 - dir * math.min(((laneLineW + edgeLineW) / 2 + 0.1) * l / math.max(T, 0.1), l)
						table.insert(opts.turnRanges, { off = at, lo = math.min(from, base), hi = math.max(from, base), style = "Gap" })
						-- (and those among them, moving out by its width as it moves in past them - both along the taper alike,
						-- see buildGenerated's flares: each left out where it crosses the bike lane and its lines, a little clear)
						for j = 1, spans.right - 1 do
							local off = at + spans.toRight * j * spans.w
							local lineAt = swapSide * off
							local fa = math.clamp((inner - math.max(edgeLineW, laneLineW) - 0.3 - lineAt) / (B + T), 0, 1)
							local fb = math.clamp(((outer or inner) + laneLineW / 2 + 0.3 - lineAt) / (B + T), 0, 1)
							if fb > fa then
								local sa, sb = endS - dir * (h + (1 - fa) * l), endS - dir * (h + (1 - fb) * l)
								table.insert(opts.turnRanges, { off = off, lo = math.min(sa, sb), hi = math.max(sa, sb), style = "Gap" })
							end
						end
						-- (their arrows out past it too, see turnArrows; and a bike crossing on across the junction from where it
						-- lies, see the Bike Crossings below)
						spans.bikeGaps = { { after = spans.n - spans.right, by = B } }
						weaveAt[swapSide] = s0
						swapBy = { [swapSide] = T }
					end
					-- its bike lane design: a separator along the bike lane on the side its traffic keeps to, up to its stop line
					-- (or where traffic weaves across it to added turn lanes past it), over the Turn Lane Length; a Protected
					-- Corner's corner island ending it only where it runs right up to the corner (not where traffic crosses the
					-- bike lane before that, into turn lanes or a slip lane: a plain round end there)
					local design = turnHere and turnHere.bike
					local keepSide = if S.TwoWay then dir else 1
					if (design == "Separated" or design == "Protected Corner") and ctx.bike[keepSide] then
						local stopAt = weaveAt[keepSide] or dashFrom[keepSide] or slipEnd[keepSide] or marksEndAt(keepSide)
						stopAt -= dir * 1
						separator(opts, keepSide, stopAt - dir * math.max(turnHere.length or 60, 10), stopAt, len,
							design == "Protected Corner" and not weaveAt[keepSide] and not dashFrom[keepSide] and not slipEnd[keepSide])
					end
					table.insert(ends, {
						ap = ap, dir = dir, base = base, skew = skew, cw = cw, stop = stop, turn = spans, widen = widen, entry = entry,
						walked = walked, risen = risen, ramps = ramps, arrows = arrowSpans, slipCut = slipCut, slipNose = slipNose, swap = swapBy,
						slipArrow = slipArrow, slipEnd = slipEnd, follow = follow, slant = if follow then slant else nil,
						-- (by the junction the crosswalk's outermost, if any)
						reachIn = if follow then reachPast(tilt, cw, stop and not cw, math.max(sideLineW, laneLineW)) else nil,
						refuge = refugeHere, lineEnd = lineEnd,
					})
				end
			end
		end
		-- the legs' turn lanes (as marks below: each side of the junctions where this is the major road): the lines
		-- parting them from the lanes going on solid back from the junction's marks, or added lanes (leg.bays, see
		-- majorBays): bays from the minor road's edge at each side's corner back over the junction's marks and their
		-- length, narrowing over a taper before that (see buildGenerated), the lines between them solid and those among
		-- them lane lines (legWiden[leg][k .. dir] = how far it widens each side there, for the marks across it)
		local legTurns: { any } = {}
		-- (legCut[leg][k .. dir]: round a slip lane's island its traffic turns right round first, how far out its side
		-- lies each side, for the marks across it: see marks)
		local legCut: any = {}
		local legWiden: any = {}
		-- (legRefuge[leg][k .. dir]: Median End Sidewalk's island by its crosswalk there, see refugeAt)
		local legRefuge: any = {}
		for _, leg in legs do
			for _, k in loops do
				local lo, hi = leg.lo - shiftBy + k, leg.hi - shiftBy + k
				local zone = (if leg.cw then cwDepth else 0) + (if leg.stop then stopDepth else 0)
				for _, side in { { lo, 1 }, { hi, -1 } } do
					local edge, dir = side[1], side[2]
					-- (its marks' slant at that end, see legEnd)
					local kEnd = if dir > 0 then leg.kLo else leg.kHi
					local mb = leg.bays[dir]
					local cuts = if dir > 0 then leg.cutLo else leg.cutHi
					-- (where traffic weaves across a bike lane to added turn lanes past it, each side: see pocketWeave)
					local weaveAt: { [number]: number } = {}
					-- (its end measured from the furthest in its ends reach on its widened sides)
					local endS: number? = nil
					for s2, w in (if mb then mb.w else {}) do
						for _, sAt in (if w > 0.05 then cuts[s2] else nil) or {} do
							local here = sAt - shiftBy + k
							endS = if not endS then here elseif dir > 0 then math.max(endS, here) else math.min(endS, here)
						end
					end
					local spans = if mb and endS then bayTurns(leg.turn[dir], dir, mb.w, mb.lanes) else turnSpans(leg.turn[dir], dir)
					-- (a slip lane round the corner its traffic reaches first, turning right: where its island's nose lies
					-- along the stretch, and, with turn lanes going on round it, how far out its side lies, see Plan2.slipShape)
					local slipNose: number?, slipCut: any, slipFrom: number? = nil, nil, nil
					local slipArrow: number? = nil
					for _, a in leg.aps do
						for _, c in a.corners do
							local shape = if c.slip == "major" and c.sgn == -dir then Plan2.slipShape(a, c) else nil
							if shape then
								slipNose = alongMajor(a, shape.entry.p) - shiftBy + k
								slipFrom = alongMajor(a, c.tJ) - shiftBy + k
								-- (the turn lanes' arrows before both it and what's laid across the slip lane, see Plan2.slipShape)
								local curbAt = alongMajor(a, shape.curbIn) - shiftBy + k
								slipArrow = if dir * (curbAt - (slipNose :: number)) < 0 then curbAt else slipNose
								if (c.turnW or 0) > 0.05 then
									slipCut = { [a.side] = ctx.W / 2 + (if mb then mb.w[a.side] or 0 else 0) - c.turnW }
								end
							end
						end
					end
					local nose = if slipCut then slipNose else nil
					if spans and edge - dir * zone >= 0 and edge - dir * zone <= len then
						if mb and endS then
							spans.length = mb.length
							local a, b = arriving(endLayout, dir)
							local centerBy, laneBy = bayShifts(mb.w, dir, mb.lanes)
							local bay: any = {
								w = mb.w, hold = { [1] = 0, [-1] = 0 }, lens = { [1] = 0, [-1] = 0 }, cuts = {},
								lo = a, hi = b, endS = endS, centerBy = centerBy, laneBy = laneBy, least = { [1] = 0, [-1] = 0 },
								pocket = {
									[1] = Plan2.bikePocket(mb.lanes, mb.w, 1, dir, endLayout.laneW),
									[-1] = Plan2.bikePocket(mb.lanes, mb.w, -1, dir, endLayout.laneW),
								},
							}
							local lines = bayLineOffsets(a, b, dir, mb.w, mb.lanes)
							-- (no further than the stretch reaches: shorter there, its taper first)
							local room = (if dir > 0 then endS else len - endS) - 1
							for _, s2 in { 1, -1 } do
								local w = mb.w[s2]
								if w > 0.05 then
									-- (clear of the marks all across the bays, at their slant)
									local least = math.abs(endS - edge) + zone + 1 + math.abs(kEnd) * (ctx.W / 2 + w)
									local h, l = least + mb.length, mb.ratio * w
									-- (on past where a slip lane's wide curb return leaves the widened edge, its curb meeting it there,
									-- however short the stretch: see buildGenerated's flares; and on to where any other corner's does, marks
									-- lying from corner to corner ending short of that, and to where it begins square, by a bend)
									if slipFrom and s2 == dir then
										least = math.max(least, dir * (endS - slipFrom) + 1)
									end
									for _, a in leg.aps do
										for _, c in (if a.side == s2 then a.corners else {}) do
											for _, p in (if c.sgn == -dir and not c.between then { c.tJ, c.bayFrom } else {}) do
												least = math.max(least, dir * (endS - (alongMajor(a, p) - shiftBy + k)))
											end
										end
									end
									h = math.max(h, least)
									if h + l > room then
										l = math.max(room - h, w)
										h = math.max(room - l, least)
									end
									bay.hold[s2], bay.lens[s2], bay.least[s2] = h, l, least
									-- (a bike pocket: its lines and paint in short dashes where traffic weaves across to the bay; or with
									-- a Mixing Zone, the bike lane merging into the turn lane, the line parting them left out)
									local mixing = s2 == dir and leg.turn[dir] ~= nil and leg.turn[dir].bike == "Mixing Zone"
										and ctx.bike[s2] == true and Plan2.bikePocket(mb.lanes, mb.w, s2, dir, endLayout.laneW)
									if mixing then
										mixingZone(opts, s2, endS - dir * (h + l), endS - dir * h,
											nose or edge - dir * zone + kEnd * s2 * edgeLineAt(endLayout, s2))
										weaveAt[s2] = endS - dir * (h + l)
									elseif ctx.bike[s2] and Plan2.bikePocket(mb.lanes, mb.w, s2, dir, endLayout.laneW) then
										pocketWeave(opts, s2, endS - dir * (h + l), endS - dir * h, w, laneBy, nil)
										weaveAt[s2] = endS - dir * (h + l)
									end
									-- (back from endS to where its end meets the road's edge and its own: along the minor's edge, or
									-- square across, by a bend)
									local cut = cuts[s2]
									local c1, c2 = cut[3] or cut[1], cut[3] or cut[2]
									bay.cuts[s2] = { (endS - (c1 - shiftBy + k)) * dir, (endS - (c2 - shiftBy + k)) * dir }
									local stopAt, startAt = edge - dir * zone, endS - dir * h
									for _, bl in lines do
										if bl.side == s2 and not (mixing and bl.group == "right" and bl.style == "Solid") then
											-- (the turn lanes going on round a slip lane's island: theirs end at its nose; the rest
											-- at the marks, at their slant across)
											local lineStop = stopAt + kEnd * bl.off
											local to = if nose and bl.group == "right" and dir * (lineStop - nose) > 0 then nose else lineStop
											table.insert(opts.bayLines, {
												off = bl.off, lo = math.min(to, startAt), hi = math.max(to, startAt), style = bl.style,
											})
										end
									end
								end
							end
							opts.midBays = opts.midBays or {}
							table.insert(opts.midBays, { s = endS, toward = -dir, bay = bay })
							legWiden[leg] = legWiden[leg] or {}
							legWiden[leg][tostring(k) .. dir] = mb.w
						else
							local near, far = edge - dir * zone, edge - dir * (zone + spans.length)
							for _, off in turnLines(spans) do
								local range: any = { off = off, lo = math.min(near, far), hi = math.max(near, far) }
								if kEnd ~= 0 then
									range.skew = kEnd
								end
								table.insert(opts.turnRanges, range)
							end
							-- (those among its own lanes turning, going on round a slip lane's island: end at its nose)
							if nose and dir * (near - nose) > 0 then
								for j = 1, spans.right - 1 do
									table.insert(opts.turnRanges, {
										off = spans.edge + spans.toRight * (spans.n - spans.right + j) * spans.w,
										lo = math.min(nose, near), hi = math.max(nose, near), style = "Gap",
									})
								end
							end
						end
						table.insert(legTurns, {
							spans = spans, back = edge - dir * (if leg.cw then cwDepth else 0), dir = dir, at = edge, aps = leg.aps,
							nose = nose, arrowAt = if nose then slipArrow else nil, skew = kEnd,
						})
					end
					if slipCut then
						legCut[leg] = legCut[leg] or {}
						legCut[leg][tostring(k) .. dir] = slipCut
					end
					-- (Median End Sidewalk: the island running on to the crosswalk, at its slant, moved over with any bays, its gap
					-- on to the junction's middle, see refugeAt; where its marks are laid in this stretch, as below, else open over
					-- them as the median barrier is)
					local reachEnd = zone + math.abs(kEnd) * ctx.W / 2
					local laidHere = if dir > 0 then edge - reachEnd >= 0 and edge <= len else edge >= 0 and edge + reachEnd <= len
					if refuge and leg.cw then
						if laidHere then
							local centerBy = if mb and endS then (bayShifts(mb.w, dir, mb.lanes)) else 0
							legRefuge[leg] = legRefuge[leg] or {}
							legRefuge[leg][tostring(k) .. dir] = refugeAt(opts, edge, dir, function(_: number, l: number): number
								return kEnd * l
							end, endLayout.center + centerBy, (lo + hi) / 2, marksReach(kEnd, true, false))
						else
							local far = edge - dir * (zone + math.abs(kEnd) * (endLayout.median + math.abs(endLayout.center))
								+ math.max(marksReach(kEnd, true, false), marksReach(kEnd, false, leg.stop)))
							table.insert(opts.islandGaps, { math.min(far, (lo + hi) / 2), math.max(far, (lo + hi) / 2), "Gap" })
						end
					end
					-- its bike lane design: a separator along the bike lane on the side its traffic keeps to, over the Turn Lane
					-- Length up to the junction (to the dashes before it where traffic turns across, or where it weaves across
					-- to added turn lanes; with a Protected Corner, right up to the marks, a corner island ending it), and as
					-- far again past the junction from its marks on the far side
					local design = leg.turn[dir] and leg.turn[dir].bike
					local keepSide = if S.TwoWay then dir else 1
					if (design == "Separated" or design == "Protected Corner") and ctx.bike[keepSide] then
						local protected = design == "Protected Corner"
						local mouth = false
						for _, a in leg.aps do
							mouth = mouth or a.side == keepSide
						end
						local dashed = not protected and mouth and S.BikeDashLength > 0.05 and not weaveAt[keepSide]
						-- (at the marks' slant where the bike lane runs)
						local lK = keepSide * edgeLineAt(endLayout, keepSide)
						local near = weaveAt[keepSide] or edge - dir * (zone + (if dashed then S.BikeDashLength else 0)) + kEnd * lK
						-- (or before a slip lane its traffic turns off into across the bike lane, see the mouths above; or that it
						-- goes on round with the turn lanes there, by the curb, ending where the curb return leaves the edge)
						local cut = false
						if not weaveAt[keepSide] and slipFrom then
							near, cut = slipFrom, true
						end
						near -= dir * 1
						local L = math.max(leg.turn[dir].length or 60, 10)
						separator(opts, keepSide, near - dir * L, near, len, protected and not weaveAt[keepSide] and not cut)
						local far = (if dir > 0 then hi else lo) + dir * (zone + 1) + (if dir > 0 then leg.kHi else leg.kLo) * lK
						separator(opts, keepSide, far + dir * L, far, len, protected)
					end
				end
			end
		end
		local sm: any, sst: any, info: any = buildGenerated(spd, src, opts)
		for _, p in sm:GetChildren() do
			p.Parent = model
		end
		for k, v in sst do
			if type(v) == "number" and stats[k] then
				stats[k] += v
			end
		end
		local geo = { pd = spd, hp = hp2, W = ctx.W, street = info.street }
		local layout = info.layout
		local function marks(edge: number, dir: number, cw: boolean, stop: boolean, skew: any, widen: any?, across: any?, cut: any?, gap: any?, level: boolean?)
			-- traffic moving `dir` along the stretch reaches the junction at `edge` (on the centerline; skew: see bar),
			-- across the road widened by widen's bays (see junctionApproaches) each side (across: the geo to lay them on): the
			-- crosswalk curb to curb (the edge lines stop short of it), the stop line across the lanes coming in; cut
			-- ({ [side] = how far out }, optional): a slip lane's island's side, where they stop instead (see Plan2.slipShape);
			-- gap ({ from, to, sides } across, optional): a raised median's island carried on across it, the crosswalk either
			-- side (raised, right up to its sides: see refugeAt); level: the crosswalk on the road itself, whatever Raised
			-- Crosswalks says
			local geo = across or geo
			local wl, wr = if widen then widen[-1] else 0, if widen then widen[1] else 0
			local keepLo, keepHi = markLo, markHi
			local back = edge - dir * (if cw then cwDepth else 0)
			local cutLo, cutHi = if cut and cut[-1] then -cut[-1] else -math.huge, if cut and cut[1] then cut[1] else math.huge
			if cw then
				local curbLo, curbHi = -ctx.W / 2 - wl, ctx.W / 2 + wr
				markLo, markHi = math.max(curbLo + 0.05, cutLo), math.min(curbHi - 0.05, cutHi)
				local out0, out1 = curbSide(curbLo, -1), curbSide(curbHi, 1)
				if gap then
					local lo, hi = markLo, markHi
					for _, span in { { lo, math.min(hi, gap[1]), out0, gap.sides[1] }, { math.max(lo, gap[2]), hi, gap.sides[2], out1 } } do
						markLo, markHi = span[1], span[2]
						if markHi - markLo > 0.05 then
							stats.junction += crosswalk(geo, math.min(edge, back), math.max(edge, back), markLo, markHi, skew, span[3], span[4], level)
						end
					end
				else
					stats.junction += crosswalk(geo, math.min(edge, back), math.max(edge, back), markLo, markHi, skew, out0, out1, level)
				end
			end
			markLo, markHi = keepLo - wl, keepHi + wr
			if stop then
				local a, b = arriving(layout, dir)
				if a and b then
					-- (across a bike lane beside the lanes coming in too: their line ends short of the marks)
					local function over(side: number): number
						local _, outer = shoulderSpan(layout, side, true)
						return if outer then outer - edgeLineAt(layout, side) else 0
					end
					local extLo = if a <= -layout.innerL + 1e-6 then over(-1) else 0
					local extHi = if b >= layout.innerR - 1e-6 then over(1) else 0
					markLo, markHi = math.max(keepLo - wl - extLo, cutLo), math.min(keepHi + wr + extHi, cutHi)
					stats.junction += bar(geo, back - dir * (S.StopLineGap + S.StopLineWidth / 2), S.StopLineWidth,
						a - wl - extLo, b + wr + extHi, "StopLine", skew)
				end
			end
			markLo, markHi = keepLo, keepHi
		end
		-- (a Detailed sidewalk's ramp where a crosswalk meets it, see Plan2.walkRamp: over rp.r0..rp.r1 along the stretch, on
		-- its side rp.side, the edge wd further out there)
		local function walkRampAt(rp: any, wd: number): number
			local lat = rp.side * (ctx.W / 2 + wd)
			local _, sg = roadPoint(geo, (rp.r0 + rp.r1) / 2)
			return Plan2.walkRamp(model, src.sidewalk, onSurface(geo, rp.r0, lat), onSurface(geo, rp.r1, lat),
				flatUnit(sg.r) * rp.side, rp.F, rp.keep) or 0
		end
		-- (Median End Sidewalk With Ramps: the ramps up onto a raised median's island from a crosswalk carried across it,
		-- along its sides, see refugeAt; g: the geo the crosswalk lies on)
		local function islandRamps(g: any, at: any): number
			local made = 0
			for _, rp in (if at then at.ramps else {}) do
				local _, sg = roadPoint(g, (rp.r0 + rp.r1) / 2)
				made += Plan2.walkRamp(model, { ramp = src.median.ramp }, onSurface(g, rp.r0, rp.l), onSurface(g, rp.r1, rp.l),
					(g.across or flatUnit(sg.r)) * -rp.side, rp.F, 0) or 0
			end
			return made
		end
		-- (into a cul-de-sac: its edge line on round the curb return at corner c, from its own to the circle's, as far in from the
		-- curb as each of them lies)
		local function roundLine(en: any, c: any): number
			if not (S.EdgeLines and c.arc and #c.arc >= 2 and c.o) or c.open then
				return 0
			end
			local J, side = en.ap.major, c.mSide * en.dir
			local in0 = ctx.W / 2 - edgeLineAt(endLayout, side)
			local in1 = J.W / 2 - edgeLineAt(J.layout, en.ap.side)
			local source = if side < 0 and not S.TwoWay and S.OneWayLeftEdge == "Center Color" then src.center else src.white
			-- (easing from the one to the other where lanes past its own, a bike or parking lane's, end there)
			local pts, o = {}, Vector3.new(c.o.X, 0, c.o.Z)
			local a, b = flatUnit(c.arc[1] - o), flatUnit(c.arc[#c.arc] - o)
			local round = Vector3.new(c.arc[1].X - o.X, 0, c.arc[1].Z - o.Z).Magnitude
			local turned = math.atan2(a.X * b.Z - a.Z * b.X, a:Dot(b))
			local n = math.max(#c.arc, math.ceil(math.abs(in0 - in1)) + 1)
			for k = 1, n do
				local f = (k - 1) / (n - 1)
				local ang = math.atan2(a.Z, a.X) + turned * f
				local p = o + Vector3.new(math.cos(ang), 0, math.sin(ang)) * (round + in0 + (in1 - in0) * f * f * (3 - 2 * f))
				if k == n then
					-- (right on to the circle's own, square to its side there)
					local pr = J.hp.project(c.tJ)
					p = c.tJ - flatUnit(J.pd.segs[pr.seg].r) * (en.ap.side * in1)
				end
				pts[k] = Vector3.new(p.X, surfaceHeight(J, p), p.Z)
			end
			-- (from where its own stops, where the road's end lies further out than the return does)
			local from = onSurface(geo, en.lineEnd[side], side * edgeLineAt(endLayout, side))
			if (from - pts[1]):Dot(c.dirM) > 0.05 then
				table.insert(pts, 1, from)
				n += 1
			end
			local made = 0
			for k = 2, n do
				-- (each on past the bend at either end of it by what its outer corner lacks there)
				local a, b = pts[k - 1], pts[k]
				local d = (b - a).Unit
				local function past(other: any): number
					local v = if other then flatUnit(other) else d
					return edgeLineW / 2 * math.tan(math.acos(math.clamp(v:Dot(flatUnit(d)), -1, 1)) / 2)
				end
				a -= d * (if k > 2 then past(a - pts[k - 2]) else 0.06)
				b += d * (if k < n then past(pts[k + 1] - b) else 0.06)
				made += emitStrip(model, source, a, b, edgeLineW, Tuning.MARK_H, Tuning.MARK_TOP, "Line", Vector3.yAxis)
			end
			return made
		end
		for _, en in ends do
			-- (each corner's own ramp for the road running through's Diagonal Crosswalks there, even past this one's own; and
			-- for its crosswalk from corner to corner landing on it, see boxedOnto)
			local diag = diagonalsAt(en.ap)
			-- (its corners whose curb runs straight across to the major's edge: no mark laid on or past them, see markStrip)
			markClip = {}
			for _, c in en.ap.corners do
				if c.passes and c.meet and c.o and not c.open then
					local p, q = Vector3.new(c.c.X, 0, c.c.Z), Vector3.new(c.meet.p.X, 0, c.meet.p.Z)
					local u = flatUnit(q - p)
					local n = Vector3.new(-u.Z, 0, u.X)
					n = if n:Dot(Vector3.new(c.o.X, 0, c.o.Z) - p) < 0 then -n else n
					if u.Magnitude > 0.5 then
						table.insert(markClip, { p = p, u = u, len = (q - p).Magnitude, n = n })
					end
				end
			end
			-- (where its ramps lie along the curb, which a corner's sidewalk carried on along it leaves room for: see
			-- Plan2.edgeRuns)
			local bands = {}
			for _, rp in en.ramps do
				local lat = rp.side * (ctx.W / 2 + (if en.widen then en.widen[rp.side] else 0))
				table.insert(bands, { side = rp.side, p0 = onSurface(geo, rp.r0 - rp.F, lat), p1 = onSurface(geo, rp.r1 + rp.F, lat) })
			end
			for _, c in en.ap.corners do
				-- (served by a crosswalk's ramp past it, or by a raised one, level with it: no ramp of its own)
				local J = en.ap.major
				local over = not J.roundabout and Street.risen(J.rec.settings) > 0 and (Plan2.majorCrosswalk(en.ap))
				for _, ap in en.ap.j.hubAps or { en.ap } do
					over = over and not hasSlip(ap)
				end
				over = over or (en.cw and en.risen) or J.rec.culdesac ~= nil
				stats.junction += emitCorner(model, src, en.ap, c, S.Thickness,
					not diag and (over or (en.walked[c] and not boxedOnto(en.ap, c))), en.cw and cornerWalk(en.ap, c) and not src.textured,
					bands)
				if J.rec.culdesac then
					stats.junction += roundLine(en, c)
				end
				if src.platform then
					stats.platform += emitCornerPlatform(model, src.platform, en.ap, c, S.Thickness)
				end
				-- (round a slip lane's corner, its island, a crosswalk across it where the roads' are, and its yield line; and
				-- where the roads' crosswalks meet the island: this one's, where its sides meet the island's side along it (see
				-- marks), and the major's, see Plan2.islandCross)
				if c.slip then
					local bands: any = {}
					local shape = Plan2.slipShape(en.ap, c)
					if shape and en.cw and not en.entry then
						local p, sg = roadPoint(geo, en.base)
						local l = (Vector3.new(shape.outline[1].X, p.Y, shape.outline[1].Z) - p):Dot(flatUnit(sg.r))
						local k = en.skew or 0
						local s0, s1 = en.base - en.dir * riseRamp, en.base - en.dir * (cwDepth - riseRamp)
						bands.minor = if en.follow
							then { onSurface(geo, s0 + en.slant(s0, l), l), onSurface(geo, s1 + en.slant(s1, l), l) }
							else { onSurface(geo, s0 + k * l, l), onSurface(geo, s1 + k * l, l) }
					end
					local want, width = Plan2.majorCrosswalk(en.ap)
					local u = if shape and want then Plan2.islandCross(en.ap, c, width) else nil
					if u then
						local _, ramp = Street.risen(en.ap.major.rec.settings)
						bands.major = { u + ramp, u + width - ramp }
					end
					stats.junction += Plan2.slipIsland(model, src, en.ap, c, en.cw and cornerWalk(en.ap, c), bands)
				end
			end
			for _, rp in en.ramps do
				stats.sidewalk += walkRampAt(rp, if en.widen then en.widen[rp.side] else 0)
			end
			-- (from its end to the major's edge, where that curves away from it)
			stats.junction += emitJunctionFill(model, src.wedge, en.ap, en.ap.mouth or {}, S.Thickness, "Road")
			if src.platform then
				stats.platform += emitJunctionFill(model, src.platform.part("Wedge"), en.ap, en.ap.mouth or {}, S.Thickness,
					"Platform", true, math.max(math.max(S.PlatformDepth, 0.05) - 0.1, 0.05))
			end
			local entry = en.entry
			if entry then
				-- into a roundabout: the yield line (Dashed: short bars across the lanes coming in; Shark Teeth: triangles
				-- pointing back at them), then the crosswalk set back from it (across its bays, where it widens: they reach
				-- on past it)
				local a, b = arriving(layout, en.dir)
				local wl, wr = if en.widen then en.widen[-1] else 0, if en.widen then en.widen[1] else 0
				local keepLo, keepHi = markLo, markHi
				markLo, markHi = markLo - wl, markHi + wr
				if en.stop and a and b then
					local lo, hi = math.max(a - wl, markLo), math.min(b + wr, markHi)
					local w, gap = 2, if entry.yield == "Shark Teeth" then 1 else 2
					local count = math.max(1, math.floor((hi - lo + gap) / (w + gap)))
					local start = lo + (hi - lo - (count * w + (count - 1) * gap)) / 2
					local function at(s: number, l: number): any
						local by = if en.follow then en.slant(s, l) else en.skew * l
						return onSurface(geo, s + by, l) + Vector3.yAxis * Tuning.MARK_TOP
					end
					for k = 0, count - 1 do
						local x = start + k * (w + gap)
						if entry.yield == "Shark Teeth" then
							local a, b, c = at(en.base, x), at(en.base, x + w), at(en.base - en.dir * entry.yieldDepth, x + w / 2)
							if not nearCurb({ a, b, c }, 1) then
								stats.junction += emitTriangle(model, whiteWedge(), a, b, c, Tuning.MARK_H, "YieldLine")
							end
						else
							stats.junction += bar(geo, en.base - en.dir * (entry.yieldDepth / 2), entry.yieldDepth, x, x + w,
								"YieldLine", if en.follow then en.slant else en.skew)
						end
					end
				end
				if entry.walk then
					local s0, s1 = en.base - en.dir * entry.walk[1], en.base - en.dir * entry.walk[2]
					markLo, markHi = -ctx.W / 2 - wl + 0.05, ctx.W / 2 + wr - 0.05
					-- (square across, or round the ring following its edge)
					stats.junction += crosswalk(geo, math.min(s0, s1), math.max(s0, s1), markLo, markHi,
						if en.follow then en.slant else 0, curbSide(-ctx.W / 2 - wl, -1), curbSide(ctx.W / 2 + wr, 1), not en.risen)
				end
				markLo, markHi = keepLo, keepHi
			else
				marks(en.base, en.dir, en.cw, en.stop, if en.follow then en.slant else en.skew, en.widen, nil, en.slipCut,
					en.refuge and en.refuge.gap, not en.risen)
				stats.sidewalk += islandRamps(geo, en.refuge)
			end
			if en.arrows then
				-- (behind a roundabout's crosswalk, square across as that is (or round the ring with it, following its edge),
				-- where they wouldn't clear it in front)
				local behind = entry and entry.walk and entry.arrows >= entry.walk[2]
				local back = if entry then en.base - en.dir * entry.arrows
					else en.base - en.dir * (if en.cw then cwDepth else 0)
				local arrowSlant = if en.follow then en.slant elseif behind then 0 else en.skew
				-- (right turn lanes going on round a slip lane's island: theirs before its nose and what's laid across the
				-- slip lane, see Plan2.slipShape)
				local nose = en.slipCut[en.dir] and en.slipArrow[en.dir]
				if nose and en.arrows.right > 0 and not en.arrows.entry then
					local turning, others = table.clone(en.arrows), table.clone(en.arrows)
					turning.left, others.right = 0, 0
					stats.junction += turnArrows(geo, turning, nose + en.dir * (S.StopLineGap + S.StopLineWidth), en.dir, 0)
					stats.junction += turnArrows(geo, others, back, en.dir, arrowSlant)
				else
					stats.junction += turnArrows(geo, en.arrows, back, en.dir, arrowSlant)
				end
			end
			-- Guide Lines: from its turn lanes onto the road it stops at, a line from each boundary of theirs with a lane
			-- either side (between two turning together, or between them and the lanes beside them: see guideLine)
			-- curving into the boundary as many lanes over among that road's lanes going that way (counted from the one by
			-- its middle, left turns; from the one by its edge, right turns), where its marks begin across its legs past
			-- every curb return of this road's here (its lines going on past them, without crosswalks)
			local J = en.ap.major
			if guides and not entry and en.turn and not J.roundabout and J.rec.id ~= ctx.rec.id and J.layout then
				local ap, sp = en.ap, en.turn
				local _, sgEnd = roadPoint(geo, en.base)
				local d0 = flatUnit(sgEnd.d) * en.dir
				local totalJ = J.hp.total
				local lo, hi = math.huge, -math.huge
				-- (this road's ways in there)
				local here: { any } = {}
				for _, a2 in joins.cuts do
					for _, c in (if a2.j == ap.j then a2.corners else {}) do
						local s = J.hp.project(if c.between then c.between.Q else c.tJ).s
						if J.hp.closed then
							s = ap.sJ + ((s - ap.sJ + totalJ / 2) % totalJ - totalJ / 2)
						end
						lo, hi = math.min(lo, s), math.max(hi, s)
					end
					if a2.j == ap.j then
						table.insert(here, a2)
					end
				end
				local jset: any = J.rec.settings
				local mode = jset.Crosswalks or DEFAULTS.Crosswalks
				local jcw = mode == "Always" or (mode ~= "Never"
					and (ctx.sidewalk[1] or ctx.sidewalk[-1] or J.sidewalk[1] or J.sidewalk[-1]) == true)
				local jzone = if jcw or (jset.StopLines or DEFAULTS.StopLines) ~= "All Approaches"
					then 0
					else (tonumber(jset.StopLineGap) or DEFAULTS.StopLineGap) + (tonumber(jset.StopLineWidth) or DEFAULTS.StopLineWidth)
				local jPath = junctionPath(ap)
				local jFollow, jBoxed = jPath ~= "Straight Across", jPath == "Corner To Corner"
				for _, turn in (if lo <= hi then { { sp.left, -1 }, { sp.right, 1 } } else {}) do
					-- (none for right turn lanes going on round a slip lane's island)
					if turn[1] >= 1 and not (turn[2] > 0 and en.slipCut[en.dir]) then
						local heading = Vector3.new(-d0.Z, 0, d0.X) * turn[2]
						local _, jsg = J.hp.point(ap.sJ)
						local dirJ = if heading:Dot(flatUnit(jsg.d)) >= 0 then 1 else -1
						local inner, outer, nJ, wJ = lanesOf(J, dirJ)
						if inner and outer then
							local c1, sg1 = J.hp.point(if dirJ > 0 then hi + jzone else lo - jzone)
							-- (following the ways in's edges there, J's marks at that end at a slant: clear of every corner of
							-- the roads stopping at it there, see legEnd and roadJoins' hubs - square across it too where they
							-- lie so, from the hub's furthest corner, not just this road's; Corner To Corner, where their edges
							-- meet J's, at the intersection itself; but round a slip lane, from this road's corners)
							local kJ, atJ, slipJ = 0, 0, true
							if jFollow then
								local lows, highs = legCorners(ap.j.hubAps or here, function(_: any, q: any): number
									local s = J.hp.project(q).s
									if J.hp.closed then
										s = ap.sJ + ((s - ap.sJ + totalJ / 2) % totalJ - totalJ / 2)
									end
									return s
								end, jBoxed)
								kJ, atJ, slipJ = legEnd(if dirJ > 0 then highs else lows, -dirJ, function(s: number): any
									local _, sg = J.hp.point(s)
									return sg
								end)
							end
							for k = 1, math.min(turn[1], nJ - 1, sp.n - 1) do
								local lat = if turn[2] < 0 then inner + dirJ * k * wJ else outer - dirJ * k * wJ
								if not slipJ then
									-- (clear of its crosswalk there, the stripes' or bars' square ends and the line's own reaching
									-- past that slant: see reachPast)
									local reachJ = if jcw then math.abs(kJ) * laneLineW / 2 + marksReach(kJ, true, false, jset) else 0
									c1, sg1 = J.hp.point(atJ + kJ * lat + dirJ * (jzone - reachJ))
								end
								local r1, d1 = flatUnit(sg1.r), flatUnit(sg1.d) * dirJ
								local q = c1 + r1 * lat
								-- (from where its marks begin there: following the edge, at their slant)
								local l0 = turnBoundary(sp, k, turn[2])
								local from = marksFrom(en, l0)
								stats.junction += guideLine(J, onSurface(geo, from, l0), d0,
									Vector3.new(q.X, 0, q.Z), d1, if turn[2] < 0 then 5 else 6)
							end
						end
					end
				end
			end
			if (guides or (src.bike ~= nil and S.BikeCrossingsThrough)) and not entry and J.rec.id ~= ctx.rec.id then
				table.insert(crossing, { en = en, geo = geo })
			end
		end
		markClip = {}
		for _, lt in legTurns do
			if lt.nose and lt.spans.right > 0 then
				-- (right turn lanes going on round a slip lane's island: theirs before its nose, see Plan2.slipShape)
				local turning, others = table.clone(lt.spans), table.clone(lt.spans)
				turning.left, others.right = 0, 0
				stats.junction += turnArrows(geo, turning, (lt.arrowAt or lt.nose) + lt.dir * (S.StopLineGap + S.StopLineWidth), lt.dir)
				stats.junction += turnArrows(acrossAt(geo, lt.at), others, lt.back, lt.dir, lt.skew)
			else
				stats.junction += turnArrows(acrossAt(geo, lt.at), lt.spans, lt.back, lt.dir, lt.skew)
			end
			-- Guide Lines: from this road's turn lanes (as above) into the road joining it on that side, where that road's
			-- marks begin
			for _, turn in (if guides then { { lt.spans.left, -1 }, { lt.spans.right, 1 } } else {}) do
				local ap: any = nil
				for _, a in (if turn[1] >= 1 and not (turn[2] > 0 and lt.nose) then lt.aps or {} else {}) do
					if a.side == turn[2] * lt.dir and a.minor.rec.id ~= ctx.rec.id then
						ap = a
						break
					end
				end
				local inner, outer, nM, wM = nil, nil, 0, 0
				if ap then
					inner, outer, nM, wM = lanesOf(ap.minor, -ap.dirIn)
				end
				if ap and inner and outer then
					local g = acrossAt(geo, lt.at)
					local _, sgAt = roadPoint(geo, lt.at)
					local d0, away = flatUnit(sgAt.d) * lt.dir, -ap.dIn
					local fwd = ap.dIn * ap.dirIn
					local rM = Vector3.new(-fwd.Z, 0, fwd.X)
					local e0 = Vector3.new(ap.e.X, 0, ap.e.Z)
					for k = 1, math.min(turn[1], nM - 1, lt.spans.n - 1) do
						local l1 = if turn[2] < 0 then inner + -ap.dirIn * k * wM else outer - -ap.dirIn * k * wM
						-- (from where its marks begin there, at their slant, to where that road's do, at theirs)
						local l0 = turnBoundary(lt.spans, k, turn[2])
						stats.junction += guideLine(ctx, onSurface(g, lt.at + lt.skew * l0, l0), d0,
							e0 + away * marksBack(ap, l1) + rM * l1, away, if turn[2] < 0 then 2 else 3)
					end
				end
			end
		end
		-- Diagonal Crosswalks (see diagonalsAt): across the junction from each corner's own ramp (see emitCorner) to the
		-- opposite one's, each stripe square to it and spaced along it as Zebra stripes are across a road (or two lines
		-- along its sides), as far out from its middle as they lie clear (all along their sides: a curb return bulges out
		-- between their corners): on this road between its crosswalks either side (clear of them at their slant, see
		-- marksReach); past its edge in a way in's mouth, short of that road's marks (see marksBack), or round a corner,
		-- short of the curb. A hair over the marks they cross, the second over the first.
		local function diagonals(leg: any): number
			-- (each way in's mouth, its frame there, and round each of its corners the pavement between the curb return and
			-- where the roads' edges meet; each side's corners nearest either end along this road, at the middle of the curb
			-- return's middle run, where its ramp lies)
			local apexes: any = { [1] = {}, [-1] = {} }
			local mouths: { any } = {}
			for _, ap in leg.aps do
				local f = flatUnit(ap.dIn) * ap.dirIn
				local mouth = {
					ap = ap, side = ap.side, e = Vector3.new(ap.e.X, 0, ap.e.Z), away = -flatUnit(ap.dIn),
					r = Vector3.new(-f.Z, 0, f.X), half = ap.minor.W / 2, corners = {},
				}
				-- (with no crosswalk, its stop line, by the mouth, lies across the lanes coming in alone, from their side by
				-- the middle out over any bike lane beside them: where l1 across it lies over that; a template road's, all)
				local a, b = lanesOf(ap.minor, ap.dirIn)
				mouth.stopped = function(l1: number): boolean
					if ap.minor.template or not ap.minor.layout then
						return true
					elseif not (a and b) then
						return false
					end
					return if (b :: number) > (a :: number) then l1 >= (a :: number) - 0.5 else l1 <= (a :: number) + 0.5
				end
				table.insert(mouths, mouth)
				for _, c in ap.corners do
					local line = if c.between then nil else curbLine(ap, c)
					local x = c.xBay or c.x
					if line and #line >= 2 and x then
						local poly = { Vector3.new(x.X, 0, x.Z) }
						for _, q in line do
							table.insert(poly, Vector3.new(q.X, 0, q.Z))
						end
						table.insert(mouth.corners, poly)
						local m = 1 + (#line - 2) // 2
						local at = { s = alongMajor(ap, c.tJ), p = (poly[m + 1] + poly[m + 2]) / 2 }
						local list = apexes[ap.side]
						if not list.lo or at.s < list.lo.s then
							list.lo = at
						end
						if not list.hi or at.s > list.hi.s then
							list.hi = at
						end
					end
				end
			end
			if not (apexes[1].lo and apexes[-1].lo) then
				return 0
			end
			local J = leg.aps[1].major
			local off = J.off or 0
			local near = leg.aps[1].sJ + off
			near = if closed then near % total else near
			local clrLo, clrHi = marksReach(leg.kLo, true, false) + 0.5, marksReach(leg.kHi, true, false) + 0.5
			-- (q within polygon poly, at least 0.25 from its curb: all but its first point)
			local function within(q: any, poly: { any }): boolean
				local inside, j = false, #poly
				for i = 1, #poly do
					local a, b = poly[i], poly[j]
					if (a.Z > q.Z) ~= (b.Z > q.Z) and q.X < a.X + (q.Z - a.Z) / (b.Z - a.Z) * (b.X - a.X) then
						inside = not inside
					end
					j = i
				end
				if not inside then
					return false
				end
				for i = 2, #poly - 1 do
					local a, ab = poly[i], poly[i + 1] - poly[i]
					local t = math.clamp((q - a):Dot(ab) / math.max(ab:Dot(ab), 1e-9), 0, 1)
					if (a + ab * t - q).Magnitude < 0.25 then
						return false
					end
				end
				return true
			end
			local function free(q: any): boolean
				local pr = J.hp.project(q)
				local s, l = unwrap(pr.s + off, near), pr.lateral
				if math.abs(l) <= ctx.W / 2 - 0.05 then
					return s >= leg.lo + leg.kLo * l + clrLo and s <= leg.hi + leg.kHi * l - clrHi
				end
				local side = if l > 0 then 1 else -1
				for _, mouth in mouths do
					if mouth.side == side then
						local d = q - mouth.e
						local l1 = d:Dot(mouth.r)
						if math.abs(l1) <= mouth.half - 0.05 then
							-- (short of its marks: where they begin, or, with no crosswalk, past its stop line's lanes, where
							-- its lines begin)
							local back = marksBack(mouth.ap, l1, true)
							if not mouth.stopped(l1) then
								back = marksBack(mouth.ap, l1)
							end
							return d:Dot(mouth.away) <= back - 0.5
						end
						for _, poly in mouth.corners do
							if within(q, poly) then
								return true
							end
						end
					end
				end
				return false
			end
			local made = 0
			local lines = S.CrosswalkStyle == "Lines"
			local w, half = if lines then S.LineWidth * 1.5 else S.StripeWidth, S.CrosswalkWidth / 2
			for i, pair in { { apexes[1].lo.p, apexes[-1].hi.p }, { apexes[1].hi.p, apexes[-1].lo.p } } do
				local A, B = pair[1], pair[2]
				local L = (B - A).Magnitude
				if L < 1 then
					continue
				end
				local u = (B - A) / L
				local n = Vector3.new(-u.Z, 0, u.X)
				-- (a stripe at t along it fits: all along its sides clear, finely enough that no curb bulges past them between)
				local steps = math.max(2, math.ceil(2 * half / 1.5))
				local function fits(t: number): boolean
					local c = A + u * t
					for _, a in { -1, 1 } do
						for k = 0, steps do
							if not free(c + u * (a * w / 2) + n * (half * (2 * k / steps - 1))) then
								return false
							end
						end
					end
					return true
				end
				if not fits(L / 2) then
					continue
				end
				-- (the last place one fits going out from its middle toward its end at `way`: in steps, then halving)
				local function reach(way: number): number
					local t = L / 2
					while true do
						local nxt = t + way * 0.5
						if nxt < 0 or nxt > L or not fits(nxt) then
							break
						end
						t = nxt
					end
					local a0, b0 = t, math.clamp(t + way * 0.5, 0, L)
					for _ = 1, 12 do
						local m = (a0 + b0) / 2
						if fits(m) then
							a0 = m
						else
							b0 = m
						end
					end
					return a0
				end
				local tA, tB = reach(-1), reach(1)
				local top = Tuning.MARK_TOP + 0.02 + 0.004 * i
				local function strip(p0: any, p1: any, width: number): number
					local pr = ctx.hp.project((p0 + p1) / 2)
					return emitStrip(model, src.white, Vector3.new(p0.X, surfaceHeight(ctx, p0), p0.Z),
						Vector3.new(p1.X, surfaceHeight(ctx, p1), p1.Z), width, Tuning.MARK_H, top, "Crosswalk",
						normalAt(ctx, pr.s, pr.lateral))
				end
				if lines then
					for _, sd in { -1, 1 } do
						local by = n * (sd * (half - w / 2))
						made += strip(A + u * (tA - w / 2) + by, A + u * (tB + w / 2) + by, w)
					end
				else
					-- (spaced to fill it, the outermost where they first fit: as many as keep the gaps nearest Stripe Gap)
					local gap, width = S.StripeGap, tB - tA + w
					local count = math.max(1, math.floor((width + gap) / (w + gap)))
					if (width - (count + 1) * w) / count > 0 then
						local over, under = (width - count * w) / math.max(count - 1, 1), (width - (count + 1) * w) / count
						if count == 1 or math.abs(under - gap) < math.abs(over - gap) then
							count += 1
						end
					end
					if count > 1 then
						gap = (width - count * w) / (count - 1)
					end
					local first = tA + (width - (count * w + (count - 1) * gap)) / 2
					for k = 0, count - 1 do
						local c = A + u * (first + k * (w + gap))
						made += strip(c - n * half, c + n * half, w)
					end
				end
			end
			return made
		end
		-- the legs either side of junctions where this road is the major one (across its bays, where it widens), and the
		-- ramps where their crosswalks meet its sidewalks
		for _, leg in legs do
			local drewBoth = false
			for _, k in loops do
				local lo, hi = leg.lo - shiftBy + k, leg.hi - shiftBy + k
				local reachOut = (if leg.cw then cwDepth else 0) + (if leg.stop then stopDepth else 0)
				local widen = legWiden[leg]
				local cuts = legCut[leg]
				-- (at a slant, see legEnd, reaching further along on one side)
				local reachLo, reachHi = reachOut + math.abs(leg.kLo) * ctx.W / 2, reachOut + math.abs(leg.kHi) * ctx.W / 2
				local drawn = { [1] = lo - reachLo >= 0 and lo <= len, [-1] = hi >= 0 and hi + reachHi <= len }
				drewBoth = drewBoth or (drawn[1] and drawn[-1])
				local refuges = legRefuge[leg] or {}
				if drawn[1] then
					local at = refuges[tostring(k) .. "1"]
					marks(lo, 1, leg.cw, leg.stop, leg.kLo, widen and widen[tostring(k) .. "1"], acrossAt(geo, lo),
						cuts and cuts[tostring(k) .. "1"], at and at.gap, not leg.risen)
					stats.sidewalk += islandRamps(acrossAt(geo, lo), at)
				end
				if drawn[-1] then
					local at = refuges[tostring(k) .. "-1"]
					marks(hi, -1, leg.cw, leg.stop, leg.kHi, widen and widen[tostring(k) .. "-1"], acrossAt(geo, hi),
						cuts and cuts[tostring(k) .. "-1"], at and at.gap, not leg.risen)
					stats.sidewalk += islandRamps(acrossAt(geo, hi), at)
				end
				-- Guide Lines (Turns And Straight): its lines between lanes going on, across the junction from the one leg's
				-- marks to the other's (moved over with its bays at either, see guideLine); not those among turn lanes going
				-- on round a slip lane's island before it (past its side, cuts: see Plan2.slipShape), none going on there
				if drawn[1] and drawn[-1] and #throughLines > 0 then
					local _, sLo = roadPoint(geo, lo)
					local _, sHi = roadPoint(geo, hi)
					local wLo, wHi = widen and widen[tostring(k) .. "1"], widen and widen[tostring(k) .. "-1"]
					for _, off in throughLines do
						local offLo = off + (if wLo then bayShiftAt(wLo, 1, (leg.bays[1] or {}).lanes, off) else 0)
						local offHi = off + (if wHi then bayShiftAt(wHi, -1, (leg.bays[-1] or {}).lanes, off) else 0)
						local side = if not S.TwoWay or off > endLayout.center then 1 else -1
						local dir = if S.TwoWay then side else 1
						local cut = cuts and cuts[tostring(k) .. dir]
						if not (cut and cut[side] and side * (if dir > 0 then offLo else offHi) > cut[side] + 1e-3) then
							stats.junction += guideLine(ctx, onSurface(acrossAt(geo, lo), lo + leg.kLo * offLo, offLo), flatUnit(sLo.d),
								onSurface(acrossAt(geo, hi), hi + leg.kHi * offHi, offHi), flatUnit(sHi.d), 1)
						end
					end
				end
				for _, rp in leg.ramps do
					local wd = widen and widen[tostring(k) .. rp.dir]
					if drawn[rp.dir] then
						stats.sidewalk += walkRampAt({
							r0 = rp.r0 - shiftBy + k, r1 = rp.r1 - shiftBy + k, F = rp.F, side = rp.side, keep = rp.keep,
						}, if wd then wd[rp.side] else 0)
					end
				end
			end
			if leg.cw and drewBoth and diagonalsAt(leg.aps[1]) then
				stats.junction += diagonals(leg)
			end
		end
	end
	-- (how far a bike lane on `side` lies moved over at road end en, for its crossing over the road it crosses, see the
	-- Bike Crossings below: in past turn lanes by the curb swapping with it, see the minor ends above; or with its bays:
	-- out with the edge past an emergency lane, or by the curb with turn lanes added inside it (a two-way one's always
	-- are), else with the lanes beside it, a bike pocket's, as shiftedMouths' shiftAt has it)
	local function crossShift(en: any, side: number): number
		if en.swap and en.swap[side] then
			return -side * en.swap[side]
		elseif not en.widen then
			return 0
		end
		return if endLayout.spans[side].out or not Plan2.bikePocket(en.ap.bayLanes, en.widen, side, en.dir, endLayout.laneW)
			then side * (en.widen[side] or 0)
			else bayShiftAt(en.widen, en.dir, en.ap.bayLanes, side * edgeLineAt(endLayout, side))
	end
	-- (how wide the line along the inner side of its bike lane on `side` is, carried across a road: the edge line's, where that's what runs
	-- there, else the bike lane's own)
	local function bikeInner(side: number): number
		return if endLayout.spans[side].line then S.LineWidth else edgeLineW
	end
	-- Guide Lines (Turns And Straight): where this road crosses one at a junction, its lines between lanes going the
	-- same way carried straight across it (see guideLine), from where its marks begin on the one side to the other
	-- (moved over with its bays at either); not those among turn lanes going on round a slip lane's island on the way in
	-- (past its side, slipCut: see the ends above), nor one starting or ending where a bike crossing's line does (the
	-- bike lane moved in past such turn lanes, its inner line where that between the lanes was), which it would lie along
	if #throughLines > 0 and #crossing >= 2 then
		local lw = S.LineWidth
		for _, a in crossing do
			for _, b in crossing do
				if a.en.dir > 0 and b.en.dir < 0 and a.en.ap.j == b.en.ap.j then
					local _, sa = roadPoint(a.geo, a.en.base)
					local _, sb = roadPoint(b.geo, b.en.base)
					for _, off in throughLines do
						local offA = off + (if a.en.widen then bayShiftAt(a.en.widen, a.en.dir, a.en.ap.bayLanes, off) else 0)
						local offB = off + (if b.en.widen then bayShiftAt(b.en.widen, b.en.dir, b.en.ap.bayLanes, off) else 0)
						local side = if not S.TwoWay or off > endLayout.center then 1 else -1
						local into = if side > 0 then a.en else b.en
						local cut = into.slipCut and into.slipCut[side]
						local onBike = false
						for _, bs in (if src.bike and S.BikeCrossingsThrough then { 1, -1 } else {}) do
							local lo, hi = shoulderSpan(endLayout, bs, true)
							local bin = if not S.TwoWay or bs > 0 then a.en else b.en
							if ctx.bike[bs] and lo and hi and not (bin.slipEnd and bin.slipEnd[bs]) then
								for _, ln in { { lo - bikeInner(bs) / 2, bikeInner(bs) }, { hi - lw / 2 - Tuning.LEVEL_STEP, lw } } do
									local at, apart = bs * ln[1], (laneLineW + ln[2]) / 2
									onBike = onBike or math.abs(offA - (at + crossShift(a.en, bs))) < apart
										or math.abs(offB - (at + crossShift(b.en, bs))) < apart
								end
							end
						end
						if not (cut and side * (if into == a.en then offA else offB) > cut + 1e-3) and not onBike then
							stats.junction += guideLine(a.en.ap.major, onSurface(a.geo, marksFrom(a.en, offA), offA), flatUnit(sa.d),
								onSurface(b.geo, marksFrom(b.en, offB), offB), flatUnit(sb.d), 4)
						end
					end
				end
			end
		end
	end
	-- Bike Crossings Through Intersections: where this road crosses one at a junction, each of its bike lanes carried
	-- across it as across a side road's mouth, in dashed paint and lines (the inner one where the edge line or its own
	-- runs, the outer a level step in from its outer side), from where its marks begin on the one side to the other's,
	-- along a curve (Plan2.crossingPath) where its bays move it over at either (with the lanes beside it, or past an
	-- emergency lane with the edge). A hair over the other road's crossing over this one's mouth and its guide lines, so
	-- none lie in one plane where they cross.
	-- (one along curve(off), off = its unsigned offset across, lo..hi as shoulderSpan has it, inner = how wide the line along its
	-- inner side is, see bikeInner, on road J's surface: the paint's top `top`, the lines' lineTop; each of the lines' dashes beside
	-- one of the paint's, square to it, where they lie whether painted or not: so they keep to its sides round its bends, as lines
	-- each along a curve of its own, bending at its own places, wouldn't; twoWay: and down its middle, in the Center Color, as along
	-- the road; avoid (optional, a test of a point on J): left out where its paint would lie over such points, the runs either side
	-- kept)
	local function bikeCrossing(J: any, curve: any, lo: number, hi: number, inner: number, top: number, lineTop: number?, twoWay: boolean?,
		avoid: ((any) -> boolean)?)
		local lw = S.LineWidth
		local paint = src.bike.surface
		local m = (lo + hi) / 2
		local whole = curve(m)
		if #whole < 2 then
			return
		end
		-- (which way across the paint's dashes the offsets grow)
		local sgn = if Plan2.cross(whole[2] - whole[1], curve(hi)[1] - whole[1]) >= 0 then 1 else -1
		local runs: { any } = { whole }
		if avoid then
			runs = { {} }
			for _, q in whole do
				if avoid(q) then
					if #runs[#runs] > 0 then
						table.insert(runs, {})
					end
				else
					table.insert(runs[#runs], q)
				end
			end
		end
		-- (a dash from a to b on J's surface in lineSrc's look, `wide` across, bent where it would stand off it by more than the fold gap)
		local function dashOn(a: any, b: any, depth: number, lineSrc: any, wide: number): number
			local ha, hb = surfaceHeight(J, a), surfaceHeight(J, b)
			local c = (a + b) / 2
			local bow = surfaceHeight(J, c) - (ha + hb) / 2
			if math.abs(bow) > Tuning.FOLD_GAP and depth < 3 then
				return dashOn(a, c, depth + 1, lineSrc, wide) + dashOn(c, b, depth + 1, lineSrc, wide)
			end
			local up = math.max(bow, 0)
			return emitStrip(model, lineSrc, Vector3.new(a.X, ha + up, a.Z), Vector3.new(b.X, hb + up, b.Z), wide,
				Tuning.MARK_H + math.abs(bow), lineTop or Tuning.MARK_TOP, "Dash")
		end
		local lines: { any } = { { lo - inner / 2, src.white, inner }, { hi - lw / 2 - Tuning.LEVEL_STEP, src.white, lw } }
		if twoWay and src.center then
			table.insert(lines, { m, src.center, lw })
		end
		for _, mid in runs do
			if #mid >= 2 then
				-- (Bike Conflict Paint Solid: the paint all across, its lines dotted alone, where its dashes would lie)
				local solid = paint ~= nil and S.BikeConflictPaint == "Solid"
				local made, sections = emitDashed(if paint and not solid then model else nil, if solid then nil else paint, mid,
					false, hi - lo, 3.4, 2.6, table.create(#mid, 0), nil, top, "BikeLane")
				if solid then
					made = emitPolyline(model, paint, mid, false, hi - lo, table.create(#mid, 0), top, "BikeLane")
				end
				stats.bike += made
				for _, ln in lines do
					for _, sec in sections do
						local c = Vector3.new(sec.at.X, 0, sec.at.Z) + sec.across * (sgn * (ln[1] - m))
						local along = Vector3.new(sec.across.Z, 0, -sec.across.X) * 1.5
						stats.bike += dashOn(c - along, c + along, 0, ln[2], ln[3])
					end
				end
			end
		end
	end
	if src.bike and S.BikeCrossingsThrough and #crossing >= 2 then
		-- (where the crossing's dashes, square across it, begin at road end en clear of its marks all across the bike lane
		-- (lo..hi on `side`, moved over by sh): at a slant, where they reach furthest into the junction)
		local function clearOf(en: any, lo: number, hi: number, side: number, sh: number): number
			local a, b = marksFrom(en, side * lo + sh), marksFrom(en, side * hi + sh)
			return if en.dir > 0 then math.max(a, b) else math.min(a, b)
		end
		for _, a in crossing do
			for _, b in crossing do
				if a.en.dir > 0 and b.en.dir < 0 and a.en.ap.j == b.en.ap.j then
					local J = a.en.ap.major
					for _, side in { 1, -1 } do
						local lo, hi = shoulderSpan(endLayout, side, true)
						-- (not one going on round a slip lane's island on the way in, by the curb with the lanes turning there:
						-- it ends where the curb return leaves the edge, see the minor ends above)
						local into = if not S.TwoWay or side > 0 then a.en else b.en
						if ctx.bike[side] and lo and hi and not (into.slipEnd and into.slipEnd[side]) then
							local _, sa = roadPoint(a.geo, a.en.base)
							local _, sb = roadPoint(b.geo, b.en.base)
							local dA, dB = flatUnit(sa.d), flatUnit(sb.d)
							local shA, shB = crossShift(a.en, side), crossShift(b.en, side)
							local fromA, fromB = clearOf(a.en, lo, hi, side, shA), clearOf(b.en, lo, hi, side, shB)
							-- (straight across where J's marks beside it follow this road's edges: see Plan2.crossingPath)
							local straight = junctionPath(a.en.ap) ~= "Straight Across"
							-- (and there, not over J's raised island where it runs on across J's crosswalks to their side by the
							-- junction, its end square across J: see refugeAt; the crossing broken there, as by a cut through it)
							local isl = J.layout and J.layout.island
							local avoid = if straight and isl and J.rec.settings.MedianEnd == "Sidewalk With Ramps"
								then function(q: any): boolean
									return math.abs(J.hp.project(q).lateral - J.layout.center) <= isl + (hi - lo) / 2 + 1
								end
								else nil
							bikeCrossing(J, function(off: number): { any }
								local lA, lB = side * off + shA, side * off + shB
								return Plan2.crossingPath(J, onSurface(a.geo, fromA, lA), dA, a.en.ap.e,
									a.en.ap.along, onSurface(b.geo, fromB, lB), dB, b.en.ap.e, b.en.ap.along,
									(hi - lo) / 2 + math.max(bikeInner(side), S.LineWidth), straight)
							end, lo, hi, bikeInner(side), Tuning.SHOULDER_TOP + 0.0075, Tuning.MARK_TOP + 0.021, endLayout.spans[side].twoWay,
								avoid)
						end
					end
				end
			end
		end
	end
	-- and across a side road's mouth where added turn lanes move its bike lane over at either side of the mouth (see
	-- Plan2.bikeShifted): from where it lies on the mouth's one side (the bay of the traffic arriving there moving it,
	-- if any) to where it lies on the other (the other way's), at the heights of a crossing straight across a mouth
	for _, sm in (if src.bike then shiftedMouths else {}) do
		local side = sm.side
		local lo, hi = shoulderSpan(endLayout, side, true)
		if lo and hi then
			local function shiftAt(dir: number): number
				local mb = sm.mbs[dir]
				if not (mb and mb.w) then
					return 0
				elseif endLayout.spans[side].out or not Plan2.bikePocket(mb.lanes, mb.w, side, dir, endLayout.laneW) then
					-- (out with the edge: past an emergency lane, or by the curb with no turn lanes added past it)
					return side * (mb.w[side] or 0)
				end
				return bayShiftAt(mb.w, dir, mb.lanes, side * edgeLineAt(endLayout, side))
			end
			local sh0, sh1 = shiftAt(1), shiftAt(-1)
			local _, sg0 = roadPoint(ctx, sm.s0)
			local _, sg1 = roadPoint(ctx, sm.s1)
			local d0, d1 = flatUnit(sg0.d), flatUnit(sg1.d)
			bikeCrossing(ctx, function(off: number): { any }
				return Plan2.guideCurve(ctx, onSurface(ctx, sm.s0, side * off + sh0), d0, onSurface(ctx, sm.s1, side * off + sh1),
					d1)
			end, lo, hi, bikeInner(side), Tuning.SHOULDER_TOP + 0.0025, nil, endLayout.spans[side].twoWay)
		end
	end
	stats.total = stats.surface + stats.corner + stats.marking + stats.barrier + stats.shoulder + stats.sidewalk + stats.platform
		+ stats.junction + stats.bike + stats.parking + stats.lanes + stats.fill + stats.street
	return model, stats
end

return {
	buildJoined = buildJoined,
}
