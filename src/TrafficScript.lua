--[[
	TrafficScript: The script that drives car models along the traffic nodes in a game (AI Traffic tab): SOURCE is what it says;
	find() is the one in the place, add(set) puts one in ServerScriptService with its settings as attributes, remove() takes it
	away. Studio asks before it lets a plugin write scripts (Script Injection); without that, add says so. None of them records an
	undo step: whoever calls them does.
]]

local TrafficScript: any = {}

TrafficScript.SOURCE = [==[
--[[
	Drives cars along the traffic nodes on your roads. Road Builder put it here (AI Traffic tab); it starts with the game.

	THE CARS are copies of the Models in a folder in ServerStorage: put in as many different ones as you like. A car's front is the
	front of its pivot (Model tab > Edit Pivot), and it stands on the lowest part of it you can see, its wheels. That's all it needs:
	scripts and joints in it are left out, and its parts are held together here. A character in it, as a driver, stays as it is. A model
	with the attribute Bus = true, or with "bus" in its name, may use bus lanes.

	THE SETTINGS are this script's attributes (at the bottom of the Properties window). Change them in Studio, or from another script
	while the game runs:
		Enabled          false takes all cars away, true brings them back
		MaxCars          how many drive at once
		SpeedPercent     how fast they go, in percent of each road's speed limit
		Gap              how much room they leave to the car in front when they stand, in studs
		StopForPlayers   whether they stop for a player in their way
		MoveBy           "Physics": forces pull them along, which looks smoothest to players; "Anchored": they're put in place every
		                 frame, and nothing can hold them up
		CarsFolder       the name of the folder with the car models
		Acceleration     how briskly they speed up, and
		Braking          how hard they brake when they have to (both in studs a second, every second)
		HideNodes        whether the nodes are invisible while the game runs

	TRAFFIC LIGHTS that Road Builder made (Traffic Lights tab) hold cars by themselves. For lights of your own: the nodes at stop lines
	have the attribute Kind = "Stop". Set an attribute named Stop on one: true holds its lane (red), false lets it go (green: nobody
	stops at the line first). Without that attribute cars go by what's painted: they stop at a stop line, give way at a yield line,
	and go first where there's neither.

	HOW IT WORKS: the nodes are read once, as the game starts, and joined into ways: a piece of a lane, or one way through an
	intersection. Where two ways cross or run together, cars on both would hit each other: a car takes that place before it drives in,
	and gives it back once it's out. Many times a second each car looks along the way it has chosen: how fast it may go, who's in
	front, and whether the next such place is free.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

-- More to change, that's no attribute. Distances are in studs, times in seconds.
local SIDEWAYS = 12 -- how hard a bend may push a car sideways (studs a second, every second): less, and bends are taken slower
local HEADWAY = 1 -- how long after the car in front they come by, besides Gap
local PATIENCE = 10 -- how long a car waits for others before they have to let it in
local STUCK = 60 -- a car that stood this long for no reason is taken away, and another one comes elsewhere
local FULL = 0.7 -- how much of a roundabout cars may take up (with their gaps) before nobody else drives in: it'd lock up
local LINE = 1 -- how far before a stop line they stop
local LONG = 22 -- cars longer than this (buses, trucks) need more room in bends
local EASE = 0.6 -- how much of Braking they use for what they see coming
local SIGHT = 300 -- how far ahead they choose their way
local LEVEL = 8 -- ways further apart than this in height are on different levels
local STEP = 2 -- how far apart the points are that a way is kept as
local WHEELS = 0.15 -- how far from its ends a car's wheels are, as a share of its length

local set = {
	Enabled = true, MaxCars = 25, SpeedPercent = 100, Gap = 8, StopForPlayers = true, MoveBy = "Physics", CarsFolder = "TrafficCars",
	Acceleration = 18, Braking = 30, HideNodes = true,
}
local LEAST = { MaxCars = 0, SpeedPercent = 1, Gap = 2, Acceleration = 1, Braking = 2 }
local function readSettings()
	for name, value in set do
		local given = script:GetAttribute(name)
		if type(given) == type(value) and given == given then
			set[name] = if LEAST[name] then math.clamp(given, LEAST[name], 1000) else given
		end
	end
	set.MaxCars = math.floor(set.MaxCars)
end

local said = {}
local function say(text) -- (each thing once)
	if not said[text] then
		said[text] = true
		warn("AI Traffic: " .. text .. " (Road Builder > AI Traffic tab)")
	end
end

local rested = os.clock()
local function rest() -- (work that takes long is spread over several frames, so that it doesn't hold up the game)
	if os.clock() - rested > 0.02 then
		task.wait()
		rested = os.clock()
	end
end

-------------------- The nodes --------------------

local top, crossings = nil, {}
for _, d in workspace:GetDescendants() do
	if d:GetAttribute("RoadBuilderTraffic") and d:GetAttribute("Links") then
		top = top or d
	elseif d.Name == "LevelCrossing" and d:IsA("Model") then
		table.insert(crossings, d)
	end
end
if not top then
	return say("no cars drive, as there are no traffic nodes in the Workspace. Put them on your roads first")
elseif top:GetAttribute("Links") == "None" then
	return say("no cars drive, as the traffic nodes have no links to tell which comes after which. Make them again with Link Nodes By set "
		.. "to Object Values or Attributes")
end

local nodes, known, arms = {}, {}, {} -- (known: by instance, and by Id as text; arms: the intersections where roads come to a roundabout)
local height, linkName = top:GetAttribute("NodeHeight") or 0, top:GetAttribute("LinkName") or "Next"
for _, d in top:GetDescendants() do
	local id, home = d:GetAttribute("Id"), d.Parent
	if id and (d:IsA("BasePart") or d:IsA("Attachment")) then
		while home ~= top and not (home:GetAttribute("Turn") or home:GetAttribute("Lane")) do
			home = home.Parent
		end
		local frame = if d:IsA("BasePart") then d.CFrame else d.WorldCFrame
		local node = {
			inst = d, home = home, turn = home:GetAttribute("Turn"), junction = d:GetAttribute("Junction") or home:GetAttribute("Junction"),
			bus = home:GetAttribute("Kind") == "Bus", kind = d:GetAttribute("Kind"), control = d:GetAttribute("Control"),
			limit = math.max(d:GetAttribute("SpeedLimit") or 50, 1), at = frame.Position - frame.UpVector * height, -- (at: on the road)
			look = frame.LookVector, up = frame.UpVector, to = {}, from = {},
		}
		table.insert(nodes, node)
		known[d], known[tostring(id)] = node, node
		if node.turn == "Enter" or node.turn == "Exit" then
			arms[node.junction or ""] = true
		end
	end
end
for _, node in nodes do
	if arms[node.junction or ""] and node.turn == "Straight" then
		node.turn = nil -- (on round a roundabout is a lane like any other, that others join and leave)
	end
	local function link(other)
		if other and other ~= node and not table.find(node.to, other) then
			table.insert(node.to, other)
			table.insert(other.from, node)
		end
	end
	for id in string.gmatch(tostring(node.inst:GetAttribute(linkName) or ""), "%d+") do
		link(known[id])
	end
	for _, c in node.inst:GetChildren() do
		link(if c:IsA("ObjectValue") and c.Name == linkName and c.Value then known[c.Value] else nil)
	end
end

-------------------- The ways: stretches from one node to another with no choice in between --------------------

-- Whether ways begin and end at a node: lanes part or run together there, cars may have to stop, or a lane comes to an intersection.
local function parts(node)
	local before, after = node.from[1], node.to[1]
	return #node.to ~= 1 or #node.from ~= 1 or node.kind == "Stop"
		or (if node.turn then before.turn ~= nil and before.home ~= node.home else before.turn ~= nil or after.turn ~= nil)
end

local ways, byStart, byEnd = {}, {}, {} -- (byStart, byEnd: lists of them, by the node they begin or end at)

-- Works out what follows from a way's points.
local function measure(way)
	way.length, way.sharpest, way.far, way.bend, way.lo, way.hi = 0, 0, {}, {}, way.at[1], way.at[1]
	for i, p in way.at do
		way.length += if i > 1 then (p - way.at[i - 1]).Magnitude else 0
		way.far[i], way.lo, way.hi, way.bend[i] = way.length, way.lo:Min(p), way.hi:Max(p), 0
	end
	for i in way.at do
		for j = math.max(i - 6, 1), math.min(i + 6, #way.at - 1) do
			local turned = math.abs((way.heading[j + 1] - way.heading[j] + math.pi) % (2 * math.pi) - math.pi)
			way.bend[i] = math.max(way.bend[i], turned / math.max(way.far[j + 1] - way.far[j], 1))
		end
		way.sharpest = math.max(way.sharpest, way.bend[i])
	end
	way.length = math.max(way.length, 1) -- (its nodes may all be in one spot)
end

-- A way along `chain`, a list of nodes: the smooth curve that leaves each of them the way it faces. It's kept as points STEP apart at most:
-- at (where the road is), up (which way is up), heading, limit (the speed limit), far (how far along the way it is), bend (how sharply it bends
-- about there, one over the radius) and speed (how fast a car may be: see plan). lo, hi: the corners of a box round them. cars: the legs of
-- the cars on it, the first in front; comers: those of all that have chosen it (as keys).
local function newWay(chain)
	local first, last = chain[1], chain[#chain]
	local one = if #chain > 2 then chain[2] elseif first.turn then first else last
	local way = {
		first = first, last = last, turn = one.turn, junction = one.junction, bus = one.bus, at = {}, up = {}, heading = {}, limit = {},
		speed = {}, cars = {}, comers = {}, gates = {},
	}
	for i, a in chain do
		local b = chain[i + 1] or a
		local across, n = b.at - a.at, math.ceil((b.at - a.at).Magnitude / STEP)
		local out, into = a.look * across.Magnitude, b.look * across.Magnitude
		for k = 0, math.max(n - 1, 0) do
			local t = k / math.max(n, 1)
			local at = a.at + across * (3 * t ^ 2 - 2 * t ^ 3) + out * (t - 2 * t ^ 2 + t ^ 3) + into * (t ^ 3 - t ^ 2)
			local look = if k == 0 then a.look else across * (6 * t - 6 * t ^ 2) + out * (1 - 4 * t + 3 * t ^ 2) + into * (3 * t ^ 2 - 2 * t)
			local j = #way.at + 1
			way.at[j], way.up[j], way.heading[j], way.limit[j] = at, a.up:Lerp(b.up, t), math.atan2(look.X, look.Z), a.limit
		end
	end
	measure(way)
	table.insert(ways, way)
	byStart[first], byEnd[last] = byStart[first] or {}, byEnd[last] or {}
	table.insert(byStart[first], way)
	table.insert(byEnd[last], way)
end

local covered = {}
for _, loops in { false, true } do -- (loops: those that nothing parts, from any of their nodes)
	for _, node in nodes do
		rest()
		for _, other in if parts(node) ~= loops and not covered[node] then node.to else {} do
			local chain = { node, other }
			while other ~= node and not parts(other) do
				covered[other] = true
				other = other.to[1]
				table.insert(chain, other)
			end
			newWay(chain)
		end
	end
end
if #ways == 0 then
	return say("no cars drive, as none of the traffic nodes is linked to another. Make them again")
end
local rings = {} -- (the lanes round roundabouts, by their folder: { ways, length, claim (who has waited too long to get in) })
for _, way in ways do
	way.nexts, way.froms = byStart[way.last] or {}, byEnd[way.first] or {}
	if way.turn == "Enter" then
		rings[way.last.home] = rings[way.last.home] or { ways = {}, length = 0 }
	end
	for _, after in way.nexts do
		way.bus = way.bus or (way.turn ~= nil and after.bus) -- (or it leads to a bus lane)
	end
end
-- (where a stop line lies in the very lane it leads into, as at the end of a slip lane, cars wait further back: what's before the line goes
-- with the way after it, as far as that's too near to the lane)
for _, way in ways do
	local from = way.froms[1]
	for _, lane in if way.turn and way.first.kind == "Stop" and from and #from.nexts == 1 then byEnd[way.last] else {} do
		local i = if lane.turn then nil else 1
		while i and lane.at[i] and #from.at > 2 do
			if (from.at[#from.at] - lane.at[i]).Magnitude < 8.5 then
				for _, list in { "at", "up", "heading", "limit" } do
					table.remove(from[list])
					table.insert(way[list], 1, from[list][#from[list]])
				end
				i = 0
			end
			i += 1
		end
		measure(from)
		measure(way)
	end
end
table.sort(ways, function(a, b)
	return a.lo.X < b.lo.X
end)
for _, way in ways do
	local ring = if way.turn then nil else rings[way.last.home]
	if ring then
		table.insert(ring.ways, way)
		ring.length += way.length
	end
end

-- How fast a car may be at each point of a way: the speed limit, slower in bends, and before those so that it needn't brake hard.
local function plan(way)
	way.slowest = math.huge
	for i = #way.at, 1, -1 do
		local speed = math.min(way.limit[i] * set.SpeedPercent / 100, math.max(math.sqrt(SIDEWAYS / math.max(way.bend[i], 1e-6)), 5))
		local after = if way.at[i + 1] then way.speed[i + 1] ^ 2 + 2 * set.Braking * EASE * (way.far[i + 1] - way.far[i]) else math.huge
		way.speed[i] = math.min(speed, math.sqrt(after))
		way.slowest = math.min(way.slowest, speed)
	end
end

-- What a way is like s studs along it, in between its points: where the road is, which way is up, and how fast a car may be there.
local function spotAt(way, s)
	local far, i = way.far, math.clamp(math.ceil(s / way.length * #way.far), 1, #way.far - 1)
	while i > 1 and far[i] > s do
		i -= 1
	end
	while i < #far - 1 and far[i + 1] < s do
		i += 1
	end
	local f = math.clamp((s - far[i]) / math.max(far[i + 1] - far[i], 0.001), 0, 1)
	return way.at[i]:Lerp(way.at[i + 1], f), way.up[i]:Lerp(way.up[i + 1], f), way.speed[i] + (way.speed[i + 1] - way.speed[i]) * f
end

-------------------- The car models --------------------

local LEFT_OUT = { "LuaSourceContainer", "JointInstance", "WeldConstraint", "NoCollisionConstraint", "Constraint", "BodyMover" }

-- A car model made ready to be copied: nothing left in it that runs or holds it, its parts joined to an invisible box round what can be seen
-- of it, the only thing of it that bumps into anything (its underside a little off the road, so that it never scrapes).
local function prepare(model)
	local copy = model:Clone() or error("its Archivable is off", 0)
	local pivot, parts, meshes = copy:GetPivot(), {}, false
	local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge -- (how far it reaches from its pivot: to its right, up and back)
	for _, d in copy:GetDescendants() do
		for _, class in LEFT_OUT do
			if d:IsA(class) then
				d:Destroy()
			end
		end
		meshes = meshes or (d:IsA("SpecialMesh") and d.MeshType == Enum.MeshType.FileMesh)
		if d:IsA("Humanoid") then
			d.EvaluateStateMachine = false -- (somebody in the car just sits there: they'd fall over, or die for want of a neck joint)
		elseif d:IsA("BasePart") then
			table.insert(parts, d)
			for i = 0, if d.Transparency < 1 then 7 else -1 do
				local corner = d.CFrame * (d.Size * Vector3.new(i % 2 - 0.5, i // 2 % 2 - 0.5, i // 4 - 0.5))
				lo, hi = lo:Min(pivot:PointToObjectSpace(corner)), hi:Max(pivot:PointToObjectSpace(corner))
			end
		end
	end
	local size, middle = hi - lo, (lo + hi) / 2
	if size.X < 0 then
		error("there's nothing in it that can be seen", 0)
	elseif meshes and size.Z < 6 then
		say("the car model " .. model.Name .. " is made of SpecialMeshes, whose real size a script can't tell: cars may drive into it. Use MeshParts")
	end
	local raised = math.min(math.clamp(size.Z * 0.08, 0.6, 3), size.Y / 2) -- (enough to get over the top of a hill)
	local box = Instance.new("Part")
	box.Name, box.Size = "CarBox", Vector3.new(size.X, size.Y - raised, size.Z)
	box.CFrame = pivot * CFrame.new(middle.X, middle.Y + raised / 2, middle.Z)
	box.Transparency, box.CastShadow, box.RootPriority = 1, false, 127
	for _, part in parts do
		part.Anchored, part.CanCollide, part.CanTouch, part.Massless = false, false, false, true
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1, weld.Parent = box, part, box
	end
	box.Parent = copy
	copy.PrimaryPart = box
	return {
		model = copy, length = size.Z, width = size.X, lift = (size.Y + raised) / 2, size = if size.Z > LONG then 2 else 1,
		bus = model:GetAttribute("Bus") == true or string.find(string.lower(model.Name), "bus") ~= nil,
	}
end

local kinds, sizes = {}, {} -- (sizes: how wide and long the biggest of the cars are, and of the long ones, if there are any)
local function loadModels()
	local folder = ServerStorage:FindFirstChild(set.CarsFolder, true) -- (or the one Road Builder made, whatever it's called now)
	for _, d in if folder then {} else ServerStorage:GetDescendants() do
		folder = folder or (if d:GetAttribute("RoadBuilderTraffic") then d else nil)
	end
	kinds, sizes = {}, { { width = 0, length = 0 } }
	for _, model in if folder then folder:GetDescendants() else {} do
		if model:IsA("Model") and not model:FindFirstAncestorWhichIsA("Model") then
			local ok, kind = pcall(prepare, model)
			if ok then
				local size = sizes[kind.size] or kind
				sizes[kind.size] = { width = math.max(size.width, kind.width), length = math.max(size.length, kind.length) }
				table.insert(kinds, kind)
			else
				say("the car model " .. model.Name .. " can't be used: " .. tostring(kind))
			end
		end
	end
	if #kinds == 0 then
		say("no cars drive, as there are no car models in the folder " .. set.CarsFolder .. " in ServerStorage. Put your own there, or the "
			.. "example cars")
	end
end

-------------------- Where ways meet --------------------

-- Where two ways meet, each has its side of it, a meet: { way, twin (the other's side), clash (whether cars of two sizes would touch there:
-- see key), first, last (where on the way it is, for a car of each size), row ("start" or "end" if both begin or end at one node: cars may
-- go in one behind another there), takers (what has taken it: see car.holds), claim (who has waited too long for it), gate }.
-- A gate is where cars wait for what's after it to be free: { at, past (where it is and where that's over, for a car of each size), meets
-- (what a car takes there, all at once), node (the stop line there, if there's one), control, order (who goes first there, the lower), cross
-- (whether others cross what's after it), joins (whether it leads into a lane others drive on), patience (how long cars wait there before
-- others have to let them in) }.
-- A way through an intersection has one, before all it meets; a lane has one before each.
local CONTROL = { Free = 0, Yield = 10, Stop = 20 }
local ORDER = if top:GetAttribute("DriveOn") == "Left" then { Right = 1, UTurn = 2 } else { Left = 1, UTurn = 2 }

local function key(size, other)
	return size * 2 + other - 2
end

-- Gives each of two ways its meet, where cars on both would touch: near = { [cars' sizes] = { size, low, high (from where to where on a and b) } };
-- whole: it goes on to where they end, if that's at one node.
local function meetAt(a, b, near, row, whole)
	local twin = nil
	for side, way in if next(near) then { a, b } else {} do
		local other, gate = if side == 1 then b else a, if way.turn then way.gates[1] else nil
		if not gate then
			gate = { at = {}, past = {}, meets = {}, patience = PATIENCE / 3 }
			table.insert(way.gates, gate)
		end
		local meet = { way = way, twin = twin, row = row, clash = {}, first = {}, last = {}, takers = {}, gate = gate }
		for _, found in near do
			local size, from, to = found.size[side], way.far[found.low[side]] - 1.5, way.far[found.high[side]] + 1.5
			meet.clash[key(size, found.size[3 - side])] = true
			meet.first[size] = math.max(math.min(meet.first[size] or from, from), 0)
			meet.last[size] = if whole and way.last == other.last then way.length else math.min(math.max(meet.last[size] or to, to), way.length)
			gate.at[size] = math.min(gate.at[size] or meet.first[size], meet.first[size])
			gate.past[size] = if way.turn then way.length else meet.last[size]
		end
		table.insert(gate.meets, meet)
		gate.cross = gate.cross or not row
		if row == "end" and way.turn and not other.turn then
			gate.joins, gate.patience = true, PATIENCE / 3
		end
		if twin then
			twin.twin = meet
		end
		twin = meet
	end
end

-- Finds where two ways come so near one another that cars on both would touch, and gives each of them its meet.
local function compare(a, b)
	local row = if a.first == b.first then "start" elseif a.last == b.last then "end" else nil
	if row == "end" and a.turn and b.turn and a.first.kind == "Stop" and b.first.kind == "Stop" then
		row = nil -- (through an intersection: one, then the other)
	end
	-- (how far to either side of its way a car reaches: half its width, and more in a bend, where its middle cuts the corner)
	local function reach(way, i, size)
		return sizes[size].width / 2 + sizes[size].length ^ 2 * (if way.turn then way.sharpest else way.bend[i]) / 16
	end
	local near = {} -- (by the cars' sizes; if they begin or end at one node, a list: once they've parted, they may yet cross)
	for i, p in a.at do
		local close = (p:Min(b.hi):Max(b.lo) - p).Magnitude < 24
			and (a.turn or b.turn or a.far[i] > a.length - 150 or (row == "start" and a.far[i] < 150))
		for j, q in if close then b.at else {} do
			local away = (p.X - q.X) ^ 2 + (p.Z - q.Z) ^ 2
			for k = 0, if away < 24 ^ 2 and math.abs(p.Y - q.Y) < LEVEL then #sizes * #sizes - 1 else -1 do
				local size, other = k // #sizes + 1, k % #sizes + 1
				if away < (reach(a, i, size) + reach(b, j, other) + 0.5) ^ 2 then
					local list = near[k] or {}
					local found = list[#list]
					if not found or (row and i > found.high[1] + 1) then
						found = { size = { size, other }, low = { i, j }, high = { i, j } }
						table.insert(list, found)
					end
					near[k], found.high[1] = list, i
					found.low[2], found.high[2] = math.min(found.low[2], j), math.max(found.high[2], j)
				end
			end
		end
	end
	local own, besides = {}, {}
	for k, list in near do
		own[k] = table.remove(list, if row == "end" then #list else 1)
		for _, found in list do
			local all = besides[k] or found
			besides[k] = all
			for side = 1, 2 do
				all.low[side], all.high[side] = math.min(all.low[side], found.low[side]), math.max(all.high[side], found.high[side])
			end
		end
	end
	meetAt(a, b, own, row, true)
	meetAt(a, b, besides, nil, false)
end

local foundFor = "" -- (how big the cars were the last time)
local function findMeets()
	local big = ""
	for _, size in sizes do
		big ..= size.width .. " " .. size.length .. " "
	end
	if big == foundFor then
		return
	end
	foundFor = big
	for _, way in ways do
		way.gates = {}
		if way.first.kind == "Stop" then
			local past = if way.turn then way.length else way.first.across or 0
			local control, order = if way.turn then CONTROL[way.first.control] or 10 else 0, ORDER[way.turn] or 0
			table.insert(way.gates, {
				at = { 0, 0 }, past = { past, past }, meets = {}, node = way.first, control = control, order = order,
				patience = if control + order > 0 then PATIENCE else PATIENCE / 3,
			})
		end
	end
	local function leads(a, b, room) -- (one goes on into the other, at once or less than `room` studs on)
		for _, way in if a.last == b.first then {} else a.nexts do
			if way.length < room and leads(way, b, room - way.length - 1) then
				return true
			end
		end
		return a.last == b.first
	end
	local function follow(a, b) -- (so it does, or it ends before the intersection which that one leads through)
		return leads(a, b, 24) or (b.turn and a.last.kind == "Stop" and a.last.junction == b.junction)
	end
	for i, a in ways do
		rest()
		for j = i + 1, #ways do
			local b = ways[j]
			if b.lo.X > a.hi.X + 24 then
				break -- (they're sorted by that)
			elseif (a.turn or b.turn or a.first == b.first or a.last == b.last) and b.lo.Z < a.hi.Z + 24 and b.hi.Z > a.lo.Z - 24
				and not follow(a, b) and not follow(b, a) then
				compare(a, b)
			end
		end
	end
	for _, way in ways do
		table.sort(way.gates, function(a, b)
			return (a.at[1] or a.at[2]) < (b.at[1] or b.at[2])
		end)
	end
end

-- (guards: the level crossing after a stop line: it's more than one model, the tracks' and the road's; across: how far after the line it ends)
for node in byStart do
	local away, nearest = {}, 80
	for _, model in if node.inst:GetAttribute("Crossing") then crossings else {} do
		away[model] = (model:GetPivot().Position - node.at).Magnitude
		nearest = math.min(nearest, away[model])
	end
	node.guards = {}
	for model, distance in away do
		if distance < 80 and distance < nearest + 10 then
			table.insert(node.guards, model)
			node.across = math.min(nearest * 2, 60)
		end
	end
end
-- What light a stop line has: true if it's red, or the level crossing after it closed; false if it's green; nil if there's none.
local function lightAt(node)
	for _, model in node.guards do
		if model:GetAttribute("Active") then
			return true
		end
	end
	local stop = node.inst:GetAttribute("Stop")
	-- (left there by traffic lights that are gone, or whose script was turned off: one that's destroyed can't always tidy up)
	local all = if stop ~= nil then shared.RoadBuilderLights else nil
	local by = all and all.by and all.by[node.inst]
	if by and not (by.Enabled and by:IsDescendantOf(workspace)) then
		all.by[node.inst] = nil
		node.inst:SetAttribute("Stop", nil)
		return nil
	end
	return stop
end

-------------------- The cars --------------------

-- A car: { kind, length, size (1, or 2 if it's long), model, box, at (where it is), odo (how far its front has come), speed, limit (how fast
-- it may be where its wheels are), open, line (where its odo will be at the first gate it hasn't taken yet; that gate, if it's a stop line),
-- reach (how far it'll get if nothing changes), holds (what it has taken: { car, leg, meet, till (how far it has to come to be out of it) }),
-- cause (whether it has a reason to stand), stood, still (how long it has stood; and without a reason), waits, since (the gate it stands
-- before, and since when), full (it finds no room after that), pushed (since when one behind it has waited too long) }.
-- Its route is a chain of legs, one for each way it takes: { car, way, from, to (how far it has come where the way begins, and ends), next,
-- took (the gates on it that it may pass), round (how far round a roundabout it is by its end) }. tail, head: those its rear and front are
-- on; back, fore: its wheels; goal: the last one.
local cars, now = {}, 0
for _, d in workspace:GetChildren() do
	if d:GetAttribute("RoadBuilderCars") then
		d:Destroy() -- (cars of another copy of this script, or of this one before it was turned off and on: only one drives)
	end
end
local holder = Instance.new("Folder")
holder:SetAttribute("RoadBuilderCars", true)
holder.Name, holder.Parent = "Traffic", workspace

local function drop(list, item)
	local i = table.find(list, item)
	if i then
		table.remove(list, i)
	end
end
-- How far a car has come on one of its legs: from where that begins, or (row "end") from where it ends.
local function along(leg, row)
	return leg.car.odo - (if row == "end" then leg.to else leg.from)
end
local function newLeg(car, way, from)
	local leg = { car = car, way = way, from = from, to = from + way.length, took = {}, round = 0 }
	if rings[way.last.home] and not way.turn then
		leg.round = way.length + (if car.goal then car.goal.round else 0)
	end
	way.comers[leg] = true
	return leg
end
local function join(leg)
	table.insert(leg.way.cars, leg)
	table.sort(leg.way.cars, function(a, b)
		return along(a) > along(b)
	end)
end
local function leave(leg)
	leg.way.comers[leg] = nil
	drop(leg.way.cars, leg)
end
local function giveBack(hold)
	drop(hold.meet.takers, hold)
	drop(hold.car.holds, hold)
end
local function remove(car)
	while car.holds[1] do
		giveBack(car.holds[1])
	end
	while car.tail do
		leave(car.tail)
		car.tail = car.tail.next
	end
	drop(cars, car)
	if car.model then
		car.model:Destroy()
	end
end

-- Chooses which way a car goes on: any, but few turn back, long ones keep out of sharp turns, only buses go into bus lanes, and nobody goes
-- round a roundabout twice.
local function choose(car)
	local total, pick, ring = 0, nil, rings[car.goal.way.last.home]
	local leaves = ring and car.goal.round > 0.7 * ring.length
	for _, way in car.goal.way.nexts do
		local share = (if way.turn == "UTurn" then 0.2 else 1) * (if way.bus and not car.kind.bus then 1e-6 else 1)
			* (if car.size == 2 then math.min((1.6 / (way.sharpest * car.length)) ^ 6, 1) else 1)
			* (if leaves and way.turn ~= "Exit" then 1e-6 else 1)
		total += share
		pick = if math.random() * total <= share then way else pick
	end
	car.goal.next = newLeg(car, pick, car.goal.to)
	car.goal = car.goal.next
end

-- Puts a car where it is now: its box over the spots its wheels are at, as steep and as tilted as the road is there.
local function move(car)
	local fore, back = car.odo - WHEELS * car.length, car.odo - (1 - WHEELS) * car.length
	while fore > car.fore.to do
		car.fore = car.fore.next
	end
	while back > car.back.to do
		car.back = car.back.next
	end
	local a, upA, fastA = spotAt(car.fore.way, fore - car.fore.from)
	local b, upB, fastB = spotAt(car.back.way, back - car.back.from)
	local frame = CFrame.lookAt(b, a, upA + upB) * CFrame.new(0, car.kind.lift, -(a - b).Magnitude / 2)
	car.at, car.limit = frame.Position, math.min(fastA, fastB)
	if car.pull then
		car.pull.Position, car.turn.CFrame = frame.Position, frame
	elseif car.model.Parent then
		car.box.CFrame = frame -- (what's joined to it goes along)
	else
		car.model:PivotTo(frame)
	end
end

-- Makes a car's model and puts it on the road.
local function mount(car)
	car.model = car.kind.model:Clone()
	car.box = car.model.PrimaryPart
	car.box.Anchored = set.MoveBy == "Anchored"
	move(car)
	car.model.Parent = holder
	if not car.box.Anchored then
		local at, pull, turn = Instance.new("Attachment"), Instance.new("AlignPosition"), Instance.new("AlignOrientation")
		pull.Mode, turn.Mode = Enum.PositionAlignmentMode.OneAttachment, Enum.OrientationAlignmentMode.OneAttachment
		pull.MaxForce, pull.MaxVelocity, turn.MaxTorque, turn.MaxAngularVelocity = math.huge, math.huge, math.huge, math.huge
		pull.Responsiveness, turn.Responsiveness = 100, 100
		pull.Position, turn.CFrame = car.box.Position, car.box.CFrame
		at.Parent, pull.Attachment0, turn.Attachment0, pull.Parent, turn.Parent = car.box, at, at, car.box, car.box
		car.pull, car.turn = pull, turn
		car.box.AssemblyLinearVelocity = car.box.CFrame.LookVector * car.speed
		pcall(car.box.SetNetworkOwner, car.box, nil) -- (moved by the server, whoever is near it)
	end
end

-------------------- Who goes first --------------------

-- The gap a car wants to the one in front (the Intelligent Driver Model): more the faster it is, and the faster it comes up behind that one.
local function wished(speed, ahead)
	return set.Gap + math.max(speed * HEADWAY + speed * (speed - ahead) / (2 * math.sqrt(set.Acceleration * set.Braking)), 0)
end

-- The leg of the next one in front on the way that one of a car's legs goes; nil if there's none.
local function nextOn(leg)
	local list = leg.way.cars
	return list[(table.find(list, leg) or #list + 1) - 1]
end

-- The car in front of a car, and how far that one's rear is from its front (nil and math.huge: none near).
local function inFront(car)
	local leg, found, gap = car.head, nil, math.huge
	while leg and not found and leg.from < car.odo + car.speed * 4 + 60 do
		for _, way in byStart[leg.way.first] do
			local its = if way == leg.way then nextOn(leg) elseif leg ~= car.head then way.cars[#way.cars] else nil
			local rear = if its then leg.from + along(its) - its.car.length else math.huge
			-- (what's further back of one on a way ahead came there another way; one that takes another way counts till it's well off)
			rear = if leg == car.head then rear else math.max(rear, leg.from)
			if rear - car.odo < gap and (way == leg.way or rear < leg.from + set.Gap) then
				found, gap = its.car, rear - car.odo
			end
		end
		leg = leg.next
	end
	-- (and where ways part or run together, one on the other way that's further along)
	for _, hold in car.holds do
		for _, its in if hold.meet.row then hold.meet.twin.takers else {} do
			local before = along(its.leg, hold.meet.row) - along(hold.leg, hold.meet.row)
			if its.car ~= car and before > 0 and before - its.car.length < gap then
				found, gap = its.car, before - its.car.length
			end
		end
	end
	return found, gap
end

-- Who has waited too long for a place: { car, since, at }; nil if that's `car` itself, or not so any more.
local function claimOn(place, car)
	local claim = place.claim
	return if claim and claim.car ~= car and now - claim.at < 0.5 then claim else nil
end
local function claim(place, car, since)
	local other = claimOn(place, car)
	place.claim = if other and other.since < since then other else { car = car, since = since, at = now }
end
-- Since when a car has waited too long; or, if that's longer ago, one that it's in the way of, or that stands behind it. now: nobody has.
local function waitedSince(car)
	local since = if car.waits and now - car.since > car.waits.patience then car.since else now
	for _, hold in car.holds do
		local other = claimOn(hold.meet.twin, car)
		since = if other then math.min(since, other.since) else since
	end
	return if car.pushed and now - car.pushedAt < 0.5 then math.min(since, car.pushed) else since
end

-- Who goes first at a stop line (the lower): by its sign, or a green light; then straight on and right before left, before turning back.
local function rank(gate)
	return (if lightAt(gate.node) == false then 0 else gate.control) + gate.order
end

-- Whether a car may take a meet of a gate it comes to: nobody is there on the other way, and those with the right of way, or who have waited
-- too long, are let through first. (since: see waitedSince)
local function isFree(car, leg, meet, since)
	local gate, twin, rival, speed, ease = meet.gate, meet.twin, meet.twin.gate, car.speed, 2 * set.Braking * EASE
	-- (whether they can't touch: both are too narrow for that, or that one is so far in front that the car can go in behind it)
	local function apart(on)
		local it = on.car
		return not meet.clash[key(car.size, it.size)] or (meet.row and along(on, meet.row) - along(leg, meet.row) - it.length
			>= set.Gap / 2 + math.max(speed ^ 2 - it.speed ^ 2, 0) / ease)
	end
	for _, hold in twin.takers do
		if hold.car ~= car and not apart(hold.leg) then
			car.cause = car.cause or hold.car.cause
			return false
		end
	end
	local other, due = claimOn(twin, car), since < now
	if other and other.since < since and leg.from + gate.at[car.size] - car.odo >= speed * speed / (2 * set.Braking) then
		return false
	elseif not gate.node or meet.row == "start" or (not rival.node and rank(gate) == 0) then
		return true
	end
	-- (out: how long till it's out of there again)
	local far = leg.from + meet.last[car.size] + car.length - car.odo
	local fast = math.min(meet.way.slowest, math.sqrt(speed * speed + 2 * set.Acceleration * far))
	local out = far / fast + (fast - math.min(speed, fast)) ^ 2 / (2 * set.Acceleration * fast)
	local mine, its, red = rank(gate), if rival.node then rank(rival) else nil, rival.node and lightAt(rival.node) == true
	for on in twin.way.comers do
		local it = on.car
		if it ~= car and not on.took[rival] and (not it.line or it.line == rival) and not apart(on) then
			local left = on.from + rival.at[it.size] - it.odo
			local first = left < it.speed * (out + 1) -- (it'd come while the car is in there)
			if not its and due then
				first = left < it.speed ^ 2 / ease -- (it lets the car in, if it can still stop)
			elseif not its and meet.row then
				first = along(leg, meet.row) - along(on, meet.row) - car.length < wished(it.speed, speed) + set.Gap -- (right behind it then)
			elseif its and (due or red or it.full or its > mine) then
				first = false
			elseif its == mine then
				first = it.waits == rival and (car.waits ~= gate or it.since < car.since) -- (first come, first served)
			elseif its and (it.waits == rival or its >= CONTROL.Stop) then
				first = it.waits == rival
			elseif its and it.speed < 0.5 and left < LINE + 3 and lightAt(rival.node) == false then
				first = true -- (its light has just turned green)
			end
			if first and left >= 0 then
				return false
			end
		end
	end
	return true
end

-- Whether a car may drive on past a gate: it takes all that's after it then. It never stops where others cross its way: it goes in there only
-- if it finds room after that, and takes the gates that come so soon that it would have to wait in there for them, too.
local function mayPass(car, leg, gate, lead, gap)
	local size = car.size
	local place, past = leg.from + gate.at[size] - car.odo, leg.from + gate.past[size]
	local clear = if lead then gap + lead.length + lead.open - lead.odo - 1 else math.huge -- (the next gate for the one in front: it goes first)
	if place > clear then
		return false
	elseif car.waits ~= gate and car.speed < 0.5 and place < LINE + 3 then
		car.waits, car.since = gate, math.max(now - car.stood, car.red or 0)
	end
	local waited = if car.waits == gate then now - car.since else 0
	if gate.node and waited < 0.5 and rank(gate) >= CONTROL.Stop then
		return false
	end
	local wanted, free, on, soon = {}, true, leg, past + car.length + LINE
	local crossed = gate.cross or leg.way.turn == "Enter" or (gate.node and gate.node.across) -- (it's to be kept clear)
	while on and on.from < soon do
		for _, other in on.way.gates do
			local at = on.from + (other.at[size] or math.huge)
			local too = crossed and not other.node and not on.took[other] and at > car.odo and at < soon
			free = free and not (too and at - car.odo > clear)
			for _, meet in if too or (on == leg and other == gate) then other.meets else {} do
				if meet.first[size] then
					table.insert(wanted, { car = car, leg = on, meet = meet, till = on.from + meet.last[size] + car.length })
				end
			end
		end
		on = on.next
	end
	-- (room: even if none of those in front gets on any further than it may now)
	local since, room = waitedSince(car), past + car.length + set.Gap
	if now - since < 0.5 and gate.node and lightAt(gate.node) == false then
		since = now -- (one that has just stopped behind it at a light is no reason to go first)
	end
	local due = since < now
	car.full, on = false, car.head
	while crossed and on and on.from < room do
		local its = nextOn(on)
		local it, front = if its then its.car else car, on.from + (if its then along(its) else 0)
		local off = its and front > on.to and not (on.next and its.next and on.next.way == its.next.way) -- (it turned off)
		local fills = it ~= car and not off and front + math.min(it.reach - it.odo, it.speed * 4) - it.length < room
		car.full, car.cause = car.full or fills, car.cause or (fills and it.cause) -- (one that waits at a red light, say, further on)
		on = on.next
	end
	-- (claims: whether others are to let it in; into a lane only on and off, as they may have to go on before there's room for it, and into a
	-- roundabout only the one that has waited longest: once that's long, nobody else drives in before)
	local claims = due and (if gate.joins then (now - since - gate.patience) % 12 < 8 else not car.full)
	local ring = if leg.way.turn == "Enter" then rings[leg.way.last.home] else nil
	if ring then
		local first, taken = claimOn(ring, car), 0
		for _, way in ring.ways do
			for _, on in way.cars do
				taken += if on == on.car.tail then on.car.length + set.Gap else 0
			end
		end
		free = free and (taken == 0 or taken + car.length + set.Gap < FULL * ring.length)
		if first and first.since < since then
			claims = false
			free = free and now - first.since < PATIENCE
		elseif due then
			claim(ring, car, since)
		end
	end
	local patience = if not gate.node then PATIENCE / 2 elseif car.cause then 9 * PATIENCE else 2.5 * PATIENCE
	free = free and (not car.full or (waited > patience and not gate.joins))
	for _, hold in wanted do
		if claims then
			claim(hold.meet, car, since)
		end
		free = isFree(car, hold.leg, hold.meet, since) and free
	end
	if free then
		for _, hold in wanted do
			table.insert(hold.meet.takers, hold)
			table.insert(car.holds, hold)
			hold.leg.took[hold.meet.gate] = true
		end
		leg.took[gate], car.waits, car.full = true, nil, false
	end
	return free
end

-------------------- Driving --------------------

-- How far ahead of a car the nearest player in its way is; `far` if none is nearer than that.
local walkers = {} -- (where players are)
local function walkerAhead(car, far)
	for _, at in walkers do
		local leg, s = car.head, 2
		while leg and s < far and (at - car.at).Magnitude < far + car.length do
			if car.odo + s > leg.to then
				leg = leg.next
			else
				local away = at - spotAt(leg.way, car.odo + s - leg.from)
				if math.abs(away.Y) < 9 and away.X ^ 2 + away.Z ^ 2 < (car.kind.width / 2 + 1.5) ^ 2 then
					far = s
				end
				s += 2
			end
		end
	end
	return far
end

-- Drives a car on for dt seconds. Returns true when it's to be taken away: at the end of its lane, or if it's stuck or its model is gone.
local function drive(car, dt)
	if not car.model then
		mount(car)
	end
	local odo, speed, size, want = car.odo, car.speed, car.size, car.limit
	local push, brake, ease = set.Acceleration, set.Braking, set.Braking * EASE
	while car.goal.to < odo + SIGHT and #car.goal.way.nexts > 0 do
		choose(car)
	end

	-- what's ahead: who's in front, what it has to be slower for, and how far it may go: up to a red light or a gate it may not pass yet
	local far, stop, leg = speed * speed / (2 * ease) + speed * 0.4 + 6, math.huge, car.fore
	local lead, gap = inFront(car)
	car.cause, car.line, car.open = lead ~= nil and gap < set.Gap + 6 and lead.cause, nil, math.huge
	while leg and stop == math.huge do
		local way, to = leg.way, leg.from - odo + WHEELS * car.length
		want = if to > 0 then math.min(want, math.sqrt(way.speed[1] ^ 2 + 2 * ease * to)) else want
		for _, gate in way.gates do
			local place = leg.from + (gate.at[size] or math.huge) - odo
			if place < stop and odo - car.length < leg.from + gate.past[size] then
				local held = gate.node and place > 0 and 2 * brake * place > speed * speed and lightAt(gate.node) == true
				local asks = place < far and not held and not leg.took[gate] and now >= car.asks
				if held or not (leg.took[gate] or (asks and mayPass(car, leg, gate, lead, gap))) then
					stop, car.open, car.line = place - LINE, odo + place, if gate.node then gate else nil
					car.cause = car.cause or (held and place < far)
					if held then -- (a red light is no waiting for others, nor for room after the crossing)
						car.red, car.since, car.full = now, if car.waits == gate then car.since + dt else car.since, false
					end
					car.asks = if asks then now + 0.1 else car.asks -- (it asks again ten times a second)
				end
			end
		end
		leg = leg.next
	end
	if set.StopForPlayers and #walkers > 0 then
		local reach = speed * speed / (2 * brake) + 14
		local walker = walkerAhead(car, reach)
		if walker < reach then
			stop, car.cause = math.min(stop, walker - 5), true
		end
	end
	-- (something in its way holds it back, so that it's far behind where it should be: it waits there for itself)
	if car.pull and (car.box.Position - car.pull.Position).Magnitude > 5 + speed / 4 then
		stop = 0
	end
	stop = math.max(stop, 0)
	car.reach = odo + math.max(math.min(stop, if lead then gap + lead.reach - lead.odo - set.Gap else math.huge), 0)

	-- its speed: it goes by the gap to the car in front, and it's down to nothing where it has to stop
	local gain = math.max(push * (1 - (speed / want) ^ 4), -ease)
	if lead then
		-- (but gently, if one that's as fast has just driven in close before it)
		gain = math.max(gain - push * (wished(speed, lead.speed) / math.max(gap, 0.1)) ^ 2,
			-math.max(ease, math.max(speed - lead.speed, 0) ^ 2 / math.max(gap - set.Gap, gap / 2, 0.5)))
	end
	local new = math.min(math.max(speed + math.clamp(gain, -3 * brake, push) * dt, 0), math.max(want, speed - brake * dt))
	if stop < math.huge then
		new = math.min(new, if speed * speed <= 2 * ease * stop then math.sqrt(2 * ease * math.max(stop - speed * dt, 0))
			else math.max(speed - math.min(speed * speed / (2 * math.max(stop, 0.01)), 3 * brake) * dt, 0))
	end
	local step = math.min((speed + new) / 2 * dt, math.max(gap - 1, 0))
	odo += step
	car.odo, car.speed = odo, math.min(new, 2 * step / dt)
	if lead and speed < 2 and gap < set.Gap + 6 then
		local since = waitedSince(car)
		lead.pushed, lead.pushedAt = if lead.pushedAt == now then math.min(lead.pushed, since) else since, now
	end
	car.stood = if car.speed > 0.5 then 0 else car.stood + dt
	car.still = if car.speed > 0.5 or car.cause then 0 else car.still + dt

	-- on from one way to the next; what it's out of is free for others again
	while odo > car.head.to do
		if not car.head.next then
			return true
		end
		car.head = car.head.next
		join(car.head)
	end
	while odo - car.length > car.tail.to do
		leave(car.tail)
		car.tail = car.tail.next
	end
	for i = #car.holds, 1, -1 do
		local hold = car.holds[i]
		local waits = car.stood > 3 and odo < hold.leg.from + hold.meet.gate.at[size] -- (it can't go in: others may, and it asks again)
		if odo > hold.till or waits then
			giveBack(hold)
			hold.leg.took[hold.meet.gate] = not waits or nil
		end
	end
	if step > 0 then
		move(car)
	end
	return car.still > STUCK or not car.box.Parent or not car.model.Parent
end

-------------------- Coming and going --------------------

-- (where cars may come in: at the beginning of lanes that nothing leads to; and anywhere, but not in intersections and roundabouts)
local starts, places = {}, {}
for _, way in ways do
	for at = 0, if way.turn or rings[way.last.home] then -1 else way.length, 10 do
		table.insert(places, { way = way, at = at })
		if at == 0 and #way.froms == 0 then
			table.insert(starts, places[#places])
		end
	end
end

-- Puts a car on a lane, its front `place` studs along it, unless it's too near to another, to a player or to where ways meet.
local function put(kind, way, place)
	local at, _, fast = spotAt(way, place)
	local car = {
		kind = kind, length = kind.length, size = kind.size, odo = place, reach = place, open = place, speed = 0, holds = {}, stood = 0,
		still = 0, asks = 0,
	}
	local leg = newLeg(car, way, 0)
	car.tail, car.head, car.back, car.fore, car.goal = leg, leg, leg, leg, leg
	join(leg)
	local _, gap = inFront(car)
	local room = math.min(way.length - place - LINE, gap - set.Gap)
	for _, gate in way.gates do
		if gate.at[kind.size] and place - kind.length < gate.past[kind.size] + 2 then
			room = math.min(room, gate.at[kind.size] - place - LINE)
		end
	end
	car.speed = math.min(fast, math.sqrt(2 * set.Braking * EASE * math.max(room, 0)))
	for on in way.comers do
		if on ~= leg and along(on) <= place and place - kind.length - along(on) < wished(on.car.speed, car.speed) then
			room = -1
		end
	end
	for _, walker in walkers do
		room = if (walker - at).Magnitude < 2 * kind.length then -1 else room
	end
	if room < 0 or place < kind.length then
		leave(leg)
	else
		table.insert(cars, car)
	end
end

-- Brings in one more car, if there's room for it: where a lane begins, or anywhere (at first, and where none begins). Only buses come on
-- bus lanes, and only now and then on others.
local function bring(anywhere)
	local list = if anywhere or #starts == 0 then places else starts
	local place, kind = list[math.random(math.max(#list, 1))], kinds[math.random(math.max(#kinds, 1))]
	if place and kind and (kind.bus == place.way.bus or (kind.bus and math.random() < 0.3)) then
		put(kind, place.way, math.max(place.at, kind.length + 0.5))
	end
end

local looks = {} -- (what the nodes looked like before they were hidden)
local function hideNodes()
	for _, d in top:GetDescendants() do
		local what = if d:IsA("BasePart") or d:IsA("Decal") then "Transparency" elseif d:IsA("LayerCollector") then "Enabled"
			elseif d:IsA("Attachment") then "Visible" else nil
		if what then
			looks[d] = if looks[d] == nil then d[what] else looks[d]
			d[what] = if not set.HideNodes then looks[d] elseif what == "Transparency" then 1 else false
		end
	end
end

local function lookForPlayers()
	table.clear(walkers)
	for _, player in Players:GetPlayers() do
		local body = player.Character and player.Character.PrimaryPart
		if body then
			table.insert(walkers, body.Position)
		end
	end
end

local busy, again = false, false
local function begin()
	again = true
	while again and not busy do
		busy, again = true, false
		for i = #cars, 1, -1 do
			remove(cars[i])
		end
		loadModels()
		findMeets()
		lookForPlayers()
		for _ = 1, if set.Enabled then math.max(set.MaxCars * 10, 200) else 0 do
			if #cars < set.MaxCars then
				bring(true)
			end
		end
		if set.Enabled and set.MaxCars > 0 and #kinds > 0 and #cars == 0 then
			say("no cars came, as every lane is too short for the car models, or only for buses")
		end
		busy = false
	end
end

-- Goes by the settings: at first, and when one of them (`name`) has changed.
local function apply(name)
	readSettings()
	for _, way in ways do
		plan(way)
	end
	if not name or name == "HideNodes" then
		hideNodes()
	end
	if not name or name == "Enabled" or name == "MoveBy" or name == "CarsFolder" then
		begin()
	end
end
apply()
script.AttributeChanged:Connect(apply)

local nextCar, beat = 0, nil
beat = RunService.Heartbeat:Connect(function(dt)
	if not holder.Parent then
		return beat:Disconnect() -- (another copy of this script drives now)
	elseif busy then
		return
	end
	now += dt
	lookForPlayers()
	for i = #cars, 1, -1 do
		local car = cars[i]
		-- (guarded, so that trouble with one car doesn't stop the others)
		local ok, gone = pcall(drive, car, math.min(dt, 0.1))
		if not ok then
			say("a car (" .. car.kind.model.Name .. ") was taken away, as something went wrong: " .. tostring(gone))
		end
		if gone or i > set.MaxCars then
			remove(car)
		end
	end
	if set.Enabled and #cars < set.MaxCars and now >= nextCar then
		nextCar = now + 0.2
		bring(false)
	end
end)
]==]

local ServerScriptService = game:GetService("ServerScriptService")

-- (what says a Script is this one)
local MARK = "RoadBuilderTraffic"

local function all(): { any }
	local list = {}
	for _, service in { ServerScriptService, workspace } :: { any } do
		for _, d in service:GetDescendants() do
			if d:IsA("Script") and d:GetAttribute(MARK) ~= nil then
				table.insert(list, d)
			end
		end
	end
	return list
end

-- The script in the place; nil if there's none.
function TrafficScript.find(): any
	return all()[1]
end

-- Puts the script in ServerScriptService, set up as settings `set` say, in place of the one there (what was changed on that one that the
-- panel has no setting for stays as it was). Returns it; or nil and why it couldn't be put in.
function TrafficScript.add(set: any): (any, string?)
	local made: any = Instance.new("Script")
	made.Name = if set.TrafficScriptName ~= "" then set.TrafficScriptName else "TrafficDriver"
	local ok = pcall(function()
		made.Source = TrafficScript.SOURCE
	end)
	if not ok then
		made:Destroy()
		return nil, "Studio didn't let Road Builder write the script that drives the cars: allow Script Injection for it (Plugins tab > "
			.. "Manage Plugins), then try again"
	end
	local before = TrafficScript.find()
	for name, value in {
		[MARK] = 1, Enabled = true, MaxCars = set.TrafficCars, SpeedPercent = set.TrafficCarSpeed, Gap = set.TrafficGap,
		StopForPlayers = set.TrafficStopForPlayers, MoveBy = set.TrafficCarsMove, CarsFolder = set.TrafficCarsFolder,
	} :: { [string]: any } do
		made:SetAttribute(name, value)
	end
	for name, value in { Acceleration = 18, Braking = 30, HideNodes = true } :: { [string]: any } do
		local own = if before then before:GetAttribute(name) else nil
		made:SetAttribute(name, if type(own) == type(value) then own else value)
	end
	TrafficScript.remove()
	made.Parent = ServerScriptService
	return made, nil
end

-- Takes the script away; returns how many there were.
function TrafficScript.remove(): number
	local list = all()
	for _, d in list do
		d:Destroy()
	end
	return #list
end

return TrafficScript
