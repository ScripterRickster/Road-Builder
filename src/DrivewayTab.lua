--[[
	DrivewayTab: The Sidewalks tab's sections for driveway entrances (section), built apart from buildPanel (at the type checker's
	budget): what one is like (see Driveways), its templates (see SettingTemplates), and the buttons: placing them by clicking a
	road's sidewalk where one starts (A) and then where it ends (B), what lies between marked meanwhile; picking a built one, its
	settings put on the panel; giving those selected the panel's settings; and taking them out, the sidewalk whole again.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local Connections = require(script.Parent.Connections)
local CulDeSac = require(script.Parent.CulDeSac)
local DrivewayPreview = require(script.Parent.DrivewayPreview)
local Driveways = require(script.Parent.Driveways)
local RoadData = require(script.Parent.RoadData)
local SettingTemplates = require(script.Parent.SettingTemplates)

local S = Config.S
local DRIVEWAY = Config.DRIVEWAY
local Selection = Config.Selection
local Connect = Connections.Connect

-- how long each piece of the mark along a stretch of sidewalk is, at most, and its look
local PIECE, MARK_COLOR = 6, Color3.fromRGB(0, 170, 255)

local DrivewayTab: any = {}

-- The mark over the sidewalk of road ctx on `side` from s0 to s1, seen through everything, in no place's undo steps or files (it's
-- in CoreGui): a ball at s0 where there's no more to it yet. out0, out1: how far out from the road's middle the mouse was at each
-- (where turn lanes widen the road, its sidewalk lies further out). Takes the place of the last (`old`); nil: none.
local function mark(old: any, ctx: any?, side: number?, s0: number?, s1: number?, out0: number?, out1: number?): any
	if old then
		old:Destroy()
	end
	if not (ctx and side and s0 and s1) then
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = "RoadBuilderDrivewayMark"
	local wide = math.max(tonumber(ctx.sidewalkW) or 0, 0.5)
	local high = (tonumber(ctx.rec.settings.CurbHeight) or Config.DEFAULTS.CurbHeight) + 0.15
	local hp = ctx.hp
	local far = s1 - s0
	if hp.closed and math.abs(far) > hp.total / 2 then
		far -= hp.total * math.sign(far)
	end
	local middle = ctx.W / 2 + wide / 2
	local function across(out: number?): number
		return if out and out > middle + wide / 2 + 0.5 then out else middle
	end
	local x0, x1 = across(out0), across(out1)
	local function at(s: number): any
		local p, sg = hp.point(s)
		local r = Vector3.new(sg.r.X, 0, sg.r.Z).Unit
		local f = if math.abs(far) < 0.1 then 0 else (s - s0) / far
		return p + r * (side * (x0 + (x1 - x0) * f)) + Vector3.yAxis * high
	end
	local function show(class: string, cf: any): any
		local shape: any = Instance.new(class)
		shape.Adornee = workspace.Terrain
		shape.AlwaysOnTop = true
		shape.ZIndex = 1
		shape.Color3 = MARK_COLOR
		shape.Transparency = 0.45
		shape.CFrame = cf
		shape.Parent = folder
		return shape
	end
	show("SphereHandleAdornment", CFrame.new(at(s0))).Radius = 0.8
	local count = if math.abs(far) < 0.1 then 0 else math.clamp(math.ceil(math.abs(far) / PIECE), 1, 60)
	for i = 1, count do
		local a, b = at(s0 + far * (i - 1) / count), at(s0 + far * i / count)
		if (b - a).Magnitude > 0.01 then
			show("BoxHandleAdornment", CFrame.lookAt((a + b) / 2, b)).Size = Vector3.new(wide, 0.2, (b - a).Magnitude)
		end
	end
	folder.Parent = game:GetService("CoreGui")
	return folder
end

