--[[
	WalkGraph: Where people walk beside the stored roads (WalkGraph.new): along the middle of every sidewalk, round the corners of intersections
	from one road's to the next one's, over every crosswalk (at intersections, over slip lanes by their islands, those placed along a road) and
	round cul-de-sacs - as nodes, each knowing those it's joined to. Where they are comes from the roads laid out as for traffic (see
	TrafficGraph), those of one side of traffic at a time; how high a sidewalk lies, how far it has moved out where a road widens, and what stands
	on it, is measured on what's built. What was measured is kept (WalkGraph.forget lets go of it), by what lies there: after a road or a stop was
	built, only what's near that is measured again, and it all comes out as if everything had been. Nothing's made of it here: see Walks.
]]

local AddOns = require(script.Parent.AddOns)
local Config = require(script.Parent.Config)
local Driveways = require(script.Parent.Driveways)
local Mirror = require(script.Parent.Mirror)
local Network = require(script.Parent.Network)
local PlanGeometry = require(script.Parent.PlanGeometry)
local Ramps = require(script.Parent.Ramps)
local RingPaving = require(script.Parent.RingPaving)
local RoadContext = require(script.Parent.RoadContext)
local Street = require(script.Parent.Street)
local Stretches = require(script.Parent.Stretches)
local TemplateRoads = require(script.Parent.TemplateRoads)
local TrafficGraph = require(script.Parent.TrafficGraph)

local DEFAULTS = Config.DEFAULTS
local breathe = Config.breathe
local Plan2 = PlanGeometry.Plan2
local Ring = RingPaving.Ring
local TemplateRoad = TemplateRoads.TemplateRoad
local Layout = TrafficGraph.layout
local cornerWalk = Stretches.cornerWalk

local WalkGraph: any = {}

-- how far apart a sidewalk is measured; how far off what stands there a path keeps, and off the sidewalk's own edges; how far behind the curb one
-- waits to cross, and how far past it one is on the road; how far out a sidewalk is looked for where a road widens; how far off a line through
-- the nodes it may run, to the side and up or down
local STATION, CLEAR, EDGE, BEHIND, OFF, OUT, SIDE, UP = 3, 1.5, 0.8, 1.3, 0.8, 34, 0.15, 0.1
-- (what a path may be on, by the name of the part)
local WALKS = { Sidewalk = true, Curb = true, CurbRamp = true, TactilePaving = true, Driveway = true, CrossingPanel = true, Crossing = true }
-- (and what else is the ground there: never in the way of anyone, however high the box round all of it is)
local GROUND = {
	Road = true, RoadTaper = true, Crosswalk = true, RaisedCrosswalk = true, Platform = true, Median = true, Island = true, SpeedBump = true, Fill = true,
}

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end
local function unit(v: any): any
	local f = flat(v)
	return if f.Magnitude > 1e-9 then f.Unit else Vector3.zAxis
end
local function rightOf(d: any): any
	return Vector3.new(-d.Z, 0, d.X)
end
local function at(q: any, y: number): any
	return Vector3.new(q.X, y, q.Z)
end
local function get(set: any, key: string): any
	local v = set[key]
	return if v == nil then DEFAULTS[key] else v
end

--------------------------------------------------------------------------------
-- What's been measured
--------------------------------------------------------------------------------

-- What was measured, by what it was measured for and what lay there: { [key] = { at (the last time that was asked for), what came of it } }; how often the paths
-- have been worked out; how many times something's kept without being asked for (so that an undo or two needn't measure again); and how near something has to
-- be to count.
local measured: { [string]: any }, times, KEEP, NEAR = {}, 0, 8, 20
-- (a number for each model there is or was: one built again is another)
local numbers: { [Instance]: number }, newest = setmetatable({}, { __mode = "k" }) :: any, 0

function WalkGraph.forget()
	table.clear(measured)
end

