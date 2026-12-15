--[[
	BridgeTab: The panel's Bridges tab (bridgeTab), built apart from buildPanel (at the type checker's budget): the Bridge
	Type and where bridges go, and the Bridge Preview (see BridgePreview); buttons making built roads bridges (or not);
	bridge templates (the built-in ones, your own saved from the panel, and custom bridge models); each type's settings,
	shown for the type chosen; and how bridges look.
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)
local RoadData = require(script.Parent.RoadData)
local Examples = require(script.Parent.Examples)
local BridgePreview = require(script.Parent.BridgePreview)

local plugin = PluginRef.plugin
local Selection = Config.Selection
local S = Config.S
local DEFAULTS = Config.DEFAULTS
local save = Config.save
local ID_ATTR = RoadData.ID_ATTR
local readRoad = RoadData.readRoad
local settingsSnapshot = RoadData.settingsSnapshot
local PanelParts = Examples.PanelParts

-- where your own bridge templates are kept (the plugin's settings): a list of { name, values }, in the order saved
local TEMPLATES_KEY = "RoadBuilder_BridgeTemplates_v1"

-- the choices each choice setting a template sets may take (a template saved before one was renamed falls back to its
-- default)
local CHOICES = {
	BridgeType = Config.BRIDGE_TYPES, DeckStyle = Config.DECK_STYLES, PierStyle = Config.PIER_STYLES,
	TrussPosition = Config.TRUSS_POSITIONS, TrussPattern = Config.TRUSS_PATTERNS, ArchStyle = Config.ARCH_STYLES,
	PylonStyle = Config.PYLON_STYLES, StayArrangement = Config.STAY_ARRANGEMENTS, TowerStyle = Config.TOWER_STYLES,
	SuspensionLayout = Config.SUSPENSION_LAYOUTS, HangerStyle = Config.HANGER_STYLES,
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

-- Every bridge template: the built-in ones (Config.BRIDGE_PRESETS), then yours (own = true).
local function allTemplates(): { any }
	local list = {}
	for _, t in Config.BRIDGE_PRESETS do
		table.insert(list, { name = t.name, values = t.values })
	end
	for _, t in savedTemplates() do
		table.insert(list, { name = t.name, values = t.values, own = true })
	end
	return list
end

-- The settings a bridge template's values give (each of Config.BRIDGE_KEYS: its value, or its default where it names
-- none or one of the wrong kind).
local function templateSettings(values: any): { [string]: any }
	local out = {}
	for _, k in Config.BRIDGE_KEYS do
		local v = values[k]
		if v == nil or type(v) ~= type(DEFAULTS[k]) or (CHOICES[k] and not table.find(CHOICES[k], v)) then
			v = DEFAULTS[k]
		end
		out[k] = if type(v) == "table" then table.clone(v) else v
	end
	return out
end

-- The Bridges tab, laid out on the tab open (see tabs.open) with ui's field makers and actions (section, note, row,
-- control, button, choiceField, numberField, toggleField, materialField, colorField, templateButton, list (a dropdown,
-- see pickers.list), refreshField, run, setStatus, status, build). Returns { show }: show() shows the settings of the
-- Bridge Type chosen (and hides the rest).
local function bridgeTab(ui: any): any
	local tab: any = {}
	local sections: any = {}
	local refreshField = ui.refreshField

	ui.section("Bridges")
	ui.choiceField("Bridge Type", "BridgeType", Config.BRIDGE_TYPES, function()
		tab.show()
	end)
	ui.toggleField("Auto Bridges (where raised)", "AutoBridges")
	ui.numberField("Auto Bridge Clearance (studs)", "BridgeClearance", 0.5, 1000)
	ui.numberField("Clearance Over Road (studs)", "OverheadClearance", 2, 500)
	ui.note(
		"A bridge carries a road (a Generated road) over the ground. Build: Bridge (Build tab) builds one: place its "
			.. "points like a road's (starting or ending on a road's end carries that road on, end to end), and the whole "
			.. "road is a bridge. Auto Bridges (off by default) gives every road you build a bridge wherever its bottom "
			.. "runs Auto Bridge Clearance or more over the ground (or a road) below, on out to where it comes back down "
			.. "to it. Bridges stop short of intersections; piers and towers stand on the ground below (moved along the "
			.. "road off any road under them), and an abutment closes each end. Bridge Type: Beam (girders on piers), "
			.. "Truss, Arch, Suspension, Cable-Stayed, Cantilever, or Custom (a bridge model of your own, see Bridge "
			.. "Templates). Each type's settings show below it.",
		"Build: Bridge makes a road a bridge all along; Auto Bridges adds one wherever a road runs high."
	)
	ui.note(
		"Clearance Over Road: how high over the road a bridge keeps clear for traffic (17 by default). Nothing of it "
			.. "over the road comes lower: a through truss's or arch's bracing is left out where it would, towers stand "
			.. "taller and their beams higher, and leaning pylon legs and a cable-stayed bridge's stays keep out past the "
			.. "road's edges up to that height. Over a sidewalk, nothing comes lower than 8 studs (or that, where less).",
		"How high over the road nothing of a bridge comes (bracing, beams, stays)."
	)
	ui.button("Show Bridge Preview", function()
		if not Config.Previews.on then
			ui.setStatus("Preview windows are off: turn Preview Windows on (Advanced tab) to see the Bridge Preview.")
			return
		end
		BridgePreview.show(nil, nil, true, true)
		BridgePreview.pin()
	end)
	ui.note(
		"Bridge Preview: a window showing a sample bridge (a straight road 400 studs long, 40 over flat ground) as these "
			.. "settings build one, kept up to date as they change (a choice of two, as Hanger Style, shows there as it's "
			.. "switched). Pointing at a choice in a bridge list (Bridge Type, "
			.. "Tower Style, Pylon Style, ...) or at a template in Template shows that one instead; opening such a list "
			.. "opens the window. Drag in it to turn the bridge, scroll to zoom. (Its cables are parts, as ropes don't show "
			.. "there.) Preview Windows (Advanced tab) turns it off on a computer whose graphics struggle with it.",
		"A 3D preview of these settings; point at a choice or template to see that one."
	)
	-- the built roads selected (any part of one), not ramps or roundabouts
	local function selectedRoads(): { any }
		local found, seen = {}, {}
		for _, o in Selection:Get() do
			local m = o
			while m and m ~= workspace and not (m:IsA("Model") and m:GetAttribute(ID_ATTR)) do
				m = m.Parent
			end
			if m and m ~= workspace and not seen[m] then
				seen[m] = true
				local rec = readRoad(m)
				if rec and not rec.ramp and not rec.roundabout and #rec.points >= 2 then
					table.insert(found, rec)
				end
			end
		end
		return found
	end
	-- each selected road rebuilt with its own settings, changed by change(its settings); says `done` (with how many)
	local function rebuildSelected(change: (any) -> (), done: string)
		ui.run(function()
			local list = selectedRoads()
			if #list == 0 then
				error("Select a built road (any part of one; not a ramp or roundabout) first.", 0)
			end
			for _, rec in list do
				if (rec.settings.Style or DEFAULTS.Style) ~= "Generated" then
					error(string.format("'%s' is a Model Template road: bridges are built under Generated roads.", rec.model.Name), 0)
				end
			end
			for _, rec in list do
				local set = table.clone(rec.settings)
				change(set)
				ui.build(rec.points, { id = rec.id, model = rec.model, settings = set, panel = settingsSnapshot() })
			end
			ui.setStatus(string.format(done, #list) .. " " .. ui.status())
		end)
	end
	-- (the panel's bridge settings onto a road's)
	local function panelBridge(set: any)
		for _, k in Config.BRIDGE_KEYS do
			set[k] = if type(S[k]) == "table" then table.clone(S[k]) else S[k]
		end
		set.AutoBridges, set.BridgeClearance, set.BridgesAs = S.AutoBridges, S.BridgeClearance, S.BridgesAs
		set.OverheadClearance, set.CablesAs = S.OverheadClearance, S.CablesAs
	end
	ui.button("Make Selected Roads Bridges", function()
		rebuildSelected(function(set: any)
			panelBridge(set)
			set.BridgeWhole = true
		end, "Made %d road(s) bridges all along, with the panel's bridge settings.")
	end)
	ui.button("Apply Bridge Settings To Selected Roads", function()
		rebuildSelected(panelBridge, "Rebuilt %d road(s) with the panel's bridge settings.")
	end)
	ui.button("Remove Bridges From Selected Roads", function()
		rebuildSelected(function(set: any)
			set.BridgeWhole, set.AutoBridges = false, false
		end, "Rebuilt %d road(s) without bridges.")
	end)
	ui.note(
		"Make Selected Roads Bridges: the selected roads (any part of each) become bridges all along, with the panel's "
			.. "bridge settings; Apply Bridge Settings To Selected Roads: they take the panel's bridge settings (Auto "
			.. "Bridges too), staying bridges all along if they were; Remove Bridges From Selected Roads: no bridge, "
			.. "Auto Bridges off. Everything else stays as each was built.",
		"Make selected roads bridges, give them these bridge settings, or take their bridges away."
	)

	ui.section("Bridge Templates")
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
	-- (each shown in the Bridge Preview as the mouse passes over it, the window closed with the list where opening the
	-- list opened it)
	local function preview(name: string)
		local t = allTemplates()[table.find(labels(), name) or 0]
		if t then
			BridgePreview.show(templateSettings(t.values), "Template: " .. label(t))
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
			BridgePreview.show()
		end,
		opened = function()
			openedIt = not BridgePreview.isOpen()
			BridgePreview.show(nil, nil, true)
		end,
		closed = function()
			if openedIt then
				BridgePreview.close()
			end
			openedIt = false
		end,
	})
	showPick()
	ui.button("Apply Bridge Template", function()
		ui.run(function()
			local t = allTemplates()[pick]
			if not t then
				error("No bridge template to apply.", 0)
			end
			for k, v in templateSettings(t.values) do
				S[k] = v
			end
			save()
			for _, k in Config.BRIDGE_KEYS do
				if refreshField[k] then
					refreshField[k]()
				end
			end
			tab.show()
			ui.setStatus(string.format("Bridge template '%s': the panel has its bridge settings now (Bridge Type %s). Build a "
				.. "bridge (Build: Bridge), or press Apply Bridge Settings To Selected Roads, to build with them.", t.name,
				S.BridgeType))
		end)
	end)
	local nameBox = ui.control(ui.row("New Template Name"), "TextBox")
	nameBox.Text = ""
	nameBox.PlaceholderText = "My Bridge"
	ui.button("Save Bridge As Template", function()
		ui.run(function()
			local name = nameBox.Text:match("^%s*(.-)%s*$") or ""
			if name == "" then
				error("Type a name for the template in New Template Name first.", 0)
			end
			for _, t in Config.BRIDGE_PRESETS do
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
			ui.setStatus(string.format("%s bridge template '%s' (Bridge Type %s): pick it in Template and press Apply Bridge "
				.. "Template to use it again, in any place.", if kept then "Updated your" else "Saved your", name, S.BridgeType))
		end)
	end)
	ui.button("Delete Bridge Template", function()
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
			ui.setStatus(string.format("Deleted your bridge template '%s'.", t.name))
		end)
	end)
	ui.templateButton("Bridge", "Custom Bridge", function(inst: any): boolean
		return inst:IsA("Model") or inst:IsA("BasePart")
	end, function()
		S.BridgeType = "Custom"
		save()
		refreshField.BridgeType()
		tab.show()
	end)
	ui.button("Insert Example Bridge Template", function()
		ui.run(function()
			ui.setStatus(PanelParts.insert("Bridge"))
		end)
	end)
	ui.note(
		"Bridge templates fill in every bridge setting below at once: pick one in Template (pointing at one shows it in "
			.. "the Bridge Preview) and press Apply Bridge Template. The built-in ones show each type at its best (Golden Gate Style, a "
			.. "railway truss, a stone viaduct, ...); Save Bridge As Template keeps the panel's bridge settings as a template "
			.. "of your own under New Template Name (saving under a name you've used updates it), kept with the plugin for "
			.. "every place, and Delete Bridge Template deletes the one picked (only your own). A custom bridge is a model of "
			.. "your own: select it and press Use Selected As Custom Bridge (Bridge Type becomes Custom). Its pivot sits on "
			.. "the road's surface at its middle, facing along the road (as a road template's). Its Span (a Model, Folder "
			.. "or part in it) is swept along the bridge: parts its whole length stretch along each straight run, shorter "
			.. "parts and nested Models repeat every its length (RoadSpacing attribute to change; RoadMode = Ignore leaves "
			.. "a part out). Its Pier stands every Pier Spacing, its Tower at each end of the Main Span and its Abutment at "
			.. "each end of the bridge (turned round at the far end), each placed as it sits in the template, the parts "
			.. "reaching down to its lowest point stretched down to the ground. Without a Pier or Abutment of its own the "
			.. "bridge has the usual ones (Pier Style); a model with none of these four is all Span. Insert Example Bridge "
			.. "Template puts a working one in the Workspace, its parts labelled, to look at or copy.",
		"Templates fill in every bridge setting at once; save your own, or use your own model (Custom)."
	)

	ui.section("Deck And Piers")
	ui.choiceField("Deck Style", "DeckStyle", Config.DECK_STYLES)
	ui.numberField("Deck Depth (under the road)", "DeckDepth", 0.5, 100)
	ui.choiceField("Pier Style", "PierStyle", Config.PIER_STYLES)
	ui.numberField("Pier Spacing", "PierSpacing", 8, 2000)
	ui.numberField("Pier Width", "PierWidth", 0.5, 100)
	ui.note(
		"Every bridge has a deck under the road (and its platform): Box Girder (one girder narrower than the deck), "
			.. "I-Beams (steel girders about every 7 studs across) or Slab, Deck Depth deep, one part each per straight "
			.. "run of road. Under a road without a platform (Platform tab), a box girder or I-beams hang from a slab all "
			.. "across the deck (out under the sidewalks, a third of Deck Depth deep), so the road and its lanes never "
			.. "show from below as a thin sheet. Piers stand every Pier Spacing, Pier Width thick: Hammerhead (one "
			.. "column under a cap as wide as the deck), Twin Columns, Round Columns or Wall, each on a footing, down to "
			.. "the ground; None for none. A truss bridge has a truss span between each two piers; a viaduct an arch.",
		"The deck under the road (its style and depth) and the piers holding it up."
	)

	sections.truss = ui.section("Truss")
	ui.choiceField("Truss Position", "TrussPosition", Config.TRUSS_POSITIONS)
	ui.choiceField("Truss Pattern", "TrussPattern", Config.TRUSS_PATTERNS)
	ui.numberField("Truss Height", "TrussHeight", 3, 500)
	ui.numberField("Panel Length", "TrussPanel", 2, 200)
	ui.numberField("Member Width", "MemberWidth", 0.2, 20)
	ui.note(
		"A truss stands each side of the deck (Through: over it, braced across the top wherever that clears traffic, 17 "
			.. "studs up; Pony: lower, never braced over the road) or under it (Deck), Truss Height tall, in panels about "
			.. "Panel Length long, of members Member Width thick. Warren: diagonals alternating; Warren With Verticals: "
			.. "with posts too; Pratt: posts, diagonals sloping down toward the middle; Howe: sloping up toward it.",
		"A truss beside the deck (or under it): its position, pattern and size."
	)
	sections.cantilever = ui.section("Cantilever")
	ui.numberField("Cantilever Height", "CantileverHeight", 3, 1000)
	ui.numberField("Main Span (% of the bridge)", "MainSpan", 20, 100)
	ui.note(
		"A cantilever bridge is one long truss (the Truss settings above), Cantilever Height tall over its two main piers, "
			.. "Main Span apart, and Truss Height at its ends and over the middle of the main span (its suspended span).",
		"One long truss, tallest over its two main piers."
	)
	sections.arch = ui.section("Arch")
	ui.choiceField("Arch Style", "ArchStyle", Config.ARCH_STYLES)
	ui.numberField("Arch Rise (0 = auto)", "ArchRise", 0, 1000)
	ui.numberField("Arch Thickness", "ArchWidth", 0.5, 50)
	ui.numberField("Main Span (% of the bridge)", "MainSpan", 20, 100)
	ui.numberField("Hanger Spacing", "HangerSpacing", 2, 500)
	ui.numberField("Hanger Thickness", "HangerThickness", 0.1, 10)
	ui.choiceField("Cables As", "CablesAs", Config.CABLES_AS)
	ui.note(
		"An arch spans the middle Main Span of the bridge (piers under the rest), its ribs Arch Thickness thick. Through: "
			.. "ribs beside the deck rising Arch Rise over it (0: a fifth of the span), hangers down to it every Hanger "
			.. "Spacing, its feet below the deck on wide piers; Tied: the same, its feet on the deck; Deck: ribs under "
			.. "the deck on columns, from the ground (or Arch Rise under the deck's girders); Viaduct: a stone arch "
			.. "between every two piers (Pier Spacing), half-round (or Arch Rise high), the walls over it solid, in the "
			.. "Pier look. Cables As: what the hangers are built as (see Bridge Looks).",
		"An arch over the middle span: through, tied, under the deck, or stone arches (Viaduct)."
	)
	sections.suspension = ui.section("Suspension")
	ui.choiceField("Suspension Layout", "SuspensionLayout", Config.SUSPENSION_LAYOUTS)
	ui.choiceField("Tower Style", "TowerStyle", Config.TOWER_STYLES)
	ui.numberField("Tower Height (over the road)", "TowerHeight", 25, 2000)
	ui.numberField("Tower Width", "TowerWidth", 1, 50)
	ui.numberField("Main Span (% of the bridge)", "MainSpan", 20, 100)
	ui.numberField("Shortest Suspension Line", "SuspensionLine", 0.5, 500)
	ui.numberField("Hanger Spacing", "HangerSpacing", 2, 500)
	ui.choiceField("Hanger Style", "HangerStyle", Config.HANGER_STYLES)
	ui.numberField("Cable Thickness", "CableThickness", 0.2, 20)
	ui.numberField("Hanger Thickness", "HangerThickness", 0.1, 10)
	ui.choiceField("Cables As", "CablesAs", Config.CABLES_AS)
	ui.note(
		"Two towers stand at the ends of the middle Main Span, Tower Height over the road, legs Tower Width thick, braced "
			.. "across under the deck and over traffic (Tower Style: Portal, beams across; Art Deco, legs narrowing in "
			.. "steps with struts between them, as the Golden Gate's; X-Braced, X's between the legs, as the Akashi "
			.. "Kaikyo Bridge's). A main cable each side runs from an anchorage at each end of the bridge up over both "
			.. "towers, dipping halfway between them to Shortest Suspension Line over the deck's edge (the shortest "
			.. "suspension line's length); the deck hangs from it on suspension lines every Hanger Spacing, upright or "
			.. "Inclined: in a zigzag, each two meeting at the deck (as the Severn Bridge's). Suspension Layout: Single "
			.. "Tower, one tower (Main Span of the bridge from the far end, or halfway) and its cables self-anchored, tied "
			.. "to the deck's ends instead of the ground (as the Bay Bridge's east span). Under 80 studs long, a suspension "
			.. "bridge is a Beam bridge. Cables As: what the cables and suspension lines are built as (see Bridge Looks).",
		"Towers holding main cables, the deck hung from them on suspension lines (upright or zigzag)."
	)
	sections.stayed = ui.section("Cable-Stayed")
	ui.numberField("Tower Height (over the road)", "TowerHeight", 25, 2000)
	ui.numberField("Tower Width", "TowerWidth", 1, 50)
	ui.choiceField("Pylon Style", "PylonStyle", Config.PYLON_STYLES)
	ui.numberField("Pylon Count (1 to 8)", "PylonCount", 1, 8, true)
	ui.numberField("Main Span (% of the bridge)", "MainSpan", 20, 100)
	ui.choiceField("Stay Arrangement", "StayArrangement", Config.STAY_ARRANGEMENTS)
	ui.numberField("Stay Spacing", "StaySpacing", 2, 500)
	ui.numberField("Cable Thickness", "CableThickness", 0.2, 20)
	ui.choiceField("Cables As", "CablesAs", Config.CABLES_AS)
	ui.note(
		"One pylon in the middle (Pylon Count 1), two at the ends of the middle Main Span, or more (up to 8, at least 40 "
			.. "studs apart) spread evenly over it, Tower Height over the road: H-Frame (a leg each side, beams across), "
			.. "Twin Masts (the same with no beam over the road), A-Frame (legs leaning in to meet over the road), Diamond "
			.. "(an A-Frame whose legs lean back in under the deck to meet again), Inverted Y (an A up to just over half its "
			.. "height, then one mast: as the Gordie Howe Bridge's) or Single Mast (one mast in the road's median, its stays "
			.. "in one plane down the middle: the road needs a median as wide as the mast, else it's an Inverted Y). Stays "
			.. "run from each pylon both ways to the deck every Stay Spacing (half Cable Thickness thick): Fan, all from "
			.. "near the top; Semi-Fan, spread over the top half; Harp, parallel. An A-Frame's, Diamond's or Inverted Y's "
			.. "stays lean in over the road, so the deck's edges reach out far enough for them to clear traffic (where they "
			.. "can't, or the legs would cross traffic, it's an H-Frame). Under 50 studs long, a Beam bridge. Cables As: "
			.. "what the stays are built as (see Bridge Looks).",
		"One to eight pylons, their stays running down to the deck: pick the pylon and stay style."
	)
	sections.custom = ui.section("Custom Bridge")
	ui.numberField("Main Span (% of the bridge)", "MainSpan", 20, 100)
	ui.note(
		"A custom bridge is built from your bridge model (see Bridge Templates): Main Span sets where its Towers stand; "
			.. "Pier Spacing (Deck And Piers) its Piers."
	)

	ui.section("Bridge Looks")
	ui.materialField("Deck Material", "BridgeDeckMaterial", Config.BRIDGE_MATERIALS)
	ui.colorField("Deck Color", "BridgeDeckColor")
	ui.materialField("Pier Material", "PierMaterial", Config.BRIDGE_MATERIALS)
	ui.colorField("Pier Color", "PierColor")
	ui.materialField("Tower Material", "TowerMaterial", Config.BRIDGE_MATERIALS)
	ui.colorField("Tower Color", "TowerColor")
	ui.materialField("Steel Material", "SteelMaterial", Config.BRIDGE_MATERIALS)
	ui.colorField("Steel Color", "SteelColor")
	ui.materialField("Cable Material", "CableMaterial", Config.BRIDGE_MATERIALS)
	ui.colorField("Cable Color", "CableColor")
	ui.note(
		"Deck: its girders (and the edge girders cables and hangers hang from). Pier: piers, abutments, anchorages and a "
			.. "viaduct's stone. Tower: towers and pylons. Steel: trusses, arches and their bracing. Cable: cables, "
			.. "suspension lines, hangers and stays. Bridges As (Unions / MeshParts tab) sets what bridges are built from. "
			.. "Cables As (Suspension, Cable-Stayed, Arch): Rope Constraints (the default) builds cables, suspension lines, "
			.. "hangers and stays as ropes, RopeConstraints on one invisible part per bridge, no part each (in the Cable "
			.. "Color, as near as a BrickColor comes; Cable Material is for parts); Parts: a cylinder part each.",
		"The look of each part of a bridge. Cables As: ropes (the default, no parts) or parts."
	)

	function tab.show()
		local kind = S.BridgeType
		sections.truss.Visible = kind == "Truss" or kind == "Cantilever"
		sections.cantilever.Visible = kind == "Cantilever"
		sections.arch.Visible = kind == "Arch"
		sections.suspension.Visible = kind == "Suspension"
		sections.stayed.Visible = kind == "Cable-Stayed"
		sections.custom.Visible = kind == "Custom"
	end
	tab.show()
	return tab
end

return {
	bridgeTab = bridgeTab,
	TEMPLATES_KEY = TEMPLATES_KEY,
}
