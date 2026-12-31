--[[
	Routes: Routes for AI vehicles, from stop to stop (AI Cars tab): made by clicking their stops in order (click), a bus or tram stop of this
	plugin's or any place on a lane, shown in the viewport meanwhile; kept as a Configuration each in Workspace > TrafficRoutes (finish),
	where the driving script finds them (see DriverRoutes, which says what's in one); changed and taken away by their names. And the example
	script that shows what a game's own scripts can do with the traffic (script, see DriverTraffic).
	Where a lane is, and which ways lead on from it, is what the traffic nodes in the place say (see Traffic).
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local PluginRef = require(script.Parent.PluginRef)
local RoadData = require(script.Parent.RoadData)
local Traffic = require(script.Parent.Traffic)
local TrafficCars = require(script.Parent.TrafficCars)
local TrafficScript = require(script.Parent.TrafficScript)

local S = Config.S
local DEFAULTS = Config.DEFAULTS
local HttpService = RoadData.HttpService
local ServerScriptService = game:GetService("ServerScriptService")

-- (count: how many have been made since the plugin loaded, for the tutorial)
local Routes: any = { count = 0 }

local FOLDER, MARK = "TrafficRoutes", "RoadBuilderRoutes"
-- how near to a lane a click has to be, and to a tram stop; how much longer a change of lanes, a turn across traffic, a turn back and a line to
-- stop at seem than they are (seconds), so that the way shown is the one that's driven (see DriverRoutes)
local NEAR, BESIDE = 12, 40
local CHANGE, ACROSS, BACK, LINE = 12, 5, 60, 3
local ROOM = 120 -- (how much way a bus needs from a stop on to move over to the lane beside: as in DriverRoutes)

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end

--------------------------------------------------------------------------------
-- The lanes, by the traffic nodes
--------------------------------------------------------------------------------

-- Every node there is: { at (on the road), look, speed, home (the folder that says which lane it's on), lane (whether it's on one, and not on a way
-- through an intersection), turn, stops (cars may have to stop there), to (those that may come next) }; and the side traffic keeps to: 1 the right.
local function readNodes(): ({ any }, number)
	local folder: any = Traffic.found()
	if not folder then
		error("Routes follow the traffic nodes: press Make Traffic Nodes On All Roads first (Traffic > AI Traffic).", 0)
	elseif folder:GetAttribute("Links") == "None" then
		error("The traffic nodes here don't say which can come next, so nothing can follow them: set Link Nodes By to Object Values and make them "
			.. "again first (Traffic > AI Traffic).", 0)
	end
	local height, name = tonumber(folder:GetAttribute("NodeHeight")) or 0, folder:GetAttribute("LinkName") or DEFAULTS.TrafficLinkName
	local nodes: { any }, known: { [any]: any } = {}, {}
	for _, d in folder:GetDescendants() :: { any } do
		local id = d:GetAttribute("Id")
		if type(id) == "number" and (d:IsA("BasePart") or d:IsA("Attachment")) then
			local frame, home = if d:IsA("BasePart") then d.CFrame else d.WorldCFrame, d.Parent
			local turn = home:GetAttribute("Turn")
			local node = {
				inst = d, at = frame.Position - frame.UpVector * height, look = frame.LookVector, speed = math.max(tonumber(d:GetAttribute("SpeedLimit")) or 50, 1),
				home = home, lane = turn == nil, turn = turn, stops = d:GetAttribute("Kind") == "Stop", to = {},
			}
			table.insert(nodes, node)
			known[d], known[id] = node, node
		end
	end
	for _, node in nodes do
		for id in string.gmatch(tostring(node.inst:GetAttribute(name) or ""), "%d+") do
			table.insert(node.to, known[tonumber(id)])
		end
		for _, c in node.inst:GetChildren() do
			if c:IsA("ObjectValue") and c.Name == name and c.Value then
				table.insert(node.to, known[c.Value])
			end
		end
	end
	return nodes, if folder:GetAttribute("DriveOn") == "Left" then -1 else 1
end

-- A spot on a lane is { a, b (the nodes it's between), f (how far from one to the other, 0 to 1), at, look, off (how far from what was asked for) }.
local function spot(a: any, b: any, f: number, off: number): any
	local d = b.at - a.at
	return { a = a, b = b, f = f, at = a.at + d * f, look = if flat(d).Magnitude > 0.01 then flat(d).Unit else flat(a.look).Unit, off = off }
end

-- The spots nearest to point q on every lane that has one within `far` studs of it, by the lane (what its nodes are in): { [home] = spot }.
-- look (optional): only going about that way.
local function spotsBy(nodes: { any }, q: any, far: number, look: any?): { [any]: any }
	local best: { [any]: any } = {}
	for _, a in nodes do
		if not a.lane or (a.at - q).Magnitude > far + 600 then
			continue
		end
		for _, b in a.to do
			local d = b.at - a.at
			if not b.lane or (look and flat(d):Dot(look) < 0.5 * flat(d).Magnitude) then
				continue
			end
			local f = math.clamp((q - a.at):Dot(d) / math.max(d:Dot(d), 1e-6), 0, 1)
			local v = a.at + d * f - q
			local off = Vector3.new(v.X, 2 * v.Y, v.Z).Magnitude
			local own = best[a.home]
			if off < far and (not own or off < own.off) then
				best[a.home] = spot(a, b, f, off)
			end
		end
	end
	return best
end
local function nearest(spots: { [any]: any }): any
	local best: any = nil
	for _, s in spots do
		best = if not best or s.off < best.off then s else best
	end
	return best
end

-- The spot `far` studs further along the lane than that one, as far as the lane goes.
local function further(s: any, far: number): any
	local a, b, f = s.a, s.b, s.f
	while true do
		local long = (b.at - a.at).Magnitude
		if f * long + far <= long or long < 1e-3 then
			return spot(a, b, if long < 1e-3 then 0 else math.max(f * long + far, 0) / long, 0)
		end
		local on: any = nil
		for _, c in if b.stops then {} else b.to do
			on = if c.lane then on or c else on
		end
		if not on then
			return spot(a, b, 1, 0)
		end
		far -= (1 - f) * long
		a, b, f = b, on, 0
	end
end

-- The way from spot `from` to spot `to`, as points; nil: none leads there. changes: vehicles may change lanes on the way.
local function wayBetween(nodes: { any }, hand: number, from: any, to: any, changes: boolean): { any }?
	if from.a == to.a and from.b == to.b and (to.f - from.f) * (to.b.at - to.a.at).Magnitude > 0.5 then
		return { from.at, to.at }
	end
	local goal = to.a
	local far: { [any]: number }, before: { [any]: any }, done: { [any]: boolean } = { [from.b] = 0 }, {}, {}
	-- (a heap: the nearest first)
	local heap: { any } = { { 0, from.b } }
	local function push(cost: number, node: any)
		local i = #heap + 1
		while i > 1 and heap[i // 2][1] > cost do
			heap[i] = heap[i // 2]
			i //= 2
		end
		heap[i] = { cost, node }
	end
	local function pop(): any
		local top, last = heap[1], table.remove(heap) :: any
		if #heap > 0 then
			local i = 1
			while 2 * i <= #heap do
				local down = if 2 * i < #heap and heap[2 * i + 1][1] < heap[2 * i][1] then 2 * i + 1 else 2 * i
				if heap[down][1] >= last[1] then
					break
				end
				heap[i] = heap[down]
				i = down
			end
			heap[i] = last
		end
		return top
	end
	-- (the nodes of the lanes beside a lane, going the same way: those next to it by number. Only where cars do move over: see besideOf and tellAll in
	-- DriverLanes. room: how long a lane is, less what's too near to its stop line)
	local byHome: { [any]: { any } }, sides: { [any]: { any } }, room: { [any]: number } = {}, {}, {}
	for _, node in if changes then nodes else {} do
		local home = node.home
		if node.lane then
			byHome[home] = byHome[home] or {}
			table.insert(byHome[home], node)
			room[home] = (room[home] or 0) - (if node.stops then 60 else 0)
			for _, after in node.to do
				room[home] += if after.home == home then (after.at - node.at).Magnitude else 0
			end
		end
	end
	local function beside(home: any): { any }
		if not sides[home] then
			local list, n = {}, home:GetAttribute("Lane")
			local free = type(n) == "number" and home.Parent and not (home:GetAttribute("TurnLane") or home.Parent:GetAttribute("SolidLines"))
			for _, other in if free then home.Parent:GetChildren() else {} do
				local m = other:GetAttribute("Lane")
				if type(m) == "number" and math.abs(m - n) == 1 and (room[other] or 0) > 90 and not other:GetAttribute("TurnLane")
					and other:GetAttribute("Direction") == home:GetAttribute("Direction") and other:GetAttribute("Kind") == home:GetAttribute("Kind") then
					table.move(byHome[other] or {}, 1, #(byHome[other] or {}), #list + 1, list)
				end
			end
			sides[home] = list
		end
		return sides[home]
	end
	-- (from the first stop to the end of its lane, or to the other stop in the lane beside: whether there's room to move over in between)
	local first: { [any]: boolean }, on: any, left, ahead_ = {}, from.b, (from.b.at - from.at).Magnitude, (to.at - from.at):Dot(from.look)
	while changes and on and not first[on] do
		first[on] = true
		local after: any = nil
		for _, other in on.to do
			after = if other.home == on.home then other else after
		end
		left += if after then (after.at - on.at).Magnitude elseif on.stops then -60 else 0
		on = after
	end
	local function fits(node: any, other: any): boolean
		return not first[node] or (if other.home == goal.home and ahead_ > 0 then ahead_ else left) > ROOM
	end
	local across = if hand < 0 then "Right" else "Left"
	while #heap > 0 do
		local top = pop()
		local cost, node = top[1], top[2]
		if done[node] then
			continue
		end
		done[node] = true
		if node == goal then
			break
		end
		local function reach(other: any, seconds: number)
			if not done[other] and cost + seconds < (far[other] or math.huge) then
				far[other], before[other] = cost + seconds, node
				push(cost + seconds, other)
			end
		end
		for _, other in node.to do
			local seconds = (other.at - node.at).Magnitude / node.speed
			if other.turn and not node.turn then
				seconds += (if other.turn == "UTurn" then BACK elseif other.turn == across then ACROSS else 1) + (if node.stops then LINE else 0)
			end
			reach(other, seconds)
		end
		for _, other in if changes and node.lane and not node.stops then beside(node.home) else {} do
			local v = other.at - node.at
			local ahead = v:Dot(node.look)
			if ahead > 25 and ahead < 80 and (v - node.look * ahead).Magnitude < 40 and fits(node, other) then
				reach(other, CHANGE + ahead / node.speed)
			end
		end
	end
	if not done[goal] then
		return nil
	end
	local points, node = { to.at }, goal
	while node do
		table.insert(points, 1, node.at)
		node = before[node]
	end
	table.insert(points, 1, from.at)
	return points
end

--------------------------------------------------------------------------------
-- Stops
--------------------------------------------------------------------------------

local LENGTH = { ["Bus Stop"] = "BusStopLength", ["Tram Stop"] = "TramStopLength" }

-- Half as long as stop rec (see AddOns) is.
local function halfOf(rec: any): number
	return (tonumber(rec.settings[LENGTH[rec.name]]) or DEFAULTS[LENGTH[rec.name]]) / 2
end

-- Where the front of a bus stands at bus stop rec: on the outermost lane of its road, going the way traffic goes on its side; nil: no lane with
-- nodes goes past it. And where the stop's middle is on that lane. (As DriverRoutes finds it.)
local function byStop(nodes: { any }, hand: number, rec: any): (any, any)
	local list, near, least = spotsBy(nodes, rec.points[1], 90), nil :: any, math.huge
	for home, s in list do
		local off = s.off + (if rec.moved or home:GetAttribute("RoadId") == rec.host then 0 else 1000)
		if off < least then
			near, least = s, off
		end
	end
	if not near then
		return nil, nil
	end
	local home = near.a.home
	local road, direction = home.Parent, home:GetAttribute("Direction")
	local out, oneWay = hand, true
	for _, other in road:GetChildren() do
		oneWay = oneWay and (other:GetAttribute("Direction") or direction) == direction
	end
	local was = if type(rec.at) == "table" then rec.at[1] else nil
	if oneWay and type(was) == "table" and type(was.x) == "number" then
		out = if was.x < 0 then -1 else 1
	end
	local best, most = near, -math.huge
	for other, s in list do
		local v = s.at - near.at
		local side = (v.Z * near.look.X - v.X * near.look.Z) * out
		if other.Parent == road and other:GetAttribute("Direction") == direction and math.abs(v:Dot(near.look)) < 4 and side > most then
			best, most = s, side
		end
	end
	return further(best, halfOf(rec) - 1), best
end

-- A stop as it's kept (see DriverRoutes), at spot s; of stop rec, if it's one.
local function kept(s: any, rec: any?): any
	if rec and rec.name == "Bus Stop" then
		return { id = rec.id }
	end
	local at, look = s.at, s.look
	if rec then
		local frame = rec.model:GetPivot()
		at, look = frame:PointToObjectSpace(at), frame:VectorToObjectSpace(look)
	end
	local function short(n: number, to: number): number
		return math.round(n * to) / to
	end
	return {
		id = rec and rec.id, x = short(at.X, 100), y = short(at.Y, 100), z = short(at.Z, 100), lookX = short(look.X, 1000), lookZ = short(look.Z, 1000),
	}
end

-- Where a stop that's kept so is now, and what it's called; nil: it's gone.
local function found(nodes: { any }, hand: number, one: any, recs: any): (any, string?)
	if one.id == nil then
		return nearest(spotsBy(nodes, Vector3.new(one.x, one.y, one.z), NEAR, Vector3.new(one.lookX, 0, one.lookZ))), nil
	end
	local rec = recs[one.id]
	if not rec then
		return nil, nil
	end
	local name = rec.settings[string.gsub(rec.name, " ", "") .. "Name"]
	local called = string.format("the %s%s", string.lower(rec.name), if type(name) == "string" and name ~= "" then " '" .. name .. "'" else "")
	if one.x == nil then
		return (byStop(nodes, hand, rec)), called
	end
	local frame = rec.model:GetPivot()
	return nearest(spotsBy(nodes, frame * Vector3.new(one.x, one.y, one.z), NEAR, frame:VectorToWorldSpace(Vector3.new(one.lookX, 0, one.lookZ)))), called
end

-- What was clicked, as a stop that can be kept: a bus or tram stop (or the lane right beside a bus stop), or else the lane there.
local function clicked(nodes: { any }, hand: number, hit: any): any
	-- (a copy of a stop that has no id of its own yet can't be told from the other by it: it's kept by where it is)
	local function own(rec: any): any
		return if rec.model:GetAttribute(RoadData.ID_ATTR) == rec.id then rec else nil
	end
	local rec = AddOns.selected({ hit.Instance }, "stop")[1]
	if rec and rec.name == "Station" then
		error("That's a railway station: cars can't stop there. Click a bus stop, or a lane of a road.", 0)
	elseif rec and rec.name == "Tram Stop" then
		local s = nearest(spotsBy(nodes, hit.Position, BESIDE))
		if not s then
			error("No lane with traffic nodes goes past that tram stop.", 0)
		end
		local middle = spotsBy(nodes, rec.points[1], 1000, s.look)[s.a.home] or s
		return kept(further(middle, halfOf(rec) - 1), own(rec))
	elseif rec then
		local s = byStop(nodes, hand, rec)
		if not s then
			error("No lane with traffic nodes goes past that bus stop.", 0)
		end
		return kept(s, own(rec))
	end
	local s = nearest(spotsBy(nodes, hit.Position, NEAR))
	if not s then
		error("Click a lane of a road, or a bus stop beside one. (Intersections and roundabouts can't have a stop.)", 0)
	end
	for _, other in AddOns.stored("stop") do
		if other.name == "Bus Stop" and (other.points[1] - hit.Position).Magnitude < halfOf(other) + 60 and own(other) then
			local _, middle = byStop(nodes, hand, other)
			if middle and middle.a.home == s.a.home and (middle.at - s.at).Magnitude < halfOf(other) then
				return kept(s, other)
			end
		end
	end
	return kept(s, nil)
end

--------------------------------------------------------------------------------
-- What's shown of a route in the viewport
--------------------------------------------------------------------------------

local LINE_COLOR, BACK_COLOR, STOP_COLOR = Color3.fromRGB(0, 200, 255), Color3.fromRGB(120, 150, 170), Color3.fromRGB(255, 140, 0)
-- which of the seven strokes of a digit each has: across the top, the middle and the bottom (t, c, b); down on the left (l, m: the upper and the
-- lower one) and on the right (r, n)
local DIGITS = {
	["0"] = "tblmrn", ["1"] = "rn", ["2"] = "tcbrm", ["3"] = "tcbrn", ["4"] = "clrn", ["5"] = "tcbln", ["6"] = "tcblmn", ["7"] = "trn", ["8"] = "tcblmrn",
	["9"] = "tcblrn",
}
local STROKES: { [string]: any } = {
	t = { 0, -2, true }, c = { 0, 0, true }, b = { 0, 2, true }, l = { -1, -1 }, m = { -1, 1 }, r = { 1, -1 }, n = { 1, 1 },
}

-- The marks there now. They're in CoreGui: in no place's files or undo steps, and seen through everything.
local marks: any = nil
local function unmark()
	if marks then
		marks:Destroy()
		marks = nil
	end
end
-- Hides them, whatever they are, or shows them again: the panel has been closed, or opened.
function Routes.hide(hidden: boolean)
	if marks then
		marks.Parent = if hidden then nil else game:GetService("CoreGui")
	end
end

-- Shows stops (spots, in order), each as a ball with its number lying before it, and the ways between them (lists of points; the last one, back to
-- the first stop, in another color) as lines.
local function mark(spots: { any }, ways: { [number]: any })
	unmark()
	local folder = Instance.new("Folder")
	folder.Name = "RoadBuilderRouteMarks"
	local function show(class: string, color: any, cf: any, over: number): any
		local shape: any = Instance.new(class)
		shape.Adornee = workspace.Terrain
		shape.AlwaysOnTop = true
		shape.ZIndex = over
		shape.Color3 = color
		shape.Transparency = 0.2
		shape.CFrame = cf
		shape.Parent = folder
		return shape
	end
	local up = Vector3.new(0, 1, 0)
	for i, points in ways do
		-- (in no more pieces than Studio can show well)
		local each = math.max(#points // 250, 1)
		for k = 1, #points - 1, each do
			local a, b = points[k] + up, points[math.min(k + each, #points)] + up
			if (b - a).Magnitude > 0.05 then
				show("BoxHandleAdornment", if i >= #spots then BACK_COLOR else LINE_COLOR, CFrame.lookAt((a + b) / 2, b), 1).Size =
					Vector3.new(0.8, 0.2, (b - a).Magnitude + 0.4)
			end
		end
	end
	for i, s in spots do
		show("SphereHandleAdornment", STOP_COLOR, CFrame.new(s.at + up), 2).Radius = 1.6
		-- (its number, past the ball, as those driving there would read it)
		local text = tostring(i)
		local frame = CFrame.lookAt(s.at + up * 1.2 + s.look * 8, s.at + up * 1.2 + s.look * 9)
		for k = 1, #text do
			for stroke in string.gmatch(DIGITS[string.sub(text, k, k)], "%a") do
				local at = STROKES[stroke]
				local x = (k - (#text + 1) / 2) * 6.2
				show("BoxHandleAdornment", Color3.new(1, 1, 1), frame * CFrame.new(x + at[1] * 2, 0, at[2] * 2), 3).Size =
					if at[3] then Vector3.new(4.9, 0.2, 0.9) else Vector3.new(0.9, 0.2, 4.9)
			end
		end
	end
	folder.Parent = game:GetService("CoreGui")
	marks = folder
end
if PluginRef.plugin then
	PluginRef.plugin.Unloading:Connect(unmark)
end

--------------------------------------------------------------------------------
-- Making one
--------------------------------------------------------------------------------

-- The stops clicked so far, as they're kept; and the ways found between them, by the two places each is between (so that a click needn't look for
-- those again; they're all looked for anew before a route's kept).
local stops: { any } = {}
local legs: { [string]: any } = {}

-- Whether two kept stops are the same.
local function same(a: any, b: any): boolean
	if a.id ~= nil or b.id ~= nil then
		return a.id == b.id and math.abs((a.lookX or 0) - (b.lookX or 0)) + math.abs((a.lookZ or 0) - (b.lookZ or 0)) < 1
	end
	return Vector3.new(a.x - b.x, a.y - b.y, a.z - b.z).Magnitude < 6
end

-- Looks up stops `list` and the ways between them: spots, ways (the last one back to the first, if there is one), how long it all is, whether it
-- comes back, and what each stop is called ("": a place). An error that names the first stop that's gone, or that no way leads to. clicking
-- (optional): { nodes, hand } as they've just been read, for a click: ways found before are good enough. anyhow (optional): with changes of lanes,
-- too, whatever Lane Changes is.
local function plan(list: { any }, clicking: any?, anyhow: boolean?): ({ any }, { [number]: any }, number, boolean, { string })
	local nodes, hand
	if clicking then
		nodes, hand = clicking[1], clicking[2]
	else
		nodes, hand = readNodes()
		legs = {}
	end
	local recs = AddOns.stored("stop")
	local spots, ways, names, long = {}, {} :: { [number]: any }, {}, 0
	for i, one in list do
		local s, called = found(nodes, hand, one, recs)
		if not s then
			error(string.format("Stop %d%s isn't there any more, or no lane with traffic nodes goes past it now. Press New Route and click the stops again.", i,
				if called then " (" .. called .. ")" else ""), 0)
		end
		spots[i], names[i] = s, called or ""
	end
	local changes = anyhow or S.TrafficLaneChanges ~= "Never"
	for i = 1, if #spots > 1 then #spots else 0 do
		local to = i % #spots + 1
		local key = string.format("%.1f %.1f %.1f %.1f %d %s", spots[i].at.X, spots[i].at.Z, spots[to].at.X, spots[to].at.Z, #nodes, tostring(changes))
		local way = legs[key] or wayBetween(nodes, hand, spots[i], spots[to], changes)
		legs[key] = way
		if not way and to > i then
			local text = string.format("No way leads from stop %d to stop %d%s: vehicles keep to their lane, and none of the turns they can take from there leads "
				.. "to it. Click it on another lane or on the other side of the road, or put a stop in between.", i, to,
				if names[to] ~= "" then " (" .. names[to] .. ")" else "")
			if not changes and wayBetween(nodes, hand, spots[i], spots[to], true) then
				text ..= " Or set Lane Changes to Now And Then: vehicles change lanes on their way then."
			end
			error(text, 0)
		end
		ways[i] = way
		for k = 2, if way then #way else 0 do
			long += ((way :: any)[k] - (way :: any)[k - 1]).Magnitude
		end
	end
	return spots, ways, long, #spots < 2 or ways[#spots] ~= nil, names
end

-- What there's to say of a route that's just been kept (spots, ways: see plan) to whoever presses Play next, if its vehicles have to change lanes on
-- the way: whether the driving script in the place has them do that. "": nothing.
local function lanesNote(spots: { any }, ways: { [number]: any }): string
	local driver = TrafficScript.find()
	if S.TrafficLaneChanges == "Never" or not driver or TrafficScript.old() ~= "" or (driver:GetAttribute("LaneChanges") or "Never") ~= "Never" then
		return ""
	end
	local nodes, hand = readNodes()
	for i in ways do
		if not wayBetween(nodes, hand, spots[i], spots[i % #spots + 1], false) then
			return "Its vehicles have to change lanes on the way, which the traffic script here doesn't have them do yet: press Update Traffic Script, then Play."
		end
	end
	return ""
end

-- Adds what was clicked in the viewport (hit: a RaycastResult) to the route being made, as its next stop.
function Routes.click(ui: any, hit: any)
	local nodes, hand = readNodes()
	local one = clicked(nodes, hand, hit)
	local n = #stops
	if n > 0 and same(stops[n], one) then
		error("That's the stop you've just clicked: click where they go next.", 0)
	elseif n > 1 and same(stops[1], one) then
		ui.setStatus(string.format("That's the first stop again: a route comes back to it by itself. It has %d stops now. Click the next stop, or press "
			.. "Finish Route.", n))
		return
	end
	local list = table.clone(stops)
	table.insert(list, one)
	local spots, ways, _, round, names = plan(list, { nodes, hand })
	stops = list
	mark(spots, ways)
	ui.setStatus(string.format("Stop %d: %s. %s%s", n + 1, if names[n + 1] ~= "" then names[n + 1] else "a place on the road",
		if n == 0 then "Click the next one, in the order they're driven to." else "Click the next stop, or press Finish Route.",
		if round then "" else " (No way leads from there back to the first one yet.)"))
end

-- How many stops have been clicked for it so far.
function Routes.making(): number
	return #stops
end

-- Forgets them.
function Routes.cancel(ui: any)
	local n = #stops
	stops, legs = {}, {}
	unmark()
	if n > 0 then
		ui.setStatus(string.format("Dropped the route you were making (%d stop%s).", n, if n == 1 then "" else "s"))
	end
end

-- (they're kept now)
local function finished(ui: any)
	stops, legs = {}, {}
	unmark()
	if ui.placing and ui.placing() and ui.setPlacing then
		ui.setPlacing(nil)
	end
end

--------------------------------------------------------------------------------
-- Those there are
--------------------------------------------------------------------------------

local function folderOf(): any
	for _, d in workspace:GetChildren() :: { any } do
		if d:GetAttribute(MARK) ~= nil then
			return d
		end
	end
	local own: any = workspace:FindFirstChild(FOLDER)
	return if own and own:IsA("Folder") then own else nil
end
local function routeOf(name: string): any
	local folder = folderOf()
	for _, d in if folder then folder:GetChildren() else {} do
		if d:IsA("Configuration") and d.Name == name then
			return d
		end
	end
	return nil
end
-- The one of that name; an error if there's none.
local function theRoute(name: any): any
	local route = if type(name) == "string" and name ~= "" then routeOf(name) else nil
	if not route then
		error(if #Routes.names() == 0 then "There are no routes yet: press New Route and click its stops." else "Pick one of the routes in the list first.", 0)
	end
	return route
end

-- Their names, in order (Route 2 before Route 10).
function Routes.names(): { string }
	local list, folder = {}, folderOf()
	for _, d in if folder then folder:GetChildren() else {} do
		if d:IsA("Configuration") and not table.find(list, d.Name) then
			table.insert(list, d.Name)
		end
	end
	local function key(name: string): string
		return (string.gsub(string.lower(name), "%d+", function(n: string): string
			return string.rep("0", 12 - #n) .. n
		end))
	end
	table.sort(list, function(a: string, b: string): boolean
		local x, y = key(a), key(b)
		return if x ~= y then x < y else a < b
	end)
	return list
end

-- What the panel asks for, checked: { name, vehicles, model, dwell }. The car model has to be among those there are (with none there yet: any).
local function wanted(): any
	local model = string.match(S.RouteModel, "^%s*(.-)%s*$") or ""
	local folder = TrafficCars.folder(S)
	if model ~= "" and folder then
		local names, own = {}, nil :: string?
		for _, d in folder:GetDescendants() do
			if d:IsA("Model") and not d:FindFirstAncestorWhichIsA("Model") then
				own = if string.lower(d.Name) == string.lower(model) then d.Name else own
				table.insert(names, d.Name)
			end
		end
		if not own then
			table.sort(names)
			error(string.format("There's no car model named '%s' in ServerStorage > %s%s. Leave Car Model empty for any bus.", model, folder.Name,
				if #names > 0 then " (there are: " .. table.concat(names, ", ") .. ")" else ""), 0)
		end
		model = own :: string
	end
	return {
		name = string.match(S.RouteName, "^%s*(.-)%s*$") or "", vehicles = math.clamp(math.round(S.RouteVehicles), 1, 50), model = model,
		dwell = math.clamp(S.RouteDwell, 0, 600),
	}
end
local function write(route: any, want: any)
	route:SetAttribute("Vehicles", want.vehicles)
	route:SetAttribute("Model", want.model)
	route:SetAttribute("Dwell", want.dwell)
end

local function counted(n: number, one: string): string
	return string.format("%d %s%s", n, one, if n == 1 then "" else "s")
end
local ENDS = " No way leads from the last stop back to the first, so each vehicle ends there and another one starts at the first. For them to come round "
	.. "again, add stops along a way back."

-- Keeps the route being made, with the panel's settings, as one undo step.
function Routes.finish(ui: any)
	local list = stops
	if #list < 2 then
		error(if #list == 0 then "Click the route's stops first: press New Route, then click them in order."
			else "A route needs at least two stops: click another one.", 0)
	end
	local spots, ways, long, round = plan(list)
	local want = wanted()
	if want.name ~= "" and routeOf(want.name) then
		error(string.format("There's a route named '%s' already: type another Route Name, or delete that one first. The stops you've clicked are still "
			.. "there.", want.name), 0)
	end
	local n = 1
	while want.name == "" do
		want.name = if routeOf("Route " .. n) then "" else "Route " .. n
		n += 1
	end
	ui.record("Make Route", function()
		local folder = folderOf()
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = FOLDER
			folder:SetAttribute(MARK, 1)
			folder.Parent = workspace
		end
		local route = Instance.new("Configuration")
		route.Name = want.name
		write(route, want)
		route:SetAttribute("Loop", round)
		route:SetAttribute("Stops", HttpService:JSONEncode(list))
		route.Parent = folder
	end)
	Routes.count += 1
	finished(ui)
	local driver, lanes = TrafficScript.find(), lanesNote(spots, ways)
	ui.setStatus(string.format("Made the route '%s': %s, %d studs %s, %s on it. %s%s", want.name, counted(#list, "stop"), math.round(long),
		if round then "round" else "long", counted(want.vehicles, "vehicle"),
		if not driver then "Press Add Traffic Script (Traffic > AI Traffic), then Play to see them drive."
			elseif TrafficScript.old() ~= "" then "The traffic script here is of an older version: press Update Traffic Script, then Play."
			elseif lanes ~= "" then lanes
			else "Press Play to see them drive.",
		if round then "" else ENDS))
end

-- Gives the route of that name the panel's settings, and the stops clicked since New Route was pressed, if there are any, as one undo step.
function Routes.change(ui: any, name: string)
	local route = theRoute(name)
	local want, list, round, lanes = wanted(), if #stops > 0 then stops else nil, true, ""
	if list and #list < 2 then
		error("A route needs at least two stops: click another one, or stop making a new route to leave this one's as they are.", 0)
	elseif list then
		local spots, ways, _, back = plan(list)
		round, lanes = back, lanesNote(spots, ways)
	end
	local to = if want.name == "" then route.Name else want.name
	if to ~= route.Name and routeOf(to) then
		error(string.format("There's another route named '%s' already: type another Route Name.", to), 0)
	end
	ui.record("Change Route", function()
		if route.Name ~= to then
			route.Name = to
		end
		write(route, want)
		if list then
			route:SetAttribute("Loop", round)
			route:SetAttribute("Stops", HttpService:JSONEncode(list))
		end
	end)
	if list then
		finished(ui)
	end
	ui.setStatus(string.format("Changed the route '%s'%s: %s, %s, %g seconds at each stop%s.%s", name, if to ~= name then " (it's '" .. to .. "' now)" else "",
		counted(want.vehicles, "vehicle"), if want.model ~= "" then "each a " .. want.model else "any bus", want.dwell,
		if list then ", with the " .. counted(#list, "stop") .. " you've clicked" else "",
		(if lanes ~= "" then " " .. lanes else "") .. (if round then "" else ENDS)))
end

-- Takes the route of that name away, as one undo step.
function Routes.remove(ui: any, name: string)
	local route = theRoute(name)
	ui.record("Delete Route", function()
		local folder = route.Parent
		route.Parent = nil
		if folder and #folder:GetChildren() == 0 then
			folder.Parent = nil
		end
	end)
	if #stops == 0 then
		unmark()
	end
	ui.setStatus(string.format("Deleted the route '%s'. (Ctrl+Z brings it back.)", name))
end

-- Puts the settings of the route of that name on the panel, and shows it in the viewport (nil: hides it again).
function Routes.show(ui: any, name: string?)
	if #stops > 0 then
		return -- (the one being made is shown)
	end
	unmark()
	if name == nil then
		return
	end
	local route = theRoute(name)
	for key, attribute in { RouteVehicles = "Vehicles", RouteModel = "Model", RouteDwell = "Dwell" } do
		local value = route:GetAttribute(attribute)
		if Config.fits(key, value) then
			S[key] = value
		end
	end
	S.RouteName = route.Name
	Config.save()
	for _, key in { "RouteName", "RouteVehicles", "RouteModel", "RouteDwell" } do
		if ui.refreshField and ui.refreshField[key] then
			ui.refreshField[key]()
		end
	end
	local ok, list = pcall(HttpService.JSONDecode, HttpService, route:GetAttribute("Stops"))
	local spots, ways = plan(if ok and type(list) == "table" then list else {}, nil, true)
	mark(spots, ways)
	ui.setStatus(string.format("The route '%s' has %s. Its settings are on the panel now.", name, counted(#spots, "stop")))
end

--------------------------------------------------------------------------------
-- The example script
--------------------------------------------------------------------------------

Routes.EXAMPLE = [==[
--[[
	What your own scripts can do with the AI traffic: an example from Road Builder. It's turned off: to try it, turn it on in its Properties
	(Enabled, or Disabled in older versions of Studio), and press Play. Take the pieces you need into scripts of your own. Everything there is,
	and all it can be given, is explained at the top of the ModuleScript named Traffic, in the traffic script.
]]

local ServerScriptService = game:GetService("ServerScriptService")
local Traffic = require(ServerScriptService:WaitForChild("@DRIVER@"):WaitForChild("Traffic"))

-------------------- Being told what happens --------------------

Traffic.CarAdded:Connect(function(model)
	print(model.Name .. " has come. There are " .. #Traffic.Cars() .. " cars now.")
end)
Traffic.CarRemoved:Connect(function(model, why)
	print(model.Name .. " is gone: " .. why) -- "End" (of its road), "Stuck", "Fewer", "Removed", ...
end)

-- Vehicles of a route (Traffic > AI Cars > Routes) stop at its stops. stop has Route, Number, Name, Position and Model (the bus stop).
Traffic.StoppedAt:Connect(function(model, stop)
	print(model.Name .. " stands at " .. stop.Name .. " of " .. stop.Route) -- (open its doors here, say)
end)
Traffic.LeftStop:Connect(function(model, stop)
	print(model.Name .. " drives on from " .. stop.Name)
end)

-- (only with Stop After A Crash turned on)
Traffic.Crashed:Connect(function(model, by)
	print(model.Name .. " was hit by " .. (if by then by.Name else "something"))
end)

-------------------- A car of your own --------------------

-- The lane nearest to a place: which road it's on, right where, which way it goes, and how fast one may drive there.
local lane = Traffic.Lane(Vector3.new(0, 0, 0))
if lane then
	print("The nearest lane is on " .. lane.Road .. ", " .. lane.SpeedLimit .. " studs a second")

	-- A car there, driving to another place. Without At it comes in anywhere, without Model it's any of the car models. Others:
	-- Traffic.Spawn({ Model = "City Bus", Route = "Route 1" }), Traffic.Spawn({ Road = "Main Street" })
	local taxi, why = Traffic.Spawn({ At = lane.Position, To = lane.Position + lane.Direction * 300 })
	if taxi then
		Traffic.SetSpeed(taxi, 80) -- a little slower than the others (percent)
		Traffic.Arrived:Connect(function(model, place)
			if model == taxi then
				Traffic.Stop(taxi, 10) -- it stands there for 10 seconds (without a number: until Traffic.Go(taxi))
				task.wait(10)
				local onItsWay = Traffic.GoTo(taxi, lane.Position) -- and back; false: no way leads there
				print(if onItsWay then "The taxi drives back." else "The taxi can't get back.")
			end
		end)
	else
		print("No car could come in: " .. why)
	end
end

-------------------- Roads, lights and sirens --------------------

-- Take away the two dashes in front of what you'd like to try, and put in names and places of your game's.

-- Traffic.CloseRoad("Main Street", true)           -- nobody drives into it any more; false opens it again
-- Traffic.SetBusy("Main Street", 30)               -- less traffic there than elsewhere (percent)
-- Traffic.SetLight(Vector3.new(0, 0, 40), "Red")   -- cars wait at the stop line there; "Green", or nil: as if there were no light

-- for _, model in Traffic.Cars() do
--     if model:GetAttribute("Kind") == "Emergency" then
--         Traffic.SetSiren(model, true)            -- the others make way for it
--     end
-- end
-- Traffic.Remove(Traffic.Cars()[1])                -- takes a car away
]==]

-- Puts the example script in ServerScriptService, turned off, as one undo step.
function Routes.script(ui: any)
	local driver = TrafficScript.find()
	local source = string.gsub(Routes.EXAMPLE, "@DRIVER@", function(): string
		return if driver then driver.Name elseif S.TrafficScriptName ~= "" then S.TrafficScriptName else DEFAULTS.TrafficScriptName
	end)
	local made: any = nil
	ui.record("Insert Example Script", function()
		made = Instance.new("Script")
		made.Name = "TrafficExample"
		made.Disabled = true
		local ok = pcall(function()
			made.Source = source
		end)
		if not ok then
			error("Studio didn't let Road Builder write the script: allow Script Injection for it (Plugins tab > Manage Plugins), then try again.", 0)
		end
		-- (one that's there and wasn't changed makes way; one that was stays)
		for _, d in ServerScriptService:GetChildren() :: { any } do
			if d:IsA("Script") and d.Name == made.Name and d.Source == source then
				d.Parent = nil
			end
		end
		made.Parent = ServerScriptService
	end)
	Config.Selection:Set({ made })
	ui.setStatus("Put in the example script (ServerScriptService > TrafficExample), turned off. Open it to read what your own scripts can do with the "
		.. "traffic." .. (if driver then "" else " It needs the traffic script: press Add Traffic Script (Traffic > AI Traffic)."))
end

return Routes
