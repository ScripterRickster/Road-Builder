--[[
	DriverBikes: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Bikes: SOURCE is what it says.
]]

return {
	NAME = "Bikes",
	SOURCE = [==[
-- Bikes go first: at traffic lights of Road Builder's with bike signals, no car drives over the line of a bike lane through the intersection while a player rides
-- there.
-- A part of the script it's in, which starts it: T is what they all share.
--
-- WHO RIDES THERE: a player in the bike lane, as the road runs there, or straight on from it over the intersection, on the move the way it goes. From where bikes stop
-- till they're past the place where the car's way crosses theirs; before that only while the bikes' light is green (attribute Go of the Attachment there, set by
-- the script in the lights), or has just turned yellow and they come too fast to stop: once they could be at that place before the car is off it, as fast as they
-- go and a bit. Who stands at a red light holds nobody.
-- WHAT CARS DO: one whose way crosses there stands a little before the line, if it can still stop; who's on it already drives on. Where it'd stand in the way of
-- others (as before the bike lane on the far side, turning across), or turns at a red light, it waits at its stop line instead, till it gets over in one go; and
-- if there's no such moment all the time it's green, it's the last to go as its light changes: the others stay red till it's through (see isTurning in LightScript).
-- While nobody rides at such lights nothing of this is in the way of anything: its functions are in use only as long as somebody does.
return function(T)
	local Players = game:GetService("Players")
	local set, on, spotAt, lightAt = T.set, T.on, T.spotAt, T.lightAt
	local WHEELS, EASE, LEVEL = T.WHEELS, T.EASE, T.LEVEL
	-- How often it looks for lights with bike signals, and at who rides there (seconds)
	local SEARCH, LOOK = 5, 0.1
	-- From how far before where they stop on they're looked for, and how far apart the points are that their way there is kept as (studs)
	local FAR, PACE = 280, 5
	-- How fast a bike gets that has just started, and how much faster one may get soon that has gone about as fast for STEADY seconds; from how fast on no car that
	-- turns catches up with it (studs a second)
	local FAST, MORE, STEADY, BRISK = 20, 2.5, 1.2, 13
	-- How long after a car is off its line one may be there at the soonest, and how soon one may be there that a car right before the line waits for in any case (seconds)
	local AFTER, NEAR = 0.7, 2.3
	-- How far before the line a car stands, how far a bike reaches from the middle of who's on it, with some room (studs), and how hard cars brake for one at
	-- the most (times Braking)
	local STAND, REACH, HARD = 1.5, 3, 2.2
	-- Who has stood in there for so long rides no more; who waits at the line has so long to start once it's green; a car that waited for bikes may still go for
	-- so long after its light has changed, and one that has waited through all of a green has so long (seconds); and how hard one brakes who means to stop at a
	-- yellow light (studs a second, every second)
	local STOOD, STARTS, LAST, TURN, GENTLY = 2, 2.5, 1.4, 11, 8
	local TIRED = 15 -- how long a car stands before the line only because it couldn't get off it again, till those on foot let it by; or it goes on, if it isn't for them (seconds)

	local function flat(v)
		return Vector3.new(v.X, 0, v.Z)
	end

	-------------------- Where cars cross a bike lane's line --------------------

	-- Where cars stop before intersections.
	local stops = {}
	for _, node in T.nodes do
		if node.kind == "Stop" and not node.inst:GetAttribute("Crossing") then
			table.insert(stops, node)
		end
	end
	-- The sets of lights cars go by, by their model: { model, nodes (the stops that go by them), pivot, at, reach (where they are, and how far round there
	-- somebody may ride), lanes (those of bikes) = { { place (the Attachment where its bikes stop), at, look, right, half (of its width), path (how they come there: see
	-- comesBy), far (how far over there cars cross it), riders = { { u (how far past `at`), v (how fast), top (how fast soon, maybe), counts, late (whether it may yet ride
	-- on at yellow) } }, go (whether its light is green), since (when that began or was over), seen } }, ready }.
	local sets, equipped = {}, {} -- (equipped: a list of those with bike lanes)
	local crosses = {} -- (where each way through one of those intersections crosses such a line: lists of what crossing returns)

	-- Where a way is s studs along it, or on the one before or after it.
	local function pathAt(way, s)
		local other = if s < 0 then way.froms[1] elseif s > way.length then way.nexts[1] else nil
		local along = if not other then math.clamp(s, 0, way.length) elseif s < 0 then math.max(other.length + s, 0) else math.min(s - way.length, other.length)
		return (spotAt(other or way, along))
	end

	-- Whether a car of a size may stand with its front `stand` studs along a way: past the stop line, and in the way of none of those who come from the same
	-- road, or from across: they have green when it has.
	local function mayStand(way, stand, size)
		for _, gate in way.gates do
			for _, meet in gate.meets do
				local first, along = meet.first[size], math.abs(meet.twin.way.first.look:Dot(way.first.look)) > 0.7
				if first and along and meet.row ~= "start" and first < stand and meet.last[size] > stand - T.sizes[size].length then
					return false
				end
			end
		end
		return stand > 1
	end

	-- Where a way crosses the line of a bike lane, for the cars of each size: { lane, from, to (how far its front has come as it gets onto the line, and as its rear
	-- is off it), low, high (from where to where along the line it's in the way of bikes), first (how far on along it, as it gets onto it), clear (see mayStand) };
	-- nil: it doesn't.
	local function crossing(lane, way)
		local before, at = nil, nil
		for i, p in way.at do
			local off = p - lane.at
			local x = off:Dot(lane.right)
			at = at or (if before and before * x <= 0 and off:Dot(lane.look) > 0 and math.abs(off.Y) < LEVEL then way.far[i] else nil)
			before = x
		end
		if not at then
			return nil
		end
		local c, half = { lane = lane, from = {}, to = {}, low = {}, high = {}, first = {}, clear = {} }, lane.half + 0.5
		for size, box in T.sizes do
			local long, wide = box.length, box.width / 2
			for front = math.max(at - 30, 0), at + long + 30 do
				local a, b = pathAt(way, front - WHEELS * long), pathAt(way, front - (1 - WHEELS) * long)
				local ahead, mid = flat(a - b), (a + b) / 2 - lane.at
				ahead = if ahead.Magnitude > 0.1 then ahead.Unit else flat(way.first.look).Unit
				local dx, du = ahead:Dot(lane.right), ahead:Dot(lane.look)
				for _, hand in { -1, 1 } do
					-- (which piece of each of its sides is on the line)
					local x, u = mid:Dot(lane.right) + hand * wide * du, mid:Dot(lane.look) - hand * wide * dx
					local lo, hi = -long / 2, long / 2
					if math.abs(dx) > 1e-3 then
						local p, q = (-half - x) / dx, (half - x) / dx
						lo, hi = math.max(lo, math.min(p, q)), math.min(hi, math.max(p, q))
					elseif math.abs(x) > half then
						lo = hi
					end
					if lo < hi then
						c.from[size], c.to[size] = c.from[size] or front, front
						c.low[size] = math.min(c.low[size] or math.huge, u + lo * du, u + hi * du)
						c.high[size] = math.max(c.high[size] or -math.huge, u + lo * du, u + hi * du)
						c.first[size] = if front < c.from[size] + 4 then c.high[size] else c.first[size]
					end
				end
			end
			c.clear[size] = c.from[size] ~= nil and mayStand(way, c.from[size] - STAND, size)
		end
		return if next(c.from) then c else nil
	end

	-- How bikes come to where a lane of theirs ends at lights: { at, look (which way one rides there, level) }: points PACE studs apart, back from there. As far beside
	-- the cars' lane next to it as it is at the lights, round bends, up and down hill, and on along what that lane comes from; beside one that leads away, where no
	-- cars come in; or else straight back.
	local function comesBy(one, lane)
		local way, away, side, on, least = nil, false, 0, 0, 80
		local function try(its, end_, look, leads)
			local off = lane.at - end_.at
			local x = off:Dot(lane.right)
			if look:Dot(lane.look) > 0.85 and math.abs(x) < least and math.abs(off:Dot(lane.look)) < 40 and math.abs(off.Y) < LEVEL then
				way, away, side, on, least = its, leads, x, off:Dot(lane.look), math.abs(x)
			end
		end
		for _, node in one.nodes do
			for _, its in T.byEnd[node] or {} do
				try(its, node, node.look, false)
			end
		end
		for _, node in if way then {} else one.nodes do
			for _, turn in T.byStart[node] or {} do
				for _, its in if turn.turn then turn.nexts else {} do
					try(its, its.first, -its.first.look, true)
				end
			end
		end
		-- (which way a way goes at its point i, level; and which of those it comes from, or leads to, goes on as it does)
		local function heading(its, i)
			local h = its.heading[math.clamp(i, 1, #its.at)]
			return Vector3.new(math.sin(h), 0, math.cos(h))
		end
		local function further(its)
			local best, most = nil, 0.5
			for _, other in if away then its.nexts else its.froms do
				local n = #other.at
				local same = if away then heading(its, #its.at):Dot(heading(other, 8)) else heading(its, 1):Dot(heading(other, n - 7))
				same -= if other.turn then 0.3 else 0
				if (other.turn == nil or other.turn == "Straight") and same > most then
					best, most = other, same
				end
			end
			return best
		end
		local path = { at = {}, look = {}, lo = lane.at, hi = lane.at }
		local s = if not way then 0 elseif away then -on else way.length + on
		for i = 1, FAR // PACE + 1 do
			local p, look
			if way then
				local beyond = if away then s - way.length else -s
				local other = if beyond > 0 then further(way) else nil
				while other do
					s = if away then beyond else other.length - beyond
					way = other
					beyond = if away then s - way.length else -s
					other = if beyond > 0 then further(way) else nil
				end
				local far = math.clamp(s, 0, way.length)
				local a, b = spotAt(way, math.max(far - 1, 0)), spotAt(way, math.min(far + 1, way.length))
				look = if flat(b - a).Magnitude > 0.1 then flat(b - a).Unit else heading(way, 1)
				p = spotAt(way, far) + look * (s - far)
				look = if away then -look else look
				p += Vector3.new(-look.Z, 0, look.X) * side
				s += if away then PACE else -PACE
			else
				look, p = lane.look, lane.at - lane.slope * ((i - 1) * PACE)
			end
			path.at[i], path.look[i], path.lo, path.hi = p, look, path.lo:Min(p), path.hi:Max(p)
		end
		return path
	end

	-- Works that out for a set of lights (over some frames, if it takes long), once somebody comes near.
	local function prepare(one)
		one.ready = true
		for _, lane in one.lanes do
			lane.path = lane.path or comesBy(one, lane)
		end
		task.spawn(function()
			local found = {}
			for _, node in one.nodes do
				for _, way in T.byStart[node] or {} do
					T.rest()
					found[way] = {}
					for _, lane in if way.turn then one.lanes else {} do
						local c = crossing(lane, way)
						table.insert(found[way], c)
						for _, high in if c then c.high else {} do
							lane.far = math.max(lane.far, high + REACH)
						end
					end
				end
			end
			for way, list in if sets[one.model] == one and one.ready then found else {} do
				crosses[way] = if list[1] then list else nil
			end
		end)
	end

	-- What's to be known of a set of lights that `nodes` go by; without bike signals: no lanes.
	local function read(model, nodes)
		local one = { model = model, nodes = nodes, pivot = model:GetPivot().Position, at = Vector3.zero, reach = 0, lanes = {}, ready = false }
		local boxes = model:FindFirstChild("DetectionParts")
		for _, d in if boxes then boxes:GetDescendants() else {} do
			local look = if d:IsA("Attachment") and d:GetAttribute("Bike") then flat(d.WorldCFrame.LookVector) else Vector3.zero
			if look.Magnitude > 0.1 then
				look = look.Unit
				table.insert(one.lanes, {
					place = d, at = d.WorldPosition, look = look, right = Vector3.new(-look.Z, 0, look.X), slope = d.WorldCFrame.LookVector,
					half = (tonumber(d:GetAttribute("Width")) or 5) / 2, far = 0, riders = {}, go = false, since = -math.huge, seen = -math.huge,
				})
				one.at += d.WorldPosition
			end
		end
		one.at /= math.max(#one.lanes, 1)
		for _, lane in one.lanes do
			one.reach = math.max(one.reach, (lane.at - one.at).Magnitude + FAR)
		end
		return one
	end
	-- Looks for them: by the stops that the lights' own scripts hold (see LightScript).
	local function search()
		local all, found = shared.RoadBuilderLights, {}
		for _, node in if all and all.by then stops else {} do
			local control = all.by[node.inst]
			local model = if control and control.Enabled and control:IsDescendantOf(workspace) then control.Parent else nil
			if model then
				found[model] = found[model] or {}
				table.insert(found[model], node)
			end
		end
		for model, one in sets do
			if not found[model] or #found[model] ~= #one.nodes or (model:GetPivot().Position - one.pivot).Magnitude > 0.5 then
				sets[model] = nil
				for _, node in one.nodes do
					for _, way in T.byStart[node] or {} do
						crosses[way] = nil
					end
				end
			end
		end
		equipped = {}
		for model, nodes in found do
			sets[model] = sets[model] or read(model, nodes)
			table.insert(equipped, if sets[model].lanes[1] then sets[model] else nil)
		end
	end

	-------------------- Who rides there --------------------

	-- Where each player has been for the last half second ({ time, at }), how fast that was, when they last rode along a lane, and which, and since when they've gone
	-- about as fast as `pace`: { was, v, moved, lane, pace, even }.
	-- (Players move in steps, as they're heard of: over a shorter time than that, it'd be too fast now and too slow then.)
	local known = {}
	-- Where `at` is along a bike lane: how far past where its bikes stop (less than 0: before that, along the road), and which way one rides there; nil: it isn't in it.
	local function along(lane, at)
		local off = at - lane.at
		local u, path = off:Dot(lane.look), lane.path
		if u > 0 and u < lane.far and math.abs(off:Dot(lane.right)) < lane.half + 2 and math.abs(off.Y) < LEVEL then
			return u, lane.look
		end
		local near = lane.half + 0.5
		if not path or at.X < path.lo.X - near or at.X > path.hi.X + near or at.Z < path.lo.Z - near or at.Z > path.hi.Z + near then
			return nil, nil
		end
		local best, least = nil, (PACE / 2 + 0.5) ^ 2 + near ^ 2
		for i, p in path.at do
			local dx, dz = at.X - p.X, at.Z - p.Z
			local d = dx * dx + dz * dz
			if d < least and math.abs(at.Y - p.Y) < LEVEL then
				best, least = i, d
			end
		end
		if not best then
			return nil, nil
		end
		local p, look = path.at[best], path.look[best]
		local dx, dz = at.X - p.X, at.Z - p.Z
		u = dx * look.X + dz * look.Z - (best - 1) * PACE
		return if u <= 0 and math.abs(dz * look.X - dx * look.Z) < near then u else nil, look
	end
	-- Puts a player among the riders of the lanes of a set of lights whose line they're on; returns whether they're on any.
	local function ride(one, who, at)
		local any = false
		for _, lane in one.lanes do
			local u, look = along(lane, at)
			if u then
				local green = lane.place:GetAttribute("Go") == true
				if green ~= lane.go or T.now - lane.seen > 1 then
					lane.since = if T.now - lane.seen > 1 then -math.huge else T.now
				end
				lane.go, lane.seen = green, T.now
				local v = who.v:Dot(look)
				local moves = v > 2 and v > 0.7 * who.v.Magnitude
				if moves then
					who.moved, who.lane = T.now, lane
				end
				local counts, late = nil, false
				if u >= 0 then
					counts = who.lane == lane and T.now - who.moved < STOOD
				elseif green then
					counts = moves or (u > -10 and T.now - lane.since < STARTS)
				else -- (while it's yellow, who comes so fast that they may well ride on; late: or could be over the line before it's red)
					local left = (tonumber(one.model:GetAttribute("YellowTime")) or 3) + 0.5 - (T.now - lane.since)
					counts = moves and left > 0 and -u < v * v / (2 * GENTLY) + REACH
					late = moves and -u < v * left
				end
				table.insert(lane.riders, {
					u = u, v = math.max(v, 0), top = if moves and T.now - who.even > STEADY then v + MORE else math.max(v + MORE, FAST), counts = counts, late = late,
				})
				any = true
			end
		end
		return any
	end

	-------------------- What cars do --------------------

	-- How long a car takes for the next `far` studs, on a way, if nothing holds it up.
	local function timeFor(car, way, far)
		local gain, speed = set.Acceleration * car.push, car.speed
		far = math.max(far, 0)
		local fast = math.max(math.min(way.slowest * math.min(car.pace, 1), math.sqrt(speed * speed + 2 * gain * far)), 1)
		return far / fast + (fast - math.min(speed, fast)) ^ 2 / (2 * gain * fast)
	end
	-- Whether somebody rides where a car's way crosses theirs, which it gets to in `soon` seconds, and is off again in `off`. near: whoever may be there within NEAR
	-- seconds counts. (Behind one who rides on briskly it drives in as soon as they're past where it gets onto the line. A long one, which takes its time, also minds
	-- those who may yet ride on at yellow.)
	local function isRidden(c, size, soon, off, near)
		local low, long = c.low[size] - REACH, T.sizes[size].length > T.LONG
		off = (if near then math.max(off, NEAR) else off) + AFTER
		for _, r in c.lane.riders do
			local high = (if r.v > BRISK then c.first[size] else c.high[size]) + REACH
			if (r.counts or (long and r.late)) and r.u < high and (high - r.u) / math.max(r.v, 3) > soon and (low - r.u) / r.top < off then
				return true
			end
		end
		return false
	end

	-- The cars that have waited for bikes and are to turn yet, or are turning: { leg, node (their stop line's), over (how far the front of one has to come till all of it is
	-- off the bikes' lines), till (when it's through, if it's off as soon as it last was free to go) }. The lights wait for them before others get green.
	local turners = {}
	local function turns(car, leg)
		local over = 0
		for _, c in crosses[leg.way] or {} do
			over = math.max(over, c.to[car.size] or 0)
		end
		turners[car] = { leg = leg, node = leg.way.first, over = over, till = T.now + timeFor(car, leg.way, leg.from + over - car.odo) + 1.5 }
	end

	-- Whether a car is on such a line, that begins `place` studs before its front, or can't stop before it any more.
	local function isOver(car, place)
		return place <= 0.2 or (car.speed >= 2.5 and car.speed * car.speed > 2 * HARD * set.Braking * math.max(place - 1, 0))
	end
	-- (T.onBikes) Whether it is, and would stand there if it had to stop `far` studs on, or has waited before it for so long: nobody steps out before it then, till
	-- it's off again (see People).
	local function onLine(car, far)
		local size, leg = car.size, car.tail
		while leg and leg.from < car.odo + far do
			for _, c in crosses[leg.way] or {} do
				local place = if c.from[size] then leg.from + c.from[size] - car.odo else math.huge
				if place < far and far < leg.from + c.to[size] - car.odo and (if isOver(car, place) then car.stood < TIRED else leg.tired == c) then
					return true
				end
			end
			leg = leg.next
		end
		return false
	end

	-- How far on a car may drive (see T.on.stop; far: how far it may by all else): up to such a line, while somebody rides there; or if it'd have to stand on it, for
	-- people on the crosswalk after it, say, as somebody may come there any time: but not for ever, as those may go by who stands right before what it waits for; and
	-- not for a gate it hasn't taken yet, as it only asks for that from near.
	local function stop(car, _, _, far)
		local size, speed, leg, least = car.size, car.speed, car.head, nil
		far = if far + T.LINE + 0.01 < car.open - car.odo then far else math.huge
		local ahead = car.odo + speed * speed / (2 * set.Braking * EASE * car.push) + speed + 12
		while leg and leg.from < ahead do
			for _, c in crosses[leg.way] or {} do
				local place = if c.from[size] then leg.from + c.from[size] - car.odo else 0
				if not isOver(car, place) then
					local past = leg.from + c.to[size] - car.odo
					local stands = far > place - STAND and far < past
					-- (tired: it has stood right there for so long; at its red light, say, doesn't count)
					leg.tired = if stands and place < STAND + 1 and car.stood > TIRED then c else leg.tired
					if (stands and (leg.tired ~= c or far == car.walks)) -- (walks: how far it may for those on foot. Nobody else steps out, so they're soon gone)
						or isRidden(c, size, timeFor(car, leg.way, place), timeFor(car, leg.way, past), c.clear[size] and not car.siren) then
						least = math.min(least or math.huge, math.max(place - STAND, 0))
						car.cause = true
						if leg.from < car.odo and leg.way.first.kind == "Stop" then -- (it's over its stop line)
							turns(car, leg)
						end
					end
				end
			end
			leg = leg.next
		end
		return least
	end

	-- Whether a car gets its turn for sure once its light changes: it stands at its stop line for bikes, and has since it's green, or did so as its light changed the last
	-- time, too (and had to again since then, just now, or before others came by).
	local function isDue(car, own)
		return car.speed < 0.5 and ((own.missed and T.now - own.at < 6) or (T.now - own.at < 0.3 and own.at - own.since > 2 and own.since - (car.red or -math.huge) < 4))
	end
	-- Whether a car has to wait at its stop line for bikes (see mayPass in Rules).
	local function wait(car, leg, gate)
		local size, green, own = car.size, lightAt(gate.node) == false, if car.bikes and car.bikes.gate == gate then car.bikes else nil
		if green and own then
			own.till = nil
		end
		for _, c in crosses[leg.way] or {} do
			if c.from[size] and c.lane.riders[1] and not (green and c.clear[size]) then
				local soon, off = timeFor(car, leg.way, leg.from + c.from[size] - car.odo), timeFor(car, leg.way, leg.from + c.to[size] - car.odo)
				if isRidden(c, size, soon - 0.1, off + 0.1, false) then
					car.bikes = {
						gate = gate, at = T.now, since = if own and T.now - own.at < 1 then own.since else T.now,
						till = if own then own.till else nil, long = own and own.long, missed = own and own.missed, -- (see last)
					}
					car.cause = true
					if green and isDue(car, car.bikes) then -- (the lights are to know that before they change)
						turns(car, leg)
					end
					return true
				end
			end
		end
		return false
	end
	-- Whether a car may still drive in though its light has changed: it has stood there for bikes till now (see drive in Drive). That's for a moment only; but if it's due
	-- (see isDue), till it's through, as long as nobody else has green: the lights wait for it.
	local function last(car, gate, leg)
		local own = car.bikes
		if not own or own.gate ~= gate then
			return false
		elseif not own.till then
			local stood = T.now - own.at < 0.3 and own.at - own.since > 2 and car.speed < 0.5
			own.long = isDue(car, own)
			own.till = T.now + (if own.long then TURN elseif stood then LAST else 0)
			own.missed = own.missed or stood
			if own.long then
				turns(car, leg)
			end
		end
		if T.now >= own.till then
			return false
		elseif own.long then
			for _, one in sets do
				for _, node in if table.find(one.nodes, gate.node) then one.nodes else {} do
					if lightAt(node) == false then
						return false
					end
				end
			end
			if T.now - own.at < 0.3 then
				turns(car, leg)
			end
		end
		return true
	end

	-------------------- At work --------------------

	local listening = false
	local function listen(yes)
		if yes ~= listening then
			listening = yes
			T.bikesWait, T.bikesLast, T.onBikes = if yes then wait else nil, if yes then last else nil, if yes then onLine else nil
			if yes then
				table.insert(on.stop, stop)
			else
				T.drop(on.stop, stop)
			end
		end
	end
	-- Tells the lights who's still turning (see isTurning in LightScript).
	local function tellLights()
		local all = shared.RoadBuilderLights
		for car, turn in turners do
			local waits = car.odo <= turn.leg.from
			if car.gone or not all or T.now > turn.till or car.odo > turn.leg.from + turn.over or (waits and not listening) then
				turners[car] = nil
			else
				all.turning = all.turning or {}
				all.turning[turn.node.inst] = os.clock()
			end
		end
	end
	local nextSearch, nextLook = 0, 0
	table.insert(on.tick, function()
		if T.now < nextLook then
			return
		end
		nextLook = T.now + LOOK
		if T.now >= nextSearch then
			nextSearch = T.now + SEARCH
			search()
		end
		local now, any = {}, false
		for _, one in equipped do
			for _, lane in one.lanes do
				table.clear(lane.riders)
			end
		end
		for _, player in if equipped[1] and set.StopForPlayers then Players:GetPlayers() else {} do
			local body = player.Character and player.Character.PrimaryPart
			if body then
				local at, who = body.Position, known[player] or { was = {}, v = Vector3.zero, moved = -math.huge, lane = nil, pace = 0, even = T.now }
				table.insert(who.was, { time = T.now, at = at })
				while T.now - who.was[1].time > 0.55 do
					table.remove(who.was, 1)
				end
				local v = flat(at - who.was[1].at) / math.max(T.now - who.was[1].time, 0.1)
				who.v = if v.Magnitude < 200 then v else Vector3.zero -- (or else they've been put elsewhere)
				if math.abs(who.v.Magnitude - who.pace) > 1.5 + 0.15 * who.pace then
					who.pace, who.even = who.v.Magnitude, T.now
				end
				now[player] = who
				for _, one in equipped do
					if (at - one.at).Magnitude < one.reach then
						if not one.ready then
							prepare(one)
						end
						any = ride(one, who, at) or any
					end
				end
			end
		end
		known = now
		listen(any)
		if next(turners) then
			tellLights()
		end
	end)
	table.insert(on.meets, function() -- (the cars are of other sizes now)
		table.clear(crosses)
		for _, one in sets do
			one.ready = false
		end
	end)
end
]==],
}
