--[[
	Approaches: Intersections: the approaches into a junction (junctionApproaches).
]]

local Config = require(script.Parent.Config)
local Street = require(script.Parent.Street)
local Lanes = require(script.Parent.Lanes)
local RingPaving = require(script.Parent.RingPaving)
local TemplateRoads = require(script.Parent.TemplateRoads)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local edgeLineAt = Lanes.edgeLineAt
local shoulderSpan = Lanes.shoulderSpan
local Ring = RingPaving.Ring
local TemplateRoad = TemplateRoads.TemplateRoad
local flatUnit = RoadContext.flatUnit
local roadPoint = RoadContext.roadPoint
local surfaceHeight = RoadContext.surfaceHeight
local Plan2 = PlanGeometry.Plan2

-- how far off the road's own line its run straight into a junction may lie, at the most, as a share of the road's width
local STRAY = 0.4
-- where two roads' middle lines meet at Min Intersection Angle or more, a bend may still make a side of it flatter: it's laid out all the same,
-- swung in (see junctionApproaches' swing) to SWUNG at least, where there's room, and never flatter than FLAT_SIDE (their sines); how far off the
-- road's own line that may take it, as STRAY
local FLAT_SIDE, SWUNG = math.sin(math.rad(12)), math.sin(math.rad(18))
local SWUNG_STRAY = 0.7

-- The ways junction j's minor road comes in: an X has two (going forward along the minor, dirIn = 1, and back), a T
-- one. Each { j, minor, major, dirIn, side (of the major it comes in on), cut (distance along the minor where its
-- centerline meets that edge), e (where it ends, at the major's surface), along (the plan direction its end lies
-- along), dIn (the minor's plan direction going in), sinA, sJ (distance along the major), corners (see corners below),
-- mouth (plan triangles filling from its end to the major's edge) }; shallow ones left out (see FLAT_SIDE), and those a bend right by the
-- junction leaves no room for (see strays).
-- Where the major road curves, its edge isn't straight across the mouth: the minor's end lies along the chord between
-- where its edges meet the major's, moved out until it clears that edge, and `mouth` fills the rest up to the edge; the
-- curb returns meet the edge where it actually runs, and each corner's pavement follows it out to there.
local function junctionApproaches(j: any): { any }
	local m, J = j.minor, j.major
	local cross2, lineMeet, triangulate = Plan2.cross, Plan2.meet, Plan2.triangulate
	-- (as the road that shapes this junction has them, not the panel: see TemplateRoad.shaper)
	local shaped, joiner = TemplateRoad.shaper(m, J).corner, TemplateRoad.shaper(m, J, true)
	local joinSin, curbCap = joiner.joinSin, joiner.corner.cap
	local ahead = J.W / 2 / joinSin + J.reach + 2
	-- (where their middle lines meet, and what at, its sine: see FLAT_SIDE)
	local p0 = roadPoint(m, j.s)
	local pr0 = J.hp.project(p0)
	local function wayAt(ctx: any, s: number): any
		-- (at one of its points: between the pieces either side)
		local way = Vector3.zero
		for _, d in { -0.5, 0.5 } do
			local _, sg = roadPoint(ctx, if ctx.hp.closed then (s + d) % ctx.hp.total else s + d)
			way += flatUnit(sg.d)
		end
		return flatUnit(way)
	end
	j.at, j.sinA, j.leastSin = p0, math.abs(wayAt(m, j.s):Cross(wayAt(J, pr0.s)).Y), joinSin
	local steep = j.sinA >= joinSin - 1e-9 and not J.roundabout
	-- Whether road ctx bends by more than `limit` (radians) at one of its points between s0 and s1 (either way round, and
	-- on round a loop); or, with `out`, too sharply there for what widens out to that far from its centerline (turn lanes
	-- added, see majorBays) to go on round it: the bend's mitre across it reaching further along than 0.45 of the piece
	-- either side (see buildGenerated's flarePieces).
	local function sharpBetween(ctx: any, s0: number, s1: number, limit: number, out: number?): boolean
		local lo, hi = math.min(s0, s1), math.max(s0, s1)
		local total, cum = ctx.hp.total, ctx.hp.cum
		local segs = ctx.pd.segs
		for v, phi in ctx.pd.turn do
			local sharp = math.abs(phi) > limit
			if not sharp and out and math.abs(phi) > 1e-4 then
				local before, after = segs[if v > 1 then v - 1 else #segs], segs[v]
				sharp = before ~= nil and after ~= nil
					and out * math.tan(math.abs(phi) / 2) > 0.45 * math.min(before.len, after.len)
			end
			if sharp then
				local s = cum[v]
				if s then
					for _, k in (if ctx.hp.closed then { -1, 0, 1 } else { 0 }) do
						if s + k * total > lo and s + k * total < hi then
							return true
						end
					end
				end
			end
		end
		return false
	end
	local function lateral(s: number): number
		return J.hp.project((roadPoint(m, s))).lateral
	end
	local function flat(v: any): any
		return Vector3.new(v.X, 0, v.Z)
	end
	local function edgeNear(side: number, s: number, reach: number): { any }?
		if J.roundabout then
			-- (round a small ring: no point of it twice, on two laps)
			reach = math.min(reach, J.hp.total / 2 - 0.5)
		end
		return Plan2.edge(J, side, s - reach, s + reach)
	end
	-- where line o + dir t meets polyline edge nearest o ({ p, s }), or nil
	local function crossEdge(edge: { any }, o: any, dir: any): any
		local best, bestT = nil, math.huge
		for i = 1, #edge - 1 do
			local a, ab = edge[i].p, edge[i + 1].p - edge[i].p
			local den = cross2(dir, ab)
			if math.abs(den) > 1e-9 then
				local t = cross2(a - o, ab) / den
				local u = cross2(a - o, dir) / den
				if u >= -1e-6 and u <= 1 + 1e-6 and math.abs(t) < math.abs(bestT) then
					bestT = t
					best = { p = o + dir * t, s = edge[i].s + (edge[i + 1].s - edge[i].s) * math.clamp(u, 0, 1) }
				end
			end
		end
		return best
	end
	-- the point of polyline edge nearest q ({ p, s, d = its direction there })
	local function nearEdge(edge: { any }, q: any): any
		local best = nil
		for i = 1, #edge - 1 do
			local a, ab = edge[i].p, edge[i + 1].p - edge[i].p
			local len2 = ab:Dot(ab)
			if len2 > 1e-9 then
				local u = math.clamp((q - a):Dot(ab) / len2, 0, 1)
				local f = a + ab * u
				local dist = (q - f).Magnitude
				if not best or dist < best.dist then
					best = { p = f, d = ab.Unit, s = edge[i].s + (edge[i + 1].s - edge[i].s) * u, dist = dist }
				end
			end
		end
		return best
	end
	-- The curb return from tM = x + dirM t to tJ = x + dirJ t round corner x (beta: the angle between dirM and dirJ):
	-- its centre and plan points round it, `segments` pieces.
	local function roundOff(x: any, dirM: any, dirJ: any, t: number, beta: number, segments: number): (any, { any })
		local rho = t * math.tan(beta / 2)
		local o = x + (dirM + dirJ).Unit * (rho / math.sin(beta / 2))
		local tM, tJ = x + dirM * t, x + dirJ * t
		local a0 = math.atan2(tM.Z - o.Z, tM.X - o.X)
		local a1 = math.atan2(tJ.Z - o.Z, tJ.X - o.X)
		-- the short way round (the curb return bulges toward the corner)
		local sweep = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
		local arc = {}
		for k = 0, segments do
			local ang = a0 + sweep * k / segments
			table.insert(arc, Vector3.new(o.X + math.cos(ang) * rho, 0, o.Z + math.sin(ang) * rho))
		end
		return o, arc
	end
	-- The corners where the minor road's edges meet the major's at approach ap: { c (plan point where the minor's edge
	-- reaches the line its end lies along), meet (where it reaches the major's edge), mSide (1: right of the minor going
	-- in), dirM / dirJ (along each road's edge, away from the junction), t (the curb return's tangent length: tM, tJ =
	-- where it leaves each edge), o (its centre), arc (plan points round it from tM to tJ), fill (plan triangles of the
	-- pavement inside it) }, one road's Corner Radius and Corner Segments shaping them (see shaper). ap.bay (optional) = { [mSide] =
	-- studs } that side of the minor widens by into an added turn bay. Round a curving major road (ap.edge) the return
	-- meets its edge where that runs, the corner it rounds off moved to where the line the edge runs along there meets the
	-- minor's. ap.jBay (optional) = { [sgn] = studs } the major's edge stands further out by on that side of the corner
	-- (sgn: 1 its far side along the major, -1 its near), where the major widens into an added turn bay (see majorBays): the
	-- curb return meets that edge where the minor's edge does (corner.x, corner.back studs back along it from c), the bay
	-- reaching right up to the minor's edge (its end runs along it, see buildJoined) and the pavement inside the return
	-- just that beyond the widened edge. ap.radius (optional) = { [sgn] = studs } a smaller curb return that side (see
	-- relay); sgn: 1 the corner further along the major, -1 the one nearer its start.
	local function approachCorners(ap: any): { any }
		local right = Vector3.new(-ap.dIn.Z, 0, ap.dIn.X)
		local corners: { any } = {}
		for _, sgn in { 1, -1 } do
			local mSide = if ap.along:Dot(right) * sgn > 0 then 1 else -1
			local half = (m.W / 2 + (if ap.bay then ap.bay[mSide] or 0 else 0)) / ap.sinA
			local c = flat(ap.e) + ap.along * (sgn * half)
			local dirM = -ap.dIn
			local radius = (ap.radius and ap.radius[sgn]) or TemplateRoad.cornerRadius(m, J, mSide * ap.dirIn, ap.side)
			-- (a slip lane round this corner: a curb return wide enough for a lane round an island, see Plan2.slipIsland;
			-- the junction's marks laid out as round the corner it would have without one, plain; none where no island would
			-- take the crosswalks, see fitCorners. asked: the slip lane asked for there, built or not; why: if not built, what
			-- stopped it - "bend", a road bending round into its round after the junction, or "room", no island fitting there)
			local asked = if m.layout and ((ap.slipM and mSide == 1) or ap.slipJ == sgn)
				then (if ap.slipM and mSide == 1 then "minor" else "major")
				else nil
			local slip = if asked and not (ap.noSlip and ap.noSlip[sgn]) then asked else nil
			local why = if asked and not slip then ap.noSlip[sgn] else nil
			local plain = math.min(radius, TemplateRoad.cornerRadius(m, J, mSide * ap.dirIn, ap.side))
			-- (right turn lanes added on the turning road's way in, outermost by its widened edge: they go on round the
			-- island as the slip lane, see Plan2.slipShape; or its own outermost lanes turning, Existing Lanes, from in past
			-- anything between them and its edge, an emergency lane say)
			local turnW = 0
			if slip then
				local lanes: any = if slip == "minor" then ap.bayLanes elseif ap.jBayLanes then ap.jBayLanes[sgn] else nil
				local wide = if slip == "minor" then (if ap.bay then ap.bay[mSide] or 0 else 0) elseif ap.jBay then ap.jBay[sgn] or 0 else 0
				local turner = if slip == "minor" then m else J
				local own = if slip == "minor" then ap.slipLanesM else ap.slipLanesJ
				local tSide = if slip == "minor" then mSide * ap.dirIn else ap.side
				local lay = turner.layout
				if lanes and wide > 0.05 and lay then
					-- (and what lies past the turn lanes added, by the curb: an emergency or parking lane, or a bike lane past one or
					-- a two-way one, which they go inside; not a bike lane they go past, a bike pocket, see Plan2.bikePocket)
					local pocket = turner.bike and turner.bike[tSide] == true and not (turner.bikeOut and turner.bikeOut[tSide])
						and not (turner.bikeTwoWay and turner.bikeTwoWay[tSide])
					local shoulder = (turner.shoulder and turner.shoulder[tSide] == true)
						or (turner.parking ~= nil and turner.parking[tSide] == true)
					local past = 0
					if shoulder or (turner.bike and turner.bike[tSide] == true and not pocket) then
						local _, outer = shoulderSpan(lay, tSide, true)
						past = turner.W / 2 - edgeLineAt(lay, tSide)
							- (if pocket and outer then outer + turner.lineW.Lane / 2 - edgeLineAt(lay, tSide) else 0)
					end
					turnW = (lanes.right or 0) * lay.laneW + math.max(past, 0)
				end
				if turnW <= 0.05 and own and own > 0 and lay then
					-- (out to the curb past anything between them and its edge; not a bike lane moving in past them, see
					-- buildJoined: they're by the curb there)
					local past = if slip == "minor" and ap.slipSwapM then 0 else turner.W / 2 - edgeLineAt(lay, tSide)
					turnW = own * lay.laneW + past
				end
			end
			-- (a slip lane's curb return no bigger than keeps both roads out of its round - the island, the slip lane and the
			-- corner's land past its curb: a road bending back round into the corner after the junction would run its
			-- pavement through them. fits(r): whether a return of radius r does, near enough - either road's centreline from
			-- the junction out staying at least 0.6 of its radius plus half the road's width from its centre (straight on
			-- along both edges, the whole radius), the corner as without bays; capR: the biggest that does, see fitCorners)
			local capR: number? = nil
			local beta0 = math.acos(math.clamp(dirM:Dot(ap.along * sgn), -1, 1))
			local function fits(r: number): boolean
				local tan2 = math.tan(beta0 / 2)
				local rho = math.min(r / tan2, curbCap * r) * tan2
				local bis = dirM + ap.along * sgn
				if bis.Magnitude < 1e-6 then
					return true
				end
				local o = c + bis.Unit * (rho / math.sin(beta0 / 2))
				local reach = 3 * rho + 2 * (m.W + J.W)
				local function clear(R: any, s0: number, dir: number): boolean
					local d = 0
					while d <= reach do
						local s = s0 + dir * d
						if not R.hp.closed and (s < 0 or s > R.hp.total) then
							break
						end
						if (flat((roadPoint(R, s))) - o).Magnitude - R.W / 2 < 0.6 * rho then
							return false
						end
						d += 4
					end
					return true
				end
				return clear(m, ap.cut, -ap.dirIn) and clear(J, ap.sJ + sgn * half, sgn)
			end
			if asked and beta0 > 0.05 and beta0 < math.pi - 0.05 then
				local hi = 4 * math.max(radius, 4.5 * m.layout.laneW, (if asked == "minor" then ap.slipRadiusM else ap.slipRadiusJ) or 0)
				if not fits(hi) then
					local lo = 0
					for _ = 1, 12 do
						local mid = (lo + hi) / 2
						if fits(mid) then
							lo = mid
						else
							hi = mid
						end
					end
					capR = lo
				end
			end
			-- (a slip lane asked for made smaller to fit, or none built: for the panel's note, and so the turn lanes are laid
			-- as with none, see the end; approachCorners runs again as the approach is laid out, so the last pass to decide
			-- has the say - a fresh decision forgets an earlier pass's note, one built after all a note it wasn't)
			local function noteShort(dropped: boolean)
				ap.slipShort = ap.slipShort or {}
				ap.slipShort[sgn] = { dropped = dropped, kind = asked, why = if dropped then why else nil }
			end
			if slip and not (ap.radius and ap.radius[sgn]) then
				if ap.slipShort then
					ap.slipShort[sgn] = nil
				end
				-- (its Slip Lane Radius where set, else twice the corner's and at least 4.5 lanes wide; bigger round a corner
				-- wider than a right angle, as its island needs, see Plan2.slipRadius - where none would fit, no slip lane;
				-- smaller to keep the roads out of its round, capR, down to the least that leaves its island room, else none)
				local want = if slip == "minor" then ap.slipRadiusM else ap.slipRadiusJ
				local turner = if slip == "minor" then m else J
				local laneW = if turner.layout then turner.layout.laneW else m.layout.laneW
				local fit = Plan2.slipRadius(if want and want > 0.05 then math.max(want, radius) else math.max(2 * radius, 4.5 * m.layout.laneW),
					beta0, turnW, laneW, not (want and want > 0.05))
				why = if fit then nil else "room"
				if fit and capR and fit > capR + 1e-6 then
					local least = if capR > 0.5 then Plan2.slipRadius(capR, beta0, turnW, laneW, false) else nil
					fit = if least and least <= capR + 1e-6 then least else nil
					if fit then
						noteShort(false)
					else
						why = "bend"
					end
				end
				if fit then
					radius = fit
				else
					slip = nil
				end
			elseif slip and capR and radius > capR + 1e-6 then
				slip, why = nil, "bend"
			end
			if asked and not slip then
				noteShort(true)
			elseif slip and ap.slipShort and ap.slipShort[sgn] and ap.slipShort[sgn].dropped then
				ap.slipShort[sgn] = nil
			end
			local x, dirJ, t, beta = c, ap.along * sgn, 0, 0
			local back = 0
			local wJ = if ap.jBay then ap.jBay[sgn] or 0 else 0
			-- (the major's edge, as far along as this corner's curb return can reach: ap.edge reaches past a plain one's, see
			-- layOut, but a slip lane's, far wider, can run on past that - round a curving major, the return then fitted to a
			-- straight line on from its end instead)
			local edge: any = ap.edge
			if edge and #edge >= 2 then
				local lo, hi = edge[1].s, edge[#edge].s
				local far = ap.sJ + sgn * (half + 2 * wJ + curbCap * radius + 12)
				if (far < lo or far > hi) and (not J.hp.closed or math.max(hi, far) - math.min(lo, far) < J.hp.total - 1) then
					edge = Plan2.edge(J, ap.side, math.min(lo, far), math.max(hi, far)) or edge
				end
			end
			-- (that edge, widened: round a curving major, where it runs)
			local wEdge: { any }?, xBay: any = nil, nil
			if wJ > 0.05 then
				local lean = math.abs(Vector3.new(-ap.along.Z, 0, ap.along.X):Dot(dirM))
				if lean > 0.05 then
					back = wJ / lean
					x = c + dirM * back
				end
				if edge and #edge >= 2 then
					wEdge = Plan2.edge({ hp = J.hp, pd = J.pd, W = J.W + 2 * wJ }, ap.side, edge[1].s, edge[#edge].s)
					local hit = if wEdge then crossEdge(wEdge, c, dirM) else nil
					local on = if hit then nearEdge(wEdge :: any, hit.p) else nil
					if hit and on and (hit.p - c):Dot(dirM) > 0 then
						x, back, xBay = hit.p, (hit.p - c):Dot(dirM), hit.p
						dirJ = if on.d:Dot(dirJ) < 0 then -on.d else on.d
					else
						wEdge = nil
					end
				end
			end
			local x0, dirJ0 = x, dirJ
			for pass = 1, 4 do
				beta = math.acos(math.clamp(dirM:Dot(dirJ), -1, 1))
				t = if beta > 1e-3 and beta < math.pi - 1e-3 then math.min(radius / math.tan(beta / 2), curbCap * radius) else 0
				local along = wEdge or (if back == 0 then edge else nil)
				local near = if along and pass < 4 and t > 0.05 then nearEdge(along, x + dirJ * t) else nil
				if not near then
					break
				end
				local way = if near.d:Dot(dirJ) < 0 then -near.d else near.d
				local hit = lineMeet(c, dirM, near.p, way)
				-- (a slip lane's wide return round a widened edge curving away: the line that edge runs along where the return
				-- leaves it can meet the minor's edge short of where the widened edge does, xBay, even back in the major road)
				if not hit or (hit - c).Magnitude > half + radius + back or (wEdge and not slip and (hit - c):Dot(dirM) <= 0) then
					break
				end
				x, dirJ = hit, way
				if wEdge then
					back = (x - c):Dot(dirM)
				end
			end
			-- (round a ring, whose sides turn a way each: where that didn't settle on its edge, and a cul-de-sac's always, the return
			-- worked out to touch both the minor's edge and the circle they stand for; then to the very side it ends on, clear of that
			-- one's corners - up to a third tighter or wider where it takes that)
			local ring = J.roundabout
			if ring and edge and back == 0 and not wEdge and not slip and t > 0.05 then
				local on = nearEdge(edge, x + dirJ * t)
				if J.rec.culdesac or not on or on.dist >= math.clamp(0.15 * t, 0.25, 1) then
					local center = flat(ring.center)
					local out = Vector3.new(-dirM.Z, 0, dirM.X)
					out = if out:Dot(c - flat(ap.e)) < 0 then -out else out
					local round = (ring.radius + ring.radius * math.cos(math.pi / math.max(#J.pd.segs, 3))) / 2
					-- (h: how far off the ring's middle the minor's edge runs)
					local h = (c - center):Dot(out)
					local function touching(r: number): (any, any, number, number)
						local off = (round + r) ^ 2 - (h + r) ^ 2
						if off <= 0 then
							return nil, nil, 0, 0
						end
						local tM = center + out * h + dirM * math.sqrt(off)
						local o = tM + out * r
						local turned = math.acos(math.clamp(flatUnit(tM - o):Dot(flatUnit(center - o)), -1, 1))
						local long = r * math.tan(turned / 2)
						local meets = tM - dirM * long
						local way = flatUnit(center + flatUnit(o - center) * round - meets)
						if turned < 0.02 or turned > math.pi - 0.05 or long > curbCap * r or way.Magnitude < 0.5 then
							return nil, nil, 0, 0
						end
						return meets, way, long, math.pi - turned
					end
					local x1, dir1, t1, beta1 = touching(radius)
					if x1 then
						x, dirJ, t, beta = x1, dir1, t1, beta1
						for k = 0, 24 do
							local r = radius * (1 + 0.03 * ((k + 1) // 2) * (if k % 2 == 1 then -1 else 1))
							local x2, dir2, t2 = touching(r)
							local side = if x2 then nearEdge(edge, x2 + dir2 * t2) else nil
							local along = if side then (if side.d:Dot(dir2) < 0 then -side.d else side.d) else nil
							local at = if along then lineMeet(c, dirM, side.p, along) else nil
							local b = if along then math.acos(math.clamp(dirM:Dot(along), -1, 1)) else 0
							if at and b > 0.05 and b < math.pi - 0.02 then
								local far = r / math.tan(b / 2)
								local ends = at + along * far
								local clear = nearEdge(edge, ends).dist < 0.01
								-- (far enough from them for what runs along that side to have a piece of its own there)
								local room = math.min(2, 0.34 * 2 * math.pi * round / #J.pd.segs)
								for _, q in edge do
									clear = clear and (q.p - ends).Magnitude > room
								end
								if clear then
									x, dirJ, t, beta, radius = at, along, far, b, r
									break
								end
							end
						end
					end
				end
			end
			local corner: any = {
				c = c, x = x, mSide = mSide, sgn = sgn, dirM = dirM, dirJ = dirJ, t = t, tM = x + dirM * t, tJ = x + dirJ * t,
				back = back, meet = if ap.edge then crossEdge(ap.edge, c, ap.dIn) else nil, xBay = xBay, wide = wEdge,
				radius = radius,
				slip = slip, slipCap = if slip then capR else nil,
				island = if slip == "minor" then ap.slipIslandM elseif slip then ap.slipIslandJ else nil,
			}
			-- (its edge passing the major's by - coming in at a slant round a curving edge, a ring's say, with no road beside it
			-- to meet, see roadJoins' adjust: passes - its curb runs straight from where that edge stops, at its end, to the point
			-- of the major's edge furthest out that side (meet, standing in for where the edge would reach it: every lane
			-- coming in that does reach that edge reaches it short of there), the mouth paving up to that, see mouthOf; no
			-- shorter than the sidewalk round it can turn along)
			local q: any = nil
			if ap.edge and not corner.meet and not slip and back == 0 and edge then
				local out = Vector3.new(-ap.dIn.Z, 0, ap.dIn.X) * mSide
				local most = -math.huge
				for _, v in edge do
					local lat = (v.p - c):Dot(out)
					if lat > most then
						most, q = lat, v
					end
				end
				q = if q then nearEdge(edge, q.p) else nil
			end
			if q then
				local dJ = if q.d:Dot(ap.along * sgn) < 0 then -q.d else q.d
				local gap = (q.p - c).Magnitude
				if gap < 2 then
					q = nearEdge(edge, q.p + dJ * math.sqrt(4 - gap * gap)) or q
					dJ = if q.d:Dot(ap.along * sgn) < 0 then -q.d else q.d
				end
				local run = flatUnit(q.p - c)
				local side = Vector3.new(-run.Z, 0, run.X)
				side = if side:Dot(flat(ap.e) - c) > 0 then -side else side
				corner.x, corner.t, corner.tM, corner.tJ, corner.dirJ = c, 0, c, q.p, dJ
				corner.meet, corner.passes = { p = q.p, s = q.s }, true
				corner.arc, corner.o, corner.fill = { c, q.p }, (c + q.p) / 2 + side * 4, {}
				t = 0
			end
			if slip then
				-- (where a plain curb return would leave each edge: the marks are laid out from there, see buildJoined; where
				-- this one was fitted back past where the minor's edge meets the widened one, from there, as a plain one is)
				local mx, mJ, mBeta = x, dirJ, beta
				if xBay and back <= 0 then
					mx, mJ, mBeta = x0, dirJ0, math.acos(math.clamp(dirM:Dot(dirJ0), -1, 1))
				end
				local tPlain = if mBeta > 1e-3 and mBeta < math.pi - 1e-3 then math.min(plain / math.tan(mBeta / 2), curbCap * plain) else 0
				corner.markM, corner.markJ = mx + dirM * math.min(tPlain, t), mx + mJ * math.min(tPlain, t)
				corner.turnW = turnW
				-- (at a crossroads, the other side's corner on this leg, which the crosswalk across the major road there lies
				-- past too, see legReach)
				corner.legReach = j.legReach and j.legReach[ap.dirIn] and j.legReach[ap.dirIn][sgn]
			end
			if t > 0.05 then
				-- (a slip lane's wide one in more pieces, about one every 8 studs of curb)
				local segments = if slip then math.max(shaped.segments, math.ceil(radius * (math.pi - beta) / 8)) else shaped.segments
				local o, arc = roundOff(x, dirM, dirJ, t, beta, segments)
				-- (ending right on the major's edge, or the widened one: where that bends right by the return, the fit to it
				-- can settle a little off it)
				local onEdge = if wEdge then nearEdge(wEdge, corner.tJ) elseif edge and back == 0 then nearEdge(edge, corner.tJ) else nil
				if onEdge and onEdge.dist < math.clamp(0.15 * t, 0.25, 1) then
					corner.tJ = onEdge.p
					arc[#arc] = onEdge.p
				end
				corner.o, corner.arc = o, arc
				-- (a slip lane's laid out with a run of its own where the crosswalk across the slip lane lands, for the side
				-- road's Crosswalk Width: its corner ramp there, see Plan2.slipWalkRun, emitCorner)
				if slip then
					local depth = tonumber(m.rec.settings.CrosswalkWidth) or DEFAULTS.CrosswalkWidth
					local run = Plan2.slipWalkRun(ap, corner, depth)
					if run then
						arc = run.arc
						corner.arc, corner.walkRun, corner.walkAngle, corner.walkDepth = arc, run.k, run.angle, depth
					end
				end
				-- its pavement: from where the minor's edge meets the major's, along that out to the curb return, round it and
				-- back along the minor's edge (by c, where its end starts)
				local poly = {}
				local meet = corner.meet
				if back > 0 or xBay then
					-- (from where the minor's edge meets the widened one, along that to where the return leaves it)
					table.insert(poly, xBay or x)
					local from = if wEdge and onEdge then nearEdge(wEdge, xBay or x) else nil
					if from then
						local between = {}
						for _, q in (wEdge :: any) do
							if (q.s - from.s) * (q.s - onEdge.s) < 0 then
								table.insert(between, q)
							end
						end
						table.sort(between, function(u: any, v: any): boolean
							return math.abs(u.s - from.s) < math.abs(v.s - from.s)
						end)
						for _, q in between do
							table.insert(poly, q.p)
						end
					end
				elseif meet and onEdge then
					table.insert(poly, meet.p)
					local between = {}
					for _, q in edge do
						if (q.s - meet.s) * (q.s - onEdge.s) < 0 then
							table.insert(between, q)
						end
					end
					table.sort(between, function(u: any, v: any): boolean
						return math.abs(u.s - meet.s) < math.abs(v.s - meet.s)
					end)
					for _, q in between do
						table.insert(poly, q.p)
					end
				end
				for k = #arc, 1, -1 do
					table.insert(poly, arc[k])
				end
				-- (by c only where that's short of where the return leaves the minor's edge: c further out, at an end moved
				-- out clear of a curving edge, the mouth fills to it, see mouthOf, and going on out to c and back would fold)
				if back == 0 and (c - x):Dot(dirM) < t - 1e-3 then
					table.insert(poly, c)
				end
				corner.fill = triangulate(poly)
			end
			table.insert(corners, corner)
		end
		return corners
	end
	-- Approach a's curb returns no bigger than fit where either road ends close by: each leaving the minor's edge short of
	-- that road's end behind the junction, and the major's edge short of that road's own ends (a.radius, see
	-- approachCorners; a stub of the minor shorter than the straight run its end would want is laid straight, see
	-- stretchPath).
	local function fitCorners(a: any)
		local mm, JJ = a.minor, a.major
		-- A slip lane's island takes the minor road's crosswalk (see Plan2.islandCross), which lies past every other corner's
		-- curb return (as round the plain corner each stands for, see buildJoined): round a corner wider than a right angle
		-- the other's reaches further back than the island does - its curb return bigger (up to 4 times), till the island's
		-- side along the minor reaches half a stud past the crosswalk's far side.
		local mset: any = (mm.rec and mm.rec.settings) or {}
		local mode = mset.Crosswalks or DEFAULTS.Crosswalks
		if not JJ.roundabout and (mode == "Always" or (mode ~= "Never"
			and (mm.sidewalk[1] or mm.sidewalk[-1] or JJ.sidewalk[1] or JJ.sidewalk[-1]) == true))
		then
			local depth = Street.walkDepth(mset)
			local e0, up = flat(a.e), -a.dIn
			for _ = 1, 16 do
				local grown = false
				for _, c in a.corners do
					local shape = if c.slip and not c.between then Plan2.slipShape(a, c) else nil
					if shape then
						local need = -math.huge
						for _, o in a.corners do
							if o ~= c and not o.between then
								need = math.max(need, (flat(o.markM or o.tM) - e0):Dot(up))
							end
						end
						local short = need + depth + 0.5 - (flat(shape.mEnd.p) - e0):Dot(up)
						a.slipBase = a.slipBase or {}
						a.slipBase[c.sgn] = a.slipBase[c.sgn] or c.radius
						local r = c.radius + math.max(short, 0.05 * c.radius)
						-- (no bigger than keeps it to the roads' straight runs, see approachCorners' capR)
						if short > 0.05 and r <= 4 * a.slipBase[c.sgn] and r <= (c.slipCap or math.huge) then
							a.radius = a.radius or {}
							a.radius[c.sgn] = r
							grown = true
						end
					end
				end
				if not grown then
					break
				end
				a.corners = approachCorners(a)
			end
		end
		-- And at a crossroads the major road's crosswalk on its leg, past the other side's corner there too (see legReach):
		-- landing on the island with room for its ramp, its curb return bigger as for the minor's (up to 4 times); else no
		-- slip lane there.
		local wantJ, widthJ = Plan2.majorCrosswalk(a)
		if wantJ and j.legReach and j.legReach[a.dirIn] then
			for _ = 1, 24 do
				local grown = false
				for _, c in a.corners do
					if c.slip and c.legReach and not c.between and Plan2.slipShape(a, c) then
						local u, _, _, fit = Plan2.islandCross(a, c, widthJ)
						if not (u and fit) then
							a.slipBase = a.slipBase or {}
							a.slipBase[c.sgn] = a.slipBase[c.sgn] or c.radius
							local r = c.radius * 1.08
							if r <= 4 * a.slipBase[c.sgn] and r <= (c.slipCap or math.huge) then
								a.radius = a.radius or {}
								a.radius[c.sgn] = r
							else
								-- (why: see approachCorners - a road bending round into it stopping it growing, or no more room)
								a.noSlip = a.noSlip or {}
								a.noSlip[c.sgn] = if r <= 4 * a.slipBase[c.sgn] then "bend" else "room"
							end
							grown = true
						end
					end
				end
				if not grown then
					break
				end
				a.corners = approachCorners(a)
			end
		end
		local mEnd = if mm.hp.closed then nil else roadPoint(mm, if a.dirIn > 0 then 0 else mm.hp.total)
		-- (a road ending so soon past the major's edge that its end, square across, would lie inside the major road on
		-- one side - short of the corner there, its edge folding back - or short of where the sidewalks round a corner
		-- meet, see Plan2.walkBack: its last piece built on out past its end until it clears both by a stud, a.stubEnd,
		-- see stretchPath; its curb returns fitted to that)
		a.stubEnd = nil
		local joinedM = if mm.hp.closed then {} else mm.pd.joined or {}
		if mEnd and not (if a.dirIn > 0 then joinedM.start else joinedM.finish) then
			local out = flat(mEnd) - flat(a.e)
			local L = out.Magnitude
			if L > 1e-3 then
				local d = out / L
				local r = Vector3.new(-d.Z, 0, d.X)
				local need = mm.W / 2 * math.abs(a.along:Dot(d)) / math.max(math.abs(a.along:Dot(r)), a.leastSin) + 1
				for _, c in a.corners do
					local back = if c.between then nil else Plan2.walkBack(a, c)
					if back then
						need = math.max(need, (back - flat(a.e)):Dot(d) + 1)
					end
				end
				if L < need then
					a.stubEnd = Vector3.new(a.e.X, mEnd.Y, a.e.Z) + d * need
					mEnd = a.stubEnd
				end
			end
		end
		local segsJ = JJ.pd.segs
		local first, last = segsJ[1], segsJ[#segsJ]
		-- (a stretch standing in for a road where it meets itself runs on past its ends: see roadJoins)
		local openJ = not JJ.hp.closed and JJ.off == nil
		for _ = 1, 3 do
			local shrunk = false
			for _, c in a.corners do
				if c.t > 0.05 and not c.between then
					local over = 0
					if mEnd then
						over = math.max(over, (flat(mEnd) - flat(c.tM)):Dot(a.dIn) + 0.25)
					end
					if openJ then
						local q = flat(c.tJ)
						over = math.max(over, (flat(first.a) - q):Dot(flatUnit(first.d)) + 0.25,
							(q - flat(last.b)):Dot(flatUnit(last.d)) + 0.25)
					end
					if over > 1e-3 then
						local radius = (a.radius and a.radius[c.sgn]) or c.radius or shaped.radius
						a.radius = a.radius or {}
						a.radius[c.sgn] = radius * math.clamp((c.t - over) / c.t, 0.02, 1)
						shrunk = true
					end
				end
			end
			if not shrunk then
				return
			end
			a.corners = approachCorners(a)
		end
	end
	-- how far along the major plan point p lies, near approach ap
	local function sOf(ap: any, p: any): number
		local s = J.hp.project(p).s
		if J.hp.closed then
			s = ap.sJ + ((s - ap.sJ + J.hp.total / 2) % J.hp.total - J.hp.total / 2)
		end
		return s
	end
	-- Where the major widens into a bay at approach ap's corner c (see majorBays), the bay ends along the minor's edge,
	-- from the major's own edge (c.meet) to the widened one (c.xBay, on c.wide), laid by how far along the major those two
	-- lie. By a bend of the major's that doesn't say where they are: all that lies past its outside, between where the
	-- pieces either side of it end square, lies just as far along as the bend itself; on its inside they can lie on a piece
	-- each. Where the bay would stop short of the minor's edge so, it begins square across the major clear of the bend
	-- instead (c.bayFrom: the point of its centerline there), and the mouth fills up to that: this, plan triangles.
	local function bayMouth(ap: any, c: any): { any }
		if c.between or not (c.meet and c.xBay) then
			return {}
		end
		local away, wide = c.sgn, c.wide
		local ends: { any } = {
			{ p = c.meet.p, edge = ap.edge, l = J.W / 2, s = sOf(ap, c.meet.p) },
			{ p = c.xBay, edge = wide, l = J.W / 2 + ap.jBay[c.sgn], s = sOf(ap, c.xBay) },
		}
		local far = if away > 0 then math.max(ends[1].s, ends[2].s) else math.min(ends[1].s, ends[2].s)
		-- (its slanted end is laid on the piece the middle between them lies on, the rest from the further one on: how far
		-- short of the minor's edge, or of the widened one)
		local short = 0
		for _, s in { (ends[1].s + ends[2].s) / 2, far } do
			local p, sg = roadPoint(J, s + away * 1e-3)
			local d, r = flatUnit(sg.d), flatUnit(sg.r)
			for i, e in ends do
				local off = flat(p) + d * (e.s - s) + r * (ap.side * e.l) - e.p
				short = math.max(short, off:Dot(d) * away, if i == 2 then -off:Dot(r) * ap.side else 0)
			end
		end
		if short < 0.05 then
			return {}
		end
		-- (clear of where each bend's two pieces meet, out to the widened edge)
		for k = 2, #wide - 1 do
			local q = wide[if away > 0 then k else #wide + 1 - k]
			local p, sg = roadPoint(J, q.s)
			local reach = math.abs((q.p - flat(p)):Dot(flatUnit(sg.d))) + 0.05
			if math.abs(q.s - far) < reach then
				far = q.s + away * reach
			end
		end
		local p, sg = roadPoint(J, far)
		local poly = {}
		for i, e in ends do
			-- (along that edge from the minor's to there, round the bends between; the widened one's back again)
			local from, line = nearEdge(e.edge, e.p).s, { e.p }
			for k = 2, #e.edge - 1 do
				local q = e.edge[if away > 0 then k else #e.edge + 1 - k]
				if (q.s - from) * (q.s - far) < 0 then
					table.insert(line, q.p)
				end
			end
			table.insert(line, flat(p) + flatUnit(sg.r) * (ap.side * e.l))
			for k = 1, #line do
				table.insert(poly, line[if i == 1 then k else #line + 1 - k])
			end
		end
		c.bayFrom = flat(p)
		return triangulate(poly)
	end
	-- Between approach ap's end and the major's edge, where that curves away from it: each piece of the edge with the end
	-- beside it (along dIn). Where its end stops short of the edge at a road stopping beside it (corner.between, see
	-- relay): everything from its end to the edge, as far along it as the foot of their meeting point. And between its
	-- edges and the bays the major widens into beside them, where those begin clear of a bend (see bayMouth). Plan triangles.
	local function mouthOf(ap: any): { any }
		local out: { any } = {}
		for _, c in ap.corners do
			for _, tri in bayMouth(ap, c) do
				table.insert(out, tri)
			end
		end
		local c1, c2 = ap.corners[1], ap.corners[2]
		if not (c1.between or c2.between) then
			if ap.edge and c1.meet and c2.meet then
				local function onEnd(q: any): any
					return lineMeet(q, ap.dIn, flat(ap.e), ap.along) or q
				end
				local chain = { c1.meet }
				for _, q in ap.edge do
					if (q.s - c1.meet.s) * (q.s - c2.meet.s) < 0 then
						table.insert(chain, q)
					end
				end
				table.insert(chain, c2.meet)
				table.sort(chain, function(u: any, v: any): boolean
					return u.s < v.s
				end)
				for i = 1, #chain - 1 do
					local a, b = chain[i].p, chain[i + 1].p
					for _, tri in triangulate({ a, b, onEnd(b), onEnd(a) }) do
						table.insert(out, tri)
					end
				end
				-- (and on to a corner whose edge passes the major's by, from where its curb meets that: see approachCorners)
				for _, c in { c1, c2 } do
					local q = c.meet.p
					local on = onEnd(q)
					if c.passes and (on - flat(c.c)).Magnitude > 0.05 then
						for _, tri in triangulate({ q, on, flat(c.c) }) do
							table.insert(out, tri)
						end
					end
				end
			end
			return out
		end
		-- (c2 nearer the major's start, c1 further along: from the edge below each, along the edge, then back along the end)
		local function foot(c: any): any
			return if c.between then c.between.Q elseif c.meet then c.meet.p else c.c
		end
		local fLo, fHi = foot(c2), foot(c1)
		local poly = { fLo }
		local nLo, nHi = if ap.edge then nearEdge(ap.edge, fLo) else nil, if ap.edge then nearEdge(ap.edge, fHi) else nil
		if nLo and nHi then
			local between = {}
			for _, q in ap.edge do
				if (q.s - nLo.s) * (q.s - nHi.s) < 0 then
					table.insert(between, q)
				end
			end
			table.sort(between, function(u: any, v: any): boolean
				return math.abs(u.s - nLo.s) < math.abs(v.s - nLo.s)
			end)
			for _, q in between do
				table.insert(poly, q.p)
			end
		end
		table.insert(poly, fHi)
		table.insert(poly, c1.c)
		table.insert(poly, c2.c)
		for _, tri in triangulate(poly) do
			table.insert(out, tri)
		end
		return out
	end
	-- Lays approach ap out again where other roads stop at the major beside it (see roadJoins): plan[sgn] (the corner
	-- that side, see approachCorners) = { radius }: a smaller curb return there, so it meets the other road's halfway along
	-- the major's edge; or { M, out, Q, radius, segments, own, other, walk }: its edge meets the other road's at M, short
	-- of the major's edge (the two would reach into one another), that one running out from it along `out`. Its end then
	-- runs from its other corner to M, a curb return of `radius` (in `segments` pieces) rounds the corner between the two
	-- (laid by this one where `own`; other = that road, walk = whether it has a sidewalk on that side: corner.between), and
	-- its mouth fills from the major's edge (Q, the foot of M on it, parts it from the other's) up to its end.
	local function relay(ap: any, plan: any)
		-- (no bigger than already made to fit, see fitCorners)
		ap.radius = ap.radius or {}
		for sgn, pl in plan do
			ap.radius[sgn] = math.min(ap.radius[sgn] or math.huge, pl.radius)
		end
		local at, meets = {}, false
		for _, c in ap.corners do
			at[c.sgn] = c.c
		end
		for sgn, pl in plan do
			if pl.M then
				at[sgn], meets = pl.M, true
			end
		end
		-- (how much further in along it its end now lies)
		local shift = 0
		if meets and at[1] and at[-1] then
			-- (round a curving major, its edge can bulge out past the line from the other corner to M, between the two: the end
			-- turned about M - the corner it shares with the road beside it - until that edge lies all on its far side, as
			-- settle moves an end out clear of it)
			local fixed = if plan[1] and plan[1].M then 1 else -1
			local other: any = nil
			for _, c in ap.corners do
				if c.sgn == -fixed then
					other = c
				end
			end
			if ap.edge and not (plan[-fixed] and plan[-fixed].M) and other then
				local M, Q = at[fixed], plan[fixed].Q
				local v = flatUnit(at[-fixed] - M)
				local nIn = Vector3.new(-v.Z, 0, v.X)
				nIn = if nIn:Dot(ap.dIn) < 0 then -nIn else nIn
				local fromQ, fromO = nearEdge(ap.edge, Q), nearEdge(ap.edge, if other.meet then other.meet.p else other.c)
				local turn = 0
				for _, q in (if v.Magnitude > 0.5 and fromQ and fromO then ap.edge else {}) do
					if (q.s - fromQ.s) * (q.s - fromO.s) < 0 then
						local w = q.p - M
						if w:Dot(v) > 1e-3 and w:Dot(nIn) < 0 then
							turn = math.max(turn, math.atan2(-w:Dot(nIn), w:Dot(v)))
						end
					end
				end
				if turn > 0 then
					at[-fixed] = M + (v * math.cos(turn) - nIn * math.sin(turn)) * (at[-fixed] - M).Magnitude
				end
			end
			local u = flatUnit(at[1] - at[-1])
			local old = flat(ap.e)
			local e2 = if u.Magnitude > 0.5 then lineMeet(old, ap.dIn, at[-1], u) else nil
			if e2 then
				ap.e = Vector3.new(e2.X, surfaceHeight(J, e2), e2.Z)
				ap.along, ap.sinA = u, math.abs(ap.dIn:Cross(u).Y)
				-- (where its centerline now meets its end, along it)
				shift = (e2 - old):Dot(ap.dIn)
				ap.cut += ap.dirIn * shift
			end
		end
		ap.corners = approachCorners(ap)
		fitCorners(ap)
		for k, c in ap.corners do
			local pl = plan[c.sgn]
			if pl and pl.M then
				local x, dirM, dirJ = pl.M, -ap.dIn, pl.out
				local beta = math.acos(math.clamp(dirM:Dot(dirJ), -1, 1))
				local t = if beta > 1e-3 and beta < math.pi - 1e-3
					then math.min(pl.radius / math.tan(beta / 2), curbCap * pl.radius)
					else 0
				local corner: any = {
					c = x, x = x, mSide = c.mSide, sgn = c.sgn, dirM = dirM, dirJ = dirJ, t = t, tM = x + dirM * t, tJ = x + dirJ * t,
					back = 0, between = pl,
				}
				if t > 0.05 then
					local o, arc = roundOff(x, dirM, dirJ, t, beta, pl.segments)
					corner.o, corner.arc = o, arc
					local poly = { x }
					for i = #arc, 1, -1 do
						table.insert(poly, arc[i])
					end
					corner.fill = triangulate(poly)
				end
				ap.corners[k] = corner
			end
		end
		-- the straight run it needs: back past the curb return reaching furthest back along it, and the junction's marks
		-- past that (see layOut in junctionApproaches; and its bays)
		local reachM = 0
		for _, c in ap.corners do
			reachM = math.max(reachM, (flat(c.tM) - flat(ap.e)):Dot(-ap.dIn))
		end
		local room = math.max(4, reachM + 2)
		ap.least = room - 1
		local set: any = m.rec.settings
		local cot = math.sqrt(math.max(1 / (ap.sinA * ap.sinA) - 1, 0))
		local cwW = Street.walkDepth(set)
		local stopW = (tonumber(set.StopLineGap) or DEFAULTS.StopLineGap) + (tonumber(set.StopLineWidth) or DEFAULTS.StopLineWidth)
		if ap.bay then
			room = math.max(room, (m.W / 2 + math.max(ap.bay[1], ap.bay[-1])) * cot + cwW + stopW + 3
				+ (if ap.bayFollow then 0 else ap.bayLength + ap.taper))
		elseif not J.roundabout then
			local mode = set.Crosswalks or DEFAULTS.Crosswalks
			local walks = mode == "Always" or (mode ~= "Never"
				and (m.sidewalk[1] or m.sidewalk[-1] or J.sidewalk[1] or J.sidewalk[-1]) == true)
			local marks = (if walks then cwW else 0) + (if (set.StopLines or DEFAULTS.StopLines) ~= "None" then stopW else 0) + 1
			room = math.max(room, math.max(m.W / 2 * cot, if walks then reachM else 0) + marks + 2)
		elseif ap.room then
			-- (into a roundabout: the run laid out for its crosswalk and arrows (see layOut), from its end as it now lies, so
			-- it still runs along dIn - the road's chord from there - and its slanted end lies on it)
			room = math.max(room, m.W / 2 * cot + 2, ap.room + shift)
		end
		ap.room = room
		ap.mouth = mouthOf(ap)
	end
	-- Turn lanes added on the major road's approaches (see roadJoins): it widens into bays before the junction as the
	-- minor does (right turns on the right of the way in, left turns in the middle: two-way, the lanes going on moving out
	-- past them, the median and the lanes coming the other way staying put; see junctionApproaches), over their length
	-- back from the junction's marks and a taper before that, its corners' curb returns meeting the widened edge (see
	-- approachCorners); turns only toward a side the minor road meets it on (where there's a road to turn into: aps, its
	-- approaches laid out without them), and where it runs level, without bending sharply, from the middle of the
	-- junction back that far (round its bends, see buildGenerated; shortened to fit, as the minor's are). Returns them
	-- ({ [dir] = { w = { [side] = studs }, length, ratio, lanes = { left, right, keep } } }, dir the way along the major
	-- traffic arrives moving, side the major's own; keep: the median stays put, else the lanes coming the other way move
	-- out for the left turns, where no road leaves on the side traffic arrives on for the widened edge to end at) and notes
	-- on each way ({ noRoad (turns toward a side left out), run, wanted, least (studs it runs level past the junction, would
	-- take, takes at the least), short (shortened), slip (see below) }). The junction's middle and its marks lie by its
	-- plain corners (where a slip lane's curb return leaves an edge, the plain one it stands for: see approachCorners); the
	-- widened edge meets each corner on a side it widens, a slip lane's where that leaves it. Where its own slip lane (round
	-- the corner it reaches first, by the widened edge) leaves no room for turn lanes asked for added, but they'd fit with a
	-- plain corner there: as its turn lanes' fit has it (see roadJoins' turnOf), "lanes" the slip lane giving way (none
	-- built there: slipDropped, why "lanes"), else ("slip", or not chosen: the panel asks, see Panel's turnConflicts) none,
	-- note.slip = { length (how long they'd be with the plain corner) }.
	local function majorBays(aps: { any }): (any, any)
		local bays, notes = {}, {}
		local turns = j.turn and j.turn[J.rec.id]
		if not turns or #aps == 0 then
			return bays, notes
		end
		local sides, lo, hi = {}, math.huge, -math.huge
		local reaches: { any } = {}
		for _, ap in aps do
			sides[ap.side] = true
			for _, c in ap.corners do
				local s = sOf(ap, c.tJ)
				local plain = if c.slip and c.markJ then sOf(ap, c.markJ) else s
				table.insert(reaches, { side = ap.side, s = s, plain = plain, c = c })
				lo, hi = math.min(lo, plain), math.max(hi, plain)
			end
		end
		if lo > hi then
			return bays, notes
		end
		local mid = (lo + hi) / 2
		local p0 = roadPoint(J, mid)
		local h0 = surfaceHeight(J, p0)
		local set: any = J.rec.settings
		local sharpest = math.rad(math.min(45, tonumber(set.MiterLimit) or DEFAULTS.MiterLimit))
		local function num(key: string): number
			return tonumber(set[key]) or DEFAULTS[key]
		end
		-- (the marks across its legs as buildJoined lays them: a crosswalk where it or a road stopping at it has a sidewalk,
		-- or as its Crosswalks have it; stop lines only with All Approaches)
		local mode = set.Crosswalks or DEFAULTS.Crosswalks
		local walks = mode == "Always" or (mode ~= "Never" and (J.sidewalk[1] or J.sidewalk[-1]) == true)
		for _, ap in aps do
			walks = walks or (mode ~= "Never" and (ap.minor.sidewalk[1] or ap.minor.sidewalk[-1]) == true)
		end
		local stops = (set.StopLines or DEFAULTS.StopLines) == "All Approaches"
		local zone = (if walks then Street.walkDepth(set) else 0) + (if stops then num("StopLineGap") + num("StopLineWidth") else 0) + 1
		for _, dir in { 1, -1 } do
			local turn = turns[dir]
			-- (its own lanes swapping with a bike lane by a slip lane, see roadJoins' laid: added here instead)
			if turn and (turn.added or turn.swap) and not (set.TwoWay == false and dir < 0) then
				-- (left turns only where a road leaves on the left to turn into, right turns where one leaves on the right)
				local left = if sides[-dir] then turn.left else 0
				local right = if sides[dir] then turn.right else 0
				local noRoad = (left < turn.left or right < turn.right) or nil
				local laneW = J.layout.laneW
				-- the bays laid out `keep` (see above): them, where there's room, and the note
				local function try(keep: boolean): (any?, any)
					local w = if keep
						then { [dir] = (left + right) * laneW, [-dir] = 0 }
						else { [dir] = right * laneW, [-dir] = left * laneW }
					local lanes = { left = left, right = right, keep = keep, bike = turn.bike, slip = turn.slip }
					local most = math.max(w[1], w[-1])
					if most <= 0.05 then
						return nil, { noRoad = noRoad }
					end
					local ratio = math.max(num("MergeTaper"), 2)
					local length = turn.length
					-- (from the middle of the junction past its corners on the way in - on a side it widens, where each
					-- one's curb return leaves its edge (further back by about as much as it widens), elsewhere the plain
					-- one's, the marks laid out from there - then the marks, the bays and their taper; and as far with a
					-- plain corner in place of its own slip lane's, own, where they were asked for added)
					local own: any = nil
					for _, e in reaches do
						if e.side == dir and e.c.sgn == -dir and e.c.slip == "major" and math.abs(e.s - e.plain) > 0.5 then
							own = e
						end
					end
					if not (turn.added and turn.slipLaid == nil) then
						own = nil
					end
					local function intoOf(plainOwn: boolean): number
						local into = 0
						for _, e in reaches do
							local s = if (w[e.side] or 0) > 0.05 and not (plainOwn and e == own) then e.s else e.plain
							into = math.max(into, if dir > 0 then mid - s else s - mid)
						end
						return into
					end
					local into = intoOf(false)
					local intoPlain = if own then intoOf(true) else into
					local wanted = zone + length + ratio * most + most + 2
					local reach = math.max(into, intoPlain) + wanted
					local limit = if J.hp.closed then reach elseif dir > 0 then mid - 0.5 else J.hp.total - 0.5 - mid
					local d = 0
					while d < math.min(reach, limit) - 1e-6 do
						local nxt = math.min(d + 2, reach, limit)
						local q = roadPoint(J, mid - dir * nxt)
						if math.abs(surfaceHeight(J, q) - h0) > 1e-4
							or sharpBetween(J, mid - dir * d, mid - dir * nxt, sharpest, J.W / 2 + most)
						then
							break
						end
						d = nxt
					end
					-- (them from `from` past the junction's middle: as asked, or shorter, to fit - the taper down to 1 stud
					-- along per stud wider, then the length down to 8 studs (or what was asked for, if less), then the taper
					-- steeper, down to half a stud along per stud wider - else none)
					local function fitFrom(from: number): (any?, any)
						local note: any = { noRoad = noRoad }
						local run = d - from
						-- (mid, back: where the junction's middle is, and how far from it the lanes' length starts, the marks passed)
						if run >= wanted - 1e-3 then
							return { w = w, length = length, ratio = ratio, lanes = lanes, mid = mid, back = from + zone }, note
						end
						local spare = run - (zone + most + 2)
						local floor = math.min(8, length)
						local r2 = math.clamp((spare - length) / most, 1, ratio)
						local l2 = math.min(length, spare - r2 * most)
						if l2 < floor - 1e-6 then
							r2 = math.clamp((spare - floor) / most, 0.5, r2)
							l2 = math.min(length, spare - r2 * most)
						end
						note.run, note.wanted, note.least = math.max(run, 0), wanted, zone + 1.5 * most + floor + 2
						-- (as far as the road goes, rather than up to a sharp bend or a climb)
						note.toEnd = not J.hp.closed and d >= limit - 1
						if l2 >= floor - 1e-6 then
							note.short = true
							return { w = w, length = l2, ratio = r2, lanes = lanes, mid = mid, back = from + zone }, note
						end
						return nil, note
					end
					local bay, note = fitFrom(into)
					if not bay and own and intoPlain < into - 0.5 then
						local plainBay, plainNote = fitFrom(intoPlain)
						if plainBay then
							if turn.fit == "lanes" then
								-- (the slip lane giving way, as chosen: a plain corner there, laid out again without it, see
								-- withBays; the right turn lanes then turning at the corner, a bike lane by the curb beside them)
								turn.slip, turn.slipDropped = nil, { why = "lanes" }
								plainBay.lanes.slip = nil
								return plainBay, plainNote
							end
							note.slip = { length = plainBay.length }
						end
					end
					return bay, note
				end
				-- (two-way, the left turns beside its middle and the lanes going on moving out past them, as the minor's do:
				-- it widens on the side traffic arrives on alone, the median staying put; but with no road leaving there for
				-- its widened edge to end at, or no room for that much on the one side, the lanes coming the other way move
				-- out for them instead - unless only its slip lane stops them, which is asked about as they'd lie at first)
				local keep = set.TwoWay ~= false and sides[dir] == true
				local bay, note = try(keep)
				if not bay and keep and left > 0 then
					local bay2, note2 = try(false)
					if bay2 or not note.slip then
						bay, note = bay2, note2
					end
				end
				bays[dir], notes[dir] = bay, note
			end
		end
		return bays, notes
	end
	-- The approaches, with the major's bays jBays (see majorBays) each side of the junction, if any.
	local function lay(jBays: any?): { any }
		local out: { any } = {}
		-- (each way in, and how flat it may lie: a flatter one only where it isn't laid out at Min Intersection Angle)
		local ways: { any } = {}
		for _, dirIn in (if j.kind == "X" then { 1, -1 } else { j.dirIn }) do
			table.insert(ways, { dirIn = dirIn, least = joinSin })
			if steep then
				table.insert(ways, { dirIn = dirIn, least = math.min(joinSin, FLAT_SIDE), swung = true })
			end
		end
		local done = {}
		for _, way in ways do
			local dirIn, least, swung = way.dirIn, way.least, way.swung
			if done[dirIn] then
				continue
			end
			local back = j.s - dirIn * ahead
			-- (the side it comes in on, right by the crossing)
			local beside = if j.kind == "X" and lateral(j.s - dirIn) < 0 then -1 else 1
			if swung and math.abs(lateral(j.s)) <= J.W / 2 then
				-- (back to where its middle first gets out past the major's edge, whatever it does further on)
				local d = 0
				repeat
					d += 2
					back = j.s - dirIn * d
				until d > J.W / least or math.abs(lateral(back)) > J.W / 2
			end
			local side = if lateral(back) >= 0 then 1 else -1
			-- (crossing it again that close by: as it comes in from there, see swung)
			if steep and j.kind == "X" and side ~= beside then
				continue
			end
			local function past(s: number): number
				return side * lateral(s) - J.W / 2
			end
			-- between a point well back (outside) and the crossing or the end (inside, or carried on until it is)
			local lo, hi = back, if j.kind == "X" or past(j.s) <= 0 then j.s else j.s + dirIn * ahead
			if past(lo) > 0 and past(hi) < 0 then
				for _ = 1, 40 do
					local mid = (lo + hi) / 2
					if past(mid) > 0 then
						lo = mid
					else
						hi = mid
					end
				end
				local cut = (lo + hi) / 2
				local p, sg = roadPoint(m, cut)
				local pr = J.hp.project(p)
				local along = flatUnit(J.pd.segs[pr.seg].d)
				local dIn = flatUnit(sg.d) * dirIn
				local sinA = math.abs(dIn:Cross(along).Y)
				-- (room for it on the major: running on past the minor's mouth both sides, or as far as the minor is wide;
				-- its curb returns made to fit, see fitCorners)
				local mouthHalf = m.W / 2 / math.max(sinA, least)
				local function clear(d: number): boolean
					return d > math.min(m.W, mouthHalf + 0.5)
				end
				local roomy = J.hp.closed or (clear(pr.s) and clear(J.hp.total - pr.s))
				if (swung or sinA >= least) and roomy then
					local ap: any = {
						j = j, minor = m, major = J, dirIn = dirIn, side = side, cut = cut, leastSin = least, swung = swung,
						e = Vector3.new(p.X, surfaceHeight(J, p), p.Z), along = along, dIn = dIn, sinA = sinA, sJ = pr.s,
					}
					-- (the major's bays on this side: before the junction, toward its corner nearer its start, and after it)
					if jBays then
						local function on(dir: number): number
							local b = jBays[dir]
							return if b then b.w[side] or 0 else 0
						end
						ap.jBay = { [-1] = on(1), [1] = on(-1) }
						-- (and its lanes there: { left, right, keep }, see majorBays)
						ap.jBayLanes = { [-1] = jBays[1] and jBays[1].lanes, [1] = jBays[-1] and jBays[-1].lanes }
					end
					-- turn lanes added on this approach (see roadJoins): the minor widens into a bay each side by them (right
					-- turns on the right of the way in), over their length before its stop line and a taper before that
					local turn = j.turn and j.turn[m.rec.id] and j.turn[m.rec.id][dirIn]
					if turn and turn.added and not (m.rec.settings.TwoWay == false and dirIn < 0) then
						local w = m.layout.laneW
						-- (on a two-way road the left turns lie beside its middle, the lanes going on moving out past them: it
						-- widens on the right of the way in alone, its median and the lanes coming the other way staying put, so
						-- they line up across the junction; a one-way road widens on its left for them)
						local keep = m.rec.settings.TwoWay ~= false
						ap.bay = if keep then { [1] = (turn.right + turn.left) * w, [-1] = 0 } else { [1] = turn.right * w, [-1] = turn.left * w }
						-- (and its bike lane design and slip lane there, for whether a bike lane stays beside the lanes going on,
						-- past the turn lanes: see Plan2.bikePocket)
						ap.bayLanes = { left = turn.left, right = turn.right, keep = keep, bike = turn.bike, slip = turn.slip }
						-- (bayLength: how far they run at full width; bayRatio: their taper, studs along per stud wider)
						ap.bayLength = turn.length
						ap.bayRatio = math.max(tonumber(m.rec.settings.MergeTaper) or DEFAULTS.MergeTaper, 2)
						ap.taper = ap.bayRatio * math.max(ap.bay[1], ap.bay[-1])
						ap.bayArrows = turn.arrows
					end
					-- slip lanes (see Plan2.slipIsland): round the minor's right corner for its own traffic turning right, and
					-- round the corner the major's traffic reaches first where it turns right into the minor (sgn: see
					-- approachCorners); each with its curb return's radius (0: automatic), its island's kind and, where the
					-- road's own lanes turn (Existing Lanes), how many go on round the island
					if turn and turn.slip and not (m.rec.settings.TwoWay == false and dirIn < 0) then
						ap.slipM, ap.slipRadiusM, ap.slipIslandM = true, turn.slipRadius, turn.island
						-- (no more of its own lanes than are left beside those turning left, see turnSpans)
						local nM = math.max(math.floor(tonumber(m.rec.settings.LanesPerDirection) or DEFAULTS.LanesPerDirection), 1)
						ap.slipLanesM = if turn.added then nil else math.min(turn.right, math.max(nM - turn.left, 0))
						-- (past a bike lane by the curb, which moves in past them: see roadJoins' laid, buildJoined)
						ap.slipSwapM = turn.swap == true and not turn.added
					end
					local jTurns = j.turn and j.turn[J.rec.id]
					local jDir = if J.rec.settings.TwoWay == false then 1 else side
					if jTurns and jTurns[jDir] and jTurns[jDir].slip and (J.rec.settings.TwoWay ~= false or side == 1) then
						local jt = jTurns[jDir]
						local nJ = math.max(math.floor(tonumber(J.rec.settings.LanesPerDirection) or DEFAULTS.LanesPerDirection), 1)
						ap.slipJ, ap.slipRadiusJ, ap.slipIslandJ = -jDir, jt.slipRadius, jt.island
						ap.slipLanesJ = if jt.added or jt.swap then nil else math.min(jt.right, math.max(nJ - jt.left, 0))
					end
					local widest = m.W / 2
					-- The line the minor's end lies along: the chord between where its edges (along dIn through p) meet the
					-- major's edge, moved out from the major until all of that edge between them lies on the far side.
					local base = flat(p)
					local function settle()
						local edge = ap.edge
						if not edge then
							return
						end
						local rightIn = Vector3.new(-ap.dIn.Z, 0, ap.dIn.X)
						local meets = {}
						for _, mSide in { 1, -1 } do
							local w = m.W / 2 + (if ap.bay then ap.bay[mSide] or 0 else 0)
							meets[mSide] = crossEdge(edge, base + rightIn * (mSide * w), ap.dIn)
						end
						if not (meets[1] and meets[-1]) then
							return
						end
						local u = flatUnit(meets[1].p - meets[-1].p)
						if u.Magnitude < 0.5 then
							return
						end
						u = if u:Dot(along) < 0 then -u else u
						local toward = Vector3.new(-u.Z, 0, u.X)
						toward = if toward:Dot(ap.dIn) > 0 then -toward else toward
						local s0, s1 = math.min(meets[1].s, meets[-1].s), math.max(meets[1].s, meets[-1].s)
						local h = 0
						for _, q in edge do
							if q.s > s0 and q.s < s1 then
								h = math.max(h, (q.p - meets[-1].p):Dot(toward))
							end
						end
						local e2 = lineMeet(base, ap.dIn, meets[-1].p + toward * h, u)
						if not e2 or (e2 - base).Magnitude > widest then
							return
						end
						ap.e = Vector3.new(e2.X, surfaceHeight(J, e2), e2.Z)
						ap.along, ap.sinA = u, math.abs(ap.dIn:Cross(u).Y)
					end
					-- Swung in: its run, `long` studs at least, from the road's own line straight on toward where their middle lines meet, or
					-- where that's flatter than SWUNG, to the major's edge nearer by. ap.room = how far back along the road that starts, base =
					-- where it meets that edge. Returns whether there's such a run: the road clear of the major there, its sidewalks too (or the
					-- whole of it, straight to its own free end, where that comes first: a stub, see stretchPath).
					local function swing(long: number): boolean
						local to = flat(p0)
						local clear = m.W / 2 + (if m.sidewalk[1] or m.sidewalk[-1] then TemplateRoad.walkWidth(m, 1) else 0)
							+ (if J.sidewalk[side] then TemplateRoad.walkWidth(J, side) else 0) + 1
						local joined = if m.hp.closed then {} else m.pd.joined or {}
						local own = if m.hp.closed then math.huge elseif dirIn > 0 then cut else m.hp.total - cut
						local free = not (m.hp.closed or (if dirIn > 0 then joined.start else joined.finish))
						local most = math.min(4 * m.W + 60, own)
						local d = math.min(4, most)
						while true do
							local at, sg = roadPoint(m, cut - dirIn * d)
							local q = flat(at)
							local foot = J.hp.project(q)
							local stub = free and d >= own - 1e-6
							if side * foot.lateral - J.W / 2 >= (if stub then 1 else clear) then
								-- (where along the major it meets that edge: on the line to where they meet, or nearer by)
								local near, far = pr0.s, foot.s
								if J.hp.closed then
									far = near + ((far - near + J.hp.total / 2) % J.hp.total - J.hp.total / 2)
								end
								local way, beside = flatUnit(to - q), flat(foot.foot) - q
								local function onEdge(s: number): (any, number)
									local o, sgJ = roadPoint(J, s)
									local e = flat(o) + flatUnit(sgJ.r) * (side * J.W / 2)
									return e, math.abs(flatUnit(e - q):Cross(flatUnit(sgJ.d)).Y)
								end
								for _ = 1, 24 do
									local mid = (near + far) / 2
									local e, sin = onEdge(mid)
									if sin < SWUNG or cross2(way, e - q) * cross2(way, beside) < 0 then
										near = mid
									else
										far = mid
									end
								end
								local e = onEdge(far)
								local run = e - q
								-- (and past the bend where it leaves the road's own line, where that's sharp: see layOut)
								local turn = math.acos(math.clamp(flatUnit(run):Dot(flatUnit(sg.d) * dirIn), -1, 1))
								if stub or run.Magnitude >= long + (if turn > math.rad(20) then m.W / 2 * math.tan(turn / 2) else 0) then
									ap.room, base = if stub then math.max(long, d) else d, e
									ap.sJ = if J.hp.closed then far % J.hp.total else far
									return true
								end
							end
							if d >= most then
								return false
							end
							d = math.min(d + 2, most)
						end
						return false
					end
					-- The points the minor road is laid on through from the junction out past its run straight in, `from` back
					-- along it (see stretchPath): the junction's end, the run's end, then the road's own points past it (none
					-- within `clear` of the run's end; skipping, with turn lanes going on round its bends: none so near that what
					-- reaches `out` from its centerline couldn't widen round the bend there, as its bayClear leaves out - on to its
					-- own free end, `beyond`, where that's the first point it can go on to), and its own end (free, or joined to
					-- another road's: what's laid along it stops there either way).
					local function runPoints(from: number, out: number, skipping: boolean): { any }
						local total, cum = m.hp.total, m.hp.cum
						local e0 = flat(ap.e)
						local runEnd = flat((roadPoint(m, cut - dirIn * from)))
						local clear = math.clamp(m.W / 4, 1e-3, 6)
						local list: { any } = {}
						local found: { any } = {}
						for v, q in m.pd.path do
							local d = (cut - cum[v]) * dirIn
							if m.hp.closed then
								d %= total
							end
							if d > from + clear and (m.hp.closed or d < (if dirIn > 0 then cut else total - cut) - 1e-3) then
								table.insert(found, { d = d, p = flat(q) })
							end
						end
						table.sort(found, function(a, b)
							return a.d < b.d
						end)
						for _, f in found do
							table.insert(list, f.p)
						end
						local joined = if m.hp.closed then {} else m.pd.joined or {}
						local last = if m.hp.closed then nil else flat((roadPoint(m, if dirIn > 0 then 0 else total)))
						local beyond = if last and not (if dirIn > 0 then joined.start else joined.finish) then last else nil
						local function gentle(a: any, b: any, c: any?): boolean
							if not c then
								return true
							end
							local u, w = b - a, c - b
							if u.Magnitude < 1e-3 or w.Magnitude < 1e-3 then
								return true
							end
							local phi = math.acos(math.clamp(u.Unit:Dot(w.Unit), -1, 1))
							return out * math.tan(phi / 2) <= 0.4 * math.min(u.Magnitude, w.Magnitude)
						end
						local skip, k = 0, 1
						while skipping do
							local q = list[k] or beyond
							-- (out of points, none it could go straight on to: none left out)
							if not q then
								skip = 0
								break
							end
							if gentle(e0, runEnd, q) and (q == beyond or gentle(runEnd, q, list[k + 1] or beyond)) then
								break
							end
							if q == beyond or (q - runEnd).Magnitude > (ap.bayNeed or 0) + out then
								skip = 0
								break
							end
							skip += 1
							k += 1
						end
						local pts = { e0, runEnd }
						for i = 1 + skip, #list do
							table.insert(pts, list[i])
						end
						if last then
							table.insert(pts, last)
						end
						return pts
					end
					-- (where its run starts, no further than the road's own end: a stub to it is laid straight to it, see stretchPath)
					local function runStart(): any
						local sRun = cut - dirIn * ap.room
						if not m.hp.closed then
							sRun = math.clamp(sRun, 0, m.hp.total)
						end
						return flat((roadPoint(m, sRun)))
					end
					-- (laid out again without the bays where they don't fit: afresh, its corners' curb returns as they'd be with
					-- none tried, see fitCorners)
					local function layOut()
						ap.e, ap.along, ap.dIn, ap.sinA = Vector3.new(p.X, surfaceHeight(J, p), p.Z), along, dIn, sinA
						ap.radius, ap.noSlip, ap.slipBase = nil, nil, nil
						widest = m.W / 2 + (if ap.bay then math.max(ap.bay[1], ap.bay[-1]) else 0)
						if swung then
							if not swing(0) then
								ap.sinA = 0
								return
							end
							local _, sgJ = roadPoint(J, ap.sJ)
							ap.e, ap.along = Vector3.new(base.X, surfaceHeight(J, base), base.Z), flatUnit(sgJ.d)
							ap.dIn = flatUnit(base - runStart())
							ap.sinA = math.abs(ap.dIn:Cross(ap.along).Y)
						end
						ap.edge = edgeNear(side, ap.sJ, widest / least + curbCap * shaped.radius * 2 + 12)
						settle()
						ap.corners = approachCorners(ap)
						fitCorners(ap)
						-- The minor road runs straight into the junction over its last ap.room (see stretchPath): back past the
						-- corner furthest along it (at a slant, its edge meets the major's a way back), that corner's curb
						-- return and the junction's marks past it. The run lies along the chord from where it leaves the road's
						-- own curve, so the corners are laid out along that (over again till the room they need settles: round a
						-- bend near the junction, the run turned toward it lays its corners further back, which takes more room).
						for _ = 1, 12 do
							local t = 0
							for _, c in ap.corners do
								t = math.max(t, c.t + c.back)
							end
							local cot = math.sqrt(math.max(1 / (ap.sinA * ap.sinA) - 1, 0))
							ap.room = math.max(m.W / 2 * cot + t + 2, 4)
							-- (the junction's marks on it too, square across from past its slanted end, and a crosswalk past
							-- both corners' curb returns, see buildJoined, so none lies round a bend in it; with bays, they and
							-- their taper on it past those, bayNeed, or round the road's own bends, ap.bayFollow, the run
							-- straight just past the marks)
							local mset: any = m.rec.settings
							local mode = mset.Crosswalks or DEFAULTS.Crosswalks
							local walks = not J.rec.culdesac and (mode == "Always" or (mode ~= "Never"
								and (m.sidewalk[1] or m.sidewalk[-1] or J.sidewalk[1] or J.sidewalk[-1]) == true))
							local stops = (mset.StopLines or DEFAULTS.StopLines) ~= "None"
							local marks = (if walks then Street.walkDepth(mset) else 0)
								+ (if stops
									then (tonumber(mset.StopLineGap) or DEFAULTS.StopLineGap)
										+ (tonumber(mset.StopLineWidth) or DEFAULTS.StopLineWidth)
									else 0)
								+ 1
							local back = widest * cot
							if walks and not J.roundabout then
								for _, c in ap.corners do
									back = math.max(back, (c.c - flat(ap.e)):Dot(-ap.dIn) + c.back + c.t - 1)
								end
								-- (following the major's edge - Follow Intersection, or Corner To Corner round a slip lane's
								-- island, see buildJoined: a line along that edge past every corner's curb return, so reaching
								-- further back across the road by as much as that edge runs across it at a slant)
								local path = Plan2.junctionPath(ap)
								local slipped = false
								for _, c in ap.corners do
									slipped = slipped or c.slip ~= nil
								end
								local u = -ap.dIn
								local r = Vector3.new(-u.Z, 0, u.X)
								local across = ap.along:Dot(r)
								if (path == "Follow Intersection" or (path == "Corner To Corner" and slipped)) and math.abs(across) >= 0.25 then
									local k = ap.along:Dot(u) / across
									local e0 = flat(ap.e)
									local d0, lo, hi = -math.huge, math.huge, -math.huge
									for _, c in ap.corners do
										local q = flat(c.markM or c.tM) - e0
										local l = q:Dot(r)
										d0 = math.max(d0, q:Dot(u) - k * l)
										lo, hi = math.min(lo, l), math.max(hi, l)
									end
									if d0 > -math.huge then
										back = math.max(back, d0 + math.max(k * lo, k * hi))
									end
								end
							end
							if not J.roundabout then
								ap.room = math.max(ap.room, back + marks + 2)
								-- (and on past a sharp bend just beyond, where the inside of the road, folding back from it by
								-- half its width times the tangent of half its turn, would reach the marks: the corner cut, the
								-- run on past it; and on from there while its own end bends as sharply, see stretchPath. Turn lanes
								-- added on the inside of a bend widen it there - their lines, round it, reaching as much further -
								-- (however gently it bends: the way in heading h1, then h2; returns how far, and whether turn lanes
								-- lie on the inside)
								local need, path, cum = back + marks, m.pd.path, m.hp.cum
								local function fold(h1: any, h2: any): (number, boolean)
									local theta = math.acos(math.clamp(h1.Unit:Dot(h2.Unit), -1, 1))
									local tan = math.tan(math.min(theta, 2.6) / 2)
									local inside = if h1.X * h2.Z - h1.Z * h2.X > 0 then 1 else -1
									local bay = if ap.bay then ap.bay[inside] or 0 else 0
									if bay > 0.05 then
										return (m.W / 2 + bay) * tan, true
									end
									return if theta > math.rad(20) then m.W / 2 * tan else 0, false
								end
								for v = 2, (if m.hp.closed then 0 else #path - 1) do
									local d = (cut - cum[v]) * dirIn
									if d > ap.room - 1e-6 and d < ap.room + 2 * m.W then
										local u, w = flat(path[v] - path[v - 1]), flat(path[v + 1] - path[v])
										if u.Magnitude > 1e-6 and w.Magnitude > 1e-6
											and d - (if dirIn > 0 then fold(u, w) else fold(-w, -u)) < need
										then
											ap.room = math.max(ap.room, d + 1)
										end
									end
								end
								local endS = cut - dirIn * ap.room
								if m.hp.closed or (endS > 1 and endS < m.hp.total - 1) then
									local at = flat((roadPoint(m, endS)))
									local run = at - base
									local _, sg = roadPoint(m, endS - dirIn * 0.5)
									local on = flat(sg.d) * -dirIn
									if run.Magnitude > 1e-6 and on.Magnitude > 1e-6 then
										local reach, bays = fold(-on, -run)
										if bays then
											-- (with turn lanes on the inside: the bend as the road is laid on past the run, see
											-- runPoints, and as far along the run itself, from its end - shorter than along the road
											-- round its curve)
											local nxt = runPoints(ap.room, widest, ap.bayFollow == true)[3]
											if nxt and (at - nxt).Magnitude > 1e-6 then
												reach = math.max(reach, (fold(at - nxt, -run)))
											end
											ap.room += math.max(need + reach - (at - flat(ap.e)).Magnitude, 0)
										else
											ap.room = math.max(ap.room, need + reach)
										end
									end
								end
							end
							-- (into a roundabout with Entry Arrows: one in each lane its traffic comes in by, see buildJoined)
							local arrowsIn = J.roundabout ~= nil and J.rec.settings.EntryArrows == true and not m.template
								and not (mset.TwoWay == false and dirIn < 0)
							if ap.bay then
								if J.roundabout then
									-- (into a roundabout: its yield line, the bays at full width on past its crosswalk and turn
									-- arrows, see Ring.entryMarks: ap.bayFloor, the length they need for that)
									local em = Ring.entryMarks(m.rec.settings, J.rec.settings, m.layout.laneW, walks,
										ap.bayArrows or arrowsIn, cot)
									marks = em.zone + 1
									ap.bayFloor = em.reach + 1 - em.zone
									ap.bayLength = math.max(ap.bayLength, ap.bayFloor)
								end
								ap.bayNeed = back + marks + ap.bayLength + ap.taper + 2
								ap.room = math.max(ap.room, if ap.bayFollow then back + marks + 2 else ap.bayNeed)
							end
							if J.roundabout and not J.rec.culdesac then
								-- (into a roundabout: on past its crosswalk, set back from the ring, and its arrows)
								ap.room = math.max(ap.room, widest * cot + (tonumber(J.rec.settings.CrosswalkSetback)
									or DEFAULTS.CrosswalkSetback) + Street.walkDepth(m.rec.settings) + 2)
								if arrowsIn then
									local em = Ring.entryMarks(m.rec.settings, J.rec.settings, m.layout.laneW, walks, true, cot)
									ap.room = math.max(ap.room, widest * cot + em.reach + 2)
								end
							end
							if swung then
								if not swing(ap.room) then
									ap.sinA = 0
									return
								end
								ap.edge = edgeNear(side, ap.sJ, widest / least + curbCap * shaped.radius * 2 + 12)
							end
							local chord = flatUnit(base - runStart())
							if chord.Magnitude < 0.5 or chord:Dot(ap.dIn) > 1 - 1e-7 then
								break
							end
							ap.dIn, ap.sinA = chord, math.abs(chord:Cross(ap.along).Y)
							settle()
							ap.corners = approachCorners(ap)
							fitCorners(ap)
						end
					end
					-- Whether that run lies too far off the road's own line. (Where the road turns right by the junction a longer run
					-- comes in at more of a slant, which takes a longer one still: it never settles, and would cut straight across
					-- the bend, all of a loop's far side even.)
					local function strays(): boolean
						local room = if m.hp.closed then ap.room else math.min(ap.room, if dirIn > 0 then cut else m.hp.total - cut)
						local far = flat((roadPoint(m, cut - dirIn * room)))
						local way = flatUnit(base - far)
						local across = Vector3.new(-way.Z, 0, way.X)
						local n = math.clamp(math.ceil(room / 4), 4, 60)
						for k = 1, n - 1 do
							if math.abs((flat((roadPoint(m, cut - dirIn * room * k / n))) - far):Dot(across)) > (if swung then SWUNG_STRAY else STRAY) * m.W then
								return true
							end
						end
						return false
					end
					-- How far from the junction (up to `most`) what widens the road out to `out` from its centerline, turn lanes
					-- added round its bends (ap.bayFollow), can go on past a straight run `from` long, as they'll be laid (see
					-- stretchPath and its bayClear, buildGenerated's flarePieces): the run along the chord to the road's own point
					-- that far out, then the road's own points past it (none within `clear` of the run's end, nor so near it
					-- that they couldn't widen round the bend there, see runPoints), each bend's mitre across them reaching no
					-- further along than 0.45 of the piece either side. The bend at the run's end is the sharper the more the
					-- road curves along the run: too sharp, and they'd be squeezed into the run.
					local function followFar(from: number, out: number, most: number): number
						local pts = runPoints(from, out, true)
						local reach = (pts[2] - pts[1]).Magnitude
						local own = reach
						for i = 2, #pts - 1 do
							if reach >= most then
								break
							end
							local u, w = pts[i] - pts[i - 1], pts[i + 1] - pts[i]
							local len = w.Magnitude
							if len > 1e-6 and u.Magnitude > 1e-6 then
								local phi = math.acos(math.clamp(u.Unit:Dot(w.Unit), -1, 1))
								if phi > 1e-4 then
									if phi > math.rad(45) or out * math.tan(phi / 2) > 0.45 * math.min(own, len) then
										break
									end
									own = len
								else
									own += len
								end
							end
							reach += len
						end
						return math.min(reach, most)
					end
					-- (how far back from the junction, up to `most`, the road runs level without bending sharply: past `from`,
					-- where the run straight in ends, nor too sharply for the bays to widen on round, see sharpBetween, and
					-- followFar past the bend at the run's end)
					local function followRun(most: number, from: number?): number
						local sharpest = math.rad(math.min(45, tonumber(m.rec.settings.MiterLimit) or DEFAULTS.MiterLimit))
						local out = m.W / 2 + (if ap.bay then math.max(ap.bay[1], ap.bay[-1]) else 0)
						local d = 0
						while d < most - 1e-6 do
							local nxt = math.min(d + 2, most)
							local q = roadPoint(m, cut - dirIn * nxt)
							if math.abs(surfaceHeight(m, q) - ap.e.Y) > 1e-4 or sharpBetween(m, cut - dirIn * d, cut - dirIn * nxt, sharpest)
								or (from ~= nil and nxt > from
									and sharpBetween(m, cut - dirIn * math.max(d, from), cut - dirIn * nxt, sharpest, out))
							then
								break
							end
							d = nxt
						end
						if from ~= nil and ap.bay and d > from then
							d = math.min(d, math.max(followFar(from, out, most), from))
						end
						return d
					end
					-- (a road's own free end before the junction, not one joined to another road's: the bays' taper ending short
					-- of it, by as far as what lies past its edge line reaches - their sidewalk's or shoulder's corner where the
					-- taper ends would run on past the end)
					local joinedM = if m.hp.closed then {} else m.pd.joined or {}
					local endClear = 0
					if not (m.hp.closed or (if dirIn > 0 then joinedM.start else joinedM.finish)) then
						for _, sd in { 1, -1 } do
							endClear = math.max(endClear, m.W / 2 - edgeLineAt(m.layout, sd)
								+ (if m.sidewalk[sd] then TemplateRoad.walkWidth(m, sd) else 0) + 1)
						end
					end
					-- Bays need the run in straight (or, round its bends, the road level and not bending sharply where they
					-- lie) and on the road, and both roads level where they meet (the minor's end piece then stays a box in
					-- their plane, see roadSurface): else the turn lanes are the lanes it has.
					local function bayFits(): boolean
						local reach = if ap.bayFollow then ap.bayNeed else ap.room
						local from = cut - dirIn * reach
						if not m.hp.closed and (from < 0.5 + (if dirIn > 0 then endClear else 0)
							or from > m.hp.total - 0.5 - (if dirIn < 0 then endClear else 0))
						then
							return false
						end
						local h0 = ap.e.Y
						if ap.bayFollow then
							if followRun(reach, ap.room) < reach - 1e-3 then
								return false
							end
						else
							local p0 = flat((roadPoint(m, from)))
							local way = flatUnit(base - p0)
							local across = Vector3.new(-way.Z, 0, way.X)
							local n = math.max(2, math.ceil(ap.room / 4))
							for k = 0, n do
								local q = roadPoint(m, cut - dirIn * ap.room * k / n)
								if math.abs((flat(q) - p0):Dot(across)) > 0.25 or math.abs(surfaceHeight(m, q) - h0) > 1e-4 then
									return false
								end
							end
						end
						for _, c in ap.corners do
							for _, q in { c.c, c.tM, c.tJ } do
								if math.abs(surfaceHeight(J, q) - h0) > 1e-4 then
									return false
								end
							end
						end
						return true
					end
					layOut()
					if not ap.corners then
						-- (nowhere for it to run in from: see swing)
						continue
					end
					-- Shorter, to fit (after bayFits, the bays laid out as they are): see below. Returns whether they're kept.
					local function fit(): boolean
						local most = math.max(ap.bay[1], ap.bay[-1])
						local wanted = ap.bayNeed
						local fixed = ap.room - ap.bayLength - ap.taper
						local rightIn = Vector3.new(-ap.dIn.Z, 0, ap.dIn.X)
						local limit = if m.hp.closed then ap.room elseif dirIn > 0 then cut - 0.5 - endClear
							else m.hp.total - 0.5 - cut - endClear
						local run = 0
						while run < math.min(ap.room, limit) do
							local d = math.min(run + 2, limit)
							local q = roadPoint(m, cut - dirIn * d)
							if math.abs((flat(q) - base):Dot(rightIn)) > 0.25 or math.abs(surfaceHeight(m, q) - ap.e.Y) > 1e-4 then
								break
							end
							run = d
						end
						-- Where it bends before running that far straight: round its bends (see buildGenerated), straight in
						-- just past the junction's marks, the bays back along the road itself where that's level and doesn't
						-- bend sharply.
						local round = followRun(math.min(wanted, limit), fixed)
						if round > run + 1 then
							ap.bayFollow = true
							layOut()
							fixed, run = ap.bayNeed - ap.bayLength - ap.taper, round
						end
						-- Shorter, to fit: the taper down to 1 stud along per stud wider, then the length down to 8 studs (or
						-- what was asked for, if less; into a roundabout, ap.bayFloor), then the taper steeper, down to half a
						-- stud along per stud wider; else (ap.bayNote says why) its own lanes turn.
						if run < ap.bayNeed - 1e-3 or not bayFits() then
							-- (a hair short of all the run there is, so the taper doesn't start a float's width past its end)
							local spare = run - fixed - 0.05
							local least = math.max(math.min(8, ap.bayLength), ap.bayFloor or 0)
							local ratio = math.clamp((spare - ap.bayLength) / most, 1, ap.bayRatio)
							local length = math.min(ap.bayLength, spare - ratio * most)
							if length < least - 1e-6 then
								ratio = math.clamp((spare - least) / most, 0.5, ratio)
								length = math.min(ap.bayLength, spare - ratio * most)
							end
							local fits = length >= least - 1e-6
							if fits then
								ap.bayLength, ap.bayRatio, ap.taper = length, ratio, ratio * most
								layOut()
							end
							-- (where the run reaches the road's own end, the studs kept clear before it counted in: its length, as
							-- the panel says, and what they'd need of it)
							local toEnd = not m.hp.closed and run >= limit - 1
							local clear = if toEnd then endClear else 0
							local note = { run = run + clear, wanted = wanted + clear, least = fixed + least + 0.5 * most + clear, toEnd = toEnd }
							ap.bayNote = note
							if not fits or not bayFits() then
								ap.bay, ap.taper, ap.bayLength, ap.bayRatio, ap.bayFollow, ap.bayLanes = nil, nil, nil, nil, nil, nil
								layOut()
								return false
							end
						end
						return true
					end
					-- (the turn lanes as asked for, before they're fitted: to try again, see below)
					local asked0 = if ap.bay
						then { bay = ap.bay, lanes = ap.bayLanes, length = ap.bayLength, ratio = ap.bayRatio, taper = ap.taper }
						else nil
					-- them fitted (see fit), else none
					local function placeBays()
						if ap.bay and not bayFits() then
							local asked = { lanes = ap.bayLanes, length = ap.bayLength, ratio = ap.bayRatio }
							if not fit() and asked.lanes and asked.lanes.keep and asked.lanes.left > 0 then
								-- (no room for them all on the one side: the lanes coming the other way move out for the left
								-- turns instead, which takes less)
								local w = m.layout.laneW
								ap.bay = { [1] = asked.lanes.right * w, [-1] = asked.lanes.left * w }
								ap.bayLanes = { left = asked.lanes.left, right = asked.lanes.right, keep = false, bike = asked.lanes.bike,
									slip = asked.lanes.slip }
								ap.bayLength, ap.bayRatio = asked.length, asked.ratio
								ap.taper = ap.bayRatio * math.max(ap.bay[1], ap.bay[-1])
								ap.bayNote = nil
								layOut()
								if not bayFits() then
									fit()
								end
							end
						end
					end
					placeBays()
					-- (its own slip lane, round its right corner, leaving no room for the turn lanes asked for added there, where
					-- they'd fit with a plain corner instead: as their fit has it, see majorBays - "lanes" the slip lane giving
					-- way, else none, ap.bayNote.slip = { length (how long they'd be with the plain corner) })
					if asked0 and not ap.bay and ap.slipM and turn and turn.added and turn.slipLaid == nil then
						local function again(slipM: boolean?)
							ap.slipM = slipM
							ap.bay, ap.bayLength, ap.bayRatio = asked0.bay, asked0.length, asked0.ratio
							ap.bayLanes = table.clone(asked0.lanes)
							ap.bayLanes.slip = if slipM then asked0.lanes.slip else nil
							ap.taper, ap.bayNote, ap.bayFollow = asked0.taper, nil, nil
							layOut()
							placeBays()
						end
						again(nil)
						local plain = if ap.bay then ap.bayLength else nil
						if plain and turn.fit == "lanes" then
							turn.slip, turn.slipDropped = nil, { why = "lanes" }
						else
							again(true)
							if plain and ap.bayNote and not ap.bay then
								ap.bayNote.slip = { length = plain }
							end
						end
					end
					ap.mouth = mouthOf(ap)
					if ap.sinA >= least and not strays() then
						table.insert(out, ap)
						done[dirIn] = true
					end
				end
			end
		end
		return out
	end
	j.relay = relay
	-- At a crossroads (laid: its approaches, one each side), the crosswalk across the major road on a slip lane's leg lies
	-- past the other side's corner there (where a plain curb return there leaves the major's edge, or the plain one a slip
	-- lane's stands for) as well as on the slip lane's island: j.legReach[dirIn][sgn] = { p = that point, d = the way out
	-- along the leg }, for the island to take it there (see fitCorners, Plan2.islandCross). Whether there are any.
	local function legReach(laid: { any }): boolean
		local found = false
		for _, ap in laid do
			for _, c in ap.corners do
				for _, other in (if c.slip and not c.between then laid else {}) do
					for _, o in (if other ~= ap then other.corners else {}) do
						if o.dirJ:Dot(c.dirJ) > 0.5 then
							j.legReach = j.legReach or {}
							j.legReach[ap.dirIn] = j.legReach[ap.dirIn] or {}
							j.legReach[ap.dirIn][c.sgn] = { p = flat(o.markJ or (o.between and o.between.Q) or o.tJ), d = c.dirJ }
							found = true
						end
					end
				end
			end
		end
		return found
	end
	-- (laid out again with that, where there are any)
	local function layAll(jBays: any?): { any }
		j.legReach = nil
		local laid = lay(jBays)
		if j.kind == "X" and legReach(laid) then
			laid = lay(jBays)
		end
		return laid
	end
	local out = layAll(nil)
	local outReach = j.legReach
	-- Laid out again with the major's bays (see majorBays; notes: on each way), where they meet it on the same sides as
	-- without them (a bay with no corner at its end would end bare); else as without them.
	local function withBays(bays: any, notes: any): { any }
		j.majorBay, j.majorNote = {}, notes
		if next(bays) then
			local again = layAll(bays)
			local before, after = {}, {}
			for _, ap in out do
				before[ap.side] = true
			end
			for _, ap in again do
				after[ap.side] = true
			end
			local same = true
			for side in before do
				same = same and after[side] == true
			end
			for side in after do
				same = same and before[side] == true
			end
			if same then
				j.majorBay = bays
				return again
			end
		end
		j.legReach = outReach
		return out
	end
	-- (where roads stop at the major at one spot, their junctions overlapping, the bays are worked out from all their
	-- approaches together, see roadJoins' adjust: plain = these without them)
	j.plain, j.majorBays, j.withBays = out, majorBays, withBays
	-- (none round a roundabout: its entries yield to it)
	local result = if J.roundabout then out else withBays(majorBays(out))
	if J.roundabout then
		j.majorBay, j.majorNote = {}, {}
	end
	-- A slip lane asked for that's built smaller to fit, or not at all (see approachCorners): noted on its turn lanes
	-- (slipShrunk, slipDropped: { why }, for the panel); where none is built, they're laid out again as if none were
	-- asked for (its own lanes turning as they are, not moved or added round an island that isn't there: see roadJoins'
	-- laid).
	local again = false
	for _, ap in result do
		-- (a slip lane laid out with no room for its island after all, see Plan2.slipShape: none either)
		for _, c in ap.corners or {} do
			if c.slip and not c.between and not Plan2.slipShape(ap, c)
				and not (ap.slipShort and ap.slipShort[c.sgn] and ap.slipShort[c.sgn].dropped)
			then
				ap.slipShort = ap.slipShort or {}
				ap.slipShort[c.sgn] = { dropped = true, kind = c.slip, why = "room" }
			end
		end
		for sgn, note in ap.slipShort or {} do
			local turns = j.turn and j.turn[if note.kind == "minor" then m.rec.id else J.rec.id]
			local turn = turns and turns[if note.kind == "minor" then ap.dirIn else -sgn]
			-- (as the approach is finally laid out: its corner that side with the slip lane and its island, or without)
			local built = false
			for _, c in ap.corners or {} do
				built = built or (c.sgn == sgn and c.slip ~= nil and (c.between ~= nil or Plan2.slipShape(ap, c) ~= nil))
			end
			if turn and turn.slip and note.dropped ~= built then
				if note.dropped then
					turn.slip, turn.slipDropped = nil, { why = note.why }
					if turn.slipLaid == "added" then
						turn.added = false
					elseif turn.slipLaid == "swap" then
						turn.swap = nil
					end
					turn.slipLaid = nil
					again = true
				else
					turn.slipShrunk = {}
				end
			end
		end
	end
	if again then
		return junctionApproaches(j)
	end
	return result
end

return {
	junctionApproaches = junctionApproaches,
}
