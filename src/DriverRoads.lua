--[[
	DriverRoads: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Roads: SOURCE is what it says.
]]

return {
	NAME = "Roads",
	SOURCE = [==[
-- The roads cars drive on: the traffic nodes in the place, read once and joined into ways: a piece of a lane with no choice in it, or one way
-- through an intersection.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local set, say, rest = T.set, T.say, T.rest
	local SIDEWAYS, EASE, STEP = T.SIDEWAYS, T.EASE, T.STEP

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

	-- How fast a car may be at each point of a way: the speed limit, slower in bends, and before those so that it needn't brake hard. (rush: for
	-- the cars of a model that goes that many times as fast as others, more than once: a list of their own, returned)
	local function plan(way, rush)
		local speeds = if rush then {} else way.speed
		if not rush then
			way.slowest, way.rushed = math.huge, nil
		end
		for i = #way.at, 1, -1 do
			local limit = way.limit[i] * set.SpeedPercent / 100 * (rush or 1)
			local speed = math.min(limit, math.max(math.sqrt(SIDEWAYS / math.max(way.bend[i], 1e-6)), 5))
			local after = if way.at[i + 1] then speeds[i + 1] ^ 2 + 2 * set.Braking * EASE * (way.far[i + 1] - way.far[i]) else math.huge
			speeds[i] = math.min(speed, math.sqrt(after))
			way.slowest = if rush then way.slowest else math.min(way.slowest, speed)
		end
		return speeds
	end
	-- Those speeds (rush: see plan; made when they're first asked for).
	local function speedsOn(way, rush)
		if not rush then
			return way.speed
		end
		way.rushed = way.rushed or {}
		way.rushed[rush] = way.rushed[rush] or plan(way, rush)
		return way.rushed[rush]
	end

	-- What a way is like s studs along it, in between its points: where the road is, which way is up, and how fast a car may be there (rush: one
	-- of a model that goes faster than others, see plan).
	local function spotAt(way, s, rush)
		local far, i = way.far, math.clamp(math.ceil(s / way.length * #way.far), 1, #way.far - 1)
		while i > 1 and far[i] > s do
			i -= 1
		end
		while i < #far - 1 and far[i + 1] < s do
			i += 1
		end
		local f = math.clamp((s - far[i]) / math.max(far[i + 1] - far[i], 0.001), 0, 1)
		local speeds = if rush then speedsOn(way, rush) else way.speed
		return way.at[i]:Lerp(way.at[i + 1], f), way.up[i]:Lerp(way.up[i + 1], f), speeds[i] + (speeds[i + 1] - speeds[i]) * f
	end

	T.top, T.crossings, T.nodes, T.known, T.ways, T.byStart, T.byEnd, T.rings = top, crossings, nodes, known, ways, byStart, byEnd, rings
	T.plan, T.spotAt, T.speedsOn = plan, spotAt, speedsOn
	return true
end
]==],
}
