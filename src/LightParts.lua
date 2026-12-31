--[[
	LightParts: What traffic lights are built of (see TrafficLights): their poles, arms and cables, the lights themselves (head), bike signals
	(bike), pedestrian signals (walk) with their push buttons (button), the control box (box) and signs with the roads' names (street). All of it
	plain parts, no meshes or images; a light measures what the user's own system's does: a housing with three round lamps, a visor of three
	thin boxes over each, a backplate round them, and on an arrow light a black lens behind each arrow. A bike signal is a smaller one, with a
	bicycle on each of its black lenses.

	A light has a frame of its own: its middle where the arm it hangs from runs behind it, its front to -z (what its traffic sees), x to
	that traffic's left, y up. What lights up has the attribute Lamp (Red, Yellow, Green) and is named for its color, as that system looks
	for them; the rest is named from Config.LIGHTS.PIECES. With Light Models: SR Studios, SR Studios' own models stand there instead (see
	LightModels, LightParts.model), as they are but for what the settings say of them; what's plain parts here has their measures. A light, an
	arrow light, a bike signal, a pedestrian signal and the control box can each be a model of your own (see OwnModels): its lamps are the parts
	named Red, Yellow and Green, a pedestrian signal's the parts named Walk and DWalk.

	With one of the world's Light Models (see SignalStyles) they're built as that says (styled), of SR Studios' lenses and visors where those can be had:
	each lamp has the colors it takes, lit and dark, in its attributes Lit and Dark, and its Model has that style's name as its attribute Look.
]]

local Config = require(script.Parent.Config)
local CustomMaterials = require(script.Parent.CustomMaterials)
local LightModels = require(script.Parent.LightModels)
local Mirror = require(script.Parent.Mirror)
local OwnModels = require(script.Parent.OwnModels)
local SignalStyles = require(script.Parent.SignalStyles)

local S = Config.S
local toColor = Config.toColor
local Materials = CustomMaterials.Materials

local LightParts: any = {}

