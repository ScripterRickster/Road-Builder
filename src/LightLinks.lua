--[[
	LightLinks: Traffic lights that aren't Road Builder's, tied to the lanes they hold, so that AI cars stop at them (AI Cars tab; what cars do with
	that in a game: see DriverSignals). find tells the lights among what's selected by their lamps: things named by their color, or else two or
	three alike in a row that have those colors (among all there is in a place, Connect Every, only what's named so that it can't be much else: see
	lightsIn). A model may have several in it, called its heads, as a signal that hangs in the middle of a crossing
	and shows something to each side: each is a light of its own. One that's selected may be a single lamp, too, that changes its color. Lights for bikes
	(an attribute bikeSignal, as SR Studios has it, or a name that says so) are told from those for cars, and left out. Which lanes a
	light holds goes by where it stands and which way it faces, on the traffic nodes there are (see Traffic), until they're picked by hand (click).
	show draws lines from each to its lanes.

	What's kept with a light is a Configuration in it named TrafficLink (tagged RoadBuilderTrafficLink): attributes Lanes (JSON: where each lane ends and
	which way it goes there, { x, y, z, lookX, lookZ }, as seen from the light, so that it moves with it), Hand (true: picked by hand), Front (which way
	the light faces, seen from it too), Arrow ("Left", "Right": it's for lanes that do nothing but turn that way), Up (how many models up from it hold
	nothing but this one light: what says its state may be there) and Head (which one it is, in a model with several: each has a TrafficLink there); and in
	it an ObjectValue named LinkedLamp for each lamp: its Color ("Red", "Yellow", "Green"; "Any": it changes its color), Side ("Left", "Right": of an arrow
	beside other lamps), Named (what the lamp is called) and Place (where it is, seen from the light). In a game the driving script says there what cars take
	the light for: attribute Shows ("Red", "Yellow", "Green", "None", "Out Of Order": it has never changed, though cars waited).
]]

local Config = require(script.Parent.Config)
local PluginRef = require(script.Parent.PluginRef)
local RoadData = require(script.Parent.RoadData)
local Traffic = require(script.Parent.Traffic)
local TrafficScript = require(script.Parent.TrafficScript)

local CollectionService = Config.CollectionService
local HttpService = RoadData.HttpService
local Selection = Config.Selection
local breathe = Config.breathe

local LightLinks: any = {}

local LINK, TAG, LAMP = "TrafficLink", "RoadBuilderTrafficLink", "LinkedLamp"
local OURS = "RoadBuilderLights"
-- how far from where a lane ended when a light was tied to it its end may be now; how far ahead of there a light may be, how far off straight ahead, and
-- how far turned away (studs, degrees): as in DriverSignals
local NEAR, REACH, ASIDE, TURNED = 12, 250, math.cos(math.rad(35)), math.cos(math.rad(60))

--------------------------------------------------------------------------------
-- Which lamp a name says
--------------------------------------------------------------------------------

local COLORS = { red = "Red", yellow = "Yellow", amber = "Yellow", orange = "Yellow", green = "Green" }
local LETTERS = { R = "Red", Y = "Yellow", A = "Yellow", G = "Green" }
local function setOf(text: string): { [string]: boolean }
	local set = {}
	for word in string.gmatch(text, "%a+") do
		set[word] = true
	end
	return set
end
-- (what may be written in one word with a color: redlight, lgreen; but not infrared, or evergreen)
local WITH = setOf("light lights lamp lamps led leds bulb glow neon lens on off signal color colour part gui image frame ball circle dot sign l r left right "
	.. "arrow turn turning traffic main top middle bottom s")
