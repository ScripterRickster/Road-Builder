--[[
	DriverCalls: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Calls: SOURCE is what it says.
]]

return {
	NAME = "Calls",
	SOURCE = [==[
-- Emergency vehicles that are called somewhere: they turn their siren on, drive there, stand there for a while with only their lights on, and drive on as before.
-- A part of the script it's in, which starts it: T is what they all share.
--
-- WHEN: by the setting Calls. "Never": nothing of this is there. "When A Script Says So": only who's sent by one (Traffic.Call). "Now And Then", "Often", "Always" (one after
-- another): one clock for them all, so that more cars don't mean more noise. WHO: cars of the kind Emergency; the attribute CallShare of a car model says how often one of it goes, in percent of
-- the others. WHERE: to parts and models with the tag EmergencyCall, if there are any; or else anywhere.
-- A call is a car that's sent somewhere (see goTo in Routes) with its attribute Siren on: that has the others make way (see Sirens) and its lights flash (see Lamps). There
-- it's "Lights"; and after that what its model has. A car on one has call: { stage ("Going"; "There"; "About": no way led anywhere, so it only drives on with its siren
-- on), to (where it was sent: see car.sent), place, any (that was anywhere: another one will do as well), since, till (when that stage is over), stands (how long it's to
-- stand there, if a script says so) }.
-- THE SOUND of whoever has a siren on: a Sound named Siren in the car, or else by the setting SirenSound; none while Calls is "Never".
return function(T)
	local Players, CollectionService = game:GetService("Players"), game:GetService("CollectionService")
	local set, say, cars, on, rings = T.set, T.say, T.cars, T.on, T.rings
	-- How long it is from one call to the next (from ... to), how long nobody could go before one that can is brought in; how long the way there takes; how long one drives to
	-- it at most, and stands on the way without a red light; how long it stands there, and drives about if no way leads anywhere (seconds)
	local APART, NOBODY = { ["Now And Then"] = { 60, 150 }, Often = { 20, 50 }, Always = { 1, 4 } }, 30
	local NEAR, FAR, LONGEST, HELD, STANDS, ABOUT = 12, 45, 120, 12, { 10, 25 }, { 15, 40 }
	local TRIES = 12 -- how many places it looks at before that
	local ROUND = 30 -- the lanes so much further from a place than the nearest are as good (studs)
	local FROM, TO = 150, 700 -- how far from a player one is called rather than another, so that somebody sees it (studs)
	local LOOK = 0.25 -- how often it looks (seconds)
	-- The sounds there are to choose from: Road Builder's own, by their ids, as text: Wail = "1234567890". (Once they're uploaded: then SIREN_SOUNDS in Config has their
	-- names, too.)
	local SOUNDS = { Wail = "", Yelp = "" }

	-- What's told besides (see T.on): (car, place) it's called there (place: nil, if it only drives on with its siren on); (car, place, why) that's over: "Arrived",
	-- "Given Up" (it couldn't get there in time), "Stopped" (by a script) or "Gone"
	on.called, on.callEnded = {}, {}
	if not (T.goTo and T.inLane) then
		return -- (without the parts named Routes and Sirens nobody can be called)
	end

	local function between(range)
		return range[1] + (range[2] - range[1]) * math.random()
	end
	-- (whether or not others make way for them: see the setting Sirens)
	local function active()
		return set.Calls ~= "Never"
	end

	-------------------- One call --------------------

	local out = {} -- (those on one)

	-- Ends a call. (What a script has the car do since stays so.)
	local function finish(car, why)
		local its = car.call
		car.call = nil
		T.drop(out, car)
		if why ~= "Gone" then
			if car.sent and car.sent == its.to then
				car.sent, car.stands = nil, nil
				car.keep = if car.hold then true else nil
			end
			if car.signal == "Hazard" and not (car.stands or car.crash) then
				car.signal = nil
			end
			local says = car.model:GetAttribute("Siren")
			if says == true or says == "Lights" then -- (else a script has turned it off)
				car.model:SetAttribute("Siren", car.kind.model:GetAttribute("Siren"))
			end
		end
		T.tell("callEnded", car, its.place, why)
	end

	-- Whether it can be called: nobody that's on a way of its own, stands for something, or has its siren on anyway.
	local function isFree(car)
		return car.kind.kind == "Emergency" and car.model ~= nil and not (car.gone or car.call or car.sent or car.route or car.hold or car.stands or car.crash or car.leaves)
			and car.model:GetAttribute("Siren") ~= true
	end
	-- Sends a car there: { way, s, place, asked (by a script: it may take longer), any (see above) }, or nil: it only drives on with its siren on. Returns whether it goes.
	local function send(car, there, stands)
		if not there then
			car.sent, car.stands, car.hold, car.keep = nil, nil, nil, nil -- (what a script had it do before is over)
		elseif not T.goTo(car, there.way, there.s, there.place) then
			return false
		end
		car.call = {
			stage = if there then "Going" else "About", to = if there then car.sent else nil, place = if there then there.place else nil, since = T.now,
			any = there ~= nil and there.any == true,
			till = T.now + (if there then (if there.asked then 4 * LONGEST else LONGEST) else stands or between(ABOUT)), stands = stands,
		}
		table.insert(out, car)
		car.idle = nil -- (how long it has been held up on an earlier one: see isCalling in Sirens)
		car.model:SetAttribute("Siren", true)
		T.tell("called", car, car.call.place)
		return true
	end

	-- (what it is from where a car's front is to s studs along a way, in seconds; nil: no way leads there)
	local function timeTo(car, way, s)
		local own = car.head.way
		local path, at = T.path(own, way, car.kind), T.along(car.head)
		if not path or (way == own and s < at) then
			return nil
		end
		local time = -T.secondsOn(own) * at / own.length + T.secondsOn(way) * s / way.length
		for i = 1, #path - 1 do
			time += T.secondsOn(path[i])
		end
		return time / 1.4 -- (as fast as one with a siren goes: see Sirens)
	end
	-- Of the lanes by a place the one it's soonest in: { way, s, place }, and how long that takes. nil: no way leads to any.
	local function laneBy(car, place)
		local best, least = nil, math.huge
		local _, _, off = T.wayAt(place)
		for _, lane in if off then T.lanesBy(place, off + ROUND) else {} do
			local time = timeTo(car, lane.way, lane.s)
			if time and time < least then
				best, least = { way = lane.way, s = lane.s, place = place }, time
			end
		end
		return best, least
	end
	-- Somewhere to go to: a place that's marked for it; or (lanes: those there are) anywhere that isn't too near nor too far. nil: that was none, it may try another. try: how
	-- many it has looked at before (after half of them a nearer one will do: the town is small).
	local lanes = {}
	local function somewhere(car, try)
		local marked = {}
		for _, d in CollectionService:GetTagged("EmergencyCall") do
			if (d:IsA("PVInstance") or d:IsA("Attachment")) and d:IsDescendantOf(workspace) then
				table.insert(marked, if d:IsA("Attachment") then d.WorldPosition else d:GetPivot().Position)
			end
		end
		if marked[1] then
			return (laneBy(car, marked[math.random(#marked)]))
		elseif not lanes[1] then
			return nil
		end
		local way = lanes[math.random(#lanes)]
		local s = way.length * (0.2 + 0.6 * math.random())
		local time = timeTo(car, way, s)
		return if time and time > (if try > TRIES / 2 then NEAR / 3 else NEAR) and time < FAR then { way = way, s = s, place = (T.spotAt(way, s)), any = true } else nil
	end
	-- (whether any lane leads on; there may be just a road that begins and ends)
	local leadsOn = false
	-- How far along `way`, a lane beside that of where it's sent, one is abreast of that; nil: it's not beside it there.
	local function abreast(to, way)
		local i = 1
		while to.way.far[i + 1] and to.way.far[i] < to.s do
			i += 1
		end
		for _, one in if T.besideOf then T.besideOf(to.way) else {} do
			if one.way == way then
				return one.at[i]
			end
		end
		return nil
	end

	-- (T.callCar) What a script has a car do (see Traffic.Call): there: a list of { way, s }, the nearest to `place` first; nil: anywhere. Returns whether it goes, and why not.
	function T.callCar(car, there, place, stands)
		if not active() then
			return false, "Emergency Calls is Never (the attribute Calls of the traffic script)"
		end
		if car.call then
			finish(car, "Stopped")
		end
		local best = if there then (laneBy(car, place)) else nil
		if best and send(car, { way = best.way, s = best.s, place = place, asked = true }, stands) then
			return true
		end
		for _, lane in there or {} do
			if send(car, { way = lane.way, s = lane.s, place = place, asked = true }, stands) then
				return true
			end
		end
		for try = 1, if there then 0 else TRIES do
			local spot = somewhere(car, try)
			if spot and send(car, spot, stands) then
				return true
			end
		end
		return if there then false else send(car, nil, stands), if there then "no way leads there" else nil
	end
	function T.endCall(car)
		if car.call then
			finish(car, "Stopped")
			T.release(car)
		end
	end

	-- What one that's on a call does.
	local function follow(car)
		local its, idle, says = car.call, car.idle, car.model:GetAttribute("Siren")
		if its.stage == "There" then
			if car.sent and car.sent ~= its.to then
				finish(car, "Stopped")
			elseif T.now >= its.till or not car.hold then
				finish(car, "Arrived")
			elseif not car.signal then
				car.signal = "Hazard"
			end
			return
		elseif not (says == true or says == "Lights") or car.hold or car.sent ~= its.to then -- ("Lights": it goes on, silently)
			return finish(car, "Stopped") -- (a script has turned it off, has it stand, or has sent it elsewhere)
		elseif not T.inLane(car) then
			return -- (never while it's between two lanes: it'd turn into a car like any other there)
		elseif T.now >= its.till or (idle and idle.time >= HELD) then
			return finish(car, if its.to then "Given Up" else "Arrived")
		end
		local leg, room, last = car.head, car.speed ^ 2 / (2 * set.Braking * T.EASE) + 25, nil
		while leg do
			local to = its.to
			local left = if to and leg.way == to.way then leg.from + to.s - car.odo else -1
			if left > 0 then
				-- (where nobody could get by it, it doesn't stand: it's a car like any other from there on. Known before it'd have to brake)
				if left < room and not its.stands and not its.asked then
					its.asked = true
					if not T.getsBy(to.way, to.s, car) then
						finish(car, "Arrived")
					end
				end
				return
			end
			-- (the lane beside will do: it needn't change over for the last bit, and miss it)
			local s = if to then abreast(to, leg.way) else nil
			if s and leg.from + s > car.odo + room and T.goTo(car, leg.way, s, to.place) then
				its.to = car.sent
				return
			end
			last, leg = leg, leg.next
		end
		if #last.way.nexts == 0 then
			-- (it has missed a turn, and its lane leads off the map: it's called to somewhere on that, then, if that's all the same; or it's a car like any other before it's gone)
			local s = math.max(car.odo + room + 5 - last.from, car.length + 5)
			local place = if its.any and s < last.way.length - 20 then T.spotAt(last.way, s) else nil
			if place and T.goTo(car, last.way, s, place) then
				its.to, its.place = car.sent, place
			elseif last.to < car.odo + room + 60 then
				finish(car, if its.to then "Given Up" else "Arrived")
			end
		end
	end
	local function arrived(car)
		local its = car.call
		if its and its.stage == "Going" and car.sent == its.to then
			local seconds = its.stands or between(STANDS)
			its.stage, its.till = "There", T.now + seconds
			car.model:SetAttribute("Siren", "Lights")
			T.hold(car, seconds)
		end
	end

	-------------------- When, and who --------------------

	-- One that's called next: rather one that a player sees; and how often each is, by its model. nil: there's nobody to call.
	local function pick()
		-- (the last of the ways it has chosen leads on)
		local function stays(car)
			local leg = car.head
			while leg.next do
				leg = leg.next
			end
			return #leg.way.nexts > 0
		end
		local eyes = {}
		for _, player in Players:GetPlayers() do
			local body = player.Character and player.Character.PrimaryPart
			table.insert(eyes, if body then body.Position else nil)
		end
		local best, total = { {}, {} }, { 0, 0 }
		for _, car in cars do
			local way = car.head.way
			-- (nor one that's about to drive off the map, unless all of them are)
			if isFree(car) and car.kind.calls > 0 and not way.turn and not rings[way.last.home] and (stays(car) or not leadsOn) then
				local nearest = math.huge
				for _, at in eyes do
					nearest = math.min(nearest, if car.at then (at - car.at).Magnitude else math.huge)
				end
				local i = if nearest >= FROM and nearest <= TO then 1 else 2
				table.insert(best[i], car)
				total[i] += car.kind.calls
			end
		end
		local i = if best[1][1] then 1 else 2
		local at = math.random() * total[i]
		for _, car in best[i] do
			at -= car.kind.calls
			if at <= 0 then
				return car
			end
		end
		return nil
	end

	local nextCall, nobody, tried = math.huge, nil, 0
	local function callOne()
		local car = pick()
		if not car then
			nobody = nobody or T.now
			if T.now - nobody > NOBODY then
				nobody = T.now
				local there = false
				for _, kind in T.kinds do
					there = there or (kind.kind == "Emergency" and kind.calls > 0 and kind.share > 0)
				end
				T.needKind = if there then "Emergency" else nil
				if not there and #T.kinds > 0 then
					say("no emergency vehicles are called, as there are none among the car models: Insert More Example Cars, or give one of yours the Kind Emergency "
						.. "(Road Builder: Traffic > AI Cars)")
				end
			end
			return
		end
		nobody, tried = nil, tried + 1
		local there = somewhere(car, tried)
		if (there and send(car, there)) or (tried >= TRIES and send(car, nil)) then
			tried, nextCall = 0, T.now + between(APART[set.Calls])
		end
	end

	-------------------- What one hears --------------------

	local voices = {} -- (by car: { sound, own (it's in the model), id })
	local function idNow()
		local id = if set.SirenSound == "My Own Sound" then string.match(set.SirenSoundId, "^%s*(%S+)%s*$") else SOUNDS[set.SirenSound]
		return if not id or id == "" then nil elseif string.find(id, "://", 1, true) then id else "rbxassetid://" .. (string.match(id, "%d+") or "0")
	end
	local function voiceOf(car)
		local its, id = voices[car], idNow()
		if its and (its.own or its.id == id) then
			return its
		elseif its and its.sound then
			its.sound:Destroy()
		end
		its = { id = id }
		voices[car] = its
		for _, d in car.model:GetDescendants() do
			if d:IsA("Sound") and d.Name == "Siren" then
				its.sound, its.own = d, true
				return its
			end
		end
		if id then
			local sound = Instance.new("Sound")
			sound.Name, sound.SoundId, sound.Looped = "SirenSound", id, true
			sound.RollOffMode, sound.RollOffMinDistance, sound.RollOffMaxDistance = Enum.RollOffMode.InverseTapered, 20, 500
			sound.PlaybackSpeed = 0.97 + 0.06 * math.random() -- (two at once don't sound like one)
			sound.Parent = car.box
			its.sound = sound
		end
		return its
	end
	local function sounds()
		for _, car in cars do
			local loud = active() and car.model ~= nil and car.model:GetAttribute("Siren") == true
			local its = if loud then voiceOf(car) else voices[car]
			if its and its.sound and loud ~= (its.plays == true) then
				its.plays = loud
				if loud then
					its.sound:Play()
				else
					its.sound:Stop()
				end
			end
			if its and its.sound and not its.own and loud then
				its.sound.Volume = set.SirenVolume / 100
			end
		end
	end

	-------------------- At work --------------------

	local working, nextLook = false, 0
	local function tick()
		if T.now < nextLook then
			return
		end
		nextLook = T.now + LOOK
		for i = #out, 1, -1 do
			follow(out[i])
		end
		if APART[set.Calls] and T.now >= nextCall and #out < (if #cars <= 40 then 1 elseif #cars <= 100 then 2 else 3) then
			callOne()
		end
		sounds()
	end
	local function gone(car)
		if car.call then
			finish(car, "Gone")
		end
		voices[car] = nil
	end
	local function made(car)
		if car.kind.kind == T.needKind then
			T.needKind = nil
		end
	end
	-- (it's there only as long as it's of use)
	local HOOKS = { tick = tick, gone = gone, made = made, arrived = arrived }
	local function go()
		if active() ~= working then
			working = not working
			for i = #out, 1, -1 do
				finish(out[i], "Stopped")
			end
			sounds()
			for what, fn in HOOKS do
				if working then
					table.insert(on[what], fn)
				else
					T.drop(on[what], fn)
				end
			end
			T.needKind = nil
			-- (not where a lane leads off the map: who misses the place there is gone. If there are no others, those)
			for _, leads in if working and not lanes[1] then { true, false } else {} do
				for _, way in if lanes[1] then {} else T.ways do
					if not way.turn and not rings[way.last.home] and way.length > 60 and (#way.nexts > 0) == leads then
						table.insert(lanes, way)
						leadsOn = leads
					end
				end
			end
		end
		nobody, tried = nil, 0
		-- (the first one soon: whoever has just turned it on wants to see one)
		local apart = APART[set.Calls]
		nextCall = if apart then T.now + apart[1] * (0.5 + 0.5 * math.random()) else math.huge
	end
	table.insert(on.changed, function(name)
		if name == "Calls" then
			go()
		end
	end)
	if active() then
		go()
	end
end
]==],
}
