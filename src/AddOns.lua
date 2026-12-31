--[[
	AddOns: What's laid along built roads and railway tracks, each a record of its own in the Roads folder (AddOns.read, write,
	stored): tram lines (kind "tram": see Trams), stops (kind "stop": see Stops), the traffic lights of an intersection (kind "light":
	see TrafficLights) and road signs (kind "sign": see Signs). They're kept apart from the roads' (an attribute of their own), so no
	road meets one; deleting one leaves what it lay on as it was. What each lies on (on: the ids of roads, tracks and tram lines) is
	built without it, and it's laid again on that whenever that is (AddOns.dependents).
]]

local Config = require(script.Parent.Config)
local RoadData = require(script.Parent.RoadData)
local Stands = require(script.Parent.Stands)

local HttpService = RoadData.HttpService
local ID_ATTR = RoadData.ID_ATTR
local ROADS_FOLDER = Config.ROADS_FOLDER

local AddOns: any = {}

local ATTR = "RoadBuilderAddOn"
AddOns.ATTR = ATTR
-- (the models of all there are, while many are put in the place: see among)
local known: { any }? = nil
-- what of a record is kept, besides its points and settings (stands: a tram line's poles, see Stands; held: the ids of the roads and tracks
-- over it that its wires hang from)
local KEPT = { "kind", "on", "whole", "level", "side", "at", "host", "name", "ends", "stands", "held" }

-- in what order they're laid: a tram line before the stops along it, whatever stands beside a road after those
local ORDER = { tram = 1, stop = 2, light = 3, sign = 4 }
function AddOns.before(a: any, b: any): boolean
	if a.kind ~= b.kind then
		return (ORDER[a.kind] or 9) < (ORDER[b.kind] or 9)
	end
	return a.id < b.id
end

