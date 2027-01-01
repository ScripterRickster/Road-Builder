--[[
	RiderScript: The players' part of the script that runs trains (see TrainScript), a LocalScript in StarterPlayerScripts: whoever jumps in a moving car is
	carried along with it; it slides the doors, and fades trams out and in where they change tracks, and trains where they're turned round. SOURCE is what it says; add(set) puts it in,
	remove() takes it away, find() is the one there. None of them records an undo step: whoever calls them does.
]]

local Config = require(script.Parent.Config)

local RiderScript: any = {}

RiderScript.NAME = "TrainRider"
RiderScript.SOURCE = [==[
--[[
	What each player sees and feels of the trains that the script TrainDriver runs (ServerScriptService; Road Builder put both here, Rail > AI Trains):
	  * Whoever jumps in a moving car is carried along with it: in the air Roblox would leave them behind. (Whoever stands is carried by the floor itself;
	    with the setting MoveBy = "Anchored" the floor doesn't do that, and this does it all the time.) Off with the setting Ride.
	  * Doors slide open and shut; trams fade out at the end of a line and in again where they go on, and so do trains that are turned round there.
	Nothing else depends on it: without it doors jump, and so do those.
]]

local Players, RunService = game:GetService("Players"), game:GetService("RunService")
local player = Players.LocalPlayer

local OPENS, SHUTS, FADES = 1, 2, 0.5 -- (seconds: as the script on the server has them)
local LOOKS = 0.2 -- how often it's looked whether somebody has got into a car

-------------------- Doors, and trams that fade --------------------

local sliding, fading = {}, {}

-- (a door hangs on a joint, that says where it's shut and where open; the server says which are open)
local function door(joint)
	joint:GetAttributeChangedSignal("Opened"):Connect(function()
		local open = joint:GetAttribute("Opened")
		local to = joint:GetAttribute(if open then "Open" else "Shut")
		if to then
			sliding[joint] = { from = joint.C0, to = to, done = 0, takes = if open then OPENS else SHUTS }
		end
	end)
end
local function fade(model, from, to)
	fading[model] = { from = from, to = to, done = 0 }
end
local function show(model, one)
	local clear = one.from + (one.to - one.from) * one.done
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = clear
		end
	end
end
local function train(model)
	if not model:IsA("Model") then
		return
	end
	model:GetAttributeChangedSignal("Fades"):Connect(function()
		fade(model, 0, 1)
	end)
	if model:GetAttribute("Appears") then
		fade(model, 1, 0)
		show(model, fading[model])
	end
end

-- The folder the trains are in: there once the server has made it.
local folder = nil
local function find()
	for _, d in workspace:GetChildren() do
		if d:GetAttribute("RoadBuilderTrainCars") then
			folder = d
			for _, model in d:GetChildren() do
				train(model)
			end
			local function hang(joint)
				if joint:IsA("Weld") and joint.Name == "DoorJoint" then
					door(joint)
				end
			end
			for _, joint in d:GetDescendants() do
				hang(joint)
			end
			d.ChildAdded:Connect(train)
			d.DescendantAdded:Connect(hang)
			return
		end
	end
end

local function move(dt)
	for joint, one in sliding do
		one.done = math.min(one.done + dt / one.takes, 1)
		joint.C0 = one.from:Lerp(one.to, one.done * one.done * (3 - 2 * one.done))
		if one.done >= 1 or not joint.Parent then
			sliding[joint] = nil
		end
	end
	for model, one in fading do
		one.done = math.min(one.done + dt / FADES, 1)
		show(model, one)
		if one.done >= 1 or not model.Parent then
			fading[model] = nil
		end
	end
end

-------------------- Riding along --------------------

local function within(box, at)
	local p, half = box.CFrame:PointToObjectSpace(at), box.Size / 2
	return math.abs(p.X) < half.X and math.abs(p.Y) < half.Y + 1 and math.abs(p.Z) < half.Z + 1
end
-- The car somebody at that place is in.
local function carAt(at)
	for _, model in folder:GetChildren() do
		for _, car in model:GetChildren() do
			local box = car:IsA("Model") and car.PrimaryPart
			if box and within(box, at) then
				return box
			end
		end
	end
	return nil
end
local function heading(cf)
	local look = cf.LookVector
	return math.atan2(look.X, look.Z)
end

local box, was, since = nil, nil, math.huge
local function ride(dt)
	local body = player.Character
	local root, human = body and body:FindFirstChild("HumanoidRootPart"), body and body:FindFirstChildOfClass("Humanoid")
	if not root or not human or human.Health <= 0 or human.SeatPart or folder:GetAttribute("Ride") == false then
		box, was = nil, nil
		return
	end
	since += dt
	if box and not (box.Parent and within(box, root.Position)) then
		box, was, since = nil, nil, math.huge -- (on into the next car, or out)
	end
	if not box and since > LOOKS then
		since = 0
		box = carAt(root.Position)
	end
	if not box then
		return
	end
	local now = box.CFrame
	if was and was ~= now and (box.Anchored or human.FloorMaterial == Enum.Material.Air) then
		local turn = heading(now) - heading(was)
		root.CFrame = CFrame.new(now * was:PointToObjectSpace(root.Position)) * CFrame.Angles(0, turn, 0) * root.CFrame.Rotation
	end
	was = now
end

local looked = math.huge
RunService.Heartbeat:Connect(function(dt)
	if not (folder and folder.Parent) then
		folder, looked = nil, looked + dt
		if looked < 1 then
			return
		end
		looked = 0
		find()
		if not folder then
			return
		end
	end
	move(dt)
	ride(dt)
end)
]==]

local MARK = Config.TRAINS.MARKS.SCRIPT

local function home(): any
	return game:GetService("StarterPlayer"):FindFirstChildOfClass("StarterPlayerScripts")
end

-- The one in the place; nil if there's none.
function RiderScript.find(): any
	local scripts = home()
	for _, d in if scripts then scripts:GetDescendants() else {} do
		if d:IsA("LocalScript") and d:GetAttribute(MARK) ~= nil then
			return d
		end
	end
	return nil
end

-- Puts it in, in place of the one there. (With Players Can Ride off, too: doors slide all the same; the trains' folder says whether players ride.)
function RiderScript.add(_set: any)
	RiderScript.remove()
	local scripts = home()
	if not scripts then
		return
	end
	local made: any = Instance.new("LocalScript")
	made.Name = RiderScript.NAME
	made.Source = RiderScript.SOURCE
	made:SetAttribute(MARK, 1)
	made.Parent = scripts
end

-- Takes it away.
function RiderScript.remove()
	local there = RiderScript.find()
	while there do
		there:Destroy()
		there = RiderScript.find()
	end
end

return RiderScript
