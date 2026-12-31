--[[
	DriverPeople: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named People: SOURCE is what it says.
]]

return {
	NAME = "People",
	SOURCE = [==[
-- People who walk along the walking paths (Workspace > WalkingPaths, made by Road Builder: Traffic > AI Cars): MaxPeople of them, copies of the Models in the
-- folder PeopleFolder in ServerStorage. Each keeps to its right, walks round the others, and waits at a crosswalk: for the walk signal where there is
-- one, or for the cars there to have a red light, or else until no car would have to brake hard; then cars let it cross. Players may not let anybody
-- cross: nobody sets out before a vehicle of theirs that would get there meanwhile, and round one that stands on a crosswalk they walk. Nor does anybody step
-- onto the rails at a level crossing while that's closed (its attribute Active); who's on them then walks off.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local Players, ServerStorage, CollectionService = game:GetService("Players"), game:GetService("ServerStorage"), game:GetService("CollectionService")
	local set, say, rest, on = T.set, T.say, T.rest, T.on
	local MARK = "RoadBuilderPeople"

	-- how often each moves on (seconds); how near one sees whoever comes; how far from players they come in and go, where that can be, and how near their
	-- limbs have to be to one to move; how long they stand in one another's way before they squeeze past (as near as SQUEEZE of their widths), and before
	-- they turn round; how long they wait at a crosswalk before they go elsewhere
	local STEP, LOOK, SIGHT, LIMBS, STUCK, SQUEEZE, TIRED, GIVE_UP = 1 / 15, 5, 120, 250, 1, 0.8, 4, 45
	-- how wide a body counts at the most, to either side (arms may brush); how long it takes to look before crossing; how long those on foot may hold up cars
	-- at a crosswalk without lights in a row, and how long it's the cars' turn after that; how hard a car is asked to brake for them, as a share of Braking
	local BODY, GLANCE, HOLD, TURN, SOFT, HARD = 1.1, 0.6, 12, 6, 0.5, 0.62
	-- Players' vehicles: how long before one's there everybody has to be out of its way (seconds), and once they're on the road; how far beside it; how
	-- slow one is that they take for one that lets them go, if it can (studs a second); how hard one brakes that means to stop at a red light, and how
	-- long before it's there it begins to; how much room they leave to one that stands (studs)
	local EARLY, JUST, BESIDE, SLOW, GENTLY, LATE, CLEAR = 0.8, 0.3, 0.8, 10, 8.4, 1.3, 1.4
	local NONE = {}

	local function flat(v)
		return Vector3.new(v.X, 0, v.Z)
	end

	-------------------- The paths --------------------

	-- Nodes: { at (on the ground), links = { { to, edge } }, crossing (where one waits at one end of it), t (how far over the crosswalk, from its first
	-- end), road (on it) }. Edges: { a, b, long, half (how far to either side one may walk), crossing (if it's on one) }.
	-- Crosswalks: { a, b, long, half (half as deep), lanes = { { way, s (where that crosses it), t, side (how squarely: 1: the way's right is where the
	-- crosswalk goes, -1: its left) } }, stops (the stop lines before it), others (players' vehicles near it, see lookRound), signals = {
	-- { walk, dont (what's lit), at } }, buttons, people (on it: { [person] = true }), waits ({ [end's node] = person }), claim (when somebody last
	-- wanted to go), since (how long cars have been held up without a break), rest (till when it's the cars' turn) }.
	local nodes, edges, crossings, ends = {}, {}, {}, {}
	local crossed = {} -- (by way: the crosswalks it goes over)
	local wide = 3.5 -- (half as wide as the widest car)

	local function lit(list)
		for _, d in list do
			if d:IsA("BasePart") then
				if d.Material == Enum.Material.Neon then
					return true
				end
			elseif d.Enabled then
				return true
			end
		end
		return false
	end
	-- The pedestrian signals in the place: { model, walk, dont, buttons, at, number }.
	local function signalsThere()
		local list = {}
		for _, model in workspace:GetDescendants() do
			local number = if model:IsA("Model") then model:GetAttribute("Crosses") else nil
			if number and model:FindFirstAncestorWhichIsA("Model") then
				local one = { model = model, walk = {}, dont = {}, buttons = {}, at = model:GetPivot().Position, number = number }
				for _, d in model:GetDescendants() do
					local into = if d.Name == "Walk" then one.walk elseif d.Name == "DWalk" then one.dont else nil
					local before = into and #into
					for _, glow in if into then d:GetDescendants() else {} do
						if (glow:IsA("LayerCollector") or glow:IsA("Light")) and glow.Name ~= "PTimer" then
							table.insert(into, glow)
						end
					end
					if into and #into == before and d:IsA("BasePart") then
						table.insert(into, d)
					elseif d.Name == "Button" and d:IsA("BasePart") then
						table.insert(one.buttons, d)
					end
				end
				local way = model.Parent and model.Parent.Parent
				one.heading = way and way:GetAttribute("Heading")
				if #one.walk > 0 then
					table.insert(list, one)
				end
			end
		end
		return list
	end

	-- The paths' folder, or nil.
	local function pathsThere()
		for _, list in { CollectionService:GetTagged("RoadBuilderWalks"), workspace:GetChildren(), workspace:GetDescendants() } do
			for _, d in list do
				if d:IsA("Folder") and d:GetAttribute("RoadBuilderWalks") and d:IsDescendantOf(workspace) then
					return d
				end
			end
		end
		return nil
	end
	-- Hides the paths' markers while the game runs (HideNodes), or shows them again as they were.
	local looks = {}
	local function hidePaths()
		local top = pathsThere()
		for _, d in if top then top:GetDescendants() else {} do
			local what = if d:IsA("BasePart") then "Transparency" elseif d:IsA("Attachment") then "Visible" else nil
			if what then
				looks[d] = if looks[d] == nil then d[what] else looks[d]
				d[what] = if not set.HideNodes then looks[d] elseif what == "Transparency" then 1 else false
			end
		end
	end

	-- Reads the paths. Returns whether there are any; false too once over() says that nobody wants to know any more.
	local function readPaths(over)
		nodes, edges, crossings, ends, crossed = {}, {}, {}, {}, {}
		local top = pathsThere()
		local height, known = if top then top:GetAttribute("NodeHeight") or 0 else 0, {}
		for _, d in if top then top:GetDescendants() else {} do
			local id = d:GetAttribute("Id")
			if id and (d:IsA("BasePart") or d:IsA("Attachment")) then
				local at = if d:IsA("BasePart") then d.Position else d.WorldPosition
				local node = {
					at = at - Vector3.new(0, height, 0), links = {}, half = (d:GetAttribute("Width") or 4) / 2, road = d:GetAttribute("OnRoad") == true,
					ids = tostring(d:GetAttribute("Links") or ""), over = d:GetAttribute("Crosses"), signal = d:GetAttribute("Signal"), id = id,
				}
				known[id] = node
				table.insert(nodes, node)
			end
		end
		for _, node in nodes do
			for id in string.gmatch(node.ids, "%d+") do
				local other = known[tonumber(id)]
				if other and other.id > node.id then
					local edge = { a = node, b = other, long = math.max((other.at - node.at).Magnitude, 0.01), half = math.min(node.half, other.half) }
					table.insert(edges, edge)
					table.insert(node.links, { to = other, edge = edge })
					table.insert(other.links, { to = node, edge = edge })
				end
			end
		end
		-- (over each crosswalk, from its one end to the other)
		for _, node in nodes do
			local other = known[node.over or 0]
			if other and other.id > node.id then
				local C = {
					a = node, b = other, long = 0, half = 4, lanes = {}, stops = {}, signals = {}, buttons = {}, people = {}, waits = {}, claim = -100, rest = 0,
				}
				local before, here, path = nil, node, {}
				node.t = 0
				for _ = 1, 200 do
					local after = nil
					for _, link in here.links do
						if link.to ~= before and (link.to.road or link.to == other) and not after and not (here == node and link.to == other) then
							after = link
						end
					end
					if not after then
						break
					end
					C.long += after.edge.long
					after.edge.crossing = C
					table.insert(path, { here.at, after.to.at, C.long - after.edge.long })
					before, here = here, after.to
					here.t = C.long
					C.half = if here.road then here.half + 0.5 else C.half
					if here == other then
						node.crossing, other.crossing = C, C
						C.path = path
						table.insert(crossings, C)
						break
					end
				end
			elseif #node.links == 1 and not node.road and not node.over then
				table.insert(ends, node)
			end
		end
		-- (which ways cars take over it, and where; and the stop lines right before it)
		for _, C in crossings do
			rest()
			if over() then
				return false
			end
			local lo, hi = C.a.at:Min(C.b.at) - Vector3.one * 5, C.a.at:Max(C.b.at) + Vector3.one * 5
			for _, way in T.ways do
				if way.lo.X > hi.X then
					break -- (they're sorted by that)
				elseif way.hi.X > lo.X and way.lo.Z < hi.Z and way.hi.Z > lo.Z and way.lo.Y < hi.Y and way.hi.Y > lo.Y then
					for _, piece in C.path do
						local p, r = piece[1], piece[2] - piece[1]
						for i = 1, #way.at - 1 do
							local q, w = way.at[i], way.at[i + 1] - way.at[i]
							local den = r.X * w.Z - r.Z * w.X
							if math.abs(den) > 1e-6 then
								local t, u = ((q.X - p.X) * w.Z - (q.Z - p.Z) * w.X) / den, ((q.X - p.X) * r.Z - (q.Z - p.Z) * r.X) / den
								if t >= 0 and t < 1 and u >= 0 and u < 1 and math.abs(q.Y - p.Y) < 5 then
									local lane = { way = way, s = way.far[i] + (way.far[i + 1] - way.far[i]) * u, t = piece[3] + t * r.Magnitude, crossing = C }
									lane.side = -den / math.max(flat(r).Magnitude * flat(w).Magnitude, 1e-6)
									table.insert(C.lanes, lane)
									crossed[way] = crossed[way] or {}
									table.insert(crossed[way], lane)
									if way.first.kind == "Stop" and lane.s < 30 and not way.first.inst:GetAttribute("Crossing") then
										C.stops[way.first] = true
									end
								end
							end
						end
					end
				end
			end
		end
		-- (and the pedestrian signals at either end)
		local there = if #crossings > 0 then signalsThere() else {}
		for _, C in crossings do
			local along = flat(C.b.at - C.a.at)
			for _, node in { C.a, C.b } do
				local best, least = nil, 14
				for _, s in there do
					local far = flat(s.at - node.at).Magnitude
					local across = typeof(s.heading) ~= "Vector3" or along.Magnitude < 0.1 or math.abs(s.heading:Dot(along.Unit)) < 0.6
					if far < least and across and math.abs(s.at.Y - node.at.Y) < 25 and (node.signal == nil or node.signal == s.number) then
						best, least = s, far
					end
				end
				if best then
					table.insert(C.signals, best)
					table.move(best.buttons, 1, #best.buttons, #C.buttons + 1, C.buttons)
				end
			end
		end
		return #edges > 0
	end

	-------------------- Their models --------------------

	-- (which joint moves which way as one walks: the way it goes with the left foot, how far (radians), and how much it's bent all the while)
	local SWING = {
		LeftHip = { 1, 0.6 }, RightHip = { -1, 0.6 }, LeftShoulder = { -1, 0.45 }, RightShoulder = { 1, 0.45 }, LeftKnee = { 1, -0.7, true },
		RightKnee = { -1, -0.7, true }, LeftElbow = { -1, 0.25, true }, RightElbow = { 1, 0.25, true },
	}
	local OUT = { "LuaSourceContainer", "BodyMover", "Sound", "ForceField", "ClickDetector", "ProximityPrompt" }

	-- A person's model made ready to be copied: its root anchored, everything else joined to that (by its own joints, or here), nothing in it that runs.
	-- { model, root (its number among what's in it), offset (from the spot it stands on to the root), r (how wide it counts), high }.
	local function prepare(model)
		local copy = model:Clone() or error("its Archivable is off", 0)
		local pivot, parts = copy:GetPivot(), {}
		local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
		for _, d in copy:GetDescendants() do
			for _, class in OUT do
				if d:IsA(class) then
					d:Destroy()
				end
			end
			if d:IsA("Humanoid") then
				d.EvaluateStateMachine = false
				d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			elseif d:IsA("BasePart") then
				table.insert(parts, d)
				for i = 0, if d.Transparency < 1 then 7 else -1 do
					local corner = pivot:PointToObjectSpace(d.CFrame * (d.Size * Vector3.new(i % 2 - 0.5, i // 2 % 2 - 0.5, i // 4 - 0.5)))
					lo, hi = lo:Min(corner), hi:Max(corner)
				end
			end
		end
		if hi.X < lo.X then
			error("there's nothing in it that can be seen", 0)
		end
		local root = copy:FindFirstChild("HumanoidRootPart", true) or copy.PrimaryPart or parts[1]
		local joined, list, joints = { [root] = true }, { root }, {}
		for _, d in copy:GetDescendants() do
			if (d:IsA("JointInstance") or d:IsA("WeldConstraint")) and d.Part0 and d.Part1 then
				table.insert(joints, d)
			end
		end
		local i = 1
		while list[i] do
			for _, d in joints do
				local other = if d.Part0 == list[i] then d.Part1 elseif d.Part1 == list[i] then d.Part0 else nil
				if other and not joined[other] then
					joined[other] = true
					table.insert(list, other)
				end
			end
			i += 1
		end
		for _, part in parts do
			part.Anchored, part.CanCollide, part.CanTouch, part.Massless = part == root, false, false, part ~= root
			if not joined[part] then
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1, weld.Parent = root, part, root
			end
		end
		copy.PrimaryPart = root
		local middle = if #joints > 0 then pivot:PointToObjectSpace(root.Position) else (lo + hi) / 2
		return {
			model = copy, offset = CFrame.new(-middle.X, -lo.Y, -middle.Z) * pivot:ToObjectSpace(root.CFrame), right = pivot.RightVector,
			r = math.clamp((hi.X - lo.X) / 2, 0.6, BODY), high = math.max(hi.Y - lo.Y, 1),
		}
	end

	local kinds = {}
	local function loadModels()
		kinds = {}
		local folder = ServerStorage:FindFirstChild(set.PeopleFolder, true)
		for _, d in if folder then {} else ServerStorage:GetDescendants() do
			folder = folder or (if d:GetAttribute(MARK) then d else nil) -- (or the one Road Builder made, whatever it's called now)
		end
		for _, model in if folder then folder:GetDescendants() else {} do
			if model:IsA("Model") and not model:FindFirstAncestorWhichIsA("Model") then
				local ok, kind = pcall(prepare, model)
				if ok then
					table.insert(kinds, kind)
				else
					say("the person " .. model.Name .. " can't be used: " .. tostring(kind))
				end
			end
		end
		if #kinds == 0 then
			say("nobody walks, as there are no models of people in the folder " .. set.PeopleFolder .. " in ServerStorage. Put your own there, or the "
				.. "example people (Road Builder: Traffic > AI Cars)")
		end
		return #kinds > 0
	end

	-------------------- The people --------------------

	-- A person: { kind, r, model, root, joints = { { joint, rest, axis, way, far, one } }, at (where it stands), look (the way it faces), from, to, edge (the
	-- nodes and the piece it's between), s (how far along that), x (how far to its right of the path), side (where it wants to be), pace, speed, swing, due
	-- (when it moves on), last, stood (since when somebody's been in its way), waits (since when, at a crosswalk), over (the crosswalk it's on) }.
	local people, holder = {}, nil
	local grid, SQUARE = {}, 8 -- (who's where, by squares)
	local players = {} -- (where players are)
	local active = {} -- (crosswalks somebody's on, or wants to go over)

	-- Puts p at `at`; nil: nowhere any more.
	local function put(p, at)
		local key = if at then at.X // SQUARE * 100003 + at.Z // SQUARE else nil
		if key ~= p.square then
			local list = grid[p.square or ""]
			if list then
				table.remove(list, table.find(list, p))
				if #list == 0 then
					grid[p.square] = nil
				end
			end
			if key then
				grid[key] = grid[key] or {}
				table.insert(grid[key], p)
			end
			p.square = key
		end
		if at then
			p.at, p.px, p.py, p.pz = at, at.X, at.Y, at.Z
		end
	end
	-- Those within `far` of x, z (about y high), but p: put in `list`.
	local function nearby(p, x, y, z, far, list)
		table.clear(list)
		for i = (x - far) // SQUARE, (x + far) // SQUARE do
			for j = (z - far) // SQUARE, (z + far) // SQUARE do
				local there = grid[i * 100003 + j]
				for k = 1, if there then #there else 0 do
					local q = there[k]
					if q ~= p and (q.px - x) ^ 2 + (q.pz - z) ^ 2 < far * far and math.abs(q.py - y) < 4 then
						table.insert(list, q)
					end
				end
			end
		end
		return list
	end
	local round = {} -- (those near the one that's just walking on)
	-- Whether somebody would be too near if p went to x, z: not whom it's getting away from. close: how near counts, as a share of their widths.
	local function inWay(p, x, z, close)
		for _, body in if p.away < 20 then players else {} do
			local d, before = (body.X - x) ^ 2 + (body.Z - z) ^ 2, (body.X - p.px) ^ 2 + (body.Z - p.pz) ^ 2
			if d < (p.r + 1.2) ^ 2 and d < before - 1e-3 and math.abs(body.Y - p.py) < 7 then
				return true
			end
		end
		for _, q in round do
			local d = (q.px - x) ^ 2 + (q.pz - z) ^ 2
			if d < ((p.r + q.r) * close) ^ 2 and d < (q.px - p.px) ^ 2 + (q.pz - p.pz) ^ 2 - 1e-6 then
				return true
			end
		end
		return false
	end

	-- How far the nearest player is.
	local function nearestPlayer(at)
		local least = math.huge
		for _, body in players do
			least = math.min(least, (body - at).Magnitude)
		end
		return least
	end

	-- Puts its model where it is, and moves its limbs, if anybody's near enough to see that (or nobody plays).
	local function show(p, far)
		p.root.CFrame = CFrame.lookAt(p.at, p.at + p.look) * p.kind.offset
		if #p.joints > 0 and (far < LIMBS or #players == 0) then
			local how = math.clamp(p.speed / math.max(p.pace, 0.1), 0, 1)
			p.bend = (p.bend or 0) + (how - (p.bend or 0)) * 0.4
			local wave = math.sin(p.swing)
			p.beat = not p.beat
			if math.abs(wave * p.bend - (p.shown or 9)) > 0.06 and (p.beat or far < 60) then
				p.shown = wave * p.bend
				for _, j in p.joints do
					local a = wave * j.way
					a = if j.one then math.max(a, 0) * j.far * p.bend + (if j.far > 0 then 0.12 else 0) else a * j.far * p.bend
					j.joint.C0 = CFrame.new(j.rest.Position) * CFrame.fromAxisAngle(j.axis, a) * j.rest.Rotation
				end
			end
		end
	end

	local function leaveCrossing(p)
		if p.over then
			p.over.people[p] = nil
			p.over = nil
		end
		if p.spot then
			if p.spot.waits[p.end_] == p then
				p.spot.waits[p.end_] = nil
			end
			p.spot, p.end_, p.waits = nil, nil, nil
		end
	end
	local function remove(p)
		leaveCrossing(p)
		put(p, nil)
		local i = table.find(people, p)
		if i then
			table.remove(people, i)
		end
		if p.model then
			p.model:Destroy()
		end
	end

	-- Has p walk on from node `from` along `link`.
	local function onto(p, from, link)
		p.from, p.to, p.edge, p.s = from, link.to, link.edge, 0
		local lim = math.max(link.edge.half - p.r, 0)
		p.side = math.min(p.r + 0.1, lim) -- (on its right)
	end

	-- Where along the path it is: the point s along its piece, x to the right of it; and the way that goes, and its right.
	local function spot(p, s, x)
		local a, b = p.from.at, p.to.at
		local way = flat(b - a)
		way = if way.Magnitude > 1e-3 then way.Unit else p.look
		local right = Vector3.new(-way.Z, 0, way.X)
		return a:Lerp(b, math.clamp(s / p.edge.long, 0, 1)) + right * x, way, right
	end

	-- Which way it goes on from node `at`, come from `from` (nil: none but back): less often to a crosswalk, and not where somebody waits there already.
	local function choose(p, at, from)
		local total, pick = 0, nil
		for _, link in at.links do
			local to, C, share = link.to, link.edge.crossing, 1
			if to == from then
				share = 0
			elseif C and at.crossing then
				share = if (C.waits[at] or p) ~= p then 0 else 0.5 -- (over the road from here)
			elseif to.crossing and #to.links == 2 then
				share = if to.crossing.waits[to] then 0 else 0.5 -- (to the curb there)
			end
			total += share
			pick = if share > 0 and math.random() * total <= share then link else pick
		end
		return pick
	end

	-------------------- Long cars in a turn --------------------

	-- The wheels of a car keep to its lane, but in a turn the side of a long one cuts the corner: over the end of a crosswalk, or over the sidewalk. Each
	-- that's about to do that where somebody walks: { car, odo (how far it had come), half, wide (half as long and as wide as it is), boxes = { { x, y, z,
	-- lx, lz (which way it looks), on (how far it goes on till it's there) } }, near (who walks near there) }. It stops before whoever is in there (see
	-- yields), and who walks keeps out of it (see walk).
	local cuts, cutOf, nextCut, EVERY = {}, {}, 0, 2.5
	local function lookOut()
		nextCut = T.now + 0.1
		table.clear(cuts)
		table.clear(cutOf)
		for _, car in T.cars do
			local long, leg, bent = car.length, car.back, false
			local reach = car.speed ^ 2 / (2 * set.Braking * SOFT) + car.speed * 0.6 + 4
			while leg and leg.from < car.odo + reach do
				bent = bent or 0.06 * long * long * leg.way.sharpest > 0.6 -- (that's how far its middle is beside its lane's)
				leg = leg.next
			end
			local near = {}
			for _, p in if bent and car.at then people else {} do
				if (p.px - car.at.X) ^ 2 + (p.pz - car.at.Z) ^ 2 < (long + reach + 6) ^ 2 and math.abs(p.py - car.at.Y) < 12 then
					table.insert(near, p)
				end
			end
			if #near > 0 then
				local cut = { car = car, odo = car.odo, half = long / 2, wide = car.kind.width / 2, boxes = {}, near = near }
				local fore, back = car.fore, car.back
				for on = 0, reach + EVERY, EVERY do
					local a, b = car.odo + on - T.WHEELS * long, car.odo + on - (1 - T.WHEELS) * long
					while fore and a > fore.to do
						fore = fore.next
					end
					while back and b > back.to do
						back = back.next
					end
					if not fore or not back then
						break
					end
					local front, rear = T.spotAt(fore.way, a - fore.from), T.spotAt(back.way, b - back.from)
					local way = flat(front - rear).Unit
					if car.side then
						local right = Vector3.new(-way.Z, 0, way.X)
						front, rear = front + right * T.sideAt(car, a), rear + right * T.sideAt(car, b)
						way = flat(front - rear).Unit
					end
					local mid = (front + rear) / 2
					table.insert(cut.boxes, { x = mid.X, y = mid.Y, z = mid.Z, lx = way.X, lz = way.Z, on = on })
				end
				table.insert(cuts, cut)
				cutOf[car] = cut
			end
		end
	end
	-- Whether p at x, z would be in the way of one of those, or nearer to it than `gap`: which, how far it goes on till then, how deep in there p would be
	-- at the most, and the way out (x, z).
	local function swept(p, x, z, gap)
		for _, cut in cuts do
			local moved, first, deep, outX, outZ = cut.car.odo - cut.odo, nil, 0, 0, 0
			for _, box in cut.boxes do
				local dx, dz = x - box.x, z - box.z
				local side = dz * box.lx - dx * box.lz
				local depth = cut.wide + p.r + gap - math.abs(side)
				if depth > 0 and box.on > moved - EVERY and math.abs(dx * box.lx + dz * box.lz) < cut.half + p.r + gap and math.abs(p.py - box.y) < 8 then
					first = first or box.on - moved
					if depth > deep then
						local to = if side < 0 then -1 else 1
						deep, outX, outZ = depth, -box.lz * to, box.lx * to
					end
				end
			end
			if first then
				return cut, first, deep, outX, outZ
			end
		end
		return nil
	end

	-------------------- Crosswalks --------------------

	-- What the lights at a crosswalk say: true: walk; false: wait; nil: there are none (or they're dark). (Without any for those on foot: walk while the cars there have
	-- red, but not while bikes have a green that the cars haven't: attribute BikesGo of their stop nodes, see LightScript.)
	local function lightsSay(C)
		if #C.signals > 0 then
			-- (where it isn't the hand that flashes as walking ends, each says so itself: see LightScript)
			local go = C.signals[1].model:GetAttribute("Go")
			if go ~= nil then
				return go == true
			end
			local walk, dont = lit(C.signals[1].walk), lit(C.signals[1].dont)
			C.lit = if walk or dont then T.now else C.lit
			if T.now - (C.lit or -100) < 1.5 then -- (a hand that flashes is dark half the time)
				return walk
			end
		end
		local red = nil
		for node in C.stops do
			local light = T.lightAt(node)
			if light ~= nil then
				red = (red == nil or red) and light and node.inst:GetAttribute("BikesGo") ~= true
			end
		end
		return red
	end

	-- Whether somebody at t over crosswalk C, going the way `dir` (1: from its first end), would step out before a car that can't stop any more (or, from the
	-- curb, only where bikes ride), or into one that's there: in the lanes still before it, no further on than `reach`.
	local function carComes(C, t, dir, reach)
		local soft = 2 * set.Braking * SOFT
		for _, lane in C.lanes do
			local on = (lane.t - t) * dir
			if on > (if reach < 100 then wide - 0.3 else 0) and on - wide < reach then
				for leg in lane.way.comers do
					local car = leg.car
					local near = leg.from + lane.s - C.half - 1.5 - car.odo -- (till its front is there)
					if near + 2 * C.half + 3 + car.length > 0 and (near < -1 or car.speed ^ 2 > soft * math.max(near, 0) + 0.5
						or (reach > 100 and T.onBikes and T.onBikes(car, near - 0.5))) then -- (it'd have to stand in the way of bikes: see Bikes)
						return true
					end
				end
			end
		end
		return false
	end

	-- How far ahead they look for them (seconds): as long as it takes the slowest of them to walk that far, and a little.
	local function lookAhead(long)
		return math.min(long / set.PeopleSpeed + EARLY + 1, 15)
	end
	-- Where a player's vehicle gets to crosswalks, if it drives on as it does: along its lane, wherever that leads, or straight on, or round as it
	-- turns; worked out once for each time it's been looked at (see Others). { [crosswalk] = { { from, to (which stretch of it that is: how far over
	-- it), near (how far its front is from there), long (how far it goes on from there till it's past it), node, left (the stop line before that, if
	-- there's one, and how far off) } } }.
	local function whereTo(box)
		local over, v, reached, longest = {}, box.speed, {}, 0
		box.over, box.overAt, box.overOf = over, box.read, crossings
		if v == 0 then
			return over
		end
		local ux, uz = box.vx / v, box.vz / v
		local cos, sin = math.abs(ux * box.ax + uz * box.az), math.abs(uz * box.ax - ux * box.az)
		local long, broad = box.l * cos + box.w * sin, box.l * sin + box.w * cos + BESIDE -- (as it goes: half as long and wide)
		local function put(C, t, side, near, node, left, other)
			local half = broad / math.max(math.abs(side), 0.5)
			over[C] = over[C] or {}
			table.insert(over[C], {
				from = math.min(t, other or t) - half, to = math.max(t, other or t) + half, near = near - C.half - 1, long = 2 * C.half + 2 + 2 * long,
				node = node, left = left,
			})
		end
		for _, C in crossings do
			longest = math.max(longest, C.long)
		end
		local soon = lookAhead(longest)
		local function follow(way, at, off, depth, node, left)
			if reached[way] then
				return
			end
			reached[way] = true
			for _, lane in crossed[way] or NONE do
				if lane.s - at + lane.crossing.half + 2 * long > -1 then
					local side = if lane.side < 0 then math.min(lane.side, -0.5) else math.max(lane.side, 0.5)
					-- (as far beside the lane's middle as it is now; after a turn, or in one, it may be back there by then)
					put(lane.crossing, lane.t + off / side, side, lane.s - at, node, left, if way.turn or depth > 0 then lane.t else nil)
				end
			end
			local rest = way.length - at
			if way.last.kind == "Stop" and rest > -2 and not node then
				node, left = way.last, rest
			end
			local nexts, straight = if rest < v * soon and depth < 5 then way.nexts else NONE, false
			for _, after in nexts do
				straight = straight or not after.turn or after.turn == "Straight"
			end
			for _, after in nexts do
				-- (it may turn where it's slow enough for that; and where there's no way straight on, it has to)
				local turns = (not straight or v < 1.7 * after.slowest) and after.turn ~= "UTurn"
				if not after.turn or after.turn == "Straight" or #nexts == 1 or turns then
					follow(after, -rest, off, depth + 1, node, left)
				end
			end
		end
		local lanes = box.lanes or NONE
		for i = #lanes, 1, -1 do -- (the last is the lane itself; those before it are turns that begin there: not if it's too fast for them)
			local way, c = lanes[i].way, lanes[i].c
			if #lanes == 1 or not way.turn or way.turn == "Straight" or v < 1.7 * way.slowest then
				follow(way, c.s + c.ex, c.off, 0, nil, nil)
			end
		end
		-- (the way it goes otherwise: from its rear on; in a lane, only what it's over now)
		local track, x, z, far = { box.x - ux * long, box.z - uz * long, -long, box.x + ux * long, box.z + uz * long, long }, box.x, box.z, 0
		if #lanes == 0 then
			local step = 0.35
			local c, s = math.cos(box.turn * step), math.sin(box.turn * step)
			track = { track[1], track[2], track[3], x, z, 0 }
			for i = 1, 5 do
				-- (as it has turned for a second and a half, it drives straight on)
				local by = if i < 5 then v * step else v * math.max(soon - 4 * step, 0) + long
				if i < 5 then
					ux, uz = ux * c - uz * s, ux * s + uz * c
				end
				x, z, far = x + ux * by, z + uz * by, far + by
				table.move({ x, z, far }, 1, 3, #track + 1, track)
			end
		end
		for _, C in crossings do
			local reach = (if #lanes == 0 then v * soon else 0) + 2 * long + C.long
			if (C.a.at.X - box.x) ^ 2 + (C.a.at.Z - box.z) ^ 2 < reach * reach and math.abs(C.a.at.Y - box.y + box.h) < 8 then
				for _, piece in C.path do
					local p, r = piece[1], piece[2] - piece[1]
					for i = 1, #track - 5, 3 do
						local qx, qz, wx, wz = track[i], track[i + 1], track[i + 3] - track[i], track[i + 4] - track[i + 1]
						local den = r.X * wz - r.Z * wx
						local t, u = ((qx - p.X) * wz - (qz - p.Z) * wx) / den, ((qx - p.X) * r.Z - (qz - p.Z) * r.X) / den
						if den ~= 0 and t > -0.3 and t < 1.3 and u >= 0 and u < 1 then
							local side = den / math.max(flat(r).Magnitude * math.sqrt(wx * wx + wz * wz), 1e-6)
							put(C, piece[3] + t * r.Magnitude, side, track[i + 2] + (track[i + 5] - track[i + 2]) * u - long, nil, nil)
						end
					end
				end
			end
		end
		return over
	end
	-- Players' vehicles near crosswalk C (it looks round ten times a second at the most), and what its lights say.
	local function lookRound(C)
		if T.now >= (C.looks or 0) then
			local middle = (C.a.at + C.b.at) / 2
			C.looks, C.others = T.now + 0.1, T.othersNear(middle.X, middle.Z, C.long / 2 + 12, lookAhead(C.long), C.others or {})
			C.says = if #C.others > 0 then lightsSay(C) else nil
		end
		return C.others
	end
	-- Whether a player's vehicle comes for p, at t over crosswalk C and going the way `dir`: it'd be there before p is out of its way again, if both go
	-- on as they do. Not one that's slow and can stop before p easily, as cars do; nor one that has a red light ahead, or people the walk signal, while
	-- it still may brake for that. `reach`: see carComes.
	local function otherComes(p, C, t, dir, reach)
		local pace, early = p.pace * 1.15, if reach < 100 then JUST else EARLY
		for _, box in lookRound(C) do
			for _, hit in (if box.overAt == box.read and box.overOf == crossings then box.over else whereTo(box))[C] or NONE do
				local v, aside = box.speed, math.max(math.abs(p.x) - C.half, 0)
				local gone = v * (T.now - box.read)
				local near, a, b = hit.near - gone - aside, (hit.from - t) * dir, (hit.to - t) * dir
				a, b = math.min(a, b), math.max(a, b) -- (how far it is to its way, and till that's crossed)
				if b > 0 and near + hit.long + 2 * aside > 0 and (reach > 100 or (a > -0.5 and a < reach)) then
					local comes
					if v < SLOW then
						comes = near < -1 or v * v > 2 * set.Braking * SOFT * math.max(near, 0) + 0.5
					else
						local out = (b + 2 * p.r) / pace + math.max(pace - p.speed, 0) / 40
						comes = near / v < out + early and (near + hit.long + 2 * aside) / v > math.max(a, 0) / pace - early
					end
					if comes and near > 0 then
						local node = hit.node
						local light, control = if node then T.lightAt(node) else nil, node and node.control
						local stops = node and (light == true or (light == nil and (control == "Stop" or control == "Yield")))
						local left = if stops then hit.left - gone elseif C.says == true then near else 0
						if left > 0 then
							local need = v * v / (2 * left)
							comes = not ((need < GENTLY and left > LATE * v) or (need < 4 * GENTLY and box.slows > 0.6 * need))
						end
					end
					if comes then
						return true
					end
				end
			end
		end
		return false
	end

	-- How p gets round what stands on crosswalk C in its way, a player's vehicle: how far to the right of the path it has to be for that (`side`: where
	-- it'd be else), and whether it can't go on before it is; nil: there's nothing in its way. ahead: who's before it there, if anybody is.
	local function goRound(p, C, side, way, right, ahead)
		local shut, now = nil, false
		local function add(x, z, long, broad)
			local on, off = (x - p.px) * way.X + (z - p.pz) * way.Z, (x - p.from.at.X) * right.X + (z - p.from.at.Z) * right.Z
			if on + long > 0 and on - long < 4 then
				shut = shut or {}
				table.insert(shut, { off - broad, off + broad, on - long })
			end
		end
		for _, box in lookRound(C) do
			if box.speed == 0 and math.abs(box.y - box.h - p.py) < 6 then
				local cos, sin = math.abs(box.ax * way.X + box.az * way.Z), math.abs(box.ax * right.X + box.az * right.Z)
				add(box.x, box.z, box.l * cos + box.w * sin + p.r + CLEAR, box.l * sin + box.w * cos + p.r + CLEAR)
			end
		end
		if not shut then
			return nil
		end
		local x = (p.at - p.from.at):Dot(right)
		if ahead and x > 0 and ahead.look:Dot(way) < -0.3 then
			add(ahead.px, ahead.pz, p.r + ahead.r, p.r + ahead.r + 0.1) -- (it gives way to the right, further out: the other stays close to the vehicle)
		end
		local best, least = nil, 30
		local function try(to)
			for _, one in shut do
				if to > one[1] and to < one[2] then
					return
				end
			end
			local cost = math.abs(to - x) + (if math.abs(to) > p.edge.half - p.r + 0.1 then 3 else 0)
			if cost < least then
				best, least = to, cost
			end
		end
		try(side)
		for _, one in shut do
			try(one[1] - 0.01)
			try(one[2] + 0.01)
		end
		local free = true
		for _, one in shut do
			if x > one[1] + 0.05 and x < one[2] - 0.05 then
				free, now = false, now or one[3] < 0.2 + p.speed * STEP + p.speed ^ 2 / 60 -- (as far ahead as it takes to stand still)
			end
		end
		if not best or (free and best == side) then
			return nil -- (there's no way round; or it's in nobody's way)
		end
		return best, now
	end

	-- How far on a car may drive for those on foot (a hook, see T.on.stop): up to a crosswalk ahead somebody is on, or about to go over, till they're past its
	-- lane; if it can still stop there. And up to where its side would come over somebody (see lookOut).
	local function yields(car)
		local speed, leg, stop = car.speed, car.head, nil
		local cut = cutOf[car]
		for _, p in if cut then cut.near else {} do
			for _, box in if p.square then cut.boxes else {} do
				local dx, dz, go = p.px - box.x, p.pz - box.z, box.on - (car.odo - cut.odo)
				if go > -EVERY and math.abs(dz * box.lx - dx * box.lz) < cut.wide + p.r + 0.25 and math.abs(dx * box.lx + dz * box.lz) < cut.half + p.r + 0.25
					and math.abs(p.py - box.y) < 8 then
					-- (as hard as it can brake, if it comes to that)
					stop = math.min(stop or math.huge, math.max(go - EVERY - 0.3, if speed > 1 then speed * speed / (2.2 * set.Braking) else 0))
					car.cause = car.cause or speed < 2
					break
				end
			end
		end
		car.walks = stop -- (see Bikes)
		if not next(active) then
			return stop
		end
		-- (as hard as it brakes by itself, or a little harder: a brisk driver begins to later than others)
		local hard = 2 * set.Braking * math.max(HARD, T.EASE * (car.push or 1) * 1.05)
		local far = car.odo + speed * speed / (2 * set.Braking * SOFT) + speed + 12
		while leg and leg.from < far do
			for _, lane in crossed[leg.way] or {} do
				local C = lane.crossing
				local near = if active[C] then leg.from + lane.s - C.half - 1.5 - car.odo else -1
				if near > -1.2 and (speed < 2.5 or speed * speed <= hard * math.max(near, 0)) then
					local held = T.now - C.claim < 0.4 and not (T.onBikes and T.onBikes(car, near - 0.5)) -- (they let that one by: see carComes)
					for p in if held then {} else C.people do
						held = held or (lane.t - p.t) * p.dir > -wide - p.r
					end
					if held and (not stop or near < stop) then
						stop = math.max(near - 0.5, speed * speed / (2 * set.Braking)) -- (rather a little further than braking harder than that)
						if near < 8 and speed < 2 then
							C.held = T.now -- (somebody waits for those on foot)
							car.cause = true
						end
					end
				end
			end
			leg = leg.next
		end
		car.walks = stop
		return stop
	end

	-- Whether p, waiting at one end of crosswalk C, may go now.
	local function mayCross(p, C)
		local says = lightsSay(C)
		for _, button in if says == false then C.buttons else {} do
			if button:GetAttribute("Pushed") ~= true and T.now - (C.pushed or -100) > 1 then
				C.pushed = T.now
				button:SetAttribute("Pushed", true)
			end
		end
		if says == false or T.now - p.waits < GLANCE then
			return false
		elseif says == nil and T.now < C.rest then
			return false
		end
		if says == nil and C.held and T.now - C.held < 1 and T.now - (C.since or T.now) > HOLD then
			C.rest, C.since = T.now + TURN, nil -- (cars have waited long enough)
			return false
		end
		-- (several who come off it here go first)
		local off = 0
		for q in C.people do
			off += if q.dir ~= (if p.to == C.a then 1 else -1) and math.abs(q.t - p.to.t) < 6 then 1 else 0
		end
		if off > 1 then
			return false
		end
		if T.othersNear and otherComes(p, C, p.to.t, if p.to == C.a then 1 else -1, math.huge) then
			return false -- (no car has to wait for it meanwhile)
		end
		C.claim, active[C] = T.now, true
		return not carComes(C, p.to.t, if p.to == C.a then 1 else -1, math.huge)
	end

	-------------------- Level crossings --------------------

	-- Those there are: { models (the road's and the tracks': they're one), x, y, z, lx, lz (where, and the way its tracks go), deep (how far beside their middle one mustn't
	-- be), half (how far along them the road reaches, sidewalks and all), closed }. They're found by themselves, not by the paths: it needs none made anew.
	local rails, CLEARLY = {}, 2.2 -- (CLEARLY: how far off the paving there one keeps: a train is wider than its rails; studs)
	local function findRails()
		table.clear(rails)
		for _, model in T.crossings do
			local at, look = model:GetPivot().Position, flat(model:GetPivot().LookVector)
			local r = nil
			for _, one in rails do
				r = if (Vector3.new(one.x, one.y, one.z) - at).Magnitude < 3 then one else r
			end
			if not r then
				look = if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis
				r = { models = {}, x = at.X, y = at.Y, z = at.Z, lx = look.X, lz = look.Z, deep = 5.5, half = 14, closed = false }
				table.insert(rails, r)
			end
			table.insert(r.models, model)
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and d.Name == "CrossingPanel" then
					local v, s, frame = d.Position - at, d.Size / 2, d.CFrame
					local function reach(x, z)
						local way = Vector3.new(x, 0, z)
						return math.abs(v:Dot(way)) + math.abs(frame.XVector:Dot(way)) * s.X + math.abs(frame.YVector:Dot(way)) * s.Y + math.abs(frame.ZVector:Dot(way)) * s.Z
					end
					r.deep, r.half = math.max(r.deep, reach(-r.lz, r.lx)), math.max(r.half, reach(r.lx, r.lz))
				end
			end
		end
		for _, r in rails do
			r.deep += CLEARLY
		end
	end
	local there = {}
	-- Whether there's no room behind the rails at r for p, who goes over them the way `toward` says: somebody who goes the same way stands on them, or right after them.
	local function isFull(p, r, toward)
		for _, q in nearby(p, p.px, p.py, p.pz, 2 * r.deep + 6, there) do
			local dx, dz = q.px - r.x, q.pz - r.z
			local on = (dz * r.lx - dx * r.lz) * math.sign(toward)
			if on > -r.deep and on < r.deep + 3 and q.speed < 2 and (q.look.Z * r.lx - q.look.X * r.lz) * toward > 0
				and math.abs((q.px - p.px) * r.lx + (q.pz - p.pz) * r.lz) < 6 then
				return true
			end
		end
		return false
	end
	-- What p, who's to be at x, z just now and goes on the way wx, wz, is to do about the rails: "Wait": it'd step onto them where it's closed, or where there's no room
	-- behind them; "Leave": it's on them, and off them it goes; "Back": it has only just set foot there; nil: nothing.
	local function atRails(p, x, z, wx, wz)
		for _, r in rails do
			local dx, dz = x - r.x, z - r.z
			if r.shut and math.abs(dx * r.lx + dz * r.lz) < r.half + 6 and math.abs(p.py - r.y) < 6 then
				local off, toward = dz * r.lx - dx * r.lz, wz * r.lx - wx * r.lz
				local far, into = math.abs(off) - r.deep, off * toward < 0
				if far <= 0 then
					return if not r.closed then nil elseif into and far > -CLEARLY then "Back" else "Leave"
				elseif into and far < 0.5 + p.speed * STEP * 2 + p.speed ^ 2 / 60 and (r.closed or isFull(p, r, toward)) then
					return "Wait"
				end
			end
		end
		return nil
	end
	-- Whether a place is on the rails at one that's closed, or right beside them: nobody comes in there.
	local function onRails(at)
		for _, r in rails do
			local dx, dz = at.X - r.x, at.Z - r.z
			if r.closed and math.abs(dz * r.lx - dx * r.lz) < r.deep + 3 and math.abs(dx * r.lx + dz * r.lz) < r.half + 6 then
				return true
			end
		end
		return false
	end
	-- Whether p is near one that's closed, or was not long ago: those who have waited there on either side set off all at once then, and pass one another only if each side
	-- keeps to its right, one behind another.
	local function inCrowd(p)
		for _, r in rails do
			if T.now - (r.shut or -100) < 30 and math.abs((p.pz - r.z) * r.lx - (p.px - r.x) * r.lz) < r.deep + 16
				and math.abs((p.px - r.x) * r.lx + (p.pz - r.z) * r.lz) < r.half + 6 then
				return true
			end
		end
		return false
	end

	-------------------- Walking --------------------

	local function turnBack(p)
		leaveCrossing(p)
		p.from, p.to, p.s, p.x = p.to, p.from, p.edge.long - p.s, -p.x
		p.side = math.min(p.r + 0.1, math.max(p.edge.half - p.r, 0))
		p.stood = nil
	end

	-- Somebody's been in p's way for a while: it squeezes past after some time, and turns round after some more.
	local function stands(p)
		p.stood = p.stood or T.now + math.random()
		p.tight = if T.now - p.stood > STUCK then T.now + 2.5 else p.tight
		local C = p.over
		if C and (p.from == C.a or p.from == C.b) and p.s < 2.5 and T.now - p.stood > TIRED / 2 then
			-- (only just on the crosswalk: back to the curb, for those who come off it; it's on it till it's there)
			p.from, p.to, p.s, p.x, p.dir, p.stood = p.to, p.from, p.edge.long - p.s, -p.x, -p.dir, nil
			p.side = math.min(p.r + 0.1, math.max(p.edge.half - p.r, 0))
		elseif T.now - p.stood > TIRED and not C and not p.waits then
			turnBack(p)
		end
	end

	-- Moves p on for dt seconds; returns true once it's to go.
	local function walk(p, dt)
		local C, want, back = p.over, p.pace, 0
		-- (at the curb: it waits there)
		if p.waits then
			want = 0
			if mayCross(p, p.spot) then
				local at = p.to
				for _, link in at.links do
					if link.edge.crossing == p.spot then
						p.over, p.dir, p.t = p.spot, if at == p.spot.a then 1 else -1, at.t
						p.over.people[p] = true
						p.spot.waits[at], p.spot, p.end_, p.waits = nil, nil, nil, nil
						onto(p, at, link)
						break
					end
				end
				C, want = p.over, p.pace
			elseif T.now - p.waits > GIVE_UP then
				turnBack(p)
			elseif swept(p, p.px, p.pz, 0.5) then
				back = -3 -- (a step back, while a long car's side comes over the curb)
			elseif p.s < p.edge.long - 0.01 and not swept(p, p.px + p.look.X * 0.6, p.pz + p.look.Z * 0.6, 0.5) then
				back = 2.5
			end
		end
		if C then
			p.t = p.from.t + (p.to.t - p.from.t) * math.clamp(p.s / p.edge.long, 0, 1)
			-- (it looks again before each lane, as far ahead as it takes to stand still)
			local reach = 0.6 + p.speed * STEP + p.speed ^ 2 / 60
			if carComes(C, p.t + p.dir * p.r, p.dir, reach) then
				want = 0
			elseif T.othersNear then
				-- (once it has stopped for one, it doesn't walk up to it as that turns away a little)
				if otherComes(p, C, p.t + p.dir * p.r, p.dir, reach + (if T.now - (p.halted or -9) < 0.3 then 1.5 else 0)) then
					want, p.halted = 0, T.now
				end
			end
			local cut, soon = nil, nil
			if #cuts > 0 and not swept(p, p.px, p.pz, 0.3) then
				cut, soon = swept(p, p.px + p.look.X * (0.4 + p.speed * STEP * 2), p.pz + p.look.Z * (0.4 + p.speed * STEP * 2), 0.3)
			end
			if cut and cut.car.speed ^ 2 > 1.6 * set.Braking * math.max(soon - EVERY, 0) + 0.5 then
				want = 0 -- (nor into a long one's side)
			end
			want *= 1.15
		end

		local to, way, right = spot(p, p.s, p.x)
		local crowd = rails[1] ~= nil and inCrowd(p)
		local todo = if rails[1] and want > 0 then atRails(p, to.X, to.Z, way.X, way.Z) else nil
		if todo == "Back" then
			turnBack(p)
			return false
		elseif todo then
			want, p.rails = if todo == "Wait" then 0 else 1.3 * want, if todo == "Wait" then T.now else p.rails
		end
		-- whoever is ahead: round them, or behind them
		local ahead, near, off = nil, LOOK, 0
		local wx, wz = way.X, way.Z
		for _, q in nearby(p, p.px, p.py, p.pz, LOOK, round) do
			local dx, dz = q.px - p.px, q.pz - p.pz
			local along, side = dx * wx + dz * wz, dz * wx - dx * wz
			if along > 0 and along < near and math.abs(side) < p.r + q.r then
				ahead, near, off = q, along, side
			end
		end
		if ahead and p.rails and T.now - p.rails < 0.5 and near < 2.8 and ahead.look:Dot(way) < -0.5 and 2 * math.max(p.edge.half - p.r, 0) < p.r + ahead.r then
			-- (it waits where there's no room for two, and somebody comes off the rails: it goes back)
			p.rails = nil
			turnBack(p)
			return false
		elseif ahead and crowd and ahead.look:Dot(way) > 0.5 then
			-- (nobody goes round another there: whoever comes the other way needs the room)
			local waits = ahead.rails and T.now - ahead.rails < 0.5
			if near < p.r + ahead.r + 1 then
				want, p.rails = if waits then 0 else math.min(want, ahead.speed), if waits then T.now else p.rails
			end
			ahead = nil
		end
		local side, close, behind = p.side, if p.tight and T.now < p.tight then SQUEEZE else 1, false
		side = if crowd then math.min(p.r + 0.5, math.max(p.edge.half - p.r, 0)) else side
		if ahead and (ahead.look:Dot(way) < 0.5 or ahead.speed < math.min(want, p.pace) - 0.2 or near < p.r + ahead.r + 0.6) then
			local lim, room = math.max(p.edge.half - p.r, 0), (p.r + ahead.r) * close + 0.05
			local meets = ahead.look:Dot(way) < 0
			local a, b = p.x + off + room, p.x + off - room -- (past it on the right, on the left)
			side = if a <= lim and (meets or b < -lim) then a elseif b >= -lim then b elseif a <= lim then a else p.side
			if near < room + 0.6 and math.abs(off) < room - 0.2 then
				want = math.min(want, math.max(ahead.look:Dot(way), 0) * ahead.speed)
				behind = want < 0.3 and not p.waits -- (two may stand before each other like this: neither takes a step then that'd be in the other's way)
			end
		end
		-- a long car's side comes over where it walks: past that on the side away from it, or else it waits till that's gone; who's in there already gets out
		-- (but where such a car stands and waits too, one of them has to go on)
		local slide, held = 2.5, false
		if #cuts > 0 and not C and not p.waits then
			local lim, ahead2 = math.max(p.edge.half - p.r, 0), 0.8 + p.speed * 0.35
			local cut, _, deep, outX, outZ = swept(p, p.px, p.pz, 0.5)
			local to = if cut then outX * right.X + outZ * right.Z else 0
			if cut then
				held = outX * wx + outZ * wz < -0.3
				side = if math.abs(to) > 0.2 then math.clamp(p.x + deep / to, -lim, lim) else side
				slide = 6
			else
				cut, _, deep, outX, outZ = swept(p, p.px + wx * ahead2 + right.X * (side - p.x), p.pz + wz * ahead2 + right.Z * (side - p.x), 0.5)
				if cut then
					to = outX * right.X + outZ * right.Z
					side = if math.abs(to) > 0.2 then math.clamp(side + deep / to, -lim, lim) else side
					slide = 5
					held = swept(p, p.px + wx * ahead2 + right.X * (side - p.x), p.pz + wz * ahead2 + right.Z * (side - p.x), 0.45) ~= nil
						or (math.abs(side - p.x) > 0.6 and swept(p, p.px + wx * ahead2, p.pz + wz * ahead2, 0.3) ~= nil)
				end
			end
			p.gave = if held then p.gave or T.now else nil
			if held and not (cut.car.speed < 0.5 and T.now - p.gave > 2.5) then
				want = 0
			end
		end
		-- a player's vehicle stands on the crosswalk: along its side, round behind it or before it, and back onto the crosswalk
		local bound, along = p.edge.half, false
		if C and T.othersNear then
			local lim = math.max(p.edge.half - p.r, 0)
			local to, now = goRound(p, C, side, way, right, ahead)
			if to then
				side, slide, want = to, p.pace, if now then 0 else want
				bound, along = math.huge, now
			elseif math.abs(p.x) > lim + 0.3 then
				slide, want = p.pace, math.min(want, if (if p.dir > 0 then C.long - p.t else p.t) < 1 then 0 else 0.35 * p.pace)
				bound = math.huge
			end
		end
		p.x += math.clamp(math.clamp(side, -bound, bound) - p.x, -slide * dt, slide * dt)

		-- on: to the point ahead on its line, unless somebody's there
		p.speed += math.clamp(want - p.speed, -30 * dt, 20 * dt)
		local s = math.clamp(p.s + (p.speed + back) * dt, if back < 0 then math.min(p.s, math.max(p.edge.long - 3, 0)) else 0, p.edge.long)
		local goal = spot(p, s, p.x)
		local step = goal - p.at
		local most = math.max(p.speed, if want > 0 then 2.5 else 1, math.abs(back), if slide > 2.5 then slide else 0) * dt * 1.25
		local moved = if step.Magnitude > most then p.at + step.Unit * most else goal
		if (p.waits and step.Magnitude < 0.02) or inWay(p, moved.X, moved.Z, close) then
			-- (aside, if that's free: from where it really is, and never off what's walked on)
			local lim, x = math.max(p.edge.half - p.r, 0), (p.at - p.from.at):Dot(right)
			lim = if bound == math.huge then math.max(lim, math.abs(x), math.abs(side)) else lim
			local aside = p.at + right * (math.clamp(x + math.clamp(side - x, -slide * dt, slide * dt), -lim, lim) - x)
			moved = if p.waits or inWay(p, aside.X, aside.Z, close) then p.at else aside
			p.x = if p.waits then p.x else math.clamp((moved - p.from.at):Dot(right), -lim, lim)
			p.speed = math.min(p.speed, 0.5)
			if want > 0 or behind or along then
				stands(p)
			end
			s = p.s
		else
			-- (not further along than it is: round a corner it has some way to go)
			s = if (goal - moved).Magnitude > 1.2 then p.s else s
			if behind and p.speed < 0.5 then
				local from = p.from
				stands(p)
				s = if p.from ~= from then p.s else s
			else
				p.stood = nil
			end
		end
		local gone = flat(moved - p.at)
		p.s = s
		put(p, moved)
		p.swing += gone.Magnitude * 6.5 / p.kind.high
		-- the way it goes, or, standing, on over the road
		local face = if gone.Magnitude > 0.35 * p.pace * dt then gone.Unit elseif p.waits then flat(p.spot.a.at + p.spot.b.at - 2 * p.to.at) else way
		face = if face.Magnitude > 1e-3 then face.Unit else way
		if p.look:Dot(face) < 0.9995 then
			local look = p.look:Lerp(face, math.min(8 * dt, 1))
			p.look = if look.Magnitude > 0.05 then flat(look).Unit else Vector3.new(-p.look.Z, 0, p.look.X)
		end

		-- on from one piece of the path to the next
		if p.s >= p.edge.long - 0.02 and not p.waits then
			local at, link = p.to, nil
			if p.over and at.crossing == p.over then
				leaveCrossing(p) -- (across)
				link = choose(p, at, p.from)
				if link and link.edge.crossing then
					link = nil
				end
			elseif p.over then
				for _, l in at.links do
					link = if l.to ~= p.from and l.edge.crossing == p.over then l else link
				end
			else
				link = choose(p, at, p.from)
			end
			if link and link.edge.crossing and not p.over then
				-- (it waits at the curb till it may go)
				leaveCrossing(p)
				p.spot, p.end_, p.waits = at.crossing, at, T.now
				at.crossing.waits[at] = p
			elseif link then
				if not p.over then
					leaveCrossing(p)
				end
				onto(p, at, link)
				if link.to.crossing and #link.to.links == 2 and not p.over then
					link.to.crossing.waits[link.to] = p -- (its spot at the curb)
					p.spot, p.end_ = link.to.crossing, link.to
				end
			elseif #at.links == 1 and p.away > SIGHT and math.random() < 0.7 then
				return true -- (at the end of the path: others come elsewhere)
			else
				turnBack(p)
			end
		end
		return false
	end

	-------------------- Coming and going --------------------

	-- One more, if there's a place for one: anywhere (at first), or where a path ends, out of players' sight if that can be. Returns whether it came.
	local function bring(first)
		local near = set.ComeIn == "Near Players"
		if near and #players == 0 then
			return false
		end
		local best, most = nil, -1
		for _ = 1, if first and not near then 2 else 12 do
			local from, link, s
			if not first and not near and #ends > 0 and math.random() < 0.8 then
				from = ends[math.random(#ends)]
				link, s = from.links[1], 0
			else
				local edge = edges[math.random(#edges)]
				if not edge.crossing and not edge.a.crossing and not edge.b.crossing then
					from = if math.random() < 0.5 then edge.a else edge.b
					for _, l in from.links do
						link = if l.edge == edge then l else link
					end
					s = math.random() * edge.long
				end
			end
			if link then
				local at = from.at:Lerp(link.to.at, s / link.edge.long)
				local far = nearestPlayer(at)
				local good = if near then (if far > set.NearPlayers then -1 else math.min(far, 150)) else math.min(far, SIGHT + 1)
				if good > most then
					best, most = { from = from, link = link, s = s }, good
				end
			end
		end
		if not best or (not first and most < (if near then math.min(40, set.NearPlayers / 3) else 60)) then
			return false
		end
		local kind = kinds[math.random(#kinds)]
		local p = {
			kind = kind, r = kind.r, look = Vector3.zAxis, pace = set.PeopleSpeed * (0.85 + 0.3 * math.random()), speed = 0, swing = math.random() * 6,
			due = T.now + math.random() * STEP, last = T.now, x = 0,
		}
		onto(p, best.from, best.link)
		p.s, p.x = best.s, p.side
		local at, way = spot(p, p.s, p.x)
		p.look, p.away = way, nearestPlayer(at)
		if #nearby(p, at.X, at.Y, at.Z, 2 * BODY + 1, round) > 0 or (rails[1] and onRails(at)) then
			return false
		end
		put(p, at)
		local model = kind.model:Clone()
		p.model, p.root, p.joints = model, model.PrimaryPart, {}
		for _, d in model:GetDescendants() do
			local how = if d:IsA("Motor6D") and d.Part0 and d.Part1 then SWING[string.gsub(d.Name, " ", "")] else nil
			if how then
				table.insert(p.joints, {
					joint = d, rest = d.C0, axis = d.Part0.CFrame:VectorToObjectSpace(kind.right).Unit, way = how[1], far = how[2], one = how[3] == true,
				})
			end
		end
		show(p, 0)
		model.Parent = holder
		table.insert(people, p)
		return true
	end

	local nextLook, nextOne = 0, 0
	local function tick()
		if T.now >= nextLook then
			nextLook = T.now + 0.25
			for _, r in rails do
				r.closed = false
				for _, model in r.models do
					r.closed = r.closed or model:GetAttribute("Active") == true
				end
				r.shut = if r.closed then T.now else r.shut
			end
			table.clear(players)
			for _, player in Players:GetPlayers() do
				local body = player.Character and player.Character.PrimaryPart
				if body then
					table.insert(players, body.Position)
				end
			end
			local waiting = {}
			for C in active do
				if not next(C.people) and T.now - C.claim > 1 then
					active[C], C.since = nil, nil
				else
					C.since = if C.held and T.now - C.held < 1 then C.since or T.now else nil
				end
			end
			for i = #people, 1, -1 do
				local p = people[i]
				if p.waits then
					table.insert(waiting, p.at)
				end
				-- (with Near Players: those far from every one of them go, and others come where they are)
				local far = set.ComeIn == "Near Players" and nearestPlayer(p.at) > 1.25 * set.NearPlayers
				p.far = if far then p.far or T.now else nil
				if i > set.MaxPeople or (p.far and T.now - p.far > 5) then
					remove(p)
				end
			end
			shared.RoadBuilderWaiting = waiting -- (traffic lights that change when someone waits count them: see LightScript)
		end
		if #people < set.MaxPeople and T.now >= nextOne then
			nextOne = T.now + 0.15
			bring(false)
		end
		if T.now >= nextCut then
			lookOut()
		end
		for i = #people, 1, -1 do
			local p = people[i]
			if T.now >= p.due then
				local dt = math.min(T.now - p.last, 0.2)
				p.last, p.due = T.now, math.max(p.due + STEP, T.now)
				local at, look = p.at, p.look
				p.away = nearestPlayer(at)
				local ok, gone = pcall(walk, p, dt)
				if not ok then
					say("somebody walking was taken away, as something went wrong: " .. tostring(gone))
				end
				if not ok or gone or not p.root.Parent then
					remove(p)
				elseif p.at ~= at or p.look ~= look or (p.bend or 0) > 0.05 then
					show(p, p.away)
				elseif p.waits then
					p.due += STEP -- (who just stands there needn't look about so often)
				end
			end
		end
	end
	-- (those on the road, for cars to stop for)
	T.onFoot = T.onFoot or {}
	local function onRoad(list)
		table.clear(T.onFoot)
		for C in active do
			for p in C.people do
				table.insert(list, p.at + Vector3.new(0, 2.5, 0))
				T.onFoot[#list] = true
			end
		end
	end
	local function sizes()
		wide = 0
		for _, size in T.sizes or {} do
			wide = math.max(wide, size.width / 2)
		end
		wide = math.max(wide, 3) + 1.7
	end

	-------------------- On and off --------------------

	local hooks = { tick = tick, walkers = onRoad, stop = yields, meets = sizes }
	local running, starting, asked = false, false, 0 -- (asked: how many times they've been turned on or off, or are to look otherwise)
	local function stop()
		for name, fn in hooks do
			local i = table.find(on[name], fn)
			if i then
				table.remove(on[name], i)
			end
		end
		for i = #people, 1, -1 do
			remove(people[i])
		end
		if holder then
			holder:Destroy()
		end
		holder, running, active, grid, cuts, cutOf, nextCut = nil, false, {}, {}, {}, {}, 0
		shared.RoadBuilderWaiting = nil
		table.clear(T.onFoot)
	end
	-- Starts them. That can take some frames (rest): whenever it has waited it asks over() whether that has been overtaken by another change, and gives up then.
	local function start(over)
		if not readPaths(over) then
			return if over() then nil else say("nobody walks, as there are no walking paths in the Workspace. Make them first (Road Builder: Traffic > AI Cars)")
		elseif not loadModels() then
			return
		end
		for _, d in workspace:GetChildren() do
			if d:GetAttribute(MARK) then
				d:Destroy() -- (those of another copy of this script)
			end
		end
		holder = Instance.new("Folder")
		holder:SetAttribute(MARK, true)
		holder.Name, holder.Parent = "People", workspace
		sizes()
		findRails()
		running, nextLook, nextOne = true, 0, 0
		for name, fn in hooks do
			table.insert(on[name], fn)
		end
		table.clear(players)
		for _, player in Players:GetPlayers() do
			local body = player.Character and player.Character.PrimaryPart
			if body then
				table.insert(players, body.Position)
			end
		end
		for _ = 1, set.MaxPeople * 4 do
			if #people < set.MaxPeople then
				rest()
				if over() then
					return
				end
				bring(true)
			end
		end
	end
	-- Goes by the settings: at first, and when one of them (`name`) has changed.
	local function apply(name)
		local want = set.MaxPeople > 0 and set.Enabled
		if name == "PeopleSpeed" then
			for _, p in people do
				p.pace = set.PeopleSpeed * (0.85 + 0.3 * math.random())
			end
			return
		elseif want == (running or starting) and not (want and name == "PeopleFolder") then
			return -- (how many there are, they see to themselves)
		end
		asked += 1
		if starting then
			return -- (what's starting sees that it's been overtaken, and goes by what's set then)
		end
		starting = true
		local mine
		repeat
			mine = asked
			stop()
			if set.MaxPeople > 0 and set.Enabled then
				local ok, err = pcall(start, function()
					return asked ~= mine
				end)
				if not ok then
					say("nobody walks, as something went wrong: " .. tostring(err))
				end
			end
		until asked == mine
		starting = false
	end
	table.insert(on.changed, function(name)
		if name == "HideNodes" then
			hidePaths()
		elseif name == "MaxPeople" or name == "Enabled" or name == "PeopleFolder" or name == "PeopleSpeed" then
			apply(name)
		end
	end)
	hidePaths()
	apply()
	T.people = people
end
]==],
}
