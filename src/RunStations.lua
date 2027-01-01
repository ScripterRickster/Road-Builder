--[[
	RunStations: A part of the script that runs trains (see TrainScript, whose header says what the parts share), a ModuleScript in that named Stations: SOURCE is
	what it says.
]]

return {
	NAME = "Stations",
	SOURCE = [==[
-- Stations and the ends of lines: where a train stops (see T.markOf), how long it stands, its doors on the platform's side (none at a place that's only a
-- place on the track), and turning back; or, where a tram line's two tracks aren't joined, going over from the end of one to the other. A train with its front at one end only is turned
-- round at the end of the track, so that it always drives with that ahead (with the setting EndOfLine on Drive Back: it isn't).
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local set = T.set
	-- (seconds: till the doors open, to shut them, to turn where there's no station, to fade out; how long a tram waits for the last to get out, and a train that's to be turned round)
	local OPENS, SHUTS, TURNS, FADES, LEAVES, STAYS = 0.5, 2, 6, 0.5, 60, 15
	local OTHER = { Left = "Right", Right = "Left" }

	-- The stops of a line, in the order a train comes to them: { stop, at (the platform's middle, how far round), side (for who looks on), mark (where the front
	-- of its trains is to stand) }.
	local function stopsOf(line)
		if line.marksFor ~= line.long then
			local list = {}
			for _, halt in if set.StopAtStations and line.model.stops ~= false then line.halts else {} do
				local stop = halt.stop
				local mark, at = T.markOf(halt, line.long)
				for _, turn in line.turning do
					mark = if at < turn.at and mark > turn.last then turn.last else mark
				end
				for _, e in line.jumps do
					mark = if at < e and mark > e - T.BUFFER then e - T.BUFFER else mark -- (before the end of the track)
				end
				local side = if stop.sides == "Both" or halt.leg.way > 0 then stop.sides elseif stop.sides == "Left" then "Right" else "Left"
				table.insert(list, { stop = stop, at = at, side = if halt.platform then side else nil, mark = mark })
			end
			table.sort(list, function(a, b)
				return a.at < b.at
			end)
			line.stops, line.marksFor = list, line.long
		end
		return line.stops
	end

	-- How many studs on a train has to stand, for its next stop or the end of the line; nil: nowhere.
	function T.toStop(train)
		local line = train.line
		if train.next == nil then
			-- (its next stop: found once, and again when it has left that)
			local best, far = nil, math.huge
			for _, one in stopsOf(line) do
				local on = (one.mark - train.at + 1) % line.length - 1
				on = if one == train.served and on < 2 then on + line.length else on
				if on < far then
					best, far = one, on
				end
			end
			train.next = if best then { one = best, odo = train.odo + far } else false
			train.stop = best and best.stop
		end
		local far = if train.next then train.next.odo - train.odo else math.huge
		if train.ends then
			far = math.min(far, train.clear - train.odo)
		end
		return if far < math.huge then far else nil
	end

	local function doors(train, open)
		train.doors = if open then train.stand.one.side else nil
		T.tell("doors", train, train.stand.one.side, open)
	end
	-- (a train that stands has come to its stop, or to where it turns)
	local function arrive(train)
		local far = T.toStop(train)
		if not far or far > 0.6 then
			return
		end
		local one = if train.next and train.next.odo - train.odo < 0.6 then train.next.one else nil
		local ends = if train.clear - train.odo < 0.6 then train.ends else nil
		train.state, train.asks = if one then "At Station" else "Turning", nil
		train.stand = { one = one, ends = ends, since = T.now, till = T.now + (if one then train.line.dwell or set.Dwell else TURNS) }
		train.leaves = train.stand.till + SHUTS
		if one then
			train.served = one
			T.tell("arrived", train, one.stop)
		end
	end
	local function leave(train)
		local one = train.stand.one
		train.stand, train.next, train.leaves, train.asks = nil, nil, nil, nil
		if one then
			T.tell("left", train, one.stop)
		end
	end
	-- (the platform it stands at is its first one on the way back, too: it has been there)
	local function turned(train)
		for _, one in stopsOf(train.line) do
			if math.abs(one.mark - train.at) < 2 then
				train.served = one
			end
		end
	end
	-- Whether a train at the end of the track is to be turned round: its front is at one end only, and came first. (If its rear did, turning back is enough.)
	function T.turnsRound(train)
		return train.ends == "Turn" and set.EndOfLine ~= "Drive Back" and not train.cars[1].turned and T.oneEnded(train)
	end
	-- Turns it round there as soon as nobody's in it, its doors shut for that: it's gone and there again, as a tram that goes over; at once, if no player's near. It stands there for its time
	-- after that, so whoever waits on the platform gets in then. Returns whether it's at that still; if not, it goes on as others do: with somebody in it who stays it drives back tail
	-- first, this once.
	local function turnRound(train, stand)
		if stand.ends ~= "Turn" or stand.shuts or not (stand.fades or T.turnsRound(train)) then
			return false
		elseif not stand.fades then
			if #T.riders(train, true) > 0 then
				stand.empty = nil -- (its doors open again)
				return stand.opened == true and T.now - stand.since < STAYS
			elseif train.hold then
				return false
			elseif not stand.empty then
				stand.empty = T.now + (if stand.opened then SHUTS else OPENS)
				if stand.opened then
					stand.opened = nil
					doors(train, false)
				end
			end
			if T.now < stand.empty then
				return true
			elseif train.model then
				stand.fades = T.now
				T.tell("fade", train, true)
				return true
			end
		elseif T.now - stand.fades <= FADES then
			return true
		end
		local shown, was = train.model ~= nil, stand.one
		if shown then
			T.show(train, false)
		end
		T.turn(train, true)
		train.served, train.next, train.doors = nil, nil, nil
		turned(train)
		if was then
			-- (it has stopped there, looking the other way: so its doors open on its other side)
			stand.one = train.served or { stop = was.stop, side = OTHER[was.side] or was.side }
			train.next, train.stop = { one = stand.one, odo = train.odo }, was.stop
		end
		if shown then
			T.show(train, true, true)
		end
		if stand.fades then
			T.tell("fade", train, false)
		end
		stand.ends, stand.fades, stand.empty, stand.opened, stand.turned, stand.since = nil, nil, nil, nil, true, T.now
		stand.till = T.now + (if was then train.line.dwell or set.Dwell else TURNS)
		train.leaves = stand.till + SHUTS
		return true
	end
	-- (a tram, everybody out of it, is gone from the end of its track, and there again at the beginning of the other as soon as there's room)
	local function goOver(train, stand)
		if not stand.fades then
			stand.fades = T.now
			T.tell("fade", train, true)
		elseif T.now - stand.fades > FADES then
			if train.model then
				stand.shown = true
				T.show(train, false)
			end
			if T.jump(train) then
				train.served = nil
				leave(train)
				if stand.shown then
					T.show(train, true)
				end
				T.tell("fade", train, false)
			end
		end
	end

	table.insert(T.on.tick, function()
		for _, train in T.trains do
			local stand = train.stand
			if not stand then
				if train.speed == 0 and not train.hold then
					arrive(train)
				end
				continue
			end
			if turnRound(train, stand) then
				continue
			end
			if stand.one and stand.one.side and set.Doors and not stand.opened and T.now - stand.since > OPENS then
				stand.opened = true
				doors(train, true)
			end
			if T.now < stand.till or train.hold or (stand.ends == "Jump" and T.now - stand.since < LEAVES and #T.riders(train) > 0) then
				continue
			end
			if not stand.shuts then
				-- (its doors stay open till it may go on; where it turns, it shuts them for that)
				local may = stand.ends or stand.turned or train.clear - train.odo > 1
				train.asks = not may or nil
				if may then
					stand.shuts = T.now
					if stand.opened then
						doors(train, false)
					end
				end
			elseif T.now - stand.shuts > SHUTS then
				if stand.ends == "Jump" then
					goOver(train, stand)
				elseif stand.ends then
					T.turn(train)
					leave(train)
					turned(train)
				else
					leave(train)
				end
			end
		end
	end)
	return true
end
]==],
}
