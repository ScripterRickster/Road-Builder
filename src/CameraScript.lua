--[[
	CameraScript: The script that works a speed camera in a game (Working Sign: see Signs): SOURCE is what it says, install(model, set) puts one in its
	Model, with the event Caught. Studio asks before it lets a plugin write scripts (Script Injection); without that, nobody is caught, and install says so.
]]

local Config = require(script.Parent.Config)

local DEFAULTS = Config.DEFAULTS

local CameraScript: any = {}

CameraScript.NAME, CameraScript.EVENT = "SpeedCameraControl", "Caught"

CameraScript.SOURCE = [==[
--[[
	Works this speed camera, put here by Road Builder (Working Sign). Whoever drives through the box named DetectionPart too fast is caught, once each
	time they come by: the camera flashes (its light only comes on at night), and the driver pays the fine, if there's one. People on foot, passengers
	and vehicles with their siren on aren't caught: their Model's attribute Siren is true, a sound or a BoolValue named like Siren in it is on, or Road
	Builder's AI traffic has noticed another.

	To do more when somebody's caught, have a script of yours listen to the event in here:

		camera.Caught.Event:Connect(function(player, vehicle, speed, limit, fine)
			print(player, "went", speed, "where", limit, "is allowed")
		end)

	player is who drives (nil: an AI car), vehicle its Model, speed and limit as signs say them, fine what it costs (0: nothing).

	The model this is in has these attributes. Change them in Studio, where they stay as you've set them when its road is built again, or from a
	script of your own while the game runs:
		SpeedLimit      how fast one may go here
		Grace           how much faster than that nobody is caught for yet
		StudsPerUnit    how many studs a second each 1 of those is: with 2, a car going 60 studs a second goes 30
		Fine            what it costs (0: nothing); nobody is left with less than 0
		FineFrom        what's paid with: the name of a value in the player's leaderstats, or in another folder of theirs
		AICars          true catches AI cars too
		BothWays        true catches cars going either way, not just those coming toward it (its box is over all lanes once its road is built again)
		Working         false turns it off
	It says what it has done in CountCaught (how many) and LastSpeed (how fast the last one went).

	In a folder named SpeedCameras, SR Studios' own system works it, and this script does nothing.
]]

local Players, Lighting = game:GetService("Players"), game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local camera = script.Parent

-- how near somebody has to be for it to look at all (studs); how often it looks where they are, and at one who's right there (seconds)
local NEAR, REST, LOOK = 500, 0.5, 0.05
-- how fast anybody may come nearer meanwhile (studs a second); how long after one has left it can be caught again, and how long it flashes (seconds)
local FASTEST, AGAIN, FLASH = 700, 2, 0.5
-- between which hours its light comes on
local DUSK, DAWN = 17.8, 6.1

local function setting(name, default)
	local value = camera:GetAttribute(name)
	return if type(value) == type(default) and value == value then value else default
end

-- what flashes: the lights and the glare in each part named SCStrobe
local lights, glares = {}, {}
for _, d in camera:GetDescendants() do
	if d.Parent.Name == "SCStrobe" and d:IsA("Light") then
		table.insert(lights, d)
	elseif d.Parent.Name == "SCStrobe" and d:IsA("LayerCollector") then
		table.insert(glares, d)
	end
end
local flashes = 0
local function flash()
	flashes += 1
	local mine, hour = flashes, Lighting.ClockTime
	for _, d in glares do
		d.Enabled = true
	end
	for _, d in lights do
		d.Enabled = hour > DUSK or hour < DAWN
	end
	task.wait(FLASH)
	for _, list in if mine == flashes then { glares, lights } else {} do
		for _, d in list do
			d.Enabled = false
		end
	end
end

-- Where it looks: the box named DetectionPart.
local part = nil
local function box()
	if not (part and part:IsDescendantOf(camera)) then
		part = camera:FindFirstChild("DetectionPart", true)
	end
	return if part and part:IsA("BasePart") then part else nil
end

-- What somebody in a seat is in: { vehicle (the biggest Model round the seat with no other vehicle's driver's seat in it, and nothing that stands fast, as a
-- map has), wheel (how sure it is that whoever sits there drives: 0: a passenger, next to a driver's seat, in a train or in an AI car) }.
local function vehicleOf(seat)
	local root = seat.AssemblyRootPart or seat
	local whole, done, at = nil, false, seat.Parent
	local wheel = if not seat:IsA("VehicleSeat") then 1 elseif string.find(string.lower(seat.Name), "driv", 1, true) then 3 else 2
	while at and at ~= workspace do
		if at:IsA("Model") and not done then
			local driven = false
			for _, d in at:GetDescendants() do
				local other = d ~= seat and d:IsA("VehicleSeat")
				driven = driven or other
				done = done or (other and (d.AssemblyRootPart or d) ~= root) or (d:IsA("BasePart") and d.Anchored and not root.Anchored)
				if done and whole then
					break
				end
			end
			if not (done and whole) then
				whole = at
				wheel = if driven and wheel == 1 then 0 else wheel
			end
		end
		wheel = if at:GetAttribute("RoadBuilderCars") or at:GetAttribute("RoadBuilderTrainCars") then 0 else wheel
		at = at.Parent
	end
	return { vehicle = whole or seat, wheel = wheel }
end

-- Whether its siren or its emergency lights are on: as its Model says, or one it's in, or as Road Builder's AI traffic has seen, or something in it does.
local function siren(inst, vehicle)
	local at, seen = inst, false
	while at and at ~= workspace do
		local says = at:GetAttribute("Siren")
		if says == true or says == "Lights" or CollectionService:HasTag(at, "Siren") then
			return true
		elseif says == false then
			return false
		end
		seen = seen or at:GetAttribute("SirenFound") ~= nil
		at = at.Parent
	end
	for _, d in if seen then {} else vehicle:GetDescendants() do
		if string.find(string.lower(d.Name), "siren", 1, true) then
			seen = seen or (d:IsA("Sound") and d.IsPlaying) or (d:IsA("BoolValue") and d.Value)
		end
	end
	return seen
end

-- Who drives near `at`, by vehicle: { part (where it is), player (nil: an AI car), wheel (see vehicleOf) }. Nobody, where no player is near.
local known = setmetatable({}, { __mode = "k" }) -- (what each seat is in)
local folders, found = {}, -math.huge -- (those AI cars are in, and when they were last looked for)
local function drivers(at, now)
	local list, near = {}, false
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character.PrimaryPart
		if not root or (root.Position - at).Magnitude > NEAR then
			continue
		end
		near = true
		local human = character:FindFirstChildOfClass("Humanoid")
		local seat = human and human.SeatPart
		if seat and (seat:IsA("VehicleSeat") or seat:IsA("Seat")) then
			known[seat] = known[seat] or vehicleOf(seat)
			-- (of several in one, whoever is at the wheel)
			local its = known[seat]
			local other = list[its.vehicle]
			if its.wheel > (if other then other.wheel else 0) then
				list[its.vehicle] = { part = seat, player = player, wheel = its.wheel }
			end
		end
	end
	local ai = near and setting("AICars", false)
	if ai and now - found > 3 then
		folders, found = {}, now
		for _, d in workspace:GetChildren() do
			table.insert(folders, if d:GetAttribute("RoadBuilderCars") then d else nil)
		end
	end
	for _, folder in if ai then folders else {} do
		for _, car in folder:GetChildren() do
			local body = if car:IsA("Model") then car.PrimaryPart else nil
			if body and not list[car] and (body.Position - at).Magnitude < NEAR then
				list[car] = { part = body }
			end
		end
	end
	return list
end

-- How fast something goes, and which way: as physics has it, or, for what's put in place frame by frame, by how far it came since it was last looked at;
-- and where it was then (where it is, if it can't have driven from there).
local seen = {}
local function velocityOf(body, now)
	local been, at = seen[body] or {}, body.Position
	seen[body] = been
	if been[#been] and now - been[#been].time > 0.3 then
		table.clear(been)
	end
	local first, last = been[1], been[#been]
	table.insert(been, { at = at, time = now })
	if #been > 4 then
		table.remove(been, 1)
	end
	local v = body.AssemblyLinearVelocity
	if v.Magnitude < 2 and first and now > first.time then
		v = (at - first.at) / (now - first.time)
	end
	return v, if last and (at - last.at).Magnitude < 1.5 * v.Magnitude * (now - last.time) + 4 then last.at else at
end

-- Whether the way from a to b leads through a box round 0, 0, 0, `half` of it each way: whoever is fast may be past it before they're looked at again.
local function through(a, b, half)
	local from, to = 0, 1
	for _, k in { "X", "Y", "Z" } do
		local d, near, far = b[k] - a[k], -half[k] - a[k], half[k] - a[k]
		if math.abs(d) > 1e-4 then
			from, to = math.max(from, math.min(near / d, far / d)), math.min(to, math.max(near / d, far / d))
		elseif near > 0 or far < 0 then
			return false
		end
	end
	return from <= to
end

-- Takes `fine` from a player: from the value called as FineFrom says in their leaderstats, or in another folder of theirs (Folder.Value: in that one).
local warned = false
local function pay(player, fine)
	local names = string.split(setting("FineFrom", "Cash"), ".")
	local name, purse = names[#names], nil
	local places = {}
	for _, d in player:GetChildren() do
		if d:IsA("Folder") or d:IsA("Configuration") or d:IsA("ValueBase") then
			table.insert(places, if d.Name == names[1] or (#names == 1 and d.Name == "leaderstats") then 1 else #places + 1, d)
		end
	end
	for _, place in places do
		local value = if place.Name == name then place else place:FindFirstChild(name, true)
		for _, class in if value and not purse then { "IntValue", "NumberValue", "IntConstrainedValue", "DoubleConstrainedValue" } else {} do
			purse = if value:IsA(class) then value else purse
		end
	end
	if purse and purse.Value > 0 then
		purse.Value = math.max(purse.Value - fine, 0)
	elseif not purse and not warned then
		warned = true
		warn(string.format('Speed camera: %s has no number called "%s", so nothing was paid (see its attribute FineFrom)', player.Name, table.concat(names, ".")))
	end
end

local event = camera:FindFirstChild("Caught") or Instance.new("BindableEvent")
event.Name, event.Parent = "Caught", camera
local function catch(vehicle, player, speed, limit)
	local fine = if player then math.max(setting("Fine", 0), 0) else 0
	camera:SetAttribute("CountCaught", setting("CountCaught", 0) + 1)
	camera:SetAttribute("LastSpeed", speed)
	task.spawn(flash)
	if fine > 0 then
		pay(player, fine)
	end
	event:Fire(player, vehicle, speed, limit, fine)
end

-- Looks at whoever is near, and catches those too fast. Returns how long it may rest: till then nobody else can be in its box.
local passing = {} -- (those in it, or just out of it: { last (when it was last in it), caught })
local function look(zone)
	local now, frame, half = os.clock(), zone.CFrame, zone.Size / 2
	local reach, nearest = half.Magnitude, math.huge
	local faces = camera:GetPivot():VectorToWorldSpace(setting("Faces", Vector3.zero))
	for vehicle, one in drivers(zone.Position, now) do
		local far = (one.part.Position - zone.Position).Magnitude - reach
		nearest = math.min(nearest, far)
		if far > 100 then
			continue
		end
		local v, was = velocityOf(one.part, now)
		if not through(frame:PointToObjectSpace(was), frame:PointToObjectSpace(one.part.Position), half) then
			continue
		end
		-- (how much of its way is toward the camera, along the lanes there: nobody is caught who only crosses them, on another road)
		local toward = -v:Dot(faces) / math.max(v.Magnitude, 0.001)
		toward = if setting("BothWays", false) then math.abs(toward) else toward
		local pass = passing[vehicle] or {}
		passing[vehicle], pass.last = pass, now
		local speed, limit = math.round(v.Magnitude / math.max(setting("StudsPerUnit", 2), 0.001)), setting("SpeedLimit", 30)
		if not pass.caught and speed > limit + setting("Grace", 10) and toward > 0.5 and not siren(one.part, vehicle) then
			pass.caught = true
			catch(vehicle, one.player, speed, limit)
		end
	end
	for vehicle, pass in passing do
		passing[vehicle] = if now - pass.last < AGAIN then pass else nil
	end
	for body, been in seen do
		seen[body] = if now - been[#been].time < AGAIN then been else nil
	end
	return math.clamp(nearest / FASTEST, LOOK, REST)
end

camera:SetAttribute("CountCaught", 0)
camera:SetAttribute("LastSpeed", 0)
-- (not all of a place's cameras in the same frame)
task.wait(math.random() * REST)
while true do
	local zone = box()
	local works = zone and camera:IsDescendantOf(workspace) and setting("Working", true) and not setting("IsBroken", false)
		and not camera:FindFirstAncestor("SpeedCameras")
	task.wait(if works then look(zone) else REST)
end
]==]

-- Puts the script and its event into `model` (a speed camera: see Signs), and its settings on that as attributes. Returns why it couldn't be, if it couldn't.
function CameraScript.install(model: any, set: any): string?
	local function own(key: string): any
		local v = set[key]
		return if type(v) == type(DEFAULTS[key]) then v else DEFAULTS[key]
	end
	for name, value in {
		Grace = own("CameraGrace"), StudsPerUnit = math.max(own("SignStuds"), 0.001), Fine = own("CameraFine"), FineFrom = own("CameraFineFrom"),
		AICars = own("CameraAI"), BothWays = own("CameraWays") == "Both Ways", Working = true,
	} do
		model:SetAttribute(name, value)
	end
	local event = Instance.new("BindableEvent")
	event.Name = CameraScript.EVENT
	event.Parent = model
	local control = Instance.new("Script")
	control.Name = CameraScript.NAME
	local ok = pcall(function()
		(control :: any).Source = CameraScript.SOURCE
	end)
	if not ok then
		control:Destroy()
		return "Studio didn't let Road Builder write the script that works the camera: allow Script Injection for it (Plugins tab > Manage "
			.. "Plugins), then build it again"
	end
	control.Parent = model
	return nil
end

return CameraScript
