--[[
	Stops: Stations, tram stops and bus stops (Build: Station, Tram Stop, Bus Stop; the Stations / Stops tab), each a record of
	its own (see AddOns) by a railway track, a tram line or a road, placed by a click and laid again whenever that is built
	again. Where each goes: StopSites. A station has a platform along either side of its track (or between two of them): a floor
	on walls down to the ground, or on columns where that's far below, a line along its edge, ramps or stairs at its ends,
	railings, shelters or a canopy, benches, lamps and the station's name. A tram stop has a low one beside each track, out to the
	curb or as an island in the road. A bus stop stands on the sidewalk, or on a pad of its own: a sign, a shelter, a bench, and
	(Bus Stop Marking) a box on the road.
]]

local Config = require(script.Parent.Config)
local CrossingGear = require(script.Parent.CrossingGear)
local Lanes = require(script.Parent.Lanes)
local Rails = require(script.Parent.Rails)
local RoadData = require(script.Parent.RoadData)
local StopParts = require(script.Parent.StopParts)
local StopSites = require(script.Parent.StopSites)
local TramRoutes = require(script.Parent.TramRoutes)
local CustomMaterials = require(script.Parent.CustomMaterials)

local DEFAULTS = Config.DEFAULTS
local RAIL = Config.RAIL
local S = Config.S
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local withSettings = RoadData.withSettings
local lineOf, lineAlong = TramRoutes.lineOf, TramRoutes.along
local get, number = StopSites.get, StopSites.number

local Stops: any = {}

local CONCRETE, METAL, PLASTIC = Enum.Material.Concrete, Enum.Material.Metal, Enum.Material.SmoothPlastic
local WALL, PALE, YELLOW = { 124, 122, 117 }, { 226, 226, 221 }, { 240, 190, 44 }
-- how thick a platform's floor is; how high a canopy's roof is over it
local SLAB, CANOPY = 0.7, 11.5

-- What each kind of stop is: the settings kept with it, and its model's name.
Stops.KINDS = {
	Station = { keys = RAIL.STATION_KEYS, model = "Station" },
	["Tram Stop"] = { keys = RAIL.TRAM_STOP_KEYS, model = "TramStop" },
	["Bus Stop"] = { keys = RAIL.BUS_STOP_KEYS, model = "BusStop" },
}

-- Settings `set` as a stop of kind `what` keeps them: a copy.
function Stops.settings(what: string, set: any): any
	local out = {}
	for _, k in Stops.KINDS[what].keys do
		local v = set[k]
		if v == nil then
			v = DEFAULTS[k]
		end
		out[k] = if type(v) == "table" then table.clone(v) else v
	end
	return out
end

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end

-- A strip from x0 to x1 across a line (either way round), its top and bottom over it, in a color and material of its own (color
-- nil: a platform's floor's, Stop Floor Material and Color).
local function strip(name: string, color: any, material: any, x0: number, x1: number, top: number, bottom: number, solid: boolean?): any
	local st = Rails.strip(name, "Beam", math.min(x0, x1), math.max(x0, x1), top, bottom)
	local p = st.base
	if color then
		p.Color, p.Material = toColor(color), material
	else
		Materials.paint(p, "StopFloorMaterial")
		p.Color = toColor(S.StopFloorColor)
	end
	p.CastShadow = solid ~= false
	p.CanCollide = solid ~= false
	return st
end

--------------------------------------------------------------------------------
-- Platforms
--------------------------------------------------------------------------------

