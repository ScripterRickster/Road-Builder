--[[
	LessonsCity: The tutorial's lesson about a city from a map (see Tutorial, which says how a lesson is written, and CityTab): with the made-up town, so
	nothing's asked from the internet.
]]

local Config = require(script.Parent.Config)
local CityBuild = require(script.Parent.CityBuild)
local CityTab = require(script.Parent.CityTab)

local S = Config.S

-- T: the tutorial (its helpers); ui: the panel, as it's given that.
return function(T: any, _ui: any): { any }
	local TAB = "Import City"
	-- (the cities there were as the step came up, by their ids)
	local function before(st: any)
		st.were = {}
		for _, city in CityBuild.cities() do
			st.were[city.id] = true
		end
	end
	local function count(st: any): (number, number)
		local new, now = 0, 0
		for _, city in CityBuild.cities() do
			new += if st.were[city.id] then 0 else 1
			now += 1
		end
		return new, now
	end
	local function mapped(): boolean
		return (CityTab.now()) ~= nil
	end
	local lesson = {
		id = "import-city",
		group = "Everything Else",
		title = "Import A City",
		words = "openstreetmap osm real place town map streets world",
		tabs = { TAB },
		learned = "You can turn the streets of a real town into roads of yours now.",
		steps = {
			{
				title = "Get A Map",
				tab = TAB,
				text = "You'll build a whole little town from a map. Press [Try An Example]: it's a made-up town that comes with Road Builder, so nothing is asked "
					.. "from the internet.",
				done = mapped,
			},
			{
				title = "Choose What To Build",
				tab = TAB,
				text = "The map shows what would be built, seen from above, and what its colors mean. Set [Build] to Everything On The Map, and read what "
					.. "changes under it.",
				done = function(): boolean
					return S.CityBuild == "Everything On The Map"
				end,
			},
			{
				title = "Build It",
				tab = TAB,
				text = "Press [Build The City]. It counts the streets as it builds them; Cancel would stop it, and leave your place as it was. Then have a look "
					.. "round your town.",
				start = before,
				done = function(st: any): boolean
					return (count(st)) > 0
				end,
			},
			{
				title = "Take It Out Again",
				tab = TAB,
				text = "Press [Take It Out], and the town is gone, with all that came with it. Do you want to keep it? Then press Skip Step.",
				start = before,
				done = function(st: any): boolean
					local _, now = count(st)
					return now == 0 and next(st.were) ~= nil
				end,
			},
			{
				title = "Now A Real One",
				tab = TAB,
				text = "Whenever you like: find a town on openstreetmap.org, zoom in until you see single streets, copy the address and paste it in [Link Or "
					.. "Coordinates]. Then press [Get The Streets].",
			},
		},
	}
	T.needs(lesson, mapped, "There's no map yet", { "Build It" })
	T.needs(lesson, function(): boolean
		return #CityBuild.cities() > 0
	end, "There's no city yet", { "Take It Out Again" })
	return { lesson }
end
