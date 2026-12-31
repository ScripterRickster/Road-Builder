--[[
	TrafficCars: The car models traffic is made of (AI Traffic tab), kept in the place in a folder in ServerStorage, where the driving
	script (see TrafficScript) takes them from: folder finds or makes it, use puts copies of the user's own models in it, example
	puts in ready-made ones (sedans and pickups in a few colors and a bus, of plain Parts), more others besides (a truck, a van, a
	taxi, a police car, an ambulance and a fire engine). A car's front is its pivot's front (-Z), and it stands on its lowest part. Its
	turn signals are there, but not to be seen until they're lit (see DriverLamps). None of them records an undo step: whoever calls
	them does.
]]

local TrafficCars: any = {}

local ServerStorage = game:GetService("ServerStorage")

-- what says a folder is the one for car models, and a model in it one of the examples (true: see example; MORE: see more)
local MARK, EXAMPLE, MORE = "RoadBuilderTraffic", "RoadBuilderExample", "More"

--------------------------------------------------------------------------------
-- The folder, and models of one's own
--------------------------------------------------------------------------------

-- The car models' folder; if there's none, nil, or a new one (make). One the user made by hand under the name in settings `set` counts too.
function TrafficCars.folder(set: any, make: boolean?): any
	local name = if set.TrafficCarsFolder ~= "" then set.TrafficCarsFolder else "TrafficCars"
	local found: any = nil
	for _, d in ServerStorage:GetDescendants() :: { any } do
		if d:IsA("Folder") and d:GetAttribute(MARK) ~= nil then
			found = d
			break
		end
	end
	if not found then
		local own = ServerStorage:FindFirstChild(name)
		found = if own and own:IsA("Folder") then own else nil
	end
	if not make then
		return found
	end
	if not found then
		found = Instance.new("Folder")
		found.Parent = ServerStorage
	end
	found:SetAttribute(MARK, 1)
	found.Name = name
	return found
end

-- Whether a model's attributes say that it's a car.
local function saysCar(model: any): boolean
	for _, name in { "Kind", "Share", "SpeedPercent", "Style", "Siren", "CallShare", "Bus" } do
		if model:GetAttribute(name) ~= nil then
			return true
		end
	end
	return model:GetAttribute(EXAMPLE) ~= nil