-- Platform p (see StopSites) into parent: its floor, walls or columns, edge line (edge: see StopEdge), ends and railings (back:
-- along its back; ends: across those with no way down). Returns the part count.
local function platform(parent: any, p: any, look: any, edge: string, back: boolean, ends: boolean): number
	local made = 0
	local e = if p.x1 > p.x0 then 1 else -1
	local x0, x1 = p.x0, p.x1
	local function sweep(line: { any }, list: { any })
		made += Rails.sweep(parent, line, false, list, true)
	end
	sweep(p.line, { strip("StopPlatform", nil, nil, x0, x1, 0, -SLAB) })
	-- (its walls, a little under its floor's edges)
	local w0, w1 = x0 + e * 0.35, if p.between then x1 - e * 0.35 else x1 - e * 0.15
	if p.columns then
		sweep(p.line, { strip("StopBase", WALL, CONCRETE, x0 + e * 0.6, x1 - e * 0.6, -SLAB + 0.01, -SLAB - 1) })
		local K = StopParts.kit(parent, CFrame.identity)
		for _, c in p.columns do
			local top = c.at.Y - SLAB - 0.9
			if top - c.low > 0.5 then
				K.rod("StopColumn", c.at.X, (top + c.low - 0.6) / 2, c.at.Z, 1.3, top - c.low + 0.6, WALL, CONCRETE)
				K.rod("StopColumn", c.at.X, c.low + 0.15, c.at.Z, 2.2, 0.6, WALL, CONCRETE)
			end
		end
		made += K.made
	elseif p.down > SLAB then
		sweep(p.line, { strip("StopBase", WALL, CONCRETE, w0, w1, -SLAB + 0.01, -p.down) })
	end
	-- (the line along each edge a train or a tram stops at)
	for _, at in if p.between then { { x0, e }, { x1, -e } } else { { x0, e } } do
		local x, way = at[1], at[2]
		if edge == "Tactile Paving" then
			sweep(p.line, { strip("StopEdge", YELLOW, Enum.Material.DiamondPlate, x + way * 1, x + way * 2.2, 0.03, -0.1, false) })
		elseif edge ~= "None" then
			sweep(p.line, { strip("StopEdge", if edge == "White Line" then PALE else YELLOW, PLASTIC, x + way * 1.4, x + way * 1.85, 0.02, -0.1, false) })
		end
		sweep(p.line, { strip("StopEdge", PALE, CONCRETE, x + way * 0.02, x + way * 0.4, 0.015, -0.1, false) })
	end
	-- its ends
	local n = #p.line
	local function across(at: any, d: any, x: number): any
		return at + flat(d).Unit:Cross(Vector3.yAxis) * x
	end
	for _, name in { "start", "finish" } do
		local info = p.ends[name]
		local on = if name == "start" then p.before else p.after
		local at = if name == "start" then p.line[1] else p.line[n]
		local d = if name == "start" then p.line[1] - p.line[2] else p.line[n] - p.line[n - 1]
		-- (across it as one leaves the platform there)
		local s = if name == "start" then -1 else 1
		local a, b = s * (x0 + e * 0.5), s * x1
		if info.kind == "Ramps" then
			-- (bending where the platform's line on past its end does, from the way that ends)
			local L = lineOf(on)
			local function down(far: number): { any }
				local pts = TramRoutes.part(L, 0, far)
				-- (level as far as a bend right past the platform's end: inside that there's next to no way to fall it)
				local first = if #pts > 2 then flat(pts[2] - pts[1]).Magnitude else 0
				first = if first < 2 then first else 0
				local gone = 0
				for i, q in pts do
					gone += if i > 1 then flat(q - pts[i - 1]).Magnitude else 0
					pts[i] = Vector3.new(q.X, at.Y - info.drop * math.clamp((gone - first) / (info.run - first), 0, 1), q.Z)
				end
				return pts
			end
			made += Rails.sweep(parent, down(info.run), false, { strip("StopRamp", nil, nil, a, b, 0, -info.drop - 0.8) }, true)
			if back and info.drop > 1.2 then
				-- (its railing: down to where it's no higher than a step)
				local rail = down(info.run * (1 - 0.8 / info.drop))
				local side = {}
				for i, q in rail do
					local dir = if i < #rail then rail[i + 1] - q else q - rail[i - 1]
					side[i] = across(if i == 1 then q + flat(dir).Unit * 0.05 else q, dir, b - s * e * 0.3)
				end
				made += StopParts.railing(parent, look, side)
			end
		elseif info.kind == "Stairs" then
			local fr = CFrame.lookAt(across(at, d, (a + b) / 2), across(at, d, (a + b) / 2) + flat(d))
			local K = StopParts.kit(parent, fr)
			for i = 1, info.steps do
				-- (each a block down to the ground: the last one at it)
				local top = -info.drop * i / (info.steps + 1)
				local deep = info.drop + top + 0.5
				K.block("StopStep", 0, top - deep / 2, -(i - 0.5) * StopSites.TREAD, math.abs(b - a), deep, StopSites.TREAD, S.StopFloorColor, CONCRETE)
			end
			made += K.made
		elseif ends then
			-- (to the corner post of the one along its back)
			made += StopParts.railing(parent, look,
				{ across(at, d, a + s * e * 0.6) - flat(d).Unit * 0.3, across(at, d, b - s * e * 0.3) - flat(d).Unit * 0.3 }, back and not p.between)
		end
	end
	if back and not p.between then
		local rail = {}
		for i, q in p.line do
			local dir = if i < n then p.line[i + 1] - q else q - p.line[i - 1]
			local inset = if i == 1 then flat(dir).Unit * 0.3 elseif i == n then flat(dir).Unit * -0.3 else Vector3.zero
			table.insert(rail, across(q + inset, dir, x1 - e * 0.3))
		end
		-- (as few points as it bends by)
		local kept = { rail[1] }
		for i = 2, #rail - 1 do
			local u, v = rail[i] - kept[#kept], rail[i + 1] - rail[i]
			if u.Magnitude > 0.5 and u.Unit:Dot(v.Unit) < 0.99995 then
				table.insert(kept, rail[i])
			end
		end
		table.insert(kept, rail[#rail])
		made += StopParts.railing(parent, look, kept)
	end
	return made
end

-- Where furniture goes along a line `total` studs long: Place.at(want, half, x, deep): the nearest place to `want` with room for
-- `half` studs either side of it, clear of what's been put there already, and of what else stands there (busy: its middle x out,
-- `deep` across), taken; nil where there's none within 16 studs. frame(d, x): the frame it stands in d along the line, x out.
local function placing(total: number, frame: (number, number) -> any, busy: (number, number, number, number) -> boolean): any
	local taken: { any } = {}
	local P: any = {}
	-- (how long a stud of the line is x out from it round d: shorter inside a bend)
	local function long(d: number, x: number): number
		local a, b = math.max(d - 4, 0), math.min(d + 4, total)
		return math.clamp((frame(b, x).Position - frame(a, x).Position).Magnitude / math.max(b - a, 1), 0.3, 1)
	end
	-- (whether two of them, each { cf, x, z (half its size across and along) }, lie clear of one another in plan)
	local function apart(a: any, b: any): boolean
		local v = b.cf.Position - a.cf.Position
		for _, axis in { a.cf.XVector, a.cf.ZVector, b.cf.XVector, b.cf.ZVector } do
			local reach = 0
			for _, o in { a, b } do
				reach += math.abs(o.cf.XVector:Dot(axis)) * o.x + math.abs(o.cf.ZVector:Dot(axis)) * o.z
			end
			if math.abs(v:Dot(axis)) >= reach then
				return true
			end
		end
		return false
	end
	function P.at(want: number, size: number, x: number, deep: number): number?
		for try = 0, 16 do
			local d = want + (if try % 2 == 1 then 1 else -1) * math.ceil(try / 2) * 2
			local on = math.clamp(d, 0, total)
			local half = size / long(on, x)
			local one: any = { lo = d - half, hi = d + half, cf = frame(on, x), x = deep / 2, z = size }
			local fits = one.lo >= 0.6 and one.hi <= total - 0.6
			for _, t in taken do
				fits = fits and (one.hi < t.lo or one.lo > t.hi) and apart(one, t)
			end
			if fits and not busy(d, size, x, deep) then
				table.insert(taken, one)
				return d
			end
		end
		return nil
	end
	return P
end

-- Whether anything stands in the box `size` big at cf, but `ours` (models, and what's in them; nil: nothing's looked for).
local function crowded(cf: any, size: any, ours: { any }?): boolean
	if not ours then
		return false
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ours
	for _, p in workspace:GetPartBoundsInBox(cf, size, params) do
		if not p:IsA("Terrain") and p.Transparency < 1 then
			return true
		end
	end
	return false
end

-- A platform's furniture into parent: o = { shelters (how many), canopy, long, bench (in them, and between), lamps, name, boards,
-- sign (BUS or TRAM: a stop's sign at its front end), front (which end that is: 1 or -1), ours (see crowded) }. Returns the part count.
local function furnish(parent: any, p: any, look: any, o: any): number
	local made = 0
	local L = lineOf(p.line)
	local e = if p.x1 > p.x0 then 1 else -1
	local wide = math.abs(p.x1 - p.x0)
	-- (a frame on its floor, d along it and x out from its track's middle: x to its front, y up)
	local function frame(d: number, x: number): any
		local q, dir = lineAlong(L, d)
		local r = flat(dir).Unit:Cross(Vector3.yAxis)
		local toFront = r * -e
		return CFrame.fromMatrix(q + r * x, toFront, Vector3.yAxis, toFront:Cross(Vector3.yAxis))
	end
	local both = p.between == true
	local mid = (p.x0 + p.x1) / 2
	local function at(from: number): number
		-- (`from` studs in from its back; down the middle of one between tracks)
		return if both then mid else p.x1 - e * from
	end
	local place = placing(L.total, frame, function(d: number, half: number, x: number, deep: number): boolean
		return crowded(frame(d, x) * CFrame.new(0, 5, 0), Vector3.new(deep, 9, 2 * half), o.ours)
	end)
	if o.canopy then
		-- (a roof all along it, on columns)
		local n = math.max(math.ceil((L.total - 8) / 24), 1)
		local x = at(if both then 0 else math.min(wide * 0.3, 4))
		for i = 0, n do
			local d = 4 + (L.total - 8) * i / n
			local K = StopParts.kit(parent, frame(d, x))
			K.rod("CanopyPost", 0, CANOPY / 2, 0, 0.6, CANOPY, look.frame, METAL)
			K.block("CanopyBeam", 0, CANOPY - 0.2, 0, wide - 2.2, 0.4, 0.4, look.frame, METAL)
			made += K.made
			place.at(d, 0.8, x, 0.6)
		end
		local a, b = p.x0 + e * 1, if both then p.x1 - e * 1 else p.x1 + e * 0.3
		made += Rails.sweep(parent, p.line, false, { strip("CanopyRoof", look.roof, METAL, a, b, CANOPY + 0.35, CANOPY) }, true)
		for _, edgeAt in { a, b } do
			local out = if edgeAt == a then -e else e
			made += Rails.sweep(parent, p.line, false, { strip("CanopyRoof", look.frame, METAL, edgeAt, edgeAt + out * 0.12, CANOPY + 0.5, CANOPY - 0.25) }, true)
		end
		if o.lamps then
			local m = math.max(math.ceil(L.total / 24), 1)
			for i = 0, m - 1 do
				local K = StopParts.kit(parent, frame(L.total * (i + 0.5) / m, mid))
				StopParts.light(K, look, 0, CANOPY - 0.15, 0, 0.7, 5)
				made += K.made
			end
		end
	end
	local deep = math.min(if both then wide - 4.5 else wide - 3.6, if both then 6.5 else 5.5)
	if o.shelters > 0 and deep >= 2.2 then
		local long = math.min(o.long, L.total - 3)
		for i = 1, o.shelters do
			local x = if both then mid else p.x1 - e * (deep / 2 + 0.75)
			local d = place.at(L.total * (i - 0.5) / o.shelters, long / 2 + 0.8, x, deep + 1.2)
			if d then
				local K = StopParts.kit(parent, frame(d, x))
				StopParts.shelter(K, look, long, deep, o.bench, o.name, both)
				made += K.made
			end
		end
	end
	if o.sign then
		local x = if both then mid else p.x1 - e * math.min(1.2, wide / 3)
		local d = place.at(if o.front > 0 then L.total - 2.5 else 2.5, 0.7, x, 1)
		if d then
			local K = StopParts.kit(parent, frame(d, x))
			StopParts.sign(K, look, 0, 0, o.sign, o.name or "")
			made += K.made
		end
	end
	if o.boards and o.name and o.name ~= "" then
		local n = math.clamp(math.round(L.total / 60), 1, 8)
		local half = math.clamp(0.95 * #o.name + 1.6, 5, 16) / 2
		for i = 1, n do
			local d = place.at(L.total * (i - 0.5) / n + (if o.shelters % 2 == n % 2 then L.total / (2 * n) - half - 3 else 0), half,
				at(if both then 0 else 1.1), 0.6)
			if d then
				local K = StopParts.kit(parent, frame(d, at(if both then 0 else 1.1)))
				StopParts.board(K, look, 0, 0, o.name)
				made += K.made
			end
		end
	end
	if o.lamps and not o.canopy then
		local n = math.max(math.ceil(L.total / 32), 1)
		for i = 1, n do
			local d = place.at(L.total * (i - 0.5) / n, 0.8, at(if both then 0 else 1.1), 0.8)
			if d then
				local K = StopParts.kit(parent, frame(d, at(if both then 0 else 1.1)))
				StopParts.lamp(K, look, 0, 0, 12, both)
				made += K.made
			end
		end
	end
	if o.bench then
		local n = math.floor(L.total / 36)
		for i = 1, n do
			local d = place.at(L.total * (i - 0.5) / n + 5, 3, at(if both then 0 else 1.7), 1.6)
			if d then
				local K = StopParts.kit(parent, frame(d, at(if both then 0 else 1.7)))
				StopParts.bench(K, look, if both then 0.9 else 0, 0, 5)
				if both then
					local other = StopParts.kit(parent, frame(d, mid) * CFrame.Angles(0, math.pi, 0))
					StopParts.bench(other, look, 0.9, 0, 5)
					made += other.made
				end
				made += K.made
			end
		end
	end
	return made
end

--------------------------------------------------------------------------------
-- The three kinds
--------------------------------------------------------------------------------

local builders: any = {}

function builders.Station(model: any, extras: any, plan: any, set: any, ours: { any }?): string
	local look = StopParts.look(set)
	local roof = get(set, "StationRoof")
	local name = get(set, "StationName")
	for _, p in plan.platforms do
		platform(model, p, look, get(set, "StationEdge"), get(set, "StationRailing") == true, get(set, "StationRailing") == true)
		furnish(extras, p, look, {
			shelters = if roof == "Shelters" then math.round(number(set, "StationShelters", 0, 40)) else 0, canopy = roof == "Canopy",
			long = number(set, "StopShelterLength", 5, 60), bench = get(set, "StationBenches") == true, lamps = get(set, "StationLights") == true,
			name = if get(set, "StationSigns") == true then name else nil, boards = get(set, "StationSigns") == true, front = 1, ours = ours,
		})
	end
	return string.format("%d platform%s %d studs long", #plan.platforms, if #plan.platforms == 1 then "" else "s", math.round(plan.s1 - plan.s0))
end

builders["Tram Stop"] = function(model: any, extras: any, plan: any, set: any, ours: { any }?): string
	local look = StopParts.look(set)
	local islands = 0
	for _, p in plan.platforms do
		platform(model, p, look, get(set, "TramStopEdge"), p.island and get(set, "TramStopRailing") == true, false)
		islands += if p.island then 1 else 0
		furnish(extras, p, look, {
			shelters = if get(set, "TramStopShelter") == true then 1 else 0, long = number(set, "StopShelterLength", 5, 60),
			bench = get(set, "TramStopBench") == true, lamps = false, name = get(set, "TramStopName"), boards = false,
			sign = "TRAM", front = p.front, ours = ours,
		})
	end
	return string.format("%d platform%s %d studs long%s", #plan.platforms, if #plan.platforms == 1 then "" else "s",
		math.round(number(set, "TramStopLength", 8, 600)), if islands > 0 then ", in the road beside the tracks" else ", out to the curb")
end

builders["Bus Stop"] = function(model: any, extras: any, plan: any, set: any, ours: { any }?, W: any): string
	local look = StopParts.look(set)
	local c, G, side, dir = plan.c, W.G, plan.side, plan.dir
	if plan.pad then
		platform(model, plan.pad, look, "None", false, false)
	end
	local name = get(set, "BusStopName")
	-- (a frame `x` studs out from the road's middle, d along it from the stop's: x to the road, y up, on what's there)
	local pads = if plan.pad then lineOf(plan.pad.line) else nil
	local function frame(d: number, x: number): any
		local s = plan.s + d
		local p, sg = c.hp.point(if c.hp.closed then s % c.hp.total else s)
		local r = flat(sg.r).Unit * side
		local q = p + r * x
		local near = W.R.height(c.rec.id, q) or p.Y
		local y = G.at(q, near) or near
		if pads and x > plan.edge + plan.walk - 0.1 then
			y = (lineAlong(pads, TramRoutes.nearestOn(pads, q))).Y
		end
		return CFrame.fromMatrix(Vector3.new(q.X, y, q.Z), -r, Vector3.yAxis, (-r):Cross(Vector3.yAxis))
	end
	local half = plan.long / 2
	-- (its shelter, moved along where something stands in its place)
	local at, skipped = nil, false
	if plan.front then
		local long = math.min(number(set, "StopShelterLength", 5, 60), plan.long - 5)
		if get(set, "BusStopShelter") == true and long >= 4 then
			local most = if plan.walk > 0 and plan.pad then 0 else math.max(half - long / 2 - 1, 0)
			for try = 0, 2 * math.floor(most / 2) do
				local d = -dir * math.min(4, most) + (if try % 2 == 1 then 1 else -1) * math.ceil(try / 2) * 2
				if math.abs(d) <= most + 0.01 or try == 0 then
					local fr = frame(d, plan.front + plan.deep / 2)
					if not crowded(fr * CFrame.new(0, 5, 0), Vector3.new(plan.deep, 8.6, long), ours) then
						at = d
						break
					end
				end
			end
			skipped = at == nil
			if at then
				local K = StopParts.kit(extras, frame(at, plan.front + plan.deep / 2))
				StopParts.shelter(K, look, long, plan.deep, get(set, "BusStopBench") == true, name)
			end
		end
	end
	if get(set, "BusStopBench") == true and not at then
		local x = if plan.walk > 0 then plan.edge + plan.walk - 1.6 else plan.edge + 6
		local K = StopParts.kit(extras, frame(0, x))
		StopParts.bench(K, look, 0, 0, 5)
	end
	-- (its sign at the end buses pull up to, by the curb)
	local K = StopParts.kit(extras, frame(dir * (half - 2), plan.edge + math.max(StopParts.signReach(look, name), 1) + 0.3))
	StopParts.sign(K, look, 0, 0, "BUS", name)
	-- (a box on the road beside it, in the lane by the curb)
	local marking = get(set, "BusStopMarking")
	local box = false
	if marking ~= "None" and not c.template then
		withSettings(c.rec.settings, function()
			local layout = c.layout
			local edge = Lanes.edgeLineAt(layout, side)
			local lw = math.max(c.lw or 0.5, 0.3)
			local a, b = edge - lw / 2 - 0.35, edge - math.min(layout.laneW, 12) + lw / 2 + 0.35
			if a - b > 3 then
				box = true
				local P = CrossingGear.painter(model, c, S.CenterColor, function(q: any): number
					return G.at(q, q.Y) or q.Y
				end)
				local s0, s1, w = plan.s - half, plan.s + half, 0.45
				P.strip({ s0, side * a }, { s1, side * a }, w, "BoxLine", 0)
				P.strip({ s0, side * b }, { s1, side * b }, w, "BoxLine", 0)
				for _, s in { s0 + w / 2, s1 - w / 2 } do
					P.strip({ s, side * (a - w / 2) }, { s, side * (b + w / 2) }, w, "BoxLine", 1)
				end
				if marking == "Box And Words" and plan.long > 24 then
					local wide = math.min((a - b) - 1.6, 8)
					P.word("STOP", plan.s + dir * 6.5, side * (a + b) / 2, dir, wide, 9)
					P.word("BUS", plan.s - dir * 6.5, side * (a + b) / 2, dir, wide * 0.8, 9)
				end
			end
		end)
	end
	return (if at then "with a shelter" elseif skipped then "without its shelter: something stands where that would go" else "with a sign")
		.. (if marking ~= "None" and not box then ", with no box: there's no lane for one" else "")
end

-- Builds stop rec (see AddOns; its settings) on what's there (W: see StopSites.world): a Model (unparented), its part counts and
-- what's said of it, and its plan; nil and why not.
function Stops.build(rec: any, W: any): (any, any, any)
	local find = if rec.name == "Station" then StopSites.station elseif rec.name == "Tram Stop" then StopSites.tram else StopSites.bus
	local plan, why = find(W, rec)
	if not plan then
		return nil, why, nil
	end
	rec.moved, rec.on = nil, { rec.host }
	local model = Instance.new("Model")
	model.Name = Stops.KINDS[rec.name].model
	local extras = Instance.new("Model")
	extras.Name = "StopFurniture"
	local ours = if W.sample then nil else { model, rec.model }
	local said = ""
	withSettings(rec.settings, function()
		said = builders[rec.name](model, extras, plan, rec.settings, ours, W)
	end)
	extras.Parent = model
	local total = 0
	for _, d in model:GetDescendants() do
		total += if d:IsA("BasePart") then 1 else 0
	end
	return model, { total = total, said = said .. (if plan.note then "; " .. plan.note else "") }, plan
end

return Stops
