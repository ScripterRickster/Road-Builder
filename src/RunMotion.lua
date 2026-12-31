--[[
	RunMotion: A part of the script that runs trains (see TrainScript, whose header says what the parts share), a ModuleScript in that named Motion: SOURCE is
	what it says.
]]

return {
	NAME = "Motion",
	SOURCE = [==[
-- How a train drives: as fast as the bend under any of its cars lets it, slowing down in time for the next one, for the end of the track that's its
-- own, for its next stop and for whatever T.on.limit says; and where each of its cars is.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local set = T.set
	local GAIN, EASE, BRAKE, LOOK = T.GAIN, T.EASE, T.BRAKE, T.LOOK

	-- What a list of speeds says at s studs along a piece (its speed: to slow down in time for what comes; its fast: by the bend there alone); and
	-- which of its points is before that.
	local function speedAt(speeds, piece, s)
		local far, low, high = piece.far, 1, #piece.far
		while high - low > 1 do
			local middle = (low + high) // 2
			if far[middle] <= s then
				low = middle
			else
				high = middle
			end
		end
		local f = math.clamp((s - far[low]) / math.max(far[high] - far[low], 1e-6), 0, 1)
		return speeds[low] + (speeds[high] - speeds[low]) * f, low
	end
	local function along(leg, odo)
		return if leg.way > 0 then odo - leg.from else leg.piece.length - (odo - leg.from)
	end
	local function topOf(train)
		local line = train.line
		return (line.speed or (if line.kind == "Tram" then set.TramSpeed else set.Speed)) * train.percent / 100
	end

	-- The leg of a train that's at that odo, and how far along its piece that is.
	function T.legAt(train, odo)
		for _, leg in train.legs do
			if odo <= leg.to then
				return leg, along(leg, odo)
			end
		end
		return nil, nil
	end

	-- How fast the sharpest bend under its cars lets it go.
	local function under(train)
		local rear, slowest = train.odo - train.length, math.huge
		for i = 1, train.fore do
			local leg = train.legs[i]
			local piece, a, b = leg.piece, along(leg, math.max(rear, leg.from)), along(leg, math.min(train.odo, leg.to))
			a, b = math.min(a, b), math.max(a, b)
			local first, k = speedAt(piece.fast, piece, a)
			slowest = math.min(slowest, first, (speedAt(piece.fast, piece, b)))
			k += 1
			while piece.far[k] and piece.far[k] < b do
				slowest = math.min(slowest, piece.fast[k])
				k += 1
			end
		end
		return slowest
	end
	-- How fast its front may be, for the bends that come on the track it has.
	local function ahead(train)
		local odo, leg = train.odo, train.legs[train.fore]
		local want = speedAt(leg.piece.speed[leg.way], leg.piece, along(leg, odo))
		local far = odo + train.speed ^ 2 / (2 * EASE) + 20
		for i = train.fore + 1, #train.legs do
			local at, on = train.legs[i - 1].to, train.legs[i]
			if at > far then
				break
			end
			local v = speedAt(on.piece.speed[on.way], on.piece, along(on, at))
			want = math.min(want, math.sqrt(v * v + 2 * EASE * math.max(at - odo, 0)))
		end
		return want
	end

	-- Drives a train on for dt seconds. Returns why it's to be taken away, if it is.
	function T.drive(train, dt)
		local line, odo, speed = train.line, train.odo, train.speed
		if line.closed and speed == 0 and not train.stand then
			return "Line"
		end
		-- (how far it may come: the track that's its own; its next stop; and what others say)
		local goes = not train.stand
		local own, halt = train.clear - odo, T.toStop(train) or math.huge
		local need = speed * speed / (2 * EASE) + speed * 1.5 + 30
		local stop = if goes then math.min(own, halt) else 0
		if T.now >= train.looks or (train.limit and train.limit - odo < need) then
			train.looks = if T.now >= train.looks then T.now + LOOK else train.looks
			train.under = under(train)
			local least = math.huge
			for _, fn in T.on.limit do
				least = math.min(least, fn(train, need) or math.huge)
			end
			train.limit = if least < math.huge then odo + least else nil
		end
		stop = if train.limit then math.min(stop, train.limit - odo) else stop
		if train.hold and T.now >= train.hold then
			train.hold = nil
		elseif train.hold then
			stop = math.min(stop, speed * speed / (2 * EASE)) -- (a script has it stand: as soon as it can)
		end
		stop = math.max(stop, 0)
		-- (it asks for more track before it'd have to slow down for want of it, unless it's to stop before that anyway)
		if goes then
			train.asks = (own < need and own < halt - 0.5 and not train.hold) or nil
		end

		local want = math.min(topOf(train), train.under, ahead(train))
		for _, fn in T.on.want do
			want = math.min(want, fn(train, want) or want)
		end
		local new = if want > speed then math.min(speed + GAIN * dt, want) else math.max(want, speed - BRAKE * dt)
		local most = math.sqrt(2 * EASE * math.max(stop - speed * dt / 2, 0))
		new = if new > most then math.max(most, speed - BRAKE * dt) else new
		local step = math.min((speed + new) / 2 * dt, stop)
		if stop < 0.01 then
			new, step = 0, stop
		end
		train.odo, train.speed = odo + step, new
		train.at = (train.at + step) % line.length
		train.far += step
		while train.odo > train.legs[train.fore].to + 1e-6 and train.legs[train.fore + 1] do
			train.fore += 1
		end
		T.giveBack(train)
		if new > 0 then
			train.since = T.now
			train.state = if goes then "Driving" else train.state
			-- (the horn, a few seconds before a level crossing)
			local leg = train.legs[train.fore]
			for _, crossing in leg.piece.crossings do
				local on = (crossing.s - along(leg, train.odo)) * leg.way
				if on > 0 and on < new * 4 and (train.honked ~= crossing or T.now - train.hornAt > 10) then
					train.honked, train.hornAt = crossing, T.now
					T.tell("horn", train, "Crossing")
				end
			end
		elseif goes then
			train.state = "Waiting"
		end
		return nil
	end

	-- (how long the next `far` studs take from that speed, up to `top`)
	local function takes(speed, far, top)
		top = math.max(top, speed, 1)
		local rise = (top * top - speed * speed) / (2 * GAIN)
		return if far < rise then (math.sqrt(speed * speed + 2 * GAIN * far) - speed) / GAIN else (top - speed) / GAIN + (far - rise) / top
	end
	-- In how many seconds a train's front is s studs along a piece, as it goes now, if it needn't slow down for bends (so it's never sooner); 0: it's
	-- on it; nil: it doesn't come there before it turns, or stands and waits for track.
	function T.due(train, piece, s)
		local line, best = train.line, math.huge
		for _, leg in train.legs do
			local x = leg.from + (if leg.way > 0 then s else piece.length - s)
			if leg.piece == piece and x <= train.odo and x >= train.odo - train.length then
				return 0
			end
		end
		if train.speed == 0 and not train.stand and train.clear - train.odo < 1 then
			return nil
		end
		for _, leg in line.legs do
			local x = leg.from + (if leg.way > 0 then s else piece.length - s)
			if leg.piece == piece and x >= leg.begin - 0.01 and x <= leg.to + 0.01 then
				best = math.min(best, (x - train.at) % line.length)
			end
		end
		for _, at in line.jumps do
			best = if (at - train.at) % line.length < best then math.huge else best
		end
		for _, place in line.places do
			best = if place.turn and (place.to - train.at + 1) % line.length - 1 < best then math.huge else best
		end
		if best == math.huge then
			return nil
		end
		local top, halt = topOf(train), T.toStop(train)
		if halt and halt > 0.5 and halt < best then
			return takes(train.speed, halt, top) + (line.dwell or set.Dwell) + takes(0, best - halt, top)
		end
		return (if train.leaves then math.max(train.leaves - T.now, 0) else 0) + takes(train.speed, best, top)
	end
	return true
end
]==],
}
