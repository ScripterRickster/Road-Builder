--[[
	JunctionPages: The pages about where roads meet: Intersections (intersections), Ramps and Roundabouts (ramps); and Platform, laid out between them
	(platform).
	ui: what the panel has for its pages: tabs, its field makers (see PanelFields), section, header, note, row, control and button, and what they work with
	(run, build, setStatus ...), each under the name it has in Panel.
]]

local Config = require(script.Parent.Config)
local Lanes = require(script.Parent.Lanes)
local RingPaving = require(script.Parent.RingPaving)
local RoadData = require(script.Parent.RoadData)
local PlanGeometry = require(script.Parent.PlanGeometry)
local RoadJoins = require(script.Parent.RoadJoins)
local Connections = require(script.Parent.Connections)
local Examples = require(script.Parent.Examples)

local Selection = Config.Selection
local MATERIALS = Config.MATERIALS
local STOP_LINE_MODES = Config.STOP_LINE_MODES
local CROSSWALK_MODES = Config.CROSSWALK_MODES
local CROSSWALK_STYLES = Config.CROSSWALK_STYLES
local DEFAULTS = Config.DEFAULTS
local S = Config.S
local save = Config.save
local laneLayout = Lanes.laneLayout
local Ring = RingPaving.Ring
local ID_ATTR = RoadData.ID_ATTR
local withSettings = RoadData.withSettings
local settingsSnapshot = RoadData.settingsSnapshot
local readRoad = RoadData.readRoad
local storedRoads = RoadData.storedRoads
local Plan2 = PlanGeometry.Plan2
local roadJoins = RoadJoins.roadJoins
local Connect = Connections.Connect
local PanelParts = Examples.PanelParts

local JunctionPages: any = {}

