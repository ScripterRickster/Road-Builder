--[[
	GeneratedMeshes: A Generated road's kinds of piece set to "Generated Mesh" (see RoadAs) made into meshes once it's
	built (convertBuilt): their plain parts, by look, laid as triangles into EditableMeshes of up to 20,000 triangles
	each, uploaded to Roblox as Mesh assets (AssetService:CreateAssetAsync) and put in in their place as MeshParts made
	from those. Faces hidden inside the road's other parts (a line's underside in the road, the ends where pieces butt
	together, a curb's rounded edge inside the curb, ...) are left out (see coverOf), but not from a mesh that collides.
	A mesh with the very same triangles as one uploaded before is not uploaded again (see the cache).
	Pieces that collide keep colliding as the parts did (Invisible Parts: they stay underneath, invisible) or as the mesh
	does (Mesh). Whatever can't be made a mesh (an upload refused, Roblox's upload limit reached, ...) stays as parts,
	so the road is never left with pieces missing. WARNING: what can go wrong, for the panel to show before any kind
	is set to it.
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)
local CustomMaterials = require(script.Parent.CustomMaterials)
require(script.Parent.Unions)

local plugin = PluginRef.plugin
local AssetService = Config.AssetService
local DEFAULTS = Config.DEFAULTS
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
-- texture coordinates: studs times this, each face seen square on (a material tiles on a MeshPart by its own size as on
-- a part, whatever they are; they're there for textures)
local UV_SCALE = 1 / 8
-- the meshes uploaded, by their triangles (see keyOf), kept in the plugin's settings: at most CACHE_SIZE, the oldest
-- forgotten first
local CACHE_KEY = "RoadBuilder_MeshAssets_v1"
local CACHE_SIZE = 400
-- seconds waited, one after another, while Roblox's upload limit is reached, before giving up on uploading for this
-- build; and before trying a failed upload once more
local LIMIT_WAITS = { 5, 15, 30 }
local RETRY_WAIT = 2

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
	"Collision: with Generated Mesh Collision on Invisible Parts (the default) the parts stay underneath, invisible, so "
		.. "cars and players collide just as before, but the road has as many instances as before. On Mesh the parts go "
		.. "and the meshes collide themselves, but Roblox only approximates a mesh's shape with convex pieces: cars and "
		.. "players may bump, float, snag or fall through in places, worst round curves.",
	"Editing: a mesh can't be edited piece by piece; change the settings and rebuild instead. Undo puts the road back as "
		.. "it was, but uploads can't be undone: the meshes stay on your account.",
	"Looks: meshes are the same shapes, materials and colors as the parts they replace (round pieces get many flat "
		.. "sides), less the faces hidden inside other parts (a line's underside in the road, the ends where pieces butt "
		.. "together), so they have fewer triangles than the parts. Parts carrying a texture or decal (texture "
		.. "markings), custom meshes and unions stay as they are.",
	"Size: a mesh holds at most 20,000 triangles, so a big road is split into several meshes, by look (material and "
		.. "color).",
	"Saving and sharing: the place keeps only the meshes' asset IDs, so it stays small, but the meshes load from Roblox "
		.. "for everyone. If one fails to load (moderated, or not allowed in someone else's experience), that piece "
		.. "of road is missing there until it's rebuilt.",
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
-- normal) lies inside one of them other than part own, so that nothing can see the triangle. (Each part being convex,
-- a triangle whose corners lie in one lies in it whole; a cylinder counts by the polygon inside its round with the
-- fewest sides it could be drawn with.)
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
	local stamp = 0
	return function(a: any, b: any, c: any, n: any, own: any): boolean
		local off = n * COVER_GAP
		local pa, pb, pc = a + off, b + off, c + off
		local lo, hi = pa:Min(pb):Min(pc), pa:Max(pb):Max(pc)
		stamp += 1
		for x = math.floor(lo.X / COVER_CELL), math.floor(hi.X / COVER_CELL) do
			for y = math.floor(lo.Y / COVER_CELL), math.floor(hi.Y / COVER_CELL) do
				for z = math.floor(lo.Z / COVER_CELL), math.floor(hi.Z / COVER_CELL) do
					local list = cells[key(x, y, z)]
					if list then
						for _, s in list do
							if s.seen ~= stamp then
								s.seen = stamp
								if s.part ~= own and inside(s, pa) and inside(s, pb) and inside(s, pc) then
									return true
								end
							end
						end
					end
				end
			end
		end
		return false
	end
