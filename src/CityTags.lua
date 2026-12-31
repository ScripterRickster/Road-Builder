--[[
	CityTags: What OpenStreetMap says of a street, in Road Builder's own settings (Import City tab, see CityData in CitySource). A tag is a
	key and a value, both texts, as somebody typed them (lanes = "2;3", width = 12'6"): nothing here trusts them. What can't be read counts as
	missing, and nothing throws.
	Nearly all of it is tables: what a street of each class is like where the map doesn't say (CLASSES), how each country drives (LIMITS, LEFT,
	MPH, AMERICAN), what the values mean, where each thing is looked for (LOOK: the tag for that side or way first, then the one for both, the
	plain one, older ways of writing it), and what's left out and why (WHY). The functions only look things up in them:
	  how(set, data)			what goes for a whole city: the tab's choices in the panel's settings `set`, and the country CityData is from
	  way(tags, how, beside)	a way: what it is and the settings a road of it has; beside: { { tags, turned } }, the same street next door
								(its name and class, end to end with it), the nearest first; turned: drawn the other way round
	  node(tags, how)			a dot: lights, a sign, a crosswalk, a bump, a cul-de-sac, a stop, a level crossing
	  relation(tags)			a lot or a square drawn as one, a rule about turning
  looks(code)				what lines, signs, level crossings and traffic lights are like in a country (lights: by its template, see SettingTemplates)
	  fit(what, how)			its Width, after its settings were changed
	  turned, joined, ring		what a way is walked along the other way, two one-way halves as one road, and ways that make a roundabout
	  differing(set, panel)		only what isn't the panel's
	What a street's settings are, each with where it comes from (what.from[key], one of FROM), is said at `street` below.
]]

local Config = require(script.Parent.Config)
local Lanes = require(script.Parent.Lanes)
local Mirror = require(script.Parent.Mirror)
local SettingTemplates = require(script.Parent.SettingTemplates)

local CITY = Config.CITY
local DEFAULTS = Config.DEFAULTS

local CityTags: any = {}

-- Where a value comes from, as the panel says it.
CityTags.FROM = {
	tagged = "on the map",
	beside = "as the same street next door",
	country = "as in that country",
	guess = "a guess from the kind of street it is",
	missing = "the map doesn't say",
	choice = "as chosen on this page",
}

-- Why something isn't built, or not all of it: words to go after its name.
CityTags.WHY = {
	path = "a path away from the streets",
	steps = "steps",
	square = "a square: only streets are built",
	lot = "a parking lot with no lane on the map: stalls go along a lot's lanes",
	driveway = "a driveway: only its way through the sidewalk is built",
	unbuilt = "not built yet, or not there any more",
	raceway = "a race track",
	other = "a kind of road there's nothing like here",
	service = "a service road: those are turned off",
	driveways = "a driveway: those are turned off, or there are no sidewalks for them to go through",
	rails = "a railway: those are turned off",
	trams = "a tram line: those are turned off",
	subway = "an underground railway",
	uneven = "more lanes one way than the other: built with the smaller number both ways",
	bus = "a bus or carpool lane: there's no lane beside it for other cars",
	against = "a bike lane against the traffic: too narrow to go both ways",
	kerb = "parking up on the sidewalk",
	calming = "an island, a chicane, a narrowing or rumble strips",
	lamp = "a street lamp: street furniture is turned off",
	flashing = "a light that only flashes",
	walkLights = "lights for a crosswalk alone: only the crosswalk is built",
	turns = "a rule about turning: AI cars may turn there",
}

--------------------------------------------------------------------------------
-- What there is to look up
--------------------------------------------------------------------------------