end
-- Where a model stands, seen from above: its middle, two directions, along its biggest part and across, and how far it reaches along each.
local function outline(model: any): any
	local parts: { any }, main = {}, nil :: any
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
			main = if not main or d.Size.Magnitude > main.Size.Magnitude then d else main
		end
	end
	local look = main.CFrame.LookVector
	look = if math.abs(look.Y) > 0.9 then main.CFrame.UpVector else look
	look = Vector3.new(look.X, 0, look.Z).Unit
	local axes, middle, half = { look, Vector3.new(-look.Z, 0, look.X) }, Vector3.zero, {}
	for i, axis in axes do
		local low, high = math.huge, -math.huge
		for _, d in parts do
			for k = 0, 7 do
				local at = (d.CFrame * (d.Size * Vector3.new(k % 2 - 0.5, k // 2 % 2 - 0.5, k // 4 - 0.5))):Dot(axis)
				low, high = math.min(low, at), math.max(high, at)
			end
		end
		middle, half[i] = middle + axis * (low + high) / 2, (high - low) / 2
	end
	return { middle = middle, axes = axes, half = half }
end
local function apart(a: any, b: any, least: number): boolean
	for _, of in { a, b } do
		for _, axis in of.axes do
			local gap = math.abs((a.middle - b.middle):Dot(axis))
			for _, one in { a, b } do
				gap -= one.half[1] * math.abs(one.axes[1]:Dot(axis)) + one.half[2] * math.abs(one.axes[2]:Dot(axis))
			end
			if gap > least then
				return true
			end
		end
	end
	return false
end
-- The cars a model is: itself; or, if it's only a group of them (made with Ctrl+G, say), those in it. A group has no parts of its own (nor any in
-- folders), nothing says what kind of car it is, and those in it say of themselves that they're cars, or stand apart from one another (further than a
-- truck and its trailer do, unless all of it is wider than any car).
function TrafficCars.carsIn(model: any): { any }
	local inside: { any }, said = {}, 0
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
	local group = #inside > 0 and not saysCar(model) and said >= math.min(#inside, 2)
	if not group and #inside > 1 and not saysCar(model) then
		local outlines: { any }, all = {}, outline(model)
		local least = if math.min(all.half[1], all.half[2]) > 6.5 then 0.3 else 2 -- (13 studs)
		group = true
		for i, d in inside do
			outlines[i] = outline(d)
			for k = 1, i - 1 do
				group = group and apart(outlines[i], outlines[k], least)
			end
		end
	end
	local cars: { any } = {}
	for _, d in if group then inside else {} do
		for _, car in TrafficCars.carsIn(d) do
			table.insert(cars, car)
		end
	end
	return if group then cars else { model }
end

-- An error, if what's selected (d) is something Road Builder built, part of that, or has some of it in it: that's no car.
function TrafficCars.refuse(d: any)
	local own, at = nil :: any, d
	while at and at ~= game do
		own = if at:GetAttribute("RoadBuilderId") then at else own
		at = at.Parent
	end
	for _, inside in if d:IsA("Model") and d ~= workspace then d:GetDescendants() else {} do
		own = own or (if inside:GetAttribute("RoadBuilderId") then inside else nil)
	end
	if own then
		error(string.format("'%s' is something Road Builder built, so it can't be a car: select a model of a car.", own.Name), 0)
	end
end

-- Puts copies of the Models among `models` in the folder (of a group of cars, each car); returns how many. (One that's in there already stays the
-- only one of it.)
function TrafficCars.use(models: { any }, set: any): number
	local cars: { any }, empty = {}, nil
	for _, model in models do
		TrafficCars.refuse(model)
		if model:IsA("Model") and model ~= workspace then
			if model:FindFirstChildWhichIsA("BasePart", true) then
				for _, car in TrafficCars.carsIn(model) do
					table.insert(cars, car)
				end
			else
				empty = model.Name
			end
		end
	end
	if #cars == 0 then
		error(if empty then "There are no parts in " .. empty .. ", so it can't be a car."
			else "Select one or more car models first (each a Model, its pivot's front the car's front).", 0)
	end
	local folder = TrafficCars.folder(set, true)
	for _, model in cars do
		if not model:IsDescendantOf(folder) then
			local copy: any = model:Clone()
			if not copy then
				error(model.Name .. " can't be copied: its Archivable is turned off.", 0)
			end
			copy:SetAttribute(EXAMPLE, nil)
			copy.Parent = folder
		end
	end
	return #cars
end

--------------------------------------------------------------------------------
-- The example cars
--------------------------------------------------------------------------------

local BLACK, DARK, GREY, SILVER = { 28, 28, 30 }, { 58, 60, 64 }, { 120, 122, 126 }, { 190, 192, 196 }
local GLASS, HEADLIGHT, TAILLIGHT, AMBER = { 42, 52, 62 }, { 255, 247, 220 }, { 214, 30, 30 }, { 255, 170, 40 }
local WHITE, RED, BLUE = { 236, 236, 232 }, { 186, 28, 32 }, { 36, 84, 190 }

local function color(c: { number }): any
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- One being built: its Model (on: one that's there already, to put more on), and add(name, size, where its middle is, color or "Paint": the
-- car's own, turned, class), whose first part is its body. Its front is to -Z, the road at y = 0.
local function newCar(name: string, paint: { number }, on: any?): (any, any)
	local model: any = on or Instance.new("Model")
	model.Name = name
	model:SetAttribute(EXAMPLE, true)
	local function add(what: string, size: any, at: any, look: any, turned: any?, class: string?): any
		local p: any = Instance.new(class or "Part")
		p.Name = what
		p.Size = size
		p.CFrame = CFrame.new(at) * (turned or CFrame.identity)
		p.Anchored = true
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Color = color(if look == "Paint" then paint else look)
		p.Material = if look == GLASS then Enum.Material.Glass
			elseif look == HEADLIGHT or look == TAILLIGHT or look == AMBER then Enum.Material.Neon
			else Enum.Material.SmoothPlastic
		p.Parent = model
		model.PrimaryPart = model.PrimaryPart or p
		return p
	end
	return model, add
end

-- (a wedge's thin end is to its front: turned round, to its back)
local BACK = CFrame.Angles(0, math.pi, 0)

-- Two pairs of wheels, `across` apart from middle to middle, their axles at `front` and `back`.
local function wheels(add: any, across: number, front: number, back: number, high: number, wide: number)
	for _, z in { front, back } do
		for _, side in { -1, 1 } do
			local x = side * across / 2
			add("Wheel", Vector3.new(wide, high, high), Vector3.new(x, high / 2, z), BLACK).Shape = Enum.PartType.Cylinder
			add("Hub", Vector3.new(wide + 0.1, high * 0.5, high * 0.5), Vector3.new(x, high / 2, z), SILVER).Shape = Enum.PartType.Cylinder
		end
	end
end
-- A pair of lights at one end of a car.
local function lights(add: any, what: string, look: any, across: number, y: number, z: number, wide: number, high: number)
	for _, side in { -1, 1 } do
		add(what, Vector3.new(wide, high, 0.2), Vector3.new(side * across / 2, y, z), look)
	end
end

-- Its turn signals, two at each end, `across` apart: hidden, until the driving script lights them.
local function signals(add: any, across: number, front: any, back: any, wide: number, high: number)
	for _, at in { front, back } do
		for _, side in { -1, 1 } do
			local lamp = add(if side < 0 then "LeftSignal" else "RightSignal", Vector3.new(wide, high, 0.2),
				Vector3.new(side * across / 2, at.Y, at.Z), AMBER)
			lamp.Transparency, lamp.CastShadow = 1, false
		end
	end
end
-- A siren's lights, one on either side of the middle: red on the left, blue on the right. more: the others of its light bar, and those elsewhere on it.
local function siren(add: any, across: number, y: number, z: number, size: any, more: boolean?)
	add(if more then "SirenRed" else "Siren", size, Vector3.new(-across / 2, y, z), { 205, 32, 36 })
	add(if more then "SirenBlue" else "Siren", size, Vector3.new(across / 2, y, z), { 34, 74, 214 })
end

local SHAPES: { [string]: (string, { number }) -> any } = {}
SHAPES = {
	Sedan = function(name: string, paint: { number }): any
		local model, add = newCar(name, paint)
		add("Body", Vector3.new(6.4, 1.5, 14.6), Vector3.new(0, 1.55, 0), "Paint")
		add("Deck", Vector3.new(6.2, 0.7, 9.7), Vector3.new(0, 2.65, 2.35), "Paint")
		add("Hood", Vector3.new(6.2, 0.7, 4.7), Vector3.new(0, 2.65, -4.85), "Paint", nil, "WedgePart")
		add("Windshield", Vector3.new(5.7, 1.5, 2.7), Vector3.new(0, 3.75, -1.25), GLASS, nil, "WedgePart")
		add("Cabin", Vector3.new(5.7, 1.5, 3.8), Vector3.new(0, 3.75, 2), GLASS)
		add("RearWindow", Vector3.new(5.7, 1.5, 2.1), Vector3.new(0, 3.75, 4.95), GLASS, BACK, "WedgePart")
		add("Roof", Vector3.new(5.5, 0.22, 4.2), Vector3.new(0, 4.6, 1.95), "Paint")
		add("Bumper", Vector3.new(6.5, 0.6, 0.5), Vector3.new(0, 1.1, -7.25), DARK)
		add("Bumper", Vector3.new(6.5, 0.6, 0.5), Vector3.new(0, 1.1, 7.25), DARK)
		add("Grille", Vector3.new(2.4, 0.5, 0.2), Vector3.new(0, 1.85, -7.25), BLACK)
		lights(add, "Headlight", HEADLIGHT, 4.7, 1.9, -7.25, 1.3, 0.45)
		lights(add, "Taillight", TAILLIGHT, 4.7, 1.95, 7.25, 1.3, 0.45)
		wheels(add, 5.7, -4.6, 4.6, 2.3, 0.9)
		signals(add, 5.5, Vector3.new(0, 1.55, -7.28), Vector3.new(0, 1.55, 7.28), 0.7, 0.26)
		return model
	end,
	Pickup = function(name: string, paint: { number }): any
		local model, add = newCar(name, paint)
		add("Body", Vector3.new(6.8, 1.5, 16.6), Vector3.new(0, 2.05, 0), "Paint")
		add("Hood", Vector3.new(6.6, 1.1, 5), Vector3.new(0, 3.35, -5.7), "Paint")
		add("Cab", Vector3.new(6.6, 1.1, 5), Vector3.new(0, 3.35, -0.7), "Paint")
		add("Windshield", Vector3.new(6.1, 1.7, 1.7), Vector3.new(0, 4.75, -2.35), GLASS, nil, "WedgePart")
		add("Cabin", Vector3.new(6.1, 1.7, 3.3), Vector3.new(0, 4.75, 0.15), GLASS)
		add("Roof", Vector3.new(5.9, 0.25, 3.5), Vector3.new(0, 5.7, 0.05), "Paint")
		add("Bed", Vector3.new(5.9, 0.2, 6.3), Vector3.new(0, 2.9, 4.95), BLACK)
		for _, side in { -1, 1 } do
			add("BedSide", Vector3.new(0.4, 1.1, 6.5), Vector3.new(side * 3.1, 3.35, 5.05), "Paint")
		end
		add("Tailgate", Vector3.new(6.6, 1.1, 0.4), Vector3.new(0, 3.35, 8.1), "Paint")
		add("Bumper", Vector3.new(6.9, 0.7, 0.6), Vector3.new(0, 1.5, -8.3), GREY)
		add("Bumper", Vector3.new(6.9, 0.7, 0.6), Vector3.new(0, 1.5, 8.3), GREY)
		add("Grille", Vector3.new(3, 0.8, 0.2), Vector3.new(0, 3.3, -8.25), BLACK)
		lights(add, "Headlight", HEADLIGHT, 5.1, 3.35, -8.25, 1.2, 0.6)
		lights(add, "Taillight", TAILLIGHT, 6.1, 3.3, 8.3, 0.5, 0.9)
		wheels(add, 5.9, -5.3, 5.3, 2.9, 1)
		signals(add, 5.7, Vector3.new(0, 2.6, -8.3), Vector3.new(0, 2.5, 8.3), 0.8, 0.3)
		return model
	end,
	Bus = function(name: string, paint: { number }): any
		local model, add = newCar(name, paint)
		model:SetAttribute("Bus", true)
		add("Body", Vector3.new(8, 3.1, 35.6), Vector3.new(0, 2.75, 0), "Paint")
		add("Windows", Vector3.new(7.8, 2.9, 35.3), Vector3.new(0, 5.75, 0), GLASS)
		add("Top", Vector3.new(8, 1.5, 35.6), Vector3.new(0, 7.95, 0), "Paint")
		add("Roof", Vector3.new(7.2, 0.5, 34), Vector3.new(0, 8.95, 0), SILVER)
		for _, z in { -11.5, -4, 3.5, 11 } do
			add("Pillar", Vector3.new(7.96, 2.9, 0.6), Vector3.new(0, 5.75, z), "Paint")
		end
		add("Windshield", Vector3.new(7.2, 3.9, 0.3), Vector3.new(0, 5.3, -17.75), GLASS)
		add("Sign", Vector3.new(4.6, 0.8, 0.3), Vector3.new(0, 7.95, -17.75), AMBER)
		for _, z in { -14.6, -0.3 } do
			add("Door", Vector3.new(0.3, 5.7, 3.4), Vector3.new(3.95, 4.35, z), GLASS)
		end
		add("Bumper", Vector3.new(8.1, 0.8, 0.5), Vector3.new(0, 1.4, -17.75), DARK)
		lights(add, "Headlight", HEADLIGHT, 6, 2.6, -17.8, 1.3, 0.7)
		lights(add, "Taillight", TAILLIGHT, 6.6, 3.2, 17.8, 0.8, 1.2)
		wheels(add, 7, -11.6, 11.2, 3.3, 1.1)
		signals(add, 6.6, Vector3.new(0, 3.14, -17.8), Vector3.new(0, 4.05, 17.8), 0.8, 0.28)
		return model
	end,

	-- (the others: see more)
	Taxi = function(name: string, paint: { number }): any
		local model = SHAPES.Sedan(name, paint)
		local _, add = newCar(name, paint, model)
		add("Stripe", Vector3.new(6.46, 0.3, 9.4), Vector3.new(0, 2.1, 0.4), BLACK)
		add("TaxiSign", Vector3.new(2.3, 0.55, 0.8), Vector3.new(0, 4.98, 1.4), HEADLIGHT)
		return model
	end,
	Police = function(name: string, paint: { number }): any
		local model = SHAPES.Sedan(name, paint)
		local _, add = newCar(name, paint, model)
		add("Doors", Vector3.new(6.46, 1.9, 5.4), Vector3.new(0, 1.92, 1.3), WHITE)
		add("SirenBase", Vector3.new(4.8, 0.16, 1), Vector3.new(0, 4.79, 1.4), DARK)
		add("SirenMiddle", Vector3.new(0.7, 0.3, 0.8), Vector3.new(0, 5.02, 1.4), GREY)
		siren(add, 3.5, 5.05, 1.4, Vector3.new(1.2, 0.36, 0.9))
		siren(add, 1.5, 5.05, 1.4, Vector3.new(0.7, 0.36, 0.9), true)
		siren(add, 1.5, 2.3, -7.3, Vector3.new(0.7, 0.24, 0.2), true)
		siren(add, 2.4, 3.13, 6.9, Vector3.new(0.9, 0.26, 0.5), true)
		return model
	end,
	Van = function(name: string, paint: { number }): any
		local model, add = newCar(name, paint)
		add("Body", Vector3.new(7, 2, 17.6), Vector3.new(0, 2.1, 0), "Paint")
		add("Top", Vector3.new(6.8, 3.9, 11.5), Vector3.new(0, 5.02, 2.95), "Paint")
		add("Dash", Vector3.new(6.7, 1, 3.2), Vector3.new(0, 3.6, -4.2), "Paint")
		add("Hood", Vector3.new(6.7, 1, 2.9), Vector3.new(0, 3.6, -7.2), "Paint", nil, "WedgePart")
		add("Windshield", Vector3.new(6.4, 2.7, 2.7), Vector3.new(0, 5.42, -4.12), GLASS, nil, "WedgePart")
		add("SideWindows", Vector3.new(6.88, 1.6, 2.4), Vector3.new(0, 5.6, -1.4), GLASS)
		add("RearWindows", Vector3.new(5.2, 1.4, 0.2), Vector3.new(0, 5.7, 8.68), GLASS)
		add("Roof", Vector3.new(6.2, 0.24, 10.6), Vector3.new(0, 7.06, 3), SILVER)
		add("Bumper", Vector3.new(7.1, 0.7, 0.5), Vector3.new(0, 1.3, -8.75), DARK)
		add("Bumper", Vector3.new(7.1, 0.7, 0.5), Vector3.new(0, 1.3, 8.75), DARK)
		add("Grille", Vector3.new(2.8, 0.6, 0.2), Vector3.new(0, 2.5, -8.75), BLACK)
		lights(add, "Headlight", HEADLIGHT, 5.2, 2.5, -8.75, 1.3, 0.6)
		lights(add, "Taillight", TAILLIGHT, 6.2, 3.7, 8.7, 0.5, 1.3)
		wheels(add, 6.1, -5.6, 5.4, 2.7, 1)
		signals(add, 5.8, Vector3.new(0, 1.95, -8.75), Vector3.new(0, 2.6, 8.75), 0.8, 0.28)
		return model
	end,
	Truck = function(name: string, paint: { number }): any
		local model, add = newCar(name, paint)
		add("Frame", Vector3.new(5, 0.9, 26.4), Vector3.new(0, 2.25, 0), DARK)
		add("Cab", Vector3.new(7.4, 2.8, 6.4), Vector3.new(0, 3.3, -10.3), "Paint")
		add("Windshield", Vector3.new(7, 2.3, 1.5), Vector3.new(0, 5.85, -12.5), GLASS, nil, "WedgePart")
		add("Cabin", Vector3.new(7, 2.3, 4.2), Vector3.new(0, 5.85, -9.65), GLASS)
		add("Roof", Vector3.new(7.2, 0.3, 4.6), Vector3.new(0, 7.15, -9.55), "Paint")
		add("Deflector", Vector3.new(6.8, 2.6, 3.4), Vector3.new(0, 8.6, -8.9), "Paint", nil, "WedgePart")
		add("Box", Vector3.new(7.8, 7.6, 19.6), Vector3.new(0, 6.5, 3.6), WHITE)
		add("Stripe", Vector3.new(7.88, 1.3, 19.68), Vector3.new(0, 4.2, 3.6), "Paint")
		add("DoorGap", Vector3.new(0.16, 7, 0.1), Vector3.new(0, 6.5, 13.42), GREY)
		add("Bumper", Vector3.new(7.5, 0.9, 0.6), Vector3.new(0, 1.8, -13.5), DARK)
		add("Bumper", Vector3.new(7.6, 0.9, 0.5), Vector3.new(0, 2.05, 13.25), DARK)
		add("Grille", Vector3.new(4, 1.3, 0.2), Vector3.new(0, 3.5, -13.5), BLACK)
		lights(add, "Headlight", HEADLIGHT, 5.9, 3, -13.5, 1.1, 0.7)
		lights(add, "Taillight", TAILLIGHT, 6.4, 2.05, 13.5, 0.9, 0.5)
		wheels(add, 6.6, -9.9, 8.6, 3.4, 1.2)
		signals(add, 5.9, Vector3.new(0, 2.45, -13.5), Vector3.new(0, 2.05, 13.52), 0.8, 0.28)
		return model
	end,
	Ambulance = function(name: string, paint: { number }): any
		local model, add = newCar(name, paint)
		add("Body", Vector3.new(7, 1.9, 20), Vector3.new(0, 2.15, 0), "Paint")
		add("Cab", Vector3.new(6.8, 1.1, 8.2), Vector3.new(0, 3.65, -5.9), "Paint")
		add("Windshield", Vector3.new(6.4, 2.1, 2.2), Vector3.new(0, 5.25, -5.6), GLASS, nil, "WedgePart")
		add("Cabin", Vector3.new(6.4, 2.1, 2.7), Vector3.new(0, 5.25, -3.15), GLASS)
		add("Roof", Vector3.new(6.6, 0.26, 3), Vector3.new(0, 6.42, -3.1), "Paint")
		add("Box", Vector3.new(7.4, 6, 12), Vector3.new(0, 5.7, 4.05), "Paint")
		add("Stripe", Vector3.new(7.48, 0.8, 12.08), Vector3.new(0, 4.4, 4.05), RED)
		add("Stripe", Vector3.new(7.08, 0.45, 20.08), Vector3.new(0, 2.5, 0), RED)
		add("Sign", Vector3.new(7.48, 2, 0.6), Vector3.new(0, 6.9, 4.05), BLUE)
		add("Sign", Vector3.new(7.48, 0.6, 2), Vector3.new(0, 6.9, 4.05), BLUE)
		add("DoorGap", Vector3.new(0.14, 5, 0.1), Vector3.new(0, 5.9, 10.09), GREY)
		add("SirenBase", Vector3.new(6.8, 0.14, 1), Vector3.new(0, 8.75, -1.3), DARK)
		add("SirenMiddle", Vector3.new(1.3, 0.26, 0.8), Vector3.new(0, 8.93, -1.3), GREY)
		siren(add, 5, 8.95, -1.3, Vector3.new(1.6, 0.34, 0.9))
		siren(add, 2.3, 8.95, -1.3, Vector3.new(0.9, 0.34, 0.9), true)
		siren(add, 6, 8.2, 10.08, Vector3.new(0.9, 0.5, 0.2), true)
		siren(add, 4.4, 2.6, -10.03, Vector3.new(0.7, 0.28, 0.2), true)
		add("Bumper", Vector3.new(7.1, 0.7, 0.5), Vector3.new(0, 1.4, -10), DARK)
		add("Bumper", Vector3.new(7.1, 0.7, 0.5), Vector3.new(0, 1.4, 10.1), DARK)
		add("Grille", Vector3.new(3.2, 0.9, 0.2), Vector3.new(0, 3.35, -9.98), BLACK)
		lights(add, "Headlight", HEADLIGHT, 5.3, 3.4, -9.98, 1.2, 0.6)
		lights(add, "Taillight", TAILLIGHT, 6, 3.4, 10.05, 0.8, 0.8)
		wheels(add, 6.3, -6.3, 5.9, 2.9, 1)
		signals(add, 5.5, Vector3.new(0, 2.93, -9.98), Vector3.new(0, 2, 10.1), 0.8, 0.26)
		return model
	end,
	FireEngine = function(name: string, paint: { number }): any
		local model, add = newCar(name, paint)
		add("Frame", Vector3.new(7.4, 1, 32), Vector3.new(0, 1.9, 0), DARK)
		add("Cab", Vector3.new(8, 3.2, 9), Vector3.new(0, 3.1, -11.8), "Paint")
		add("Windows", Vector3.new(7.8, 2.5, 8.7), Vector3.new(0, 5.95, -11.8), GLASS)
		add("Pillar", Vector3.new(7.96, 2.5, 0.5), Vector3.new(0, 5.95, -11.9), "Paint")
		add("Pillar", Vector3.new(7.96, 2.5, 0.5), Vector3.new(0, 5.95, -7.6), "Paint")
		add("Roof", Vector3.new(8, 0.9, 9), Vector3.new(0, 7.6, -11.8), "Paint")
		add("Pump", Vector3.new(7.6, 5.6, 3), Vector3.new(0, 4.4, -5.8), SILVER)
		add("Body", Vector3.new(8, 6.4, 20.6), Vector3.new(0, 4.8, 6), "Paint")
		add("Shutters", Vector3.new(8.08, 3.3, 18.6), Vector3.new(0, 5.6, 6), SILVER)
		for _, z in { -0.1, 6, 12.1 } do
			add("Divider", Vector3.new(8.12, 3.3, 0.5), Vector3.new(0, 5.6, z), "Paint")
		end
		add("Stripe", Vector3.new(8.1, 0.5, 32.7), Vector3.new(0, 3.1, 0), WHITE)
		for _, side in { -1, 1 } do
			add("Ladder", Vector3.new(0.3, 0.4, 19), Vector3.new(side * 1.2, 8.3, 5.6), SILVER)
		end
		for _, z in { -1, 5.6, 12.2 } do
			add("Rung", Vector3.new(2.4, 0.2, 0.3), Vector3.new(0, 8.3, z), SILVER)
		end
		add("SirenBase", Vector3.new(7.2, 0.14, 1.2), Vector3.new(0, 8.11, -14.4), DARK)
		add("SirenMiddle", Vector3.new(1.4, 0.32, 0.9), Vector3.new(0, 8.34, -14.4), GREY)
		siren(add, 5.3, 8.39, -14.4, Vector3.new(1.7, 0.42, 1.1))
		siren(add, 2.4, 8.39, -14.4, Vector3.new(1, 0.42, 1.1), true)
		siren(add, 6.4, 7.4, 16.34, Vector3.new(1, 0.6, 0.2), true)
		siren(add, 2.8, 2.8, -16.42, Vector3.new(0.9, 0.34, 0.2), true)
		add("Bumper", Vector3.new(8.1, 1.1, 0.9), Vector3.new(0, 1.9, -16.5), SILVER)
		add("Bumper", Vector3.new(8, 0.8, 0.5), Vector3.new(0, 1.7, 16.4), SILVER)
		add("Grille", Vector3.new(3.8, 1.2, 0.2), Vector3.new(0, 3.9, -16.32), BLACK)
		lights(add, "Headlight", HEADLIGHT, 6, 3.95, -16.32, 1.3, 0.7)
		lights(add, "Taillight", TAILLIGHT, 6.6, 4.3, 16.34, 0.8, 1)
		wheels(add, 6.9, -11.4, 9.6, 3.7, 1.3)
		signals(add, 6, Vector3.new(0, 2.8, -16.42), Vector3.new(0, 2.5, 16.42), 1, 0.3)
		return model
	end,
}

local EXAMPLES = {
	{ name = "Red Sedan", shape = "Sedan", paint = { 178, 34, 38 } },
	{ name = "Blue Sedan", shape = "Sedan", paint = { 34, 76, 140 } },
	{ name = "White Sedan", shape = "Sedan", paint = { 226, 228, 230 } },
	{ name = "Green Sedan", shape = "Sedan", paint = { 46, 98, 78 } },
	{ name = "White Pickup", shape = "Pickup", paint = { 214, 214, 210 } },
	{ name = "Black Pickup", shape = "Pickup", paint = { 40, 42, 46 } },
	{ name = "Sand Pickup", shape = "Pickup", paint = { 196, 150, 60 } },
	{ name = "City Bus", shape = "Bus", paint = { 206, 52, 44 } },
}

-- (the others: what kind each is, and how common, in percent of the rest)
local OTHERS = {
	{ name = "Delivery Van", shape = "Van", paint = { 52, 104, 150 } },
	{ name = "Box Truck", shape = "Truck", paint = { 38, 92, 160 }, kind = "Truck", share = 60 },
	{ name = "Taxi", shape = "Taxi", paint = { 240, 186, 30 }, kind = "Taxi" },
	{ name = "Police Car", shape = "Police", paint = { 26, 30, 40 }, kind = "Emergency", share = 30 },
	{ name = "Ambulance", shape = "Ambulance", paint = WHITE, kind = "Emergency", share = 20 },
	{ name = "Fire Engine", shape = "FireEngine", paint = RED, kind = "Emergency", share = 15 },
}

-- Puts example cars (cars; mark: which of the two lists) in the folder, in place of those of that list there; returns how many.
local function put(set: any, cars: { any }, mark: any): number
	local folder = TrafficCars.folder(set, true)
	for _, d in folder:GetChildren() do
		if d:GetAttribute(EXAMPLE) == mark then
			d:Destroy()
		end
	end
	for _, car in cars do
		local model = SHAPES[car.shape](car.name, car.paint)
		model:SetAttribute(EXAMPLE, mark)
		model:SetAttribute("Kind", car.kind)
		model:SetAttribute("Share", car.share)
		model.Parent = folder
	end
	return #cars
end

-- Puts the example cars in the folder, in place of those there; returns how many.
function TrafficCars.example(set: any): number
	return put(set, EXAMPLES, true)
end
-- Puts the others in (a van, a truck, a taxi, and three emergency vehicles, the rarest); returns how many.
function TrafficCars.more(set: any): number
	return put(set, OTHERS, MORE)
end

return TrafficCars
