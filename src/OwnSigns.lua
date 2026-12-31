--[[
	OwnSigns: Models of one's own that AI cars take for stop, yield or speed limit signs (AI Cars tab). What says so is kept on the model: attributes
	RoadBuilderOwnSign (the kind: "Stop Sign", "Yield Sign", "Speed Limit Sign") and SignSpeedLimit (studs a second), and a tag of that first name.
	Its front (that of its pivot) is toward the traffic it's for. Which road that is, is looked for each time traffic nodes are laid (along, see
	Traffic): so one that's moved counts where it stands then.
]]

local Config = require(script.Parent.Config)
local JunctionSites = require(script.Parent.JunctionSites)
local RoadData = require(script.Parent.RoadData)
local Traffic = require(script.Parent.Traffic)
local TramRoutes = require(script.Parent.TramRoutes)

local S = Config.S
local DEFAULTS = Config.DEFAULTS
local CollectionService = Config.CollectionService

local OwnSigns: any = {}

local MARK, SPEED = "RoadBuilderOwnSign", "SignSpeedLimit"
local SPEED_SIGN = "Speed Limit Sign"
-- what a sign has traffic do (see TrafficGraph)
local KINDS = { ["Stop Sign"] = "Stop", ["Yield Sign"] = "Yield", [SPEED_SIGN] = "Speed" }
-- how far from a road's edge a sign may stand and still be that road's, how far off its height, and how far turned away from its traffic
local REACH, LEVEL, FACES = 40, 25, math.cos(math.rad(60))
-- how far before where its traffic stops at an intersection a stop or yield sign counts, and how far past that (as TrafficGraph has it: signBy)
local BEFORE, PAST = 45, 10
-- what Road Builder marks with these is its own: roads, stops, lights; the traffic nodes, walking paths, routes and cars
local BUILT = { RoadData.ID_ATTR, "RoadBuilderLights", "RoadBuilderTraffic", "RoadBuilderWalks", "RoadBuilderRoutes", "RoadBuilderCars" }

-- The signs there are: { model, kind, speed (of a speed limit), at (where it stands), look (the way its front faces, level) }.
function OwnSigns.stored(): { any }
	local list = {}
	for _, d: any in CollectionService:GetTagged(MARK) do
		local kind = d:GetAttribute(MARK)
		if KINDS[kind] and d:IsA("PVInstance") and d:IsDescendantOf(workspace) then
			local frame = d:GetPivot()
			local look = Vector3.new(frame.LookVector.X, 0, frame.LookVector.Z)
			table.insert(list, {
				model = d, kind = kind, speed = tonumber(d:GetAttribute(SPEED)) or DEFAULTS.OwnSignSpeed, at = frame.Position,
				look = if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis,
			})
		end
	end
	return list
end

-- Where along which road one of them stands (R: see TramRoutes.now; recs: the stored roads): { id, s (how far along it), dir (which way the traffic goes that
-- meets its front) }; nil: there's no road by it with traffic that does.
local function besides(R: any, recs: any, sign: any): any
	local best: any, least = nil, REACH
	for id, rec in recs do
		local c = if rec.ramp then nil else R.ctx(id)
		local pr = if c then c.hp.project(sign.at) else nil
		if c and pr then
			local _, sg = c.hp.point(pr.s)
			local d = Vector3.new(sg.d.X, 0, sg.d.Z)
			local along = if d.Magnitude > 0.01 then d.Unit:Dot(sign.look) else 0
			local dir = if along > 0 then -1 else 1 -- (toward it)
			local off = sign.at - pr.foot
			local away = math.max(Vector3.new(off.X, 0, off.Z).Magnitude - c.W / 2, 0)
			if math.abs(along) >= FACES and (dir == 1 or c.twoWay ~= false) and away < least and math.abs(off.Y) < LEVEL then
				best, least = { id = id, s = pr.s, dir = dir }, away
			end
		end
	end
	return best
end

