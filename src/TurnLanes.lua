--[[
	TurnLanes: The turn lanes before an intersection: where they lie across the road, the lines between them and the lanes going on, and their arrows (for
	buildJoined).
]]

local Config = require(script.Parent.Config)
local Emit = require(script.Parent.Emit)
local Lanes = require(script.Parent.Lanes)
local Sources = require(script.Parent.Sources)
local PlanGeometry = require(script.Parent.PlanGeometry)

local S = Config.S
local emitStrip = Emit.emitStrip
local emitTriangle = Emit.emitTriangle
local emitPolyline = Emit.emitPolyline
local edgeLineAt = Lanes.edgeLineAt
local shoulderSpan = Lanes.shoulderSpan
local finishBase = Sources.finishBase
local Plan2 = PlanGeometry.Plan2
local Tuning = Config.Tuning

local TurnLanes = {}

-- For a road being built (model, its pieces' makers src, its lanes endLayout, its lane lines laneLineW wide; onSurface, normalAt: spots on it, see buildJoined):
-- where its lanes and turn lanes lie, and turnArrows, which lays theirs.
function TurnLanes.new(model: any, src: any, endLayout: any, laneLineW: number, onSurface: any, normalAt: any): any
	-- the lanes traffic coming in moving `dir` along the road (1: forward) uses, across, or nil if none comes that way
	local function arriving(layout: any, dir: number): (number?, number?)
		if not S.TwoWay then
			if dir > 0 then
				return -layout.innerL, layout.innerR
			end
			return nil, nil
		end
		if dir > 0 then
			return layout.center + layout.median, layout.innerR
		end
		return -layout.innerL, layout.center - layout.median
	end
	-- Turn lanes on the approach where traffic arrives moving `dir` along the road (turn = { left, right, arrows, length },
	-- see roadJoins): its leftmost and rightmost lanes (as the drivers see them), counted from `edge` (the lateral offset
	-- of the arriving lanes' left side) toward `toRight` (the lateral sign of their right); nil if none.
	local function turnSpans(turn: any, dir: number): any
		local a, b = arriving(endLayout, dir)
		if not (turn and a and b) then
			return nil
		end
		local n = if S.TwoWay then S.LanesPerDirection else endLayout.lanes
		local left = math.clamp(math.floor(turn.left or 0), 0, n)
		local right = math.clamp(math.floor(turn.right or 0), 0, n - left)
		if left + right == 0 then
			return nil
		end
		return {
			left = left, right = right, n = n, w = endLayout.laneW, edge = if dir > 0 then a else b, toRight = dir,
			length = turn.length or 60, arrows = turn.arrows == true,
		}
	end
	-- the same with the lanes turning added on, bays widen's studs out each side (see junctionApproaches), `lanes` =
	-- { left, right, keep } of them: the left turns beside the middle (keep: the lanes going on moved out past them, the
	-- middle staying put; else the middle moved out for them), the right turns on the right
	local function bayTurns(turn: any, dir: number, widen: any, lanes: any): any
		local a, b = arriving(endLayout, dir)
		if not (turn and a and b) then
			return nil
		end
		local w = endLayout.laneW
		local left = if lanes then lanes.left else math.round(widen[-dir] / w)
		local right = if lanes then lanes.right else math.round(widen[dir] / w)
		local n = (if S.TwoWay then S.LanesPerDirection else endLayout.lanes) + left + right
		local edge = if lanes and lanes.keep then (if dir > 0 then a else b) elseif dir > 0 then a - widen[-1] else b + widen[1]
		-- (the turn lanes past a bike lane, a bike pocket (see Plan2.bikePocket): it lies between them and the lanes going
		-- on, bikeGaps = { after = how many lanes in from the edge, by = how wide })
		local gaps: { any } = {}
		local function beyond(side: number): number
			local _, outer = shoulderSpan(endLayout, side, true)
			return if outer and not endLayout.spans[side].out then outer + laneLineW / 2 - edgeLineAt(endLayout, side) else 0
		end
		if right > 0 and beyond(dir) > 0 and Plan2.bikePocket(lanes, widen, dir, dir, w) then
			table.insert(gaps, { after = n - right, by = beyond(dir) })
		end
		if not S.TwoWay and left > 0 and beyond(-dir) > 0 and Plan2.bikePocket(lanes, widen, -dir, dir, w) then
			edge -= dir * beyond(-dir)
			table.insert(gaps, { after = left, by = beyond(-dir) })
		end
		return {
			left = left, right = right, n = n, w = w, edge = edge, toRight = dir, length = turn.length or 60,
			arrows = turn.arrows == true, bikeGaps = gaps,
		}
	end
	-- Where the lines of those bays lie (lateral offsets: { off, style, side, group }, side = the side of the road it's on,
	-- group = "left" / "right", the bays' it parts): the one parting them from the lanes going on Solid, those among them
	-- lane lines (traffic moving dir arriving over a..b).
	local function bayLineOffsets(a: number, b: number, dir: number, widen: any, lanes: any): { any }
		local w, out = endLayout.laneW, {}
		-- (past a bike lane on that side, from its line out over it and the line of its own its outer side takes: a bike
		-- pocket, see Plan2.bikePocket; none past an emergency lane, nor beside one staying by the curb)
		local function past(side: number): number
			local _, outer = shoulderSpan(endLayout, side, true)
			return if outer and not endLayout.spans[side].out and Plan2.bikePocket(lanes, widen, side, dir, w)
				then outer + laneLineW / 2 - edgeLineAt(endLayout, side)
				else 0
		end
		if lanes and lanes.keep then
			local lt = lanes.left * w
			for k = 1, lanes.left do
				table.insert(out, {
					off = (if dir > 0 then a else b) + dir * k * w, style = if k == lanes.left then "Solid" else S.LaneLines, side = dir,
					group = "left",
				})
			end
			for k = 0, lanes.right - 1 do
				table.insert(out, {
					off = (if dir > 0 then b else a) + dir * (lt + past(dir) + k * w), style = if k == 0 then "Solid" else S.LaneLines,
					side = dir, group = "right",
				})
			end
			return out
		end
		for _, side in { 1, -1 } do
			local beyond = if side == dir or not S.TwoWay then past(side) else 0
			for k = 0, math.round(widen[side] / w) - 1 do
				table.insert(out, {
					off = (if side > 0 then b else a) + side * (beyond + k * w), style = if k == 0 then "Solid" else S.LaneLines,
					side = side, group = if side == dir then "right" else "left",
				})
			end
		end
		return out
	end
	-- (how far the middle of the road, and the lanes going on, move over by bays: see lineShift in buildGenerated)
	local function bayShifts(widen: any, dir: number, lanes: any): (number, number)
		if lanes and lanes.keep then
			return 0, dir * lanes.left * endLayout.laneW
		end
		return if S.TwoWay then (if dir > 0 then -widen[-1] else widen[1]) else 0, 0
	end
	-- (how far a line between two lanes `off` across the road moves over in bays widen's for traffic moving dir, as
	-- buildGenerated's lineShift has it)
	local function bayShiftAt(widen: any, dir: number, lanes: any, off: number): number
		local a, b = arriving(endLayout, dir)
		if not (widen and a and b) then
			return 0
		end
		local _, laneBy = bayShifts(widen, dir, lanes)
		return if off < a - 1e-3 then -widen[-1] elseif off > b + 1e-3 then widen[1] else laneBy
	end
	-- the lane lines where turn lanes part from the through lanes (lateral offsets)
	local function turnLines(sp: any): { number }
		local out = {}
		if sp.left > 0 and sp.left < sp.n then
			table.insert(out, sp.edge + sp.toRight * sp.left * sp.w)
		end
		if sp.right > 0 and sp.right < sp.n and sp.n - sp.right ~= sp.left then
			table.insert(out, sp.edge + sp.toRight * (sp.n - sp.right) * sp.w)
		end
		return out
	end
	-- (the arrows' heads: a wedge in the line's look)
	local arrowWedge: any = nil
	local function whiteWedge(): any
		if not arrowWedge then
			local base = src.white.base
			arrowWedge = Instance.new("WedgePart")
			arrowWedge.Color, arrowWedge.Material = base.Color, base.Material
			arrowWedge.MaterialVariant = base.MaterialVariant
			arrowWedge.TopSurface = Enum.SurfaceType.Smooth
			arrowWedge.BottomSurface = Enum.SurfaceType.Smooth
			arrowWedge = finishBase(arrowWedge, true)
		end
		return arrowWedge
	end
	-- Lane-use arrow shapes (Entry Arrow Style, see turnArrows), in units: u along the way traffic moves, v toward its
	-- left; strips { u0, v0, u1, v1 } and bent strokes (polylines) 0.5 wide, heads (triangles), branches (strokes leaving a
	-- bent one, a little over it where they overlap) and where the island's dot goes { u, v, radius }. A straight branch
	-- leaves a stroke square from its side, so the two don't overlap.
	-- (a fish-hook, hook / hookHead: the stem bulging right, then curling left round the island's dot into a head
	-- pointing left)
	local LANE_SHAPES: any = {
		left = {
			strips = { { -3, 0, 1.25, 0 }, { 1, 0.25, 1, 1.6 } },
			heads = { { { 0.1, 1.6 }, { 1.9, 1.6 }, { 1, 2.9 } } },
			dot = { -1, 1, 0.45 },
		},
		hookStem = { { -2.4, 0 }, { -1.2, 0 }, { -0.3, -0.45 }, { 0.9, -0.5 }, { 1.7, -0.2 }, { 2.2, 0.3 }, { 2.2, 0.75 } },
		hookHead = { { 1.3, 0.75 }, { 3.1, 0.75 }, { 2.2, 2.05 } },
	}
	LANE_SHAPES.hook = { polys = { LANE_SHAPES.hookStem }, heads = { LANE_SHAPES.hookHead }, dot = { 0.4, 0.55, 0.4 } }
	-- (the shaft going on, a straight head on it, and a branch each way it may turn (side 1: left), square off it; with no
	-- way straight on, the turns branching off its end instead; the hooked kind's left turn the fish-hook, straight on
	-- branching off it from its bulge)
	local function laneShape(left: boolean, right: boolean, hooked: boolean, straight: boolean): any
		local shape: any = { strips = {}, polys = {}, heads = {}, branches = {} }
		local function branch(u: number, v0: number, side: number)
			table.insert(shape.strips, { u, v0 + side * 0.25, u, v0 + side * 1.6 })
			table.insert(shape.heads, { { u - 0.9, v0 + side * 1.6 }, { u + 0.9, v0 + side * 1.6 }, { u, v0 + side * 2.9 } })
		end
		if hooked and left then
			table.insert(shape.polys, LANE_SHAPES.hookStem)
			table.insert(shape.heads, LANE_SHAPES.hookHead)
			if straight then
				table.insert(shape.branches, { { 0.9, -0.5 }, { 2.6, -0.5 } })
				table.insert(shape.heads, { { 2.6, -1.4 }, { 2.6, 0.4 }, { 3.9, -0.5 } })
			end
			shape.dot = { 0.4, 0.55, 0.4 }
			if right then
				branch(-1.9, 0, -1)
			end
			return shape
		end
		local at = if straight then -0.9 else 1
		table.insert(shape.strips, { -3, 0, if straight then 0.6 else 1.25, 0 })
		if straight then
			table.insert(shape.heads, { { 0.6, -0.9 }, { 0.6, 0.9 }, { 1.9, 0 } })
		end
		if left then
			branch(at, 0, 1)
			shape.dot = if straight then { -2.4, 1, 0.4 } else LANE_SHAPES.left.dot
		end
		if right then
			branch(at, 0, -1)
		end
		return shape
	end
	local dotBase: any = nil
	-- an arrow in each turn lane a little back from the stop line at `back` (traffic moving dir; skew: see bar, a number or
	-- a function): a shaft, then a bar and a head toward the way it turns, lying on the surface (geo, see onSurface),
	-- centred in the lane and sized to it; and (sp.entry: into a roundabout with Entry Arrows) by its style (sp.style):
	-- Right Turn, one turning right onto the ring, the way its traffic goes round, in each lane coming in without one of
	-- its own; Lane Use, in every lane coming in one showing its ways on round it (a turn lane its turn, the others every
	-- exit they can take, see the lanes below: one arrow, a branch for each), Fish-Hook the
	-- same with a left turn's arrow hooking round the island, and (sp.dot) the island's dot beside every arrow's left turn
	-- round it, whichever lane it's in (the outer lanes' too, where they can go on round to the left)
	local function turnArrows(geo: any, sp: any, back: number, dir: number, skew: any): number
		if not (sp.arrows or sp.entry) then
			return 0
		end
		whiteWedge()
		local made = 0
		-- (drawn 3.15 wide and 4.9 long at size 1: the shaft at v = -1.3, the head's tip at v = 1.6)
		local size = math.clamp((sp.w - laneLineW) * 0.55 / 3.15, 0.25, 2.5)
		local slant = skew or 0
		local laneUse = sp.entry and (sp.style == "Lane Use" or sp.style == "Fish-Hook")
		local lanes = {}
		for k = 1, sp.n do
			local way = if (sp.arrows or laneUse) and k <= sp.left then -1
				elseif (sp.arrows or laneUse) and k > sp.n - sp.right then 1
				elseif laneUse then 0
				elseif sp.entry then 1
				else nil
			if way then
				-- (a lane going on: the ways on round the ring it can take (sp.exits, see Ring.exits): the right-most lanes join
				-- its outer lane, from which every exit can be reached, each lane further left the next lane in (lanes past its
				-- innermost that one), from which the exits from the next one round on can, crossing those outside it; but
				-- those a turn lane of its own takes; a lane left none of its own takes whichever there are, and with no way
				-- on at all the arrow turning onto the ring. With no ring to go by: straight on, and left / right where it's
				-- the outermost going on and no turn lane does)
				local shape: any = nil
				if laneUse and way == 0 then
					local left, right, straight = k == 1 and sp.left == 0, k == sp.n and sp.right == 0, true
					local ways, exits = sp.ways, sp.exits
					if ways and exits and #exits > 0 then
						local from = math.min(sp.n - k + 1, math.max(sp.ringLanes or 1, 1), #exits)
						local can: any = { left = false, straight = false, right = false }
						for i, e in exits do
							can[e.way] = can[e.way] or i >= from
						end
						left, right, straight = can.left and sp.left == 0, can.right and sp.right == 0, can.straight
						if not (left or right or straight) then
							left, right, straight = can.left, can.right, can.straight
						end
					elseif ways then
						left, right, straight = left and ways.left, right and ways.right, ways.straight
						if not (left or right or straight) then
							left, right = ways.left, ways.right
						end
					end
					if left or right or straight then
						shape = laneShape(left, right, sp.style == "Fish-Hook", straight)
					else
						way = 1
					end
				elseif laneUse and way < 0 then
					shape = if sp.style == "Fish-Hook" then LANE_SHAPES.hook else LANE_SHAPES.left
				end
				table.insert(lanes, { k, way, shape })
			end
		end
		for _, lane in lanes do
			-- (and past any bike lane between it and the edge, see bayTurns)
			local past = 0
			for _, g in sp.bikeGaps or {} do
				past += if lane[1] > g.after then g.by else 0
			end
			local mid, way, shape = sp.edge + sp.toRight * ((lane[1] - 0.5) * sp.w + past), lane[2], lane[3]
			-- (following a junction's edge round a bend, see slantFor: where it lies across this lane, and its slant there)
			local at = if type(slant) == "function"
				then back + slant(back, mid) - dir * (S.StopLineGap + S.StopLineWidth + 2
					+ (1.9 + 1.6 * math.abs(slant(back, mid + 0.5) - slant(back, mid - 0.5))) * size)
				else back + slant * mid - dir * (S.StopLineGap + S.StopLineWidth + 2 + (1.9 + 1.6 * math.abs(slant)) * size)
			-- (clear of a crosswalk or a speed bump placed there: back before it, where its lane still is one)
			local room = true
			for _ = 1, 4 do
				room = true
				for _, it in geo.street or {} do
					local lo, hi = math.min(at - dir * 3.3 * size, at + dir * 2.2 * size), math.max(at - dir * 3.3 * size, at + dir * 2.2 * size)
					for _, r in if it.kind == "Crosswalk" or it.kind == "Speed Bump" then it.spans else {} do
						if room and it.from < hi and it.to > lo and r[1] < mid + sp.w / 2 and r[2] > mid - sp.w / 2 then
							at, room = (if dir > 0 then it.from else it.to) - dir * (2.2 * size + 0.5), false
						end
					end
				end
			end
			if not room or math.abs(at - back) > math.max(tonumber(sp.length) or 60, 20) then
				continue
			end
			local function lifted(q: any): any
				return q + Vector3.yAxis * Tuning.MARK_TOP
			end
			if shape then
				-- (scaled to the room the turn arrows take, no longer and lane-width wide at most, its front where theirs is
				-- and its middle in the lane's)
				local uLo, uHi, vLo, vHi = math.huge, -math.huge, math.huge, -math.huge
				local function reach(u: number, v: number, r: number?)
					uLo, uHi = math.min(uLo, u - (r or 0)), math.max(uHi, u + (r or 0))
					vLo, vHi = math.min(vLo, v - (r or 0.25)), math.max(vHi, v + (r or 0.25))
				end
				for _, s in shape.strips or {} do
					reach(s[1], s[2])
					reach(s[3], s[4])
				end
				for _, list in { shape.polys or {}, shape.heads or {}, shape.branches or {} } do
					for _, pts in list do
						for _, q in pts do
							reach(q[1], q[2])
						end
					end
				end
				local dot = if sp.dot then shape.dot else nil
				if dot then
					reach(dot[1], dot[2], dot[3])
				end
				local f = math.min(size, size * 4.9 / (uHi - uLo), math.max(sp.w - laneLineW, 0.5) * 0.8 / (vHi - vLo))
				local vMid = (vLo + vHi) / 2
				local function P(u: number, v: number): any
					return onSurface(geo, at + dir * (1.9 * size + (u - uHi) * f), mid - sp.toRight * (v - vMid) * f)
				end
				local normal = normalAt(geo, at, mid)
				for _, s in shape.strips or {} do
					made += emitStrip(model, src.white, P(s[1], s[2]), P(s[3], s[4]), 0.5 * f, Tuning.MARK_H, Tuning.MARK_TOP, "TurnArrow", normal)
				end
				for k, list in { shape.polys or {}, shape.branches or {} } do
					for _, pts in list do
						local poly = table.create(#pts)
						for i, q in pts do
							poly[i] = P(q[1], q[2])
						end
						-- (a branch a little over the stroke it leaves, clear of both heights that one's runs take)
						made += emitPolyline(model, src.white, poly, false, 0.5 * f, table.create(#poly, 0),
							Tuning.MARK_TOP + (if k == 2 then 0.0025 * Tuning.MARK_FINE else 0), "TurnArrow")
					end
				end
				for _, t in shape.heads or {} do
					made += emitTriangle(model, arrowWedge, lifted(P(t[1][1], t[1][2])), lifted(P(t[2][1], t[2][2])),
						lifted(P(t[3][1], t[3][2])), Tuning.MARK_H, "TurnArrow")
				end
				if dot then
					if not dotBase then
						local base = src.white.base
						dotBase = finishBase(Instance.new("Part"), true)
						dotBase.Shape = Enum.PartType.Cylinder
						dotBase.Color, dotBase.Material, dotBase.MaterialVariant = base.Color, base.Material, base.MaterialVariant
						dotBase.TopSurface, dotBase.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
					end
					local c = P(dot[1], dot[2])
					local up = normal
					local r0 = Vector3.new(-up.Z, 0, up.X)
					local across = if r0.Magnitude > 1e-6 then r0.Unit else Vector3.xAxis
					local p = dotBase:Clone()
					p.Name = "TurnArrow"
					p.Size = Vector3.new(Tuning.MARK_H, 2 * dot[3] * f, 2 * dot[3] * f)
					p.CFrame = CFrame.fromMatrix(c + up * (Tuning.MARK_TOP - Tuning.MARK_H / 2), up, across)
					p.Parent = model
					made += 1
				end
				continue
			end
			-- (u along the way traffic moves, v toward the way it turns)
			local function P(u: number, v: number): any
				return onSurface(geo, at + dir * u * size, mid + sp.toRight * way * (v - 1.3) * size)
			end
			made += emitStrip(model, src.white, P(-3, 0), P(1.25, 0), 0.5 * size, Tuning.MARK_H, Tuning.MARK_TOP, "TurnArrow",
				normalAt(geo, at, mid))
			made += emitStrip(model, src.white, P(1, 0.25), P(1, 1.6), 0.5 * size, Tuning.MARK_H, Tuning.MARK_TOP, "TurnArrow",
				normalAt(geo, at + dir * size, mid))
			made += emitTriangle(model, arrowWedge, lifted(P(0.1, 1.6)), lifted(P(1.9, 1.6)), lifted(P(1, 2.9)), Tuning.MARK_H, "TurnArrow")
		end
		return made
	end
	return {
		arriving = arriving, turnSpans = turnSpans, bayTurns = bayTurns, bayLineOffsets = bayLineOffsets, bayShifts = bayShifts, bayShiftAt = bayShiftAt,
		turnLines = turnLines, whiteWedge = whiteWedge, turnArrows = turnArrows,
	}
end

return TurnLanes
