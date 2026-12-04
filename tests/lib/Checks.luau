--!native
--!nocheck
--[[
	Geometric checks on what the plugin built (everything under Workspace > Roads), independent of any earlier run:

	  * every part is a valid, anchored part: finite position and size, a true rotation, no size Roblox would have to clamp;
	  * no two parts are exact duplicates (the same piece built twice);
	  * every marking (lines, dashes, stop lines, crosswalks, arrows, yield and guide lines, bike symbols) lies on a surface,
	    its top just above it - neither buried in it nor floating;
	  * each road's surface passes through its own waypoints at their height plus its Height Offset;
	  * the road surface pieces touch one another: how many separate pieces of pavement there are (a gap in a road splits
	    it in two), which a scenario can require.
]]

local DataTypes = require("../mock/DataTypes")
local Instances = require("../mock/Instances")
local Engine = require("../mock/Engine")
local serde = require("@lune/serde")

local K = Instances.K
local Vector3, CFrame = DataTypes.Vector3, DataTypes.CFrame

local Checks = {}

local MARKINGS = {
	Line = true, Dash = true, StopLine = true, Crosswalk = true, TurnArrow = true, YieldLine = true, GuideLine = true,
	BikeSymbol = true,
}
local SURFACES = { Road = true, RoadTaper = true, Part = true }
-- what markings may lie on: pavement of any kind (the plugin's own names for its pieces, see Materials.KINDS)
local GROUND = {
	Road = true, RoadTaper = true, Part = true, Shoulder = true, BikeLane = true, Median = true, Sidewalk = true,
	Curb = true, CurbRamp = true, TactilePaving = true, Platform = true,
}
Checks.MARKINGS, Checks.SURFACES, Checks.GROUND = MARKINGS, SURFACES, GROUND

local CELL = 8

local function finite(x)
	return x == x and x ~= math.huge and x ~= -math.huge
end

local function collect(roots)
	local pieces = {}
	for _, root in roots do
		for _, d in root:GetDescendants() do
			if d[K].cls.isA.BasePart then
				for _, piece in Engine.piecesOf(d) do
					table.insert(pieces, {
						part = d,
						name = d.Name,
						shape = piece.shape,
						cf = piece.cf,
						size = piece.size,
						model = d:FindFirstAncestorWhichIsA("Model"),
					})
				end
			end
		end
	end
	return pieces
end

-- a grid of pieces by the cells of their footprints, for rays straight down
local function grid(pieces)
	local cells = {}
	for i, p in pieces do
		local h = p.size / 2
		local lox, hix, loz, hiz = math.huge, -math.huge, math.huge, -math.huge
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local c = p.cf * Vector3.new(sx * h.X, sy * h.Y, sz * h.Z)
					lox, hix, loz, hiz = math.min(lox, c.X), math.max(hix, c.X), math.min(loz, c.Z), math.max(hiz, c.Z)
				end
			end
		end
		p.lox, p.hix, p.loz, p.hiz = lox, hix, loz, hiz
		for cx = math.floor(lox / CELL), math.floor(hix / CELL) do
			for cz = math.floor(loz / CELL), math.floor(hiz / CELL) do
				local key = cx .. "," .. cz
				cells[key] = cells[key] or {}
				table.insert(cells[key], i)
			end
		end
	end
	return cells
end

-- the highest surface (piece passing keep) straight below `from`: its height and piece
local function below(pieces, cells, from, depth, keep)
	local key = math.floor(from.X / CELL) .. "," .. math.floor(from.Z / CELL)
	local bestT, best
	local dir = Vector3.new(0, -depth, 0)
	for _, i in cells[key] or {} do
		local p = pieces[i]
		if keep(p) and from.X >= p.lox - 1e-3 and from.X <= p.hix + 1e-3 and from.Z >= p.loz - 1e-3 and from.Z <= p.hiz + 1e-3 then
			-- (a thousandth of a stud's tolerance: pieces meeting along a seam the ray runs down leave no gap)
			local t = Engine.pieceHit(p, from, dir, 1e-3)
			if t and t <= 1 and (not bestT or t < bestT) then
				bestT, best = t, p
			end
		end
	end
	if not best then
		return nil
	end
	return from.Y - bestT * depth, best
end

-- whether two pieces' boxes touch (separating-axis test), eps the gap allowed
local function touching(a, b, eps)
	local ca, cb = a.cf, b.cf
	local ax = { ca.XVector, ca.YVector, ca.ZVector }
	local bx = { cb.XVector, cb.YVector, cb.ZVector }
	local ha, hb = { a.size.X / 2, a.size.Y / 2, a.size.Z / 2 }, { b.size.X / 2, b.size.Y / 2, b.size.Z / 2 }
	local d = cb.Position - ca.Position
	local axes = { ax[1], ax[2], ax[3], bx[1], bx[2], bx[3] }
	for i = 1, 3 do
		for j = 1, 3 do
			local c = ax[i]:Cross(bx[j])
			if c.Magnitude > 1e-6 then
				table.insert(axes, c.Unit)
			end
		end
	end
	for _, L in axes do
		local ra = math.abs(ax[1]:Dot(L)) * ha[1] + math.abs(ax[2]:Dot(L)) * ha[2] + math.abs(ax[3]:Dot(L)) * ha[3]
		local rb = math.abs(bx[1]:Dot(L)) * hb[1] + math.abs(bx[2]:Dot(L)) * hb[2] + math.abs(bx[3]:Dot(L)) * hb[3]
		if math.abs(d:Dot(L)) > ra + rb + eps then
			return false
		end
	end
	return true
end

function Checks.run(rt, roots)
	local issues, stats = {}, {}
	local function issue(kind, text)
		issues[kind] = issues[kind] or {}
		table.insert(issues[kind], text)
	end
	-- (the roads alone: placed and saved points, signs and templates aren't pavement)
	local roads = {}
	for _, r in roots do
		if r.Name == "Roads" then
			table.insert(roads, r)
		end
	end
	roots = roads
	local pieces = collect(roots)
	stats.pieces = #pieces

	-- valid, anchored parts
	for _, root in roots do
		for _, d in root:GetDescendants() do
			if d[K].cls.isA.BasePart then
				local cf, size = Instances.partCFrame(d), Instances.partSize(d)
				local c = { cf:GetComponents() }
				local ok = true
				for i = 1, 12 do
					ok = ok and finite(c[i])
				end
				ok = ok and finite(size.X) and finite(size.Y) and finite(size.Z)
				if not ok then
					issue("invalid", d:GetFullName() .. " has a NaN or infinite position, rotation or size")
				else
					local x, y, z = cf.XVector, cf.YVector, cf.ZVector
					local err = math.max(math.abs(x.Magnitude - 1), math.abs(y.Magnitude - 1), math.abs(z.Magnitude - 1),
						math.abs(x:Dot(y)), math.abs(y:Dot(z)), math.abs(x:Dot(z)), math.abs(x:Cross(y):Dot(z) - 1))
					if err > 1e-3 then
						issue("rotation", string.format("%s: rotation is off a true rotation by %.4g", d:GetFullName(), err))
					end
				end
				if d[K].p.Anchored ~= true then
					issue("unanchored", d:GetFullName() .. " isn't anchored")
				end
			end
		end
	end
	for _, c in rt.world.clamped do
		local s = c.size
		local big = not (s.X <= 2048 and s.Y <= 2048 and s.Z <= 2048)
		if big then
			issue("clamped", string.format("%s was given size %s, which Roblox clamps", c.name, tostring(s)))
		else
			stats.tinyClamped = (stats.tinyClamped or 0) + 1
		end
	end

	-- exact duplicates
	local seen = {}
	for _, p in pieces do
		local c = { p.cf:GetComponents() }
		for i = 1, 12 do
			c[i] = string.format("%.4f", c[i])
		end
		local key = table.concat({ p.name, p.shape, table.concat(c, ","), string.format("%.4f,%.4f,%.4f", p.size.X, p.size.Y,
			p.size.Z), p.part.ClassName }, "|")
		if seen[key] then
			issue("duplicate", string.format("%s and %s are the same piece", seen[key]:GetFullName(), p.part:GetFullName()))
		else
			seen[key] = p.part
		end
	end

	local cells = grid(pieces)

	-- markings on a surface
	local lo, hi, n = math.huge, -math.huge, 0
	for _, p in pieces do
		if MARKINGS[p.name] then
			local cf, h = p.cf, p.size / 2
			-- (its top: along whichever of its axes stands up)
			local axes = { { cf.XVector, h.X }, { cf.YVector, h.Y }, { cf.ZVector, h.Z } }
			table.sort(axes, function(a, b)
				return math.abs(a[1].Y) > math.abs(b[1].Y)
			end)
			local up = axes[1][1] * (if axes[1][1].Y >= 0 then 1 else -1)
			local top = cf.Position + up * axes[1][2]
			local y, surface = below(pieces, cells, top + Vector3.new(0, 3, 0), 9, function(q)
				return GROUND[q.name] == true and q.part ~= p.part
			end)
			if not y then
				issue("marking", string.format("%s at %s has no surface under it", p.part:GetFullName(), tostring(top)))
			else
				local dh = top.Y - y
				lo, hi, n = math.min(lo, dh), math.max(hi, dh), n + 1
				if dh < -0.005 then
					issue("marking", string.format("%s at %s is buried %.3f studs in %s", p.part:GetFullName(),
						tostring(top), -dh, surface.part:GetFullName()))
				elseif dh > 0.3 then
					issue("marking", string.format("%s at %s floats %.3f studs over %s", p.part:GetFullName(), tostring(top),
						dh, surface.part:GetFullName()))
				end
			end
		end
	end
	stats.markings = n
	stats.markingLift = if n > 0 then { lo, hi } else nil

	-- waypoints on the surface
	local wpWorst, wpCount = 0, 0
	for _, root in roots do
		for _, m in { root, table.unpack(root:GetDescendants()) } do
			local raw = m[K].cls.isA.Model and m[K].attrs and m[K].attrs.RoadBuilderData
			if raw then
				local data = serde.decode("json", raw)
				local set = data.settings or {}
				if not data.ramp and not data.roundabout and set.Style ~= "Model Template" then
					local moved = CFrame.identity
					if data.pivot then
						moved = m:GetPivot() * CFrame.new(table.unpack(data.pivot)):Inverse()
					end
					local offset = tonumber(set.HeightOffset) or 0.1
					-- (pieces are chords of the path: on crests and dips they may leave it by up to the Slope Step)
					local tol = math.max(tonumber(set.SlopeTolerance) or 0.25, tonumber(set.CurveTolerance) or 0.1) + 0.08
					for _, raw in data.points do
						local p = moved * Vector3.new(raw[1], raw[2], raw[3])
						-- (at its own level: a road passing over it higher up, as a spiral's next turn, is another level)
						local y, surface = below(pieces, cells, p + Vector3.new(0, offset + 1.5, 0), 3.5, function(q)
							return SURFACES[q.name] == true
						end)
						if y and surface.model == m then
							local err = math.abs(y - (p.Y + offset))
							wpWorst, wpCount = math.max(wpWorst, err), wpCount + 1
							if err > tol then
								issue("waypoint", string.format("%s: the surface at waypoint %s is at %.3f, not %.3f", m:GetFullName(),
									tostring(p), y, p.Y + offset))
							end
						end
					end
				end
			end
		end
	end
	stats.waypoints, stats.waypointWorst = wpCount, wpWorst

	-- pavement: pieces of road surface that touch one another
	local surf = {}
	for i, p in pieces do
		if SURFACES[p.name] then
			table.insert(surf, i)
		end
	end
	local parent = {}
	local function find(i)
		while parent[i] ~= i do
			parent[i] = parent[parent[i]]
			i = parent[i]
		end
		return i
	end
	for _, i in surf do
		parent[i] = i
	end
	local tested = {}
	for _, list in cells do
		for a = 1, #list do
			local i = list[a]
			if parent[i] then
				for b = a + 1, #list do
					local j = list[b]
					if parent[j] and find(i) ~= find(j) then
						local key = if i < j then i .. ":" .. j else j .. ":" .. i
						if not tested[key] then
							tested[key] = true
							if touching(pieces[i], pieces[j], 0.05) then
								parent[find(i)] = find(j)
							end
						end
					end
				end
			end
		end
	end
	local comps = {}
	for _, i in surf do
		comps[find(i)] = (comps[find(i)] or 0) + 1
	end
	local count = 0
	for _ in comps do
		count += 1
	end
	stats.pavements = count
	return issues, stats
end

return Checks
