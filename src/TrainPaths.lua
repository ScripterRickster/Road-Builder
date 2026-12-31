--[[
	TrainPaths: The tracks as paths for AI trains (AI Trains tab): what the script in a game runs trains along (see TrainScript, RunTracks), as nothing in a game
	can work out where a track's rails run. They're one folder in the Workspace, TrainPaths, found by its attribute RoadBuilderTrains = 1, in it a
	Configuration for each piece: one track of a railway or a tram line from a switch, or an end, to the next. A piece's attributes:

	  Id        a number, its own in this folder. They're counted anew each time: what's to last goes by stops or places, not by these
	  Kind      "Rail" or "Tram"
	  Points    "x,y,z,lean;x,y,z,lean;...": in the middle between the rails, at the rails' tops, where the rails bend; lean: how much it rises for each stud
	            out to its right (banked track)
	  Way       which way its trains go by themselves: 1: on along its points, -1: back, 0: either. (One track alone: 0; side by side, each its own,
	            as their signals have it: see Trackside.) Where nothing leads back, a train goes to and fro on it all the same
	  Gauge, Width      between its rails; how wide a train may be there
	  Owner, Track      the id of the railway or tram line it's of, and which of its tracks (1: the leftmost)
	  Hand      which side of two its trains keep to, as its signals have it: 1: the right, -1: the left (whose side of a passing loop is whose)
	  Next, Before      JSON: what goes on from its finish, and from its start: { { id, end } }: that piece, come in at by its "start" or its "finish"
	  Stops     JSON: the platforms along it: { { id (the station's or tram stop's), name, from, to (along it), sides ("Left", "Right", "Both": where the
	            platform is, for who looks on along it), floor (how high over the rails) } }
	  With      JSON: where a train on another piece would touch one here: { { id, from, to (along this one), first, last (along that) } }: past a switch till
	            the two have parted, tracks crossing one another, or laid close together

	The folder's attribute Lines is the lines trains run on by themselves (Whole Network), as TrainLines finds them.

	make lays them (Run Trains), follow lays them again after a build, and has the lines made by hand go by them (TrainLines), found is the folder, read gives
	the pieces that are in it, remove takes it away. join turns whole tracks into pieces, for the tests too (tests\lib\TrainSim.luau), lay puts pieces
	in the place.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local Rails = require(script.Parent.Rails)
local RoadData = require(script.Parent.RoadData)
local StopSites = require(script.Parent.StopSites)
local Trackside = require(script.Parent.Trackside)

local DEFAULTS = Config.DEFAULTS
local HttpService = RoadData.HttpService
local breathe = Config.breathe

local TrainPaths: any = {}

local MARK, NAME = Config.TRAINS.MARKS.PATHS, "TrainPaths"
local ENDS = { "start", "finish" }
-- how near two tracks' ends have to be to one another (or one's end to the middle of another) to be joined, and how much they may differ in direction
-- there (the cosine); how close to a track's end nothing branches off; how wide trains and trams are, in gauges (see StopSites: twice what they
-- reach), and how high; how much room is to be between two; how far on either side of where one piece goes on into another they're no two tracks
local NEAR, SAME, LEAST = 0.75, 0.9, 3
local TRAIN, TRAM, HIGH, ROOM, BESIDE = 2.1, 1.84, 14, 1, 30
-- how high over the road a tram's rails lie (see Trams), and how closely their path follows it
local RAIL, STEP, CLOSE = 0.12, 4, 0.02

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end

-- The folder in the place; nil if there's none.
function TrainPaths.found(): any
	for _, d in workspace:GetChildren() do
		if d:GetAttribute(MARK) == 1 then
			return d
		end
	end
	return nil
end

--------------------------------------------------------------------------------
-- Whole tracks into pieces
--------------------------------------------------------------------------------