-- What stands at the curb of road ctx (id: its) on `side` anywhere from lo to hi along it: "a bus stop", or "a tram stop" whose
-- platform reaches it; nil: neither.
local function stopAt(id: string, ctx: any, side: number, lo: number, hi: number): string?
	local hp = ctx.hp
	local function on(s0: number, s1: number): boolean
		for lap = if hp.closed then -1 else 0, if hp.closed then 1 else 0 do
			if s1 + lap * hp.total > lo and s0 + lap * hp.total < hi then
				return true
			end
		end
		return false
	end
	local back = ctx.W / 2 + (tonumber(ctx.sidewalkW) or 0)
	for _, rec in AddOns.stored("stop") do
		local at: any = type(rec.at) == "table" and rec.at[1]
		if rec.name == "Bus Stop" then
			-- (as it was laid; moved by hand since, where it stands now)
			local s, x = nil :: number?, 0
			if rec.moved and rec.points[1] then
				local spot = Driveways.spot(ctx, rec.points[1])
				if spot.dist < back + 8 and math.abs(spot.foot.Y - rec.points[1].Y) < 5 then
					s, x = spot.s, spot.lateral
				end
			elseif type(at) == "table" and at.id == id then
				s, x = tonumber(at.s), tonumber(at.x) or 0
			end
			local half = (tonumber(rec.settings.BusStopLength) or Config.DEFAULTS.BusStopLength) / 2
			if s and x * side > 0 and on(s - half, s + half) then
				return "a bus stop"
			end
		elseif rec.name == "Tram Stop" and rec.points[1] and hp.project(rec.points[1]).dist < back + 60 then
			for _, p in rec.model:GetDescendants() do
				if p:IsA("BasePart") then
					-- (what it covers along the road, and out from its middle on that side)
					local s0, s1, x0, x1, high = math.huge, -math.huge, math.huge, -math.huge, 0
					for _, corner in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
						local q = p.CFrame * Vector3.new(corner[1] * p.Size.X / 2, 0, corner[2] * p.Size.Z / 2)
						local spot = Driveways.spot(ctx, q)
						s0, s1 = math.min(s0, spot.s), math.max(s1, spot.s)
						x0, x1 = math.min(x0, spot.lateral * side), math.max(x1, spot.lateral * side)
						high = math.max(high, math.abs(spot.foot.Y - q.Y))
					end
					if x1 > ctx.W / 2 - 1 and x0 < back and high < 12 and s1 - s0 < hp.total / 2 and on(s0, s1) then
						return "a tram stop"
					end
				end
			end
		end
	end
	return nil
end

DrivewayTab.stopAt = stopAt

