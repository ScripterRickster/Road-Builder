--[[
	LessonsTrains: The tutorial's lesson about trains that run by themselves (see Tutorial, which says how a lesson is written).
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local RoadData = require(script.Parent.RoadData)
local TrainScript = require(script.Parent.TrainScript)

local S = Config.S

-- T: the tutorial (its helpers); ui: the panel, as it's given that.
return function(T: any, ui: any): { any }
	local TAB = "AI Trains"
	-- (how long a track has to be for two stations, each 120 studs long, and some way between them)
	local LEAST = 400
	local PLACE, MAKE = "[Place %s|Stop Placing|Place ]", "[Build Railway From Placed Points|Build ]"

	-- What there is in the place (asked for four times a second): how long the longest track is, and how many stations there are. Read again only once what's
	-- in the roads' folder is something else.
	local seen: { any }, long, stations = {}, 0, 0
	local function look()
		local folder = workspace:FindFirstChild(Config.ROADS_FOLDER)
		local now = if folder then folder:GetChildren() else {}
		local same = #now == #seen
		for i, m in now do
			same = same and seen[i] == m
		end
		if same then
			return
		end
		seen, long, stations = now, 0, 0
		for _, rec in RoadData.storedTracks() do
			local far = 0
			for i = 2, #rec.points do
				far += (rec.points[i] - rec.points[i - 1]).Magnitude
			end
			long = math.max(long, far)
		end
		for _, rec in AddOns.stored("stop") do
			stations += if rec.name == "Station" then 1 else 0
		end
	end
	local function track(): boolean
		look()
		return long >= LEAST - 1
	end
	local function both(): boolean
		look()
		return stations >= 2
	end
	local function kindStep(kind: string, title: string, text: string, when: () -> boolean): any
		return {
			title = title, tab = "Build", kind = kind, text = text, when = when,
			done = function(): boolean
				return ui.kind() == kind
			end,
		}
	end
	local function away(kind: string): string?
		return if ui.kind() ~= kind then string.format("Build is set to %s now. Set it to %s.", ui.shown(ui.kind()), ui.shown(kind)) else nil
	end

	local trains = {
		id = "trains",
		group = "Railways And Trams",
		title = "Trains That Run By Themselves",
		words = "ai npc automatic drive metro subway steam freight tram passengers ride driving moving",
		tabs = { TAB },
		learned = "Trains run on your tracks by themselves now. Build more track and more stations, and they go there too.",
		steps = {
			{
				title = "Clear The Old Points",
				tab = "Build",
				text = "You've placed points before and not built from them. New ones would be joined to them, so press [Clear Placed Points].",
				when = function(): boolean
					return T.placed() > 0 and not track()
				end,
				done = function(): boolean
					return T.placed() == 0
				end,
			},
			kindStep("Railway", "Set Build To Railway", "You'll have trains that run by themselves. They need a track: set [Build] to Railway.", function(): boolean
				return ui.kind() ~= "Railway" and not track()
			end),
			{
				title = "A Track To Run On",
				tab = "Build",
				kind = "Railway",
				text = string.format("Press " .. PLACE .. " and click where your track starts and where it ends, %d studs apart or more. Then press %s.", "Track Points", LEAST,
					MAKE),
				done = track,
				progress = function(): string?
					look()
					local n = T.placed()
					return away("Railway") or (if n == 1 then "Points placed: 1."
						elseif n > 1 then string.format("Points placed: %d. Now press Build Railway From Placed Points.", n)
						elseif long > 0 then string.format("Your track is %d studs long. Build one of %d or more.", math.round(long), LEAST) else nil)
				end,
			},
			kindStep("Station", "Set Build To Station", "Now the stations. Set [Build] to Station: each click builds one then.", function(): boolean
				return ui.kind() ~= "Station" and not both()
			end),
			{
				title = "Two Stations",
				tab = "Build",
				kind = "Station",
				text = "Press " .. string.format(PLACE, "Stations") .. ". Then click your track near one end, and near the other: that's two stations.",
				done = both,
				progress = function(): string?
					look()
					return away("Station") or (if stations == 1 then "Stations: 1 of 2." else nil)
				end,
			},
			{
				title = "Stop Placing Stations",
				tab = "Build",
				text = "Press [Stop Placing Stations|Place Stations], or each click in the 3D view builds one more.",
				when = function(): boolean
					return T.button("Build", "^Stop Placing Stations") ~= nil
				end,
				done = function(): boolean
					return T.button("Build", "^Stop Placing Stations") == nil
				end,
			},
			{
				title = "Run Trains",
				tab = TAB,
				text = "Press [Run Trains]. That's all it takes. Does Studio ask whether Road Builder may write scripts? Allow it, then press the button once more.",
				done = function(): boolean
					return TrainScript.find() ~= nil
				end,
			},
			{
				title = "Watch Them",
				tab = TAB,
				text = "Press Play (F5), at the top of Studio, and go to a station: a train comes, stops and opens its doors. Get in! No train comes? Studio's Output "
					.. "window (View tab) says why. Press Stop to come back here.",
			},
			{
				title = "Another Train",
				tab = TAB,
				text = "Set [Train] to another one: Steam Train, say. Then press [Update Trains Script]: only then does it run in your game. Press "
					.. "that whenever you've changed something on this page.",
				start = function(st: any)
					local there = TrainScript.find()
					st.train = if there then there:GetAttribute("Model") else nil
				end,
				done = function(st: any): boolean
					local there = TrainScript.find()
					return there ~= nil and there:GetAttribute("Model") ~= st.train
				end,
				progress = function(st: any): string?
					return if TrainScript.find() == nil then "No trains run yet: press Run Trains first, at the top of this page."
						elseif S.TrainModel ~= st.train then "Now press Update Trains Script." else nil
				end,
			},
		},
	}
	T.needs(trains, track, "There's no track yet", { "Two Stations", "Run Trains" })
	return { trains }
end
