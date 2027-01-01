--[[
	Finder: Find A Setting, the field over the panel's pages (Finder.new; see tabs.lay in Places). What's typed there is looked for in all there is on
	the panel: every setting, button and section on every tab, what their lists have to pick from (kinds, styles, templates; not the materials), and
	the tutorial's lessons. What's found stands in the page's place, best first, each with where it is and what it's set to; a click goes there and
	outlines it for a moment. Esc, the x or a click on a tab puts it away, and the page is as it was.
	Nobody has to tell it of a new setting: what there is, is read off the tabs as they're laid out, each time somebody clicks the field (reading). So it
	costs nothing before that, and is never out of date. What people call things that are called something else here: PHRASES, SAME and ROWS.
]]

local Config = require(script.Parent.Config)
local Features = require(script.Parent.Features)
local Places = require(script.Parent.Places)
local SettingTemplates = require(script.Parent.SettingTemplates)

-- (F: the finder of the panel there is)
local Finder: any = { F = nil }

-- how high the field's strip over the tabs is; how many rows at most; how long what was gone to stays outlined (seconds)
local HIGH, MOST, STAYS = 28, 30, 2
-- how much of each frame reading all there is may take (seconds)
local SLICE = 0.004
Finder.HIGH = HIGH
-- what a word counts in a thing's name, in what ROWS has for it, in a lesson's own words, in where it is, in the name's brackets, and in a note
local NAME, CALLED, LESSON, PLACE, ASIDE, NOTE = 10, 9, 6, 4, 3, 1
-- how much rather one kind of thing than another
local RATHER = { tab = 2.5, setting = 2, section = 1.5, button = 1, lesson = 0.5, choice = 0, template = 0 }

--------------------------------------------------------------------------------
-- What people type
--------------------------------------------------------------------------------

local function set(text: string): { [string]: boolean }
	local out = {}
	for w in string.gmatch(text, "%S+") do
		out[w] = true
	end
	return out
end
-- Words that say nothing of what's wanted (unless there's nothing else).
local FILLER = set("a an the to of for in on at my i im me we you your u how do does did can could should would want wants need needs is are it its "
	.. "with and or so make makes making change changes changing set sets setting settings put puts putting add adds adding get gets have has where "
	.. "what which there this that be some any please when while from by as up into more much less very really just too enough not don doesn didn isn aren "
	.. "won t m re ve ll")
-- Choices nobody looks for.
local DULL = set("On Off None Automatic Built-In (none) One-Way Two-Way Start BUS")
DULL["White Line"], DULL["Yellow Line"] = true, true

