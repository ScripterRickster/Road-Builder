--[[
	StreetTab: The Street Features tab (StreetTab.tab), built apart from buildPanel (at the type checker's budget): speed bumps, crosswalks
	anywhere along a road, manhole covers and storm drains, street furniture (lamps, trees, benches: see Furniture), and cul-de-sacs at a road's
	ends (see Street, CulDeSac). For each kind, what one is like and the button placing them by a click on a road; bumps and furniture also all
	along the selected roads, covers and drains along every road built with them turned on; their templates (see SettingTemplates); and picking a
	placed one, its settings put on the panel, giving those selected the panel's, and taking them out.
]]

local Config = require(script.Parent.Config)
local Connections = require(script.Parent.Connections)
local CulDeSac = require(script.Parent.CulDeSac)
local Driveways = require(script.Parent.Driveways)
local DrivewayTab = require(script.Parent.DrivewayTab)
local ModelFields = require(script.Parent.ModelFields)
local Rails = require(script.Parent.Rails)
local RoadData = require(script.Parent.RoadData)
local SettingTemplates = require(script.Parent.SettingTemplates)
local Street = require(script.Parent.Street)
local StreetPreview = require(script.Parent.StreetPreview)

local S = Config.S
local STREET = Config.STREET
local DEFAULTS = Config.DEFAULTS
local Selection = Config.Selection
local Connect = Connections.Connect

local StreetTab: any = {}

local APPLY = "Apply Settings To Selected Street Features"
-- (said by a build of bumps all along a road, to try again without those that have no room)
local AGAIN = "some of them have no room"

-- What each kind's button says, and the status while it's placed; `on`: what of a road is clicked.
local PLACING = {
	["Speed Bump"] = { place = "Place Speed Bumps (click a road)", stop = "Stop Placing Speed Bumps", on = "a road where each speed bump goes" },
	Crosswalk = { place = "Place Crosswalks (click a road)", stop = "Stop Placing Crosswalks", on = "a road where each crosswalk goes" },
	Manhole = { place = "Place Manholes (click a road)", stop = "Stop Placing Manholes", on = "a road right where each manhole goes" },
	["Storm Drain"] = {
		place = "Place Storm Drains (click by a curb)", stop = "Stop Placing Storm Drains", on = "a road by the curb where each drain goes",
	},
	["Cul-De-Sac"] = {
		place = "Place Cul-De-Sacs (click a road's end)", stop = "Stop Placing Cul-De-Sacs", on = "a road near the end each cul-de-sac goes on",
	},
	["Street Furniture"] = {
		place = "Place Furniture (click a road's side)", stop = "Stop Placing Furniture", on = "a road, on the side and at the spot where each one goes",
	},
}

-- What's in the way of a cul-de-sac with settings `set` at end e of road `id` (ctx: its context): a railway track through its circle, or
-- a stop by the road where that or the way in to it goes; nil: nothing.
local function blocked(id: string, ctx: any, e: string, set: any): string?
	local total = ctx.hp.total
	local p = ctx.hp.point(if e == "start" then 0 else total)
	for _, track in RoadData.storedTracks() do
		local T = Rails.trackContext(track)
		local near = if T then T.hp.project(p) else nil
		if near and near.dist < Street.circle(set, ctx.W) + ctx.sidewalkW and math.abs(near.foot.Y - p.Y) < 8 then
			return "a railway track runs through where its circle would be. End the road further from it"
		end
	end
	local far = math.min(Street.mouth(set, ctx) + 1, total)
	for _, side in { 1, -1 } do
		local stop = DrivewayTab.stopAt(id, ctx, side, if e == "start" then 0 else total - far, if e == "start" then far else total)
		if stop then
			return stop .. " stands where its circle, or the way in to it, would be. Delete the stop first"
		end
	end
	return nil
end

-- The tab open laid out with ui's field makers and actions (see DrivewayTab.section; and applyTab, the panel's own).
function StreetTab.tab(ui: any)
	local buttons: { [string]: any } = {}
	local pick: any = nil
	-- (the stored roads as they now are, and their contexts)
	local function roads(): (any, any)
		local recs = RoadData.storedRoads()
		Connect.resolve(recs)
		return recs, ui.contextsFor(recs, true)
	end
	-- (the road something in the viewport is part of)
	local function roadOf(recs: any, inst: any): string?
		local m = inst
		while m and m ~= workspace and not (m:IsA("Model") and m:GetAttribute(RoadData.ID_ATTR)) do
			m = m.Parent
		end
		for id, rec in recs do
			if m and rec.model == m then
				return id
			end
		end
		return nil
	end
	-- (selects those, and nothing else: a list of { id (their road's), index }, the ones that were built)
	local function show(list: { any })
		local found, recs = {}, RoadData.storedRoads()
		for _, one in list do
			local m = if recs[one.id] then Street.live(recs[one.id].model)[one.index] else nil
			if m then
				table.insert(found, m)
			end
		end
		Selection:Set(found)
	end
	local function refresh(keys: { string })
		for _, k in keys do
			if ui.refreshField[k] then
				ui.refreshField[k]()
			end
		end
	end

	-- Placing one of `kind` with a click; picked (optional): which one it is by now, where `kind` stands for several.
	local function mode(kind: string, picked: (() -> string)?)
		local name, text = kind, PLACING[kind]
		local several = if picked then "street furniture" else Street.NOUN[kind] .. "s"
		ui.modes[name] = {
			click = function(hit: any)
				local recs, ctxOf = roads()
				local kind = if picked then picked() else name
				local noun = Street.NOUN[kind]
				local id = Street.clicked(recs, ctxOf, hit.Instance, hit.Position, string.format("a %s goes on a road", noun))
				if not id and kind == CulDeSac.KIND then
					-- (just past a road's end)
					id = CulDeSac.by(recs, hit.Position)
				end
				local at = Street.onRoad(recs, ctxOf, id, hit.Position, kind)
				local rec, ctx = recs[at.id], at.ctx
				if kind == "Manhole" and at.x > ctx.W / 2 then
					error("Click the road itself, right where the manhole goes.", 0)
				end
				local set = Street.settings(kind, S)
				if kind == "Crosswalk" then
					local half = Street.takes(kind, set, rec.settings)
					for _, side in { 1, -1 } do
						local stop = DrivewayTab.stopAt(at.id, ctx, side, at.s - half, at.s + half)
						if stop then
							error(string.format("It can't go there: %s stands there. Place it further along, or delete the stop first.", stop), 0)
						end
					end
				end
				local list = table.clone(rec.street or {})
				local one, index = nil, #list + 1
				if kind == CulDeSac.KIND then
					local e = CulDeSac.nearest(ctx, at.s)
					if not e then
						error("It can't go there: " .. Street.WHY.loop .. ".", 0)
					end
					one = Street.new(ctx, kind, if e == "start" then 0 else ctx.hp.total, 1, set)
					one.e = e
					local why = blocked(at.id, ctx, e, set)
					if why then
						error("It can't go there: " .. why .. ".", 0)
					end
					-- (one there already: it has the settings here from now on)
					for i, d in list do
						if type(d) == "table" and d.kind == kind and (d.e == "start") == (e == "start") then
							index = i
						end
					end
				else
					one = Street.new(ctx, kind, at.s, at.side, set, if kind == "Manhole" then at.x else nil)
				end
				list[index] = one
				-- (what was placed there before it stays: none makes way without a word)
				local had, ways = Street.live(rec.model), {}
				for _, m in rec.model:GetDescendants() do
					local i = if m.Name == Driveways.NAME then m:GetAttribute(Driveways.ATTR) else nil
					if i then
						ways[i] = true
					end
				end
				ui.record("Place " .. string.gsub(noun, "^%l", string.upper), function()
					ui.build(rec.points, {
						id = at.id, model = rec.model, pivot = rec.pivot, settings = rec.settings, street = list, check = function(built: any)
							local why = Street.outcome(built, index)
							if why then
								error("It can't go there: " .. why .. ".", 0)
							end
							local lost = nil :: string?
							for i in had do
								lost = if i ~= index and Street.outcome(built, i) then Street.NOUN[list[i].kind] else lost
							end
							for i in ways do
								lost = if (Driveways.outcome(built, i)) then "driveway" else lost
							end
							if lost then
								error(string.format("It can't go there: the %s you placed there before would have no room left. Take that out first, or "
									.. "place this further from it.", lost), 0)
							end
						end,
					})
				end)
				Street.count[kind] += 1
				show({ { id = at.id, index = index } })
				ui.setStatus(string.format("Placed a %s. Click where the next one goes, or press %s. This one is selected: to change it, change "
					.. "the settings here and press %s.", noun, text.stop, APPLY))
			end,
			ended = function()
				buttons[name].Text = text.place
			end,
		}
		buttons[name] = ui.button(text.place, function()
			if ui.placing() == name then
				ui.setPlacing(nil)
				ui.setStatus("Stopped placing " .. several .. ".")
				return
			end
			ui.setPlacing(name)
			buttons[name].Text = text.stop
			ui.setStatus("Click " .. text.on .. ".")
		end)
	end
	-- The roads selected; an error where there's none, or one that can't have any.
	local function chosen(): { any }
		local list = {}
		for _, rec in RoadData.selectedRoads(Selection:Get()) do
			if (rec.settings.Style or DEFAULTS.Style) ~= "Generated" then
				error(string.format("'%s' is a Model Template road: %s.", rec.model.Name, Street.WHY.style), 0)
			end
			table.insert(list, rec)
		end
		if #list == 0 then
			error("Select a built road (any part of one; not a ramp or roundabout) first.", 0)
		end
		return list
	end
	-- A road of those (was) as it is by now, and its context.
	local function now(was: any): (any, any)
		local rec = RoadData.again(was)
		if not rec then
			error(string.format("'%s' was deleted while this was running, so nothing was changed.", was.model.Name), 0)
		end
		local _, ctxOf = roads()
		local ctx = ctxOf(rec.id)
		if not ctx then
			error("That road can't have one: " .. Street.WHY.texture .. ".", 0)
		end
		return rec, ctx
	end
	-- Places some of `kind`, their settings `set`, all along roads `list`, in one undo step called `name`: at the places at(its context) gives ({ { how far
	-- along it, which side } }), with what stays(rec, ctx) says of its own is to stay; row: they're a row, which the next one takes the place of. Those
	-- with no room are left out; an error (none) where all are. Returns how many there are, how many were left out, and those placed (see show).
	local function along(list: { any }, kind: string, name: string, set: any, at: (any) -> { any }, stays: (any, any) -> { any }, row: boolean?,
		none: string): (number, number, { any })
		local placed, left, after = 0, 0, {}
		ui.record(name, function()
			for _, was in list do
				local rec, ctx = now(was)
				local have, places = stays(rec, ctx), at(ctx)
				-- (built with all of them, then again without those that have no room there)
				for try = 1, 2 do
					local all, bad = table.clone(have), {}
					for _, p in places do
						local one = Street.new(ctx, kind, p[1], p[2], set)
						one.row = row
						table.insert(all, one)
					end
					local ok, why = pcall(ui.build, rec.points, {
						id = rec.id, model = rec.model, pivot = rec.pivot, settings = rec.settings, street = all, check = function(built: any)
							for k = #places, 1, -1 do
								if Street.outcome(built, #have + k) then
									table.insert(bad, k)
								end
							end
							if #bad > 0 and try == 1 then
								error(AGAIN, 0)
							end
						end,
					})
					if ok then
						break
					elseif why ~= AGAIN then
						error(why, 0)
					end
					left += #bad
					for _, k in bad do
						table.remove(places, k)
					end
					if #places == 0 then
						break
					end
				end
				placed += #places
				for k = 1, #places do
					table.insert(after, { id = rec.id, index = #have + k })
				end
			end
			if placed == 0 then
				error(none, 0)
			end
		end)
		Street.count[kind] += placed
		return placed, left, after
	end
	-- (the middles of as many equal lengths of it as make each nearest to `every` studs)
	local function evenly(total: number, every: number): { number }
		local out = {}
		local n = math.max(1, math.floor(total / every + 0.5))
		for k = 1, n do
			out[k] = (k - 0.5) * total / n
		end
		return out
	end

	--------------------------------------------------------------------------------
	ui.section("Speed Bumps")
	mode("Speed Bump")
	ui.choiceField("Bump Style", "BumpStyle", STREET.BUMP_STYLES, function(before: any)
		local set = table.clone(S)
		set.BumpStyle = before
		local changes = Street.restyled(set, S.BumpStyle)
		if next(changes) then
			for k, v in changes do
				S[k] = v
			end
			Config.save()
			refresh(STREET.KEYS["Speed Bump"])
		end
	end)
	ui.numberField("Bump Height", "BumpHeight", 0.05, 20)
	ui.numberField("Bump Length (along the road)", "BumpLength", 0.5, 500)
	ui.numberField("Flat Top (tables, cushions)", "BumpTop", 0, 500)
	ui.numberField("Cushion Width", "BumpCushion", 0.5, 100)
	ui.choiceField("Goes Across", "BumpAcross", STREET.BUMP_ACROSS)
	ui.numberField("Gap At The Curbs", "BumpGap", 0, 100)
	for _, one in {
		{ "Bike Lanes", "BumpSkipBike" }, { "Transit Lanes", "BumpSkipTransit" }, { "HOV Lanes", "BumpSkipHOV" },
		{ "Emergency Lanes", "BumpSkipShoulder" }, { "Parking Lanes", "BumpSkipParking" },
	} do
		ui.toggleField("Keep Clear Of " .. one[1], one[2])
	end
	ui.choiceField("Bump Markings", "BumpMarks", STREET.BUMP_MARKS)
	ui.colorField("Bump Marking Color", "BumpMarkColor")
	ui.choiceField("Bump Surface", "BumpLook", STREET.LOOKS)
	ui.materialField("Bump Material", "BumpMaterial", Config.MATERIALS)
	ui.colorField("Bump Color", "BumpColor")
	ui.previewButton("Speed Bump Preview", StreetPreview["Speed Bump"])
	ui.numberField("Spacing Along A Road", "BumpSpacing", 10, 5000)
	ui.button("Place Speed Bumps Along Selected Roads", function()
		ui.run(function()
			-- (as they are now: they can be changed in the frames a build gives Studio)
			local list, set, every = chosen(), Street.settings("Speed Bump", S), math.max(S.BumpSpacing, 10)
			local placed, left, after = along(list, "Speed Bump", "Place Speed Bumps", set, function(ctx: any): { any }
				local out = {}
				for i, s in evenly(ctx.hp.total, every) do
					out[i] = { s, 1 }
				end
				return out
			end, function(rec: any): { any }
				return rec.street or {}
			end, nil, "There's no room for one along there (each needs a stretch clear of intersections, level crossings and other street features).")
			show(after)
			ui.setStatus(string.format("Placed %d speed bump(s) along %d road(s)%s. They're selected: %s changes them all.", placed, #list,
				if left > 0 then string.format(" (%d left out: something's in the way there)", left) else "", APPLY))
		end)
	end)
	ui.note(
		"A speed bump goes across the road where you click it (Place Speed Bumps), or every Spacing studs along each selected road (Place "
			.. "Speed Bumps Along Selected Roads). Bump Style: Speed Bump is short and round, Speed Hump longer and gentler, Speed Table flat "
			.. "on top (Flat Top) between two slopes, Speed Cushions a pad in each lane with gaps between, which a bus or a fire engine "
			.. "straddles. Picking one gives it that style's usual size. Goes Across: the Whole Road (Gap At The Curbs clear of them), or the "
			.. "Side You Click. Keep Clear Of (each off by default): the bump stays out of the road's bike, transit, HOV, emergency or parking "
			.. "lanes, each by its own switch: it stops at the line beside one, that lane's paint and lines whole, and goes on past it in any "
			.. "lane whose switch is off. Speed Cushions lie only in lanes traffic drives in. Bump Markings: Arrows up the slope in each "
			.. "lane, Stripes, or Yellow And Black (a rubber bump, in blocks of either color). A raised median stays whole. The road's lines "
			.. "stop at it; posts, curbs and parking stalls in its way make room.",
		"Click a road to put a speed bump across it, or place them all along the roads you've selected."
	)

	--------------------------------------------------------------------------------
	ui.section("Crosswalks Along A Road")
	mode("Crosswalk")
	ui.toggleField("Raised", "MidblockRaised")
	ui.numberField("Raised Height (0 = sidewalk's)", "MidblockHeight", 0, 20)
	ui.numberField("Ramp Length", "MidblockRamp", 0.2, 200)
	ui.numberField("Crosswalk Width", "MidblockWidth", 1, 200)
	ui.choiceField("Crosswalk Stripes", "MidblockStyle", STREET.WALK_STYLES)
	ui.numberField("Stripe Width", "MidblockStripe", 0.2, 100)
	ui.numberField("Stripe Gap", "MidblockGap", 0.1, 100)
	ui.colorField("Stripe Color", "MidblockMarkColor")
	ui.choiceField("Lines Before It", "MidblockLines", STREET.WALK_LINES)
	ui.toggleField("Arrows Up Its Ramps", "MidblockArrows")
	ui.toggleField("Tactile Paving", "MidblockTactile")
	ui.choiceField("Raised Surface", "MidblockLook", STREET.LOOKS)
	ui.materialField("Raised Material", "MidblockMaterial", Config.MATERIALS)
	ui.colorField("Raised Color", "MidblockColor")
	ui.previewButton("Crosswalk Preview", StreetPreview.Crosswalk)
	ui.note(
		"A crosswalk anywhere along a road, from curb to curb, away from intersections (those have their own: Junctions > Intersections, where Raised "
			.. "Crosswalks raises them too). Raised (on by default): flat on top, level with the sidewalk (Raised Height 0: on the road itself where "
			.. "that's flush with it) or that far over the road, traffic going over it by a ramp each side, Ramp Length long. Off: painted on the "
			.. "road itself, with a ramp down to it in each curb. Lines Before It: Stop Lines, or Yield Lines (a row of teeth), 2 studs before it for "
			.. "the traffic coming up to it; None by default. Raised Surface: the road's own, or a material and color of its own. Tactile Paving: a "
			.. "pad at either end, in the Tactile Color (Road > Sidewalks). A median opens for it, and so do parking stalls, posts and curbs.",
		"Click a road to put a crosswalk there: raised to the sidewalk's height, or painted on the road."
	)

	--------------------------------------------------------------------------------
	ui.section("Manholes")
	ui.toggleField("Manholes Along Roads", "Manholes")
	ui.numberField("Manhole Spacing", "ManholeSpacing", 5, 5000)
	ui.choiceField("Manholes In", "ManholePlace", STREET.MANHOLE_PLACES)
	ui.choiceField("Manhole Shape", "ManholeShape", STREET.MANHOLE_SHAPES)
	ui.numberField("Manhole Size", "ManholeSize", 0.5, 50)
	ui.materialField("Manhole Material", "ManholeMaterial", Config.BARRIER_MATERIALS)
	ui.colorField("Manhole Color", "ManholeColor")
	mode("Manhole")
	ui.previewButton("Manhole Preview", StreetPreview.Manhole)
	ui.note(
		"Manholes Along Roads (off by default): every road you build has a cover every Manhole Spacing studs, in the lanes Manholes In says "
			.. "(moved along a little where an intersection, a crossing or a bump is in the way). Place Manholes puts one right where you "
			.. "click, whether that's on or not. They lie flush with the road, under its lines, and nothing bumps over them.",
		"Turn on Manholes Along Roads for every road you build, or click where each one goes."
	)

	--------------------------------------------------------------------------------
	ui.section("Storm Drains")
	ui.toggleField("Storm Drains Along Roads", "StormDrains")
	ui.numberField("Drain Spacing", "DrainSpacing", 5, 5000)
	ui.choiceField("Drains On", "DrainSides", STREET.DRAIN_SIDES)
	ui.choiceField("Drain Style", "DrainStyle", STREET.DRAIN_STYLES)
	ui.numberField("Drain Length", "DrainLength", 0.5, 100)
	ui.numberField("Grate Width", "DrainWidth", 0.3, 50)
	ui.materialField("Drain Material", "DrainMaterial", Config.BARRIER_MATERIALS)
	ui.colorField("Drain Color", "DrainColor")
	mode("Storm Drain")
	ui.previewButton("Storm Drain Preview", StreetPreview["Storm Drain"])
	ui.note(
		"Storm Drains Along Roads (off by default): every road you build has one by the curb every Drain Spacing studs, on the sides Drains "
			.. "On says, clear of intersections, driveways and crosswalks. Place Storm Drains puts one by the curb nearest your click, whether "
			.. "that's on or not. Drain Style: a Grate in the road, a Curb Opening (a slot in the curb's face with a slab over it), or both; "
			.. "where there's no curb, a grate.",
		"Turn on Storm Drains Along Roads for every road you build, or click by a curb where each one goes."
	)
	ui.applyTab("Manhole And Drain", "manhole and storm drain", STREET.ROAD_KEYS, true)

	--------------------------------------------------------------------------------
	ui.section("Street Furniture")
	local function piece(): string
		return if table.find(STREET.FURNITURE, S.FurniturePiece) then S.FurniturePiece else DEFAULTS.FurniturePiece
	end
	-- (a piece's name, for an undo step: "Street Lamps")
	local function title(kind: string): string
		return (string.gsub(string.gsub(Street.many(kind), "^%l", string.upper), " %l", string.upper))
	end
	-- (how many trees stand along roads `list`, as they are by now)
	local function trees(list: { any }): number
		local n = 0
		for _, was in list do
			local rec = RoadData.again(was)
			for _, m in if rec then Street.live(rec.model) else {} do
				n += if m.Name == Street.MODEL.Tree then 1 else 0
			end
		end
		return n
	end
	ui.choiceField("Furniture", "FurniturePiece", STREET.FURNITURE)
	ui.numberField("How Far From The Curb", "FurnitureGap", 0, 100)
	mode("Street Furniture", piece)
	ui.numberField("One Every (studs)", "FurnitureSpacing", 5, 5000)
	ui.choiceField("Furniture On", "FurnitureSides", STREET.FURNITURE_SIDES)
	ui.button("Place Furniture Along Selected Roads", function()
		ui.run(function()
			local kind = piece()
			local list, set, every, on = chosen(), Street.settings(kind, S), math.max(S.FurnitureSpacing, 5), S.FurnitureSides
			local grown = if kind == "Street Lamp" then trees(list) else 0
			local function has(side: number): boolean
				return on ~= (if side > 0 then "Left Side" else "Right Side")
			end
			local placed, left, after = along(list, kind, "Place " .. title(kind), set, function(ctx: any): { any }
				local out = {}
				for i, s in evenly(ctx.hp.total, every) do
					for _, side in { 1, -1 } do
						if has(side) and (on ~= "Alternate Sides" or (i % 2 == 1) == (side > 0)) then
							table.insert(out, { s, side })
						end
					end
				end
				return out
			end, function(rec: any, ctx: any): { any }
				-- (a row of the same there already goes)
				local out = {}
				for _, d in rec.street or {} do
					local side = if type(d) == "table" and d.kind == kind and d.row == true then (select(3, Driveways.at(ctx, d))) else nil
					if not side or not has(side) then
						table.insert(out, d)
					end
				end
				return out
			end, true, string.format("There's no room for a %s along there: each needs a sidewalk or ground beside the road, clear of intersections, driveways, "
				.. "crosswalks and stops.", Street.NOUN[kind]))
			show(after)
			-- (a tree that would have one in its crown)
			local fewer = if kind == "Street Lamp" then grown - trees(list) else 0
			ui.setStatus(string.format("Placed %d %s along %d road%s%s.%s They're selected: %s changes them all. Placed again with another spacing, they take the "
				.. "place of these.", placed, if placed == 1 then Street.NOUN[kind] else Street.many(kind), #list, if #list == 1 then "" else "s",
				if left > 0 then string.format(" (%d left out: something's in the way there, or there's nothing to stand on)", left) else "",
				if fewer > 0 then string.format(" %d tree%s made room for them, and %s back once they're gone.", fewer, if fewer == 1 then "" else "s",
					if fewer == 1 then "is" else "are") else "", APPLY))
		end)
	end)
	ui.button("Remove Furniture From Selected Roads", function()
		ui.run(function()
			local kind = piece()
			local list, others, count, on = chosen(), {} :: { [string]: number }, 0, 0
			for _, rec in list do
				for _, d in rec.street or {} do
					if type(d) == "table" and d.kind == kind then
						count += 1
					elseif type(d) == "table" and table.find(STREET.FURNITURE, d.kind) then
						others[d.kind] = (others[d.kind] or 0) + 1
					end
				end
			end
			if count == 0 then
				local more = {}
				for _, k in STREET.FURNITURE do
					table.insert(more, if others[k] then string.format("%d %s", others[k], if others[k] == 1 then Street.NOUN[k] else Street.many(k)) else nil)
				end
				error(string.format("There are no %s along what you've selected%s.", Street.many(kind), if #more > 0
					then string.format(", but %s: pick those in Furniture above to take them out", table.concat(more, ", ")) else ""), 0)
			end
			ui.record("Remove " .. title(kind), function()
				for _, was in list do
					local rec, kept = (now(was)), {}
					for _, d in rec.street or {} do
						if not (type(d) == "table" and d.kind == kind) then
							table.insert(kept, d)
						end
					end
					if #kept < #(rec.street or {}) then
						ui.build(rec.points, { id = rec.id, model = rec.model, pivot = rec.pivot, settings = rec.settings, street = kept })
						on += 1
					end
				end
			end)
			ui.setStatus(string.format("Took out %d %s along %d road%s.", count, if count == 1 then Street.NOUN[kind] else Street.many(kind), on,
				if on == 1 then "" else "s"))
		end)
	end)
	ui.choiceField("Lamp Style", "LampStyle", STREET.LAMP_STYLES)
	ui.numberField("Lamp Height", "LampHeight", 6, 150)
	ui.toggleField("Lamps Give Light", "LampLight")
	ui.choiceField("Tree Shape", "TreeShape", STREET.TREE_SHAPES)
	ui.numberField("Tree Height", "TreeHeight", 4, 200)
	ui.colorField("Metal Color", "FurnitureColor")
	ui.previewButton("Street Furniture Preview", StreetPreview["Street Furniture"])
	ui.note(
		"Street lamps, trees, benches, trash cans, fire hydrants and bollards beside a road: none is there unless you place it. Pick one in Furniture, then "
			.. "press Place Furniture and click a road where it goes, on the side it goes on; or select roads and press Place Furniture Along Selected "
			.. "Roads for a row of them, One Every so many studs, on the sides Furniture On says (Alternate Sides: right and left in turn). Pressed again "
			.. "it takes the place of the last row of the same. How Far From The Curb: from the road's edge to the middle of it. It stands on the sidewalk, "
			.. "or right past that if it's further than the sidewalk is wide; with no sidewalk, on the ground beside the road. Each belongs to its road: it "
			.. "moves with it, stays at the curb when the road gets wider, and keeps clear of driveways, crosswalks, stops, traffic lights, signs and "
			.. "corners, a few studs along if need be; rows of trees make room for lamps. Lamps Give Light (off by default): a real light in each, which "
			.. "costs slow computers a lot. No two trees are quite the same. A model of your own instead: Your Own Models, below.",
		"Pick what you want, then click a road's side, or select roads and place a whole row."
	)
	ModelFields.section(ui, "Street")

	--------------------------------------------------------------------------------
	ui.section("Cul-De-Sacs")
	mode("Cul-De-Sac")
	ui.numberField("Circle Radius (0 = automatic)", "CulDeSacRadius", 0, 1000)
	ui.numberField("Entrance Curve Radius", "CulDeSacCorner", 0.5, 500)
	ui.toggleField("Island In The Middle", "CulDeSacIsland")
	ui.numberField("Island Radius", "CulDeSacIslandRadius", 3, 1000)
	ui.numberField("Island Height", "CulDeSacIslandHeight", 0.05, 50)
	ui.numberField("Island Curb Width", "CulDeSacIslandCurb", 0, 50)
	ui.materialField("Island Material", "CulDeSacIslandMaterial", Config.ISLAND_MATERIALS)
	ui.colorField("Island Color", "CulDeSacIslandColor")
	ui.previewButton("Cul-De-Sac Preview", StreetPreview["Cul-De-Sac"])
	ui.note(
		"A cul-de-sac ends a road in a circle to turn round in, its middle on the road's end. Click the road, nearer to the end it goes on. "
			.. "It's part of the road: in its material, with its edge lines, and its sidewalk and barrier (on either side) carried on round; "
			.. "it goes where the road goes and is built again with it. Circle Radius: how far out from the road's end its edge lies; 0, half "
			.. "the road's width and 20 studs more (and it's always 6 studs wider than the road, or more). Entrance Curve Radius: how round "
			.. "the curb turns in to it. Island In The Middle (off by default): a raised one with a curb round it, 8 studs to drive in left "
			.. "round it at the least. Driveways go on the sidewalk round it as they do along the road (Road > Sidewalks). Carry the road on "
			.. "from that end, and the cul-de-sac goes.",
		"Click a road near one of its ends to finish it in a circle to turn round in."
	)

	--------------------------------------------------------------------------------
	SettingTemplates.section(ui, "Street Feature Templates", Street.KINDS, APPLY)

	ui.section("Placed Street Features")
	-- Each selected one (see Street.selected) changed by change(it) (nil: taken out), their roads built again, in one undo step called
	-- `name`; then says done (with how many).
	local function each(name: string, change: (any) -> any, done: string)
		ui.run(function()
			local list = Street.selected(Selection:Get())
			if #list == 0 then
				error("Select one you've placed first: press Pick Street Feature and click it, or select a whole road for all along it.", 0)
			end
			-- (`lost`: how many of them, and of others, aren't there any more as they now are, by why)
			local count, after, lost = 0, {}, {}
			ui.record(name, function()
				for _, entry in list do
					-- (as it now is: one built before may have built it again)
					local rec = RoadData.again(entry.rec)
					if not rec then
						error(string.format("'%s' was deleted while this was running, so nothing was changed.", entry.rec.model.Name), 0)
					end
					local kept, had = {}, {}
					local live, ctx = Street.live(rec.model), nil :: any
					for i, d in rec.street do
						local mine = entry.which[i] == true
						if mine then
							count += 1
							d = change(d)
							if d and d.kind == CulDeSac.KIND then
								-- (as big as it's now to be: see where one's placed)
								ctx = ctx or (select(2, roads()))(rec.id)
								local why = if ctx and not ctx.hp.closed
									then blocked(rec.id, ctx, if d.e == "start" then "start" else "finish", Street.settings(d.kind, d.set))
									else nil
								if why then
									error("The cul-de-sac can't be as big as that: " .. why .. ". Nothing was changed.", 0)
								end
							end
						end
						if d then
							table.insert(kept, d)
							had[#kept] = live[i] ~= nil
							if mine then
								table.insert(after, { id = rec.id, index = #kept })
							end
						end
					end
					ui.build(rec.points, {
						id = rec.id, model = rec.model, pivot = rec.pivot, settings = rec.settings, street = kept, check = function(built: any)
							for i, d in kept do
								local why = if had[i] then Street.outcome(built, i) else nil
								if why then
									local text = string.format("a %s: %s", Street.NOUN[d.kind], why)
									lost[text] = (lost[text] or 0) + 1
								end
							end
						end,
					})
				end
			end)
			-- (each still selected; those taken out: nothing is, not the roads they were in)
			show(after)
			local text = string.format(done, count)
			local most, n = nil :: string?, 0
			for why, k in lost do
				most, n = if not most or k > lost[most] then why else most, n + k
			end
			if most then
				text ..= string.format(" %d ha%s no room like that and isn't showing for now (%s): change the settings and apply them again, or Ctrl+Z.",
					n, if n == 1 then "s" else "ve", most)
			end
			ui.setStatus(text)
		end)
	end
	ui.modes.pickStreet = {
		click = function(hit: any)
			local recs, ctxOf = roads()
			local m = hit.Instance
			while m and m ~= workspace and not m:GetAttribute(Street.ATTR) do
				m = m.Parent
			end
			local id, index = roadOf(recs, hit.Instance), nil
			if m and m ~= workspace then
				index = m:GetAttribute(Street.ATTR)
			else
				-- (nothing of it takes a click, as a crosswalk painted on the road: the one lying there)
				index = if id then Street.lies(recs[id], ctxOf(id), hit.Position, Street.live(recs[id].model)) else nil
			end
			local d = if id and index and recs[id].street then recs[id].street[index] else nil
			if not d then
				local with = hit.Instance:FindFirstAncestor(Street.MODEL.Manhole) or hit.Instance:FindFirstAncestor(Street.MODEL["Storm Drain"])
				error(if with
					then "That one comes with its road (Along Roads is on for it): to change those, select the road and press Apply Manhole And "
						.. "Drain Settings To Selected Roads."
					else "That isn't a street feature: click a speed bump, crosswalk, manhole, drain, cul-de-sac or piece of furniture you've placed.", 0)
			end
			ui.setPlacing(nil)
			local set = Street.settings(d.kind, d.set)
			for k, v in set do
				S[k] = v
			end
			Config.save()
			if table.find(STREET.FURNITURE, d.kind) then
				S.FurniturePiece = d.kind
				Config.save()
				refresh({ "FurniturePiece" })
			end
			refresh(STREET.KEYS[d.kind])
			show({ { id = id, index = index } })
			ui.setStatus(string.format("Picked that %s: the settings here are its own now. Change them and press %s, or press Remove Selected "
				.. "Street Features to take it out.", Street.NOUN[d.kind], APPLY))
		end,
		ended = function()
			pick.Text = "Pick Street Feature (then click one)"
		end,
	}
	pick = ui.button("Pick Street Feature (then click one)", function()
		if ui.placing() == "pickStreet" then
			ui.setPlacing(nil)
			ui.setStatus("Stopped picking.")
			return
		end
		ui.setPlacing("pickStreet")
		pick.Text = "Stop Picking"
		ui.setStatus("Click a speed bump, crosswalk, manhole, drain, cul-de-sac or piece of furniture you've placed.")
	end)
	ui.button(APPLY, function()
		-- (as they are now: they can be changed in the frames a build gives Studio)
		local sets = {}
		for _, kinds in { Street.KINDS, Street.FURNITURE } do
			for _, kind in kinds do
				sets[kind] = Street.settings(kind, S)
			end
		end
		each("Apply Street Feature Settings", function(d: any): any
			d = table.clone(d)
			d.set = table.clone(sets[d.kind] or d.set)
			return d
		end, "Gave %d street feature(s) the settings here.")
	end)
	ui.button("Remove Selected Street Features", function()
		each("Remove Street Features", function(): any
			return nil
		end, "Took out %d street feature(s).")
	end)
	ui.note(
		"Each one you place keeps its own settings, and stays where it is when its road is built again, moved, carried on or split; none "
			.. "can be placed where another is. Pick "
			.. "Street Feature, then click one: it's selected and its settings show above. " .. APPLY .. " gives those selected the settings of "
			.. "their kind above; Remove takes them out. With a whole road selected, both go for all of them along it.",
		"Change or remove ones you've placed: pick one first, or select a whole road for all of its."
	)
end

return StreetTab
