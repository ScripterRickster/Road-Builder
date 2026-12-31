--[[
	Connections: Roads joined end to end (the Connect table).
]]

local Config = require(script.Parent.Config)
local Banking = require(script.Parent.Banking)
local Mirror = require(script.Parent.Mirror)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Path = require(script.Parent.Path)
local Lanes = require(script.Parent.Lanes)
local RoadSurface = require(script.Parent.RoadSurface)
local PieceTemplates = require(script.Parent.PieceTemplates)
local TemplateRoads = require(script.Parent.TemplateRoads)
local RoadData = require(script.Parent.RoadData)
local RoadContext = require(script.Parent.RoadContext)
local PlanGeometry = require(script.Parent.PlanGeometry)
local CulDeSac = require(script.Parent.CulDeSac)
local Driveways = require(script.Parent.Driveways)
local Street = require(script.Parent.Street)

local DEFAULTS = Config.DEFAULTS
local S = Config.S
local Materials = CustomMaterials.Materials
local computePath = Path.computePath
local laneLayout = Lanes.laneLayout
local roadSurface = RoadSurface.roadSurface
local barrierWidths = PieceTemplates.barrierWidths
local TemplateRoad = TemplateRoads.TemplateRoad
local withSettings = RoadData.withSettings
local pathHelper = RoadContext.pathHelper
local Plan2 = PlanGeometry.Plan2

--------------------------------------------------------------------------------
-- Roads joined end to end
--------------------------------------------------------------------------------