-- What they have traffic do, by the road each stands at, as TrafficGraph takes signs: { [road's id] = { { s, dir, kind } or { s, dir, speed } } }.
function OwnSigns.along(recs: any): any
	local by: { [string]: { any } } = {}
	local signs = OwnSigns.stored()
	local R = if #signs > 0 then TramRoutes.now(recs) else nil
	for _, sign in signs do
		local at = besides(R, recs, sign)
		if at then
			by[at.id] = by[at.id] or {}
			table.insert(by[at.id], if sign.kind == SPEED_SIGN
				then { s = at.s, dir = at.dir, speed = math.max(sign.speed, 1) }
				else { s = at.s, dir = at.dir, kind = KINDS[sign.kind] })
		end
	end
	return by
end

-- Whether a stop or yield sign at `at` (see besides) stands where it counts for one of `sites`, the intersections there are on its road (see JunctionSites).
local function counts(R: any, sites: { any }, at: any): boolean
	local hp = R.ctx(at.id).hp
	for _, site in sites do
		for _, way in site.ways do
			if way.road == at.id and way.dir == at.dir and #way.lanes > 0 then
				local before = (hp.project(way.at).s - at.s) * at.dir
				before = if hp.closed then (before + PAST) % hp.total - PAST else before
				if before > -PAST and before < BEFORE then
					return true
				end
			end
		end
	end
	return false
end

-- What `inst` is of Road Builder's, itself or what it's in: "sign" (one of its road signs), "other"; nil: nothing of it.
local function builtIn(inst: any): string?
	local d, built = inst, nil :: string?
	while d and d ~= workspace and d ~= game do
		if d:GetAttribute("RoadBuilderSign") ~= nil then
			return "sign"
		end
		for _, name in BUILT do
			built = if d:GetAttribute(name) ~= nil then "other" else built
		end
		d = d.Parent
	end
	return built
end

-- The models among `list` (instances: a model, any part of one, a part by itself, or a folder of them).
local function modelsIn(list: { any }): { any }
	local found: { any } = {}
	local function add(d: any)
		if not table.find(found, d) then
			table.insert(found, d)
		end
	end
	for _, inst in list do
		if inst:IsA("Folder") then
			for _, c in inst:GetChildren() do
				if c:IsA("PVInstance") then
					add(c)
				end
			end
		elseif inst:IsA("Model") and inst ~= workspace then
			add(inst)
		elseif inst ~= workspace then
			local model = inst:FindFirstAncestorWhichIsA("Model")
			if model and model ~= workspace then
				add(model)
			elseif inst:IsA("BasePart") and not inst:IsA("Terrain") then
				add(inst)
			end
		end
	end
	return found
end

-- (what became of the nodes there are, for the status)
local function said(nodes: number?, why: string?): string
	return if nodes then "" elseif why then " The traffic nodes stay as they are: " .. why
		elseif Traffic.found() then " Press a Make Traffic Nodes button (Traffic > AI Traffic) for cars to go by it."
		else " Cars go by it once there are traffic nodes (Traffic > AI Traffic)."
end

-- Makes signs of the models among `list`: of S.OwnSignKind, for S.OwnSignSpeed; the nodes there are are laid again. One undo step.
function OwnSigns.use(ui: any, list: { any })
	local models = modelsIn(list)
	if #models == 0 then
		error("Select one or more models that are to be signs first.", 0)
	end
	for _, model in models do
		local built = builtIn(model)
		if built == "sign" then
			error("That's a sign of Road Builder's own: cars go by it already (Lights > Road Signs).", 0)
		elseif built then
			error(string.format("'%s' is something Road Builder built, or a part of it, not a sign of your own.", model.Name), 0)
		elseif not model:IsDescendantOf(workspace) then
			error(string.format("'%s' isn't in the Workspace, so no car comes by it. Put it beside the road first.", model.Name), 0)
		end
	end
	local kind = if KINDS[S.OwnSignKind] then S.OwnSignKind else DEFAULTS.OwnSignKind
	local among: any = {}
	local nodes: number?, why: string? = nil, nil
	ui.record("Use Selected Models As Signs", function()
		for _, model in models do
			among[model] = true
			model:SetAttribute(MARK, kind)
			model:SetAttribute(SPEED, if kind == SPEED_SIGN then tonumber(S.OwnSignSpeed) or DEFAULTS.OwnSignSpeed else nil)
			CollectionService:AddTag(model, MARK)
		end
		nodes, why = Traffic.follow()
	end)
	-- (where each stands: by no road; or too far from an intersection for a stop or yield sign to count)
	local recs = RoadData.storedRoads()
	local R, on, lost, far = TramRoutes.now(recs), {} :: any, 0, 0
	local places: { any } = {}
	for _, sign in OwnSigns.stored() do
		local at = if among[sign.model] then besides(R, recs, sign) else nil
		lost += if among[sign.model] and not at then 1 else 0
		if at and kind ~= SPEED_SIGN then
			on[at.id] = true
			table.insert(places, at)
		end
	end
	local ok, sites = pcall(JunctionSites.all, on)
	for _, at in if ok then places else {} do
		far += if counts(R, sites, at) then 0 else 1
	end
	local n, name = #models, string.lower(kind)
	local what = if n == 1 then string.format("'%s' is a %s now", models[1].Name, name) else string.format("%d models are %ss now", n, name)
	local but = {}
	if lost > 0 then
		table.insert(but, if n == 1
			then string.format("there's no road within %d studs whose traffic comes toward its front: move it there, or turn it to face the traffic", REACH)
			else string.format("by %d of them there's no road within %d studs whose traffic comes toward its front", lost, REACH))
	end
	if far > 0 then
		table.insert(but, string.format("%s too far from an intersection to count: a %s counts at most %d studs before where cars stop. Move %s closer, then press "
			.. "this button again", if n == 1 then "it stands" elseif far == 1 then "1 of them stands" else far .. " of them stand", name, BEFORE,
			if far == 1 then "it" else "them"))
	end
	ui.setStatus(what .. (if #but > 0 then ", but " .. table.concat(but, "; and ") else "") .. "." .. said(nodes, why))
end

-- The models among `list` are no signs any more; the nodes there are are laid again. One undo step.
function OwnSigns.drop(ui: any, list: { any })
	local models = {}
	for _, model in modelsIn(list) do
		if model:GetAttribute(MARK) ~= nil then
			table.insert(models, model)
		end
	end
	if #models == 0 then
		error("None of what you've selected is used as a sign.", 0)
	end
	local nodes: number?, why: string? = nil, nil
	ui.record("Stop Using Selected As Signs", function()
		for _, model in models do
			model:SetAttribute(MARK, nil)
			model:SetAttribute(SPEED, nil)
			CollectionService:RemoveTag(model, MARK)
		end
		nodes, why = Traffic.follow()
	end)
	ui.setStatus((if #models == 1 then string.format("'%s' is no sign any more.", models[1].Name) else string.format("%d models are no signs any more.", #models))
		.. (if nodes then "" else said(nodes, why)))
end

return OwnSigns
