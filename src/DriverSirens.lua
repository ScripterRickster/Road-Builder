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
-- WHAT IT DOES: an AI car with one goes faster, first at every stop line, slowly past a red light once nobody's in the way, and gets round
-- others where there's a lane beside. Those ahead of it in its lane go over into another as soon as there's room; where there's none they
-- keep to the side and drive on, as it couldn't get by if they stood; but if the pavement is wide enough there for it to get by them, they
-- go slowly, and stand as it comes by. Round a player's car everybody keeps to the side and stands till it's
-- past (but not for ever: some park with their siren on). In an intersection nobody stops for it: they drive out of it first.
-- While there's no siren nothing of this is in the way of anything: its functions are in T.on only as long as there's one.
return function(T)
	local Players, CollectionService = game:GetService("Players"), game:GetService("CollectionService")
	local set, cars, on, rings = T.set, T.cars, T.on, T.rings
	local along, sideAt, lightAt, spotAt, besideOf = T.along, T.sideAt, T.lightAt, T.spotAt, T.besideOf
	local WHEELS, EASE, LEVEL = T.WHEELS, T.EASE, T.LEVEL
	local OUT = if T.top:GetAttribute("DriveOn") == "Left" then -1 else 1 -- (which way the outer side of the road is: to the right, or the left)
	local FASTER, SLOWLY, CRAWL = 1.4, 14, 7 -- (how much faster one with a siren goes; how fast past a red light; and how fast those who make way)
	local PASSING = 32 -- (how fast it goes where some keep to the side for it in its own lane)
	local AHEAD, ROUND = 200, 60 -- (how far ahead of one they make way; and how far round a player's)
	local PATIENCE, TIRED = 12, 30 -- (how long they stand for one that doesn't come by, and how long they pay no heed to it then)
	local OVER = 22 -- (in how many studs they move to the side)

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
	-- every 30 studs, and again after a while.
	local function edgeOf(way, s)
		way.edges = way.edges or {}
		local i = math.round(s / 30)
		local known = way.edges[i]
		if known and T.now - known.at < 60 then
			return known.off
		end
		local p, up = spotAt(way, math.clamp(i * 30, 0, way.length))
		local a, b = spotAt(way, math.max(math.min(i * 30, way.length) - 2, 0)), spotAt(way, math.min(i * 30 + 2, way.length))
		local out = (b - a).Unit:Cross(up).Unit * OUT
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
		while first and next == math.huge and reach < 12 do
			local hit = under(reach + 0.5)
			if not hit or hit.Material ~= first.Material or math.abs(hit.Position.Y - first.Position.Y - out.Y * (reach + 0.5)) > 0.3 then
				break
			end
			reach += 0.5
		end
		way.edges[i] = { at = T.now, off = if first and next < math.huge then next / 2 else reach }
		return way.edges[i].off
	end

	-------------------- Who makes way --------------------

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
		own.to, own.at, own.lane = to, T.now, lane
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

	-- How far to the side a car can keep where it is and for the next bit.
	local function sideOf(car)
		local way, s, edge = car.head.way, along(car.head), math.huge
		for ahead = 0, 60, 30 do
			edge = math.min(edge, edgeOf(way, math.min(s + ahead, way.length)))
		end
		local x = math.clamp(edge - car.kind.width / 2 - 0.3, 0, 8)
		return if x > 0.5 then x else 0
	end
	-- Whether a car is all the way at the side, so far that one with a siren gets by it in the same lane.
	local function letsBy(car, siren)
		local to, side = car.yield, car.side
		return to and to.to == siren and to.passes and side and side.to ~= 0 and car.odo - (1 - WHEELS) * car.length >= side.at + side.over
			and math.abs(side.to) >= (car.kind.width + siren.kind.width) / 2 + 0.6 and not siren.side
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
		if to and to.near and letsBy(car, to.to) then
			return -- (it's getting by right now)
		end
		local back, there = (1 - 2 * WHEELS) * car.length + 4, if car.side then car.side.to else 0
		local able = to and car.head == car.tail and not isCrossing(car) and not (to.lane and besideOf(car.head.way)[1])
		local x = if able then OUT * sideOf(car) else 0
		local over = math.max(OVER, 4.5 * math.max(math.abs(x), math.abs(there)))
		x = if left > over + back + car.speed * 0.3 then x else 0
		if there ~= 0 and x ~= 0 and math.abs(x) > math.abs(there) - 0.3 then
			return -- (it's there, or on its way there: it stays so)
		elseif x ~= there then
			shift(car, x, math.clamp(left - back, 10, over + car.speed * 0.3))
		elseif car.side and car.odo - (1 - WHEELS) * car.length >= car.side.at + car.side.over then
			car.side, car.aside = nil, nil
			T.drop(beside, car)
		end
	end

	-------------------- What they do --------------------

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
		if car.siren then
			local fast, leg = faster(car, want), car.head
			while leg and leg.from < car.odo + 150 do
				if leg.from > car.odo and leg.way.first.kind == "Stop" and lightAt(leg.way.first) == true then
					fast = math.min(fast, math.sqrt(SLOWLY ^ 2 + 2 * set.Braking * EASE * math.max(leg.from - car.odo - 4, 0)))
				end
				leg = leg.next
			end
			return if car.passing then math.min(fast, PASSING) else fast
		end
		local to = yields(car)
		if to and not to.lane and not isCrossing(car) then
			local there = not car.side or car.odo - WHEELS * car.length > car.side.at + 0.8 * car.side.over
			return if there then 0 else math.min(want, CRAWL)
		elseif to and to.lane and to.passes and car.aside and car.side.to ~= 0 then
			return if to.near and letsBy(car, to.to) then 0 else math.min(want, CRAWL)
		end
		return want
	end
	-- (it's no fault of theirs that they stand; and they don't ask to drive into an intersection meanwhile)
	function hooks.stop(car)
		local to = yields(car)
		if to and not to.lane and not isCrossing(car) then
			car.cause, car.asks = true, T.now + 0.2
		elseif to and to.near then
			car.cause = true
		end
		return nil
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

	-- Looks for sirens, and who is to make way for them.
	local function look()
		table.clear(sirens)
		for _, car in cars do
			local its = set.Sirens and car.model ~= nil and car.model:GetAttribute("Siren") == true
			car.calls = its and isCalling(car)
			-- (one that still rolls is one till it stands; so is one that's just getting by somebody as its siren goes off)
			car.siren = if car.calls or ((its or car.passing == "now") and car.speed > 0.5) then true else nil
			car.passing = nil
			car.first = nil
			if car.siren then
				table.insert(sirens, car)
			end
		end
		local theirs = {}
		for _, model in if set.Sirens then CollectionService:GetTagged("Siren") else {} do
			theirs[model] = model:IsA("Model") and model:IsDescendantOf(workspace) or nil
		end
		for _, player in if set.Sirens then Players:GetPlayers() else {} do
			local human = player.Character and player.Character:FindFirstChildWhichIsA("Humanoid")
			local model = human and human.SeatPart
			while model do
				model = model:FindFirstAncestorWhichIsA("Model")
				if model == workspace then
					break
				elseif model and model:GetAttribute("Siren") == true then
					theirs[model] = true
				end
			end
		end
		for model in stood do
			stood[model] = if theirs[model] then stood[model] else nil
		end
		for model in theirs do
			if not model:IsDescendantOf(T.holder) then
				local pivot = model:GetPivot()
				local last = stood[model]
				if not last or (last.at - pivot.Position).Magnitude > 3 then
					last = { at = pivot.Position, since = T.now }
					stood[model] = last
				end
				if T.now - last.since < PATIENCE then -- (else it's parked, or stands in a jam itself)
					table.insert(sirens, { model = model, at = pivot.Position, look = pivot.LookVector })
				end
			end
		end

		local asks = {} -- (which lights are to turn green, and for whom)
		for _, one in sirens do
			if one.odo then
				-- (an AI car's: those ahead of it on its way)
				local leg, list, asked = one.tail, {}, {}
				while leg and leg.from < one.odo + AHEAD do
					local node = leg.way.first
					if one.calls and node.kind == "Stop" and leg.from > one.odo - 2 and T.greenFor and lightAt(node) ~= nil then
						asked[node] = one.asked and one.asked[node] or T.now -- (since when)
						table.insert(asks, { node = node, car = one, since = asked[node] })
					end
					for _, its in leg.way.cars do
						local ahead = leg.from + along(its) - one.odo
						local it, to = its.car, its.car.yield
						local by = it.aside and to and to.to == one and ahead > -one.length - 12 -- (it isn't all past that yet)
						-- (of two it makes way for the one that's nearest: the other can't get by before that)
						local other = to and to.at == T.now and to.lane and to.far <= ahead
						if it ~= one and (ahead > 0 or by) and ahead - it.length < AHEAD and not it.siren and not other then
							mark(it, one, true)
							it.first, it.yield.far = true, ahead
							if it.head == its and not besideOf(leg.way)[1] and not isCrossing(it) then
								it.yield.passes = sideOf(it) >= (it.kind.width + one.kind.width) / 2 + 0.6
								table.insert(list, { car = it, ahead = ahead })
							else
								it.yield.passes = nil
							end
							it.yield.near = nil
						end
					end
					leg = leg.next
				end
				one.asked = asked
				-- (those it's about to get by stand; not one further on that somebody before it has to follow to get to the side)
				table.sort(list, function(a, b)
					return a.ahead < b.ahead
				end)
				for _, its in list do
					local to = its.car.yield
					if to.passes and its.ahead - its.car.length < 100 then
						one.passing = if its.ahead - its.car.length < 4 then "now" else one.passing or "soon"
					end
					if not letsBy(its.car, one) then
						break
					end
					to.near = its.ahead - its.car.length < 50
				end
			else
				-- (a player's: those round it, but for those behind)
				for _, car in if one.model.Parent then cars else {} do
					local off = if car.at then car.at - one.at else Vector3.zero
					if car.at and off.Magnitude < ROUND + car.length / 2 and not car.siren then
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
		listen(sirens[1] ~= nil or beside[1] ~= nil)
	end

	local nextLook = 0
	table.insert(on.tick, function()
		if T.now >= nextLook then
			nextLook = T.now + 0.25
			look()
			for _, car in if sirens[1] then cars else {} do
				if car.yield and not car.aside and not car.leaves and not car.side and yields(car) then
					keepAside(car)
				end
			end
		end
		-- (one that has got by another is before it from now on, for those behind as well)
		for _, one in sirens do
			local list = if one.odo and not one.gone and one.passing then one.head.way.cars else {}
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
end
]==],
}