-- The joining of roads end to end, as functions of one table (made in a function of its own: the script's main chunk
-- has room for only so many locals): same, sameLook, symmetricLook, linkPath, pathEnd, endFree, endAt, key (linkKey),
-- resolve (resolveLinks), snap (roadSnap), plan (planConnections), takeOver, over.
local Connect: any = (function(): any
	-- Settings that don't change how a built road looks (where its points sit, how they show, a ramp's own).
	local LOOK_FREE = {
		HeightOffset = true, Closed = true, PointMarker = true, PointBarHeight = true, PointBarLength = true, KeepRoadPoints = true, KeptPointsUse = true,
		TemplateUnionParts = true, GeneratedMeshCollision = true,
		RampLanes = true, TaperLength = true, RampLaneLength = true, TurnLeft = true, TurnRight = true, TurnArrows = true,
		TurnLength = true, TurnStyle = true, TurnBikeDesign = true, TurnSlip = true, TurnSlipRadius = true, TurnNoRed = true, RoundaboutRadius = true, RingWidth = true,
		RingLanes = true, RingSides = true,
		IslandStyle = true, IslandHeight = true, IslandCurbWidth = true, IslandMaterial = true, IslandColor = true,
		ApronWidth = true, ApronMaterial = true, ApronColor = true, YieldLines = true, CrosswalkSetback = true, EntryArrows = true,
		EntryArrowStyle = true, EntryArrowDot = true,
	}
	-- Settings that shape only a road's bridge (see Bridges): they change its look only where it has one.
	local BRIDGE_ONLY: { [string]: boolean } =
		{ BridgeClearance = true, OverheadClearance = true, BridgesAs = true, CablesAs = true }
	for _, k in Config.BRIDGE_KEYS do
		BRIDGE_ONLY[k] = true
	end
	-- Settings that shape only a road's tunnels (see Tunnels): they change its look only where it has one.
	local TUNNEL_ONLY: { [string]: boolean } = {
		TunnelDetect = true, TunnelMinCover = true, TunnelMinLength = true, ClearTerrain = true, TunnelParts = true,
		TunnelClearance = true, TunnelsAs = true,
	}
	for _, k in Config.TUNNEL_KEYS do
		TUNNEL_ONLY[k] = true
	end
	BRIDGE_ONLY[Config.OWN_KEYS.Bridge], TUNNEL_ONLY[Config.OWN_KEYS.Tunnel] = true, true
	-- Which model of yours each is built from: the same where they say (see Templates; one that doesn't: whichever is in use).
	local OWN: { [string]: boolean } = {}
	for _, k in Config.OWN_KEYS do
		OWN[k] = true
	end
	local function sameOwn(x: any, y: any): boolean
		return x == y or (x or "") == "" or (y or "") == ""
	end
	for _, r in Config.TUNNEL_ROLES do
		TUNNEL_ONLY[r.key] = true
	end
	-- Settings that shape only banked curves (see Banking): they change a road's look only with Banked Curves on.
	local BANK_ONLY: { [string]: boolean } = {}
	for _, k in Config.BANK_KEYS do
		BANK_ONLY[k] = k ~= "BankedCurves"
	end

	-- Settings of the ground under a road (see Ground): they change nothing where it's left as it is.
	local GROUND_ONLY: { [string]: boolean } = {}
	for _, k in Config.GROUND.KEYS do
		GROUND_ONLY[k] = true
	end
	-- Settings of the manhole covers and storm drains a road has all along it, and of raised crosswalks (see Street): they change its
	-- look only where it has them ({ [setting] = the one that turns them on }).
	local STREET_ONLY: { [string]: string } = {}
	for _, k in Config.STREET.ROAD_KEYS do
		local on = if string.match(k, "^Manhole") then "Manholes" else "StormDrains"
		STREET_ONLY[k] = if k ~= on then on else nil
	end
	for _, k in { "RaisedRamp", "RaisedLook", "RaisedMaterial", "RaisedColor" } do
		STREET_ONLY[k] = "RaisedCrosswalks"
	end

	-- Whether two stored setting values are the same (colours as lists).
	local function same(x: any, y: any): boolean
		if type(x) == "table" and type(y) == "table" then
			for i = 1, math.max(#x, #y) do
				if x[i] ~= y[i] then
					return false
				end
			end
			return true
		end
		return x == y or (type(x) == "number" and type(y) == "number" and math.abs(x - y) < 1e-9)
	end

	-- What a template road's look depends on: its template and how its path is laid (and where it meets roads); the
	-- rest of the settings shape only Generated roads.
	local TEMPLATE_LOOK = {
		"Style", "Template", "TemplateAxis", "Smooth", "CurveTolerance", "SlopeTolerance", "SmoothAngle", "Simplify",
		"SimplifyAngle", "AutoIntersections", "JoinDistance", "CornerRadius", "CornerSegments", "LevelStep", "LevelGap",
		"SmoothStep", "MaxStrips", "FlatGrade", "FoldGap", "JointHole", "Straighten", "MinJoinAngle", "CurbCap", "MarkingsCollide",
	}

	-- Whether roads built with settings a and b (stored settings: missing ones are the defaults) look the same.
	local function sameLook(a: any, b: any): boolean
		if a.Style == "Model Template" or b.Style == "Model Template" then
			for _, k in TEMPLATE_LOOK do
				local x, y = a[k], b[k]
				if x == nil then
					x = DEFAULTS[k]
				end
				if y == nil then
					y = DEFAULTS[k]
				end
				if not same(x, y) then
					return false
				end
			end
			-- (built with the custom template: one of the same name, see TemplateRoad.named)
			return a.Template ~= "Custom"
				or (a.TemplateName ~= nil and a.TemplateName == b.TemplateName and sameOwn(a.OwnTemplate, b.OwnTemplate))
		end
		-- (two-way roads have no left edge line of a one-way road's)
		local twoWay = a.TwoWay ~= false and b.TwoWay ~= false
		-- (a bridge's settings change nothing on a road with none: see Bridges; nor a tunnel's, see Tunnels)
		local bridged = a.AutoBridges == true or a.BridgeWhole == true or b.AutoBridges == true or b.BridgeWhole == true
		local tunneled = a.AutoTunnels == true or a.TunnelWhole == true or b.AutoTunnels == true or b.TunnelWhole == true
		local banked = a.BankedCurves == true or b.BankedCurves == true
		local grounded = Config.GROUND.asked(a) or Config.GROUND.asked(b)
		for k, default in DEFAULTS do
			if not LOOK_FREE[k] and not (twoWay and k == "OneWayLeftEdge") and (bridged or not BRIDGE_ONLY[k])
				and (tunneled or not TUNNEL_ONLY[k]) and (banked or not BANK_ONLY[k]) and (grounded or not GROUND_ONLY[k])
				and not (STREET_ONLY[k] and a[STREET_ONLY[k]] ~= true and b[STREET_ONLY[k]] ~= true)
			then
				local x, y = a[k], b[k]
				if x == nil then
					x = default
				end
				if y == nil then
					y = default
				end
				-- (a kind of piece merged into unions or made into a mesh looks as it did in Parts: only MeshParts differ, see
				-- RoadAs)
				if not same(x, y) and not (Materials.KINDS[k] and x ~= "MeshPart" and y ~= "MeshPart")
					and not (OWN[k] and sameOwn(x, y))
				then
					return false
				end
			end
		end
		return true
	end

	-- Whether a road with settings s looks the same run either way (nothing only on one side, two-way; a template road's
	-- template mirrored across its middle).
	local function symmetricLook(s: any): boolean
		local function get(k: string): any
			local v = s[k]
			if v == nil then
				return DEFAULTS[k]
			end
			return v
		end
		if get("Style") == "Model Template" then
			local ok, tpl = pcall(withSettings, s, TemplateRoad.analyze)
			return ok and tpl.profile ~= nil and tpl.profile.symmetric
		end
		-- (a tunnel with walkways on one side only, or a gallery open on one side, isn't the same run the other way)
		local tunneled = get("AutoTunnels") == true or get("TunnelWhole") == true
		local lopsided = tunneled and ((get("TunnelWalkways") == "Raised Walkways" and get("WalkwaySides") ~= "Both")
			or (get("TunnelType") == "Gallery" and get("GalleryOpenSide") ~= "Auto"))
		return get("TwoWay") == true and get("LeftSidewalk") == get("RightSidewalk") and get("LeftBarrier") == get("RightBarrier")
			and get("LeftShoulder") == get("RightShoulder") and get("LeftBikeLane") == get("RightBikeLane")
			and (get("LeftBikeLane") ~= true or get("LeftBikeDirection") == get("RightBikeDirection"))
			and get("LeftParking") == get("RightParking") and get("LeftTransitLane") == get("RightTransitLane")
			and get("LeftHOVLane") == get("RightHOVLane") and not lopsided
			and (get("StormDrains") ~= true or get("DrainSides") == "Both Sides")
			and (get("Manholes") ~= true or not string.match(get("ManholePlace"), "Lanes$") or get("ManholePlace") == "Alternate Lanes")
	end

	-- Whether a road with settings `look` can carry on from (or into) the end of road rec: a Generated road always (taken
	-- in where they look the same, else joined end to end), a template road only from one built with the same template
	-- and path settings (taken in: one road), never one of the other style.
	local function joinable(rec: any, look: any): boolean
		local a, b = rec.settings.Style or DEFAULTS.Style, look.Style or DEFAULTS.Style
		if a == "Generated" and b == "Generated" then
			return true
		end
		return a == "Model Template" and b == "Model Template" and sameLook(rec.settings, look)
	end

	-- Two-way road rec's halves: where the middle of its lanes lies (studs right of its centerline) and its width. A
	-- one-way road can carry on from either half of an end (or into it): from there to the edge on that side.
	local function halves(rec: any): (number, number)
		return withSettings(rec.settings, function(): (number, number)
			return laneLayout(barrierWidths()).center, S.Width
		end)
	end
	-- (half `side` (1 = right, -1 = left) of a road whose lanes' middle is c, W wide: its middle, studs right of the
	-- centerline, and its width)
	local function halfSpan(c: number, W: number, side: number): (number, number)
		return (c + side * W / 2) / 2, W / 2 - side * c
	end

	-- Road rec's centerline as built (its stored settings in force, its lead and raise from resolveLinks), its pieces laid
	-- out (see roadSurface); nil unless it is a Generated road or a template road (as its template is swept along it:
	-- pd.halfW its deck's half width, pd.outer how far its parts reach). Only open ones (not pd.closed) join end to end; a
	-- point can snap onto the side of any.
	local function linkPath(rec: any): any
		if rec.ramp or #rec.points < 2 then
			return nil
		end
		return withSettings(rec.settings, function(): any
			if S.Style == "Model Template" then
				local ok, tpl = pcall(TemplateRoad.analyze)
				if not (ok and tpl.profile) then
					return nil
				end
				local okPath, pd = pcall(computePath, rec.points, tpl.reach, tpl.halfWidth, tpl.halfWidth, TemplateRoad.lead(rec))
				if not okPath then
					return nil
				end
				pd.halfW, pd.outer = tpl.profile.halfW, tpl.halfWidth
				return pd
			elseif S.Style ~= "Generated" then
				return nil
			end
			local halfW = S.Width / 2
			local ok, pd = pcall(computePath, rec.points, halfW * math.tan(math.rad(S.MiterLimit) / 2), halfW, nil, rec.lead)
			if not ok then
				return nil
			end
			roadSurface(pd, halfW)
			return pd
		end)
	end
	-- (an open road's)
	local function openPath(rec: any): any
		local pd = linkPath(rec)
		return if pd and not pd.closed then pd else nil
	end

	-- End `at` ("start" / "finish") of centerline pd: the point on it there, the way out of the road there (unit), and
	-- how far the end piece is raised over it.
	local function pathEnd(pd: any, at: string): (any, any, number)
		local segs = pd.segs
		if at == "start" then
			return pd.path[1], -segs[1].d, segs[1].raise or 0
		end
		return pd.path[#pd.path], segs[#segs].d, segs[#segs].raise or 0
	end

	-- Whether end `at` of road id (among the stored roads recs) is free for a new road to carry on from: an end of a
	-- Generated road (or a template road's) no road carries on from yet, that doesn't carry on from one itself. With half
	-- (1 = right, -1 = left): that half of a two-way Generated road's end, for a one-way road (see halves), free unless one
	-- carries on from it or a road from the whole end. but: the id of a road that doesn't count as carrying on from it.
	local function endFree(recs: any, id: string, at: string, half: number?, but: string?): boolean
		local rec = recs[id]
		if not rec or rec.ramp or (rec.links and rec.links[at]) or (half and rec.settings.TwoWay == false) then
			return false
		end
		local style = rec.settings.Style
		if style ~= nil and style ~= "Generated" and (style ~= "Model Template" or half) then
			return false
		end
		for otherId, other in recs do
			if otherId ~= id and otherId ~= but and other.links then
				for _, e in { "start", "finish" } do
					local link = other.links[e]
					if type(link) == "table" and link.id == id and link.at == at
						and (half == nil or link.half == nil or link.half == half)
					then
						return false
					end
				end
			end
		end
		return true
	end

	-- Where a road point at q, placed on end `at` of road id (among the stored roads recs, see resolveLinks) or on its
	-- half `half` (see halves), lies: on that end's surface (the middle of that half; and the road's way there, in plan)
	-- while q is still on or beside it and it's free to carry on from (look: for a road with those settings, see
	-- joinable; but: the id of the road the point has made already, which may be the one carrying on from there); else nil
	-- (dragged away, or the end is gone or taken: an ordinary point).
	local function endAt(recs: any, id: any, at: any, q: any, half: number?, look: any?, but: string?): (any, any)
		local rec = recs[id]
		if not rec or not (at == "start" or at == "finish") or not endFree(recs, id, at, half, but)
			or (look and not joinable(rec, look))
		then
			return nil, nil
		end
		local pd = openPath(rec)
		if not pd then
			return nil, nil
		end
		local e, _, raise = pathEnd(pd, at)
		local sg = if at == "start" then pd.segs[1] else pd.segs[#pd.segs]
		local point = e + sg.u * raise
		if half then
			local c, W = halves(rec)
			point += Vector3.new(sg.r.X, 0, sg.r.Z).Unit * (halfSpan(c, W, half))
		end
		local W = if pd.halfW then 2 * pd.halfW else tonumber(rec.settings.Width) or DEFAULTS.Width
		if Vector3.new(q.X - point.X, 0, q.Z - point.Z).Magnitude > W / 2 + 2 or math.abs(q.Y - point.Y) >= 3 then
			return nil, nil
		end
		local flat = Vector3.new(sg.d.X, 0, sg.d.Z)
		return point, if flat.Magnitude > 1e-6 then flat.Unit else nil
	end

	-- Everything resolveLinks gave road rec that shapes its centerline, as a string (to tell when a layout kept is stale).
	local function linkKey(rec: any): string
		local lead = rec.lead or {}
		local beyond = lead.beyond or {}
		local rise = lead.rise or {}
		local straight = lead.straight or {}
		return table.concat({
			if lead.part then "part" else "", tostring(lead.start), tostring(lead.finish), tostring(beyond.start), tostring(beyond.finish), tostring(rise.start),
			tostring(rise.finish), tostring(rec.points[1]), tostring(rec.points[#rec.points]), tostring(straight.start),
			tostring(straight.finish),
		}, "|")
	end

	-- What road rec, part of one that was split in two (rec.part: see RoadSplit), is laid by (see computePath's lead.part): nil where it's
	-- no such part, or its points have been moved, added to or taken from since.
	local function partOf(rec: any): any
		local part = rec.part
		if type(part) ~= "table" or #rec.points ~= part.count + 2 then
			return nil
		end
		local round = #part.of > 3 and (part.of[1] - part.of[#part.of]).Magnitude <= 0.05
		for k = 1, part.count do
			local i = part.first + k - 1
			local p = part.of[if round then (i - 1) % (#part.of - 1) + 1 else i]
			if not p or (rec.points[k + 1] - p).Magnitude > 0.05 then
				return nil
			end
		end
		return part
	end

	-- Puts the roads joined end to end among the stored roads recs in place. A road whose end carries on from another's
	-- (rec.links[start / finish] = { id, at = that road's end }) gets its waypoint there moved onto that end (rec.points),
	-- leaves (arrives) the way that road runs there (rec.lead, see computePath) and meets its surface there: its path is
	-- raised or lowered at that end by what its end piece lacks, easing off along it (rec.lead.rise), so nothing builds up
	-- along a chain of roads. The road carried on from runs its heights on into the next waypoint (rec.lead.beyond), as
	-- if the two were one road. Both ends are marked joined (rec.linked[end] = the other road's id), so everything along
	-- the roads runs right to them. Links to a road that's gone or isn't a Generated road, or to an end another road
	-- already carries on from, are dropped (first come by id); and one between two that lie well apart since either was moved by
	-- hand. A one-way road can carry on from either half of a
	-- two-way road's end instead (link.half = 1, its right, or -1, its left: see halves), from the middle of that half,
	-- two of them from one end (rec.halves[end][half] = the one-way road's id).
	local function resolveLinks(recs: any)
		local ids = {}
		for id, rec in recs do
			table.insert(ids, id)
			rec.lead, rec.linked, rec.halves = nil, nil, nil
		end
		table.sort(ids)
		local function generated(rec: any): boolean
			local style = rec.settings.Style
			return (style == nil or style == "Generated") and not rec.ramp
		end
		-- (a Generated road that isn't a loop: see computePath)
		local function open(rec: any): boolean
			if not generated(rec) then
				return false
			end
			local pts = {}
			for _, p in rec.points do
				if #pts == 0 or (p - pts[#pts]).Magnitude > 0.05 then
					table.insert(pts, p)
				end
			end
			local closed = rec.settings.Closed
			if closed == nil then
				closed = DEFAULTS.Closed
			end
			closed = closed == true or (#pts > 3 and (pts[1] - pts[#pts]).Magnitude <= 0.05)
			return #pts >= 2 and not (closed and #pts >= 3)
		end
		-- which links hold (won[id][end] = the other road and its end): ends taken first come, the roads carried on from
		-- settled before those carrying on from them, by id
		local won, taken = {}, {}
		-- (whether end `mine` of rec still lies by end `at` of the other: over three road widths from it, one of them moved there by
		-- hand since it was built, they're roads of their own; parted: both know, for both to be built again so)
		local function by(rec: any, mine: string, other: any, at: string): boolean
			if not (rec.moved or other.moved) then
				return true
			end
			local wide = math.max(tonumber(rec.settings.Width) or DEFAULTS.Width, tonumber(other.settings.Width) or DEFAULTS.Width)
			local p, q = rec.points[if mine == "start" then 1 else #rec.points], other.points[if at == "start" then 1 else #other.points]
			if (p - q).Magnitude <= 3 * wide then
				return true
			end
			rec.parted, other.parted = rec.parted or {}, other.parted or {}
			rec.parted[other.id], other.parted[rec.id] = true, true
			return false
		end
		do
			local done, active = {}, {}
			local function claim(rec: any)
				if done[rec.id] or active[rec.id] then
					return
				end
				active[rec.id] = true
				for _, mine in { "start", "finish" } do
					local link = rec.links and rec.links[mine]
					local other = type(link) == "table" and recs[link.id] or nil
					local at = type(link) == "table" and link.at or nil
					if other and other ~= rec and generated(rec) and (at == "start" or at == "finish") and by(rec, mine, other, at) then
						claim(other)
						local half = if link.half == 1 or link.half == -1 then link.half else nil
						local key = other.id .. "|" .. at
						local free = not taken[key] and not (won[other.id] and won[other.id][at]) and open(other)
						if half then
							free = free and not taken[key .. half] and other.settings.TwoWay ~= false and rec.settings.TwoWay == false
						else
							free = free and not taken[key .. "1"] and not taken[key .. "-1"]
						end
						if free then
							taken[if half then key .. half else key] = rec.id
							won[rec.id] = won[rec.id] or {}
							won[rec.id][mine] = { other = other, at = at, half = half }
						end
					end
				end
				active[rec.id] = nil
				done[rec.id] = true
			end
			for _, id in ids do
				claim(recs[id])
			end
		end
		-- the road carried on from runs its heights into the next waypoint of the road carrying on (lifted as built; of
		-- those carrying on its halves, half way between theirs)
		local onward = {}
		for _, id in ids do
			local rec = recs[id]
			for mine, w in won[id] or {} do
				local pts = rec.points
				local from, step = if mine == "start" then 1 else #pts, if mine == "start" then 1 else -1
				local nextPoint = pts[from + step]
				for k = from + step, if mine == "start" then #pts else 1, step do
					nextPoint = pts[k]
					if (pts[k] - pts[from]).Magnitude > 0.05 then
						break
					end
				end
				local ho = tonumber(rec.settings.HeightOffset) or DEFAULTS.HeightOffset
				local key = w.other.id .. "|" .. w.at
				local o = onward[key] or { other = w.other, at = w.at, sum = Vector3.zero, count = 0 }
				o.sum += nextPoint + Vector3.new(0, ho, 0)
				o.count += 1
				onward[key] = o
			end
		end
		for _, o in onward do
			o.other.lead = o.other.lead or {}
			o.other.lead.beyond = o.other.lead.beyond or {}
			o.other.lead.beyond[o.at] = o.sum / o.count
		end
		local done, active = {}, {}
		local function resolve(rec: any)
			if done[rec.id] or active[rec.id] then
				return
			end
			active[rec.id] = true
			local targets = {}
			for _, mine in { "start", "finish" } do
				local w = won[rec.id] and won[rec.id][mine]
				local pd = nil
				if w then
					resolve(w.other)
					pd = openPath(w.other)
				end
				if pd then
					local other, at = w.other, w.at
					local p, out, raise = pathEnd(pd, at)
					-- (as wide as the road it carries on from there: as the half it carries on, from its middle)
					local wide = tonumber(other.settings.Width) or DEFAULTS.Width
					if w.half then
						local sg = if at == "start" then pd.segs[1] else pd.segs[#pd.segs]
						local c, W = halves(other)
						local mid, span = halfSpan(c, W, w.half)
						p += Vector3.new(sg.r.X, 0, sg.r.Z).Unit * mid
						wide = span
					end
					local ho = tonumber(rec.settings.HeightOffset) or DEFAULTS.HeightOffset
					local points = table.clone(rec.points)
					points[if mine == "start" then 1 else #points] = p - Vector3.new(0, ho, 0)
					rec.points = points
					rec.lead = rec.lead or {}
					rec.lead[mine] = if mine == "start" then out else -out
					targets[mine] = raise
					-- narrower than the road it carries on from: its end runs straight as far as it widens to meet it (with
					-- room for the bend after), see buildGenerated
					local function width(r: any): number
						return tonumber(r.settings.Width) or DEFAULTS.Width
					end
					local taper = tonumber(rec.settings.MergeTaper) or DEFAULTS.MergeTaper
					local marks = other.settings.MarkingStyle
					if wide > width(rec) + 0.1 and taper > 0 and (marks == nil or marks == "Parts") then
						rec.lead.straight = rec.lead.straight or {}
						rec.lead.straight[mine] = taper * (wide - width(rec)) / 2 + 3
					end
					rec.linked = rec.linked or {}
					rec.linked[mine] = other.id
					other.linked = other.linked or {}
					if w.half then
						other.halves = other.halves or {}
						other.halves[at] = other.halves[at] or {}
						other.halves[at][w.half] = rec.id
						other.linked[at] = other.linked[at] or rec.id
					else
						other.linked[at] = rec.id
					end
				elseif rec.links and rec.links[mine] ~= nil then
					local links = table.clone(rec.links)
					links[mine] = nil
					rec.links = if next(links) then links else nil
				end
			end
			rec.part = partOf(rec)
			if rec.part then
				rec.lead = rec.lead or {}
				rec.lead.part = rec.part
			end
			-- each joined end on the other road's surface: the path raised or lowered there by what its end piece lacks (one
			-- end joined: the whole road alike, its grades unchanged), measured again with that (a slope can change how its
			-- pieces are laid)
			if next(targets) then
				local rise, best, miss = { start = 0, finish = 0 }, nil, math.huge
				for _ = 1, 4 do
					rec.lead.rise = table.clone(rise)
					local own = openPath(rec)
					if not own then
						break
					end
					local worst = 0
					for e, target in targets do
						local _, _, raise = pathEnd(own, e)
						local off = target - (rise[e] + raise)
						worst = math.max(worst, math.abs(off))
						rise[e] += off
					end
					if worst < miss then
						best, miss = rec.lead.rise, worst
					end
					if miss <= 1e-6 then
						break
					end
					if not (targets.start and targets.finish) then
						local e = if targets.start then "start" else "finish"
						rise.start, rise.finish = rise[e], rise[e]
					end
				end
				rec.lead.rise = best
			end
			active[rec.id] = nil
			done[rec.id] = true
		end
		for _, id in ids do
			resolve(recs[id])
		end
	end

	-- Where a road point placed at q (a click in the viewport) lands on a stored road (recs), if on one: on an open end
	-- free to carry on from (within its half-width of the end, or just past it) { id, at = "start" / "finish", point (the
	-- end, on its surface), heading (the road's way there, in plan) }; else along one, on its surface (where the new road
	-- meets it at a junction) { id, point (on its centerline there), heading }. pathOf(rec) = its centerline (linkPath).
	-- oneWay: the road placed is one-way: on a two-way road's end, onto the middle of the half clicked on, if free
	-- (half = 1, its right, or -1, its left: see halves). look (optional): the settings of the road placed, which carries
	-- on only from an end it can (see joinable).
	local function roadSnap(q: any, recs: any, pathOf: any, oneWay: boolean?, look: any?): any
		local best: any, bestDist = nil, math.huge
		for id, rec in recs do
			-- (only roads whose waypoints come near enough to be worth laying out; a template road's path, kept, says how far
			-- its parts reach)
			local near = false
			if not rec.ramp then
				local pad = (tonumber(rec.settings.Width) or DEFAULTS.Width) / 2 + 12
				local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
				for _, p in rec.points do
					x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
				end
				near = rec.settings.Style == "Model Template"
					or (q.X >= x0 - pad and q.X <= x1 + pad and q.Z >= z0 - pad and q.Z <= z1 + pad)
			end
			local pd = if near then pathOf(rec) else nil
			if pd then
				-- (a template road's deck, and its parts beyond that)
				local W = if pd.halfW then 2 * pd.halfW else tonumber(rec.settings.Width) or DEFAULTS.Width
				local hp = pathHelper(pd)
				local pr = hp.project(q)
				if pr.seg then
					local p, sg = hp.point(pr.s)
					local up = q.Y - p.Y
					-- (across it: on the road, its sidewalk on that side or just beside it; along it: up to 2 studs past an end)
					local across = math.abs(pr.lateral)
					local past = math.sqrt(math.max(pr.dist * pr.dist - across * across, 0))
					local walkKey = if pr.lateral > 0 then "RightSidewalk" else "LeftSidewalk"
					local walk = if pd.outer
						then pd.outer - W / 2
						elseif rec.settings[walkKey] == true then tonumber(rec.settings.SidewalkWidth) or DEFAULTS.SidewalkWidth
						else 0
					-- (up: over where it lies unbanked; as far again as it may stand off that where it's banked, see Banking.most)
					if across <= W / 2 + math.max(walk, 1) and past <= 2 and math.abs(up) < 3 + Banking.most(rec.settings)
						and pr.dist < bestDist
					then
						-- (by an end: onto the nearer one free to carry on from; on a short road that may be either)
						local nearStart = not pd.closed and pr.s <= W / 2 + 1
						local nearFinish = not pd.closed and hp.total - pr.s <= W / 2 + 1
						local half: number?, c: number = nil, 0
						if oneWay and not pd.halfW and rec.settings.TwoWay ~= false and (nearStart or nearFinish) then
							c = halves(rec)
							half = if pr.lateral >= c then 1 else -1
						end
						local at = nil
						for _, e in if pr.s <= hp.total - pr.s then { "start", "finish" } else { "finish", "start" } do
							if at == nil and (if e == "start" then nearStart else nearFinish) and endFree(recs, id, e, half)
								and (not look or joinable(rec, look))
							then
								at = e
							end
						end
						local flat = Vector3.new(sg.d.X, 0, sg.d.Z)
						local heading = if flat.Magnitude > 1e-6 then flat.Unit else Vector3.zAxis
						if at then
							local e, _, raise = pathEnd(pd, at)
							local endSeg = if at == "start" then pd.segs[1] else pd.segs[#pd.segs]
							local point = e + endSeg.u * raise
							if half then
								point += Vector3.new(endSeg.r.X, 0, endSeg.r.Z).Unit * (halfSpan(c, W, half))
							end
							best, bestDist = { id = id, at = at, half = half, point = point, heading = heading }, pr.dist
						elseif not (nearStart or nearFinish) and pr.dist <= W / 2 + walk then
							best, bestDist = { id = id, point = p + sg.u * (sg.raise or 0), heading = heading }, pr.dist
						end
					end
				end
			end
		end
		return best
	end

	-- Settings for a road joined (links) to halves of two-way roads among recs (see resolveLinks): no wider than the
	-- narrowest of those halves, and no sidewalk on its side toward such a road's middle (where the other half carries
	-- on beside it): a copy, changed, where it differs. (Its traffic keeps to the side its settings' Drive On says.)
	local function fitHalves(settings: any, links: any, recs: any): any
		if settings.TwoWay ~= false then
			-- (only a one-way road carries a half on: see resolveLinks)
			return settings
		end
		local hand = Mirror.hand(settings)
		local W = tonumber(settings.Width) or DEFAULTS.Width
		local most, walks = W, {}
		for mine, link in links or {} do
			local other = type(link) == "table" and (link.half == 1 or link.half == -1) and recs[link.id]
			if other then
				local c, full = halves(other)
				local _, span = halfSpan(c, full, link.half)
				most = math.min(most, span)
				-- (running the way that half's lanes do, the road's middle is on its left: on its right where traffic
				-- keeps left)
				local along = ((link.half == hand) == (link.at == "finish")) == (mine == "start")
				walks[if along == (hand == 1) then "LeftSidewalk" else "RightSidewalk"] = true
			end
		end
		local changed = most < W - 0.05
		for key in walks do
			changed = changed or settings[key] == true
		end
		if changed then
			settings = table.clone(settings)
			if most < W - 0.05 then
				settings.Width = most
			end
			for key in walks do
				settings[key] = false
			end
		end
		return settings
	end

	-- turn lanes `turns` keyed to the junctions of road X (see Plan2.junctionSlots) taken in by another: those with road
	-- `with` (or, given no `with`, all) keyed apart from any of that road's own, found again where they lay
	local function rekey(turns: any, X: any, with: string?, into: string?): any
		if type(turns) ~= "table" then
			return turns
		end
		local out: any = {}
		for key, raw in turns do
			local o, rest = string.match(tostring(key), "^(.*)#(.*)$")
			if o and (with == nil or o == with) then
				out[(into or o) .. "#" .. X.id .. "." .. rest] = raw
			else
				out[key] = raw
			end
		end
		return out
	end

	-- What a road with a of its own for traffic (see Traffic) has once one with b is part of it: its own, or else, where it has no name,
	-- speed or such itself, that one's; and nodes and walking paths, where only some roads have them, if either has.
	local function bothTraffic(a: any, b: any): any
		if type(a) ~= "table" or type(b) ~= "table" then
			return a or b
		end
		local own = false
		for _, k in { "name", "speed", "off", "busy", "allow", "closed" } do
			own = own or a[k] ~= nil
		end
		local out = table.clone(if own then a else b)
		out.here, out.walk = a.here or b.here, a.walk or b.walk
		return out
	end

	local OTHER_END = { start = "finish", finish = "start" }
	-- (a table's `at`, a place kept with a road, as a point; nil where it's none)
	local function placeOf(kept: any): any
		local at = if type(kept) == "table" then kept.at else nil
		return if type(at) == "table" and type(at[1]) == "number" and type(at[3]) == "number"
			then Vector3.new(at[1], tonumber(at[2]) or 0, at[3])
			else nil
	end

	-- Road X goes, `into` (a record, id at the least) taking its place: what X keeps that `into` has none of (turn lanes at a way
	-- in, what its ends join, a crossing's own settings, driveways, what's placed along it) goes with it, and what's joined to X among recs - ramps, roads or tracks
	-- on its ends, turn lanes at their junctions with it - is joined to `into`. ends[e]: which of into's ends X's end e is now
	-- (nil: neither, what's joined there is let go of).
	local function handOver(X: any, into: any, recs: any, ends: any)
		for _, r in recs do
			if r == X or r == into then
				continue
			end
			if r.ramp then
				for _, which in { "start", "finish" } do
					if r.ramp[which] == X.id then
						r.ramp = table.clone(r.ramp)
						r.ramp[which] = into.id
					end
				end
			end
			for _, e in (if r.links then { "start", "finish" } else {}) do
				local link = r.links[e]
				if type(link) == "table" and link.id == X.id then
					r.links = table.clone(r.links)
					link = table.clone(link)
					link.id = into.id
					if link.at == "start" or link.at == "finish" then
						local at = ends[link.at]
						-- (on half of a two-way road's end, turned round: the other half)
						link.half = if link.half and at ~= link.at then -link.half else link.half
						link.at = at
					end
					r.links[e] = if link.at then link else nil
				end
			end
			if X.id ~= into.id then
				r.turns = rekey(r.turns, X, X.id, into.id)
			end
		end
		if type(X.links) == "table" then
			local links = table.clone(into.links or {})
			for e, link in X.links do
				local at = ends[e]
				if at and links[at] == nil and not (type(link) == "table" and link.id == into.id) then
					links[at] = link
				end
			end
			into.links = if next(links) then links else nil
		end
		if X.id == into.id then
			return
		end
		-- (whether one of `list` was kept for the same place, heading the same way)
		local function kept(list: any, one: any): boolean
			local p = placeOf(one)
			for _, mine in if p then list else {} do
				local q = placeOf(mine)
				if q and (q - p).Magnitude < 10 then
					local a, b = mine.way, one.way
					if not (type(a) == "table" and type(b) == "table") or (tonumber(a[1]) or 0) * (tonumber(b[1]) or 0)
						+ (tonumber(a[2]) or 0) * (tonumber(b[2]) or 0) > 0.7
					then
						return true
					end
				end
			end
			return false
		end
		if type(X.turns) == "table" and next(X.turns) then
			local turns = table.clone(into.turns or {})
			for key, raw in rekey(X.turns, X) do
				if string.match(tostring(key), "^(.*)#") ~= into.id and not kept(turns, raw) then
					turns[key] = raw
				end
			end
			into.turns = turns
		end
		if type(X.crossings) == "table" and #X.crossings > 0 then
			local crossings = table.clone(into.crossings or {})
			for _, own in X.crossings do
				if not kept(crossings, own) then
					table.insert(crossings, own)
				end
			end
			into.crossings = crossings
		end
		into.driveways = Driveways.both(into.driveways, X.driveways)
		into.street = Street.both(into.street, X.street)
		into.traffic = bothTraffic(into.traffic, X.traffic)
	end

	-- Which end of road `into` each end of road X lies on (within a stud), for handOver.
	local function endsOn(X: any, into: any): any
		local ends = {}
		for e, i in { start = 1, finish = #X.points } do
			for at, j in { start = 1, finish = #into.points } do
				if (X.points[i] - into.points[j]).Magnitude < 1 then
					ends[e] = at
				end
			end
		end
		return ends
	end

	-- How high over its points the top of a Model Template road's deck is, built with settings `set` now; nil where that can't be
	-- told (its template's gone), or it's no such road.
	local function deckOf(set: any): number?
		if set.Style ~= "Model Template" then
			return nil
		end
		local ok, tpl = pcall(withSettings, set, TemplateRoad.analyze)
		return if ok and tpl and tpl.profile then tonumber(tpl.profile.top) or 0 else nil
	end

	-- How high over its points a road with settings `set` lies (its surface, a template road's deck: as high as that was built,
	-- where that's kept with it); nil: that can't be told.
	local function lift(set: any, deck: number?): number?
		local up = tonumber(set.HeightOffset) or DEFAULTS.HeightOffset
		if set.Style == "Model Template" then
			local top = deck or deckOf(set)
			return if top then up + top else nil
		end
		return up
	end

	-- Built again in the same place: the road among recs (stored roads, or tracks) that a new one through `points`, for settings
	-- `wanted`, is over again (nil: none), and any others stacked there. That's one through the very same points (to within half a
	-- stud, which a point snapped onto something moves; in order, the other way round, or, both loops, from another of them on),
	-- their surfaces on one level, under 4 studs apart, or what Separate Levels Beyond says where that's less (further, one passes
	-- over the other); a ramp's (ramp) only by another ramp. With
	-- some there on levels of their own, the new one between them, only those right at its own level are. The new
	-- one takes its place, keeping its id and all it keeps: of several, one that has turn lanes or is joined to others, and what
	-- the rest have besides (see handOver). Those go from recs.
	local function takeOver(points: { any }, wanted: any, recs: any, ramp: boolean?): (any, { any })
		-- (a loop's, its first point put in again as its last: once)
		local function round(list: { any }, set: any): { any }
			if set.Closed == true and #list > 3 and (list[1] - list[#list]).Magnitude < 0.5 then
				list = table.clone(list)
				table.remove(list)
			end
			return list
		end
		points = round(points, wanted)
		local n = #points
		local gap = math.clamp(tonumber(wanted.LevelGap) or DEFAULTS.LevelGap, 0.5, 4)
		local up: number? = nil
		local found: { any } = {}
		-- (whether points and mine, k on along it from the first, are the same: the least and the most mine lie under points; nil:
		-- they aren't)
		local function under(mine: { any }, back: boolean, k: number): (number?, number?)
			local lo, hi = math.huge, -math.huge
			for i, p in points do
				local j = if back then n + 1 - i else i
				local d = p - mine[(j - 1 + k) % n + 1]
				if math.abs(d.Y) > 0.5 or Vector3.new(d.X, 0, d.Z).Magnitude > 0.5 then
					return nil, nil
				end
				lo, hi = math.min(lo, d.Y), math.max(hi, d.Y)
			end
			return lo, hi
		end
		for _, rec in recs do
			local theirs = round(rec.points, rec.settings)
			if #theirs ~= n or (rec.ramp ~= nil) ~= (ramp == true) or rec.roundabout then
				continue
			end
			local loops = wanted.Closed == true and rec.settings.Closed == true and n > 2
			local lo: number?, hi: number?, back = nil, nil, false
			for k = 0, if loops then n - 1 else 0 do
				for _, turned in { false, true } do
					if not lo then
						lo, hi = under(theirs, turned, k)
						back = lo ~= nil and turned
					end
				end
			end
			local own = if lo then lift(rec.settings, rec.deck) else nil
			if own then
				up = up or lift(wanted) or tonumber(wanted.HeightOffset) or DEFAULTS.HeightOffset
				-- (how far its surface lies under the new one's, the least and the most)
				local low, high = lo :: number + up :: number - own, hi :: number + up :: number - own
				if math.max(math.abs(low), math.abs(high)) < gap then
					table.insert(found, { rec = rec, back = back, low = low, high = high })
				end
			end
		end
		-- (some on levels of their own: that far or more from one to another of them)
		local low, high = math.huge, -math.huge
		for _, f in found do
			low, high = math.min(low, f.low), math.max(high, f.high)
		end
		if high - low >= gap then
			for i = #found, 1, -1 do
				if math.max(math.abs(found[i].low), math.abs(found[i].high)) > 0.5 then
					table.remove(found, i)
				end
			end
		end
		if #found == 0 then
			return nil, {}
		end
		table.sort(found, function(a: any, b: any): boolean
			local x = (if a.rec.turns then 2 else 0) + (if a.rec.links then 1 else 0)
			local y = (if b.rec.turns then 2 else 0) + (if b.rec.links then 1 else 0)
			if x ~= y then
				return x > y
			end
			return a.rec.id < b.rec.id
		end)
		local kept = found[1].rec
		local into: any = {
			id = kept.id, model = kept.model, turns = kept.turns, crossings = kept.crossings, driveways = kept.driveways,
			street = kept.street, traffic = kept.traffic, part = kept.part, pivot = kept.pivot,
		}
		local others = {}
		for k, f in found do
			-- (run the other way now, what was at its start is at its end)
			handOver(f.rec, into, recs, if f.back then OTHER_END else { start = "start", finish = "finish" })
			if k > 1 then
				table.insert(others, f.rec)
				recs[f.rec.id] = nil
			end
		end
		CulDeSac.settle(into, points, wanted)
		return into, others
	end

	-- How much of road rec lies right on top of another of the stored roads recs, running the same way within 15 degrees, not
	-- one it's joined to end to end: the most any one of them has of it over it, in studs. ctxOf(id): their contexts (see
	-- roadContext; asked for only of those near it).
	local function over(rec: any, recs: any, ctxOf: any): number
		local function box(r: any): (number, number, number, number)
			local pad = (tonumber(r.settings.Width) or DEFAULTS.Width) / 2 + 30
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for _, p in r.points do
				x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
			end
			return x0 - pad, z0 - pad, x1 + pad, z1 + pad
		end
		local STEP = 6
		local x0, z0, x1, z1 = box(rec)
		local linked = rec.linked or {}
		local ctx: any, most = nil, 0
		for id, r in recs do
			if id == rec.id or id == linked.start or id == linked.finish or r.ramp or r.roundabout then
				continue
			end
			local a0, b0, a1, b1 = box(r)
			local o = if a1 >= x0 and x1 >= a0 and b1 >= z0 and z1 >= b0 then ctxOf(id) else nil
			ctx = ctx or (if o then ctxOf(rec.id) else nil)
			if not (o and ctx) then
				continue
			end
			local on = 0
			for s = STEP / 2, ctx.hp.total, STEP do
				local p, sg = ctx.hp.point(s)
				local pr = o.hp.project(p)
				if pr.seg and math.abs(pr.lateral) < (ctx.W + o.W) / 2 - 1 and pr.dist < math.abs(pr.lateral) + 0.5 then
					local q, og = o.hp.point(pr.s)
					local a, b = Vector3.new(sg.d.X, 0, sg.d.Z), Vector3.new(og.d.X, 0, og.d.Z)
					if math.abs(p.Y - q.Y) < 2 and math.abs(a.Unit:Dot(b.Unit)) > 0.966 then
						on += STEP
					end
				end
			end
			most = math.max(most, on)
		end
		return most
	end

	-- What a road is built with that road `was` (its settings) is carried on into, wanted looking the same (see sameLook): wanted's,
	-- but where its points lie to its surface, and that it's no loop.
	local function carriedOn(was: any, wanted: any): any
		local out = table.clone(wanted)
		out.HeightOffset, out.Closed = was.HeightOffset, was.Closed
		return out
	end

	-- Whether a one-way road placed on halves of two-way roads' ends (ends: see planConnections) was placed the other way from how those
	-- halves' lanes run (away from the end where a half's lanes leave the road, toward it where they enter; its traffic keeping to the side
	-- wanted's Drive On says).
	local function placedBack(ends: any, wanted: any): boolean
		local hand = Mirror.hand(wanted)
		local right, wrong = 0, 0
		for e, leaving in { start = true, finish = false } do
			local x = ends[e]
			if x and x.half then
				if ((x.half == hand) == (x.at == "finish")) == leaving then
					right += 1
				else
					wrong += 1
				end
			end
		end
		return wrong > 0 and right == 0
	end

	-- Points and ends (see planConnections) in the order a road for settings `wanted` runs through them: the other way round where it was
	-- placed back (see placedBack), and whether it was.
	local function driven(points: { any }, ends: any, wanted: any): ({ any }, any, boolean)
		if not placedBack(ends, wanted) then
			return points, ends, false
		end
		local out = table.create(#points)
		for i = #points, 1, -1 do
			table.insert(out, points[i])
		end
		return out, { start = ends.finish, finish = ends.start }, true
	end

	-- Whether planConnections builds a road placed on `ends` (each still free to carry on from) to run from its last point to its first:
	-- turned round onto a half's lanes, or taken in by a road it looks the same as, at the end where that one's points begin (or, arriving
	-- at it, end).
	local function runsBack(ends: any, wanted: any, recs: any): boolean
		local back = placedBack(ends, wanted)
		local first, last = ends.start, ends.finish
		if back then
			first, last = last, first
		end
		if first and sameLook(recs[first.id].settings, wanted) then
			return back ~= (first.at == "start")
		elseif last and sameLook(recs[last.id].settings, wanted) then
			return back ~= (last.at == "finish")
		end
		return back
	end

	-- How a road placed through points (raw waypoints, for settings `wanted`) joins the stored roads recs where its first / last
	-- point was snapped onto a free end of one (ends.start / ends.finish = { id, at }, see roadSnap). The road it starts
	-- from, if it looks the same, takes it in: its waypoints carry on along the new ones (one road: seamless, the fewest
	-- parts); failing that, the road it finishes on does. A road at the other end that looks the same (and would run the
	-- same way, or looks the same either way) is taken in too; any other is joined end to end (rec.links, see
	-- resolveLinks). Roads taken in are removed from recs, their ramps and the roads carrying on from them moved over to
	-- the road that took them in. Returns the record to build ({ id, points, settings, model, links }: newId for a new
	-- road) and the records taken in (their models to remove).
	-- A one-way road placed on half of a two-way road's end (ends.start / .finish.half, see roadSnap) is joined to that
	-- half, running the way its lanes do (turned round if placed the other way: rec.turned) and no wider there (see
	-- fitHalves: rec.narrowed).
	local function planConnections(points: { any }, ends: any, wanted: any, recs: any, newId: string): (any, { any })
		local function road(e: any): any
			local rec = e and recs[e.id]
			if rec and not rec.ramp and #rec.points >= 2 and (e.at == "start" or e.at == "finish")
				and endFree(recs, e.id, e.at, e.half) and joinable(rec, wanted) and openPath(rec) then
				return rec
			end
			return nil
		end
		-- (a template road is only ever taken in: never joined end to end, see joinable)
		local links = (wanted.Style or DEFAULTS.Style) == "Generated"
		local turned
		points, ends, turned = driven(points, ends, wanted)
		local A, C = road(ends.start), road(ends.finish)
		if A and C and A == C and ends.start.at == ends.finish.at and ends.start.half == ends.finish.half then
			C = nil
		end
		-- (the turn lanes of the roads it joins, and of the roads meeting those, saved where they lie now, so they're found
		-- again as the roads change: see Plan2.anchorTurns)
		do
			local joined: any = {}
			for _, X in { A, C } do
				if X then
					joined[X.id] = true
				end
			end
			for rid, r in (if next(joined) then recs else {}) do
				local touched = joined[rid] == true
				for key in (if not touched and type(r.turns) == "table" then r.turns else {}) do
					touched = touched or joined[string.match(tostring(key), "^(.*)#") or ""] == true
				end
				if touched then
					r.turns = Plan2.anchorTurns(r, recs)
				end
			end
		end
		-- raw waypoints for settings `from`, moved for settings `to` (their surfaces stay where they are)
		local function moved(list: { any }, from: any, to: any): { any }
			local dy = (tonumber(from.HeightOffset) or DEFAULTS.HeightOffset) - (tonumber(to.HeightOffset) or DEFAULTS.HeightOffset)
			local out = table.create(#list)
			for i, p in list do
				out[i] = p + Vector3.new(0, dy, 0)
			end
			return out
		end
		local function reversed(list: { any }): { any }
			local out = table.create(#list)
			for i = #list, 1, -1 do
				table.insert(out, list[i])
			end
			return out
		end
		-- base's points carried on at its end `at` by section (running away from that end; its first point, on the end, is
		-- the base's own): the points, and the merged road's end where the section finishes
		local function extend(base: { any }, at: string, section: { any }): ({ any }, string)
			if at == "finish" then
				local out = table.clone(base)
				table.move(section, 2, #section, #out + 1, out)
				return out, "finish"
			end
			local out = reversed(section)
			table.remove(out)
			table.move(base, 1, #base, #out + 1, out)
			return out, "start"
		end
		local other = { start = "finish", finish = "start" }
		local taken: { any } = {}
		-- road X taken into the road being built (id), its end xAt where that road's end `far` is: its ramps and the roads
		-- carrying on from its other end move over
		local function takeIn(X: any, xAt: string, id: string, far: string)
			table.insert(taken, X)
			recs[X.id] = nil
			for _, r in recs do
				if r.ramp then
					for _, which in { "start", "finish" } do
						if r.ramp[which] == X.id then
							r.ramp = table.clone(r.ramp)
							r.ramp[which] = id
						end
					end
				end
				if r.links then
					for _, e in { "start", "finish" } do
						local link = r.links[e]
						if type(link) == "table" and link.id == X.id then
							r.links = table.clone(r.links)
							-- (on half of a two-way road's end, that end the other one's now: turned round, the other half)
							r.links[e] = if link.at == other[xAt]
								then { id = id, at = far, half = if link.half and far ~= link.at then -link.half else link.half }
								else nil
						end
					end
				end
				-- (turn lanes at their junctions with it: now with the road it's in, found where they lay)
				r.turns = rekey(r.turns, X, X.id, id)
			end
		end
		-- the road's other end, at C: C taken in when it looks the same as `look`, else joined end to end
		local function finishAt(rec: any, far: string, look: any)
			if not C then
				return
			end
			local cAt = ends.finish.at
			if C.id == rec.id then
				-- back onto the road it started from: a loop, closed on its own first point
				if far == "finish" and cAt == "start" then
					rec.points[#rec.points] = rec.points[1]
				elseif far == "start" and cAt == "finish" then
					rec.points[1] = rec.points[#rec.points]
				end
				return
			end
			local sameWay = far ~= cAt
			if sameLook(C.settings, look) and (sameWay or symmetricLook(C.settings)) then
				-- C's points running away from its end (its own end point, not the one placed on it, joins them)
				local section = moved(if cAt == "start" then C.points else reversed(C.points), C.settings, look)
				local base = table.clone(rec.points)
				table.remove(base, if far == "finish" then #base else 1)
				if far == "finish" then
					table.move(section, 1, #section, #base + 1, base)
					rec.points = base
				else
					local out = reversed(section)
					table.move(base, 1, #base, #out + 1, out)
					rec.points = out
				end
				rec.links = rec.links or {}
				rec.links[far] = if C.links then C.links[other[cAt]] else nil
				-- (its turn lanes with it: their junctions with the road it's taken into gone, the rest keyed apart)
				local kept: any = {}
				for key, raw in rekey(C.turns, C) or {} do
					if string.match(key, "^(.*)#") ~= rec.id then
						kept[key] = raw
					end
				end
				for key, raw in rec.turns or {} do
					if string.match(tostring(key), "^(.*)#") ~= C.id then
						kept[key] = raw
					end
				end
				rec.turns = if next(kept) then kept else nil
				rec.driveways = Driveways.both(rec.driveways, C.driveways)
				rec.street = Street.both(rec.street, C.street)
				rec.traffic = bothTraffic(rec.traffic, C.traffic)
				takeIn(C, cAt, rec.id, far)
			elseif links then
				rec.links = rec.links or {}
				rec.links[far] = { id = C.id, at = cAt, half = ends.finish.half }
			end
		end
		local rec: any
		if A and sameLook(A.settings, wanted) then
			local section = moved(points, wanted, A.settings)
			local merged, far = extend(A.points, ends.start.at, section)
			rec = {
				id = A.id, points = merged, settings = carriedOn(A.settings, wanted), model = A.model, pivot = A.pivot,
				links = A.links and table.clone(A.links), turns = A.turns, driveways = A.driveways, street = A.street, traffic = A.traffic,
			}
			finishAt(rec, far, A.settings)
		elseif C and sameLook(C.settings, wanted) then
			-- the road it finishes on takes it in, carried on back along the new points from its end
			local section = moved(reversed(points), wanted, C.settings)
			local merged, far = extend(C.points, ends.finish.at, section)
			rec = {
				id = C.id, points = merged, settings = carriedOn(C.settings, wanted), model = C.model, pivot = C.pivot,
				links = C.links and table.clone(C.links), turns = C.turns, driveways = C.driveways, street = C.street, traffic = C.traffic,
			}
			if A and links then
				rec.links = rec.links or {}
				rec.links[far] = { id = A.id, at = ends.start.at, half = ends.start.half }
			end
		else
			rec = { id = newId, points = table.clone(points), settings = wanted, links = {} }
			if A and links then
				rec.links.start = { id = A.id, at = ends.start.at, half = ends.start.half }
			end
			finishAt(rec, "finish", wanted)
		end
		if rec.links and next(rec.links) == nil then
			rec.links = nil
		end
		-- (a cul-de-sac at an end that carries on now goes)
		CulDeSac.settle(rec, rec.points, rec.settings)
		rec.turned = turned or nil
		local was = tonumber(rec.settings.Width) or DEFAULTS.Width
		rec.settings = fitHalves(rec.settings, rec.links, recs)
		rec.narrowed = (tonumber(rec.settings.Width) or DEFAULTS.Width) < was - 0.05 or nil
		return rec, taken
	end

	return {
		same = same, sameLook = sameLook, symmetricLook = symmetricLook, linkPath = linkPath, pathEnd = pathEnd,
		endFree = endFree, endAt = endAt, key = linkKey, resolve = resolveLinks, snap = roadSnap, plan = planConnections, runsBack = runsBack, driven = driven,
		halves = halves, halfSpan = halfSpan, fit = fitHalves, joinable = joinable, takeOver = takeOver, handOver = handOver, endsOn = endsOn,
		over = over, deckOf = deckOf,
	}
end)()

return {
	Connect = Connect,
}
