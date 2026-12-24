--[[
	SignalScript: The script that works a railway track's signals in a game (Working Signals, see Trackside): SOURCE is what it
	says, install(holder, set) puts one in the Model its signals are in. Studio asks before it lets a plugin write scripts
	(Script Injection); without that, they stand as they were set, and install says so.
]]

local SignalScript: any = {}

SignalScript.NAME = "RailSignalControl"

SignalScript.SOURCE = [==[
--[[
	Works this track's signals, put here by Road Builder (Working Signals): each guards the track from it to the next one
	the same way (its block). It shows red while a train is in there, yellow while one is in the block after, else green.

	A train is anything with the tag in TrainTag (View > Tag Editor, or CollectionService): a part or a model. Tag every car
	of a long train, so the signals behind it stay red until the last one is out.

	To hold a signal at red from a script of your own, set the attribute Hold of its model (Signal1, Signal2, ...) to true.
	Each signal's Showing attribute says what it shows: "Red", "Yellow" or "Green".
]]

local CollectionService = game:GetService("CollectionService")

local holder = script.Parent
local COLORS = {
	Red = { off = Color3.fromRGB(74, 14, 17), on = Color3.fromRGB(255, 45, 40) },
	Yellow = { off = Color3.fromRGB(92, 70, 12), on = Color3.fromRGB(255, 196, 40) },
	Green = { off = Color3.fromRGB(10, 60, 38), on = Color3.fromRGB(60, 255, 150) },
}
-- how far up a semaphore's arm stands for each (degrees), how often this looks for trains (seconds), and how far off the
-- track's middle one may be and still be on it (studs)
local ARM = { Red = 0, Yellow = 45, Green = 88 }
local LOOK, NEAR = 0.25, 6

local signals, byName = {}, {}
for _, model in holder:GetChildren() do
	local block = model:GetAttribute("Block")
	if model:IsA("Model") and type(block) == "string" then
		local signal = { model = model, points = {}, lamps = {}, showing = nil }
		for x, y, z in string.gmatch(block, "([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)") do
			table.insert(signal.points, Vector3.new(tonumber(x), tonumber(y), tonumber(z)))
		end
		for _, d in model:GetDescendants() do
			local aspect = d:GetAttribute("Aspect")
			if d:IsA("BasePart") and COLORS[aspect] then
				local lights = {}
				for _, l in d:GetDescendants() do
					if l:IsA("Light") then
						table.insert(lights, l)
					end
				end
				table.insert(signal.lamps, { part = d, aspect = aspect, lights = lights })
			end
		end
		local arm = model:FindFirstChild("Arm")
		if arm and arm:IsA("Model") and arm.PrimaryPart then
			signal.arm = arm
			signal.way = arm:GetAttribute("Way") or 1
			signal.level = arm:GetPivot() * CFrame.Angles(0, 0, -math.rad(arm:GetAttribute("Turned") or 0) * signal.way)
		end
		table.insert(signals, signal)
		byName[model.Name] = signal
	end
end

local function show(signal, aspect)
	if signal.showing == aspect then
		return
	end
	signal.showing = aspect
	signal.model:SetAttribute("Showing", aspect)
	for _, lamp in signal.lamps do
		local on = lamp.aspect == aspect
		lamp.part.Color = if on then COLORS[lamp.aspect].on else COLORS[lamp.aspect].off
		lamp.part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		for _, light in lamp.lights do
			light.Enabled = on
		end
	end
	if signal.arm then
		signal.arm:PivotTo(signal.level * CFrame.Angles(0, 0, math.rad(ARM[aspect]) * signal.way))
	end
end

-- Whether anything at one of `trains` (positions) is on the track along points.
local function anyOn(points, trains)
	for _, at in trains do
		for i = 2, #points do
			local a, b = points[i - 1], points[i]
			local along = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local out = Vector3.new(at.X - a.X, 0, at.Z - a.Z)
			local t = math.clamp(out:Dot(along) / math.max(along:Dot(along), 1e-6), 0, 1)
			if (out - along * t).Magnitude <= NEAR and math.abs(at.Y - (a.Y + (b.Y - a.Y) * t)) <= 16 then
				return true
			end
		end
	end
	return false
end

while true do
	local tag = holder:GetAttribute("TrainTag")
	local trains = {}
	for _, train in CollectionService:GetTagged(if type(tag) == "string" and tag ~= "" then tag else "Train") do
		if (train:IsA("BasePart") or train:IsA("Model")) and train:IsDescendantOf(workspace) then
			table.insert(trains, train:GetPivot().Position)
		end
	end
	for _, signal in signals do
		signal.taken = signal.model:GetAttribute("Hold") == true or anyOn(signal.points, trains)
	end
	for _, signal in signals do
		local after = byName[signal.model:GetAttribute("Next") or ""]
		show(signal, if signal.taken then "Red" elseif after and after.taken then "Yellow" else "Green")
	end
	task.wait(LOOK)
end
]==]

-- Puts the script into `holder`, the Model a track's signals are in; tag: what trains are tagged with. Returns why it couldn't
-- be, if it couldn't.
function SignalScript.install(holder: any, tag: string): string?
	holder:SetAttribute("TrainTag", if tag ~= "" then tag else "Train")
	local control = Instance.new("Script")
	control.Name = SignalScript.NAME
	local ok = pcall(function()
		(control :: any).Source = SignalScript.SOURCE
	end)
	if not ok then
		control:Destroy()
		return "Studio didn't let Road Builder write the script that works the signals: allow Script Injection for it "
			.. "(Plugins tab > Manage Plugins), then build again"
	end
	control.Parent = holder
	return nil
end

return SignalScript
