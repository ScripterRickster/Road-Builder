--[[
	DriverSigns: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Signs: SOURCE is what it says. INSIDE
	are the two that lie in it: Look, which tells from what's in a vehicle whether its siren or only its light bar is on, and SirenWatch, a Script for
	players' own devices, where some vehicles show it to nobody else: it looks there with that same Look, and tells the server.
]]

return {
	NAME = "Signs",
	SOURCE = [==[
-- Whose siren is on among players' vehicles, and whose lights alone are.
-- A part of the script it's in, which starts it: T is what they all share.
--
-- WHO SAYS SO: the game itself: the attribute Siren of a Model a player sits in (true; "Lights": lights without a siren; false: it isn't on, whatever it looks like), or
-- the tag Siren on any Model. That always wins. With the setting FindSirens on, also what can be seen in what a player sits in (see Look, in here): by the server, and
-- on the screens of who sits in it, as some show it there alone (see SirenWatch, in here: the server says which vehicle it's to look at, it says what that shows).
-- The attribute SirenFound of a vehicle says what was seen there, and what showed it: "Siren: the sound Wail", "Lights: R4 flashes, on a player's screen".
--
-- T.playerSirens() -> { [model] = { model, state ("Siren" or "Lights"), at, look (where it is, and its front's direction), speed (studs a second) } }
return function(T)
	local Players, CollectionService = game:GetService("Players"), game:GetService("CollectionService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local set, on = T.set, T.on
	local LOOK = 0.2 -- how often it looks who sits in what, and at each vehicle: not all in one frame (seconds)
	local LEAVES = 600 -- how long one that somebody got out of with something on is still looked at (seconds)
	local OFTEN = 5 -- how many times a second somebody's device may tell something
	local AGAIN = 10 -- how often a device that hasn't said anything is asked once more: the vehicle may not have been there yet (seconds)
	local STATES = { Siren = 2, Lights = 1 } -- (which is more)
	local SHOWN = { Sound = { "the sound %s", "a sound" }, Value = { "the value %s", "a value" }, Lamps = { "%s flashes", "lamps flash" } } -- (what showed it: see Look)

	-- What a game says of a Model: "Siren", "Lights", false (it isn't on), or nil: nothing.
	local function given(model)
		local says = model:GetAttribute("Siren")
		return if says == true then "Siren" elseif says == "Lights" then "Lights" elseif says == false then false else nil
	end
	-- What SirenFound says. by, what: what showed it, and its name; screen: only somebody's device did (which can't tell a name: whoever cheats could have it say anything).
	local function found(state, by, what, screen)
		local words = SHOWN[by]
		return state .. (if not words then "" elseif what and #what < 50 then ": " .. string.format(words[1], what) else ": " .. words[2])
			.. (if screen then ", on a player's screen" else "")
	end

	-------------------- What's seen --------------------

	-- The vehicles that are looked at: { model, look (see Look), told (what the devices of who sits in it say, by player: { state, by }), seated (who sits in it), left (since
	-- when nobody does), state (what's seen now), next (when its turn is) }.
	local watched, turn = {}, 0
	-- Who's to look at which: { model, number (which look that is: what's told of an earlier one doesn't count), since, count (for OFTEN), at (when it was asked),
	-- heard (it has answered) }.
	local asked = {}
	local Look, folder, event = nil, nil, nil

	-- (anew: even if that's the one it was asked about last)
	local function ask(player, model, anew)
		local before = asked[player]
		if (before and before.model) ~= model or anew then
			if before and watched[before.model or ""] then
				watched[before.model].told[player] = nil -- (it's in another one now, or out of it)
			end
			asked[player] = { model = model, number = (if before then before.number else 0) + 1, since = T.now, count = 0, at = T.now }
			event:FireClient(player, model, asked[player].number)
		elseif model and not before.heard and T.now - before.at > AGAIN then
			before.at = T.now
			event:FireClient(player, model, before.number)
		end
	end
	-- (what a device says is never believed further than this: that of the vehicle its player was asked to look at, and only so often. Who has got out can still say that less
	-- is on, or nothing, but no more)
	local function hear(player, number, state, by)
		local own = asked[player]
		if not own or own.number ~= number or not (state == nil or STATES[state]) then
			return
		end
		if T.now - own.since > 1 then
			own.since, own.count = T.now, 0
		end
		own.count += 1
		local its = watched[own.model]
		if own.count <= OFTEN and its then
			local before = its.told[player]
			own.heard, its.next = true, T.now -- (it's its turn at once)
			if state == nil then
				its.told[player] = nil
			elseif its.seated[player] or (before and STATES[state] <= STATES[before.state]) then
				its.told[player] = { state = state, by = if type(by) == "string" and SHOWN[by] then by else nil }
			end
		end
	end
	local function forget(model)
		local its = watched[model]
		watched[model] = nil
		its.look.stop()
		for player, own in asked do
			if own.model == model and player.Parent then
				ask(player, nil)
			end
		end
		if its.state and model.Parent then
			model:SetAttribute("SirenFound", nil)
		end
	end

	local function seatOf(player)
		local human = player.Character and player.Character:FindFirstChildWhichIsA("Humanoid")
		return human and human.SeatPart
	end
	-- Whether what somebody sits in goes anywhere: a chair in a house with a siren on it is no vehicle. (What's anchored and has no driver's seat is one once it has moved.)
	local rests = setmetatable({}, { __mode = "k" })
	local function goes(model, seat)
		local own = rests[model]
		if not own then
			own = { at = seat.Position, yes = seat:IsA("VehicleSeat") or not (seat.AssemblyRootPart or seat).Anchored or model:FindFirstChildWhichIsA("VehicleSeat", true) ~= nil }
			rests[model] = own
		end
		own.yes = own.yes or (seat.Position - own.at).Magnitude > 3
		return own.yes
	end

	-- Which vehicles there are to look at, and whose devices are to.
	local function find()
		local now = {}
		for _, one in T.vehicles() do
			local model, seat, says = one.model, seatOf(one.players[1]), nil
			local at = seat
			while at and at ~= workspace and says == nil do -- (it may be said of any model the seat's in)
				says = if at:IsA("Model") then given(at) else nil
				at = at.Parent
			end
			if not model:IsA("Model") or not seat then
				continue
			elseif one.ignored or says ~= nil then
				if watched[model] then
					forget(model)
				end
			elseif watched[model] or goes(model, seat) then
				now[model] = true
				local its = watched[model]
				if not its then
					turn = (turn + 0.618) % 1 -- (evenly over the time from one look to the next, however many there are)
					its = { model = model, look = Look.new(model), told = {}, next = T.now + LOOK * turn }
					watched[model] = its
				end
				local before = its.seated or {}
				its.left, its.seated = nil, {}
				for _, player in one.players do
					its.seated[player] = true
					ask(player, model, not before[player]) -- (who has just sat down: what their device said outside may not have counted)
				end
			end
		end
		for model, its in watched do
			if not now[model] then
				its.left, its.seated = its.left or T.now, {}
			end
		end
		for player, own in asked do
			local its = watched[own.model or ""]
			if not player.Parent then
				asked[player] = nil
			elseif its and next(its.seated) and not its.seated[player] then
				ask(player, nil) -- (others sit in there now: what this one said doesn't count any longer)
			end
		end
	end
	-- What one of them shows.
	local function look(its)
		local model = its.model
		local state, by, what = its.look.state()
		local screen = false
		for player, says in its.told do
			if not player.Parent then
				its.told[player] = nil
			elseif not state or STATES[says.state] > STATES[state] then
				state, by, what, screen = says.state, says.by, nil, true
			end
		end
		if state ~= its.state then
			its.state = state
			model:SetAttribute("SirenFound", if state then found(state, by, what, screen) else nil)
		end
		if not model:IsDescendantOf(workspace) or given(model) ~= nil or (its.left and (state == nil or T.now - its.left > LEAVES)) then
			forget(model)
		end
	end

	-------------------- All of them --------------------

	local seen = setmetatable({}, { __mode = "k" }) -- (where each was a while ago, and when: how fast it goes)
	function T.playerSirens()
		local states, list, seats = {}, {}, {}
		for _, model in CollectionService:GetTagged("Siren") do
			states[model] = if model:IsA("Model") and model:IsDescendantOf(workspace) then "Siren" else nil
		end
		for _, player in Players:GetPlayers() do
			local seat = seatOf(player)
			local model = seat
			while model do
				model = model:FindFirstAncestorWhichIsA("Model")
				if model == workspace then
					break
				elseif model then
					states[model] = given(model) or states[model]
					seats[model] = if seat:IsA("VehicleSeat") then seat else seats[model]
				end
			end
		end
		for model, its in watched do
			states[model] = states[model] or its.state
		end
		for model, state in states do
			local pivot, was = model:GetPivot(), seen[model]
			if not was or T.now - was.time > 0.2 then
				local since = if was then T.now - was.time else math.huge
				was = { at = pivot.Position, time = T.now, speed = if since < 1.5 then (pivot.Position - was.at).Magnitude / since else 0 }
				seen[model] = was
			end
			-- (its front is where its driver looks; the pivot of a model may face anywhere)
			local look = if seats[model] then seats[model].CFrame.LookVector else pivot.LookVector
			list[model] = { model = model, state = state, at = pivot.Position, look = look, speed = was.speed }
		end
		return list
	end

	-------------------- At work --------------------

	local working, nextFind = false, 0
	local function tick()
		if T.now >= nextFind then
			nextFind = T.now + LOOK
			find()
		end
		for _, its in watched do
			if T.now >= its.next then
				its.next = math.max(its.next + LOOK, T.now + LOOK / 2)
				look(its)
			end
		end
	end
	local function stop()
		if working then
			working = false
			T.drop(on.tick, tick)
			for model in watched do
				forget(model)
			end
			asked = {}
			folder:Destroy()
		end
	end
	local function start()
		if working or not (set.FindSirens and set.Sirens and T.vehicles) then
			return
		end
		working = true
		Look = Look or require(script:WaitForChild("Look"))
		-- (what the devices need, there only while the game runs)
		folder, event = Instance.new("Folder"), Instance.new("RemoteEvent")
		folder.Name, event.Name, event.Parent = "RoadBuilderSirens", "Seen", folder
		script.Look:Clone().Parent = folder
		local watch = script:FindFirstChild("SirenWatch")
		if watch then
			watch = watch:Clone()
			watch.Parent, watch.Enabled = folder, true
		end
		event.OnServerEvent:Connect(hear)
		folder.Parent = ReplicatedStorage
		table.insert(on.tick, tick)
	end
	table.insert(on.changed, function(name)
		if name == "FindSirens" or name == "Sirens" then
			if set.FindSirens and set.Sirens then
				start()
			else
				stop()
			end
		end
	end)
	-- (once all parts are there: which vehicles there are is known by Others)
	table.insert(on.meets, start)
	script.Destroying:Connect(stop)
end
]==],
	INSIDE = {
		{
			NAME = "Look",
			SOURCE = [==[
-- Whether a vehicle's siren is on, or only its lights, from what's in it. The same on the server and on players' devices.
-- Look.new(model) -> { state() -> "Siren", "Lights" or nil, then what says so ("Sound", "Value" or "Lamps") and its name (asked a few times a second), stop() }
--
-- What's in the vehicle is gone through once, and what's added later as it comes, by the words in a thing's own name or in up to four it's inside of:
-- SOUNDS named as a siren, or as one of its tones: on while one can be heard, from half a second on (a tap isn't a siren). In a light bar a looped one may have any
-- name; so may one in a vehicle that's a police car or the like by its name, if its pitch goes up and down all the time, evenly.
-- VALUES and attributes named as a siren or a light bar: true, a number over 0, or a text but "Off" and the like. If the name says more than that it's on, it has to have
-- been off once since: it may only say what the vehicle has.
-- LAMPS: in a light bar; or, in a police car or the like, what has a light in it or a short name (R4, L12); not brake lights, turn signals and so on. They're listened to, as
-- just looking now and then misses fast ones. It's an emergency light if within three seconds a red or blue one flashed eight times (no turn signal is that fast), or two
-- took turns, hardly ever both lit, one of them red or blue. An amber beacon, hazard lights, a lamp that flickers or headlights in turn are none.
local Look = {}

local HEARD, ONCE = 0.5, 10 -- how long a sound has to play; how long one counts that isn't looped, as the server may not notice that it's over (seconds)
local HOLD = 2 -- how long it's on after the last sign of it: from one tone to the next there's a pause, and a horn mutes it (seconds)
local SPAN, FAST = 3, 8 -- how far back flashes count (seconds), and how many of one lamp in that time are enough
local QUIET = 1 -- once some lamps have shown it only those are listened to, till they've been still for so long (seconds)
local SLICE = 300 -- how many things are gone through in a frame, in all vehicles together (what's of no interest counts a tenth)
local ANEW = 0.5 -- how often, at most, it's worked out anew which lamps to look at (seconds)
local SOUNDS, VALUES, SPOTS, LAMPS = 16, 24, 16, 48 -- how many of them it looks at, at most (spots: parts that are lamps, or have some in them)

local function set(text)
	local words = {}
	for word in string.gmatch(text, "%S+") do
		words[word] = true
	end
	return words
end
local WORDS = {
	siren = set("siren sirens wail wailer yelp"),
	tone = set("priority piercer phaser hilo howler rumbler twotone 2tone"),
	bar = set("els lightbar lightbars emergency strobe strobes beacon beacons"),
	light = set("light lights"),
	-- (sounds that are no siren; and those that aren't, whatever they're called: songs)
	other = set("horn horns airhorn hooter honk beep beeps beeper engine motor idle rev revs exhaust turbo alarm click clicks switch button door skid tire tires tyre tyres brake brakes "
		.. "indicator blinker blinkers hazard hazards reverse reversing backup gear ignition crash chime jingle"),
	music = set("radio music song songs stereo playlist jukebox boombox soundtrack"),
	-- (values: what says that it's on, what may, and what's no such thing)
	on = set("on is active activated running playing"),
	state = set("enabled state status mode stage stages toggle toggled value"),
	setting = set("volume vol id ids pitch speed color colour brightness range key keys keybind bind button version name type kind class vehicle has have installed allowed can max min "
		.. "time delay interval duration rate count model team distance default config setting settings owner price group rolloff transparency size offset angle brake brakes horn off no not "
		.. "mute muted disabled found hazard hazards flasher flashers blinker blinkers signal signals available unlocked equipped"),
	-- (lamps that are something else)
	plain = set("brake brakes brakelight brakelights stop stoplight stoplights tail taillight taillights turn turnsignal turnsignals signal signals indicator indicators blinker blinkers "
		.. "hazard hazards headlight headlights headlamp headlamps head fog foglight foglights reverse reversing plate license interior cabin trunk dash dashboard gauge gauges needle "
		.. "screen drl parking takedown takedowns alley"),
	-- (vehicles: those that have one, and those whose lamps flash for fun, or for children)
	rescue = set("police sheriff sheriffs ambulance ambulances paramedic paramedics medic ems swat trooper troopers patrol interceptor constable cop cops fbi unmarked undercover rescue "
		.. "emergency firetruck fireengine firefighter firefighters firedept firedepartment firebrigade firechief polizei policia politie polizia carabinieri gendarmerie feuerwehr bomberos pompiers"),
	fire = set("fire"),
	fun = set("party disco dance rave limo limousine icecream circus carnival parade santa sleigh christmas school"),
	red = set("red"),
	blue = set("blue"),
}
local INSIDE = { siren = "siren", lightbar = "bar", police = "rescue", sheriff = "rescue", ambulance = "rescue" } -- (also in the middle of a word that's written without capitals)

-- What a name says: which of those are in it, as whole words, by where capitals and numbers begin (Wheels isn't ELS, a Firebird no fire engine). sure: nothing else is in it but
-- what it is and that it's on; only: nothing but on or state; short: as R4.
local known, count = {}, 0
local function says(name)
	local its = known[name]
	if its then
		return its
	end
	count += 1
	if count > 5000 then
		known, count = {}, 0
	end
	its = { sure = true, only = true, short = string.match(name, "^%a%d%d?$") ~= nil }
	local text, last = name, ""
	for _, where in { "(%l)(%u)", "(%u)(%u%l)", "(%a)(%d)", "(%d)(%a)" } do
		text = string.gsub(text, where, "%1 %2")
	end
	for word in string.gmatch(string.lower(text), "%w+") do
		local both, new = last .. word, {}
		for what, words in WORDS do
			new[what] = words[word] or words[both]
			its[what] = its[what] or new[what]
		end
		for part, what in INSIDE do
			if string.find(word, part, 1, true) then
				new[what], its[what] = true, true
			end
		end
		its.sure = its.sure and (new.siren or new.bar or new.on or new.light) ~= nil
		its.only = its.only and (new.on or new.state) ~= nil
		last = word
	end
	known[name] = its
	return its
end

local KINDS = {
	Sound = "Sound", AudioPlayer = "Sound", BoolValue = "Value", NumberValue = "Value", IntValue = "Value", StringValue = "Value",
	PointLight = "Light", SpotLight = "Light", SurfaceLight = "Light", SurfaceGui = "Shown", BillboardGui = "Shown", ParticleEmitter = "Shown", Beam = "Shown",
	Decal = "Decal", Texture = "Decal", Frame = "Frame", ImageLabel = "Image", TextLabel = "Text",
	Part = "Part", MeshPart = "Part", UnionOperation = "Part", WedgePart = "Part", CornerWedgePart = "Part", TrussPart = "Part",
	Model = "Holder", Folder = "Holder", Configuration = "Holder", VehicleSeat = "Holder", Seat = "Holder", Script = "Holder", LocalScript = "Holder",
}
-- (what of a lamp is listened to)
local EARS = {
	Light = { "Enabled", "Brightness", "Color" }, Shown = { "Enabled" }, Decal = { "Transparency" }, Frame = { "Visible", "BackgroundTransparency", "BackgroundColor3" },
	Image = { "Visible", "ImageTransparency", "ImageColor3" }, Part = { "Transparency", "Material", "Color" },
}
local NOTHING = set("off none false 0 no disabled idle stop stopped nil inactive")

-------------------- What a lamp shows --------------------

local function hueOf(color)
	local r, g, b = color.R, color.G, color.B
	local most = math.max(r, g, b)
	if r > 0.4 and g < 0.45 * r and b < 0.5 * r then
		return "Red"
	elseif b > 0.4 and r < 0.6 * b and g < 0.8 * b then
		return "Blue"
	end
	return if most < 0.25 then "Dark" elseif most - math.min(r, g, b) < 0.2 then "White" else "Other"
end
-- (whether what goes up and down is nearer to the most it has been than to the least; at `rest`, if it hasn't gone anywhere yet)
local function isUp(lamp, value, rest)
	lamp.least, lamp.most = math.min(lamp.least or value, value), math.max(lamp.most or value, value)
	return if lamp.most - lamp.least > 0.2 then value > (lamp.least + lamp.most) / 2 else value > rest
end
-- "Red", "Blue", "Other"; nil: it's dark.
local function shows(lamp)
	local d, kind, lit, color = lamp.thing, lamp.kind, nil, nil
	if kind == "Part" then
		local neon = d.Material == Enum.Material.Neon
		lamp.neon = lamp.neon or neon
		lit, color = isUp(lamp, 1 - d.Transparency, 0.1) and (neon or not lamp.neon), d.Color
	elseif kind == "Light" then
		lit, color = d.Enabled and isUp(lamp, d.Brightness, 0.01), d.Color
	elseif kind == "Shown" then
		lit = d.Enabled
	elseif kind == "Decal" then
		lit, color = isUp(lamp, 1 - d.Transparency, 0.1), d.Color3
	elseif kind == "Image" then
		lit, color = d.Visible and isUp(lamp, 1 - d.ImageTransparency, 0.1), d.ImageColor3
	else
		lit, color = d.Visible and isUp(lamp, 1 - d.BackgroundTransparency, 0.1), d.BackgroundColor3
	end
	lamp.learned = lamp.neon or (lamp.most ~= nil and lamp.most - lamp.least > 0.2) -- (it's known by now how it looks when it's lit, and when it isn't)
	if not lit then
		return nil
	end
	local hue = if color then hueOf(color) else "White"
	if hue == "Red" or hue == "Blue" then
		lamp.colored = true
		return hue
	elseif kind == "Part" or kind == "Frame" then
		return if hue == "Dark" or lamp.colored then nil else "Other" -- (one that's red at times is dark while it isn't)
	end
	return if hue == "Other" then hue else lamp.named or "Other" -- (a white light in a red lamp)
end

-- How long two lines (when something went on and off again: from, to) were both on.
local function both(a, b, since, now)
	local i, j, sum = 1, 1, 0
	while a.from[i] and b.from[j] do
		local x, y = a.to[i] or now, b.to[j] or now
		sum += math.max(math.min(x, y) - math.max(a.from[i], b.from[j], since), 0)
		if x < y then
			i += 1
		else
			j += 1
		end
	end
	return sum
end

-------------------- One vehicle --------------------

-- (what's gone through in this frame; where that's enough, whoever asks goes on in one of the next)
local round, gone = 0, 0
local function pause(much)
	gone += much
	while gone > SLICE do
		local was = round
		task.wait()
		if round == was then
			round, gone = round + 1, 0
		end
	end
end

function Look.new(model)
	local sounds, values, spots = {}, {}, {} -- (spots: by part, and by each lamp there: { part, rank, things: the lamps there })
	local lamps, order = {}, {} -- (the lamps that are looked at; and all spots, as they were found)
	local ears, fresh = {}, {} -- (what's listened to; and what has been added)
	local rescue, fun = false, false
	local stale, nextChoice, touched, proof = false, 0, false, nil -- (lamps have to be chosen anew, and when; one has changed; those that showed it)
	local signs = { Siren = { at = -math.huge }, Lights = { at = -math.huge } } -- (when there was the last sign of it, and of what)

	-- (what it's inside of, from the nearest on: up to four, the vehicle itself doesn't count. what(says) -> true: that's enough)
	local function climb(d, what)
		for _ = 1, 4 do
			if not d or d == model then
				return
			elseif what(says(d.Name)) then
				return
			end
			d = d.Parent
		end
	end

	local function addSound(d)
		local own, sure, inBar, never = says(d.Name), false, false, false
		local telling = own.siren or own.tone or d:GetAttribute("defaultVolume") ~= nil -- (the mark of the Emergency Vehicle Creator's)
		never = own.other or own.music
		climb(d.Parent, function(its)
			never = never or its.music or (its.other and not (telling or sure or inBar))
			sure = sure or its.siren or its.tone
			inBar = inBar or its.bar
			return never
		end)
		for _, one in sounds do
			never = never or one.thing == d
		end
		if not never then
			local named = telling or sure or inBar
			table.insert(sounds, if named then 1 else #sounds + 1, { thing = d, sure = telling or sure, inBar = inBar, audio = d.ClassName == "AudioPlayer", turns = {} })
			sounds[SOUNDS + 1] = nil
		end
	end

	-- (d: a value, or what has the attribute `name`)
	local function addValue(d, name)
		if name == "SirenFound" or #values >= VALUES then
			return -- (that's what this has found itself)
		end
		for _, one in values do
			if one.thing == d and one.name == name then
				return
			end
		end
		local own = says(name or d.Name)
		local loud, bar, sure = own.siren and not own.light, own.bar or (own.siren and own.light), own.sure and (own.on or (own.siren and not own.light))
		if name == "Stages" and d:HasTag("EVHVehicle") then -- (the Emergency Vehicle Creator's: which pattern its lights run, 0: none)
			bar, sure = true, true
		elseif own.setting then
			return
		elseif not loud and not bar and own.only then
			sure = not own.state
			climb(if name then d else d.Parent, function(its)
				loud, bar = its.siren and not its.light, its.bar or its.siren
				return bar
			end)
		end
		if loud or bar then
			table.insert(values, { thing = d, name = name, loud = loud, sure = sure })
		end
	end
	local function addAttributes(d)
		for name in d:GetAttributes() do
			addValue(d, name)
		end
	end

	local function addLamp(d, kind)
		local own = says(d.Name)
		local never, inBar, red, blue = own.plain, own.bar or own.siren, own.red, own.blue -- (which color it says it is)
		climb(d.Parent, function(its)
			never = never or (its.plain and not inBar)
			inBar = inBar or its.bar or its.siren
			if not (red or blue) then
				red, blue = its.red, its.blue
			end
			return never
		end)
		if never or not (inBar or kind == "Light" or own.short) then
			return
		end
		local part = if kind == "Part" then d else d:FindFirstAncestorWhichIsA("BasePart")
		part = if part and part:IsDescendantOf(model) then part else d
		local hue = if part:IsA("BasePart") then hueOf(part.Color) else nil
		local spot = spots[part]
		if not spot then
			spot = { part = part, rank = 3, things = {} }
			spots[part] = spot
			table.insert(order, spot)
		end
		-- (first of all what's in a light bar and is red or blue, glows, or has something in it that does; then lamps elsewhere; then the rest of the light bar)
		local good = kind ~= "Part" or own.short or red or blue or hue == "Red" or hue == "Blue" or d.Material == Enum.Material.Neon
		spot.rank = math.min(spot.rank, if inBar and good then 1 elseif not inBar then 2 else 3)
		local function add(thing, its)
			for _, lamp in spot.things do
				if lamp.thing == thing then
					return
				end
			end
			table.insert(spot.things, { thing = thing, kind = its, part = part, lines = {}, changed = -math.huge,
				named = if hue == "Red" or hue == "Blue" then hue elseif red then "Red" elseif blue then "Blue" else nil })
			spots[thing] = spot
		end
		add(d, kind)
		if part ~= d and part:IsA("BasePart") then
			add(part, "Part")
		end
		stale = true
	end

	-- Looks at one of the things in the vehicle, to see whether it may tell something.
	local function take(d)
		local kind = KINDS[d.ClassName]
		if not kind then
			return
		end
		rescue = rescue or says(d.Name).rescue == true and not says(d.Name).bar
		if kind == "Sound" then
			addSound(d)
		elseif kind == "Value" then
			addValue(d)
		elseif kind == "Text" then
			rescue = rescue or says(d.Text).rescue == true
		elseif kind ~= "Holder" then
			addLamp(d, kind)
		elseif #ears < 16 and (d.ClassName == "VehicleSeat" or says(d.Name).bar or says(d.Name).siren) then
			table.insert(ears, d.AttributeChanged:Connect(function(name)
				addValue(d, name)
			end))
		end
		addAttributes(d)
	end

	-------------------- Lamps --------------------

	local function note(lamp)
		local knew = lamp.learned
		local is, now = shows(lamp), os.clock()
		if lamp.learned and not knew then
			lamp.lines, lamp.is = {}, nil -- (so it may not have been lit before)
		end
		if is ~= lamp.is then
			local before = lamp.lines[lamp.is or ""]
			if before then
				before.to[#before.from] = now
			end
			if is then
				local line = lamp.lines[is] or { from = {}, to = {}, hue = is, lamp = lamp }
				lamp.lines[is] = line
				table.insert(line.from, now)
				if #line.from > 60 then
					table.remove(line.from, 1)
					table.remove(line.to, 1)
				end
			end
			lamp.is, lamp.changed, touched = is, now, true
		end
	end
	-- Listens to those lamps (nil: all that are looked at), and to no others.
	local function listen(to)
		for _, lamp in lamps do
			local yes = lamp.chosen and (to == nil or table.find(to, lamp) ~= nil)
			if yes and not lamp.ears then
				lamp.ears = {}
				for _, name in EARS[lamp.kind] do
					table.insert(lamp.ears, lamp.thing:GetPropertyChangedSignal(name):Connect(function()
						note(lamp)
					end))
				end
				lamp.is = shows(lamp)
				if lamp.is then -- (it was lit before: that's no flash)
					local line = lamp.lines[lamp.is] or { from = {}, to = {}, hue = lamp.is, lamp = lamp }
					lamp.lines[lamp.is] = line
					table.insert(line.from, os.clock() - 2 * SPAN)
				end
			elseif not yes and lamp.ears then
				for _, ear in lamp.ears do
					ear:Disconnect()
				end
				lamp.ears, lamp.is, lamp.lines = nil, nil, {}
			end
		end
	end
	-- Which lamps are looked at: of more than there may be, some of all over the place.
	local function choose()
		stale, proof = false, nil
		local picked, count = {}, 0
		for rank = 1, 3 do
			local list = {}
			for _, spot in order do
				table.insert(list, if spot.rank == rank and (rank ~= 2 or rescue) then spot else nil)
			end
			local n = math.min(#list, SPOTS - count)
			for i = 1, n do
				table.insert(picked, list[math.floor((i - 1 + i * 0.618 % 1) * #list / n) + 1])
			end
			count += n
		end
		for _, lamp in lamps do
			lamp.chosen = false
		end
		local each, all = math.max(3, math.floor(LAMPS / math.max(count, 1))), {}
		for _, spot in if fun then {} else picked do
			for i = 1, math.min(#spot.things, each) do
				spot.things[i].chosen = true
				table.insert(all, spot.things[i])
			end
		end
		for _, lamp in lamps do
			table.insert(all, if lamp.chosen then nil else lamp)
		end
		lamps = all
		listen()
		for i = #lamps, 1, -1 do
			if not lamps[i].chosen then
				table.remove(lamps, i)
			end
		end
	end
	-- Which lamps flash as those of an emergency vehicle do: one, or two; nil: none.
	local function flashing(now)
		local since, lines, seen = now - SPAN, {}, {}
		for _, lamp in lamps do
			for hue, line in if now - lamp.changed < QUIET then lamp.lines else {} do
				while line.to[1] and line.to[1] < since do
					table.remove(line.from, 1)
					table.remove(line.to, 1)
				end
				line.count, line.lit = 0, 0
				for i, from in line.from do
					line.count += if from >= since then 1 else 0
					line.lit += (line.to[i] or now) - math.max(from, since)
				end
				if hue ~= "Other" and line.count >= FAST then
					return { lamp }
				end
				-- (those that go on and off together are as one here)
				local key = string.format("%s %d %.1f", hue, line.count, line.from[1] or 0)
				if line.count >= 2 and not seen[key] then
					seen[key] = true
					table.insert(lines, line)
				end
			end
		end
		for i = 2, math.min(#lines, 24) do
			for j = 1, i - 1 do
				local a, b = lines[i], lines[j]
				local blue = a.hue == "Blue" or b.hue == "Blue"
				if (blue or a.hue == "Red" or b.hue == "Red") and math.min(a.count, b.count) >= (if blue then 2 else 3)
					and both(a, b, since, now) < 0.15 * math.min(a.lit, b.lit) then
					return { a.lamp, b.lamp }
				end
			end
		end
		return nil
	end

	-------------------- Sounds and values --------------------

	-- Whether a sound's pitch has gone up and down five times or more, about as long each time: that's a siren made of one tone. (An engine's goes by how it's driven.)
	local function swings(one, pitch, now)
		local last = one.pitch or pitch
		local way = if pitch > last + 0.002 then 1 elseif pitch < last - 0.002 then -1 else one.way
		if way ~= one.way then
			if math.abs(last - (one.from or last)) < 0.08 * last then
				table.clear(one.turns)
			end
			table.insert(one.turns, now)
			one.way, one.from = way, last
		end
		one.pitch = pitch
		if #one.turns > 5 then
			table.remove(one.turns, 1)
		end
		local least, most = math.huge, 0
		for i = 2, #one.turns do
			local gap = one.turns[i] - one.turns[i - 1]
			least, most = math.min(least, gap), math.max(most, gap)
		end
		return #one.turns == 5 and most < 1.7 * least + 0.2 and now - one.turns[5] < 1.5 * most + 0.2
	end
	local function isHeard(one, now)
		local d = one.thing
		local pitch = d.PlaybackSpeed
		if not d.IsPlaying or d.Volume < 0.01 or pitch < 0.01 then
			one.since = nil
			return false
		end
		local at = d.TimePosition
		one.since = if not one.since then now elseif at < (one.at or 0) - 0.1 then math.max(one.since, now - HEARD) else one.since -- (played once more)
		one.at = at
		local looped, long = if one.audio then d.Looping else d.Looped, now - one.since
		if one.sure then
			return long >= HEARD - 0.01 and (looped or long < ONCE)
		end
		return looped and long >= HEARD - 0.01 and (one.inBar or (rescue and swings(one, pitch, now)))
	end
	local function isOn(one)
		local value = if one.name then one.thing:GetAttribute(one.name) else one.thing.Value
		local kind = type(value)
		local on = value == true or (kind == "number" and value > 0)
			or (kind == "string" and #value < 24 and string.find(value, "%a") ~= nil and not NOTHING[string.lower(value)] and not string.find(value, "://", 1, true))
		one.off = one.off or not on
		return on and (one.sure or one.off)
	end

	-------------------- At work --------------------

	local above = model -- (its own name, or that of what it's in: a folder of police cars)
	while above and above ~= workspace and above ~= game do
		local its = says(above.Name)
		rescue, fun = rescue or its.rescue == true or its.fire == true, fun or its.fun == true
		above = above.Parent
	end
	fun = fun and not rescue
	addAttributes(model)
	table.insert(ears, model.AttributeChanged:Connect(function(name)
		addValue(model, name)
	end))
	table.insert(ears, model.DescendantAdded:Connect(function(d)
		table.insert(fresh, d) -- (looked at later: by then it has its name)
	end))
	table.insert(ears, model.DescendantRemoving:Connect(function(d)
		for _, list in { sounds, values } do
			for i = #list, 1, -1 do
				if list[i].thing == d then
					table.remove(list, i)
				end
			end
		end
		local spot = spots[d]
		for i = #(if spot then spot.things else {}), 1, -1 do
			if spot.things[i].thing == d then
				table.remove(spot.things, i)
			end
		end
		if spot then
			spots[d], stale = nil, true
			if not spot.things[1] then
				spots[spot.part] = nil
				table.remove(order, table.find(order, spot))
			end
		end
	end))
	local ready = false
	local going = task.spawn(function()
		pause(SLICE / 3) -- (telling what's in there takes a while by itself)
		for _, d in model:GetDescendants() do
			local known = KINDS[d.ClassName] ~= nil
			pause(if known then 1 else 0.1)
			if known then
				take(d)
			end
		end
		ready = true
	end)

	local function sign(state, by, what, at)
		local last = signs[state]
		if at >= last.at then
			last.at, last.by, last.what = at, by, what
		end
	end

	local its = {}
	function its.state()
		local now = os.clock()
		if ready and fresh[1] then
			local list = fresh
			fresh = {}
			for i, d in list do
				if i > SLICE then
					table.insert(fresh, d)
				elseif d:IsDescendantOf(model) then
					take(d)
				end
			end
		end
		-- (what a script on this device says of it: see the attribute Siren)
		local given = model:GetAttribute("Siren")
		if given == false then
			return nil
		elseif given == "Lights" then
			return given, "Value", "Siren"
		end

		for _, one in sounds do
			if isHeard(one, now) then
				sign("Siren", "Sound", one.thing.Name, now)
			end
		end
		for _, one in values do
			if (one.loud or not fun) and isOn(one) then
				sign(if one.loud then "Siren" else "Lights", "Value", one.name or one.thing.Name, now)
			end
		end
		if stale and ready and now >= nextChoice then
			nextChoice = now + ANEW
			choose()
		end
		if proof and now - math.max(proof[1].changed, proof[#proof].changed) > QUIET then
			proof = nil
			listen()
		elseif touched and not proof then
			proof = flashing(now)
			if proof then
				listen(proof)
			end
		end
		touched = false
		if proof then
			sign("Lights", "Lamps", proof[1].part.Name, math.max(proof[1].changed, proof[#proof].changed))
		end
		for _, state in { "Siren", "Lights" } do
			local last = signs[state]
			if now - last.at < HOLD then
				return state, last.by, last.what
			end
		end
		return nil
	end
	function its.stop()
		pcall(task.cancel, going)
		for _, ear in ears do
			ear:Disconnect()
		end
		for _, lamp in lamps do
			lamp.chosen = false
		end
		listen()
		sounds, values, lamps, order, spots, fresh = {}, {}, {}, {}, {}, {}
	end
	return its
end

return Look
]==],
		},
		{
			NAME = "SirenWatch",
			client = true,
			SOURCE = [==[
-- Runs on players' own devices, put there by Road Builder's traffic script (its attribute FindSirens) while the game runs: some vehicles show their siren and lights only
-- there. The server says which vehicle to look at (the one this player sits in); this says what that shows, once it has changed. Nothing else is told, or done here.
local LOOK = 0.2 -- (seconds)
local event, Look = script.Parent:WaitForChild("Seen"), require(script.Parent:WaitForChild("Look"))

local its, number, told = nil, 0, nil
event.OnClientEvent:Connect(function(model, which)
	if which == number and (its or not model) then
		return -- (asked once more, in case the vehicle wasn't here yet)
	elseif its then
		its.stop()
	end
	its, number, told = if model then Look.new(model) else nil, which, nil
	if its then
		event:FireServer(number) -- (it's here: it needn't be asked again)
	end
end)
while script.Parent do
	if its then
		local state, by = its.state()
		if state ~= told then
			told = state
			event:FireServer(number, state, by)
		end
	end
	task.wait(LOOK)
end
if its then
	its.stop()
end
]==],
		},
	},
}
