--[[
	RunRules: A part of the script that runs trains (see TrainScript, whose header says what the parts share), a ModuleScript in that named Rules: SOURCE is
	what it says.
]]

return {
	NAME = "Rules",
	SOURCE = [==[
-- Who may go: a train sets off only when all the track up to the next place where it can wait, and that place, are free. Places are the tracks at a
-- line's ends, each side of a passing loop (each way has its own) and, on tracks with one way, one after another; each as long as the train and ROOM
-- more, clear of where another track comes too near (With). A line has one train fewer than places. (Tried in files\v2_lab\dispatch_sim.py.)
-- A part of the script it's in, which starts it: T is what they all share.
--
-- A PLACE of a line: { line, number, from, to (how far round: a train stands there with its front at `to`), turn (it turns there: how far round the end of
-- the track is), open (the track goes on there), jump (it goes from there to the beginning of the other track), on ({ piece, from, to }: which track that
-- is), hits (the places of other lines that are the same track), passes (those that lie on the way from there to the next one) }.
return function(T)
	local ROOM, APART, BUFFER = T.ROOM, T.APART, T.BUFFER

	-- Which stretches of which pieces lie from a to b round a line: a list of { piece, from, to }.
	local function trackOn(line, a, b)
		local list = {}
		for lap = 0, if b > line.length then 1 else 0 do
			local off = lap * line.length
			for _, leg in line.legs do
				local first, last = math.max(a, leg.begin + off) - off - leg.from, math.min(b, leg.to + off) - off - leg.from
				if last - first > 0.01 then
					table.insert(list, {
						piece = leg.piece, from = if leg.way > 0 then first else leg.piece.length - last, to = if leg.way > 0 then last else leg.piece.length - first,
					})
				end
			end
		end
		return list
	end
	-- Where the front of a train is to stand at a stop of its line: its middle at the platform's, or its front at the far end if it's longer. (how far round;
	-- and where the platform's middle is)
	function T.markOf(halt, long)
		local leg, stop = halt.leg, halt.stop
		local at = leg.from + (if leg.way > 0 then halt.s else leg.piece.length - halt.s)
		return at + (if halt.platform then math.min(long / 2, (stop.to - stop.from) / 2) else long / 2), at
	end
	-- Whether two such lists have track in common, or lie too near one another somewhere.
	local function meet(some, others)
		for _, a in some do
			for _, b in others do
				if a.piece == b.piece and a.from < b.to and b.from < a.to then
					return true
				end
				for _, w in a.piece.with do
					if w.piece == b.piece and a.from < w.to and w.from < a.to and b.from < w.last and w.first < b.to then
						return true
					end
				end
			end
		end
		return false
	end

	-- Where trains `long` studs long can wait on a line, in the order they come to them: on its free stretches, and where it turns.
	function T.placesOn(line, long)
		local free = line.free
		local round = line.loop and #free == 1 and free[1][2] - free[1][1] > line.length - 1
		local places = {}
		local function add(to, more)
			local place = { line = line, from = to - long - ROOM, to = to, hits = {}, on = trackOn(line, math.max(to - long, 0), to) }
			if to < long then -- (over where the round begins)
				table.move(trackOn(line, line.length + to - long, line.length), 1, 9, #place.on + 1, place.on)
			end
			for name, value in more or {} do
				place[name] = value
			end
			table.insert(places, place)
		end
		for _, one in free do
			local a, b = one[1], one[2]
			local jump = false
			for _, at in line.jumps do
				jump = jump or math.abs(at - b) < 0.5
			end
			b -= if jump then BUFFER else 0
			local size = b - a
			local n = if round then math.floor(size / (long + APART)) else math.max(math.floor((size + APART) / (long + APART)), if size >= long + ROOM then 1 else 0)
			for k = 1, n do
				local to = b - (n - k) * size / n
				add(if to > line.length then to - line.length else to, if jump and k == n then { jump = true } else nil)
			end
		end
		-- (and where it turns: as far on as it may; or at the last stop's mark, if that's there. With one stop alone it'd turn at that both times and never drive
		-- anywhere: it goes on to the end of the track then, unless that's right behind)
		local far = long / 2
		for _, halt in line.halts do
			far = if halt.stop.id ~= line.halts[1].stop.id then 500 else far
		end
		for _, turn in line.turning do
			local to, best = turn.last, 0
			for _, halt in if T.set.StopAtStations or turn.stop then line.halts else {} do
				local mark = if halt.leg.to == turn.at then T.markOf(halt, long) else 0
				if mark > best then
					best = mark
					if turn.stop then
						to = math.clamp(mark, math.min(turn.clear + long, turn.last), turn.last)
					elseif mark <= turn.last and mark - long >= turn.clear and turn.at - mark < far then
						to = mark
					end
				end
			end
			if to - long >= turn.clear then
				add(to, { turn = turn.at, open = turn.open or nil })
			end
		end
		table.sort(places, function(a, b)
			return a.to < b.to
		end)
		for i, place in places do
			place.number = i
		end
		return places
	end

	-------------------- What's taken --------------------

	local blocked = {} -- ({ piece, from, to, till, who }: see T.block)
	-- For a second, that's taken by who: a train that isn't ours, something left on the track.
	function T.block(piece, from, to, who)
		for _, one in blocked do
			if one.piece == piece and one.who == who then
				one.from, one.to, one.till = from, to, T.now + 1
				return
			end
		end
		table.insert(blocked, { piece = piece, from = from, to = to, who = who, till = T.now + 1 })
	end

	-- What of the piece of one of its legs a train has: from its rear to as far as it may come; nil: nothing.
	local function heldOn(train, leg)
		local a, b = math.max(train.odo - train.length - 1, leg.from) - leg.from, math.min(train.clear, leg.to) - leg.from
		if b <= a then
			return nil
		end
		return if leg.way > 0 then a else leg.piece.length - b, if leg.way > 0 then b else leg.piece.length - a
	end
	-- Who has some of a piece, from .. to along it (but: a train that doesn't count): a train; true: something that isn't ours; nil: nobody.
	function T.taken(piece, from, to, but)
		for _, train in T.trains do
			for _, leg in if train ~= but then train.legs else {} do
				if leg.piece == piece then
					local a, b = heldOn(train, leg)
					if a and a < to and from < b then
						return train
					end
				end
				for _, w in piece.with do
					if w.piece == leg.piece and from < w.to and w.from < to then
						local a, b = heldOn(train, leg)
						if a and a < w.last and w.first < b then
							return train
						end
					end
				end
			end
		end
		for i = #blocked, 1, -1 do
			local one = blocked[i]
			if T.now > one.till then
				table.remove(blocked, i)
			elseif one.piece == piece and one.from < to and from < one.to then
				return true
			end
		end
		return nil
	end
	local function takenOn(track, but)
		for _, one in track do
			local who = T.taken(one.piece, one.from, one.to, but)
			if who then
				return who
			end
		end
		return nil
	end

	-- The place after how far round `x`, and how far on that is; nil: it has to turn first, or go over to the other track.
	local function placeAfter(line, x)
		local best, far = nil, math.huge
		for _, place in line.places do
			local on = (place.to - x) % line.length
			on = if on < 0.5 then on + line.length else on
			if on < far then
				best, far = place, on
			end
		end
		for _, list in { line.turns, line.jumps } do
			for _, at in list do
				if (at - x) % line.length < far then
					return nil
				end
			end
		end
		return best, far
	end
	local function placeNext(place)
		return place.line.places[place.number % #place.line.places + 1]
	end

	-------------------- Lines that share track --------------------

	-- Which places of different lines are the same track, and which lines share any: there a train is let go only if everybody can still get on. Those fill
	-- what they share together: group: { most: one fewer than there are places that aren't the same track, count (how many trains they have: see Lines) }.
	function T.group()
		for i, a in T.lines do
			a.group = { a }
			for k = 1, i - 1 do
				local b = T.lines[k]
				if meet(trackOn(a, 0, a.length), trackOn(b, 0, b.length)) then
					a.shares, b.shares = true, true
					if a.group ~= b.group then
						local old = a.group
						for _, line in old do
							table.insert(b.group, line)
							line.group = b.group
						end
					end
					for _, p in a.places do
						for _, q in b.places do
							if meet(p.on, q.on) then
								p.hits[q], q.hits[p] = true, true
							end
						end
					end
				end
			end
		end
		for _, line in T.lines do
			local group, counted = line.group, {}
			for _, one in if group.most then {} else T.lines do
				for _, place in if one.group == group then one.places else {} do
					local new = true
					for other in place.hits do
						new = new and not counted[other]
					end
					counted[place] = new or nil
				end
			end
			if not group.most then
				group.most, group.count = -1, 0
				for place in counted do
					group.most += if place.open then 0 else 1
				end
				group.most = math.max(group.most, 1)
			end
		end
		for _, a in T.lines do
			for _, p in a.places do
				local to = a.places[p.number % #a.places + 1]
				local from = (if p.turn then 2 * p.turn - p.to + a.long elseif p.jump then p.to + BUFFER + a.long + 1 else p.to) % a.length
				local way = trackOn(a, from, from + (to.to - from) % a.length)
				p.passes = {}
				for _, b in T.lines do
					for _, q in if b.group == a.group then b.places else {} do
						if q ~= p and q ~= to and meet(way, q.on) then
							p.passes[q] = true
							a.shares = true
						end
					end
				end
			end
		end
	end
	-- Whether everybody gets on `times` times yet if this train goes on to that place: played on in numbers, whoever has got on least first.
	local function lives(train, place, times)
		local at, moves, list = { [train] = place }, { [train] = 0 }, { train }
		for _, one in T.trains do
			if one ~= train and one.place then
				table.insert(list, one)
				at[one], moves[one] = one.place, 0
			end
		end
		for _ = 1, #list * times * 12 do
			table.sort(list, function(a, b)
				return if moves[a] ~= moves[b] then moves[a] < moves[b] else a.number < b.number
			end)
			if moves[list[1]] >= times then
				return true
			end
			local went = false
			for _, one in list do
				local to, free = placeNext(at[one]), true
				for _, other in list do
					local there = at[other]
					free = free and (other == one or not (there == to or to.hits[there] or (at[one].passes and at[one].passes[there])))
				end
				if free then
					at[one], moves[one], went = to, moves[one] + 1, true
					break
				end
			end
			if not went then
				return false
			end
		end
		return false
	end

	-------------------- Taking track --------------------

	local function legOf(line, index, begin)
		local leg = line.legs[index]
		return { piece = leg.piece, way = leg.way, from = begin - (leg.begin - leg.from), to = begin + leg.to - leg.begin, index = index }
	end
	local function indexAt(line, x)
		for i, leg in line.legs do
			if x <= leg.to + 1e-6 then
				return i
			end
		end
		return #line.legs
	end
	-- (as far as a train may come now)
	local function reach(train, far)
		train.clear += far
		local last = train.legs[#train.legs]
		while last.to < train.clear - 1e-6 do
			last = legOf(train.line, last.index % #train.line.legs + 1, last.to)
			table.insert(train.legs, last)
		end
	end
	-- Whether a train could come in at a place of a line now.
	function T.isFree(line, place)
		return not takenOn(place.on, nil) and lives({ number = 0 }, place, 2)
	end
	-- Puts a train at a place: it stands there, its front at the end of that.
	function T.put(train, place)
		local line = train.line
		train.at, train.place, train.legs = place.to, place, {}
		local i = indexAt(line, place.to)
		local begin = train.odo - (place.to - line.legs[i].begin)
		table.insert(train.legs, legOf(line, i, begin))
		while begin > train.odo - train.length do
			i = (i - 2) % #line.legs + 1
			begin -= line.legs[i].to - line.legs[i].begin
			table.insert(train.legs, 1, legOf(line, i, begin))
		end
		train.clear, train.fore, train.ends = train.odo, #train.legs, if place.turn then "Turn" elseif place.jump then "Jump" else nil
	end

	-- Takes the track up to the next place where the train can wait, if it's all free. Returns whether it did.
	function T.mayGo(train)
		local line = train.line
		local x = (train.at + train.clear - train.odo) % line.length
		local place, far = placeAfter(line, x)
		if not place then
			return false
		end
		local who = takenOn(trackOn(line, x, x + far), train)
		if who then
			train.waits = if who == true then "something else is on the track" else "another train is on the track"
			return false
		elseif (line.shares or #line.running > line.most) and not lives(train, place, if train.patience then 1 else 2) then
			train.waits = "somebody else couldn't get on any more"
			return false
		end
		train.waits, train.patience, train.place, train.ends = nil, nil, place, if place.turn then "Turn" elseif place.jump then "Jump" else nil
		reach(train, far)
		return true
	end
	-- What the train's last car is off is free again.
	function T.giveBack(train)
		while train.legs[2] and train.legs[1].to < train.odo - train.length - 1 do
			table.remove(train.legs, 1)
			train.fore -= 1
		end
	end

	-- Turns a train back where it stands, at the end of the track: its front is where its rear was. Its last car comes first then; or (about) its first one still, as if it had gone round a
	-- loop.
	function T.turn(train, about)
		local line, odo, legs, cars = train.line, train.odo, {}, {}
		train.at = (2 * train.place.turn - train.at + train.length) % line.length
		train.odo = odo + train.length
		for i = #train.legs, 1, -1 do
			local leg = train.legs[i]
			table.insert(legs, { piece = leg.piece, way = -leg.way, from = 2 * odo - leg.from - leg.piece.length, to = 2 * odo - leg.from })
		end
		while #legs > 1 and legs[#legs].from >= train.odo - 1e-6 do
			table.remove(legs) -- (its rear was just off that)
		end
		-- (which of the line's legs those are now)
		local index = indexAt(line, train.at)
		for k = #legs, 1, -1 do
			legs[k].index = index
			index = (index - 2) % #line.legs + 1
		end
		for k = if about then 0 else #train.cars, 1, -1 do
			local car = train.cars[k]
			car.front, car.rear, car.turned = car.length - car.rear, car.length - car.front, not car.turned
			table.insert(cars, car)
		end
		train.legs, train.fore, train.clear, train.cars, train.ends = legs, #legs, train.odo, if about then train.cars else cars, nil
		T.tell("turned", train)
	end
	-- Has a train that stands at the end of a line's track stand at the beginning of the other, if there's room. Returns whether it does.
	function T.jump(train)
		local line, place = train.line, placeNext(train.place)
		local x = (train.place.to + BUFFER + train.length + 1) % line.length
		local far = (place.to - x) % line.length
		if takenOn(trackOn(line, x - train.length - 1, x + far), train) then
			return false
		end
		T.put(train, { to = x })
		train.place, train.ends = place, if place.jump then "Jump" else nil
		reach(train, far)
		return true
	end

	-------------------- At work --------------------

	-- Lets those go on who ask to, who has waited longest first; and if nothing at all has moved for long, takes one away that nobody rides: it comes in
	-- elsewhere.
	local due, moved = 0, 0
	table.insert(T.on.tick, function()
		if T.now < due then
			return
		end
		due = T.now + T.LOOK
		local asking, still = {}, T.trains[1] ~= nil
		for _, train in T.trains do
			still = still and train.speed == 0 and not train.stand and not train.hold
			if train.asks then
				table.insert(asking, train)
			end
		end
		table.sort(asking, function(a, b)
			return if a.since ~= b.since then a.since < b.since else a.number < b.number
		end)
		for _, train in asking do
			if T.mayGo(train) then
				train.asks = nil
			end
		end
		moved = if still then moved else T.now
		if T.now - moved > 10 then
			for _, train in asking do
				train.patience = true -- (rather on, with less to be sure of, than not at all)
			end
		end
		if T.now - moved > T.STUCK then
			moved = T.now
			for _, train in asking do
				if #T.riders(train) == 0 then
					T.remove(train, "Stuck")
					break
				end
			end
		end
	end)
	return true
end
]==],
}
