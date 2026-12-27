--[[
	RailTab: The panel's Rails, Level Crossings and Wires / Signals tabs (railsTab, crossingsTab, tracksideTab), built apart from
	buildPanel (at the type checker's budget): what a railway track is made of (see Rails), what a level crossing where one
	crosses a road on its level has (see Crossings, CrossingGear), and what stands beside a track (see Trackside); their
	previews, their templates (see SettingTemplates) and models of your own for them (see ModelFields); and the buttons giving
	built tracks, or one crossing alone, the panel's settings.
]]

local Config = require(script.Parent.Config)
local RoadData = require(script.Parent.RoadData)
local RailPreview = require(script.Parent.RailPreview)
local CrossingPreview = require(script.Parent.CrossingPreview)
local ModelFields = require(script.Parent.ModelFields)
local SettingTemplates = require(script.Parent.SettingTemplates)

local S = Config.S
local RAIL = Config.RAIL
local save = Config.save

local RailTab: any = {}

local function copy(v: any): any
	return if type(v) == "table" then table.clone(v) else v
end
local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
end

-- A look (`key`Material, `key`Color) that goes with a choice: changed for the one `now` comes with (looks: { [choice] =
-- { material, color } }) while it's still one of theirs, never where you've picked your own.
local function followLook(ui: any, key: string, looks: any, now: string)
	local material, color = key .. "Material", key .. "Color"
	local to = looks[now]
	if not to then
		return
	end
	for _, look in looks do
		if S[material] == look[1] and same(S[color], look[2]) then
			S[material], S[color] = to[1], table.clone(to[2])
			save()
			ui.refreshField[material]()
			ui.refreshField[color]()
			return
		end
	end
end

-- Each selected track rebuilt with its own settings, changed by change(those, its record); says `done` (with how many).
local function rebuildTracks(ui: any, change: (any, any) -> (), done: string)
	RoadData.rebuildSelected(ui, change, done, nil, true)
end

-- The Rails tab, laid out on the tab open (see tabs.open) with ui's field makers and actions (section, note, button,
-- previewButton, choiceField, numberField, toggleField, materialField, colorField, refreshField, run, build, record,
-- setStatus, status, pieces (see Panel)).
function RailTab.railsTab(ui: any)
	ui.section("Railway Tracks")
	ui.numberField("Tracks (side by side)", "TrackCount", 1, 8, true)
	ui.numberField("Track Spacing (middle to middle)", "TrackSpacing", 2, 200)
	ui.numberField("Gauge (between the rails)", "TrackGauge", 0.5, 40)
	ui.toggleField("Banked Track", "TrackBanked")
	ui.numberField("Max Track Bank (degrees)", "TrackBankAngle", 0.5, 15)
	ui.numberField("Track Design Speed (studs / second)", "TrackBankSpeed", 1, 2000)
	ui.note(
		"To build one: on the Build tab set Build to Railway and place its points like a road's, straight on over any road it "
			.. "crosses. Tracks: how many run side by side, Track Spacing apart from middle to middle. Gauge: how far apart a "
			.. "track's two rails are, from inside to inside (5 studs suits trains built to a character's size). Smooth Curves, Max "
			.. "Bend and Smooth Slopes (Advanced tab) shape its path as they do a road's. Tracks and rails closer than two trains "
			.. "could stand side by side are built just clear of one another. Banked Track: its curves lean in, each as "
			.. "steeply as a train at Track Design Speed needs, up to Max Track Bank; it runs level over roads it crosses.",
		"Set Build (Build tab) to Railway to build one; here, how many tracks, how wide and whether curves lean."
	)
	ui.previewButton("Rail Preview", RailPreview)
	ui.note(
		"Rail Preview: a window showing a short piece of track as these settings build it, kept up to date as they change. "
			.. "Pointing at a choice in Track Bed shows that one instead. Drag in it to turn it, scroll to zoom.",
		"A 3D preview of these settings; point at a Track Bed to see it."
	)

	SettingTemplates.section(ui, "Rail Templates", { "Rail" }, "Apply Rail Settings To Selected Tracks")

	ui.section("Track Bed")
	ui.choiceField("Track Bed", "TrackBed", RAIL.BEDS, function()
		followLook(ui, "TrackBed", RAIL.BED_LOOKS, S.TrackBed)
	end)
	ui.numberField("Bed Depth (over the ground)", "TrackBedDepth", 0.1, 20)
	ui.numberField("Bed Shoulder (each side)", "TrackBedShoulder", 0, 50)
	ui.materialField("Bed Material", "TrackBedMaterial", RAIL.MATERIALS)
	ui.colorField("Bed Color", "TrackBedColor")
	ui.note(
		"What the track lies on. Ballast (the default): sleepers in a bank of stones Bed Depth deep, level for Bed Shoulder past "
			.. "the sleepers, then sloping down. Concrete Slab: rails fixed to a raised slab, no sleepers (high-speed and city "
			.. "lines). Street: rails flush in paving, as a tram's. Grass: rails flush in grass. None: sleepers right on the "
			.. "ground. Each comes in a look of its own; Bed Material and Bed Color change it.",
		"What the rails lie on: ballast, a concrete slab, street paving, grass, or the ground."
	)

	ui.section("Rails")
	ui.choiceField("Rail Shape", "TrackRailShape", RAIL.SHAPES)
	ui.numberField("Rail Height", "TrackRailHeight", 0.1, 10)
	ui.numberField("Rail Width", "TrackRailWidth", 0.05, 5)
	ui.materialField("Rail Material", "TrackRailMaterial", RAIL.MATERIALS)
	ui.colorField("Rail Color", "TrackRailColor")
	ui.note(
		"Rail Shape: I-Shaped, a rail's real shape (a head, a thin web and a wide foot: three parts for each straight run); "
			.. "Block, one part, a third as many (rails flush in paving or grass are always blocks).",
		"I-Shaped rails look real; Block rails take a third of the parts."
	)

	ui.section("Sleepers")
	ui.numberField("Sleeper Spacing", "TrackSleeperSpacing", 0.5, 100)
	ui.numberField("Sleeper Length", "TrackSleeperLength", 1, 60)
	ui.numberField("Sleeper Width", "TrackSleeperWidth", 0.1, 20)
	ui.materialField("Sleeper Material", "TrackSleeperMaterial", RAIL.MATERIALS)
	ui.colorField("Sleeper Color", "TrackSleeperColor")
	ui.note(
		"The ties across under the rails (Track Bed: Ballast or None): one part each, so a wider Sleeper Spacing means fewer "
			.. "parts. Wood is brown; for concrete ones, set Sleeper Material to Concrete and a light grey.",
		"The ties under the rails, one part each: wider spacing, fewer parts."
	)

	ui.section("Switches")
	ui.toggleField("Track Switches", "TrackSwitches")
	ui.choiceField("Switches Set", "TrackSwitchSet", RAIL.SWITCH_SETS)
	ui.choiceField("Switch Gear", "TrackSwitchGear", RAIL.SWITCH_GEARS)
	ui.note(
		"To split a track in two, start a new one on its side: click the built track where it should leave, then on along the way "
			.. "it goes. It branches off there by a switch, with blades, a frog, check rails and long sleepers, and is one track, "
			.. "its gauge, rails, sleepers and bed those of the track it leaves. End one on a track's side to join it, or start and "
			.. "end on two tracks beside one another for a crossover; on a track's end, or a tram line's, it goes on from it. Click "
			.. "further along for a gentler curve. Switches Set: which way the blades stand open. Switch Gear: a motor or a lever "
			.. "beside it (None: nothing). These go with the branch. Track Switches off: a track starting on another only lies over "
			.. "it. A tunnel's walls don't open for a branch: split tracks outside it. Deleted a branch? Select the track it left "
			.. "and press Rebuild Selected Roads (Build tab).",
		"Start or end a track on another's side: it joins by a switch. Motors and levers only if picked."
	)

	ui.section("Rail Bridges And Tunnels")
	ui.toggleField("Walkways On Bridges", "TrackDeckWalks")
	ui.note(
		"For a railway bridge or tunnel, set Build (Build tab) to Rail Bridge or Rail Tunnel and place its points as a track's: "
			.. "its kind and look are the Bridges and Tunnels tabs' (every type a road can have), fitted to the tracks. Auto "
			.. "Bridges and Auto Tunnels there cover plain tracks too. On a bridge the bed lies between two kerbs, on the deck; "
			.. "Walkways On Bridges: a walkway and railing outside each. A tunnel keeps Tunnel Clearance over the rails; its "
			.. "Middle Support stands between the two middle tracks, where there's room.",
		"Bridges and tunnels for tracks: Build: Rail Bridge / Rail Tunnel, their type on the Bridges / Tunnels tab."
	)

	ModelFields.section(ui, "Rails")

	ui.pieces(ui.section, { { "Tracks Built From", "TracksAs" } }, "tracks (rails, sleepers, bed, the paving where they cross roads) are",
		"Tram rails go by it too.")

	ui.section("Built Tracks")
	ui.button("Apply Rail Settings To Selected Tracks", function()
		rebuildTracks(ui, function(set: any)
			for _, k in RAIL.TRACK_KEYS do
				if not RAIL.ELSEWHERE[k] then
					set[k] = copy(S[k])
				end
			end
		end, "Rebuilt %d railway track(s) with the panel's Rails settings.")
	end)
	ui.note(
		"Gives the selected tracks (any part of each) the settings on this tab, their level crossings and all else staying as "
			.. "built, and rebuilds them with the roads they cross.",
		"Give the selected tracks these settings, rebuilding them."
	)