local PLASTIC, NEON, METAL, CONCRETE = Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Metal, Enum.Material.Concrete
-- (a lamp's color, dark and lit)
local LAMPS = {
	Red = { { 84, 22, 24 }, { 255, 44, 38 } }, Yellow = { { 92, 74, 18 }, { 255, 190, 36 } }, Green = { { 16, 70, 42 }, { 40, 255, 130 } },
}
LightParts.LAMPS = LAMPS
local ORDER = { "Red", "Yellow", "Green" }
local BLACK, WHITE, PAD, SILVER = { 16, 16, 18 }, { 240, 240, 237 }, { 160, 158, 152 }, { 172, 176, 180 }
local SIGN, HAND, WALKER, STAND, GO = { 0, 98, 62 }, { 255, 118, 34 }, { 236, 246, 255 }, { 255, 58, 48 }, { 60, 255, 138 }

-- a light's measures: its backplate, its housing (how far that lies behind the plate's middle, and under it), how far apart its lamps are, how
-- big, how far out a visor reaches and how far round its lamp it is
local PLATE, HOUSING = Vector3.new(2.443, 5.375, 0.083), Vector3.new(1.159, 4.587, 0.479)
local BEHIND, UNDER, APART, LAMP, VISOR, ROUND = 0.255, -0.071, 1.475, 1.29, 1.353, 0.7
-- (its housing's back; and a pedestrian signal: how big, how big each of its two faces is)
local BACK = BEHIND + HOUSING.Z / 2
local WALK, FACE = Vector3.new(1.3, 2.46, 0.5), 1.05
LightParts.BACK, LightParts.BEHIND, LightParts.VISOR, LightParts.WALK = BACK, BEHIND, VISOR, WALK
-- (SR Studios' poles and arms: how thick, what color)
LightParts.MAST, LightParts.BOOM = 1.225, 0.875
local THEIR_METAL = { 173, 173, 173 }
-- (a bike signal: how big it is beside a light for cars, how far before its middle its lenses' front is, and how far out from there its hoods reach; the
-- bicycle on each lens, seen from its side, riding to its traffic's left: its wheels' middles and how big they are, outside and inside; and its frame,
-- each bar from one point to another, how thick)
local SMALL, LENS, HOOD = 0.63, 0.24, 0.5
local WHEEL, TIRE, RIM = Vector3.new(0.205, -0.085, 0), 0.316, 0.206
local FRAME = {
	{ 0.205, -0.085, 0.105, 0.2, 0.05 }, { 0.17, 0.205, 0.06, 0.205, 0.05 }, { 0.125, 0.08, -0.03, -0.09, 0.05 }, { -0.03, -0.09, -0.097, 0.16, 0.05 },
	{ -0.03, 0.165, -0.165, 0.165, 0.055 }, { -0.205, -0.085, -0.08, 0.09, 0.05 },
}

--------------------------------------------------------------------------------
-- Whose models
--------------------------------------------------------------------------------

-- (which of SR Studios' models each kind of piece is; and those that have been given out: [own] = its name)
local THEIRS = { TrafficLight = "Light", ArrowLight = "Arrow", BikeSignal = "Bike", WalkSignal = "Walk", LightWarning = "Warning", LightBox = "Box" }
local theirs: any = setmetatable({}, { __mode = "k" })
-- (in a light of theirs: its backplate, and the visor over each lamp, by their names in it)
local THEIR_PLATE, THEIR_VISORS = "Cube", { ["Cube.001"] = true, ["Cube.002"] = true, ["Cube.003"] = true }

-- SR Studios' piece `name` (see LightModels), where settings `set` ask for those and it can be had; nil: it's built of plain parts. (Sets built before there
-- were any have no such setting: those stay as they are.)
function LightParts.their(name: string, set: any): any
	local style = SignalStyles.of(set.LightsModels)
	local own = if set.LightsModels == "SR Studios" or (style and style.theirs) then LightModels.get(name) else nil
	if own then
		theirs[own] = name
	end
	return own
end
-- The model the pieces of `kind` (see Config.RAIL.MODELS) are, by settings `set`: one of your own; else SR Studios'; nil: they're built of plain parts.
function LightParts.model(kind: string, set: any): any
	local own = OwnModels.of(kind, set)
	if own or (kind == "ArrowLight" and OwnModels.of("TrafficLight", set)) then
		-- (an arrow light has your own light's looks too)
		return own
	end
	return LightParts.their(THEIRS[kind], set)
end
-- Stands one of those as OwnModels.stand does; one of SR Studios' has the attribute Look (what LightScript knows them by: it leaves their colors be).
function LightParts.stand(parent: any, own: any, frame: any, o: any?): any
	local model = OwnModels.stand(parent, own, frame, o)
	if theirs[own] then
		model:SetAttribute("Look", if SignalStyles.of(S.LightsModels) then S.LightsModels else "SR Studios")
	end
	return model
end
-- Whether built one `model` has that attribute: SR Studios' own, a style's (see SignalStyles), or one of yours made from an example of those.
function LightParts.looksTheirs(model: any): boolean
	local look = model:GetAttribute("Look")
	return look == "SR Studios" or SignalStyles.of(look) ~= nil
end
-- Whether `own` (see there) is one of SR Studios'.
function LightParts.isTheirs(own: any): boolean
	return own ~= nil and theirs[own] ~= nil
end

--------------------------------------------------------------------------------
-- Pieces
--------------------------------------------------------------------------------

-- Part `name` into parent, `size` big at cf; look: { color, material, variant }; solid: one can walk into it.
local function piece(parent: any, name: string, size: any, cf: any, look: any, solid: boolean?, shape: any?): any
	local p: any = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanTouch, p.CanCollide = false, solid == true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Size = Vector3.new(math.max(size.X, 0.05), math.max(size.Y, 0.05), math.max(size.Z, 0.05))
	p.CFrame = cf
	p.Color = toColor(look[1])
	p.Material = look[2] or PLASTIC
	if look[3] and look[3] ~= "" then
		p.MaterialVariant = look[3]
	end
	p.Parent = parent
	return p
end
LightParts.piece = piece

-- A round one from a to b, d across.
function LightParts.tube(parent: any, name: string, a: any, b: any, d: number, look: any, solid: boolean?): any
	local v = b - a
	local x = v.Unit
	local z = x:Cross(if math.abs(x.Y) < 0.99 then Vector3.yAxis else Vector3.xAxis).Unit
	return piece(parent, name, Vector3.new(v.Magnitude, d, d), CFrame.fromMatrix((a + b) / 2, x, z:Cross(x).Unit, z), look, solid, Enum.PartType.Cylinder)
end

-- A square one from a to b, w wide and h high.
function LightParts.bar(parent: any, name: string, a: any, b: any, w: number, h: number, look: any, solid: boolean?): any
	local v = b - a
	return piece(parent, name, Vector3.new(w, h, v.Magnitude), CFrame.lookAt((a + b) / 2, b, if math.abs(v.Unit.Y) < 0.99 then Vector3.yAxis
		else Vector3.xAxis), look, solid)
end

-- The looks a set's pieces have by its settings (those in force): poles, heads, and the models of your own there are.
function LightParts.look(set: any): any
	local material, variant = Materials.forKey("LightsPoleMaterial")
	local style = SignalStyles.of(set.LightsModels)
	-- (their own metal, and a style's own colors, unless those were given another color)
	local function color(key: string, its: any?): any
		local now, was = S[key], Config.DEFAULTS[key]
		return if its and now[1] == was[1] and now[2] == was[2] and now[3] == was[3] then its else now
	end
	local metal = color("LightsPoleColor", if style and style.pole then style.pole elseif LightParts.their("Light", set) then THEIR_METAL else nil)
	return {
		style = style, pole = { metal, material, variant }, head = { color("LightsHeadColor", if style then style.color else nil), PLASTIC }, foot = { PAD, CONCRETE }, cable = { { 40, 41, 43 }, METAL },
		own = {
			light = LightParts.model("TrafficLight", set), arrow = LightParts.model("ArrowLight", set), walk = LightParts.model("WalkSignal", set),
			box = LightParts.model("LightBox", set), bike = if set.LightsBike == true then LightParts.model("BikeSignal", set) else nil,
			street = LightParts.their("Street", set), base = LightParts.their("PoleBase", set), cap = LightParts.their("PoleCap", set),
			tip = LightParts.their("PoleEnd", set), ring = LightParts.their("PoleRing", set),
		},
	}
end

-- (what's metal in a piece of theirs in the material the set's poles are of; colored: in their color too, if they've been given another than theirs)
local function metalAs(model: any, look: any, colored: boolean)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Material == METAL then
			p.Material = look.pole[2]
			p.MaterialVariant = look.pole[3] or ""
			if colored and look.pole[1] ~= THEIR_METAL then
				p.Color = toColor(look.pole[1])
			end
		end
	end
end
-- What goes with a pole or an arm of theirs (own: its base, its cap, an arm's end, the ring a light hangs by) into parent, in frame cf, in the metal the
-- poles are of; name: what it's called.
function LightParts.fitting(parent: any, name: string, own: any, cf: any, look: any, o: any?): any
	local model = LightParts.stand(parent, own, cf, o)
	model.Name = name
	model:SetAttribute("Look", nil)
	metalAs(model, look, name ~= "LightRing")
	return model
end
-- SR Studios' warning sign `model` in the set's colors: its metal as the poles', its housing as the lights'.
function LightParts.dress(model: any, look: any)
	metalAs(model, look, true)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Material == PLASTIC and p:GetAttribute("Lamp") == nil then
			p.Color = toColor(look.head[1])
		end
	end
end

-- (the color lamp p has of its own, lit or dark: what LightScript gives it; nil: none)
local function ownColor(p: any, on: boolean): any
	local color = p:GetAttribute(if on then "Lit" else "Dark")
	return if typeof(color) == "Color3" then color else nil
end
-- Lamp p in the colors style `style` has for a `kind` one.
local function colored(p: any, kind: string, style: any)
	p:SetAttribute("Dark", toColor(style.lamps[kind][1]))
	p:SetAttribute("Lit", toColor(style.lamps[kind][2]))
end
-- Lamp p lit or dark, any light in it with it.
local function light(p: any, kind: string, on: boolean)
	p.Color = ownColor(p, on) or toColor(LAMPS[kind][if on then 2 else 1])
	p.Material = if on then NEON else PLASTIC
	for _, d in p:GetDescendants() do
		if d:IsA("Light") then
			d.Enabled = on
		end
	end
end

--------------------------------------------------------------------------------
-- Lights
--------------------------------------------------------------------------------

-- How far a light reaches from its middle, as it hangs: { side, up, down }; flat: its lamps lie side by side; own: a model of your own (then front and
-- back too).
function LightParts.reach(flat: boolean, plates: boolean, own: any?): any
	-- (SR Studios' light has the built-in one's measures: that was built to them)
	if own and not theirs[own] then
		local z = if own.pivoted then 0 else math.min(BACK - own.hi.Z, -(own.lo.Z + own.hi.Z) / 2)
		local front, back = math.max(-own.lo.Z - z, 0.1), math.max(own.hi.Z + z, 0.1)
		if own.pivoted then
			return { side = math.max(own.hi.X, -own.lo.X, 0.1), up = math.max(own.hi.Y, 0.1), down = math.max(-own.lo.Y, 0.1), front = front, back = back }
		end
		local high = (own.hi.Y - own.lo.Y) / 2
		return { side = own.long / 2, up = high, down = high, front = front, back = back }
	end
	-- (theirs has visors all round its lamps: a little more room under those, where the road rises before it)
	local across = if plates then PLATE.X / 2 elseif own then ROUND + 0.15 else ROUND + 0.05
	local along = if plates then PLATE.Y / 2 else HOUSING.Y / 2 - UNDER
	return if flat then { side = along, up = across, down = across } else { side = across, up = along, down = along }
end

-- How far a bike signal reaches from its middle: { side, up, down, front, back }, and how far over that each of its lamps is (lamps); own: a model of
-- your own.
function LightParts.bikeReach(plates: boolean, visors: boolean, own: any?): any
	if own and theirs[own] then
		local r = LightParts.bikeReach(plates, visors, nil)
		-- (its visors reach a little further out)
		r.front = if visors then 0.86 else 0.3
		return r
	elseif own then
		local r = LightParts.reach(false, plates, own)
		local z = if own.pivoted then 0 else math.min(BACK * SMALL - own.hi.Z, -(own.lo.Z + own.hi.Z) / 2)
		r.front, r.back, r.lamps = math.max(-own.lo.Z - z, 0.1), math.max(own.hi.Z + z, 0.1), { 0, r.up / 2, -r.down / 2 }
		return r
	end
	local up = (if plates then PLATE.Y / 2 else HOUSING.Y / 2 - UNDER) * SMALL
	return {
		side = if plates then PLATE.X / 2 * SMALL else LAMP / 2 * SMALL + 0.05, up = up, down = up, front = LENS + (if visors then HOOD else 0.08),
		back = BACK * SMALL, lamps = { 0, APART * SMALL, -APART * SMALL },
	}
end

-- The color (see LAMPS) a part of a model of your own lights up in: its attribute's, or what it's named for (Red, YellowLight, lgreen, ...).
local WORDS = { red = "Red", yellow = "Yellow", amber = "Yellow", green = "Green" }
local function colorOf(p: any): string?
	for _, name in { "Lamp", "Aspect" } do
		local given = p:GetAttribute(name)
		if LAMPS[given] then
			return given
		end
	end
	local key = string.gsub(string.lower(p.Name), "[^%a]", "")
	for _, word in { "light", "lamp", "lens", "arrow", "left", "right" } do
		key = string.gsub(key, word, "")
	end
	return WORDS[key] or WORDS[string.match(key, "^[lr](%a+)$") or ""]
end
-- (whether a model of yours for an arrow light points right: its green lamp says so, rgreen; else it points left)
local function pointsRight(own: any): boolean
	for _, p in own.model:GetDescendants() do
		local key = string.lower(p.Name)
		if p:IsA("BasePart") and colorOf(p) == "Green" and (string.find(key, "right", 1, true) or string.find(key, "^r%W*green")) then
			return true
		end
	end
	return false
end

-- (a lamp's name, by its color: what the user's own system looks for)
local function nameOf(kind: string, arrow: string?): string
	if kind == "Green" and arrow then
		return if arrow == "Left" then "lgreen" else "rgreen"
	end
	return string.lower(kind)
end

-- (lamp p of SR Studios' lit or not as theirs are: by its material alone, in the color it has, the SpotLight in it off; any other light is one of your own)
local function lightTheir(p: any, on: boolean)
	p.Material = if on then NEON else PLASTIC
	p.Color = ownColor(p, on) or p.Color
	for _, d in p:GetDescendants() do
		if d:IsA("Light") then
			d.Enabled = on and not d:IsA("SpotLight")
		end
	end
end

-- (where what's at `rel`, in a light's own frame, is in its mirror image; turned: which way it lies then, too)
local function mirrored(rel: any, turned: boolean): any
	if not turned then
		return CFrame.new(-rel.X, rel.Y, rel.Z) * rel.Rotation
	end
	local x, y, z, a, b, c, d, e, f, g, h, i = rel:GetComponents()
	return CFrame.new(-x, y, z, a, -b, -c, -d, e, f, -g, h, i)
end

-- A model of your own as a light: its middle (or its pivot, where that says so) where the built-in one's is, its back no further back (back: how far
-- that is); what: what it's one of. (One made from an example of SR Studios' has their Look, and its lamps the colors they have.)
local function ownHead(parent: any, own: any, cf: any, o: any, back: number, what: string): any
	local at = if own.pivoted then cf else cf * CFrame.new(-(own.lo.X + own.hi.X) / 2, -(own.lo.Y + own.hi.Y) / 2, math.min(back - own.hi.Z,
		-(own.lo.Z + own.hi.Z) / 2))
	-- (one that points the other way: its mirror image; of SR Studios' meshes, which can't be mirrored, each where it'd be then, a lamp turned about: it's
	-- round, so only the arrow on it changes)
	local turned = o.arrow ~= nil and own == o.look.own.arrow and pointsRight(own) ~= (o.arrow == "Right")
	local his = LightParts.looksTheirs(own.model)
	local model = if turned and not his then Mirror.building(true, OwnModels.stand, parent, own, at) else (OwnModels.stand(parent, own, at))
	local count = 0
	for _, p in model:GetDescendants() do
		local kind = if p:IsA("BasePart") then colorOf(p) else nil
		if turned and his and p:IsA("BasePart") then
			local mesh = p:IsA("MeshPart") or p:IsA("PartOperation")
			p.CFrame = cf * mirrored(cf:ToObjectSpace(p.CFrame), not mesh)
			if mesh and kind then
				p.CFrame = cf.Rotation * CFrame.Angles(0, 0, math.pi) * cf.Rotation:Inverse() * p.CFrame.Rotation + p.Position
			end
		end
		if kind then
			p.Name = nameOf(kind, o.arrow)
			p:SetAttribute("Lamp", kind)
			if his then
				lightTheir(p, kind == "Red")
			else
				light(p, kind, kind == "Red")
			end
			count += 1
		end
	end
	if count == 0 then
		OwnModels.note(string.format("%s model '%s' has no parts named Red, Yellow or Green: nothing on it lights up.", what, own.name))
	end
	return model
end

-- SR Studios' light as it is, its backplate's middle at cf: without that plate or its visors where the set has none (o.plates, o.visors), its housing in the
-- set's color; lying down (o.flat), its lamps and what's over them upright; pointing right (o.arrow), each lamp turned about: it's round, so only the
-- arrow on it changes, and the pattern of its glass. Red is lit the way theirs are: by its material alone, in its own color; the lights in them stay off.
local function theirHead(parent: any, own: any, cf: any, o: any): any
	local model = LightParts.stand(parent, own, if own.pivoted then cf else cf * CFrame.new(-(own.lo.X + own.hi.X) / 2, -(own.lo.Y + own.hi.Y) / 2, 0))
	local lying = if o.flat then CFrame.Angles(0, 0, -math.pi / 2 * o.hand) else CFrame.identity
	for _, p in model:GetDescendants() do
		if not p:IsA("BasePart") then
			continue
		end
		local kind, visor = colorOf(p), THEIR_VISORS[p.Name] == true
		if (p.Name == THEIR_PLATE and not o.plates) or (visor and not o.visors) then
			p:Destroy()
			continue
		end
		local rel = cf:ToObjectSpace(p.CFrame)
		if o.flat then
			rel = if kind or visor then CFrame.new(lying * rel.Position) * rel.Rotation else lying * rel
		end
		if kind and o.arrow == "Right" then
			rel = CFrame.new(rel.Position) * CFrame.Angles(0, 0, math.pi) * rel.Rotation
		end
		p.CFrame = cf * rel
		if kind then
			p.Name = nameOf(kind, o.arrow)
			p:SetAttribute("Lamp", kind)
			if o.look.style then
				colored(p, kind, o.look.style)
				-- (the light in it has SR Studios' color, and never goes on)
				for _, d in p:GetDescendants() do
					if d:IsA("Light") then
						d:Destroy()
					end
				end
			end
			lightTheir(p, kind == "Red")
		else
			p.Color = toColor(if visor and o.look.style and o.look.style.black then BLACK else o.look.head[1])
		end
	end
	return model
end

--------------------------------------------------------------------------------
-- Those of a style (see SignalStyles)
--------------------------------------------------------------------------------

-- (how far before a light's middle its housing's front is; how big the box with an arrow under a light is; how high over the ground the middle of a small
-- one more is)
local FRONT, BOX, EYES = -0.09, 1.6, 5

-- How far one reaches from its middle, as LightParts.reach says it for the others; over: it's over the road; arrow: an arrow light.
function LightParts.styleReach(style: any, over: boolean, flat: boolean, plates: boolean, arrow: boolean): any
	local h = if over then style.over or style.head else style.head
	local across, along = math.max(h.wide / 2, h.lamp * 0.57), h.high / 2
	if h.board and plates then
		across, along = math.max(across, h.board[1] / 2), math.max(along, h.board[2] / 2)
	end
	local r = if flat then { side = along, up = across, down = across } else { side = across, up = along, down = along }
	if arrow and style.arrows == "Box" then
		r.down += BOX + 0.03
	end
	return r
end

-- A board w by h with round corners (r: how round) into model, its middle at `at`, `thick` thick.
local function rounded(model: any, name: string, at: any, w: number, h: number, r: number, thick: number, look: any)
	r = math.min(r, w / 2 - 0.03, h / 2 - 0.03)
	piece(model, name, Vector3.new(w - 2 * r, h, thick), at, look)
	piece(model, name, Vector3.new(w, h - 2 * r, thick), at, look)
	for _, x in { 1, -1 } do
		for _, y in { 1, -1 } do
			piece(model, name, Vector3.new(thick, 2 * r, 2 * r), at * CFrame.new(x * (w / 2 - r), y * (h / 2 - r), 0) * CFrame.Angles(0, math.pi / 2, 0), look,
				false, Enum.PartType.Cylinder)
		end
	end
end

-- Part p as what shines in color `kind` (see LightScript); arrow: where the arrow light it's of points.
local function lamp(p: any, kind: string, arrow: string?, style: any)
	p.Name = nameOf(kind, arrow)
	p.CastShadow = false
	p:SetAttribute("Lamp", kind)
	colored(p, kind, style)
	light(p, kind, kind == "Red")
end

-- (an arrow of three bars, k times as big as one on a light's lens, at `at`; s: 1: it points to its traffic's left, -1: right)
local function bars(model: any, at: any, s: number, k: number, look: any): { any }
	local list = { piece(model, "LightLens", Vector3.new(0.86 * k, 0.2 * k, 0.05), at * CFrame.new(-0.04 * s * k, 0, 0), look) }
	for _, e in { 1, -1 } do
		table.insert(list, piece(model, "LightLens", Vector3.new(0.6 * k, 0.2 * k, 0.05), at * CFrame.new(0.24 * s * k, 0.17 * e * k, -0.005)
			* CFrame.Angles(0, 0, -math.rad(43) * s * e), look))
	end
	return list
end

-- SR Studios' lens `name` (its glass, and what's on that) of their piece `from` into model, `big` across, its front `front` before `at`, turned about its
-- middle or not; nil: it can't be had.
local function glass(model: any, from: string, name: string, at: any, big: number, front: number, about: boolean): any
	local own = LightModels.get(from)
	local p = own and own.model:FindFirstChild(name)
	if not p then
		return nil
	end
	local c = p:Clone()
	for _, d in c:GetDescendants() do
		if d:IsA("Light") then
			d:Destroy()
		elseif d:IsA("Texture") then
			d.StudsPerTileU *= big / p.Size.Y
			d.StudsPerTileV *= big / p.Size.Y
		end
	end
	c.Name = "LightLens"
	c.Anchored, c.CanCollide, c.CanTouch = true, false, false
	c.Size = Vector3.new(0.2, big, big)
	c.CFrame = at * CFrame.new(0, 0, 0.1 - front) * CFrame.Angles(0, 0, if about then math.pi else 0) * own.F:ToObjectSpace(p.CFrame).Rotation
	c.Parent = model
	return c
end

-- The lens at place `at` (its housing's front) of a light: kind: which lamp it is (nil: none: it stays dark, in the color `off` has then); what: "Round",
-- "Square", "Diamond", "Arrow", "DarkArrow" or "Bike"; big: how big; front: how far before `at` its front is; o.arrow: where an arrow points.
local function lens(model: any, at: any, kind: string?, off: string, what: string, big: number, front: number, o: any, style: any)
	local s = if o.arrow == "Right" then -1 else 1
	local black, dark = { BLACK, PLASTIC }, { style.lamps[off][1], PLASTIC }
	local list: { any } = {}
	if what == "Square" or what == "Diamond" then
		local side = if what == "Square" then big else big * 0.81
		list = { piece(model, "LightLens", Vector3.new(side, side, 0.2), at * CFrame.new(0, 0, 0.1 - front)
			* CFrame.Angles(0, 0, if what == "Diamond" then math.pi / 4 else 0), dark) }
	else
		local from = if what == "Arrow" then "Arrow" elseif what == "Bike" then "Bike" else "Light"
		local p = glass(model, from, if what == "Arrow" and off == "Green" then "lgreen" else string.lower(off), at, big, front, what == "Arrow" and s == -1)
		if p then
			p.Color = toColor(dark[1])
			list = { p }
		else
			-- (of plain parts)
			local disc = piece(model, "LightLens", Vector3.new(0.2, big, big), at * CFrame.new(0, 0, 0.1 - front) * CFrame.Angles(0, math.pi / 2, 0),
				if what == "Arrow" then black else dark, false, Enum.PartType.Cylinder)
			list = if what == "Arrow" then bars(model, at * CFrame.new(0, 0, -front - 0.01), s, big / LAMP, dark) else { disc }
		end
	end
	if what == "DarkArrow" then
		bars(model, at * CFrame.new(0, 0, -front - 0.012), s, big / LAMP, black)
	end
	for _, p in if kind then list else {} do
		lamp(p, kind :: string, o.arrow, style)
	end
end

-- The visor over a lens `big` across at place `at`; i: which one from the red end; look: its color.
local function visor(model: any, at: any, how: string, big: number, out: number, i: number, look: any)
	local own = if how == "Cut" then LightModels.get("Light") else nil
	local p = own and own.model:FindFirstChild(({ "Cube.002", "Cube.001", "Cube.003" })[math.min(i, 3)])
	if p then
		-- (with a plate at its back, just in the housing)
		local c = p:Clone()
		local long, round = out + 0.22, p.Size.Y * big / LAMP
		c.Name = "LightVisor"
		c.Anchored, c.CanCollide, c.CanTouch = true, false, false
		c.Size = Vector3.new(long, round, round)
		c.CFrame = at * CFrame.new(0, 0, 0.05 - long / 2) * own.F:ToObjectSpace(p.CFrame).Rotation
		c.Color = toColor(look[1])
		c.Parent = model
	elseif how == "Hood" then
		piece(model, "LightVisor", Vector3.new(big + 0.1, 0.05, out), at * CFrame.new(0, big / 2 + 0.06, -out / 2 + 0.02), look)
	else
		local r, n, wide = big / 2 + 0.06, 9, if how == "Cut" then 292 else 200
		for k = 0, n - 1 do
			piece(model, "LightVisor", Vector3.new(2 * r * math.tan(math.rad(wide / 2 / n)) + 0.02, 0.05, out),
				at * CFrame.Angles(0, 0, math.rad(wide * ((k + 0.5) / n - 0.5))) * CFrame.new(0, r, -out / 2 + 0.02), look)
		end
	end
end

-- A light of a style into parent, its middle at cf (see LightParts.head for o), red lit; h: which of its heads; bike: a bicycle on each lens.
local function styled(parent: any, cf: any, o: any, style: any, h: any, bike: boolean?): any
	local look = o.look
	local model: any = Instance.new("Model")
	local body = if o.flat then cf * CFrame.Angles(0, 0, -math.pi / 2 * o.hand) else cf
	local shade = if style.black then { BLACK, PLASTIC } else look.head
	if h.round then
		rounded(model, "LightHousing", body * CFrame.new(0, 0, FRONT + h.deep / 2), h.wide, h.high, h.wide / 2, h.deep, look.head)
	else
		piece(model, "LightHousing", Vector3.new(h.wide, h.high, h.deep), body * CFrame.new(0, 0, FRONT + h.deep / 2), look.head)
	end
	if h.face then
		piece(model, "LightBackplate", Vector3.new(h.wide - 0.2, h.high - 0.2, 0.06), body * CFrame.new(0, 0, FRONT), { h.face, PLASTIC })
	end
	if h.board and o.plates then
		local w, high, r, edge, color = table.unpack(h.board, 1, 5)
		if edge > 0 then
			-- (white in front only)
			rounded(model, "LightBackplate", body * CFrame.new(0, 0, FRONT + 0.15), w, high, r, 0.06, { WHITE, PLASTIC })
			rounded(model, "LightBackplate", body * CFrame.new(0, 0, FRONT + 0.205), w, high, r, 0.05, { color, PLASTIC })
		end
		rounded(model, "LightBackplate", body * CFrame.new(0, 0, FRONT + 0.1), w - 2 * edge, high - 2 * edge, math.max(r - edge, 0.05), 0.08, { color, PLASTIC })
	end
	-- (a lens' front comes out before the plate a visor of SR Studios' has at its back)
	local front = if h.visor == "Cut" and o.visors then 0.242 * (h.out + 0.22) - 0.05 + 0.08 * h.lamp / LAMP else 0.13
	local row = h.row or ORDER
	for i, place in row do
		-- (upright whichever way the housing lies)
		local at = cf.Rotation + (body * CFrame.new(0, ((#row + 1) / 2 - i) * h.apart, FRONT)).Position
		local off: string = if place == "Arrow" then "Green" else place
		local kind: string? = off
		local what = if bike then "Bike" elseif h.shapes then h.shapes[i] else "Round"
		if place == "Arrow" and not o.arrow then
			-- (an arrow light beside this one lights that)
			what, kind = "Arrow", nil
		elseif o.arrow and not bike then
			local all = style.arrows == "All" or (style.arrows == "Place" and off == "Green" and (place == "Arrow" or not table.find(row, "Arrow")))
			if all or (off == "Green" and (style.arrows == "Green" or style.arrows == "Dark")) then
				what = "Arrow"
			elseif style.arrows == "Dark" then
				what = "DarkArrow"
			elseif off == "Green" then
				-- (the round green one isn't an arrow light's)
				kind = nil
			end
		end
		lens(model, at, kind, off, what, h.lamp, front, o, style)
		if o.visors and h.visor then
			visor(model, at, h.visor, h.lamp, h.out, i, shade)
		end
	end
	if o.arrow and not bike and style.arrows == "Box" then
		-- (lying: under the lamp at the end it points to)
		local x = if o.flat then (body * CFrame.new(0, h.apart * (if (o.arrow == "Right") == (o.hand < 0) then 1 else -1), 0)).Position else cf.Position
		local at = cf.Rotation + (x - cf.UpVector * ((if o.flat then h.wide else h.high) / 2 + BOX / 2 + 0.02))
		piece(model, "LightHousing", Vector3.new(BOX, BOX, h.deep), at * CFrame.new(0, 0, FRONT + h.deep / 2), look.head)
		lens(model, at * CFrame.new(0, 0, FRONT), "Green", "Green", "Arrow", h.lamp, 0.13, o, style)
		if o.visors then
			visor(model, at * CFrame.new(0, 0, FRONT), "Cap", h.lamp, h.out, 1, shade)
		end
	end
	model:SetAttribute("Look", S.LightsModels)
	-- (built as it is, whatever the rest is made of, as SR Studios' own are)
	model:SetAttribute(OwnModels.ATTR, true)
	model.Parent = parent
	return model
end

-- The small one more of a style into light `model`, on the post it's on (o: see LightParts.head).
local function smallOne(model: any, cf: any, o: any, style: any)
	local more: any = Instance.new("Model")
	more.Name = "Repeater"
	local big, apart, deep = style.small.lamp, style.small.apart, 0.3
	-- (before the pole, turned to who stops right by it)
	local at = cf * CFrame.new(o.aside or 0, o.foot + EYES - cf.Position.Y, o.back) * CFrame.Angles(0, -math.rad(25) * o.hand, 0)
		* CFrame.new(0, 0, -(o.thick or 0.55) / 2 - deep)
	piece(more, "LightHousing", Vector3.new(big + 0.17, 3 * apart + 0.1, deep), at * CFrame.new(0, 0, deep / 2), o.look.head)
	for i, kind in ORDER do
		lens(more, at * CFrame.new(0, (2 - i) * apart, 0), kind, kind, "Round", big, 0.06, o, style)
		if o.visors then
			piece(more, "LightVisor", Vector3.new(big + 0.06, 0.05, 0.2), at * CFrame.new(0, (2 - i) * apart + big / 2 + 0.03, -0.12), o.look.head)
		end
	end
	more.Parent = model
end

-- A light (Model Light) into parent, in frame cf (see at the top), red lit. o = { look (see LightParts.look), group, arrow ("Left", "Right", or
-- nil), flat (its lamps side by side, the red one nearest the road's middle), hand (1: traffic keeps right, -1: left), plates, visors, back (how
-- far behind its middle the arm or post it's on runs; nil: none), aside (how far that lies to its +x), hang (how far over its middle the cable
-- it hangs from is), on ("arm", "cable" or "post"), foot (how high the ground is where its post stands), thick (that's) }.
function LightParts.head(parent: any, cf: any, o: any): any
	local look = o.look
	local own = (if o.arrow then look.own.arrow else nil) or look.own.light
	local model: any
	local style = if own then nil else look.style
	local h = if style and style.head then (if o.on == "arm" or o.on == "cable" then style.over or style.head else style.head) else nil
	if h then
		model = styled(parent, cf, o, style, h)
		if style.small and o.on == "post" and o.foot and not o.arrow then
			smallOne(model, cf, o, style)
		end
	elseif own and theirs[own] == (if o.arrow then "Arrow" else "Light") then
		model = theirHead(parent, own, cf, o)
	elseif own and not theirs[own] then
		model = ownHead(parent, own, cf, o, BACK, if o.arrow then "Arrow Light" else "Traffic Light")
	else
		model = Instance.new("Model")
		local body = if o.flat then cf * CFrame.Angles(0, 0, -math.pi / 2 * o.hand) else cf
		piece(model, "LightHousing", HOUSING, body * CFrame.new(0, UNDER, BEHIND), look.head)
		if o.plates then
			piece(model, "LightBackplate", PLATE, body, look.head)
		end
		for i, kind in ORDER do
			-- (upright whichever way the housing lies)
			local at = cf.Rotation + (body * CFrame.new(0, APART * (2 - i), 0)).Position
			local disc = at * CFrame.new(0, 0, -0.18) * CFrame.Angles(0, math.pi / 2, 0)
			local parts = {}
			if o.arrow then
				piece(model, "LightLens", Vector3.new(0.4, LAMP, LAMP), disc, { BLACK, PLASTIC }, false, Enum.PartType.Cylinder)
				local s = if o.arrow == "Left" then 1 else -1
				table.insert(parts, piece(model, "", Vector3.new(0.86, 0.2, 0.06), at * CFrame.new(-0.04 * s, 0, -0.4), look.head))
				for _, e in { 1, -1 } do
					table.insert(parts, piece(model, "", Vector3.new(0.6, 0.2, 0.06), at * CFrame.new(0.24 * s, 0.17 * e, -0.405)
						* CFrame.Angles(0, 0, -math.rad(43) * s * e), look.head))
				end
			else
				parts = { piece(model, "", Vector3.new(0.4, LAMP, LAMP), disc, look.head, false, Enum.PartType.Cylinder) }
			end
			for _, p in parts do
				p.Name = nameOf(kind, o.arrow)
				p.CastShadow = false
				p:SetAttribute("Lamp", kind)
				if look.style then
					colored(p, kind, look.style)
				end
				light(p, kind, kind == "Red")
			end
			-- (over it and down both sides of it, open below)
			for _, turn in if o.visors then { 0, 1, -1 } else {} do
				local deep = if turn == 0 then VISOR else VISOR * 0.84
				piece(model, "LightVisor", Vector3.new(2 * (ROUND + 0.035) * math.tan(math.rad(36)), 0.07, deep),
					at * CFrame.Angles(0, 0, math.rad(72) * turn) * CFrame.new(0, ROUND, 0.02 - deep / 2), if look.style and look.style.black then { BLACK, PLASTIC } else look.head)
			end
		end
		model:SetAttribute("Look", if look.style then S.LightsModels else nil)
		model.Parent = parent
	end
	model.Name = "Light"
	model.PrimaryPart = nil
	model.WorldPivot = cf
	model:SetAttribute("Group", o.group)
	model:SetAttribute("Arrow", o.arrow)
	if o.back then
		local from = cf * Vector3.new(0, 0, if h then FRONT + h.deep - 0.08 else BACK - 0.08)
		LightParts.bar(model, "LightBracket", from, cf * Vector3.new(o.aside or 0, 0, o.back), 0.34, 0.5, look.pole)
	elseif o.hang then
		local top = if h then (if o.flat then h.wide else h.high) / 2 - 0.05
			elseif own and not theirs[own] then LightParts.reach(o.flat, false, own).up - 0.05
			elseif o.flat then HOUSING.X / 2 - 0.05
			else HOUSING.Y / 2 + UNDER - 0.05
		LightParts.tube(model, "LightBracket", cf * Vector3.new(0, top, BEHIND), cf * Vector3.new(0, o.hang, BEHIND), 0.16, look.pole)
		piece(model, "LightBracket", Vector3.new(0.3, 0.32, 0.36), cf * CFrame.new(0, o.hang, BEHIND), look.pole)
	end
	return model
end

--------------------------------------------------------------------------------
-- Bike signals
--------------------------------------------------------------------------------

-- A lens with a bicycle on it into model, its middle at `at`: rings of a disc and a smaller black one over it, bars over those; what lights up named for
-- and in color `kind`.
local function bicycle(model: any, at: any, kind: string, style: any?)
	local black = { BLACK, PLASTIC }
	local function disc(name: string, p: any, d: number, front: number, deep: number): any
		return piece(model, name, Vector3.new(deep, d, d), at * CFrame.new(p.X, p.Y, deep / 2 - front) * CFrame.Angles(0, math.pi / 2, 0), black, false,
			Enum.PartType.Cylinder)
	end
	disc("LightLens", Vector3.zero, LAMP * SMALL, LENS, 0.25)
	local parts = {}
	for _, e in { 1, -1 } do
		local p = Vector3.new(WHEEL.X * e, WHEEL.Y, 0)
		table.insert(parts, disc("", p, TIRE, LENS + 0.03, 0.05))
		disc("LightLens", p, RIM, LENS + 0.05, 0.05)
	end
	for _, b in FRAME do
		local x, y = b[3] - b[1], b[4] - b[2]
		table.insert(parts, piece(model, "", Vector3.new(math.sqrt(x * x + y * y), b[5], 0.05),
			at * CFrame.new((b[1] + b[3]) / 2, (b[2] + b[4]) / 2, -LENS - 0.045) * CFrame.Angles(0, 0, math.atan2(y, x)), black))
	end
	for _, p in parts do
		p.Name = nameOf(kind)
		p.CastShadow = false
		p:SetAttribute("Lamp", kind)
		if style then
			colored(p, kind, style)
		end
		light(p, kind, kind == "Red")
	end
end

-- A bike signal (Model Light, with the attribute bikeSignal) into parent, in frame cf (as a light's, see at the top; upright whatever those are), red lit.
-- o = { look (see LightParts.look), group, plates, visors, back (how far behind its middle the pole it's on is), aside (how far that lies to its +x) }.
function LightParts.bike(parent: any, cf: any, o: any): any
	local look, own = o.look, o.look.own.bike
	local model: any
	if own and theirs[own] then
		-- (upright, whatever the other lights are)
		model = theirHead(parent, own, cf, { look = look, plates = o.plates, visors = o.visors })
	elseif own then
		model = ownHead(parent, own, cf, o, BACK * SMALL, "Bike Signal")
	elseif look.style and look.style.head and LightModels.get("Bike") then
		-- (as big as the built-in one, in the shape and the colors that style's lights have)
		local h, plate = look.style.head, PLATE * SMALL
		model = styled(parent, cf, { look = look, plates = o.plates, visors = o.visors }, look.style, {
			lamp = LAMP * SMALL, apart = APART * SMALL, wide = 1.02, high = 2.95, deep = 0.35, round = h.round, face = h.face, visor = h.visor,
			out = math.min(h.out, 0.55), board = if h.board then { plate.X, plate.Y, h.board[3] * 0.8, h.board[4] * 0.8, h.board[5] } else nil,
		}, true)
	else
		model = Instance.new("Model")
		piece(model, "LightHousing", HOUSING * SMALL, cf * CFrame.new(0, UNDER * SMALL, BEHIND * SMALL), look.head)
		if o.plates then
			piece(model, "LightBackplate", PLATE * SMALL, cf, look.head)
		end
		for i, kind in ORDER do
			local at = cf * CFrame.new(0, APART * SMALL * (2 - i), 0)
			bicycle(model, at, kind, look.style)
			if o.visors then
				piece(model, "LightVisor", Vector3.new(0.86, 0.05, HOOD), at * CFrame.new(0, 0.445, -LENS - HOOD / 2) * CFrame.Angles(math.rad(-6), 0, 0),
					if look.style and look.style.black then { BLACK, PLASTIC } else look.head)
			end
		end
		model:SetAttribute("Look", if look.style then S.LightsModels else nil)
		model.Parent = parent
	end
	model.Name = "Light"
	model.PrimaryPart = nil
	model.WorldPivot = cf
	model:SetAttribute("Group", o.group)
	model:SetAttribute("bikeSignal", true)
	-- (into its back, or along that to a pole beside it)
	local from = LightParts.bikeReach(o.plates, o.visors, own).back + (if math.abs(o.aside) > 0.2 then 0.03 else -0.08)
	LightParts.bar(model, "LightBracket", cf * Vector3.new(0, 0, from), cf * Vector3.new(o.aside, 0, o.back), 0.22, 0.34, look.pole)
	return model
end

--------------------------------------------------------------------------------
-- Pedestrian signals
--------------------------------------------------------------------------------

-- What's shown on a signal's face, as rounded bars on it: { x, y (its middle), wide, high, turned (degrees, clockwise) }, in shares of the face.
local PALM = {
	{ 0.49, 0.67, 0.4, 0.36 }, { 0.335, 0.45, 0.088, 0.36 }, { 0.44, 0.4, 0.088, 0.42 }, { 0.545, 0.41, 0.088, 0.4 }, { 0.647, 0.47, 0.088, 0.32 },
	{ 0.755, 0.62, 0.098, 0.32, 33 },
}
local WALKING = {
	{ 0.53, 0.16, 0.15, 0.15 }, { 0.505, 0.4, 0.15, 0.34, 5 }, { 0.375, 0.405, 0.075, 0.28, 40 }, { 0.65, 0.41, 0.075, 0.28, -40 },
	{ 0.415, 0.7, 0.095, 0.4, 24 }, { 0.605, 0.7, 0.095, 0.4, -22 }, { 0.29, 0.88, 0.13, 0.07, -12 },
}
local STANDING = {
	{ 0.5, 0.16, 0.15, 0.15 }, { 0.5, 0.42, 0.21, 0.34 }, { 0.345, 0.43, 0.07, 0.34 }, { 0.655, 0.43, 0.07, 0.34 }, { 0.446, 0.74, 0.092, 0.4 },
	{ 0.554, 0.74, 0.092, 0.4 },
}

-- A gui on the front of part p, bright by itself; shown: from the start.
local function face(p: any, name: string, shown: boolean): any
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 100
	gui.LightInfluence = 0
	gui.Enabled = shown
	gui.Parent = p
	return gui
end
local function draw(gui: any, bars: any, color: any)
	for _, b in bars do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position, bar.Size = UDim2.fromScale(b[1], b[2]), UDim2.fromScale(b[3], b[4])
		bar.Rotation = b[5] or 0
		bar.BackgroundColor3 = toColor(color)
		bar.BorderSizePixel = 0
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(if b[3] > 0.3 then 0.25 else 0.5, 0)
		round.Parent = bar
		bar.Parent = gui
	end
end

-- The gui a signal's two faces have, as the script lights them (see LightScript): Signal on each, the hand's (or the red person's) shown; and
-- PTimer on Walk, for the countdown.
local function signs(walk: any, wait: any, o: any)
	-- (in a style's own green and red; and a red and a green person where they have no hands, whatever Pedestrian Signal Style says)
	local style = if o.look.own.walk then nil else o.look.style
	local euro = o.style == "Red And Green Person" or (style ~= nil and not style.people.hand)
	local GO, STAND = if style then style.lamps.Green[2] else GO, if style then style.lamps.Red[2] else STAND
	if theirs[o.look.own.walk] then
		-- (SR Studios' signal has a hand and a walking person: the other two are drawn in their place)
		for _, f in if euro then { { walk, GO, WALKING }, { wait, STAND, STANDING } } else {} do
			local gui = f[1]:FindFirstChild("Signal")
			if gui then
				gui:ClearAllChildren()
				draw(gui, f[3], f[2])
			end
		end
		local timer = walk:FindFirstChild("PTimer")
		if timer and not o.timer then
			timer:Destroy()
		elseif timer and euro and timer:FindFirstChild("TimeRemaining") then
			timer.TimeRemaining.TextColor3 = toColor(STAND)
		end
	end
	for _, f in { { walk, if euro then GO else WALKER, WALKING }, { wait, if euro then STAND else HAND, if euro then STANDING else PALM } } do
		local gui = f[1]:FindFirstChild("Signal")
		if not gui then
			gui = face(f[1], "Signal", false)
			draw(gui, f[3], f[2])
		end
		gui.Enabled = f[1] == wait
	end
	-- (a yellow person between the two, for those still on the road: see Walk Ends With)
	if o.yellow then
		draw(face(o.yellow, "Signal", false), STANDING, if style then style.lamps.Yellow[2] else LAMPS.Yellow[2])
	end
	if o.timer and not walk:FindFirstChild("PTimer") then
		local gui = face(walk, "PTimer", false)
		local label = Instance.new("TextLabel")
		label.Name = "TimeRemaining"
		label.Size = UDim2.fromScale(0.94, 1)
		label.Position = UDim2.fromScale(0.03, 0)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.SourceSansBold
		label.TextColor3 = toColor(if euro then STAND else HAND)
		label.TextScaled = true
		label.Text = ""
		label.Parent = gui
	end
end

-- (the part of a signal of your own that's its Walk or DWalk face, by name)
local function faceOf(model: any, names: { string }): any
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and table.find(names, (string.gsub(string.lower(d.Name), "[^%a]", ""))) then
			return d
		end
	end
	return nil
end

-- How big one is: high; how far behind its middle the front of its pole is, less 0.15 (deep), and how far out before that it reaches (front); three:
-- those that aren't somebody's own model have a yellow person too.
function LightParts.walkSize(own: any, three: boolean?): any
	return if theirs[own] then { high = 2.4, deep = 0.45, front = 1.65 }
		else { high = WALK.Y + (if three and not own then FACE + 0.12 else 0), deep = WALK.Z / 2, front = 1.3 }
end

-- A pedestrian signal (Model PSignal) into parent, its middle at cf, its front (-z) to who comes across. o = { look, crosses, number (see
-- TrafficLights), style, timer, back (how far behind its middle the middle of the pole it's on is) }.
function LightParts.walk(parent: any, cf: any, o: any): any
	local look, own = o.look, o.look.own.walk
	local model: any, lights: any = nil, Instance.new("Model")
	lights.Name = "Lights"
	local walk: any, wait: any = nil, nil
	if own then
		local at = if own.pivoted then cf else cf * CFrame.new(-(own.lo.X + own.hi.X) / 2, -(own.lo.Y + own.hi.Y) / 2, WALK.Z / 2 - own.hi.Z)
		model = LightParts.stand(parent, own, at)
		walk, wait = faceOf(model, { "walk", "green", "go", "person" }), faceOf(model, { "dwalk", "dontwalk", "red", "stop", "hand", "wait" })
		if walk and wait then
			walk.Name, wait.Name = "Walk", "DWalk"
			local there = model:FindFirstChild("Lights")
			lights = if there and there:IsA("Model") then there else lights
			walk.Parent, wait.Parent = lights, lights
		else
			OwnModels.note(string.format("Pedestrian Signal model '%s' has no parts named Walk and DWalk: nothing on it changes.", own.name))
		end
	else
		model = Instance.new("Model")
		local names = if S.LightsWalkEnd == "Yellow Person" then { "DWalk", "YWalk", "Walk" } else { "DWalk", "Walk" }
		local size = Vector3.new(WALK.X, WALK.Y + (#names - 2) * (FACE + 0.12), WALK.Z)
		local round = look.style and look.style.people.round
		piece(model, "WalkHousing", size, cf, look.head)
		for i, name in names do
			local y = ((#names + 1) / 2 - i) * (FACE + 0.12)
			if round then
				piece(model, "LightLens", Vector3.new(0.12, 1.12, 1.12), cf * CFrame.new(0, y, -size.Z / 2) * CFrame.Angles(0, math.pi / 2, 0), { BLACK, PLASTIC },
					false, Enum.PartType.Cylinder)
			end
			local wide = if round then 0.79 else FACE
			local p = piece(lights, name, Vector3.new(wide, wide, 0.1), cf * CFrame.new(0, y, -size.Z / 2 - (if round then 0.03 else 0)), { BLACK, PLASTIC })
			walk, wait = if name == "Walk" then p else walk, if name == "DWalk" then p else wait
			o.yellow = if name == "YWalk" then p else o.yellow
			-- (a hood over each, a little way down its sides)
			piece(model, "WalkVisor", Vector3.new(WALK.X, 0.06, 0.55), cf * CFrame.new(0, y + FACE / 2 + 0.03, -WALK.Z / 2 - 0.27), look.head)
		end
		for _, e in { 1, -1 } do
			piece(model, "WalkVisor", Vector3.new(0.06, size.Y - 0.1, 0.4), cf * CFrame.new(e * (WALK.X / 2 - 0.03), 0, -WALK.Z / 2 - 0.2), look.head)
		end
		if look.style then
			model:SetAttribute("Look", S.LightsModels)
			model:SetAttribute("EndsDark", if look.style.people.dark then true else nil)
		end
		model.Parent = parent
	end
	if walk and wait then
		signs(walk, wait, o)
		lights.Parent = model
	end
	model.Name = "PSignal"
	model.PrimaryPart = nil
	model.WorldPivot = cf
	model:SetAttribute("Crosses", o.crosses)
	model:SetAttribute("TLNum", o.number)
	if theirs[own] then
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") and p ~= walk and p ~= wait and p.Material == PLASTIC then
				p.Color = toColor(look.head[1])
			end
		end
	elseif o.back > WALK.Z / 2 then
		piece(model, "WalkBracket", Vector3.new(0.24, 1.5, o.back - WALK.Z / 2 + 0.08), cf * CFrame.new(0, 0, (o.back + WALK.Z / 2) / 2), look.pole)
	end
	return model
end

-- Its push button into `model`, its back at cf (on a pole's side), its front (-z) to who waits there.
function LightParts.button(model: any, cf: any, look: any): any
	piece(model, "WalkButton", Vector3.new(0.5, 0.95, 0.22), cf * CFrame.new(0, 0, -0.11), { look.style and look.style.button or { 226, 182, 32 }, PLASTIC })
	piece(model, "WalkButton", Vector3.new(0.4, 0.3, 0.03), cf * CFrame.new(0, 0.25, -0.235), { WHITE, PLASTIC })
	return piece(model, "Button", Vector3.new(0.12, 0.3, 0.3), cf * CFrame.new(0, -0.16, -0.26) * CFrame.Angles(0, math.pi / 2, 0), { SILVER, METAL },
		false, Enum.PartType.Cylinder)
end

--------------------------------------------------------------------------------
-- What goes with them
--------------------------------------------------------------------------------

-- how much room the control box takes on the ground, wide and deep; and SR Studios'
LightParts.BOX = Vector3.new(4.4, 5.6, 3)
function LightParts.boxSize(own: any): any
	return if theirs[own] then Vector3.new(own.hi.X - own.lo.X, own.hi.Y - own.lo.Y, own.hi.Z - own.lo.Z) else LightParts.BOX
end

-- The control box (Model CBox) into parent, standing in frame cf (on the ground, its front to -z; low: how low that lies anywhere under it).
function LightParts.box(parent: any, cf: any, low: number, look: any): any
	local own = look.own.box
	local model: any
	if own then
		model = OwnModels.stand(parent, own, cf, { ground = function(): number
			return low - 0.2
		end })
	else
		model = Instance.new("Model")
		local shell, dark = { SILVER, METAL }, { { 52, 54, 57 }, METAL }
		local deep = cf.Position.Y - low + 0.3
		piece(model, "ControlBoxBase", Vector3.new(4.4, 0.45 + deep, 3), cf * CFrame.new(0, (0.45 - deep) / 2, 0), look.foot, true)
		piece(model, "ControlBox", Vector3.new(3.7, 4.9, 2.3), cf * CFrame.new(0, 2.9, 0), shell, true)
		piece(model, "ControlBox", Vector3.new(4, 0.2, 2.7), cf * CFrame.new(0, 5.42, -0.05), shell)
		piece(model, "ControlBox", Vector3.new(3.3, 4.4, 0.08), cf * CFrame.new(0, 2.92, -1.17), { { 190, 193, 196 }, METAL })
		piece(model, "ControlBox", Vector3.new(0.14, 0.75, 0.16), cf * CFrame.new(1.25, 3, -1.26), dark)
		piece(model, "ControlBox", Vector3.new(1.7, 0.6, 0.05), cf * CFrame.new(0, 1.3, -1.215), dark)
		model.Parent = parent
	end
	model.Name = "CBox"
	model.PrimaryPart = nil
	model.WorldPivot = cf
	return model
end

-- How wide a sign has to be for `text` in letters `high` studs high.
function LightParts.wide(text: string, high: number): number
	return math.max(0.47 * (high - 0.2) * #text + 0.8, 2.5)
end

-- (what a street's kind is on SR Studios' sign, small beside its name)
local SHORT = {
	street = "St", avenue = "Ave", road = "Rd", boulevard = "Blvd", drive = "Dr", lane = "Ln", court = "Ct", place = "Pl", highway = "Hwy", parkway = "Pkwy",
	way = "Way", square = "Sq", terrace = "Ter", circle = "Cir", trail = "Trl", route = "Rte",
}
-- (their sign: how big it is; the name on it, and what kind of street that is)
local PLAQUE = Vector3.new(4.2, 0.9, 0.2)
local function called(text: string): (string, string)
	local first, last = string.match(text, "^%s*(.-)%s+(%a+)%.?%s*$")
	local short = if last then SHORT[string.lower(last)] else nil
	if first and first ~= "" and short then
		return first, short
	end
	return text, ""
end
-- How big a sign for `text` is where there's room for it: wide, high.
function LightParts.streetSize(text: string, own: any): (number, number)
	if not own then
		return LightParts.wide(text, 1.5), 1.5
	end
	-- (as theirs, or longer: the name has 0.7 of it, letters 0.42 wide)
	return math.max(PLAQUE.X, (0.42 * #(called(text)) + 0.2) / 0.7), PLAQUE.Y
end

-- A sign saying `text`, its middle at cf, read from its front (-z) and its back; own: SR Studios' (see LightParts.look).
function LightParts.street(parent: any, cf: any, wide: number, high: number, text: string, own: any?): any
	if own then
		local model = OwnModels.stand(parent, own, cf)
		local name, short = called(text)
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") then
				p.Name = "StreetName"
				p.Size = Vector3.new(wide, high, p.Size.Z)
				for _, gui in p:GetChildren() do
					if gui:IsA("SurfaceGui") then
						-- (as many pixels to a stud, however long it is)
						gui.CanvasSize = Vector2.new(math.round(500 * (wide / high) / (PLAQUE.X / PLAQUE.Y)), 100)
						for label, says in { Name = name, Type = short, Direction = "" } do
							local l = gui:FindFirstChild(label)
							if l then
								l.Text = says
							end
						end
					end
				end
			end
		end
		return model
	end
	local p = piece(parent, "StreetName", Vector3.new(wide, high, 0.12), cf, { SIGN, PLASTIC })
	for _, side in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "Text"
		gui.Face = side
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.LightInfluence = 1
		-- (a white line round it)
		local edge = Instance.new("Frame")
		edge.Size, edge.BackgroundColor3, edge.BorderSizePixel = UDim2.fromScale(1, 1), toColor(WHITE), 0
		edge.Parent = gui
		local inside = Instance.new("Frame")
		inside.Position, inside.Size = UDim2.fromOffset(4, 4), UDim2.new(1, -8, 1, -8)
		inside.BackgroundColor3, inside.BorderSizePixel = toColor(SIGN), 0
		inside.Parent = edge
		local label = Instance.new("TextLabel")
		label.Position, label.Size = UDim2.fromOffset(10, 6), UDim2.new(1, -20, 1, -12)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.SourceSansBold
		label.TextColor3 = toColor(WHITE)
		label.TextScaled = true
		label.Text = text
		label.Parent = gui
		gui.Parent = p
	end
	return p
end

return LightParts
