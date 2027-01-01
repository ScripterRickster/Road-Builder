--[[
	RoadJoins: Intersections: a road's junctions with the other roads and itself (roadJoins).
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local RingPaving = require(script.Parent.RingPaving)
local TemplateRoads = require(script.Parent.TemplateRoads)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)
local Junctions = require(script.Parent.Junctions)
local Approaches = require(script.Parent.Approaches)
local Street = require(script.Parent.Street)

local DEFAULTS = Config.DEFAULTS
local Ring = RingPaving.Ring
local TemplateRoad = TemplateRoads.TemplateRoad
local pathHelper = RoadContext.pathHelper
local eachSegment = RoadContext.eachSegment
local flatUnit = RoadContext.flatUnit
local roadPoint = RoadContext.roadPoint
local Plan2 = PlanGeometry.Plan2
local roadJunctions = Junctions.roadJunctions
local junctionApproaches = Approaches.junctionApproaches
local Tuning = Config.Tuning

-- The least there may be between two roads' crosswalks across the one both stop at (studs): with less they're one intersection (see adjust).
local BETWEEN = 4

-- Road id's intersections with the other stored roads (recs; ctxOf(id) = context, or nil if it can't join), and with
-- itself: { cuts = approaches where it's the minor road, mouths = where it's the major, partners = set of the other
-- roads' ids, unjoined = how many places it meets another with no intersection laid out there (too shallow an angle,
-- or bending round inside it: they overlap), missed = those, each { at, angle (degrees, of their middle lines there), least (Min
-- Intersection Angle), cross (they cross, else one ends there) } }. cache keeps each pair's approaches (and the rest worked out
-- here) for the other roads asked about.
-- Where it crosses itself (or ends on its own side) the pass carrying on is the major road: a stretch of it standing in
-- for that (see windowOf), whose approaches are both a cut and a mouth of it. Where three or more roads cross at one
-- spot, the widest (ties by id) carries on and the others each stop at it alone (their own junctions with one another
-- left out), stopping clear of one another where they'd reach into each other (see adjust).
local function roadJoins(id: string, recs: any, ctxOf: any, cache: any): any
	local joins: any = { cuts = {}, mouths = {}, partners = {} }
	local mine: any = ctxOf(id)
	if not (mine and (mine.join or mine.rec.rounded or mine.rec.culdesac)) then
		return joins
	end
	-- only roads whose waypoints come anywhere near are worth laying out
	local boxes = cache["\0boxes"] or {}
	cache["\0boxes"] = boxes
	local function bounds(rec: any): (number, number, number, number)
		local b = boxes[rec]
		if not b then
			local pad = TemplateRoad.reach(rec.settings) + (tonumber(rec.settings.JoinDistance) or 4) + 20
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for _, p in rec.points do
				x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
			end
			b = { x0 - pad, z0 - pad, x1 + pad, z1 + pad }
			boxes[rec] = b
		end
		return b[1], b[2], b[3], b[4]
	end
	local function near(ra: any, rb: any): boolean
		local ax0, az0, ax1, az1 = bounds(ra)
		local bx0, bz0, bx1, bz1 = bounds(rb)
		return bx1 >= ax0 and ax1 >= bx0 and bz1 >= az0 and az1 >= bz0
	end
	-- (where two cross, the one carrying on, as roadJunctions has it)
	local function wider(x: any, y: any): boolean
		if math.abs(x.W - y.W) > 1e-6 then
			return x.W > y.W
		end
		return x.rec.id < y.rec.id
	end
	-- A road's turn lanes entry (raw, as kept: see Plan2.junctionSlots) as they're laid: { left, right, added (style "Added
	-- Lanes", else "Existing Lanes"), arrows, length, bike (its bike lane design there), slip (a slip lane at its right
	-- corner), slipRadius (its curb return's, 0: automatic), island (its island's kind, see Slip Lane Island; nil: as the
	-- road it's built with has it, see Plan2.slipIsland), fit (where the added lanes and the slip lane don't both fit,
	-- which gives way, as chosen: "lanes", the slip lane; "slip", the added lanes; nil, not chosen, as "slip": see
	-- junctionApproaches' majorBays) }; nil for none. A Pocket or Mixing Zone design has a right
	-- turn lane added at least (the bike lane between it and the lanes going on, or merging into it); where the bike lane
	-- there is two-way (twoWayBike), neither: Conventional (its riders coming the other way would have to cross the turn
	-- lane, or ride in it against its traffic).
	local function turnOf(raw: any, twoWayBike: boolean?): any
		local left = if type(raw) == "table" then math.max(math.floor(tonumber(raw.left) or 0), 0) else 0
		local right = if type(raw) == "table" then math.max(math.floor(tonumber(raw.right) or 0), 0) else 0
		local bike = if type(raw) == "table" and table.find(Plan2.BIKE_DESIGNS, raw.bike) then raw.bike else "Conventional"
		if twoWayBike and (bike == "Pocket" or bike == "Mixing Zone") then
			bike = "Conventional"
		end
		local slip = type(raw) == "table" and raw.slip == true
		local added = type(raw) == "table" and raw.style == "Added Lanes"
		if (bike == "Pocket" or bike == "Mixing Zone") and (right == 0 or not added) then
			right, added = math.max(right, 1), true
		end
		if left + right == 0 and bike == "Conventional" and not slip then
			return nil
		end
		return {
			left = math.min(left, 8), right = math.min(right, 8), added = added and left + right > 0,
			arrows = type(raw) == "table" and raw.arrows == true,
			length = math.clamp((if type(raw) == "table" then tonumber(raw.length) else nil) or 60, 5, 2000), bike = bike,
			slip = slip, slipRadius = if slip and type(raw) == "table" then math.max(tonumber(raw.slipRadius) or 0, 0) else 0,
			island = if slip and type(raw) == "table" and (raw.island == "Painted" or raw.island == "Raised Curb") then raw.island else nil,
			fit = if slip and type(raw) == "table" and (raw.fit == "lanes" or raw.fit == "slip") then raw.fit else nil,
		}
	end
	-- (whether road rec's bike lane beside its traffic moving dir, the side laid sees, is two-way)
	local function twoWayBike(rec: any, dir: number): boolean
		local set = rec.settings
		if dir > 0 or set.TwoWay == false then
			return set.RightBikeLane == true and set.RightBikeDirection == "Two-Way"
		end
		return set.LeftBikeLane == true and set.LeftBikeDirection == "Two-Way"
	end
	-- Road rec's turn lanes for traffic moving dir along it as they're laid (turn: see turnOf): right turns of its own lanes
	-- going on round a slip lane's island past a bike lane by the curb on that side swap with it (swap: the bike lane moves
	-- in past them before the island, see buildJoined; where the road runs through the junction, they're added instead, the
	-- bike lane between them and the lanes going on: a bike pocket), as they're added where an emergency lane lies there,
	-- or a two-way bike lane (which never goes between them and the lanes going on: it goes on round the island with
	-- them). Not where all its lanes turn right (no lanes going on for it to lie beside: it goes on round the island with
	-- them), nor where no lane's left to turn right beside those turning left.
	local function laid(rec: any, turn: any, dir: number): any
		local set = rec.settings
		local right = dir > 0 or set.TwoWay == false
		local bike = if right then set.RightBikeLane else set.LeftBikeLane
		local n = math.max(math.floor(tonumber(set.LanesPerDirection) or DEFAULTS.LanesPerDirection), 1)
		local turning = if turn then math.min(turn.right, math.max(n - turn.left, 0)) else 0
		if turn and turn.slip and not turn.added and turning > 0 and bike == true then
			-- (slipLaid: what this changed for the slip lane, undone where none is built, see junctionApproaches)
			local curbLane = if right then set.RightShoulder == true or set.RightParking == true
				else set.LeftShoulder == true or set.LeftParking == true
			if curbLane or twoWayBike(rec, dir) then
				turn.added, turn.slipLaid = true, "added"
			elseif turning < n then
				turn.swap, turn.slipLaid = true, "swap"
			end
		end
		return turn
	end
	-- Road rec's turn lanes at the junction it knows as jKey (rec.turns[jKey .. "+" / "-"]: those of the approach going
	-- forward / back along it), by way in; each knowing whose it is and its key (road, key: for the panel to ask about it,
	-- see Panel's turnConflicts).
	local function turnsAt(rec: any, jKey: string): any
		local turns: any = {}
		for _, dir in { 1, -1 } do
			local key = jKey .. (if dir > 0 then "+" else "-")
			turns[dir] = laid(rec, turnOf(rec.turns and rec.turns[key], twoWayBike(rec, dir)), dir)
			if turns[dir] then
				turns[dir].road, turns[dir].key = rec.id, key
			end
		end
		return turns
	end
	-- Whether a third road, wider than both, runs on across where junction j lies (level with it): the two each meet that
	-- one there instead, one junction of three or more roads. (Never a road's entry to a roundabout: the ring cuts any
	-- road crossing it, so none runs on across one, however wide.)
	local pairAps: (string, string) -> { any }
	local function covered(j: any): boolean
		if j.major.roundabout or j.minor.roundabout then
			return false
		end
		local p = roadPoint(j.minor, j.s)
		for zId, rz in recs do
			if zId ~= j.minor.rec.id and zId ~= j.major.rec.id and not rz.ramp and #rz.points >= 2 then
				local x0, z0, x1, z1 = bounds(rz)
				if p.X >= x0 and p.X <= x1 and p.Z >= z0 and p.Z <= z1 then
					local z = ctxOf(zId)
					local rb = z and z.join and z.roundabout
					if rb then
						-- (two roads crossing within a roundabout: each comes in to it instead, see roadJunctions)
						local off = Vector3.new(p.X - rb.center.X, 0, p.Z - rb.center.Z).Magnitude
						if off <= rb.radius + math.max(j.major.W, j.minor.W) / 2 and math.abs(p.Y - rb.center.Y) <= math.max(z.reach, j.major.reach) + 1 then
							return true
						end
					elseif z and z.join and wider(z, j.major) and wider(z, j.minor) then
						local pr = z.hp.project(p)
						if math.abs(pr.lateral) <= z.W / 2 + 1 and pr.foot and math.abs(pr.foot.Y - p.Y) <= math.max(z.reach, j.major.reach) then
							-- (it runs on across there by its own width, or (a short road) each of the two meets it there,
							-- as their junctions with it are laid out)
							local function meets(x: any): boolean
								for _, ap in pairAps(zId, x.rec.id) do
									if ap.major == z and ap.minor == x
										and Vector3.new(ap.e.X - p.X, 0, ap.e.Z - p.Z).Magnitude <= (z.W + x.W) / math.min(z.joinSin, x.joinSin)
									then
										return true
									end
								end
								return false
							end
							if z.hp.closed or (pr.s > z.W and z.hp.total - pr.s > z.W) or (meets(j.minor) and meets(j.major)) then
								return true
							end
						end
					end
				end
			end
		end
		return false
	end
	-- Junction j's approaches (see junctionApproaches); none where a road crosses another with only one side of it laid out (at too shallow an
	-- angle on the other, or bending round inside it there): it'd stop at that one, the rest of it missing.
	local function approachesOf(j: any): { any }
		local laidOut = junctionApproaches(j)
		return if j.kind == "X" and #laidOut == 1 then {} else laidOut
	end
	-- The approaches of roads aId and bId's junctions, worked out once.
	function pairAps(aId: string, bId: string): { any }
		local key = if aId < bId then aId .. "|" .. bId else bId .. "|" .. aId
		local aps = cache[key]
		if aps ~= nil then
			return aps
		end
		aps = {}
		cache[key] = aps
		local ra, rb = recs[aId], recs[bId]
		if aId == bId or not (ra and rb) or ra.ramp or rb.ramp or #ra.points < 2 or #rb.points < 2 or not near(ra, rb) then
			return aps
		end
		local a, b = ctxOf(if aId < bId then aId else bId), ctxOf(if aId < bId then bId else aId)
		if not (a and b) then
			return aps
		end
		local js = roadJunctions(a, b)
		-- Each junction's key on each road, for its turn lanes: the other road's id and which of their junctions it is,
		-- counting along it (each road's turn lanes found at them where they lay: see Plan2.matchTurns)
		for _, c in { a, b } do
			local oId = if c == a then b.rec.id else a.rec.id
			local slots = Plan2.junctionSlots(c, js)
			local found = Plan2.matchTurns(c.rec, oId, slots, (a.W + b.W) / 2 + 8)
			for _, sl in slots do
				local j = sl.j
				j.keys = j.keys or {}
				j.keys[c.rec.id] = oId .. "#" .. sl.k
				j.turn = j.turn or {}
				j.turn[c.rec.id] = {
					[1] = laid(c.rec, turnOf(found[sl] and found[sl][1], twoWayBike(c.rec, 1)), 1),
					[-1] = laid(c.rec, turnOf(found[sl] and found[sl][-1], twoWayBike(c.rec, -1)), -1),
				}
				-- (each knowing whose it is and its key, as the road keeps them once built: see turnsAt)
				for dir, t in j.turn[c.rec.id] do
					t.road, t.key = c.rec.id, j.keys[c.rec.id] .. (if dir > 0 then "+" else "-")
				end
			end
		end
		for _, j in js do
			if not covered(j) then
				local n0 = #aps
				for _, ap in approachesOf(j) do
					table.insert(aps, ap)
				end
				-- (a meeting where no approach could be laid out - at too shallow an angle, or bending round inside the
				-- other road: the two overlap there, for the panel to say so)
				if #aps == n0 then
					local missed = cache[key .. "\0unjoined"] or {}
					cache[key .. "\0unjoined"] = missed
					table.insert(missed, {
						at = j.at, angle = math.deg(math.asin(math.min(j.sinA, 1))), least = math.deg(math.asin(j.leastSin)), cross = j.kind == "X",
					})
				end
			end
		end
		return aps
	end

	-- Where road c crosses itself, its passes at least `gap` apart along it, or ends on its own side (heading into it,
	-- within its half width and Join Distance): { sA = where the pass carrying on lies, s = where the other stops (where it
	-- crosses, or its end), kind = "X" / "T", dirIn = (a T) 1 its finish, -1 its start }, in order of sA.
	local function selfJunctions(c: any): { any }
		local out: { any } = {}
		local segs, cum, total, closed = c.pd.segs, c.hp.cum, c.hp.total, c.hp.closed
		local gap = 3 * c.W + 20
		local function apart(s1: number, s2: number): number
			local d = math.abs(s1 - s2)
			return if closed then math.min(d, total - d) else d
		end
		local found: { any } = {}
		for i = 1, #segs do
			local sa = segs[i]
			for k = i + 1, #segs do
				local sb = segs[k]
				local p, r = sa.a, sa.b - sa.a
				local q, w = sb.a, sb.b - sb.a
				local den = r.X * w.Z - r.Z * w.X
				if math.abs(den) > 1e-9 then
					local t = ((q.X - p.X) * w.Z - (q.Z - p.Z) * w.X) / den
					local u = ((q.X - p.X) * r.Z - (q.Z - p.Z) * r.X) / den
					-- (a banked road as it'd lie level: see roadJunctions)
					if t >= 0 and t <= 1 and u >= 0 and u <= 1
						and math.abs(Banking.levelY(sa, sa.len * t) - Banking.levelY(sb, sb.len * u)) <= c.reach
					then
						local s1, s2 = cum[i] + sa.len * t, cum[k] + sb.len * u
						local seen = apart(s1, s2) < gap
						for _, f in found do
							seen = seen or (apart(f[1], s1) < 1 and apart(f[2], s2) < 1)
						end
						if not seen then
							table.insert(found, { s1, s2, math.abs(flatUnit(r):Cross(flatUnit(w)).Y) })
						end
					end
				end
			end
		end
		local ended = {}
		for _, f in found do
			local reachEnd = c.W / 2 / math.max(f[3], 0.3) + c.reach
			local function endOf(at: number): number?
				if closed then
					return nil
				elseif at <= reachEnd then
					return -1
				elseif total - at <= reachEnd then
					return 1
				end
				return nil
			end
			local e1, e2 = endOf(f[1]), endOf(f[2])
			if e1 and e2 then
				continue
			elseif e1 or e2 then
				local e = (e1 or e2) :: number
				ended[e] = true
				table.insert(out, { sA = if e1 then f[2] else f[1], s = if e > 0 then total else 0, kind = "T", dirIn = e })
			else
				table.insert(out, { sA = f[1], s = f[2], kind = "X" })
			end
		end
		-- an end stopping just short of its own side (as roadJunctions has it for two roads)
		if not closed then
			for _, e in { -1, 1 } do
				if not ended[e] then
					local p = if e > 0 then c.pd.path[#c.pd.path] else c.pd.path[1]
					local sEnd = if e > 0 then total else 0
					local outward = flatUnit((if e > 0 then segs[#segs] else segs[1]).d) * e
					local best: any = nil
					for i, sg in segs do
						local fx, fz = sg.d.X, sg.d.Z
						local fl2 = fx * fx + fz * fz
						if fl2 > 1e-12 then
							local t = math.clamp(((p.X - sg.a.X) * fx + (p.Z - sg.a.Z) * fz) / fl2, 0, sg.len)
							local at = cum[i] + t
							if apart(at, sEnd) >= gap then
								local foot = sg.a + sg.d * t
								local dx, dz = p.X - foot.X, p.Z - foot.Z
								local dist = math.sqrt(dx * dx + dz * dz)
								if not best or dist < best.dist then
									best = { s = at, dist = dist, foot = foot, lateral = dx * sg.r.X + dz * sg.r.Z }
								end
							end
						end
					end
					if best and best.dist <= c.W / 2 + c.reach and math.abs(p.Y - best.foot.Y) <= c.reach then
						local toward = Vector3.new(best.foot.X - p.X, 0, best.foot.Z - p.Z)
						local heading = math.abs(best.lateral) <= c.W / 2
							or (toward.Magnitude > 1e-6 and outward:Dot(toward.Unit) > 0.3)
						if heading and best.s > c.W and total - best.s > c.W then
							table.insert(out, { sA = best.s, s = sEnd, kind = "T", dirIn = e })
						end
					end
				end
			end
		end
		table.sort(out, function(x: any, y: any): boolean
			return x.sA < y.sA
		end)
		return out
	end
	-- Road c from `back` studs before sA to `fwd` after it (whole pieces) as a road of its own, standing in for the pass
	-- of c that carries on where it meets itself, so that what lies along that is never found on the other pass: its
	-- distances from its own start (off = where that lies along c), its pieces c's own, rec c's under its own id `key`.
	local function windowOf(c: any, sA: number, back: number, fwd: number, key: string): any
		local sliced, off = {}, nil
		eachSegment(c.hp, sA - back, sA + fwd, function(i: number, _t0: number, _t1: number, s0: number)
			off = off or s0
			table.insert(sliced, c.pd.segs[i])
		end)
		local path = {}
		for _, sg in sliced do
			table.insert(path, sg.a)
		end
		table.insert(path, sliced[#sliced].b)
		local w = table.clone(c)
		w.pd = { path = path, closed = false, segs = sliced, turn = {} }
		w.hp = pathHelper(w.pd)
		w.off = off
		w.rec = { id = key, settings = c.rec.settings, turns = c.rec.turns, points = c.rec.points }
		return w
	end
	-- road c's junctions with itself (the pass carrying on known by key "self<k>a", the other "self<k>b"), worked out once
	local function selfAps(c: any): { any }
		local key = "\0self|" .. c.rec.id
		if cache[key] ~= nil then
			return cache[key]
		end
		local aps: { any } = {}
		cache[key] = aps
		local total = c.hp.total
		for k, sj in selfJunctions(c) do
			-- (as far either way as halfway round to where the other pass lies, at most 400 studs)
			local back, fwd
			if c.hp.closed then
				local d = (sj.s - sj.sA) % total
				fwd, back = d / 2, (total - d) / 2
			elseif sj.s > sj.sA then
				fwd, back = (sj.s - sj.sA) / 2, sj.sA
			else
				fwd, back = total - sj.sA, (sj.sA - sj.s) / 2
			end
			local w = windowOf(c, sj.sA, math.min(back, 400), math.min(fwd, 400), c.rec.id .. "~" .. k)
			local keyA, keyB = "self" .. k .. "a", "self" .. k .. "b"
			local j: any = {
				minor = c, major = w, kind = sj.kind, s = sj.s, dirIn = sj.dirIn,
				keys = { [c.rec.id] = keyB, [w.rec.id] = keyA },
				turn = { [c.rec.id] = turnsAt(c.rec, keyB), [w.rec.id] = turnsAt(c.rec, keyA) },
			}
			for _, ap in approachesOf(j) do
				table.insert(aps, ap)
			end
		end
		return aps
	end

	-- Roads stopping at road majorId side by side (one junction of three or more roads): beside each other along its
	-- edge, where their curb returns would run into one another there, those are made smaller to meet halfway; where
	-- they'd reach into one another before getting clear of its edge, each stops where their edges meet instead, a curb
	-- return rounding the corner between them (laid by the first along the major) and each filling from its end to the
	-- major's edge (see relay). Each then knows the other as a neighbor (rebuilt with it). Worked out once.
	local function adjust(majorId: string)
		local key = "\0adjust|" .. majorId
		local J = recs[majorId] and ctxOf(majorId)
		if cache[key] or not J then
			return
		end
		cache[key] = true
		local list = {}
		for otherId in recs do
			if otherId ~= majorId then
				for _, ap in pairAps(majorId, otherId) do
					if ap.major == J then
						table.insert(list, ap)
					end
				end
			end
		end
		-- Roads stopping at it at one spot (their junctions overlapping along it, as their legs merge in buildJoined: a
		-- road ending on each side, say; or so close by one another that their crosswalks across it would lie on each other,
		-- or as good as: see oneOf) share its turn lanes there: each way along it has one set, whichever of their
		-- junctions' keys it's kept under (the first by key that has one; j.hubKeys lists them, for the panel), and its
		-- bays are worked out from all their approaches together, so it widens on every side a road leaves from.
		-- (Round a roundabout: which ways on round it there are from each entry, for its Entry Arrows.)
		if J.roundabout then
			Ring.exits(J, list)
		end
		if not J.roundabout then
			local spans, order = {}, {}
			for _, ap in list do
				local sp = spans[ap.j]
				if not sp then
					sp = { j = ap.j, lo = math.huge, hi = -math.huge, from = math.huge, to = -math.huge, aps = {} }
					spans[ap.j] = sp
					table.insert(order, sp)
				end
				table.insert(sp.aps, ap)
				local function sOf(q: any): number
					local s = J.hp.project(q).s
					if J.hp.closed then
						s = ap.sJ + ((s - ap.sJ + J.hp.total / 2) % J.hp.total - J.hp.total / 2)
					end
					return s
				end
				-- (from, to: where the crosswalks across the road either side of it start, see JunctionLegs' legCorners)
				local boxed = Plan2.junctionPath(ap) == "Corner To Corner"
				for _, c in ap.corners do
					local s, m = sOf(c.tJ), sOf(if boxed and not (c.slip or c.between) then c.xBay or c.x else c.markJ or c.tJ)
					sp.lo, sp.hi = math.min(sp.lo, s), math.max(sp.hi, s)
					sp.from, sp.to = math.min(sp.from, m), math.max(sp.to, m)
				end
			end
			table.sort(order, function(x: any, y: any): boolean
				return x.lo < y.lo
			end)
			-- (nobody stops, or crosses, between two roads that close: all of it's one intersection, with crosswalks and stop
			-- lines at its far ends alone, whoever goes by it: what's painted, sidewalks' ramps, traffic, people and lights)
			local mode, deep = J.rec.settings.Crosswalks or DEFAULTS.Crosswalks, Street.walkDepth(J.rec.settings)
			local function walked(sp: any): boolean
				for _, ap in if mode == "Never" or J.template then {} else sp.aps do
					local m = ap.minor
					if not m.rec.culdesac and (mode == "Always" or J.sidewalk[1] or J.sidewalk[-1] or m.sidewalk[1] or m.sidewalk[-1]) then
						return true
					end
				end
				return false
			end
			local function oneOf(last: any, sp: any): boolean
				return sp.lo <= last.hi + 1 or (sp.from < last.to + 2 * deep + BETWEEN and walked(sp) and walked(last.members[#last.members]))
			end
			local hubs: { any } = {}
			for _, sp in order do
				local last = hubs[#hubs]
				if last and oneOf(last, sp) then
					table.insert(last.members, sp)
					last.hi, last.to = math.max(last.hi, sp.hi), math.max(last.to, sp.to)
				else
					table.insert(hubs, { members = { sp }, hi = sp.hi, to = sp.to })
				end
			end
			for _, hub in hubs do
				local members = hub.members
				-- (every approach there, for the marks either side of them all following the ways in's edges: see
				-- JunctionLegs' legEnd)
				local hubAps = {}
				for _, sp in members do
					table.move(sp.aps, 1, #sp.aps, #hubAps + 1, hubAps)
				end
				for _, sp in members do
					sp.j.hubAps = hubAps
				end
				local usable = #members >= 2
				for _, sp in members do
					usable = usable and sp.j.keys ~= nil and sp.j.keys[majorId] ~= nil and sp.j.withBays ~= nil
				end
				if usable then
					table.sort(members, function(x: any, y: any): boolean
						return x.j.keys[majorId] < y.j.keys[majorId]
					end)
					local keys, turns = {}, {}
					for _, sp in members do
						table.insert(keys, sp.j.keys[majorId])
					end
					for _, dir in { 1, -1 } do
						for _, sp in members do
							local t = sp.j.turn and sp.j.turn[majorId] and sp.j.turn[majorId][dir]
							if t and not turns[dir] then
								turns[dir] = t
							end
						end
					end
					local all = {}
					for _, sp in members do
						sp.j.turn = sp.j.turn or {}
						sp.j.turn[majorId] = { [1] = turns[1], [-1] = turns[-1] }
						sp.j.hubKeys = keys
						for _, ap in sp.j.plain do
							table.insert(all, ap)
						end
					end
					local bays, notes = members[1].j.majorBays(all)
					-- (laid out again with them, or where any can't take them, all without them, so they all meet the same edge)
					local again = {}
					for _, sp in members do
						again[sp] = sp.j.withBays(bays, notes)
					end
					for _, sp in members do
						if next(bays) and not next(sp.j.majorBay) then
							for _, other in members do
								again[other] = other.j.withBays({}, notes)
							end
							break
						end
					end
					for _, sp in members do
						-- (in place: the lists that hold them keep them)
						for _, old in sp.aps do
							for _, new in again[sp] do
								if new.dirIn == old.dirIn and new ~= old then
									table.clear(old)
									for k, v in new do
										old[k] = v
									end
								end
							end
						end
					end
				end
			end
		end
		-- (the curb return at an approach's corner c: as set, or as made to fit, see junctionApproaches' fitCorners; else the
		-- road's own, round enough for the sidewalk swept round it, see TemplateRoad.cornerRadius)
		local function radiusOf(ap: any, c: any): number
			return (ap.radius and ap.radius[c.sgn])
				or TemplateRoad.cornerRadius(ap.minor, ap.major, c.mSide * ap.dirIn, ap.side)
		end
		-- (whether a's and b's straight curbs across to the major's edge (where each one's edge passes it by, see
		-- Approaches' approachCorners) cross, each running on past where the other's does: their pavements reach into one
		-- another there; where they meet the major's edge at one point, with no land at all between them)
		local function flatOf(v: any): any
			return Vector3.new(v.X, 0, v.Z)
		end
		local function landOf(c: any): any
			local p = flatOf(c.c)
			local u = flatUnit(flatOf(c.meet.p) - p)
			local n = Vector3.new(-u.Z, 0, u.X)
			return if n:Dot(flatOf(c.o) - p) < 0 then -n else n
		end
		local function toSegment(p: any, a: any, b: any): number
			local ab = b - a
			local t = math.clamp((p - a):Dot(ab) / math.max(ab:Dot(ab), 1e-9), 0, 1)
			return (a + ab * t - p).Magnitude
		end
		local function crossed(a: any, b: any): boolean
			if not (a.passes and b.passes and a.meet and b.meet and a.o and b.o) then
				return false
			end
			local a0, a1, b0, b1 = flatOf(a.c), flatOf(a.meet.p), flatOf(b.c), flatOf(b.meet.p)
			if (b0 - a0):Dot(landOf(a)) > -0.05 or (a0 - b0):Dot(landOf(b)) > -0.05 then
				return false
			end
			local d1, d2 = Plan2.cross(a1 - a0, b0 - a0), Plan2.cross(a1 - a0, b1 - a0)
			local d3, d4 = Plan2.cross(b1 - b0, a0 - b0), Plan2.cross(b1 - b0, a1 - b0)
			return (d1 * d2 < 0 and d3 * d4 < 0)
				or math.min(toSegment(a0, b0, b1), toSegment(a1, b0, b1), toSegment(b0, a0, a1), toSegment(b1, a0, a1)) < 0.5
		end
		for _, side in { 1, -1 } do
			local row = {}
			for _, ap in list do
				if ap.side == side then
					table.insert(row, ap)
				end
			end
			table.sort(row, function(x: any, y: any): boolean
				return x.sJ < y.sJ
			end)
			local plans = {}
			-- (where point p lies along the major, round a loop as near approach X as it lies: its corners reach either
			-- side of the loop's start as it does, see spans above)
			local function sNear(X: any, p: any): number
				local s = J.hp.project(p).s
				if J.hp.closed and J.hp.total > 0 then
					s = X.sJ + ((s - X.sJ + J.hp.total / 2) % J.hp.total - J.hp.total / 2)
				end
				return s
			end
			-- (round a loop, its last and first too)
			for i = 1, (if J.hp.closed and #row >= 2 then #row else #row - 1) do
				local P, Q = row[i], row[i % #row + 1]
				local lap = if i == #row then J.hp.total else 0
				-- (P's corner toward Q, further along the major, and Q's toward P)
				local cP, cQ = P.corners[1], Q.corners[2]
				if cP and cQ and cP.sgn == 1 and cQ.sgn == -1 and P.minor ~= Q.minor then
					local sP, sQ = sNear(P, cP.tJ), sNear(Q, cQ.tJ) + lap
					-- (or, each one's edge passing the major's by, their straight curbs across to it crossing on the way)
					local cross = crossed(cP, cQ)
					if sP > sQ - 0.05 or cross then
						local outP, outQ = -P.dIn, -Q.dIn
						local M = Plan2.meet(cP.c, outP, cQ.c, outQ)
						local beta = math.acos(math.clamp(outP:Dot(outQ), -1, 1))
						-- (where M lies out past each one's end; or, where one's edge passes the major's by (coming in at a slant
						-- round a curving edge, a ring's say: its end moved out clear of that, see junctionApproaches), short of an
						-- end but still outside the major's edge, before that road's edge gets to it: their pavements reach into one
						-- another there all the same)
						local passing = cP.passes == true or cQ.passes == true
						local function before(c: any, out: any): boolean
							if (M - c.c):Dot(out) > -0.01 then
								return true
							end
							local pr = J.hp.project(M)
							return passing and side * pr.lateral > J.W / 2 + 0.01
								and (c.meet == nil or c.passes or (M - c.meet.p):Dot(out) > 0.01)
						end
						local ahead = M ~= nil and before(cP, outP) and before(cQ, outQ)
							and (M - cP.c).Magnitude < 4 * (P.minor.W + Q.minor.W)
						plans[P], plans[Q] = plans[P] or {}, plans[Q] or {}
						-- (not where those two meet one another right here too: that's an intersection of its own)
						local meeting = false
						for _, ap in pairAps(P.minor.rec.id, Q.minor.rec.id) do
							meeting = meeting or M == nil or flatOf(ap.e - M).Magnitude < 2 * (P.minor.W + Q.minor.W) + 30
						end
						if ahead and beta > math.rad(10) and not meeting then
							local pr = J.hp.project(M)
							local p, sg = roadPoint(J, pr.s)
							local foot = Vector3.new(p.X, 0, p.Z) + flatUnit(sg.r) * (side * J.W / 2)
							local radius = math.min(radiusOf(P, cP), radiusOf(Q, cQ))
							-- (no bigger than leaves each before its own end behind it, where that's close: see fitCorners)
							for _, X in { P, Q } do
								if not X.minor.hp.closed then
									local endPt = roadPoint(X.minor, if X.dirIn > 0 then 0 else X.minor.hp.total)
									local room = Vector3.new(endPt.X - M.X, 0, endPt.Z - M.Z):Dot(-X.dIn) - 0.25
									radius = math.min(radius, math.max(room, 0.05) * math.tan(beta / 2))
								end
							end
							local segments = math.min(TemplateRoad.shaper(P.minor, P.major).corner.segments,
								TemplateRoad.shaper(Q.minor, Q.major).corner.segments)
							plans[P][1] = {
								M = M, out = outQ, Q = foot, radius = radius, segments = segments, own = true, other = Q.minor,
								walk = Q.minor.sidewalk[cQ.mSide * Q.dirIn] == true, walkSide = cQ.mSide * Q.dirIn,
							}
							plans[Q][-1] = {
								M = M, out = outP, Q = foot, radius = radius, segments = segments, own = false, other = P.minor,
								walk = P.minor.sidewalk[cP.mSide * P.dirIn] == true, walkSide = cP.mSide * P.dirIn,
							}
						elseif not cross then
							-- (their edges part before the major's edge: only the curb returns along it, which meet halfway)
							local xP, xQ = sNear(P, cP.x), sNear(Q, cQ.x) + lap
							local need = (sP - xP) + (xQ - sQ)
							if need > 1e-3 then
								local f = math.clamp((xQ - xP - 0.1) / need, 0.02, 1)
								plans[P][1] = plans[P][1] or { radius = radiusOf(P, cP) * f }
								plans[Q][-1] = plans[Q][-1] or { radius = radiusOf(Q, cQ) * f }
							end
						end
						P.neighbors, Q.neighbors = P.neighbors or {}, Q.neighbors or {}
						P.neighbors[Q.minor.rec.id], Q.neighbors[P.minor.rec.id] = true, true
					end
				end
			end
			for ap, plan in plans do
				if next(plan) then
					ap.j.relay(ap, plan)
				end
			end
			-- (as they now lie, those still crossing that meet the major's edge at one point: open, with no curb, each one's
			-- own edge carried on to halfway between their corners, see BuildJoined)
			for i = 1, (if J.hp.closed and #row >= 2 then #row else #row - 1) do
				local P, Q = row[i], row[i % #row + 1]
				local cP, cQ = P.corners[1], Q.corners[2]
				if cP and cQ and cP.sgn == 1 and cQ.sgn == -1 and crossed(cP, cQ)
					and (flatOf(cP.meet.p) - flatOf(cQ.meet.p)).Magnitude < 0.5
				then
					local m = (flatOf(cP.c) + flatOf(cQ.c)) / 2
					cP.open, cQ.open = m, m
					if P.minor ~= Q.minor then
						P.neighbors, Q.neighbors = P.neighbors or {}, Q.neighbors or {}
						P.neighbors[Q.minor.rec.id], Q.neighbors[P.minor.rec.id] = true, true
					end
				end
			end
		end
	end

	local found: { any } = {}
	joins.missed = {}
	for other in recs do
		if other ~= id then
			Config.rest()
			for _, ap in pairAps(id, other) do
				table.insert(found, ap)
			end
			local missed = cache[(if id < other then id .. "|" .. other else other .. "|" .. id) .. "\0unjoined"] or {}
			table.move(missed, 1, #missed, #joins.missed + 1, joins.missed)
		end
	end
	joins.unjoined = #joins.missed
	local majors = {}
	for _, ap in found do
		majors[ap.major.rec.id] = true
	end
	for majorId in majors do
		adjust(majorId)
	end
	for _, ap in found do
		if ap.minor.rec.id == id then
			table.insert(joins.cuts, ap)
			joins.partners[ap.major.rec.id] = true
		else
			table.insert(joins.mouths, ap)
			joins.partners[ap.minor.rec.id] = true
		end
		for other in ap.neighbors or {} do
			if other ~= id then
				joins.partners[other] = true
			end
		end
	end
	for _, ap in if mine.join then selfAps(mine) else {} do
		table.insert(joins.cuts, ap)
		table.insert(joins.mouths, ap)
	end
	-- (in the order they lie along it, whichever order the roads are stored in: where two reach into each other, the later one's lines win)
	local function inOrder(list: { any }, at: (any) -> number, other: string)
		local place = {}
		for _, ap in list do
			place[ap] = math.round(at(ap) * 100)
		end
		table.sort(list, function(a: any, b: any): boolean
			if place[a] ~= place[b] then
				return place[a] < place[b]
			elseif a[other].rec.id ~= b[other].rec.id then
				return a[other].rec.id < b[other].rec.id
			end
			return a.dirIn < b.dirIn
		end)
	end
	inOrder(joins.cuts, function(ap: any): number
		return ap.cut
	end, "major")
	inOrder(joins.mouths, function(ap: any): number
		return ap.sJ + (tonumber(ap.major.off) or 0)
	end, "minor")
	return joins
end

return {
	roadJoins = roadJoins,
}
