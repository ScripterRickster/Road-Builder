--[[
	OwnGear: Models of your own for what stands beside tracks and at level crossings (see OwnModels): masts and tram poles
	(mast), signals (signal), what stands at a crossing (sign, gate) and buffer stops (buffer). Each stands as a model of its
	own does, and then does what the piece it's in place of does:

	Lamps are parts named for their color - a signal's Red, Yellow and Green; a crossing's Red1 and Red2 (they flash in turn)
	and Amber - or ones with the attributes the built-in ones have (Aspect; Lamp and Phase). They take the color and glow of the
	built-in ones, any light in them going on and off with them. What moves is a Model (or part) in it named Arm: a gate's boom,
	made lowered, and a semaphore's arm, made level. It turns about its pivot, or, where that was left in its middle, about its
	end nearer the post. A gate's is made as long as the road asks for.
]]

local Config = require(script.Parent.Config)
local Mirror = require(script.Parent.Mirror)
local OwnModels = require(script.Parent.OwnModels)
local TemplateAnalysis = require(script.Parent.TemplateAnalysis)

local toColor = Config.toColor
local bounds = TemplateAnalysis.bounds

local OwnGear: any = {}

local PLASTIC, NEON = Enum.Material.SmoothPlastic, Enum.Material.Neon

--------------------------------------------------------------------------------
-- Lamps and arms
--------------------------------------------------------------------------------