-- How far along each of a line's points lies.
local function measured(points: { any }): { number }
	local far = table.create(#points, 0)
	for i = 2, #points do
		far[i] = far[i - 1] + (points[i].at - points[i - 1].at).Magnitude
	end
	return far
end
-- The point of a line nearest to q: how far along, how far off, and the way the line goes there.
local function nearestOn(L: any, q: any): (number, number, any)
	local s, off, look = 0, math.huge, Vector3.xAxis
	for i = 2, #L.points do
		local a, v = L.points[i - 1].at, L.points[i].at - L.points[i - 1].at
		local f = math.clamp((q - a):Dot(v) / math.max(v:Dot(v), 1e-9), 0, 1)
		local away = (a + v * f - q).Magnitude
		if away < off then
			s, off, look = L.far[i - 1] + v.Magnitude * f, away, flat(v)
		end
	end
	return s, off, look.Unit
end
-- What's s studs along a line: { at, lean }.
local function pointAt(L: any, s: number): any
	local i = 2
	while i < #L.points and L.far[i] < s do
		i += 1
	end
	local a, b = L.points[i - 1], L.points[i]
	local f = math.clamp((s - L.far[i - 1]) / math.max(L.far[i] - L.far[i - 1], 1e-9), 0, 1)
	return { at = a.at:Lerp(b.at, f), lean = a.lean + (b.lean - a.lean) * f }
end
-- A line's points from s0 to s1 along it.
local function between(L: any, s0: number, s1: number): { any }
	local out = { pointAt(L, s0) }
	for i, p in L.points do
		if L.far[i] > s0 + 0.05 and L.far[i] < s1 - 0.05 then
			table.insert(out, p)
		end
	end
	table.insert(out, pointAt(L, s1))
	return out
end
-- Where a piece's end e is, and which way it leads from there into the piece.
local function endOf(piece: any, e: string): (any, any)
	local pts = piece.points
	local n = #pts
	local p, q = pts[if e == "start" then 1 else n].at, pts[if e == "start" then 2 else n - 1].at
	return p, flat(q - p).Unit
end

-- The pieces that whole tracks `lines` make: cut where another branches off, their ends joined where they lie on one another, with what each lies too
-- near to. A line: { kind, way, gauge, owner, track, points ({ at, lean }), closed (it goes round: its last point is its first), stops ({ id, name,
-- from, to, sides, floor }), joins ({ start, finish }: whose side that end may branch off: an owner's id; true: any track's; nil: none's), hand (nil:
-- the right) }. A piece: { id, kind, way, hand, gauge, width, owner, track, points, far (how far along each is), length, nexts, befores, stops, with },
-- as the attributes above have it.
function TrainPaths.join(lines: { any }): { any }
	local cuts: { { number } } = {}
	for i, L in lines do
		L.far = measured(L.points)
		cuts[i] = {}
	end
	-- where one's end lies on another's side, that one is cut
	for _, L in lines do
		for _, e in if L.closed then {} else ENDS do
			local whose = L.joins and L.joins[e]
			local p, way = endOf(L, e)
			local best: any, at, least = nil, 0, NEAR
			for k, H in if whose then lines else {} do
				if H ~= L and (whose == true or whose == H.owner) then
					local s, off, look = nearestOn(H, p)
					if off < least and math.abs(look:Dot(way)) > SAME and (H.closed or (s > LEAST and s < H.far[#H.far] - LEAST)) then
						best, at, least = k, s, off
					end
				end
			end
			if best then
				table.insert(cuts[best], at)
			end
		end
	end
	local pieces: { any } = {}
	for i, L in lines do
		breathe()
		local total, marks = L.far[#L.far], cuts[i]
		table.sort(marks)
		for k = #marks, 2, -1 do
			if marks[k] - marks[k - 1] < 2 then
				table.remove(marks, k) -- (two that branch off at one place)
			end
		end
		local parts: { any } = {}
		if L.closed and #marks > 0 then
			for k, s in marks do
				table.insert(parts, { s, marks[k + 1] or marks[1] + total })
			end
		else
			local from = 0
			for _, s in marks do
				table.insert(parts, { from, s })
				from = s
			end
			table.insert(parts, { from, total })
		end
		for _, part in parts do
			local points = between(L, part[1], math.min(part[2], total))
			if part[2] > total + 0.05 then
				-- (on past where the loop's points begin)
				table.move(between(L, 0, part[2] - total), 2, #points + #L.points, #points + 1, points)
			end
			local piece: any = {
				id = #pieces + 1, kind = L.kind, way = L.way, hand = L.hand or 1, gauge = L.gauge, width = L.gauge * (if L.kind == "Tram" then TRAM else TRAIN), owner = L.owner,
				track = L.track, points = points, nexts = {}, befores = {}, stops = {}, with = {}, line = i, from = part[1], to = part[2],
			}
			piece.far = measured(points)
			piece.length = piece.far[#points]
			table.insert(pieces, piece)
		end
		-- (each platform on the piece that has most of it)
		for _, stop in L.stops or {} do
			local best: any, most, first, last = nil, 0, 0, 0
			for _, piece in pieces do
				for _, lap in if piece.line == i then (if L.closed then { -total, 0, total } else { 0 }) else {} do
					local a, b = math.max(stop.from + lap, piece.from), math.min(stop.to + lap, piece.to)
					if b - a > most + 0.01 then
						best, most, first, last = piece, b - a, a - piece.from, b - piece.from
					end
				end
			end
			if best then
				table.insert(best.stops, { id = stop.id, name = stop.name, from = first, to = last, sides = stop.sides, floor = stop.floor })
			end
		end
	end

	-- the ends that lie on one another: from each on into those that lead the other way there
	local ends: { any } = {}
	for _, piece in pieces do
		for _, e in ENDS do
			local p, way = endOf(piece, e)
			table.insert(ends, { piece = piece, e = e, p = p, way = way })
		end
	end
	local function leads(a: any, b: any): boolean
		return (a.p - b.p).Magnitude < NEAR and a.way:Dot(b.way) < -SAME
	end
	local joined: { [any]: { any } } = {}
	for _, a in ends do
		for _, b in ends do
			if a ~= b and leads(a, b) then
				table.insert(if a.e == "start" then a.piece.befores else a.piece.nexts, { id = b.piece.id, ["end"] = b.e })
				joined[a.piece] = joined[a.piece] or {}
				table.insert(joined[a.piece], { a = a, b = b })
			end
		end
	end

	-- where one on another piece would be too near: looked for every two studs along each, among the others' points by the squares they're in
	local SQUARE = 16
	local squares: { [number]: { any } } = {}
	local function key(x: number, z: number): number
		return math.floor(x / SQUARE) * 1048576 + math.floor(z / SQUARE)
	end
	for _, piece in pieces do
		breathe()
		piece.spots = {}
		local n = math.max(math.ceil(piece.length / 2), 1)
		local i = 2
		for k = 0, n do
			local s = piece.length * k / n
			while i < #piece.points and piece.far[i] < s do
				i += 1
			end
			local a, b = piece.points[i - 1].at, piece.points[i].at
			local p = a:Lerp(b, math.clamp((s - piece.far[i - 1]) / math.max(piece.far[i] - piece.far[i - 1], 1e-9), 0, 1))
			local spot = { piece = piece, s = s, p = p }
			table.insert(piece.spots, spot)
			local square = key(p.X, p.Z)
			squares[square] = squares[square] or {}
			table.insert(squares[square], spot)
		end
	end
	-- (just the one going on into the other there)
	local function goesOn(a: any, b: any): boolean
		for _, j in joined[a.piece] or {} do
			if j.b.piece == b.piece then
				local before = if j.a.e == "start" then a.s else a.piece.length - a.s
				local after = if j.b.e == "start" then b.s else b.piece.length - b.s
				if before + after < BESIDE then
					return true
				end
			end
		end
		return false
	end
	for _, piece in pieces do
		breathe()
		local open: { [any]: any } = {}
		for _, spot in piece.spots do
			local seen: { [any]: any } = {}
			local reach = piece.width + ROOM + 4
			for x = -1, 1 do
				for z = -1, 1 do
					for _, other in squares[key(spot.p.X + x * SQUARE, spot.p.Z + z * SQUARE)] or {} do
						local d = other.p - spot.p
						if other.piece ~= piece and math.abs(d.Y) < HIGH and flat(d).Magnitude < math.min((piece.width + other.piece.width) / 2 + ROOM, reach)
							and not goesOn(spot, other) then
							local own = seen[other.piece] or { other.s, other.s }
							own[1], own[2] = math.min(own[1], other.s), math.max(own[2], other.s)
							seen[other.piece] = own
						end
					end
				end
			end
			for other, own in seen do
				local last = open[other]
				if last and spot.s - last.to < 6 then
					last.to, last.first, last.last = spot.s, math.min(last.first, own[1]), math.max(last.last, own[2])
				else
					last = { id = other.id, from = spot.s, to = spot.s, first = own[1], last = own[2] }
					open[other] = last
					table.insert(piece.with, last)
				end
			end
		end
	end
	return pieces
end

--------------------------------------------------------------------------------
-- The tracks there are
--------------------------------------------------------------------------------

-- How a platform lies by tracks at `centers` (out to the right of their path), its edge x0 off that path: which of them it's by, and on which side.
local function by(centers: { number }, x0: number): (number, string)
	local best, least = 1, math.huge
	for j, c in centers do
		if math.abs(x0 - c) < least then
			best, least = j, math.abs(x0 - c)
		end
	end
	return best, if x0 > centers[best] then "Right" else "Left"
end
-- Adds a platform to a track's stops; one there on the other side already is one with it: both doors.
local function addStop(stops: { any }, stop: any)
	for _, own in stops do
		if own.id == stop.id then
			own.sides = if own.sides == stop.sides then own.sides else "Both"
			return
		end
	end
	table.insert(stops, stop)
end

-- Every track of the railways and tram lines in the place, whole, as join takes them; and how many of each: { tracks, trams, off (kept free of trains) }.
local function linesThere(): ({ any }, any)
	local lines: { any }, count = {}, { tracks = 0, trams = 0, off = 0 }
	-- (as everything's built there: W.track gives a track's context, W.way a tram line's tracks)
	local W = StopSites.world()
	local tracks = W.tracks()
	local platforms: { [string]: { any } } = {}
	for _, rec in AddOns.stored("stop") do
		local find = if rec.name == "Station" then StopSites.station elseif rec.name == "Tram Stop" then StopSites.tram else nil
		breathe()
		local ok, plan = false, nil :: any
		if find then
			ok, plan = pcall(find, W, rec)
		end
		if ok and plan then
			platforms[rec.host] = platforms[rec.host] or {}
			table.insert(platforms[rec.host], { rec = rec, plan = plan })
		end
	end
	local ids = {}
	for id in tracks do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local rec = tracks[id]
		if rec.traffic and rec.traffic.off then
			count.off += 1
			continue
		end
		local T = W.track(id)
		if not T then
			continue
		end
		count.tracks += 1
		local L, hp = T.L, T.hp
		local n = #L.centers
		local hand = Trackside.hand(rec.settings)
		for j, c in L.centers do
			local points, beside = {}, Rails.lineAt(T.pd, c + 1)
			for v, p in Rails.lineAt(T.pd, c) do
				-- (where it's banked the rails lean, too: their tops are to the side of where they stand)
				local lean, r = (T.pd.bank and T.pd.bank[v]) or 0, flat(beside[v] - p).Unit
				points[v] = { at = p + Vector3.new(-lean * r.X, 1, -lean * r.Z).Unit * L.top, lean = lean }
			end
			if T.pd.closed then
				table.insert(points, points[1])
			end
			local line: any = {
				kind = "Rail", way = if n == 1 then 0 elseif (j > n / 2) == (hand > 0) then 1 else -1, hand = hand, gauge = L.gauge, owner = id, track = j,
				points = points, closed = T.pd.closed, stops = {}, joins = {},
			}
			line.far = measured(points)
			for e, link in rec.links or {} do
				line.joins[e] = if type(link) == "table" and link.at == "side" then link.id else nil
			end
			-- (a platform's from and to along the track's path, along this track itself)
			local function here(s: number): number
				local p, sg = hp.point(if hp.closed then s % hp.total else s)
				return (nearestOn(line, p + sg.r * c + Vector3.new(0, L.top, 0)))
			end
			for _, one in platforms[id] or {} do
				local set, plan = one.rec.settings, one.plan
				for _, p in plan.platforms do
					for _, x in if p.between then { p.x0, p.x1 } else { p.x0 } do
						local k, side = by(L.centers, x)
						if k == j then
							local from, to = here(plan.s0), here(plan.s1)
							to += if to < from then line.far[#line.far] else 0
							addStop(line.stops, {
								id = one.rec.id, name = StopSites.get(set, "StationName"), from = from, to = to, sides = side, floor = StopSites.get(set, "StationHeight"),
							})
						end
					end
				end
			end
			table.insert(lines, line)
		end
	end

	ids = {}
	for id in W.lines do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local rec = W.lines[id]
		local ok, way = pcall(W.way, rec)
		if not ok or not way then
			continue
		end
		count.trams += 1
		local gauge = math.max(tonumber(StopSites.get(rec.settings, "TramGauge")) or 5, 1)
		for i, t in way.tracks do
			-- (as high as the road lies there, looked at every few studs; only the points it takes to follow that)
			local list: { any } = {}
			for k, p in t.pts do
				local a = t.pts[k - 1]
				local n = if a then math.max(math.ceil(flat(p - a).Magnitude / STEP), 1) else 1
				for m = 1, n do
					local q = if a then a:Lerp(p, m / n) else p
					local new = Vector3.new(q.X, (W.G.at(q, q.Y) or q.Y) + RAIL, q.Z)
					local b, last = list[#list - 1], list[#list]
					if b and last and m > 1 then
						local v = new - b.at
						local f = (last.at - b.at):Dot(v) / math.max(v:Dot(v), 1e-9)
						if (b.at + v * f - last.at).Magnitude < CLOSE then
							table.remove(list)
						end
					end
					table.insert(list, { at = new, lean = 0 })
				end
			end
			local line: any = {
				kind = "Tram", way = if #way.tracks == 1 then 0 else t.way, gauge = gauge, owner = id, track = i, points = list,
				closed = #list > 3 and (list[1].at - list[#list].at).Magnitude < 0.1, stops = {}, joins = {},
			}
			line.far = measured(list)
			for _, one in platforms[id] or {} do
				local set = one.rec.settings
				for _, p in one.plan.platforms do
					-- (the track its middle is by: its floor's line runs along that, or a model of your own stands beside it)
					local middle = if p.line then p.line[math.ceil(#p.line / 2)] else p.frame.Position
					local best, off = 1, math.huge
					for k, other in way.tracks do
						for _, q in other.pts do
							local d = flat(q - middle).Magnitude
							best, off = if d < off then k else best, math.min(off, d)
						end
					end
					if best == i then
						local s = (nearestOn(line, middle))
						local half = one.plan.long / 2
						addStop(line.stops, {
							id = one.rec.id, name = StopSites.get(set, "TramStopName"), from = math.max(s - half, 0), to = math.min(s + half, line.far[#line.far]),
							sides = if p.x0 > 0 then "Right" else "Left", floor = StopSites.get(set, "TramStopHeight"),
						})
					end
				end
			end
			table.insert(lines, line)
		end
	end
	return lines, count
end

--------------------------------------------------------------------------------
-- In the place
--------------------------------------------------------------------------------

local function rounded(n: number): number
	return math.round(n * 100) / 100
end

-- Puts pieces (see join) in the place, in the folder there is or a new one: those that would come out the same stay. Returns the folder. No undo step
-- of its own: whoever calls it records one.
function TrainPaths.lay(pieces: { any }): any
	local folder = TrainPaths.found()
	local new = folder == nil
	if new then
		folder = Instance.new("Folder")
		folder.Name = NAME
		folder:SetAttribute(MARK, 1)
	end
	local old = {}
	for _, d in folder:GetChildren() do
		old[d:GetAttribute("Id") or d] = d
	end
	for _, piece in pieces do
		breathe()
		local points = table.create(#piece.points)
		for i, p in piece.points do
			points[i] = string.format("%.2f,%.2f,%.2f,%.4f", p.at.X, p.at.Y, p.at.Z, p.lean)
		end
		local stops, with = {}, {}
		for i, s in piece.stops do
			stops[i] = { id = s.id, name = s.name, from = rounded(s.from), to = rounded(s.to), sides = s.sides, floor = s.floor }
		end
		for i, w in piece.with do
			with[i] = { id = w.id, from = rounded(w.from), to = rounded(w.to), first = rounded(w.first), last = rounded(w.last) }
		end
		local own: any = old[piece.id]
		old[piece.id] = nil
		if not own then
			own = Instance.new("Configuration")
			own.Name = "Track" .. piece.id
		end
		for name, value in {
			Id = piece.id, Kind = piece.kind, Way = piece.way, Hand = piece.hand, Gauge = piece.gauge, Width = rounded(piece.width), Owner = piece.owner or "", Track = piece.track or 1,
			Points = table.concat(points, ";"), Next = HttpService:JSONEncode(piece.nexts), Before = HttpService:JSONEncode(piece.befores),
			Stops = HttpService:JSONEncode(stops), With = HttpService:JSONEncode(with),
		} :: { [string]: any } do
			if own:GetAttribute(name) ~= value then
				own:SetAttribute(name, value)
			end
		end
		if own.Parent ~= folder then
			own.Parent = folder
		end
	end
	for _, d in old do
		d.Parent = nil
	end
	if new then
		folder.Parent = workspace
	end
	-- (and the lines trains run on them, for the script: see TrainLines, which is made of this)
	require(script.Parent.TrainLines).keep(TrainPaths.read() or pieces)
	return folder
end

-- The pieces in the place, as they were laid (see join); nil: there are none.
function TrainPaths.read(): { any }?
	local folder = TrainPaths.found()
	if not folder then
		return nil
	end
	local pieces: { any } = {}
	for _, d in folder:GetChildren() do
		local id, text = d:GetAttribute("Id"), d:GetAttribute("Points")
		if type(id) ~= "number" or type(text) ~= "string" then
			continue
		end
		local function list(name: string): { any }
			local ok, own = pcall(HttpService.JSONDecode, HttpService, d:GetAttribute(name))
			return if ok and type(own) == "table" then own else {}
		end
		local points = {}
		for x, y, z, lean in string.gmatch(text, "([^,;]+),([^,;]+),([^,;]+),([^,;]+)") do
			table.insert(points, { at = Vector3.new(tonumber(x) or 0, tonumber(y) or 0, tonumber(z) or 0), lean = tonumber(lean) or 0 })
		end
		if #points > 1 then
			local far = measured(points)
			table.insert(pieces, {
				id = id, kind = d:GetAttribute("Kind"), way = d:GetAttribute("Way") or 0, hand = d:GetAttribute("Hand") or 1, gauge = d:GetAttribute("Gauge") or 5,
				width = d:GetAttribute("Width") or 10.5, owner = d:GetAttribute("Owner"), track = d:GetAttribute("Track"), points = points, far = far,
				length = far[#far], nexts = list("Next"), befores = list("Before"), stops = list("Stops"), with = list("With"),
			})
		end
	end
	table.sort(pieces, function(a: any, b: any): boolean
		return a.id < b.id
	end)
	return pieces
end

-- The point of a piece nearest to q: how far along it, and how far off. And where it is s studs along, and which way it goes on there.
function TrainPaths.nearest(piece: any, q: any): (number, number)
	local s, off = nearestOn(piece, q)
	return s, off
end
function TrainPaths.spot(piece: any, s: number): (any, any)
	local a, b = pointAt(piece, math.max(s - 0.5, 0)).at, pointAt(piece, math.min(s + 0.5, piece.length)).at
	return pointAt(piece, s).at, flat(b - a).Unit
end

-- The pieces of all the tracks there are, and how many railways and tram lines those are, how long in all, and how many stops they have.
function TrainPaths.pieces(): ({ any }, any)
	local lines, count = linesThere()
	local pieces = TrainPaths.join(lines)
	count.pieces, count.length, count.stops = #pieces, 0, 0
	for _, piece in pieces do
		count.length += piece.length
		count.stops += #piece.stops
	end
	return pieces, count
end

-- Lays the paths of all the tracks there are, inside whoever's recording. Returns how many there are of what (see pieces). An error where there's no
-- track.
function TrainPaths.make(): any
	local pieces, count = TrainPaths.pieces()
	if #pieces == 0 and count.off > 0 then
		error("Every track here is kept free of AI trains: select some and press Let AI Trains Back On Selected Tracks.", 0)
	elseif #pieces == 0 then
		error("There's no track for trains yet: build a railway or a tram line first (on the Build page, set Build to Railway or Tram Line).", 0)
	end
	TrainPaths.lay(pieces)
	return count
end

-- After a build, inside its recording: the paths there are, laid again on the tracks as they now are, and the lines made by hand along those. None
-- there: nothing happens. Returns why they couldn't be, if they couldn't.
function TrainPaths.follow(): string?
	local Lines = require(script.Parent.TrainLines) :: any
	local laid = TrainPaths.found() ~= nil
	if not laid and #Lines.stored() == 0 then
		return nil
	end
	local ok, pieces = pcall(TrainPaths.pieces)
	if not ok then
		return tostring(pieces)
	end
	if laid then
		TrainPaths.lay(pieces)
	end
	Lines.follow(pieces)
	return nil
end

-- Takes them away; whether there were any.
function TrainPaths.remove(): boolean
	local folder = TrainPaths.found()
	if folder then
		folder.Parent = nil
	end
	return folder ~= nil
end

return TrainPaths