-- (besides: what the name of a lamp may have in it; what the name of a model may, and still say nothing of what it is; and what's surely no light)
local PURE = setOf("bright lit picture decal image glass section aspect disc round flash flashing straight up down side head stop go caution wait "
	.. "n e w a b c d north south east west front back")
local NEUTRAL = setOf("model models folder group set unit pole post mast arm intersection junction crossing crossroad crossroads corner way road street city "
	.. "town new old copy v tl stop go heads the my traffic part light lights lamp lamps led leds bulb l r left right turn turning main top middle bottom s "
	.. "side head n e w a b c d north south east west front back")
local NEVER = setOf("flag flags rug carpet spawn spawns door doors tree trees christmas xmas party flower flowers plant pot balloon balloons team teams")
-- (what's for people on foot)
local WALKS = setOf("walk walking dwalk dontwalk walksignal ped peds pedestrian pedestrians person people man hand psignal psignals")
-- (what's for bikes: how the words begin that say so; cycle only right before one of THEIRS, as a light has a cycle, too. Not a bike with one of MOTORS before it, nor
-- bikers, or a shop for bikes. And what else may be in the name of something that has nothing but lights for bikes in it: Bike Signals North, but not 4Way With Bike
-- Lanes, nor Cycle Crossing)
local BIKES = { "bike", "bicycle", "bicyclist", "cyclist" }
local THEIRS = setOf("signal signals light lights lane lanes path paths track tracks way ways crossing crossings")
local MOTORS, SHOPS = setOf("motor dirt"), setOf("shop shops store stores")
local ABOUT = setOf("s signal signals light lights lamp lamps head heads traffic trafficlight trafficlights stoplight stoplights lane lanes path paths pole post "
	.. "model models folder group part new old copy for only left right l r n e w north south east west front back main top middle bottom")
-- (how SR Studios marks theirs: an attribute of the light's model)
local BIKE = "bikeSignal"

local function wordsOf(name: string): { string }
	local text = string.gsub(name, "(%l)(%u)", "%1 %2")
	text = string.gsub(text, "(%u)(%u%l)", "%1 %2")
	local words = {}
	for word in string.gmatch(text, "%a+") do
		table.insert(words, string.lower(word))
	end
	return words
end
local function onFoot(name: string): boolean
	for _, word in wordsOf(name) do
		if WALKS[word] then
			return true
		end
	end
	return false
end

-- Whether a name says that something is for bikes (BikeSignal, bicycle light 2, Cycle Signal), and whether it says nothing else: all that's in it is, then.
local function bikesIn(name: string): (boolean, boolean)
	local lower = string.lower(name)
	if not (string.find(lower, "bike", 1, true) or string.find(lower, "cycl", 1, true)) then
		return false, false
	end
	local says, only, words = false, true, wordsOf(name)
	for i, word in words do
		local its, fits, before, after = false, ABOUT[word] == true, words[i - 1] or "", words[i + 1] or ""
		if string.sub(word, 1, 5) == "cycle" and THEIRS[if #word > 5 then string.sub(word, 6) else after] then
			its, fits = true, true
		end
		for _, start in BIKES do
			if string.sub(word, 1, #start) == start then
				local rest = string.sub(word, #start + 1)
				local whole = rest == "" or rest == "s"
				its = not (rest == "r" or rest == "rs" or SHOPS[rest] or (whole and SHOPS[after]))
				fits = its and (whole or (#rest > 1 and ABOUT[rest] == true))
			end
		end
		if its and MOTORS[before] then
			its, fits = false, false
		end
		says, only = says or its, only and fits
	end
	return says, says and only
end

-- The color of the lamp called `name` ("Red", "Yellow", "Green"; nil: that's no lamp's name), and the side an arrow of it points to ("Left", "Right";
-- "Turn": it's an arrow, but doesn't say which). One for bikes has its color, too: see bikesIn.
function LightLinks.colorOf(name: string): (string?, string?)
	local letter = (LETTERS :: any)[string.upper(name)]
	if letter then
		return letter, nil
	end
	local color: string?, side: string? = nil, nil
	local words = wordsOf(name)
	for i, word in words do
		if WALKS[word] then
			return nil, nil
		end
		local its: string?, before, after = (COLORS :: any)[word], words[i - 1] or "", ""
		if not its then
			for key, c in COLORS do
				local a, b = string.find(word, key, 1, true)
				if a and b then
					local head, tail = string.sub(word, 1, a - 1), string.sub(word, b + 1)
					if (head == "" or WITH[head]) and (tail == "" or WITH[tail]) then
						its, before, after = c, if head ~= "" then head else before, tail
					end
				end
			end
		end
		if its and color and color ~= its then
			return nil, nil -- (a name with two colors in it is no lamp's)
		elseif its then
			color = its
			side = if before == "l" or after == "left" then "Left" elseif before == "r" or after == "right" then "Right" else side
		end
		for _, about in { word, before, after } do
			side = if about == "left" then "Left" elseif about == "right" then "Right" elseif about == "arrow" or about == "turn" then side or "Turn" else side
		end
	end
	return color, if color then side else nil
end

-- Whether `name` is a lamp's and nothing else's: its color, and words lamps have (RedLight, Lamp_Green 2), but no others (RedPetals, Red Spawn).
local function pure(name: string): boolean
	for _, word in wordsOf(name) do
		local fits = (COLORS :: any)[word] ~= nil or WITH[word] or PURE[word]
		for key in if fits then {} else COLORS do
			local a, b = string.find(word, key, 1, true)
			if a and b then
				local head, tail = string.sub(word, 1, a - 1), string.sub(word, b + 1)
				fits = fits or ((head == "" or WITH[head] == true) and (tail == "" or WITH[tail] == true))
			end
		end
		if not fits then
			return false
		end
	end
	return true
end
-- What the name of a model or folder says of it: "light", a traffic light, or several (traffic light, signal, stoplight; or light, with nothing in it that says
-- otherwise: Light 3, but not Christmas Lights); "nothing" (Model, North, Pole; and Traffic by itself, where many a game keeps its cars); "other", something
-- else (Garage); "never", what's surely none (Flag).
local function called(name: string): string
	local lower = string.lower(name)
	for _, word in { "signal", "stoplight", "trafficlight", "semaf", "semaphore" } do
		if string.find(lower, word, 1, true) then
			return "light"
		end
	end
	local light, traffic, never, neutral = false, false, false, true
	for _, word in wordsOf(name) do
		light, traffic, never = light or word == "light" or word == "lights", traffic or word == "traffic", never or NEVER[word] == true
		neutral = neutral and (NEUTRAL[word] == true or (COLORS :: any)[word] ~= nil)
	end
	return if light and (traffic or neutral) then "light" elseif never then "never" elseif neutral then "nothing" else "other"
end

--------------------------------------------------------------------------------
-- Finding lights
--------------------------------------------------------------------------------

local function isLamp(d: any): boolean
	return d:IsA("BasePart") or d:IsA("GuiObject") or d:IsA("SurfaceGui") or d:IsA("BillboardGui") or d:IsA("Decal") or d:IsA("Light")
end
-- The part a lamp is, or is on.
local function partOf(d: any): any
	return if d:IsA("BasePart") then d else d:FindFirstAncestorWhichIsA("BasePart")
end
-- (Road Builder's own markers: the traffic nodes, the walking paths, the routes; and its cars)
local MARKERS = { "RoadBuilderTraffic", "RoadBuilderWalks", "RoadBuilderRoutes", "RoadBuilderCars" }
local function marks(d: any): boolean
	for _, name in MARKERS do
		if d:GetAttribute(name) ~= nil then
			return true
		end
	end
	return false
end
-- What's no other maker's traffic light, nor has one in it: what Road Builder built, characters, cars.
local function skipped(d: any): boolean
	return d:GetAttribute(OURS) ~= nil or d:GetAttribute(RoadData.ID_ATTR) ~= nil or marks(d) or d:IsA("Terrain") or d:IsA("Camera")
		or d:IsA("LuaSourceContainer")
		or (d:IsA("Model") and (d:FindFirstChildOfClass("Humanoid") ~= nil or d:FindFirstChildWhichIsA("VehicleSeat") ~= nil))
		or (d ~= workspace and onFoot(d.Name))
end

-- Whether what `d` is in is for bikes, with all that's in it.
local function inBikes(d: any): boolean
	local over = d.Parent
	while over and over ~= workspace and over ~= game do
		local _, only = bikesIn(over.Name)
		if only or over:GetAttribute(BIKE) == true then
			return true
		end
		over = over.Parent
	end
	return false
end
-- Whether a light is marked as one for bikes, or what it's in is (or else its name says so, no more).
local function marked(light: any): boolean
	local d = light.inst
	while d and d ~= workspace and d ~= game do
		if d:GetAttribute(BIKE) == true then
			return true
		end
		d = d.Parent
	end
	return false
end
-- Whether a single lamp is for bikes: it says so itself, or the model it's right in, or what that's in.
local function bikeLamp(part: any): boolean
	local model = part:FindFirstAncestorWhichIsA("Model")
	return part:GetAttribute(BIKE) == true or (bikesIn(part.Name)) or inBikes(part) or (model ~= nil and model ~= workspace and (bikesIn(model.Name)))
end

-- The color of a lamp by its own; nil: gray, or no lamp's. (Many a green one is rather blue: Europe's, and most of all Japan's.)
local function hueOf(c: any): string?
	local h, s, v = c:ToHSV()
	h *= 360
	if s < 0.25 or v < 0.15 then
		return nil
	end
	return if h < 18 or h > 340 then "Red" elseif h > 28 and h < 70 then "Yellow" elseif h > 80 and h < 200 then "Green" else nil
end

-- The lamps among the parts right in `inst`, where no name says which they are: two or three alike in a row, by their own colors; or three over one another
-- of which only some have theirs (the others dark), if those are where they belong. A list of such rows, the closest first, no part in two of them.
local function rowsByColor(inst: any): { any }
	local alike: { [string]: { any } } = {}
	for _, p in inst:GetChildren() do
		if p:IsA("BasePart") and p.Transparency < 1 then
			local size = { p.Size.X, p.Size.Y, p.Size.Z }
			table.sort(size)
			local key = string.format("%s %.1f %.1f %.1f", p.ClassName, size[1], size[2], size[3])
			alike[key] = alike[key] or {}
			table.insert(alike[key], p)
		end
	end
	local best: { any }, least = {}, math.huge
	local function try(list: { any })
		local a, b, far = list[1], list[#list], 0
		for i, p in list do
			for j = i + 1, #list do
				local d = (p.Position - list[j].Position).Magnitude
				if d > far then
					a, b, far = p, list[j], d
				end
			end
		end
		local size = math.max(a.Size.X, a.Size.Y, a.Size.Z)
		if far >= least or far < 0.1 or far / (#list - 1) > 4 * size + 1 then
			return
		end
		local row = { a, b }
		for _, p in list do
			if p ~= a and p ~= b then
				if (p.Position - (a.Position + b.Position) / 2).Magnitude > 0.25 * far then
					return
				end
				table.insert(row, 2, p)
			end
		end
		if row[1].Position.Y < row[#row].Position.Y then
			row = if #row == 3 then { row[3], row[2], row[1] } else { row[2], row[1] }
		end
		local upright = math.abs(a.Position.Y - b.Position.Y) > 0.8 * far
		local has: any, fits, known = {}, #row == 3 and upright, 0
		local places = { "Red", "Yellow", "Green" }
		for i, p in row do
			local hue = hueOf(p.Color)
			has[hue or ""] = p
			known += if hue then 1 else 0
			fits = fits and (hue == nil or hue == places[i])
		end
		local lamps = {}
		if has.Red and has.Green and known == #row then
			for color, p in has do
				table.insert(lamps, { inst = p, color = color })
			end
		elseif fits and known > 0 then
			for i, p in row do
				table.insert(lamps, { inst = p, color = places[i] })
			end
		end
		if #lamps == #row then
			best, least = lamps, far
		end
	end
	local rows: { any } = {}
	for _, three in { true, false } do
		local go = three or #rows == 0 -- (two alike only where there are nowhere three)
		repeat
			best, least = {}, math.huge
			for _, list in alike do
				for i, a in if #list <= 24 and go then list else {} do
					for j = i + 1, #list do
						for k = j + 1, if three then #list else j + 1 do
							try(if three then { a, list[j], list[k] } else { a, list[j] })
						end
					end
				end
			end
			for _, lamp in best do
				for _, list in alike do
					local at = table.find(list, lamp.inst)
					if at then
						table.remove(list, at)
					end
				end
			end
			if #best > 0 then
				table.insert(rows, best)
			end
		until #best == 0 or #rows >= 8
	end
	return rows
end

-- Where a lamp is, and which way it looks, as far as its own shape or what's on it tells (nil: neither): `either`: that way or the other, as of a flat part.
local AXES = { "X", "Y", "Z" }
local function axisOf(cf: any, k: string): any
	return if k == "X" then cf.RightVector elseif k == "Y" then cf.UpVector else -cf.LookVector
end
local function spotOf(d: any): (any, any, boolean)
	local part, on = partOf(d), nil :: any
	if not part then
		return Vector3.zero, nil, false
	elseif d:IsA("GuiObject") then
		on = d:FindFirstAncestorWhichIsA("LayerCollector")
	elseif not d:IsA("BasePart") then
		on = d
	end
	for _, c in if on then {} else d:GetChildren() do
		if c:IsA("SurfaceGui") or ((c:IsA("SpotLight") or c:IsA("SurfaceLight")) and c.Face ~= Enum.NormalId.Front) then
			on = c
		end
	end
	if on and (on:IsA("SurfaceGui") or on:IsA("Decal") or on:IsA("SpotLight") or on:IsA("SurfaceLight")) then
		part = if on:IsA("SurfaceGui") and on.Adornee and on.Adornee:IsA("BasePart") then on.Adornee else part
		local out = Vector3.FromNormalId(on.Face)
		local at = if d:IsA("BasePart") then part.Position else part.CFrame * (out * part.Size / 2)
		return at, part.CFrame:VectorToWorldSpace(out), false
	end
	for _, k in if d:IsA("BasePart") then AXES else {} do
		local thin = true
		for _, other in AXES do
			thin = thin and (other == k or part.Size[k] < 0.7 * part.Size[other])
		end
		if thin then
			return part.Position, axisOf(part.CFrame, k), true
		end
	end
	return part.Position, nil, false
end

-- The heads among a model's lamps: each red one with those closest to it that aren't closer to another, and look the same way: a list of such lists; nil: which
-- belong together can't be told. (More than MANY are none at all: seats, bricks; but if big, those that are one light all together, its lamps of many parts.)
local MANY = 60
local function headsOf(lamps: { any }, big: boolean): { any }?
	if #lamps > MANY and not big then
		return {}
	end
	local reds: { any }, others: { any } = {}, {}
	local plain = false
	for _, lamp in lamps do
		breathe()
		lamp.at, lamp.look, lamp.either = spotOf(lamp.inst)
		plain = plain or (lamp.color == "Red" and not lamp.side)
	end
	for _, lamp in lamps do
		table.insert(if lamp.color == "Red" and (not plain or not lamp.side) then reds else others, lamp)
	end
	-- (how far apart two are, as lamps of one head: much more, if they look another way, or one is behind the other)
	local function apart(a: any, b: any): number
		local off = b.at - a.at
		local far = off.Magnitude
		if a.look and b.look and far > 0.35 then
			local same = a.look:Dot(b.look)
			same = if a.either or b.either then math.abs(same) else same
			if same < 0.9 or math.abs(off:Dot(a.look)) > 0.35 then
				return far + 1000
			end
		elseif a.look and b.look and not (a.either or b.either) and a.look:Dot(b.look) < 0.9 then
			return far + 1000
		end
		return far
	end
	-- (all of them one: the red ones close together, the green ones too, and those further apart than that, all looking the same way: lamps of many parts)
	local function middle(color: string): (any, number, number, boolean)
		local sum, n, same = Vector3.zero, 0, true
		local first: any = nil
		for _, lamp in lamps do
			if lamp.color == color and not lamp.side then
				first = first or lamp
				same = same and first.look ~= nil and lamp.look ~= nil and apart(first, lamp) < 1000
				sum, n = sum + lamp.at, n + 1
			end
		end
		local reach = 0
		for _, lamp in if n > 0 then lamps else {} do
			reach = if lamp.color == color and not lamp.side then math.max(reach, (lamp.at - sum / n).Magnitude) else reach
		end
		return if n > 0 then sum / n else nil, reach, n, same
	end
	local redAt, redReach, redCount, redSame = middle("Red")
	local greenAt, greenReach, greenCount, greenSame = middle("Green")
	if redAt and greenAt and (redSame or redCount > 4) and (greenSame or greenCount > 4)
		and math.max(redReach, greenReach) < 0.5 * (redAt - greenAt).Magnitude then
		return { lamps }
	elseif #lamps > MANY then
		return {}
	end
	-- (a red lamp may be of several parts: an arrow, a glass over a bulb)
	local heads: { any } = {}
	for _, red in reds do
		breathe()
		local green, mine = math.huge, nil :: any
		for _, lamp in others do
			green = if lamp.color == "Green" then math.min(green, apart(red, lamp)) else green
		end
		for _, head in heads do
			for _, other in head do
				local far = apart(red, other)
				if far < 0.35 or (red.look and other.look and far < 0.45 * green and far < 1000) then
					mine = head
				end
			end
		end
		if mine then
			table.insert(mine, red)
		else
			table.insert(heads, { red })
		end
	end
	local rest: { [any]: { any } } = {}
	for _, lamp in others do
		local best: any, least = nil, math.huge
		for _, head in heads do
			for _, red in head do
				local far = apart(red, lamp)
				if far < least then
					best, least = head, far
				end
			end
		end
		if best then
			rest[best] = rest[best] or {}
			table.insert(rest[best], lamp)
		end
	end
	local whole: { any }, part, twice = {}, false, false
	for _, head in heads do
		local greens: { any } = {}
		for _, lamp in rest[head] or {} do
			if lamp.color == "Green" and not lamp.side then
				for _, other in greens do
					local far = apart(lamp, other)
					twice = twice or far > math.max(0.45 * apart(head[1], lamp), 0.35)
				end
				table.insert(greens, lamp)
			end
		end
		local goes = false
		for _, lamp in rest[head] or {} do
			goes = goes or lamp.color == "Green"
		end
		if goes then
			local own = table.clone(head)
			table.move(rest[head], 1, #rest[head], #own + 1, own)
			table.insert(whole, own)
		else
			part = true
		end
	end
	return if part and twice then nil else whole
end

-- The traffic lights in `root` (itself, too): each the smallest model, folder or part that has a red and a green lamp in it, { inst, lamps = { { inst,
-- color, side } }, heads (how many there are in that, those for bikes too) }; those models of whose lamps it can't be told which belong together; and the lights
-- for bikes, found the same way: the lamps say so, or the light's own model, or what that's in says it's for bikes and nothing else. strict: for all there is in a
-- place. Then it takes the same of what's in a model or folder called a traffic light (within); elsewhere only lamps that are called one and nothing else, no
-- more than four heads of them, and in a model called something else only one, with all three colors; and none of the models to build with (see Templates).
-- (One that's connected already is a light, whatever it's called.)
local function lightsIn(root: any, strict: boolean): ({ any }, { any }, { any })
	local found: { any }, mixed: { any }, bikes: { any } = {}, {}, {}
	-- (whether a red and a green one are close to each other, as in one light)
	local function together(lamps: { any }): boolean
		for _, a in lamps do
			breathe()
			local p = if a.color == "Red" then partOf(a.inst) else nil
			for _, b in if p then lamps else {} do
				local q = if b.color == "Green" then partOf(b.inst) else nil
				if q and (p.Position - q.Position).Magnitude <= 4 * math.max(p.Size.X, p.Size.Y, p.Size.Z) + 4 then
					return true
				end
			end
		end
		return false
	end
	local function walk(d: any, within: boolean, forBikes: boolean): { any }
		breathe()
		if skipped(d) then
			return {}
		end
		local holds = d:IsA("Model") or d:IsA("Folder")
		if strict and holds and (d:GetAttribute("RoadBuilderOwnId") ~= nil or (d.Name == Config.TEMPLATES_FOLDER and d.Parent == workspace)) then
			return {}
		end
		local says = if strict and holds and d ~= workspace then called(d.Name) else "nothing"
		within = within or says == "light" or (strict and d:FindFirstChild(LINK) ~= nil)
		-- (its: whether a light it is itself is for bikes; forBikes: whether all in it is)
		local its = forBikes
		if d ~= workspace then
			local named, only = bikesIn(d.Name)
			forBikes = forBikes or only or d:GetAttribute(BIKE) == true
			its = forBikes or named
		end
		local color: string?, side: string? = nil, nil
		if d ~= workspace and (holds or isLamp(d)) and (not strict or within or pure(d.Name)) then
			color, side = LightLinks.colorOf(d.Name)
			if color and not holds then
				return { { inst = d, color = color, side = side, letter = #d.Name == 1, bikes = its } }
			end
		end
		local lamps: { any }, letters = {}, false
		for _, c in d:GetChildren() do
			for _, lamp in walk(c, within, forBikes) do
				table.insert(lamps, lamp)
			end
			letters = letters or (#c.Name == 1 and LETTERS[string.upper(c.Name)] == nil and string.find(c.Name, "%a") ~= nil)
		end
		if says == "never" and not within then
			lamps = {}
		end
		-- (a model called by a color: what's lit or has that color in it, or else all its parts)
		if #lamps == 0 and color then
			for _, any in { false, true } do
				for _, p in if #lamps == 0 then d:GetDescendants() else {} do
					if p:IsA("BasePart") and #lamps < 16 and (any or p.Material == Enum.Material.Neon or hueOf(p.Color) == color) then
						table.insert(lamps, { inst = p, color = color, side = side, bikes = its })
					end
				end
			end
			return lamps
		end
		-- (letters by themselves are lamps, but not in a word written with parts)
		for i = if letters then #lamps else 0, 1, -1 do
			if lamps[i].letter then
				table.remove(lamps, i)
			end
		end
		local rows: { any } = if #lamps == 0 and holds and d ~= workspace and (not strict or within) then rowsByColor(d) else {}
		if #lamps == 0 and #rows == 0 then
			return lamps
		end
		local own: { any }, rest: { any } = {}, {}
		-- (its lamps for cars make lights of their own, and so do those for bikes)
		for _, ride in { false, true } do
			local heads: { any }?, some: { any }, has: any = if ride == its then rows else {}, {}, {}
			for _, lamp in lamps do
				if (its or lamp.bikes) == ride then
					lamp.bikes, has[lamp.color] = ride, true
					table.insert(some, lamp)
				end
			end
			if (holds or d:IsA("BasePart")) and d ~= workspace and has.Red and has.Green then
				local sure = not strict or within
				heads = if sure or says == "nothing" or has.Yellow then headsOf(some, sure) else {}
				if not sure and (not heads or #heads > (if says == "nothing" then 4 else 1)) then
					heads = {}
				end
				if not heads and ride then
					table.insert(bikes, { inst = d, lamps = some })
				elseif not heads then
					table.insert(mixed, d)
				end
				some = {}
			end
			for _, head in heads or {} do
				if together(head) then
					table.insert(own, { inst = d, lamps = head, bikes = ride })
				end
			end
			table.move(some, 1, #some, #rest + 1, rest)
		end
		for _, light in own do
			light.heads = #own
			table.insert(if light.bikes then bikes else found, light)
		end
		return if #own > 0 then {} else rest
	end
	walk(root, false, root ~= workspace and inBikes(root))
	return found, mixed, bikes
end

-- (each light's lamps, few enough to look at many times a second: at most 4 of a color and side)
local function trimmed(light: any): any
	local count: { [string]: number }, lamps = {}, {}
	for _, lamp in light.lamps do
		local key = lamp.color .. (lamp.side or "")
		count[key] = (count[key] or 0) + 1
		if count[key] <= 4 then
			table.insert(lamps, lamp)
		end
	end
	light.lamps = lamps
	return light
end

-- (what a single lamp may be called; and what's no lamp, though a word of those is in its name: a light pole)
local LAMPS = setOf("light lights trafficlight stoplight lamp bulb lens led glow signal glass")
local HOLDS = setOf("pole post housing case casing box frame arm mount base bracket back backplate plate hood visor wire cable stand sign support mast")
-- The one thing in `inst` (or that itself) that may be a single lamp, which changes its color: something lit, or called a lamp; or else (sure = false) something
-- that has the color of one. nil: there's none; false: there are several.
local function singleIn(inst: any, sure: boolean): any
	local one: any = nil
	local function look(d: any)
		local may = false
		if d:IsA("BasePart") then
			local words, holds = false, false
			for _, word in wordsOf(d.Name) do
				words, holds = words or LAMPS[word] == true, holds or HOLDS[word] == true
			end
			may = if sure then d.Material == Enum.Material.Neon or (words and not holds) or d:FindFirstChildWhichIsA("Light") ~= nil
				else hueOf(d.Color) ~= nil and not holds
		elseif d:IsA("Light") then
			may = sure and not (d.Parent and d.Parent:IsA("BasePart"))
		elseif d:IsA("GuiObject") then
			may = sure and partOf(d) ~= nil and (hueOf(d.BackgroundColor3) ~= nil or (d:IsA("ImageLabel") and hueOf(d.ImageColor3) ~= nil))
		end
		if may then
			one = if one == nil then d else false
		end
	end
	if inst:IsA("Light") or inst:IsA("GuiObject") then
		return if partOf(inst) then inst else nil
	end
	look(inst)
	for _, d in if one then {} else inst:GetDescendants() do
		look(d)
	end
	return one
end

-- Puts among the lights for bikes the single lamps that are connected, as V1.25 did with one that was selected, and lie in any of `list`: lightsIn doesn't find
-- those.
local function addSingles(bikes: { any }, list: { any })
	for _, link: any in CollectionService:GetTagged(TAG) do
		local part, inside = link.Parent, false
		for _, inst in list do
			inside = inside or link:IsDescendantOf(inst)
		end
		for _, light in bikes do
			inside = inside and light.inst ~= part
		end
		if inside and part:IsA("BasePart") and bikeLamp(part) then
			table.insert(bikes, { inst = part, lamps = { { inst = part, color = "Any" } }, heads = 1 })
		end
	end
end

-- The lights among `list` (instances: any part of each; what's in a model with some of them, as their pole, counts for those within BY studs; what isn't in the
-- Workspace doesn't, nor do Road Builder's own markers), whether there were any of Road Builder's own, models of whose lamps it can't be told which are for
-- the same direction, and the lights for bikes there are.
local BY = 60
function LightLinks.find(list: { any }): ({ any }, boolean, { any }, { any })
	local lights: { any }, seen: any, own, mixed: { any }, bikes: { any } = {}, {}, false, {}, {}
	local function leave(light: any)
		if not seen[light.lamps[1].inst] then
			seen[light.lamps[1].inst] = true
			table.insert(bikes, light)
		end
	end
	local there = {}
	for _, inst in list do
		local over = if inst:IsDescendantOf(workspace) then inst else nil
		while over and over ~= workspace and not marks(over) do
			over = over.Parent
		end
		if over == workspace then
			table.insert(there, inst)
		end
	end
	for _, inst in there do
		local d, found = inst, {} :: { any }
		local known = false -- (whether it's known to be none of these: something of Road Builder's, for bikes, or lamps that can't be told apart)
		-- (a single lamp that changes color: something that's lit, or called one; or, if there's no other light near it, the one thing with such a color)
		local function single(sure: boolean)
			local lamp = if #found == 0 and #inst:GetDescendants() < 400 then singleIn(inst, sure) else nil
			local part = if lamp then partOf(lamp) else nil
			if part and not skipped(part) then
				local light = { inst = part, lamps = { { inst = lamp, color = "Any" } }, heads = 1 }
				if bikeLamp(part) then
					known = true
					leave(light)
				else
					found = { light }
				end
			end
		end
		while d and d ~= workspace and d ~= game do
			if d:GetAttribute(OURS) ~= nil then
				own, known, found = true, true, {}
				break
			elseif d:GetAttribute(RoadData.ID_ATTR) ~= nil then
				-- (a lamp at a station of its own, say)
				known, found = true, if found[1] and found[1].lamps[1].color == "Any" then {} else found
				break
			elseif #found == 0 and (d == inst or #d:GetDescendants() < 4000) then
				local near, cannot, others = lightsIn(d, false)
				for _, m in cannot do
					if d == inst or m == d then
						known = true
						table.insert(mixed, if table.find(mixed, m) then nil else m)
					end
				end
				local function by(light: any): boolean
					local at = if d ~= inst and inst:IsA("PVInstance") then inst:GetPivot().Position else nil
					local on = if at then partOf(light.lamps[1].inst) else nil
					return not on or (on.Position - at).Magnitude < BY
				end
				for _, light in near do
					if by(light) then
						table.insert(found, light)
					end
				end
				local ride = false -- (whether there are any for bikes by it; known: it's one of those itself, or in it)
				for _, light in others do
					if by(light) then
						ride, known = true, known or inst == light.inst or inst:IsDescendantOf(light.inst)
						leave(light)
					end
				end
				if known and #found == 0 then
					break
				elseif d == (if inst:IsA("Model") or inst:IsA("Folder") or inst.Parent == workspace then inst else inst.Parent) then
					single(true)
				end
				if (known or ride) and #found == 0 then
					known = true
					break
				end
			end
			d = d.Parent
		end
		if not known then
			single(false)
		end
		for _, light in found do
			if not seen[light.lamps[1].inst] then
				seen[light.lamps[1].inst] = true
				table.insert(lights, trimmed(light))
			end
		end
	end
	addSingles(bikes, there)
	return lights, own, mixed, bikes
end

--------------------------------------------------------------------------------
-- Where a light is, and which way it faces
--------------------------------------------------------------------------------

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end
-- (v, level; nil: it goes up or down)
local function level(v: any): any
	local f = flat(v)
	return if f.Magnitude > 0.3 then f.Unit else nil
end

-- Where a light is, upright: the way it's turned, as far as that can be told. (As in DriverSignals.)
local function frameOf(inst: any, lamps: { any }): any
	local at: any = if inst:IsA("PVInstance") then inst:GetPivot() else nil
	for _, lamp in if at then {} else lamps do
		local part = partOf(lamp.inst)
		at = at or (if part then part.CFrame else nil)
	end
	at = at or CFrame.identity
	local look = flat(if math.abs(at.LookVector.Y) > 0.7 then at.UpVector else at.LookVector)
	return CFrame.lookAt(at.Position, at.Position + look)
end
local function middleOf(lamps: { any }): any
	local sum, n = Vector3.zero, 0
	for _, lamp in lamps do
		local part = partOf(lamp.inst)
		if part then
			sum, n = sum + part.Position, n + 1
		end
	end
	return if n > 0 then sum / n else nil
end

-- How many models up from a light hold nothing but this one: no other, nor one for bikes.
local function upOf(light: any): number
	local n, over = 0, light.inst.Parent
	while n < 3 and over and over ~= workspace and (over:IsA("Model") or over:IsA("Folder")) and #over:GetDescendants() < 400 do
		local cars, _, bikes = lightsIn(over, false)
		if #cars + #bikes ~= (if light.lamps[1].color == "Any" then 0 else light.heads or 1) then
			break
		end
		n, over = n + 1, over.Parent
	end
	return n
end

-- Which way a light faces (level), and whether that's for sure: the way the guis, pictures and lights on its lamps do; or the side of their housing its lamps
-- stick out of; or a guess, by the lamps' own shape, or by the front of its pivot.
local function frontOf(light: any): (any, boolean)
	local sum, guess = Vector3.zero, Vector3.zero
	local lamps: { any } = {}
	for _, lamp in light.lamps do
		local d = lamp.inst
		local on = if d:IsA("GuiObject") then d:FindFirstAncestorWhichIsA("LayerCollector") else d
		local list = if d:IsA("BasePart") then d:GetDescendants() else { on }
		if d:IsA("BasePart") then
			table.insert(lamps, d)
		end
		for _, c in list do
			local part = if not c then nil elseif c:IsA("SurfaceGui") and c.Adornee then c.Adornee else partOf(c)
			if part and part:IsA("BasePart") and (c:IsA("SurfaceGui") or c:IsA("Decal") or c:IsA("SpotLight") or c:IsA("SurfaceLight")) then
				local way = part.CFrame:VectorToWorldSpace(Vector3.FromNormalId(c.Face))
				-- (a light left as it comes shines out of the front, whichever way the lamp lies)
				if c:IsA("Light") and c.Face == Enum.NormalId.Front then
					guess += way
				else
					sum += way * (if c:IsA("SurfaceGui") then 5 elseif c:IsA("Light") then 2 else 1)
				end
			end
		end
	end
	if flat(sum).Magnitude > 0.5 then
		return flat(sum).Unit, true
	end
	-- (the housing: what's right behind, or round, all of the lamps)
	local home = light.inst
	for _ = 1, light.up or 0 do
		home = home.Parent
	end
	local middle = middleOf(light.lamps)
	local best: any, least = nil, 1
	local rest, count = Vector3.zero, 0
	for _, p in if #lamps > 0 then home:GetDescendants() else {} do
		if p:IsA("BasePart") and not table.find(lamps, p) and p.Transparency < 1 and (p.Position - middle).Magnitude < p.Size.Magnitude / 2 + 6 then
			rest, count = rest + p.Position, count + 1
			for _, k in AXES do
				local covers, off = true, 0
				for _, q in lamps do
					local at = p.CFrame:PointToObjectSpace(q.Position)
					for _, other in AXES do
						covers = covers and (other == k or math.abs((at :: any)[other]) < p.Size[other] / 2 + 0.1)
					end
					off += (at :: any)[k] / #lamps
				end
				local way = level(axisOf(p.CFrame, k))
				local gap = math.abs(off) - p.Size[k] / 2
				if covers and way and math.abs(off) > 0.01 and gap < least then
					best, least = way * math.sign(off), gap
				end
			end
		end
	end
	if best then
		return best, true
	elseif flat(guess).Magnitude > 0.5 then
		return flat(guess).Unit, false
	end
	local p = lamps[1]
	for _, k in if p then AXES else {} do
		-- (a flat one: away from the rest of the light)
		local thin, way = true, level(axisOf(p.CFrame, k))
		for _, other in AXES do
			thin = thin and (other == k or p.Size[k] < 0.6 * p.Size[other])
		end
		if thin and way then
			return if count > 0 and (middle - rest / count):Dot(way) < -0.02 then -way else way, false
		end
	end
	return (if p then level(p.CFrame.LookVector) else nil) or frameOf(light.inst, light.lamps).LookVector, false
end

--------------------------------------------------------------------------------
-- Lanes
--------------------------------------------------------------------------------

-- Where lanes end before intersections, by the traffic nodes there are: { at, look (level), junction, only ("Left", "Right": all one can do there is turn
-- that way), road (its id), inst }; an error if there are none.
local function stopsNow(): { any }
	local folder: any = Traffic.found()
	if not folder then
		error("There are no traffic nodes yet, so a traffic light has no lanes to be connected to. Press Make Traffic Nodes On All Roads (Traffic > "
			.. "AI Traffic) first.", 0)
	end
	local height, linkName = folder:GetAttribute("NodeHeight") or 0, folder:GetAttribute("LinkName") or "Next"
	local list, byId = {}, {}
	for _, d in folder:GetDescendants() do
		local id = d:GetAttribute("Id")
		if id then
			byId[tostring(id)] = d
			if d:GetAttribute("Kind") == "Stop" and not d:GetAttribute("Crossing") then
				local frame = if d:IsA("Attachment") then d.WorldCFrame else d.CFrame
				local look = level(frame.LookVector)
				if look then
					table.insert(list, {
						at = frame.Position - frame.UpVector * height, look = look, junction = d:GetAttribute("Junction") or d, inst = d,
						road = if d.Parent then d.Parent:GetAttribute("RoadId") else nil,
					})
				end
			end
		end
	end
	for _, stop in list do
		local turns: any = {}
		local function on(d: any)
			if d and d.Parent then
				turns[d.Parent:GetAttribute("Turn") or "On"] = true
			end
		end
		for id in string.gmatch(tostring(stop.inst:GetAttribute(linkName) or ""), "%d+") do
			on(byId[id])
		end
		for _, c in stop.inst:GetChildren() do
			on(if c:IsA("ObjectValue") and c.Name == linkName then c.Value else nil)
		end
		turns.UTurn = nil
		local only = next(turns)
		stop.only = if (only == "Left" or only == "Right") and next(turns, only) == nil then only else nil
	end
	return list
end

-- The lanes a light at `at` is for by where it is, its front level and toward `front`: of those it's ahead of and turned to (or right beside, where they stop),
-- all of the way in it faces best at the nearest intersection; side: only those that do nothing but turn that way. (DriverSignals has the same rule.)
local function faced(stops: { any }, at: any, front: any, side: string?): { any }
	local seen: any, first: any, least = {}, nil, math.huge
	for _, stop in stops do
		local off, high = flat(at - stop.at), at.Y - stop.at.Y
		local far, ahead = off.Magnitude, off:Dot(stop.look)
		local fits = (ahead >= far * ASIDE and far <= REACH) or (ahead > -8 and ahead < 60 and far * far - ahead * ahead < 40 * 40)
		if fits and high > -6 and high < 60 and front:Dot(stop.look) <= -TURNED and (side == nil or stop.only == side) then
			seen[stop] = ahead / math.max(far, 1) - 4 * front:Dot(stop.look)
			if far < least then
				first, least = stop, far
			end
		end
	end
	local best: any = nil
	for stop, fit in seen do
		if stop.junction == first.junction and (best == nil or fit > seen[best] + 1e-6 or (fit > seen[best] - 1e-6 and stop.at.X < best.at.X)) then
			best = stop
		end
	end
	local list = {}
	for _, stop in if best then stops else {} do
		if stop.junction == best.junction and stop.look:Dot(best.look) > 0.9 and (seen[stop] or (stop.road ~= nil and stop.road == best.road))
			and (side == nil or stop.only == side) then
			table.insert(list, stop)
		end
	end
	return list
end

-- The Configurations in `inst` that tie lights in it to their lanes.
local function linksIn(inst: any): { any }
	local list = {}
	for _, c in inst:GetChildren() do
		if c:IsA("Configuration") and c.Name == LINK then
			table.insert(list, c)
		end
	end
	return list
end
-- The one that ties `light` to its lanes: with one of its lamps in it; nil: it isn't connected.
local function linkOf(light: any): any
	local links = linksIn(light.inst)
	for _, link in links do
		for _, c in link:GetChildren() do
			for _, lamp in if c:IsA("ObjectValue") and c.Name == LAMP then light.lamps else {} do
				if c.Value == lamp.inst then
					return link
				end
			end
		end
	end
	return if (light.heads or 1) == 1 and #links == 1 then links[1] else nil -- (its lamps may be others now)
end

-- Every light that's connected, as it's kept: { inst, link, lamps, hand }.
local function linked(): { any }
	local list = {}
	for _, link: any in CollectionService:GetTagged(TAG) do
		if link:IsDescendantOf(workspace) and link.Parent ~= workspace then
			local lamps = {}
			for _, c in link:GetChildren() do
				if c:IsA("ObjectValue") and c.Name == LAMP and c.Value and c.Value:IsDescendantOf(workspace) then
					table.insert(lamps, { inst = c.Value, color = c:GetAttribute("Color"), side = c:GetAttribute("Side") })
				end
			end
			table.insert(list, { inst = link.Parent, link = link, lamps = lamps, hand = link:GetAttribute("Hand") == true })
		end
	end
	return list
end

-- The lanes a connected light holds, as they lie now: those it was tied to; none of them left, those it's for by where it is. But where they were picked by
-- hand, those beside them that it faces too, as when the road has more lanes now. (As in DriverSignals.)
local function lanesOf(stops: { any }, light: any): { any }
	local link, found = light.link, {}
	local frame = frameOf(light.inst, light.lamps)
	local ok, list = pcall(HttpService.JSONDecode, HttpService, link:GetAttribute("Lanes"))
	list = if ok and type(list) == "table" then list else {}
	for _, lane in list do
		local at = frame * Vector3.new(lane.x, lane.y, lane.z)
		local look = frame:VectorToWorldSpace(Vector3.new(lane.lookX, 0, lane.lookZ))
		local best: any, least = nil, NEAR
		for _, stop in stops do
			local off = stop.at - at
			if flat(off).Magnitude < least and math.abs(off.Y) < NEAR and stop.look:Dot(look) > 0.7 and not table.find(found, stop) then
				best, least = stop, flat(off).Magnitude
			end
		end
		table.insert(found, best)
	end
	if light.hand and (#found > 0 or #list == 0) then
		return found
	end
	local at, front = middleOf(light.lamps), link:GetAttribute("Front")
	if not at or typeof(front) ~= "Vector3" then
		return found
	end
	for _, stop in faced(stops, at, frame:VectorToWorldSpace(front), link:GetAttribute("Arrow")) do
		if not table.find(found, stop) and (#found == 0 or found[1].junction == stop.junction) then
			table.insert(found, stop)
		end
	end
	return found
end

-- What a light is like, worked out for its first time: its lamps' sides, how far up it's alone, its front, and by those the lanes it faces (light.stops).
local function study(light: any, stops: { any })
	local across = if (Traffic.found() :: any):GetAttribute("DriveOn") == "Left" then "Right" else "Left"
	local plain: any, sided: any = {}, {}
	for _, lamp in light.lamps do
		if lamp.side == "Turn" then
			lamp.side = across
		end
		if lamp.side then
			sided[lamp.side] = sided[lamp.side] or {}
			sided[lamp.side][lamp.color] = true
		else
			plain[lamp.color] = true
		end
	end
	-- (all it has for going on is an arrow: it's for that alone, whatever the others are called)
	local arrow, maybe = nil, false
	if not plain.Green and not plain.Any then
		arrow = if sided.Left and sided.Left.Green then "Left" else "Right"
		maybe = not plain.Red
		for _, lamp in light.lamps do
			lamp.side = nil
		end
	end
	light.up = upOf(light)
	light.at = middleOf(light.lamps)
	local front, sure = frontOf(light)
	local right = Vector3.new(-front.Z, 0, front.X)
	light.stops, light.front, light.arrow = {}, front, arrow
	for _, way in if sure then { front } else { front, -front, right, -right } do
		-- (one called left may be the left one of two: if no lane does nothing but turn that way, it's for all)
		for only = 1, if maybe then 2 else 1 do
			local side = if only == 1 then arrow else nil
			local found = if #light.stops > 0 or not light.at then {} else faced(stops, light.at, way, side)
			if #found > 0 then
				light.stops, light.front, light.arrow = found, way, side
			end
		end
	end
end

-- Ties a light (see study) to the lanes that end at `stops`; returns its Configuration. (Inside a recording.)
local function tie(light: any, stops: { any }, hand: boolean): any
	local link = linkOf(light)
	local new = link == nil
	link = link or Instance.new("Configuration")
	link.Name = LINK
	local frame = frameOf(light.inst, light.lamps)
	local function short(n: number, by: number): number
		return math.round(n * by) / by
	end
	local lanes = {}
	for i, stop in stops do
		local p, d = frame:PointToObjectSpace(stop.at), frame:VectorToObjectSpace(stop.look)
		lanes[i] = { x = short(p.X, 100), y = short(p.Y, 100), z = short(p.Z, 100), lookX = short(d.X, 1e4), lookZ = short(d.Z, 1e4) }
	end
	local front = frame:VectorToObjectSpace(light.front)
	link:SetAttribute("Lanes", HttpService:JSONEncode(lanes))
	link:SetAttribute("Hand", hand)
	link:SetAttribute("Front", Vector3.new(short(front.X, 1e4), 0, short(front.Z, 1e4)))
	link:SetAttribute("Arrow", light.arrow)
	link:SetAttribute("Up", if light.up > 0 then light.up else nil)
	link:SetAttribute("Head", if (light.heads or 1) > 1 then link:GetAttribute("Head") or #linksIn(light.inst) + 1 else nil)
	for _, c in link:GetChildren() do
		if c.Name == LAMP then
			c.Parent = nil
		end
	end
	for _, lamp in light.lamps do
		local v: any = Instance.new("ObjectValue")
		v.Name, v.Value = LAMP, lamp.inst
		v:SetAttribute("Color", lamp.color)
		v:SetAttribute("Side", lamp.side)
		v:SetAttribute("Named", lamp.inst.Name)
		v:SetAttribute("Place", if lamp.inst:IsA("BasePart") then frame:PointToObjectSpace(lamp.inst.Position) else nil)
		v.Parent = link
	end
	CollectionService:AddTag(link, TAG)
	if new then
		link.Parent = light.inst
	end
	return link
end

-- Ties each of `done` to the lanes it faces, and takes away what else is tied in those models: heads that aren't there any more. (Inside a recording.)
local function tieAll(done: { any }, lights: { any })
	local used: { [any]: boolean } = {}
	for _, light in lights do
		local link = linkOf(light)
		if link then
			used[link] = true
		end
	end
	for _, light in done do
		used[tie(light, light.stops, false)] = true
	end
	for _, light in lights do
		for _, link in linksIn(light.inst) do
			if not used[link] then
				link.Parent = nil
			end
		end
	end
end

local function counted(n: number, one: string): string
	return string.format("%d %s%s", n, one, if n == 1 then "" else "s")
end
local function lanesOn(lights: { any }): number
	local seen: any, n = {}, 0
	for _, light in lights do
		for _, stop in light.stops do
			n += if seen[stop] then 0 else 1
			seen[stop] = true
		end
	end
	return n
end

local NEEDS = "It needs a red and a green lamp: parts, images or guis with Red and Green in their names, or two or three alike in a row in those colors."
local OWN = "Those are Road Builder's own traffic lights: AI cars stop at them by themselves."
local PICK = "press Pick Lanes and click its lanes"
-- (what to say where nothing of `list` is in the Workspace, nil: something is; and what to add where some of it isn't)
local function elsewhere(list: { any }): (string?, string)
	local out = 0
	for _, inst in list do
		out += if inst == workspace or inst:IsDescendantOf(workspace) then 0 else 1
	end
	return if out > 0 and out == #list
		then string.format("%s in the Workspace, so no car comes by there. Put it where it belongs in the Workspace first.",
			if out == 1 then "'" .. list[1].Name .. "' isn't" else "What you've selected isn't")
		else nil,
		if out == 0 then "" elseif out == 1 then " One thing you've selected isn't in the Workspace: it was left out."
			else string.format(" %d things you've selected aren't in the Workspace: they were left out.", out)
end
-- (what to say of those of whose lamps it can't be told which belong together)
local function apartFor(mixed: { any }): string
	return string.format("%s has lamps for several directions, and Road Builder can't tell which belong together: put those of each direction in a model of their "
		.. "own, then connect it again.", if #mixed == 1 then "'" .. mixed[1].Name .. "'" else "Each of " .. #mixed .. " models (as '" .. mixed[1].Name .. "')")
end
local redraw: () -> ()

-- The connections that lights for bikes have (V1.25 tied them to lanes like any other), in models that may have some for cars in them, too (lights).
local function tiedIn(bikes: { any }, lights: { any }): { any }
	local cars: { [any]: boolean }, list = {}, {}
	for _, light in lights do
		local link = linkOf(light)
		if link then
			cars[link] = true
		end
	end
	for _, light in bikes do
		for _, link in linksIn(light.inst) do
			if not cars[link] and not table.find(list, link) then
				table.insert(list, link)
			end
		end
	end
	return list
end
local function letGo(links: { any })
	for _, link in links do
		link.Parent = nil
	end
end
-- (what to say of those that were left out, `tied` of them connected till now)
local function leftOut(bikes: { any }, tied: number): string
	local n = #bikes
	return if n == 0 then "" elseif n == 1
		then string.format(" 1 bike signal was left out%s: cars don't go by it.", if tied > 0 then " (it was connected till now)" else "")
		else string.format(" %d bike signals were left out%s: cars don't go by them.", n, if tied > 0 then string.format(" (%d connected till now)", tied) else "")
end
-- Where nothing but lights for bikes is selected: says so, as an error; or, if any are connected, lets those go, in one undo step.
local function onlyBikes(ui: any, bikes: { any })
	local one, sure = #bikes == 1, false
	for _, light in bikes do
		sure = sure or marked(light)
	end
	local text = if one then "That's a bike signal: AI cars don't go by it" else "Those are bike signals: AI cars don't go by them"
	local name = if sure then "" elseif one then " (Is it for cars after all? Then give it another name.)"
		else " (Are they for cars after all? Then give them other names.)"
	local tied = tiedIn(bikes, {})
	if #tied == 0 then
		error(text .. "." .. name, 0)
	end
	ui.record("Disconnect Bike Signals", function()
		letGo(tied)
	end)
	redraw()
	ui.setStatus(text .. (if one then ", and it isn't connected any more." else ", and they aren't connected any more.") .. name)
end

-- Connects the traffic lights among `list` (instances: any part of each) to the lanes they face; those for bikes that are connected are let go. One undo step.
function LightLinks.connect(ui: any, list: { any })
	if #list == 0 then
		error("Select a traffic light first: any part of it.", 0)
	end
	local away, others = elsewhere(list)
	local lights, own, mixed, bikes = LightLinks.find(list)
	if #lights == 0 and #bikes > 0 and #mixed == 0 then
		return onlyBikes(ui, bikes)
	elseif #lights == 0 then
		error(if away then away elseif #mixed > 0 then apartFor(mixed) elseif own then OWN
			else "There's no traffic light in what you've selected that Road Builder can read. " .. NEEDS .. " One lamp that changes its color will do, too: "
				.. "select that part.", 0)
	end
	local stops, done, left = stopsNow(), {}, 0
	for _, light in lights do
		study(light, stops)
		if #light.stops > 0 then
			table.insert(done, light)
		else
			left += 1
		end
	end
	if #done == 0 then
		error(string.format("%s a lane that ends at an intersection within %d studs. Turn it to its traffic, or %s.",
			if left == 1 then "That traffic light doesn't face" else "None of those traffic lights faces", REACH, PICK), 0)
	end
	local tied = tiedIn(bikes, lights)
	ui.record("Connect Traffic Lights", function()
		letGo(tied)
		tieAll(done, lights)
	end)
	redraw()
	ui.setStatus(string.format("Connected %s to %s: AI cars stop at %s.%s%s%s%s", counted(#done, "traffic light"), counted(lanesOn(done), "lane"),
		if #done == 1 then "it" else "them", if left > 0
			then string.format(" %d more face no lane before an intersection: select one, %s.", left, PICK) else "",
		if #mixed > 0 then " " .. apartFor(mixed) else "", leftOut(bikes, #tied) .. others, TrafficScript.old()))
end

-- Every light in the Workspace that isn't Road Builder's own nor for bikes and faces lanes; those whose lanes were picked by hand keep them; one undo step.
function LightLinks.connectAll(ui: any)
	local stops = stopsNow()
	local done, left, kept = {}, 0, 0
	local lights, mixed, bikes = lightsIn(workspace, true)
	addSingles(bikes, { workspace })
	for i = #bikes, 1, -1 do
		-- (its name says bikes, but somebody has picked its lanes: that goes)
		local link = linkOf(bikes[i])
		if link and link:GetAttribute("Hand") == true and not marked(bikes[i]) then
			table.remove(bikes, i)
			kept += 1
		end
	end
	local tied = tiedIn(bikes, lights)
	for _, light in lights do
		local link = linkOf(light)
		if link and link:GetAttribute("Hand") == true then
			kept += 1
			continue
		end
		study(trimmed(light), stops)
		if #light.stops > 0 then
			table.insert(done, light)
		else
			left += 1
		end
	end
	local hand = if kept == 0 then "" else string.format(" %s whose lanes you picked %s as before.", counted(kept, "light"), if kept == 1 then "stays" else "stay")
	if #done == 0 and #tied > 0 then
		ui.record("Disconnect Bike Signals", function()
			letGo(tied)
		end)
		redraw()
		ui.setStatus("No traffic light was connected." .. hand .. leftOut(bikes, #tied))
		return
	elseif #done == 0 then
		error(if left + kept == 0 and #mixed > 0 then apartFor(mixed)
			elseif left + kept == 0 then "There's no traffic light in the Workspace that Road Builder can tell by its name, besides its own. If there is one, "
				.. "select it (any part of it) and press Connect Selected Traffic Lights." .. leftOut(bikes, 0)
			elseif left == 0 then "There's no other traffic light to connect." .. hand
			else string.format("None of the %s here faces a lane that ends at an intersection.%s Select one and %s.", counted(left, "traffic light"), hand, PICK), 0)
	end
	ui.record("Connect Every Traffic Light", function()
		letGo(tied)
		tieAll(done, lights)
	end)
	redraw()
	ui.setStatus(string.format("Connected %s to %s: AI cars stop at %s.%s%s%s", counted(#done, "traffic light"), counted(lanesOn(done), "lane"),
		if #done == 1 then "it" else "them", if left > 0 then string.format(" %d more face no lane before an intersection.", left) else "", hand,
		if #mixed > 0 then " " .. apartFor(mixed) else "") .. leftOut(bikes, #tied) .. TrafficScript.old())
end

-- Pick Lanes: adds the lane clicked (hit: a raycast's), the one that ends at the next intersection, to the lights selected, or takes it away if they all have
-- it; of a model with several heads, to the one that faces it (or from the one that has it). One undo step.
function LightLinks.click(ui: any, hit: any)
	local list = Selection:Get()
	local away = elsewhere(list)
	local lights, own, mixed, bikes = LightLinks.find(list)
	if #lights == 0 and #bikes > 0 and #mixed == 0 then
		return onlyBikes(ui, bikes)
	elseif #lights == 0 then
		error(if away then away elseif #mixed > 0 then apartFor(mixed) elseif own then OWN
			else "Select the traffic light first (any part of it), then press Pick Lanes and click its lanes.", 0)
	end
	local stops = stopsNow()
	local folder: any = Traffic.found()
	local height = folder:GetAttribute("NodeHeight") or 0
	-- the lane it's on: that of the node it's beside, or before (none, if that's one of a way through an intersection)
	local best: any, least = nil, 12
	for _, d in folder:GetDescendants() do
		if d:GetAttribute("Id") and d.Parent then
			local frame = if d:IsA("Attachment") then d.WorldCFrame else d.CFrame
			local off = hit.Position - (frame.Position - frame.UpVector * height)
			local along = off:Dot(frame.LookVector)
			local aside = (off - frame.LookVector * along).Magnitude
			if math.abs(along) < 60 and aside < 10 and aside + 0.06 * math.abs(along) < least then
				best, least = d, aside + 0.06 * math.abs(along)
			end
		end
	end
	if best and best.Parent:GetAttribute("Turn") then
		best = nil
	end
	local stop: any, first = nil, if best then best:GetAttribute("Id") else 0
	for _, s in if best then stops else {} do
		local id = s.inst:GetAttribute("Id")
		if s.inst.Parent == best.Parent and id >= first and (stop == nil or id < stop.inst:GetAttribute("Id")) then
			stop = s
		end
	end
	if not stop then
		error("Click a lane before an intersection, where its traffic comes in.", 0)
	end
	local heads: { [any]: any } = {}
	for _, light in lights do
		local link = linkOf(light)
		study(light, stops)
		light.stops = if link then lanesOf(stops, { inst = light.inst, link = link, lamps = light.lamps, hand = link:GetAttribute("Hand") == true }) else {}
		light.has = table.find(light.stops, stop) ~= nil
		light.fits = if light.has then 2 else -light.front:Dot(stop.look)
		local best = heads[light.inst]
		heads[light.inst] = if best and best.fits >= light.fits then best else light
	end
	local all, chosen = true, {}
	for _, light in lights do
		if heads[light.inst] == light then
			table.insert(chosen, light)
			all = all and light.has
		end
	end
	lights = chosen
	local gone = 0
	ui.record("Pick Lanes", function()
		for _, light in lights do
			local at = table.find(light.stops, stop)
			if all then
				table.remove(light.stops, at)
			elseif not at then
				table.insert(light.stops, stop)
			end
			local link = linkOf(light)
			if #light.stops > 0 then
				tie(light, light.stops, true)
			elseif link then
				link.Parent = nil
				gone += 1
			end
		end
	end)
	redraw()
	local one = #lights == 1
	local whose = if one then "the light" else string.format("the %d lights", #lights)
	ui.setStatus(if gone == #lights
		then string.format("That was the last lane of %s: %s connected any more. Click a lane to connect %s again.", whose,
			if one then "it isn't" else "they aren't", if one then "it" else "them")
		else string.format("%s that lane %s %s: %s now. Click the next lane, or that one again to undo it.%s", if all then "Took" else "Gave",
			if all then "from" else "to", whose, counted(lanesOn(lights), "lane"), TrafficScript.old()))
end

-- Takes the connections of the lights among `list` away; one undo step.
function LightLinks.disconnect(ui: any, list: { any })
	local links: { any } = {}
	for _, light in (LightLinks.find(list)) do
		for _, link in linksIn(light.inst) do
			if not table.find(links, link) then
				table.insert(links, link)
			end
		end
	end
	-- (and of what isn't one any more, as its lamps are gone)
	for _, link: any in CollectionService:GetTagged(TAG) do
		for _, inst in list do
			if link.Parent and (link:IsDescendantOf(inst) or inst == link.Parent or inst:IsDescendantOf(link.Parent)) and not table.find(links, link) then
				table.insert(links, link)
			end
		end
	end
	if #links == 0 then
		error("None of what you've selected is a connected traffic light.", 0)
	end
	ui.record("Disconnect Traffic Lights", function()
		for _, link in links do
			link.Parent = nil
		end
	end)
	redraw()
	ui.setStatus(string.format("Disconnected %s: AI cars don't look at %s any more.", counted(#links, "traffic light"), if #links == 1 then "it" else "them"))
end

--------------------------------------------------------------------------------
-- Showing them
--------------------------------------------------------------------------------

-- (while they're shown: the folder they're in, in CoreGui, so in no undo step nor file, seen through everything; and what was there when they were drawn)
local lines: any, drawnFor = nil, ""
local LINES = { Color3.fromRGB(0, 230, 255), Color3.fromRGB(255, 90, 220), Color3.fromRGB(255, 200, 40), Color3.fromRGB(120, 255, 90) }

-- What the lines go by, in short: where each light is, what it's tied to, and which nodes there are.
local function thereNow(): string
	local folder: any = Traffic.found()
	local parts = { if folder then #folder:GetChildren() .. tostring(folder:GetAttribute("RoadBuilderTrafficSettings")) else "" }
	for _, light in linked() do
		table.insert(parts, tostring(frameOf(light.inst, light.lamps)) .. tostring(light.link:GetAttribute("Lanes")) .. tostring(light.hand))
	end
	return table.concat(parts, "|")
end

-- (the nodes the lines end at: laid anew, they're others; how many lights have lines, and how many are connected)
local ended: { any }, drawn, known = {}, 0, 0
local function draw()
	if lines then
		lines:Destroy()
		lines = nil
	end
	local folder: any = Instance.new("Folder")
	folder.Name, folder.Archivable = "RoadBuilderLightLines", false
	local function shape(class: string, cf: any, color: any): any
		local s: any = Instance.new(class)
		s.Adornee, s.AlwaysOnTop, s.ZIndex = workspace.Terrain, true, 1
		s.Color3, s.Transparency, s.CFrame = color, 0.1, cf
		s.Parent = folder
		return s
	end
	drawnFor = thereNow()
	ended, drawn, known = {}, 0, 0
	local ok, stops = pcall(stopsNow)
	local dots: { [any]: number } = {}
	for i, light in linked() do
		local from, color = middleOf(light.lamps), LINES[(i - 1) % #LINES + 1]
		local lanes = if ok and from then lanesOf(stops, light) else {}
		drawn, known = drawn + (if #lanes > 0 then 1 else 0), known + 1
		for _, stop in lanes do
			-- (several lights at one lane: their dots one behind the other)
			dots[stop] = (dots[stop] or 0) + 1
			local to = stop.at + Vector3.new(0, 0.6, 0) - stop.look * (2.4 * (dots[stop] - 1))
			shape("BoxHandleAdornment", CFrame.lookAt((from + to) / 2, to), color).Size = Vector3.new(0.25, 0.25, (to - from).Magnitude)
			shape("SphereHandleAdornment", CFrame.new(to), color).Radius = 1
			table.insert(ended, stop.inst)
		end
	end
	folder.Parent = game:GetService("CoreGui")
	lines = folder
end
function redraw()
	if lines then
		draw()
	end
end

local watching: any, unloads = nil, false
-- Lines from each connected light to its lanes, with a dot where each ends: on or off. They follow what's there, twice a second. Returns how many lights have
-- some (0: none is connected yet; they come once one is); an error, and nothing's shown, if those that are connected have no lanes.
function LightLinks.show(on: boolean): number
	watching = nil
	if not on then
		if lines then
			lines:Destroy()
			lines = nil
		end
		return 0
	end
	draw()
	if known > 0 and drawn == 0 then
		LightLinks.show(false)
		error("The traffic lights that are connected have no lanes now: make the traffic nodes (Traffic > AI Traffic), or connect them again.", 0)
	end
	if not unloads and PluginRef.plugin then
		unloads = true
		PluginRef.plugin.Unloading:Connect(function()
			LightLinks.show(false)
		end)
	end
	local mine = {}
	watching = mine
	task.spawn(function()
		while true do
			task.wait(0.5)
			if watching ~= mine then
				return
			end
			local ok, now = pcall(thereNow)
			local moved = ok and now ~= drawnFor
			for _, inst in ended do
				moved = moved or not inst:IsDescendantOf(workspace)
			end
			if moved then
				draw()
			end
		end
	end)
	return drawn
end

-- Whether they're shown.
function LightLinks.shown(): boolean
	return lines ~= nil
end

return LightLinks
