--[[
	Crossings: Level crossings, where a railway track (see Rails) crosses a Generated road on its level: finding them
	(Crossings.new), the road easing up to the rails there (humps, see Banking), what of it opens for them (openings), and
	what's built: the paving between and beside the rails (onTrack), and the sidewalks carried over (onRoad). Their signs,
	lights, gates and markings: see CrossingGear.

	The road keeps its place in plan. Over the paving, and as far to either side as its whole width needs at the angle they
	cross, it lies in the plane of the rails' tops (DROP under it, the rails and the paving standing just proud of it); out
	from there it eases back to its own height. Where it can't - an intersection, a ramp, a road's end too near - there's no
	crossing (Crossings.new's missed says why). Heights and places are in the network's own frame (mirrored where traffic
	keeps left: see Mirror).
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local Lanes = require(script.Parent.Lanes)
local OwnModels = require(script.Parent.OwnModels)
local Rails = require(script.Parent.Rails)
local RoadContext = require(script.Parent.RoadContext)
local RoadData = require(script.Parent.RoadData)
local CustomMaterials = require(script.Parent.CustomMaterials)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local RAIL = Config.RAIL
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local edgeLineAt = Lanes.edgeLineAt
local flatUnit = RoadContext.flatUnit
local roadPoint = RoadContext.roadPoint
local withSettings = RoadData.withSettings
local alongNear = Rails.along

local Crossings: any = {}

-- How far the paving reaches out past the outermost rails; how far under the rails' tops the road lies there (its pieces
-- overlapping round a bend stand a level step or two over that), and the paving, and the dark of a flangeway (beside each
-- rail's inner side, FLANGE wide); the paving's joints; the shallowest a
-- track may cross a road (the sine of the angle); how gently a road rises by itself (studs along for each stud up, over
-- one and a half times as steeply at its middle), at the least with a length set, and where it's cramped.
local FIELD, DROP, PAVED, GROOVE, FLANGE = 2, 0.08, 0.02, 0.035, 0.3
local PANEL, JOINT = 8, 0.06
local LEAST_SIN = math.sin(math.rad(20))
local GENTLE, SHORTEST, CRAMPED = 18, 6, 5
-- how far before the paving, along the road, signs, lights and gates stand, and how much further before those a stop line
-- begins; how near another crossing's paving may lie before it for traffic to wait there for both; how far out past the road's
-- edge (or its sidewalk's) they stand; how much room a gate has along the road either side of it, of anything standing its arm comes
-- down over (past what a model of your own takes)
local GEAR, STOP, TOGETHER, ROOM = 8, 2.5, 40, 1.2
Crossings.POST = 2.5

-- The settings of track's crossing with `road` at p: the track's own, or those this one has of its own, and which of
-- track.crossings that is (see the panel's Apply To Selected Crossing: kept with the track, each with the road's id and where it
-- lay). That road's nearest within 40 studs; however far where it has one there and they meet nowhere else (only: either may
-- have been moved); or one as near of a road that's elsewhere now (elsewhere(id)): a copied track's still name the roads the
-- ones it was copied from cross.
local function settingsAt(track: any, road: string, p: any, only: boolean, elsewhere: (string) -> boolean): (any, any)
	local best: any, near = nil, math.huge
	local mine = 0
	for _, own in track.crossings or {} do
		mine += if type(own) == "table" and own.road == road then 1 else 0
	end
	for _, own in track.crossings or {} do
		if type(own) == "table" and type(own.at) == "table" and type(own.settings) == "table" then
			local d = Vector3.new((tonumber(own.at[1]) or 0) - p.X, 0, (tonumber(own.at[3]) or 0) - p.Z).Magnitude
			local fits = if own.road == road then d < 40 or (only and mine == 1) else mine == 0 and d < 40 and elsewhere(own.road)
			if fits and d < near then
				best, near = own, d
			end
		end
	end
	if not best then
		return track.settings, nil
	end
	local set = table.clone(track.settings)
	for _, k in RAIL.CROSSING_KEYS do
		if best.settings[k] ~= nil then
			set[k] = best.settings[k]
		end
	end
	return set, best
end

-- What of track.crossings (see settingsAt) to keep with track now that its crossings are `list` (see Crossings.new's forTrack):
-- each with the road and the place it goes with now; those with no crossing for now as they were.
function Crossings.kept(track: any, list: { any }): any
	local at = {}
	for _, c in list do
		if c.own then
			at[c.own] = c
		end
	end
	local out = {}
	for _, own in track.crossings or {} do
		local c = at[own]
		if c then
			own = table.clone(own)
			own.road, own.at = c.road, { c.p.X, c.p.Y, c.p.Z }
		end
		table.insert(out, own)
	end
	return if #out > 0 then out else nil
end

-- Record rec's points as a path, straight from one to the next: to tell what crosses a road that can have no crossing.
local function plainPath(rec: any): any
	local up = Vector3.new(0, tonumber(rec.settings.HeightOffset) or DEFAULTS.HeightOffset, 0)
	local segs, cum = {}, { 0 }
	for i = 2, #rec.points do
		local a, b = rec.points[i - 1] + up, rec.points[i] + up
		table.insert(segs, { a = a, b = b, len = (b - a).Magnitude })
		table.insert(cum, cum[#cum] + (b - a).Magnitude)
	end
	return { pd = { segs = segs }, hp = { cum = cum }, reach = tonumber(rec.settings.JoinDistance) or DEFAULTS.JoinDistance }
end

-- How far road ctx (its sidewalks too) reaches out on `side`.
local function reachOf(ctx: any, side: number): number
	return ctx.W / 2 + (if ctx.sidewalk[side] then ctx.sidewalkW else 0)
end
Crossings.reach = reachOf

-- How long a ramp takes a sidewalk of road ctx down to a crossing (0: it has none).
local function rampLength(ctx: any): number
	if not (ctx.sidewalk[1] or ctx.sidewalk[-1]) then
		return 0
	end
	local curb = tonumber(ctx.rec.settings.CurbHeight) or DEFAULTS.CurbHeight
	return math.clamp(curb * 6, 1.5, 5)
end

-- Where the edges of crossing c's paving meet road R (T: the track; both as they lie unbanked): edges(l) -> how far along the
-- road from where the two cross each does, l studs out to its right, the nearer to its start first.
-- And whether they do so squarely enough all across to be crossed (steep(l): the sine of the angle the track's at there).
local function edgesOf(R: any, T: any, c: any): ((number) -> (number, number), (number) -> number)
	local across = c.dR:Dot(c.rT)
	local known: { [number]: { number } } = {}
	return function(l: number): (number, number)
		local key = math.round(l * 100)
		if not known[key] then
			local out = {}
			for i, e in { -1, 1 } do
				-- (straight on first, then nearer with every step where either curves)
				local ds = c.skew * l + e * c.deep / c.sin
				for _ = 1, 8 do
					local p, sg = roadPoint(R, c.sR + ds)
					local _, x = alongNear(T.hp, p + sg.r * l, c.sT + l / c.dT:Dot(c.rR))
					local by = ((if across > 0 then e else -e) * c.deep - x) / across
					ds += math.clamp(by, -20, 20)
					if math.abs(by) < 1e-3 then
						break
					end
				end
				out[i] = ds
			end
			known[key] = { math.min(out[1], out[2]), math.max(out[1], out[2]) }
		end
		return known[key][1], known[key][2]
	end, function(l: number): number
		local a, b = known[math.round(l * 100)][1], known[math.round(l * 100)][2]
		local p, sg = roadPoint(R, c.sR + (a + b) / 2)
		local _, tr = T.hp.point((alongNear(T.hp, p + sg.r * l, c.sT + l / c.dT:Dot(c.rR))))
		return math.abs(flatUnit(tr.d):Dot(sg.r))
	end
end

-- The same all across from l0 to l1: where the first of it begins and the last ends.
local function span(c: any, l0: number, l1: number): (number, number)
	local lo, hi = math.huge, -math.huge
	for _, l in { l0, (l0 + l1) / 2, l1 } do
		local a, b = c.edges(l)
		lo, hi = math.min(lo, a), math.max(hi, b)
	end
	return lo, hi
end
Crossings.span = span

-- The height of road pd's middle s studs along it in plan (plan, hp: see Banking.planOf; round a loop on any lap).
local function heightsOf(pd: any, plan: (number) -> number, hp: any): (number) -> number
	local starts = table.create(#pd.segs)
	for i in pd.segs do
		starts[i] = plan(hp.cum[i])
	end
	local total = plan(hp.total)
	return function(s: number): number
		if pd.closed and total > 0 then
			s %= total
		end
		local i = 1
		while i < #starts and starts[i + 1] <= s do
			i += 1
		end
		local sg, to = pd.segs[i], starts[i + 1] or total
		return sg.a.Y + (sg.b.Y - sg.a.Y) * math.clamp((s - starts[i]) / math.max(to - starts[i], 1e-6), 0, 1)
	end
end

-- Whether records a and b (roads, tracks) come anywhere near one another in plan.
function Crossings.near(a: any, b: any): boolean
	local function box(points: { any }): (number, number, number, number)
		local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
		for _, p in points do
			x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
		end
		return x0 - 30, z0 - 30, x1 + 30, z1 + 30
	end
	local ax0, az0, ax1, az1 = box(a.points)
	local bx0, bz0, bx1, bz1 = box(b.points)
	return ax1 >= bx0 and bx1 >= ax0 and az1 >= bz0 and bz1 >= az0
end
local near = Crossings.near

-- The crossings among roads recs and tracks (both by id). zonesOf, flatOf: BankLevels.new's (where a road must keep its own
-- height, and a road's context as it lies unbanked); levelOf (optional): where a banked track lies level besides (its context
-- as it lies unbanked: see RailWorks.level); switches (optional): how the tracks join one another (Switches.new's). Everything
-- is worked out as it's asked for.
function Crossings.new(recs: any, tracks: any, zonesOf: (string) -> { any }?, flatOf: (string) -> any, levelOf: ((any) -> { any })?, switches: any?): any
	local X: any = { missed = {} }
	-- (in the same order every time)
	local trackIds: { string } = {}
	for id, track in tracks do
		if #track.points >= 2 then
			table.insert(trackIds, id)
		end
	end
	table.sort(trackIds)
	local flats: { [string]: any } = {}
	local function flatTrack(id: string): any
		if flats[id] == nil then
			flats[id] = (if switches then switches.flat(id) else Rails.trackContext(tracks[id])) or false
		end
		return flats[id] or nil
	end

	-- Where road R and track T (their contexts, unbanked) cross at the same height: the road's surface no further than their
	-- Join Distance over the track's rails or under the ground its bed stands on.
	local function meets(R: any, T: any): { any }
		local out = {}
		local reach = math.max(tonumber(R.reach) or 4, tonumber(T.reach) or 4)
		for i, sa in R.pd.segs do
			for j, sb in T.pd.segs do
				local p, r = sa.a, sa.b - sa.a
				local q, w = sb.a, sb.b - sb.a
				local den = r.X * w.Z - r.Z * w.X
				if math.abs(den) > 1e-9 then
					local t = ((q.X - p.X) * w.Z - (q.Z - p.Z) * w.X) / den
					local u = ((q.X - p.X) * r.Z - (q.Z - p.Z) * r.X) / den
					if t >= 0 and t <= 1 and u >= 0 and u <= 1 then
						local low = q.Y + w.Y * u
						local road, top = p.Y + r.Y * t, low + T.L.top
						if road >= low - reach and road <= top + reach then
							local sR, sT = R.hp.cum[i] + sa.len * t, T.hp.cum[j] + sb.len * u
							local seen = false
							for _, c in out do
								seen = seen or (math.abs(c.sR - sR) < 1 and math.abs(c.sT - sT) < 1)
							end
							if not seen then
								local flat = math.sqrt(w.X * w.X + w.Z * w.Z)
								table.insert(out, {
									p = Vector3.new(p.X + r.X * t, top - DROP, p.Z + r.Z * t), sR = sR, sT = sT, dR = flatUnit(r),
									dT = flatUnit(w), grade = w.Y / math.max(flat, 1e-6),
								})
							end
						end
					end
				end
			end
		end
		return out
	end

	-- The crossings of road id with every track (each made ready: see above), and why any it meets has none.
	local byRoad: { [string]: { any } } = {}
	function X.forRoad(id: string): { any }
		if byRoad[id] then
			return byRoad[id]
		end
		local list: { any } = {}
		byRoad[id] = list
		local rec = recs[id]
		-- (a ramp's entry into the road or roundabout it ends at goes with the ramp: see Network's ringLeg)
		if not rec or rec.entry or #rec.points < 2 then
			return list
		end
		-- (a road with no surface of its own to raise - a ramp, one of a Model Template, one with texture markings - and a
		-- roundabout have none: why, where a track does cross them)
		local why = if rec.ramp then "ramp"
			elseif rec.roundabout then (if rec.culdesac then "circle" else "roundabout")
			elseif (rec.settings.Style or DEFAULTS.Style) ~= "Generated" then "template"
			elseif (rec.settings.MarkingStyle or DEFAULTS.MarkingStyle) ~= "Parts" then "texture"
			else nil
		local R: any = nil
		local plan, planTotal: number, heightAt = nil, 0, nil
		for _, trackId in trackIds do
			local track = tracks[trackId]
			if not near(rec, track) then
				continue
			end
			R = R or (if why then plainPath(rec) else flatOf(id))
			if not R then
				return list
			end
			local T = flatTrack(trackId)
			local places: { any } = if T then meets(R, T) else {}
			local function elsewhere(other: string): boolean
				local o = recs[other]
				if not o or o.entry or #o.points < 2 or not near(o, track) then
					return true
				end
				local O = flatOf(other)
				return not O or #meets(O, T) == 0
			end
			for _, c in places do
				c.road, c.track = id, trackId
				c.set, c.own = settingsAt(track, id, c.p, #places == 1, elsewhere)
				local function miss(reason: string)
					table.insert(X.missed, { road = id, track = trackId, why = reason })
				end
				if c.set.LevelCrossings == false then
					continue
				elseif why then
					miss(why)
					continue
				end
				c.rR, c.rT = c.dR:Cross(Vector3.yAxis), c.dT:Cross(Vector3.yAxis)
				c.sin = math.abs(c.dT:Dot(c.rR))
				if c.sin < LEAST_SIN then
					miss("angle")
					continue
				end
				-- (how much further along the road the track lies for each stud out to its right; how far the paving reaches out
				-- from the track, and so along the road; and the flat stretch all of its width needs)
				c.skew = c.dT:Dot(c.dR) / c.dT:Dot(c.rR)
				c.deep = T.L.outer + FIELD
				-- (each rail's middle, out from the track's; how far either side of that nothing's painted; how many tracks)
				c.rails, c.railRoom, c.tracks = {}, T.L.rw / 2 + FLANGE, #T.L.centers
				for _, x in T.L.centers do
					for _, e in { -1, 1 } do
						table.insert(c.rails, x + e * (T.L.gauge + T.L.rw) / 2)
					end
				end
				c.along = c.deep / c.sin
				-- (how far out its paving, or a Street track's own, reaches; how far past it plan point q lies, before it along the
				-- road, way = -1, or on beyond it, 1; and whether the track runs straight on across the road)
				local paved = if T.L.bed == "Street" then T.L.half else c.deep
				local turned = if c.dR:Dot(c.rT) > 0 then 1 else -1
				c.past = function(q: any, way: number): number
					local _, x = alongNear(T.hp, q, c.sT + Vector3.new(q.X - c.p.X, 0, q.Z - c.p.Z):Dot(c.dT))
					return way * turned * x - paved
				end
				local broad = math.max(reachOf(R, 1), reachOf(R, -1)) / c.sin + paved
				local _, one = T.hp.point(math.clamp(c.sT - broad, 0, T.hp.total))
				local _, two = T.hp.point(math.clamp(c.sT + broad, 0, T.hp.total))
				c.straight = flatUnit(one.d):Dot(flatUnit(two.d)) > 0.99999
				c.ramp = rampLength(R)
				local wide = math.max(reachOf(R, 1), reachOf(R, -1))
				-- (its sidewalks level for a little before it, their ramps before that: more with tactile paving to lie there, or
				-- where trains reach out further than its paving)
				c.flat = math.max(if c.set.CrossingTactile == true then 2.4 else 0.5, 0.55 * T.L.gauge - T.L.rw - FIELD + 0.09)
				local steep
				c.edges, steep = edgesOf(R, T, c)
				local first, last = span(c, -wide, wide)
				if math.min(steep(-wide), steep(wide)) < LEAST_SIN - 0.02 then
					miss("angle")
					continue
				end
				c.half = math.max(-first, last) + (if c.ramp > 0 then c.flat + c.ramp else 0) + 1
				if not plan then
					plan, planTotal = Banking.planOf(R.pd, R.hp)
					heightAt = heightsOf(R.pd, plan, R.hp)
				end
				c.s = plan(c.sR)
				-- (the plane it lies in, along the road and across it)
				c.y, c.climb, c.lean = c.p.Y, c.grade * c.dT:Dot(c.dR), c.grade * c.dT:Dot(c.rR)
				local lo, hi, fixedLo, fixedHi = 0, planTotal, false, false
				if R.hp.closed then
					lo, hi = c.s - planTotal / 2, c.s + planTotal / 2
				elseif c.s - c.half < 1 or c.s + c.half > planTotal - 1 then
					miss("end")
					continue
				end
				local clash = false
				for _, z in zonesOf(id) or {} do
					for _, lap in if R.hp.closed then { -planTotal, 0, planTotal } else { 0 } do
						local a, b = z[1] + lap, z[2] + lap
						if b <= c.s - c.half then
							if b > lo then
								lo, fixedLo = b, true
							end
						elseif a >= c.s + c.half then
							if a < hi then
								hi, fixedHi = a, true
							end
						else
							clash = true
						end
					end
				end
				if clash then
					miss("junction")
					continue
				end
				-- (how far it has to rise by either end of its flat stretch, and how long it takes)
				local set = c.set
				local own = tonumber(set.CrossingApproach) or 0
				local function ease(way: number, room: number, fixed: boolean): number
					local rise = math.abs(c.y + c.climb * way * c.half - heightAt(c.s + way * c.half))
					local want = if own > 0 then math.max(own, SHORTEST * rise) else math.clamp(GENTLE * rise, 8, 240)
					if fixed then
						if room < CRAMPED * rise then
							c.steep = true
						end
						return math.max(math.min(want, room), 0.5)
					end
					return math.min(want, math.max(room, 8 * rise, 1))
				end
				c.lo, c.hi = lo, hi
				c.before = ease(-1, c.s - c.half - lo, fixedLo)
				c.after = ease(1, hi - c.s - c.half, fixedHi)
				-- (another track's crossing overlapping it: together where they lie alike, else only the first)
				for _, o in list do
					local apart = math.abs(o.s - c.s)
					if R.hp.closed then
						apart = math.min(apart, planTotal - apart)
					end
					if apart < o.half + c.half then
						local there = o.y + o.climb * (c.s - o.s)
						if math.abs(there - c.y) > 0.3 then
							clash = true
						end
					end
				end
				if clash then
					miss("crowded")
					continue
				end
				c.others = list
				table.insert(list, c)
			end
		end
		return list
	end

	-- The crossings on track id, on every road.
	local byTrack: { [string]: { any } } = {}
	function X.forTrack(id: string): { any }
		if byTrack[id] then
			return byTrack[id]
		end
		local list: { any } = {}
		byTrack[id] = list
		local track = tracks[id]
		-- (in order along the track)
		for roadId, rec in recs do
			if track and #rec.points >= 2 and near(rec, track) then
				for _, c in X.forRoad(roadId) do
					if c.track == id then
						table.insert(list, c)
					end
				end
			end
		end
		table.sort(list, function(a: any, b: any): boolean
			return a.sT < b.sT
		end)
		return list
	end

	-- Road id's humps for its context (see Banking.bankPath), nil where it has none; and, added to `level` (where a banked
	-- road stays level, if it's banked), its flat stretches.
	function X.humps(id: string, level: { any }?): { any }?
		local list = X.forRoad(id)
		if #list == 0 then
			return nil
		end
		local out = {}
		for _, c in list do
			table.insert(out, {
				s = c.s, half = c.half, y = c.y, grade = c.climb, k = c.lean, before = c.before, after = c.after,
			})
			if level then
				table.insert(level, { c.s - c.half, c.s + c.half })
			end
		end
		return out
	end

	-- Track id's context as it's built: where it's banked, level over its crossings.
	local built: { [string]: any } = {}
	function X.trackOf(id: string): any
		if built[id] == nil then
			local flat = flatTrack(id)
			local track = tracks[id]
			if flat and track.settings.TrackBanked == true then
				local plan = Banking.planOf(flat.pd, flat.hp)
				local level = {}
				for _, c in X.forTrack(id) do
					local R = flatOf(c.road)
					local wide = math.max(reachOf(R, 1), reachOf(R, -1))
					local far = wide / c.sin + math.abs(c.dT:Dot(c.dR)) / c.sin * c.deep + 6
					local at = plan(c.sT)
					table.insert(level, { at - far, at + far })
				end
				for _, list in { if levelOf then levelOf(flat) else {}, if switches then switches.level(id) else {} } do
					for _, r in list do
						table.insert(level, { plan(r[1]), plan(r[2]) })
					end
				end
				flat = Rails.trackContext(track, level, flat.humps)
			end
			built[id] = flat or false
		end
		return built[id] or nil
	end
	return X
end

-- Marks `model` (a Model named LevelCrossing: a track's paving there, or what stands by a road) as crossing c's: which road and
-- track, and its pivot where they cross, looking along the track.
function Crossings.tag(model: any, c: any)
	model:SetAttribute("CrossingRoad", c.road)
	model:SetAttribute("CrossingTrack", c.track)
	model.WorldPivot = CFrame.lookAt(c.p, c.p + c.dT)
end

-- Where along road ctx (as built) crossing c lies.
function Crossings.at(ctx: any, c: any): number
	return (alongNear(ctx.hp, c.p, c.sR))
end

-- How far back from where crossing c's track crosses the middle of road ctx something square across it from l0 to l1 stands, on
-- the side traffic going the way dir comes from (or, exit, leaves by): GEAR before its paving there, nearer where an
-- intersection leaves less room.
function Crossings.gearAt(ctx: any, c: any, dir: number, l0: number, l1: number): number
	local first, last = span(c, l0, l1)
	local back = if dir > 0 then -first else last
	local room = (if dir > 0 then c.s - c.lo else c.hi - c.s) - 0.5
	return math.clamp(room - 1, back + 2, back + GEAR)
end

-- The ways traffic comes up to crossing c on road ctx: { dir (1: on along the road, -1: back), l0, l1 (its lanes, across),
-- side (the side of the road it keeps to, where its signs and gates stand), s (where the track crosses), gear (where those
-- stand along the road), from, to (its stop line, nearer the track first) }, all square across the road, clear of the
-- track's slant beside those lanes: from and to nil where there's no room left for a stop line. None on a way that comes over
-- another crossing right before it: that one's stop line, signs and gates are for both (where it has all this one does).
function Crossings.ways(ctx: any, c: any): { any }
	local function alike(o: any): boolean
		for _, k in { "CrossingSigns", "CrossingLights", "CrossingGates", "CrossingStopLines", "CrossingMarkings" } do
			if c.set[k] == true and o.set[k] ~= true then
				return false
			end
		end
		return true
	end
	local layout, s = ctx.layout, Crossings.at(ctx, c)
	local out = {}
	local wide = tonumber(ctx.rec.settings.StopLineWidth) or DEFAULTS.StopLineWidth
	for _, dir in if ctx.twoWay then { 1, -1 } else { 1 } do
		local l0, l1 = -layout.innerL, layout.innerR
		-- (layout's median: half as wide as it is)
		if ctx.twoWay then
			l0 = if dir > 0 then layout.center + layout.median else l0
			l1 = if dir < 0 then layout.center - layout.median else l1
		end
		local post = dir * (reachOf(ctx, dir) + Crossings.POST)
		local behind = false
		for _, o in c.others or {} do
			if o ~= c and alike(o) then
				local by = Crossings.at(ctx, o) - s
				if ctx.hp.closed then
					by = (by + ctx.hp.total / 2) % ctx.hp.total - ctx.hp.total / 2
				end
				local first, last = span(c, math.min(l0, post), math.max(l1, post))
				local a, b = span(o, math.min(l0, post), math.max(l1, post))
				behind = behind or (by * dir < 0 and (if dir > 0 then first - by - b else by + a - last) < TOGETHER)
			end
		end
		if behind then
			continue
		end
		local gear = Crossings.gearAt(ctx, c, dir, math.min(l0, post), math.max(l1, post))
		-- (the room there is, to where the road must keep its own height)
		local room = (if dir > 0 then c.s - c.lo else c.hi - c.s) - 0.5
		local from = gear + STOP
		local w: any = { dir = dir, l0 = l0, l1 = l1, side = dir, s = s, gear = s - dir * gear }
		if from + wide <= room then
			w.from, w.to = s - dir * from, s - dir * (from + wide)
		end
		table.insert(out, w)
	end
	return out
end

-- The gates of crossing c on road ctx for its traffic coming up the way w says (see Crossings.ways): { side (of the road each stands on),
-- s (where along it), post (how far out from the road's middle), to (as far out as its arm reaches in to), room (how much it has along
-- the road, either side) }. Each arm in to where its half of the road ends: the center line, or the median; on a one-way road all the
-- way across (short of a barrier along its far edge), or from both sides where that's far.
function Crossings.gates(ctx: any, c: any, w: any): { any }
	local out = {}
	if c.set.CrossingGates ~= true then
		return out
	end
	local own = OwnModels.of("Gate", c.set)
	local deep = if own then math.max(-own.lo.Z, own.hi.Z, 1) else 1
	-- (each where the track's slant leaves its own arm clear of it)
	local function stand(side: number, to: number)
		local post = side * (reachOf(ctx, side) + Crossings.POST)
		table.insert(out, {
			side = side, post = post, to = to, room = deep + ROOM,
			s = if side == w.side then w.gear else w.s - w.dir * Crossings.gearAt(ctx, c, w.dir, math.min(post, to), math.max(post, to)),
		})
	end
	local layout = ctx.layout
	local middle, full = layout.center, c.set.CrossingGateType == "Full Gates"
	if ctx.twoWay then
		stand(w.side, middle + w.side * (layout.median + 0.4))
		if full then
			stand(-w.side, middle - w.side * (layout.median + 0.4))
		end
	elseif full or ctx.W > 30 then
		stand(1, middle + 0.4)
		stand(-1, middle - 0.4)
	else
		local wall = if ctx.barrier[-1] and not ctx.sidewalk[-1] and ctx.bt then ctx.bt.width + 0.35 else 0.5
		stand(1, wall - ctx.W / 2)
	end
	return out
end

-- Where along road ctx, by side of it, the signs, lights and gates of its crossings `list` stand, on to the track: { [1], [-1] }, each
-- a list of { from, to } (no driveway goes there: see Driveways.open). The sign on the way up to one stands clear of those itself.
function Crossings.standing(ctx: any, list: { any }): any
	local out: any = { [1] = {}, [-1] = {} }
	for _, c in list do
		local set = c.set
		for _, w in Crossings.ways(ctx, c) do
			local function stands(side: number, s: number)
				table.insert(out[side], { math.min(s, w.s) - 1.5, math.max(s, w.s) + 1.5 })
			end
			if set.CrossingSigns == true or set.CrossingLights == true then
				stands(w.side, w.gear)
			end
			for _, g in Crossings.gates(ctx, c, w) do
				stands(g.side, g.s)
			end
		end
	end
	return out
end

-- What of road ctx opens for its crossings: added to `opts` (see buildGenerated's), by distance along it. Its lines stop
-- either side of the paving, at the track's slant, those between lanes coming up to it at their stop line (Crossing Stop
-- Lines), and the paint of its lanes runs right up to it (see LaneEnds); its barriers, median and what stands on it stop a
-- little before; its sidewalks where their ramps begin (see onRoad). gates: where its gates' arms come down, { from, to, "Gap", lo, hi
-- (across it), a, b (in plan, from its post to its tip), room }: nothing stands there (see LaneEnds.forGates).
function Crossings.openings(ctx: any, list: { any }, opts: any)
	local function add(field: string, side: number?, range: any)
		opts[field] = opts[field] or {}
		local into = opts[field]
		if side then
			into[side] = into[side] or {}
			into = into[side]
		end
		range.crossing = true
		table.insert(into, range)
	end
	local layout = ctx.layout
	for _, c in list do
		local s = Crossings.at(ctx, c)
		local near = 0.12
		-- (all across from l0 to l1, `far` either side of its paving)
		local function range(l0: number, l1: number, far: number): any
			local a, b = span(c, l0, l1)
			return { s + a - far, s + b + far, "Gap" }
		end
		-- (one whose own strip or line, wherever it lies across the road, is to stop at the paving's edge there: see LaneEnds, and
		-- buildGenerated's atCrossing)
		local function edged(r: any): any
			r.s, r.edges, r.near, r.skew, r.sin, r.past, r.straight = s, c.edges, near, c.skew, c.sin, c.past, c.straight
			-- (where a line running the way `way` ends that would at `to`: no speck of it left past a bend of the road)
			function r.trim(to: number, way: number): number
				for _, v in ctx.hp.cum do
					for _, lap in if ctx.hp.closed then { -ctx.hp.total, 0, ctx.hp.total } else { 0 } do
						local by = (to - v - lap) * way
						if by > 0 and by < 0.4 then
							return v + lap
						end
					end
				end
				return to
			end
			return r
		end
		-- (on back to the stop line of the lanes coming up to it on `side`)
		local stops = {}
		for _, w in Crossings.ways(ctx, c) do
			if w.to and c.set.CrossingStopLines == true then
				stops[w.dir] = w.to - w.dir * 0.3
			end
			for _, g in Crossings.gates(ctx, c, w) do
				local p, sg = ctx.hp.point(g.s)
				local right = flatUnit(sg.d):Cross(Vector3.yAxis)
				add("gates", nil, {
					g.s - g.room, g.s + g.room, "Gap", lo = math.min(g.post, g.to), hi = math.max(g.post, g.to), room = g.room,
					a = p + right * g.post, b = p + right * g.to,
				})
			end
		end
		local function toStop(r: any, side: number): any
			local dir = if ctx.twoWay then side else 1
			if stops[dir] then
				if dir > 0 then
					r[1] = math.min(r[1], stops[dir])
				else
					r[2] = math.max(r[2], stops[dir])
				end
			end
			return r
		end
		-- (each line's own, wherever it lies across the road: see buildGenerated)
		local core: any = edged({ s, s, "Gap" })
		core.before, core.after = stops[1] and stops[1] - s, stops[-1] and stops[-1] - s
		add("coreRanges", nil, core)
		local median = layout.median + 0.5
		add("medianGaps", nil, range(layout.center - median, layout.center + median, 1.5))
		for _, side in { 1, -1 } do
			local edge, out = side * edgeLineAt(layout, side), side * ctx.W / 2
			local line = range(edge, edge, near)
			line[1] = core.trim(line[1] - math.abs(c.skew) * ctx.lineW.Edge / 2, 1)
			line[2] = core.trim(line[2] + math.abs(c.skew) * ctx.lineW.Edge / 2, -1)
			add("lineRanges", side, line)
			for _, field in { "bikeRanges", "bikeOuter", "bikeLineGaps", "shoulderGaps" } do
				add(field, side, edged(range(edge, out, near)))
			end
			add("parkingGaps", side, toStop(range(edge, out, 8), side))
			local far = side * reachOf(ctx, side)
			add("barrierGaps", side, range(out, far, 2))
			if ctx.sidewalk[side] then
				add("sidewalkGaps", side, range(out, far, c.ramp + c.flat))
			end
		end
	end
end

-- Whether plan point q lies on one of crossings `list`' paving or the road between (its roads: ctxOf(id)): where a track's
-- sleepers are left out.
function Crossings.covers(list: { any }, ctxOf: any): (any) -> boolean
	return function(q: any): boolean
		for _, c in list do
			local ctx = ctxOf(c.road)
			if ctx then
				local v = Vector3.new(q.X - c.p.X, 0, q.Z - c.p.Z)
				local across = v:Dot(c.rR)
				if across > -reachOf(ctx, -1) + 0.4 and across < reachOf(ctx, 1) - 0.4 and math.abs(v:Dot(c.rT)) < c.deep + 6 then
					return true
				end
			end
		end
		return false
	end
end

-- The paving of crossing c on track T (its context as built), over road ctx and its sidewalks, into parent: between each
-- track's rails and out past them, panels (Concrete Panels, Rubber Panels: a joint every PANEL studs), planks (Timber) or
-- plain (Asphalt), with a dark flangeway inside each rail; none on a Street track, whose own paving runs on across. Each
-- as long as the road is wide at its place across the track. Returns the part count.
function Crossings.onTrack(parent: any, T: any, ctx: any, c: any): number
	return withSettings(Rails.settings(c.set), function(): number
		local L = T.L
		if L.bed == "Street" then
			return 0
		end
		local s0: number = (alongNear(T.hp, c.p, c.sT))
		local over = 0.3
		-- (how far along the track, from where they cross, the road's width reaches over x0..x1 across it: where each side of
		-- that meets the road's edges, however either curves)
		local ahead = c.dT:Dot(c.rR)
		local function reach(x0: number, x1: number): (number, number)
			local a, b = math.huge, -math.huge
			for _, l in { -reachOf(ctx, -1) - over, reachOf(ctx, 1) + over } do
				for _, x in { x0, x1 } do
					local t = (l - c.rT:Dot(c.rR) * x) / ahead
					for _ = 1, 3 do
						local p, sg = T.hp.point(s0 + t)
						local _, out = alongNear(ctx.hp, p + sg.r * x, c.sR + c.skew * l)
						t += math.clamp((l - out) / ahead, -20, 20)
					end
					a, b = math.min(a, t), math.max(b, t)
				end
			end
			return a, b
		end
		local made = 0
		local kind = S.CrossingSurface
		local function lay(name: string, look: string, x0: number, x1: number, top: number, deep: number, tiled: boolean?)
			if x1 - x0 < 0.05 then
				return
			end
			local a, b = reach(x0, x1)
			local mid = (x0 + x1) / 2
			local strip = Rails.strip(name, look, x0 - mid, x1 - mid, top, top - deep)
			local more: any = nil
			if tiled then
				strip.tile, strip.groove, more = true, JOINT, { length = PANEL }
			end
			made += Rails.sweep(parent, Rails.lineBetween(T.hp, mid, s0 + a, s0 + b), false, { strip }, false, more)
		end
		local function pave(x0: number, x1: number)
			if kind == "Timber" then
				local n = math.max(math.round((x1 - x0) / 1.1), 1)
				local w = (x1 - x0) / n
				for i = 0, n - 1 do
					lay("CrossingPanel", "Crossing", x0 + i * w + (if i > 0 then 0.03 else 0), x0 + (i + 1) * w - (if i < n - 1 then 0.03 else 0),
						L.top - PAVED, 0.8)
				end
			else
				lay("CrossingPanel", "Crossing", x0, x1, L.top - PAVED, 0.8, kind ~= "Asphalt")
			end
		end
		for j, x in L.centers do
			local inside, outside = L.gauge / 2, L.gauge / 2 + L.rw
			pave(x - inside + FLANGE, x + inside - FLANGE)
			for _, e in { -1, 1 } do
				local a, b = x + e * inside, x + e * (inside - FLANGE)
				lay("Flangeway", "Gap", math.min(a, b), math.max(a, b), L.top - GROOVE, 0.4)
				-- (out past its rails; as far as halfway to the next track where theirs would all but meet)
				local far = x + e * (outside + FIELD)
				local other = L.centers[j + e]
				if other and math.abs(other - x) / 2 - outside < FIELD + 0.75 then
					far = (x + other) / 2 - e * JOINT / 2
				end
				local from = x + e * (outside + 0.03)
				pave(math.min(from, far), math.max(from, far))
			end
		end
		return made
	end)
end

-- What of road ctx is built for its crossings `list`, into parent: each sidewalk carried over the track, a ramp down to it at
-- either end and its walk between them. Returns the part count.
local function onRoad(parent: any, ctx: any, list: { any }): number
	local made = 0
	local function part(name: string, className: string): any
		local p: any = Instance.new(className)
		p.Name = name
		p.Anchored = true
		p.CanTouch = false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		Materials.paint(p, "SidewalkMaterial")
		p.Color = toColor(S.SidewalkColor)
		return p
	end
	for _, c in list do
		local s = Crossings.at(ctx, c)
		for _, side in { 1, -1 } do
			if ctx.sidewalk[side] then
				local l0, l1 = side * ctx.W / 2, side * reachOf(ctx, side)
				local a, b = span(c, l0, l1)
				local from, to = s + a - c.ramp - c.flat, s + b + c.ramp + c.flat
				local mid, wide = (l0 + l1) / 2, math.abs(l1 - l0)
				local base = part("Sidewalk", if S.SidewalksAs == "MeshPart" then "MeshPart" else "Part")
				local size = Vector3.new(wide, S.Thickness, 1)
				base.Size = size
				made += Rails.sweep(parent, Rails.lineBetween(ctx.hp, mid, from, to), false, { {
					base = base, x = 0, y = -0.01 - S.Thickness / 2, rot = CFrame.identity, size = size, axis = 3, yAxis = 2,
					thicken = false, tile = false, lo = -wide / 2, hi = wide / 2, whole = true,
				} })
				local rise = S.CurbHeight
				if rise > 0.02 then
					for _, e in { 1, -1 } do
						-- (its high side against the sidewalk's end, falling toward the track, square to the road's slope there)
						local s0 = if e > 0 then from - 0.02 else to + 0.02
						local p0, sg0 = ctx.hp.point(s0)
						local p1, sg1 = ctx.hp.point(s0 + e * c.ramp)
						local high, low = p0 + sg0.r * mid, p1 + sg1.r * mid
						local z = high - low
						if z.Magnitude > 0.1 then
							z = z.Unit
							local across = Vector3.yAxis:Cross(z).Unit
							local up = z:Cross(across)
							local w = part("CurbRamp", "WedgePart")
							w.Size = Vector3.new(wide, rise, (high - low).Magnitude)
							w.CFrame = CFrame.fromMatrix((high + low) / 2 + up * (rise / 2 - 0.01), across, up, z)
							w.Parent = parent
							made += 1
						end
					end
				end
			end
		end
	end
	return made
end
function Crossings.onRoad(parent: any, ctx: any, list: { any }): number
	return withSettings(ctx.rec.settings, function(): number
		return Banking.over(ctx.pd, onRoad, parent, ctx, list)
	end)
end

-- What to say of crossings that couldn't be made (Crossings.new's missed) on track id, or road id: nil where there's none.
local WHY = {
	junction = "too near an intersection, a ramp, a tunnel or a bridge for the road to rise to the rails",
	ramp = "a highway ramp can't have one",
	template = "a Model Template road can't have one",
	texture = "a road with texture markings can't have one (Markings As: Parts)",
	["end"] = "too near the road's end",
	angle = "the track and the road cross at under 20 degrees",
	roundabout = "a track can't cross a roundabout",
	circle = "a track can't cross a cul-de-sac's circle",
	crowded = "too near another crossing at a different height",
}
function Crossings.explain(X: any, id: string): string?
	local said, list = {}, {}
	for _, m in X.missed do
		if (m.track == id or m.road == id) and not said[m.why] then
			said[m.why] = true
			table.insert(list, WHY[m.why] or m.why)
		end
	end
	return if #list > 0 then table.concat(list, "; ") else nil
end

return Crossings