end

-- The Level Crossings tab, as railsTab.
function RailTab.crossingsTab(ui: any)
	ui.section("Level Crossings")
	ui.toggleField("Level Crossings", "LevelCrossings")
	ui.choiceField("Crossing Surface", "CrossingSurface", RAIL.SURFACES, function()
		followLook(ui, "Crossing", RAIL.SURFACE_LOOKS, S.CrossingSurface)
	end)
	ui.materialField("Surface Material", "CrossingMaterial", RAIL.MATERIALS)
	ui.colorField("Surface Color", "CrossingColor")
	ui.numberField("Approach Length (studs, 0 = automatic)", "CrossingApproach", 0, 2000)
	ui.note(
		"Where a railway track crosses a road at its height (within Join Distance, Intersections tab), the road rises (or dips) "
			.. "to the rails and is paved across them in Crossing Surface. Its lines and painted lanes (bike, transit, HOV) run right "
			.. "up to the paving at whatever slant, its sidewalks over it, its barriers and medians opening for it: that's all a "
			.. "crossing has until you turn on more below. The road takes Approach Length to rise (0: as long as "
			.. "it takes to climb gently), less where an intersection, a ramp or a bridge leaves less room. Roads need Road Style: "
			.. "Generated and part markings, and to cross at 20 degrees or more; a ramp or a roundabout can't have one. Off: "
			.. "the track passes through the road as it is. These settings are kept with the track.",
		"Where a track crosses a road, the road rises and is paved across. Nothing else unless you turn it on."
	)
	ui.previewButton("Level Crossing Preview", CrossingPreview)
	ui.note(
		"Level Crossing Preview: a window showing a track crossing a road as these settings, the Rails tab's and the road's own "
			.. "build it, kept up to date as they change. Pointing at a choice in Style, Crossing Surface, Gate Type or Gates "
			.. "Standing shows that one instead. Drag in it to turn it, scroll to zoom.",
		"A 3D preview of these settings; point at a style or surface to see it."
	)

	SettingTemplates.section(ui, "Level Crossing Templates", { "Crossing" }, "Apply To Selected Tracks")

	ui.section("Signs, Lights And Gates")
	ui.choiceField("Style", "CrossingStyle", RAIL.STYLES)
	ui.toggleField("Warning Signs", "CrossingSigns")
	ui.toggleField("Flashing Lights", "CrossingLights")
	ui.toggleField("Gates", "CrossingGates")
	ui.choiceField("Gate Type", "CrossingGateType", RAIL.GATES)
	ui.choiceField("Gates Standing", "CrossingGatePose", RAIL.GATE_POSES)
	ui.note(
		"All off until you turn them on, each on its own. Warning Signs: a cross at the crossing and a sign on the way up to it, "
			.. "on each side traffic comes from. Flashing Lights: a pair of red lamps there (the United Kingdom's with an amber "
			.. "one). Gates: Half Gates close the lanes coming in, Full Gates the lanes leaving too. Style: how they all look. Gates "
			.. "Standing: Raised (lamps dark) or Lowered (lamps lit), as they stay unless they work by themselves (below).",
		"Each is off until you turn it on: signs, flashing lights and gates, in the style you pick."
	)

	ui.section("Markings")
	ui.toggleField("Crossing Stop Lines", "CrossingStopLines")
	ui.toggleField("Approach Markings", "CrossingMarkings")
	ui.toggleField("Yellow Box", "CrossingBox")
	ui.toggleField("Tactile Paving On Sidewalks", "CrossingTactile")
	ui.note(
		"All off until you turn them on. Crossing Stop Lines: across the lanes coming in, before the gates. Approach Markings: "
			.. "painted in each lane on the way up (R X R in the United States' style, P X N in Europe's, SLOW in the others), where "
			.. "there's room. Yellow Box: a hatched box over the crossing, to keep clear, in the Center Color. Tactile Paving On "
			.. "Sidewalks: bumpy strips where people stop, in the Tactile Color (Sidewalks tab).",
		"Each is off until you turn it on: stop lines, painted warnings, a box to keep clear, tactile strips."
	)

	ui.section("Working Crossing")
	ui.toggleField("Working Lights And Gates", "CrossingWorking")
	ui.textField("Train Tag", "CrossingTrainTag", "Train")
	ui.numberField("Warning Distance (studs)", "CrossingWarning", 20, 10000)
	ui.textField("Bell Sound ID (optional)", "CrossingBellId", "rbxassetid://...")
	ui.note(
		"Working Lights And Gates (off by default; needs Flashing Lights or Gates on): puts a script in each crossing that works "
			.. "them in your game. When a train comes within Warning Distance the lights flash, the bell rings (if you give a "
			.. "sound's ID) and the gates come down; once it's past, they go up. A train is anything with the tag in Train Tag: tag "
			.. "every car in Studio's Tag Editor. Your own scripts can work a crossing too: set its LevelCrossing model's Closed "
			.. "attribute to true or false. Studio asks once whether Road Builder may write scripts: allow it.",
		"Adds a script: lights flash and gates close when something tagged as a train comes near. Off by default."
	)

	ModelFields.section(ui, "Crossings")

	ui.pieces(ui.section, { { "Signs And Gates Built From", "CrossingsAs" } }, "a crossing's signs, lights and gates are",
		"Gates still open and close, lamps still flash. A crossing's paving goes with the track (Rails tab).")

	ui.section("Built Crossings")
	ui.button("Apply To Selected Tracks (all their crossings)", function()
		rebuildTracks(ui, function(set: any, rec: any)
			for _, k in RAIL.CROSSING_KEYS do
				set[k] = copy(S[k])
			end
			-- (those with settings of their own take these too)
			rec.crossings = {}
		end, "Rebuilt %d railway track(s) with the panel's level crossing settings.")
	end)
	ui.button("Apply To Selected Crossing Only", function()
		ui.run(function()
			local picked = RoadData.selectedCrossings(Config.Selection:Get())
			if #picked == 0 then
				error("Select part of a level crossing first: its paving between the rails, or one of its signs or gates.", 0)
			end
			local byTrack = {}
			for _, p in picked do
				local list = byTrack[p.track.id] or { rec = p.track, own = table.clone(p.track.crossings or {}) }
				byTrack[p.track.id] = list
				-- (in place of any it has there already: a copied track's may name the road it was copied from)
				for i = #list.own, 1, -1 do
					local own = list.own[i]
					if type(own) == "table" and type(own.at) == "table" then
						local d = Vector3.new((tonumber(own.at[1]) or 0) - p.at.X, 0, (tonumber(own.at[3]) or 0) - p.at.Z).Magnitude
						if d < (if own.road == p.road then 40 else 4) then
							table.remove(list.own, i)
						end
					end
				end
				local set = {}
				for _, k in RAIL.CROSSING_KEYS do
					set[k] = copy(S[k])
				end
				table.insert(list.own, { road = p.road, at = { p.at.X, p.at.Y, p.at.Z }, settings = set })
			end
			ui.record("Apply Settings To Selected Crossings", function()
				for _, t in byTrack do
					-- (as it now is: one built before may have built it again)
					local rec = RoadData.again(t.rec) or t.rec
					ui.build(rec.points, {
						id = rec.id, model = rec.model, pivot = rec.pivot, settings = rec.settings, crossings = t.own,
					}, nil, nil, nil, nil, nil, nil, nil, true)
				end
			end)
			ui.setStatus(string.format("Gave %d level crossing(s) the panel's settings, every other as it was. %s", #picked, ui.status()))
		end)
	end)
	ui.note(
		"Apply To Selected Tracks: every level crossing on the selected tracks takes the settings on this tab. Apply To Selected "
			.. "Crossing Only: just the crossings you've selected part of (their paving between the rails, a sign, a gate): a main "
			.. "road's with gates, say, a farm track's with only a sign. Both rebuild the tracks and the roads they cross.",
		"Give every crossing on the selected tracks these settings, or just the crossings you've selected."
	)
end

-- The Wires / Signals tab, as railsTab.
function RailTab.tracksideTab(ui: any)
	local function apply(text: string, keys: { string }, done: string)
		ui.button(text, function()
			rebuildTracks(ui, function(set: any)
				for _, k in keys do
					set[k] = copy(S[k])
				end
			end, done)
		end)
	end
	ui.section("Overhead Wires")
	ui.previewButton("Rail Preview", RailPreview)
	ui.toggleField("Overhead Wires", "OverheadWires")
	ui.choiceField("Masts", "WireMasts", RAIL.WIRE_MASTS)
	ui.choiceField("Mast Style", "WireMastStyle", RAIL.MAST_STYLES)
	ui.numberField("Wire Height (over the rails)", "WireHeight", 6, 100)
	ui.numberField("Mast Spacing (at most)", "WireSpacing", 16, 200)
	ui.toggleField("Catenary (a second wire, with droppers)", "WireCatenary")
	ui.choiceField("Wires As", "WiresAs", RAIL.WIRES_AS)
	ui.materialField("Mast Material", "WireMastMaterial", RAIL.MATERIALS)
	ui.colorField("Mast Color", "WireMastColor")
	ui.colorField("Wire Color", "WireColor")
	apply("Apply Wires To Selected Tracks", RAIL.WIRE_KEYS, "Rebuilt %d railway track(s) with the panel's overhead wires.")
	ui.note(
		"Off until you turn it on; then every track you build (or apply it to) has wires for electric trains. Masts: beside the "
			.. "tracks (Side), one between every two with an arm to each (Between Tracks, where there's room for trains either side "
			.. "of it), or on both sides under a beam (Portals; more than two tracks always have these). They stand Mast Spacing "
			.. "apart, closer round curves so the wire stays over the track, and keep off roads, crossings, switches and other "
			.. "tracks, moving for one you build there later; on a bridge they stand on its deck. In a tunnel only the contact wire "
			.. "runs, hung from the roof, and under a low bridge from that; bridges and tunnels built with wires leave room for them. "
			.. "Wires As: Rope Constraints take no parts; Parts are cylinders.",
		"Off until you turn it on: masts and wires over the tracks, through bridges and tunnels too."
	)

	ui.section("Signals")
	ui.toggleField("Rail Signals", "RailSignals")
	ui.choiceField("Signal Style", "SignalStyle", RAIL.SIGNAL_STYLES)
	ui.numberField("Signal Spacing", "SignalSpacing", 40, 5000)
	ui.choiceField("Signals For Trains", "SignalWays", RAIL.SIGNAL_WAYS)
	ui.choiceField("Side Of The Track", "SignalSide", RAIL.SIGNAL_SIDES)
	ui.numberField("Signal Height (over the rails)", "SignalHeight", 7, 40)
	ui.choiceField("Showing", "SignalAspect", RAIL.SIGNAL_ASPECTS)
	ui.toggleField("Working Signals", "SignalWorking")
	ui.textField("Train Tag", "SignalTrainTag", "Train")
	apply("Apply Signals To Selected Tracks", RAIL.SIGNAL_KEYS, "Rebuilt %d railway track(s) with the panel's signals.")
	ui.note(
		"Off until you turn it on: a signal every Signal Spacing, facing the trains it's for, on the side Signal Style's country "
			.. "puts it (Side Of The Track: Automatic). One track has them for trains both ways; side by side, each track its own "
			.. "way. Signals For Trains: Forward is the way the track's points run. Showing: what they all show, unless they work by "
			.. "themselves: Working Signals (off by default) puts a script in that turns each red while a train is between it and "
			.. "the next one, and yellow while one is in the stretch after. A train is anything with the tag in Train Tag: tag every "
			.. "car in Studio's Tag Editor. Studio asks once whether Road Builder may write scripts: allow it.",
		"Off until you turn it on: signals along the track, which can work by themselves in your game."
	)

	ui.section("Buffer Stops")
	ui.choiceField("Buffer Stops", "BufferStops", RAIL.BUFFER_STYLES)
	ui.choiceField("At", "BufferEnds", RAIL.BUFFER_ENDS)
	apply("Apply Buffer Stops To Selected Tracks", RAIL.BUFFER_KEYS, "Rebuilt %d railway track(s) with the panel's buffer stops.")
	ui.note(
		"What stands at the end of the line: nothing (None, the default), a steel frame, timber, a concrete block or wheel stops, "
			.. "at both ends or one (Start is where the track's first point is). An end another track joins has none.",
		"What stands where a track ends. None until you pick one; never where another track joins."
	)

	ModelFields.section(ui, "Trackside")

	ui.pieces(ui.section, { { "Wires And Signals Built From", "TracksideAs" } }, "masts, poles, wires, signals, buffer stops and switch gear are",
		"Wires built as ropes (Wires As) take no parts anyway. A tram line's wires and poles go by it too.")
	apply("Apply This To Selected Tracks", RAIL.GEAR_KEYS, "Rebuilt %d railway track(s), what stands along them built from what this tab says.")
end

return RailTab
