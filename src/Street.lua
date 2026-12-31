--[[
	Street: What's placed along a Generated road (Street Features tab, see StreetTab): speed bumps, crosswalks anywhere along it
	(raised, or on the road itself), manhole covers and storm drains; street furniture beside it (lamps, trees, benches and the like: see Furniture);
	and cul-de-sacs at its ends (built as roundabouts are: see CulDeSac).
	A road keeps its own (rec.street, a list of { kind, a, b: where on its centerline it is (the one place twice, kept as a driveway's
	two ends are), out: the way out to its side, x: how far out that way a manhole lies, e: which end a cul-de-sac is at ("start" or
	"finish"), set: its own settings, Config.STREET.KEYS }), so each stays where it is however the road is built again. The covers and
	drains a road has all along it (Manholes, Storm Drains: settings of the road's) aren't kept: placed works out where they go.
	placed finds all of them along the road about to be built; open leaves out what doesn't fit there (an intersection, a level
	crossing, a driveway, another of them) and opens the road for the rest: its lines, paint, stalls, median and curb; StreetParts builds
	them; explain says why any couldn't be. selected: those among what's selected; onRoad: where along a road something clicked lies.
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local Driveways = require(script.Parent.Driveways)
local Furniture = require(script.Parent.Furniture)
local Lanes = require(script.Parent.Lanes)
local RoadData = require(script.Parent.RoadData)

local STREET = Config.STREET
local DEFAULTS = Config.DEFAULTS
local S = Config.S
local edgeLineAt = Lanes.edgeLineAt
local reservedLanes = Lanes.reservedLanes
local reservedReach = Lanes.reservedReach

local Street: any = {}
-- how many of each kind have been placed since Studio opened, for the tutorial
Street.count = { ["Speed Bump"] = 0, Crosswalk = 0, Manhole = 0, ["Storm Drain"] = 0, ["Cul-De-Sac"] = 0 }
-- the kinds, in the order the tab has them; what each is called; and the Model each is built as, inside its road's, with its attribute
-- saying which of the road's own it is (none on a cover or drain that comes with the road)
Street.KINDS = { "Speed Bump", "Crosswalk", "Manhole", "Storm Drain", "Cul-De-Sac" }
Street.NOUN = {
	["Speed Bump"] = "speed bump", Crosswalk = "crosswalk", Manhole = "manhole cover", ["Storm Drain"] = "storm drain",
	["Cul-De-Sac"] = "cul-de-sac",
}
Street.MODEL = {
	["Speed Bump"] = "SpeedBump", Crosswalk = "MidblockCrosswalk", Manhole = "Manhole", ["Storm Drain"] = "StormDrain",
	["Cul-De-Sac"] = "CulDeSac",
}
Street.ATTR = "StreetIndex"
-- (street furniture: kinds of its own, each kept as those are)
Street.FURNITURE = STREET.FURNITURE
for _, kind in Street.FURNITURE do
	Street.count[kind], Street.NOUN[kind], Street.MODEL[kind] = 0, Furniture.INFO[kind].noun, Furniture.INFO[kind].model
end
Street.settle = Furniture.settle
-- What several of `kind` are called.
function Street.many(kind: string): string
	return if Furniture.INFO[kind] then Furniture.INFO[kind].many else Street.NOUN[kind] .. "s"
end

-- how near a road's end, or another of them, one may lie (studs); how high a curb a raised crosswalk is level with where the road has
-- none; how far short of a crosswalk or its ramp a stop line begins, and how deep a row of yield teeth is; how far a cover or a drain
-- that comes with the road may move along it to clear what's there
local ROOM, CURB, BEFORE, TEETH = 0.25, 0.5, 2, 2
local SHIFTS = { 0, 4, -4, 8, -8, 12, -12, 16, -16 }
-- (street furniture: how far along it may move to clear what's there; how far off the corner of an intersection, off a level crossing and off a driveway or a
-- crosswalk it stands at the least; how far apart a tree and a lamp are, in rows of them, where there's room: no lamp stands in a crown; and a row's trees
-- once one of them has moved along)
local STEPS, CORNER, GATES, ASIDE, CROWN, GROVE = { 0, 2, -2, 4, -4, 6, -6, 8, -8, 10, -10, 12, -12 }, 12, 14, 1.2, 10, 6.5
-- a crosswalk's top at least this far under the sidewalk's has a ramp down to it in the curb
local STEP = 0.06
Street.STEP = STEP

-- why one wasn't built, and the order they're told of in
local ORDER = {
	"junction", "crossing", "driveway", "stands", "clear", "pads", "wide", "blank", "other", "bend", "end", "carried", "loop", "short",
	"stop", "stand", "hides", "tunnel", "air", "gone", "style", "texture",
}
local WHY = {
	junction = "an intersection, a side road, a ramp or a cul-de-sac is there",
	crossing = "a level crossing is there",
	driveway = "a driveway is there",
	stands = "the median or a barrier stands there",
	clear = "the lanes it keeps clear of, and what stands on the road, leave no room for it",
	pads = "no lane has room for a cushion there, that wide and that far from the curbs (see Cushion Width, Gap At The Curbs), past what it "
		.. "keeps clear of and what stands on the road",
	wide = "the road is too narrow for one that big",
	blank = "nothing of it would show, as it's set (turn on Raised, or pick some Crosswalk Stripes)",
	other = "another one, or another street feature, is there",
	bend = "the road bends too sharply there",
	["end"] = "it's right at the road's end",
	carried = "the road carries on into another there",
	loop = "the road is a loop, with no end",
	short = "the road is too short for one that big",
	stop = "a stop is there",
	stand = "a traffic light, a sign or a pole stands there",
	hides = "it would stand right before a traffic light or a sign, and hide it",
	tunnel = "the road runs in a tunnel there",
	air = "there's nothing beside the road for it to stand on (a sidewalk would do, or ground no more than 8 studs under it)",
	gone = "the road doesn't run past there any more",
	style = "only Generated roads have them",
	texture = "a road with texture markings has none (Markings As: Parts)",
}
Street.WHY = WHY

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end

local function flatUnit(v: any): any
	local f = flat(v)
	return if f.Magnitude > 1e-9 then f.Unit else Vector3.xAxis
end

-- The road being built, as something is laid on it (env: see open, StreetParts.lay): at(s, l), the point of its surface s along it and l
-- out to its right: square to its pieces, turning into the bisector of each bend beside it, as its edges do; slant(s), how much further
-- along it that line across it runs for each stud right; up(s), the way straight up from it there; way(s), the way it runs; bends(s0,
-- s1), where between them it bends or leans on. Worked out once for each road built.
function Street.surfaceOf(env: any): any
	if env.surface then
		return env.surface
	end
	local segs, closed = env.segs, env.closed
	local n = #segs
	local cum = table.create(n + 1, 0)
	for i, sg in segs do
		cum[i + 1] = cum[i] + sg.len
	end
	local total = cum[n + 1]
	local function seek(s: number): (number, number)
		if closed then
			s %= total
		end
		local lo, hi = 1, n
		while lo < hi do
			local mid = (lo + hi + 1) // 2
			if cum[mid] <= s then
				lo = mid
			else
				hi = mid - 1
			end
		end
		return lo, math.clamp((s - cum[lo]) / math.max(segs[lo].len, 1e-9), 0, 1)
	end
	-- (the pieces either side of point v of its path)
	local function beside(v: number): (any, any)
		return if v > 1 then segs[v - 1] elseif closed then segs[n] else nil, if v <= n then segs[v] elseif closed then segs[1] else nil
	end
	-- (how much further along piece sg the bisector of its bend at point v of the path lies, for each stud out to the right)
	local function lean(v: number, sg: any): number
		local a, b = beside(v)
		if not (a and b) then
			return 0
		end
		local r = flatUnit(sg.r)
		local m = flatUnit(a.r) + flatUnit(b.r)
		if m.Magnitude < 1e-3 then
			return 0
		end
		return math.clamp(m:Dot(flatUnit(sg.d)) / math.max(m:Dot(r), 1e-6), -4, 4)
	end
	local U: any = {}
	-- (from the bisector at either end of a piece to square across it, within as far as keeps those lines from crossing)
	local wide = env.halfW + (if S.LeftSidewalk or S.RightSidewalk then math.max(S.SidewalkWidth, 0) else 0)
	function U.slant(s: number): number
		local i, f = seek(s)
		local sg = segs[i]
		local x, len = f * sg.len, sg.len
		local k = 0
		for _, one in { { i, x }, { i + 1, len - x } } do
			local by = lean(one[1], sg)
			local reach = math.min(math.max(1.5 * wide * math.abs(by), 0.5), len / 2)
			k += by * math.max(1 - one[2] / math.max(reach, 1e-6), 0)
		end
		return k
	end
	function U.at(s: number, l: number): any
		local i, f = seek(s)
		local sg = segs[i]
		local c = sg.a + sg.d * (f * sg.len)
		local on, r = sg.d * (U.slant(s) * l / math.max(flat(sg.d).Magnitude, 0.2)), flatUnit(sg.r)
		local k = if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * f else 0
		local q = Vector3.new(c.X + on.X + r.X * l, c.Y + on.Y + k * l, c.Z + on.Z + r.Z * l)
		return Vector3.new(q.X, U.top(q, c) or q.Y, q.Z)
	end
	-- How high the road's surface is at plan point q (about as high as q is): by its edge, or just off it, as it is a little nearer the
	-- point `to` on it; nil where it's further off, or not known yet.
	function U.top(q: any, to: any): number?
		if not env.top then
			return nil
		end
		local y = env.top(q)
		local far = if y then 0 else flat(to - q).Magnitude
		return if far > 1 then env.top(q:Lerp(to, 0.3 / far)) else y
	end
	function U.way(s: number): any
		return segs[(seek(s))].d
	end
	function U.up(s: number): any
		local i, f = seek(s)
		local p = segs[i].a + segs[i].d * (f * segs[i].len)
		local _, up = Banking.frame(segs[i].d, p)
		local a, b = nil, nil
		if f < 1e-4 then
			a, b = beside(i)
		elseif f > 1 - 1e-4 then
			a, b = beside(i + 1)
		end
		if a and b then
			local _, one = Banking.frame(a.d, p)
			local _, two = Banking.frame(b.d, p)
			up = (one + two).Unit
		end
		return up
	end
	function U.bends(s0: number, s1: number): { number }
		local list = {}
		for v = if closed then 1 else 2, n do
			local a, b = beside(v)
			if (a.d - b.d).Magnitude > 1e-4 or a.k0 or b.k0 then
				for lap = if closed then -1 else 0, if closed then 1 else 0 do
					local s = cum[v] + lap * total
					if s > s0 + 0.02 and s < s1 - 0.02 then
						table.insert(list, s)
					end
				end
			end
		end
		table.sort(list)
		return list
	end
	-- Whether something across the whole road from s0 to s1 along it would fold over itself: round a corner, or a bend tighter than
	-- the road is wide.
	function U.folds(s0: number, s1: number): boolean
		for v = if closed then 1 else 2, n do
			local a, b = beside(v)
			for lap = if closed then -1 else 0, if closed then 1 else 0 do
				local s = cum[v] + lap * total
				local by = math.abs(lean(v, b))
				if by > 1e-3 and s > s0 - by * env.halfW and s < s1 + by * env.halfW then
					if by > math.tan(math.rad(17.5)) or by * env.halfW > 0.45 * math.min(a.len, b.len) then
						return true
					end
				end
			end
		end
		return false
	end
	-- Something `half` studs either way along its edge at s (l: how far out to its right that is), moved to lie on the straight run of the
	-- edge there alone where that's long enough: where its middle is, and on what: { the piece, how far along it }.
	function U.run(s: number, l: number, half: number): (number, any)
		local i = seek(s)
		local sg = segs[i]
		local lap = if closed then math.floor(s / total) * total else 0
		local a, b = cum[i] + lap + lean(i, sg) * l, cum[i + 1] + lap + lean(i + 1, sg) * l
		local mid = if b - a < 2 * half + 0.1 then (a + b) / 2 else math.clamp(s, a + half + 0.05, b - half - 0.05)
		return mid, { sg, mid - lap - cum[i] }
	end
	env.surface = U
	return U
end

-- Settings of one of `kind`'s own: what `set` has for each of its settings (each what it may be), or the default.
function Street.settings(kind: string, set: any): any
	local out = {}
	for _, k in STREET.KEYS[kind] do
		local v = set and set[k]
		v = if Config.fits(k, v) then v else DEFAULTS[k]
		out[k] = if type(v) == "table" then table.clone(v) else v
	end
	return out
end

-- What a bump's settings `set` become with another style picked: that one's own size and markings, where they're the last one's own (never
-- one that was set).
function Street.restyled(set: any, style: string): any
	local was, now, out = STREET.BUMPS[set.BumpStyle], STREET.BUMPS[style], {}
	for k, v in if was and now and style ~= set.BumpStyle then now else {} do
		if set[k] == was[k] then
			out[k] = v
		end
	end
	return out
end

-- One of `kind` s along road ctx (its context), as a road keeps it: side, the side of the road it's on (1: its right, -1: its left), x
-- how far out from the road's middle toward there (a manhole's), set: the settings it takes its own from.
function Street.new(ctx: any, kind: string, s: number, side: number, set: any, x: number?): any
	local p, sg = ctx.hp.point(s)
	local out = flat(sg.r).Unit * side
	return {
		kind = kind, a = { p.X, p.Y, p.Z }, b = { p.X, p.Y, p.Z }, out = { out.X, out.Z }, x = x, set = Street.settings(kind, set),
	}
end

-- How high the top of a crosswalk with settings set lies over a road with settings `road`: 0 where it's on the road itself.
function Street.crossHeight(set: any, road: any): number
	if set.MidblockRaised ~= true then
		return 0
	end
	local own = tonumber(set.MidblockHeight) or 0
	if own > 0 then
		return own
	end
	-- (flush with the road where its sidewalks are)
	local walks = road.LeftSidewalk == true or road.RightSidewalk == true
	return if walks then math.max(tonumber(road.CurbHeight) or DEFAULTS.CurbHeight, 0) else CURB
end

-- What else of the road a crosswalk with settings set takes, on a road with settings `road`: how far before it the lines for the traffic
-- coming up to it begin (0: it has none), and how its ramps in the curbs lie, where the sidewalk's higher ({ deep: into the sidewalk,
-- sides: how far they slope out to either side }; nil: it needs none).
function Street.approach(set: any, road: any): (number, any)
	local stop = 0
	if set.MidblockLines == "Stop Lines" then
		stop = BEFORE + math.max(tonumber(road.StopLineWidth) or DEFAULTS.StopLineWidth, 0.1)
	elseif set.MidblockLines == "Yield Lines" then
		stop = BEFORE + TEETH
	end
	local drop = (tonumber(road.CurbHeight) or DEFAULTS.CurbHeight) - Street.crossHeight(set, road)
	if drop <= STEP or not (road.LeftSidewalk == true or road.RightSidewalk == true) then
		return stop, nil
	end
	local walk = math.max(tonumber(road.SidewalkWidth) or DEFAULTS.SidewalkWidth, 0.5)
	return stop, { deep = math.clamp(6 * drop, math.min(1.5, walk), walk), sides = math.clamp(4 * drop, 1, 3) }
