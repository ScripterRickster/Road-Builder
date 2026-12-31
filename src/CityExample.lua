--[[
	CityExample: A small made-up town, 300 m across, for the Import City tab's Try An Example and its lesson: a CityData (see CitySource) that asks
	nobody for anything. No map of anywhere is in it, so what's built of it needs no word about who drew it (made: see CityTab).
	Main Street, with parking and bike lanes, crosses North Avenue at traffic lights and ends on a roundabout; River Walk goes under Hill Road's bridge;
	Mill Lane is a dead end. All of it can be built. (The town the tests go by, too, but for its railway: tests/fixtures/city_data.luau.)
]]

-- { x, z (meters east and south of its middle), tags }
local NODES: { any } = {
	{ -210, 0 }, { -110, 0 }, { -76, 0, { highway = "crossing", ["crossing:markings"] = "zebra", ["crossing:signals"] = "yes" } },
	{ -66, 0, { highway = "traffic_signals" } }, { -54, 0, { highway = "traffic_signals" } }, { 0, 0 },
	{ 40, 0, { highway = "crossing", ["crossing:markings"] = "zebra" } }, { 60, 0 }, { 96, 0 }, { -66, -210 }, { -66, 100 }, { -66, 210 },
	{ -54, 210 }, { -54, 100 }, { -54, -210 }, { 0, 100 }, { 56, 100 }, { 96, 100 }, { 210, 100 }, { 124, 0 }, { 119.9, -9.9 }, { 110, -14 },
	{ 100.1, -9.9 }, { 100.1, 9.9 }, { 110, 14 }, { 119.9, 9.9 }, { 210, 0 }, { 100, 40 }, { 80, 70 }, { 76, 90 }, { 76, 110 },
	{ 76, 130 }, { 76, 210 },
	{ 0, 8, { highway = "stop", direction = "backward" } }, { 0, 50, { traffic_calming = "table" } },
	{ -110, -90, { highway = "turning_circle" } }, { -6, 8 }, { -6, 94 }, { -150, -120 }, { -180, -150 }, { 60, -25 }, { 40, -25 }, { 80, -25 },
	{ 80, -55 }, { 40, -55 },
	{ 10, -70 }, { 10, -110 },
	{ 20, 9, { highway = "bus_stop", name = "Town Hall", shelter = "yes", bench = "yes" } }, { -30, 9.5, { highway = "street_lamp" } },
	{ -90, -10, { natural = "tree" } }, { 120, -60, { natural = "tree", leaf_type = "needleleaved" } }, { 7, 40, { amenity = "bench" } },
	{ 7, 44, { amenity = "waste_basket" } }, { -104.5, -50, { emergency = "fire_hydrant" } }, { 30, 60, { barrier = "bollard" } },
}
-- { id, its nodes, tags, whether it's the outline of something flat }
local WAYS: { any } = {
	{
		101, { 1, 2, 3, 4 },
		{
			highway = "secondary", name = "Main Street", lanes = "2", maxspeed = "50", surface = "asphalt", sidewalk = "both",
			["cycleway:both"] = "lane", ["parking:both"] = "lane", ["parking:both:orientation"] = "parallel",
		},
	},
	{
		102, { 4, 5 },
		{
			highway = "secondary", name = "Main Street", lanes = "2", maxspeed = "50", surface = "asphalt", sidewalk = "both",
			["cycleway:both"] = "lane", ["parking:both"] = "no",
		},
	},
	{
		103, { 5, 6, 7, 8, 9 },
		{
			highway = "secondary", name = "Main Street", lanes = "2", maxspeed = "50", surface = "asphalt", sidewalk = "both",
			["cycleway:both"] = "lane", ["parking:both"] = "lane", ["parking:both:orientation"] = "parallel",
		},
	},
	{
		104, { 10, 4, 11, 12 },
		{ highway = "primary", name = "North Avenue", lanes = "2", oneway = "yes", maxspeed = "50", sidewalk = "right", ["turn:lanes"] = "left|through" },
	},
	{ 105, { 13, 14, 5, 15 }, { highway = "primary", name = "North Avenue", lanes = "2", oneway = "yes", maxspeed = "50", sidewalk = "right" } },
	{ 106, { 11, 14, 16, 17 }, { highway = "tertiary", name = "Hill Road", maxspeed = "50", surface = "asphalt" } },
	{ 107, { 17, 18 }, { highway = "tertiary", name = "Hill Road", maxspeed = "50", surface = "asphalt", bridge = "yes", layer = "1" } },
	{ 108, { 18, 19 }, { highway = "tertiary", name = "Hill Road", maxspeed = "50", surface = "asphalt" } },
	{ 109, { 20, 21, 22, 23, 9, 24, 25, 26, 20 }, { highway = "secondary", junction = "roundabout", lanes = "1" } },
	{ 110, { 20, 27 }, { highway = "secondary", name = "East Road", lanes = "2", sidewalk = "no" } },
	{ 111, { 25, 28, 29, 30, 31, 32, 33 }, { highway = "residential", name = "River Walk", width = "6", ["sidewalk:left"] = "yes" } },
	{
		112, { 6, 34, 35, 16 },
		{ highway = "residential", name = "Park Street", ["sidewalk:left"] = "yes", ["sidewalk:right"] = "separate", ["parking:left"] = "lane" },
	},
	{ 113, { 2, 36 }, { highway = "residential", name = "Mill Lane" } },
	{ 114, { 37, 38 }, { highway = "footway", footway = "sidewalk" } },
	{ 115, { 36, 39, 40 }, { highway = "path" } },
	{ 116, { 8, 41 }, { highway = "service", service = "driveway" } },
	{ 117, { 42, 41, 43, 44, 45, 42 }, { amenity = "parking", surface = "asphalt" }, true },
	{ 119, { 46, 47 }, { natural = "tree_row" } },
}

local CityExample: any = {}

-- The town, as a table of its own.
function CityExample.data(): any
	local data: any = { size = 300, margin = 60, center = { lat = 50, lon = 8 }, country = "DE", left = false, made = true, nodes = {}, ways = {} }
	for i, n in NODES do
		data.nodes[i] = { x = n[1], z = n[2], tags = if n[3] then table.clone(n[3]) else nil }
	end
	for i, w in WAYS do
		data.ways[i] = { id = w[1], nodes = table.clone(w[2]), tags = table.clone(w[3]), area = w[4] }
	end
	return data
end

return CityExample
