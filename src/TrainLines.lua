--[[
	TrainLines: Lines for AI trains (AI Trains tab): those they find by themselves on all the tracks there are (network: the setting Whole Network), and
	those made by clicking their stops in order (New Line: click, finish), a station or a tram stop of this plugin's or any place on a track, shown in the
	viewport meanwhile, and kept as a Configuration each in Workspace > TrainLines, where the script that runs the trains finds them: attributes Trains
	(how many), and, each only where it has one of its own, Model, Cars, Speed, Dwell (seconds at a stop), Closed; and Stops (JSON: in order, each { id }
	of a station or tram stop, or { x, y, z, on }: a place on a track, on: the id of the railway or tram line that's of). One whose last stop is its first
	goes round; any other goes there and back. Which track is where, and what goes on from it: see TrainPaths. follow has them go by the tracks as those
	are built again. And whether trains run on a track at all (keepOff): a track's own setting.

	Nothing in a game looks for lines: the script runs those found here, as they're kept with the paths (keep; see settle for what of them). The whole
	network's: TrainPaths' attribute Lines; one made by hand: its own attribute Way. Both JSON: { name, kind, loop, legs = { { piece's id, way, from, to (along
	it, only where that's not all of it) } }, stops = { { which leg, how far along its piece, the station's id ("": a place) } }, turns = { { which leg it
	turns at the end of, how far before that its front stands at the most, how far before that it's clear of others, whether it turns at its stop there } },
	jumps = { which leg ends where a tram fades over }, free = { { from, to } (round it: where trains can wait and are in nobody's way) } }.

	A line as it's found here: { name, kind ("Tram" where any of it is a tram line's: only trams run on it; else "Rail"), loop (it goes round), legs ({
	piece (see TrainPaths.join), way (1: on along its points, -1: back), fades (a tram fades in there from the track beside it, as its line ends), short (only
	from a to b along it: a train changes ends there, right past a switch) }: once round, or there and back), length (of all of those), stops ({ id, name, at (how far along the legs its middle is), side ("Left", "Right", "Both", for
	who looks the way it goes) }), against (how many studs of it run against a track's way: only where no other way leads back) }. Whose side of a passing
	loop is whose goes by the tracks' Hand.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local PlacedPoints = require(script.Parent.PlacedPoints)
local PluginRef = require(script.Parent.PluginRef)
local RoadData = require(script.Parent.RoadData)
local TrainModels = require(script.Parent.TrainModels)
local TrainPaths = require(script.Parent.TrainPaths)

local S = Config.S
local HttpService = RoadData.HttpService
local breathe = Config.breathe

-- (count: how many have been made since the plugin loaded, for the tutorial)
local TrainLines: any = { count = 0 }

local MARK, FOLDER = Config.TRAINS.MARKS.LINES, "TrainLines"
-- how near to a track a click has to be; how far a place on a track goes with it as that's built elsewhere, and onto another; how near one another the
-- ends of a tram line's two tracks are, or of tracks side by side
local NEAR, WITH_IT, ONTO, BESIDE = 9, 80, 12, 45
-- how much longer than it is it seems to change ends, to fade over to the other track, to go against a track's way (for each stud of it; on a track that
-- ends there one has to), by the other side of a passing loop, and along again where one has been (for each stud)
local TURN, FADE, WRONG, SIDE, AGAIN = 300, 100, 20, 500, 0.25
-- how far apart trains keep on tracks with one way, besides their length, how much longer than one a place to wait has to be, and how far before the end of
-- the track they stop (as in TrainScript)
local APART, ROOM, BUFFER = 100, 10, 3
local CAR = 50 -- (about how long a car is, with what's between it and the next)
local USUAL, SHORT = 98, 14 -- (how long a train is, where nothing says so; and the shortest: a tram of one car)

--------------------------------------------------------------------------------
-- The tracks as trains go along them
--------------------------------------------------------------------------------

-- Where a piece ends for who goes along it `way`.
local function endAt(piece: any, way: number): any
	return piece.points[if way > 0 then #piece.points else 1].at
end

-- Has each piece know what it leads on into: on[way]: { { piece, way, fades } }; stub: it ends somewhere; side: which way those go that keep to it as
-- the one side of a passing loop. Returns them.
local function graph(pieces: { any }): { any }
	local by: { [number]: any } = {}
	for _, p in pieces do
		by[p.id] = p
	end
	for _, p in pieces do
		p.on, p.side = {}, nil
		for way, list in { [1] = p.nexts, [-1] = p.befores } do
			p.on[way] = {}
			for _, to in list do
				if by[to.id] then
					table.insert(p.on[way], { piece = by[to.id], way = if to["end"] == "start" then 1 else -1 })
				end
			end
		end
	end
	for _, p in pieces do
		p.stub = p.kind ~= "Tram" and (#p.on[1] == 0 or #p.on[-1] == 0)
		-- (where a tram line on two tracks ends, its trams go on on the other one)
		if p.kind == "Tram" and p.way ~= 0 and #p.on[p.way] == 0 then
			local best: any, least = nil, BESIDE
			for _, q in pieces do
				if q.owner == p.owner and q.way == -p.way and #q.on[-q.way] == 0 then
					local off = (endAt(q, -q.way) - endAt(p, p.way)).Magnitude
					best, least = if off < least then q else best, math.min(off, least)
				end
			end
			if best then
				table.insert(p.on[p.way], { piece = best, way = best.way, fades = true })
			end
		end
	end
	-- (two that part at one switch and meet at another)
	local function meet(a: { any }, b: { any }): boolean
		for _, x in a do
			for _, y in b do
				if x.piece == y.piece and x.way == y.way then
					return true
				end
			end
		end
		return false
	end
	for _, p in pieces do
		for _, to in if p.way == 0 then p.on[1] else {} do
			for _, back in to.piece.on[-to.way] do
				local q, way = back.piece, -back.way
				if q ~= p and q.way == 0 and not q.side and not p.side and meet(p.on[-1], q.on[-way]) then
					local look = endAt(p, 1) - endAt(p, -1)
					local v = TrainPaths.spot(q, q.length / 2) - TrainPaths.spot(p, p.length / 2)
					if (v.Z * look.X - v.X * look.Z > 0) == (p.hand > 0) then
						q.side, p.side = way, -1
					else
						p.side, q.side = 1, -way
					end
				end
			end
		end
	end
	return pieces
end

-- What it takes to go all along a piece that way. how: { strict (never against its way), again (those it has been on), owners (whose tracks to keep to) }.
local function price(p: any, way: number, how: any): number
	local c = p.length
	if p.way ~= 0 and p.way ~= way then
		c += if how.strict then math.huge elseif p.stub then p.length else WRONG * p.length + 1000
	elseif p.side and p.side ~= way then
		c += SIDE + 2 * p.length
	end
	if how.again and how.again[p] then
		c += AGAIN * p.length
	end
	if how.owners and not how.owners[p.owner] then
		c += 300 + p.length / 2
	end
	return c
end

-- The best ways on from the end of a piece, gone along `way`: { [1] = { [piece] = one }, [-1] = ... }, one: { piece, way, cost (up to where that piece
-- begins), from (the one before; nil: it comes right after), fades }. how: see price, and turns (it may change ends where the track does).
local function search(piece: any, way: number, how: any): any
	local best: any, heap: { any } = { [1] = {}, [-1] = {} }, {}
	local function reach(cost: number, p: any, w: number, from: any, fades: boolean?)
		local own = best[w][p]
		if own and own.cost <= cost then
			return
		end
		own = { piece = p, way = w, cost = cost, from = from, fades = fades }
		best[w][p] = own
		-- (a heap: the nearest first)
		local i = #heap + 1
		while i > 1 and heap[i // 2].cost > cost do
			heap[i] = heap[i // 2]
			i //= 2
		end
		heap[i] = own
	end
	local function leave(cost: number, p: any, w: number, from: any)
		for _, to in p.on[w] do
			reach(cost + (if to.fades then FADE else 0), to.piece, to.way, from, to.fades)
		end
		if how.turns and #p.on[w] == 0 then
			reach(cost + TURN, p, -w, from)
		end
	end
	leave(0, piece, way, nil)
	while #heap > 0 do
		local top, last = heap[1], table.remove(heap) :: any
		if #heap > 0 then
			local i = 1
			while 2 * i <= #heap do
				local down = if 2 * i < #heap and heap[2 * i + 1].cost < heap[2 * i].cost then 2 * i + 1 else 2 * i
				if heap[down].cost >= last.cost then
					break
				end
				heap[i] = heap[down]
				i = down
			end
			heap[i] = last
		end
		if best[top.way][top.piece] == top then
			local c = top.cost + price(top.piece, top.way, how)
			if c < math.huge then
				leave(c, top.piece, top.way, top)
			end
		end
	end
	return best
end
-- The legs up to and with `one` (see search), after `first` (optional: legs before those).
local function legsTo(one: any, first: { any }?): { any }
	local back = {}
	while one do
		table.insert(back, { piece = one.piece, way = one.way, fades = one.fades })
		one = one.from
	end
	local legs = table.clone(first or {})
	for i = #back, 1, -1 do
		table.insert(legs, back[i])
	end
	return legs
end

-- How long legs are, and how much of that's against a track's way: all of it, and what's so though the track goes on there.
local function measure(legs: { any }): (number, number, number)
	local long, against, wrong = 0, 0, 0
	for _, leg in legs do
		local p = leg.piece
		local far = if leg.short then math.abs(leg.b - leg.a) else p.length
		long += far
		if p.way ~= 0 and p.way ~= leg.way then
			against += far
			wrong += if p.stub or leg.short then 0 else far
		end
	end
	return long, against, wrong
end

local OTHER = { Left = "Right", Right = "Left", Both = "Both" }
-- The line along legs (see above), without a name.
local function lineOf(legs: { any }, loop: boolean): any
	local long, against = measure(legs)
	local line: any = { kind = "Rail", loop = loop, legs = legs, length = long, against = against, stops = {} }
	local before = 0
	for _, leg in legs do
		local p = leg.piece
		local here = {}
		for _, stop in if leg.short then {} else p.stops do
			local s = (stop.from + stop.to) / 2
			table.insert(here, {
				id = stop.id, name = stop.name, at = before + (if leg.way > 0 then s else p.length - s), side = if leg.way > 0 then stop.sides else OTHER[stop.sides],
			})
		end
		table.sort(here, function(a: any, b: any): boolean
			return a.at < b.at
		end)
		table.move(here, 1, #here, #line.stops + 1, line.stops)
		line.kind = if p.kind == "Tram" then "Tram" else line.kind
		before += if leg.short then math.abs(leg.b - leg.a) else p.length
	end
	return line
end

--------------------------------------------------------------------------------
-- The whole network
--------------------------------------------------------------------------------

-- The ways round there are in `part` that keep to every track's way: legs each, the shortest through each piece. Looked for on what's left once all that
-- leads nowhere by the tracks' ways, or that nothing leads to, is taken away.
local function roundsIn(part: { any }): { any }
	local left: any, gone = { [1] = {}, [-1] = {} }, 0
	for _, p in part do
		for _, way in { 1, -1 } do
			left[way][p] = p.way == 0 or p.way == way or nil
		end
	end
	repeat
		gone = 0
		local led: any = { [1] = {}, [-1] = {} }
		for _, p in part do
			for _, way in { 1, -1 } do
				for _, to in if left[way][p] then p.on[way] else {} do
					led[to.way][to.piece] = true
				end
			end
		end
		for _, p in part do
			for _, way in { 1, -1 } do
				local goes = false
				for _, to in if left[way][p] then p.on[way] else {} do
					goes = goes or left[to.way][to.piece] ~= nil
				end
				if left[way][p] and not (goes and led[way][p]) then
					left[way][p] = nil
					gone += 1
				end
			end
		end
	until gone == 0
	local rounds = {}
	for _, p in part do
		breathe()
		for _, way in { 1, -1 } do
			local one = if left[way][p] then search(p, way, { strict = true })[way][p] else nil
			if one then
				table.insert(rounds, legsTo(one))
			end
		end
	end
	return rounds
end

-- The lines that serve `part`, tracks that hang together, added to `lines`: round where a way leads round by the tracks' ways; else, and for what's left,
-- from one end to another and back, the two furthest apart first, till every station and every end has been on one.
local function serve(part: { any }, lines: { any })
	local on: { [any]: boolean }, served: { [any]: boolean }, first = {}, {}, #lines
	local function add(legs: { any }, loop: boolean)
		for _, leg in legs do
			on[leg.piece] = true
			for _, stop in leg.piece.stops do
				served[stop.id] = true
			end
		end
		table.insert(lines, lineOf(legs, loop))
	end
	-- (how many stations are on those that are on no line yet)
	local function new(legs: { any }): number
		local seen, n = {}, 0
		for _, leg in legs do
			for _, stop in leg.piece.stops do
				if not served[stop.id] and not seen[stop.id] then
					seen[stop.id] = true
					n += 1
				end
			end
		end
		return n
	end

	-- round: the one with the most stations, then the longest; and more where they go past another station, or mostly on other tracks
	local rounds = roundsIn(part)
	while true do
		local best: any, most = nil, 0
		for _, legs in rounds do
			local long, fresh, stations = measure(legs), 0, new(legs)
			for _, leg in legs do
				fresh += if on[leg.piece] then 0 else leg.piece.length
			end
			local score = stations * 1e6 + long
			if (#lines == first or stations > 0 or fresh > long / 2) and score > most then
				best, most = legs, score
			end
		end
		if not best then
			break
		end
		add(best, true)
	end

	-- from end to end. An end: { piece, way (the way one goes that comes to it), tree (the ways from there) }
	local ends: { any } = {}
	for _, p in part do
		for _, way in { 1, -1 } do
			if #p.on[way] == 0 then
				table.insert(ends, { piece = p, way = way, tree = search(p, -way, {}) })
			end
		end
	end
	-- (from end a to where one comes to the end of a piece, gone along `way`)
	local function from(a: any, piece: any, way: number, tree: any?): { any }?
		local start = { piece = a.piece, way = -a.way }
		if piece == a.piece and way == -a.way then
			return { start }
		end
		local one = (tree or a.tree)[way][piece]
		return if one then legsTo(one, { start }) else nil
	end
	-- (there, and back from end b to end a: by the other side of a loop, if that's as good)
	local function andBack(out: { any }, a: any, b: any): { any }?
		local been = {}
		for _, leg in out do
			been[leg.piece] = true
		end
		local back = from(b, a.piece, a.way, search(b.piece, -b.way, { again = been }))
		if not back then
			return nil
		end
		local legs = table.clone(out)
		table.move(back, 1, #back, #legs + 1, legs)
		return legs
	end
	-- (one of several tracks side by side that ends beside one a line comes to, past the switch over to that one, say: it isn't worth a train that has to
	-- go against the others' way)
	local function spared(e: any): boolean
		if e.piece.way == 0 or new({ e }) > 0 then
			return false
		end
		for _, other in ends do
			if other.piece ~= e.piece and other.piece.owner == e.piece.owner and on[other.piece]
				and (endAt(other.piece, other.way) - endAt(e.piece, e.way)).Magnitude < BESIDE then
				return true
			end
		end
		return false
	end
	-- (a line between two ends, one of them on none yet; through (optional): past a station that's on none, { piece, way, tree }. Whether there's one)
	local function pairUp(through: any?): boolean
		breathe()
		local best: any, most = nil, 0
		for i, a in ends do
			for j = i + 1, #ends do
				local b = ends[j]
				local out: any, back = nil, from(b, a.piece, a.way)
				if through then
					local up, after = from(a, through.piece, through.way), through.tree[b.way][b.piece]
					out = if up and b.piece == through.piece and b.way == through.way then up elseif up and after then legsTo(after, up) else nil
				else
					out = from(a, b.piece, b.way)
				end
				if out and back then
					local long, _, wrong = measure(out)
					local _, _, more = measure(back)
					local fresh = if through then 1 else 0
					for _, e in if a.piece == b.piece then { a } else { a, b } do
						fresh += if on[e.piece] or (wrong + more > 0 and #lines > first and spared(e)) then 0 else 1
					end
					local score = (if wrong + more > 0 then 0 else 1e9) + fresh * 1e7 + long
					if fresh > 0 and score > most then
						best, most = { out = out, a = a, b = b }, score
					end
				end
			end
		end
		local legs = if best then andBack(best.out, best.a, best.b) else nil
		if legs then
			add(legs, false)
		end
		return legs ~= nil
	end
	-- (an end whose track joins a line that goes round: out onto that, once round the way its trains go, and back. It changes ends right past the switch, so that no
	-- more than that bit is gone along against them: before its round where it comes onto it against their way, else after that)
	local function aside(e: any): { any }?
		local best: any, least = nil, math.huge
		for i = first + 1, #lines do
			for k, leg in if lines[i].loop then lines[i].legs else {} do
				for _, way in { 1, -1 } do
					local one = e.tree[way][leg.piece]
					if one and one.cost < least then
						best, least = { round = lines[i].legs, k = k, one = one }, one.cost
					end
				end
			end
		end
		if not best then
			return nil
		end
		local round, k = best.round, best.k
		local p, way, goes = best.one.piece, best.one.way, round[k].way
		local back = search(p, if way == goes then -goes else goes, {})[e.way][e.piece]
		if not back then
			return nil
		end
		local legs = legsTo(best.one, { { piece = e.piece, way = -e.way } })
		-- (how much of that track it takes to turn: what's too near the one it comes from, and its own length)
		local near, shortest = 0, math.huge
		for _, w in p.with do
			local a, b = if way > 0 then w.from else p.length - w.to, if way > 0 then w.to else p.length - w.from
			near = if a < 1 then math.max(near, b) else near
		end
		for _, list in { round, legs } do
			for _, leg in list do
				for _, stop in leg.piece.stops do
					shortest = math.min(shortest, stop.to - stop.from)
				end
			end
		end
		local far = near + 12 + (if S.TrainCars > 0 then S.TrainCars * CAR elseif shortest < math.huge then shortest else 3 * CAR)
		local function turn()
			local a = if way > 0 then 0 else p.length
			local short = far < p.length - 1
			table.insert(legs, { piece = p, way = way, a = if short then a else nil, b = if short then a + way * far else nil, short = short or nil })
			table.insert(legs, { piece = p, way = -way, a = if short then a + way * far else nil, b = if short then a else nil, short = short or nil })
		end
		if way ~= goes then
			table.remove(legs)
			turn()
		end
		for i = 1, #round - 1 do
			local before, leg, after = round[(k + i - 2) % #round + 1], round[(k + i - 1) % #round + 1], round[(k + i) % #round + 1]
			-- (by the other side of a passing loop, where nobody goes yet, if it has all the platforms this one has)
			local q, w = leg.piece, leg.way
			for _, to in before.piece.on[before.way] do
				local other = to.piece
				local fits = other ~= leg.piece and not on[other] and (other.way == 0 or other.way == to.way) and #other.on[to.way] == 1
					and other.on[to.way][1].piece == after.piece and other.on[to.way][1].way == after.way
				for _, stop in if fits then leg.piece.stops else {} do
					local has = false
					for _, its in other.stops do
						has = has or its.id == stop.id
					end
					fits = fits and has
				end
				if fits then
					q, w = other, to.way
				end
			end
			table.insert(legs, { piece = q, way = w, fades = leg.fades })
		end
		if way ~= goes then
			table.insert(legs, { piece = p, way = goes })
		else
			turn()
		end
		return legsTo(back, legs)
	end
	for _, e in if #lines > first then ends else {} do
		local legs = if on[e.piece] or spared(e) then nil else aside(e)
		if legs then
			add(legs, false)
		end
	end
	repeat until not pairUp()
	-- (from an end with no other to go to, or a station: as far as one gets, best past stations that are on no line)
	local function farthest(a: any)
		breathe()
		local best: any, most = nil, -1
		for way, list in a.tree do
			for piece in list do
				local legs = from(a, piece, way) :: any
				local long, _, wrong = measure(legs)
				local score = (if wrong > 0 then 0 else 1e9) + new(legs) * 1e6 + long + piece.id / 1e4
				if piece ~= a.piece and score > most then
					best, most = { out = legs, b = { piece = piece, way = way } }, score
				end
			end
		end
		add((if best then andBack(best.out, a, best.b) else nil) or { { piece = a.piece, way = -a.way }, { piece = a.piece, way = a.way } }, false)
	end
	for _, e in ends do
		if not on[e.piece] and not (#lines > first and spared(e)) then
			farthest(e)
		end
	end
	for _, p in part do
		for _, stop in p.stops do
			if not served[stop.id] then
				local way = if p.way ~= 0 then p.way else 1
				if not (pairUp({ piece = p, way = way, tree = search(p, way, {}) }) or pairUp({ piece = p, way = -way, tree = search(p, -way, {}) })) then
					farthest({ piece = p, way = way, tree = search(p, -way, {}) })
				end
			end
		end
	end
end

-- The tracks trains can run on now: as the paths in the place have them, or, without those, as they're built.
local function tracksThere(): { any }
	local pieces = TrainPaths.read()
	if not pieces or #pieces == 0 then
		pieces = (TrainPaths.pieces())
	end
	if #pieces == 0 then
		error("There's no track for trains: build a railway or a tram line first (on the Build page, set Build to Railway or Tram Line).", 0)
	end
	return graph(pieces)
end

-- Works out what the script has to know of lines that run at once (see at the top), in each: round (how long it is once round), legs' begin and done (how far
-- round), turns ({ leg, at, last (where its front stands at the most), clear (from where on it's in nobody's way), stop, open (the track goes on there) }), jumps ({ leg, at }), free. All
-- of them together, as where a train can wait depends on where the others go. pieces: all there are.
local function settle(lines: { any }, pieces: { any })
	local by: { [number]: any }, used: { [any]: any } = {}, {}
	for _, p in pieces do
		by[p.id] = p
	end
	for _, line in lines do
		local at = 0
		for _, leg in line.legs do
			local p = leg.piece
			leg.a, leg.b = leg.a or (if leg.way > 0 then 0 else p.length), leg.b or (if leg.way > 0 then p.length else 0)
			leg.begin, leg.done = at, at + math.abs(leg.b - leg.a)
			at = leg.done
			used[p] = used[p] or { [1] = {}, [-1] = {} }
			table.insert(used[p][leg.way], { from = math.min(leg.a, leg.b), to = math.max(leg.a, leg.b) })
		end
		line.round = at
	end
	-- (where another track in use comes too near one a leg is on, and, with `ways`, where trains go along that the other way, too: { from, to } round the line)
	local function cuts(leg: any, ways: boolean?): { any }
		local list = {}
		local function cut(from: number, to: number)
			local a, b = leg.begin + (from - leg.a) * leg.way, leg.begin + (to - leg.a) * leg.way
			a, b = math.max(math.min(a, b), leg.begin), math.min(math.max(a, b), leg.done)
			if b > a then
				table.insert(list, { a, b })
			end
		end
		for _, w in leg.piece.with do
			if used[by[w.id]] then
				cut(w.from - 1, w.to + 1)
			end
		end
		for _, other in if ways then used[leg.piece][-leg.way] else {} do
			cut(other.from - BUFFER, other.to + BUFFER) -- (who turns there stands right at its end)
		end
		table.sort(list, function(a: any, b: any): boolean
			return a[1] < b[1]
		end)
		return list
	end
	for _, line in lines do
		local legs = line.legs
		local n = #legs
		line.turns, line.jumps, line.free = {}, {}, {}
		for i, leg in legs do
			local after, last = legs[i % n + 1], line.free[#line.free]
			local start, list = leg.begin, cuts(leg, true)
			table.insert(list, { leg.done, leg.done })
			for _, cut in list do
				if cut[1] > start + 0.5 then
					if last and start - last[2] < 0.5 and not leg.fades then
						last[2] = cut[1]
					else
						last = { start, cut[1] }
						table.insert(line.free, last)
					end
				end
				start = math.max(start, cut[2])
			end
			if after.fades then
				table.insert(line.jumps, { leg = i, at = leg.done })
			elseif n > 1 and after.piece == leg.piece and after.way == -leg.way then
				-- (its front as near to the end as it can be, clear of what's there; all of it on track it goes back along, clear of others too)
				local k, m = i, i % n + 1
				local clear = leg.begin
				local at = leg.done - (if #leg.piece.on[leg.way] == 0 then BUFFER else 1)
				local near = cuts(leg)
				for c = #near, 1, -1 do
					at = if near[c][2] > at - 0.5 then math.min(at, near[c][1]) else at
				end
				while true do
					for _, cut in cuts(legs[k]) do
						clear = if cut[1] < at then math.max(clear, cut[2]) else clear
					end
					local before, beyond = legs[(k - 2) % n + 1], legs[m % n + 1]
					if clear > legs[k].begin or k == 1 or before.piece ~= beyond.piece or before.way ~= -beyond.way or beyond.fades then
						break
					end
					k, m = k - 1, m % n + 1
					clear = legs[k].begin
				end
				table.insert(line.turns, { leg = i, at = leg.done, last = at, clear = clear, stop = leg.halts == true, open = #leg.piece.on[leg.way] > 0 })
			end
		end
		local free = line.free
		if line.loop and #free > 1 and free[1][1] < 0.5 and free[#free][2] > line.round - 0.5 and not legs[1].fades then
			free[#free][2] = free[1][2] + line.round
			table.remove(free, 1)
		end
	end
end

-- Where trains `long` studs long can wait on a line (see settle), { from, to } round it each: where it turns, and wherever it's in nobody's way (a passing loop's
-- sides, tracks side by side), as many as fit there; none if there's no room to turn. (As RunRules has it.)
local function placesOn(line: any, long: number): { any }
	local places = {}
	for _, turn in line.turns do
		if turn.last - long < turn.clear then
			return {}
		end
		table.insert(places, { from = turn.last - long, to = turn.last, open = turn.open })
	end
	for _, one in line.free do
		local size = one[2] - one[1]
		for _, jump in line.jumps do
			size -= if math.abs(jump.at - one[2]) < 0.5 then BUFFER else 0
		end
		local n = if line.loop and #line.free == 1 and size > line.round - 1 then math.floor(size / (long + APART))
			else math.max(math.floor((size + APART) / (long + APART)), if size >= long + ROOM then 1 else 0)
		for i = 1, n do
			local to = one[1] + size - (n - i) * size / n
			table.insert(places, { from = to - long, to = to })
		end
	end
	return places
end
-- How many trains `long` studs long there's room for on a line if it has its tracks for itself: one fewer than it has places. (Where one turns in the middle of a
-- track it's in others' way: that's no place to stay.)
function TrainLines.room(line: any, long: number): number
	local places, open = placesOn(line, long), 0
	for _, place in places do
		open += if place.open then 1 else 0
	end
	return if #places < 2 then 0 else math.max(#places - 1 - open, 1)
end

-- How many trains, `long` studs long each, trams `tram` (nil: USUAL), each of some lines gets (settled together, pieces: all there are) if there are to be as many as
-- there's room for: those that share track fill that together, one fewer in all than they have places that aren't the same track; one more for each in turn.
-- (As RunLines and RunRules have it.)
local function shared(lines: { any }, long: number?, tram: number?, pieces: { any }): { number }
	local function longOf(line: any): number
		return (if line.kind == "Tram" then tram else long) or USUAL
	end
	local by: { [number]: any } = {}
	for _, p in pieces do
		by[p.id] = p
	end
	-- (what of which pieces lies from `from` to `to` round a line)
	local function trackOn(line: any, from: number, to: number): { any }
		local list = {}
		for lap = -1, 1 do
			local off = lap * line.round
			for _, leg in line.legs do
				local a, b = math.max(from, leg.begin + off) - off, math.min(to, leg.done + off) - off
				if b - a > 0.01 then
					local s0, s1 = leg.a + (a - leg.begin) * leg.way, leg.a + (b - leg.begin) * leg.way
					table.insert(list, { piece = leg.piece, from = math.min(s0, s1), to = math.max(s0, s1) })
				end
			end
		end
		return list
	end
	local function meet(some: { any }, others: { any }): boolean
		for _, a in some do
			for _, b in others do
				if a.piece == b.piece and a.from < b.to and b.from < a.to then
					return true
				end
				for _, w in a.piece.with do
					if by[w.id] == b.piece and a.from < w.to and w.from < a.to and b.from < w.last and w.first < b.to then
						return true
					end
				end
			end
		end
		return false
	end
	local all: { any }, group: { number }, most: { number }, out: { number } = {}, {}, {}, {}
	for i, line in lines do
		all[i], group[i], out[i] = trackOn(line, 0, line.round), i, 0
		for k = 1, i - 1 do
			if group[k] ~= group[i] and meet(all[i], all[k]) then
				local old = group[i]
				for n = 1, i do
					group[n] = if group[n] == old then group[k] else group[n]
				end
			end
		end
	end
	local places: { [number]: { any } } = {}
	for i, line in lines do
		local g = group[i]
		places[g] = places[g] or {}
		for _, place in placesOn(line, longOf(line)) do
			local track, new = trackOn(line, place.from, place.to), true
			for _, other in places[g] do
				new = new and (other.line == i or not meet(track, other.track))
			end
			if new then
				table.insert(places[g], { line = i, track = track, open = place.open })
			end
		end
		most[g] = -1
		for _, place in places[g] do
			most[g] += if place.open then 0 else 1
		end
		most[g] = if #places[g] < 2 then 0 else math.max(most[g], 1)
	end
	local more = true
	while more do
		more = false
		for i, line in lines do
			if out[i] < TrainLines.room(line, longOf(line)) and most[group[i]] > 0 then
				out[i] += 1
				most[group[i]] -= 1
				more = true
			end
		end
	end
	return out
end

-- The lines trains find by themselves on pieces (nil: on all the tracks there are), named Line 1, Line 2 and so on; and what there's to say of them ("":
-- nothing).
function TrainLines.network(pieces: { any }?): ({ any }, string)
	local all = if pieces then graph(pieces) else tracksThere()
	local lines, seen = {}, {}
	for _, p in all do
		if not seen[p] then
			local part, i = { p }, 1
			seen[p] = true
			while i <= #part do
				for _, list in part[i].on do
					for _, to in list do
						if not seen[to.piece] then
							seen[to.piece] = true
							table.insert(part, to.piece)
						end
					end
				end
				i += 1
			end
			table.sort(part, function(a: any, b: any): boolean
				return a.id < b.id
			end)
			serve(part, lines)
		end
	end
	settle(lines, all)
	-- (one that stops nowhere the others don't is left out if there's room for more trains without it, as it goes both ways where those would wait: on a ring
	-- with a branch the branch's, or the ring's where the branch has a station)
	local function total(list: { any }): number
		local count = 0
		for _, line in list do
			count += TrainLines.room(line, USUAL)
		end
		return count
	end
	for k = #lines, 1, -1 do
		local rest, stops: { [any]: boolean }, tracks: { [any]: boolean } = table.clone(lines), {}, {}
		local line = table.remove(rest, k) :: any
		for _, other in rest do
			for _, stop in other.stops do
				stops[stop.id] = true
			end
			for _, leg in other.legs do
				tracks[leg.piece] = true
			end
		end
		local needed = #rest == 0
		for _, stop in line.stops do
			needed = needed or not stops[stop.id]
		end
		if not needed then
			local before, none = total(lines), TrainLines.room(line, SHORT) == 0
			for _, leg in line.legs do
				none = none and tracks[leg.piece] == true
			end
			settle(rest, all)
			local after = total(rest)
			if after > before or (none and after == before) then
				lines = rest
			else
				settle(lines, all)
			end
		end
	end
	local alone = 0
	for i, line in lines do
		line.name = "Line " .. i
		alone += if line.kind == "Rail" and line.against > 0.45 * line.length then 1 else 0
	end
	return lines, if alone > 1 then "Tracks side by side that nothing joins have a line each, a train going to and fro on it: a crossover at each end makes "
		.. "them one, out on one track and back on the other." else ""
end

local function rounded(n: number): number
	return math.round(n * 100) / 100
end
-- What's kept of a line for the script (see at the top).
local function kept(line: any): any
	local legs, halts, turns, jumps, free = {}, {}, {}, {}, {}
	for i, leg in line.legs do
		local p = leg.piece
		local all = math.abs(math.abs(leg.b - leg.a) - p.length) < 0.05
		legs[i] = if all then { p.id, leg.way } else { p.id, leg.way, rounded(leg.a), rounded(leg.b) }
		for _, stop in if line.halts or leg.short then {} else p.stops do
			table.insert(halts, { i, rounded((stop.from + stop.to) / 2), stop.id })
		end
	end
	for _, turn in line.turns do
		table.insert(turns, { turn.leg, rounded(turn.at - turn.last), rounded(turn.at - turn.clear), turn.stop })
	end
	for _, jump in line.jumps do
		table.insert(jumps, jump.leg)
	end
	for _, one in line.free do
		table.insert(free, { rounded(one[1]), rounded(one[2]) })
	end
	return {
		name = line.name, kind = line.kind, loop = line.loop, legs = legs, stops = line.halts or halts, turns = turns, jumps = jumps, free = free,
	}
end

--------------------------------------------------------------------------------
-- Lines through stops, in their order
--------------------------------------------------------------------------------

-- What a kept stop is called: "the station 'Harbor'"; "": a place.
local function calledOf(one: any, recs: any): string
	local rec = if one.id ~= nil then recs[one.id] else nil
	if not rec then
		return if one.id ~= nil then "a station" else ""
	end
	local name = rec.settings[if rec.name == "Tram Stop" then "TramStopName" else "StationName"]
	return "the " .. string.lower(rec.name) .. (if type(name) == "string" and name ~= "" then " '" .. name .. "'" else "")
end
-- Where a train may stand for a kept stop: { { piece, s, more (how much less good that is) } }; none: it's gone, or no track goes past it.
local function spotsOf(pieces: { any }, one: any): { any }
	local list: { any } = {}
	if one.id ~= nil then
		for _, p in pieces do
			for _, stop in p.stops do
				if stop.id == one.id then
					table.insert(list, { piece = p, s = (stop.from + stop.to) / 2, more = 0 })
				end
			end
		end
		return list
	end
	local at, best, least = Vector3.new(one.x, one.y, one.z), nil :: any, NEAR
	for _, p in pieces do
		local s, off = TrainPaths.nearest(p, at)
		if off < least then
			best, least = { piece = p, s = s, more = 0 }, off
		end
	end
	if best then
		table.insert(list, best)
		-- (a railway's other tracks beside it do as well: the way back is on those)
		for _, p in if best.piece.way ~= 0 then pieces else {} do
			if p.owner == best.piece.owner and p.track ~= best.piece.track then
				local s, off = TrainPaths.nearest(p, at)
				if off < 100 and s > 0.1 and s < p.length - 0.1 then
					table.insert(list, { piece = p, s = s, more = 500 })
				end
			end
		end
	end
	return list
end

-- The way through the stops kept in `list`: { spots ({ at, look }: where a train stands at each), ways (lists of points: from each to the next, and the
-- last one back to the first, and on from there to the track it set off on), names, long (how long all that is), round (its last stop is its first), against
-- (how much of it goes against a track's way), line (as the whole network's, for settle; halts: where it stops, as kept) }.
-- An error that names the first stop that's gone, or that no way leads to.
local function plan(list: { any }, pieces: { any }): any
	local recs = AddOns.stored("stop")
	-- (each stop, gone past one way or the other, on each track it's by)
	local names: { string }, states: { any } = {}, {}
	for i, one in list do
		names[i], states[i] = calledOf(one, recs), {}
		for _, spot in spotsOf(pieces, one) do
			for _, way in { 1, -1 } do
				table.insert(states[i], { piece = spot.piece, s = spot.s, way = way, more = spot.more })
			end
		end
		if #states[i] == 0 then
			error(string.format("Stop %d%s isn't there any more, or no track trains run on goes past it now. Press New Line and click the stops again.", i,
				if names[i] ~= "" then " (" .. names[i] .. ")" else ""), 0)
		end
	end
	local n = #list
	local round = n > 2 and list[1].id == list[n].id and (list[1].id ~= nil or (list[1].x == list[n].x and list[1].z == list[n].z))

	-- from one to another: what it takes, the legs, and its points. owners (optional): see price
	local trees: { [any]: any } = {}
	local function treeOf(a: any, owners: any?): any
		if owners then
			return search(a.piece, a.way, { turns = true, owners = owners })
		end
		trees[a.piece] = trees[a.piece] or {}
		trees[a.piece][a.way] = trees[a.piece][a.way] or search(a.piece, a.way, { turns = true })
		return trees[a.piece][a.way]
	end
	local function straight(a: any, b: any): boolean
		return a.piece == b.piece and a.way == b.way and (b.s - a.s) * a.way > 0.5
	end
	local function rate(a: any): number
		return price(a.piece, a.way, {}) / a.piece.length
	end
	local function drive(a: any, b: any, tree: any): number
		if straight(a, b) then
			return (b.s - a.s) * a.way * rate(a)
		end
		local one = tree[b.way][b.piece]
		return if one then (if a.way > 0 then a.piece.length - a.s else a.s) * rate(a) + one.cost + (if b.way > 0 then b.s else b.piece.length - b.s) * rate(b)
			else math.huge
	end
	-- (what it takes from where it's back at the first stop to where it set off from that, if that was on another track; and which way it goes on there)
	local function closing(home: any, first: any): (number, any)
		local low: number, from: any = math.huge, nil
		if home.piece == first.piece then
			return 0, nil
		end
		for _, start in { home, { piece = home.piece, s = home.s, way = -home.way } } do
			local c = drive(start, first, treeOf(start)) + (if start == home then 0 else TURN)
			if c < low then
				low, from = c, start
			end
		end
		return low, from
	end
	-- (what a train goes along from one to another: { piece, way, a, b (from and to along it) } each, added to `legs`; those it goes on along are one)
	local legs: { any }, halts: { any } = {}, {}
	local function go(a: any, b: any, tree: any)
		local list = {}
		if straight(a, b) then
			table.insert(list, { piece = a.piece, way = a.way, a = a.s, b = b.s })
		else
			table.insert(list, { piece = a.piece, way = a.way, a = a.s, b = if a.way > 0 then a.piece.length else 0 })
			for _, leg in legsTo(tree[b.way][b.piece]) do
				local p = leg.piece
				table.insert(list, { piece = p, way = leg.way, a = if leg.way > 0 then 0 else p.length, b = if leg.way > 0 then p.length else 0, fades = leg.fades })
			end
			list[#list].b = b.s
		end
		for _, leg in list do
			local last = legs[#legs]
			if last and last.piece == leg.piece and last.way == leg.way and math.abs(last.b - leg.a) < 0.01 then
				last.b = leg.b
			else
				table.insert(legs, leg)
			end
		end
	end
	local function halt(state: any, id: any)
		table.insert(halts, { #legs, rounded(state.s), id or "" })
	end
	local ways: { any }, long, against = {}, 0, 0
	local function draw(a: any, b: any, tree: any)
		local points: { any } = {}
		local function along(p: any, s0: number, s1: number, way: number)
			table.insert(points, (TrainPaths.spot(p, s0)))
			for i = if way > 0 then 1 else #p.points, if way > 0 then #p.points else 1, way do
				if (p.far[i] - s0) * way > 0.05 and (s1 - p.far[i]) * way > 0.05 then
					table.insert(points, p.points[i].at)
				end
			end
			table.insert(points, (TrainPaths.spot(p, s1)))
			long += math.abs(s1 - s0)
			against += if p.way ~= 0 and p.way ~= way then math.abs(s1 - s0) else 0
		end
		if straight(a, b) then
			along(a.piece, a.s, b.s, a.way)
		else
			along(a.piece, a.s, if a.way > 0 then a.piece.length else 0, a.way)
			local legs = legsTo(tree[b.way][b.piece])
			for i, leg in legs do
				local from = if leg.way > 0 then 0 else leg.piece.length
				along(leg.piece, from, if i == #legs then b.s else leg.piece.length - from, leg.way)
			end
		end
		table.insert(ways, points)
	end

	-- the best of all ways through them in their order, from each way to start: chain: how it stands at each
	local best: any, least = nil, math.huge
	for _, start in states[1] do
		local far: { [any]: number }, before: { any } = { [start] = start.more + (if start.piece.way == -start.way then 1000 else 0) }, {}
		for i = 2, n do
			local now: { [any]: number } = {}
			before[i] = {}
			for _, b in if round and i == n then { start } else states[i] do
				local low = math.huge
				for a, cost in far do
					local c = cost + drive(a, b, treeOf(a)) + b.more
					if c < low then
						low, before[i][b] = c, a
					end
				end
				if low < math.huge then
					now[b] = low
				end
			end
			far = now
		end
		for last, cost in far do
			local chain = { last }
			for i = n, 2, -1 do
				table.insert(chain, 1, before[i][chain[1]])
			end
			local new: any = { chain = chain }
			if not round and n > 1 then
				-- (back, by the tracks of those it came along: from where it stands, its ends changed, or by where it can turn past there)
				local owners = { [chain[1].piece.owner] = true }
				for i = 2, n do
					for _, leg in if straight(chain[i - 1], chain[i]) then {} else legsTo(treeOf(chain[i - 1])[chain[i].way][chain[i].piece]) do
						owners[leg.piece.owner] = true
					end
				end
				local low = math.huge
				for _, away in { last, { piece = last.piece, s = last.s, way = -last.way } } do
					local tree = treeOf(away, owners)
					for _, home in states[1] do
						local c = drive(away, home, tree) + home.more + (if away == last then 0 else TURN) + closing(home, chain[1])
						if c < low then
							low, new.away, new.home, new.tree = c, away, home, tree
						end
					end
				end
				cost += low
			end
			if cost < least then
				best, least = new, cost
			end
		end
	end
	if not best then
		for i = 2, n do
			local leads = false
			for _, a in states[i - 1] do
				for _, b in states[i] do
					leads = leads or drive(a, b, treeOf(a)) < math.huge
				end
			end
			if not leads then
				error(string.format("No way leads from stop %d to stop %d%s: their tracks aren't joined, or trains would have to change ends where the track goes on. "
					.. "Join them by a switch, or leave that stop out.", i - 1, i, if names[i] ~= "" then " (" .. names[i] .. ")" else ""), 0)
			end
		end
		error(if round then "No way leads round to the first stop again. Leave it out at the end: trains go back the way they came then."
			else "No way leads through these stops in this order.", 0)
	end
	local spots = {}
	for i, state in best.chain do
		if i > 1 then
			draw(best.chain[i - 1], state, treeOf(best.chain[i - 1]))
			go(best.chain[i - 1], state, treeOf(best.chain[i - 1]))
			halt(state, list[i].id)
		end
		if not (round and i == n) then
			local at, look = TrainPaths.spot(state.piece, state.s)
			table.insert(spots, { at = at, look = look * state.way })
		end
	end
	if best.home then
		draw(best.away, best.home, best.tree)
		-- (back, past the stops between: on whichever of their tracks that is)
		local first = #legs + (if best.away == best.chain[n] then 0 else 1)
		go(best.away, best.home, best.tree)
		for i = n - 1, 2, -1 do
			for k = first, #legs do
				local leg, there = legs[k], nil :: any
				for _, state in states[i] do
					local on = (state.s - leg.a) * leg.way
					if state.piece == leg.piece and state.way == leg.way and on > 0.5 and (leg.b - state.s) * leg.way > 0.5 then
						there = state
					end
				end
				if there then
					table.insert(halts, { k, rounded(there.s), list[i].id or "" })
					break
				end
			end
		end
		halt(best.home, list[1].id)
		local _, from = closing(best.home, best.chain[1])
		if from then
			draw(from, best.chain[1], treeOf(from))
			go(from, best.chain[1], treeOf(from))
		end
	end
	-- (where it changes ends at a stop the train stands past that by half its length: it has the track there up to the next switch)
	local count = #legs
	for i, leg in legs do
		local after = legs[i % count + 1]
		if after ~= leg and after.piece == leg.piece and after.way == -leg.way and math.abs(leg.b - after.a) < 0.01 then
			local e = if leg.way > 0 then leg.piece.length else 0
			leg.halts = math.abs(e - leg.b) > 0.5
			leg.b, after.a = e, e
		end
	end
	local line: any = { loop = round, legs = legs, halts = halts, kind = "Rail" }
	if round and count > 1 and legs[1].piece == legs[count].piece and legs[1].way == legs[count].way and math.abs(legs[count].b - legs[1].a) < 0.01 then
		-- (round, and on past where it began)
		legs[count].b = legs[1].b
		for _, one in halts do
			one[1] = if one[1] == 1 then count - 1 else one[1] - 1
		end
		table.remove(legs, 1)
	end
	for _, leg in legs do
		line.kind = if leg.piece.kind == "Tram" then "Tram" else line.kind
	end
	return { spots = spots, ways = ways, names = names, long = long, round = round, against = against, line = line }
end

-- What was clicked, as a stop that can be kept: a station or tram stop, or the place on the track there.
local function clicked(pieces: { any }, hit: any): any
	-- (a copy of a stop that has no id of its own yet can't be told from the other by it: it's kept by where it is)
	local function own(rec: any): boolean
		return rec ~= nil and rec.model:GetAttribute(RoadData.ID_ATTR) == rec.id
	end
	local rec = AddOns.selected({ hit.Instance }, "stop")[1]
	if rec and rec.name == "Bus Stop" then
		error("That's a bus stop: trains can't stop there. Click a station, a tram stop, or a track.", 0)
	elseif own(rec) then
		if #spotsOf(pieces, { id = rec.id }) == 0 then
			error(string.format("No track AI trains run on goes past that %s.", string.lower(rec.name)), 0)
		end
		return { id = rec.id }
	end
	local best: any, at, least = nil, 0, if rec then BESIDE else NEAR
	for _, p in pieces do
		local s, off = TrainPaths.nearest(p, hit.Position)
		if off < least then
			best, at, least = p, s, off
		end
	end
	if not best then
		error("Click a station, a tram stop, or a track. (Tracks AI trains are kept off don't count.)", 0)
	end
	for _, stop in best.stops do
		if at > stop.from and at < stop.to and own(AddOns.stored("stop")[stop.id]) then
			return { id = stop.id }
		end
	end
	local p = TrainPaths.spot(best, at)
	return { x = math.round(p.X * 100) / 100, y = math.round(p.Y * 100) / 100, z = math.round(p.Z * 100) / 100, on = best.owner }
end

--------------------------------------------------------------------------------
-- What's shown of them in the viewport
--------------------------------------------------------------------------------

local COLORS = {
	Color3.fromRGB(0, 200, 255), Color3.fromRGB(255, 90, 90), Color3.fromRGB(90, 220, 110), Color3.fromRGB(255, 200, 40), Color3.fromRGB(200, 120, 255),
	Color3.fromRGB(255, 140, 200),
}
local BACK_COLOR, STOP_COLOR = Color3.fromRGB(120, 150, 170), Color3.fromRGB(255, 140, 0)
-- which of a digit's seven strokes each has (see Routes): across the top, the middle and the bottom; down on the left and on the right
local DIGITS = {
	["0"] = "tblmrn", ["1"] = "rn", ["2"] = "tcbrm", ["3"] = "tcbrn", ["4"] = "clrn", ["5"] = "tcbln", ["6"] = "tcblmn", ["7"] = "trn", ["8"] = "tcblmrn",
	["9"] = "tcblrn",
}
local STROKES: { [string]: any } = {
	t = { 0, -2, true }, c = { 0, 0, true }, b = { 0, 2, true }, l = { -1, -1 }, m = { -1, 1 }, r = { 1, -1 }, n = { 1, 1 },
}

-- The marks there now, in CoreGui: in no place's files or undo steps, and seen through everything. isOpen: the tab is, and shows the lines there are.
local marks: any, isOpen, hiddenNow = nil, false, false
local function unmark()
	if marks then
		marks:Destroy()
		marks = nil
	end
end
-- Hides them, whatever they are, or shows them again: the panel has been closed, or opened.
function TrainLines.hide(hidden: boolean)
	hiddenNow = hidden
	if marks then
		marks.Parent = if hidden then nil else game:GetService("CoreGui")
	end
end

-- Shows lines: each { ways (lists of points), spots ({ at, look, text }: its stops, a ball each, text (digits) lying before it), color, back (the number of
-- the way that's the way back: that and any after it are in another color) }.
local function mark(list: { any })
	unmark()
	local folder = Instance.new("Folder")
	folder.Name = "RoadBuilderTrainMarks"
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
	for n, line in list do
		-- (lines on one track lie side by side)
		local aside = if #list > 1 then (n - 1) % 5 - 2 else 0
		for i, points in line.ways do
			-- (in no more pieces than Studio can show well)
			local each = math.max(#points // 250, 1)
			for k = 1, #points - 1, each do
				local a, b = points[k] + up, points[math.min(k + each, #points)] + up
				if (b - a).Magnitude > 0.05 then
					show("BoxHandleAdornment", if line.back and i >= line.back then BACK_COLOR else line.color, CFrame.lookAt((a + b) / 2, b) * CFrame.new(aside, 0, 0), 1).Size =
						Vector3.new(0.8, 0.2, (b - a).Magnitude + 0.4)
				end
			end
		end
		for _, s in line.spots do
			show("SphereHandleAdornment", if line.back then STOP_COLOR else line.color, CFrame.new(s.at + up), 2).Radius = 1.6
			-- (its number, past the ball, as those going there would read it)
			local text = s.text or ""
			local frame = CFrame.lookAt(s.at + up * 1.2 + s.look * 8, s.at + up * 1.2 + s.look * 9)
			for k = 1, #text do
				for stroke in string.gmatch(DIGITS[string.sub(text, k, k)] or "", "%a") do
					local at = STROKES[stroke]
					local x = (k - (#text + 1) / 2) * 6.2
					show("BoxHandleAdornment", Color3.new(1, 1, 1), frame * CFrame.new(x + at[1] * 2, 0, at[2] * 2), 3).Size =
						if at[3] then Vector3.new(4.9, 0.2, 0.9) else Vector3.new(0.9, 0.2, 4.9)
				end
			end
		end
	end
	folder.Parent = if hiddenNow then nil else game:GetService("CoreGui")
	marks = folder
end
-- (one line alone, its stops numbered: see plan)
local function markOne(P: any)
	for i, s in P.spots do
		s.text = tostring(i)
	end
	mark({ { ways = P.ways, spots = P.spots, color = COLORS[1], back = #P.spots } })
end
if PluginRef.plugin then
	PluginRef.plugin.Unloading:Connect(unmark)
end

--------------------------------------------------------------------------------
-- Making one
--------------------------------------------------------------------------------

-- The stops clicked so far, as they're kept; and the tracks as they were read for them.
local stops: { any } = {}
local known: any = nil

local function counted(n: number, one: string): string
	return string.format("%d %s%s", n, one, if n == 1 then "" else "s")
end
local function same(a: any, b: any): boolean
	if a.id ~= nil or b.id ~= nil then
		return a.id == b.id
	end
	return Vector3.new(a.x - b.x, a.y - b.y, a.z - b.z).Magnitude < 10
end
local function goesRound(list: { any }): boolean
	return #list > 2 and same(list[1], list[#list])
end

-- Adds what was clicked in the viewport (hit: a RaycastResult) to the line being made, as its next stop; the first one again: it goes round.
function TrainLines.click(ui: any, hit: any)
	known = known or tracksThere()
	local one = clicked(known, hit)
	local n = #stops
	if goesRound(stops) then
		error("This line goes round already, as it's back at its first stop: press Finish Line.", 0)
	elseif n > 0 and same(stops[n], one) then
		error("That's the stop you've just clicked: click where trains go next.", 0)
	end
	local list = table.clone(stops)
	table.insert(list, if n > 1 and same(stops[1], one) then table.clone(stops[1]) else one)
	local P = plan(list, known)
	stops = list
	markOne(P)
	if P.round then
		ui.setStatus(string.format("Back at the first stop: a line round %s. Press Finish Line.", counted(n, "stop")))
	else
		ui.setStatus(string.format("Stop %d: %s. %s", n + 1, if P.names[n + 1] ~= "" then P.names[n + 1] else "a place on the track",
			if n == 0 then "Click the next one, in the order trains come to them." else "Click the next stop (the first one again: the line goes round), or press "
				.. "Finish Line."))
	end
end

-- How many stops have been clicked for it so far.
function TrainLines.making(): number
	return #stops
end

-- (none is being made any more: what's shown is the lines there are, while the tab's open)
local function rest()
	stops, known = {}, nil
	unmark()
	if isOpen then
		TrainLines.open(true)
	end
end
local function finished(ui: any)
	rest()
	if ui.placing and ui.placing() and ui.setPlacing then
		ui.setPlacing(nil)
	end
end

-- Lets go of it.
function TrainLines.cancel(ui: any)
	local n = #stops
	rest()
	if n > 0 then
		ui.setStatus(string.format("Dropped the line you were making (%s).", counted(n, "stop")))
	end
end

--------------------------------------------------------------------------------
-- Those there are
--------------------------------------------------------------------------------

-- The lines' folder; if there's none, nil, or a new one (make).
function TrainLines.folder(make: boolean?): any
	for _, d in workspace:GetChildren() do
		if d:GetAttribute(MARK) ~= nil then
			return d
		end
	end
	if not make then
		return nil
	end
	local made: any = Instance.new("Folder")
	made.Name = FOLDER
	made:SetAttribute(MARK, 1)
	made.Parent = workspace
	return made
end

-- The lines made by hand, by their names (Line 2 before Line 10): { name, inst, stops }.
function TrainLines.stored(): { any }
	local list, keys = {}, {}
	local folder = TrainLines.folder()
	for _, d in if folder then folder:GetChildren() else {} do
		local ok, own = pcall(HttpService.JSONDecode, HttpService, d:GetAttribute("Stops"))
		if ok and type(own) == "table" then
			table.insert(list, { name = d.Name, inst = d, stops = own })
			keys[d.Name] = string.gsub(string.lower(d.Name), "%d+", function(n: string): string
				return string.rep("0", 12 - #n) .. n
			end)
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		return if keys[a.name] ~= keys[b.name] then keys[a.name] < keys[b.name] else a.name < b.name
	end)
	return list
end
function TrainLines.names(): { string }
	local list = {}
	for _, line in TrainLines.stored() do
		if not table.find(list, line.name) then
			table.insert(list, line.name)
		end
	end
	return list
end
local function lineNamed(name: any): any
	for _, line in TrainLines.stored() do
		if line.name == name then
			return line
		end
	end
	return nil
end
-- The one of that name; an error if there's none.
local function theLine(name: any): any
	return lineNamed(name) or error(if #TrainLines.stored() == 0 then "There are no lines yet: press New Line and click its stops."
		else "Pick one of the lines in the list first.", 0)
end

-- What the panel asks for, checked: { name, and the attributes it gives a line (nil: as the tab has it) }.
local function wanted(): any
	local model: any = string.match(S.TrainLineModel, "^%s*(.-)%s*$") or ""
	if model ~= "" then
		local names, own = TrainModels.names(S), nil :: string?
		for _, list in { Config.TRAINS.MODELS, Config.TRAINS.TRAMS } do
			for _, name in list do
				if not table.find(names, name) then
					table.insert(names, name)
				end
			end
		end
		for _, name in names do
			own = if string.lower(name) == string.lower(model) then name else own
		end
		if not own then
			error(string.format("There's no train named '%s' (there are: %s). Leave Its Train empty for the usual one.", model, table.concat(names, ", ")), 0)
		end
		model = own
	end
	local function number(key: string, whole: boolean): number?
		local range = Config.TRAINS.RANGES[key]
		local v = math.clamp(tonumber(S[key]) or 0, range[1], range[2])
		v = if whole then math.round(v) else v
		return if v > 0 then v else nil
	end
	return {
		name = string.match(S.TrainLineName, "^%s*(.-)%s*$") or "", Trains = number("TrainLineTrains", true), Model = if model ~= "" then model else nil,
		Cars = number("TrainLineCars", true), Speed = number("TrainLineSpeed", false), Dwell = number("TrainLineDwell", false),
	}
end
local function write(inst: any, want: any)
	for _, name in { "Trains", "Model", "Cars", "Speed", "Dwell" } do
		if inst:GetAttribute(name) ~= want[name] then
			inst:SetAttribute(name, want[name])
		end
	end
end
-- What there's to say of the way a line goes (P: see plan).
local function howLong(P: any): string
	return string.format(if P.round then "%d studs round" else "%d studs there and back", math.round(P.long))
end
local function againstNote(P: any): string
	return if P and P.against > 0.3 * P.long then " Part of it goes against its track's way, as nothing leads over to the other track there: a crossover at each end "
		.. "cures that." else ""
end

-- Keeps the line that's been clicked, with the panel's settings; one undo step.
function TrainLines.finish(ui: any)
	local list = stops
	if #list < 2 then
		error(if #list == 0 then "Click the line's stops first: press New Line, then click its stations, or places on the track, in order."
			else "A line needs at least two stops: click another one.", 0)
	end
	local P = plan(list, tracksThere())
	local want = wanted()
	if want.name ~= "" and lineNamed(want.name) then
		error(string.format("There's a line named '%s' already: type another Line Name, or delete that one first. The stops you've clicked are still there.",
			want.name), 0)
	end
	local n = 1
	while want.name == "" do
		want.name = if lineNamed("Line " .. n) then "" else "Line " .. n
		n += 1
	end
	ui.record("Make Train Line", function()
		local line = Instance.new("Configuration")
		line.Name = want.name
		write(line, want)
		line:SetAttribute("Stops", HttpService:JSONEncode(list))
		line.Parent = TrainLines.folder(true)
		TrainLines.keep(tracksThere(), true)
	end)
	TrainLines.count += 1
	finished(ui)
	ui.setStatus(string.format("Made the line '%s': %s, %s, %s on it. %s%s", want.name, counted(if P.round then #list - 1 else #list, "stop"), howLong(P),
		counted(want.Trains, "train"), if S.TrainRun ~= "Lines You Made" then "Set Where They Run to Lines You Made, then press Run Trains."
			else "Press Run Trains, then Play.", againstNote(P)))
end

-- Gives the line of that name the panel's settings, and the stops clicked since New Line was pressed, if there are any; one undo step.
function TrainLines.change(ui: any, name: string)
	local line = theLine(name)
	local want, list, P = wanted(), if #stops > 0 then stops else nil, nil :: any
	if list and #list < 2 then
		error("A line needs at least two stops: click another one, or stop making a new line to leave this one's as they are.", 0)
	elseif list then
		P = plan(list, tracksThere())
	end
	local to = if want.name == "" then name else want.name
	if to ~= name and lineNamed(to) then
		error(string.format("There's another line named '%s' already: type another Line Name.", to), 0)
	end
	ui.record("Change Train Line", function()
		if to ~= name then
			line.inst.Name = to
		end
		write(line.inst, want)
		if list then
			line.inst:SetAttribute("Stops", HttpService:JSONEncode(list))
			TrainLines.keep(tracksThere(), true)
		end
	end)
	if list then
		finished(ui)
	elseif isOpen then
		TrainLines.open(true)
	end
	ui.setStatus(string.format("Changed the line '%s'%s: %s, %s, %s at each stop%s.%s", name, if to ~= name then " (it's '" .. to .. "' now)" else "",
		counted(want.Trains, "train"), want.Model or "the usual train", if want.Dwell then string.format("%g seconds", want.Dwell) else "as long as usual",
		if P then ", with the stops you've clicked, " .. howLong(P) else "", againstNote(P)))
end

-- Takes the line of that name away; one undo step.
function TrainLines.remove(ui: any, name: string)
	local line = theLine(name)
	ui.record("Delete Train Line", function()
		local folder = line.inst.Parent
		line.inst.Parent = nil
		if folder and #folder:GetChildren() == 0 then
			folder.Parent = nil
		elseif #TrainLines.stored() > 0 then
			pcall(function()
				TrainLines.keep(tracksThere(), true)
			end)
		end
	end)
	if #stops == 0 then
		rest()
	end
	ui.setStatus(string.format("Deleted the line '%s'. (Ctrl+Z brings it back.)", name))
end

-- Has no train run on the line of that name (closed), or lets them back; one undo step.
function TrainLines.close(ui: any, name: string, closed: boolean)
	local line = theLine(name)
	ui.record(if closed then "Close Train Line" else "Open Train Line", function()
		line.inst:SetAttribute("Closed", if closed then true else nil)
	end)
	ui.setStatus(string.format(if closed then "No train runs on the line '%s' now." else "Trains run on the line '%s' again.", name))
end

-- Puts the settings of the line of that name on the panel, and shows it alone in the viewport (nil: all there are again).
function TrainLines.show(ui: any, name: string?)
	if #stops > 0 then
		return -- (the one being made is shown)
	end
	rest()
	if name == nil then
		return
	end
	local line = theLine(name)
	S.TrainLineName = line.name
	local own = { TrainLineTrains = "Trains", TrainLineModel = "Model", TrainLineCars = "Cars", TrainLineSpeed = "Speed", TrainLineDwell = "Dwell" }
	for key, attribute in own do
		local value = line.inst:GetAttribute(attribute)
		S[key] = if value ~= nil and Config.fits(key, value) then value else Config.DEFAULTS[key]
	end
	Config.save()
	for _, key in { "TrainLineName", "TrainLineTrains", "TrainLineModel", "TrainLineCars", "TrainLineSpeed", "TrainLineDwell" } do
		if ui.refreshField and ui.refreshField[key] then
			ui.refreshField[key]()
		end
	end
	local P = plan(line.stops, tracksThere())
	markOne(P)
	ui.setStatus(string.format("The line '%s' has %s, %s. Its settings are on the panel now.", name, counted(#P.spots, "stop"), howLong(P)))
end

-- The lines trains run on as the panel has it now (Where They Run): the whole network's, or those made by hand: { name, loop, length, stops (how many places
-- it stops at, once round or there and back), trains (how many it asks for), room (how many `long` studs long, trams `tram`, there's room for, on all of them at once),
-- closed, ways, spots (see mark), why (it can't be run: what's wrong) }; and what there's to say of them ("": nothing).
function TrainLines.now(long: number?, tram: number?): ({ any }, string)
	local out = {}
	if S.TrainRun ~= "Lines You Made" then
		local all = tracksThere()
		local lines, note = TrainLines.network(all)
		local rooms = shared(lines, long, tram, all)
		for i, line in lines do
			local ways, spots = {}, {}
			for _, leg in line.legs do
				if leg.short then
					continue -- (it goes all along that, too)
				end
				local p, points = leg.piece, {}
				for i = if leg.way > 0 then 1 else #p.points, if leg.way > 0 then #p.points else 1, leg.way do
					table.insert(points, p.points[i].at)
				end
				table.insert(ways, points)
				for _, stop in p.stops do
					local at, look = TrainPaths.spot(p, (stop.from + stop.to) / 2)
					table.insert(spots, { at = at, look = look * leg.way })
				end
			end
			table.insert(out, {
				name = line.name, loop = line.loop, kind = line.kind, length = line.length, stops = #line.stops, trains = 1, room = rooms[i],
				ways = ways, spots = spots,
			})
		end
		return out, note
	end
	local pieces: any = nil
	for _, line in TrainLines.stored() do
		pieces = pieces or tracksThere()
		local ok, P = pcall(plan, line.stops, pieces)
		local own: any = {
			name = line.name, loop = false, length = 0, stops = #line.stops, trains = line.inst:GetAttribute("Trains") or 1, closed = line.inst:GetAttribute("Closed") == true,
			ways = {}, spots = {},
		}
		if ok then
			own.loop, own.length, own.stops, own.ways, own.spots = P.round, P.long, if P.round then #P.spots else 2 * #P.spots - 2, P.ways, P.spots
			own.line = P.line
		else
			own.trains, own.why = 0, tostring(P)
		end
		table.insert(out, own)
	end
	-- (how many each has room for, all of them running)
	local lines = {}
	for _, own in out do
		table.insert(lines, own.line)
	end
	if pieces then
		settle(lines, pieces)
	end
	local rooms, i = shared(lines, long, tram, pieces or {}), 0
	for _, own in out do
		i += if own.line then 1 else 0
		own.room = if own.line then rooms[i] else 0
	end
	return out, ""
end

-- The AI Trains tab is open (or not): the lines there are show in the viewport, each in its color, once trains have been put in or a line's been made.
function TrainLines.open(yes: boolean)
	isOpen = yes
	unmark()
	if yes and #stops > 0 then
		pcall(function()
			markOne(plan(stops, tracksThere()))
		end)
	elseif yes and (TrainPaths.found() or TrainLines.folder()) then
		local ok, lines = pcall(TrainLines.now)
		if ok and #lines > 0 then
			for i, line in lines do
				line.color = COLORS[(i - 1) % #COLORS + 1]
			end
			mark(lines)
		end
	end
end

-- Keeps the lines for the script in a game (see at the top), inside whoever's recording: the whole network's with the paths' folder, those made by hand each with
-- its own (made: those alone). pieces: the paths as they are now. See TrainPaths.lay.
function TrainLines.keep(pieces: { any }, made: boolean?)
	local paths = TrainPaths.found()
	if paths and not made then
		local list = {}
		for i, line in (TrainLines.network(pieces)) do
			list[i] = kept(line)
		end
		local text = HttpService:JSONEncode(list)
		if paths:GetAttribute("Lines") ~= text then
			paths:SetAttribute("Lines", text)
		end
	end
	local stored = TrainLines.stored()
	if #stored == 0 then
		return
	end
	local lines: { any }, insts: { any } = {}, {}
	graph(pieces)
	for _, one in stored do
		local ok, P = pcall(plan, one.stops, pieces)
		if ok then
			P.line.name = one.name
			table.insert(lines, P.line)
			table.insert(insts, one.inst)
		elseif one.inst:GetAttribute("Way") ~= nil then
			one.inst:SetAttribute("Way", nil)
		end
	end
	settle(lines, pieces)
	for i, line in lines do
		local text = HttpService:JSONEncode(kept(line))
		if insts[i]:GetAttribute("Way") ~= text then
			insts[i]:SetAttribute("Way", text)
		end
	end
end

-- After a build, inside its recording: the lines made by hand go by the tracks as they now are (pieces: see TrainPaths.pieces). A place on a track goes along
-- with that; stops that are gone, or whose track is, are left out, and a line without two of them is gone. See TrainPaths.follow.
function TrainLines.follow(pieces: { any })
	local recs: any, tracks: any = nil, nil
	for _, line in TrainLines.stored() do
		recs, tracks = recs or AddOns.stored("stop"), tracks or RoadData.storedTracks()
		local list: { any }, changed, round = {}, false, goesRound(line.stops)
		for i, one in line.stops do
			local own: any = nil
			if one.id ~= nil then
				own = if recs[one.id] then one else nil
			elseif round and i == #line.stops then
				own = list[1]
			else
				local at, least = Vector3.new(one.x, one.y, one.z), math.huge
				for _, p in pieces do
					local s, off = TrainPaths.nearest(p, at)
					if off < least and off < (if p.owner == one.on then WITH_IT else ONTO) then
						local q = TrainPaths.spot(p, s)
						own, least = { x = math.round(q.X * 100) / 100, y = math.round(q.Y * 100) / 100, z = math.round(q.Z * 100) / 100, on = p.owner }, off
					end
				end
				-- (as it was where that hasn't moved, or trains are only kept off it)
				local rec = tracks[one.on]
				own = if (own and least < 0.05 and own.on == one.on) or (rec and rec.traffic and rec.traffic.off) then one else own
			end
			if own and #list > 0 and same(list[#list], own) then
				own = nil -- (two that have come to lie on one another)
			end
			changed = changed or own ~= one
			table.insert(list, own)
		end
		if #list < 2 then
			line.inst.Parent = nil
		elseif changed then
			line.inst:SetAttribute("Stops", HttpService:JSONEncode(list))
		end
	end
	local folder = TrainLines.folder()
	if folder and #folder:GetChildren() == 0 then
		folder.Parent = nil
	end
	TrainLines.keep(pieces, true)
	known = nil
	if isOpen then
		TrainLines.open(true)
	end
end

--------------------------------------------------------------------------------
-- Tracks trains are kept off
--------------------------------------------------------------------------------

-- Keeps AI trains off the selected railway tracks (off), or lets them back on: kept with each track, so it stays as that's built again. The paths and lines
-- there go by it at once; one undo step.
function TrainLines.keepOff(ui: any, off: boolean)
	local picked = RoadData.selectedRoads(Config.Selection:Get(), true)
	if #picked == 0 then
		error("Select one or more railway tracks (any part of each) first.", 0)
	end
	local done = 0
	ui.record(if off then "Keep AI Trains Off Tracks" else "Let AI Trains On Tracks", function()
		local recs = RoadData.storedTracks()
		PlacedPoints.SavedPoints.rekey(RoadData.settle(recs, {}))
		for _, one in picked do
			local rec = recs[one.id]
			if rec and rec.model.Parent then
				local own = if rec.traffic then table.clone(rec.traffic) else {}
				own.off = if off then true else nil
				rec.traffic = if next(own) then own else nil
				RoadData.writeRoad(rec.model, rec)
				done += 1
			end
		end
		TrainPaths.follow()
	end)
	known = nil
	ui.setStatus(string.format(if off then "AI trains keep off %s now: your own can have %s to themselves. (That stays so as it's built again.)"
		else "AI trains may run on %s again.", counted(done, "track"), if done == 1 then "it" else "them"))
end

return TrainLines
