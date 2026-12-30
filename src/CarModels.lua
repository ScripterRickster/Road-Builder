--[[
	CarModels: What each car model is like (AI Cars tab), kept as attributes of the model, where the driving script reads them (see DriverVehicles):
	Kind, Share (how common it is, in percent), SpeedPercent, Style and Siren, each only where it isn't the usual. apply gives the models selected
	the panel's, read has the panel take one's; lamps puts turn signals, brake lights and headlights on models that have none, to be moved to
	where they belong (without that the script puts them on for the game: see DriverLamps, which has the same rules for where they go); examples
	puts in more example cars (see TrafficCars).
]]

local Config = require(script.Parent.Config)
local TrafficCars = require(script.Parent.TrafficCars)
local TrafficScript = require(script.Parent.TrafficScript)

local S = Config.S
local DEFAULTS = Config.DEFAULTS

local CarModels: any = {}

-- The attributes, each with the setting it's given by.
local ATTRIBUTES = { Share = "CarShare", SpeedPercent = "CarSpeed", Style = "CarStyle", Siren = "CarSiren" }
local KEYS = { "CarKind", "CarShare", "CarSpeed", "CarStyle", "CarSiren" }

-- The car models among `list` (what's selected): a model selected is one, wherever it is (or, a group of cars, each of those in it); a part stands for
-- the car it's part of; their folder, or one in it, for all in it. Nothing this plugin built is one: an error says so.
local function picked(list: { any }): { any }
	local folder = TrafficCars.folder(S)
	local found: { any }, seen: { [any]: boolean } = {}, {}
	-- (part: only the one that has it)
	local function take(model: any, part: any?)
		for _, car in if model and model:FindFirstChildWhichIsA("BasePart", true) then TrafficCars.carsIn(model) else {} do
			if not seen[car] and (not part or part:IsDescendantOf(car)) then
				seen[car] = true
				table.insert(found, car)
			end
		end
	end
	for _, d in list do
		TrafficCars.refuse(d)
		if folder and (d == folder or (d:IsA("Folder") and d:IsDescendantOf(folder))) then
			for _, inside in d:GetDescendants() do
				take(if inside:IsA("Model") and not inside:FindFirstAncestorWhichIsA("Model") then inside else nil)
			end
		elseif d:IsA("Model") and d ~= workspace then
			take(d)
		else
			local model, at = nil :: any, d
			while at and at ~= workspace and at ~= game do
				model = if at:IsA("Model") then at else model
				at = at.Parent
			end
			take(model, d)
		end
	end
	if #found == 0 then
		error(string.format("Select one or more car models first (they're in ServerStorage > %s; or a car anywhere in your place).",
			if folder then folder.Name else S.TrafficCarsFolder), 0)
	end
	return found
end

-- What kind a model is without the attribute Kind (see readKind in DriverVehicles).
local function usualKind(model: any): string
	return if model:GetAttribute("Bus") == true or string.find(string.lower(model.Name), "bus") then "Bus" else "Car"
end

-- (for the status)
local function counted(n: number, one: string): string
	return string.format("%d %s%s", n, one, if n == 1 then "" else "s")
end
local function named(models: { any }): string
	return if #models == 1 then models[1].Name else counted(#models, "car model")
end
local function described(): string
	return string.format("%s, %g%% as common as others, %g%% of the usual speed, driving style %s%s", S.CarKind, S.CarShare, S.CarSpeed, S.CarStyle,
		if S.CarSiren then ", siren on" else "")
end
-- (what's still to do for the models to drive, and to drive like that)
local function next_(models: { any }): string
	local folder, old = TrafficCars.folder(S), TrafficScript.old()
	for _, model in models do
		if not (folder and model:IsDescendantOf(folder)) then
			return " Press Use Selected Models As Cars (AI Traffic tab) for them to drive." .. old
		end
	end
	return if old ~= "" then old elseif TrafficScript.find() then " You'll see it the next time you press Play." else " Press Add Traffic Script (AI Traffic tab) for them to drive."
end

-- Gives the car models among `list` the panel's settings; one undo step.
function CarModels.apply(ui: any, list: { any })
	local models = picked(list)
	ui.record("Car Model Settings", function()
		for _, model in models do
			if S.CarKind ~= "Bus" and model:GetAttribute("Bus") ~= nil then
				model:SetAttribute("Bus", nil) -- (it would still say it's a bus)
			end
			model:SetAttribute("Kind", if S.CarKind ~= usualKind(model) then S.CarKind else nil)
			for name, key in ATTRIBUTES do
				model:SetAttribute(name, if S[key] ~= DEFAULTS[key] then S[key] else nil)
			end
		end
	end)
	ui.setStatus(string.format("%s: %s.%s%s", named(models), described(),
		if S.CarSiren and S.CarKind ~= "Emergency" then " (Only an Emergency one has a siren.)" else "", next_(models)))
end

-- Has the panel take the settings of the first car model among `list`.
function CarModels.read(ui: any, list: { any })
	local model = picked(list)[1]
	local kind = model:GetAttribute("Kind")
	S.CarKind = if table.find(Config.TRAFFIC.CAR_KINDS, kind) then kind else usualKind(model)
	for name, key in ATTRIBUTES do
		local value = model:GetAttribute(name)
		S[key] = if Config.fits(key, value) then value else DEFAULTS[key]
	end
	S.CarStyle = if table.find(Config.TRAFFIC.STYLES, S.CarStyle) then S.CarStyle else DEFAULTS.CarStyle
	S.CarShare, S.CarSpeed = math.clamp(S.CarShare, 0, 1000), math.clamp(S.CarSpeed, 10, 300)
	Config.save()
	for _, key in KEYS do
		if ui.refreshField and ui.refreshField[key] then
			ui.refreshField[key]()
		end
	end
	ui.setStatus(string.format("The panel has the settings of %s now: %s.", model.Name, described()))
end

--------------------------------------------------------------------------------
-- Lamps
--------------------------------------------------------------------------------

local LAMPS = { LeftSignal = true, RightSignal = true, Brake = true, Head = true, Hazard = true }
local NOT = { "housing", "frame", "bracket", "trim", "bezel", "holder", "mount", "glass", "cover", "plate", "interior", "reverse", "backup" }

-- What lamp a part is, by the attribute CarLamp or by a name: "Signal" (either side), "Brake", "Head" ... or nil (as lampOf in DriverLamps has it).
local function lampIn(name: string): string?
	local low = string.gsub(string.lower(name), "%A", "")
	local function has(words: { string }): boolean
		for _, word in words do
			if string.find(low, word, 1, true) then
				return true
			end
		end
		return false
	end
	local light = has({ "light", "lamp" })
	if has(NOT) or has({ "hazard" }) then
		return nil
	elseif has({ "signal", "blinker", "indicator", "winker", "flasher" }) or (light and has({ "turn" })) then
		return "Signal"
	elseif (light and has({ "brake", "tail", "stop", "rear" })) or string.find(low, "^[lr]?brakes?[lr]?$") then
		return "Brake"
	elseif (light and has({ "head", "front" })) or has({ "lowbeam", "highbeam" }) then
		return "Head"
	end
	return nil
end
local function lampOf(part: any, model: any): string?
	local d, what = part, nil :: string?
	while d and d ~= model do
		local given = d:GetAttribute("CarLamp")
		if LAMPS[given or ""] then
			return if given == "LeftSignal" or given == "RightSignal" then "Signal" else given
		end
		what = what or lampIn(d.Name)
		d = d.Parent
	end
	return what
end

-- How far along the car its body begins (dir -1: seen from the front) or ends (1: from behind) x studs to its right of its middle and y over the
-- ground; nil: there's nothing there. bodies: its parts, { frame (seen from its middle on the ground), size, wedge, round (a cylinder's directions
-- across, or a ball's) }; meshes and unions by their boxes.
local function bodyAt(bodies: { any }, x: number, y: number, dir: number): number?
	local best: number? = nil
	for _, body in bodies do
		local from: any, along: any, size: any = body.frame:PointToObjectSpace(Vector3.new(x, y, 0)),
			body.frame:VectorToObjectSpace(Vector3.zAxis), body.size
		local low, high = -math.huge, math.huge
		-- (keeps what of the line has at + t * by no more than most)
		local function clip(at: number, by: number, most: number)
			if math.abs(by) < 1e-6 then
				high = if at > most then -math.huge else high
			elseif by > 0 then
				high = math.min(high, (most - at) / by)
			else
				low = math.max(low, (most - at) / by)
			end
		end
		for _, axis in { "X", "Y", "Z" } do
			clip(from[axis], along[axis], size[axis] / 2)
			clip(-from[axis], -along[axis], size[axis] / 2)
		end
		if body.wedge then
			clip(from.Y / size.Y - from.Z / size.Z, along.Y / size.Y - along.Z / size.Z, 0)
		elseif body.round then
			local o, d = from * body.round, along * body.round
			local a, b, r = d:Dot(d), o:Dot(d), math.min(size.Y, size.Z) / 2
			local inside = b * b - a * (o:Dot(o) - r * r)
			if a > 1e-6 and inside > 0 then
				low, high = math.max(low, (-b - math.sqrt(inside)) / a), math.min(high, (-b + math.sqrt(inside)) / a)
			elseif inside <= 0 then
				high = -math.huge
			end
		end
		if low < high then
			best = if not best then (if dir < 0 then low else high) elseif dir < 0 then math.min(best, low) else math.max(best, high)
		end
	end
	return best
end

-- The lamps a model gets where it has none of a kind: { what, CarLamp, name, at which end (-1: the front), how far out (of half its width), how
-- high (times the usual), wide, high, color }.
local ADDED = {
	{ "Signal", "LeftSignal", "LeftSignal", -1, -0.88, 0.8, 0.55, 0.4, { 214, 124, 24 } },
	{ "Signal", "LeftSignal", "LeftSignal", 1, -0.88, 0.8, 0.55, 0.4, { 214, 124, 24 } },
	{ "Signal", "RightSignal", "RightSignal", -1, 0.88, 0.8, 0.55, 0.4, { 214, 124, 24 } },
	{ "Signal", "RightSignal", "RightSignal", 1, 0.88, 0.8, 0.55, 0.4, { 214, 124, 24 } },
	{ "Brake", "Brake", "BrakeLight", 1, -0.64, 1, 0.9, 0.4, { 150, 24, 22 } }, { "Brake", "Brake", "BrakeLight", 1, 0.64, 1, 0.9, 0.4, { 150, 24, 22 } },
	{ "Head", "Head", "Headlight", -1, -0.66, 1, 0.9, 0.45, { 226, 222, 206 } }, { "Head", "Head", "Headlight", -1, 0.66, 1, 0.9, 0.45, { 226, 222, 206 } },
} :: { any }

-- Puts the lamps on a model that it has none of; returns how many.
local function addLamps(model: any): number
	local pivot, has = model:GetPivot(), {} :: { [string]: boolean }
	local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
	local parts: { any }, main = {}, nil :: any
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local what = lampOf(d, model)
			has[what or ""] = true
			local within = d:FindFirstAncestorWhichIsA("Model")
			if d.Transparency < 1 and not (within and within:FindFirstChildWhichIsA("Humanoid")) then
				table.insert(parts, d)
				main = if not main or d.Size.Magnitude > main.Size.Magnitude then d else main
				for i = 0, 7 do
					local corner = pivot:PointToObjectSpace(d.CFrame * (d.Size * Vector3.new(i % 2 - 0.5, i // 2 % 2 - 0.5, i // 4 - 0.5)))
					lo, hi = lo:Min(corner), hi:Max(corner)
				end
			end
		end
	end
	if not main then
		error(string.format("There's nothing to see in %s, so there's no place for lamps on it.", model.Name), 0)
	end
	local size, ground = hi - lo, pivot * CFrame.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
	local bodies = {}
	for i, d in parts do
		local shape = if d:IsA("Part") then d.Shape else nil
		bodies[i] = {
			frame = ground:ToObjectSpace(d.CFrame), size = d.Size, wedge = d:IsA("WedgePart"),
			round = if shape == Enum.PartType.Cylinder then Vector3.new(0, 1, 1) elseif shape == Enum.PartType.Ball then Vector3.one else nil,
		}
	end
	local scale, usual, count = size.X / 6.5, math.clamp(size.Y * 0.38, 1, 3.2), 0
	for _, new in ADDED do
		local what, says, name, dir, out, up, wide, high, color = table.unpack(new)
		if not has[what] then
			-- (where the body reaches as far as that end, or nearly: further in, or higher or lower, if it's round there)
			local at, short = nil :: any, math.huge
			for _, inward in { 1, 0.9, 0.8, 0.65, 0.5 } do
				for _, other in { 1, 1.25, 0.8, 1.55, 0.6 } do
					local x, y = out * inward * size.X / 2, usual * up * other
					local z = if short > 0.12 * size.Z then bodyAt(bodies, x, y, dir) else nil
					if z and size.Z / 2 - z * dir < short - 0.05 then
						at, short = Vector3.new(x, y, z), size.Z / 2 - z * dir
					end
				end
			end
			at = at or Vector3.new(out * size.X / 2, usual * up, dir * size.Z / 2)
			local lamp: any = Instance.new("Part")
			lamp.Name, lamp.Size = name, Vector3.new(wide * scale, high * scale, 0.4)
			lamp.CFrame = ground * CFrame.new(at.X, at.Y, at.Z + dir * (0.06 - 0.2))
			lamp.Material, lamp.Color = Enum.Material.SmoothPlastic, Color3.fromRGB(color[1], color[2], color[3])
			lamp.TopSurface, lamp.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			lamp.CanCollide, lamp.CastShadow, lamp.Anchored, lamp.Massless = false, false, main.Anchored, true
			lamp:SetAttribute("CarLamp", says)
			if not main.Anchored then
				local weld: any = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1, weld.Parent = main, lamp, lamp
			end
			lamp.Parent = model
			count += 1
		end
	end
	return count
end

-- Puts turn signals, brake lights and headlights on the car models among `list`, each kind only where a model has none; one undo step.
function CarModels.lamps(ui: any, list: { any })
	local models = picked(list)
	local done: { any }, lamps = {}, 0
	ui.record("Add Lamps To Cars", function()
		for _, model in models do
			local count = addLamps(model)
			if count > 0 then
				table.insert(done, model)
				lamps += count
			end
		end
		if lamps == 0 then
			error(if #models == 1 then models[1].Name .. " has turn signals, brake lights and headlights already."
				else "Those car models have turn signals, brake lights and headlights already.", 0)
		end
	end)
	ui.setStatus(string.format("Put %s on %s%s. Move them to where they belong. They light up in the game with Turn Signals And Brake Lights or "
		.. "Headlights on.%s", counted(lamps, "lamp"), named(done), if #done < #models then " (the rest have some already)" else "", TrafficScript.old()))
end

-- Puts the other example cars in the folder of car models; one undo step.
function CarModels.examples(ui: any)
	local count = 0
	ui.record("Insert More Example Cars", function()
		count = TrafficCars.more(S)
	end)
	local old = TrafficScript.old()
	ui.setStatus(string.format("Put %d more example cars in ServerStorage > %s: a van, a truck, a taxi, a police car, an ambulance and a fire "
		.. "engine, the last three rarer than the rest.%s", count, TrafficCars.folder(S).Name, if old ~= "" then old
		elseif TrafficScript.find() then " The traffic script drives them too from now on."
		else " Press Add Traffic Script (AI Traffic tab) to have them drive."))
end

return CarModels
