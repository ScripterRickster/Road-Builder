--[[
	DriverSirens: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Sirens: SOURCE is what it says.
]]

return {
	NAME = "Sirens",
	SOURCE = [==[
-- Emergency vehicles, and cars making way for them.
-- A part of the script it's in, which starts it: T is what they all share.
--
-- WHO HAS A SIREN: AI cars whose attribute Siren is on, whatever kind they are (a script may turn it on; car models only bring it along if they're
-- emergency vehicles: see Vehicles); and what players drive: a Model with the tag Siren, or one that a player sits in with the attribute Siren.
-- One that isn't on its way anywhere is a car like any other: nobody makes way for it, and no light turns green (see isCalling).
-- Whose emergency lights alone are on (see Signs; an AI car: Siren = "Lights") counts as one with a siren, unless the setting LightsOnly is "Nothing". Once it stands with
-- them on, or has stood with its siren on for a while, nobody stops for it any more: they go by slowly, as far from it as they can, over the center line if they have to and
-- nobody comes.
-- WHAT IT DOES: an AI car with one goes faster, first at every stop line, slowly past a red light once nobody's in the way, and gets round
-- others where there's a lane beside. Those ahead of it in its lane go over into another as soon as there's room; where there's none they
-- keep to the side and drive on, as it couldn't get by if they stood; but if the pavement is wide enough there for it to get by them, they
-- go slowly, and stand as it comes by. Round a player's car everybody keeps to the side and stands till it's
-- past (but not for ever: some park with their siren on). In an intersection nobody stops for it: they drive out of it first.
-- DOWN THE MIDDLE: where there's one lane each way and nothing but a line between them, those ahead of an AI car's siren and those who come the other way all keep to
-- their side, and it goes between them, over the center line where that's needed, up to the next gap in its own lane. Only if it can get back in there well before the
-- next place where ways meet, and everybody it would come upon by then is or will be out of its way: else it waits behind them, or they drive on before it.
-- All of that only while it's turned on: for AI cars' sirens with the setting Calls on anything but "Never", for players' ones with FindSirens on. Without, everybody drives as
-- before there was any of it (see isNew).
-- BETWEEN TWO LANES that go the same way it could do the same where both are so full that nobody gets out of its lane: one lane goes to the one side, the other to the
-- other. That's off (see T.parting).
-- While there's no siren nothing of this is in the way of anything: its functions are in T.on only as long as there's one.
return function(T)
	local Players = game:GetService("Players")
	local set, cars, on, rings = T.set, T.cars, T.on, T.rings
	local along, sideAt, lightAt, spotAt, besideOf = T.along, T.sideAt, T.lightAt, T.spotAt, T.besideOf
	local WHEELS, EASE, LEVEL = T.WHEELS, T.EASE, T.LEVEL
	local OUT = if T.top:GetAttribute("DriveOn") == "Left" then -1 else 1 -- (which way the outer side of the road is: to the right, or the left)
	local FASTER, SLOWLY, CRAWL = 1.4, 14, 7 -- (how much faster one with a siren goes; how fast past a red light; and how fast those who make way)
	local PASSING = 32 -- (how fast it goes where some keep to the side for it in its own lane)
	local AHEAD, ROUND = 200, 60 -- (how far ahead of one they make way; and how far round a player's)
	local SECONDS, UP = 4, 12 -- (or further along its road: as far as it comes in so many seconds; and how far up or down they may be)
	local PATIENCE, TIRED = 12, 30 -- (how long they stand for one that doesn't come by, and how long they pay no heed to it then)
	local OVER = 22 -- (in how many studs they move to the side)
	local SPARE = 0.6 -- (how much room there has to be between one with a siren and whoever it gets by)
	-- Down the middle: how far behind somebody one waits who isn't at the side yet (it can still get over from there); how much longer than itself a gap is that it gets back
	-- in at; how far ahead of it those who come the other way go to their side; how far it has to be back before others come in there (studs); how long it waits for all
	-- that, and tries no more then (seconds)
	local BEHIND, GAP, COMES, CLEAR, WAITS, RESTS = 32, 40, 160, 85, 8, 15
	-- Round one that stands with its lights on: how fast they go by at most; from how far before it they mind it; and how long it has stood by then (studs, seconds)
	local PAST, MINDS, STANDS = 22, 130, 2
	local TURN = 10 -- (and how long somebody who comes the other way has stood for those who go round it before it's their turn: seconds)
	local HOLDS = 2.5 -- (how long one with a siren is held up where there's a lane beside before it goes between the two)
	local NEXT, FURTHER, ASIDE = 170, 100, 24 -- (how near the first of them is; how near the next, for it to stay over till then; and how fast they drive to their side)

	-------------------- How much room there is beside a lane --------------------

	local params = RaycastParams.new()
	params.FilterType, params.FilterDescendantsInstances, params.RespectCanCollide = Enum.RaycastFilterType.Exclude, { T.holder }, true

	-- Whether what a ray met is the ground, not a road on it: terrain, or something as big as a baseplate that Road Builder didn't build.
	local function isGround(hit)
		local d = hit.Instance
		local big = d:IsA("Terrain") or math.min(d.Size.X, d.Size.Z) > 250
		while big and d and d ~= workspace do
			big, d = d:GetAttribute("RoadBuilderId") == nil, d.Parent
		end
		return big
	end

	-- How far to the outer side of the middle of a way, s studs along it, a car may reach: half way to the next lane there, or as far as the
	-- pavement goes on as it is under the lane (not up onto a sidewalk, nor onto grass); 0 where there's none under the lane itself. Measured once
	-- every 30 studs, and again after a while. (inner: the same to the inner side.)
	local function edgeOf(way, s, inner)
		local edges = if inner then way.inside else way.edges
		if not edges then
			edges = {}
			way[if inner then "inside" else "edges"] = edges
		end
		local i = math.round(s / 30)
		local known = edges[i]
		if known and T.now - known.at < 60 then
			return known.off
		end
		local p, up = spotAt(way, math.clamp(i * 30, 0, way.length))
		local a, b = spotAt(way, math.max(math.min(i * 30, way.length) - 2, 0)), spotAt(way, math.min(i * 30 + 2, way.length))
		local out = (b - a).Unit:Cross(up).Unit * (if inner then -OUT else OUT)
		local next = math.huge
		for _, other in T.ways do
			if other ~= way and other.lo.X < p.X + 40 and other.hi.X > p.X - 40 and other.lo.Z < p.Z + 40 and other.hi.Z > p.Z - 40 then
				for _, q in other.at do
					local off = q - p
					if off.Magnitude < 42 and math.abs(off.Y) < LEVEL and math.abs(off:Dot((b - a).Unit)) < 6 and off:Dot(out) > 4 then
						next = math.min(next, off:Dot(out))
					end
				end
			end
		end
		local reach = 0
		local function under(x)
			return workspace:Raycast(p + out * x + Vector3.new(0, 5, 0), Vector3.new(0, -8, 0), params)
		end
		local first = under(0)
		first = if first and math.abs(first.Position.Y - p.Y) < 0.6 and not isGround(first) then first else nil
		while first and (inner or next == math.huge) and reach < 12 do
			local hit = under(reach + 0.5)
			if not hit or hit.Material ~= first.Material or math.abs(hit.Position.Y - first.Position.Y - out.Y * (reach + 0.5)) > 0.3 then
				break
			end
			reach += 0.5
		end
		edges[i] = { at = T.now, off = if inner then math.min(next / 2, reach) elseif first and next < math.huge then next / 2 else reach }
		return edges[i].off
	end

	-- How far to the inner side of the middle of a way one may be there, 10 * i studs along it: as far as the pavement goes on as it is under the lane, over the center
	-- line (`center` studs off) and the lane that comes the other way; a median, an island or a barrier ends it. Measured like that beside the outer side, but closer.
	local measured = 0 -- (how many places have been in this look: so many at most)
	local function innerOf(way, i, center)
		i -= i % 2 -- (every 20 studs: what stands in between is looked for lengthways)
		way.inners = way.inners or {}
		local known = way.inners[i]
		if known and T.now < known.till then
			return known.off
		elseif measured >= 15 then
			return if known then known.off else 0
		end
		measured += 1
		local s = math.min(i * 10, way.length)
		local p, up = spotAt(way, s)
		local a, b = spotAt(way, math.max(s - 2, 0)), spotAt(way, math.min(s + 2, way.length))
		local inner = (b - a).Unit:Cross(up).Unit * -OUT
		local reach, loose = 0, false
		local function under(x)
			return workspace:Raycast(p + inner * x + Vector3.new(0, 5, 0), Vector3.new(0, -8, 0), params)
		end
		local first = under(0)
		first = if first and math.abs(first.Position.Y - p.Y) < 0.6 and not isGround(first) then first else nil
		for _, step in if first then { 1, 0.25 } else {} do
			while reach < 13 do -- (nobody gets further over than that)
				local hit = under(reach + step)
				if not hit or hit.Material ~= first.Material or math.abs(hit.Position.Y - first.Position.Y - inner.Y * (reach + step)) > 0.3 then
					loose = loose or (hit ~= nil and not hit.Instance.Anchored)
					break
				end
				reach += step
			end
		end
		-- (nor anything that stands there before the next such place)
		local on = spotAt(way, math.min(s + 20, way.length)) - p
		for _, x in if on.Magnitude > 1 then { 2, 4, center, 8, 10 } else {} do
			for high = 0.5, 2, 1.5 do
				local hit = if x < reach then workspace:Raycast(p + inner * x + up * high, on, params) else nil
				if hit then
					reach, loose = math.max(x - 1, 0), loose or not hit.Instance.Anchored
				end
			end
		end
		way.inners[i] = { till = T.now + (if loose then 2 else 60), off = reach } -- (what isn't anchored may be gone soon)
		return reach
	end

	-------------------- Who makes way --------------------

	-- Whether the newer rules count for a siren: an AI car's (ai), or a player's. Without them: nobody goes down the middle or stops for one that comes the other way, those round a
	-- player's are only the ones near it, they go to their side slowly, and one that stands is one like any other.
	local function isNew(ai)
		return if ai then set.Calls ~= "Never" else set.FindSirens
	end
	local clears -- (see further down)
	-- Those that stand with their lights on: { way, s (which lane that's in or beside, and how far along that), from, to (from where to where along it), lo, hi (from where to where
	-- it reaches, to the outer side of the lane's middle), car (if it's an AI one) }. What a car does about one is its about: { stop, far (how far before it it was), odo, at
	-- (where it had come then, and when), x (how far to its right it goes by), over (how far over the center line it has to go for that; nil: not at all) }.
	local stops = {}
	local sirens = {} -- (those there are: AI cars, or { model, at, look } for players' ones)
	local beside = {} -- (the cars that keep to the side, or are on their way back)
	local stood = {} -- (where players' ones were when they last moved, and since when they've stood there)

	-- Whether a car is in an intersection or about to be, or on a roundabout: there it drives on.
	local function isCrossing(car)
		return car.holds[1] ~= nil or car.head.way.turn ~= nil or car.tail.way.turn ~= nil or rings[car.head.way.last.home] ~= nil
			or rings[car.tail.way.last.home] ~= nil
	end
	-- How far it is from a car's front to where it has to be back in the middle of its lane: the next place where ways meet, or the lane's end.
	local function straightOn(car)
		local leg = car.head
		local left = leg.to - car.odo
		for _, gate in leg.way.gates do
			local at = gate.at[car.size]
			if at and leg.from + gate.past[car.size] > car.odo - car.length then
				left = math.min(left, leg.from + at - car.odo)
			end
		end
		return left
	end
	-- Whether a car makes way now: for whom; nil: it doesn't.
	local function yields(car)
		local to = car.yield
		return if to and T.now - to.at < 0.6 and not (to.tired and T.now < to.tired) then to else nil
	end
	local function mark(car, to, lane)
		local own = car.yield
		if not own or T.now - own.at > 5 then
			own = { since = T.now }
			car.yield = own
		end
		if own.to ~= to then
			own.near, own.passes = nil, nil -- (that was between it and another one)
		end
		-- (faces: that one comes toward it down the middle, or drives by between its lane and the one beside; parts, inner: it's to go to the side, though there's a lane
		-- beside, and that to the inner one: see steer)
		own.to, own.at, own.lane, own.faces, own.parts, own.inner = to, T.now, lane, nil, nil, nil
		if not lane and T.now - own.since > PATIENCE then
			own.tired, own.since = T.now + TIRED, T.now + TIRED
		end
	end

	-- Whether an AI car with its siren on is on its way somewhere. Not one that has been told to stand, stands at a stop or has crashed; nor one that has
	-- stood for a while with no red light ahead (at a red one it waits for that, and so do those before it), till it has got on a bit.
	local function isCalling(car)
		local red, leg = false, car.head
		while leg and leg.from < car.odo + AHEAD do
			red = red or (leg.from > car.odo - 2 and leg.way.first.kind == "Stop" and lightAt(leg.way.first) == true)
			leg = leg.next
		end
		local idle = car.idle
		if not idle or car.odo > idle.odo + 8 then
			idle = { odo = car.odo, time = 0, at = T.now }
			car.idle = idle
		end
		idle.time += if car.stood > 0 and not red then T.now - idle.at else 0
		idle.at = T.now
		return not (car.hold or car.stands or car.crash) and idle.time < PATIENCE
	end

	-- How far to the side a car can keep where it is and for the next bit (or, on: on the way it comes to; inner: to the inner side).
	local function sideOf(car, on, inner)
		local way, s, edge = on or car.head.way, if on then 0 else along(car.head), math.huge
		for ahead = 0, 60, 30 do
			edge = math.min(edge, edgeOf(way, math.min(s + ahead, way.length), inner))
		end
		local x = math.clamp(edge - car.kind.width / 2 - 0.3, 0, 8)
		return if x > 0.5 then x else 0
	end
	-- How far to the outer side of the middle of its lane (inner: to the inner one) a car is, all of it, now and from now on (unless it moves over once more).
	local function outOf(car, inner)
		local side, rear, out = car.side, car.odo - (1 - WHEELS) * car.length, if inner then -OUT else OUT
		if not side then
			return 0
		end
		return if rear >= side.at + side.over then out * side.to else math.min(out * sideAt(car, rear), out * side.to)
	end
	-- How far over one with a siren is as its front comes to the rear of a car before it, and from there on.
	local function overAt(siren, car)
		local side, mid = siren.side, siren.mid
		if not side or not mid or siren.head.way ~= car.head.way then
			return 0
		end
		local far, out = along(car.head) - car.length - along(siren.head), if mid.outer then OUT else -OUT
		return math.min(out * sideAt(siren, siren.odo + far - WHEELS * siren.length - 2), out * side.to)
	end
	-- How far beside one another the middles of a car and one with a siren have to be for that to get by: half of both, some room, and in a bend more, where the middle of a long
	-- one cuts the corner and its front sticks out (as in Rules; bendOn: how sharp the sharpest bit of a way is from one spot to another).
	local function bendOn(way, from, to)
		local bend, far = 0, way.far
		for i = math.clamp(math.floor(from / way.length * #far), 1, #far), #far do
			if far[i] > to then
				break
			end
			bend = math.max(bend, if far[i] >= from then way.bend[i] else 0)
		end
		return bend
	end
	local function neededFor(car, siren)
		local s = along(car.head)
		local bend = bendOn(car.head.way, s - car.length - siren.length, s + siren.length)
		return (car.kind.width + siren.kind.width) / 2 + SPARE + bend * (car.length ^ 2 + siren.length ^ 2) / 16
	end
	-- Whether a car is so far to the side that one with a siren gets by it: in the same lane, or down the middle.
	local function letsBy(car, siren)
		local to = car.yield
		if not isNew(true) and not siren.mid then
			local side = car.side -- (all the way there)
			return to ~= nil and to.to == siren and to.passes and side ~= nil and side.to ~= 0 and car.odo - (1 - WHEELS) * car.length >= side.at + side.over
				and math.abs(side.to) >= neededFor(car, siren) and not siren.side
		end
		-- (it may be at its side for another one yet, that has just got by before this one)
		local same = to and (to.to == siren or (siren.mid and to.lane and not to.faces and yields(car)))
		if not same or not to.passes or (siren.side and not siren.mid) then
			return false
		end
		local out = outOf(car, to.inner)
		return (out > 0 or siren.mid ~= nil) and out + overAt(siren, car) >= neededFor(car, siren) - 0.01
	end
	-- Whether a car is, `far` studs on and from there on, beside one that stands with its lights on, not in its way (stop: see stops).
	function clears(car, stop, far)
		local side, half = car.side, car.kind.width / 2 + SPARE - 0.1
		local a, b = 0, 0
		if side then
			a, b = OUT * sideAt(car, car.odo + far - WHEELS * car.length - 2), OUT * side.to
		end
		return math.max(a, b) + half <= stop.lo or math.min(a, b) - half >= stop.hi
	end
	-- Which one a car goes by, `its` (a leg) being the next in front of it: one with a siren, by whoever doesn't let it by; one behind a siren that's
	-- just getting by somebody, by that one, if it's nearer.
	function T.past(car, its)
		if car.siren then
			while its and letsBy(its.car, car) do
				its = T.nextOn(its)
			end
			return its
		end
		local about = car.about
		if about and about.stop.car == its.car and T.now - about.at < 0.6 and clears(car, about.stop, along(its) - its.car.length - along(car.head)) then
			return T.nextOn(its) -- (one that stands with its lights on: it goes round that)
		end
		local beyond = if its.car.siren then T.nextOn(its) else nil
		return if beyond and along(beyond) - beyond.car.length < along(its) - its.car.length then beyond else its
	end

	-- Has a car move to `x` studs beside the middle of its lane.
	local function shift(car, x, over)
		local at = car.odo - WHEELS * car.length
		local from, before = if car.side then sideAt(car, at) else 0, car.side
		while before and before.at >= at do
			before = before.before -- (it hasn't come any further since)
		end
		local old = before
		while old do
			old.before = if car.odo - (1 - WHEELS) * car.length < old.at then old.before else nil
			old = old.before
		end
		car.side = { from = from, to = x, at = at, over = over, before = before }
		if not car.aside then
			table.insert(beside, car)
		end
		car.aside = true
	end
	-- Keeps a car to the side as long as it makes way and there's nothing near that it has to be in its lane for.
	local function keepAside(car)
		local to, left = yields(car), straightOn(car)
		if to and to.near and (to.faces or letsBy(car, to.to)) then
			return -- (it's getting by right now)
		end
		local back, there = (1 - 2 * WHEELS) * car.length + 4, if car.side then car.side.to else 0
		local able = to and car.head == car.tail and not isCrossing(car) and not car.leaves and (to.parts or not (to.lane and besideOf(car.head.way)[1]))
		local x = if able then (if to.inner then -OUT else OUT) * sideOf(car, nil, to.inner) else 0
		local about = car.about
		if not to and about and T.now - about.at < 0.6 and car.head == car.tail and not isCrossing(car) and not car.leaves then
			x = about.x
		end
		local over = math.max(OVER, 4.5 * math.max(math.abs(x), math.abs(there)))
		x = if left > over + back + car.speed * 0.3 then x else 0
		if x * there > 0 and math.abs(x) > math.abs(there) - 0.3 then
			return -- (it's there, or on its way there: it stays so)
		elseif x ~= there then
			-- (never in so few studs that it'd stand across the road: it may not be all back yet where ways meet then)
			shift(car, x, math.max(math.clamp(left - back, 10, over + car.speed * 0.3), 3.3 * math.abs(x - there)))
		elseif car.side and car.odo - (1 - WHEELS) * car.length >= car.side.at + car.side.over then
			car.side, car.aside = nil, nil
			T.drop(beside, car)
		end
	end

	-------------------- Down the middle --------------------

	-- What one with a siren is up to there is its mid: { way (it's on), x (how far over it is, or goes; 0: it waits behind them yet), row (those it's to get by, the nearest first), comes
	-- (those who come the other way: { car, at (how far along its way that one's front is, plus that one's odo), gets (whether it can be out of its way), room (how far
	-- over it may be for that one, less how far that's at its side) }), till (where it's to be back in its lane), back (it's to go back now), since (how long it has waited),
	-- lane, outer (between two lanes: which one's beside, and whether that's on the outer side; those who come are the ones in that then, which go the same way: `at` less
	-- that one's odo) }.

	-- How far a car has to come yet till it's all at its side.
	local function restOf(car, inner)
		local side, rear = car.side, car.odo - (1 - WHEELS) * car.length
		return if side and (if inner then -OUT else OUT) * side.to > 0 then math.max(side.at + side.over - rear, 0) else OVER + 0.3 * car.speed + (1 - 2 * WHEELS) * car.length + 4
	end
	-- Whether it can be there, from where it is now.
	local function canAside(car, inner)
		return car.head == car.tail and not isCrossing(car) and not (car.stands or car.hold or car.leaves) and (outOf(car, inner) > 0
			or (straightOn(car) > OVER + 0.7 * car.length + 8 + 0.6 * car.speed and (car.speed > 1 or car.stood < 1.5)))
	end
	-- Whether one that comes the other way, or is in the lane beside, is out of the way of one that's x studs over; and how far along that one's way its front is.
	local function isOut(come, x)
		return come.room + outOf(come.car, come.inner) >= x
	end
	local function atOf(come)
		return if come.same then come.at + come.car.odo else come.at - come.car.odo
	end

	-- Those who come the other way toward a car that is, or is to be, x studs over till it's back in its lane at `back`: a list (see mid), whether they let it, how far over it may be
	-- for them, and whether one of them can't be out of its way, nor stop before that. other: their way; across(u): how far along its own one of them is who's u studs along
	-- that; apart: how far apart the lanes are; bend: how sharply they bend there.
	local function comingTo(one, other, across, apart, x, back, bend)
		local s, long, wide = along(one.head), one.length, one.kind.width
		local comes, free, most, never = {}, true, math.huge, false
		for on in other.comers do
			local it, u = on.car, along(on)
			local at = across(u)
			if at + it.length > s - long - 12 and at < math.max(if one.mid then back + 130 else back + 400, s + COMES) then
				local new = on ~= it.head or it.head ~= it.tail -- (it's only just coming in there)
				local come = {
					car = it, at = at + it.odo, gets = false, room = apart - (it.kind.width + wide) / 2 - SPARE - bend * (it.length ^ 2 + long ^ 2) / 16,
				}
				local side = if new then sideOf(it, other) elseif canAside(it) then math.max(sideOf(it), outOf(it)) else outOf(it)
				come.gets = come.room + side >= x and not (it.mid and it.mid.x > 0)
				table.insert(comes, come)
				local rest = restOf(it) + (if new then math.max(it.length + 8 - u, 0) else 0)
				local before = at - it.speed ^ 2 / (2 * set.Braking * EASE) > back + 2 -- (it can still stop before that, or stands there)
				if not come.gets then
					-- (it isn't worth holding up everybody for one that'd have to)
					local stops = before and (one.mid ~= nil or at - it.speed * ((back - s) / PASSING + 3) > back)
					free, never = free and stops, never or not stops
				elseif not isOut(come, x) then
					free = free and (before or at - rest - s > 8 + PASSING * rest / math.max(it.speed, CRAWL))
				end
				most = if come.gets then math.min(most, come.room + side) else most
			end
		end
		return comes, free, most, never
	end

	-- Those ahead of one with a siren in its lane that it could get by, one after another, up to the first gap it gets back into: a list (empty: nobody), how far over it has to
	-- be for that, where it'd be back in its lane, and how sharply the road bends till there. limit: where it has to be back; roomAt(s): how far over it may be there;
	-- inner: they go to the inner side.
	local function rowOf(one, limit, roomAt, inner)
		local leg, long = one.head, one.length
		local way, s, over = leg.way, along(leg), if one.mid then one.mid.x else 0
		local list, row, x, front, back, open = way.cars, {}, 0, nil, 0, false
		local i = table.find(list, leg) or 1
		while not open do
			i -= 1
			local its = list[i]
			local it = if its then its.car else nil
			local gap = if its then along(its) - it.length - (front or s) else math.huge
			local goes = if it and front then math.min(it.speed * (front - s) / PASSING, math.max(it.reach - it.odo, 0)) else 0 -- (by the time it's there)
			local ends = (front or over > 0) and gap + goes > long + GAP -- (it gets back in there, if it has to)
			local first = it ~= nil and it.siren and it.mid ~= nil and it.mid.x > 0 and it.speed > SLOWLY -- (one behind another)
			if not it or it.siren or gap > (if front or over > 0 then long + FURTHER else NEXT) then
				open = ends or not it or first
				break
			end
			local at = along(its)
			local need = neededFor(it, one) - (if canAside(it, inner) then sideOf(it, nil, inner) else outOf(it, inner))
			local till = at + math.max(at - s - 50, 0) * CRAWL / PASSING + 31 + 0.85 * long
			if till > limit or need > roomAt(till) then
				open = ends
				break
			end
			x, front, back = math.max(x, need), at, till
			table.insert(row, it)
		end
		if not open or not row[1] then
			row, x, back = {}, over, math.max(back, s)
		end
		return row, x, back, bendOn(way, s - long, back)
	end

	-- How far on a car could be over the center line from where it is: { faces (see T.facingOf), first, last (from which of those to which), room (how far over it may be there: by
	-- their numbers), other (the lane that comes the other way), across (how far along its own way somebody is who's u studs along that one), limit (where it has to be back) }; nil: not at all.
	local function stretchFor(one)
		local leg, long, wide = one.head, one.length, one.kind.width
		local way, s = leg.way, along(leg)
		-- how far on it could be over: as long as the same lane comes the other way, there's pavement up to there, and no other way meets either
		local faces, first, last, room = T.facingOf(way), math.max(s // 10, 0), nil, {}
		while not faces[first] and first < s // 10 + 4 do
			first += 1
		end
		local other, limit = faces[first] and faces[first].way, s + straightOn(one) - 20
		for i = first, if other then first + 34 else -1 do
			local at = faces[i]
			local free = if at and at.way == other and i * 10 < limit + 10 then innerOf(way, i, at.off / 2) - wide / 2 - 0.2 else 0
			if free < 3 then
				break
			end
			room[i], last = math.min(free, room[i - 1] or free), i
		end
		if not last then
			return nil
		end
		-- (how far along its own way somebody is who's u studs along the other)
		local function across(u)
			local i = last
			for _ = 1, 3 do
				i = math.clamp(math.round((i * 10 + faces[i].at - u) / 10), first, last)
			end
			return i * 10 + faces[i].at - u
		end
		limit = math.min(limit, last * 10, across(0) - CLEAR)
		for _, gate in other.gates do
			local from, past = gate.at[1] or gate.at[2], gate.past[1] or gate.past[2]
			if from and across(from) > s - long then
				limit = math.min(limit, across(past) - 20)
			end
		end

		return { faces = faces, first = first, last = last, room = room, other = other, across = across, limit = limit }
	end

	-- Whom one with a siren could get by down the middle now, and how: as its mid says (row: a list; empty: nobody); besides: free (those who come the other way let it), never
	-- (somebody comes whom it has to be back for). nil: there's no lane that comes the other way beside it here.
	local function plan(one)
		local leg, long, wide = one.head, one.length, one.kind.width
		local way, s, over = leg.way, along(leg), if one.mid then one.mid.x else 0
		if way.turn or rings[way.last.home] or not T.facingOf or besideOf(way)[1] then
			return nil
		end
		local stretch = stretchFor(one)
		if not stretch then
			return nil
		end
		local faces, first, last, room, other, across, limit = stretch.faces, stretch.first, stretch.last, stretch.room, stretch.other, stretch.across, stretch.limit
		local function roomAt(at)
			return room[math.clamp(math.ceil(at / 10), first, last)] or 0
		end
		local row, x, back, bend = rowOf(one, limit, roomAt)
		local comes, free, most, never = comingTo(one, other, across, faces[first].off, x, back, bend)
		most = math.min(most, roomAt(back))
		-- (where the lanes are so narrow that it doesn't fit beside a usual car that comes, it's only worth it with nobody coming: else it'd get by one or two, and lose time)
		local tight = 1.5 * faces[first].off - 7.4 - wide / 2 < x
		for on in if tight and not one.mid then other.comers else {} do
			local at = across(along(on))
			never = never or (at > s and at < s + 800)
		end
		-- (nor any vehicle that isn't this script's, on either lane)
		if T.others and T.othersOn then
			local function beside(at)
				local i = math.clamp(math.round(at / 10), first, last)
				return i * 10 + faces[i].at - at
			end
			local seconds = (back - s) / PASSING + 1
			never = never or T.othersOn(other, beside(back + 10), beside(s - long), seconds) or T.othersOn(way, s + 1, back, 1)
			free = free and not never
		end
		return { way = way, x = if row[1] then math.min(x + 0.4, most) else x, row = row, comes = comes, till = back, free = free, never = never }
	end
	-- The same between its lane and one beside that goes the same way.
	local function planBetween(one)
		local leg, long, wide = one.head, one.length, one.kind.width
		local way, s, lane = leg.way, along(leg), if one.mid then one.mid.lane else nil
		-- (T.parting: off, as on a highway one stopped dead once beside a car it was getting by: only a test turns it on)
		if not T.parting or way.turn or one.leaves or (lane and one.mid.way ~= way) then
			return nil
		end
		for _, its in if lane then {} else besideOf(way) do
			-- (between the innermost lane and the next, where everybody expects it; or else whichever there is)
			lane = if not lane or (its.hand == "Right") ~= (OUT == 1) then its else lane
		end
		local i = T.pointAt(way, s)
		if not lane or not lane.till[i] or math.abs(lane.off[i]) > 15 then
			return nil
		end
		local outer, apart, at = (lane.hand == "Right") == (OUT == 1), math.abs(lane.off[i]), lane.at[i] + s - way.far[i]
		local limit = math.min(s + straightOn(one) - 20, lane.till[i] - 10)
		for _, gate in lane.way.gates do
			local from, past = gate.at[1] or gate.at[2], gate.past[1] or gate.past[2]
			if from and past > at - long then
				limit = math.min(limit, s + from - at - 20)
			end
		end
		local row, x, back, bend = rowOf(one, limit, function()
			return apart - 3
		end, outer)
		local comes, free, most, never = {}, true, apart - 3, false
		for _, on in lane.way.cars do
			local it = on.car
			local front = s + along(on) - at
			if it ~= one and front > s - long - 40 and front - it.length < back + 60 then
				local come = { car = it, at = front - it.odo, same = true, inner = not outer, gets = false,
					room = apart - (it.kind.width + wide) / 2 - SPARE - bend * (it.length ^ 2 + long ^ 2) / 16 }
				local can = on == it.head and not it.siren and canAside(it, not outer)
				local side = if can then math.max(sideOf(it, nil, not outer), outOf(it, not outer)) elseif on == it.head then outOf(it, not outer) else -9
				come.gets = come.room + side >= x
				table.insert(comes, come)
				if front < s - long - 5 then
					come.gets = false -- (it stays behind)
				elseif not come.gets then
					never = never or front - it.length < back
				elseif not isOut(come, x) then
					free = free and front - it.length - s > 8 + 1.2 * restOf(it, not outer)
				end
				most = if come.gets then math.min(most, come.room + side) else most
			end
		end
		if T.others and T.othersOn then
			never = never or T.othersOn(lane.way, at - long, at + back - s, (back - s) / PASSING + 1) or T.othersOn(way, s + 1, back, 1)
		end
		return { way = way, x = if row[1] then math.min(x + 0.4, most) else x, row = row, comes = comes, till = back, free = free and not never, never = never, lane = lane,
			outer = outer }
	end
	-- Whether one has been behind somebody slower for a while though there's a lane beside: it doesn't get over there, and nobody makes room for it. They're full, then.
	local function isStuck(one)
		local lead, gap = T.inFront(one)
		local slow = lead ~= nil and not lead.other and gap < 70 and lead.speed < 0.8 * (one.want or 0) and not one.leaves
		one.follows = if slow then one.follows or T.now else nil
		return slow and T.now - one.follows > HOLDS
	end

	-- Has one with a siren go over, on, or back: a few times a second.
	local function steer(one)
		local mid, s, to = one.mid, along(one.head), one.yield
		local over = mid ~= nil and mid.x > 0
		-- (not while it makes way itself for one that comes the other way)
		local may = isNew(true) and one.calls and not (to and to.faces and T.now - to.at < 0.3) and T.now >= (one.later or 0)
		local its = nil
		if may or over then
			local lanes = if mid and over then mid.lane ~= nil else besideOf(one.head.way)[1] ~= nil
			its = if not lanes then plan(one) elseif (mid and mid.lane) or isStuck(one) then planBetween(one) else nil
		end
		-- (where somebody comes who can't be out of its way, nobody's held up for it before that one is by)
		its = if its and (over or (its.row[1] and not its.never)) then its else nil
		local out = if its and its.outer then OUT else -OUT
		if over then
			mid.back = not (its and may and its.row[1]) or its.never or one.side == nil or one.side.to == 0
			if its then
				mid.comes = its.comes
				if not mid.back then
					mid.row, mid.till = its.row, its.till
					-- (a wider one further on: a bit further over before that)
					local next = nil
					for _, it in if its.x > mid.x + 0.05 then its.row else {} do
						next = next or (if letsBy(it, one) then nil else it)
					end
					local gap = if next then along(next.head) - next.length - s - 4 else 0
					if gap > OVER / 2 and one.side.to ~= 0 then
						shift(one, out * its.x, math.min(gap, OVER))
						mid.x = its.x
					end
				end
			end
		elseif its then
			local next = its.row[1]
			local gap = along(next.head) - next.length - s
			its.since = if one.speed < 10 and gap < 60 then mid and mid.since or T.now else nil
			one.mid = its
			if its.since and T.now - its.since > WAITS then
				one.mid, one.later, its = nil, T.now + RESTS, nil -- (it can't be done here: they drive on)
			else
				local far = math.max(OVER, 4.5 * its.x, 0.9 * one.speed)
				if its.free and gap - 4 >= OVER and gap - 4 < far + 0.35 * one.speed + 4 and one.head == one.tail and not isCrossing(one)
					and (restOf(next, its.outer) == 0 or (next.stood > 2 and not canAside(next, its.outer))) then
					shift(one, out * its.x, math.min(gap - 4, far))
					mid, over = its, true
				else
					its.goes, its.x = its.x, 0
				end
			end
		else
			one.mid = nil
		end
		mid = one.mid
		if not mid then
			return
		end
		-- those it gets by, or is beside just now
		for _, it in if mid.back then {} else mid.row do
			if it.yield and it.yield.to == one then
				it.yield.passes, it.yield.parts, it.yield.inner = true, mid.lane ~= nil, mid.outer
			end
		end
		-- (and those so near before it that it can't stop behind them any more, wherever it's to go from there)
		local near = one.speed ^ 2 / (2 * set.Braking * EASE) + 6
		for _, leg in if over then mid.way.cars else {} do
			local it, front = leg.car, along(leg)
			if it ~= one and it.yield and it.yield.to == one and front > s - one.length - 12 and front - it.length < s + near then
				it.yield.passes, it.yield.parts, it.yield.inner = true, mid.lane ~= nil, mid.outer
			end
		end
		-- those who come the other way, or are in the lane beside
		local next = mid.row[1]
		for _, come in if over or (next and along(next.head) - next.length - s < 100) then mid.comes else {} do
			local it = come.car
			local far, own = atOf(come) - s, it.yield
			if not it.gone and not (own and T.now - own.at < 0.3 and own.to ~= one and own.lane and math.abs(own.far or 0) <= math.abs(far)) then
				mark(it, one, true)
				own = it.yield
				own.faces, own.passes, own.come, own.far = true, come.gets, come, far
				own.parts, own.inner = come.same and come.gets, come.inner
				own.near = not come.same and over and one.stood < 2 and far < 70 and isOut(come, mid.x)
			end
		end
	end
	-- Whether there's nobody in its lane where it'd get back into it from here on, in so many studs.
	local function isRoom(one, far)
		local s = along(one.head)
		for _, leg in one.head.way.cars do
			local it = leg.car
			local front = along(leg)
			if it ~= one and front > s - WHEELS * one.length - 4 and front - it.length + it.speed < s + far + 0.7 * one.length + set.Gap then
				return false
			end
		end
		return true
	end
	-- How many studs sooner a long one has to be over, and how much later it goes back: between its wheels it cuts the corner.
	local function earlyFor(car)
		return math.max((1 - 2 * WHEELS) * car.length - 14, 0)
	end
	-- One that's over the center line: whether it goes back now.
	local function keepMiddle(one)
		local mid, side = one.mid, one.side
		local round = mid.round
		if round then
			mid.back = along(one.head) - WHEELS * one.length - 4 - earlyFor(one) > round.to
		end
		if not side then
			one.mid, one.aside = nil, nil
			T.drop(beside, one)
		elseif side.to ~= 0 then
			local far = math.max(OVER, 4.5 * mid.x, 0.8 * one.speed)
			if mid.back and (round or isRoom(one, far)) then
				shift(one, 0, far)
				mid.till = along(one.head) + far + 0.7 * one.length
			end
		elseif one.odo - (1 - WHEELS) * one.length >= side.at + side.over then
			one.side, one.aside, one.mid = nil, nil, nil
			T.drop(beside, one)
		end
	end
	-- How many studs on it has to stand: so far behind somebody who isn't at the side yet that it still gets over from there, or back in; and before anybody who comes the
	-- other way and isn't out of its way yet.
	local function standsIn(one, lead, gap)
		local mid, side, s = one.mid, one.side, along(one.head)
		if mid.way ~= one.head.way then
			return nil
		end
		local gentle, far = one.speed ^ 2 / (2 * set.Braking), math.huge
		local over = mid.x > 0 and side ~= nil and side.to ~= 0
		if mid.round then
			if not over and mid.x == 0 then
				one.cause = true -- (it's no fault of its own that it stands)
				local wait = mid.round.from - s - OVER - 6 - earlyFor(one)
				far = math.max(wait, if wait > 0 then gentle else 0) -- (it waits so far behind it that it can get round)
			end
		elseif lead and not lead.other and (over or mid.goes) then
			local keep = if over then OVER * 1.2 + 0.7 * one.length + set.Gap else BEHIND
			far = math.max(gap - keep + lead.speed ^ 2 / (2 * set.Braking * EASE), gentle)
		end
		if over then
			far = math.min(far, math.max(straightOn(one) - 45, gentle))
		end
		for _, come in if mid.x > 0 then mid.comes else {} do
			local it = come.car
			local at = atOf(come)
			if not it.gone and at > s - 2 and not isOut(come, mid.x) then
				if come.same then
					far = if over then math.min(far, at - it.length - s - 6 + it.speed ^ 2 / (2 * set.Braking * EASE)) else far
				elseif over then
					far = math.min(far, at - (if come.gets then restOf(it) else 4) - s - 6)
				elseif at < mid.till + 2 then
					far = math.min(far, at - s - 6)
				end
			end
		end
		return far
	end
	-- Where one stands with its lights on (its middle, its front's direction, how long and wide it is), as the others have to get round it; nil: on no road.
	local function stopOf(at, look, long, wide)
		local way, s, off = nil, 0, math.huge
		if T.wayAt then
			way, s, off = T.wayAt(at)
		end
		if not way or way.turn or off > 16 then
			return nil
		end
		local p = spotAt(way, s)
		local ahead = (spotAt(way, math.min(s + 2, way.length)) - spotAt(way, math.max(s - 2, 0))).Unit
		local cos = math.min(math.abs(look:Dot(ahead)), 1)
		local sin = math.sqrt(1 - cos * cos)
		local x, l, w = (at - p):Dot(ahead:Cross(Vector3.yAxis).Unit) * OUT, (long * cos + wide * sin) / 2, (long * sin + wide * cos) / 2
		if math.abs(at.Y - p.Y) > UP or x - w > 14 or x + w < -14 then
			return nil
		end
		return { way = way, s = s, from = s - l, to = s + l, lo = x - w, hi = x + w }
	end
	-- What everybody near those does about them.
	local function mind()
		for _, stop in stops do
			local way, half = stop.way, (stop.to - stop.from) / 2
			local function about(leg, from, how)
				local car, s = leg.car, along(leg)
				if car ~= stop.car and car.head == leg and s > from - MINDS and s - car.length < from + 2 * half + 4 and not car.siren then
					local own = { stop = stop, far = from - s, odo = car.odo, at = T.now, x = 0 }
					if how == "own" then
						local inner, outer = car.kind.width / 2 + SPARE - stop.lo, car.kind.width / 2 + SPARE + stop.hi
						if stop.lo + stop.hi < 0 and outer <= sideOf(car) then
							own.x = OUT * sideOf(car)
						elseif inner <= sideOf(car, nil, true) then
							own.x = -OUT * sideOf(car, nil, true)
						else
							own.over = inner + (if stop.car then -0.05 else 0.02) -- (two usual cars get by one another beside an AI one; a player's has to have the room that Others gives it)
						end
					elseif how == "inner" then
						own.x = -OUT * sideOf(car, nil, true)
					else
						own.x = OUT * sideOf(car)
					end
					own.x = if own.far < 80 and not stop.soon then own.x else 0
					car.about = own
				end
			end
			for _, leg in way.cars do
				about(leg, stop.from, "own")
			end
			if stop.soon then
				continue
			end
			for _, lane in besideOf(way) do
				local i = T.pointAt(way, stop.s)
				for _, leg in if lane.till[i] then lane.way.cars else {} do
					about(leg, lane.at[i] + stop.from - way.far[i], if (lane.hand == "Right") == (OUT == 1) then "outer" else "inner")
				end
			end
			local at = if T.facingOf and not besideOf(way)[1] then T.facingOf(way)[math.round(stop.s / 10)] else nil
			for _, leg in if at then at.way.cars else {} do
				about(leg, at.at - half, "outer")
			end
		end
	end
	-- One that has to go over the center line to get round one of those: a few times a second.
	local function goRound(car)
		local about, mid, s = car.about, car.mid, along(car.head)
		local stop, round = about.stop, mid and mid.round
		if round and round.way == stop.way and math.abs(round.s - stop.s) < 3 then
			mid.round, round = stop, stop -- (each look finds them anew: it's still that one)
		end
		if (mid and mid.x > 0 and round ~= stop) or car.leaves or besideOf(car.head.way)[1] or not T.facingOf then
			return
		end
		local early = earlyFor(car)
		local over, long, gap = mid ~= nil and mid.x > 0, car.length, stop.from - s - early
		if not over and (gap > 95 or gap < OVER) then
			return
		elseif not over and stop.soon then
			car.mid = { way = car.head.way, x = 0, row = {}, comes = {}, till = stop.to, round = stop }
			return
		end
		local x = if over then mid.x else about.over
		local far = math.max(OVER, 4.5 * x, 0.9 * math.min(car.speed, PAST))
		local till = if over then mid.till else stop.to + 4 + early + far + long
		local stretch = stretchFor(car)
		local free, comes = false, {}
		if stretch then
			local faces, first, last = stretch.faces, stretch.first, stretch.last
			comes, free = comingTo(car, stretch.other, stretch.across, faces[first].off, x, till, 0)
			free = free and till < stretch.limit and x <= (stretch.room[math.clamp(math.ceil(till / 10), first, last)] or 0)
			-- (nobody stands right before it either, and no vehicle that isn't this script's comes)
			for _, leg in car.head.way.cars do
				free = free and not (leg.car ~= stop.car and along(leg) > stop.to and along(leg) - leg.car.length < till + 4 and leg.car.speed < 6)
			end
			if T.others and T.othersOn then
				local i = math.clamp(math.round(stop.s / 10), first, last)
				local at = i * 10 + faces[i].at
				free = free and not T.othersOn(stretch.other, at - till - 10, at - s + long, (till - s) / 15 + 1)
			end
		end
		-- (they take turns: once somebody who comes the other way has stood for it long enough, that one goes before the next one from here does, with all who stand there too)
		local turn = false
		for _, come in if over then {} else comes do
			turn = turn or (not come.gets and come.car.stood > TURN)
		end
		for _, come in if turn then comes else {} do
			come.car.goesTill = if not come.gets and come.car.speed < 2 then T.now + 12 else come.car.goesTill
		end
		turn = false
		for _, come in if over then {} else comes do
			come.first = come.car.goesTill ~= nil and T.now < come.car.goesTill
			turn = turn or come.first
		end
		free = free and not turn
		if over then
			mid.comes = if stretch then comes else mid.comes
		else
			car.mid = { way = car.head.way, x = 0, goes = x, row = {}, comes = comes, till = till, round = stop }
			mid = car.mid
			if free and gap - 4 >= OVER - 2 and gap - 4 < far + 0.35 * car.speed + 6 and car.head == car.tail and not isCrossing(car) then
				shift(car, -OUT * x, math.min(gap - 4, far))
				mid.x = x
			end
		end
		-- (only the first of those who wait has the others stop: for one behind it they'd stand where that first one, if it's longer, needs the room)
		local next = false
		for _, leg in if over then {} else car.head.way.cars do
			local its = leg.car.mid
			next = next or (leg.car ~= car and its ~= nil and its.round ~= nil and its.x == 0 and along(leg) > s and along(leg) < stop.from)
		end
		for _, come in if next then {} else mid.comes do
			local it, own = come.car, come.car.yield
			local away = atOf(come) - s
			if not come.gets and not come.first and not it.gone then
				-- (it stops far enough off for all that go round there, one after another, not only for the nearest: a long one needs more room)
				it.standsFor = it.standsFor or {}
				it.standsFor[car] = { to = car, come = come, at = T.now }
			end
			if not come.gets and not come.first and not it.gone and not (own and T.now - own.at < 0.3 and own.to ~= car and own.lane and math.abs(own.far or 0) <= math.abs(away)) then
				mark(it, car, true)
				own = it.yield
				own.faces, own.passes, own.come, own.far = true, false, come, away
			end
		end
	end
	-- And one that comes the other way, while it isn't out of the way yet.
	local function waitsIn(car, to)
		local one, come = to.to, to.come
		local mid = one.mid
		if one.gone or not mid then
			return nil
		end
		local at, s = atOf(come), along(one.head)
		if mid.x == 0 or not one.side then
			-- (it's only about to: who can't be out of its way stops before all that, if it still can)
			local far = at - mid.till - 4
			return if come.gets or come.same or not mid.goes or far < car.speed ^ 2 / (2 * set.Braking) - 1 then nil else math.max(far, 0)
		elseif isOut(come, mid.x) then
			return nil
		elseif come.same then
			-- (in the lane beside: it stays behind it)
			return if at < s - one.length + 2 then s - one.length - at - 3 + one.speed ^ 2 / (2 * set.Braking * EASE) else nil
		elseif at < s then
			return nil
		end
		-- (one that can't be out of its way and has stopped before all that stays there: it stands a hair nearer than it was told)
		return if come.gets or at < mid.till + 2 then at - s - 4 else math.max(at - mid.till - 4, 0)
	end

	-------------------- What they do --------------------

	-- Whether a car stands right before one that has some way to go yet till it's at its side: it goes on a bit then, or that one never gets there.
	local function isBefore(car)
		local list = car.head.way.cars
		local i = table.find(list, car.head)
		local its = if i then list[i + 1] else nil
		local it = if its then its.car else nil
		if not it or not it.side or it.side.to == 0 or not yields(it) or car.side == nil then
			return false
		end
		local rest = restOf(it, it.yield.inner)
		return rest > 0 and along(car.head) - car.length - along(its) < rest + set.Gap
	end

	local hooks = {}
	-- How fast one with a siren goes where others want to go `want`: FASTER times that, but so that it can still slow down to FASTER times what others go in the
	-- bends ahead of it. (Those ease off for them early; that many times as fast it'd have to brake harder for that than it can.)
	local function faster(car, want)
		local fast, leg, hard = want * FASTER, car.head, 1.8 * set.Braking
		local at = car.odo - WHEELS * car.length
		while leg and leg.from < at + fast * fast / hard do
			local far, speeds = leg.way.far, T.speedsOn(leg.way, car.rush)
			for i = math.clamp(math.ceil((at - leg.from) / leg.way.length * #far), 1, #far), #far, 4 do
				fast = math.min(fast, math.sqrt((speeds[i] * car.scale * FASTER) ^ 2 + hard * math.max(leg.from + far[i] - at, 0)))
			end
			leg = leg.next
		end
		return fast
	end
	-- (faster with a siren, but slowly past a red light; those who make way for a player's: slowly to the side, then they stand)
	function hooks.want(car, want)
		local own, about = car.yield, car.about
		if about and T.now - about.at < 0.6 and not car.siren then
			-- (by one that stands with its lights on: slowly)
			local far = math.max(about.far - (car.odo - about.odo) - 15, 0)
			want = math.min(want, math.sqrt(math.min(PAST, math.max(0.5 * want, 8)) ^ 2 + 2 * set.Braking * EASE * far))
		end
		if car.siren and not (own and own.faces and yields(car)) then
			local fast, leg = faster(car, want), car.head
			while leg and leg.from < car.odo + 150 do
				if leg.from > car.odo and leg.way.first.kind == "Stop" and lightAt(leg.way.first) == true then
					fast = math.min(fast, math.sqrt(SLOWLY ^ 2 + 2 * set.Braking * EASE * math.max(leg.from - car.odo - 4, 0)))
				end
				leg = leg.next
			end
			return if car.passing or (car.mid and car.mid.x > 0) then math.min(fast, PASSING) else fast
		end
		local to = yields(car)
		if to and not to.lane and not isCrossing(car) and not isNew(false) then
			local there = not car.side or car.odo - WHEELS * car.length > car.side.at + 0.8 * car.side.over
			return if there then 0 else math.min(want, CRAWL)
		elseif to and not to.lane and not isCrossing(car) then
			-- (all of it, or a long one's rear is still in the way)
			local there = not car.side or car.side.to == 0 or restOf(car) == 0
			local soon = there or car.odo - WHEELS * car.length > car.side.at + 0.8 * car.side.over
			return if there and not isBefore(car) then 0 else math.min(want, if soon then 2 * CRAWL else ASIDE)
		elseif to and to.lane and to.passes and car.aside and car.side.to ~= 0 then
			-- (down the middle there's more to wait for: they're quick to be at their side)
			local slow = if (to.faces or to.to.mid) and restOf(car, to.inner) > 0 then ASIDE else CRAWL
			return if to.near and (to.faces or letsBy(car, to.to)) and not (isNew(true) and isBefore(car)) then 0 else math.min(want, slow)
		end
		return want
	end
	-- (it's no fault of theirs that they stand; and they don't ask to drive into an intersection meanwhile)
	function hooks.stop(car, lead, gap)
		if car.mid then
			return standsIn(car, lead, gap)
		end
		local to = yields(car)
		if to and not to.lane and not isCrossing(car) then
			car.cause, car.asks = true, T.now + 0.2
		elseif to and to.near then
			car.cause = true
		end
		if not to or not to.faces then
			return nil
		end
		local far = waitsIn(car, to)
		for one, its in car.standsFor or {} do
			local own = nil
			if T.now - its.at > 0.6 or one.gone then
				car.standsFor[one] = nil
			else
				own = waitsIn(car, its)
			end
			far = if own and (not far or own < far) then own else far
		end
		return far
	end

	local listening = false
	local function listen(yes)
		if yes ~= listening then
			listening, T.sirens = yes, yes
			for name, fn in hooks do
				if yes then
					table.insert(on[name], fn)
				else
					T.drop(on[name], fn)
				end
			end
		end
	end

	-- Whom a player's siren warns further on along its road, both ways where there's one lane each way (as keys).
	local function warnedBy(one)
		local list, far = {}, math.clamp((one.speed or 0) * SECONDS, ROUND, 250)
		local way, s, off = nil, nil, nil
		if far > ROUND and T.wayAt then
			way, s, off = T.wayAt(one.at, one.look)
		end
		if way and off < 20 and not way.turn then
			for _, leg in way.cars do
				list[leg.car] = along(leg) > s and along(leg) - leg.car.length < s + far or nil
			end
			-- (and in the other lanes that go its way)
			for _, other in way.row or {} do
				for _, leg in if other ~= way then other.cars else {} do
					local off = if leg.car.at then leg.car.at - one.at else Vector3.zero
					local ahead = off:Dot(one.look)
					list[leg.car] = list[leg.car] or (ahead > 0 and ahead < far and (off - one.look * ahead).Magnitude < ROUND) or nil
				end
			end
			local faces = if T.facingOf and not besideOf(way)[1] then T.facingOf(way) else {}
			local at = faces[s // 10]
			for _, leg in if at then at.way.cars else {} do
				list[leg.car] = along(leg) < at.at and along(leg) > at.at - 1.7 * far or nil -- (both drive toward each other)
			end
		end
		return list
	end

	-- Who's to make way for an AI car's siren: those ahead of it on its way (asks: which lights are to turn green, and for whom; nil: that's not looked at now).
	local function lookFor(one, asks)
		local leg, list, asked = one.tail, {}, {}
		while leg and leg.from < one.odo + AHEAD do
			local node = leg.way.first
			if asks and one.calls and node.kind == "Stop" and leg.from > one.odo - 2 and T.greenFor and lightAt(node) ~= nil then
				asked[node] = one.asked and one.asked[node] or T.now -- (since when)
				table.insert(asks, { node = node, car = one, since = asked[node] })
			end
			for _, its in leg.way.cars do
				local ahead = leg.from + along(its) - one.odo
				local it, to = its.car, its.car.yield
				local by = it.aside and to and to.to == one and ahead > -one.length - 12 -- (it isn't all past that yet)
				-- (of two it makes way for the one that's nearest: the other can't get by before that)
				local other = if not isNew(true) then to and to.at == T.now and to.lane and to.far <= ahead else to and to.to ~= one and T.now - to.at < 0.3
					and (if to.lane then to.far <= ahead or (to.faces and one.yield and one.yield.faces and T.now - one.yield.at < 0.3)
						or (to.passes and to.to.mid ~= nil and to.to.mid.x > 0) -- (that one's just getting by it)
						else not asks)
				if it ~= one and (ahead > 0 or by) and ahead - it.length < AHEAD and not it.siren and not other then
					mark(it, one, true)
					it.first, it.yield.far, it.yield.faces = true, ahead, nil
					local own = it.head == its and not besideOf(leg.way)[1] and not isCrossing(it)
					it.yield.passes = if own then sideOf(it) >= neededFor(it, one) else nil
					table.insert(list, { car = it, ahead = ahead, own = own })
					it.yield.near = nil
				end
			end
			leg = leg.next
		end
		one.asked = if asks then asked else one.asked
		steer(one)
		-- (those it's about to get by stand; not one further on that somebody before it has to follow to get to the side)
		table.sort(list, function(a, b)
			return a.ahead < b.ahead
		end)
		for _, its in list do
			local to = its.car.yield
			if not its.own and not to.parts then
				continue
			end
			if to.passes and its.ahead - its.car.length < 100 then
				one.passing = if its.ahead - its.car.length < 4 then "now" else one.passing or "soon"
			end
			if not letsBy(its.car, one) then
				break
			end
			to.near = its.ahead - its.car.length < 50 and not (one.mid and one.stood > (if one.mid.back then 1 else 5)) -- (it doesn't get on: they do)
		end
	end

	-- Looks for sirens, and who is to make way for them.
	local function look()
		table.clear(sirens)
		table.clear(stops)
		measured = 0
		for _, car in cars do
			local says = if set.Sirens and car.model then car.model:GetAttribute("Siren") else nil
			local its = says == true or (says == "Lights" and set.LightsOnly ~= "Nothing" and isNew(true))
			car.calls = its and isCalling(car)
			-- (one that still rolls is one till it stands; so is one that's just getting by somebody as its siren goes off, or isn't back in its lane yet)
			-- (not one that's over the line to get round one that stands: that has none)
			local over = car.mid ~= nil and car.mid.x > 0 and not car.mid.round
			car.siren = if car.calls or over or ((its or car.passing == "now") and car.speed > 0.5) then true else nil
			car.passing = nil
			car.first = nil
			if car.siren then
				table.insert(sirens, if over then 1 else #sirens + 1, car) -- (those that are in the middle come first)
			elseif car.mid and not car.mid.round then
				car.mid = nil
			end
			-- (hold: a script has it stand, wherever it is)
			if isNew(true) and its and (not car.siren or car.hold) and car.stood > STANDS and car.box then
				local stop = stopOf(car.at, car.box.CFrame.LookVector, car.length, car.kind.width)
				if stop then
					stop.car = car
					table.insert(stops, stop)
				end
			end
		end
		-- (what's known of players' ones: see Signs)
		local theirs = {}
		for model, its in if set.Sirens and T.playerSirens then T.playerSirens() else {} do
			theirs[model] = if its.state == "Siren" or (its.state == "Lights" and set.LightsOnly ~= "Nothing") then its else nil
		end
		for model in stood do
			stood[model] = if theirs[model] then stood[model] else nil
		end
		for model, its in theirs do
			if not model:IsDescendantOf(T.holder) then
				local pivot = model:GetPivot()
				local last = stood[model]
				if not last or (last.at - pivot.Position).Magnitude > 3 then
					last = { at = pivot.Position, since = T.now }
					stood[model] = last
				end
				if T.now - last.since < (if its.state == "Lights" then STANDS else PATIENCE) then
					table.insert(sirens, { model = model, at = pivot.Position, look = if isNew(false) then its.look else pivot.LookVector, speed = its.speed })
				end
				-- (it's parked, or stands in a jam itself; soon: it has only just halted: nobody goes round it yet, but who comes up behind it stops far enough back to be able to)
				local soon = sirens[#sirens] ~= nil and sirens[#sirens].model == model
				if isNew(false) and (not soon or its.speed < 3) then
					local frame, size = model:GetBoundingBox()
					local along_ = math.abs(frame.LookVector:Dot(its.look)) > 0.7
					local stop = stopOf(frame.Position, its.look, if along_ then size.Z else size.X, if along_ then size.X else size.Z)
					if stop then
						stop.soon = soon
						table.insert(stops, stop)
					end
				end
			end
		end

		local asks = {} -- (which lights are to turn green, and for whom)
		for _, one in sirens do
			if one.odo then
				lookFor(one, asks)
			else
				-- (a player's: those round it, but for those behind; and those further on along its road, as far as it comes in a few seconds)
				local newer = isNew(false)
				local warned = if newer then warnedBy(one) else {}
				for _, car in if one.model.Parent then cars else {} do
					local off = if car.at then car.at - one.at else Vector3.zero
					local minds = car.at and (off.Magnitude < ROUND + car.length / 2 or warned[car]) and (math.abs(off.Y) < UP or not newer)
					if minds and not (car.siren and (not newer or (car.mid and car.mid.x > 0))) then
						local from = car.box and car.box.CFrame.LookVector or one.look
						local to = car.yield
						local lets = to and to.at == T.now and to.lane and to.passes -- (it's making way for an AI one already, which gets by it)
						if not lets and (off:Dot(one.look) > -12 or from:Dot(one.look) < 0.5) then
							mark(car, one.model, false)
						end
					end
				end
			end
		end
		-- (the one that has asked longest first: else those on one road, one after another, could keep a light from those on the road across)
		table.sort(asks, function(a, b)
			return a.since < b.since
		end)
		for _, ask in asks do
			T.greenFor(ask.node, ask.car)
		end
		-- (they're no part of the road, nor is who sits in them: how far that goes on is looked for without them)
		if next(theirs) and isNew(false) then
			local besides = { T.holder }
			for model in theirs do
				table.insert(besides, model)
			end
			for _, player in Players:GetPlayers() do
				table.insert(besides, player.Character)
			end
			params.FilterDescendantsInstances = besides
		end
		mind()
		listen(sirens[1] ~= nil or beside[1] ~= nil or stops[1] ~= nil)
	end

	local nextLook, nextSteer, nextAside = 0, math.huge, 0
	table.insert(on.tick, function()
		local looked = T.now >= nextLook
		if looked then
			look()
			nextLook, nextSteer = T.now + 0.25, T.now + 0.1
		elseif T.now >= nextSteer then
			-- (those that are getting by somebody look closer)
			nextSteer = T.now + 0.1
			for _, one in sirens do
				if one.mid and not one.gone then
					one.passing = nil
					lookFor(one)
				end
			end
		end
		if looked or T.now >= nextAside then
			nextAside = T.now + 0.1
			for _, car in if sirens[1] or stops[1] then cars else {} do
				local about = if car.about and T.now - car.about.at < 0.6 then car.about else nil
				if about and about.over then
					goRound(car)
				elseif car.mid and car.mid.round and car.mid.x == 0 then
					car.mid = nil
				end
				local to = yields(car)
				if ((to and (looked or isNew(to.lane))) or (about and about.x ~= 0)) and not car.aside and not car.leaves and not car.side then
					keepAside(car)
				end
			end
			-- (an AI one that stands is behind whoever has got round it)
			for _, stop in stops do
				local list = stop.way.cars
				local i = if stop.car then table.find(list, stop.car.head) else nil
				while i and list[i + 1] and along(list[i + 1]) > along(list[i]) do
					list[i], list[i + 1] = list[i + 1], list[i]
					i += 1
				end
			end
		end
		-- (one that has got by another is before it from now on, for those behind as well)
		for _, one in sirens do
			local list = if one.odo and not one.gone and (one.passing or one.mid) then one.head.way.cars else {}
			local i = table.find(list, one.head) or 0
			while i > 1 and along(list[i - 1]) < along(one.head) do
				list[i - 1], list[i] = list[i], list[i - 1]
				i -= 1
			end
		end
		for i = #beside, 1, -1 do
			local car = beside[i]
			if car.gone then
				table.remove(beside, i)
			elseif car.mid and car.mid.x > 0 then
				keepMiddle(car)
			else
				keepAside(car)
			end
		end
	end)
	table.insert(on.changed, function(name)
		if name == "Sirens" then
			nextLook = 0
		end
	end)
	T.yields = yields
	-- (T.isTaken) Whether one with a siren is over in a lane, between that and its own, where a car of that length would be with its front `at` studs along it.
	function T.isTaken(way, at, long)
		for _, one in sirens do
			local mid = one.mid
			if mid and mid.lane and mid.lane.way == way and (mid.x > 0 or mid.goes) then
				local s = along(one.head)
				local i = T.pointAt(mid.way, s)
				local front = (mid.lane.at[i] or -1e4) + s - mid.way.far[i]
				if at > front - one.length - 40 and at - long < front + 60 then
					return true
				end
			end
		end
		return false
	end
	-- (T.inLane) Whether a car is in the middle of its lane, all of it: a call of one with a siren may be over then (see Calls).
	function T.inLane(car)
		return not (car.side or car.leaves)
	end
	-- (T.getsBy) Whether others can get by a car that stands s studs along a way. (So far: over the lane beside, where they change lanes.)
	function T.getsBy(way, s, car)
		local i = 1
		while way.far[i + 1] and way.far[i] < s do
			i += 1
		end
		for _, one in if set.LaneChanges ~= "Never" then besideOf(way) else {} do
			if one.till[i] and one.till[i] > s + 60 and s > car.length + 60 then
				return true
			end
		end
		return false
	end
end
]==],
}
