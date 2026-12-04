--[[
	Lanes: A Generated road's cross-section: its sidewalks, lane layout, edge and marking lines and emergency lanes.
]]

local Config = require(script.Parent.Config)

local S = Config.S
local Tuning = Config.Tuning

--------------------------------------------------------------------------------
-- Generated road
--------------------------------------------------------------------------------

-- Whether the road has a sidewalk on `side` (1 = right, -1 = left): outside its Width, on a curb.
local function sidewalkOn(side: number): boolean
	return if side > 0 then S.RightSidewalk else S.LeftSidewalk
end

-- Lane layout across the road, as offsets from the centerline (+ = right): edge lines at -innerL and innerR, lanes
-- laneW wide between them and centred on `center`; on a two-way road with a median barrier each direction's lanes
-- start `median` from the centre, where its inner line runs. bw / mbw = width of the edge barriers / the median barrier
-- in use (nil = none). On each side, outward from the edge line: the bike lane (if any), the emergency lane (if any, its
-- width clear of the barrier), then the edge barrier at the road edge (with a little room when there's no emergency
-- lane), unless a sidewalk carries it outside the road; or (Bike Lane Position: Next To Sidewalk, with an emergency lane
-- there) the emergency lane, a line of the bike lane's own, then the bike lane at the road edge (by the barrier, where
-- one stands in the road). spans[side] = { out (the bike lane past the emergency lane), bike = { inner, outer },
-- shoulder = { inner, outer }, line = the bike lane's own line's middle (past an emergency lane) }, unsigned (see
-- shoulderSpan). Texture markings need both sides alike, so they take the wider one.
local function laneLayout(bw: number?, mbw: number?): any
	local lw = S.LineWidth
	local function bikeOn(side: number): boolean
		return if side > 0 then S.RightBikeLane else S.LeftBikeLane
	end
	local function outside(side: number): boolean
		return S.BikeLanePosition == "Next To Sidewalk" and bikeOn(side)
			and (if side > 0 then S.RightShoulder else S.LeftShoulder)
	end
	local function barrierIn(side: number): boolean
		return bw ~= nil and (if side > 0 then S.RightBarrier else S.LeftBarrier) and not sidewalkOn(side)
	end
	local function inset(side)
		local barrier = barrierIn(side)
		local shoulder = if side > 0 then S.RightShoulder else S.LeftShoulder
		local room = if shoulder
			then (if barrier then bw else 0) + S.ShoulderWidth
			elseif barrier then bw + 0.25
			else 0
		if bikeOn(side) then
			room += math.max(S.BikeLaneWidth, 0.5) + (if outside(side) then lw else 0)
		end
		return math.max(S.EdgeInset, lw / 2, if room > 0 then room + lw / 2 else 0)
	end
	local insetL, insetR = inset(-1), inset(1)
	if S.MarkingStyle == "Texture" then
		insetL = math.max(insetL, insetR)
		insetR = insetL
	end
	local innerL, innerR = math.max(S.Width / 2 - insetL, lw), math.max(S.Width / 2 - insetR, lw)
	local spans = {}
	for _, side in { 1, -1 } do
		local out = outside(side)
		local bikeW = if bikeOn(side) then math.max(S.BikeLaneWidth, 0.5) else 0
		-- (just outside the edge line: one beside a bike lane always drawn, as the bike lane's line)
		local inner = (if side > 0 then innerR else innerL) + (if S.EdgeLines or (bikeW > 0 and not out) then lw / 2 else 0)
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
				if lo - lw - inner >= 0.05 then
					sp.shoulder = { inner, lo - lw }
				end
			end
		else
			local hi = math.min(inner + bikeW, edge)
			if bikeW > 0 and hi - inner >= 0.05 then
				sp.bike = { inner, hi }
			end
			if (if side > 0 then S.RightShoulder else S.LeftShoulder) and edge - (inner + bikeW) >= 0.05 then
				sp.shoulder = { inner + bikeW, edge }
			end
		end
		spans[side] = sp
	end
	local half = (innerL + innerR) / 2
	-- the median (half its width, between its lines' middles), no narrower than its kind needs: lines clear of each other,
	-- an island at least a stud wide, a turn lane's two lines each side clear, a barrier clear of the lines
	local median = 0
	local kind = if S.TwoWay then S.MedianType else "None"
	local barrier = mbw ~= nil and S.TwoWay and S.MedianBarrier and kind ~= "Turn Lane"
	if kind ~= "None" or barrier then
		local least = lw
		if kind == "Raised" or kind == "Grass" then
			least = lw / 2 + 0.75
		elseif kind == "Turn Lane" then
			least = 2.75 * lw
		end
		if barrier then
			least = math.max(least, (mbw :: number) / 2 + lw / 2 + 0.25 + (if kind == "Raised" or kind == "Grass" then 0.25 else 0))
		end
		median = math.max(math.min(math.max(S.MedianWidth / 2, least), half - lw), 0)
	end
	local lanes = if S.TwoWay then S.LanesPerDirection * 2 else S.LanesPerDirection
	local laneW = if median > 0 then (half - median) / S.LanesPerDirection else 2 * half / lanes
	return {
		innerL = innerL,
		innerR = innerR,
		center = (innerR - innerL) / 2,
		median = median,
		laneW = laneW,
		lanes = lanes,
		spans = spans,
	}
end

-- The edge line's offset on `side` (1 = right, -1 = left), unsigned.
local function edgeLineAt(layout: any, side: number): number
	return if side > 0 then layout.innerR else layout.innerL
end

-- Lines as { offset, style, isCenterColor, edgeSide }, edgeSide = 1 / -1 for the right / left edge line; a bike lane's
-- own line past an emergency lane (see laneLayout) has bike = its side and no edgeSide. Layouts are mirror-symmetric
-- across the lanes' centre. bw, mbw as for laneLayout.
local function markingLines(bw: number?, mbw: number?): (any, any)
	local lw = S.LineWidth
	local layout = laneLayout(bw, mbw)
	local laneW, lanes, c = layout.laneW, layout.lanes, layout.center
	local lines = {}
	-- (a side with a bike lane beside it always has its edge line: the bike lane's, white)
	local spans = layout.spans
	if S.EdgeLines or (S.RightBikeLane and not spans[1].out) then
		table.insert(lines, { layout.innerR, "Solid", false, 1 })
	end
	if S.EdgeLines or (S.LeftBikeLane and not spans[-1].out) then
		-- (a one-way road's left edge line in the Center Color, if so set)
		table.insert(lines, {
			-layout.innerL, "Solid", not S.TwoWay and S.OneWayLeftEdge == "Center Color" and not (S.LeftBikeLane and not spans[-1].out),
			-1,
		})
	end
	for _, side in { 1, -1 } do
		if spans[side].line then
			table.insert(lines, { side * spans[side].line, "Solid", false, bike = side })
		end
	end
	if layout.median > 0 then
		if S.MedianType == "Turn Lane" then
			-- a two-way left-turn lane: each side a solid line, and inside it a dashed one
			for _, side in { 1, -1 } do
				table.insert(lines, { c + side * layout.median, "Solid", true })
				table.insert(lines, { c + side * (layout.median - lw * 1.75), "Dashed", true })
			end
		elseif S.CenterLine ~= "None" then
			table.insert(lines, { c + layout.median, "Solid", true })
			table.insert(lines, { c - layout.median, "Solid", true })
		end
		if S.LaneLines ~= "None" then
			for k = 1, S.LanesPerDirection - 1 do
				local off = layout.median + k * laneW
				table.insert(lines, { c + off, S.LaneLines, false })
				table.insert(lines, { c - off, S.LaneLines, false })
			end
		end
		return lines, layout
	end
	for k = 1, lanes - 1 do
		local off = -layout.innerL + k * laneW
		if S.TwoWay and k * 2 == lanes then
			if S.CenterLine == "Double" then
				table.insert(lines, { off - lw * 0.875, "Solid", true })
				table.insert(lines, { off + lw * 0.875, "Solid", true })
			elseif S.CenterLine ~= "None" then
				table.insert(lines, { off, S.CenterLine, true })
			end
		elseif S.LaneLines ~= "None" then
			table.insert(lines, { off, S.LaneLines, false })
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

return {
	sidewalkOn = sidewalkOn,
	laneLayout = laneLayout,
	edgeLineAt = edgeLineAt,
	markingLines = markingLines,
	shoulderSpan = shoulderSpan,
}
