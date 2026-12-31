--[[
	DriverVehicles: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Vehicles: SOURCE is what it says.
]]

return {
	NAME = "Vehicles",
	SOURCE = [==[
-- The cars' models: those in the folder in ServerStorage, made ready to be copied; what each is like; and each car's own, put on the road.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local set, say, cars = T.set, T.say, T.cars
	local ServerStorage = game:GetService("ServerStorage")
	local LONG = T.LONG

	-------------------- What each model is like --------------------

	-- A model's attributes say it: Kind ("Car", "Truck", "Bus", "Taxi", "Emergency"; without it, one with Bus = true or "bus" in its name is a bus,
	-- any other a car), Share (how often there's one of it, in percent of what there'd be), SpeedPercent (how fast it goes, in percent of what it
	-- would), Style ("Normal", "Calm", "Aggressive"). They may change while the game runs: cars that come in from then on go by it.
	local KINDS = { Car = true, Truck = true, Bus = true, Taxi = true, Emergency = true }
	-- (how each style drives, times what the others do: pace: how fast; push: how briskly; gap: how much room it leaves)
	local STYLES = { Calm = { pace = 0.9, push = 0.75, gap = 1.3 }, Aggressive = { pace = 1.1, push = 1.25, gap = 0.75 } }

	local function readKind(kind, model)
		local function percent(name, least, most)
			local given = model:GetAttribute(name)
			return if type(given) == "number" and given == given then math.clamp(given, least, most) else 100
		end
		local given, style = model:GetAttribute("Kind"), model:GetAttribute("Style")
		local bus = model:GetAttribute("Bus") == true or string.find(string.lower(model.Name), "bus") ~= nil
		kind.kind = if KINDS[given] then given elseif bus then "Bus" else "Car"
		kind.bus = kind.kind == "Bus"
		kind.share, kind.speed = percent("Share", 0, 1000), percent("SpeedPercent", 10, 300)
		kind.style = if STYLES[style] then style else "Normal"
		kind.calls = percent("CallShare", 0, 1000) -- (how often one of it is called somewhere, in percent of the other emergency vehicles: see Calls)
	end

	-- One of the models, picked by how common each is; nil: there's none, or none is to come.
	-- (T.needKind: the kind that's asked for next, "Emergency" say, till one of it has come: see Calls)
	local function pickKind()
		local kinds, total, uneven = T.kinds, 0, false
		if T.needKind then
			local asked = {}
			for _, kind in kinds do
				table.insert(asked, if kind.kind == T.needKind and kind.share > 0 then kind else nil)
			end
			kinds = if asked[1] then asked else kinds
		end
		for _, kind in kinds do
			total += kind.share
			uneven = uneven or kind.share ~= kinds[1].share
		end
		if not uneven and (total > 0 or #kinds == 0) then
			return kinds[math.random(math.max(#kinds, 1))]
		end
		local at, pick = math.random() * total, nil
		for _, kind in if total > 0 then kinds else {} do
			pick = if kind.share > 0 and at >= 0 then kind else pick
			at -= kind.share
		end
		return pick
	end

	-- Gives a new car what it's like by its model (see car in Cars): as the model says, and if its style isn't Normal a little of its own
	-- besides, up to 5 % either way.
	local function nature(car)
		local style, base = STYLES[car.kind.style], car.kind.speed / 100
		car.pace, car.push, car.gap, car.rush = base, 1, 1, if base > 1 then base else nil
		if style then
			car.pace *= style.pace * (0.95 + 0.1 * math.random())
			car.push = style.push * (0.95 + 0.1 * math.random())
			car.gap = style.gap * (0.95 + 0.1 * math.random())
		end
		car.scale = car.pace / (car.rush or 1)
	end

	-------------------- The car models --------------------

	-- Whether a model's attributes say that it's a car.
	local function saysCar(model)
		for _, name in { "Kind", "Share", "SpeedPercent", "Style", "Siren", "Bus", "CallShare" } do
			if model:GetAttribute(name) ~= nil then
				return true
			end
		end
		return model:GetAttribute("RoadBuilderExample") ~= nil
	end
	-- The cars a model is: itself; or, if it's only a group of them, those in it. A group has no parts of its own (nor any in folders), nothing says what
	-- kind of car it is, but those in it say of themselves that they're cars.
	local function carsIn(model)
		local inside, said = {}, 0
		for _, d in model:GetDescendants() do
			if (d:IsA("BasePart") or d:IsA("Model")) and d:FindFirstAncestorWhichIsA("Model") == model then
				if d:IsA("BasePart") then
					return { model }
				elseif d:FindFirstChildWhichIsA("BasePart", true) then
					table.insert(inside, d)
					said += if saysCar(d) then 1 else 0
				end
			end
		end
		if #inside == 0 or said < math.min(#inside, 2) or saysCar(model) then
			return { model }
		end
		local found = {}
		for _, d in inside do
			for _, car in carsIn(d) do
				table.insert(found, car)
			end
		end
		return found
	end

	local LEFT_OUT = { "LuaSourceContainer", "JointInstance", "WeldConstraint", "NoCollisionConstraint", "Constraint", "BodyMover" }

	-- (what the copies say of themselves: in the game a siren that's on counts whatever has it, on a model only for an emergency vehicle)
	local function tellCopies(kind, model)
		kind.model:SetAttribute("Kind", kind.kind)
		kind.model:SetAttribute("Siren", if kind.kind == "Emergency" then model:GetAttribute("Siren") else nil)
	end

	-- A car model made ready to be copied: nothing left in it that runs or holds it, its parts joined to an invisible box round what can be seen
	-- of it, the only thing of it that bumps into anything (its underside a little off the road, so that it never scrapes).
	local function prepare(model)
		local copy = model:Clone() or error("its Archivable is off", 0)
		local pivot, parts, meshes = copy:GetPivot(), {}, false
		local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge -- (how far it reaches from its pivot: to its right, up and back)
		for _, d in copy:GetDescendants() do
			for _, class in LEFT_OUT do
				if d:IsA(class) then
					d:Destroy()
				end
			end
			meshes = meshes or (d:IsA("SpecialMesh") and d.MeshType == Enum.MeshType.FileMesh)
			if d:IsA("Humanoid") then
				d.EvaluateStateMachine = false -- (somebody in the car just sits there: they'd fall over, or die for want of a neck joint)
			elseif d:IsA("BasePart") then
				table.insert(parts, d)
				for i = 0, if d.Transparency < 1 then 7 else -1 do
					local corner = d.CFrame * (d.Size * Vector3.new(i % 2 - 0.5, i // 2 % 2 - 0.5, i // 4 - 0.5))
					lo, hi = lo:Min(pivot:PointToObjectSpace(corner)), hi:Max(pivot:PointToObjectSpace(corner))
				end
			end
		end
		local size, middle = hi - lo, (lo + hi) / 2
		if size.X < 0 then
			error("there's nothing in it that can be seen", 0)
		elseif meshes and size.Z < 6 then
			say("the car model " .. model.Name .. " is made of SpecialMeshes, whose real size a script can't tell: cars may drive into it. Use MeshParts")
		end
		local raised = math.min(math.clamp(size.Z * 0.08, 0.6, 3), size.Y / 2) -- (enough to get over the top of a hill)
		local box = Instance.new("Part")
		box.Name, box.Size = "CarBox", Vector3.new(size.X, size.Y - raised, size.Z)
		box.CFrame = pivot * CFrame.new(middle.X, middle.Y + raised / 2, middle.Z)
		box.Transparency, box.CastShadow, box.RootPriority = 1, false, 127
		for _, part in parts do
			part.Anchored, part.CanCollide, part.CanTouch, part.Massless = false, false, false, true
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1, weld.Parent = box, part, box
		end
		box.Parent = copy
		copy.PrimaryPart = box
		-- (frame: where the car's middle is, on the ground, from its box's, for what's added to it: see Lamps)
		local kind = {
			model = copy, length = size.Z, width = size.X, high = size.Y, lift = (size.Y + raised) / 2, size = if size.Z > LONG then 2 else 1,
			frame = CFrame.new(0, -(size.Y + raised) / 2, 0),
		}
		readKind(kind, model)
		tellCopies(kind, model)
		return kind
	end

	T.kinds, T.sizes = {}, {} -- (sizes: how wide and long the biggest of the cars are, and of the long ones, if there are any)
	local listens = {} -- (to the models' attributes)
	local function loadModels()
		for _, connection in listens do
			connection:Disconnect()
		end
		table.clear(listens)
		local folder = ServerStorage:FindFirstChild(set.CarsFolder, true) -- (or the one Road Builder made, whatever it's called now)
		for _, d in if folder then {} else ServerStorage:GetDescendants() do
			folder = folder or (if d:GetAttribute("RoadBuilderTraffic") then d else nil)
		end
		T.kinds, T.sizes = {}, { { width = 0, length = 0 } }
		for _, d in if folder then folder:GetDescendants() else {} do
			for _, model in if d:IsA("Model") and not d:FindFirstAncestorWhichIsA("Model") then carsIn(d) else {} do
				local ok, kind = pcall(prepare, model)
				if ok then
					local size = T.sizes[kind.size] or kind
					T.sizes[kind.size] = { width = math.max(size.width, kind.width), length = math.max(size.length, kind.length) }
					table.insert(T.kinds, kind)
					table.insert(listens, model.AttributeChanged:Connect(function(name)
						kind.model:SetAttribute(name, model:GetAttribute(name))
						readKind(kind, model)
						tellCopies(kind, model)
						if T.roadsChanged then
							T.roadsChanged() -- (it may be one now that may drive elsewhere)
						end
					end))
				else
					say("the car model " .. model.Name .. " can't be used: " .. tostring(kind))
				end
			end
		end
		if #T.kinds == 0 then
			say("no cars drive, as there are no car models in the folder " .. set.CarsFolder .. " in ServerStorage. Put your own there, or the "
				.. "example cars")
		end
	end

	-- Makes a car's model and puts it on the road.
	local function mount(car)
		car.model = car.kind.model:Clone()
		car.box = car.model.PrimaryPart
		car.box.Anchored = set.MoveBy == "Anchored"
		T.move(car)
		car.model.Parent = T.holder
		if not car.box.Anchored then
			local at, pull, turn = Instance.new("Attachment"), Instance.new("AlignPosition"), Instance.new("AlignOrientation")
			pull.Mode, turn.Mode = Enum.PositionAlignmentMode.OneAttachment, Enum.OrientationAlignmentMode.OneAttachment
			pull.MaxForce, pull.MaxVelocity, turn.MaxTorque, turn.MaxAngularVelocity = math.huge, math.huge, math.huge, math.huge
			pull.Responsiveness, turn.Responsiveness = 100, 100
			pull.Position, turn.CFrame = car.box.Position, car.box.CFrame
			at.Parent, pull.Attachment0, turn.Attachment0, pull.Parent, turn.Parent = car.box, at, at, car.box, car.box
			car.pull, car.turn = pull, turn
			car.box.AssemblyLinearVelocity = car.box.CFrame.LookVector * car.speed
			pcall(car.box.SetNetworkOwner, car.box, nil) -- (moved by the server, whoever is near it)
		end
		T.tell("made", car)
	end

	-- What a car says of itself: its model's attributes Road (the name of the road it's on) and Speed (studs a second), for a game's own scripts.
	-- Each is looked at four times a second.
	local turn, due = 0, 0
	table.insert(T.on.tick, function(dt)
		due = math.min(due + #cars * dt * 4, #cars)
		while due >= 1 do
			due -= 1
			turn = turn % #cars + 1
			local car = cars[turn]
			local speed, road = math.round(car.speed), if T.roadInfo then T.roadInfo(car.head.way) else nil
			if car.model and speed ~= car.toldSpeed then
				car.toldSpeed = speed
				car.model:SetAttribute("Speed", speed)
			end
			if car.model and road and road ~= car.toldRoad then
				car.toldRoad = road
				car.model:SetAttribute("Road", road.folder.Name)
			end
		end
	end)

	T.loadModels, T.mount, T.pickKind, T.nature = loadModels, mount, pickKind, nature
end
]==],
}