end

-- The crosswalks at the intersections of a road with settings `set`: how high their tops lie over it (0: on the road itself) and how long
-- the ramp either side of them is (Raised Crosswalks), and how deep all of one is along the road, its ramps too.
function Street.risen(set: any): (number, number)
	if set.RaisedCrosswalks ~= true or (set.Style or DEFAULTS.Style) ~= "Generated" then
		return 0, 0
	end
	local high = Street.crossHeight({ MidblockRaised = true }, set)
	if high <= 0.02 then
		return 0, 0
	end
	return high, math.max(tonumber(set.RaisedRamp) or DEFAULTS.RaisedRamp, 0.5)
end
function Street.walkDepth(set: any): number
	local _, ramp = Street.risen(set)
	return (tonumber(set.CrosswalkWidth) or DEFAULTS.CrosswalkWidth) + 2 * ramp
end

-- How big a cul-de-sac with settings set (its own) is on a road `width` wide: how far out from its middle its edge lies (never less than
-- 6 studs out from the road's own), how far out its island's does (0: it has none; ISLAND studs at the least, 8 left to drive on round it),
-- and how round the curb turns in to it.
local ISLAND = 3
function Street.circle(set: any, width: number): (number, number, number)
	local own = tonumber(set.CulDeSacRadius) or 0
	local radius = math.max(if own > 0 then own else width / 2 + 20, width / 2 + 6)
	local island = if set.CulDeSacIsland == true and radius - 8 >= ISLAND
		then math.clamp(set.CulDeSacIslandRadius, ISLAND, radius - 8)
		else 0
	return radius, island, math.max(set.CulDeSacCorner, 0.5)
end

-- How far to either side of its middle one of `kind` with settings set reaches along a road with settings `road`.
function Street.half(kind: string, set: any, road: any): number
	if kind == "Speed Bump" then
		return math.max(set.BumpLength, 0.5) / 2
	elseif kind == "Crosswalk" then
		local ramp = if Street.crossHeight(set, road) > 0.02 then math.max(set.MidblockRamp, 0.2) else 0
		return math.max(set.MidblockWidth, 1) / 2 + ramp
	elseif kind == "Manhole" then
		return math.max(set.ManholeSize, 0.5) / 2
	elseif kind == "Cul-De-Sac" then
		return (Street.circle(set, tonumber(road.Width) or DEFAULTS.Width))
	elseif Furniture.INFO[kind] then
		return (Furniture.foot(kind, set))
	end
	return math.max(set.DrainLength, 0.5) / 2
end

-- The same, with all it needs of the road and its curbs: a crosswalk's lines before it, and its ramps in the curbs.
function Street.takes(kind: string, set: any, road: any): number
	local half = Street.half(kind, set, road)
	if kind ~= "Crosswalk" then
		return half
	end
	local stop, ramp = Street.approach(set, road)
	return math.max(half + stop, math.max(set.MidblockWidth, 1) / 2 + (if ramp then ramp.sides else 0))
end

-- How far out from the road's edge on `side` the middle of a piece of street furniture stands (kind; set: its settings; env: see open), and whether that's on
-- the sidewalk: as far as it's set to be; on a sidewalk clear of the curb and of a barrier along that; set to stand past that, right past it.
function Street.outOf(kind: string, set: any, side: number, env: any): (number, boolean)
	local _, half = Furniture.foot(kind, set)
	local gap, bar = math.max(tonumber(set.FurnitureGap) or DEFAULTS.FurnitureGap, 0), env.barrier(side) or 0
	if not env.sidewalk(side) then
		return math.max(gap, bar + half + 0.4), false
	end
	local wide = math.max(S.SidewalkWidth, 0.5)
	if gap > wide - 0.1 and bar == 0 then
		return math.max(gap, wide + half + 0.4), false
	end
	local least, most = half + 0.45, wide - bar - half - 0.15
	return if most < least then (wide - bar) / 2 else math.clamp(gap, least, most), true
end

-- What a storm drain with settings set has on a road with settings `road` in force (S), its edge `out` from the middle, `walks` where there's a
-- sidewalk: how wide its grate is (nil: it has none in the road; never past the road's middle), whether it has an opening in the curb,
-- and how high that is.
function Street.drain(set: any, out: number, walks: boolean): (number?, boolean, number)
	-- (an opening needs a curb tall enough to have it)
	local round = if S.SidewalkStyle == "Detailed" then math.clamp(S.CurbRounding, 0, S.CurbHeight) else 0
	local tall = math.min(0.72 * S.CurbHeight, S.CurbHeight - round)
	local opening = set.DrainStyle ~= "Grate" and walks and tall > 0.12
	local wide = if set.DrainStyle ~= "Curb Opening" or not opening
		then math.clamp(set.DrainWidth, 0.3, math.max(out - 0.2, 0.3))
		else nil
	return wide, opening, tall
end

-- The middles of the lanes a road's manholes lie in, out to its right: on its right side and on its left (a one-way road's outermost
-- lanes; a wide one's middle lane each way).
local function laneMiddles(ctx: any, perDir: number): (number, number)
	local layout = ctx.layout
	local k = if ctx.twoWay then math.ceil(math.max(math.floor(perDir), 1) / 2) else 1
	return layout.innerR - (k - 0.5) * layout.laneW, -layout.innerL + (k - 0.5) * layout.laneW
end

-- How the covers or drains (kind) road rec has all along it, `every` studs apart, are laid out over its `total` studs: how long the road they're
-- spread over is, and how far along that this one starts. Its own, but for part of a road split in two: that one's, while it's as long
-- as it was cut and they're as far apart, so none moves (rec.cut: see RoadSplit).
function Street.spread(rec: any, kind: string, every: number, total: number): (number, number)
	local of = type(rec.cut) == "table" and type(rec.cut.along) == "table" and rec.cut.along[kind]
	if type(of) == "table" and tonumber(of.whole) and tonumber(of.from) and of.every == every and math.abs((tonumber(of.long) or 0) - total) < 1 then
		return of.whole, of.from
	end
	return total, 0
end

-- The covers and drains road rec (ctx: its context) has all along it, by its own settings: each { kind, s, side, x, set }.
function Street.along(rec: any, ctx: any): { any }
	local out: { any } = {}
	local function get(k: string): any
		local v = rec.settings[k]
		return if Config.fits(k, v) then v else DEFAULTS[k]
	end
	local total = ctx.hp.total
	local function each(kind: string, every: number, fn: (number, number) -> ())
		local whole, from = Street.spread(rec, kind, every, total)
		local n = math.max(1, math.floor(whole / math.max(every, 5) + 0.5))
		-- (round a loop that was split: on into its next lap)
		for k = 1, 2 * n do
			local s = (k - 0.5) * whole / n - from
			if s >= 0 and s < total then
				fn(s, (k - 1) % n + 1)
			end
		end
	end
	if get("Manholes") == true then
		local set, place = Street.settings("Manhole", rec.settings), get("ManholePlace")
		local right, left = laneMiddles(ctx, get("LanesPerDirection"))
		each("Manhole", get("ManholeSpacing"), function(s: number, k: number)
			local x = if place == "Road Middle" then ctx.layout.center
				elseif place == "Right Lanes" or (place ~= "Left Lanes" and k % 2 == 1) then right
				else left
			table.insert(out, { kind = "Manhole", s = s, side = 1, x = x, set = set })
		end)
	end
	if get("StormDrains") == true then
		local set, sides = Street.settings("Storm Drain", rec.settings), get("DrainSides")
		each("Storm Drain", get("DrainSpacing"), function(s: number)
			for _, side in { 1, -1 } do
				if sides ~= (if side > 0 then "Left Side" else "Right Side") then
					table.insert(out, { kind = "Storm Drain", s = s, side = side, set = set })
				end
			end
		end)
	end
	return out
end

-- All that's placed along road rec, for building it (ctx: its context, nil where it has none): each a range along it for
-- buildGenerated's opts.street ({ from, to, kind, side, x, set, of, auto: it comes with the road's settings }), and a list of what's to
-- be said of each of its own (of: { index, kind, built, why }, see open, explain; a cul-de-sac's: put right by Network).
function Street.placed(rec: any, ctx: any): ({ any }, { any })
	local ranges, said = {}, {}
	if rec.ramp or rec.roundabout then
		return ranges, said
	end
	local none = if (rec.settings.Style or DEFAULTS.Style) ~= "Generated" then "style" elseif not ctx then "texture" else nil
	-- (what stands beside it already of its stops, lights and signs: looked for once, for its furniture)
	local held: any = nil
	local function add(kind: string, s: number, side: number, x: number?, set: any, of: any, auto: boolean?, seed: any?, row: boolean?)
		local half = Street.half(kind, set, rec.settings)
		if seed then
			held = held or Furniture.held(rec)
		end
		table.insert(ranges, {
			s - half, s + half, "Gap", kind = kind, side = side, x = x, set = set, of = of, auto = auto, seed = seed, held = seed and held, heldAt = seed and s,
			row = row,
		})
	end
	for i, d in rec.street or {} do
		if type(d) == "table" and STREET.KEYS[d.kind] then
			local of: any = { index = i, kind = d.kind, built = false, why = none or "gone" }
			table.insert(said, of)
			if not none and d.kind ~= "Cul-De-Sac" then
				local s, _, side = Driveways.at(ctx, d)
				if s and side then
					of.why = "junction"
					-- (its place, for how a tree there is turned: see Furniture)
					add(d.kind, s, side, tonumber(d.x), Street.settings(d.kind, d.set), of, nil,
						if Furniture.INFO[d.kind] then { tonumber(d.a[1]) or 0, (tonumber(d.a[3]) or 0) + 7 * side } else nil, d.row == true)
				end
			end
		end
	end
	for _, one in if none then {} else Street.along(rec, ctx) do
		add(one.kind, one.s, one.side, one.x, one.set, { kind = one.kind, built = false }, true)
	end
	return ranges, said
end

-- The road's lanes s along it (env: see open), as they lie there: moved over, and as many more, where it widens to meet another or has turn
-- lanes added; { lo, hi, travel (the way their traffic goes along it: 1, or -1 back) } each.
function Street.lanes(env: any, s: number): { any }
	local layout = env.layout
	local laneW, list = layout.laneW, {}
	local function add(a: number, b: number, travel: number)
		local lo, hi = a + env.moved(a, s), b + env.moved(b, s)
		local n = math.max(1, math.floor((hi - lo) / math.max(laneW, 0.1) + 0.35))
		for k = 1, n do
			table.insert(list, { lo + (hi - lo) * (k - 1) / n, lo + (hi - lo) * k / n, travel })
		end
	end
	for k = 1, if S.TwoWay then math.max(math.floor(S.LanesPerDirection), 1) else layout.lanes do
		if S.TwoWay then
			add(layout.innerR - k * laneW, layout.innerR - (k - 1) * laneW, 1)
			add(-layout.innerL + (k - 1) * laneW, -layout.innerL + k * laneW, -1)
		else
			add(-layout.innerL + (k - 1) * laneW, -layout.innerL + k * laneW, 1)
		end
	end
	-- (and those added past what runs along its edge: turn lanes outside a bike lane)
	for _, side in { 1, -1 } do
		local sp = layout.spans[side]
		local out = math.max(if side > 0 then layout.innerR else layout.innerL, 0)
		local at = out + side * env.moved(side * out, s)
		for _, one in { { sp.bike, "bike" }, { sp.buffer, "bike" }, { sp.shoulder, "curb" }, { sp.parking, "curb" } } do
			if one[1] then
				out = math.max(out, one[1][2])
				at = math.max(at, one[1][2] + side * env.moved(side * one[1][2], s, side, one[2]))
			end
		end
		local more = (env.reach(side, s) - at) - (env.halfW - out)
		local n = math.floor(more / math.max(laneW, 0.1) + 0.35)
		for k = 1, n do
			local a, b = side * (at + more * (k - 1) / n), side * (at + more * k / n)
			table.insert(list, { math.min(a, b), math.max(a, b), if S.TwoWay then side else 1 })
		end
	end
	return list
end

-- The spans across the road that `one` (a speed bump) covers s along it, `half` studs either way (env: see open), out to its right: { from,
-- to } each, clear of the curbs by its Gap, of the lanes it's to keep clear of (their own lines left whole too) and of what stands on
-- the road, wherever all those lie over that stretch; only what's in a lane counts. Speed Cushions': a pad in each lane traffic drives in,
-- moved over in it to where there's room. None: why not (see WHY).
function Street.spans(one: any, env: any, s: number, half: number): ({ any }, string?)
	local set, layout, lw = one.set, env.layout, env.lw
	local steps = { s - half, s, s + half }
	-- (where what's `at` out lies over that stretch, moving with `with` on `side` (see env.moved): the least and the most)
	local function where(at: number, side: number?, with: string?): (number, number)
		local a, b = math.huge, -math.huge
		for _, t in steps do
			local x = at + env.moved(at, t, side, with)
			a, b = math.min(a, x), math.max(b, x)
		end
		return a, b
	end
	local function edge(side: number): number
		local out = math.huge
		for _, t in steps do
			out = math.min(out, env.reach(side, t))
		end
		return out
	end
	local gap = math.max(set.BumpGap, 0)
	local lo, hi = -edge(-1) + gap, edge(1) - gap
	if set.BumpAcross == "Side You Click" and S.TwoWay then
		local wide = Lanes.lineWidth("Center")
		local off = if layout.median > 0 then wide / 2 + 0.1 else 1.5 * wide + 0.1
		if one.side > 0 then
			local _, middle = where(layout.center + layout.median)
			lo = math.max(lo, middle + off)
		else
			local middle = where(layout.center - layout.median)
			hi = math.min(hi, middle - off)
		end
	end
	local list = { { lo, hi } }
	local function without(a: number, b: number)
		local cut = {}
		for _, r in list do
			if b <= r[1] or a >= r[2] then
				table.insert(cut, r)
			else
				table.insert(cut, { r[1], a })
				table.insert(cut, { b, r[2] })
			end
		end
		list = cut
	end
	for _, w in env.walls do
		-- (posts and curbs beside a bike or bus lane make way for it: see open)
		local side = if w.lo + w.hi > 0 then 1 else -1
		local onEdge = math.abs(w.lo + w.hi) / 2 > layout.laneW and (w.hi > env.halfW - 0.3 or w.lo < -env.halfW + 0.3)
		if w.median or onEdge then
			local a = where(w.lo, if w.median then nil else side, "curb")
			local _, b = where(w.hi, if w.median then nil else side, "curb")
			without(a - 0.1, b + 0.1)
		end
	end
	-- (each lane it may lie in, whether it's to keep clear of that or not)
	local lanes: { any } = Street.lanes(env, s)
	for _, side in { 1, -1 } do
		local sp = layout.spans[side]
		-- (what lies past the edge line, by its sides: up to the line on its near side, and on its far one where another lane lies past it)
		for _, lane in {
			{ set.BumpSkipBike, sp.bike, "bike", "bike" }, { set.BumpSkipBike, sp.buffer, "bike", "bike", true },
			{ set.BumpSkipShoulder, sp.shoulder, "edge", "curb" }, { set.BumpSkipParking, sp.parking, "curb", "curb" },
		} do
			local across = lane[2]
			if across and not lane[5] then
				local a, b = side * across[1], side * across[2]
				a, b = a + env.moved(a, s, side, lane[3]), b + env.moved(b, s, side, lane[4])
				table.insert(lanes, { math.min(a, b), math.max(a, b) })
			end
			if lane[1] == true and across then
				local past = 0
				for _, other in { sp.bike, sp.buffer, sp.shoulder, sp.parking } do
					past = if math.abs(other[1] - across[2]) < 2 * lw + 0.1 then lw else past
				end
				-- (on its near side the edge line, or the line of a bike lane's own)
				local wide = Lanes.lineWidth("Edge")
				local near = if across[1] - edgeLineAt(layout, side) < wide / 2 + 0.01 then wide else lw
				local a0, a1 = where(side * (across[1] - near - 0.1), side, lane[3])
				local b0, b1 = where(side * (across[2] + past + 0.1), side, lane[4])
				without(math.min(a0, b0), math.max(a1, b1))
			end
		end
	end
	-- (up to the line on either side of a transit or HOV lane, whichever's that is: one two of them share is the first's, see BuildGenerated)
	local reserved = reservedLanes(layout)
	local function by(at: number): number
		for _, rl in reserved do
			if rl.line and math.abs(at - rl.line) < 1e-3 then
				return reservedReach(rl) + 0.1
			end
		end
		return 1.5 * Lanes.widthAt(layout, at) + 0.1
	end
	for _, rl in reserved do
		if (if rl.kind == "Transit" then set.BumpSkipTransit else set.BumpSkipHOV) == true then
			local a = where(rl.lo)
			local _, b = where(rl.hi)
			without(a - by(rl.lo), b + by(rl.hi))
		end
	end
	if set.BumpStyle == "Speed Cushions" then
		local pads = {}
		for _, lane in lanes do
			for _, r in if lane[3] then list else {} do
				local a, b = math.max(lane[1], r[1]), math.min(lane[2], r[2])
				local w = math.min(math.max(set.BumpCushion, 0.5), lane[2] - lane[1] - 1)
				if w >= 0.5 and b - a >= math.min(w, 2) then
					w = math.min(w, b - a)
					local m = math.clamp((lane[1] + lane[2]) / 2, a + w / 2, b - w / 2)
					table.insert(pads, { m - w / 2, m + w / 2 })
				end
			end
		end
		-- (from the road's left to its right, as the others are)
		table.sort(pads, function(p: any, q: any): boolean
			return p[1] < q[1]
		end)
		return pads, if #pads == 0 then "pads" else nil
	end
	local out = {}
	for _, r in list do
		local much = false
		for _, lane in lanes do
			much = much or math.min(r[2], lane[2]) - math.max(r[1], lane[1]) >= math.min(1, 0.4 * (lane[2] - lane[1]))
		end
		if much and r[2] - r[1] > 0.5 then
			table.insert(out, r)
		end
	end
	return out, if #out == 0 then "clear" else nil
end

-- Fits opts.street (see placed) along a stretch of road total long, and opens it for them: opts with that in it (a copy), and each
-- that's built here: { kind, s, lo, hi (where, along it), half, side, x, set, of, height (a crosswalk's top), walk (half its width) }.
-- env: { segs, closed, halfW, layout, walls, lw, reach(side, s) (how far out its edge is), moved(at, s, side, with) (how far its lines
-- and lanes have moved over there, see BuildGenerated), sidewalk(side) }. One whose middle doesn't lie along this stretch isn't looked at.
function Street.open(opts: any, closed: boolean, total: number, env: any): (any, { any })
	local built = {}
	opts = table.clone(opts)
	local fresh = {}
	local function add(field: string, side: number?, range: any)
		if not fresh[field] then
			fresh[field] = {}
			opts[field] = table.clone(opts[field] or {})
		end
		local into = opts[field]
		if side then
			if not fresh[field][side] then
				fresh[field][side] = true
				into[side] = table.clone(into[side] or {})
			end
			into = into[side]
		end
		-- (nobody turns there, as at an intersection: see buildGenerated's beforeJunctions)
		range.crossing = true
		table.insert(into, range)
	end
	local halfW, layout = env.halfW, env.layout
	local U = Street.surfaceOf(env)

	-- What's along it already: right across it (0), and by either side of it: { from, to, why }.
	local there: any = { [0] = {}, [1] = {}, [-1] = {} }
	for _, r in opts.coreRanges or {} do
		if r[3] == "Gap" then
			local a, b = r[1], r[2]
			if r.edges then
				local p, q = math.huge, -math.huge
				for _, l in { -halfW, 0, halfW } do
					local first, last = r.edges(l)
					p, q = math.min(p, first), math.max(q, last)
				end
				a, b = r.s + math.min(p, r.before or 0), r.s + math.max(q, r.after or 0)
			elseif r.shift then
				local p, q = r.shift(-halfW), r.shift(halfW)
				a, b = a + math.min(p, q, 0), b + math.max(p, q, 0)
			elseif r.skew then
				a, b = a - math.abs(r.skew) * halfW, b + math.abs(r.skew) * halfW
			end
			table.insert(there[0], { a, b, if r.crossing then "crossing" else "junction" })
		end
	end
	for _, field in { "sidewalkGaps", "shoulderGaps", "barrierGaps" } do
		for _, side in { 1, -1 } do
			for _, r in opts[field] and opts[field][side] or {} do
				if r[3] == "Gap" then
					table.insert(there[side], { r[1], r[2], if r.driveway then "driveway" elseif r.crossing then "crossing" else "junction" })
				end
			end
		end
	end
	-- (why one from lo to hi can't be there, by what's right across the road and on its sides `sides`; past(why): what it may lie over)
	local function shut(lo: number, hi: number, sides: { number }, past: (string) -> boolean): string?
		if not closed and (lo < ROOM or hi > total - ROOM) then
			return "end"
		end
		for _, side in sides do
			for _, r in there[side] do
				for lap = if closed then -1 else 0, if closed then 1 else 0 do
					if r[1] + lap * total < hi and r[2] + lap * total > lo and not past(r[3]) then
						return r[3]
					end
				end
			end
		end
		return nil
	end
	-- (whether one from lo to hi, covering `spans` across, lies over another already built here, or what that needs of the road)
	local function over(lo: number, hi: number, spans: { any }): boolean
		for _, o in built do
			for lap = if closed then -1 else 0, if closed then 1 else 0 do
				if o.from + lap * total < hi + ROOM and o.to + lap * total > lo - ROOM then
					for _, a in o.spans do
						for _, b in spans do
							if a[1] < b[2] and a[2] > b[1] then
								return true
							end
						end
					end
				end
			end
		end
		return false
	end
	local function none(): boolean
		return false
	end

	-- (first come, first served: those placed on it in the order they were, then the drains and covers it has all along)
	local order = {}
	-- (and furniture last, clear of all of those; rows of trees after the rest of it: they make room for lamps, whichever were placed first)
	for i, r in opts.street do
		local rank = if r.seed then (if r.row and r.kind == "Tree" then 4 else 3) elseif not r.auto then 0 elseif r.kind == "Storm Drain" then 1 else 2
		table.insert(order, { r = r, rank = rank, i = i })
	end
	-- (why a piece of furniture from lo to hi on `side` can't stand beside the road there, from a to b out from its edge; by: how far that's from where it
	-- was looked for what stands there: see placed; clear: how far a tree is off lamps, and a lamp off trees, no nearer than its crown reaches; nil: as it
	-- comes)
	local function aside(r: any, lo: number, hi: number, side: number, spans: { any }, by: number, clear: number?): string?
		local function within(most: number): (number, number)
			-- (as near a road's end as it likes)
			return if closed then lo - most else math.max(lo - most, ROOM), if closed then hi + most else math.min(hi + most, total - ROOM)
		end
		if not closed and (lo < ROOM or hi > total - ROOM) then
			return "end"
		end
		local a, b = within(CORNER)
		local why = shut(a, b, { 0, side }, function(what: string): boolean
			return what ~= "junction"
		end)
		if not why then
			a, b = within(GATES)
			why = shut(a, b, { 0, side }, function(what: string): boolean
				return what ~= "crossing"
			end)
		end
		if not why then
			a, b = within(ASIDE)
			why = shut(a, b, { side }, none)
		end
		if why then
			return why
		end
		for lap = if closed then -1 else 0, if closed then 1 else 0 do
			local off = lap * total
			for _, h in r.held.along do
				if h[3] == side and h[1] + by + off < hi and h[2] + by + off > lo then
					return h[4]
				end
			end
			for _, o in built do
				-- (a tree and a lamp: which is the tree, and how far its foot reaches along the road)
				local tree: any, foot = nil, 0
				if clear and o.side == side then
					if r.kind == "Tree" and o.kind == "Street Lamp" then
						tree, foot = r, (hi - lo) / 2
					elseif r.kind == "Street Lamp" and o.kind == "Tree" then
						tree, foot = o, o.half
					end
				end
				local wide = if o.kind == "Crosswalk" or (o.kind == "Storm Drain" and o.side == side) then ASIDE
					elseif tree then math.max(clear :: number, Furniture.crown(tree.set) - foot)
					elseif clear and o.side == side and r.kind == "Tree" and o.kind == "Tree" and (o.moved or math.abs(lo - r[1]) > 0.01) then GROVE
					else nil
				if wide and o.from + off < hi + wide and o.to + off > lo - wide then
					return "other"
				end
			end
		end
		return if over(lo, hi, spans) then "other" else nil
	end
	table.sort(order, function(a: any, b: any): boolean
		return if a.rank ~= b.rank then a.rank < b.rank else a.i < b.i
	end)
	for _, entry in order do
		local r = entry.r
		local of, kind, side, set = r.of, r.kind, r.side, r.set
		local mid, half = (r[1] + r[2]) / 2, (r[2] - r[1]) / 2
		if of.built or (not closed and (mid < 0 or mid > total)) then
			continue
		end
		local it: any = { kind = kind, side = side, half = half, set = set, of = of, auto = r.auto }
		-- (how far out it reaches, all the road it needs, and why it can't be at s)
		local clear: number? = nil
		local function at(s: number): string?
			local lo, hi = s - half, s + half
			local right, left = env.reach(1, s), env.reach(-1, s)
			it.from, it.to = lo, hi
			if r.seed then
				local _, deep = Furniture.foot(kind, set)
				local edge = if side > 0 then right else left
				it.out, it.onWalk = Street.outOf(kind, set, side, env)
				local a, b = side * (edge + it.out - deep), side * (edge + it.out + deep)
				it.spans = { { math.min(a, b), math.max(a, b) } }
				local why = aside(r, lo, hi, side, it.spans, mid - r.heldAt, clear)
				if why or #r.held.things == 0 then
					return why
				end
				-- (as it would stand there, about: its height isn't known yet)
				local q, c = U.at(s, side * (edge + it.out)), U.at(s, side * edge)
				local foot = Vector3.new(q.X, q.Y + (if it.onWalk then S.CurbHeight else -0.5), q.Z)
				return Furniture.hindered(kind, set, r.seed, CFrame.lookAt(foot, Vector3.new(c.X, foot.Y, c.Z)), r.held.things, r)
			end
			if kind == "Speed Bump" then
				local spans, no = Street.spans(r, env, s, half)
				if no then
					return no
				end
				it.spans = spans
				return shut(lo, hi, { 0, 1, -1 }, function(why: string): boolean
					return why == "driveway"
				end) or (if over(lo, hi, spans) then "other" elseif U.folds(lo, hi) then "bend" else nil)
			elseif kind == "Crosswalk" then
				it.spans = { { -left, right } }
				-- (and the lines before it, and its ramps in the curbs)
				local stop, ramp = Street.approach(set, S)
				local sides = math.max(set.MidblockWidth, 1) / 2 + (if ramp then ramp.sides else 0)
				local lo0, hi0 = lo - stop, if S.TwoWay then hi + stop else hi
				local lo1, hi1 = math.min(lo, s - sides), math.max(hi, s + sides)
				it.from, it.to = math.min(lo0, lo1), math.max(hi0, hi1)
				return shut(lo0, hi0, { 0 }, none) or shut(lo1, hi1, { 1, -1 }, none)
					or (if over(it.from, it.to, it.spans) then "other" elseif U.folds(lo, hi) then "bend" else nil)
			elseif kind == "Storm Drain" then
				local out = if side > 0 then right else left
				local wide = side * (out - ((Street.drain(set, out, env.sidewalk(side))) or 0.2))
				it.spans = { { math.min(side * out, wide), math.max(side * out, wide) } }
				return shut(lo, hi, if r.auto then { 0, side } else { side }, none)
					or shut(lo, hi, { 0 }, function(why: string): boolean
						return why ~= "crossing"
					end)
					or (if over(lo, hi, it.spans) then "other" else nil)
			end
			-- (a manhole, wherever it was clicked, its own edge clear of the curbs; one that comes with the road, in its lane as that lies there)
			if right + left < 2 * half + 0.2 then
				return "wide"
			end
			local x = (r.x or 0) * side
			x = math.clamp(if r.auto then x + env.moved(x, s) else x, -left + half + 0.1, right - half - 0.1)
			for _, w in env.walls do
				local a, b = w.lo + env.moved(w.lo, s), w.hi + env.moved(w.hi, s)
				if x + half > a - 0.1 and x - half < b + 0.1 then
					if not r.auto then
						return "stands"
					end
					x = if x >= (a + b) / 2 then b + half + 0.3 else a - half - 0.3
				end
			end
			if x - half < -left or x + half > right then
				return "wide"
			end
			it.x, it.spans = x, { { x - half, x + half } }
			return shut(lo, hi, { 0 }, function(why: string): boolean
				return not r.auto and why ~= "crossing"
			end) or (if over(lo, hi, it.spans) then "other" else nil)
		end
		local s, why = mid, nil :: string?
		for _, by in if r.seed then STEPS elseif r.auto then SHIFTS else { 0 } do
			s = mid + by
			-- (a drain on one straight run of the curb)
			if kind == "Storm Drain" then
				s, it.on = U.run(s, side * env.reach(side, s), half)
			end
			clear = if r.row and (kind == "Tree" or kind == "Street Lamp") then CROWN else nil
			why = at(s)
			if not why then
				break
			end
		end
		-- (then as near one another as crowns let them be: no lamp in one)
		for _, by in if why and clear then STEPS else {} do
			clear, s = 0, mid + by
			why = at(s)
			if not why then
				break
			end
		end
		if why then
			of.why = why
			continue
		end
		of.built, of.why = true, nil
		it.s, it.lo, it.hi = s, s - half, s + half
		table.insert(built, it)
		-- (nothing of the road makes way for what stands beside it)
		if r.seed then
			it.seed, it.moved = r.seed, math.abs(s - mid) > 0.01
			continue
		end

		-- What makes way for it. (Its near and far ends, each at its own slant across the road: where they lie l out to the right.)
		local k0, k1 = U.slant(it.lo), U.slant(it.hi)
		-- (the bends it begins short of and ends past: round the outside of one, what runs along the road is measured on from the bend,
		-- so nothing of it past that is on the near side)
		local ahead = U.bends(it.lo - 0.04, it.hi + 2 * halfW)[1]
		local behind = U.bends(it.lo - 2 * halfW, it.hi + 0.04)
		local last = behind[#behind]
		local function ends(l: number): (number, number)
			local a, b = it.lo + k0 * l, it.hi + k1 * l
			a = if ahead and a > ahead then ahead - 0.02 else a
			b = if last and b < last then last + 0.02 else b
			return a - s, b - s
		end
		-- (all of it from l0 to l1 across, `more` further either way)
		local function range(l0: number, l1: number, more: number?): any
			local a0, b0 = ends(l0)
			local a1, b1 = ends(l1)
			local by = 0.05 + (more or 0)
			return { s + math.min(a0, a1) - by, s + math.max(b0, b1) + by, "Gap" }
		end
		-- (whether it runs across what lies l out to the road's right, moving with `with` on `on` (see env.moved))
		local function covers(l: number, on: number?, with: string?): boolean
			local wide = if with == nil or with == "edge" then Lanes.widthAt(layout, l) else env.lw
			l += env.moved(l, s, on, with)
			for _, r in it.spans do
				if l > r[1] - wide / 2 and l < r[2] + wide / 2 then
					return true
				end
			end
			return false
		end
		-- (the lines among the lanes, each where it lies across them: none but those it runs across; stop: how far before it the lanes
		-- coming up to it stop, their lines with them)
		local function core(stop: number)
			local far = half + stop + 0.3
			add("coreRanges", nil, {
				s, s, "Gap", s = s, near = 0.05, skew = 0, sin = 1,
				before = if stop > 0 then -far else nil, after = if stop > 0 and S.TwoWay then far else nil,
				edges = function(l: number): (number, number)
					if not covers(l) then
						return 1, -1
					end
					return ends(l)
				end,
				trim = function(to: number): number
					return to
				end,
			})
		end
		if kind == "Speed Bump" and set.BumpStyle ~= "Speed Cushions" then
			-- (the lines it lies on, and the paint, stalls, posts and curbs of what it runs across)
			core(0)
			for _, by in { 1, -1 } do
				local line, sp = by * edgeLineAt(layout, by), layout.spans[by]
				if covers(line, by, "edge") then
					add("lineRanges", by, range(line, line))
				end
				for _, lane in {
					{ sp.bike, "bike", "bikeRanges", "bikeOuter", "bikeLineGaps" }, { sp.parking, "curb", "parkingGaps", "parkingBumps" },
					{ sp.shoulder, "curb", "shoulderBumps" },
				} do
					local across = lane[1]
					if across and covers(by * (across[1] + across[2]) / 2, by, lane[2]) then
						for k = 3, #lane do
							local r = range(by * across[1], by * across[2])
							r.under = lane[k] == "parkingBumps" or nil
							if lane[2] == "bike" then
								-- (its own lines each where that lies: none it doesn't run across, as one between it and a lane kept clear)
								r.s, r.near, r.skew, r.sin, r.each = s, 0.05, 0, 1, true
								r.edges = function(l: number): (number, number)
									if not covers(l, by, "bike") then
										return 1, -1
									end
									return ends(l)
								end
								r.trim = function(to: number): number
									return to
								end
							end
							add(lane[k], by, r)
						end
					end
				end
			end
		elseif kind == "Crosswalk" then
			local walk = math.max(set.MidblockWidth, 1) / 2
			it.walk, it.height = walk, Street.crossHeight(set, S)
			local stop, ramp = Street.approach(set, S)
			it.before, it.stop = BEFORE, stop
			core(stop)
			for _, by in { 1, -1 } do
				local line, edge = by * edgeLineAt(layout, by), by * env.reach(by, s)
				add("lineRanges", by, range(line, line))
				for _, field in { "shoulderGaps", "bikeRanges", "bikeOuter", "bikeLineGaps" } do
					add(field, by, range(line, edge))
				end
				local stalls = range(line, edge)
				if stop > 0 then
					if by > 0 or not S.TwoWay then
						stalls[1] -= stop
					else
						stalls[2] += stop
					end
				end
				add("parkingGaps", by, stalls)
				-- (where it meets the curb)
				local a, b = s - walk + U.slant(s - walk) * edge, s + walk + U.slant(s + walk) * edge
				it.curb = it.curb or {}
				it.curb[by] = { a, b }
				if env.sidewalk(by) then
					-- (its ramp in the curb, where the sidewalk is higher)
					if ramp then
						it.ramps = it.ramps or {}
						it.ramps[by] = { a = a, b = b, deep = ramp.deep, sides = ramp.sides }
						add("sidewalkGaps", by, { a - ramp.sides, b + ramp.sides, "Gap" })
					end
				else
					add("barrierGaps", by, { a, b, "Gap" })
				end
			end
			local median = layout.median + 0.5
			add("medianGaps", nil, range(layout.center - median, layout.center + median))
		elseif kind == "Storm Drain" then
			-- (the road's edge line, where that would run over its grate)
			local out = env.reach(side, s)
			local wide = Street.drain(set, out, env.sidewalk(side))
			local line = edgeLineAt(layout, side)
			line += side * env.moved(side * line, s, side, "edge")
			if wide and line + Lanes.lineWidth("Edge") / 2 > out - wide - 0.05 then
				add("lineRanges", side, { it.lo - 0.1, it.hi + 0.1, "Gap" })
			end
		end
	end
	return opts, built
end

-- The ranges a lane's own surface on `side` is left out over: those of opts[field], and under the bumps across it, opts[bumps] (see open).
function Street.under(opts: any, field: string, bumps: string, side: number): any
	local list, more = opts[field] and opts[field][side], opts[bumps] and opts[bumps][side]
	if not more then
		return list
	end
	local out = table.clone(list or {})
	table.move(more, 1, #more, #out + 1, out)
	return out
end

-- Whether one of those built (see open) on `side` has a ramp in the curb that begins or ends at s along the road.
function Street.beside(built: { any }, side: number, s: number?, closed: boolean, total: number): boolean
	for _, it in if s then built else {} do
		local ramp = it.ramps and it.ramps[side]
		if ramp then
			for _, e in { ramp.a - ramp.sides, ramp.b + ramp.sides } do
				local d = (s :: number) - e
				if math.abs(if closed and total > 0 then (d + total / 2) % total - total / 2 else d) < 1e-2 then
					return true
				end
			end
		end
	end
	return false
end

-- What to say of what's placed along the roads just built (built: as buildNetwork gives them) that couldn't be; "" where all of it is
-- there. id: the road the build was for.
function Street.explain(built: { any }, id: string): string
	local text = ""
	local kinds = table.clone(Street.KINDS)
	table.move(Street.FURNITURE, 1, #Street.FURNITURE, #kinds + 1, kinds)
	for _, own in { true, false } do
		for _, kind in kinds do
			local count: { [string]: number } = {}
			for _, b in built do
				if (b.rec.id == id) == own then
					for _, of in b.stats and b.stats.placed or {} do
						if of.kind == kind and not of.built then
							count[of.why] = (count[of.why] or 0) + 1
						end
					end
				end
			end
			for _, why in ORDER do
				local n = count[why]
				if n then
					text ..= string.format(" %d %s%s left out: %s.", n, if n == 1 then Street.NOUN[kind] else Street.many(kind),
						if own then "" else " on a road it meets", WHY[why])
				end
			end
		end
	end
	return text
end

-- Why number `index` of what's placed along the road built first in `built` wasn't built (nil: it was).
function Street.outcome(built: { any }, index: number): string?
	for _, of in built[1] and built[1].stats.placed or {} do
		if of.index == index then
			return if of.built then nil else WHY[of.why] or of.why
		end
	end
	return WHY.gone
end

-- What's placed along a road (x), and along one taken into it (y) but where that already has one of the same kind right there, as one
-- list: nil where neither has any.
function Street.both(x: any, y: any): any
	if not (type(x) == "table" and #x > 0) then
		return y
	elseif not (type(y) == "table" and #y > 0) then
		return x
	end
	-- (a cover's own middle, off to its side of the road)
	local function pointOf(d: any): any
		local p = type(d) == "table" and d.a
		if not (type(p) == "table" and tonumber(p[1]) and tonumber(p[2]) and tonumber(p[3])) then
			return nil
		end
		local by = if d.kind == "Manhole" and type(d.out) == "table" then tonumber(d.x) or 0 else 0
		return Vector3.new(p[1] + (if by ~= 0 then d.out[1] * by else 0), p[2], p[3] + (if by ~= 0 then d.out[2] * by else 0))
	end
	-- (each on a side of the road of its own)
	local function opposite(d: any, e: any): boolean
		local own = d.kind == "Storm Drain" or Furniture.INFO[d.kind] ~= nil
			or (d.kind == "Speed Bump" and (d.set or {}).BumpAcross == "Side You Click" and (e.set or {}).BumpAcross == "Side You Click")
		return own and d.out[1] * e.out[1] + d.out[2] * e.out[2] <= 0
	end
	local out = table.clone(x)
	for _, d in y do
		local p, on = pointOf(d), false
		for _, e in if p then x else {} do
			local q = pointOf(e)
			-- (one road may lie a little over the other: see Connect.takeOver)
			on = on or (q ~= nil and d.kind == e.kind and flat(p - q).Magnitude < 2.5 and math.abs(p.Y - q.Y) < 4.5 and not opposite(d, e))
		end
		if not on then
			table.insert(out, d)
		end
	end
	return out
end

-- What's placed along roads among objects (a selection), by road: a list of { rec (the road's record), which ({ [index in
-- rec.street] = true }) }: those any part of which is picked, and all of a road's whose Model is picked itself.
function Street.selected(objects: { any }): { any }
	local list, byModel, recs = {}, {}, nil :: any
	for _, o in objects do
		local m, index = o, nil
		while m and m ~= workspace and not (m:IsA("Model") and m:GetAttribute(RoadData.ID_ATTR)) do
			-- (a driveway round a cul-de-sac isn't that)
			index = if m.Name == Driveways.NAME then false else if index == nil then m:GetAttribute(Street.ATTR) else index
			m = m.Parent
		end
		if m and m ~= workspace and (index or o == m) then
			if not recs then
				recs = {}
				for _, rec in RoadData.storedRoads() do
					recs[rec.model] = rec
				end
			end
			local rec = recs[m]
			local count = if rec and rec.street then #rec.street else 0
			if count > 0 then
				local entry = byModel[m]
				if not entry then
					entry = { rec = rec, which = {} }
					byModel[m] = entry
					table.insert(list, entry)
				end
				for i = 1, count do
					if index == nil or index == i then
						entry.which[i] = true
					end
				end
			end
		end
	end
	return list
end

-- What of a road's own (its rec.street) is built in its Model: { [index] = its Model }.
function Street.live(model: any): any
	local out = {}
	for _, m in model:GetDescendants() do
		local index = if m:IsA("Model") then m:GetAttribute(Street.ATTR) else nil
		if index then
			out[index] = m
		end
	end
	return out
end

-- Which crosswalk painted on road rec (ctx: its context) lies at q, a point clicked on it, nothing of one taking a click itself: its index in
-- rec.street, or nil. live: those built (see above).
function Street.lies(rec: any, ctx: any, q: any, live: any): number?
	if not (rec and ctx) then
		return nil
	end
	local at = Driveways.spot(ctx, q)
	local best: number?, least = nil, math.huge
	for i, d in rec.street or {} do
		local s = if type(d) == "table" and d.kind == "Crosswalk" and live[i] then (Driveways.at(ctx, d)) else nil
		if s then
			local by = math.abs(at.s - s)
			by = if ctx.hp.closed then math.min(by, ctx.hp.total - by) else by
			if by <= Street.takes(d.kind, Street.settings(d.kind, d.set), rec.settings) + 0.5 and by < least then
				best, least = i, by
			end
		end
	end
	return best
end

-- How far from road ctx's end (its middle) the curb starts turning in to a cul-de-sac with settings set there.
function Street.mouth(set: any, ctx: any): number
	local radius, _, corner = Street.circle(set, ctx.W)
	return math.sqrt(math.max((radius + corner) ^ 2 - (ctx.W / 2 + corner) ^ 2, 0))
end

-- What's placed on road ctx that no stop can stand by from s0 to s1 along it: a crosswalk, or a cul-de-sac's circle or the way in to it
-- (as said of it; nil: neither).
function Street.inWay(ctx: any, s0: number, s1: number): string?
	local total, closed = ctx.hp.total, ctx.hp.closed
	for _, d in ctx.rec.street or {} do
		if type(d) ~= "table" then
			continue
		elseif d.kind == "Crosswalk" then
			local s = Driveways.at(ctx, d)
			local half = Street.takes("Crosswalk", Street.settings("Crosswalk", d.set), ctx.rec.settings)
			for lap = if closed then -1 else 0, if closed then 1 else 0 do
				if s and s1 + lap * total > s - half and s0 + lap * total < s + half then
					return "a crosswalk is there"
				end
			end
		elseif d.kind == "Cul-De-Sac" and not closed then
			local e = if d.e == "start" then "start" else "finish"
			local reach = Street.mouth(Street.settings("Cul-De-Sac", d.set), ctx)
			if not (ctx.rec.linked and ctx.rec.linked[e]) and (if e == "start" then s0 < reach else s1 > total - reach) then
				return "a cul-de-sac is there"
			end
		end
	end
	return nil
end

-- The road (of recs, the stored roads; ctxOf: their contexts) that something clicked at q is on, inst being what was clicked: on a level
-- crossing's paving, which is its track's, the road that's in. nil: none; then `noun` can't go there if it's a track that was clicked.
function Street.clicked(recs: any, ctxOf: any, inst: any, q: any, noun: string): string?
	local m = inst
	while m and m ~= workspace and not (m:IsA("Model") and m:GetAttribute(RoadData.ID_ATTR)) do
		m = m.Parent
	end
	local clicked: string? = nil
	for id, rec in recs do
		clicked = if m and rec.model == m then id else clicked
	end
	local id = Driveways.roadAt(recs, ctxOf, clicked, q, nil)
	for _, track in if id then {} else RoadData.storedTracks() do
		if m and track.model == m then
			for _, other in track.crosses or {} do
				local ctx = if recs[other] then ctxOf(other) else nil
				local at = if ctx then Driveways.spot(ctx, q) else nil
				if at and at.dist <= ctx.W / 2 and math.abs(q.Y - at.foot.Y) < 4 then
					return other
				end
			end
			error(string.format("That's a railway track: %s.", noun), 0)
		end
	end
	return id
end

-- Where along road id something clicked at q is, to place one of `kind` there (recs, ctxOf: the stored roads, their contexts): { id,
-- ctx, s, side, x (how far out from its middle toward that side) }; an error saying why nothing can be.
function Street.onRoad(recs: any, ctxOf: any, id: string?, q: any, kind: string): any
	local noun = Street.NOUN[kind]
	local rec = id and recs[id]
	if not rec then
		error("Click a road built with this plugin.", 0)
	elseif rec.ramp then
		error(string.format("That's a highway ramp: a %s goes on a road.", noun), 0)
	elseif rec.roundabout then
		error(string.format("That's a roundabout: a %s goes on a road beside it.", noun), 0)
	elseif (rec.settings.Style or DEFAULTS.Style) ~= "Generated" then
		error("That's a Model Template road: " .. WHY.style .. ".", 0)
	end
	local ctx = ctxOf(id)
	if not ctx then
		error("That road can't have one: " .. WHY.texture .. ".", 0)
	end
	local at = Driveways.spot(ctx, q)
	-- (a bump over one side of the road: the side of its lanes' middle it was clicked on)
	local side = if at.lateral >= (if kind == "Speed Bump" then ctx.layout.center else 0) then 1 else -1
	return { id = id, ctx = ctx, s = at.s, side = side, x = math.abs(at.lateral) }
end

return Street
