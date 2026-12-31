--[[
	TrainExample: The example script that shows what a game's own scripts can do with the trains (AI Trains tab; see RunTrains, which says all there is):
	SOURCE is what it says, add(ui) puts it in ServerScriptService, turned off, in one undo step.
]]

local Config = require(script.Parent.Config)
local TrainScript = require(script.Parent.TrainScript)

local S = Config.S
local ServerScriptService = game:GetService("ServerScriptService")

local TrainExample: any = {}

TrainExample.SOURCE = [==[
--[[
	What your own scripts can do with the AI trains: an example from Road Builder. It's turned off: to try it, turn it on in its Properties (Enabled, or
	Disabled in older versions of Studio), and press Play. Take the pieces you need into scripts of your own. Everything there is, and all it can be
	given, is explained at the top of the ModuleScript named Trains, in the trains script.
]]

local ServerScriptService = game:GetService("ServerScriptService")
local Trains = require(ServerScriptService:WaitForChild("@DRIVER@"):WaitForChild("Trains"))

-- (a train is a Model while a player is near it, else just its number)
local function nameOf(train)
	return if typeof(train) == "Instance" then train.Name else "Train " .. train
end

-------------------- Being told what happens --------------------

Trains.Added:Connect(function(train)
	print(nameOf(train) .. " has come. There are " .. #Trains.All() .. " trains now.")
end)
Trains.Removed:Connect(function(train, why)
	print(nameOf(train) .. " is gone: " .. why) -- "Removed", "Fewer", "Line" (it's closed), ...
end)

-- station has Name, Model (the station), Line (the line's name) and Number (which stop of the line it is).
Trains.Arrived:Connect(function(train, station)
	print(nameOf(train) .. " stands at " .. station.Name) -- (say it over the station's loudspeakers, here)
end)
Trains.Left:Connect(function(train, station)
	print(nameOf(train) .. " leaves " .. station.Name)
end)

-- (who rides: give them points, say, or take a ticket)
Trains.Boarded:Connect(function(train, player)
	print(player.Name .. " got on " .. nameOf(train))
end)
Trains.GotOff:Connect(function(train, player)
	print(player.Name .. " got off " .. nameOf(train))
end)

-------------------- A train of your own --------------------

-- One more train, on any line that has room for it. With a line's name: Trains.Spawn({ Line = "Line 1" }); near a place: Trains.Spawn({ At = Vector3.new(0, 0, 0) })
local train, why = Trains.Spawn()
if train then
	Trains.SetSpeed(train, 60) -- slower than the others (percent)
	task.wait(10)
	Trains.Stop(train, 5) -- it stops, as soon as it can, for 5 seconds (without a number: until Trains.Go(train))
	Trains.Horn(train)
else
	print("No train could come in: " .. why)
end

-------------------- Lines --------------------

-- Take away the two dashes in front of what you'd like to try, and put in names of your game's.

-- Trains.CloseLine("Line 1", true)      -- no trains there any more; false opens it again
-- Trains.Remove(Trains.All()[1])        -- takes a train away
-- for _, player in Trains.Riders(train) do
--     print(player.Name .. " is on it")
-- end
]==]

-- Puts the example script in ServerScriptService, turned off, as one undo step.
function TrainExample.add(ui: any)
	local driver = TrainScript.find()
	local source = string.gsub(TrainExample.SOURCE, "@DRIVER@", function(): string
		return if driver then driver.Name elseif S.TrainScriptName ~= "" then S.TrainScriptName else Config.DEFAULTS.TrainScriptName
	end)
	local made: any = nil
	ui.record("Insert Example Script", function()
		made = Instance.new("Script")
		made.Name = "TrainExample"
		made.Disabled = true
		local ok = pcall(function()
			made.Source = source
		end)
		if not ok then
			error("Studio didn't let Road Builder write the script: allow Script Injection for it (Plugins tab > Manage Plugins), then try again.", 0)
		end
		-- (one that's there and wasn't changed makes way; one that was stays)
		for _, d in ServerScriptService:GetChildren() :: { any } do
			if d:IsA("Script") and d.Name == made.Name and d.Source == source then
				d.Parent = nil
			end
		end
		made.Parent = ServerScriptService
	end)
	Config.Selection:Set({ made })
	ui.setStatus("Put in the example script (ServerScriptService > TrainExample), turned off. Open it to read what your own scripts can do with the trains."
		.. (if driver then "" else " It needs the trains script: press Run Trains."))
end

return TrainExample
