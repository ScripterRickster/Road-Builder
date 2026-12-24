--[[
	TunnelTab: The panel's Tunnels tab (tunnelTab), built apart from buildPanel (at the type checker's budget): the Tunnel
	Type, where tunnels go and what's cleared out of their way, and the Tunnel Preview (see TunnelPreview); buttons making
	built roads tunnels (or not); tunnel templates (the built-in ones, your own saved from the panel, and custom tunnel
	models); each type's settings, shown for the type chosen; walkways, the middle support, portals, lights and fans;
	how tunnels look, and what their parts are named.
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)
local RoadData = require(script.Parent.RoadData)
local Examples = require(script.Parent.Examples)
local TunnelPreview = require(script.Parent.TunnelPreview)

local plugin = PluginRef.plugin
local S = Config.S
local DEFAULTS = Config.DEFAULTS
local save = Config.save
local PanelParts = Examples.PanelParts

-- where your own tunnel templates are kept (the plugin's settings): a list of { name, values }, in the order saved
local TEMPLATES_KEY = "RoadBuilder_TunnelTemplates_v1"

-- the choices each choice setting a template sets may take (a template saved before one was renamed falls back to its
-- default)
local CHOICES = {
	TunnelType = Config.TUNNEL_TYPES, TunnelWalkways = Config.TUNNEL_WALKWAYS, WalkwaySides = Config.WALKWAY_SIDES,
	MiddleSupport = Config.MIDDLE_SUPPORTS, GalleryOpenSide = Config.GALLERY_SIDES, PortalStyle = Config.PORTAL_STYLES,
	TunnelLights = Config.TUNNEL_LIGHTS, TunnelRockMaterial = Config.ROCK_MATERIALS,
}

local function savedTemplates(): { any }
	local list = plugin:GetSetting(TEMPLATES_KEY)
	local out = {}
	if type(list) == "table" then
		for _, t in list do
			if type(t) == "table" and type(t.name) == "string" and type(t.values) == "table" then
				table.insert(out, t)
			end
		end
	end
	return out
end

-- Every tunnel template: the built-in ones (Config.TUNNEL_PRESETS), then yours (own = true).
local function allTemplates(): { any }
	local list = {}
	for _, t in Config.TUNNEL_PRESETS do
		table.insert(list, { name = t.name, values = t.values })
	end
	for _, t in savedTemplates() do
		table.insert(list, { name = t.name, values = t.values, own = true })
	end
	return list
end

-- The settings a tunnel template's values give (each of Config.TUNNEL_KEYS: its value, or its default where it names
-- none or one of the wrong kind).
local function templateSettings(values: any): { [string]: any }
	local out = {}
	for _, k in Config.TUNNEL_KEYS do
		local v = values[k]
		if v == nil or type(v) ~= type(DEFAULTS[k]) or (CHOICES[k] and not table.find(CHOICES[k], v)) then
			v = DEFAULTS[k]
		end
		out[k] = if type(v) == "table" then table.clone(v) else v
	end
	return out
end

