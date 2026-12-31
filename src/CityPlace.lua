--[[
	CityPlace: Which place on earth a city is made of. Reads what's pasted into the Import City tab (read): a link from openstreetmap.org, long
	or short, from Google or Apple Maps, a geo: link, or two numbers; says why it can't (each in a sentence for the user). How big a place may be
	(SIZES), how many studs a meter is (SCALES), the square of degrees to ask a map server for (box), and from degrees to meters from the
	place's middle and back (toMeters, toDegrees). Asks nobody anything: a short link has its place in its letters.
]]

local CityPlace: any = {}

-- how far across a place may be, in meters, by what the tab calls it; how much more is asked for on every side, for what's by the edge to be
-- worked out right; and how many studs a meter is (Real Size: Roblox's own, a stud is 28 cm, so a lane 3.4 m wide is the plugin's 12 studs)
CityPlace.SIZES = {
	{ name = "Small (300 m)", meters = 300 }, { name = "Medium (600 m)", meters = 600 }, { name = "Large (1 km)", meters = 1000 },
}
CityPlace.MOST = 1000
CityPlace.MARGIN = 60
CityPlace.SCALES = { { name = "Real Size", studs = 1 / 0.28 }, { name = "Smaller", studs = 3 } }

local EMPTY = "Paste the address of openstreetmap.org while it shows the streets you want, or two numbers: latitude, longitude."
local NOWHERE = "That isn't a place Road Builder can read. Copy the address of openstreetmap.org while it shows the streets you want."
local THING = "That link says what it's about, not where the map is. Move the map a little, so that its address ends in something like "
	.. "#map=17/47.5596/7.5886, and copy it again."
local SHORT = "That short link doesn't say where it is. Open it in your browser, then copy the long address it turns into (or use openstreetmap.org)."
local RANGE = "Those numbers aren't a place on the map: latitude comes first, from -85 to 85, then longitude, from -180 to 180."
-- (zoomed out further than this, a map shows a whole town at least: its middle is hardly the streets one means)
local FAR = 14

local NUMBER = "([+-]?%d+%.?%d*)"

-- The meters a degree is at latitude lat: north, and east.
local function perDegree(lat: number): (number, number)
	local f = math.rad(lat)
	return 111132.954 - 559.822 * math.cos(2 * f) + 1.175 * math.cos(4 * f),
		111412.84 * math.cos(f) - 93.5 * math.cos(3 * f) + 0.118 * math.cos(5 * f)
end

-- Longitude lon as it's written, from -180 to 180 (a map dragged round the world counts on).
local function wrap(lon: number): number
	return if lon >= -180 and lon <= 180 then lon else (lon + 180) % 360 - 180
end

-- A place read: { lat, lon, zoom (how far the map was zoomed in, nil: not said) }; or nil and why those aren't one.
local function placeOf(lat: number?, lon: number?, zoom: number?): (any, string?)
	if not (lat and lon) then
		return nil, NOWHERE
	elseif math.abs(lat) > 85 and math.abs(lat) <= 180 and math.abs(lon) <= 85 then
		return nil, string.format("%s Did you mean %g, %g?", RANGE, lon, lat)
	elseif math.abs(lat) > 85 or math.abs(lon) > 540 then
		return nil, RANGE
	end
	return { lat = lat, lon = wrap(lon), zoom = zoom }, nil
end

-- The middle a short link's letters say (openstreetmap.org/go/...), and its zoom: each letter six bits, longitude's and latitude's taking turns,
-- halving the world each time; the signs at its end say what the zoom is short of three a letter.
local LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_~"
local function shortLink(code: string): (number?, number?, number?)
	local x, y, bits, short = 0, 0, 0, 0
	for c in string.gmatch((string.gsub(code, "@", "~")), ".") do
		local at = string.find(LETTERS, c, 1, true)
		if at then
			for k = 5, 1, -2 do
				x = x * 2 + bit32.extract(at - 1, k)
				y = y * 2 + bit32.extract(at - 1, k - 1)
			end
			bits += 3
		else
			short -= 1
		end
	end
	if bits < 6 or bits > 48 then
		return nil, nil, nil
	end
	return y * 180 / 2 ^ bits - 90, x * 360 / 2 ^ bits - 180, bits - 8 - short % 3
end

-- What a link's words may be followed by the place's two numbers, the surest first.
local WORDS = { "ll", "coordinate", "center", "q", "query", "sll", "destination", "daddr", "C" }

