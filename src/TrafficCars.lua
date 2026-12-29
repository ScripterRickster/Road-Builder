--[[
	TrafficCars: The car models traffic is made of (AI Traffic tab), kept in the place in a folder in ServerStorage, where the driving
	script (see TrafficScript) takes them from: folder finds or makes it, use puts copies of the user's own models in it, example
	puts in ready-made ones (sedans and pickups in a few colors and a bus, of plain Parts). A car's front is its pivot's front (-Z),
	and it stands on its lowest part. None of them records an undo step: whoever calls them does.
]]

local TrafficCars: any = {}

local ServerStorage = game:GetService("ServerStorage")

-- what says a folder is the one for car models, and a model in it one of the examples
local MARK, EXAMPLE = "RoadBuilderTraffic", "RoadBuilderExample"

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

-- Puts copies of the Models among `models` in the folder; returns how many. (One that's in there already stays the only one of it.)
function TrafficCars.use(models: { any }, set: any): number
	local cars, empty = {}, nil
	for _, model in models do
		if model:IsA("Model") then
			if model:FindFirstChildWhichIsA("BasePart", true) then
				table.insert(cars, model)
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

local function color(c: { number }): any
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- One being built: its Model, and add(name, size, where its middle is, color or "Paint": the car's own, turned, class), whose first part is
-- its body. Its front is to -Z, the road at y = 0.
local function newCar(name: string, paint: { number }): (any, any)
	local model: any = Instance.new("Model")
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

local SHAPES: { [string]: (string, { number }) -> any } = {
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

-- Puts the example cars in the folder, in place of those there; returns how many.
function TrafficCars.example(set: any): number
	local folder = TrafficCars.folder(set, true)
	for _, d in folder:GetChildren() do
		if d:GetAttribute(EXAMPLE) ~= nil then
			d:Destroy()
		end
	end
	for _, car in EXAMPLES do
		SHAPES[car.shape](car.name, car.paint).Parent = folder
	end
	return #EXAMPLES
end

return TrafficCars
