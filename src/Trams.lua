--[[
	Trams: Tram lines along streets (Build: Tram Line, or the Trams tab's button for whole roads; see TramRoutes for their way
	there). A line is a record of its own (see AddOns), laid on the roads as they're built: its rails flush in whatever surface
	is there, a hair over the road's markings, found by raycast; a groove along each rail's inner side; paving of its own under
	them (Track Paving); and overhead wires (Tram Wires), hung from spans between poles on both sides of the street, from arms on
	poles along one side, or on poles between the tracks, and held out round turns by wires to poles at the corners. None of it
	collides: traffic drives on the road under it. Laid again whenever a road it runs along is built again.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Driveways = require(script.Parent.Driveways)
local Mirror = require(script.Parent.Mirror)
local OwnModels = require(script.Parent.OwnModels)
local Rails = require(script.Parent.Rails)
local RoadContext = require(script.Parent.RoadContext)
local RoadData = require(script.Parent.RoadData)
local TramRoutes = require(script.Parent.TramRoutes)
local Wires = require(script.Parent.Wires)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local ROADS_FOLDER = Config.ROADS_FOLDER
local Materials = CustomMaterials.Materials
local surfaceHeight = RoadContext.surfaceHeight
local withSettings = RoadData.withSettings
local lineOf, along, nearestOn = TramRoutes.lineOf, TramRoutes.along, TramRoutes.nearestOn

local Trams: any = {}

-- how high over the surface rails, their grooves and a track's own paving lie (road markings about 0.1); how wide a groove is;
-- how far past its rails a track's paving reaches; how far apart the surface is looked for along a rail
local RAIL, GROOVE, PAVED, WIDE, BESIDE, STEP = 0.12, 0.108, 0.05, 0.16, 1.1, 4
local TRAM = TramRoutes.TRAM
-- what lies on a road and is never what a rail lies on: its markings, what stands on it, and other lines' rails
local NEVER = {}
for _, name in {
	"Line", "Dash", "StopLine", "Crosswalk", "TurnArrow", "YieldLine", "GuideLine", "BikeSymbol", "ParkingLine", "LaneText",
	"LaneSymbol", "BoxLine", "Barrier", "Guardrail", "Post", "Blockout", "Bracket", "EndMarker", "LaneBarrier", "LanePost", "BikePost",
	"Separator", "WheelStop", "BumpMarking", "TramRail", "TramGroove", "TramPaving",
} do
	NEVER[name] = true
end
-- what of a road's stands in a tram's way, and what to call it
local STANDS = {
	Barrier = "a barrier", Guardrail = "a guardrail", Post = "a guardrail", EndMarker = "a barrier", LaneBarrier = "the barrier between lanes",
	LanePost = "a post between lanes", BikePost = "a post by the bike lane", Separator = "a curb between lanes",
}
-- a road's pavement (and what's flush in it): where a line may turn
local PAVEMENT = {}
for _, name in {
	"Road", "RoadTaper", "Part", "Shoulder", "BikeLane", "Parking", "TransitLane", "HOVLane", "CrossingPanel", "Flangeway", "Rail",
	"TrackBed", "TrackBeam", "Platform", "SpeedBump", "RaisedCrosswalk",
} do
	PAVEMENT[name] = true
end

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end
local function get(set: any, key: string): any
	local v = set[key]
	return if v == nil then DEFAULTS[key] else v
end

-- What's there to lay a line on, as built: { at(q, y) (what lies at plan point q, about y high: its height, the part, and
-- whether that's a road's pavement; nil where nothing does), paved(q) (whether it is, at q's own height) }.
function Trams.ground(): any
	local G: any = {}
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local folder = workspace:FindFirstChild(ROADS_FOLDER)
	params.FilterDescendantsInstances = if folder then { folder } else {}
	params.IgnoreWater = true
	-- (what a part is of: a road of a Model Template, paved in parts of any name; another line, or a stop)
	local kinds: { [Instance]: string } = {}
	local function of(inst: any): string
		local m = inst
		while m and m ~= folder and not (m:GetAttribute(RoadData.DATA_ATTR) or m:GetAttribute(AddOns.ATTR)) do
			m = m.Parent
		end
		if not m or m == folder then
			return ""
		end
		if kinds[m] == nil then
			local rec = if m:GetAttribute(AddOns.ATTR) then nil else RoadData.readRoad(m)
			kinds[m] = if not rec then "add-on" elseif rec.settings.Style == "Model Template" then "template" else "road"
		end
		return kinds[m]
	end
	local gap = Config.deckGap()
	function G.at(q: any, y: number, up: number?): (number?, any, boolean)
		local from = Vector3.new(q.X, y + (up or 6), q.Z)
		local low = y - 5
		-- (what lies over it by a deck's height is another level's, where there's anything under that)
		local over: any = nil
		for _ = 1, 12 do
			local hit = workspace:Raycast(from, Vector3.new(0, low - from.Y, 0), params)
			if not hit then
				break
			end
			local inst: any = hit.Instance
			local kind = if inst.CanCollide and not NEVER[inst.Name] then of(inst) else "add-on"
			if kind ~= "add-on" then
				local paved = PAVEMENT[inst.Name] == true or (kind == "template" and hit.Position.Y - y < 1.2)
				if hit.Position.Y - y <= gap then
					return hit.Position.Y, inst, paved
				end
				over = over or { hit.Position.Y, inst, paved }
			end
			-- (on from inside it: a raycast never finds what it starts in)
			from = Vector3.new(q.X, hit.Position.Y - 0.01, q.Z)
			if from.Y <= low then
				break
			end
		end
		if over then
			return over[1], over[2], over[3]
		end
		return nil, nil, false
	end
	function G.paved(q: any): boolean
		local _, _, paved = G.at(q, q.Y)
		return paved
	end
	-- (what stands in the way of a tram at q, r to its right: looked for straight down, every stud or so across it; under its
	-- wheels, a curb too; a post, thinner than that, by its box)
	local boxes = OverlapParams.new()
	boxes.FilterType = Enum.RaycastFilterType.Include
	boxes.FilterDescendantsInstances = params.FilterDescendantsInstances
	function G.stands(q: any, r: any, gauge: number): string?
		local at = CFrame.fromMatrix(q + Vector3.new(0, 2, 0), r, Vector3.yAxis)
		for _, p in workspace:GetPartBoundsInBox(at, Vector3.new(2 * TRAM * gauge, 2, 1.6), boxes) do
			if (p.Name == "LanePost" or p.Name == "BikePost") and p:IsA("Part") then
				return STANDS[p.Name]
			end
		end
		local n = math.ceil(2 * TRAM * gauge / 1.2)
		for i = 0, n do
			local x = TRAM * gauge * (2 * i / n - 1)
			local low = if math.abs(math.abs(x) - gauge / 2) < 0.7 then 0.35 else 0.75
			local hit = workspace:Raycast(q + r * x + Vector3.new(0, 6, 0), Vector3.new(0, low - 6, 0), params)
			if hit and STANDS[hit.Instance.Name] then
				return STANDS[hit.Instance.Name]
			end
		end
		return nil
	end
	return G
end

-- The fewest of points `list` that keep within `off` studs of all of them in plan, and `up` in height.
local function fewest(list: { any }, off: number, up: number): { any }
	local keep = { [1] = true, [#list] = true }
	local stack = { { 1, #list } }
	while #stack > 0 do
		local r = table.remove(stack) :: any
		local a, b = list[r[1]], list[r[2]]
		local v = flat(b - a)
		local vv = math.max(v:Dot(v), 1e-9)
		local worst, k = 1, nil
		for i = r[1] + 1, r[2] - 1 do
			local t = math.clamp(flat(list[i] - a):Dot(v) / vv, 0, 1)
			local d = a + (b - a) * t - list[i]
			local far = math.max(flat(d).Magnitude / off, math.abs(d.Y) / up)
			if far > worst then
				worst, k = far, i
			end
		end
		if k then
			keep[k] = true
			table.insert(stack, { r[1], k })
			table.insert(stack, { k, r[2] })
		end
	end
	local out = {}
	for i, p in list do
		if keep[i] then
			table.insert(out, p)
		end
	end
	return out
end

-- The line x studs out to the right of points pts (in plan), mitred at its bends.
local function beside(pts: { any }, x: number): { any }
	local n = #pts
	local out = table.create(n)
	for i, p in pts do
		local a = if i > 1 then flat(p - pts[i - 1]) else flat(pts[2] - p)
		local b = if i < n then flat(pts[i + 1] - p) else a
		local ra = a.Unit:Cross(Vector3.yAxis)
		local rb = b.Unit:Cross(Vector3.yAxis)
		local m = ra + rb
		m = if m.Magnitude > 1e-3 then m.Unit else rb
		out[i] = p + m * (x / math.max(m:Dot(rb), 0.4))
	end
	return out
end

-- Points pts (in plan, at about the height of what they lie on) laid on what's there, `over` studs up from it: as few as
-- follow it. Where nothing's found, they keep the height they have.
local function onto(G: any, pts: { any }, over: number): { any }
	local L = lineOf(pts)
	-- (a ray down the seam between two pieces may find nothing, or what's under them: beside it, then)
	local function high(p: any, near: number): number
		local y = G.at(p, p.Y) or -math.huge
		if y < near - 0.25 or y == -math.huge then
			for _, d in { Vector3.new(0.06, 0, 0.04), Vector3.new(-0.05, 0, 0.06), Vector3.new(0.04, 0, -0.07) } do
				y = math.max(y, G.at(p + d, p.Y) or -math.huge)
			end
		end
		return y
	end
	local list, highs = {}, {}
	local function add(p: any, y: number)
		table.insert(list, p)
		highs[#list] = y
	end
	-- (every stud, and closer where it bends: until halfway between two places is where they'd have it)
	local function between(u0: number, y0: number, u1: number, y1: number)
		if u1 - u0 < 0.5 or y0 == -math.huge or y1 == -math.huge then
			return
		end
		local u = (u0 + u1) / 2
		local p = along(L, u)
		local y = high(p, math.min(y0, y1))
		if y > -math.huge and (u1 - u0 > STEP / 4 + 0.01 or math.abs(y - (y0 + y1) / 2) > 0.006) then
			between(u0, y0, u, y)
			add(p, y)
			between(u, y, u1, y1)
		end
	end
	local before, was = nil, -math.huge
	local function mark(u: number)
		if before and u - before < 0.02 then
			return
		end
		local p = along(L, u)
		local y = high(p, was)
		if before then
			between(before, was, u, y)
		end
		add(p, y)
		before, was = u, y
	end
	for i, u in L.cum do
		mark(u)
		local len = (L.cum[i + 1] or u) - u
		local n = math.ceil(len / STEP)
		for k = 1, n - 1 do
			mark(u + len * k / n)
		end
	end
	-- (where nothing's found, as its neighbours lie)
	for i, p in list do
		local y = highs[i]
		if y == -math.huge then
			local a, b = i, i
			while a > 1 and highs[a] == -math.huge do
				a -= 1
			end
			while b < #list and highs[b] == -math.huge do
				b += 1
			end
			local ya, yb = highs[a], highs[b]
			y = if ya > -math.huge and yb > -math.huge then ya + (yb - ya) * (i - a) / math.max(b - a, 1)
				elseif ya > -math.huge then ya
				elseif yb > -math.huge then yb
				else p.Y
		end
		list[i] = Vector3.new(p.X, y + over, p.Z)
	end
	return if #list >= 3 then fewest(list, 0.035, 0.012) else list
end

-- A strip of a line (see Rails.strip) that nothing bumps into, nor a click finds.
local function strip(name: string, look: string, x0: number, x1: number, top: number, bottom: number): any
	local st = Rails.strip(name, look, x0, x1, top, bottom)
	local p = st.base
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	return st
end

-- The way of tram line rec along the roads as they now are: { legs, at (see TramRoutes' route), tracks (see its lines), notes, R };
-- nil and why not. G: see Trams.ground.
function Trams.way(rec: any, R: any, G: any): (any, string?)
	local legs, at = R.route(rec.points, rec.whole)
	if not legs then
		return nil, at
	end
	local tracks, notes = R.lines(legs, rec.settings, G.paved, G.stands)
	if not tracks then
		return nil, notes
	end
	for _, t in tracks do
		if #t.pts < 2 then
			return nil, "its points lie too close together"
		end
	end
	return { legs = legs, tracks = tracks, notes = notes, R = R, at = at }, nil
end

--------------------------------------------------------------------------------
-- Overhead wires
--------------------------------------------------------------------------------

-- The wires over tracks W.tracks (each its line laid on the road: line), hung along roads W.legs, into parent. Returns the
-- part count.
local function wires(parent: any, W: any, G: any, set: any): number
	local kind = get(set, "TramWires")
	if kind == "None" then
		return 0
	end
	local K = Wires.kit(parent, set)
	local height = math.max(tonumber(get(set, "TramWireHeight")) or 18, 6)
	local spacing = math.clamp(tonumber(get(set, "TramPoleSpacing")) or 70, 20, 200)
	local R = W.R
	local gauge = math.max(tonumber(get(set, "TramGauge")) or 5, 1)
	local poles: { any } = {}
	-- (a pole at q, standing on what's there: its foot; one within `near` studs taken instead; toward: what it holds is that way)
	local function poleAt(q: any, y: number, near: number, toward: any): any
		for _, p in poles do
			if flat(p.q - q).Magnitude < near then
				return p
			end
		end
		local foot = G.at(q, y, 3) or (if G.ground then G.ground(q) else nil)
		local hit = nil
		if not foot then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { parent }
			hit = workspace:Raycast(Vector3.new(q.X, y + 1, q.Z), Vector3.new(0, -30, 0), params)
		end
		local p = { q = q, foot = foot or (if hit then hit.Position.Y else y - 1), top = 0, toward = toward }
		table.insert(poles, p)
		return p
	end
	-- (whether a pole may stand at q: off every road's pavement and driveways, and out of every tram's way)
	local function clear(q: any, ownRoad: boolean?): boolean
		if not ownRoad then
			for _, d in { Vector3.zero, Vector3.xAxis * 0.7, Vector3.xAxis * -0.7, Vector3.zAxis * 0.7, Vector3.zAxis * -0.7 } do
				local _, inst, paved = G.at(q + d, q.Y)
				if paved or (inst and inst:FindFirstAncestor(Driveways.NAME)) then
					return false
				end
			end
		end
		for _, t in W.tracks do
			local u = nearestOn(t.line, q)
			-- (down between two tracks as close as trams pass, there's this much)
			if flat((along(t.line, u)) - q).Magnitude < TRAM * gauge + math.min(0.5, 0.12 * gauge) then
				return false
			end
		end
		return true
	end
	-- each track's wire: where it's held { u (how far along it), at }
	local held = {}
	for i in W.tracks do
		held[i] = {}
	end
	local function hold(i: number, q: any): any
		local t = W.tracks[i]
		local u = nearestOn(t.line, q)
		local p = along(t.line, u)
		local at = p + Vector3.new(0, height, 0)
		table.insert(held[i], { u = u, at = at })
		return at
	end
	local function wire(a: any, b: any)
		Wires.wire(K, "SpanWire", a, b, Wires.THIN)
	end
	local function hanger(from: any, at: any)
		local top = Vector3.new(at.X, from.Y, at.Z)
		Wires.tube(K, "WireInsulator", top, at:Lerp(top, 0.45), 0.24, nil, Wires.INSULATOR)
		Wires.tube(K, "WireArm", at:Lerp(top, 0.5), at + Vector3.new(0, 0.05, 0), 0.08, "TramPole")
	end

	for _, l in W.legs do
		local c = R.ctx(l.id)
		if c.roundabout then
			continue
		end
		local lo, hi = math.min(l.s0, l.s1), math.max(l.s0, l.s1)
		-- (out of the way of the roads it meets)
		local shut = {}
		for _, m in R.meets(l.id) do
			local o = R.ctx(m.other)
			if o then
				table.insert(shut, { m.s, o.W / 2 + 7 })
			end
		end
		local n = math.max(math.round((hi - lo) / spacing), 1)
		for i = 0, n do
			local want = lo + math.min(4, (hi - lo) / 4) + (hi - lo - 2 * math.min(4, (hi - lo) / 4)) * i / n
			for try = 0, 2 * math.floor(0.42 * math.min(spacing, hi - lo) / 2) do
				local s = want + (if try % 2 == 1 then 1 else -1) * 2 * math.ceil(try / 2)
				local open = s >= lo - 0.1 and s <= hi + 0.1
				for _, z in shut do
					open = open and math.abs(s - z[1]) > z[2] - (if kind == "Center Poles" then 0 else 5)
				end
				if not open then
					continue
				end
				local p, sg = c.hp.point(s)
				local r = flat(sg.r).Unit
				local y = R.height(l.id, p) or surfaceHeight(c, p)
				local function edge(side: number): any
					return p + r * (side * (c.W / 2 + 1))
				end
				-- (the tracks there, from the left)
				local list = {}
				for k, t in W.tracks do
					local u = nearestOn(t.line, p)
					local q = along(t.line, u)
					local x = flat(q - p):Dot(r)
					if flat(q - p - r * x).Magnitude < 3 and math.abs(x) < c.W / 2 then
						table.insert(list, { k = k, x = x })
					end
				end
				table.sort(list, function(a: any, b: any): boolean
					return a.x < b.x
				end)
				if #list == 0 then
					continue
				end
				local mid = (list[1].x + list[#list].x) / 2
				-- (one track, or no room for a pole between two: poles beside them)
				local how = kind
				if how == "Center Poles" and (#list < 2 or list[#list].x - list[1].x < 2 * TRAM * gauge + 0.24 * gauge) then
					how = "Side Poles"
				end
				if how == "Center Poles" then
					local q = p + r * mid
					if not clear(q, true) then
						continue
					end
					local pole = poleAt(q, y, 2, r)
					pole.top = math.max(pole.top, y + height + 3)
					for _, t in list do
						local at = hold(t.k, p + r * t.x)
						local side = if t.x > mid then 1 else -1
						local tip = Vector3.new(at.X, at.Y + 1.1, at.Z) + r * (side * 0.8)
						local root = Vector3.new(q.X, at.Y + 1.1, q.Z)
						Wires.tube(K, "WireArm", root, tip, 0.18, "TramPole")
						Wires.tube(K, "WireArm", root + Vector3.new(0, 1.7, 0), root:Lerp(tip, 0.75), 0.1, "TramPole")
						hanger(root, at)
					end
					break
				elseif how == "Side Poles" then
					-- (from the side nearer them; two far apart, one from each side)
					local groups = {}
					if #list == 2 and list[2].x - list[1].x > 16 then
						groups = { { side = -1, list = { list[1] } }, { side = 1, list = { list[2] } } }
					else
						groups = { { side = if mid > 0.5 then 1 elseif mid < -0.5 then -1 else Mirror.hand(c.rec.settings), list = list } }
					end
					local fits = true
					for _, g in groups do
						if not clear(edge(g.side)) then
							if #groups == 1 and clear(edge(-g.side)) then
								g.side = -g.side
							else
								fits = false
							end
						end
					end
					if not fits then
						continue
					end
					for _, g in groups do
						local q = edge(g.side)
						local pole = poleAt(q, y, 2, r * -g.side)
						pole.top = math.max(pole.top, y + height + 3.4)
						local far = if g.side > 0 then g.list[1] else g.list[#g.list]
						local root = Vector3.new(q.X, y + height + 1.1, q.Z)
						local tip = Vector3.new(p.X, root.Y, p.Z) + r * (far.x - g.side * 0.9)
						Wires.tube(K, "WireArm", root, tip, 0.2, "TramPole")
						Wires.tube(K, "WireArm", root + Vector3.new(0, 2.1, 0), root:Lerp(tip, 0.7), 0.1, "TramPole")
						for _, t in g.list do
							hanger(root, hold(t.k, p + r * t.x))
						end
					end
					break
				else
					local a, b = edge(-1), edge(1)
					if not (clear(a) and clear(b)) then
						continue
					end
					local pa, pb = poleAt(a, y, 2, r), poleAt(b, y, 2, -r)
					pa.top, pb.top = math.max(pa.top, y + height + 2.6), math.max(pb.top, y + height + 2.6)
					local before = Vector3.new(pa.q.X, y + height + 2.2, pa.q.Z)
					for _, t in list do
						local at = hold(t.k, p + r * t.x)
						local over = at + Vector3.new(0, 0.9, 0)
						wire(before, over)
						hanger(over, at)
						before = over
					end
					wire(before, Vector3.new(pb.q.X, y + height + 2.2, pb.q.Z))
					break
				end
			end
		end
	end

	-- round its turns: held out every little way by a wire to a pole outside the bend
	for i, t in W.tracks do
		local L = t.line
		local hp = { segs = {}, cum = L.cum, total = L.total, closed = false, pd = { turn = table.create(#L.pts, 0) } }
		for k = 2, #L.pts do
			local v = L.pts[k] - L.pts[k - 1]
			hp.segs[k - 1] = { d = v.Unit, len = v.Magnitude }
			if k > 2 then
				local a, b = flat(hp.segs[k - 2].d).Unit, flat(v).Unit
				hp.pd.turn[k - 1] = math.atan2(a.Z * b.X - a.X * b.Z, a:Dot(b))
			end
		end
		local u = 0
		while u < L.total do
			local bend = Wires.bendAt(hp, u, 3)
			if math.abs(bend) < 1 / 220 then
				u += 3
				continue
			end
			local gap = math.clamp(3.2 / math.sqrt(math.abs(bend)), 8, 60)
			local near = false
			for _, h in held[i] do
				near = near or math.abs(h.u - u) < 0.55 * gap
			end
			if not near then
				local p, d = along(L, u)
				-- (away from the middle of the bend: to its right where it turns left)
				local out = flat(d).Unit:Cross(Vector3.yAxis) * (if bend > 0 then 1 else -1)
				-- (over the middle of a wide junction, or the mouth of a road, to one across it, or to either side)
				local best: any, cost = nil, math.huge
				for _, look in { { 70, { 0 } }, { 170, { 0, 0.35, -0.35, 0.7, -0.7 } } } do
					if best then
						break
					end
					for _, o in poles do
						local v = flat(o.q - p)
						local across = v:Dot(out)
						if across > 4 and v.Magnitude < look[1] + 5 then
							local k = v.Magnitude * (1 + 2 * (1 - across / v.Magnitude))
							if k < cost and across / v.Magnitude > 0.5 then
								best, cost = o, k
							end
						end
					end
					local new = nil
					for _, turn in look[2] do
						local way = CFrame.Angles(0, turn, 0) * out
						local more = 1 + 2 * (1 - math.cos(turn))
						for far = 6, look[1], 2 do
							if far * more > 0.75 * cost then
								break
							end
							local q = p + way * far
							if clear(q) and clear(q + way * 0.8) then
								new, cost = q + way * 0.8, far * more / 0.75
								break
							end
						end
					end
					if new then
						best = poleAt(new, p.Y, 3, -out)
					end
				end
				if best then
					local at = p + out * math.min(gap * gap * math.abs(bend) / 16, 1) + Vector3.new(0, height, 0)
					best.top = math.max(best.top, p.Y + height + 2)
					table.insert(held[i], { u = u, at = at })
					local top = Vector3.new(best.q.X, p.Y + height + 1.4, best.q.Z)
					local to = (top - at).Unit
					wire(top, at + to * 1.2)
					Wires.tube(K, "WireInsulator", at + to * 1.3, at + to * 0.6, 0.22, nil, Wires.INSULATOR)
					Wires.tube(K, "WireArm", at + to * 0.6, at, 0.08, "TramPole")
				end
			end
			u += 2
		end
	end

	-- the poles, and each track's wire from one place it's held to the next, out to its ends
	local own = OwnModels.of("TramPole", set)
	for _, p in poles do
		if p.top > p.foot + 2 then
			Wires.pole(K, p.q, p.foot, p.top, get(set, "TramPoleStyle"), own, p.toward)
		end
	end
	for i, t in W.tracks do
		table.sort(held[i], function(a: any, b: any): boolean
			return a.u < b.u
		end)
		local list = held[i]
		for k = 2, #list do
			if list[k].u - list[k - 1].u > 0.5 then
				Wires.wire(K, "ContactWire", list[k - 1].at, list[k].at, Wires.THICK)
			end
		end
		for _, e in if #list > 0 then { 1, #list } else {} do
			local tip = (if e == 1 then t.line.pts[1] else t.line.pts[#t.line.pts]) + Vector3.new(0, height, 0)
			if (tip - list[e].at).Magnitude > 1 then
				Wires.wire(K, "ContactWire", list[e].at, tip, Wires.THICK)
			end
		end
	end
	Wires.tieRopes(K)
	return K.made
end

--------------------------------------------------------------------------------

-- Builds tram line rec (see AddOns; its settings) on what's built, among roads R (see TramRoutes) and lines (every tram line
-- there is, by id): a Model named TramLine (unparented), its part counts, and its way (see Trams.way); nil and why not. What
-- it lies on (rec.on) and its level are kept in it. Everything's in the world's frame. on (optional): what it's laid on, as
-- Trams.ground says it (a preview's: see StopPreview).
function Trams.build(rec: any, R: any, lines: any, on: any?): (any, any, any)
	local G = on or Trams.ground()
	-- (its points with the roads they're on, wherever those now are)
	rec.points = R.carried(rec.points, rec.at, rec.moved)
	local W, why = Trams.way(rec, R, G)
	if not W then
		return nil, why, nil
	end
	rec.at, rec.moved = W.at, nil
	local under, seen, length = {}, {}, 0
	for _, l in W.legs do
		length += math.abs(l.s1 - l.s0)
		if not seen[l.id] then
			seen[l.id] = true
			table.insert(under, l.id)
		end
	end
	rec.on, W.length = under, length
	rec.level = Trams.level(rec, lines)
	local model = Instance.new("Model")
	model.Name = "TramLine"
	local stats: any = { rail = 0, groove = 0, paving = 0, wires = 0, total = 0 }
	withSettings(rec.settings, function()
		local gauge, rw = math.max(S.TramGauge, 1), math.clamp(S.TramRailWidth, 0.05, 2)
		-- (a hair higher than the lines it shares a street with: where they lie on one another nothing flickers)
		local over = 0.003 * (tonumber(rec.level) or 0)
		-- (as closely as the points it's given, which keep to the road: see onto)
		local function lay(line: { any }, strips: { any }): number
			return Rails.sweep(model, line, false, strips, nil, { tol = 0.004 })
		end
		local ends = {}
		for i, t in W.tracks do
			t.line = lineOf(onto(G, t.pts, 0))
			for _, e in { -1, 1 } do
				local line = onto(G, beside(t.pts, e * (gauge + rw) / 2), over)
				stats.rail += lay(line, { strip("TramRail", "TramRail", -rw / 2, rw / 2, RAIL, -0.1) })
				local a, b = -e * rw / 2, -e * (rw / 2 + WIDE)
				stats.groove += lay(line, { strip("TramGroove", "TramGroove", math.min(a, b), math.max(a, b), GROOVE, -0.1) })
			end
			ends[i] = { t.pts[1], t.pts[#t.pts] }
		end
		if S.TramPaving ~= "None" then
			local reach = gauge / 2 + rw + BESIDE
			local function pave(pts: { any }, x: number)
				-- (level across: none where the road's banked)
				local line = onto(G, pts, over)
				local first = 1
				for k = 1, #line - 1 do
					local mid = (line[k] + line[k + 1]) / 2
					local r = flat(line[k + 1] - line[k]).Unit:Cross(Vector3.yAxis)
					local a, b = G.at(mid - r * (x * 0.8), mid.Y), G.at(mid + r * (x * 0.8), mid.Y)
					if a and b and math.abs(a - b) > 0.12 then
						if k > first then
							stats.paving += lay(table.move(line, first, k, 1, {}), { strip("TramPaving", "TramPaving", -x, x, PAVED, -0.1) })
						end
						first = k + 1
					end
				end
				if first < #line then
					stats.paving += lay(table.move(line, first, #line, 1, {}), { strip("TramPaving", "TramPaving", -x, x, PAVED, -0.1) })
				end
			end
			for _, t in W.tracks do
				pave(t.pts, reach)
			end
			if S.TramPaving == "Across Both Tracks" and #W.tracks == 2 then
				-- (and between them, where they lie side by side)
				local other = lineOf(W.tracks[2].pts)
				local mids, wide = {}, {}
				local function flush()
					if #mids >= 2 then
						local x = 0
						for _, w in wide do
							x += w / #wide
						end
						if x > 0.3 then
							pave(mids, x)
						end
					end
					mids, wide = {}, {}
				end
				local L = lineOf(W.tracks[1].pts)
				local before = nil
				for u = 0, L.total, 3 do
					local p, d = along(L, u)
					local q = along(other, nearestOn(other, p))
					local v = flat(q - p)
					local gap = v.Magnitude - 2 * reach
					local square = v.Magnitude > 0.1 and math.abs(v.Unit:Dot(flat(d).Unit)) < 0.05
					if square and gap > 0.3 and gap < 10 and (before == nil or math.abs(gap - before) < 0.1) then
						table.insert(mids, (p + q) / 2)
						table.insert(wide, gap / 2 + 0.05)
						before = gap
					else
						flush()
						before = nil
					end
				end
				flush()
			end
		end
		if S.TramWires ~= "None" then
			local holder = Instance.new("Model")
			holder.Name = "OverheadWires"
			stats.wires = wires(holder, W, G, rec.settings)
			if stats.wires > 0 then
				holder.Parent = model
			end
		end
	end)
	stats.total = stats.rail + stats.groove + stats.paving + stats.wires
	-- (where it starts and finishes, for a railway to go on from: the middle between its tracks at their rails' top, the way
	-- the line runs there, and how far out each lies. See Switches)
	rec.ends = {}
	local loop = #W.legs == 1 and W.legs[1].all and R.ctx(W.legs[1].id).hp.closed
	for _, e in if loop then {} else { "start", "finish" } do
		local sum, d = Vector3.zero, Vector3.zero
		local at = {}
		for i, t in W.tracks do
			local pts = t.line.pts
			local p, v = if e == "start" then pts[1] else pts[#pts], if e == "start" then pts[2] - pts[1] else pts[#pts] - pts[#pts - 1]
			at[i] = p
			sum, d = sum + p / #W.tracks, d + v.Unit
		end
		d = d.Unit
		local half = if #at == 2 then flat(at[2] - at[1]).Magnitude / 2 else 0
		rec.ends[e] = { p = { sum.X, sum.Y + RAIL, sum.Z }, d = { d.X, d.Y, d.Z }, half = half }
	end
	return model, stats, W
end

-- Which level (see Trams.build) line rec lies at: the lowest none of the lines sharing a road with it has.
function Trams.level(rec: any, lines: any): number
	local mine, taken = {}, {}
	for _, id in rec.on or {} do
		mine[id] = true
	end
	for id, o in lines do
		if id ~= rec.id then
			for _, road in o.on or {} do
				if mine[road] then
					taken[tonumber(o.level) or 0] = true
				end
			end
		end
	end
	local level = 0
	while taken[level] and level < 4 do
		level += 1
	end
	return level
end

-- Settings `set` as a tram line keeps them: a copy.
function Trams.settings(set: any): any
	local out = {}
	for _, k in Config.RAIL.TRAM_KEYS do
		local v = set[k]
		if v == nil then
			v = DEFAULTS[k]
		end
		out[k] = if type(v) == "table" then table.clone(v) else v
	end
	return out
end

-- Union Parts, for a line whose rails are to be merged (see Materials.unionFilter).
function Trams.unite(model: any, set: any): (number, number)
	if get(set, "TracksAs") ~= "Union" then
		return 0, 0
	end
	return Materials.unionModel(model, nil, function(p: any): boolean
		return p.Name == "TramRail" or p.Name == "TramGroove" or p.Name == "TramPaving"
	end)
end

return Trams