-- Said another way here: put in the place of what was typed (whole words, in this order; the first of each is a pattern).
local PHRASES: { { string } } = {
	{ "street light", "street lamp" }, { "street lights", "street lamp" }, { "streetlight", "street lamp" }, { "streetlights", "street lamp" },
	{ "stop light", "traffic light" }, { "stop lights", "traffic light" }, { "stoplight", "traffic light" }, { "stoplights", "traffic light" },
	{ "traffic signal", "traffic light" }, { "traffic signals", "traffic light" }, { "green light", "green" }, { "yellow light", "yellow time" },
	{ "zebra crossing", "crosswalk" }, { "pedestrian crossing", "crosswalk" }, { "cross walk", "crosswalk" }, { "side walk", "sidewalk" },
	{ "foot path", "sidewalk" }, { "railroad crossing", "level crossing" }, { "railway crossing", "level crossing" }, { "train crossing", "level crossing" },
	{ "rail crossing", "level crossing" }, { "bus lane", "transit lane" }, { "bus lanes", "transit lane" }, { "carpool lane", "hov lane" },
	{ "cycle path", "bike lane" }, { "cycle lane", "bike lane" }, { "bike path", "bike lane" }, { "guard rail", "guardrail" },
	{ "guard rails", "guardrail" }, { "crash barrier", "guardrail" }, { "slip road", "highway ramp" }, { "on ramp", "highway ramp" },
	{ "off ramp", "highway ramp" }, { "highway exit", "highway ramp" }, { "highway entrance", "highway ramp" }, { "traffic circle", "roundabout" },
	{ "dead end", "cul de sac" }, { "hard shoulder", "emergency lane" }, { "give way", "yield" }, { "turn off tabs", "what use tabs" },
	{ "hide tabs", "what use tabs" }, { "remove tabs", "what use tabs" }, { "too many tabs", "what use tabs" }, { "drive on the left", "drive side" },
	{ "left hand", "drive side" }, { "right hand", "drive side" }, { "wrong side", "drive side" }, { "google maps", "import city" },
	{ "google map", "import city" }, { "real city", "import city" }, { "real life", "import city" }, { "open street map", "import city" },
	{ "how wide", "width" }, { "how high", "height" }, { "how tall", "height" }, { "how thick", "thickness" }, { "how fast", "speed" },
	{ "how long", "time length" }, { "speed traps?", "speed camera" }, { "radars?", "speed camera" }, { "catch speeders?", "speed camera" },
	{ "speeders?", "speed camera" }, { "speeding", "speed camera" }, { "photo enforced", "speed camera" }, { "frame rate", "lag" },
	-- (a country's lights, but the one with two letters: see SAME; a speed by its number)
	{ "uk lights?", "light models united kingdom" }, { "uk traffic lights?", "light models united kingdom" }, { "british lights?", "light models united kingdom" },
	{ "speed %d+", "speed limit" }, { "%d+ mph", "speed limit" }, { "%d+mph", "speed limit" }, { "%d+ km h", "speed limit" }, { "%d+ kmh", "speed limit" },
	{ "%d+kmh", "speed limit" },
	-- (what goes to emergencies, not the lanes for breaking down; cars that stand about; how many there are)
	{ "police cars?", "emergency vehicles" }, { "cop cars?", "emergency vehicles" }, { "police", "emergency vehicles" }, { "cops?", "emergency vehicles" },
	{ "ambulances?", "emergency vehicles" }, { "fire ?trucks?", "emergency vehicles" }, { "fire engines?", "emergency vehicles" },
	{ "cars? don t %l+", "traffic script" }, { "cars? won t %l+", "traffic script" }, { "cars? not %l+ing", "traffic script" },
	{ "lights? don t %l+", "working lights" }, { "lights? not %l+ing", "working lights" },
	{ "more cars", "cars once" }, { "less cars", "cars once" }, { "fewer cars", "cars once" }, { "too many cars", "cars once" }, { "my cars?", "own cars" },
	{ "people crossing", "crosswalk" }, { "real town", "import city" }, { "real place", "import city" }, { "real world", "import city" },
	{ "real streets?", "import city" }, { "my town", "import city" }, { "my city", "import city" },
	{ "thick line", "line width" }, { "thick lines", "line width" }, { "thicker line", "line width" }, { "thicker lines", "line width" },
	{ "thin line", "line width" }, { "thin lines", "line width" }, { "thinner lines", "line width" }, { "line thickness", "line width" },
}
-- One word: looked for as these too.
local SAME: { [string]: string } = {
	zebra = "crosswalk", pavement = "sidewalk", footpath = "sidewalk", footway = "sidewalk", walkway = "sidewalk", kerb = "curb",
	wide = "width", wider = "width", widen = "width", broad = "width", narrow = "width", narrower = "width", thin = "width thickness",
	thinner = "width thickness", thick = "thickness", thicker = "thickness", tall = "height", taller = "height", high = "height", higher = "height",
	low = "height", lower = "height", raise = "height", long = "length", longer = "length continue", shorter = "length", size = "width radius length",
	big = "width radius size", bigger = "width radius size", small = "width radius size", smaller = "width radius size", fast = "speed", faster = "speed",
	slow = "speed", slower = "speed", fence = "barrier guardrail", wall = "barrier", shoulder = "emergency", bus = "transit", carpool = "hov",
	cycle = "bike", bicycle = "bike", cyclist = "bike", train = "rail track", railroad = "rail track", railway = "rail track", subway = "rail track",
	metro = "rail track", rotary = "roundabout", circle = "roundabout", overpass = "bridge", flyover = "bridge", viaduct = "bridge", underpass = "tunnel", underground = "tunnel",
	freeway = "highway", motorway = "highway", exit = "ramp", entrance = "ramp", stripe = "line", paint = "color", dotted = "dashed", npc = "people",
	pedestrian = "people", citizen = "people", crowd = "people", vehicle = "car", driver = "car", lag = "union preset", laggy = "lag", fps = "lag",
	performance = "lag", optimize = "lag", tilt = "banked", tilted = "banked", lean = "banked", leaning = "banked", superelevation = "banked",
	colour = "color", texture = "material", asphalt = "material", look = "style material", see = "preview", view = "preview", delete = "remove",
	remove = "delete", erase = "delete remove", cancel = "clear stop", hide = "use", disable = "use", update = "updates",
	version = "updates", help = "tutorial", learn = "tutorial", guide = "tutorial", lesson = "tutorial", streetcar = "tram",
	trolley = "tram", police = "siren emergency", ambulance = "siren emergency", firetruck = "siren emergency", cop = "siren emergency",
	map = "city", osm = "city", openstreetmap = "city", town = "city", spot = "stall parking", space = "stall spacing", bay = "stall",
	turnaround = "cul", culdesac = "cul", sewer = "drain manhole", gutter = "drain", junction = "intersection", crossroad = "intersection",
	corner = "corner curve", bend = "curve", curvy = "curve", custom = "own", mine = "own", toolbox = "own", waypoint = "points", uk = "kingdom british",
	britain = "kingdom british", england = "kingdom british", english = "kingdom british", british = "kingdom", default = "reset", defaults = "reset", restore = "reset", timer = "time", seconds = "time",
	hill = "slope", incline = "slope", arrow = "arrows", gate = "gates", boom = "gates", gravel = "material", dirt = "material", cobblestone = "material", cobble = "material",
	brick = "material", bricks = "material", grey = "color",
	gray = "color", black = "color", dark = "color lamp", darker = "color", bright = "color", brighter = "color", sound = "sound horn siren bell", honk = "honking horn", garbage = "trash", rubbish = "trash", bin = "trash",
	plant = "tree", seat = "bench", decoration = "furniture", prop = "furniture",
}
-- What one thing goes by besides its name, by its tab and that (without what's in brackets).
local ROWS: { [string]: string } = {
	["Build/Place Road Points"] = "start draw new click create", ["Build/Clear Placed Points"] = "delete remove cancel",
	["Build/Rebuild Last Road"] = "update apply again", ["Build/Start Tutorial"] = "help learn lessons guide", ["Build/Save Road Points"] = "keep",
	["Build/Split Roads"] = "cut divide half", ["Build/Use Selected Road's Settings"] = "copy same",
	["Road/Width"] = "road size", ["Road/Color"] = "road", ["Road/Material"] = "road surface", ["Road/Drive On"] = "side left right country japan australia uk britain england british",
	["Road/Banked Curves"] = "racetrack race road", ["Road/Use Selected As Custom Template"] = "own model road",
	["Markings/Lanes Per Direction"] = "many number road two three four more", ["Markings/Two-Way"] = "one road direction",
	["Markings/Center Line"] = "yellow middle road", ["Markings/Center Color"] = "yellow middle line", ["Markings/Lane Lines"] = "white road",
	["Markings/Line Color"] = "white", ["Median/Median Type"] = "middle island divider grass",
	["Street Features/Furniture"] = "lamp tree bench trash hydrant bollard street", ["Street Features/Place Furniture"] = "lamp tree bench trash hydrant bollard",
	["Street Features/Place Furniture Along Selected Roads"] = "lamp tree bench trash hydrant bollard row",
	["Street Features/One Every"] = "furniture spacing apart",
	["Street Features/How Far From The Curb"] = "furniture distance gap", ["Import City/Street Furniture"] = "lamp tree bench trash hydrant bollard",
	["Intersections/Auto Intersections"] = "junction crossroads join connect", ["Intersections/Crosswalks"] = "road cross",
	["Intersections/Corner Radius"] = "round", ["Barriers/Left Edge Barrier"] = "fence wall side road", ["Barriers/Right Edge Barrier"] = "fence wall side road",
	["Traffic Lights/Light Models"] = "country blue bluish green color german japanese british french",
	["Traffic Lights/Place Traffic Lights"] = "new intersection", ["Road Signs/Sign"] = "kind", ["Stations / Stops/Stations"] = "train railway",
	["AI Traffic/Cars At Once"] = "many number amount traffic spawn", ["AI Traffic/Add Traffic Script"] = "npc drive driving start cars spawn",
	["AI Cars/Cars Come In"] = "spawn appear", ["AI Cars/Find Players' Sirens"] = "own emergency vehicles", ["Bike Lanes/Left Bike Lane Direction"] = "one two way", ["Bike Lanes/Right Bike Lane Direction"] = "one two way",
	["AI Cars/People At Once"] = "many number npc walking walk", ["AI Cars/People"] = "npc walking walk",
	["AI Trains/Turn It Round"] = "backwards backward reverse wrong way front", ["AI Trains/At The End Of The Line"] = "backwards backward reverse around engine front",
	["AI Cars/Turn Selected Cars Round"] = "backwards backward reverse wrong way front",
	["Terrain/Ground Under Roads"] = "grass hill land through floating",
	-- (the pictures over the lists: see RoadStrip, JunctionStrip and so on)
	["Road/Road"] = "picture image above", ["Intersections/Intersections"] = "junction picture image above", ["Rails/Rails"] = "track preview picture above",
	["Bridges/Show Bridge Preview"] = "picture image look", ["Tunnels/Show Tunnel Preview"] = "picture image look",
	["Terrain/Show Terrain Preview"] = "ground land picture image look",
	["Import City/Link Or Coordinates"] = "map real place address hometown london paris berlin tokyo york chicago toronto sydney madrid rome vienna amsterdam "
		.. "warsaw stockholm moscow istanbul seoul manila jakarta mexico paulo angeles miami vegas dallas boston seattle", ["Advanced/What You Use"] = "hide off turn tabs",
	["Advanced/Detail Preset: Simple"] = "lag performance fewer parts", ["Advanced/Set All To Union"] = "lag parts", ["Advanced/Road Built From"] = "lag parts",
	["Advanced/Reset All Settings"] = "everything reset",
}

-- What Studio does itself, so there's nothing here for it: said over what's found. { what's typed (a pattern; without the words that say nothing), what's said }.
local GONE = "To delete a road, click it and press Delete. Did it meet others? Select those and press Rebuild Selected Roads (their own settings)."
local STUDIO: { { string } } = {
	{ "^undo", "Ctrl+Z takes back what was done last, and Ctrl+Y does it again." }, { "^redo", "Ctrl+Y does again what Ctrl+Z took back." },
	{ "^delete roads?$", GONE }, { "^remove roads?$", GONE },
}

-- The words of a text, in small letters ("Cul-De-Sacs (0 = none)": cul, de, sacs, 0, none). (Each text taken apart once: they're the same ones each time
-- the panel is read. Only ever looked at.)
local apart: { [string]: { string } } = {}
local function wordsOf(text: string): { string }
	local out = apart[text]
	if not out then
		out = {}
		for w in string.gmatch((string.gsub(string.lower(text), "'s?%f[%A]", "")), "%w+") do
			table.insert(out, w)
		end
		apart[text] = out
	end
	return out
end

-- A word without its ending (lights, crossing, parked: light, cross, park).
local function stem(w: string): string
	for _, tail in { "ings", "ing", "ies", "ed", "s" } do
		if #w - #tail >= 3 and string.sub(w, -#tail) == tail and string.sub(w, -2) ~= "ss" then
			return string.sub(w, 1, #w - #tail)
		end
	end
	return w
end

-- How many slips of the finger (a letter wrong, left out, too many, or two swapped) lie between q and the beginning of w; nil: more than `most`.
local function slips(q: string, w: string, most: number): number?
	local n, m = #q, math.min(#w, #q + most)
	local before: { [number]: number }, last: { [number]: number } = {}, {}
	for j = 0, m do
		last[j] = j
	end
	for i = 1, n do
		local now: { [number]: number }, least, a = { [0] = i }, i, string.byte(q, i)
		for j = 1, m do
			local b = string.byte(w, j)
			local d = math.min(last[j] + 1, now[j - 1] + 1, last[j - 1] + (if a == b then 0 else 1))
			if i > 1 and j > 1 and a == string.byte(w, j - 1) and string.byte(q, i - 1) == b then
				d = math.min(d, before[j - 2] + 1)
			end
			now[j], least = d, math.min(least, d)
		end
		if least > most then
			return nil
		end
		before, last = last, now
	end
	local d = math.huge
	for j = math.max(n - most, 0), m do
		d = math.min(d, last[j])
	end
	return if d <= most then d else nil
end

--------------------------------------------------------------------------------
-- Where it goes
--------------------------------------------------------------------------------

-- Sections that show with one choice only: on a tab, the row that has it, and which goes with each.
local WITH: { [string]: any } = {
	Build = { "Build", { ["Ramp Lanes"] = "Highway Ramp" } },
	Road = { "Road Style", { ["Model Template"] = "Model Template" } },
	Bridges = { "Bridge Type", {
		Truss = "Truss", Cantilever = "Cantilever", Arch = "Arch", Suspension = "Suspension", ["Cable-Stayed"] = "Cable-Stayed", ["Custom Bridge"] = "Custom",
	} },
	Tunnels = { "Tunnel Type", { Arch = "Arch", Gallery = "Gallery", Rock = "Rock" } },
	["Road Signs"] = { "Sign", {
		["Speed Limit"] = "Speed Limit Sign", ["Speed Reminder"] = "Speed Reminder Sign", ["Speed Camera"] = "Speed Camera", ["Stop Signs"] = "Stop Sign", ["Yield Signs"] = "Yield Sign",
	} },
}

-- Turns a tab on, and what it needs before it.
local function turnOn(name: string)
	for _, t in Features.LIST do
		if t.name == name and not Features.met(t) then
			turnOn(if type(t.needs) == "table" then t.needs[1] else t.needs)
		end
	end
	if not Features.on(name) then
		Features.set(name, true)
	end
end

-- A row of the panel: its label, and what it's set with (as What You Use has them, too).
local function pair(f: any): (any, any)
	local label: any, control: any = nil, nil
	for _, k in f:GetChildren() do
		if k:IsA("TextLabel") then
			label = label or k
		elseif (k:IsA("TextBox") or k:IsA("TextButton")) and k.Position.X.Scale > 0.5 then
			control = control or k
		end
	end
	return label, control
end

--------------------------------------------------------------------------------
-- What there is
--------------------------------------------------------------------------------

-- What was read off the tabs, all of it: every, its entries in the panel's order, each { kind, name, tab, section, inst (its row, button or heading),
-- value (what it's set with), lesson, pick (a template's: has its list show it) }; names, which words lead where ({ [word] = { [entry] = what it
-- counts } }), and each of those words once (words); said and heard likewise for the notes' ({ [word] = { the entries each is about } }); known:
-- which of those a typed word is like, and how much (see like).
local function nothing(): any
	return { every = {}, names = {}, words = {}, said = {}, heard = {}, known = {} }
end

local function learn(all: any, e: any, text: string, much: number)
	for _, w in wordsOf(text) do
		local at = all.names[w]
		if not at then
			at = {}
			all.names[w] = at
			table.insert(all.words, w)
		end
		if (at[e] or 0) < much then
			at[e] = much
		end
	end
end
-- (a note's text, about the entries in list)
local function about(all: any, text: string, list: { any })
	local seen: any = {}
	for _, w in if #list > 0 then wordsOf(text) else {} do
		if #w > 3 and not seen[w] and not FILLER[w] then
			seen[w] = true
			if not all.said[w] then
				all.said[w] = {}
				table.insert(all.heard, w)
			end
			table.insert(all.said[w], list)
		end
	end
end
-- (what: the choice, or the template, of the row called label)
local function put(all: any, e: any): any
	table.insert(all.every, e)
	e.order, e.main = #all.every, {}
	local name: string = e.what or e.name
	local plain = string.gsub(name, "%b()", " ")
	for _, w in wordsOf(plain) do
		if not FILLER[w] then
			table.insert(e.main, w)
		end
	end
	learn(all, e, name, ASIDE)
	learn(all, e, plain, NAME)
	learn(all, e, (e.tab or "") .. " " .. (e.section or "") .. " " .. (e.label or ""), PLACE)
	if not e.what then
		learn(all, e, ROWS[(e.tab or "") .. "/" .. (string.match(plain, "^(.-)%s*$") or "")] or "", CALLED)
	end
	return e
end
-- What a row's list has to pick from. kinds: the list of the row over it, where that says which kind of template it is.
local function choices(all: any, row: any, how: any, kinds: any)
	local template = string.find(row.name, "Template", 1, true) ~= nil
	local function one(what: string, section: string?, pick: () -> ())
		put(all, {
			kind = if template then "template" else "choice", what = what, label = row.name, name = if template then what else row.name .. ": " .. what,
			tab = row.tab, section = section, top = row.top, inst = row.inst, pick = if template then pick else nil,
		})
	end
	if kinds and template then
		for _, kind in kinds.names() do
			for _, t in SettingTemplates.all(SettingTemplates.KINDS[kind]) do
				local name = t.name .. (if t.own then " (yours)" else "")
				one(name, kind, function()
					kinds.set(kind)
					how.set(name)
				end)
			end
		end
		return
	end
	for _, name in how.names() do
		if not DULL[name] then
			one(if how.entry then how.entry(name) else name, row.section, function()
				how.set(name)
			end)
		end
	end
end

-- Reads what stands on `at`, a tab's page or part of it. long: each note's whole text, by its label.
local function walk(all: any, tabs: any, long: any, at: any, tab: string, section: string?, top: string?)
	-- (since: what stands over the next note: that's about those)
	local since: { any }, kinds: any = {}, nil
	for _, c in at:GetChildren() do
		if c:IsA("TextLabel") or c.Name == "Note" then
			local l = if c.Name == "Note" then c:FindFirstChildOfClass("TextLabel") else c
			about(all, long[l] or l.Text, since)
			since = {}
		elseif c:IsA("TextButton") and c.Text ~= "" then
			table.insert(since, put(all, { kind = "button", name = c.Text, tab = tab, section = section, top = top, inst = c }))
		elseif c:IsA("GuiObject") and c.Name ~= "Top" and c.Name ~= "Heading" and c.Name ~= "List" and c.Name ~= "Listed" then
			local heading, rows = c:FindFirstChild("Heading"), c:FindFirstChild("Rows")
			local label, control = pair(c)
			if heading and rows then
				local title: string = heading:FindFirstChild("Title").Text
				-- (one called as its tab is that tab)
				if title ~= tab then
					put(all, { kind = "section", name = title, tab = tab, section = section, top = top or title, inst = heading, rows = rows })
				end
				walk(all, tabs, long, rows, tab, if section then section .. " > " .. title else title, top or title)
			elseif label and control then
				local e = put(all, { kind = "setting", name = label.Text, tab = tab, section = section, top = top, inst = c, value = control })
				table.insert(since, e)
				local how = tabs.lists[control]
				if how and e.name == "Template For" then
					kinds = how
				elseif how and not string.find(e.name, "Material", 1, true) then
					choices(all, e, how, kinds)
				end
			else
				walk(all, tabs, long, c, tab, section, top)
			end
		end
	end
end
-- What reading all there is takes, a tab at a time: { all (what's read by then), steps (what's to be called, in turn), at (which is next) }.
local function reading(tabs: any): any
	local all, long: any, steps: { () -> () } = nothing(), {}, {}
	for _, n in tabs.notes.list do
		long[n.label] = n.short .. " " .. n.text
	end
	for _, tab in tabs.names do
		table.insert(steps, function()
			local page = tabs.pages[tab]
			local function whole()
				put(all, { kind = "tab", name = tab, tab = tab, inst = page })
				walk(all, tabs, long, page, tab, nil, nil)
			end
			-- (a row of it that stands over a list now is back in its place meanwhile: see near in Places)
			for _, one in if tabs.places then tabs.places.often else {} do
				if one.home:IsDescendantOf(page) then
					tabs.places.asLaid(whole)
					return
				end
			end
			whole()
		end)
	end
	table.insert(steps, function()
		for _, lesson in if tabs.tutorial then tabs.tutorial.lessons else {} do
			local e = put(all, { kind = "lesson", name = lesson.title, section = lesson.group, lesson = lesson })
			learn(all, e, lesson.words or "", LESSON)
			about(all, lesson.found, { e })
		end
	end)
	return { all = all, steps = steps, at = 1 }
end

--------------------------------------------------------------------------------
-- What's meant
--------------------------------------------------------------------------------

-- Every word there is that typed word q may stand for, and how surely: itself, one it begins, one that only ends otherwise; with none such, one it's a
-- slip or two away from.
local function like(all: any, q: string): any
	if all.known[q] then
		return all.known[q]
	end
	local out: any, some = {}, false
	local n, root = #q, stem(q)
	for _, list in { all.words, all.heard } do
		for _, w: string in list do
			local how = 0
			if w == q then
				how = 1
			elseif string.sub(w, 1, n) == q then
				how = 0.65 + 0.3 * n / #w
			elseif #root >= 3 and #w <= n + 3 and string.sub(w, 1, #root) == root then
				how = if stem(w) == root then 0.95 else 0.6
			end
			if how > 0 then
				out[w], some = how, true
			end
		end
	end
	if not some and n >= 4 then
		for _, w: string in all.words do
			local d = slips(q, w, if n >= 8 then 2 else 1)
			if d then
				out[w] = 0.8 - 0.15 * d - 0.1 * math.abs(#w - n) / #w
			end
		end
	end
	all.known[q] = out
	return out
end

-- Typed word w, with what else it may stand for: { [word] = how surely }.
local function stands(all: any, w: string): any
	local options: any, root = { [w] = 1 }, stem(w)
	local lost = #w >= 5 and next(like(all, w)) == nil
	for word, others in SAME do
		local sure = 0
		if word == w or word == root then
			sure = 0.9
		elseif #w >= 4 and string.sub(word, 1, #w) == w then
			sure = 0.8
		elseif lost and slips(w, word, 1) then
			sure = 0.7
		end
		for _, other in if sure > 0 then wordsOf(others) else {} do
			options[other] = math.max(options[other] or 0, sure)
		end
	end
	return options
end
-- What was typed: each word of it that says something, so.
local function asked(all: any, text: string): { any }
	local typed = " " .. table.concat(wordsOf(text), " ") .. " "
	for _, p in PHRASES do
		typed = (string.gsub(typed, " " .. p[1] .. " ", " " .. p[2] .. " "))
	end
	local list: { string }, every = {}, wordsOf(typed)
	for _, w in every do
		if not FILLER[w] then
			table.insert(list, w)
		end
	end
	local out: { any } = {}
	for _, w in if #list > 0 then list else every do
		local options = stands(all, w)
		-- (two written as one: speedbump, bikelane)
		local alone = next(like(all, w)) == nil
		for other in options do
			alone = alone and other == w
		end
		if alone then
			for k = 3, #w - 3 do
				local a, b = string.sub(w, 1, k), string.sub(w, k + 1)
				if all.names[a] and (all.names[b] or all.names[b .. "s"]) then
					table.insert(out, stands(all, a))
					options = stands(all, b)
					break
				end
			end
		end
		table.insert(out, options)
	end
	return out
end

local NOTHING = { nil, false } :: any
-- Why an entry won't show though its tab is open: the tab to turn on again first; or what goes with it and isn't set ({ tab, label, choice }; {}:
-- something). Neither: it shows. gone: what's hidden with a tab it's about; within: the same of what the entries asked about before lie in, as found then
-- ({ [frame] = { its gone, whether any of it is hidden } }: hundreds lie in the same few).
local function hidden(tabs: any, e: any, gone: any, within: any): (string?, any)
	if e.lesson then
		return if tabs.tutorial.offered(e.lesson) then nil else e.lesson.tabs[1], nil
	elseif not Features.on(e.tab) then
		return e.tab, nil
	end
	local page = tabs.pages[e.tab]
	local function look(at: any): any
		if not at or at == page then
			return NOTHING
		elseif not within[at] then
			local over = look(at.Parent)
			within[at] = { gone[at] or over[1], over[2] or (not at.Visible and at.Name ~= "Rows" and at.Name ~= "Aside") }
		end
		return within[at]
	end
	local found = look(e.inst)
	if found[1] then
		return found[1], nil
	end
	local why: any = if found[2] then {} else nil
	local with = WITH[e.tab]
	if why and with and with[2][e.top] then
		why = { e.tab, with[1], with[2][e.top] }
	elseif not tabs.buttons[e.tab].Visible or (why and Config.S.Style ~= "Generated") then
		why = { "Road", "Road Style", "Generated" }
	end
	return nil, why
end

-- What each entry counts for what was typed (wanted: see asked): { [entry] = { score, hits (how many of the words) } }, the most words any has, and how
-- surely each word there is was meant.
local function count(all: any, wanted: { any }): (any, number, any)
	local counts: any, most, got: any = {}, 0, {}
	for _, options in wanted do
		local best: any = {}
		for word, sure in options do
			for w, how in like(all, word) do
				local much = sure * how
				got[w] = math.max(got[w] or 0, much)
				for e, n in all.names[w] or {} do
					best[e] = math.max(best[e] or 0, n * much)
				end
				for _, group in all.said[w] or {} do
					for _, e in group do
						best[e] = math.max(best[e] or 0, NOTE * much)
					end
				end
			end
		end
		for e, n in best do
			local at = counts[e] or { 0, 0 }
			at[1] += n
			at[2] += 1
			counts[e], most = at, math.max(most, at[2])
		end
	end
	return counts, most, got
end

-- What's found for a text, best first, at most MOST: entries, each now with off (the tab to turn on for it) and why (see hidden).
local function search(all: any, tabs: any, text: string): { any }
	local wanted = asked(all, text)
	local counts, most, got = count(all, wanted)
	local gone: any = {}
	for of, inst in tabs.elsewhere or {} do
		if not Features.shows(of) then
			gone[inst] = if type(of.tab) == "table" then of.tab[1] else of.tab
		end
	end
	local list: { any }, shown: any, within: any = {}, {}, {}
	for e, n in counts do
		if n[2] == most then
			-- (how much of its name was asked for)
			local part = 0
			for _, w in e.main do
				part += got[w] or 0
			end
			e.off, e.why = hidden(tabs, e, gone, within)
			e.score = n[1] / #wanted + 8 * part / math.max(#e.main, 1) + RATHER[e.kind]
			if e.why then
				e.score -= 3
			elseif e.off then
				-- (but the tab itself: before the switch for it on the Advanced tab)
				e.score -= if e.kind == "tab" then 0 else 1
			else
				shown[e.name] = true
			end
			table.insert(list, e)
		end
	end
	local function first(a: any, b: any): boolean
		return if a.score ~= b.score then a.score > b.score else a.order < b.order
	end
	-- (a single letter finds over a thousand: those too far behind the best to stay, see below, aren't put in order first)
	local best = list[1]
	for _, e in list do
		best = if first(e, best) then e else best
	end
	if best and not best.why then
		local near = {}
		for _, e in list do
			if e.score >= math.max(best.score * 0.3, 0) then
				table.insert(near, e)
			end
		end
		list = near
	end
	table.sort(list, first)
	-- (many of one name, as Your Own Models: the rest of them after others; and none that's hidden where the same shows elsewhere)
	local times: any = {}
	for _, e in list do
		e.score -= 1.5 * (times[e.name] or 0) + (if e.why and shown[e.name] then 100 else 0)
		times[e.name] = (times[e.name] or 0) + 1
	end
	table.sort(list, first)
	-- (nor what's far behind the best: a word of its note alone, say)
	while #list > MOST or (#list > 0 and list[#list].score < math.max(list[1].score * 0.3, 0)) do
		table.remove(list)
	end
	return list
end

--------------------------------------------------------------------------------
-- The field, and what's found
--------------------------------------------------------------------------------

-- The finder of a panel. ui: its widget, tabs (pages, buttons, notes, folds, lists, show; and, by the time somebody types, elsewhere, tutorial and
-- say), scroll (the pages' frame), theme and newLabel, all as the panel has them. Returns it: search(text), go(entry), close().
function Finder.new(ui: any): any
	local tabs, scroll, theme, newLabel = ui.tabs, ui.scroll, ui.theme, ui.newLabel
	local TextService = game:GetService("TextService")
	local C = Enum.StudioStyleGuideColor
	-- all: what there is, as it was read last; on: whether what's found stands there; list: that; gen: which outline is the latest
	local M: any = { all = nothing(), on = false, list = {}, gen = 0 }
	Finder.F = M

	-- (job: what's being read, see reading. go: goes on with it, till `till` or its end, as os.clock has it)
	local job: any = nil
	local function go(till: number?)
		local mine = job
		while mine and job == mine do
			local step = mine.steps[mine.at]
			if not step then
				M.all, job = mine.all, nil
				return
			end
			mine.at += 1
			step()
			if till and os.clock() > till then
				return
			end
		end
	end
	-- (all of it, or what's left of it, at once)
	local function read(afresh: boolean)
		if not job and afresh then
			job = reading(tabs)
		end
		go(nil)
	end
	function M.search(text: string): { any }
		read(#M.all.every == 0)
		return search(M.all, tabs, text)
	end
	Finder.search = M.search

	local strip = Instance.new("Frame")
	strip.Name = "Find"
	strip.Size = UDim2.new(1, 0, 0, HIGH)
	strip.BorderSizePixel = 0
	-- (over the line round the tabs' bar)
	strip.ZIndex = 2
	theme(strip, "BackgroundColor3", C.MainBackground)
	local box = Instance.new("TextBox")
	box.Name = "Box"
	box.Position, box.Size = UDim2.fromOffset(6, 6), UDim2.new(1, -12, 0, 22)
	box.ZIndex = 2
	box.Font = Enum.Font.SourceSans
	box.TextSize = 14
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.BorderSizePixel = 1
	box.ClearTextOnFocus = false
	box.Text, box.PlaceholderText = "", "Find A Setting"
	theme(box, "TextColor3", C.MainText)
	theme(box, "BorderColor3", C.Border)
	theme(box, "BackgroundColor3", C.InputFieldBackground)
	local side = Instance.new("UIPadding")
	side.PaddingLeft, side.PaddingRight = UDim.new(0, 23), UDim.new(0, 22)
	side.Parent = box
	-- (a looking glass, in the padding on its left)
	local ring = Instance.new("Frame")
	ring.Name = "Glass"
	ring.BackgroundTransparency = 1
	ring.Position, ring.Size = UDim2.fromOffset(-16, 6), UDim2.fromOffset(8, 8)
	ring.ZIndex = 3
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = ring
	local line = Instance.new("UIStroke")
	line.Thickness = 1.5
	theme(line, "Color", C.DimmedText)
	line.Parent = ring
	ring.Parent = box
	local grip = Instance.new("Frame")
	grip.Name = "Grip"
	grip.BorderSizePixel = 0
	grip.Position, grip.Size = UDim2.fromOffset(-9, 14), UDim2.fromOffset(5, 2)
	grip.Rotation = 45
	grip.ZIndex = 3
	theme(grip, "BackgroundColor3", C.DimmedText)
	grip.Parent = box
	-- (and what puts it all away, in that on its right)
	local away = Instance.new("TextButton")
	away.Name = "Clear"
	away.Text = "\u{D7}"
	away.Font = Enum.Font.SourceSansSemibold
	away.TextSize = 18
	away.BackgroundTransparency = 1
	away.Position, away.Size = UDim2.fromScale(1, 0), UDim2.fromOffset(22, 22)
	away.ZIndex = 3
	away.Visible = false
	theme(away, "TextColor3", C.MainText)
	away.Parent = box
	box.Parent = strip
	strip.Parent = ui.widget

	local found = Instance.new("ScrollingFrame")
	found.Name = "Found"
	found.Visible = false
	found.BorderSizePixel = 0
	found.ScrollBarThickness = 6
	found.CanvasSize = UDim2.new()
	found.AutomaticCanvasSize = Enum.AutomaticSize.Y
	found.ScrollingDirection = Enum.ScrollingDirection.Y
	theme(found, "BackgroundColor3", C.MainBackground)
	local down = Instance.new("UIListLayout")
	down.SortOrder = Enum.SortOrder.LayoutOrder
	down.Padding = UDim.new(0, 3)
	down.Parent = found
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 8), UDim.new(0, 14)
	inset.PaddingTop, inset.PaddingBottom = UDim.new(0, 6), UDim.new(0, 8)
	inset.Parent = found
	local head = newLabel("", false, C.SubText)
	head.Name = "Head"
	head.Size, head.AutomaticSize = UDim2.fromScale(1, 0), Enum.AutomaticSize.Y
	head.Parent = found
	found.Parent = ui.widget
	-- (where they lie: see tabs.lay in Places)
	M.strip, M.found = strip, found

	-- The rows, made as they're needed and used again: { button, name, value, place, entry }.
	local pool: { any } = {}
	local function rowAt(k: number): any
		if pool[k] then
			return pool[k]
		end
		local b = Instance.new("TextButton")
		b.Name, b.Text = "Result", ""
		b.LayoutOrder = k
		b.Size = UDim2.new(1, 0, 0, 36)
		b.BorderSizePixel = 0
		theme(b, "BackgroundColor3", C.CategoryItem)
		local function lineOf(name: string, y: number, color: any): any
			local l = newLabel("", false, color)
			l.Name = name
			l.TextWrapped, l.TextTruncate = false, Enum.TextTruncate.AtEnd
			l.Position, l.Size = UDim2.fromOffset(6, y), UDim2.new(1, -12, 0, 15)
			l.Parent = b
			return l
		end
		-- (place: dimmer than its name, not as dim as a note: it has to be read; off: the same, as a link)
		local r: any = {
			button = b, name = lineOf("Name", 3, nil), value = lineOf("Value", 3, nil), place = lineOf("Where", 18, nil), off = lineOf("Off", 18, C.LinkText),
		}
		r.place.TextTransparency, r.place.TextSize, r.off.TextSize = 0.25, 13, 13
		r.value.TextXAlignment = Enum.TextXAlignment.Right
		b.MouseButton1Click:Connect(function()
			M.go(r.entry)
		end)
		b.Parent = found
		pool[k] = r
		return r
	end

	-- What a thing is set to, or how far one is with a lesson.
	local function valueOf(e: any): string
		if e.lesson then
			local T = tabs.tutorial
			local at = T.place(e.lesson)
			return if at then string.format("Step %d of %d", T.number(e.lesson, at)) elseif T.kept.done[e.lesson.id] then "Done" else ""
		end
		local text = if e.kind == "setting" and e.value then e.value.Text else ""
		return string.match(text, "^< (.*) >$") or text
	end
	local function placeOf(e: any): string
		local place = if e.tab then Places.of(e.tab) else ""
		-- (of a group in a section, just the group: it's called so on that tab alone)
		local section = if e.section then string.match(e.section, "([^>]+)$") else nil
		local at = if e.lesson then "Lesson: " .. e.section
			elseif e.kind == "tab" then "In " .. place
			else (if e.kind == "button" then "Button: " elseif e.kind == "template" then "Template: " else "")
				.. (if place == e.tab then "" else place .. " > ") .. e.tab
				.. (if section and e.section ~= e.tab then " > " .. string.gsub(section, "^%s+", "") else "")
		-- (what's off first: the end of a long line is cut off in a narrow panel)
		return (if e.off then (if e.off == e.tab then "Turned" else e.off .. " turned") .. " off: turn it on. " else "") .. at
			.. (if e.why and e.why[1] then string.format(" (with %s: %s)", e.why[2], e.why[3])
			else "")
	end

	local function paint()
		M.list = M.search(box.Text)
		head.Text = if #M.list == 0 then "Nothing found. Try another word, or just how it begins."
			elseif #M.list == MOST then string.format("The first %d found", MOST)
			else #M.list .. " found"
		local typed = {}
		for _, w in wordsOf(box.Text) do
			if not FILLER[w] then
				table.insert(typed, w)
			end
		end
		for _, own in STUDIO do
			if string.find(table.concat(typed, " "), own[1]) then
				head.Text = own[2] .. "\n" .. head.Text
				break
			end
		end
		for k, e in M.list do
			local r = rowAt(k)
			local value = valueOf(e)
			local wide = if value == "" then 0
				else math.min(math.ceil(TextService:GetTextSize(value, 14, Enum.Font.SourceSans, Vector2.new(1000, 100)).X) + 2, 120)
			r.entry = e
			r.name.Text, r.value.Text = e.name, value
			r.name.Size = UDim2.new(1, -12 - (if wide > 0 then wide + 8 else 0), 0, 15)
			r.value.Position, r.value.Size = UDim2.new(1, -6 - wide, 0, 3), UDim2.fromOffset(wide, 15)
			r.place.Visible, r.off.Visible = e.off == nil, e.off ~= nil
			r.place.Text, r.off.Text = placeOf(e), placeOf(e)
			r.button.Visible = true
		end
		for k = #M.list + 1, #pool do
			pool[k].button.Visible = false
		end
		found.CanvasPosition = Vector2.new(0, 0)
	end
	-- (the column says how many there are in each place)
	local function tell(on: boolean)
		local counts: { [string]: number } = {}
		for _, e in if on then M.list else {} do
			if e.tab then
				counts[Places.of(e.tab)] = (counts[Places.of(e.tab)] or 0) + 1
			end
		end
		if tabs.places then
			tabs.places.found(on, counts)
		end
	end
	-- (all of it read as the field is clicked, so the first letter doesn't wait for it: a little of it in each frame, so nothing else does)
	local ready = false
	box.Focused:Connect(function()
		if M.on then
			return
		end
		local mine = reading(tabs)
		job, ready = mine, true
		while job == mine do
			go(os.clock() + SLICE)
			if job == mine then
				task.wait()
			end
		end
	end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		local on = string.find(box.Text, "%S") ~= nil
		away.Visible = box.Text ~= ""
		if on and not M.on then
			-- (a list left open on the page closes, as when its tab goes out of sight)
			if tabs.closeList then
				tabs.closeList()
			end
			read(not ready)
			ready = false
			tabs.places.away()
		end
		if on then
			paint()
		end
		if on or M.on then
			M.on, found.Visible = on, on
			tell(on)
		end
	end)
	-- Looks for something again.
	function M.again(text: string)
		box.Text = text
	end
	-- The page as it was.
	function M.close()
		if box.Text ~= "" then
			box.Text = ""
		end
	end
	away.MouseButton1Click:Connect(M.close)
	-- (Enter goes to the first; Esc puts it away)
	box.FocusLost:Connect(function(enter: boolean, input: any)
		job, ready = nil, false
		if enter and M.on and M.list[1] then
			M.go(M.list[1])
		elseif input and input.KeyCode == Enum.KeyCode.Escape then
			M.close()
		end
	end)
	-- (and so does any tab that's opened)
	local show = tabs.show
	function tabs.show(name: string, part: string?)
		M.close()
		show(name, part)
	end

	-- Unfolds what inst lies in, brings it in sight and outlines it for a moment (nil: nothing's outlined any more); all: it and what else on its page is
	-- outlined with it.
	local strokes: { any } = {}
	local function mark(inst: any, all: { any }?)
		M.gen += 1
		local gen = M.gen
		for _, s in strokes do
			s:Destroy()
		end
		table.clear(strokes)
		if not inst then
			return
		end
		tabs.folds.reveal(inst)
		for _, one in all or { inst } do
			local s = Instance.new("UIStroke")
			s.Name = "FoundHighlight"
			s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			s.Color = settings().Studio.Theme:GetColor(C.LinkText)
			s.Thickness = 2
			s.Parent = one
			table.insert(strokes, s)
		end
		task.spawn(function()
			-- (the page is laid out over the next few frames)
			for _ = 1, 3 do
				task.wait()
				if M.gen ~= gen then
					return
				end
				local y, h = scroll.CanvasPosition.Y, scroll.AbsoluteWindowSize.Y
				local top = inst.AbsolutePosition.Y - scroll.AbsolutePosition.Y + y
				if top < y or top + inst.AbsoluteSize.Y > y + h - 30 then
					scroll.CanvasPosition = Vector2.new(0, math.max(top - 40, 0))
				end
			end
			task.wait(STAYS)
			if M.gen == gen then
				mark(nil)
			end
		end)
	end

	-- Shows where on the page that's open the fields with these labels are: the first brought in sight, the others outlined with it (see RoadStrip,
	-- RailStrip, BridgeStrip).
	function M.point(labels: { string })
		local rows: { any } = {}
		local page = tabs.pages[tabs.current]
		-- (a label of several sections - Hanger Spacing, of an arch and of a suspension bridge: in the one that's there now)
		local function there(at: any): boolean
			while at ~= page do
				if not at.Visible and at.Name ~= "Rows" then
					return false
				end
				at = at.Parent
			end
			return true
		end
		for _, label in labels do
			for _, d in page:GetDescendants() do
				if d:IsA("TextLabel") and d.Text == label and d.Parent.Name ~= "Heading" and d.Parent:IsA("Frame") and there(d) then
					table.insert(rows, d.Parent)
					break
				end
			end
		end
		mark(rows[1], rows)
	end

	-- Goes to one of those found: a lesson starts; the tab of anything else opens, its row outlined (turned on again first, if it was off). What shows
	-- only with another choice made: to the row with that choice.
	function M.go(e: any)
		local off, why = e.off, e.why
		-- (the line over the page leads back here)
		local text = box.Text
		if off then
			turnOn(off)
			tabs.say(string.format("The %s page is on again, as you left it.", off))
			if not e.lesson then
				off, why = hidden(tabs, e, {}, {})
			end
		end
		M.close()
		if e.lesson then
			tabs.tutorial.pick(e.lesson)
		elseif why then
			tabs.show(why[1] or e.tab)
			local row = nil
			for _, other in M.all.every do
				if not row and other.kind == "setting" and other.tab == why[1] and other.name == why[2] then
					row = other.inst
				end
			end
			tabs.say(if row then string.format("%s shows once %s is %s.", e.name, why[2], why[3]) else e.name .. " doesn't show with what's set now.")
			mark(row)
		else
			tabs.show(e.tab)
			if e.pick then
				e.pick()
				tabs.say(string.format("'%s' is picked in %s: the button under it uses it.", e.what, e.label))
			end
			-- (a section: opened, its heading outlined)
			local first = if e.rows then e.rows:FindFirstChildOfClass("Frame") or e.rows:FindFirstChildOfClass("TextButton") else nil
			if first then
				tabs.folds.reveal(first)
			end
			mark(if e.kind == "tab" then nil else e.inst)
		end
		if tabs.places and not e.lesson then
			tabs.places.back(text)
		end
	end

	return M
end

return Finder
