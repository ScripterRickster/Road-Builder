--[[
	CrossingScript: The script that works a level crossing's lights and gates in a game (Working Lights And Gates, see
	CrossingGear): SOURCE is what it says, install(holder, c) puts one in crossing c's Model. Studio asks before it lets a
	plugin write scripts (Script Injection); without that, a crossing stands as it was set, and install says so.
]]

local CrossingScript: any = {}

CrossingScript.NAME = "LevelCrossingControl"

CrossingScript.SOURCE = [==[
--[[
	Works this level crossing, put here by Road Builder (Working Lights And Gates): as a train comes near, its lights
	flash, its bell rings and its gates come down; once the train has passed, they go up again.

	A train is anything with the tag in TrainTag (View > Tag Editor, or CollectionService): a part or a model. Tag every car
	of a long train, so the gates stay down until the last one is over.

	To work it from a script of your own instead, set the attribute Closed of the model this is in to true (closed) or
	false (open); without one, it goes by trains. It sets Active itself: true from when its lights start until they stop.

	The model's other attributes: WarningDistance, how near a train sets it off (studs); ClearDistance, how far it must be
	past before the gates go up; GateDelay, how long the lights flash before the gates start down; GateTime, how long they
	take, down or up (seconds).
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local crossing = script.Parent
local COLORS = {
	Red = { off = Color3.fromRGB(74, 14, 17), on = Color3.fromRGB(255, 45, 40) },
	Amber = { off = Color3.fromRGB(92, 58, 12), on = Color3.fromRGB(255, 170, 30) },
}
-- how often it looks for trains, and how long each lamp of a flashing pair is lit, in seconds
local LOOK, FLASH = 0.2, 0.5

local function setting(name, default)
	local value = crossing:GetAttribute(name)
	return if type(value) == type(default) then value else default
end

local lamps, gates, amber = {}, {}, false
local function lightsIn(part)
	local list = {}
	for _, d in part:GetDescendants() do
		if d:IsA("Light") then
			table.insert(list, d)
		end
	end
	return list
end
for _, d in crossing:GetDescendants() do
	local kind = d:GetAttribute("Lamp")
	if kind and COLORS[kind] and d:IsA("BasePart") then
		table.insert(lamps, { part = d, colors = COLORS[kind], phase = d:GetAttribute("Phase") or 1, lit = nil, lights = lightsIn(d) })
		amber = amber or kind == "Amber"
	elseif d.Name == "Gate" and d:IsA("Model") and d.PrimaryPart and d:FindFirstChild("Arm") then
		table.insert(gates, {
			hinge = d.PrimaryPart, arm = d.Arm, turn = math.rad(d:GetAttribute("Raised") or 86) * (d:GetAttribute("Side") or 1),
		})
	end
end
local bell = crossing:FindFirstChild("BellSound", true)

-- (up: 1 with the gates raised, 0 with them down)
local up = 1
local function setGates()
	for _, gate in gates do
		gate.arm:PivotTo(gate.hinge.CFrame * CFrame.Angles(0, 0, gate.turn * up))
	end
end
local function setLamps(lit)
	for _, lamp in lamps do
		local on = lit ~= nil and lit(lamp.phase)
		if on ~= lamp.lit then
			lamp.lit = on
			lamp.part.Color = if on then lamp.colors.on else lamp.colors.off
			lamp.part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
			for _, light in lamp.lights do
				light.Enabled = on
			end
		end
	end
end

-- Whether a train is on the crossing or coming to it: each one's distance from it as last seen, and whether it's coming
-- (one that stands still stays as it was).
-- (no weak keys: those forget trains that are still there)
local seen = {}
local function trainNear()
	for train in seen do
		if not train:IsDescendantOf(workspace) then
			seen[train] = nil
		end
	end
	local warning, clear = setting("WarningDistance", 300), setting("ClearDistance", 60)
	local center = crossing:GetPivot().Position
	local near = false
	for _, train in CollectionService:GetTagged(setting("TrainTag", "Train")) do
		if (train:IsA("BasePart") or train:IsA("Model")) and train:IsDescendantOf(workspace) then
			local away = train:GetPivot().Position - center
			local distance = Vector3.new(away.X, 0, away.Z).Magnitude
			local last = seen[train]
			local coming = last ~= nil and last.coming
			if last and math.abs(distance - last.distance) > 0.02 then
				coming = distance < last.distance
			end
			seen[train] = { distance = distance, coming = coming }
			if math.abs(away.Y) < 40 and (distance <= clear or (coming and distance <= warning)) then
				near = true
			end
		end
	end
	return near
end

setGates()
setLamps(nil)
crossing:SetAttribute("Active", false)

local active, since, sinceLook = false, 0, LOOK
RunService.Heartbeat:Connect(function(dt)
	sinceLook += dt
	if sinceLook >= LOOK then
		sinceLook = 0
		local wanted = crossing:GetAttribute("Closed")
		if type(wanted) ~= "boolean" then
			wanted = trainNear()
		end
		if wanted ~= active then
			active = wanted
			since = 0
		end
	end
	since += dt
	local delay, before = setting("GateDelay", 3), up
	if active and since >= delay then
		up = math.max(up - dt / math.max(setting("GateTime", 4), 0.1), 0)
	elseif not active then
		up = math.min(up + dt / math.max(setting("GateTime", 4), 0.1), 1)
	end
	if up ~= before then
		setGates()
	end
	-- (they flash until the gates are up again)
	local flashing = active or (#gates > 0 and up < 1)
	if flashing then
		local first = amber and active and since < delay
		local turn = math.floor(os.clock() / FLASH) % 2 + 1
		setLamps(function(phase)
			return if phase == 0 then first else not first and phase == turn
		end)
	else
		setLamps(nil)
	end
	if bell and bell.Playing ~= flashing then
		bell.Playing = flashing
	end
	if crossing:GetAttribute("Active") ~= flashing then
		crossing:SetAttribute("Active", flashing)
	end
end)
]==]

-- Puts the script into `holder`, crossing c's Model (see CrossingGear), and its settings on that as attributes, with its
-- bell where one's asked for. Returns why it couldn't be, if it couldn't.
function CrossingScript.install(holder: any, c: any): string?
	local set = c.set
	holder:SetAttribute("TrainTag", if set.CrossingTrainTag ~= "" then set.CrossingTrainTag else "Train")
	holder:SetAttribute("WarningDistance", set.CrossingWarning)
	holder:SetAttribute("ClearDistance", 60)
	holder:SetAttribute("GateDelay", 3)
	holder:SetAttribute("GateTime", 4)
	local id = tostring(set.CrossingBellId or ""):match("%d+")
	if id then
		local at = holder:FindFirstChild("Bell", true) or holder:FindFirstChild("SignalPost", true)
			or holder:FindFirstChildWhichIsA("BasePart", true)
		local sound = Instance.new("Sound")
		sound.Name = "BellSound"
		sound.SoundId = "rbxassetid://" .. id
		sound.Looped = true
		sound.Volume = 0.6
		sound.RollOffMaxDistance = 300
		sound.Parent = at
	end
	local control = Instance.new("Script")
	control.Name = CrossingScript.NAME
	local ok = pcall(function()
		(control :: any).Source = CrossingScript.SOURCE
	end)
	if not ok then
		control:Destroy()
		return "Studio didn't let Road Builder write the script that works the crossing: allow Script Injection for it "
			.. "(Plugins tab > Manage Plugins), then build again"
	end
	control.Parent = holder
	return nil
end

return CrossingScript
