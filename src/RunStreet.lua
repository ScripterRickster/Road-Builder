--[[
	RunStreet: A part of the script that runs trains (see TrainScript, whose header says what the parts share), a ModuleScript in that named Street: SOURCE is
	what it says.
]]

return {
	NAME = "Street",
	SOURCE = [==[
-- What's on the track or beside it.
-- THINGS: whoever stands on the track ahead, vehicles (AI cars, those with a VehicleSeat, trains that aren't these), and parts that lie there loose: a train sounds
-- its horn and brakes, and stops KEEP before them if it still can; a player it hits all the same is pushed aside, or dies (Hits), and a car is shoved off. A train's
-- cars come into the place only where nothing is in their way.
-- TRAINS THAT AREN'T THESE, anything tagged Train: the track they're on is taken (T.block). SIGNALS beside the track (RailSignals) with the attribute Hold: a train stops
-- before them.
-- FOR TRAMS: the stop lines of the lanes beside their track, by the traffic nodes there (attribute Stop: true: red): a tram stops at them, and drives in only if all of it
-- finds room behind the intersection, or the crosswalk; where it turns there, once no car comes. It's no faster than those lanes' SpeedLimit. The AI cars are told that a
-- tram that stands isn't left there (TrafficWaits), and on which side people get out (TrafficDoors): see DriverOthers.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local Players, CollectionService = game:GetService("Players"), game:GetService("CollectionService")
	local set, on, EASE, BRAKE, UP = T.set, T.on, T.EASE, T.BRAKE, Vector3.yAxis
	local KEEP, LINE, BEFORE = 6, 1.5, 4 -- how far before things, before stop lines, and before signals trains stop (studs)
	local LOOK, AGAIN = 0.1, 4 -- how often a train looks at what it has seen before it (what's new there: every T.LOOK); how often it sounds its horn for that (seconds)
	local LOW, HIGH = 0.9, 7 -- from how high over the rails to how much higher something is in its way (studs)
	local SMALL = 1.2 -- loose parts no bigger than this don't stop a train
	local BESIDE = 14 -- how far beside a tram's track a lane may lie whose lights it goes by (studs)
	local QUEUE = 8 -- how far apart cars stand behind one another (studs)
	local COMES = 4 -- a tram that turns waits for cars that come to its track within so many seconds
	local SHOVED = 30 -- how fast at the most a car is shoved off
	local BEHIND = 60 -- how far behind where a train comes in, or a tram comes back on the other track, there mustn't be a car (studs)
	local NONE = {}
	on.hit = on.hit or {} -- (train, what): it has hit a player, or a car

	-- (where a train's track is at that odo, and which way it goes on there; before the track begins: straight back from there; nil: it doesn't know it that far)
	local function trackAt(train, odo)
		local leg, s = T.legAt(train, odo)
		if not leg then
			return nil
		end
		local p, look = T.spot(leg.piece, s)
		return p + look * (s - math.clamp(s, 0, leg.piece.length)), look * leg.way
	end

	-------------------- Things on the track --------------------

	local leave, holder = {}, nil -- (holder: the folder these trains' cars are in; it's made with the first of them)
	for _, d in workspace:GetDescendants() do
		if d:GetAttribute("RoadBuilderTrainCars") ~= nil or d:GetAttribute("RoadBuilderTraffic") ~= nil or d:GetAttribute("RoadBuilderTrains") ~= nil
			or d:GetAttribute("RoadBuilderWalks") ~= nil then
			table.insert(leave, d)
			holder = if d:GetAttribute("RoadBuilderTrainCars") ~= nil then d else holder
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = leave
	params.MaxParts = 0 -- (all there are: a box may be as long as a train takes to stop)
	table.insert(on.shown, function(train, yes)
		local folder = if yes and train.model then train.model.Parent else nil
		if folder and folder ~= holder then
			holder = folder
			table.insert(leave, folder)
			params.FilterDescendantsInstances = leave
		end
	end)

	local judged = setmetatable({}, { __mode = "k" }) -- (by part: { counts, at (when that was looked up) })
	-- Whether a part is something a train stops for: "Person", "Thing"; false: it isn't.
	local function kindOf(part)
		local kept = judged[part]
		if kept and T.now - kept.at < 3 then
			return kept.counts
		end
		local counts, root, d, own = false, part.AssemblyRootPart or part, part, nil
		while d and d ~= workspace and not counts do
			-- (Road Builder's: what's built never; of an AI car, or somebody who walks, the one part that's all of it)
			if d:GetAttribute("RoadBuilderId") ~= nil then
				break
			elseif d:GetAttribute("RoadBuilderCars") or d:GetAttribute("RoadBuilderPeople") then
				counts = if own and own:IsA("Model") and own.PrimaryPart == part then (if d:GetAttribute("RoadBuilderCars") then "Thing" else "Person") else false
				judged[part] = { counts = counts, at = T.now }
				return counts
			elseif d:IsA("Model") and d:FindFirstChildWhichIsA("Humanoid") and not (d.Parent and d.Parent:GetAttribute("RoadBuilderPeople")) then
				local human = d:FindFirstChildWhichIsA("Humanoid")
				counts = if human.SeatPart and holder and human.SeatPart:IsDescendantOf(holder) then false else "Person"
				break
			elseif d:GetAttribute("TrafficVehicle") == true or CollectionService:HasTag(d, "Train")
				or (d:IsA("Model") and d == part:FindFirstAncestorWhichIsA("Model") and d:FindFirstChildWhichIsA("VehicleSeat", true)) then
				counts = "Thing"
			end
			own = d
			d = d.Parent
		end
		if not counts and not root.Anchored and part.CanCollide and math.max(part.Size.X, part.Size.Y, part.Size.Z) > SMALL then
			counts = "Thing"
		end
		judged[part] = { counts = counts, at = T.now }
		return counts
	end
	local moved = setmetatable({}, { __mode = "k" }) -- (how fast things go, by where they were: { at, time, v })
	local function speedOf(part)
		local was = moved[part]
		if not was or T.now - was.time > 1 then
			moved[part] = { at = part.Position, time = T.now, v = part.AssemblyLinearVelocity }
		elseif T.now - was.time >= 0.09 then
			was.v = (part.Position - was.at) / (T.now - was.time)
			was.at, was.time = part.Position, T.now
		end
		return moved[part].v
	end

	-- The nearest thing on a train's track from `from` to `to` studs before its front: how far off it is, which part, how fast it goes along; nil: none. stands: only what
	-- hardly moves.
	local function nextThing(train, from, to, stands)
		local step = if train.kind.tram then 9 else 24
		local wide = (train.kind.width or 10) + 0.6
		to = math.min(to, train.legs[#train.legs].to - train.odo) -- (as far as it knows its track)
		while from < to do
			-- (one box for all of it that's straight; in bends one for each step)
			local leg, s = T.legAt(train, train.odo + from)
			if not leg then
				break
			end
			local first, last = T.straight(leg.piece, s)
			local reach = math.max(step, if leg.way > 0 then last - s else s - first)
			local a, b = trackAt(train, train.odo + from), trackAt(train, train.odo + math.min(from + reach, to))
			if not b or (b - a).Magnitude < 0.1 then
				break
			end
			local look, long = (b - a).Unit, (b - a).Magnitude
			local right, lift = look:Cross(UP).Unit, UP * (LOW + HIGH / 2)
			local best, what, along = math.huge, nil, 0
			for _, part in workspace:GetPartBoundsInBox(CFrame.lookAt((a + b) / 2 + lift, b + lift), Vector3.new(wide, HIGH, long + 1), params) do
				local kind = kindOf(part)
				if kind then
					local off, s, frame, v = part.Position - a, part.Size / 2, part.CFrame, speedOf(part)
					local far = from + off:Dot(look) - math.abs(frame.XVector:Dot(look)) * s.X - math.abs(frame.YVector:Dot(look)) * s.Y
						- math.abs(frame.ZVector:Dot(look)) * s.Z
					-- (what drives across is let go by, if it's gone long before the train is there)
					local across, side = v:Dot(right), off:Dot(right)
					local left = wide / 2 + s.Magnitude - side * math.sign(across)
					local gone = kind == "Thing" and math.abs(across) > 4 and left / math.abs(across) < far / math.max(train.speed, 5) - 1
					if far < best and not gone and not (stands and v.Magnitude > 3) then
						best, what, along = math.max(far, 0), part, v:Dot(look)
					end
				end
			end
			if what then
				return best, what, along
			end
			from += reach
		end
		return nil
	end

	-- All trains look what's on their track together, every T.LOOK seconds, before any of them moves (as far as they need to stop: see drive in Motion), and those that
	-- have seen something every LOOK. One that stands at a station does so only once its doors shut. sees: { odo (where that is, by its own count; nil: there's nothing), what,
	-- along (how fast it goes on) }; close: whether a player is so near its front that it may be hit before it's looked again.
	local bodies, nextLook, nextFull = {}, 0, 0
	local function see(train)
		local sees = train.sees
		if not sees then
			sees = {}
			train.sees = sees
		end
		local gap, what, along = nextThing(train, 0, train.speed ^ 2 / (2 * EASE) + train.speed * 1.5 + 30)
		if gap and not sees.odo then
			train.looks = 0 -- (it's asked right now how far it may go)
		end
		sees.odo, sees.what, sees.along = if gap then train.odo + gap else nil, what, along
	end
	local function lookAhead()
		if T.now < nextLook then
			return
		end
		nextLook = T.now + LOOK
		local full = T.now >= nextFull
		if full then
			nextFull = T.now + T.LOOK
		end
		table.clear(bodies)
		for _, player in Players:GetPlayers() do
			table.insert(bodies, player.Character and player.Character.PrimaryPart)
		end
		for _, train in T.trains do
			local stands = train.stand and not train.stand.shuts
			if not set.StopForThings or not train.model or stands then
				train.sees = nil
			elseif full or not train.sees or train.sees.odo then
				see(train)
			end
			train.close = false
			if train.model and bodies[1] and not stands then
				local p = trackAt(train, train.odo)
				for _, root in if p then bodies else NONE do
					train.close = train.close or (root.Position - p).Magnitude < 70 + train.speed * 0.3
				end
			end
		end
	end

	-- How far a train may go for what's on its track; nil: as far as it likes.
	local function forThings(train)
		local sees = train.sees
		if not sees or not sees.odo then
			return nil
		end
		-- (what drives on before it doesn't stop dead either)
		local gap = sees.odo - train.odo - KEEP + math.max(sees.along, 0) ^ 2 / (2 * 30)
		if train.speed > 3 and gap < train.speed ^ 2 / (2 * EASE) and sees.along < train.speed / 2 and T.now - (train.tooted or -9) > AGAIN then
			train.tooted = T.now
			T.tell("horn", train, "Track")
		end
		return math.max(gap, train.speed ^ 2 / (2 * BRAKE))
	end

	-- Pushes a player that a train has hit to the side, or lets them die.
	local function hit(train, player, root, right, look, off, wide)
		local human = player.Character:FindFirstChildWhichIsA("Humanoid")
		if set.Hits == "Die" then
			if human then
				human.Health = 0
			end
		else
			local side = if off < 0 then -1 else 1
			player.Character:PivotTo(player.Character:GetPivot() + right * (side * (wide / 2 + 3) - off))
			root.AssemblyLinearVelocity = right * (side * 24) + UP * 16 + look * math.min(train.speed, SHOVED) * 0.5
		end
		T.tell("hit", train, player)
	end
	table.insert(on.moved, function(train)
		local sees = train.sees
		local what = if sees and sees.odo and sees.odo - train.odo < 1 then sees.what else nil
		if not train.model or train.speed <= 1 or not (train.close or what) then
			train.ahead = nil
			return
		end
		local p, look = trackAt(train, train.odo)
		local before, now = train.ahead or NONE, nil
		if p then
			local right, wide = look:Cross(UP).Unit, train.kind.width or 10
			for _, player in if train.close then Players:GetPlayers() else NONE do
				local root = player.Character and player.Character.PrimaryPart
				local off = if root then root.Position - p else nil
				if off and off.Magnitude < 40 and math.abs(off:Dot(right)) < wide / 2 + 0.8 and off.Y > -2 and off.Y < 14 then
					-- (who's in the train came in at its side: only who was before its front is hit by that)
					if off:Dot(look) > 0.6 then
						now = now or {}
						now[player] = true
					elseif before[player] then
						hit(train, player, root, right, look, off:Dot(right), wide)
					end
				end
			end
			local root = what and (what.AssemblyRootPart or what)
			if root and not root.Anchored and kindOf(what) == "Thing" then
				local side = if (root.Position - p):Dot(right) < 0 then -1 else 1
				root.AssemblyLinearVelocity = look * math.min(train.speed, SHOVED) + right * (side * 12)
				if train.shoves ~= root then
					train.shoves = root
					T.tell("hit", train, what:FindFirstAncestorWhichIsA("Model") or what)
				end
			end
		end
		train.ahead = now
	end)

	-------------------- Trains that aren't these --------------------

	local function isOurs(d)
		for _, one in leave do
			if d:IsDescendantOf(one) then
				return true
			end
		end
		return false
	end
	local nextBlock, went = 0, setmetatable({}, { __mode = "k" }) -- (went: where each was the last time: { at, time })
	local function blockStrangers()
		for _, d in CollectionService:GetTagged("Train") do
			if not ((d:IsA("BasePart") or d:IsA("Model")) and d:IsDescendantOf(workspace)) or isOurs(d) then
				continue
			end
			local frame, size = nil, nil
			if d:IsA("Model") then
				frame, size = d:GetBoundingBox()
			else
				frame, size = d.CFrame, d.Size
			end
			local at = frame.Position - UP * (size.Y / 2)
			local piece, s = T.nearest(at, 6)
			if piece then
				local was, half = went[d], math.max(size.X, size.Z, 20) / 2 + 10
				local v = if was and T.now - was.time < 2 then (at - was.at) / math.max(T.now - was.time, 0.05) else Vector3.zero
				went[d] = { at = at, time = T.now }
				local _, look = T.spot(piece, s)
				local on_ = math.clamp(v:Dot(look) * 3, -300, 300) -- (where it gets to in the next seconds is its, too)
				local from, to = s - half + math.min(on_, 0), s + half + math.max(on_, 0)
				T.block(piece, from, to, d)
				for _, w in piece.with do
					if w.from < to and from < w.to then
						T.block(w.piece, w.first, w.last, d)
					end
				end
			end
		end
	end

	-- Nor does a train come in where something stands, or a car comes up from behind: it's tried again a second later (see Lines). And one that's there isn't seen (that
	-- may be half a second later, or as a player comes near) till there's room for its cars, and nobody behind who'd have to brake hard: till then it runs on all the same,
	-- as those do that no player is near.
	table.insert(on.made, function(train)
		if nextThing(train, -train.length - BEHIND, 10) then
			T.remove(train, "Fewer")
		end
	end)
	local show = T.show
	function T.show(train, yes, again) -- (again: it was there just now, and is turned round)
		if yes and not train.model and not again then
			local _, behind, along = nextThing(train, -train.length - BEHIND, -train.length - 12)
			if (behind and along > train.speed + 3) or nextThing(train, -train.length - 12, 6) then
				return
			end
		end
		show(train, yes)
	end
	-- A tram that goes over to its line's other track isn't put onto a car that stands there, nor right before one that comes: that stretch is taken as long as
	-- there's one.
	local function keepClear(line)
		local lift = UP * (LOW + HIGH / 2)
		for _, leg in line.legs do
			for _, e in line.jumps do
				local far = if (leg.begin - e + 0.5) % line.length < 1 then (line.long or 0) + 12 else -math.huge
				local piece, from = leg.piece, -BEHIND
				local function at(x)
					local p, look = T.spot(piece, if leg.way > 0 then x else piece.length - x)
					return p + look * (leg.way * math.min(x, 0)) + lift
				end
				while from < far do
					local first, last = T.straight(piece, if leg.way > 0 then from else piece.length - from)
					local to = math.min(from + math.max(9, if leg.way > 0 then last - from else piece.length - from - first), far)
					local a, b = at(from), at(to)
					for _, part in workspace:GetPartBoundsInBox(CFrame.lookAt((a + b) / 2, b), Vector3.new(11, HIGH, (b - a).Magnitude + 10), params) do
						if kindOf(part) then
							local start = if leg.way > 0 then 0 else piece.length - far
							T.block(piece, start, start + far, leg)
							return
						end
					end
					from = to
				end
			end
		end
	end

	-------------------- Traffic lights --------------------

	-- The stop lines a tram comes to, by piece: { { s, way, node (nil: it's a crosswalk's), long (how far after it the intersection ends), turns (whether the track turns
	-- there), path (where it runs in there) } }.
	local lines = {}
	-- (the point of a piece nearest to a place: s, how far beside it, which way it goes there)
	local function beside(piece, at)
		local best, s, look = math.huge, nil, nil
		for i = 2, #piece.at do
			local a, v = piece.at[i - 1], piece.at[i] - piece.at[i - 1]
			local f = math.clamp((at - a):Dot(v) / math.max(v:Dot(v), 1e-6), 0, 1)
			local off = a + v * f - at
			local away = math.sqrt(off.X ^ 2 + off.Z ^ 2)
			if away < best and math.abs(off.Y) < 6 then
				best, s, look = away, piece.far[i - 1] + v.Magnitude * f, v.Unit
			end
		end
		return s, best, look
	end
	-- (it doesn't stand on a crosswalk either, where the walking paths say there is one: it drives onto it only if there's room for all of it behind that)
	local function readCrosswalks()
		local nodes = {}
		for _, d in leave do
			for _, node in if d:GetAttribute("RoadBuilderWalks") ~= nil then d:GetDescendants() else NONE do
				local id = node:GetAttribute("Id")
				if id and (node:IsA("BasePart") or node:IsA("Attachment")) then
					nodes[id] = {
						id = id, at = if node:IsA("BasePart") then node.Position else node.WorldPosition, over = node:GetAttribute("Crosses"),
						wide = node:GetAttribute("Width") or 8,
					}
				end
			end
		end
		for _, a in nodes do
			local b = nodes[a.over or 0]
			for _, piece in if b and b.id > a.id then T.pieces else NONE do
				local r = b.at - a.at
				for i = 2, if piece.kind == "Tram" then #piece.at else 0 do
					local q = piece.at[i - 1]
					local w = piece.at[i] - q
					local den = r.X * w.Z - r.Z * w.X
					local t, u = ((q.X - a.at.X) * w.Z - (q.Z - a.at.Z) * w.X) / den, ((q.X - a.at.X) * r.Z - (q.Z - a.at.Z) * r.X) / den
					if den ~= 0 and t > 0 and t < 1 and u >= 0 and u < 1 and math.abs(q.Y - a.at.Y) < 6 then
						local s, half = piece.far[i - 1] + w.Magnitude * u, a.wide / 2 + 1.5
						lines[piece] = lines[piece] or {}
						for way = -1, 1, 2 do
							if piece.way == 0 or piece.way == way then
								table.insert(lines[piece], { s = s - half * way, way = way, long = 2 * half, path = {} })
							end
						end
					end
				end
			end
		end
	end
	local function readLines()
		local top = nil
		for _, d in leave do
			top = if d:GetAttribute("RoadBuilderTraffic") ~= nil and d:GetAttribute("Links") ~= nil then d else top
		end
		local stops, inside = {}, {}
		for _, d in if top then top:GetDescendants() else NONE do
			if d:GetAttribute("Id") and (d:IsA("BasePart") or d:IsA("Attachment")) then
				local home = d.Parent
				while home ~= top and not (home:GetAttribute("Turn") or home:GetAttribute("Lane")) do
					home = home.Parent
				end
				local junction = d:GetAttribute("Junction") or home:GetAttribute("Junction")
				local frame = if d:IsA("BasePart") then d.CFrame else d.WorldCFrame
				if junction then
					inside[junction] = inside[junction] or {}
					table.insert(inside[junction], frame.Position)
					if d:GetAttribute("Kind") == "Stop" and not d:GetAttribute("Crossing") then
						table.insert(stops, { node = d, at = frame.Position, look = frame.LookVector, junction = junction })
					end
				end
			end
		end
		for _, piece in if stops[1] then T.pieces else NONE do
			local found = {}
			for _, stop in if piece.kind == "Tram" then stops else NONE do
				local s, away, look = beside(piece, stop.at)
				local way = if s and look:Dot(stop.look) > 0 then 1 else -1
				local key = stop.junction .. way
				if s and away < BESIDE and math.abs(look:Dot(stop.look)) > 0.85 and (piece.way == 0 or piece.way == way)
					and away < (found[key] and found[key].away or math.huge) then
					found[key] = { s = s, way = way, node = stop.node, away = away, junction = stop.junction }
				end
			end
			for _, one in found do
				one.long = 20
				for _, at in inside[one.junction] do
					local s, away = beside(piece, at)
					local far = if s and away < 24 then (s - one.s) * one.way else 0
					one.long = if far < 250 then math.max(one.long, far) else one.long
				end
				one.path = {}
				for far = 10, one.long, 5 do
					table.insert(one.path, (T.spot(piece, one.s + far * one.way)))
				end
				local _, first = T.spot(piece, one.s)
				local _, last = T.spot(piece, one.s + one.long * one.way)
				one.turns = first:Dot(last) < 0.87
				lines[piece] = lines[piece] or {}
				table.insert(lines[piece], one)
			end
		end
	end

	-- How fast trams may be by the lanes they drive in or beside: { [piece] = { [1], [-1]: for each of the piece's points, the way they go, slowed down in time } }.
	local limits = {}
	local function readLimits()
		local top, nodes = nil, {}
		for _, d in leave do
			top = if d:GetAttribute("RoadBuilderTraffic") ~= nil and d:GetAttribute("Links") ~= nil then d else top
		end
		for _, d in if top then top:GetDescendants() else NONE do
			local limit = d:GetAttribute("SpeedLimit")
			if type(limit) == "number" and (d:IsA("BasePart") or d:IsA("Attachment")) then
				local frame = if d:IsA("BasePart") then d.CFrame else d.WorldCFrame
				table.insert(nodes, { at = frame.Position, look = frame.LookVector, limit = math.max(limit, 5) })
			end
		end
		for _, piece in if nodes[1] then T.pieces else NONE do
			local marks, lo, hi = { [1] = {}, [-1] = {} }, piece.at[1], piece.at[1]
			for _, p in piece.at do
				lo, hi = lo:Min(p), hi:Max(p)
			end
			for i, node in if piece.kind == "Tram" then nodes else NONE do
				if i % 200 == 0 then
					T.rest()
				end
				local p = node.at
				if p.X > lo.X - BESIDE and p.X < hi.X + BESIDE and p.Z > lo.Z - BESIDE and p.Z < hi.Z + BESIDE then
					local s, away, look = beside(piece, p)
					local dot = if s then look:Dot(node.look) else 0
					if s and away < BESIDE and math.abs(dot) > 0.85 then
						table.insert(marks[if dot > 0 then 1 else -1], { s = s, away = away, limit = node.limit })
					end
				end
			end
			for way, list in marks do
				local speeds, n = {}, #piece.at
				for i, s in piece.far do
					local best, least = math.huge, 40
					for _, mark in list do
						local cost = math.abs(mark.s - s) + 3 * mark.away
						if cost < least then
							best, least = mark.limit, cost
						end
					end
					speeds[i] = best
				end
				for i = if way > 0 then n - 1 else 2, if way > 0 then 1 else n, -way do
					speeds[i] = math.min(speeds[i], math.sqrt(speeds[i + way] ^ 2 + 2 * EASE * math.abs(piece.far[i + way] - piece.far[i])))
				end
				if list[1] then
					limits[piece] = limits[piece] or {}
					limits[piece][way] = speeds
				end
			end
		end
	end
	-- (what such a list says at s studs along a piece)
	local function limitAt(piece, speeds, s)
		local far, low, high = piece.far, 1, #piece.far
		while high - low > 1 do
			local middle = (low + high) // 2
			if far[middle] <= s then
				low = middle
			else
				high = middle
			end
		end
		local a, b = speeds[low], speeds[high]
		return if a == math.huge or b == math.huge then math.min(a, b) else a + (b - a) * math.clamp((s - far[low]) / math.max(far[high] - far[low], 1e-6), 0, 1)
	end

	-- Whether a car, AI or a player's, comes to where a tram turns through an intersection, soon.
	local function carComes(one)
		local list = {}
		for _, folder in workspace:GetChildren() do
			for _, car in if folder:GetAttribute("RoadBuilderCars") then folder:GetChildren() else NONE do
				local box, speed = car:IsA("Model") and car.PrimaryPart, car:GetAttribute("Speed")
				if box and type(speed) == "number" and speed > 3 then
					table.insert(list, { box.Position, box.CFrame.LookVector * speed })
				end
			end
		end
		for _, player in Players:GetPlayers() do
			local human = player.Character and player.Character:FindFirstChildWhichIsA("Humanoid")
			local seat = human and human.SeatPart
			local v = if seat and not isOurs(seat) then speedOf(seat) else Vector3.zero
			if v.Magnitude > 3 then
				table.insert(list, { seat.Position, v })
			end
		end
		for _, car in list do
			for t = 0, COMES, 0.5 do
				local at = car[1] + car[2] * t
				for _, p in one.path do
					if (at.X - p.X) ^ 2 + (at.Z - p.Z) ^ 2 < 49 and math.abs(at.Y - p.Y) < 8 then
						return true
					end
				end
			end
		end
		return false
	end

	local function isRed(node)
		return node ~= nil and node:GetAttribute("Stop") == true
	end
	-- Whether a tram may drive in at a line `far` studs before its front: it's green, and there's room for all of it behind the intersection, even if all that's before it on its
	-- track has to stop at the next line.
	local function hasRoom(train, one, far)
		local out, line = train.odo + far + one.long + train.length + 2, math.huge
		while train.clear < out and not train.ends do
			if not T.mayGo(train) then
				return false
			end
		end
		-- (not on to the next red light, if it'd stand in here then)
		for i = train.fore, #train.legs do
			local leg = train.legs[i]
			for _, other in lines[leg.piece] or NONE do
				local x = if other.way == leg.way then leg.from + (if leg.way > 0 then other.s else leg.piece.length - other.s) else 0
				if other ~= one and x > train.odo + far + 1 and x < out and isRed(other.node) then
					return false
				elseif other.node and x >= out then
					line = math.min(line, x)
				end
			end
		end
		if train.model and set.StopForThings and nextThing(train, far, far + one.long + train.length + 2, true) then
			return false
		end
		local from, left = 0, if train.model and one.node then line - out else math.huge
		while left < math.huge and from < line - train.odo do
			local gap, what = nextThing(train, from, line - train.odo)
			if not gap then
				break
			end
			local long = math.max(what.Size.X, what.Size.Z)
			from, left = math.max(gap, from) + long + 1, left - long - QUEUE
			if left < 0 then
				return false
			end
		end
		return not (one.turns and carComes(one))
	end
	local function mayEnter(train, one, far)
		if isRed(one.node) or train.stand then
			return false
		end
		-- (looked up a few times a second)
		local kept = train.enters
		if not kept or kept.one ~= one or T.now - kept.time > 0.2 then
			kept = { one = one, time = T.now, may = hasRoom(train, one, far) }
			train.enters = kept
			train.short = if kept.may or far > 8 then nil else train.short or T.now
		end
		return kept.may
	end
	local function forLights(train, far)
		for i = train.fore, #train.legs do
			local leg, best = train.legs[i], math.huge
			if leg.from > train.odo + far + 20 then
				break
			end
			for _, one in lines[leg.piece] or NONE do
				local x = if one.way == leg.way then leg.from + (if leg.way > 0 then one.s else leg.piece.length - one.s) - LINE - train.odo else -1
				-- (one it can't stop at any more, but hard, as the light changes, it passes)
				if x > -0.5 and x < far and x < best and x + 0.5 >= train.speed ^ 2 / (1.5 * BRAKE) and not mayEnter(train, one, x) then
					best = math.max(x, 0)
				end
			end
			if best < math.huge then
				train.light = T.now
				return math.max(best, train.speed ^ 2 / (2 * BRAKE))
			end
		end
		return nil
	end

	-------------------- Signals beside the track --------------------

	-- The signals there are, by piece: { { s, way, model } } (Trackside builds them: the attribute Block: where the track they guard runs, from the signal on).
	local signals = {}
	local function readSignals()
		for _, d in workspace:GetDescendants() do
			local block = if d:IsA("Model") then d:GetAttribute("Block") else nil
			local points = {}
			for x, y, z in string.gmatch(if type(block) == "string" then block else "", "([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)") do
				table.insert(points, Vector3.new(tonumber(x), tonumber(y), tonumber(z)))
				if points[2] then
					break
				end
			end
			local piece, s = nil, nil
			if points[2] then
				piece, s = T.nearest(points[1], 3)
			end
			if piece then
				local _, look = T.spot(piece, s)
				signals[piece] = signals[piece] or {}
				table.insert(signals[piece], { s = s, way = if look:Dot(points[2] - points[1]) > 0 then 1 else -1, model = d })
			end
		end
	end
	local function forSignals(train, far)
		for i = train.fore, #train.legs do
			local leg, best = train.legs[i], math.huge
			if leg.from > train.odo + far then
				break
			end
			for _, one in signals[leg.piece] or NONE do
				local x = if one.way == leg.way then leg.from + (if leg.way > 0 then one.s else leg.piece.length - one.s) - BEFORE - train.odo else -1
				if x > -0.5 and x < best and one.model:GetAttribute("Hold") == true and x + 0.5 >= train.speed ^ 2 / (2 * BRAKE) then
					best = math.max(x, 0)
				end
			end
			if best < math.huge then
				return best
			end
		end
		return nil
	end

	-------------------- At work --------------------

	-- (a hook)
	table.insert(on.limit, function(train, far)
		local least = math.min(forThings(train) or math.huge, forSignals(train, far) or math.huge)
		return if train.line.kind == "Tram" then math.min(least, forLights(train, far) or math.huge) else least
	end)
	-- (and another)
	table.insert(on.want, function(train, want)
		local leg, s = nil, nil
		if next(limits) and train.line.kind == "Tram" then
			leg, s = T.legAt(train, train.odo)
		end
		local speeds = leg and limits[leg.piece] and limits[leg.piece][leg.way]
		return if speeds then math.min(want, limitAt(leg.piece, speeds, s)) else want
	end)

	-- What the AI cars are told of a tram, by its cars' attributes: it's never one that's left there; and on which side its doors are open.
	local function tellCars(train)
		local side = nil
		if train.speed < 0.5 and train.doors then
			local _, look = trackAt(train, train.odo - train.length / 2)
			local right = if look then look:Cross(UP).Unit else UP
			side = right * (if train.doors == "Left" then -1 elseif train.doors == "Both" then 2 else 1)
		end
		for _, car in if not train.told or train.side ~= side then train.cars else NONE do
			local model = car.model or (car.box and car.box.Parent)
			if model then
				model:SetAttribute("TrafficWaits", true)
				model:SetAttribute("TrafficDoors", side)
			end
		end
		-- (it's first at a line, and for long there has been no room for it: cars are to leave it some: see DriverOthers)
		local needs, front = if train.short and T.now - train.short > 25 and train.speed < 5 then train.length + 8 else nil, train.cars[1].model
		if front and (train.needs ~= needs or not train.told) then
			train.needs = needs
			front:SetAttribute("TrafficNeeds", needs)
		end
		train.told, train.side = true, side
	end
	table.insert(on.shown, function(train, yes)
		train.told = nil
		if yes and train.kind.tram then
			tellCars(train)
		end
	end)

	local nextTell, read, lined = 0, false, false
	-- Nor does a tram come in on an intersection if it'd have to stay there, as the track it goes on is another's yet: it's tried again, at some other place.
	table.insert(on.made, function(train)
		if not lined then
			lined = true
			readLines()
		end
		for i = 1, if train.gone or not train.kind.tram then 0 else #train.legs do
			local leg = train.legs[i]
			for _, one in lines[leg.piece] or NONE do
				local x = leg.from + (if leg.way > 0 then one.s else leg.piece.length - one.s)
				local out = if one.node and one.way == leg.way and x < train.odo then x + one.long + train.length + 2 else 0
				while train.odo < out and train.clear < out and not train.ends do
					if not T.mayGo(train) then
						T.remove(train, "Fewer")
						return
					end
				end
			end
		end
	end)
	table.insert(on.tick, function()
		if not read then
			read = true
			if not lined then
				lined = true
				readLines()
			end
			readCrosswalks()
			readSignals()
			readLimits()
		end
		if T.now >= nextBlock then
			nextBlock = T.now + 0.5
			blockStrangers()
		end
		if T.now >= nextTell then
			nextTell = T.now + 0.2
			for _, train in T.trains do
				if train.ends == "Jump" and train.stand and train.stand.shuts then
					keepClear(train.line)
				end
				if train.kind.tram and train.model then
					tellCars(train)
				end
			end
		end
		lookAhead()
	end)
end
]==],
}
