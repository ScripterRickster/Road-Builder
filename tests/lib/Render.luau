--!native
--!nocheck
--[[
	Pictures of what the plugin built, for checking it by eye and comparing runs pixel for pixel.

	A small software renderer: every part (blocks, Roblox wedges, cylinders, balls; a union by its pieces; anything else
	by its box) is cut into triangles, lit from above and drawn with a depth buffer in an orthographic view: "top"
	(straight down), "iso" (from above at an angle, to see heights) or a zoomed top view of one area. Textures on parts
	are drawn from the images the plugin uploaded (Markings As: Texture). Part edges are outlined so pieces, gaps and
	overlaps show. PNGs are written without any image library.
]]

local serde = require("@lune/serde")
local DataTypes = require("../mock/DataTypes")
local Instances = require("../mock/Instances")
local Engine = require("../mock/Engine")

local K = Instances.K
local Vector3 = DataTypes.Vector3

local Render = {}

local sqrt, floor, ceil, min, max, abs = math.sqrt, math.floor, math.ceil, math.min, math.max, math.abs

-- the faces of each shape, in its unit box (corners at +-1), each a polygon
local BOX_FACES = {
	{ normal = "Right", { 1, -1, -1 }, { 1, 1, -1 }, { 1, 1, 1 }, { 1, -1, 1 } },
	{ normal = "Left", { -1, -1, -1 }, { -1, -1, 1 }, { -1, 1, 1 }, { -1, 1, -1 } },
	{ normal = "Top", { -1, 1, -1 }, { -1, 1, 1 }, { 1, 1, 1 }, { 1, 1, -1 } },
	{ normal = "Bottom", { -1, -1, -1 }, { 1, -1, -1 }, { 1, -1, 1 }, { -1, -1, 1 } },
	{ normal = "Back", { -1, -1, 1 }, { 1, -1, 1 }, { 1, 1, 1 }, { -1, 1, 1 } },
	{ normal = "Front", { -1, -1, -1 }, { -1, 1, -1 }, { 1, 1, -1 }, { 1, -1, -1 } },
}
-- (a WedgePart's cross-section is the triangle (-Y, +Z), (+Y, +Z), (-Y, -Z): its slope faces front and up)
local WEDGE_FACES = {
	{ normal = "Bottom", { -1, -1, -1 }, { 1, -1, -1 }, { 1, -1, 1 }, { -1, -1, 1 } },
	{ normal = "Back", { -1, -1, 1 }, { 1, -1, 1 }, { 1, 1, 1 }, { -1, 1, 1 } },
	{ normal = "Front", { -1, -1, -1 }, { -1, 1, 1 }, { 1, 1, 1 }, { 1, -1, -1 } },
	{ normal = "Left", { -1, -1, -1 }, { -1, -1, 1 }, { -1, 1, 1 } },
	{ normal = "Right", { 1, -1, -1 }, { 1, 1, 1 }, { 1, -1, 1 } },
}

local function faceList(shape)
	if shape == "Wedge" then
		return WEDGE_FACES
	elseif shape == "Cylinder" then
		local faces = {}
		local n = 20
		local capL, capR = { normal = "Left" }, { normal = "Right" }
		for i = 0, n - 1 do
			local a0, a1 = i / n * 2 * math.pi, (i + 1) / n * 2 * math.pi
			local y0, z0, y1, z1 = math.cos(a0), math.sin(a0), math.cos(a1), math.sin(a1)
			table.insert(faces, { { -1, y0, z0 }, { 1, y0, z0 }, { 1, y1, z1 }, { -1, y1, z1 } })
			table.insert(capL, { -1, y0, z0 })
			table.insert(capR, 1, { 1, y0, z0 })
		end
		table.insert(faces, capL)
		table.insert(faces, capR)
		return faces
	elseif shape == "Ball" then
		local faces = {}
		local rings, segs = 8, 14
		local function p(i, j)
			local t, f = i / rings * math.pi, j / segs * 2 * math.pi
			return { math.sin(t) * math.cos(f), math.cos(t), math.sin(t) * math.sin(f) }
		end
		for i = 0, rings - 1 do
			for j = 0, segs - 1 do
				table.insert(faces, { p(i, j), p(i + 1, j), p(i + 1, j + 1), p(i, j + 1) })
			end
		end
		return faces
	end
	return BOX_FACES
end

-- Every texture on one face of a part, bottom layer first (a higher ZIndex is drawn over a lower one), or nil
local function texturesOf(world, part, face)
	local layers = {}
	for _, c in part[K].children do
		local st = c[K]
		if st.cls.name == "Texture" and (st.p.Face and st.p.Face.Name or "Front") == face then
			-- (the image: ColorMapContent / TextureContent, or the older Texture id)
			local content = st.p.ColorMapContent or st.p.TextureContent
			local uri = if content and content.Uri then content.Uri else tostring(st.p.Texture or "")
			local id = uri:match("rbxassetid://(%d+)")
			local asset = id and world.assets[tonumber(id)]
			if asset and asset.pixels then
				table.insert(layers, {
					asset = asset,
					tileU = st.p.StudsPerTileU or 2,
					tileV = st.p.StudsPerTileV or 2,
					color = st.p.Color3,
					transparency = st.p.Transparency or 0,
					z = st.p.ZIndex or 1,
					order = #layers,
				})
			end
		end
	end
	if #layers == 0 then
		return nil
	end
	table.sort(layers, function(a, b)
		if a.z ~= b.z then
			return a.z < b.z
		end
		return a.order < b.order
	end)
	return layers
end

-- Triangles for every visible part under roots: { a, b, c (Vector3), normal, color (r, g, b 0-255), id, tex? }
function Render.collect(roots, world)
	local tris = {}
	local id = 0
	for _, root in roots do
		local list = if root[K].cls.isA.BasePart then { root } else {}
		for _, d in root:GetDescendants() do
			if d[K].cls.isA.BasePart then
				table.insert(list, d)
			end
		end
		for _, part in list do
			local st = part[K]
			local transparency = st.p.Transparency or 0
			if transparency < 0.95 then
				for _, piece in Engine.piecesOf(part) do
					id += 1
					local cf, half = piece.cf, piece.size / 2
					local hx, hy, hz = half.X, half.Y, half.Z
					local shape = piece.shape
					if shape == "Ball" then
						local r = min(hx, hy, hz)
						hx, hy, hz = r, r, r
					elseif shape == "Cylinder" then
						local r = min(hy, hz)
						hy, hz = r, r
					end
					local col = piece.color or st.p.Color
					local cr, cg, cb = 163, 162, 165
					if col then
						cr, cg, cb = col.R * 255, col.G * 255, col.B * 255
					end
					-- (a point inside the shape, to turn each face's normal outward: a wedge's slope runs through its
					-- box's middle, so its vertices' middle)
					local center = if shape == "Wedge" then cf * Vector3.new(0, -hy / 3, hz / 3) else cf.Position
					for _, face in faceList(shape) do
						local pts = {}
						local local_ = {}
						for i = 1, #face do
							local v = face[i]
							local l = Vector3.new(v[1] * hx, v[2] * hy, v[3] * hz)
							local_[i] = l
							pts[i] = cf * l
						end
						local n = (pts[2] - pts[1]):Cross(pts[3] - pts[1])
						if n.Magnitude > 1e-12 then
							n = n.Unit
							local fc = Vector3.zero
							for _, p in pts do
								fc += p
							end
							fc /= #pts
							if n:Dot(fc - center) < 0 then
								n = -n
							end
							local tex = face.normal and texturesOf(world, part, face.normal)
							local uv
							if tex then
								-- (Front: U along -X from the +X edge, V along -Y from the top; as a decal reads from outside)
								uv = {}
								for i, l in local_ do
									local u, v
									if face.normal == "Front" then
										u, v = hx - l.X, hy - l.Y
									elseif face.normal == "Back" then
										u, v = l.X + hx, hy - l.Y
									elseif face.normal == "Top" then
										u, v = l.X + hx, l.Z + hz
									else
										u, v = l.Z + hz, hy - l.Y
									end
									uv[i] = { u, v }
								end
							end
							for i = 2, #pts - 1 do
								table.insert(tris, {
									pts[1], pts[i], pts[i + 1], n, cr, cg, cb, id,
									if tex then { tex = tex, uv[1], uv[i], uv[i + 1] } else nil,
								})
							end
						end
					end
				end
			end
		end
	end
	return tris
end

local LIGHT = Vector3.new(0.35, 1, 0.25).Unit

-- view: { kind = "top" | "iso", maxPx = n, center = Vector3?, size = n? (a zoomed area, studs across) }
function Render.draw(tris, view)
	local R, U, F
	if view.kind == "iso" then
		F = Vector3.new(-1, -1.1, -0.8).Unit
		R = F:Cross(Vector3.yAxis).Unit
		U = R:Cross(F)
	else
		F = Vector3.new(0, -1, 0)
		R = Vector3.new(1, 0, 0)
		U = Vector3.new(0, 0, -1)
	end
	local rx, ry, rz, ux, uy, uz, fx, fy, fz = R.X, R.Y, R.Z, U.X, U.Y, U.Z, F.X, F.Y, F.Z
	-- bounds
	local lo1, hi1, lo2, hi2 = math.huge, -math.huge, math.huge, -math.huge
	if view.center and view.size then
		local c = view.center
		local cr, cu = c.X * rx + c.Y * ry + c.Z * rz, c.X * ux + c.Y * uy + c.Z * uz
		lo1, hi1, lo2, hi2 = cr - view.size / 2, cr + view.size / 2, cu - view.size / 2, cu + view.size / 2
	else
		for _, t in tris do
			for i = 1, 3 do
				local p = t[i]
				local a, b = p.X * rx + p.Y * ry + p.Z * rz, p.X * ux + p.Y * uy + p.Z * uz
				lo1, hi1, lo2, hi2 = min(lo1, a), max(hi1, a), min(lo2, b), max(hi2, b)
			end
		end
		if lo1 > hi1 then
			lo1, hi1, lo2, hi2 = -10, 10, -10, 10
		end
		local pad = max(hi1 - lo1, hi2 - lo2) * 0.03 + 2
		lo1, hi1, lo2, hi2 = lo1 - pad, hi1 + pad, lo2 - pad, hi2 + pad
	end
	local maxPx = view.maxPx or 1200
	local scale = min(maxPx / (hi1 - lo1), maxPx / (hi2 - lo2))
	if view.pxPerStud then
		scale = min(scale, view.pxPerStud)
	end
	local W, H = max(1, ceil((hi1 - lo1) * scale)), max(1, ceil((hi2 - lo2) * scale))
	local rgb = buffer.create(W * H * 3)
	local depth = buffer.create(W * H * 4)
	local ids = buffer.create(W * H * 4)
	-- background
	for i = 0, W * H - 1 do
		buffer.writeu8(rgb, i * 3, 200)
		buffer.writeu8(rgb, i * 3 + 1, 210)
		buffer.writeu8(rgb, i * 3 + 2, 220)
		buffer.writef32(depth, i * 4, math.huge)
	end
	for _, t in tris do
		local a, b, c = t[1], t[2], t[3]
		local n = t[4]
		-- (pieces are convex and their normals point outward: a face turned away is hidden)
		if n.X * fx + n.Y * fy + n.Z * fz > 1e-6 then
			continue
		end
		local x1, y1 = (a.X * rx + a.Y * ry + a.Z * rz - lo1) * scale, (hi2 - (a.X * ux + a.Y * uy + a.Z * uz)) * scale
		local x2, y2 = (b.X * rx + b.Y * ry + b.Z * rz - lo1) * scale, (hi2 - (b.X * ux + b.Y * uy + b.Z * uz)) * scale
		local x3, y3 = (c.X * rx + c.Y * ry + c.Z * rz - lo1) * scale, (hi2 - (c.X * ux + c.Y * uy + c.Z * uz)) * scale
		local d1, d2, d3 = a.X * fx + a.Y * fy + a.Z * fz, b.X * fx + b.Y * fy + b.Z * fz, c.X * fx + c.Y * fy + c.Z * fz
		local area = (x2 - x1) * (y3 - y1) - (x3 - x1) * (y2 - y1)
		if abs(area) > 1e-12 then
			local shade = 0.42 + 0.58 * max(0, n.X * LIGHT.X + n.Y * LIGHT.Y + n.Z * LIGHT.Z)
			local cr, cg, cb = t[5] * shade, t[6] * shade, t[7] * shade
			local id = t[8]
			local tex = t[9]
			local py0, py1 = max(0, floor(min(y1, y2, y3))), min(H - 1, ceil(max(y1, y2, y3)))
			for py = py0, py1 do
				local sy = py + 0.5
				-- (the row's span inside the triangle, from where its edges cross the row)
				local xl, xr = math.huge, -math.huge
				if (y1 <= sy) ~= (y2 <= sy) then
					local x = x1 + (sy - y1) * (x2 - x1) / (y2 - y1)
					xl, xr = min(xl, x), max(xr, x)
				end
				if (y2 <= sy) ~= (y3 <= sy) then
					local x = x2 + (sy - y2) * (x3 - x2) / (y3 - y2)
					xl, xr = min(xl, x), max(xr, x)
				end
				if (y3 <= sy) ~= (y1 <= sy) then
					local x = x3 + (sy - y3) * (x1 - x3) / (y1 - y3)
					xl, xr = min(xl, x), max(xr, x)
				end
				local px0, px1 = max(0, ceil(xl - 0.5)), min(W - 1, floor(xr - 0.5))
				for px = px0, px1 do
					local sx = px + 0.5
					local w1 = ((x2 - sx) * (y3 - sy) - (x3 - sx) * (y2 - sy)) / area
					local w2 = ((x3 - sx) * (y1 - sy) - (x1 - sx) * (y3 - sy)) / area
					local w3 = 1 - w1 - w2
					do
						local z = w1 * d1 + w2 * d2 + w3 * d3
						local o = py * W + px
						if z < buffer.readf32(depth, o * 4) - 1e-4 then
							buffer.writef32(depth, o * 4, z)
							buffer.writeu32(ids, o * 4, id)
							local r, g, bl = cr, cg, cb
							if tex then
								local uv1, uv2, uv3 = tex[1], tex[2], tex[3]
								local u = w1 * uv1[1] + w2 * uv2[1] + w3 * uv3[1]
								local v = w1 * uv1[2] + w2 * uv2[2] + w3 * uv3[2]
								for _, info in tex.tex do
									local asset = info.asset
									local iu = floor((u / info.tileU % 1) * asset.w) % asset.w
									local iv = floor((v / info.tileV % 1) * asset.h) % asset.h
									local po = (iv * asset.w + iu) * 4
									local alpha = buffer.readu8(asset.pixels, po + 3) / 255 * (1 - info.transparency)
									if alpha > 0 then
										local tc = info.color
										local tr = buffer.readu8(asset.pixels, po) * (if tc then tc.R else 1) * shade
										local tg = buffer.readu8(asset.pixels, po + 1) * (if tc then tc.G else 1) * shade
										local tb = buffer.readu8(asset.pixels, po + 2) * (if tc then tc.B else 1) * shade
										r, g, bl = r + (tr - r) * alpha, g + (tg - g) * alpha, bl + (tb - bl) * alpha
									end
								end
							end
							buffer.writeu8(rgb, o * 3, math.clamp(floor(r + 0.5), 0, 255))
							buffer.writeu8(rgb, o * 3 + 1, math.clamp(floor(g + 0.5), 0, 255))
							buffer.writeu8(rgb, o * 3 + 2, math.clamp(floor(bl + 0.5), 0, 255))
						end
					end
				end
			end
		end
	end
	-- outline every part (darken where the part under a pixel differs from the one beside it)
	if view.outline ~= false then
		local out = buffer.create(W * H * 3)
		buffer.copy(out, 0, rgb, 0, W * H * 3)
		for py = 0, H - 1 do
			for px = 0, W - 1 do
				local o = py * W + px
				local me = buffer.readu32(ids, o * 4)
				if me ~= 0 then
					local edge = (px + 1 < W and buffer.readu32(ids, (o + 1) * 4) ~= me)
						or (py + 1 < H and buffer.readu32(ids, (o + W) * 4) ~= me)
					if edge then
						for k = 0, 2 do
							buffer.writeu8(out, o * 3 + k, floor(buffer.readu8(rgb, o * 3 + k) * 0.6))
						end
					end
				end
			end
		end
		rgb = out
	end
	return { w = W, h = H, rgb = rgb, scale = scale }
end

local crcTable = {}
for i = 0, 255 do
	local c = i
	for _ = 1, 8 do
		if bit32.band(c, 1) == 1 then
			c = bit32.bxor(0xEDB88320, bit32.rshift(c, 1))
		else
			c = bit32.rshift(c, 1)
		end
	end
	crcTable[i] = c
end
local function crc32(s)
	local c = 0xFFFFFFFF
	for i = 1, #s do
		c = bit32.bxor(crcTable[bit32.band(bit32.bxor(c, string.byte(s, i)), 0xFF)], bit32.rshift(c, 8))
	end
	return bit32.bxor(c, 0xFFFFFFFF)
end
local function chunk(kind, data)
	return string.pack(">I4", #data) .. kind .. data .. string.pack(">I4", crc32(kind .. data))
end

-- PNG bytes of an image (8-bit RGB)
function Render.png(img)
	local W, H = img.w, img.h
	local raw = buffer.create((W * 3 + 1) * H)
	for y = 0, H - 1 do
		buffer.writeu8(raw, y * (W * 3 + 1), 0)
		buffer.copy(raw, y * (W * 3 + 1) + 1, img.rgb, y * W * 3, W * 3)
	end
	local z = serde.compress("zlib", buffer.tostring(raw))
	return "\137PNG\r\n\26\n" .. chunk("IHDR", string.pack(">I4I4BBBBB", W, H, 8, 2, 0, 0, 0)) .. chunk("IDAT", z)
		.. chunk("IEND", "")
end

-- How many pixels differ between two images (nil sizes differ), and a picture of where.
function Render.compare(a, b)
	if a.w ~= b.w or a.h ~= b.h then
		return nil, nil
	end
	local n = 0
	local diff = buffer.create(a.w * a.h * 3)
	for i = 0, a.w * a.h - 1 do
		local same = true
		for k = 0, 2 do
			if buffer.readu8(a.rgb, i * 3 + k) ~= buffer.readu8(b.rgb, i * 3 + k) then
				same = false
			end
		end
		local g = floor(buffer.readu8(a.rgb, i * 3) * 0.3)
		if same then
			buffer.writeu8(diff, i * 3, g)
			buffer.writeu8(diff, i * 3 + 1, g)
			buffer.writeu8(diff, i * 3 + 2, g)
		else
			n += 1
			buffer.writeu8(diff, i * 3, 255)
			buffer.writeu8(diff, i * 3 + 1, 0)
			buffer.writeu8(diff, i * 3 + 2, 255)
		end
	end
	return n, { w = a.w, h = a.h, rgb = diff }
end

-- An uploaded image (the plugin's marking texture) as a picture, on a checkerboard where it's clear.
function Render.assetImage(asset)
	local W, H = asset.w, asset.h
	local rgb = buffer.create(W * H * 3)
	for y = 0, H - 1 do
		for x = 0, W - 1 do
			local o = (y * W + x)
			local a = buffer.readu8(asset.pixels, o * 4 + 3) / 255
			local bg = if (floor(x / 8) + floor(y / 8)) % 2 == 0 then 90 else 60
			for k = 0, 2 do
				buffer.writeu8(rgb, o * 3 + k, floor(bg + (buffer.readu8(asset.pixels, o * 4 + k) - bg) * a + 0.5))
			end
		end
	end
	return { w = W, h = H, rgb = rgb }
end

return Render
