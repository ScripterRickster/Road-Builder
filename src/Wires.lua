--[[
	Wires: Overhead wires over tracks (Overhead Wires, see the Wires / Signals tab; a tram line's too, see Trams): what holds
	them up every Mast Spacing or less - closer round curves, for the wire between two to stay over the track - and the wires:
	a contact wire Wire Height over the rails, and with Catenary a messenger wire over it that carries it by droppers. Masts
	stand beside the tracks, each with an arm over one (Side), between two, an arm to either (Between Tracks), or either side
	of them all under a beam (Portals, and along a station: behind its platforms); in a tunnel the contact wire alone hangs from
	its roof, and under a road or track carried over it too low for the rest, from that, lower there if it has to be. Where no mast
	can stand (a road, another track) it's moved along, or left out. A mast can be a model of your own (see OwnGear).

	Wires.build(parent, J) hangs them along one path, J: { hp (see pathHelper), centers (each track's middle, out to its
	right), top (how high the rails' tops lie over it), gauge, beside (how far out from the middle a mast stands), set (the
	settings), free(q, s, room, behind) (whether a mast can stand at q, by s along it: see Trackside.site), foot(q, s, x) (the
	height its foot stands at, and whether on the ground), ceiling(s, x) (in a tunnel, how high over the path its roof is there;
	nil outside), decks(c, limit), under(q, s) (optional: what's carried over it, see Trackside.site), platforms (its stations': see
	StopSites.along), open ({ start, finish }: whether nothing goes on from there), from, to (the stretch of it; all) }; heights over
	the path otherwise.
]]

local Config = require(script.Parent.Config)
local CustomMaterials = require(script.Parent.CustomMaterials)
local OwnGear = require(script.Parent.OwnGear)
local OwnModels = require(script.Parent.OwnModels)
local RoadData = require(script.Parent.RoadData)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local toColor = Config.toColor
local Materials = CustomMaterials.Materials

local Wires: any = {}

-- How far over the contact wire the messenger wire is held at a mast, and how near it that comes half way between two that
-- stand Mast Spacing apart; how far apart droppers hang; how far the contact wire swings from side to side over straight
-- track (so it wears a pantograph evenly), and the furthest off the track's middle it may be held; the shortest span.
local SYSTEM, LEAST, DROPPER, STAGGER, OFF, SHORTEST = 4, 1.1, 9, 0.45, 1.1, 16
-- (how high over its rails a train's top is, which leans out furthest where they're banked)
local LEANS = 14.5
local THICK, THIN = 0.12, 0.07
-- (under a deck: how far below it the contact wire hangs, or at the least where a train only just fits under; how low over the rails it
-- goes for one; how near a mast stands to one, and how far apart it's held there)
local DROP, TIGHT, LOWEST, OFF_DECK, HELD = 1.1, 0.4, 11, 8, 24
local INSULATOR = { 96, 62, 48 }
local METAL = Enum.Material.Metal
-- (a cylinder's own length runs along its x)
local STANDING = CFrame.Angles(0, 0, math.pi / 2)

local function get(set: any, key: string): any
	local v = set[key]
	return if v == nil then DEFAULTS[key] else v
end

-- How high over the rails the highest of the wires' masts reaches, with settings `set`: in a tunnel (inside), what holds the
-- contact wire up.
function Wires.reach(set: any, inside: boolean?): number
	local height = math.max(tonumber(get(set, "WireHeight")) or 18, 6)
	if inside then
		return height + 0.9
	end
	return height + (if get(set, "WireCatenary") then SYSTEM else 1.2) + (if get(set, "WireMasts") == "Portals" then 2.6 else 1.3)
end

-- What builds into `parent` with settings `set`: made (its part count), ropes (the wires still to be made ropes).
local function newKit(parent: any, set: any): any
	return { parent = parent, set = set, made = 0, ropes = {}, asRopes = get(set, "WiresAs") ~= "Parts" }
end
local function part(K: any, name: string, size: any, cf: any, look: string?, color: any?, shape: Enum.PartType?): any
	local p: any = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	if look == "Wire" then
		p.Material, p.Color = METAL, toColor(S.WireColor)
	elseif look then
		Materials.paint(p, look .. "Material")
		p.Color = toColor(S[look .. "Color"])
	else
		p.Material, p.Color = METAL, toColor(color)
	end
	p.Size, p.CFrame = size, cf
	p.Parent = K.parent
	K.made += 1
	return p
end
-- (a round bar from a to b)
local function tube(K: any, name: string, a: any, b: any, d: number, look: string?, color: any?): any
	local v = b - a
	if v.Magnitude < 0.02 then
		return nil
	end
	local x = v.Unit
	local up = if math.abs(x.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local z = x:Cross(up).Unit
	local p = part(K, name, Vector3.new(v.Magnitude, d, d), CFrame.fromMatrix((a + b) / 2, x, z:Cross(x), z), look, color, Enum.PartType.Cylinder)
	p.CanCollide = false
	return p
end
local function wire(K: any, name: string, a: any, b: any, d: number)
	if (b - a).Magnitude < 0.05 then
		return
	end
	if K.asRopes then
		table.insert(K.ropes, { name = name, a = a, b = b, d = d })
	else
		tube(K, name, a, b, d, "Wire")
	end
end
-- Wires As: Rope Constraints: the wires made ropes, no part each, between attachments (one where wires meet) on invisible,
-- locked parts, one for every few spans (so they stream in with what's round them).
local function tieRopes(K: any)
	if #K.ropes == 0 then
		return
	end
	local color = BrickColor.new(toColor(get(K.set, "WireColor")))
	local holders: { [string]: any } = {}
	for _, r in K.ropes do
		local mid = (r.a + r.b) / 2
		local cell = string.format("%d,%d", math.floor(mid.X / 256), math.floor(mid.Z / 256))
		local h = holders[cell]
		if not h then
			local p: any = Instance.new("Part")
			p.Name = "WireRopes"
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Transparency, p.Locked, p.Size = 1, true, Vector3.one
			p.CFrame = CFrame.new(mid)
			K.made += 1
			h = { part = p, at = mid, ends = {} }
			holders[cell] = h
			p.Parent = K.parent
		end
		local function attach(q: any): any
			local key = string.format("%.3f,%.3f,%.3f", q.X, q.Y, q.Z)
			local a = h.ends[key]
			if not a then
				a = Instance.new("Attachment")
				a.Name = "WireEnd"
				a.CFrame = CFrame.new(q - h.at)
				a.Parent = h.part
				h.ends[key] = a
			end
			return a
		end
		local rope = Instance.new("RopeConstraint")
		rope.Name = r.name
		rope.Attachment0, rope.Attachment1 = attach(r.a), attach(r.b)
		rope.Length = (r.b - r.a).Magnitude
		rope.Thickness = r.d
		rope.Color = color
		rope.Visible = true
		rope.Parent = h.part
	end
	K.ropes = {}
end

-- J's middle s along it: the point, the way out to its right (level), the same leaning as the track does there, the way
-- straight up from its rails, and how it leans (studs up per stud out).
local function frameAt(J: any, s: number): (any, any, any, any, number)
	local p, sg, _, t = J.hp.point(s)
	local k = if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * t / math.max(sg.len, 1e-9) else 0
	local r = Vector3.new(sg.r.X, 0, sg.r.Z).Unit
	local across = Vector3.new(r.X, k, r.Z).Unit
	return p, r, across, across:Cross(sg.d).Unit, k
end
Wires.frameAt = frameAt

-- How tightly path hp turns within `reach` studs of s: 1 / the radius (+: to its left), and how tightly it bends up or down.
local function bendAt(hp: any, s: number, reach: number): (number, number)
	local segs, turn, cum, total = hp.segs, hp.pd.turn, hp.cum, hp.total
	local best, dip = 0, 0
	for v = if hp.closed then 1 else 2, #segs do
		local apart = math.abs(cum[v] - s)
		if hp.closed then
			apart = math.min(apart, total - apart)
		end
		local a, b = segs[if v > 1 then v - 1 else #segs], segs[v]
		if apart <= reach + math.max(a.len, b.len) / 2 then
			local each = math.max((a.len + b.len) / 2, 1)
			local k = (turn[v] or 0) / each
			if math.abs(k) > math.abs(best) then
				best = k
			end
			dip = math.max(dip, math.abs(b.d.Y - a.d.Y) / each)
		end
	end
	return best, dip
end
Wires.bendAt = bendAt

-- How far apart what holds a wire up may stand round s along hp, `most` at the most: closer round curves, so the wire between
-- two is never far off the track's middle, and over crests and dips, so it's never far off its height.
local function apartAt(hp: any, s: number, most: number): number
	local bend, dip = bendAt(hp, s, 14)
	return math.clamp(math.min(3.6 / math.sqrt(math.max(math.abs(bend), 1e-6)), 2.4 / math.sqrt(math.max(dip, 1e-6))), SHORTEST, most)
end

-- Where along J (from `a` to `b`) its wires are held up: evenly, as far apart as they may be (see apartAt).
local function stations(J: any, a: number, b: number, most: number): { number }
	local len = b - a
	local out = {}
	if len <= 1 then
		return { (a + b) / 2 }
	end
	local n = math.max(math.ceil(len / 6), 2)
	local sums = table.create(n + 1, 0)
	for i = 1, n do
		sums[i + 1] = sums[i] + len / n / apartAt(J.hp, a + len * (i - 0.5) / n, most)
	end
	local spans = math.max(math.ceil(sums[n + 1] - 0.05), 1)
	local k = 1
	for i = 0, if J.hp.closed then spans - 1 else spans do
		local want = sums[n + 1] * i / spans
		while k < n and sums[k + 1] < want do
			k += 1
		end
		local f = math.clamp((want - sums[k]) / math.max(sums[k + 1] - sums[k], 1e-9), 0, 1)
		table.insert(out, a + len * (k - 1 + f) / n)
	end
	return out
end

-- A mast at q (its middle, in plan), its foot at y0 and its top at y1; r: out across the track. style, look (optional): what
-- it is and whose Material and Color it has (Mast Style, the wires' masts').
local function mast(K: any, q: any, r: any, y0: number, y1: number, onGround: boolean, style: string?, look: string?)
	local h = y1 - y0
	style, look = style or get(K.set, "WireMastStyle"), look or "WireMast"
	if h < 1 then
		return
	end
	local cf = CFrame.fromMatrix(Vector3.new(q.X, (y0 + y1) / 2, q.Z), r, Vector3.yAxis)
	if style == "Round Pole" then
		part(K, "WireMast", Vector3.new(h, 0.62, 0.62), cf * STANDING, look, nil, Enum.PartType.Cylinder)
	elseif style == "Concrete" then
		part(K, "WireMast", Vector3.new(0.8, h, 0.6), cf, look)
	elseif style == "Lattice" then
		for _, e in { -1, 1 } do
			part(K, "WireMast", Vector3.new(0.16, h, 0.5), cf * CFrame.new(e * 0.36, 0, 0), look)
		end
		local n = math.max(math.round(h / 1.6), 1)
		local up = h / n
		local lean = math.atan2(0.64, up)
		for i = 1, n do
			part(K, "WireMast", Vector3.new(0.09, math.sqrt(up * up + 0.64 * 0.64), 0.09),
				cf * CFrame.new(0, -h / 2 + (i - 0.5) * up, 0) * CFrame.Angles(0, 0, if i % 2 == 0 then lean else -lean), look)
		end
	else
		for _, e in { -1, 1 } do
			part(K, "WireMast", Vector3.new(0.12, h, 0.62), cf * CFrame.new(e * 0.3, 0, 0), look)
		end
		part(K, "WireMast", Vector3.new(0.5, h, 0.12), cf, look)
	end
	if onGround then
		part(K, "WireFooting", Vector3.new(1.7, 1.2, 1.7), CFrame.fromMatrix(Vector3.new(q.X, y0 + 0.35, q.Z), r, Vector3.yAxis), nil, { 158, 156, 150 }).Material =
			Enum.Material.Concrete
	end
end

-- An arm from a mast to the wires of one track: mastAt(y): the mast's face at that height; C, M: where the contact and the
-- messenger wire are held (M nil: none); out: the way from the wires to the mast.
local function arm(K: any, mastAt: (number) -> any, C: any, M: any, out: any)
	local function insulator(a: any, b: any)
		local v = (b - a).Unit
		tube(K, "WireInsulator", a + v * 0.15, a + v * 1.1, 0.36, nil, INSULATOR)
	end
	local low = mastAt(C.Y + 0.8)
	local past = C - out * 0.9 + Vector3.new(0, 0.8, 0)
	tube(K, "WireArm", low, past, 0.17, "WireMast")
	insulator(low, past)
	tube(K, "WireArm", past, C + Vector3.new(0, 0.05, 0), 0.1, "WireMast")
	if M then
		local high = mastAt(M.Y + 0.3)
		tube(K, "WireArm", high, M, 0.12, "WireMast")
		insulator(high, M)
		tube(K, "WireArm", low, M, 0.2, "WireMast")
	else
		-- (a stay from the mast's top down to the bracket's end)
		tube(K, "WireArm", mastAt(C.Y + 1.9), low:Lerp(past, 0.72), 0.09, "WireMast")
	end
end

-- How high over the rails a contact wire hung at `height` elsewhere hangs under a deck that comes down to `room` over them; nil: that's
-- too low for one at all.
local function lowered(height: number, room: number): number?
	local low = math.min(height, math.max(room - DROP, math.min(room - TIGHT, LEANS + 0.3)))
	return if low >= LOWEST then low else nil
end
-- What holds a contact wire at C from `over` studs above it, straight up (half: how long its insulator is; deep: how far into what's
-- there it goes).
local function hanger(K: any, C: any, up: any, over: number, half: number, look: string, deep: number?)
	local foot = C + up * half
	tube(K, "WireArm", C + up * (over + (deep or 0.05)), foot, 0.14, look)
	tube(K, "WireInsulator", foot + up * half, foot - up * 0.05, 0.34, nil, INSULATOR)
	tube(K, "WireArm", foot, C + up * 0.05, 0.1, look)
end

-- What holds J's wires up at s, if anything can: { posts ({ x, q, foot, ground }), arms ({ post, j (which track) }), beam (from
-- and to across), roof }; nil: nothing can stand there.
local function supportAt(J: any, s: number): any
	local count = #J.centers
	if J.ceiling and J.ceiling(s, 0) then
		return { posts = {}, arms = {}, roof = true }
	end
	local p, r, _, _, k = frameAt(J, s)
	-- (how far a train leans out over a banked track, out to its right: a mast stands clear of that, there and a little way on
	-- either side of it, where the bank may be steeper)
	local lean = -k * (LEANS + J.top)
	local function beside(side: number): number
		local out = 0
		for d = -3, 3, 1.5 do
			local at = if J.hp.closed then (s + d) % J.hp.total else math.clamp(s + d, 0, J.hp.total)
			local _, _, _, _, there = frameAt(J, at)
			out = math.max(out, -side * there * (LEANS + J.top))
		end
		return side * math.max(J.beside, J.centers[count] + 1.05 * J.gauge + out + 0.45)
	end
	-- (more: how much further out it may stand, where it can't there)
	local function post(x: number, behind: boolean?, more: number?): any
		for out = 0, more or 0, 1.5 do
			local at = if x < 0 then x - out else x + out
			local q = p + r * at
			if J.free(q, s, nil, behind) then
				local foot, ground = J.foot(q, s, at)
				return { x = at, q = q, foot = foot, ground = ground }
			end
		end
		return nil
	end
	-- (a beam over all the tracks, on a post either side, or held out from one)
	local function over(left: any, right: any): any
		if not left and not right then
			return nil
		end
		local posts = {}
		if left then
			table.insert(posts, left)
		end
		if right then
			table.insert(posts, right)
		end
		-- (past where its last wire hangs from it)
		local reach = J.centers[count] + 2.1
		return { posts = posts, arms = {}, beam = { if left then left.x else -reach, if right then right.x else reach } }
	end
	-- (along a station: behind its platforms; one that's a model of yours, as far out as that reaches there)
	for _, pl in J.platforms or {} do
		for _, lap in if J.hp.closed then { -J.hp.total, 0, J.hp.total } else { 0 } do
			if s + lap > pl[1] - 1 and s + lap < pl[2] + 1 then
				local more = if pl.yours then 15 else 0
				return over(post(if pl.sides[-1] then -pl.sides[-1] - 1 else beside(-1), true, more),
					post(if pl.sides[1] then pl.sides[1] + 1 else beside(1), true, more))
			end
		end
	end
	local kind = get(J.set, "WireMasts")
	local spacing = if count >= 2 then J.centers[2] - J.centers[1] else 0
	-- (room for a mast between two tracks, a train on each)
	local between = kind == "Between Tracks" and count >= 2 and spacing >= 2.1 * J.gauge + 1.1 + math.abs(lean)
	if between then
		local posts, arms = {}, {}
		for j = 1, count - 1, 2 do
			local mid = post((J.centers[j] + J.centers[j + 1] + lean) / 2)
			if not mid then
				return nil
			end
			table.insert(posts, mid)
			table.insert(arms, { post = mid, j = j })
			table.insert(arms, { post = mid, j = j + 1 })
		end
		if count % 2 == 1 then
			local last = post(beside(1))
			if not last then
				return nil
			end
			table.insert(posts, last)
			table.insert(arms, { post = last, j = count })
		end
		return { posts = posts, arms = arms }
	end
	local right, left = post(beside(1)), post(beside(-1))
	if kind ~= "Portals" and count == 1 then
		local one = if J.first == -1 then left or right else right or left
		return if one then { posts = { one }, arms = { { post = one, j = 1 } } } else nil
	elseif kind ~= "Portals" and count == 2 and left and right then
		return { posts = { left, right }, arms = { { post = left, j = 1 }, { post = right, j = 2 } } }
	end
	return over(left, right)
end

-- How far out from the middle of a track laid out as L (see Rails.layout) its wires' masts stand at the least.
function Wires.beside(L: any): number
	return math.max(L.flat, L.clear) + 0.45
end

-- What holds the wires up over straight, level track laid out as L, with settings `set`, where nothing's in its way: as supportAt says it.
function Wires.across(L: any, set: any): any
	local seg = { r = Vector3.new(1, 0, 0), d = Vector3.new(0, 0, -1), len = 1 }
	return supportAt({
		centers = L.centers, gauge = L.gauge, top = L.top, beside = Wires.beside(L), set = set,
		hp = { total = 100, closed = false, point = function(s: number): (any, any, number, number)
			return Vector3.new(0, 0, -s), seg, 1, 0
		end },
		free = function(): boolean
			return true
		end,
		foot = function(): (number, boolean)
			return 0, true
		end,
	}, 50)
end

-- (Wires.build's, J.set in force)
local function hangAll(parent: any, J: any): (number, { number }, { any })
	local set = J.set
	local K = newKit(parent, set)
	local height = math.max(tonumber(get(set, "WireHeight")) or 18, 6)
	local catenary = get(set, "WireCatenary") == true
	local most = math.clamp(tonumber(get(set, "WireSpacing")) or 60, SHORTEST, 200)
	local system = if catenary then SYSTEM else 0
	local hp, closed = J.hp, J.hp.closed
	local total = hp.total
	local own = OwnModels.of("Mast", set)
	local open = J.open or {}
	local from, to = J.from or 0, J.to or total
	-- (an end others go on from: half a span short of it, the next one's first mast as far past it)
	local first, last = from, to
	if not closed then
		first = from + math.min(if open.start then 2.5 else apartAt(hp, from + most / 4, most) / 2, (to - from) / 2)
		last = to - math.min(if open.finish then 2.5 else apartAt(hp, to - most / 4, most) / 2, (to - from) / 2)
	end
	-- (what's carried over each track too low for its wires as they are: { from, to, height (its wire's there), at (its underside at s) };
	-- shut: too low for any)
	local decks: { { any } }, shut: { any } = {}, {}
	for j, c in J.centers do
		decks[j] = {}
		for _, d in if J.decks then J.decks(c, J.top + height + system + 0.6) else {} do
			local low = lowered(height, d[3] - J.top)
			table.insert(if low then decks[j] else shut, { from = d[1], to = d[2], height = low, at = d[4] })
		end
	end
	local function byDeck(s: number): boolean
		for _, each in { shut, table.unpack(decks) } do
			for _, d in each do
				if s > d.from - OFF_DECK and s < d.to + OFF_DECK then
					return true
				end
			end
		end
		return false
	end
	local held, stand, posts = {}, {}, {}
	local list = stations(J, first, last, most)
	for i, s in list do
		local gap = if #list > 1 then (if i < #list then list[i + 1] - s else s - list[i - 1]) else most
		-- (where nothing can stand there: as near by as something can)
		for try = 0, 2 * math.floor(0.46 * gap / 1.5) do
			local at = s + (if try % 2 == 1 then 1 else -1) * 1.5 * math.ceil(try / 2)
			if (closed or (at >= from + 0.5 and at <= to - 0.5)) and not byDeck(at) then
				local found = supportAt(J, at)
				-- (nor its arms, or its beam, through the edge of what's carried over the track at a slant)
				if found and J.under and not found.roof then
					local p, r = frameAt(J, at)
					local spans = {}
					for _, one in found.arms do
						-- (an arm reaches a little past the wire)
						local x = J.centers[one.j]
						table.insert(spans, { one.post.x, x + (if x > one.post.x then 1 else -1) })
					end
					if found.beam then
						table.insert(spans, found.beam)
					end
					for _, span in spans do
						local n = math.max(math.ceil(math.abs(span[2] - span[1]) / 1.5), 1)
						for i = 0, n do
							if found and J.under(p + r * (span[1] + (span[2] - span[1]) * i / n), at) then
								found = nil
							end
						end
					end
				end
				if found then
					found.s = at
					table.insert(held, found)
					break
				end
			end
		end
	end
	table.sort(held, function(a: any, b: any): boolean
		return a.s < b.s
	end)
	-- (in a tunnel twice as many: nothing but the contact wire to carry itself)
	local rows = {}
	for i, h in held do
		if i > 1 and h.roof and held[i - 1].roof and h.s - held[i - 1].s > 24 then
			table.insert(rows, { s = (h.s + held[i - 1].s) / 2, roof = true, posts = {}, arms = {} })
		end
		table.insert(rows, h)
	end
	-- (each track's own under a deck, at its edges and as often as need be between)
	for j, each in decks do
		for _, d in each do
			local len, apart = d.to - d.from, HELD
			for s = d.from, d.to, 6 do
				apart = math.min(apart, apartAt(hp, s, HELD))
			end
			local n = if len < 4 then 0 else math.max(math.ceil((len - 0.6) / apart), 1)
			for i = 0, n do
				local s = if n == 0 then (d.from + d.to) / 2 else d.from + 0.3 + (len - 0.6) * i / n
				table.insert(rows, { s = s, roof = true, posts = {}, arms = {}, track = j, deck = d })
			end
		end
	end
	table.sort(rows, function(a: any, b: any): boolean
		return a.s < b.s
	end)
	held = rows

	-- where each holds each track's wires, and what does
	for i, h in held do
		local p, r, across, up, k = frameAt(J, h.s)
		local function at(x: number, over: number): any
			return p + across * x + up * (J.top + over)
		end
		local a = held[i - 1] or (if closed then held[#held] else nil)
		local b = held[i + 1] or (if closed then held[1] else nil)
		local span = most
		if a and b then
			span = ((h.s - a.s) % math.max(total, 1) + (b.s - h.s) % math.max(total, 1)) / 2
		end
		local bend = bendAt(hp, h.s, 10)
		-- (held to the outside of a curve, as the wire between two cuts it short; from side to side where it's straight)
		local off = math.clamp(span * span * bend / 16, -OFF, OFF)
		off += STAGGER * math.max(1 - math.abs(off) / 0.6, 0) * (if i % 2 == 0 then 1 else -1)
		h.at = {}
		for j, c in J.centers do
			if h.track and h.track ~= j then
				continue
			end
			local mine = if h.track then 0 elseif #J.centers > 1 and j % 2 == 0 and math.abs(bend) < 1e-3 then -off else off
			h.at[j] = {
				C = at(c + mine, if h.deck then h.deck.height else height), M = if catenary and not h.roof then at(c + mine, height + system) else nil,
				up = up,
			}
		end
		if h.roof then
			for j, c in J.centers do
				local w = h.at[j]
				if not w then
					continue
				end
				local over = if h.deck then h.deck.height else height
				-- (a tunnel's roof right over where it hangs: a round one's higher toward its middle)
				local out = c + (w.C - at(c, over)):Dot(across)
				local room = ((if h.deck then h.deck.at(h.s) else J.ceiling(h.s, out)) or (J.top + over + 1.5)) - J.top - over
				-- (its insulator as long as there's room for under a deck)
				-- (well into a deck: a wide one's a little higher or lower round a bend than its middle says)
				hanger(K, w.C, up, if h.deck then room else math.max(room, 0.6), if h.deck then math.min(0.45 * room, 0.5) else 0.5, "WireMast",
					if h.deck then 0.3 else nil)
			end
			continue
		end
		local lift = J.top + height + system + (if h.beam then 2.4 else 1)
		for _, post in h.posts do
			table.insert(posts, { q = post.q, right = r, foot = post.foot, top = p.Y + k * post.x + lift })
			if own then
				-- (its front to the tracks: to the one on its left, between two)
				local first = #J.centers > 1 and post.x < J.centers[1] or #J.centers == 1 and post.x < 0
				post.face = OwnGear.mast(K, own, post.q, r * (if first then 1 else -1), post.foot, p.Y + k * post.x + lift)
			else
				mast(K, post.q, r, post.foot, p.Y + k * post.x + lift, post.ground)
			end
			table.insert(stand, h.s)
		end
		for _, arms in h.arms do
			local post, w = arms.post, h.at[arms.j]
			local side = if post.x > J.centers[arms.j] then 1 else -1
			arm(K, function(y: number): any
				return Vector3.new(post.q.X, y, post.q.Z) - r * (side * (post.face or 0.34))
			end, w.C, w.M, r * side)
		end
		if h.beam then
			-- (two chords, laced; each track's wires hung from it)
			local x0, x1 = h.beam[1], h.beam[2]
			local low = J.top + height + system + 1.1
			local function on(x: number, y: number): any
				return p + r * x + Vector3.new(0, k * x + y, 0)
			end
			for _, y in { low, low + 1.1 } do
				local a0, a1 = on(x0, y), on(x1, y)
				local x = (a1 - a0).Unit
				part(K, "WireBeam", Vector3.new((a1 - a0).Magnitude, 0.2, 0.42), CFrame.fromMatrix((a0 + a1) / 2, x, x:Cross(r:Cross(Vector3.yAxis)).Unit * -1),
					"WireMast")
			end
			local n = math.max(math.round((x1 - x0) / 1.7), 2)
			for m = 0, n - 1 do
				local a0, a1 = x0 + (x1 - x0) * m / n, x0 + (x1 - x0) * (m + 1) / n
				tube(K, "WireBeam", on(a0, if m % 2 == 0 then low else low + 1.1), on(a1, if m % 2 == 0 then low + 1.1 else low), 0.12, "WireMast")
			end
			for j, c in J.centers do
				local w = h.at[j]
				local side = if c > (x0 + x1) / 2 then 1 else -1
				if w.M then
					tube(K, "WireInsulator", Vector3.new(w.M.X, p.Y + k * c + low, w.M.Z), w.M, 0.34, nil, INSULATOR)
				end
				local drop = on(c + side * 1.9, low)
				local foot = Vector3.new(drop.X, w.C.Y + 0.8, drop.Z)
				local past = w.C - r * (side * 0.9) + Vector3.new(0, 0.8, 0)
				tube(K, "WireArm", drop, foot, 0.17, "WireMast")
				tube(K, "WireArm", foot + r * (side * 0.1), past, 0.14, "WireMast")
				tube(K, "WireArm", past, w.C + Vector3.new(0, 0.05, 0), 0.1, "WireMast")
			end
		end
	end

	-- the wires from one to the next; half: only to the middle of a span (where another track's go on from there)
	local function hang(a: any, b: any, half: boolean?)
		wire(K, "ContactWire", a.C, b.C, THICK)
		if not (a.M or b.M) then
			return
		end
		-- (at a tunnel's mouth it comes down to the contact wire)
		local m0, m1 = a.M or a.C + a.up * 0.45, b.M or b.C + b.up * 0.45
		local len = (m1 - m0).Magnitude * (if half then 2 else 1)
		local sag = (system - LEAST) * math.min((len / most) ^ 2, 1)
		if not (a.M and b.M) then
			sag = 0
		end
		local n = math.max(math.round(len / DROPPER), 2)
		if half then
			n = math.max(math.ceil(n / 2), 1)
		end
		local before = m0
		for i = 1, n do
			local f = i / n
			local u = if half then f / 2 else f
			local q = m0:Lerp(m1, f) - a.up * (4 * sag * u * (1 - u))
			wire(K, "MessengerWire", before, q, THICK)
			if i < n or half then
				wire(K, "Dropper", q, a.C:Lerp(b.C, f), THIN)
			end
			before = q
		end
	end
	for j, c in J.centers do
		local at = {}
		for _, h in held do
			if h.at[j] then
				table.insert(at, h.at[j])
			end
		end
		for i = 1, #at - (if closed then 0 else 1) do
			hang(at[i], at[i % #at + 1])
		end
		if not closed and #at > 0 then
			for e, w in { start = at[1], finish = at[#at] } do
				if not open[e] then
					local s = if e == "start" then from else to
					local p, _, across, up = frameAt(J, s)
					local roof, high = J.ceiling and J.ceiling(s, 0), height
					for _, d in decks[j] do
						if s > d.from - 0.5 and s < d.to + 0.5 then
							roof, high = true, d.height
						end
					end
					local here = p + across * c + up * (J.top + high)
					hang(w, { C = here, M = if catenary and not roof then here + up * system else nil, up = up }, w.M ~= nil and not roof)
				end
			end
		end
	end
	tieRopes(K)
	return K.made, stand, posts
end
-- Hangs the wires along J (see above) into parent. Returns the part count, where along it anything stands (its masts, for
-- what else goes beside the track to keep clear of), and those: { { q (in plan), foot, top (their heights) } }.
function Wires.build(parent: any, J: any): (number, { number }, { any })
	return RoadData.withSettings(J.set, function(): (number, { number }, { any })
		return hangAll(parent, J)
	end)
end

-- (for other wires: see Trams)
Wires.kit, Wires.part, Wires.tube, Wires.wire, Wires.tieRopes, Wires.mast, Wires.stations, Wires.get = newKit, part, tube, wire, tieRopes, mast, stations, get
-- (a pole beside a street, from foot to top; own (optional): the model of your own it is, its front `toward`)
function Wires.pole(K: any, q: any, foot: number, top: number, style: string, own: any?, toward: any?)
	if own then
		OwnGear.mast(K, own, q, toward or Vector3.xAxis, foot, top)
		return
	end
	mast(K, q, Vector3.xAxis, foot, top, false, style, "TramPole")
	part(K, "PoleBase", Vector3.new(0.5, 1.1, 1.1), CFrame.new(q.X, foot + 0.2, q.Z) * STANDING, "TramPole", nil, Enum.PartType.Cylinder)
end
Wires.SYSTEM, Wires.THICK, Wires.THIN, Wires.INSULATOR = SYSTEM, THICK, THIN, INSULATOR
Wires.lowered, Wires.hanger, Wires.OFF_DECK, Wires.HELD = lowered, hanger, OFF_DECK, HELD

return Wires
