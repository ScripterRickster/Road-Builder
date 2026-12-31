--[[
	Lanes: A Generated road's cross-section: its sidewalks, lane layout, edge and marking lines, emergency lanes, bike
	lanes (one-way or two-way, and their buffers), parking lanes (their stalls laid out) and transit and HOV lanes (one of
	a way's lanes reserved, with a line of its own to the lanes beside it).
]]

local Config = require(script.Parent.Config)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local Tuning = Config.Tuning

-- How wide each lane stays before what lies along a side that takes more than half the road is squeezed (see
-- laneLayout): about a default road's (24 studs, a lane each way, 11 each).
local MIN_LANE = 10

--------------------------------------------------------------------------------
-- Generated road
--------------------------------------------------------------------------------

-- How wide a road's lines of a kind are: "Center" (its center line or lines, a median's, a turn lane's down the middle), "Lane" (between
-- lanes going the same way, and what parts turn, transit and HOV lanes off) or "Edge" (its edge lines; a ramp's and a roundabout's, a
-- painted island's outline). That kind's own width (CenterLineWidth, ...), or with that at 0 (under a twentieth of a stud) the Line Width,
-- which every other line has (a bike lane's, a stall's). set: a road's stored settings, one built before any had widths of their own
-- too; nil: those in force.
local function lineWidth(kind: string, set: any?): number
	local from: any = set or S
	local own = tonumber(from[kind .. "LineWidth"]) or 0
	return if own >= 0.05 then own else tonumber(from.LineWidth) or DEFAULTS.LineWidth
end

-- Whether the road has a sidewalk on `side` (1 = right, -1 = left): outside its Width, on a curb.
local function sidewalkOn(side: number): boolean
	return if side > 0 then S.RightSidewalk else S.LeftSidewalk
end

-- Whether the road has a parking lane on `side` (1 = right, -1 = left).
local function parkingOn(side: number): boolean
	return if side > 0 then S.RightParking else S.LeftParking
end

-- Whether the road has an emergency lane or a parking lane on `side`: what a bike lane Next To Sidewalk lies past, at the
-- road's edge (see laneLayout).
local function curbLaneOn(side: number): boolean
	return (if side > 0 then S.RightShoulder else S.LeftShoulder) or parkingOn(side)
end

-- A parking lane's stalls as the settings lay them out (see PARKING_STYLES; set: those settings instead): angle =
-- degrees between their lines and the road (90 for Parallel, its lines square across the lane between stalls lying end
-- to end, and for Perpendicular), depth = how far across the road the lane reaches (Parallel: the Stall Width; else the
-- Stall Length's reach at that angle), pitch = how far apart along the road its lines lie (Parallel: the Stall Length;
-- else the Stall Width's span along it), lean = how much further along the road, the way its traffic goes, a line's end
-- by the curb lies than its end by the traffic (Angled: ahead, Front-In, driven into nose first; behind, Back-In,
-- reversed into).
local function stallLayout(set: any?): any
	local s: any = set or S
	local w, l = math.max(tonumber(s.StallWidth) or 9, 1), math.max(tonumber(s.StallLength) or 20, 1)
	if s.ParkingStyle == "Angled" or s.ParkingStyle == "Perpendicular" then
		local angle = if s.ParkingStyle == "Perpendicular" then 90 else math.clamp(tonumber(s.ParkingAngle) or 45, 20, 90)
		local a = math.rad(angle)
		local lean = if angle >= 90 then 0 else l * math.cos(a) * (if s.ParkingDirection == "Back-In" then -1 else 1)
		return { angle = angle, depth = l * math.sin(a), pitch = w / math.sin(a), lean = lean }
	end
	return { angle = 90, depth = w, pitch = l, lean = 0 }
end

-- Lane layout across the road, as offsets from the centerline (+ = right): edge lines at -innerL and innerR (one of them
-- past the centerline, negative, where what lies on its side takes more than half the road), lanes
-- laneW wide between them and centred on `center`; on a two-way road with a median barrier each direction's lanes
-- start `median` from the centre, where its inner line runs. bw / mbw = width of the edge barriers / the median barrier
-- in use (nil = none). On each side, outward from the edge line: the bike lane (if any), the emergency lane (if any, its
-- width clear of the barrier), the parking lane (if any, as deep as its stalls reach: see stallLayout), then the edge
-- barrier at the road edge (with a little room when there's no emergency lane), unless a sidewalk carries it outside the
-- road; or (Bike Lane Position: Next To Sidewalk, with an emergency lane or a parking lane there) the emergency lane, the
-- parking lane, a line of the bike lane's own, then the bike lane at the road edge (by the barrier, where one stands in
-- the road). A bike lane's buffer (Bike Buffer Width) lies on its side toward the traffic, or the emergency or parking
-- lane (Next To Sidewalk), a line each side of it: the edge line and the bike lane's own, or past an emergency lane the
-- bike lane's own and one between the two. spans[side] = { out (the bike lane past the emergency or parking lane), bike =
-- { inner, outer }, shoulder = { inner, outer }, parking = { inner, outer }, line = the bike lane's own line's middle
-- (past an emergency lane, or its buffer), buffer = { inner, outer } (between its lines), bufferLine = the middle of the
-- buffer's line on the emergency lane's side (past one), twoWay (Two-Way: see BikeDirection) }, unsigned (see
-- shoulderSpan). Texture markings need both sides alike, so they take the wider one. Also, from the middle of the lanes
-- (each side; nil where there's none): island = a raised median's island's half width, barrierFace = where median
-- barriers along its sides face the lanes, gap = half an open median's gap; doubled = how far inside each median line
-- its second one lies (Double Double), else 0.
local function laneLayout(bw: number?, mbw: number?): any
	-- (lw: the bike lanes' own lines')
	local lw, centerW, edgeW = S.LineWidth, lineWidth("Center"), lineWidth("Edge")
	-- (none under a twentieth of a stud)
	local buffer = if S.BikeBufferWidth >= 0.05 then S.BikeBufferWidth else 0
	local park = if S.LeftParking or S.RightParking then stallLayout().depth else 0
	local function bikeOn(side: number): boolean
		return if side > 0 then S.RightBikeLane else S.LeftBikeLane
	end
	local function shoulderOn(side: number): boolean
		return if side > 0 then S.RightShoulder else S.LeftShoulder
	end
	local function outside(side: number): boolean
		return S.BikeLanePosition == "Next To Sidewalk" and bikeOn(side) and curbLaneOn(side)
	end
	local function barrierIn(side: number): boolean
		return bw ~= nil and (if side > 0 then S.RightBarrier else S.LeftBarrier) and not sidewalkOn(side)
	end
	local function inset(side)
		local barrier = barrierIn(side)
		local shoulder = shoulderOn(side)
		local room = if shoulder
			then (if barrier then bw else 0) + S.ShoulderWidth
			elseif barrier then bw + 0.25
			else 0
		if bikeOn(side) then
			room += math.max(S.BikeLaneWidth, 0.5) + (if outside(side) then lw else 0) + (if buffer > 0 then buffer + lw else 0)
		end
		if parkingOn(side) then
			room += park
		end
		return math.max(S.EdgeInset, edgeW / 2, if room > 0 then room + edgeW / 2 else 0)
	end
	local insetL, insetR = inset(-1), inset(1)
	-- (texture markings: both sides alike, the wider one's, as they've always been laid out; but with a parking lane,
	-- which can take far more on one side, each its own, its texture drawn as the road shows it: see markingTextureKey)
	if S.MarkingStyle == "Texture" and not (S.LeftParking or S.RightParking) then
		insetL = math.max(insetL, insetR)
		insetR = insetL
	end
	-- (the lanes keep the room left between their edge lines, past the middle of the road where what lies along one side
	-- takes more than half of it, as long as that leaves them MIN_LANE studs a lane (and a median's width) - or what
	-- they'd keep anyway, each edge line held a line's width from the middle (clear of a center line there), if that's less;
	-- past that, what lies along that side is squeezed, as it is where what lies along both takes more than half)
	local innerL, innerR = S.Width / 2 - insetL, S.Width / 2 - insetR
	local held = if S.TwoWay then (centerW + edgeW) / 2 else edgeW
	if innerL < held or innerR < held then
		local heldL, heldR = math.max(innerL, held), math.max(innerR, held)
		local per = math.max(math.floor(S.LanesPerDirection), 1)
		-- (with the room a median takes: its width, a barrier down it, a doubled center line's)
		local median = 0
		if S.TwoWay then
			if S.MedianType ~= "None" then
				median = math.max(S.MedianWidth, 0)
			end
			if mbw and S.MedianBarrier and S.MedianType ~= "Turn Lane" then
				median = math.max(median, mbw + 2 * centerW + 0.5)
			end
			if S.CenterLine == "Double Double" then
				median = math.max(median, 7.5 * centerW)
			end
		end
		local need = math.min(heldL + heldR, MIN_LANE * (if S.TwoWay then 2 * per else per) + median)
		if innerL < held and innerR < held then
			innerL, innerR = heldL, heldR
		elseif innerL + innerR < need then
			if innerL < held then
				innerL = need - innerR
			else
				innerR = need - innerL
			end
		end
	end
	local spans = {}
	for _, side in { 1, -1 } do
		local out = outside(side)
		local bikeW = if bikeOn(side) then math.max(S.BikeLaneWidth, 0.5) else 0
		local parked = parkingOn(side)
		-- (just outside the edge line: one beside a bike lane or a parking lane always drawn, as theirs)
		local inner = (if side > 0 then innerR else innerL)
			+ (if S.EdgeLines or (bikeW > 0 and not out) or parked then edgeW / 2 else 0)
		local edge = S.Width / 2 - 2 * Tuning.LEVEL_STEP
		local sp: any = { out = out }
		if out then
			-- (by the edge a hair further in than an emergency lane's, a quarter level step: where it slants out with the
			-- road widening to meet another, its outer side, squarer to its slant than to the road, moves out by about as
			-- much as that lane's inset at the usual tapers; this keeps it off the road's own edge there)
			local hi = math.min(if barrierIn(side) then S.Width / 2 - (bw :: number) else edge - Tuning.LEVEL_STEP / 4, edge)
			local lo = math.max(hi - bikeW, inner + lw)
			if hi - lo >= 0.05 then
				sp.bike, sp.line = { lo, hi }, lo - lw / 2
				-- (its buffer, then a line between that and the emergency or parking lane, where there's room)
				local past = lo - lw
				if buffer > 0 and past - buffer - lw - inner >= 0.05 then
					sp.buffer, sp.bufferLine = { past - buffer, past }, past - buffer - lw / 2
					past -= buffer + lw
				end
				-- (the parking lane beside that, the emergency lane inside it)
				if parked then
					local from = math.max(past - park, inner)
					if past - from >= 0.05 then
						sp.parking = { from, past }
					end
					past = from
				end
				if shoulderOn(side) and past - inner >= 0.05 then
					sp.shoulder = { inner, past }
				end
			end
		else
			-- (its buffer just outside the edge line, then its own line past that, where the bike lane fits past them)
			local from = inner
			if bikeW > 0 and buffer > 0 and math.min(inner + buffer + lw + bikeW, edge) - (inner + buffer + lw) >= 0.05 then
				sp.buffer, sp.line = { inner, inner + buffer }, inner + buffer + lw / 2
				from = inner + buffer + lw
			end
			local hi = math.min(from + bikeW, edge)
			if bikeW > 0 and hi - from >= 0.05 then
				sp.bike = { from, hi }
			end
			-- (the parking lane by the road's edge, or by an edge barrier standing in the road; the emergency lane inside it)
			local stop = edge
			if parked then
				local top = if barrierIn(side) then math.min(S.Width / 2 - (bw :: number), edge) else edge
				local lo = math.max(top - park, from + bikeW)
				if top - lo >= 0.05 then
					sp.parking = { lo, top }
				end
				stop = lo
			end
			if shoulderOn(side) and stop - (from + bikeW) >= 0.05 then
				sp.shoulder = { from + bikeW, stop }
			end
		end
		sp.twoWay = sp.bike ~= nil and (if side > 0 then S.RightBikeDirection else S.LeftBikeDirection) == "Two-Way"
		spans[side] = sp
	end
	local half = (innerL + innerR) / 2
	-- the median (half its width, between its lines' middles), no narrower than its kind needs: lines clear of each other,
	-- an island at least a stud wide, a turn lane's two lines each side clear, an open median's gap at least a stud wide,
	-- a barrier clear of the lines (two, along its sides: Median Barrier Position Sides, as always on an open median).
	-- Double Double: each of its lines doubled, the second 1.75 line widths inside it (without a median, a narrow painted
	-- one of its own, Median Width aside)
	local median = 0
	local kind = if S.TwoWay then S.MedianType else "None"
	local barrier = mbw ~= nil and S.TwoWay and S.MedianBarrier and kind ~= "Turn Lane"
	local island, open = kind == "Raised" or kind == "Grass", kind == "Open"
	local sides = barrier and (open or S.MedianBarrierPosition ~= "Center")
	local doubled = if S.TwoWay and S.CenterLine == "Double Double" and kind ~= "Turn Lane" then 1.75 * centerW else 0
	-- (an open median's pavement reaches past its line as the road's does past its edge line)
	local verge = math.max(S.EdgeInset, centerW / 2)
	if kind ~= "None" or barrier or doubled > 0 then
		local least = centerW
		if island then
			least = centerW / 2 + 0.75
		elseif kind == "Turn Lane" then
			least = 2.75 * centerW
		elseif open then
			least = verge + 0.5
		end
		if barrier then
			local w = mbw :: number
			least = math.max(least, if sides
				then w + centerW / 2 + 0.25 + (if island then 0.25 elseif open then 0.5 + Tuning.LEVEL_STEP else 0)
				else w / 2 + centerW / 2 + 0.25 + (if island then 0.25 else 0))
		end
		least += doubled
		if doubled > 0 and not (island or open) then
			least = math.max(least, 3.75 * centerW)
		end
		median = math.max(math.min(if kind == "None" and not barrier then least else math.max(S.MedianWidth / 2, least), half - held), 0)
	end
	-- from the middle of the lanes, each side: a raised median's island edge (a hair inside its innermost lines); a median
	-- barrier's side facing the lanes, where they stand along its sides (on an island, a quarter stud in from its edge; else
	-- a quarter stud inside the lines); an open median's gap, the pavement's edge (past a barrier, a level step beyond its back)
	local inner = median - doubled - centerW / 2
	local islandHalf: number? = if island and median > 0 then inner - 0.25 else nil
	local face: number? = nil
	if sides and median > 0 then
		face = math.max(if islandHalf then islandHalf - 0.25 else inner - 0.25, mbw :: number)
	end
	local gap: number? = nil
	if open and median > 0 then
		gap = if face then face - (mbw :: number) - Tuning.LEVEL_STEP else inner + centerW / 2 - verge
		if (gap :: number) < 0.05 then
			gap = nil
		end
	end
	local lanes = if S.TwoWay then S.LanesPerDirection * 2 else S.LanesPerDirection
	local laneW = if median > 0 then (half - median) / S.LanesPerDirection else 2 * half / lanes
	return {
		innerL = innerL,
		innerR = innerR,
		center = (innerR - innerL) / 2,
		median = median,
		doubled = doubled,
		island = islandHalf,
		barrierFace = face,
		gap = gap,
		laneW = laneW,
		lanes = lanes,
		spans = spans,
	}
end

-- The edge line's offset on `side` (1 = right, -1 = left), out from the centerline toward that side (negative: past it).
local function edgeLineAt(layout: any, side: number): number
	return if side > 0 then layout.innerR else layout.innerL
end

-- How wide the line lying `at` across the road is (its offset from the centerline, + = right), on one laid out as `layout`: an edge line's
-- width, a center line's (or a median's), or a lane line's. set: as for lineWidth.
local function widthAt(layout: any, at: number, set: any?): number
	if at > layout.innerR - 1e-3 or at < 1e-3 - layout.innerL then
		return lineWidth("Edge", set)
	end
	local center = lineWidth("Center", set)
	if (set or S).TwoWay ~= false and math.abs(at - layout.center) < math.max(layout.median, 1.375 * center) + 1e-3 then
		return center
	end
	return lineWidth("Lane", set)
end

-- A Generated road's transit and HOV lanes (see TRANSIT_POSITIONS, HOV_POSITIONS) as `layout` lays them (see laneLayout):
-- { kind = "Transit" or "HOV", side, lo, hi (its sides, as offsets from the centerline, lo < hi), travel (the way its
-- traffic goes along the road: 1, or -1 back), curbside (the lane by the road's edge on that side), line = where the lane
-- line it shares with the next lane going its way lies (nil: none, the only lane going that way) }, transit lanes first.
-- On a two-way road, one of its own way's lanes on each side picked (Curbside, Outside: the one by the edge; Center,
-- Inside: the one by the middle); on a one-way road, the lane at that side's edge. A lane a transit lane takes stays its.
local function reservedLanes(layout: any): { any }
	local list: { any } = {}
	local n = math.max(math.floor(S.LanesPerDirection), 1)
	local count = if S.TwoWay then n else layout.lanes
	local laneW = layout.laneW
	local taken: { [number]: boolean } = {}
	local function add(kind: string, side: number, inside: boolean)
		local k = if S.TwoWay and inside then n else 1
		-- (which lane it is, counted from the left edge)
		local index = if side < 0 then k elseif S.TwoWay then 2 * n - k + 1 else count
		if taken[index] then
			return
		end
		taken[index] = true
		local outer = side * edgeLineAt(layout, side) - side * (k - 1) * laneW
		local inner = outer - side * laneW
		table.insert(list, {
			kind = kind, side = side, lo = math.min(inner, outer), hi = math.max(inner, outer),
			travel = if S.TwoWay then side else 1, curbside = k == 1,
			line = if count < 2 then nil elseif k == 1 then inner else outer,
		})
	end
	for _, side in { 1, -1 } do
		if (if side > 0 then S.RightTransitLane else S.LeftTransitLane) then
			add("Transit", side, S.TransitPosition == "Center")
		end
	end
	for _, side in { 1, -1 } do
		if (if side > 0 then S.RightHOVLane else S.LeftHOVLane) then
			add("HOV", side, S.HOVPosition == "Inside")
		end
	end
	return list
end

-- Every lane traffic drives in, as `layout` lays them (see laneLayout), from the left: { x (its middle, out from the centerline to the
-- right), dir (the way its traffic goes along the road: 1, or -1 back), width, kind ("Car", "Bus": a transit lane, "HOV"), index (1: next to
-- the middle of the road, or by a one-way road's passing side, counting out from there) }. hand: the side traffic keeps to (1: right, -1:
-- left; see Mirror.hand), for a layout that isn't mirrored itself.
local function laneList(layout: any, hand: number): { any }
	local n = math.max(math.floor(S.LanesPerDirection), 1)
	local list: { any } = {}
	local reserved = reservedLanes(layout)
	local function add(x: number, dir: number, index: number)
		local kind = "Car"
		for _, rl in reserved do
			if x > rl.lo and x < rl.hi then
				kind = if rl.kind == "Transit" then "Bus" else "HOV"
			end
		end
		table.insert(list, { x = x, dir = dir, width = layout.laneW, kind = kind, index = index })
	end
	if S.TwoWay then
		for k = n, 1, -1 do
			add(layout.center - layout.median - (k - 0.5) * layout.laneW, -hand, k)
		end
		for k = 1, n do
			add(layout.center + layout.median + (k - 0.5) * layout.laneW, hand, k)
		end
	else
		for k = 1, layout.lanes do
			add(-layout.innerL + (k - 0.5) * layout.laneW, 1, if hand > 0 then k else layout.lanes - k + 1)
		end
	end
	return list
end

-- How far reserved lane rl's own line (or lines) reach either side of where its lane line lies (see reservedLines): no
-- further than half its lane, less half a line (a wide buffer or barrier squeezed to fit, the lanes either side keeping
-- the rest).
local function reservedReach(rl: any): number
	local lw = lineWidth("Lane")
	local style = if rl.kind == "Transit" then S.TransitLine else S.HOVSeparation
	local reach
	if style == "Wide Solid" or style == "Wide Dashed" then
		reach = lw
	elseif style == "Solid" or style == "Dashed" then
		reach = lw / 2
	elseif style == "Double Solid" then
		reach = 1.375 * lw
	elseif style == "Barrier" then
		reach = math.max(S.BarrierWidth, 0.2) / 2 + 0.25 + lw
	else
		reach = math.max(S.HOVBufferWidth, 0.25) / 2 + lw
	end
	return math.min(reach, math.max((rl.hi - rl.lo) / 2 - lw / 2, lw / 2))
end

-- The lines drawn for reserved lane rl's own line (see reservedLanes), in place of the lane line at `off`: as Transit
-- Line / HOV Separation says (see TRANSIT_LINES, HOV_SEPARATIONS), one line (Wide: twice a lane line's width) or two solid
-- ones either side of it (Double Solid: as close as a double center line's; Buffer, Posts: HOV Buffer Width apart;
-- Barrier: clear of a concrete barrier down it, see buildGenerated). Each { offset, style, false } with width (see
-- markingLines), reserved = rl, boundary = off and extra (the second of two: one lane line, for the lines guiding traffic
-- through a junction, see buildJoined); a transit lane's by the curb also dashBefore = Transit Dash Length (dashed that far
-- before each junction, traffic turning crossing it there: see buildGenerated).
local function reservedLines(rl: any, off: number): { any }
	local lw = lineWidth("Lane")
	local style = if rl.kind == "Transit" then S.TransitLine else S.HOVSeparation
	local dash = if rl.kind == "Transit" and rl.curbside and S.TransitDashLength > 0 then S.TransitDashLength else nil
	local function line(at: number, dashed: boolean, wide: number?, extra: boolean?): any
		return {
			at, if dashed then "Dashed" else "Solid", false, width = lw * (wide or 1), reserved = rl, boundary = off, extra = extra,
			dashBefore = dash,
		}
	end
	if style == "Wide Solid" or style == "Wide Dashed" then
		return { line(off, style == "Wide Dashed", 2) }
	elseif style == "Solid" or style == "Dashed" then
		return { line(off, style == "Dashed") }
	end
	local apart = reservedReach(rl) - lw / 2
	return { line(off - apart, false), line(off + apart, false, nil, true) }
end

-- What stands along a Generated road within its edges, as `layout` lays it out (bw, mbw: its edge barriers' and its median
-- barrier's width in use, nil for none): { lo, hi (its sides, as offsets from the centerline), low (a curb, or a raised island:
-- under what drives past, not under its wheels), median (down the middle) }.
local function standing(layout: any, bw: number?, mbw: number?): { any }
	local list: { any } = {}
	local function add(at: number, half: number, low: boolean?, median: boolean?)
		table.insert(list, { lo = at - half, hi = at + half, low = low == true, median = median == true })
	end
	-- (transit and HOV lanes': on their own lines, one two of them share the first's: see reservedLanes)
	local owned: { [number]: boolean } = {}
	for _, rl in reservedLanes(layout) do
		local key = rl.line and math.round(rl.line * 1000)
		if key and not owned[key] then
			owned[key] = true
			local kind = if rl.kind == "Transit" then S.TransitSeparator else S.HOVSeparation
			local dashed = rl.kind == "Transit" and (S.TransitLine == "Dashed" or S.TransitLine == "Wide Dashed")
			if kind == "Barrier" then
				add(rl.line, math.max(S.BarrierWidth, 0.2) / 2)
			elseif (kind == "Posts" or kind == "Curbs") and not dashed then
				add(rl.line, 0.35, kind == "Curbs")
			end
		end
	end
	if layout.island then
		add(layout.center, layout.island, true, true)
	elseif layout.gap then
		add(layout.center, layout.gap, false, true)
	end
	if mbw and S.TwoWay and S.MedianBarrier and S.MedianType ~= "Turn Lane" and layout.median > 0 then
		if layout.barrierFace then
			for _, side in { 1, -1 } do
				add(layout.center + side * (layout.barrierFace - mbw / 2), mbw / 2, false, true)
			end
		else
			add(layout.center, mbw / 2, false, true)
		end
	end
	for _, side in { 1, -1 } do
		local sp = layout.spans[side]
		if sp.buffer and S.BikeBufferSeparator ~= "None" then
			add(side * (sp.buffer[1] + sp.buffer[2]) / 2, 0.4, S.BikeBufferSeparator == "Curbs")
		end
		if bw and (if side > 0 then S.RightBarrier else S.LeftBarrier) and not sidewalkOn(side) then
			add(side * (S.Width - bw) / 2, bw / 2)
		end
	end
	return list
end

-- Lines as { offset, style, isCenterColor, edgeSide }, edgeSide = 1 / -1 for the right / left edge line; a bike lane's
-- own lines (its line past an emergency lane or its buffer, its buffer's other line past an emergency lane, see
-- laneLayout, and a two-way bike lane's middle, dashed in the Center Color: centerColor) have bike = its side and no
-- edgeSide, nor isCenterColor (they're no center lines of the road's); a transit or HOV lane's own line takes the place
-- of the lane line there (see reservedLines). width: how wide each is, as its kind is (see lineWidth). Layouts are
-- mirror-symmetric across the lanes' centre. bw, mbw as for laneLayout.
local function markingLines(bw: number?, mbw: number?): (any, any)
	local lw, centerW, laneLineW, edgeW = S.LineWidth, lineWidth("Center"), lineWidth("Lane"), lineWidth("Edge")
	local layout = laneLayout(bw, mbw)
	local laneW, lanes, c = layout.laneW, layout.lanes, layout.center
	local lines = {}
	-- (a side with a bike lane or a parking lane beside it always has its edge line: theirs, white)
	local spans = layout.spans
	local function owned(side: number): boolean
		return ((if side > 0 then S.RightBikeLane else S.LeftBikeLane) and not spans[side].out) or parkingOn(side)
	end
	if S.EdgeLines or owned(1) then
		table.insert(lines, { layout.innerR, "Solid", false, 1, width = edgeW })
	end
	if S.EdgeLines or owned(-1) then
		-- (a one-way road's left edge line in the Center Color, if so set)
		table.insert(lines, {
			-layout.innerL, "Solid", not S.TwoWay and S.OneWayLeftEdge == "Center Color" and not owned(-1), -1, width = edgeW,
		})
	end
	for _, side in { 1, -1 } do
		local sp = spans[side]
		if sp.line then
			table.insert(lines, { side * sp.line, "Solid", false, bike = side, width = lw })
		end
		if sp.bufferLine then
			table.insert(lines, { side * sp.bufferLine, "Solid", false, bike = side, width = lw })
		end
		if sp.twoWay then
			table.insert(lines, { side * (sp.bike[1] + sp.bike[2]) / 2, "Dashed", false, bike = side, centerColor = true, width = lw })
		end
	end
	-- (between two lanes going the same way at `off`: a reserved lane's own line, or the lane line, if any)
	local reserved = reservedLanes(layout)
	local function laneLine(off: number)
		for _, rl in reserved do
			if rl.line and math.abs(rl.line - off) < 1e-3 then
				for _, line in reservedLines(rl, off) do
					table.insert(lines, line)
				end
				return
			end
		end
		if S.LaneLines ~= "None" then
			table.insert(lines, { off, S.LaneLines, false, width = laneLineW })
		end
	end
	if layout.median > 0 then
		if S.MedianType == "Turn Lane" then
			-- a two-way left-turn lane: each side a solid line, and inside it a dashed one
			for _, side in { 1, -1 } do
				table.insert(lines, { c + side * layout.median, "Solid", true, width = centerW })
				table.insert(lines, { c + side * (layout.median - centerW * 1.75), "Dashed", true, width = centerW })
			end
		elseif S.CenterLine ~= "None" then
			-- (Double Double: each line doubled, its second inside it)
			for _, side in { 1, -1 } do
				table.insert(lines, { c + side * layout.median, "Solid", true, width = centerW })
				if layout.doubled > 0 then
					table.insert(lines, { c + side * (layout.median - layout.doubled), "Solid", true, width = centerW })
				end
			end
		end
		for k = 1, S.LanesPerDirection - 1 do
			local off = layout.median + k * laneW
			laneLine(c + off)
			laneLine(c - off)
		end
		return lines, layout
	end
	for k = 1, lanes - 1 do
		local off = -layout.innerL + k * laneW
		if S.TwoWay and k * 2 == lanes then
			-- (two lines side by side: both solid, or one dashed, left | right as the road runs)
			local style = S.CenterLine
			if style == "Double" or style == "Double Double" then
				table.insert(lines, { off - centerW * 0.875, "Solid", true, width = centerW })
				table.insert(lines, { off + centerW * 0.875, "Solid", true, width = centerW })
			elseif style == "Solid | Dashed" or style == "Dashed | Solid" then
				local dashedRight = style == "Solid | Dashed"
				table.insert(lines, { off - centerW * 0.875, if dashedRight then "Solid" else "Dashed", true, width = centerW })
				table.insert(lines, { off + centerW * 0.875, if dashedRight then "Dashed" else "Solid", true, width = centerW })
			elseif style ~= "None" then
				table.insert(lines, { off, style, true, width = centerW })
			end
		else
			laneLine(off)
		end
	end
	return lines, layout
end

-- The emergency lane on `side` (1 = right, -1 = left) as unsigned offsets of its inner edge (just outside the edge
-- line, or past the bike lane there) and outer edge (two level steps in from the road edge, so its side doesn't lie in
-- the road's or a barrier's; an edge barrier stands on its outer part; or, the bike lane past it, its own line), or nil
-- if that side has none; bike: the bike lane's instead, Bike Lane Width out from just outside the edge line (or in from
-- the road edge, past the emergency lane). See laneLayout's spans.
local function shoulderSpan(layout: any, side: number, bike: boolean?): (number?, number?)
	local sp = layout.spans and layout.spans[side]
	local span = sp and (if bike then sp.bike else sp.shoulder)
	if not span then
		return nil
	end
	return span[1], span[2]
end

-- The parking lane on `side` (1 = right, -1 = left) as unsigned offsets of its inner edge (by the edge line, the bike
-- lane or the emergency lane) and outer edge (by the road edge or an edge barrier, or the bike lane's own line past it),
-- or nil if that side has none. See laneLayout's spans.
local function parkingSpan(layout: any, side: number): (number?, number?)
	local sp = layout.spans and layout.spans[side]
	local span = sp and sp.parking
	if not span then
		return nil
	end
	return span[1], span[2]
end

-- A two-way bike lane's arrow ahead of each bicycle in it (see buildGenerated's bikeSymbols), in the bicycle's units
-- (wheels' middles at x = -1 and 1, y up it, toward where its riders go): its shaft and the two strokes of its head.
local BIKE_ARROW = { { 0, 1.55, 0, 3 }, { -0.5, 2.5, 0, 3 }, { 0.5, 2.5, 0, 3 } }

-- The letters of a transit or HOV lane's words (see buildGenerated's laneMessages), and of those on the way up to a level
-- crossing (see CrossingGear), as road markings write them: tall and
-- narrow, read upright by the traffic coming to them. Each { w = its width (in letter widths: 0 for a stroke's alone),
-- strokes = { x0, y0, x1, y1, level } }, x across it (0 its left, 1 its right), y up it (0 its foot, 1 its top); its
-- round corners cut off. Strokes at one level never touch (the strokes meeting at a corner each at a height of its own).
local LANE_GLYPHS: { [string]: any } = {
	A = { w = 1, strokes = { { 0, 0, 0.35, 1, 3 }, { 0.35, 1, 0.65, 1, 2 }, { 0.65, 1, 1, 0, 4 }, { 0.14, 0.4, 0.86, 0.4, 2 } } },
	B = { w = 1, strokes = {
		{ 0, 0, 0, 1, 1 }, { 0, 1, 0.7, 1, 2 }, { 0, 0.52, 0.75, 0.52, 2 }, { 0, 0, 0.7, 0, 2 }, { 0.7, 1, 1, 0.9, 3 },
		{ 1, 0.9, 1, 0.62, 1 }, { 1, 0.62, 0.75, 0.52, 4 }, { 0.75, 0.52, 1, 0.42, 3 }, { 1, 0.42, 1, 0.1, 1 },
		{ 1, 0.1, 0.7, 0, 4 },
	} },
	E = { w = 1, strokes = { { 0, 0, 0, 1, 1 }, { 0, 1, 1, 1, 2 }, { 0, 0.5, 0.8, 0.5, 2 }, { 0, 0, 1, 0, 2 } } },
	H = { w = 1, strokes = { { 0, 0, 0, 1, 1 }, { 1, 0, 1, 1, 1 }, { 0, 0.5, 1, 0.5, 2 } } },
	I = { w = 0, strokes = { { 0.5, 0, 0.5, 1, 1 } } },
	L = { w = 1, strokes = { { 0, 0, 0, 1, 1 }, { 0, 0, 1, 0, 2 } } },
	N = { w = 1, strokes = { { 0, 0, 0, 1, 1 }, { 1, 0, 1, 1, 1 }, { 0, 1, 1, 0, 3 } } },
	O = { w = 1, strokes = {
		{ 0.3, 0, 0.7, 0, 2 }, { 0.7, 0, 1, 0.1, 3 }, { 1, 0.1, 1, 0.9, 1 }, { 1, 0.9, 0.7, 1, 4 }, { 0.7, 1, 0.3, 1, 2 },
		{ 0.3, 1, 0, 0.9, 3 }, { 0, 0.9, 0, 0.1, 1 }, { 0, 0.1, 0.3, 0, 4 },
	} },
	P = { w = 1, strokes = {
		{ 0, 0, 0, 1, 1 }, { 0, 1, 0.7, 1, 2 }, { 0.7, 1, 1, 0.9, 3 }, { 1, 0.9, 1, 0.62, 1 }, { 1, 0.62, 0.7, 0.52, 4 },
		{ 0, 0.52, 0.7, 0.52, 2 },
	} },
	R = { w = 1, strokes = {
		{ 0, 0, 0, 1, 1 }, { 0, 1, 0.7, 1, 2 }, { 0.7, 1, 1, 0.9, 3 }, { 1, 0.9, 1, 0.62, 1 }, { 1, 0.62, 0.7, 0.52, 4 },
		{ 0, 0.52, 0.7, 0.52, 2 }, { 0.45, 0.52, 1, 0, 3 },
	} },
	S = { w = 1, strokes = {
		{ 0.95, 1, 0.3, 1, 2 }, { 0.3, 1, 0, 0.9, 3 }, { 0, 0.9, 0, 0.62, 1 }, { 0, 0.62, 0.3, 0.52, 4 },
		{ 0.3, 0.52, 0.7, 0.52, 2 }, { 0.7, 0.52, 1, 0.42, 3 }, { 1, 0.42, 1, 0.1, 1 }, { 1, 0.1, 0.7, 0, 4 },
		{ 0.7, 0, 0.05, 0, 2 },
	} },
	T = { w = 1, strokes = { { 0, 1, 1, 1, 2 }, { 0.5, 0, 0.5, 1, 1 } } },
	U = { w = 1, strokes = {
		{ 0, 1, 0, 0.1, 1 }, { 0, 0.1, 0.3, 0, 3 }, { 0.3, 0, 0.7, 0, 2 }, { 0.7, 0, 1, 0.1, 4 }, { 1, 0.1, 1, 1, 1 },
	} },
	V = { w = 1, strokes = { { 0, 1, 0.5, 0, 3 }, { 0.5, 0, 1, 1, 4 } } },
	W = { w = 1.3, strokes = { { 0, 1, 0.25, 0, 3 }, { 0.25, 0, 0.5, 0.75, 4 }, { 0.5, 0.75, 0.75, 0, 3 }, { 0.75, 0, 1, 1, 4 } } },
	Y = { w = 1, strokes = { { 0, 1, 0.5, 0.45, 3 }, { 1, 1, 0.5, 0.45, 4 }, { 0.5, 0.45, 0.5, 0, 1 } } },
	["2"] = { w = 1, strokes = {
		{ 0, 0.9, 0.3, 1, 3 }, { 0.3, 1, 0.7, 1, 2 }, { 0.7, 1, 1, 0.9, 4 }, { 1, 0.9, 1, 0.62, 1 }, { 1, 0.62, 0, 0, 3 },
		{ 0, 0, 1, 0, 2 },
	} },
	["3"] = { w = 1, strokes = {
		{ 0, 1, 0.7, 1, 2 }, { 0.7, 1, 1, 0.9, 3 }, { 1, 0.9, 1, 0.62, 1 }, { 1, 0.62, 0.75, 0.52, 4 },
		{ 0.3, 0.52, 0.75, 0.52, 2 }, { 0.75, 0.52, 1, 0.42, 3 }, { 1, 0.42, 1, 0.1, 1 }, { 1, 0.1, 0.7, 0, 4 },
		{ 0.7, 0, 0, 0, 2 },
	} },
	["+"] = { w = 1, strokes = { { 0.1, 0.5, 0.9, 0.5, 2 }, { 0.5, 0.3, 0.5, 0.7, 1 } } },
}

return {
	lineWidth = lineWidth,
	widthAt = widthAt,
	sidewalkOn = sidewalkOn,
	parkingOn = parkingOn,
	curbLaneOn = curbLaneOn,
	stallLayout = stallLayout,
	laneLayout = laneLayout,
	edgeLineAt = edgeLineAt,
	reservedLanes = reservedLanes,
	list = laneList,
	reservedReach = reservedReach,
	standing = standing,
	markingLines = markingLines,
	shoulderSpan = shoulderSpan,
	parkingSpan = parkingSpan,
	BIKE_ARROW = BIKE_ARROW,
	LANE_GLYPHS = LANE_GLYPHS,
}
