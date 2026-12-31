--[[
	LessonsBigger: The tutorial's lessons (see Tutorial, which says how a lesson is written): Ramps, Bridges And Tunnels, and Railways And Trams.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local Connections = require(script.Parent.Connections)
local LessonIsland = require(script.Parent.LessonIsland)
local PlacedPoints = require(script.Parent.PlacedPoints)
local RampChecks = require(script.Parent.RampChecks)
local RoadContext = require(script.Parent.RoadContext)
local RoadData = require(script.Parent.RoadData)
local SamplePreview = require(script.Parent.SamplePreview)
local Switches = require(script.Parent.Switches)
local TramRoutes = require(script.Parent.TramRoutes)

local S = Config.S
local DEFAULTS = Config.DEFAULTS
local GROUND = Config.GROUND
local ID_ATTR, DATA_ATTR = RoadData.ID_ATTR, RoadData.DATA_ATTR

-- T: the tutorial (its helpers); ui: the panel, as it's given that.
return function(T: any, ui: any): { any }
	--------------------------------------------------------------------------------
	-- What's in the place
	--------------------------------------------------------------------------------

	-- All that's been built, as the records kept with it (roads, ramps, roundabouts, tracks: see RoadData.readRoad; what's laid along them:
	-- see AddOns.read): each read once, and again when it has been built again or moved.
	local known: { [any]: any } = {}
	local function built(): { any }
		local now, list = {}, {}
		local function look(root: any)
			for _, m in root:GetChildren() do
				if m:IsA("Model") and m:GetAttribute(ID_ATTR) then
					local raw, at = m:GetAttribute(DATA_ATTR) or m:GetAttribute(AddOns.ATTR), m:GetPivot()
					local one = known[m]
					if not (one and one.raw == raw and one.at == at) then
						one = { raw = raw, at = at, rec = RoadData.readRoad(m) or AddOns.read(m) }
					end
					now[m] = one
					table.insert(list, one.rec)
				elseif m:IsA("Folder") or m:IsA("Model") then
					look(m)
				end
			end
		end
		local folder = workspace:FindFirstChild(Config.ROADS_FOLDER)
		if folder then
			look(folder)
		end
		known = now
		return list
	end
	-- (how long a line of points is)
	local function length(points: { any }): number
		local sum = 0
		for i = 2, #points do
			sum += (points[i] - points[i - 1]).Magnitude
		end
		return sum
	end
	-- How long the longest is of what's been built that `ok` holds for (0: there's none).
	local function longest(ok: (any) -> boolean): number
		local most = 0
		for _, rec in built() do
			most = if ok(rec) then math.max(most, length(rec.points)) else most
		end
		return most
	end
	-- (a road as the panel's settings make one, no ramp or roundabout: what ramps and level crossings go by; a railway track)
	local function isRoad(rec: any): boolean
		local own = rec.settings
		return rec.kind == nil and not (rec.track or rec.ramp or rec.roundabout) and (own.Style or DEFAULTS.Style) == "Generated"
			and (own.MarkingStyle or DEFAULTS.MarkingStyle) == "Parts"
	end
	local function isTrack(rec: any): boolean
		return rec.track == true
	end
	-- Where two lines of points cross, seen from above, at about one height, and at what angle (degrees); nil: nowhere. past: how far past its ends
	-- either may go for it.
	local function crossing(a: { any }, b: { any }, past: number): (any, number)
		for i = 2, #a do
			for k = 2, #b do
				local p, u, q, v = a[i - 1], a[i] - a[i - 1], b[k - 1], b[k] - b[k - 1]
				local lu, lv = Vector3.new(u.X, 0, u.Z).Magnitude, Vector3.new(v.X, 0, v.Z).Magnitude
				local turn = u.X * v.Z - u.Z * v.X
				if math.abs(turn) > 0.02 * lu * lv then
					local d = q - p
					local f, g = (d.X * v.Z - d.Z * v.X) / turn, (d.X * u.Z - d.Z * u.X) / turn
					local at = p + u * f
					if math.abs(f - 0.5) < 0.5 + past / lu and math.abs(g - 0.5) < 0.5 + past / lv and math.abs(at.Y - q.Y - v.Y * g) < 8 then
						return at, math.deg(math.asin(math.min(math.abs(turn) / (lu * lv), 1)))
					end
				end
			end
		end
		return nil, 0
	end

	-- The placed points that nothing has been built from yet: their parts, in order, and where they are.
	local function placed(): ({ any }, { any })
		local folder, at = workspace:FindFirstChild(Config.POINTS_FOLDER), {}
		local parts = if folder and T.placed() > 0 then PlacedPoints.sortedParts(folder) else {}
		for i, p in parts do
			at[i] = p.Position
		end
		return parts, at
	end
	-- What look(their parts, where they are) finds of them: { ok (they'll do), why (what's wrong or missing, to be said) }; looked at anew only as
	-- they, or what was built last, change.
	local function watch(look: ({ any }, { any }) -> any): () -> any
		local key: string? = nil
		local found: any = nil
		return function(): any
			local parts, at = placed()
			local now = { tostring(ui.built()) }
			for _, p in at do
				table.insert(now, tostring(p))
			end
			local text = table.concat(now, ";")
			if text ~= key then
				key, found = text, look(parts, at)
			end
			return found
		end
	end
	-- How far what lies under the line through `points` (over: over it) is from it, where that's most; nothing under it: infinitely far.
	local function apart(points: { any }, over: boolean): number
		local params, most = RaycastParams.new(), 0
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { workspace:FindFirstChild(Config.POINTS_FOLDER) }
		params.IgnoreWater = true
		for i = 2, #points do
			for k = 0, 10 do
				local p = points[i - 1]:Lerp(points[i], k / 10)
				local hit = workspace:Raycast(p + Vector3.yAxis * (if over then 2000 else 1), Vector3.yAxis * -2000, params)
				most = math.max(most, if hit then (hit.Position.Y - p.Y) * (if over then 1 else -1) elseif over then 0 else math.huge)
			end
		end
		return most
	end

	-- What's been built since the step came up (st: its state), or since the one that led up to it did (since: who's quick builds before the card has
	-- gone on), if it's still there: as the panel keeps it (see lastBuild there).
	local since: any = nil
	local function leads(st: any)
		since = { last = st.last, gen = T.gen }
	end
	local function fresh(st: any): any
		local b = ui.built()
		local model = b and (b.model or (b.addOn and b.addOn.model))
		local last = if since and since.gen == T.gen then since.last else st.last
		return if b ~= last and model and model.Parent then b else nil
	end
	-- (a railway track, as it's stored now: with what it crosses, and what it branches off)
	local function freshTrack(st: any): any
		local b = fresh(st)
		return if b and b.track then RoadData.readRoad(b.model) else nil
	end

	--------------------------------------------------------------------------------
	-- Steps that several of them have
	--------------------------------------------------------------------------------

	-- The Build tab's two buttons as a text names them: by what they say while Build is set to what the step is for (found before that, too).
	local function place(what: string): string
		return "[Place " .. what .. "|Stop Placing|Place ]"
	end
	local function make(what: string): string
		return "[Build " .. what .. " From Placed Points|Build ]"
	end

	-- Points left over, which those placed next would be joined to: cleared first.
	local function clear(): any
		local step: any
		step = {
			title = "Clear The Old Points",
			tab = "Build",
			text = "You've placed points before and not built from them. New ones would be joined to them, so press [Clear Placed Points]. (Did you "
				.. "place them for this lesson? Then press Skip Step.)",
			-- (where the lesson comes to it with some there: not for those it has one place later)
			when = function(): boolean
				return T.placed() > 0 and T.at < (table.find(if T.lesson then T.lesson.all else {}, step) or 0)
			end,
			done = function(): boolean
				return T.placed() == 0
			end,
		}
		return step
	end
	-- Build set to `kind`.
	local function kindStep(kind: string, title: string, text: string, when: (() -> boolean)?): any
		return {
			title = title, tab = "Build", kind = kind, text = text, when = when, start = leads,
			done = function(): boolean
				return ui.kind() == kind
			end,
		}
	end
	-- (Build set to something else since: what to say)
	local function away(kind: string): string?
		return if ui.kind() ~= kind then string.format("Build is set to %s now. Set it to %s.", ui.shown(ui.kind()), ui.shown(kind)) else nil
	end
	-- Points placed, for what the next step builds (kind: Build's), till they'll do (look: see watch), or that's been built already (made(st): see that
	-- step).
	local function pointStep(kind: string, title: string, text: string, look: () -> any, made: ((any) -> boolean)?): any
		return {
			title = title, tab = "Build", kind = kind, text = text, start = leads,
			done = function(st: any): boolean
				return look().ok == true or (made ~= nil and made(st))
			end,
			progress = function(st: any): string?
				return if fresh(st) then "Something's been built from them already. To place them anew, press Ctrl+Z. To go on, press Skip Step."
					else away(kind) or look().why
			end,
		}
	end
	-- What's built then, by a button or a click (made(st): whether it has been; wrong: what to say where something else has).
	local function makeStep(kind: string, title: string, text: string, made: (any) -> boolean, wrong: string?): any
		return {
			title = title, tab = "Build", kind = kind, text = text, done = made,
			progress = function(st: any): string?
				return if fresh(st) then wrong else away(kind)
			end,
		}
	end
	local function back(text: string): any
		return kindStep("Road", "Set Build Back To Road", "Set [Build] back to Road" .. text)
	end
	-- What a lesson needs there first: a road or a railway track (kind) `least` studs long or more that `ok` holds for. Two steps: Build set to that,
	-- where it isn't and there's none yet; and building it, done at once where there's one.
	local function first(kind: string, title: string, text: string, least: () -> number, ok: (any) -> boolean): (any, any)
		local function there(): boolean
			return longest(ok) >= least() - 1
		end
		return kindStep(kind, "Set Build To " .. kind, string.format("First you need a %s. Set [Build] to %s.",
			if kind == "Road" then "road" else "railway track", kind), function(): boolean
			return ui.kind() ~= kind and not there()
		end), {
			title = title, tab = "Build", kind = kind, text = text, done = there,
			progress = function(): string?
				local _, at = placed()
				local long, need = length(at), least()
				if ui.kind() ~= kind then
					return away(kind)
				elseif #at == 0 then
					local most = longest(ok)
					return if most > 0 then string.format("What's there is %d studs long. Build one of %d or more.", math.round(most), need) else nil
				elseif #at == 1 then
					return "Points placed: 1."
				elseif long < need then
					return string.format("Points placed: %d. That's %d studs long: go on to %d or more.", #at, math.round(long), need)
				end
				return string.format("Points placed: %d. Now press Build %s From Placed Points.", #at, kind)
			end,
		}
	end
	local function studs(n: number): () -> number
		return function(): number
			return n
		end
	end

	--------------------------------------------------------------------------------
	-- Highway ramps
	--------------------------------------------------------------------------------

	-- (how much highway a ramp needs before it)
	local function lanes(): number
		return S.RampLanes * (S.TaperLength + S.RampLaneLength)
	end
	-- Whether the placed points begin at a highway's edge; and whether a ramp can be built through them, leaving it the way its cars go.
	local function edge(): any
		local parts = placed()
		local on = parts[1] ~= nil and parts[1]:GetAttribute("RoadPointJoins") == true
		return {
			ok = on, why = if parts[1] and not on then "Point 1 isn't at the highway's edge. Press Ctrl+Z till it's gone, and click closer to the edge."
				else nil,
		}
	end
	local ramp = watch(function(parts: { any }, at: { any }): any
		local count = string.format("Points placed: %d of 3.", #at)
		if #at < 2 then
			return { ok = false, why = count }
		end
		local recs, ctxs = RoadData.storedRoads(), {}
		Connections.Connect.resolve(recs)
		local function ctxOf(id: string): any
			if ctxs[id] == nil then
				ctxs[id] = (recs[id] and not recs[id].ramp and RoadContext.roadContext(recs[id])) or false
			end
			return ctxs[id] or nil
		end
		local function joins(p: any): string?
			local on = if p:GetAttribute("RoadPointJoins") then RampChecks.rampSnap(p.Position, S.RampLanes, recs, ctxOf, true) else nil
			return if on then on.id else nil
		end
		local params = {
			lanes = S.RampLanes, taper = S.TaperLength, laneLength = S.RampLaneLength, start = joins(parts[1]), finish = joins(parts[#parts]),
		}
		local ok, said = RampChecks.checkRamp(at, params, recs, ctxOf)
		if not ok then
			return {
				ok = false,
				why = if string.find(said, "^Not enough road")
					then string.format("Point 1 is too near the end the cars come from: %d studs of highway have to come before it. Clear Placed Points, "
						.. "go back a step, and click further along.", lanes())
					else said,
			}
		end
		if RampChecks.against(at, params, ctxOf) then
			return { ok = false, why = "The cars by that edge drive the other way. Press Ctrl+Z till only point 1 is left, then click the other way." }
		end
		return { ok = #at >= 3, why = count }
	end)
	local function rampMade(st: any): boolean
		local b = fresh(st)
		return b ~= nil and b.ramp ~= nil
	end
	local kindForRamps, highway = first("Road", "A Highway First", "You'll build an exit: a ramp that leaves a highway. First the highway, 300 studs long "
		.. "or more: press " .. place("Road Points") .. ", click where it starts and where it ends, then press " .. make("Road") .. ".", function(): number
		return math.max(300, lanes() + 100)
	end, isRoad)
	local ramps = {
		id = "ramps",
		group = "Ramps, Bridges And Tunnels",
		title = "Highway Ramps",
		words = "exit entrance slip road on-ramp off-ramp interchange motorway freeway merge",
		tabs = { "Ramps" },
		style = "Generated",
		learned = "You can build exits and entrances for your highways now.",
		steps = {
			clear(), kindForRamps, highway,
			kindStep("Ramp", "Set Build To Highway Ramp", "Set [Build] to Highway Ramp. The buttons under it are for ramps then."),
			pointStep("Ramp", "Start At The Highway's Edge",
				"Press " .. place("Ramp Points") .. ". Then click on the highway, close to one of its edges, about halfway along it: that's where "
					.. "the ramp leaves it.", edge),
			pointStep("Ramp", "Click Along The Ramp",
				"Click 2 more places, or more. First beside the highway, about 60 studs further on, the way cars drive on that side. Then away from it "
					.. "in a curve, to where the ramp should end.", ramp, rampMade),
			makeStep("Ramp", "Build The Ramp",
				"Press " .. make("Ramp") .. ". The highway gets a lane for the exit, and the ramp looks as the highway does.", rampMade),
			back(". An entrance works the same way, with the highway's edge as your last click instead of the first. Two lanes, or longer ones: see Junctions > {Ramps}."),
		},
	}

	--------------------------------------------------------------------------------
	-- Roundabouts
	--------------------------------------------------------------------------------

	-- Whether two roads cross, or one ends on another; and how many roads there are.
	local function crossed(): (boolean, number)
		local list = {}
		for _, rec in built() do
			if isRoad(rec) then
				for _, other in list do
					if crossing(rec.points, other.points, 15) then
						return true, #list + 1
					end
				end
				table.insert(list, rec)
			end
		end
		return false, #list
	end
	-- (one that two roads run into, at least)
	local function ringMade(st: any): boolean
		local b = fresh(st)
		if not (b and b.roundabout) then
			return false
		end
		local middle, count = Vector3.zero, 0
		for _, p in b.points do
			middle += p / #b.points
		end
		for _, rec in built() do
			count += if isRoad(rec) and RoadData.offLine(rec.points, middle) < b.settings.RoundaboutRadius + 10 then 1 else 0
		end
		return count >= 2
	end
	local roundabouts = {
		id = "roundabouts",
		group = "Ramps, Bridges And Tunnels",
		title = "Roundabouts",
		words = "traffic circle rotary ring island yield",
		tabs = { "Roundabouts" },
		style = "Generated",
		learned = "You can turn any intersection into a roundabout now.",
		steps = {
			clear(),
			kindStep("Road", "Set Build To Road", "First you need two roads. Set [Build] to Road.", function(): boolean
				return ui.kind() ~= "Road" and not crossed()
			end),
			{
				title = "Two Roads That Cross",
				tab = "Build",
				text = "You'll put a roundabout where two roads cross. First the roads: press " .. place("Road Points") .. ", click where one starts "
					.. "and ends, and press " .. make("Road") .. ". Then build another across it.",
				done = function(): boolean
					return (crossed())
				end,
				progress = function(): string?
					local _, count = crossed()
					return (if count == 0 then "There's no road yet." elseif count == 1 then "One road is there. Now one across it."
						else "None of your roads cross yet. Build one across another.")
						.. (if T.placed() > 0 then string.format(" Points placed: %d.", T.placed()) else "")
				end,
			},
			kindStep("Roundabout", "Set Build To Roundabout", "Set [Build] to Roundabout. One click builds one then."),
			makeStep("Roundabout", "Click Where They Cross",
				"Press " .. place("Roundabouts") .. ". Then click in the middle of where your roads cross. The roundabout is built there, and the "
					.. "roads run into it.", ringMade, "That one isn't where two roads cross. Press Ctrl+Z, and click in the middle of the crossing."),
			back(", or each click builds one more. For another size, more lanes or a flat island, change what's set under Junctions > {Roundabouts}, then press [Rebuild "
				.. "Last Road]."),
		},
	}

	--------------------------------------------------------------------------------
	-- Bridges and tunnels
	--------------------------------------------------------------------------------

	-- (how high over the ground a bridge has to be somewhere, to look like one)
	local HIGH = 15
	local function spans(): any
		local _, at = placed()
		return { ok = #at >= 4 or (#at >= 2 and apart(at, false) >= HIGH), why = string.format("Points placed: %d of 4.", #at) }
	end
	local function bridgeMade(st: any): boolean
		local b = fresh(st)
		return b ~= nil and b.settings ~= nil and b.settings.BridgeWhole == true
	end
	local bridges = {
		id = "bridges",
		group = "Ramps, Bridges And Tunnels",
		title = "Bridges",
		words = "suspension arch truss beam cable stayed overpass viaduct river valley pier tower elevated height hill slope",
		tabs = { "Bridges" },
		style = "Generated",
		learned = "You can build bridges of every type now.",
		steps = {
			clear(),
			{
				title = "Pick A Bridge",
				tab = "Bridges",
				text = "You'll build a road on a bridge. First the bridge: set [Bridge Type] to one you like, Suspension for example. Point at a "
					.. "name in the list, and a window shows that one.",
				done = function(): boolean
					return S.BridgeType ~= "Beam" and S.BridgeType ~= "Custom"
				end,
				progress = function(): string?
					return if S.BridgeType == "Custom" then "It's Custom now, for a model of your own: that has its own lesson. Pick another one."
						else "It's Beam now, the plainest. To keep that, press Skip Step."
				end,
			},
			kindStep("Bridge", "Set Build To Bridge", "Set [Build] to Bridge."),
			pointStep("Bridge", "Place Its Points",
				"Press " .. place("Bridge Points") .. ". On flat ground, click 4 times in a line, about 100 studs apart. Over a river or a valley, "
					.. "click twice: on one side of it, and on the other.", spans),
			{
				title = "Lift It Up",
				tab = "Build",
				kind = "Bridge",
				text = "A bridge is as high as its points. In the Explorer, open RoadBuilderPoints, click Point2, then hold Ctrl and click Point3. "
					.. "Move both up with the Move tool (Studio's Home tab), 25 studs or more.",
				done = function(): boolean
					local _, at = placed()
					return #at >= 2 and apart(at, false) >= HIGH
				end,
				lacks = function(): (string?, boolean)
					return if T.placed() < 2 then "No points are placed yet" else nil, true
				end,
				progress = function(): string?
					local _, at = placed()
					return string.format("It's %d studs over the ground now.", math.round(apart(at, false)))
				end,
			},
			makeStep("Bridge", "Build It",
				"Press " .. make("Bridge") .. ". The road goes up and over, and what carries it stands on the ground below.", bridgeMade),
			back(". To change this bridge, change what's set on the {Bridges} page and press [Rebuild Last Road]. With Auto Bridges on there, every road gets a "
				.. "bridge where it runs high over the ground."),
		},
	}

	-- Whether something lies over the line through the placed points.
	local function through(): any
		local _, at = placed()
		for i = 2, #at do
			local v = at[i] - at[i - 1]
			if math.abs(v.Y) > math.max(8, 0.2 * Vector3.new(v.X, 0, v.Z).Magnitude) then
				return {
					ok = false,
					why = string.format("Point %d is up on the hill (%d studs). Press Ctrl+Z, and click on the ground behind it: turn the view for that.",
						if v.Y > 0 then i else i - 1, math.round(math.abs(v.Y))),
				}
			end
		end
		if #at < 2 then
			return { ok = false, why = string.format("Points placed: %d of 2.", #at) }
		end
		return if apart(at, true) >= 15 then { ok = true }
			else { ok = false, why = "There's nothing over the line between them. Should your tunnel stand in the open? Then press Skip Step." }
	end
	local function tunnelMade(st: any): boolean
		local b = fresh(st)
		return b ~= nil and b.settings ~= nil and b.settings.TunnelWhole == true
	end
	-- (how high part p stands out of the ground)
	local function rises(p: any): number
		local params, top = RaycastParams.new(), p.Position.Y + p.Size.Y / 2
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { p }
		local hit = workspace:Raycast(Vector3.new(p.Position.X, top, p.Position.Z), Vector3.yAxis * -2000, params)
		return if hit then top - hit.Position.Y else p.Size.Y
	end
	local tunnels = {
		id = "tunnels",
		group = "Ramps, Bridges And Tunnels",
		title = "Tunnels",
		words = "hill mountain underground underpass portal subway metro terrain",
		tabs = { "Tunnels" },
		style = "Generated",
		learned = "You can lead roads through hills and buildings now.",
		steps = {
			clear(),
			{
				title = "A Hill To Go Through",
				text = "You'll build a tunnel through a hill. You have a hill, or a building? Press Skip Step. If not, insert a Part (Studio's Home "
					.. "tab) to be the hill: make it 100 studs long, 100 wide, and 40 high over the ground.",
				done = function(): boolean
					local p = T.selected("BasePart")
					return p ~= nil and rises(p) >= 30 and math.min(p.Size.X, p.Size.Z) >= 50
				end,
				progress = function(): string?
					local p = T.selected("BasePart")
					return if p then string.format("Selected: '%s', %d x %d studs, and %d high over the ground.", p.Name, math.round(p.Size.X),
						math.round(p.Size.Z), math.round(rises(p))) else nil
				end,
			},
			kindStep("Tunnel", "Set Build To Tunnel", "Set [Build] to Tunnel."),
			pointStep("Tunnel", "Place Its Points",
				"Press " .. place("Tunnel Points") .. ". Then click on the ground in front of the hill, and on the ground behind it. The tunnel runs "
					.. "straight from one to the other.", through, tunnelMade),
			makeStep("Tunnel", "Build It",
				"Press " .. make("Tunnel") .. ". The tunnel is cut out of the hill, with your road in it. (Ctrl+Z puts the hill back as it was.)",
				tunnelMade),
			back(". To change this tunnel, change what's set under Bridges > {Tunnels} and press [Rebuild Last Road]. With Auto Tunnels on there, every road gets a "
				.. "tunnel where a hill lies over it."),
		},
	}

	--------------------------------------------------------------------------------
	-- Terrain, on an island of its own (see LessonIsland)
	--------------------------------------------------------------------------------

	-- Whether a step of lesson id is up, once the panel isn't building anything any more: on the island, maybe.
	local function on(id: string): boolean
		while SamplePreview.busy() do
			task.wait(0.2)
		end
		return T.step ~= nil and T.lesson ~= nil and T.lesson.id == id
	end
	local function arrive(id: string)
		if on(id) then
			LessonIsland.raise(id)
		end
	end
	-- (left, or done: its island goes, but not if the lesson's been gone on with meanwhile)
	local function leave(id: string)
		if not on(id) and LessonIsland.lower(id, ui.setStatus) then
			-- (what was built last is gone with it: Rebuild Last Road isn't to put it back into the air)
			local last = ui.built()
			local model = last and (last.model or (last.addOn and last.addOn.model))
			if last and not (model and model.Parent) then
				ui.forget()
			end
		end
	end
	-- The lesson with an island: from the step after `intro` on it's there, till no step of the lesson is up any more.
	local function onIsland(lesson: any, intro: string): any
		local there = false
		for _, step in lesson.steps do
			local before = step.start
			if there then
				step.start = function(st: any)
					if before then
						before(st)
					end
					task.spawn(arrive, lesson.id)
					st.conn = { Disconnect = function()
						task.defer(leave, lesson.id)
					end }
				end
			end
			there = there or step.title == intro
		end
		return lesson
	end
	-- (undone, or done again, the island can come back with no lesson on it)
	for _, one in { { Config.ChangeHistoryService.OnUndo, "Redo (Ctrl+Y)" }, { Config.ChangeHistoryService.OnRedo, "Undo (Ctrl+Z)" } } :: { any } do
		one[1]:Connect(function()
			if LessonIsland.find() and not (T.step and T.lesson and LessonIsland.SHAPES[T.lesson.id]) then
				ui.setStatus(string.format("That brought the island of a lesson back into the air over your place. %s takes it away again.", one[2]))
			end
		end)
	end
	-- (and one left in the place, Studio closed in the middle of a lesson)
	task.defer(LessonIsland.sweep, ui.setStatus)

	-- Two placed points, at the island's ends; over: what stands over the line between them, at the least.
	local function ends(over: number): () -> any
		return watch(function(_: any, at: { any }): any
			local mark, far = LessonIsland.find(), 0
			if not mark then
				return { ok = false, why = "The island isn't there any more. Press Back, then Next: it comes again." }
			elseif #at < 2 then
				return { ok = false, why = string.format("Points placed: %d of 2.", #at) }
			end
			for i, p in at do
				local v = p - mark:GetAttribute("At")
				if math.abs(v.X) > LessonIsland.LONG / 2 or math.abs(v.Z) > LessonIsland.WIDE / 2 or math.abs(v.Y) > 40 then
					far = i
				end
			end
			if far > 0 then
				return { ok = false, why = string.format("Point %d isn't on the island. Press Ctrl+Z till it's gone, and click on its grass.", far) }
			elseif length(at) < 120 then
				return { ok = false, why = string.format("They're only %d studs apart. Press Ctrl+Z, and click nearer to the island's end.", math.round(length(at))) }
			elseif apart(at, true) < over then
				return { ok = false, why = "The hill isn't between them. Press Ctrl+Z till they're gone, and click on both sides of it." }
			end
			return { ok = true }
		end)
	end
	-- (a road built, with settings ok holds for)
	local function madeWith(ok: ((any) -> boolean)?): (any) -> boolean
		return function(st: any): boolean
			local b = fresh(st)
			return b ~= nil and b.settings ~= nil and not b.track and (ok == nil or ok(b.settings))
		end
	end
	-- (what its road does to the ground has to be put back at the end)
	local function keepStep(): any
		return {
			title = "Keep The Old Ground", tab = "Terrain",
			text = "Put It Back Afterwards is off. This lesson needs it, so that nothing of its ground stays behind: set [Put It Back Afterwards] to On.",
			when = function(): boolean
				return S.GroundKeep == false
			end,
			done = function(): boolean
				return S.GroundKeep ~= false
			end,
		}
	end
	local function goes(text: string): any
		return {
			title = "The Island Goes Again", tab = "Terrain",
			text = "Have a good look. Then press Finish, and the island goes, with the road on it. " .. text,
		}
	end
	local grass = onIsland({
		id = "no-grass",
		group = "Ramps, Bridges And Tunnels",
		title = "No Grass On My Road",
		words = "terrain ground blades leafy grow growing through poke clip clipping bumps land decoration",
		tabs = { "Terrain" },
		style = "Generated",
		build = "Road",
		learned = "No more grass on your roads: Ground Under Roads (Land > Terrain) keeps it off every road you build.",
		steps = {
			clear(),
			{
				title = "An Island Of Grass",
				text = "This lesson puts a small island of grass into the air over your place, so nothing of yours is touched. Press Next, and you see it. "
					.. "At the end it goes away again.",
			},
			{
				title = "First Without It",
				tab = "Terrain",
				text = "Ground Under Roads is on already. To see what it's good for, set [Ground Under Roads] to Leave It for now.",
				when = function(): boolean
					local all = if T.lesson then T.lesson.all else {}
					local own = 0
					for i, step in all do
						own = if step.title == "First Without It" then i else own
					end
					return GROUND.asked(S) and T.at < own
				end,
				done = function(): boolean
					return not GROUND.asked(S)
				end,
			},
			pointStep("Road", "Place Two Points", "Press " .. place("Road Points") .. ". Then click on the grass near one end of the island, and near its other "
				.. "end.", ends(0), madeWith()),
			makeStep("Road", "Build It", "Press " .. make("Road") .. ". Your road lies right on the grass then, as it would without any of this.", madeWith()),
			{
				title = "Keep It Off",
				tab = "Terrain",
				text = "Fly close to your road: grass grows through it, and here and there the ground comes up. Set [Ground Under Roads] to Keep It Off The "
					.. "Road.",
				done = function(): boolean
					return GROUND.asked(S)
				end,
			},
			keepStep(),
			{
				title = "Build It Again",
				tab = "Build",
				text = "A new setting doesn't change a road by itself: press [Rebuild Last Road]. The ground under it goes down a little, and grass on it and "
					.. "beside it loses its blades.",
				done = function(st: any): boolean
					return T.rebuilt(st, GROUND.asked)
				end,
			},
			{
				title = "Choose What's There",
				tab = "Terrain",
				text = "Look: nothing comes through any more. Now choose what lies under your road and in a strip along each side: set [Under And Beside It] to "
					.. "Ground, or what you like. [How Far Beside It] is how wide the strip is.",
				done = function(): boolean
					return S.GroundUnder ~= GROUND.UNDER[1]
				end,
			},
			{
				title = "See The Strip",
				tab = "Build",
				text = "Press [Rebuild Last Road] once more, and there's a strip of it along your road.",
				done = function(st: any): boolean
					return T.rebuilt(st, function(set: any): boolean
						return GROUND.asked(set) and set.GroundUnder ~= GROUND.UNDER[1]
					end)
				end,
			},
			goes("Your next roads have these settings too. Roads you've built before: select them and press [Apply Terrain Settings To Selected Roads]."),
		},
	}, "An Island Of Grass")
	local hills = onIsland({
		id = "hills",
		group = "Ramps, Bridges And Tunnels",
		title = "A Road Through The Hills",
		words = "terrain ground mountain slope bank embankment cutting valley floating follow uneven fit dam causeway",
		tabs = { "Terrain" },
		style = "Generated",
		build = "Road",
		learned = "You can build roads through hills now: laid on the ground, cut into it, and banked up where they'd float.",
		steps = {
			clear(),
			{
				title = "An Island With A Hill",
				text = "This lesson puts an island with a hill into the air over your place, so nothing of yours is touched. Press Next, and you see it. At the "
					.. "end it goes away again.",
			},
			pointStep("Road", "A Point On Each Side", "Press " .. place("Road Points") .. ". Then click on the flat grass at one end of the island, and at its "
				.. "other end, with the hill between them.", ends(5), madeWith()),
			{
				title = "Lay Them On The Ground",
				tab = "Terrain",
				text = "Straight on, your road would run right through the hill. Press [Lay Points On The Ground]: it goes over the hill now, but never "
					.. "steeper than Steepest says.",
				done = function(): boolean
					return T.placed() > 2
				end,
			},
			{
				title = "Fit The Ground To It",
				tab = "Terrain",
				text = "Set [Ground Under Roads] to Fit It To The Road. The ground is cut away then where it's in the way, and filled up where the road would "
					.. "float.",
				done = function(): boolean
					return S.GroundMode == "Fit It To The Road"
				end,
			},
			keepStep(),
			makeStep("Road", "Build It", "Press " .. make("Road") .. ". The ground is changed with it, all in one step: Ctrl+Z would take both back.",
				madeWith(GROUND.asked)),
			{
				title = "Slopes Of Rock",
				tab = "Terrain",
				text = "Look at it from the side: your road is cut into the hill, and stands on a bank where it would float. Now set [Slopes Made Of] to Rock, "
					.. "or what you like. ([Side Slope] makes them steeper or gentler.)",
				done = function(): boolean
					return S.GroundSlopeAs ~= GROUND.SLOPES[1]
				end,
			},
			{
				title = "See The Slopes",
				tab = "Build",
				text = "Press [Rebuild Last Road], and the slopes beside your road are what you've set.",
				done = function(st: any): boolean
					return T.rebuilt(st, function(set: any): boolean
						return GROUND.asked(set) and set.GroundSlopeAs ~= GROUND.SLOPES[1]
					end)
				end,
			},
			goes("Your next roads have these settings too. Don't want that? Set [Ground Under Roads] to Leave It."),
		},
	}, "An Island With A Hill")

	--------------------------------------------------------------------------------
	-- Railways, and level crossings
	--------------------------------------------------------------------------------

	-- Whether a track through the placed points crosses a road.
	local function across(): any
		local _, at = placed()
		if #at < 2 then
			return { ok = false, why = string.format("Points placed: %d of 2.", #at) }
		end
		for _, rec in built() do
			local on, angle = nil :: any, 0
			if isRoad(rec) then
				on, angle = crossing(at, rec.points, 0)
			end
			if on then
				return if angle < 20 then { ok = false, why = "It crosses the road too much on the slant. Press Ctrl+Z, and click more straight across." }
					else { ok = true }
			end
		end
		return { ok = false, why = "It doesn't cross your road yet: go on, to the other side of it." }
	end
	local function crossingMade(st: any): boolean
		local rec = freshTrack(st)
		return rec ~= nil and rec.crosses ~= nil and #rec.crosses > 0
	end
	local GEAR = { { "Warning Signs", "CrossingSigns" }, { "Flashing Lights", "CrossingLights" }, { "Gates", "CrossingGates" } }
	local function off(): string
		local list = {}
		for _, g in GEAR do
			if S[g[2]] ~= true then
				table.insert(list, g[1])
			end
		end
		return table.concat(list, ", ")
	end
	local kindForRails, roadToCross = first("Road", "A Road To Cross", "You'll lay a railway across a road, with signs, lights and gates there. First the "
		.. "road, 200 studs long or more: press " .. place("Road Points") .. ", click where it starts and where it ends, then press " .. make("Road")
		.. ".", studs(200), isRoad)
	local rails = {
		id = "rails",
		group = "Railways And Trams",
		title = "Railways And Level Crossings",
		words = "train track railroad grade crossing barrier sleepers ties ballast",
		tabs = { "Rails", "Level Crossings" },
		style = "Generated",
		learned = "You can lay railways across your roads now.",
		steps = {
			clear(), kindForRails, roadToCross,
			{
				title = "Turn On Signs, Lights And Gates",
				tab = "Level Crossings",
				text = "Turn on [Warning Signs], [Flashing Lights] and [Gates]. Every track you build from now on has them where it crosses a road, "
					.. "as they look in the country set in [Style].",
				done = function(): boolean
					return off() == ""
				end,
				progress = function(): string?
					return "Still off: " .. off() .. "."
				end,
			},
			kindStep("Railway", "Set Build To Railway", "Set [Build] to Railway."),
			pointStep("Railway", "Place The Track",
				"Press " .. place("Track Points") .. ". Then click on the ground on one side of your road, 100 studs or more away, and as far away "
					.. "on its other side. The track runs straight across.", across, crossingMade),
			makeStep("Railway", "Build It",
				"Press " .. make("Railway") .. ". The road rises to the rails and is paved across them: that's a level crossing, with all you turned "
					.. "on beside it.", crossingMade, "It has no level crossing: the message under this says why. Press Ctrl+Z, then Clear "
				.. "Placed Points, go back a step, and cross the road nearer its middle."),
			back(". Signs, lights and gates stay on for your next tracks: turn them off under Rail > {Level Crossings} if you like. Working Lights And "
				.. "Gates, there too, closes the gates for trains of yours (with the tag Train)."),
		},
	}

	--------------------------------------------------------------------------------
	-- Wires, signals and switches
	--------------------------------------------------------------------------------

	-- What's said of what is selected, where it has to be a track.
	local function picked(): string
		local one = T.selected()
		local m = one
		while m and m ~= workspace and not (m:IsA("Model") and m:GetAttribute(ID_ATTR)) do
			m = m.Parent
		end
		local rec = if m and m ~= workspace then RoadData.readRoad(m) else nil
		return if one == nil then "Nothing is selected. Click your track."
			elseif rec and rec.track then "Your track is selected. Now press the button."
			else string.format("Selected: '%s'. Click your track instead.", if m and m ~= workspace then m.Name else one.Name)
	end
	-- Whether a track there is has this setting on.
	local function has(key: string): boolean
		return longest(function(rec: any): boolean
			return isTrack(rec) and rec.settings[key] == true
		end) > 0
	end
	-- Whether the placed points start on a track's side, for another to branch off it there.
	local branch = watch(function(_parts: { any }, at: { any }): any
		local on = if at[1] then Switches.snap(at[1], RoadData.storedTracks(), 8, true) else nil
		if at[1] and not on then
			return { ok = false, why = "Point 1 isn't on your track. Press Ctrl+Z till it's gone, and click on the rails." }
		elseif on and on.at ~= "side" then
			return { ok = false, why = "Point 1 is on your track's end: that makes it longer. Press Ctrl+Z till it's gone, and click nearer its middle." }
		end
		return { ok = #at >= 3, why = string.format("Points placed: %d of 3.", #at) }
	end)
	local function branchMade(st: any): boolean
		local rec = freshTrack(st)
		for _, link in if rec and rec.links then rec.links else {} do
			if link.at == "side" then
				return true
			end
		end
		return false
	end
	local _, trackForWires = first("Railway", "A Track First", "The wires go over a railway track, 200 studs long or more. Press " .. place("Track Points")
		.. ", click where it starts and where it ends, then press " .. make("Railway") .. ".", studs(200), isTrack)
	local wires = {
		id = "wires",
		group = "Railways And Trams",
		title = "Wires, Signals And Switches",
		words = "overhead catenary mast electric points turnout junction siding buffer stop train",
		tabs = { "Wires / Signals" },
		learned = "You can give your railways wires, signals and switches now.",
		steps = {
			clear(),
			kindStep("Railway", "Set Build To Railway", "You'll give a railway track wires and signals, and have a second track branch off it. For both, "
				.. "set [Build] to Railway."),
			trackForWires,
			{
				title = "Turn On Wires And Signals",
				tab = "Wires / Signals",
				text = "Turn on [Overhead Wires] and, further down, [Rail Signals]. Every track you build from now on has them. The one that's there "
					.. "gets them next.",
				done = function(): boolean
					return S.OverheadWires == true and S.RailSignals == true
				end,
				progress = function(): string?
					return if S.OverheadWires then "Still off: Rail Signals." elseif S.RailSignals then "Still off: Overhead Wires." else nil
				end,
			},
			{
				title = "Hang The Wires",
				tab = "Wires / Signals",
				text = "Click any part of your track in the place, then press [Apply Wires To Selected Tracks]. It's built again, with masts and "
					.. "wires.",
				done = function(): boolean
					return has("OverheadWires")
				end,
				progress = picked,
			},
			{
				title = "Put Up The Signals",
				tab = "Wires / Signals",
				text = "With your track still selected, press [Apply Signals To Selected Tracks]. Now signals stand beside it.",
				done = function(): boolean
					return has("RailSignals")
				end,
				progress = picked,
			},
			pointStep("Railway", "Start On Your Track",
				"Press " .. place("Track Points") .. ". Click on your track, where the second one should leave it. Then click twice more: first further "
					.. "along, a little to one side of your track, then further away from it.", branch, branchMade),
			makeStep("Railway", "Build The Second Track",
				"Press " .. make("Railway") .. ". It leaves your track by a switch: trains can go on straight there, or along the second one.",
				branchMade, "It isn't joined to your track. It has to start on it, and Track Switches (Rail > Rails) has to be on."),
			back(". Should your next tracks have no wires or signals? Then turn off [Wires / Signals:Overhead Wires] and [Wires / Signals:Rail "
				.. "Signals]."),
		},
	}

	--------------------------------------------------------------------------------
	-- Tram lines
	--------------------------------------------------------------------------------

	-- Whether a tram line can run through the placed points.
	local line = watch(function(_parts: { any }, at: { any }): any
		if #at < 2 then
			return { ok = false, why = string.format("Points placed: %d of 2.", #at) }
		end
		return if TramRoutes.now(RoadData.storedRoads()).route(at) then { ok = true }
			else { ok = false, why = "No road leads from one to the other. Press Ctrl+Z, and click on the same street." }
	end)
	local function lineMade(st: any): boolean
		local b = fresh(st)
		return b ~= nil and b.addOn ~= nil and b.addOn.kind == "tram"
	end
	local kindForTrams, street = first("Road", "A Street First", "You'll lay a tram line along a street. First the street, 100 studs long or more: press "
		.. place("Road Points") .. ", click where it starts and where it ends, then press " .. make("Road") .. ".", studs(100), function(rec: any): boolean
		-- (wide enough for a track each way)
		return isRoad(rec) and (tonumber(rec.settings.Width) or DEFAULTS.Width) >= 20
	end)
	local trams = {
		id = "trams",
		group = "Railways And Trams",
		title = "Tram Lines",
		words = "streetcar light rail trolley tracks in the road",
		tabs = { "Trams" },
		style = "Generated",
		learned = "You can lay tram lines along your streets now.",
		steps = {
			clear(), kindForTrams, street,
			{
				title = "Turn On Wires",
				tab = "Trams",
				text = "Set [Tram Wires] to Side Poles: poles and wires go up along the street then, too. (Span Wires hang across it, between poles on "
					.. "both sides.)",
				done = function(): boolean
					return S.TramWires ~= "None"
				end,
			},
			kindStep("Tram Line", "Set Build To Tram Line", "Set [Build] to Tram Line."),
			pointStep("Tram Line", "Click Along The Street",
				"Press " .. place("Tram Points") .. ". Then click on the street near one end, and near its other end. To go round a corner, click on "
					.. "the next street instead: the line turns where they cross.", line, lineMade),
			makeStep("Tram Line", "Build It",
				"Press " .. make("Tram Line") .. ". Its rails lie in the street, level with it, so cars drive over them. Its poles stand beside it.",
				lineMade),
			back(". Your next tram lines have wires too, till you set Tram Wires to None. That, paving and more is under Rail > {Trams}, and [Trams:Apply "
				.. "Tram Settings To Selected Tram Lines] gives it to a line that's there."),
		},
	}

	--------------------------------------------------------------------------------
	-- Stations and stops
	--------------------------------------------------------------------------------

	-- (whether a stop of that kind has been built since the step came up)
	local function stands(kind: string): (any) -> boolean
		return function(st: any): boolean
			local b = fresh(st)
			return b ~= nil and b.addOn ~= nil and b.addOn.name == kind
		end
	end
	local kindForStation, trackForStation = first("Railway", "A Track First", "You'll build a station and a bus stop. First a railway track for the "
		.. "station, 200 studs long or more: press " .. place("Track Points") .. ", click where it starts and where it ends, then press "
		.. make("Railway") .. ".", studs(200), isTrack)
	local kindForBus, roadForBus = first("Road", "A Road For The Bus Stop", "Now the bus stop: it stands beside a road, 100 studs long or more. Press "
		.. place("Road Points") .. ", click where the road starts and where it ends, clear of the station, then press " .. make("Road") .. ".", studs(100),
		isRoad)
	-- (Build is on Station by then: one of the steps from the start, where there's no road)
	kindForBus.when = function(): boolean
		return longest(isRoad) < 99
	end
	local stops = {
		id = "stops",
		group = "Railways And Trams",
		title = "Stations And Stops",
		words = "train platform bus stop tram stop shelter bench",
		tabs = { "Stations / Stops" },
		style = "Generated",
		learned = "You can build stations and stops now.",
		steps = {
			clear(), kindForStation, trackForStation,
			kindStep("Station", "Set Build To Station", "Set [Build] to Station. One click builds one then."),
			makeStep("Station", "Click The Track",
				"Press " .. place("Stations") .. ". Then click on your track, where the station should be. Keep it 100 studs or more from any "
					.. "road that crosses the track.", stands("Station")),
			kindForBus, roadForBus,
			kindStep("Bus Stop", "Set Build To Bus Stop", "Set [Build] to Bus Stop."),
			makeStep("Bus Stop", "Click The Side Of The Road",
				"Press " .. place("Bus Stops") .. ". Then click on one side of your road: the stop is built beside it there.", stands("Bus Stop")),
			back(", or each click builds one more. Build has Tram Stop too, for streets with a tram line. Names, sizes and shelters are under Rail > {Stations / Stops}."),
		},
	}

	-- What an earlier step builds, for those that go by it.
	T.needs(ramps, highway.done, "There's no highway yet", { "Start At The Highway's Edge", "Click Along The Ramp" })
	T.needs(roundabouts, function(): boolean
		return (crossed())
	end, "No two roads cross yet", { "Click Where They Cross" })
	T.needs(rails, roadToCross.done, "There's no road to cross yet", { "Place The Track" })
	T.needs(wires, trackForWires.done, "There's no track yet", { "Hang The Wires", "Put Up The Signals", "Start On Your Track" })
	T.needs(trams, street.done, "There's no street yet", { "Click Along The Street" })
	T.needs(stops, trackForStation.done, "There's no track yet", { "Click The Track" })
	T.needs(stops, roadForBus.done, "There's no road yet", { "Click The Side Of The Road" })

	return { ramps, roundabouts, bridges, tunnels, grass, hills, rails, wires, trams, stops }
end
