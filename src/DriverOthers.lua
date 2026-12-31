--[[
	DriverOthers: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Others: SOURCE is what it says.
]]

return {
	NAME = "Others",
	SOURCE = [==[
-- Vehicles that aren't this script's: what players drive, and what stands on the road with nobody in it. AI cars treat them as cars.
-- A part of the script it's in, which starts it: T is what they all share.
--
-- WHICH: whatever a player sits in, every model with a VehicleSeat, driven or left standing, and any that has the attribute TrafficVehicle = true; not those with
-- TrafficIgnore = true, nor what Road Builder built. All of the model or folder is it that the seat's in, but never a map or a group of cars; and what hangs on it by a
-- weld or a hinge goes with it, as a trailer. Not what's a house by its size, nor a bench somebody sits down on, till that goes somewhere.
-- WHERE: each is one box round all its parts, or more where a big piece of it isn't joined, as a trailer, or it's very long; what lies away from it, as a wheel it has
-- lost, doesn't count. It's measured once, and again when it has driven or changed; then the boxes go where its parts go. Eight times a second
-- it's worked out which stretch of which ways each covers, and gets to in the next seconds: along its lane, if it drives in one, through any turn it may take there,
-- unless it has to stop at the end and still can; or else straight on, or round as it turns. That's all others go by (blocks): who's in front of a car
-- (T.others), whether it may drive in where ways meet (T.othersWait), change lanes (T.othersBeside, T.othersLead), or come in (T.othersAt).
-- People who want to cross a road ask which are near there (T.othersNear: see People).
-- ONE THAT ONLY WAITS when it stands, as a tram does, has TrafficWaits = true: though nobody's in it, it isn't left there: cars wait behind it as behind a bus. Where people get out onto
-- the street, TrafficDoors (a Vector3: which side that's on, one stud long; two: both sides) keeps cars from driving by there, but those that are beside it already. Such a one is taken
-- to go straight on where that's possible, by the lights but not by signs, and to speed up no harder than a tram does: cars needn't mind what else others may do. And one that has stood
-- at its stop line for long for want of room says how much it needs behind the intersection, TrafficNeeds (studs): no car drives into that lane any more till it's through.
-- While none is near a road nothing of this is in the way of anything: those functions are only there while one is.
return function(T)
	local Players = game:GetService("Players")
	local set, on, lightAt, wished = T.set, T.on, T.lightAt, T.wished
	-- How often it looks where one is that moves, and one that stands or is far from any road; who sits in them; and for marked ones (seconds)
	local LOOK, IDLE, SEATS, SEARCH = 0.12, 0.4, 0.25, 5
	local HOLDS = 0.35 -- how long what was worked out for one holds at most, if it drives straight on as fast as it did (seconds)
	-- How far ahead it's worked out where they get to, along a lane, and if they drive freely (seconds)
	local AHEAD, FREE = 4.5, 2.1
	local BESIDE = 0.6 -- how much room there has to be between one and a car that drives by (studs)
	local OVER = 9 -- how far beside the middle of its lane a car may drive that makes way for a siren (studs)
	local SQUARE = 48 -- (the ways are looked up by the squares they go through, so big)
	local GENTLY = 14 -- how hard one brakes that means to stop at a line (studs a second, every second)
	local BRISKLY = 12 -- how hard one may speed up that's slower than the speed limit: nobody drives out right before it (studs a second, every second)
	local HARDEST = 30 -- and how hard one is taken to at most that has just been seen to
	local COURTESY = 4 -- how long one that's first at a line is waited for (seconds)
	local HELD_UP = 45 -- how long after one was at an intersection cars that stand there aren't stuck, but held up by it, or by who's behind it (seconds)
	-- Who has been held up so long by one that stands counts as stuck: with nobody in it, and with somebody; and where there's a lane beside to get round it, as long as
	-- somebody does get over there now and then (seconds)
	local HELD, HELD_BY, HELD_BESIDE = 60, 180, 180
	local OVER_IN = 34 -- in how many studs a car gets over into the lane beside from standing
	-- How much further back than else a car drives behind one, and stands behind one that stands for good, to get round it later where there's a lane beside (studs)
	local EXTRA, ROUND = 10, 28
	local DOORS = 9 -- how far beside one that waits with its doors open nobody drives by (studs)
	local TRAM_GAIN, TRAM_BRAKE = 5, 16 -- how hard a tram speeds up at the most, and brakes (studs a second, every second)
	local NONE = {}

	-------------------- Which there are --------------------

	-- Each: { model (all of it is in there; or a part, with what that's joined to), start (the part it was found by, as its seat), seat (if it has one), marked (it's one by
	-- TrafficVehicle), by (the one it hangs on, as a trailer does), boxes, driven (whether a player sits in it, or in that one), checked, at (when it was measured last, and
	-- where it was then), stale (something has come into it or gone out of it since) }. A box: { one (whose), root (the part it goes by), rel (its middle from there), l, w, h
	-- (half as long, wide and high as it is), x, y, z, ax, az (where it is, and its front's direction), vx, vz, speed, turn (how fast it turns, radians a second), slows (how
	-- hard it brakes), still (since when it stands), was (where it was), blocks, waits (the line it stands at, and since when), lead (what a car behind it takes it for),
	-- turns (those it was found on last, by their ways; nil: it's on none), passed (when somebody last got round it, over the lane beside), shuts (the same as still, if nobody does though there is one: see survey) }.
	local known, seatOf, waiting = {}, {}, {}
	-- How big one may be that's anchored (what's bigger is a house, or the map); how wide any other; and how long a box gets: longer ones have several (studs)
	local LONGEST, WIDEST, HIGHEST, BROAD, BOX = 400, 20, 25, 80, 64
	local NEAR, HITCHED = 5, 12 -- how far off the rest of it a part of it may be, and a big piece that isn't joined to it (studs)
	local BIG, FLAT = 7, 1 -- from how long on a piece of it has a box of its own; and what's no higher is only painted there, or a slab (studs)
	local CLEAR = 0.7 -- what nobody can touch and is as clear as this is no body: the shine of its lamps, say

	local function isOurs(d)
		while d and d ~= workspace do
			if d == T.holder or d:GetAttribute("RoadBuilderId") ~= nil or d:GetAttribute("RoadBuilderTraffic") ~= nil or d:GetAttribute("RoadBuilderWalks") ~= nil then
				return true
			end
			d = d.Parent
		end
		return d == nil
	end
	local function isBody(d)
		return d:IsA("BasePart") and (d.CanCollide or d.Transparency < CLEAR) and not d:FindFirstAncestorWhichIsA("Tool")
	end
	-- Whether a part is of somebody, a player or not.
	local function isSomebody(d)
		local model = d:FindFirstAncestorWhichIsA("Model")
		return model ~= nil and model ~= workspace and model:FindFirstChildWhichIsA("Humanoid") ~= nil
	end
	-- Which one something is part of, by the model it's in.
	local function ownerOf(d)
		while d and d ~= workspace do
			if known[d] then
				return known[d]
			end
			d = d.Parent
		end
		return nil
	end
	-- How far some parts reach, seen from a frame: from where to where, to its right, up and back.
	local function reachOf(parts, frame)
		local x0, y0, z0, x1, y1, z1 = math.huge, math.huge, math.huge, -math.huge, -math.huge, -math.huge
		for _, d in parts do
			local x, y, z, a, b, c, e, f, g, h, i, j = frame:ToObjectSpace(d.CFrame):GetComponents()
			local s = d.Size / 2
			local r = math.abs(a) * s.X + math.abs(b) * s.Y + math.abs(c) * s.Z
			local u = math.abs(e) * s.X + math.abs(f) * s.Y + math.abs(g) * s.Z
			local k = math.abs(h) * s.X + math.abs(i) * s.Y + math.abs(j) * s.Z
			x0, y0, z0 = math.min(x0, x - r), math.min(y0, y - u), math.min(z0, z - k)
			x1, y1, z1 = math.max(x1, x + r), math.max(y1, y + u), math.max(z1, z + k)
		end
		return Vector3.new(x0, y0, z0), Vector3.new(x1, y1, z1)
	end
	-- How far apart two such reaches are, to the side and along (less than nothing: they overlap).
	local function apart(lo, hi, low, high)
		return math.max(lo.X - high.X, low.X - hi.X), math.max(lo.Z - high.Z, low.Z - hi.Z)
	end

	-- The parts that a part hangs on by constraints (hinges, springs, ropes), or that hang on it.
	local function linkedTo(d)
		local list = {}
		for _, a in d:GetChildren() do
			for _, c in if a:IsA("Attachment") then a:GetConstraints() else NONE do
				for _, b in { c.Attachment0 or false, c.Attachment1 or false } do
					local other = if b and b ~= a then b:FindFirstAncestorWhichIsA("BasePart") else nil
					if other and other ~= d then
						table.insert(list, other)
					end
				end
			end
		end
		return list
	end
	-- A part that's in no model of its own, and all it's joined to.
	local function joinedTo(start, loose)
		local list, seen, open = {}, {}, { start }
		while open[1] and #list < 3000 do
			local from = table.remove(open)
			local all = from:GetConnectedParts(true)
			table.insert(all, from)
			for _, d in if seen[from] then NONE else all do
				local s = d.Size
				if not seen[d] and not isSomebody(d) and (loose or math.min(math.max(s.X, s.Y), math.max(s.Y, s.Z), math.max(s.X, s.Z)) <= WIDEST) then
					table.insert(list, if isBody(d) then d else nil)
					for _, other in linkedTo(d) do
						if not seen[other] and loose and not (other.AssemblyRootPart or other).Anchored and not ownerOf(other) then
							table.insert(open, other)
						end
					end
				end
				seen[d] = true
			end
		end
		return list
	end

	local mapped = setmetatable({}, { __mode = "k" }) -- (models and folders with more in them than one vehicle: they needn't be gone through again)
	-- All parts in a model or a folder, if they're one vehicle: that of the part `start`. loose: it isn't anchored; own: its parts in a smaller model in there. nil: there's more in it.
	local function partsIn(model, start, loose, own)
		local root, frame, all = start.AssemblyRootPart or start, start.CFrame, model:GetDescendants()
		local list, rest, mine, astray, lo, hi = {}, {}, {}, 0, nil, nil
		for _, d in own or NONE do
			mine[d] = true
		end
		if own then
			lo, hi = reachOf(own, frame)
		end
		local only = not own or math.max(hi.X - lo.X, hi.Z - lo.Z) < 4 -- (no more than a seat so far)
		for _, d in all do
			if d:IsA("Humanoid") and d.Parent == model then
				return nil -- (that's somebody, with a seat on them)
			elseif isBody(d) then
				local its = d.AssemblyRootPart or d
				if not mine[d] and its ~= root then
					local off, s = frame:PointToObjectSpace(d.Position), d.Size
					astray += if math.abs(off.X) > WIDEST and math.abs(off.Z) > WIDEST then 1 else 0
					-- (another one's seat; what's anchored, while this isn't; the ground, a floor or a wall; things all over the place)
					if (d:IsA("VehicleSeat") and (not only or off.Magnitude > 12)) or (loose and its.Anchored) or #list > 8000
						or (not loose and (astray > 3 or math.min(math.max(s.X, s.Y), math.max(s.Y, s.Z), math.max(s.X, s.Z)) > WIDEST)) then
						mapped[model] = if own or #all > 500 then true else nil -- (a small one may still be being put together)
						return nil
					end
					table.insert(rest, if only then nil else d)
				end
				table.insert(list, d)
			end
		end
		-- (what's in there besides a vehicle has to be right at it to be of it)
		local count = -1
		while rest[1] and #rest ~= count do
			count = #rest
			local off = {}
			for _, d in rest do
				local low, high = reachOf({ d }, frame)
				local beside, along = apart(low, high, lo, hi)
				if beside < 1.5 and along < NEAR then
					lo, hi = lo:Min(low), hi:Max(high)
				else
					table.insert(off, d)
				end
			end
			rest = off
		end
		if rest[1] then
			mapped[model] = true
			return nil
		end
		return list
	end
	-- What a part is part of: the biggest model or folder round it that's all one vehicle, and the parts in there; else that part with what it's joined to.
	local function wholeOf(start)
		local loose = not (start.AssemblyRootPart or start).Anchored
		local whole, parts, at = start, nil, start.Parent
		while at and at ~= workspace and not mapped[at] do
			if at:IsA("Model") or at:IsA("Folder") then
				local list = partsIn(at, start, loose, parts)
				if not list then
					break
				elseif not parts or #list > #parts then
					whole, parts = at, list
				end
			end
			at = at.Parent
		end
		return whole, parts or joinedTo(start, loose)
	end

	local fresh = {} -- (what has come since the last look: it's all there by then; or { part, by }: what hangs on one)

	-- The boxes of a vehicle, as its parts are now: one for each big piece of it that's joined together; small ones, as wheels, go with the nearest. What lies further off,
	-- as a wheel it has lost, isn't of it any more.
	local function measure(one, parts)
		local pieces, list, start = {}, {}, one.start
		for _, d in parts do
			local root = d.AssemblyRootPart or d
			local piece = pieces[root]
			if not piece then
				piece = { parts = {}, big = d, most = 0 }
				pieces[root] = piece
				table.insert(list, piece)
			end
			table.insert(piece.parts, d)
			local size = d.Size
			if size.X * size.Y * size.Z > piece.most then
				piece.big, piece.most = d, size.X * size.Y * size.Z
			end
			piece.start = piece.start or d == start
		end
		-- (a part's frame, turned by quarters till it stands upright: a mesh may have been made lying on its side)
		local function upright(frame)
			local r, u, b = frame.RightVector, frame.UpVector, -frame.LookVector
			if math.abs(u.Y) > 0.6 then
				return frame
			end
			local up, back = if math.abs(r.Y) > math.abs(b.Y) then r else b, if math.abs(r.Y) > math.abs(b.Y) then b else u
			up = if up.Y < 0 then -up else up
			return CFrame.fromMatrix(frame.Position, up:Cross(back), up, back)
		end
		local first = nil -- (where it begins: what the seat's in, or the biggest)
		for _, piece in list do
			first = if piece.start and one.seat then piece elseif not first or (piece.most > first.most and not (first.start and one.seat)) then piece else first
		end
		local seen = if first then upright(if one.seat and first.start then start.CFrame else first.big.CFrame) else CFrame.identity
		for _, piece in list do
			piece.frame = if piece == first then seen else upright(piece.big.CFrame)
			piece.lo, piece.hi = reachOf(piece.parts, piece.frame)
			piece.size = math.max(piece.hi.X - piece.lo.X, piece.hi.Z - piece.lo.Z)
			piece.low, piece.high = piece.lo, piece.hi
			if piece ~= first then
				piece.low, piece.high = reachOf(piece.parts, seen)
			end
		end
		-- (from there on, whatever's near what's of it already)
		local found, lo, hi, more = {}, first and first.low, first and first.high, first ~= nil
		if first then
			first.found = true
			table.insert(found, first)
		end
		while more do
			more = false
			for _, piece in list do
				if not piece.found then
					local beside, along = apart(piece.low, piece.high, lo, hi)
					if math.max(beside, along) < (if piece.size >= BIG then HITCHED else NEAR) then
						piece.found, more = true, true
						lo, hi = lo:Min(piece.low), hi:Max(piece.high)
						table.insert(found, piece)
					end
				end
			end
		end
		table.sort(found, function(a, b)
			return a.size > b.size
		end)
		-- (which are boxes of their own: not one that lies within another, as a cabin on its chassis, nor a single part beside a longer one, as a panel of its side)
		local own = {}
		for _, piece in found do
			local into, low, high, nearest = nil, nil, nil, math.huge
			for _, other in own do
				local a, b = reachOf(piece.parts, other.frame)
				local beside, along = apart(a, b, other.lo, other.hi)
				local within = math.min(a.X - other.lo.X, other.hi.X - b.X, a.Z - other.lo.Z, other.hi.Z - b.Z) > -0.5
				local panel = #piece.parts == 1 and beside < NEAR and -along > 0.25 * math.min(b.Z - a.Z, other.hi.Z - other.lo.Z)
				local off = if within then -math.huge else math.max(beside, along)
				if (within or panel or piece.size < BIG) and off < nearest then
					into, low, high, nearest = other, a, b, off
				end
			end
			if not into then
				table.insert(own, piece)
			elseif nearest < NEAR then
				into.lo, into.hi = into.lo:Min(low), into.hi:Max(high)
			end
		end
		local boxes, anchored = {}, not one.marked and (start.AssemblyRootPart or start).Anchored
		local ahead = one.seat or (one.by and one.by.seat)
		for _, piece in own do
			local size = piece.hi - piece.lo
			local long, wide = math.max(size.X, size.Z), math.min(size.X, size.Z)
			if long > LONGEST or wide > (if anchored then WIDEST else BROAD) or (anchored and size.Y > HIGHEST) then
				boxes = if anchored then {} else boxes -- (it's no vehicle)
				if anchored then
					break
				end
			elseif size.Y > FLAT or one.marked then
				-- (it goes by its biggest part, not by what the game calls the root of it all: that may be whoever sits in it, and gets out again)
				local at = piece.frame * CFrame.new((piece.lo + piece.hi) / 2)
				at = if size.X > size.Z then at * CFrame.Angles(0, math.pi / 2, 0) else at -- (its longer side is its length)
				if ahead and at.LookVector:Dot(ahead.CFrame.LookVector) < 0 then
					at *= CFrame.Angles(0, math.pi, 0) -- (its front is where one looks who sits in it)
				end
				local n = math.clamp(math.ceil(long / BOX), 1, math.max(math.floor(long / wide), 1))
				for i = 1, n do
					local box = {
						one = one, root = piece.big, rel = piece.big.CFrame:ToObjectSpace(at * CFrame.new(0, 0, (i - (n + 1) / 2) * long / n)), l = long / n / 2, w = wide / 2,
						h = size.Y / 2, vx = 0, vz = 0, speed = 0, turn = 0, slows = 0, still = T.now, was = {}, blocks = {}, next = 0, read = -1, hints = {},
					}
					box.lead = { speed = 0, length = 2 * box.l, odo = 0, reach = 0, open = 0, cause = true, other = box, holds = {}, stood = 0 }
					table.insert(boxes, box)
				end
			end
		end
		one.boxes, one.checked, one.at, one.stale = boxes, T.now, start.Position, nil

		-- What hangs on it, and is no part of it: a trailer in a model of its own, a car it tows. That's one by itself, and goes with it.
		local mine, hangs = {}, {}
		for _, d in parts do
			mine[d] = true
		end
		local function hang(d)
			if mine[d] or (d:IsDescendantOf(one.model) and one.model ~= d) or isSomebody(d) or isOurs(d) or not d:IsDescendantOf(workspace)
				or ((d.AssemblyRootPart or d).Anchored and not anchored) then
				return
			end
			mine[d] = true
			local its = ownerOf(d)
			if not its then
				table.insert(fresh, { part = d, by = one })
			elseif its ~= one and its ~= one.by and (one.seat or not its.seat) then
				its.by, hangs[its] = one, true
			elseif its ~= one and its ~= one.by then
				its.stale = true -- (that one draws this: it's to find out)
			end
		end
		for _, piece in found do
			for _, d in if #piece.parts > 1 then piece.big:GetConnectedParts(true) else NONE do
				hang(d)
			end
			for _, d in piece.parts do
				for _, other in linkedTo(d) do
					hang(other)
				end
			end
		end
		for _, its in known do
			its.by = if its.by == one and not hangs[its] then nil else its.by
		end
	end

	local blocks -- (see add)
	local function unblock(those)
		for _, b in those do
			local list = blocks[b.way]
			local at = list and table.find(list, b)
			if at then
				table.remove(list, at)
				blocks[b.way] = if list[1] then list else nil
			end
		end
	end
	local function free(one)
		for _, box in one.boxes do
			unblock(box.blocks)
			box.blocks, box.whole, box.waits = {}, false, nil
		end
	end
	local function drop(one)
		free(one)
		known[one.model] = nil
		for seat, its in seatOf do
			seatOf[seat] = if its == one then nil else its
		end
	end
	-- Whether it's to be left out: it, or a model it's in, says so.
	local function isIgnored(d)
		while d and d ~= workspace do
			if d:GetAttribute("TrafficIgnore") == true then
				return true
			end
			d = d.Parent
		end
		return false
	end
	local skipped = {} -- (those: they may be let in later)

	local function bodiesIn(model)
		local list = {}
		for _, d in model:GetDescendants() do
			table.insert(list, if isBody(d) then d else nil)
		end
		return list
	end
	-- Takes in the vehicle that a part is of (its seat; or what hangs on one, by), or a model that's marked as one.
	local function take(start, marked, by)
		if isOurs(marked or start) then
			return nil
		elseif isIgnored(marked or start) then
			skipped[marked or start] = true
			return nil
		end
		local model, parts = marked, nil
		if marked then
			parts = bodiesIn(marked)
			start = start or parts[1]
		else
			model, parts = wholeOf(start)
		end
		if start and not known[model] then
			local one = { model = model, start = start, seat = if start:IsA("VehicleSeat") or start:IsA("Seat") then start else nil, marked = marked ~= nil, by = by, driven = false }
			known[model] = one
			measure(one, parts)
		elseif start and by and known[model] ~= by then
			known[model].by = by
		end
		return known[model]
	end
	-- Measures one again: it may have changed, and be more than it was, or less.
	local function renew(one)
		local model, parts = one.model, nil
		if one.marked then
			parts = bodiesIn(model)
		else
			model, parts = wholeOf(one.start)
		end
		if model ~= one.model then
			known[one.model] = nil
			if known[model] then -- (another one is all of it)
				free(one)
				for seat, its in seatOf do
					seatOf[seat] = if its == one then known[model] else its
				end
				return
			end
			one.model, known[model] = model, one
		end
		local before = one.boxes
		measure(one, parts)
		-- (as it was, if it still is: it knows how fast it goes)
		local same = #before == #one.boxes
		for i, box in one.boxes do
			local old = before[i]
			same = same and old.root == box.root and math.abs(old.l - box.l) + math.abs(old.w - box.w) < 0.5
		end
		if same then
			one.boxes = before
		else
			local now = one.boxes
			one.boxes = before
			free(one)
			one.boxes = now
		end
	end

	local function consider(d)
		if d:IsA("VehicleSeat") or (d:IsA("Model") and d ~= workspace and d:GetAttribute("TrafficVehicle") == true) then
			table.insert(fresh, d)
		end
		if next(known) and (d:IsA("BasePart") or d:IsA("Constraint")) then
			-- (something more for one that's there: it's measured again soon)
			local at = d.Parent
			for _ = 1, 3 do
				if at and known[at] then
					known[at].stale = true
				end
				at = at and at.Parent
			end
		end
	end
	local function goThrough(d)
		if T.now == 0 then
			T.rest() -- (before the first cars come it may take its time)
		end
		if type(d) == "table" then
			if d.part:IsDescendantOf(workspace) and known[d.by.model] == d.by then
				take(d.part, nil, d.by)
			end
		elseif not d:IsDescendantOf(workspace) then
			return
		elseif d:IsA("VehicleSeat") then
			if not isOurs(d) then
				seatOf[d] = take(d)
			end
		elseif d:GetAttribute("TrafficVehicle") == true then
			take(d:FindFirstChildWhichIsA("VehicleSeat", true), d)
		end
	end

	-------------------- The ways, looked up by where they are --------------------

	local cells, sorting = nil, false
	local widest = 0 -- (how wide the widest of the script's cars is: that may be a short one or a long one)
	local function sortWays()
		sorting = true
		local by = {}
		for _, way in T.ways do
			T.rest()
			local line, last = {
				x = {}, y = {}, z = {}, hx = {}, hz = {}, n = #way.at, left = way.lo.X, right = way.hi.X, back = way.lo.Z, front = way.hi.Z,
			}, nil
			for i, p in way.at do
				line.x[i], line.y[i], line.z[i] = p.X, p.Y, p.Z
				line.hx[i], line.hz[i] = math.sin(way.heading[i]), math.cos(way.heading[i])
				local key = (p.X // SQUARE) * 100003 + p.Z // SQUARE
				if key ~= last then
					last = key
					by[key] = by[key] or {}
					if not table.find(by[key], way) then
						table.insert(by[key], way)
					end
				end
			end
			way.line = line
		end
		cells = by
	end
	local stamp = 0
	-- The ways that go by within r studs of a spot, or not much further.
	local function waysBy(x, z, r)
		local list = {}
		stamp += 1
		for i = (x - r) // SQUARE, (x + r) // SQUARE do
			for j = (z - r) // SQUARE, (z + r) // SQUARE do
				for _, way in cells[i * 100003 + j] or NONE do
					if way.stamp ~= stamp then
						way.stamp = stamp
						table.insert(list, way)
					end
				end
			end
		end
		return list
	end

	-- What a box at x, z that faces ax, az has to do with a way: s, off (how far along it its middle is, and how far to its right), ex, ey (how far it reaches from there
	-- along and across), cos (how much it faces along it), i (the way's point there); and, if `all`, which stretch of it it covers for cars of each size (from, to; nil:
	-- none); nil: it's nowhere near, or above or below.
	local function cover(way, box, x, z, ax, az, all)
		local line, l, w = way.line, box.l, box.w
		local reach = l + w + 6
		if x < line.left - reach or x > line.right + reach or z < line.back - reach or z > line.front + reach then
			return nil
		end
		-- (its nearest point: from where that was the last time)
		local px, pz, n = line.x, line.z, line.n
		local i, least = box.hints[way], (reach + 8) ^ 2
		local d = if i then (px[i] - x) ^ 2 + (pz[i] - z) ^ 2 else least
		if d < least then
			least = d
		else
			i = nil
			for k = 1, n, 5 do
				d = (px[k] - x) ^ 2 + (pz[k] - z) ^ 2
				if d < least then
					i, least = k, d
				end
			end
			if not i then
				return nil
			end
		end
		while i < n and (px[i + 1] - x) ^ 2 + (pz[i + 1] - z) ^ 2 < least do
			i += 1
			least = (px[i] - x) ^ 2 + (pz[i] - z) ^ 2
		end
		while i > 1 and (px[i - 1] - x) ^ 2 + (pz[i - 1] - z) ^ 2 < least do
			i -= 1
			least = (px[i] - x) ^ 2 + (pz[i] - z) ^ 2
		end
		box.hints[way] = i
		local under = box.y - box.h - line.y[i]
		if under < -5 or under > 6 then
			return nil
		end
		local hx, hz = line.hx[i], line.hz[i]
		local dx, dz = x - px[i], z - pz[i]
		local cos, sin = ax * hx + az * hz, math.abs(az * hx - ax * hz)
		local flat = math.abs(cos)
		local s, off, ex, ey = way.far[i] + dx * hx + dz * hz, dz * hx - dx * hz, l * flat + w * sin, l * sin + w * flat
		local c = { s = s, off = off, ex = ex, ey = ey, cos = cos, i = i, from = nil, to = nil }
		local sizes, sharp = T.sizes, way.sharpest
		if not all or math.abs(off) - ey > widest / 2 + BESIDE + 1 + sharp * (sizes[#sizes].length ^ 2 / 16 + (l + w) ^ 2 / 2) then
			return c
		end
		local from, to, simple = nil, nil, sharp < 0.001 and (flat > 0.97 or sin > 0.97)
		for size, big in sizes do
			local first, last, half, long = nil, nil, big.width / 2 + BESIDE, big.length ^ 2 / 16
			if simple then -- (right along or across a straight one)
				if math.abs(off) < half + ey and s + ex > -1 and s - ex < way.length + 1 then
					first, last = math.max(s - ex, -1), math.min(s + ex, way.length + 1)
				end
			else
				local a, b = nil, nil
				for hand = -1, 1, 2 do
					local k = if hand == 1 then i else i - 1
					while k >= 1 and k <= n do
						local qx, qz = x - px[k], z - pz[k]
						if qx * qx + qz * qz > (reach + half) ^ 2 then
							break
						end
						-- (a car's cross-section there, two studs deep, and the box: whether they overlap)
						local tx, tz = line.hx[k], line.hz[k]
						local wide = half + long * (if way.turn then sharp else way.bend[k])
						local along, across = math.abs(ax * tx + az * tz), math.abs(az * tx - ax * tz)
						if math.abs(qx * tx + qz * tz) < 1 + l * along + w * across and math.abs(qz * tx - qx * tz) < wide + l * across + w * along
							and math.abs(qx * ax + qz * az) < l + along + wide * across and math.abs(qz * ax - qx * az) < w + across + wide * along then
							a, b = math.min(a or k, k), math.max(b or k, k)
						end
						k += hand
					end
				end
				if a then
					first = math.max(way.far[a] - 1, math.min(s - ex, way.far[b]))
					last = math.max(math.min(way.far[b] + 1, s + ex), first + 1)
				end
			end
			if first then
				from, to = from or {}, to or {}
				from[size], to[size] = first, last
			end
		end
		c.from, c.to = from, to
		return c
	end

	-------------------- Where they are, and get to --------------------

	-- Which stretch of each way something covers: { [way] = { { box, from, to (by the cars' sizes), along (how fast it goes the way that goes), from when till when (tin, tout:
	-- seconds from `at` on), at, same (whether it drives along it) } } }.
	blocks = {}
	-- (while it moves, only of ways cars come along, or may change over to; the box of one that's gone has none)
	local function matters(way)
		return next(way.comers) ~= nil or way.row ~= nil
	end
	local function add(box, way, from, to, along, tin, tout, same)
		local b = { box = box, way = way, from = from, to = to, along = along, tin = tin, tout = tout, at = T.now, same = same }
		table.insert(box.blocks, b)
		return b
	end
	-- Where that stretch begins and ends for cars of any size: it may be in the way of only some of them.
	local function firstOf(b)
		local least = math.huge
		for _, s in b.from do
			least = math.min(least, s)
		end
		return least
	end
	local function lastOf(b)
		local most = -math.huge
		for _, s in b.to do
			most = math.max(most, s)
		end
		return most
	end

	-- How soon one that goes at v may be `far` studs on, if it speeds up to `top` (seconds).
	local function soonest(v, far, top, gain)
		top, far = math.max(v, top), math.max(far, 0)
		local rise = (top * top - v * v) / (2 * gain) -- (how far it comes till it's that fast)
		return if far < rise then (math.sqrt(v * v + 2 * gain * far) - v) / gain else (top - v) / gain + (far - rise) / top
	end

	-- What a box that drives along a way, its front `front` studs from where that begins, gets to: the places where others' ways meet its own.
	local function follow(box, way, front, depth)
		local v, size, top = box.speed, if box.l > T.LONG / 2 and T.sizes[2] then 2 else 1, way.limit[1]
		local tram = box.one.waits
		local gain = if tram then TRAM_GAIN else BRISKLY
		local reach = math.max(v * AHEAD, 2 * v + 2 * gain) -- (how far on it's looked: or as far as it may get in two seconds, if it's slow)
		for _, gate in way.gates do
			for _, meet in gate.meets do
				local twin, first, last = meet.twin, meet.first[size] or meet.first[3 - size], meet.last[size] or meet.last[3 - size]
				if first and meet.row ~= "start" and next(twin.way.comers) then
					local far = first - 1.5 - front
					local tin, tout, soon = far / v, (last + 1.5 + 2 * box.l - front) / v, if far < reach then soonest(v, far, top, gain) else nil
					if soon and tout > 0 and meet.row == "end" then
						-- (both lead into one lane: those that aren't in there yet wait for it; for the others it's before them, or behind)
						local b = add(box, twin.way, twin.first, twin.last, 0, math.max(tin, 0), tout, false)
						b.waits, b.soon = true, soon
						local from, to, at = {}, {}, twin.way.length - (way.length - front)
						for i in twin.first do
							from[i], to[i] = at - 2 * box.l, at
						end
						add(box, twin.way, from, to, v, math.max(tin, 0), math.huge, true).joins = true -- (as far from where they join as it is on its own way)
					elseif soon and tout > 0 then
						add(box, twin.way, twin.first, twin.last, 0, math.max(tin, 0), tout, false).soon = soon
					end
				end
			end
		end
		local left = way.length - front
		if left > reach or depth > 3 or not way.nexts[1] then -- (nothing leads on from there: a dead end)
			return
		elseif way.last.kind == "Stop" and left > -2 then
			-- (whether it stops there: it has to, and still can)
			local light, control = lightAt(way.last), way.last.control
			if light == true or (light == nil and not tram and (control == "Stop" or control == "Yield")) then
				local need = v * v / (2 * math.max(left, 0.5))
				if need < (if tram then TRAM_BRAKE else GENTLY * 0.6) or (need < 2.5 * GENTLY and box.slows > 0.6 * need) then
					return
				end
			end
		end
		local straight = false
		for _, after in if tram then way.nexts else NONE do
			straight = straight or after.turn == "Straight"
		end
		for _, after in way.nexts do
			if after.turn ~= "UTurn" and not (straight and after.turn ~= "Straight") then
				follow(box, after, front - way.length, depth + 1)
			end
		end
	end

	-- And one that drives anywhere else: straight on, or round as it turns; and for a second yet it speeds up as it does now, as one that pulls out.
	local function goFreely(box)
		local x, z, vx, vz, ax, az, step = box.x, box.z, box.vx, box.vz, box.ax, box.az, 0.35
		local cos, sin = math.cos(box.turn * step), math.sin(box.turn * step)
		local push = math.clamp(-box.slows, 0, HARDEST)
		local list = waysBy(x, z, box.l + 8 + (box.speed + push) * FREE)
		-- (ways it goes along: it's one that's in front there, or comes towards those there, from when it gets there on)
		local open, joined = {}, {}
		for _, b in box.blocks do
			joined[b.way] = (b.same and not b.aside) or nil
		end
		for t = step, FREE, step do
			if t < 1.5 then
				vx, vz = vx * cos - vz * sin, vx * sin + vz * cos
				ax, az = ax * cos - az * sin, ax * sin + az * cos
			end
			local faster = 1 + push * math.min(t - step / 2, 1) / box.speed
			x, z = x + vx * faster * step, z + vz * faster * step
			for _, way in list do
				local c = if not joined[way] and matters(way) then cover(way, box, x, z, ax, az, true) else nil
				if c and c.from and math.abs(c.cos) > 0.8 then
					joined[way] = true
					local along = (vx * way.line.hx[c.i] + vz * way.line.hz[c.i]) * faster
					for size in c.from do
						c.from[size] -= along * t
						c.to[size] -= along * t
					end
					add(box, way, c.from, c.to, along, t - step / 2, math.huge, true)
				elseif c and c.from then
					local last = open[way]
					if last and last.till > t - 1.5 * step then
						last.till, last.block.tout = t, t + step
						for size, from in c.from do
							last.block.from[size] = math.min(last.block.from[size] or from, from)
							last.block.to[size] = math.max(last.block.to[size] or c.to[size], c.to[size])
						end
					else
						add(box, way, c.from, c.to, 0, t - step / 2, t + step, false)
						open[way] = { till = t, block = box.blocks[#box.blocks] }
					end
				end
			end
		end
	end

	-- Looks where a box is now, and what it covers. Returns whether it's near a road.
	local function read(box)
		local at = box.root.CFrame * box.rel
		local look, x, y, z = at.LookVector, at.X, at.Y, at.Z
		local flat = math.sqrt(look.X ^ 2 + look.Z ^ 2)
		local ax, az = if flat > 0.2 then look.X / flat else 0, if flat > 0.2 then look.Z / flat else 1
		local was = box.was
		local moved = box.x == nil or math.abs(x - box.x) + math.abs(z - box.z) + math.abs(y - box.y) > 0.03 or math.abs(ax * box.az - az * box.ax) > 0.002
		if not moved and box.speed == 0 and box.whole and not box.dirty then
			-- (it has stood there till now: so it shows at once how it starts off)
			while was[2] do
				table.remove(was, 1)
			end
			was[1].time = T.now
			return box.near
		end
		table.insert(was, { time = T.now, x = x, z = z, ax = ax, az = az })
		while #was > 2 and T.now - was[2].time >= 0.2 do
			table.remove(was, 1)
		end
		local since = T.now - box.read
		if box.speed > 3 and since < HOLDS and not box.dirty and math.abs(ax * box.az - az * box.ax) < 0.004
			and (box.x + box.vx * since - x) ^ 2 + (box.z + box.vz * since - z) ^ 2 < 0.08 ^ 2 then
			return box.near
		end
		box.dirty = nil
		local old = was[1]
		local dt = T.now - old.time
		local speed = box.speed
		if dt > 0.05 and dt < 1.5 and math.abs(x - old.x) + math.abs(z - old.z) < 60 then
			box.vx, box.vz = (x - old.x) / dt, (z - old.z) / dt
			box.speed = math.sqrt(box.vx ^ 2 + box.vz ^ 2)
			box.turn = math.clamp(math.asin(math.clamp(old.ax * az - old.az * ax, -1, 1)) / dt, -1.5, 1.5)
			if speed == 0 then
				box.slows = -2 * box.speed / dt -- (from standing: it's twice as fast by now as it was on average)
			else
				box.slows += ((speed - box.speed) / math.max(T.now - box.read, 0.05) - box.slows) * 0.4
			end
		else
			box.vx, box.vz, box.speed, box.turn, box.slows, box.was = 0, 0, 0, 0, 0, { was[#was] }
		end
		if box.speed < 0.6 then
			box.vx, box.vz, box.speed, box.turn = 0, 0, 0, 0
		end
		if not box.one.seat and box.speed > 8 and box.vx * ax + box.vz * az < -0.8 * box.speed then
			-- (nothing says which way one without a seat faces but where it drives)
			box.rel, ax, az = box.rel * CFrame.Angles(0, math.pi, 0), -ax, -az
		end
		box.still = if box.speed == 0 then box.still or T.now else nil
		box.x, box.y, box.z, box.ax, box.az, box.read = x, y, z, ax, az, T.now
		-- (backing up, its front is where it goes)
		local v, vx, vz = box.speed, box.vx, box.vz
		box.blocks, box.near, box.lane, box.whole = {}, false, nil, v == 0
		local ways, lanes, turns, best, fit = waysBy(x, z, box.l + box.w + 12), {}, nil, nil, math.huge
		if box.doors and v == 0 then
			for side = 1, if box.doors.Magnitude > 1.5 then -1 else 1, -2 do
				local off = box.doors.Unit * (side * (box.w + DOORS / 2))
				local there = { l = box.l + 1, w = DOORS / 2, h = box.h, y = y, hints = {} }
				for _, way in ways do
					local c = cover(way, there, x + off.X, z + off.Z, ax, az, true)
					if c and c.from and math.abs(c.cos) > 0.8 then
						box.near = true
						add(box, way, c.from, c.to, 0, 0, math.huge, true).keeps = true
					end
				end
			end
		end
		for _, way in ways do
			local c = cover(way, box, x, z, ax, az, v == 0 or matters(way))
			if c then
				box.near = true
				local hx, hz = way.line.hx[c.i], way.line.hz[c.i]
				local along, across = vx * hx + vz * hz, vz * hx - vx * hz
				if c.from then
					-- (how long it's in there yet, if it drives out at the side)
					local out = math.huge
					if math.abs(across) > 2 then
						local wide = widest / 2 + BESIDE + c.ey
						out = math.max(wide - c.off * math.sign(across), 0) / math.abs(across)
					end
					local b = add(box, way, c.from, c.to, along, 0, out, math.abs(c.cos) > 0.8)
					-- (it's there now; how far it reaches to either side of the way's middle; and from where to where along it, whichever cars it's in the way of)
					b.here, b.right, b.left, b.rear, b.front = true, c.ey + c.off, c.ey - c.off, c.s - c.ex, c.s + c.ex
				elseif T.sirens and math.abs(c.off) - c.ey < widest / 2 + OVER and c.s + c.ex > 0 and c.s - c.ex < way.length then
					-- (it's beside the lane: in the way only of those that pull over that far)
					local from, to = {}, {}
					for size in T.sizes do
						from[size], to[size] = c.s - c.ex, c.s + c.ex
					end
					local b = add(box, way, from, to, along, 0, math.huge, math.abs(c.cos) > 0.8)
					b.aside, b.here, b.right, b.left = true, true, c.ey + c.off, c.ey - c.off
				end
				if math.abs(across) > 1 and along > 3 and c.off * across < 0 and c.cos > 0.8 then
					-- (it comes over into this lane: that's for the cars it isn't in the way of yet)
					local from, to = {}, {}
					for size in T.sizes do
						if not (c.from and c.from[size]) then
							from[size], to[size] = c.s - c.ex, c.s + c.ex
						end
					end
					local tin = math.max(math.abs(c.off) - c.ey - widest / 2 - BESIDE, 0) / math.abs(across)
					if next(from) and tin < 1.4 then
						add(box, way, from, to, along, tin, math.huge, true)
					end
				end
				-- (which lane, or turn, it drives along: one gets onto a turn only where that begins. At its end it'd look as if it came that way, too, when it goes
				-- straight on into the same lane; and cars that turn behind it would stop dead for that)
				if v > 1.5 and along > 0.93 * v and math.abs(c.off) < (if way.turn then 3 else 4.5) then
					local bad = math.abs(c.off) + 20 * (1 - along / v)
					if not way.turn and bad < fit then
						fit, best = bad, { way = way, c = c }
					elseif way.turn and (c.s - c.ex < 4 or not box.turns or box.turns[way]) then
						turns = turns or {}
						turns[way] = true
						table.insert(lanes, { way = way, c = c })
					end
				elseif v == 0 and not way.turn and way.last.kind == "Stop" and way.nexts[1] and c.cos > 0.8 and math.abs(c.off) < 4.5
					and way.length - c.s - c.ex < 14 then
					box.lane = way
				end
			end
		end
		if box.lane and type(box.one.needs) == "number" then
			-- (a tram that has waited at its line for long: nobody else drives into the lane it goes on in, till it's through)
			for _, turn in box.lane.nexts do
				for _, after in if turn.turn == "Straight" then turn.nexts else NONE do
					local from, to = {}, {}
					for size in T.sizes do
						from[size], to[size] = 0, math.min(box.one.needs, after.length)
					end
					add(box, after, from, to, 0, 0, math.huge, false).waits = true
				end
			end
		end
		table.insert(lanes, best)
		box.turns = turns or (if best then nil else box.turns)
		box.lanes = lanes -- (for those on foot: see near)
		for _, lane in lanes do
			follow(box, lane.way, lane.c.s + lane.c.ex, 0)
		end
		if #lanes == 0 and v > 0 then
			goFreely(box)
		end
		if box.lane then
			box.waits = if box.waits and box.waits.node == box.lane.last then box.waits else { node = box.lane.last, since = T.now, box = box }
		else
			box.waits = nil
		end
		return box.near
	end

	-------------------- What cars do about them --------------------

	-- How long a car takes for the next `far` studs, on a way, if nothing holds it up.
	local function timeFor(car, way, far)
		local gain, speed = set.Acceleration * car.push, car.speed
		far = math.max(far, 0)
		local fast = math.max(math.min(way.slowest * math.min(car.pace, 1), math.sqrt(speed * speed + 2 * gain * far)), 1)
		return far / fast + (fast - math.min(speed, fast)) ^ 2 / (2 * gain * fast)
	end

	-- Whether one is in the way of a car that drives beside the middle of its lane (see T.sideAt), once that's d studs on.
	local function isAside(car, b, d)
		local off, half = T.sideAt(car, car.odo + math.max(d, 0)), car.kind.width / 2 + BESIDE
		return off + half > -b.left and off - half < b.right
	end

	-- Whether a car goes on by a tram's open doors, d studs before its front: it's beside that tram already (beside any of its cars), or can't stop before it any more.
	local function goesBy(car, b, d, way)
		local size, most = car.size, math.max(1, car.speed ^ 2 / (2 * set.Braking))
		for _, one in blocks[way] or NONE do
			if one.keeps and one.from[size] and one.box.one.model.Parent == b.box.one.model.Parent and d + one.from[size] - b.from[size] < most then
				return true
			end
		end
		return false
	end

	-- How much room there is before a car up to something that's in its way on `way`, from d to e studs before its front; nil: that isn't.
	local function roomTo(car, b, d, e, way)
		if b.waits or (b.keeps and goesBy(car, b, d, way)) then
			return nil
		elseif b.aside or (b.here and car.side and not car.leaves) then
			if not car.side or car.leaves or not isAside(car, b, d) then
				return nil
			end
		end
		local speed, age, gain = car.speed, T.now - b.at, set.Acceleration * car.push
		local tin, tout = b.tin - age, b.tout - age
		if e < 0.3 or tout < 0 or (b.joins and tin > 1.5) then
			return nil
		elseif d > 0.3 then
			if (math.sqrt(speed * speed + 2 * gain * d) - speed) / gain > tout + 0.3 then
				return nil -- (it's gone by then)
			elseif tin > 0 and (not b.same or b.along <= 3) then
				-- (the car's through well before it comes; or just before it, and can't stop any more but dead: else it brakes, the sooner the better)
				local out = timeFor(car, way, e + car.length)
				if out < (b.soon or b.tin) - age - 0.5 or (out < tin and speed * speed > 5 * set.Braking * math.max(d - 1, 0)) then
					return nil
				end
			end
			if b.box.one.waits and not b.here and not b.same then
				-- (a tram that will only get there, or is about to be out of there: that changes with every look, so it's no reason to brake as hard as for what stands there)
				return math.max(d, T.roomFor(car) + speed * speed / set.Braking)
			end
			-- (close before it, but driving on: no reason to stop dead; less so if it only comes into that lane yet)
			return if b.same and b.along > 3 then math.max(d, if b.joins and tin > 0 then 0.4 * speed else 1 + 0.1 * speed) else d
		elseif tin > 0.4 or not (b.here or b.same) then
			return nil -- (it's in the way one will come: out of there)
		elseif b.same and b.along > 3 then
			-- (right beside it, on its way into the lane: the car falls back)
			return if e < 0.4 * car.length then nil else math.max(0.8 * wished(speed, b.along, car), 1.5)
		end
		return if e > car.length and d < -0.7 * car.length then nil else math.max(d, 0)
	end

	-- Cars that have stood behind one left there for long, and want to get round it, by the lane they want to be in: { car, at (where its rear would be, along that),
	-- till (when the others have waited long enough) }.
	local letIn = {}
	local lets = { speed = 0, length = 4, odo = 0, reach = 0, open = 0, cause = true, other = { waits = true }, holds = {}, stood = 0 }

	-- What those do that stand there for good: standing (by way: how far along it each begins, the nearest first), shut (how far along one can get, where there's no way round
	-- one of them: it's in the only lane, in an intersection, or right after or before one), leave (up to where cars should be in the lane beside, as this one is shut further
	-- on, or leads only to such), dead (there's no lane beside for that either: nobody turns in there who can go another way, and nobody comes in there). See survey.
	local standing, shut, leave, dead = {}, {}, {}, {}
	-- Whether a car can get round what stands s studs along a way, over the lane beside: there has to be room before it to stand and pull out, and nothing beside it.
	local function canPass(way, s)
		if not way.row then
			return false
		end
		local before = way.froms[1]
		local front = math.max(s - set.Gap - ROUND, if before and before.turn then T.sizes[1].length + 2 else 1)
		for _, one in if s - front < 16 then NONE else T.besideOf(way) do
			local i = T.pointAt(way, front)
			local till, at = one.till[i], one.at[i]
			local free = till ~= nil and till - front > OVER_IN and one.way.length - at - (if one.way.last.kind == "Stop" then 60 else 2) > OVER_IN
			for _, other in if free then standing[one.way] or NONE else NONE do
				free = free and (other < at - 10 or other > at + 75)
			end
			if free then
				return true
			end
		end
		return false
	end
	-- Whether cars on a way can go over into a lane beside it that leads on, before they've come `upTo` studs along it.
	local function canLeave(way, upTo)
		for _, one in if way.row then T.besideOf(way) else NONE do
			for s = T.sizes[1].length + 2, if dead[one.way] then -1 else upTo - 50, 20 do
				local i = T.pointAt(way, s)
				local till, at = one.till[i], one.at[i]
				if till and math.min(till, upTo) - s > 45 and one.way.length - at - (if one.way.last.kind == "Stop" then 60 else 2) > 45 and not (shut[one.way] and shut[one.way] < at + 120) then
					return true
				end
			end
		end
		return false
	end
	-- (T.wayOff) The lane beside a car's own that it should be in, as its own leads nowhere; nil: it's fine where it is, or can't go over just now.
	local function wayOff(car)
		local way = car.head.way
		local upTo = leave[way]
		for _, one in if upTo and T.along(car.head) < upTo then T.besideOf(way) else NONE do
			if not dead[one.way] and not leave[one.way] and T.placeFor(car, one) then
				return one
			end
		end
		return nil
	end
	-- (a hook, see T.on.share)
	local function share(_, way)
		local after = if #way.nexts == 1 then way.nexts[1] else nil
		return if dead[way] then 1e-6 elseif leave[way] or (after and leave[after]) then 0.3 else 1
	end
	-- Has a car choose another way, if its own leads into one that's shut, and it can still turn off before.
	local function turnOff(car)
		local soon, from, leg = car.odo + car.speed ^ 2 / (2 * set.Braking * T.EASE) + (if car.speed > 2 then 5 else 0), car.head, car.head.next
		while leg and not dead[leg.way] do
			from, leg = leg, leg.next
		end
		if leg and leg.from > soon and not next(leg.took) and T.along(car.head) < (shut[car.head.way] or math.huge) then
			for _, other in from.way.nexts do
				if not dead[other] then
					return T.rethink(car)
				end
			end
		end
	end

	-- How far an AI car reaches to one side of the middle of its lane: one that's half-way over stands aslant, its corners stick out.
	local function sticksOut(it, hand)
		local half, long = it.kind.width / 2, it.length
		if not it.side then
			return half
		end
		local a, b = T.sideAt(it, it.odo - T.WHEELS * long), T.sideAt(it, it.odo - (1 - T.WHEELS) * long)
		local sin = math.clamp((a - b) / ((1 - 2 * T.WHEELS) * long), -1, 1)
		local front, rear = a + T.WHEELS * long * sin, b - T.WHEELS * long * sin
		return (if hand == "Right" then math.max(front, rear) else -math.min(front, rear)) + half * math.sqrt(1 - sin * sin)
	end

	-- (T.others) What's in front of a car, and how far off: `found`, `gap` studs ahead, or one of these, if it's nearer.
	local function ahead(car, found, gap)
		if T.now > (car.heeds or -1) then
			return found, gap
		end
		local size, leg, far, best = car.size, car.head, car.odo + car.speed * 4 + 60, nil
		local on = nil -- (the leg it's on)
		local one = letIn[leg.way]
		if one and one.car ~= car and T.now < one.till and not car.leaves then
			-- (the next one that comes up to it, and can stop gently, lets it in)
			local away = one.at - T.along(leg)
			if away > 0 and away < gap and away - T.roomFor(car) > car.speed ^ 2 / (2 * set.Braking * T.EASE) then
				found, gap = lets, away
			end
		end
		while leg and leg.from < far do
			for _, b in blocks[leg.way] or NONE do
				local from, age = b.from[size], T.now - b.at
				-- (one that comes to where its own way joins that lane: not for who's yet to drive in there, and waits for it: see wait)
				local d = if from and age <= b.tout and not (b.joins and leg.way.turn and leg ~= car.head) then leg.from - car.odo + b.along * age + from else gap
				if d < gap then
					local room = roomTo(car, b, d, d - from + b.to[size], leg.way)
					if room and room < gap then
						gap, best, on = room, b, leg
					end
				end
			end
			leg = leg.next
		end
		local more, box = 0, best and best.box
		if best then
			local along = if best.same then best.along else 0
			found = box.lead
			found.speed, found.reach = along, if along > 0 then along * along / (2 * set.Braking) else 0
			found.cause = if box.speed == 0 then box else true
		end
		-- (one that stands there for good, and there's a lane beside: so far back that it can get round it, once there's room; and round those that stand behind it. But who
		-- moves over just now goes on till it's all the way over)
		if (best or (found and found.speed < 1 and T.now - (found.blocked or -9) < 1)) and not car.leaves then
			on = on or car.head
			while on.next and on.to < car.odo + gap do
				on = on.next
			end
			if not best or box.gone then
				if canPass(on.way, car.odo + gap - on.from) then
					car.blocked, car.tight, car.behind, car.before = T.now, gap, best, if best then nil else found
					car.blockedBy = if best then box else found.blockedBy
					more = ROUND
				end
			elseif box.alone and not box.waits and set.LaneChanges ~= "Never" and on.way.row and T.besideOf(on.way)[1] then
				more = EXTRA
			end
		end
		if more == 0 then
			return found, gap
		end
		-- (no more of that than it can brake for gently, nor so far back that it'd stand in the intersection before)
		local least = T.roomFor(car) + math.max(0.5 * car.speed + car.speed ^ 2 / (2 * set.Braking * T.EASE), on.from + car.length + 2 - car.odo)
		return found, math.max(gap - more, math.min(gap, least))
	end

	-- (T.pullOut) In how many studs a car that stands close behind one has to get over to the lane `one` beside its own, `wide` studs off, to clear it: as many as it may,
	-- `most` at most; nil: it's too close, or there's no room to get over at all.
	local function pullOut(car, one, wide, most)
		if most < 1.1 * wide then
			return nil
		end
		local long, half, tight, lead, it = car.length, car.kind.width / 2, car.tight, car.behind, car.before
		if it and it.leaves then
			return nil -- (it's just getting out itself)
		end
		local reach = if lead then (if one.hand == "Right" then lead.right else lead.left) or 3.5 elseif it and it.odo then math.max(sticksOut(it, one.hand), 3.5) else 3.5
		tight -= if it and it.side then 1 else 0 -- (its corner comes a little further back than its middle)
		local last = car.steep
		if last and last.one == one and math.abs(last.tight - tight) < 0.2 and math.abs(last.reach - reach) < 0.2 then
			return if last.over then math.min(last.over, most) else nil
		end
		local function share(s, over)
			local t = math.clamp(s / over, 0, 1)
			return (3 * t ^ 2 - 2 * t ^ 3) * wide
		end
		-- (its near side, and its corner in front, as it drives over: whether they keep off the other's rear)
		local function clears(over)
			for s = 1, over + long do
				local a, b, base = share(s, over), share(s - (1 - 2 * T.WHEELS) * long, over), (1 - 2 * T.WHEELS) * long
				local flat = math.sqrt(base ^ 2 + (a - b) ^ 2)
				local cos, sin = base / flat, (a - b) / flat
				local ahead = s - T.WHEELS * long * (1 - cos) + half * sin
				local side = a + T.WHEELS * long * sin - half * cos
				if ahead > tight - 0.5 and side - math.min(ahead - tight + 0.5, long * cos) * sin / cos < reach + 0.4 then
					return false
				end
			end
			return true
		end
		local over = if clears(most) then most elseif clears(1.1 * wide) then 1.1 * wide else nil
		if over and over < most then
			local high = most
			for _ = 1, 5 do
				local middle = (over + high) / 2
				if clears(middle) then
					over = middle
				else
					high = middle
				end
			end
		end
		car.steep = { one = one, tight = tight, reach = reach, over = over }
		return over
	end
	T.pullOut = pullOut

	-- (T.othersWait) Whether a car has to wait before a gate because of one of them: it'd be in the way of it in there, or find no room after that, up to `room`; or that
	-- one has come to its line before it, and goes first.
	local function wait(car, leg, gate, room)
		if T.now > (car.heeds or -1) and not waiting[1] then
			return false
		end
		local size, way = car.size, leg
		while way and way.from < room do
			for _, b in blocks[way.way] or NONE do
				local from = b.from[size]
				if from and not b.aside and not b.joins then
					local age = T.now - b.at
					local moved = way.from - car.odo + b.along * age
					local d, e, tin, tout = moved + from, moved + b.to[size], (b.soon or b.tin) - age, b.tout - age
					if e > 0 and tout > 0 and way.from + b.to[size] > leg.from + 0.5 then
						if b.same and tin <= 0 and b.along > -1 then
							-- (it drives on, or stands: whether there's room behind it)
							if d + b.along * math.min(3, tout) < room - car.odo then
								car.cause = if b.box.speed == 0 then b.box else true
								return true
							end
						elseif timeFor(car, way.way, d) < tout + 0.6 and timeFor(car, way.way, e + car.length) > tin - 1 then
							car.cause = if b.box.speed == 0 then b.box else true
							return true
						end
					end
				end
			end
			way = way.next
		end
		-- (those that stand at a line of this intersection)
		for _, w in if gate.node then waiting else NONE do
			local since = w.may and T.now - w.may or math.huge
			if w.node ~= gate.node and w.node.junction == gate.node.junction and since < COURTESY and lightAt(w.node) ~= true then
				for _, its in T.byStart[w.node] or NONE do
					local own = its.gates[1]
					local rank, mine = if own and own.node then T.rank(own) else 99, T.rank(gate, car)
					if rank < mine or (rank == mine and (car.waits ~= gate or w.since < car.since)) then
						for _, meet in own.meets do
							if meet.twin.way == leg.way then
								car.cause = true
								return true
							end
						end
					end
				end
			end
		end
		return false
	end

	-- (T.othersLead) The next one before a car that'd be `at` studs along a way: `lead`, `gap` studs off, or one of these; false: one's right there.
	local function leadAt(way, at, car, lead, gap)
		for _, b in if lead == false then NONE else blocks[way] or NONE do
			local from = b.from[car.size]
			if from and not b.aside and b.tin - (T.now - b.at) < 1.5 then
				local moved = b.along * (T.now - b.at) - at
				local d, e = moved + from, moved + b.to[car.size]
				if e > -car.length - 2 and d < 2 then
					return false, 0
				elseif d >= 2 and d < gap then
					local its = b.box.lead
					its.speed, its.reach = b.along, if b.along > 0 then b.along ^ 2 / (2 * set.Braking) else 0
					lead, gap = its, d
				end
			end
		end
		return lead, gap
	end
	-- (T.othersBeside) Whether one keeps a car from moving over into a lane at `place` (see placeFor in Lanes): one in its own lane that it'd run into on the way, or
	-- one that comes up behind it there.
	local function beside(car, one, place)
		local size, leg = car.size, car.head
		for _, b in blocks[leg.way] or NONE do
			local from = b.from[size]
			if from and not b.aside and b.tin - (T.now - b.at) < 1.5 then
				local moved = leg.from - car.odo + b.along * (T.now - b.at)
				if moved + b.to[size] > 0 and moved + from + math.max(b.along, 0) * place.past / math.max(car.speed, 5) < place.past + 2 then
					return true
				end
			end
		end
		local rear = place.at - car.length
		for _, b in blocks[one.way] or NONE do
			local from = b.from[size]
			if from and not b.aside and b.tin - (T.now - b.at) < 2 then
				local moved = b.along * (T.now - b.at)
				local first, last = moved + from, moved + b.to[size]
				if first > place.at + 2 then
					if first - place.at < set.Gap or first - place.at + math.max(b.along, 0) ^ 2 / (2 * set.Braking) - set.Gap < place.out + 2 then
						return true
					end
				elseif last > rear - 2 or rear - last < set.Gap / 2 + b.along * 1.2 + math.max(b.along ^ 2 - car.speed ^ 2, 0) / (2 * set.Braking * T.EASE) then
					return true
				end
			end
		end
		-- (and one that comes from further back than the lane begins, or into it)
		for _, before in if rear < 80 then one.way.froms else NONE do
			for _, b in blocks[before] or NONE do
				local to = b.to[size] -- (nil: it drives so far beside the middle there that a car of this size is out of its way)
				if to and b.along > 3 and b.same and not b.aside and before.length - to + rear < set.Gap / 2 + b.along * 1.5 then
					return true
				end
			end
		end
		return false
	end

	-- (T.othersAt) Whether one is where a car of that length would come in, its front `at` studs along a way, or gets there soon.
	local function isAt(way, at, long)
		if dead[way] and at < (shut[way] or math.huge) then
			return true -- (it'd only stand there)
		end
		for _, leg in way.cars do
			local its, off = leg.car, T.along(leg) - at
			if its.held and T.now - its.held < 3 and off > 0 and off - its.length < 60 then
				return true -- (nor behind those who wait behind one that's left there, if that's how far back they stand)
			end
		end
		local spot = T.spotAt(way, at - long / 2)
		for _, one in known do
			for _, box in one.boxes do
				local ago = T.now - box.read
				for t = ago, if not box.x then -1 elseif box.speed > 3 then ago + 2.1 else ago, 0.35 do
					if (box.x + box.vx * t - spot.X) ^ 2 + (box.z + box.vz * t - spot.Z) ^ 2 < (box.l + long / 2 + 4) ^ 2 and math.abs(box.y - spot.Y) < 15 then
						return true
					end
				end
				-- (nor soon after one that drives on along there: a car comes in as fast as it may go, and may be the first to come that way: see matters)
				local c = if cells and box.speed > 0 then cover(way, box, box.x + box.vx * ago, box.z + box.vz * ago, box.ax, box.az) else nil
				if c and c.cos > 0.8 and math.abs(c.off) < 5 and c.s > at - long and c.s - c.ex < at + 60 then
					return true
				end
			end
		end
		for _, b in blocks[way] or NONE do
			for size, from in if b.aside then NONE else b.from do
				local moved = b.along * (T.now - b.at)
				local first, last = moved + from, moved + b.to[size]
				-- (nor right behind one that's left there)
				if last > at - long - 6 - math.max(b.along, 0) * 2 and first < at + (if b.same and b.along == 0 then ROUND + 2 * set.Gap else 4) then
					return true
				end
			end
		end
		return false
	end

	-------------------- For those on foot --------------------

	-- (T.othersNear) Those within `far` studs of x, z, or that may be in `soon` seconds, as fast as they are: their boxes, put in `list`. Each was at
	-- x, y, z, at `read`, and has gone on by vx, vz a second since; lanes: the ways it drives along, if it drives in a lane ({ way, c: see cover }).
	local function near(x, z, far, soon, list)
		table.clear(list)
		for _, one in known do
			for _, box in one.boxes do
				if box.x and (box.x - x) ^ 2 + (box.z - z) ^ 2 < (far + box.l + box.speed * soon) ^ 2 then
					table.insert(list, box)
				end
			end
		end
		return list
	end

	-------------------- At work --------------------

	local listening = false
	-- (a hook: one that pulls out from close behind something does so slowly, whatever Lane Changes says: see placeFor in Lanes)
	local function slowly(car, want)
		return if car.leaves and car.side and car.side.slow then math.min(want, car.side.slow) else want
	end
	local function listen(yes)
		if yes ~= listening then
			listening = yes
			T.others, T.othersWait, T.othersLead, T.othersBeside = nil, nil, nil, nil
			T.wayOff = nil
			T.drop(on.want, slowly)
			if yes then
				T.others, T.othersWait, T.othersLead, T.othersBeside = ahead, wait, leadAt, beside
				T.wayOff = wayOff
				table.insert(on.want, slowly)
			end
		end
	end

	local rests = setmetatable({}, { __mode = "k" }) -- (where anchored seats were as somebody sat down in them)
	-- Who sits in what: those aren't on foot (T.seated; see lookForPlayers).
	local function lookAtPlayers()
		for _, one in known do
			one.driven = false
		end
		local now = {}
		for _, player in Players:GetPlayers() do
			local human = player.Character and player.Character:FindFirstChildWhichIsA("Humanoid")
			local seat = human and human.SeatPart
			if seat and isIgnored(seat) then
				now[player] = true -- (no notice is taken of who sits in there, either)
			elseif seat then
				local one = seatOf[seat]
				if one == nil or (one and known[one.model] ~= one) then
					one = ownerOf(seat)
					if not one and not seat:IsA("VehicleSeat") and (seat.AssemblyRootPart or seat).Anchored then
						-- (a bench, or a chair: it's only in a vehicle if it goes somewhere)
						rests[seat] = rests[seat] or seat.Position
						one = if (seat.Position - rests[seat]).Magnitude > 3 then take(seat) else nil
					elseif not one then
						one = if isOurs(seat) or seat:IsDescendantOf(player.Character) then false else take(seat) or false
					end
					seatOf[seat] = one
				end
				if one and one.boxes[1] then
					one.driven = true
					now[player] = true
				end
			end
		end
		T.seated = if next(now) then now else nil
		for _, one in known do
			-- (whoever drives one drives what hangs on it)
			local by = one.by
			for _ = 1, 5 do
				one.driven = one.driven or (by ~= nil and known[by.model] == by and by.driven)
				by = by and by.by
			end
		end
	end

	-- (T.vehicles) What players sit in, whatever StopForVehicles says: a list of { model (all of it; a part, if it's in no model), players (who sits in it), ignored
	-- (TrafficIgnore leaves it out) }.
	local wholes = setmetatable({}, { __mode = "k" }) -- (by seat, for what isn't known: { model, at (when that was looked up) })
	function T.vehicles()
		local list, by = {}, {}
		for _, player in Players:GetPlayers() do
			local human = player.Character and player.Character:FindFirstChildWhichIsA("Humanoid")
			local seat = human and human.SeatPart
			if seat and not isOurs(seat) and not seat:IsDescendantOf(player.Character) then
				local one, kept = seatOf[seat], wholes[seat]
				if not one and not (kept and T.now - kept.at < 10) then
					kept = { model = (wholeOf(seat)), at = T.now }
					wholes[seat] = kept
				end
				local model = if one then one.model else kept.model
				local its = by[model]
				if not its then
					its = { model = model, players = {}, ignored = isIgnored(seat) }
					by[model] = its
					table.insert(list, its)
				end
				table.insert(its.players, player)
			end
		end
		return list
	end
	-- (T.othersOn) Whether one of them is on a way from `from` to `to` studs along it, or gets there within so many seconds.
	function T.othersOn(way, from, to, seconds)
		for _, b in blocks[way] or NONE do
			local age = T.now - b.at
			if not b.aside and b.tin - age < seconds and b.tout > age then
				local first, last, on_ = firstOf(b) + b.along * age, lastOf(b) + b.along * age, b.along * seconds
				if math.max(last, last + on_) > from and math.min(first, first + on_) < to then
					return true
				end
			end
		end
		return false
	end

	-- (marked ones that are marked only now, or no longer; and those that have changed, or are gone)
	local due = {} -- (those to be measured again, one after another)
	local function search()
		for d in skipped do
			if not d:IsDescendantOf(workspace) then
				skipped[d] = nil
			elseif not isIgnored(d) then
				skipped[d] = nil
				table.insert(fresh, d)
			end
		end
		for _, d in workspace:GetChildren() do
			for _, model in if d:IsA("Folder") then d:GetChildren() else { d } do
				if model:IsA("Model") and not known[model] and model:GetAttribute("TrafficVehicle") == true then
					table.insert(fresh, model)
				end
			end
		end
		for model, one in known do
			if not model:IsDescendantOf(workspace) then
				drop(one)
			elseif isIgnored(if one.marked then model else one.start) then
				skipped[if one.marked then model else one.start] = true
				drop(one)
			elseif one.marked and model:GetAttribute("TrafficVehicle") ~= true then
				drop(one)
				for _, d in model:GetDescendants() do
					table.insert(fresh, if d:IsA("VehicleSeat") then d else nil)
				end
			elseif (one.stale or (T.now - one.checked > 20 and (one.start.Position - one.at).Magnitude > 2)) and not table.find(due, one) then
				table.insert(due, one) -- (what stands as it stood needn't be)
			end
		end
	end
	local function measureNext()
		local one = table.remove(due, 1)
		if one and known[one.model] == one and one.start:IsDescendantOf(workspace) then
			renew(one)
		end
	end
	-- One of its parts goes: if it's what it was found by, that's another one from now on.
	local function lose(d)
		local one = if known[d] then nil else seatOf[d] or nil
		seatOf[d] = nil
		if known[d] then
			return drop(known[d])
		elseif not one and next(known) and d:IsA("BasePart") then
			one = ownerOf(d)
		end
		if not one then
			return
		end
		one.stale = true
		if one.start == d then
			one.start, one.seat = nil, nil
			for seat, its in seatOf do
				one.start = if its == one then seat else one.start
			end
			one.seat = one.start
			for _, box in one.boxes do
				one.start = one.start or (if box.root ~= d then box.root else nil)
			end
			if not one.start then
				drop(one)
			end
		end
	end

	local nextSearch, connected = 0, nil
	local survey -- (see further down)
	local function stop()
		for _, connection in connected or {} do
			connection:Disconnect()
		end
		connected, known, seatOf, skipped, fresh, due, waiting, blocks = nil, {}, {}, {}, {}, {}, {}, {}
		T.seated, T.othersAt, T.othersNear = nil, nil, nil
		survey()
		listen(false)
	end
	local function start()
		connected = {
			workspace.DescendantAdded:Connect(consider),
			workspace.DescendantRemoving:Connect(lose),
		}
		for i, d in workspace:GetDescendants() do
			if i % 500 == 0 then
				T.rest()
			end
			consider(d)
		end
	end
	-- Whether one stands where it'll stay: nobody's in it, or it doesn't drive on though it's at no line and nobody's before it whom it may be waiting for. And whether
	-- nobody's before it.
	local function isLeft(one, box)
		if one.marked and one.model:GetAttribute("TrafficWaits") == true then
			return false, false
		end
		local waits = box.waits and one.driven ~= false
		for _, b in if box.still and not waits then box.blocks else NONE do
			local rear = if b.here and b.same and not b.aside then lastOf(b) else nil
			for _, leg in if rear then b.way.cars else NONE do
				local off = T.along(leg) - leg.car.length - rear
				if off > -3 and off < 2 * set.Gap then
					return one.driven == false or T.now - (leg.car.blocked or -9) < 1, false
				end
			end
			for _, other in if rear then blocks[b.way] or NONE else NONE do
				local off = if other.box ~= box and other.box.one ~= one and other.here and not other.aside then firstOf(other) - rear else math.huge
				if off > -3 and off < 2 * set.Gap then
					return one.driven == false or other.box.gone == true, false
				end
			end
		end
		return box.still ~= nil and not waits and (one.driven == false or T.now - box.still > 3), true
	end
	-- Cars that have stood for long at an intersection where one of them drives about, slowly, say, or behind one that does: they wait for it, or for those it holds up,
	-- so they aren't stuck (and taken away for that).
	local visited = {} -- (by intersection: when one was last on one of its ways, or about to be)
	local function excuse()
		for way, list in blocks do
			for _, b in if way.junction then list else NONE do
				visited[way.junction] = if b.box.gone then visited[way.junction] else T.now
			end
		end
		for _, car in T.cars do
			local first = if car.still > T.STUCK / 3 then car else nil
			for _ = 1, 20 do
				if not first or first.waits or first.other then
					break
				end
				local lead, gap = T.inFront(first)
				first = if lead and gap < T.roomFor(first) + 6 then lead else nil
			end
			local node = first and first.waits and first.waits.node
			if node and node.junction and T.now - (visited[node.junction] or -math.huge) < HELD_UP then
				car.still = 0
			end
		end
	end
	-- Once a second: which ways are shut by one that stands there for good, and what leads only there (see standing); and whom that has held up for so long that they're stuck.
	function survey()
		local before = next(dead) or next(leave)
		standing, shut, leave, dead = {}, {}, {}, {}
		for way, list in blocks do
			for _, b in list do
				local box = b.box
				if b.here and not b.aside and box.gone and T.now - box.still > (if box.one.driven == false then 3 else 15) then
					standing[way] = standing[way] or {}
					table.insert(standing[way], firstOf(b))
					if box.shuts == box.still then
						shut[way] = math.min(shut[way] or math.huge, firstOf(b))
					end
				end
			end
		end
		for way, list in standing do
			table.sort(list)
			for _, s in list do
				if s < (shut[way] or math.huge) and not canPass(way, s) then
					shut[way] = s
				end
			end
		end
		local todo = {}
		for way in shut do
			table.insert(todo, way)
		end
		for _ = 1, 200 do
			local way = table.remove(todo)
			if not way then
				break
			end
			local upTo = shut[way] or way.length
			if canLeave(way, upTo) then
				leave[way] = upTo
			else
				dead[way] = true
				for _, from in way.froms do
					local all = not dead[from] and not leave[from]
					for _, after in from.nexts do
						all = all and (dead[after] or after.turn == "UTurn")
					end
					if all then
						table.insert(todo, from)
					end
				end
			end
		end
		local now = next(dead) or next(leave)
		if (now ~= nil) ~= (before ~= nil) then
			T.drop(on.share, share)
			if now then
				table.insert(on.share, share)
			end
		end
		local old, other = T.dead or NONE, false
		for way in dead do
			other = other or not old[way]
		end
		for way in old do
			other = other or not dead[way]
		end
		T.dead = if next(dead) then dead else nil
		if other and T.forgetPaths then
			T.forgetPaths() -- (routes go round those)
		end
		for i = #T.cars, 1, -1 do
			local car = T.cars[i]
			local by, round, moved = car.heldBy, car.blockedBy, car.moved or -9
			if round and moved > car.blocked then
				round.passed, round.shuts, car.blockedBy = moved, nil, nil -- (it has got over into the lane beside: that's of help there)
			end
			car.heldSince = if car.heldSince and moved > car.heldSince then nil else car.heldSince
			if by and known[by.one.model] == by.one and T.now - car.held < 15 then
				car.heldSince = car.heldSince or T.now
				local most = if by.one.driven == false and by.one.model:GetAttribute("TrafficWaits") ~= true then HELD else HELD_BY
				if car.held - (car.blocked or -9) < 2 then
					if T.now - math.max(car.heldSince, by.passed or -math.huge) > HELD then
						by.shuts = by.still -- (nobody has got over there for so long: that lane's no help, as if there was none, for as long as that one stands)
					else
						most = math.max(most, HELD_BESIDE)
					end
				end
				-- (those behind drive up as one goes: it's as long for them)
				if by.speed == 0 and T.now - car.held < 8 and T.now - car.heldSince > most and not car.leaves then
					T.remove(car, "Stuck")
					continue
				end
			else
				car.heldSince = nil
			end
			if now and not car.leaves then
				turnOff(car)
			end
		end
	end
	-- Looks where one is, and what it covers now.
	local nextSeats, nextMark, nextExcuse = 0, 0, 0
	local function update(one, box)
		local before = box.blocks
		local doors = nil
		if one.marked then
			local needs = one.model:GetAttribute("TrafficNeeds")
			box.dirty = box.dirty or needs ~= one.needs or nil
			one.waits, one.needs, doors = one.model:GetAttribute("TrafficWaits") == true, needs, one.model:GetAttribute("TrafficDoors")
		end
		if doors ~= box.doors then
			box.doors, box.dirty = doors, true
		end
		if not box.root:IsDescendantOf(workspace) then
			box.blocks, box.near, box.waits, box.whole = {}, false, nil, false
			box.next = T.now + IDLE
		else
			local near = read(box)
			box.next = T.now + (if box.speed > 0 or (near and not box.still) then LOOK elseif near then IDLE / 2 else IDLE)
		end
		box.gone, box.alone = isLeft(one, box)
		if box.blocks ~= before then
			unblock(before)
			for _, b in box.blocks do
				local list = blocks[b.way]
				if list then
					table.insert(list, b)
				else
					blocks[b.way] = { b }
				end
			end
		end
	end
	-- One look at all of them (first: before the cars come, when it may take its time).
	local function look(first)
		if fresh[1] then
			local list = fresh
			fresh = {}
			for _, d in list do
				goThrough(d)
			end
		end
		if first or T.now >= nextSeats then
			nextSeats = T.now + SEATS
			lookAtPlayers()
		end
		if T.now >= nextSearch then
			nextSearch = T.now + SEARCH
			search()
		end
		measureNext()
		T.othersAt = if next(known) then isAt else nil
		T.othersNear = if next(known) then near else nil
		if not next(known) then
			if next(standing) then
				blocks = {}
				survey()
			end
			return listen(false)
		elseif not cells then
			if first then
				sortWays()
			elseif not sorting then
				task.spawn(sortWays)
			end
			if not cells then
				return
			end
		end
		if not (first or T.now >= nextMark) then
			-- (one after another, each when it's its turn)
			for _, one in known do
				for _, box in one.boxes do
					if T.now >= box.next then
						update(one, box)
					end
				end
			end
			return
		end
		nextMark = T.now + 0.1
		waiting = {}
		for _, one in known do
			for _, box in one.boxes do
				if first or T.now >= box.next then
					update(one, box)
				end
				local w = box.waits
				if w and one.driven == true then
					-- (since when it may go: it has come there, or its light has turned green)
					local red = lightAt(w.node) == true
					w.may = if red then nil else w.may or T.now
					table.insert(waiting, w)
				end
			end
		end
		if T.now >= nextExcuse then
			nextExcuse = T.now + 1
			excuse()
			survey()
		end
		-- (who has waited to get round one of them for long)
		local before = letIn
		letIn = {}
		for _, car in if next(blocks) then T.cars else NONE do
			if car.plan and car.stood > 4 and T.now - (car.blocked or -9) < 1 and not car.leaves then
				local place = T.placeFor(car, car.plan.one)
				local to = car.plan.one.way
				local was = before[to]
				if place and not (letIn[to] and letIn[to].car.stood > car.stood) then
					was = if was and was.car == car and T.now < was.till + 6 then was else { car = car, till = T.now + 6 }
					was.at = place.at - car.length
					letIn[to] = was
				end
			end
		end
		-- (whom it matters to: nobody else has to ask)
		for _, list in { blocks, letIn } do
			for way in list do
				for leg in way.comers do
					local car = leg.car
					if leg.from - car.odo < car.speed * 4 + 160 then
						car.heeds = T.now + 0.25
					end
				end
			end
		end
		listen(next(blocks) ~= nil)
	end
	table.insert(on.tick, function()
		if not set.StopForVehicles then
			if connected then
				stop()
			end
			return
		elseif not connected then
			task.spawn(start)
		end
		look()
	end)
	-- (before the first cars come: what stands there already; and the cars may be of other sizes now)
	table.insert(on.meets, function()
		widest = 0
		for _, size in T.sizes do
			widest = math.max(widest, size.width)
		end
		if set.StopForVehicles then
			if not connected then
				start()
			end
			for _, one in known do
				for _, box in one.boxes do
					box.dirty, box.next = true, 0
				end
			end
			look(true)
		end
	end)
	script.Destroying:Connect(stop)
end
]==],
}
