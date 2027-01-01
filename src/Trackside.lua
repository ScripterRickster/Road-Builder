--[[
	Trackside: What stands beside a railway track, each only where its settings ask for it (the Wires / Signals tab): overhead
	wires (see Wires), signals every Signal Spacing for the trains each way (Rail Signals), in the look of Signal Style, and
	buffer stops at the ends nothing joins (Buffer Stops). Each is in a Model of its own in the track's (OverheadWires,
	RailSignals, BufferStops). They keep clear of roads, of other tracks and what stands by those, and of platforms, and out from
	under a road or track they'd reach up into (Trackside.site); they stand on a bridge's deck where the track is on one, and leave
	tunnels be, but for the contact wire. With Ground Under Roads on (Terrain tab) they reach down to the lower of the ground as it was
	and as it'll be, in a cutting and on a bank.

	A signal is built in a frame of its own: x to the driver's left, y up from the ground, z on the way the train goes, so what
	the driver reads faces -z. A signal or a buffer stop can be a model of your own (see OwnGear).
]]

local Bridges = require(script.Parent.Bridges)
local Config = require(script.Parent.Config)
local CrossingGear = require(script.Parent.CrossingGear)
local Mirror = require(script.Parent.Mirror)
local OwnGear = require(script.Parent.OwnGear)
local OwnModels = require(script.Parent.OwnModels)
local Rails = require(script.Parent.Rails)
local RailWorks = require(script.Parent.RailWorks)
local SignalScript = require(script.Parent.SignalScript)
local Stands = require(script.Parent.Stands)
local Wires = require(script.Parent.Wires)

local DEFAULTS, GROUND = Config.DEFAULTS, Config.GROUND
local kit, lettering = CrossingGear.kit, CrossingGear.lettering

local Trackside: any = {}

