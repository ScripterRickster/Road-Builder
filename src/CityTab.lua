--[[
	CityTab: The Import City tab (CityTab.tab), built apart from buildPanel (at the type checker's budget): the streets of a real place as roads. Which
	place: a link pasted (see CityPlace), its map from a server or from a file (see CitySource), or a made-up town that comes with the plugin
	(CityExample). What to build of it: every setting of Config.CITY, the panel's alone, no road keeps them. What was found, in a sentence, and what
	would be built, drawn from above (see CityPreview), again as choices change. Then building it, with a count and a Cancel (see CityBuild), and what
	can be done with a city that's there: built again, taken out, its word about who drew the map put back (see CityCredit).
	Nobody's asked for anything until Get The Streets is pressed, and nothing in the place changes until Build The City is.
]]

local Config = require(script.Parent.Config)
local CityBuild = require(script.Parent.CityBuild)
local CityCredit = require(script.Parent.CityCredit)
local CityExample = require(script.Parent.CityExample)
local CityPlace = require(script.Parent.CityPlace)
local CityPreview = require(script.Parent.CityPreview)
local CityRoads = require(script.Parent.CityRoads)
local CitySource = require(script.Parent.CitySource)
local CityTags = require(script.Parent.CityTags)
local CityThings = require(script.Parent.CityThings)
local LightsTab = require(script.Parent.LightsTab)

local S = Config.S
local DEFAULTS = Config.DEFAULTS
local CITY = Config.CITY

local CityTab: any = {}

local GET, FILE, EXAMPLE, BUILD, STOP = "Get The Streets", "Open A Map File", "Try An Example", "Build The City", "Cancel"
local AGAIN, BACK, OUT, SELECT = "Build It Again", "Put It Back", "Take It Out", "Select What's In Its Way"
local GOT = "Here it is: look at its map on this page, choose what to build, then press " .. BUILD .. "."
-- (what changes nothing of the map drawn: where it's from, how big, and what's only looked at as it's built)
local APART = { CityPlace = true, CitySize = true, CityGround = true, CityWhere = true, CityThoseToo = true }
-- (what CityBuild doesn't build yet: no switch for it, and it's said where a map has it, and only there. Empty this once it does)
CityTab.LATER = { CityRails = true, CityTrams = true }
-- (on the folder all roads are in: it wasn't there before a city was)
local CAME = "RoadBuilderCityMade"
-- dots on the map nearer to one another than this are one place (meters: a crossroads has one for each way in); the most lines in What's Left Out; and how
-- often Studio gets a frame while a map's read and worked out, in seconds (see Config.breathe)
local NEAR, MOST_LEFT, OFTEN = 40, 100, 0.3
-- the most ways cars go on a map may have to be worked out (a town center 1 km across has two thousand): with several times that many it takes minutes, and
-- they'd be too many to build anyway (see CITY.MOST_STREETS)
CityTab.MOST_WAYS = 6000

-- (a number as one reads it: 12,400; so many of something: "1 street", "3 streets"; "a, b and c"; "600 m", "1 km")
local function spaced(n: number): string
	local s, more = tostring(math.round(n)), 1
	while more > 0 do
		s, more = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
	end
	return s
end
local function many(n: number, one: string, more: string?): string
	return spaced(n) .. " " .. (if n == 1 then one else more or one .. "s")
end
local function listed(list: { string }): string
	return if #list < 2 then list[1] or "" else table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end
local function across(meters: number): string
	return if meters >= 1000 then string.format("%g km", meters / 1000) else string.format("%g m", meters)
end

-- What map `data` has, in the square that's wanted: streets, how many (each name once), and for each of CITY.PARTS, by its setting, how many streets
-- have it, or how many places. And ways: of how many pieces those streets are drawn.
local function onMap(data: any): { [string]: number }
	local set = table.clone(S)
	set.CityBuild = "Everything On The Map"
	local how = CityTags.how(set, data)
	local count: any, names, spots = { streets = 0, ways = 0 }, {} :: { [string]: boolean }, {} :: { [string]: any }
	for _, part in CITY.PARTS do
		count[part[1]] = 0
	end
	local function street(key: string, what: any, way: any)
		local name = key .. "|" .. (what.name or "#" .. way.id)
		if not names[name] then
			names[name] = true
			count[key] += 1
		end
	end
	local function place(key: string, at: any)
		spots[key] = spots[key] or {}
		for _, p in spots[key] do
			if (p.x - at.x) ^ 2 + (p.z - at.z) ^ 2 < NEAR ^ 2 then
				return
			end
		end
		table.insert(spots[key], at)
		count[key] += 1
	end
	local WHOLE = {
		driveway = "CityDriveways", service = "CityServiceRoads", alley = "CityServiceRoads", aisle = "CityServiceRoads", track = "CityRails",
		tram = "CityTrams",
	}
	local function inside(n: any): boolean
		return math.max(math.abs(n.x), math.abs(n.z)) <= data.size / 2
	end
	for i, way in data.ways do
		if i % 100 == 0 then
			Config.breathe()
		end
		local here = false
		for _, k in if way.area then {} else way.nodes do
			here = here or inside(data.nodes[k])
		end
		local what = if here then (CityTags.way(way.tags, how)) else nil
		if what and what.furniture then
			-- (a row of trees)
			for _, p in CityThings.row(data, way, how.scale) do
				count.CityFurniture += if math.max(math.abs(p[1]), math.abs(p[2])) <= data.size / 2 * how.scale then 1 else 0
			end
		end
		if what and what.ring then
			place("CityRoundabouts", data.nodes[way.nodes[1]])
		elseif what and (what.kind == "road" or WHOLE[what.kind]) then
			count.ways += 1
			street(WHOLE[what.kind] or "streets", what, way)
			local own = what.set
			for key, is in {
				CitySidewalks = own.LeftSidewalk or own.RightSidewalk, CityParking = own.LeftParking or own.RightParking,
				CityBikeLanes = own.LeftBikeLane or own.RightBikeLane, CityTurnLanes = what.turns ~= nil, CityRamps = what.link,
				CityBusLanes = own.LeftTransitLane or own.RightTransitLane or own.LeftHOVLane or own.RightHOVLane,
				CityBridges = what.bridge ~= nil or what.tunnel ~= nil, CitySpeeds = what.limit ~= nil, CityBumps = what.bump ~= nil,
			} do
				if is then
					street(key, what, way)
				end
			end
		end
	end
	for i, n in data.nodes do
		if i % 100 == 0 then
			Config.breathe()
		end
		local dot = if n.tags and inside(n) then (CityTags.node(n.tags, how)) else nil
		if dot then
			local stop = dot.stop and dot.stop.kind
			count.CityFurniture += if dot.furniture then 1 else 0
			for key, is in {
				CityLights = dot.lights ~= nil, CitySigns = dot.sign ~= nil, CityCrosswalks = dot.crossing ~= nil, CityBumps = dot.bump ~= nil,
				CityRoundabouts = dot.ring ~= nil, CityBusStops = stop == "Bus Stop", CityRails = stop == "Station", CityTrams = stop == "Tram Stop",
			} do
				if is then
					place(key, n)
				end
			end
		end
	end
	return count
end

-- What's to be built of map `data` with the panel as it is: { plan (a CityPlan, see CityRoads), made (what that was made from: how its roads bend, for
-- the drawing), left (they drive on the left there) }.
local function planned(data: any): any
	local how = CityTags.how(table.clone(S), data)
	local plan, made = CityRoads.plan(data, { how = how, breathe = Config.breathe })
	return { plan = plan, made = made, left = how.left }
end

-- Where the middle of a city `size` studs across goes: the middle of the place, or where the camera looks; on the ground, as high as most of it is there.
local function spot(size: number): Vector3
	local camera = workspace.CurrentCamera
	local x, z = 0, 0
	if S.CityWhere == "In Front Of The Camera" and camera then
		local from, look = camera.CFrame.Position, camera.CFrame.LookVector
		local hit = workspace:Raycast(from, look * 3000)
		local to = if hit then hit.Position else from + Vector3.new(look.X, 0, look.Z) * 500
		x, z = math.round(to.X), math.round(to.Z)
	end
	local heights = {}
	for i = -2, 2 do
		for k = -2, 2 do
			local hit = workspace:Raycast(Vector3.new(x + i * size / 6, 2000, z + k * size / 6), Vector3.yAxis * -4000)
			if hit then
				table.insert(heights, hit.Position.Y)
			end
		end
	end
	table.sort(heights)
	return Vector3.new(x, heights[math.ceil(#heights / 2)] or 0, z)
end

-- Flat grass under a city `size` studs across, its middle at `at`, in the city's folder: in as many pieces as it takes (a part is 2,048 studs at most),
-- a little lower than what was there, so the two don't flicker.
local GROUND = "Ground"
local function ground(folder: any, at: Vector3, size: number)
	local was = folder:FindFirstChild(GROUND)
	if was then
		was:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = GROUND
	local whole = size + 120
	local n = math.ceil(whole / Config.MAX_PART)
	for i = 1, n do
		for k = 1, n do
			local p = Instance.new("Part")
			p.Name, p.Anchored, p.Material, p.Color = "Grass", true, Enum.Material.Grass, Color3.fromRGB(104, 134, 82)
			p.Size = Vector3.new(whole / n, 4, whole / n)
			p.Position = at + Vector3.new((i - (n + 1) / 2) * whole / n, -2.1, (k - (n + 1) / 2) * whole / n)
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			p.Parent = model
		end
	end
	model.Parent = folder
end

-- Whether the terrain is a city's ground, as Ground Under Roads (Terrain tab) has it cut and filled under its streets: then there's no flat grass over it.
local function terrain(): boolean
	return Config.GROUND.asked(S)
end

-- What there was in the place where a city went (there: see CityBuild.build), and what can be done about it, in plain words; "": nothing's the matter.
local function inItsWay(there: any): string
	local list = {}
	local function say(n: number, one: string, more: string)
		table.insert(list, if n == 1 then one elseif n > 1 then string.format(more, spaced(n)) else nil)
	end
	say(#there.things, "Something of yours stands on its streets: move it away, or delete it.",
		"%s things of yours stand on its streets: move them away, or delete them.")
	say(there.twice, "One of its streets lies right on a road you had: delete the one you don't want.",
		"%s of its streets lie right on roads you had: delete the ones you don't want.")
	say(there.deep, "The ground is higher than one of its streets: set Ground Under Roads (Land > Terrain) to Keep It Off The Road, then press " .. AGAIN .. ".",
		"The ground is higher than %s of its streets: set Ground Under Roads (Land > Terrain) to Keep It Off The Road, then press " .. AGAIN .. ".")
	-- (flat grass is laid only where the roads leave the terrain as it is: see terrain)
	local lay = if terrain() then "set Ground Under Roads (Land > Terrain) to Leave It and turn Ground on" else "turn Ground on"
	say(there.open, "One of its streets has no ground under it: " .. lay .. ", then press " .. AGAIN .. ".",
		"%s of its streets have no ground under them: " .. lay .. ", then press " .. AGAIN .. ".")
	return table.concat(list, " ")
end

-- The tab open laid out with ui's field makers and actions (see TrafficTab.tab), and add, theme and C (as the panel's own), addOns (what CityBuild works
-- with: see there).
function CityTab.tab(ui: any)
	-- the map got last: { data (a CityData), what (what it's of, in words), name (for a list), asked ({ place, size } as they were then; nil: the example),
	-- has (see onMap) }; what's to be built of it (see planned; key: the settings that was with); what was built last; the city picked (its id); Cancel pressed
	local map: any, work: any, last: any = nil, nil, nil
	local picked: string? = nil
	local stopped = false
	-- (which of those a line of What's Left Out is about was looked at last)
	local seen = 0
	local image: any = nil
	local show: () -> ()
	-- (an action that reads or works out a map, which can take many seconds: with frames for Studio all the while)
	local function run(fn: () -> (), quiet: boolean?)
		ui.run(function()
			Config.breatheEvery(OFTEN, fn)
		end, quiet)
	end

	local function meters(): number
		return CITY.METERS[S.CitySize] or CITY.METERS["Medium (600 m)"]
	end
	local function key(): string
		local list = { S.DriveOn }
		for _, k in CITY.KEYS do
			table.insert(list, if APART[k] then "" else tostring(S[k]))
		end
		return table.concat(list, ";")
	end
	-- (all the panel's settings: a plan has only what isn't as the panel has it)
	local function whole(): string
		local list = {}
		for k in DEFAULTS do
			local v = S[k]
			table.insert(list, if APART[k] then "" elseif type(v) == "table" then table.concat(v, ",") else tostring(v))
		end
		return table.concat(list, ";")
	end
	-- The map worked out with the settings as they are, and drawn. (That can take some seconds: should they change meanwhile, once more.)
	local picture: any
	local function lay()
		local now, all = key(), whole()
		work = planned(map.data)
		work.key, work.whole = now, all
		local drawn = CityPreview.draw(work.plan, image, work.made)
		if drawn and drawn ~= image then
			pcall(function()
				picture.ImageContent = Content.fromObject(drawn)
			end)
		end
		image = drawn
		if key() ~= now then
			lay()
		end
	end
	-- (again once choices have changed, all of them that did at once: not while something else runs, then as that's done or the tab's opened again)
	local waiting, much = false, nil :: any
	local function later()
		if waiting then
			return
		end
		waiting = true
		task.defer(function()
			waiting = false
			if map and work and work.key ~= key() then
				run(function()
					much.Text = "Working it out again..."
					lay()
				end, true)
			end
			show()
		end)
	end
	-- (note: what's said before the rest, if anything)
	local function take(data: any, what: string, name: string, asked: any, note: string?)
		ui.setStatus("Got the map. Working out its streets...")
		local has = onMap(data)
		if has.ways > CityTab.MOST_WAYS then
			ui.setStatus(string.format("That map has %s pieces of street, far more than can be built at once: pick a smaller size, or a part with fewer streets.",
				spaced(has.ways)))
			return
		end
		map = { data = data, what = what, name = name, asked = asked, has = has }
		work = nil
		lay()
		ui.setStatus((if note then note .. " " else "") .. GOT)
	end

	--------------------------------------------------------------------------------
	ui.section("Which Place")
	ui.note(
		"Builds the streets of a real town as roads. Say which place, get its streets, look at the map of what would be built, then build it. Get The "
			.. "Streets asks a map server on the internet (overpass.private.coffee, run for free by a small group), once each time you press it. If "
			.. "that one's busy and there's another we may use, that's asked instead, once. They're only told which place you want, nothing about "
			.. "you. Studio may ask first whether Road Builder may reach that address: allow it. Open A Map File and Try An Example ask nobody. The "
			.. "streets become ordinary roads of yours: every page works on them afterwards, and their colors, curbs and lines are as you've set them "
			.. "on the other pages.",
		"The streets of a real place, as roads of yours. Nothing's asked from the internet until you press a button."
	)
	ui.textField("Link Or Coordinates", "CityPlace", "Paste it here")
	local understood = ui.note("")
	understood.Name = "Understood"
	ui.theme(understood, "TextColor3", ui.C.MainText)
	-- (a link is longer than its box: shown from where it starts, no further than the box goes)
	local fields = understood.Parent:GetChildren()
	local box = fields[#fields - 1]:FindFirstChildOfClass("TextBox")
	box.TextXAlignment, box.TextTruncate, box.ClipsDescendants = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd, true
	ui.choiceField("How Big", "CitySize", CITY.SIZES)
	local drop: any
	ui.button(GET, function()
		run(function()
			local place, why = CityPlace.read(S.CityPlace)
			if not place then
				ui.setStatus(why)
				return
			end
			local asked = { place = S.CityPlace, size = S.CitySize }
			ui.setStatus("Asking the map server for those streets. That can take some seconds.")
			local data: any, no: any = nil, nil
			Config.during(function()
				drop.Visible = false
			end, function()
				drop.Visible = true
				data, no = CitySource.fetch(place, meters(), ui.setStatus)
			end)
			if not data then
				ui.setStatus(no)
				return
			end
			local where = string.format("%.4f, %.4f", place.lat, place.lon)
			take(data, "of " .. where, "City at " .. where, asked)
		end)
		show()
	end)
	ui.button(FILE, function()
		run(function()
			local asked = { place = S.CityPlace, size = S.CitySize }
			ui.setStatus("Pick a map file in the window that Studio opens.")
			local data, why, note = CitySource.open((CityPlace.read(S.CityPlace)), meters())
			if not data then
				ui.setStatus(why)
				return
			end
			take(data, "in your file", "Map File", asked, note)
		end)
		show()
	end)
	ui.button(EXAMPLE, function()
		run(function()
			take(CityExample.data(), "of a small made-up town", "Example Town", nil)
		end)
		show()
	end)
	-- (as long as the map server's asked; under the others: a second click on Get The Streets isn't meant for this one)
	drop = ui.button(STOP, CitySource.cancel)
	drop.Visible = false
	ui.note(
		"How to get a link: 1. Open openstreetmap.org in your browser. 2. Find your town, and zoom in until you see single streets. 3. Copy the address at "
			.. "the top of the browser. 4. Paste it in Link Or Coordinates. A link from Google Maps or Apple Maps works too, and so do two numbers (latitude, "
			.. "longitude). How Big: how much of the map round that spot you want, 1 km across at most. How to get a map file: on openstreetmap.org, press "
			.. "Export at the top, choose the part you want, press the blue Export button, then open that file here. Files from Overpass Turbo (.json, "
			.. ".geojson) work too. Are you making a game that others play? Don't pick the street you live on: they could find out where that is.",
		"Find your town on openstreetmap.org, zoom in, copy the address, paste it above. Don't pick the street you live on."
	)

	--------------------------------------------------------------------------------
	local build = ui.section("What To Build")
	local found = ui.note("")
	found.Name = "Found"
	ui.theme(found, "TextColor3", ui.C.MainText)
	picture = Instance.new("ImageLabel")
	picture.Name = "Map"
	picture.BackgroundTransparency = 1
	picture.Size = UDim2.new(1, 0, 0, 240)
	picture.ScaleType = Enum.ScaleType.Fit
	ui.add(picture)
	local colors = ui.note("")
	colors.Name = "Colors"
	local drew = ui.note("Map: " .. CityCredit.LINE .. " (" .. CityCredit.LICENCE .. ")")
	drew.Name = "Drew"
	ui.choiceField("Build", "CityBuild", CITY.BUILDS)
	LightsTab.wider(build, 34)
	-- (a switch for each thing, for My Choice: with how many the map has, dim where it has none)
	local switches = {}
	for _, part in CITY.PARTS do
		if CityTab.LATER[part[1]] then
			continue
		end
		ui.toggleField(part[2], part[1])
		local rows = found.Parent:GetChildren()
		local row = rows[#rows]
		table.insert(switches, { key = part[1], name = part[2], row = row, label = row:FindFirstChildOfClass("TextLabel") })
	end
	ui.choiceField("Scale", "CityScale", CITY.SCALES)
	much = ui.note("")
	much.Name = "Much"
	ui.theme(much, "TextColor3", ui.C.MainText)
	local start = ui.button(BUILD, function()
		CityTab.build(false)
	end)
	local stop = ui.button(STOP, function()
		stopped = true
		ui.setStatus("Stopping...")
	end)
	local bar = Instance.new("Frame")
	bar.Name = "Progress"
	bar.Size = UDim2.new(1, 0, 0, 8)
	bar.BorderSizePixel = 0
	ui.theme(bar, "BackgroundColor3", ui.C.InputFieldBackground)
	local done = Instance.new("Frame")
	done.Name = "Done"
	done.Size = UDim2.fromScale(0, 1)
	done.BorderSizePixel = 0
	ui.theme(done, "BackgroundColor3", ui.C.MainButton)
	done.Parent = bar
	ui.add(bar)
	stop.Visible, bar.Visible = false, false
	ui.note(
		"Build: Streets Only is just the roads, with their bridges and roundabouts: the lightest for slow computers and phones. Streets And Sidewalks "
			.. "has sidewalks and crosswalks too. Everything On The Map builds all of it that Road Builder can: parking, bike lanes, traffic lights, "
			.. "signs and more. My Choice shows a switch for each of those, with how many of them the map has. Traffic lights are the heaviest: 100 to 700 "
			.. "parts for each intersection that has them, so turn those off first if it's slow. Street Furniture: the map's trees, "
			.. "street lamps, benches, trash cans, fire hydrants and bollards, each where the map has it (Road > Street Features: how they look, or "
			.. "models of your own), with any but Streets Only. Scale: Real Size is as big as the real place is next to you (1 meter is 3.57 studs); "
			.. "Smaller is a little less. The map above changes as you choose: it shows what would be built. What can't be built is left out, with a "
			.. "red dot there. Nothing in your place changes until you press Build The City. Cancel stops it part way, and leaves your place as it "
			.. "was.",
		"Streets Only is the lightest. My Choice lets you pick every single thing. The map shows what you'd get."
	)
	ui.header("More Choices")
	ui.toggleField("Fill In What's Missing", "CityFillIn")
	ui.toggleField("As In That Country", "CityCountryLooks")
	ui.choiceField("Drive On", "CityDriveOn", CITY.DRIVE_ON)
	ui.toggleField("Ground", "CityGround")
	ui.toggleField("Detailed Sidewalks", "CityDetailedSidewalks")
	ui.choiceField("Where", "CityWhere", CITY.WHERE)
	ui.note(
		"Fill In What's Missing: the map often doesn't say how many lanes a street has, or whether it has sidewalks. On, that's guessed from the street "
			.. "next to it and from what kind of street it is; off, only what a road can't do without is. As In That Country: lines and signs look "
			.. "as they do there, and traffic lights are that country's, as its template on Lights > Traffic Lights has them (a country without one gets the "
			.. "nearest there is); light models of your own, Working Lights, Green Time and Bike Signals stay as you set them there. Drive On: Automatic is as "
			.. "in that country; or pick Right or Left yourself. Ground: flat grass under the whole city; none is laid while Ground Under Roads "
			.. "(Land > Terrain) is on, as your terrain is the ground then. "
			.. "Detailed Sidewalks: with ramps at the corners, made of many more parts. Where: the middle of the city goes in the middle of your place, or "
			.. "where your camera looks.",
		"Fill In What's Missing guesses what the map leaves out. As In That Country: its lines, signs and traffic lights."
	)

	--------------------------------------------------------------------------------
	local section = ui.section("The City In Your Place")
	local whichRow = ui.row("City")
	local which = ui.control(whichRow, "TextButton")
	local about = ui.note("")
	about.Name = "About"
	local gone = ui.note("The line that tells players who drew the map is gone from this city. The map's makers let everybody use it for free, and ask only for "
		.. "that line. Press " .. BACK .. ".")
	gone.Name = "Gone"
	ui.theme(gone, "TextColor3", ui.C.MainText)
	local back = ui.button(BACK, function()
		ui.run(function()
			local city = CityTab.city()
			ui.record("Put The Map's Credit Back", function()
				CityBuild.beside(city.folder, function(folder: any)
					local why = CityCredit.put(folder, city.date)
					if why then
						error(why, 0)
					end
				end)
			end)
			ui.setStatus("Put it back: players see who drew the map again.")
		end)
		show()
	end)
	local way = ui.note("")
	way.Name = "InItsWay"
	ui.theme(way, "TextColor3", ui.C.MainText)
	-- (those of them that are still there)
	local function things(): { any }
		local list = {}
		for _, thing in if last then last.there.things else {} do
			table.insert(list, if thing:IsDescendantOf(workspace) then thing else nil)
		end
		return list
	end
	local select = ui.button(SELECT, function()
		local list = things()
		Config.Selection:Set(list)
		ui.setStatus(string.format("Selected %s on the city's streets: move %s away, or press Delete.", many(#list, "thing"), if #list == 1 then "it" else "them"))
	end)
	local leftRow = ui.row("What's Left Out")
	local leftPick = ui.control(leftRow, "TextButton")
	ui.toggleField("Streets I Changed Too", "CityThoseToo")
	ui.button(AGAIN, function()
		CityTab.build(true)
	end)
	ui.button(OUT, function()
		ui.run(function()
			local city = CityTab.city()
			-- (the folder cities' maps are kept in goes with the last of them; the one all roads are in, if it came with a city: once they're empty)
			local kept, roads = city.kept and city.kept.Parent, workspace:FindFirstChild(Config.ROADS_FOLDER)
			local works = table.clone(ui.addOns)
			works.batch = function(name: string, fn: () -> ())
				ui.addOns.batch(name, function()
					fn()
					for _, folder in { kept or false, if roads and roads:GetAttribute(CAME) then roads else false } do
						if folder and #folder:GetChildren() == 0 then
							folder.Parent = nil
						end
					end
				end)
			end
			local n = CityBuild.takeOut(works, city)
			ui.setStatus(string.format("Took it out: %s, and all that came with them. Undo (Ctrl+Z) brings it back.", many(n, "road")))
		end)
		show()
	end)
	ui.note(
		"Build It Again builds the same place with what's chosen above now, instead of the one that's there. Its map is kept in ServerStorage: the "
			.. "internet isn't asked again, and players can't see it. Streets you've changed by hand stay as they are, unless Streets I Changed Too "
			.. "is on. Take It Out takes the whole city away. Each is one step for Undo (Ctrl+Z). What's Left Out: what wasn't built, and why; pick "
			.. "one, and your camera goes there. For cars in your city, press Make Traffic Nodes On All Roads, then Add Traffic Script (Traffic > AI "
			.. "Traffic). The small line at the bottom right of players' screens says who drew the map. Its makers let everybody use it for free and "
			.. "ask only for that line. A script in the city's folder shows it, and goes when the city goes.",
		"Build It Again uses the same map with what's chosen now. For cars, see Traffic > AI Traffic."
	)

	--------------------------------------------------------------------------------
	-- The city picked, of those in the place: the last built, where none is. (An error, to be said, where there's none.)
	function CityTab.city(): any
		local list = CityBuild.cities()
		for _, city in list do
			if city.id == picked then
				return city
			end
		end
		return list[1] or error("There's no city from a map in this place.", 0)
	end
	-- (each by its name and number, where two are called the same)
	local function names(): ({ string }, { [string]: any })
		local list, by = {}, {}
		for _, city in CityBuild.cities() do
			local name, n = city.name, 1
			while by[name] do
				n += 1
				name = string.format("%s (%d)", city.name, n)
			end
			by[name] = city
			table.insert(list, name)
		end
		return list, by
	end
	ui.list(which, {
		names = function(): { string }
			return (names())
		end,
		get = function(): string
			return which.Text
		end,
		set = function(name: string)
			local _, by = names()
			picked = if by[name] then by[name].id else nil
			show()
		end,
	})
	-- (whether the city picked is the one built last: only of that one it's known what was left out, and what's in its way)
	local function newest(): boolean
		local now = CityBuild.cities()[1] and CityTab.city()
		return last ~= nil and now ~= nil and last.city.id == now.id
	end
	-- What wasn't built of it, a line for each name and reason ({ line }, { [line] = { those } }), and how many they are: first what should have been,
	-- then what of the user's is in its way, then what there's nothing like here, the same reasons together.
	local function leftOut(): ({ string }, { [string]: { any } }, number)
		local list, by, rank, all = {}, {} :: { [string]: { any } }, {} :: { [string]: string }, 0
		for _, one in if newest() then last.left else {} do
			local text = if one.name ~= "" then one.name .. ": " .. one.why elseif one.bad then "No name: " .. one.why
				else string.upper(string.sub(one.why, 1, 1)) .. string.sub(one.why, 2)
			if not by[text] then
				by[text] = {}
				table.insert(list, text)
				local mine = string.find(one.why, "is yours", 1, true) or string.find(one.why, "was there", 1, true) or string.find(one.why, "under the ground", 1, true)
				rank[text] = (if one.bad then "1" elseif mine then "2" else "3") .. one.why .. text
			end
			table.insert(by[text], one)
			all += 1
		end
		table.sort(list, function(a: string, b: string): boolean
			return rank[a] < rank[b]
		end)
		-- (several: with how many)
		for i, text in list do
			local n = #by[text]
			if n > 1 then
				list[i] = string.format("%s (%d)", text, n)
				by[list[i]] = by[text]
			end
			list[i] = if i <= MOST_LEFT then list[i] else nil
		end
		return list, by, all
	end
	-- The camera to the next of those a line of it is about (the first, for a line just picked).
	local function look(line: string, first: boolean)
		local _, by = leftOut()
		local those, camera = by[line], workspace.CurrentCamera
		leftPick.Text = line
		seen = if first then 1 elseif those then seen % #those + 1 else 1
		local one = those and those[seen]
		if one and camera then
			camera.CFrame = CFrame.lookAt(one.at + Vector3.new(0, 110, 80), one.at)
			ui.setStatus(string.format("%s. That's where your camera looks now%s", line, if #those > 1
				then string.format(" (%d of %d: pick it again for the next).", seen, #those) else "."))
		end
	end
	ui.list(leftPick, {
		names = function(): { string }
			return (leftOut())
		end,
		get = function(): string
			return leftPick.Text
		end,
		set = function(name: string)
			look(name, true)
		end,
		again = function()
			look(leftPick.Text, false)
		end,
	})

	-- How far the building has got: shown, or gone.
	local function going(on: boolean, share: number?)
		start.Visible, stop.Visible, bar.Visible = not on, on, on
		done.Size = UDim2.fromScale(math.clamp(share or 0, 0, 1), 1)
	end
	-- Builds the map as it's drawn; or, again, the city that's there from its own map, with what's chosen now. The one place that calls CityBuild.build.
	function CityTab.build(again: boolean)
		run(function()
			local instead = if again then CityTab.city() else nil
			local data, why = if map then map.data else nil, "Get a map first: press " .. GET .. ", " .. FILE .. " or " .. EXAMPLE .. "."
			if instead then
				data, why = CityBuild.data(instead)
			end
			if not data then
				error(why, 0)
			end
			-- (no city goes in without the line about who drew its map: if that can't be, it's said before anything's built)
			local no = if data.made then nil else CityCredit.refused()
			if no then
				error(no, 0)
			end
			local plan = (if not instead and work and work.whole == whole() then work else planned(data)).plan
			local at, flat, choices = if instead then instead.at else spot(plan.size), S.CityGround and not terrain(), {}
			local spared = S.CityGround and not flat
			local _, _, stop_ = CityBuild.count(plan, S)
			if stop_ then
				error(stop_, 0)
			end
			for _, k in CITY.KEYS do
				choices[k] = S[k]
			end
			stopped = false
			local fresh = workspace:FindFirstChild(Config.ROADS_FOLDER) == nil
			local result: any
			Config.during(function()
				going(false)
			end, function()
				going(true)
				result = CityBuild.build(ui.addOns, plan, {
					at = at, city = data, choices = choices, instead = instead, those = S.CityThoseToo,
					name = if instead then instead.name else map.name,
					progress = function(stage: string, n: number, of: number, name: string?)
						-- (laying them out first, "laying them out (3 of 70)", takes about as long as building them does)
						local laid, all = string.match(name or "", "%((%d+) of (%d+)%)$")
						going(true, if stage ~= "roads" then 1 elseif n > 0 then 0.5 + n / of / 2 elseif laid then tonumber(laid) / tonumber(all) / 2 else 0)
						stop.Visible = stage ~= "look"
						local called = if name and name ~= "" then ": " .. name else ""
						ui.setStatus(if stage == "roads" and n == 0 then "Getting the streets ready" .. called
							elseif stage == "roads" then string.format("Building street %d of %d%s", n, of, called)
							elseif stage == "lights" then string.format("Lights, signs and stops: %d of %d", n, of)
							elseif stage == "look" then "It's in your place. Looking at what's in its way..."
							else "Putting it all in your place...")
					end,
					cancelled = function(): boolean
						return stopped
					end,
					also = function(folder: any)
						if fresh then
							folder.Parent:SetAttribute(CAME, true)
						end
						if flat then
							ground(folder, at, plan.size)
						end
						local wrong = if data.made then nil else CityCredit.put(folder, data.date)
						if wrong then
							error(wrong, 0)
						end
					end,
				})
			end)
			if result.cancelled then
				ui.setStatus("Cancelled: your place is as it was.")
				return
			end
			last, picked = result, result.city.id
			leftPick.Text = ""
			ui.setStatus(CityBuild.said(result) .. (if spared then " No flat grass was laid: your terrain is the ground (Ground Under Roads is on)." else "")
				.. " Press F to see all of it. Undo (Ctrl+Z) takes it back.")
		end)
		show()
		later()
	end

	--------------------------------------------------------------------------------
	-- All that's said on the tab, as it now is.
	function show()
		local place, why = CityPlace.read(S.CityPlace)
		understood.Text = if place then CityPlace.said(place, meters()) else why or ""
		understood.Visible = S.CityPlace ~= ""

		local there = map ~= nil and work ~= nil
		picture.Visible, colors.Visible, much.Visible = there and image ~= nil, there, there
		drew.Visible = there and not map.data.made
		if there then
			local has, list = map.has, { many(map.has.streets, "street") }
			for _, one in { { "CityRoundabouts", "roundabout" }, { "CityLights", "place with traffic lights", "places with traffic lights" },
				{ "CityRails", "railway line" }, { "CityTrams", "tram line" } } do
				if has[one[1]] > 0 then
					table.insert(list, many(has[one[1]], one[2], one[3]))
				end
			end
			local asked = map.asked
			found.Text = string.format("The map %s, %s across, has %s; people drive on the %s there.%s", map.what, across(map.data.size), listed(list),
				if work.left then "left" else "right", if asked and (asked.size ~= S.CitySize or (asked.place ~= S.CityPlace and S.CityPlace ~= ""))
					then " (You've changed the place or How Big since: get the streets again for that.)" else "")
			if (CityTab.LATER.CityRails and has.CityRails > 0) or (CityTab.LATER.CityTrams and has.CityTrams > 0) then
				found.Text ..= " Railways and tram lines aren't built from maps yet."
			end
			colors.Text = CityPreview.words(work.plan)
			local count, warn, stop_ = CityBuild.count(work.plan, S, spot(work.plan.size))
			local bad = {}
			for _, one in work.plan.left do
				if one.bad and #bad < 3 then
					table.insert(bad, string.format("%s: %s.", if one.name == "" then "A street with no name" else one.name, one.why))
				end
			end
			much.Text = string.format("As it's set now that's %s, about %s parts.", many(count.streets, "road"), spaced(count.parts))
				.. (if count.bad > 0 then string.format(" %s can't be built right, a red dot each. %s%s", many(count.bad, "place"), table.concat(bad, " "),
					if count.bad > #bad then " And more." else "") else "")
				.. (if stop_ then " " .. stop_ elseif warn then " " .. warn else "")
		else
			found.Text = "No map yet. Get the streets of a place above, or try the example: then you see here what would be built."
		end
		for _, one in switches do
			local n = if there then map.has[one.key] else nil
			-- (street furniture: with whatever is built, but streets alone)
			one.row.Visible = S.CityBuild == "My Choice" or (one.key == "CityFurniture" and S.CityBuild ~= "Streets Only")
			one.label.Text = one.name .. (if n then string.format(" (%s)", if n == 0 then "none" else spaced(n)) else "")
			one.label.TextTransparency = if n == 0 then 0.5 else 0
		end

		local list, by = names()
		section.Visible = #list > 0
		if #list > 0 then
			local city = CityTab.city()
			for name, one in by do
				which.Text = if one.id == city.id then name else which.Text
			end
			whichRow.Visible = #list > 1
			local changed = CityBuild.changed(city)
			about.Text = string.format("%s%s%s.%s", city.name, if city.size then ", " .. across(math.round(city.size)) .. " across" else "", if city.date
				then ", from the map as it was on " .. string.sub(tostring(city.date), 1, 10) else "", if changed > 0
				then string.format(" You've changed %s of it by hand.", many(changed, "street")) else "")
			gone.Visible = CityCredit.missing(city.folder)
			back.Visible = gone.Visible
			way.Text = if newest() then inItsWay(last.there) else ""
			way.Visible, select.Visible = way.Text ~= "", newest() and #things() > 0
			local lines, _, all = leftOut()
			leftRow.Visible = #lines > 0
			leftPick.Text = if table.find(lines, leftPick.Text) then leftPick.Text else string.format("Pick one (%d)", all)
		end
		ui.fold()
	end

	for _, k in CITY.KEYS do
		local before = ui.refreshField[k]
		-- (nil: one of LATER's, which has no field)
		if before then
			ui.refreshField[k] = function()
				before()
				later()
			end
		end
	end
	-- (as the tab's opened, and after an undo: the city there may be gone, or back)
	table.insert(ui.shows, function()
		if picture.Parent.Parent.Parent.Visible then
			later()
		end
	end)
	-- (for the lesson: the map there is, and what's built of it)
	function CityTab.now(): (any, any)
		return map, work
	end
	show()
end

return CityTab
