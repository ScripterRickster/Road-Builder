--[[
	Tidy: a Generated road just built, less the parts that change nothing (Tidy.model). Its own kinds of piece (see
	Materials.KINDS) lying wholly inside another solid part of the same road (pieces overlapping round an intersection's
	corners or a tight bend's inside, a platform's under another) are taken out, where that part is opaque and collides,
	takes raycasts and touches and casts a shadow wherever they do: nothing to see or to bump into changes. A piece that
	looks just like the part it's in may reach that part's faces (the two coincide there); any other must lie inside
	them. A custom barrier's parts (and anything else no kind's, or named just Part, as a user's own parts often are),
	and parts carrying anything (a texture, attributes, tags), are left as they are.
]]

local Config = require(script.Parent.Config)
local CustomMaterials = require(script.Parent.CustomMaterials)
require(script.Parent.Unions)

local CollectionService = Config.CollectionService
local Materials = CustomMaterials.Materials

-- how far past a face a piece that looks just like the part it's in may reach (studs), how far inside the faces any
-- other piece must lie, and the size of the cells the solid parts are found by
local SLACK, INSET, CELL = 1e-3, 1e-3, 32

local Tidy = {}

-- the names of the pieces it may take out
local OWN: { [string]: boolean } = {}
for _, names in Materials.KINDS do
	for _, name in names do
		if name ~= "Part" then
			OWN[name] = true
		end
	end
end

local function shapeOf(p: any): string?
	if p.ClassName == "WedgePart" then
		return "Wedge"
	elseif p.ClassName == "Part" then
		if p.Shape == Enum.PartType.Block then
			return "Block"
		elseif p.Shape == Enum.PartType.Cylinder then
			return "Cylinder"
		end
	end
	return nil
end

-- (nothing on it or in it, no attributes or tags anything might look for)
local function plain(p: any): boolean
	return #p:GetChildren() == 0 and next(p:GetAttributes()) == nil and #CollectionService:GetTags(p) == 0
end

-- A part as it's found and compared: its shape, frame and half size (a cylinder's round: the smaller of Y and Z), the
-- bounds of its box, and what it looks and acts like.
local function solidOf(p: any, shape: string): any
	local cf, size = p.CFrame, p.Size
	local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
	if shape == "Cylinder" then
		hy = math.min(hy, hz)
		hz = hy
	end
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	local ex = math.abs(r00) * hx + math.abs(r01) * hy + math.abs(r02) * hz
	local ey = math.abs(r10) * hx + math.abs(r11) * hy + math.abs(r12) * hz
	local ez = math.abs(r20) * hx + math.abs(r21) * hy + math.abs(r22) * hz
	return {
		part = p, shape = shape, cf = cf, half = Vector3.new(hx, hy, hz),
		x0 = x - ex, y0 = y - ey, z0 = z - ez, x1 = x + ex, y1 = y + ey, z1 = z + ez, cx = x, cy = y, cz = z,
		material = p.Material, variant = p.MaterialVariant, color = p.Color, reflectance = p.Reflectance,
		transparency = p.Transparency, collide = p.CanCollide, query = p.CanQuery, touch = p.CanTouch,
		shadow = p.CastShadow, group = p.CollisionGroup,
	}
end

