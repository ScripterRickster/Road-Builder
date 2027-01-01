--[[
	RunBodies: A part of the script that runs trains (see TrainScript, whose header says what the parts share), a ModuleScript in that named Bodies: SOURCE is
	what it says. (TrainModels makes and takes in the models, and says what's in them by the same rules.)
]]

return {
	NAME = "Bodies",
	SOURCE = [==[
-- The trains' cars as they're seen: the models in ServerStorage > TrainModels made ready to be copied (their parts joined to an invisible box, bogies,
-- doors and seats found), put in the place while a player is near (TrainScript says when), moved to where the train is, and who rides in them.
-- A part of the script it's in, which starts it: T is what they all share. What it makes there: see the end of TrainScript's header.
--
-- A CAR'S MODEL: its front is its pivot's front; the rails are at its pivot, if that's right under it, else under its lowest part. If they're there, it goes by: parts or Models named Bogie (two; else
-- it rides as if on two, 15 % in from its ends), Floor, DoorLeft and DoorRight (see hang), Seats, Pantograph (see Look). What's named Coupler, Gangway or
-- Bellows reaches out to the next car: it doesn't count for how long the car is. Cars stand T.COUPLING studs apart, or as many as the train's attribute
-- Coupling says. Scripts and joints in it are left out.
-- What the players' own part (RiderScript) and Look go by: a car's doors hang on Welds named DoorJoint, a pantograph on PantographJoints; a train that fades
-- out has the attribute Fades = true, one that's to appear little by little Appears = true.
return function(T)
	local set, say = T.set, T.say
	local ServerStorage, Players = game:GetService("ServerStorage"), game:GetService("Players")
	local MOST = 60 -- how many cars are in the place at once, if there are more near players: those of the nearest trains
	local JOINS = { coupler = true, couplers = true, gangway = true, bellows = true }

	-- (in a tight bend the inner corners of two cars reach into one another: they're not to push each other off the track)
	local GROUP = "RoadBuilderTrains"
	local grouped = pcall(function()
		local PhysicsService = game:GetService("PhysicsService")
		PhysicsService:RegisterCollisionGroup(GROUP)
		PhysicsService:CollisionGroupSetCollidable(GROUP, GROUP, false)
	end)

	-------------------- The models --------------------

	local LEFT_OUT = { "LuaSourceContainer", "JointInstance", "WeldConstraint", "NoCollisionConstraint", "Constraint", "BodyMover" }

	-- (a name as it's compared: "Door_Left 2" is "doorleft")
	local function plain(name)
		return (string.gsub(string.lower(name), "%A", ""))
	end
	-- What of a front a part is, by its name or that of what it's in: "head" (a headlight), "cab" (a windshield, the driver's seat ...); nil: nothing. (TrainModels goes by the same names.)
	local function ofFront(part, car)
		local d = part
		while d and d ~= car do
			local name = plain(d.Name)
			local lamp = string.find(name, "light") or string.find(name, "lamp")
			if lamp and (string.find(name, "head") or string.find(name, "front")) then
				return "head"
			end
			for _, word in if lamp or string.find(name, "wheel") then {} else { "windshield", "windscreen", "driver", "^nose", "^cab", "cab$" } do
				-- (a cabin is where anybody sits)
				if string.find(name, word) and not (name == "cabin" or string.find(name, "^cabin[^t]") or string.find(name, "^cable")) then
					return "cab"
				end
			end
			d = d.Parent
		end
		return if part:IsA("VehicleSeat") then "cab" else nil
	end
	-- What a part is by its name, or that of a Model in the car it's in: "bogie", "doorleft" ...; and which that is, the outermost.
	local function called(part, car, names)
		local what, whole, d = nil, nil, part
		while d and d ~= car do
			local name = plain(d.Name)
			if names[name] then
				what, whole = name, d
			end
			d = d.Parent
		end
		return what, whole
	end

	-- How the doors on one side of a car open: parts that are one leaf (in one Model, or over one another) go together. A leaf slides along the car by its own
	-- length, away from the leaf it meets, or else to the car's middle; or by the attribute Slide (studs; more than 0: back; or a Vector3: to the car's
	-- right, up, back), or it turns in about its rear edge by the attribute Swing (degrees; less than 0: about its front edge). doors: { part, whole, x,
	-- low, high (from where to where along the car) }. Each gets shut and open: where it is seen from the box.
	local function hang(doors, box)
		table.sort(doors, function(a, b)
			return a.low < b.low
		end)
		local leaves = {}
		for _, door in doors do
			local leaf = nil
			for _, one in leaves do
				local both = math.min(one.high, door.high) - math.max(one.low, door.low)
				if one.whole == door.whole or both > 0.5 * math.min(one.high - one.low, door.high - door.low) then
					leaf = one
				end
			end
			if not leaf then
				leaf = { low = door.low, high = door.high, whole = door.whole }
				table.insert(leaves, leaf)
			end
			leaf.low, leaf.high = math.min(leaf.low, door.low), math.max(leaf.high, door.high)
			table.insert(leaf, door)
		end
		for i, leaf in leaves do
			local before, after = leaves[i - 1], leaves[i + 1]
			local long, slide, swing = leaf.high - leaf.low, nil, nil
			for _, door in ipairs(leaf) do
				slide = slide or door.part:GetAttribute("Slide") or door.whole:GetAttribute("Slide")
				swing = swing or door.part:GetAttribute("Swing") or door.whole:GetAttribute("Swing")
			end
			if type(slide) ~= "number" and typeof(slide) ~= "Vector3" then
				local meets = if after and after.low - leaf.high < 0.5 then -1 elseif before and leaf.low - before.high < 0.5 then 1 else 0
				slide = long * (if meets ~= 0 then meets elseif leaf.low + leaf.high <= 0 then 1 else -1)
			end
			for _, door in ipairs(leaf) do
				door.shut = box.CFrame:ToObjectSpace(door.part.CFrame)
				if type(swing) == "number" then
					local hinge = CFrame.new(door.x, 0, if swing > 0 then leaf.high else leaf.low)
					door.open = hinge * CFrame.Angles(0, math.rad(swing) * (if door.x > 0 then 1 else -1), 0) * hinge:Inverse() * door.shut
				else
					door.open = door.shut + (if type(slide) == "number" then Vector3.new(0, 0, slide) else slide)
				end
			end
		end
	end

	-- A car's model made ready to be copied: nothing in it that runs or holds it, its parts joined to an invisible box as big as what can be seen of it.
	-- Floor, walls and roof stay as solid as they are; what's under the floor isn't.
	local function prepare(model, tram)
		local copy = model:Clone() or error("its Archivable is off", 0)
		local pivot, parts = copy:GetPivot(), {}
		local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
		for _, d in copy:GetDescendants() do
			for _, class in LEFT_OUT do
				if d:IsA(class) then
					d:Destroy()
				end
			end
			if d:IsA("Humanoid") then
				d.EvaluateStateMachine = false -- (somebody who just sits there: they'd fall over, or die for want of a neck joint)
			elseif d:IsA("BasePart") then
				table.insert(parts, d)
				for i = 0, if d.Transparency < 1 and not JOINS[plain(d.Name)] then 7 else -1 do
					local corner = pivot:PointToObjectSpace(d.CFrame * (d.Size * Vector3.new(i % 2 - 0.5, i // 2 % 2 - 0.5, i // 4 - 0.5)))
					lo, hi = lo:Min(corner), hi:Max(corner)
				end
			end
		end
		if lo.Y > 0 and lo.Y < 1.5 then
			lo = Vector3.new(lo.X, 0, lo.Z)
		end
		local size = hi - lo
		if size.X < 0 then
			error("there's nothing in it that can be seen", 0)
		elseif size.Z < 4 then
			error("it's shorter than 4 studs", 0)
		end
		-- (on: the rails' tops under its middle)
		local on = pivot * CFrame.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
		local box = Instance.new("Part")
		box.Name, box.Size, box.CFrame = "CarBox", size, on * CFrame.new(0, size.Y / 2, 0)
		box.PivotOffset = CFrame.new(0, -size.Y / 2, 0)
		box.Transparency, box.CastShadow, box.CanCollide, box.CanTouch, box.CanQuery, box.RootPriority = 1, false, false, false, false, 127

		local bogies, seen, doors, floor, seats = {}, {}, { doorleft = {}, doorright = {} }, nil, 0
		local ends = { {}, {} } -- (what of a front there is at its front end, and at its rear: { head, cab })
		for _, part in parts do
			local at, turned = on:PointToObjectSpace(part.Position), on:VectorToObjectSpace(part.CFrame.XVector)
			local up, back = on:VectorToObjectSpace(part.CFrame.YVector), on:VectorToObjectSpace(part.CFrame.ZVector)
			local s = part.Size
			local high = (math.abs(turned.Y) * s.X + math.abs(up.Y) * s.Y + math.abs(back.Y) * s.Z) / 2
			local long = (math.abs(turned.Z) * s.X + math.abs(up.Z) * s.Y + math.abs(back.Z) * s.Z) / 2
			local what, whole = called(part, copy, { bogie = true, doorleft = true, doorright = true })
			if what == "bogie" then
				if not seen[whole] then
					seen[whole] = { 0, 0 }
					table.insert(bogies, seen[whole])
				end
				seen[whole][1] += at.Z * s.X * s.Y * s.Z
				seen[whole][2] += s.X * s.Y * s.Z
			elseif what then
				table.insert(doors[what], { part = part, whole = whole, x = at.X, low = at.Z - long, high = at.Z + long, bottom = at.Y - high })
			elseif plain(part.Name) == "floor" then
				floor = math.max(floor or 0, at.Y + high)
			end
			seats += if part:IsA("Seat") then 1 else 0
			local front = if math.abs(at.Z) > 0.15 * size.Z then ofFront(part, copy) else nil
			if front then
				ends[if at.Z < 0 then 1 else 2][front] = true
			end
			part:SetAttribute("CarTop", at.Y + high)
		end
		for _, list in doors do
			for _, door in list do
				floor = floor or door.bottom
			end
			hang(list, box)
		end
		floor = floor or (if tram then 1.1 else 3.5)
		-- (its bogies: from the first to the last; if that's hardly any way, or there's none: 15 % in from its ends)
		local front, rear = math.huge, -math.huge
		for _, at in bogies do
			front, rear = math.min(front, at[1] / at[2]), math.max(rear, at[1] / at[2])
		end
		if rear - front < 0.25 * size.Z then
			front, rear = -0.35 * size.Z, 0.35 * size.Z
		end
		for name, z in { Front = front, Rear = rear } do
			local at = Instance.new("Attachment")
			at.Name, at.CFrame, at.Parent = name, CFrame.new(0, -size.Y / 2, z), box
		end

		for _, part in parts do
			part.Anchored, part.Massless = false, true
			if grouped then
				part.CollisionGroup = GROUP
			end
			if not part:IsA("Seat") then
				part.CanTouch = false
			end
			if part:GetAttribute("CarTop") < floor - 0.05 then
				part.CanCollide = false
			end
			if not part.CanCollide then
				part.CanQuery = false -- (what nobody can bump into needn't be looked at by whoever looks what's in a place)
			end
			part:SetAttribute("CarTop", nil)
			local side = called(part, copy, { pantograph = true })
			if side then
				local weld = Instance.new("Weld")
				weld.Name, weld.Part0, weld.Part1, weld.C0 = "PantographJoint", box, part, box.CFrame:ToObjectSpace(part.CFrame)
				weld.Parent = part
			end
			for name, list in doors do
				for _, door in list do
					if door.part == part then
						-- (a door hangs on a joint that can be moved: it says where it's shut and where open, for whoever moves it: see Look)
						local weld = Instance.new("Weld")
						weld.Name, weld.Part0, weld.Part1, weld.C0, side = "DoorJoint", box, part, door.shut, name
						-- (whatever it's called: a train that has been turned round has its DoorLeft on the right)
						weld:SetAttribute("Side", if door.x < -0.5 or (door.x <= 0.5 and name == "doorleft") then "Left" else "Right")
						weld:SetAttribute("Shut", door.shut)
						weld:SetAttribute("Open", door.open)
						weld:SetAttribute("Along", (door.low + door.high + size.Z) / 2) -- (how far behind the car's front end)
						weld.Parent = part
					end
				end
			end
			if not side then
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1, weld.Parent = box, part, box
			end
		end
		box.Parent = copy
		copy.PrimaryPart = box
		copy.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		copy:AddTag("Train") -- (signals and crossings go by it)
		if tram then
			copy:SetAttribute("TrafficVehicle", true) -- (and AI cars by this)
		end
		return {
			name = model.Name, model = copy, length = size.Z, width = size.X, high = size.Y, front = size.Z / 2 + front, rear = size.Z / 2 + rear, floor = floor,
			doors = #doors.doorleft + #doors.doorright, seats = seats, ends = ends,
			-- (from the middle between its bogies, on the rails, to its box: up, and forward)
			lift = size.Y / 2, shift = (front + rear) / 2,
		}
	end

	T.kinds = {}
	local function loadModels()
		local folder = ServerStorage:FindFirstChild(set.ModelsFolder, true) -- (or the one Road Builder made, whatever it's called now)
		for _, d in if folder then {} else ServerStorage:GetDescendants() do
			folder = folder or (if d:GetAttribute("RoadBuilderTrainModels") then d else nil)
		end
		for _, train in if folder then folder:GetChildren() else {} do
			if not train:IsA("Model") then
				continue
			end
			local says, name = train:GetAttribute("Tram"), string.lower(train.Name)
			local tram = if type(says) == "boolean" then says else string.find(name, "tram") ~= nil or string.find(name, "streetcar") ~= nil
			local front = train:FindFirstChild("Front")
			local gap = train:GetAttribute("Coupling")
			local kind = {
				name = train.Name, tram = tram, stops = train:GetAttribute("Stops") ~= false, middles = {}, width = 0, high = 0,
				gap = if type(gap) == "number" and gap == gap then gap else T.COUPLING,
			}
			local ok, why = pcall(function()
				local function ready(model)
					T.rest()
					local car = prepare(model, tram)
					kind.width, kind.high = math.max(kind.width, car.width), math.max(kind.high, car.high)
					return car
				end
				if not (front and front:IsA("Model")) then
					front = train -- (one car, put there by hand)
				end
				kind.front = ready(front)
				local one, other = train:GetAttribute("OneWay"), front:GetAttribute("OneWay")
				kind.oneWay = if one == true or other == true then true elseif one == false or other == false then false else nil
				for _, d in if front ~= train then train:GetChildren() else {} do
					local what = if d:IsA("Model") then plain(d.Name) else ""
					if what == "middle" then
						table.insert(kind.middles, ready(d))
					elseif what == "rear" then
						kind.rear = ready(d)
					elseif what == "link" then
						kind.link = ready(d)
					end
				end
				kind.middle = kind.middles[1]
			end)
			if ok then
				T.kinds[train.Name] = kind
			else
				say("the train " .. train.Name .. " can't be used: " .. tostring(why))
			end
		end
		-- (if there's none at all, Lines says so)
	end

	-- The cars of a train of one of those kinds, `count` of them, and how long they are together: its front, those in the middle in turn, its rear (none:
	-- the front turned round, or, of a train that goes one way, one more from the middle); its links between them, if it has any, don't count.
	function T.makeUp(kind, count)
		local cars, length, turn = {}, 0, 0
		kind = if type(kind) == "string" then T.kinds[kind] else kind
		if not kind then
			return cars, length
		end
		local function add(model, turned)
			if kind.link and cars[1] and model ~= kind.link then
				add(kind.link)
			end
			length += if cars[1] then kind.gap else 0
			table.insert(cars, {
				kind = model, length = model.length, turned = turned or false, front = if turned then model.length - model.rear else model.front,
				rear = if turned then model.length - model.front else model.rear,
			})
			length += model.length
		end
		local function middle()
			turn += 1
			return kind.middles[(turn - 1) % math.max(#kind.middles, 1) + 1] or kind.rear or kind.front
		end
		add(kind.front)
		for _ = 1, count - 2 do
			add(middle())
		end
		if count >= 2 then
			if kind.rear then
				add(kind.rear)
			elseif kind.oneWay and kind.middle then
				add(middle())
			else
				add(kind.front, true)
			end
		end
		return cars, length
	end
	-- Whether a train has its front at one end only: as its attribute OneWay says; without that, if there are headlights or a cab at one of its ends and none at the other.
	function T.oneEnded(train)
		local first, last, says = train.cars[1], train.cars[#train.cars], train.kind.oneWay
		local a, b = first.kind.ends[if first.turned then 2 else 1], last.kind.ends[if last.turned then 1 else 2]
		return if says ~= nil then says else a.head ~= b.head or a.cab ~= b.cab
	end

	-------------------- Where they are --------------------

	-- A train's track at that odo: where, which way it goes on there, which way is up. Off either end of what it knows: straight on.
	local function trackAt(train, odo)
		local leg, s = T.legAt(train, odo)
		if not leg then
			leg = train.legs[#train.legs]
			if not leg then
				return nil
			end
			s = if leg.way > 0 then odo - leg.from else leg.piece.length - (odo - leg.from)
		end
		local p, look, up = T.spot(leg.piece, s)
		local over = if s < 0 then s elseif s > leg.piece.length then s - leg.piece.length else 0
		return p + look * over, look * leg.way, up
	end

	-- What's straight of a piece of track, by its segments (the i-th: from its point i to the next): the stretch each is part of, all its points on one line, as level across: { from,
	-- to (along the piece), at (where it begins), look, up, turned ({ [1], [-1] }: how a car stands that looks along it, or back) }. Worked out once, as a train first comes there.
	local stretches = setmetatable({}, { __mode = "k" })
	local function stretchesOf(piece)
		local list, at, up, far = {}, piece.at, piece.up, piece.far
		local i, n = 1, #at
		while i < n do
			local k, long = i + 1, far[i + 1] - far[i]
			local look = (at[k] - at[i]) / math.max(long, 1e-6)
			while k < n and (at[i] + look * (far[k + 1] - far[i]) - at[k + 1]).Magnitude < 0.005 and (up[k + 1] - up[i]).Magnitude < 0.0005 do
				k += 1
			end
			look = (at[k] - at[i]).Unit
			local right = look:Cross(up[i]).Unit
			local over = right:Cross(look)
			local one = {
				from = far[i], to = far[k], at = at[i], look = look, up = over,
				turned = { [1] = CFrame.fromMatrix(Vector3.zero, right, over, -look), [-1] = CFrame.fromMatrix(Vector3.zero, -right, over, look) },
			}
			for m = i, k - 1 do
				list[m] = one
			end
			i = k
		end
		stretches[piece] = list
		return list
	end
	-- The segment of a piece that's s studs along it (hint: where it was the last time); off either end: the first, the last.
	local function segmentAt(piece, s, hint)
		local far = piece.far
		local last = #far - 1
		if hint and hint <= last and far[hint] <= s then
			if s <= far[hint + 1] then
				return hint
			elseif hint < last and s <= far[hint + 2] then
				return hint + 1
			end
		elseif hint and hint > 1 and hint <= last and far[hint - 1] <= s then
			return hint - 1
		end
		local low, high = 1, last + 1
		while high - low > 1 do
			local middle = (low + high) // 2
			if far[middle] <= s then
				low = middle
			else
				high = middle
			end
		end
		return low
	end
	-- (for others: how far along its piece the track runs straight on from there, before it and behind)
	function T.straight(piece, s)
		local one = (stretches[piece] or stretchesOf(piece))[segmentAt(piece, s)]
		return one.from, one.to
	end
	-- Where a piece is s studs along it (off its ends: straight on), and which way is up there; i: the segment.
	local function on(piece, s, i)
		local at, far = piece.at, piece.far
		local a, long = at[i], math.max(far[i + 1] - far[i], 1e-6)
		local up, next_ = piece.up[i], piece.up[i + 1]
		return a + (at[i + 1] - a) * ((s - far[i]) / long), if up == next_ then up else up:Lerp(next_, math.clamp((s - far[i]) / long, 0, 1)).Unit
	end

	-- Puts a train's cars where they are now: each on the track under both its bogies. (Nothing's done for one that hasn't moved; and on straight track how a car stands
	-- doesn't change, so that's not said again.)
	function T.place(train)
		local odo, legs, inPlace = train.odo, train.legs, train.model ~= nil and train.model.Parent ~= nil
		if odo == train.placed or not legs[1] then
			return
		end
		train.placed = odo
		local behind, k, gap = 0, math.min(train.fore or #legs, #legs), train.kind.gap
		for _, car in train.cars do
			local box = car.box
			if box then
				-- (its two bogies: the leg each is on, and how far along that's piece)
				local x, y = odo - behind - car.front, odo - behind - car.rear
				while k > 1 and x <= legs[k - 1].to do
					k -= 1
				end
				local leg, m = legs[k], k
				while m > 1 and y <= legs[m - 1].to do
					m -= 1
				end
				local other = legs[m]
				local piece, last = leg.piece, other.piece
				local s = if leg.way > 0 then x - leg.from else piece.length - (x - leg.from)
				local r = if other.way > 0 then y - other.from else last.length - (y - other.from)
				local i, j = segmentAt(piece, s, car.i), segmentAt(last, r, car.j)
				car.i, car.j = i, j
				local straight = (stretches[piece] or stretchesOf(piece))[i]
				local shift, lift = car.kind.shift, car.kind.lift
				local place, turned = nil, nil
				if piece == last and leg.way == other.way and straight == stretches[piece][j] then
					local way = if car.turned then -leg.way else leg.way
					place = straight.at + straight.look * ((s + r) / 2 - straight.from + way * shift) + straight.up * lift
					turned = straight.turned[way]
				else
					local a, up = on(piece, s, i)
					local b, upB = on(last, r, j)
					local look, far = a - b, car.rear - car.front
					if look.Magnitude > far / 2 then
						look = look.Unit
					else
						-- (the track doubles back: it can't stand like that)
						look = (piece.at[i + 1] - piece.at[i]).Unit * leg.way
						b = a - look * far
					end
					local right = look:Cross(up + upB).Unit
					local over = right:Cross(look)
					if car.turned then
						look, right = -look, -right
					end
					place = (a + b) / 2 + look * shift + over * lift
					turned = CFrame.fromMatrix(Vector3.zero, right, over, -look)
				end
				if car.pull then
					car.pull.Position = place
					if car.stands ~= turned then
						car.turn.CFrame = turned
					end
				elseif inPlace then
					box.CFrame = turned + place -- (what's joined to it goes along)
				else
					car.model:PivotTo((turned + place) * box.PivotOffset)
				end
				car.stands = turned
			end
			behind += car.length + gap
		end
	end

	-------------------- In the place --------------------

	-- The folder they're all in: made with the first of them.
	local holder = nil
	local function home()
		if not holder then
			holder = Instance.new("Folder")
			holder.Name = set.TrainsFolder
			holder:SetAttribute("RoadBuilderTrainCars", true)
			holder:SetAttribute("Ride", set.Ride) -- (the players' part goes by it)
			holder.Parent = workspace
		end
		return holder
	end

	-- What a train says of itself, for a game's own scripts: its model's attributes. (says: what they are.)
	local function put(train, name, value)
		if train.says[name] ~= value then
			train.says[name] = value
			train.model:SetAttribute(name, value)
		end
	end
	local function tell(train)
		local stop = train.stop
		stop = stop and (stop.stop or stop)
		put(train, "Line", train.line and train.line.name or "")
		put(train, "Speed", math.round(train.speed or 0))
		put(train, "State", train.state or "Waiting")
		put(train, "Next", stop and stop.name or "")
	end

	-- (moved by the server, whoever is near it or sits in it)
	local function own(car)
		pcall(car.box.SetNetworkOwner, car.box, nil)
	end

	-- Where a kind of car's seats are in the list of all there is in its model: copies have the same in the same order.
	local function seatsOf(kind)
		if not kind.seated then
			kind.seated = {}
			for i, d in kind.model:GetDescendants() do
				table.insert(kind.seated, if d:IsA("Seat") then i else nil)
			end
		end
		return kind.seated
	end

	local showing, fading = {}, {}
	-- How far a train is from the player nearest to it.
	local function awayFrom(train)
		local at, least = trackAt(train, train.odo - train.length / 2), math.huge
		for _, player in if at then Players:GetPlayers() else {} do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			least = if root then math.min(least, (root.Position - at).Magnitude) else least
		end
		return least
	end
	-- Whether there's room for a train's cars among the MOST there may be: if not, those of the one furthest off make way, if it's further off than this one.
	local function room(train)
		local count, furthest, far = #train.cars, nil, awayFrom(train) + 100
		for other in showing do
			count += #other.cars
			local away = awayFrom(other)
			if away > far then
				furthest, far = other, away
			end
		end
		if count > MOST and count > #train.cars and furthest then
			count -= #furthest.cars
			T.show(furthest, false)
		end
		return count <= MOST or count == #train.cars
	end

	-- Puts a train's cars in the place, or takes them out. (Round the players there are MOST cars at once: a train there's no room for stays out.)
	function T.show(train, yes)
		if yes == (train.model ~= nil) then
			return
		elseif not yes then
			T.tell("shown", train, false)
			train.model:Destroy()
			train.model, showing[train] = nil, nil
			for _, car in train.cars do
				car.model, car.box, car.pull, car.turn, car.stands = nil, nil, nil, nil, nil
			end
			return
		elseif set.ShowWithin > 0 and not room(train) then
			return
		end
		local model = Instance.new("Model")
		model.Name = if train.kind then train.kind.name else "Train"
		for i, car in train.cars do
			car.model = car.kind.model:Clone()
			car.model.Name = "Car" .. i
			car.all = car.model:GetDescendants() -- (for what's looked up in it, here and in Look, while it's put there)
			car.box = car.model.PrimaryPart
			car.box.Anchored = set.MoveBy == "Anchored"
			car.model.Parent = model
		end
		train.model, showing[train], train.says, train.placed = model, true, {}, nil
		T.place(train)
		tell(train)
		model:SetAttribute("Doors", "Closed")
		if fading[train] then
			fading[train] = nil
			model:SetAttribute("Appears", true)
		end
		model.Parent = home()
		for _, car in train.cars do
			for _, i in seatsOf(car.kind) do
				car.all[i].Disabled = not set.Ride
			end
			if not car.box.Anchored then
				local at, pull, turn = Instance.new("Attachment"), Instance.new("AlignPosition"), Instance.new("AlignOrientation")
				at.Name = "Middle"
				pull.Mode, turn.Mode = Enum.PositionAlignmentMode.OneAttachment, Enum.OrientationAlignmentMode.OneAttachment
				pull.MaxForce, pull.MaxVelocity, turn.MaxTorque, turn.MaxAngularVelocity = math.huge, math.huge, math.huge, math.huge
				pull.Responsiveness, turn.Responsiveness = 100, 100
				pull.Position, turn.CFrame = car.box.Position, car.stands
				at.Parent, pull.Attachment0, turn.Attachment0, pull.Parent, turn.Parent = car.box, at, at, car.box, car.box
				car.pull, car.turn = pull, turn
				local ahead = car.box.CFrame.LookVector * (if car.turned then -1 else 1)
				car.box.AssemblyLinearVelocity = ahead * (train.speed or 0)
				own(car)
				-- (the engine gives a car to whoever sits down in it first)
				for _, i in seatsOf(car.kind) do
					car.all[i]:GetPropertyChangedSignal("Occupant"):Connect(function()
						if car.box and car.box.Parent then
							own(car)
						end
					end)
				end
			end
		end
		T.tell("shown", train, true)
		for _, car in train.cars do
			car.all = nil
		end
	end

	-- The players who ride in it: whoever sits in it, or is within one of its cars (all: or on its roof, or between two of them).
	function T.riders(train, all)
		local list = {}
		for _, player in if train.model then Players:GetPlayers() else {} do
			local body = player.Character
			local root, human = body and body:FindFirstChild("HumanoidRootPart"), body and body:FindFirstChildOfClass("Humanoid")
			local inside = human and human.SeatPart and human.SeatPart:IsDescendantOf(train.model)
			local near = root and not inside and (root.Position - train.cars[1].box.Position).Magnitude < 1.2 * train.length + 40
			for _, car in if near then train.cars else {} do
				local at, half = car.box.CFrame:PointToObjectSpace(root.Position), car.box.Size / 2
				if math.abs(at.X) < half.X and math.abs(at.Z) < half.Z + train.kind.gap / 2 and at.Y > (if all then 0 else car.kind.floor) - half.Y
					and at.Y < half.Y + (if all then 5 else 0) then
					inside = true
					break
				end
			end
			table.insert(list, if inside then player else nil)
		end
		return list
	end

	local told = 0
	table.insert(T.on.tick, function(dt)
		told += dt
		if told > 0.25 then
			told = 0
			for train in showing do
				tell(train)
			end
		end
	end)
	-- (a tram that goes over to its line's other track, or a train that's turned round: the players' part fades it out, and in again where it comes back)
	table.insert(T.on.fade, function(train, gone)
		if gone then
			fading[train] = true
			if train.model then
				train.model:SetAttribute("Fades", true)
			end
		else
			fading[train] = nil
		end
	end)
	table.insert(T.on.gone, function(train)
		fading[train] = nil
		if train.model then
			T.show(train, false)
		end
	end)
	table.insert(T.on.changed, function(name)
		if not holder then
			return
		elseif name == "TrainsFolder" then
			holder.Name = set.TrainsFolder
		elseif name == "MoveBy" or name == "Ride" then
			holder:SetAttribute("Ride", set.Ride)
			for _, train in T.trains do
				if train.model then
					T.show(train, false)
					T.show(train, true)
				end
			end
		end
	end)
	loadModels()
	return true
end
]==],
}
