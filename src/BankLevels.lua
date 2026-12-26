--[[
	BankLevels: Where a banked road (see Banking) stays level: where it meets other roads, where ramps leave or join it, where
	it carries on end to end into another, through its tunnels, and over its bridges but plain girders (BankLevels.new).
]]

local Config = require(script.Parent.Config)
local Street = require(script.Parent.Street)
local Banking = require(script.Parent.Banking)
local RoadData = require(script.Parent.RoadData)
local RoadContext = require(script.Parent.RoadContext)
local TemplateRoads = require(script.Parent.TemplateRoads)
local PlanGeometry = require(script.Parent.PlanGeometry)
local Ramps = require(script.Parent.Ramps)
local RoadJoins = require(script.Parent.RoadJoins)
local Stretches = require(script.Parent.Stretches)
local Bridges = require(script.Parent.Bridges)
local Tunnels = require(script.Parent.Tunnels)

local DEFAULTS = Config.DEFAULTS
local withSettings = RoadData.withSettings
local roadContext = RoadContext.roadContext
local TemplateRoad = TemplateRoads.TemplateRoad
local Plan2 = PlanGeometry.Plan2
local rampPlan = Ramps.rampPlan
local rampReach = Ramps.rampReach
local roadJoins = RoadJoins.roadJoins
local roadStretches = Stretches.roadStretches
local stretchPath = Stretches.stretchPath

local BankLevels: any = {}

-- Whether road rec's own settings bank its curves (a Generated road; not a ramp, which banks its own: see rampPlan; nor a
-- roundabout's ring).
function BankLevels.wanted(rec: any): boolean
	return rec.settings.BankedCurves == true and not rec.ramp and not rec.roundabout
		and (rec.settings.Style or DEFAULTS.Style) == "Generated"
end

