--[[
	PeopleModels: The models of the people who walk on the walking paths (AI Cars tab), kept in the place in a folder in ServerStorage, where the driving
	script takes them from (see DriverPeople): use puts copies of the user's own models in it, examples ready-made ones: four simple people of plain Parts, with
	joints named as in an R6 character, so that their arms and legs swing. A person's front is its pivot's front (-Z), and it stands on its lowest part.
]]

local Config = require(script.Parent.Config)
local RoadData = require(script.Parent.RoadData)

local S = Config.S
local ServerStorage = game:GetService("ServerStorage")

local PeopleModels: any = {}

-- what says a folder is the one for people, and a model in it one of the examples
local MARK, EXAMPLE = "RoadBuilderPeople", "RoadBuilderExample"

-- The people's folder; if there's none, nil, or a new one (make). One the user made by hand under the name in settings `set` counts too.
function PeopleModels.folder(set: any, make: boolean?): any
	local name = if type(set.TrafficPeopleFolder) == "string" and set.TrafficPeopleFolder ~= "" then set.TrafficPeopleFolder else "TrafficPeople"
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

-- Puts copies of the Models among `list` (what's selected) in the folder, for people to look like; one undo step.
function PeopleModels.use(ui: any, list: { any })
	local people, empty = {}, nil
	for _, model in list do
		-- (what Road Builder built itself, or a piece of it, is nobody)
		local m = model
		while m and m ~= game do
			if m:GetAttribute(RoadData.ID_ATTR) ~= nil then
				error(m.Name .. " is something Road Builder built, so it can't be a person: select models of people alone.", 0)
			end
			m = m.Parent
		end
		if model:IsA("Model") then
			if model:FindFirstChildWhichIsA("BasePart", true) then
				table.insert(people, model)
			else
				empty = model.Name
			end
		end
	end
	if #people == 0 then
		error(if empty then "There are no parts in " .. empty .. ", so it can't be a person."
			else "Select one or more models of people first (each a Model, its pivot's front the way it looks).", 0)
	end
	local folder: any = nil
	ui.record("Use Selected Models As People", function()
		folder = PeopleModels.folder(S, true)
		for _, model in people do
			if not model:IsDescendantOf(folder) then
				local copy: any = model:Clone()
				if not copy then
					error(model.Name .. " can't be copied: its Archivable is turned off.", 0)
				end
				copy:SetAttribute(EXAMPLE, nil)
				copy.Parent = folder
			end
		end
	end)
	ui.setStatus(string.format("%s in ServerStorage > %s now, for people on the walking paths to look like.",
		if #people == 1 then people[1].Name .. " is" else tostring(#people) .. " models are", folder.Name))
end

local function color(c: { number }): any
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- One of the example people: looks: { name, skin, top, sleeves (nil: bare arms), legs, shoes, hair, style ("Short", "Long", "Cap", "Bun"), high (how
-- tall, as a share of 5 studs), extra ("Bag", "Backpack") }. It stands on y = 0, its front to -Z.
local function person(looks: any): any
	local model: any = Instance.new("Model")
	model.Name = looks.name
	model:SetAttribute(EXAMPLE, true)
	local k = looks.high or 1
	local function part(name: string, size: any, at: any, c: { number }, shape: any?, parent: any?): any
		local p: any = Instance.new("Part")
		p.Name = name
		p.Size = size * k
		p.CFrame = CFrame.new(at * k)
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Material, p.Color = Enum.Material.SmoothPlastic, color(c)
		if shape then
			p.Shape = shape
		end
		p.Anchored, p.CanCollide = true, parent == nil
		p.Parent = parent or model
		return p
	end
	-- (a joint as an R6 character's: where part `b` turns about point `at`)
	local function joint(name: string, a: any, b: any, at: any)
		local m: any = Instance.new("Motor6D")
		m.Name = name
		m.Part0, m.Part1 = a, b
		local frame = CFrame.new(at * k)
		m.C0, m.C1 = a.CFrame:ToObjectSpace(frame), b.CFrame:ToObjectSpace(frame)
		m.Parent = a
	end
	local function weld(a: any, b: any)
		local w: any = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = a, b
		w.Parent = b
	end
	local torso = part("Torso", Vector3.new(1.2, 1.75, 0.7), Vector3.new(0, 2.95, 0), looks.top)
	model.PrimaryPart = torso
	local hips = part("Hips", Vector3.new(1.16, 0.3, 0.68), Vector3.new(0, 1.98, 0), looks.legs)
	weld(torso, hips)
	local head = part("Head", Vector3.new(0.85, 1.0, 0.9), Vector3.new(0, 4.45, 0), looks.skin)
	joint("Neck", torso, head, Vector3.new(0, 3.85, 0))
	weld(torso, part("Collar", Vector3.new(0.45, 0.25, 0.45), Vector3.new(0, 3.9, 0), looks.skin))
	for _, side in { -1, 1 } do
		local word = if side < 0 then "Left" else "Right"
		local arm = part(word .. " Arm", Vector3.new(0.36, 1.7, 0.45), Vector3.new(side * 0.79, 2.93, 0), looks.sleeves or looks.skin)
		joint(word .. " Shoulder", torso, arm, Vector3.new(side * 0.72, 3.6, 0))
		weld(arm, part("Hand", Vector3.new(0.32, 0.3, 0.4), Vector3.new(side * 0.79, 1.95, 0), looks.skin))
		if not looks.sleeves then
			weld(arm, part("Sleeve", Vector3.new(0.4, 0.65, 0.5), Vector3.new(side * 0.79, 3.5, 0), looks.top))
		end
		local leg = part(word .. " Leg", Vector3.new(0.52, 1.75, 0.58), Vector3.new(side * 0.3, 1.13, 0), looks.legs)
		joint(word .. " Hip", torso, leg, Vector3.new(side * 0.3, 1.95, 0))
		weld(leg, part("Shoe", Vector3.new(0.55, 0.28, 0.95), Vector3.new(side * 0.3, 0.14, -0.14), looks.shoes))
	end
	-- its hair, and its eyes, so that one can see which way it looks
	for _, side in { -1, 1 } do
		weld(head, part("Eye", Vector3.new(0.12, 0.16, 0.06), Vector3.new(side * 0.2, 4.5, -0.45), { 30, 28, 28 }))
	end
	if looks.style == "Cap" then
		weld(head, part("Cap", Vector3.new(0.93, 0.35, 1.0), Vector3.new(0, 4.88, 0), looks.hair))
		weld(head, part("Peak", Vector3.new(0.8, 0.1, 0.5), Vector3.new(0, 4.75, -0.7), looks.hair))
	else
		weld(head, part("Hair", Vector3.new(0.95, 0.35, 1.0), Vector3.new(0, 4.93, 0.02), looks.hair))
		weld(head, part("Hair", Vector3.new(0.95, if looks.style == "Long" then 1.3 else 0.7, 0.3),
			Vector3.new(0, if looks.style == "Long" then 4.3 else 4.6, 0.42), looks.hair))
		if looks.style == "Bun" then
			weld(head, part("Hair", Vector3.new(0.5, 0.5, 0.5), Vector3.new(0, 5.15, 0.3), looks.hair, Enum.PartType.Ball))
		end
	end
	if looks.extra == "Backpack" then
		weld(torso, part("Backpack", Vector3.new(0.95, 1.3, 0.5), Vector3.new(0, 3.0, 0.6), looks.bag))
	elseif looks.extra == "Bag" then
		weld(torso, part("Strap", Vector3.new(0.12, 1.9, 0.76), Vector3.new(0.3, 2.95, 0), looks.bag))
		weld(torso, part("Bag", Vector3.new(0.25, 0.7, 0.8), Vector3.new(0.72, 1.75, 0.3), looks.bag))
	end
	return model
end

local PEOPLE = {
	{ name = "Anna", skin = { 236, 188, 156 }, top = { 188, 58, 62 }, legs = { 44, 58, 96 }, shoes = { 240, 240, 238 }, hair = { 92, 54, 30 }, style = "Long",
		high = 0.96, extra = "Bag", bag = { 120, 78, 46 } },
	{ name = "Ben", skin = { 141, 92, 62 }, top = { 60, 122, 92 }, sleeves = { 60, 122, 92 }, legs = { 62, 62, 66 }, shoes = { 34, 34, 36 }, hair = { 26, 22, 20 },
		style = "Short", high = 1.04, extra = "Backpack", bag = { 38, 40, 48 } },
	{ name = "Carla", skin = { 206, 152, 110 }, top = { 236, 196, 84 }, sleeves = { 236, 196, 84 }, legs = { 104, 66, 110 }, shoes = { 58, 40, 34 }, hair = { 34, 28, 28 },
		style = "Bun", high = 0.94 },
	{ name = "David", skin = { 244, 208, 180 }, top = { 74, 126, 190 }, legs = { 176, 158, 126 }, shoes = { 82, 58, 40 }, hair = { 36, 54, 98 }, style = "Cap",
		high = 1.0 },
}

-- Puts the example people in the folder, in place of those there; one undo step.
function PeopleModels.examples(ui: any)
	local folder: any = nil
	ui.record("Insert Example People", function()
		folder = PeopleModels.folder(S, true)
		for _, d in folder:GetChildren() do
			if d:GetAttribute(EXAMPLE) ~= nil then
				d.Parent = nil
			end
		end
		for _, looks in PEOPLE do
			person(looks).Parent = folder
		end
	end)
	ui.setStatus(string.format("Put %d example people in ServerStorage > %s. They walk on the walking paths once the traffic script has People At Once above 0.",
		#PEOPLE, folder.Name))
end

return PeopleModels
