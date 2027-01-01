--[[
	Rails: Railway tracks (Build: Railway): how a track is laid out across (layout), its path (trackContext) and what it's
	built of (build): rails, sleepers and the bed they lie on. Where it crosses roads: see Crossings.

	A track is laid along its points as a road is (see Path), one to several tracks side by side, each two rails (a head,
	web and foot, or one block) swept along a line of its own, so a rail's joints meet however the track climbs and turns.
	Its beds: Ballast (sleepers in a bank of stones with sloping shoulders), Concrete Slab (rails on a raised strip of a
	slab), Street (rails flush in paving, as a tram's), Grass (flush in grass, on concrete beams) and None (sleepers on the
	ground). Or it's a model of your own (Track Model: see OwnTrack), which its layout is taken from. Heights here are over its
	path, which lies at its points as a road's surface does (Height Offset over them).
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local Barrier = require(script.Parent.Barrier)
local CustomMaterials = require(script.Parent.CustomMaterials)
local OwnModels = require(script.Parent.OwnModels)
local OwnTrack = require(script.Parent.OwnTrack)
local Path = require(script.Parent.Path)
local RoadContext = require(script.Parent.RoadContext)
local RoadData = require(script.Parent.RoadData)

local S = Config.S
local MAX_PART = Config.MAX_PART
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local emitBarrier = Barrier.emitBarrier
local computePath, pathData = Path.computePath, Path.pathData
local pathHelper = RoadContext.pathHelper
local withSettings = RoadData.withSettings

local Rails: any = {}

-- how far a bed reaches down under its path (into the ground), how far a sleeper's top stands out of ballast, a ballast
-- shoulder's run for each stud it falls, how far flush rails stand over the paving they lie in, and how closely a track
-- follows its curve and its rails its path (studs; a rail shows a bend a road's edge hides)
local SUNK, SLEEPER_UP, SLOPE, FLUSH, CLOSE, TRUE = 0.4, 0.12, 1.5, 0.02, 0.05, 0.01

-- How a track is laid out across, its settings in force: centers (each track's middle, out to the right), gauge (inside to
-- inside), rw, rh (a rail's width and height), bed; over the path: base (the rails' undersides), top (the rails' tops),
-- sleeper ({ top, height, length, width } or nil), strips (the bed's: { name, look, x0, x1, top, bottom }), slopes (its
-- shoulders': { x0 (where it's highest), x1 (its toe), top, bottom }); outer (the outermost rail's outer side), half (how far
-- all of it reaches either side), flush (whether its rails lie in paving or grass), clear (how far a train on the outermost
-- track reaches out, a little room with it); and its bed's level top: flat (how far that reaches either side), lift (how high
-- over the path it lies) and under (how far under the path the bed's bottom lies): what a bridge carries, see RailWorks.
function Rails.layout(): any
	local own = OwnModels.of("Track", S)
	if own then
		return OwnTrack.layout(own)
	end
	local count = math.clamp(math.round(S.TrackCount), 1, 8)
	local gauge, rw, rh = math.max(S.TrackGauge, 0.5), math.max(S.TrackRailWidth, 0.05), math.max(S.TrackRailHeight, 0.1)
	local spacing = math.max(S.TrackSpacing, gauge + 2 * rw + 1)
	local length = math.max(S.TrackSleeperLength, gauge + 2 * rw + 0.4)
	local depth = math.max(S.TrackBedDepth, 0.1)
	local centers = table.create(count)
	for j = 1, count do
		centers[j] = (j - (count + 1) / 2) * spacing
	end
	local last = centers[count]
	local bed = S.TrackBed
	local L: any = {
		centers = centers, gauge = gauge, rw = rw, rh = rh, bed = bed, outer = last + gauge / 2 + rw, strips = {}, slopes = {},
		flush = bed == "Street" or bed == "Grass", clear = last + 1.1 * gauge + 0.5, lift = 0, under = SUNK,
	}
	local function strip(name: string, look: string, x0: number, x1: number, top: number, bottom: number)
		table.insert(L.strips, { name, look, x0, x1, top, bottom })
	end
	local function sleeper(top: number, height: number)
		L.sleeper = { top = top, height = height, length = length, width = math.max(S.TrackSleeperWidth, 0.1) }
		L.base = top
	end
	local side = math.max(S.TrackBedShoulder, 0)
	if bed == "Street" then
		L.half = L.outer + math.max(side, 0.5)
		strip("TrackBed", "TrackBed", -L.half, L.half, 0, -1)
		L.base, L.top, L.under = -0.3, FLUSH, 1
	elseif bed == "Grass" then
		L.half = L.outer + math.max(side, 0.5)
		strip("TrackBed", "TrackBed", -L.half, L.half, 0.3, -SUNK)
		for _, c in centers do
			for _, e in { -1, 1 } do
				local x = c + e * (gauge + rw) / 2
				strip("TrackBeam", "Beam", x - rw / 2 - 0.3, x + rw / 2 + 0.3, 0.31, -0.2)
			end
		end
		L.base, L.top, L.lift = 0.31, 0.43, 0.3
	elseif bed == "Concrete Slab" then
		L.half = last + length / 2 + math.max(side, 0)
		strip("TrackBed", "TrackBed", -L.half, L.half, depth * 0.55, -SUNK)
		for _, c in centers do
			strip("TrackBed", "TrackBed", c - length / 2, c + length / 2, depth, depth * 0.55 - 0.05)
			for _, e in { -1, 1 } do
				-- (a dark pad under each rail)
				local x = c + e * (gauge + rw) / 2
				strip("TrackBeam", "Pad", x - rw * 1.25 - 0.1, x + rw * 1.25 + 0.1, depth + 0.08, depth - 0.05)
			end
		end
		L.base, L.lift = depth + 0.08, depth * 0.55
	elseif bed == "None" then
		L.half = last + length / 2
		sleeper(0.35, 0.55)
		L.under = 0.2
	else
		local flat = last + length / 2 + side
		L.half, L.flat, L.lift = flat + SLOPE * (depth + SUNK), flat, depth
		strip("TrackBed", "TrackBed", -flat, flat, depth, -SUNK)
		for _, e in { -1, 1 } do
			table.insert(L.slopes, { x0 = e * flat, x1 = e * L.half, top = depth, bottom = -SUNK })
		end
		sleeper(depth + SLEEPER_UP, 0.6)
	end
	L.top = L.top or L.base + rh
	L.flat = L.flat or L.half
	return L
end

-- How high over its path the bed of a track laid out so (L: see layout) is x studs out to its right; nil: past it.
function Rails.bedAt(L: any, x: number): number?
	local up: number? = if #L.strips == 0 and math.abs(x) <= L.flat then L.lift else nil
	for _, st in L.strips do
		if x >= st[3] and x <= st[4] then
			up = math.max(up or st[5], st[5])
		end
	end
	for _, sl in L.slopes do
		local f = (x - sl.x0) / (sl.x1 - sl.x0)
		if f >= 0 and f <= 1 then
			local at = sl.top + (sl.bottom - sl.top) * f
			up = math.max(up or at, at)
		end
	end
	return up
end

-- The settings a track with settings `set` is laid along its points by, as a road as wide as all of it: its curves held
-- closer, and leaning in with Banked Track (see Banking: as steeply as Track Design Speed takes, up to Max Track Bank).
function Rails.settings(set: any): any
	local out = table.clone(set)
	out.Style, out.MarkingStyle, out.RoadMesh = "Generated", "Parts", false
	out.LeftSidewalk, out.RightSidewalk, out.Platform, out.PlatformOverhang = false, false, false, 0
	out.CurveTolerance = math.min(tonumber(set.CurveTolerance) or CLOSE, CLOSE)
	out.Straighten = math.min(tonumber(set.Straighten) or TRUE, TRUE)
	out.BankedCurves = set.TrackBanked == true
	out.BankBy, out.BankPivot, out.BankFill, out.BankTransition = "Design Speed", "Inside Edge", false, 0
	out.BankAngle = math.clamp(tonumber(set.TrackBankAngle) or 6, 0.5, 15)
	out.BankSpeed = math.clamp(tonumber(set.TrackBankSpeed) or 60, 1, 2000)
	out.Width = withSettings(set, function(): number
		return 2 * Rails.layout().half
	end)
	return out
end

-- The path of track rec (its settings in force; see computePath), as last laid out for the same points, ends and settings:
-- one that leaves another's side takes long to find its way, and a build asks for each track's more than once.
local laid: { [string]: any }, order: { string } = {}, {}
local function pathOf(rec: any, reach: number, halfW: number): any
	local lead = rec.lead or {}
	local bits = { string.format("%.6f|%s|%s", S.Width, tostring(lead.start), tostring(lead.finish)) }
	for _, e in { "start", "finish" } do
		table.insert(bits, tostring(lead.gentle and lead.gentle[e]))
	end
	for _, k in Config.RAIL.PATH_KEYS do
		table.insert(bits, tostring(S[k]))
	end
	for _, p in rec.points do
		table.insert(bits, string.format("%.7f,%.7f,%.7f", p.X, p.Y, p.Z))
	end
	local key = table.concat(bits, "|")
	local kept = laid[key]
	if not kept then
		kept = computePath(rec.points, reach, halfW, nil, rec.lead)
		laid[key] = kept
		table.insert(order, key)
		if #order > 120 then
			laid[table.remove(order, 1) :: string] = nil
		end
	end
	-- (its own copy: what's built along it marks its pieces)
	local pd = table.clone(kept)
	pd.path, pd.turn, pd.segs, pd.field = table.clone(kept.path), table.clone(kept.turn), table.create(#kept.segs), nil
	for i, sg in kept.segs do
		pd.segs[i] = table.clone(sg)
	end
	return pd
end

-- Track rec's context (its settings: see above), as roadContext's for a road: its path (pd, hp; leaving its ends the way
-- rec.lead has it, where they join other tracks: see Switches; rec.bent: its path's own points, bent there to follow the one it
-- leaves) and layout (L). level (optional; none: as it lies unbanked):
-- the stretches of it that stay level where it's banked (see Crossings). humps (optional): where it keeps another track's
-- height, as a road's to a crossing (see Banking.bankPath). Nil with fewer than two points.
function Rails.trackContext(rec: any, level: { any }?, humps: { any }?): any
	return withSettings(Rails.settings(rec.settings), function(): any
		if #rec.points < 2 then
			return nil
		end
		local halfW = S.Width / 2
		local reach = halfW * math.tan(math.rad(S.MiterLimit) / 2)
		local pd = pathOf(rec, reach, halfW)
		if rec.bent then
			local joined = pd.joined
			pd = pathData(rec.bent, false, reach)
			pd.joined = joined
		end
		if (level and Banking.on()) or humps then
			pd = Banking.bankPath(pd, halfW, reach, level, humps)
		end
		local L = Rails.layout()
		if rec.offSide and L.bed == "Street" then
			-- (branching off another's side a hair under it: its rails clear of that one's paving all the same)
			L.top += 0.008
		end
		return {
			rec = rec, track = true, pd = pd, hp = pathHelper(pd), L = L, W = S.Width, reach = S.JoinDistance,
			heightOffset = S.HeightOffset, humps = humps,
		}
	end)
end

-- Distance along path hp of the point on it nearest q in plan, looked for within 60 studs of `near` along it (a path may
-- pass over itself), and how far out to its right q lies there.
function Rails.along(hp: any, q: any, near: number): (number, number)
	local best, at, out = math.huge, near, 0
	for i, sg in hp.segs do
		local fx, fz = sg.d.X, sg.d.Z
		local fl2 = fx * fx + fz * fz
		if fl2 > 1e-12 then
			local t = math.clamp(((q.X - sg.a.X) * fx + (q.Z - sg.a.Z) * fz) / fl2, 0, sg.len)
			local s = hp.cum[i] + t
			local apart = math.abs(s - near)
			if hp.closed and hp.total > 0 then
				apart = math.min(apart % hp.total, hp.total - apart % hp.total)
			end
			if apart <= 60 then
				local dx, dz = q.X - sg.a.X - fx * t, q.Z - sg.a.Z - fz * t
				local dist = dx * dx + dz * dz
				if dist < best then
					best, at, out = dist, s, dx * sg.r.X + dz * sg.r.Z
				end
			end
		end
	end
	return at, out
end

-- Track path pd raised by y studs: a copy.
function Rails.lifted(pd: any, y: number): any
	if y == 0 then
		return pd
	end
	local up = Vector3.new(0, y, 0)
	local out = table.clone(pd)
	out.path, out.segs, out.field = table.create(#pd.path), table.create(#pd.segs), nil
	for i, p in pd.path do
		out.path[i] = p + up
	end
	for i, sg in pd.segs do
		local c = table.clone(sg)
		c.a, c.b = sg.a + up, sg.b + up
		out.segs[i] = c
	end
	return out
end

-- What's left of the way along path hp outside `ranges` ({ from, to } along it, on any lap of a loop), in order: { from, to }.
function Rails.outside(hp: any, ranges: { any }): { any }
	local total, closed = hp.total, hp.closed
	local list = {}
	for _, r in ranges do
		for _, lap in if closed then { -1, 0, 1 } else { 0 } do
			local a, b = math.max(r[1] + lap * total, 0), math.min(r[2] + lap * total, total)
			if b > a then
				table.insert(list, { a, b })
			end
		end
	end
	table.sort(list, function(x: any, y: any): boolean
		return x[1] < y[1]
	end)
	local out, at = {}, 0
	for _, r in list do
		if r[1] - at > 0.1 then
			table.insert(out, { at, r[1] })
		end
		at = math.max(at, r[2])
	end
	if total - at > 0.1 then
		table.insert(out, { at, total })
	end
	-- (round a loop, on past its start)
	if closed and #out >= 2 and out[1][1] == 0 and out[#out][2] == total then
		out[#out][2] += out[1][2]
		table.remove(out, 1)
	end
	return out
end

-- Track path pd's line x studs out to its right, mitred at its bends and as high as it leans there: a point for each of
-- its vertices.
function Rails.lineAt(pd: any, x: number): { any }
	local path, segs = pd.path, pd.segs
	local count = #segs
	local out = table.create(#path)
	for v, p in path do
		local a = segs[if v > 1 then v - 1 elseif pd.closed then count else 1]
		local b = segs[math.min(v, count)]
		local m = Vector3.new(a.r.X + b.r.X, 0, a.r.Z + b.r.Z)
		m = if m.Magnitude > 1e-3 then m.Unit else b.r
		out[v] = p + m * (x / math.max(m:Dot(b.r), 0.25)) + Vector3.new(0, ((pd.bank and pd.bank[v]) or 0) * x, 0)
	end
	return out
end

-- The same line from s0 to s1 along the track alone (on an open one, no further than its ends), cut square across it.
function Rails.lineBetween(hp: any, x: number, s0: number, s1: number): { any }
	local function at(s: number): any
		local p, sg, _, t = hp.point(s)
		local k = if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * t / math.max(sg.len, 1e-9) else 0
		return p + sg.r * x + Vector3.new(0, k * x, 0)
	end
	local pd = hp.pd
	local whole = Rails.lineAt(pd, x)
	local marks: { any } = {}
	for _, lap in if hp.closed and hp.total > 0 then { -hp.total, 0, hp.total } else { 0 } do
		for i = if hp.closed then 1 else 2, #hp.segs do
			local s = hp.cum[i] + lap
			if s > s0 + 0.05 and s < s1 - 0.05 then
				table.insert(marks, { s, whole[i] })
			end
		end
	end
	table.sort(marks, function(a: any, b: any): boolean
		return a[1] < b[1]
	end)
	local line = { at(s0) }
	for _, m in marks do
		table.insert(line, m[2])
	end
	table.insert(line, at(s1))
	return line
end

-- How each kind of piece looks: a setting's Material and Color (its prefix), or one of its own.
local OWN = {
	Beam = { Enum.Material.Concrete, { 140, 138, 132 } },
	Pad = { Enum.Material.SmoothPlastic, { 40, 40, 42 } },
	Gap = { Enum.Material.SmoothPlastic, { 30, 29, 28 } },
	TramGroove = { Enum.Material.SmoothPlastic, { 34, 33, 33 } },
}
-- A part of a track named `name`, in look `look`; mesh: a plain MeshPart brick where Tracks As says so.
function Rails.part(name: string, look: string, className: string?): any
	local p: any = Instance.new(className or (if S.TracksAs == "MeshPart" then "MeshPart" else "Part"))
	p.Name = name
	p.Anchored = true
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local own = OWN[look]
	if own then
		p.Material = own[1]
		p.Color = toColor(own[2])
	else
		Materials.paint(p, look .. "Material")
		p.Color = toColor(S[look .. "Color"])
	end
	return p
end

-- A strip for emitBarrier: a block from x0 to x1 across, its top and bottom over the line.
function Rails.strip(name: string, look: string, x0: number, x1: number, top: number, bottom: number): any
	local size = Vector3.new(x1 - x0, top - bottom, 1)
	local p = Rails.part(name, look)
	p.Size = size
	return {
		base = p, x = (x0 + x1) / 2, y = (top + bottom) / 2, rot = CFrame.identity, size = size, axis = 3, yAxis = 2,
		thicken = false, tile = false, lo = x0, hi = x1, whole = true,
	}
end

-- Strips (see above) swept along `line` (closed: round to its start). anyDepth: laid as triangles where it climbs round a
-- bend or leans on along it, as a road is (see emitBarrier). more (optional): what else emitBarrier is given (repeats, along it
-- too). Returns the part count.
function Rails.sweep(parent: any, line: { any }, closed: boolean, strips: { any }, anyDepth: boolean?, more: any?): number
	local repeats = more and more.repeats or {}
	if (#strips == 0 and #repeats == 0) or #line < 2 then
		return 0
	end
	local lo, hi = math.huge, -math.huge
	for _, list in { strips, repeats } do
		for _, s in list do
			lo, hi = math.min(lo, s.lo), math.max(hi, s.hi)
		end
	end
	local bt: any = {
		strips = strips, repeats = {}, lo = lo, hi = hi, width = hi - lo, length = 1, pullBack = 0, fixed = true,
		anyDepth = anyDepth == true, rigid = not anyDepth,
	}
	for k, v in more or {} do
		bt[k] = v
	end
	return emitBarrier(parent, bt, line, table.create(#line, 0), closed, false)
end

-- How wide the foot of a rail of track layout L is, its settings in force: as its head, where it's one block (always, flush in paving).
function Rails.footOf(L: any): number
	return if L.flush or L.own or S.TrackRailShape ~= "I-Shaped" or L.top - L.base < 0.3 then L.rw else math.max(L.rw * 2.1, L.rw + 0.2)
end

-- One rail's strips, its middle on the line: a head, a web and a foot, or one block.
function Rails.railStrips(L: any): { any }
	local rw, h, foot = L.rw, L.top - L.base, Rails.footOf(L)
	if foot <= rw then
		local one = Rails.strip("Rail", "TrackRail", -rw / 2, rw / 2, L.top, L.base)
		OwnTrack.paint(L, one.base)
		return { one }
	end
	local web = math.max(rw * 0.35, 0.05)
	local head, sole = L.top - h * 0.28, L.base + h * 0.14
	return {
		Rails.strip("Rail", "TrackRail", -rw / 2, rw / 2, L.top, head),
		Rails.strip("Rail", "TrackRail", -web / 2, web / 2, head + 0.01, sole - 0.01),
		Rails.strip("Rail", "TrackRail", -foot / 2, foot / 2, sole, L.base),
	}
end

-- Sleepers along the track, every Sleeper Spacing (a whole number of them round a loop, or from end to end), square to it and
-- climbing and leaning with it: none where covered(q) (q: its middle in plan; under a crossing's paving), and where it's
-- joined to other tracks (joins, see Switches) as those have it: none of its own, or longer ones.
local function emitSleepers(parent: any, T: any, covered: ((any) -> boolean)?, joins: any): number
	local L, hp = T.L, T.hp
	local sl = L.sleeper
	if not sl then
		return 0
	end
	local base = Rails.part("Sleeper", "TrackSleeper")
	base.Size = Vector3.new(sl.length, sl.height, sl.width)
	base.CanCollide = L.bed == "None"
	local every = math.max(S.TrackSleeperSpacing, sl.width + 0.05)
	local room = if hp.closed then hp.total else hp.total - sl.width
	local count = math.max(math.round(room / every), 1)
	local step = room / count
	local made = 0
	-- (each track's last one: { at, r })
	local last: { any } = {}
	for i = if hp.closed then 1 else 0, count do
		local s = if hp.closed then (i - 0.5) * step else sl.width / 2 + i * step
		local p, sg = hp.point(s)
		local r, u = Banking.frame(sg.d, p)
		local spans = if joins then joins.sleepers(s) else nil
		for j = 1, if spans then #spans else #L.centers do
			local c = if spans then (spans[j][1] + spans[j][2]) / 2 else L.centers[j]
			local at = p + r * c
			local before = if spans then nil else last[j]
			if before then
				-- (round the inside of a bend, on a track far out from the middle: clear of the last one's end)
				local need = sl.width + sl.length / 2 * before.r:Cross(r).Magnitude + 0.02
				local short = need - (at - before.at):Dot(sg.d)
				at += sg.d * (if short > 0 and short < step / 2 then short else 0)
			end
			last[j] = if spans then nil else { at = at, r = r }
			if not (covered and covered(at)) then
				local q = base:Clone()
				if spans then
					q.Size = Vector3.new(spans[j][2] - spans[j][1], sl.height, sl.width)
				end
				q.CFrame = CFrame.fromMatrix(at + u * (sl.top - sl.height / 2), r, u, -sg.d)
				q.Parent = parent
				made += 1
			end
		end
	end
	return made
end

-- A bed's sloping shoulders (see layout's slopes) as strips: wedges, their tall sides toward the track.
function Rails.slopeStrip(sl: any): any
	local e = if sl.x1 > sl.x0 then 1 else -1
	local run, h = math.abs(sl.x1 - sl.x0), sl.top - sl.bottom
	local p = Rails.part("TrackBed", "TrackBed", "WedgePart")
	local size = Vector3.new(1, h, run)
	p.Size = size
	return {
		base = p, x = (sl.x0 + sl.x1) / 2, y = (sl.top + sl.bottom) / 2, size = size, axis = 1, yAxis = 2,
		rot = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 0, e), Vector3.yAxis, Vector3.new(-e, 0, 0)),
		thicken = false, tile = false, lo = math.min(sl.x0, sl.x1), hi = math.max(sl.x0, sl.x1), whole = true,
	}
end

-- Builds track T (see trackContext) into a new Model named Track (unparented), with its own settings; covered (optional):
-- where it has no sleepers (see emitSleepers); held (optional): the stretches { from, to } along it where its bed has no
-- sloping shoulders (on a bridge, through a tunnel: see RailWorks); joins (optional): what of it gives way where other
-- tracks join it, or it joins them (see Switches.work). Returns it and its part counts.
function Rails.build(T: any, covered: ((any) -> boolean)?, held: { any }?, joins: any?): (any, any)
	return withSettings(Rails.settings(T.rec.settings), function(): (any, any)
		local model = Instance.new("Model")
		model.Name = "Track"
		local stats: any = { rail = 0, sleeper = 0, bed = 0, crossing = 0, total = 0 }
		Banking.over(T.pd, function()
			local L, pd = T.L, T.pd
			if L.own then
				OwnTrack.build(Rails, model, T, stats, covered, held, joins)
				return
			end
			local strips = {}
			for _, st in L.strips do
				table.insert(strips, Rails.strip(st[1], st[2], st[3], st[4], st[5], st[6]))
			end
			stats.bed += Rails.sweep(model, pd.path, pd.closed, strips, true)
			local slopes = {}
			for _, sl in L.slopes do
				table.insert(slopes, Rails.slopeStrip(sl))
			end
			if held and #held > 0 then
				for _, r in Rails.outside(T.hp, held) do
					stats.bed += Rails.sweep(model, Rails.lineBetween(T.hp, 0, r[1], r[2]), false, slopes)
				end
			else
				stats.bed += Rails.sweep(model, pd.path, pd.closed, slopes)
			end
			stats.sleeper += emitSleepers(model, T, covered, joins)
			for j, c in L.centers do
				for _, e in { -1, 1 } do
					local x = c + e * (L.gauge + L.rw) / 2
					local cuts = if joins then joins.cuts(j, e) else nil
					if cuts then
						for _, r in Rails.outside(T.hp, cuts) do
							stats.rail += Rails.sweep(model, Rails.lineBetween(T.hp, x, r[1], r[2]), false, Rails.railStrips(L))
						end
					else
						stats.rail += Rails.sweep(model, Rails.lineAt(pd, x), pd.closed, Rails.railStrips(L))
					end
				end
			end
			if joins then
				stats.rail += joins.finish(model)
			end
		end)
		stats.total = stats.rail + stats.sleeper + stats.bed
		return model, stats
	end)
end

Rails.MAX_PART = MAX_PART

return Rails