function JunctionPages.intersections(ui: any)
	local tabs, section, note, refreshField, numberField = ui.tabs, ui.section, ui.note, ui.refreshField, ui.numberField
	local toggleField, choiceField, materialField, colorField = ui.toggleField, ui.choiceField, ui.materialField, ui.colorField
	local button, setStatus, run, contextsFor, build, setPlacing = ui.button, ui.setStatus, ui.run, ui.contextsFor, ui.build, ui.setPlacing
	local generatedSections, applyTab = ui.generatedSections, ui.applyTab

	tabs.open("Intersections")
	-- (for both styles: template roads meet roads too)
	section("Intersections")
	toggleField("Auto Intersections", "AutoIntersections")
	numberField("Join Within (studs)", "JoinDistance", 0, 100)
	numberField("Corner Radius", "CornerRadius", 0.5, 200)
	numberField("Corner Segments", "CornerSegments", 1, 12, true)
	note(
		"Roads built with this plugin (Generated roads with part markings, and Model Template roads; Auto Intersections "
			.. "on in both) join where they cross with their surfaces within Join Within studs of each other in height, or "
			.. "where one ends within that of the other (a T: the ending road is carried on or cut back to meet it). Roads "
			.. "further apart in height just pass over one another. The wider road (at a T, the one running through) "
			.. "carries on; the other stops at its edge, flush with it. Lines stop at the junction, edge lines, barriers, "
			.. "sidewalks and emergency lanes open over its mouth, and the corners round off (Corner Radius, in Corner "
			.. "Segments pieces: of the two, those of the one built with the panel's settings last) with the sidewalks "
			.. "following them (and an edge barrier, where both roads have one there): "
			.. "with a sidewalk round it, a corner is at least 2 studs rounder than the sidewalk is wide, so the sidewalk "
			.. "can follow it (where one has to be made smaller to fit, the two roads' sidewalks meet at a sharp corner "
			.. "instead). "
			.. "A template road's deck (its road surface: the parts "
			.. "level with its widest near its pivot) is what roads meet: stopping at another road, everything on its deck "
			.. "runs on to that road's edge and what lies beyond its deck (a verge, a sidewalk) follows the corners round; "
			.. "carrying on, it opens what lies beyond its deck and by its edges over the mouth and what lies in its middle "
			.. "(lines, a median, a barrier: the deck filled in under them) across the junction, and leaves out what repeats "
			.. "along it there. Template roads keep level across a junction: where the road they stop at climbs along its "
			.. "edge, they meet it a little out of level. Building or moving a road rebuilds the roads it meets (or met). A "
			.. "road crossing itself (or ending on its own side) meets itself the same way, the pass that comes first "
			.. "carrying on. Where three or more roads cross at one spot (the narrower ones crossing one another inside the "
			.. "widest), they make one intersection: the widest carries on and each of the others stops at it, clear of the "
			.. "others, with a curb return between neighbors. Roads crossing one another just outside it are separate "
			.. "intersections, too close together to lay out cleanly (the status says so): move them so they cross inside "
			.. "it, or apart. A road that crosses another with no intersection (Auto Intersections off for one) overlaps "
			.. "it: the status says so.",
		"Roads crossing at about the same height join at an intersection, its corners rounded."
	)
	table.insert(generatedSections, section("Stop Lines & Crosswalks"))
	choiceField("Stop Lines", "StopLines", STOP_LINE_MODES)
	numberField("Stop Line Width", "StopLineWidth", 0.2, 20)
	numberField("Stop Line Gap", "StopLineGap", 0, 50)
	choiceField("Crosswalks", "Crosswalks", CROSSWALK_MODES)
	choiceField("Crosswalk Style", "CrosswalkStyle", CROSSWALK_STYLES)
	choiceField("Crosswalk Path", "CrosswalkPath", Config.CROSSWALK_PATHS)
	choiceField("Stripe Direction", "StripeDirection", Config.STRIPE_DIRECTIONS)
	toggleField("Diagonal Crosswalks", "DiagonalCrosswalks")
	numberField("Crosswalk Width", "CrosswalkWidth", 1, 100)
	numberField("Crosswalk Stripe Width", "StripeWidth", 0.2, 20)
	numberField("Crosswalk Stripe Gap", "StripeGap", 0.2, 20)
	note(
		"Stop lines: on every approach, the minor road's only, or none. Crosswalks: Zebra stripes or two Lines, Where "
			.. "Sidewalks are on either road (or a template road's verge), Always or Never. Generated roads only. Each road's "
			.. "settings count for its own sides of an intersection: to have crosswalks on every side, select both roads and press "
			.. "Apply Intersection Settings To Selected Roads. Crosswalk "
			.. "Path, Straight Across: a road's crosswalk and stop line lie square across it, the crosswalk curb to curb "
			.. "just past both corners' curb returns (sidewalk to sidewalk, even where turn lanes or a slanting road move a "
			.. "corner out; into a roundabout, Crosswalk Setback back from the ring). Follow Intersection: they lie along "
			.. "the edge of the road it meets instead, as that road's bike lane runs where it's carried across the mouth, "
			.. "slanting where the roads meet at a slant and curving round a bend in it (round a roundabout's ring, the "
			.. "yield line too), still clear of the curb returns; and those a road lays across itself either side of a side "
			.. "road lie along that road's edge, at its slant (straight across where a slip lane's island lies at that "
			.. "corner, or where it widens into added turn lanes there; where the roads meeting it either side run at "
			.. "different angles, as a road bending as it crosses, straight from the corner on one side to the corner on "
			.. "the other). Corner To Corner: as Follow Intersection, but at "
			.. "the intersection itself, each crosswalk from one corner to the next in line with the sidewalks along the "
			.. "road it crosses, each corner's own ramp serving both crosswalks there (round a roundabout, or a slip lane's "
			.. "island, as Follow Intersection). Where roads with different Crosswalk Paths meet, their intersection takes "
			.. "the most elaborate (Corner To Corner, then Follow Intersection, then Straight Across), so its crosswalks "
			.. "lie alike all round it. Stripe Direction: where a Zebra crosswalk lies at "
			.. "a slant, its stripes Square To Crosswalk (each straight across it, from one side to the other) or Along "
			.. "Traffic (each along the road it crosses, slanting across it). Diagonal Crosswalks (the road running "
			.. "through's): where roads join it on both sides, crosswalks across the intersection too, from each corner's "
			.. "ramp (Detailed sidewalks lay one at every corner for them) to the opposite one, as far as they lie clear of "
			.. "the other crosswalks and stop lines (Corner To Corner: from where those meet at each corner).",
		"Each road's settings are for its own sides of an intersection: for crosswalks on every side, select both roads."
	)
	toggleField("Raised Crosswalks", "RaisedCrosswalks")
	numberField("Raised Crosswalk Ramps (length)", "RaisedRamp", 0.5, 100)
	choiceField("Raised Crosswalk Surface", "RaisedLook", Config.STREET.LOOKS)
	materialField("Raised Crosswalk Material", "RaisedMaterial", MATERIALS)
	colorField("Raised Crosswalk Color", "RaisedColor")
	note(
		"Raised Crosswalks (off by default): the crosswalks at a road's intersections (and where it comes into a roundabout) lie flat "
			.. "on top at the sidewalk's height, traffic going over each by a ramp either side, Raised Crosswalk Ramps long; the stop line "
			.. "moves back for it, and the sidewalks need no ramps down. Raised Crosswalk Surface: the road's own, or a material and color "
			.. "of its own. Those landing on a slip lane's island stay on the road, as does the other one across that road there, and so do "
			.. "diagonal ones. For a crosswalk anywhere else along a road: Road > Street Features.",
		"Raises the crosswalks at intersections to the sidewalk's height, with a ramp either side for traffic."
	)
	choiceField("Guide Lines", "GuideLines", { "None", "Turns", "Turns And Straight" })
	note(
		"Dashed lines through an intersection showing each lane its way across. Turns: from turn lanes (Turn Lanes, below: "
			.. "one or more, added or existing), from the lines between them and between them and a lane beside them, "
			.. "curving into the lanes they turn into, both for a road stopping there and the road running through. Turns "
			.. "And Straight: the lines between lanes going straight on are carried across too. None by default. Each "
			.. "road's own setting marks the ways in along it.",
		"Dashed lines guiding turning (or all) lanes through intersections. None by default."
	)

	-- Turn lanes, one approach at a time: the way into an intersection along one road, picked by clicking that road just
	-- before it (stored with the road: rec.turns[junction key .. "+" / "-"], see roadJoins).
	table.insert(generatedSections, section("Turn Lanes"))
	do
		local SLIP_ISLANDS = { "Raised Curb", "Painted" }
		local picked: any = nil
		local PICK = "Pick Approach (click a road before an intersection)"
		local pick: any = nil
		local function pickApproach(hit: any)
			-- (none, should this one fail)
			picked = nil
			local m: any = hit.Instance and hit.Instance:FindFirstAncestorWhichIsA("Model")
			while m and not m:GetAttribute(ID_ATTR) do
				m = m:FindFirstAncestorWhichIsA("Model")
			end
			local recs = storedRoads()
			Connect.resolve(recs)
			local id = nil
			for rid, r in recs do
				if m and r.model == m then
					id = rid
				end
			end
			if not id or recs[id].ramp then
				error("Click a road built with this plugin, on the way into an intersection.", 0)
			elseif recs[id].roundabout then
				error("That's a roundabout's ring: traffic on it keeps going. Click the road coming in to it instead.", 0)
			end
			local ctxOf: any = contextsFor(recs, true)
			local ctx = ctxOf(id)
			if not ctx or ctx.template then
				error("Turn lanes need a Generated road with part markings.", 0)
			end
			local s = ctx.hp.project(hit.Position).s
			local best, key = PanelParts.approach(id, recs, ctxOf, ctx, s)
			if not best then
				error("No intersection ahead on that road near there: click the road just before one.", 0)
			end
			-- its turn lanes, to change (one with none yet keeps the fields as they are, for Apply to give it); where roads
			-- stop at this one at one spot, the way along it there has one set, kept under any of their junctions' keys (the
			-- first by key that has one: see roadJoins' adjust), the others cleared when they're set
			local turn = recs[id].turns and recs[id].turns[key]
			local others = {}
			local hubKeys = if best.as == best.ap.major then best.ap.j.hubKeys else nil
			if hubKeys then
				local sign = if best.dir > 0 then "+" else "-"
				local used = nil
				for _, k in hubKeys do
					local t = recs[id].turns and recs[id].turns[k .. sign]
					if type(t) == "table" and not used then
						used = t
					end
					if k .. sign ~= key then
						table.insert(others, k .. sign)
					end
				end
				turn = used
			end
			-- (a one-way road, turned round since it had turn lanes the other way there: they go too when these are set)
			if recs[id].settings.TwoWay == false then
				table.insert(others, string.sub(key, 1, -2) .. (if string.sub(key, -1) == "+" then "-" else "+"))
			end
			if type(turn) == "table" then
				S.TurnLeft, S.TurnRight = tonumber(turn.left) or 0, tonumber(turn.right) or 0
				S.TurnArrows, S.TurnLength = turn.arrows == true, tonumber(turn.length) or DEFAULTS.TurnLength
				S.TurnStyle = if turn.style == "Added Lanes" then "Added Lanes" else "Existing Lanes"
				S.TurnBikeDesign = if table.find(Plan2.BIKE_DESIGNS, turn.bike) then turn.bike else "Conventional"
				S.TurnSlip, S.TurnNoRed = turn.slip == true, turn.noRed == true
				S.TurnSlipRadius = math.max(tonumber(turn.slipRadius) or 0, 0)
				if S.TurnSlip then
					local island = turn.island or recs[id].settings.SlipIsland
					S.SlipIsland = if table.find(SLIP_ISLANDS, island) then island else DEFAULTS.SlipIsland
				end
				for _, k in { "TurnLeft", "TurnRight", "TurnArrows", "TurnLength", "TurnStyle", "TurnBikeDesign", "TurnSlip", "TurnSlipRadius",
					"SlipIsland", "TurnNoRed" } do
					if refreshField[k] then
						refreshField[k]()
					end
				end
				save()
			end
			picked = { id = id, key = key, model = recs[id].model, others = others }
			Selection:Set({ recs[id].model })
			setStatus(if type(turn) == "table"
				then "Picked the way into that intersection along the selected road: its turn lanes are below. Change them and "
					.. "press Apply."
				else "Picked the way into that intersection along the selected road (no turn lanes there yet): set them below "
					.. "and press Apply.")
		end
		-- (till one is picked: a click on anything else says what's wrong with it, and it goes on)
		tabs.modes.approach = {
			click = function(hit: any)
				pickApproach(hit)
				setPlacing(nil)
			end,
			ended = function()
				pick.Text = PICK
			end,
		}
		pick = button(PICK, function()
			if ui.placing() == "approach" then
				setPlacing(nil)
				setStatus("Stopped picking.")
				return
			end
			setPlacing("approach")
			pick.Text = "Stop Picking"
			setStatus("Click a road just before an intersection, on the side traffic comes in from.")
		end)
		numberField("Left Turn Lanes", "TurnLeft", 0, 8, true)
		numberField("Right Turn Lanes", "TurnRight", 0, 8, true)
		numberField("Turn Lane Length", "TurnLength", 5, 2000)
		choiceField("Turn Lane Style", "TurnStyle", { "Existing Lanes", "Added Lanes" })
		toggleField("Turn Arrows", "TurnArrows")
		choiceField("Bike Lane Design", "TurnBikeDesign", Plan2.BIKE_DESIGNS)
		toggleField("Slip Lane", "TurnSlip")
		numberField("Slip Lane Radius (0 = auto)", "TurnSlipRadius", 0, 2000)
		choiceField("Slip Lane Island", "SlipIsland", SLIP_ISLANDS)
		toggleField("No Turn On Red", "TurnNoRed")
		button("Apply Turn Lanes To Picked Approach", function()
			run(function()
				if not (picked and picked.model and picked.model.Parent) then
					error("Pick an approach first: press Pick Approach, then click a road before an intersection.", 0)
				end
				local rec = readRoad(picked.model)
				if not rec then
					error("That road's data is gone: pick the approach again.", 0)
				end
				local turns = table.clone(rec.turns or {})
				for _, k in picked.others or {} do
					turns[k] = nil
				end
				local design = S.TurnBikeDesign ~= "Conventional" or S.TurnSlip
				if S.TurnLeft + S.TurnRight > 0 or design or S.TurnNoRed then
					turns[picked.key] = {
						left = S.TurnLeft, right = S.TurnRight, arrows = S.TurnArrows, length = S.TurnLength, style = S.TurnStyle,
						bike = if S.TurnBikeDesign ~= "Conventional" then S.TurnBikeDesign else nil,
						slip = if S.TurnSlip then true else nil,
						slipRadius = if S.TurnSlip and S.TurnSlipRadius > 0 then S.TurnSlipRadius else nil,
						island = if S.TurnSlip then S.SlipIsland else nil, noRed = if S.TurnNoRed then true else nil,
					}
				else
					turns[picked.key] = nil
				end
				picked.model = build(rec.points, {
					id = rec.id, model = picked.model, pivot = rec.pivot, settings = rec.settings, turns = turns,
				})
				local msg = if S.TurnLeft + S.TurnRight > 0
					then string.format("Turn lanes set: %d left, %d right (%s) over %g studs before the stop line.", S.TurnLeft,
						S.TurnRight, string.lower(S.TurnStyle), S.TurnLength)
					elseif design or S.TurnNoRed then "No turn lanes on that approach."
					else "Turn lanes removed from that approach."
				if design then
					msg ..= string.format(" Bike lane: %s%s.", S.TurnBikeDesign,
						if S.TurnSlip then "; a slip lane at its " .. (if rec.settings.DriveOn == "Left" then "left" else "right") .. " corner"
							else "")
				end
				if S.TurnNoRed then
					msg ..= " No turn on red there: AI cars wait for green."
				end
				-- (the approach as built, and the road running through's there: see roadJoins; and its turn lanes as laid,
				-- for how its slip lane came out, see junctionApproaches)
				local found, through, laidTurn = nil, nil, nil
				if (S.TurnLeft + S.TurnRight > 0 and S.TurnStyle == "Added Lanes") or S.TurnSlip then
					local recs = storedRoads()
					Connect.resolve(recs)
					local ctxOf: any = contextsFor(recs, true)
					local joins: any = if recs[picked.id] then roadJoins(picked.id, recs, ctxOf, {}) else { cuts = {}, mouths = {} }
					for _, ap in joins.cuts do
						local k = ap.j.keys and ap.j.keys[ap.minor.rec.id]
						if k and k .. (if ap.dirIn > 0 then "+" else "-") == picked.key then
							found = ap
							laidTurn = ap.j.turn and ap.j.turn[ap.minor.rec.id] and ap.j.turn[ap.minor.rec.id][ap.dirIn]
						end
					end
					-- (on the road running through the intersection: see majorBays)
					for _, ap in joins.mouths do
						local k = ap.j.keys and ap.j.keys[ap.major.rec.id]
						for _, dir in { 1, -1 } do
							if k and k .. (if dir > 0 then "+" else "-") == picked.key then
								through = { bay = ap.j.majorBay and ap.j.majorBay[dir], note = ap.j.majorNote and ap.j.majorNote[dir] or {} }
								laidTurn = ap.j.turn and ap.j.turn[ap.major.rec.id] and ap.j.turn[ap.major.rec.id][dir]
							end
						end
					end
				end
				-- (a slip lane with a road bending round into the corner soon after it, or no room for its island: smaller
				-- to fit, or none, its turn lanes then laid as if none were asked for)
				local dropped, shrunk = laidTurn and laidTurn.slipDropped, laidTurn and laidTurn.slipShrunk
				if S.TurnSlip and dropped then
					msg ..= if dropped.why == "bend"
						then " No room for the slip lane's island: a road bends round into its corner soon after the "
							.. "intersection, where its curb would go, so it's a plain corner (the turn lanes as without one). "
							.. "Straighten the roads there, or narrow their lanes."
						else " No room for the slip lane's island at that corner, so it's a plain corner (the turn lanes as "
							.. "without one)."
				elseif S.TurnSlip and shrunk then
					msg ..= " Its slip lane's curb return is smaller, to fit: a road bends round into its corner soon after "
						.. "the intersection."
				end
				if S.TurnLeft + S.TurnRight > 0 and S.TurnStyle == "Added Lanes" then
					-- (how the added lanes came out: see junctionApproaches, and PanelParts.bayNote; or the slip lane taking the
					-- road they'd need, where a plain corner there would leave room for them: the window asks which gives way,
					-- see Panel's turnConflicts)
					local function slipTakes(note: any): string
						return string.format(" Not enough road for both these added lanes and the slip lane: it leaves only "
							.. "%.0f studs for them (even shortened as far as they go they need %.0f), but with a plain corner "
							.. "there instead they'd fit, %.0f studs long. For now its own lanes turn there: the window that "
							.. "opened asks which gives way.", note.run, note.least, note.slip.length)
					end
					if through then
						local note = through.note
						if through.bay then
							if note.short then
								msg ..= PanelParts.bayNote(note, through.bay.length, through.bay.ratio)
							end
							if note.noRoad then
								msg ..= " Only on the side a road leaves from: there's no road on the other side to turn into."
							end
						elseif note.slip then
							msg ..= slipTakes(note)
						elseif note.run then
							msg ..= string.format(" No room to add lanes: %s, and even shortened as far as they go they need %.0f "
								.. "(%.0f at full length), so its own lanes turn there. Lengthen the road there, or add fewer lanes.",
								PanelParts.bayNote(note), note.least, note.wanted)
						elseif note.noRoad then
							msg ..= " No lanes added: there's no road on that side to turn into, so its own lanes turn there."
						else
							msg ..= " No lanes added: the road must be level (without sharp bends) where they'd go, so its own "
								.. "lanes turn there."
						end
					elseif not found then
						msg ..= " That approach isn't at an intersection any more: pick it again."
					elseif not found.bay then
						local note = found.bayNote
						msg ..= if note and note.slip
							then slipTakes(note)
							elseif note and note.run < note.least
							then string.format(" No room to add lanes: %s, and even shortened as far as they go they need %.0f "
								.. "(%.0f at full length), so its own lanes turn there. Lengthen the road there, or add fewer lanes.",
								PanelParts.bayNote(note), note.least, note.wanted)
							else " No lanes added: both roads must be level where they meet, so its own lanes turn there."
					elseif found.bayNote then
						msg ..= PanelParts.bayNote(found.bayNote, found.bayLength, found.bayRatio)
					end
				end
				setStatus(msg)
			end)
		end)
		note(
			"Turn lanes: press Pick Approach and click a road just before an intersection, on the side traffic comes in "
				.. "from (each way into each intersection is set on its own). Set how many lanes turn left and right there, "
				.. "and press Apply; 0 and 0 removes them. Existing Lanes: that many of its own lanes, from the left and from "
				.. "the right, turn, the lines parting them from the lanes going straight on solid over the Turn Lane Length "
				.. "before the stop line. Added Lanes: the road widens by that many lanes over the Turn Lane Length (left turns "
				.. "beside its middle, the lanes going on moved out past them, right turns past those: on a two-way road it "
				.. "widens on the side traffic arrives on alone, its median staying put and lined up across the intersection; "
				.. "where there isn't room for that, or no road leaves on that side, the lanes coming the other way move out "
				.. "for the left turns instead), narrowing "
				.. "back over a taper of Lane Merge Taper studs per stud before that, following the road round its bends. "
				.. "Either road can have them, where both roads are level and the road runs on level, without sharp bends, "
				.. "for their length and taper (shortened to fit where it doesn't); on a road running through, only toward a "
				.. "side another road leaves from (where roads end on it from both sides at one spot, both: its turn lanes there "
				.. "cover them all). Elsewhere its own lanes turn. On a curve they take a few more parts (a wedge "
				.. "each side at every bend they pass). Turn Arrows: an arrow in each turning lane (4 parts each). Turn lanes "
				.. "stay with their intersection when either road is rebuilt, moved, carried on or taken into another.",
			"Pick Approach, click a road just before an intersection, set its turn lanes, then Apply."
		)
		note(
			"Each approach also has a Bike Lane Design (see Road > Bike Lanes: Separated, Pocket, Mixing Zone or "
				.. "Protected Corner; Pocket and Mixing Zone add a right turn lane if it has none) and a Slip Lane: the corner on "
				.. "its right rounded wide, a lane's width round a triangular island (Slip Lane Island: a raised curb, or "
				.. "Painted as an outline) with a crosswalk across it and a yield line where it meets the other road, so "
				.. "traffic turning right there skips the intersection (with Detailed sidewalks, a ramp down to that "
				.. "crosswalk where it lands on the corner, and up onto a raised island where each crosswalk meets it). "
				.. "Slip Lane Radius: its curb return's radius (0: "
				.. "automatic, twice the Corner Radius and at least 4.5 lanes wide); larger makes the island bigger, and "
				.. "either grows as the island needs round a corner wider than a right angle, and to reach the crosswalks "
				.. "across the roads (at a crossroads, the other road's too, past the corner across from it), but smaller "
				.. "where a road bends round into its corner soon after the intersection (its pavement would run through the "
				.. "island), and no slip lane where no island fits (the turn lanes then as without one; the status bar says "
				.. "so). Where a slip lane leaves no room for the turn lanes asked for added there but a plain corner would "
				.. "(wide lanes need a big curb return), a window asks which gives way: Plain Corner (the turn lanes added) "
				.. "or Keep The Slip Lane (the road's own lanes turning), kept with that way in; Decide Later asks again the "
				.. "next time it's built, and applying its turn lanes again asks again. Right turn lanes go on round the "
				.. "island as the slip lane, added ones or the road's own (Existing "
				.. "Lanes; past a bike lane by the curb the bike lane moves in past them before the turn lanes, on between "
				.. "them and the lanes going on, the road no wider; on the road running through they're added instead; "
				.. "where all its lanes turn, the bike lane goes round with them, ending at the curb return), the stop "
				.. "line then crossing only the lanes going on. Set them, then Apply (0 and 0 turn lanes keeps them on their "
				.. "own).",
			"Each approach's bike lane design, and a slip lane turning right round an island."
		)
		note(
			"Drive On: Left (Road > Size And Surface) mirrors all of this, left turns being the ones that cross traffic: right turn "
				.. "lanes beside the middle, left turns by the curb; the Slip Lane on the corner to the left, for left turns, "
				.. "as Pocket and Mixing Zone are (adding a left turn lane).",
			"With Drive On: Left all of this is mirrored (left turns by the curb)."
		)
		note(
			"No Turn On Red is for AI cars: with Turn On Red (Traffic > AI Cars) they may turn right at a red light once they've stopped (left where you drive on "
				.. "the left). On an approach with No Turn On Red they wait for green. It's kept with that approach like its turn lanes. Set it, then Apply. "
				.. "The traffic nodes there are know it at once.",
			"No Turn On Red: AI cars wait for green here, even with Turn On Red on (Traffic > AI Cars)."
		)
	end

	applyTab("Intersection", "intersection", nil, nil, {
		said = "each approach's turn lanes, see Turn Lanes", TurnLeft = true, TurnRight = true, TurnLength = true, TurnStyle = true,
		TurnArrows = true, TurnBikeDesign = true, TurnSlip = true, TurnSlipRadius = true, SlipIsland = true, TurnNoRed = true,
	})
end

function JunctionPages.platform(ui: any)
	local tabs, section, note, numberField, toggleField = ui.tabs, ui.section, ui.note, ui.numberField, ui.toggleField
	local materialField, colorField, generatedSections, applyTab = ui.materialField, ui.colorField, ui.generatedSections, ui.applyTab

	tabs.open("Platform")
	table.insert(generatedSections, section("Platform"))
	toggleField("Platform Under Road", "Platform")
	numberField("Platform Depth (below the road)", "PlatformDepth", 0.1, 500)
	numberField("Platform Overhang (each side)", "PlatformOverhang", -100, 100)
	materialField("Platform Material", "PlatformMaterial", MATERIALS)
	colorField("Platform Color", "PlatformColor")
	note(
		"A platform is a slab under the road, for bridges, ramps and other raised or climbing roads, so they don't look "
			.. "like a thin sheet from below. It runs Platform Depth below the road's bottom, out under the sidewalks, and "
			.. "Overhang past the outer edge on each side. On straights, flat bends and bridges it is one part per straight "
			.. "run of road. Where the road climbs through bends, turns a sharp corner or ends at an intersection, it "
			.. "follows the road's own pieces instead (about as many parts as the road surface, plus a strip along each "
			.. "edge for sidewalks or overhang, and never narrower than the road), so it never shows through, sticks out "
			.. "or leaves a gap; intersection corners get one under them too. A ramp with it on gets one, carried "
			.. "on under its lanes beside the highway and out under its sidewalks; the highway's own stops at its edge there "
			.. "(or under its sidewalk) until the ramp is clear of its reach. Leave it off for roads on the ground.",
		"A slab under the road, for bridges and raised roads (leave it off on the ground)."
	)

	applyTab("Platform", "platform", nil, true)
end

function JunctionPages.ramps(ui: any)
	local tabs, section, header, note, numberField, toggleField = ui.tabs, ui.section, ui.header, ui.note, ui.numberField, ui.toggleField
	local choiceField, materialField, colorField, button = ui.choiceField, ui.materialField, ui.colorField, ui.button
	local applyRampLengths, updatePoints = ui.applyRampLengths, ui.updatePoints

	tabs.open("Ramps")
	section("Highway Ramps")
	numberField("Ramp Lanes", "RampLanes", 1, 6, true, updatePoints)
	numberField("Taper Length (per lane)", "TaperLength", 5, 2000)
	numberField("Merge / Exit Lane Length (per lane)", "RampLaneLength", 0, 5000)
	button("Apply Lengths To Selected Ramps", applyRampLengths)
	note(
		"To build a ramp, set Build (Build page) to Highway Ramp and follow the steps there. A ramp's points go in "
			.. "driving order: an exit's first point is beside the highway, an entrance's last. Beside the highway the "
			.. "ramp's lanes open one at a time (an entrance's merge, outermost first): each widens over the Taper Length, "
			.. "then runs alongside for the Merge / Exit Lane Length, so an exit takes (Taper + Lane Length) x Ramp Lanes of highway "
			.. "before its first point, and an entrance as much after its last. The highway's edge line turns dashed beside "
			.. "those lanes, and its edge barrier and emergency lane open for the ramp. The ramp copies the highway's look "
			.. "and lane width; rebuilding the highway rebuilds its ramps. An exit's last point (or an entrance's first) "
			.. "on a roundabout's ring, or clicked just off its edge (within 6 studs: it joins no other road there), takes the "
			.. "ramp into it as an entry (out of it as an exit), like any road coming "
			.. "in: its last 40 studs run straight in, with curb returns, a crosswalk and a yield line. The same where that end "
			.. "comes straight at another road's edge (more than 75 degrees off it), a street's say: it joins that road at an intersection of its "
			.. "own, the road's sidewalk, barrier and bike lane opening for it. But its other end has to run along a highway: a ramp that "
			.. "goes straight off the only road it meets isn't built. Build a road there instead (Build: Road): it makes an intersection.",
		"Set Build (Build page) to Highway Ramp, then place the ramp's points in driving order."
	)

	tabs.open("Roundabouts")
	section("Roundabouts")
	do
		note(
			"To build one: on the Build page set Build to Roundabout, press Place Roundabouts and click where its center goes "
				.. "(on the ground, or right where roads cross to turn that intersection into a roundabout), or select a part "
				.. "and press Build Roundabout At Selection. Traffic goes round it counterclockwise (clockwise with Drive On: "
				.. "Left, Road > Size And Surface, which mirrors everything below: the Right Turn arrow turning left onto the ring, Lane "
				.. "Use and Fish-Hook swapping right for left, the Island Dot beside right turns instead).",
			"Set Build (Build page) to Roundabout, press Place Roundabouts and click where each goes."
		)
		-- (what the settings below make, kept up to date as they change)
		local summary = note("")
		local function describe()
			local set = Ring.settings(settingsSnapshot())
			local width, n = Ring.width(set), Ring.sides(set)
			local rc = math.max(Ring.radius(set) - width / 2, width / 2 + 3)
			local radius = rc + width / 2
			local island = rc * math.cos(math.pi / n) - width / 2
			local laneW = withSettings(set, function(): number
				return laneLayout(nil).laneW
			end)
			local lanes = set.LanesPerDirection
			local text = string.format(
				"With these settings: a ring road %g studs wide (%d lane%s, %.1f studs each) going round, its outer edge %g studs "
					.. "from the center (%g across)",
				math.round(width * 10) / 10, lanes, if lanes == 1 then "" else "s", laneW, math.round(radius * 10) / 10,
				math.round(radius * 20) / 10
			)
			if S.IslandStyle == "Flat" then
				text ..= ", paved all across (no island)."
			else
				text ..= string.format(", round an island %d studs across.", math.max(math.round(2 * island), 0))
				if island < 8 then
					text ..= " That island is very small: raise the Outer Radius or lower the Ring Width (or set them to 0)."
				end
			end
			text ..= " Placed where roads meet, it's made bigger if they need more room."
			summary.Text = text
		end
		header("Size")
		numberField("Outer Radius (0 = auto)", "RoundaboutRadius", 0, 1000, false, describe)
		note("From the center to the ring's outer edge. Auto: room for its lanes round an island about 60 studs across.")
		numberField("Ring Lanes", "RingLanes", 1, 6, true, describe)
		note("How many lanes go round it.")
		numberField("Ring Width (0 = auto)", "RingWidth", 0, 120, false, describe)
		note("The road going round, all its lanes together. Auto: each lane as wide as the road's (its Width, Road > Size And Surface"
			.. ", shared among its lanes), plus 6 (and room for a bike lane round its outer edge, with Right Bike Lane on: "
			.. "Road > Bike Lanes). A wider ring leaves less island.",
			"The ring's width. Auto: each lane as wide as the road's, plus 6.")
		numberField("Ring Sides (0 = auto)", "RingSides", 0, 120, true, describe)
		note("Straight pieces round it, about 1.5 parts each: more look rounder (an even number, 6 or more). Auto: enough to look "
			.. "round at its size.")
		header("Island")
		choiceField("Island", "IslandStyle", { "Raised", "Flat" }, describe)
		note("Raised: an island in the middle, standing over the road with a curb round it. Flat: none, the road paved all "
			.. "across (a mini roundabout).")
		numberField("Island Height", "IslandHeight", 0.05, 20)
		note("How far a raised island stands above the road.")
		numberField("Island Curb Width", "IslandCurbWidth", 0, 20)
		note("The curb round the island's edge, in the Curb Material and Color (Road > Sidewalks). 0 = none.")
		materialField("Island Material", "IslandMaterial", Config.ISLAND_MATERIALS)
		colorField("Island Color", "IslandColor")
		note("The island's top (grass by default).")
		numberField("Apron Width (0 = none)", "ApronWidth", 0, 60)
		note("A ring round the island, just above the road, that long vehicles can drive over: this wide, in the Apron "
			.. "Material and Color below.")
		materialField("Apron Material", "ApronMaterial", MATERIALS)
		colorField("Apron Color", "ApronColor")
		header("Where Roads Come In")
		choiceField("Yield Lines", "YieldLines", { "Dashed", "Shark Teeth", "None" })
		note("Marked across each road's lanes coming in, at the ring's edge: dashed bars, or shark teeth (triangles pointing "
			.. "at the traffic).")
		numberField("Crosswalk Setback", "CrosswalkSetback", 0, 200)
		note("How far back from the ring each road's crosswalk is (roads get one as set by Crosswalks, Junctions > Intersections).")
		toggleField("Entry Arrows", "EntryArrows")
		choiceField("Entry Arrow Style", "EntryArrowStyle", { "Right Turn", "Lane Use", "Fish-Hook" })
		toggleField("Island Dot On Left Turns", "EntryArrowDot")
		note("Arrows in the lanes of every road coming in, just behind the yield line. Right Turn: in each lane, one turning "
			.. "right onto the ring (the way its traffic goes round): 4 parts each; a lane with a turn arrow of its own (Turn "
			.. "Lanes, Junctions > Intersections) keeps that one. Lane Use: each lane's ways on round the ring, as one arrow: a turn "
			.. "lane's turn, the others every exit they can take (where a road leads off; one-way roads in don't count): the "
			.. "right-most lanes join the ring's outer lane, from which every exit can be reached (right, straight on, or on "
			.. "round to the left), each lane further left the next ring lane in, which takes the exits from the second one "
			.. "round on; with more lanes coming in than the ring has (two into a one-lane ring, say), every lane can take "
			.. "every exit. Fish-Hook: the "
			.. "same, a left turn's arrow hooking "
			.. "round the island (straight on branching off it). Island Dot On Left Turns: a dot standing for the island beside "
			.. "every arrow's left turn round it, in whichever lane (the outer lane's too, where it can go on round to the "
			.. "left; Lane Use, Fish-Hook). Off by default.",
			"Arrows in each lane coming in: a right turn, the exits it leads to, or fish-hooks. Off by default.")
		tabs.ungroup()
		note(
			"Roads crossing a roundabout or ending on it join it (Auto Intersections on): each stops at its edge with a curb "
				.. "return each side, and a road crossing its middle loses the part inside. Its ring also takes the other "
				.. "pages' right-side settings for its outside edge (edge line, barrier, sidewalk, emergency lane, bike lane) and "
				.. "the platform. A road's turn lanes work on its way in. These settings are kept with each roundabout; Rebuild "
				.. "Last Road rebuilds the last one with the panel's.",
			"Roads crossing or ending on a roundabout join it; each roundabout keeps its own settings."
		)
		describe()
		-- (again when settings are loaded all at once: Use Selected Road's Settings)
		tabs.ringSummary = describe
	end
end

return JunctionPages
