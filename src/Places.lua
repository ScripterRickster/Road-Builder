--[[
	Places: How one gets about in the panel (Places.new): the column of places at its left (LIST: each an icon with a short name), the list of what's in
	the one that's open (a row a page, with what it's set to), the line over a page that says where one is and leads back, and the bar at the bottom
	(Place, Build, Preview) that saves the way back to the Build page. In a panel WIDE enough the list stays beside the page; else the one gives way to
	the other. In one that isn't TALL the places are closer together, all of them still in sight. A page is what a tab was: tabs.pages has them by name,
	and tabs.show(name) opens one; tabs.show(name, part) just one section of it.
	Also What You Use, a section under More that turns pages, and whole places, off and on (Places.using; see Features).
]]

local PluginRef = require(script.Parent.PluginRef)
local AddOns = require(script.Parent.AddOns)
local BuildKinds = require(script.Parent.BuildKinds)
local Config = require(script.Parent.Config)
local Driveways = require(script.Parent.Driveways)
local Features = require(script.Parent.Features)
local RoadData = require(script.Parent.RoadData)
local Street = require(script.Parent.Street)
local TrafficCars = require(script.Parent.TrafficCars)

local plugin = PluginRef.plugin
local S = Config.S

-- (P: the places of the panel there is)
local Places: any = { P = nil }

-- how wide the panel has to be for the list to stay beside the page; the column, and the list there; the search's strip, the line, a row, the room
-- between two, and the bar; what a page has left at least, before the bar gives way
local WIDE, COLUMN, SIDE = 440, 56, 142
local TOP, LINE, ROW, GAP, BAR, LEAST = 30, 22, 22, 2, 34, 120
-- how high a panel has to be for the road from above to stand over a page as well
local LOW = 420
-- how high what gives selected things the page's settings is, over the bar; and how high a panel has to be for the bar to stay with a lesson's card there
local GIVE, ROOMY = 30, 620
-- how high a place is in the column; from how high on its icon is the large one, and the least (docked under the Explorer, the panel's some 370 px high: all of
-- them are to be in sight there); how high a panel has to be for the bar to go on under the column: lower, it stands beside it; and what's kept clear under the
-- column: a status of three lines, the bar and what gives selected things the page's settings where they're under it, a lesson's card
local ICON, LARGE, SMALLEST, TALL = 44, 38, 30, 560
local STATUS, UNDER, CARD = 54, 65, 140
local OPEN, SHUT = "\u{25BC}", "\u{25B6}"

--------------------------------------------------------------------------------
-- What's where
--------------------------------------------------------------------------------

-- What a page is set to, for its row: that, and whether it stands out.
local function sides(left: string, right: string, middle: string?): () -> (string, boolean)
	return function(): (string, boolean)
		local list = {}
		for _, one in { { left, "Left" }, { right, "Right" }, { middle or "", "Median" } } do
			if S[one[1]] == true then
				table.insert(list, one[2])
			end
		end
		return if #list > 0 then table.concat(list, ", ") else "Off", #list > 0
	end
end
local function some(...: any): () -> (string, boolean)
	local all = { ... }
	return function(): (string, boolean)
		local list = {}
		for _, one in all do
			for k = 2, #one do
				local v = S[one[k]]
				if v and v ~= "None" and not table.find(list, one[1]) then
					table.insert(list, one[1])
				end
			end
		end
		return if #list > 0 then table.concat(list, ", ") else "Off", #list > 0
	end
end
local function says(key: string, format: string?): () -> (string, boolean)
	return function(): (string, boolean)
		local v = S[key]
		return if type(v) == "boolean" then (if v then "On" else "Off") else string.format(format or "%s", tostring(v)), v == true
	end
end

-- The places, in the column's order: name; pages: each { its name, shown (what it's called here, if that's something else), value (see above), part (a
-- section of it that has a row of its own), open (its sections listed under it from the start), own (what it's about is placed there: the bar has that),
-- parts (its sections are listed under it, though the place's others' aren't), pick (a part's row that opens all of its page, with a setting picked there:
-- { its key, what }), bar (the buttons of the page the bar has instead of Place and Build: each { how it begins, what the bar calls it }) };
-- parts: each page's sections are listed under it; flat: those alone (in the order of `flat`, then the rest), and the whole page last; first: its first
-- page opens at once, the others listed under that; often: what's changed most, { page, its label (how that begins), whether its page's row says the
-- same }: those rows themselves stand over the list while it's there (see near). A page that's in none is under More.
Places.LIST = {
	{
		name = "Build", first = true,
		pages = { { "Build" }, { "Templates" }, { "Import City", value = function(): (string, boolean)
			return "from a map", false
		end } },
	},
	{
		name = "Road", often = { { "Road", "Width", true }, { "Markings", "Lanes Per Direction" } },
		pages = {
			{ "Road", shown = "Size And Surface", value = says("Width", "%s wide") }, { "Markings", value = says("CenterLine") },
			{ "Median", value = says("MedianType") }, { "Barriers", value = sides("LeftBarrier", "RightBarrier", "MedianBarrier") },
			{ "Sidewalks", value = sides("LeftSidewalk", "RightSidewalk") }, { "Sidewalks", part = "Driveways" },
			{ "Bike Lanes", value = sides("LeftBikeLane", "RightBikeLane") }, { "Parking", value = sides("LeftParking", "RightParking") },
			{ "Transit / HOV", value = some({ "Transit", "LeftTransitLane", "RightTransitLane" }, { "HOV", "LeftHOVLane", "RightHOVLane" }) },
			{ "Emergency", shown = "Emergency Lanes", value = sides("LeftShoulder", "RightShoulder") },
			{ "Street Features", own = true, parts = true, value = some({ "Manholes", "Manholes" }, { "Drains", "StormDrains" }) },
			{ "Road", part = "Banked Curves", value = says("BankedCurves") }, { "Road", part = "Your Own Road Model" }, { "Road", part = "Model Template" },
		},
	},
	{
		name = "Junctions", parts = true,
		pages = { { "Intersections", value = says("AutoIntersections"), open = true }, { "Roundabouts" }, { "Ramps" } },
	},
	{
		name = "Bridges", parts = true, often = { { "Bridges", "Bridge Type", true } },
		pages = { { "Bridges", value = says("BridgeType"), open = true }, { "Platform", value = says("Platform") } },
	},
	{ name = "Tunnels", parts = true, often = { { "Tunnels", "Tunnel Type", true } }, pages = { { "Tunnels", value = says("TunnelType"), open = true } } },
	{
		name = "Rail", parts = true,
		pages = {
			{ "Rails", value = says("TrackBed") }, { "Level Crossings", value = says("LevelCrossings") },
			{ "Wires / Signals", value = some({ "Wires", "OverheadWires" }, { "Signals", "RailSignals" }, { "Stops", "BufferStops" }) },
			{ "Trams", value = says("TramTracks") }, { "Stations / Stops" },
			{ "AI Trains", bar = { { "^Run Trains", "Run Trains" }, { "^Update Trains Script", "Update Trains Script" } } },
		},
	},
	{
		name = "Lights", parts = true, often = { { "Traffic Lights", "Light Models" } },
		pages = {
			{ "Traffic Lights", open = true, own = true }, { "Road Signs", open = true, own = true },
			{ "Road Signs", part = "Speed Camera", shown = "Speed Cameras", pick = { "SignKind", "Speed Camera" } },
			{ "AI Cars", part = "Other Traffic Lights" }, { "AI Cars", part = "Signs Of Your Own" },
		},
	},
	{
		name = "Traffic", parts = true, often = { { "AI Traffic", "Cars At Once", true }, { "AI Traffic", "Speed Limit" } },
		pages = {
			{
				"AI Traffic", value = says("TrafficCars", "%s cars"), open = true,
				bar = { { "^Make Traffic Nodes On All Roads", "Make Traffic Nodes" }, { "^Add Traffic Script", "Add Traffic Script" } },
			},
			{ "AI Cars", open = true, bar = { { "^Update Traffic Script", "Update Traffic Script" } } },
		},
	},
	{ name = "Land", parts = true, pages = { { "Terrain", open = true } } },
	{
		name = "More", flat = { "What You Use", "Presets", "Part, Union Or Mesh", "Advanced Settings", "Descriptions", "Preview Windows", "Output Window", "Updates" },
		pages = { { "Advanced", shown = "All Of These" } },
	},
}
-- What a section is called in a list, where its title says too little there, or too much (by its page and that).
local CALLED = {
	["Traffic Lights/Traffic Lights"] = "Place And Look", ["Road Signs/Road Signs"] = "Place Signs", ["Intersections/Intersections"] = "Where Roads Join",
	["Intersections/Stop Lines & Crosswalks"] = "Lines & Crosswalks",
	["Advanced/Advanced Settings"] = "Path And Fine Tuning", ["Bridges/Bridges"] = "Type And Where", ["Tunnels/Tunnels"] = "Type And Where",
	["AI Traffic/Selected Roads"] = "Own Names And Speeds", ["AI Cars/Selected Roads"] = "Busy And Quiet Roads",
	["Rails/Rails"] = "Rail Shape", ["Level Crossings/Level Crossings"] = "Crossing Surface",
}

