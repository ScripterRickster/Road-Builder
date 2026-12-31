--[[
	PieceTemplates: What is swept along a Generated road's lines: barriers (analyzeBarrier, barrierTemplate), sidewalks and the
	platform.
]]

local Config = require(script.Parent.Config)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Templates = require(script.Parent.Templates)
local TemplateAnalysis = require(script.Parent.TemplateAnalysis)

local S = Config.S
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local getTemplate = Templates.getTemplate
local bounds = TemplateAnalysis.bounds
local analyzeTemplate = TemplateAnalysis.analyzeTemplate
local frameOf = TemplateAnalysis.frameOf
local Tuning = Config.Tuning

-- A custom barrier (any part, MeshPart, union or Model) as a template for emitBarrier: it stands on its lowest
-- point, runs along the longer of its horizontal axes (from its pivot's heading) and is centered across it.
local function analyzeBarrier(inst: any): any
	local model
	if inst:IsA("BasePart") then
		local c = inst:Clone()
		if not c then
			error("'" .. inst:GetFullName() .. "' has Archivable turned off.", 0)
		end
		model = Instance.new("Model")
		model.Name = inst.Name
		Templates.plain(c).Parent = model
	else
		model = inst:Clone()
		if not model then
			error("'" .. inst:GetFullName() .. "' has Archivable turned off.", 0)
		end
		if model.PrimaryPart then
			model.PrimaryPart = nil
		end
	end
	local pivot = if inst:IsA("BasePart") then inst.CFrame else inst:GetPivot()
	local look = Vector3.new(pivot.LookVector.X, 0, pivot.LookVector.Z)
	if look.Magnitude < 1e-3 then
		look = Vector3.new(pivot.UpVector.X, 0, pivot.UpVector.Z)
	end
	look = if look.Magnitude > 1e-3 then look.Unit else -Vector3.zAxis
	-- (but the way most of it runs, where that's askew to its pivot: or it'd stand in slanted pieces)
	model.WorldPivot = CFrame.fromMatrix(Vector3.zero, look:Cross(Vector3.yAxis).Unit, Vector3.yAxis, -look)
	local frame = (frameOf(model, "Z")).Rotation
	-- (what's left out of it, RoadMode = Ignore, like an example's labelled guide, takes no room)
	local function ignored(d: any): boolean
		while d ~= model do
			if d:GetAttribute("RoadMode") == "Ignore" then
				return true
			end
			d = d.Parent
		end
		return false
	end
	local function extent()
		local inv = frame:Inverse()
		local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and not ignored(d) then
				local a, b = bounds(inv * d.CFrame, d.Size)
				lo, hi = lo:Min(a), hi:Max(b)
			end
		end
		return lo, hi
	end
	local lo, hi = extent()
	if lo.X == math.huge then
		error("Barrier '" .. inst.Name .. "' contains no parts.", 0)
	end
	if hi.X - lo.X > hi.Z - lo.Z then
		frame *= CFrame.Angles(0, math.pi / 2, 0)
		lo, hi = extent()
	end
	model.WorldPivot = CFrame.new(frame * Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)) * frame
	local tpl = analyzeTemplate(model, "Z", { rows = true })
	local x0, x1 = math.huge, -math.huge
	for _, list in { tpl.strips, tpl.repeats } do
		for _, u in list do
			x0, x1 = math.min(x0, u.lo), math.max(x1, u.hi)
			if S.BarrierFit == "Tile" and list == tpl.strips then
				u.tile = true
			end
		end
	end
	return {
		strips = tpl.strips, repeats = tpl.repeats, lo = x0, hi = x1, width = x1 - x0, length = tpl.length,
		pullBack = 3 * Tuning.LEVEL_STEP, inset = Tuning.LEVEL_STEP, rigid = true,
	}
end

