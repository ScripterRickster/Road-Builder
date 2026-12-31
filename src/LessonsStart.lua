--[[
	LessonsStart: The tutorial's first lessons (see Tutorial, which says how a lesson is written): Get Started, and Your Own Models.
]]

local Config = require(script.Parent.Config)
local Features = require(script.Parent.Features)
local PlacedPoints = require(script.Parent.PlacedPoints)
local Places = require(script.Parent.Places)
local RoadData = require(script.Parent.RoadData)
local RoadSplit = require(script.Parent.RoadSplit)
local SignsTab = require(script.Parent.SignsTab)
local TemplateCheck = require(script.Parent.TemplateCheck)
local Templates = require(script.Parent.Templates)
local Traffic = require(script.Parent.Traffic)
local TrafficCars = require(script.Parent.TrafficCars)
local TrafficScript = require(script.Parent.TrafficScript)

local S = Config.S
local SavedPoints = PlacedPoints.SavedPoints
local getTemplate = Templates.getTemplate

-- T: the tutorial (its helpers); ui: the panel, as it's given that.
return function(T: any, ui: any): { any }
	--------------------------------------------------------------------------------
	-- What several of them have
	--------------------------------------------------------------------------------

	-- A step with more in it.
	local function with(step: any, more: any): any
		for k, v in more do
			step[k] = v
		end
		return step
	end

	-- (how far along it is to place points and build from them; `press`: the button that does)
	local function placing(press: string): string?
		local n = T.placed()
		return if n == 0 then nil elseif n == 1 then "Points placed: 1. Click at least one more place."
			else string.format("Points placed: %d. Now press %s.", n, press)
	end
	-- A step that has a road built, with settings ok holds for.
	local function road(title: string, text: string, ok: ((any) -> boolean)?): any
		return {
			title = title, tab = "Build", text = text,
			done = function(st: any): boolean
				return T.rebuilt(st, ok)
			end,
			progress = function(): string?
				return placing("Build Road From Placed Points")
			end,
		}
	end
	-- (the model of the road with this id; without: of any road there is)
	local function roadOf(id: string?): any
		local folder = workspace:FindFirstChild(Config.ROADS_FOLDER)
		for _, m in if folder then folder:GetChildren() else {} do
			local its = m:GetAttribute(RoadData.ID_ATTR)
			if its and m:GetAttribute(RoadData.DATA_ATTR) and (id == nil or its == id) then
				return m
			end
		end
		return nil
	end

	-- (the model of the user's own that a lesson is about, once it has been picked)
	local mine: any = nil
	-- What the step has that asks for one to be selected (want, what: see TemplateCheck.selected).
	local function picks(want: string, what: string): any
		return {
			start = function()
				mine = nil
			end,
			done = function(): boolean
				mine = TemplateCheck.selected(want, what)
				return mine ~= nil
			end,
			progress = function(): string?
				local _, why = TemplateCheck.selected(want, what)
				return why
			end,
			-- (it may be from something else: a road's model still selected, say)
			already = function(): string?
				local one, why = TemplateCheck.selected(want, what)
				mine = one or mine
				return if one then string.format("'%s' is selected. If that's the one, press Next; if not, click yours.", one.Name) else why
			end,
		}
	end
	-- And what the one has that asks for the button that takes it (kind: see Templates): ok: whether what's built is made of it then; else: what to do
	-- for that, once it's taken.
	local function takes(kind: string, want: string, what: string, ok: () -> boolean, else_: string): any
		return {
			start = function(st: any)
				st.had = getTemplate(kind)
			end,
			done = function(st: any): boolean
				-- (what's selected now counts, whatever was before)
				local t = getTemplate(kind)
				mine = TemplateCheck.selected(want, what) or mine
				return t ~= nil and (t ~= st.had or t == mine or mine == nil) and ok()
			end,
			progress = function(st: any): string?
				local t = getTemplate(kind)
				if t and t == st.had and mine and t ~= mine then
					return string.format("'%s' is used now. Press the button once to clear that, and once more to use '%s'.", t.Name, mine.Name)
				elseif t then
					return else_
				end
				local one, why = TemplateCheck.selected(want, what)
				return if one then string.format("Selected: '%s'.", one.Name) else why
			end,
		}
	end

	--------------------------------------------------------------------------------
	-- Get Started
	--------------------------------------------------------------------------------

	-- (whether the points placed run across a road, or up to it: any two of their stretches seen from above; over: that road's points; or those that
	-- another was built through: given)
	local function crosses(over: { any }, given: { any }?): boolean
		local folder = workspace:FindFirstChild(Config.POINTS_FOLDER)
		local line = {}
		for i, p in given or (if folder and T.placed() >= 2 then PlacedPoints.sortedParts(folder) else {}) do
			line[i] = if given then p else p.Position
		end
		-- (how far p lies to the side of the line from a to b, and how far along it, 0 to 1)
		local function off(p: any, a: any, b: any): (number, number)
			local x, z = b.X - a.X, b.Z - a.Z
			local long = math.max(math.sqrt(x * x + z * z), 1e-3)
			return ((p.X - a.X) * z - (p.Z - a.Z) * x) / long, ((p.X - a.X) * x + (p.Z - a.Z) * z) / long ^ 2
		end
		local near = S.Width / 2
		for i = 2, #line do
			local p, q = line[i - 1], line[i]
			for k = 2, #over do
				local a, b = over[k - 1], over[k]
				local s, t = off(p, a, b), off(q, a, b)
				local u, v = off(a, p, q), off(b, p, q)
				-- (right over a point of the road's counts too)
				if s * t <= 0 and u * v <= 0 then
					return true
				end
				for _, end_ in { p, q } do
					local side, along = off(end_, a, b)
					if math.abs(side) < near and along >= 0 and along <= 1 then
						return true
					end
				end
			end
		end
		return false
	end

	-- (the panel's places, and what stands over its pages)
	local function panel(...: string): any
		local at = ui.widget
		for _, name in { ... } do
			at = at and at:FindFirstChild(name)
		end
		return at
	end
	local whereThings = {
		id = "where",
		group = "Get Started",
		title = "Where Things Are",
		words = "start begin new panel places pages find search menu list back help around tour way lost",
		tabs = { "Build" },
		learned = "You know your way about now: a place, a page, or just the search.",
		steps = {
			{
				title = "A Place",
				tab = "Build",
				text = "Everything you can build and set is in nine places, at the left of the panel. You're in the first one, Build. Now click {Road}.",
				start = function()
					-- (beside its list, in a wide panel, its first page opens then: not the one the next step has one click)
					Places.P.last.Road = nil
				end,
				done = function(): boolean
					return Places.P.at == "Road"
				end,
			},
			{
				title = "A Page",
				text = "The picture is your road from above: click a part of it to change that, or a + to add something. Each row under it opens a page, and says "
					.. "what's set there now. Click {Markings}, for its lines and lanes.",
				done = function(): boolean
					return ui.tabs.current == "Markings"
				end,
			},
			{
				title = "And Back",
				text = "The line over the page says where you are: Road, Markings. Click Road in it, and you're back at the list.",
				-- (in a wide panel the list stays beside the page)
				when = function(): boolean
					return not Places.P.wide
				end,
				done = function(): boolean
					return ui.tabs.current == nil
				end,
				targets = function(): { any }
					return { panel("Line", "Back") }
				end,
			},
			{
				title = "Or Just Look For It",
				text = "You know what you want, but not where it is? Type it in Find A Setting, at the top: speed limit, say. Then click one of those it "
					.. "finds: its page opens there.",
				done = function(): boolean
					return Places.P.from ~= nil
				end,
				progress = function(): string?
					local box = panel("Find", "Box")
					return if box and string.find(box.Text, "%S") then "Now click one of those it finds." else nil
				end,
				targets = function(): { any }
					return { panel("Find", "Box") }
				end,
			},
			{
				title = "When You're Stuck",
				text = "The ? at the top right has all the lessons, whenever you need one. Show Me How, at the top of most pages, has those about that page. And the "
					.. "last place, {More}, has what's about the panel itself.",
				targets = function(): { any }
					return { panel("Lessons") }
				end,
			},
		},
	}
	local firstRoad = {
		id = "first-road",
		group = "Get Started",
		title = "Your First Road",
		words = "start begin new basics how to build place points width wider sidewalk intersection cross rebuild",
		tabs = { "Build" },
		style = "Generated",
		build = "Road",
		learned = "That's how all of it works: place points, build, change a setting, rebuild.",
		steps = {
			{
				title = "Click Three Places",
				tab = "Build",
				text = "Press [Place Road Points|Stop Placing Points]. Then click on the ground in 3 places, one after another: your road will run from "
					.. "the first to the last.",
				-- (or built from fewer already)
				done = function(st: any): boolean
					return T.placed() >= 3 or T.rebuilt(st)
				end,
				progress = function(): string?
					return string.format("Points placed: %d of 3.", T.placed())
				end,
			},
			{
				title = "Build It",
				tab = "Build",
				text = "Press [Build Road From Placed Points]. There's your first road! If you don't like it, press Ctrl+Z and it's gone again.",
				done = function(st: any): boolean
					return T.rebuilt(st)
				end,
			},
			{
				title = "Make It Wider",
				tab = "Road",
				text = "Under Road, each page has the settings for one part of a road. This one has its width: click the number beside [Width], type "
					.. "40 and press Enter.",
				done = function(st: any): boolean
					return T.changed(st, "Width")
				end,
			},
			{
				title = "Build It Again",
				tab = "Build",
				text = "A new setting doesn't change a road by itself. Press [Rebuild Last Road]: your road is built again where it is, as wide as you've "
					.. "set.",
				done = function(st: any): boolean
					return T.rebuilt(st, function(set: any): boolean
						return set.Width == S.Width
					end)
				end,
			},
			{
				title = "Add A Sidewalk",
				tab = "Sidewalks",
				text = "Click the button beside [Right Sidewalk] so that it says On. For one on the other side too, do the same with [Left Sidewalk].",
				done = function(): boolean
					return S.RightSidewalk or S.LeftSidewalk
				end,
			},
			{
				title = "See It",
				tab = "Build",
				text = "Press [Rebuild Last Road] again, and your road has a sidewalk. All of these pages work like that: set what you want, then "
					.. "rebuild.",
				when = function(): boolean
					return Features.on("Sidewalks")
				end,
				done = function(st: any): boolean
					return T.rebuilt(st, function(set: any): boolean
						return set.RightSidewalk or set.LeftSidewalk
					end)
				end,
			},
			{
				title = "Cross It",
				tab = "Build",
				text = "Now a second road, across the first one. Press [Place Road Points|Stop Placing Points]. Click on one side of your road, then on "
					.. "the other side of it.",
				start = function(st: any)
					-- (the one built last; none since Studio was opened: any there is)
					st.over = {}
					local last = ui.built()
					local folder = workspace:FindFirstChild(Config.ROADS_FOLDER)
					for _, m in if last or not folder then {} else folder:GetChildren() do
						local rec = RoadData.readRoad(m)
						table.insert(st.over, if rec then rec.points else nil)
					end
					table.insert(st.over, if last then last.points else nil)
				end,
				done = function(st: any): boolean
					local new = if T.rebuilt(st) then ui.built().points else nil
					for _, over in st.over do
						if crosses(over) or (new and crosses(over, new)) then
							return true
						end
					end
					return false
				end,
				progress = function(): string?
					local n = T.placed()
					return if n >= 2 then string.format("Points placed: %d. They don't cross your road yet: click on its other side.", n)
						else string.format("Points placed: %d of 2.", n)
				end,
			},
			{
				title = "Build The Second Road",
				tab = "Build",
				text = "Press [Build Road From Placed Points]. Where two roads meet, an intersection is made by itself, with crosswalks and stop "
					.. "lines. (The orange bars are only your points. When you're done, Clear Placed Points takes them away.)",
				done = function(st: any): boolean
					return T.rebuilt(st)
				end,
			},
		},
	}

	-- (the road the lesson is about: its id; and it as it's kept)
	local theirs: string? = nil
	local function kept(): any
		local model = if theirs then roadOf(theirs) else nil
		return if model then RoadData.readRoad(model) else nil
	end
	-- (the road that's selected, any part of it; or nil, and what's selected instead)
	local function chosen(): (any, string?)
		local one = Config.Selection:Get()[1]
		if not one then
			return nil, "Nothing is selected yet."
		end
		local model = TemplateCheck.built(one)
		local rec = if model then RoadData.readRoad(model) else nil
		if not rec or rec.track or rec.ramp or rec.roundabout then
			return nil, string.format("Selected: '%s'. That's no road you've built.", one.Name)
		elseif rec.settings.Style ~= "Generated" then
			return nil, "That road is made of a model. Click one that's made from the panel's settings."
		end
		return rec, nil
	end
	-- (that one is what the lesson is about from now on, whichever it was before; it as it's kept)
	local function follow(): any
		local rec = chosen()
		theirs = if rec then rec.id else theirs
		return kept()
	end
	-- (what's to be said for a button that needs one selected)
	local function again(): string?
		local rec, why = chosen()
		return if rec then nil else why
	end

	local changeRoads = {
		id = "change-roads",
		group = "Get Started",
		title = "Change A Road You've Built",
		words = "edit modify selected apply settings undo copy same material color",
		tabs = { "Build", "Road" },
		style = "Generated",
		build = "Road",
		learned = "You can change any road you've built, and build more like it.",
		steps = {
			{
				title = "Pick A Road",
				tab = "Build",
				text = "You'll give a road another surface, and take it back. Click any part of a road you've built. There's none? Press [Place Road "
					.. "Points|Stop Placing Points], click 3 places and press [Build Road From Placed Points].",
				start = function()
					theirs = nil
				end,
				done = function(): boolean
					return follow() ~= nil
				end,
				progress = function(): string?
					return placing("Build Road From Placed Points") or again()
				end,
				already = function(): string?
					follow()
					return again() or "A road is selected already. Press Next, or click another one first."
				end,
			},
			{
				title = "Change A Setting",
				tab = "Road",
				text = "Click the button beside [Material] and pick another one from the list: Cobblestone, for example.",
				done = function(st: any): boolean
					local rec = kept()
					return if rec then S.RoadMaterial ~= rec.settings.RoadMaterial else T.changed(st, "RoadMaterial")
				end,
			},
			{
				title = "Give It To The Road",
				tab = "Road",
				text = "With the road still selected, press [Apply Road Settings To Selected Roads]. It takes what this page says, and nothing else of it "
					.. "changes. Most pages have such a button at their bottom.",
				done = function(st: any): boolean
					local rec = follow()
					return if rec then rec.settings.RoadMaterial == S.RoadMaterial else T.rebuilt(st)
				end,
				progress = again,
			},
			{
				title = "Take It Back",
				text = "Press Ctrl+Z. The road is as it was before: whatever you do with Road Builder, Ctrl+Z takes it back, one step at a time.",
				when = function(): boolean
					return Features.on("Road")
				end,
				start = function(st: any)
					local rec = kept()
					st.had = if rec then rec.settings.RoadMaterial else nil
				end,
				done = function(st: any): boolean
					local rec = kept()
					return rec ~= nil and rec.settings.RoadMaterial ~= st.had
				end,
				progress = function(): string?
					return if theirs and not kept() then "That was a step too many: press Ctrl+Y." else nil
				end,
			},
			{
				title = "Take A Road's Settings",
				tab = "Build",
				text = "Now the other way round. Click the road and press [Use Selected Road's Settings]: the panel has everything set as that road was "
					.. "built.",
				done = function(): boolean
					local rec = follow()
					return rec ~= nil and rec.settings.RoadMaterial == S.RoadMaterial
				end,
				progress = again,
			},
			road("Build One Like It", "Press [Place Road Points|Stop Placing Points], click 2 places or more beside the first road, and press [Build Road "
				.. "From Placed Points]. That's its twin."),
			{
				title = "All Settings At Once",
				tab = "Build",
				text = "To give roads everything the panel has set, select them and press [Rebuild Selected Roads (current settings)]. The button under it "
					.. "builds them again as they were: for one you've moved by hand, say.",
			},
		},
	}

	-- (the folder with the points the road built last keeps)
	local points: any = nil
	-- (whether one of the placed points lies on the end of a road: the new road goes on from there)
	local function onAnEnd(): boolean
		local folder = workspace:FindFirstChild(Config.POINTS_FOLDER)
		for _, p in if folder and T.placed() > 0 then folder:GetChildren() else {} do
			if p:GetAttribute("RoadPointLinkId") then
				return true
			end
		end
		return false
	end

	local movePoints = {
		id = "move-points",
		group = "Get Started",
		title = "Move, Split And Continue A Road",
		words = "points edit bend reshape cut two halves extend longer join end keep road points",
		tabs = { "Build" },
		style = "Generated",
		build = "Road",
		learned = "You can bend a road anew, cut it in two and carry it on from its end.",
		steps = {
			{
				title = "Keep The Points",
				tab = "Build",
				text = "You'll bend a road that's built. For that it has to keep its points: click the button beside [Keep Road Points] so that it says "
					.. "On.",
				done = function(): boolean
					return S.KeepRoadPoints
				end,
			},
			with(road("Build A Road", "Press [Place Road Points|Stop Placing Points], click 3 places on the ground, and press [Build Road From Placed "
				.. "Points]. Its points are kept as parts with numbers."), {
				done = function(st: any): boolean
					local built = ui.built()
					points = nil
					for _, f in if T.rebuilt(st) then T.saved() else {} do
						points = if f:GetAttribute("RoadPointsOf") == built.id then f else points
					end
					return points ~= nil
				end,
			}),
			{
				title = "Move A Point",
				text = "In the Explorer, open Workspace, then Saved Road Points, then the folder of your road. Click the part named 2 and drag it "
					.. "somewhere else with the Move tool.",
				done = function(): boolean
					return points ~= nil and SavedPoints.edited(points)
				end,
				progress = function(): string?
					local one = T.selected()
					local its = if one then SavedPoints.folderOf(one) else nil
					return if points == nil then "No point has been moved yet."
						elseif its == points then "Point selected. Now drag it with the Move tool."
						elseif its then string.format("That's a point of '%s'. The ones of this road are in the folder '%s'.", its.Name, points.Name)
						else string.format("No point has been moved yet. They're in the folder '%s'.", points.Name)
				end,
			},
			{
				title = "Build It Through Them",
				tab = "Build",
				text = "With that point still selected, press [Build Road From Selection]. The same road runs through the points as they lie now.",
				start = function(st: any)
					st.model = if points then roadOf(points:GetAttribute("RoadPointsOf")) else nil
				end,
				done = function(st: any): boolean
					local now = if points then roadOf(points:GetAttribute("RoadPointsOf")) else nil
					return T.rebuilt(st) or (now ~= nil and now ~= st.model)
				end,
				progress = function(): string?
					local one = T.selected()
					return if one and SavedPoints.folderOf(one) then nil else "Select one of the road's points, or their folder, first."
				end,
			},
			{
				title = "Split It",
				tab = "Build",
				text = "Press [Split Roads|Stop Splitting Roads], then click your road where it should be cut. It's two roads now: give one half other "
					.. "settings, or delete it.",
				start = function(st: any)
					st.n = RoadSplit.count
				end,
				done = function(st: any): boolean
					return RoadSplit.count > st.n
				end,
			},
			{
				title = "Carry It On",
				tab = "Build",
				text = "Press [Place Road Points|Stop Placing Points]. Click right on the end of your road, then a place further out: the new road goes on "
					.. "from there.",
				done = function(st: any): boolean
					return (T.placed() >= 2 and onAnEnd()) or T.rebuilt(st)
				end,
				progress = function(): string?
					local n = T.placed()
					return if n == 0 then nil
						elseif onAnEnd() then "That's on the end. Now click a place further out."
						else "That isn't on the end of a road. Press Clear Placed Points and start again."
				end,
			},
			{
				title = "Build The Rest",
				tab = "Build",
				text = "Press [Build Road From Placed Points]. Built with the same settings it's one road with yours; with others, the two are joined end "
					.. "to end.",
				done = function(st: any): boolean
					return T.rebuilt(st)
				end,
			},
			{
				title = "Keep Them Or Not",
				tab = "Build",
				text = "From now on each road you build keeps its points in Saved Road Points. If you don't want that, click [Keep Road Points] once more: "
					.. "it says Off.",
			},
		},
	}

	--------------------------------------------------------------------------------
	-- A road from a model of one's own
	--------------------------------------------------------------------------------

	-- (the model roads are made of now, looked at)
	local function used(): any
		local t = getTemplate("Model")
		return if t then TemplateCheck.study(t) else nil
	end
	-- (where a pivot belongs, to be typed)
	local function typed(off: string?, at: Vector3?): string?
		if not (off and at) then
			return off
		end
		local list = {}
		for i, v in { at.X, at.Y, at.Z } do
			-- (0 rather than -0)
			list[i] = string.format("%g", math.round(v * 100) / 100 + 0)
		end
		return string.format("%s Or type it: in Properties, set World Pivot Position to %s.", off, table.concat(list, ", "))
	end
	-- (where its pivot is, if that's no good)
	local function off(): string?
		local it = used()
		return if it then typed(TemplateCheck.pivot(it), it.middle) else nil
	end

	local ownRoad = {
		id = "own-road",
		group = "Your Own Models",
		title = "A Road From Your Own Model",
		words = "custom my own model road street template import mesh kit toolbox asset use",
		tabs = { "Road" },
		build = "Road",
		learned = "You can build roads out of any model now.",
		steps = {
			with({
				title = "Select Your Model",
				tab = "Road",
				text = "You'll build a road out of a model of your own: a straight piece of road, all in one Model (select its parts and press Ctrl+G). "
					.. "Click it in the Explorer. You have none? Press [Insert Example Road Template].",
			}, picks("model", "roads")),
			with({
				title = "Use It For Your Roads",
				tab = "Road",
				text = "Press [Use Selected As Custom Template|Clear Custom Template]. Road Style is Model Template then: every road you build is made "
					.. "of your model, and the pages that such roads don't use are hidden.",
			}, takes("Model", "model", "roads", function(): boolean
				return S.Style == "Model Template" and S.Template == "Custom"
			end, "Set Road Style to Model Template, and Template to Custom.")),
			{
				title = "Move Its Pivot",
				tab = "Road",
				text = "The road runs through your model's pivot. That belongs in the middle of its road, on the surface or a little lower, not higher. "
					.. "Press Edit Pivot or Pivot (Studio's Model tab), drag it there, and press that again.",
				when = function(): boolean
					return off() ~= nil
				end,
				done = function(): boolean
					return used() ~= nil and off() == nil
				end,
				progress = off,
			},
			{
				title = "Place Points",
				tab = "Build",
				text = "Press [Place Road Points|Stop Placing Points]. Then click on the ground where the road should go, one place after another: 2 for a "
					.. "straight road, more for one with bends.",
				done = function(st: any): boolean
					return T.placed() >= 2 or T.rebuilt(st)
				end,
				progress = function(): string?
					return string.format("Points placed: %d of 2.", T.placed())
				end,
			},
			{
				title = "Build It",
				tab = "Build",
				text = "Press [Build Road From Placed Points]. Your model's long parts are stretched along the points, its short ones repeated. (For a "
					.. "road you have already, select it and press [Rebuild Selected Roads (current settings)] instead.)",
				done = function(st: any): boolean
					return T.rebuilt(st, function(set: any): boolean
						return set.Style == "Model Template"
					end)
				end,
			},
			{
				title = "Does It Look Right?",
				tab = "Build",
				text = "Pieces lying across it? Click [Road:Custom Length Axis] (Road > Model Template). Gaps? Make your model's long parts equally "
					.. "long. Beside your points, too low or too high? Move its pivot (Model tab). Then press [Rebuild Last Road].",
				progress = function(): string?
					local it = used()
					return if it then TemplateCheck.wrong(it) or "Nothing looks wrong with yours." else nil
				end,
			},
			{
				title = "Other Roads Again",
				tab = "Road",
				text = "From now on each road you build is made of your model. To build with the panel's own settings again, set [Road Style] to "
					.. "Generated. Set to Model Template, it's your model again.",
				done = function(): boolean
					return S.Style == "Generated"
				end,
			},
		},
	}

	--------------------------------------------------------------------------------
	-- A barrier
	--------------------------------------------------------------------------------

	local ownBarrier = {
		id = "own-barrier",
		group = "Your Own Models",
		title = "Your Own Barrier",
		words = "custom my own model fence wall railing guardrail hedge mesh import",
		tabs = { "Barriers" },
		style = "Generated",
		build = "Road",
		learned = "Any fence, wall or hedge of yours can stand along your roads now.",
		steps = {
			with({
				title = "Select Your Barrier",
				tab = "Barriers",
				text = "You'll have a fence or wall of your own along a road. Click it in the Explorer: one straight piece, a single Part or all in one "
					.. "Model. You have none? Press [Insert Example Barrier]: it puts one in and selects it.",
			}, picks("piece", "barriers")),
			with({
				title = "Use It",
				tab = "Barriers",
				text = "Press [Use Selected As Custom Barrier|Clear Custom Barrier]. Edge Barrier Type is Custom then: where a road has a barrier, it's "
					.. "yours.",
			}, takes("Barrier", "piece", "barriers", function(): boolean
				return S.BarrierType == "Custom"
			end, "Set Edge Barrier Type to Custom.")),
			{
				title = "Turn It On",
				tab = "Barriers",
				text = "Click the button beside [Right Edge Barrier] so that it says On. For one along the other side too, do the same with [Left Edge "
					.. "Barrier].",
				done = function(): boolean
					return S.RightBarrier or S.LeftBarrier
				end,
			},
			road("Build A Road", "Press [Place Road Points|Stop Placing Points], click 3 places, and press [Build Road From Placed Points]. Your barrier "
				.. "runs along its edge. (For the road you built last, press [Rebuild Last Road] instead.)", function(set: any): boolean
				return set.BarrierType == "Custom" and (set.LeftBarrier or set.RightBarrier) == true
			end),
			{
				title = "Does It Look Right?",
				tab = "Build",
				text = "Its back to the road? Turn its pivot half round (Edit Pivot or Pivot, Model tab). Stretched out of shape? Set [Barriers:Custom "
					.. "Barrier Fit] (Road > Barriers) to Tile. Too big? Scale your model. Then press [Rebuild Last Road].",
			},
			{
				title = "Roads Without It",
				tab = "Barriers",
				text = "Every road you build has your barrier now. For roads without one, click [Right Edge Barrier] and [Left Edge Barrier] so that "
					.. "both say Off.",
				done = function(): boolean
					return not S.RightBarrier and not S.LeftBarrier
				end,
			},
		},
	}

	--------------------------------------------------------------------------------
	-- A bridge
	--------------------------------------------------------------------------------

	-- (the model bridges are made of now, looked at)
	local function bridge(): any
		local t = getTemplate("Bridge")
		return if t then TemplateCheck.bridge(t) else nil
	end
	-- (how far the placed points lie over what's under them, the lowest of them; and a bridge along them, where that's most: over a valley its ends
	-- may lie on the ground)
	local function height(): (number, number)
		local folder = workspace:FindFirstChild(Config.POINTS_FOLDER)
		local least, most = math.huge, 0
		if folder and T.placed() > 0 then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { folder }
			local function over(at: Vector3): number
				local hit = workspace:Raycast(at + Vector3.yAxis, Vector3.yAxis * -1000, params)
				local up = if hit then at.Y - hit.Position.Y else 1000
				most = math.max(most, up)
				return up
			end
			local list = PlacedPoints.sortedParts(folder)
			for k, p in list do
				least = math.min(least, over(p.Position))
				for i = 1, if k > 1 then 9 else 0 do
					over(list[k - 1].Position:Lerp(p.Position, i / 10))
				end
			end
		end
		return least, most
	end

	local ownBridge = {
		id = "own-bridge",
		group = "Your Own Models",
		title = "Your Own Bridge Or Tunnel",
		words = "custom my own model template import mesh kit truss span pier tower",
		tabs = { "Bridges", "Tunnels" },
		style = "Generated",
		learned = "You can build bridges and tunnels out of models of your own now.",
		steps = {
			with({
				title = "Select Your Bridge",
				tab = "Bridges",
				text = "You'll have a bridge made of your own model: a straight piece of it, in one Model, without a road on it. Click that in the "
					.. "Explorer. You have none? Press [Insert Example Bridge Template].",
			}, picks("piece", "bridges")),
			with({
				title = "Use It",
				tab = "Bridges",
				text = "Press [Use Selected As Custom Bridge|Clear Custom Bridge]. Bridge Type is Custom then: every bridge you build is made of your "
					.. "model.",
			}, takes("Bridge", "piece", "bridges", function(): boolean
				return S.BridgeType == "Custom"
			end, "Set Bridge Type to Custom.")),
			{
				title = "Name Its Span",
				tab = "Bridges",
				text = "Your model has a piece named Pier, Tower or Abutment, but none named Span: only those would be built. Put all that runs along the "
					.. "bridge in one Model (Ctrl+G) and name that Span.",
				when = function(): boolean
					local it = bridge()
					return it ~= nil and it.lacks ~= nil
				end,
				done = function(): boolean
					local it = bridge()
					return it ~= nil and it.lacks == nil
				end,
				progress = function(): string?
					local it = bridge()
					return if it and it.lacks then string.format("There's a %s in it, and no Span.", it.lacks) else nil
				end,
			},
			{
				title = "Move Its Pivot",
				tab = "Bridges",
				text = "The road will run through your model's pivot. That belongs in the middle of the bridge, 1 stud over its deck, looking along it. "
					.. "Press Edit Pivot or Pivot (Studio's Model tab), move it there, and press that again.",
				when = function(): boolean
					local it = bridge()
					return it ~= nil and it.lacks == nil and it.off ~= nil
				end,
				done = function(): boolean
					local it = bridge()
					return it ~= nil and it.off == nil
				end,
				progress = function(): string?
					local it = bridge()
					return if it then typed(it.off, it.middle) else nil
				end,
			},
			{
				title = "Build A Bridge",
				tab = "Build",
				kind = "Bridge",
				text = "Click the button beside [Build] and pick Bridge: what you build is a bridge from end to end then.",
				done = function(): boolean
					return ui.kind() == "Bridge"
				end,
			},
			{
				title = "Where It Goes",
				tab = "Build",
				kind = "Bridge",
				text = "Press [Place Bridge Points|Stop Placing Points]. Then click where the bridge starts, and where it ends.",
				done = function(st: any): boolean
					return T.placed() >= 2 or T.rebuilt(st)
				end,
				progress = function(): string?
					return string.format("Points placed: %d of 2.", T.placed())
				end,
			},
			{
				title = "Lift It",
				kind = "Bridge",
				text = "Your points lie on the ground, and so would the bridge. In the Explorer, open Workspace, then RoadBuilderPoints. Select all points "
					.. "in it and drag them up 20 studs with the Move tool.",
				when = function(): boolean
					local _, most = height()
					return T.placed() > 0 and most < 10
				end,
				done = function(): boolean
					local least = height()
					return T.placed() >= 2 and least >= 10
				end,
				progress = function(): string?
					local least = height()
					return if T.placed() > 0 then string.format("The lowest one is %.0f studs over the ground.", math.max(least, 0)) else nil
				end,
			},
			{
				title = "Build It",
				tab = "Build",
				kind = "Bridge",
				text = "Press [Build Bridge From Placed Points]. Your model runs from end to end. The usual piers and ends are added, unless pieces of "
					.. "yours are named Pier and Abutment (name what runs along the bridge Span then).",
				done = function(st: any): boolean
					return T.rebuilt(st, function(set: any): boolean
						return set.BridgeWhole == true and set.BridgeType == "Custom"
					end)
				end,
				progress = function(): string?
					local it = bridge()
					return if it == nil then nil
						elseif it.lacks then string.format("There's a %s in your model, and no Span: only that would be built. Name what runs along it Span.",
							it.lacks)
						elseif it.legs then string.format("'%s' reaches far under the deck, and nothing is named Pier: the usual piers would stand among your "
							.. "legs. Name yours Pier, and what runs along it Span.", it.legs)
						else nil
				end,
			},
			{
				title = "A Tunnel Is The Same",
				tab = "Tunnels",
				text = "Press [Insert Example Tunnel Template] to see how one is made, and [Use Selected As Custom Tunnel|Clear Custom Tunnel] to use yours. "
					.. "Then set [Build:Build] to Tunnel and place its points.",
			},
			{
				title = "Roads Again",
				tab = "Build",
				text = "Set [Build] back to Road, or the next thing you build is a bridge too. Bridge Type stays Custom: your next bridge is made of "
					.. "your model again.",
				done = function(): boolean
					return ui.kind() == "Road"
				end,
			},
		},
	}

	--------------------------------------------------------------------------------
	-- Lights, signs and stops
	--------------------------------------------------------------------------------

	local SIGN = "RoadStopSignModel"
	-- (what the Piece button on the Road Signs tab says)
	local function piece(): string?
		local row = T.control("Road Signs", { "Piece" })
		local b = if row then row:FindFirstChildOfClass("TextButton") else nil
		return if b then b.Text else nil
	end

	local ownPieces = {
		id = "own-pieces",
		group = "Your Own Models",
		title = "Your Own Lights, Signs And Stops",
		words = "custom my own model replace traffic street light lamp sign shelter bench bus stop station mast gate mesh",
		tabs = { "Road Signs", "Traffic Lights", "Stations / Stops" },
		style = "Generated",
		build = "Road",
		learned = "Traffic lights, stops, masts, gates: each has Your Own Models on its page, and works like this.",
		steps = {
			{
				title = "Pick The Piece",
				tab = "Road Signs",
				text = "Click the button beside [Piece], under Your Own Models, and pick Stop Sign: your model takes its place.",
				when = function(): boolean
					return piece() ~= "Stop Sign"
				end,
				done = function(): boolean
					return piece() == "Stop Sign"
				end,
			},
			with({
				title = "Select Your Sign",
				tab = "Road Signs",
				text = "You'll have a stop sign of your own by a road. Click it in the Explorer: all of it with its post, in one Model. You have none? Press "
					.. "[Insert Example Model]: it puts one in and selects it.",
			}, picks("piece", "signs")),
			{
				title = "Use It",
				tab = "Road Signs",
				text = "Press [Use Selected Model]. A copy is kept in your place, and the button beside Model says its name: every stop sign you put up "
					.. "is made of it from now on.",
				start = function(st: any)
					st.had = S[SIGN]
				end,
				done = function(st: any): boolean
					return S[SIGN] ~= "" and (S[SIGN] ~= st.had or mine == nil or S[SIGN] == mine.Name)
				end,
				progress = function(): string?
					local one, why = TemplateCheck.selected("piece", "signs")
					return if one then string.format("Selected: '%s'.", one.Name) else why
				end,
			},
			with(road("A Road For It", "A sign needs a road. Press [Place Road Points|Stop Placing Points], click 2 places, and press [Build Road From "
				.. "Placed Points]."), {
				when = function(): boolean
					return roadOf() == nil
				end,
			}),
			{
				title = "Put It Up",
				tab = "Road Signs",
				text = "Set [Sign] to Stop Sign. Press [Place Signs|Stop Placing Signs], then click the side of your road: there it stands.",
				start = function(st: any)
					st.n = SignsTab.count
				end,
				done = function(st: any): boolean
					return SignsTab.count > st.n and S.SignKind == "Stop Sign"
				end,
				progress = function(): string?
					return if S.SignKind ~= "Stop Sign" then "Sign says " .. S.SignKind .. ": set it to Stop Sign." else nil
				end,
			},
			{
				title = "Does It Face The Cars?",
				tab = "Road Signs",
				text = "It should face the cars that come along its side. If it doesn't, press [Turn Model], then [Apply Sign Settings To Selected Signs], "
					.. "until it does. Then press [Stop Placing Signs|Place Signs], or each click puts up one more.",
			},
			{
				title = "The Usual One Again",
				tab = "Road Signs",
				text = "Every stop sign is yours now. For the usual one, click the button beside [Model] and pick Built-In. Yours stays in that list.",
				done = function(): boolean
					return S[SIGN] == ""
				end,
			},
		},
	}

	--------------------------------------------------------------------------------
	-- Cars
	--------------------------------------------------------------------------------

	-- (whether the place has the user's car among those that drive)
	local function parked(): boolean
		local folder = TrafficCars.folder(S)
		return folder ~= nil and mine ~= nil and folder:FindFirstChild(mine.Name) ~= nil
	end

	local ownCars = {
		id = "own-cars",
		group = "Your Own Models",
		title = "Your Own Cars",
		words = "custom my own model vehicle bus truck taxi police traffic drive toolbox",
		tabs = { "AI Traffic", "AI Cars" },
		style = "Generated",
		build = "Road",
		learned = "Cars of your own drive on your roads now.",
		steps = {
			with({
				title = "Select Your Car",
				tab = "AI Traffic",
				text = "Your own car will drive on your roads by itself. Click it in the Explorer: one Model with all of the car in it. You have none? Look "
					.. "for one in Studio's Toolbox.",
			}, picks("model", "cars")),
			{
				title = "Turn Its Pivot",
				tab = "AI Traffic",
				text = "A car drives the way its pivot faces, and yours faces to its side. Press Edit Pivot or Pivot (Studio's Model tab), turn the pivot a "
					.. "quarter round with Rotate, and press that again.",
				when = function(): boolean
					return mine ~= nil and TemplateCheck.sideways(mine)
				end,
				done = function(): boolean
					return mine ~= nil and not TemplateCheck.sideways(mine)
				end,
			},
			{
				title = "Use It",
				tab = "AI Traffic",
				text = "Select the car again, if it isn't, and press [Use Selected Models As Cars]. A copy goes in ServerStorage, into TrafficCars: every car "
					.. "that drives is made from one of the models there.",
				start = function(st: any)
					local folder = TrafficCars.folder(S)
					st.n = if folder then #folder:GetChildren() else 0
				end,
				done = function(st: any): boolean
					local folder = TrafficCars.folder(S)
					return parked() or (folder ~= nil and #folder:GetChildren() > st.n)
				end,
				progress = function(): string?
					local one, why = TemplateCheck.selected("model", "cars")
					return if one then string.format("Selected: '%s'.", one.Name) else why
				end,
				already = function(): string?
					return if parked() then string.format("'%s' is there already: press Next. Changed it since? Delete that one in TrafficCars, then press the button.",
						mine.Name) else nil
				end,
			},
			with(road("A Road To Drive On", "Cars need a road. Press [Place Road Points|Stop Placing Points], click 3 places, and press [Build Road From "
				.. "Placed Points]."), {
				when = function(): boolean
					return roadOf() == nil
				end,
			}),
			{
				title = "Show Them The Way",
				tab = "AI Traffic",
				text = "Press [Make Traffic Nodes On All Roads]. It puts small markers along every lane: the cars follow those.",
				done = function(): boolean
					return Traffic.found() ~= nil
				end,
			},
			{
				title = "Add The Script",
				tab = "AI Traffic",
				text = "Press [Add Traffic Script]. That's what drives the cars while your game is played. Does Studio ask whether Road Builder may write "
					.. "scripts? Allow it, then press the button once more.",
				done = function(): boolean
					return TrafficScript.find() ~= nil
				end,
			},
			{
				title = "See It Drive",
				tab = "AI Traffic",
				-- (the button adds a copy each time: the one that was wrong would drive on)
				text = "Press Play (F5): cars come in where your roads end. Yours drives backward? Stop, delete it in ServerStorage > TrafficCars, turn "
					.. "your own model's pivot half round (Model tab), and press [Use Selected Models As Cars] again.",
			},
		},
	}

	--------------------------------------------------------------------------------
	-- A mesh for the road
	--------------------------------------------------------------------------------

	local function mesh(): any
		local t = getTemplate("Road")
		return if t then TemplateCheck.mesh(t) else nil
	end

	local ownMesh = {
		id = "own-mesh",
		group = "Your Own Models",
		title = "Your Own Road Mesh",
		words = "custom my own model meshpart import blender fbx obj texture surface tile",
		tabs = { "Advanced" },
		style = "Generated",
		build = "Road",
		learned = "A road's surface can be any mesh of yours now, with its lines, sidewalks and the rest as usual.",
		steps = {
			with({
				title = "Select Your Mesh",
				tab = "Advanced",
				text = "You'll have a road whose surface is your own mesh, the rest of it as usual. Click its MeshPart in the Explorer: one flat, straight "
					.. "piece. You have none? Any flat part will do, to try it.",
			}, picks("part", "roads")),
			with({
				title = "Use It",
				tab = "Advanced",
				text = "Press [Use Selected As Road Mesh Template|Clear Road Mesh Template]. Road Uses Custom Mesh is On then: each piece of road is "
					.. "your mesh, stretched to its size.",
			}, takes("Road", "part", "roads", function(): boolean
				return S.RoadMesh
			end, "Click Road Uses Custom Mesh, so that it says On.")),
			{
				title = "Turn It",
				tab = "Advanced",
				text = "Your mesh's long side goes across the road now. Click [Mesh Length Axis] once: then the road runs along it.",
				when = function(): boolean
					local it = mesh()
					return it ~= nil and it.turned
				end,
				done = function(): boolean
					local it = mesh()
					return it ~= nil and not it.turned
				end,
			},
			{
				title = "Stretch It Or Repeat It",
				tab = "Advanced",
				text = "With 0 in [Road Mesh Tile Length], a long straight is one mesh, stretched. If yours has a picture on it, type how long one piece "
					.. "should be, 40 for example: it's repeated then.",
			},
			road("Build A Road", "Press [Place Road Points|Stop Placing Points], click 3 places, and press [Build Road From Placed Points]. (For the road "
				.. "you built last, press [Rebuild Last Road] instead.)", function(set: any): boolean
				return set.RoadMesh == true
			end),
			{
				title = "Does It Look Right?",
				tab = "Build",
				text = "Smeared? Use another [Advanced:Road Mesh Tile Length] (More > Part, Union Or Mesh). Lying across the road? Click "
					.. "[Advanced:Mesh Length Axis]. Squashed? Its thinnest side has to be its height. Then press [Rebuild Last Road].",
				progress = function(): string?
					local it = mesh()
					return if it == nil then nil
						elseif it.standing then "Yours isn't thinnest upward (its Size's Y). Turn it over in the program it's from, and import it again."
						else "Nothing looks wrong with yours."
				end,
			},
			{
				title = "The Usual Surface Again",
				tab = "Advanced",
				text = "Every road you build has your mesh now. For the usual surface, click the button beside [Road Uses Custom Mesh] so that it says "
					.. "Off.",
				done = function(): boolean
					return not S.RoadMesh
				end,
			},
		},
	}

	-- What an earlier step builds, for those that go by it.
	local function any(): boolean
		return roadOf() ~= nil
	end
	local NONE = "There's no road yet"
	T.needs(firstRoad, any, "There's no road to cross yet", { "Cross It" })
	T.needs(changeRoads, any, NONE, { "Give It To The Road", "Take It Back", "Take A Road's Settings" })
	T.needs(movePoints, function(): boolean
		return points ~= nil
	end, "No road has kept its points yet", { "Move A Point", "Build It Through Them" })
	T.needs(movePoints, any, NONE, { "Split It", "Carry It On" })
	T.needs(ownPieces, any, NONE, { "Put It Up" })
	T.needs(ownCars, any, NONE, { "Show Them The Way" })

	return { whereThings, firstRoad, changeRoads, movePoints, ownRoad, ownBarrier, ownBridge, ownPieces, ownCars, ownMesh }
end
