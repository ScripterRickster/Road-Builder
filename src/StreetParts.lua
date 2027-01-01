--[[
	StreetParts: Builds what's placed along a Generated road (StreetParts.lay; see Street): a speed bump, a crosswalk, a manhole cover or
	a storm drain, each a Model of its own on the road's surface as that lies there: round its bends, up its climbs, leaning with its
	banking. Where the road runs as good as straight under one, it's laid in one plane, in boxes and wedges; else in slabs that follow
	the road, bent where it bends. And street furniture (see Furniture), upright on its sidewalk or the ground beside it.
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Driveways = require(script.Parent.Driveways)
local Emit = require(script.Parent.Emit)
local Furniture = require(script.Parent.Furniture)
local Lanes = require(script.Parent.Lanes)
local RoadData = require(script.Parent.RoadData)
local Street = require(script.Parent.Street)

local S = Config.S
local Tuning = Config.Tuning
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local emitSlab = Emit.emitSlab
local emitTriangle = Emit.emitTriangle
local sectionPoint = Emit.sectionPoint

local StreetParts: any = {}

-- a rubber bump's two colors, and the dark of a drain's openings
local YELLOW, BLACK, DARK = { 232, 178, 36 }, { 44, 44, 46 }, { 26, 26, 28 }
-- how far what stands on the road reaches down into it; how far paint on a bump lies over it, and how thick it is
local SINK, LIFT, THICK = 0.03, 0.03, 0.09
-- how far (studs) one laid in one plane may lie off the road's own line in plan, and off its surface: a bump, and a crosswalk (which
-- meets the curbs)
local PLAN, PLAN_CURB, RISE = 0.35, 0.06, 0.05

--------------------------------------------------------------------------------
-- The road under them
--------------------------------------------------------------------------------

-- How something `half` studs either way along the road from s, and from l0 to l1 across it, lies there: { P(t, l, h): the point t along
-- from its middle, l out to the road's right and h over its surface; cuts: where (t) it bends with the road; flat: all in one plane,
-- along x (across), y (up) and z (along); wide: how far along x a stud across in plan is }. In one plane where that keeps it within
-- `plan` studs of the road's own line and `rise` of its surface.
local function lie(env: any, s: number, half: number, l0: number, l1: number, plan: number, rise: number): any
	local U = Street.surfaceOf(env)
	local bends = U.bends(s - half, s + half)
	local c, d = U.at(s, 0), U.way(s)
	if #bends > 0 then
		local a, b = U.at(s - half, 0), U.at(s + half, 0)
		d = (b - a).Unit
		c = c:Lerp((a + b) / 2, 1 / 3)
	end
	local r, u, wide = Banking.frame(d, c)
	-- (tilted across as the road is there: up a slope between two corners it isn't level across)
	local left, right = c + r * (l0 * wide), c + r * (l1 * wide)
	local y0, y1 = U.top(left, c), U.top(right, c)
	local tilt = if y0 and y1 then ((y1 - right.Y) - (y0 - left.Y)) / math.max(l1 - l0, 0.1) else 0
	if math.abs(tilt) > 1e-3 then
		u = (r * wide + Vector3.new(0, tilt, 0)):Cross(d).Unit
		r = d:Cross(u).Unit
		wide = 1 / math.max(Vector3.new(r.X, 0, r.Z).Magnitude, 0.2)
	end
	local function plane(t: number, l: number, h: number): any
		return c + d * t + r * (l * wide) + u * h
	end
	local fits = true
	if plan < math.huge then
		for _, t in { -half, -half / 2, 0, half / 2, half } do
			for _, l in { l0, (l0 + l1) / 2, l1 } do
				local p, q = plane(t, l, 0), U.at(s + t, l)
				local dx, dz = p.X - q.X, p.Z - q.Z
				if dx * dx + dz * dz > plan * plan or math.abs((U.top(p, c) or q.Y) - p.Y) > rise then
					fits = false
				end
			end
		end
	end
	if fits then
		return { P = plane, flat = true, cuts = {}, x = r, y = u, z = d, wide = wide }
	end
	local ups: { [number]: any } = {}
	local cuts = {}
	for i, at in bends do
		cuts[i] = at - s
	end
	return {
		P = function(t: number, l: number, h: number): any
			local key = math.round(t * 1000)
			ups[key] = ups[key] or U.up(s + t)
			return U.at(s + t, l) + ups[key] * h
		end,
		flat = false, cuts = cuts,
	}
end

--------------------------------------------------------------------------------
-- Their parts
--------------------------------------------------------------------------------

-- A function making parts named `name`: of the road's look (key nil), in material setting `key` and `color`, or of `material` and
-- color. kind: "Body" (what's driven over), "Flush" (a cover: nothing bumps over it), "Paint" (as the road's lines are).
local function maker(env: any, name: string, key: string?, color: any, kind: string, material: any?): (class: string?) -> any
	return function(class: string?): any
		local mesh = (if kind == "Paint" then S.LinesAs else S.StreetAs) == "MeshPart"
		local p: any = Instance.new(class or (if mesh then "MeshPart" else "Part"))
		p.Name = name
		p.Anchored, p.CanTouch = true, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if material then
			p.Material, p.Color = material, toColor(color)
		elseif key then
			Materials.paint(p, key)
			p.Color = toColor(color)
		else
			p.Material, p.MaterialVariant, p.Color = env.road.Material, env.road.MaterialVariant, env.road.Color
		end
		p.CastShadow = kind == "Body" and S.RoadShadows
		if kind == "Flush" then
			p.CanCollide = false
		elseif kind == "Paint" then
			p.CanCollide, p.CanQuery = S.MarkingsCollide == true, S.MarkingsCollide == true
		end
		return p
	end
end

-- The height of a profile (a list of { t, h }, in order) at t.
local function heightAt(profile: { any }, t: number): number
	for k = 2, #profile do
		local a, b = profile[k - 1], profile[k]
		if t <= b[1] or k == #profile then
			return a[2] + (b[2] - a[2]) * math.clamp((t - a[1]) / math.max(b[1] - a[1], 1e-9), 0, 1)
		end
	end
	return 0
end

-- Where along it (t) a surface with that profile folds, lying as M does (see lie), in order.
local function foldsOf(M: any, profile: { any }?): { number }
	local list = table.clone(M.cuts)
	for _, p in profile or {} do
		table.insert(list, p[1])
	end
	table.sort(list)
	local out = {}
	for _, t in list do
		if #out == 0 or t - out[#out] > 0.02 then
			table.insert(out, t)
		end
	end
	return out
end

-- What stands on the road with `profile` along it, from a(t) to b(t) across, in parts from `part` (see maker), into model: a wedge where it
-- rises from the road, a block where it's level, slabs between (in strips across where the road's surface isn't even across it - round a
-- bend, or twisting or folded under it - so that none stands off that by more than TWIST). Returns the part count.
local TWIST = 0.015
local function solid(model: any, M: any, profile: { any }, a: (number) -> number, b: (number) -> number, part: any, name: string): number
	local made = 0
	local ts = foldsOf(M, profile)
	local n = 1
	for k = 1, if M.flat then 0 else #ts do
		local t = ts[k]
		local h, l0, l1 = heightAt(profile, t), a(t), b(t)
		local p, q = M.P(t, l0, h), M.P(t, l1, h)
		for i = 1, 3 do
			if math.abs((M.P(t, l0 + (l1 - l0) * i / 4, h) - p:Lerp(q, i / 4)).Y) > TWIST then
				n = math.max(n, math.clamp(math.ceil((l1 - l0) / 4), 2, 12))
			end
		end
		if k > 1 then
			local t0, h0 = ts[k - 1], heightAt(profile, ts[k - 1])
			local p0, q0 = M.P(t0, a(t0), h0), M.P(t0, b(t0), h0)
			local up = (q - p0):Cross(p - q0)
			local off = if up.Magnitude < 1e-6 then 0 else math.abs((p0 + q - q0 - p):Dot(up.Unit)) / 4
			n = math.max(n, math.clamp(math.ceil(off / TWIST - 0.01), 1, 10))
		end
	end
	for k = 2, #ts do
		local t0, t1 = ts[k - 1], ts[k]
		local h0, h1 = heightAt(profile, t0), heightAt(profile, t1)
		local a0, b0, a1, b1 = a(t0), b(t0), a(t1), b(t1)
		if M.flat and math.min(h0, h1) < 0.01 and math.max(h0, h1) > 0.01 and math.abs(a0 - a1) < 1e-3 and math.abs(b0 - b1) < 1e-3 then
			local h, up = math.max(h0, h1), if h1 > h0 then 1 else -1
			local p = part("WedgePart")
			p.Size = Vector3.new((b0 - a0) * M.wide, h + SINK, t1 - t0)
			-- (its slope rising along its own Z)
			local z = M.z * up
			p.CFrame = CFrame.fromMatrix(M.P((t0 + t1) / 2, (a0 + b0) / 2, (h - SINK) / 2), M.y:Cross(z), M.y, z)
			p.Parent = model
			made += 1
		elseif math.max(h0, h1) > 0.01 then
			for i = 1, n do
				local f, g = (i - 1) / n, i / n
				made += emitSlab(model, part, M.P(t0, a0 + (b0 - a0) * f, h0), M.P(t0, a0 + (b0 - a0) * g, h0),
					M.P(t1, a1 + (b1 - a1) * f, h1), M.P(t1, a1 + (b1 - a1) * g, h1), math.max(h0, h1) + SINK, name)
			end
		end
	end
	return made
end

-- Convex polygon poly (a list of { t, l }) cut down to what of it lies from t0 to t1 along.
local function clip(poly: { any }, t0: number, t1: number): { any }
	for _, side in { { t0, 1 }, { t1, -1 } } do
		local out = {}
		for i, p in poly do
			local q = poly[i % #poly + 1]
			local a, b = (p[1] - side[1]) * side[2], (q[1] - side[1]) * side[2]
			if a >= 0 then
				table.insert(out, p)
			end
			if (a > 0 and b < 0) or (a < 0 and b > 0) then
				local f = a / (a - b)
				table.insert(out, { p[1] + (q[1] - p[1]) * f, p[2] + (q[2] - p[2]) * f })
			end
		end
		poly = out
	end
	return poly
end

-- How what stands on the road there (see solid), lying as M does with that profile, is painted on: M, its P giving the points of its own top
-- (straight along between its folds), not of the road's under it.
local function topOf(M: any, profile: { any }): any
	if M.flat then
		return M
	end
	local folds = foldsOf(M, profile)
	return {
		flat = false, cuts = M.cuts,
		P = function(t: number, l: number, h: number): any
			local k = 2
			while k < #folds and t > folds[k] do
				k += 1
			end
			local t0, t1 = folds[k - 1], folds[k]
			-- (h: its own height there, and what's over that)
			local over = h - heightAt(profile, t)
			return M.P(t0, l, heightAt(profile, t0) + over):Lerp(M.P(t1, l, heightAt(profile, t1) + over), math.clamp((t - t0) / math.max(t1 - t0, 1e-6), 0, 1))
		end,
	}
end

-- Paint on what lies as M does (see lie), with that profile (nil: the road itself): convex polygon poly (a list of { t, l }), its top `lift`
-- over what it's on, `deep` deep (nil: as a line on the road is; more where that's twisted), in parts from `part`; bent where that folds. Returns the
-- part count.
local function paint(model: any, M: any, profile: { any }?, poly: { any }, part: any, name: string, lift: number, deep: number?): number
	local made = 0
	local folds = foldsOf(M, profile)
	table.insert(folds, 1, -math.huge)
	table.insert(folds, math.huge)
	for k = 2, #folds do
		local pts = clip(poly, math.max(folds[k - 1], -1e6), math.min(folds[k], 1e6))
		if #pts >= 3 then
			-- (on the fold itself: as high as this side of it)
			local up = lift
			local function at(p: any): any
				local h = if profile then heightAt(profile, p[1]) else 0
				return M.P(p[1], p[2], h + up)
			end
			-- (over what's twisted under it, by as much more as that rises between its corners)
			if not M.flat then
				local over = 0
				for i = 3, #pts do
					local a, b, c = pts[1], pts[i - 1], pts[i]
					for _, w in { { 0.5, 0.5, 0 }, { 0, 0.5, 0.5 }, { 0.5, 0, 0.5 }, { 1 / 3, 1 / 3, 1 / 3 } } do
						local q = at({ a[1] * w[1] + b[1] * w[2] + c[1] * w[3], a[2] * w[1] + b[2] * w[2] + c[2] * w[3] })
						over = math.max(over, q.Y - (at(a) * w[1] + at(b) * w[2] + at(c) * w[3]).Y)
					end
				end
				up += math.min(over, 0.25) + (if profile then TWIST else 0)
			end
			local thick = if deep then deep + up - lift else Emit.deepOf(lift, up - lift)
			local ts, ls = {}, {}
			for _, p in pts do
				ts[math.round(p[1] * 1000)], ls[math.round(p[2] * 1000)] = p[1], p[2]
			end
			local t0, t1, l0, l1 = math.huge, -math.huge, math.huge, -math.huge
			local across, along = 0, 0
			for _, t in ts do
				t0, t1, along = math.min(t0, t), math.max(t1, t), along + 1
			end
			for _, l in ls do
				l0, l1, across = math.min(l0, l), math.max(l1, l), across + 1
			end
			if along == 2 and across == 2 and #pts == 4 then
				made += emitSlab(model, part, at({ t0, l0 }), at({ t0, l1 }), at({ t1, l0 }), at({ t1, l1 }), thick, name)
			elseif t1 - t0 > 0.02 then
				local base = part("WedgePart")
				for i = 2, #pts - 1 do
					made += emitTriangle(model, base, at(pts[1]), at(pts[i]), at(pts[i + 1]), thick, name)
				end
			end
		end
	end
	return made
end

-- An arrow up the slope in each lane that comes to it, in the spans it covers: from t0 to t1 along (the way traffic going along the
-- road takes it), and back for the lanes coming the other way.
local function arrows(model: any, M: any, profile: { any }, lanes: { any }, spans: { any }, t0: number, t1: number, part: any): number
	local made = 0
	local long = t1 - t0
	if long < 1 then
		return 0
	end
	for _, lane in lanes do
		for _, span in spans do
			local lo, hi = math.max(lane[1], span[1]), math.min(lane[2], span[2])
			local w = math.min(0.4 * (lane[2] - lane[1]), 1.3 * long, hi - lo - 0.4)
			if w > 0.6 then
				local m, way = math.clamp((lane[1] + lane[2]) / 2, lo + w / 2, hi - w / 2), lane[3]
				made += paint(model, M, profile, { { way * t0, m - w / 2 }, { way * t0, m + w / 2 }, { way * t1, m } }, part, "BumpMarking",
					LIFT, THICK)
			end
		end
	end
	return made
end

local BUILD: { [string]: (any, any, any) -> number } = {}

BUILD["Speed Bump"] = function(model: any, it: any, env: any): number
	local style, long, high = S.BumpStyle, math.max(S.BumpLength, 0.5), math.max(S.BumpHeight, 0.03)
	local half = long / 2
	-- Its shape along the road.
	local flatTop = style == "Speed Table" or style == "Speed Cushions"
	local top = if flatTop then math.clamp(S.BumpTop, 0, long - 0.3) else 0
	local profile = {}
	if flatTop then
		profile = { { -half, 0 }, { -top / 2, high }, { top / 2, high }, { half, 0 } }
		if top < 0.05 then
			table.remove(profile, 3)
		end
	else
		local n = 2 * math.clamp(math.round(long / 4), 2, 5)
		for k = 0, n do
			local t = -half + long * k / n
			table.insert(profile, { t, high * (1 - (t / half) ^ 2) })
		end
	end
	-- What of the road it covers (see Street.spans).
	local spans = it.spans
	local M = lie(env, it.s, half, spans[1][1], spans[#spans][2], PLAN, RISE)
	local made = 0
	local custom = S.BumpLook == "Custom"
	local body = maker(env, "SpeedBump", if custom then "BumpMaterial" else nil, S.BumpColor, "Body")
	for _, span in spans do
		local count = if S.BumpMarks == "Yellow And Black" then math.max(2, math.round((span[2] - span[1]) / 2)) else 1
		for k = 1, count do
			local a, b = span[1] + (span[2] - span[1]) * (k - 1) / count, span[1] + (span[2] - span[1]) * k / count
			local part = if count > 1
				then maker(env, "SpeedBump", nil, if k % 2 == 1 then YELLOW else BLACK, "Body", Enum.Material.Plastic)
				else body
			made += solid(model, M, profile, function(): number
				return a
			end, function(): number
				return b
			end, part, "SpeedBump")
		end
	end
	local white = maker(env, "BumpMarking", "MarkingMaterial", S.BumpMarkColor, "Paint")
	M = topOf(M, profile)
	if S.BumpMarks == "Arrows" then
		made += arrows(model, M, profile, Street.lanes(env, it.s), spans, -half + 0.35, if flatTop then -top / 2 - 0.25 else -0.08 * long, white)
	elseif S.BumpMarks == "Stripes" then
		-- (bars up its slopes, all over it where it's round)
		local runs = if flatTop and top > 0.5
			then { { -half + 0.3, -top / 2 - 0.2 }, { top / 2 + 0.2, half - 0.3 } }
			else { { -half + 0.3, half - 0.3 } }
		for _, span in spans do
			local wide = span[2] - span[1]
			local n = math.max(1, math.floor(wide / 2.4 + 0.5))
			for k = 1, n do
				local m = span[1] + wide * (k - 0.5) / n
				local w = math.min(0.6, wide / n / 4)
				for _, run in runs do
					if run[2] - run[1] > 0.2 then
						made += paint(model, M, profile, { { run[1], m - w }, { run[1], m + w }, { run[2], m + w }, { run[2], m - w } }, white,
							"BumpMarking", LIFT, THICK)
					end
				end
			end
		end
	end
	return made
end

-- A plate on the sidewalk on `side`, from s0 to s1 along the road, between x0 and x1 out from its edge, where that's y0 and y1 high: lying on
-- it as it's laid there, round its bends. Returns the part count.
local function onWalk(model: any, part: any, name: string, env: any, side: number, s0: number, s1: number, x0: number, x1: number, y0: number, y1: number): number
	local line = env.edge(side, s0, s1)
	-- (across from its point k, along the bend's bisector there, as the sidewalk's own pieces run)
	local function across(k: number, x: number, y: number): any
		local p = line[k]
		local before = if k > 1 then (p - line[k - 1]).Unit else nil
		local after = if k < #line then (line[k + 1] - p).Unit else nil
		return sectionPoint(p, before or after, if before then after else nil, side * x, y + 0.05)
	end
	local made = 0
	for k = 2, #line do
		made += emitSlab(model, part, across(k - 1, x0, y0), across(k - 1, x1, y1), across(k, x0, y0), across(k, x1, y1), 0.15, name)
	end
	return made
end

-- What traffic has before a crosswalk: a stop line or a row of yield teeth across the lanes coming up to it, `off` studs from its middle
-- to the line's near side, `depth` deep.
local function before(model: any, it: any, env: any, off: number, depth: number, teeth: boolean, part: any): number
	local made = 0
	local layout = env.layout
	for _, way in if S.TwoWay then { 1, -1 } else { 1 } do
		local l0, l1 = -layout.innerL, layout.innerR
		if S.TwoWay then
			local clear = if layout.median > 0 then layout.median else 0
			l0 = if way > 0 then layout.center + clear else l0
			l1 = if way < 0 then layout.center - clear else l1
		end
		l0, l1 = l0 + Lanes.widthAt(layout, l0) / 2 + 0.05, l1 - Lanes.widthAt(layout, l1) / 2 - 0.05
		local M = lie(env, it.s - way * (off + depth / 2), depth / 2, l0, l1, PLAN_CURB, RISE)
		if l1 - l0 < 0.5 then
			continue
		elseif not teeth then
			local t = depth / 2
			made += paint(model, M, nil, { { -t, l0 }, { -t, l1 }, { t, l1 }, { t, l0 } }, part, "StopLine", Tuning.MARK_TOP)
			continue
		end
		local n = math.max(1, math.floor((l1 - l0 + 0.6) / 2.2))
		local pitch = (l1 - l0) / n
		local w = math.min(0.8, pitch * 0.36)
		for k = 1, n do
			local m = l0 + pitch * (k - 0.5)
			made += paint(model, M, nil, { { way * depth / 2, m - w }, { way * depth / 2, m + w }, { -way * depth / 2, m } }, part, "YieldLine",
				Tuning.MARK_TOP)
		end
	end
	return made
end

BUILD.Crosswalk = function(model: any, it: any, env: any): number
	local made = 0
	local high, walk, half = it.height, it.walk, it.half
	local raised = high > 0.02
	-- (how far out it reaches t along: into the curb by a hair, or short of the road's own side)
	local function out(side: number, t: number): number
		return env.reach(side, it.s + t) + (if env.sidewalk(side) then 0.02 else -2 * Tuning.LEVEL_STEP)
	end
	local M = lie(env, it.s, half, -out(-1, 0), out(1, 0), PLAN_CURB, if raised then RISE else 0.03)
	local profile = if raised then { { -half, 0 }, { -walk, high }, { walk, high }, { half, 0 } } else nil
	local lift, deep = if raised then LIFT else Tuning.MARK_TOP, if raised then THICK else nil
	if raised and profile then
		local custom = S.MidblockLook == "Custom"
		made += solid(model, M, profile, function(t: number): number
			return -out(-1, t)
		end, function(t: number): number
			return out(1, t)
		end, maker(env, "RaisedCrosswalk", if custom then "MidblockMaterial" else nil, S.MidblockColor, "Body"), "RaisedCrosswalk")
		M = topOf(M, profile)
	end
	local white = maker(env, "Crosswalk", "MarkingMaterial", S.MidblockMarkColor, "Paint")
	-- Its stripes, from curb to curb, along the road; its lines across it.
	local l0, l1 = -env.reach(-1, it.s) + 0.3, env.reach(1, it.s) - 0.3
	local style = S.MidblockStyle
	local function rect(t0: number, t1: number, a: number, b: number): number
		return paint(model, M, profile, { { t0, a }, { t0, b }, { t1, b }, { t1, a } }, white, "Crosswalk", lift, deep)
	end
	local inset = if raised then 0.1 else 0
	local bar = if style == "Lines" then S.LineWidth * 1.5 else S.LineWidth
	if style == "Zebra" or style == "Ladder" then
		local w, gap, width = math.max(S.MidblockStripe, 0.2), math.max(S.MidblockGap, 0.1), l1 - l0
		-- (as many as keep the gaps nearest the one asked for, the outermost at its ends: as at an intersection)
		local count = math.max(1, math.floor((width + gap) / (w + gap)))
		if (width - (count + 1) * w) / count > 0 then
			local over, under = (width - count * w) / math.max(count - 1, 1), (width - (count + 1) * w) / count
			if count == 1 or math.abs(under - gap) < math.abs(over - gap) then
				count += 1
			end
		end
		w = math.min(w, width)
		if count > 1 then
			gap = (width - count * w) / (count - 1)
		end
		local first = if count > 1 then l0 else (l0 + l1 - w) / 2
		-- (a ladder's rungs between its two lines)
		local reach = walk - inset - (if style == "Ladder" then bar else 0)
		for k = 0, count - 1 do
			local a = first + k * (w + gap)
			made += rect(-reach, reach, a, a + w)
		end
	end
	if style == "Lines" or style == "Ladder" then
		made += rect(-walk + inset, -walk + inset + bar, l0, l1)
		made += rect(walk - inset - bar, walk - inset, l0, l1)
	end
	if raised and profile and S.MidblockArrows then
		made += arrows(model, M, profile, Street.lanes(env, it.s), { { l0, l1 } }, -half + 0.35, -walk - 0.25,
			maker(env, "BumpMarking", "MarkingMaterial", S.MidblockMarkColor, "Paint"))
	end
	if it.stop > 0 then
		local teeth = S.MidblockLines == "Yield Lines"
		made += before(model, it, env, half + it.before, it.stop - it.before, teeth,
			maker(env, if teeth then "YieldLine" else "StopLine", "MarkingMaterial", S.MidblockMarkColor, "Paint"))
	end
	-- Its ramps in the curbs, and tactile paving at either end of it.
	local curb = Driveways.curb(env.walk and env.walk.curb or 0, S.SidewalkWidth)
	for _, side in { 1, -1 } do
		local ramp, at = it.ramps and it.ramps[side], it.curb[side]
		if ramp then
			made += Driveways.lay(model, {
				a = ramp.a, b = ramp.b, f0 = ramp.sides, f1 = ramp.sides, long = ramp.sides, lo = ramp.a - ramp.sides, hi = ramp.b + ramp.sides,
				free0 = 0, free1 = 0, side = side, called = "CurbRamp", of = {},
				set = {
					DrivewayStyle = "Ramp", DrivewaySides = ramp.sides, DrivewayDepth = ramp.deep, DrivewayLip = high, DrivewayLength = 0,
					DrivewayLook = "Same As Sidewalk",
				},
			}, env.walk, env.road, function(s0: number, s1: number): ({ any }, { number })
				return env.edge(side, s0, s1)
			end)
		end
		if S.MidblockTactile and env.sidewalk(side) and S.SidewalkWidth > 1 then
			local pad = maker(env, "TactilePaving", nil, S.TactileColor, "Flush", if S.TactilePaving == "Domes" then Enum.Material.SmoothPlastic
				else Enum.Material.DiamondPlate)
			local x0 = curb + 0.2
			local x1 = math.min(x0 + 2, S.SidewalkWidth - 0.1)
			local y0, y1 = S.CurbHeight, S.CurbHeight
			if ramp then
				-- (on its slope, from the lip up)
				local d = Driveways.depth({ DrivewayDepth = ramp.deep }, curb, S.SidewalkWidth)
				x1 = math.min(x1, d - 0.05)
				y0 = high + (S.CurbHeight - high) * (x0 - curb) / math.max(d - curb, 0.1)
				y1 = high + (S.CurbHeight - high) * (x1 - curb) / math.max(d - curb, 0.1)
			end
			if x1 - x0 > 0.3 then
				made += onWalk(model, pad, "TactilePaving", env, side, at[1] + 0.1, at[2] - 0.1, x0, x1, y0, y1)
			end
		end
	end
	return made
end

-- A raised crosswalk at an intersection (see Street.risen), into model, the road's settings in force: flat on top, `high` over the road,
-- between ramps `ramp` long; all of it from s0 to s1 along the road and from l0 to l1 across it, at(s, l) the point of the road's
-- surface there (its sides lying at whatever slant the crosswalk does). road: a part in the road's look. Returns the part count.
function StreetParts.raised(model: any, road: any, at: (number, number) -> any, s0: number, s1: number, l0: number, l1: number, ramp: number, high: number): number
	local mid, half, lm = (s0 + s1) / 2, (s1 - s0) / 2, (l0 + l1) / 2
	ramp = math.min(ramp, half - 0.1)
	if l1 - l0 < 0.1 or ramp < 0.05 then
		return 0
	end
	local profile = { { -half, 0 }, { ramp - half, high }, { half - ramp, high }, { half, 0 } }
	local o, across, along = at(mid, lm), at(mid, l1) - at(mid, l0), at(s1, lm) - at(s0, lm)
	local x, z = across.Unit, along.Unit
	local y = x:Cross(z)
	y = if y.Magnitude > 1e-6 then y.Unit else Vector3.yAxis
	y = if y.Y < 0 then -y else y
	local wide, long = across.Magnitude / (l1 - l0), along.Magnitude / (s1 - s0)
	-- (in one plane, square: in boxes and wedges)
	local flat = math.abs(x:Dot(z)) < 1e-3
	for _, s in { s0, mid, s1 } do
		for _, l in { l0, lm, l1 } do
			flat = flat and (at(s, l) - (o + x * ((l - lm) * wide) + z * ((s - mid) * long))).Magnitude < 0.03
		end
	end
	-- (else bent along where the road is, and in strips across where its sides curve)
	local cuts: { number }, strips = {}, 1
	if not flat then
		for _, l in { l0, lm, l1 } do
			for k = 1, 3 do
				if #cuts == 0 and (at(s0 + (s1 - s0) * k / 4, l) - at(s0, l):Lerp(at(s1, l), k / 4)).Magnitude > 0.03 then
					for i = 1, 7 do
						cuts[i] = half * (i / 4 - 1)
					end
				end
			end
		end
		for _, s in { s0, s1 } do
			if (at(s, lm) - (at(s, l0) + at(s, l1)) / 2).Magnitude > 0.02 then
				strips = math.max(1, math.ceil((l1 - l0) / 4))
			end
		end
	end
	local M: any = {
		flat = flat, cuts = cuts, x = x, y = y, z = z, wide = wide,
		P = function(t: number, l: number, h: number): any
			return (if flat then o + x * ((l - lm) * wide) + z * (t * long) else at(mid + t, l)) + y * h
		end,
	}
	local part = maker({ road = road }, "RaisedCrosswalk", if S.RaisedLook == "Custom" then "RaisedMaterial" else nil, S.RaisedColor, "Body")
	local made = 0
	for i = 1, strips do
		local a, b = l0 + (l1 - l0) * (i - 1) / strips, l0 + (l1 - l0) * i / strips
		made += solid(model, M, profile, function(): number
			return a
		end, function(): number
			return b
		end, part, "RaisedCrosswalk")
	end
	return made
end

-- How a cover from l0 to l1 across the road and `half` either way along it from s lies: in one plane (M, see lie), its top as far over
-- that as clears all of the road under it and stays under its lines, and how far down it reaches.
local function flush(env: any, M: any, half: number, l0: number, l1: number): (number, number)
	local over, under = 0, 0
	for _, t in { -half, 0, half } do
		for _, l in { l0, (l0 + l1) / 2, l1 } do
			local p = M.P(t, l, 0)
			local y = env.top(p)
			if y then
				over, under = math.max(over, y - p.Y), math.max(under, p.Y - y)
			end
		end
	end
	local top = over + (Tuning.SHOULDER_TOP + Tuning.MARK_TOP) / 2
	return top, top + math.min(under + 0.15, math.max(S.Thickness - 0.05, 0.02))
end

BUILD.Manhole = function(model: any, it: any, env: any): number
	local size = 2 * it.half
	local M = lie(env, it.s, it.half, it.x - it.half, it.x + it.half, math.huge, math.huge)
	local top, deep = flush(env, M, it.half, it.x - it.half, it.x + it.half)
	-- (its frame the darker, a hair under it all round)
	local color = S.ManholeColor
	local ring = { color[1] * 0.62, color[2] * 0.62, color[3] * 0.62 }
	local made = 0
	for _, one in { { "ManholeFrame", size, top, ring }, { "ManholeCover", size * 0.82, top + 0.006 * Tuning.PAINT_FINE, color } } do
		local part = maker(env, one[1], "ManholeMaterial", one[4], "Flush")
		local r, h = one[2] / 2, one[3]
		if S.ManholeShape == "Square" then
			made += emitSlab(model, part, M.P(-r, it.x - r, h), M.P(-r, it.x + r, h), M.P(r, it.x - r, h), M.P(r, it.x + r, h), deep, one[1])
		else
			local p = part("Part")
			p.Shape = Enum.PartType.Cylinder
			p.Size = Vector3.new(deep, 2 * r, 2 * r)
			p.CFrame = CFrame.fromMatrix(M.P(0, it.x, h - deep / 2), M.y, M.z)
			p.Parent = model
			made += 1
		end
	end
	return made
end

BUILD["Storm Drain"] = function(model: any, it: any, env: any): number
	local side, half = it.side, it.half
	local out = env.reach(side, it.s)
	local walks = env.sidewalk(side)
	local grate, opening, tall = Street.drain(S, out, walks)
	local wide = grate or 0.3
	if not walks and env.barrier(side) then
		out -= env.barrier(side) + 0.05
	end
	-- (in the plane of the road by the curb there, on the piece of it that's along: see surfaceOf's run)
	local sg, x = it.on[1], it.on[2]
	local at = side * out
	local lean = if sg.k0 then sg.k0 + (sg.k1 - sg.k0) * math.clamp(x / math.max(sg.len, 1e-6), 0, 1) else 0
	local r0 = Vector3.new(sg.r.X, 0, sg.r.Z).Unit
	local o = sg.a + sg.d * x + Vector3.new(r0.X * at, lean * at, r0.Z * at)
	local U, mid = Street.surfaceOf(env), sg.a + sg.d * x
	local function lies(q: any): any
		return Vector3.new(q.X, U.top(q, mid) or q.Y, q.Z)
	end
	o = lies(o)
	local d = (lies(o + sg.d * (0.9 * half)) - lies(o - sg.d * (0.9 * half))).Unit
	local r = (o - lies(o - r0 * (side * wide))) * side
	local u = r:Cross(d).Unit
	r = d:Cross(u).Unit
	local along = 1 / math.max(Vector3.new(r.X, 0, r.Z).Magnitude, 0.2)
	local M = { P = function(t: number, l: number, h: number): any
		return o + d * t + r * ((l - at) * along) + u * h
	end }
	local top, deep = flush(env, M, half, math.min(side * (out - wide), at), math.max(side * (out - wide), at))
	local made = 0
	local function slab(part: any, name: string, t0: number, t1: number, x0: number, x1: number, h: number, thick: number)
		made += emitSlab(model, part, M.P(t0, side * x0, h), M.P(t0, side * x1, h), M.P(t1, side * x0, h), M.P(t1, side * x1, h), thick, name)
	end
	local dark = maker(env, "DrainSlot", nil, DARK, "Flush", Enum.Material.SmoothPlastic)
	if grate then
		slab(maker(env, "DrainGrate", "DrainMaterial", S.DrainColor, "Flush"), "DrainGrate", -half, half, out - wide, out - 0.02, top, deep)
		local n = math.max(2, math.round(2 * half / 0.62))
		local pitch = (2 * half - 0.2) / n
		for k = 1, n do
			local t = -half + 0.1 + pitch * (k - 0.5)
			slab(dark, "DrainSlot", t - 0.24 * pitch, t + 0.24 * pitch, out - wide + 0.16, out - 0.18, top + 0.005 * Tuning.PAINT_FINE, 0.05)
		end
	end
	if opening then
		-- (its mouth in the curb's face, and the slab over it, in the sidewalk)
		slab(maker(env, "DrainOpening", nil, DARK, "Flush", Enum.Material.SmoothPlastic), "DrainOpening", -half + 0.1, half - 0.1, out - 0.025,
			out + 0.2, tall, tall - 0.02)
		local x0 = (if S.SidewalkStyle == "Detailed" then math.clamp(S.CurbRounding, 0, S.CurbHeight) else 0) + 0.06
		local x1 = math.min(x0 + 1.8, S.SidewalkWidth - 0.2)
		if x1 - x0 > 0.4 then
			made += onWalk(model, maker(env, "DrainCover", "DrainMaterial", S.DrainColor, "Flush"), "DrainCover", env, side, it.s - half - 0.2,
				it.s + half + 0.2, x0, x1, S.CurbHeight, S.CurbHeight)
		end
	end
	return made
end

-- A piece of street furniture, facing the road: on the sidewalk as that lies there, or on the ground past it or beside the road; nothing where there's none
-- near enough under it (it.why says so).
local DEEP, HIGH = 8, 5
local function stand(model: any, it: any, env: any): number
	local U, edge = Street.surfaceOf(env), env.reach(it.side, it.s)
	local q, by = U.at(it.s, it.side * (edge + it.out)), U.at(it.s, it.side * edge)
	local y, foot = q.Y + S.CurbHeight, 0.3
	if not it.onWalk then
		local g = env.ground and env.ground(q, by.Y)
		if not g or by.Y - g > DEEP or g - by.Y > HIGH then
			it.why = "air"
			return 0
		end
		y, foot = g, 1.2
		model:SetAttribute(Furniture.GROUND, true)
	end
	local at = Vector3.new(q.X, y, q.Z)
	local frame = CFrame.lookAt(at, Vector3.new(by.X, y, by.Z))
	local made = Furniture.build(model, it.kind, frame, S, it.seed, foot, if it.onWalk then nil else function(p: any): number?
		return env.ground(p, by.Y)
	end)
	model.WorldPivot = frame
	return made
end
for _, kind in Street.FURNITURE do
	BUILD[kind] = stand
end

-- Builds `it` (one of Street.open's) into parent, a Model of its own; the road's settings are in force. env: the road there: { segs, closed,
-- layout, walls (see Lanes.standing), lw, top(q) (its surface's height at plan point q, about q's: nil off it), reach(side, s) (how far
-- out its edge is), sidewalk(side), barrier(side) (how wide the barrier standing on it there is, if any), edge(side, s0, s1) (its edge
-- from s0 to s1, as Driveways.lay takes it), road (a part in its look), walk (its sidewalk's template), ground(q, y) (how high the ground is at plan
-- point q beside it, the road y high there: nil: none's near) }. Returns the part count.
function StreetParts.lay(parent: any, it: any, env: any): number
	local set = table.clone(S)
	for k, v in it.set do
		set[k] = v
	end
	return RoadData.withSettings(set, function(): number
		local model = Instance.new("Model")
		model.Name = Street.MODEL[it.kind]
		if it.of.index then
			model:SetAttribute(Street.ATTR, it.of.index)
		end
		local made = BUILD[it.kind](model, it, env)
		if made > 0 then
			model.Parent = if Furniture.INFO[it.kind] then Furniture.folder(parent) else parent
		end
		return made
	end)
end

return StreetParts