-- What lies where, for the keys of `measured`: of(by, lo, hi) says it for what's measured beside roads `by`, between corners lo and hi: those roads, and whatever
-- else this plugin built that's near there (other roads and tracks, stops, lights, signs): which models, where they are and of how many pieces.
local function thingsThere(recs: any, tracks: any): any
	local things: { any }, roads: { [string]: any } = {}, {}
	local function add(model: any, x0: number, z0: number, x1: number, z1: number): any
		if not numbers[model] then
			newest += 1
			numbers[model] = newest
		end
		local p, look = model:GetPivot().Position, model:GetPivot().LookVector
		local one = {
			x0 = x0, z0 = z0, x1 = x1, z1 = z1, near = {},
			name = string.format("%d:%d:%.2f,%.2f,%.2f,%.3f,%.3f", numbers[model], #model:GetChildren(), p.X, p.Y, p.Z, look.X, look.Z),
		}
		table.insert(things, one)
		return one
	end
	for _, list in { recs, tracks } do
		for id, rec in list do
			if rec.model then
				local more = (tonumber(rec.settings.Width) or DEFAULTS.Width) / 2 + (tonumber(rec.settings.SidewalkWidth) or DEFAULTS.SidewalkWidth) + NEAR
				local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
				for _, p in rec.points do
					x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
				end
				roads[id] = add(rec.model, x0 - more, z0 - more, x1 + more, z1 + more)
			end
		end
	end
	for _, model in AddOns.models() do
		local cf, size = model:GetBoundingBox()
		local far = Vector3.new(size.X, 0, size.Z).Magnitude / 2 + NEAR
		add(model, cf.X - far, cf.Z - far, cf.X + far, cf.Z + far)
	end
	for _, road in roads do
		for _, one in things do
			if one ~= road and one.x0 < road.x1 and one.x1 > road.x0 and one.z0 < road.z1 and one.z1 > road.z0 then
				table.insert(road.near, one)
			end
		end
	end
	return function(by: { string }, lo: any, hi: any): string
		local there: { [string]: boolean } = {}
		for _, id in by do
			local road = roads[id]
			if road then
				there[road.name] = true
				for _, one in road.near do
					if one.x0 < hi.X and one.x1 > lo.X and one.z0 < hi.Z and one.z1 > lo.Z then
						there[one.name] = true
					end
				end
			end
		end
		local names = {}
		for name in there do
			table.insert(names, name)
		end
		table.sort(names)
		return table.concat(names, "|")
	end
end

-- A short stand-in for a row of numbers: put(n) takes in one more, text() says it.
local function sum(): any
	local a, b = 5381, 52711
	return {
		put = function(v: number)
			local n = math.floor(v * 1000 + 0.5)
			a, b = (a * 33 + n) % 4294967296, (b * 131 + n) % 4294967291
		end,
		text = function(): string
			return string.format("%08x%08x", a, b)
		end,
	}
end

--------------------------------------------------------------------------------
-- What's built there
--------------------------------------------------------------------------------

-- Measures what's built. models: the roads' and tracks'; templates: those of them built from a template ({ [model] = true }). ground(q, y, up, down, ok):
-- how high the first solid thing at q that ok(part) says one may tread on lies, from `up` over y to `down` under it, and that part; walks(part):
-- whether it's a sidewalk; paved(part): or the road; room(q, y, low): how far from the nearest thing one would walk into, standing there (3: that far, or
-- further; low: whatever hangs no lower than one's head left out).
local function measuring(models: { any }, templates: any): any
	local W: any = {}
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = models
	params.IgnoreWater = true
	local function ground(q: any, y: number, up: number, down: number, ok: ((any) -> boolean)?): (number?, any)
		local from, left = at(q, y + up), up + down
		for _ = 1, 12 do
			local hit = workspace:Raycast(from, Vector3.new(0, -left, 0), params)
			if not hit then
				return nil, nil
			end
			if hit.Instance.CanCollide and (not ok or ok(hit.Instance)) then
				return hit.Position.Y, hit.Instance
			end
			local step = from.Y - hit.Position.Y + 0.01
			left -= step
			from -= Vector3.new(0, step, 0)
			if left <= 0 then
				return nil, nil
			end
		end
		return nil, nil
	end
	W.ground = ground
	-- The same of a sidewalk made up of pieces: right on a seam between two (or a groove), as high as they are beside it.
	local BESIDE = { Vector3.new(0.11, 0, 0.07), Vector3.new(-0.07, 0, 0.11), Vector3.new(-0.11, 0, -0.07), Vector3.new(0.07, 0, -0.11) }
	function W.top(q: any, y: number, up: number, down: number, ok: ((any) -> boolean)?): (number?, any)
		local best, part = ground(q, y, up, down, ok)
		if best and math.abs(best - y) < 0.12 then
			return best, part
		end
		for k = 1, 4 do
			local y1, part1 = ground(q + BESIDE[k], y, up, down, ok)
			if y1 and (not best or y1 > best + 0.08) then
				best, part = y1, part1
			elseif k == 2 and best then
				break
			end
		end
		return best, part
	end
	local any = next(templates) ~= nil
	local function ofTemplate(part: any): boolean
		local m = if any then part.Parent else nil
		while m and m ~= workspace do
			if templates[m] then
				return true
			end
			m = m.Parent
		end
		return false
	end
	function W.walks(part: any): boolean
		return WALKS[part.Name] == true or ofTemplate(part)
	end
	function W.kerbed(part: any): boolean -- (or an island, or whatever else is no road)
		return part.Name ~= "Road" and part.Name ~= "RoadTaper" and W.paved(part)
	end
	function W.paved(part: any): boolean
		return WALKS[part.Name] == true or GROUND[part.Name] == true or ofTemplate(part)
	end

	-- What stands about a place, by squares of 16 studs: parts one would walk into.
	local over = OverlapParams.new()
	over.FilterType = Enum.RaycastFilterType.Exclude
	local leave = {}
	for _, c in workspace:GetChildren() do
		if c.Name == Config.POINTS_FOLDER or c.Name == Config.TEMPLATES_FOLDER or c:GetAttribute("RoadBuilderTraffic") or c:GetAttribute("RoadBuilderWalks") then
			table.insert(leave, c)
		end
	end
	over.FilterDescendantsInstances = leave
	local squares: { [string]: { any } } = {}
	local HIGH, HEAD = { 1, 2.6, 4.4, 5.3 }, 4.5 -- (what hangs over that is over one's shoulders: see room)
	local function standing(q: any, y: number): { any }
		local i, j, k = q.X // 16, q.Z // 16, y // 6
		local key = i .. "|" .. j .. "|" .. k
		if not squares[key] then
			local list = {}
			for _, p in workspace:GetPartBoundsInBox(CFrame.new(i * 16 + 8, k * 6 + 6, j * 16 + 8), Vector3.new(22, 11.4, 22), over) do
				if (p.CanCollide or p.Transparency < 0.95) and not W.paved(p) then
					table.insert(list, p)
				end
			end
			squares[key] = list
		end
		return squares[key]
	end
	local one = RaycastParams.new()
	one.FilterType = Enum.RaycastFilterType.Include
	-- (of something big that isn't just a box: by rays, all round and from above)
	local function byRays(p: any, q: any, y: number, low: boolean?): number
		one.FilterDescendantsInstances = { p }
		if workspace:Raycast(at(q, y + 5), Vector3.new(0, -4.2, 0), one) then
			return 0
		end
		local least = 3
		for _, up in HIGH do
			for k = 0, if low and up > HEAD then -1 else 7 do
				local a = math.pi / 4 * k
				local hit = workspace:Raycast(at(q, y + up), Vector3.new(math.cos(a), 0, math.sin(a)) * 3, one)
				least = if hit then math.min(least, hit.Distance) else least
			end
		end
		return least
	end
	function W.room(q: any, y: number, low: boolean?): number
		local least = 3
		for _, p in standing(q, y) do
			local cf, h = p.CFrame, p.Size / 2
			local far = least
			for _, up in HIGH do
				if low and up > HEAD then
					break
				end
				local l = cf:PointToObjectSpace(at(q, y + up))
				far = math.min(far, Vector3.new(math.max(math.abs(l.X) - h.X, 0), math.max(math.abs(l.Y) - h.Y, 0), math.max(math.abs(l.Z) - h.Z, 0)).Magnitude)
			end
			if far < least and p.ClassName ~= "Part" and p.ClassName ~= "WedgePart" and math.max(h.X, h.Z) > 4 then
				far = byRays(p, q, y, low)
			end
			least = math.min(least, far)
		end
		return least
	end

	-- (each of these again for the same spot: as it was then, while W.memo is what's kept for there: see WalkGraph's note)
	local function recalled(what: number, fn: any): any
		return function(q: any, y: number, up: any, down: any, ok: any): number?
			local memo = W.memo
			if not memo then
				return (fn(q, y, up, down, ok))
			end
			local key = string.pack("<ddddB", q.X, q.Z, y, if type(up) == "number" then up else 0, what + (if ok == W.walks then 4 elseif ok == W.kerbed then 8 elseif ok then 12 elseif up == true then 16 else 0))
			local value = memo[key]
			if value == nil then
				value = fn(q, y, up, down, ok) or false
				memo[key] = value
			end
			return value or nil
		end
	end
	local ground, top, room = W.ground, W.top, W.room
	W.ground, W.top, W.room = recalled(1, ground), recalled(2, top), recalled(3, room)
	return W
end

--------------------------------------------------------------------------------
-- Nodes, and lines of them
--------------------------------------------------------------------------------

local function newNode(G: any, road: string, p: any, width: number, kind: string?): any
	local node = { p = p, kind = kind or "Walk", width = width, road = road, links = {} }
	table.insert(G.nodes, node)
	return node
end
local function link(a: any, b: any)
	if a ~= b and not table.find(a.links, b) then
		table.insert(a.links, b)
		table.insert(b.links, a)
	end
end
local function unlink(a: any, b: any)
	local i, j = table.find(a.links, b), table.find(b.links, a)
	if i and j then
		table.remove(a.links, i)
		table.remove(b.links, j)
	end
end
-- (a sidewalk's piece from node to node, found again by the roads it's beside: `by`)
local function newEdge(G: any, a: any, b: any, by: { string })
	link(a, b)
	local edge = { a = a, b = b, by = by }
	for i, id in by do
		if table.find(by, id) == i then
			G.edges[id] = G.edges[id] or {}
			table.insert(G.edges[id], edge)
		end
	end
end
-- The node on edge `e` that's nearest q: one of its ends, or a new one in it.
local function nodeOn(G: any, W: any, e: any, q: any): any
	local v = e.b.p - e.a.p
	local t = math.clamp(flat(q - e.a.p):Dot(flat(v)) / math.max(flat(v):Dot(flat(v)), 1e-9), 0, 1)
	local long = v.Magnitude
	if t * long < 1.2 then
		return e.a
	elseif (1 - t) * long < 1.2 then
		return e.b
	end
	local p = e.a.p + v * t
	local node = newNode(G, e.a.road, at(p, W.top(p, p.Y, 1.5, 1.5, W.walks) or p.Y), math.min(e.a.width, e.b.width))
	local last = e.b
	unlink(e.a, last)
	link(e.a, node)
	e.b = node
	newEdge(G, node, last, e.by)
	return node
end
-- The edge of those beside roads `by` that's nearest q (about y high), and how far off it is. but (optional): nodes whose edges don't count.
local function nearestEdge(G: any, by: { string }, q: any, y: number, but: any?): (any, number)
	local best: any, least = nil, math.huge
	for _, id in by do
		for _, e in G.edges[id] or {} do
			if not (but and (but[e.a] or but[e.b])) then
				local a, v = e.a.p, e.b.p - e.a.p
				local t = math.clamp(flat(q - a):Dot(flat(v)) / math.max(flat(v):Dot(flat(v)), 1e-9), 0, 1)
				local p = a + v * t
				local far = flat(q - p).Magnitude
				if far < least and math.abs(p.Y - y) < 2.5 then
					best, least = e, far
				end
			end
		end
	end
	return best, least
end

-- Of points `list` ({ p }), those that a line through them needs so as to run no further off any of them than SIDE and UP, none further than
-- `spacing` from the next.
local function thinned(list: { any }, spacing: number): { any }
	local keep: { [number]: boolean } = { [1] = true, [#list] = true }
	local function between(i: number, j: number)
		if j <= i + 1 then
			return
		end
		local a, v = list[i].p, list[j].p - list[i].p
		local worst, by = 0, 1
		for k = i + 1, j - 1 do
			local q = list[k].p - a
			local t = math.clamp(flat(q):Dot(flat(v)) / math.max(flat(v):Dot(flat(v)), 1e-9), 0, 1)
			local d = q - v * t
			local off = math.max(flat(d).Magnitude / SIDE, math.abs(d.Y) / UP)
			if off > by then
				worst, by = k, off
			end
		end
		if worst == 0 and v.Magnitude > spacing then
			-- (the one nearest the middle)
			local least = math.huge
			for k = i + 1, j - 1 do
				local off = math.abs((list[k].p - a).Magnitude - v.Magnitude / 2)
				if off < least then
					worst, least = k, off
				end
			end
		end
		if worst > 0 then
			keep[worst] = true
			between(i, worst)
			between(worst, j)
		end
	end
	between(1, #list)
	local out = {}
	for k, one in list do
		if keep[k] then
			table.insert(out, one)
		end
	end
	return out
end

-- Moves the stations of a line (measured: { p, out, half, still (stays where it is) }) sideways round what stands there: as little as keeps
-- them CLEAR of it and on the sidewalk, all those by one thing alike, easing over before it and after. Where there's no way past, `ok` is off.
local function dodged(W: any, list: { any })
	local n = #list
	local near: { [number]: boolean } = {}
	for i, s in list do
		if W.room(s.p, s.p.Y) < CLEAR then
			near[i] = true
		end
		local after = list[i + 1]
		if after and W.room((s.p + after.p) / 2, (s.p.Y + after.p.Y) / 2) < CLEAR then
			near[i], near[i + 1] = true, true
		end
	end
	local i = 1
	while i <= n do
		if not near[i] then
			i += 1
			continue
		end
		local j = i
		while j < n and (near[j + 1] or near[j + 2]) do
			j += 1
		end
		local a, b = math.max(i - 1, 1), math.min(j + 1, n)
		a, b = if list[a].still then a + 1 else a, if list[b].still then b - 1 else b
		-- (the least all of them can move, one way or the other)
		-- (or else past what stands there, under what hangs over it at the height of one's head, as a stop's sign)
		local best: number?, need, low = nil, CLEAR, false
		while best == nil and b >= a do
			for step = 0, 24 do
				for _, x in { step * 0.25, -step * 0.25 } do
					local fits = best == nil
					for k = a, if fits then b else a - 1 do
						local s, after = list[k], if k < b then list[k + 1] else nil
						if fits and math.abs(x) <= math.max(s.half - EDGE, 0) then
							local p = s.p + s.out * x
							fits = W.room(p, p.Y, low) >= need
							if fits and after then
								local q = (p + after.p + after.out * x) / 2
								fits = W.room(q, q.Y, low) >= need
							end
						else
							fits = false
						end
					end
					best = if fits then x else best
				end
				if best then
					break
				end
			end
			need -= 0.4
			if need <= 0.4 then
				if low then
					break
				end
				need, low = CLEAR, true
			end
		end
		for k = a, b do
			local s = list[k]
			if best == nil and near[k] then
				s.ok = false
			elseif best and best ~= 0 then
				s.p += s.out * best
			end
		end
		i = j + 1
	end
end

-- A path along `stations` ({ e (the curb, in the place), out (the way out over the sidewalk), k (how much longer that is at a corner), y (about
-- how high the sidewalk lies), wide }), measured: nodes of road `road`, from node `first` to node `last` where those are given; found
-- by the roads `by`; within `model` (nil: any road's); less: how much of it a barrier on its back takes. Returns its first and last nodes.
local function lay(G: any, W: any, road: string, stations: { any }, by: { string }, model: any, less: number, first: any?, last: any?): (any, any)
	-- (kept: as what's needed of it, by the numbers it's made from and by what lies there)
	local s0, lo0, hi0 = sum(), nil :: any, nil :: any
	for _, s in stations do
		s0.put(s.e.X)
		s0.put(s.e.Z)
		s0.put(s.y)
		s0.put(s.out.X * s.k)
		s0.put(s.out.Z * s.k)
		lo0, hi0 = if lo0 then lo0:Min(s.e) else s.e, if hi0 then hi0:Max(s.e) else s.e
	end
	if not lo0 then
		return nil, nil
	end
	for _, v in {
		stations[1].wide, less, G.spacing, if model then 1 else 0, if first then first.p.X else 0, if first then first.p.Z else 0, if first then first.p.Y else 1e6,
		if last then last.p.X else 0, if last then last.p.Z else 0, if last then last.p.Y else 1e6,
	} do
		s0.put(v)
	end
	local parts = G.recall("line" .. s0.text(), by, lo0, hi0, function(): any
		W.memo = nil
		local out = {}
		for _, part in WalkGraph.line(G, W, stations, model, less, first, last) do
			local list = {}
			for i, s in part do
				list[i] = { p = s.p, half = s.half, knot = if s.node == nil then nil elseif s.node == first then 1 else 2 }
			end
			table.insert(out, list)
		end
		return out
	end)
	local a, b = nil :: any, nil :: any
	for _, part in parts do
		local before: any = nil
		for _, s in part do
			local node = if s.knot == 1 then first elseif s.knot == 2 then last else newNode(G, road, s.p, math.max(2 * s.half, 1))
			if before then
				newEdge(G, before, node, by)
			end
			before = node
			a, b = a or node, node
		end
	end
	return a, b
end

-- Measures such a path (see lay): the pieces of it one can walk along, each a list of { p (where it runs), half (how far to either side one may walk), node (the
-- one given it starts or ends with) }, as few as it takes.
function WalkGraph.line(G: any, W: any, stations: { any }, model: any, less: number, first: any?, last: any?): { { any } }
	local function ok(part: any): boolean
		if not W.walks(part) then
			return false
		elseif model == nil or part:IsDescendantOf(model) then
			return true
		end
		-- (a ramp beside a road carries that one's sidewalk on, outside its own lanes)
		for _, ramp in G.ramps do
			if part:IsDescendantOf(ramp) then
				return true
			end
		end
		return false
	end
	local pieces: { { any } } = { {} }
	local missed: any = nil
	for _, s in stations do
		breathe()
		local w = s.wide
		local function on(t: number): number?
			return (W.top(s.e + s.out * (t * s.k), s.y, 2, 2, ok))
		end
		local lo: number?, hi = nil, 0
		if on(0.35) and on(w - 0.35) then
			lo, hi = 0, w
		else
			-- (moved out where the road widens there: the first of it from there on)
			for t = 0.25, OUT, 0.5 do
				if on(t) then
					lo = t
					break
				end
			end
			if lo then
				local a, b = lo - 0.5, lo :: number
				for _ = 1, 4 do
					local mid = (a + b) / 2
					if on(mid) then
						b = mid
					else
						a = mid
					end
				end
				lo, hi = b, b
				while hi < b + w - 0.05 and on(math.min(hi + 0.5, b + w - 0.05)) do
					hi = math.min(hi + 0.5, b + w)
				end
				if hi - b < math.min(1.5, w - 0.6) then
					lo = nil
				end
			end
		end
		local mid = if lo then (lo + hi - less) / 2 else 0
		local y = if lo then on(mid) else nil
		if lo and y then
			local piece = pieces[#pieces]
			local before = piece[#piece]
			if before and ((missed and flat(missed - s.e).Magnitude > STATION + 0.5) or math.abs(mid - before.mid) > STATION) then
				piece = {}
				table.insert(pieces, piece)
			end
			missed = nil
			table.insert(piece, { p = at(s.e + s.out * (mid * s.k), y), out = s.out, half = (hi - lo - less) / 2, mid = mid })
		else
			missed = missed or s.e
		end
	end
	if #pieces[1] == 0 then
		table.remove(pieces, 1)
	end
	local found: { { any } } = {}
	for n, piece in pieces do
		-- (from the corner on, and to the next: not back behind them; where the sidewalk's there)
		if n == 1 and first and flat(piece[1].p - first.p).Magnitude < 3 * STATION then
			while #piece > 1 and flat(piece[1].p - first.p).Magnitude < 1 do
				table.remove(piece, 1)
			end
			table.insert(piece, 1, { p = first.p, out = Vector3.zero, half = 0, still = true, node = first })
		end
		if n == #pieces and last and flat(piece[#piece].p - last.p).Magnitude < 3 * STATION then
			while #piece > 1 and not piece[#piece].node and flat(piece[#piece].p - last.p).Magnitude < 1 do
				table.remove(piece)
			end
			table.insert(piece, { p = last.p, out = Vector3.zero, half = 0, still = true, node = last })
		end
		dodged(W, piece)
		-- (no way past something: it ends before that, and goes on after)
		local parts: { { any } } = { {} }
		for _, s in piece do
			if s.ok == false then
				table.insert(parts, {})
			else
				table.insert(parts[#parts], s)
			end
		end
		for _, part in parts do
			if #part > 1 or (#part == 1 and #piece == 1) then
				table.insert(found, thinned(part, G.spacing))
			end
		end
	end
	return found
end

--------------------------------------------------------------------------------
-- Along a road, and round its corners
--------------------------------------------------------------------------------

-- The stations along the edge of road (or stretch, or ramp) geo on `side`, from s0 on to s1 along it (past its end round a loop): see lay. world:
-- turns points found into the place's own; wide: how wide the sidewalk is; curb: how high over the road.
local function alongEdge(geo: any, side: number, s0: number, s1: number, wide: number, curb: number, world: (any) -> any): { any }
	local list: { any } = {}
	local half, segs = geo.W / 2, geo.hp.segs
	local function add(e: any, r: any, k: number, i: number, corner: boolean?)
		-- (how far on it is by the middle of the sidewalk: none back behind the last, on the inside of a bend)
		local m = flat(e + r * (k * wide / 2))
		while #list > 0 do
			local last = list[#list]
			if (m - last.m):Dot(unit(segs[i].d)) > 0.2 then
				break
			elseif corner and not last.corner and #list > 1 then
				table.remove(list)
			else
				return
			end
		end
		local y = RoadContext.surfaceHeight(geo, e - r * 0.05, math.max(i - 2, 1), math.min(i + 2, #segs))
		table.insert(list, { e = world(flat(e)), out = world(r), k = k, y = y + curb, wide = wide, m = m, corner = corner })
	end
	local last: any = nil
	RoadContext.eachSegment(geo.hp, s0, s1, function(i: number, t0: number, t1: number, start: number)
		local sg = segs[i]
		local r = unit(sg.r) * side
		if not last then
			add(sg.a + sg.d * t0 + r * half, r, 1, i)
		else
			local m = unit(unit(last.r) * side + r)
			local k = 1 / math.max(m:Dot(r), 0.3)
			add(sg.a + m * (half * k), m, k, i, true)
		end
		local n = math.ceil((t1 - t0) / STATION)
		for j = 1, n - 1 do
			add(sg.a + sg.d * (t0 + (t1 - t0) * j / n) + r * half, r, 1, i)
		end
		last = sg
		if start + t1 >= s1 - 1e-4 then
			add(sg.a + sg.d * t1 + r * half, r, 1, i)
		end
	end)
	return list
end

-- How wide road ctx's sidewalk on `side` is, how high over the road, and how much of it a barrier on its back takes.
local function walkOf(ctx: any, side: number): (number, number, number)
	local wide = TemplateRoad.walkWidth(ctx, side)
	return wide, if ctx.template then 0.3 else get(ctx.rec.settings, "CurbHeight"), if ctx.barrier[side] and ctx.bt then ctx.bt.width else 0
end

-- Where lines hM out from the one road's edge and hJ out from the other's at corner c cross (see Corners' crossOut); nil: they don't.
local function crossing(c: any, hM: number, hJ: number): any
	local dM, dJ = unit(c.dirM), unit(c.dirJ)
	local nM, nJ = unit(dJ - dM * dJ:Dot(dM)), unit(dM - dJ * dM:Dot(dJ))
	local R = nJ * hJ - nM * hM
	local den = dM.X * -dJ.Z + dM.Z * dJ.X
	if math.abs(den) < 1e-3 then
		return nil
	end
	return flat(c.x) + nM * hM + dM * ((R.X * -dJ.Z + R.Z * dJ.X) / den)
end

--------------------------------------------------------------------------------
-- Over the road
--------------------------------------------------------------------------------

-- A path over a crosswalk: pts: the middle of it, from the one edge of the pavement to the other (in the place); deep: how deep it is; over: the
-- road it's across, whose nodes they are; ends: for either end what it leads to: { by (roads whose sidewalks it may lead to), reach (how wide those
-- are) } or { node } (an island). Nothing where one end leads nowhere.
local function cross(G: any, W: any, pts: { any }, deep: number, over: string, ends: { any })
	local n = #pts
	local by = { over }
	for _, to in ends do
		for _, id in to.by or {} do
			table.insert(by, id)
		end
	end
	G.remember("over", by, pts[1]:Min(pts[n]), pts[1]:Max(pts[n]))
	-- (as high as the road really lies there)
	local mid = pts[(n + 1) // 2]
	local lift = (W.ground(mid, mid.Y, 3, 4, function(part: any): boolean
		return not WALKS[part.Name] and W.paved(part)
	end) or mid.Y) - mid.Y
	for i, q in pts do
		pts[i] = at(q, q.Y + lift)
	end
	local found = {}
	for k, E in { pts[1], pts[n] } do
		local to = ends[k]
		local o = unit(E - pts[if k == 1 then 2 else n - 1])
		local along = rightOf(o)
		if to.node then
			local p = E + o * math.min(1, flat(to.node.p - E).Magnitude / 2)
			found[k] = { stand = at(p, W.ground(p, E.Y, 1.5, 1.5) or E.Y), node = to.node, foot = E - o * OFF }
			continue
		end
		-- (behind the curb there, in the clear; or, where the sidewalk ends beside it, at that)
		local e, far = nearestEdge(G, to.by, E + o * 2, E.Y + 0.5)
		if not e or far > to.reach + deep / 2 + 4 then
			return
		end
		local best: any, most = nil, -math.huge
		for _, x in { 0, 0.75, -0.75, 1.5, -1.5, 2.25, -2.25, 3, -3 } do
			local p = E + o * BEHIND + along * x
			local y = if x == 0 or math.abs(x) <= deep / 2 - 0.75 then W.top(p, E.Y + 0.5, 1.5, 1.5, W.walks) else nil
			if y then
				local score = math.min(W.room(p, y), W.room(p + o * 1.2, y), CLEAR) - 0.02 * math.abs(x)
				if score > most + 1e-6 then
					best, most = { stand = at(p, y), x = x }, score
				end
			end
		end
		if best then
			best.foot = E - o * OFF + along * best.x
			best.node = nodeOn(G, W, e, best.stand)
			best.same = flat(best.node.p - best.stand).Magnitude < 0.6 and best.node.kind == "Walk"
		else
			local node = nodeOn(G, W, e, E)
			local x = math.clamp(flat(node.p - E):Dot(along), -(deep / 2 - 1), deep / 2 - 1)
			best = { node = node, same = node.kind == "Walk", foot = E - o * OFF + along * x }
			local p = node.p + unit(best.foot - node.p) * 0.8
			best.stand = at(p, W.ground(p, node.p.Y, 1, 1, W.walks) or node.p.Y)
		end
		found[k] = best
	end
	if found[1].node == found[2].node then
		return
	end
	-- (over the road: as high as that lies, or whatever's on it there)
	local line: { any } = { found[1].foot }
	for i = 2, n - 1 do
		table.insert(line, pts[i])
	end
	table.insert(line, found[2].foot)
	local measured: { any } = {}
	local y = pts[1].Y
	for i, a in line do
		local b = line[i + 1] or a
		local m = math.max(math.ceil(flat(b - a).Magnitude / 1.5), 1)
		for j = 0, m - 1 do
			local q = a:Lerp(b, j / m)
			y = W.ground(q, y, 1.2, 1.5) or y
			table.insert(measured, { p = at(q, y) })
		end
	end
	local ab: any = {}
	for k = 1, 2 do
		local f = found[k]
		if f.same then
			f.node.kind = "Cross"
			ab[k] = f.node
		else
			ab[k] = newNode(G, over, f.stand, math.max(deep - 1, 2), "Cross")
			link(f.node, ab[k])
		end
	end
	local before = ab[1]
	for _, s in thinned(measured, G.spacing) do
		local node = newNode(G, over, s.p, math.max(deep - 1, 2))
		node.onRoad = true
		link(before, node)
		before = node
	end
	link(before, ab[2])
	ab[1].crosses, ab[2].crosses = ab[2], ab[1]
	ab[1].over, ab[2].over = over, over
	table.insert(G.crossings, { ab[1], ab[2] })
end

--------------------------------------------------------------------------------
-- The roads of one side of traffic
--------------------------------------------------------------------------------

local function oneSide(G: any, W: any, recs: any, tracks: any, left: boolean, opts: any)
	local mine = {}
	for id, rec in recs do
		if Mirror.left(rec.settings) == left then
			mine[id] = rec
		end
	end
	if not next(mine) then
		return
	end
	local N = Layout.viewOf(Network.faced(mine, left), Network.faced(tracks, left))
	local function world(v: any): any
		return if left then Mirror.point(v) else v
	end
	local function owner(id: string): string
		return N.owner[id] or string.match(id, "^(.-)~") or id
	end
	local function on(id: string): boolean
		return opts.only == nil or opts.only[owner(id)] == true
	end
	local ids: { string } = {}
	for id, rec in N.recs do
		if not rec.ramp and #rec.points >= 2 and N.ctx(id) then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	local function modelOf(id: string): any
		local rec = recs[owner(id)]
		return rec and rec.model
	end
	local cut: { [string]: any } = {}
	local function stretchesOf(id: string, ctx: any): { any }
		cut[id] = cut[id] or Layout.stretchesOf(N, id, ctx)
		return cut[id]
	end
	local function mapped(pts: { any }, ctx: any): { any }
		local out = {}
		for i, q in pts do
			out[i] = at(world(flat(q)), RoadContext.surfaceHeight(ctx, q))
		end
		return out
	end

	-- round the corners: where each starts, on the one road, and ends, on the other
	local starts: { [any]: any }, finishes: { [any]: any } = {}, {}
	local islands: { [any]: any } = {}
	local others: { any } = {}
	local function corner(id: string, ap: any, c: any)
		local m = ap.minor.rec.id
		local mSide = c.mSide * ap.dirIn
		local beside = if c.between then c.between.other else ap.major
		local bSide = if c.between then c.between.walkSide or 1 else ap.side
		local own = ap.minor.sidewalk[mSide] == true
		local wide, curb, less = walkOf(if own then ap.minor else beside, if own then mSide else bSide)
		less = if Plan2.cornerBarrier(ap, c) then less else 0
		local stations: { any } = {}
		local function add(e: any, out: any, k: number)
			table.insert(stations, {
				e = world(flat(e)), out = world(out), k = k, y = RoadContext.surfaceHeight(ap.major, e) + curb, wide = wide,
			})
		end
		local dM, dJ = unit(c.dirM), unit(c.dirJ)
		local function toward(d: any, q: any): any
			local r = rightOf(d)
			return if r:Dot(flat(c.o or (c.x + dM + dJ)) - flat(q)) < 0 then -r else r
		end
		if Plan2.walkFold(ap, c) then
			local x = crossing(c, wide / 2, wide / 2)
			if x then
				add(c.x, unit(x - flat(c.x)), flat(x - flat(c.x)).Magnitude / (wide / 2))
			end
		else
			local n = #c.arc
			for k, q in c.arc do
				if k == 1 then
					add(q, if c.passes then toward(unit(c.arc[2] - q), q) else toward(dM, q), 1)
				elseif k == n then
					add(q, if c.passes then toward(unit(q - c.arc[k - 1]), q) else toward(dJ, q), 1)
				else
					local a, b = toward(unit(q - c.arc[k - 1]), q), toward(unit(c.arc[k + 1] - q), q)
					local mid = unit(a + b)
					add(q, mid, 1 / math.max(mid:Dot(a), 0.4))
				end
				local more = if k < n then math.ceil(flat(c.arc[k + 1] - q).Magnitude / STATION) else 1
				for j = 1, more - 1 do
					add(q:Lerp(c.arc[k + 1], j / more), toward(unit(c.arc[k + 1] - q), q), 1)
				end
			end
		end
		local by = { owner(m), owner(id) }
		if c.between then
			table.insert(by, owner(c.between.other.rec.id))
		end
		starts[c], finishes[c] = lay(G, W, owner(m), stations, by, nil, less)
	end
	for _, id in ids do
		for _, ap in N.joins(id).mouths do
			for _, c in if on(id) or on(ap.minor.rec.id) then ap.corners else {} do
				if c.arc and not c.open and cornerWalk(ap, c) then
					if c.between and not c.between.own then
						table.insert(others, { c = c, id = ap.minor.rec.id })
					else
						corner(id, ap, c)
					end
				end
				-- (and the island of its slip lane)
				local shape = if c.slip then Plan2.slipShape(ap, c) else nil
				if shape then
					local K, o = flat(shape.outline[1]), flat(shape.o)
					local p = (K + o + unit(K - o) * shape.Ri) / 2
					local y = RoadContext.surfaceHeight(ap.major, p)
					p = world(p)
					G.remember("isle", { owner(ap.minor.rec.id), owner(id) }, p, p)
					islands[c] = { p = at(p, W.ground(p, y, 1.5, 1.5) or y), shape = shape, of = owner(ap.minor.rec.id) }
				end
			end
		end
	end
	-- (a corner between two roads stopping side by side is laid by the one of them: the other's starts where that ends)
	for _, one in others do
		local best: any, least = nil, 3
		for c, node in finishes do
			if c.between and c.between.own and c.between.other.rec.id == one.id then
				local far = flat(c.x - one.c.x).Magnitude
				if far < least then
					best, least = node, far
				end
			end
		end
		starts[one.c] = best
	end

	-- along each road's own sidewalks, from corner to corner
	local function along(id: string, ctx: any, st: any, side: number)
		local geo, len, total = st.geo, st.len, ctx.hp.total
		local wide, curb, less = walkOf(ctx, side)
		-- (where it begins and stops: { s, go, node })
		local events: { any } = {}
		local function atEnd(ap: any, s: number, go: boolean)
			local event: any = { s = s, go = go }
			for _, c in if ap then ap.corners else {} do
				if c.mSide * ap.dirIn == side then
					event.s, event.node = geo.hp.project(flat(c.open or c.tM)).s, starts[c]
				end
			end
			table.insert(events, event)
		end
		if not st.loop then
			atEnd(st.start, 0, true)
		end
		for _, ap in N.joins(id).mouths do
			for _, c in if ap.side == side then ap.corners else {} do
				if not c.between then
					local s = Layout.alongBy(ctx, ap, c.open or c.tJ) - st.s0
					s = if ctx.hp.closed then s % total else s
					if s > -0.5 and s < len + 0.5 then
						table.insert(events, { s = s, go = c.sgn > 0, node = finishes[c] })
					end
				end
			end
		end
		if not st.loop then
			atEnd(st.finish, len, false)
		end
		table.sort(events, function(a: any, b: any): boolean
			return if a.s ~= b.s then a.s < b.s else (not a.go and b.go)
		end)
		local by = { owner(id) }
		if st.loop and #events == 0 then
			local first, last = lay(G, W, by[1], alongEdge(geo, side, 0, len - 0.5, wide, curb, world), by, modelOf(id), less)
			if first and last and first ~= last and flat(first.p - last.p).Magnitude < STATION + 1 then
				newEdge(G, last, first, by)
			end
			return
		end
		-- (round a loop: from the first place it begins at, once round)
		for _ = 1, if st.loop then #events else 0 do
			if not events[1].go then
				local e = table.remove(events, 1)
				e.s += len
				table.insert(events, e)
			end
		end
		local open: any = nil
		for _, e in events do
			if e.go then
				open = e
			elseif open then
				if e.s - open.s > 0.6 then
					lay(G, W, by[1], alongEdge(geo, side, open.s, e.s, wide, curb, world), by, modelOf(id), less, open.node, e.node)
				elseif open.node and e.node then
					newEdge(G, open.node, e.node, by)
				end
				open = nil
			end
		end
	end
	for _, id in ids do
		local ctx = N.ctx(id)
		if (ctx.sidewalk[1] or ctx.sidewalk[-1]) and on(id) then
			for _, st in stretchesOf(id, ctx) do
				for _, side in { 1, -1 } do
					if ctx.sidewalk[side] then
						along(id, ctx, st, side)
					end
				end
			end
		end
	end
	-- (and along ramps)
	local ramps = {}
	for id, rec in N.recs do
		if rec.ramp and on(id) then
			table.insert(ramps, id)
		end
	end
	table.sort(ramps)
	for _, id in ramps do
		local info = N.legs[id]
		local plan = info and info.plan
		if not plan then
			local ok, made = pcall(Ramps.rampPlan, N.recs[id], N.rampCtx)
			plan = if ok then made else nil
		end
		for side, key in if plan then { [1] = "Right", [-1] = "Left" } else {} do
			if get(plan.SR, key .. "Sidewalk") == true then
				local geo = { pd = plan.pd, hp = RoadContext.pathHelper(plan.pd), W = plan.rampW }
				local stations = alongEdge(geo, side, 0, geo.hp.total, get(plan.SR, "SidewalkWidth"), get(plan.SR, "CurbHeight"), world)
				lay(G, W, owner(id), stations, { owner(id) }, nil, if get(plan.SR, key .. "Barrier") == true then 1 else 0)
			end
		end
	end

	-- over the crosswalks
	local function island(c: any): any
		local one = islands[c]
		one.node = one.node or newNode(G, one.of, one.p, 3)
		return one.node
	end
	-- (from left to right over a road `wide` ([1], [-1]) out to either side, where(x) being its middle x out to the right)
	local function over(id: string, ctx: any, deep: number, wide: any, where: (number) -> any, ends: any)
		local pts = {}
		for i = 0, 6 do
			pts[i + 1] = where(-wide[-1] + (wide[1] + wide[-1]) * i / 6)
		end
		cross(G, W, mapped(pts, ctx), deep, owner(id), ends)
	end
	for _, id in ids do
		breathe()
		local ctx = N.ctx(id)
		for _, ap in N.joins(id).mouths do
			local minor = ap.minor
			local m, set = minor.rec.id, minor.rec.settings
			if not (on(id) or on(m)) then
				continue
			end
			local walks = Layout.walksAt(set, minor, ap.major)
			local by = { owner(m), owner(id) }
			for _, c in ap.corners do
				if c.between then
					table.insert(by, owner(c.between.other.rec.id))
				end
			end
			-- across a slip lane
			for _, c in ap.corners do
				local shape, wide = islands[c] and islands[c].shape, get(set, "CrosswalkWidth")
				local angle = if shape and walks and cornerWalk(ap, c) then Plan2.slipCrossing(ap, c, wide) else nil
				if angle then
					local way, o = Vector3.new(math.cos(angle), 0, math.sin(angle)), flat(shape.o)
					cross(G, W, mapped({ o + way * shape.rho, o + way * shape.Ri }, ap.major), wide, owner(m), {
						{ by = by, reach = walkOf(minor, 1) }, { node = island(c) },
					})
				end
			end
			-- across the road that stops there: its crosswalk as it's marked (see TrafficGraph's marksAt)
			local room = 1e9
			for _, st in if walks then stretchesOf(m, minor) else {} do
				if st.start == ap or st.finish == ap then
					room = st.geo.hp.total * (if st.start and st.finish then 0.5 else 1) - 1
				end
			end
			local marks = Layout.marksAt(ap, room)
			local near, deep = marks.back, marks.walk
			if ctx.roundabout and walks then
				local entry = Ring.entryMarks(set, ctx.rec.settings, minor.layout.laneW, true, false, 0)
				if entry.walk and entry.walk[2] < room then
					near, deep = 1 + entry.walk[1], entry.walk[2] - entry.walk[1]
				end
			end
			if deep > 0 then
				local right = rightOf(ap.dIn * ap.dirIn)
				local wide: any, ends: any = {}, {}
				for k, side in { -1, 1 } do
					wide[side] = minor.W / 2 + (if ap.bay then ap.bay[side * ap.dirIn] or 0 else 0)
					ends[k] = { by = by, reach = walkOf(minor, side) }
					for _, c in ap.corners do
						if c.mSide * ap.dirIn == side and islands[c] then
							local u, K, d = Plan2.islandCross(ap, c, deep, true)
							if u then
								-- (as far as the island's side by that road)
								ends[k], wide[side] = { node = island(c) }, math.abs((flat(K + d * u) - flat(ap.e)):Dot(right))
							end
						end
					end
				end
				local middle = near + deep / 2
				over(m, ap.major, deep, wide, function(x: number): any
					return flat(ap.e) - ap.dIn * (middle + marks.lean(middle, x)) + right * x
				end, ends)
			end
		end
		-- across the road that runs on through, at either end of every place others stop at it
		local deep = Street.walkDepth(ctx.rec.settings)
		for _, H in if ctx.roundabout then {} else Layout.placesOn(N, id, ctx) do
			local walks, any, by = false, on(id), { owner(id) }
			for _, ap in H.aps do
				walks = walks or Layout.walksAt(ctx.rec.settings, ap.minor, ctx)
				any = any or on(ap.minor.rec.id)
				table.insert(by, owner(ap.minor.rec.id))
			end
			for _, dir in if walks and any then { 1, -1 } else {} do
				local s0, k = Layout.legMarks(ctx, H, dir)
				local far = s0 - dir * (deep + math.abs(k) * ctx.W / 2)
				if not ctx.hp.closed and (far < 0 or far > ctx.hp.total) then
					continue
				end
				local wide: any, ends: any = {}, {}
				for n, side in { -1, 1 } do
					local more, isle = 0, nil :: number?
					ends[n] = { by = by, reach = walkOf(ctx, side) }
					for _, ap in H.aps do
						local bay = (ap.j.majorBay or {})[dir]
						more = math.max(more, bay and bay.w[side] or 0)
						for _, c in if ap.side == side then ap.corners else {} do
							if c.sgn == -dir and islands[c] then
								local u, K, d = Plan2.islandCross(ap, c, deep)
								if u then
									ends[n], isle = { node = island(c) }, math.abs(ctx.hp.project(K + d * u).lateral)
								end
							end
						end
					end
					wide[side] = isle or ctx.W / 2 + more
				end
				over(id, ctx, deep, wide, function(x: number): any
					local s = Layout.laidAt(ctx, s0 + k * x - dir * deep / 2, x, s0)
					local p, sg = ctx.hp.point(if ctx.hp.closed then s % ctx.hp.total else s)
					return flat(p) + unit(sg.r) * x
				end, ends)
			end
		end
		-- and those placed along it
		local rec = N.recs[id]
		local live = if rec.street and on(id) and recs[id] and recs[id].model then Street.live(recs[id].model) else {}
		for i, d in rec.street or {} do
			local s = if type(d) == "table" and d.kind == "Crosswalk" and live[i] then (Driveways.at(ctx, d)) else nil
			if s then
				local p, sg = ctx.hp.point(s)
				local r = unit(sg.r) * (ctx.W / 2)
				local wide = math.max(tonumber(Street.settings("Crosswalk", d.set).MidblockWidth) or 8, 1)
				cross(G, W, mapped({ flat(p) - r, flat(p), flat(p) + r }, ctx), wide, owner(id), {
					{ by = { owner(id) }, reach = walkOf(ctx, -1) }, { by = { owner(id) }, reach = walkOf(ctx, 1) },
				})
			end
		end
	end
end

--------------------------------------------------------------------------------
-- All of it
--------------------------------------------------------------------------------

-- Joins paths that end right by one another (roads running on into one another, ramps beside theirs), or right beside another one.
local function joinEnds(G: any, W: any)
	local all: { string } = {}
	for id in G.edges do
		table.insert(all, id)
	end
	table.sort(all)
	for _, node in table.clone(G.nodes) do
		if #node.links ~= 1 or node.onRoad then
			continue
		end
		breathe()
		-- (not back onto what it leads to itself)
		local own, list = { [node] = 0 }, { node }
		local i = 1
		while list[i] do
			for _, other in list[i].links do
				local far = own[list[i]] + (other.p - list[i].p).Magnitude
				if not own[other] and far < 16 then
					own[other] = far
					table.insert(list, other)
				end
			end
			i += 1
		end
		own[node.links[1]] = own[node.links[1]] or 0
		local e, far = nearestEdge(G, all, node.p, node.p.Y, own)
		if e and far < math.max(node.width, e.a.width) + 2.5 then
			-- (where one can walk over to it)
			G.remember("end", { node.road, e.a.road }, node.p, node.p)
			local v = e.b.p - e.a.p
			local q = e.a.p + v * math.clamp(flat(node.p - e.a.p):Dot(flat(v)) / math.max(flat(v):Dot(flat(v)), 1e-9), 0, 1)
			local free, n = math.abs(q.Y - node.p.Y) < 1.2, math.max(math.ceil(far), 2)
			for k = 1, n - 1 do
				local p = node.p:Lerp(q, k / n)
				free = free and W.top(p, p.Y, 1.2, 1.2, W.kerbed) ~= nil and W.room(p, p.Y) > 0.9
			end
			if free then
				newEdge(G, node, nodeOn(G, W, e, node.p), { node.road })
			end
		end
	end
end

-- Where people walk on the stored roads recs (see RoadData.storedRoads), over railway tracks `tracks`, as they're built. opts: spacing (the
-- furthest apart nodes lie), only (optional, { [road's id] = true }: those roads alone, their corners and the crosswalks there). Returns {
--   nodes = { { p (on the sidewalk or the road), kind ("Walk", "Cross": where one waits to cross a road), crosses (for that, the node at the other
--     end of the crosswalk), over (the id of the road that's across), onRoad (it's on the crosswalk, between those), width (of what may be walked
--     on there), road (the id of the road it's of), links = { node } } },
--   crossings = { { node, node } } (every crosswalk's two ends) }.
function WalkGraph.new(recs: any, tracks: any, opts: any): any
	local models, templates, ramps = {}, {}, {}
	for _, list in { recs, tracks } do
		for _, rec in list do
			if rec.model then
				table.insert(models, rec.model)
				if rec.ramp then
					table.insert(ramps, rec.model)
				end
				if rec.settings and rec.settings.Style == "Model Template" then
					templates[rec.model] = true
				end
			end
		end
	end
	local G: any = { nodes = {}, crossings = {}, edges = {}, ramps = ramps, spacing = math.clamp(opts.spacing or 25, 5, 100) }
	local W = measuring(models, templates)
	times += 1
	local thereBy = thingsThere(recs, tracks)
	-- What's kept for `what`, measured beside roads `by` from corner lo to hi; or what fn finds there now.
	function G.recall(what: string, by: { string }, lo: any, hi: any, fn: () -> any): any
		local key = what .. thereBy(by, lo, hi)
		local one = measured[key]
		if not one then
			one = { found = fn() }
			measured[key] = one
		end
		one.at = times
		return one.found
	end
	-- (from now on it's measured there: every spot that's been measured before while all that was the same is as it was)
	function G.remember(what: string, by: { string }, lo: any, hi: any)
		W.memo = G.recall(what, by, lo, hi, function(): any
			return {}
		end)
	end
	for _, left in { false, true } do
		Mirror.building(left, oneSide, G, W, recs, tracks, left, opts)
	end
	joinEnds(G, W)
	W.memo = nil
	-- (without what's too short to walk along)
	local seen: { [any]: boolean }, kept: { [any]: boolean } = {}, {}
	for _, node in G.nodes do
		if not seen[node] then
			local group, long = { node }, 0
			seen[node] = true
			local i = 1
			while group[i] do
				for _, other in group[i].links do
					long += (other.p - group[i].p).Magnitude / 2
					if not seen[other] then
						seen[other] = true
						table.insert(group, other)
					end
				end
				i += 1
			end
			for _, one in if long >= 6 then group else {} do
				kept[one] = true
			end
		end
	end
	local nodes = {}
	for _, node in G.nodes do
		if kept[node] then
			table.insert(nodes, node)
		end
	end
	for key, one in measured do
		if times - one.at > KEEP then
			measured[key] = nil
		end
	end
	return { nodes = nodes, crossings = G.crossings }
end

return WalkGraph