-- The barrier settings as a template for emitBarrier, the median barrier's (median) or the edge barriers': strips
-- stretched along each run, repeats (posts) spaced along it; x across the barrier (+ = away from the road), y up from the
-- road surface. Blocks and posts reach down into the road by BARRIER_SINK (no further than a level step above its
-- bottom), and by the lift where it steps.
local function barrierTemplate(median: boolean?): any
	local kind = if median then S.MedianBarrierType else S.BarrierType
	if kind == "Custom" then
		local inst: any = getTemplate("Barrier")
		if not inst then
			error((if median then "Median" else "Edge") .. " Barrier Type is Custom, but no barrier is set: select a part, "
				.. "mesh, union or model, then press 'Use Selected As Custom Barrier'.", 0)
		end
		return analyzeBarrier(inst)
	end
	local T, h = S.Thickness, S.BarrierHeight
	local sink = math.max(math.min(Tuning.BARRIER_SINK, T - Tuning.LEVEL_STEP), 0.01)
	-- (a block: a plain MeshPart brick with Barriers: MeshPart; shape "Cylinder" or "Ball": a Part. No materialKey: plastic)
	local function part(name: string, size: any, materialKey: string?, color: any, shape: string?): any
		local p: any = Instance.new(if shape == nil and S.BarriersAs == "MeshPart" then "MeshPart" else "Part")
		p.Name = name
		p.Anchored = true
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		if materialKey then
			Materials.paint(p, materialKey)
		else
			p.Material = Enum.Material.Plastic
		end
		p.Color = toColor(color)
		if shape == "Cylinder" then
			p.Shape = Enum.PartType.Cylinder
		elseif shape == "Ball" then
			p.Shape = Enum.PartType.Ball
		end
		p.Size = size
		return p
	end
	local function strip(name: string, x: number, w: number, top: number, height: number, thicken: boolean, materialKey: string, color: any): any
		local size = Vector3.new(w, height, 1)
		return {
			base = part(name, size, materialKey, color), x = x, y = top - height / 2, rot = CFrame.identity, size = size,
			axis = 3, yAxis = 2, thicken = thicken, tile = false, lo = x - w / 2, hi = x + w / 2,
		}
	end
	if kind == "Guardrail" then
		-- rails facing the road on posts set behind them, the top rail's top Guardrail Height up: one W-beam, a deeper
		-- thrie-beam, two beams a beam's depth apart, a square box beam; three cables over Rail Height down from the top,
		-- on slim posts; a thrie-beam with a round rail over it on arms curving up from its posts; several rails on posts
		-- with base plates; or a concrete parapet (in the concrete barrier's width and look) with a round rail along its
		-- top on curved brackets. Rail Height: each rail's depth (0: by style, from the Guardrail Height). Blockouts: the
		-- beams that far out from their posts, a block behind them at every post. Its open ends: see bt.ends.
		h = S.GuardrailHeight
		local style, given = S.GuardrailStyle, S.RailHeight
		local function depth(auto: number): number
			return if given > 0 then math.min(given, h) else auto
		end
		local strips: { any } = {}
		local repeats: { any } = {}
		local function rail(x: number, w: number, top: number, height: number)
			local s = strip("Guardrail", x, w, top, height, false, "RailMaterial", S.RailColor)
			s.rail = true
			table.insert(strips, s)
		end
		-- (a round rail d across, its middle cy up: a cylinder along the run, as a sidewalk's rounded curb is)
		local function tube(x: number, d: number, cy: number)
			local size = Vector3.new(1, d, d)
			table.insert(strips, {
				base = part("Guardrail", size, "RailMaterial", S.RailColor, "Cylinder"), x = x, y = cy,
				rot = CFrame.Angles(0, math.pi / 2, 0), size = size, axis = 1, yAxis = 2, thicken = false, tile = false,
				lo = x - d / 2, hi = x + d / 2, shrink = 0.01, rail = true, round = true,
			})
		end
		-- (a part standing at every post, its middle x across and y up, along studs thick along the run, turned about the
		-- run by rot; left out near a buried or flared end like the posts, see emitBarrier)
		local function every(base: any, x: number, y: number, along: number, thicken: boolean, rot: any?)
			if S.PostSpacing > 0 then
				table.insert(repeats, {
					base = base, isModel = false, partCount = 1, x = x, y = y, rot = rot or CFrame.identity, thicken = thicken,
					spacing = S.PostSpacing, phase = S.PostSpacing / 2, back = along / 2, front = along / 2, post = true,
				})
			end
		end
		-- (an arm at every post from (x0, y0) straight up, then curving over toward the road (a quarter circle in three
		-- pieces) to (x1, y1), where a round rail sits on it, and on straight if the curve is cut short)
		local function arm(x0: number, y0: number, x1: number, y1: number, thick: number)
			local R = math.max(math.min(x0 - x1, y1 - y0), 0)
			local function bar(a: any, b: any)
				local v = b - a
				if v.Magnitude >= 0.02 then
					every(part("Bracket", Vector3.new(v.Magnitude + thick * 0.6, thick, thick), "PostMaterial", S.PostColor),
						(a.X + b.X) / 2, (a.Y + b.Y) / 2, thick, false, CFrame.Angles(0, 0, math.atan2(v.Y, v.X)))
				end
			end
			local c = Vector2.new(x0 - R, y1 - R)
			bar(Vector2.new(x0, y0), Vector2.new(x0, y1 - R))
			for k = 1, 3 do
				local a0, a1 = math.rad(30 * (k - 1)), math.rad(30 * k)
				bar(c + Vector2.new(math.cos(a0), math.sin(a0)) * R, c + Vector2.new(math.cos(a1), math.sin(a1)) * R)
			end
			bar(Vector2.new(x0 - R, y1), Vector2.new(x1, y1))
		end
		-- blockouts: the beams that far out toward the road (the rest of the barrier where it was), a block behind each
		local blocked = S.GuardrailBlockouts and (style == "W-Beam" or style == "Thrie-Beam" or style == "Double Rail"
			or style == "Thrie-Beam With Top Rail")
		local b = if blocked then 0.45 else 0
		local postW, postX, postTop, lo, hi = 0.45, 0.125, h - 0.15, -0.45, 0.35
		local arms: any = nil
		local plates = false
		if style == "Cable" then
			local c = 0.16
			local band = math.clamp(depth(math.max(0.6, h * 0.4)), 0, math.max(h - c - 0.2, 0))
			for k = 0, (if band >= 2 * c then 2 else 0) do
				rail(-0.08, c, h - band * k / 2, c)
			end
			postW, postX, postTop, lo, hi = 0.2, 0.1, h, -0.16, 0.2
		elseif style == "Box Beam" then
			local bb = depth(math.max(0.5, h * 0.25))
			local w = math.min(bb, 0.8)
			rail(-0.1 - w / 2, w, h, bb)
			lo = -0.1 - w
		elseif style == "Double Rail" then
			local r = depth(math.max(0.35, h * 0.2))
			rail(-0.275 - b, 0.35, h, r)
			-- (the second under it where it clears the road)
			if h - 3 * r >= 0.1 then
				rail(-0.275 - b, 0.35, h - 2 * r, r)
			end
		elseif style == "Thrie-Beam With Top Rail" then
			-- (the beam lower, its posts stopping under its top; the round rail at the top over the beam, on the arms)
			local d = math.clamp(h * 0.11, 0.25, 0.5)
			local beamTop = h * 0.62
			rail(-0.275 - b, 0.35, beamTop, math.min(depth(math.max(0.8, h * 0.3)), math.max(beamTop - 0.15, 0.3)))
			tube(-0.275 - b, d, h - d / 2)
			postTop = math.max(beamTop - 0.15, 0.2)
			arms = { postX, postTop, -0.275 - b, h - d + 0.05, 0.16 }
		elseif style == "Multi-Rail" then
			-- (as many rails as fit, each its depth and a little more apart, down from the top; rectangular posts on plates)
			local r = depth(math.max(0.3, h * 0.11))
			local n = math.clamp(math.floor((h - 0.3) / (2.2 * r)) + 1, 2, 5)
			for k = 0, n - 1 do
				local top = h - k * 2.2 * r
				if k == 0 or top - r >= 0.1 then
					rail(-0.2, 0.3, top, r)
				end
			end
			postW, postX, postTop, lo, hi = 0.35, 0.125, h - 0.05, -0.35, 0.525
			plates = true
		elseif style == "Tube On Parapet" then
			-- (the parapet as a concrete barrier is, its top about two thirds up; the rail along its road side, on brackets
			-- bolted to its top, instead of posts)
			local w, d = S.BarrierWidth, math.clamp(h * 0.16, 0.3, 0.6)
			local top = math.clamp(h * 0.62, 0.2, math.max(h - d - 0.2, 0.2))
			table.insert(strips, strip("Barrier", 0, w, top, top + sink, true, "BarrierMaterial", S.BarrierColor))
			local x = -w / 2 + d / 2 + 0.05
			tube(x, d, h - d / 2)
			local R = math.min(0.35, math.max(h - d - top - 0.1, 0))
			every(part("Bracket", Vector3.new(0.5, 0.08, 0.4), "PostMaterial", S.PostColor), x + R, top + 0.04, 0.4, false)
			arms = { x + R, top + 0.08, x, h - d + 0.05, 0.16 }
			postW, lo, hi = 0, -w / 2, w / 2
		else
			rail(-0.275 - b, 0.35, h, depth(if style == "Thrie-Beam" then math.max(0.8, h * 0.5) else math.max(0.5, h * 0.3)))
		end
		lo -= b
		if postW > 0 then
			every(part("Post", Vector3.new(postW, postTop + sink, postW), "PostMaterial", S.PostColor), postX,
				(postTop - sink) / 2, postW, true)
		end
		if plates then
			every(part("Post", Vector3.new(0.75, 0.12, 0.6), "PostMaterial", S.PostColor), 0.15, 0.06, 0.6, true)
		end
		if blocked then
			for _, s in table.clone(strips) do
				if s.rail and not s.round then
					every(part("Blockout", Vector3.new(b, math.min(s.size.Y * 0.8, 1.2), 0.35), nil, { 40, 40, 42 }),
						-0.1 - b / 2, s.y, 0.35, false)
				end
			end
		end
		if arms then
			arm(arms[1], arms[2], arms[3], arms[4], arms[5])
		end
		-- its open ends (see emitBarrier): an end post and a striped marker board; the rails sloping into the ground
		-- or bending away from the road over the last few studs (a parapet's round rail rounded off instead); or the
		-- rails rounded off
		local kindOfEnd = S.GuardrailEnds
		if style == "Tube On Parapet" and (kindOfEnd == "Buried" or kindOfEnd == "Flared") then
			kindOfEnd = "Cap"
		end
		local ends: any = nil
		if kindOfEnd ~= "None" then
			ends = {
				kind = kindOfEnd, cut = if kindOfEnd == "Buried" then h * 6 elseif kindOfEnd == "Flared" then h * 4.5 else 0,
				flare = h * 0.9, sink = sink, floor = -(T - 0.05),
			}
			if kindOfEnd == "Marker" then
				local boardH = math.max(h * 0.9, 1)
				local board = part("EndMarker", Vector3.new(1.6, boardH, 0.1), nil, { 245, 200, 30 })
				board.Material = Enum.Material.SmoothPlastic
				-- (yellow and black stripes across its face, as a hazard marker's: a gradient a stripe's width each colour)
				local gui = Instance.new("SurfaceGui")
				gui.Name = "Stripes"
				gui.Face = Enum.NormalId.Front
				gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				gui.PixelsPerStud = 40
				gui.LightInfluence = 1
				local face = Instance.new("Frame")
				face.Size = UDim2.fromScale(1, 1)
				face.BorderSizePixel = 0
				face.BackgroundColor3 = Color3.new(1, 1, 1)
				local stripes = Instance.new("UIGradient")
				local keys = {}
				for k = 0, 7 do
					local color = if k % 2 == 0 then Color3.fromRGB(245, 200, 30) else Color3.fromRGB(25, 25, 25)
					table.insert(keys, ColorSequenceKeypoint.new(if k == 0 then 0 else k / 8 + 0.002, color))
					table.insert(keys, ColorSequenceKeypoint.new(if k == 7 then 1 else (k + 1) / 8 - 0.002, color))
				end
				stripes.Color = ColorSequence.new(keys)
				stripes.Rotation = 45
				stripes.Parent = face
				face.Parent = gui
				gui.Parent = board
				ends.board, ends.boardBottom = board, 0.3
				ends.boardX = (lo + hi) / 2
				ends.post = part("Post", Vector3.new(math.max(postW, 0.3), 1, math.max(postW, 0.3)), "PostMaterial", S.PostColor)
				ends.postX, ends.postTop = if postW > 0 then postX else 0, 0.3 + boardH - 0.1
			elseif kindOfEnd == "Cap" then
				ends.cap = part("Guardrail", Vector3.one, "RailMaterial", S.RailColor, "Cylinder")
				ends.ball = part("Guardrail", Vector3.one, "RailMaterial", S.RailColor, "Ball")
			end
		end
		return {
			strips = strips, repeats = repeats, lo = lo, hi = hi, width = hi - lo, length = 1, pullBack = 3 * Tuning.LEVEL_STEP,
			inset = Tuning.LEVEL_STEP, ends = ends, rigid = true,
		}
	end
	local w = S.BarrierWidth
	return {
		strips = { strip("Barrier", 0, w, h, h + sink, true, "BarrierMaterial", S.BarrierColor) },
		repeats = {}, lo = -w / 2, hi = w / 2, width = w, length = 1, pullBack = 3 * Tuning.LEVEL_STEP, inset = Tuning.LEVEL_STEP,
		rigid = true,
	}
end

-- The sidewalk settings as a template for emitBarrier, laid along the road's edge: a slab from there out to the
-- Sidewalk Width, its top Curb Height above the road and reaching down through it to a level step above its bottom
-- (so the two bottoms never lie in one plane where the road's edge leans out under it; its side facing the road is the
-- curb), plus a curb strip of its own along the road when Curb Width is set. x across (+ = away from the road), y up
-- from the road surface. One part (two with a curb) per straight run. Detailed (Sidewalk Style): the curb's top edge on
-- the road side rounded (a cylinder along it over a strip a rounding lower: two parts more a run), the slab in tiles
-- Sidewalk Joints long a groove apart (over a thin plate, their floor: one part more a run), and ramp = the parts the
-- ramps at an intersection's corners are made from (see Plan2.cornerRamp). curb: how wide a curb strip of its own is (0: none).
local function sidewalkTemplate(): any
	local T, h, w = S.Thickness, S.CurbHeight, S.SidewalkWidth
	local depth = h + math.max(T - Tuning.LEVEL_STEP, 0.01)
	local bottom = h - depth
	local cw = math.clamp(S.CurbWidth, 0, w)
	if S.CurbMaterial == S.SidewalkMaterial and toColor(S.CurbColor) == toColor(S.SidewalkColor) then
		-- a curb looking just like the sidewalk is part of its slab (one part per run, no seam)
		cw = 0
	end
	local detailed = S.SidewalkStyle == "Detailed"
	-- (the rounding of the strip along the road, the curb's or without one the slab's; a groove's width and depth)
	local round = if detailed then math.clamp(S.CurbRounding, 0, math.min(h, if cw > 0 then cw else w) * 0.8) else 0
	round = if round >= 0.05 then round else 0
	local joints = if detailed and S.SidewalkJoints >= 1 then S.SidewalkJoints else 0
	local grooveW, grooveD = 0.12, math.min(0.06, h * 0.3)
	local strips = {}
	local function part(name: string, materialKey: string, color: any, shape: string?): any
		local p: any = Instance.new(if shape == "Wedge"
			then "WedgePart"
			elseif shape == nil and S.SidewalksAs == "MeshPart" then "MeshPart"
			else "Part")
		p.Name = name
		p.Anchored = true
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		Materials.paint(p, materialKey)
		p.Color = toColor(color)
		if shape == "Cylinder" then
			p.Shape = Enum.PartType.Cylinder
		end
		return p
	end
	-- a strip from x0 to x1 across, from bottom up to top (extra: what else it has, see emitBarrier)
	local function strip(name: string, x0: number, x1: number, materialKey: string, color: any, top: number, low: number, extra: any?)
		if x1 - x0 < 0.05 then
			return
		end
		local p = part(name, materialKey, color)
		local size = Vector3.new(x1 - x0, top - low, 1)
		p.Size = size
		local s: any = {
			base = p, x = (x0 + x1) / 2, y = (top + low) / 2, rot = CFrame.identity, size = size,
			axis = 3, yAxis = 2, thicken = true, tile = false, lo = x0, hi = x1,
		}
		for k, v in extra or {} do
			s[k] = v
		end
		table.insert(strips, s)
	end
	-- the slab from x0 to x1: in tiles a groove apart, with joints, over the grooves' floor (a hair in from its sides and
	-- short of its ends, more than a rounding is, so none of its faces lies in theirs)
	local function slab(name: string, x0: number, x1: number, materialKey: string, color: any)
		strip(name, x0, x1, materialKey, color, h, bottom, if joints > 0 then { tile = true, groove = grooveW } else nil)
		if joints > 0 then
			strip(name, x0 + 0.005, x1 - 0.005, materialKey, color, h - grooveD, h - grooveD - 0.1, { thicken = false, shrink = 0.02 })
		end
	end
	-- the strip along the road, out to x1: its top edge on the road side rounded (the rounding a cylinder along the run,
	-- its top flush with the strip's and its side with the face under it, which stops a rounding lower)
	local function edge(name: string, x1: number, materialKey: string, color: any, tiled: boolean)
		if round <= 0 then
			if tiled then
				slab(name, 0, x1, materialKey, color)
			else
				strip(name, 0, x1, materialKey, color, h, bottom)
			end
			return
		end
		strip(name, 0, round, materialKey, color, h - round, bottom)
		if tiled then
			slab(name, round, x1, materialKey, color)
		else
			strip(name, round, x1, materialKey, color, h, bottom)
		end
		local p = part(name, materialKey, color, "Cylinder")
		local size = Vector3.new(1, 2 * round, 2 * round)
		p.Size = size
		table.insert(strips, {
			base = p, x = round, y = h - round, rot = CFrame.Angles(0, math.pi / 2, 0), size = size, axis = 1, yAxis = 2,
			thicken = false, tile = false, lo = 0, hi = 2 * round, shrink = 0.01,
		})
	end
	if cw > 0 then
		slab("Sidewalk", cw, w, "SidewalkMaterial", S.SidewalkColor)
		edge("Curb", cw, "CurbMaterial", S.CurbColor, false)
	else
		edge("Sidewalk", w, "SidewalkMaterial", S.SidewalkColor, true)
	end
	-- the corners' ramps (see emitCorner): a wedge down to the road, a block under it, a tactile pad and its domes
	local ramp: any = nil
	if detailed and S.CornerRamps then
		ramp = {
			slope = part("CurbRamp", "SidewalkMaterial", S.SidewalkColor, "Wedge"), under = part("CurbRamp", "SidewalkMaterial", S.SidewalkColor),
			h = h, down = depth - h, w = w,
		}
		if S.TactilePaving == "Textured" or S.TactilePaving == "Domes" then
			for _, k in { "pad", "dome" } do
				if k == "pad" or S.TactilePaving == "Domes" then
					-- (the pad a block: a plain MeshPart brick with Sidewalks: MeshPart; the domes cylinders)
					local p: any = Instance.new(if k == "pad" and S.SidewalksAs == "MeshPart" then "MeshPart" else "Part")
					p.Name = "TactilePaving"
					p.Anchored, p.CanTouch, p.CanCollide, p.CanQuery, p.CastShadow = true, false, false, false, false
					p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
					p.Material = if k == "pad" and S.TactilePaving == "Textured" then Enum.Material.DiamondPlate else Enum.Material.SmoothPlastic
					p.Color = toColor(S.TactileColor)
					if k == "dome" then
						p.Shape = Enum.PartType.Cylinder
					end
					ramp[k] = p
				end
			end
		end
	end
	return {
		strips = strips, repeats = {}, lo = 0, hi = w, width = w, length = if joints > 0 then joints else 1, pullBack = Tuning.LEVEL_STEP,
		ramp = ramp, curb = cw,
	}
end

-- A platform part (Platform Material and Color, casting shadows like the road): a block (a plain MeshPart brick with
-- Platform: MeshPart), or shape "Wedge" or "Cylinder", its size set where it is placed.
local function platformPart(shape: string?): any
	local p: any = Instance.new(if shape == "Wedge"
		then "WedgePart"
		elseif shape == nil and S.PlatformAs == "MeshPart" then "MeshPart"
		else "Part")
	p.Name = "Platform"
	p.Anchored = true
	p.CanTouch = false
	p.CastShadow = S.RoadShadows
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	Materials.paint(p, "PlatformMaterial")
	p.Color = toColor(S.PlatformColor)
	if shape == "Cylinder" then
		p.Shape = Enum.PartType.Cylinder
	end
	return p
end

-- How far a platform's top reaches up into the road's slab, from its bottom (enough to stay in it where the road's own
-- pieces and the platform's meet a little differently).
local function platformOverlap(): number
	return math.min(0.25, S.Thickness / 2)
end

-- The Platform under a road as a template for emitBarrier along a line: one slab spanning lo..hi across it (+ = its
-- right), its top rise (default platformOverlap()) up into the road's slab, down to Platform Depth below the road's
-- bottom.
local function platformTemplate(lo: number, hi: number, rise: number?): any
	local T, k = S.Thickness, rise or platformOverlap()
	local height = math.max(k + math.max(S.PlatformDepth, 0.05), 0.05)
	local size = Vector3.new(hi - lo, height, 1)
	local p = platformPart()
	p.Size = size
	return {
		strips = {
			{
				base = p, x = (lo + hi) / 2, y = -(T - k) - height / 2, rot = CFrame.identity, size = size,
				axis = 3, yAxis = 2, thicken = false, tile = false, lo = lo, hi = hi, whole = true,
			},
		},
		repeats = {}, lo = lo, hi = hi, width = hi - lo, length = 1, pullBack = 2 * Tuning.LEVEL_STEP, levelStep = 0.01, fixed = true,
		overreach = 2 * Tuning.LEVEL_STEP,
	}
end

-- A platform's strip along a road's edge, out w from it under a sidewalk and the overhang (as a template for
-- emitBarrier along the edge, + = away from the road), its top and bottom as platformTemplate's.
local function platformEdgeTemplate(w: number, rise: number?, under: number?): any
	local T, k = S.Thickness, rise or platformOverlap()
	local height = math.max(k + math.max(S.PlatformDepth, 0.05), 0.05)
	-- (under: how far it reaches in under the road from its edge too)
	local lo = -(under or 0)
	local size = Vector3.new(w - lo, height, 1)
	local p = platformPart()
	p.Size = size
	return {
		strips = {
			{
				base = p, x = (lo + w) / 2, y = -(T - k) - height / 2, rot = CFrame.identity, size = size,
				axis = 3, yAxis = 2, thicken = false, tile = false, lo = lo, hi = w, whole = true,
			},
		},
		repeats = {}, lo = lo, hi = w, width = w - lo, length = 1, pullBack = 2 * Tuning.LEVEL_STEP, levelStep = 0.01, fixed = true,
		overreach = 2 * Tuning.LEVEL_STEP,
	}
end

-- Which barriers the road has: edge barriers (either side), a median barrier (two-way), any.
local function edgeBarriersOn(): boolean
	return S.LeftBarrier or S.RightBarrier
end

local function medianBarrierOn(): boolean
	return S.MedianBarrier and S.TwoWay
end

local function barriersOn()
	return edgeBarriersOn() or medianBarrierOn()
end

-- The widths of the barriers in use, as laneLayout takes them: the edge barriers' and the median barrier's (nil where
-- there are none).
local function barrierWidths(): (number?, number?)
	local edge = if edgeBarriersOn() then barrierTemplate().width else nil
	local median = if medianBarrierOn() then barrierTemplate(true).width else nil
	return edge, median
end

return {
	barrierTemplate = barrierTemplate,
	sidewalkTemplate = sidewalkTemplate,
	platformPart = platformPart,
	platformOverlap = platformOverlap,
	platformTemplate = platformTemplate,
	platformEdgeTemplate = platformEdgeTemplate,
	barriersOn = barriersOn,
	edgeBarriersOn = edgeBarriersOn,
	medianBarrierOn = medianBarrierOn,
	barrierWidths = barrierWidths,
}