-- The record kept with `model`: { id, model, kind, points, settings, moved, ... (see KEPT) }, its points where they now are (it
-- may have been moved: moved; turned: from where it was built to where it is); nil for anything else.
function AddOns.read(model: any): any
	local id, raw = model:GetAttribute(ID_ATTR), model:GetAttribute(ATTR)
	if type(id) ~= "string" or type(raw) ~= "string" then
		return nil
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" or type(data.points) ~= "table" or type(data.kind) ~= "string" then
		return nil
	end
	local moved = CFrame.identity
	if type(data.pivot) == "table" and #data.pivot == 12 then
		local okPivot, built = pcall(CFrame.new, table.unpack(data.pivot))
		if okPivot then
			moved = model:GetPivot() * built:Inverse()
		end
	end
	local points = {}
	for _, p in data.points do
		if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" and type(p[3]) == "number" then
			table.insert(points, moved * Vector3.new(p[1], p[2], p[3]))
		end
	end
	local rec: any = { id = id, model = model, points = points, settings = if type(data.settings) == "table" then data.settings else {} }
	-- (lights from before there were SR Studios' models are of plain parts, and stay so)
	if data.kind == "light" and rec.settings.LightsModels == nil then
		rec.settings.LightsModels = "Simple Parts"
	end
	-- (moved since it was built)
	local off = moved.Position
	rec.moved = off.Magnitude > 0.05 or moved.XVector:Dot(Vector3.xAxis) < 0.9999
	rec.turned = moved
	for _, k in KEPT do
		rec[k] = data[k]
	end
	-- (a tram line's ends, where they now are)
	if type(rec.ends) == "table" and moved ~= CFrame.identity then
		local ends = {}
		for e, v in rec.ends do
			local p, d = moved * Vector3.new(table.unpack(v.p)), moved:VectorToWorldSpace(Vector3.new(table.unpack(v.d)))
			ends[e] = { p = { p.X, p.Y, p.Z }, d = { d.X, d.Y, d.Z }, half = v.half }
		end
		rec.ends = ends
	end
	rec.stands = Stands.read(rec.stands, moved)
	return rec
end

-- Keeps rec with `model`.
function AddOns.write(model: any, rec: any)
	local points = table.create(#rec.points)
	for i, p in rec.points do
		points[i] = { p.X, p.Y, p.Z }
	end
	model.WorldPivot = CFrame.new(rec.points[1] or Vector3.zero)
	model:SetAttribute(ID_ATTR, rec.id)
	local data: any = { v = 1, points = points, pivot = { model:GetPivot():GetComponents() }, settings = rec.settings }
	for _, k in KEPT do
		data[k] = rec[k]
	end
	model:SetAttribute(ATTR, HttpService:JSONEncode(data))
	if known and not table.find(known, model) then
		table.insert(known, model)
	end
end

-- What `model`'s record says it lies on, `ids` ({ [id] = the id of what that's part of now }) for what's gone: it's on that, wherever
-- along it (it couldn't be laid there again, and stays as it is).
function AddOns.rehost(model: any, ids: any)
	local ok, data = pcall(HttpService.JSONDecode, HttpService, model:GetAttribute(ATTR))
	if not ok or type(data) ~= "table" then
		return
	end
	local changed = false
	local function now(id: any): any
		local to = if type(id) == "string" then ids[id] else nil
		changed = changed or type(to) == "string"
		return if type(to) == "string" then to else id
	end
	data.host, data.whole = now(data.host), now(data.whole)
	for i, id in if type(data.on) == "table" then data.on else {} do
		data.on[i] = now(id)
	end
	if changed then
		data.at = nil
		model:SetAttribute(ATTR, HttpService:JSONEncode(data))
	end
end

-- Every one built, by id (kind: of that kind alone); a duplicated one under an id of its own (the same each time it's asked
-- for, till it's built again and keeps it).
local copies: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
function AddOns.stored(kind: string?): any
	Config.rest()
	local recs, list = {}, {}
	for _, m in AddOns.models() do
		local rec = AddOns.read(m)
		if rec and (kind == nil or rec.kind == kind) then
			table.insert(list, rec)
		end
	end
	RoadData.apart(list, recs, copies, function(rec: any): boolean
		return rec.moved == true
	end)
	return recs
end

-- Their models: what nothing else built takes for the ground.
function AddOns.models(): { any }
	local list = {}
	local folder = workspace:FindFirstChild(ROADS_FOLDER)
	for _, m in known or (if folder then folder:GetDescendants() else {}) do
		if m:IsA("Model") and m:GetAttribute(ATTR) and (not known or (folder and m:IsDescendantOf(folder))) then
			table.insert(list, m)
		end
	end
	return list
end

-- Runs fn, which puts many of these in the place one after another: those there are looked for once, among all that's built, not anew for each.
function AddOns.among(fn: () -> ())
	local before = known
	known = AddOns.models()
	Config.during(function()
		known = before
	end, fn)
end
-- (what else runs in a frame meanwhile looks for itself)
table.insert(Config.aside, function(): () -> ()
	local before = known
	known = nil
	return function()
		known = before
	end
end)

-- Those among objects (a selection: any part of each, each once), of `kind` (nil: any).
function AddOns.selected(objects: { any }, kind: string?): { any }
	local found, seen = {}, {}
	local byModel: any = nil
	for _, o in objects do
		local m = o
		while m and m ~= workspace and not (m:IsA("Model") and m:GetAttribute(ATTR)) do
			m = m.Parent
		end
		if m and m ~= workspace and not seen[m] then
			seen[m] = true
			if not byModel then
				byModel = {}
				for _, rec in AddOns.stored() do
					byModel[rec.model] = rec
				end
			end
			local rec = byModel[m] or AddOns.read(m)
			if rec and (kind == nil or rec.kind == kind) then
				table.insert(found, rec)
			end
		end
	end
	return found
end

-- Those that lie on any of `ids` ({ [id] = true }), or on others that do, in the order to lay them again: tram lines before
-- the stops along them.
function AddOns.dependents(ids: any): { any }
	local all, found, seen = AddOns.stored(), {}, table.clone(ids)
	local grew = true
	while grew do
		grew = false
		for id, rec in all do
			if not seen[id] then
				for _, on in rec.on or {} do
					if seen[on] then
						seen[id], grew = true, true
						table.insert(found, rec)
						break
					end
				end
			end
		end
	end
	table.sort(found, AddOns.before)
	return found
end

return AddOns
