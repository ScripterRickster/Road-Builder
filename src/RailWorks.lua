--[[
	RailWorks: A railway track's bridges and tunnels (RailWorks.new). They're the road ones (see Bridges, Tunnels; the
	Bridges and Tunnels tabs' settings, kept with the track), built as for a road as wide as the track's bed whose surface
	is that bed's level top: all along a track built as a bridge or tunnel (Build: Rail Bridge, Rail Tunnel), and with Auto
	Bridges and Auto Tunnels wherever a road would have them. On a bridge the bed lies between two kerbs, on the deck (and
	with Walkways On Bridges, a walkway and railing outside each); in one and in a tunnel, a ballast bed has no sloping
	shoulders. A tunnel keeps its clearance over the rails, and over their wires.
]]

local Bridges = require(script.Parent.Bridges)
local Config = require(script.Parent.Config)
local Mirror = require(script.Parent.Mirror)
local Rails = require(script.Parent.Rails)
local RoadContext = require(script.Parent.RoadContext)
local Tunnels = require(script.Parent.Tunnels)
local Wires = require(script.Parent.Wires)

local DEFAULTS = Config.DEFAULTS
local pathHelper = RoadContext.pathHelper

local RailWorks: any = {}

-- how wide a kerb along a bridge's deck is, and a walkway outside it
local KERB, WALK = 0.7, 3.5

-- How far out from track T's middle a bridge's kerbs (and a tunnel's floor beside it) begin: past its bed, and past a train.
function RailWorks.inner(L: any): number
	return math.max(L.flat, L.clear)
end

-- How far a bridge's deck reaches out from track T's middle.
function RailWorks.deck(T: any): number
	return RailWorks.inner(T.L) + KERB + (if T.rec.settings.TrackDeckWalks == true then WALK else 0)
end

-- Track T (see Rails.trackContext) as a road `half` studs to either side for Bridges and Tunnels: its record (its settings
-- the track's, on a plain road with nothing beside it) and context (its path raised to its bed's top).
local function asRoad(T: any, half: number): (any, any)
	local L = T.L
	local set = Rails.settings(T.rec.settings)
	if Mirror.active then
		set = Mirror.swapped(set)
	end
	set.Width, set.Thickness = 2 * half, L.lift + L.under
	set.TwoWay, set.LanesPerDirection = false, 1
	local pd = Rails.lifted(T.pd, L.lift)
	local ctx: any = {
		pd = pd, hp = pathHelper(pd), W = 2 * half,
		layout = { center = 0, median = 0, doubled = 0, innerL = half, innerR = half, laneW = 2 * half, lanes = 1 },
	}
	local rec = {
		id = T.rec.id, model = T.rec.model, points = T.rec.points, settings = set, track = true, previewGround = T.rec.previewGround,
	}
	return rec, ctx
end

-- Whether settings `set` ask for bridges, or tunnels, at all.
local function wants(set: any, auto: string, whole: string): boolean
	return set[auto] == true or set[whole] == true
end

local function asBridge(T: any): (any, any)
	local rec, ctx = asRoad(T, RailWorks.deck(T))
	ctx.deck = { inner = RailWorks.inner(T.L), kerb = KERB, walk = T.rec.settings.TrackDeckWalks == true }
	-- (over the rails, and over their wires)
	local clear = tonumber(rec.settings.OverheadClearance) or DEFAULTS.OverheadClearance
	rec.settings.OverheadClearance = math.max(clear, RailWorks.wireTop(T) + 1)
	return rec, ctx
end

-- What track T takes up (see Stands): its trains' way, or its bed where that's wider; and bed: how far out all of that reaches, its
-- shoulders too; trains: that way alone, up to their roofs; deck: what carries it over whatever's under it.
function RailWorks.surface(T: any): any
	local L, set = T.L, T.rec.settings
	local depth = Bridges.depth(set)
	local way = L.centers[#L.centers] + 1.05 * L.gauge
	local half = math.max(way, L.flat)
	local deck = if depth > 0 then RailWorks.deck(T) else L.half
	local past = if depth > 0 then Bridges.past((asBridge(T)).settings) else nil
	local function runs(s: number): boolean
		return depth > 0 and Bridges.runs(T.rec, T.hp, s)
	end
	return {
		hp = T.hp, lo = -half, hi = half, under = L.under, bed = math.max(half, L.half),
		trains = { hp = T.hp, lo = -way, hi = way, under = 0, room = L.top + 14.5 },
		deck = {
			hp = T.hp, lo = -deck, hi = deck, under = L.under + depth, cap = Bridges.cap(set),
			at = function(out: number, s: number): number
				return L.under + (if Bridges.runs(T.rec, T.hp, s) then Bridges.depth(set, out, -deck, deck) else 0)
			end,
			off = if T.pd.banked then function(_: any, out: number, s: number): number
				local _, sg, _, t = T.hp.point(s)
				return if sg.k0 then (sg.k0 + (sg.k1 - sg.k0) * t / math.max(sg.len, 1e-9)) * out else 0
			end else nil,
			more = if past then function(s: number): (number, number)
				if runs(s) then
					return past[1], past[-1]
				end
				return 0, 0
			end else nil,
			most = if past then math.max(past[1], past[-1]) else 0, runs = runs,
		},
	}
end

local function asTunnel(T: any): (any, any)
	local L = T.L
	local half = RailWorks.inner(L)
	local rec, ctx = asRoad(T, half)
	local set = rec.settings
	ctx.sunk = L.lift
	if L.flat < half - 0.05 then
		ctx.under = L.lift + L.under
	end
	local clear = (tonumber(set.TunnelClearance) or DEFAULTS.TunnelClearance) + math.max(L.top - L.lift, 0)
	set.TunnelClearance = math.max(clear, RailWorks.wireTop(T, true) + 1.5)
	-- (lights and fans between the tracks and beside them: nothing hangs over a track's middle but its wire)
	local count = #L.centers
	local rows = {}
	if count == 1 then
		rows = { -0.6 * half, 0.6 * half }
	else
		for j = 1, count - 1 do
			table.insert(rows, (L.centers[j] + L.centers[j + 1]) / 2)
		end
	end
	-- (what stands down the middle: only between two tracks, with room for trains either side of it)
	if (set.MiddleSupport or DEFAULTS.MiddleSupport) ~= "None" then
		local between = if count % 2 == 0 then L.centers[count / 2 + 1] - (L.clear - L.centers[count]) else 0
		if between < math.max(tonumber(set.PillarWidth) or DEFAULTS.PillarWidth, 0.5) / 2 then
			set.MiddleSupport = "None"
		else
			local m = L.centers[count]
			rows = { -m / 2 - 0.5, m / 2 + 0.5 }
		end
	end
	ctx.rows = rows
	return rec, ctx
end

-- How high over its bed's top the highest of track T's wires (and what holds them) reaches (inside: in a tunnel, where only
-- the contact wire runs); 0 without any.
function RailWorks.wireTop(T: any, inside: boolean?): number
	local set = T.rec.settings
	return if set.OverheadWires == true then T.L.top - T.L.lift + Wires.reach(set, inside) else 0
end

-- The bridges and tunnels of track T, on the ground and through what's over it as they're found: exclude, others: see
-- Bridges.build; openings (optional): where its deck is open to other tracks' (see Switches.new's openings); posts (optional): what
-- stands by other roads and tracks (see Stands). Returns { held (where its bed has no shoulders: see Rails.build), bridge (a Model),
-- bridgeParts, spans (where its bridges run: { from, to, ... } along it), stands (what of them stands on the ground), tunnels
-- (where its tunnels do), finish(model, stats) }.
function RailWorks.new(T: any, exclude: { any }, others: { any }, openings: any?, posts: { any }?): any
	local W: any = { held = {}, spans = {}, stands = {}, tunnels = {}, bridgeParts = 0 }
	local set = T.rec.settings
	local plan: any, trec: any, tctx: any = nil, nil, nil
	if wants(set, "AutoTunnels", "TunnelWhole") then
		trec, tctx = asTunnel(T)
		plan = Tunnels.plan(trec, tctx, nil, nil, exclude)
		local style = trec.settings.PortalStyle or DEFAULTS.PortalStyle
		local out = if style == "Hood" or style == "Bevelled"
			then math.max(tonumber(trec.settings.PortalLength) or DEFAULTS.PortalLength, 0)
			else 0
		for _, pc in (if plan then plan.pieces else {}) do
			local a, b = pc[1] - (if pc[3] == "joined" then 0 else out), pc[2] + (if pc[4] == "joined" then 0 else out)
			table.insert(W.tunnels, { a, b })
			table.insert(W.held, { a, b })
		end
	end
	if wants(set, "AutoBridges", "BridgeWhole") then
		local rec, ctx = asBridge(T)
		local opts = nil
		if openings then
			-- (nothing beside the deck there either: a truss gives way to plain girders)
			ctx.deck.gaps, ctx.deck.ends = openings, openings
			opts = { barrierGaps = { [1] = openings[1], [-1] = openings[-1] } }
		end
		local bridge, made, _, spans, stands, blocked = Bridges.build(rec, ctx, opts, nil, exclude, others, posts)
		if bridge then
			W.bridge, W.bridgeParts, W.spans, W.stands, W.blocked = bridge, made, spans or {}, stands or {}, blocked
			W.type = rec.settings.BridgeType or DEFAULTS.BridgeType
			for _, pc in W.spans do
				table.insert(W.held, { pc[1], pc[2] })
			end
		end
	end
	-- How high over the track's path its tunnel's roof is, x out to its right, s along it; nil outside one.
	function W.ceiling(s: number, x: number): number?
		for _, pc in (if plan then plan.pieces else {}) do
			for _, lap in if T.hp.closed then { -T.hp.total, 0, T.hp.total } else { 0 } do
				if s + lap > pc[1] + 1 and s + lap < pc[2] - 1 then
					return T.L.lift + (Tunnels.ceilingAt(plan.t.prof, x) or plan.t.prof.C)
				end
			end
		end
		return nil
	end
	-- Puts them into the track's model, counted in its stats (see Network's emitTrack).
	function W.finish(model: any, stats: any)
		if W.bridge then
			W.bridge.Parent = model
			stats.bridge, stats.blocked = W.bridgeParts, W.blocked
			stats.total += W.bridgeParts
		end
		if plan then
			local tunnel, made, jobs = Tunnels.build(trec, tctx, plan)
			if tunnel then
				tunnel.Parent = model
				stats.tunnel = made
				stats.total += made
			end
			if #jobs > 0 then
				stats.tunnelJobs = jobs
			end
		end
	end
	return W
end

-- Where track T lies level though it's banked (see Banking): through its tunnels, and over its bridges but on plain girders;
-- { from, to } along it, worked out from it as it lies unbanked.
function RailWorks.level(T: any, exclude: { any }): { any }
	local set = T.rec.settings
	local out = {}
	if set.TunnelWhole == true then
		return { { -1e9, 1e9 } }
	end
	if set.AutoTunnels == true then
		local rec, ctx = asTunnel(T)
		local ok, plan = pcall(Tunnels.plan, rec, ctx, nil, nil, exclude)
		local before = 6 + math.max(tonumber(set.PortalLength) or DEFAULTS.PortalLength, 0)
		for _, pc in (if ok and plan then plan.pieces else {}) do
			table.insert(out, { pc[1] - before, pc[2] + before })
		end
	end
	if wants(set, "AutoBridges", "BridgeWhole") and (set.BridgeType or DEFAULTS.BridgeType) ~= "Beam" then
		local rec, ctx = asBridge(T)
		for _, pc in Bridges.spans(rec, ctx, nil, nil, exclude) do
			table.insert(out, { pc[1] - 4, pc[2] + 4 })
		end
	end
	return out
end

return RailWorks
