--[[
	BankFill: The wall under a banked road's raised side (emitFill), and its parts taken out where a bridge carries the road
	(clearFill).
]]

local Config = require(script.Parent.Config)
local Emit = require(script.Parent.Emit)

local S = Config.S
local emitRightWedge = Emit.emitRightWedge
local emitTriangle = Emit.emitTriangle

local NAME = "BankFill"

-- Where banked road pd (see Banking) stands over where it would lie level, along either edge of all it's made of (its
-- sidewalk's outer one where walkOn(side), its platform's overhang, where `platform` has one), a wall down from inside
-- its slab (or its platform's) to where that would reach unbanked: a hair in from the edge, a stud thick (less under a
-- steep bank), its top just under the slab's, so it stands behind the slots that open between the slab's pieces toward
-- its bottom, where they lean apart round a bend. src = { base, wedge } (its look). A box and a wedge on it for each
-- piece of road over level ground, else triangles. Returns the part count.
local function emitFill(parent: any, pd: any, src: any, platform: boolean, walkOn: (number) -> boolean): number
	local path, segs, closed = pd.path, pd.segs, pd.closed
	local n, segCount = #path, #segs
	local T, halfW = S.Thickness, S.Width / 2
	local depth = if platform then math.max(S.PlatformDepth, 0.05) else 0
	-- (the slab the wall stands under: how deep it is, and how far under the road's surface its top lies)
	local slab, sunk = if platform then depth else T, if platform then T else 0
	local made = 0
	for _, side in { 1, -1 } do
		local out = halfW + (if walkOn(side) then math.max(S.SidewalkWidth, 0) else 0)
			+ (if platform then math.max(S.PlatformOverhang, 0) else 0) - 0.05
		local x = side * out
		-- the edge at vertex v: where it lies in plan (on the bisector of a bend), the wall's bottom and top there
		local at: { any } = table.create(n)
		for v = 1, n do
			local a = segs[if v > 1 then v - 1 elseif closed then segCount else 1]
			local b = segs[if v <= segCount then v else segCount]
			local m = Vector3.new(a.r.X + b.r.X, 0, a.r.Z + b.r.Z)
			m = if m.Magnitude > 1e-3 then m.Unit else b.r
			local p = path[v] + m * (x / math.max(m:Dot(b.r), 0.25))
			local k, lift = pd.bank[v], pd.lift[v]
			local low = path[v].Y - lift - T - depth
			at[v] = { p = p, k = k, low = low, gap = lift + k * x, plane = path[v].Y + k * x }
		end
		-- (where one end of a piece stands over that and the other well under it, as on a slope lying flat across a railway
		-- track: the wall only as far as it does)
		local function upTo(low: any, high: any): any
			if low.gap > -slab / 2 then
				return low
			end
			local f = low.gap / (low.gap - high.gap)
			local function mix(a: number, b: number): number
				return a + (b - a) * f
			end
			return {
				p = low.p:Lerp(high.p, f), k = mix(low.k, high.k), low = mix(low.low, high.low), gap = 0, plane = mix(low.plane, high.plane),
			}
		end
		for i, sg in segs do
			local A, B = at[i], at[i % n + 1]
			if math.max(A.gap, B.gap) > 0.03 and sg.d.Magnitude > 0 then
				if A.gap < B.gap then
					A = upTo(A, B)
				else
					B = upTo(B, A)
				end
				local steep = math.max(math.abs(A.k), math.abs(B.k))
				local w = if steep > 1e-3 then math.clamp(0.15 * slab / steep, 0.05, 1) else 1
				local under = sunk + math.min(0.05 + 0.1 * steep, slab / 2)
				local inward = sg.r * -side
				-- (every other one's bottom a hair higher, where neighbours overlap round a bend)
				local up = 0.01 * (i % 2)
				local a0, b0 = A.low + up, B.low + up
				local a1, b1 = math.max(A.plane - under - steep * w, a0), math.max(B.plane - under - steep * w, b0)
				local ha, hb = a1 - a0, b1 - b0
				local function P(e: any, y: number): any
					return Vector3.new(e.p.X, y, e.p.Z)
				end
				local run = Vector3.new(B.p.X - A.p.X, 0, B.p.Z - A.p.Z)
				if run.Magnitude < 0.05 or run:Dot(sg.d) <= 0 or math.max(ha, hb) < 0.02 then
					continue
				end
				if math.abs(a0 - b0) < 1e-3 then
					local h = math.min(ha, hb)
					if h > 0.01 then
						local box = src.base:Clone()
						box.Name = NAME
						box.Size = Vector3.new(w, h, run.Magnitude)
						local f = run.Unit
						local r = Vector3.new(-f.Z, 0, f.X)
						local toward = if r:Dot(inward) >= 0 then r else -r
						box.CFrame = CFrame.fromMatrix((P(A, a0 + h / 2) + P(B, a0 + h / 2)) / 2 + toward * (w / 2), r, Vector3.yAxis, -f)
						box.Parent = parent
						made += 1
					end
					if math.abs(ha - hb) > 0.01 then
						local high, lower = if ha > hb then A else B, if ha > hb then B else A
						made += emitRightWedge(parent, src.wedge, P(high, a0 + h), P(high, a0 + math.max(ha, hb)), P(lower, a0 + h), w, NAME, inward)
					end
				else
					local q0, q1, q2, q3 = P(A, a0), P(B, b0), P(B, b1), P(A, a1)
					if hb > 0.01 then
						made += emitTriangle(parent, src.wedge, q0, q1, q2, w, NAME, inward)
					end
					if ha > 0.01 then
						made += emitTriangle(parent, src.wedge, q0, q2, q3, w, NAME, inward)
					end
				end
			end
		end
	end
	return made
end

-- Takes the wall under a road's raised side (see emitFill) out of its model over the stretches `spans` ({ from, to } along
-- its path hp, a loop's on any lap): where a bridge carries it. Returns how many parts that took out.
local function clearFill(model: any, hp: any, spans: { any }): number
	local taken = 0
	for _, p in (if #spans > 0 then model:GetDescendants() else {}) do
		if p.Name == NAME and p:IsA("BasePart") then
			local s = hp.project(p.Position).s
			local over = false
			for _, r in spans do
				for _, lap in (if hp.closed then { -hp.total, 0, hp.total, 2 * hp.total } else { 0 }) do
					over = over or (s + lap >= r[1] - 1 and s + lap <= r[2] + 1)
				end
			end
			if over then
				p:Destroy()
				taken += 1
			end
		end
	end
	return taken
end

return {
	emitFill = emitFill,
	clearFill = clearFill,
}
