--[[
	RunCrossings: A part of the script that runs trains (see TrainScript, whose header says what the parts share), a ModuleScript in that named Crossings: SOURCE is
	what it says.
]]

return {
	NAME = "Crossings",
	SOURCE = [==[
-- Level crossings. One is closed (the attribute Closed of the model its script is in; Active, where no script works it) as soon as one of these trains may be there
-- in GATES seconds, or in as many as its gates and the train's brakes need; it stays closed while another comes soon, and is opened once the last car is PAST
-- it. A train's front is never on the road less than SAFE seconds after the gates are down: it looks whether they come down, and else stops BEFORE the road. Where
-- they never do, it sounds its horn, waits, and goes over at a walking pace; where gates or lights stand that no script works, it drives over slowly.
-- Trains that aren't these close crossings as they always did. While one of these is NEAR, the script there would take its cars, which have the tag Train too, for one
-- that comes or stands there: so Closed is true or false then, those of others counted by the crossing's own rule, and it's taken off again after that. A
-- Closed that somebody else has set is left alone: while it's false, these trains wait.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local CollectionService = game:GetService("CollectionService")
	local set, on, EASE, BRAKE, GAIN = T.set, T.on, T.EASE, T.BRAKE, T.GAIN
	local LOOK = 0.2 -- how often it looks at them (seconds)
	local SAFE, ANSWER = 2.3, 1 -- how long the gates are down before a train is there; how soon its script has to show that a crossing's being closed (seconds)
	local PAST, NEAR = 10, 500 -- how far past the road the last car is as it opens; how near a train of these is for Closed to be said for it (studs)
	local AGAIN = 8 -- it isn't opened for less than so many seconds between two trains
	local PATIENCE, WALK, SLOW = 5, 12, 30 -- how long a train stands before gates that stay up; how fast it goes over then, and where nothing works them
	local NONE = {}

	-- A CROSSING: { at, models (the road's and the tracks': they're one), spots ({ piece, s }: where tracks cross it), half (how far along the track the road reaches from
	-- there), gates ({ hinge, arm }), lamps (whether it has any), gear (the model whose script works it), takes (how long its gates need, with the lights before that),
	-- closed (what this script has said: true, false; nil: nothing), theirs (somebody else says Closed), value (what it was the last time), asked (since when it's to
	-- be closed), since (since when it shows that it is), down (since when the gates are), near (whether one of these trains is), over ({ [train] = its odo once it's
	-- past }), seen (the trains of others: how far off, whether they come) }.
	local list, of = {}, {} -- (of: by piece: { { c, s } })

	local function measure(c)
		local dir = c.models[1]:GetPivot().LookVector
		dir = Vector3.new(dir.X, 0, dir.Z).Unit
		for _, model in c.models do
			for _, d in model:GetDescendants() do
				if d.Name == "Gate" and d:IsA("Model") and d.PrimaryPart and d:FindFirstChild("Arm") then
					table.insert(c.gates, { hinge = d.PrimaryPart, arm = d.Arm })
				elseif d:IsA("BasePart") then
					local off, s, frame = d.Position - c.at, d.Size / 2, d.CFrame
					if math.abs(off.X * dir.Z - off.Z * dir.X) < 8 and math.abs(off.Y) < 4 then
						c.half = math.max(c.half or 0, math.abs(off:Dot(dir)) + math.abs(frame.XVector:Dot(dir)) * s.X + math.abs(frame.YVector:Dot(dir)) * s.Y
							+ math.abs(frame.ZVector:Dot(dir)) * s.Z)
					end
					c.lamps = c.lamps or d:GetAttribute("Lamp") ~= nil
				end
			end
		end
		c.half = math.clamp(c.half or 12, 6, 60)
	end
	local models = {}
	for _, d in workspace:GetDescendants() do
		if d.Name == "LevelCrossing" and d:IsA("Model") then
			table.insert(models, d)
		end
	end
	for _, piece in T.pieces do
		for _, one in piece.crossings do
			local at, c = one.model:GetPivot().Position, nil
			for _, other in list do
				c = if (other.at - at).Magnitude < 3 then other else c
			end
			if not c then
				c = { at = at, models = {}, spots = {}, gates = {}, over = {}, seen = {}, takes = 7, looks = 0 }
				for _, model in models do
					if (model:GetPivot().Position - at).Magnitude < 3 then
						table.insert(c.models, model)
					end
				end
				measure(c)
				table.insert(list, c)
			end
			table.insert(c.spots, { piece = piece, s = one.s })
			of[piece] = of[piece] or {}
			table.insert(of[piece], { c = c, s = one.s })
		end
	end
	if #list == 0 then
		return
	end

	local function topOf(train)
		local line = train.line
		return (line.speed or (if line.kind == "Tram" then set.TramSpeed else set.Speed)) * train.percent / 100
	end
	-- (how soon a train may be `far` studs on, if it speeds up all it can)
	local function soonest(train, far)
		local v = train.speed
		local top = math.max(topOf(train), v, 1)
		local rise = (top * top - v * v) / (2 * GAIN)
		return if far < rise then (math.sqrt(v * v + 2 * GAIN * far) - v) / GAIN else (top - v) / GAIN + (far - rise) / top
	end
	local function onLeg(leg, s)
		return leg.from + (if leg.way > 0 then s else leg.piece.length - s)
	end

	-------------------- Who comes --------------------

	-- Whether a line's trains come over that crossing at all.
	local passes = setmetatable({}, { __mode = "k" }) -- (by line: { [c] = true })
	local function onLine(line, c)
		local its = passes[line]
		if not its then
			its = {}
			for _, leg in line.legs do
				for _, one in of[leg.piece] or NONE do
					its[one.c] = true
				end
			end
			passes[line] = its
		end
		return its[c]
	end

	-- In how many seconds a train may be on the road at c; 0: some of it is, or isn't PAST yet; nil: it doesn't come.
	local function comes(train, c)
		local till = c.over[train]
		if till and train.odo - train.length < till then
			return 0
		end
		c.over[train] = nil
		for _, leg in train.legs do
			for _, one in of[leg.piece] or NONE do
				local x = if one.c == c then onLeg(leg, one.s) else math.huge
				if train.odo > x - c.half and train.odo - train.length < x + c.half + PAST then
					c.over[train] = x + c.half + PAST
					return 0
				end
			end
		end
		-- (one that has stood for a while, but not for this crossing: it's opened till that goes on)
		if train.speed == 0 and train.gate ~= c and (train.hold or (not train.stand and T.now - train.since > AGAIN)) then
			return nil
		elseif train.stand and train.clear - train.odo < 1 then
			return nil -- (nor for one at a station that has no track to go on to yet)
		end
		local best = nil
		for _, spot in c.spots do
			for way = -1, 1, 2 do
				local s = spot.s + way * c.half
				local edge = math.clamp(s, 0, spot.piece.length)
				local due = T.due(train, spot.piece, edge)
				due = if due then math.max(due - math.abs(s - edge) / math.max(train.speed, 20), 0) else nil
				best = if due and due < (best or math.huge) then due else best
			end
		end
		return best
	end

	local function isOurs(d)
		while d and d ~= workspace do
			if d:GetAttribute("RoadBuilderTrainCars") ~= nil then
				return true
			end
			d = d.Parent
		end
		return false
	end
	local tagged, taggedAt = {}, {} -- (by tag: those that aren't these trains' cars; when that was looked up)
	local function strangers(tag)
		if T.now - (taggedAt[tag] or -9) > LOOK then
			local found = {}
			for _, d in CollectionService:GetTagged(tag) do
				if (d:IsA("BasePart") or d:IsA("Model")) and d:IsDescendantOf(workspace) and not isOurs(d) then
					table.insert(found, d)
				end
			end
			tagged[tag], taggedAt[tag] = found, T.now
		end
		return tagged[tag]
	end
	local function setting(c, name, default)
		local value = c.gear and c.gear:GetAttribute(name)
		return if type(value) == type(default) then value else default
	end
	-- Whether one of those closes the crossing, as its own script sees it (see CrossingScript).
	local function othersCome(c)
		local warning, clear, near, now = setting(c, "WarningDistance", 300), setting(c, "ClearDistance", 60), false, {}
		for _, train in strangers(setting(c, "TrainTag", "Train")) do
			local away = train:GetPivot().Position - c.at
			local distance, last = math.sqrt(away.X ^ 2 + away.Z ^ 2), c.seen[train]
			local coming = if last then last.coming else c.since ~= nil -- (seen for the first time, at one that's closed: that'll be for it)
			if last and math.abs(distance - last.distance) > 0.02 then
				coming = distance < last.distance
			end
			now[train] = { distance = distance, coming = coming }
			near = near or (math.abs(away.Y) < 40 and (distance <= clear or (coming and distance <= warning)))
		end
		c.seen = now
		return near
	end

	-------------------- Closing and opening --------------------

	local function isDown(c)
		for _, gate in c.gates do
			if gate.hinge.CFrame:VectorToObjectSpace(gate.arm:GetPivot().XVector).X < 0.995 then
				return false
			end
		end
		return true
	end

	local function update(c)
		if T.now >= c.looks then
			c.looks, c.gear, c.near = T.now + 0.5, nil, false
			for _, model in c.models do
				local works = model:FindFirstChildWhichIsA("Script", true)
				c.gear = if works and works.Enabled and not c.gear then model else c.gear
			end
			c.takes = setting(c, "GateDelay", 3) + setting(c, "GateTime", 4)
			for _, train in T.trains do
				for i = 0, if train.model and not c.near then 2 else -1 do
					local leg, s = T.legAt(train, train.odo - train.length * i / 2)
					c.near = c.near or (leg ~= nil and (T.spot(leg.piece, s) - c.at).Magnitude < NEAR + train.length / 4)
				end
			end
		end
		local shut = false
		for _, train in T.trains do
			local due = if onLine(train.line, c) then comes(train, c) else nil
			local need = math.max(T.GATES, c.takes + 0.5 + SAFE, train.speed / (2 * EASE) + ANSWER + 1.5)
			if due and due <= need + (if c.asked then AGAIN else 0) then
				shut = true
				break
			end
		end
		local value = nil
		if c.gear then
			value = c.gear:GetAttribute("Closed")
			if value == nil or value ~= c.closed then
				c.theirs, c.closed = value ~= nil, nil
			end
			if not c.theirs then
				value = if shut then true elseif c.near then othersCome(c) else nil
				if value ~= c.closed then
					c.gear:SetAttribute("Closed", value)
				end
				c.closed = value
			end
		else
			value = shut or nil
			local model = c.models[1]
			if shut and not c.lit then
				c.was, c.lit = model:GetAttribute("Active"), true
				model:SetAttribute("Active", true)
			elseif c.lit and not shut then
				c.lit = nil
				model:SetAttribute("Active", c.was)
			end
		end
		if value ~= c.value then
			-- (it may still show Active from the last time, its gates on their way up)
			c.value, c.asked, c.since, c.down = value, if value == true then T.now else nil, nil, nil
		end
		local active = false
		for _, model in c.models do
			active = active or model:GetAttribute("Active") == true
		end
		c.since = if active then c.since or T.now else nil
		local lies = active and (if c.gear and c.gates[1] then isDown(c) else T.now - c.since >= c.takes)
		c.down = if lies then c.down or T.now else nil
	end

	-- From when on a train may be on the road there; nil: nobody can tell, as the gates don't do what they should.
	local function freeFrom(c)
		if c.down then
			return c.down + SAFE
		elseif c.value == false then
			return nil
		elseif c.since then
			return if T.now < c.since + c.takes + 1 then c.since + c.takes + 0.1 + SAFE else nil
		end
		return if c.asked and T.now - c.asked < ANSWER then c.asked + c.takes + 0.4 + SAFE else nil
	end

	-------------------- What trains do about them --------------------

	-- (a hook: up to where a train may go before a road that isn't safe yet)
	table.insert(on.limit, function(train, far)
		local before = train.gate
		train.gate = nil
		for i = train.fore, #train.legs do
			local leg, nearest = train.legs[i], math.huge
			for _, one in of[leg.piece] or NONE do
				local c = one.c
				local edge = onLeg(leg, one.s) - c.half - train.odo -- (how far its front is from the road)
				if edge > 0 and edge < nearest and edge - T.BEFORE < far and train.careful ~= c then
					local from = freeFrom(c)
					if not from or T.now + soonest(train, edge) < from then
						if not from and before == c and c.value and train.speed == 0 and T.now - math.max(train.since, c.asked) > PATIENCE then
							train.careful = c
							T.tell("horn", train, "Crossing")
						else
							nearest, train.gate = edge, c
						end
					end
				end
			end
			if nearest < math.huge then
				-- (never less than it takes to stop: a train doesn't stop dead)
				return math.max(nearest - T.BEFORE, train.speed ^ 2 / (2 * BRAKE))
			end
		end
		return nil
	end)
	-- (a hook: slowly over one whose gates stay up, till its front is over the road)
	table.insert(on.want, function(train, want)
		for i = train.fore, #train.legs do
			local leg = train.legs[i]
			if leg.from - train.odo > 400 then
				break
			end
			for _, one in of[leg.piece] or NONE do
				local c = one.c
				local slow = if train.careful == c then WALK elseif not c.gear and (c.gates[1] or c.lamps) then SLOW else nil
				local edge = if slow then onLeg(leg, one.s) - c.half - train.odo else -math.huge
				if slow and edge > -2 * c.half then
					want = math.min(want, math.sqrt(slow * slow + 2 * EASE * math.max(edge, 0)))
				elseif slow and train.careful == c then
					train.careful = nil
				end
			end
		end
		return want
	end)

	local function forget(train)
		train.gate, train.careful = nil, nil
		for _, c in list do
			c.over[train] = nil
		end
	end
	table.insert(on.turned, forget)
	table.insert(on.gone, forget)
	table.insert(on.fade, forget)

	local due = 0
	table.insert(on.tick, function()
		if T.now >= due then
			due = T.now + LOOK
			for _, c in list do
				update(c)
			end
		end
	end)
	-- (nothing of it stays, should this script be taken away while the game runs)
	script.Destroying:Connect(function()
		for _, c in list do
			if c.gear and c.closed ~= nil and c.gear:GetAttribute("Closed") == c.closed then
				c.gear:SetAttribute("Closed", nil)
			elseif c.lit then
				c.models[1]:SetAttribute("Active", c.was)
			end
		end
	end)
	T.levelCrossings = list
end
]==],
}
