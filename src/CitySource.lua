--[[
	CitySource: Getting the map of a place (see CityPlace) from OpenStreetMap: from a map server (fetch: one request for each press, one more to another
	server where there is one and the first is busy or doesn't answer, and none for a place it has), or from a file of the user's (open), an .osm from
	openstreetmap.org's Export, or a .json or .geojson from Overpass Turbo. What can't be had, or isn't a map, it says in a sentence for the user.
	Whichever it comes from, it's the same table for the same place, a CityData, of plain numbers and texts, which nobody changes afterwards:

	{ size (meters across what's wanted, round the middle), margin (how much more of the map is there on every side, see CityPlace.MARGIN), center
	({ lat, lon }), country (two capital letters; nil: nobody said), region ("CA-QC": it's in Quebec; nil: nobody said), left (whether they drive on the
	left; nil: nobody said), date (how old the map is, as text; nil: nobody said),
	nodes = { { x, z (meters east and south of the middle, to the nearest 0.1), tags (nil for most) } }: a node's number is its place in this list; those
	the ways go through, in the order they use them, then those that stand alone (bus stops, stations, trees, lamps). Ways meet only where they have the
	same node.
	ways = { { id (OSM's own number), nodes (their numbers, in the order it's drawn; closed: the first again at its end), tags, area (true: the
	outline of something flat, counterclockwise seen from above; nil: a line) } }, by id. Whole, however far out they go. }
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)
local CityPlace = require(script.Parent.CityPlace)
local Updates = require(script.Parent.Updates)

local plugin = PluginRef.plugin
local HttpService = game:GetService("HttpService")
local breathe = Config.breathe

local CitySource: any = {}

-- The map server asked: Private.coffee's, which any project may use (its terms: overpass.private.coffee). SECOND: the one asked, once, when that's busy or
-- doesn't answer. None is built in, as none of the public ones is for a plugin like this one (their rules, read on December 30, 2026:
-- wiki.openstreetmap.org/wiki/Overpass_API, Public Overpass API instances): the main one, overpass-api.de, is for those who work on the map ("usage in ... apps
-- that only use OpenStreetMap data is strongly discouraged"), and wants to be told who asks by User-Agent, which Roblox lets no script say; so is
-- France's; VK's (maps.vk.com) lets any project, but would have children's computers call a company in Russia; the rest want a key of one's own, and what's
-- in a plugin everybody can read.
-- A file in the plugin's repository (ADDRESS: by its number, whatever it's called) can name both, or say that none is to be asked ({ "server": "https://...",
-- "second": "https://...", "off": false }), so they can be changed for every copy at once: looked at every CHECK_EVERY seconds at most, and when a server doesn't
-- do, if that's AGAIN seconds ago; what it said is kept in the plugin's settings.
local SERVER, SECOND = "https://overpass.private.coffee/api/interpreter", nil :: string?
local ADDRESS = Updates.REPOSITORY .. "/contents/city_server.json"
local SERVER_KEY, CHECK_EVERY, AGAIN = "RoadBuilder_CityServer", 24 * 60 * 60, 10 * 60
-- (what Studio says, in small letters, where nobody answers at an address: other than when it's not let there)
local SILENT = { "connectfail", "dnsresolve", "netfail", "connectionclosed", "aborted", "serverprotocolerror", "sslverificationfail" }
-- seconds between two requests, and after an answer that it's busy; how many places got since Studio opened are kept
local BETWEEN, BUSY, KEPT = 10, 30, 4
-- the kinds of file that can be opened, and the most one may have (a server's answer too), in bytes (a map of 1 km has one or two million)
local FILES, MOST_BYTES = { "osm", "json", "geojson", "xml" }, 30 * 1024 * 1024
-- (how many degrees across a file may say it is, from south to north: openstreetmap.org's own are half of one at the most)
local WIDEST = 2
-- (so many things read, a frame is given if it's time for one: see Config.breathe)
local STEP = 200

-- What's kept of the map's tags, by key: true, that key alone; "parts", also those with more after a colon (parking:left:orientation). Nobody here
-- reads the others (names in other languages, notes, addresses, ...): whoever wants to read one more adds it here.
local KEYS: { [string]: any } = {}
for _, key in {
	"amenity", "area", "name", "ref", "layer", "level", "covered", "est_width", "lane_markings", "service", "direction", "shelter", "bench", "lit",
	"gauge", "electrified", "tracks", "station", "place", "orientation", "capacity", "noexit", "indoor", "segregated", "tracktype", "crossing_ref",
	"tactile_paving", "dual_carriageway", "driving_side", "motorroad", "priority_road", "usage", "platforms", "network", "natural", "emergency", "barrier",
	"leaf_type", "button_operated",
} do
	KEYS[key] = true
end
for _, key in {
	"highway", "railway", "public_transport", "lanes", "turn", "oneway", "width", "maxspeed", "surface", "bridge", "tunnel", "junction", "shoulder",
	"sidewalk", "footway", "cycleway", "bicycle", "kerb", "crossing", "bus", "psv", "hov", "taxi", "busway", "parking", "stop", "traffic_signals",
	"traffic_calming", "tram", "access", "motor_vehicle", "vehicle", "foot", "placement", "divider", "embedded_rails",
} do
	KEYS[key] = "parts"
end
CitySource.KEYS = KEYS

-- which railways and which places of theirs are asked for (and taken from a file, which has everything there is)
local RAILS = { rail = true, light_rail = true, narrow_gauge = true, tram = true, platform = true }
local STANDS = { station = true, halt = true, tram_stop = true }
-- (what's between "<!" and ">", or longer: see ofXml)
local ASIDE = { ["<!--"] = "-->", ["<![CDATA["] = "]]" .. ">" }
-- (kinds of highway that are places, not ways)
local FLAT = { platform = true, rest_area = true, services = true }

-- (what stands along streets, and away from them: see CityTags.FURNITURE)
local FURNITURE = {
	highway = { street_lamp = true }, natural = { tree = true }, amenity = { bench = true, waste_basket = true }, emergency = { fire_hydrant = true },
	barrier = { bollard = true },
}

local function wantedWay(tags: any): boolean
	return tags.highway ~= nil or RAILS[tags.railway or ""] == true or tags.public_transport == "platform" or tags.amenity == "parking"
		or tags.natural == "tree_row"
end
local function wantedDot(tags: any): boolean
	for key, values in FURNITURE do
		if values[tags[key] or ""] then
			return true
		end
	end
	return tags.highway == "bus_stop" or STANDS[tags.railway or ""] == true
end
-- Whether a closed way with these tags is an outline (a parking lot), not a line running round (a roundabout).
local function outline(tags: any): boolean
	if tags.area == "yes" or tags.area == "no" then
		return tags.area == "yes"
	end
	return tags.amenity ~= nil or tags.public_transport == "platform" or tags.railway == "platform" or FLAT[tags.highway or ""] == true
end

-- Those of `tags` that are kept, as texts; nil where none is.
local function keep(tags: any): any
	local kept: any = nil
	for k, v in if type(tags) == "table" then tags else {} do
		if type(k) == "string" and type(v) ~= "table" then
			local word = string.match(k, "^([^:]+):")
			local text = tostring(v)
			-- (one in another encoding can't be shown, nor kept with the city)
			if (KEYS[k] or (word and KEYS[word] == "parts")) and utf8.len(text) then
				kept = kept or {}
				kept[k] = text
			end
		end
	end
	return kept
end

--------------------------------------------------------------------------------
-- Reading what came: each gives { nodes = { [its name there] = { lat, lon, tags, id } }, ways = { { id, refs (its nodes' names), tags } },
-- date, country, left, bounds }; or nil and what's wrong with it ("page", "cut", "other", "busy", "big": see SAYS)
--------------------------------------------------------------------------------

local function newFound(): any
	return { nodes = {}, ways = {}, unnamed = 0 }
end
-- A place as it's written, as numbers; nil: it's nowhere on earth (nan and inf are numbers to tonumber).
local function spotOf(lat: any, lon: any): (number?, number?)
	local north, east = tonumber(lat), tonumber(lon)
	if north and east and math.abs(north) <= 90 and math.abs(east) <= 540 then
		return north, east
	end
	return nil, nil
end
-- OSM's number of something; nil: it has none, or one no number here can hold apart from the next.
local function numberOf(id: any): number?
	local n = tonumber(id)
	return if n and math.abs(n) < 2 ^ 53 then n else nil
end
-- How old a map says it is; nil: it doesn't.
local function dateOf(v: any): string?
	return if type(v) == "string" and #v <= 40 and string.find(v, "^%d%d%d%d%-%d%d%-%d%d") then v else nil
end
-- (a way read whole, if it's one that's wanted; one without a number gets one of its own: -1, -2, ...)
local function addWay(found: any, id: any, refs: { any }, tags: any)
	local kept = keep(tags)
	if kept and #refs >= 2 and wantedWay(kept) then
		local number = numberOf(id)
		if not number then
			found.unnamed -= 1
			number = found.unnamed
		end
		table.insert(found.ways, { id = number, refs = refs, tags = kept })
	end
end

-- What Overpass adds to an answer it couldn't finish.
local function remark(text: string): string
	return if string.find(text, "memory", 1, true) then "big" else "busy"
end

-- The answer of a map server, or the same as a file: { elements = { { type, id, ... } } }.
local function ofElements(data: any): (any, string?)
	if type(data.remark) == "string" and string.find(data.remark, "error", 1, true) then
		return nil, remark(data.remark)
	end
	local found = newFound()
	found.date = if type(data.osm3s) == "table" then dateOf(data.osm3s.timestamp_osm_base) else nil
	for i, e in data.elements do
		if i % STEP == 0 then
			breathe()
		end
		if type(e) ~= "table" then
			continue
		elseif e.error ~= nil then
			return nil, "cut"
		elseif e.type == "node" and e.id ~= nil then
			local was = found.nodes[e.id]
			local lat, lon = spotOf(e.lat, e.lon)
			if lat then
				found.nodes[e.id] = { lat = lat, lon = lon, tags = keep(e.tags) or (was and was.tags), id = numberOf(e.id) }
			end
		elseif e.type == "way" and type(e.nodes) == "table" then
			-- (asked for "with geometry", a way says where its nodes are itself)
			for k, at in if type(e.geometry) == "table" then e.geometry else {} do
				local ref, lat, lon = e.nodes[k], nil, nil
				if ref and type(at) == "table" and not found.nodes[ref] then
					lat, lon = spotOf(at.lat, at.lon)
				end
				if lat then
					found.nodes[ref] = { lat = lat, lon = lon, id = numberOf(ref) }
				end
			end
			addWay(found, e.id, e.nodes, e.tags)
		elseif e.type == "area" and type(e.tags) == "table" then
			local code = e.tags["ISO3166-1:alpha2"] or e.tags["ISO3166-1"]
			if type(code) == "string" and string.find(code, "^%u%u$") then
				found.country = code
				if e.tags.driving_side == "left" or e.tags.driving_side == "right" then
					found.left = e.tags.driving_side == "left"
				end
			end
			if e.tags["ISO3166-2"] == "CA-QC" then
				found.region = "CA-QC"
			end
		end
	end
	return found, nil
end

-- A GeoJSON file: { features = { { id = "way/123", properties = its tags, geometry } } }. It doesn't name the points of its lines: two that are in the
-- same spot are the same node.
local function ofFeatures(data: any): (any, string?)
	local found = newFound()
	found.date = dateOf(data.timestamp)
	local function nodeAt(at: any): string?
		local lat, lon = nil, nil
		if type(at) == "table" then
			lat, lon = spotOf(at[2], at[1])
		end
		if not lat then
			return nil
		end
		local ref = string.format("%.7f,%.7f", lon, lat)
		found.nodes[ref] = found.nodes[ref] or { lat = lat, lon = lon }
		return ref
	end
	for i, f in data.features do
		if i % STEP == 0 then
			breathe()
		end
		local shape = type(f) == "table" and f.geometry
		if type(shape) ~= "table" or type(shape.coordinates) ~= "table" then
			continue
		end
		local tags = if type(f.properties) == "table" then f.properties else {}
		local name = tostring(f.id or tags["@id"] or tags.id or "")
		tags = if type(tags.tags) == "table" then tags.tags else tags
		local kind, id = string.match(name, "^(%a+)/(%-?%d+)$")
		if shape.type == "Point" then
			local ref = nodeAt(shape.coordinates)
			if ref then
				found.nodes[ref].tags, found.nodes[ref].id = keep(tags), numberOf(id)
			end
		elseif kind ~= "relation" then
			local lines = if shape.type == "LineString" then { shape.coordinates }
				elseif shape.type == "Polygon" then { shape.coordinates[1] }
				elseif shape.type == "MultiLineString" then shape.coordinates
				else {}
			for _, line in lines do
				local refs = {}
				for _, at in if type(line) == "table" then line else {} do
					table.insert(refs, nodeAt(at))
				end
				addWay(found, id, refs, tags)
			end
		end
	end
	return found, nil
end

local MARKS = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'" }
-- An attribute's text as it's meant ("A &amp; B").
local function plain(s: string): string
	if not string.find(s, "&", 1, true) then
		return s
	end
	return (string.gsub(s, "&(#?%w+);", function(name: string): string?
		local code = tonumber(string.match(name, "^#(%d+)$")) or tonumber(string.match(name, "^#x(%x+)$") or "", 16)
		return MARKS[name] or (if code and code > 0 and code <= 0x10FFFF then utf8.char(code) else nil)
	end))
end

-- An .osm file: <osm> with its <node>s and <way>s, each with its <tag>s, a way with its <nd>s.
local function ofXml(text: string): (any, string?)
	local found = newFound()
	local at, count, root, done = 1, 0, false, false
	local open: any = nil
	-- (where the next comment begins, or a piece that's to be taken as it is, or a declaration: what's in the first two isn't the map's)
	local aside = 0
	while true do
		local s, e, close, name = string.find(text, "<(/?)([%a_][%w_:.%-]*)", at)
		if aside < at then
			aside = string.find(text, "<!", at, true) or math.huge
		end
		if not e then
			break
		elseif aside < (s :: number) then
			local shut = ASIDE[string.sub(text, aside, aside + 3)] or ASIDE[string.sub(text, aside, aside + 8)]
			local _, last = string.find(text, shut or "!", aside, true)
			if not last then
				return nil, "cut"
			end
			at = last + 1
			continue
		elseif not root then
			if name ~= "osm" then
				return nil, if string.find(string.lower(string.sub(text, 1, 400)), "<html", 1, true) then "page" else "other"
			end
			root = true
		end
		count += 1
		if count % STEP == 0 then
			breathe()
		end
		local attrs: { [string]: string } = {}
		local i = (e :: number) + 1
		while true do
			local _, b, key, mark = string.find(text, "^%s*([%a_][%w_:.%-]*)%s*=%s*([\"'])", i)
			local stop = if b then string.find(text, mark :: any, b + 1, true) else nil
			if not b then
				break
			elseif not stop then
				return nil, "cut"
			end
			attrs[key :: any] = string.sub(text, b + 1, stop - 1)
			i = stop + 1
		end
		local _, last, single = string.find(text, "^%s*(/?)>", i)
		if not last then
			return nil, "cut"
		end
		at = last + 1
		local whole = close == "/" or single == "/"
		if name == "tag" then
			if open and attrs.k and attrs.v then
				open.tags[plain(attrs.k)] = plain(attrs.v)
			end
		elseif name == "nd" then
			if open and open.refs and attrs.ref then
				table.insert(open.refs, attrs.ref)
				local lat, lon = spotOf(attrs.lat, attrs.lon)
				if lat and not found.nodes[attrs.ref] then
					found.nodes[attrs.ref] = { lat = lat, lon = lon, id = numberOf(attrs.ref) }
				end
			end
		elseif name == "node" or name == "way" or name == "relation" then
			if close == "" then
				-- (one deleted in an editor, not sent yet)
				local gone = attrs.action == "delete" or attrs.visible == "false"
				open = { kind = if gone then "gone" else name, id = attrs.id, attrs = attrs, tags = {}, refs = if name == "way" then {} else nil }
			end
			if whole and open then
				local lat, lon = spotOf(open.attrs.lat, open.attrs.lon)
				if open.kind == "node" and open.id and lat then
					found.nodes[open.id] = { lat = lat, lon = lon, tags = keep(open.tags), id = numberOf(open.id) }
				elseif open.kind == "way" then
					addWay(found, open.id, open.refs, open.tags)
				end
				open = nil
			end
		elseif name == "bounds" then
			local south, west = spotOf(attrs.minlat, attrs.minlon)
			local north, east = spotOf(attrs.maxlat, attrs.maxlon)
			-- (nonsense, or half the world: where its streets lie says it better)
			if south and north and south < north and north - south <= WIDEST then
				found.bounds = { south = south, west = west, north = north, east = if (east :: number) < (west :: number) then east + 360 else east }
			end
		elseif name == "meta" then
			found.date = dateOf(attrs.osm_base)
		elseif name == "remark" and close == "" then
			return nil, remark(string.sub(text, at, at + 200))
		elseif name == "error" then
			return nil, "cut"
		elseif name == "osm" and whole then
			done = true
		end
	end
	return if done then found else nil, if done then nil elseif root then "cut" else "other"
end

local function ofText(text: string): (any, string?)
	text = if string.sub(text, 1, 3) == "\239\187\191" then string.sub(text, 4) else text
	local first = string.match(text, "^%s*(.)")
	if first == "<" then
		return ofXml(text)
	elseif first ~= "{" then
		return nil, "other"
	end
	local ok, data = pcall(function(): any
		return HttpService:JSONDecode(text)
	end)
	breathe()
	if not ok or type(data) ~= "table" then
		return nil, "cut"
	elseif type(data.elements) == "table" then
		return ofElements(data)
	elseif type(data.features) == "table" then
		return ofFeatures(data)
	end
	return nil, "other"
end

--------------------------------------------------------------------------------
-- A CityData out of it
--------------------------------------------------------------------------------

-- How far across the square of degrees b is, in meters.
local function across(b: any): number
	local x0, z0 = CityPlace.toMeters({ lat = (b.south + b.north) / 2, lon = b.west }, b.south, b.west)
	local x1, z1 = CityPlace.toMeters({ lat = (b.south + b.north) / 2, lon = b.west }, b.north, b.east)
	return math.max(math.abs(x1 - x0), math.abs(z1 - z0))
end

-- The square of degrees a map is of that doesn't say so itself: where its nodes lie, but for a twentieth of them at either end, as a few long streets
-- and railways go on far past what was asked for (tried on three real places: their middle within 30 m). nil: there are none.
local function squareOf(found: any): any
	local lats, lons, seen = {}, {}, {} :: { [any]: boolean }
	local first: number? = nil
	for _, way in found.ways do
		for _, ref in way.refs do
			local n = found.nodes[ref]
			if n and not seen[ref] then
				seen[ref] = true
				first = first or n.lon
				local over = n.lon - (first :: number)
				table.insert(lats, n.lat)
				-- (on both sides of the 180th degree: counted on)
				table.insert(lons, if over > 180 then n.lon - 360 elseif over < -180 then n.lon + 360 else n.lon)
			end
		end
	end
	if #lats == 0 then
		return nil
	end
	table.sort(lats)
	table.sort(lons)
	local low, high = 1 + (#lats - 1) // 20, #lats - (#lats - 1) // 20
	return { south = lats[low], north = lats[high], west = lons[low], east = lons[high] }
end

-- The CityData of what was found, `meters` across round `place` (nil: round the middle of what's there): the ways that come near that square, and
-- their nodes numbered. Or nil and what's wrong ("empty", "away"; "middle": no place was given, and there's no street in its middle). Also how far across
-- all that was found is.
local function cityOf(found: any, place: any, meters: number): (any, string?, number)
	local b = if #found.ways == 0 then nil else found.bounds or squareOf(found)
	if not b then
		return nil, "empty", 0
	end
	local center = if place then { lat = place.lat, lon = place.lon } else { lat = (b.south + b.north) / 2, lon = (b.west + b.east) / 2 }
	local wide = meters / 2 + CityPlace.MARGIN
	local function tenth(v: number): number
		return math.round(v * 10) / 10 + 0
	end
	local laid: { [any]: any } = {}
	local function nodeOf(ref: any): any
		local n = found.nodes[ref]
		if n and not laid[ref] then
			local x, z = CityPlace.toMeters(center, n.lat, n.lon)
			laid[ref] = { x = tenth(x), z = tenth(z), tags = n.tags }
		end
		return laid[ref]
	end
	table.sort(found.ways, function(v: any, w: any): boolean
		return v.id < w.id
	end)
	local nodes, ways, number = {}, {}, {} :: { [any]: number }
	for i, way in found.ways do
		if i % STEP == 0 then
			breathe()
		end
		-- (a node the file doesn't have, or the same one twice running: left out)
		local refs, near = {}, false
		for _, ref in way.refs do
			local n = nodeOf(ref)
			if n and ref ~= refs[#refs] then
				local was = laid[refs[#refs]]
				near = near or (was ~= nil and math.max(was.x, n.x) >= -wide and math.min(was.x, n.x) <= wide
					and math.max(was.z, n.z) >= -wide and math.min(was.z, n.z) <= wide)
				table.insert(refs, ref)
			end
		end
		if not near then
			continue
		end
		local flat = #refs >= 4 and refs[1] == refs[#refs] and outline(way.tags)
		if flat then
			-- (some files have it turned round: always counterclockwise)
			local turn = 0
			for k = 2, #refs do
				local p, q = laid[refs[k - 1]], laid[refs[k]]
				turn += p.x * q.z - q.x * p.z
			end
			for k = 1, if turn > 0 then #refs // 2 else 0 do
				refs[k], refs[#refs + 1 - k] = refs[#refs + 1 - k], refs[k]
			end
		end
		local list = table.create(#refs)
		for k, ref in refs do
			if not number[ref] then
				table.insert(nodes, laid[ref])
				number[ref] = #nodes
			end
			list[k] = number[ref]
		end
		table.insert(ways, { id = way.id, nodes = list, tags = way.tags, area = if flat then true else nil })
	end
	if #ways == 0 then
		return nil, if place then "away" else "middle", across(b)
	end
	local alone = {}
	for ref, n in found.nodes do
		if not number[ref] and n.tags and wantedDot(n.tags) then
			local p = nodeOf(ref)
			if math.abs(p.x) <= wide and math.abs(p.z) <= wide then
				table.insert(alone, { id = n.id or 0, node = p })
			end
		end
	end
	table.sort(alone, function(v: any, w: any): boolean
		if v.id ~= w.id then
			return v.id < w.id
		end
		return if v.node.z ~= w.node.z then v.node.z < w.node.z else v.node.x < w.node.x
	end)
	for _, one in alone do
		table.insert(nodes, one.node)
	end
	return {
		size = meters, margin = CityPlace.MARGIN, center = center, country = found.country, region = found.region, left = found.left, date = found.date,
		nodes = nodes, ways = ways,
	}, nil, across(b)
end

-- What's said of what's wrong: with a file, and with a map server's answer.
local FILE_TIP = "it should be an .osm file from openstreetmap.org's Export, or a .json or .geojson one from Overpass Turbo."
local SAYS: { [string]: { [string]: string } } = {
	file = {
		page = "That file is a web page, not a map: " .. FILE_TIP,
		other = "That file isn't a map from OpenStreetMap: " .. FILE_TIP,
		cut = "That file is cut off, or damaged: save it once more, then open it again.",
		empty = "There are no streets in that file.",
		away = "The place in the box isn't on that file's map: take it out, or paste one that is.",
		middle = "There's no street in the middle of that file's map: paste a link to the part of it you want, then open it again.",
		busy = "The map server was busy when that file was made, so it isn't whole: get it once more.",
		big = "That file isn't whole: too much was asked for. Get a smaller part of the map.",
	},
	server = {
		busy = "The map server is busy. Try again in a minute, or open a map file.",
		silent = "The map server doesn't answer. Is this computer on the internet? Try again in a minute, or open a map file.",
		both = "Both map servers are busy, or don't answer. Try again in a minute, or open a map file.",
		big = "That's more than the map server gives at once: pick a smaller size, or open a map file.",
		empty = "Nobody has drawn a street there yet. Move the map and copy its address again.",
	},
}
SAYS.server.away = SAYS.server.empty
local NOT_A_MAP = "The map server's answer wasn't a map, or it was cut off. Try again in a minute, or open a map file."
local HOW = "the text under the buttons says how to get one (press More there)."

-- `text`, a map server's answer (server) or a file's contents, as a CityData `meters` across (nil: Medium) round `place` (nil: its middle). Returns
-- it, or nil and why not; and, where a file has more than that, what's taken of it.
function CitySource.read(text: string, place: any?, meters: number?, server: boolean?): (any, string?, string?)
	local size = math.min(meters or CityPlace.meters(nil), CityPlace.MOST)
	local found, wrong = ofText(text)
	local data: any, all = nil, 0
	if found then
		data, wrong, all = cityOf(found, place, size)
	end
	if not data then
		return nil, SAYS[if server then "server" else "file"][wrong or "other"] or NOT_A_MAP, nil
	end
	local more = not server and all > (size + 2 * CityPlace.MARGIN) * 1.1
	return data, nil, if more
		then string.format("That map is %.1f km across. Road Builder takes %g m of it at once, round %s: paste a link to the middle of the part you want "
			.. "for another.", all / 1000, size, if place then "the place in the box" else "its middle")
		else nil
end

--------------------------------------------------------------------------------
-- The map server
--------------------------------------------------------------------------------

-- What a map server is asked for a place `meters` across, in Overpass's own language: the first line says who asks (a plugin can't in a request's
-- headers), the last which country it's in, and whether that's Quebec, whose traffic lights are its own (see CityTags.part).
function CitySource.query(place: any, meters: number): string
	local b = CityPlace.box(place, meters)
	return "/* Road Builder (Roblox Studio plugin), github.com/ScripterRickster/Road-Builder */\n"
		.. string.format("[out:json][timeout:25][maxsize:67108864][bbox:%.6f,%.6f,%.6f,%.6f];\n", b.south, b.west, b.north, b.east)
		.. '(way[highway];way[railway~"^(rail|light_rail|narrow_gauge|tram|platform)$"];way[public_transport=platform];way[amenity=parking];'
		.. 'node[highway=bus_stop];node[railway~"^(station|halt|tram_stop)$"];node[highway=street_lamp];node[natural=tree];way[natural=tree_row];'
		.. 'node[amenity~"^(bench|waste_basket)$"];node[emergency=fire_hydrant];node[barrier=bollard];);\nout body;>;out body qt;\n'
		.. string.format('is_in(%.6f,%.6f)->.a;(area.a[admin_level="2"];area.a["ISO3166-2"="CA-QC"];);out tags;', place.lat, place.lon)
end

-- The map servers' addresses, the first to be asked first, and whether none is to be (see ADDRESS). trouble: one of them just didn't do.
local function servers(trouble: boolean?): ({ string }, boolean)
	local kept: any = plugin:GetSetting(SERVER_KEY)
	kept = if type(kept) == "table" then kept else {}
	if os.time() - (tonumber(kept.checked) or 0) >= (if trouble then AGAIN else CHECK_EVERY) then
		local ok, said = pcall(function(): any
			return HttpService:JSONDecode(HttpService:GetAsync(ADDRESS, true, { Accept = "application/vnd.github.raw+json" }))
		end)
		if ok and type(said) == "table" then
			local function address(v: any): string?
				return if type(v) == "string" and string.find(v, "^https://%w") then v else nil
			end
			kept.url, kept.second, kept.off = address(said.server), address(said.second), said.off == true
		end
		kept.checked = os.time()
		plugin:SetSetting(SERVER_KEY, kept)
	end
	local list = { kept.url or SERVER }
	table.insert(list, kept.second or SECOND)
	return list, kept.off == true
end
local function hostOf(url: string): string
	return string.match(url, "^https://([^/]+)") or url
end

-- the thread that's asking (nil: none; an answer that comes to any other was called off: see cancel); until when (os.clock) it isn't to be asked again; when
-- it was asked last, and when before that; the places got, the last first ({ key, data })
local asking: thread?, till, last, before = nil, 0, -math.huge, -math.huge
local got: { any } = {}

-- How many seconds the map server isn't to be asked again yet (Get The Streets waits as long); 0: it may be.
function CitySource.wait(): number
	return math.max(0, math.ceil(till - os.clock()))
end

-- Whether this thread, which was asking, was called off meanwhile: nobody else is asked then, and what comes is thrown away.
local function dropped(): boolean
	return asking ~= coroutine.running()
end

-- One request to the map server at `url`: the CityData; or nil and why not, and where another server may do better, how it is: "busy", "silent" (nobody
-- answers).
local function request(url: string, place: any, meters: number): (any, string?, string?)
	local ok, r = pcall(function(): any
		return if dropped() then nil else HttpService:RequestAsync({
			Url = url,
			Method = "POST",
			Headers = { ["Content-Type"] = "application/x-www-form-urlencoded" },
			Body = "data=" .. HttpService:UrlEncode(CitySource.query(place, meters)),
		})
	end)
	if dropped() then
		return nil, nil, nil
	elseif not ok then
		local why = string.sub(tostring(r), 1, 200)
		local low = string.lower(why)
		if string.find(low, "timed ?out") then
			till = os.clock() + BUSY
			return nil, SAYS.server.busy, "busy"
		end
		for _, sign in SILENT do
			if string.find(low, sign, 1, true) then
				return nil, SAYS.server.silent, "silent"
			end
		end
		if string.find(low, "not enabled", 1, true) then
			return nil, "This place doesn't let anything ask the internet: turn on Allow HTTP Requests in its settings (Security), then press it again. Or open a "
				.. "map file: that asks nobody."
		end
		-- (Studio doesn't always say whether it was refused, or there's no way there)
		return nil, "Couldn't get the streets (" .. why .. "). If Studio asked whether Road Builder may reach " .. hostOf(url)
			.. ", allow it (Plugins tab > Manage Plugins changes it later), then press it again. Or open a map file: that asks nobody."
	end
	local code = tonumber(r.StatusCode) or 0
	till = os.clock() + BETWEEN
	if code == 429 or (code >= 502 and code <= 504) then
		till = os.clock() + BUSY
		return nil, SAYS.server.busy, "busy"
	elseif not r.Success then
		return nil, string.format("The map server said no (HTTP %d %s). Open a map file instead: %s", code,
			string.sub(tostring(r.StatusMessage or ""), 1, 80), HOW)
	end
	local body = tostring(r.Body)
	if #body > MOST_BYTES then
		return nil, SAYS.server.big
	end
	local data, why = CitySource.read(body, place, meters, true)
	local busy = why == SAYS.server.busy
	till = if busy then os.clock() + BUSY else till
	return data, why, if busy then "busy" else nil
end

-- (all of it, see fetch)
local function ask(place: any, meters: number, say: (string) -> ()): (any, string?)
	local OFF = "Getting streets from the internet is off for now. A map file works: " .. HOW
	local list, off = servers()
	if off then
		return nil, OFF
	end
	local first = list[1]
	local data, why, how = request(first, place, meters)
	if not how then
		return data, why
	end
	-- (the file may name others by now)
	list, off = servers(true)
	if off then
		return nil, OFF
	end
	for _, url in list do
		if url ~= first and not dropped() then
			say(string.format("The map server %s, so another one is asked: %s. Should Studio ask whether Road Builder may reach it, allow it.",
				if how == "busy" then "is busy" else "doesn't answer", hostOf(url)))
			local data2, why2, how2 = request(url, place, meters)
			return data2, if how2 then SAYS.server.both else why2
		end
	end
	return nil, why
end

-- Calls off what's being asked (see fetch, which comes back at once): its answer is thrown away whenever it comes, as Studio can't stop waiting for it. The next
-- may be asked at once; called off again and again, though, no more than two in BETWEEN seconds.
function CitySource.cancel()
	if asking then
		asking, till = nil, math.max(till, before + BETWEEN)
	end
end

-- The CityData of `place`, `meters` across (see CityPlace), from the map server (waiting for its answer, or cancel); or nil and why not. One request for each
-- press at most, and one more to another server, where there is one and the first is busy or doesn't answer (say, optional: told so, a sentence for the
-- user): none for a place it has, while another is under way, or too soon after the last.
function CitySource.fetch(place: any, meters: number, say: ((string) -> ())?): (any, string?)
	meters = math.min(meters, CityPlace.MOST)
	local key = string.format("%.5f,%.5f,%g", place.lat, place.lon, meters)
	for _, one in got do
		if one.key == key then
			return one.data, nil
		end
	end
	if asking and coroutine.status(asking) ~= "dead" then
		return nil, "The map server is being asked already: wait for its answer."
	end
	local wait = CitySource.wait()
	if wait > 0 then
		return nil, string.format("The map server was asked a moment ago: try again in %d second%s.", wait, if wait == 1 then "" else "s")
	end
	before, last = last, os.clock()
	-- (in a thread of its own, as it can't be stopped while it waits; dead without an answer: Studio stopped it part way)
	local answer: any = nil
	local mine = task.spawn(function()
		asking = coroutine.running()
		answer = table.pack(pcall(ask, place, meters, say or function() end))
	end)
	while not answer and asking == mine and coroutine.status(mine) ~= "dead" do
		task.wait()
	end
	if asking ~= mine then
		return nil, "Cancelled: nothing was changed."
	end
	asking = nil
	local ok, data, why = false, nil :: any, nil :: string?
	if answer then
		ok, data, why = table.unpack(answer, 1, 3)
	end
	if not ok then
		return nil, NOT_A_MAP
	elseif data then
		table.insert(got, 1, { key = key, data = data })
		got[KEPT + 1] = nil
	end
	return data, why
end

--------------------------------------------------------------------------------
-- A map file
--------------------------------------------------------------------------------

-- Has the user pick a map file (Studio's own window; it waits for that), and reads it as a CityData `meters` across round `place` (nil: the middle of
-- its map). Returns it; or nil and why not; and what's taken of a bigger one (see read).
function CitySource.open(place: any?, meters: number?): (any, string?, string?)
	local studio: any = game:GetService("StudioService")
	-- (its newer name, where this Studio has it)
	local new = pcall(function(): any
		return studio.PromptImportFileAsync
	end)
	local ok, file = pcall(function(): any
		return if new then studio:PromptImportFileAsync(FILES) else studio:PromptImportFile(FILES)
	end)
	if not ok then
		return nil, "Studio couldn't open the file (" .. string.sub(tostring(file), 1, 200) .. ").", nil
	elseif not file then
		return nil, "No file was opened (Studio takes none over 100 MB).", nil
	end
	local read, text = pcall(function(): any
		return file:GetBinaryContents()
	end)
	if not read or type(text) ~= "string" then
		return nil, "Studio couldn't read that file (" .. string.sub(tostring(text), 1, 200) .. ").", nil
	elseif #text > MOST_BYTES then
		return nil, string.format("That file has %d MB, far more than a city of 1 km: save a smaller part of the map.", math.ceil(#text / 1024 / 1024)), nil
	end
	local fine, data, why, note = pcall(CitySource.read, text, place, meters)
	if not fine then
		return nil, SAYS.file.cut, nil
	end
	return data, why, note
end

return CitySource
