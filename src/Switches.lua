--[[
	Switches: Railway tracks joined to one another: each keeps what its ends join (links: { start / finish = { id, at } }). One
	that starts (or ends) on another's end goes on from it (at: that end, "start" / "finish"): it leaves the way that one runs
	there, its rails meeting that one's; and so from a tram line's end (see AddOns: ends), its gauge and spacing that one's, so
	trams leave the street. One that starts (or ends) on another's side (at: "side") branches off it by a switch:
	along the nearest of its tracks (or the outermost on the side it turns to), a track alone, its gauge, rails and bed that
	one's (fit), and its height that one's till they've parted.

	A switch: the branch's rails start inside the other track's, a hair lower, and part from them, as a switch's blades do;
	the one that has to lie open for the way it's set (Switches Set) stands a flangeway off instead, till it has parted that
	far. Where their two inner rails cross, each is cut for the other's wheels (the frog), a wing rail leading on from it
	beside the other's flangeway, and a check rail stands across from it. Sleepers reach under both tracks till they part.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local Banking = require(script.Parent.Banking)
local Mirror = require(script.Parent.Mirror)
local Rails = require(script.Parent.Rails)
local OwnModels = require(script.Parent.OwnModels)
local OwnTrack = require(script.Parent.OwnTrack)
local RailWorks = require(script.Parent.RailWorks)
local RoadData = require(script.Parent.RoadData)

local DEFAULTS = Config.DEFAULTS
local RAIL = Config.RAIL
local S = Config.S
local toColor = Config.toColor
local withSettings = RoadData.withSettings
local along = Rails.along

local Switches: any = {}

-- A flangeway's width; how much lower a branch lies than what it branches off, where they overlap (so nothing flickers);
-- how near another track's end (or the middle of one of its tracks) one has to start (or end) to join it, and to stay joined
-- to it; and how much of that track must lie ahead for one to branch off its side.
local FLANGE, DROP = 0.3, 0.015
-- (a blade and a wing rail run on this far past where they meet the rail they carry on: no slit between their square ends)
local LAP = 0.25
local NEAR, HOLD, AHEAD = 1, 6, 8
-- (how far out from the line it leaves a branch has parted from it, see bent)
local PARTED = 0.45
local ENDS = { "start", "finish" }

local function flat(v: any): any
	return Vector3.new(v.X, 0, v.Z)
end

-- Whether track rec runs round to its start.
local function looped(rec: any): boolean
	local pts = rec.points
	return (rec.settings.Closed == true and #pts >= 3) or (#pts > 3 and (pts[1] - pts[#pts]).Magnitude <= 0.05)
end

local function liftOf(rec: any): any
	return Vector3.new(0, tonumber(rec.settings.HeightOffset) or DEFAULTS.HeightOffset, 0)
end

-- Track rec's end e as its path has it (raised by its Height Offset), and its points from there on.
local function endOf(rec: any, e: string): (any, { any })
	local up, pts, on = liftOf(rec), rec.points, {}
	local n = #pts
	for i = 2, n do
		table.insert(on, pts[if e == "start" then i else n + 1 - i] + up)
	end
	return pts[if e == "start" then 1 else n] + up, on
end

-- The point on path hp nearest q in plan, at about its height (a path may pass over itself): { s (how far along), x (how far
-- out to its right q lies), foot, sg (the piece it's on), off (how far from q in plan) }.
local function nearest(hp: any, q: any): any
	local best, out = math.huge, nil
	for i, sg in hp.segs do
		local fl2 = sg.d.X * sg.d.X + sg.d.Z * sg.d.Z
		if fl2 > 1e-12 then
			local t = math.clamp(((q.X - sg.a.X) * sg.d.X + (q.Z - sg.a.Z) * sg.d.Z) / fl2, 0, sg.len)
			local foot = sg.a + sg.d * t
			local dx, dz = q.X - foot.X, q.Z - foot.Z
			local up = math.max(math.abs(q.Y - foot.Y) - 1, 0)
			local cost = dx * dx + dz * dz + up * up
			if cost < best - 1e-9 then
				best = cost
				out = { s = hp.cum[i] + t, x = dx * sg.r.X + dz * sg.r.Z, foot = foot, sg = sg, off = math.sqrt(dx * dx + dz * dz) }
			end
		end
	end
	return out
end

-- How far out from the middle of tracks laid at `host` (their middles) one laid at `own` can lie for its tracks to run on from
-- theirs (or theirs into its): each way to line them up.
local function lineUps(host: { number }, own: { number }): { number }
	local out = {}
	local long, short = if #host >= #own then host else own, math.min(#host, #own)
	for i = 1, #long - short + 1 do
		table.insert(out, (long[i] + long[i + short - 1]) / 2)
	end
	return out
end

-- End `at` of tram line rec, as what a track goes on from: as the end of a track whose rails' top is its path (see new's place),
-- in the frame of what's being built.
local function tramEnd(rec: any, at: string): any
	local e = if rec and type(rec.ends) == "table" then rec.ends[at] else nil
	if type(e) ~= "table" then
		return nil
	end
	local p, d = Vector3.new(table.unpack(e.p)), Vector3.new(table.unpack(e.d))
	if Mirror.active then
		p, d = Mirror.point(p), Mirror.point(d)
	end
	local half = tonumber(e.half) or 0
	return {
		hp = { closed = false, total = 0, segs = { { a = p, b = p, d = d, r = Vector3.new(-d.Z, 0, d.X).Unit } } },
		L = { top = 0, centers = if half > 0.1 then { -half, half } else { 0 } },
	}
end

-- Settings `set` of a track going on from an end of tram line rec: its gauge, rails' width and spacing that one's.
local function fitTram(set: any, rec: any, at: string): any
	local out = table.clone(set)
	out.TrackGauge, out.TrackRailWidth = rec.settings.TramGauge or out.TrackGauge, rec.settings.TramRailWidth or out.TrackRailWidth
	local e = if type(rec.ends) == "table" then rec.ends[at] else nil
	if e and (tonumber(e.half) or 0) > 0.1 then
		out.TrackSpacing = 2 * e.half
	end
	return out
end

-- Settings `set` of a track branching off one with settings `host`: a track alone, its gauge, rails, sleepers and bed that
-- one's.
function Switches.fit(set: any, host: any): any
	local out = table.clone(set)
	for _, k in RAIL.SWITCH_KEYS do
		local v = host[k]
		out[k] = if type(v) == "table" then table.clone(v) else v
	end
	out.TrackCount = 1
	return out
end

-- How branch T (laid out) runs off track H, its end e joining it as w says (see new's place): { list (every half stud on from
-- there: t (along the branch), s, d (along H, and how far from there), y (how far out from H's track, to H's right)), side (1:
-- it leaves to H's right, -1: left; 0: it never does), own (how far on it has sleepers of its own; math.huge: never), sin (of
-- the angle between them there), level (how far on it keeps H's height) }.
local function trail(T: any, e: string, w: any, H: any): any
	local hp, host = T.hp, H.hp
	local from, way = if e == "start" then 0 else hp.total, if e == "start" then 1 else -1
	local far = math.min(hp.total, 400)
	local sl = T.L.sleeper or { length = 2 * T.L.outer + 2, width = 1 }
	local room = if host.closed then math.huge elseif w.dir > 0 then host.total - w.s else w.s
	local out: any = { list = {}, side = 0, own = math.huge, level = math.huge, sin = 0 }
	local near = w.s
	local n = math.max(math.ceil(far / 0.5), 1)
	for i = 0, n do
		local t = far * i / n
		local q, sg = hp.point(from + way * t)
		local s, x = along(host, q, near)
		near = s
		local d = w.dir * (s - w.s)
		if host.closed then
			d = (d + host.total / 2) % host.total - host.total / 2
		end
		local y = x - w.x
		table.insert(out.list, { t = t, s = s, d = d, y = y })
		if out.side == 0 and math.abs(y) > 0.2 then
			out.side = if y > 0 then 1 else -1
		end
		local _, hs = host.point(s)
		local a, b = flat(sg.d).Unit, flat(hs.d).Unit
		local sin = math.abs(a.X * b.Z - a.Z * b.X)
		local cos = math.sqrt(math.max(1 - sin * sin, 0))
		local ends = not host.closed and d >= room - 0.01
		if out.own == math.huge and (ends or out.side * y - sl.length / 2 * (1 + cos) - sl.width / 2 * sin >= 0.15) then
			out.own, out.sin = if ends then t + sl.length / 2 * sin + sl.width + 0.15 else t, sin
			out.dOwn = d
		end
		if out.level == math.huge and (ends or out.side * (y + w.x) >= H.L.flat + T.L.outer + 0.5) then
			out.level, out.dLevel = t, d
		end
		-- (well past where they've parted, a bridge's deck under each: nothing more to know)
		if t > math.max(out.own, out.level) + 15 and out.side * (y + w.x) > RailWorks.deck(H) + RailWorks.deck(T) + 4 then
			break
		end
	end
	out.dOwn = out.dOwn or out.list[#out.list].d
	out.dLevel = out.dLevel or out.list[#out.list].d
	return out
end

-- Branch T's path where it leaves H at its end e (w: see place), bent to run along that one's own line where it would first lie
-- to its other side - one leaving toward the inside of a bend starts out straighter than that bends - and out from there to its
-- own side: its points; nil where it needs none of it.
local function bent(T: any, e: string, w: any, H: any): { any }?
	local tr = trail(T, e, w, H)
	local list, side = tr.list, tr.side
	local worst, from = 0, nil
	for i, r in list do
		-- (as far as it has to have parted, for good: past there it runs its own way)
		if side * r.y >= PARTED then
			from = i
			break
		end
		worst = math.min(worst, side * r.y)
	end
	if side == 0 or not from or worst > -0.02 then
		return nil
	end
	local far = list[from]
	local hp, host = T.hp, H.hp
	local start, way = if e == "start" then 0 else hp.total, if e == "start" then 1 else -1
	-- (its own points up to there, and that one's)
	local marks = { far.t }
	for _, c in hp.cum do
		local t = way * (c - start)
		if t > 0.5 and t < far.t - 0.5 then
			table.insert(marks, t)
		end
	end
	for i = 2, from do
		local a, b = list[i - 1], list[i]
		for _, c in host.cum do
			if (c - a.s) * (c - b.s) < 0 then
				table.insert(marks, a.t + (b.t - a.t) * (c - a.s) / (b.s - a.s))
			end
		end
	end
	table.sort(marks)
	local near = {}
	for _, t in marks do
		local i = math.clamp(math.floor(t / math.max(list[2].t - list[1].t, 1e-6)) + 1, 1, #list - 1)
		local a, b = list[i], list[i + 1]
		local f = math.clamp((t - a.t) / math.max(b.t - a.t, 1e-6), 0, 1)
		local y = math.max(side * (a.y + (b.y - a.y) * f), side * far.y * (t / far.t) ^ 2)
		local p, sg = host.point(a.s + (b.s - a.s) * f)
		local q = p + flat(sg.r).Unit * (w.x + side * y)
		local own = hp.point(start + way * t)
		if #near == 0 or flat(q - near[#near]).Magnitude > 0.3 then
			table.insert(near, Vector3.new(q.X, own.Y, q.Z))
		end
	end
	local out = {}
	local path = T.pd.path
	if e == "start" then
		table.insert(out, path[1])
		table.move(near, 1, #near, 2, out)
		for i, p in path do
			if hp.cum[i] and hp.cum[i] > far.t + 0.3 or i == #path then
				table.insert(out, p)
			end
		end
	else
		for i, p in path do
			if i == 1 or (hp.cum[i] and hp.cum[i] < hp.total - far.t - 0.3) then
				table.insert(out, p)
			end
		end
		for i = #near, 1, -1 do
			table.insert(out, near[i])
		end
		table.insert(out, path[#path])
	end
	return out
end

-- The value of list's field `want` where its field `by` (rising along it) is v.
local function read(list: { any }, by: string, want: string, v: number): number
	local lo, hi = 1, #list
	if v <= list[1][by] then
		return list[1][want]
	end
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if list[mid][by] <= v then
			lo = mid
		else
			hi = mid
		end
	end
	local a, b = list[lo], list[hi]
	local f = math.clamp((v - a[by]) / math.max(b[by] - a[by], 1e-9), 0, 1)
	return a[want] + (b[want] - a[want]) * f
end

-- How the railway tracks (tracks, by id) join one another, worked out as it's asked for: at[id][e]: what track id's end e
-- joins (see place), once its flat(id) has been; flat(id): its context as it lies unbanked, its ends moved onto what they join
-- (rec.points, rec.lead); level(id): where it stays level though it's banked; work(id): what of it gives way and what's added
-- (see Rails.build), from the contexts trackOf(id) (as it's built: see Crossings.new; flat, till it's set) gives.
function Switches.new(tracks: any): any
	local X: any = { at = {} }
	local flats: { [string]: any }, busy: { [string]: boolean } = {}, {}
	-- (the tram lines there are, by id)
	local trams: any = nil
	function X.trams(): any
		trams = trams or AddOns.stored("tram")
		return trams
	end
	-- (each track alone: rec.links may name one that's gone)
	local function linkOf(rec: any, e: string): any
		local link = rec.links and rec.links[e]
		return if type(link) == "table" and type(link.id) == "string" then link else nil
	end

	-- What track rec's end e joins by its link, within `reach` studs of where it lies: { id, at, s (how far along that track),
	-- dir (1: the way it leaves is on along it, -1: back), x (which line along that one its middle goes on from, out to its
	-- right), p (the point its path starts at), lift (how much higher its path lies than that one's), way (the way it leaves,
	-- unit), and, branching off its side, k (which of its tracks) }; nil where it joins nothing there.
	local function place(rec: any, e: string, link: any, reach: number): any
		local host = tracks[link.id]
		local H = if not host then (if link.at == "side" then nil else tramEnd(X.trams()[link.id], link.at))
			elseif host ~= rec and host.id ~= rec.id then X.flat(link.id)
			else nil
		if not H or #rec.points < 2 then
			return nil
		end
		local hp, L = H.hp, H.L
		local own = withSettings(Rails.settings(rec.settings), Rails.layout)
		local q, on = endOf(rec, e)
		local up = L.top - own.top
		if link.at ~= "side" then
			if hp.closed then
				return nil
			end
			local first = link.at == "start"
			local sg = if first then hp.segs[1] else hp.segs[#hp.segs]
			local p = if first then sg.a else sg.b
			local best, x: any = reach, nil
			for _, c in lineUps(L.centers, own.centers) do
				local d = flat(p + sg.r * c - q).Magnitude
				if d < best - 1e-3 then
					best, x = d, c
				end
			end
			if not x or (reach < math.huge and math.abs(p.Y + up - q.Y) > math.max(reach, Config.deckGap())) then
				return nil
			end
			return {
				id = link.id, at = link.at, s = if first then 0 else hp.total, dir = if first then -1 else 1, x = x,
				p = p + sg.r * x + Vector3.new(0, up, 0), lift = up, way = if first then -sg.d else sg.d,
			}
		end
		local at = nearest(hp, q)
		if not at then
			return nil
		end
		local centers = L.centers
		local k = 1
		for j, c in centers do
			if math.abs(at.x - c) < math.abs(at.x - centers[k]) then
				k = j
			end
		end
		local off = math.sqrt(math.max(at.off * at.off - at.x * at.x, 0) + (at.x - centers[k]) ^ 2)
		if off > reach or (reach < math.huge and math.abs(at.foot.Y + up - q.Y) > math.max(reach, Config.deckGap())) then
			return nil
		end
		-- (the way it leaves, and the side it turns to: by the first of its points clear of that track)
		local way = at.sg.d
		local dir: number?, side: number? = nil, nil
		for _, p in on do
			local v = flat(p - q)
			if v.Magnitude > 1 then
				dir = dir or (if v:Dot(way) >= 0 then 1 else -1)
				local x = (nearest(hp, p).x :: number) - centers[k]
				if math.abs(x) > L.gauge / 2 then
					side = if x > 0 then 1 else -1
					break
				end
			end
		end
		if not dir then
			return nil
		end
		local room = if hp.closed then math.huge elseif dir > 0 then hp.total - at.s else at.s
		if room < AHEAD then
			return nil
		end
		-- (from the outermost track on that side, but over to the one beside it: where its other end joins the same)
		local far = linkOf(rec, if e == "start" then "finish" else "start")
		if side and not (far and far.id == link.id and far.at == "side") then
			k = if side > 0 then #centers else 1
		end
		return {
			id = link.id, at = "side", s = at.s, dir = dir, x = centers[k], k = k, lift = up - DROP, way = way * dir,
			p = at.foot + at.sg.r * centers[k] + Vector3.new(0, up - DROP, 0),
		}
	end
	X.place = place

	-- Branch T's height while it follows what it leaves (at[e], branching off a side), as Banking's humps: over the stretch it
	-- keeps to that one's height, easing back to its own from there.
	local function follow(T: any, at: any): { any }
		local plan, total = Banking.planOf(T.pd, T.hp)
		local parts: any = {}
		for _, e in ENDS do
			local w = at[e]
			if w and w.at == "side" then
				local H = X.flat(w.id)
				local tr = trail(T, e, w, H)
				w.trail = tr
				local host = H.hp
				local list, marks = {}, {}
				local last: any = nil
				for _, r in tr.list do
					local d = if e == "start" then plan(r.t) else total - plan(T.hp.total - r.t)
					local now = { d = d, y = host.point(r.s).Y + w.lift, s = r.s }
					table.insert(list, now)
					if last and math.abs(now.s - last.s) < 5 then
						-- (where that one's path bends between, this one's does)
						for _, c in host.cum do
							if (c - last.s) * (c - now.s) < 0 then
								table.insert(marks, last.d + (now.d - last.d) * (c - last.s) / (now.s - last.s))
							end
						end
					end
					last = now
					if r.t > tr.level + 1 then
						break
					end
				end
				local half = if tr.level == math.huge then total else if e == "start" then plan(tr.level) else total - plan(T.hp.total - tr.level)
				local function height(d: number): number
					local n = #list
					if n >= 2 and d > list[n].d then
						return list[n].y + (list[n].y - list[n - 1].y) / math.max(list[n].d - list[n - 1].d, 1e-6) * (d - list[n].d)
					end
					return read(list, "d", "y", d)
				end
				parts[e] = { half = math.min(half, total), height = height, marks = marks, level = tr.level }
			end
		end
		local a, b = parts.start, parts.finish
		if a and b and a.half + b.half > total - 8 then
			-- (from one track straight over to another: its height eases from the first's to the other's all the way)
			local marks = table.clone(a.marks)
			for _, m in b.marks do
				table.insert(marks, total - m)
			end
			return { {
				s = 0, half = total, k = 0, before = 0, after = 0, marks = marks,
				at = function(d: number): number
					local f = math.clamp(d / total, 0, 1)
					f = f * f * (3 - 2 * f)
					return a.height(d) * (1 - f) + b.height(total - d) * f
				end,
			} }
		end
		local room = (total - (if a then a.half else 0) - (if b then b.half else 0)) / (if a and b then 2 else 1)
		local function ease(part: any, t: number): number
			local rise = math.abs(part.height(part.half) - T.hp.point(t).Y)
			return math.max(math.min(math.max(40 * rise, 12), room), 0.5)
		end
		local humps = {}
		if a then
			table.insert(humps, {
				s = 0, half = a.half, k = 0, before = 0, after = ease(a, math.min(a.level, T.hp.total)), marks = a.marks, at = a.height,
			})
		end
		if b then
			local marks = {}
			for _, m in b.marks do
				table.insert(marks, -m)
			end
			table.insert(humps, {
				s = total, half = b.half, k = 0, before = ease(b, math.max(T.hp.total - b.level, 0)), after = 0, marks = marks,
				at = function(d: number): number
					return b.height(-d)
				end,
			})
		end
		return humps
	end

	function X.flat(id: string): any
		if flats[id] ~= nil then
			return flats[id] or nil
		end
		local rec = tracks[id]
		if not rec or #rec.points < 2 then
			return nil
		end
		if busy[id] then
			-- (each joining the other: as it lies by itself)
			return Rails.trackContext(rec)
		end
		busy[id] = true
		local at: any = {}
		rec.lead, rec.offSide, rec.bent = nil, nil, nil
		if rec.links and not looped(rec) then
			local points, lead = table.clone(rec.points), {}
			for _, e in ENDS do
				local link = linkOf(rec, e)
				local w = if link then place(rec, e, link, if link.hold then math.huge else HOLD) else nil
				if w then
					at[e] = w
					points[if e == "start" then 1 else #points] = w.p - liftOf(rec)
					lead[e] = if e == "start" then w.way else -w.way
					if w.at == "side" then
						lead.gentle = lead.gentle or {}
						lead.gentle[e], rec.offSide = true, true
					end
				end
			end
			if next(lead) then
				rec.points, rec.lead = points, lead
			end
		end
		X.at[id] = at
		local T = Rails.trackContext(rec)
		if T and rec.offSide then
			for _, e in ENDS do
				local w = at[e]
				local H = if w and w.at == "side" then X.flat(w.id) else nil
				local path = if H then bent(T, e, w, H) else nil
				if path then
					rec.bent = path
					T = Rails.trackContext(rec)
				end
			end
			T = Rails.trackContext(rec, nil, follow(T, at))
		end
		busy[id] = nil
		flats[id] = T or false
		return T
	end
	-- (a banked track's, over its crossings and switches level: see Crossings.new)
	X.trackOf = X.flat

	-- The tracks branching off track id: { id, e (which of its ends), w (see place) }, in the same order every time.
	local branches: { [string]: { any } } = {}
	function X.branches(id: string): { any }
		if branches[id] then
			return branches[id]
		end
		local list = {}
		for bid, rec in tracks do
			for _, e in ENDS do
				local link = if bid ~= id then linkOf(rec, e) else nil
				if link and link.id == id and link.at == "side" and X.flat(bid) then
					local w = X.at[bid][e]
					if w then
						table.insert(list, { id = bid, e = e, w = w })
					end
				end
			end
		end
		table.sort(list, function(a: any, b: any): boolean
			return if a.id == b.id then a.e < b.e else a.id < b.id
		end)
		branches[id] = list
		return list
	end

	-- What track id's ends still join, to keep with it (its links); nil: nothing.
	function X.kept(id: string): any
		local out = {}
		for e, w in (if X.flat(id) then X.at[id] else nil) or {} do
			out[e] = { id = w.id, at = w.at }
		end
		return if next(out) then out else nil
	end

	-- The track that end e of track id goes on from (or branches off), or that goes on from it: its id, if any.
	function X.beyond(id: string, e: string): string?
		if X.flat(id) and X.at[id][e] then
			return X.at[id][e].id
		end
		for bid, rec in tracks do
			for _, b in ENDS do
				local link = if bid ~= id then linkOf(rec, b) else nil
				if link and link.id == id and link.at == e and X.flat(bid) and X.at[bid][b] then
					return bid
				end
			end
		end
		return nil
	end

	-- Where track id lies level though it's banked, { from, to } along it: where it branches off another, and others off it.
	function X.level(id: string): { any }
		local T, out = X.flat(id), {}
		for e, w in (if T then X.at[id] else nil) or {} do
			if w.trail then
				local far = math.min(w.trail.level, T.hp.total) + 4
				table.insert(out, if e == "start" then { -1, far } else { T.hp.total - far, T.hp.total + 1 })
			end
		end
		for _, b in X.branches(id) do
			local a, c = b.w.s - 4 * b.w.dir, b.w.s + b.w.dir * (b.w.trail.dLevel + 4)
			table.insert(out, { math.min(a, c), math.max(a, c) })
		end
		return out
	end

	-- The switch by which end e of track id leaves the one it branches off, both as built: { C, H (the two's contexts), w, trail,
	-- side (see trail), turned (1 where the branch runs the same way as that one, -1: the other), cIn (the branch's inner rail,
	-- out to its right), hIn (the other's, to that one's), and each of those rails' heel (how far on from the switch's start it
	-- has parted a flangeway from the rail beside it), throat and nose (where the frog's gap in it starts and ends): cHeel, ...
	-- along the branch, hHeel, ... along the other }; nil where they never part.
	local laid: { [string]: any } = {}
	function X.switch(id: string, e: string): any
		local key = id .. "|" .. e
		if laid[key] ~= nil then
			return laid[key] or nil
		end
		laid[key] = false
		local w0 = if X.flat(id) then X.at[id][e] else nil
		local C, H = X.trackOf(id), if w0 then X.trackOf(w0.id) else nil
		if not (w0 and w0.at == "side" and C and H) then
			return nil
		end
		local w = table.clone(w0)
		local total = C.hp.total
		local toe, cs = C.hp.point(if e == "start" then 0 else total)
		w.s = (along(H.hp, toe, w.s))
		local tr = trail(C, e, w, H)
		if tr.side == 0 then
			return nil
		end
		local _, hs = H.hp.point(w.s)
		local L, side = C.L, tr.side
		local turned = if cs.r:Dot(hs.r) >= 0 then 1 else -1
		local outer, inner = (L.gauge + L.rw) / 2, L.gauge / 2 - FLANGE - L.rw / 2
		local sw: any = {
			C = C, H = H, w = w, trail = tr, side = side, turned = turned, cIn = -turned * side * outer, hIn = w.x + side * outer,
			inner = inner,
		}
		local function onC(t: number): number
			return if e == "start" then t else total - t
		end
		local function onH(d: number): number
			return w.s + w.dir * d
		end
		sw.onC, sw.onH = onC, onH
		-- (how far each rail has crossed over the other track, from its own side of it to the other: -outer where they start)
		local function cAcross(t: number): number
			local p, sg = C.hp.point(onC(t))
			local _, x = along(H.hp, p + sg.r * sw.cIn, onH(t))
			return side * (x - w.x)
		end
		local function hAcross(d: number): number
			local p, sg = H.hp.point(onH(d))
			local _, x = along(C.hp, p + sg.r * sw.hIn, onC(d))
			return -side * turned * x
		end
		local far = tr.list[#tr.list]
		local function reach(f: (number) -> number, goal: number, most: number): number?
			local a = 0
			while a < most do
				local b = math.min(a + 0.5, most)
				if f(b) >= goal then
					for _ = 1, 12 do
						local m = (a + b) / 2
						if f(m) >= goal then
							b = m
						else
							a = m
						end
					end
					return b
				end
				a = b
			end
			return nil
		end
		local room = if H.hp.closed then math.huge elseif w.dir > 0 then H.hp.total - w.s else w.s
		local cFar, hFar = far.t, math.min(far.d + 10, room)
		-- (the nose a hair before they'd lie one on the other: a wheel is on it before it has left the wing rail)
		local nose = outer - 0.04
		sw.cHeel, sw.cThroat, sw.cNose = reach(cAcross, -inner, cFar), reach(cAcross, inner, cFar), reach(cAcross, nose, cFar)
		sw.hHeel, sw.hThroat, sw.hNose = reach(hAcross, -inner, hFar), reach(hAcross, inner, hFar), reach(hAcross, nose, hFar)
		laid[key] = sw
		return sw
	end

	-- Where a bridge under track id is open to other tracks' (see RailWorks.new): [1], [-1]: the stretches { from, to } of its
	-- right and left side where a track parts from it, or it from one; start, finish: what stands under that end of it ("none":
	-- it goes on from another's deck; "open": a pier, another going on from it); nil: nowhere.
	function X.openings(id: string): any
		local T = X.trackOf(id)
		if not T then
			return nil
		end
		local out: any, any = { [1] = {}, [-1] = {} }, false
		-- (how far on two decks have parted)
		local function parted(sw: any): any
			local list = sw.trail.list
			local apart = math.max(RailWorks.deck(sw.H) + RailWorks.inner(sw.C.L), RailWorks.deck(sw.C) + RailWorks.inner(sw.H.L))
			for _, r in list do
				if sw.side * (r.y + sw.w.x) >= apart then
					return r
				end
			end
			return list[#list]
		end
		local function add(side: number, a: number, b: number)
			table.insert(out[side], { math.min(a, b), math.max(a, b) })
			any = true
		end
		for e, w in X.at[id] or {} do
			out[e], any = "none", true
			local sw = if w.at == "side" then X.switch(id, e) else nil
			if sw then
				add(-sw.turned * sw.side, sw.onC(-1), sw.onC(parted(sw).t))
			end
		end
		for _, b in X.branches(id) do
			local sw = X.switch(b.id, b.e)
			if sw then
				add(sw.side, sw.onH(0), sw.onH(parted(sw).d))
			end
		end
		for _, e in ENDS do
			if not out[e] and X.beyond(id, e) then
				out[e], any = "open", true
			end
		end
		return if any then out else nil
	end

	function X.work(id: string): any
		local T = X.trackOf(id)
		if not T then
			return nil
		end
		local at = X.at[id] or {}
		local L, total = T.L, T.hp.total
		local cuts: { [number]: { any } }, adds, zones, skips, gear = {}, {}, {}, {}, {}
		local count = 0
		local function cut(j: number, e: number, a: number, b: number)
			local key = 2 * j + (if e > 0 then 1 else 0)
			cuts[key] = cuts[key] or {}
			table.insert(cuts[key], { math.min(a, b), math.max(a, b) })
		end
		-- (a rail along path hp, x out to its right, from a to b along it: kind "Rail" or "CheckRail")
		local function add(kind: string, hp: any, x: number, a: number, b: number)
			local lo, hi = math.min(a, b), math.max(a, b)
			if not hp.closed then
				lo, hi = math.max(lo, 0), math.min(hi, hp.total)
			end
			if hi - lo > 0.3 then
				table.insert(adds, { kind = kind, hp = hp, x = x, a = lo, b = hi })
			end
		end
		local lead = 0.7 * L.gauge
		-- as the branch
		for _, e in ENDS do
			local w = at[e]
			local sw = if w and w.at == "side" then X.switch(id, e) else nil
			if sw then
				count += 1
				local C, H, onC, onH, side, turned = sw.C, sw.H, sw.onC, sw.onH, sw.side, sw.turned
				local e2 = if sw.cIn > 0 then 1 else -1
				table.insert(skips, if e == "start" then { -1, sw.trail.own } else { total - sw.trail.own, total + 1 })
				if not L.flush and sw.cHeel and (T.rec.settings.TrackSwitchSet or DEFAULTS.TrackSwitchSet) ~= "To The Branch" then
					cut(1, e2, onC(-1), onC(sw.cHeel))
					local p, sg = C.hp.point(onC(sw.cHeel))
					local s = along(H.hp, p + sg.r * sw.cIn, onH(sw.cHeel))
					add("Rail", H.hp, sw.w.x - side * sw.inner, sw.w.s, s + sw.w.dir * LAP)
				end
				if sw.cThroat then
					local nose = sw.cNose or sw.trail.list[#sw.trail.list].t
					cut(1, e2, onC(sw.cThroat), onC(nose))
					-- (its wing rail, along the other's flangeway)
					local p, sg = C.hp.point(onC(sw.cThroat))
					local s0 = along(H.hp, p + sg.r * sw.cIn, onH(sw.cThroat))
					p, sg = C.hp.point(onC(nose))
					local s1 = along(H.hp, p + sg.r * sw.cIn, onH(nose))
					add("CheckRail", H.hp, sw.w.x + side * sw.inner, s0 - sw.w.dir * LAP, s1 + sw.w.dir * L.gauge / 2)
					-- (and its check rail, unless the frog of a switch at its other end is there)
					local a, b = sw.cThroat - lead, nose + lead
					local w2 = at[if e == "start" then "finish" else "start"]
					local far = if w2 and w2.at == "side" then X.switch(id, if e == "start" then "finish" else "start") else nil
					if not L.flush and not (far and far.cThroat and total - far.cThroat > a and total - (far.cNose or total) < b) then
						add("CheckRail", C.hp, turned * side * sw.inner, onC(math.max(a, 0)), onC(math.min(b, total)))
					end
				end
				local kind = T.rec.settings.TrackSwitchGear or DEFAULTS.TrackSwitchGear
				if kind ~= "None" and L.bed ~= "Street" then
					table.insert(gear, { kind = kind, sw = sw })
				end
			end
		end
		-- as the one branched off
		for _, b in X.branches(id) do
			local sw = X.switch(b.id, b.e)
			if sw then
				local C, H, onC, onH, side, turned = sw.C, sw.H, sw.onC, sw.onH, sw.side, sw.turned
				local k, on = sw.w.k, if b.e == "start" then 1 else -1
				if not L.flush and sw.hHeel and C.rec.settings.TrackSwitchSet == "To The Branch" then
					cut(k, side, onH(0), onH(sw.hHeel))
					local p, sg = H.hp.point(onH(sw.hHeel))
					local t = along(C.hp, p + sg.r * sw.hIn, onC(sw.hHeel))
					add("Rail", C.hp, turned * side * sw.inner, onC(0), t + on * LAP)
				end
				if sw.hThroat then
					local nose = sw.hNose or (sw.hThroat + 4)
					cut(k, side, onH(sw.hThroat), onH(nose))
					local p, sg = H.hp.point(onH(sw.hThroat))
					local t0 = along(C.hp, p + sg.r * sw.hIn, onC(sw.hThroat))
					p, sg = H.hp.point(onH(nose))
					local t1 = along(C.hp, p + sg.r * sw.hIn, onC(nose))
					add("CheckRail", C.hp, -turned * side * sw.inner, t0 - on * LAP, t1 + on * L.gauge / 2)
					if not L.flush then
						add("CheckRail", H.hp, sw.w.x - side * sw.inner, onH(sw.hThroat - lead), onH(nose + lead))
					end
				end
				if L.sleeper then
					-- (its sleepers reach on under the branch till that has its own; from one track over to another, till it's
					-- nearer to that one, clear of that one's)
					local tr = sw.trail
					local last = tr.dOwn - (if tr.own < math.huge then L.sleeper.length / 2 * tr.sin + L.sleeper.width + 0.15 else 0)
					local e2 = if b.e == "start" then "finish" else "start"
					local w2 = X.at[b.id][e2]
					local far = if w2 and w2.at == "side" and w2.id ~= id then X.switch(b.id, e2) else nil
					if far and tr.own + far.trail.own > C.hp.total then
						for _, r in tr.list do
							if math.abs(r.y) >= math.abs(read(far.trail.list, "t", "y", math.max(C.hp.total - r.t, 0))) then
								last = math.min(last, r.d)
								break
							end
						end
					else
						far = nil
					end
					table.insert(zones, { sw = sw, last = last, far = far })
				end
			end
		end
		if count == 0 and #zones == 0 and next(cuts) == nil then
			return nil
		end

		local W: any = { count = count }
		function W.cuts(j: number, e: number): any
			return cuts[2 * j + (if e > 0 then 1 else 0)]
		end
		-- Its sleepers s studs along it, { from, to } across each; nil: one under each of its tracks, as anywhere else.
		function W.sleepers(s: number): any
			for _, r in skips do
				if s > r[1] and s < r[2] then
					return {}
				end
			end
			local spans: any = nil
			local half = L.sleeper.length / 2
			for _, z in zones do
				local sw = z.sw
				local d = sw.w.dir * (s - sw.w.s)
				if T.hp.closed then
					d = (d + total / 2) % total - total / 2
				end
				if d > -0.01 and d <= z.last then
					if not spans then
						spans = {}
						for _, c in L.centers do
							table.insert(spans, { c - half, c + half })
						end
					end
					local y = read(sw.trail.list, "d", "y", d)
					local far = half
					if z.far then
						-- (no further than clear of the other track's sleepers)
						local t = read(sw.trail.list, "d", "t", d)
						far = math.min(far, math.abs(read(z.far.trail.list, "t", "y", math.max(sw.C.hp.total - t, 0))) - half - 0.15)
					end
					local a, b = sw.w.x + y - sw.side * half, sw.w.x + y + sw.side * far
					table.insert(spans, { math.min(a, b), math.max(a, b) })
				end
			end
			if spans then
				table.sort(spans, function(a: any, b: any): boolean
					return a[1] < b[1]
				end)
				local out = { spans[1] }
				for i = 2, #spans do
					local last = out[#out]
					if spans[i][1] <= last[2] + 0.1 then
						last[2] = math.max(last[2], spans[i][2])
					else
						table.insert(out, spans[i])
					end
				end
				return out
			end
			return nil
		end
		-- What's added: blades standing open, wing and check rails, and what works the switch. Returns the part count.
		function W.finish(model: any): number
			local made = 0
			for _, a in adds do
				local strips = if a.kind == "Rail"
					then Rails.railStrips(L)
					else { Rails.strip(a.kind, "TrackRail", -L.rw / 2, L.rw / 2, L.top, L.base) }
				if a.kind ~= "Rail" then
					OwnTrack.paint(L, strips[1].base)
				end
				made += Rails.sweep(model, Rails.lineBetween(a.hp, a.x, a.a, a.b), false, strips)
			end
			for _, g in gear do
				made += Switches.gear(model, g.sw, g.kind, OwnModels.of("SwitchGear", T.rec.settings))
			end
			return made
		end
		return W
	end
	return X
end

-- What works switch sw (see new), beside its blades: a Motor (a low box, its rods to the blades), or a Lever Stand (a lever
-- with a weight on it), or a model of your own (own: see OwnModels), its front to the track; a Model named SwitchGear in
-- `parent`. Returns the part count.
function Switches.gear(parent: any, sw: any, kind: string, own: any?): number
	local H, w = sw.H, sw.w
	local L = H.L
	local model = Instance.new("Model")
	model.Name = "SwitchGear"
	-- (beside the track it leaves, on the side away from the branch; where another track is there, on the branch's, a little
	-- before it)
	local out = -sw.side
	local d = 0.9
	if (out > 0 and w.k < #L.centers) or (out < 0 and w.k > 1) then
		out, d = sw.side, -1.2
	end
	local p, sg = H.hp.point(sw.onH(math.max(d, if H.hp.closed then d else 0)))
	local r, on = sg.r, flat(sg.d).Unit
	local reach = (if L.sleeper then L.sleeper.length else 2 * L.outer + 1.6) / 2
	local made = 0
	local function part(name: string, size: any, cf: any, color: any, material: Enum.Material, shape: Enum.PartType?): any
		local q: any = Instance.new("Part")
		q.Name = name
		q.Anchored, q.CanTouch, q.CanCollide, q.CastShadow = true, false, false, false
		q.TopSurface, q.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if shape then
			q.Shape = shape
		end
		q.Material, q.Color = material, toColor(color)
		q.Size, q.CFrame = size, cf
		q.Parent = model
		made += 1
		return q
	end
	local metal, grey, dark = Enum.Material.Metal, { 118, 122, 124 }, { 60, 62, 64 }
	-- (frames: out across the track, up, along it)
	local function at(x: number, y: number, z: number): any
		return CFrame.fromMatrix(p + r * (w.x + out * x) + Vector3.new(0, y, 0) + on * z, r * out, Vector3.yAxis, (r * out):Cross(Vector3.yAxis))
	end
	local deck = L.lift
	-- (out of the trains' way: a lever, and a motor that stands higher than the rails, as over paving or grass)
	local far = math.max(reach + 1.15, if kind == "Lever Stand" then 1.05 * L.gauge + 0.35
		elseif deck + 0.63 > L.top + 0.3 then 1.05 * L.gauge + 0.9
		else 0)
	if own then
		-- (clear of the sleepers, and of the trains: its front as near as that leaves it)
		local by = math.max(reach + 0.3, 1.05 * L.gauge + 0.35)
		local q, away = at(by, deck, 0).Position, r * out
		local _, parts = OwnModels.stand(model, own, CFrame.lookAt(q, q - Vector3.new(away.X, 0, away.Z)) * OwnModels.byFront(own))
		made += parts
		far = by + 0.6
	end
	-- (the rods, just under the rails, from beside the track to its far blade)
	local rodY = L.base - 0.08
	local from, to = -L.gauge / 2 + 0.2, far - 0.4
	for _, z in { -0.18, 0.18 } do
		part("SwitchRod", Vector3.new(to - from, 0.1, 0.1), at((from + to) / 2, rodY, z), dark, metal)
	end
	if own then
		-- (its rods are all it has of the built-in one)
	elseif kind == "Lever Stand" then
		part("SwitchStand", Vector3.new(1.1, 0.35, 1.5), at(far, deck + 0.17, 0), dark, metal)
		local lean = CFrame.Angles(0, 0, math.rad(-52))
		local foot = at(far - 0.2, deck + 0.3, 0)
		part("SwitchLever", Vector3.new(0.14, 2.3, 0.14), foot * lean * CFrame.new(0, 1.15, 0), { 205, 205, 200 }, metal)
		part("SwitchWeight", Vector3.new(0.34, 0.85, 0.85), foot * lean * CFrame.new(0, 1.75, 0.02) * CFrame.Angles(0, math.rad(90), 0),
			{ 190, 45, 38 }, metal, Enum.PartType.Cylinder)
	else
		part("SwitchMotor", Vector3.new(1.4, 0.55, 2.5), at(far, deck + 0.27, 0), grey, metal)
		part("SwitchMotor", Vector3.new(1.55, 0.1, 2.65), at(far, deck + 0.58, 0), dark, metal)
	end
	model.Parent = parent
	return made
end

-- Finds what `target` (a track to be built among tracks, one of them built again or a new one) joins: what it did, while its
-- ends still lie within HOLD studs of it, else a track one lies on now (its end, or the middle of one of its tracks), and fits
-- it to a track it branches off (target.links, target.settings); and those joining nothing yet that an end of lies on the middle
-- of it so, now joined to it (theirs), where that changes nothing of theirs: one track, as this one is but for how many it has,
-- both with Track Switches on. Returns the ids of the tracks that join it and so move with
-- it (their links kept wherever it has gone to, theirs fitted too), and of those it (or they) join, or did, to be built again
-- as they are.
function Switches.settle(target: any, tracks: any): ({ string }, { string })
	local before = tracks[target.id]
	local now = table.clone(tracks)
	now[target.id] = target
	local kept = target.links
	target.links = nil
	local links: any = {}
	local switching = target.settings.TrackSwitches ~= false
	if #target.points >= 2 then
		local X = Switches.new(now)
		-- (whether another than track `by` already goes on from end `at` of track id, or that end itself from another)
		local function taken(by: string, id: string, at: string): boolean
			local host = now[id]
			if host and host.links and host.links[at] then
				return true
			end
			for bid, rec in now do
				for _, e in ENDS do
					local link = if bid ~= by and rec.links then rec.links[e] else nil
					if type(link) == "table" and link.id == id and link.at == at then
						return true
					end
				end
			end
			return false
		end
		-- (what end e of track `of` lies on: of all of them, or of track `only`)
		local function find(of: any, e: string, only: string?): any
			local q = endOf(of, e)
			local best: any, least = nil, math.huge
			local function try(id: string, at: string, reach: number, cost: number)
				local ok, w = pcall(X.place, of, e, { id = id, at = at }, reach)
				if ok and w then
					local off = cost + flat(w.p - q).Magnitude
					if off < least then
						best, least = { id = id, at = at }, off
					end
				end
			end
			for id in if only then {} else X.trams() do
				for _, at in ENDS do
					if not taken(of.id, id, at) then
						try(id, at, NEAR, 0)
					end
				end
			end
			for id, host in if only then { [only] = now[only] } else now do
				if id == of.id or #host.points < 2 then
					continue
				end
				-- (one joined to this one there itself follows it)
				local mine = false
				for _, b in ENDS do
					local link = host.links and host.links[b]
					if type(link) == "table" and link.id == of.id and flat(endOf(host, b) - q).Magnitude < 2 then
						mine = true
					end
				end
				local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
				for _, p in host.points do
					x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
				end
				local pad = 80 + 2 * (tonumber(host.settings.TrackCount) or 1) * (tonumber(host.settings.TrackSpacing) or 14)
				if mine or q.X < x0 - pad or q.X > x1 + pad or q.Z < z0 - pad or q.Z > z1 + pad then
					continue
				end
				for _, at in ENDS do
					if not taken(of.id, id, at) then
						try(id, at, NEAR, 0)
					end
				end
				if of.settings.TrackSwitches ~= false then
					try(id, "side", NEAR, 1000)
				end
			end
			return best
		end
		for _, e in if looped(target) then {} else ENDS do
			local link = if type(kept) == "table" then kept[e] else nil
			if type(link) == "table" and (now[link.id] or X.trams()[link.id]) and (switching or link.at ~= "side")
				and X.place(target, e, link, HOLD)
			then
				links[e] = { id = link.id, at = link.at }
			else
				links[e] = find(target, e)
			end
		end
		target.links = if next(links) then links else nil
		-- (built before it, or while it was otherwise)
		for id, rec in if switching then tracks else {} do
			if id == target.id or #rec.points < 2 or looped(rec) then
				continue
			end
			local alike = math.round(tonumber(rec.settings.TrackCount) or 1) <= 1
			local fits = if alike then Switches.fit(rec.settings, target.settings) else nil
			for _, k in if alike then RAIL.SWITCH_KEYS else {} do
				local a, b = rec.settings[k], fits[k]
				alike = alike and (if type(a) == "table" and type(b) == "table" then table.concat(a, ",") == table.concat(b, ",") else a == b)
			end
			for _, e in if alike then ENDS else {} do
				local link = if rec.links then rec.links[e] else nil
				local gone = type(link) ~= "table" or not (now[link.id] or X.trams()[link.id])
				local on = if gone then find(rec, e, target.id) else nil
				if on and on.at == "side" then
					rec.links = table.clone(rec.links or {})
					rec.links[e] = on
				end
			end
		end
	end
	target.links = if next(links) then links else nil

	local function fitted(rec: any)
		for _, e in ENDS do
			local link = rec.links and rec.links[e]
			local host = if type(link) == "table" and link.at == "side" then now[link.id] else nil
			if host then
				rec.settings = Switches.fit(rec.settings, host.settings)
				return
			end
			local tram = if type(link) == "table" and not now[link.id] then AddOns.stored("tram")[link.id] else nil
			if tram then
				rec.settings = fitTram(rec.settings, tram, link.at)
			end
		end
	end
	fitted(target)
	local moving, again, seen = {}, {}, { [target.id] = true }
	local X, Old = Switches.new(now), if before then Switches.new(tracks) else nil
	local function follow(id: string)
		local found = {}
		for bid, rec in tracks do
			if not seen[bid] and rec.links then
				local holds = false
				local copy = table.clone(rec.links)
				for _, e in ENDS do
					local link = copy[e]
					if type(link) == "table" and link.id == id
						and (id ~= target.id or X.place(rec, e, link, HOLD) or (Old and Old.place(rec, e, link, HOLD)))
					then
						copy[e] = { id = link.id, at = link.at, hold = true }
						holds = true
					end
				end
				if holds then
					rec.links = copy
					table.insert(found, bid)
				end
			end
		end
		table.sort(found)
		for _, bid in found do
			if not seen[bid] then
				seen[bid] = true
				fitted(tracks[bid])
				table.insert(moving, bid)
				follow(bid)
			end
		end
	end
	if #target.points >= 2 then
		follow(target.id)
	end
	local function joins(list: any)
		for _, link in list or {} do
			local id = type(link) == "table" and link.id
			if id and tracks[id] and not seen[id] then
				seen[id] = true
				table.insert(again, id)
			end
		end
	end
	joins(target.links)
	joins(kept)
	joins(before and before.links)
	for _, id in moving do
		joins(tracks[id].links)
	end
	return moving, again
end

-- Where a track's point goes when the viewport is clicked at q, on or by one of the tracks, or by a tram line's end: { p (the
-- point), id, at (what of it: an end, or its side), rec, tram }; nil: on none. ends: how near an end it may be; side: whether its
-- side will do.
function Switches.snap(q: any, tracks: any, ends: number, side: boolean): any
	local X = Switches.new(tracks)
	local count = math.clamp(math.round(S.TrackCount), 1, 8)
	local spacing = S.TrackSpacing
	local own = table.create(count)
	for j = 1, count do
		own[j] = (j - (count + 1) / 2) * spacing
	end
	local best: any, near = nil, math.huge
	for id, rec in X.trams() do
		for _, at in ENDS do
			local H = tramEnd(rec, at)
			for _, c in if H then lineUps(H.L.centers, if count == 2 then H.L.centers else own) else {} do
				local sg = H.hp.segs[1]
				local to = sg.a + sg.r * c
				local d = flat(to - q).Magnitude
				if d < ends and d < near and math.abs(to.Y - q.Y) < 6 then
					best, near = { p = Vector3.new(to.X, q.Y, to.Z), id = id, at = at, rec = rec, tram = true }, d
				end
			end
		end
	end
	for id, rec in tracks do
		local ok, T = pcall(X.flat, id)
		if not ok or not T then
			continue
		end
		local down = liftOf(rec)
		if not T.hp.closed then
			for _, at in ENDS do
				local sg = if at == "start" then T.hp.segs[1] else T.hp.segs[#T.hp.segs]
				local p = if at == "start" then sg.a else sg.b
				for _, c in lineUps(T.L.centers, own) do
					local to = p + sg.r * c
					local d = flat(to - q).Magnitude
					if d < ends and d < near and math.abs(p.Y - q.Y) < 6 then
						best, near = { p = to - down, id = id, at = at, rec = rec }, d
					end
				end
			end
		end
	end
	if best or not side then
		return best
	end
	for id, rec in tracks do
		local ok, T = pcall(X.flat, id)
		if ok and T then
			local at = nearest(T.hp, q)
			if at and at.off < T.L.half + 1 and math.abs(at.foot.Y - q.Y) < 6 then
				local x = T.L.centers[1]
				for _, c in T.L.centers do
					if math.abs(at.x - c) < math.abs(at.x - x) then
						x = c
					end
				end
				if at.off < near then
					best, near = { p = at.foot + at.sg.r * x - liftOf(rec), id = id, at = "side", rec = rec }, at.off
				end
			end
		end
	end
	return best
end

return Switches