-- The color a part is named for (one of `colors`: { red = what it's called, ... }), if it is, and which of two it is by a number
-- or a letter at its end (1 or A, 2 or B). numbered: one named just Red counts only with one.
local function named(p: any, colors: any, numbered: boolean?): (string?, number?)
	local key = string.gsub(string.lower(p.Name), "[^%w]", "")
	for word, kind in colors do
		for _, form in { word, word .. "light", word .. "lamp", word .. "lens", "light" .. word, "lamp" .. word } do
			if string.sub(key, 1, #form) == form then
				local tail = string.sub(key, #form + 1)
				if tail == "" and not (numbered and form == "red") then
					return kind, nil
				elseif tail == "a" or tail == "b" then
					return kind, if tail == "a" then 1 else 2
				elseif string.find(tail, "^%d+$") then
					return kind, ((tonumber(tail) or 1) - 1) % 2 + 1
				end
			end
		end
	end
	return nil, nil
end

local SIGNAL = { red = "Red", yellow = "Yellow", amber = "Yellow", green = "Green" }
local CROSSING = { red = "Red", amber = "Amber", yellow = "Amber" }

-- Lamp p lit or dark, in colors look ({ dark, lit }).
local function light(p: any, look: any, on: boolean)
	p.Color = toColor(look[if on then 2 else 1])
	p.Material = if on then NEON else PLASTIC
	for _, d in p:GetDescendants() do
		if d:IsA("Light") then
			d.Enabled = on
		end
	end
end

-- A signal's lamps in copy: each given its Aspect, showing `showing`. Returns how many there are.
local function signalLamps(copy: any, showing: string, looks: any): number
	local count = 0
	for _, p in copy:GetDescendants() do
		if p:IsA("BasePart") then
			local aspect = p:GetAttribute("Aspect") or named(p, SIGNAL)
			if looks[aspect] then
				p:SetAttribute("Aspect", aspect)
				light(p, looks[aspect], aspect == showing)
				count += 1
			end
		end
	end
	return count
end

-- A crossing's lamps in copy, by frame `frame`: each given its Lamp and Phase (two of a kind without numbers: the left one
-- first), dark or lit; looks: theirs (see CrossingGear's LAMPS). Returns how many there are.
local function crossingLamps(copy: any, frame: any, lit: boolean, looks: any): number
	local found = {}
	for _, p in copy:GetDescendants() do
		if p:IsA("BasePart") then
			local kind, phase = p:GetAttribute("Lamp"), tonumber(p:GetAttribute("Phase"))
			if not kind then
				kind, phase = named(p, CROSSING, true)
			end
			if looks[kind] then
				table.insert(found, { part = p, kind = kind, phase = phase, x = (frame:PointToObjectSpace(p.Position)).X })
			end
		end
	end
	table.sort(found, function(a: any, b: any): boolean
		return a.x < b.x
	end)
	local turn = 0
	for _, l in found do
		if l.kind == "Amber" then
			l.phase = 0
		elseif not l.phase then
			l.phase = turn % 2 + 1
			turn += 1
		end
		l.part:SetAttribute("Lamp", l.kind)
		l.part:SetAttribute("Phase", l.phase)
		light(l.part, looks[l.kind], lit and l.kind == "Red")
	end
	return #found
end

-- Own's arm, by F: { hinge, way (1: it reaches to +x from there, -1: to -x), tip (how far) }; nil: it has none.
local function armOf(own: any): any
	if own.arm == nil then
		own.arm = false
		local arm: any = own.model:FindFirstChild("Arm", true)
		local parts = {}
		if arm and arm:IsA("BasePart") then
			parts = { arm }
		elseif arm and arm:IsA("Model") then
			for _, d in arm:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(parts, d)
				end
			end
		end
		if #parts > 0 then
			local inv = own.F:Inverse()
			local lo: any, hi: any = nil, nil
			for _, p in parts do
				local a, b = bounds(inv * p.CFrame, p.Size)
				lo, hi = if lo then lo:Min(a) else a, if hi then hi:Max(b) else b
			end
			local q, mid = inv * arm:GetPivot().Position, (lo + hi) / 2
			if math.abs(q.X - mid.X) < 0.15 * (hi.X - lo.X) then
				q = Vector3.new(if math.abs(lo.X) < math.abs(hi.X) then lo.X else hi.X, mid.Y, mid.Z)
			end
			local way = if hi.X - q.X >= q.X - lo.X then 1 else -1
			own.arm = { hinge = q, way = way, tip = math.max(if way > 0 then hi.X - q.X else q.X - lo.X, 0.1) }
		end
	end
	return own.arm or nil
end

-- The arm in copy, as a Model right in it, with a hinge (a part nothing shows of, its x the way the frame's is) at `at`.
local function armIn(copy: any, at: any): (any, any)
	local arm: any = copy:FindFirstChild("Arm", true)
	if arm:IsA("BasePart") then
		local model = Instance.new("Model")
		model.Name = "Arm"
		arm.Name = "Boom"
		arm.Parent = model
		arm = model
	end
	arm.Parent = copy
	local hinge: any = Instance.new("Part")
	hinge.Name = "Hinge"
	hinge.Anchored, hinge.CanCollide, hinge.CanTouch, hinge.CanQuery, hinge.CastShadow = true, false, false, false, false
	hinge.Transparency = 1
	hinge.Size = Vector3.one * 0.2
	hinge.CFrame = at
	return arm, hinge
end

--------------------------------------------------------------------------------
-- Beside tracks and streets
--------------------------------------------------------------------------------

-- A mast or a pole of your own, into kit K's parent (counted in it): at q (in plan) from y0 to y1 up, its front `toward` (level).
-- Returns how far its pole's face on that side is from its middle.
function OwnGear.mast(K: any, own: any, q: any, toward: any, y0: number, y1: number): number
	local at = Vector3.new(q.X, y0, q.Z)
	local _, made = OwnModels.stand(K.parent, own, CFrame.lookAt(at, at + toward), { tall = y1 - y0 })
	K.made += made
	if not own.face then
		-- (the front of what reaches most of the way up it)
		local face = -math.huge
		for _, b in own.boxes do
			if b.seen and b.hi.Y > 0.75 * own.hi.Y and b.lo.Y < 0.5 * own.hi.Y then
				face = math.max(face, -b.lo.Z)
			end
		end
		own.face = if face > -math.huge then math.clamp(face, 0.02, 3) else 0.3
	end
	return own.face
end

-- What a signal of your own takes up, as one of Trackside's STYLES says it; hand: the side of the track it's on, as its driver
-- sees it (1: right).
function OwnGear.signalStyle(own: any, hand: number, height: number): any
	return {
		tall = own.hi.Y - height, near = math.max(if hand > 0 then own.hi.X else -own.lo.X, 0.2),
		far = math.max(if hand > 0 then -own.lo.X else own.hi.X, 0.2),
	}
end

-- A signal of your own into parent, standing in `frame` (its front to -z, what the driver sees), showing `showing`: turned: how
-- far up a semaphore's arm stands for that, in degrees; looks: its lamps' (see Trackside's LAMPS); number: for its texts.
-- Returns its Model and part count.
function OwnGear.signal(parent: any, own: any, frame: any, showing: string, turned: number, looks: any, number: string): (any, number)
	local copy, made = OwnModels.stand(parent, own, frame)
	OwnModels.fill(copy, { number = number })
	local info = armOf(own)
	if signalLamps(copy, showing, looks) == 0 and not info then
		OwnModels.note(string.format("Signal model '%s' has no parts named Red, Yellow or Green, and no Arm: nothing on it changes.", own.name))
	end
	if info then
		-- (built mirrored it's the other way round till it's mirrored back: see Mirror)
		local flip = if Mirror.active then -1 else 1
		local at = frame * CFrame.new(flip * info.hinge.X, info.hinge.Y, info.hinge.Z)
		local arm, hinge = armIn(copy, at)
		hinge.Parent = arm
		arm.PrimaryPart = hinge
		arm:PivotTo(at * CFrame.Angles(0, 0, math.rad(turned) * info.way * flip))
		arm:SetAttribute("Turned", turned)
		arm:SetAttribute("Way", info.way)
		made += 1
	end
	return copy, made
end

-- A buffer stop of your own into parent, its back at the end of the track: frame there on its bed, what a train runs into to -z.
-- Returns its part count.
function OwnGear.buffer(parent: any, own: any, frame: any): number
	local at = if own.pivoted then CFrame.identity else CFrame.new(-(own.lo.X + own.hi.X) / 2, 0, -own.hi.Z)
	local _, made = OwnModels.stand(parent, own, frame * at)
	return made
end

--------------------------------------------------------------------------------
-- At level crossings
--------------------------------------------------------------------------------

-- What stands by the road at a crossing, or on the way up to one, into parent: in `frame` (its front to -z, to the traffic), the
-- ground `down` studs under it; its lamps lit or not (lights: whether there are to be any; looks: see crossingLamps). Returns
-- its part count.
function OwnGear.sign(parent: any, own: any, frame: any, down: number, lights: boolean, lit: boolean, looks: any): number
	local copy, made = OwnModels.stand(parent, own, frame, {
		ground = function(): number
			return frame.Position.Y - down
		end,
	})
	if crossingLamps(copy, frame, lit, looks) == 0 and lights then
		OwnModels.note(string.format("Crossing Sign model '%s' has no lamps (parts named Red1 and Red2): nothing on it flashes.", own.name))
	end
	return made
end

-- A gate of your own into parent, in `frame` (x in over the road, its front to -z), as CrossingGear's own: its arm reaching
-- `length` in, lowered or raised (how far up that is, in degrees: raised), its lamps lit or dark (looks). Returns its part count.
function OwnGear.gate(parent: any, own: any, frame: any, down: number, length: number, lowered: boolean, raised: number, looks: any): number
	local info = armOf(own)
	-- (its arm to the road's middle, whichever way round it was made)
	local at = if info and info.way < 0 then frame * CFrame.Angles(0, math.pi, 0) else frame
	local copy, made = OwnModels.stand(parent, own, at, {
		mirrored = true,
		ground = function(): number
			return frame.Position.Y - down
		end,
	})
	copy.Name = "Gate"
	crossingLamps(copy, frame, lowered, looks)
	if not info then
		OwnModels.note(string.format("Gate model '%s' has nothing named Arm in it (a Model or a part): it can't move, or reach across the road.", own.name))
		return made
	end
	-- (the hinge's x: in over the road)
	local h = info.hinge * info.way
	local pivot = frame * CFrame.new(h.X, info.hinge.Y, h.Z)
	local arm, hinge = armIn(copy, pivot)
	hinge.Parent = copy
	copy.PrimaryPart = hinge
	-- (as long as it takes: what's out along it moved and made longer by as much, what's behind its hinge left)
	local k = math.max((length - h.X) / info.tip, 0.05)
	for _, p in arm:GetDescendants() do
		if p:IsA("BasePart") then
			local rel = pivot:ToObjectSpace(p.CFrame)
			local lo, hi = bounds(rel, p.Size)
			if hi.X > 0.05 then
				local axis: number? = nil
				for i, v in { rel.XVector, rel.YVector, rel.ZVector } do
					axis = if math.abs(v.X) > 0.999 then i else axis
				end
				local plain = p:IsA("MeshPart") or p:IsA("PartOperation") or (p.ClassName == "Part" and (p.Shape == Enum.PartType.Block or (p.Shape == Enum.PartType.Cylinder and axis == 1)))
				local x = rel.X
				if axis and plain and hi.X - lo.X > 0.6 then
					local a, b = math.min(lo.X, 0) + math.max(lo.X, 0) * k, hi.X * k
					local s = p.Size
					p.Size = Vector3.new(if axis == 1 then b - a else s.X, if axis == 2 then b - a else s.Y, if axis == 3 then b - a else s.Z)
					x = (a + b) / 2
				elseif x > 0 then
					x *= k
				end
				p.CFrame = pivot * (rel + Vector3.new(x - rel.X, 0, 0))
			end
		end
	end
	arm.PrimaryPart = nil
	arm.WorldPivot = pivot
	arm:PivotTo(pivot * CFrame.Angles(0, 0, math.rad(if lowered then 0 else raised)))
	copy:SetAttribute("Side", if Mirror.active then -1 else 1)
	copy:SetAttribute("Raised", raised)
	return made + 1
end

return OwnGear
