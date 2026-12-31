--[[
	LightWarnings: The warning signs on the way to traffic lights (Warning Signs, Traffic Lights tab; see TrafficLights). For each way cars come in
	on there's one beside its road, How Far Ahead of where they stop, facing them: that country's sign for traffic lights ahead, under it a plate,
	PREPARE TO STOP WHEN FLASHING, and over it an amber lamp, which LightScript has flash before the lights turn red and while they are.
	LightWarnings.plan works out where they stand, as a road sign's place is found (see Signs.beside); build builds one: plain parts and
	lettering, or a model of your own instead (see OwnModels), whose lamps are its parts named Flasher, or else those named yellow or amber.

	One has the frame a road sign has (see SignParts): the middle of its post at what it stands on, y up, its front to -z, where its traffic comes
	from, x to that traffic's left.
]]

local Config = require(script.Parent.Config)
local LightParts = require(script.Parent.LightParts)
local OwnModels = require(script.Parent.OwnModels)
local SignParts = require(script.Parent.SignParts)
local Signs = require(script.Parent.Signs)

local toColor = Config.toColor
local get, number = SignParts.get, SignParts.number
local write = SignParts.write
local piece = LightParts.piece

local LightWarnings: any = {}

-- how near the stop line one may stand, and how near where its road's lanes begin (the last intersection, or the road's end); how far along the
-- road from where it belongs there may be room for it; how far off the pavement its nearest edge is; and how far apart the road's looked at
local LEAST, CLEAR, ROOM, GAP, STEP = 40, 25, 30, 2, 2
-- how thick its post is, and what that stands in; how high up the middle of its lamp, its sign and its plate are; how big those are: the lamp,
-- a diamond from corner to corner, a triangle's side, the plate; and how far a hood reaches out
local POST, BASE = 0.36, 1.2
local LAMP_AT, SIGN_AT, PLATE_AT = 11.3, 8.7, 6.1
local LAMP, DIAMOND, TRIANGLE, WIDE, HIGH, HOOD = 1, 3.8, 4.2, 2.6, 1.3, 0.75

