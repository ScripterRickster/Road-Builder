--[[
	Signs: Road signs (Road Signs tab), each a record of its own (see AddOns, kind "sign") beside a road, laid again whenever that is: where one
	stands (Signs.build), and what's built there (see SignParts; or a model of your own, see OwnModels).

	A sign stands beside the road, Distance From Road off its pavement, on its sidewalk or the ground (or on an arm off a deck's side, where
	that's far below), and faces the traffic on its side; a do not enter sign by a one-way road whoever would drive in against its traffic; a one
	way sign the road, its arrow the way that goes. A stop, yield or do not enter sign put near a stop line belongs to that intersection, and stands
	by that line wherever it comes to lie. Where one stands is looked for on what's built, with rays (see StopSites.rays): the pavement's real
	edge, what's there to stand on, and whether anything is in its way; then a little along the road from there, up to ROOM studs.

	A speed camera is one of them (see CameraParts, CameraScript): it looks at a stretch of the lanes right before it, goes by its road's speed limit
	unless it has one of its own (Signs.limits keeps it so), and may have a sign on the way to it that warns of it.

	A model of your own stands as it is, on its lowest point, its pivot's front to who reads it. One for a one way sign has its arrow pointing to
	its reader's left: it's built as its mirror image where the road runs the other way.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local CameraParts = require(script.Parent.CameraParts)
local CameraScript = require(script.Parent.CameraScript)
local Driveways = require(script.Parent.Driveways)
local Furniture = require(script.Parent.Furniture)
local Lanes = require(script.Parent.Lanes)
local Mirror = require(script.Parent.Mirror)
local OwnModels = require(script.Parent.OwnModels)
local OwnStops = require(script.Parent.OwnStops)
local RoadData = require(script.Parent.RoadData)
local SignParts = require(script.Parent.SignParts)
local SignScript = require(script.Parent.SignScript)
local StopSites = require(script.Parent.StopSites)
local Street = require(script.Parent.Street)

local SIGNS = Config.SIGNS
local RAIL = Config.RAIL
local get, number = SignParts.get, SignParts.number

local Signs: any = {}

local STOP, YIELD, NO_ENTRY, ONE_WAY, REMINDER = "Stop Sign", "Yield Sign", "Do Not Enter Sign", "One Way Sign", "Speed Reminder Sign"
local CAMERA = "Speed Camera"
-- the model of your own each kind may be (see OwnModels), and those that belong to an intersection's stop line
local OWN = {
	[STOP] = "RoadStopSign", [YIELD] = "RoadYieldSign", ["Speed Limit Sign"] = "RoadSpeedSign", [REMINDER] = "RoadReminderSign",
	[NO_ENTRY] = "RoadNoEntrySign", [ONE_WAY] = "RoadOneWaySign", [CAMERA] = "RoadSpeedCamera",
}
local AT_LINE = { [STOP] = true, [YIELD] = true, [NO_ENTRY] = true }
-- how far along the road from where it's put it may be moved to find room; how far before a stop line one put there belongs to it
local ROOM, BEFORE = 12, 30
-- how far before a stop line a sign may stand to be seen, and where there's no room by the line at all; how far before a sign those who it's
-- for should see it from, and how high their eyes are
local LINE, BACK, SEEN, EYES = 6, 60, 60, 5
-- how far into an intersection one may be put that stands outside it, by its stop line or not; how far in front of or behind another sign one
-- stands at the least
local CORNER, APART = 40, 1.5
-- how far along the road it may be moved for nothing to hide it, and it to hide no other sign
local CLEAR = 20
-- how far before a speed camera what it looks at begins, and how long that is; the least its warning sign is before it where its road is too short, and
-- how far along the road that may be moved to find room
local POINTS, LONG, NEAREST, SHIFT = 15, 25, 30, 24
-- how far under the road the ground may lie: for its post to stand on it, and before the sign goes up with the road; how far over it
local DEEP, UNDER, RISES = 6, 2, 4
-- how far out from the road's own edge there may be more pavement (lanes added there), and how far past a slip lane it's looked for; how far one on
-- a median may reach out over the lanes
local WIDER, OUTER, OVER = 40, 34, 0.8

-- What of a road's own there is to stand on; what of it isn't (and what's said of that); and what stands on it, by its name.
local FLOOR, TAKEN, STANDS = {}, {
	CurbRamp = "a curb ramp is there", TactilePaving = "a curb ramp is there", Driveway = "a driveway is there",
}, {}
for _, name in { "Sidewalk", "Curb", "Median", "Refuge", "Island", "IslandCurb", "Platform", "BankFill", "BridgeDeck", "BridgeAbutment" } do
	FLOOR[name] = true
end
for _, name in { "Barrier", "Guardrail", "Post", "Blockout", "Bracket", "EndMarker", "LaneBarrier", "LanePost", "BikePost", "Separator", "WheelStop" } do
	STANDS[name] = true
end

local TRACK = "a railway track is there"

-- Settings `set` as a sign of kind `what` keeps them.
function Signs.settings(what: string, set: any): any
	return RAIL.keep(set, SIGNS.keysOf(what))
end

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end

--------------------------------------------------------------------------------
-- What's there
--------------------------------------------------------------------------------

-- What lies at a spot, and what's in the way there, for sign rec in world W: under(q, y): what's under plan point q beside a road y high there:
-- "road" (it's paved), "stands" (a barrier or something on it), "floor" (a sidewalk, a median), "ground", "taken" or "none" (nothing near), how
-- high that lies, the part, and why nothing can stand there; crowd(cf, size, at, but, close): why nothing can be in that box (nil: it's clear), or
-- (unless it may be close to them) right before or behind another sign; but: the part it stands on.
local function finder(rec: any, W: any): any
	local F: any = {}
	local Y = (W.rays or StopSites.rays)({ rec.model })
	-- (what a part is of: a road, a track, a stop, ...; found once)
	local known: { [any]: any } = {}
	local function of(inst: any): any
		local m = inst
		while m and m ~= workspace and not (m:GetAttribute(RoadData.DATA_ATTR) or m:GetAttribute(AddOns.ATTR)) do
			m = m.Parent
		end
		if not m or m == workspace then
			return nil
		end
		if known[m] == nil then
			local add = m:GetAttribute(AddOns.ATTR) ~= nil
			known[m] = { rec = if add then AddOns.read(m) else RoadData.readRoad(m), add = add }
		end
		return known[m]
	end
	local function called(owner: any, inst: any): string
		if owner and owner.add then
			local kind = owner.rec and owner.rec.kind
			return if kind == "tram" then "a tram line's pole"
				elseif kind == "light" then (if inst:FindFirstAncestor("WSignals") then "a warning sign" else "a traffic light")
				else "a " .. string.lower(owner.rec and owner.rec.name or "stop")
		end
		return if owner then "the road's " .. inst.Name else "'" .. inst.Name .. "'"
	end
	function F.under(q: any, y: number): (string, number?, any, string?)
		if W.sample then
			local top, _, paved = W.G.at(q, y)
			return if paved then "road" elseif top then "floor" else "ground", top or 0, nil, nil
		end
		local h, inst = Y.down(Vector3.new(q.X, y + RISES + 0.5, q.Z), RISES + 40)
		if not h or not inst then
			return "none", nil, nil, nil
		end
		local owner = of(inst)
		if not owner or not owner.rec then
			return "ground", h, inst, nil
		elseif owner.add then
			return "taken", h, inst, called(owner, inst) .. " is there"
		elseif owner.rec.track then
			return "taken", h, inst, TRACK
		elseif inst:FindFirstAncestor(Driveways.NAME) then
			return "taken", h, inst, TAKEN.Driveway
		elseif owner.rec.settings.Style == "Model Template" then
			-- (parts of any name: paved as wide as its deck is)
			local c = W.R.ctx(owner.rec.id)
			local pr = if c then c.hp.project(q) else nil
			return if pr and pr.dist <= c.W / 2 + 0.01 then "road" else "floor", h, inst, nil
		elseif TAKEN[inst.Name] then
			return "taken", h, inst, TAKEN[inst.Name]
		elseif FLOOR[inst.Name] then
			return "floor", h, inst, nil
		elseif STANDS[inst.Name] or string.match(inst.Name, "^Bridge") or inst:FindFirstAncestor("Tunnel") then
			return "stands", h, inst, called(owner, inst) .. " stands there"
		end
		return "road", h, inst, "there's road there"
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	-- (nor street furniture, which makes way for it: see Furniture.makeWay)
	local ours = Furniture.folders()
	table.insert(ours, rec.model)
	for _, name in { Config.POINTS_FOLDER, Config.TEMPLATES_FOLDER } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(ours, folder)
		end
	end
	params.FilterDescendantsInstances = ours
	-- (whether one of its kind stands within 4 studs of there already)
	function F.taken(at: any): boolean
		for _, one in if W.sample then {} else AddOns.stored("sign") do
			if one.name == rec.name and one.id ~= rec.id and one.model ~= rec.model and #one.points > 0 and (one.points[1] - at).Magnitude < 4 then
				return true
			end
		end
		return false
	end
	function F.crowd(cf: any, size: any, at: any, but: any, close: boolean?): string?
		if W.sample then
			return nil
		end
		for _, p in workspace:GetPartBoundsInBox(cf, size, params) do
			-- (street furniture makes way: see Furniture.makeWay)
			if p == but or p:IsA("Terrain") or p.Transparency >= 1 or Furniture.is(p) then
				continue
			end
			local owner = of(p)
			-- (one of its kind right there: the new one takes its place)
			if owner and owner.add and owner.rec and owner.rec.kind == "sign" and owner.rec.name == rec.name and (owner.rec.points[1] - at).Magnitude < 4 then
				continue
			end
			if (p.ClassName == "Part" and p.Shape == Enum.PartType.Block) or StopSites.reaches(p, cf, size) then
				return called(owner, p) .. " stands in its way there"
			end
		end
		-- (nor right before another sign, or right behind one)
		for _, p in if close then {} else workspace:GetPartBoundsInBox(cf, size + Vector3.new(0, 0, 2 * APART), params) do
			local owner = of(p)
			local its = if owner and owner.add then owner.rec else nil
			if its and p.Transparency < 1 and (if its.kind == "light" then p:FindFirstAncestor("WSignals") ~= nil
				else its.kind == "sign" and not (its.name == rec.name and (its.points[1] - at).Magnitude < 4)) then
				return called(owner, p) .. " stands there"
			end
		end
		return nil
	end
	-- (whether a level crossing's gate comes down in that box, right across the road)
	function F.gate(cf: any, size: any): boolean
		for _, p in if W.sample then {} else workspace:GetPartBoundsInBox(cf, size, params) do
			if p:FindFirstAncestor("LevelCrossing") and p:FindFirstAncestor("Gate") then
				return true
			end
		end
		return false
	end
	-- (whether someone at `from` sees what's at `to`, a stud or so before that)
	function F.sees(from: any, to: any): boolean
		if W.sample then
			return true
		end
		local v = to - from
		local but = RaycastParams.new()
		but.FilterType = Enum.RaycastFilterType.Exclude
		but.FilterDescendantsInstances = ours
		return workspace:Raycast(from, v * math.max(1 - 1 / math.max(v.Magnitude, 1), 0.1), but) == nil
	end
	-- (how far off a deck's side is from q, going the way `into`, that road's model being m)
	function F.side(q: any, into: any, m: any): number?
		local only = RaycastParams.new()
		only.FilterType = Enum.RaycastFilterType.Include
		only.FilterDescendantsInstances = { m }
		for _, down in { 0.5, 0.25, 0.9 } do
			local hit = if m then workspace:Raycast(q - Vector3.new(0, down, 0), into * 30, only) else nil
			if hit then
				return flat(hit.Position - q).Magnitude
			end
		end
		return nil
	end
	return F
end

--------------------------------------------------------------------------------
-- Where it stands
--------------------------------------------------------------------------------

-- (the way sign rec's traffic goes, level, as it's turned now; nil: it doesn't say)
local function lookOf(rec: any): any
	local at = if type(rec.at) == "table" then rec.at[1] else nil
	local look = if type(at) == "table" then at.look else nil
	if type(look) ~= "table" or type(look[1]) ~= "number" or type(look[2]) ~= "number" then
		return nil
	end
	local v = Vector3.new(look[1], 0, look[2])
	v = flat(if rec.turned then rec.turned:VectorToWorldSpace(v) else v)
	return if v.Magnitude > 0.01 then v.Unit else nil
end

-- The road sign rec, moved (or copied with its road) since it was built, is by now: the one it was put by, while it's beside that; else, of those
-- it's beside, the one that runs the way its traffic went (its own road's copy, where a whole intersection was copied), or else the nearest. R, recs:
-- the roads (see TramRoutes.new). nil: none.
function Signs.host(rec: any, R: any, recs: any): string?
	local p, look = rec.points[1], lookOf(rec)
	local gap = number(rec.settings, "SignGap", 0.5, 40)
	local best: string?, least = nil, math.huge
	for id, r in recs do
		local far = 60 + gap + 2 * (tonumber(r.settings.SidewalkWidth) or 0) + (tonumber(r.settings.Width) or Config.DEFAULTS.Width)
		local near = false
		for k, q in r.points do
			-- (by the box round each stretch of it, first)
			local o = r.points[k + 1] or q
			near = near or (p.X > math.min(q.X, o.X) - far and p.X < math.max(q.X, o.X) + far and p.Z > math.min(q.Z, o.Z) - far and p.Z < math.max(q.Z, o.Z) + far)
		end
		local c = if near and not r.ramp and not r.roundabout and #r.points >= 2 then R.ctx(id) else nil
		local pr = if c then c.hp.project(p) else nil
		if not pr or not pr.seg then
			continue
		end
		local off = pr.dist - c.W / 2 - (tonumber(c.sidewalkW) or 0)
		local up = math.abs(pr.foot.Y - p.Y)
		if off > gap + 12 or up > 8 + (tonumber(c.slack) or 0) then
			continue
		elseif id == rec.host then
			return id
		end
		local cost = math.max(off, 0) + 2 * up + (if look then 60 * (1 - math.abs(flat(select(2, c.hp.point(pr.s)).d).Unit:Dot(look))) else 0)
		if cost < least or (cost == least and best and id < best) then
			best, least = id, cost
		end
	end
	return best
end

-- Where sign rec counts for traffic (as rec.at[1]: { id, s, dir, to }), wherever it stands now; nil: by no road.
function Signs.now(rec: any, R: any, recs: any): any
	local at = if type(rec.at) == "table" then rec.at[1] else nil
	if type(at) ~= "table" or not rec.moved then
		return at
	end
	local host = Signs.host(rec, R, recs)
	local c = if host then R.ctx(host) else nil
	if not host or not c then
		return nil
	end
	local pr, look = c.hp.project(rec.points[1]), lookOf(rec)
	local along = if look then flat(select(2, c.hp.point(pr.s)).d):Dot(look) else 0
	local dir = if c.twoWay == false then (if at.dir == -1 then -1 else 1)
		elseif math.abs(along) > 0.3 then (if along > 0 then 1 else -1)
		else (if pr.lateral >= 0 then 1 else -1) * Mirror.hand(c.rec.settings)
	return { id = host, s = pr.s, dir = dir }
end

-- The intersections there may be by s along road c, and those of the roads `ids` (as W finds them: see AddOnBuild).
local function sitesBy(W: any, rec: any, c: any, s: number, ids: { string }?): { any }
	if W.sample then
		return {}
	end
	local near = ids ~= nil
	for _, m in if W.R.meets then W.R.meets(rec.host) else {} do
		local o = W.R.ctx(m.other)
		local off = math.abs(m.s - s)
		off = if c.hp.closed then math.min(off, c.hp.total - off) else off
		near = near or off < 150 + (if o then o.W / 2 else 0)
	end
	if not near then
		return {}
	elseif W.sites then
		local all = { [rec.host] = true }
		for _, id in ids or {} do
			all[id] = true
		end
		return W.sites(all)
	end
	local one = if W.site then W.site(rec) else nil
	return if one then { one } else {}
end

-- How a sign's plate lies in the frame it's built in: { lo, hi (the box round it, over its post's foot), post (how thick that is), low (how
-- high the plate's lowest edge is), own (the model it is) }.
local function shapeOf(what: string, set: any): any
	local own = OwnModels.of(OWN[what], set)
	if own then
		local lo, hi = own.lo, own.hi
		return { lo = lo, hi = hi, low = 0.4, own = own, post = 0.3 }
	end
	local z = SignParts.size(what, set)
	return { lo = Vector3.new(-z.half, 0, -z.front), hi = Vector3.new(z.half, z.top, z.back), low = z.low, post = z.post }
end

-- What finds a spot for sign rec beside road c, its plate as `shape` has it (see shapeOf), `gap` studs off the pavement: { first, about, second,
-- along, apart (see there), F (see finder), spans (the intersections it's to keep out of: { where along the road each begins, which way from there it
-- lies, how far it goes }), held (what else along the road it can't stand by: { s, side, half (how far either way of s), why }), also (optional: why
-- it can't stand at a point all the same) }. A spot: { frame (its own: see SignParts), y (how high its foot is), up (how much higher than its height
-- has it), foot (how far its post goes on down), base (it stands on something laid), reach (how far off a deck's side it hangs, if it does), s,
-- side, dir (as rec.at has them), toward (see SignParts.arm), arrow }.
local function placer(rec: any, W: any, c: any, shape: any, gap: number): any
	local what, hp = rec.name, c.hp
	local R, F = W.R, finder(rec, W)
	local hand = Mirror.hand(c.rec.settings)
	local oneWay = c.twoWay == false
	local flatways = what == ONE_WAY
	-- (how much of the road's length it takes up)
	local room = (if flatways then math.max(-shape.lo.X, shape.hi.X) else 0.5) + 0.2
	local Q: any = { F = F, spans = {}, held = {} }

	-- (s on the road; how far along it a is past b)
	local function along(s: number): number
		return if hp.closed then s % hp.total else math.clamp(s, 0, hp.total)
	end
	local function apart(a: number, b: number): number
		local d = a - b
		return if hp.closed then (d + hp.total / 2) % hp.total - hp.total / 2 else d
	end
	-- (why nothing can stand by the road there, whatever's built there)
	local function shut(s: number, side: number, atLine: boolean): string?
		for _, z in if R.shut then R.shut(rec.host) else {} do
			if s > z[1] and s < z[2] then
				return "a roundabout is there"
			end
		end
		for _, z in if atLine then {} else Q.spans do
			local d = apart(s, z[1])
			if d * z[2] > 0 and math.abs(d) < z[3] then
				return "an intersection is there"
			end
		end
		for _, z in Q.held do
			if z.side == side and math.abs(apart(s, z.s)) < z.half then
				return z.why
			end
		end
		for _, d in Driveways.taken(c, side) do
			for lap = if hp.closed then -1 else 0, if hp.closed then 1 else 0 do
				if s + lap * hp.total > d[1] - room - 1 and s + lap * hp.total < d[2] + room + 1 then
					return TAKEN.Driveway
				end
			end
		end
		return Street.inWay(c, s - room - 0.5, s + room + 0.5)
	end
	-- (the pavement's edge out from `at`, on the road's middle, the way `out`, y high there; nil: it goes on and on)
	local function edgeBy(at: any, out: any, y: number): number?
		local own = c.W / 2
		if (W.sample and not W.looked) or c.template then
			return own
		end
		local function paved(x: number): boolean
			local kind, h = F.under(at + out * x, y)
			return (kind == "road" and math.abs((h :: number) - y) < 1.5) or (kind == "stands" and (h :: number) > y - 1.5)
		end
		local a, b = own - 0.3, own - 0.3
		if paved(a) then
			repeat
				a, b = b, b + (if b < own then 0.5 else 1)
			until b > own + WIDER or not paved(b)
			if b > own + WIDER then
				return nil
			end
		else
			repeat
				b, a = a, a - 0.5
			until a < own - 6 or paved(a)
			if a < own - 6 then
				return own
			end
		end
		for _ = 1, 7 do
			local mid = (a + b) / 2
			if paved(mid) then
				a = mid
			else
				b = mid
			end
		end
		-- (the road is as wide as it's set, whatever stands along its edge)
		local edge = (a + b) / 2
		return if math.abs(edge - own) < 0.03 or (edge < own and edge > own - 0.31) then own else edge
	end

	-- One spot: s along the road, on `side` of it, for traffic going the way dir; more: how much further out than Distance From Road; middle: on
	-- its median, that far out from the road's middle to its right; close: other signs may stand right by it.
	local function try(s: number, side: number, dir: number, atLine: boolean, more: number, middle: number?, close: boolean?): (any, string?)
		if not hp.closed and (s < room or s > hp.total - room) then
			return nil, "the road ends there"
		end
		local why = if middle then Street.inWay(c, s - room, s + room) else shut(s, side, atLine)
		if why then
			return nil, why
		end
		local at, sg = hp.point(along(s))
		local d, r = flat(sg.d).Unit, flat(sg.r).Unit
		local out, look = r * side, d * dir
		local y = (R.height and R.height(rec.host, at + out * (c.W / 2), c.W / 2)) or at.Y
		do
			-- (as it's built: risen to a level crossing, say)
			local on, h1 = F.under(at + out * (c.W / 2 - 0.6), y)
			y = if on == "road" and h1 and math.abs(h1 - y) < RISES then h1 else y
		end
		if F.gate(CFrame.lookAt(at, at + d) + Vector3.new(0, 5, 0), Vector3.new(c.W + 40, 8, 2 * room + 1)) then
			return nil, "a level crossing's gate comes down there"
		end
		-- (who reads it is on the -z side: the traffic coming, or the road; one on a median, the lanes it's for)
		local facing = if not flatways then -look elseif middle then out else -out
		local turned = CFrame.lookAt(Vector3.zero, facing)
		local near: number = 0
		if flatways then
			near = -shape.lo.Z
		else
			near = if turned.XVector:Dot(out) < 0 then shape.hi.X else -shape.lo.X
		end
		local far = if flatways then shape.hi.Z elseif turned.XVector:Dot(out) < 0 then -shape.lo.X else shape.hi.X
		local q: any
		if middle then
			q = at + r * middle
			y = (R.height and R.height(rec.host, q, c.W / 2)) or at.Y
		else
			local edge = edgeBy(at, out, y)
			if not edge then
				return nil, "there's road there"
			end
			q = at + out * (edge + gap + near + more)
		end
		-- (what it stands on: past the edge of a sidewalk it would straddle)
		local kind, h, inst, because
		for k = 0, 4 do
			local v = q + out * (if middle then 0 else 0.3 * k)
			kind, h, inst, because = F.under(v, y)
			local even = true
			for _, e in if kind == "floor" or kind == "ground" then { r, -r, d, -d } else {} do
				local other, h1 = F.under(v + e * (shape.post * 0.6), y)
				even = even and other ~= "road" and h1 ~= nil and math.abs(h1 - (h :: number)) < 0.3
			end
			if even or k == 4 then
				q = if even then v else q
				if not even then
					kind, h, inst, because = F.under(q, y)
				end
				break
			end
		end
		local hung = kind == "none" or (h ~= nil and y - h > DEEP)
		if middle and not (kind == "floor" and not hung) then
			return nil, because or "its median doesn't reach there"
		elseif not hung and kind ~= "floor" and kind ~= "ground" then
			return nil, because or "there's road there"
		elseif not hung and (h :: number) > y + RISES then
			return nil, "the ground rises too high there"
		end
		if kind == "ground" and not hung and not W.sample and inst and not inst:IsA("Terrain") then
			-- (on top of something that stands on the ground, not on that)
			local _, before = F.under(q - d * 2.5, y)
			local _, after = F.under(q + d * 2.5, y)
			if before and after and (h :: number) - math.max(before, after) > 0.6 then
				return nil, string.format("'%s' stands there", inst.Name)
			end
		end
		-- (nor in the way of a train that passes by it)
		for _, e in { -4, -2, 2, 4 } do
			local _, _, _, beside = F.under(q + d * e, y)
			if beside == TRACK then
				return nil, TRACK
			end
		end
		-- (a road on its other side too, a slip lane's: clear of that)
		if not middle then
			local kind2, h2 = F.under(q + out * (far + 0.4), y)
			if kind2 == "road" and math.abs((h2 :: number) - y) < 3 then
				return nil, "there's road there"
			end
		end
		local reach: number? = nil
		if hung then
			reach = F.side(q + Vector3.new(0, y - q.Y, 0), -out, c.rec.model) or flat(q - at).Magnitude - c.W / 2
			if (reach :: number) > 14 then
				return nil, "there's nothing there for it to stand on"
			end
			h = y
		end
		local base = h :: number
		local up = if hung then 0 else math.max(y - UNDER - base, 0)
		local frame = turned + Vector3.new(q.X, base, q.Z)
		-- (nothing in its way: the plate, and the post under it)
		local low = shape.low + up
		local top = shape.hi.Y + up
		local size = Vector3.new(shape.hi.X - shape.lo.X, top - low, shape.hi.Z - shape.lo.Z) - Vector3.one * 0.04
		local mid = Vector3.new((shape.hi.X + shape.lo.X) / 2, (top + low) / 2, (shape.hi.Z + shape.lo.Z) / 2)
		local crowded = F.crowd(frame * CFrame.new(mid), size, frame.Position, inst, close)
		if not crowded and low > 0.6 then
			crowded = F.crowd(frame * CFrame.new(0, (low + 0.45) / 2, 0), Vector3.new(shape.post, low - 0.45, shape.post), frame.Position, inst, close)
		end
		crowded = crowded or (if Q.also then Q.also(frame.Position) else nil)
		if crowded then
			return nil, crowded
		end
		return {
			frame = frame, y = base, up = up, foot = if hung then 0.8 elseif kind == "floor" then 0.3 else 0.8, base = hung or kind == "floor",
			reach = reach, s = along(s), side = side, dir = dir, road = y,
			-- (which way along its x the traffic goes)
			arrow = if turned.XVector:Dot(look) >= 0 then 1 else -1,
			toward = if flatways then { 0, -1 } else { if turned.XVector:Dot(out) < 0 then 1 else -1, 0 },
		}, nil
	end
	-- (where the eyes of who reads a sign s along the road are, for traffic going the way dir: a driver SEEN studs before it, or, for one read
	-- from the road, on the middle of that)
	local function eyes(s: number, dir: number, across: boolean): any
		local back = if across then s else s - dir * SEEN
		back = if hp.closed then back % hp.total else math.clamp(back, 0, hp.total)
		local at, sg = hp.point(back)
		local from = at + flat(sg.r).Unit * (if oneWay then 0 else dir * hand * c.W / 4)
		return Vector3.new(from.X, ((R.height and R.height(rec.host, from, c.W / 2)) or at.Y) + EYES, from.Z)
	end
	-- (a plate as it's seen: { frame, lo, hi (the box round it there), mid (its middle), eyes (whose it's for), at })
	local function plate(frame: any, lo: any, hi: any, from: any): any
		return { frame = frame, lo = lo, hi = hi, mid = frame * ((lo + hi) / 2), eyes = from, at = frame.Position }
	end
	-- (how much of plate b is behind plate a for whoever b is for: 0 to 1)
	local function covered(a: any, b: any): number
		local e, m = a.frame:PointToObjectSpace(b.eyes), a.frame:PointToObjectSpace(b.mid)
		if (e.Z < 0) == (m.Z < 0) then
			return 0
		end
		local f = e.Z / (e.Z - m.Z)
		local off = e + (m - e) * f - (a.lo + a.hi) / 2
		local mine, its = (a.hi - a.lo) / 2, (b.hi - b.lo) / 2 * f
		local x, y = mine.X + its.X - math.abs(off.X), mine.Y + its.Y - math.abs(off.Y)
		return if x > 0 and y > 0 then math.clamp(x / (2 * math.min(mine.X, its.X)), 0, 1) else 0
	end
	-- (the other signs along this road)
	local others: { any }? = nil
	local function besides(): { any }
		if not others then
			local list = {}
			for _, o in if W.sample then {} else rec.laid or AddOns.stored("sign") do
				local on = if type(o.at) == "table" then o.at[1] else nil
				if o.kind == "sign" and o.id ~= rec.id and o.model ~= rec.model and o.host == rec.host and o.name ~= ONE_WAY and OWN[o.name] and #o.points > 0
					and type(on) == "table" and tonumber(on.s) and tonumber(on.dir)
				then
					local z = SignParts.size(o.name, o.settings)
					local _, sg = hp.point(along(on.s))
					local one = plate(CFrame.lookAt(Vector3.zero, flat(sg.d).Unit * -on.dir) + o.points[1], Vector3.new(-z.half, z.low, -z.front),
						Vector3.new(z.half, z.top, z.back), eyes(on.s, on.dir, false))
					one.name = o.name
					table.insert(list, one)
				end
			end
			others = list
		end
		return others :: any
	end
	-- (how badly it's seen there: 0 where who it's for sees all of it, and still all of the others; up to 1)
	local function hiding(spot: any): number
		local up = Vector3.new(0, spot.up, 0)
		local mine = plate(spot.frame, Vector3.new(shape.lo.X, shape.low, shape.lo.Z) + up, shape.hi + up, eyes(spot.s, spot.dir, flatways))
		if not F.sees(mine.eyes, spot.frame * Vector3.new((shape.lo.X + shape.hi.X) / 2, (shape.low + shape.hi.Y) / 2 + spot.up, shape.lo.Z)) then
			return 1
		end
		local most = 0
		for _, o in besides() do
			-- (but one of its kind right there: it takes its place)
			if not (o.name == what and (o.at - spot.frame.Position).Magnitude < 4) then
				most = math.max(most, covered(mine, o), if flatways then 0 else covered(o, mine))
			end
		end
		return most
	end
	-- The first of the spots `list` along the road with room, where it's seen from the road and hides no other sign (else the best of them); past
	-- a lane that runs by it there (a slip lane), further out. kept: where it stands already, if it does: there, whatever has come to stand near it.
	-- Returns it, and why there's none; and how badly it's seen there (see hiding).
	local function first(list: { number }, side: number, dir: number, atLine: boolean, middles: { number }?, kept: number?): (any, string?, number)
		local why: string?, road = nil, false
		local there = if kept then try(kept, side, dir, atLine, 0, nil, true) else nil
		if there then
			return there, nil, 0
		end
		local best: any, least = nil, math.huge
		for i, s in list do
			for _, middle in middles or { false :: any } do
				local spot, because = try(s, side, dir, atLine, 0, middle or nil)
				local by = if spot then hiding(spot) else math.huge
				if by < 0.02 then
					return spot, nil, 0
				elseif by < least - 0.02 then
					best, least = spot, by
				end
				why = why or because
				road = road or because == "there's road there"
			end
			if best and atLine and i > LINE then
				break
			end
		end
		if best then
			return best, nil, least
		end
		if road and atLine and not middles then
			for more = 1, OUTER do
				for i = 1, math.min(#list, 7), 3 do
					local spot = try(list[i], side, dir, atLine, more)
					if spot then
						return spot, nil, 0
					end
				end
			end
		end
		return nil, why, 1
	end
	-- (the places round s, the nearest first)
	local function about(s: number, from: number?, most: number?): { number }
		local list = { if from then nil else s }
		for k = from or 1, most or ROOM do
			table.insert(list, s + k)
			table.insert(list, s - k)
		end
		return list
	end
	-- Another one, for the same traffic as the one at `spot`, at the first of the places `list` with room: at the other edge of a one-way road; of
	-- one with traffic both ways, on its raised or grass median, no more than `over` studs of it out over the lanes. nil and why there's none.
	local function second(spot: any, list: { number }, atLine: boolean, over: number): (any, string?)
		local other: any, why: string? = nil, nil
		if oneWay then
			other, why = first(list, -spot.side, spot.dir, atLine)
		else
			local kind = get(c.rec.settings, "MedianType")
			local layout = c.layout
			local half = if layout and (kind == "Raised" or kind == "Grass") and not c.template then layout.island or layout.median or 0 else 0
			local across = if flatways then math.max(-shape.lo.Z, shape.hi.Z) else math.max(-shape.lo.X, shape.hi.X)
			if half <= 0 then
				return nil, "a second one needs a raised or a grass median to stand on, on a road with traffic both ways"
			elseif across > half + over then
				return nil, string.format("it's too big for the road's median, %.3g studs wide", 2 * half)
			end
			-- (in the middle of it, or beside a barrier there)
			local beside = math.max(half - across, 0)
			local middles = { layout.center }
			if beside > 0.3 then
				table.insert(middles, layout.center + spot.side * beside)
				table.insert(middles, layout.center - spot.side * beside)
			end
			other, why = first(list, spot.side, spot.dir, atLine, middles)
		end
		if other and F.taken(other.frame.Position) then
			other, why = nil, "one of these stands there already"
		end
		return other, (if oneWay then "on the other side, " else "on the median, ") .. tostring(why)
	end
	Q.along, Q.apart, Q.first, Q.about, Q.second = along, apart, first, about, second
	return Q
end

-- Where sign rec stands (see placer; to, control, back: the intersection it's by, as rec.at has it, and what its traffic does there); and another
-- on the other side, if there's to be one; or nil and why not. note: what to say where there's no other.
local function plan(rec: any, W: any, c: any): (any, any, string?)
	local set, what, hp = rec.settings, rec.name, c.hp
	local gap = number(set, "SignGap", 0.5, 40)
	local hand = Mirror.hand(c.rec.settings)
	local oneWay = c.twoWay == false
	local Q = placer(rec, W, c, shapeOf(what, set), gap)
	local along, apart, first, about, spans = Q.along, Q.apart, Q.first, Q.about, Q.spans
	-- where it goes along the road: by the stop line it belongs to, or by where it was put
	local p = rec.points[1]
	local was: any = if type(rec.at) == "table" and not rec.moved and type(rec.at[1]) == "table" and rec.at[1].id == rec.host then rec.at[1] else nil
	local pr = hp.project(p)
	local s, side = pr.s, if pr.lateral >= 0 then 1 else -1
	local to = if was and type(was.to) == "table" and #was.to > 0 then was.to else nil
	local kept: number? = nil
	-- (its road was built again the other way round: it stays where it is, on what's the road's other side now, for the same traffic)
	local look = if was then lookOf(rec) else nil
	if look and flat(p - pr.foot).Magnitude < c.W / 2 + (tonumber(c.sidewalkW) or 0) + gap + 12 then
		local _, sg = hp.point(pr.s)
		if flat(sg.d).Unit:Dot(look) * (tonumber(was.dir) or 1) < -0.3 then
			was = table.clone(was)
			was.side = if tonumber(was.side) then -was.side else nil
			was.dir = if oneWay then was.dir else -(tonumber(was.dir) or 1)
			was.s = nil
		end
	end
	if was and tonumber(was.s) and not to then
		-- (as far along it as it was: the road's still there, or was moved from under it)
		local at, sg = hp.point(along(was.s))
		local off = p - at
		if math.abs(flat(off):Dot(flat(sg.d).Unit)) < 0.6 or flat(p - pr.foot).Magnitude > c.W / 2 + (tonumber(c.sidewalkW) or 0) + gap + 12 then
			s = along(was.s)
			kept = s
		end
		side = tonumber(was.side) or side
	elseif was and tonumber(was.side) then
		side = was.side
	end
	local wrong = what == NO_ENTRY and oneWay
	local function wayOf(side1: number): number
		return if wrong then -1 elseif oneWay then 1 else side1 * hand
	end
	local dir = wayOf(side)
	local sites = sitesBy(W, rec, c, s, to)
	for _, site in sites do
		local middle = hp.project(site.middle)
		for _, way in site.ways do
			if way.road == rec.host and middle.dist < c.W + 60 then
				local a = hp.project(way.at).s
				local d = apart(middle.s, a)
				table.insert(spans, { a, if d >= 0 then 1 else -1, math.abs(d) })
			end
		end
	end
	local way: any, site: any = nil, nil
	if to then
		-- (the nearest of those with a way in for its traffic where its road meets those it did)
		local want = tonumber(was.dir) or 1
		local least = math.huge
		for _, one in sites do
			-- (rec.site: the one it's to be at, of several that would do: see AddOnBuild.follow)
			local shared = false
			for _, id in if rec.site == nil or rec.site == one then to else {} do
				shared = shared or table.find(one.roads, id) ~= nil
			end
			for _, w in if shared then one.ways else {} do
				if w.road == rec.host and (wrong or w.dir == want) and #w.lanes > 0 and (w.at - p).Magnitude < least then
					way, site, least = w, one, (w.at - p).Magnitude
				end
			end
		end
	end
	if not way and AT_LINE[what] then
		-- (or the stop line it's put by, whatever road that's before)
		local least = math.huge
		for _, one in sites do
			for _, w in one.ways do
				if w.road == rec.host and #w.lanes > 0 and (w.dir == dir or wrong) then
					-- (past the line too: at the corner, as far as the crossing's middle)
					local line = hp.project(w.at).s
					local before = apart(line, s) * w.dir
					local past = math.min(math.abs(apart(hp.project(one.middle).s, line)), CORNER)
					if before > -past and before < BEFORE and math.abs(before) < least then
						way, site, least = w, one, math.abs(before)
					end
				end
			end
		end
	end
	local spot, why
	if way then
		dir = if wrong then -way.dir else way.dir
		if not oneWay or (to and not tonumber(was.side)) then
			-- (on its traffic's outer side: of a one-way road, on the side it was put, if it was)
			side = (if site.left then -1 else 1) * dir
		end
		local list = {}
		local line = hp.project(way.at).s
		for k = 0, ROOM do
			table.insert(list, line - way.dir * k)
		end
		-- (as far before it as it was)
		local back = if was then tonumber(was.back) else nil
		spot, why = first(list, side, dir, true, nil, if back and back <= LINE then line - way.dir * back else nil)
		if not spot then
			-- (a slanted corner's pavement widens long before the line: before that)
			list = {}
			for k = ROOM + 1, BACK, 2 do
				table.insert(list, line - way.dir * k)
			end
			spot = first(list, side, dir, true)
		end
		if spot then
			spot.back = math.abs(apart(line, spot.s))
			spot.to, spot.control = {}, way.control or "Free"
			for _, id in site.roads do
				if id ~= rec.host then
					table.insert(spot.to, id)
				end
			end
			if #spot.to == 0 then
				spot.to = nil
			end
		end
	else
		-- (one put at a crossing's corner: right outside it)
		for _, z in spans do
			local d = apart(s, z[1])
			if d * z[2] > 0 and math.abs(d) < math.min(z[3], CORNER) then
				s = along(z[1])
				break
			end
		end
		local by = 0
		spot, why, by = first(about(s), side, dir, false, nil, if kept == s then kept else nil)
		if spot and by > 0 then
			-- (a little further than that, where it's right before another sign, or behind one)
			local clear, _, less = first(about(s, ROOM + 1, CLEAR), side, dir, false)
			spot = if clear and less < by then clear else spot
		end
	end
	if not spot then
		return nil, why or "there's no room for it", nil
	end
	-- and the other, for the same traffic
	if get(set, "SignBothSides") ~= true then
		return spot, nil, nil
	end
	local list = {}
	if oneWay and not way then
		list = about(spot.s)
	else
		for k = 0, if oneWay then ROOM else 2 * ROOM do
			table.insert(list, spot.s - (if oneWay then way.dir else dir) * k)
		end
	end
	local other, no = Q.second(spot, list, way ~= nil, OVER)
	return spot, other, if other then nil else "There's only one: " .. tostring(no) .. "."
end

-- (how high what's under plan point q lies, for the feet of a model of your own that stands at `spot` to reach down to: see OwnModels.stand)
local function feet(F: any, spot: any): (any) -> number?
	return function(q: any): number?
		local kind, h = F.under(q, spot.road)
		return if not spot.reach and h and (kind == "floor" or kind == "ground") and math.abs(h - spot.y) < 3 then h else nil
	end
end

-- What of the add-ons `laid` (see AddOns.stored) a sign on the way to something keeps clear of along road `id` (c), as placer's `held`: other signs,
-- wherever beside it they stand by now, and all of a bus stop.
local function heldBy(laid: any, id: string, c: any): { any }
	local list = {}
	for _, one in laid do
		local bus = one.kind == "stop" and one.name == "Bus Stop"
		if one.host == id and (bus or one.kind == "sign") and #one.points > 0 then
			local on: any = if type(one.at) == "table" and type(one.at[1]) == "table" and not one.moved then one.at[1] else {}
			local pr = c.hp.project(one.points[1])
			local x = tonumber(on.side) or tonumber(on.x) or pr.lateral
			local whole = if bus then OwnStops.whole("Bus Stop", one.settings) else nil
			table.insert(list, {
				s = tonumber(on.s) or pr.s, side = if x >= 0 then 1 else -1, why = "a " .. string.lower(one.name) .. " is there",
				half = if bus then math.max(StopSites.number(one.settings, "BusStopLength", 6, 400), if whole then whole.long else 0) / 2 + 1 else APART + 1,
			})
		end
	end
	return list
end

-- Where a sign stands that's no record of its own, on the way to what it warns of (see LightWarnings), in world W, with all there is to mind for
-- one that is. o = { host (the road's id), shape (see shapeOf), gap, list (the places along the road it may be, the best first), side, dir (see
-- rec.at), both (true: another one as well, see placer's second), model (what doesn't count of what's there: what it takes the place of), also (see
-- placer) }. Returns the spot (see placer; feet: see there), the other one, and why there's none, or no other.
function Signs.beside(W: any, o: any): (any, any, string?)
	local c = W.R.ctx(o.host)
	if not c or c.roundabout then
		return nil, nil, "there's no road beside it"
	end
	-- (looked for once for all of those one goes for)
	W.laid = W.laid or (if W.sample then {} else AddOns.stored())
	local Q = placer({ name = "Warning Sign", host = o.host, model = o.model, laid = W.laid }, W, c, o.shape, o.gap)
	Q.held, Q.also = heldBy(W.laid, o.host, c), o.also
	local spot, why = Q.first(o.list, o.side, o.dir, false)
	if not spot then
		return nil, nil, why
	end
	spot.feet = feet(Q.F, spot)
	if not o.both then
		return spot, nil, nil
	end
	-- (abreast of it, or as near to that as there's room)
	local list = table.clone(o.list)
	table.sort(list, function(a: number, b: number): boolean
		local p, q = math.abs(Q.apart(a, spot.s)), math.abs(Q.apart(b, spot.s))
		return if p ~= q then p < q else a < b
	end)
	local other, no = Q.second(spot, list, false, 0)
	if other then
		other.feet = feet(Q.F, other)
	end
	return spot, other, if other then nil else no
end

--------------------------------------------------------------------------------
-- What's built there
--------------------------------------------------------------------------------

-- Where a speed reminder at `spot` looks for traffic: a box over the lanes that come to it, as far back along the road as Reminder Range has it,
-- or as the road stays about straight; a speed camera: over LONG studs of those lanes (or of all, where it watches both ways), POINTS before it.
-- Returns its frame (-z away from the sign) and size.
local function zoneOf(c: any, W: any, rec: any, spot: any): (any, any)
	local hp, layout = c.hp, c.layout
	local x0, x1 = -c.W / 2, c.W / 2
	local camera = rec.name == CAMERA
	if c.twoWay ~= false and not (camera and get(rec.settings, "CameraWays") == "Both Ways") then
		local on = spot.dir * Mirror.hand(c.rec.settings)
		local a = if c.template then 0 else layout.center + on * layout.median
		local b = if c.template then on * c.W / 2 else on * Lanes.edgeLineAt(layout, on)
		x0, x1 = math.min(a, b), math.max(a, b)
	elseif not c.template then
		x0, x1 = -Lanes.edgeLineAt(layout, -1), Lanes.edgeLineAt(layout, 1)
	end
	local function lane(u: number, x: number): any
		local s = spot.s - spot.dir * u
		local on = if hp.closed then s % hp.total else math.clamp(s, 0, hp.total)
		local p, sg = hp.point(on)
		local q = p + flat(sg.r).Unit * x
		if camera and not hp.closed then
			-- (before its road begins: straight on from there, where the one it goes on from is)
			q += flat(sg.d).Unit * (s - on)
		end
		return Vector3.new(q.X, (W.R.height and W.R.height(rec.host, q, c.W / 2)) or q.Y, q.Z)
	end
	if camera then
		local a, b = lane(POINTS, (x0 + x1) / 2), lane(POINTS + LONG, (x0 + x1) / 2)
		local frame = CFrame.lookAt(a, b)
		local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
		for i = 0, 5 do
			for _, x in { x0, x1 } do
				local q = frame:PointToObjectSpace(lane(POINTS + LONG * i / 5, x))
				lo, hi = lo:Min(q), hi:Max(q)
			end
		end
		local size = Vector3.new(hi.X - lo.X, hi.Y - lo.Y + 14, hi.Z - lo.Z)
		return frame * CFrame.new((lo.X + hi.X) / 2, lo.Y + 0.2 + size.Y / 2, (lo.Z + hi.Z) / 2), size
	end
	local range = number(rec.settings, "ReminderRange", 10, 1000)
	if not hp.closed then
		range = math.clamp(if spot.dir > 0 then spot.s else hp.total - spot.s, 10, range)
	end
	while true do
		local a, b = lane(0, (x0 + x1) / 2), lane(range, (x0 + x1) / 2)
		local v = if flat(b - a).Magnitude > 3 then b - a else -spot.frame.ZVector * range
		local frame = CFrame.lookAt(a, a + v)
		local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
		for i = 0, 24 do
			for _, x in { x0, x1 } do
				local q = frame:PointToObjectSpace(lane(range * i / 24, x))
				lo, hi = lo:Min(q), hi:Max(q)
			end
		end
		if hi.X - lo.X < 2.2 * (x1 - x0) + 2 or range <= 30 then
			local size = Vector3.new(hi.X - lo.X, hi.Y - lo.Y + 13, hi.Z - lo.Z)
			return frame * CFrame.new((lo.X + hi.X) / 2, lo.Y + 0.4 + size.Y / 2, (lo.Z + hi.Z) / 2), size
		end
		range = math.max(range * 0.85, 30)
	end
end

-- The sign at `spot` into parent. Returns which way along the road the box it looks in lies from it, if that's built here (on a bend not quite the way it stands).
local function put(parent: any, rec: any, W: any, c: any, spot: any, zoned: boolean): any
	local set, what = rec.settings, rec.name
	local sees: any = nil
	local own = OwnModels.of(OWN[what], set)
	local main: any = nil
	if what == REMINDER or what == CAMERA then
		main = Instance.new("Model")
		main.Name = "Main"
		main.Parent = parent
	end
	if own then
		-- (its feet down to what's under them)
		Mirror.building(what == ONE_WAY and spot.arrow < 0, OwnModels.stand, parent, own, spot.frame, { ground = feet(finder(rec, W), spot) })
	else
		SignParts.build(parent, spot.frame, what, set, { up = spot.up, foot = spot.foot, base = spot.base, arrow = spot.arrow, side = spot.toward[1] }, main)
	end
	if spot.reach then
		-- (to the post, or right under the feet of one of your own)
		SignParts.arm(parent, spot.frame, what, set, spot.reach, if own then nil else 0.5, spot.toward)
	end
	if main and zoned and not parent:FindFirstChild("DetectionPart", true) then
		local cf, size = zoneOf(c, W, rec, spot)
		local box: any = Instance.new("Part")
		box.Name = "DetectionPart"
		box.Anchored = true
		box.CanCollide, box.CanTouch, box.CanQuery, box.CastShadow = false, false, false, false
		-- (locked: a click in Studio goes through it to the road)
		box.Transparency, box.Locked = 1, true
		box.TopSurface, box.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		box.Size, box.CFrame = size, cf
		box.Parent = main
		sees = cf.LookVector
	end
	if main and #main:GetChildren() == 0 then
		main:Destroy()
	end
	return sees
end

-- How fast one may go where speed camera rec is (at: see rec.at), in what the signs are in: what it's set to, or what its road has (see Traffic.limitAt).
-- limits: see there.
local function limitOf(rec: any, at: any, limits: any): number
	local set = rec.settings
	local own = number(set, "CameraLimit", 0, 9999)
	if own > 0 then
		return own
	end
	local studs = require(script.Parent.Traffic).limitAt(limits, at.id, at.s, at.dir)
	return tonumber(string.format("%.4g", studs / math.max(number(set, "SignStuds", 0, 1000), 0.001))) or 0
end

-- Has the speed cameras that go by their roads' limits go by what those are now (after one was changed, or a speed limit sign put up), inside a recording.
-- One that was given another by hand keeps that.
function Signs.limits()
	local limits: any = nil
	for _, model in AddOns.models() do
		if model:GetAttribute("RoadBuilderSign") ~= CAMERA then
			continue
		end
		local rec = AddOns.read(model)
		local at = if rec and not rec.moved and type(rec.at) == "table" then rec.at[1] else nil
		if type(at) == "table" and type(at.s) == "number" and number(rec.settings, "CameraLimit", 0, 9999) == 0 then
			limits = limits or require(script.Parent.Traffic).limits()
			local now = limitOf(rec, at, limits)
			if now ~= at.limit and model:GetAttribute("SpeedLimit") == at.limit then
				at.limit = now
				model:SetAttribute("SpeedLimit", now)
				AddOns.write(model, rec)
			end
		end
	end
end

-- The sign that warns of speed camera rec at `spot`, put into its model, as far before it as it's set or as its road goes. Returns what there is to say.
local function warn(model: any, rec: any, W: any, c: any, spot: any): string?
	local set, hp = rec.settings, c.hp
	local want = number(set, "CameraAhead", 0, 2000)
	if want <= 0 then
		return nil
	end
	local most = if hp.closed then hp.total - NEAREST elseif spot.dir > 0 then spot.s - 3 else hp.total - spot.s - 3
	local from = math.min(want, most)
	local at: any, why: any = nil, "its road is too short before it"
	if from >= math.min(want, NEAREST) then
		-- (one of simple parts has the same measures)
		local sign = CameraParts.ahead("Simple Parts")
		local shape = SignParts.measure(sign)
		sign:Destroy()
		local list = {}
		for k = 0, SHIFT do
			for _, back in if k == 0 then { from } else { from - k, from + k } do
				table.insert(list, if back >= math.min(want, NEAREST) and back <= most then spot.s - spot.dir * back else nil)
			end
		end
		local found, _, no = Signs.beside(W, {
			host = rec.host, shape = shape, gap = number(set, "SignGap", 0.5, 40), list = list, side = spot.side, dir = spot.dir, model = rec.model,
		})
		at, why = found, no
	end
	if not at then
		return string.format("There's no warning sign ahead of it: %s.", tostring(why))
	end
	local ahead = Instance.new("Model")
	ahead.Name = "SignAhead"
	SignParts.setUp(ahead, at.frame, CameraParts.ahead(SignParts.camera(set, nil, at.up + at.foot)), at.up)
	if at.reach then
		SignParts.arm(ahead, at.frame, "Speed Limit Sign", set, at.reach, 0.5, at.toward)
	end
	ahead.Parent = model
	return if from < want - 1 then string.format("Its warning sign is %d studs before it: its road begins there.", math.round(from)) else nil
end

-- Builds sign rec (see AddOns: name, host, points, on, at, settings) in world W (see AddOnBuild; of it, only R has to be there): a Model
-- (unparented), and { total (its parts), said (of it), note (what else there is to say) }; nil and why not. Sets where it stands (points), what
-- roads it's on (on) and where along its road that is (at: { { id, s, dir (the way the traffic it's for goes along it), to (the roads its
-- intersection's stop line is before), side, back (how far before that line), look (that way, { x, z }) } }). refused: as for TrafficLights.build.
function Signs.build(rec: any, W: any): (any, any)
	local c = W.R.ctx(rec.host)
	if not c then
		return nil, "its road is gone"
	elseif c.roundabout then
		return nil, "a roundabout's ring has no room for one: put it by a road that comes to it"
	elseif not OWN[rec.name] then
		return nil, "there's no such sign"
	end
	local set, what = rec.settings, rec.name
	-- (SR Studios' camera and the sign that warns of it, read the first time any are wanted)
	local lacking = what == CAMERA and get(set, "CameraModels") ~= "Simple Parts"
		and (not OwnModels.of(OWN[what], set) or number(set, "CameraAhead", 0, 2000) > 0) and not Config.outside(CameraParts.ready)
	local spot, other, note = plan(rec, W, c)
	if not spot then
		return nil, other
	end
	local refused: string? = nil
	rec.moved = nil
	rec.points = { spot.frame.Position }
	rec.on = { rec.host, table.unpack(spot.to or {}) }
	local _, sg = c.hp.point(if c.hp.closed then spot.s % c.hp.total else math.clamp(spot.s, 0, c.hp.total))
	local look = flat(sg.d).Unit * spot.dir
	rec.at = { {
		id = rec.host, s = spot.s, dir = spot.dir, to = spot.to, side = spot.side, back = spot.back,
		look = { math.round(look.X * 1e4) / 1e4, math.round(look.Z * 1e4) / 1e4 },
	} }
	local model = Instance.new("Model")
	model.Name = "RoadSign"
	model:SetAttribute("RoadBuilderSign", what)
	local sees = put(model, rec, W, c, spot, true)
	if other then
		local second = Instance.new("Model")
		second.Name = "OtherSide"
		put(second, rec, W, c, other, false)
		second.Parent = model
	end
	if what == REMINDER or what == "Speed Limit Sign" then
		model:SetAttribute("SpeedLimit", number(set, "SignSpeed", 0, 9999))
		OwnModels.fill(model, { speed = SignParts.speed(set), unit = tostring(get(set, "SignUnit")) })
		for _, d in model:GetDescendants() do
			if d.Name == "SpeedLimitText" and d:IsA("TextLabel") then
				d.Text = SignParts.speed(set)
			end
		end
	end
	if what == REMINDER then
		model:SetAttribute("IsSLRS", true) -- (what SR Studios' own system goes by, where that works it: see SignScript)
		-- (a preview's needs none)
		refused = if get(set, "ReminderWorking") == true and not W.sample then SignScript.install(model, set) else nil
	elseif what == CAMERA then
		if not W.limits then
			W.limits = require(script.Parent.Traffic).limits(W.recs, W.sample)
		end
		local at = rec.at[1]
		at.limit = limitOf(rec, at, W.limits)
		-- (what SR Studios' own system goes by, where that works it: see CameraScript; and which way it looks)
		for name, value in { IsSPC = true, IsBroken = false, SpeedLimit = at.limit, Faces = sees or -look } :: { [string]: any } do
			model:SetAttribute(name, value)
		end
		OwnModels.fill(model, { speed = string.format("%.4g", at.limit), unit = tostring(get(set, "SignUnit")) })
		refused = if get(set, "ReminderWorking") == true and not W.sample then CameraScript.install(model, set) else nil
		for _, more in { warn(model, rec, W, c, spot) or "", if lacking then CameraParts.why() or "" else "" } do
			note = if more == "" then note elseif note then note .. " " .. more else more
		end
	end
	local total = 0
	for _, d in model:GetDescendants() do
		total += if d:IsA("BasePart") then 1 else 0
	end
	local said = if what == ONE_WAY then "beside the road, its arrow the way the traffic goes"
		elseif spot.control == "Stop" then "by the stop line there"
		elseif spot.control == "Yield" then "by the yield line there"
		elseif spot.control then "where its road comes to the intersection"
		elseif what == NO_ENTRY and c.twoWay == false then "facing whoever would drive in the wrong way"
		elseif what == CAMERA then string.format("facing the traffic on that side, where %.4g %s is allowed", rec.at[1].limit, tostring(get(set, "SignUnit")))
		else "facing the traffic on that side"
	if what == ONE_WAY and c.twoWay ~= false and not note then
		note = "That road has traffic both ways: the arrow points the way it goes on this side."
	end
	return model, { total = total, said = said .. (if other then ", and one on the other side of it" else ""), note = note, refused = refused }
end

return Signs
