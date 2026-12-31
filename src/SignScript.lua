--[[
	SignScript: The script that works a speed reminder sign in a game (Working Sign: see Signs): SOURCE is what it says, install(model, set) puts
	one in its Model. Studio asks before it lets a plugin write scripts (Script Injection); without that, the sign stands dark, and install says so.
]]

local Config = require(script.Parent.Config)

local DEFAULTS = Config.DEFAULTS

local SignScript: any = {}

SignScript.NAME = "SpeedReminderControl"

SignScript.SOURCE = [==[
--[[
	Works this speed reminder sign, put here by Road Builder (Working Sign): it shows how fast whoever comes toward it is going, and when
	that's over the limit its warning lights flash and its words show. With nobody coming it's dark.

	It sees whatever moves in the box named DetectionPart, over the lanes in front of it: cars and anything else that isn't anchored,
	Road Builder's AI cars, and characters. Of several, the nearest one counts. How long that box is, is How Far It Looks (Lights > Road Signs of
	Road Builder): change it there, and press Apply Sign Settings To Selected Signs.

	The model this is in has three attributes. Change them in Studio, where they stay as you've set them when its road is built again, or from
	a script of your own while the game runs:
		SpeedLimit      over how fast it warns (the number on the sign follows it)
		StudsPerUnit    how many studs a second each 1 of the numbers it shows is: with 2, a car going 60 studs a second shows 30
		Working         false turns it off

	In a folder named SpeedLimitReminderSigns, SR Studios' own system works it, and this script does nothing. If another script of yours works
	it (one that looks for models with the attribute IsSLRS), delete this one.
]]

local sign = script.Parent

-- how often it looks, and how long each of its lights is lit, in seconds; who's slower than this many studs a second isn't coming
local LOOK, FLASH, SLOWEST = 0.15, 0.3, 2
local LIT, DARK = Color3.fromRGB(255, 176, 32), Color3.fromRGB(70, 46, 10)

local function setting(name, default)
	local value = sign:GetAttribute(name)
	return if type(value) == type(default) and value == value then value else default
end

-- what it has to show it with: whatever of these isn't there is left out
local speeds, limits, words, lamps = {}, {}, {}, {}
for _, d in sign:GetDescendants() do
	if d:IsA("TextLabel") and d.Name == "SpeedText" then
		table.insert(speeds, d)
	elseif d:IsA("TextLabel") and d.Name == "SpeedLimitText" then
		table.insert(limits, d)
	elseif d.Name == "SlowDownDisplay" then
		table.insert(words, d:FindFirstChildWhichIsA("SurfaceGui"))
	elseif d.Parent.Name == "WarningLights" then
		local lamp = { part = d, gui = d:FindFirstChildWhichIsA("SurfaceGui"), odd = (tonumber(d.Name) or 1) % 2 == 1, lights = {} }
		for _, l in d:GetDescendants() do
			if l:IsA("Light") then
				table.insert(lamp.lights, l)
			end
		end
		table.insert(lamps, lamp)
	end
end

-- Where it looks: the box named DetectionPart; or, without one, a box as big in front of its display.
local function zone()
	local part = sign:FindFirstChild("DetectionPart", true)
	if part and part:IsA("BasePart") then
		return part.CFrame, part.Size
	end
	local face = sign:FindFirstChild("TargetSpeedDisplay", true)
	local at = if face and face:IsA("BasePart") then face.CFrame else sign:GetPivot()
	return at * CFrame.new(0, 0, -65), Vector3.new(24, 20, 130)
end

-- What says where all of whoever a part belongs to is: a character's or an AI car's main part, or what the part is joined to; nil for what
-- stands still for good, as the road does.
local function bodyOf(part)
	local up = part.Parent
	while up and up ~= workspace do
		if up:IsA("Model") and (up:FindFirstChildOfClass("Humanoid") or (up.Parent and up.Parent:GetAttribute("RoadBuilderCars"))) then
			return up.PrimaryPart or part
		end
		up = up.Parent
	end
	local root = part.AssemblyRootPart or part
	return if root.Anchored then nil else root
end

-- How fast something goes, and which way: as physics has it, or, for what's put in place frame by frame, by how far it has come since the
-- few times before that it was looked at (seen: where it was then, and when, the latest last).
local seen = {}
local function velocityOf(body, now)
	local been = seen[body] or {}
	seen[body] = been
	if been[#been] and now - been[#been].time > 1 then
		table.clear(been)
	end
	local first, at = been[1], body.Position
	table.insert(been, { at = at, time = now })
	if #been > 4 then
		table.remove(been, 1)
	end
	local v = body.AssemblyLinearVelocity
	if v.Magnitude < SLOWEST and first and now > first.time then
		v = (at - first.at) / (now - first.time)
	end
	return v
end

-- The speed of the nearest one coming toward the sign, in studs a second; nil: nobody.
local function coming()
	local now = os.clock()
	local frame, size = zone()
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { sign }
	local here = sign:GetPivot().Position
	local asked, best, least = {}, nil, math.huge
	for _, part in workspace:GetPartBoundsInBox(frame, size, params) do
		local body = bodyOf(part)
		if body and not asked[body] then
			asked[body] = true
			-- (how fast it comes nearer, whichever way the road bends)
			local v = velocityOf(body, now)
			local way = (here - body.Position) * Vector3.new(1, 0, 1)
			local far = math.max(way.Magnitude, 0.01)
			if far < least and v:Dot(way / far) > SLOWEST then
				best, least = v.Magnitude, far
			end
		end
	end
	for body, been in seen do
		if now - been[#been].time > 2 then
			seen[body] = nil
		end
	end
	return best
end

local shown, warned, lit, limited = nil, nil, nil, nil
local function show(text, warning)
	if text ~= shown then
		shown = text
		for _, label in speeds do
			label.Text = text
		end
	end
	if warning ~= warned then
		warned = warning
		for _, gui in words do
			gui.Enabled = warning
		end
	end
	local turn = if warning then math.floor(os.clock() / FLASH) % 2 else -1
	if turn ~= lit then
		lit = turn
		for _, lamp in lamps do
			local on = turn == (if lamp.odd then 0 else 1)
			if lamp.gui then
				lamp.gui.Enabled = on
			end
			for _, light in lamp.lights do
				light.Enabled = on
			end
			if lamp.part:IsA("BasePart") and lamp.part:GetAttribute("Lamp") then
				lamp.part.Color = if on then LIT else DARK
				lamp.part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
	end
end

while true do
	if sign.Parent and sign.Parent.Name == "SpeedLimitReminderSigns" then
		task.wait(1)
		continue
	end
	local limit = setting("SpeedLimit", 30)
	if limit ~= limited then
		limited = limit
		for _, label in limits do
			label.Text = string.format("%.4g", limit)
		end
	end
	local speed = if setting("Working", true) then coming() else nil
	local number = if speed then math.round(speed / math.max(setting("StudsPerUnit", 2), 0.001)) else 0
	show(if speed then tostring(number) else "", speed ~= nil and number > limit)
	task.wait(LOOK)
end
]==]

-- Puts the script into `model` (a speed reminder: see Signs), and its settings on that as attributes. Returns why it couldn't be, if it couldn't.
function SignScript.install(model: any, set: any): string?
	local function number(key: string): number
		return tonumber(set[key]) or DEFAULTS[key]
	end
	model:SetAttribute("SpeedLimit", number("SignSpeed"))
	model:SetAttribute("StudsPerUnit", math.max(number("SignStuds"), 0.001))
	model:SetAttribute("Working", true)
	local control = Instance.new("Script")
	control.Name = SignScript.NAME
	local ok = pcall(function()
		(control :: any).Source = SignScript.SOURCE
	end)
	if not ok then
		control:Destroy()
		return "Studio didn't let Road Builder write the script that works the sign: allow Script Injection for it (Plugins tab > Manage "
			.. "Plugins), then build it again"
	end
	control.Parent = model
	return nil
end

return SignScript
