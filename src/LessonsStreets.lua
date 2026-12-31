--[[
	LessonsStreets: The tutorial's lessons (see Tutorial, which says how a lesson is written): Streets: what a road has along it, and where roads
	cross. They go the way one changes a road one has: it's selected (where there's none, one is built first), something is set on a tab, and that
	tab's Apply button gives it to the road.
]]

local Banking = require(script.Parent.Banking)
local Config = require(script.Parent.Config)
local Driveways = require(script.Parent.Driveways)
local PlacedPoints = require(script.Parent.PlacedPoints)
local PluginRef = require(script.Parent.PluginRef)
local RoadData = require(script.Parent.RoadData)
local Street = require(script.Parent.Street)

local S = Config.S
local DEFAULTS = Config.DEFAULTS
local Selection = Config.Selection

-- T: the tutorial (its helpers); ui: the panel, as it's given that.
return function(T: any, ui: any): { any }
	--------------------------------------------------------------------------------
	-- The roads there are, and those selected
	--------------------------------------------------------------------------------

	-- (what the panel's status says; and whether one of its tools is on: a click in the place does something then, and selects nothing)
	local function status(): string
		return ui.statusLabel.Text
	end
	local function busy(): boolean
		return PluginRef.plugin:IsActivated()
	end
	local function same(a: any, b: any): boolean
		return if type(a) == "table" and type(b) == "table" then table.concat(a, ",") == table.concat(b, ",") else a == b
	end

	-- (a setting of a road; one that's older than that setting has the default)
	local function has(rec: any, key: string): any
		local v = rec.settings[key]
		return if v == nil then DEFAULTS[key] else v
	end
	-- What a road's Model has kept with it, where these lessons can do anything with it; or nil, and what it is instead. (Asked several times a
	-- second: read again only where that, or where it stands, has changed.)
	local read: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
	local function kept(m: any): (any, string?)
		local text, pivot = m:GetAttribute(RoadData.DATA_ATTR), m:GetPivot()
		local it = read[m]
		if not it or it.text ~= text or it.pivot ~= pivot then
			local rec = RoadData.readRoad(m)
			it = {
				text = text, pivot = pivot, rec = rec, what = if not rec then "something that isn't a road"
					elseif rec.track then "a railway track"
					elseif rec.ramp then "a ramp"
					elseif rec.roundabout then "a roundabout"
					elseif has(rec, "Style") ~= "Generated" then "a road made of a model, which can't have this"
					else nil,
			}
			read[m] = it
		end
		return if it.what then nil else it.rec, it.what
	end
	-- (each Model that has something kept with it in `parent`, or in a folder or group there)
	local function each(parent: any, fn: (any) -> ())
		for _, m in if parent then parent:GetChildren() else {} do
			if m:IsA("Model") and m:GetAttribute(RoadData.DATA_ATTR) then
				fn(m)
			elseif m:IsA("Folder") or m:IsA("Model") then
				each(m, fn)
			end
		end
	end
	-- The roads in the place, looked for again once something has been built, or they're two seconds old.
	local found: any = { at = -math.huge, last = nil, list = {} }
	local function roads(): { any }
		if os.clock() - found.at > 2 or found.last ~= ui.built() then
			found = { at = os.clock(), last = ui.built(), list = {} }
			each(workspace:FindFirstChild(Config.ROADS_FOLDER), function(m: any)
				table.insert(found.list, (kept(m)))
			end)
		end
		return found.list
	end
	-- Whether two of them meet at an intersection.
	local function crossing(): boolean
		local there = {}
		for _, rec in roads() do
			there[rec.id] = true
		end
		for _, rec in roads() do
			for _, id in rec.joins or {} do
				if there[id] then
					return true
				end
			end
		end
		return false
	end
	-- The roads selected (any part of each; no more than `most`), and what the first thing selected that's none is.
	local function selected(most: number): ({ any }, string?)
		local list, seen, other = {}, {}, nil :: string?
		for i, inst in Selection:Get() do
			-- (it's looked at several times a second: with all of a big place selected, not at all of that)
			if #list == most or i > 50 then
				break
			end
			local m = inst
			while m and not (m:IsA("Model") and m:GetAttribute(RoadData.ID_ATTR)) do
				m = m.Parent
			end
			if not m then
				other = other or string.format("'%s', which isn't a road you've built", inst.Name)
			elseif not seen[m] then
				seen[m] = true
				local rec, what = kept(m)
				table.insert(list, rec)
				other = other or what
			end
		end
		return list, other
	end
	-- The road selected; or nil, and what to do about it.
	local function chosen(): (any, string?)
		local list, other = selected(1)
		if list[1] then
			return list[1], nil
		elseif busy() then
			return nil, "One of the panel's tools is still on, so a click selects nothing. Press its button first: it says Stop."
		elseif other then
			return nil, string.format("Selected: %s. Click a road you've built.", other)
		end
		return nil, "No road is selected. Click your road."
	end
	local function unchosen(): string?
		local _, why = chosen()
		return why
	end

	--------------------------------------------------------------------------------
	-- The points placed for a road
	--------------------------------------------------------------------------------

	local function placed(): { any }
		local folder = workspace:FindFirstChild(Config.POINTS_FOLDER)
		local list = {}
		for _, p in if folder then PlacedPoints.sortedParts(folder) else {} do
			table.insert(list, p.Position)
		end
		return list
	end
	local function long(points: { any }): number
		local far = 0
		for i = 2, #points do
			far += (points[i] - points[i - 1]).Magnitude
		end
		return far
	end
	-- Whether a road through them would cross one there is (or start or end on it).
	local function across(points: { any }): boolean
		for i = 2, #points do
			local a = Vector2.new(points[i - 1].X, points[i - 1].Z)
			local v = Vector2.new(points[i].X, points[i].Z) - a
			for _, rec in roads() do
				for k = 2, #rec.points do
					local c = Vector2.new(rec.points[k - 1].X, rec.points[k - 1].Z)
					local w = Vector2.new(rec.points[k].X, rec.points[k].Z) - c
					local det = v.X * w.Y - v.Y * w.X
					if math.abs(det) > 1e-3 then
						local d = c - a
						local s, r = (d.X * w.Y - d.Y * w.X) / det, (d.X * v.Y - d.Y * v.X) / det
						local near = (has(rec, "Width") / 2 + 4) / math.max(v.Magnitude, 1)
						if s > -near and s < 1 + near and r > 0 and r < 1 then
							return true
						end
					end
				end
			end
		end
		return false
	end

	--------------------------------------------------------------------------------
	-- Steps that several lessons have
	--------------------------------------------------------------------------------

	-- Three that have a road built, for as long as need() holds: what's to be built set to Road, its points placed, and built from them. o: place, say
	-- (the second one's title and text), points, long (how many it takes, and how long the road has to be), short(points) (what else is wrong with
	-- those placed, if anything); build, told (the third's), done (whether there's what was needed), wrong (what to do where there isn't, once built).
	local function builds(need: () -> boolean, o: any): (any, any, any)
		local function wrong(): string?
			local list = if T.placed() > 0 then placed() else {}
			if #list < o.points then
				return string.format("Points placed: %d of %d.", #list, o.points)
			elseif long(list) < o.long then
				return string.format("That's a road %.0f studs long, too short for this. Click once more, further on: it should be %d or more.",
					long(list), o.long)
			end
			return if o.short then o.short(list) else nil
		end
		return {
			title = "Set Build To Road",
			tab = "Build",
			text = "You need a road first. Set [Build] to Road, and the buttons under it build roads.",
			when = function(): boolean
				return need() and ui.kind() ~= "Road"
			end,
			done = function(): boolean
				return ui.kind() == "Road"
			end,
		}, {
			title = o.place,
			tab = "Build",
			text = o.say,
			when = need,
			-- (or the road's there: built before this was looked at again)
			done = function(): boolean
				return wrong() == nil or not need()
			end,
			progress = wrong,
		}, {
			title = o.build,
			tab = "Build",
			text = o.told,
			when = need,
			done = o.done,
			progress = function(st: any): string?
				return if T.rebuilt(st) and o.wrong then o.wrong() else nil
			end,
		}
	end
	-- The first steps of a lesson that changes a road: one built, where there's none; then the one to change selected, with `tab` open, the one
	-- that's needed next. what: what the lesson does with it, in a sentence; bend: it has to have a bend.
	local function road(tab: string, what: string, bend: boolean?): (any, any, any, any)
		-- (the one built here: it's selected then)
		local fresh: string? = nil
		local function one(): any
			for _, rec in roads() do
				if not bend or Banking.turns(rec.points) then
					return rec
				end
			end
			return nil
		end
		local kind, place, build = builds(function(): boolean
			return one() == nil
		end, {
			points = if bend then 3 else 2,
			long = if bend then 120 else 60,
			place = if bend then "Place Three Points" else "Place Two Points",
			say = what .. (if bend
				then " First press [Place Road Points|Stop Placing Points]. Then click the ground in three places for that road, about 100 studs "
					.. "apart, not in one line."
				else " Build that road first: press [Place Road Points|Stop Placing Points]. Then click the ground where it starts, and where "
					.. "it ends."),
			short = function(points: { any }): string?
				return if bend and not Banking.turns(points)
					then "They're all in one line, so the road has no bend. Click once more, off to one side."
					else nil
			end,
			build = "Build The Road",
			told = "Press [Build Road From Placed Points]. The road is selected then: it's the one you change in this lesson.",
			done = function(): boolean
				local rec = one()
				fresh = if rec then rec.id else fresh
				return rec ~= nil
			end,
		})
		return kind, place, build, {
			title = "Select Your Road",
			tab = tab,
			text = what .. (if bend then " Click a road that has a bend." else " Click the road you want to change."),
			when = function(): boolean
				local rec = chosen()
				return one() ~= nil and (rec == nil or rec.id ~= fresh)
			end,
			done = function(): boolean
				local rec = chosen()
				return rec ~= nil and (not bend or Banking.turns(rec.points))
			end,
			progress = function(): string?
				local rec, why = chosen()
				return if rec then "That road is straight. Click one that has a bend." else why
			end,
		}
	end
	-- What a tab is set to given to the road selected: done once that has been built with settings ok holds for.
	local function apply(tab: string, title: string, text: string, ok: (any) -> boolean): any
		return {
			title = title,
			tab = tab,
			text = text,
			done = function(): boolean
				local rec = chosen()
				return rec ~= nil and ok(rec.settings)
			end,
			progress = function(): string?
				return unchosen() or (if ok(S) then nil else "This page isn't set as the steps before say. Press < Back.")
			end,
		}
	end
	-- The Road tab's button gives a road all that's on that tab: where its width, material, color or thickness isn't what the road has (but for
	-- `but`, what the lesson's about), they're set to that first. need (optional): whether that button is pressed at all.
	local LOOKS = { { "Width", "Width" }, { "RoadMaterial", "Material" }, { "RoadColor", "Color (R, G, B)" }, { "Thickness", "Thickness" } }
	local function keep(but: { string }, need: (() -> boolean)?): any
		local function others(): { any }
			local rec, list = chosen(), {}
			for _, one in if rec then LOOKS else {} do
				local v = has(rec, one[1])
				if not table.find(but, one[1]) and not same(v, S[one[1]]) then
					local text = if type(v) == "table" then table.concat(v, ", ") else tostring(v)
					table.insert(list, { row = T.row("Road", one[2]), text = string.format("%s to %s", (string.gsub(one[2], " %(.*", "")), text) })
				end
			end
			return list
		end
		return {
			title = "Keep The Rest As It Is",
			tab = "Road",
			text = "The next button gives your road everything on this page. So that nothing else changes, first set the rest as your road has it.",
			when = function(): boolean
				return (need == nil or need()) and #others() > 0
			end,
			done = function(): boolean
				return chosen() ~= nil and #others() == 0
			end,
			progress = function(): string?
				local list = {}
				for _, one in others() do
					table.insert(list, one.text)
				end
				return if #list > 0 then "Set " .. table.concat(list, ", ") .. "." else unchosen()
			end,
			targets = function(): { any }
				local list = {}
				for _, one in others() do
					table.insert(list, one.row)
				end
				return list
			end,
		}
	end
	-- Two switches (key: the setting each changes) to turn on; and, last in a lesson, off again.
	local function on(tab: string, title: string, text: string, keys: { string }): any
		return {
			title = title,
			tab = tab,
			text = text,
			done = function(): boolean
				return S[keys[1]] and S[keys[2]]
			end,
			progress = function(): string?
				return if S[keys[1]] or S[keys[2]] then "One of them is on. Turn on the other one, too." else nil
			end,
		}
	end
	local function off(tab: string, text: string, keys: { string }): any
		return {
			title = "The Next Roads You Build",
			tab = tab,
			text = text,
			done = function(): boolean
				for _, key in keys do
					if S[key] then
						return false
					end
				end
				return true
			end,
		}
	end
	-- One of the panel's tools put away.
	local function stop(tab: string, text: string): any
		return {
			title = "Stop Placing",
			tab = tab,
			text = text,
			done = function(): boolean
				return not busy()
			end,
		}
	end

	--------------------------------------------------------------------------------
	-- Lanes, lines and medians
	--------------------------------------------------------------------------------

	local lanes: any = {
		id = "lanes",
		group = "Streets",
		title = "Lanes, Lines And Medians",
		words = "two four lane wide width center line dashed solid double yellow divided highway avenue grass raised island paint "
			.. "one-way left uk japan",
		tabs = { "Markings", "Median" },
		style = "Generated",
		learned = "You can give any road the lanes, lines and median you want. One-way roads are under Road > Markings, driving on the left under "
			.. "Road > Size And Surface.",
	}
	do
		local kind, place, build, mine = road("Markings", "You'll give a road two lanes each way, a double line and a median.")
		-- (a road that's wide enough for them keeps its width)
		local function narrow(): boolean
			local rec = chosen()
			return rec == nil or has(rec, "Width") < 40
		end
		local widen = apply("Road", "Give It That Width", "Press [Apply Road Settings To Selected Roads], further down on this page.",
			function(set: any): boolean
				return set.Width >= 40 and set.Width == S.Width
			end)
		widen.when = narrow
		lanes.steps = {
			kind, place, build, mine,
			{
				title = "Two Lanes Each Way",
				tab = "Markings",
				text = "Set [Lanes Per Direction] to 2. That's how many lanes there are for each way the traffic goes.",
				done = function(): boolean
					return S.LanesPerDirection >= 2 and S.TwoWay
				end,
				progress = function(): string?
					return if S.TwoWay then nil else "Two-Way is off, so all lanes go the same way. Turn Two-Way on, too."
				end,
				targets = function(): { any }
					return if S.TwoWay then {} else { T.row("Markings", "Two-Way") }
				end,
			},
			{
				title = "A Double Line",
				tab = "Markings",
				text = "Click [Center Line] and pick Double: two solid lines between the two ways. If you point at a line in the list, a window "
					.. "shows it.",
				done = function(st: any): boolean
					return S.CenterLine == "Double" or T.changed(st, "CenterLine")
				end,
			},
			apply("Markings", "Give Them To Your Road", "Press [Apply Marking Settings To Selected Roads], at the bottom of this page. Your road is "
				.. "built again, with these lanes and lines.", function(set: any): boolean
				return set.LanesPerDirection >= 2 and set.LanesPerDirection == S.LanesPerDirection and set.CenterLine == S.CenterLine
			end),
			{
				title = "Make It Wider",
				tab = "Road",
				text = "The lanes share the road's width, so they're narrow now. Set [Width] to 48: that's 12 studs for each of the four lanes.",
				when = narrow,
				done = function(): boolean
					return S.Width >= 40
				end,
				progress = function(): string?
					return string.format("Width is %g now.", S.Width)
				end,
			},
			keep({ "Width" }, narrow),
			widen,
			{
				title = "Choose A Median",
				tab = "Median",
				text = "Click [Median Type] and pick Raised: an island between the two ways, in place of the double line. Grass is in the list, too.",
				done = function(): boolean
					return S.MedianType ~= "None"
				end,
			},
			apply("Median", "Give It The Median", "Press [Apply Median Settings To Selected Roads]. There it is: two lanes each way, and a median "
				.. "between them.", function(set: any): boolean
				return set.MedianType ~= "None" and set.MedianType == S.MedianType
			end),
			{
				title = "The Next Roads You Build",
				tab = "Median",
				text = "The panel keeps what you've set: the next road you build has these lanes and a median, too. For a small street, set "
					.. "[Median Type] to None, [Markings:Lanes Per Direction] (Road > Markings) to 1, and [Road:Width] (Road > Size And Surface) to 24.",
				done = function(): boolean
					return S.MedianType == "None" and S.LanesPerDirection == 1 and S.Width < 40
				end,
			},
		}
	end

	--------------------------------------------------------------------------------
	-- Sidewalks and driveways
	--------------------------------------------------------------------------------

	local sidewalks: any = {
		id = "sidewalks",
		group = "Streets",
		title = "Sidewalks And Driveways",
		words = "pavement footpath curb kerb ramp tactile paving people walk garage entrance parking lot house",
		tabs = { "Sidewalks" },
		style = "Generated",
		learned = "Your roads can have sidewalks, and driveways through them. More kinds of both are under Road > Sidewalks.",
	}
	do
		local kind, place, build, mine = road("Sidewalks", "You'll give a road sidewalks, and a driveway through one of them.")
		local SIDES = { "LeftSidewalk", "RightSidewalk" }
		sidewalks.steps = {
			kind, place, build, mine,
			on("Sidewalks", "Turn On Both Sidewalks", "Turn on [Left Sidewalk] and [Right Sidewalk]: one on each side of the road.", SIDES),
			{
				title = "Make Them Detailed",
				tab = "Sidewalks",
				text = "Set [Sidewalk Style] to Detailed: round curbs, lines between the slabs, and ramps at crosswalks. Basic is plain and takes "
					.. "fewer parts.",
				done = function(): boolean
					return S.SidewalkStyle == "Detailed"
				end,
			},
			apply("Sidewalks", "Give Them To Your Road", "Press [Apply Sidewalk Settings To Selected Roads]. Your road is built again, with its "
				.. "sidewalks.", function(set: any): boolean
				return (set.LeftSidewalk or set.RightSidewalk) == true and set.SidewalkStyle == "Detailed"
			end),
			{
				title = "Place A Driveway",
				tab = "Sidewalks",
				text = "Press [Place Driveways (click point A, then B)|Stop Placing Driveways]. Then click the sidewalk twice: where the driveway "
					.. "starts, and about 14 studs further, where it ends.",
				start = function(st: any)
					st.n = Driveways.count
				end,
				done = function(st: any): boolean
					return Driveways.count > st.n
				end,
				progress = function(st: any): string?
					-- (st.from: its first point is set; it stays so after a click that was no good, but for one that says otherwise)
					local said = status()
					st.from = busy() and (string.find(said, "^Point A is set") ~= nil
						or (st.from and not string.find(said, "(point A) again", 1, true)))
					return if not busy() then nil
						elseif st.from then "It starts there. Now click where it ends, on the same sidewalk."
						else "Now click the sidewalk, where the driveway starts."
				end,
			},
			stop("Sidewalks", "Two more clicks place another driveway. When you have enough, press "
				.. "[Stop Placing Driveways|Place Driveways (click point A, then B)]."),
			{
				title = "Change Or Remove One",
				tab = "Sidewalks",
				text = "Press [Pick Driveway|Stop Picking] and click a driveway. Then change its settings, further up, and press "
					.. "[Apply Driveway Settings To Selected Driveways]. Or press [Remove Selected Driveways].",
			},
			off("Sidewalks", "The panel keeps what you've set, so the next road you build has sidewalks, too. If you don't want that, turn "
				.. "[Left Sidewalk] and [Right Sidewalk] off: this road keeps its own.", SIDES),
		}
	end

	--------------------------------------------------------------------------------
	-- Barriers and guardrails
	--------------------------------------------------------------------------------

	local barriers: any = {
		id = "barriers",
		group = "Streets",
		title = "Barriers And Guardrails",
		words = "guard rail fence wall concrete jersey crash edge side highway bridge railing post cable",
		tabs = { "Barriers" },
		style = "Generated",
		learned = "Any road can have barriers. Other guardrails, and barriers down the middle or of your own model, are under Road > Barriers.",
	}
	do
		local kind, place, build, mine = road("Barriers", "You'll put a guardrail along both sides of a road.")
		local SIDES = { "LeftBarrier", "RightBarrier" }
		barriers.steps = {
			kind, place, build, mine,
			on("Barriers", "Turn On Both Edges", "Turn on [Left Edge Barrier] and [Right Edge Barrier]: one along each side of the road.", SIDES),
			{
				title = "Make Them Guardrails",
				tab = "Barriers",
				text = "Click [Edge Barrier Type] and pick Guardrail: metal rails on posts. Concrete is a low wall.",
				done = function(): boolean
					return S.BarrierType == "Guardrail"
				end,
			},
			apply("Barriers", "Give Them To Your Road", "Press [Apply Barrier Settings To Selected Roads], at the bottom of this page. Your road is "
				.. "built again, with a guardrail along each side.", function(set: any): boolean
				return (set.LeftBarrier or set.RightBarrier) == true and set.BarrierType == "Guardrail"
			end),
			off("Barriers", "The panel keeps what you've set, so the next road you build has guardrails, too. If you don't want that, turn "
				.. "[Left Edge Barrier] and [Right Edge Barrier] off: this road keeps its own.", SIDES),
		}
	end

	--------------------------------------------------------------------------------
	-- Bike, bus and parking lanes
	--------------------------------------------------------------------------------

	local bikes: any = {
		id = "bikes",
		group = "Streets",
		title = "Bike, Bus And Parking Lanes",
		words = "bicycle cycle cycling cyclist transit hov carpool taxi stalls cars park shoulder emergency breakdown lane",
		tabs = { "Bike Lanes", "Parking", "Transit / HOV", "Emergency" },
		style = "Generated",
		learned = "Lanes for bikes, parking and buses all go this way: turn them on, press the page's Apply button, give the road its width.",
	}
	do
		local kind, place, build, mine = road("Bike Lanes",
			"You'll give a road a bike lane on each side (parking and bus lanes work the same way).")
		local SIDES = { "LeftBikeLane", "RightBikeLane" }
		-- (how many of them the road gets here; how wide it was before it's made wider, and how wide it's to be)
		local new, was = 2, nil :: number?
		local function wide(): number
			return (was or DEFAULTS.Width) + new * (S.BikeLaneWidth + S.BikeBufferWidth)
		end
		local turnOn = on("Bike Lanes", "Turn On Both Bike Lanes", "Turn on [Left Bike Lane] and [Right Bike Lane]: one on each side of the road.",
			SIDES)
		function turnOn.start()
			local rec = chosen()
			new = 0
			for _, key in SIDES do
				new += if rec and has(rec, key) then 0 else 1
			end
		end
		bikes.steps = {
			kind, place, build, mine,
			turnOn,
			apply("Bike Lanes", "Give Them To Your Road", "Press [Apply Bike Lane Settings To Selected Roads], at the bottom of this page. Your road "
				.. "is built again, with a green lane for bikes on each side.", function(set: any): boolean
				return set.LeftBikeLane == true and set.RightBikeLane == true
			end),
			{
				title = "Make It Wider",
				tab = "Road",
				text = "The bike lanes took their room from the road, so the lanes for cars are narrow now. Make [Width] 12 more than your road's: "
					.. "36 for one that's 24 wide.",
				start = function()
					was = nil
				end,
				done = function(): boolean
					local rec = chosen()
					was = was or (if rec then has(rec, "Width") else nil)
					return was ~= nil and S.Width >= wide() - 0.5
				end,
				progress = function(): string?
					return if was then string.format("Your road is %g wide: set Width to %g.", was, wide()) else unchosen()
				end,
			},
			keep({ "Width" }),
			apply("Road", "Give It That Width", "Press [Apply Road Settings To Selected Roads], further down on this page. Then the lanes for cars "
				.. "are as wide as before.", function(set: any): boolean
				return set.Width == S.Width and set.Width >= wide() - 0.5
			end),
			{
				title = "Parking And Bus Lanes",
				tab = "Parking",
				text = "Parking works the same: turn on [Right Parking], press this page's Apply button, make the road wider. A bus lane (Road > "
					.. "{Transit / HOV}) is one of the road's own: have two each way first. Road > {Emergency} is for the edges.",
			},
			off("Bike Lanes", "The panel keeps what you've set, so the next road you build has bike lanes, too. If you don't want that, turn "
				.. "[Left Bike Lane] and [Right Bike Lane] off: this road keeps its own.", SIDES),
		}
	end

	--------------------------------------------------------------------------------
	-- Intersections and turn lanes
	--------------------------------------------------------------------------------

	local crossings: any = {
		id = "crossings",
		group = "Streets",
		title = "Intersections And Turn Lanes",
		words = "cross crossing crossroads junction corner stop line crosswalk zebra left right turn arrow slip lane pedestrian",
		tabs = { "Intersections" },
		style = "Generated",
		learned = "Each way into an intersection has turn lanes of its own: pick it, set them, apply. Arrows and slip lanes (a short cut for right turns) "
			.. "go the same way.",
	}
	do
		local WHAT = "You'll give an intersection a turn lane and crosswalks."
		local _, place, build = builds(function(): boolean
			return #roads() == 0
		end, {
			points = 2,
			long = 200,
			place = "Place Two Points",
			say = "You'll build two roads that cross, with a turn lane and crosswalks. First press [Place Road Points|Stop Placing Points]. Then "
				.. "click the ground where one road starts, and where it ends, about 300 studs away.",
			build = "Build The First Road",
			told = "Press [Build Road From Placed Points]. The second road will go across this one.",
			done = function(): boolean
				return #roads() > 0
			end,
		})
		local kind, place2, build2 = builds(function(): boolean
			return not crossing()
		end, {
			points = 2,
			long = 100,
			place = "Place Points Across It",
			say = WHAT .. " It's where two roads cross: press [Place Road Points|Stop Placing Points], then click the ground on one side of your "
				.. "road, and again on the other side.",
			short = function(points: { any }): string?
				return if across(points) then nil else "The new road wouldn't cross yours. Click once more, on the other side of your road."
			end,
			build = "Build The Second Road",
			told = "Press [Build Road From Placed Points]. Where the two roads cross, they join: there's your intersection.",
			done = crossing,
			wrong = function(): string?
				return if not S.AutoIntersections
					then "They didn't join. Turn on Auto Intersections (Junctions > Intersections), then press Rebuild Last Road on this one."
					elseif S.MarkingStyle ~= "Parts"
					then "They didn't join. Set Markings As to Parts (Road > Markings), then press Rebuild Last Road on this one."
					else "They didn't join: they have to cross at the same height. Press Ctrl+Z, then place the points again."
			end,
		})
		-- The two roads the crosswalks are for, by their ids; and how many of them have some.
		local pair: { any } = {}
		local function walks(): number
			local n = 0
			each(workspace:FindFirstChild(Config.ROADS_FOLDER), function(m: any)
				local rec = if table.find(pair, m:GetAttribute(RoadData.ID_ATTR)) then kept(m) else nil
				n += if rec and has(rec, "Crosswalks") == "Always" then 1 else 0
			end)
			return n
		end
		crossings.steps = {
			kind, place, build, place2, build2,
			{
				title = "Pick A Way In",
				tab = "Intersections",
				text = WHAT .. " Press [Pick Approach|Stop Picking]. Then click the road that the turn lane is for, about 40 studs before it comes to the "
					.. "intersection.",
				done = function(): boolean
					return string.find(status(), "^Picked the way into that intersection") ~= nil
				end,
				progress = function(): string?
					return if not busy() then nil
						elseif string.find(status(), "^Error") then "That wasn't it. Click the road itself, before it comes to the intersection."
						else "Now click the road, before it comes to the intersection."
				end,
			},
			{
				title = "Add A Left Turn Lane",
				tab = "Intersections",
				text = "Set [Left Turn Lanes] to 1: that's how many lanes turn left there.",
				done = function(): boolean
					return S.TurnLeft >= 1
				end,
			},
			{
				title = "Give It Room",
				tab = "Intersections",
				text = "Set [Turn Lane Style] to Added Lanes: the road gets wider there for the new lane. With Existing Lanes, one of the lanes it "
					.. "has turns left.",
				done = function(): boolean
					return S.TurnStyle == "Added Lanes"
				end,
			},
			{
				title = "Build The Turn Lane",
				tab = "Intersections",
				text = "Press [Apply Turn Lanes To Picked Approach]. Look at your road: it's wider before the intersection now, with a lane for "
					.. "turning left.",
				done = function(): boolean
					return string.find(status(), "^Turn lanes set") ~= nil and not string.find(status(), "No room to add lanes")
						and not string.find(status(), "No lanes added")
				end,
				progress = function(): string?
					return if string.find(status(), "^Turn lanes set")
						then "There was no room for a new lane: the line below says why. Press < Back to pick another way in, or build a longer road."
						elseif string.find(status(), "^Error.+approach") then "No way in is picked. Press < Back till Pick A Way In is up."
						else nil
				end,
			},
			{
				title = "Select Both Roads",
				tab = "Intersections",
				text = "Now crosswalks. Each road has its own, so select both roads: click one of them, then hold Ctrl and click the other.",
				start = function()
					pair = {}
				end,
				done = function(): boolean
					local list = selected(5)
					for _, rec in list do
						for _, other in list do
							if table.find(rec.joins or {}, other.id) then
								pair = { rec.id, other.id }
								return true
							end
						end
					end
					return false
				end,
				progress = function(): string?
					local n = #selected(5)
					return if n > 1 then "Those roads don't cross each other. Select two that do."
						elseif n == 1 then "Selected: 1 road of 2."
						else unchosen()
				end,
			},
			{
				title = "Crosswalks On Every Side",
				tab = "Intersections",
				text = "Click [Crosswalks] and pick Always: for these roads, and for those you build next. Where Sidewalks puts them only where a "
					.. "road has a sidewalk.",
				done = function(): boolean
					return S.Crosswalks == "Always"
				end,
			},
			{
				title = "Give Them To Both Roads",
				tab = "Intersections",
				text = "Press [Apply Intersection Settings To Selected Roads], at the bottom of this page. People can cross on every side of the "
					.. "intersection now.",
				done = function(): boolean
					return #pair == 2 and walks() >= 2
				end,
				progress = function(): string?
					return if #pair < 2 or (#selected(5) < 2 and walks() == 0) then "Both roads have to be selected. Press < Back."
						elseif walks() == 1 then "One of the two roads has them. Select the other one, and press the button again."
						else nil
				end,
			},
		}
	end

	--------------------------------------------------------------------------------
	-- Speed bumps, crosswalks and cul-de-sacs
	--------------------------------------------------------------------------------

	local features: any = {
		id = "features",
		group = "Streets",
		title = "Speed Bumps, Crosswalks And Cul-De-Sacs",
		words = "hump table cushion slow down zebra raised crossing dead end turning circle turnaround manhole drain grate",
		tabs = { "Street Features" },
		style = "Generated",
		learned = "Your streets can have speed bumps, crosswalks and cul-de-sacs. Manholes and storm drains go the same way.",
	}
	do
		local WHAT = "You'll put a speed bump, a crosswalk and a cul-de-sac (a round end) on a road."
		local kind, place, build = builds(function(): boolean
			return #roads() == 0
		end, {
			points = 2,
			long = 150,
			place = "Place Two Points",
			say = WHAT .. " Build that first: press [Place Road Points|Stop Placing Points]. Then click the ground where it starts, and where it "
				.. "ends, about 200 studs away.",
			build = "Build The Road",
			told = "Press [Build Road From Placed Points].",
			done = function(): boolean
				return #roads() > 0
			end,
		})
		local function click(what: string, title: string, text: string): any
			return {
				title = title,
				tab = "Street Features",
				text = text,
				start = function(st: any)
					st.n = Street.count[what]
				end,
				done = function(st: any): boolean
					return Street.count[what] > st.n
				end,
			}
		end
		features.steps = {
			kind, place, build,
			click("Speed Bump", "Place A Speed Bump", WHAT .. " Press [Place Speed Bumps (click a road)|Stop Placing Speed Bumps]. Then click a "
				.. "road: the speed bump goes across it there."),
			click("Crosswalk", "Place A Crosswalk", "Press [Place Crosswalks (click a road)|Stop Placing Crosswalks]. Then click the road in another "
				.. "place: a crosswalk goes there, as high as a sidewalk, so that cars slow down."),
			click("Cul-De-Sac", "Place A Cul-De-Sac", "Press [Place Cul-De-Sacs (click a road's end)|Stop Placing Cul-De-Sacs]. Then click the road "
				.. "near one of its ends: a circle goes there, for cars to turn around in."),
			stop("Street Features", "Each click on a road places one more. When you have enough, press "
				.. "[Stop Placing Cul-De-Sacs|Place Cul-De-Sacs (click a road's end)]."),
			{
				title = "Change Or Remove One",
				tab = "Street Features",
				text = "Press [Pick Street Feature|Stop Picking] and click one of them. Then change its settings, further up, and press "
					.. "[Apply Settings To Selected Street Features]. Or press [Remove Selected Street Features].",
			},
		}
	end

	--------------------------------------------------------------------------------
	-- Materials, colors and banked curves
	--------------------------------------------------------------------------------

	local look: any = {
		id = "look",
		group = "Streets",
		title = "Materials, Colors And Banked Curves",
		words = "texture asphalt brick cobblestone concrete colour custom material variant racetrack race track lean tilt slope superelevation",
		tabs = { "Road" },
		style = "Generated",
		learned = "Your roads can have any material and color, custom materials too, and lean into their curves.",
	}
	do
		local kind, place, build, mine = road("Road", "You'll give a road another material and color, and make it lean into its curves.", true)
		-- (whether the panel has another than the road)
		local function other(key: string): boolean
			local rec = chosen()
			return rec ~= nil and not same(S[key], has(rec, key))
		end
		look.steps = {
			kind, place, build, mine,
			{
				title = "Choose A Material",
				tab = "Road",
				text = "Click [Material] and pick one from the list, for example Cobblestone. If you point at one, a window shows what it looks like.",
				done = function(st: any): boolean
					return T.changed(st, "RoadMaterial") or other("RoadMaterial")
				end,
			},
			{
				title = "Choose A Color",
				tab = "Road",
				text = "Click the small square beside [Color] and pick one. Or type how much red, green and blue it has, each up to 255: 150, 120, "
					.. "90 is brown.",
				done = function(st: any): boolean
					return not same(S.RoadColor, st.was.RoadColor) or other("RoadColor")
				end,
			},
			keep({ "RoadMaterial", "RoadColor" }),
			apply("Road", "Give Them To Your Road", "Press [Apply Road Settings To Selected Roads]. Your road is built again, in that material and "
				.. "color.", function(set: any): boolean
				return same(set.RoadMaterial, S.RoadMaterial) and same(set.RoadColor, S.RoadColor)
			end),
			{
				title = "Let Its Curves Lean",
				tab = "Road",
				text = "Turn on [Banked Curves]: the outside of each curve is higher than the inside then, as on a racetrack.",
				done = Banking.on,
				progress = function(): string?
					return if not S.BankedCurves then nil
						elseif S.MarkingStyle ~= "Parts" then "Set Markings As to Parts, too (Road > Markings): a road with painted lines stays level."
						else "Turn off Road Uses Custom Mesh, too (More > Part, Union Or Mesh): a road made of one stays level."
				end,
			},
			apply("Road", "Give It Banked Curves", "Press [Apply Banking To Selected Roads], further down. Your road leans into its bend now, with "
				.. "all that's on it.", function(set: any): boolean
				return set.BankedCurves == true
			end),
			{
				title = "Does It Look Right?",
				tab = "Road",
				text = "Not steep enough? Raise [Max Bank Angle] and [Design Speed], then press [Apply Banking To Selected Roads] again. A road "
					.. "stays level at its ends, at intersections and in very tight bends.",
				progress = function(): string?
					local rec = chosen()
					return if rec and has(rec, "BankFill") and not rec.model:FindFirstChild("BankFill", true)
						then "Yours doesn't lean anywhere: its bend is too tight, or too close to its end or to an intersection."
						else nil
				end,
			},
			off("Road", "The next road you build has this look and banked curves, too. Those take many more parts. If you don't want them, turn "
				.. "[Banked Curves] off: this road keeps its own.", { "BankedCurves" }),
		}
	end

	-- What an earlier step builds, for those that go by it.
	local function any(): boolean
		return #roads() > 0
	end
	local NONE, GIVE = "There's no road yet", "Give Them To Your Road"
	T.needs(lanes, any, NONE, { GIVE, "Give It That Width", "Give It The Median" })
	T.needs(sidewalks, any, NONE, { GIVE, "Place A Driveway" })
	T.needs(barriers, any, NONE, { GIVE })
	T.needs(bikes, any, NONE, { GIVE, "Make It Wider", "Give It That Width" })
	T.needs(crossings, any, "There's no road to cross yet", { "Place Points Across It" })
	T.needs(crossings, crossing, "No two roads cross yet", { "Pick A Way In", "Build The Turn Lane", "Select Both Roads", "Give Them To Both Roads" })
	T.needs(features, any, NONE, { "Place A Speed Bump", "Place A Crosswalk", "Place A Cul-De-Sac" })
	T.needs(look, function(): boolean
		for _, rec in roads() do
			if Banking.turns(rec.points) then
				return true
			end
		end
		return false
	end, "There's no road with a bend yet", { GIVE, "Give It Banked Curves" })

	return { lanes, sidewalks, barriers, bikes, crossings, features, look }
end
