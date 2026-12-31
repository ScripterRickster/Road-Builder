--[[
	LightScript: The script that works an intersection's traffic lights in a game (Working Lights, see TrafficLights): SOURCE is what it says,
	install(model, set) puts one in their Model, with its settings on that as attributes. Studio asks before it lets a plugin write scripts
	(Script Injection); without that, they stand as they were built, and install says so.

	SR Studios' own models (see LightModels) light up as in that traffic light system: in the colors they have, the SpotLights in them always off.
	The script knows them by the attribute Look = "SR Studios" on the Model of each: Light (cars', arrows, bikes'), PSignal, WLight. Lights in the style
	of a country (see SignalStyles) have its name there, and on each lamp the colors it has there: Lit and Dark. Lights of plain parts and models of
	a user's own have neither: their lamps get the script's colors, and lights in them go on and off with them.
]]

local HttpService = game:GetService("HttpService")

local LightScript: any = {}

LightScript.NAME = "TrafficLightControl"

LightScript.SOURCE = [==[
--[[
	Works these traffic lights, put here by Road Builder (Working Lights). They take turns, called phases: in each, some of them are green
	together and all others are red. When a phase is over, those that aren't green in the next one go yellow, then red; for a moment all of
	them are red, and then the next ones go green.

	TO CHANGE HOW THEY WORK, set attributes of the model this script is in (at the bottom of the Properties window), in Studio (they stay as
	you've set them when a road there is built again) or from another script while the game runs. All times are in seconds:
		Working      false: every light flashes red, and AI cars go by the lines on the road, as if there were no lights; true: they work again
		Cycle        "On A Timer": one phase after the other. "When Someone Waits": they stay as they are until a car or a player waits at a
		             red light, or someone wants to walk across: then it's their turn. Phases nobody waits for are left out
		GreenTime    how long a green light lasts. When Someone Waits: at least half of that, and no longer than that while others wait
		ArrowTime    the same for a phase of green arrows
		BikeTime     the same for a phase in which only bikes go
		BikeHeadStart  how long before the cars they go with bikes get green, where they have a head start (GreenTime counts from the cars' green)
		GreenFlashTime  how long a green light flashes before it turns yellow: the last part of its green (0, or none: it doesn't)
		YellowTime   how long a light is yellow
		AllRedTime   how long all of them are red after that (after a green for bikes, a few seconds more while an AI car that has let them by is still turning)
		RedYellowTime  how long red and yellow show together after that, before green (0, or none: they don't)
		WalkTime     how long the pedestrian signals say walk. After that they flash for as long as it takes to get across (a second for
		             every 4 studs), and count that down; the lights beside them stay green until it's over
		WalkEnd      what they show then: "Flashing Hand" (or none) or "Flashing Red", the hand or the red person flashing, whichever they have;
		             "Flashing Green", the walking person flashing; "Yellow Person", the one in between (see below); "Nothing", red at once: those
		             who are on the road walk on
		WarnTime     how long before a green light is over the warning signs on the way to it begin to flash
		RestPhase    When Someone Waits: the phase they go back to when nobody waits (its number); 0: they stay where they are
		Hold         the number of a phase: they go to that one and stay there, as for a fire truck, until you take it away again (nil).
		             What has just gone green stays so for 3 seconds first. AI cars with a siren set it by themselves as they come near
		             (nobody has a head start then)
		Plan         the phases, as JSON: go (which lights are green, by the Group attribute of each Light), walk (whose road one may walk
		             across, by the Crosses attribute of each PSignal) and time (whose time it has: "Green", "Arrow", "Bike" or "Walk"). And
		             where there are any: early (those of go that get green BikeHeadStart seconds before the others) and flash (those of go whose
		             green arrow flashes: they may turn when nobody comes)

	TO KNOW WHAT THEY SHOW, read what the script sets there: Phase (the number of the phase they're at; 0: they flash) and Showing ("Green";
	"Yellow", once it's over; "Red", while all of them are; "RedYellow", while those that go next show both). Of one light, the lamp that's lit is
	the part whose Material is Neon (of a green one that flashes, every other half second).

	TO WALK ACROSS: a part named Button in a pedestrian signal can be pushed (it gets a prompt) or clicked. Its attribute Pushed is true from
	then until the signal says walk; set it from a script of your own for characters that aren't players. A signal without a button
	counts who stands beside it for a second. The yellow person is a part YWalk with a gui Signal, as Walk and DWalk are (without one: red at once).
	A signal with the attribute EndsDark = true is dark with "Nothing", till they're across. With "Flashing Green", "Yellow Person" and "Nothing"
	each signal has the attribute Go: true only while one may set out.

	BIKES have lights of their own that work like the others (with the attribute bikeSignal; their Group ends in B). When Someone Waits, a bike
	counts while its middle is in the bike lane; a car beside it doesn't. Where they stop there's an Attachment (Bike1, in DetectionParts): its attribute
	Go is true while they have green, and AI cars that turn let players go first who ride by then.

	WARNING SIGNS on the way here (WLight) flash while the light they're for isn't green, and for WarnTime before its green is over: When Someone Waits,
	it stays green for that long once its turn is over. Only a Hold (a siren) doesn't wait for them.

	COLORS: a lamp with the attributes Lit and Dark (colors) has those while it's on, and off; put them on the lamps of a model of your own, if its
	green is a bluish one, say. Those in SR Studios' own models (their attribute Look says so) keep the colors their parts have. All others get
	those of COLORS below. Lit lamps are Neon; pedestrian signals and warning lights show the pictures in them (Signal). SpotLights in models with
	a Look stay off. Which lamp is which its attribute Lamp says, or its name, never its color.

	AI CARS of Road Builder stop at them: where a lane ends, the traffic node has the attribute Stop: true unless its light is green (and once
	that flashes, as it's about to end: they stop if they still can). And
	BikesGo: true while bikes have a green that the lane hasn't (a head start, or a phase of their own), when nobody turns at a red light.
]]

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local lights = script.Parent
local COLORS = {
	Red = { off = Color3.fromRGB(74, 14, 17), on = Color3.fromRGB(255, 45, 40) },
	Yellow = { off = Color3.fromRGB(92, 70, 12), on = Color3.fromRGB(255, 196, 40) },
	Green = { off = Color3.fromRGB(10, 60, 38), on = Color3.fromRGB(60, 255, 150) },
}
local AMBER = { off = Color3.fromRGB(92, 58, 12), on = Color3.fromRGB(255, 176, 32) } -- (the warning signs')
-- (which color a lamp has by its name, in a light none of whose parts have the attribute Lamp)
local NAMES = { red = "Red", yellow = "Yellow", green = "Green", lgreen = "Green", rgreen = "Green" }
-- How often it looks at its settings, for who waits, and for traffic nodes; how long a flashing light is lit, and dark; how long what's gone green stays so
-- at least, whatever Hold says (seconds)
local LOOK, WATCH, NODES, FLASH, LEAST = 0.25, 0.5, 5, 0.5, 3
local QUICK = 0.3 -- (as FLASH, for a walking person)
-- How much longer all are red at the most for a car that's still turning; and the longest that warning signs flash before a green is over (seconds)
local TURNS, NOTICE = 11, 60
-- How near to the end of a lane its traffic node is, how far one walks in a second, and how near one stands to a signal (studs)
local NEAR, PACE, BESIDE = 6, 4, 8
local SOON = 1e-3 -- (what's due that soon is done now)
local TRAFFIC = "RoadBuilderTraffic"

local function seconds(name, default, least)
	local value = lights:GetAttribute(name)
	return if type(value) == "number" and value == value then math.clamp(value, least, 86400) else default
end

-------------------- What there is --------------------

-- What's on and off with something: the lights and guis in it; not the SpotLights of SR Studios' own (theirs: see isTheirs).
local function glowIn(inst, theirs)
	local list = {}
	for _, d in inst:GetDescendants() do
		if (d:IsA("Light") and not (theirs and d:IsA("SpotLight"))) or d:IsA("LayerCollector") then
			table.insert(list, d)
		end
	end
	return list
end

-- Whether a model is one of SR Studios' own, or of one of Road Builder's styles, made of the same pieces.
local function isTheirs(model)
	return model:GetAttribute("Look") ~= nil
end
-- The colors of lamp `d`, on and off: those it says itself; else `usual`, but nil in one of those (theirs): it keeps the color it has.
local function colorsOf(d, usual, theirs)
	local lit, dark = d:GetAttribute("Lit"), d:GetAttribute("Dark")
	if typeof(lit) == "Color3" and typeof(dark) == "Color3" then
		return { on = lit, off = dark }
	end
	return if theirs then nil else usual
end

-- The groups: lights that show the same, by the attribute Group on them and on the lanes they're for: { lamps = { { color, ... } } (see switch),
-- shows (which color is lit; "RedYellow": both), since (when that began), red (when it had turned red, before it showed both), stop (what the traffic
-- nodes of its lanes are told), lanes (how many it has), alone (true while bikes have a green that it hasn't: see tellBikes), places (where its bikes
-- stop, if it's one for bikes: the Attachments, told when they may go) }.
local groups = {}
local function groupOf(name)
	name = tostring(name)
	groups[name] = groups[name] or { lamps = {}, shows = "?", since = 0, stop = nil, lanes = 0, places = {} }
	return groups[name]
end

local function findLamps(light)
	local group, marked, theirs = groupOf(light:GetAttribute("Group")), {}, isTheirs(light)
	for _, byName in { false, true } do
		for _, d in if #marked > 0 then {} else light:GetDescendants() do
			local color = if byName then NAMES[string.lower(d.Name)] else d:GetAttribute("Lamp")
			if d:IsA("BasePart") and COLORS[color or ""] then
				table.insert(marked, d)
				table.insert(group.lamps, { part = d, color = color, colors = colorsOf(d, COLORS[color], theirs), on = nil, glow = glowIn(d, theirs) })
			end
		end
	end
end

-- The roads one can walk across, by the number of the way whose road it is: { signals (their models), walk, dont (what says walk, and don't
-- walk: guis and lights, or parts without any), yellow (the same for the yellow person), dark (whether they're dark as walking ends), timers = { { gui,
-- label, shares (it's on the walking person's own face) } }, buttons = { { part, prompt } }, takes (how long it takes to get across), pushed (whether
-- somebody wants to), stands (since when someone stands there), may (whether one may set out now), go (what its signals are told of that) }, and what
-- it shows: says, hand, warns.
local crossings = {}
local function findSignal(model, way)
	local crossing = crossings[way] or { signals = {}, walk = {}, dont = {}, yellow = {}, timers = {}, buttons = {}, takes = 8, pushed = false }
	crossings[way] = crossing
	crossing.dark = crossing.dark or model:GetAttribute("EndsDark") == true
	local faces = { Walk = crossing.walk, DWalk = crossing.dont, YWalk = crossing.yellow }
	table.insert(crossing.signals, model)
	for _, d in model:GetDescendants() do
		if faces[d.Name] then
			local list = faces[d.Name]
			local before = #list
			for _, glow in glowIn(d, isTheirs(model)) do
				if glow.Name ~= "PTimer" then
					table.insert(list, glow)
				end
			end
			if #list == before and d:IsA("BasePart") then
				table.insert(list, d)
			end
		elseif d.Name == "PTimer" and d:IsA("LayerCollector") then
			local label = d:FindFirstChild("TimeRemaining", true)
			table.insert(crossing.timers, {
				gui = d, label = if label and label:IsA("TextLabel") then label else nil, shares = d:FindFirstAncestor("Walk") ~= nil,
			})
		elseif d.Name == "Button" and d:IsA("BasePart") then
			table.insert(crossing.buttons, { part = d })
		end
	end
	for _, other in crossing.signals do
		local far = (other:GetPivot().Position - model:GetPivot().Position).Magnitude
		if far > PACE then
			crossing.takes = math.clamp(math.ceil(far / PACE), if #crossing.signals > 2 then crossing.takes else 3, 60)
		end
	end
end

-- The warning signs on the way here: { name, group (whose light they warn of), lamps (see switch), from (since when they flash) }.
local signs = {}
local function findSign(model)
	local name = tostring(model:GetAttribute("Warns"))
	local sign, theirs = { name = name, group = groupOf(name), lamps = {}, from = nil }, isTheirs(model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("Lamp") == "Amber" then
			local colors = colorsOf(d, AMBER, theirs)
			table.insert(sign.lamps, { part = if colors then d else nil, colors = colors, on = nil, glow = glowIn(d, theirs) })
		end
	end
	table.insert(signs, sign)
end

for _, d in lights:GetDescendants() do
	if d:IsA("Model") and d:GetAttribute("Group") ~= nil then
		findLamps(d)
	elseif d:IsA("Model") and tonumber(d:GetAttribute("Crosses")) then
		findSignal(d, tonumber(d:GetAttribute("Crosses")))
	elseif d:IsA("Model") and d:GetAttribute("Warns") ~= nil then
		findSign(d)
	end
end

-- Where traffic comes in: { box (the part it waits in), lanes = { { at (where it stops), group, also (another one it may go by: an arrow, where those
-- who turn share the lane) } }, bikes = { { at, group, half (half as wide as that bike lane), rel (where at is in the box: that may go, too) } } }, those with
-- bike lanes first.
local ways = {}
local boxes = lights:FindFirstChild("DetectionParts")
for _, box in if boxes then boxes:GetChildren() else {} do
	local way = { box = box, lanes = {}, bikes = {} }
	for _, d in if box:IsA("BasePart") then box:GetDescendants() else {} do
		if d:IsA("Attachment") and d:GetAttribute("Group") ~= nil then
			local group, also = groupOf(d:GetAttribute("Group")), d:GetAttribute("Also")
			if d:GetAttribute("Bike") then
				table.insert(way.bikes, {
					at = d, group = group, half = (tonumber(d:GetAttribute("Width")) or 5) / 2, rel = box.CFrame:ToObjectSpace(d.WorldCFrame),
				})
				table.insert(group.places, d)
			else
				group.lanes += 1
				table.insert(way.lanes, { at = d, group = group, also = if also ~= nil then groupOf(also) else nil })
			end
		end
	end
	if #way.bikes > 0 then
		table.insert(ways, 1, way)
	elseif #way.lanes > 0 then
		table.insert(ways, way)
	end
end
local biking = ways[1] ~= nil and #ways[1].bikes > 0 -- (whether there are bike lanes here)

-------------------- AI traffic --------------------

-- What all traffic lights in the game look for, one of them for all: { nodes (where cars stop, on every road: { inst, at (on the road), look }),
-- top (the folder they're in), cars (the one cars are in), looked, read (when it looked for those, and for the nodes in there), lost (whether
-- one of them misses some), by (which script tells each node when to stop: cars don't go by one that's gone), turning (by the node: when the traffic script last
-- said that a car from there, which has waited for bikes, is still turning) }.
local function traffic(now, lost)
	local all = shared.RoadBuilderLights or { nodes = {}, looked = -math.huge, read = -math.huge, by = {} }
	shared.RoadBuilderLights = all
	all.lost = all.lost or lost
	if now - all.looked < NODES - LOOK then
		return all
	end
	all.looked = now
	local top = nil
	for _, d in CollectionService:GetTagged(TRAFFIC) do
		if not top and d:GetAttribute(TRAFFIC) == 1 and d:IsDescendantOf(workspace) and not d:IsA("LuaSourceContainer") then
			top = d
		end
	end
	if not top or not all.cars or all.cars.Parent ~= workspace then
		all.cars = nil
		for _, d in workspace:GetChildren() do
			if d:GetAttribute("RoadBuilderCars") then
				all.cars = d
			elseif not top and d:GetAttribute(TRAFFIC) == 1 and not d:IsA("LuaSourceContainer") then
				top = d
			end
		end
	end
	if top ~= all.top or (all.lost and now - all.read > 6 * NODES) then
		all.top, all.read, all.lost, all.nodes = top, now, false, {}
		for inst in all.by do
			if not inst:IsDescendantOf(workspace) then
				all.by[inst] = nil
			end
		end
		local height = if top then top:GetAttribute("NodeHeight") or 0 else 0
		for _, d in if top then top:GetDescendants() else {} do
			if d:GetAttribute("Kind") == "Stop" and not d:GetAttribute("Crossing") and (d:IsA("BasePart") or d:IsA("Attachment")) then
				local frame = if d:IsA("BasePart") then d.CFrame else d.WorldCFrame
				table.insert(all.nodes, { inst = d, at = frame.Position - frame.UpVector * height, look = frame.LookVector })
			end
		end
	end
	return all
end

-- The traffic nodes at these lights: which group each goes by. (among, around: what they were found among, and where the lights were; bikes: whether
-- bikes ever have a green of their own here, which the nodes are told of: see tellBikes; they're told of none, too, when they're found: something may be left there)
local mine, among, around, nextNodes = {}, nil, nil, 0
local bikes = false
local function free(inst)
	inst:SetAttribute("Stop", nil)
	inst:SetAttribute("BikesGo", nil)
	local all = shared.RoadBuilderLights
	if all and all.by[inst] == script then
		all.by[inst] = nil
	end
end
local function letGo()
	for inst in mine do
		free(inst)
	end
	for _, group in groups do
		for _, at in group.places do
			at:SetAttribute("Go", nil)
		end
	end
	for _, crossing in crossings do
		for _, model in if crossing.go ~= nil then crossing.signals else {} do
			model:SetAttribute("Go", nil)
		end
		crossing.go = nil
	end
	mine, among, nextNodes = {}, nil, 0
end
local function findNodes(now)
	if now < nextNodes then
		return
	end
	nextNodes = now + NODES
	local frames, middle, count, lost = {}, Vector3.zero, 0, false
	for _, way in ways do
		for _, lane in way.lanes do
			frames[lane] = lane.at.WorldCFrame
			middle += frames[lane].Position
			count += 1
		end
	end
	middle /= math.max(count, 1)
	for inst in mine do
		if not inst:IsDescendantOf(workspace) then
			lost, count = true, count + 1
		end
		count -= 1
	end
	local all = traffic(now, count > 0)
	if lost then
		all.read = -math.huge
	elseif all.nodes == among and (middle - around).Magnitude < 0.1 then
		for inst, group in mine do
			all.by[inst] = script
			if inst:GetAttribute("Stop") ~= group.stop then -- (somebody else has told it something)
				inst:SetAttribute("Stop", group.stop)
			end
			inst:SetAttribute("BikesGo", group.alone)
		end
		return
	end
	local reach, found = 0, {}
	for _, frame in frames do
		reach = math.max(reach, (frame.Position - middle).Magnitude + NEAR)
	end
	for _, node in all.nodes do
		local best, least = nil, NEAR
		for lane, frame in if (node.at - middle).Magnitude < reach then frames else {} do
			local off = node.at - frame.Position
			local away = math.sqrt(off.X ^ 2 + off.Z ^ 2)
			if away < least and math.abs(off.Y) < NEAR and frame.LookVector:Dot(node.look) > 0.7 then
				best, least = lane.group, away
			end
		end
		found[node.inst] = best
	end
	for inst in mine do
		if not found[inst] then
			free(inst)
		end
	end
	for inst, group in found do
		inst:SetAttribute("Stop", group.stop)
		inst:SetAttribute("BikesGo", group.alone)
		all.by[inst] = script
	end
	mine, among, around = found, all.nodes, middle
end

-------------------- What they show --------------------

-- Turns a lamp on or off, if it isn't so already: { part (nil: only what's in it lights up), colors (its color while it's on, and off; nil: it keeps
-- its own), on, glow (what's on with it: the lights and guis in it) }.
local function switch(lamp, on)
	if lamp.on ~= on then
		lamp.on = on
		if lamp.part and lamp.colors then
			lamp.part.Color = if on then lamp.colors.on else lamp.colors.off
		end
		if lamp.part then
			lamp.part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
		for _, glow in lamp.glow do
			glow.Enabled = on
		end
	end
end
-- Lights the lamps of one color in a group ("None": none of them; "RedYellow": those of both).
local function paint(group, color)
	for _, lamp in group.lamps do
		switch(lamp, lamp.color == color or (color == "RedYellow" and lamp.color ~= "Green"))
	end
end
-- The groups whose green is about to end, and flashes (GreenFlashTime): since when.
local closing = {}
local tellStop
-- What a group shows from now on (see paint); stop: what the traffic nodes there are told (nil: nothing).
local function show(group, color, stop, now)
	group.since = now
	if group.shows ~= color then
		group.shows, closing[group] = color, nil
		paint(group, color)
		for _, at in group.places do
			at:SetAttribute("Go", if color == "Green" then true else nil)
		end
	end
	tellStop(group, stop)
end
function tellStop(group, stop)
	if group.stop ~= stop then
		group.stop = stop
		for inst, of in mine do
			if of == group then
				inst:SetAttribute("Stop", stop)
			end
		end
	end
end

local function turn(list, on)
	for _, d in list do
		if d:IsA("BasePart") then
			d.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		else
			d.Enabled = on
		end
	end
end

-- Shows on a crossing's signals the walking person (says), the hand or red person (hand), how many seconds are left (left; nil: none; where they're
-- on the walking person's face, only while that's dark), and the yellow person (yellow).
local function signal(crossing, says, hand, left, yellow)
	if crossing.says ~= says then
		crossing.says = says
		turn(crossing.walk, says)
	end
	if crossing.hand ~= hand then
		crossing.hand = hand
		turn(crossing.dont, hand)
	end
	if crossing.warns ~= yellow then
		crossing.warns = yellow
		turn(crossing.yellow, yellow)
	end
	for _, timer in crossing.timers do
		local on = left ~= nil and not (says and timer.shares)
		if on and timer.label and timer.left ~= left then
			timer.label.Text = string.format("%02d", left)
		end
		timer.left = if on then left elseif left == nil then nil else timer.left
		if timer.on ~= on then
			timer.on = on
			timer.gui.Enabled = on
		end
	end
end
-- Says whether one may set out there now; go: what its signals are told of it (nil: nothing).
local function allow(crossing, may, go)
	crossing.may = may
	if crossing.go ~= go then
		crossing.go = go
		for _, model in crossing.signals do
			model:SetAttribute("Go", go)
		end
	end
end

-- Whether someone wants to walk across there: until they may.
local function push(crossing, wanted)
	if crossing.pushed ~= wanted then
		crossing.pushed = wanted
		for _, button in crossing.buttons do
			button.part:SetAttribute("Pushed", if wanted then true else nil)
			button.prompt.Enabled = not wanted
		end
	end
end
for _, crossing in crossings do
	for _, button in crossing.buttons do
		local prompt = button.part:FindFirstChildOfClass("ProximityPrompt") or Instance.new("ProximityPrompt")
		local click = button.part:FindFirstChildOfClass("ClickDetector") or Instance.new("ClickDetector")
		prompt.ActionText, prompt.MaxActivationDistance, prompt.RequiresLineOfSight = "Press to cross", 8, false
		click.MaxActivationDistance = 12
		button.prompt, prompt.Parent, click.Parent = prompt, button.part, button.part
		for _, event in { prompt.Triggered, click.MouseClick } do
			event:Connect(function()
				push(crossing, not crossing.may)
			end)
		end
	end
end

-------------------- The phases --------------------

-- Each { go = { [group's name] = true }, walk = { crossing }, time, early, flash (see Plan above: { [group] = true }, or nil) }; nil if the Plan
-- can't be read. phase: the number of the one they're at (0: none), since when; target: the one they're changing to, if they are; showing: see
-- above. walk: who may walk across, or is still on the way ({ list = { crossing }, from (since when), cut (when they were told to hurry, if they
-- had to be) }).
local phases, plan, phase, since, target, showing = nil, false, 0, 0, nil, "Red"
-- (a head start: late: the groups that are to follow, until they do, which is at `since` then; began: when the phase did; went: when something
-- last went green)
local late, began, went = nil, 0, 0
-- (When Someone Waits, where warning signs have to flash first: when the phase they're at is over, and which one comes then: { at, to }, once that's settled)
local ends = nil
-- (who goes green as phase `target` begins, once that's settled: { own (that phase), go = { group }, late = { group } or nil (see above) })
local start = nil
local ended = {} -- (when each phase was over, the last time it had half its time at least)
local walk = { list = {}, from = 0, cut = nil }

local function readPlan(now)
	local text = lights:GetAttribute("Plan")
	-- (with a head start, what has just gone green stays so for a moment first)
	if text == plan or (phase > 0 and (late or went > began) and now < went + LEAST - SOON) then
		return
	end
	local ok, list = pcall(HttpService.JSONDecode, HttpService, text)
	local read, any = {}, false
	for i, one in if ok and type(list) == "table" then list else {} do
		if type(i) ~= "number" or type(one) ~= "table" or type(one.go) ~= "table" then
			any = false
			break
		end
		read[i] = { go = {}, walk = {}, time = one.time }
		for _, name in one.go do
			groupOf(name)
			read[i].go[tostring(name)], any = true, true
		end
		for _, way in if type(one.walk) == "table" then one.walk else {} do
			table.insert(read[i].walk, crossings[tonumber(way) or 0])
		end
		for _, key in { "early", "flash" } do
			for _, name in if type(one[key]) == "table" then one[key] else {} do
				if read[i].go[tostring(name)] then
					read[i][key] = read[i][key] or {}
					read[i][key][groupOf(name)] = true
				end
			end
		end
		bikes = bikes or read[i].early ~= nil or one.time == "Bike"
	end
	if not any and phases ~= false then
		warn("Traffic lights at " .. tostring(lights:GetPivot().Position) .. ": their attribute Plan can't be read, so they flash red. "
			.. "Build them again with Road Builder")
	end
	-- (another one: from the phase they're at, if it has that many)
	plan, phases = text, if any then read else false
	target = if any and phase > 0 then (if read[phase] then phase else 1) else nil
end

-- When those who walk now are over, and when their signals begin to flash.
local function walkOver()
	local flash, over = walk.cut or walk.from + seconds("WalkTime", 8, 1), walk.from
	for _, crossing in walk.list do
		over = math.max(over, flash + crossing.takes)
	end
	return over, flash
end

-- (the ways walking ends in which a signal is told in Go whether one may set out; else the hand or red person flashes, and that says it)
local TOLD = { ["Flashing Green"] = true, ["Yellow Person"] = true, Nothing = true }
-- The signals as they have to be now; returns when that changes.
local function signals(now)
	local _, flash = walkOver()
	local again, how = math.huge, lights:GetAttribute("WalkEnd")
	for _, crossing in crossings do
		local over = if table.find(walk.list, crossing) then flash + crossing.takes else -math.huge
		for _, button in crossing.buttons do
			if button.part:GetAttribute("Pushed") == true then
				push(crossing, true)
			end
		end
		local may = over > 0 and now < flash - SOON
		allow(crossing, may, if TOLD[how or ""] then may else nil)
		if may then
			signal(crossing, true, false, nil, false)
			push(crossing, false)
			again = math.min(again, flash)
		elseif now < over - SOON then
			local green, yellow = how == "Flashing Green", how == "Yellow Person"
			local pace = if green then QUICK else FLASH
			local half, left = math.floor((now - flash + SOON) / pace), math.ceil(over - now - SOON)
			local lit = half % 2 == (if green then 1 else 0)
			if yellow and #crossing.yellow > 0 then
				signal(crossing, false, false, left, true)
			elseif yellow or how == "Nothing" then
				signal(crossing, false, not crossing.dark, left, false)
			else
				signal(crossing, green and lit, lit and not green, left, false)
			end
			again = math.min(again, flash + (half + 1) * pace)
		else
			signal(crossing, false, true, nil, false)
		end
	end
	return again
end

-- Everything flashing red (without a Plan, or while they don't work).
local function flashing(now)
	local half = math.floor((now + SOON) / FLASH)
	for _, group in groups do
		show(group, if half % 2 == 0 then "Red" else "None", nil, now)
	end
	for _, crossing in crossings do
		allow(crossing, false, nil)
		signal(crossing, false, false, nil, false)
	end
	phase, target, late, ends, start, showing = 0, nil, nil, nil, nil, "Red"
	return (half + 1) * FLASH
end

-- The green arrows that go on and off in this phase (blinking: those that did at the last look), and the greens that do as they're about to end (see
-- closing). Returns when that changes.
local blinking = nil
local function blink(now)
	local own = phases[phase] -- (nil on the way from a Plan with more phases to one with fewer)
	local flash, again = if own then own.flash else nil, math.huge
	for group in if flash ~= blinking then blinking or {} else {} do
		if group.shows == "Green" and not (flash and flash[group]) then
			paint(group, "Green")
		end
	end
	blinking = flash
	for group in flash or {} do
		if group.shows == "Green" then
			local half = math.floor((now - group.since + SOON) / FLASH)
			paint(group, if half % 2 == 0 then "Green" else "None")
			again = math.min(again, group.since + (half + 1) * FLASH)
		end
	end
	for group, from in closing do
		if not (flash and flash[group]) then
			local half = math.floor((now - from + SOON) / FLASH)
			paint(group, if half % 2 == 0 then "None" else "Green")
			again = math.min(again, from + (half + 1) * FLASH)
		end
	end
	return again
end

-- Tells the traffic nodes of the lanes that are red while bikes have a green of their own (a head start, or a phase of theirs).
local function tellBikes()
	local own, go = if phases then phases[phase] else nil, false
	for name in if own and (late or own.time == "Bike") then own.go else {} do
		go = go or groups[name].shows == "Green"
	end
	for _, group in groups do
		local alone = if go and group.shows ~= "Green" then true else nil
		if group.alone ~= alone then
			group.alone = alone
			for inst, of in mine do
				if of == group then
					inst:SetAttribute("BikesGo", alone)
				end
			end
		end
	end
end

-- How long the phase they're at lasts.
local function whole()
	local own = phases[phase]
	if own.time == "Walk" then
		return if #walk.list > 0 then 0 else seconds("WalkTime", 8, 1) + 8
	end
	return if own.time == "Arrow" then seconds("ArrowTime", 6, 1) elseif own.time == "Bike" then seconds("BikeTime", 8, 1)
		else seconds("GreenTime", 15, 1)
end

-- Whether an AI car that has let bikes by is still turning, in from one of the lanes here.
local function isTurning(now)
	local all = shared.RoadBuilderLights
	for inst in if biking and all and all.turning then mine else {} do
		if now - (all.turning[inst] or -math.huge) < 0.5 then
			return true
		end
	end
	return false
end

-- From red and yellow back to red: that's what it was all along.
local function redAgain(group, now)
	show(group, "Red", true, now)
	group.since = group.red
end
-- Has the groups of `list` show red and yellow first, where they're to (RedYellowTime). Returns when they may go green.
local function prepare(list, now)
	local both, at = seconds("RedYellowTime", 0, 0), now
	for _, group in if both > 0 then list else {} do
		if group.shows ~= "RedYellow" then
			group.red = group.since
			show(group, "RedYellow", true, now)
		end
		at = math.max(at, group.since + both)
	end
	return at
end

-- One look at how far they've come on the way to phase `target`: what's green and won't be then flashes, if it's to (GreenFlashTime), and goes yellow, what's
-- been yellow long enough red. Returns when to look again; nil once all of those have been red long enough, and nobody walks any more: it can begin.
-- (hold: the one that's to be held.)
local function change(now, hold)
	late, ends = nil, nil
	local go, yellow, red = phases[target].go, seconds("YellowTime", 3, 0), seconds("AllRedTime", 1.5, 0)
	local over, flash = walkOver()
	if now < flash and #walk.list > 0 then
		walk.cut = now
		over = walkOver()
	end
	local ready, again = if #walk.list > 0 then over + red else 0, math.huge
	local blinks, yellows, both = seconds("GreenFlashTime", 0, 0), false, false
	for name, group in groups do
		if group.shows == "Green" and not go[name] then
			closing[group] = closing[group] or (if blinks > 0 then now else nil)
			if closing[group] and now < closing[group] + blinks - SOON then
				tellStop(group, true)
				again = math.min(again, closing[group] + blinks)
			else
				show(group, "Yellow", true, now)
			end
		elseif closing[group] then -- (it's to stay green after all)
			closing[group] = nil
			paint(group, "Green")
			tellStop(group, false)
		elseif group.shows == "RedYellow" and not go[name] then
			redAgain(group, now)
		end
		if group.shows == "Yellow" and now >= group.since + yellow - SOON then
			show(group, "Red", true, now)
		end
		if group.shows == "Yellow" then
			again, yellows = math.min(again, group.since + yellow), true
		elseif group.shows == "RedYellow" then
			both = true
		elseif group.shows ~= "Green" then
			ready = math.max(ready, group.since + red)
		end
	end
	-- (red and yellow come right before green: not while others are to stop first)
	for _, group in if both and (again < math.huge or now < ready - SOON) then groups else {} do
		if group.shows == "RedYellow" then
			redAgain(group, now)
		end
	end
	if again < math.huge then
		showing = if yellows then "Yellow" else "Green"
		return again
	elseif now < ready - SOON then
		showing = "Red"
		return ready
	elseif not hold and not both and now < ready + TURNS and isTurning(now) then
		showing = "Red"
		return now + 0.1
	end
	return nil
end

-------------------- Who waits --------------------

-- Which groups somebody is at the light of, as it was at the last look (where there's nothing to see that by: always; but where only the bikes' place to wait is
-- gone: never).
local there, watched = {}, -math.huge

-- Who's in the bike lanes of `way`, among the parts `found` in its box: what moves, and has the middle of all that's joined to it in one of them.
-- rides gets the parts that lie in there as a whole: they're in no lane for cars then (a bike lane may run between two).
local function watchBikes(way, found, cars, rides)
	for _, part in found do
		local moves = not (part.AssemblyRootPart or part).Anchored and not (cars and part:IsDescendantOf(cars))
		for _, lane in if moves then way.bikes else {} do
			if math.abs(lane.frame:PointToObjectSpace(part.AssemblyCenterOfMass).X) <= lane.half then
				there[lane.group] = true
				local at, size = lane.frame:ToObjectSpace(part.CFrame), part.Size
				local reach = math.abs(at.RightVector.X) * size.X + math.abs(at.UpVector.X) * size.Y + math.abs(at.LookVector.X) * size.Z
				rides[part] = rides[part] or math.abs(at.X) + reach / 2 <= lane.half
			end
		end
	end
end

local function watch(now)
	if now - watched < WATCH - SOON then
		return
	end
	watched = now
	table.clear(there)
	local cars, rides, some = traffic(now, false).cars, {}, false
	for _, way in ways do
		some = some or way.box:IsDescendantOf(lights)
	end
	for _, group in groups do
		group.seen = some and group.places[1] ~= nil
	end
	for _, way in ways do
		local box = way.box
		local found = if box:IsDescendantOf(lights) then workspace:GetPartBoundsInBox(box.CFrame * CFrame.new(0, 1, 0),
			Vector3.new(box.Size.X, math.max(box.Size.Y - 2, 1), box.Size.Z)) else nil
		for _, lane in if found then way.lanes else {} do
			lane.group.seen = true
			if lane.also then
				lane.also.seen = true
			end
			lane.frame = lane.at.WorldCFrame
		end
		for _, lane in if found then way.bikes else {} do
			lane.frame = if lane.at:IsDescendantOf(box) then lane.at.WorldCFrame else box.CFrame * lane.rel
		end
		if found and #way.bikes > 0 then
			watchBikes(way, found, cars, rides)
		end
		-- (what's anchored, or joined to something that is, stands there for good; a car's in the lane whose middle it's nearest to)
		for _, part in if #way.lanes > 0 then found or {} else {} do
			if not rides[part] and (not (part.AssemblyRootPart or part).Anchored or (cars and part:IsDescendantOf(cars))) then
				local best, least = nil, math.huge
				for _, lane in way.lanes do
					local off = math.abs(lane.frame:PointToObjectSpace(part.Position).X)
					if off < least then
						best, least = lane, off
					end
				end
				there[best.group] = true
				if best.also then
					there[best.also] = true
				end
			end
		end
	end
	for _, group in groups do
		if not group.seen then
			there[group] = true
		end
	end
	-- (those on foot beside a signal that has no button)
	local people = {}
	for _, player in if next(crossings) then Players:GetPlayers() else {} do
		local character = player.Character
		local root = character and (character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root and not (humanoid and humanoid.SeatPart) then
			table.insert(people, root.Position)
		end
	end
	for _, at in if next(crossings) then shared.RoadBuilderWaiting or {} else {} do
		table.insert(people, at) -- (and the traffic script's own people, who wait to cross)
	end
	for _, crossing in crossings do
		local near = false
		for _, model in if #crossing.buttons == 0 and #people > 0 then crossing.signals else {} do
			local at = model:GetPivot().Position
			for _, p in people do
				near = near or ((p.X - at.X) ^ 2 + (p.Z - at.Z) ^ 2 < BESIDE ^ 2 and math.abs(p.Y - at.Y) < 20)
			end
		end
		crossing.stands = if near then crossing.stands or now else nil
		if near and now - crossing.stands >= 1 - SOON then
			push(crossing, not crossing.says)
		end
	end
end

-- Whether somebody waits for phase i, at a red light or to walk across.
local function wanted(i)
	for name in phases[i].go do
		if there[groups[name]] and groups[name].shows ~= "Green" then
			return true
		end
	end
	for _, crossing in phases[i].walk do
		if crossing.pushed then
			return true
		end
	end
	return false
end

-- The phase whose turn it is: the one that was over longest ago (waits: of those somebody waits for; nil: there's none). That's the next one after this,
-- unless a Hold came in between: going on from there, they could leave some out again and again.
local function longest(waits)
	local best = nil
	for k = 1, #phases - 1 do
		local i = (phase + k - 1) % #phases + 1
		if (not best or (ended[i] or 0) < (ended[best] or 0)) and (not waits or wanted(i)) then
			best = i
		end
	end
	return best
end

-- Whether somebody comes through in the phase they're at.
local function used()
	for name in phases[phase].go do
		if there[groups[name]] then
			return true
		end
	end
	return false
end

-- How long what's green flashes before it turns yellow, if phase i comes next (nil: whichever); 0: none of it stops then.
local function flashFor(i)
	local blinks = seconds("GreenFlashTime", 0, 0)
	for name, group in if blinks > 0 then groups else {} do
		if group.shows == "Green" and not (i and phases[i].go[name]) then
			return blinks
		end
	end
	return 0
end
-- When they have to begin to change for the green to be over at `over`, if phase i comes next: sooner by as long as it flashes; but not while people may
-- still set out, nor before it has been green for LEAST. And how long it flashes.
local function leave(over, i)
	local blinks = flashFor(i)
	if blinks == 0 then
		return over, 0
	end
	local _, hurry = walkOver()
	return math.max(over - blinks, went + LEAST, if #walk.list > 0 then hurry else 0), blinks
end

-- How long warning signs flash before they begin to change, if phase i comes next (nil: whichever); 0: none is on the way to a light that turns red then (or
-- it's soon enough as it flashes). And when those will have flashed for so long (some may since their light was red the last time).
local function notice(now, i)
	local warn, most, ready = math.max(math.min(seconds("WarnTime", 3, 0), NOTICE) - flashFor(i), 0), 0, now
	for _, sign in signs do
		if sign.group.shows == "Green" and not (i and phases[i].go[sign.name]) then
			most, ready = warn, math.max(ready, (sign.from or now) + warn)
		end
	end
	return most, ready
end

-- When Someone Waits: the phase that comes next, once it's time for it (nil: not yet); and when to look again. Where warning signs have to flash first, that's
-- settled so much sooner, and stays so (ends), whoever comes or goes till then.
local function settle(now)
	if ends then
		return if now >= ends.at - SOON then ends.to else nil, ends.at
	end
	local own, over, full, lead = phases[phase], walkOver(), whole(), notice(now)
	local half = math.max(since + full / 2, over)
	local first = leave(half)
	if now < first - lead - SOON then
		return nil, first - lead
	end
	watch(now)
	-- (somebody waits for that one; but while more are coming through here, the whole of its time)
	local i = longest(true)
	local due = if i and used() then math.max(since + full, half) else half
	for _, crossing in if i then {} else own.walk do
		if crossing.pushed then
			if now < half - SOON then
				return nil, half
			end
			walk.from, walk.cut = now, nil
			return nil, now
		end
	end
	if not i then
		local rest = lights:GetAttribute("RestPhase")
		i = if phases[rest] and rest ~= phase and not used() then rest else nil
	end
	if not i then
		return nil, math.huge
	end
	due = leave(due, i)
	local warn, ready = notice(now, i)
	if now < due - warn - SOON then
		return nil, due - warn
	elseif warn > 0 then
		ends = { at = math.max(ready, due), to = i }
	end
	return if warn == 0 or now >= ends.at - SOON then i else nil, if ends then ends.at else due
end

-- The phase that comes next, once it's time for it (nil: not yet); and when to look again.
local function nextPhase(now)
	if #phases == 1 then
		walk.from = now -- (nothing ever stops them)
		return nil, math.huge
	elseif lights:GetAttribute("Cycle") ~= "When Someone Waits" then
		local due = math.max(since + whole(), (walkOver()))
		if seconds("GreenFlashTime", 0, 0) > 0 then
			due = leave(due, longest())
		end
		ends = nil
		return if now >= due - SOON then longest() else nil, due
	end
	return settle(now)
end

-- Who goes green as phase `target` begins (see start): what's to be green in it and isn't yet, but where some of them go first (see early), only those: the
-- others follow later. Not if all of those have green already, or When Someone Waits, if nobody waits there; nor in a phase that's to be held (hold).
local function starters(now, hold)
	local own, first = phases[target], false
	local list = { own = own, go = {}, late = nil }
	if own.early and seconds("BikeHeadStart", 4, 0) > 0 and hold ~= target then
		local waits = lights:GetAttribute("Cycle") == "When Someone Waits"
		if waits then
			watch(now)
		end
		for group in own.early do
			first = first or (group.shows ~= "Green" and (not waits or there[group] == true))
		end
	end
	for name in own.go do
		local group = groups[name]
		if group.shows ~= "Green" and first and not own.early[group] then
			list.late = list.late or {}
			table.insert(list.late, group)
		elseif group.shows ~= "Green" then
			table.insert(list.go, group)
		end
	end
	return list
end

-- Phase `target` begins, once those who go green then have shown red and yellow, if they're to. Returns when to look again.
local function begin(now, hold)
	if not start or start.own ~= phases[target] or (start.late and hold == target) then
		start = starters(now, hold)
		for _, group in start.late or {} do
			if group.shows == "RedYellow" then
				redAgain(group, now)
			end
		end
	end
	local at = prepare(start.go, now)
	if now < at - SOON then
		showing = "RedYellow"
		return at
	end
	for _, group in start.go do
		show(group, "Green", false, now)
	end
	late = start.late
	phase, since, began, went, target, showing = target, if late then now + seconds("BikeHeadStart", 4, 0) else now, now, now, nil, "Green"
	walk.list, walk.from, walk.cut, start = start.own.walk, now, nil, nil
	return now
end

-------------------- The warning signs --------------------

-- From when on they flash as the phase they're at will be over, and which one comes then (nil: that isn't known yet). hold: the one that's to be held, if
-- there's one.
local function ending(now, hold)
	if phase == 0 or target or #phases == 1 or hold == phase then
		return math.huge, nil
	elseif hold then
		return went + LEAST + flashFor(hold) - seconds("WarnTime", 3, 0), hold
	elseif lights:GetAttribute("Cycle") ~= "When Someone Waits" then
		local i = longest()
		local at, blinks = leave(math.max(since + whole(), (walkOver())), i)
		return at + blinks - seconds("WarnTime", 3, 0), i
	elseif went == now and not late then
		settle(now) -- (it has only just begun)
	end
	return if ends then now else math.huge, if ends then ends.to else nil
end

-- They flash while the light they're for isn't green, and for WarnTime before its green is over (see ending). Returns when that changes.
local function warnAhead(now, hold)
	local from, after = ending(now, hold)
	local again, blinks = math.huge, if next(closing) then seconds("GreenFlashTime", 0, 0) - seconds("WarnTime", 3, 0) else 0
	local stay = if after and now >= from - SOON then phases[after].go else nil -- (what's green in the next phase, too)
	if now < from - SOON then
		again = from
	end
	for _, sign in signs do
		local half, closes = 1, closing[sign.group]
		closes = if closes then closes + blinks else math.huge -- (its green flashes already: from then on)
		if closes > now + SOON then
			again = math.min(again, closes)
		end
		if sign.group.shows ~= "Green" or (stay and not stay[sign.name]) or now >= closes - SOON then
			sign.from = sign.from or now
			half = math.floor((now - sign.from + SOON) / FLASH)
			again = math.min(again, sign.from + (half + 1) * FLASH)
		else
			sign.from = nil
		end
		for _, lamp in sign.lamps do
			switch(lamp, half % 2 == 0)
		end
	end
	return again
end

-------------------- At work --------------------

local said = {}
local function tell(name, value)
	if said[name] ~= value then
		said[name] = value
		lights:SetAttribute(name, value)
	end
end

-- One look at everything; returns when to look again.
local function work(now)
	if not lights:IsDescendantOf(workspace) then
		letGo()
		phase, target, late, ends, start = 0, nil, nil, nil, nil
		return now + LOOK
	end
	readPlan(now)
	local again, hold = math.huge, nil
	if lights:GetAttribute("Working") == false or not phases then
		again = flashing(now)
	else
		hold = lights:GetAttribute("Hold")
		hold = if phases[hold] then hold else nil
		ends = if hold then nil else ends
		if phase == 0 and not target then
			-- (they begin: all red, then the first)
			local rest = if lights:GetAttribute("Cycle") == "When Someone Waits" then lights:GetAttribute("RestPhase") else nil
			for _, group in groups do
				show(group, "Red", true, now)
			end
			target, walk.list = hold or (if phases[rest] then rest else 1), {}
			table.clear(ended)
		end
		findNodes(now)
		since = if late then began + (if hold == phase then 0 else seconds("BikeHeadStart", 4, 0)) else since
		if hold and hold ~= (target or phase) then
			-- (what's just gone green stays so for a moment first)
			if target or now >= went + LEAST - SOON then
				-- (one that's cut short keeps its place in the line)
				ended[phase] = if target or now < since + whole() / 2 then ended[phase] else now
				target = hold
			else
				again = went + LEAST
			end
		elseif late and not target then
			again = since - seconds("RedYellowTime", 0, 0)
			if now >= again - SOON then
				again = math.max(prepare(late, now), since)
				if now >= again - SOON then
					for _, group in late do
						show(group, "Green", false, now)
					end
					late, since, went, again = nil, now, now, now
				end
			end
		elseif not target and not hold then
			target, again = nextPhase(now)
			ended[phase] = if target then now else ended[phase]
		end
		if target then
			again = change(now, hold) or begin(now, hold)
		end
		again = math.min(again, signals(now), blink(now))
	end
	if #signs > 0 then
		again = math.min(again, warnAhead(now, hold))
	end
	if bikes then
		tellBikes()
	end
	tell("Phase", phase)
	tell("Showing", showing)
	return again
end

local gone, warned = false, false
script.Destroying:Connect(function()
	gone = true
	letGo()
end)
local spread = math.random() * LOOK -- (so that not all the lights in a game look at once)
while not gone do
	local ok, again = pcall(work, os.clock())
	if not ok and not warned then
		warned = true
		warn("Traffic lights: something went wrong: " .. tostring(again))
	end
	task.wait(if ok then math.clamp(again - os.clock(), 0, LOOK - spread) else 1)
	spread = 0
end
]==]

-- The phase they rest in where the main road stays green: the first one that's green for a main way's cars (those have odd numbers), rather one with
-- all of Green Time than one of arrows. 0: there's none.
local function restPhase(model: any): number
	local ok, phases = pcall(HttpService.JSONDecode, HttpService, model:GetAttribute("Plan"))
	local arrow = 0
	for i, one in if ok and type(phases) == "table" then phases else {} do
		for _, name in if type(one) == "table" and type(one.go) == "table" then one.go else {} do
			local way = tonumber(string.match(tostring(name), "^%d+"))
			if way and way % 2 == 1 and one.time ~= "Bike" and not string.find(tostring(name), "B$") then
				if one.time ~= "Arrow" then
					return i
				end
				arrow = if arrow == 0 then i else arrow
			end
		end
	end
	return arrow
end

-- What was set by hand on `old`, a set of traffic lights with settings `set`, and is no setting, goes on to `model`, which takes its place: that they
-- don't work, the phase they hold, and the one they rest in.
function LightScript.carry(old: any, model: any, set: any)
	if old:GetAttribute("Working") == false then
		model:SetAttribute("Working", false)
	end
	local ok, phases = pcall(HttpService.JSONDecode, HttpService, model:GetAttribute("Plan"))
	local count = if ok and type(phases) == "table" then #phases else 0
	local hold, rest = old:GetAttribute("Hold"), old:GetAttribute("RestPhase")
	if type(hold) == "number" and hold <= count then
		model:SetAttribute("Hold", hold)
	end
	if type(rest) == "number" and rest <= count and rest ~= (if set.LightsMainRoad then restPhase(old) else 0) then
		model:SetAttribute("RestPhase", rest)
	end
end

-- Puts the script into `model`, a set of traffic lights (see TrafficLights) whose Plan is on it, and settings `set` as its attributes, in place of
-- the one that was in there. Returns why it couldn't be, if it couldn't.
function LightScript.install(model: any, set: any): string?
	for name, value in {
		Working = true, Cycle = set.LightsCycle, GreenTime = set.LightsGreen, ArrowTime = set.LightsArrow, YellowTime = set.LightsYellow,
		AllRedTime = set.LightsAllRed, WalkTime = set.LightsWalkTime, RestPhase = if set.LightsMainRoad then restPhase(model) else 0,
	} :: { [string]: any } do
		model:SetAttribute(name, value)
	end
	-- (only where there are bike signals, or warning signs)
	model:SetAttribute("BikeTime", if set.LightsBike then set.LightsBikeGreen else nil)
	model:SetAttribute("BikeHeadStart", if set.LightsBike then set.LightsBikeLead else nil)
	model:SetAttribute("WarnTime", if set.LightsWarn then set.LightsWarnEarly else nil)
	-- (only where they're asked for)
	local both, blinks, walk = tonumber(set.LightsRedYellow) or 0, tonumber(set.LightsGreenFlash) or 0, set.LightsWalkEnd
	model:SetAttribute("RedYellowTime", if both > 0 then both else nil)
	model:SetAttribute("GreenFlashTime", if blinks > 0 then blinks else nil)
	model:SetAttribute("WalkEnd", if walk ~= "Flashing Hand" then walk else nil)
	for _, d in model:GetChildren() do
		if d.Name == LightScript.NAME and d:IsA("Script") then
			d:Destroy()
		end
	end
	local control = Instance.new("Script")
	control.Name = LightScript.NAME
	local ok = pcall(function()
		(control :: any).Source = LightScript.SOURCE
	end)
	if not ok then
		control:Destroy()
		return "Studio didn't let Road Builder write the script that works the traffic lights: allow Script Injection for it "
			.. "(Plugins tab > Manage Plugins), then build again"
	end
	control.Parent = model
	return nil
end

return LightScript
