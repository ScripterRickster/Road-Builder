--[[
	RunLook: A part of the script that runs trains (see TrainScript, whose header says what the parts share), a ModuleScript in that named Look: SOURCE is
	what it says. (TrainModels makes the models: what's changed in which parts are lamps, doors ... here is to be changed there too.)
]]

return {
	NAME = "Look",
	SOURCE = [==[
-- What a train looks and sounds like: headlights in front and red ones behind, its doors, where it goes on its front, smoke, the horn, sounds.
-- A part of the script it's in, which starts it: T is what they all share. All of it goes by names in the car's model: Headlight, TailLight (parts, on
-- either end of a car: which are lit goes by the way it drives), Destination (a TextLabel), Smoke (a part, or a Smoke in one), Pantograph (a Model of
-- two arms as long as one another, Lower and Upper, and a Head: it's up where a wire hangs over the track); doors: see Bodies.
-- What the others may call: T.inDoors(train) -> whether a player stands in one of its doorways that's open.
return function(T)
	local set = T.set
	local HttpService, Lighting, Players = game:GetService("HttpService"), game:GetService("Lighting"), game:GetService("Players")
	local OPENS, SHUTS = 1, 2 -- how long doors take, in seconds
	local RISES, STEP = 4, 0.05 -- how fast a pantograph goes up and down, and how often it's moved for that
	local NONE = {}
	local LIT, RED, PLASTIC, NEON = Color3.fromRGB(255, 246, 220), Color3.fromRGB(255, 40, 30), Enum.Material.SmoothPlastic, Enum.Material.Neon

	-- What there is of each train that's in the place: { model, lamps, joints (its doors', by car), opened, solid, labels, smokes, pans (its pantographs), lit
	-- (whether its lamps are), horn, runs, door }.
	local looks = {}

	-------------------- Lamps --------------------

	local function lampIn(name)
		local low = string.gsub(string.lower(name), "%A", "")
		if not (string.find(low, "light") or string.find(low, "lamp")) then
			return nil
		elseif string.find(low, "head") or string.find(low, "front") then
			return "Head"
		elseif string.find(low, "tail") or string.find(low, "rear") or string.find(low, "brake") then
			return "Tail"
		end
		return nil
	end
	local function show(lamp, state)
		if lamp.state == state then
			return
		end
		lamp.state = state
		if state == "on" then
			lamp.part.Material, lamp.part.Color = NEON, if lamp.what == "Head" then LIT else RED
		elseif state == "off" then
			lamp.part.Material, lamp.part.Color = PLASTIC, lamp.own[2]:Lerp(Color3.new(0, 0, 0), if lamp.what == "Head" then 0.12 else 0.45)
		else
			lamp.part.Material, lamp.part.Color = lamp.own[1], lamp.own[2]
		end
		for _, light in lamp.lights do
			light.Enabled = state == "on"
		end
	end

	local night = false
	local function wanted()
		return set.Lights == "Always" or (set.Lights == "At Night" and night)
	end
	-- White in front of the first car, red behind the last; all others are dark.
	local function light(train, its)
		local cars = train.cars
		local first, last = cars[1], cars[#cars]
		its.lit = wanted()
		for _, lamp in its.lamps do
			local car = lamp.car
			local on = (lamp.what == "Head" and car == first and lamp.ahead ~= car.turned) or (lamp.what == "Tail" and car == last and lamp.ahead == car.turned)
			show(lamp, if set.Lights == "Off" then "own" elseif on and its.lit then "on" else "off")
		end
	end

	-------------------- Doors --------------------

	-- (Whoever plays sees them slide: that's done by the players' part, RiderScript, by the attribute Opened of each door's joint. Here a door that opens lets one
	-- through at once, and one that shuts doesn't any more once it's shut; and where it stands then is set, for who comes later. moving: by joint, { left
	-- (seconds), to, solid }.)
	local moving = {}
	local OTHER = { Left = "Right", Right = "Left" }

	-- Whether what's `behind` studs behind a train's front stands by the platform it has stopped at.
	local function atPlatform(train, behind)
		local stop = train.stop
		stop = stop and (stop.stop or stop)
		if not (stop and stop.piece and stop.from) then
			return true -- (a script opens them somewhere else)
		end
		local leg, s = T.legAt(train, train.odo - behind)
		for _, one in if leg then leg.piece.stops else {} do
			if one.id == stop.id and s > one.from and s < one.to then
				return true
			end
		end
		return false
	end
	local function move(its, joint, open, at)
		joint:SetAttribute("Opened", open)
		moving[joint] = { left = if at then 0 elseif open then OPENS else SHUTS, to = joint:GetAttribute(if open then "Open" else "Shut"), solid = not open and its.solid[joint] }
		if open then
			joint.Part1.CanCollide = false
		end
	end
	local function settle(joint, one)
		moving[joint] = nil
		joint.C0, joint.Part1.CanCollide = one.to, one.solid
	end
	-- Opens a train's doors on one side (for who looks the way it goes) where there's a platform by them, or shuts them all. at: at once.
	local function doors(train, side, open, at)
		local its = looks[train]
		if not its then
			return
		end
		local behind = 0
		for _, car in train.cars do
			local own = if car.turned then OTHER[side] or side else side
			for _, joint in its.joints[car] or {} do
				local along = joint:GetAttribute("Along")
				local yes = open and (own == "Both" or joint:GetAttribute("Side") == own)
					and atPlatform(train, behind + (if car.turned then car.length - along else along)) or false
				if yes ~= (its.opened[joint] or false) then
					its.opened[joint] = yes
					move(its, joint, yes, at)
				end
			end
			behind += car.length + train.kind.gap
		end
		train.model:SetAttribute("Doors", if open then "Open" else "Closed")
		if its.door and not at then
			its.door:Play()
		end
	end

	function T.inDoors(train)
		local its = looks[train]
		for _, player in if its and train.doors then Players:GetPlayers() else {} do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			for _, car in if root then train.cars else {} do
				for _, joint in its.joints[car] or {} do
					local d = car.box.CFrame:PointToObjectSpace(root.Position) - joint:GetAttribute("Shut").Position
					if its.opened[joint] and math.abs(d.X) < 1.5 and math.abs(d.Y) < 6 and math.abs(d.Z) < joint.Part1.Size.Z / 2 + 0.5 then
						return true
					end
				end
			end
		end
		return false
	end

	-------------------- Sounds --------------------

	local function sound(car, id, loops)
		if not string.find(id, "%S") then
			return nil
		end
		local made = Instance.new("Sound")
		made.SoundId = if string.find(id, "^%s*%d+%s*$") then "rbxassetid://" .. string.match(id, "%d+") else id
		made.Looped, made.RollOffMaxDistance, made.Parent = loops, 600, car.box
		return made
	end
	local function sounds(train, its)
		local first = train.cars[1]
		its.fast = nil -- (how loud they are by its speed is set anew)
		its.horn, its.door, its.runs = sound(first, set.HornSound, false), sound(first, set.DoorSound, false), sound(first, set.RunningSound, true)
		if its.runs then
			its.runs:Play()
		end
	end
	-- (why: "Script": a game's own script has it do so, whatever the setting says)
	local function horn(train, why)
		local its = looks[train]
		if its and its.horn and (why == "Script" or (set.Horn ~= "Never" and (why ~= "Station" or set.Horn == "At Crossings And Stations"))) then
			its.horn:Play()
		end
	end

	-------------------- Pantographs --------------------

	-- How high over its rails a wire hangs over each railway or tram line that has one, by its id: as the settings kept with it say.
	local wires = {}
	-- (a tram line's is measured from the road, and its rails lie a little over that)
	local WIRED = { RoadBuilderData = { "OverheadWires", "WireHeight", 0 }, RoadBuilderAddOn = { "TramWires", "TramWireHeight", 0.12 } }
	local function findWires()
		local owners = {}
		for _, piece in T.pieces do
			owners[piece.owner or ""] = true
		end
		for _, d in workspace:GetDescendants() do
			if d:IsA("Model") and owners[d:GetAttribute("RoadBuilderId") or false] then
				for name, keys in WIRED do
					local ok, data = pcall(HttpService.JSONDecode, HttpService, d:GetAttribute(name))
					local its = if ok and type(data) == "table" and type(data.settings) == "table" then data.settings else {}
					local has = its[keys[1]]
					if has == true or (type(has) == "string" and has ~= "None") then
						wires[d:GetAttribute("RoadBuilderId")] = (tonumber(its[keys[2]]) or 18) - keys[3]
					end
				end
			end
		end
	end

	-- A car's pantograph: its joints; foot (where it stands on the roof, seen from the car's box) and long (each arm), as it's folded; high: how far over its
	-- foot its head is.
	local function pantographOf(car, joints)
		local pan = { car = car, joints = joints }
		pan.long = joints.Lower.Part1.Size.Z
		pan.foot = joints.Lower.C0 * Vector3.new(0, 0, pan.long / 2)
		pan.fold = joints.Head.C0.Position.Y - pan.foot.Y
		pan.high = pan.fold
		return pan
	end
	local function pose(pan, high)
		pan.high = high
		local foot, top = pan.foot, pan.foot + Vector3.new(0, high, 0)
		local knee = pan.foot + Vector3.new(0, high / 2, math.sqrt(math.max(pan.long ^ 2 - high ^ 2 / 4, 0.01)))
		pan.joints.Lower.C0, pan.joints.Upper.C0 = CFrame.lookAt((foot + knee) / 2, knee), CFrame.lookAt((knee + top) / 2, top)
		pan.joints.Head.C0 = CFrame.new(top)
	end
	-- Up to the wire over the track its car is on, or folded where there's none. at: at once. (rising: whether one's on its way.)
	local rising, risen = false, 0
	local function reachUp(train, its, at)
		local behind = 0
		for _, car in train.cars do
			for _, pan in its.pans do
				if pan.car == car then
					local leg = T.legAt(train, train.odo - behind - car.length / 2)
					local wire = leg and wires[leg.piece.owner]
					-- (the head's upper side touches it)
					local high = if wire then wire - car.box.Size.Y / 2 - pan.foot.Y - pan.joints.Head.Part1.Size.Y / 2 else pan.fold
					pan.to = math.clamp(high, pan.fold, 1.98 * pan.long)
					rising = rising or (not at and pan.to ~= pan.high)
					if at and pan.to ~= pan.high then
						pose(pan, pan.to)
					end
				end
			end
			behind += car.length + train.kind.gap
		end
	end

	-------------------- Where it goes --------------------

	-- Its next stop: which of its line's that is (0: the line has none).
	local function nextStop(train)
		for i, one in train.line and train.line.stops or NONE do
			if one.at >= (train.at or 0) - 1 then
				return i
			end
		end
		return if train.line and train.line.stops and train.line.stops[1] then 1 else 0
	end
	-- The last stop it comes to before it's back at one it has been at: the end of its line, or, on one that goes round, its next stop. from: that.
	local function goesTo(train, from)
		local line = train.line
		if from == 0 then
			return line and line.name
		end
		local stops = line.stops
		if line.loop then
			return stops[from].stop.name
		end
		local been, last = {}, nil
		for i = 0, #stops - 1 do
			local stop = stops[(from + i - 1) % #stops + 1].stop
			local id = stop.id or stop.name
			if been[id] then
				break
			end
			been[id], last = true, stop.name
		end
		return last
	end
	local function label(train, its)
		local from = if its.labels[1] then nextStop(train) else its.from
		if from == its.from then
			return -- (as before)
		end
		its.from = from
		local name = goesTo(train, from)
		if name and name ~= its.said then
			its.said = name
			local number = if train.kind and train.kind.tram then table.find(T.lines, train.line) else nil
			for _, one in its.labels do
				one.Text = if number then number .. " " .. name else name
			end
		end
	end

	-------------------- At work --------------------

	local function clear(train)
		for _, joints in looks[train] and looks[train].joints or {} do
			for _, joint in joints do
				moving[joint] = nil
			end
		end
		looks[train] = nil
	end
	-- What of a kind of car is done something with here, found once: as places in the list of all there is in its model, as copies have the same in the same order. { lamps ({
	-- at, what, ahead (it's at the model's front end), lights }), joints (its doors'), labels, smokes, pans ({ Lower, Upper, Head }: their joints) }.
	local plans = {}
	local function planOf(kind)
		local plan = plans[kind]
		if plan then
			return plan
		end
		plan = { lamps = {}, joints = {}, labels = {}, smokes = {}, pans = {} }
		plans[kind] = plan
		local model, box, places = kind.model, kind.model.PrimaryPart, {}
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and string.lower(d.Name) == "smoke" and not d:FindFirstChildOfClass("Smoke") then
				Instance.new("Smoke").Parent = d
			end
		end
		local all = model:GetDescendants()
		for i, d in all do
			places[d] = i
		end
		for i, d in all do
			if d:IsA("BasePart") then
				local what = if d == box then nil else lampIn(d.Name) or (if d.Parent ~= model then lampIn(d.Parent.Name) else nil)
				if what then
					local lamp = { at = i, what = what, ahead = box.CFrame:PointToObjectSpace(d.Position).Z < 0, lights = {} }
					for _, light in d:GetDescendants() do
						table.insert(lamp.lights, if light:IsA("Light") then places[light] else nil)
					end
					table.insert(plan.lamps, lamp)
				end
			elseif d:IsA("Weld") and d.Name == "DoorJoint" then
				table.insert(plan.joints, i)
			elseif d:IsA("TextLabel") and string.lower(d.Name) == "destination" then
				table.insert(plan.labels, i)
			elseif d:IsA("Smoke") then
				table.insert(plan.smokes, i)
			elseif d:IsA("Model") and d.Name == "Pantograph" then
				local pan = {}
				for _, joint in d:GetDescendants() do
					if joint:IsA("Weld") and joint.Name == "PantographJoint" then
						pan[joint.Part1.Name] = places[joint]
					end
				end
				table.insert(plan.pans, if pan.Lower and pan.Upper and pan.Head then pan else nil)
			end
		end
		return plan
	end
	local function fit(train)
		clear(train)
		local its = { model = train.model, lamps = {}, joints = {}, labels = {}, smokes = {}, opened = {}, solid = {}, pans = {} }
		looks[train] = its
		for _, car in train.cars do
			local plan, all = planOf(car.kind), car.all or car.model:GetDescendants()
			for _, one in plan.lamps do
				local part, lights = all[one.at], {}
				for i, k in one.lights do
					lights[i] = all[k]
				end
				table.insert(its.lamps, { car = car, part = part, what = one.what, own = { part.Material, part.Color }, state = "own", lights = lights, ahead = one.ahead })
			end
			its.joints[car] = {}
			for i, k in plan.joints do
				its.joints[car][i] = all[k]
				its.solid[all[k]] = all[k].Part1.CanCollide
			end
			for _, k in plan.labels do
				table.insert(its.labels, all[k])
			end
			for _, k in plan.smokes do
				table.insert(its.smokes, { smoke = all[k], opacity = all[k].Opacity, rises = all[k].RiseVelocity })
			end
			for _, one in plan.pans do
				table.insert(its.pans, pantographOf(car, { Lower = all[one.Lower], Upper = all[one.Upper], Head = all[one.Head] }))
			end
		end
		sounds(train, its)
		light(train, its)
		label(train, its)
		reachUp(train, its, true)
		if train.doors then
			doors(train, train.doors, true, true)
		end
	end

	-- (told of the same more than once: by whoever shows it, and by Bodies, which takes one out by itself, too, to make room for a nearer one)
	table.insert(T.on.shown, function(train, yes)
		if not yes or not train.model then
			clear(train)
		elseif not (train.cars[1] and train.cars[1].model) then
			return -- (something else than Bodies has put it there: it has nothing of what's done here)
		elseif not looks[train] or looks[train].model ~= train.model then
			fit(train)
		end
	end)
	table.insert(T.on.gone, clear)
	table.insert(T.on.doors, function(train, side, open)
		doors(train, side, open)
	end)
	table.insert(T.on.turned, function(train)
		if looks[train] then
			light(train, looks[train])
			label(train, looks[train])
		end
	end)
	table.insert(T.on.horn, horn)
	table.insert(T.on.left, function(train)
		horn(train, "Station")
	end)
	table.insert(T.on.changed, function(name)
		if name == "Lights" or name == "HornSound" or name == "DoorSound" or name == "RunningSound" then
			for train, its in looks do
				if name == "Lights" then
					light(train, its)
				else
					for _, old in { its.horn or false, its.door or false, its.runs or false } do
						if old then
							old:Destroy()
						end
					end
					sounds(train, its)
				end
			end
		end
	end)

	-- (as the game starts, before any of them is copied)
	local wired = false
	for _, kind in T.kinds do
		for _, car in { kind.front or false, kind.rear or false, kind.link or false, table.unpack(kind.middles or {}) } do
			wired = (car and car.model ~= nil and planOf(car).pans[1] ~= nil) or wired
		end
	end
	if wired then
		findWires()
	end

	local clock = math.huge
	table.insert(T.on.tick, function(dt)
		for joint, one in moving do
			one.left -= dt
			if one.left <= 0 then
				settle(joint, one)
			end
		end
		risen += dt
		if rising and risen > STEP then
			rising = false
			local by = RISES * math.min(risen, 2 * STEP)
			for _, its in looks do
				for _, pan in its.pans do
					if pan.to ~= pan.high then
						pose(pan, if pan.to > pan.high then math.min(pan.high + by, pan.to) else math.max(pan.high - by, pan.to))
						rising = rising or pan.to ~= pan.high
					end
				end
			end
			risen = 0
		end
		clock += dt
		if clock < 0.25 then
			return
		end
		clock = 0
		local hour = Lighting.ClockTime
		night = hour < 6.3 or hour > 17.7
		for train, its in looks do
			if its.lit ~= wanted() then
				light(train, its) -- (night has come, or day)
			end
			label(train, its)
			if its.pans[1] and next(wires) then
				reachUp(train, its)
			end
			local fast = math.clamp((train.speed or 0) / 30, 0, 1)
			if fast ~= its.fast then
				its.fast = fast
				for _, one in its.smokes do
					one.smoke.Opacity, one.smoke.RiseVelocity = one.opacity * (0.4 + 0.6 * fast), one.rises * (0.6 + 0.4 * fast)
				end
				if its.runs then
					its.runs.Volume, its.runs.PlaybackSpeed = 0.15 + 0.35 * fast, 0.7 + 0.5 * fast
				end
			end
		end
	end)
end
]==],
}
