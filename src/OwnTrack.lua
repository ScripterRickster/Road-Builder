--[[
	OwnTrack: Railway track laid with a model of your own (Track, see OwnModels): a piece of straight track, its pivot's front
	(-Z) along it. What's as long as the piece (its rails, its bed) is swept along the track, stretched to each straight run;
	what's shorter (sleepers, clips, a post) and Models in it repeat, every length of the piece (or its own RoadSpacing).

	Its rails are the parts named Rail; else its two highest narrow parts as long as it, either side of its middle; else it's
	taken to have the gauge the Rails tab has. Its gauge and heights come from them, so level crossings pave up to them, switches
	and buffer stops fit them, and bridges carry its bed. It lies on its lowest point; with RoadPivot its pivot is in the middle
	between the rails, at the height of the ground.
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local Mirror = require(script.Parent.Mirror)
local OwnModels = require(script.Parent.OwnModels)

local S = Config.S

local OwnTrack: any = {}

-- how far a bed lies in the ground, where its pivot doesn't say; how wide a rail (or anything laid along a line of its own) is at
-- the most; how far apart the beds of tracks side by side lie in height where they overlap
local SUNK, NARROW, APART = 0.15, 1.5, 0.012

local RAIL = { rail = true, rails = true, leftrail = true, rightrail = true, raill = true, railr = true, railleft = true, railright = true }

local function heightOf(s: any): number
	return if s.yAxis == 1 then s.size.X elseif s.yAxis == 2 then s.size.Y else s.size.Z
end

-- Own taken apart, by the middle between its rails and the height of the ground: { strips (what's swept: rail: whether it's a
-- rail's), repeats, centers (each track's middle, where it has several), gauge, rw, top, base (the rails' tops and undersides),
-- lift (its bed's top), flat (how far that reaches out), half (how far all of it does), low (its lowest), sleeper, look (a rail
-- of it; nil where none's told apart: its gauge is the Rails tab's, see layout) }.
local function parts(own: any): any
	local key = if Mirror.active then "trackFlipped" else "track"
	if own[key] then
		return own[key]
	end
	local tpl = OwnModels.sweep(own, Mirror.active)
	local up = if own.pivoted then 0 else -SUNK
	local strips, repeats = {}, {}
	for _, s in tpl.strips do
		local c = OwnModels.moved(s, 0, up)
		c.whole = true
		if s.base:IsA("MeshPart") and s.hi - s.lo > NARROW and s.base:GetAttribute("RoadMode") == nil then
			-- (with sleepers in it, say: neither bent nor cut, see lay)
			c.mesh, c.long = true, tpl.length
			table.insert(repeats, c)
		else
			table.insert(strips, c)
		end
	end
	for _, r in tpl.repeats do
		local c = table.clone(r)
		c.y, c.top, c.long = r.y + up, r.top + up, r.back + r.front
		table.insert(repeats, c)
	end

	-- its rails: by name, or by how they lie
	local rails = {}
	for _, s in strips do
		if RAIL[(string.gsub(string.lower(s.base.Name), "[^%a]", ""))] then
			table.insert(rails, s)
		end
	end
	local lo, hi, low, top = math.huge, -math.huge, 0, -math.huge
	for _, list in { strips, repeats } do
		for _, s in list do
			lo, hi, top = math.min(lo, s.lo), math.max(hi, s.hi), math.max(top, s.top)
			if s.yAxis and s.size then
				low = math.min(low, s.top - heightOf(s))
			end
		end
	end
	local named = #rails > 0
	if not named then
		local mid = if own.pivoted then 0 else (lo + hi) / 2
		local best: any = {}
		for _, s in strips do
			if s.hi - s.lo <= NARROW then
				local side = if (s.lo + s.hi) / 2 > mid then 1 else -1
				local b = best[side]
				if not b or s.top > b.top + 0.02 or (s.top > b.top - 0.02 and math.abs(s.x - mid) < math.abs(b.x - mid)) then
					best[side] = s
				end
			end
		end
		if best[1] and best[-1] and math.abs(best[1].top - best[-1].top) < 0.1 then
			rails = { best[-1], best[1] }
		end
	end
	-- (each rail's head: the highest of what lies on its line)
	local heads = {}
	table.sort(rails, function(a: any, b: any): boolean
		return a.x < b.x
	end)
	for _, s in rails do
		local last = heads[#heads]
		if last and s.lo < last.hi + 0.05 and s.hi > last.lo - 0.05 then
			if s.top > last.top + 1e-3 then
				heads[#heads] = s
			end
			last.under = math.min(last.under, s.top - heightOf(s))
			heads[#heads].under = last.under
		else
			s.under = s.top - heightOf(s)
			table.insert(heads, s)
		end
	end
	local info: any = { strips = strips, repeats = repeats, length = tpl.length, low = low, centers = { 0 } }
	local mid = if own.pivoted then 0 else (lo + hi) / 2
	if #heads % 2 == 1 and #heads > 1 then
		-- (one too many, a third rail say: the one of another height, or else the furthest out)
		local worst, most = 1, -1
		for i, s in heads do
			local odd = 0
			for _, o in heads do
				odd += if math.abs(o.top - s.top) > 0.02 then 100 else 0
			end
			odd += math.abs(s.x - mid)
			if odd > most then
				worst, most = i, odd
			end
		end
		table.remove(heads, worst)
	end
	if #heads >= 2 then
		local n = math.floor(#heads / 2)
		local middles = {}
		for i = 1, n do
			middles[i] = (heads[2 * i - 1].hi + heads[2 * i].lo) / 2
		end
		info.gauge, info.rw = heads[2].lo - heads[1].hi, heads[1].hi - heads[1].lo
		mid = (middles[1] + middles[n]) / 2
		for i, m in middles do
			info.centers[i] = m - mid
		end
		info.top, info.base, info.look = heads[1].top, heads[1].under, heads[1].base
		for _, s in rails do
			for _, h in heads do
				s.rail = s.rail or (s.lo < h.hi + 0.05 and s.hi > h.lo - 0.05)
			end
		end
	else
		info.gauge, info.rw, info.top, info.base = 5, 0.35, top, top - 0.7
	end
	-- (all of it by the middle between them)
	for _, list in { strips, repeats } do
		for _, s in list do
			for _, c in { s, table.unpack(s.row or {}) } do
				c.x -= mid
				c.lo -= mid
				c.hi -= mid
			end
		end
	end
	info.half = math.max(mid - lo, hi - mid)
	info.lift, info.flat = 0, info.gauge / 2 + info.rw + 0.5
	local bed: any = nil
	for _, s in strips do
		if not s.rail and s.hi - s.lo >= 0.8 * info.gauge and s.top < info.top + 0.05 and (not bed or s.top > bed.top) then
			bed = s
		end
	end
	if bed then
		info.lift, info.flat = math.max(bed.top, 0), math.max(-bed.lo, bed.hi)
	end
	-- (what lies across under the rails: the longest, and those about as long, are its sleepers)
	for _, r in repeats do
		r.across = r.yAxis ~= nil and r.size ~= nil and r.hi - r.lo >= info.gauge and r.top <= info.top and r.long <= 0.6 * tpl.length + 1e-3
		if r.across and (not info.sleeper or r.hi - r.lo > info.sleeper.length) then
			info.sleeper = { top = r.top, height = heightOf(r), length = r.hi - r.lo, width = r.long }
		end
	end
	for _, r in repeats do
		r.sleeper = r.across and r.hi - r.lo > 0.8 * info.sleeper.length
	end
	own[key] = info
	return info
end

-- How a track of your own is laid out across, as Rails.layout says it (its settings in force), with own (the model) and parts
-- (see above).
function OwnTrack.layout(own: any): any
	local P = parts(own)
	if not P.look then
		P.gauge, P.rw, P.base = math.max(S.TrackGauge, 0.5), math.max(S.TrackRailWidth, 0.05), P.top - math.max(S.TrackRailHeight, 0.1)
	end
	local count = math.clamp(math.round(S.TrackCount), 1, 8)
	local centers = table.create(count)
	local spacing = math.max(S.TrackSpacing, P.gauge + 2 * P.rw + 1)
	if #P.centers > 1 then
		centers = table.clone(P.centers)
	else
		for j = 1, count do
			centers[j] = (j - (count + 1) / 2) * spacing
		end
	end
	local last = centers[#centers]
	local reach = if #P.centers > 1 then 0 else last
	local flush = P.top - P.lift < 0.12
	return {
		own = own, parts = P, centers = centers, gauge = P.gauge, rw = P.rw, rh = P.top - P.base,
		-- (rails flush in a bed level with the road: it runs on across as a street's does)
		bed = if flush and math.abs(P.top) < 0.15 then "Street" elseif P.lift > 0.1 then "Ballast" else "None",
		outer = last + P.gauge / 2 + P.rw, strips = {}, slopes = {}, flush = flush, clear = last + 1.1 * P.gauge + 0.5, lift = P.lift,
		under = math.max(-P.low, 0.1), base = P.base, top = P.top, flat = P.flat + reach, half = P.half + reach, sleeper = P.sleeper,
	}
end

-- A rail Rails makes (a switch's) in the look of the ones it's among, where those are a model's of your own.
function OwnTrack.paint(L: any, part: any)
	local look = L.own and L.parts.look
	if look then
		part.Material, part.MaterialVariant, part.Color = look.Material, look.MaterialVariant, look.Color
		part.Reflectance, part.Transparency = look.Reflectance, look.Transparency
	end
end

-- Whether something of a track of your own lies out past what a bridge's kerbs (or a tunnel's walls) leave it: its shoulders.
local function outside(L: any, s: any): boolean
	return (s.hi > L.parts.flat + 0.1 or s.lo < -L.parts.flat - 0.1) and s.top <= L.lift + 0.1 and not s.rail
		and not (s.lo < 0 and s.hi > 0)
end

-- Lays track T (see Rails.trackContext) with the model of your own its layout has, into model, counted in stats; rails: Rails;
-- the rest as Rails.build has it.
function OwnTrack.build(rails: any, model: any, T: any, stats: any, covered: ((any) -> boolean)?, held: { any }?, joins: any)
	local L, pd, hp = T.L, T.pd, T.hp
	local P = L.parts
	local copies = if #P.centers > 1 then { 0 } else L.centers
	-- (a strip along the track, x out from its middle, over all of it or what's left of it outside `ranges`)
	local function sweep(s: any, x: number, up: number, ranges: any, kind: string)
		-- (one that's narrow along a line of its own, so its joints meet round a bend)
		local own = s.hi - s.lo <= NARROW
		local line = if own then x + s.x else x
		local c = OwnModels.moved(s, if own then -s.x else 0, up)
		local deep = not own and s.thicken == true
		local more = { length = P.length }
		if ranges then
			for _, r in rails.outside(hp, ranges) do
				stats[kind] += rails.sweep(model, rails.lineBetween(hp, line, r[1], r[2]), false, { c }, deep, more)
			end
		else
			stats[kind] += rails.sweep(model, if line == 0 then pd.path else rails.lineAt(pd, line), pd.closed, { c }, deep, more)
		end
	end
	for j, c in copies do
		local up = if j % 2 == 0 and c - copies[j - 1] < P.half * 2 then APART else 0
		for _, s in P.strips do
			if s.rail then
				-- (which of its tracks' rails it is)
				local best, e = j, if s.x > 0 then 1 else -1
				if #P.centers > 1 then
					for k, at in P.centers do
						if math.abs(s.x - at) < math.abs(s.x - P.centers[best]) then
							best = k
						end
					end
					e = if s.x > P.centers[best] then 1 else -1
				end
				sweep(s, c, 0, if joins then joins.cuts(best, e) else nil, "rail")
			else
				sweep(s, c, up, if held and #held > 0 and outside(L, s) then held else nil, "bed")
			end
		end
	end

	-- what repeats along it: none under a road's paving, or where it's another track's (see Switches)
	local total = hp.total
	-- (r is a mesh, or several one after another: each as it is, but a little longer or shorter, so that they fill the track and each meets the next round a
	-- bend, over all its width)
	local function lay(r: any, x: number)
		local count = math.max(1, math.round(total / P.length))
		local scale = total / (count * P.length)
		local list: { any } = {}
		for k = 0, count - 1 do
			for _, p in r.row or { r } do
				local a, b = (k * P.length + (p.from or 0)) * scale, (k * P.length + (p.to or P.length)) * scale
				local at, sg = hp.point((a + b) / 2)
				local right, stand = Banking.frame(sg.d, at)
				table.insert(list, { p = p, s = (a + b) / 2, half = (b - a) / 2, at = at + right * (x + p.x), d = sg.d, right = right, stand = stand, up = 0 })
			end
		end
		-- (how far one reaches toward the next, or the one before, and whether the track turns there)
		local function reach(one: any, other: any): (number, boolean)
			if not other then
				return one.half, false
			end
			local turn = math.acos(math.clamp(one.d:Dot(other.d), -1, 1)) / 2
			local far = (other.at - one.at).Magnitude * one.half / (one.half + other.half)
			return math.min(far / math.cos(turn) + (one.p.hi - one.p.lo) / 2 * math.tan(turn), 1.35 * one.half), turn > 1e-3
		end
		for i, one in list do
			local before = if i > 1 then list[i - 1] elseif hp.closed then list[#list] else nil
			local after = if i < #list then list[i + 1] elseif hp.closed then list[1] else nil
			local back, turns = reach(one, before)
			local front = reach(one, after)
			-- (their tops lie in one another there: by turns a hair higher)
			one.up = if turns and i > 1 and before.up == 0 then 0.004 else 0
			local q = one.at + one.d * (front - back) / 2
			if (joins and joins.sleepers(one.s)) or (covered and covered(one.at)) then
				continue
			end
			local p, long = one.p, front + back
			local c, size = p.base:Clone(), p.size
			c.Size = Vector3.new(if p.axis == 1 then long else size.X, if p.axis == 2 then long else size.Y, if p.axis == 3 then long else size.Z)
			c.CFrame = CFrame.fromMatrix(q + one.stand * (p.y + one.up), one.right, one.stand, -one.d) * p.rot
			c.Parent = model
			stats.sleeper += 1
		end
	end
	-- (where a switch's sleepers lie already: a piece with several tracks has one for each side by side)
	local spanned: { [string]: boolean } = {}
	for _, r in P.repeats do
		if r.mesh then
			for _, c in copies do
				lay(r, c)
			end
			continue
		end
		local count = math.max(1, math.round(total / r.spacing))
		local plain = r.base.ClassName == "Part" and r.axis ~= nil and r.base.Shape == Enum.PartType.Block
		for k = 0, count - 1 do
			local s = (r.phase + k * r.spacing) * total / (count * r.spacing)
			if not hp.closed and (s < (r.long or 0) / 2 - 0.05 or s > total - (r.long or 0) / 2 + 0.05) then
				continue
			end
			local p, sg = hp.point(s)
			local right, stand = Banking.frame(sg.d, p)
			local spans = if joins then joins.sleepers(s) else nil
			local places: { any } = {}
			if spans and r.sleeper then
				local here = string.format("%.2f", s)
				for _, span in if spanned[here] then {} else spans do
					table.insert(places, { x = (span[1] + span[2]) / 2, wide = span[2] - span[1] })
				end
				spanned[here] = true
			elseif not spans then
				for _, c in copies do
					table.insert(places, { x = c + r.x })
				end
			end
			for _, at in places do
				local q = p + right * at.x
				if covered and covered(q) then
					continue
				end
				local c = r.base:Clone()
				if at.wide then
					-- (a switch's: as long as it takes)
					if plain then
						local size = c.Size
						c.Size = if math.abs(r.rot.XVector.X) > 0.99 then Vector3.new(at.wide, size.Y, size.Z)
							elseif math.abs(r.rot.YVector.X) > 0.99 then Vector3.new(size.X, at.wide, size.Z)
							else Vector3.new(size.X, size.Y, at.wide)
					else
						c = rails.part("Sleeper", "TrackSleeper")
						c.Size = Vector3.new(at.wide, P.sleeper.height, P.sleeper.width)
					end
				end
				local turn = if at.wide and not plain then CFrame.identity else r.rot
				local y = if at.wide and not plain then P.sleeper.top - P.sleeper.height / 2 else r.y
				local cf = CFrame.fromMatrix(q + stand * y, right, stand, -sg.d) * turn
				if r.isModel then
					c:PivotTo(cf)
				else
					c.CFrame = cf
				end
				c.Parent = model
				stats.sleeper += r.partCount
			end
		end
	end
	if joins then
		stats.rail += joins.finish(model)
	end
end

return OwnTrack