-- The driveways' sections, laid out on the tab open with ui's field makers and actions (see RailTab.railsTab), and: setPlacing,
-- placing (the mode now, see the panel's), modes (what a click in the viewport does in each: { click(hit), moved(hit), ended() }),
-- contextsFor, hint (the status, said without a word in the Output).
function DrivewayTab.section(ui: any)
	ui.section("Driveways")
	local placeText = "Place Driveways (click point A, then B)"
	local place: any, pick: any = nil, nil
	-- (where the one being placed starts, once clicked: { id, at (where on the road's centerline, in its model's space), side, out, ctx,
	-- model, pivot (that road's, as they were by then) }, and the mark there)
	local from: any, marked: any = nil, nil
	-- (the stored roads as they now are, the circles of their cul-de-sacs among them, and their contexts)
	local function roads(): (any, any)
		local recs = RoadData.storedRoads()
		Connect.resolve(recs)
		return CulDeSac.with(recs, ui.contextsFor(recs, true))
	end
	-- (the road something in the viewport is part of)
	local function roadOf(recs: any, inst: any): string?
		local m = inst
		while m and m ~= workspace and not (m:IsA("Model") and m:GetAttribute(RoadData.ID_ATTR)) do
			m = m.Parent
		end
		for id, rec in recs do
			if m and rec.model == m and not rec.culdesac then
				return id
			end
		end
		return nil
	end
	-- (selects driveways: a list of { id (their road's), index }, those that were built)
	local function show(list: { any })
		local found, recs = {}, RoadData.storedRoads()
		for _, one in list do
			for _, m in if recs[one.id] then recs[one.id].model:GetDescendants() else {} do
				if m.Name == Driveways.NAME and m:GetAttribute(Driveways.ATTR) == one.index then
					table.insert(found, m)
				end
			end
		end
		if #found > 0 then
			Selection:Set(found)
		end
	end
	-- Where point A is along its road by now, that road's record and context: moved, turned or built again since, still where it was on
	-- it; nil: the road has gone, or doesn't run past there any more.
	local function pointA(recs: any, ctxOf: any): (number?, any, any)
		local rec = recs[from.id]
		local ctx = if rec then ctxOf(from.id) else nil
		if not ctx then
			return nil, nil, nil
		end
		local p = rec.pivot * from.at
		local at = Driveways.spot(ctx, p)
		if at.dist > 1 or math.abs(at.foot.Y - p.Y) > 1 or not ctx.sidewalk[from.side] then
			return nil, nil, nil
		end
		return at.s, rec, ctx
	end

	ui.modes.driveway = {
		click = function(hit: any)
			local recs, ctxOf = roads()
			local s0: number? = nil
			if from then
				s0 = pointA(recs, ctxOf)
				if not s0 then
					local gone = recs[from.id] == nil
					from, marked = nil, mark(marked)
					error(if gone then "The road point A was on is gone: click where the driveway starts (point A) again."
						else "That road has changed since you clicked point A: click where the driveway starts (point A) again.", 0)
				end
			end
			local id = Driveways.roadAt(recs, ctxOf, roadOf(recs, hit.Instance), hit.Position, if from then from.id else nil)
			if not from then
				local at = Driveways.onCurb(recs, ctxOf, id, hit.Position)
				local rec = recs[at.id]
				from = {
					id = at.id, ctx = at.ctx, side = at.side, out = at.out, at = rec.pivot:PointToObjectSpace((at.ctx.hp.point(at.s))),
					model = rec.model, pivot = rec.pivot,
				}
				marked = mark(marked, at.ctx, at.side, at.s, at.s, at.out)
				ui.setStatus("Point A is set. Now click point B: where the driveway ends, on the same sidewalk.")
				return
			end
			if id ~= from.id then
				error("Point B has to be on " .. (if recs[from.id].culdesac then "the sidewalk round the cul-de-sac, as point A is"
					else "the same road's sidewalk as point A") .. ": click there, or press Stop Placing Driveways to start over.", 0)
			end
			local b = Driveways.onCurb(recs, ctxOf, id, hit.Position)
			if b.side ~= from.side then
				error("Point B has to be on the same side of the road as point A: click there, or press Stop Placing Driveways to start over.", 0)
			end
			local ctx, side = b.ctx, b.side
			local s1 = b.s
			local wide = Driveways.between(ctx, side, s0, s1)
			-- (round a cul-de-sac: its road's, kept as round the circle at that end)
			local circle = recs[id].culdesac
			local rec = if circle then recs[circle.of] else recs[id]
			local list = table.clone(rec.driveways or {})
			table.insert(list, Driveways.new(ctx, s0, s1, side, S))
			list[#list].e = if circle then circle.at else nil
			local lo, hi = Driveways.at(ctx, list[#list])
			if math.min(wide, (hi :: number) - (lo :: number)) < Driveways.LEAST then
				error(string.format("A driveway is at least %g studs wide: click point B further along.", Driveways.LEAST), 0)
			end
			from, marked = nil, mark(marked)
			local stop = stopAt(id :: string, ctx, side, lo :: number, hi :: number)
			if stop then
				error(string.format("It can't go there: %s stands there. Place it further along, or delete the stop first.", stop), 0)
			end
			local narrow: number? = nil
			ui.record("Place Driveway", function()
				ui.build(rec.points, {
					id = rec.id, model = rec.model, pivot = rec.pivot, settings = rec.settings, driveways = list, check = function(built: any)
						local why, short = Driveways.outcome(built, #list)
						if why then
							error("It can't go there: " .. why .. ".", 0)
						end
						narrow = if short then Driveways.between(ctx, side, short[1], short[2]) else nil
					end,
				})
			end)
			Driveways.count += 1
			show({ { id = rec.id, index = #list } })
			ui.setStatus(string.format("Placed a driveway %.3g studs wide%s. Click point A of the next one, or press Stop Placing Driveways. "
				.. "This one is selected: to change it, change the settings here and press Apply.", narrow or wide, if narrow
				then " (narrower than you clicked, to fit beside an opening in the sidewalk)" else ""))
		end,
		moved = function(hit: any)
			if not from then
				return
			end
			-- (the road moved, or built again, since: as it is now)
			if from.model.Parent == nil or from.model:GetPivot() ~= from.pivot then
				local recs, ctxOf = roads()
				local s, rec, ctx = pointA(recs, ctxOf)
				if not s then
					return
				end
				from.model, from.pivot, from.ctx, from.last = rec.model, rec.pivot, ctx, nil
			end
			local ctx = from.ctx
			local s0, at = Driveways.spot(ctx, from.pivot * from.at).s, Driveways.spot(ctx, hit.Position)
			local s1 = at.s
			if from.last and math.abs(from.last - s1) < 0.1 then
				return
			end
			from.last = s1
			marked = mark(marked, ctx, from.side, s0, s1, from.out, if at.lateral * from.side > 0 then math.abs(at.lateral) else nil)
			ui.hint(string.format("Point A is set. Click point B on the same sidewalk: %.1f studs wide here.",
				Driveways.between(ctx, from.side, s0, s1)))
		end,
		ended = function()
			from, marked = nil, mark(marked)
			place.Text = placeText
		end,
	}
	ui.modes.pickDriveway = {
		click = function(hit: any)
			local m = hit.Instance
			while m and m ~= workspace and not m:GetAttribute(Driveways.ATTR) do
				m = m.Parent
			end
			local picked = if m and m ~= workspace then Driveways.selected({ m })[1] else nil
			if not picked then
				error("That isn't a driveway: click one you've placed.", 0)
			end
			ui.setPlacing(nil)
			local set = Driveways.settings(picked.rec.driveways[m:GetAttribute(Driveways.ATTR)].set)
			for k, v in set do
				S[k] = v
			end
			Config.save()
			for k in set do
				if ui.refreshField[k] then
					ui.refreshField[k]()
				end
			end
			Selection:Set({ m })
			ui.setStatus("Picked that driveway: the settings here are its own now. Change them and press Apply Driveway Settings To Selected "
				.. "Driveways, or press Remove Selected Driveways to take it out.")
		end,
		ended = function()
			pick.Text = "Pick Driveway (then click one)"
		end,
	}

	place = ui.button(placeText, function()
		if ui.placing() == "driveway" then
			ui.setPlacing(nil)
			ui.setStatus("Stopped placing driveways.")
			return
		end
		ui.setPlacing("driveway")
		place.Text = "Stop Placing Driveways"
		ui.setStatus("Click a road's sidewalk where a driveway starts: point A. Then click where it ends: point B.")
	end)
	ui.choiceField("Driveway Style", "DrivewayStyle", DRIVEWAY.STYLES)
	ui.numberField("Side Slopes (studs, 0 = none)", "DrivewaySides", 0, 100)
	ui.numberField("Ramp Depth (0 = whole sidewalk)", "DrivewayDepth", 0, 200)
	ui.numberField("Lip Height", "DrivewayLip", 0, 20)
	ui.numberField("Length Past The Sidewalk", "DrivewayLength", 0, 1000)
	ui.choiceField("Driveway Surface", "DrivewayLook", DRIVEWAY.LOOKS)
	ui.materialField("Driveway Material", "DrivewayMaterial", Config.MATERIALS)
	ui.colorField("Driveway Color", "DrivewayColor")
	ui.choiceField("Edge Line Across It", "DrivewayEdgeLine", DRIVEWAY.EDGE_LINES)
	ui.previewButton("Driveway Preview", DrivewayPreview)
	ui.note(
		"A driveway turns a piece of sidewalk into a way in for cars. Press Place Driveways, click a road's sidewalk where it starts "
			.. "(point A) and then where it ends (point B); the settings above are what it's like. Driveway Style: Ramp slopes up from "
			.. "the road to the sidewalk's height, Ramp Depth studs in (level behind that, so people walk straight on; 0: all the way to "
			.. "its back), between sloping sides. Lowered Sidewalk brings the whole sidewalk down to the road, sloping down to it either "
			.. "side. Open goes through the sidewalk at the road's height, between curbs rounded Side Slopes studs, as a side street's "
			.. "mouth does. Lip Height is how far its edge stands over the road (not on Open). Length Past The Sidewalk carries it on that "
			.. "far behind the sidewalk, to reach your lot. Driveway Material and Color are for the Custom surface. Edge Line Across It "
			.. "keeps the road's edge line, dots it or leaves it out there. Edge barriers, parking stalls, and the posts and curbs beside "
			.. "bike, bus and HOV lanes open for it by themselves. It stays where it is when its road is built again, moved or carried on. "
			.. "The road needs a sidewalk on that side, and a driveway can't lie in an intersection, a level crossing or a tunnel.",
		"Click a sidewalk at point A, then at point B: the piece in between becomes a driveway entrance."
	)

	SettingTemplates.section(ui, "Driveway Templates", { "Driveway" }, "Apply Driveway Settings To Selected Driveways")

	ui.section("Built Driveways")
	-- Each selected driveway (see Driveways.selected) changed by change(it) (nil: taken out), their roads built again, in one undo step
	-- called `name`; then says done (with how many).
	local function each(name: string, change: (any) -> any, done: string)
		ui.run(function()
			local list = Driveways.selected(Selection:Get())
			if #list == 0 then
				error("Select a driveway first: press Pick Driveway and click it, or select a whole road for every driveway along it.", 0)
			end
			local count, after = 0, {}
			ui.record(name, function()
				for _, entry in list do
					-- (as it now is: one built before may have built it again)
					local rec = RoadData.again(entry.rec)
					if not rec then
						error(string.format("'%s' was deleted while this was running, so nothing was changed.", entry.rec.model.Name), 0)
					end
					local kept, changed = {}, {}
					for i, d in rec.driveways do
						if entry.which[i] then
							count += 1
							d = change(d)
							if d then
								table.insert(changed, #kept + 1)
							end
						end
						if d then
							table.insert(kept, d)
						end
					end
					ui.build(rec.points, {
						id = rec.id, model = rec.model, pivot = rec.pivot, settings = rec.settings, driveways = kept,
					})
					for _, i in changed do
						table.insert(after, { id = rec.id, index = i })
					end
				end
			end)
			-- (each still selected; those taken out: nothing is, not the roads they were in)
			Selection:Set({})
			show(after)
			ui.setStatus(string.format(done, count) .. " " .. ui.status())
		end)
	end
	pick = ui.button("Pick Driveway (then click one)", function()
		if ui.placing() == "pickDriveway" then
			ui.setPlacing(nil)
			return
		end
		ui.setPlacing("pickDriveway")
		pick.Text = "Stop Picking"
		ui.setStatus("Click a driveway you've placed.")
	end)
	ui.button("Apply Driveway Settings To Selected Driveways", function()
		-- (as they are now: they can be changed in the frames a build gives Studio)
		local set = Driveways.settings(S)
		each("Apply Driveway Settings", function(d: any): any
			d = table.clone(d)
			d.set = table.clone(set)
			return d
		end, "Gave %d driveway(s) the settings here.")
	end)
	ui.button("Remove Selected Driveways", function()
		each("Remove Driveways", function(): any
			return nil
		end, "Took out %d driveway(s): the sidewalk is whole there again.")
	end)
	ui.note(
		"Each driveway keeps its own settings. Pick Driveway, then click one: it's selected and its settings show above. Apply Driveway "
			.. "Settings gives those selected the settings above; Remove takes them out and closes the sidewalk again. With a whole road "
			.. "selected, both go for every driveway along it.",
		"Change or remove driveways you've placed: pick one first, or select a whole road for all of its."
	)
end

return DrivewayTab