-- The Tunnels tab, laid out on the tab open (see tabs.open) with ui's field makers and actions (section, note, row,
-- control, button, choiceField, numberField, toggleField, textField, materialField, colorField, templateButton, list (a
-- dropdown, see pickers.list), refreshField, run, setStatus). Returns { show }: show() shows the settings of the Tunnel
-- Type chosen (and hides the rest).
local function tunnelTab(ui: any): any
	local tab: any = {}
	local sections: any = {}
	local refreshField = ui.refreshField

	ui.section("Tunnels")
	ui.choiceField("Tunnel Type", "TunnelType", Config.TUNNEL_TYPES, function()
		tab.show()
	end)
	ui.toggleField("Auto Tunnels (where covered)", "AutoTunnels")
	ui.choiceField("Detect", "TunnelDetect", Config.TUNNEL_DETECTS)
	ui.numberField("Min Cover (over the roof)", "TunnelMinCover", 0, 500)
	ui.numberField("Min Tunnel Length", "TunnelMinLength", 8, 5000)
	ui.toggleField("Clear Terrain", "ClearTerrain")
	ui.choiceField("Parts In The Way", "TunnelParts", Config.TUNNEL_PART_MODES)
	ui.numberField("Tunnel Clearance (over the road)", "TunnelClearance", 4, 500)
	ui.note(
		"A tunnel runs round a road (a Generated road). Build: Tunnel (Build tab) builds one: place its points like a "
			.. "road's, and the whole road is a tunnel. Auto Tunnels (off by default) gives every road you build a tunnel "
			.. "wherever something lies over it (Detect: the terrain, parts, or both) at least Min Cover deep over the "
			.. "tunnel's roof, for Min Tunnel Length or more, with a portal at each end. Where something only stands in "
			.. "the road's way (the slope before a portal, a ridge too short for a tunnel), it runs through a cut instead, "
			.. "its sides sloping back. Tunnels stop short of intersections and where ramps leave or join.",
		"Build: Tunnel makes a road a tunnel all along; Auto Tunnels adds one wherever something lies over a road."
	)
	ui.note(
		"Clear Terrain (on by default): the terrain inside a tunnel and in its cuts is carved out (a little past the "
			.. "lining, so none shows through). Parts In The Way: Cut Out (the default) cuts the tunnel's shape out of each "
			.. "part in its way with solid modeling (what's left of it takes its place, keeping its name, look, attributes, "
			.. "tags and what's in it; a part solid modeling can't cut, or with nothing left of it, is taken away where it "
			.. "reaches into the tunnel); Remove takes away the parts reaching into its inside; Keep leaves them. "
			.. "Parts that are fully see-through, characters' and the plugin's own are never touched. Undo puts the terrain "
			.. "and the parts back. Tunnel Clearance: how high over the road it keeps clear (lights and fans hang higher), "
			.. "8 studs over walkways.",
		"What's cleared out of a tunnel's way, and how high over the road it keeps clear."
	)
	ui.button("Show Tunnel Preview", function()
		if not Config.Previews.on then
			ui.setStatus("Preview windows are off: turn Preview Windows on (Advanced tab) to see the Tunnel Preview.")
			return
		end
		TunnelPreview.show(nil, nil, true, true)
		TunnelPreview.pin()
	end)
	ui.note(
		"Tunnel Preview: a window showing a sample tunnel (a straight road 120 studs long, a tunnel all along) as these "
			.. "settings build one, kept up to date as they change. Pointing at a choice in a tunnel list (Tunnel Type, "
			.. "Portal Style, ...) or at a template in Template shows that one instead; opening such a list opens the "
			.. "window. Drag in it to turn the tunnel, scroll to zoom.",
		"A 3D preview of these settings; point at a choice or template to see that one."
	)
	-- each selected road rebuilt with its own settings, changed by change(its settings); says `done` (with how many)
	local function rebuildSelected(change: (any) -> (), done: string)
		RoadData.rebuildSelected(ui, change, done, "tunnels are built round Generated roads.", "Both")
	end
	-- (the panel's tunnel settings onto a road's)
	local function panelTunnel(set: any)
		for _, k in Config.TUNNEL_KEYS do
			set[k] = if type(S[k]) == "table" then table.clone(S[k]) else S[k]
		end
		for _, k in {
			"AutoTunnels", "TunnelDetect", "TunnelMinCover", "TunnelMinLength", "ClearTerrain", "TunnelParts", "TunnelClearance",
			"TunnelsAs",
		} do
			set[k] = S[k]
		end
		for _, r in Config.TUNNEL_ROLES do
			set[r.key] = S[r.key]
		end
	end
	ui.button("Make Selected Roads Tunnels", function()
		rebuildSelected(function(set: any)
			panelTunnel(set)
			set.TunnelWhole, set.BridgeWhole = true, false
		end, "Made %d road(s) tunnels all along, with the panel's tunnel settings.")
	end)
	ui.button("Apply Tunnel Settings To Selected Roads", function()
		rebuildSelected(panelTunnel, "Rebuilt %d road(s) with the panel's tunnel settings.")
	end)
	ui.button("Remove Tunnels From Selected Roads", function()
		rebuildSelected(function(set: any)
			set.TunnelWhole, set.AutoTunnels = false, false
		end, "Rebuilt %d road(s) without tunnels.")
	end)
	ui.note(
		"Make Selected Roads Tunnels: the selected roads (any part of each) become tunnels all along, with the panel's "
			.. "tunnel settings; Apply Tunnel Settings To Selected Roads: they take the panel's tunnel settings (Auto "
			.. "Tunnels too), staying tunnels all along if they were; Remove Tunnels From Selected Roads: no tunnel, Auto "
			.. "Tunnels off (the terrain and parts cleared stay cleared: Undo the build that cleared them to put them back). "
			.. "Railway tracks selected take part too. Everything else stays as each was built.",
		"Make selected roads tunnels, give them these tunnel settings, or take their tunnels away."
	)

	ui.section("Tunnel Templates")
	-- (the template picked, by its place in allTemplates; each listed by its name, yours marked)
	local pick = 1
	local picker = ui.control(ui.row("Template"), "TextButton")
	local function label(t: any): string
		return t.name .. (if t.own then " (yours)" else "")
	end
	local function labels(): { string }
		local out = {}
		for i, t in allTemplates() do
			out[i] = label(t)
		end
		return out
	end
	local function showPick()
		local list = allTemplates()
		pick = math.clamp(pick, 1, math.max(#list, 1))
		local t = list[pick]
		picker.Text = if t then label(t) else "(none)"
	end
	-- (each shown in the Tunnel Preview as the mouse passes over it, the window closed with the list where opening the
	-- list opened it)
	local function preview(name: string)
		local t = allTemplates()[table.find(labels(), name) or 0]
		if t then
			TunnelPreview.show(templateSettings(t.values), "Template: " .. label(t))
		end
	end
	local openedIt = false
	ui.list(picker, {
		names = labels,
		get = function(): string
			local t = allTemplates()[pick]
			return if t then label(t) else ""
		end,
		set = function(name: string)
			pick = table.find(labels(), name) or pick
			showPick()
			preview(name)
		end,
		hover = preview,
		leave = function()
			TunnelPreview.show()
		end,
		opened = function()
			openedIt = not TunnelPreview.isOpen()
			TunnelPreview.show(nil, nil, true)
		end,
		closed = function()
			if openedIt then
				TunnelPreview.close()
			end
			openedIt = false
		end,
	})
	showPick()
	ui.button("Apply Tunnel Template", function()
		ui.run(function()
			local t = allTemplates()[pick]
			if not t then
				error("No tunnel template to apply.", 0)
			end
			for k, v in templateSettings(t.values) do
				S[k] = v
			end
			save()
			for _, k in Config.TUNNEL_KEYS do
				if refreshField[k] then
					refreshField[k]()
				end
			end
			tab.show()
			ui.setStatus(string.format("Tunnel template '%s': the panel has its tunnel settings now (Tunnel Type %s). Build a "
				.. "tunnel (Build: Tunnel), or press Apply Tunnel Settings To Selected Roads, to build with them.", t.name,
				S.TunnelType))
		end)
	end)
	local nameBox = ui.control(ui.row("New Template Name"), "TextBox")
	nameBox.Text = ""
	nameBox.PlaceholderText = "My Tunnel"
	ui.button("Save Tunnel As Template", function()
		ui.run(function()
			local name = nameBox.Text:match("^%s*(.-)%s*$") or ""
			if name == "" then
				error("Type a name for the template in New Template Name first.", 0)
			end
			for _, t in Config.TUNNEL_PRESETS do
				if t.name == name then
					error(string.format("'%s' is a built-in template's name: pick another.", name), 0)
				end
			end
			local list = savedTemplates()
			local values = templateSettings(S)
			local kept = false
			for _, t in list do
				if t.name == name then
					t.values, kept = values, true
				end
			end
			if not kept then
				table.insert(list, { name = name, values = values })
			end
			plugin:SetSetting(TEMPLATES_KEY, list)
			for i, t in allTemplates() do
				if t.own and t.name == name then
					pick = i
				end
			end
			showPick()
			ui.setStatus(string.format("%s tunnel template '%s' (Tunnel Type %s): pick it in Template and press Apply Tunnel "
				.. "Template to use it again, in any place.", if kept then "Updated your" else "Saved your", name, S.TunnelType))
		end)
	end)
	ui.button("Delete Tunnel Template", function()
		ui.run(function()
			local t = allTemplates()[pick]
			if not (t and t.own) then
				error("Only templates you saved can be deleted: pick one of yours (marked yours) in Template first.", 0)
			end
			local list = savedTemplates()
			for i = #list, 1, -1 do
				if list[i].name == t.name then
					table.remove(list, i)
				end
			end
			plugin:SetSetting(TEMPLATES_KEY, list)
			showPick()
			ui.setStatus(string.format("Deleted your tunnel template '%s'.", t.name))
		end)
	end)
	ui.templateButton("Tunnel", "Custom Tunnel", function(inst: any): boolean
		return inst:IsA("Model") or inst:IsA("BasePart")
	end, function()
		S.TunnelType = "Custom"
		save()
		refreshField.TunnelType()
		tab.show()
	end)
	ui.button("Insert Example Tunnel Template", function()
		ui.run(function()
			ui.setStatus(PanelParts.insert("Tunnel"))
		end)
	end)
	ui.note(
		"Tunnel templates fill in every tunnel setting below at once: pick one in Template (pointing at one shows it in the "
			.. "Tunnel Preview) and press Apply Tunnel Template. The built-in ones show each type at its best (a highway's "
			.. "box tunnel with jet fans, a double-arch tunnel, a bored tunnel, a rockfall gallery, ...); Save Tunnel As "
			.. "Template keeps the panel's tunnel settings as a template of your own under New Template Name (saving under a "
			.. "name you've used updates it), kept with the plugin for every place, and Delete Tunnel Template deletes the "
			.. "one picked (only your own). A custom tunnel is a model of your own: select it and press Use Selected As "
			.. "Custom Tunnel (Tunnel Type becomes Custom). Its pivot sits on the road's surface at its middle, facing along "
			.. "the road (as a road template's). Its Section (a Model, Folder or part in it) is swept along the tunnel: parts "
			.. "its whole length stretch along each straight run, shorter parts and nested Models repeat every its length "
			.. "(RoadSpacing attribute to change; RoadMode = Ignore leaves a part out). Its Portal stands at each end (turned "
			.. "round at the far end) as it sits in the template; a model with neither is all Section. What's cleared for it "
			.. "is the box round it. Insert Example Tunnel Template puts a working one in the Workspace, its parts labelled.",
		"Templates fill in every tunnel setting at once; save your own, or use your own model (Custom)."
	)

	ui.section("Shape And Lining")
	ui.numberField("Lining Thickness", "LiningThickness", 0.25, 50)
	ui.numberField("Wall Gap (past the road's edge)", "TunnelWallGap", 0, 50)
	ui.note(
		"Every tunnel is fitted round its road: wide enough for the road and what's beside it, tall enough for Tunnel "
			.. "Clearance over its lanes. Its lining is Lining Thickness thick (Lining look, Tunnel Looks). Where nothing "
			.. "walks beside the road, its walls stand Wall Gap past the road's edge, a low kerb between; walkways (and the "
			.. "road's own sidewalks) reach right to the wall. Box: upright walls under a flat roof (cut and cover); Arch: "
			.. "upright walls under a round roof; Horseshoe: walls curving in to the floor under a round crown (a mountain "
			.. "tunnel's); Circular: a bored tube, the road across it (the floor beside the road out to the tube); Gallery: "
			.. "a roof on a wall at the hill side and columns at the other, open; Rock: no lining, the terrain carved out "
			.. "round it; Custom: your own model (see Tunnel Templates).",
		"How thick the lining is, and how far the walls stand past the road."
	)
	sections.arch = ui.section("Arch")
	ui.numberField("Arch Rise (0 = half circle)", "TunnelArchRise", 0, 500)
	ui.note(
		"An arch's (or rock tunnel's) roof rises Arch Rise over the tops of its walls (0: a half circle, as high as half "
			.. "its width; lower: a flatter arch, its walls taller to keep the clearance).",
		"How high an arch's roof rises over its walls (0: a half circle)."
	)
	sections.gallery = ui.section("Gallery")
	ui.choiceField("Gallery Open Side", "GalleryOpenSide", Config.GALLERY_SIDES)
	ui.numberField("Column Spacing", "ColumnSpacing", 2, 500)
	ui.note(
		"A gallery (a rockfall or avalanche shelter) has a roof on a wall at the hill side and on columns (Pillar Width "
			.. "wide, every Column Spacing) at the other, open: Gallery Open Side Left or Right (as the road runs), or Auto: "
			.. "with Auto Tunnels, the side less stands in the way of (else the right).",
		"Which side of a gallery is open, and how far apart its columns stand."
	)
	sections.rock = ui.section("Rock")
	ui.choiceField("Rock Material (terrain)", "TunnelRockMaterial", Config.ROCK_MATERIALS)
	ui.note(
		"A rock tunnel has no lining: it's carved out of the terrain (Clear Terrain), arched as an Arch tunnel is, its "
			.. "faces left in Rock Material (a terrain material; As Is: as they were). With Middle Support, the rock is left "
			.. "standing between two vaults: a wall all along, or pillars (terrain is made of 4-stud cells: give them a "
			.. "Pillar Width of 8 or more to stand clear). Walkways, lights and fans are built in it as in any tunnel.",
		"A tunnel carved out of the terrain, its faces in a rock material."
	)

	ui.section("Walkways")
	ui.choiceField("Walkways", "TunnelWalkways", Config.TUNNEL_WALKWAYS)
	ui.choiceField("Walkway Sides", "WalkwaySides", Config.WALKWAY_SIDES)
	ui.numberField("Walkway Width", "WalkwayWidth", 0.5, 50)
	ui.numberField("Walkway Height (over the road)", "WalkwayHeight", 0.1, 20)
	ui.toggleField("Walkway Railings", "WalkwayRailings")
	ui.numberField("Railing Height", "RailingHeight", 0.5, 20)
	ui.note(
		"Walkways: Road's Sidewalks, the road's own sidewalks (Sidewalks tab) run through the tunnel as they are; Raised "
			.. "Walkways, the tunnel's own walkways (Walkway Sides: Both, Left or Right) Walkway Width wide and Walkway Height "
			.. "over the road, against the walls, with railings (Railing Height tall) along their road side, take the place "
			.. "of the road's sidewalks inside it; None, nothing beside the road (the road's sidewalks, and edge barriers on "
			.. "them, stop at the portals). Not for a custom tunnel.",
		"The road's sidewalks, raised walkways of the tunnel's own, or none."
	)

	ui.section("Middle Support")
	ui.choiceField("Middle Support", "MiddleSupport", Config.MIDDLE_SUPPORTS)
	ui.numberField("Pillar Spacing", "PillarSpacing", 2, 500)
	ui.numberField("Pillar Width", "PillarWidth", 0.5, 50)
	ui.note(
		"Down the middle of the road (the middle of its median: give the road a median as wide, Median tab), pillars "
			.. "Pillar Width wide every Pillar Spacing under a beam, or a Wall, up to the roof: an arch tunnel's then has two "
			.. "vaults springing from it (a double-arch tunnel), a rock tunnel's the rock left standing between its two. "
			.. "Pillar Width is a gallery's columns' width too.",
		"Pillars or a wall down the middle of the road."
	)

	ui.section("Portals")
	ui.choiceField("Portal Style", "PortalStyle", Config.PORTAL_STYLES)
	ui.numberField("Portal Length", "PortalLength", 0, 500)
	ui.note(
		"At each end of a tunnel: Headwall, a wall square to the road round the opening, 3 studs past the lining each "
			.. "side and over it, with a coping (Portal look); Hood, the lining run Portal Length on out of the hill, a frame "
			.. "round its mouth; Bevelled, the lining run on out of the hill and cut back on a slant (Portal Length at the "
			.. "floor, nothing at the top); None, the lining ends where the cover over it does.",
		"A headwall, a hood, a bevelled end, or nothing at each end."
	)

	ui.section("Lights And Fans")
	ui.choiceField("Lights", "TunnelLights", Config.TUNNEL_LIGHTS)
	ui.numberField("Light Spacing", "LightSpacing", 2, 500)
	ui.colorField("Light Color", "LightColor")
	ui.toggleField("Light Objects (SurfaceLights)", "LightObjects")
	ui.numberField("Light Brightness", "LightBrightness", 0, 100)
	ui.numberField("Light Range", "LightRange", 0, 60)
	ui.toggleField("Jet Fans", "JetFans")
	ui.numberField("Fan Spacing", "FanSpacing", 10, 2000)
	ui.note(
		"Lights (glowing Neon in Light Color) every Light Spacing: on the Ceiling over each direction's lanes, or on the "
			.. "Walls each side; None for none. Light Objects (off by default) puts a SurfaceLight in each, shining into the "
			.. "tunnel (Light Brightness, Light Range): real light, at a cost on slow computers with many of them. Jet Fans: "
			.. "a pair of fans over each direction's lanes every Fan Spacing (none in a tunnel shorter than that), hung under "
			.. "the ceiling over the clearance (Fixture look).",
		"Lights on the ceiling or walls (real SurfaceLights with Light Objects), and jet fans."
	)

	ui.section("Tunnel Looks")
	ui.materialField("Lining Material", "TunnelLiningMaterial", Config.TUNNEL_MATERIALS)
	ui.colorField("Lining Color", "TunnelLiningColor")
	ui.toggleField("Wall Tiles", "WallTiles")
	ui.numberField("Tile Height", "TileHeight", 0.5, 100)
	ui.materialField("Tile Material", "TunnelTileMaterial", Config.TUNNEL_MATERIALS)
	ui.colorField("Tile Color", "TunnelTileColor")
	ui.materialField("Portal Material", "PortalMaterial", Config.TUNNEL_MATERIALS)
	ui.colorField("Portal Color", "PortalColor")
	ui.materialField("Walkway Material", "WalkwayMaterial", Config.TUNNEL_MATERIALS)
	ui.colorField("Walkway Color", "WalkwayColor")
	ui.materialField("Railing Material", "RailingMaterial", Config.TUNNEL_MATERIALS)
	ui.colorField("Railing Color", "RailingColor")
	ui.materialField("Pillar Material", "TunnelPillarMaterial", Config.TUNNEL_MATERIALS)
	ui.colorField("Pillar Color", "TunnelPillarColor")
	ui.materialField("Fixture Material", "FixtureMaterial", Config.TUNNEL_MATERIALS)
	ui.colorField("Fixture Color", "FixtureColor")
	ui.note(
		"Lining: the walls, roof and the kerbs beside the road. Wall Tiles (on by default): tiles on the walls from the "
			.. "floor up to Tile Height, in their own look. Portal: headwalls, hoods and bevels. Pillar: the middle support, "
			.. "a gallery's columns and beams. Fixture: jet fans. Tunnels As (Unions / MeshParts tab) sets what tunnels are "
			.. "built from.",
		"The look of each part of a tunnel."
	)

	ui.section("Tunnel Part Names")
	for _, r in Config.TUNNEL_ROLES do
		ui.textField(r.role .. " Parts", r.key, r.default)
	end
	ui.button("Reset Tunnel Part Names", function()
		for _, r in Config.TUNNEL_ROLES do
			S[r.key] = r.default
			if refreshField[r.key] then
				refreshField[r.key]()
			end
		end
		save()
		ui.setStatus("Tunnel part names are back to their defaults (TunnelWall, TunnelRoof, ...).")
	end)
	ui.note(
		"What each kind of tunnel part is named, for a game's scripts that look for them by name (turning lights on at "
			.. "night, say): Wall (walls, and a tube's lower half), Roof, Floor (kerbs beside the road), Tile, Portal, Walkway, "
			.. "Railing, Pillar (the middle support, a gallery's columns and beams), Light and Fan. Left empty, a part takes "
			.. "its default name. Roads built take the names they were built with; rebuild them (Apply Tunnel Settings To "
			.. "Selected Roads) to rename theirs.",
		"What each kind of tunnel part is named (for scripts that find them by name)."
	)

	function tab.show()
		local kind = S.TunnelType
		sections.arch.Visible = kind == "Arch" or kind == "Rock"
		sections.gallery.Visible = kind == "Gallery"
		sections.rock.Visible = kind == "Rock"
	end
	tab.show()
	return tab
end

return {
	tunnelTab = tunnelTab,
	TEMPLATES_KEY = TEMPLATES_KEY,
}
