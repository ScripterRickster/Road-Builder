--[[
	DriverReactions: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Reactions: SOURCE is what it says.
]]

return {
	NAME = "Reactions",
	SOURCE = [==[
-- Honking, and what happens after a crash.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local set, cars, on, walkers = T.set, T.cars, T.on, T.walkers
	local Players = game:GetService("Players")

	on.crashed = {} -- (car, by): something has hit it

	-------------------- Honking --------------------

	-- how long a car stands before it honks, how long it waits then before it does again, and how soon after another one (seconds)
	local WAITS, AGAIN, APART = 4, 6, 0.8

	-- Whether a car stands for something to honk at: a player in its way, or a car right in front of it that has no reason to stand.
	local function annoyed(car)
		local frame = car.box.CFrame
		for _, at in if set.StopForPlayers then walkers else {} do
			local v = frame:PointToObjectSpace(at)
			local ahead = -v.Z - car.length / 2
			if ahead > -2 and ahead < 16 and math.abs(v.X) < car.kind.width / 2 + 2 and math.abs(v.Y) < 9 then
				return true
			end
		end
		local lead, gap = T.inFront(car)
		if lead and lead.other then -- (somebody else's vehicle: not at a line, where it may have to wait)
			return gap < set.Gap + 6 and math.abs(lead.speed) < 0.5 and not lead.other.waits and lead.other.one.driven == true
		elseif not lead or gap > set.Gap + 6 or lead.speed > 0.5 or lead.cause then
			return false
		elseif lead.waits and T.now - lead.since < T.PATIENCE then
			return false -- (it waits its turn at a line)
		end
		-- (only the first of a row)
		local first, room = T.inFront(lead)
		return not (first and room < set.Gap + 6 and first.speed < 0.5)
	end

	local function honk(car)
		car.honked = T.now
		if car.horn == nil then
			local horn = car.model:FindFirstChild("Horn", true)
			horn = if horn and horn:IsA("Sound") then horn else nil
			local id = string.match(set.HornSound, "^%s*(%S+)%s*$")
			if not horn and id then
				horn = Instance.new("Sound")
				horn.Name, horn.Volume, horn.RollOffMinDistance, horn.RollOffMaxDistance = "Horn", 0.6, 15, 250
				horn.SoundId = if string.find(id, "://", 1, true) then id else "rbxassetid://" .. (string.match(id, "%d+") or "0")
				horn:SetAttribute("Own", true) -- (it's from the setting)
				horn.Parent = car.box
			end
			car.horn = horn or false
		end
		if car.horn then
			car.horn:Play()
		else
			car.flash = true -- (its headlights: see the part named Lamps)
			task.delay(0.6, function()
				car.flash = nil
			end)
		end
	end

	local nextLook, nextHonk = 0, 0
	local function listen()
		if T.now < nextLook then
			return
		end
		nextLook = T.now + 0.25
		for _, car in cars do
			if T.now < nextHonk then
				break
			elseif car.model and car.stood >= WAITS and not car.crash and T.now - (car.honked or -math.huge) >= AGAIN and annoyed(car) then
				nextHonk = T.now + APART
				honk(car)
			end
		end
	end

	-------------------- Crashes --------------------

	-- how long a car stands after one, how long it's left to itself at first, and how long it's given to get back to its place (seconds); how far
	-- off its place it's thrown by one (studs), and how fast a player's car has to be (studs a second); how hard it's held in its place: how much
	-- it'd be sped up by that, so that something heavy and fast can throw it off (studs a second, every second)
	local STANDS, LOOSE, BACK, OFF, HARD, HOLD = 8, 1.2, 5, 3, 20, 1000

	-- A car that has crashed has crash: { since, stands (it's upright again), looks (when it looks next whether its place is free), back (since when
	-- it's on its way back there) }.
	local fast = {} -- (how fast what each player sits in went a frame ago, and goes now, by its main part)

	local function crash(car, by, shove)
		if car.crash or not car.pull then
			return
		end
		car.crash, car.speed, car.signal = { since = T.now }, 0, "Hazard"
		car.pull.Enabled, car.turn.Enabled = false, false
		if shove then
			car.box.AssemblyLinearVelocity = shove
		end
		T.tell("crashed", car, by)
	end

	-- What a player sits in that a part belongs to: its model (or the seat), and how fast it went just before; nil: nothing.
	local function drivenBy(part)
		local root = part.AssemblyRootPart
		local own = if root then fast[root] else nil
		if own then
			return own.seat:FindFirstAncestorWhichIsA("Model") or own.seat, if own.before.Magnitude > own.now.Magnitude then own.before else own.now
		end
		return nil
	end

	-- Has a car notice what touches it, while crashes count.
	local function watch(car)
		if car.pull and not car.touch then
			car.pull.MaxForce = car.box.AssemblyMass * HOLD
			car.touch = car.box.Touched:Connect(function(part)
				if set.Crashes and not car.gone and not part:IsDescendantOf(T.holder) then
					local what, speed = drivenBy(part)
					car.touched, car.touchedAt = what or part, T.now
					local by = if what then speed - car.box.CFrame.LookVector * car.speed else Vector3.zero
					if by.Magnitude > HARD then
						crash(car, what, by * 0.4 + Vector3.yAxis * 4)
					end
				end
			end)
		end
	end
	local function ignore(car)
		if car.touch then
			car.touch:Disconnect()
			car.touch = nil
			if car.pull then
				car.pull.MaxForce = math.huge
			end
		end
	end

	-- Whether there's room for a car where it should be: nothing that moves (a player's car, say) is there.
	local function isRoom(car)
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { car.model, T.top }
		for _, part in workspace:GetPartBoundsInBox(car.turn.CFrame.Rotation + car.pull.Position, car.box.Size * 0.95, params) do
			if not part.Anchored and part.CanCollide then
				return false
			end
		end
		return true
	end

	-- What a car that has crashed does now. Returns whether it's to be taken away.
	local function recover(car)
		local it, box, pull, turn = car.crash, car.box, car.pull, car.turn
		local since = T.now - it.since
		if it.back then
			local off = (box.Position - pull.Position).Magnitude
			if off < 0.6 or T.now - it.back > BACK then
				pull.MaxVelocity, turn.MaxAngularVelocity = math.huge, math.huge
				car.crash, car.signal = nil, if car.stands then "Hazard" else nil
			end
		elseif since > STANDS then
			-- (back to its lane, where those behind it have kept its place: once there's nobody in it. Till then it's held where it stands)
			if T.now >= (it.looks or 0) then
				it.looks = T.now + 0.25
				local at, frame = pull.Position, turn.CFrame
				T.move(car) -- (where it belongs: it's pulled there from the next step of the physics on, unless that's taken back)
				if isRoom(car) then
					it.back, pull.MaxVelocity, turn.MaxAngularVelocity = T.now, 16, 4
					pull.Enabled, turn.Enabled = true, true
				else
					pull.Position, turn.CFrame = at, frame
				end
			end
			return since > STANDS + BACK and not it.back
		elseif since > LOOSE and not it.stands then
			-- (upright again, where it has come to rest)
			it.stands = true
			local at, up = box.Position, turn.CFrame.UpVector
			local look = box.CFrame.LookVector - up * box.CFrame.LookVector:Dot(up)
			look = if look.Magnitude > 0.1 then look.Unit else turn.CFrame.LookVector
			pull.Position = at - up * (at - pull.Position):Dot(up)
			turn.CFrame = CFrame.lookAt(Vector3.zero, look, up)
			pull.MaxVelocity, turn.MaxAngularVelocity = 12, 4
			pull.Enabled, turn.Enabled = true, true
		end
		return false
	end

	local function look()
		for root, own in fast do
			own.old = true
		end
		for _, player in Players:GetPlayers() do
			local human = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			local seat = human and human.SeatPart
			local root = seat and seat.AssemblyRootPart
			if root then
				local own = fast[root] or { now = root.AssemblyLinearVelocity }
				own.before, own.now, own.seat, own.old = own.now, root.AssemblyLinearVelocity, seat, nil
				fast[root] = own
			end
		end
		for root, own in fast do
			fast[root] = if own.old then nil else own
		end
		for i = #cars, 1, -1 do
			local car = cars[i]
			if car.crash then
				if recover(car) then
					T.remove(car, "Crashed")
				end
			elseif car.pull and car.box.Parent then
				watch(car)
				-- (behind its place it's only held up by something; to the side, upward or before it, it has been hit)
				local off, frame = car.box.Position - car.pull.Position, car.turn.CFrame
				local ahead = off:Dot(frame.LookVector)
				if ahead > OFF or (off - frame.LookVector * ahead).Magnitude > OFF then
					crash(car, if car.touched and T.now - car.touchedAt < 1 then car.touched else nil)
				end
			end
		end
	end

	-------------------- What's on --------------------

	table.insert(on.tick, function()
		if set.Honking then
			listen()
		end
		if set.Crashes and set.MoveBy == "Physics" then
			look()
		end
	end)
	local stands = false -- (whether what follows is in use)
	local function use()
		if stands or not set.Crashes then
			return
		end
		stands = true
		table.insert(on.stop, function(car)
			if car.crash then
				car.cause = true
				return 0
			end
			return nil
		end)
		-- (one that was thrown onto another lane is in the way there)
		table.insert(on.walkers, function(list)
			for _, car in cars do
				if car.crash and not car.crash.back and (car.box.Position - car.at).Magnitude > 2 then
					local frame = car.box.CFrame
					for _, share in { -0.45, 0, 0.45 } do
						table.insert(list, frame * Vector3.new(0, 0, share * car.length))
					end
				end
			end
		end)
	end
	use()
	table.insert(on.changed, function(name)
		if name == "Crashes" then
			use()
			for _, car in cars do
				if not set.Crashes and car.pull then
					ignore(car)
					if car.crash then -- (all are where they should be again)
						car.crash, car.signal = nil, nil
						car.pull.Enabled, car.turn.Enabled = true, true
						car.pull.MaxVelocity, car.turn.MaxAngularVelocity = math.huge, math.huge
						T.move(car)
					end
				end
			end
		elseif name == "HornSound" then
			for _, car in cars do
				if car.horn and car.horn:GetAttribute("Own") then
					car.horn:Destroy()
				end
				car.horn = nil
			end
		end
	end)
end
]==],
}
