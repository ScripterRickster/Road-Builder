--[[
	Joints: Where two roads joined end to end (see Connections) meet on a bridge or in a tunnel, for Bridges and Tunnels: a bridge that
	runs on into the other road's stands on one pier there, not an abutment of its own either side, and a tunnel that runs on into the
	other's, alike in cross-section, has no portals in the middle of it.
]]

local Config = require(script.Parent.Config)
local Bridges = require(script.Parent.Bridges)
local Mirror = require(script.Parent.Mirror)
local Tunnels = require(script.Parent.Tunnels)

local DEFAULTS = Config.DEFAULTS

local Joints: any = {}

-- What a tunnel's cross-section comes from (see Tunnels' profileOf).
local CROSS = {
	"Width", "Thickness", "TwoWay", "LeftSidewalk", "RightSidewalk", "SidewalkWidth", "CurbHeight", "LeftParking", "RightParking",
	"Platform", "PlatformDepth", "TunnelType", "TunnelWallGap", "LiningThickness", "TunnelArchRise", "TunnelClearance", "TunnelWalkways",
	"WalkwaySides", "WalkwayWidth", "WalkwayHeight", "MiddleSupport", "PillarWidth", "GalleryOpenSide", "JetFans", "TunnelLights",
	Config.OWN_KEYS.Tunnel,
}

-- For roads built among recs: ctxOf(id), joinsFor(id): a road's context and intersections; groundOf(id): what its bridge's ground is
-- never looked for on, and the other roads there will be (see Bridges.build). Returns { bridge(id, e): how road id's bridge ends at its
-- end e ("start" / "finish"), if it runs right up to it: "joined", on the pier of both; "none", the other road having that; nil, on an
-- abutment; tunnel(id, e): whether its tunnel does without a portal there, if it runs right up to it }.
function Joints.new(recs: any, ctxOf: any, joinsFor: any, groundOf: any): any
	-- (the road meeting end e of road id, which of its ends does, and whether it's road id that carries on from it; not one of two
	-- one-way roads carrying on its halves)
	local function across(id: string, e: string): (string?, string, boolean)
		local rec = recs[id]
		local other = rec.linked and rec.linked[e]
		local them = other and recs[other]
		if not them or (rec.halves and rec.halves[e]) then
			return nil, e, false
		end
		local link = rec.links and rec.links[e]
		if type(link) == "table" and link.id == other then
			return if link.half then nil else other, link.at, true
		end
		for _, at in { "start", "finish" } do
			local theirs = them.links and them.links[at]
			if type(theirs) == "table" and theirs.id == id and theirs.at == e then
				return other, at, false
			end
		end
		return nil, e, false
	end
	local function value(set: any, k: string): any
		return if set[k] == nil then DEFAULTS[k] else set[k]
	end
	-- (whether what `find` finds along road id - { from, to, ... } each - runs right to its end `at`; found once each)
	local kept: { [any]: any } = { bridge = {}, tunnel = {} }
	local function reaches(kind: string, id: string, at: string, find: (any, any) -> { any }): boolean
		local ends = kept[kind][id]
		if not ends then
			ends = { start = false, finish = false }
			local ctx = ctxOf(id)
			for _, pc in if ctx then find(recs[id], ctx) else {} do
				ends.start = ends.start or pc[1] < 2
				ends.finish = ends.finish or pc[2] > ctx.hp.total - 2
			end
			kept[kind][id] = ends
		end
		return ends[at]
	end
	local function generated(rec: any): boolean
		return value(rec.settings, "Style") == "Generated" and not rec.ramp and not rec.roundabout
	end

	return {
		bridge = function(id: string, e: string): string?
			local other, at, mine = across(id, e)
			local them = other and recs[other]
			if not them or not generated(them) or not (value(them.settings, "BridgeWhole") or value(them.settings, "AutoBridges")) then
				return nil
			end
			local there = reaches("bridge", other :: string, at, function(rec: any, ctx: any): { any }
				local exclude, others = groundOf(other)
				return Bridges.spans(rec, ctx, nil, joinsFor(other), exclude, others)
			end)
			return if there then (if mine then "joined" else "none") else nil
		end,
		tunnel = function(id: string, e: string): boolean
			local other, at = across(id, e)
			local them = other and recs[other]
			if not them or not generated(them) or not (value(them.settings, "TunnelWhole") or value(them.settings, "AutoTunnels")) then
				return false
			end
			-- (as seen from this one: turned round where the two run against each other)
			local a, b = recs[id].settings, if at == e then Mirror.swapped(them.settings) else them.settings
			for _, k in CROSS do
				if value(a, k) ~= value(b, k) then
					return false
				end
			end
			return value(them.settings, "TunnelWhole") or reaches("tunnel", other :: string, at, function(rec: any, ctx: any): { any }
				local plan = Tunnels.plan(rec, ctx, nil, joinsFor(other), (groundOf(other)))
				return if plan then plan.pieces else {}
			end)
		end,
	}
end

return Joints
