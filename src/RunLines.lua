--[[
	RunLines: A part of the script that runs trains (see TrainScript, whose header says what the parts share), a ModuleScript in that named Lines: SOURCE is
	what it says.
]]

return {
	NAME = "Lines",
	SOURCE = [==[
-- The lines trains run on, and the trains. The lines there are the plugin has found and kept: those of the whole network with the paths (Workspace > TrainPaths,
-- attribute Lines), those made by hand each with its own (Workspace > TrainLines, attribute Way). Here: how long and how many the trains are each has room for,
-- bringing them in and taking them away.
-- A part of the script it's in, which starts it: T is what they all share.
--
-- A LINE is one round, as a list of legs ({ piece, way, from, begin, to }: which piece, which way along it; how far round it begins and ends; from: where
-- the piece itself would begin, where a leg is only some of it). Where it can't go on, or has been far enough, it turns: the train goes back,
-- its front where its rear was, its last car first or turned round (see Stations) (turns: how far round the end of the track is that it turns before; turning: for each { at (that), last (where a front may
-- be at the most), clear (from where on it's in nobody's way), stop (it turns at its stop there), open (the track goes on there) }). A tram line's two tracks with nothing joining them are
-- one round, too: at the end of one a tram is gone, and stands at the beginning of the other (jumps). free: { from, to } round it, where trains can wait.
-- halts: where it stops ({ leg, s (along its piece), stop, platform (whether there's one) }).
return function(T)
	local HttpService = game:GetService("HttpService")
	local set, trains = T.set, T.trains

	-------------------- Which lines there are --------------------

	local function read(inst, name)
		local ok, own = pcall(HttpService.JSONDecode, HttpService, inst:GetAttribute(name))
		return if ok and type(own) == "table" then own else nil
	end
	-- (own: as TrainLines in the plugin keeps it; its header says how. nil: it's of tracks that aren't there)
	local function newLine(own, inst)
		local line = {
			name = if inst then inst.Name else own.name, inst = inst, kind = own.kind, loop = own.loop and #own.jumps == 0, legs = {}, length = 0, turns = {}, turning = {},
			jumps = {}, free = own.free, halts = {}, stops = {}, places = {}, running = {}, trains = 0,
		}
		for i, one in own.legs do
			local piece, way = T.pieces[one[1]], one[2]
			if not piece then
				return nil
			end
			local a, b = one[3] or (if way > 0 then 0 else piece.length), one[4] or (if way > 0 then piece.length else 0)
			line.legs[i] = {
				piece = piece, way = way, from = line.length - (if way > 0 then a else piece.length - a), begin = line.length, to = line.length + math.abs(b - a),
			}
			line.length = line.legs[i].to
		end
		for i, one in own.stops do
			local leg, stop = line.legs[one[1]], nil
			for _, its in leg.piece.stops do
				stop = if its.id == one[3] then its else stop
			end
			table.insert(line.halts, {
				leg = leg, s = one[2], platform = stop ~= nil,
				stop = stop or { id = "Place " .. i, name = line.name, from = one[2], to = one[2], sides = "", floor = 0, piece = leg.piece },
			})
		end
		for _, one in own.turns do
			local leg = line.legs[one[1]]
			local at = leg.to
			table.insert(line.turns, at)
			table.insert(line.turning, {
				at = at, last = at - one[2], clear = at - one[3], stop = one[4] == true, open = #(if leg.way > 0 then leg.piece.nexts else leg.piece.befores) > 0,
			})
		end
		for _, i in own.jumps do
			table.insert(line.jumps, line.legs[i].to)
		end
		return line
	end
	local function wholeNetwork(lines)
		for _, own in read(T.top, "Lines") or {} do
			table.insert(lines, newLine(own))
		end
		if #lines == 0 then
			T.say("no trains run, as the paths in the Workspace have no lines. Press Run Trains again")
		end
	end
	local function byHand(lines)
		for _, folder in workspace:GetChildren() do
			for _, inst in if folder:GetAttribute("RoadBuilderTrainLines") ~= nil then folder:GetChildren() else {} do
				local own = read(inst, "Way")
				local line = if own then newLine(own, inst) else nil
				if not line then
					T.say("no trains run on the line " .. inst.Name .. ", as no track leads from one of its stops to the next")
					continue
				end
				local function look()
					local speed, dwell = inst:GetAttribute("Speed"), inst:GetAttribute("Dwell")
					line.speed, line.dwell = if type(speed) == "number" and speed > 0 then speed else nil, if type(dwell) == "number" and dwell > 0 then dwell else nil
					line.closed = inst:GetAttribute("Closed") == true
				end
				look()
				inst.AttributeChanged:Connect(look)
				table.insert(lines, line)
			end
		end
	end

	-------------------- Trains --------------------

	local number = 0
	-- Brings a train in on a line. how (optional): { model, cars, at (how far along the line), extra }. Returns it; or nil and why not.
	function T.bring(line, how)
		how = how or {}
		if line.closed or not line.model or #line.places == 0 then
			return nil, if line.closed then "the line is closed" else "there's no train for it, or no room"
		end
		local place, nearest = nil, math.huge
		local from = math.random(#line.places)
		for i = 1, #line.places do
			local one = line.places[(from + i - 1) % #line.places + 1]
			local off = if how.at then math.abs(one.to - how.at) else i
			if off < nearest and T.isFree(line, one) then
				place, nearest = one, off
			end
		end
		if not place then
			return nil, "there's no room on it now"
		end
		number += 1
		local cars, length = T.makeUp(line.model, line.cars)
		local train = {
			number = number, line = line, kind = line.model, cars = cars, length = length, legs = {}, at = place.to, odo = length, clear = length, speed = 0,
			state = "Waiting", since = T.now, looks = 0, extra = how.extra, percent = 100, far = 0, fore = 1,
		}
		T.put(train, place)
		if T.turnsRound(train) then
			T.turn(train, true) -- (it stands there as if it had come before, and has been turned round already: the way it'll go)
		end
		table.insert(trains, train)
		table.insert(line.running, train)
		T.tell("made", train)
		return train
	end
	-- Takes a train away; why: see gone in T.on.
	function T.remove(train, why)
		local i, k = table.find(trains, train), table.find(train.line.running, train)
		if k then
			table.remove(train.line.running, k)
		end
		if i then
			table.remove(trains, i)
			train.gone = why
			T.tell("gone", train, why)
			if train.model then
				T.show(train, false)
			end
		end
	end

	-- Which model a line's trains are of, how many cars they have, and how many there are to be at the most.
	local function fit(line)
		local tram, own = line.kind == "Tram", if line.inst then line.inst:GetAttribute("Model") else nil
		local model = T.kinds[own or ""] or T.kinds[if tram then set.TramModel else set.Model]
		for _, kind in T.kinds do
			model = model or (if (kind.tram == true) == tram then kind else nil)
		end
		line.model, line.most = model, 0
		if not model then
			T.say("no trains run, as there's no " .. (if tram then "tram" else "train") .. " in ServerStorage > " .. set.ModelsFolder .. ". Press Run Trains")
			return
		end
		local wanted = (if line.inst then line.inst:GetAttribute("Cars") else nil) or set.Cars
		local shortest = math.huge
		for _, one in line.halts do
			shortest = if one.platform then math.min(shortest, one.stop.to - one.stop.from) else shortest
		end
		local count = if wanted > 0 then wanted elseif shortest == math.huge then 3 else 1
		for n = 2, if wanted == 0 and shortest < math.huge then 20 else 0 do
			local _, long = T.makeUp(model, n)
			if long > shortest then
				break
			end
			count = n
		end
		-- (fewer, if there's no room for that many where they have to wait)
		for n = count, 1, -1 do
			local _, long = T.makeUp(model, n)
			local places, turns, open = T.placesOn(line, long), 0, 0
			for _, place in places do
				turns += if place.turn then 1 else 0
				open += if place.open then 1 else 0
			end
			if #places >= 2 and turns == #line.turns then
				-- (who turns in the middle of a track is in others' way: that's no place to stay)
				line.cars, line.long, line.places, line.most = n, long, places, math.max(#places - 1 - open, 1)
				return
			end
		end
		T.say(string.format("no train runs on %s: it has no two places where one is long enough for one to wait", line.name))
	end

	local made = false
	-- Works out the lines, and how many trains each is to have (again: after a setting that they go by has changed).
	local function begin()
		for i = #trains, 1, -1 do
			T.remove(trains[i], "Fewer")
		end
		table.clear(T.lines)
		for _, piece in T.pieces do
			piece.used = { [1] = false, [-1] = false }
		end
		if set.Run == "Lines You Made" then
			byHand(T.lines)
		else
			wholeNetwork(T.lines)
		end
		for _, line in T.lines do
			for _, leg in line.legs do
				leg.piece.used[leg.way] = true
			end
		end
		local left, more = set.Trains, true
		for _, line in T.lines do
			T.rest()
			fit(line)
			local own = if line.inst then line.inst:GetAttribute("Trains") else nil
			line.trains = math.min(own or (if left > 0 then 0 else 1), line.most)
		end
		T.group()
		-- (as many in all as were asked for: one more for each line in turn, while there's room on it, and on what it shares with others)
		while left > 0 and more do
			more = false
			for _, line in T.lines do
				local own = line.inst and line.inst:GetAttribute("Trains") -- (one made by hand has as many as it says)
				if left > 0 and not own and line.trains < line.most and line.group.count < line.group.most then
					line.trains += 1
					line.group.count += 1
					left -= 1
					more = true
				end
			end
		end
	end

	local due = 0
	table.insert(T.on.tick, function()
		if not made then
			made, due = true, 0
			begin()
		end
		if T.now < due then
			return
		end
		due = T.now + 1
		for _, line in if set.Enabled then T.lines else {} do
			local count = 0
			for _, train in line.running do
				count += if train.extra then 0 else 1
			end
			for _ = count + 1, if line.closed then 0 else line.trains do
				if not T.bring(line) then
					break
				end
			end
		end
	end)
	table.insert(T.on.changed, function(name)
		if name == "Enabled" and not set.Enabled then
			for i = #trains, 1, -1 do
				T.remove(trains[i], "Fewer")
			end
		elseif name == "Run" or name == "Model" or name == "TramModel" or name == "Trains" or name == "Cars" or name == "StopAtStations" then
			made = false
		end
	end)
	return true
end
]==],
}
