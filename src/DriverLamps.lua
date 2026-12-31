--[[
	DriverLamps: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Lamps: SOURCE is what it says.
	(CarModels puts the same lamps into car models in Studio: what's changed in where they go here is to be changed there too.)
]]

return {
	NAME = "Lamps",
	SOURCE = [==[
-- The cars' lamps: turn signals, brake lights and headlights (settings TurnSignals and Headlights), the lights of a siren that's on (and once Calls isn't "Never": how
-- they flash, SirenLights, and the headlights with them, SirenHeadlights), and the flashers of who makes way for one (Flashers).
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local set, cars = T.set, T.cars
	local Lighting = game:GetService("Lighting")
	local Players = game:GetService("Players")
	local BLINK, HEADS = 0.4, 0.3 -- how long a turn signal is lit, and then isn't; and each of the headlights, where they flash with a siren (seconds)
	-- How a siren's lights flash: how long each step is, and what's lit in it: 1: those on the left, 2: those on the right, 0: none. (None shorter than a tenth of a second:
	-- what the server changes gets to players in uneven steps, so anything faster looks choppy.)
	local PATTERNS = {
		["Taking Turns"] = { 0.2, { 1, 2 } }, ["Double Flash"] = { 0.1, { 1, 0, 1, 0, 2, 0, 2, 0 } }, Slow = { 0.5, { 1, 2 } },
	}
	local MOST, SEEN = 16, 700 -- how many lamps of a siren flash at most, as each change goes to every player; and how near to one of them, or none does (studs)
	-- How slow one goes that has its flashers on while it makes way (those at their side drive on at 20: see ASIDE in Sirens); and how fast, for them to go off again before
	-- that's over (studs a second)
	local CREEPS, GOES = 22, 30
	local BEFORE = 60 -- how far before a turn a car signals
	local SLOWS = 4 -- how fast it has to slow down (studs a second, every second) for its brake lights to come on
	local SIGNALS = { "LeftSignal", "RightSignal", "Hazard" }

	-- What's needed: lamps at all; and headlights, on models that have none, too: those a car without a horn flashes (car.flash) count.
	local function flashes()
		return set.Honking and not string.find(set.HornSound, "%S")
	end
	local function wanted()
		return set.TurnSignals or set.Headlights ~= "Off" or flashes() or set.Flashers
	end
	-- (whether AI cars' sirens have all that's set for them: see Calls)
	local function called()
		return set.Calls ~= "Never"
	end

	-------------------- Which parts of a car are lamps --------------------

	-- A part is a lamp by the attribute CarLamp (one of these) on it, or on a model or folder it's in, or by what those are called: LeftSignal,
	-- BlinkerL, "Turn Signal Right", BrakeLight, Taillight, Headlight and the like. A turn signal whose name doesn't say which side it's on goes
	-- by where it is. Parts named Siren are a siren's lights, or those with CarLamp = "Siren".
	local LAMPS = { LeftSignal = true, RightSignal = true, Brake = true, Head = true, Hazard = true, Siren = true }
	local NOT = { "housing", "frame", "bracket", "trim", "bezel", "holder", "mount", "glass", "cover", "plate", "interior", "reverse", "backup" }
	local SIREN = { red = true, blue = true, light = true, lights = true, lamp = true, l = true, r = true, left = true, right = true }
	local SIDES = { L = "Left", FL = "Left", RL = "Left", BL = "Left", R = "Right", FR = "Right", RR = "Right", BR = "Right" }

	local function sideIn(name)
		local low, side = string.lower(name), nil
		if string.find(low, "left") then
			return "Left"
		elseif string.find(string.gsub(low, "bright", ""), "right") then
			return "Right"
		end
		-- (an L or an R of its own, by where capitals begin: "SignalFR", "blinker_l")
		local apart = string.gsub(string.gsub(name, "(%l)(%u)", "%1 %2"), "(%u)(%u%l)", "%1 %2")
		for word in string.gmatch(apart, "%a+") do
			side = SIDES[string.upper(word)] or side
		end
		return side
	end
	local function lampIn(name)
		local low = string.gsub(string.lower(name), "%A", "")
		local function has(words)
			for _, word in words do
				if string.find(low, word, 1, true) then
					return true
				end
			end
			return false
		end
		local light = has({ "light", "lamp" })
		if has(NOT) then
			return nil
		elseif has({ "hazard" }) then
			return "Hazard"
		elseif has({ "signal", "blinker", "indicator", "winker", "flasher" }) or (light and has({ "turn" })) then
			return "Signal"
		elseif (light and has({ "brake", "tail", "stop", "rear" })) or string.find(low, "^[lr]?brakes?[lr]?$") then
			return "Brake"
		elseif (light and has({ "head", "front" })) or has({ "lowbeam", "highbeam" }) then
			return "Head"
		end
		return nil
	end
	local function lampOf(part, model, box)
		local what, side, d = nil, nil, part
		local rest = string.match(string.gsub(string.lower(part.Name), "%A", ""), "^siren(.*)")
		if rest and (rest == "" or SIREN[rest]) then
			return "Siren"
		end
		while d and d ~= model do
			local given = d:GetAttribute("CarLamp")
			if LAMPS[given or ""] then
				return given
			end
			what, side = what or lampIn(d.Name), side or sideIn(d.Name)
			d = d.Parent
		end
		if what == "Signal" then
			return (side or (if box.CFrame:PointToObjectSpace(part.Position).X < 0 then "Left" else "Right")) .. "Signal"
		end
		return what
	end

	-- The lights of a siren in a model that has none of those: what lies in its light bar, if a model or folder in it is called that, or something like it.
	local BARS = { els = true, lightbar = true, lightbars = true, beacon = true, beacons = true, strobe = true, strobes = true, siren = true, sirens = true }
	local WITH = { bar = true, bars = true, emergency = true, police = true, warning = true, visor = true, grille = true, grill = true }
	local function isBar(name)
		-- (whole words, by where capitals begin: every car has Wheels, which isn't ELS)
		local words, bar, light = string.gsub(string.gsub(name, "(%l)(%u)", "%1 %2"), "(%u)(%u%l)", "%1 %2"), false, false
		for word in string.gmatch(string.lower(words), "%a+") do
			if BARS[word] then
				return true
			end
			bar, light = bar or WITH[word] == true, light or word == "light" or word == "lights" or word == "lamp" or word == "lamps"
		end
		return bar and light
	end
	-- (whether a part in there is a light by its looks: it glows, has a light in it, or is red, blue, amber or, if it's small and no clear cover, white)
	local function isLight(d)
		local c, low = d.Color, string.lower(d.Name)
		local most, least = math.max(c.R, c.G, c.B), math.min(c.R, c.G, c.B)
		for _, word in { "base", "housing", "frame", "bracket", "mount", "cover", "plate" } do
			if string.find(low, word, 1, true) then
				return false
			end
		end
		return d.Material == Enum.Material.Neon or d:FindFirstChildWhichIsA("Light", true) ~= nil or (most > 0.3 and most - least > 0.55 * most)
			or (least > 0.75 and d.Size.X * d.Size.Y * d.Size.Z < 2 and (d.Transparency < 0.3 or d.Transparency == 1))
	end
	local function barIn(model, box)
		local list = {}
		for _, d in model:GetDescendants() do
			local at = if d:IsA("BasePart") and d ~= box and lampOf(d, model, box) == nil then d else nil
			while at and at ~= model do
				if isBar(at.Name) then
					table.insert(list, if isLight(d) then d else nil)
					break
				end
				at = at.Parent
			end
		end
		return list
	end

	-------------------- What they look like --------------------

	local NEON, PLASTIC = Enum.Material.Neon, Enum.Material.SmoothPlastic
	local AMBER, RED, WHITE, BLUE = Color3.fromRGB(255, 150, 20), Color3.fromRGB(255, 40, 30), Color3.fromRGB(255, 246, 220), Color3.fromRGB(40, 90, 255)
	local BLACK = Color3.new(0, 0, 0)

	-- A lamp: { part, own (its look in the model), off, dim (a tail light at night), on, state (which of those it has now), lights (the Lights in
	-- it, and whether they were on) }. Lit, it glows in its own color, if that's a lamp's; one that's lit in the model all the time has a darker
	-- look for when it isn't.
	local function newLamp(part, what)
		local c = part.Color
		local most, least = math.max(c.R, c.G, c.B), math.min(c.R, c.G, c.B)
		local fits = most > 0.6 and (if what == "Head" then most - least < 0.35 else most - least > 0.35)
		local color = if fits then c elseif what == "Head" then WHITE elseif what == "Brake" or (what == "Siren" and most < 0.05) then RED
			elseif what == "Siren" then Color3.new(c.R / most, c.G / most, c.B / most) else AMBER
		local own = { Material = part.Material, Color = c, Transparency = part.Transparency }
		local always = part.Material == NEON and part.Transparency < 1
		local lamp = {
			part = part, own = own, state = "own", lights = {},
			on = { Material = NEON, Color = color, Transparency = 0 },
			dim = { Material = NEON, Color = color:Lerp(BLACK, 0.5), Transparency = 0 },
			off = if always then { Material = PLASTIC, Color = color:Lerp(BLACK, if what == "Head" then 0.12 else 0.45), Transparency = part.Transparency }
				else own,
		}
		-- (a siren's flash is to be seen by day too: brighter than the part is when it's lit, and darker in between)
		if what == "Siren" and called() then
			local top = math.max(color.R, color.G, color.B)
			lamp.on.Color = Color3.new(color.R / top, color.G / top, color.B / top)
			lamp.off = if part.Transparency < 1 then { Material = PLASTIC, Color = color:Lerp(BLACK, 0.6), Transparency = part.Transparency } else own
		end
		for _, d in part:GetDescendants() do
			if d:IsA("Light") then
				lamp.lights[d] = d.Enabled
			end
		end
		return lamp
	end
	local function show(lamps, state)
		if lamps.state == state then
			return
		end
		lamps.state = state
		for _, lamp in ipairs(lamps) do
			if lamp.state ~= state then
				local was = lamp[lamp.state]
				for name, value in lamp[state] do
					if was[name] ~= value then
						lamp.part[name] = value
					end
				end
				lamp.state = state
				for light, before in lamp.lights do
					light.Enabled = if state == "own" then before else state == "on"
				end
			end
		end
	end

	-------------------- Lamps for models that have none --------------------

	-- How far along the car its body begins (dir -1: seen from the front) or ends (1: from behind) x studs to its right of its middle and y over
	-- the ground; nil: there's nothing there. bodies: its parts, { frame (seen from its middle on the ground), size, wedge, round (a cylinder's
	-- directions across, or a ball's) }; meshes and unions by their boxes. (at, axis: along any other line)
	local function bodyAt(bodies, x, y, dir, at, axis)
		local best = nil
		for _, body in bodies do
			local from, size = body.frame:PointToObjectSpace(at or Vector3.new(x, y, 0)), body.size
			local along = body.frame:VectorToObjectSpace(axis or Vector3.zAxis)
			local low, high = -math.huge, math.huge
			-- (keeps what of the line has at + t * by no more than most)
			local function clip(at, by, most)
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

	-- What lamps a model gets where it has none of a kind: { what, name, at which end (-1: the front), how far out (of half its width), how high
	-- (times the usual), wide, high }.
	local ADDED = {
		{ "LeftSignal", "LeftSignal", -1, -0.88, 0.8, 0.55, 0.4, AMBER }, { "LeftSignal", "LeftSignal", 1, -0.88, 0.8, 0.55, 0.4, AMBER },
		{ "RightSignal", "RightSignal", -1, 0.88, 0.8, 0.55, 0.4, AMBER }, { "RightSignal", "RightSignal", 1, 0.88, 0.8, 0.55, 0.4, AMBER },
		{ "Brake", "BrakeLight", 1, -0.64, 1, 0.9, 0.4, RED }, { "Brake", "BrakeLight", 1, 0.64, 1, 0.9, 0.4, RED },
		{ "Head", "Headlight", -1, -0.66, 1, 0.9, 0.45, WHITE }, { "Head", "Headlight", -1, 0.66, 1, 0.9, 0.45, WHITE },
	}
	local function bodiesOf(model, ground)
		local bodies = {}
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 1 and not d:FindFirstAncestorWhichIsA("Model"):FindFirstChildWhichIsA("Humanoid") then
				local shape = if d:IsA("Part") then d.Shape else nil
				table.insert(bodies, {
					frame = ground:ToObjectSpace(d.CFrame), size = d.Size, wedge = d:IsA("WedgePart"),
					round = if shape == Enum.PartType.Cylinder then Vector3.new(0, 1, 1) elseif shape == Enum.PartType.Ball then Vector3.one else nil,
				})
			end
		end
		return bodies
	end
	-- (one of them, not to be seen till it's lit)
	local function addLamp(model, box, name, what, size, frame, color)
		local lamp, weld = Instance.new("Part"), Instance.new("WeldConstraint")
		lamp.Name, lamp.Size, lamp.CFrame = name, size, frame
		lamp.Material, lamp.Color, lamp.Transparency, lamp.CastShadow = NEON, color, 1, false
		lamp.Anchored, lamp.CanCollide, lamp.CanTouch, lamp.CanQuery, lamp.Massless = false, false, false, false, true
		lamp:SetAttribute("CarLamp", what)
		weld.Part0, weld.Part1, weld.Parent = box, lamp, lamp
		lamp.Parent = model
		return lamp
	end
	local function addLamps(model, box, kind, needs)
		local ground = box.CFrame * kind.frame
		local bodies = bodiesOf(model, ground)
		local scale, usual = kind.width / 6.5, math.clamp(kind.high * 0.38, 1, 3.2)
		for _, new in ADDED do
			local what, name, dir, out, up, wide, high, color = table.unpack(new)
			if needs[what] then
				-- (where the body reaches as far as that end, or nearly: further in, or higher or lower, if it's round there)
				local at, short = nil, math.huge
				for _, inward in { 1, 0.9, 0.8, 0.65, 0.5 } do
					for _, other in { 1, 1.25, 0.8, 1.55, 0.6 } do
						local x, y = out * inward * kind.width / 2, usual * up * other
						local z = if short > 0.12 * kind.length then bodyAt(bodies, x, y, dir) else nil
						if z and kind.length / 2 - z * dir < short - 0.05 then
							at, short = Vector3.new(x, y, z), kind.length / 2 - z * dir
						end
					end
				end
				at = at or Vector3.new(out * kind.width / 2, usual * up, dir * kind.length / 2)
				addLamp(model, box, name, what, Vector3.new(wide * scale, high * scale, 0.4), ground * CFrame.new(at.X, at.Y, at.Z + dir * (0.06 - 0.2)), color)
			end
		end
	end
	-- Two lights of a siren on the roof of a model that has none: where that's highest, as near to its middle as can be.
	local function addSiren(model, box, kind)
		local ground, x = box.CFrame * kind.frame, 0.2 * kind.width
		local bodies, best, top = bodiesOf(model, ground), nil, -math.huge
		for _, share in { -0.05, 0, -0.1, 0.05, -0.15, 0.1, -0.2, 0.15, -0.25, 0.2, -0.3, 0.25, -0.35, 0.3 } do
			local z = share * kind.length
			local a = bodyAt(bodies, 0, 0, 1, Vector3.new(-x, 0, z), Vector3.yAxis)
			local b = bodyAt(bodies, 0, 0, 1, Vector3.new(x, 0, z), Vector3.yAxis)
			if a and b and math.min(a, b) > top + 0.05 then
				best, top = z, math.min(a, b)
			end
		end
		local size = Vector3.new(0.24 * kind.width, 0.06 * kind.width, 0.12 * kind.width)
		local list = {}
		for i, color in { RED, BLUE } do
			list[i] = addLamp(model, box, "Siren", "Siren", size, ground * CFrame.new(if i == 1 then -x else x, (if best then top else kind.high) + size.Y / 2 - 0.02, best or 0), color)
		end
		return list
	end

	-- A model's lamps, by what they are, once those it has none of that are needed now have been added.
	local function lampsIn(model, box, kind)
		local found = { LeftSignal = {}, RightSignal = {}, Brake = {}, Head = {}, Hazard = {}, Siren = {} }
		local function find()
			for _, d in model:GetDescendants() do
				local what = if d:IsA("BasePart") and d ~= box then lampOf(d, model, box) else nil
				if what then
					table.insert(found[what], d)
				end
			end
		end
		find()
		local emergency = kind.kind == "Emergency" and called()
		local signals, heads = set.TurnSignals or set.Flashers, set.Headlights ~= "Off" or flashes() or (emergency and set.SirenHeadlights)
		local needs = {
			LeftSignal = signals and #found.LeftSignal == 0, RightSignal = signals and #found.RightSignal == 0, Brake = set.TurnSignals and #found.Brake == 0,
			Head = heads and #found.Head == 0,
		}
		if needs.LeftSignal or needs.RightSignal or needs.Brake or needs.Head then
			addLamps(model, box, kind, needs)
			for _, list in found do
				table.clear(list)
			end
			find()
		end
		if emergency and #found.Siren == 0 then
			found.Siren = barIn(model, box)
			for _, d in found.Siren do
				d:SetAttribute("CarLamp", "Siren") -- (for its copies: they needn't be looked for again)
			end
			found.Siren = if found.Siren[1] then found.Siren else addSiren(model, box, kind)
		end
		return found
	end

	-------------------- What's lit --------------------

	-- Which way a car on a way turns: "Left", "Right" or false; out of a roundabout it's to the outer side, onto and off a highway to where the
	-- lane is that it goes to.
	local left = T.top:GetAttribute("DriveOn") == "Left"
	local sides = {}
	local function sideOf(way)
		local side = sides[way]
		if side == nil then
			local turn = way.turn
			side = false
			if turn == "Left" or turn == "Right" then
				side = turn
			elseif turn == "UTurn" then
				side = if left then "Right" else "Left"
			elseif turn == "Exit" then
				side = if left then "Left" else "Right"
			elseif turn == "Merge" or turn == "Leave" or turn == "Join" then
				local out = way.first.look:Cross(Vector3.yAxis):Dot(way.at[#way.at] - way.at[1])
				side = if math.abs(out) < 4 then false elseif out > 0 then "Right" else "Left"
			end
			sides[way] = side
		end
		return side
	end
	-- (until its rear wheels are through)
	local function turning(car)
		local leg = car.back
		while leg and leg.from < car.odo + BEFORE do
			local side = sideOf(leg.way)
			if side then
				return side
			end
			leg = leg.next
		end
		return nil
	end

	-- (blinks: the cars that signal; flashing: those that flash their headlights at someone; sirens: those that have a siren's lights)
	local night, blinks, flashing, sirens = false, {}, {}, {}
	local function headsOn()
		return set.Headlights == "Always" or (set.Headlights == "At Night" and night)
	end
	local function blink(car)
		local lit = (T.now - car.blinkFrom) % (2 * BLINK) < BLINK
		if lit ~= car.blinkLit then
			car.blinkLit = lit
			for _, what in SIGNALS do
				local on = lit and (car.blinks == "Hazard" or what == car.blinks .. "Signal")
				show(car.lamps[what], if on then "on" else "off")
			end
		end
	end

	local function headlights(car)
		show(car.lamps.Head, if headsOn() then "on" elseif set.Headlights ~= "Off" then "off" else "own")
	end
	-- (twice, for as long as a blink of an eye)
	local function flashAt(car)
		local left = car.flashTill - T.now
		if left > 0 then
			show(car.lamps.Head, if left % 0.3 > 0.15 then "on" else "off")
		else
			flashing[car], car.flashTill = nil, nil
			headlights(car)
		end
	end

	-- What of a car's lamps are lit now (ten times a second; and what blinks, in between).
	local function look(car)
		local lamps = car.lamps
		if not lamps then
			return
		end
		if set.TurnSignals or set.Flashers then
			-- (who stands, or nearly, for a siren to get by has its flashers on, if they're to be)
			local waits = if set.Flashers and T.sirens and car.speed < (if car.waiting then GOES else CREEPS) and T.yields(car) then "Hazard" else nil
			car.waiting = waits ~= nil
			local signal = if set.TurnSignals then car.signal or waits or turning(car) else waits
			if signal ~= car.blinks then
				if not car.blinks then
					car.blinkFrom = T.now
				end
				car.blinks, car.blinkLit, blinks[car] = signal, nil, if signal then true else nil
				if not signal then
					for _, what in SIGNALS do
						show(lamps[what], "off")
					end
				end
			end
			-- (on by SLOWS; off again well below that: it doesn't flicker)
			local slows = (car.lampSpeed - car.speed) / math.max(T.now - car.lampAt, 0.01)
			car.braking = car.speed < 0.5 or slows > (if car.braking then SLOWS / 2 else SLOWS)
			car.lampSpeed, car.lampAt = car.speed, T.now
		end
		show(lamps.Brake, if set.TurnSignals and car.braking then "on" elseif headsOn() then "dim" elseif set.TurnSignals then "off" else "own")
		if car.headHalf then
			car.flash = nil -- (they flash with its siren already)
		elseif car.flash then
			car.flash, car.flashTill, flashing[car] = nil, T.now + 0.6, true
		elseif not car.flashTill then
			headlights(car)
		end
	end

	-- A siren's lights: those on the left and on the right in turn, by the pattern that's set; slowly where only its lights are on, as it stands where it was called to. (While
	-- Calls is "Never": red and blue in turn, or, all of one color, every other one.) And its headlights, if they're to flash too.
	local function flash(car)
		local says, all = car.model:GetAttribute("Siren"), called()
		local on = (says == true or says == "Lights") and not (all and car.unseen)
		local half, heads = nil, nil
		if on then
			local pattern = PATTERNS[if not all then "Taking Turns" elseif says == "Lights" then "Slow" else set.SirenLights] or PATTERNS["Taking Turns"]
			half = pattern[2][T.now // pattern[1] % #pattern[2] + 1]
			heads = if all and says == true and set.SirenHeadlights and car.lamps.Head[1] then T.now // HEADS % 2 + 1 else nil
			if heads and car.flashTill then
				flashing[car], car.flashTill = nil, nil
			end
		end
		if half ~= car.sirenHalf then
			car.sirenHalf = half
			for _, lamp in car.lamps.Siren do
				show({ lamp }, if not half then "own" elseif lamp.hand == half then "on" else "off")
			end
		end
		if heads ~= car.headHalf then
			car.headHalf = heads
			car.lamps.Head.state = nil
			if heads then
				for _, lamp in car.lamps.Head do
					show({ lamp }, if lamp.hand == heads then "on" else "off")
				end
			else
				headlights(car)
			end
		end
	end
	-- Which half of them each is of.
	local function sort(car)
		local all, middle = called(), 0
		for _, what in { "Siren", "Head" } do
			for i, lamp in car.lamps[what] do
				local c, x = lamp.own.Color, car.box.CFrame:PointToObjectSpace(lamp.part.Position).X / car.kind.width
				if what == "Siren" and not all then
					lamp.hand = if (if math.abs(c.B - c.R) > 0.2 then c.B > c.R else i % 2 == 0) then 2 else 1
				elseif math.abs(x) < 0.04 then
					middle += 1
					lamp.hand = middle % 2 + 1
				else
					lamp.hand = if x < 0 then 1 else 2
				end
			end
		end
	end

	-------------------- At work --------------------

	-- Finds a car's lamps (again: after a setting has changed), all as they're in its model.
	local function fit(car)
		for _, lamps in car.lamps or {} do
			show(lamps, "own")
		end
		car.lamps, car.blinks, car.blinkLit, car.sirenHalf, car.flashTill, car.headHalf = nil, nil, nil, nil, nil, nil
		blinks[car], flashing[car], sirens[car] = nil, nil, nil
		if not car.model or not (wanted() or car.kind.sirenLights) then
			return
		end
		car.lamps, car.lampSpeed, car.lampAt = {}, car.speed, T.now
		for what, parts in lampsIn(car.model, car.box, car.kind) do
			local lamps = {}
			-- (of too many of a siren's as many as may be, evenly)
			local count = if what == "Siren" and called() then math.min(#parts, MOST) else #parts
			for i = 1, count do
				lamps[i] = newLamp(parts[math.ceil(i * #parts / count)], what)
			end
			car.lamps[what] = lamps
		end
		sort(car)
		sirens[car] = if car.lamps.Siren[1] then true else nil
		if wanted() then
			look(car)
		end
	end

	local turn, due, clock = 0, 0, math.huge
	local function tick(dt)
		clock += dt
		if clock > 0.5 then
			clock = 0
			local hour = Lighting.ClockTime
			night = hour < 6.3 or hour > 17.7
			local eyes = {}
			for _, player in if next(sirens) and called() then Players:GetPlayers() else {} do
				local body = player.Character and player.Character.PrimaryPart
				table.insert(eyes, if body then body.Position else nil)
			end
			for car in sirens do
				car.unseen = eyes[1] ~= nil and car.at ~= nil
				for _, at in if car.unseen then eyes else {} do
					car.unseen = car.unseen and (at - car.at).Magnitude > SEEN
				end
			end
		end
		due = if wanted() then math.min(due + #cars * dt * 10, #cars) else 0
		while due >= 1 do
			due -= 1
			turn = turn % #cars + 1
			look(cars[turn])
		end
		for car in blinks do
			blink(car)
		end
		for car in flashing do
			flashAt(car)
		end
		for car in sirens do
			flash(car)
		end
	end
	local function gone(car)
		blinks[car], flashing[car], sirens[car] = nil, nil, nil
	end

	-- Has all that done only while it's of use. The models get what they lack first, so that every car made of them has it.
	local HOOKS = { tick = tick, made = fit, gone = gone }
	local function start()
		local any = wanted()
		for _, kind in T.kinds do
			local lamps = if wanted() or kind.sirenLights == nil then lampsIn(kind.model, kind.model.PrimaryPart, kind) else nil
			kind.sirenLights = if lamps then lamps.Siren[1] ~= nil else kind.sirenLights
			any = any or kind.sirenLights
		end
		for what, fn in HOOKS do
			local i = table.find(T.on[what], fn)
			if any and not i then
				table.insert(T.on[what], fn)
			elseif i and not any then
				table.remove(T.on[what], i)
			end
		end
		clock = math.huge
		for _, car in cars do
			fit(car)
		end
	end
	table.insert(T.on.meets, start) -- (the car models are there: at first, and when they've been read again)
	table.insert(T.on.changed, function(name)
		if name == "Calls" or (name == "SirenHeadlights" and called()) then
			for _, kind in T.kinds do
				kind.sirenLights = nil -- (looked for again: they may be other ones now)
			end
			start()
		elseif name == "TurnSignals" or name == "Headlights" or name == "Honking" or name == "HornSound" or name == "Flashers" then
			start()
		end
	end)
	start()
end
]==],
}
