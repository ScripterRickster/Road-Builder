--[[
	GeneratedMeshes: The kinds of piece set to "Generated Mesh" (see RoadAs) made into meshes once a road, a track, a tram line or a stop is
	built (convertBuilt, convertModel): their plain parts, by look, laid as triangles into EditableMeshes of up to 20,000 triangles
	each, uploaded to Roblox as Mesh assets (AssetService:CreateAssetAsync) and put in in their place as MeshParts made
	from those. Faces hidden inside the road's other parts (a line's underside in the road, the ends where pieces butt
	together, a curb's rounded edge inside the curb, ...), in one of them or several together, are left out (see
	coverOf), but not from a mesh that collides; faces two of its pieces share back to back go from every mesh (they're
	inside the two), and of two with the same corners facing the same way (pieces overlapping), one does. Faces lying in
	one plane are merged (see simplify: a road's pieces and the wedges filling its bends
	make one surface of a few big triangles, not each piece's own), so meshes have far fewer triangles than the parts,
	the same shape. A mesh that only shows takes as many pieces as fit once merged (fewer meshes, fewer uploads).
	A mesh with the very same triangles as one uploaded before is not uploaded again (see the cache). A road made into
	meshes is laid level where its pieces overlap at bends (see roadSurface: faces in one plane in one mesh don't flicker
	against each other, so its surface shows no steps), its parts carrying how far they'd have stood (LIFT): a piece
	overlapping one in another mesh, and any left as parts, goes back there.
	Pieces that collide keep colliding as the parts did (Invisible Parts: they stay underneath, invisible, made fewer
	where that changes nothing: see Colliders) or as the mesh does (Mesh). Whatever can't be made a mesh (an upload
	refused, Roblox's upload limit reached, ...) stays as parts, so the road is never left with pieces missing. WARNING:
	what can go wrong, for the panel to show before any kind is set to it.
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Colliders = require(script.Parent.Colliders)
require(script.Parent.Unions)

local plugin = PluginRef.plugin
local AssetService = Config.AssetService
local DEFAULTS = Config.DEFAULTS
local LIFT = Config.LIFT_ATTRIBUTE
local Materials = CustomMaterials.Materials
local breathe = Config.breathe

-- an EditableMesh holds at most 20,000 triangles and 60,000 vertices; a part (so a MeshPart) is at most 2048 studs
-- each way
local MAX_TRIS, MAX_VERTS, MAX_EXTENT = 19500, 58000, 2000
-- how far a cylinder's sides may stray inside its round (studs), and its fewest and most sides (a small round, as a
-- tactile dome or a curb's rounded edge, needs few to stay within it)
local ROUND_TOLERANCE, MIN_SIDES, MAX_SIDES = 0.02, 8, 96
-- Hidden faces are left out (see coverOf): how far in front of a face the space is tried for something solid (studs),
-- how far outside a part a point may lie and still count as in it (so a face flush against a part counts as covered),
-- and the size of the cells the solid parts are found by
local COVER_GAP, COVER_SLACK, COVER_CELL = 0.01, 0.001, 16
-- Faces in one plane are merged (see simplify): corners closer than WELD (studs, each way) are one vertex; a vertex goes
-- where the faces round it lie within FLAT (studs) of one plane - no further than welding moves a corner - their
-- normals within SAME_PLANE (cosine, about 0.026 degrees) of each other; no triangle is made less than THIN (studs)
-- high. (Faces whose normals are that close share their vertices too, shaded as one: see lay.)
local WELD, FLAT, SAME_PLANE, THIN = 5e-4, 5e-4, 1 - 1e-7, 1e-5
-- texture coordinates: studs times this, each face seen square on (a material tiles on a MeshPart by its own size as on
-- a part, whatever they are; they're there for textures)
local UV_SCALE = 1 / 8
-- the meshes uploaded, by their triangles (see keyOf), kept in the plugin's settings: at most CACHE_SIZE, the oldest
-- forgotten first
local CACHE_KEY = "RoadBuilder_MeshAssets_v1"
local CACHE_SIZE = 400
-- seconds waited, one after another, while Roblox's upload limit is reached, before giving up on uploading for this
-- build; and before trying a failed upload once more (see Config.uploadLimited)
local LIMIT_WAITS = Config.UPLOAD_WAITS
local RETRY_WAIT = Config.UPLOAD_RETRY

local GeneratedMeshes = {}

GeneratedMeshes.WARNING = {
	"Uploads to your account: every mesh is uploaded to Roblox as a Mesh asset, owned by the account you're signed in to "
		.. "Studio with (not a group). One road can make a dozen meshes or more, and every rebuild that changes a road "
		.. "uploads new ones (a mesh exactly like one uploaded before is reused). They pile up in your Creations, and the "
		.. "plugin can't delete them.",
	"Upload limits and cooldowns: Roblox limits how many assets you can upload in a short time and in a day, and doesn't "
		.. "say how many. Big roads, many kinds set to Generated Mesh, rebuilding often or rebuilding many connected roads "
		.. "at once can reach the limit. The plugin then waits and tries again (5, 15 and 30 seconds; the panel stays busy "
		.. "meanwhile), and if the limit holds it stops uploading for that build: what wasn't uploaded stays as parts. "
		.. "Rebuild later to try again. Reaching the limit may hold up your other uploads (images, audio) for a while too.",
	"Moderation: uploaded meshes go through Roblox's moderation. They usually show for you at once, but can be delayed, "
		.. "rejected or taken down later, which would leave holes in the road (rebuild it to replace them).",
	"Where it works: uploading only works from a plugin installed locally (saved as a local plugin), while you're "
		.. "signed in to Studio and allowed to upload. If Roblox refuses, nothing is uploaded and the road stays as parts.",
	"Slower builds: each upload takes a moment (much longer while waiting out a limit), so building is slower, and the "
		.. "panel is busy until the meshes are in.",
	"Collision: with Generated Mesh Collision on Invisible Parts (the default) the parts that collide stay underneath, "
		.. "invisible, so cars and players collide just as before, but the road keeps those instances (fewer: pieces that "
		.. "can be one without changing that are made one, such as a bend's wedges with the pieces either side and a "
		.. "sidewalk's tiles). On Mesh the parts go and the meshes collide themselves, but Roblox only approximates a "
		.. "mesh's shape with convex pieces: cars and players may bump, float, snag or fall through in places, worst "
		.. "round curves.",
	"Editing: a mesh can't be edited piece by piece; change the settings and rebuild instead. Undo puts the road back as "
		.. "it was, but uploads can't be undone: the meshes stay on your account.",
	"Looks: meshes are the same shapes, materials and colors as the parts they replace (round pieces get many flat "
		.. "sides), less the faces hidden inside other parts (a line's underside in the road, the ends where pieces butt "
		.. "together) and with faces lying in one plane merged, so they have far fewer triangles than the parts. Parts "
		.. "carrying a texture or decal (texture markings), custom meshes and unions stay as they are.",
	"Size: a mesh holds at most 20,000 triangles, so a big road is split into several meshes (as few as hold it), by "
		.. "look (material and color).",
	"Saving and sharing: the place keeps only the meshes' asset IDs, so it stays small, but the meshes load from Roblox "
		.. "for everyone. If one fails to load (moderated, or not allowed in someone else's experience), that piece "
		.. "of road is missing there until it's rebuilt.",
	"Giving roads to other people (only if you want others to use your meshes: a model, place or kit of your roads "
		.. "you hand out, or roads in a game someone else owns): your own games can always use the meshes, but other "
		.. "people's can only if the meshes allow it. Meshes are uploaded Open Use (anyone may use them) unless your "
		.. "account has Asset Privacy turned on (Creator Dashboard settings), which uploads them Restricted: those load "
		.. "nowhere else until you set each one to Open Use (public; that can't be undone) or grant those people or games "
		.. "permission, on the mesh's Permissions page in the Creator Dashboard (Development Items, Meshes). Not needed "
		.. "for roads in your own games.",
}

--------------------------------------------------------------------------------
-- Parts into triangles
--------------------------------------------------------------------------------

-- the faces of a block and of a WedgePart (its slope facing front and up, its high edge at the back), as corners of a
-- unit box (each axis -1..1)
local BLOCK_FACES = {
	{ { 1, -1, -1 }, { 1, 1, -1 }, { 1, 1, 1 }, { 1, -1, 1 } },
	{ { -1, -1, -1 }, { -1, -1, 1 }, { -1, 1, 1 }, { -1, 1, -1 } },
	{ { -1, 1, -1 }, { -1, 1, 1 }, { 1, 1, 1 }, { 1, 1, -1 } },
	{ { -1, -1, -1 }, { 1, -1, -1 }, { 1, -1, 1 }, { -1, -1, 1 } },
	{ { -1, -1, 1 }, { 1, -1, 1 }, { 1, 1, 1 }, { -1, 1, 1 } },
	{ { -1, -1, -1 }, { -1, 1, -1 }, { 1, 1, -1 }, { 1, -1, -1 } },
}
local WEDGE_FACES = {
	{ { -1, -1, -1 }, { 1, -1, -1 }, { 1, -1, 1 }, { -1, -1, 1 } },
	{ { -1, -1, 1 }, { 1, -1, 1 }, { 1, 1, 1 }, { -1, 1, 1 } },
	{ { -1, -1, -1 }, { -1, 1, 1 }, { 1, 1, 1 }, { 1, -1, -1 } },
	{ { -1, -1, -1 }, { -1, -1, 1 }, { -1, 1, 1 } },
	{ { 1, -1, -1 }, { 1, 1, 1 }, { 1, -1, 1 } },
}

-- A part's shape, if it's one made into meshes: a block, a WedgePart or a cylinder; nil for anything else (balls,
-- corner wedges, MeshParts, unions).
local function shapeOf(p: any): string?
	local class = p.ClassName
	if class == "WedgePart" then
		return "Wedge"
	elseif class == "Part" then
		if p.Shape == Enum.PartType.Block then
			return "Block"
		elseif p.Shape == Enum.PartType.Cylinder then
			return "Cylinder"
		end
	end
	return nil
end

-- how many sides a cylinder of radius r gets
local function sidesFor(r: number): number
	local step = math.acos(math.clamp(1 - ROUND_TOLERANCE / math.max(r, 1e-3), -1, 1))
	return math.clamp(math.ceil(math.pi / math.max(step, 1e-3)), MIN_SIDES, MAX_SIDES)
end

-- the bounds of a box (centre cf, half size h) in world space
local function boundsOf(cf: any, h: any): (any, any)
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				local c = cf * Vector3.new(x * h.X, y * h.Y, z * h.Z)
				lo, hi = lo:Min(c), hi:Max(c)
			end
		end
	end
	return lo, hi
end

-- A plain part: its shape, at most how many triangles and vertices it's laid as (see lay), and the corners of its box
-- (world space).
local function pieceOf(p: any): any?
	local shape = shapeOf(p)
	if not shape then
		return nil
	end
	local cf, h = p.CFrame, p.Size / 2
	local tris, verts, sides = 12, 24, 0
	if shape == "Wedge" then
		tris, verts = 8, 18
	elseif shape == "Cylinder" then
		local r = math.min(h.Y, h.Z)
		h = Vector3.new(h.X, r, r)
		sides = sidesFor(r)
		-- (each end may be laid round its middle: one more vertex each)
		tris, verts = 4 * sides - 4, 4 * sides + 2
	end
	local lo, hi = boundsOf(cf, h)
	return { part = p, shape = shape, cf = cf, half = h, sides = sides, tris = tris, verts = verts, lo = lo, hi = hi }
end

-- What hides faces in a road: its opaque solid parts (blocks, wedges and cylinders of every kind of piece, made into
-- meshes or not). Returns covers(a, b, c, n, own): whether the space just in front of triangle abc (n: its outward unit
-- normal) lies inside them, other than part own, so that nothing can see the triangle: in one of them (each part being
-- convex, a triangle whose corners lie in one lies in it whole), or else in several together (the triangle, in its
-- plane, cut by each in turn until none of it is left: the side of a piece of a climbing bend against the two halves
-- of the next, say). A cylinder counts by a polygon inside its round with the fewest sides it could be drawn with.
local function coverOf(model: any): (any, any, any, any, any) -> boolean
	local cells: { [number]: { any } } = {}
	local function key(x: number, y: number, z: number): number
		return ((x + 32768) * 65536 + (y + 32768)) * 65536 + (z + 32768)
	end
	for _, d in model:GetDescendants() do
		local shape = d:IsA("BasePart") and d.Transparency == 0 and d.Material ~= Enum.Material.ForceField and shapeOf(d)
		if shape then
			local h = d.Size / 2
			local solid = { part = d, shape = shape, cf = d.CFrame, half = h, round = 0, seen = 0 }
			if shape == "Cylinder" then
				local r = math.min(h.Y, h.Z)
				solid.half = Vector3.new(h.X, r, r)
				solid.round = r * math.cos(math.pi / MIN_SIDES)
			end
			local lo, hi = boundsOf(solid.cf, solid.half)
			solid.lo, solid.hi = lo, hi
			for x = math.floor(lo.X / COVER_CELL), math.floor(hi.X / COVER_CELL) do
				for y = math.floor(lo.Y / COVER_CELL), math.floor(hi.Y / COVER_CELL) do
					for z = math.floor(lo.Z / COVER_CELL), math.floor(hi.Z / COVER_CELL) do
						local k = key(x, y, z)
						local list = cells[k]
						if not list then
							list = {}
							cells[k] = list
						end
						table.insert(list, solid)
					end
				end
			end
		end
	end
	local function inside(s: any, p: any): boolean
		local l = s.cf:PointToObjectSpace(p)
		local h = s.half
		if math.abs(l.X) > h.X + COVER_SLACK then
			return false
		elseif s.shape == "Cylinder" then
			local r = s.round + COVER_SLACK
			return l.Y * l.Y + l.Z * l.Z <= r * r
		elseif math.abs(l.Y) > h.Y + COVER_SLACK or math.abs(l.Z) > h.Z + COVER_SLACK then
			return false
		end
		-- (a wedge: under its slope, which rises from its front bottom edge to its back top one)
		return s.shape ~= "Wedge" or l.Y * h.Z - l.Z * h.Y <= COVER_SLACK * math.sqrt(h.Y * h.Y + h.Z * h.Z)
	end
	-- a solid's sides as planes { n (outward unit), d }: inside it, n:Dot(p) <= d (a cylinder's round by the polygon
	-- inside the one inside tests by)
	local function sidesOf(s: any): { any }
		if s.planes then
			return s.planes
		end
		local cf, h = s.cf, s.half
		local c = cf.Position
		local ex, ey, ez = cf:VectorToWorldSpace(Vector3.xAxis), cf:VectorToWorldSpace(Vector3.yAxis),
			cf:VectorToWorldSpace(Vector3.zAxis)
		local planes = {}
		local function add(n: any, reach: number)
			table.insert(planes, { n, n:Dot(c) + reach })
		end
		add(ex, h.X)
		add(-ex, h.X)
		if s.shape == "Cylinder" then
			local reach = s.round * math.cos(math.pi / MIN_SIDES)
			for k = 0, MIN_SIDES - 1 do
				local a = k * 2 * math.pi / MIN_SIDES
				add(ey * math.cos(a) + ez * math.sin(a), reach)
			end
		else
			add(-ey, h.Y)
			add(ez, h.Z)
			if s.shape == "Wedge" then
				add((ey * h.Z - ez * h.Y).Unit, 0)
			else
				add(ey, h.Y)
				add(-ez, h.Z)
			end
		end
		s.planes = planes
		return planes
	end
	-- convex polygon poly (2D points { x, y }) where a x + b y <= g, or nil if none of it
	local function clip(poly: { any }, a: number, b: number, g: number): { any }?
		local out, m = {}, #poly
		for i = 1, m do
			local p, q = poly[i], poly[i % m + 1]
			local fp, fq = a * p[1] + b * p[2] - g, a * q[1] + b * q[2] - g
			if fp <= 0 then
				table.insert(out, p)
			end
			if (fp < 0 and fq > 0) or (fp > 0 and fq < 0) then
				local t = fp / (fp - fq)
				table.insert(out, { p[1] + (q[1] - p[1]) * t, p[2] + (q[2] - p[2]) * t })
			end
		end
		return if #out >= 3 then out else nil
	end
	local function area(poly: { any }): number
		local sum, m = 0, #poly
		for i = 1, m do
			local p, q = poly[i], poly[i % m + 1]
			sum += p[1] * q[2] - p[2] * q[1]
		end
		return math.abs(sum) / 2
	end
	-- whether triangle pa, pb, pc (normal n; each corner in one solid or another) lies in the solids together
	local function together(pa: any, pb: any, pc: any, n: any, solids: { any }): boolean
		-- (first a few more of its points, each in one of them, which mostly settles it)
		for _, p in { (pa + pb + pc) / 3, (pa + pb) / 2, (pb + pc) / 2, (pc + pa) / 2 } do
			local held = false
			for _, s in solids do
				if inside(s, p) then
					held = true
					break
				end
			end
			if not held then
				return false
			end
		end
		local ab = pb - pa
		if ab.Magnitude < 1e-9 then
			return false
		end
		local u = ab.Unit
		local w = n:Cross(u)
		local tri = { { 0, 0 }, { ab:Dot(u), ab:Dot(w) }, { (pc - pa):Dot(u), (pc - pa):Dot(w) } }
		local whole = area(tri)
		-- the solids reaching into it, with the part of it each holds (and that part's bounds), most first
		local reach, held = {}, 0
		for _, s in solids do
			local cuts, part = {}, tri
			for _, plane in sidesOf(s) do
				local pn = plane[1]
				local a, b = pn:Dot(u), pn:Dot(w)
				local g = plane[2] + COVER_SLACK - pn:Dot(pa)
				if math.abs(a) < 1e-9 and math.abs(b) < 1e-9 then
					if g < 0 then
						part = nil
						break
					end
				else
					table.insert(cuts, { a, b, g })
					part = clip(part, a, b, g)
					if not part then
						break
					end
				end
			end
			local size = if part then area(part) else 0
			if part and size > 1e-7 then
				local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
				for _, p in part do
					x0, y0, x1, y1 = math.min(x0, p[1]), math.min(y0, p[2]), math.max(x1, p[1]), math.max(y1, p[2])
				end
				table.insert(reach, { cuts = cuts, size = size, x0 = x0, y0 = y0, x1 = x1, y1 = y1 })
				held += size
			end
		end
		if held < whole - 1e-6 then
			return false
		end
		table.sort(reach, function(p: any, q: any): boolean
			return p.size > q.size
		end)
		local pieces = { tri }
		for _, r in reach do
			local left = {}
			for _, piece in pieces do
				local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
				for _, p in piece do
					x0, y0, x1, y1 = math.min(x0, p[1]), math.min(y0, p[2]), math.max(x1, p[1]), math.max(y1, p[2])
				end
				if x0 > r.x1 or x1 < r.x0 or y0 > r.y1 or y1 < r.y0 then
					table.insert(left, piece)
				else
					local cur: { any }? = piece
					for _, cut in r.cuts do
						local out = clip(cur :: any, -cut[1], -cut[2], -cut[3])
						if out and area(out) > 1e-7 then
							table.insert(left, out)
						end
						cur = clip(cur :: any, cut[1], cut[2], cut[3])
						if not cur then
							break
						end
					end
				end
			end
			pieces = left
			if #pieces == 0 then
				return true
			end
		end
		return false
	end
	local stamp = 0
	return function(a: any, b: any, c: any, n: any, own: any): boolean
		local off = n * COVER_GAP
		local pa, pb, pc = a + off, b + off, c + off
		local lo, hi = pa:Min(pb):Min(pc), pa:Max(pb):Max(pc)
		lo, hi = lo - Vector3.one * COVER_SLACK, hi + Vector3.one * COVER_SLACK
		stamp += 1
		local near, heldA, heldB, heldC = {}, false, false, false
		for x = math.floor(lo.X / COVER_CELL), math.floor(hi.X / COVER_CELL) do
			for y = math.floor(lo.Y / COVER_CELL), math.floor(hi.Y / COVER_CELL) do
				for z = math.floor(lo.Z / COVER_CELL), math.floor(hi.Z / COVER_CELL) do
					local list = cells[key(x, y, z)]
					if list then
						for _, s in list do
							if s.seen ~= stamp then
								s.seen = stamp
								local slo, shi = s.lo, s.hi
								if s.part ~= own and slo.X <= hi.X and shi.X >= lo.X and slo.Y <= hi.Y and shi.Y >= lo.Y
									and slo.Z <= hi.Z and shi.Z >= lo.Z
								then
									local ia, ib, ic = inside(s, pa), inside(s, pb), inside(s, pc)
									if ia and ib and ic then
										return true
									end
									heldA, heldB, heldC = heldA or ia, heldB or ib, heldC or ic
									table.insert(near, s)
								end
							end
						end
					end
				end
			end
		end
		-- (where every corner lies in one or another)
		return heldA and heldB and heldC and #near >= 2 and together(pa, pb, pc, n, near)
	end
end

--------------------------------------------------------------------------------
-- Faces in one plane merged
--------------------------------------------------------------------------------

-- Vertices by position, those within WELD of one another each way (from different parts' corners, a float's width
-- apart) being one: idOf(p) gives p's number, pts each number's position. Positions are hashed relative to origin.
local function newWelder(origin: any): any
	local cells: { [number]: { number } } = {}
	local pts: { any } = {}
	local function near(list: { number }?, p: any): number?
		if list then
			for _, id in list do
				local d = pts[id] - p
				if math.abs(d.X) <= WELD and math.abs(d.Y) <= WELD and math.abs(d.Z) <= WELD then
					return id
				end
			end
		end
		return nil
	end
	local function idOf(p: any): number
		local l = p - origin
		local x, y, z = math.floor(l.X / WELD), math.floor(l.Y / WELD), math.floor(l.Z / WELD)
		local own = x * 73856093 + y * 19349663 + z * 83492791
		local found = near(cells[own], p)
		if found then
			return found
		end
		for dx = -1, 1 do
			for dy = -1, 1 do
				for dz = -1, 1 do
					if dx ~= 0 or dy ~= 0 or dz ~= 0 then
						found = near(cells[(x + dx) * 73856093 + (y + dy) * 19349663 + (z + dz) * 83492791], p)
						if found then
							return found
						end
					end
				end
			end
		end
		table.insert(pts, p)
		local list = cells[own]
		if not list then
			list = {}
			cells[own] = list
		end
		table.insert(list, #pts)
		return #pts
	end
	return { idOf = idOf, pts = pts }
end

-- A simple polygon (xs, ys: its corners, counterclockwise) cut into triangles (corner numbers, counterclockwise) by
-- clipping ears, none less than THIN high nor with another corner on it; nil where that fails.
local function earClip(xs: { number }, ys: { number }): { { number } }?
	local idx = table.create(#xs)
	for i = 1, #xs do
		idx[i] = i
	end
	local function proper(i0: number, i1: number, i2: number): boolean
		local ax, ay = xs[i0], ys[i0]
		local bx, by, cx, cy = xs[i1] - ax, ys[i1] - ay, xs[i2] - ax, ys[i2] - ay
		local cr = bx * cy - by * cx
		local longest = math.max(bx * bx + by * by, cx * cx + cy * cy, (cx - bx) * (cx - bx) + (cy - by) * (cy - by))
		return cr > THIN * math.sqrt(longest)
	end
	-- whether corner q lies in triangle i0, i1, i2 or on its sides (or a hair outside them)
	local function on(i0: number, i1: number, i2: number, q: number): boolean
		local px, py = xs[q], ys[q]
		for _, e in { { i0, i1 }, { i1, i2 }, { i2, i0 } } do
			local ax, ay = xs[e[1]], ys[e[1]]
			local ex, ey = xs[e[2]] - ax, ys[e[2]] - ay
			local len = math.sqrt(ex * ex + ey * ey)
			if len > 0 and (ex * (py - ay) - ey * (px - ax)) / len < -THIN then
				return false
			end
		end
		return true
	end
	local out = {}
	while #idx > 3 do
		local n, cut = #idx, nil
		for k = 1, n do
			local i0, i1, i2 = idx[(k - 2) % n + 1], idx[k], idx[k % n + 1]
			if proper(i0, i1, i2) then
				local clear = true
				for _, q in idx do
					if q ~= i0 and q ~= i1 and q ~= i2 and on(i0, i1, i2, q) then
						clear = false
						break
					end
				end
				if clear then
					cut = k
					break
				end
			end
		end
		if not cut then
			return nil
		end
		table.insert(out, { idx[(cut - 2) % n + 1], idx[cut], idx[cut % n + 1] })
		table.remove(idx, cut)
	end
	if not proper(idx[1], idx[2], idx[3]) then
		return nil
	end
	table.insert(out, { idx[1], idx[2], idx[3] })
	return out
end

-- Merges the triangles (vertex numbers ta, tb, tc, counterclockwise seen from outside; outward unit normals tn) of
-- faces in one plane: wherever every face round a vertex lies flat in a plane (all the way round it, or along a
-- straight edge, in each plane it's in), the vertex goes and the polygon round it is laid as fewer triangles. So the
-- shape stays just as it was, and no vertex any face still needs is left in the middle of another's edge (no cracks).
-- Vertices in `locked` (a cylinder's rounded sides, shaded smooth) stay. Adds the new triangles to the lists; returns
-- which are left (alive[t]).
local function simplify(pts: { any }, ta: { number }, tb: { number }, tc: { number }, tn: { any }, locked: { [number]: boolean }): { boolean }
	local alive: { boolean } = table.create(#ta, true)
	local round: { [number]: { number } } = {}
	local function attach(t: number)
		for _, v in { ta[t], tb[t], tc[t] } do
			local list = round[v]
			if not list then
				list = {}
				round[v] = list
			end
			table.insert(list, t)
		end
	end
	for t = 1, #ta do
		attach(t)
	end
	-- the triangles ts (normal n) round vertex v laid again without it: { a, b, c } each, or nil if it can't go there
	local function refan(v: number, ts: { number }, n: any): { { number } }?
		-- each triangle as v, x, y counterclockwise: the fan runs from x to y round v
		local from, to = {}, {}
		for _, t in ts do
			local a, b, c = ta[t], tb[t], tc[t]
			local x, y = a, b
			if a == v then
				x, y = b, c
			elseif b == v then
				x, y = c, a
			end
			if from[x] or to[y] then
				return nil
			end
			from[x], to[y] = y, x
		end
		-- (round v the fan closes on itself; along an edge it starts where nothing ends)
		local start, count = nil, 0
		for x in from do
			count += 1
			if not to[x] then
				if start then
					return nil
				end
				start = x
			end
		end
		local open = start ~= nil
		local ring = { start or next(from) }
		local q = from[ring[1]]
		while q ~= nil and q ~= ring[1] and #ring <= count do
			table.insert(ring, q)
			q = from[q]
		end
		if #ring ~= (if open then count + 1 else count) or (q ~= nil) == open then
			return nil
		end
		-- flat round v, every triangle of the fan turning the same way, a full turn round or half along a line
		local o = pts[v]
		local u = (if math.abs(n.X) < 0.9 then Vector3.xAxis else Vector3.yAxis):Cross(n).Unit
		local w = n:Cross(u)
		local xs, ys = table.create(#ring), table.create(#ring)
		for i, id in ring do
			local d = pts[id] - o
			if math.abs(d:Dot(n)) > FLAT then
				return nil
			end
			xs[i], ys[i] = d:Dot(u), d:Dot(w)
		end
		local m = #ring
		local turn, area = 0, 0
		for i = 1, if open then m - 1 else m do
			local j = i % m + 1
			local cr = xs[i] * ys[j] - ys[i] * xs[j]
			if cr <= 0 then
				return nil
			end
			turn += math.atan2(cr, xs[i] * xs[j] + ys[i] * ys[j])
			area += cr
		end
		local gap = 0
		if open then
			local ex, ey = xs[m] - xs[1], ys[m] - ys[1]
			gap = math.sqrt(ex * ex + ey * ey)
			if math.abs(turn - math.pi) > 1e-3 or gap < 1e-9 or math.abs(ey * xs[1] - ex * ys[1]) / gap > FLAT then
				return nil
			end
		elseif math.abs(turn - 2 * math.pi) > 1e-3 then
			return nil
		end
		local ears = earClip(xs, ys)
		if not ears then
			return nil
		end
		local got = 0
		for _, e in ears do
			got += (xs[e[2]] - xs[e[1]]) * (ys[e[3]] - ys[e[1]]) - (ys[e[2]] - ys[e[1]]) * (xs[e[3]] - xs[e[1]])
		end
		if math.abs(got - area) > 1e-6 * area + 4 * FLAT * gap + 1e-9 then
			return nil
		end
		local out = table.create(#ears)
		for k, e in ears do
			out[k] = { ring[e[1]], ring[e[2]], ring[e[3]] }
		end
		return out
	end
	local queue, queued = table.create(#pts), table.create(#pts, true)
	for v = 1, #pts do
		queue[v] = v
	end
	local head = 1
	while head <= #queue do
		local v = queue[head]
		head += 1
		queued[v] = false
		local list = round[v]
		if not locked[v] and list then
			local live = {}
			for _, t in list do
				if alive[t] then
					table.insert(live, t)
				end
			end
			round[v] = live
			-- (by plane: v goes only if it can go from every one it's in)
			local groups: { any } = {}
			for _, t in live do
				local n, group = tn[t], nil
				for _, g in groups do
					if g.n:Dot(n) > SAME_PLANE then
						group = g
						break
					end
				end
				if not group then
					group = { n = n, ts = {} }
					table.insert(groups, group)
				end
				table.insert(group.ts, t)
			end
			local plans: { any } = {}
			for _, g in groups do
				local plan = #g.ts >= 2 and refan(v, g.ts, g.n)
				if not plan then
					plans = nil :: any
					break
				end
				table.insert(plans, plan)
			end
			if plans and #plans > 0 then
				for _, t in live do
					alive[t] = false
				end
				round[v] = nil
				for k, plan in plans do
					for _, tri in plan do
						table.insert(ta, tri[1])
						table.insert(tb, tri[2])
						table.insert(tc, tri[3])
						table.insert(tn, groups[k].n)
						alive[#ta] = true
						attach(#ta)
						for _, q in tri do
							if not queued[q] then
								queued[q] = true
								table.insert(queue, q)
							end
						end
					end
				end
			end
		end
	end
	return alive
end

-- Lays a chunk's pieces out as triangles about the middle of their vertices' bounds: positions (relative to it),
-- triangles (3 vertex numbers each, turned to face outward: counterclockwise seen from outside), each triangle
-- corner's texture coordinates (by their number in uvs), and that middle and the bounds' size. (A MeshPart's mesh is
-- centred on its vertices' bounds, so it's placed by that middle.) With covers (see coverOf), triangles nothing can
-- see are left out, and the vertices only they used. Faces lying in one plane are merged (see simplify).
local function lay(pieces: { any }, covers: ((any, any, any, any, any) -> boolean)?): any
	local pos: { any }, tris: { number }, triUV: { number } = {}, {}, {}
	-- (each texture coordinate's point and the axis its face is seen along: 1 Y, 2 X, 3 Z)
	local uvAt: { any }, uvAxis: { number } = {}, {}
	-- the flat faces' triangles: { a, b, c, outward unit normal }
	local flat: { any } = {}
	-- polygon ps (world points in order round it, of part own) facing away from `inside`: a fan of triangles from its
	-- first corner, or (fromMiddle: a cylinder's end, which other parts may hide some of) from its middle where that
	-- leaves fewer, less those covered; ids (optional) = vertex numbers it shares with its neighbours (a cylinder's
	-- sides: smooth), else it's flat
	local function polygon(ps: { any }, inside: any, own: any, ids: { number }?, fromMiddle: boolean?)
		local n = (ps[2] - ps[1]):Cross(ps[3] - ps[1])
		if n.Magnitude < 1e-10 then
			return
		end
		local count = #ps
		local mid = Vector3.zero
		for _, q in ps do
			mid += q
		end
		mid /= count
		local flip = n:Dot(mid - inside) < 0
		local unit = if flip then -n.Unit else n.Unit
		-- (corner count + 1: the middle)
		local function at(j: number): any
			return if j > count then mid else ps[j]
		end
		local kept: { { number } } = {}
		local first, last = if fromMiddle then 1 else 2, if fromMiddle then count else count - 1
		for k = first, last do
			local b, c = k, k % count + 1
			if flip then
				b, c = c, b
			end
			local t = { if fromMiddle then count + 1 else 1, b, c }
			if not (covers and covers(at(t[1]), at(t[2]), at(t[3]), unit, own)) then
				table.insert(kept, t)
			end
		end
		if fromMiddle and #kept >= count - 2 then
			polygon(ps, inside, own, ids)
			return
		end
		if not ids then
			-- (merged with the faces in its plane once all are in: see below)
			for _, t in kept do
				table.insert(flat, { at(t[1]), at(t[2]), at(t[3]), unit })
			end
			return
		end
		local ax, ay, az = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
		local axis = if ay >= ax and ay >= az then 1 elseif ax >= az then 2 else 3
		local vid, uvid = {}, {}
		for _, t in kept do
			for _, j in t do
				if not uvid[j] then
					vid[j] = ids[j]
					table.insert(uvAt, at(j))
					table.insert(uvAxis, axis)
					uvid[j] = #uvAt
				end
				table.insert(tris, vid[j])
				table.insert(triUV, uvid[j])
			end
		end
	end
	-- the flat faces, { corners, inside, part, fromMiddle }: laid once those two parts share back to back are out
	local faces: { any } = {}
	local welder = newWelder(if pieces[1] then pieces[1].cf.Position else Vector3.zero)
	-- (the vertices of rounded sides, shaded smooth: they stay, see simplify)
	local locked: { [number]: boolean } = {}
	for _, pc in pieces do
		local cf, h, own = pc.cf, pc.half, pc.part
		if pc.shape == "Cylinder" then
			local m = pc.sides
			local ends: { { any } } = { {}, {} }
			for k = 1, m do
				local a = (k - 1) / m * 2 * math.pi
				local y, z = math.cos(a) * h.Y, math.sin(a) * h.Z
				ends[1][k] = cf * Vector3.new(-h.X, y, z)
				ends[2][k] = cf * Vector3.new(h.X, y, z)
			end
			local inside = cf.Position
			local ring: { { number } } = { {}, {} }
			for e = 1, 2 do
				for k, q in ends[e] do
					table.insert(pos, q)
					ring[e][k] = #pos
					locked[welder.idOf(q)] = true
				end
			end
			for k = 1, m do
				local k2 = k % m + 1
				polygon({ ends[1][k], ends[2][k], ends[2][k2], ends[1][k2] }, inside, own,
					{ ring[1][k], ring[2][k], ring[2][k2], ring[1][k2] })
			end
			table.insert(faces, { ends[1], inside, own, covers ~= nil })
			table.insert(faces, { ends[2], inside, own, covers ~= nil })
		else
			local shape = if pc.shape == "Wedge" then WEDGE_FACES else BLOCK_FACES
			-- (a point inside it: a wedge's slope runs through its box's middle)
			local inside = if pc.shape == "Wedge" then cf * Vector3.new(0, -h.Y / 3, h.Z / 3) else cf.Position
			for _, face in shape do
				local ps = {}
				for k, c in face do
					ps[k] = cf * Vector3.new(c[1] * h.X, c[2] * h.Y, c[3] * h.Z)
				end
				table.insert(faces, { ps, inside, own, false })
			end
		end
	end
	-- Two parts' faces with the same corners, facing each other (where a piece butts against the next, or a wedge
	-- against the one completing its triangle), lie inside the two: both go, from a mesh that collides too (what it
	-- encloses is just as it was, no hole).
	local byCorners: { [string]: { number } } = {}
	local normals: { any } = table.create(#faces)
	for i, f in faces do
		local ps = f[1]
		local n = (ps[2] - ps[1]):Cross(ps[3] - ps[1])
		local mid = Vector3.zero
		for _, q in ps do
			mid += q
		end
		if n.Magnitude >= 1e-10 then
			normals[i] = if n:Dot(mid / #ps - f[2]) < 0 then -n.Unit else n.Unit
			local ids = table.create(#ps)
			for k, q in ps do
				ids[k] = welder.idOf(q)
			end
			table.sort(ids)
			local key = table.concat(ids, ",")
			byCorners[key] = byCorners[key] or {}
			table.insert(byCorners[key], i)
		end
	end
	local shared: { [number]: boolean } = {}
	for _, list in byCorners do
		for k, i in list do
			if not shared[i] then
				for j = k + 1, #list do
					local o = list[j]
					if not shared[o] and faces[o][3] ~= faces[i][3] and normals[i]:Dot(normals[o]) < -SAME_PLANE then
						shared[i], shared[o] = true, true
						break
					end
				end
			end
		end
	end
	-- (and two with the same corners facing the same way - pieces overlapping, one's end in the other's, as a climbing
	-- bend's strip and the wedge past it - only one: the other's triangles would be the very same)
	for _, list in byCorners do
		for k, i in list do
			if not shared[i] then
				for j = k + 1, #list do
					local o = list[j]
					if not shared[o] and normals[i]:Dot(normals[o]) > SAME_PLANE then
						shared[o] = true
					end
				end
			end
		end
	end
	for i, f in faces do
		if not shared[i] then
			polygon(f[1], f[2], f[3], nil, f[4])
		end
	end
	-- The flat faces merged plane by plane (see simplify), the vertices of rounded sides staying; each vertex shared by
	-- the triangles of one plane only (faces at an angle have their own, so each is shaded flat).
	if #flat > 0 then
		local ta, tb, tc, tn = table.create(#flat), table.create(#flat), table.create(#flat), table.create(#flat)
		for _, f in flat do
			local a, b, c = welder.idOf(f[1]), welder.idOf(f[2]), welder.idOf(f[3])
			if a ~= b and b ~= c and c ~= a then
				table.insert(ta, a)
				table.insert(tb, b)
				table.insert(tc, c)
				table.insert(tn, f[4])
			end
		end
		local alive = simplify(welder.pts, ta, tb, tc, tn, locked)
		-- (each welded corner's vertices: one per plane its triangles lie in, { normal, vertex number }, the planes told
		-- apart as simplify does - not by their normals rounded, which can part one plane's at a rounding step)
		local outOf: { [number]: { any } }, uvOf: { [number]: number } = {}, {}
		for t = 1, #ta do
			if alive[t] then
				local n = tn[t]
				local ax, ay, az = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
				local axis = if ay >= ax and ay >= az then 1 elseif ax >= az then 2 else 3
				for _, id in { ta[t], tb[t], tc[t] } do
					local per = outOf[id]
					if not per then
						per = {}
						outOf[id] = per
					end
					local k = nil
					for _, e in per do
						if e[1]:Dot(n) > SAME_PLANE then
							k = e[2]
							break
						end
					end
					if not k then
						local q = welder.pts[id]
						table.insert(pos, q)
						k = #pos
						table.insert(per, { n, k })
						table.insert(uvAt, q)
						table.insert(uvAxis, axis)
						uvOf[k] = #uvAt
					end
					table.insert(tris, k)
					table.insert(triUV, uvOf[k])
				end
			end
		end
	end
	-- (only the vertices some triangle uses, numbered as first used)
	local used, number = {}, {}
	for i, v in tris do
		local k = number[v]
		if not k then
			table.insert(used, pos[v])
			k = #used
			number[v] = k
		end
		tris[i] = k
	end
	pos = used
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, q in pos do
		lo, hi = lo:Min(q), hi:Max(q)
	end
	local center = (lo + hi) / 2
	for i, q in pos do
		pos[i] = q - center
	end
	local uvs = table.create(#uvAt)
	for i, q in uvAt do
		local l = q - center
		local axis = uvAxis[i]
		uvs[i] = (if axis == 1 then Vector2.new(l.X, l.Z) elseif axis == 2 then Vector2.new(l.Z, l.Y) else Vector2.new(l.X, l.Y))
			* UV_SCALE
	end
	return { pos = pos, tris = tris, uvs = uvs, triUV = triUV, center = center, size = hi - lo }
end

-- What a laid chunk is, for finding it among those uploaded before: its vertices to a ten-thousandth of a stud and its
-- triangles, hashed two ways, with their counts.
local function keyOf(laid: any, size: any): string
	local h1, h2 = 2166136261, 5381
	local function mix(v: number)
		h1 = (h1 * 31 + v) % 4294967296
		h2 = (h2 * 131 + v + 7) % 4294967296
	end
	for _, q in laid.pos do
		mix(math.round(q.X * 10000))
		mix(math.round(q.Y * 10000))
		mix(math.round(q.Z * 10000))
	end
	for _, i in laid.tris do
		mix(i)
	end
	return Config.keptKey(string.format("%08x%08x:%d:%d:%.3f,%.3f,%.3f", h1, h2, #laid.pos, #laid.tris // 3, size.X, size.Y, size.Z))
end

--------------------------------------------------------------------------------
-- Uploading
--------------------------------------------------------------------------------

-- What's kept: ids, each mesh's by its key, and order, those keys, the oldest first. (Till V 1.26 the keys had periods in order, and underscores in ids: see
-- Config.keptKey. So none was ever found, and each was kept again and again.)
local function readCache(): any
	local kept: any = plugin:GetSetting(CACHE_KEY)
	local out: any = { ids = {}, order = {} }
	if type(kept) == "table" and type(kept.ids) == "table" and type(kept.order) == "table" then
		local ids = {}
		for key, uri in kept.ids do
			ids[Config.keptKey(tostring(key))] = uri
		end
		local last = {}
		for i, key in kept.order do
			last[Config.keptKey(tostring(key))] = i
		end
		for key in ids do
			table.insert(out.order, key)
		end
		table.sort(out.order, function(a: string, b: string): boolean
			return if last[a] == last[b] then a < b else (last[a] or 0) < (last[b] or 0)
		end)
		out.ids = ids
	end
	return out
end

local function remember(key: string, uri: string?)
	local c = readCache()
	if uri then
		if c.ids[key] == nil then
			table.insert(c.order, key)
		end
		c.ids[key] = uri
		while #c.order > CACHE_SIZE do
			c.ids[table.remove(c.order, 1)] = nil
		end
	else
		c.ids[key] = nil
		local at = table.find(c.order, key)
		if at then
			table.remove(c.order, at)
		end
	end
	plugin:SetSetting(CACHE_KEY, c)
end

-- the EditableMesh of a laid chunk, or nil (Roblox's memory budget for them reached)
local function editableOf(laid: any): any?
	local em = AssetService:CreateEditableMesh()
	if not em then
		return nil
	end
	local vids = table.create(#laid.pos)
	for i, q in laid.pos do
		vids[i] = em:AddVertex(q)
	end
	local uids = table.create(#laid.uvs)
	for i, uv in laid.uvs do
		uids[i] = em:AddUV(uv)
	end
	local tris, triUV = laid.tris, laid.triUV
	for t = 1, #tris, 3 do
		local face = em:AddTriangle(vids[tris[t]], vids[tris[t + 1]], vids[tris[t + 2]])
		em:SetFaceUVs(face, { uids[triUV[t]], uids[triUV[t + 1]], uids[triUV[t + 2]] })
	end
	return em
end

-- Uploads em as a Mesh asset: its URI, or nil with session.stop set (and session.why) once uploading should stop for
-- this build: "barred" (a setting of Studio's: see Config.uploadBarred), "permission" (refused), "limit" (Roblox's upload limit held
-- through every wait) or "failed" (failing again on a second try).
local function upload(em: any, name: string, session: any, progress: (string) -> ()): string?
	local waits, tries = 0, 0
	while not session.stop do
		local ok, result, idOrError = pcall(function()
			return AssetService:CreateAssetAsync(em, Enum.AssetType.Mesh, {
				Name = name,
				Description = "Road mesh generated by the Road Builder plugin.",
			})
		end)
		if ok and result == Enum.CreateAssetResult.Success then
			return "rbxassetid://" .. tostring(idOrError)
		end
		local why = if ok then tostring(result) .. ": " .. tostring(idOrError) else tostring(result)
		local barred = Config.uploadBarred(why)
		if barred then
			session.stop, session.why = "barred", barred
		elseif ok and result == Enum.CreateAssetResult.PermissionDenied then
			session.stop, session.why = "permission", why
		elseif Config.uploadLimited(why) then
			waits += 1
			if waits > #LIMIT_WAITS then
				session.stop, session.why = "limit", why
			else
				session.waited += LIMIT_WAITS[waits]
				progress(string.format("Roblox's upload limit was reached: waiting %d seconds before trying again (%d of %d)...",
					LIMIT_WAITS[waits], waits, #LIMIT_WAITS))
				task.wait(LIMIT_WAITS[waits])
			end
		else
			tries += 1
			if tries >= 2 then
				session.stop, session.why = "failed", why
			else
				task.wait(RETRY_WAIT)
			end
		end
	end
	return nil
end

-- A MeshPart of the mesh at uri, or nil (it won't load: not processed yet, taken down, ...).
local function meshPartOf(uri: string, fidelity: any): any?
	for attempt = 1, 4 do
		local ok, mp = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromUri(uri), {
				CollisionFidelity = fidelity,
				RenderFidelity = Enum.RenderFidelity.Precise,
			})
		end)
		if ok and mp then
			return mp
		end
		if attempt < 4 then
			task.wait(attempt)
		end
	end
	return nil
end

--------------------------------------------------------------------------------
-- Roads into meshes
--------------------------------------------------------------------------------

-- Whether what can go wrong (WARNING) has been accepted on this computer, before anything's uploaded from it: as kept once it is
-- (agree); or, from before that was kept, as meshes have been uploaded from here, or as the panel has a kind of piece set so.
local AGREED_KEY = "RoadBuilder_MeshesAgreed"
-- (kept once it's accepted with "Don't show this again" ticked)
GeneratedMeshes.WARNING_OFF = "RoadBuilder_MeshWarningOff"
function GeneratedMeshes.agree()
	plugin:SetSetting(AGREED_KEY, true)
end
function GeneratedMeshes.agreed(): boolean
	if plugin:GetSetting(AGREED_KEY) == true or plugin:GetSetting(GeneratedMeshes.WARNING_OFF) == true
		or next(readCache().ids) ~= nil then
		return true
	end
	for _, list in { Config.PIECE_KEYS, Config.OTHER_PIECE_KEYS, { "BankedAs" } } do
		for _, k in list do
			if Config.S[k] == "Generated Mesh" then
				return true
			end
		end
	end
	return false
end

-- A build's uploading, shared by every road it makes meshes of: stop (once set, nothing more is uploaded; see upload)
-- and why, and the totals so far (fewer: parts left underneath to collide taken out, see Colliders); cloud: how many
-- roads a copy from the Creator Store left as parts, asked: how many wait for its warning to be accepted (see convertBuilt).
local function newSession(): any
	return {
		stop = nil, why = nil, parts = 0, meshes = 0, uploaded = 0, reused = 0, kept = 0, waited = 0, unloaded = 0, cloud = 0,
		fewer = 0, asked = 0,
	}
end
GeneratedMeshes.newSession = newSession

-- Makes model's plain parts that `keep` takes (blocks, wedges, cylinders, carrying nothing such as a texture) into
-- meshes, those of one look (material, color, ...) together, in chunks along the way they spread furthest (no more than
-- MAX_EXTENT studs across), less the faces the road's other parts hide (see coverOf; a chunk hidden whole needs no
-- mesh) and with faces in one plane merged (see lay): a mesh that only shows takes as many pieces as an EditableMesh
-- holds once laid so; one that collides, as many as their own faces would fill. collision: "Mesh" (the meshes collide
-- where the parts did, the parts gone) or else the parts that collide stay, invisible, under meshes that don't (the
-- rest go). session (see newSession) keeps count; progress(text) tells how it's going. model needn't be in the place
-- yet.
function GeneratedMeshes.convert(model: any, keep: any, collision: string?, session: any, progress: (string) -> ())
	local hide = collision ~= "Mesh"
	-- the parts by the container they're in, then by look
	local containers: { any } = {}
	local function visit(container: any)
		local looks: { [string]: { any } } = {}
		for _, c in container:GetChildren() do
			if c:IsA("Model") or c:IsA("Folder") then
				visit(c)
			elseif c:IsA("BasePart") and #c:GetChildren() == 0 and c.Transparency < 1 and keep(c) then
				local pc = pieceOf(c)
				if pc then
					local color = c.Color
					local look = table.concat({
						c.Material.Name, c.MaterialVariant, string.format("%d,%d,%d", math.round(color.R * 255),
							math.round(color.G * 255), math.round(color.B * 255)), tostring(c.Transparency), tostring(c.Reflectance),
						tostring(c.CastShadow), tostring(c.CanCollide), tostring(c.CanQuery), tostring(c.CanTouch),
					}, "|")
					local lift = c:GetAttribute(LIFT)
					pc.lift = if typeof(lift) == "Vector3" then lift else nil
					looks[look] = looks[look] or {}
					table.insert(looks[look], pc)
				end
			end
		end
		if next(looks) then
			table.insert(containers, { container = container, looks = looks })
		end
	end
	visit(model)

	-- The chunks the pieces are laid in (as a road is before any of it is made into meshes: what's made of it looks the
	-- same, so covers, see coverOf, hide what it hides), each { container, look, pieces, laid (a mesh that only shows) }.
	progress("Laying out road meshes...")
	local covers: any = nil
	local function chunksOf(): { any }
		local chunks: { any } = {}
		-- pieces (of one look, in order along the way they spread) laid as a mesh that only shows, split in two (and so on)
		-- where they make more triangles or vertices than an EditableMesh holds
		local function place(container: any, look: string, pieces: { any })
			breathe()
			local laid = lay(pieces, covers)
			if (#laid.tris > 3 * MAX_TRIS or #laid.pos > MAX_VERTS) and #pieces > 1 then
				local half = #pieces // 2
				place(container, look, table.move(pieces, 1, half, 1, {}))
				place(container, look, table.move(pieces, half + 1, #pieces, 1, {}))
			else
				table.insert(chunks, { container = container, look = look, pieces = pieces, laid = laid })
			end
		end
		for _, entry in containers do
			local names = {}
			for look in entry.looks do
				table.insert(names, look)
			end
			table.sort(names)
			for _, look in names do
				local list = entry.looks[look]
				-- (along the way they spread furthest, in the order they were built where level)
				local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
				for i, pc in list do
					lo, hi = lo:Min(pc.cf.Position), hi:Max(pc.cf.Position)
					pc.order = i
				end
				local span = hi - lo
				local axis = if span.X >= span.Z then Vector3.xAxis else Vector3.zAxis
				table.sort(list, function(a: any, b: any): boolean
					local da, db = a.cf.Position:Dot(axis), b.cf.Position:Dot(axis)
					if da ~= db then
						return da < db
					end
					return a.order < b.order
				end)
				-- (a mesh that collides keeps to what its parts make, so Roblox's shape for its collision stays as fine; one
				-- that only shows takes as many as fit once laid, see place)
				local collides = list[1].part.CanCollide and not hide
				local current: any = nil
				local function close()
					if current and not collides then
						place(current.container, look, current.pieces)
					end
					current = nil
				end
				for _, pc in list do
					if current then
						local clo, chi = current.lo:Min(pc.lo), current.hi:Max(pc.hi)
						local extent = chi - clo
						if (collides and (current.tris + pc.tris > MAX_TRIS or current.verts + pc.verts > MAX_VERTS))
							or math.max(extent.X, extent.Y, extent.Z) > MAX_EXTENT
						then
							close()
						else
							current.lo, current.hi = clo, chi
							current.tris += pc.tris
							current.verts += pc.verts
							table.insert(current.pieces, pc)
						end
					end
					if not current then
						current = {
							container = entry.container, look = look, pieces = { pc }, lo = pc.lo, hi = pc.hi, tris = pc.tris,
							verts = pc.verts,
						}
						if collides then
							table.insert(chunks, current)
						end
					end
				end
				close()
			end
		end
		return chunks
	end
	-- A piece laid level for a mesh (see roadSurface: its part carries how far it would have stood, LIFT) touching one of
	-- its look in another mesh: faces in one plane in two meshes would flicker against each other, so it goes back to
	-- where it would have stood (those all in one mesh stay level). Whether any did.
	local function apart(chunks: { any }): boolean
		local groups: { [any]: { [string]: { number } } } = {}
		for n, chunk in chunks do
			local looks = groups[chunk.container] or {}
			groups[chunk.container] = looks
			looks[chunk.look] = looks[chunk.look] or {}
			table.insert(looks[chunk.look], n)
		end
		local back: { any } = {}
		for _, looks in groups do
			for _, ns in looks do
				if #ns > 1 then
					-- (the pieces by the cells their bounds reach, each with its chunk)
					local cells: { [number]: { any } } = {}
					local function each(pc: any, fn: (number) -> ())
						local lo, hi = pc.lo, pc.hi
						for x = math.floor(lo.X / COVER_CELL), math.floor(hi.X / COVER_CELL) do
							for y = math.floor(lo.Y / COVER_CELL), math.floor(hi.Y / COVER_CELL) do
								for z = math.floor(lo.Z / COVER_CELL), math.floor(hi.Z / COVER_CELL) do
									fn(((x + 32768) * 65536 + (y + 32768)) * 65536 + (z + 32768))
								end
							end
						end
					end
					for _, n in ns do
						for _, pc in chunks[n].pieces do
							pc.chunk = n
							each(pc, function(k: number)
								local list = cells[k]
								if not list then
									list = {}
									cells[k] = list
								end
								table.insert(list, pc)
							end)
						end
					end
					for _, n in ns do
						for _, pc in chunks[n].pieces do
							if pc.lift then
								local touching = false
								each(pc, function(k: number)
									for _, o in cells[k] do
										if not touching and o.chunk ~= n and pc.lo.X <= o.hi.X + 0.01 and o.lo.X <= pc.hi.X + 0.01
											and pc.lo.Y <= o.hi.Y + 0.01 and o.lo.Y <= pc.hi.Y + 0.01 and pc.lo.Z <= o.hi.Z + 0.01
											and o.lo.Z <= pc.hi.Z + 0.01
										then
											touching = true
										end
									end
								end)
								if touching then
									table.insert(back, pc)
								end
							end
						end
					end
				end
			end
		end
		for _, pc in back do
			local part = pc.part
			part.CFrame += pc.lift
			part:SetAttribute(LIFT, nil)
			for k, v in pieceOf(part) :: any do
				pc[k] = v
			end
			pc.lift = nil
		end
		return #back > 0
	end
	local chunks: { any } = {}
	for round = 1, 6 do
		covers = coverOf(model)
		chunks = chunksOf()
		if round == 6 or not apart(chunks) then
			break
		end
	end

	local cache = readCache()
	-- (the parts left underneath to collide)
	local underneath: { any } = {}
	for n, chunk in chunks do
		breathe()
		local first = chunk.pieces[1].part
		-- (named as most of it is: its parts weighed by their biggest faces, so many small ones don't name a few long
		-- ones, as a bike symbol's bits would the lines beside them)
		local weights: { [string]: number } = {}
		local name, most = first.Name, -1
		for _, pc in chunk.pieces do
			local nm, s = pc.part.Name, pc.part.Size
			weights[nm] = (weights[nm] or 0) + math.max(s.X * s.Y, s.Y * s.Z, s.Z * s.X)
			if weights[nm] > most then
				name, most = nm, weights[nm]
			end
		end
		progress(string.format("Making road meshes: %s, %d of %d...", name, n, #chunks))
		local collides = first.CanCollide and not hide
		-- (a mesh that collides keeps every face, so Roblox's shape for its collision has no holes)
		local laid = chunk.laid or lay(chunk.pieces, if collides then nil else covers)
		local mp: any = nil
		if #laid.tris > 0 then
			local key = keyOf(laid, laid.size)
			local fidelity = if collides then Enum.CollisionFidelity.PreciseConvexDecomposition else Enum.CollisionFidelity.Box
			local uri = cache.ids[key]
			if type(uri) == "string" then
				mp = meshPartOf(uri, fidelity)
				if mp then
					session.reused += 1
				else
					-- (it won't load any more: uploaded again below)
					remember(key, nil)
				end
			end
			if not mp and not session.stop then
				local em = editableOf(laid)
				if not em then
					session.stop, session.why = "memory", "Studio's memory for editable meshes ran out"
				else
					local fresh = upload(em, "RoadBuilder " .. name .. " Mesh", session, progress)
					em:Destroy()
					if fresh then
						session.uploaded += 1
						remember(key, fresh)
						cache = readCache()
						mp = meshPartOf(fresh, fidelity)
						if not mp then
							session.unloaded += 1
						end
					end
				end
			end
		end
		if mp or #laid.tris == 0 then
			-- (every face of a chunk hidden in other parts: no mesh, its parts go as they would)
			if mp then
				mp.Name = name
				mp.Anchored = true
				mp.CFrame = CFrame.new(laid.center)
				mp.Material = first.Material
				mp.MaterialVariant = first.MaterialVariant
				mp.Color = first.Color
				mp.Transparency = first.Transparency
				mp.Reflectance = first.Reflectance
				mp.CastShadow = first.CastShadow
				if first.CanCollide and hide then
					-- (the parts collide, and take raycasts and touches, as before; the mesh only shows)
					mp.CanCollide, mp.CanQuery, mp.CanTouch = false, false, false
				else
					mp.CanCollide, mp.CanQuery, mp.CanTouch = first.CanCollide, first.CanQuery, first.CanTouch
				end
				mp.Parent = chunk.container
				session.meshes += 1
			end
			for _, pc in chunk.pieces do
				if first.CanCollide and hide then
					pc.part.Transparency = 1
					pc.part.CastShadow = false
					-- (level with the mesh, as it shows them: see roadSurface)
					pc.part:SetAttribute(LIFT, nil)
					table.insert(underneath, pc.part)
				else
					pc.part:Destroy()
				end
			end
			session.parts += #chunk.pieces
		else
			session.kept += #chunk.pieces
		end
	end
	-- (those left underneath to collide made fewer where that changes nothing: see Colliders)
	if #underneath > 0 then
		session.fewer += Colliders.simplify(underneath)
	end
	-- (pieces laid level for a mesh but left as parts after all, an upload failing say: back where they would have
	-- stood, so they don't flicker against the pieces they overlap; those left underneath stay level with the mesh)
	for _, d in model:GetDescendants() do
		local lift = d:IsA("BasePart") and d:GetAttribute(LIFT)
		if lift then
			if typeof(lift) == "Vector3" and d.Transparency < 1 then
				d.CFrame += lift
			end
			d:SetAttribute(LIFT, nil)
		end
	end
end

-- Makes the meshes of model, just built with settings `set` (whole: see Materials.classes), where any of its pieces are to be Generated Meshes,
-- into session (nil: a new one; see newSession). Returns that, or what it was given where none are. A copy of the plugin from the
-- Creator Store can't upload (see Config.CLOUD_PLUGIN): it only counts those (session.cloud), left as parts; and so are
-- they (session.asked) till the warning's been accepted on this computer (see agreed): a place can come with such roads.
function GeneratedMeshes.convertModel(model: any, set: any, whole: string?, session: any, progress: (string) -> ()): any
	local keep = Materials.kindFilter(set, "Generated Mesh", model, whole)
	if not keep then
		return session
	end
	session = session or newSession()
	if Config.CLOUD_PLUGIN then
		session.cloud += 1
	elseif not GeneratedMeshes.agreed() then
		session.asked += 1
	else
		local collision = set.GeneratedMeshCollision or DEFAULTS.GeneratedMeshCollision
		-- (a gate's arm, or a signal's, turns: made of meshes of its own, no face of it or of what it's on left out for the other)
		local arms = {}
		for _, d in model:GetDescendants() do
			if d:IsA("Model") and d.Name == "Arm" and d.Parent ~= nil then
				table.insert(arms, { arm = d, on = d.Parent })
			end
		end
		for _, a in arms do
			a.arm.Parent = nil
		end
		GeneratedMeshes.convert(model, keep, collision, session, progress)
		for _, a in arms do
			a.arm.Parent = a.on
			GeneratedMeshes.convert(a.arm, keep, collision, session, progress)
		end
	end
	return session
end

-- Makes the meshes of every road just built (built: as buildNetwork gives them), so. Returns the session, or nil where no road has any.
function GeneratedMeshes.convertBuilt(built: { any }, progress: (string) -> ()): any?
	local session: any = nil
	for _, b in built do
		local set = b.rec and b.rec.settings
		if set then
			session = GeneratedMeshes.convertModel(b.model, set, nil, session, progress)
		end
	end
	return session
end

-- What a session did, for the status line.
function GeneratedMeshes.describe(session: any): string
	if session.cloud > 0 then
		return string.format(" %d of what's set to Generated Mesh stayed as parts: only a copy of the plugin installed "
			.. "locally (a file in your Plugins folder) can upload meshes, not one installed from the Creator Store.",
			session.cloud)
	elseif session.asked > 0 then
		return string.format(" %d of what's set to Generated Mesh stayed as parts: nothing is uploaded from this computer until "
			.. "you've accepted its warning. Press Read The Generated Mesh Warning (More > Part, Union Or Mesh), accept it, then rebuild "
			.. "them.", session.asked)
	end
	local text = string.format(" Generated meshes: %d part(s) made into %d mesh(es) (%d uploaded, %d reused).", session.parts,
		session.meshes, session.uploaded, session.reused)
	if session.fewer > 0 then
		text ..= string.format(" %d fewer part(s) left underneath to collide.", session.fewer)
	end
	if session.waited > 0 then
		text ..= string.format(" Waited %d s for Roblox's upload limit.", session.waited)
	end
	if session.kept > 0 then
		local why = if session.stop == "limit"
			then "Roblox's upload limit was reached; rebuild in a while to try again"
			elseif session.stop == "barred" then session.why .. ", then rebuild"
			elseif session.stop == "permission"
			then "Roblox refused the upload: the plugin must be installed locally and you signed in, allowed to upload"
			elseif session.stop == "memory" then "Studio ran out of memory for editable meshes"
			elseif session.stop then "an upload failed: " .. tostring(session.why)
			else "a mesh uploaded wouldn't load yet; rebuild in a while to try again"
		text ..= string.format(" %d part(s) stayed as parts (%s).", session.kept, why)
	end
	return text
end

return GeneratedMeshes