local WHITE, RED, BLACK, YELLOW = { 238, 238, 235 }, { 190, 34, 34 }, { 24, 24, 26 }, { 240, 196, 40 }
local STEEL, GREY, CONCRETE, WOOD = { 150, 153, 156 }, { 92, 95, 98 }, { 165, 163, 157 }, { 104, 80, 60 }
local PLASTIC, METAL, NEON = Enum.Material.SmoothPlastic, Enum.Material.Metal, Enum.Material.Neon
-- (a signal's lamps, dark and lit)
local LAMPS = {
	Red = { { 74, 14, 17 }, { 255, 45, 40 } }, Yellow = { { 92, 70, 12 }, { 255, 196, 40 } }, Green = { { 10, 60, 38 }, { 60, 255, 150 } },
}
Trackside.LAMPS = LAMPS
-- (how far up a semaphore's arm stands for each, in degrees)
local ARM = { Red = 0, Yellow = 45, Green = 88 }
-- (how far along the track a signal reaches either way, its lamps' hoods and its ladder)
local DEEP = 1.2
-- (how much further down something goes into ground that's shaped: cells of terrain come out up to that much lower than they're asked to)
local INTO = 0.3
-- (what a road is paved with, its intersections' corners too)
local PAVED = { Road = true, RoadTaper = true, Sidewalk = true, Curb = true, Island = true, IslandCurb = true }
-- (what of a bridge isn't beside its deck: see Trackside.site)
local DECK = { BridgeDeck = true, BridgePier = true, BridgeAbutment = true, BridgeRailing = true }

local function get(set: any, key: string): any
	local v = set[key]
	return if v == nil then DEFAULTS[key] else v
end
local function flatOf(v: any): any
	return Vector3.new(v.X, 0, v.Z).Unit
end

--------------------------------------------------------------------------------
-- Where things can stand
--------------------------------------------------------------------------------

-- Where something can stand beside track T (id): info: { recs, tracks, surfaceOf(id) (what each of those takes up: see Stands),
-- switches, works (its bridges and tunnels: see RailWorks), exclude (what the ground is never looked for on), platforms (its
-- stations': see StopSites.along), posts (what stands by the other roads and tracks: see Stands) }. Returns { free(q, s, room,
-- behind, top, deep) (whether something `room` studs wide, and `deep` either way along it, can stand at q, by s along it, clear of
-- roads, tracks, platforms and what stands by others; behind: it stands behind the platforms; top: how high over the path it
-- reaches, clear of what's carried over it), foot(q, s, x) (the height its foot stands at there, x out to the track's right,
-- whether that's on the ground, and how high the ground comes round it where its foot goes on down through a bank), beside (how far out from the track's middle a mast stands), bridged(s), framed(q, s, boxes, dir),
-- under(q, s, top) (whether what's carried over it comes lower than `top` over the path there), decks(c, limit), held (the ids of the roads and tracks those are, as they've been found) }.
function Trackside.site(id: string, T: any, info: any): any
	local L, hp, works = T.L, T.hp, info.works
	local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
	for _, p in T.pd.path do
		x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
	end
	local function near(points: { any }): boolean
		local a0, b0, a1, b1 = math.huge, math.huge, -math.huge, -math.huge
		for _, p in points do
			a0, b0, a1, b1 = math.min(a0, p.X), math.min(b0, p.Z), math.max(a1, p.X), math.max(b1, p.Z)
		end
		return a1 >= x0 - 70 and a0 <= x1 + 70 and b1 >= z0 - 70 and b0 <= z1 + 70
	end
	-- what's in the way: { hp, lo, hi } (a path, and how far out to its left and right it takes up); and what may be carried over it
	local blocks, over = {}, {}
	local whose: { string } = {}
	local function carries(rid: string, U: any)
		table.insert(over, U.deck)
		-- (a ramp's own end, or a cul-de-sac's circle: the ramp, or the road)
		table.insert(whose, (string.gsub(rid, "~.*$", "")))
	end
	-- (the other tracks near it: { hp, L })
	local beds = {}
	for rid, rec in info.recs do
		if #rec.points >= 2 and near(rec.points) then
			local U = info.surfaceOf(rid)
			if U then
				table.insert(blocks, U)
				carries(rid, U)
			end
		end
	end
	local posts = {}
	for _, post in info.posts or {} do
		if post[1] > x0 - 70 and post[1] < x1 + 70 and post[2] > z0 - 70 and post[2] < z1 + 70 then
			table.insert(posts, post)
		end
	end
	for tid, rec in info.tracks do
		if tid ~= id and #rec.points >= 2 and near(rec.points) then
			-- (one that's banked as it leans: its trains lean with it)
			local banked = rec.settings.TrackBanked == true
			local O = if banked then info.switches.trackOf(tid) else info.switches.flat(tid)
			if O then
				table.insert(beds, O)
				local reach = 1.05 * O.L.gauge
				for _, c in O.L.centers do
					table.insert(blocks, { hp = O.hp, lo = c - reach, hi = c + reach, leans = if banked then O.L.top + 14.5 else nil })
				end
				local U = info.surfaceOf(tid)
				if U then
					carries(tid, U)
				end
			end
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = table.clone(info.exclude or {})
	for _, name in { Config.POINTS_FOLDER, Config.TEMPLATES_FOLDER } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(list, folder)
		end
	end
	params.FilterDescendantsInstances = list
	params.IgnoreWater = true
	-- (the ground as it'd be without this track's own cuttings and banks, where it has any: the terrain looked at by itself, see Bridges.soil)
	local bare = Bridges.bare(T.rec)
	local onto = params
	local terrain = if bare then workspace:FindFirstChildOfClass("Terrain") else nil
	if terrain then
		local all = table.clone(list)
		table.insert(all, terrain)
		onto = RaycastParams.new()
		onto.FilterType = Enum.RaycastFilterType.Exclude
		onto.FilterDescendantsInstances = all
		onto.IgnoreWater = true
	end
	local shaped, fitted = GROUND.asked(T.rec.settings), T.rec.settings.GroundMode == GROUND.MODES[3]
	local strip = math.max(tonumber(get(T.rec.settings, "GroundBeside")) or 0, GROUND.LOOK)
	local slope = math.max(tonumber(get(T.rec.settings, "GroundSlope")) or 0, 0.1)

	local function within(ranges: { any }, s: number, more: number): boolean
		for _, r in ranges do
			for _, lap in if hp.closed then { -hp.total, 0, hp.total } else { 0 } do
				if s + lap > r[1] - more and s + lap < r[2] + more then
					return true
				end
			end
		end
		return false
	end
	-- what of its own bridge stands beside its deck (a truss's members, an arch's, towers): each from end to end, and how thick
	local beams: { any } = {}
	for _, p in if works.bridge then works.bridge:GetDescendants() else {} do
		if p:IsA("BasePart") and p.Transparency < 1 and not DECK[p.Name] then
			local cf, size = p.CFrame, p.Size
			local long = math.max(size.X, size.Y, size.Z)
			local axis = if size.X == long then cf.XVector elseif size.Y == long then cf.YVector else cf.ZVector
			local a, b = cf.Position - axis * (long / 2), cf.Position + axis * (long / 2)
			table.insert(beams, { a = a, b = b, long = long, thick = (size.X + size.Y + size.Z - long) / 4 })
		end
	end
	local site: any = { beside = Wires.beside(L), beams = #beams > 0, held = {} }
	-- Whether any of those comes in among what would stand at q, by s along it: boxes { from, to (out across the track from q), low, high (over
	-- the path), back, front (behind and before it, for trains going `dir` along the path) }.
	function site.framed(q: any, s: number, boxes: { { number } }, dir: number): boolean
		if #beams == 0 then
			return false
		end
		local p, sg = hp.point(s)
		local r = flatOf(sg.r)
		local f = r:Cross(Vector3.yAxis) * dir
		for _, m in beams do
			local a, b, k = m.a, m.b, 7 + m.thick
			if math.min(a.X, b.X) < q.X + k and math.max(a.X, b.X) > q.X - k and math.min(a.Z, b.Z) < q.Z + k and math.max(a.Z, b.Z) > q.Z - k then
				local n = math.max(math.ceil(m.long / 0.6), 1)
				for i = 0, n do
					local v = a:Lerp(b, i / n) - q
					local x, z, y = v:Dot(r), v:Dot(f), q.Y + v.Y - p.Y
					for _, box in boxes do
						if x > box[1] - m.thick and x < box[2] + m.thick and y > box[3] - m.thick and y < box[4] + m.thick
							and z > box[5] - m.thick and z < box[6] + m.thick then
							return true
						end
					end
				end
			end
		end
		return false
	end
	-- (whether a bridge carries it at s)
	function site.bridged(s: number): boolean
		return within(works.spans, s, 1)
	end
	-- (whether a road in the place lies there, at about the path's height y: past its edges too, at an intersection's corner)
	local built = workspace:FindFirstChild(Config.ROADS_FOLDER)
	local function paved(x: number, z: number, y: number): boolean
		local from = y + 8.5
		for _ = 1, if built then 8 else 0 do
			local hit = Mirror.raycast(Vector3.new(x, from, z), Vector3.new(0, y - 8.5 - from, 0), params)
			if not hit then
				return false
			elseif PAVED[hit.Instance.Name] and hit.Instance:IsDescendantOf(built) then
				return true
			end
			from = hit.Position.Y - 0.05
		end
		return false
	end
	function site.free(q: any, s: number, room: number?, behind: boolean?, top: number?, deep: number?): boolean
		local wide = (room or 1) / 2 + 0.35
		if within(works.tunnels, s, 3) or (not behind and within(info.platforms or {}, s, 1)) then
			return false
		end
		local y = hp.point(s).Y
		for _, b in blocks do
			local best, x, off, lean = math.huge, 0, math.huge, 0
			for _, sg in b.hp.segs do
				local fl2 = sg.d.X * sg.d.X + sg.d.Z * sg.d.Z
				if fl2 > 1e-12 then
					local t = math.clamp(((q.X - sg.a.X) * sg.d.X + (q.Z - sg.a.Z) * sg.d.Z) / fl2, 0, sg.len)
					local dx, dz = q.X - sg.a.X - sg.d.X * t, q.Z - sg.a.Z - sg.d.Z * t
					local d = dx * dx + dz * dz
					if d < best and math.abs(sg.a.Y + sg.d.Y * t - y) < 9 then
						best, x, off = d, dx * sg.r.X + dz * sg.r.Z, math.sqrt(d)
						lean = if b.leans and sg.k0 then -(sg.k0 + (sg.k1 - sg.k0) * t / math.max(sg.len, 1e-9)) * b.leans else 0
					end
				end
			end
			-- (off its end: not in its way)
			if x > b.lo + math.min(lean, 0) - wide and x < b.hi + math.max(lean, 0) + wide and off < math.abs(x) + wide then
				return false
			end
		end
		-- (on a bridge, off the deck of another there too; off one, down to the ground beside it, off whatever runs down there, or is on a
		-- bridge level with it, and off a road where it's wider than its lanes: for turn lanes added, or a wider road it meets)
		local bridged = site.bridged(s)
		for _, U in over do
			if Stands.heights(U, q.X, q.Z, wide, function(h: number, out: number, along: number, corner: boolean): boolean
				if h - y >= 9 then
					local off = if U.off then U.off(Vector3.new(q.X, h, q.Z), out, along) else 0
					return top ~= nil and h + math.min(off, 0) - U.under - (U.cap or 0) - 0.4 < y + top
				end
				-- (its own width: see above)
				local past = corner or out > U.hi + wide or out < U.lo - wide
				return if bridged then h - y > -9 else h - y <= -9 or past or (U.runs ~= nil and U.runs(along))
			end) then
				return false
			end
		end
		if #posts > 0 then
			local _, sg = hp.point(s)
			local own = Stands.new(q, flatOf(sg.r), (room or 1) / 2, deep or 0.5, y - 1, y + (top or 10))
			for _, post in posts do
				if Stands.touch(own, post) then
					return false
				end
			end
		end
		for _, k in { { 0, 0 }, { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } } do
			if paved(q.X + k[1] * wide, q.Z + k[2] * wide, y) then
				return false
			end
		end
		-- (nor in a station that's a model of yours, or has a floor that is, as it stands)
		for _, r in if behind then info.platforms or {} else {} do
			if r.yours and within({ r }, s, 1) then
				local tall = top or 17
				local at = Vector3.new(q.X, y + 1 + tall / 2, q.Z)
				for _, p in workspace:GetPartBoundsInBox(CFrame.new(if Mirror.active then Mirror.point(at) else at), Vector3.new(2 * wide, tall, 2 * wide)) do
					if p:IsDescendantOf(r.yours) then
						return false
					end
				end
			end
		end
		return true
	end
	function site.under(q: any, s: number, top: number): boolean
		local y = hp.point(s).Y
		for _, U in over do
			if Stands.heights(U, q.X, q.Z, 0.3, function(h: number, out: number, along: number): boolean
				local off = if U.off then U.off(Vector3.new(q.X, h, q.Z), out, along) else 0
				return h - y >= 9 and h + math.min(off, 0) - U.under - 0.4 < y + top
			end) then
				return true
			end
		end
		return false
	end
	-- Where a road or track over this one is carried lower than `limit` over the path, above the middle of the one of its tracks that
	-- lies c out to its right: { { from, to, how high over the path it comes down to, at(s) (how high its underside is right there) } }
	-- along it.
	function site.decks(c: number, limit: number): { any }
		-- (those that come near each piece of the path, by its number)
		local by: { [number]: { number } } = {}
		local function nearby(piece: number, sg: any): { number }
			local list = by[piece]
			if not list then
				list = {}
				for i, U in over do
					if Stands.near(U, sg.a, sg.b, math.abs(c) + 1) then
						table.insert(list, i)
					end
				end
				by[piece] = list
			end
			return list
		end
		local function lowest(s: number): (number?, number?)
			local p, sg, piece = hp.point(s)
			local q = p + flatOf(sg.r) * c
			local best: number?, there: number? = nil, nil
			for _, i in nearby(piece, sg) do
				local U = over[i]
				-- (well in from its edge: there's something there to hang from)
				Stands.heights(U, q.X, q.Z, -0.45, function(h: number, out: number, along: number): boolean
					local high = h - p.Y + (if U.off then U.off(Vector3.new(q.X, h, q.Z), out, along) else 0)
					local under = high - U.under
					if h - p.Y >= 9 and under < limit then
						site.held[whose[i]] = true
						best = math.min(best or under, under)
						-- (the lowest of them right there)
						local low = high - (if U.at then U.at(out, along) else U.under)
						there = math.min(there or low, low)
					end
					return false
				end)
			end
			return best, there
		end
		local function at(s: number): number?
			local _, there = lowest(s)
			return there
		end
		-- (where it begins or ends, between a and b, a being under it)
		local function edge(a: number, b: number): number
			for _ = 1, 6 do
				local mid = (a + b) / 2
				if lowest(mid) then
					a = mid
				else
					b = mid
				end
			end
			return a
		end
		local out = {}
		local from: number?, least = nil, math.huge
		local n = if #over > 0 then math.ceil(hp.total) else -1
		for i = 0, n + 1 do
			local s = hp.total * i / math.max(n, 1)
			local under: number? = nil
			if i <= n and not within(works.tunnels, s, 0) then
				under = lowest(s)
			end
			if under then
				from = from or (if i == 0 then 0 else edge(s, s - hp.total / n))
				least = math.min(least, under)
			elseif from then
				table.insert(out, { from, if i > n then hp.total else edge(s - hp.total / n, s), least, at })
				from, least = nil, math.huge
			end
		end
		return out
	end
	function site.foot(q: any, s: number, x: number): (number, boolean, number?)
		local p, sg, _, t = hp.point(s)
		local k = if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * t / math.max(sg.len, 1e-9) else 0
		local top = p.Y + k * x + L.lift
		if within(works.spans, s, 0) then
			return top + (if math.abs(x) > RailWorks.inner(L) - 0.1 then 0.3 else -0.1), false
		elseif math.abs(x) <= L.flat + 0.05 then
			return top - 0.2, false
		end
		local low = p.Y - L.under
		if T.rec.previewGround then
			return math.min(low, T.rec.previewGround), true
		end
		local from = Vector3.new(q.X, top + 0.5, q.Z)
		local hit = Mirror.raycast(from, Vector3.new(0, -60, 0), onto)
		local y: number? = if hit then hit.Position.Y else nil
		local round: number? = nil
		if bare and terrain then
			local soil, buried = Bridges.soil(bare, from)
			soil = if soil and soil > from.Y - 60 then soil else nil
			if shaped and (buried or (soil and (y == nil or soil > y))) then
				-- (what becomes of it there: level as low as the bed's edge, from the end of that strip on sloping up, or down; see GroundShape.wants)
				local level = p.Y + k * math.clamp(x, -L.half, L.half) - math.max(L.under, GROUND.SINK)
				local out = math.max(math.abs(x) - L.half - strip, 0) / slope
				local under = math.min(soil or math.huge, level + out)
				y, round = under - INTO, if fitted and level - out > under then level - out else under
			elseif soil and (y == nil or soil > y) then
				y = soil
			end
		end
		-- (or on another track's bed beside it, built yet or not: the same whichever of them is built first)
		for _, O in beds do
			local pr = O.hp.project(Vector3.new(q.X, top, q.Z))
			local up = if pr.seg and pr.dist < math.abs(pr.lateral) + 0.3 then Rails.bedAt(O.L, pr.lateral) else nil
			if up then
				local f, fs, _, ft = O.hp.point(pr.s)
				local lean = if fs.k0 then fs.k0 + (fs.k1 - fs.k0) * ft / math.max(fs.len, 1e-9) else 0
				local over = f.Y + lean * pr.lateral + up
				y = if over < top + 0.5 then math.max(y or over, over) else y
			end
		end
		return if y then math.min(y, top) else low, true, if y and round and round > y then math.min(round, top) else nil
	end
	return site
end

-- Whether `deck` (what carries a road or a track: see Stands) lies over track T too low for its overhead wires as they are.
function Trackside.low(T: any, deck: any): boolean
	local hp, L = T.hp, T.L
	local limit, wide = L.top + Wires.reach(T.rec.settings), L.centers[#L.centers] + 1
	local n = math.max(math.ceil(hp.total / 2), 1)
	for i = 0, n do
		local p = hp.point(hp.total * i / n)
		if Stands.heights(deck, p.X, p.Z, wide, function(h: number, out: number, along: number): boolean
			return h - p.Y >= 9 and h - deck.under - p.Y < limit + (if deck.off then math.max(-deck.off(Vector3.new(p.X, h, p.Z), out, along), 0) else 0)
		end) then
			return true
		end
	end
	return false
end

--------------------------------------------------------------------------------
-- Signals
--------------------------------------------------------------------------------

local function lamp(K: any, aspect: string, x: number, y: number, z: number, d: number, showing: string): any
	local lit = aspect == showing
	local p = K.disc("SignalLamp", x, y, z, d, 0.2, LAMPS[aspect][if lit then 2 else 1], if lit then NEON else PLASTIC)
	p:SetAttribute("Aspect", aspect)
	p.CanCollide = false
	return p
end
local function ladder(K: any, z: number, y0: number, y1: number)
	for _, e in { -0.34, 0.34 } do
		K.block("SignalLadder", e, (y0 + y1) / 2, z, 0.08, y1 - y0, 0.14, GREY, METAL)
	end
	for y = y0 + 0.8, y1 - 0.4, 1.5 do
		K.block("SignalLadder", 0, y, z, 0.68, 0.07, 0.07, GREY, METAL)
	end
end
-- (a black board with round ends, edged in `edge`, its lamps down it, hooded: list: { aspect, how far up from its middle })
local function capsule(K: any, y: number, z: number, w: number, h: number, list: { any }, showing: string, edge: any?)
	local function board(ww: number, hh: number, zz: number, color: any)
		K.block("SignalBoard", 0, y, zz, ww, hh - ww, 0.1, color)
		for _, e in { -1, 1 } do
			K.disc("SignalBoard", 0, y + e * (hh - ww) / 2, zz, ww, 0.1, color)
		end
	end
	if edge then
		board(w + 0.36, h + 0.36, z, edge)
	end
	board(w, h, z - 0.06, BLACK)
	for _, l in list do
		K.disc("SignalHood", 0, y + l[2], z - 0.32, 0.98, 0.5, BLACK)
		lamp(K, l[1], 0, y + l[2], z - 0.5, 0.8, showing)
	end
end

-- The looks: each builds a signal's own (K: see CrossingGear's kit), its head's middle H up, showing `showing`; tall: how far
-- past that its post reaches; near, far: how far it reaches from its post toward the track, and away from it; hand: the side of
-- the track (as the driver sees it) it stands on (1: right).
local STYLES: any = {}
STYLES["United States"] = {
	hand = 1, tall = 2.6, near = 0.9, far = 0.9, post = STEEL,
	head = function(K: any, H: number, showing: string)
		capsule(K, H, -0.42, 1.75, 4.6, { { "Green", 1.35 }, { "Yellow", 0 }, { "Red", -1.35 } }, showing)
		ladder(K, 0.75, 0.4, H + 1.5)
	end,
}
STYLES["United Kingdom"] = {
	hand = -1, tall = 1.9, near = 0.85, far = 0.85, post = GREY,
	head = function(K: any, H: number, showing: string)
		K.block("SignalBoard", 0, H, -0.5, 1.35, 5, 0.6, BLACK)
		for i, aspect in { "Yellow", "Green", "Yellow", "Red" } do
			local y = H + 1.8 - 1.2 * (i - 1)
			K.disc("SignalHood", 0, y, -0.95, 1, 0.5, BLACK)
			local p = lamp(K, aspect, 0, y, -1.12, 0.82, if i == 1 then "" else showing)
			if i == 1 then
				-- (its second yellow, for a double yellow of your own: nothing here lights it)
				p:SetAttribute("Aspect", nil)
			end
		end
		ladder(K, 0.7, 0.4, H + 1)
	end,
}
STYLES.Europe = {
	hand = 1, tall = 1.4, near = 1.45, far = 1.45, post = STEEL,
	head = function(K: any, H: number, showing: string)
		K.block("SignalBoard", 0, H, -0.45, 2.9, 3.4, 0.12, WHITE)
		K.block("SignalBoard", 0, H, -0.5, 2.7, 3.2, 0.12, BLACK)
		for _, l in { { "Red", 0, 0.75 }, { "Green", 0.7, -0.6 }, { "Yellow", -0.7, -0.6 } } do
			K.disc("SignalHood", l[2], H + l[3], -0.75, 1, 0.5, BLACK)
			lamp(K, l[1], l[2], H + l[3], -0.92, 0.82, showing)
		end
		-- (its plate, white, red and white: a main signal's)
		for i, color in { WHITE, RED, WHITE } do
			K.block("SignalPlate", 0, H - 3.1 - 0.95 * (i - 1), -0.42, 0.9, 0.95, 0.1, color)
		end
		ladder(K, 0.7, 0.4, H + 0.6)
	end,
}
STYLES.Japan = {
	hand = -1, tall = 2.4, near = 0.95, far = 0.95, post = GREY,
	head = function(K: any, H: number, showing: string)
		capsule(K, H, -0.42, 1.6, 4.5, { { "Green", 1.3 }, { "Yellow", 0 }, { "Red", -1.3 } }, showing, WHITE)
		ladder(K, 0.7, 0.4, H + 1.5)
	end,
}
-- (an arm held out from the post, away from the track: level for red, up at a slant for yellow, straight up for green)
STYLES.Semaphore = {
	hand = 1, tall = 1.6, near = 1.2, far = 5.25, post = WHITE, square = true,
	head = function(K: any, H: number, showing: string, out: number)
		K.block("SignalPost", 0, 1.2, 0, 0.72, 2.4, 0.72, BLACK, PLASTIC)
		K.disc("SignalFinial", 0, H + 1.9, 0, 0.7, 0.7, BLACK)
		local arm = Instance.new("Model")
		arm.Name = "Arm"
		-- (its pivot's own x runs out along the arm, its front faces the driver either way)
		local face = if out > 0 then 1 else -1
		local level = K.frame * CFrame.new(0, H, -0.5) * (if out > 0 then CFrame.identity else CFrame.Angles(0, math.pi, 0))
		local turned = ARM[showing]
		local A = kit(arm, level * CFrame.Angles(0, 0, math.rad(turned)))
		arm.PrimaryPart = A.block("Hinge", 0, 0, 0, 0.3, 0.3, 0.3, GREY, METAL)
		A.block("SignalArm", 2.9, 0, -0.05 * face, 4.6, 0.85, 0.12, RED)
		A.block("SignalArm", 4.4, 0, -0.08 * face, 0.55, 0.87, 0.12, WHITE)
		-- (its glasses, over a lamp: the one in front of it lit)
		for i, aspect in { "Red", "Yellow", "Green" } do
			local a = math.rad(180 - 45 * (i - 1))
			local lit = aspect == showing
			local p = A.disc("SignalLamp", 0.85 * math.cos(a), 0.85 * math.sin(a), -0.06 * face, 0.62, 0.14,
				LAMPS[aspect][if lit then 2 else 1], if lit then NEON else PLASTIC)
			p:SetAttribute("Aspect", aspect)
			p.CanCollide = false
		end
		arm:SetAttribute("Turned", turned)
		arm:SetAttribute("Way", if Mirror.active then -1 else 1)
		arm.Parent = K.parent
		K.made += A.made
		ladder(K, 0.8, 0.4, H)
	end,
}
Trackside.STYLES = STYLES

-- One signal into parent, showing `showing`: at q, its foot at y0, for trains going along `way` (level, unit); height: how
-- far up its head's middle is; right: the track lies to its left, as the driver sees it (a semaphore's arm reaches away from
-- the track); plate: what's on its number plate; own (optional): the model of your own it is; up (optional): how high its plate is; down
-- (optional): how much further down than its foot its post goes. Returns its Model and part count.
function Trackside.signal(parent: any, kind: string, q: any, y0: number, way: any, height: number, showing: string, right: boolean, plate: string?, onGround: boolean, own: any?, up: number?, down: number?): (any, number)
	local frame = CFrame.fromMatrix(Vector3.new(q.X, y0, q.Z), Vector3.yAxis:Cross(way), Vector3.yAxis, way)
	if own then
		return OwnGear.signal(parent, own, frame, showing, ARM[showing], LAMPS, plate or "")
	end
	local style = STYLES[kind] or STYLES["United States"]
	local model = Instance.new("Model")
	model.Name = "Signal"
	local K = kit(model, frame)
	local long, deep = height + style.tall, down or 0
	if style.square then
		K.block("SignalPost", 0, (long - deep) / 2, 0, 0.6, long + deep, 0.6, style.post, PLASTIC)
	else
		K.rod("SignalPost", 0, (long - deep) / 2, 0, 0.5, long + deep, style.post, METAL)
	end
	if onGround then
		K.block("SignalFooting", 0, 0.1, 0, 1.7, 1.1, 1.7, CONCRETE, Enum.Material.Concrete)
	end
	style.head(K, height, showing, if right then -1 else 1)
	if plate then
		lettering(K.block("SignalPlate", 0, up or math.min(5.6, height - 6), -0.38, 1.3, 0.75, 0.1, WHITE), plate, BLACK)
	end
	model.Parent = parent
	model.WorldPivot = frame
	return model, K.made
end
-- The side of the track signals of look `kind` stand on, as a driver sees it (1: right, -1: left), with settings `set`.
function Trackside.hand(set: any): number
	local where = get(set, "SignalSide")
	return if where == "Right" then 1 elseif where == "Left" then -1 else (STYLES[get(set, "SignalStyle")] or STYLES["United States"]).hand
end

-- What a signal takes up, with settings `set`: as its look's STYLES say it, or the model of your own's (and that).
function Trackside.styleOf(set: any): (any, any)
	local mine = OwnModels.of("Signal", set)
	local height = math.clamp(tonumber(get(set, "SignalHeight")) or 13, 7, 40)
	return if mine then OwnGear.signalStyle(mine, Trackside.hand(set), height) else STYLES[get(set, "SignalStyle")] or STYLES["United States"], mine
end

-- Where signals stand across a track laid out as L (see Rails.layout), with settings `set`, each taking up as much as `style` says, on the side `hand`
-- of its track (1: right, as its driver sees it). Returns at(j, dir): nil where track j has none for trains going `dir` along it (1: on, -1: back);
-- else { right (which side of its track it's on: 1 or -1), x (how far out to the right), inside (between two tracks: with how much room to spare,
-- spare), by (else: how far out the first one beside them all stands), behind (and how many of those stand before this one), nearer (how much nearer the
-- trains it could be) }.
function Trackside.standing(L: any, set: any, style: any, hand: number): (number, number) -> any
	local ways, count = get(set, "SignalWays"), #L.centers
	-- (one track alone has them both ways; side by side, each its own way, trains keeping to `hand`)
	local function own(j: number, right: number): boolean
		return count == 1 or (L.centers[j] ~= nil and (if right > 0 then j > count / 2 else j <= count / 2))
	end
	-- (how far out from a track's middle its trains reach; beside its own track: between it and the next, where there's room for
	-- a train either side; nil where there's none)
	local reach = 1.05 * L.gauge
	local function between(j: number, right: number): (number?, number)
		local c, other = L.centers[j], L.centers[j + right]
		local spare = if other then math.abs(other - c) - 2 * reach - style.near - style.far else -1
		return if spare >= 0.2 then c + right * (reach + style.near + spare / 2) else nil, spare
	end
	return function(j: number, dir: number): any
		local right = hand * dir
		if not own(j, right) or (ways == "Forward Only" and dir < 0) or (ways == "Backward Only" and dir > 0) then
			return nil
		end
		local x, spare = between(j, right)
		if x then
			return { right = right, x = x, inside = true, spare = spare, by = 0, behind = 0, nearer = 0 }
		end
		-- (or else beside them all, next to those of the tracks further in that stand there too: in the order of their tracks)
		-- (on a bridge as near the trains as can be: there's little room beside them, and none past the deck)
		local least = math.abs(L.centers[count]) + reach + style.near
		local by, behind = math.max(L.flat + 0.45, least + 0.3), 0
		local k = j - right
		while count > 1 and own(k, right) and not between(k, right) do
			behind, k = behind + 1, k - right
		end
		return {
			right = right, x = right * (by + behind * (style.near + style.far + 0.5)), inside = false, spare = spare, by = by, behind = behind,
			nearer = math.clamp(by - least - 0.05, 0, 0.25),
		}
	end
end

-- The signals along track T, into parent; masts: where its wires' masts stand along it. Returns the part count, and why
-- they can't work, if they were to and can't. What stands there is added to `stands` (see Stands).
local function signals(parent: any, T: any, site: any, masts: { number }, stands: { any }): (number, string?)
	local set, L, hp = T.rec.settings, T.L, T.hp
	local kind = get(set, "SignalStyle")
	local hand = Trackside.hand(set) * (if Mirror.active then -1 else 1)
	local showing = get(set, "SignalAspect")
	local spacing = math.clamp(tonumber(get(set, "SignalSpacing")) or 400, 40, 5000)
	local height = math.clamp(tonumber(get(set, "SignalHeight")) or 13, 7, 40)
	local model = Instance.new("Model")
	model.Name = "RailSignals"
	local made, index = 0, 0
	-- (every one placed: { s, x })
	local placed: { any } = {}
	local n = math.max(math.round(hp.total / spacing), 1)
	local style, mine = Trackside.styleOf(set)
	local stand = Trackside.standing(L, set, style, hand)
	-- (how far a train leans out over the track at s, as high as a signal stands, where that's banked: out to its right)
	local high = math.min(height + style.tall, 15)
	local function leans(s: number): number
		local _, sg, _, t = hp.point(s)
		local k = if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * t / math.max(sg.len, 1e-9) else 0
		return -k * high
	end
	for j, c in L.centers do
		for _, dir in { 1, -1 } do
			local where = stand(j, dir)
			if not where then
				continue
			end
			local right, x, inside, spare = where.right, where.x, where.inside, where.spare
			local by, behind, nearer = where.by, where.behind, where.nearer
			-- (the middle of what it takes up there, and how wide that is; and what of it's where: its post and ladder, its plate, its head)
			local more, wide = right * (style.far - style.near) / 2, style.near + style.far
			local plate, head = math.min(5.6, height - 6) + 0.3, L.top + height
			local shape = {
				{ -0.66, 0.66, plate - 0.4, plate + 0.4, 0, 1.1 }, { -0.36, 0.36, 1, head, -0.9, 0.25 },
				{ if right > 0 then -style.near else -style.far, if right > 0 then style.far else style.near, head - 2.4, head + 2.4, -0.3, 1.2 },
			}
			local list = {}
			for i = 1, n do
				local want = (i - 0.5) * hp.total / n - dir * 4
				-- (on a bridge there's no more room beside those: behind them, along the track)
				local line = behind > 0 and site.bridged(want)
				want -= if line then dir * 4 * behind else 0
				-- (on a bridge with trusses or the like beside its deck: where there's room for it among those, or for its number plate to be
				-- read, if there is anywhere)
				local tries = 2 * math.floor(math.min(0.4 * hp.total / n, 90) / 2)
				for round = 0, if site.beams then 3 * tries + 2 else tries do
					local try, clear = round % (tries + 1), round // (tries + 1)
					local s = want + (if try % 2 == 1 then 1 else -1) * 2 * math.ceil(try / 2)
					local ok = hp.closed or (s > 6 and s < hp.total - 6)
					for _, m in masts do
						ok = ok and math.abs(m - s) > 2.6
					end
					local p, sg = hp.point(s)
					local r = flatOf(sg.r)
					-- (further out where trains lean over it; between two tracks, midway between where they do)
					local lean = leans(s)
					local out = if inside then x + lean / 2 else (if line then right * by else x) + right * math.max(right * lean, 0)
					out -= if not inside and site.bridged(s) then right * nearer else 0
					for _, o in placed do
						ok = ok and (math.abs(o.s - s) > 3.4 or math.abs(o.x - out) > wide)
					end
					if ok and not (inside and math.abs(lean) > spare)
						and site.free(p + r * (out + more), s, wide, nil, L.top + height + style.tall + 0.2, DEEP)
						and (clear == 2 or not site.framed(p + r * out, s, if clear == 0 then shape else { shape[1] }, dir)) then
						local one = { s = s, q = p + r * out, way = flatOf(sg.d) * dir, x = out, mid = p + r * (out + more), r = r }
						table.insert(list, one)
						table.insert(placed, one)
						break
					end
				end
			end
			-- (in the order trains come to them)
			table.sort(list, function(a: any, b: any): boolean
				return a.s * dir < b.s * dir
			end)
			local first = index + 1
			for i, at in list do
				index += 1
				-- (through a bank its post goes on down to the ground under that; the rest of it is over the bank)
				local low, onGround, round = site.foot(at.q, at.s, at.x)
				local foot = round or low
				local base = hp.point(at.s).Y
				local tall = base + L.top + height - foot
				-- (its number plate a little higher or lower where its bridge's truss would be over it)
				local up = math.min(5.6, tall - 6)
				for _, more in { 0, 1.7, -1.7, 3.2 } do
					local y = up + more
					if y > 1.5 and y < tall - 3.5 and not site.framed(at.q, at.s, { { -0.66, 0.66, foot - base + y - 0.4, foot - base + y + 0.4, 0, 1.1 } }, dir) then
						up = y
						break
					end
				end
				local one, parts = Trackside.signal(model, kind, at.q, foot, at.way, tall, showing, hand > 0,
					tostring(math.max(math.round(at.s / 10), 1)), onGround, mine, up, foot - low)
				one.Name = "Signal" .. index
				made += parts
				table.insert(stands, Stands.new(at.mid, at.r, wide / 2, DEEP, low, foot + tall + style.tall))
				-- (its block, for the script: from it to the next)
				local after = list[i + 1] or (if hp.closed and #list > 1 then list[1] else nil)
				local far = if after then (after.s - at.s) * dir elseif dir > 0 then hp.total - at.s else at.s
				if hp.closed and far <= 0 then
					far += hp.total
				end
				local points = {}
				local steps = math.max(math.ceil(far / 20), 1)
				for m = 0, steps do
					local p, sg = hp.point(at.s + dir * far * m / steps)
					local on = p + flatOf(sg.r) * c
					if Mirror.active then
						on = Mirror.point(on)
					end
					table.insert(points, string.format("%.1f,%.1f,%.1f", on.X, on.Y + L.top, on.Z))
				end
				one:SetAttribute("Block", table.concat(points, ";"))
				one:SetAttribute("Next", if after then "Signal" .. (if list[i + 1] then index + 1 else first) else "")
				one:SetAttribute("Showing", showing)
			end
		end
	end
	if made == 0 then
		return 0, nil
	end
	local failed = nil
	if get(set, "SignalWorking") == true then
		failed = SignalScript.install(model, tostring(get(set, "SignalTrainTag")))
	end
	model.Parent = parent
	return made, failed
end

--------------------------------------------------------------------------------
-- Buffer stops
--------------------------------------------------------------------------------

-- Each look, built in a frame at the end of a track: x across, y up from the rails' tops, z on toward the end (what a train
-- runs into faces -z); g: half way between its rails' middles, low: how far under the rails' tops the bed lies.
local BUFFERS: any = {}
-- (a square bar from a to b, each { y, z }, w thick, at x)
local function strut(K: any, name: string, x: number, a: { number }, b: { number }, w: number, color: any, material: any?)
	local dy, dz = b[1] - a[1], b[2] - a[2]
	K.block(name, x, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, w, math.sqrt(dy * dy + dz * dz), w, color, material or METAL,
		CFrame.Angles(math.atan2(dz, dy), 0, 0))
end
BUFFERS["Steel Frame"] = function(K: any, g: number, _low: number)
	for _, e in { -1, 1 } do
		local x = e * g
		strut(K, "BufferFrame", x, { 0.05, -4.3 }, { 2.7, -1.9 }, 0.3, GREY)
		strut(K, "BufferFrame", x, { 0.05, -1.9 }, { 3.3, -1.9 }, 0.34, GREY)
		strut(K, "BufferFrame", x, { 2.7, -1.8 }, { 0.05, -0.2 }, 0.3, GREY)
		K.disc("BufferPad", e * (g + 0.2), 3, -2.72, 1.3, 0.4, BLACK, Enum.Material.Rubber)
	end
	K.block("BufferBeam", 0, 3, -2.3, 2 * g + 2.6, 1, 0.5, RED, METAL)
	for _, e in { -1, 1 } do
		K.block("BufferBeam", e * (g / 2 - 0.2), 3, -2.57, 0.9, 1.01, 0.06, WHITE)
	end
end
BUFFERS.Timber = function(K: any, g: number, low: number)
	local wood = Enum.Material.Wood
	for _, e in { -1, 1 } do
		local x = e * (g - 0.9)
		K.block("BufferPost", x, (3.6 - low) / 2, -1.1, 1, 3.6 + low, 1, WOOD, wood)
		strut(K, "BufferPost", x, { 2.6, -0.9 }, { -low, 0.9 }, 0.7, WOOD, wood)
	end
	K.block("BufferBeam", 0, 2.7, -2.1, 2 * g + 2.4, 1.2, 1, WOOD, wood)
	for i = 0, 1 do
		K.block("BufferBeam", 0, 2.42 + 0.56 * i, -2.63, 2 * g + 1.4, 0.3, 0.06, if i == 0 then WHITE else RED)
	end
end
BUFFERS["Concrete Block"] = function(K: any, g: number, low: number)
	K.block("BufferBlock", 0, (3.4 - low) / 2, -1.5, 2 * g + 2.4, 3.4 + low, 2.4, CONCRETE, Enum.Material.Concrete)
	K.block("BufferPad", 0, 2.6, -2.85, 2 * g + 1, 0.8, 0.4, BLACK, Enum.Material.Rubber)
	local n = 6
	local w = (2 * g + 2.4) / n
	for i = 1, n do
		K.block("BufferStripe", -(g + 1.2) + (i - 0.5) * w, 1.3, -2.72, w, 0.8, 0.06, if i % 2 == 0 then YELLOW else BLACK)
	end
end
BUFFERS["Wheel Stops"] = function(K: any, g: number, _low: number)
	for _, e in { -1, 1 } do
		K.block("WheelStop", e * g, 0.62, -0.9, 0.85, 1.3, 0.7, YELLOW, METAL)
		strut(K, "WheelStop", e * g, { 0.05, -2.3 }, { 1.05, -1.1 }, 0.5, YELLOW)
		K.block("WheelStop", e * g, -0.3, -1.5, 1.05, 0.45, 1.6, GREY, METAL)
	end
end
Trackside.BUFFERS = BUFFERS

-- The buffer stops of track T, into parent, at those of its ends that are open (open[e]). Returns the part count.
local function buffers(parent: any, T: any, open: any): number
	local set, L, hp = T.rec.settings, T.L, T.hp
	local make, which = BUFFERS[get(set, "BufferStops")], get(set, "BufferEnds")
	if not make or hp.closed then
		return 0
	end
	local own = OwnModels.of("BufferStop", set)
	local model = Instance.new("Model")
	model.Name = "BufferStops"
	local made = 0
	for _, e in { "start", "finish" } do
		if open[e] and (which == "Both Ends" or (which == "Start") == (e == "start")) then
			local p, sg = hp.point(if e == "start" then 0 else hp.total)
			local on = if e == "start" then -sg.d else sg.d
			local x = Vector3.yAxis:Cross(on).Unit
			for _, c in L.centers do
				if own then
					-- (on its bed)
					made += OwnGear.buffer(model, own, CFrame.fromMatrix(p + sg.r * c + Vector3.new(0, L.lift, 0), x, on:Cross(x), on))
					continue
				end
				local K = kit(model, CFrame.fromMatrix(p + sg.r * c + Vector3.new(0, L.top, 0), x, on:Cross(x), on))
				make(K, (L.gauge + L.rw) / 2, L.top - L.lift)
				made += K.made
			end
		end
	end
	if made > 0 then
		model.Parent = parent
	end
	return made
end

--------------------------------------------------------------------------------

-- What stands beside track T (id), as its settings ask, into its model (counted in stats): info as Trackside.site takes it. Returns
-- its masts and signals (see Stands), and the ids of the roads and tracks over it that its wires hang from.
function Trackside.build(model: any, stats: any, id: string, T: any, info: any): ({ any }, { string })
	local set, switches = T.rec.settings, info.switches
	local made = 0
	local stands = {}
	if get(set, "BufferStops") ~= "None" then
		stats.buffers = buffers(model, T, { start = not switches.beyond(id, "start"), finish = not switches.beyond(id, "finish") })
		made += stats.buffers
	end
	local masts: { number } = {}
	local wired, signalled = get(set, "OverheadWires") == true, get(set, "RailSignals") == true
	local site = if wired or signalled then Trackside.site(id, T, info) else nil
	if wired then
		local holder = Instance.new("Model")
		holder.Name = "OverheadWires"
		-- (where another track with wires goes on from an end, they run on into its)
		local open = {}
		for _, e in { "start", "finish" } do
			local other = switches.beyond(id, e)
			local rec = other and info.tracks[other]
			open[e] = not (rec and get(rec.settings, "OverheadWires") == true)
		end
		local posts
		local top = T.L.top + Wires.reach(set) + 0.2
		stats.wires, masts, posts = Wires.build(holder, {
			hp = T.hp, centers = T.L.centers, top = T.L.top, gauge = T.L.gauge, beside = site.beside, set = set,
			free = function(q: any, s: number, room: number?, behind: boolean?): boolean
				return site.free(q, s, room, behind, top)
			end,
			under = function(q: any, s: number): boolean
				return site.under(q, s, top)
			end,
			foot = site.foot, open = open, ceiling = info.works.ceiling, platforms = info.platforms, decks = site.decks,
		})
		for _, post in posts do
			-- (as it was looked at when it was put there, see free: so of two by each other, each finds as much room as the other)
			table.insert(stands, Stands.new(post.q, flatOf(post.right), 0.5, 0.5, post.foot, post.top))
		end
		if stats.wires > 0 then
			holder.Parent = model
		end
		made += stats.wires
	end
	if signalled then
		local failed
		stats.signals, failed = signals(model, T, site, masts, stands)
		stats.noScript = stats.noScript or failed
		made += stats.signals
	end
	stats.total += made
	local held = {}
	for by in if site then site.held else {} do
		table.insert(held, by)
	end
	table.sort(held)
	return stands, held
end

return Trackside