local YELLOW, WHITE, BLACK, GRAY = { 245, 196, 28 }, { 240, 240, 237 }, { 22, 22, 24 }, { 158, 161, 164 }
local RED, AMBER, GREEN = { 196, 26, 34 }, { 250, 176, 24 }, { 24, 150, 74 }
-- (its lamp, dark and lit)
LightWarnings.DARK, LightWarnings.LIT = { 92, 58, 12 }, { 255, 176, 32 }
local PLASTIC = Enum.Material.SmoothPlastic
local ROUND = Enum.PartType.Cylinder
-- (a round part's own length runs along its x: turned to face along z)
local FACING = CFrame.Angles(0, math.pi / 2, 0)

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end

--------------------------------------------------------------------------------
-- Where they stand
--------------------------------------------------------------------------------

-- How far back along its road's middle (c; from `line` on it) the lanes of way w begin, and how far back they've gone all but CLEAR of that by: round
-- a bend that's another way than along the lanes, as way.long has it. No further than `far`.
local function lanesOn(w: any, c: any, line: number, far: number): (number, number)
	local hp, all, most = c.hp, far, far
	for _, l in { w.lanes[1], w.lanes[#w.lanes] } do
		local x = hp.project(l.at).lateral
		local gone, before = 0, nil :: any
		for back = 0, far, STEP do
			local s = line - w.way.dir * back
			local p, sg = hp.point(if hp.closed then s % hp.total else math.clamp(s, 0, hp.total))
			local q = flat(p) + flat(sg.r).Unit * x
			gone += if before then (q - before).Magnitude else 0
			before = q
			most = if gone > w.way.long - CLEAR then math.min(most, back - STEP) else most
			if gone >= w.way.long then
				all = math.min(all, back)
				break
			end
		end
	end
	return all, most
end

-- The road joined end to end to road id's end e ("start", "finish"), if there's one (either of them says so: see Connections).
local function joinedTo(R: any, id: string, e: string): string?
	local own = R.recs[id].links
	if own and type(own[e]) == "table" then
		return own[e].id
	end
	for other, rec in R.recs do
		for _, link in rec.links or {} do
			if type(link) == "table" and link.id == id and link.at == e then
				return other
			end
		end
	end
	return nil
end

-- What traffic comes along to where way w stops: that road, and any it goes on from end to end before that, back to the last intersection: each
-- { id, dir (which way it goes along it), line (s of where it stops, as if that road went on to there), from, to (how far back from there it lies) };
-- and how far back one may stand, no further than `far`: CLEAR short of where the way there begins.
local function comingBy(w: any, R: any, c: any, far: number): ({ any }, number)
	local id, dir = w.way.road, w.way.dir
	local line = c.hp.project(w.way.at).s
	local all, most = lanesOn(w, c, line, far)
	if c.hp.closed then
		return { { id = id, dir = dir, line = line, from = 0, to = most } }, most
	end
	local ends = if dir > 0 then line else c.hp.total - line
	local list = { { id = id, dir = dir, line = line, from = 0, to = ends } }
	if all < ends - 3 then
		return list, math.min(most, ends)
	end
	local been = { [id] = true }
	while ends < far do
		-- (its end there, and the one it's joined to)
		local at = c.hp.point(if dir > 0 then 0 else c.hp.total)
		local other = joinedTo(R, id, if dir > 0 then "start" else "finish")
		local o = if other and not been[other] then R.ctx(other) else nil
		if not o or o.roundabout or o.hp.closed then
			break
		end
		local a, b = (o.hp.point(0) - at).Magnitude, (o.hp.point(o.hp.total) - at).Magnitude
		dir = if a < b then -1 else 1
		if math.min(a, b) > (c.W + o.W) / 2 or (o.twoWay == false and dir < 0) then
			break
		end
		id, c = other :: string, o
		been[id] = true
		-- (as far as the last road it meets before that, however slanted, with the crosswalk and the stop line there)
		local long, met = c.hp.total, false
		local before, after = joinedTo(R, id, "start"), joinedTo(R, id, "finish")
		for _, m in R.meets(id) do
			local x = R.ctx(m.other)
			if x and not ((m.other == before and m.s < 1) or (m.other == after and m.s > c.hp.total - 1)) then
				local along, across = flat(select(2, c.hp.point(m.s)).d).Unit, flat(select(2, x.hp.point(m.so)).d).Unit
				long = math.min(long, (if dir < 0 then m.s else c.hp.total - m.s) - x.W / 2 / math.max(along:Cross(across).Magnitude, 0.35) - 22)
				met = true
			end
		end
		table.insert(list, { id = id, dir = dir, line = if dir < 0 then -ends else c.hp.total + ends, from = ends, to = ends + math.max(long, 0) })
		ends += math.max(long, 0)
		if met then
			break
		end
	end
	return list, math.min(far, ends - CLEAR)
end

-- Where the warning signs of the lights planned as P (see TrafficLights.plan), of record rec in world W, stand: { n (their way's number), warns
-- (the group whose light they warn of), spot (see Signs.beside), own (the model of your own each is, if it's one) }. What there's no room for is
-- said in P.notes.
function LightWarnings.plan(P: any, rec: any, W: any): { any }
	local list: { any } = {}
	if not W.R then
		return list
	end
	local set = P.set
	local style = get(set, "LightsWarnStyle")
	-- (SR Studios' is the United States')
	local own = OwnModels.of("LightWarning", set) or (if style == "United States" then LightParts.their("Warning", set) else nil)
	local half = (if style == "United Kingdom" or style == "Europe" then TRIANGLE else DIAMOND) / 2
	local shape = if own then { lo = own.lo, hi = own.hi, low = 0.4, post = 0.3 } else {
		lo = Vector3.new(-half, 0, -HOOD - 0.65), hi = Vector3.new(half, LAMP_AT + 0.75, POST / 2), low = PLATE_AT - HIGH / 2, post = BASE,
	}
	half = math.max(shape.hi.X, -shape.lo.X)
	local want, both = number(set, "LightsWarnAhead", LEAST, 2000), get(set, "LightsWarnBoth") == true
	-- (those of other intersections worked out along with this one: they aren't in the place yet)
	W.warned = W.warned or {}
	local function also(q: any): string?
		if P.G.beside(q, half) then
			return "one of the lights' own poles is there"
		end
		for _, o in W.warned do
			if o.id ~= rec.id and math.abs(o.at.Y - q.Y) < 12 and flat(o.at - q).Magnitude < half + o.half + 1 then
				return "a warning sign is there"
			end
		end
		return nil
	end
	-- (on how many ways there's none, or no other one, and why)
	local none: any, single: any = { n = 0 }, { n = 0 }
	local function lacks(what: any, why: any)
		what.n += 1
		if not table.find(what, why) then
			table.insert(what, why)
		end
	end
	for _, w in P.ways do
		local c = if #w.lanes > 0 then W.R.ctx(w.way.road) else nil
		if not c then
			continue
		end
		local roads, most = comingBy(w, W.R, c, want + ROOM)
		if most < LEAST then
			lacks(none, "the road is too short for one there")
			continue
		end
		-- (as far ahead as asked for, or as near to that as there's room: along the road that's there, then along those before and after it)
		local from = math.min(want, most)
		table.sort(roads, function(a: any, b: any): boolean
			local p, q = math.max(a.from - from, from - a.to, 0), math.max(b.from - from, from - b.to, 0)
			return if p ~= q then p < q else a.from < b.from
		end)
		local spot: any, other: any, why: any = nil, nil, nil
		for _, road in roads do
			local places = {}
			for k = 0, ROOM do
				for _, back in if k == 0 then { from } else { from - k, from + k } do
					if back >= math.max(LEAST, road.from) and back <= math.min(most, road.to) then
						table.insert(places, road.line - road.dir * back)
					end
				end
			end
			if #places > 0 and not spot then
				local first = why
				spot, other, why = Signs.beside(W, {
					host = road.id, shape = shape, gap = GAP, list = places, side = P.hand * road.dir, dir = road.dir, both = both, model = rec.model, also = also,
				})
				why = if spot then why else first or why
				if spot and not table.find(rec.on, road.id) then
					-- (these lights are built again with that road too)
					table.insert(rec.on, road.id)
				end
			end
		end
		if not spot then
			lacks(none, why or "there's no room for one there")
		elseif both and not other then
			lacks(single, why)
		end
		for _, one in { spot or false, other or false } do
			if one then
				local at = one.frame.Position
				table.insert(list, { n = w.n, warns = (w.main or w.turn).name, spot = one, own = own })
				table.insert(P.G.taken, { at = at, r = half })
				table.insert(W.warned, { id = rec.id, at = at, half = half })
			end
		end
	end
	-- (in the same words wherever it's for the same reason: of several intersections, each is said once)
	if none.n > 0 then
		table.insert(P.notes, string.format("%s: %s.", if #list == 0 then "There's no warning sign on the way to them" else "Some ways to them have no warning sign",
			table.concat(none, ", or ")))
	end
	if single.n > 0 then
		table.insert(P.notes, string.format("%s: %s.", if single.n == #list then "There's only one warning sign on each way to them"
			else "Some ways to them have only one warning sign", table.concat(single, ", or ")))
	end
	return list
end

--------------------------------------------------------------------------------
-- What they look like
--------------------------------------------------------------------------------

-- A traffic light as it's drawn on a sign, on layers n and n + 1 of L (see SignParts.sheet), its middle y up: a black board with three discs d
-- across, red on top; lying: side by side, red on the right, as Japan's lights hang.
local function drawn(L: any, n: number, y: number, d: number, lying: boolean?)
	local wide, long = 1.5 * d, 3.9 * d
	L.block("WarnFace", n, 0, y, if lying then long else wide, if lying then wide else long, BLACK)
	for i, color in { RED, AMBER, GREEN } do
		local off = (2 - i) * 1.23 * d
		L.disc("WarnFace", n + 1, if lying then -off else 0, if lying then y else y + off, d, color)
	end
end

-- A yellow diamond: a black line `line` wide round it, `rim` in from its edge.
local function diamond(L: any, y: number, rim: number, line: number)
	local a = DIAMOND / math.sqrt(2)
	L.block("WarnBack", 0, 0, y, a, a, GRAY, 45)
	if rim > 0 then
		L.block("WarnFace", 1, 0, y, a, a, YELLOW, 45)
	end
	L.block("WarnEdge", 2, 0, y, a - 2 * rim, a - 2 * rim, BLACK, 45)
	L.block("WarnFace", 3, 0, y, a - 2 * (rim + line), a - 2 * (rim + line), YELLOW, 45)
end

-- A white triangle pointing up, its red edge `edge` wide, its foot y up.
local function triangle(L: any, y: number, edge: number)
	local tall = math.sqrt(3) / 2
	L.triangle("WarnBack", 0, 0, y, TRIANGLE, TRIANGLE * tall, 0, GRAY)
	L.triangle("WarnEdge", 1, 0, y, TRIANGLE, TRIANGLE * tall, 0, RED)
	local inner = TRIANGLE - 2 * math.sqrt(3) * edge
	L.triangle("WarnFace", 2, 0, y + edge, inner, inner * tall, 0, WHITE)
	drawn(L, 3, y + edge + 0.98, 0.42)
end

-- Each country's: sign(L, up): that sign, `up` higher than it usually is; plate: what color its plate is.
local STYLES: { [string]: any } = {
	["United States"] = { plate = YELLOW, sign = function(L: any, up: number)
		diamond(L, SIGN_AT + up, 0.1, 0.07)
		drawn(L, 4, SIGN_AT + up, 0.54)
	end },
	["United Kingdom"] = { plate = WHITE, sign = function(L: any, up: number)
		triangle(L, PLATE_AT + HIGH / 2 + 0.08 + up, 0.34)
	end },
	Europe = { plate = WHITE, sign = function(L: any, up: number)
		triangle(L, PLATE_AT + HIGH / 2 + 0.08 + up, 0.4)
	end },
	Japan = { plate = WHITE, sign = function(L: any, up: number)
		diamond(L, SIGN_AT + up, 0, 0.17)
		drawn(L, 4, SIGN_AT + up, 0.54, true)
	end },
}

-- (lamp p of one, standing dark, with whatever in it gives off light; keep: in the color it has)
local function dark(p: any, keep: boolean?)
	p:SetAttribute("Lamp", "Amber")
	if not keep then
		p.Color, p.Material = toColor(LightWarnings.DARK), PLASTIC
	end
	for _, d in p:GetDescendants() do
		if d:IsA("Light") or d:IsA("SurfaceGui") then
			d.Enabled = false
		end
	end
end

-- Its amber lamp into model, its middle `at` (in the sign's frame f): a round housing on the post, a dark plate round it, a hood over it, and what
-- lights up: a Part Flasher in a Model Lights, on it the glow it has when it's lit (Signal).
local function lamp(model: any, f: any, at: number, look: any)
	local front = -POST / 2 - 0.45
	piece(model, "LightHousing", Vector3.new(0.5, LAMP + 0.1, LAMP + 0.1), f * CFrame.new(0, at, front + 0.22) * FACING, look.head, false, ROUND)
	piece(model, "LightBackplate", Vector3.new(0.06, LAMP + 0.42, LAMP + 0.42), f * CFrame.new(0, at, front + 0.05) * FACING, look.head, false, ROUND)
	local r = LAMP / 2 + 0.03
	for _, turn in { 0, 1, -1 } do
		-- (shorter down its sides)
		local deep = if turn == 0 then HOOD else HOOD * 0.8
		piece(model, "LightVisor", Vector3.new(2 * (r + 0.03) * math.tan(math.rad(36)), 0.05, deep),
			f * CFrame.new(0, at, front) * CFrame.Angles(0, 0, math.rad(72) * turn) * CFrame.new(0, r, 0.02 - deep / 2), look.head)
	end
	local lights = Instance.new("Model")
	lights.Name = "Lights"
	local p = piece(lights, "Flasher", Vector3.new(0.12, LAMP, LAMP), f * CFrame.new(0, at, front - 0.03) * FACING, { LightWarnings.DARK, PLASTIC },
		false, ROUND)
	p.CastShadow = false
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Signal"
	-- (its round end to the front)
	gui.Face = Enum.NormalId.Right
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence, gui.Brightness = 0, 3
	for i, color in { LightWarnings.LIT, { 255, 228, 160 } } do
		-- (brighter in its middle)
		local glow = Instance.new("Frame")
		glow.Name = "Glow"
		glow.AnchorPoint, glow.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
		glow.Size = UDim2.fromScale(if i == 1 then 0.98 else 0.5, if i == 1 then 0.98 else 0.5)
		glow.BackgroundColor3, glow.BorderSizePixel = toColor(color), 0
		glow.BackgroundTransparency = if i == 1 then 0 else 0.35
		glow.ZIndex = i
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = glow
		glow.Parent = gui
	end
	gui.Parent = p
	dark(p)
	lights.Parent = model
end

-- The model of your own `one` is, into parent: its lamps found, standing dark.
local function ownSign(parent: any, one: any, look: any): any
	local own = one.own
	-- (SR Studios' as high over the road as the built-in one is)
	local his = LightParts.isTheirs(own)
	local model = LightParts.stand(parent, own, one.spot.frame + Vector3.new(0, if his then one.spot.up else 0, 0), { ground = one.spot.feet })
	for _, words in { { "flasher" }, { "yellow", "amber" } } do
		local found = false
		for _, p in model:GetDescendants() do
			local key = string.lower(p.Name)
			if p:IsA("BasePart") and (string.find(key, words[1], 1, true) or (words[2] and string.find(key, words[2], 1, true))) then
				dark(p, LightParts.looksTheirs(model))
				found = true
			end
		end
		if found then
			if his then
				LightParts.dress(model, look)
			end
			return model
		end
	end
	OwnModels.note(string.format("Warning Sign model '%s' has no part named Flasher, Yellow or Amber: nothing on it flashes.", own.name))
	return model
end

-- One of those (see plan) into `parent`, the WSignals folder of its way's Model: a Model WLight.
function LightWarnings.build(parent: any, one: any, P: any, look: any)
	local spot = one.spot
	local f, up = spot.frame, spot.up
	local function at(y: number): any
		return f.Position + Vector3.new(0, y, 0)
	end
	local model: any
	if one.own then
		model = ownSign(parent, one, look)
	else
		model = Instance.new("Model")
		LightParts.tube(model, "LightPole", at(-0.2), at(LAMP_AT + up + 0.3), POST, look.pole, true)
		if not spot.reach then
			LightParts.tube(model, "LightBase", at(-0.6), at(0.25), BASE, look.foot, true)
		end
		local style = STYLES[get(P.set, "LightsWarnStyle")] or STYLES["United States"]
		local L = SignParts.sheet(model, f, DIAMOND, POST)
		style.sign(L, up)
		L.block("WarnBack", 0, 0, PLATE_AT + up, WIDE, HIGH, GRAY)
		L.block("WarnEdge", 1, 0, PLATE_AT + up, WIDE, HIGH, BLACK)
		local plate = L.block("WarnFace", 2, 0, PLATE_AT + up, WIDE - 0.14, HIGH - 0.14, style.plate)
		write(plate, "PREPARE TO", 0, 0.405, WIDE - 0.4, 0.19, BLACK)
		write(plate, "STOP", 0, 0, WIDE - 0.4, 0.48, BLACK, { gui = "Text2" })
		write(plate, "WHEN FLASHING", 0, -0.405, WIDE - 0.4, 0.19, BLACK, { gui = "Text3" })
		-- (what holds them to the post)
		for _, y in { SIGN_AT + 0.8, SIGN_AT - 0.7, PLATE_AT } do
			piece(model, "LightBracket", Vector3.new(POST * 1.5, 0.14, POST / 2 + 0.03), f * CFrame.new(0, y + up, -POST / 4 - 0.015), look.pole)
		end
		lamp(model, f, LAMP_AT + up, look)
		model.Parent = parent
	end
	if spot.reach then
		-- (an arm off the deck's side, to its post, or to right under the feet of one of your own)
		local into, y = f:VectorToWorldSpace(Vector3.new(spot.toward[1], 0, 0)), if one.own then -0.25 else -0.45
		LightParts.bar(model, "LightBase", at(y) - into * 0.35, at(y) + into * (spot.reach + 0.3), 0.5, 0.5, look.pole, true)
	end
	model.Name = "WLight"
	model.PrimaryPart = nil
	model.WorldPivot = f
	model:SetAttribute("Warns", one.warns)
end

return LightWarnings