-- For building among the stored roads recs (their links resolved): a function giving the stretches of road id that stay
-- level however its curves bank ({ { from, to } } by plan distance along it, see Banking.bankPath), or nil where it
-- isn't banked. Where a road meets others depends on how they all lie, and how it's banked on where it meets them: so
-- they're worked out here from every road as it lies unbanked, once each as they're asked for, on copies of the records
-- (what matching turn lanes to junctions keeps on them stays with those). replaced: the models the build takes away (what
-- a bridge never stands on). Also: the same for any Generated road, banked or not (where it can't rise to a level crossing
-- either: see Crossings), and a road's context as it lies unbanked.
function BankLevels.new(recs: any, replaced: { any }): ((string) -> { any }?, (string) -> { any }?, (string) -> any)
	local own: any, legs: any = nil, {}
	local contexts, joinCache = {}, {}
	local function ctxOf(id: any): any
		if contexts[id] == nil then
			local rec = own[id]
			contexts[id] = if rec and not rec.ramp then roadContext(rec) or TemplateRoad.context(rec) or false else false
		end
		return contexts[id] or nil
	end
	local function rampCtx(id: any): any
		local ctx = ctxOf(id)
		return if ctx and not ctx.template then ctx else nil
	end
	local function ready()
		if own then
			return
		end
		own = {}
		for id, rec in recs do
			local copy = table.clone(rec)
			copy.turnsBy, copy.turnsTaken = nil, nil
			own[id] = copy
		end
		-- (the entries of ramps carrying on into a roundabout, or into a road they meet too steeply: roads of their own)
		local found = {}
		for id, rec in own do
			if rec.ramp then
				local ok, info = pcall(Plan2.ringLeg, rec, own, ctxOf, rampCtx)
				if ok and info then
					found[id] = info
				end
			end
		end
		for id, info in found do
			legs[id], own[info.leg.id] = info, info.leg
		end
	end
	local function zonesOf(id: string): { any }?
		local rec = recs[id]
		if not rec or rec.ramp or rec.roundabout then
			return nil
		end
		ready()
		local ctx = rampCtx(id)
		if not ctx then
			return nil
		end
		local set = rec.settings
		if set.TunnelWhole == true then
			return { { -1e9, 1e9 } }
		end
		local function num(key: string): number
			return tonumber(set[key]) or DEFAULTS[key]
		end
		local hp, total, closed = ctx.hp, ctx.hp.total, ctx.hp.closed
		local plan, planTotal = Banking.planOf(ctx.pd, hp)
		local level: { any } = {}
		local function zone(a: number, b: number)
			a, b = plan(math.min(a, b)), plan(math.max(a, b))
			if closed and planTotal > 0 then
				-- (from the lap it starts on)
				local lap = math.floor(a / planTotal) * planTotal
				a, b = a - lap, b - lap
			end
			table.insert(level, { a, b })
		end
		-- (s, on whichever lap of a loop lies nearest `near`)
		local function by(s: number, near: number): number
			return if closed and total > 0 then near + ((s - near + total / 2) % total - total / 2) else s
		end

		local joins = roadJoins(id, own, ctxOf, joinCache)
		-- (the marks before a junction: its crosswalk and stop line)
		local marks = Street.walkDepth(set) + num("StopLineGap") + num("StopLineWidth") + 6
		-- Where it stops at another road (and goes on past it): over the straight run it comes in along, twisting into that
		-- road's own fall where that climbs (see stretchPath), and across it.
		local back: { [any]: number } = {}
		for _, ap in joins.cuts do
			back[ap] = math.max(tonumber(ap.room) or 0, if ap.bayFollow then tonumber(ap.bayNeed) or 0 else 0, ctx.W / 2) + 4
		end
		if #joins.cuts > 0 then
			for _, st in roadStretches(ctx, joins.cuts) do
				local ok, _, twisting = withSettings(set, function(): (boolean, any, any)
					return pcall(stretchPath, ctx, st)
				end)
				for _, tw in (if ok then twisting else {}) do
					local s = by(hp.project(tw.at).s, tw.ap.cut)
					back[tw.ap] = math.max(back[tw.ap] or 0, math.abs(s - tw.ap.cut) + 2 * ctx.W + 2)
				end
			end
		end
		for ap, reach in back do
			local across = (tonumber(ap.major.W) or ctx.W) / math.max(ap.sinA, 0.3) + 4
			zone(ap.cut - (if ap.dirIn > 0 then reach else across), ap.cut + (if ap.dirIn > 0 then across else reach))
		end
		-- Where others stop at it: over their mouths and curb returns, the marks either side, and the turn lanes added there.
		for _, ap in joins.mouths do
			local mid = ap.sJ + (tonumber(ap.major.off) or 0)
			local lo, hi = mid - ap.minor.W / 2 / math.max(ap.sinA, 0.3), mid + ap.minor.W / 2 / math.max(ap.sinA, 0.3)
			for _, c in ap.corners do
				for _, q in { c.tJ, c.x, c.xBay, c.markJ } do
					if q then
						local s = by(hp.project(q).s, mid)
						lo, hi = math.min(lo, s), math.max(hi, s)
					end
				end
			end
			-- (marks lying along the way in's edges, where it comes in at a slant)
			local slant = ctx.W / 2 * math.sqrt(math.max(1 / math.max(ap.sinA, 0.3) ^ 2 - 1, 0))
			local before, after = marks + slant, marks + slant
			for dir, bay in ap.j.majorBay or {} do
				local w = math.max(bay.w[1] or 0, bay.w[-1] or 0)
				local need = marks + slant + (tonumber(bay.length) or 0) + (tonumber(bay.ratio) or 0) * w + w + 6
				if dir > 0 then
					before = math.max(before, need)
				else
					after = math.max(after, need)
				end
			end
			zone(lo - before, hi + after)
		end
		-- Where ramps leave or join it: all along their lanes beside it, on to where their pavement and sidewalks have left
		-- its own.
		local openings = { barrierGaps = {}, sidewalkGaps = {}, shoulderGaps = {}, platformGaps = {} }
		for rid, ramp in own do
			if ramp.ramp and (ramp.ramp.start == id or ramp.ramp.finish == id) then
				local ok, rp = true, nil
				if legs[rid] then
					rp = legs[rid].plan
				else
					ok, rp = pcall(rampPlan, ramp, rampCtx)
				end
				if ok and rp then
					for _, e in rp.ends do
						if e.ctx.rec.id == id then
							local from, to = rampReach(rp, e)
							zone(from, to)
						end
					end
					for field, into in openings do
						for side, list in (rp.openings[id] and rp.openings[id][field]) or {} do
							into[side] = into[side] or {}
							table.move(list, 1, #list, #into[side] + 1, into[side])
						end
					end
				end
			end
		end
		-- Where it carries on end to end into another road: at the joint, and as far as it widens to meet a wider one.
		for e, at in { start = 0, finish = total } do
			local partner = rec.linked and rec.linked[e]
			if not closed and (partner or (rec.halves and rec.halves[e])) then
				local other = partner and own[partner]
				local wider = if other then math.max(((tonumber(other.settings.Width) or DEFAULTS.Width) - ctx.W) / 2, 0) else 0
				local reach = math.min(num("MergeTaper") * wider + 6, total)
				zone(if at > 0 then at - reach else 0, if at > 0 then at else reach)
			end
		end
		-- Over its bridges, but on plain girders (Beam), whose deck leans with it: what stands beside, over or under any other
		-- kind's (trusses, arches, towers and their cables) stands level.
		if (set.BridgeType or DEFAULTS.BridgeType) ~= "Beam" and (set.AutoBridges == true or set.BridgeWhole == true) then
			local exclude = table.clone(replaced)
			table.insert(exclude, rec.model)
			for _, pc in Bridges.spans(rec, ctx, openings, joins, exclude) do
				zone(pc[1] - 4, pc[2] + 4)
			end
		end
		-- Through its tunnels, and a little before them.
		if set.AutoTunnels == true then
			local ok, found = pcall(Tunnels.plan, rec, ctx, openings, joins, {})
			if ok and found then
				local before = 6 + math.max(num("PortalLength"), 0)
				for _, pc in found.pieces do
					zone(pc[1] - before, pc[2] + before)
				end
			end
		end
		return level
	end
	-- (worked out once each: false where it has none)
	local kept: { [string]: any } = {}
	local function once(id: string): { any }?
		if kept[id] == nil then
			kept[id] = zonesOf(id) or false
		end
		return kept[id] or nil
	end
	return function(id: string): { any }?
		local rec = recs[id]
		return if rec and BankLevels.wanted(rec) then once(id) else nil
	end, once, function(id: string): any
		ready()
		return rampCtx(id)
	end
end

return BankLevels