-- (what Build can be set to that's of a page: see P.bar)
local ROADS = { "Road", "Ramp", "Roundabout", "Bridge", "Tunnel" }
local KINDS: { [string]: { string } } = {}
for _, t in Features.LIST do
	KINDS[t.name] = t.kinds
end
local BY: any, OF: any, OWN: any, PAGE: any = {}, {}, {}, {}
for _, place in Places.LIST do
	BY[place.name] = place
	for _, page in place.pages do
		OF[page[1]] = if page.part then OF[page[1]] else place.name
		OWN[page[1]] = OWN[page[1]] or page.own
		PAGE[page[1]] = if page.part then PAGE[page[1]] else page
	end
end
-- The place a page is in.
local function of(name: string): string
	return OF[name] or "More"
end
Places.of = of

-- What's selected in Studio, by the plugin's models it's in, by what those say of themselves (all the roads there are aren't read for it: in a large place
-- that takes its time): { model, raw (what's kept with a road or a track), add (what's laid along one), inner (the driveway, or part of what's placed along
-- a road, picked in it), whole (it's picked itself) }; or { car }: a model of something else. (Of many parts of one, that's said once: hundreds may be picked.)
-- (known: what a text was found to say, kept by its model till that's another text: see has)
local texts: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
local function picked(): { any }
	local list, met: { [any]: any } = {}, {}
	for _, o in game:GetService("Selection"):Get() do
		local m: any, inner: any = o, nil
		while m and m ~= workspace and not (m:IsA("Model") and (m:GetAttribute(RoadData.ID_ATTR) or m:GetAttribute(AddOns.ATTR))) do
			inner = inner or (if m:GetAttribute(Driveways.ATTR) or m:GetAttribute(Street.ATTR) then m else nil)
			m = m.Parent
		end
		if m and m ~= workspace then
			local had = met[m] or {}
			met[m] = had
			if o ~= m and had[inner or m] then
				continue
			end
			had[inner or m] = true
			local add = m:GetAttribute(AddOns.ATTR) ~= nil
			local raw = if add then "" else tostring(m:GetAttribute(RoadData.DATA_ATTR))
			local text = texts[m]
			if not text or text.raw ~= raw then
				text = { raw = raw, known = {} }
				texts[m] = text
			end
			table.insert(list, { model = m, inner = inner, whole = o == m, add = add, raw = raw, known = text.known })
		elseif o:IsA("Model") then
			table.insert(list, { car = o })
		end
	end
	return list
end
-- How many different ones there are (each(one of picked): what it is, by anything of its own; nil: none).
local function tally(list: { any }, each: (any) -> any): number
	local seen, n = {}, 0
	for _, one in list do
		local key = each(one)
		if key ~= nil and not seen[key] then
			seen[key] = true
			n += 1
		end
	end
	return n
end
-- (looked for once in each text: they're long, and hundreds of roads may be picked)
local function has(one: any, mark: string): boolean
	if one.raw == nil then
		return false
	elseif one.known[mark] == nil then
		one.known[mark] = string.find(one.raw, mark, 1, true) ~= nil
	end
	return one.known[mark]
end
local function ways(list: { any }, track: boolean): number
	return tally(list, function(one: any): any
		local is = one.model and not one.add and has(one, '"track":true') == track and not has(one, '"ramp":{') and not has(one, '"roundabout":true')
		return if is then one.model else nil
	end)
end
local function addOn(kind: string, name: string): any
	return function(list: { any }): (number, string)
		return tally(list, function(one: any): any
			local rec = if one.add then AddOns.read(one.model) else nil
			return if rec and rec.kind == kind then one.model else nil
		end), name
	end
end
-- (those of a road picked in it, by attr; or all it has, by what's kept with it, where the road itself is)
local function along(attr: string, key: string, name: string): any
	return function(list: { any }): (number, string)
		local more = 0
		local n = tally(list, function(one: any): any
			if one.whole and has(one, '"' .. key .. '":') then
				local rec: any = RoadData.readRoad(one.model)
				more += if rec and rec[key] then #rec[key] else 0
			end
			local index = if one.inner then one.inner:GetAttribute(attr) else nil
			return if index then tostring(one.model:GetAttribute(RoadData.ID_ATTR)) .. index else nil
		end)
		return n + more, name
	end
end
-- How many of what's selected (see picked) a button takes that ends in "To Selected <these>", and what one of them is called. both: the page's roads may be
-- tracks too.
local TAKES: { [string]: any } = {
	Roads = function(list: { any }, both: boolean?): (number, string)
		local roads, rails = ways(list, false), if both then ways(list, true) else 0
		return roads + rails, if roads == 0 and rails > 0 then "Track" else "Road"
	end,
	Tracks = function(list: { any }): (number, string)
		return ways(list, true), "Track"
	end,
	Lights = addOn("light", "Light"), Signs = addOn("sign", "Sign"), Stops = addOn("stop", "Stop"), ["Tram Lines"] = addOn("tram", "Tram Line"),
	Driveways = along(Driveways.ATTR, "driveways", "Driveway"), ["Street Features"] = along(Street.ATTR, "street", "Street Feature"),
	Ramps = function(list: { any }): (number, string)
		return tally(list, function(one: any): any
			return if has(one, '"ramp":{') then one.model else nil
		end), "Ramp"
	end,
	-- (nothing this plugin built)
	["Car Models"] = function(list: { any }): (number, string)
		return tally(list, function(one: any): any
			return if one.car and pcall(TrafficCars.refuse, one.car) and one.car:FindFirstChildWhichIsA("BasePart", true) then one.car else nil
		end), "Car Model"
	end,
}
local BOTH = { Bridges = true, Tunnels = true, Terrain = true, Advanced = true }

--------------------------------------------------------------------------------
-- The icons
--------------------------------------------------------------------------------

-- Each drawn with frames in a box 24 wide and 20 high: { x, y, width, height, how }: how: nothing: a bar; "o": round; "r": its corners rounded; "O": just its
-- outline, rounded; a number: turned that many degrees about its middle. (All but those in whole pixels: an offset has no others.) SMALL: those for a low
-- panel, in a box 19 wide and 16 high: here the ones that don't come out even just made smaller, as the rest are below.
local ICONS: { [string]: { { any } } } = {
	Build = { { 2.4, 9.2, 12, 2, -51 }, { 10.8, 7.6, 10.6, 2, 41 }, { 1, 12, 6, 6, "o" }, { 9, 2, 6, 6, "o" }, { 17, 9, 6, 6, "o" } },
	Road = { { 4, 1, 2, 18 }, { 18, 1, 2, 18 }, { 11, 1, 2, 4 }, { 11, 8, 2, 4 }, { 11, 15, 2, 4 } },
	Junctions = {
		{ 2, 1, 6, 5 }, { 16, 1, 6, 5 }, { 2, 14, 6, 5 }, { 16, 14, 6, 5 }, { 11, 1, 2, 4 }, { 11, 15, 2, 4 }, { 2, 9, 4, 2 }, { 18, 9, 4, 2 },
	},
	-- (its arch: see below)
	Bridges = { { 0, 13, 24, 2 }, { 2, 15, 3, 4 }, { 19, 15, 3, 4 }, { 7, 7, 1, 6 }, { 11, 5, 2, 8 }, { 16, 7, 1, 6 } },
	-- (its mouth, a road leading in; its arch: see below)
	Tunnels = { { 2, 10, 2, 7 }, { 20, 10, 2, 7 }, { 0, 17, 4, 2 }, { 20, 17, 4, 2 }, { 11, 9, 2, 3 }, { 11, 14, 2, 5 } },
	Rail = { { 7, 1, 2, 18 }, { 15, 1, 2, 18 }, { 4, 3, 16, 2 }, { 4, 7, 16, 2 }, { 4, 11, 16, 2 }, { 4, 15, 16, 2 } },
	Lights = { { 8, 2, 8, 16, "O" }, { 10, 3, 4, 4, "o" }, { 10, 8, 4, 4, "o" }, { 10, 13, 4, 4, "o" } },
	Traffic = { { 1, 8, 22, 7, "r" }, { 6, 3, 11, 7, "r" }, { 4, 12, 6, 6, "o" }, { 14, 12, 6, 6, "o" } },
	Land = {
		{ 8, 3, 2, 2 }, { 7, 5, 4, 2 }, { 6, 7, 6, 2 }, { 5, 9, 8, 2 }, { 4, 11, 10, 2 }, { 3, 13, 12, 2 }, { 2, 15, 14, 2 }, { 18, 9, 2, 2 }, { 17, 11, 4, 2 },
		{ 16, 13, 6, 2 }, { 17, 15, 6, 2 },
	},
	More = { { 3, 8, 4, 4, "o" }, { 10, 8, 4, 4, "o" }, { 17, 8, 4, 4, "o" } },
}
local SMALL: { [string]: { { any } } } = {
	Road = { { 3, 1, 2, 15 }, { 15, 1, 2, 15 }, { 9, 1, 2, 3 }, { 9, 7, 2, 3 }, { 9, 13, 2, 3 } },
	Rail = { { 5, 1, 2, 15 }, { 12, 1, 2, 15 }, { 3, 3, 13, 1 }, { 3, 6, 13, 1 }, { 3, 9, 13, 1 }, { 3, 12, 13, 1 } },
	Lights = { { 6, 1, 7, 14, "O" }, { 8, 2, 3, 3, "o" }, { 8, 6, 3, 3, "o" }, { 8, 10, 3, 3, "o" } },
	Land = {
		{ 6, 2, 1, 2 }, { 5, 4, 3, 2 }, { 4, 6, 5, 2 }, { 3, 8, 7, 2 }, { 2, 10, 9, 2 }, { 1, 12, 11, 2 }, { 15, 8, 1, 2 }, { 14, 10, 3, 2 }, { 13, 12, 5, 2 },
	},
}
do
	-- (a curve, of short bars turned along it; at(t): where it is, from 0 at one end to 1 at the other)
	local function curve(icon: string, at: (number) -> (number, number))
		for k = 1, 8 do
			local x, y = at((k - 1) / 8)
			local u, v = at(k / 8)
			local long = math.sqrt((u - x) ^ 2 + (v - y) ^ 2) + 0.8
			table.insert(ICONS[icon], { (x + u - long) / 2, (y + v) / 2 - 1, long, 2, math.deg(math.atan2(v - y, u - x)) })
		end
	end
	-- (from one end of the deck to the other, over its middle)
	curve("Bridges", function(t: number): (number, number)
		local u = 1 - t
		return 2.6 * u ^ 3 + 15 * u ^ 2 * t + 57 * u * t ^ 2 + 21.4 * t ^ 3, 12.6 * u ^ 3 + 3.6 * u ^ 2 * t + 3.6 * u * t ^ 2 + 12.6 * t ^ 3
	end)
	-- (from one wall to the other, over the road)
	curve("Tunnels", function(t: number): (number, number)
		return 12 - 9 * math.cos(math.pi * t), 10.5 - 8.5 * math.sin(math.pi * t)
	end)
	for name, icon in ICONS do
		local small: { { any } } = {}
		for i, one in icon do
			local turned = type(one[5]) == "number"
			local function whole(v: number): number
				return if turned then v else math.round(v)
			end
			local w, h = math.max(whole(0.8 * one[3]), 1), math.max(whole(0.8 * one[4]), 1)
			small[i] = { whole(0.8 * (one[1] + one[3] / 2) - w / 2), whole(0.8 * (one[2] + one[4] / 2) - h / 2), w, h, one[5] }
		end
		SMALL[name] = SMALL[name] or small
	end
end
-- Draws an icon (one of ICONS or SMALL, `wide` wide) on parent, its middle over that of a button COLUMN wide, in a frame of its own, from its top edge on.
-- Returns that frame; what's to be colored is put in inks: { instance, property }.
local function draw(icon: { { any } }, wide: number, parent: any, inks: { any }): any
	local all = Instance.new("Frame")
	all.Name, all.BackgroundTransparency, all.BorderSizePixel = "Icon", 1, 0
	all.Size = UDim2.fromOffset(COLUMN, ICON)
	all.Parent = parent
	for _, one in icon do
		local f, how = Instance.new("Frame"), one[5]
		f.Name = "Icon"
		f.BorderSizePixel = 0
		local x, y = math.floor((COLUMN - wide) / 2) + one[1], one[2]
		f.Position, f.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(one[3], one[4])
		if type(how) == "number" then
			-- (turned about its middle, so placed by that; in parts of that frame's size, which may be parts of a pixel)
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.Position = UDim2.fromScale((x + one[3] / 2) / COLUMN, (y + one[4] / 2) / ICON)
			f.Size = UDim2.fromScale(one[3] / COLUMN, one[4] / ICON)
			f.Rotation = how
		elseif how then
			local round = Instance.new("UICorner")
			round.CornerRadius = if how == "o" then UDim.new(0.5, 0) else UDim.new(0, if how == "O" then 3 else 2)
			round.Parent = f
		end
		if how == "O" then
			f.BackgroundTransparency = 1
			local line = Instance.new("UIStroke")
			line.Thickness = if wide < 24 then 1.2 else 1.5
			line.Parent = f
			table.insert(inks, { line, "Color" })
		else
			table.insert(inks, { f, "BackgroundColor3" })
		end
		f.Parent = all
	end
	return all
end

--------------------------------------------------------------------------------
-- The panel's places
--------------------------------------------------------------------------------

-- ui: the panel's widget, tabs (names, pages, footer, folds, closeList, fresh, tutorial, find), scroll (the pages' frame), theme and newLabel; opened(name): what
-- else is to be done as a page opens. Gives tabs: buttons (each page's row in the lists; Visible: whether the page is there now), show, lay, paint, more,
-- whole, way, sight. Returns: button and main (the panel's buttons, for the bar), bar, mark.
function Places.new(ui: any): any
	local widget, tabs, scroll, theme, newLabel = ui.widget, ui.tabs, ui.scroll, ui.theme, ui.newLabel
	local footer = tabs.footer
	local Selection = game:GetService("Selection")
	local TextService = game:GetService("TextService")
	local C = Enum.StudioStyleGuideColor
	-- at: the place that's open; wide: the list stays beside the page; finding: what's found stands in their place; last: the page and part last open in
	-- each place; rows: of every place ({ button, place, page, part, value, arrow, says }); icons: { button, inks, large, small, label, count }; from: what was searched for,
	-- where the page was opened from that; aside: what of the open page is set aside, for one part of it alone; known: how many sections have rows
	local P: any = {
		at = tabs.names[1], wide = false, finding = false, last = {}, rows = {}, icons = {}, from = nil, aside = nil, order = {}, known = 0, acts = {},
		main = nil, strip = nil, often = {},
	}
	Places.P = P

	local function color(what: any): any
		return settings().Studio.Theme:GetColor(what)
	end
	-- (each text measured once: it's asked for again with every layout)
	local widths: { [any]: { [string]: number } } = {}
	local function long(text: string, size: number, font: any): number
		local known = widths[font] or {}
		widths[font] = known
		local key = size .. text
		local wide = known[key]
		if not wide then
			wide = math.ceil(TextService:GetTextSize(text, size, font, Vector2.new(1000, 100)).X)
			known[key] = wide
		end
		return wide
	end
	local function frame(class: string, name: string, back: any): any
		local f = Instance.new(class)
		f.Name = name
		f.BorderSizePixel = 0
		if class == "ScrollingFrame" then
			f.ScrollBarThickness = 6
			f.ScrollingDirection = Enum.ScrollingDirection.Y
			f.CanvasSize = UDim2.new()
		end
		theme(f, "BackgroundColor3", back)
		f.Parent = widget
		return f
	end
	local column = frame("Frame", "Column", C.InputFieldBackground)
	local icons = frame("ScrollingFrame", "Icons", C.InputFieldBackground)
	icons.ScrollBarThickness = 2
	icons.Parent = column
	local list = frame("ScrollingFrame", "Tabs", C.MainBackground)
	local line = frame("Frame", "Line", C.MainBackground)
	local bar = frame("Frame", "Bar", C.CategoryItem)
	local help = Instance.new("TextButton")
	local top = frame("Frame", "Above", C.MainBackground)
	bar.BorderSizePixel, column.BorderSizePixel = 1, 1
	theme(bar, "BorderColor3", C.Border)
	theme(column, "BorderColor3", C.Border)

	-- Whether a page is there to be opened; and the first row there is in a place.
	local function there(name: string?): boolean
		return name ~= nil and tabs.buttons[name] ~= nil and tabs.buttons[name].Visible
	end
	local function firstOf(place: string): any
		for _, r in P.rows do
			if r.place == place and there(r.page) and r.button.Visible then
				return r
			end
		end
		return nil
	end
	-- (a page whose sections are folded away counts for more than one: its list is where they're unfolded again)
	local function several(place: string): boolean
		local n = 0
		for _, r in P.rows do
			n += if r.place == place and there(r.page) and r.button.Visible then (if r.arrow and not r.open then 2 else 1) else 0
		end
		return n > 1
	end

	--------------------------------------------------------------------------------
	-- A page, and one part of it
	--------------------------------------------------------------------------------

	-- All of the open page again, where just a part of it was there (inst: only if that's in what was set aside).
	function tabs.whole(inst: any)
		local aside = P.aside
		if not aside or (inst and not inst:IsDescendantOf(aside)) then
			return
		end
		-- (all in the order they were in: what reads a page goes by that)
		for _, c in P.order do
			if c.Parent == aside or c.Parent == aside.Parent then
				c.Parent = nil
				c.Parent = aside.Parent
			end
		end
		aside:Destroy()
		P.aside, tabs.part = nil, nil
		if inst then
			P.settle()
		end
	end
	-- Only the section titled `part` of a page: the rest set aside in a frame of the page itself, hidden, so that whatever shows or hides those goes on as ever.
	local function alone(name: string, part: string)
		local page, keep = tabs.pages[name], {}
		for _, s in tabs.folds.list do
			if s.tab == name and not s.group and (s.title == part or (part == "Driveways" and string.find(s.title, "Driveway", 1, true))) then
				keep[s.frame] = true
				tabs.folds.unfold(s)
			end
		end
		if next(keep) == nil then
			return
		end
		local aside = Instance.new("Frame")
		aside.Name, aside.Visible = "Aside", false
		P.order = page:GetChildren()
		for _, c in P.order do
			if c:IsA("GuiObject") and not keep[c] then
				c.Parent = aside
			end
		end
		aside.Parent = page
		P.aside, tabs.part = aside, part
	end

	-- Opens a page from its top (the first there is, if that's hidden or unknown), all of it or one part, and remembers it for next time.
	function tabs.show(name: string, part: string?)
		if not there(name) then
			name, part = tabs.names[1], nil
		end
		-- (a dropdown left open on the page going out of sight closes: see pickers.list)
		if tabs.closeList then
			tabs.closeList()
		end
		P.away()
		tabs.whole()
		P.from = nil
		-- (a part listed in another place than its page: there one stays)
		local listed = P.at
		if part == nil or not P.row(name, part, listed) then
			listed = of(name)
		end
		tabs.current, P.at, P.last[listed] = name, listed, { name, part }
		for n, page in tabs.pages do
			page.Visible = n == name
		end
		if part then
			alone(name, part)
		end
		if tabs.fresh then
			-- (in sight from here on, for what's shown only while its page is, as a route in the viewport; but the bar: that's done below, once it's all laid out)
			scroll.Visible, P.due = not P.finding, true
			tabs.fresh()
		end
		scroll.CanvasPosition = Vector2.new(0, 0)
		P.settle()
		plugin:SetSetting("RoadBuilder_PanelTab", name)
		ui.opened(name)
	end
	-- Opens a place: its list; or, where that stays beside it, or there's just one thing in it, the page last open there.
	function P.go(place: string)
		if tabs.find then
			tabs.find.close()
		end
		P.from = nil
		P.away()
		local first, last = firstOf(place), P.last[place]
		if P.wide or BY[place].first or not several(place) then
			if P.wide and last and there(last[1]) then
				tabs.show(last[1], last[2])
			elseif first then
				P.at = place
				tabs.show(first.page, first.part)
			end
			return
		end
		if tabs.closeList then
			tabs.closeList()
		end
		tabs.whole()
		P.at, tabs.current = place, nil
		for _, page in tabs.pages do
			page.Visible = false
		end
		list.CanvasPosition = Vector2.new(0, 0)
		P.settle()
	end

	--------------------------------------------------------------------------------
	-- The column
	--------------------------------------------------------------------------------

	for _, place in Places.LIST do
		local b = Instance.new("TextButton")
		b.Name, b.Text = place.name, ""
		b.AutoButtonColor = false
		b.BorderSizePixel = 0
		b.Size = UDim2.new(1, 0, 0, ICON)
		local l = newLabel(place.name)
		l.Font, l.TextSize = Enum.Font.SourceSansSemibold, 13
		l.TextWrapped, l.TextXAlignment = false, Enum.TextXAlignment.Center
		l.Position, l.Size = UDim2.fromOffset(0, 27), UDim2.new(1, 0, 0, 14)
		l.Parent = b
		-- (how many were found there; on More, how many pages are off)
		local n = newLabel("", true)
		n.Name, n.Visible = "Count", false
		n.TextSize, n.TextWrapped, n.TextXAlignment = 12, false, Enum.TextXAlignment.Center
		n.BackgroundTransparency, n.BorderSizePixel = 0, 0
		n.AnchorPoint, n.Position = Vector2.new(1, 0), UDim2.new(1, -3, 0, 3)
		n.ZIndex = 2
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = n
		n.Parent = b
		b.MouseButton1Click:Connect(function()
			P.go(place.name)
		end)
		b.Parent = if place.name == "More" then column else icons
		local inks = {}
		local large, small = draw(ICONS[place.name], 24, b, inks), draw(SMALL[place.name], 19, b, inks)
		P.icons[place.name] = { button = b, inks = inks, large = large, small = small, label = l, count = n }
	end
	-- Opened from what was found for a text: the line over the page leads back to that.
	function P.back(text: string)
		P.from = text
		P.settle()
	end
	local function count(place: string, n: number?, soft: boolean?)
		local label = P.icons[place].count
		label.Visible = n ~= nil and n > 0
		label.Text = tostring(n or "")
		label.Size = UDim2.fromOffset(math.max(long(label.Text, 12, Enum.Font.SourceSansBold) + 7, 14), 13)
		label.BackgroundColor3 = color(if soft then C.DimmedText else C.LinkText)
		label.TextColor3 = color(C.InputFieldBackground)
	end
	-- How many of what's found is in each place (nil: nothing's being looked for).
	function P.mark(counts: { [string]: number }?)
		for _, place in Places.LIST do
			if counts then
				count(place.name, counts[place.name])
			elseif place.name == "More" then
				count("More", Features.count(), true)
			else
				count(place.name, nil)
			end
		end
	end
	-- Which places there are now, and on More how many pages are off.
	function tabs.more()
		for _, place in Places.LIST do
			local any = false
			for _, page in place.pages do
				any = any or (there(page[1]) and not page.part)
			end
			P.icons[place.name].button.Visible = any
		end
		P.mark(nil)
		if tabs.current == nil and not P.icons[P.at].button.Visible then
			tabs.show(tabs.names[1])
		end
	end

	--------------------------------------------------------------------------------
	-- What a narrow page needs
	--------------------------------------------------------------------------------

	-- What's set with a row's control: as wide as what it says needs, where that's more than its half of the row (a narrow page), its label giving way to a
	-- second line. controls: by page; each fitted as its page opens, and as what it says changes meanwhile.
	-- (wider: those that are now; one that lies elsewhere in its row than a control does is left alone)
	local controls: { [any]: { any } }, wider: { [any]: boolean } = {}, {}
	local function fit(c: any)
		local label = c.Parent and c.Parent:FindFirstChildOfClass("TextLabel")
		local across = scroll.Size.X.Offset + widget.AbsoluteSize.X - 22
		if not label or across < 100 or not (wider[c] or math.abs(c.Position.X.Scale - 0.55) < 0.001) then
			return
		end
		local need = long(c.Text, 14, Enum.Font.SourceSans) + (if c:FindFirstChild("Arrow") then 30 else 12)
		local wide = math.min(math.ceil(need), math.floor(across * 0.68))
		if wide > across * 0.45 then
			c.Position, c.Size = UDim2.new(1, -wide, 0, 0), UDim2.fromOffset(wide, c.Size.Y.Offset)
			label.Size = UDim2.new(1, -wide - 6, 0, 22)
			wider[c] = true
		elseif wider[c] then
			wider[c] = nil
			c.Position, c.Size = UDim2.fromScale(0.55, 0), UDim2.new(0.45, 0, 0, c.Size.Y.Offset)
			label.Size = UDim2.new(0.55, -6, 0, 22)
		end
	end
	-- A page's button, high enough for all it says: a size or two smaller where that's enough, else in two lines.
	local function fitButton(b: any)
		local across = scroll.Size.X.Offset + widget.AbsoluteSize.X - 22
		if across < 100 or b.Size.X.Scale ~= 1 or (b.Size.Y.Offset ~= 28 and b.Size.Y.Offset ~= 42) then
			return
		end
		local size = 15
		while size > 12 and long(b.Text, size, b.Font) > across - 10 do
			size -= 1
		end
		b.TextSize, b.TextWrapped = if size > 12 then size else 14, size == 12
		b.Size = UDim2.new(1, 0, 0, if size > 12 then 28 else 42)
	end

	-- (either of those again as what it says changes: listened for from the first time on that its page is open. Most pages never are)
	local watched: { [any]: boolean } = {}
	local function follow(page: any, inst: any, fits: (any) -> ())
		inst:GetPropertyChangedSignal("Text"):Connect(function()
			if page.Visible then
				fits(inst)
			end
		end)
	end

	--------------------------------------------------------------------------------
	-- The lists
	--------------------------------------------------------------------------------

	local inside: { [string]: any } = {}
	for _, place in Places.LIST do
		local f = Instance.new("Frame")
		f.Name = place.name .. "List"
		f.BackgroundTransparency = 1
		f.Visible = false
		f.Parent = list
		inside[place.name] = f
	end
	-- how: 0: a page; 1: a page with its sections under it; 2: one of those
	local function rowFor(place: string, page: string, part: string?, text: string, how: number, value: any): any
		local b = Instance.new("TextButton")
		b.Name = if part then page .. ">" .. part else page
		b.Text = text
		b.Font = if how == 1 and BY[place].parts then Enum.Font.SourceSansSemibold else Enum.Font.SourceSans
		b.TextSize = 14
		b.TextXAlignment, b.TextTruncate = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd
		b.BorderSizePixel = 0
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0, if how == 0 then 7 else 20), UDim.new(0, 16)
		pad.Parent = b
		local v = newLabel("")
		v.Name = "Value"
		v.TextWrapped, v.TextTruncate, v.TextXAlignment = false, Enum.TextTruncate.AtEnd, Enum.TextXAlignment.Right
		v.TextSize = 13
		v.Parent = b
		local go = newLabel("\u{203A}")
		go.Name = "Go"
		go.TextXAlignment, go.TextWrapped = Enum.TextXAlignment.Right, false
		go.Position, go.Size = UDim2.fromScale(1, 0), UDim2.new(0, 9, 1, 0)
		theme(go, "TextColor3", C.SubText)
		go.Parent = b
		local r: any = { button = b, pad = pad, place = place, page = page, part = part, how = how, value = v, go = go, says = value, open = nil, arrow = nil, section = nil }
		b.MouseButton1Click:Connect(function()
			P.from = nil
			if r.pick then
				Config.recover()
				S[r.pick[1]] = r.pick[2]
				Config.save()
				tabs.refreshField[r.pick[1]]()
			end
			tabs.show(page, if r.pick then nil else part)
		end)
		b.Parent = inside[place]
		return r
	end
	for i, place in Places.LIST do
		for _, page in place.pages do
			local name: string = page[1]
			if tabs.pages[name] and not place.flat then
				local r = rowFor(place.name, name, page.part, page.shown or page.part or name, if (place.parts or page.parts) and not page.part then 1 else 0, page.value)
				r.pick = page.pick
				if not page.part then
					tabs.buttons[name] = r.button
					r.open = page.open == true
				end
				table.insert(P.rows, r)
			end
		end
		-- (and at the end what there's no place for)
		for _, name in if i == #Places.LIST then tabs.names else {} do
			if not tabs.buttons[name] then
				local r = rowFor("More", name, nil, if name == "Advanced" then "All Of These" else name, 0, nil)
				tabs.buttons[name] = r.button
				table.insert(P.rows, r)
			end
		end
	end
	function P.row(page: string, part: string?, place: string?): any
		for _, r in P.rows do
			if r.page == page and r.part == part and (place == nil or r.place == place) then
				return r
			end
		end
		return nil
	end
	-- (the arrow of a page with sections under it: lists them, or not)
	local function arrowFor(r: any)
		local a = Instance.new("TextButton")
		a.Name = "Fold"
		a.BackgroundTransparency = 1
		a.Font, a.TextSize = Enum.Font.SourceSans, 10
		a.Position, a.Size = UDim2.fromOffset(-20, 0), UDim2.new(0, 20, 1, 0)
		theme(a, "TextColor3", C.MainText)
		a.MouseButton1Click:Connect(function()
			r.open = not r.open
			P.settle()
		end)
		a.Parent = r.button
		r.arrow = a
	end
	-- Rows for the sections there are by now (laid out since the last time).
	local function sections()
		if #tabs.folds.list == P.known then
			return
		end
		P.known = #tabs.folds.list
		for _, s in tabs.folds.list do
			local place = BY[of(s.tab)]
			local has = s.group or string.find(s.title, "^Built ") or string.find(s.title, "^Placed ") or P.row(s.tab, s.title)
			local page = PAGE[s.tab]
			if has or not (place.parts or place.flat or (page and page.parts)) then
				continue
			end
			local at = table.find(P.rows, P.row(s.tab, nil))
			if not at then
				continue
			end
			local text = CALLED[s.tab .. "/" .. s.title] or (if string.find(s.title, " Templates$") then "Templates" else s.title)
			local r = rowFor(place.name, s.tab, s.title, text, if place.flat then 0 else 2, function(): (string, boolean)
				if s.title == "What You Use" then
					local n = Features.count()
					return if n > 0 then n .. " off" else "", false
				end
				-- (what its first row is set to, if that's a switch or a choice)
				local f = P.lead(s.body)
				local c = if f then f:FindFirstChildOfClass("TextButton") else nil
				local set = if c then string.match(c.Text, "^< (.*) >$") or c.Text else ""
				return set, set == "On"
			end)
			r.section = s
			-- (after those there are of its page; in a flat list before that, in its order)
			if place.flat then
				local function rank(title: any): number
					return table.find(place.flat, title) or 100
				end
				while at > 1 and P.rows[at - 1].page == s.tab and P.rows[at - 1].place == place.name and rank(P.rows[at - 1].part) > rank(s.title) do
					at -= 1
				end
			else
				while P.rows[at + 1] and P.rows[at + 1].page == s.tab and P.rows[at + 1].how == 2 do
					at += 1
				end
				at += 1
			end
			table.insert(P.rows, at, r)
		end
		-- (one with a single section has no need of that)
		for _, r in P.rows do
			local n = 0
			for _, other in P.rows do
				n += if r.how == 1 and other.page == r.page and other.how == 2 then 1 else 0
			end
			if n > 1 and not r.arrow then
				arrowFor(r)
			end
			r.few = r.how == 1 and n <= 1
		end
	end

	-- (all: what's set aside too)
	local function seen(inst: any, all: boolean?): boolean
		while inst and inst.Parent ~= scroll do
			if not inst.Visible and inst.Name ~= "Rows" and not (all and inst.Name == "Aside") then
				return false
			end
			inst = inst.Parent
		end
		return inst ~= nil
	end
	-- The rows for what's changed most put over the open place's list, while just that stands: the rows themselves, off their pages; and back among the
	-- others there, where they were (what reads a page goes by their order).
	function P.away()
		for _, one in P.often do
			for _, conn in one.conns do
				conn:Disconnect()
			end
		end
		if #P.often > 0 and tabs.closeList then
			tabs.closeList()
		end
		for i = #P.often, 1, -1 do
			local one = P.often[i]
			one.row.Parent = one.home
			for _, c in one.after do
				if c.Parent == one.home then
					c.Parent = nil
					c.Parent = one.home
				end
			end
		end
		table.clear(P.often)
	end
	-- (the first thing set in a section: what its row in the list says; nil: none, or it's over the list itself)
	local function lead(body: any): any
		for _, one in P.often do
			if one.leads == body then
				return nil
			end
		end
		for _, f in body:GetChildren() do
			if f:IsA("Frame") and f.Name ~= "Note" and f:FindFirstChildOfClass("TextLabel") then
				return f
			end
		end
		return nil
	end
	P.lead = lead
	local rowsOften: { [any]: any } = {}
	-- (one of those was changed: what else shows it, once that's kept)
	local function changed()
		task.defer(function()
			if #P.often > 0 then
				tabs.lay()
			end
		end)
	end
	local function near()
		if P.finding or P.wide or tabs.current ~= nil or #P.often > 0 then
			return
		end
		for _, one in BY[P.at].often or {} do
			for _, d in if rowsOften[one] or not there(one[1]) then {} else tabs.pages[one[1]]:GetDescendants() do
				if d:IsA("TextLabel") and string.sub(d.Text, 1, #one[2]) == one[2] and d.Parent.Name ~= "Heading" and d.Parent:IsA("Frame")
					and (d.Parent:FindFirstChildOfClass("TextBox") or d.Parent:FindFirstChildOfClass("TextButton")) then
					rowsOften[one] = rowsOften[one] or d.Parent
				end
			end
			local row = rowsOften[one]
			-- (not one that's hidden now)
			if row and there(one[1]) and seen(row, true) then
				local home = row.Parent
				local all = home:GetChildren()
				local at = table.find(all, row) or #all
				local set = row:FindFirstChildOfClass("TextBox") or row:FindFirstChildOfClass("TextButton")
				table.insert(P.often, {
					row = row, home = home, page = if one[3] then one[1] else nil, after = table.move(all, at + 1, #all, 1, {}), leads = if lead(home) == row then home else nil,
					-- (a list dropped down makes it higher)
					conns = {
						row:GetPropertyChangedSignal("Size"):Connect(function()
							tabs.lay()
						end),
						if set:IsA("TextBox") then set.FocusLost:Connect(changed) else set:GetPropertyChangedSignal("Text"):Connect(changed),
					},
				})
				row.Parent = inside[P.at]
			end
		end
	end
	-- Runs fn with every row on its own page; returns what that does.
	function P.asLaid(fn: () -> any): any
		P.away()
		local out = fn()
		near()
		tabs.lay()
		return out
	end
	-- The rows of the open place one under another, each as it now is. Returns how high they are.
	local function arrange(): number
		sections()
		local y, under = 4, nil :: any
		local across = widget.AbsoluteSize.X - COLUMN - 1 - 22
		for _, one in P.often do
			local label, c = one.row:FindFirstChildOfClass("TextLabel"), one.row:FindFirstChildOfClass("TextButton")
			if c then
				fit(c)
			end
			local room = math.max(across * label.Size.X.Scale + label.Size.X.Offset, 40)
			local high = TextService:GetTextSize(label.Text, 14, label.Font, Vector2.new(room, 1000)).Y
			one.row.Position = UDim2.fromOffset(0, y)
			y += math.max(math.ceil(high), one.row.Size.Y.Offset, ROW) + 4
		end
		y += if #P.often > 0 then 4 else 0
		for _, r in P.rows do
			local b = r.button
			if r.how == 1 then
				under = r
			end
			if r.how == 2 then
				b.Visible = under.open and not under.few and r.section.frame.Visible
			elseif r.part then
				local shown = there(r.page)
				for _, s in if shown then tabs.folds.list else {} do
					shown = shown and (r.pick ~= nil or s.tab ~= r.page or s.title ~= r.part or s.frame.Visible)
				end
				b.Visible = shown
			end
			if r.place ~= P.at or not b.Visible or not there(r.page) then
				continue
			elseif not P.wide and BY[P.at].first and r.page == tabs.current then
				-- (its row needn't be there: over the list's top edge, where nothing shows)
				b.Position, b.Size = UDim2.fromOffset(0, -2 * ROW), UDim2.new(1, 0, 0, ROW)
				continue
			end
			local high = if P.wide and r.how == 2 then ROW - 2 else ROW
			b.Position, b.Size = UDim2.fromOffset(0, y), UDim2.new(1, 0, 0, high)
			y += high + (if P.wide then 0 else GAP)
			if r.arrow then
				r.arrow.Text = if r.open then OPEN else SHUT
			end
			-- (what it's set to: where there's room)
			local text, on = "", false
			if r.says and not P.wide then
				text, on = r.says()
			end
			for _, one in P.often do
				text = if one.page == r.page and not r.part then "" else text
			end
			-- (all of it, or none where its name leaves too little)
			local free = across - 36 - long(b.Text, 14, b.Font) - 6
			local wide = long(text, 13, Enum.Font.SourceSans) + 2
			r.value.Visible, r.go.Visible = text ~= "" and wide <= free, not P.wide
			r.value.Text = text
			-- (beside the page there's nothing to keep clear of the name)
			r.pad.PaddingRight = UDim.new(0, if P.wide then 2 else 16)
			r.value.Position, r.value.Size = UDim2.new(1, -math.max(wide, 0) - 2, 0, 0), UDim2.new(0, math.max(wide, 0), 1, 0)
			r.value.TextColor3 = color(if on then C.LinkText else C.SubText)
		end
		inside[P.at].Size = UDim2.new(1, 0, 0, y)
		return y + 4
	end

	--------------------------------------------------------------------------------
	-- The line over a page
	--------------------------------------------------------------------------------

	-- (place, sep, page: "< Road > Sidewalks"; each that leads somewhere a link)
	local crumbs = {}
	for _, name in { "Back", "Between", "Page", "How" } do
		local b = Instance.new("TextButton")
		b.Name = name
		b.BackgroundTransparency = 1
		b.TextSize = 13
		b.TextTruncate = Enum.TextTruncate.AtEnd
		b.TextXAlignment = if name == "How" then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
		b.Parent = line
		crumbs[name] = b
	end
	crumbs.Back.MouseButton1Click:Connect(function()
		if P.from then
			tabs.find.again(P.from)
		elseif crumbs.Between.Visible then
			P.go(P.at)
		end
	end)
	crumbs.Page.MouseButton1Click:Connect(function()
		if tabs.part and not BY[P.at].flat then
			tabs.show(tabs.current)
		end
	end)
	crumbs.How.MouseButton1Click:Connect(function()
		local press = tabs.folds.helps[tabs.current]
		if press then
			press()
		end
	end)
	local function shownAs(page: string, part: string?): string
		local r = P.row(page, part, P.at) or P.row(page, part)
		return if r and not (part and r.how == 2) then r.button.Text else page
	end
	local function where()
		local link, plain = Enum.Font.SourceSansSemibold, Enum.Font.SourceSansBold
		local alone_ = tabs.current == nil or (not P.from and (BY[P.at].first and tabs.current == firstOf(P.at).page or not several(P.at)))
		local page: string = if tabs.current == nil then P.at else shownAs(tabs.current, tabs.part)
		-- (a part's own heading stands at the top of the page: here is where it's from)
		local leads = tabs.part ~= nil and tabs.current ~= nil and P.row(tabs.current, tabs.part, P.at) ~= nil and P.row(tabs.current, tabs.part, P.at).how == 2
		local x, wide = 8, line.AbsoluteSize.X
		local how = tabs.current ~= nil and tabs.folds.helps[tabs.current] ~= nil
		crumbs.How.Visible = how
		crumbs.How.Text = "Show Me How"
		crumbs.How.Font = link
		crumbs.How.TextColor3 = color(C.LinkText)
		-- (short, where the page's name has no room beside it)
		local before = if alone_ then 0 else math.min(long("\u{2039} " .. P.at, 13, link) + 2, 110) + 14
		if how and wide > 0 and wide - 24 - before - long("Show Me How", 13, link) < long(page, if leads then 13 else 16, if leads then link else plain) then
			crumbs.How.Text = "How?"
		end
		local free = wide - 16 - (if how then long(crumbs.How.Text, 13, link) + 8 else 0)
		crumbs.How.Position, crumbs.How.Size = UDim2.new(1, -8 - 84, 0, 0), UDim2.new(0, 84, 1, 0)
		crumbs.Back.Visible, crumbs.Between.Visible = not alone_, not alone_
		if not alone_ then
			crumbs.Back.Text = "\u{2039} " .. (if P.from then string.format("\"%s\"", P.from) else P.at)
			crumbs.Back.Font, crumbs.Between.Font = link, link
			crumbs.Back.TextColor3, crumbs.Between.TextColor3 = color(C.LinkText), color(C.MainText)
			local w = math.min(long(crumbs.Back.Text, 13, link) + 2, 110)
			crumbs.Back.Position, crumbs.Back.Size = UDim2.fromOffset(x, 0), UDim2.new(0, w, 1, 0)
			crumbs.Between.Text = "\u{203A}"
			crumbs.Between.Position, crumbs.Between.Size = UDim2.fromOffset(x + w + 3, 0), UDim2.new(0, 8, 1, 0)
			x += w + 14
		end
		crumbs.Page.Text = page
		crumbs.Page.Font, crumbs.Page.TextSize = if leads then link else plain, if leads then 13 else 16
		crumbs.Page.TextColor3 = color(if leads then C.LinkText else C.MainText)
		crumbs.Page.Position = UDim2.fromOffset(x, 0)
		crumbs.Page.Size = UDim2.new(0, math.max(free - (x - 8), 20), 1, 0)
	end

	--------------------------------------------------------------------------------
	-- The bar
	--------------------------------------------------------------------------------

	-- A button of the panel: press does what a click on it does.
	function P.button(b: any, press: () -> ())
		local page = tabs.at
		table.insert(P.acts, { button = b, press = press, page = page })
		if watched[page] then
			follow(page, b, fitButton)
		end
	end
	-- (the two on the Build page the bar has everywhere else)
	-- (kind: what Build is set to, its list to pick from)
	function P.building(place: any, placed: any, kind: any)
		P.main = { place = place, placed = placed, kind = kind }
		-- (what one does first stands out)
		theme(place, "BackgroundColor3", C.DialogMainButton)
		theme(place, "BorderColor3", C.DialogMainButton)
		theme(place, "TextColor3", C.DialogMainButtonText)
		place:GetPropertyChangedSignal("Text"):Connect(function()
			P.bar()
		end)
	end
	local bars = {}
	for k = 1, 3 do
		local b = Instance.new("TextButton")
		b.Name = ({ "Place", "Build", "Preview" })[k]
		b.Font, b.TextSize = Enum.Font.SourceSansSemibold, 14
		b.BorderSizePixel = 1
		b.Parent = bar
		bars[k] = { button = b, act = nil, why = nil }
		b.MouseButton1Click:Connect(function()
			if bars[k].why then
				tabs.say(bars[k].why)
			elseif bars[k].act then
				bars[k].act.press()
			end
		end)
	end
	-- (why one that's gray can't be pressed now: over the bar, while it's pointed at)
	local why = newLabel("")
	why.Name, why.Visible, why.ZIndex = "Why", false, 6
	why.BackgroundTransparency, why.BorderSizePixel = 0, 1
	why.TextXAlignment = Enum.TextXAlignment.Center
	theme(why, "BackgroundColor3", C.Button)
	theme(why, "BorderColor3", C.LinkText)
	why.Parent = widget
	local function tell(text: string?)
		why.Visible = text ~= nil
		if text then
			why.Text = text
			local from = bar.Position.X.Offset
			local high = TextService:GetTextSize(text, 14, why.Font, Vector2.new(math.max(widget.AbsoluteSize.X - from - 28, 40), 1000)).Y + 6
			why.Position, why.Size = bar.Position + UDim2.fromOffset(8, -high), UDim2.new(1, -from - 16, 0, high)
		end
	end
	local pointed: any = nil
	for _, one in bars do
		one.button.MouseEnter:Connect(function()
			pointed = one
			tell(one.why)
		end)
		one.button.MouseLeave:Connect(function()
			pointed = nil
			tell(nil)
		end)
	end

	-- What the open page can give what's selected in Studio, over the bar: its own Apply button, with how many it would be: "Apply To 3 Roads".
	local give = Instance.new("Frame")
	give.Name, give.Visible, give.BorderSizePixel = "Selected", false, 0
	give.Parent = widget
	local what = newLabel("")
	what.Name = "What"
	what.TextWrapped, what.TextTruncate = false, Enum.TextTruncate.AtEnd
	what.Position = UDim2.fromOffset(9, 0)
	what.Parent = give
	local to = Instance.new("TextButton")
	to.Name = "Apply"
	to.Font, to.TextSize, to.BorderSizePixel = Enum.Font.SourceSansSemibold, 14, 1
	theme(to, "TextColor3", C.ButtonText)
	theme(to, "BackgroundColor3", C.Button)
	theme(to, "BorderColor3", C.LinkText)
	to.Parent = give
	to.MouseButton1Click:Connect(function()
		if P.given then
			P.given.press()
		end
	end)
	-- (how many of each there are in the selection, till that changes)
	local counted: { [string]: any } = {}
	-- (whether it's in a section for what's built: where a page has several, that has the page's own)
	local function built(a: any): boolean
		if a.built == nil then
			a.built = false
			for _, s in tabs.folds.list do
				a.built = a.built or (string.find(s.title, "^Built ") ~= nil and a.button:IsDescendantOf(s.body))
			end
		end
		return a.built
	end
	local function giving(): (any, number, string)
		local page = if tabs.current and not P.finding then tabs.pages[tabs.current] else nil
		-- (first the page's own, then what else is in the part that's open; the rest only where that part has none itself)
		local own = false
		for pass = 1, if page then 3 else 0 do
			for _, a in if pass == 3 and own then {} else P.acts do
				if a.page ~= page then
					continue
				end
				local text: string = string.gsub(a.button.Text, "%s*%b()$", "")
				local these = string.match(text, "^Apply .*To Selected (.+)$")
				if these and TAKES[these] and (pass > 1 or built(a)) and seen(a.button, pass == 3) then
					own = true
					local both = BOTH[page.Name] == true
					local key = these .. tostring(both)
					counted.all = counted.all or picked()
					counted[key] = counted[key] or { TAKES[these](counted.all, both) }
					if counted[key][1] > 0 then
						return a, counted[key][1], counted[key][2]
					end
				end
			end
		end
		return nil, 0, ""
	end
	-- Shows it, or not. Returns whether. (offered: what there was to give last)
	local offered: { any } = {}
	local function offer(room: boolean): boolean
		local a, n, one = giving()
		offered = { a, n, one }
		P.given = if room then a else nil
		give.Visible = P.given ~= nil
		if P.given then
			local name = string.match(a.button.Text, "^Apply (.-)%s*To Selected") or ""
			-- (one that doesn't say what: what it's called where it is)
			for _, s in if name == "" then tabs.folds.list else {} do
				name = if a.button:IsDescendantOf(s.body) then s.title else name
			end
			what.Text = name
			to.Text = string.format("Apply To %d %s%s", n, one, if n == 1 then "" else "s")
			local wide = long(to.Text, 14, to.Font) + 20
			to.Position, to.Size = UDim2.new(1, -8 - wide, 0, 4), UDim2.fromOffset(wide, 22)
			what.Size = UDim2.new(1, -wide - 24, 1, 0)
			give.BackgroundColor3 = color(C.MainBackground):Lerp(color(C.DialogMainButton), 0.22)
		end
		return P.given ~= nil
	end
	-- (laid out again only where that's something else now; with the panel closed, once it's open again)
	local waiting = false
	Selection.SelectionChanged:Connect(function()
		table.clear(counted)
		if not waiting and widget.Enabled then
			waiting = true
			task.defer(function()
				waiting = false
				local a, n, one = giving()
				if a ~= offered[1] or n ~= offered[2] or one ~= offered[3] then
					tabs.lay()
				end
			end)
		end
	end)
	widget:GetPropertyChangedSignal("Enabled"):Connect(function()
		if widget.Enabled then
			tabs.lay()
		end
	end)
	-- (those there are to build from: not the ones something has been built from already)
	local function points(): number
		local folder, n = workspace:FindFirstChild(Config.POINTS_FOLDER), 0
		for _, c in if folder and folder:GetAttribute("RoadPointsBuilt") ~= true then folder:GetChildren() else {} do
			n += if c:IsA("BasePart") then 1 else 0
		end
		return n
	end
	-- What comes next on Import City: "link" (nothing's pasted yet), "get" (the streets of what's pasted), "build" (there's a map). By what's on the page: see
	-- CityTab.
	local link: any = nil
	function P.step(page: any): string
		local much = page:FindFirstChild("Much", true)
		if not link then
			link = page:FindFirstChildWhichIsA("TextBox", true)
			for _, signal in if link and much then { link:GetPropertyChangedSignal("Text"), much:GetPropertyChangedSignal("Visible") } else {} do
				signal:Connect(function()
					P.next()
					P.bar()
				end)
			end
		end
		return if much and much.Visible then "build" elseif link and string.find(link.Text, "%S") then "get" else "link"
	end
	-- (its button on the page stands out)
	function P.next()
		local page = tabs.pages["Import City"]
		if tabs.current ~= "Import City" or not page then
			return
		end
		local first = ({ link = "^Try An Example", get = "^Get The Streets", build = "^Build The City" } :: any)[P.step(page)]
		for _, a in P.acts do
			local text: string = a.button.Text
			if a.page == page and (string.find(text, "^Build The City") or string.find(text, "^Get The Streets") or string.find(text, "^Try An Example")) then
				local on = string.find(text, first) ~= nil
				a.button.BackgroundColor3 = color(if on then C.DialogMainButton else C.Button)
				a.button.BorderColor3 = color(if on then C.DialogMainButton else C.Border)
				a.button.TextColor3 = color(if on then C.DialogMainButtonText else C.ButtonText)
			end
		end
	end
	-- What Build should make for the bar here, where that's not what it's set to (see P.bar). page: the one that's open.
	local function other(page: string?): string?
		local first = firstOf(P.at)
		local kinds: { string }? = if page then KINDS[page] else nil
		if not kinds and first and KINDS[first.page] then
			kinds = {}
			for _, one in BY[P.at].pages do
				for _, kind in KINDS[one[1]] or {} do
					table.insert(kinds :: any, kind)
				end
			end
		end
		kinds = kinds or (if P.at == "Build" then nil else ROADS)
		-- (points being placed: that goes on, and can be stopped)
		if not kinds or table.find(kinds, tabs.kind) or string.find(P.main.place.Text, "^Stop ") then
			return nil
		end
		local there_ = BuildKinds.names()
		for _, kind in kinds do
			if table.find(there_, kind) then
				return kind
			end
		end
		return nil
	end
	-- THE RULE for what the bar has. A page with something of its own to place, or main buttons of its own, has those (Traffic Lights, AI Traffic). Any other
	-- has Place and Build, for what's built with that page (KINDS: tracks on Rails, ramps on Ramps); a page that says nothing of that, and a list, go by their
	-- place (Level Crossings: tracks). Is Build set to one of those, it's that; else the first of them, and pressing it sets Build to that first, as picking it
	-- there does. Where neither says anything (Road, Junctions, Land, More), it's what's made of a road (ROADS), likewise; under Build, always what Build is set
	-- to. Then Preview, if the page has one. (A list has the first page's own buttons and preview.)
	function P.bar()
		if P.due then
			return
		elseif not (P.main and bar.Visible) then
			pointed = nil
			tell(nil)
			return
		end
		local first = if tabs.current == nil then firstOf(P.at) else nil
		local page = if tabs.current then tabs.pages[tabs.current] elseif first then tabs.pages[first.page] else nil
		local place: any, build: any, preview: any = nil, nil, nil
		-- (first what's in the part that's open, then the rest of a page that's about what's placed there)
		local own = page ~= nil and OWN[page.Name] == true
		for _, all in if page then { false, own } else {} do
			for _, a in P.acts do
				local text: string = if a.page == page then a.button.Text else ""
				if text ~= "" and seen(a.button, all) then
					if (own or tabs.part) and (string.find(text, "^Place ") or string.find(text, "^Stop Placing")) then
						place = place or a
					elseif string.find(text, "^Show .* Preview$") and (tabs.part or (page.Name ~= "Road" and page.Name ~= "Sidewalks")) then
						-- (those two have a preview of one part alone: banked curves, driveways)
						preview = preview or a
					end
				end
			end
		end
		-- (a page with two main ones of its own; on Import City it's what comes next: see P.next)
		local called: { [any]: string } = {}
		local theirs: any = if page and PAGE[page.Name] then PAGE[page.Name].bar else nil
		local city = page ~= nil and page.Name == "Import City"
		if city then
			local step = P.step(page)
			theirs = { if step == "link" then { "^Try An Example", "Try An Example" } else { "^Get The Streets", "Get The Streets" },
				{ "^Build The City", "Build The City" }, { "^Cancel$", "Cancel" } }
		end
		for k, one in theirs or {} do
			for _, a in P.acts do
				if a.page == page and string.find(a.button.Text, one[1]) and seen(a.button, true) and not called[a] then
					called[a] = one[2]
					place = if k == 1 then a else place
					build = if k > 1 then a else build
					break
				end
			end
		end
		local want = if place then nil else other(tabs.current)
		for _, a in if place then {} else P.acts do
			local main = if a.button == P.main.place then "place" elseif a.button == P.main.placed then "placed" else nil
			local text = if want and main then BuildKinds.of(want)[main] else nil
			local act = if want and text then { button = { Text = text }, press = function()
				tabs.lists[P.main.kind].set(want)
				a.press()
			end } elseif not want and main and a.button.Visible then a else nil
			place = if main == "place" then act or a else place
			build = if main == "placed" then act else build
		end
		local n, font, all, wide = points(), Enum.Font.SourceSansSemibold, {}, 0
		local room = widget.AbsoluteSize.X - bar.Position.X.Offset - 16
		-- (short: how many of the first two are, where they don't all fit)
		local function texts(short: number)
			wide = 0
			for _, one in all do
				local text = string.gsub(string.gsub(one.act.button.Text, "%s*%b()$", ""), " From Placed Points$", "")
				if called[one.act] then
					text = called[one.act]
				elseif one.act == place and short > 0 then
					text = string.gsub(string.gsub(text, "^Place .+ Points$", "Place Points"), "^Stop Placing .+$", "Stop Placing")
				elseif one.act == build then
					text = (if short > 1 then "Build" else text) .. (if n >= 2 then string.format(" (%d points)", n) else "")
				elseif one.act == preview and not P.wide then
					text = "Preview"
				end
				one.button.Text = text
				one.long = long(text, 14, font) + 10
				wide += one.long + 4
			end
		end
		for k, one in bars :: { any } do
			local act = if k == 1 then place elseif k == 2 then build else preview
			one.act, one.why = act, nil
			one.button.Visible = act ~= nil
			if not act then
				continue
			end
			table.insert(all, one)
			if called[act] then
				one.why = if city and k == 2 and called[act] == "Build The City" and P.step(page) ~= "build"
					then "There's no map to build from yet. Paste a link and press Get The Streets, or press Try An Example." else nil
			elseif act == build and n < 2 then
				local press = string.gsub(place.button.Text, "%s*%b()$", "")
				one.why = if n == 1 then "One point isn't enough to build from: place another first."
					elseif string.find(press, "^Place ") then string.format("There are no points to build from yet. Press %s, then click where it should go.", press)
					else "There are no points to build from yet: click where it should go."
			elseif act == preview and not Config.Previews.on then
				one.why = "Preview windows are off: turn Preview Windows on, under More, to see it."
			end
			local main = not one.why and (if called[act] then city and (k == 2) == (P.step(page) == "build") else act == build)
			one.button.AutoButtonColor = one.why == nil
			one.button.BackgroundColor3 = color(if main then C.DialogMainButton elseif one.why then C.MainBackground else C.Button)
			one.button.BorderColor3 = color(if main then C.DialogMainButton else C.Border)
			one.button.TextColor3 = color(if main then C.DialogMainButtonText else C.ButtonText)
			one.button.TextTransparency = if one.why then 0.55 else 0
		end
		for short = 0, 2 do
			texts(short)
			if wide - 4 <= room then
				break
			end
		end
		local x, spare = 8, room - wide + 4
		for k, one in all do
			local w = one.long + math.floor(spare * k / #all) - math.floor(spare * (k - 1) / #all)
			one.button.Position, one.button.Size = UDim2.fromOffset(x, 5), UDim2.fromOffset(math.max(w, 20), 24)
			x += w + 4
		end
		-- (it may do by now, or not any more)
		if pointed then
			tell(pointed.why)
		end
	end

	function P.control(c: any)
		local page = tabs.at
		controls[page] = controls[page] or {}
		table.insert(controls[page], c)
		if watched[page] then
			follow(page, c, fit)
		end
	end

	--------------------------------------------------------------------------------
	-- All together
	--------------------------------------------------------------------------------

	-- (all lessons, from anywhere: beside the search)
	help.Name, help.Text = "Lessons", "?"
	help.Font, help.TextSize = Enum.Font.SourceSansBold, 16
	help.BorderSizePixel = 1
	help.Position, help.Size = UDim2.new(1, -30, 0, 6), UDim2.fromOffset(22, 22)
	help.ZIndex = 3
	theme(help, "BorderColor3", C.Border)
	help.MouseButton1Click:Connect(function()
		if tabs.tutorial.face == "list" then
			tabs.tutorial.close()
		else
			tabs.tutorial.open()
		end
	end)
	help.Parent = widget

	-- What's drawn over a place's list: the road from above over Road's, the lights as they change over Lights', and so on, each by a module of its own (see
	-- RoadStrip, LightStrip): made the first time it's wanted, where there is one. ABOUT: the page that sets what's drawn: with that off, it isn't there.
	local STRIPS: { [string]: string } = {
		Road = "RoadStrip", Junctions = "JunctionStrip", Bridges = "BridgeStrip", Tunnels = "TunnelStrip", Rail = "RailStrip", Lights = "LightStrip", Land = "LandStrip",
	}
	local ABOUT: { [string]: string } = { Junctions = "Intersections", Bridges = "Bridges", Rail = "Rails", Lights = "Traffic Lights" }
	local strips: { [string]: any } = {}
	local function strip(): number
		local module = if STRIPS[P.at] then script.Parent:FindFirstChild(STRIPS[P.at]) else nil
		if not module or P.finding or not (tabs.current == nil or P.wide) or (ABOUT[P.at] and not Features.on(ABOUT[P.at])) then
			return 0
		elseif P.wide and widget.AbsoluteSize.Y > 0 and widget.AbsoluteSize.Y < (if tabs.tutorial and tabs.tutorial.face then ROOMY else LOW) then
			-- (over a page too, in a panel too low for both, or with a lesson's card there)
			return 0
		end
		if not strips[P.at] then
			local at = Instance.new("Frame")
			at.Name = "Strip"
			at.BackgroundTransparency = 1
			at.Position, at.Size = UDim2.fromOffset(8, 2), UDim2.new(1, -22, 0, 60)
			at.Parent = top
			local made = require(module).lay({ theme = theme, refreshField = tabs.refreshField, shows = tabs.shows, setStatus = tabs.say }, at, function(page: string, fields: any?)
				tabs.show(page)
				if fields then
					tabs.find.point(fields)
				end
			end)
			at.Size = UDim2.new(1, -22, 0, made.height or 60)
			strips[P.at] = { at = at, made = made }
		end
		for place, one in strips do
			one.at.Visible = place == P.at
		end
		P.strip = strips[P.at].made
		-- (none where there'd be no room left for three rows under it: in a low panel with a card at its bottom)
		local high, tall = (P.strip.height or 60) + 4, widget.AbsoluteSize.Y
		return if tall > 0 and tall - math.ceil(footer.AbsoluteSize.Y) - TOP - LINE - high < 3 * ROW then 0 else high
	end

	-- Where each lies. (Whole pixels, so edges stay sharp.)
	-- (laid: the panel's size, and what else tells of its bottom, as it was laid out last)
	local laid: { any } = {}
	local function sizes(): (number, number, number, boolean)
		local size = widget.AbsoluteSize
		return size.X, size.Y, math.ceil(footer.AbsoluteSize.Y) + 1, tabs.tutorial ~= nil and tabs.tutorial.face ~= nil
	end
	function tabs.lay()
		local across, tall, foot, taught = sizes()
		laid = { across, tall, foot, taught }
		local wide = across >= WIDE
		if wide ~= P.wide then
			P.wide = wide
			-- (there's room for a page beside the list now)
			if wide and tabs.current == nil and tabs.fresh then
				P.go(P.at)
				return
			end
			P.settle()
			return
		end
		local left = COLUMN + 1
		local over = strip()
		top.Visible = over > 0
		top.Position, top.Size = UDim2.fromOffset(left, TOP + (if wide then 0 else LINE)), UDim2.new(1, -left, 0, over)
		if over > 0 then
			local one = strips[P.at]
			one.made.show(one.across ~= across)
			one.across = across
		end
		local down = TOP + LINE + over
		bar.Visible = P.at ~= "Build" or tabs.current ~= "Build"
		-- (a lesson points to the buttons on the pages themselves: its card has the room, in a low panel)
		if bar.Visible and tall > 0 and (tall - down - foot - BAR < LEAST or (taught and tall < ROOMY)) then
			bar.Visible = false
		end
		-- (from: where it starts: in a low panel beside the column, which goes down to the status there)
		local from = if tall > 0 and tall < TALL then left else 0
		local low = foot + (if bar.Visible then BAR else 0)
		if offer(tall <= 0 or tall - down - low - GIVE >= LEAST) then
			low += GIVE
			give.Position, give.Size = UDim2.new(0, from, 1, -low), UDim2.new(1, -from, 0, GIVE)
			low += 1
		end
		bar.Position, bar.Size = UDim2.new(0, from, 1, -foot - BAR), UDim2.new(1, -from, 0, BAR - 1)
		local free = tall - (if from > 0 then foot else low) - 1
		column.Size = UDim2.new(0, COLUMN, 1, free - tall)
		-- (the places in it: each as high as ICON, or less where the panel's too low for all of them so. That goes by its height and by whether a lesson is on,
		-- not by what the status says or what's selected: none of them moves as one is about to click it. But for a status of more than three lines)
		local y, n, more = 0, 0, P.icons.More.button
		for _, icon in P.icons do
			n += if icon.button.Visible then 1 else 0
		end
		local kept = STATUS + (if from > 0 then 0 else UNDER) + (if taught then CARD else 0)
		local each = if tall > 0 then math.clamp(math.floor(math.min(tall - kept, free) / n), SMALLEST, ICON) else ICON
		for _, place in Places.LIST do
			local icon = P.icons[place.name]
			if icon.high ~= each then
				-- (how high icon and name are; the less there is to spare, the closer those two, so a name never seems the next icon's)
				local large = each >= LARGE
				local high, name = if large then 20 else 16, if large then 14 else 13
				local spare = each - high - name
				local between = math.clamp(math.round((spare - 4) / 3), 0, 2)
				local at = math.floor((spare - between) / 2) + 1
				icon.high = each
				icon.button.Size = UDim2.new(1, 0, 0, each)
				icon.large.Visible, icon.small.Visible = large, not large
				icon.large.Position, icon.small.Position = UDim2.fromOffset(0, at), UDim2.fromOffset(0, at)
				icon.label.TextSize = name - 1
				icon.label.Position, icon.label.Size = UDim2.fromOffset(0, at + high + between), UDim2.new(1, 0, 0, name)
			end
			if icon.button.Visible and place.name ~= "More" then
				icon.button.Position = UDim2.fromOffset(0, y)
				y += each
			end
		end
		more.Position = UDim2.new(0, 0, 1, -each)
		-- (where they don't all fit, the last one is seen in half, so it's plain there are more)
		local room = free - each
		if tall > 0 and y > room then
			-- (or, with next to none, what there is)
			room = if room < 1.5 * each then math.max(room, 0) else (math.floor(room / each - 0.5) + 0.5) * each
		end
		icons.CanvasSize = UDim2.fromOffset(0, y)
		icons.Size = UDim2.new(1, 0, 0, math.min(y, room))
		if P.high ~= math.min(y, room) then
			P.high = math.min(y, room)
			-- (what a lesson outlines there, or else the place that's open, still in sight)
			local first = P.icons[P.at].button
			for _, g in if tabs.tutorial then tabs.tutorial.marked or {} else {} do
				first = if g.Parent == icons then g else first
			end
			tabs.sight(first)
		end
		-- (the list: beside the page; in its place; or, where a place opens with its first page, the others under that)
		local high = arrange()
		local docked = not wide and BY[P.at].first == true and tabs.current == BY[P.at].pages[1][1]
		local beside = if wide then left + SIDE + 1 else left
		local find = tabs.find
		if find then
			find.strip.Position, find.strip.Size = UDim2.fromOffset(left, 0), UDim2.new(1, -left - 30, 0, TOP)
			find.found.Position, find.found.Size = UDim2.fromOffset(left, TOP), UDim2.new(1, -left, 1, -TOP - low)
		end
		line.Position, line.Size = UDim2.fromOffset(beside, if wide then down - LINE else TOP), UDim2.new(1, -beside, 0, LINE)
		list.CanvasSize = UDim2.fromOffset(0, high)
		local pad = if wide then 0 else 8
		for name, f in inside do
			f.Visible = name == P.at
			f.Position, f.Size = UDim2.fromOffset(pad, 0), UDim2.new(1, if wide then 0 else -22, 0, high)
		end
		local under = if docked and high > ROW then high else 0
		if wide then
			list.Position, list.Size = UDim2.fromOffset(left, down - LINE), UDim2.new(0, SIDE, 1, -(down - LINE) - low)
		elseif docked then
			list.Position, list.Size = UDim2.new(0, left, 1, -low - under), UDim2.new(1, -left, 0, under)
		else
			list.Position, list.Size = UDim2.fromOffset(left, down), UDim2.new(1, -left, 1, -down - low)
		end
		scroll.Position = UDim2.fromOffset(beside, down)
		scroll.Size = UDim2.new(1, -beside, 1, -down - low - under)
		where()
		P.due = false
		P.bar()
		P.next()
		local page = if tabs.current then tabs.pages[tabs.current] else nil
		local first = page ~= nil and not watched[page]
		for _, c in if page then controls[page] or {} else {} do
			fit(c)
			if first then
				follow(page, c, fit)
			end
		end
		for _, a in if page then P.acts else {} do
			if a.page == page then
				fitButton(a.button)
				if first then
					follow(page, a.button, fitButton)
				end
			end
		end
		if first then
			watched[page] = true
		end
	end
	-- What stands now, in this place and on this page: which of all those show, and where.
	function P.settle()
		local shows = not P.finding
		if P.finding or P.wide or tabs.current ~= nil then
			P.away()
		else
			near()
		end
		list.Visible = shows and (tabs.current == nil or P.wide or (BY[P.at].first == true and tabs.current == BY[P.at].pages[1][1]))
		scroll.Visible = shows and tabs.current ~= nil
		line.Visible = shows
		tabs.lay()
		tabs.paint()
		tabs.sight(P.icons[P.at].button)
		tabs.sight(if tabs.current then (P.row(tabs.current, tabs.part, P.at) or P.row(tabs.current, nil)).button else nil)
	end
	-- Something's being looked for (counts: how many were found in each place), or not any more.
	function P.found(on: boolean, counts: any)
		P.mark(if on then counts else nil)
		if P.finding ~= on then
			P.finding = on
			P.settle()
		end
	end
	-- The open place, and the row of the open page, stand out, in the theme's colors (again when it changes).
	-- (each of those looked up once, and only what's to be another color than it is given that: with every page opened there are over a hundred rows)
	function tabs.paint()
		local plain, lit, inked, inks = color(C.InputFieldBackground), color(C.DialogMainButton), color(C.ButtonText), color(C.DialogMainButtonText)
		local text, under = color(C.MainText), color(if P.wide then C.MainBackground else C.CategoryItem)
		for name, icon in P.icons do
			local on = name == P.at and not P.finding
			local back, ink = if on then lit else plain, if on then inks else inked
			if icon.back ~= back or icon.ink ~= ink then
				icon.back, icon.ink = back, ink
				icon.button.BackgroundColor3, icon.label.TextColor3 = back, ink
				for _, one in icon.inks do
					one[1][one[2]] = ink
				end
			end
		end
		for _, r in P.rows do
			local on = P.wide and r.page == tabs.current and r.part == tabs.part and r.place == P.at
			local back, ink = if on then lit else under, if on then inks else text
			if r.back ~= back or r.ink ~= ink then
				r.back, r.ink = back, ink
				r.button.BackgroundColor3, r.button.TextColor3 = back, ink
			end
		end
		help.BackgroundColor3, help.TextColor3 = color(C.Button), color(C.ButtonText)
	end
	settings().Studio.ThemeChanged:Connect(function()
		-- (all of it anew: some of these have been given the new theme's colors as other labels are)
		for _, list_ in { P.icons, P.rows } do
			for _, one in list_ do
				one.back = nil
			end
		end
		P.settle()
	end)

	-- What to press next on the way to a page ("More": to where pages are turned on again): its place; or its row, once that's in sight. Nil: it isn't there.
	function tabs.way(name: string): any
		local r = if name == "More" then P.row("Advanced", "What You Use") else P.row(name, nil)
		if not r or (name ~= "More" and not there(name)) then
			return nil
		end
		return if P.at == r.place and list.Visible and tabs.current ~= name then r.button else P.icons[r.place].button
	end
	-- One of those brought in sight, all of it. Returns whether b is one.
	function tabs.sight(b: any): boolean
		local at = if b and b.Parent == icons then icons elseif b and b:IsDescendantOf(list) then list else nil
		if at then
			local y, h, seen_ = b.Position.Y.Offset, b.Size.Y.Offset, if at == icons then P.high or 0 else at.AbsoluteSize.Y
			if y < at.CanvasPosition.Y then
				at.CanvasPosition = Vector2.new(0, math.max(y - 4, 0))
			elseif y + h > at.CanvasPosition.Y + seen_ then
				at.CanvasPosition = Vector2.new(0, y + h + 4 - seen_)
			end
		end
		return at ~= nil or (b ~= nil and b == P.icons.More.button)
	end

	-- (dragged by its edge it has many sizes a second: laid out once for each, whichever of these tells of it first)
	for _, g in { widget, footer } do
		g:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			local across, tall, foot, taught = sizes()
			if across ~= laid[1] or tall ~= laid[2] or foot ~= laid[3] or taught ~= laid[4] then
				tabs.lay()
			end
		end)
	end
	return P
end

--------------------------------------------------------------------------------
-- What You Use
--------------------------------------------------------------------------------

-- The section that turns pages off and on (see Features), on the page being laid out: a row each, under its place, switched by a click anywhere on it; and the
-- whole place, by the button beside its name. Not a road setting. ui: tabs, section, header, note, button, control, newLabel, add and setStatus, as the panel has them.
function Places.using(ui: any)
	local tabs, setStatus = ui.tabs, ui.setStatus
	local rows, wholes = {}, {}
	ui.section("What You Use")
	local function paint()
		for name, r in rows do
			r.button.Visible = Features.met(r.tab)
			r.shows.Text = if Features.on(name) then "On" else "Off"
		end
		for _, w in wholes do
			local off = 0
			for _, name in w.names do
				off += if Features.on(name) then 0 else 1
			end
			w.button.Text = if off == 0 then "On" elseif off == #w.names then "Off" else off .. " Off"
		end
	end
	-- (what `fn` changes on the Build page, as the status says it: which kinds come or go in its list (all: that's plain), and that it's not on one of
	-- those any more)
	local function kinds(fn: () -> (), all: boolean?): string
		local was, building = BuildKinds.names(), tabs.kind
		fn()
		local now, list = BuildKinds.names(), {}
		for _, k in BuildKinds.LIST do
			if (table.find(was, k.kind) == nil) ~= (table.find(now, k.kind) == nil) then
				table.insert(list, BuildKinds.shown(k.kind))
			end
		end
		return (if #list == 0 or all then "" else string.format(" %s the Build list: %s.", if #now > #was then "Back in" else "Gone from", table.concat(list, ", ")))
			.. (if tabs.kind ~= building then " Build is on Road again." else "")
	end
	tabs.using = ui.note(
		"Turn off the pages you don't use: a click on one, and it's gone from its list. A place's own button turns off all that's in it, and the "
			.. "place is gone from the column. What a page adds to the Build list is gone too, and nothing of it is built by itself any more: with "
			.. "Bike Lanes off, say, the roads you build have none. What you've built already stays, and keeps its own settings when you rebuild it "
			.. "with those. Turn a page on again and everything on it is as you left it. While some are off, More, at the end of the column, says how "
			.. "many. Basics Only leaves Build, Road, Markings, Sidewalks, Intersections and Advanced. Build and Advanced are always there. Level "
			.. "Crossings and Wires / Signals go with Rails, AI Cars with AI Traffic, and AI Trains with Rails or Trams. Kept for this computer, like "
			.. "Preview Windows (no road keeps it, and Reset All Settings leaves it).",
		"Click the pages you don't use: they're off then. What you've built stays."
	)
	ui.button("Turn All Pages On", function()
		Features.only(nil)
		setStatus("Every page is on again, as you left it.")
	end)
	ui.button("Basics Only", function()
		local said = kinds(function()
			Features.only(Features.BASICS)
		end, true)
		setStatus("Only the basic pages are on now." .. said .. " What you've built stays. To turn others on again, press More, at the end of the column.")
	end)
	for _, place in Places.LIST do
		local mine = {}
		for _, t in Features.LIST do
			if of(t.name) == place.name then
				table.insert(mine, t)
			end
		end
		if #mine == 0 then
			continue
		end
		local heading = ui.header(place.name):FindFirstChild("Heading")
		local all = ui.control(heading, "TextButton")
		all.Name = "All " .. place.name
		all.Position, all.Size = UDim2.new(1, -78, 0, 1), UDim2.fromOffset(54, 20)
		local whole = { button = all, names = {} }
		table.insert(wholes, whole)
		all.MouseButton1Click:Connect(function()
			local on = all.Text ~= "On"
			local listed = kinds(function()
				for _, name in whole.names do
					Features.set(name, on)
				end
			end)
			setStatus(if on then string.format("All of %s is on again, as you left it.%s", place.name, listed)
				else string.format("All of %s is off.%s What you've built stays. To turn it on again, press More, at the end of the column.", place.name, listed))
		end)
		for _, t in mine do
			table.insert(whole.names, t.name)
			local b = Instance.new("TextButton")
			b.Name, b.Text = t.name, ""
			b.AutoButtonColor, b.BackgroundTransparency = false, 1
			b.Size = UDim2.new(1, 0, 0, 22)
			local l = ui.newLabel(t.name)
			l.Size = UDim2.new(0.55, -6, 1, 0)
			l.Parent = b
			local shows = ui.control(b, "TextButton")
			rows[t.name] = { button = b, shows = shows, tab = t }
			ui.add(b)
			local function switch()
				local on = not Features.on(t.name)
				local listed = kinds(function()
					Features.set(t.name, on)
				end)
				setStatus(if on
					then string.format("The %s page is on again, as you left it.%s%s", t.name, listed, if tabs.buttons[t.name].Visible then ""
						else " It shows while Road Style (Road > Size And Surface) is Generated.")
					else string.format("The %s page is off.%s %s. To turn it on again, press More, at the end of the column.", t.name, listed,
						if t.stays then "Its settings stay as they are" else "What you've built stays"))
			end
			b.MouseButton1Click:Connect(switch)
			shows.MouseButton1Click:Connect(switch)
		end
	end
	paint()
	table.insert(Features.changed, paint)
end

return Places