end

-- Lays a chunk's pieces out as triangles about the middle of their vertices' bounds: positions (relative to it),
-- triangles (3 vertex numbers each, turned to face outward: counterclockwise seen from outside), each triangle
-- corner's texture coordinates (by their number in uvs), and that middle and the bounds' size. (A MeshPart's mesh is
-- centred on its vertices' bounds, so it's placed by that middle.) With covers (see coverOf), triangles nothing can
-- see are left out, and the vertices only they used.
local function lay(pieces: { any }, covers: ((any, any, any, any, any) -> boolean)?): any
	local pos: { any }, tris: { number }, triUV: { number } = {}, {}, {}
	-- (each texture coordinate's point and the axis its face is seen along: 1 Y, 2 X, 3 Z)
	local uvAt: { any }, uvAxis: { number } = {}, {}
	-- polygon ps (world points in order round it, of part own) facing away from `inside`: a fan of triangles from its
	-- first corner, or (fromMiddle: a cylinder's end, which other parts may hide some of) from its middle where that
	-- leaves fewer, less those covered; ids (optional) = vertex numbers it shares with its neighbours (a cylinder's
	-- sides: smooth)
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
		local ax, ay, az = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
		local axis = if ay >= ax and ay >= az then 1 elseif ax >= az then 2 else 3
		local vid, uvid = {}, {}
		for _, t in kept do
			for _, j in t do
				if not uvid[j] then
					if ids and j <= count then
						vid[j] = ids[j]
					else
						table.insert(pos, at(j))
						vid[j] = #pos
					end
					table.insert(uvAt, at(j))
					table.insert(uvAxis, axis)
					uvid[j] = #uvAt
				end
				table.insert(tris, vid[j])
				table.insert(triUV, uvid[j])
			end
		end
	end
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
				end
			end
			for k = 1, m do
				local k2 = k % m + 1
				polygon({ ends[1][k], ends[2][k], ends[2][k2], ends[1][k2] }, inside, own,
					{ ring[1][k], ring[2][k], ring[2][k2], ring[1][k2] })
			end
			polygon(ends[1], inside, own, nil, covers ~= nil)
			polygon(ends[2], inside, own, nil, covers ~= nil)
		else
			local faces = if pc.shape == "Wedge" then WEDGE_FACES else BLOCK_FACES
			-- (a point inside it: a wedge's slope runs through its box's middle)
			local inside = if pc.shape == "Wedge" then cf * Vector3.new(0, -h.Y / 3, h.Z / 3) else cf.Position
			for _, face in faces do
				local ps = {}
				for k, c in face do
					ps[k] = cf * Vector3.new(c[1] * h.X, c[2] * h.Y, c[3] * h.Z)
				end
				polygon(ps, inside, own)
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
	return string.format("%08x%08x:%d:%d:%.3f,%.3f,%.3f", h1, h2, #laid.pos, #laid.tris // 3, size.X, size.Y, size.Z)
end

--------------------------------------------------------------------------------
-- Uploading
--------------------------------------------------------------------------------

local function readCache(): any
	local c = plugin:GetSetting(CACHE_KEY)
	if type(c) ~= "table" or type(c.ids) ~= "table" or type(c.order) ~= "table" then
		c = { ids = {}, order = {} }
	end
	return c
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

-- Whether a refusal reads as Roblox's upload limit (too many uploads too fast, or for now).
local function limited(why: string): boolean
	local low = why:lower()
	for _, words in {
		"429", "too many", "rate limit", "ratelimit", "rate-limit", "rate limited", "throttl", "quota", "cooldown",
		"try again later", "slow down",
	} do
		if low:find(words, 1, true) then
			return true
		end
	end
	return false
end

-- Uploads em as a Mesh asset: its URI, or nil with session.stop set (and session.why) once uploading should stop for
-- this build: "permission" (refused), "limit" (Roblox's upload limit held through every wait) or "failed" (failing
-- again on a second try).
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
		if ok and result == Enum.CreateAssetResult.PermissionDenied then
			session.stop, session.why = "permission", why
		elseif limited(why) then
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

-- A build's uploading, shared by every road it makes meshes of: stop (once set, nothing more is uploaded; see upload)
-- and why, and the totals so far; cloud: how many roads a copy from the Creator Store left as parts (see convertBuilt).
local function newSession(): any
	return {
		stop = nil, why = nil, parts = 0, meshes = 0, uploaded = 0, reused = 0, kept = 0, waited = 0, unloaded = 0, cloud = 0,
	}
end
GeneratedMeshes.newSession = newSession

-- Which of a road's parts are made into meshes, by the settings it was built with (those of the kinds of piece set to
-- Generated Mesh: see Materials.kindFilter), or nil where none are.
function GeneratedMeshes.filter(set: any): any
	return Materials.kindFilter(set, "Generated Mesh")
end

-- Makes model's plain parts that `keep` takes (blocks, wedges, cylinders, carrying nothing such as a texture) into
-- meshes, those of one look (material, color, ...) together, in chunks along the way they spread furthest as many as
-- an EditableMesh holds (and no more than MAX_EXTENT studs across), less the faces the road's other parts hide (see
-- coverOf; a chunk hidden whole needs no mesh). collision: "Mesh" (the meshes collide where the parts did, the parts
-- gone) or else the parts that collide stay, invisible, under meshes that don't (the rest go). session (see
-- newSession) keeps count; progress(text) tells how it's going. model needn't be in the place yet.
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

	local chunks: { any } = {}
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
			local current: any = nil
			for _, pc in list do
				if current then
					local clo, chi = current.lo:Min(pc.lo), current.hi:Max(pc.hi)
					local extent = chi - clo
					if current.tris + pc.tris > MAX_TRIS or current.verts + pc.verts > MAX_VERTS
						or math.max(extent.X, extent.Y, extent.Z) > MAX_EXTENT
					then
						current = nil
					else
						current.lo, current.hi = clo, chi
						current.tris += pc.tris
						current.verts += pc.verts
						table.insert(current.pieces, pc)
					end
				end
				if not current then
					current = { container = entry.container, pieces = { pc }, lo = pc.lo, hi = pc.hi, tris = pc.tris, verts = pc.verts }
					table.insert(chunks, current)
				end
			end
		end
	end

	local cache = readCache()
	-- (what hides faces, as the road is before any of it is made into meshes: what's made of it looks the same)
	local covers = coverOf(model)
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
		local laid = lay(chunk.pieces, if collides then nil else covers)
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
				else
					pc.part:Destroy()
				end
			end
			session.parts += #chunk.pieces
		else
			session.kept += #chunk.pieces
		end
	end
end

-- Makes the meshes of every road just built (built: as buildNetwork gives them) whose settings set kinds of piece to
-- Generated Mesh. Returns the session (see newSession), or nil where no road has any. A copy of the plugin from the
-- Creator Store can't upload (see Config.CLOUD_PLUGIN): it only counts those roads (session.cloud), left as parts.
function GeneratedMeshes.convertBuilt(built: { any }, progress: (string) -> ()): any?
	local session: any = nil
	for _, b in built do
		local set = b.rec and b.rec.settings
		local keep = set and GeneratedMeshes.filter(set)
		if keep then
			session = session or newSession()
			if Config.CLOUD_PLUGIN then
				session.cloud += 1
			else
				GeneratedMeshes.convert(b.model, keep, set.GeneratedMeshCollision or DEFAULTS.GeneratedMeshCollision, session,
					progress)
			end
		end
	end
	return session
end

-- What a session did, for the status line.
function GeneratedMeshes.describe(session: any): string
	if session.cloud > 0 then
		return string.format(" %d road(s) set to Generated Mesh were left as parts: only a copy of the plugin installed "
			.. "locally (a file in your Plugins folder) can upload meshes, not one installed from the Creator Store.",
			session.cloud)
	end
	local text = string.format(" Generated meshes: %d part(s) made into %d mesh(es) (%d uploaded, %d reused).", session.parts,
		session.meshes, session.uploaded, session.reused)
	if session.waited > 0 then
		text ..= string.format(" Waited %d s for Roblox's upload limit.", session.waited)
	end
	if session.kept > 0 then
		local why = if session.stop == "limit"
			then "Roblox's upload limit was reached; rebuild in a while to try again"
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