-- The place a link says; or nil and why there's none in it.
local function ofLink(s: string): (any, string?)
	local zoom, lat, lon = string.match(s, "[#&?]map=(%d+%.?%d*)/(-?%d+%.?%d*)/(-?%d+%.?%d*)")
	if lat then
		return placeOf(tonumber(lat), tonumber(lon), tonumber(zoom))
	end
	local low = string.lower(s)
	local code = string.match(s, "[oO][rR][gG]/go/([%w_~@=%-]+)")
	if code and (string.find(low, "osm%.org/go/") or string.find(low, "openstreetmap%.org/go/")) then
		local la, lo, z = shortLink(code)
		if not la then
			return nil, NOWHERE
		end
		return placeOf(la, lo, z)
	end
	-- (Google Maps: the middle of what's shown; else the place picked)
	lat, lon = string.match(s, "@" .. NUMBER .. "," .. NUMBER)
	if lat then
		return placeOf(tonumber(lat), tonumber(lon), tonumber(string.match(s, "@[^/]-,(%d+%.?%d*)z")))
	end
	lat, lon = string.match(s, "!3d" .. NUMBER .. "!4d" .. NUMBER)
	if lat then
		return placeOf(tonumber(lat), tonumber(lon), nil)
	end
	zoom = string.match(s, "[?&]z=(%d+%.?%d*)") or string.match(s, "[?&]zoom=(%d+%.?%d*)")
	for _, word in WORDS do
		lat, lon = string.match(s, "[?&#]" .. word .. "=" .. NUMBER .. "%s*[,;]%s*" .. NUMBER)
		if lat then
			return placeOf(tonumber(lat), tonumber(lon), tonumber(zoom))
		end
	end
	lat = string.match(s, "[?&#]m?lat=" .. NUMBER)
	lon = string.match(s, "[?&#]m?lon=" .. NUMBER) or string.match(s, "[?&#]lng=" .. NUMBER)
	if lat and lon then
		return placeOf(tonumber(lat), tonumber(lon), tonumber(zoom))
	end
	lat, lon = string.match(low, "^geo:" .. NUMBER .. "," .. NUMBER)
	if not lat then
		lat, lon = string.match(s, "/(-?%d+%.%d+),%s*([+-]?%d+%.%d+)")
	end
	if lat then
		return placeOf(tonumber(lat), tonumber(lon), tonumber(zoom))
	end
	return nil, if string.find(low, "openstreetmap%.org") or string.find(low, "osm%.org") then THING
		elseif string.find(low, "goo%.gl/") or string.find(low, "maps%.apple/p/") then SHORT
		else NOWHERE
end

-- The signs coordinates are written with, as plain ones (degrees, minutes and seconds between spaces; the long minus a short one).
local SIGNS = {
	["\u{B0}"] = " ", ["\u{BA}"] = " ", ["\u{2032}"] = " ", ["\u{2019}"] = " ", ["\u{2033}"] = " ", ["\u{201D}"] = " ", ["\u{2212}"] = "-",
	["\u{2013}"] = "-",
	["\u{A0}"] = " ", ["'"] = " ", ['"'] = " ",
}

-- The place two numbers say: "51.5, -0.12", "51,5; -0,12", "51.5 N 0.12 W", or in degrees, minutes and seconds.
local function ofNumbers(s: string): (any, string?)
	for sign, plain in SIGNS do
		s = string.gsub(s, sign, plain)
	end
	s = string.upper(s)
	for _, word in { "LATITUDE", "LONGITUDE", "LAT", "LON", "LNG" } do
		s = string.gsub(s, word, " ")
	end
	if string.find(s, "[^%d%s%.,;:=/|()+NSEW-]") then
		return nil, NOWHERE
	end
	-- (a comma for a decimal point: where there's no point, and one in each number)
	if not string.find(s, ".", 1, true) then
		local as, n = string.gsub(s, "(%d),(%d)", "%1.%2")
		s = if n == 2 then as else s
	end
	local function numbers(text: string): { number }
		local list = {}
		for n in string.gmatch(text, NUMBER) do
			table.insert(list, tonumber(n) or 0)
		end
		return list
	end
	-- (degrees, minutes, seconds: any of the last two may be missing)
	local function angle(list: { number }, from: number, count: number): number
		local whole = list[from]
		local rest = (if count >= 2 then list[from + 1] / 60 else 0) + (if count >= 3 then list[from + 2] / 3600 else 0)
		-- (-0 is no less than 0, but 1 / -0 is: "-0 7 39" is west of Greenwich)
		return if whole < 0 or 1 / whole < 0 then whole - rest else whole + rest
	end
	local _, letters = string.gsub(s, "[NSEW]", "")
	if letters > 0 then
		local before = string.find(s, "^%s*[NSEW]") ~= nil
		local found: any = {}
		for part, letter in if before then string.gmatch(s .. " ", "([NSEW])([^NSEW]*)") else string.gmatch(s, "([^NSEW]*)([NSEW])") do
			if before then
				part, letter = letter, part
			end
			local list = numbers(part)
			if #list < 1 or #list > 3 then
				return nil, NOWHERE
			end
			local a = angle(list, 1, #list)
			found[if letter == "N" or letter == "S" then "lat" else "lon"] = if letter == "S" or letter == "W" then -math.abs(a) else a
		end
		return placeOf(if letters == 2 then found.lat else nil, found.lon, nil)
	end
	local list = numbers(s)
	if #list ~= 2 and #list ~= 4 and #list ~= 6 then
		return nil, NOWHERE
	end
	local each = #list / 2
	return placeOf(angle(list, 1, each), angle(list, each + 1, each), nil)
end

-- The place `text` (as pasted) says: { lat, lon (degrees), zoom (the map's, nil: not said) }; or nil and, for the user, why not.
function CityPlace.read(text: any): (any, string?)
	-- (how long it is first: thousands of spaces take the next line a second)
	if type(text) == "string" and #text > 4000 then
		return nil, "That's a whole text, not a link. A map's own file is opened with Open A Map File."
	end
	local s = if type(text) == "string" then string.match(text, "^%s*(.-)%s*$") or "" else ""
	if s == "" then
		return nil, EMPTY
	end
	s = string.gsub(s, "%%(%x%x)", function(code: string): string
		return string.char(tonumber(code, 16) :: number)
	end)
	if string.find(s, "://", 1, true) or string.find(string.lower(s), "^geo:") or string.find(s, "^[%w%-]+%.[%w%-%.]+[/?#]") then
		return ofLink(s)
	end
	return ofNumbers(s)
end

-- What was understood, for under the box: "47.5596, 7.5886: a square 600 m across.".
function CityPlace.said(place: any, meters: number): string
	return string.format("%.4f, %.4f: a square %s across.%s", place.lat, place.lon,
		if meters >= 1000 then string.format("%g km", meters / 1000) else string.format("%g m", meters),
		if place.zoom and place.zoom < FAR
			then " That map was zoomed far out: zoom in until you see single streets, then copy its address again, if this isn't the spot."
			else "")
end

-- How many meters across size `name` (of SIZES) is, never more than MOST; Medium where there's no such.
function CityPlace.meters(name: any): number
	for _, size in CityPlace.SIZES do
		if size.name == name then
			return math.min(size.meters, CityPlace.MOST)
		end
	end
	return CityPlace.SIZES[2].meters
end

-- How many studs a meter is at scale `name` (of SCALES); Real Size where there's no such.
function CityPlace.studs(name: any): number
	for _, scale in CityPlace.SCALES do
		if scale.name == name then
			return scale.studs
		end
	end
	return CityPlace.SCALES[1].studs
end

-- Where lat, lon lies from the place's middle, in meters: x to the east, z to the south.
function CityPlace.toMeters(center: any, lat: number, lon: number): (number, number)
	local north, east = perDegree(center.lat)
	return wrap(lon - center.lon) * east, (center.lat - lat) * north
end

-- The latitude and longitude of the spot x meters east and z south of the place's middle.
function CityPlace.toDegrees(center: any, x: number, z: number): (number, number)
	local north, east = perDegree(center.lat)
	return center.lat - z / north, wrap(center.lon + x / east)
end

-- The square to ask a map server for, round a place `meters` across: { south, west, north, east } in degrees, MARGIN more on every side.
function CityPlace.box(center: any, meters: number): any
	local half = meters / 2 + CityPlace.MARGIN
	local south, west = CityPlace.toDegrees(center, -half, half)
	local north, east = CityPlace.toDegrees(center, half, -half)
	return { south = south, west = west, north = north, east = east }
end

return CityPlace