-- the corners of a solid (a wedge's 6, a cylinder's box's 8)
local function cornersOf(s: any): { any }
	local cf, h = s.cf, s.half
	local out = {}
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				-- (a wedge has no top front edge: its slope rises from the bottom front to the top back)
				if not (s.shape == "Wedge" and y > 0 and z < 0) then
					table.insert(out, cf * Vector3.new(x * h.X, y * h.Y, z * h.Z))
				end
			end
		end
	end
	return out
end

-- whether point q lies in solid s, to within `slack` studs past its faces (negative: that far inside them); a cylinder
-- by the polygon of 8 sides inside its round
local function inside(s: any, q: any, slack: number): boolean
	local l = s.cf:PointToObjectSpace(q)
	local h = s.half
	if math.abs(l.X) > h.X + slack then
		return false
	elseif s.shape == "Cylinder" then
		local r = h.Y * math.cos(math.pi / 8) + slack
		return r > 0 and l.Y * l.Y + l.Z * l.Z <= r * r
	elseif math.abs(l.Y) > h.Y + slack or math.abs(l.Z) > h.Z + slack then
		return false
	end
	-- (a wedge: under its slope, which rises from its front bottom edge to its back top one)
	return s.shape ~= "Wedge" or l.Y * h.Z - l.Z * h.Y <= slack * math.sqrt(h.Y * h.Y + h.Z * h.Z)
end

-- Whether solid s (a piece) could be left out for lying in solid o: o hides it, collides, takes raycasts and touches
-- and casts a shadow wherever s does; and how far past o's faces s may reach.
local function hides(o: any, s: any): (boolean, number)
	if o.transparency ~= 0 or o.material == Enum.Material.ForceField or (s.collide and not o.collide)
		or (s.query and not o.query) or (s.touch and not o.touch) or (s.shadow and not o.shadow)
		or (s.collide and o.group ~= s.group)
	then
		return false, 0
	end
	local alike = s.material == o.material and s.variant == o.variant and s.color == o.color
		and s.reflectance == o.reflectance and s.transparency == o.transparency
	return true, if alike then SLACK else -INSET
end

-- Takes out of model (a Generated road or ramp just built, not yet in the place) its own pieces lying wholly inside
-- another solid part of it (see above). Returns how many it took out.
function Tidy.model(model: any): number
	local pieces: { any }, cells: { [number]: { any } } = {}, {}
	local function key(x: number, y: number, z: number): number
		return ((x + 32768) * 65536 + (y + 32768)) * 65536 + (z + 32768)
	end
	for _, d in model:GetDescendants() do
		local shape = d:IsA("BasePart") and shapeOf(d)
		if shape then
			local s = solidOf(d, shape)
			if s.transparency < 1 and OWN[d.Name] then
				-- (a wedge's bounds by its own corners: its box's top front edge isn't part of it)
				if shape == "Wedge" then
					s.corners = cornersOf(s)
					local lo, hi = s.corners[1], s.corners[1]
					for _, c in s.corners do
						lo, hi = lo:Min(c), hi:Max(c)
					end
					s.x0, s.y0, s.z0, s.x1, s.y1, s.z1 = lo.X, lo.Y, lo.Z, hi.X, hi.Y, hi.Z
				end
				table.insert(pieces, s)
			end
			-- (only an opaque part hides what's in it: found by every cell its box reaches)
			if s.transparency == 0 then
				for x = math.floor(s.x0 / CELL), math.floor(s.x1 / CELL) do
					for y = math.floor(s.y0 / CELL), math.floor(s.y1 / CELL) do
						for z = math.floor(s.z0 / CELL), math.floor(s.z1 / CELL) do
							local k = key(x, y, z)
							local list = cells[k]
							if not list then
								list = {}
								cells[k] = list
							end
							table.insert(list, s)
						end
					end
				end
			end
		end
	end
	local taken = 0
	for _, s in pieces do
		-- (a part it lies in reaches its middle, so is among those found by the cell there)
		local list = cells[key(math.floor(s.cx / CELL), math.floor(s.cy / CELL), math.floor(s.cz / CELL))]
		local corners: { any }? = s.corners
		for _, o in list or {} do
			if o ~= s and not o.gone and s.x0 >= o.x0 - SLACK and s.y0 >= o.y0 - SLACK and s.z0 >= o.z0 - SLACK
				and s.x1 <= o.x1 + SLACK and s.y1 <= o.y1 + SLACK and s.z1 <= o.z1 + SLACK
			then
				local ok, slack = hides(o, s)
				if ok then
					corners = corners or cornersOf(s)
					local all = true
					for _, c in corners :: { any } do
						if not inside(o, c, slack) then
							all = false
							break
						end
					end
					if all then
						if plain(s.part) then
							s.gone = true
							s.part:Destroy()
							taken += 1
						end
						break
					end
				end
			end
		end
	end
	return taken
end

return Tidy