-- What a street of each class is like where the map doesn't say: rank (what runs through where two meet: the higher), how many lanes (two-way,
-- and one-way), how wide one is (meters), whether it has sidewalks, the speed limit (mph, km/h) and which of a country's limits is its (see
-- LIMITS); plain: no center line; bare: no lines at all; shoulder: an emergency lane on the outside; oneway: without saying so; off: no AI cars;
-- allow: whose alone; surface: as SURFACES has it.
CityTags.CLASSES = {
	motorway = { rank = 9, lanes = 4, one = 2, lane = 3.7, speed = { 65, 120 }, limit = 3, shoulder = true, oneway = true },
	trunk = { rank = 8, lanes = 2, one = 2, lane = 3.6, speed = { 55, 90 }, limit = 2 },
	primary = { rank = 7, lanes = 2, one = 1, lane = 3.5, walks = true, speed = { 40, 50 }, limit = 1 },
	secondary = { rank = 6, lanes = 2, one = 1, lane = 3.4, walks = true, speed = { 35, 50 }, limit = 1 },
	tertiary = { rank = 5, lanes = 2, one = 1, lane = 3.2, walks = true, speed = { 30, 50 }, limit = 1 },
	unclassified = { rank = 4, lanes = 2, one = 1, lane = 3, walks = true, speed = { 25, 50 }, limit = 1, plain = true },
	residential = { rank = 4, lanes = 2, one = 1, lane = 3, walks = true, speed = { 25, 50 }, limit = 1, plain = true },
	road = { rank = 4, lanes = 2, one = 1, lane = 3, walks = true, speed = { 25, 50 }, limit = 1, plain = true },
	busway = { rank = 4, lanes = 2, one = 1, lane = 3.5, speed = { 30, 50 }, limit = 1, allow = "Buses And Taxis" },
	living_street = { rank = 3, lanes = 2, one = 1, lane = 2.75, speed = { 15, 20 }, limit = 4, bare = true },
	pedestrian = { rank = 2, lanes = 2, one = 1, lane = 2.75, speed = { 15, 20 }, limit = 4, bare = true, off = true, surface = "paving_stones" },
	service = { rank = 2, lanes = 1, one = 1, lane = 3.5, speed = { 10, 20 }, bare = true },
	alley = { rank = 1.5, lanes = 1, one = 1, lane = 3, speed = { 10, 20 }, bare = true },
	parking_aisle = { rank = 1, lanes = 2, one = 1, lane = 2.8, speed = { 10, 20 }, bare = true },
	track = { rank = 1, lanes = 1, one = 1, lane = 3, speed = { 10, 20 }, bare = true, surface = "unpaved" },
}
-- Ways that are no street, by highway=... and service=...: why they aren't, or what they are instead.
CityTags.LEFT_OUT = {
	footway = "path", path = "path", cycleway = "path", bridleway = "path", corridor = "path", via_ferrata = "path", ladder = "path", steps = "steps",
	construction = "unbuilt", proposed = "unbuilt", planned = "unbuilt", abandoned = "unbuilt", disused = "unbuilt", razed = "unbuilt", no = "unbuilt",
	raceway = "raceway", bus_guideway = "other", escape = "other", emergency_bay = "other", rest_area = "other", services = "other",
	elevator = "other", platform = "other",
}
CityTags.SERVICE = {
	alley = "alley", parking_aisle = "aisle", driveway = "driveway", ["drive-through"] = "driveway", emergency_access = "driveway",
}
-- Railways, by railway=...: what each is here ("no": why it isn't built is in WHY).
CityTags.RAILWAYS = {
	rail = { kind = "track" }, light_rail = { kind = "track" }, narrow_gauge = { kind = "track" }, preserved = { kind = "track" },
	tram = { kind = "tram" }, platform = { kind = "platform" }, subway = { no = "subway" }, construction = { no = "unbuilt" },
	proposed = { no = "unbuilt" }, abandoned = { no = "unbuilt" }, disused = { no = "unbuilt" }, razed = { no = "unbuilt" },
}

local function set(codes: string): { [string]: boolean }
	local out = {}
	for code in string.gmatch(codes, "%S+") do
		out[code] = true
	end
	return out
end
-- The countries (ISO 3166's two letters) that drive on the left; whose limits are in mph; and those with wider lanes, yellow center lines and
-- lights on arms over the road.
CityTags.LEFT = set("AG AI AU BB BD BM BN BS BT BW CY DM FJ FK GB GD GG GY HK ID IE IM IN JE JM JP KE KI KN KY LC LK LS MO MS MT MU MV MW MY MZ NA "
	.. "NP NR NZ PG PK SB SC SG SH SR SZ TC TH TL TO TT TV TZ UG VC VG VI WS ZA ZM ZW")
CityTags.MPH = set("US GB PR VI GU AS MP IM JE GG")
CityTags.AMERICAN = set("US CA PR")
-- Whose traffic lights are built in a country with no template of its own for them (Traffic Lights page, see SettingTemplates.countryLights): the nearest's.
-- Not here: the rest of those that drive on the left: the United Kingdom's; everybody else, the rest of Europe first of all: Europe's ("EU").
CityTags.LIGHTS_AS = {}
for like, codes in {
	US = "AS GU MP PR UM VI", MX = "BZ CR CU DO GT HN HT NI PA SV", BR = "AR BO CL CO EC PE PY UY VE", GB = "GI", NL = "AW BQ CW SR SX",
	AU = "FJ KI NR PG SB TO TV VU WS", HK = "MO", SG = "ID TL", CN = "KH KP LA MM MN TH VN", RU = "KG KZ TJ TM UZ",
	TR = "AE AF AM AZ BH EG GE IL IQ IR JO KW LB OM PS QA SA SY YE",
	FR = "BF BI BJ BL CD CF CG CI CM DJ DZ GA GF GN GP KM MA MF MG ML MQ MR NC NE PF PM RE RW SN TD TG TN WF YT",
} do
	for code in set(codes) do
		CityTags.LIGHTS_AS[code] = like
	end
end
-- (Quebec, whose lights are its own, where a map of Canada doesn't say it's there: places well inside it, { south, west, north, east })
local QUEBEC = {
	{ 45.02, -74.25, 47.6, -71.55 }, { 45.7, -75.9, 47.6, -74.25 }, { 45.9, -71.55, 47.6, -70.45 }, { 47.6, -79.4, 48.1, -69.3 }, { 48.1, -79.4, 51.9, -64.2 },
}
-- Speed limits where no sign says another (OpenStreetMap's wiki: Default speed limits; those in most maps): in a town, outside one, on a
-- motorway, on a living street; km/h, or mph (MPH). Not here: ANY's.
CityTags.LIMITS = {
	ANY = { 50, 90, 120, 20 }, US = { 25, 55, 65, 15, byClass = true }, CA = { 50, 80, 100, 20 }, GB = { 30, 60, 70, 20 }, AT = { 50, 100, 130, 10 },
	AU = { 50, 100, 110, 10 }, BE = { 50, 70, 120, 20 }, BG = { 50, 90, 140, 20 }, BR = { 40, 80, 110, 20 }, CH = { 50, 80, 120, 20 },
	CZ = { 50, 90, 130, 20 }, DE = { 50, 100, 130, 10 }, DK = { 50, 80, 130, 15 }, EE = { 50, 90, 110, 20 }, ES = { 50, 90, 120, 20 },
	FI = { 50, 80, 120, 20 }, FR = { 50, 80, 130, 20 }, GR = { 50, 90, 130, 20 }, HR = { 50, 90, 130, 10 }, HU = { 50, 90, 130, 20 },
	IE = { 50, 80, 120, 20 }, IT = { 50, 90, 130, 20 }, JP = { 40, 60, 100, 20 }, KR = { 50, 80, 100, 20 }, NL = { 50, 80, 100, 15 },
	NO = { 50, 80, 110, 15 }, NZ = { 50, 100, 100, 10 }, PL = { 50, 90, 140, 20 }, PT = { 50, 90, 120, 20 }, RO = { 50, 90, 130, 20 },
	RU = { 60, 90, 110, 20 }, SE = { 50, 70, 110, 10 }, SK = { 50, 90, 130, 20 }, TR = { 50, 90, 120, 20 }, UA = { 50, 90, 130, 20 },
	ZA = { 60, 100, 120, 30 },
}
-- (which of those a zone in a tag is, as in maxspeed=RO:urban; or a limit of its own, in mph)
CityTags.ZONES = {
	urban = 1, builtup = 1, town = 1, residential = 1, rural = 2, trunk = 2, expressway = 2, motorway = 3, livingstreet = 4, walk = 4, bicycleroad = { 30, "km/h" },
	nslsingle = { 60, "mph" }, nsldual = { 70, "mph" }, nslrestricted = { 30, "mph" },
}
-- How many studs a second each 1 of a speed is.
CityTags.STUDS = { mph = 2, ["km/h"] = 1.24 }

-- What values mean. (yes, no; separate: there, but drawn as a line of its own. A value for both sides at once: { left, right }.)
local YES, NO, APART = "yes", "no", "separate"
local SIDES = {
	both = { left = YES, right = YES }, yes = { left = YES, right = YES }, left = { left = YES, right = NO }, right = { left = NO, right = YES },
	no = { left = NO, right = NO }, none = { left = NO, right = NO }, separate = { left = APART, right = APART },
}
local SIDE = { yes = YES, both = YES, no = NO, none = NO, separate = APART }
local ONEWAY = {
	yes = 1, ["1"] = 1, ["true"] = 1, ["-1"] = -1, reverse = -1, no = 0, ["0"] = 0, ["false"] = 0, reversible = 0, alternating = 0,
}
-- (parking: lane: on the road; bay: beside it; kerb: up on the sidewalk)
local PARK = {
	lane = "lane", yes = "lane", street_side = "bay", on_kerb = "kerb", half_on_kerb = "kerb", shoulder = "kerb", no = NO, none = NO, separate = APART,
}
local PARK_OLD = {
	parallel = "lane", diagonal = "lane", perpendicular = "lane", marked = "lane", yes = "lane", no = NO, no_parking = NO, no_stopping = NO,
	no_standing = NO, fire_lane = NO, separate = APART,
}
local PARK_AT = {
	painted_area_only = "lane", on_street = "lane", marked = "lane", street_side = "bay", lay_by = "bay", on_kerb = "kerb", half_on_kerb = "kerb",
	shoulder = "kerb",
}
CityTags.STALLS = { parallel = "Parallel", diagonal = "Angled", perpendicular = "Perpendicular" }
local BAN = { no_parking = true, no_stopping = true, no_standing = true }
-- (bike lanes: lane, track; against: against a one-way street's traffic; shared: no lane of their own)
local BIKE = {
	lane = "lane", yes = "lane", buffered_lane = "lane", track = "track", no = NO, none = NO, separate = APART, shared_lane = "shared",
	share_busway = "shared", shoulder = "shared", shared = "shared", opposite = "shared", opposite_lane = "against", opposite_track = "against",
	opposite_share_busway = "shared",
}
local BUSWAY = { lane = true, yes = true }
-- What a road is made of: { material, color, plain (no lines on it) }; {}: as the Road tab has it.
local ASPHALT, BLOCKS = {}, { "Pavement", { 150, 147, 140 }, plain = true }
local COBBLES, EARTH = { "Cobblestone", { 122, 118, 112 }, plain = true }, { "Ground", { 122, 100, 76 }, plain = true }
CityTags.SURFACES = {
	asphalt = ASPHALT, paved = ASPHALT, chipseal = ASPHALT, concrete = { "Concrete", { 150, 150, 146 } },
	["concrete:plates"] = { "Concrete", { 150, 150, 146 } }, ["concrete:lanes"] = { "Concrete", { 150, 150, 146 }, plain = true },
	paving_stones = BLOCKS, ["paving_stones:lanes"] = BLOCKS, grass_paver = BLOCKS, sett = COBBLES, cobblestone = COBBLES,
	["cobblestone:flattened"] = COBBLES, unhewn_cobblestone = COBBLES, pebblestone = COBBLES, bricks = { "Brick", { 150, 88, 70 }, plain = true },
	brick = { "Brick", { 150, 88, 70 }, plain = true }, unpaved = EARTH, compacted = EARTH, fine_gravel = EARTH, gravel = EARTH, ground = EARTH,
	dirt = EARTH, earth = EARTH, mud = EARTH, clay = EARTH, grass = EARTH, woodchips = EARTH, sand = { "Sand", { 200, 182, 140 }, plain = true },
	rock = { "Rock", { 120, 118, 114 }, plain = true }, stone = { "Rock", { 120, 118, 114 }, plain = true },
}
CityTags.STRUCTURES = {
	beam = "Beam", ["simple-beam"] = "Beam", truss = "Truss", arch = "Arch", humpback = "Arch", suspension = "Suspension", ["simple-suspension"] = "Suspension",
	["cable-stayed"] = "Cable-Stayed", cantilever = "Cantilever",
}
-- (a lane's arrows: which way each goes)
local TURNS = {
	left = "left", slight_left = "left", sharp_left = "left", reverse = "back", right = "right", slight_right = "right", sharp_right = "right",
	through = "on", merge_to_left = "on", merge_to_right = "on",
}
-- (a crosswalk's paint, as Config.STREET.WALK_STYLES; yes: there's some)
CityTags.MARKINGS = {
	zebra = "Zebra", ["zebra:double"] = "Zebra", ["zebra:paired"] = "Zebra", ["zebra:bicolour"] = "Zebra", ladder = "Ladder", ["ladder:skewed"] = "Ladder",
	["ladder:paired"] = "Ladder", lines = "Lines", ["lines:paired"] = "Lines", dashes = "Lines", dots = "Lines", surface = YES, yes = YES,
	pictograms = YES, no = "None",
}
local CROSSING = {
	zebra = "Zebra", marked = YES, uncontrolled = YES, traffic_signals = YES, controlled = YES, toucan = YES, pelican = YES, unmarked = "None", no = "None",
	informal = "None",
}
CityTags.CALMING = {
	bump = "Speed Bump", mini_bumps = "Speed Bump", dynamic_bump = "Speed Bump", hump = "Speed Hump", table = "Speed Table", cushion = "Speed Cushions",
}
local NARROWED = set("island choker chicane rumble_strip painted_island narrowing double_dip")
-- (what traffic_signals=... says they are: lights at an intersection, at railway tracks, for a crosswalk alone, only flashing)
local SIGNALS = {
	signal = "lights", traffic_lights = "lights", yes = "lights", level_crossing = "rails", pedestrian_crossing = "walk", crossing = "walk",
	blinker = "flashing", blink_mode = "flashing",
}
local BARRIERS = {
	half = "Half Gates", yes = "Half Gates", gates = "Half Gates", double_half = "Full Gates", full = "Full Gates", no = NO,
}

--------------------------------------------------------------------------------
-- Reading a value
--------------------------------------------------------------------------------

local function trimmed(text: string): string
	return string.match(text, "^%s*(.-)%s*$") :: string
end

-- A count of lanes: the smallest of several ("2;3"); no more than 32.
local function count(text: string): number?
	local least: number? = nil
	for piece in string.gmatch(text, "[^;]+") do
		local n = tonumber(string.match(piece, "^%s*(%d+%.?%d*)%s*$"))
		if n and n >= 1 and n <= 32 then
			least = math.min(least or math.huge, math.floor(n))
		end
	end
	return least
end

local UNITS = {
	[""] = 1, m = 1, meter = 1, meters = 1, metre = 1, metres = 1, cm = 0.01, mm = 0.001, km = 1000, ft = 0.3048, feet = 0.3048, foot = 0.3048, ["in"] = 0.0254,
	inch = 0.0254, inches = 0.0254, ['"'] = 0.0254, yd = 0.9144,
}
-- How many meters a text says (12'6", 12 ft, 5,5, ~4 m), the smallest of several; each no less than `least` and no more than `most`.
local function metersIn(text: string, least: number, most: number): number?
	text = string.lower(text)
	for from, to in { ["\u{2032}"] = "'", ["\u{2019}"] = "'", ["\u{2033}"] = '"', ["\u{201D}"] = '"' } do
		text = string.gsub(text, from, to)
	end
	local best: number? = nil
	for piece in string.gmatch(text, "[^;]+") do
		piece = string.gsub(trimmed(piece), "^[~<>=%s]+", "")
		local feet, inches = string.match(piece, "^(%d+%.?%d*)%s*'%s*(%d*%.?%d*)[\"']*$")
		if not feet then
			feet, inches = string.match(piece, "^(%d+%.?%d*)%s*ft%.?%s*(%d*%.?%d*)%s*i?n?%.?$")
		end
		local value: number? = nil
		if feet then
			value = (tonumber(feet) or 0) * 0.3048 + (tonumber(inches) or 0) * 0.0254
		else
			local number, unit = string.match(piece, "^(%d+[%.,]?%d*)%s*([%a\"]*)$")
			local each = unit and UNITS[unit]
			local n = number and tonumber((string.gsub(number, ",", ".")))
			value = if n and each then n * each else nil
		end
		if value and value >= least and value <= most then
			best = math.min(best or math.huge, value)
		end
	end
	return best
end
local function meters(least: number, most: number): (string) -> number?
	return function(text: string): number?
		return metersIn(text, least, most)
	end
end

local SPEEDS = { [""] = "km/h", ["km/h"] = "km/h", kmh = "km/h", kph = "km/h", kmph = "km/h", mph = "mph" }
-- A speed limit: { how many, "mph" or "km/h" }; nil: none said (none, signals, variable: as its class has it). A plain number is km/h; RO:urban,
-- DE:zone:30, GB:nsl_single: that country's.
local function speedIn(text: string, how: any): any
	for piece in string.gmatch(string.lower(text), "[^;]+") do
		piece = trimmed(piece)
		local n, unit = string.match(piece, "^(%d+%.?%d*)%s*([%a/]*)$")
		local value = tonumber(n)
		if value and SPEEDS[unit] then
			if value >= 3 and value <= 250 then
				return { value, SPEEDS[unit] }
			end
			continue
		end
		local code, zone = string.match(piece, "^(%a%a)[%-%w:]-:([%w:_]+)$")
		code = if code then string.upper(code) elseif how then how.country else nil
		zone = string.gsub(zone or piece, "[:_]", "")
		local mph = code ~= nil and CityTags.MPH[code]
		local its = CityTags.ZONES[zone]
		local at = tonumber(string.match(zone, "^z?o?n?e?(%d+)$"))
		if at and at >= 3 and at <= 250 then
			return { at, if mph then "mph" else "km/h" }
		elseif type(its) == "table" then
			return table.clone(its)
		elseif its then
			local limits = code and CityTags.LIMITS[code]
			return { (limits or CityTags.LIMITS.ANY)[its], if limits and mph then "mph" else "km/h" }
		end
	end
	return nil
end

-- A list of lanes from the left ("left|through|through;right", as whoever drives there sees them): { n (how many), left, right (how many at that
-- end do nothing but turn that way) }. nil: nothing's painted there.
local function turnsIn(text: string): any
	local list, some = {}, false
	for i, lane in string.split(string.lower(text), "|") do
		local goes = {}
		for piece in string.gmatch(lane, "[^;]+") do
			local way = TURNS[trimmed(piece)]
			if way then
				goes[way], some = true, true
			end
		end
		list[i] = if goes.on or (goes.left and goes.right) then "on" elseif goes.right then "right" elseif goes.left or goes.back then "left" else "on"
	end
	if not some or #list > 32 then
		return nil
	end
	local left, right = 0, 0
	while list[left + 1] == "left" do
		left += 1
	end
	while right < #list - left and list[#list - right] == "right" do
		right += 1
	end
	return { n = #list, left = left, right = right }
end
-- Which end of such a list is for buses alone (or whoever it's about): "left", "right", "all"; nil: none.
local function endIn(text: string): string?
	local list = string.split(string.lower(text), "|")
	local many, last = 0, 0
	for i, lane in list do
		if trimmed(lane) == "designated" then
			many, last = many + 1, i
		end
	end
	if many == 0 then
		return nil
	end
	return if many == #list then "all" elseif last <= #list / 2 then "left" else "right"
end

--------------------------------------------------------------------------------
-- Where each thing is looked for
--------------------------------------------------------------------------------

-- The tags a thing is looked for in, the first that can be read counts: { tag, what its values mean, or what reads it }. {side}: left, right;
-- {way}: forward, backward; {stalls}: how the cars stand. one: only on a one-way street (true) or a two-way one (false).
local WALK_WIDTH, LANE_WIDTH = meters(0.5, 12), meters(0.4, 6)
CityTags.LOOK = {
	oneway = { { "oneway", ONEWAY }, { "junction", { roundabout = 1, circular = 1 } } },
	lanes = { { "lanes", count } },
	lanesOf = { { "lanes:{way}", count } },
	bothWays = { { "lanes:both_ways", count }, { "turn:lanes:both_ways", turnsIn }, { "centre_turn_lane", { yes = 1 } }, { "center_turn_lane", { yes = 1 } } },
	turns = { { "turn:lanes:{way}", turnsIn }, { "turn:lanes", turnsIn, one = true } },
	width = { { "width:carriageway", meters(1.5, 60) }, { "width", meters(1.5, 60) }, { "est_width", meters(1.5, 60) } },
	speed = {
		{ "maxspeed", speedIn }, { "maxspeed:{way}", speedIn }, { "maxspeed:type", speedIn }, { "source:maxspeed", speedIn }, { "zone:maxspeed", speedIn },
		{ "zone:traffic", speedIn },
	},
	surface = { { "surface", CityTags.SURFACES }, { "surface:lanes", CityTags.SURFACES } },
	markings = { { "lane_markings", SIDE } },
	shoulder = { { "shoulder:{side}", SIDE }, { "shoulder:both", SIDE }, { "shoulder", SIDES } },
	shoulderWidth = { { "shoulder:{side}:width", LANE_WIDTH }, { "shoulder:both:width", LANE_WIDTH }, { "shoulder:width", LANE_WIDTH } },
	sidewalk = { { "sidewalk:{side}", SIDE }, { "sidewalk:both", SIDE }, { "sidewalk", SIDES }, { "footway", SIDES } },
	sidewalkWidth = { { "sidewalk:{side}:width", WALK_WIDTH }, { "sidewalk:both:width", WALK_WIDTH }, { "sidewalk:width", WALK_WIDTH } },
	sidewalkSurface = {
		{ "sidewalk:{side}:surface", CityTags.SURFACES }, { "sidewalk:both:surface", CityTags.SURFACES }, { "sidewalk:surface", CityTags.SURFACES },
	},
	curb = { { "kerb:height", meters(0, 0.6) }, { "kerb:{side}:height", meters(0, 0.6) }, { "sidewalk:kerb:height", meters(0, 0.6) } },
	tactile = { { "tactile_paving", { yes = YES, contrasted = YES, partial = YES, no = NO } } },
	bike = { { "cycleway:{side}", BIKE }, { "cycleway:both", BIKE }, { "cycleway", BIKE } },
	bikeWay = { { "cycleway:{side}:oneway", ONEWAY }, { "cycleway:both:oneway", ONEWAY } },
	bikeWidth = { { "cycleway:{side}:width", LANE_WIDTH }, { "cycleway:both:width", LANE_WIDTH }, { "cycleway:width", LANE_WIDTH } },
	bikeBuffer = {
		{ "cycleway:{side}:buffer", meters(0.2, 6) }, { "cycleway:both:buffer", meters(0.2, 6) }, { "cycleway:buffer", meters(0.2, 6) },
		{ "cycleway:{side}:buffer", { yes = 0.6 } }, { "cycleway:both:buffer", { yes = 0.6 } }, { "cycleway:buffer", { yes = 0.6 } },
	},
	busAt = { { "bus:lanes:{way}", endIn }, { "psv:lanes:{way}", endIn }, { "bus:lanes", endIn, one = true }, { "psv:lanes", endIn, one = true } },
	busLanes = {
		{ "lanes:bus:{way}", count }, { "lanes:psv:{way}", count }, { "lanes:bus", count, one = true }, { "lanes:psv", count, one = true },
	},
	busBoth = { { "lanes:bus", count }, { "lanes:psv", count } },
	busway = { { "busway:{side}", BUSWAY }, { "busway:both", BUSWAY }, { "busway", BUSWAY } },
	hovAt = { { "hov:lanes:{way}", endIn }, { "hov:lanes", endIn, one = true } },
	hovLanes = { { "lanes:hov:{way}", count }, { "lanes:hov", count, one = true } },
	hovBoth = { { "lanes:hov", count } },
	parking = { { "parking:{side}", PARK }, { "parking:both", PARK }, { "parking:lane:{side}", PARK_OLD }, { "parking:lane:both", PARK_OLD } },
	parkingAt = { { "parking:lane:{side}:{stalls}", PARK_AT }, { "parking:lane:both:{stalls}", PARK_AT } },
	parkingBan = { { "parking:{side}:restriction", BAN }, { "parking:both:restriction", BAN } },
	stalls = {
		{ "parking:{side}:orientation", CityTags.STALLS }, { "parking:both:orientation", CityTags.STALLS }, { "parking:lane:{side}", CityTags.STALLS },
		{ "parking:lane:both", CityTags.STALLS },
	},
	bridge = { { "bridge:structure", CityTags.STRUCTURES }, { "bridge", CityTags.STRUCTURES } },
	closed = { { "motor_vehicle", { no = true } }, { "motorcar", { no = true } }, { "vehicle", { no = true } }, { "access", { no = true } } },
	-- (of dots)
	facing = {
		{ "direction", { forward = 1, backward = -1 } }, { "traffic_signals:direction", { forward = 1, backward = -1 } },
		{ "traffic_sign:direction", { forward = 1, backward = -1 } }, { "stop:direction", { forward = 1, backward = -1 } },
	},
	paint = { { "crossing:markings", CityTags.MARKINGS }, { "crossing", CROSSING }, { "crossing_ref", { zebra = "Zebra", toucan = YES, pelican = YES } } },
	walkSignal = {
		{ "crossing:signals", { yes = true, no = false } },
		{
			"crossing",
			{
				traffic_signals = true, toucan = true, pelican = true, uncontrolled = false, marked = false, unmarked = false, zebra = false, informal = false, no = false,
			},
		},
		{ "button_operated", { yes = true } },
	},
	walkButton = { { "button_operated", { yes = true, no = false } } },
	calming = { { "traffic_calming", CityTags.CALMING } },
	diameter = { { "diameter", meters(4, 80) }, { "turning_circle:diameter", meters(4, 80) } },
	lowered = { { "kerb", { lowered = true, flush = true, no = true } } },
	gates = { { "crossing:barrier", BARRIERS } },
	gauge = { { "gauge", function(text: string): number?
		local n = tonumber(string.match(text, "^%s*(%d%d%d%d?)"))
		return if n and n >= 300 then n / 1000 else nil
	end } },
	tracks = { { "tracks", count } },
	wired = { { "electrified", { contact_line = true, yes = true, no = false, rail = false } } },
}

local OTHER = { left = "right", right = "left", forward = "backward", backward = "forward" }

-- Looks for `thing` in `sources` (the way's own tags, then its neighbors': { tags, from, turned (its left is the road's right) }): what it's said
-- to be (nil: nobody says), where that's from, and the tag as LOOK has it. at: { side, way, stalls, one }.
local function look(sources: any, thing: string, at: any?): (any, string?, string?)
	local where: any = at or {}
	for _, source in ipairs(sources) do
		local side, way = where.side, where.way
		if source.turned then
			side, way = side and OTHER[side], way and OTHER[way]
		end
		for _, row in CityTags.LOOK[thing] do
			local key = string.gsub(row[1], "{(%a+)}", { side = side, way = way, stalls = where.stalls })
			local text = source.tags[key]
			if type(text) == "string" and #text < 1000 and (row.one == nil or row.one == where.one) then
				local means, v = row[2], nil
				if type(means) == "function" then
					v = means(text, sources.how)
				else
					for piece in string.gmatch(string.lower(text), "[^;]+") do
						v = means[trimmed(piece)]
						if v ~= nil then
							break
						end
					end
				end
				if type(v) == "table" and v.left and type(v.left) == "string" then
					v = side and v[side]
				end
				if v ~= nil then
					return v, source.from, row[1]
				end
			end
		end
	end
	return nil, nil, nil
end

-- A tag's text, small letters; "" where there's none. And as it's written, on one line, not too long for a sign.
local function low(tags: any, key: string): string
	local text = tags[key]
	return if type(text) == "string" then trimmed(string.lower(text)) else ""
end
local function written(tags: any, key: string): string?
	local text = tags[key]
	if type(text) ~= "string" or not utf8.len(text) then
		return nil
	end
	text = trimmed((string.gsub(text, "[%c%s]+", " ")))
	-- (what a road's model is called has room for 100 bytes: a letter of some alphabets takes three of them)
	local most = math.min(utf8.len(text) or 0, 60)
	while most > 0 and (utf8.offset(text, most + 1) :: number) > 101 do
		most -= 1
	end
	text = trimmed(string.sub(text, 1, (utf8.offset(text, most + 1) :: number) - 1))
	return if text ~= "" then text else nil
end
CityTags.written = written

--------------------------------------------------------------------------------
-- What goes for a whole city
--------------------------------------------------------------------------------

-- The country something's in, by its two letters ("DE"), or by its tags on the map; and whether they drive on the left there (nil: it can't be told).
function CityTags.country(what: any): (string?, boolean?)
	local tags: any = if type(what) == "table" then what else {}
	local code: any = if type(what) == "table" then tags["ISO3166-1:alpha2"] or tags["ISO3166-1"] or tags.country_code else what
	code = if type(code) == "string" then string.match(string.upper(code), "^%s*(%u%u)%f[%U]") else nil
	code = if code == "UK" then "GB" else code
	local side = low(tags, "driving_side")
	if side == "left" or side == "right" then
		return code, side == "left"
	end
	return code, if code then CityTags.LEFT[code] == true else nil
end

-- Street furniture, by the tag that says it's there: { key, value, what it is here }.
CityTags.FURNITURE = {
	{ "highway", "street_lamp", "Street Lamp" }, { "natural", "tree", "Tree" }, { "amenity", "bench", "Bench" }, { "amenity", "waste_basket", "Trash Can" },
	{ "emergency", "fire_hydrant", "Fire Hydrant" }, { "barrier", "bollard", "Bollard" },
}

-- What of a city's to be built, as the tab has it: { Sidewalks = true, Parking = false, ... }, one for each of CITY.PARTS (its setting without City).
function CityTags.wants(panel: any): { [string]: boolean }
	local build = if table.find(CITY.BUILDS, panel.CityBuild) then panel.CityBuild else DEFAULTS.CityBuild
	local out = {}
	for _, part in CITY.PARTS do
		out[string.sub(part[1], 5)] = if build == "My Choice" then panel[part[1]] == true
			elseif CITY.ON[build] then table.find(CITY.ON[build], part[1]) ~= nil
			else true
	end
	-- (street furniture has a switch of its own, whatever else is built; none along streets alone)
	out.Furniture = build ~= "Streets Only" and panel.CityFurniture ~= false
	return out
end

-- Where the map `data` (a CityData) of country `code` is, as looks() wants it: "CA-QC" in Quebec, else that country.
function CityTags.part(code: string?, data: any?): string?
	if code ~= "CA" or type(data) ~= "table" then
		return code
	end
	local center: any = if type(data.center) == "table" then data.center else {}
	local lat, lon = tonumber(center.lat), tonumber(center.lon)
	local there = data.region == "CA-QC"
	for _, b in if lat and lon then QUEBEC else {} do
		there = there or (lat > b[1] and lon > b[2] and lat < b[3] and lon < b[4])
	end
	return if there then "CA-QC" else code
end

-- Whose traffic lights are built in country `code`: its own, or where there's no template for those, the nearest's (see LIGHTS_AS): the code of that one.
function CityTags.lightsOf(code: string): string
	local land = string.sub(code, 1, 2)
	return if SettingTemplates.countryLights(code) then code
		elseif CityTags.LIGHTS_AS[land] then CityTags.LIGHTS_AS[land]
		elseif CityTags.AMERICAN[land] then "US"
		elseif CityTags.LEFT[land] then "GB"
		else "EU"
end

-- The look of what's built in country `code` ("CA-QC": Quebec): of lines, signs and level crossings; and all its traffic lights are, as its template on the
-- Traffic Lights page has them (each of those settings begins with Lights).
function CityTags.looks(code: string?): { [string]: any }
	if not code then
		return {}
	end
	local land = string.sub(code, 1, 2)
	local american, mph = CityTags.AMERICAN[land] == true, CityTags.MPH[land] == true
	local style = if american then "United States" elseif land == "JP" then "Japan" elseif CityTags.LEFT[land] then "United Kingdom" else "Europe"
	local out: { [string]: any } = {
		CenterColor = table.clone(if american then DEFAULTS.CenterColor else DEFAULTS.MarkingColor), SignStyle = style,
		SignUnit = if mph then "mph" else "km/h", SignStuds = CityTags.STUDS[if mph then "mph" else "km/h"], CrossingStyle = style, SignalStyle = style,
	}
	for k, v in SettingTemplates.countryLights(CityTags.lightsOf(code)) or {} do
		out[k] = v
	end
	return out
end

-- What way() and node() go by: set (the panel's settings), want (see wants), scale (studs in a meter), left (they drive on the left), country,
-- looks, fillIn, detailed. data: a CityData (its country and left).
function CityTags.how(panel: any?, data: any?): any
	local own: any = panel or Config.S
	local whole = setmetatable({}, { __index = function(_, k: any): any
		local v = own[k]
		return if v == nil then DEFAULTS[k] else v
	end })
	local code, left = CityTags.country(data and data.country)
	if data and type(data.left) == "boolean" then
		left = data.left
	end
	if whole.CityDriveOn == "Left" or whole.CityDriveOn == "Right" then
		left = whole.CityDriveOn == "Left"
	elseif left == nil then
		left = whole.DriveOn == "Left"
	end
	return {
		set = whole, want = CityTags.wants(whole), scale = CITY.STUDS[whole.CityScale] or CITY.STUDS["Real Size"], left = left == true, country = code,
		looks = if whole.CityCountryLooks then CityTags.looks(CityTags.part(code, data)) else {}, fillIn = whole.CityFillIn ~= false,
		detailed = whole.CityDetailedSidewalks == true,
	}
end

local function pick(from: any, ...: string): any
	local out = {}
	for _, k in { ... } do
		out[k] = if type(from[k]) == "table" then table.clone(from[k]) else from[k]
	end
	return out
end
-- Studs, to the half: up, so nothing ends up too narrow.
local function studs(x: number): number
	return math.ceil(x * 2 - 0.001) / 2
end

--------------------------------------------------------------------------------
-- A street
--------------------------------------------------------------------------------

-- Its Width as the settings it has now need it: as wide as the map says it is where that leaves its lanes 10 studs each, else its lanes, its
-- median and what lies along each side of them (as Lanes lays them out).
function CityTags.fit(what: any, how: any)
	local own, across = what.set, what.across
	local function get(k: string): any
		local v = own[k]
		return if v == nil then how.set[k] else v
	end
	local line = get("LineWidth")
	local buffer = if get("BikeBufferWidth") >= 0.05 then get("BikeBufferWidth") + line else 0
	local depth = Lanes.stallLayout({
		ParkingStyle = get("ParkingStyle"), ParkingAngle = get("ParkingAngle"), ParkingDirection = get("ParkingDirection"), StallWidth = get("StallWidth"),
		StallLength = get("StallLength"),
	}).depth
	local beside, bays = if get("TwoWay") and get("MedianType") ~= "None" then get("MedianWidth") else 0, 0
	for _, side in { "Left", "Right" } do
		local parked, shoulder = get(side .. "Parking"), get(side .. "Shoulder")
		local room = (if shoulder then get("ShoulderWidth") else 0) + (if parked then depth else 0)
		if get(side .. "BikeLane") then
			local outside = get("BikeLanePosition") == "Next To Sidewalk" and (parked or shoulder)
			room += math.max(get("BikeLaneWidth"), 0.5) + buffer + (if outside then line else 0)
		end
		beside += math.max(get("EdgeInset"), line / 2, if room > 0 then room + line / 2 else 0)
		bays += if parked and across.bays[side] then depth else 0
	end
	local lanes = if across.single then 1 elseif get("TwoWay") then 2 * get("LanesPerDirection") else get("LanesPerDirection")
	local wide = if across.wide then across.wide * how.scale + bays else 0
	if wide >= 10 * lanes + beside then
		own.Width, what.from.Width = math.min(studs(wide), 2048), across.from
	else
		own.Width, what.from.Width = math.min(studs(math.max(across.lane * how.scale, 10) * lanes + beside), 2048), "guess"
	end
end

-- What a street with these tags is: {
--   kind			"road"; "service", "alley", "aisle" (in a parking lot)
--   class, rank	OSM's highway=..., and how it ranks: the higher runs through; link: true: a ramp or a turning lane of that class
--   name, speed	(studs a second), limit, unit (as on its signs): nil where nobody says
--   set			its settings, by their names in Config.DEFAULTS: every one the map or the tab decides, the panel's or not (see differing). Left
--					and right are as one walks along it, the way its traffic goes where that's one way
--   turned		true: that's the other way than it's drawn (oneway=-1): turn its points round
--   from			{ [setting, or "speed", "name"] = one of FROM }
--   oneway, lanes	one-way; how many lanes the map has: { forward, backward, middle (for turning left, both ways) }
--   turns		{ forward, backward }: its lanes where traffic going that way comes to an intersection, { left, right, style, arrows }; nil: none
--   walks		{ left, right }: what the map says of its sidewalks: "yes", "no", "separate" (a line of its own), nil
--   parking		{ left, right }: how the cars stand there, where that's built (one style is all a road can have: here its right side's)
--   bridge, tunnel	settings for where it is one, not for the road all along; layer: how many levels up or down
--   ring			"roundabout" or "circular": a piece of one (see ring)
--   bump			a speed bump at its middle, as node() gives them
--   off, allow	no AI cars; whose alone (one of TRAFFIC.ALLOW)
--   offset		how many studs to the right of the line on the map its middle lies (placement=...); nil: on it
--   left			what of it isn't built: a list of WHY's keys
--   across		what fit() goes by }
local function street(tags: any, how: any, beside: any, kind: string, class: string, link: boolean): any
	local like, want, scale = CityTags.CLASSES[class], how.want, how.scale
	local own: any = { how = how, { tags = tags, from = "tagged" } }
	local along, alongFrom = look(own, "oneway")
	along = along or (if like.oneway then 1 else 0)
	local one, turned = along ~= 0, along == -1
	own[1].turned = turned
	-- (and what a road can't be without may come from next door even where what's missing isn't to be filled in)
	local all: any = { how = how, own[1] }
	for _, near in if type(beside) == "table" then beside else {} do
		if type(near) == "table" and type(near.tags) == "table" then
			table.insert(all, { tags = near.tags, from = "beside", turned = (near.turned == true) ~= turned })
		end
	end
	local some = if how.fillIn then all else own
	local what: any = {
		kind = kind, class = tags.highway, rank = like.rank - (if link then 0.5 else 0), link = link or nil, set = {}, from = {}, oneway = one, turned = turned or nil,
		walks = {}, parking = {}, left = {},
	}
	local function put(k: string, v: any, from: string?)
		what.set[k], what.from[k] = v, from or "missing"
	end
	local function note(why: string)
		if not table.find(what.left, why) then
			table.insert(what.left, why)
		end
	end
	local hand = if how.left then "left" else "right"
	put("Style", "Generated", "choice")
	put("Closed", false, "choice")
	put("TwoWay", not one, alongFrom or "guess")
	put("DriveOn", if how.left then "Left" else "Right", "country")
	if how.looks.CenterColor then
		put("CenterColor", table.clone(how.looks.CenterColor), "country")
	end

	-- lanes: how many each way, those that only turn, and one in the middle for turning left
	local n, from = look(all, "lanes")
	local f, fromF = look(all, "lanesOf", { way = "forward" })
	local b, fromB = look(all, "lanesOf", { way = "backward" })
	local wide, wideFrom = look(all, "width")
	local goes: any = { forward = look(own, "turns", { way = "forward", one = one }), backward = if one then nil else look(own, "turns", { way = "backward" }) }
	local painted = { forward = if goes.forward then goes.forward.n else 0, backward = if goes.backward then goes.backward.n else 0 }
	local middle: any = if one then nil else look(all, "bothWays")
	middle = if type(middle) == "table" then 1 else middle or 0
	from = from or fromF or fromB or (if goes.forward or goes.backward then "tagged" else "guess")
	local single = false
	if one then
		f, b = math.max(f or n or 0, painted.forward), 0
		f = if f > 0 then f elseif link then 1 else like.one
	else
		middle = if n and n - middle < 2 then 0 else middle
		if f or b then
			local rest = if n then n - middle else 2 * (f or b)
			f, b = f or math.max(rest - b, 1), b or math.max(rest - (f or 0), 1)
		elseif n then
			local rest = n - middle
			single = rest == 1
			f, b = math.max(math.ceil(rest / 2), 1), math.max(math.floor(rest / 2), 1)
			if painted.backward > painted.forward then
				f, b = b, f
			end
		elseif painted.forward + painted.backward > 0 then
			f, b = 1, 1
		else
			-- (one for both ways, too, where it's too narrow for two)
			f = math.max(like.lanes // 2, 1)
			b, single = f, like.lanes == 1 or (wide ~= nil and wide < 4)
		end
		f, b = math.max(f, painted.forward), math.max(b, painted.backward)
	end
	local per = math.clamp(if one then f else math.min(f, b), 1, 16)
	what.lanes = { forward = f, backward = b, middle = middle }
	put("LanesPerDirection", per, from)
	local over = { forward = math.max(f - per, 0), backward = math.max(b - per, 0) }
	for way, its in if want.TurnLanes then goes else {} do
		local added = over[way]
		local left, right = its.left, its.right
		if added > 0 then
			left = math.min(left, added)
			right = math.min(right, added - left)
			over[way] -= left + right
		end
		if left + right > 0 then
			what.turns = what.turns or {}
			what.turns[way] = {
				left = math.min(left, 8), right = math.min(right, 8), style = if added > 0 then "Added Lanes" else "Existing Lanes", arrows = true,
			}
		end
	end
	if over.forward + over.backward > 0 then
		note("uneven")
	end
	local laneWidth = like.lane + (if how.country and CityTags.AMERICAN[how.country] then 0.3 else 0)
	if middle > 0 and want.TurnLanes then
		put("MedianType", "Turn Lane", "tagged")
		put("MedianWidth", studs(math.max(laneWidth * scale, 10)), "guess")
	else
		put("MedianType", "None", if middle > 0 then "choice" else "missing")
	end

	-- along each side: sidewalks, emergency lanes, parking, bike lanes
	local bikes: any, bikeWidth: number?, buffer: number? = {}, nil, nil
	local bays, walkWidth: number?, shoulderWidth: number? = {}, nil, nil
	for _, side in { "left", "right" } do
		local cap = if side == "left" then "Left" else "Right"
		local at: any = { side = side }
		local walk, walkFrom = look(some, "sidewalk", at)
		what.walks[side] = walk
		if not want.Sidewalks then
			put(cap .. "Sidewalk", false, "choice")
		elseif walk then
			put(cap .. "Sidewalk", walk ~= NO, walkFrom)
			walkWidth = math.max(walkWidth or 0, look(some, "sidewalkWidth", at) or 0)
			-- (one surface for both sides; asphalt and paving stones: as the panel's sidewalks are)
			local paved = if walk ~= NO then look(some, "sidewalkSurface", at) else nil
			if paved and paved[1] and paved[1] ~= "Pavement" and not what.set.SidewalkMaterial then
				put("SidewalkMaterial", paved[1], "tagged")
				put("SidewalkColor", table.clone(paved[2]), "tagged")
			end
		else
			put(cap .. "Sidewalk", how.fillIn and like.walks == true and not link, if how.fillIn then "guess" else "missing")
		end

		local shoulder, shoulderFrom = look(some, "shoulder", at)
		if shoulder then
			put(cap .. "Shoulder", shoulder == YES, shoulderFrom)
		else
			put(cap .. "Shoulder", how.fillIn and like.shoulder == true and not link and (not one or side == hand), if how.fillIn then "guess" else "missing")
		end
		shoulderWidth = math.max(shoulderWidth or 0, look(some, "shoulderWidth", at) or 0)

		local park, parkFrom = look(some, "parking", at)
		local stalls = look(some, "stalls", at)
		if park == "lane" and stalls then
			-- (as it was written before 2022: where the cars stand in a tag of its own)
			for tag, style in CityTags.STALLS do
				park = if style == stalls then look(some, "parkingAt", { side = side, stalls = tag }) or park else park
			end
		end
		park = if look(some, "parkingBan", at) then NO else park
		if kind == "aisle" and not park then
			park, parkFrom, stalls = "lane", "guess", "Perpendicular"
		end
		local parked = (park == "lane" or park == "bay") and (want.Parking or kind == "aisle")
		put(cap .. "Parking", parked, if park and not parked and not want.Parking then "choice" else parkFrom)
		if parked then
			what.parking[side] = stalls or "Parallel"
			bays[cap] = park == "bay" or nil
		elseif park == "kerb" and want.Parking then
			note("kerb")
		end

		local bike, bikeFrom, tag = look(some, "bike", at)
		if one then
			local way = look(some, "bikeWay", at)
			way = if way and turned then -way else way
			if tag == "cycleway" and (side == hand) == (bike == "against") then
				-- (one for the whole street: with its traffic on the outer side of it, against it on the other)
				bike = NO
			elseif (bike == "lane" or bike == "track") and way == -1 then
				bike = "against"
			elseif tag == "cycleway" and side ~= hand and bike ~= "against" then
				bike = NO
			end
		elseif bike == "against" then
			bike = "lane"
		end
		if bike and want.BikeLanes and (bike == "lane" or bike == "track" or bike == "against") then
			local across = look(some, "bikeWidth", at)
			local both = look(some, "bikeWay", at) == 0
			if bike == "against" then
				-- (a bike lane here goes with the traffic beside it, or both ways)
				both = across ~= nil and across >= 2.4
				if not both then
					note("against")
				end
			end
			if bike ~= "against" or both then
				bikes[side] = if bike == "track" then "track" else "lane"
				bikeWidth = math.max(bikeWidth or 0, across and across * scale or 0, if both then 10 else 0)
				buffer = math.max(buffer or 0, look(some, "bikeBuffer", at) or 0)
				put(cap .. "BikeDirection", if both then "Two-Way" else "One-Way", bikeFrom)
			end
		end
		put(cap .. "BikeLane", bikes[side] ~= nil, if not want.BikeLanes and bike then "choice" else bikeFrom)
	end
	if walkWidth and walkWidth > 0 then
		put("SidewalkWidth", math.max(studs(walkWidth * scale), 2), "tagged")
	end
	local curb = if want.Sidewalks then look(own, "curb", { side = hand }) else nil
	if curb then
		put("CurbHeight", math.round(curb * scale * 100) / 100, "tagged")
	end
	if want.Sidewalks then
		put("SidewalkStyle", if how.detailed then "Detailed" else "Basic", "choice")
	end
	put("Crosswalks", if want.Crosswalks then "Where Sidewalks" else "Never", "choice")
	if shoulderWidth and shoulderWidth > 0 and (what.set.LeftShoulder or what.set.RightShoulder) then
		put("ShoulderWidth", math.max(studs(shoulderWidth * scale), 1), "tagged")
	end
	if what.parking.right or what.parking.left then
		put("ParkingStyle", what.parking.right or what.parking.left, if kind == "aisle" then "guess" else "tagged")
	end
	if next(bikes) then
		-- (one look for both sides: a track's where each there is is one)
		local track = (bikes.left or "track") == "track" and (bikes.right or "track") == "track"
		put("BikeLanePosition", if track then "Next To Sidewalk" else "Next To Traffic", "tagged")
		put("BikeBufferWidth", if (buffer :: number) > 0 then math.min(studs((buffer :: number) * scale), 8) elseif track then 2 else 0, "tagged")
		put("BikeBufferSeparator", if track then "Curbs" else "None", "tagged")
		if (bikeWidth :: number) > 0 then
			put("BikeLaneWidth", math.max(studs(bikeWidth :: number), 3), "tagged")
		end
	end

	-- lanes for buses, and for cars with more than one in them: one of a way's, never its only one
	for _, k in { "LeftTransitLane", "RightTransitLane", "LeftHOVLane", "RightHOVLane" } do
		put(k, false, if want.BusLanes then "missing" else "choice")
	end
	local taken = { left = 0, right = 0 }
	for _, r in {
		{ at = "busAt", many = "busLanes", both = "busBoth", key = "TransitLane", place = "TransitPosition", inner = "Center", outer = "Curbside", by = hand },
		{ at = "hovAt", many = "hovLanes", both = "hovBoth", key = "HOVLane", place = "HOVPosition", inner = "Inside", outer = "Outside", by = OTHER[hand] },
	} do
		for _, way in if one then { "forward" } else { "forward", "backward" } do
			local out = if way == "forward" then hand else OTHER[hand]
			local at = look(own, r.at, { way = way, one = one })
			local many = look(own, r.many, { way = way, one = one })
			if not at and not many and not one then
				many = look(own, r.both)
				many = if many and (many > 1 or way == "forward") then 1 else nil
			end
			if not at and not many and r.key == "TransitLane" and look(own, "busway", { side = out }) then
				many = 1
			end
			if at == "all" then
				if one then
					what.allow = if r.key == "TransitLane" then "Buses And Taxis" else nil
				end
			elseif (at or many) and want.BusLanes then
				local place = at or r.by
				local side = if one then place else out
				if per - taken[side] < 2 then
					note("bus")
				else
					taken[side] += 1
					put((if side == "left" then "Left" else "Right") .. r.key, true, "tagged")
					if what.set[r.place] ~= r.inner then
						put(r.place, if place == hand then r.outer else r.inner, "tagged")
					end
				end
			end
		end
	end

	-- what it's made of, and its lines: as the Markings tab has them, but where it has none
	local surface, surfaceFrom = look(some, "surface")
	if not surface and how.fillIn and like.surface then
		surface, surfaceFrom = CityTags.SURFACES[like.surface], "guess"
	end
	if surface and surface[1] then
		put("RoadMaterial", surface[1], surfaceFrom)
		put("RoadColor", table.clone(surface[2]), surfaceFrom)
	end
	local marked, markedFrom = look(some, "markings")
	if marked == NO or (marked ~= YES and (like.bare or (surface and surface.plain))) then
		local why = markedFrom or (if surface and surface.plain then surfaceFrom else "guess")
		put("CenterLine", "None", why)
		put("LaneLines", "None", why)
		put("EdgeLines", false, why)
	elseif not one and marked ~= YES and (single or like.plain) then
		put("CenterLine", "None", if single then from else "guess")
	end

	-- how fast, whose, what it's called
	if want.Speeds then
		local limit, limitFrom = look(some, "speed", { way = "forward" })
		local back = if one then nil else look(own, "speed", { way = "backward" })
		if limit and back and back[2] == limit[2] and back[1] < limit[1] then
			limit = back
		end
		if not limit and how.fillIn then
			local limits = how.country and CityTags.LIMITS[how.country]
			local mph = how.country ~= nil and CityTags.MPH[how.country] == true
			limit = { if limits and like.limit and not limits.byClass then limits[like.limit] else like.speed[if mph then 1 else 2], if mph then "mph" else "km/h" }
			limitFrom = "guess"
		end
		if limit then
			what.limit, what.unit = limit[1], limit[2]
			what.speed, what.from.speed = math.max(math.round(limit[1] * CityTags.STUDS[limit[2]]), 1), limitFrom
		end
	end
	what.allow = what.allow or like.allow
	what.off = like.off or (single and not one) or (look(own, "closed") == true and not what.allow) or nil
	what.name = written(tags, "name") or (if like.rank >= 5 then written(tags, "ref") else nil)
	what.from.name = if what.name then "tagged" else "missing"

	-- over or under others
	local bridge, tunnel = low(tags, "bridge"), low(tags, "tunnel")
	local layer = tonumber(string.match(low(tags, "layer"), "^[%+%-]?%d$")) or 0
	if want.Bridges then
		if bridge ~= "" and bridge ~= NO then
			what.bridge = { BridgeWhole = true, BridgeType = look(own, "bridge") or "Beam" }
			layer = if layer == 0 then 1 else layer
		elseif tunnel == "yes" then
			what.tunnel = { TunnelWhole = true, TunnelType = "Box" }
			layer = if layer == 0 then -1 else layer
		end
		what.layer = if tunnel == "building_passage" then 0 else math.clamp(layer, -5, 5)
	else
		what.layer = 0
	end
	local junction = low(tags, "junction")
	what.ring = if junction == "roundabout" or junction == "circular" then junction else nil
	what.bump = if want.Bumps then CityTags.bump(tags) else nil

	what.across = { wide = wide, from = wideFrom, lane = laneWidth, single = single and not one, bays = bays }
	CityTags.fit(what, how)

	-- where its middle lies beside the line on the map
	local where, k = string.match(low(tags, if one then "placement" else "placement:forward"), "^(%a+)_of:(%d%d?)$")
	local lane = tonumber(k)
	if lane and lane >= 1 and lane <= f and not turned then
		local at = if where == "middle" then lane - 0.5 elseif where == "right" then lane elseif where == "left" then lane - 1 else nil
		local w = math.max(laneWidth * scale, 10)
		what.offset = if at then ((if one then f / 2 else 0) - at) * w else nil
	end
	return what
end

--------------------------------------------------------------------------------
-- Ways, dots, relations
--------------------------------------------------------------------------------

-- A railway or tram line: { kind = "track" (set: a track's settings) or "tram" (set: a tram line's; track: a track's, for where it runs off the
-- street), set, from, name, layer, bridge, tunnel }; or a platform: { kind = "platform", name }.
local function railway(tags: any, how: any, kind: string): any
	local own: any = { how = how, { tags = tags, from = "tagged" } }
	local out: any = { kind = kind, name = written(tags, "name"), set = {}, from = {}, left = {}, layer = 0 }
	if kind == "platform" then
		return out
	end
	local gauge, wired = look(own, "gauge"), look(own, "wired")
	local many = math.min(look(own, "tracks") or 1, 8)
	local track: any = pick(how.looks, "CrossingStyle", "SignalStyle")
	track.TrackCount, track.OverheadWires = many, wired == true
	if gauge then
		track.TrackGauge = math.round(gauge * how.scale * 10) / 10
	end
	if kind == "tram" then
		out.set = {
			TramTracks = if many > 1 then "Two Tracks" else "One Track", TramPosition = if many > 1 then "Inner Lanes" else "Middle",
			TramWires = if wired == false then "None" elseif wired then "Span Wires" else "None", TramGauge = track.TrackGauge,
		}
		track.TrackBed = "Grass"
		track.TrackBedMaterial, track.TrackBedColor = Config.RAIL.BED_LOOKS.Grass[1], table.clone(Config.RAIL.BED_LOOKS.Grass[2])
		out.track = track
	else
		out.set = track
	end
	for k in out.set do
		out.from[k] = if how.looks[k] ~= nil then "country" else "tagged"
	end
	local bridge = low(tags, "bridge")
	local layer = tonumber(string.match(low(tags, "layer"), "^[%+%-]?%d$")) or 0
	if how.want.Bridges and bridge ~= "" and bridge ~= NO then
		out.bridge = { BridgeWhole = true, BridgeType = look(own, "bridge") or "Beam" }
		layer = if layer == 0 then 1 else layer
	elseif how.want.Bridges and low(tags, "tunnel") == "yes" then
		out.tunnel = { TunnelWhole = true, TunnelType = "Box" }
		layer = if layer == 0 then -1 else layer
	end
	out.layer = if how.want.Bridges then math.clamp(layer, -5, 5) else 0
	return out
end

-- A piece of street furniture, with what the map says of it: { kind, set }.
local function piece(kind: string, tags: any): any
	return { kind = kind, set = if kind == "Tree" and low(tags, "leaf_type") == "needleleaved" then { TreeShape = "Tall" } else {} }
end

-- What a way is. A street: see above. Else { kind }: "driveway" (set: its settings, width: studs), "sidewalk" (one drawn as a line of its own),
-- "crossing" (a crosswalk's line: marks, as node() has them), "track", "tram", "platform" (see railway), "lot" (parking: why it's not built itself),
-- "trees" (a row of them: furniture, as node() has it).
-- nil and why (a key of WHY): it's left out; nil and nil: it's nothing to do with streets.
function CityTags.way(tags: any, how: any?, beside: any?): (any, string?)
	if type(tags) ~= "table" then
		return nil, nil
	end
	how = how or CityTags.how()
	local highway, service = low(tags, "highway"), low(tags, "service")
	local want = (how :: any).want
	if highway == "" then
		local rail = CityTags.RAILWAYS[low(tags, "railway")]
		if low(tags, "amenity") == "parking" then
			return { kind = "lot", name = written(tags, "name"), why = "lot" }, nil
		elseif rail and rail.no then
			return nil, rail.no
		elseif rail then
			if not (if rail.kind == "tram" then want.Trams elseif rail.kind == "platform" then want.Trams or want.Rails else want.Rails) then
				return nil, if rail.kind == "tram" then "trams" else "rails"
			end
			return railway(tags, how, rail.kind), nil
		elseif low(tags, "public_transport") == "platform" then
			return if want.BusStops or want.Trams or want.Rails then { kind = "platform", name = written(tags, "name") } else nil, nil
		elseif low(tags, "natural") == "tree_row" and want.Furniture then
			return { kind = "trees", furniture = piece("Tree", tags) }, nil
		end
		return nil, nil
	end
	local foot = low(tags, highway)
	if CityTags.LEFT_OUT[highway] == "path" and (foot == "sidewalk" or foot == "crossing" or foot == "traffic_island") then
		local marks = if foot == "sidewalk" then nil else look({ { tags = tags, from = "tagged" } } :: any, "paint")
		return { kind = if foot == "sidewalk" then "sidewalk" else "crossing", marks = marks }, nil
	elseif CityTags.LEFT_OUT[highway] then
		return nil, CityTags.LEFT_OUT[highway]
	elseif low(tags, "area") == "yes" then
		return nil, "square"
	end
	local class = string.match(highway, "^(.*)_link$")
	local link = class ~= nil
	class = class or highway
	if not CityTags.CLASSES[class] or class == "alley" or class == "parking_aisle" then
		return nil, "other"
	end
	local kind = if class == "service" then CityTags.SERVICE[service] or "service" elseif class == "track" then "service" else "road"
	if kind == "driveway" then
		if not (want.Driveways and want.Sidewalks) then
			return nil, "driveways"
		end
		local wide = look({ { tags = tags, from = "tagged" } } :: any, "width")
		return { kind = kind, name = written(tags, "name"), set = { DrivewayStyle = "Ramp" }, width = studs(math.max((wide or 3.5) * (how :: any).scale, 8)), why = "driveway" }, nil
	elseif kind ~= "road" and not want.ServiceRoads then
		return nil, "service"
	end
	return street(tags, how, beside, kind, if kind == "alley" then "alley" elseif kind == "aisle" then "parking_aisle" else class, link), nil
end

-- A speed bump for these tags, as a road keeps one: { kind, set }; nil: none.
function CityTags.bump(tags: any): any
	local style = look({ { tags = tags, from = "tagged" } } :: any, "calming")
	if not style then
		return nil
	end
	local own = table.clone(Config.STREET.BUMPS[style])
	own.BumpStyle = style
	return { kind = "Speed Bump", set = own }
end

-- What a dot is, any of these: {
--   lights		{ set }: traffic lights at the intersection it's on or before (one set for all its dots): that country's, but for what the map says itself
--   walkLights	whether people have lights there (LightsWalk, where it's an intersection with lights): true, false; nil: the map doesn't say
--   walkButtons	and whether they've a button to press (LightsWalkButtons)
--   sign			{ kind, set, every (true: on every way in), way (1, -1: for traffic going forward, backward along its way; nil: not said) }
--   crossing		{ marks (one of STREET.WALK_STYLES, "yes": some), corner (settings for the roads there, where it's at an intersection),
--				between (one between intersections, as a road keeps it: { kind, set }; nil: nothing to see there) }
--   bump, turning	a speed bump, a cul-de-sac's circle: { kind, set }
--   ring			{ set }: a mini roundabout, as small as fits
--   stop			{ kind ("Bus Stop", "Tram Stop", "Station"), name, set }
--   rails			{ set }: what a level crossing there has, of a track's settings
--   furniture		a street lamp, a tree, a bench, ... (one of Config.STREET.FURNITURE): { kind, set }
--   left			what of it isn't built: a list of WHY's keys }
-- nil and why (a key of WHY): it's left out; nil and nil: it's nothing to do with streets, or turned off.
function CityTags.node(tags: any, how: any?): (any, string?)
	if type(tags) ~= "table" then
		return nil, nil
	end
	local by: any = how or CityTags.how()
	local want, looks = by.want, by.looks
	local own: any = { how = by, { tags = tags, from = "tagged" } }
	local highway, rail, transport = low(tags, "highway"), low(tags, "railway"), low(tags, "public_transport")
	local out: any = { left = {} }
	local why: string? = nil

	local people, button = look(own, "walkSignal"), look(own, "walkButton")
	local signals = people == true
	if highway == "traffic_signals" then
		local kind = SIGNALS[low(tags, "traffic_signals")] or "lights"
		if kind == "lights" and want.Lights then
			local all = {}
			for k in looks do
				if string.sub(k, 1, 6) == "Lights" then
					table.insert(all, k)
				end
			end
			local set_ = pick(looks, table.unpack(all))
			-- (what the map says goes first; where nobody says, not even that country's template, there are none for people)
			set_.LightsWalk = if people ~= nil then people else set_.LightsWalk == true
			if button ~= nil then
				set_.LightsWalkButtons = button
			end
			out.lights = { set = set_ }
		elseif kind == "rails" and want.Rails then
			out.rails = { set = { CrossingLights = true } }
		elseif kind == "walk" then
			signals = true
		elseif kind == "flashing" then
			why = "flashing"
		end
	end
	if want.Lights then
		local drawn = highway == "crossing" or highway == "traffic_signals"
		out.walkLights = if signals then true elseif drawn then people else nil
		out.walkButtons = if drawn then button else nil
	end

	local style = CityTags.CALMING[low(tags, "traffic_calming")]
	if (highway == "crossing" or low(tags, "crossing") ~= "" and highway == "traffic_signals") and want.Crosswalks then
		local marks = look(own, "paint") or YES
		local tactile, flat = look(own, "tactile"), style == "Speed Table"
		local corner: any = {}
		if marks == "None" then
			corner.Crosswalks = "Never"
		elseif marks ~= YES then
			corner.CrosswalkStyle = if marks == "Lines" then "Lines" else "Zebra"
		end
		if by.detailed then
			corner.CornerRamps = look(own, "lowered") or nil
			corner.TactilePaving = if tactile == YES then "Textured" elseif tactile == NO then "None" else nil
		end
		out.crossing = { marks = marks, corner = corner }
		if marks ~= "None" or flat then
			out.crossing.between = {
				kind = "Crosswalk",
				set = {
					MidblockRaised = flat, MidblockStyle = if marks ~= YES then marks else nil, MidblockLines = if signals then "Stop Lines" else "None",
					MidblockTactile = if by.detailed then tactile == YES else nil,
				},
			}
		end
		if signals then
			table.insert(out.left, "walkLights")
		end
		style = if flat then nil else style
	end
	if style and want.Bumps then
		out.bump = CityTags.bump(tags)
	elseif NARROWED[low(tags, "traffic_calming")] then
		why = "calming"
	end

	if highway == "stop" or highway == "give_way" then
		if want.Signs then
			local every = string.match(low(tags, "stop"), "^all") ~= nil or string.match(low(tags, "stop"), "^%d%-?way") ~= nil
			out.sign = {
				kind = if highway == "stop" then "Stop Sign" else "Yield Sign", set = pick(looks, "SignStyle"), way = look(own, "facing"), every = every or nil,
			}
			if highway == "stop" then
				out.sign.set.SignAllWay = every
			end
		end
	elseif highway == "turning_circle" or highway == "turning_loop" then
		local across = look(own, "diameter")
		out.turning = {
			kind = "Cul-De-Sac", set = { CulDeSacIsland = highway == "turning_loop", CulDeSacRadius = if across then studs(across / 2 * by.scale) else 0 },
		}
	elseif highway == "mini_roundabout" and want.Roundabouts then
		out.ring = { set = { IslandStyle = "Flat", RingLanes = 1, YieldLines = "Dashed" } }
	elseif highway == "street_lamp" and not want.Furniture then
		why = "lamp"
	end
	for _, one in if want.Furniture then CityTags.FURNITURE else {} do
		if low(tags, one[1]) == one[2] then
			out.furniture = piece(one[3], tags)
		end
	end

	local kind = if rail == "tram_stop" then "Tram Stop" elseif rail == "station" or rail == "halt" then "Station"
		elseif highway == "bus_stop" or (transport == "platform" and low(tags, "bus") == YES) then "Bus Stop"
		else nil
	if kind and (if kind == "Bus Stop" then want.BusStops elseif kind == "Station" then want.Rails else want.Trams) then
		local name = written(tags, "name")
		local prefix = if kind == "Bus Stop" then "BusStop" elseif kind == "Tram Stop" then "TramStop" else "Station"
		local own2: any = { [prefix .. "Name"] = name or DEFAULTS[prefix .. "Name"] }
		if kind ~= "Station" then
			for tag, k in { shelter = "Shelter", bench = "Bench" } do
				local v = low(tags, tag)
				own2[prefix .. k] = if v == "yes" then true elseif v == "no" then false else nil
			end
		end
		out.stop = { kind = kind, name = name, set = own2 }
	end
	if rail == "level_crossing" and (want.Rails or want.Trams) then
		local gates = look(own, "gates")
		local have = pick(looks, "CrossingStyle")
		have.CrossingGates = gates ~= nil and gates ~= NO
		have.CrossingGateType = if have.CrossingGates then gates else nil
		have.CrossingLights, have.CrossingSigns = low(tags, "crossing:light") == YES, low(tags, "crossing:saltire") == YES
		out.rails = { set = have }
	end
	local empty = #out.left == 0
	for k in out do
		empty = empty and k == "left"
	end
	return if empty then nil else out, why
end

-- What a relation is: a lot, as way() has it; nil and why.
function CityTags.relation(tags: any): (any, string?)
	if type(tags) ~= "table" then
		return nil, nil
	end
	local kind = low(tags, "type")
	if kind == "restriction" or string.match(kind, "^restriction:") then
		return nil, "turns"
	elseif kind == "multipolygon" and low(tags, "amenity") == "parking" then
		return { kind = "lot", name = written(tags, "name"), why = "lot" }, nil
	elseif kind == "multipolygon" and low(tags, "highway") ~= "" then
		return nil, "square"
	end
	return nil, nil
end

--------------------------------------------------------------------------------
-- Several ways as one road
--------------------------------------------------------------------------------

-- A street walked along the other way: a copy, its left what was its right. (A one-way one goes against its traffic then.)
function CityTags.turned(what: any): any
	local out = table.clone(what)
	out.set, out.from = Mirror.swapped(what.set), Mirror.swapped(what.from)
	local function swapped(t: any, a: string, b: string): any
		if not t then
			return nil
		end
		local copy = table.clone(t)
		copy[a], copy[b] = t[b], t[a]
		return copy
	end
	out.turns, out.lanes = swapped(what.turns, "forward", "backward"), swapped(what.lanes, "forward", "backward")
	out.walks, out.parking = swapped(what.walks, "left", "right"), swapped(what.parking, "left", "right")
	out.across = table.clone(what.across)
	out.across.bays = swapped(what.across.bays, "Left", "Right")
	out.offset = what.offset and -what.offset
	return out
end

-- Two one-way halves of one street as one road, `gap` studs clear between them: along half a's traffic, b's coming the other way. Its median is
-- raised, or grass where it's wide.
function CityTags.joined(a: any, b: any, gap: number, how: any): any
	local out = table.clone(a)
	out.set, out.from, out.oneway, out.left = table.clone(a.set), table.clone(a.from), false, table.clone(a.left)
	local mine, back = if how.left then 1 else 2, CityTags.turned(b)
	for _, pair in Mirror.SIDES do
		local k = pair[3 - mine]
		out.set[k], out.from[k] = back.set[k], back.from[k]
	end
	local side = if how.left then "right" else "left"
	out.walks, out.parking = table.clone(a.walks), table.clone(a.parking)
	out.walks[side], out.parking[side] = back.walks[side], back.parking[side]
	local n = math.min(a.set.LanesPerDirection, b.set.LanesPerDirection)
	out.set.TwoWay, out.from.TwoWay, out.set.LanesPerDirection = true, "tagged", n
	if a.set.LanesPerDirection ~= b.set.LanesPerDirection and not table.find(out.left, "uneven") then
		table.insert(out.left, "uneven")
	end
	out.lanes = { forward = a.lanes.forward, backward = b.lanes.forward, middle = 0 }
	out.turns = if a.turns or b.turns then { forward = a.turns and a.turns.forward, backward = b.turns and b.turns.forward } else nil
	local clear = math.max(gap, 0)
	local inset = out.set.EdgeInset or how.set.EdgeInset
	out.set.MedianType, out.from.MedianType = if clear < 1.5 then "None" elseif clear < 18 then "Raised" else "Grass", "tagged"
	if clear >= 1.5 then
		out.set.MedianWidth, out.from.MedianWidth = studs(clear + 2 * inset), "tagged"
		local look2 = Config.medianLook({ MedianMaterial = how.set.MedianMaterial, MedianColor = how.set.MedianColor }, out.set.MedianType)
		if look2 then
			out.set.MedianMaterial, out.set.MedianColor = look2[1], table.clone(look2[2])
			out.from.MedianMaterial, out.from.MedianColor = "guess", "guess"
		end
	end
	out.set.Width, out.from.Width = math.min(a.set.Width + b.set.Width + clear, 2048), a.from.Width
	-- (as wide as it is now, should it be fitted again)
	out.across = { wide = out.set.Width / how.scale, from = a.from.Width, lane = a.across.lane, single = false, bays = {} }
	return out
end

-- The settings of the roundabout these pieces of one make, its middle line `radius` studs from its center. kind: "circular" where those on it wait
-- for those coming in, so nobody yields at it.
function CityTags.ring(pieces: { any }, radius: number, how: any): any
	local lanes, kind = 1, "roundabout"
	for _, piece in pieces do
		lanes = math.max(lanes, if piece.lanes then piece.lanes.forward else 1)
		kind = piece.ring or kind
	end
	lanes = math.min(lanes, 6)
	-- (its lanes as wide as Roundabouts has them by itself: 12 studs each, and 6)
	local out: any = {
		RoundaboutRadius = math.clamp(math.round(radius + (12 * lanes + 6) / 2), 1, 1000), RingLanes = lanes,
		YieldLines = if kind == "circular" then "None" else "Dashed", DriveOn = if how.left then "Left" else "Right",
	}
	return out
end

-- What of settings `own` isn't as the panel has it (its Width always).
function CityTags.differing(own: any, panel: any): any
	local out = {}
	for k, v in own do
		local now = panel[k]
		local same = v == now
		if type(v) == "table" and type(now) == "table" then
			same = v[1] == now[1] and v[2] == now[2] and v[3] == now[3]
		end
		if k == "Width" or not same then
			out[k] = v
		end
	end
	return out
end

return CityTags
