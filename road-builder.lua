--[[
	Road Builder - Roblox Studio plugin

	Install: Studio > Plugins tab > "Plugins Folder", copy this file into it, then restart Studio.

	Use:
	  * Select waypoint parts in order (Ctrl+Click), or a single Model/Folder whose parts are numbered,
	    then press "Build Road From Selection".
	  * Or press "Place Road Points", click in the viewport, then press "Build Road From Placed Points". Placed
	    points show as bars as wide as the road, lying across it there ("Show Placed Points As": or spheres).
	  * To connect roads, place a road's first (or last) point on a built road. On its end the point snaps onto it and the
	    new road carries that road on: with the same settings it becomes part of it (one seamless road, the fewest
	    parts), otherwise the two are joined end to end, meeting straight on with nothing stopping short at the joint
	    (and the one carried on from moves with it when rebuilt). Joined to a wider road (more lanes into fewer), the
	    narrower one widens at the joint to meet it, its lanes merging over the Lane Merge Taper (Road tab; round its bends
	    too). Their
	    heights run on smoothly through the joint, as on
	    one road (the old road's end may level out into the new one), and a new road turning sharply right after the
	    joint curves round wide enough not to fold (a next point placed back behind the end turns it back round; one so
	    close beside the end that no curve could reach it without folding gets a straight piece out of the joint and a
	    corner, as with Smooth Curves off). On its side the point snaps onto its middle and they meet at an intersection
	    (Auto Intersections). Start on one road's end and finish on another's to link the two. Drag a placed point off
	    the end to let go of it. A Model Template road carries on only one built with the same template (as one road),
	    and meets any road (either style) at an intersection.
	  * Ctrl+Z undoes a build. "Rebuild Last Road" re-runs the last build with the settings changed since.
	  * "Insert Example Roads" (Build tab) builds a set of real roads round the camera's focus (past any roads already
	    there), each with settings of its own: a divided highway with barriers and emergency lanes, an exit and an
	    entrance ramp to a one-way frontage road, T intersections, an intersection with a left turn lane and a
	    roundabout, signs (Workspace > Example Road Signs) saying what made each. Ctrl+Z takes them all away.
	    "Use Selected Road's Settings" puts the settings any selected road (or ramp) was built with onto the panel, to
	    build roads like it.
	  * "Save Road Points" keeps the waypoints of the selected roads (or every road) as parts numbered in order, a folder
	    for each road in Workspace > Saved Road Points. With "Keep Road Points" on (off by default), every road you build
	    keeps them too, and after moving some (or adding some: one named 3.5 goes between 3 and 4, or deleting some),
	    selecting a road's folder and pressing "Build Road From Selection" rebuilds that road through them with its own
	    settings (or builds it again, if it was deleted); off, any selected points build a new road, as always.
	  * "Union Parts" (Build tab, off by default) merges each road's plain parts into unions after it's built: those of
	    one look (material, transparency, collision; each keeps its colors) about 40 to a union, near one another, so a
	    road is a handful of instances. Building takes longer, and a union can't be edited part by part (rebuild the road);
	    MeshParts and parts carrying a decal or texture stay as they are, as does any batch whose union fails.
	  * The first time the panel opens it offers a tutorial, Quick or In-Depth (or Skip), that shows round the panel a
	    step at a time, outlining what each step is about and asking you to try it. Quick covers the basics (choosing
	    what to build, placing points, building, changing settings, rebuilding, crossing roads, saving points); In-Depth
	    goes through every tab and what each part of it does. Each goes on by itself once you've tried a step, or press
	    Next / Skip Step. Quit Tutorial ends it at any step, and "Start Tutorial" (Build tab) offers the choice again.
	  * The panel's settings come in tabs (Build, Road, Markings, Median, Barriers, Sidewalks, Bike Lanes, Intersections,
	    Emergency, Platform, Ramps, Roundabouts, MeshParts, Advanced): the buttons along its top show one at a time, and
	    the status along its bottom shows whichever is open. The build buttons are on the Build tab and Road Style on the
	    Road tab (with Model Template, the tabs only generated roads use are hidden); how the points become a path (Height
	    Offset, Smooth Curves, Simplify, Smooth Climbing Bends, Closed Loop) is at the top of Advanced.

	Road styles:
	  * Generated: road, corners and markings are built from parts using the panel settings: Parts, or for any kind
	    of piece (road, lines, barriers, sidewalks, median, emergency lanes, bike lanes, platform) plain MeshParts, a
	    MeshPart brick in place of each block part (MeshParts tab; wedges and cylinders stay parts), or for the road and
	    its lines a custom mesh.
	  * Model Template: a template Model (a built-in preset, or your own) is swept along the path. The path runs
	    through the model's pivot along its -Z axis (or X). Parts spanning the whole template length are stretched
	    once per bend (tiled instead if they carry a Decal or a textured mesh); shorter parts and nested Models
	    repeat every template length. Optional attributes on the template's children:
	      RoadMode = "Stretch" | "Tile" | "Repeat" | "Ignore"      RoadSpacing = studs between repeats
	    Thin strips and blocks lying on a wider strip (lines, dashes: up to 0.5 studs above it) are laid along their
	    own line where the road climbs while turning or changes grade, so they follow its surface.
	    "Insert Example Road Template" (Road tab) puts a working one (Example Template: a street, a divided road or a
	    highway) in Workspace > RoadTemplates, each part labelled with what it does (the labels in a Guide folder with
	    RoadMode = Ignore, left out of roads), to look at or copy.
	    At intersections (Intersections tab: Auto Intersections, Join Within, Corner Radius / Segments) a template road's
	    deck (its road surface: the parts level with the widest near the pivot) is what roads meet. Stopping at another
	    road, everything on its deck runs on to that road's edge (cut at a slant with a wedge) and what lies beyond its
	    deck (a verge, a sidewalk) follows the curb returns round onto the other road (the corners at least that much
	    rounder than it is wide); carrying on, it opens what lies beyond its deck and by its edges (edge lines, rails)
	    over the mouth, what lies in its middle (lines, a median, a barrier, the deck filled in under them) across the
	    junction, and leaves out what repeats along it there. Templates should be symmetric about the pivot, and keep
	    level across a junction (they can't twist to meet a road climbing along its edge).

	Barriers (Generated): a median barrier between two solid lines, and edge barriers on either side (the shoulder
	widens to keep them off the edge lines). Concrete, Guardrail (rail + posts), or any part, MeshPart, union or
	Model ("Use Selected As Custom Barrier"): it stands on its lowest point and runs along its longer side; parts
	spanning its length stretch along each straight run (or tile), shorter parts and nested Models repeat (the same
	attributes as a template's; what has RoadMode = Ignore takes no room). "Insert Example Barrier" puts a working one
	in the Workspace, labelled the same way.

	Emergency lanes (Generated): an empty lane on either side between the edge line and the road edge. "Same As
	Road" only moves the edge line in (no parts); "Custom" lays one thin surface part per straight run over it, in
	its own material and color, with an optional tiled Texture. Ramps take them over from the side they join.

	Sidewalks (Generated): a raised slab outside the road's Width on either side, its top Curb Height above the road,
	with an optional curb strip in its own material: one part per straight run (two with a curb). An edge barrier on
	that side stands on the sidewalk's outer edge. Sidewalks open where a ramp leaves the road. Sidewalk Style Basic
	(the default) keeps them that plain; Detailed rounds the curb's top edge on the road side (Curb Rounding: two parts
	more per run), cuts grooves (joints) across the slab every Joints Every studs along each straight run (a part more
	per joint), and where a crosswalk meets the sidewalk lays a ramp down to the road at each end of the crosswalk (at
	an intersection corner no crosswalk reaches, in the middle of its curb return instead) (Corner Ramps: about five
	parts each), the sidewalk either side sloping smoothly down into it (flares) and level behind
	it (a landing), with a tactile warning pad on its foot (Tactile Paving: Textured, one bumpy plate; Domes, rows of
	raised bumps; or None).

	Bike lanes (Generated, off by default; Bike Lanes tab): a lane along either side between the edge line (the bike
	lane's white line, always drawn) and the road edge (or an emergency lane outside it), its width taken out of the
	road's Width: painted in its own material and color (one part per straight run) or plain road, with a bike symbol
	(a bicycle upright to its traffic, 12 parts) about every Symbol Every studs. Bike Lane Position "Next To Sidewalk"
	puts it past an emergency lane instead, at the road's edge (by the curb, sidewalk or an edge barrier), with a white
	line of its own between the two. Before an intersection where traffic turns across it, its line and paint turn to
	short dashes (Dashed Before Turns); beside added turn lanes the turn lane lies past it instead (a bike pocket, dashed
	where traffic weaves across to reach it, on both sides once the turn lane opens up; Next To Sidewalk, it moves out
	with the edge, the turn lanes inside it); Bike Crossings carries it across the mouth of each road joining it (curving
	over where added turn lanes move it over at either side), and across a road it crosses (from its crosswalk on the
	one side to the other's), in dashed lines and paint; wherever it's dashed, each dash of its lines lies beside one of
	its paint, square across from it (round bends and roundabouts too); stop lines reach across it; into a roundabout it
	ends before the crosswalk, unless the ring has a bike lane round its outer edge (the ring takes Right Bike Lane, like
	the other right-side settings): then it runs on to the yield line, the ring's dashed across each road's mouth; at a
	highway ramp it carries on past the ramp's lanes, which start outside it (dashed all along them, where traffic weaves
	across it to or from them), the
	ramp as wide past its lanes as off the road without it. A ramp has none. With Markings As: Texture and "Bike Lanes In
	Texture", the paint, lines and symbols are painted into the marking texture (the symbols in a second image) instead
	of built from parts. Each way into an intersection has a bike lane design of its own (Intersections tab, Pick
	Approach: Bike Lane Design): Conventional (as above), Separated (a separator between it and the lanes beside it
	over the Turn Lane Length before the junction and as far past it: a raised curb strip, or with Bike Lane Separator
	"Painted Buffer" two lines hatched between), Pocket (a right turn lane added past it), Mixing Zone (a right turn
	lane added that it merges into, dashed where it does, a shared-lane mark in the lane from there) or Protected
	Corner (separated right up to the junction, a round-ended corner island at each corner, no dashes before it).
	Right turn lanes added where it's Conventional, Separated or Protected Corner go inside it, the bike lane staying by
	the curb (moving out with the widened edge) and traffic turning across it at the corner; round a slip lane's island
	it's always between them and the lanes going on, as for Pocket.

	Platform (Generated, off by default): a slab under the road (bridges, ramps, raised or climbing roads), Platform
	Depth below its bottom and Overhang past its outer edges (sidewalks included): one part per straight run, or on
	climbing bends, sharp corners and where it ends at an intersection the road's own pieces again, lowered (closed
	underneath even where the road dips or folds). Intersection corners get one under their pavement and curb
	sidewalks. A ramp with it on carries it on under its lanes beside the highway and out under its sidewalks; the
	highway's own stops at its edge there (or under its sidewalk) until the ramp is clear of its reach.

	Custom materials: every Material setting (road, lines, barriers, sidewalks, curbs, emergency lanes, platform)
	can also be one of your own MaterialVariants made in the Material Manager (kept in MaterialService); the lists
	offer them after the built-in materials. A built-in material's name always means the built-in material, and a
	custom material that has since been deleted or renamed builds as that setting's default (with a warning).

	Intersections (Generated, part markings, "Auto Intersections" on): roads that cross with their surfaces within
	"Join Within" studs of each other in height, or where one ends at (or reaches) another, join whenever either is
	built. The wider road (at a T, the one running through) carries on whole; the other is cut back to its edge and
	meets it flush, easing its height to it (one box on the flat, level with the major road out past its marks and
	easing back to its own heights from there, so one climbing away from the junction doesn't fold up all at once past
	them; where the major road climbs across its end, it twists into that slope over a few short pieces, each within the
	Max Bend). Center and lane lines stop at the
	junction; edge lines, barriers, emergency lanes and sidewalks open over its mouth; the corners round off (Corner
	Radius, in Corner Segments wedge pairs) with the sidewalks following them, and an edge barrier too where both roads
	have one there (round the sidewalk's back, or along the curb; round a corner too tight for that, the two roads'
	barriers run on to where their lines cross and meet there, mitred); stop lines and crosswalks (Zebra or two
	Lines) mark the approaches, square across each road (one stopping there runs straight in under them), each crosswalk
	from curb to curb just past both corners' curb returns, so it runs from sidewalk to sidewalk wherever turn lanes
	or a road meeting at a slant move a corner out, lying on the road even where it slopes across. Roads further apart in height pass
	over one another. Building or moving a road rebuilds the roads it meets (or met). Each way into an intersection
	can have its own left and right turn lanes (Intersections tab, Pick Approach): marked on its own lanes, or added
	(the road widens before the stop line, the road that stops there and the one running through alike: on a two-way
	road the left turns lie beside its middle with the lanes going on moved out past them and the right turns past
	those, so it widens on the side traffic arrives on alone and its median stays put, lined up across the
	intersection; where there's no room for that, or at a T no road leaves on that side, the lanes coming the other way
	move out for the left turns instead. At a T, the road running through only turns toward the side the other leaves
	from, and where roads end on it from both sides at one spot, one set of turn lanes for each way along it there).
	They stay with their intersection as roads are rebuilt, moved, carried on or taken into another. Each way in can
	also have a slip lane (Pick Approach: Slip Lane): the corner on its right rounded wide enough for a lane round a
	triangular island (Slip Lane Island: a raised curb, or painted as an outline; Slip Lane Radius: its curb return's
	radius, 0 for automatic, larger for a bigger island), a yield line where it meets the other road. Right turn lanes
	(added, or the road's own with Existing Lanes) go on round the island as the slip lane, its side along their inner
	line (their arrows before its nose, the stop line across the lanes going on alone, a bike lane beside it carried on
	to the stop line; its own lanes turning past a bike lane by the curb are added instead, the bike lane between them
	and the lanes going on); with none, traffic leaves the outer lane for it, crossing a bike lane in short dashes
	there. The crosswalks run to the island (the one across the other road landing on it), and one crosses the slip lane
	from it to the corner. Beside the lanes leaving an intersection, lines and bike lanes run right up to its crosswalk
	(the stop line's depth is kept clear beside the lanes coming in alone). A road crossing
	itself, or ending on its own side,
	meets itself the same way (the pass that comes first carries on). Three or more roads crossing at one spot (the
	narrower ones crossing one another inside the widest) make one intersection: the widest carries on and each of
	the others stops at it, clear of the others, a curb return rounding the corner between neighbors; roads crossing
	one another just outside it are separate intersections too close together (a short piece of road between them
	is left out, and the status says so). Short roads meet the same way: curb returns get smaller where a road ends
	close by, a stub too short for the straight run in is laid straight all the same, and one too short for a crosswalk
	or stop line goes without; added turn lanes take as much of a short road as they can. "Guide Lines" (Intersections
	tab, None by default) dashes lines through the intersection from turn lanes (Turn Lanes, one or more, added or
	existing): from each line between two turning together, and between them and a lane beside them, where the
	crosswalk (or stop line) ends, curving into the line as many lanes over among the lanes they turn into on the road
	they join; "Turns And Straight" also carries the lines between lanes going straight on across it.

	Highway ramps (Generated, part markings): build the highway, set "Build" to Highway Ramp and press "Place Ramp
	Points". For an exit, click the highway near its edge where the ramp leaves it (the point snaps beside the edge),
	then along the ramp in driving order; an entrance finishes on the highway instead, and a ramp between two
	highways does both. The panel says what the ramp will do, or what stops it, as you click. Beside the highway
	the ramp's lanes open (or merge) one at a time over a taper and run alongside before it peels away tangentially;
	the highway's edge line turns dashed beside them and its edge barrier and emergency lane open up to the gore's
	nose. The ramp meets the highway edge to edge and level with it (where it starts out over the highway's edge, it
	stops at that edge), keeps to the highway's height up to the nose, then eases to its next waypoint (keeping the
	grade at both ends), so it never dips, kinks or steps there. Past a bike lane the ramp's lanes start outside it and
	the bike lane carries on through (in short dashes all along the ramp's lanes beside it, from the taper's start to
	where they leave or join, so traffic may weave across it anywhere there), and with sidewalks the ramp has
	its own (the outer one carrying on from the highway's, the inner one from the gore's raised island), its barriers
	standing on them as the highway's do and its platform reaching under them. A ramp ending (or starting) on a
	roundabout's ring, or just off its edge (within 6 studs, where it joins no other road), carries on into it as an
	entry (or exit) of its own look: its last stretch (up to 40 studs) runs
	straight in with curb returns, crosswalk and yield line, as any road coming in. So does one ending (or starting) by a
	road's edge but meeting it too steeply to merge (or peel off) along it - more than 75 degrees off it, a street it
	climbs away from, say: it joins that road at an intersection of its own, the road opening its sidewalk, barrier and
	bike lane there with curb returns. Every road keeps its waypoints and
	settings in attributes (RoadBuilderId, RoadBuilderData), so ramps can find and follow the highway, and rebuilding a
	highway rebuilds its ramps.

	Roundabouts (Generated, part markings): set "Build" to Roundabout, press "Place Roundabouts" and click where each
	one's center goes (or select a part and press "Build Roundabout At Selection"); the Roundabouts tab sets its size,
	lanes, island (raised, with a curb and an optional apron, or flat) and yield lines, each field explained there, with
	a line saying what they'll build. Size and ring width are automatic by default, and a roundabout placed where roads
	meet (on an intersection, say) is made big enough for them all to come in with room for their corners. Its ring is
	a one-way loop, traffic going round counterclockwise; roads crossing it or ending on it come in as entries (Auto
	Intersections), each with curb returns, a yield line (dashed or shark teeth) and its crosswalk set back from the
	ring, the part of a road inside the ring left out. Turn lanes work on the way in (added ones reach on past the
	crosswalk). "Entry Arrows" (off by default) marks an arrow in each lane coming in, just behind the yield line: Entry
	Arrow Style "Right Turn" (the default) turning right onto the ring the way its traffic goes round (a lane with a
	turn arrow of its own keeps that), "Lane Use" each lane's ways on round it as one arrow (a turn lane's turn, the
	others straight on, the left-most left as well and the right-most right as well where no turn lane takes those),
	showing only the ways a road leads off round the ring (no right branch where none leaves to the right, say),
	"Fish-Hook" the same with a left turn's arrow hooking round the island; "Island Dot In Left Lane" adds the island's
	dot beside the left-most lane's left turn. A ring with Right Bike Lane on has a bike lane round its outer edge.

	Advanced Settings (the Advanced tab): first the path settings (how the points become a path: Height Offset, Smooth
	Curves and their tolerance, Simplify Curves & Inclines, Smooth Climbing Bends, Closed Loop), then the fine tuning
	behind every build - marking thickness and lift, the height steps between overlapping pieces, how climbing bends are
	cut, barrier joints, intersection angles, placed-point bar size and more, with a reset. Like every setting they are
	kept with each road, so a road always rebuilds with its own.

	Part-count optimizations:
	  * Curves are sampled as a centripetal Catmull-Rom spline (heights as a shape-preserving cubic, so they never
	    swing past the waypoints), then fitted with the longest chords that stay within the Curve Tolerance (the
	    polyline straddles the curve sideways), so straight runs collapse into one part.
	  * A road that turns while it climbs is twisted, so flat pieces would meet with a small step. With Smooth
	    Climbing Bends (Generated, part markings) the pieces around such bends are laid as triangles (wedges), level
	    across the road, so the surface is seamless; their diagonals are chosen so neighbouring pieces meet at the
	    change in grade alone wherever they can, and only where the inner edge climbs much steeper than the outer are
	    they cut into strips across (narrower towards the inside where that helps). Pieces are kept within the Max
	    Bend of each other, which only adds pieces on crests, dips and climbing bends: flat roads and even grades
	    stay one part per straight run. Otherwise such curves are re-fitted with the longest chords that keep every
	    step within the Slope Step (each chord turns only as much as its grade allows). Markings and template lines
	    ride over the surface instead of sinking into it.
	  * Bends use mitered overlaps (zero extra parts); only turns sharper than the Miter Limit get one filler cylinder,
	    and lines arc around it with as few chords as weave within the Curve Tolerance. On the flat, "Level Flat
	    Bends" (Advanced Settings, on by default) instead cuts both pieces back to the inside of the bend and fills
	    each side out to the corner with a wedge (2 parts per bend), and a sharp corner gets two wedges and a bevelled
	    triangle (4 parts) instead of the cylinder, so the surface is exactly level rather than every other piece
	    sitting a hair higher; turn it off for the fewest parts.
	  * "Simplify Curves & Inclines" trades exactness for parts: every piece takes up to a fixed step of a bend
	    (12 degrees by default) whatever the curve's radius, crests and climbing bends may fold more between pieces,
	    and climbing bends take one extra strip at most, so roads often need a third to half the parts, still
	    seamless and within the Curve Tolerance in height.
	  * Solid lines use one part per bend, dashes one part each. Markings have touch and shadows off, and collision and
	    query off too unless "Markings Can Collide" (Markings tab) is on.
	  * Or "Markings As: Texture": zero marking parts, one Texture per road piece (generated image, uploaded once).
	  * Barriers are stretched along each straight run: one part per bend (guardrail posts add one each).
	  * A ramp's lane beside the highway is one strip per highway piece, and each tapering lane one flat wedge.
	  * An intersection only splits the road that stops at it; it adds its corner wedges (plus a curb piece per
	    segment with a sidewalk), stop lines and crosswalk stripes.
	  * A roundabout's ring is paved as one slab across its polygon (a box and a wedge each side per strip, about 1.5
	    parts per side, the island standing on it as 1 to 3 cylinders) rather than a strip per side.
	  * Template strips are mitered per strip (no gaps or overlaps poking out), and identical touching blocks in a
	    template are merged first, so a template built from many small pieces still emits few parts.
	  * Pieces are cloned from one prepared template into an unparented Model that is inserted in a single step.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")
local AssetService = game:GetService("AssetService")
local InsertService = game:GetService("InsertService")

local SETTINGS_KEY = "RoadBuilder_Settings_v1"
local POINTS_FOLDER = "RoadBuilderPoints"
local ROADS_FOLDER = "Roads"
local MAX_PART = 2040 -- Roblox caps part sizes at 2048 studs
local LEVEL_STEP = 0.02 -- overlapping road pieces alternate height by this much so they never z-fight
local MARK_H, MARK_TOP = 0.12, 0.08 -- marking thickness, and how far its top sits above the road surface
local MARK_SINK = MARK_TOP / 8 -- the most a marking may dip toward the road where climbing pieces overlap
local LEVEL_GAP = 4 -- road surfaces further apart than this vertically are separate levels (spiral turns, bridges)
-- With Smooth Climbing Bends, joints where flat pieces would meet with a step over this are filled with wedges instead
local SMOOTH_STEP = 0.02
-- most strips a piece laid as triangles is cut into across the road (see roadSurface; fewer at larger Max Bends)
local MAX_STRIPS = 8
-- pieces climbing more than this (rise over run) are on an incline: where they overlap at a bend they take turns in
-- height only where their surfaces lie within a Level Step of each other (further apart they cross at a slant)
local FLAT_GRADE = 0.01
-- a line crossing the fold of a piece laid as two triangles bends with it where it would sit further off it than this
local FOLD_GAP = 0.03
-- emergency lane surfaces sit just above the highest road piece (3 levels) and below the markings
local SHOULDER_TOP = 0.06
-- barrier joints on a slope: the widest hole allowed where boxes meet; and how far a barrier's line may be
-- straightened (dropping points it passes within this of) to save parts (see emitBarrier)
local JOINT_HOLE, STRAIGHTEN = 0.008, 0.05
-- how far a barrier (and a guardrail's posts) reaches down into the road below its line, besides any step there: it
-- stands in the road however the surface tilts under it, but never through it, where it would show underneath
local BARRIER_SINK = 0.25
-- roads meeting at a shallower angle than this (its sine) make no intersection; a curb return reaches at most this
-- many corner radii along each edge (at sharp corners)
local MIN_JOIN_SIN, CURB_CAP = math.sin(math.rad(25)), 2.5
-- placed points shown as bars across the road: their height and depth along it
local POINT_BAR_HEIGHT, POINT_BAR_LENGTH = 0.4, 2
local ROT_X = CFrame.Angles(0, math.pi / 2, 0)

local MATERIALS = {
	"Asphalt", "Concrete", "Pavement", "Slate", "Basalt", "Cobblestone", "Brick",
	"Granite", "Limestone", "Ground", "Sand", "Rock", "SmoothPlastic", "Plastic",
}
local MARK_MATERIALS = { "SmoothPlastic", "Plastic", "Neon", "Concrete", "Pavement" }
local CENTER_STYLES = { "Dashed", "Solid", "Double", "None" }
local LANE_STYLES = { "Dashed", "Solid", "None" }
local MARKING_STYLES = { "Parts", "Texture" }
local AXES = { "Z", "X" }
local COLLISIONS = { "Box", "Hull", "Default", "PreciseConvexDecomposition" }
local STYLES = { "Generated", "Model Template" }
local TEMPLATES_FOLDER = "RoadTemplates"
local TEMPLATE_TAGS = {
	Road = "RoadBuilder_RoadMesh",
	Marking = "RoadBuilder_MarkingMesh",
	Model = "RoadBuilder_Template",
	Barrier = "RoadBuilder_Barrier",
}
local BARRIER_TYPES = { "Concrete", "Guardrail", "Custom" }
local BARRIER_FITS = { "Stretch", "Tile" }
local BARRIER_MATERIALS = {
	"Concrete", "Metal", "DiamondPlate", "CorrodedMetal", "Brick", "Granite", "Slate", "Wood", "WoodPlanks",
	"SmoothPlastic", "Plastic",
}
local SHOULDER_LOOKS = { "Same As Road", "Custom" }
local STOP_LINE_MODES = { "All Approaches", "Minor Road", "None" }
local CROSSWALK_MODES = { "Where Sidewalks", "Always", "Never" }
local CROSSWALK_STYLES = { "Zebra", "Lines" }
-- how placed points show: a bar across the road as wide as it (its footprint before it's built), or a sphere
local POINT_MARKERS = { "Road Width", "Sphere" }

local DEFAULTS = {
	Style = "Generated",
	Template = "Two-Lane Road",
	TemplateAxis = "Z",
	Width = 24,
	Thickness = 1,
	HeightOffset = 0.1,
	RoadMaterial = "Asphalt",
	RoadColor = { 55, 55, 60 },
	Smooth = true,
	CurveTolerance = 0.1,
	SlopeTolerance = 0.25,
	SmoothSlopes = true,
	SmoothAngle = 2,
	Closed = false,
	CornerFill = true,
	MiterLimit = 50,
	RoadShadows = false,
	TwoWay = true,
	LanesPerDirection = 1,
	CenterLine = "Dashed",
	CenterColor = { 245, 195, 30 },
	LaneLines = "Dashed",
	EdgeLines = true,
	-- a one-way road's left edge line: in the Center Color (as on a divided road, carrying on a two-way road's center
	-- line where it splits in two) or the Line Color
	OneWayLeftEdge = "Center Color",
	EdgeInset = 1,
	LineWidth = 0.5,
	DashLength = 8,
	GapLength = 12,
	MarkingColor = { 240, 240, 240 },
	MarkingMaterial = "SmoothPlastic",
	MarkingStyle = "Parts",
	MarkingTextureId = "",
	-- marking parts (lines, crosswalks, stop lines, arrows, bike lane paint and symbols, an emergency lane's own surface)
	-- collide (and raycasts hit them): off, they don't, nothing bumping over them
	MarkingsCollide = false,
	RoadMesh = false,
	RoadMeshId = "",
	MarkingMesh = false,
	MarkingMeshId = "",
	MeshAxis = "Z",
	MeshTile = 0,
	MeshCollision = "Box",
	-- what each kind of piece is built from: "Part", or "MeshPart" (a plain MeshPart brick, no mesh of its own, in place
	-- of each block part; wedges and cylinders stay parts)
	RoadAs = "Part",
	LinesAs = "Part",
	BarriersAs = "Part",
	SidewalksAs = "Part",
	MedianAs = "Part",
	ShouldersAs = "Part",
	BikeLanesAs = "Part",
	PlatformAs = "Part",
	MedianBarrier = false,
	LeftBarrier = false,
	RightBarrier = false,
	BarrierType = "Concrete",
	BarrierHeight = 2.8,
	BarrierWidth = 1.5,
	BarrierMaterial = "Concrete",
	BarrierColor = { 190, 190, 185 },
	PostSpacing = 10,
	MedianWidth = 6,
	-- a two-way road's median: "None" (just the center line), "Painted" (two lines Median Width apart), "Raised" /
	-- "Grass" (an island between them), "Turn Lane" (a two-way left-turn lane); a Median Barrier stands in any but that
	MedianType = "None",
	MedianMaterial = "Concrete",
	MedianColor = { 170, 170, 165 },
	BarrierFit = "Stretch",
	RampLanes = 1,
	TaperLength = 60,
	RampLaneLength = 80,
	LeftShoulder = false,
	RightShoulder = false,
	ShoulderWidth = 8,
	ShoulderLook = "Same As Road",
	ShoulderMaterial = "Concrete",
	ShoulderColor = { 120, 120, 125 },
	ShoulderTextureId = "",
	ShoulderTileSize = 8,
	-- bike lanes (Bike Lanes tab): each side, Bike Lane Width out of the road's Width between the edge line (the bike
	-- lane's line, in the Line Color, always drawn) and the emergency lane or road edge; painted (a surface of its own in
	-- Bike Lane Material and Color) or plain road; a bike symbol every Bike Symbol Spacing studs; before an intersection
	-- where traffic turns across it, its line dashed for Bike Dash Length studs (beside an added turn lane, the turn lane
	-- outside it instead: a bike pocket, dashed where traffic weaves across); and (Bike Crossings) dashed lines and paint
	-- across the mouths of roads joining it, and across a junction it crosses. Bike Lane Position: "Next To Traffic"
	-- (beside the edge line) or "Next To Sidewalk" (past an emergency lane on that side, at the road's edge, with a line
	-- of its own between the two). Bike Lanes In Texture: with texture markings, its paint, lines and symbols painted into
	-- the marking texture (the symbols a second one) instead of built from parts
	LeftBikeLane = false,
	RightBikeLane = false,
	BikeLaneWidth = 6,
	BikeLanePaint = true,
	BikeLaneMaterial = "SmoothPlastic",
	BikeLaneColor = { 76, 160, 90 },
	BikeSymbols = true,
	BikeSymbolSpacing = 150,
	BikeDashLength = 40,
	BikeCrossings = true,
	BikeLanePosition = "Next To Traffic",
	BikeLanesInTexture = false,
	PointMarker = "Road Width",
	-- every road built keeps its points as numbered parts (see SavedPoints), and a road's folder of them selected, Build
	-- Road From Selection rebuilds that road through them; off, points are only kept with Save Road Points, and any
	-- selected points build a new road
	KeepRoadPoints = false,
	-- after building, each road's plain parts of one look are merged into a few unions (see Materials.unionModel)
	UnionParts = false,
	Simplify = false,
	SimplifyAngle = 12,
	LeftSidewalk = false,
	RightSidewalk = false,
	SidewalkWidth = 6,
	CurbHeight = 0.5,
	SidewalkMaterial = "Pavement",
	SidewalkColor = { 190, 190, 185 },
	CurbWidth = 0,
	CurbMaterial = "Concrete",
	CurbColor = { 160, 160, 155 },
	-- sidewalks' look: Basic (a plain slab and curb) or Detailed: the curb's top edge on the road side rounded (Curb
	-- Rounding studs), grooves (joints) across the slab every Joints Every studs along each straight run, and a ramp down
	-- to the road at each end of a crosswalk (or in the middle of an intersection corner's curb return no crosswalk
	-- reaches: Corner Ramps), flared either side, with a tactile warning pad on it
	-- (Tactile Paving: Textured, one bumpy-looking plate, or Domes, rows of raised bumps on one; None)
	SidewalkStyle = "Basic",
	CurbRounding = 0.25,
	SidewalkJoints = 6,
	CornerRamps = true,
	TactilePaving = "Textured",
	TactileColor = { 245, 200, 30 },
	Platform = false,
	PlatformDepth = 2,
	PlatformOverhang = 0,
	PlatformMaterial = "Concrete",
	PlatformColor = { 150, 150, 145 },
	AutoIntersections = true,
	JoinDistance = 4,
	StopLines = "All Approaches",
	StopLineWidth = 1.5,
	StopLineGap = 2,
	Crosswalks = "Where Sidewalks",
	CrosswalkStyle = "Zebra",
	CrosswalkWidth = 8,
	StripeWidth = 2,
	StripeGap = 2,
	CornerRadius = 8,
	CornerSegments = 3,
	LevelBends = true,
	MergeTaper = 6,
	-- (the panel's turn-lane fields, applied to one approach at a time: see the Intersections section)
	TurnLeft = 0,
	TurnRight = 0,
	TurnArrows = false,
	TurnLength = 60,
	TurnStyle = "Existing Lanes",
	-- (and the approach's bike lane design there: "Conventional", "Separated" (a separator between it and the lanes),
	-- "Pocket" (between the lanes going on and a right turn lane), "Mixing Zone" (into a right turn lane shared with
	-- bikes) or "Protected Corner" (separated, with a corner island at each corner); and a slip lane: a channelized right
	-- turn round an island at its corner, its curb return TurnSlipRadius studs in radius (0: automatic, twice the Corner
	-- Radius and at least 4.5 lanes wide; larger makes the island bigger))
	TurnBikeDesign = "Conventional",
	TurnSlip = false,
	TurnSlipRadius = 0,
	-- the separator of a Separated or Protected Corner bike lane, and a slip lane's island: "Raised Curb" or painted
	BikeSeparator = "Raised Curb",
	SlipIsland = "Raised Curb",
	-- dashed lines guiding traffic from turn lanes through an intersection (Intersections tab): "None", "Turns" (from the
	-- lines between turn lanes and beside them, into the lanes they turn into) or "Turns And Straight" (and the lines
	-- between lanes going straight on, carried across)
	GuideLines = "None",
	-- roundabouts (Build: Roundabout, see Ring): the ring's outer edge this far from its center (0: its ring's width and 32
	-- more; made bigger where the roads meeting it need room, see Ring.fit), Ring Width wide (0: 12 studs a lane and 6) with
	-- Ring Lanes, Ring Sides pieces round (0: as many as keep it round); its island Raised (a curb round its top in Island
	-- Material, Island Height over the road) or Flat (none: the road all across), an apron (a ring Apron Width wide, a
	-- little raised) round it; where roads come in, a yield line at the ring (Dashed, Shark Teeth or None), the
	-- crosswalk Crosswalk Setback back from it, and (Entry Arrows) an arrow in each lane coming in: Entry Arrow Style
	-- "Right Turn" (turning onto the ring), "Lane Use" (each lane's ways on round it: left, straight on, right, or more
	-- in one, only where a road leads off that way) or "Fish-Hook" (the same, a left turn's arrow hooking round the
	-- island), Entry Arrow Dot: in the left-most lane, a dot standing for the island beside its left turn's arrow (Lane
	-- Use, Fish-Hook)
	RoundaboutRadius = 0,
	RingWidth = 0,
	RingLanes = 1,
	RingSides = 0,
	IslandStyle = "Raised",
	IslandHeight = 0.6,
	IslandCurbWidth = 1,
	IslandMaterial = "Grass",
	IslandColor = { 85, 115, 55 },
	ApronWidth = 0,
	ApronMaterial = "Cobblestone",
	ApronColor = { 165, 155, 140 },
	YieldLines = "Dashed",
	CrosswalkSetback = 20,
	EntryArrows = false,
	EntryArrowStyle = "Right Turn",
	EntryArrowDot = false,
	-- Advanced Settings: the constants above, kept with each road (see applyTuning)
	MarkThickness = 0.12,
	MarkLift = 0.08,
	ShoulderLift = 0.06,
	LevelStep = 0.02,
	LevelGap = 4,
	SmoothStep = 0.004,
	MaxStrips = 8,
	FlatGrade = 0.01,
	FoldGap = 0.03,
	JointHole = 0.008,
	Straighten = 0.05,
	BarrierSink = 0.25,
	MinJoinAngle = 25,
	CurbCap = 2.5,
	PointBarHeight = 0.4,
	PointBarLength = 2,
	-- (which defaults the tuning above was stored under: see readRoad)
	TuningVersion = 2,
}

-- (any: a table this size, read everywhere, would cost the type checker more than it allows for the whole script)
local S: any = table.clone(DEFAULTS)
do
	local saved = plugin:GetSetting(SETTINGS_KEY)
	if type(saved) == "table" then
		for k, v in saved do
			if DEFAULTS[k] ~= nil and type(v) == type(DEFAULTS[k]) then
				S[k] = v
			end
		end
		-- (Smooth Step's old default, 0.02, left steps a climbing bend's edges show: the new one replaces it)
		if saved.TuningVersion == nil and saved.SmoothStep == 0.02 then
			S.SmoothStep = DEFAULTS.SmoothStep
		end
	end
end

-- Puts the Advanced Settings in force: the constants above take them (a road builds with its own, see withSettings).
local function applyTuning()
	MARK_H = math.max(S.MarkThickness, 0.01)
	MARK_TOP = math.clamp(S.MarkLift, 0.001, MARK_H - 0.005)
	MARK_SINK = MARK_TOP / 8
	SHOULDER_TOP = math.max(S.ShoulderLift, 0.001)
	LEVEL_STEP = math.max(S.LevelStep, 0.0005)
	LEVEL_GAP = math.max(S.LevelGap, 0.1)
	SMOOTH_STEP = math.max(S.SmoothStep, 0.0005)
	MAX_STRIPS = math.clamp(math.round(S.MaxStrips), 1, 32)
	FLAT_GRADE = math.max(S.FlatGrade, 0)
	FOLD_GAP = math.max(S.FoldGap, 0.001)
	JOINT_HOLE = math.max(S.JointHole, 0)
	STRAIGHTEN = math.max(S.Straighten, 0)
	BARRIER_SINK = math.max(S.BarrierSink, 0.01)
	MIN_JOIN_SIN = math.sin(math.rad(math.clamp(S.MinJoinAngle, 1, 89)))
	CURB_CAP = math.max(S.CurbCap, 0.1)
	POINT_BAR_HEIGHT = math.max(S.PointBarHeight, 0.01)
	POINT_BAR_LENGTH = math.max(S.PointBarLength, 0.05)
end
applyTuning()

local function save()
	plugin:SetSetting(SETTINGS_KEY, S)
	applyTuning()
end

local function toColor(t: any): any
	return Color3.fromRGB(t[1], t[2], t[3])
end

-- Custom materials: any material setting can name a custom material (a MaterialVariant made in the Material Manager,
-- kept in MaterialService) instead of a built-in one. A built-in material's name always means the built-in material.
-- One table of functions (made in a function of its own: the script's main chunk has room for only so many locals):
--   builtin(name) = the built-in material of that name, or nil
--   custom() = every custom material in MaterialService (none named like a built-in one)
--   forKey(key) = the built-in material and MaterialVariant name ("" for none) for material setting key; a custom
--     material that can't be found falls back to the setting's default (with a warning, once)
--   paint(p, key) = sets part p's material (and custom material) from material setting key
local Materials: any = (function(): any
		local MaterialService = game:GetService("MaterialService")
		local function builtin(name: string): any
		local ok, mat = pcall(function()
			return (Enum.Material :: any)[name]
		end)
		return if ok then mat else nil
	end
	local function custom(): { any }
		local found = {}
		pcall(function()
			for _, d in MaterialService:GetDescendants() do
				if d:IsA("MaterialVariant") and not builtin(d.Name) then
					table.insert(found, d)
				end
			end
		end)
		return found
	end
	local warned = {}
	local function forKey(key: string): (any, string)
		local name = S[key]
		local mat = builtin(name)
		if mat then
			return mat, ""
		end
		for _, v in custom() do
			if v.Name == name then
				return v.BaseMaterial, v.Name
			end
		end
		if not warned[name] then
			warned[name] = true
			warn(`Road Builder: no material or custom material (MaterialVariant in MaterialService) named '{name}', using {DEFAULTS[key]}.`)
		end
		return builtin(DEFAULTS[key]), ""
	end
	local function paint(p: any, key: string)
		local mat, variant = forKey(key)
		-- (the material first: a custom material only shows on a part in its base material)
		p.Material = mat
		p.MaterialVariant = variant
	end
	return { builtin = builtin, custom = custom, forKey = forKey, paint = paint }
end)()

--------------------------------------------------------------------------------
-- Geometry
--------------------------------------------------------------------------------

-- Right/up vectors for a road heading along d (no banking).
local function frameFor(d: any): (any, any)
	local r = d:Cross(Vector3.yAxis)
	if r.Magnitude < 1e-3 then
		r = Vector3.xAxis - d * d.X
	end
	r = r.Unit
	return r, r:Cross(d)
end

-- Height step for piece i of count, so neighbours that overlap at bends never share a plane (odd loops need 3).
local function levelOf(i: number, count: number, closed: boolean): number
	if closed and i == count and count % 2 == 1 and count > 1 then
		return 2
	end
	return i % 2
end

-- Whether a Generated road fills climbing bends with wedges instead of leaving steps (a road mesh or a marking
-- texture can't be carried onto wedges).
local function smoothSlopes()
	return S.Style == "Generated" and S.SmoothSlopes and not S.RoadMesh and S.MarkingStyle ~= "Texture"
end

-- The Max Bend (radians): the most neighbouring faces of a smooth road may differ in tilt.
local function smoothBend()
	return math.rad(math.clamp(tonumber(S.SmoothAngle) or 2, 0.25, 30))
end

-- How fitPath lays out a road halfWidth wide: the Max Bend (radians; nil unless climbing bends are laid as
-- triangles) and, with Simplify Curves & Inclines, { turn = the most of a curve one piece may take (radians), cap =
-- the most it may cut a corner by } (else nil). Simplified, crests and climbing bends may fold by up to half a step.
local function fitOptions(halfWidth: number): (number?, any)
	local bend = if smoothSlopes() then smoothBend() else nil
	if not S.Simplify then
		return bend, nil
	end
	local turn = math.rad(math.clamp(tonumber(S.SimplifyAngle) or 12, 1, 45))
	return if bend then math.max(bend, turn / 2) else nil, { turn = turn, cap = halfWidth / 4 }
end

-- lead (optional, see computePath): lead.start / lead.finish = the way an open curve must leave its first point / arrive
-- at its last (unit): that end span is a cubic leaving (arriving) exactly that way, meeting the rest smoothly.
local function sampleSpline(pts: any, closed: boolean, lead: any?): (any, any)
	local n = #pts
	local spans = if closed then n else n - 1
	-- Open ends use p3 mirrored across the end span's bisector, so end spans curve like arcs without an S-wiggle.
	local function mirror(p, a, b)
		local u = (b - a).Unit
		return p - u * (2 * (p - (a + b) / 2):Dot(u))
	end
	local function P(i)
		if closed then
			return pts[(i - 1) % n + 1]
		elseif i < 1 then
			return if n >= 3 then mirror(pts[3], pts[1], pts[2]) else pts[1]
		elseif i > n then
			return if n >= 3 then mirror(pts[n - 2], pts[n - 1], pts[n]) else pts[n]
		end
		return pts[i]
	end
	-- the point a fraction u along span i (centripetal knots: no cusps or self-loops between unevenly spaced waypoints)
	local function crPoint(i: number, u: number): any
		local p0, p1, p2, p3 = P(i - 1), P(i), P(i + 1), P(i + 2)
		local t1 = math.max((p1 - p0).Magnitude, 1e-4) ^ 0.5
		local t2 = t1 + math.max((p2 - p1).Magnitude, 1e-4) ^ 0.5
		local t3 = t2 + math.max((p3 - p2).Magnitude, 1e-4) ^ 0.5
		local t = t1 + (t2 - t1) * u
		local a1 = p0 * ((t1 - t) / t1) + p1 * (t / t1)
		local a2 = p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
		local a3 = p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
		local b1 = a1 * ((t2 - t) / t2) + a2 * (t / t2)
		local b2 = a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
		return b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1))
	end
	-- (in plan, unit)
	local function flatWay(v: any): any
		local f = Vector3.new(v.X, 0, v.Z)
		return if f.Magnitude > 1e-9 then f.Unit else Vector3.xAxis
	end
	-- the turn in plan from way a to way b (radians, signed: left > 0)
	local function turnBetween(a: any, b: any): number
		return math.atan2(a.Z * b.X - a.X * b.Z, a.X * b.X + a.Z * b.Z)
	end
	-- how tight a span may turn round where it must turn back (see spanAt)
	local uTurn = if lead and lead.radius then 1.25 * lead.radius else 0
	-- The circular arc leaving p along t (in plan, unit) to q: the point a fraction u along it, its length and radius
	-- (math.huge where straight).
	local function arcOf(p: any, q: any, t: any): ((number) -> any, number, number)
		local c = Vector3.new(q.X - p.X, 0, q.Z - p.Z)
		local half = if c.Magnitude > 1e-9 then turnBetween(t, c.Unit) else 0
		if math.abs(half) < 1e-5 then
			return function(u: number): any
				return p + (q - p) * u
			end, c.Magnitude, math.huge
		end
		local radius = c.Magnitude / (2 * math.sin(half))
		local side = Vector3.new(t.Z, 0, -t.X)
		return function(u: number): any
			local angle = 2 * half * u
			local at = p + t * (radius * math.sin(angle)) + side * (radius * (1 - math.cos(angle)))
			return Vector3.new(at.X, p.Y + (q.Y - p.Y) * u, at.Z)
		end, math.abs(2 * half * radius), math.abs(radius)
	end
	-- Two circular arcs from a (leaving along t0) to b (arriving along t1) meeting smoothly (a biarc: one arc where the
	-- two ways allow), reaching out along t0 and t1 as far as keeps the tighter one widest: the point a fraction u along
	-- them, that radius, and how far they turn in all (radians); nil where they would swing round further than such a
	-- span should.
	local function biarcOf(a: any, b: any, t0: any, t1: any): (((number) -> any)?, number, number)
		local v = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local vt = v:Dot(t0 + t1)
		local den = 2 * (1 - t0:Dot(t1))
		-- (reaching out equally far, d, along both)
		local d = if den < 1e-6
			then v:Dot(v) / math.max(4 * v:Dot(t1), 1e-6)
			else (-vt + math.sqrt(math.max(vt * vt + den * v:Dot(v), 0))) / den
		if not (d > 1e-6 and d < 4 * v.Magnitude) then
			return nil, 0, math.pi
		end
		local best: any, bestRadius = nil, -1
		for _, ratio in { 1, 0.7, 1 / 0.7, 0.5, 2, 0.35, 1 / 0.35, 0.25, 4 } do
			-- (out d0 along t0, then as far along t1 as the two arcs need to meet)
			local d0 = d * ratio
			local d1 = (v:Dot(v) - 2 * d0 * v:Dot(t0)) / (2 * v:Dot(t1) + 2 * d0 * (1 - t0:Dot(t1)))
			if d1 > 1e-6 and d1 < 4 * v.Magnitude then
				local q0, q1 = a + t0 * d0, b - t1 * d1
				local m = q0 + (q1 - q0) * (d0 / (d0 + d1))
				m = Vector3.new(m.X, (a.Y + b.Y) / 2, m.Z)
				local tm = if Vector3.new(q1.X - q0.X, 0, q1.Z - q0.Z).Magnitude > 1e-9 then flatWay(q1 - q0) else t0
				local first, l1, r1 = arcOf(a, m, t0)
				local second, l2, r2 = arcOf(m, b, tm)
				if math.min(r1, r2) > bestRadius * 1.02 then
					best, bestRadius = { first, l1, second, l2, l1 / r1 + l2 / r2 }, math.min(r1, r2)
				end
			end
		end
		if not best then
			return nil, 0, math.pi
		end
		local first, l1, second, l2 = best[1], best[2], best[3], best[4]
		return function(u: number): any
			local s = u * (l1 + l2)
			local p = if s <= l1 and l1 > 1e-9 then first(s / l1) else second((s - l1) / math.max(l2, 1e-9))
			return Vector3.new(p.X, a.Y + (b.Y - a.Y) * u, p.Z)
		end, bestRadius, best[5]
	end
	-- A Hermite cubic from a (leaving along t0) to b (arriving along t1), its ends pulled as far as an arc's for the turn
	-- it makes (else a big turn bunches up tight at its ends): the point a fraction u along it. One turning more than 120
	-- degrees, more than a cubic can follow, is split at the middle of the arc leaving a along t0 through b (there it runs
	-- along the chord).
	local function hermiteOf(a: any, b: any, t0: any, t1: any, depth: number?): (number) -> any
		local deep = depth or 0
		local c = flatWay(b - a)
		local into = turnBetween(t0, c)
		local len = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
		local turn = into + turnBetween(c, t1)
		if math.abs(turn) > math.rad(120) and math.abs(into) > 1e-3 and deep < 5 then
			local radius = len / (2 * math.max(math.abs(math.sin(into)), 0.05))
			local side = t0 - c * t0:Dot(c)
			local bulge = if side.Magnitude > 1e-9 then side.Unit else Vector3.zero
			local m = (a + b) / 2 + bulge * (radius * (1 - math.cos(into)))
			local first, second = hermiteOf(a, m, t0, c, deep + 1), hermiteOf(m, b, c, t1, deep + 1)
			return function(u: number): any
				if u < 0.5 then
					return first(2 * u)
				end
				return second(2 * u - 1)
			end
		end
		local theta = math.min(math.abs(turn), 2.6)
		local pull = len * (if theta > 1e-3 then 2 * math.tan(theta / 4) / math.sin(theta / 2) else 1)
		return function(u: number): any
			local u2, u3 = u * u, u * u * u
			return a * (2 * u3 - 3 * u2 + 1) + t0 * (pull * (u3 - 2 * u2 + u)) + b * (3 * u2 - 2 * u3)
				+ t1 * (pull * (u3 - u2))
		end
	end
	-- The span from a to b, leaving a along ta and arriving at b along tb (ways in plan; either may be nil, free: as an
	-- arc would, or along a turn back's straight), as the point a fraction u along it: a Hermite cubic (see hermiteOf),
	-- or a biarc where that runs clearly rounder (a cubic between ways far apart hooks tight at one end). Where b lies back past
	-- a's side, an arc through it would swing far out, so the road turns back round a circle instead, then runs on to b:
	-- a hairpin half as wide as b lies out to the side, or tighter (to uTurn) where that turns less in all (each stud
	-- tighter counting as 4 degrees); where b must be reached so (arriving along tb, a lies back past its side), the span
	-- is laid the same way from b.
	local function shapeOf(a: any, b: any, ta: any?, tb: any?, depth: number?): (number) -> any
		local deep = depth or 0
		if not ta then
			local from = shapeOf(b, a, -tb, nil, deep)
			return function(u: number): any
				return from(1 - u)
			end
		end
		local c = flatWay(b - a)
		local len = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
		-- whether the span, leaving along t for a point len away along `way`, turns back (that point lying outside the
		-- circle it turns round, the arc through it being wider; to a free end, only where that arc would be wider than
		-- 0.6 len, else it is that arc), and round how wide a circle at most
		local function turnsBack(t: any, way: any, free: boolean): (boolean, number, number)
			local angle = turnBetween(t, way)
			local across = math.abs(math.sin(angle))
			local wide = math.max(uTurn, len * across / 2)
			return math.abs(angle) > math.pi / 2 and uTurn > 0 and deep < 5 and len > 2 * wide * 1.01 * across
				and not (free and across >= 1 / 1.2), angle, wide
		end
		local leaving, into, widest = turnsBack(ta, c, tb == nil)
		if not leaving and tb and (turnsBack(-tb, -c, false)) then
			local from = shapeOf(b, a, -tb, -ta, deep + 1)
			return function(u: number): any
				return from(1 - u)
			end
		end
		local t0 = flatWay(ta)
		if leaving then
			local nrm = Vector3.new(t0.Z, 0, -t0.X) * (if into >= 0 then 1 else -1)
			-- the circle `back` across: where it leaves for b, the way it leaves, how far round it turns, and how long the
			-- straight on to b
			local function circle(back: number): (any, any, number, number)
				local o = a + nrm * back
				local w = Vector3.new(b.X - o.X, 0, b.Z - o.Z)
				local straight = math.sqrt(math.max(w.Magnitude ^ 2 - back * back, 0))
				local theta = (math.atan2(w:Dot(nrm), w:Dot(t0)) + math.atan2(back, straight)) % (2 * math.pi)
				local t = o + (t0 * math.sin(theta) - nrm * math.cos(theta)) * back
				return t, t0 * math.cos(theta) + nrm * math.sin(theta), theta, straight
			end
			local back, best = widest, math.huge
			for k = 4, 0, -1 do
				local r = uTurn + (widest - uTurn) * k / 4
				local t, way, theta = circle(r)
				local least, turned = r, theta
				if tb then
					local _, rest, more = biarcOf(t, b, way, flatWay(tb))
					least, turned = math.min(r, rest), theta + more
				end
				local cost = math.deg(turned) + 4 * math.max(widest - least, 0) + 20 * math.max(uTurn - least, 0)
				if cost < best - 1e-6 then
					back, best = r, cost
				end
			end
			local t, way, theta, straight = circle(back)
			local split = back * theta / math.max(back * theta + straight, 1e-6)
			t = Vector3.new(t.X, a.Y + (b.Y - a.Y) * split, t.Z)
			local o = a + nrm * back
			local rest = shapeOf(t, b, way, tb or way, deep + 1)
			return function(u: number): any
				if u < split then
					local angle = theta * u / split
					local p = o + (t0 * math.sin(angle) - nrm * math.cos(angle)) * back
					return Vector3.new(p.X, a.Y + (b.Y - a.Y) * u, p.Z)
				end
				return rest((u - split) / math.max(1 - split, 1e-6))
			end
		end
		local arrive = flatWay(tb or (c * (2 * t0:Dot(c)) - t0))
		local cubic = hermiteOf(a, b, t0, arrive)
		local arcs, round = biarcOf(a, b, t0, arrive)
		if arcs then
			-- (the cubic's tightest radius, in plan)
			local least, prev: any, way: any = math.huge, nil, nil
			for k = 0, 32 do
				local p = cubic(k / 32)
				p = Vector3.new(p.X, 0, p.Z)
				local step = if prev then p - prev else nil
				if step and step.Magnitude > 1e-6 then
					if way then
						local bend = math.acos(math.clamp(way:Dot(step.Unit), -1, 1))
						if bend > 1e-6 then
							least = math.min(least, step.Magnitude / bend)
						end
					end
					way = step.Unit
				end
				prev = p
			end
			if round > 1.05 * least then
				return arcs
			end
		end
		return cubic
	end
	-- span i leaving and arriving along ta and tb (see shapeOf, which lays a span out from its start: one ending on a
	-- joint at its far end only is laid from there, so a road's two ends join alike)
	local function spanOf(i: number, ta: any?, tb: any?): (number) -> any
		local a, b = P(i), P(i + 1)
		if lead and lead.finish and not closed and i == spans and tb and not (i == 1 and lead.start) then
			local from = shapeOf(b, a, -tb, if ta then -ta else nil)
			return function(u: number): any
				return from(1 - u)
			end
		end
		return shapeOf(a, b, ta, tb)
	end
	-- spans next to an end with a lead: { way out of their first point, way into their last } (in plan, see spanAt).
	-- dirs[k] = the way the curve must run through waypoint k: the lead at an end; next to it, the way that keeps the
	-- spans either side roundest where running along the curve there would turn them tighter than lead.radius (folding
	-- the road over on itself). Elsewhere it runs along the curve (free ends: like an arc). Heights are laid after.
	local hermite: { [number]: any } = {}
	if lead and not closed and (lead.start or lead.finish) then
		local function chord(a: any, b: any): any
			return flatWay(b - a)
		end
		local function mirrored(t: any, a: any, b: any): any
			local c = chord(a, b)
			return c * (2 * t:Dot(c)) - t
		end
		-- the way the curve runs through waypoint k (between the end spans)
		local function through(k: number): any
			return chord(crPoint(k - 1, 1 - 1e-3), crPoint(k, 1e-3))
		end
		-- the tightest radius (in plan) of span i leaving along ta and arriving along tb, and how far it turns in all
		-- (radians)
		local function tightest(i: number, ta: any, tb: any): (number, number)
			local prev: any, way: any, least, total = nil, nil, math.huge, 0
			local at = spanOf(i, ta, tb)
			for k = 0, 48 do
				local p = at(k / 48)
				p = Vector3.new(p.X, 0, p.Z)
				local step = if prev then p - prev else nil
				if step and step.Magnitude > 1e-6 then
					if way then
						local turn = math.acos(math.clamp(way:Dot(step.Unit), -1, 1))
						total += turn
						if turn > 1e-6 then
							least = math.min(least, step.Magnitude / turn)
						end
					end
					way = step.Unit
				end
				prev = p
			end
			return least, total
		end
		local dirs: { [number]: any } = {
			[1] = if lead.start then flatWay(lead.start) else nil,
			[n] = if lead.finish then flatWay(lead.finish) else nil,
		}
		-- An end span whose other waypoint lies so near beside the joint (or behind it) that the arc out of the joint
		-- through it turns within 15% of as tight as folds the road over (lead.radius), as any curve reaching it would:
		-- it runs straight instead, and computePath lays the end's straight piece out of the joint and the corner after
		-- it, as without Smooth.
		local straight: { [number]: boolean } = {}
		for _, e in { { 1, 2, 1 }, { n, n - 1, spans } } do
			local way = dirs[e[1]]
			if way and lead.radius then
				way = if e[1] == 1 then way else -way
				local to = pts[e[2]] - pts[e[1]]
				local len = Vector3.new(to.X, 0, to.Z).Magnitude
				if len < 2 * 1.15 * lead.radius * math.abs(math.sin(turnBetween(way, flatWay(to)))) then
					straight[e[3]] = true
				end
			end
		end
		-- the ways span i leaves pts[i] and arrives at pts[i + 1] (nil at a free end of the road: see spanAt)
		local function ways(i: number): (any, any)
			if straight[i] then
				local c = chord(pts[i], pts[i + 1])
				return c, c
			end
			local ta = dirs[i] or (if i > 1 then through(i) else nil)
			local tb = dirs[i + 1] or (if i + 1 < n then through(i + 1) else nil)
			return ta, tb
		end
		-- how the spans either side of waypoint k run with the curve going through it along t: as a cost, the degrees
		-- they turn in all, more where they turn tighter than a little wider than lead.radius (up to 150), far more where
		-- tighter than that (folding the road over on itself), the more the tighter; and whether they are round enough
		local outer = lead.radius or 0
		local wide = 1.25 * outer
		local function roundness(k: number, t: any?): (number, boolean)
			local kept = dirs[k]
			dirs[k] = t
			local least, total = math.huge, 0
			for _, i in { k - 1, k } do
				local ta, tb = ways(i)
				local r, turned = tightest(i, ta, tb)
				least, total = math.min(least, r), total + turned
			end
			dirs[k] = kept
			local short = if least >= wide then 0
				elseif least >= outer then 150 * (wide - least) / math.max(wide - outer, 1e-6)
				else 1000 + 100 * (outer - least)
			return math.deg(total) + short, least >= wide
		end
		-- waypoint k beside the end at waypoint e: the way along the curve, unless another costs less (by 45 degrees,
		-- where that is round enough): one between it and the way an arc from e would take, or any way round (where the
		-- end turns back, often the way back along the turn's straight)
		local function choose(k: number, e: number)
			if dirs[k] or k <= 1 or k >= n then
				return
			end
			local natural = through(k)
			local arc = if e < k then mirrored(dirs[e], pts[e], pts[k]) else mirrored(dirs[e], pts[k], pts[e])
			local h0 = math.atan2(natural.Z, natural.X)
			local dh = (math.atan2(arc.Z, arc.X) - h0 + math.pi) % (2 * math.pi) - math.pi
			local headings = {}
			for step = 1, 16 do
				table.insert(headings, h0 + dh * step / 16)
			end
			for step = 1, 23 do
				table.insert(headings, h0 + 2 * math.pi * step / 24)
			end
			local cost, round = roundness(k, nil)
			local best, bestCost = nil, cost - (if round then 45 else 0)
			for _, h in headings do
				local t = Vector3.new(math.cos(h), 0, math.sin(h))
				local c = roundness(k, t)
				if c < bestCost - 1e-6 then
					best, bestCost = t, c
				end
			end
			dirs[k] = best
		end
		if lead.start then
			choose(2, 1)
		end
		if lead.finish then
			choose(n - 1, n)
		end
		for i = 1, spans do
			if dirs[i] or dirs[i + 1] then
				hermite[i] = table.pack(ways(i))
			end
		end
	end

	local total = 0
	for i = 1, spans do
		total += (P(i + 1) - P(i)).Magnitude
	end
	local step = math.max(1, total / 20000)

	-- spanStart[i] = index of span i's first sample, which lies on pts[i]
	local out, spanStart = {}, table.create(spans)
	for i = 1, spans do
		spanStart[i] = #out + 1
		local a, b = P(i), P(i + 1)
		local len = (b - a).Magnitude
		local h = hermite[i]
		local at = if h then spanOf(i, h[1], h[2]) else nil
		if at then
			-- (as many samples as its length round the curve takes: a turn back runs far longer than its chord)
			local prev, along = a, 0
			for k = 1, 32 do
				local q = at(k / 32)
				along += (q - prev).Magnitude
				prev = q
			end
			len = math.max(len, along)
		end
		local steps = math.max(1, math.ceil(len / step))
		for k = 0, steps - 1 do
			local u = k / steps
			if at then
				table.insert(out, at(u))
			else
				table.insert(out, crPoint(i, u))
			end
		end
	end
	if not closed then
		table.insert(out, pts[n])
	end

	-- Heights: the spline above can swing past its waypoints (a road between two points on the ground, climbing to
	-- a bridge after them, would dip into the ground first). So they are redone as a shape-preserving cubic (PCHIP)
	-- over the distance along the road in plan: each span stays between the heights of its two waypoints, and a
	-- waypoint higher or lower than both neighbours is the top or bottom, levelling out there.
	local spanLen, dist = table.create(spans, 0), table.create(#out, 0)
	for i = 1, spans do
		local first, last = spanStart[i], if i < spans then spanStart[i + 1] else (if closed then #out + 1 else #out)
		for k = first + 1, last do
			local a, b = out[k - 1], out[if k > #out then 1 else k]
			dist[k] = dist[k - 1] + math.sqrt((b.X - a.X) ^ 2 + (b.Z - a.Z) ^ 2)
		end
		spanLen[i] = dist[last] - dist[first]
		-- distance within the span, from its first sample
		for k = first + 1, math.min(last, #out) do
			dist[k] -= dist[first]
		end
		dist[first] = 0
	end
	local slope = table.create(spans, 0)
	for i = 1, spans do
		local h = math.max(spanLen[i], 1e-3)
		slope[i] = (P(i + 1).Y - P(i).Y) / h
	end
	local function pchip(d0, d1, h0, h1)
		if d0 * d1 <= 0 then
			return 0
		end
		local w1, w2 = 2 * h1 + h0, h1 + 2 * h0
		return (w1 + w2) / (w1 / d0 + w2 / d1)
	end
	local tangent = table.create(n, 0)
	for v = 1, n do
		local before = if v > 1 then v - 1 elseif closed then spans else nil
		local after = if v <= spans then v else nil
		if before and after then
			tangent[v] = pchip(slope[before], slope[after], spanLen[before], spanLen[after])
		elseif after or before then
			-- an open end: the one-sided three-point estimate, kept from overshooting
			local s1 = after or before
			local s2 = if after then (if after < spans then after + 1 else nil) else (if before > 1 then before - 1 else nil)
			local d1 = slope[s1]
			local m = d1
			if s2 then
				local h1, h2, d2 = spanLen[s1], spanLen[s2], slope[s2]
				m = ((2 * h1 + h2) * d1 - h1 * d2) / math.max(h1 + h2, 1e-3)
				if m * d1 <= 0 then
					m = 0
				elseif d1 * d2 <= 0 and math.abs(m) > math.abs(3 * d1) then
					m = 3 * d1
				end
			end
			tangent[v] = m
		end
	end
	if lead and not closed then
		-- an end carrying on from another road leaves at its grade, as far as the heights stay between the waypoints
		local function grade(d: any, secant: number): number
			local flat = math.sqrt(d.X * d.X + d.Z * d.Z)
			local g = if flat > 1e-3 then d.Y / flat else 0
			return if g * secant <= 0 then 0 else math.sign(g) * math.min(math.abs(g), 3 * math.abs(secant))
		end
		if lead.start then
			tangent[1] = grade(lead.start, slope[1])
		end
		if lead.finish then
			tangent[n] = grade(lead.finish, slope[spans])
		end
		-- an end another road carries on from: its grade there as if the two were one road (levelling out between them
		-- where one climbs and the other falls)
		local beyond = lead.beyond or {}
		local function onward(to: any, from: any): (number, number)
			local h = math.max(math.sqrt((to.X - from.X) ^ 2 + (to.Z - from.Z) ^ 2), 1e-3)
			return (to.Y - from.Y) / h, h
		end
		if beyond.start and not lead.start then
			local s, h = onward(pts[1], beyond.start)
			tangent[1] = pchip(s, slope[1], h, spanLen[1])
		end
		if beyond.finish and not lead.finish then
			local s, h = onward(beyond.finish, pts[n])
			tangent[n] = pchip(slope[spans], s, spanLen[spans], h)
		end
	end
	for i = 1, spans do
		local first = spanStart[i]
		local last = if i < spans then spanStart[i + 1] - 1 else #out
		local y0, y1 = P(i).Y, P(i + 1).Y
		local m0, m1 = tangent[i], tangent[if closed then i % n + 1 else i + 1]
		local h = spanLen[i]
		for k = first, last do
			local p = out[k]
			if not (k == last and i == spans and not closed) then
				local u = if h > 1e-3 then dist[k] / h else (k - first) / math.max(last - first, 1)
				local u2, u3 = u * u, u * u * u
				local y = (2 * u3 - 3 * u2 + 1) * y0 + (u3 - 2 * u2 + u) * h * m0 + (-2 * u3 + 3 * u2) * y1 + (u3 - u2) * h * m1
				out[k] = Vector3.new(p.X, y, p.Z)
			end
		end
	end
	return out, spanStart
end

-- Largest distance from the samples strictly between i and j to the chord i-j (stops early once over limit).
-- With stride, only every stride-th point (1, 1 + stride, ...) is checked: the points between lie on straight runs
-- between those, so they can't be farther.
local function chordDev(pts, i, j, limit, stride)
	local a = pts[i]
	local ab = pts[j] - a
	local abLen2 = ab:Dot(ab)
	local worst = 0
	local first = if stride then i + stride - (i - 1) % stride else i + 1
	for k = first, j - 1, stride or 1 do
		local ap = pts[k] - a
		local d = if abLen2 < 1e-9
			then ap.Magnitude
			else (ap - ab * math.clamp(ap:Dot(ab) / abLen2, 0, 1)).Magnitude
		if d > limit then
			return d
		elseif d > worst then
			worst = d
		end
	end
	return worst
end

-- How far the samples between i and j stray from the chord between them: sideways in plan, and in height at the same
-- place along it. Stops early once either is over its limit.
local function chordSpread(pts, i, j, sideLimit, riseLimit): (number, number)
	local a, b = pts[i], pts[j]
	local dx, dy, dz = b.X - a.X, b.Y - a.Y, b.Z - a.Z
	local len2 = dx * dx + dz * dz
	local side, rise = 0, 0
	for k = i + 1, j - 1 do
		local p = pts[k]
		local px, pz = p.X - a.X, p.Z - a.Z
		local t = if len2 > 1e-12 then math.clamp((px * dx + pz * dz) / len2, 0, 1) else 0
		local ex, ez = px - dx * t, pz - dz * t
		side = math.max(side, math.sqrt(ex * ex + ez * ez))
		rise = math.max(rise, math.abs(p.Y - a.Y - dy * t))
		if side > sideLimit or rise > riseLimit then
			break
		end
	end
	return side, rise
end

-- Greedy longest-chord fit: every chord is stretched (gallop + binary search) as far as all the samples it
-- skips stay within tol (math.huge: fits alone decides) and, if given, fits(i, j, h) holds (h = start of the chord
-- before, if any; chords always span at least minSpan samples; stride as for chordDev). Yields fewer pieces than
-- Douglas-Peucker. Returns the kept sample indices.
local function fitChords(pts, tol, fits, minSpan, stride)
	local n = #pts
	local idx = { 1 }
	local i = 1
	local function fails(j)
		return (tol < math.huge and chordDev(pts, i, j, tol, stride) > tol)
			or (fits ~= nil and not fits(i, j, idx[#idx - 1]))
	end
	minSpan = minSpan or 1
	while i < n do
		local good, bad, step = math.min(i + minSpan, n), n + 1, 2 * minSpan
		while good < n do
			local j = math.min(i + step, n)
			if fails(j) then
				bad = j
				break
			end
			good, step = j, step * 2
		end
		while bad - good > 1 do
			local mid = (good + bad) // 2
			if fails(mid) then
				bad = mid
			else
				good = mid
			end
		end
		table.insert(idx, good)
		i = good
	end
	return idx
end

-- Largest step where two flat pieces heading along d1 then d2 meet, mitered with halfWidth to each side. At the
-- outer miter corner it is (g1 + g2) * e; on the inside of the bend each piece's square end reaches across the
-- other, and at those corners it is e * (g2 - g1 * (1 + 2 cos turn)) and its mirror (the big ones at a crest).
local function jointStep(d1: any, d2: any, halfWidth: number): number
	local f1, f2 = Vector3.new(d1.X, 0, d1.Z), Vector3.new(d2.X, 0, d2.Z)
	if f1.Magnitude < 1e-3 or f2.Magnitude < 1e-3 then
		return 0
	end
	local c = math.clamp(f1.Unit:Dot(f2.Unit), -1, 1)
	local e = halfWidth * math.tan(math.acos(c) / 2)
	local g1, g2 = d1.Y / f1.Magnitude, d2.Y / f2.Magnitude
	local k = 1 + 2 * c
	return e * math.max(math.abs(g1 + g2), math.abs(g2 - g1 * k), math.abs(g1 - g2 * k))
end

-- Vertices of the chord fit idx over pts (a closed path's repeated end dropped). With straddle, each is pushed
-- outward by half the larger sag of its chords. stride as for chordDev.
local function placeChords(pts, idx, closed, straddle, stride): { any }
	local verts, devs = {}, {}
	for k, i in idx do
		verts[k] = pts[i]
		if k > 1 then
			devs[k - 1] = chordDev(pts, idx[k - 1], i, math.huge, stride)
		end
	end
	if closed then
		table.remove(verts)
	end
	local n = #verts
	if not straddle or n < 3 then
		return verts
	end
	local shifts = table.create(n, Vector3.zero)
	for v = 1, n do
		if closed or (v > 1 and v < n) then
			local pv = if v > 1 then v - 1 else n
			local b = verts[v]
			local inward = (verts[v % n + 1] - b).Unit - (b - verts[pv]).Unit
			if inward.Magnitude > 1e-6 then
				-- sideways only: pushing a dip down could sink a road lying on the ground into it
				local s = inward.Unit * (-math.max(devs[pv], devs[v]) / 2)
				shifts[v] = Vector3.new(s.X, 0, s.Z)
			end
		end
	end
	-- A vertex pushed out further than the next tilts the chord between them, turning the road more at one end and
	-- less at the other: where a short chord meets a long one on a climbing bend (the Max Bend keeps chords short at
	-- crests and dips), that would kink it. So along a climbing chord the push changes by little more than the
	-- chord's own sag (the end chords of an open road slide sideways instead, below).
	local sizes = table.create(n, 0)
	for v = 1, n do
		sizes[v] = shifts[v].Magnitude
	end
	local tilt = math.tan(math.rad(0.25))
	local function limit(c: number): number?
		local d = verts[c % n + 1] - verts[c]
		local flat = Vector3.new(d.X, 0, d.Z).Magnitude
		if (not closed and (c == 1 or c == n - 1)) or math.abs(d.Y) <= FLAT_GRADE * flat then
			return nil
		end
		return devs[c] + flat * tilt
	end
	local chords = if closed then n else n - 1
	for _ = 1, if closed then 2 else 1 do
		for c = 1, chords do
			local most = limit(c)
			if most then
				sizes[c % n + 1] = math.min(sizes[c % n + 1], sizes[c] + most)
			end
		end
		for c = chords, 1, -1 do
			local most = limit(c)
			if most then
				sizes[c] = math.min(sizes[c], sizes[c % n + 1] + most)
			end
		end
	end
	for v = 1, n do
		if sizes[v] < shifts[v].Magnitude then
			shifts[v] = shifts[v].Unit * sizes[v]
		end
	end
	if not closed then
		-- slide the end chords sideways (parallel) rather than pivoting them about the fixed end waypoints
		local d1 = (verts[2] - verts[1]).Unit
		shifts[1] = shifts[2] - d1 * shifts[2]:Dot(d1)
		local dn = (verts[n] - verts[n - 1]).Unit
		shifts[n] = shifts[n - 1] - dn * shifts[n - 1]:Dot(dn)
	end
	local out = table.create(n)
	for v = 1, n do
		out[v] = verts[v] + shifts[v]
	end
	return out
end

-- Where the road turns and climbs at once, flat pieces meet with a small step (see jointStep). If the fit has a
-- joint stepping more than tol, the curve is re-fitted on a grid 4x finer than the samples with every chord also
-- held to the turn its grade allows (the joints inside a curve see twice its grade) and to the step at its start,
-- which gives the fewest pieces that keep the steps under tol. Joints still over it where the vertices finally
-- land get the limit tightened around them and the fit redone. Returns the points (4x denser if re-fitted), the
-- kept indices, and the stride of the original samples among the points if they were densified.
local function refineSlopes(pts, idx, closed, halfWidth, tol, fitTol): (any, any, number?)
	local n = #pts
	-- turned[i] = plan-view turning (radians) of the samples up to i
	local turned = table.create(n, 0)
	for i = 2, n - 1 do
		local a, b = pts[i] - pts[i - 1], pts[i + 1] - pts[i]
		local fa, fb = Vector3.new(a.X, 0, a.Z), Vector3.new(b.X, 0, b.Z)
		local turn = if fa.Magnitude > 1e-6 and fb.Magnitude > 1e-6
			then math.acos(math.clamp(fa.Unit:Dot(fb.Unit), -1, 1))
			else 0
		turned[i] = turned[i - 1] + turn
	end
	if n > 2 then
		turned[n] = turned[n - 1]
	end

	local function fits(i0, i1, limit)
		local v = pts[i1] - pts[i0]
		local flat = Vector3.new(v.X, 0, v.Z).Magnitude
		local grade = if flat > 1e-3 then math.abs(v.Y) / flat else 0
		return grade < 1e-6 or turned[i1] - turned[i0] <= 2 * math.atan(limit / (2 * halfWidth * grade))
	end
	-- joints are checked where the vertices finally land (placeChords nudges them outward)
	local placed: any
	local function stepAt(k: number, prevK: number): number
		local c = placed[if closed and k + 1 == #idx then 1 else k + 1]
		return jointStep(placed[k] - placed[prevK], c - placed[k], halfWidth)
	end

	local needed = false
	for k = 1, #idx - 1 do
		needed = needed or not fits(idx[k], idx[k + 1], tol)
	end
	placed = placeChords(pts, idx, closed, true)
	for k = if closed then 1 else 2, #idx - 1 do
		needed = needed or stepAt(k, if k > 1 then k - 1 else #idx - 1) > tol
	end
	if not needed then
		return pts, idx
	end

	local F = 4
	local dense, denseTurned = table.create((n - 1) * F + 1), table.create((n - 1) * F + 1)
	for i = 1, n - 1 do
		for q = 0, F - 1 do
			table.insert(dense, pts[i]:Lerp(pts[i + 1], q / F))
			table.insert(denseTurned, turned[i] + (turned[i + 1] - turned[i]) * q / F)
		end
	end
	table.insert(dense, pts[n])
	table.insert(denseTurned, turned[n])
	pts, turned = dense, denseTurned

	-- scale[i] tightens the limit for chords over sample i; tightened[i] counts the tightened samples up to i
	local scale, tightened = table.create(#pts, 1), table.create(#pts, 0)
	local function fitsScaled(i, j, h)
		local s = 1
		if tightened[j] > (if i > 1 then tightened[i - 1] else 0) then
			for q = i, j do
				s = math.min(s, scale[q])
			end
		end
		local limit = tol * s
		return fits(i, j, limit) and (h == nil or jointStep(pts[i] - pts[h], pts[j] - pts[i], halfWidth) <= limit)
	end
	local best, bestCount, before = nil, math.huge, math.huge
	for _ = 1, 12 do
		idx = fitChords(pts, fitTol, fitsScaled, F, F)
		placed = placeChords(pts, idx, closed, true, F)
		local m, tighten = #idx, {}
		for k = if closed then 1 else 2, m - 1 do
			local prevK = if k > 1 then k - 1 else m - 1
			-- the last 2% (invisible) isn't worth another pass
			local ratio = stepAt(k, prevK) / tol
			if ratio > 1.02 then
				-- the samples of both chords at the joint
				for _, c in { prevK, k } do
					local s = 1
					for q = idx[c], idx[c + 1] do
						s = math.min(s, scale[q])
					end
					table.insert(tighten, { idx[c], idx[c + 1], s * 0.98 / ratio })
				end
			end
		end
		if #tighten < bestCount then
			best, bestCount = idx, #tighten
		end
		-- stop once it's clean, or when tightening no longer helps (chords already as short as the samples allow)
		if #tighten == 0 or #tighten >= before then
			break
		end
		before = #tighten
		for _, t in tighten do
			for q = t[1], t[2] do
				scale[q] = math.min(scale[q], t[3])
			end
		end
		for q = 1, #pts do
			tightened[q] = (if q > 1 then tightened[q - 1] else 0) + (if scale[q] < 1 then 1 else 0)
		end
	end
	return pts, best, F
end

-- With straddle, chords are fitted at 2*tol and each vertex is pushed outward by half the larger sag of its
-- chords, so the polyline weaves +-tol around the curve instead of sitting inside it: far fewer pieces.
-- halfWidth (straddle only) enables the slope refinement for roads that turn while climbing, keeping the step
-- where their pieces meet within slopeTol. With bend (radians), every chord also stays within bend / 2 of the
-- road's tilt where it starts and ends (the up direction of a piece level across, see frameFor), so neighbouring
-- pieces meet at most `bend` apart: crests, dips and climbing turns get the pieces their shading needs to look
-- smooth, while flat roads and even grades get none. simple (see fitOptions): a chord may also cut across a curve,
-- by up to simple.cap sideways (but no more than the tolerance in height), wherever the curve turns at most
-- simple.turn along it, so every piece takes that much of a bend whatever its radius.
local function fitPath(samples: any, closed: boolean, tol: number, straddle: boolean, halfWidth: number?, slopeTol: number?, bend: number?, simple: any?): any
	local pts = samples
	if closed then
		-- start the loop at its sharpest turn: the seam vertex is forced, so make it one the fit needs anyway
		local n0, best, bestTurn = #samples, 1, -1
		for k = 1, n0 do
			local b = samples[k]
			local turn = 1 - (b - samples[(k - 2) % n0 + 1]).Unit:Dot((samples[k % n0 + 1] - b).Unit)
			if turn > bestTurn then
				best, bestTurn = k, turn
			end
		end
		pts = table.move(samples, best, n0, 1, table.create(n0 + 1))
		table.move(samples, 1, best - 1, n0 - best + 2, pts)
		table.insert(pts, pts[1])
	end
	local fitTol = if straddle then tol * 2 else tol
	local fits = nil
	if bend then
		local m = #pts
		local ups = table.create(m)
		for i = 1, m do
			local a = pts[if i > 1 then i - 1 elseif closed then m - 1 else 1]
			local b = pts[if i < m then i + 1 elseif closed then 2 else m]
			local d = b - a
			local _, u = frameFor(if d.Magnitude > 1e-6 then d.Unit else Vector3.xAxis)
			ups[i] = u
		end
		local cosHalf = math.cos(bend / 2)
		fits = function(i, j)
			local d = pts[j] - pts[i]
			if d.Magnitude < 1e-6 then
				return true
			end
			local _, u = frameFor(d.Unit)
			-- an open road's ends have no piece beyond them to meet
			return (not closed and i == 1 or u:Dot(ups[i]) >= cosHalf) and (not closed and j == m or u:Dot(ups[j]) >= cosHalf)
		end
	end
	local devTol = fitTol
	if simple then
		-- turned[k] = how far the samples turn in plan (either way) up to sample k
		local m = #pts
		local turned = table.create(m, 0)
		for k = 2, m - 1 do
			local a, b = pts[k] - pts[k - 1], pts[k + 1] - pts[k]
			local fa, fb = Vector3.new(a.X, 0, a.Z), Vector3.new(b.X, 0, b.Z)
			local turn = if fa.Magnitude > 1e-6 and fb.Magnitude > 1e-6
				then math.acos(math.clamp(fa.Unit:Dot(fb.Unit), -1, 1))
				else 0
			turned[k] = turned[k - 1] + turn
		end
		if m > 1 then
			turned[m] = turned[m - 1]
		end
		local cap = math.max(simple.cap, fitTol)
		local within = fits
		fits = function(i, j)
			local side, rise = chordSpread(pts, i, j, cap, fitTol)
			if rise > fitTol or side > cap or (side > fitTol and turned[j - 1] - turned[i] > simple.turn) then
				return false
			end
			return within == nil or within(i, j)
		end
		devTol = math.huge
	end
	local function chordFits(a, b)
		return (devTol == math.huge or chordDev(pts, a, b, devTol) <= devTol) and (fits == nil or fits(a, b))
	end
	local idx, stride = fitChords(pts, devTol, fits), nil
	if fits then
		-- a short chord next to a long one at a climbing bend makes its piece twist hard (its inner edge climbs much
		-- steeper than its outer edge), so their shared vertex moves to even them out where both still fit
		local function climbs(i, j)
			local d = pts[j] - pts[i]
			return math.abs(d.Y) > FLAT_GRADE * Vector3.new(d.X, 0, d.Z).Magnitude
		end
		for k = 2, #idx - 1 do
			local a, b, c = idx[k - 1], idx[k], idx[k + 1]
			if 3 * math.min(b - a, c - b) < math.max(b - a, c - b) and (climbs(a, b) or climbs(b, c)) then
				local mid = (a + c) // 2
				for _, q in { mid, (mid + b) // 2 } do
					if q > a and q < c and q ~= b and chordFits(a, q) and chordFits(q, c) then
						idx[k] = q
						break
					end
				end
			end
		end
	end
	if straddle and halfWidth then
		pts, idx, stride = refineSlopes(pts, idx, closed, halfWidth, slopeTol, fitTol)
	end
	return placeChords(pts, idx, closed, straddle, stride)
end

local function splitLong(path, closed, reach)
	local n = #path
	local out = {}
	for i = 1, if closed then n else n - 1 do
		local a, b = path[i], path[i % n + 1]
		table.insert(out, a)
		local v = b - a
		local flat = math.max(Vector3.new(v.X, 0, v.Z).Magnitude / v.Magnitude, 0.2)
		local pieces = math.ceil(v.Magnitude / math.max(20, MAX_PART - 2 * reach / flat))
		for k = 1, pieces - 1 do
			table.insert(out, a:Lerp(b, k / pieces))
		end
	end
	if not closed then
		table.insert(out, path[n])
	end
	return out
end

-- Rounds corners sharper than maxTurn into a short curve (joints <= 60 deg) of about the given radius.
-- Template strips miter exactly only up to 90 degrees, so sharper raw corners would make pieces overlap wrongly.
local function filletSharp(path, closed, maxTurn, radius)
	local n = #path
	local out = {}
	for v = 1, n do
		local p = path[v]
		local a = if v > 1 then path[v - 1] elseif closed then path[n] else nil
		local b = if v < n then path[v + 1] elseif closed then path[1] else nil
		local rounded = false
		if a and b then
			local l1, l2 = (p - a).Magnitude, (b - p).Magnitude
			local d1, d2 = (p - a) / l1, (b - p) / l2
			local theta = math.acos(math.clamp(d1:Dot(d2), -1, 1))
			if theta > maxTurn and theta < math.rad(179) then
				local t = math.min(radius * math.tan(theta / 2), 0.45 * math.min(l1, l2))
				local t1, t2 = p - d1 * t, p + d2 * t
				local k = math.ceil(theta / math.rad(60))
				for j = 0, k do
					local s = j / k
					table.insert(out, t1 * ((1 - s) ^ 2) + p * (2 * s * (1 - s)) + t2 * (s ^ 2))
				end
				rounded = true
			end
		end
		if not rounded then
			table.insert(out, p)
		end
	end
	return out
end

-- Height above plan point q of the plane through origin with the given normal.
local function heightOn(origin: any, normal: any, q: any): number
	if normal.Y < 1e-3 then
		return origin.Y
	end
	return origin.Y - ((q.X - origin.X) * normal.X + (q.Z - origin.Z) * normal.Z) / normal.Y
end

-- A flat piece of road surface for height checks: its plan outline (convex, as half-planes nx * x + nz * z <= c),
-- bounding box, and plane y = py - (x - px) * gx - (z - pz) * gz, all as plain numbers. sg = the road piece it
-- belongs to.
local function makeFace(sg: any, pts: any, origin: any, normal: any): any
	if normal.Y < 1e-3 or #pts < 3 then
		return nil
	end
	local n = #pts
	local cx, cz = 0, 0
	for _, q in pts do
		cx += q.X / n
		cz += q.Z / n
	end
	local edges = {}
	local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
	for i, q in pts do
		local r = pts[i % n + 1]
		local ex, ez = r.X - q.X, r.Z - q.Z
		local len = math.sqrt(ex * ex + ez * ez)
		if len > 1e-9 then
			local nx, nz = ez / len, -ex / len
			local c = nx * q.X + nz * q.Z
			if nx * cx + nz * cz > c then
				nx, nz, c = -nx, -nz, -c
			end
			table.insert(edges, { nx, nz, c })
		end
		x0, z0, x1, z1 = math.min(x0, q.X), math.min(z0, q.Z), math.max(x1, q.X), math.max(z1, q.Z)
	end
	return {
		sg = sg, edges = edges, x0 = x0, z0 = z0, x1 = x1, z1 = z1,
		px = origin.X, py = origin.Y, pz = origin.Z, gx = normal.X / normal.Y, gz = normal.Z / normal.Y,
	}
end

-- How far plan point (x, z) lies outside face f (<= 0 inside).
local function faceOutside(f: any, x: number, z: number): number
	local worst = -math.huge
	for _, e in f.edges do
		local d = e[1] * x + e[2] * z - e[3]
		if d > worst then
			worst = d
		end
	end
	return worst
end

local function faceY(f: any, x: number, z: number): number
	return f.py - (x - f.px) * f.gx - (z - f.pz) * f.gz
end

-- Height of road piece s at plan point q: its plane, or for a piece laid as triangles the one under q (or the
-- nearest). s may also be a bare plane { a = point, u = normal }.
local function pieceHeight(s: any, q: any): number
	if s.faces then
		local best, bestOut
		for _, f in s.faces do
			local out = faceOutside(f, q.X, q.Z)
			if not best or out < bestOut then
				best, bestOut = f, out
			end
		end
		if best then
			return faceY(best, q.X, q.Z)
		end
	end
	return heightOn(s.a, s.u, q)
end

-- Chords for an arc turning theta at radius rho within tolerance tol: like the road's own fit they may sag twice
-- that, with the points between pushed out by half the sag (push = radius factor), so the line weaves +-tol around
-- the arc; a single chord must stay within tol by itself. Returns the chord count and push.
local function arcChords(theta: number, rho: number, tol: number): (number, number)
	local function count(t)
		local maxStep = 2 * math.acos(math.clamp(1 - t / rho, -1, 1))
		return math.max(1, math.ceil(theta / math.max(maxStep, math.rad(5))))
	end
	local steps = count(2 * tol)
	if steps == 1 then
		return count(tol), 1
	end
	return steps, 1 + (1 - math.cos(theta / steps / 2)) / 2
end

-- Polyline running parallel to the centerline at a sideways offset (positive = right side), for a line `width`
-- wide resting on the road (pieces halfW to each side). roundAt[v] = signed turn at corners filled with a
-- cylinder: outer-side lines arc around it, inner ones bevel. Where a climbing road turns, the flat pieces at a
-- joint meet with a small step, so each point sits on the higher one; lift[k] is how far that is above the lower
-- one (markings reach down by it, so none float). The third result says whether any of that happened (false on
-- roads that don't climb and turn); the fourth checks a straight chord along the line against the road (walker);
-- the fifth gives each point's distance along the centerline.
local function offsetPath(path, segs, closed, roundAt, off, halfW, width): (any, any, boolean, any, any)
	local n, segCount = #path, #segs
	local out, lift, joints, from = {}, {}, {}, {}
	-- The faces of each piece (see makeFace): a box's top as a rectangle (its extent lo..hi along its heading from
	-- its start, halfW to each side) plus any filler wedges in its plane; a piece laid as triangles, those.
	local faceLists = table.create(segCount)
	local anyTriangles = false
	for i, sg in segs do
		local list = {}
		if sg.faces then
			list = sg.faces
			anyTriangles = true
		else
			local f = Vector3.new(sg.d.X, 0, sg.d.Z)
			local flat = f.Magnitude
			if flat > 1e-6 and sg.u.Y > 1e-3 then
				f /= flat
				local lo, hi = -sg.e0 * flat, (sg.len + sg.e1) * flat
				local corners = {}
				for _, c in { { lo, -halfW }, { hi, -halfW }, { hi, halfW }, { lo, halfW } } do
					table.insert(corners, sg.a + f * c[1] + sg.r * c[2])
				end
				list = { makeFace(sg, corners, sg.a, sg.u) }
				for _, extra in sg.extraFaces or {} do
					table.insert(list, extra)
				end
			end
		end
		faceLists[i] = list
	end
	local function facesAt(i: number): any
		return faceLists[if closed then (i - 1) % segCount + 1 else i]
	end
	-- Pieces that can reach a point are found by distance along the road: on a bend no tighter than the road's
	-- half-width they lie within about (pi / 2 + 1) * halfW of it (with their miters), while another level of a
	-- spiral is at least 2 pi halfW away. arcLen[i] = plan distance along the road to vertex i.
	local arcLen = table.create(segCount + 1, 0)
	for i, sg in segs do
		arcLen[i + 1] = arcLen[i] + Vector3.new(sg.b.X - sg.a.X, 0, sg.b.Z - sg.a.Z).Magnitude
	end
	local total, reachArc = arcLen[segCount + 1], 3 * halfW
	local function arcAt(i)
		-- also for indices past either end of a closed road
		local w = (i - 1) % segCount
		return arcLen[w + 1] + total * ((i - 1 - w) // segCount)
	end
	-- first..last = the pieces (indices wrap on a closed road) within reachArc of path vertices v..v2
	local function window(v: number, v2: number): (number, number)
		local minIdx = if closed then v2 - segCount + 1 else 1
		local maxIdx = if closed then v + segCount - 1 else segCount
		local first, last = math.max(v - 1, minIdx), math.min(v2, maxIdx)
		local lowArc, highArc = arcAt(v) - reachArc, arcAt(v2) + reachArc
		while first > minIdx and arcAt(first) >= lowArc do
			first -= 1
		end
		while last < maxIdx and arcAt(last + 1) <= highArc do
			last += 1
		end
		return first, if closed then math.min(last, first + segCount - 1) else last
	end
	-- Highest and lowest road surface at plan point q: the planes s1 and s2 ({ a = point, u = normal }, a road
	-- piece or corner cylinder known to cover q), plus the pieces around path vertex v that reach q too (on the
	-- inside of a bend that is tight for the road's width, a piece's square end can reach past its neighbours).
	local function surfaceAt(q: any, s1: any, s2: any, v: number): (number, number)
		local base = pieceHeight(s1, q)
		local highest, lowest = base, base
		if s2 then
			local y = pieceHeight(s2, q)
			highest, lowest = math.max(highest, y), math.min(lowest, y)
		end
		local first, last = window(v, v)
		local qx, qz = q.X, q.Z
		for i = first, last do
			for _, ft in facesAt(i) do
				if
					ft.sg ~= s1
					and ft.sg ~= s2
					and qx >= ft.x0
					and qx <= ft.x1
					and qz >= ft.z0
					and qz <= ft.z1
					and faceOutside(ft, qx, qz) <= 0
				then
					local y = faceY(ft, qx, qz)
					if math.abs(y - base) <= LEVEL_GAP then
						if y > highest then
							highest = y
						end
						if y < lowest then
							lowest = y
						end
					end
				end
			end
		end
		return highest, lowest
	end
	local function put(q: any, v: number, s1: any, s2: any)
		local hi, lo = surfaceAt(q, s1, s2, v)
		table.insert(out, Vector3.new(q.X, hi, q.Z))
		table.insert(lift, if hi - lo > 1e-4 then hi - lo else 0)
		table.insert(from, v)
	end
	for v = 1, n do
		local prev: any = if v > 1 then segs[v - 1] elseif closed then segs[segCount] else nil
		local nxt: any = segs[v]
		local p: any = path[v]
		if not (prev and nxt) then
			local sg = prev or nxt
			-- an end cut along another road's edge (an intersection, see roadSurface): the line runs on to that edge
			local cut: any = if prev then prev.endCut else nxt.startCut
			if cut then
				local m = if cut:Dot(sg.r) < 0 then -cut else cut
				put(p + m * (off / math.max(m:Dot(sg.r), 0.25)), v, sg)
			else
				put(p + sg.r * off, v, sg)
			end
		elseif roundAt[v] then
			local phi, r1, r2 = roundAt[v], prev.r, nxt.r
			if off * phi > 0 then
				local side = Vector3.yAxis:Cross(r1)
				local steps, push = arcChords(math.abs(phi), math.abs(off), S.CurveTolerance)
				-- the arc runs over the corner cylinder, whose top is square to the pieces' average up
				local disc = { a = p, u = (prev.u + nxt.u).Unit }
				for k = 0, steps do
					local a = phi * k / steps
					local edge = if k == 0 then prev elseif k == steps then nxt else nil
					local scale = if edge then 1 else push
					put(p + (r1 * math.cos(a) + side * math.sin(a)) * (off * scale), v, disc, edge)
				end
			elseif math.abs(phi) < math.rad(150)
				and math.abs(off) * math.tan(math.abs(phi) / 2) < 0.9 * math.min(prev.len, nxt.len)
			then
				local m = (r1 + r2).Unit
				put(p + m * (off / m:Dot(r2)), v, prev, nxt)
			else
				-- the inner miter point would land past the segment ends, so bevel across the corner instead
				put(p + r1 * off, v, prev, nxt)
				put(p + r2 * off, v, prev, nxt)
			end
		else
			local m = prev.r + nxt.r
			if m.Magnitude < 1e-3 then
				put(p + nxt.r * off, v, prev, nxt)
			else
				m = m.Unit
				put(p + m * (off / math.max(m:Dot(nxt.r), 0.25)), v, prev, nxt)
			end
			-- only overlapping boxes leave a step to slide past (triangles and cut-back boxes meet edge to edge)
			if not (prev.faces or nxt.faces) and prev.e1 >= 0 and nxt.e0 >= 0 then
				joints[#out] = { prev, nxt, v }
			end
		end
	end

	-- At a joint, the piece on top overlaps the other piece's line before or after the corner (its square end face
	-- crosses that line, far from the corner on the inside of the bend), and a straight marking can't climb that
	-- step in time. So the vertex slides back along the incoming line, or ahead along the outgoing one, just far
	-- enough that the marking clears the step; at a crest both happen and the line gets a short connector.
	local count = #out
	local back, ahead = {}, {}
	-- Slides q toward f (the neighbouring vertex) until a line from f clears top's face at `face` along its heading.
	local function slide(joint, top, face, q, f)
		local heading = Vector3.new(top.d.X, 0, top.d.Z).Unit
		local span = Vector3.new(q.X - f.X, 0, q.Z - f.Z)
		local sF = Vector3.new(f.X - top.a.X, 0, f.Z - top.a.Z):Dot(heading)
		local sQ = sF + span:Dot(heading)
		-- the step the line meets at the crossing, measured from where the line starts
		local step = heightOn(top.a, top.u, f) - f.Y
		if math.abs(sQ - sF) < 1e-6 or step <= MARK_SINK then
			return nil
		end
		local tCross = (face - sF) / (sQ - sF)
		-- at most halfway toward f, so slides from neighbouring joints can't cross (the last check covers the rest)
		local t = math.max(tCross * step / (step - MARK_SINK), 0.5)
		if tCross <= 0 or tCross >= 1 or t >= 1 then
			return nil
		end
		local v = f + span * t
		local hi, lo = surfaceAt(v, joint[1], joint[2], joint[3])
		return { Vector3.new(v.X, hi, v.Z), if hi - lo > 1e-4 then hi - lo else 0 }
	end
	-- back slides go forward from the vertex before (already placed), ahead slides backward from the one after
	for k = 1, count do
		local joint = joints[k]
		local before = if k > 1 then k - 1 elseif closed then count else nil
		if joint and before then
			local B = joint[2]
			local f = if back[before] then back[before][1] else out[before]
			back[k] = slide(joint, B, -B.e0 * Vector3.new(B.d.X, 0, B.d.Z).Magnitude, out[k], f)
		end
	end
	for k = count, 1, -1 do
		local joint = joints[k]
		local after = if k < count then k + 1 elseif closed then 1 else nil
		if joint and after then
			local A = joint[1]
			local nextFirst = back[after] or ahead[after]
			local f = if nextFirst then nextFirst[1] else out[after]
			ahead[k] = slide(joint, A, (A.len + A.e1) * Vector3.new(A.d.X, 0, A.d.Z).Magnitude, out[k], f)
		end
	end
	local final: { any }, finalLift: { number }, finalFrom: { number }, movable: { any } = {}, {}, {}, {}
	-- straight runs over triangulated pieces cross their folds, so those always get the last check below
	local adjusted = next(back) ~= nil or next(ahead) ~= nil or anyTriangles
	for k = 1, count do
		for _, s in { back[k] or false, ahead[k] or false } do
			if s then
				table.insert(final, s[1])
				table.insert(finalLift, s[2])
				table.insert(finalFrom, from[k])
				movable[#final] = true
			end
		end
		if not (back[k] or ahead[k]) then
			table.insert(final, out[k])
			table.insert(finalLift, lift[k])
			table.insert(finalFrom, from[k])
			movable[#final] = joints[k] ~= nil
			adjusted = adjusted or lift[k] > 0
		end
	end

	-- A run across a piece laid as triangles cuts under their folds or floats over them (most in the middle of a
	-- strip, hardly at its sides); where that would show, the line gets a point on the fold and bends with the surface.
	if anyTriangles then
		local m = #final
		local fFinal: { any }, fLift: { number }, fFrom: { number }, fMovable: { any } = {}, {}, {}, {}
		for k = 1, m do
			table.insert(fFinal, final[k])
			table.insert(fLift, finalLift[k])
			table.insert(fFrom, finalFrom[k])
			fMovable[#fFinal] = movable[k]
			local k2 = if k < m then k + 1 elseif closed then 1 else nil
			local v = finalFrom[k]
			local sg = segs[v]
			if k2 and sg and sg.folds and finalFrom[k2] == (if closed then v % segCount + 1 else v + 1) then
				local a, b = final[k], final[k2]
				local rx, rz = b.X - a.X, b.Z - a.Z
				local cuts = {}
				for _, fold in sg.folds do
					local p, q = fold[1], fold[2]
					local sx, sz = q.X - p.X, q.Z - p.Z
					local den = rx * sz - rz * sx
					if math.abs(den) > 1e-9 then
						local t = ((p.X - a.X) * sz - (p.Z - a.Z) * sx) / den
						local u = ((p.X - a.X) * rz - (p.Z - a.Z) * rx) / den
						if t > 0.01 and t < 0.99 and u >= 0 and u <= 1 then
							table.insert(cuts, t)
						end
					end
				end
				table.sort(cuts)
				for _, t in cuts do
					local c = Vector3.new(a.X + rx * t, 0, a.Z + rz * t)
					local hi, lo = surfaceAt(c, sg, nil, v)
					if math.abs(hi - (a.Y + (b.Y - a.Y) * t)) > FOLD_GAP then
						table.insert(fFinal, Vector3.new(c.X, hi, c.Z))
						table.insert(fLift, if hi - lo > 1e-4 then hi - lo else 0)
						table.insert(fFrom, v)
						fMovable[#fFinal] = false
					end
				end
			end
		end
		final, finalLift, finalFrom, movable = fFinal, fLift, fFrom, fMovable
	end

	-- On the inside of a bend, the corners of a piece shorter than the offset times its turn swap over, and slides
	-- from neighbouring joints can pass each other; drop a joint point that makes the line double back.
	local j = 1
	while adjusted and j <= #final and #final > 3 do
		local m = #final
		local a = final[if j > 1 then j - 1 elseif closed then m else 0]
		local c = final[if j < m then j + 1 elseif closed then 1 else 0]
		local b = final[j]
		if
			movable[j]
			and a
			and c
			and Vector3.new(b.X - a.X, 0, b.Z - a.Z):Dot(Vector3.new(c.X - b.X, 0, c.Z - b.Z)) < 0
		then
			table.remove(final, j)
			table.remove(finalLift, j)
			table.remove(finalFrom, j)
			table.remove(movable, j)
			j = math.max(j - 1, 1)
		else
			j += 1
		end
	end

	-- Last check, for bends tight for the road's width where a piece further along reaches across a run: lift any
	-- run that still dips into the road (along its centre or either edge), and let its ends reach down as far.
	-- Each piece's top is a plane, so over the stretch of a run it covers the dip is largest at an end of it.
	-- Clips the run x0 + dx * t, z0 + dz * t (t in 0..1) to face f; returns t0 > t1 if it misses it.
	local function clipToFace(f, x0, z0, dx, dz)
		local t0, t1 = 0, 1
		for _, e in f.edges do
			local room = e[3] - (e[1] * x0 + e[2] * z0)
			local rate = e[1] * dx + e[2] * dz
			if math.abs(rate) < 1e-12 then
				-- running along this edge: on it counts as inside (a strip's edge often lies on the road's)
				if room < -1e-4 then
					return 2, 1
				end
			elseif rate > 0 then
				t1 = math.min(t1, (room + 1e-4) / rate)
			else
				t0 = math.max(t0, (room + 1e-4) / rate)
			end
		end
		return t0, t1
	end
	-- How far the road stands above the run from a to b under either edge of the line (worst point and where); with
	-- below, how far the run stands above the road instead.
	local function worstDip(a, b, v, v2, below)
		local ax, ay, az, by = a.X, a.Y, a.Z, b.Y
		local dx, dz = b.X - ax, b.Z - az
		local dl = math.sqrt(dx * dx + dz * dz)
		local pad = width / 2
		-- sideways to the run; the dip changes linearly across the line, so its edges are the worst places
		local sx, sz = if dl > 1e-6 then -dz / dl * pad else 0, if dl > 1e-6 then dx / dl * pad else 0
		local x0, x1 = math.min(ax, ax + dx) - pad, math.max(ax, ax + dx) + pad
		local z0, z1 = math.min(az, az + dz) - pad, math.max(az, az + dz) + pad
		local worst, worstT = -math.huge, 0.5
		local first, last = window(v, v2)
		for i = first, last do
			for _, ft in facesAt(i) do
				if ft.x1 >= x0 and ft.x0 <= x1 and ft.z1 >= z0 and ft.z0 <= z1 then
					for side = -1, 1, 2 do
						local ex0, ez0 = ax + sx * side, az + sz * side
						local t0, t1 = clipToFace(ft, ex0, ez0, dx, dz)
						if t0 <= t1 then
							for _, t in { t0, t1 } do
								local over = faceY(ft, ex0 + dx * t, ez0 + dz * t) - (ay + (by - ay) * t)
								if below then
									over = -over
								end
								if over <= LEVEL_GAP and over > worst then
									worst, worstT = over, t
								end
							end
						end
					end
				end
			end
		end
		return worst, worstT
	end
	-- path vertices k1's and k2's points came from (k2's past the end on the closing run of a loop)
	local function spanOf(k1, k2)
		local v, v2 = finalFrom[k1], finalFrom[k2]
		return v, if v2 < v then v2 + segCount else v2
	end
	if adjusted then
		-- Each pass lifts a run's ends just enough to clear its worst point, mostly at the end nearest it, so the line
		-- climbs a staircase of overlapping pieces smoothly; the last pass lifts both ends evenly, which leaves
		-- every run clear. Lifting a point only ever raises the runs on either side of it, so after the first pass
		-- only the runs just lifted (which may have more points to clear) are checked again.
		local m = #final
		local check = {}
		for k = 1, if closed then m else m - 1 do
			table.insert(check, k)
		end
		for pass = 1, 5 do
			local again = {}
			for _, k in check do
				local k2 = k % m + 1
				local a, b = final[k], final[k2]
				local over, t = worstDip(a, b, spanOf(k, k2))
				local need = over - MARK_SINK
				if need > 1e-4 then
					local w = (1 - t) ^ 2 + t ^ 2
					local ua = if pass < 5 then need * (1 - t) / w else need
					local ub = if pass < 5 then need * t / w else need
					final[k], final[k2] = a + Vector3.new(0, ua, 0), b + Vector3.new(0, ub, 0)
					finalLift[k], finalLift[k2] = finalLift[k] + ua, finalLift[k2] + ub
					table.insert(again, k)
				end
			end
			if #again == 0 then
				break
			end
			check = again
		end
		-- a wide strip lies level across, so where the road falls away under one of its edges it would float there:
		-- it reaches down that far (from the gap a marking leaves under itself anyway)
		if width > 1 then
			for k = 1, if closed then m else m - 1 do
				local k2 = k % m + 1
				local v, v2 = spanOf(k, k2)
				local under = worstDip(final[k], final[k2], v, v2, true) - (MARK_H - MARK_TOP)
				if under > 0 then
					finalLift[k], finalLift[k2] = math.max(finalLift[k], under), math.max(finalLift[k2], under)
				end
			end
		end
	end
	-- For pieces laid straight across several points of the line (dashes): how far the road stands above the
	-- straight chord from a to b, which runs from near point k1 to near point k2.
	local function chordDip(a, b, k1, k2)
		return (worstDip(a, b, spanOf(k1, k2)))
	end
	-- along[k] = distance along the centerline to point k (for cutting the line into pieces): its plan position
	-- projected onto the piece leaving its vertex, or the one arriving there if the point lies before the vertex.
	local cumLen = table.create(segCount + 1, 0)
	for i, sg in segs do
		cumLen[i + 1] = cumLen[i] + sg.len
	end
	local function proj(sg: any, w: any): number
		local f = Vector3.new(sg.d.X, 0, sg.d.Z)
		return if f.Magnitude > 1e-6 then w:Dot(f.Unit) / f.Magnitude else 0
	end
	local along: any = table.create(#final)
	for k, q in final do
		local v = finalFrom[k]
		local leaving: any = segs[v]
		local arriving: any = if v > 1 then segs[v - 1] elseif closed then segs[segCount] else nil
		local w = Vector3.new(q.X - path[v].X, 0, q.Z - path[v].Z)
		-- past an end cut along another road's edge, a line runs on beyond the end's square cross-section
		if leaving and (not arriving or proj(leaving, w) >= 0) then
			along[k] = cumLen[v] + math.clamp(proj(leaving, w), if leaving.startCut then -math.huge else 0, leaving.len)
		elseif arriving then
			along[k] = cumLen[v] + math.clamp(proj(arriving, w), -arriving.len, if arriving.endCut then math.huge else 0)
		else
			along[k] = cumLen[v]
		end
	end
	-- along.runs: where each run (point k to the next) starts and ends along the centerline, for cutting it exactly
	-- on a cross-section. A run from one vertex's points to the next one's is measured square to the piece it runs
	-- beside (per point, the inside corner of a bend would sit off by its setback on one of its two runs), lo..hi
	-- being that piece's stretch; other runs (round corners, connectors past a step) go by their points.
	local fm, length = #final, cumLen[segCount + 1]
	local rFrom: { number }, rTo: { number }, rLo: { number }, rHi: { number } = {}, {}, {}, {}
	for k = 1, if closed then fm else fm - 1 do
		local k2 = k % fm + 1
		local v, v2 = finalFrom[k], finalFrom[k2]
		local sg: any = segs[v]
		if sg and v2 == (if closed then v % segCount + 1 else v + 1) then
			local p0 = path[v]
			rFrom[k] = cumLen[v] + proj(sg, Vector3.new(final[k].X - p0.X, 0, final[k].Z - p0.Z))
			rTo[k] = cumLen[v] + proj(sg, Vector3.new(final[k2].X - p0.X, 0, final[k2].Z - p0.Z))
			rLo[k], rHi[k] = cumLen[v], cumLen[v + 1]
		else
			rFrom[k], rTo[k] = along[k], along[k2] + (if k2 < k then length else 0)
			rLo[k], rHi[k] = -math.huge, math.huge
		end
	end
	along.runs = { from = rFrom, to = rTo, lo = rLo, hi = rHi }
	return final, finalLift, adjusted, chordDip, along
end

--------------------------------------------------------------------------------
-- Piece emission
--------------------------------------------------------------------------------

local function withLength(size: any, axis: number, len: number): any
	return if axis == 1
		then Vector3.new(len, size.Y, size.Z)
		elseif axis == 2 then Vector3.new(size.X, len, size.Z)
		else Vector3.new(size.X, size.Y, len)
end

-- One box (or tiled mesh pieces) from a to b whose top face sits `top` studs above the a-b line; normal (optional):
-- the surface it lies on, which it is banked to where that also slopes across it.
local function emitStrip(parent: any, src: any, a: any, b: any, width: number, height: number, top: number, name: string, normal: any?): number
	local v = b - a
	local len = v.Magnitude
	if len < 1e-3 then
		return 0
	end
	local d = v / len
	local r, u = frameFor(d)
	if normal then
		local up = normal - d * normal:Dot(d)
		if up.Magnitude > 1e-6 then
			u = up.Unit
			r = d:Cross(u)
		end
	end
	local pieces = if src.tile > 0 then math.max(1, math.round(len / src.tile)) else 1
	local pieceLen = len / pieces
	local base = src.base
	base.Name = name
	for k = 0, pieces - 1 do
		local pos = a + d * (pieceLen * (k + 0.5)) + u * (top - height / 2)
		local p = base:Clone()
		if src.faceUp then
			-- Front face up: a Front-face Texture maps like an upright decal, U across and V along the road
			p.Size = Vector3.new(width, pieceLen, height)
			p.CFrame = CFrame.fromMatrix(pos, r, -d, -u)
			-- whole dash periods per piece keep the pattern symmetric, so either tiling corner lines up
			p:FindFirstChild("Markings").StudsPerTileV = pieceLen / math.max(1, math.round(pieceLen / src.period))
			-- (bike symbols painted in: as many as Symbol Every divides the piece into, none where they'd be stretched or
			-- squeezed by more than a third, see prepareSources)
			local sym = p:FindFirstChild("BikeSymbols")
			if sym then
				local n = math.round(pieceLen / src.symbolTile)
				local fit = if n >= 1 then pieceLen / (n * src.symbolTile) else 0
				if fit >= 0.75 and fit <= 4 / 3 then
					sym.StudsPerTileV = pieceLen / n
				else
					sym:Destroy()
				end
			end
		elseif src.axisX then
			p.Size = Vector3.new(pieceLen, height, width)
			p.CFrame = CFrame.fromMatrix(pos, r, u, -d) * ROT_X
		else
			p.Size = Vector3.new(width, height, pieceLen)
			p.CFrame = CFrame.fromMatrix(pos, r, u, -d)
		end
		p.Parent = parent
	end
	return pieces
end

-- One WedgePart whose top face is the right triangle (f, p, q), right angle at f, `thickness` deep below it. A
-- WedgePart's cross-section (its YZ plane) is the right triangle (-Y/2, +Z/2), (+Y/2, +Z/2), (-Y/2, -Z/2).
local function emitRightWedge(parent: any, base: any, f: any, p: any, q: any, thickness: number, name: string): number
	local yv, zv = p - f, f - q
	local ylen, zlen = yv.Magnitude, zv.Magnitude
	if ylen < 1e-3 or zlen < 1e-3 then
		return 0
	end
	local yAxis, zAxis = yv / ylen, zv / zlen
	local xAxis = yAxis:Cross(zAxis)
	local down = if xAxis.Y > 0 then -xAxis else xAxis
	local w = base:Clone()
	w.Name = name
	w.Size = Vector3.new(thickness, ylen, zlen)
	w.CFrame = CFrame.fromMatrix(f + yAxis * (ylen / 2) - zAxis * (zlen / 2) + down * (thickness / 2), xAxis, yAxis, zAxis)
	w.Parent = parent
	return 1
end

-- Fills triangle (a, b, c) with two WedgeParts, split at the foot of its altitude onto its longest side.
local function emitTriangle(parent: any, base: any, a: any, b: any, c: any, thickness: number, name: string): number
	local ab, bc, ca = (b - a).Magnitude, (c - b).Magnitude, (a - c).Magnitude
	-- make bc the longest side, so a (the apex) is opposite it
	if ab >= bc and ab >= ca then
		a, b, c = c, a, b
	elseif ca >= bc and ca >= ab then
		a, b, c = b, c, a
	end
	local side = c - b
	local len2 = side:Dot(side)
	if len2 < 1e-9 then
		return 0
	end
	local foot = b + side * math.clamp((a - b):Dot(side) / len2, 0, 1)
	return emitRightWedge(parent, base, foot, a, b, thickness, name) + emitRightWedge(parent, base, foot, a, c, thickness, name)
end

-- Calls fn(i, runs, a, b) for each straight run of a polyline, extended so neighbouring runs (width wide) meet
-- without a notch on the outside of the bend. Only bends in plan need that: each run is extended along its own
-- slope by what closes the notch in plan (a run's slope changing at a crest leaves no notch worth filling, and
-- extending steep runs where a line rides over overlapping road pieces would push their ends into the road).
local function eachRun(poly: any, closed: boolean, width: number, fn: any)
	local m = #poly
	local runs = if closed then m else m - 1
	local dirs, plans = table.create(runs), table.create(runs)
	for i = 1, runs do
		local v = poly[i % m + 1] - poly[i]
		local f = Vector3.new(v.X, 0, v.Z)
		dirs[i] = if v.Magnitude > 1e-4 then v.Unit else false
		plans[i] = if f.Magnitude > 1e-4 then f.Unit else false
	end
	local function miter(i1, i2, d)
		local f1, f2 = plans[i1], plans[i2]
		if not (f1 and f2) then
			return 0
		end
		local e = width / 2 * math.min(math.tan(math.acos(math.clamp(f1:Dot(f2), -1, 1)) / 2), 4)
		return e / math.max(Vector3.new(d.X, 0, d.Z).Magnitude, 0.2)
	end
	for i = 1, runs do
		local d = dirs[i]
		if d then
			local prev = if i > 1 then i - 1 elseif closed then runs else nil
			local nxt = if i < runs then i + 1 elseif closed then 1 else nil
			local e0 = if prev then miter(prev, i, d) else 0
			local e1 = if nxt then miter(i, nxt, d) else 0
			fn(i, runs, poly[i] - d * e0, poly[i % m + 1] + d * e1)
		end
	end
end

-- poly (and its lifts) without the points where it carries straight on (a joint without a bend, such as where a ramp is
-- split at the road's edge), so each straight run is one part; a point stays where the run's reach (the larger lift at
-- its ends) wouldn't cover its own.
local function straightRuns(poly: any, lift: any): (any, any)
	local m = #poly
	if m < 3 then
		return poly, lift
	end
	local pts, lifts = { poly[1] }, { lift[1] }
	for k = 2, m - 1 do
		local a, p, b = pts[#pts], poly[k], poly[k + 1]
		local ab = b - a
		local len = ab.Magnitude
		local straight = len > 1e-6
			and (p - a):Cross(ab).Magnitude / len < 1e-3
			and (p - a):Dot(ab) > 0
			and (b - p):Dot(ab) > 0
			and lift[k] <= math.max(lifts[#lifts], lift[k + 1]) + 1e-6
		if not straight then
			table.insert(pts, p)
			table.insert(lifts, lift[k])
		end
	end
	table.insert(pts, poly[m])
	table.insert(lifts, lift[m])
	return pts, lifts
end

-- lift (from offsetPath) = how far each point sits above the lower road piece there; strips reach down by it.
-- top (default MARK_TOP) = how far their tops sit above the line, name the parts' name (default "Line").
local function emitPolyline(parent: any, src: any, poly: any, closed: boolean, width: number, lift: any, top: number?, name: string?): number
	poly, lift = straightRuns(poly, lift)
	local m, made = #poly, 0
	eachRun(poly, closed, width, function(i, runs, a, b)
		local runTop = (top or MARK_TOP) + levelOf(i, runs, closed) * 0.005
		local reach = math.max(lift[i], lift[i % m + 1])
		made += emitStrip(parent, src, a, b, width, MARK_H + reach, runTop, name or "Line")
	end)
	return made
end

-- Walks a polyline from offsetPath: returns its length and piece(s0, s1), the ends of a straight piece spanning
-- distances s0..s1 along it plus how far that piece must reach down. A straight piece cuts under the bend of a
-- crest and floats over a dip, so it is raised to clear the corners it spans and reaches down to the lowest of
-- them, as well as by the lift where it touches. chordDip (from offsetPath) also raises it where it cuts across
-- the inside of a sharp corner on a slope, whose road can stand higher than the line there.
local function walker(poly, closed, lift, chordDip): (number, any)
	local pts, lifts = table.clone(poly), table.clone(lift)
	if closed then
		table.insert(pts, poly[1])
		table.insert(lifts, lift[1])
	end
	local m = #pts
	local csegm = table.create(m, 0)
	for i = 2, m do
		csegm[i] = csegm[i - 1] + (pts[i] - pts[i - 1]).Magnitude
	end

	local idx = 1
	local function at(s)
		while idx > 1 and csegm[idx] > s do
			idx -= 1
		end
		while idx < m - 1 and csegm[idx + 1] < s do
			idx += 1
		end
		local segLen = csegm[idx + 1] - csegm[idx]
		return pts[idx]:Lerp(pts[idx + 1], if segLen > 0 then (s - csegm[idx]) / segLen else 0)
	end

	local function piece(s0, s1)
		local a = at(s0)
		local first = idx
		local b = at(s1)
		local reach = 0
		for i = first, idx + 1 do
			reach = math.max(reach, lifts[i])
		end
		local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local rise, dip = 0, 0
		-- where every bend it spans is a crest, a dip or a gentle turn (no connector stepping between pieces at different
		-- heights), the one it strays furthest from: distance along the line and by how much
		local worst, worstAt, regular = 0, nil, true
		if ab.Magnitude > 1e-3 then
			for i = first + 1, idx do
				local t = math.clamp(Vector3.new(pts[i].X - a.X, 0, pts[i].Z - a.Z):Dot(ab) / ab:Dot(ab), 0, 1)
				local above = pts[i].Y - (a.Y + (b.Y - a.Y) * t)
				rise, dip = math.max(rise, above), math.max(dip, -above)
				if csegm[i] > s0 + 1e-3 and csegm[i] < s1 - 1e-3 then
					local inA, outA = pts[i] - pts[i - 1], if i < m then pts[i + 1] - pts[i] else Vector3.zero
					local inP, outP = Vector3.new(inA.X, 0, inA.Z), Vector3.new(outA.X, 0, outA.Z)
					regular = regular
						and inP.Magnitude > 0.05
						and outP.Magnitude > 0.05
						and inP.Unit:Dot(outP.Unit) > 0.866
						and math.abs(inA.Y) < inP.Magnitude
						and math.abs(outA.Y) < outP.Magnitude
					if math.abs(above) > worst then
						worst, worstAt = math.abs(above), csegm[i]
					end
				end
			end
		end
		-- (nor over pieces overlapping by more than a climbing bend's step, where its points sit on the higher one)
		for i = first, math.min(idx + 1, m) do
			regular = regular and lifts[i] <= SMOOTH_STEP
		end
		if not regular then
			worst, worstAt = 0, nil
		end
		local up = Vector3.new(0, rise, 0)
		if chordDip then
			local over = chordDip(a + up, b + up, first, if idx + 1 > #poly then 1 else idx + 1) - MARK_SINK
			if over > 0 then
				rise += over
				up = Vector3.new(0, rise, 0)
			end
		end
		return a + up, b + up, reach + rise + dip, worst, worstAt
	end
	return csegm[m], piece
end

-- Dashes `dash` studs long and `gap` apart along poly, centred on it (round a closed line, stretched slightly to fit it
-- whole); top, name as for emitStrip (default MARK_TOP, "Dash"). cross (optional): instead one dash centred where the
-- line crosses each of those cross-sections of another line's dashes (as this returns), none where it doesn't within
-- their reach, so lines dashed side by side (a bike lane's paint and its lines) have their dashes side by side, round
-- bends too. Returns how many parts it made and the cross-section through the middle of each dash: { at, across, reach }
-- = a point on it, the plan direction square to the dash, how far beside it another line may cross; parent nil: none
-- made, those alone.
local function emitDashed(parent: any, src: any, poly: any, closed: boolean, width: number, dash: number, gap: number, lift: any, chordDip: any, top: number?, name: string?, cross: { any }?): (number, { any })
	local total, piece = walker(poly, closed, lift, chordDip)
	local period = dash + gap
	-- (where each dash starts along the line)
	local starts: { number } = {}
	if cross then
		local pts = table.clone(poly)
		if closed then
			table.insert(pts, poly[1])
		end
		for _, sec in cross do
			local best, bestT, run = nil, math.huge, 0
			for i = 1, #pts - 1 do
				local a, b = pts[i], pts[i + 1]
				local len = (b - a).Magnitude
				local e = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
				local den = sec.across.X * e.Z - sec.across.Z * e.X
				if math.abs(den) > 1e-9 then
					local w = Vector3.new(a.X - sec.at.X, 0, a.Z - sec.at.Z)
					local t = (w.X * e.Z - w.Z * e.X) / den
					local f = (w.X * sec.across.Z - w.Z * sec.across.X) / den
					if f >= -1e-6 and f <= 1 + 1e-6 and math.abs(t) < math.abs(bestT) then
						best, bestT = run + math.clamp(f, 0, 1) * len, t
					end
				end
				run += len
			end
			if best and math.abs(bestT) <= sec.reach then
				table.insert(starts, best - dash / 2)
			end
		end
	else
		local count, start
		if closed then
			-- stretch the pattern slightly so a loop has no half-dash at the seam
			count = math.max(1, math.round(total / period))
			local scale = total / (count * period)
			dash, period, start = dash * scale, period * scale, 0
		else
			count = math.floor((total + gap) / period)
			start = (total - (count * period - gap)) / 2
		end
		for k = 0, count - 1 do
			table.insert(starts, start + k * period)
		end
	end

	-- a dash straight across a crest or dip stands off the road there; where that would show (more than the Line Fold
	-- Gap), it bends with the road at the bend it strays furthest from, and so on
	local function dashPart(s0: number, s1: number, depth: number): number
		local a, b, reach, off, bendAt = piece(s0, s1)
		if off > FOLD_GAP and bendAt and depth < 4 then
			return dashPart(s0, bendAt, depth + 1) + dashPart(bendAt, s1, depth + 1)
		end
		return emitStrip(parent, src, a, b, width, MARK_H + reach, top or MARK_TOP, name or "Dash")
	end
	local made, sections = 0, {}
	for _, s0 in starts do
		local s1 = s0 + dash
		if cross then
			-- (a line running on past the other's ends, or stopping short of them, has its dash there cut short)
			s0, s1 = math.max(s0, 0), math.min(s1, total)
		end
		if not cross or s1 - s0 > 0.25 then
			if not cross then
				local a, b = piece(s0, s1)
				local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
				if d.Magnitude > 1e-6 then
					d = d.Unit
					table.insert(sections, {
						at = (a + b) / 2, across = Vector3.new(-d.Z, 0, d.X), reach = width / 2 + S.LineWidth + 1,
					})
				end
			end
			if parent then
				made += dashPart(s0, s1, 0)
			end
		end
	end
	return made, sections
end

-- Splits a line from offsetPath (points poly, lifts lift, centerline distances along, with along.runs when it has
-- them; total = centerline length)
-- by centerline distance: ranges = { { s0, s1, style } } restyle those stretches (style "Gap" leaves them out; later
-- ranges win where they overlap), the rest keeps style. Returns open pieces { poly, lift, style, map } (map[j] =
-- index of the line point at or before piece point j), or nil if no range touches the line.
local function splitLine(poly, lift, along, closed, total, style, ranges): any
	local pts, lifts, map, at = table.clone(poly), table.clone(lift), table.create(#poly), table.create(#poly)
	for k = 1, #poly do
		-- running max: points on a tight inner bend can project slightly out of order
		at[k] = if k == 1 then along[1] else math.max(at[k - 1], along[k])
		map[k] = k
	end
	if closed then
		table.insert(pts, poly[1])
		table.insert(lifts, lift[1])
		table.insert(at, at[1] + total)
		table.insert(map, 1)
	end
	local m = #pts
	local lo, hi = at[1], at[m]
	local function inside(x, r)
		if closed and total > 0 and r[2] - r[1] < total then
			return (x - r[1]) % total <= r[2] - r[1]
		end
		return x >= r[1] and x <= r[2]
	end
	local cuts = { lo, hi }
	for _, r in ranges do
		for _, s in { r[1], r[2] } do
			for shift = if closed then -1 else 0, if closed then 1 else 0 do
				local x = s + shift * total
				if x > lo and x < hi then
					table.insert(cuts, x)
				end
			end
		end
	end
	table.sort(cuts)
	local spans = {}
	for i = 1, #cuts - 1 do
		local p, q = cuts[i], cuts[i + 1]
		if q - p > 1e-6 then
			local mid, st = (p + q) / 2, style
			for _, r in ranges do
				if inside(mid, r) then
					st = r[3]
				end
			end
			local last = spans[#spans]
			if last and last[3] == st then
				last[2] = q
			else
				table.insert(spans, { p, q, st })
			end
		end
	end
	if #spans <= 1 and (not spans[1] or spans[1][3] == style) then
		return nil
	end

	-- point at centerline distance x (k = the run it lies on): on the run beside the piece whose stretch holds x, where
	-- runs are measured (see offsetPath), else the nearest end of a run (the inside of a bend)
	local runs: any = along.runs
	local function cutAt(x: number): (any, number, number)
		-- (round a closed line, its end is back on its first point, past the run closing it)
		if closed and x >= hi - 1e-9 then
			return pts[m], lifts[m], m - 1
		end
		if runs then
			local bestK, bestT, bestD = 1, 0, math.huge
			for k = 1, m - 1 do
				local a0, a1 = runs.from[k], runs.to[k]
				local lo2, hi2 = math.min(a0, a1), math.max(a0, a1)
				if math.max(lo2, runs.lo[k]) <= math.min(hi2, runs.hi[k]) then
					lo2, hi2 = math.max(lo2, runs.lo[k]), math.min(hi2, runs.hi[k])
				end
				local d = if x < lo2 then lo2 - x elseif x > hi2 then x - hi2 else 0
				if d < bestD - 1e-9 then
					bestK, bestD = k, d
					bestT = if math.abs(a1 - a0) > 1e-9 then math.clamp((x - a0) / (a1 - a0), 0, 1) else 0
				end
			end
			return pts[bestK]:Lerp(pts[bestK + 1], bestT), math.max(lifts[bestK], lifts[bestK + 1]), bestK
		end
		local k = 1
		while k < m - 1 and at[k + 1] < x do
			k += 1
		end
		local span = at[k + 1] - at[k]
		local t = if span > 1e-9 then math.clamp((x - at[k]) / span, 0, 1) else 0
		return pts[k]:Lerp(pts[k + 1], t), math.max(lifts[k], lifts[k + 1]), k
	end
	local pieces = {}
	for _, sp in spans do
		if sp[3] ~= "Gap" then
			local a, liftA, kA = cutAt(sp[1])
			local b, liftB, kB = cutAt(sp[2])
			local piecePts, pieceLift, pieceMap = { a }, { liftA }, { map[kA] }
			for k = kA + 1, kB do
				local keep = if runs then (pts[k] - a).Magnitude > 1e-6 and (pts[k] - b).Magnitude > 1e-6
					else at[k] > sp[1] and at[k] < sp[2]
				if keep then
					table.insert(piecePts, pts[k])
					table.insert(pieceLift, lifts[k])
					table.insert(pieceMap, map[k])
				end
			end
			table.insert(piecePts, b)
			table.insert(pieceLift, liftB)
			table.insert(pieceMap, map[kB])
			local len = 0
			for j = 2, #piecePts do
				len += (piecePts[j] - piecePts[j - 1]).Magnitude
			end
			if len > 0.05 then
				table.insert(pieces, { poly = piecePts, lift = pieceLift, style = sp[3], map = pieceMap, from = sp[1], to = sp[2] })
			end
		end
	end
	-- (round a closed line, the piece running to its end and the one starting it carry on into each other: one piece)
	local first, last = pieces[1], pieces[#pieces]
	if closed and #pieces >= 2 and first.from <= lo + 1e-9 and last.to >= hi - 1e-9 and first.style == last.style then
		local poly2, lift2, map2 = table.clone(last.poly), table.clone(last.lift), table.clone(last.map)
		for k = if (first.poly[1] - poly2[#poly2]).Magnitude < 1e-6 then 2 else 1, #first.poly do
			table.insert(poly2, first.poly[k])
			table.insert(lift2, first.lift[k])
			table.insert(map2, first.map[k])
		end
		pieces[#pieces] = { poly = poly2, lift = lift2, style = last.style, map = map2, from = last.from, to = first.to + total }
		table.remove(pieces, 1)
	end
	return pieces
end

-- The headings of barriers in other models that a piece of a line (centerline distances from..to, see splitLine) runs
-- on into at the ends of gaps: a ramp's barrier carrying on from the road's (see rampOpenings), or a junction corner's
-- (and where that joint is, startAt / finishAt: see buildJoined). For emitBarrier.
local function gapJoins(gaps: any, from: number?, to: number?, closed: boolean, total: number): any
	local joins: any = nil
	local function near(s: number, x: number): boolean
		local d = s - x
		return math.abs(if closed and total > 0 then (d + total / 2) % total - total / 2 else d) < 1e-3
	end
	for _, g: any in gaps or {} do
		if g.joinLo and to and near(to, g[1]) then
			joins = joins or {}
			joins.finish, joins.finishAt = g.joinLo, g.joinLoAt
		end
		if g.joinHi and from and near(from, g[2]) then
			joins = joins or {}
			joins.start, joins.startAt = g.joinHi, g.joinHiAt
		end
	end
	return joins
end

-- A Solid, Dashed or Dotted line along poly (see offsetPath): Dashed with the dash settings, Dotted in short dashes 3
-- studs long and apart (where traffic crosses a bike lane, and lines guiding turns through an intersection; cross: beside
-- the dashes of those cross-sections, see emitDashed). top (optional): how far a solid line's top sits above the line
-- (default MARK_TOP).
local function emitLine(parent: any, src: any, poly: any, closed: boolean, width: number, style: string, lift: any, chordDip: any, top: number?, cross: { any }?): number
	if style == "Gap" then
		return 0
	elseif style == "Dashed" then
		return (emitDashed(parent, src, poly, closed, width, S.DashLength, S.GapLength, lift, chordDip))
	elseif style == "Dotted" then
		return (emitDashed(parent, src, poly, closed, width, 3, 3, lift, chordDip, nil, nil, cross))
	end
	return emitPolyline(parent, src, poly, closed, width, lift, top)
end

-- Emits a line from offsetPath whole, or in the pieces ranges cut it into (see splitLine); cross: as for emitLine.
local function emitLineRanges(parent: any, src: any, poly: any, lift: any, along: any, closed: boolean, total: number, width: number, style: string, ranges: any, chordDip: any, cross: { any }?): number
	local pieces = ranges and splitLine(poly, lift, along, closed, total, style, ranges)
	if not pieces then
		return emitLine(parent, src, poly, closed, width, style, lift, chordDip, nil, cross)
	end
	local made = 0
	for _, pc in pieces do
		local dip = chordDip and function(a, b, k1, k2)
			return chordDip(a, b, pc.map[k1], pc.map[k2])
		end
		made += emitLine(parent, src, pc.poly, false, width, pc.style, pc.lift, dip, nil, cross)
	end
	return made
end

-- Sweeps barrier bt along poly, a line from offsetPath riding the road surface: each strip once per straight run
-- (tiled every bt.length if it tiles), blocks reaching down by the lift where the road steps, and repeats (posts,
-- nested models) every spacing along it, standing upright. bt is laid out with +x facing away from the road;
-- mirror turns it around for the left side; it stands bt.inset (optional) in toward the road from where the line puts
-- it (a barrier's outer side a level step in from the edge it lines up with, so the two never lie in one plane). Runs
-- overlapping at a bend take levels a hair apart (bt.levelStep, default 0.005): up, and in toward the road unless
-- bt.fixed (a strip spanning both sides of its line, or lined up with others' sides, keeps them where they are); and
-- bt.overreach (optional) runs each one on past a joint, so its ends don't lie in those of another strip on its line.
-- joins (optional) = { start, finish }: the heading of a barrier in
-- another model that an open end runs on into (a ramp's, where it leaves the road), so that joint is mitred too, and
-- startAt / finishAt (optional): where that joint is, { p = a point on the plane that joint's mitre lies in (a junction
-- corner's curb point, see buildJoined), d = the way the other strip takes this one to run on from there }, the end
-- moved along its line onto that plane, cut back or carried on, so the two meet there however its line was cut (where
-- it turns round a ring's corners, say, or stops short of where the corner begins);
-- flushStart / flushFinish: that open end runs right to the end of the line, square (where the road carries on into
-- another road, end to end, whose own strip starts there); and followStart / followFinish: this road carries on from
-- that one there (see resolveLinks), so its runs nearer that end sit a fraction of a level step up and in, never in one
-- plane with the other road's strip where they overlap round a bend by the joint (that road keeps its own levels).
-- Its other open ends stop bt.pullBack short (a barrier's end doesn't lie in the end of what it stands on: lines stop
-- a level step short of a road's open end, emergency lanes 2, sidewalks 1 and barriers 3). levelBase
-- (optional): studs every run is raised and moved in toward the road by, so runs joining another strip built apart
-- (whose runs mostly alternate by 0.005 from 0) never lie in one plane with it where they overlap at the joint.
local function emitBarrier(parent: any, bt: any, poly: any, lift: any, closed: boolean, mirror: boolean, joins: any?, levelBase: number?): number
	-- (an open end whose joint lies at a known point: onto the plane of its mitre there, see joins)
	if joins and not closed and (joins.startAt or joins.finishAt) and #poly >= 2 then
		-- pts running away from joint `at` (p: a point on the plane its mitre lies in; d: the way the strip there takes it
		-- to run on from it, away from it), the other strip heading `way` into it: cut where they cross that plane, or
		-- carried back on along the first run to it (no further than 40 studs)
		local function meet(pts: { any }, lifts: { any }, at: any, way: any): ({ any }, { any })
			local w = Vector3.new(way.X, 0, way.Z)
			local d = Vector3.new(at.d.X, 0, at.d.Z)
			if w.Magnitude < 1e-6 or d.Magnitude < 1e-6 or (w.Unit + d.Unit).Magnitude < 1e-3 then
				return pts, lifts
			end
			local n = (w.Unit + d.Unit).Unit
			local function above(q: any): number
				return Vector3.new(q.X - at.p.X, 0, q.Z - at.p.Z):Dot(n)
			end
			for k = 1, #pts - 1 do
				local sa, sb = above(pts[k]), above(pts[k + 1])
				if sb > 0 then
					local v: any = pts[k + 1] - pts[k]
					local f = Vector3.new(v.X, 0, v.Z)
					local p: any, down: number = pts[k], lifts[k]
					if sa <= 0 then
						p, down = pts[k]:Lerp(pts[k + 1], sa / (sa - sb)), math.max(lifts[k], lifts[k + 1])
					elseif k == 1 and f:Dot(n) > 0.2 * f.Magnitude then
						p = pts[1] - v * (sa / f:Dot(n))
					end
					if (p - pts[1]).Magnitude > 40 then
						return pts, lifts
					end
					local out, outLifts = { p }, { down }
					for j = k + 1, #pts do
						table.insert(out, pts[j])
						table.insert(outLifts, lifts[j])
					end
					return out, outLifts
				end
			end
			return pts, lifts
		end
		if joins.startAt and joins.start then
			poly, lift = meet(poly, lift, joins.startAt, joins.start)
		end
		if joins.finishAt and joins.finish then
			local back, backLifts = {}, {}
			for k = #poly, 1, -1 do
				table.insert(back, poly[k])
				table.insert(backLifts, lift[k])
			end
			back, backLifts = meet(back, backLifts, joins.finishAt, -joins.finish)
			poly, lift = table.create(#back), table.create(#back)
			for k = #back, 1, -1 do
				table.insert(poly, back[k])
				table.insert(lift, backLifts[k])
			end
		end
	end
	-- The line without the points where it runs straight to within 0.05 (strip cuts, short connectors past a step),
	-- and how far each of its runs must reach down: the lift at its ends, or more where it now passes above a point
	-- it dropped.
	local line: { any }, downs: { number } = {}, {}
	do
		local tol, count = STRAIGHTEN, #poly
		local pts: any, lifts: any = poly, lift
		if closed then
			-- open the loop at its sharpest corner, which stays
			local start: number, best: number = 1, -math.huge
			for i = 1, count do
				local d1: any, d2: any = poly[i] - poly[(i - 2) % count + 1], poly[i % count + 1] - poly[i]
				if d1.Magnitude > 1e-6 and d2.Magnitude > 1e-6 and -d1.Unit:Dot(d2.Unit) > best then
					start, best = i, -d1.Unit:Dot(d2.Unit)
				end
			end
			pts, lifts = table.create(count + 1), table.create(count + 1)
			for k = 0, count do
				local i = (start - 1 + k) % count + 1
				pts[k + 1], lifts[k + 1] = poly[i], lift[i]
			end
		end
		local n = #pts
		line[1] = pts[1]
		-- (a run no longer than a part may be, with room for its ends to reach past bends)
		local longest: number = math.max(MAX_PART - 4 * bt.width, MAX_PART / 2)
		local i = 1
		while i < n do
			local j: number, down: number = i + 1, math.max(lifts[i], lifts[i + 1])
			while j < n do
				local a: any, ab: any = pts[i], pts[j + 1] - pts[i]
				local len2: number = ab:Dot(ab)
				local reach: number, fits: boolean = math.max(lifts[i], lifts[j + 1]), len2 > 1e-8 and len2 <= longest * longest
				for k = i + 1, j do
					local p: any = pts[k]
					local q: any = a + ab * math.clamp((p - a):Dot(ab) / math.max(len2, 1e-8), 0, 1)
					local off: any = p - q
					if math.abs(off.Y) > tol or off.X * off.X + off.Z * off.Z > tol * tol then
						fits = false
						break
					end
					reach = math.max(reach, lifts[k] + q.Y - p.Y)
				end
				if not fits then
					break
				end
				j += 1
				down = reach
			end
			table.insert(line, pts[j])
			table.insert(downs, down)
			i = j
		end
		if closed then
			table.remove(line) -- back where it started
		end
	end
	local m, made = #line, 0
	local sx = if mirror then -1 else 1
	local turn = if mirror then CFrame.Angles(0, math.pi, 0) else CFrame.identity
	local runs = if closed then m else m - 1
	local dirs: { any } = table.create(runs)
	for i = 1, runs do
		local v: any = line[i % m + 1] - line[i]
		dirs[i] = if v.Magnitude > 1e-4 then v.Unit else false
	end
	local function flatOf(d: any): any
		return Vector3.new(d.X, 0, d.Z)
	end
	-- the plan turn at the joint between runs heading d1 then d2: tan of half of it (capped, as eachRun) and which way
	-- it goes (1 = toward the runs' right, r), or nil if either has no heading
	local function turnAt(d1: any, d2: any): (number?, number)
		if not (d1 and d2) then
			return nil, 0
		end
		local f1: any, f2: any = flatOf(d1), flatOf(d2)
		if f1.Magnitude < 1e-4 or f2.Magnitude < 1e-4 then
			return nil, 0
		end
		f1, f2 = f1.Unit, f2.Unit
		local c: number = math.clamp(f1:Dot(f2), -1, 1)
		return math.min(math.tan(math.acos(c) / 2), 4), if f1:Cross(f2).Y < 0 then 1 else -1
	end
	-- How far a strip spanning la..lb across the run (along r) reaches past a joint turning by tan t toward `side`: to
	-- the corner of whichever of its edges lies further round the outside of the turn (behind the joint: negative,
	-- for a strip wholly on the inside, like a sidewalk there).
	local function miterOf(t: number, side: number, la: number, lb: number): number
		return math.max(-side * la, -side * lb) * t
	end
	-- How far run `here` reaches past its joint with run `there` (along its own slope), for a strip spanning heights
	-- yLo..yHi (along its up direction) above the line. A box's end faces lean back with its slope, so two runs meet
	-- exactly at one height only: elsewhere one end pokes past the outer corner of a turn (a hair: fine), or, where the
	-- slope changes by more than the turn hides, both fall short of it and open a hole. So they meet half way up,
	-- unless that would open a hole above (a crest: meet at the top) or below (a dip: at the bottom), give or take a
	-- hole too fine to see. atEnd: the joint is at the end of `here`.
	local function reach(here: any, there: any, e: number, yLo: number, yHi: number, atEnd: boolean): number
		local dA: any, dB: any = if atEnd then here else there, if atEnd then there else here
		local sA: number, sB: number = dA.Y, dB.Y
		local c: number = math.clamp(flatOf(dA).Unit:Dot(flatOf(dB).Unit), -1, 1)
		local above: number = math.max(if sA > 0 then sA * c - sB else 0, if sB < 0 then sA - sB * c else 0)
		local below: number = math.max(if sB > 0 then sB * c - sA else 0, if sA < 0 then sB - sA * c else 0)
		local y = (yLo + yHi) / 2
		if above > 1e-6 then
			y = math.max(y, yHi - JOINT_HOLE / above)
		elseif below > 1e-6 then
			y = math.min(y, yLo + JOINT_HOLE / below)
		end
		local flat: number = math.max(flatOf(here).Magnitude, 0.2)
		return (if atEnd then e + y * here.Y else e - y * here.Y) / flat
	end
	-- Heights a hair apart (in steps of 0.005) so overlapping runs never lie in one plane: alternating along the line
	-- (as levelOf), unless a bend tighter than the strips are wide (a curb return) has runs further apart overlap
	-- too, when a run takes the lowest level none of the runs it overlaps has.
	local levels: { number } = table.create(runs, 0)
	do
		local lo: number, hi: number, top: number = math.huge, -math.huge, 0
		for _, s: any in bt.strips do
			local la: number, lb: number = sx * (s.lo or bt.lo), sx * (s.hi or bt.hi)
			lo, hi = math.min(lo, la, lb), math.max(hi, la, lb)
			local h: number = if s.yAxis == 1 then s.size.X elseif s.yAxis == 2 then s.size.Y else s.size.Z
			top = math.max(top, math.abs(s.y) + h / 2)
		end
		-- each run's footprint (plan corners), out to the furthest its strips' ends reach
		local feet: { any } = table.create(runs, false)
		for i = 1, runs do
			local d: any = dirs[i]
			if d and flatOf(d).Magnitude > 1e-4 then
				local f: any = flatOf(d).Unit
				local r: any = Vector3.new(-f.Z, 0, f.X)
				local t0: number?, side0: number = turnAt(if i > 1 then dirs[i - 1] elseif closed then dirs[runs] else nil, d)
				local t1: number?, side1: number = turnAt(d, if i < runs then dirs[i + 1] elseif closed then dirs[1] else nil)
				local slack: number = math.abs(d.Y) * top
				local a: any = flatOf(line[i]) - f * ((if t0 then miterOf(t0, side0, lo, hi) else 0) + slack)
				local b: any = flatOf(line[i % m + 1]) + f * ((if t1 then miterOf(t1, side1, lo, hi) else 0) + slack)
				feet[i] = { a + r * lo, b + r * lo, b + r * hi, a + r * hi }
			end
		end
		-- whether two footprints overlap by more than a hair (no axis of either separates them)
		local function overlap(A: any, B: any): boolean
			for _, P in { A, B } do
				for k = 1, 2 do
					local e: any = P[k + 1] - P[k]
					if e.Magnitude > 1e-6 then
						local n: any = Vector3.new(-e.Z, 0, e.X).Unit
						local a0: number, a1: number, b0: number, b1: number = math.huge, -math.huge, math.huge, -math.huge
						for _, p in A do
							a0, a1 = math.min(a0, p:Dot(n)), math.max(a1, p:Dot(n))
						end
						for _, p in B do
							b0, b1 = math.min(b0, p:Dot(n)), math.max(b1, p:Dot(n))
						end
						if math.min(a1, b1) - math.max(a0, b0) < 0.01 then
							return false
						end
					end
				end
			end
			return true
		end
		local REACH = 8
		for i = 1, runs do
			local taken: { [number]: boolean } = {}
			local function consider(j: number, next: boolean)
				if next or (feet[i] and feet[j] and overlap(feet[i], feet[j])) then
					taken[levels[j]] = true
				end
			end
			-- the runs before it within reach, the one next to it always
			for j = math.max(1, i - REACH), i - 1 do
				consider(j, j == i - 1)
			end
			-- round a loop, the first ones within reach too (the first is next to the last)
			if closed then
				for j = 1, math.min(i - 1, i + REACH - runs) do
					consider(j, i == runs and j == 1)
				end
			end
			local want: number = i % 2
			local level: number = if not taken[want] then want elseif not taken[1 - want] then 1 - want else 2
			while taken[level] do
				level += 1
			end
			levels[i] = level
		end
	end
	-- (the runs nearer an end carrying on from another road: see joins)
	local shift: { [number]: boolean } = {}
	if joins and not closed and (joins.followStart or joins.followFinish) then
		local along, total = table.create(m, 0), 0
		for k = 2, m do
			total += (line[k] - line[k - 1]).Magnitude
			along[k] = total
		end
		for i = 1, runs do
			local mid = (along[i] + along[i + 1]) / 2
			shift[i] = (joins.followStart == true and (joins.followFinish == true or not joins.flushFinish or mid <= total / 2))
				or (joins.followFinish == true and (not joins.flushStart or mid >= total / 2))
		end
	end
	for i = 1, runs do
		local d: any = dirs[i]
		if d then
			-- the runs either side (at an open end, the barrier it joins in another model, if any)
			local before: any = if i > 1 then dirs[i - 1] elseif closed then dirs[runs] else joins and joins.start
			local after: any = if i < runs then dirs[i + 1] elseif closed then dirs[1] else joins and joins.finish
			local t0: number?, side0: number = turnAt(before, d)
			local t1: number?, side1: number = turnAt(d, after)
			local r: any, u: any = frameFor(d)
			local down: number = downs[i]
			-- overlapping runs sit a hair apart, up and in toward the road (bt.fixed: a hair wider each side instead), so
			-- neither their tops nor (where they meet at a vertical bend) their sides ever z-fight; the whole barrier also
			-- stands bt.inset in from its line
			-- (a run nearer an end carrying on from another road: a fraction of a step more, at least 0.0025 studs, enough not
			-- to flicker: off every level of that road's strips, and of a platform's edge strips, half a step off its own)
			local step: number = bt.levelStep or 0.005
			local level = levels[i] * step + (if shift[i] then math.max(0.3 * step, 0.0025) else 0) + (levelBase or 0)
			local inward: number = (if bt.fixed then 0 else level) + (bt.inset or 0)
			local grow: number = if bt.fixed then levels[i] * (bt.levelStep or 0.005) / 2 else 0
			-- an open end (no join) stops short of the end of what it stands on
			local pull: number = bt.pullBack or 0
			for _, s: any in bt.strips do
				-- the strip's span across the run, toward r
				local la: number = sx * ((s.lo or bt.lo) - inward - grow)
				local lb: number = sx * ((s.hi or bt.hi) - inward + grow)
				local e0: number? = if t0 then miterOf(t0, side0, la, lb) else nil
				local e1: number? = if t1 then miterOf(t1, side1, la, lb) else nil
				local extra: number = if s.thicken then down else 0
				local h: number = if s.yAxis == 1 then s.size.X elseif s.yAxis == 2 then s.size.Y else s.size.Z
				-- both runs at a joint must aim at the same height: the strip's span above the line (not its reach down),
				-- or all of it for a strip lying wholly under the road (a platform: its bottom must close at a dip too)
				local yHi: number = s.y + h / 2
				local yLo: number = if s.whole then s.y - h / 2 else math.min(math.max(s.y - h / 2, 0), yHi)
				-- (bt.overreach: further on at a joint, hidden in the next run, so its end doesn't lie in another strip's
				-- along the same line)
				local over: number = bt.overreach or 0
				local a: any = line[i] - d * (if e0 then reach(d, before, e0, yLo, yHi, false) + over else 0)
				local b: any = line[i % m + 1] + d * (if e1 then reach(d, after, e1, yLo, yHi, true) + over else 0)
				if before == nil and not (i == 1 and joins and joins.flushStart) then
					a += d * pull
				end
				if after == nil and not (i == runs and joins and joins.flushFinish) then
					b -= d * pull
				end
				local len: number = math.max((b - a):Dot(d), 0.05)
				local pieces: number = if s.tile then math.max(1, math.round(len / bt.length)) else 1
				local pieceLen: number = len / pieces
				local side: any = r * (sx * (s.x - inward)) + u * (s.y + level - extra / 2)
				local function sized(l: number)
					s.base.Size = withLength(if extra > 0 then withLength(s.size, s.yAxis, h + extra) else s.size, s.axis, l)
					if grow > 0 then
						-- (a fixed template's strips lie across x)
						s.base.Size += Vector3.new(2 * grow, 0, 0)
					end
				end
				if s.groove or s.shrink then
					-- (a groove between its tiles: a sidewalk's joints; or a hair short of each end of the run, so its end faces
					-- never lie in another strip's)
					for k = 0, pieces - 1 do
						local c0 = if k > 0 then (s.groove or 0) / 2 else s.shrink or 0
						local c1 = if k < pieces - 1 then (s.groove or 0) / 2 else s.shrink or 0
						local l = math.max(pieceLen - c0 - c1, 0.05)
						sized(l)
						local c: any = s.base:Clone()
						c.CFrame = CFrame.fromMatrix(a + d * (pieceLen * k + c0 + l / 2) + side, r, u, -d) * turn * s.rot
						c.Parent = parent
					end
				else
					sized(pieceLen)
					for k = 0, pieces - 1 do
						local c: any = s.base:Clone()
						c.CFrame = CFrame.fromMatrix(a + d * (pieceLen * (k + 0.5)) + side, r, u, -d) * turn * s.rot
						c.Parent = parent
					end
				end
				made += pieces
			end
		end
	end
	if #bt.repeats == 0 then
		return made
	end

	local pts: { any } = table.clone(poly)
	if closed then
		table.insert(pts, poly[1])
	end
	local n = #pts
	local csum: { number } = table.create(n, 0)
	for i = 2, n do
		csum[i] = csum[i - 1] + (pts[i] - pts[i - 1]).Magnitude
	end
	local total = csum[n]
	-- plan heading of the run at index i (or the nearest run that has one)
	local function heading(i: number): any
		for j = 0, n do
			for _, k in { i - j, i + j } do
				if k >= 1 and k < n then
					local f = Vector3.new(pts[k + 1].X - pts[k].X, 0, pts[k + 1].Z - pts[k].Z)
					if f.Magnitude > 1e-4 then
						return f.Unit
					end
				end
			end
		end
		return -Vector3.zAxis
	end
	for _, rp: any in bt.repeats do
		-- stretch the spacing slightly so a whole number of repeats fits
		local count: number = math.max(1, math.round(total / rp.spacing))
		local scale: number = total / (count * rp.spacing)
		local i = 1
		for k = 0, count - 1 do
			local s = (rp.phase + k * rp.spacing) * scale
			if closed or (s - rp.back >= -0.01 and s + rp.front <= total + 0.01) then
				while i < n - 1 and csum[i + 1] < s do
					i += 1
				end
				local span: number = csum[i + 1] - csum[i]
				local p: any = pts[i]:Lerp(pts[i + 1], if span > 1e-9 then (s - csum[i]) / span else 0)
				local f: any = heading(i)
				-- a post reaches down by the step its run stands over, like a block
				local extra: number = if rp.thicken then math.max(lift[i] or 0, lift[i % #poly + 1] or 0) else 0
				local cf: any = CFrame.fromMatrix(p, f:Cross(Vector3.yAxis), Vector3.yAxis, -f)
					* CFrame.new(sx * (rp.x - (bt.inset or 0)), rp.y - extra / 2, 0)
					* turn
					* rp.rot
				local c: any = rp.base:Clone()
				if rp.isModel then
					c:PivotTo(cf)
				else
					if extra > 0 then
						c.Size += Vector3.new(0, extra, 0)
					end
					c.CFrame = cf
				end
				c.Parent = parent
				made += rp.partCount
			end
		end
	end
	return made
end

--------------------------------------------------------------------------------
-- Path
--------------------------------------------------------------------------------

-- Waypoints raised by the Height Offset, without repeats.
local function liftedPoints(rawPoints)
	local lift = Vector3.new(0, S.HeightOffset, 0)
	local pts = {}
	for _, p in rawPoints do
		p += lift
		if #pts == 0 or (p - pts[#pts]).Magnitude > 0.05 then
			table.insert(pts, p)
		end
	end
	return pts
end

-- Centerline polyline -> per-segment frames and the signed turn at each vertex (left > 0). reach = the most a
-- piece may be extended past each end at a bend; long pieces are split to stay under MAX_PART. filletRadius
-- (templates) rounds corners over 90 degrees.
local function pathData(path, closed, reach, filletRadius): any
	if closed and #path < 3 then
		closed = false
	end
	if filletRadius then
		path = filletSharp(path, closed, math.rad(90), filletRadius)
	end
	path = splitLong(path, closed, reach or 0)

	local n = #path
	local segCount = if closed then n else n - 1
	local segs = table.create(segCount)
	for i = 1, segCount do
		local a, b = path[i], path[i % n + 1]
		local d = (b - a).Unit
		local r, u = frameFor(d)
		-- flat = horizontal share of the length; bend extensions are horizontal, so they get divided by it
		local flat = math.max(math.sqrt(d.X * d.X + d.Z * d.Z), 0.2)
		segs[i] = { a = a, b = b, d = d, r = r, u = u, len = (b - a).Magnitude, flat = flat, e0 = 0, e1 = 0 }
	end

	local turn = table.create(n, 0)
	local function turnAt(v, s1, s2)
		local f1 = Vector3.new(s1.d.X, 0, s1.d.Z)
		local f2 = Vector3.new(s2.d.X, 0, s2.d.Z)
		if f1.Magnitude > 1e-3 and f2.Magnitude > 1e-3 then
			f1, f2 = f1.Unit, f2.Unit
			local theta = math.acos(math.clamp(f1:Dot(f2), -1, 1))
			turn[v] = if f1:Cross(f2).Y > 0 then theta else -theta
		end
	end
	for v = 2, segCount do
		turnAt(v, segs[v - 1], segs[v])
	end
	if closed then
		turnAt(1, segs[segCount], segs[1])
	end
	return { path = path, closed = closed, segs = segs, turn = turn }
end

-- Waypoints -> simplified centerline (see pathData). halfWidth bounds the edge step on climbing curves (unless
-- Smooth Slopes fills them with wedges, which needs no extra pieces). lead (optional, an open road joined end to end
-- with others, see resolveLinks): lead.start / lead.finish = the way it runs at its first / last point (unit, along
-- it): the curve leaves (arrives) that way, its first (last) piece running exactly that way; lead.beyond.start /
-- .finish = the next waypoint (lifted) of the road carrying on from that end: the heights run on into it as if the
-- two were one road; lead.rise.start / .finish = studs the path is raised by at that end (to meet the other road's
-- surface there), easing off to the other end; lead.straight.start / .finish = studs its first (last) piece runs
-- straight at least (where it widens to meet a wider road: see buildGenerated).
local function computePath(rawPoints: any, reach: number, halfWidth: number, filletRadius: number?, lead: any?): any
	-- how far the road reaches out from its centerline (its sidewalks too): a bend tighter than that folds it over
	local outer = halfWidth
		+ math.max(if S.LeftSidewalk then S.SidewalkWidth else 0, if S.RightSidewalk then S.SidewalkWidth else 0)
	-- The fitted open path with ends carrying on from other roads: its first (last) piece runs exactly the way such an
	-- end must, so the two roads meet straight on. Where the fitted path doesn't already, the end is laid again: a
	-- straight piece that way out to a point on it, then on to one of the next few vertices (those between go), as
	-- keeps the road from folding, turning least, closest to the curve, its bends level and with the fewest pieces.
	local function leadIn(path: { any }, ends: any): { any }
		local function flat(v: any): any
			return Vector3.new(v.X, 0, v.Z)
		end
		-- the turn in plan from way a to way b (left > 0)
		local function turnOf(a: any, b: any): number
			a, b = flat(a), flat(b)
			if a.Magnitude < 1e-6 or b.Magnitude < 1e-6 then
				return 0
			end
			a, b = a.Unit, b.Unit
			local theta = math.acos(math.clamp(a:Dot(b), -1, 1))
			return if a:Cross(b).Y > 0 then theta else -theta
		end
		-- distance in plan from p to the segment a-b
		local function off(p: any, a: any, b: any): number
			p, a, b = flat(p), flat(a), flat(b)
			local ab = b - a
			local t = math.clamp((p - a):Dot(ab) / math.max(ab:Dot(ab), 1e-9), 0, 1)
			return (a + ab * t - p).Magnitude
		end
		-- how far a bend's inside edge is cut back along each piece beside it, on side (1 = left): 0 on its outside
		local function cut(turn: number, side: number): number
			return if turn * side > 0 then outer * math.tan(math.min(math.abs(turn), 3) / 2) else 0
		end
		-- list[1] = the joint, d = the way the road must leave it; the last `keep` vertices before the end stay; least
		-- (optional) = studs the straight piece runs at least (an end widening to meet a wider road, see resolveLinks)
		local function fix(list: { any }, d: any, keep: number, least: number?): { any }
			local m = #list
			local p0 = list[1]
			local first = list[2] - p0
			local plan = flat(d)
			if plan.Magnitude < 1e-6 or (first.Magnitude > 1e-3 and first.Unit:Dot(d.Unit) >= 1 - 1e-9
				and flat(first).Magnitude >= (least or 0) - 1e-3)
			then
				return list
			end
			local way = plan.Unit
			local tol = math.max(S.CurveTolerance, 0.05)
			local bestCost, bestK, bestQ = math.huge, nil, nil
			local kMax = math.min(m - keep, 6)
			if least then
				-- (on to a few vertices past where it may turn)
				local k = 2
				while k < m - keep and flat(list[k] - p0):Dot(way) < least do
					k += 1
				end
				kMax = math.max(kMax, math.min(k + 3, m - keep))
			end
			for k = 2, kMax do
				local target = list[k]
				local ahead = flat(target - p0):Dot(way)
				-- where the new point may go along the straight piece: short of the target where that lies ahead (pieces of 2
				-- studs at least, where there's room: shorter ones leave too little for what runs along), or on past it to
				-- where the road has room to turn back to it
				local taus = {}
				if ahead > 0.6 then
					local margin = math.min(2, 0.3 * ahead)
					for step = 0, 24 do
						local tau = margin + (ahead - 2 * margin) * step / 24
						if tau >= (least or 0) then
							table.insert(taus, tau)
						end
					end
				end
				local from = math.max(ahead, 1, least or 0)
				for step = 0, 12 do
					table.insert(taus, from + (2 * outer + 2) * step / 12)
				end
				do
					local nextWay = if k < m then list[k + 1] - target else nil
					local nextLen = if k < m then flat(list[k + 1] - target).Magnitude else math.huge
					local nextTurn = if k + 1 < m then turnOf(list[k + 1] - target, list[k + 2] - list[k + 1]) else 0
					for _, tau in taus do
						local q = p0 + d * (tau / plan.Magnitude)
						local leg = target - q
						local legLen = flat(leg).Magnitude
						local gamma = turnOf(way, leg)
						local delta = if nextWay then turnOf(leg, nextWay) else 0
						local fold = 0
						for _, side in { 1, -1 } do
							fold = math.max(fold, cut(gamma, side) / tau,
								(cut(gamma, side) + cut(delta, side)) / math.max(legLen, 1e-6),
								if nextWay then (cut(delta, side) + cut(nextTurn, side)) / math.max(nextLen, 1e-6) else 0)
						end
						-- (the grade changing at the new point)
						local crease = math.abs(math.atan2(d.Y, plan.Magnitude) - math.atan2(leg.Y, math.max(legLen, 1e-6)))
						-- how far it strays from the fitted curve: the new point, and the vertices left out
						local dev = math.huge
						for j = 1, k - 1 do
							dev = math.min(dev, off(q, list[j], list[j + 1]))
						end
						for j = 2, k - 1 do
							dev = math.max(dev, math.min(off(list[j], p0, q), off(list[j], q, target)))
						end
						-- bends too sharp for their pieces to be laid level (a hair step there, see roadSurface)
						local steps = 0
						if halfWidth * math.tan(math.min(math.abs(gamma), 2.8) / 2) > 0.45 * math.min(tau, legLen) then
							steps += 1
						end
						if nextWay and halfWidth * math.tan(math.min(math.abs(delta), 2.8) / 2) > 0.45 * math.min(legLen, nextLen) then
							steps += 1
						end
						local cost = 1000 * math.max(fold - 0.95, 0)
							+ math.deg(math.max(math.abs(gamma), math.abs(delta), crease))
							+ 4 * math.max(dev - tol, 0) + 3 * steps + 2 * (3 - k)
						if cost < bestCost then
							bestCost, bestK, bestQ = cost, k, q
						end
					end
				end
			end
			if not bestK then
				-- (nothing to make for: a straight piece first all the same, as long as the corner at its end needs)
				local tau = 1
				for _ = 1, 4 do
					local turn = math.abs(turnOf(way, list[2] - (p0 + d * (tau / plan.Magnitude))))
					tau = math.max(outer * math.tan(math.min(turn, 2.8) / 2) + 0.5, 1)
				end
				tau = math.max(tau, least or 0)
				bestK, bestQ = 2, p0 + d * (tau / plan.Magnitude)
			end
			local out = { p0, bestQ }
			table.move(list, bestK, m, 3, out)
			return out
		end
		local out = path
		local least = ends.least or {}
		if ends.start then
			out = fix(out, ends.start, 0, least.start)
		end
		if ends.finish then
			local last = out[#out] - out[#out - 1]
			if ends.start and #out == 2 and not (last.Magnitude > 1e-3 and last.Unit:Dot(ends.finish.Unit) >= 1 - 1e-9) then
				-- (one straight piece, already the start's way: split, so the finish's straight piece leaves it be)
				out = { out[1], (out[1] + out[2]) / 2, out[2] }
			end
			local rev = {}
			for i = #out, 1, -1 do
				table.insert(rev, out[i])
			end
			-- (the start's straight piece stays)
			rev = fix(rev, -ends.finish, if ends.start then 1 else 0, least.finish)
			out = {}
			for i = #rev, 1, -1 do
				table.insert(out, rev[i])
			end
		end
		return out
	end

	local pts = liftedPoints(rawPoints)
	local closed = S.Closed
	if #pts > 3 and (pts[1] - pts[#pts]).Magnitude <= 0.05 then
		table.remove(pts)
		closed = true
	end
	if #pts < 2 then
		error("Need at least 2 distinct points.", 0)
	end
	closed = closed and #pts >= 3
	if closed then
		lead = nil
	end
	local leads = lead ~= nil and (lead.start ~= nil or lead.finish ~= nil)

	local stepHalfWidth = if smoothSlopes() then nil else halfWidth
	local bend, simple = fitOptions(halfWidth)
	local path = if S.Smooth and (#pts >= 3 or lead)
		then fitPath(
			sampleSpline(pts, closed, if lead
				then { start = lead.start, finish = lead.finish, radius = outer, beyond = lead.beyond }
				else nil),
			closed, S.CurveTolerance, true, stepHalfWidth, S.SlopeTolerance, bend, simple
		)
		else fitPath(pts, closed, 0.01, false)
	if leads then
		-- (exactly on the waypoints it carries on from)
		path[1], path[#path] = pts[1], pts[#pts]
		-- an end widening to meet a wider road runs straight as far as it widens (see resolveLinks), but no more than most
		-- of the way to the next waypoint
		local least = {}
		for e, len in lead.straight or {} do
			local a, b = if e == "start" then pts[1] else pts[#pts], if e == "start" then pts[2] else pts[#pts - 1]
			if lead[e] and b then
				least[e] = math.min(len, 0.6 * Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude)
			end
		end
		path = leadIn(path, { start = lead.start, finish = lead.finish, least = least })
	end
	if lead and lead.rise and #path >= 2 then
		local along, total = { 0 }, 0
		for i = 2, #path do
			local v = path[i] - path[i - 1]
			total += math.sqrt(v.X * v.X + v.Z * v.Z)
			along[i] = total
		end
		local rs, rf = lead.rise.start or 0, lead.rise.finish or 0
		for i = 1, #path do
			local f = along[i] / math.max(total, 1e-3)
			path[i] += Vector3.new(0, rs * (1 - f) + rf * f, 0)
		end
	end
	local pd = pathData(path, closed, reach, filletRadius)
	if lead and not closed then
		-- (which ends meet another road's, carrying on from it or carried on from: see roadSurface)
		local beyond = lead.beyond or {}
		pd.joined = { start = lead.start ~= nil or beyond.start ~= nil, finish = lead.finish ~= nil or beyond.finish ~= nil }
	end
	return pd
end

--------------------------------------------------------------------------------
-- Generated road
--------------------------------------------------------------------------------

-- Whether the road has a sidewalk on `side` (1 = right, -1 = left): outside its Width, on a curb.
local function sidewalkOn(side: number): boolean
	return if side > 0 then S.RightSidewalk else S.LeftSidewalk
end

-- Lane layout across the road, as offsets from the centerline (+ = right): edge lines at -innerL and innerR, lanes
-- laneW wide between them and centred on `center`; on a two-way road with a median barrier each direction's lanes
-- start `median` from the centre, where its inner line runs. bw = width of the barriers in use (nil = none). On
-- each side, outward from the edge line: the bike lane (if any), the emergency lane (if any, its width clear of the
-- barrier), then the edge barrier at the road edge (with a little room when there's no emergency lane), unless a
-- sidewalk carries it outside the road; or (Bike Lane Position: Next To Sidewalk, with an emergency lane there) the
-- emergency lane, a line of the bike lane's own, then the bike lane at the road edge (by the barrier, where one stands in
-- the road). spans[side] = { out (the bike lane past the emergency lane), bike = { inner, outer }, shoulder = { inner,
-- outer }, line = the bike lane's own line's middle (past an emergency lane) }, unsigned (see shoulderSpan). Texture
-- markings need both sides alike, so they take the wider one.
local function laneLayout(bw: number?): any
	local lw = S.LineWidth
	local function bikeOn(side: number): boolean
		return if side > 0 then S.RightBikeLane else S.LeftBikeLane
	end
	local function outside(side: number): boolean
		return S.BikeLanePosition == "Next To Sidewalk" and bikeOn(side)
			and (if side > 0 then S.RightShoulder else S.LeftShoulder)
	end
	local function barrierIn(side: number): boolean
		return bw ~= nil and (if side > 0 then S.RightBarrier else S.LeftBarrier) and not sidewalkOn(side)
	end
	local function inset(side)
		local barrier = barrierIn(side)
		local shoulder = if side > 0 then S.RightShoulder else S.LeftShoulder
		local room = if shoulder
			then (if barrier then bw else 0) + S.ShoulderWidth
			elseif barrier then bw + 0.25
			else 0
		if bikeOn(side) then
			room += math.max(S.BikeLaneWidth, 0.5) + (if outside(side) then lw else 0)
		end
		return math.max(S.EdgeInset, lw / 2, if room > 0 then room + lw / 2 else 0)
	end
	local insetL, insetR = inset(-1), inset(1)
	if S.MarkingStyle == "Texture" then
		insetL = math.max(insetL, insetR)
		insetR = insetL
	end
	local innerL, innerR = math.max(S.Width / 2 - insetL, lw), math.max(S.Width / 2 - insetR, lw)
	local spans = {}
	for _, side in { 1, -1 } do
		local out = outside(side)
		local bikeW = if bikeOn(side) then math.max(S.BikeLaneWidth, 0.5) else 0
		-- (just outside the edge line: one beside a bike lane always drawn, as the bike lane's line)
		local inner = (if side > 0 then innerR else innerL) + (if S.EdgeLines or (bikeW > 0 and not out) then lw / 2 else 0)
		local edge = S.Width / 2 - 2 * LEVEL_STEP
		local sp: any = { out = out }
		if out then
			-- (by the edge a hair further in than an emergency lane's, a quarter level step: where it slants out with the
			-- road widening to meet another, its outer side, squarer to its slant than to the road, moves out by about as
			-- much as that lane's inset at the usual tapers; this keeps it off the road's own edge there)
			local hi = math.min(if barrierIn(side) then S.Width / 2 - (bw :: number) else edge - LEVEL_STEP / 4, edge)
			local lo = math.max(hi - bikeW, inner + lw)
			if hi - lo >= 0.05 then
				sp.bike, sp.line = { lo, hi }, lo - lw / 2
				if lo - lw - inner >= 0.05 then
					sp.shoulder = { inner, lo - lw }
				end
			end
		else
			local hi = math.min(inner + bikeW, edge)
			if bikeW > 0 and hi - inner >= 0.05 then
				sp.bike = { inner, hi }
			end
			if (if side > 0 then S.RightShoulder else S.LeftShoulder) and edge - (inner + bikeW) >= 0.05 then
				sp.shoulder = { inner + bikeW, edge }
			end
		end
		spans[side] = sp
	end
	local half = (innerL + innerR) / 2
	-- the median (half its width, between its lines' middles), no narrower than its kind needs: lines clear of each other,
	-- an island at least a stud wide, a turn lane's two lines each side clear, a barrier clear of the lines
	local median = 0
	local kind = if S.TwoWay then S.MedianType else "None"
	local barrier = bw ~= nil and S.TwoWay and S.MedianBarrier and kind ~= "Turn Lane"
	if kind ~= "None" or barrier then
		local least = lw
		if kind == "Raised" or kind == "Grass" then
			least = lw / 2 + 0.75
		elseif kind == "Turn Lane" then
			least = 2.75 * lw
		end
		if barrier then
			least = math.max(least, bw / 2 + lw / 2 + 0.25 + (if kind == "Raised" or kind == "Grass" then 0.25 else 0))
		end
		median = math.max(math.min(math.max(S.MedianWidth / 2, least), half - lw), 0)
	end
	local lanes = if S.TwoWay then S.LanesPerDirection * 2 else S.LanesPerDirection
	local laneW = if median > 0 then (half - median) / S.LanesPerDirection else 2 * half / lanes
	return {
		innerL = innerL,
		innerR = innerR,
		center = (innerR - innerL) / 2,
		median = median,
		laneW = laneW,
		lanes = lanes,
		spans = spans,
	}
end

-- The edge line's offset on `side` (1 = right, -1 = left), unsigned.
local function edgeLineAt(layout: any, side: number): number
	return if side > 0 then layout.innerR else layout.innerL
end

-- Lines as { offset, style, isCenterColor, edgeSide }, edgeSide = 1 / -1 for the right / left edge line; a bike lane's
-- own line past an emergency lane (see laneLayout) has bike = its side and no edgeSide. Layouts are mirror-symmetric
-- across the lanes' centre. bw as for laneLayout.
local function markingLines(bw: number?): (any, any)
	local lw = S.LineWidth
	local layout = laneLayout(bw)
	local laneW, lanes, c = layout.laneW, layout.lanes, layout.center
	local lines = {}
	-- (a side with a bike lane beside it always has its edge line: the bike lane's, white)
	local spans = layout.spans
	if S.EdgeLines or (S.RightBikeLane and not spans[1].out) then
		table.insert(lines, { layout.innerR, "Solid", false, 1 })
	end
	if S.EdgeLines or (S.LeftBikeLane and not spans[-1].out) then
		-- (a one-way road's left edge line in the Center Color, if so set)
		table.insert(lines, {
			-layout.innerL, "Solid", not S.TwoWay and S.OneWayLeftEdge == "Center Color" and not (S.LeftBikeLane and not spans[-1].out),
			-1,
		})
	end
	for _, side in { 1, -1 } do
		if spans[side].line then
			table.insert(lines, { side * spans[side].line, "Solid", false, bike = side })
		end
	end
	if layout.median > 0 then
		if S.MedianType == "Turn Lane" then
			-- a two-way left-turn lane: each side a solid line, and inside it a dashed one
			for _, side in { 1, -1 } do
				table.insert(lines, { c + side * layout.median, "Solid", true })
				table.insert(lines, { c + side * (layout.median - lw * 1.75), "Dashed", true })
			end
		elseif S.CenterLine ~= "None" then
			table.insert(lines, { c + layout.median, "Solid", true })
			table.insert(lines, { c - layout.median, "Solid", true })
		end
		if S.LaneLines ~= "None" then
			for k = 1, S.LanesPerDirection - 1 do
				local off = layout.median + k * laneW
				table.insert(lines, { c + off, S.LaneLines, false })
				table.insert(lines, { c - off, S.LaneLines, false })
			end
		end
		return lines, layout
	end
	for k = 1, lanes - 1 do
		local off = -layout.innerL + k * laneW
		if S.TwoWay and k * 2 == lanes then
			if S.CenterLine == "Double" then
				table.insert(lines, { off - lw * 0.875, "Solid", true })
				table.insert(lines, { off + lw * 0.875, "Solid", true })
			elseif S.CenterLine ~= "None" then
				table.insert(lines, { off, S.CenterLine, true })
			end
		elseif S.LaneLines ~= "None" then
			table.insert(lines, { off, S.LaneLines, false })
		end
	end
	return lines, layout
end

-- The emergency lane on `side` (1 = right, -1 = left) as unsigned offsets of its inner edge (just outside the edge
-- line, or past the bike lane there) and outer edge (two level steps in from the road edge, so its side doesn't lie in
-- the road's or a barrier's; an edge barrier stands on its outer part; or, the bike lane past it, its own line), or nil
-- if that side has none; bike: the bike lane's instead, Bike Lane Width out from just outside the edge line (or in from
-- the road edge, past the emergency lane). See laneLayout's spans.
local function shoulderSpan(layout: any, side: number, bike: boolean?): (number?, number?)
	local sp = layout.spans and layout.spans[side]
	local span = sp and (if bike then sp.bike else sp.shoulder)
	if not span then
		return nil
	end
	return span[1], span[2]
end

-- How far two straight pieces T thick meeting at a dip (s2 climbing more steeply than s1, straight on in plan) run on
-- past their joint, each along its own slope, so their undersides meet there: with their ends square to their slopes
-- they would part below the joint, opening a notch right through the road (their tops cross inside each other).
local function dipReach(s1: any, s2: any, T: number): number
	if s2.d.Y <= s1.d.Y + 1e-6 then
		return 0
	end
	return T * math.tan(math.acos(math.clamp(s1.d:Dot(s2.d), -1, 1)) / 2)
end

-- Mitered joins: extending both pieces by halfW*tan(turn/2) makes their outer corners meet exactly (sets each
-- segment's e0/e1); a dip straight on in plan gets its dipReach instead. Turns sharper than the Miter Limit are
-- returned in roundAt (vertex -> signed turn) and, with Fill Sharp Corners on, get a corner cylinder.
local function miterJoins(pd: any, halfW: number): (any, any)
	local path, segs = pd.path, pd.segs
	local segCount = #segs
	local roundAt, corners = {}, {}
	local miterLimit = math.rad(S.MiterLimit)
	for v, phi in pd.turn do
		local theta = math.abs(phi)
		if theta >= 1e-3 then
			local s1, s2 = segs[if v > 1 then v - 1 else segCount], segs[v]
			if theta <= miterLimit then
				local e = halfW * math.tan(theta / 2)
				s1.e1, s2.e0 = e / s1.flat, e / s2.flat
			else
				roundAt[v] = phi
				if S.CornerFill then
					table.insert(corners, { pos = path[v], u = (s1.u + s2.u).Unit, r = s1.r, s1 = s1, s2 = s2, v = v })
				end
			end
		elseif (v > 1 or pd.closed) and v <= segCount then
			local s1, s2 = segs[if v > 1 then v - 1 else segCount], segs[v]
			local e = dipReach(s1, s2, S.Thickness)
			s1.e1, s2.e0 = e, e
		end
	end
	return roundAt, corners
end

-- Lays out a Generated road's surface. Where the road turns while it climbs, flat pieces would meet with a step
-- (see jointStep); with Smooth Slopes, the pieces on either side of such a joint are laid as triangles (wedges)
-- between cross-sections along the bisector of each turn, level across, so the surface runs on without a step,
-- in strips across the road where it twists enough for the triangles' shading to show (see Max Bend). Other pieces
-- stay boxes, mitered into each other; where one meets a triangulated piece it is cut back to the inside of the
-- bend, and a wedge in its own plane fills out to the bisector. Boxes whose ends overlap on the flat (mitered
-- joints, sharp corners) alternate height by LEVEL_STEP (upward, or downward with levelSign -1) so they don't
-- flicker, a third or fourth height where a tight curve has one overlap a box before the last too; at an end joined to
-- another road's, downward from that end (see pd.joined). On an incline they do so only where their surfaces lie within
-- a Level Step of each other (further apart they cross at a slant), and no other pieces overlap. bias = studs every
-- piece is raised by.
-- Sets on each segment: raise (studs its top sits above its chord), level (its height in LEVEL_STEPs, a box's), and
-- either tri (triangles to emit, 3 points each) with faces (for height checks), folds (the plan diagonal each strip's
-- two triangles share) and quad (its
-- corners without raise: left and right at its start, right and left at its end), or fillers (right triangles to
-- emit, right angle first) with extraFaces. follow (optional, path vertex -> function(plan point) -> height): joints
-- whose cross-section lies on another surface instead (a ramp where it still overlaps the road it joins); the
-- pieces meeting there are laid as triangles. clip (optional, path vertex -> function(left, right) -> left, right):
-- joints whose cross-section is trimmed (a ramp's side still over the road it joins stops at that road's edge); the
-- pieces meeting there are laid as triangles too (or, too short for that, sit a level under).
-- Returns roundAt and the corner cylinders as miterJoins.
local function roadSurface(pd: any, halfW: number, bias: number?, levelSign: number?, follow: any?, clip: any?): (any, any)
	bias, levelSign = bias or 0, levelSign or 1
	local path: any, segs: any, closed: boolean, turn: any = pd.path, pd.segs, pd.closed, pd.turn
	local n: number, segCount: number = #path, #segs
	for _, sg in segs do
		sg.e0, sg.e1 = 0, 0
		sg.tri, sg.faces, sg.folds, sg.quad, sg.fillers, sg.extraFaces, sg.fans = nil, nil, nil, nil, nil, nil, nil
	end
	local roundAt: any, corners: any = miterJoins(pd, halfW)
	-- the pieces meeting at vertex v (before, after), or nil at the ends of an open road
	local function joint(v: number): (number?, number?)
		local before = if v > 1 then v - 1 elseif closed then segCount else nil
		if before and v <= segCount then
			return before, v
		end
		return nil, nil
	end
	local function turns(v)
		return math.abs(turn[v] or 0) >= 1e-3
	end

	local tri = table.create(segCount, false)
	-- whether a joint's cross-section lying on another surface (lie) would lie just where a level one does, needing no
	-- triangles (a junction or ramp on the flat)
	local function liesLevel(v: number, lie: any): boolean
		local a, b = joint(v)
		if not a then
			return false
		end
		local p = path[v]
		local m = segs[a].r + segs[b].r
		m = Vector3.new(m.X, 0, m.Z)
		m = if m.Magnitude > 1e-6 then m.Unit else segs[b].r
		local reach = halfW / math.max(m:Dot(segs[b].r), 0.25)
		for _, q in { p - m * reach, p, p + m * reach } do
			if math.abs(lie(q) - p.Y) > 1e-4 then
				return false
			end
		end
		return true
	end
	if smoothSlopes() then
		for v = 1, n do
			local a, b = joint(v)
			if a and not roundAt[v] and turns(v) and jointStep(segs[a].d, segs[b].d, halfW) > SMOOTH_STEP then
				tri[a], tri[b] = true, true
			end
		end
		for v, lie in follow or {} do
			local a, b = joint(v)
			if a and not liesLevel(v, lie) then
				tri[a], tri[b] = true, true
			end
		end
	end
	-- an open road's end cut along another road's edge and lying on its surface (an intersection): pd.ends[v] =
	-- { along = plan direction of that edge, follow = function(plan point) -> height }; the end piece is triangles,
	-- unless that surface lies just where the piece's own plane runs (a level junction: then it stays a box, see below)
	local ends: any = if closed then {} else pd.ends or {}
	local squareEnds = {}
	for v, cut in ends do
		local i = if v == 1 then 1 else segCount
		local sg, p = segs[i], path[v]
		local m = if cut.along:Dot(sg.r) < 0 then -cut.along else cut.along
		local reach = halfW / math.max(m:Dot(sg.r), 0.25)
		local onPlane = cut.follow ~= nil
		for _, q in { p - m * reach, p, p + m * reach } do
			onPlane = onPlane and math.abs(cut.follow(q) - heightOn(sg.a, sg.u, q)) <= 1e-4
		end
		if onPlane then
			squareEnds[v] = true
		else
			tri[i] = true
		end
	end
	local clips: any = clip or {}
	local clipped = table.create(segCount, false)
	for v in clips do
		local a, b = joint(v)
		for _, i in (if a then { a, b } elseif v == 1 then { 1 } else { segCount }) do
			tri[i], clipped[i] = true, true
		end
	end

	-- The cross-section of piece i at vertex v (one of its ends) as plan points left and right of the centerline:
	-- square to the piece at the road's ends and sharp corners, square to the box across a joint that doesn't
	-- turn (its end), else along the bisector of the turn (or the edge an end is cut along); trimmed where clipped.
	local function untrimmed(v, i)
		local sg, p = segs[i], path[v]
		local a, b = joint(v)
		local cut = ends[v]
		if cut then
			local m = if cut.along:Dot(sg.r) < 0 then -cut.along else cut.along
			local reach = halfW / math.max(m:Dot(sg.r), 0.25)
			return p - m * reach, p + m * reach
		end
		if not a or roundAt[v] then
			return p - sg.r * halfW, p + sg.r * halfW
		end
		local other = if a == i then b else a
		if not tri[other] and not turns(v) then
			local r = segs[other].r
			return p - r * halfW, p + r * halfW
		end
		local m = segs[a].r + segs[b].r
		m = Vector3.new(m.X, 0, m.Z)
		if m.Magnitude < 1e-6 then
			return p - sg.r * halfW, p + sg.r * halfW
		end
		m = m.Unit
		local reach = halfW / math.max(m:Dot(segs[b].r), 0.25)
		return p - m * reach, p + m * reach
	end
	local function section(v, i)
		local l, r = untrimmed(v, i)
		local trim = clips[v]
		if trim then
			l, r = trim(l, r)
		end
		return l, r
	end
	-- a piece too short for its bends (the cross-sections at its ends would cross) stays a box
	local function fitsAsTriangles(i)
		local sg = segs[i]
		local f = Vector3.new(sg.d.X, 0, sg.d.Z)
		if f.Magnitude < 1e-3 then
			return false
		end
		f = f.Unit
		local ls, rs = section(i, i)
		local le, re = section(i % n + 1, i)
		return (le - ls):Dot(f) > 0.05 and (re - rs):Dot(f) > 0.05
	end
	local changed = true
	while changed do
		changed = false
		for i = 1, segCount do
			if tri[i] and not fitsAsTriangles(i) then
				tri[i], changed = false, true
			end
		end
	end

	-- heights: boxes only need to differ where their ends overlap on the flat
	local level = table.create(segCount, 0)
	local function sloped(sg)
		return math.abs(sg.d.Y) > FLAT_GRADE * sg.flat
	end
	-- Boxes meeting at a bend are cut back to the inside corner, each with a wedge out to the bisector, so nothing
	-- overlaps and on the flat the road stays level (Level Flat Bends; with Smooth Climbing Bends, on a grade too, where
	-- the two wedges meet along the bisector with no more step than the boxes would). Textured or mesh pieces carry a
	-- look a plain wedge can't continue, so they overlap at the bisector instead and take turns in height, as do sharp
	-- corners, bends too tight for their pieces' length, and climbing bends of plain boxes.
	local levelBends = S.LevelBends and S.MarkingStyle ~= "Texture" and not S.RoadMesh
	local climbing = smoothSlopes()
	local function flatBend(v: number): boolean
		local a, b = joint(v)
		if not (levelBends and a and b and not roundAt[v] and turns(v) and not tri[a] and not tri[b]) then
			return false
		end
		local sa, sb = segs[a], segs[b]
		if (sloped(sa) or sloped(sb)) and not (climbing and jointStep(sa.d, sb.d, halfW) <= SMOOTH_STEP) then
			return false
		end
		local e = halfW * math.tan(math.abs(turn[v]) / 2)
		return e <= 0.45 * math.min(sa.len * sa.flat, sb.len * sb.flat)
	end
	-- Likewise a sharp corner on the flat (past the Miter Limit, where a cylinder would fill the outside below the road):
	-- both boxes are cut back to the inside corner, a wedge each fills out to where the round would start, and a
	-- triangle bevels the outside (tangent to that round, so lines arcing round it stay on the road): 4 level parts for
	-- the 1. Only where the pieces lie level enough for their planes to meet across all that.
	local function flatCorner(v: number): boolean
		local a, b = joint(v)
		if not (levelBends and S.CornerFill and a and b and roundAt[v] and not tri[a] and not tri[b]) then
			return false
		end
		local sa, sb = segs[a], segs[b]
		local theta = math.abs(turn[v])
		if theta > math.rad(170) then
			return false
		end
		local e = halfW * math.tan(theta / 2)
		local grades = math.abs(sa.d.Y) / sa.flat + math.abs(sb.d.Y) / sb.flat
		return grades * (e + 2 * halfW) <= 0.005 and e <= 0.45 * math.min(sa.len * sa.flat, sb.len * sb.flat)
	end
	local function plan(q: any): any
		return Vector3.new(q.X, 0, q.Z)
	end
	-- The part of convex polygon `poly` (plan points) inside convex polygon `clip` (either winding): nil where they
	-- overlap by less than a hair.
	local function common(poly: { any }, clip: { any }): { any }?
		local area = 0
		for k = 1, #clip do
			local p, q = clip[k], clip[k % #clip + 1]
			area += p.X * q.Z - q.X * p.Z
		end
		local sense = if area >= 0 then 1 else -1
		local out = poly
		for k = 1, #clip do
			local p, q = clip[k], clip[k % #clip + 1]
			local kept = {}
			for m = 1, #out do
				local s, t = out[m], out[m % #out + 1]
				local ss = sense * ((q.X - p.X) * (s.Z - p.Z) - (q.Z - p.Z) * (s.X - p.X))
				local st = sense * ((q.X - p.X) * (t.Z - p.Z) - (q.Z - p.Z) * (t.X - p.X))
				if ss >= 0 then
					table.insert(kept, s)
				end
				if (ss >= 0) ~= (st >= 0) then
					table.insert(kept, s + (t - s) * (ss / (ss - st)))
				end
			end
			out = kept
			if #out < 3 then
				return nil
			end
		end
		local left = 0
		for k = 1, #out do
			local p, q = out[k], out[k % #out + 1]
			left += p.X * q.Z - q.X * p.Z
		end
		return if math.abs(left) / 2 > 0.01 then out else nil
	end
	-- the most the planes of boxes i and j (without raise) lie apart over polygon poly
	local function apart(i: number, j: number, poly: { any }): number
		local most = 0
		for _, q in poly do
			most = math.max(most, math.abs(heightOn(segs[i].a, segs[i].u, q) - heightOn(segs[j].a, segs[j].u, q)))
		end
		return most
	end
	-- Whether the boxes meeting at vertex v overlap there, needing different heights: on the flat, always; on a grade,
	-- where their surfaces lie within a Level Step of each other over all their overlap, so that raising one clears it
	-- (further apart, they cross at a slant, raised or not).
	local overlapAt: { [number]: boolean } = {}
	local function overlaps(v)
		local got = overlapAt[v]
		if got ~= nil then
			return got
		end
		local a, b = joint(v)
		got = a ~= nil
			and not tri[a]
			and not tri[b]
			and (roundAt[v] ~= nil or turns(v))
			and not flatBend(v)
			and not flatCorner(v)
		if got and (sloped(segs[a]) or sloped(segs[b])) then
			-- (as mitred, before any cut back)
			local function rect(sg: any): { any }
				local p0, p1 = sg.a - sg.d * sg.e0, sg.b + sg.d * sg.e1
				return { plan(p0 - sg.r * halfW), plan(p0 + sg.r * halfW), plan(p1 + sg.r * halfW), plan(p1 - sg.r * halfW) }
			end
			local both = common(rect(segs[a]), rect(segs[b]))
			got = both ~= nil and apart(a, b, both) <= LEVEL_STEP
		end
		overlapAt[v] = got
		return got
	end
	-- Where box i lies in plan, as it will be laid (its corners in order): where it overlaps the next piece, square across
	-- as far past the vertex as its mitre reaches; where it meets the next flush, out to the bisector (cut back to the
	-- inside corner, its wedge filling out to there: see below), or at a sharp corner laid level to the bevel.
	local foot: { [number]: any } = {}
	local function footprint(i: number): any
		local got = foot[i]
		if got then
			return got
		end
		local sg = segs[i]
		local f = Vector3.new(sg.d.X, 0, sg.d.Z)
		f = if f.Magnitude > 1e-6 then f.Unit else Vector3.xAxis
		local function flat(q: any): any
			return Vector3.new(q.X, 0, q.Z)
		end
		-- its cross-section at vertex v (dir: 1 its start, -1 its end), the -r side first
		local function across(v: number, dir: number): (any, any)
			if flatCorner(v) then
				local phi, p = turn[v], path[v]
				local outer = sg.r * (if phi > 0 then 1 else -1)
				local inside = flat(p + f * (dir * halfW * math.tan(math.abs(phi) / 2)) - outer * halfW)
				local tip = flat(p + outer * halfW - f * (dir * halfW * math.tan(math.abs(phi) / 4)))
				if phi > 0 then
					return inside, tip
				end
				return tip, inside
			elseif overlaps(v) then
				local p = if dir < 0 then sg.b + sg.d * sg.e1 else sg.a - sg.d * sg.e0
				return flat(p - sg.r * halfW), flat(p + sg.r * halfW)
			end
			local l, r = untrimmed(v, i)
			return flat(l), flat(r)
		end
		local sl, sr = across(i, 1)
		local el, er = across(i % n + 1, -1)
		got = { sl, sr, er, el }
		foot[i] = got
		return got
	end
	-- whether boxes i and j overlap in plan (round a curve tighter than about one and a half road widths, mitred corners
	-- reach past the pieces between on the inside), needing different heights (on a grade, as overlaps)
	local function crossing(i: number, j: number): boolean
		local A, B = footprint(i), footprint(j)
		if sloped(segs[i]) or sloped(segs[j]) then
			local both = common(A, B)
			return both ~= nil and apart(i, j, both) <= LEVEL_STEP
		end
		for _, poly in { A, B } do
			for k = 1, 4 do
				local edge = poly[k % 4 + 1] - poly[k]
				local axis = Vector3.new(-edge.Z, 0, edge.X)
				if axis.Magnitude > 1e-6 then
					axis = axis.Unit
					local a0, a1, b0, b1 = math.huge, -math.huge, math.huge, -math.huge
					for _, q in A do
						a0, a1 = math.min(a0, q:Dot(axis)), math.max(a1, q:Dot(axis))
					end
					for _, q in B do
						b0, b1 = math.min(b0, q:Dot(axis)), math.max(b1, q:Dot(axis))
					end
					if math.min(a1, b1) - math.max(a0, b0) < 0.01 then
						return false
					end
				end
			end
		end
		return true
	end
	-- Heights (in LEVEL_STEPs) laid from piece `first` (at `base`) on along `step` (1 or -1) into into[], each `sign` (1:
	-- up, -1: down) from it: a box overlapping the one before it at a bend takes the other height (1 or 0 away from the
	-- base), and with it the boxes on from it meeting flush (they stay level); where one of those also overlaps a box
	-- before that (round a tight curve, mitred corners reach past the pieces between) another (2, 3). So every box
	-- overlapping the first lies to `sign` of it. A piece laid as triangles starts afresh (at 0 away from the base).
	local function lay(into: { number }, first: number, step: number, sign: number, base: number)
		local mag = { [first] = 0 }
		into[first] = base
		local i = first + step
		while i >= 1 and i <= segCount do
			local p = i - step
			local v = if step > 0 then i else p
			if tri[i] or tri[p] then
				mag[i] = 0
			elseif not overlaps(v) then
				mag[i] = mag[p]
			else
				local run = { i }
				while true do
					local last = run[#run]
					local nxt = last + step
					if nxt < 1 or nxt > segCount or tri[nxt] or overlaps(if step > 0 then nxt else last) then
						break
					end
					table.insert(run, nxt)
				end
				-- (how many pieces apart each height lies on one before overlapping one of those: the one before it, then
				-- those up to 8 back that cross)
				local near: { [number]: number } = { [mag[p]] = 1 }
				for k, r in run do
					for back = if k == 1 then 2 else 1, 8 do
						local q = i - step * back
						if mag[q] == nil or tri[q] then
							break
						end
						local apart = back + k - 1
						if (near[mag[q]] == nil or apart < near[mag[q]]) and crossing(q, r) then
							near[mag[q]] = apart
						end
					end
				end
				local pick = -1
				for _, candidate in if mag[p] <= 1 then { 1 - mag[p], 2, 3, 0, 1 } else { 0, 1, 2, 3 } do
					if near[candidate] == nil then
						pick = candidate
						break
					end
				end
				if pick < 0 then
					-- (every height taken, round a curve about as tight as the road is wide: the one lying farthest back,
					-- on the piece it overlaps least)
					pick = 0
					for candidate = 1, 3 do
						if (near[candidate] or 0) > (near[pick] or 0) then
							pick = candidate
						end
					end
				end
				mag[i] = pick
			end
			into[i] = base + sign * mag[i]
			i += step
		end
	end
	-- An end meeting another road's (pd.joined) is laid from there, down: its piece stays at the road's height, so it
	-- meets the other road's flush, and the next ones, overlapping it at a bend, reach over it (past the end where it is
	-- short) below it, and so below the other road too. A stretch of a road cut by junctions (joined.levels, see
	-- buildJoined) is laid from its joined end, that piece at the height the road laid out whole gives it (the other road
	-- was matched to that).
	local joined = if closed then nil else pd.joined
	local wanted = joined and joined.levels
	if wanted and joined.finish and not joined.start then
		lay(level, segCount, -1, -1, wanted.finish or 0)
	elseif wanted and joined.start then
		lay(level, 1, 1, -1, wanted.start or 0)
	elseif joined and joined.finish and not joined.start then
		lay(level, segCount, -1, -1, 0)
	else
		lay(level, 1, 1, if joined and joined.start then -1 else 1, 0)
		if joined and joined.start and joined.finish and segCount >= 2 then
			-- both: the finish's pieces as laid from there, the two ways meeting at a piece near the middle laid to suit
			-- both sides (another height where they disagree); failing that, as laid from the start, with the finish's piece
			-- raised over any it overlaps
			local back = table.create(segCount, 0)
			lay(back, segCount, -1, -1, 0)
			-- the boxes on from piece i along step, meeting at overlapping bends (up to 4)
			local function run(i: number, step: number): { number }
				local out = {}
				local q = i
				for _ = 1, 4 do
					local nxt = q + step
					if nxt < 1 or nxt > segCount or tri[nxt] or not overlaps(if step > 0 then nxt else q) then
						break
					end
					q = nxt
					table.insert(out, q)
				end
				return out
			end
			-- piece m's height with pieces 1..m - 1 as laid from the start and m + 1.. from the finish, or nil if none suits
			local function seam(m: number): number?
				if tri[m] then
					return 0
				end
				local avoid: { [number]: boolean } = {}
				local need: number? = nil
				local clash = false
				for _, side in { { m - 1, level, -1 }, { m + 1, back, 1 } } do
					local nb: number, from: { number }, step: number = side[1], side[2], side[3]
					if not tri[nb] then
						if not overlaps(if step > 0 then nb else m) then
							-- (flush: the same height)
							clash = clash or (need ~= nil and need ~= from[nb])
							need = from[nb]
						else
							avoid[from[nb]] = true
							for _, q in run(nb, step) do
								if crossing(m, q) then
									avoid[from[q]] = true
								end
							end
						end
					end
				end
				-- (pieces either side of it that overlap each other must differ already)
				if not tri[m - 1] and not tri[m + 1] and overlaps(m) and overlaps(m + 1) then
					local left, right = run(m - 1, -1), run(m + 1, 1)
					table.insert(left, 1, m - 1)
					table.insert(right, 1, m + 1)
					for _, a in left do
						for _, b in right do
							if b - a <= 4 and crossing(a, b) and level[a] == back[b] then
								clash = true
							end
						end
					end
				end
				if clash then
					return nil
				elseif need ~= nil then
					return if avoid[need] then nil else need
				end
				for _, mag in { 0, 1, 2, 3 } do
					if not avoid[-mag] then
						return -mag
					end
				end
				return nil
			end
			local found = false
			if segCount >= 3 then
				local mid = math.clamp(segCount // 2, 2, segCount - 1)
				for d = 0, segCount do
					for _, m in { mid + d, mid - d } do
						if not found and m >= 2 and m <= segCount - 1 then
							local height = seam(m)
							if height ~= nil then
								found = true
								level[m] = height
								for i = m + 1, segCount do
									level[i] = back[i]
								end
							end
						end
					end
					if found then
						break
					end
				end
			end
			if not found and not tri[segCount] then
				local top = nil
				local others = run(segCount, -1)
				for k, q in others do
					if k == 1 or crossing(q, segCount) then
						top = math.max(top or -math.huge, level[q])
					end
				end
				if top and level[segCount] <= top then
					level[segCount] = top + 1
				end
			end
		end
	end
	if closed and segCount > 2 then
		-- Round a loop the last pieces meet the first again (an odd number of overlapping joints, or a tight curve's
		-- pieces crossing those past the first): where they clash, the few either side of where it closes are laid
		-- again, the way clashing least, then changing least. Where every height is taken (a curve tighter still), the
		-- clash goes two pieces apart, under a higher one between hiding where they overlap, not next to each other.
		local function wrap(i: number): number
			return (i - 1) % segCount + 1
		end
		-- the pieces piece i must lie apart from (false: overlapping it, as lay keeps them) or level with (true: meeting
		-- it flush), as { piece, flush, way round (1 on, -1 back), how many pieces apart }: each the shorter way round
		local function ties(i: number): { any }
			local out = {}
			if tri[i] then
				return out
			end
			for _, step in { 1, -1 } do
				local q = i
				for k = 1, math.min(8, if step > 0 then segCount // 2 else (segCount - 1) // 2) do
					local nxt = wrap(q + step)
					if tri[nxt] then
						break
					end
					if k == 1 then
						table.insert(out, { nxt, not overlaps(if step > 0 then nxt else q), step, 1 })
					elseif crossing(nxt, i) then
						table.insert(out, { nxt, false, step, k })
					end
					q = nxt
				end
			end
			return out
		end
		local order: { number } = {}
		for _, i in (if segCount <= 6 then { 1, 2, 3, 4, 5, 6 } else { segCount - 2, segCount - 1, segCount, 1, 2, 3 }) do
			if i <= segCount and not tri[i] then
				table.insert(order, i)
			end
		end
		local tied, at = {}, {}
		for k, i in order do
			tied[k], at[i] = ties(i), k
		end
		local trial = table.clone(level)
		-- what piece i and tie t clashing at height h costs: next to each other, the most; further apart less, and least
		-- where every piece between lies higher
		local function clash(i: number, t: any, h: number): number
			local apart = t[4]
			if apart <= 1 then
				return 1000
			end
			for k = 1, apart - 1 do
				if levelSign * trial[wrap(i + t[3] * k)] <= levelSign * h then
					return 1000 / apart
				end
			end
			return 20
		end
		-- what the heights in trial of the first upTo pieces laid again cost: their clashes and differences with the
		-- pieces they're tied to before them in order or not laid again, and each one changed. Not exact (each clash
		-- apart taken as hidden): at least that.
		local function cost(upTo: number, exact: boolean): number
			local sum = 0
			for k = 1, upTo do
				local i = order[k]
				if trial[i] ~= level[i] then
					sum += 1
				end
				for _, t in tied[k] do
					local j = t[1]
					if at[j] == nil or at[j] < k then
						if t[2] then
							sum += 10 * math.abs(trial[i] - trial[j])
						elseif trial[i] == trial[j] then
							sum += if exact then clash(i, t, trial[i]) elseif t[4] <= 1 then 1000 else 20
						end
					end
				end
			end
			return sum
		end
		local best = cost(#order, true)
		if best > 0 then
			local bestSet = nil
			local function search(k: number)
				if cost(k - 1, false) >= best then
					return
				end
				if k > #order then
					local exact = cost(#order, true)
					if exact < best then
						best, bestSet = exact, table.clone(trial)
					end
					return
				end
				local i = order[k]
				for h = 0, 3 do
					trial[i] = h
					search(k + 1)
				end
				trial[i] = level[i]
			end
			search(1)
			if bestSet then
				for _, i in order do
					level[i] = bestSet[i]
				end
			end
		end
	end
	for i, sg in segs do
		sg.level = if tri[i] then nil else level[i]
		-- a trimmed piece too short for triangles stays a box, a level under the road it overlaps
		local under = if clipped[i] and not tri[i] then LEVEL_STEP else 0
		sg.raise = bias + levelSign * (if tri[i] then 0 else level[i]) * LEVEL_STEP - under
	end

	local function onPlane(sg, q, raise)
		return Vector3.new(q.X, heightOn(sg.a + sg.u * raise, sg.u, q), q.Z)
	end
	-- a box meeting a triangulated piece at a bend (or another box on the flat): cut back to the inside corner, wedge
	-- out to the bisector (at a sharp corner, to the bevel)
	for v = 1, n do
		local a, b = joint(v)
		local bothBoxes = flatBend(v)
		local corner = flatCorner(v)
		if a and (corner or (not roundAt[v] and turns(v) and (tri[a] ~= tri[b] or bothBoxes))) then
			local phi = turn[v]
			local e = halfW * math.tan(math.abs(phi) / 2)
			-- how far past the vertex a sharp corner's wedges reach along the outside: to the bevel's ends
			local bevel = halfW * math.tan(math.abs(phi) / 4)
			local tips, inside = {}, nil
			for _, boxIdx in (if bothBoxes or corner then { a, b } elseif tri[a] then { b } else { a }) do
				local box = segs[boxIdx]
				local f = Vector3.new(box.d.X, 0, box.d.Z).Unit
				local outer = box.r * (if phi > 0 then 1 else -1)
				-- -1: the box ends at v, so it is cut back behind the vertex; 1: it starts there
				local dir = if boxIdx == a then -1 else 1
				if dir < 0 then
					box.e1 = -e / box.flat
				else
					box.e0 = -e / box.flat
				end
				local p = path[v]
				local cutCorner = p + f * (dir * e) + outer * halfW
				local insideCorner = p + f * (dir * e) - outer * halfW
				local tip = if corner then p + outer * halfW - f * (dir * bevel) else p - f * (dir * e) + outer * halfW
				tips[boxIdx], inside = tip, insideCorner
				box.fillers = box.fillers or {}
				table.insert(box.fillers, { cutCorner, insideCorner, tip })
			end
			if corner then
				segs[a].fans = { { inside, tips[a], tips[b] } }
			end
		end
	end
	-- a box ending on another road's edge where that lies just as the box does (a level junction, see endOnPlane): it
	-- stops at the edge, square to it, or where the edge crosses at a slant, back at the nearer corner with a wedge
	-- filling out to the edge
	for v in squareEnds do
		local i = if v == 1 then 1 else segCount
		local box = segs[i]
		if not tri[i] then
			local cut, p = ends[v], path[v]
			local f = Vector3.new(box.d.X, 0, box.d.Z).Unit
			local m = if cut.along:Dot(box.r) < 0 then -cut.along else cut.along
			local reach = halfW / math.max(m:Dot(box.r), 0.25)
			local l, r = p - m * reach, p + m * reach
			local tl, tr = (l - p):Dot(f), (r - p):Dot(f)
			local atStart = v == 1
			local keep = if atStart then math.max(tl, tr) else math.min(tl, tr)
			if atStart then
				box.e0 = -keep / box.flat
			else
				box.e1 = keep / box.flat
			end
			if math.abs(tl - tr) > 1e-3 then
				local farRight = if atStart then tr < tl else tr > tl
				local corner = p + f * keep + box.r * (if farRight then halfW else -halfW)
				box.fillers = box.fillers or {}
				table.insert(box.fillers, { corner, if farRight then l else r, if farRight then r else l })
			end
		end
	end
	-- a box meeting triangles at a dip straight on in plan: their ends can't run on past the joint as a box's do (see
	-- dipReach), so the box alone reaches on far enough to close the notch under it
	for v = 1, n do
		local a, b = joint(v)
		if a and b and not turns(v) and tri[a] ~= tri[b] and segs[b].d.Y > segs[a].d.Y + 1e-6 then
			local on = 1.1 * S.Thickness * math.sin(math.acos(math.clamp(segs[a].d:Dot(segs[b].d), -1, 1)))
			if tri[a] then
				segs[b].e0 = math.max(segs[b].e0, on)
			else
				segs[a].e1 = math.max(segs[a].e1, on)
			end
		end
	end
	for _, sg in segs do
		if sg.fillers then
			local emit, faces = {}, {}
			for _, t in sg.fillers do
				table.insert(emit, { onPlane(sg, t[1], sg.raise), onPlane(sg, t[2], sg.raise), onPlane(sg, t[3], sg.raise) })
				table.insert(faces, makeFace(sg, { t[1], t[2], t[3] }, sg.a, sg.u))
			end
			sg.fillers, sg.extraFaces = emit, faces
		end
		if sg.fans then
			local emit = {}
			sg.extraFaces = sg.extraFaces or {}
			for _, t in sg.fans do
				table.insert(emit, { onPlane(sg, t[1], sg.raise), onPlane(sg, t[2], sg.raise), onPlane(sg, t[3], sg.raise) })
				table.insert(sg.extraFaces, makeFace(sg, { t[1], t[2], t[3] }, sg.a, sg.u))
			end
			sg.fans = emit
		end
	end

	-- the corners of triangulated pieces: on the plane of a box across a joint, else level with the vertex (or on the
	-- surface the joint follows)
	local function sectionPoint(v, i, q, withRaise)
		local a, b = joint(v)
		local cut = ends[v]
		if cut and cut.follow then
			return Vector3.new(q.X, cut.follow(q) + (if withRaise then bias else 0), q.Z)
		end
		local lie = follow and follow[v]
		if lie and a and tri[a] and tri[b] then
			return Vector3.new(q.X, lie(q) + (if withRaise then bias else 0), q.Z)
		end
		if a and not roundAt[v] then
			local other = if a == i then b else a
			if not tri[other] then
				local box = segs[other]
				return onPlane(box, q, if withRaise then box.raise else 0)
			end
		end
		return Vector3.new(q.X, path[v].Y + (if withRaise then bias else 0), q.Z)
	end
	-- the most a piece's triangles may fold (a simplified road allows more, see fitOptions)
	local bendLimit: number = fitOptions(halfW) or smoothBend()
	local function upNormal(a: any, b: any, c: any): any
		local nrm = (b - a):Cross(c - a)
		if nrm.Magnitude < 1e-9 then
			return nil
		end
		nrm = nrm.Unit
		return if nrm.Y < 0 then -nrm else nrm
	end
	-- Triangulated piece i between its cross-sections (plan points ls, rs at its start, le, re at its end), cut into
	-- strips across it at fractions startCuts / endCuts (from 0 on the left to 1 on the right) of its start / end:
	-- the corners of each strip, left and right at its start then right and left at its end.
	local function stripCornersOf(
		i: number,
		startCuts: { number },
		endCuts: { number },
		withRaise: boolean
	): { { any } }
		local v1, v2 = i, i % n + 1
		local ls: any, rs: any = section(v1, i)
		local le: any, re: any = section(v2, i)
		local out = {}
		for j = 1, #startCuts - 1 do
			out[j] = {
				sectionPoint(v1, i, ls:Lerp(rs, startCuts[j]), withRaise),
				sectionPoint(v1, i, ls:Lerp(rs, startCuts[j + 1]), withRaise),
				sectionPoint(v2, i, le:Lerp(re, endCuts[j + 1]), withRaise),
				sectionPoint(v2, i, le:Lerp(re, endCuts[j]), withRaise),
			}
		end
		return out
	end
	-- Where `strips` strips cut piece i's cross-sections: evenly, or (narrow) narrower towards the inside of a bend. A
	-- climbing bend's edges climb steeper the nearer they run to its centre (where the two cross-sections meet), so
	-- strips spaced evenly in 1 / distance from it share the twist out evenly between them. Strips leaning on edges
	-- nearer the inside meet the next piece at sharper angles where the bend tightens or eases though, so they're only
	-- for pieces that need them.
	local function cutsFor(i: number, strips: number, narrow: boolean): ({ number }, { number })
		local ls: any, rs: any = section(i, i)
		local le: any, re: any = section(i % n + 1, i)
		local d1x, d1z, d2x, d2z = rs.X - ls.X, rs.Z - ls.Z, re.X - le.X, re.Z - le.Z
		local cross = d1x * d2z - d1z * d2x
		-- the centre's place along each cross-section (as a fraction of it), if they meet
		local atStart, atEnd = math.huge, math.huge
		if narrow and math.abs(cross) > 1e-6 * math.sqrt((d1x * d1x + d1z * d1z) * (d2x * d2x + d2z * d2z)) then
			local wx, wz = le.X - ls.X, le.Z - ls.Z
			atStart, atEnd = (wx * d2z - wz * d2x) / cross, (wx * d1z - wz * d1x) / cross
		end
		local function cuts(centre: number): { number }
			local t = table.create(strips + 1, 0)
			for j = 1, strips - 1 do
				t[j + 1] = j / strips
			end
			t[strips + 1] = 1
			if centre > -0.05 and centre < 1.05 or math.abs(centre) > 1e6 then
				return t
			end
			local near, far = math.abs(centre), math.abs(centre - 1)
			for j = 1, strips - 1 do
				local d = 1 / (1 / near + (j / strips) * (1 / far - 1 / near))
				t[j + 1] = if centre < 0 then centre + d else centre - d
			end
			return t
		end
		return cuts(atStart), cuts(atEnd)
	end
	-- Each strip is two triangles, the one along its start (first) and the one along its end, split on one diagonal
	-- or the other. The diagonal alternates from strip to strip, so the triangles either side of a strip boundary
	-- share a level cross-section line as well as the boundary and lie in one plane; the piece's phase says which
	-- one its first strip takes.
	local SPLIT_A, SPLIT_B = { { 1, 2, 3 }, { 1, 3, 4 } }, { { 1, 2, 4 }, { 2, 3, 4 } }
	local function splitOf(phase: number, j: number): { { number } }
		return if (phase + j) % 2 == 1 then SPLIT_A else SPLIT_B
	end
	local function angleBetween(na: any, nb: any): number
		if not (na and nb) then
			return 0
		end
		return math.acos(math.clamp(na:Dot(nb), -1, 1))
	end
	local function triangleNormal(c: { any }, t: { number }): any
		return upNormal(c[t[1]], c[t[2]], c[t[3]])
	end
	-- the sharpest angle between the two triangles of a strip
	local function foldOf(corners: { { any } }, phase: number): number
		local worst = 0
		for j, c in corners do
			local split = splitOf(phase, j - 1)
			worst = math.max(worst, angleBetween(triangleNormal(c, split[1]), triangleNormal(c, split[2])))
		end
		return worst
	end
	-- The inner edge of a climbing bend is shorter than the outer, so it climbs steeper: two triangles across the
	-- whole road meet at an angle of about that difference (more on wide roads, steep grades and tight bends). Cut
	-- into strips across the road, each strip's pair meets at that angle over the number of strips, so a piece gets
	-- as many as keep it within the Max Bend (or as many as still help, and within reason: steep tight spirals would
	-- want dozens). A simplified road takes a second strip at most, where a piece would fold beyond its bend.
	local maxStrips = if S.Simplify then 2 else math.clamp(math.ceil(8 / math.deg(bendLimit) - 1e-3), 1, MAX_STRIPS)
	local stripsOf, cutsOf = table.create(segCount, 0), {}
	for i = 1, segCount do
		if tri[i] then
			-- the cuts for that many strips (even ones if they do) and the sharpest fold they leave
			local function layout(strips: number): ({ { number } }, number)
				local best, bestFold = nil, math.huge
				for _, narrow in { false, true } do
					if strips > 1 or not narrow then
						local s, e = cutsFor(i, strips, narrow)
						local corners = stripCornersOf(i, s, e, true)
						local fold = math.max(foldOf(corners, 0), foldOf(corners, 1))
						if fold < bestFold then
							best, bestFold = { s, e }, fold
						end
						if fold <= bendLimit then
							break
						end
					end
				end
				return best, bestFold
			end
			local strips = 1
			local cuts, angle = layout(1)
			while angle > bendLimit and strips < maxStrips do
				local more, moreAngle = layout(strips + 1)
				if moreAngle > 0.95 * angle then
					break
				end
				strips, cuts, angle = strips + 1, more, moreAngle
			end
			stripsOf[i], cutsOf[i] = strips, cuts
		end
	end

	-- runs of triangulated pieces meeting at shared cross-sections, in order (loop = all the way round a loop)
	local function linked(v: number): boolean
		local a, b = joint(v)
		return a ~= nil and tri[a] and tri[b] and not roundAt[v]
	end
	local runs, seen = {}, {}
	for i = 1, segCount do
		if tri[i] and not seen[i] then
			local first = i
			while linked(first) do
				local before = if first > 1 then first - 1 else segCount
				if before == i then
					break
				end
				first = before
			end
			local run, k = {}, first
			while true do
				seen[k] = true
				table.insert(run, k)
				local nxt = if k < segCount then k + 1 elseif closed then 1 else nil
				if not (nxt and linked(k % n + 1) and not seen[nxt]) then
					break
				end
				k = nxt
			end
			table.insert(runs, { pieces = run, loop = closed and #run == segCount and linked(run[1]) })
		end
	end

	local built, flat = {}, {}
	for i = 1, segCount do
		if tri[i] then
			local s, e = cutsOf[i][1], cutsOf[i][2]
			built[i], flat[i] = stripCornersOf(i, s, e, true), stripCornersOf(i, s, e, false)
		end
	end
	-- the triangle of strip j (from 0) of piece i along its start or end
	local function edgeNormal(i: number, j: number, phase: number, atEnd: boolean): any
		return triangleNormal(built[i][j + 1], splitOf(phase, j)[if atEnd then 2 else 1])
	end
	-- the strip (from 0) that cuts hold fraction w of the way across in
	local function stripAt(cuts: { number }, w: number): number
		local j = 1
		while j < #cuts - 1 and w > cuts[j + 1] do
			j += 1
		end
		return j - 1
	end
	-- the sharpest angle across the cross-section between pieces p and q (in phases cp, cq), wherever their strips
	-- meet
	local function sectionJump(p: number, cp: number, q: number, cq: number): number
		local before, after = cutsOf[p][2], cutsOf[q][1]
		local cuts = table.clone(before)
		for _, t in after do
			table.insert(cuts, t)
		end
		table.sort(cuts)
		local worst = 0
		for c = 1, #cuts - 1 do
			if cuts[c + 1] - cuts[c] > 1e-6 then
				local w = (cuts[c] + cuts[c + 1]) / 2
				local na = edgeNormal(p, stripAt(before, w), cp, true)
				local nb = edgeNormal(q, stripAt(after, w), cq, false)
				worst = math.max(worst, angleBetween(na, nb))
			end
		end
		return worst
	end
	-- the sharpest angle between piece i (in a phase) and a box across the joint at its start or end, if there is one
	local function boxJump(i: number, phase: number, atEnd: boolean): number
		local v = if atEnd then i % n + 1 else i
		local a, b = joint(v)
		if not a or roundAt[v] then
			return 0
		end
		local other = if a == i then b else a
		if tri[other] then
			return 0
		end
		local worst = 0
		for j = 0, stripsOf[i] - 1 do
			worst = math.max(worst, angleBetween(segs[other].u, edgeNormal(i, j, phase, atEnd)))
		end
		return worst
	end
	-- The triangles either side of a cross-section each lean on an edge of their strip (inner or outer, which climb
	-- at different rates), so they meet at the change in grade alone where they lean on the same one and up to the
	-- difference between the edges where they don't. Alternating phases from piece to piece lines them up where the
	-- strips do; where pieces have different numbers of strips, whichever phases fit best. Chosen along each run to
	-- keep the sharpest of those angles (and box joints) down.
	local phaseOf = table.create(segCount, 0)
	local function cost(angle: number): number
		return angle ^ 4
	end
	for _, run in runs do
		local pieces, m = run.pieces, #run.pieces
		local bestTotal, bestPhases = math.huge, nil
		for _, start in (if run.loop then { 0, 1 } else { -1 }) do
			local total = {}
			for c = 0, 1 do
				total[c] = if start >= 0 and c ~= start then math.huge else cost(boxJump(pieces[1], c, false))
			end
			local back = {}
			for r = 2, m do
				local nextTotal, from = {}, {}
				for c = 0, 1 do
					nextTotal[c], from[c] = math.huge, 0
					for b = 0, 1 do
						if total[b] < math.huge then
							local t = total[b] + cost(sectionJump(pieces[r - 1], b, pieces[r], c))
							if t < nextTotal[c] then
								nextTotal[c], from[c] = t, b
							end
						end
					end
				end
				total, back[r] = nextTotal, from
			end
			for c = 0, 1 do
				if total[c] < math.huge then
					local t = total[c]
						+ cost(
							if run.loop
								then sectionJump(pieces[m], c, pieces[1], start)
								else boxJump(pieces[m], c, true)
						)
					if t < bestTotal then
						bestTotal, bestPhases = t, table.create(m, 0)
						bestPhases[m] = c
						for r = m, 2, -1 do
							bestPhases[r - 1] = back[r][bestPhases[r]]
						end
					end
				end
			end
		end
		for r, i in pieces do
			phaseOf[i] = bestPhases[r]
		end
	end

	-- three points in a straight line (m between a and c), so triangles meeting along it can be one
	local function inLine(a: any, m: any, c: any): boolean
		local ac = c - a
		local len = ac.Magnitude
		return len > 1e-6 and (m - a):Cross(ac).Magnitude / len < 1e-3
	end
	for i, sg in segs do
		if tri[i] then
			local strips, phase, b, f = stripsOf[i], phaseOf[i], built[i], flat[i]
			sg.quad = stripCornersOf(i, { 0, 1 }, { 0, 1 }, false)[1]
			sg.tri, sg.faces, sg.folds = {}, {}, {}
			-- Triangles as { strip, corner } pairs. Where the diagonals alternate, the triangles either side of a strip
			-- boundary lie in one plane, sharing the boundary and a straight cross-section: they're laid as one
			-- triangle, so a piece cut into k strips takes k + 1 triangles rather than 2k.
			local list, startDone, endDone = {}, {}, {}
			for j = 1, strips - 1 do
				if splitOf(phase, j - 1) == SPLIT_A then
					if inLine(b[j][1], b[j][2], b[j + 1][2]) then
						table.insert(list, { { j, 1 }, { j + 1, 2 }, { j, 3 } })
						startDone[j], startDone[j + 1] = true, true
					end
				elseif inLine(b[j][4], b[j][3], b[j + 1][3]) then
					table.insert(list, { { j, 2 }, { j + 1, 3 }, { j, 4 } })
					endDone[j], endDone[j + 1] = true, true
				end
			end
			for j = 1, strips do
				local split = splitOf(phase, j - 1)
				table.insert(sg.folds, if split == SPLIT_A then { f[j][1], f[j][3] } else { f[j][2], f[j][4] })
				for k, t in split do
					if not (if k == 1 then startDone[j] else endDone[j]) then
						table.insert(list, { { j, t[1] }, { j, t[2] }, { j, t[3] } })
					end
				end
			end
			for _, t in list do
				table.insert(sg.tri, { b[t[1][1]][t[1][2]], b[t[2][1]][t[2][2]], b[t[3][1]][t[3][2]] })
				local q1, q2, q3 = f[t[1][1]][t[1][2]], f[t[2][1]][t[2][2]], f[t[3][1]][t[3][2]]
				local nrm = upNormal(q1, q2, q3)
				if nrm then
					local face = makeFace(sg, { q1, q2, q3 }, q1, nrm)
					if face then
						table.insert(sg.faces, face)
					end
				end
			end
		end
	end
	-- Sharp corners laid level (see flatCorner) take no cylinder. The others' tops (c.top, along c.u from c.pos) lie a
	-- level under every box reaching over them (not only the two they join: round a short piece, one past those, at
	-- another height, can), and apart from any other cylinder they overlap, so no faces lie in one plane.
	local kept = {}
	for _, c in corners do
		if not flatCorner(c.v) then
			local top = math.min(c.s1.raise, c.s2.raise)
			local at = Vector3.new(c.pos.X, 0, c.pos.Z)
			for k = -6, 5 do
				local j = if closed then (c.v + k - 1) % segCount + 1 else c.v + k
				local sg = segs[j]
				if sg and not tri[j] then
					local f = Vector3.new(sg.d.X, 0, sg.d.Z)
					f = if f.Magnitude > 1e-6 then f.Unit else Vector3.xAxis
					local p0, p1 = sg.a - sg.d * sg.e0, sg.b + sg.d * sg.e1
					local off = at - Vector3.new((p0.X + p1.X) / 2, 0, (p0.Z + p1.Z) / 2)
					local along = math.max(math.abs(off:Dot(f)) - Vector3.new(p1.X - p0.X, 0, p1.Z - p0.Z).Magnitude / 2, 0)
					local across = math.max(math.abs(off:Dot(Vector3.new(-f.Z, 0, f.X))) - halfW, 0)
					if along * along + across * across < (halfW - 0.01) ^ 2 then
						top = math.min(top, sg.raise)
					end
				end
			end
			top -= LEVEL_STEP
			local moved = true
			while moved do
				moved = false
				for _, o in kept do
					local gap = Vector3.new(o.pos.X - c.pos.X, 0, o.pos.Z - c.pos.Z).Magnitude
					if gap < 2 * halfW - 0.01 and math.abs((o.pos + o.u * o.top).Y - (c.pos + c.u * top).Y) < 1e-3 then
						top -= LEVEL_STEP
						moved = true
					end
				end
			end
			c.top = top
			table.insert(kept, c)
		end
	end
	return roundAt, kept
end

-- Triangle t (3 points) moved `by` along its normal, downward: a road piece's top on its bottom face.
local function lowerTriangle(t: any, by: number): (any, any, any)
	local n = (t[2] - t[1]):Cross(t[3] - t[1])
	if n.Magnitude < 1e-9 then
		return t[1], t[2], t[3]
	end
	n = n.Unit * (if n.Y > 0 then -by else by)
	return t[1] + n, t[2] + n, t[3] + n
end

-- How far a platform's top reaches up into the road's slab when its bottom is raised by base: less than
-- platformOverlap() on a thin road, so it stays under the road's surface (with the levels overlapping runs take).
local function platformRise(pf: any, base: number): number
	return math.min(pf.overlap(), S.Thickness - base - LEVEL_STEP - 0.03)
end

-- The Platform under a Generated road (pd laid out by roadSurface, with its roundAt and corner cylinders): a slab from
-- the outer edge of the road (or its sidewalk, where walkOn(side)) on one side to the other's, past them by the
-- Overhang, its bottom Platform Depth below the road's. pf = its makers (see prepareSources). opts.platformBase =
-- studs its bottom is raised by (a ramp's, where it starts over its road's; a road's ending on another's: their
-- bottoms never lie in one plane); opts.platformMouths[side] = centerline ranges where another road with a platform
-- meets that edge (see below).
-- On a road of boxes it is one box per straight run of road (see platformTemplate), under the road's own and
-- overlapping at bends as they do, its top up into the road's slab (flush with the road's edges, a hair in, so its
-- sides don't lie in theirs; where another road meets that edge, a strip along it bridges that hair to the other
-- road's platform, which ends on the edge). Boxes can't follow a road twisting through climbing bends, though (its
-- cross-section level along the bisector at each joint, twisting between: a level box strays from it, mitred to meet
-- the next one round the outside of a turn it overshoots on the inside over road a joint lower, and the bottoms of two
-- that overlap there cross at a slant, flickering along the line where they meet), nor its sharp corners (cut square,
-- round or bevelled, where a mitred box pokes out past them) or an end cut along another road's edge. So on such a
-- road the platform is the road's own pieces again, each lowered by its thickness (its top on the road's bottom,
-- exactly), with a strip along each edge out under a sidewalk and the overhang. flare (optional): where the road
-- widens to meet a wider one (see buildGenerated: its flares, their triangles and taper), the platform widens with it.
-- Returns the part count.
local function emitPlatform(parent: any, pd: any, roundAt: any, corners: any, pf: any, walkOn: any, opts: any, flare: any?): number
	local path, segs, closed = pd.path, pd.segs, pd.closed
	local T, halfW = S.Thickness, S.Width / 2
	local depth = math.max(S.PlatformDepth, 0.05)
	local base = opts.platformBase or 0
	local rise = platformRise(pf, base)
	-- (where the road carries on into another, end to end: running right to that end, to meet its platform)
	local flush: any = if opts.linkStart or opts.linkFinish
		then {
			flushStart = opts.linkStart,
			flushFinish = opts.linkFinish,
			followStart = opts.followStart,
			followFinish = opts.followFinish,
		}
		else nil
	-- how far past the road's edge on side it reaches: out under a sidewalk and the overhang (flush with the outer
	-- edge: a hair in from it, so their sides don't lie in one plane)
	local function band(side: number): number
		local walk = if walkOn(side) then S.SidewalkWidth else 0
		return walk + (if math.abs(S.PlatformOverhang) < 0.05 then -0.05 else S.PlatformOverhang)
	end
	local total = 0
	for _, sg in segs do
		total += sg.len
	end
	-- Where a ramp leaves or joins it beside it, opts.platformGaps[side] = centerline ranges where it reaches no further
	-- out than each one's `out` past the edge (see rampOpenings): as ranges for splitLine, none overlapping, each styled
	-- "left|right" with how far each side reaches there (the least of the ranges there, or the band); nil where none.
	local function cuts(): any
		local gaps = opts.platformGaps
		if not gaps or not ((gaps[1] and #gaps[1] > 0) or (gaps[-1] and #gaps[-1] > 0)) then
			return nil
		end
		local function inside(x: number, r: any): boolean
			if closed and total > 0 and r[2] - r[1] < total then
				return (x - r[1]) % total <= r[2] - r[1]
			end
			return x >= r[1] and x <= r[2]
		end
		local function reach(side: number, x: number): number
			local out = band(side)
			for _, r in gaps[side] or {} do
				if inside(x, r) then
					out = math.min(out, r.out or -0.05)
				end
			end
			return out
		end
		local marks = { 0, total }
		for _, side in { 1, -1 } do
			for _, r in gaps[side] or {} do
				for _, s in { r[1], r[2] } do
					local x = if closed and total > 0 then s % total else s
					if x > 0 and x < total then
						table.insert(marks, x)
					end
				end
			end
		end
		table.sort(marks)
		local ranges = {}
		for i = 1, #marks - 1 do
			local a, b = marks[i], marks[i + 1]
			if b - a > 1e-3 then
				local l, r = reach(-1, (a + b) / 2), reach(1, (a + b) / 2)
				if l < band(-1) - 1e-6 or r < band(1) - 1e-6 then
					table.insert(ranges, { a, b, string.format("%.4f|%.4f", l, r) })
				end
			end
		end
		return if #ranges > 0 then ranges else nil
	end
	local follow = next(roundAt) ~= nil or next(if closed then {} else pd.ends or {}) ~= nil
	for _, sg in segs do
		if sg.faces then
			follow = true
			break
		end
	end
	-- (and where it widens into added turn lanes: under their pavement too, see buildGenerated)
	for _, fl in (if flare then flare.flares else {}) do
		follow = follow or fl.bay ~= nil
	end
	if not follow then
		local lo, hi = -math.max(halfW + band(-1), 0.25), math.max(halfW + band(1), 0.25)
		local mid = (lo + hi) / 2
		local made = 0
		local cutRanges = cuts()
		if cutRanges then
			-- (in pieces, each out as far as it reaches there, the line's ends carrying on as it does)
			local poly, lift, _, _, at = offsetPath(path, segs, closed, roundAt, mid, halfW, hi - lo)
			for _, pc in splitLine(poly, lift, at, closed, total, "Solid", cutRanges) or {} do
				local l2, h2 = lo, hi
				local a, b = pc.style:match("^(.-)|(.-)$")
				if a and b then
					l2, h2 = -math.max(halfW + tonumber(a), 0.25), math.max(halfW + tonumber(b), 0.25)
				end
				local ends: any = nil
				if flush and not closed then
					ends = {}
					if (pc.poly[1] - poly[1]).Magnitude < 1e-3 then
						ends.flushStart, ends.followStart = flush.flushStart, flush.followStart
					end
					if (pc.poly[#pc.poly] - poly[#poly]).Magnitude < 1e-3 then
						ends.flushFinish, ends.followFinish = flush.flushFinish, flush.followFinish
					end
				end
				made += emitBarrier(parent, pf.template(l2 - mid, h2 - mid, rise), pc.poly, table.create(#pc.poly, 0), false,
					false, ends, base)
			end
		else
			-- along the centerline, or set out to its middle
			local line: { any } = if math.abs(mid) > 1e-6
				then (offsetPath(path, segs, closed, roundAt, mid, halfW, hi - lo))
				else table.clone(path)
			made = emitBarrier(parent, pf.template(lo - mid, hi - mid, rise), line, table.create(#line, 0), closed, false, flush, base)
		end
		-- where the road widens (see flare), a wedge each side out past the slab under what widens, its top in the slab's
		-- plane and its bottom a hair under the slab's
		if flare then
			local wedge, slab = pf.part("Wedge"), { base = pf.part(), tile = 0 }
			local top, thick = rise - T + base, rise + depth + 0.01
			for _, fl in flare.flares do
				for _, side in (if fl.delta and fl.delta > 0 and fl.pieces then { 1, -1 } else {}) do
					local function P(pc: any, t: number, l: number): any
						return pc.near + pc.into * (t - pc.tA) + pc.sg.r * (side * l) + pc.sg.u * top
					end
					flare.widen(fl.pieces, fl.delta, 0, fl.len, 0, halfW + band(side), side, function(pc: any, x0: number, x1: number, l0: number, l1: number)
						local mid = pc.sg.r * (side * (l0 + l1) / 2)
						made += emitStrip(parent, slab, pc.near + pc.into * (x0 - pc.tA) + mid, pc.near + pc.into * (x1 - pc.tA) + mid,
							l1 - l0, thick, top, "Platform", pc.sg.u)
					end, function(pc: any, f: any, p: any, q: any)
						made += emitRightWedge(parent, wedge, P(pc, f[1], f[2]), P(pc, p[1], p[2]), P(pc, q[1], q[2]), thick, "Platform")
					end)
				end
			end
		end
		-- where another road ends on an edge it stands in from, a strip along that edge reaches from inside it to a hair
		-- past the edge, under that road's end (and its corners), bridging to its platform; its bottom between theirs
		for _, side in { 1, -1 } do
			local mouths: any = opts.platformMouths and opts.platformMouths[side]
			local b = band(side)
			if mouths and #mouths > 0 and b < 0.02 then
				local poly, lift, _, _, at = offsetPath(path, segs, closed, roundAt, side * halfW, halfW, 0.05)
				local ranges = {}
				for _, r in mouths do
					table.insert(ranges, { r[1], r[2], "Solid" })
				end
				local strip = pf.template(b - 0.1, 0.06, platformRise(pf, base + 0.025))
				for _, pc in splitLine(poly, lift, at, closed, total, "Gap", ranges) or {} do
					made += emitBarrier(parent, strip, pc.poly, table.create(#pc.poly, 0), false, side < 0, nil, base + 0.025)
				end
			end
		end
		return made
	end

	-- the road's own pieces again, lowered by their thickness along their own up (each top on the road's bottom), and
	-- their bottoms Platform Depth further down (less the base)
	local height = math.max(depth - base, 0.05)
	local flatSrc = { base = pf.part(), tile = 0 }
	local wedge = pf.part("Wedge")
	local function lowered(t: any): (any, any, any)
		return lowerTriangle(t, T)
	end
	-- Copies lowered along their own up part under a fold that rises into the next piece (a valley), opening a slot
	-- that widens all the way down; so each triangle's copy grows across such an edge, to where the fold's bisector
	-- crosses its bottom (D under the road's top), meeting the next copy grown likewise, or (next to a piece whose copy
	-- doesn't grow: a box) on far enough to close the slot by itself. The road's tops in
	-- plan, to look across an edge for the next piece:
	local D = T + height + 0.01
	local tops: { any } = {}
	local function addTop(sg: any, pts: any, normal: any?, grows: boolean)
		local n = normal or (pts[2] - pts[1]):Cross(pts[3] - pts[1])
		if n.Magnitude > 1e-9 then
			local f = makeFace(sg, pts, pts[1], if n.Y < 0 then -n.Unit else n.Unit)
			if f then
				f.grows = grows
				table.insert(tops, f)
			end
		end
	end
	for _, sg in segs do
		if sg.tri then
			for _, t in sg.tri do
				addTop(sg, t, nil, true)
			end
		else
			local up, half = sg.u * sg.raise, sg.r * halfW
			local a, b = sg.a - sg.d * sg.e0 + up, sg.b + sg.d * sg.e1 + up
			addTop(sg, { a - half, b - half, b + half, a + half }, sg.u, false)
			-- (the wedges filling out a bend, and their copies, grow like triangles')
			for _, t in sg.fillers or {} do
				addTop(sg, t, nil, true)
			end
			for _, t in sg.fans or {} do
				addTop(sg, t, nil, true)
			end
		end
	end
	-- the highest top over plan point q within 0.5 of height y, and whether its copy grows
	local function topNear(q: any, y: number): (number?, boolean)
		local best: number?, grows = nil, false
		for _, f in tops do
			if q.X >= f.x0 - 1e-6 and q.X <= f.x1 + 1e-6 and q.Z >= f.z0 - 1e-6 and q.Z <= f.z1 + 1e-6
				and faceOutside(f, q.X, q.Z) <= 1e-6
			then
				local h = faceY(f, q.X, q.Z)
				if math.abs(h - y) <= 0.5 and (best == nil or h > best) then
					best, grows = h, f.grows
				end
			end
		end
		return best, grows
	end
	local function grown(t: any): any
		local n = (t[2] - t[1]):Cross(t[3] - t[1])
		if n.Magnitude < 1e-9 then
			return t
		end
		n = n.Unit
		-- edge k runs between the corners other than k; out[k] points across it, away from corner k
		local by, out, dirs = { 0, 0, 0 }, {}, {}
		local grows = false
		for k = 1, 3 do
			local p, q = t[k % 3 + 1], t[(k + 1) % 3 + 1]
			local dir = q - p
			dirs[k] = if dir.Magnitude > 1e-9 then dir.Unit else Vector3.zero
			local o = dirs[k]:Cross(n)
			out[k] = if o:Dot(t[k] - p) > 0 then -o else o
			if dir.Magnitude > 1e-4 then
				local mid = (p + q) / 2
				local slope, nextGrows = 0, false
				for _, step in { 0.05, 0.3 } do
					local x = mid + out[k] * step
					local h, g = topNear(x, x.Y)
					if not h then
						-- (right across it: the road's edge)
						break
					end
					if step == 0.05 then
						nextGrows = g
					end
					slope = math.max(slope, (h - x.Y) / step)
				end
				if slope > 1e-4 then
					local bend = math.atan(slope)
					by[k] = math.min(if nextGrows then D * math.tan(bend / 2) else 1.1 * D * math.sin(bend), D) + 0.005
					grows = true
				end
			end
		end
		if not grows then
			return t
		end
		-- each corner where the lines of its two edges, moved out, meet (a very sharp one kept near)
		local cap = 4 * math.max(by[1], by[2], by[3])
		local res = table.create(3)
		for k = 1, 3 do
			local i, j = k % 3 + 1, (k + 1) % 3 + 1
			local pi, pj = t[(i % 3) + 1] + out[i] * by[i], t[(j % 3) + 1] + out[j] * by[j]
			local c = dirs[i]:Cross(dirs[j])
			local den = c:Dot(c)
			local v = t[k]
			if den > 1e-10 then
				v = pi + dirs[i] * ((pj - pi):Cross(dirs[j]):Dot(c) / den)
			end
			local move = v - t[k]
			res[k] = if move.Magnitude > cap then t[k] + move.Unit * cap else v
		end
		return res
	end
	local made = 0
	-- (neighbouring triangles' bottoms overlap a little under a fold that rises: every other one reaches a hair
	-- deeper, so they cross clear of where they overlap instead of flickering there)
	local odd = false
	local function deep(): number
		odd = not odd
		return height + (if odd then 0.01 else 0)
	end
	-- How far box piece i's copy runs on past its end (atEnd) or start: as the road's own, except at a dip straight on in
	-- plan, where those only close the road's own thickness under the joint (see dipReach). Its copy reaches T + height
	-- under the road's top, and closes all of that: with the next piece's copy, both running on, where that is a box
	-- too; by itself where the next is triangles (which can't run on).
	local segCount, nPath = #segs, #path
	local function onward(i: number, atEnd: boolean): number
		local sg = segs[i]
		local own: number = if atEnd then sg.e1 else sg.e0
		local j: number? = if atEnd
			then (if i < segCount then i + 1 elseif closed then 1 else nil)
			else (if i > 1 then i - 1 elseif closed then segCount else nil)
		if not j or math.abs(pd.turn[if atEnd then i % nPath + 1 else i] or 0) >= 1e-3 then
			return own
		end
		local s1: any, s2: any = if atEnd then sg else segs[j], if atEnd then segs[j] else sg
		if s2.d.Y <= s1.d.Y + 1e-6 then
			return own
		end
		local bend = math.acos(math.clamp(s1.d:Dot(s2.d), -1, 1))
		local D = T + height + 0.01
		return math.max(own, if segs[j].tri then 1.1 * D * math.sin(bend) else D * math.tan(bend / 2))
	end
	for i, sg in segs do
		if sg.tri then
			for _, t in sg.tri do
				local a, b, c = lowered(grown(t))
				made += emitTriangle(parent, wedge, a, b, c, deep(), "Platform")
			end
		else
			made += emitStrip(parent, flatSrc, sg.a - sg.d * onward(i, false), sg.b + sg.d * onward(i, true), S.Width, height,
				sg.raise - T, "Platform")
			for _, t in sg.fillers or {} do
				local a, b, c = lowered(grown(t))
				made += emitRightWedge(parent, wedge, a, b, c, deep(), "Platform")
			end
			for _, t in sg.fans or {} do
				local a, b, c = lowered(grown(t))
				made += emitTriangle(parent, wedge, a, b, c, deep(), "Platform")
			end
		end
	end
	for _, t in if flare then flare.tris else {} do
		local a, b, c = lowered(t)
		made += emitRightWedge(parent, wedge, a, b, c, deep(), "Platform")
	end
	for _, c in corners do
		local p = pf.part("Cylinder")
		p.Size = Vector3.new(height, S.Width, S.Width)
		local side = (c.r - c.u * c.r:Dot(c.u)).Unit
		-- (right under the road's corner cylinder)
		local top = c.top - T
		p.CFrame = CFrame.fromMatrix(c.pos + c.u * (top - height / 2), c.u, side)
		p.Parent = parent
		made += 1
	end
	-- out under a sidewalk and the overhang: a strip along each edge (flush with a sidewalk's outer side, a hair in from
	-- it, so the two don't lie in one plane), reaching in under the road a little too (where the road's pieces lean
	-- across on a climbing bend, its edge leans with them, off the strip's straight side), its bottom a hair over the
	-- copies' so they never lie in one plane
	for _, side in { 1, -1 } do
		local walk = if walkOn(side) then S.SidewalkWidth else 0
		local w = walk + (if walk > 0 and math.abs(S.PlatformOverhang) < 0.05 then -0.05 else S.PlatformOverhang)
		if w > 0.05 then
			local edge, edgeLift, _, _, at = offsetPath(path, segs, closed, roundAt, side * halfW, halfW, 0.05)
			local joins: any = flush
			if flare then
				-- (out with the road's edge where it widens: cut along the joint where the other road has a platform too)
				local _, heads = flare.taper(edge, edgeLift, at, nil, function(fl: any): (number, boolean)
					if fl.bay then
						return side * fl.bay.w[side], false
					end
					return side * fl.delta, fl.m.platform == true
				end)
				if flush and (heads.start or heads.finish) then
					joins = table.clone(flush)
					joins.start = if flush.flushStart then heads.start else nil
					joins.finish = if flush.flushFinish then heads.finish else nil
				end
			end
			local under = math.min(1, halfW / 2)
			-- (where a ramp leaves or joins it, no further out than the range there says: see cuts)
			local ranges: { any } = {}
			for _, r in (opts.platformGaps and opts.platformGaps[side]) or {} do
				table.insert(ranges, { r[1], r[2], string.format("%.4f", math.min(r.out or -0.05, w)) })
			end
			local pieces = if #ranges > 0 then splitLine(edge, edgeLift, at, closed, total, "Solid", ranges) else nil
			if pieces then
				for _, pc in pieces do
					local w2 = if pc.style == "Solid" then w else tonumber(pc.style) or w
					if w2 > 0.05 then
						made += emitBarrier(parent, pf.edge(w2, platformRise(pf, base + 0.005), under), pc.poly,
							table.create(#pc.poly, 0), false, side < 0, nil, base + 0.005)
					end
				end
			else
				made += emitBarrier(parent, pf.edge(w, platformRise(pf, base + 0.005), under), edge, table.create(#edge, 0), closed,
					side < 0, joins, base + 0.005)
			end
		end
	end
	return made
end

-- Roundabouts: a ring road (rec.roundabout) round a central island, one way, its traffic going round it counterclockwise
-- seen from above (keeping right, round to the right of the island). Its waypoints are a regular polygon at one height;
-- roads crossing it or ending on it join it as entries (see roadJunctions), each a T on its outside.
local Ring: any = {}

-- The polygon `off` studs out to the right (the outside of a loop running counterclockwise) of a closed path's pieces,
-- its corners on the bisector of each bend (as the road's own edge runs round them).
function Ring.outline(path: any, segs: any, off: number): { any }
	local n = #segs
	local poly = table.create(n)
	for v = 1, n do
		local a, b = segs[if v > 1 then v - 1 else n], segs[v]
		local rb = Vector3.new(b.r.X, 0, b.r.Z).Unit
		local m = Vector3.new(a.r.X + b.r.X, 0, a.r.Z + b.r.Z)
		m = if m.Magnitude > 1e-6 then m.Unit else rb
		poly[v] = path[v] + m * (off / math.max(m:Dot(rb), 0.2))
	end
	return poly
end

-- Paves convex polygon poly (its corners at one height, in order) with strips along X between the heights in Z its
-- corners lie at: in each, a box (one box over strips running on as wide) and a right wedge each side for the edges
-- slanting across it, `thickness` deep below the polygon (boxes from boxSrc, see emitStrip; wedges cloned from
-- wedgeBase). Returns the parts made.
function Ring.pave(parent: any, boxSrc: any, wedgeBase: any, poly: { any }, thickness: number, name: string): number
	local y = poly[1].Y
	local zs = {}
	for _, p in poly do
		table.insert(zs, p.Z)
	end
	table.sort(zs)
	local levels = {}
	for _, z in zs do
		if #levels == 0 or z - levels[#levels] > 1e-3 then
			table.insert(levels, z)
		end
	end
	-- (where it runs across at z: from x = lo to hi)
	local function span(z: number): (number, number)
		local lo, hi = math.huge, -math.huge
		for i, a in poly do
			local b = poly[i % #poly + 1]
			local dz = b.Z - a.Z
			if math.abs(a.Z - z) <= 1e-3 then
				lo, hi = math.min(lo, a.X), math.max(hi, a.X)
			elseif math.abs(dz) > 1e-9 and (a.Z - z) * (b.Z - z) < 0 then
				local x = a.X + (b.X - a.X) * (z - a.Z) / dz
				lo, hi = math.min(lo, x), math.max(hi, x)
			end
		end
		return lo, hi
	end
	local function P(x: number, z: number): any
		return Vector3.new(x, y, z)
	end
	local made = 0
	-- (a box running on over strips where the polygon is as wide, as across its middle when a corner lies there)
	local box: any = nil
	local function flush()
		if box then
			made += emitStrip(parent, boxSrc, P(box[1], (box[3] + box[4]) / 2), P(box[2], (box[3] + box[4]) / 2), box[4] - box[3],
				thickness, 0, name)
			box = nil
		end
	end
	for i = 1, #levels - 1 do
		local z0, z1 = levels[i], levels[i + 1]
		local l0, r0 = span(z0)
		local l1, r1 = span(z1)
		local bl, br = math.max(l0, l1), math.min(r0, r1)
		if br - bl > 1e-3 then
			if box and math.abs(box[1] - bl) < 1e-4 and math.abs(box[2] - br) < 1e-4 and math.abs(box[4] - z0) < 1e-4 then
				box[4] = z1
			else
				flush()
				box = { bl, br, z0, z1 }
			end
		else
			flush()
		end
		if math.abs(l0 - l1) > 1e-3 then
			made += if l0 < l1
				then emitRightWedge(parent, wedgeBase, P(bl, z0), P(l0, z0), P(bl, z1), thickness, name)
				else emitRightWedge(parent, wedgeBase, P(bl, z1), P(l1, z1), P(bl, z0), thickness, name)
		end
		if math.abs(r0 - r1) > 1e-3 then
			made += if r0 > r1
				then emitRightWedge(parent, wedgeBase, P(br, z0), P(r0, z0), P(br, z1), thickness, name)
				else emitRightWedge(parent, wedgeBase, P(br, z1), P(r1, z1), P(br, z0), thickness, name)
		end
	end
	flush()
	return made
end

-- opts (all optional): levelBias = whole LEVEL_STEPs to raise every piece by and levelSign = which way overlapping
-- boxes alternate (-1: a ramp's go under), follow / clip = joints lying on another surface / trimmed at its edge (see
-- roadSurface),
-- lineRanges[side] / barrierGaps[side] / shoulderGaps[side] / sidewalkGaps[side] = ranges (see splitLine) restyling
-- the edge line / leaving out the edge barrier / emergency lane / sidewalk on that side (1 = right, -1 = left) for
-- ramp openings and intersections, coreRanges / medianGaps = ranges for the other lines / the median barrier (across
-- an intersection), noMarkings / noBarriers / noShoulders / noSidewalks / noPlatform to leave those out, platformBase /
-- platformMouths = where the platform rises and bridges to another road's (see emitPlatform), linkStart / linkFinish =
-- that open end carries on into another road, end to end (see resolveLinks): everything along the road runs right to it
-- (linkLevels = the heights of the pieces there when the road is laid out whole, for a stretch of it: see roadSurface;
-- followStart / followFinish = this road carries on from that one there, see emitBarrier), bays / midBays = added turn
-- lanes at an end / before a junction it runs through, bayLines / turnRanges = their lines (see buildJoined),
-- bikeRanges[side] = ranges restyling a bike lane's paint after its gaps (shoulderGaps): Dotted, in dashes where
-- traffic crosses it, bikeOuter[side] = where a line runs along its outer side (across a road's mouth), bikePast[side] =
-- where one runs just past that side (a bike pocket's, where traffic weaves across it), and bikeLineGaps[side] = where
-- its own line past an emergency lane (see laneLayout) opens besides (marks across it); the lines beside its dashed
-- paint dash beside its dashes.
-- ring: the road is a roundabout's ring (bike symbols in each stretch of its bike lane between the roads coming in).
-- Returns the model, part counts, and { roundAt, total = centerline length, layout }.
local function buildGenerated(pd: any, src: any, opts: any): (any, any, any)
	opts = opts or {}
	local W, T, lw = S.Width, S.Thickness, S.LineWidth
	local halfW = W / 2
	local path, closed, segs = pd.path, pd.closed, pd.segs
	local bias = (opts.levelBias or 0) * LEVEL_STEP
	if opts.linkStart or opts.linkFinish then
		-- (a stretch ending where the road meets another end to end, its piece there at the height the road laid out whole
		-- gives it: see roadSurface)
		pd.joined = { start = opts.linkStart == true, finish = opts.linkFinish == true, levels = opts.linkLevels }
	end
	local roundAt, corners = roadSurface(pd, halfW, bias, opts.levelSign, opts.follow, opts.clip)

	local model = Instance.new("Model")
	model.Name = "Road"
	local stats = { surface = 0, corner = 0, marking = 0, barrier = 0, shoulder = 0, sidewalk = 0, platform = 0, bike = 0 }

	if opts.slab and closed then
		-- a roundabout's ring (see Ring): paved all across out to its outer edge (its island stands on that), fewer parts
		-- than its pieces; its platform likewise, under it and out under a sidewalk and the overhang
		stats.surface += Ring.pave(model, src.road, src.wedge, Ring.outline(path, segs, halfW), T, "Road")
		if src.platform and not opts.noPlatform then
			local pf = src.platform
			local band = (if S.RightSidewalk then S.SidewalkWidth else 0) + math.max(S.PlatformOverhang, 0)
			local poly = Ring.outline(path, segs, halfW + band)
			for k, q in poly do
				poly[k] = q - Vector3.new(0, T, 0)
			end
			stats.platform += Ring.pave(model, { base = pf.part(), tile = 0 }, pf.part("Wedge"), poly, math.max(S.PlatformDepth, 0.05),
				"Platform")
		end
		opts = table.clone(opts)
		opts.noPlatform = true
		corners = {}
	end
	for _, sg in (if opts.slab and closed then {} else segs) do
		if sg.tri then
			for _, t in sg.tri do
				stats.surface += emitTriangle(model, src.wedge, t[1], t[2], t[3], T, "Road")
			end
		else
			stats.surface += emitStrip(model, src.road, sg.a - sg.d * sg.e0, sg.b + sg.d * sg.e1, W, T, sg.raise, "Road")
			for _, t in sg.fillers or {} do
				stats.surface += emitRightWedge(model, src.wedge, t[1], t[2], t[3], T, "Road")
			end
			for _, t in sg.fans or {} do
				stats.surface += emitTriangle(model, src.wedge, t[1], t[2], t[3], T, "Road")
			end
		end
	end

	for _, c in corners do
		local p = src.corner:Clone()
		p.Size = Vector3.new(T, W, W)
		local side = (c.r - c.u * c.r:Dot(c.u)).Unit
		-- (a level under the pieces reaching over it, see roadSurface)
		local top = c.top
		p.CFrame = CFrame.fromMatrix(c.pos + c.u * (top - T / 2), c.u, side)
		p.Parent = model
		stats.corner += 1
	end

	local total = 0
	for _, sg in segs do
		total += sg.len
	end
	-- The pieces a flare (fl: from fl.at on piece fl.i, along fl.into) widens along, as far as `need` studs from fl.at:
	-- { sg, near (where it starts on that piece), into, tA / tB (studs from fl.at along the road at its ends), joint (with
	-- the next: tau = tan of half its turn, sign = the turn's, see pd.turn) }, a piece running straight on at the same
	-- height taken in, on to where the road ends, bends sharply (for what widens by up to `wide` round it) or isn't a box;
	-- and how far they reach (need at most).
	local function flarePieces(fl: any, need: number, wide: number): ({ any }, number)
		local n = #segs
		local step = if fl.into:Dot(fl.sg.d) > 0 then 1 else -1
		local i, sg = fl.i, fl.sg
		local tB = if step > 0 then (sg.b - fl.at):Dot(sg.d) else (fl.at - sg.a):Dot(sg.d)
		local list: { any } = { { sg = sg, near = fl.at, into = sg.d * step, tA = 0, tB = tB } }
		local own = tB
		for _ = 1, n - 1 do
			if tB >= need then
				break
			end
			local j, v = i + step, if step > 0 then i + 1 else i
			if closed then
				j, v = (j - 1) % n + 1, (v - 1) % n + 1
			elseif j < 1 or j > n then
				break
			end
			local nxt = segs[j]
			local phi = pd.turn[v] or 0
			local last = list[#list]
			if math.abs(phi) < 1e-4 and nxt.d:Dot(sg.d) > 1 - 1e-9 and nxt.raise == sg.raise and not (nxt.tri or nxt.faces) then
				-- (straight on: one piece)
				last.tB += nxt.len
				own += nxt.len
			else
				-- (each piece cut back to the bend's bisector across what widens: no more than 0.45 of it at either end)
				local tau = math.tan(math.abs(phi) / 2)
				local reach = (halfW + wide) * tau / math.max(nxt.flat or 1, 0.2)
				if nxt.tri or nxt.faces or roundAt[v] or math.abs(phi) > math.rad(45) or reach > 0.45 * math.min(own, nxt.len) then
					break
				end
				last.joint = { tau = tau, sign = phi }
				list[#list + 1] = { sg = nxt, near = if step > 0 then nxt.a else nxt.b, into = nxt.d * step, tA = tB, tB = tB + nxt.len }
				own = nxt.len
			end
			i, sg = j, nxt
			tB += nxt.len
		end
		return list, math.min(tB, need)
	end
	-- Lays what a flare widens the road by on `side` (1: its right), out past `base` studs from the centerline, along its
	-- pieces (see flarePieces): w(t) wide t studs along from fl.at, w up to hold and narrowing to nothing over len past
	-- that, from t0 on. On each piece a box as wide as its narrower end and a right wedge for the rest, meeting the next
	-- piece's along the bisector of the bend between them (as the road's own do on the flat, see roadSurface): a wedge
	-- fills each box out to it, and where it narrows from a bend, the rest is two wedges. box(pc, x0, x1, l0, l1) and
	-- wedge(pc, f, p, q) (points { t, l }: studs along, out from the centerline; right angle at f) make the parts in piece
	-- pc's plane.
	local function widenAlong(pieces: { any }, w: number, hold: number, len: number, t0: number, base: number, side: number, box: any, wedge: any)
		local zoneEnd = hold + len
		local function width(t: number): number
			if t <= hold then
				return w
			end
			return if len > 1e-6 then w * math.max(0, 1 - (t - hold) / len) else 0
		end
		-- (a triangle as two right ones, split at the foot of its altitude onto its longest side)
		local function triangle(pc: any, a: any, b: any, c: any)
			local function d2(p: any, q: any): number
				return (p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2
			end
			local ab, bc, ca = d2(a, b), d2(b, c), d2(c, a)
			if ab >= bc and ab >= ca then
				a, b, c = c, a, b
			elseif ca >= bc and ca >= ab then
				a, b, c = b, c, a
			end
			local sx, sl = c[1] - b[1], c[2] - b[2]
			local len2 = sx * sx + sl * sl
			if len2 > 1e-9 then
				local u = math.clamp(((a[1] - b[1]) * sx + (a[2] - b[2]) * sl) / len2, 0, 1)
				local f = { b[1] + sx * u, b[2] + sl * u }
				wedge(pc, f, a, b)
				wedge(pc, f, a, c)
			end
		end
		for k, pc in pieces do
			-- (the first from t0 even short of where it starts: an end cut at a slant reaches back past its square end)
			local a, b = if k == 1 then t0 else math.max(pc.tA, t0), math.min(pc.tB, zoneEnd)
			if b - a > 1e-3 then
				local flat = math.max(pc.sg.flat or 1, 0.2)
				local cuts = { a }
				if hold > a + 1e-3 and hold < b - 1e-3 then
					table.insert(cuts, hold)
				end
				table.insert(cuts, b)
				for c = 1, #cuts - 1 do
					local ta, tb = cuts[c], cuts[c + 1]
					local wa, wb = width(ta), width(tb)
					local jA = if c == 1 and k > 1 and ta <= pc.tA + 1e-6 then pieces[k - 1].joint else nil
					local jB = if c == #cuts - 1 and tb >= pc.tB - 1e-6 then pc.joint else nil
					local tauA, tauB = if jA then jA.tau / flat else 0, if jB then jB.tau / flat else 0
					local outA, outB = jA ~= nil and side * jA.sign > 0, jB ~= nil and side * jB.sign > 0
					local ha, hb = base + wa, base + wb
					-- (the bisector at l studs out lies from the bend's square line: behind it at a piece's start on the
					-- bend's outside, ahead of it inside; the other way round at its end)
					local xa = ta + (if not jA then 0 elseif outA then -base * tauA else hb * tauA)
					local xb = tb + (if not jB then 0 elseif outB then base * tauB else -hb * tauB)
					if wb > 1e-3 then
						if xb - xa > 1e-3 then
							box(pc, xa, xb, base, hb)
						end
						if jA then
							if outA then
								wedge(pc, { xa, hb }, { xa, base }, { ta - hb * tauA, hb })
							else
								wedge(pc, { xa, base }, { xa, hb }, { ta + base * tauA, base })
							end
						end
						if jB then
							if outB then
								wedge(pc, { xb, hb }, { xb, base }, { tb + hb * tauB, hb })
							else
								wedge(pc, { xb, base }, { xb, hb }, { tb - base * tauB, base })
							end
						end
					end
					if wa - wb > 1e-3 then
						local xB = tb + (if not jB then 0 elseif outB then hb * tauB else -hb * tauB)
						if not jA then
							wedge(pc, { ta, hb }, { ta, ha }, { xB, hb })
						elseif outA then
							triangle(pc, { ta - ha * tauA, ha }, { ta - hb * tauA, hb }, { xB, hb })
						else
							local xA = ta + ha * tauA
							wedge(pc, { xA, hb }, { xA, ha }, { xB, hb })
							wedge(pc, { xA, hb }, { ta + hb * tauA, hb }, { xA, ha })
						end
					end
				end
			end
		end
	end
	-- A flare's full width and its taper (hold, len) made to end right on a bend they'd end just short of or past (its
	-- bisector crossing near where they do, see widenAlong: the bit of taper between would turn in at a slant several
	-- times its own), for what widens by up to w.
	local function settleFlare(pieces: { any }, w: number, hold: number, len: number): (number, number)
		for _, pc in pieces do
			local jt = pc.joint
			if jt then
				local reach = 3 * (halfW + w) * jt.tau / math.max(pc.sg.flat or 1, 0.2) + 0.5
				if hold > 1e-6 and math.abs(hold - pc.tB) < reach then
					hold = pc.tB
				end
				if math.abs(hold + len - pc.tB) < reach and pc.tB > hold + 1e-3 then
					len = pc.tB - hold
				end
			end
		end
		return hold, len
	end
	-- Where it carries on end to end into a wider road (opts.merge, see buildNetwork), it widens to meet it: from that
	-- road's edge at the joint back to its own edge Merge Taper studs along per stud wider, within its end piece (clear of
	-- the bend at its other end, on the inside) where that's long enough, else on round its bends (up to half its length),
	-- and what runs along it moves out with its edges (see taper).
	local flares: any, flareTris: { any } = {}, {}
	if opts.merge and not closed and S.MergeTaper > 0 then
		local reach = halfW + (if S.LeftSidewalk or S.RightSidewalk then S.SidewalkWidth else 0) + 2
		for _, e in { "start", "finish" } do
			local first = e == "start"
			local m: any = opts.merge[e]
			local sg = if first then segs[1] else segs[#segs]
			local delta = if m and (if first then opts.linkStart else opts.linkFinish) then m.W / 2 - halfW else 0
			if delta > 0.05 and not (sg.tri or sg.faces) then
				local fl: any = {
					delta = delta, sg = sg, i = if first then 1 else #segs, m = m, at = if first then sg.a else sg.b,
					into = if first then sg.d else -sg.d,
				}
				local turn = math.abs(pd.turn[if first then 2 else #path - 1] or 0)
				local room = sg.len - (reach + delta) * math.tan(math.min(turn, 2.8) / 2) - 1
				if #segs == 1 then
					room = math.min(room, sg.len / 2 - 0.5)
				end
				local want = S.MergeTaper * delta
				local len = math.min(want, room)
				if want > room + 1e-6 then
					local pieces, far = flarePieces(fl, math.min(want, total / 2 - 0.5), delta)
					if #pieces > 1 then
						len = math.max(far, len)
					end
				end
				fl.pieces = flarePieces(fl, len + 4, delta)
				local _, settled = settleFlare(fl.pieces, delta, 0, len)
				fl.len = settled
				if settled >= 1 then
					flares[e] = fl
				end
			end
		end
	end
	-- Added turn lanes at a junction end (opts.bays, see buildJoined): it widens each side by w over hold from its end
	-- (a box, and a wedge where its end is cut at a slant), narrowing back over a taper before that, what runs along it
	-- moving out with its edges (see taper)
	for e, bay in (if closed then {} else opts.bays or {}) do
		local first = e == "start"
		local sg = if first then segs[1] else segs[#segs]
		flares[e] = {
			bay = bay, sg = sg, i = if first then 1 else #segs, at = if first then sg.a else sg.b, into = if first then sg.d else -sg.d,
			cut = if first then sg.startCut else sg.endCut,
		}
	end
	-- and before a junction it runs through (opts.midBays, see buildJoined): the same, from s (the bay's end each side
	-- along the other road's edge, bay.cuts[side] back from there), running back toward `toward` (1: along the road) on the
	-- straight, level piece it lies on (flareKeys: every flare's key, in order)
	local flareKeys = { "start", "finish" }
	for k, mb in opts.midBays or {} do
		local i, from = 1, 0
		while i < #segs and from + segs[i].len <= mb.s + mb.toward * 0.01 do
			from += segs[i].len
			i += 1
		end
		local sg = segs[i]
		if sg and not (sg.tri or sg.faces) then
			local key = "mid" .. k
			flares[key] = { bay = mb.bay, sg = sg, i = i, at = sg.a + sg.d * (mb.s - from), into = sg.d * mb.toward, toward = mb.toward }
			table.insert(flareKeys, key)
		end
	end
	-- (a bay round the road's bends: its full width ending at a bend it would end just short of or past, inside it, see
	-- widenAlong; and no further than the road's pieces go on round its bends, its taper shortened first)
	for _, fl in flares do
		if fl.bay then
			local need, wide = 0, 0
			for _, side in { 1, -1 } do
				if fl.bay.w[side] > 0.05 then
					need = math.max(need, fl.bay.hold[side] + fl.bay.lens[side])
					wide = math.max(wide, fl.bay.w[side])
				end
			end
			local pieces, far = flarePieces(fl, need + 4, wide)
			fl.pieces = pieces
			for _, side in { 1, -1 } do
				local w = fl.bay.w[side]
				if w > 0.05 then
					local hold, len = fl.bay.hold[side], fl.bay.lens[side]
					if hold + len > far then
						len = math.max(far - hold, math.min(w, far))
						hold = math.min(hold, far - len)
					end
					hold, len = settleFlare(pieces, w, hold, len)
					fl.bay.hold[side], fl.bay.lens[side] = hold, math.max(math.min(len, far - hold), 0)
				end
			end
		end
	end
	for _, fl in flares do
		local sg = fl.sg
		local function P(pc: any, t: number, l: number): any
			return pc.near + pc.into * (t - pc.tA) + pc.sg.r * l + pc.sg.u * pc.sg.raise
		end
		for _, side in { 1, -1 } do
			local w, hold, len, t0 = 0, 0, 0, 0
			if fl.bay then
				w, hold, len = fl.bay.w[side], fl.bay.hold[side], fl.bay.lens[side]
			else
				w, len = fl.delta, fl.len
			end
			if w > 0.05 then
				if fl.bay then
					-- (how far in from the end, along into, that end lies l studs right: cut along the other road's edge)
					local cut: any = if fl.into:Dot(sg.d) > 0 then sg.startCut else sg.endCut
					local intoF, rF = Vector3.new(fl.into.X, 0, fl.into.Z), Vector3.new(sg.r.X, 0, sg.r.Z)
					local function tEnd(l: number): number
						if not cut then
							return 0
						end
						local across = Vector3.new(-cut.Z, 0, cut.X)
						local den = intoF:Dot(across)
						return if math.abs(den) > 1e-6 then -l * rF:Dot(across) / den else 0
					end
					local l1, l2 = side * halfW, side * (halfW + w)
					local t1, t2 = tEnd(l1), tEnd(l2)
					if fl.bay.cuts then
						-- (before a junction it runs through: from where its end meets the road's edge, l1, to the widened one)
						t1, t2 = fl.bay.cuts[side][1], fl.bay.cuts[side][2]
					end
					t0 = math.max(t1, t2)
					if math.abs(t1 - t2) > 1e-3 then
						-- (on the piece it lies along: round a bend, not necessarily the first)
						local pc = fl.pieces[1]
						for _, q in fl.pieces do
							if q.tA <= (t1 + t2) / 2 then
								pc = q
							end
						end
						local t = if t1 < t2 then { P(pc, t2, l1), P(pc, t1, l1), P(pc, t2, l2) } else { P(pc, t1, l2), P(pc, t2, l2), P(pc, t1, l1) }
						stats.surface += emitRightWedge(model, src.wedge, t[1], t[2], t[3], T, "Road")
						table.insert(flareTris, t)
					end
				end
				widenAlong(fl.pieces, w, hold, len, t0, halfW, side, function(pc: any, x0: number, x1: number, l0: number, l1: number)
					local mid = pc.sg.r * (side * (l0 + l1) / 2)
					stats.surface += emitStrip(model, src.road, pc.near + pc.into * (x0 - pc.tA) + mid,
						pc.near + pc.into * (x1 - pc.tA) + mid, l1 - l0, T, pc.sg.raise, "Road", pc.sg.u)
					-- (the platform's: as triangles, see emitPlatform)
					table.insert(flareTris, { P(pc, x0, side * l0), P(pc, x0, side * l1), P(pc, x1, side * l0) })
					table.insert(flareTris, { P(pc, x1, side * l1), P(pc, x1, side * l0), P(pc, x0, side * l1) })
				end, function(pc: any, f: any, p: any, q: any)
					local t = { P(pc, f[1], side * f[2]), P(pc, p[1], side * p[2]), P(pc, q[1], side * q[2]) }
					stats.surface += emitRightWedge(model, src.wedge, t[1], t[2], t[3], T, "Road")
					table.insert(flareTris, t)
				end)
			end
		end
	end
	-- Moves a line from offsetPath (poly, lift, at as it gives them) out with the flares: its end point shift(fl) studs
	-- right, back onto its own line at the flare's length (its points before that in proportion: one slid back from a
	-- bend, see offsetPath), where it gets a point; by a bay, all the way out over its hold from the road's end, then
	-- back in over its taper (a point where each starts). shift's second result: the other road
	-- has the same strip there, so the end gets the heading to give emitBarrier's joins (start / finish) for cutting it
	-- along the joint. half (optional) = half the line's width: where its square end now crosses the joint at a slant,
	-- it is pulled back clear of it (clear of the other road's line), or with the other road's same strip there, run on
	-- to close it (the strip's then raised a hair over that one). Returns the chordDip for the new points and those
	-- headings.
	-- Moves point k of a line (s along the centerline) sideways by d studs: along the road's right there (the bisector at
	-- a joint, as offsetPath sets a line's points), as far above the surface as before.
	local cumLen: { number } = table.create(#segs + 1, 0)
	for i, sg in segs do
		cumLen[i + 1] = cumLen[i] + sg.len
	end
	local function nudge(poly: any, k: number, s: number, d: number)
		local n = #segs
		if closed then
			s %= total
		end
		local i = 1
		while i < n and cumLen[i + 1] <= s - 1e-6 do
			i += 1
		end
		local sg = segs[i]
		local r = sg.r
		local other = if math.abs(s - cumLen[i]) < 1e-3 and (i > 1 or closed) then segs[if i > 1 then i - 1 else n]
			elseif math.abs(s - cumLen[i + 1]) < 1e-3 and (i < n or closed) then segs[if i < n then i + 1 else 1]
			else nil
		if other then
			local mid = sg.r + other.r
			if mid:Dot(sg.r) > 0.25 then
				r = mid / mid:Dot(sg.r)
			end
		end
		local q = poly[k]
		local to = q + Vector3.new(r.X, 0, r.Z) * d
		poly[k] = Vector3.new(to.X, q.Y + pieceHeight(sg, to) - pieceHeight(sg, q), to.Z)
	end
	-- The bend (path vertex) point q of a line lies at, on its bisector (as offsetPath sets a line's points round a bend),
	-- near s along the road; or nil.
	local function bendAt(q: any, s: number): number?
		local n = #segs
		if closed then
			s %= total
		end
		local i = 1
		while i < n and cumLen[i + 1] <= s - 1e-6 do
			i += 1
		end
		for _, v in { i, i + 1 } do
			local a = if v > 1 then v - 1 elseif closed then n else nil
			local b = if v <= n then v elseif closed then 1 else nil
			if a and b and a ~= b and math.abs(pd.turn[if v > n then 1 else v] or 0) >= 1e-4 then
				local m = segs[a].r + segs[b].r
				local p = path[if v > n then 1 else v]
				local mf = Vector3.new(m.X, 0, m.Z)
				if mf.Magnitude > 1e-6 then
					local w = Vector3.new(q.X - p.X, 0, q.Z - p.Z)
					if math.abs(w:Cross(mf.Unit).Y) < 1e-3 and w.Magnitude < 4 * halfW + 40 then
						return v
					end
				end
			end
		end
		return nil
	end
	local function taper(poly: any, lift: any, at: any, chordDip: any, shift: any, half: number?): (any, any)
		local heads: any = {}
		if next(flares) == nil or #poly < 2 then
			return chordDip, heads
		end
		-- the point each one now is, for chordDip: lo as a chord's start, hi as its end
		local lo, hi = table.create(#poly), table.create(#poly)
		for k = 1, #poly do
			lo[k], hi[k] = k, k
		end
		local added = false
		for _, e in flareKeys do
			local fl = flares[e]
			local by: number?, cut: boolean? = nil, nil
			if fl then
				by, cut = shift(fl, e)
			end
			local side = if by and by > 0 then 1 else -1
			if fl and by and math.abs(by) > 1e-3 and (not fl.bay or fl.bay.lens[side] > 1e-3) then
				-- (a bay before a junction the road runs through: from a tip within the line, back toward fl.toward)
				local mid = fl.toward ~= nil
				local first = if mid then fl.toward > 0 else e == "start"
				local runs = at.runs
				-- where point k lies along the road: measured on the piece its run toward the tip lies beside (a point at the
				-- inside corner of a bend would sit off by its setback on the other)
				local function pos(k: number): number
					if runs and first and k > 1 and runs.to[k - 1] then
						return runs.to[k - 1]
					elseif runs and not first and k < #poly and runs.from[k] then
						return runs.from[k]
					end
					return at[k]
				end
				-- (a point at a bend goes by the bend: the road widens to just this much there, along its bisector)
				local function spot(k: number): number
					local s = pos(k)
					local v = bendAt(poly[k], s)
					return if v then cumLen[v] + (if closed and s - cumLen[v] > total / 2 then total else 0) else s
				end
				local step = if first then 1 else -1
				local hold = if fl.bay then fl.bay.hold[side] else 0
				local len = if fl.bay then fl.bay.lens[side] else fl.len
				-- (measured from the road's end on its centerline for a bay, its end being cut at a slant)
				local from = if fl.bay then fl.bay.endS else pos(if first then 1 else #poly)
				-- run r (from point r to r + 1) gets a point at s; returns its index (a mid-road bay's tip, tipAt, moving
				-- along with what is put in before it)
				local tipAt = math.huge
				local function insert(r: number, s: number): number
					local r0 = if runs and runs.from[r] then runs.from[r] else at[r]
					local r1 = if runs and runs.to[r] then runs.to[r] else at[r + 1]
					local t = if math.abs(r1 - r0) > 1e-6 then math.clamp((s - r0) / (r1 - r0), 0, 1) else 0.5
					local i = r + 1
					table.insert(poly, i, poly[r]:Lerp(poly[i], t))
					table.insert(lift, i, lift[r] + (lift[i] - lift[r]) * t)
					table.insert(at, i, s)
					table.insert(lo, i, lo[i - 1])
					table.insert(hi, i, hi[i])
					if runs then
						table.insert(runs.from, i, s)
						table.insert(runs.to, i - 1, s)
						table.insert(runs.lo, i, runs.lo[i - 1])
						table.insert(runs.hi, i, runs.hi[i - 1])
					end
					added = true
					if i <= tipAt then
						tipAt += 1
					end
					return i
				end
				-- the run crossing s (from the last point before it) gets a point there (unless a bend's point lies just there)
				local function cutAt(s: number)
					local m = #poly
					for k = 1, m do
						if math.abs(spot(k) - s) <= 0.05 and bendAt(poly[k], pos(k)) then
							return
						end
					end
					local tip = if mid then tipAt elseif first then 1 else m
					local function before(k: number): boolean
						return if first then pos(k) < s - 0.05 else pos(k) > s + 0.05
					end
					local last = tip
					while last + step >= 1 and last + step <= m and before(last + step) do
						last += step
					end
					local nextK = last + step
					if not (nextK >= 1 and nextK <= m and math.abs(pos(nextK) - s) > 0.05) then
						return
					end
					-- (run r, from point r to r + 1, crosses it)
					insert(math.min(last, nextK), s)
				end
				if mid then
					-- a point at its tip, and one just past it the other way, which stays where it is: the line there lies in
					-- the junction's gaps (see buildJoined)
					local function pointAt(s: number): number?
						for r = 1, #poly - 1 do
							if math.abs(at[r] - s) <= 0.05 then
								return r
							elseif (at[r] - s) * (at[r + 1] - s) < 0 and math.abs(at[r + 1] - s) > 0.05 then
								return insert(r, s)
							end
						end
						return if math.abs(at[#poly] - s) <= 0.05 then #poly else nil
					end
					pointAt(from - step * 0.1)
					local i = pointAt(from)
					if not i then
						continue
					end
					tipAt = i
				end
				for _, d in (if hold > 0.05 then { hold, hold + len } else { len }) do
					cutAt(if first then from + d else from - d)
				end
				-- the points it moves: from its end (tip) to the last before the taper's
				local m = #poly
				local tip = if mid then tipAt elseif first then 1 else m
				local k = tip
				while k >= 1 and k <= m and math.abs(pos(k) - from) < hold + len - 0.05 do
					local s = spot(k)
					nudge(poly, k, s, by * math.clamp(1 - (math.abs(s - from) - hold) / len, 0, 1))
					k += step
				end
				if mid then
					continue
				end
				if fl.bay and fl.cut then
					-- (its end, on the road's end cut along the other road's edge at a slant, slides along that instead, as
					-- far along the road as that lies where it now is)
					local cutF = Vector3.new(fl.cut.X, 0, fl.cut.Z)
					local rF = Vector3.new(fl.sg.r.X, 0, fl.sg.r.Z)
					local dF = Vector3.new(fl.sg.d.X, 0, fl.sg.d.Z)
					local across = if cutF.Magnitude > 1e-6 then cutF.Unit:Dot(rF) else 0
					if math.abs(across) > 0.05 and dF.Magnitude > 1e-6 then
						local slide = cutF.Unit * (by / across)
						poly[tip] += slide - fl.sg.r * by
						local moved = slide:Dot(dF.Unit)
						at[tip] += moved
						if runs and first and runs.from[1] then
							runs.from[1] += moved
						elseif runs and not first and runs.to[m - 1] then
							runs.to[m - 1] += moved
						end
					end
				end
				local nb = tip + step
				local v = poly[nb] - poly[tip]
				local way = fl.sg.d
				local ahead = math.abs(v:Dot(way))
				if half and ahead > 1e-6 then
					poly[tip] += v.Unit * ((if cut then -half else half) * math.abs(v:Dot(fl.sg.r)) / ahead)
				end
				if cut and v.Magnitude > 1e-6 then
					-- (the run's heading mirrored about the road's: their joint lies square across the road)
					local d = if first then v.Unit else -v.Unit
					heads[e] = way * (2 * d:Dot(way)) - d
				end
			end
		end
		local dip = chordDip
		if added and chordDip then
			dip = function(a: any, b: any, k1: number, k2: number): number
				return chordDip(a, b, lo[k1] or k1, hi[k2] or k2)
			end
		end
		return dip, heads
	end
	local bt = src.barrier
	local lines, layout = markingLines(bt and bt.width)
	-- this road's center lines (not a one-way road's left edge line in that color), as offsets from the middle of its lanes
	local ownCenters: { number } = {}
	for _, line in lines do
		if line[3] and not line[4] then
			table.insert(ownCenters, line[1] - layout.center)
		end
	end
	table.sort(ownCenters)
	-- Where its lines meet those of the road it carries on into end to end (m, as seen from this one: see buildNetwork),
	-- as offsets across it ({ edge = [side], center, median, centers (offsets from center), laneW? }): that road's, where
	-- it's wider (this one widens to meet it) or where it is the joint's own (m.fixed: half of a two-way road's end and
	-- the one-way roads carrying its halves on, see buildNetwork); else, the two as wide, the layout both bend their
	-- lines toward (each working it out the same): each edge line where the road whose edge line stands further in has
	-- it (clear of its barrier or emergency lane), the median and its lines where the road with the wider one has them.
	local function meeting(m: any): any
		local theirs: { number } = m.centers or {}
		if m.fixed or m.W / 2 - halfW > 0.05 then
			return { edge = m.edge, center = m.center, median = m.median, centers = theirs, laneW = m.laneW }
		end
		local J: any = { edge = { [1] = math.min(layout.innerR, m.edge[1]), [-1] = math.min(layout.innerL, m.edge[-1]) } }
		if math.abs(m.median - layout.median) <= 1e-3 then
			J.median = layout.median
			J.center = if layout.median > 1e-3 then (layout.center + m.center) / 2 else (J.edge[1] - J.edge[-1]) / 2
			J.centers = if #theirs > #ownCenters then theirs else ownCenters
		elseif m.median > layout.median then
			J.median, J.center, J.centers = m.median, m.center, theirs
		else
			J.median, J.center, J.centers = layout.median, layout.center, ownCenters
		end
		return J
	end
	for _, fl in flares do
		if fl.m and not fl.bay then
			fl.J = meeting(fl.m)
		end
	end
	-- Where line (see markingLines) lies at the joint a flare meets (fl.J, see meeting), less where it lies here: edge
	-- lines on its edge lines, center lines on its center lines (the outermost: a median's; a single one on the right
	-- one, a second line parting from it for the left: line.split), the others in the same lane from the middle (the
	-- lanes this road lacks end there).
	local function lineShift(line: any, fl: any): number
		-- (a bike lane's own line past an emergency lane moves with that lane: see bikeShift)
		if line.bike then
			return 0
		end
		local bay = fl.bay
		if bay then
			-- (by a bay: the edge lines out with the edges, the center lines and the lanes beyond them by as much as the
			-- middle moves, the lanes coming in by as much as they do: see buildJoined's bayShifts; a bike lane's line
			-- with the lanes beside it, the turn lanes added past the bike lane, a bike pocket (bay.pocket[side], see
			-- Plan2.bikePocket): not one past an emergency lane, nor one staying by the curb, which move out with the edge)
			local pocket = line[4] and (if line[4] > 0 then S.RightBikeLane else S.LeftBikeLane) and not layout.spans[line[4]].out
				and not (bay.pocket and bay.pocket[line[4]] == false)
			if line[4] and not pocket then
				return line[4] * bay.w[line[4]]
			elseif line[3] and not line[4] then
				return bay.centerBy
			elseif line[1] < bay.lo - 1e-3 then
				return -bay.w[-1]
			elseif line[1] > bay.hi + 1e-3 then
				return bay.w[1]
			end
			return bay.laneBy or 0
		end
		local J = fl.J
		if not J then
			return 0
		end
		if line.split then
			return if fl == flares[line.split] then J.center + J.centers[1] - line[1] else 0
		end
		if line[4] then
			return line[4] * J.edge[line[4]] - line[1]
		end
		local a = line[1] - layout.center
		local target
		if line[3] then
			local lo, hi = J.centers[1], J.centers[#J.centers]
			if not lo then
				target = J.center + a
			elseif layout.median > 1e-3 and J.median > 1e-3 then
				target = J.center + a * J.median / layout.median
			elseif #ownCenters == 1 then
				target = J.center + hi
			else
				target = J.center + (if a < 0 then lo else hi)
			end
		elseif math.abs(a) < 1e-6 then
			target = J.center
		else
			local side = if a >= 0 then 1 else -1
			-- (the lanes either side of its median, or all of them on a one-way road)
			local laneW = J.laneW
				or (if S.TwoWay
					then (J.edge[side] - side * J.center - J.median) / S.LanesPerDirection
					else (J.edge[1] + J.edge[-1]) / layout.lanes)
			target = J.center + side * (J.median + (math.abs(a) - layout.median) / layout.laneW * laneW)
		end
		if target > J.edge[1] - lw or target < lw - J.edge[-1] then
			return 0
		end
		return target - line[1]
	end
	-- How a bike lane on `side` (its paint, symbols and lines) moves where the road widens or meets another (see taper):
	-- beside the edge line, with the lanes beside it as that line does (see lineShift); past an emergency lane, out with
	-- the edge as that lane does. strip: and whether it runs on over the other road's there, which carries one on in the
	-- same place.
	local function bikeShift(side: number, strip: boolean?): (fl: any) -> (number, boolean)
		local out = layout.spans[side].out
		local edgeLine: any = { side * edgeLineAt(layout, side), "Solid", false, side }
		return function(fl: any): (number, boolean)
			local theirs = strip == true and not fl.bay and fl.m ~= nil and fl.m.bike ~= nil and fl.m.bike[side] == true
				and (fl.m.bikeOut ~= nil and fl.m.bikeOut[side] == true) == out
			if not out then
				return lineShift(edgeLine, fl), theirs
			elseif fl.bay then
				return side * fl.bay.w[side], false
			end
			return side * fl.delta, theirs
		end
	end
	-- Joined end to end to a road as wide whose lines lie elsewhere (barriers, emergency lanes, a median, another kind of
	-- center line: see meeting), its lines bend over to meet theirs, Merge Taper studs along per stud the furthest moves
	-- (no further than half its length): a flare of its lines alone (fl.joint).
	if opts.merge and not closed and S.MergeTaper > 0 then
		for _, e in { "start", "finish" } do
			local first = e == "start"
			local m: any = opts.merge[e]
			if m and not flares[e] and (if first then opts.linkStart else opts.linkFinish) and m.twoWay == S.TwoWay
				and (math.abs(m.W / 2 - halfW) <= 0.05 or (m.fixed and m.W / 2 < halfW))
			then
				local sg = if first then segs[1] else segs[#segs]
				local fl: any = {
					delta = 0, joint = true, sg = sg, m = m, at = if first then sg.a else sg.b, into = if first then sg.d else -sg.d,
				}
				fl.J = meeting(m)
				local most = 0
				for _, line in lines do
					most = math.max(most, math.abs(lineShift(line, fl)))
				end
				if #ownCenters == 1 and #fl.J.centers >= 2 then
					most = math.max(most, math.abs(fl.J.center + fl.J.centers[1] - layout.center - ownCenters[1]))
				end
				-- (a joint's own layout: its lines parting over 4 studs at least)
				fl.len = math.min(if m.fixed then math.max(S.MergeTaper * most, 4) else S.MergeTaper * most, total / 2 - 1)
				if most > 1e-3 and fl.len >= 2 then
					flares[e] = fl
				end
			end
		end
	end
	-- Strips lying on the road stop `by` short of its open ends (not one cut along another road's edge), so their end
	-- faces don't lie in the road's own, where they would flicker. One raised `raise` over the road (on a sidewalk)
	-- ends on a face leaning with the slope as much further out, so it moves by that lean too.
	local function shortOfEnds(poly: any, by: number, raise: number?)
		if closed or #poly < 2 then
			return
		end
		local function pull(k: number, toward: number)
			local v = poly[toward] - poly[k]
			local len = v.Magnitude
			local move = if len > 1e-9 then by - (raise or 0) * v.Y / len else 0
			if math.abs(move) > 1e-6 and len > 4 * math.abs(move) then
				poly[k] += v * (move / len)
			end
		end
		if not (segs[1].startCut or opts.linkStart) then
			pull(1, 2)
		end
		if not (segs[#segs].endCut or opts.linkFinish) then
			pull(#poly, #poly - 1)
		end
	end
	-- A bike lane on `side` (see shoulderSpan), worked out once: its paint's line (along its middle, moving with the lane:
	-- bikeShift) cut by its gaps and ranges (shoulderGaps, bikeRanges: see splitLine), and the cross-sections through the
	-- middle of each of its dashes where traffic crosses it (see emitDashed), which its lines dash beside (painted or not);
	-- nil where there's none.
	local bikePlans: any = {}
	local function bikePlan(side: number): any
		local bikeSrc: any = if opts.noShoulders then nil else src.bike
		local inner, outer = shoulderSpan(layout, side, true)
		if not (bikeSrc and inner and outer) then
			return nil
		end
		if bikePlans[side] then
			return bikePlans[side]
		end
		local width = outer - inner
		local poly, lift, _, chordDip, at = offsetPath(path, segs, closed, roundAt, side * (inner + outer) / 2, halfW, width)
		chordDip = taper(poly, lift, at, chordDip, bikeShift(side, true), width / 2)
		shortOfEnds(poly, 2 * LEVEL_STEP)
		local ranges: { any } = {}
		for _, field in { "shoulderGaps", "bikeRanges" } do
			for _, r in (opts[field] and opts[field][side]) or {} do
				table.insert(ranges, r)
			end
		end
		local pieces = if #ranges > 0 then splitLine(poly, lift, at, closed, total, "Solid", ranges) else nil
		local sections: { any } = {}
		for _, pc in pieces or {} do
			if pc.style == "Dotted" then
				local _, secs = emitDashed(nil, nil, pc.poly, false, width, 3.4, 2.6, pc.lift, nil)
				table.move(secs, 1, #secs, #sections + 1, sections)
			end
		end
		local plan = {
			inner = inner, outer = outer, width = width, poly = poly, lift = lift, chordDip = chordDip, at = at, pieces = pieces,
			sections = sections,
		}
		bikePlans[side] = plan
		return plan
	end
	-- (the cross-sections a line along a bike lane on `side` dashes beside, if any)
	local function bikeDashes(side: number?): { any }?
		local plan = side and bikePlan(side)
		return plan and plan.sections
	end
	if not (src.textured or opts.noMarkings) then
		-- (where a single center line meets two, a second one parts from it over the taper: see lineShift)
		local laid = lines
		for e, fl in flares do
			local J = fl.J
			if J and #ownCenters == 1 and #J.centers >= 2 and J.centers[#J.centers] - J.centers[1] > 1e-3 then
				laid = if laid == lines then table.clone(lines) else laid
				for _, line in lines do
					if line[3] and not line[4] then
						local copy = table.clone(line)
						copy.split = e
						table.insert(laid, copy)
					end
				end
			end
		end
		for _, line in laid do
			-- (a bike lane's own line past an emergency lane: with its lane, below)
			if line.bike then
				continue
			end
			local poly, lift, _, chordDip, along = offsetPath(path, segs, closed, roundAt, line[1], halfW, lw)
			chordDip = taper(poly, lift, along, chordDip, function(fl: any): number
				return lineShift(line, fl)
			end, lw / 2)
			shortOfEnds(poly, LEVEL_STEP)
			local lineSrc = if line[3] then src.center else src.white
			local ranges = if line[4] then opts.lineRanges and opts.lineRanges[line[4]] else opts.coreRanges
			if line.split then
				-- (over its taper alone, a hair over the line it parts from, so the two never lie in one plane: clear of both
				-- heights a line's runs take, see emitLine)
				local fl = flares[line.split]
				ranges = if line.split == "start" then { { fl.len, 1e9, "Gap" } } else { { -1e9, total - fl.len, "Gap" } }
				for k, q in poly do
					poly[k] = q + Vector3.new(0, 0.01, 0)
				end
			end
			if ranges and not line[4] then
				-- (a range ending on a junction's edge crossing at a slant moves along with it: skew studs per stud right,
				-- and wider by spread, what the marks along that edge reach past it across the line's width)
				local slanted = nil
				for k, r in ranges do
					if r.skew and r.skew ~= 0 then
						slanted = slanted or table.clone(ranges)
						local moved = table.clone(r)
						local spread = r.spread or math.abs(r.skew) * lw / 2
						moved[1] += r.skew * line[1] - spread
						moved[2] += r.skew * line[1] + spread
						slanted[k] = moved
					end
				end
				ranges = slanted or ranges
			end
			-- (lane lines where turn lanes part from the through lanes: solid before a junction, see buildJoined; the
			-- junction's own ranges, after them, win where they meet)
			if opts.turnRanges and not line[4] and not line[3] then
				local solid: { any } = {}
				for _, tr in opts.turnRanges do
					if math.abs(tr.off - line[1]) < 1e-3 then
						local slant = (tr.skew or 0) * line[1]
						table.insert(solid, { tr.lo + slant, tr.hi + slant, "Solid" })
					end
				end
				if #solid > 0 then
					table.move(ranges or {}, 1, #(ranges or {}), #solid + 1, solid)
					ranges = solid
				end
			end
			stats.marking +=
				emitLineRanges(model, lineSrc, poly, lift, along, closed, total, lw, line[2], ranges, chordDip, bikeDashes(line[4]))
		end
		-- the lines between added turn lanes and the lanes going on, and among them (see buildJoined), over their stretch
		for _, bl in opts.bayLines or {} do
			local poly, lift, _, chordDip, along = offsetPath(path, segs, closed, roundAt, bl.off, halfW, lw)
			local ranges: { any } = { { -1e9, bl.lo, "Gap" }, { bl.hi, 1e9, "Gap" } }
			-- (and across a roundabout's crosswalk, see buildJoined)
			if bl.gap then
				table.insert(ranges, bl.gap)
			end
			stats.marking += emitLineRanges(model, src.white, poly, lift, along, closed, total, lw, bl.style, ranges, chordDip)
		end
		-- along a bike lane's outer side where it crosses the mouth of a road joining this one (opts.bikeOuter[side], see
		-- buildJoined), and just past it where traffic weaves across it to turn lanes added past it (opts.bikePast[side]: a
		-- bike pocket's, its line on that side carried back over the taper from the bay's beside it), moving with the lane
		-- as its line does, dashed beside its paint
		for _, field in { "bikeOuter", "bikePast" } do
			for side, list in opts[field] or {} do
				local inner, outer = shoulderSpan(layout, side, true)
				if inner and outer and #list > 0 then
					-- (a level step in from the lane's outer side, so its own side lies inside the paint's; or where the bay's
					-- line lies, just outside it)
					local off = if field == "bikeOuter" then outer - lw / 2 - LEVEL_STEP else outer + lw / 2
					local poly, lift, _, chordDip, along = offsetPath(path, segs, closed, roundAt, side * off, halfW, lw)
					chordDip = taper(poly, lift, along, chordDip, bikeShift(side), lw / 2)
					shortOfEnds(poly, LEVEL_STEP)
					stats.marking += emitLineRanges(model, src.white, poly, lift, along, closed, total, lw, "Gap", list, chordDip,
						bikeDashes(side))
				end
			end
		end
	end

	-- a strip along the road, left out over the ranges `gaps` (see splitLine), raised by `raise` (on a sidewalk) and
	-- stopping `short` of the road's open ends, moved out with the flares by shift (and half: see taper); emit gets each
	-- piece's centerline range and whether it starts / ends where the whole strip does (an end meeting a junction's
	-- corner that begins past the road's own end, a gap from there on with its joint, see buildJoined: that gap's end)
	local cutHeads: any = nil
	local function along(off: number, width: number, gaps: any, emit: any, raise: number?, short: number?, shift: any?, half: number?): number
		local poly, lift, _, _, at = offsetPath(path, segs, closed, roundAt, off, halfW, width)
		cutHeads = nil
		if shift then
			local _, heads = taper(poly, lift, at, nil, shift, half)
			cutHeads = heads
		end
		shortOfEnds(poly, short or 0, raise)
		if raise and raise ~= 0 then
			local up = Vector3.new(0, raise, 0)
			for k, p in poly do
				poly[k] = p + up
			end
		end
		local pieces = gaps and splitLine(poly, lift, at, closed, total, "Solid", gaps)
		-- (as splitLine measures them: from the first point's distance to the furthest any reaches)
		local lo, hi = at[1], at[1]
		for k = 2, #at do
			hi = math.max(hi, at[k])
		end
		local before: number?, past: number? = nil, nil
		for _, g in (if closed then {} else gaps or {}) do
			if g.joinHiAt and g[1] < -1e8 and g[2] < lo - 1e-3 then
				before = math.max(before or -math.huge, g[2])
			end
			if g.joinLoAt and g[2] > 1e8 and g[1] > hi + 1e-3 then
				past = math.min(past or math.huge, g[1])
			end
		end
		if not pieces then
			return emit(poly, lift, closed, before, past, true, true)
		end
		local made = 0
		for _, pc in pieces do
			local atStart, atFinish = pc.from <= lo + 1e-6, pc.to >= hi - 1e-6
			made += emit(pc.poly, pc.lift, false, if atStart and before then before else pc.from,
				if atFinish and past then past else pc.to, atStart, atFinish)
		end
		return made
	end
	-- The joins for a strip's piece from..to (see gapJoins), and the ends of it carrying on into another road's, end to
	-- end (atStart / atFinish: the piece starts / ends where the strip does), running right to them.
	local function endJoins(gaps: any, from: number?, to: number?, atStart: boolean?, atFinish: boolean?): any
		local joins: any = gapJoins(gaps, from, to, closed, total)
		local flushStart, flushFinish = opts.linkStart and atStart, opts.linkFinish and atFinish
		if flushStart or flushFinish then
			joins = joins or {}
			joins.flushStart, joins.flushFinish = flushStart, flushFinish
			joins.followStart, joins.followFinish = opts.followStart and atStart, opts.followFinish and atFinish
			-- (an end moved out to meet a wider road's same strip: cut along the joint, see taper)
			if cutHeads then
				joins.start = joins.start or (if flushStart then cutHeads.start else nil)
				joins.finish = joins.finish or (if flushFinish then cutHeads.finish else nil)
			end
		end
		return joins
	end

	if src.shoulder and not opts.noShoulders then
		for _, side in { 1, -1 } do
			local inner, outer = shoulderSpan(layout, side)
			if inner then
				local width = outer - inner
				stats.shoulder += along(side * (inner + outer) / 2, width, opts.shoulderGaps and opts.shoulderGaps[side],
					function(poly, lift, isClosed)
						-- (run on over the other road's where it widens to meet it: a hair over that, see taper)
						local over = cutHeads ~= nil and (cutHeads.start ~= nil or cutHeads.finish ~= nil)
						return emitPolyline(model, src.shoulder, poly, isClosed, width, lift, SHOULDER_TOP + (if over then 0.005 else 0),
							"Shoulder")
					end, nil, 2 * LEVEL_STEP, function(fl: any): (number, boolean)
						if fl.bay then
							return side * fl.bay.w[side], false
						end
						-- (where the other road's lies in the same place: its bike lane, if any, the same side of it)
						local same = ((fl.m.bikeOut ~= nil and fl.m.bikeOut[side] == true) == layout.spans[side].out)
						return side * fl.delta, fl.m.shoulder[side] == true and same
					end, width / 2)
			end
		end
	end

	-- bike lanes (see shoulderSpan): moving with the lanes beside them where the road widens or meets another, as their
	-- line does (see lineShift: in a bay the turn lanes lie past them); painted where there's paint, open where the
	-- emergency lane opens (junction mouths, ramps, a minor road's end), in dashes where traffic crosses
	-- (opts.bikeRanges[side], Dotted: see buildJoined); a bike symbol every Bike Symbol Spacing studs along each stretch
	-- of it painted whole, as far apart as that divides into
	local bike: any = if opts.noShoulders then nil else src.bike
	-- Bike symbols along the bike lane on `side` (poly: its middle, centerline distances at; width wide), in each stretch
	-- of it (whole: { from, to } by centerline distance) as many as Bike Symbol Spacing divides it into (one where there's
	-- room for one), each on one straight run of it, upright to its traffic: a bicycle seen side on, wheels across the
	-- lane, its wheels a white disc each with the lane's look over the middle (rings), its frame eight strokes. Their
	-- tops lie at four heights a little apart, so no two that overlap lie in one plane. Returns the part count.
	local function bikeSymbols(poly: any, at: any, whole: { any }, side: number, width: number, marks: { any }?): number
		local pts, ats = table.clone(poly), table.create(#at)
		local reached = at[1]
		for k = 1, #at do
			reached = math.max(reached, at[k])
			ats[k] = reached
		end
		if closed then
			table.insert(pts, poly[1])
			table.insert(ats, at[1] + total)
		end
		-- (drawn in units: wheels' middles at x = -1 and 1, rings 0.62 out and 0.2 wide; y up the bicycle)
		local sc = 0.75 * width / 3.44
		local half = 0.92 * sc
		local stroke = 0.2 * sc
		local travel = if side > 0 or not S.TwoWay then 1 else -1
		-- (x0, y0, x1, y1, height level: strokes at one level never touch)
		local strokes = {
			{ -1, 0, -0.1, -0.02, 1 }, -- chain stay
			{ -0.36, 0.74, 0.695, 0.74, 1 }, -- top tube
			{ 0.38, 1.02, 0.7, 1.02, 1 }, -- handlebar
			{ -0.64, 0.96, -0.24, 0.96, 1 }, -- saddle
			{ -1, 0, -0.36, 0.74, 2 }, -- seat stay
			{ -0.1, -0.02, 0.769, 0.56, 2 }, -- down tube
			{ -0.1, -0.02, -0.43, 0.95, 3 }, -- seat tube
			{ 1, 0, 0.6, 1.02, 3 }, -- fork
		}
		-- (a shared-lane mark's two chevrons ahead of the bicycle, pointing the way its traffic goes)
		local chevrons = {
			{ -0.9, 1.6, 0, 2.2, 1 }, { 0, 2.2, 0.9, 1.6, 2 },
			{ -0.9, 2.4, 0, 3.0, 1 }, { 0, 3.0, 0.9, 2.4, 2 },
		}
		local made = 0
		-- (on plain road, a shared-lane mark's wheels are rings round the road's look)
		local roadHub: any = nil
		local function place(c: any, fw: any, shared: boolean?)
			local r = Vector3.new(-fw.Z, 0, fw.X).Unit
			local up = r:Cross(fw).Unit
			local function P(x: number, y: number): any
				return c + r * (x * sc) + fw * ((y - 0.2) * sc)
			end
			if shared and not roadHub then
				roadHub = src.bike.hub:Clone()
				roadHub.Color, roadHub.Material = src.road.base.Color, src.road.base.Material
				roadHub.MaterialVariant = src.road.base.MaterialVariant
			end
			for _, x in { -1, 1 } do
				for k, disc in { { src.bike.wheel, 0.72, 0 }, { if shared then roadHub else src.bike.hub, 0.52, 0.0035 } } do
					local p = disc[1]:Clone()
					p.Name = "BikeSymbol"
					local h = MARK_H - 0.006 * k
					p.Size = Vector3.new(h, 2 * disc[2] * sc, 2 * disc[2] * sc)
					p.CFrame = CFrame.fromMatrix(P(x, 0) + up * (MARK_TOP + disc[3] - h / 2), up, r)
					p.Parent = model
					made += 1
				end
			end
			for _, st in strokes do
				local a, b = P(st[1], st[2]), P(st[3], st[4])
				local d = b - a
				if d.Magnitude > 1e-3 then
					local ext = d.Unit * (stroke / 2)
					made += emitStrip(model, src.bike.mark, a - ext, b + ext, stroke, MARK_H, MARK_TOP + 0.004 + 0.0035 * st[5],
						"BikeSymbol", up)
				end
			end
			for _, st in (if shared then chevrons else {}) do
				local a, b = P(st[1], st[2]), P(st[3], st[4])
				local ext = (b - a).Unit * (stroke / 2)
				made += emitStrip(model, src.bike.mark, a - ext, b + ext, 1.5 * stroke, MARK_H, MARK_TOP + 0.004 + 0.0035 * st[5],
					"BikeSymbol", up)
			end
		end
		local spacing = math.max(S.BikeSymbolSpacing, 10)
		for _, run in whole do
			local from, to = run[1], run[2]
			local len = to - from
			-- (none in a short stretch: between an intersection's crosswalks, say; round a ring, one between each two roads
			-- coming in, where there's room)
			if len >= math.max(2 * half + 6, if opts.ring then 0 else spacing / 2) then
				local count = math.max(1, math.floor(len / spacing + 0.5))
				for i = 1, count do
					local s = from + (i - 0.5) * len / count
					-- (on the straight run it lies on, clear of that run's ends and the stretch's)
					for k = 1, #pts - 1 do
						local A, B = ats[k], ats[k + 1]
						if s >= A and s <= B then
							local v = pts[k + 1] - pts[k]
							local room = half + 0.5
							if B - A > 1e-6 and v.Magnitude >= 2 * room then
								local t = math.clamp((s - A) / (B - A), room / v.Magnitude, 1 - room / v.Magnitude)
								local sAt = A + t * (B - A)
								if sAt - half - 1 >= from and sAt + half + 1 <= to then
									place(pts[k]:Lerp(pts[k + 1], t), v.Unit * travel)
								end
							end
							break
						end
					end
				end
			end
		end
		-- shared-lane marks (marks: { s, shift }, see buildJoined's mixingZone): the bicycle and two chevrons, shift studs
		-- out from the bike lane's middle, where it merges into a lane shared with bikes
		for _, mk in marks or {} do
			for k = 1, #pts - 1 do
				local A, B = ats[k], ats[k + 1]
				if mk.s >= A and mk.s <= B and B - A > 1e-6 then
					local v = pts[k + 1] - pts[k]
					local fw = Vector3.new(v.X, 0, v.Z).Unit * travel
					local r = Vector3.new(-fw.Z, 0, fw.X)
					local c = pts[k]:Lerp(pts[k + 1], (mk.s - A) / (B - A)) + r * (side * travel * mk.shift)
					place(c - fw * (1.2 * sc), v.Unit * travel, true)
					break
				end
			end
		end
		return made
	end
	for _, side in (if bike then { 1, -1 } else {}) do
		local plan = bikePlan(side)
		if plan then
			local width = plan.width
			local poly, lift, chordDip, at, pieces = plan.poly, plan.lift, plan.chordDip, plan.at, plan.pieces
			local paint = bike.surface
			local function lay(pts: any, lifts: any, isClosed: boolean, style: string, dip: any): number
				if not paint then
					return 0
				elseif style == "Dotted" then
					-- (a little longer than the lines' dashes, Dotted, so their ends never lie in one plane; and a hair over the
					-- solid paint, whose run ending where they begin round a bend (a taper's) would cross the first; the lines
					-- beside it dash beside these, see bikePlan)
					return (emitDashed(model, paint, pts, isClosed, width, 3.4, 2.6, lifts, dip, SHOULDER_TOP + 0.0025, "BikeLane"))
				end
				return emitPolyline(model, paint, pts, isClosed, width, lifts, SHOULDER_TOP, "BikeLane")
			end
			-- (by centerline distance, the stretches painted whole)
			local whole: { any } = {}
			if pieces then
				for _, pc in pieces do
					local dip = chordDip and function(a: any, b: any, k1: number, k2: number): number
						return chordDip(a, b, pc.map[k1], pc.map[k2])
					end
					stats.bike += lay(pc.poly, pc.lift, false, pc.style, dip)
					if pc.style == "Solid" then
						table.insert(whole, { pc.from, pc.to })
					end
				end
			else
				stats.bike += lay(poly, lift, closed, "Solid", chordDip)
				local hi = at[1]
				for k = 2, #at do
					hi = math.max(hi, at[k])
				end
				whole = { { at[1], if closed then at[1] + total else hi } }
			end
			-- (and the shared-lane marks of a mixing zone, see buildJoined, symbols or not)
			local marks = opts.sharrows and opts.sharrows[side]
			if not opts.noMarkings and (S.BikeSymbols or marks) then
				stats.bike += bikeSymbols(poly, at, if S.BikeSymbols then whole else {}, side, width, marks)
			end
			-- past an emergency lane, its own line between the two (opening and dashed with its paint, and where the marks
			-- across a junction's end cross it: opts.bikeLineGaps), moving with it
			local own = layout.spans[side].line
			if own and not (src.textured or opts.noMarkings) then
				local lpoly, llift, _, ldip, lat = offsetPath(path, segs, closed, roundAt, side * own, halfW, lw)
				ldip = taper(lpoly, llift, lat, ldip, bikeShift(side), lw / 2)
				shortOfEnds(lpoly, LEVEL_STEP)
				local lineRanges: { any } = {}
				for _, field in { "shoulderGaps", "bikeRanges", "bikeLineGaps" } do
					for _, r in (opts[field] and opts[field][side]) or {} do
						table.insert(lineRanges, r)
					end
				end
				stats.marking += emitLineRanges(model, src.white, lpoly, llift, lat, closed, total, lw, "Solid",
					if #lineRanges > 0 then lineRanges else nil, ldip, plan.sections)
			end
		end
	end

	-- Separators (opts.separators[side] = { { lo, hi, noseLo?, noseHi? } } by centerline distance: an approach's Separated
	-- or Protected Corner bike lane, see buildJoined) along the bike lane's side toward the lanes, moving with it: a
	-- raised strip in the curb's look, its ends rounded (noseLo / noseHi: a corner island's wider round end there, out
	-- into the lanes beside it), or (Bike Lane Separator: Painted Buffer) a buffer two lines wide hatched across.
	for side, list in (if bike and not (src.textured or opts.noMarkings) then opts.separators or {} else {}) do
		local inner = shoulderSpan(layout, side, true)
		if inner and #list > 0 then
			local spans = layout.spans[side]
			local lineAt = if spans.out and spans.line then spans.line else edgeLineAt(layout, side)
			local painted = S.BikeSeparator == "Painted Buffer"
			local sw = if painted then math.clamp(S.BikeLaneWidth / 4, 1, 2) else math.clamp(S.BikeLaneWidth / 5, 0.8, 1.4)
			local h, thick = S.CurbHeight, S.Thickness
			local depth = h + math.max(thick - LEVEL_STEP, 0.01)
			local function curbPart(shape: string?): any
				local p: any = Instance.new("Part")
				p.Name = "Separator"
				p.Anchored, p.CanTouch = true, false
				p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
				Materials.paint(p, "CurbMaterial")
				p.Color = toColor(S.CurbColor)
				if shape == "Cylinder" then
					p.Shape = Enum.PartType.Cylinder
				end
				return p
			end
			local strip = curbPart()
			strip.Size = Vector3.new(sw, depth, 1)
			local tpl = {
				strips = { { base = strip, x = 0, y = h - depth / 2, rot = CFrame.identity, size = strip.Size, axis = 3, yAxis = 2,
					thicken = true, tile = false, lo = -sw / 2, hi = sw / 2 } },
				repeats = {}, lo = -sw / 2, hi = sw / 2, width = sw, length = 1, pullBack = LEVEL_STEP,
			}
			-- (an upright round end, its middle `inward` in toward the lanes from the strip's end p)
			local function roundEnd(p: any, d: any, radius: number, inward: number)
				local fw = Vector3.new(d.X, 0, d.Z)
				if fw.Magnitude < 1e-6 then
					return
				end
				fw = fw.Unit
				local toLanes = Vector3.new(-fw.Z, 0, fw.X) * -side
				local post = curbPart("Cylinder")
				post.Size = Vector3.new(depth, 2 * radius, 2 * radius)
				post.CFrame = CFrame.fromMatrix(p + toLanes * inward + Vector3.new(0, h - depth / 2 - 0.004, 0), Vector3.yAxis, fw)
				post.Parent = model
				stats.bike += 1
			end
			local nose = math.clamp(layout.laneW / 5, 1.5, 3)
			for _, r in list do
				local gaps = { { -1e9, r[1], "Gap" }, { r[2], 1e9, "Gap" } }
				if painted then
					-- the buffer's two lines and its hatching, every 4 studs across it at a slant
					for _, edge in { -1, 1 } do
						local off = side * (lineAt + edge * sw / 2)
						local poly, lift, _, chordDip, at = offsetPath(path, segs, closed, roundAt, off, halfW, lw)
						chordDip = taper(poly, lift, at, chordDip, bikeShift(side), lw / 2)
						stats.marking += emitLineRanges(model, src.white, poly, lift, at, closed, total, lw, "Solid", gaps, chordDip)
					end
					local poly, lift, _, _, at = offsetPath(path, segs, closed, roundAt, side * lineAt, halfW, sw)
					taper(poly, lift, at, nil, bikeShift(side), sw / 2)
					for _, pc in splitLine(poly, lift, at, closed, total, "Solid", gaps) or {} do
						local pts = pc.poly
						local run = 0
						for k = 2, #pts do
							local a, b = pts[k - 1], pts[k]
							local seg = (b - a).Magnitude
							local fw = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
							if seg > 1e-6 and fw.Magnitude > 1e-6 then
								fw = fw.Unit
								local rr = Vector3.new(-fw.Z, 0, fw.X)
								local up = rr:Cross(fw).Unit
								local t = (4 - run % 4) % 4
								while t <= seg do
									local c = a:Lerp(b, t / seg)
									local half = (sw / 2 - lw / 2) * 0.95
									stats.marking += emitStrip(model, src.white, c - rr * half - fw * half, c + rr * half + fw * half, lw,
										MARK_H, MARK_TOP, "Line", up)
									t += 4
								end
								run += seg
							end
						end
					end
				else
					stats.bike += along(side * lineAt, sw, gaps, function(poly: any, lift: any, isClosed: boolean): number
						local made = emitBarrier(model, tpl, poly, lift, isClosed, side < 0, nil)
						if not isClosed and #poly >= 2 then
							-- (rounded ends: a corner island's wider)
							roundEnd(poly[1], poly[2] - poly[1], if r.noseLo then nose else sw / 2,
								if r.noseLo then nose - sw / 2 else 0)
							roundEnd(poly[#poly], poly[#poly] - poly[#poly - 1], if r.noseHi then nose else sw / 2,
								if r.noseHi then nose - sw / 2 else 0)
						end
						return made
					end, nil, LEVEL_STEP, bikeShift(side), sw / 2)
				end
			end
		end
	end

	-- sidewalks: outside the road's edges, on a curb
	local walk: any = if opts.noSidewalks then nil else src.sidewalk
	if walk then
		for _, side in { 1, -1 } do
			if sidewalkOn(side) then
				local gaps: any = opts.sidewalkGaps and opts.sidewalkGaps[side]
				stats.sidewalk += along(side * halfW, 0.05, gaps, function(poly: any, lift: any, isClosed: boolean, from: number?, to: number?, atStart: boolean?, atFinish: boolean?): number
					return emitBarrier(model, walk, poly, lift, isClosed, side < 0, endJoins(gaps, from, to, atStart, atFinish))
				end, nil, nil, function(fl: any): (number, boolean)
					if fl.bay then
						return side * fl.bay.w[side], false
					end
					return side * fl.delta, fl.m.sidewalk[side] == true
				end)
			end
		end
	end

	-- a raised median's island (see prepareSources), open over junctions as the median barrier is, moving with the
	-- middle of the lanes where they move (a bay; a road it widens to meet)
	if src.median and not opts.noMedian then
		stats.sidewalk += along(layout.center, src.median.width, opts.medianGaps, function(poly: any, lift: any, isClosed: boolean, from: number?, to: number?, atStart: boolean?, atFinish: boolean?): number
			return emitBarrier(model, src.median, poly, lift, isClosed, false, endJoins(opts.medianGaps, from, to, atStart, atFinish))
		end, nil, nil, function(fl: any): (number, boolean)
			if fl.bay then
				return fl.bay.centerBy, false
			elseif fl.joint then
				return 0, false
			end
			return fl.m.center - layout.center, false
		end)
	end

	if bt and not opts.noBarriers then
		local function barrier(off: number, mirror: boolean, side: number?, raise: number?)
			local gaps: any = if side then opts.barrierGaps and opts.barrierGaps[side] else opts.medianGaps
			-- (an edge barrier moves out with the edge, cut along the joint where the other road's stands there too)
			local onWalk = side ~= nil and walk ~= nil and sidewalkOn(side)
			stats.barrier += along(off, bt.width, gaps, function(poly: any, lift: any, isClosed: boolean, from: number?, to: number?, atStart: boolean?, atFinish: boolean?): number
				return emitBarrier(model, bt, poly, lift, isClosed, mirror, endJoins(gaps, from, to, atStart, atFinish))
			end, raise, nil, function(fl: any): (number, boolean)
				if fl.bay then
					return if side then side * fl.bay.w[side] else fl.bay.centerBy, false
				end
				if fl.joint then
					return 0, false
				end
				if not side then
					return fl.m.center - layout.center, false
				end
				return side * fl.delta, fl.m.barrier[side] == true and (fl.m.sidewalk[side] == true) == onWalk
			end)
		end
		-- the outer side of an edge barrier lines up with the road edge, or stands on the sidewalk's outer edge (and
		-- emitBarrier sets it bt.inset in from there, so its side doesn't lie in the side of what it stands on)
		for _, side in { 1, -1 } do
			if if side > 0 then S.RightBarrier else S.LeftBarrier then
				local onWalk = walk ~= nil and sidewalkOn(side)
				local edge = if onWalk then halfW + S.SidewalkWidth else halfW
				barrier(side * (edge - bt.hi), side < 0, side, if onWalk then S.CurbHeight else 0)
			end
		end
		if S.MedianBarrier and S.TwoWay and S.MedianType ~= "Turn Lane" then
			-- (centred: its line set out by the inset emitBarrier takes it back in by; on a raised median, on its island)
			barrier(layout.center - (bt.lo + bt.hi) / 2 + (bt.inset or 0), false, nil, if src.median then S.CurbHeight else nil)
		end
	end

	-- the platform under it all (see emitPlatform)
	if src.platform and not opts.noPlatform then
		stats.platform += emitPlatform(model, pd, roundAt, corners, src.platform, function(side: number): boolean
			return walk ~= nil and sidewalkOn(side)
		end, opts, { flares = flares, tris = flareTris, taper = taper, widen = widenAlong })
	end

	stats.total = stats.surface + stats.corner + stats.marking + stats.barrier + stats.shoulder + stats.sidewalk + stats.platform
		+ stats.bike
	return model, stats, { roundAt = roundAt, total = total, layout = layout }
end

--------------------------------------------------------------------------------
-- Template models
--------------------------------------------------------------------------------

local ASPHALT, WHITE, YELLOW = { 55, 55, 60 }, { 240, 240, 240 }, { 245, 195, 30 }
local PAVING, CURB, STEEL, GRASS = { 190, 190, 185 }, { 160, 160, 155 }, { 85, 85, 90 }, { 85, 115, 55 }

-- Built-in templates. The path runs along -Z through the origin at road-surface height.
-- x = lateral center, w = width, top/h = top-face height and height (omitted = road marking).
-- Parts with z/len are shorter than the template, so they repeat instead of stretching.
local PRESETS = {
	{
		name = "Two-Lane Road",
		length = 20,
		parts = {
			{ name = "Asphalt", x = 0, w = 24, top = 0, h = 1, mat = "Asphalt", color = ASPHALT },
			{ name = "EdgeLine", x = -11, w = 0.5, color = WHITE },
			{ name = "EdgeLine", x = 11, w = 0.5, color = WHITE },
			{ name = "CenterDash", x = 0, w = 0.5, color = YELLOW, z = 0, len = 8 },
		},
	},
	{
		name = "City Street",
		length = 20,
		parts = {
			{ name = "Asphalt", x = 0, w = 24, top = 0, h = 1, mat = "Asphalt", color = ASPHALT },
			{ name = "Curb", x = -12.5, w = 1, top = 0.6, h = 1.6, mat = "Concrete", color = CURB },
			{ name = "Curb", x = 12.5, w = 1, top = 0.6, h = 1.6, mat = "Concrete", color = CURB },
			{ name = "Sidewalk", x = -17, w = 8, top = 0.6, h = 1.6, mat = "Pavement", color = PAVING },
			{ name = "Sidewalk", x = 17, w = 8, top = 0.6, h = 1.6, mat = "Pavement", color = PAVING },
			{ name = "CenterLine", x = -0.45, w = 0.4, color = YELLOW },
			{ name = "CenterLine", x = 0.45, w = 0.4, color = YELLOW },
		},
		lamps = { x = 19.5, y = 0.6, spacing = 80 },
	},
	{
		name = "Four-Lane Highway",
		length = 20,
		parts = {
			{ name = "Asphalt", x = 0, w = 58, top = 0, h = 1, mat = "Asphalt", color = ASPHALT },
			{ name = "Barrier", x = 0, w = 1.5, top = 2.6, h = 3.6, mat = "Concrete", color = PAVING },
			{ name = "InnerLine", x = -3, w = 0.5, color = YELLOW },
			{ name = "InnerLine", x = 3, w = 0.5, color = YELLOW },
			{ name = "EdgeLine", x = -27, w = 0.5, color = WHITE },
			{ name = "EdgeLine", x = 27, w = 0.5, color = WHITE },
			{ name = "LaneDash", x = -15, w = 0.5, color = WHITE, z = 0, len = 8 },
			{ name = "LaneDash", x = 15, w = 0.5, color = WHITE, z = 0, len = 8 },
		},
	},
	{
		name = "Country Road",
		length = 20,
		parts = {
			{ name = "Asphalt", x = 0, w = 20, top = 0, h = 1, mat = "Asphalt", color = ASPHALT },
			{ name = "Verge", x = -13, w = 6, top = -0.15, h = 1, mat = "Grass", color = GRASS },
			{ name = "Verge", x = 13, w = 6, top = -0.15, h = 1, mat = "Grass", color = GRASS },
			{ name = "EdgeLine", x = -9, w = 0.4, color = WHITE },
			{ name = "EdgeLine", x = 9, w = 0.4, color = WHITE },
			{ name = "CenterDash", x = 0, w = 0.4, color = YELLOW, z = 0, len = 6 },
		},
	},
	{
		name = "Dirt Path",
		length = 20,
		parts = {
			{ name = "Dirt", x = 0, w = 10, top = 0, h = 1, mat = "Ground", color = { 105, 80, 55 } },
		},
	},
	{
		name = "Railway",
		length = 3,
		parts = {
			{ name = "Ballast", x = 0, w = 10, top = 0, h = 1.5, mat = "Pebble", color = { 115, 110, 105 } },
			{ name = "Rail", x = -2.5, w = 0.4, top = 1.1, h = 0.7, mat = "Metal", color = { 110, 105, 100 } },
			{ name = "Rail", x = 2.5, w = 0.4, top = 1.1, h = 0.7, mat = "Metal", color = { 110, 105, 100 } },
			{ name = "Sleeper", x = 0, w = 7.5, top = 0.4, h = 0.4, mat = "Wood", color = { 90, 65, 45 }, z = 0, len = 1.2 },
		},
	},
}

local TEMPLATE_CHOICES = {}
for _, preset in PRESETS do
	table.insert(TEMPLATE_CHOICES, preset.name)
end
table.insert(TEMPLATE_CHOICES, "Custom")

local function presetPart(parent, name, size, cf, mat, color, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material[mat]
	p.Color = toColor(color)
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

local function buildPreset(preset)
	local model = Instance.new("Model")
	model.Name = preset.name
	for _, d in preset.parts do
		local h, top = d.h or MARK_H, d.top or MARK_TOP
		local size = Vector3.new(d.w, h, d.len or preset.length)
		local p = presetPart(model, d.name, size, CFrame.new(d.x, top - h / 2, d.z or 0), d.mat or "SmoothPlastic", d.color)
		if not d.h then
			-- (a marking: Markings Can Collide)
			p.CanCollide = S.MarkingsCollide == true
			p.CanQuery = S.MarkingsCollide == true
			p.CastShadow = false
		elseif top <= 0 then
			p.CastShadow = false -- ground-level surface: its shadow would land under itself
		end
	end
	if preset.lamps then
		local x, y = preset.lamps.x, preset.lamps.y
		local side = math.sign(x)
		local lamp = Instance.new("Model")
		lamp.Name = "StreetLamp"
		lamp:SetAttribute("RoadSpacing", preset.lamps.spacing)
		local pole = CFrame.new(x, y + 8, 0) * CFrame.Angles(0, 0, math.pi / 2)
		presetPart(lamp, "Pole", Vector3.new(16, 0.8, 0.8), pole, "Metal", STEEL, Enum.PartType.Cylinder)
		local arm = CFrame.new(x - side * 3.5, y + 15.6, 0)
		presetPart(lamp, "Arm", Vector3.new(7, 0.4, 0.4), arm, "Metal", STEEL).CanCollide = false
		local head = CFrame.new(x - side * 6.6, y + 15.2, 0)
		presetPart(lamp, "Lamp", Vector3.new(2.2, 0.4, 1.2), head, "Neon", { 255, 236, 190 }).CanCollide = false
		lamp.WorldPivot = CFrame.new(x, y, 0)
		lamp.Parent = model
	end
	model.WorldPivot = CFrame.new()
	return model
end

local templates = {}

local function getTemplate(kind): any
	local tag = TEMPLATE_TAGS[kind]
	local t = templates[kind]
	if not (t and t.Parent and t:HasTag(tag)) then
		t = CollectionService:GetTagged(tag)[1]
		templates[kind] = t
	end
	return t
end

-- Wraps fn in one undo step; a failed fn is rolled back. Inside another recording (as when the examples build several
-- roads as one step) it's part of that one.
local function record(name, fn)
	local okNested, nested = pcall(ChangeHistoryService.IsRecordingInProgress, ChangeHistoryService)
	if okNested and nested == true then
		fn()
		return
	end
	local okBegin, id = pcall(ChangeHistoryService.TryBeginRecording, ChangeHistoryService, name)
	if not okBegin then
		id = nil
	end
	local ok, err = pcall(fn)
	if id then
		ChangeHistoryService:FinishRecording(
			id,
			if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
		)
	elseif ok then
		ChangeHistoryService:SetWaypoint(name)
	end
	if not ok then
		error(err, 0)
	end
end

-- The tag is saved with the place, so the choice survives Studio restarts.
local function setTemplate(kind, inst)
	local tag = TEMPLATE_TAGS[kind]
	record("Set Road Template", function()
		for _, old in CollectionService:GetTagged(tag) do
			old:RemoveTag(tag)
		end
		if inst then
			inst:AddTag(tag)
		end
	end)
	templates[kind] = inst
end

local function currentTemplate(): (any, any)
	if S.Template == "Custom" then
		local t: any = getTemplate("Model")
		if not t then
			error("Template is set to Custom, but no custom template model has been chosen.", 0)
		end
		return t, S.TemplateAxis
	end
	for _, preset in PRESETS do
		if preset.name == S.Template then
			-- (each built once, kept with the chosen templates under a key of its own: its markings colliding or not)
			local key = "preset:" .. preset.name .. (if S.MarkingsCollide == true then "|collide" else "")
			templates[key] = templates[key] or buildPreset(preset)
			return templates[key], "Z"
		end
	end
	error("Unknown template '" .. tostring(S.Template) .. "'.", 0)
end

-- Axis-aligned min/max corners of a box whose CFrame is given in template space.
local function bounds(rel, size)
	local h = size / 2
	local X, Y, Z = rel.XVector, rel.YVector, rel.ZVector
	local ext = Vector3.new(
		math.abs(X.X) * h.X + math.abs(Y.X) * h.Y + math.abs(Z.X) * h.Z,
		math.abs(X.Y) * h.X + math.abs(Y.Y) * h.Y + math.abs(Z.Y) * h.Z,
		math.abs(X.Z) * h.X + math.abs(Y.Z) * h.Y + math.abs(Z.Z) * h.Z
	)
	return rel.Position - ext, rel.Position + ext
end

local function mergeKey(p)
	return table.concat({
		p.Material.Name, p.MaterialVariant, p.Color:ToHex(), p.Transparency, p.Reflectance,
		tostring(p.CanCollide), tostring(p.CanQuery), tostring(p.CanTouch), tostring(p.CastShadow),
		p.CollisionGroup, tostring(p:GetAttribute("RoadMode")), tostring(p:GetAttribute("RoadSpacing")),
	}, "|")
end

-- Two boxes form one box when they match on two axes and touch or overlap on the third.
local function mergeable(a, b)
	local same = 0
	for _, k in { "X", "Y", "Z" } do
		if math.abs(a.lo[k] - b.lo[k]) < 0.01 and math.abs(a.hi[k] - b.hi[k]) < 0.01 then
			same += 1
		elseif a.lo[k] > b.hi[k] + 0.01 or b.lo[k] > a.hi[k] + 0.01 then
			return false
		end
	end
	return same >= 2
end

-- Splits a template into strips (stretched/tiled along each path segment) and repeating items.
local function analyzeTemplate(model, axis): any
	local tf = model:GetPivot()
	if axis == "X" then
		tf *= CFrame.Angles(0, -math.pi / 2, 0)
	end
	local inv = tf:Inverse()

	local units = {}
	local function collect(container)
		for _, c in container:GetChildren() do
			local mode = c:GetAttribute("RoadMode")
			if mode == "Ignore" then
				continue
			end
			mode = if mode == "Stretch" or mode == "Tile" or mode == "Repeat" then mode else nil
			if c:IsA("BasePart") then
				local rel = inv * c.CFrame
				local lo, hi = bounds(rel, c.Size)
				local unit = { proto = c, rel = rel, size = c.Size, lo = lo, hi = hi, mode = mode }
				local X, Y = rel.XVector, rel.YVector
				if
					c.ClassName == "Part"
					and c.Shape == Enum.PartType.Block
					and #c:GetChildren() == 0
					and math.max(math.abs(X.X), math.abs(X.Y), math.abs(X.Z)) > 0.9999
					and math.max(math.abs(Y.X), math.abs(Y.Y), math.abs(Y.Z)) > 0.9999
				then
					unit.key = mergeKey(c)
				end
				table.insert(units, unit)
			elseif c:IsA("Model") and c:FindFirstChildWhichIsA("BasePart", true) then
				local cf, size = c:GetBoundingBox()
				local lo, hi = bounds(inv * cf, size)
				table.insert(units, { proto = c, rel = inv * c:GetPivot(), lo = lo, hi = hi, mode = mode, isModel = true })
			elseif c:IsA("Folder") then
				collect(c)
			end
		end
	end
	collect(model)
	if #units == 0 then
		error("Template '" .. model.Name .. "' contains no parts.", 0)
	end

	-- Fuse identical axis-aligned blocks that touch, so templates built from many pieces still emit few parts.
	-- Only same-key blocks can fuse; each survivor rescans its bucket until it stops growing.
	local buckets, merged = {}, 0
	for _, u in units do
		if u.key then
			buckets[u.key] = buckets[u.key] or {}
			table.insert(buckets[u.key], u)
		end
	end
	for _, list in buckets do
		for _, a in list do
			local grew = not a.gone
			while grew do
				grew = false
				for _, b in list do
					if b ~= a and not b.gone and mergeable(a, b) then
						a.lo, a.hi = a.lo:Min(b.lo), a.hi:Max(b.hi)
						b.gone = true
						merged += 1
						grew = true
					end
				end
			end
		end
	end
	local kept = {}
	for _, u in units do
		if not u.gone then
			table.insert(kept, u)
		end
	end
	units = kept

	local zMin, zMax = math.huge, -math.huge
	for _, u in units do
		if u.key then
			u.size = u.hi - u.lo
			u.rel = CFrame.new((u.lo + u.hi) / 2)
		end
		zMin, zMax = math.min(zMin, u.lo.Z), math.max(zMax, u.hi.Z)
	end
	local L = zMax - zMin
	if L < 0.1 then
		error("Template '" .. model.Name .. "' has no length along its length axis.", 0)
	end

	local strips, repeats = {}, {}
	local counts = { Stretch = 0, Tile = 0, Repeat = 0 }
	for _, u in units do
		local p: any = u.proto
		local axisIdx: number?
		if not u.isModel then
			for idx, v in { u.rel.XVector, u.rel.YVector, u.rel.ZVector } do
				if math.abs(v.Z) > 0.9999 then
					axisIdx = idx
				end
			end
		end
		local mode = u.mode
		if not mode then
			if u.isModel or u.hi.Z - u.lo.Z < L - math.max(0.05, L * 0.02) then
				mode = "Repeat"
			elseif
				p:FindFirstChildOfClass("Decal")
				or (p:IsA("MeshPart") and (p.TextureID ~= "" or p:FindFirstChildOfClass("SurfaceAppearance")))
			then
				mode = "Tile" -- stretching would smear the image
			else
				mode = "Stretch"
			end
		end
		local resizable = axisIdx ~= nil
			and not p:IsA("TrussPart")
			and not (p:IsA("Part") and (p.Shape == Enum.PartType.Ball or (p.Shape == Enum.PartType.Cylinder and axisIdx ~= 1)))
		if not resizable then
			mode = "Repeat"
		end
		counts[mode] += 1

		local base = p:Clone()
		if not base then
			error("'" .. p:GetFullName() .. "' has Archivable turned off.", 0)
		end
		local partCount = 1
		if u.isModel then
			partCount = 0
			for _, d in base:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
					partCount += 1
				end
			end
		else
			base.Anchored = true
			base.Size = u.size
			for _, d in base:GetDescendants() do
				if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
					d:Destroy() -- would still point at the template's parts
				end
			end
		end

		local pos = u.rel.Position
		if mode == "Repeat" then
			local spacing = p:GetAttribute("RoadSpacing")
			spacing = if type(spacing) == "number" and spacing > 0.1 then spacing else L
			local yAxis
			if not u.isModel then
				for idx, v in { u.rel.XVector, u.rel.YVector, u.rel.ZVector } do
					if math.abs(v.Y) > 0.9999 then
						yAxis = idx
					end
				end
			end
			table.insert(repeats, {
				base = base,
				isModel = u.isModel,
				partCount = partCount,
				x = pos.X,
				y = pos.Y,
				rot = u.rel.Rotation,
				spacing = spacing,
				phase = (zMax - pos.Z) % spacing,
				back = u.hi.Z - pos.Z,
				front = pos.Z - u.lo.Z,
				lo = u.lo.X,
				hi = u.hi.X,
				top = u.hi.Y,
				size = u.size,
				axis = axisIdx,
				yAxis = yAxis,
				-- a lying block (like a dash) can bend with the road between its ends; anything else stays rigid
				lying = axisIdx ~= nil and yAxis ~= nil and base:IsA("Part") and base.Shape == Enum.PartType.Block,
			})
		else
			local yAxis
			for idx, v in { u.rel.XVector, u.rel.YVector, u.rel.ZVector } do
				if math.abs(v.Y) > 0.9999 then
					yAxis = idx
				end
			end
			table.insert(strips, {
				base = base,
				x = pos.X,
				y = pos.Y,
				rot = u.rel.Rotation,
				lo = u.lo.X,
				hi = u.hi.X,
				top = u.hi.Y,
				size = u.size,
				axis = axisIdx,
				yAxis = yAxis,
				-- blocks can grow downward to bridge a step without changing shape
				thicken = yAxis ~= nil and base:IsA("Part") and base.Shape == Enum.PartType.Block,
				tile = mode == "Tile",
			})
		end
	end

	-- Overlays are thin strips or lying blocks on a wider, lower strip (painted lines, dashes and the like, but not
	-- one of several flush strips). Where the road climbs while turning they follow the road's steps along their
	-- own line.
	local function stripUnder(s)
		local under
		for _, b in strips do
			if
				b ~= s
				and b.lo <= s.lo + 0.01
				and b.hi >= s.hi - 0.01
				and b.hi - b.lo > s.hi - s.lo + 0.01
				and b.top < s.top - 1e-3
				and s.top - b.top <= 0.5
				and (not under or b.top > under.top)
			then
				under = b
			end
		end
		for _, c in strips do
			if under and c ~= s and c ~= under and math.abs(c.top - s.top) < 0.01 and c.lo <= s.hi + 0.01 and c.hi >= s.lo - 0.01 then
				under = nil
			end
		end
		return under
	end
	for _, s in strips do
		s.under = stripUnder(s)
	end
	for _, r in repeats do
		r.under = if r.lying then stripUnder(r) else nil
	end

	local halfWidth = 0
	for _, s in strips do
		halfWidth = math.max(halfWidth, math.abs(s.lo), math.abs(s.hi))
	end

	return {
		name = model.Name,
		length = L,
		halfWidth = halfWidth,
		reach = halfWidth * 4, -- buildFromTemplate clamps tan(turn / 2) to 4
		strips = strips,
		repeats = repeats,
		info = string.format(
			"Template '%s' (length %.3g): %d stretched, %d tiled, %d repeating%s.",
			model.Name,
			L,
			counts.Stretch,
			counts.Tile,
			counts.Repeat,
			if merged > 0 then string.format("; merged %d touching parts", merged) else ""
		),
	}
end

-- A custom barrier (any part, MeshPart, union or Model) as a template for emitBarrier: it stands on its lowest
-- point, runs along the longer of its horizontal axes (from its pivot's heading) and is centered across it.
local function analyzeBarrier(inst: any): any
	local model
	if inst:IsA("BasePart") then
		local c = inst:Clone()
		if not c then
			error("'" .. inst:GetFullName() .. "' has Archivable turned off.", 0)
		end
		model = Instance.new("Model")
		model.Name = inst.Name
		c.Parent = model
	else
		model = inst:Clone()
		if not model then
			error("'" .. inst:GetFullName() .. "' has Archivable turned off.", 0)
		end
		if model.PrimaryPart then
			model.PrimaryPart = nil
		end
	end
	local pivot = if inst:IsA("BasePart") then inst.CFrame else inst:GetPivot()
	local look = Vector3.new(pivot.LookVector.X, 0, pivot.LookVector.Z)
	if look.Magnitude < 1e-3 then
		look = Vector3.new(pivot.UpVector.X, 0, pivot.UpVector.Z)
	end
	look = if look.Magnitude > 1e-3 then look.Unit else -Vector3.zAxis
	local frame = CFrame.fromMatrix(Vector3.zero, look:Cross(Vector3.yAxis).Unit, Vector3.yAxis, -look)
	-- (what's left out of it, RoadMode = Ignore, like an example's labelled guide, takes no room)
	local function ignored(d: any): boolean
		while d ~= model do
			if d:GetAttribute("RoadMode") == "Ignore" then
				return true
			end
			d = d.Parent
		end
		return false
	end
	local function extent()
		local inv = frame:Inverse()
		local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and not ignored(d) then
				local a, b = bounds(inv * d.CFrame, d.Size)
				lo, hi = lo:Min(a), hi:Max(b)
			end
		end
		return lo, hi
	end
	local lo, hi = extent()
	if lo.X == math.huge then
		error("Barrier '" .. inst.Name .. "' contains no parts.", 0)
	end
	if hi.X - lo.X > hi.Z - lo.Z then
		frame *= CFrame.Angles(0, math.pi / 2, 0)
		lo, hi = extent()
	end
	model.WorldPivot = CFrame.new(frame * Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)) * frame
	local tpl = analyzeTemplate(model, "Z")
	local x0, x1 = math.huge, -math.huge
	for _, list in { tpl.strips, tpl.repeats } do
		for _, u in list do
			x0, x1 = math.min(x0, u.lo), math.max(x1, u.hi)
			if S.BarrierFit == "Tile" and list == tpl.strips then
				u.tile = true
			end
		end
	end
	return {
		strips = tpl.strips, repeats = tpl.repeats, lo = x0, hi = x1, width = x1 - x0, length = tpl.length,
		pullBack = 3 * LEVEL_STEP, inset = LEVEL_STEP,
	}
end

-- The barrier settings as a template for emitBarrier: strips stretched along each run, repeats (posts) spaced along
-- it; x across the barrier (+ = away from the road), y up from the road surface. Blocks and posts reach down into the
-- road by BARRIER_SINK (no further than a level step above its bottom), and by the lift where it steps.
local function barrierTemplate(): any
	if S.BarrierType == "Custom" then
		local inst: any = getTemplate("Barrier")
		if not inst then
			error("Barrier Type is Custom, but no barrier is set: select a part, mesh, union or model, then press "
				.. "'Use Selected As Custom Barrier'.", 0)
		end
		return analyzeBarrier(inst)
	end
	local T, h = S.Thickness, S.BarrierHeight
	local sink = math.max(math.min(BARRIER_SINK, T - LEVEL_STEP), 0.01)
	local function part(name: string, size: any): any
		local p: any = Instance.new(if S.BarriersAs == "MeshPart" then "MeshPart" else "Part")
		p.Name = name
		p.Anchored = true
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		Materials.paint(p, "BarrierMaterial")
		p.Color = toColor(S.BarrierColor)
		p.Size = size
		return p
	end
	local function strip(name: string, x: number, w: number, top: number, height: number, thicken: boolean): any
		local size = Vector3.new(w, height, 1)
		return {
			base = part(name, size), x = x, y = top - height / 2, rot = CFrame.identity, size = size,
			axis = 3, yAxis = 2, thicken = thicken, tile = false, lo = x - w / 2, hi = x + w / 2,
		}
	end
	if S.BarrierType == "Guardrail" then
		-- a rail facing the road on posts set behind it
		local rail: number = math.max(0.5, h * 0.3)
		local repeats: { any } = {}
		if S.PostSpacing > 0 then
			local top = h - 0.15
			table.insert(repeats, {
				base = part("Post", Vector3.new(0.45, top + sink, 0.45)), isModel = false, partCount = 1,
				x = 0.125, y = (top - sink) / 2, rot = CFrame.identity, thicken = true,
				spacing = S.PostSpacing, phase = S.PostSpacing / 2, back = 0.225, front = 0.225,
			})
		end
		return {
			strips = { strip("Guardrail", -0.275, 0.35, h, rail, false) },
			repeats = repeats, lo = -0.45, hi = 0.35, width = 0.8, length = 1, pullBack = 3 * LEVEL_STEP, inset = LEVEL_STEP,
		}
	end
	local w = S.BarrierWidth
	return {
		strips = { strip("Barrier", 0, w, h, h + sink, true) },
		repeats = {}, lo = -w / 2, hi = w / 2, width = w, length = 1, pullBack = 3 * LEVEL_STEP, inset = LEVEL_STEP,
	}
end

-- The sidewalk settings as a template for emitBarrier, laid along the road's edge: a slab from there out to the
-- Sidewalk Width, its top Curb Height above the road and reaching down through it to a level step above its bottom
-- (so the two bottoms never lie in one plane where the road's edge leans out under it; its side facing the road is the
-- curb), plus a curb strip of its own along the road when Curb Width is set. x across (+ = away from the road), y up
-- from the road surface. One part (two with a curb) per straight run. Detailed (Sidewalk Style): the curb's top edge on
-- the road side rounded (a cylinder along it over a strip a rounding lower: two parts more a run), the slab in tiles
-- Sidewalk Joints long a groove apart (over a thin plate, their floor: one part more a run), and ramp = the parts the
-- ramps at an intersection's corners are made from (see Plan2.cornerRamp).
local function sidewalkTemplate(): any
	local T, h, w = S.Thickness, S.CurbHeight, S.SidewalkWidth
	local depth = h + math.max(T - LEVEL_STEP, 0.01)
	local bottom = h - depth
	local cw = math.clamp(S.CurbWidth, 0, w)
	if S.CurbMaterial == S.SidewalkMaterial and toColor(S.CurbColor) == toColor(S.SidewalkColor) then
		-- a curb looking just like the sidewalk is part of its slab (one part per run, no seam)
		cw = 0
	end
	local detailed = S.SidewalkStyle == "Detailed"
	-- (the rounding of the strip along the road, the curb's or without one the slab's; a groove's width and depth)
	local round = if detailed then math.clamp(S.CurbRounding, 0, math.min(h, if cw > 0 then cw else w) * 0.8) else 0
	round = if round >= 0.05 then round else 0
	local joints = if detailed and S.SidewalkJoints >= 1 then S.SidewalkJoints else 0
	local grooveW, grooveD = 0.12, math.min(0.06, h * 0.3)
	local strips = {}
	local function part(name: string, materialKey: string, color: any, shape: string?): any
		local p: any = Instance.new(if shape == "Wedge"
			then "WedgePart"
			elseif shape == nil and S.SidewalksAs == "MeshPart" then "MeshPart"
			else "Part")
		p.Name = name
		p.Anchored = true
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		Materials.paint(p, materialKey)
		p.Color = toColor(color)
		if shape == "Cylinder" then
			p.Shape = Enum.PartType.Cylinder
		end
		return p
	end
	-- a strip from x0 to x1 across, from bottom up to top (extra: what else it has, see emitBarrier)
	local function strip(name: string, x0: number, x1: number, materialKey: string, color: any, top: number, low: number, extra: any?)
		if x1 - x0 < 0.05 then
			return
		end
		local p = part(name, materialKey, color)
		local size = Vector3.new(x1 - x0, top - low, 1)
		p.Size = size
		local s: any = {
			base = p, x = (x0 + x1) / 2, y = (top + low) / 2, rot = CFrame.identity, size = size,
			axis = 3, yAxis = 2, thicken = true, tile = false, lo = x0, hi = x1,
		}
		for k, v in extra or {} do
			s[k] = v
		end
		table.insert(strips, s)
	end
	-- the slab from x0 to x1: in tiles a groove apart, with joints, over the grooves' floor (a hair in from its sides and
	-- short of its ends, more than a rounding is, so none of its faces lies in theirs)
	local function slab(name: string, x0: number, x1: number, materialKey: string, color: any)
		strip(name, x0, x1, materialKey, color, h, bottom, if joints > 0 then { tile = true, groove = grooveW } else nil)
		if joints > 0 then
			strip(name, x0 + 0.005, x1 - 0.005, materialKey, color, h - grooveD, h - grooveD - 0.1, { thicken = false, shrink = 0.02 })
		end
	end
	-- the strip along the road, out to x1: its top edge on the road side rounded (the rounding a cylinder along the run,
	-- its top flush with the strip's and its side with the face under it, which stops a rounding lower)
	local function edge(name: string, x1: number, materialKey: string, color: any, tiled: boolean)
		if round <= 0 then
			if tiled then
				slab(name, 0, x1, materialKey, color)
			else
				strip(name, 0, x1, materialKey, color, h, bottom)
			end
			return
		end
		strip(name, 0, round, materialKey, color, h - round, bottom)
		if tiled then
			slab(name, round, x1, materialKey, color)
		else
			strip(name, round, x1, materialKey, color, h, bottom)
		end
		local p = part(name, materialKey, color, "Cylinder")
		local size = Vector3.new(1, 2 * round, 2 * round)
		p.Size = size
		table.insert(strips, {
			base = p, x = round, y = h - round, rot = CFrame.Angles(0, math.pi / 2, 0), size = size, axis = 1, yAxis = 2,
			thicken = false, tile = false, lo = 0, hi = 2 * round, shrink = 0.01,
		})
	end
	if cw > 0 then
		slab("Sidewalk", cw, w, "SidewalkMaterial", S.SidewalkColor)
		edge("Curb", cw, "CurbMaterial", S.CurbColor, false)
	else
		edge("Sidewalk", w, "SidewalkMaterial", S.SidewalkColor, true)
	end
	-- the corners' ramps (see emitCorner): a wedge down to the road, a block under it, a tactile pad and its domes
	local ramp: any = nil
	if detailed and S.CornerRamps then
		ramp = {
			slope = part("CurbRamp", "SidewalkMaterial", S.SidewalkColor, "Wedge"), under = part("CurbRamp", "SidewalkMaterial", S.SidewalkColor),
			h = h, down = depth - h, w = w,
		}
		if S.TactilePaving == "Textured" or S.TactilePaving == "Domes" then
			for _, k in { "pad", "dome" } do
				if k == "pad" or S.TactilePaving == "Domes" then
					-- (the pad a block: a plain MeshPart brick with Sidewalks: MeshPart; the domes cylinders)
					local p: any = Instance.new(if k == "pad" and S.SidewalksAs == "MeshPart" then "MeshPart" else "Part")
					p.Name = "TactilePaving"
					p.Anchored, p.CanTouch, p.CanCollide, p.CanQuery, p.CastShadow = true, false, false, false, false
					p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
					p.Material = if k == "pad" and S.TactilePaving == "Textured" then Enum.Material.DiamondPlate else Enum.Material.SmoothPlastic
					p.Color = toColor(S.TactileColor)
					if k == "dome" then
						p.Shape = Enum.PartType.Cylinder
					end
					ramp[k] = p
				end
			end
		end
	end
	return {
		strips = strips, repeats = {}, lo = 0, hi = w, width = w, length = if joints > 0 then joints else 1, pullBack = LEVEL_STEP,
		ramp = ramp,
	}
end

-- A platform part (Platform Material and Color, casting shadows like the road): a block (a plain MeshPart brick with
-- Platform: MeshPart), or shape "Wedge" or "Cylinder", its size set where it is placed.
local function platformPart(shape: string?): any
	local p: any = Instance.new(if shape == "Wedge"
		then "WedgePart"
		elseif shape == nil and S.PlatformAs == "MeshPart" then "MeshPart"
		else "Part")
	p.Name = "Platform"
	p.Anchored = true
	p.CanTouch = false
	p.CastShadow = S.RoadShadows
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	Materials.paint(p, "PlatformMaterial")
	p.Color = toColor(S.PlatformColor)
	if shape == "Cylinder" then
		p.Shape = Enum.PartType.Cylinder
	end
	return p
end

-- How far a platform's top reaches up into the road's slab, from its bottom (enough to stay in it where the road's own
-- pieces and the platform's meet a little differently).
local function platformOverlap(): number
	return math.min(0.25, S.Thickness / 2)
end

-- The Platform under a road as a template for emitBarrier along a line: one slab spanning lo..hi across it (+ = its
-- right), its top rise (default platformOverlap()) up into the road's slab, down to Platform Depth below the road's
-- bottom.
local function platformTemplate(lo: number, hi: number, rise: number?): any
	local T, k = S.Thickness, rise or platformOverlap()
	local height = math.max(k + math.max(S.PlatformDepth, 0.05), 0.05)
	local size = Vector3.new(hi - lo, height, 1)
	local p = platformPart()
	p.Size = size
	return {
		strips = {
			{
				base = p, x = (lo + hi) / 2, y = -(T - k) - height / 2, rot = CFrame.identity, size = size,
				axis = 3, yAxis = 2, thicken = false, tile = false, lo = lo, hi = hi, whole = true,
			},
		},
		repeats = {}, lo = lo, hi = hi, width = hi - lo, length = 1, pullBack = 2 * LEVEL_STEP, levelStep = 0.01, fixed = true,
		overreach = 2 * LEVEL_STEP,
	}
end

-- A platform's strip along a road's edge, out w from it under a sidewalk and the overhang (as a template for
-- emitBarrier along the edge, + = away from the road), its top and bottom as platformTemplate's.
local function platformEdgeTemplate(w: number, rise: number?, under: number?): any
	local T, k = S.Thickness, rise or platformOverlap()
	local height = math.max(k + math.max(S.PlatformDepth, 0.05), 0.05)
	-- (under: how far it reaches in under the road from its edge too)
	local lo = -(under or 0)
	local size = Vector3.new(w - lo, height, 1)
	local p = platformPart()
	p.Size = size
	return {
		strips = {
			{
				base = p, x = (lo + w) / 2, y = -(T - k) - height / 2, rot = CFrame.identity, size = size,
				axis = 3, yAxis = 2, thicken = false, tile = false, lo = lo, hi = w, whole = true,
			},
		},
		repeats = {}, lo = lo, hi = w, width = w - lo, length = 1, pullBack = 2 * LEVEL_STEP, levelStep = 0.01, fixed = true,
		overreach = 2 * LEVEL_STEP,
	}
end

local function barriersOn()
	return S.LeftBarrier or S.RightBarrier or (S.MedianBarrier and S.TwoWay)
end

-- Model Template roads where they meet other roads, as functions of one table (the script's main chunk has room for
-- only so many locals): levels (how a template road's pieces alternate height at bends), profile (what its parts are
-- to a junction), analyze (the template in force, analyzed), batch (a build analyzing each template once), context (its
-- junction context, as roadContext's), walk / walkWidth (the sidewalk laid round a junction's corner from a road's
-- side), build (a template road built where it meets other roads).
local TemplateRoad: any = {}
-- (where a corner's sidewalk carries a template road's verge on, round a junction's curb return, it runs on straight
-- along that road's edge this far first, or after, the verge stopping square there: see emitCorner)
TemplateRoad.LEAD = 2

-- Which level each piece of centerline pd sits at (0, 1, or 2 closing a loop): pieces only alternate height where
-- their ends overlap (at bends), so straight climbs stay seamless.
function TemplateRoad.levels(pd: any): { number }
	local count = #pd.segs
	local level = table.create(count, 0)
	local function bends(v: number): boolean
		return math.abs(pd.turn[v] or 0) >= 1e-3
	end
	for i = 2, count do
		level[i] = if bends(i) then 1 - level[i - 1] else level[i - 1]
	end
	if pd.closed and count > 2 and bends(1) and level[count] == level[1] then
		level[count] = if bends(count) and level[count - 1] == 1 then 2 else 1
	end
	return level
end

-- What template tpl's parts are where it meets other roads (kept as tpl.profile): its deck (the road surface: the
-- strips level with its main one, the widest near the path's height (one under the path preferred), in its look)
-- from dLo to dHi across, halfW (its edge, as far out as the deck reaches either way: roads meet it there), top (the
-- deck's top, above the path) and thick (its depth); each strip's and repeat's place across it, zone[u] = "deck",
-- "verge" (wholly beyond the deck, side[u] = 1 its right, -1 its left), "edge" (on the deck by its edge on that side:
-- an edge line, a rail) or "core" (in its middle: lines, medians, barriers); patches (spans across of the deck under
-- its middle's raised parts that no deck part covers, filled where those open); verge[side] (that side's verge as a
-- template for emitBarrier, to lay round a junction's corner: x out from the deck's edge, y up from its top) and
-- vergeW[side] (its width); symmetric (whether it looks the same run either way). Nil if it has no deck.
function TemplateRoad.profile(tpl: any): any
	local function width(s: any): number
		return s.hi - s.lo
	end
	local function holds(s: any): boolean
		return s.lo <= 1e-3 and s.hi >= -1e-3
	end
	local main: any = nil
	for _, s in tpl.strips do
		if not s.under and s.top >= -0.5 and s.top <= 0.5 then
			if not main or (holds(s) and not holds(main)) or (holds(s) == holds(main) and width(s) > width(main)) then
				main = s
			end
		end
	end
	if not main then
		for _, s in tpl.strips do
			if not s.under and (not main or width(s) > width(main)) then
				main = s
			end
		end
	end
	if not main then
		return nil
	end
	local base = main.base
	local deck, spans = {}, {}
	local dLo, dHi = main.lo, main.hi
	for _, s in tpl.strips do
		local p = s.base
		if s == main or (not s.under and math.abs(s.top - main.top) <= 0.05 and p.Material == base.Material
			and p.MaterialVariant == base.MaterialVariant and p.Color == base.Color and p.Transparency == base.Transparency)
		then
			deck[s] = true
			table.insert(spans, { s.lo, s.hi })
			dLo, dHi = math.min(dLo, s.lo), math.max(dHi, s.hi)
		end
	end
	local halfW = math.max(-dLo, dHi)
	if halfW < 0.5 then
		return nil
	end
	local zone, sideOf = {}, {}
	local inset = halfW - math.max(3, 0.35 * halfW)
	for _, list in { tpl.strips, tpl.repeats } do
		for _, u in list do
			local x = (u.lo + u.hi) / 2
			if deck[u] then
				zone[u], sideOf[u] = "deck", 0
			elseif u.hi <= dLo + 0.05 then
				zone[u], sideOf[u] = "verge", -1
			elseif u.lo >= dHi - 0.05 then
				zone[u], sideOf[u] = "verge", 1
			elseif x >= inset or u.hi > dHi + 0.05 then
				zone[u], sideOf[u] = "edge", 1
			elseif -x >= inset or u.lo < dLo - 0.05 then
				zone[u], sideOf[u] = "edge", -1
			else
				zone[u], sideOf[u] = "core", 0
			end
		end
	end
	-- the deck under the middle's raised parts (a median, a barrier between two roadways), where no deck part is
	table.sort(spans, function(a: any, b: any): boolean
		return a[1] < b[1]
	end)
	local bare: { any } = {}
	for _, s in tpl.strips do
		if zone[s] == "core" and not s.under then
			local at = s.lo
			for _, sp in spans do
				if sp[2] > at and sp[1] < s.hi then
					if sp[1] > at + 0.01 then
						table.insert(bare, { at, sp[1] })
					end
					at = math.max(at, sp[2])
				end
			end
			if s.hi > at + 0.01 then
				table.insert(bare, { at, s.hi })
			end
		end
	end
	table.sort(bare, function(a: any, b: any): boolean
		return a[1] < b[1]
	end)
	local patches: { any } = {}
	for _, b in bare do
		local last = patches[#patches]
		if last and b[1] <= last[2] + 0.01 then
			last[2] = math.max(last[2], b[2])
		else
			table.insert(patches, { b[1], b[2] })
		end
	end
	-- each side's verge, as emitBarrier lays a sidewalk: out from the deck's edge (the far side's mirrored)
	local verge, vergeW = {}, { [1] = 0, [-1] = 0 }
	for _, side in { 1, -1 } do
		local strips, lo, hi = {}, math.huge, -math.huge
		for _, s in tpl.strips do
			if zone[s] == "verge" and sideOf[s] == side then
				local a = if side > 0 then s.lo - halfW else -s.hi - halfW
				local b = if side > 0 then s.hi - halfW else -s.lo - halfW
				local c = table.clone(s)
				-- (half a level step up: laid round a corner its runs' levels are whole steps (see emitBarrier), so none lies
				-- in one plane with a Generated sidewalk's beside it)
				c.x, c.lo, c.hi, c.y, c.under = (a + b) / 2, a, b, s.y - main.top + 0.0025, nil
				table.insert(strips, c)
				lo, hi = math.min(lo, a), math.max(hi, b)
			end
		end
		if #strips > 0 then
			verge[side] = {
				strips = strips, repeats = {}, lo = lo, hi = hi, width = hi - lo, length = tpl.length, pullBack = LEVEL_STEP,
			}
			vergeW[side] = hi
		end
	end
	-- (the same run either way: each part off the middle has its mirror image across it)
	local tally = {}
	for _, list in { tpl.strips, tpl.repeats } do
		for _, u in list do
			local x = (u.lo + u.hi) / 2
			if math.abs(x) > 0.01 then
				local p = u.base
				local key = string.format("%.2f|%.2f|%.2f|%s|%s", math.abs(x), u.top or 0, u.hi - u.lo, p.Name,
					if p:IsA("BasePart") then tostring(p.Material) .. tostring(p.Color) else p.ClassName)
				tally[key] = (tally[key] or 0) + (if x > 0 then 1 else -1)
			end
		end
	end
	local symmetric = true
	for _, n in tally do
		symmetric = symmetric and n == 0
	end
	local h = if main.yAxis == 1 then main.size.X elseif main.yAxis == 2 then main.size.Y elseif main.yAxis == 3
		then main.size.Z else nil
	return {
		main = main, deck = deck, dLo = dLo, dHi = dHi, halfW = halfW, top = main.top, thick = h or 1, zone = zone,
		side = sideOf, patches = patches, verge = verge, vergeW = vergeW, symmetric = symmetric,
	}
end

-- The template in force (S.Template, S.TemplateAxis), analyzed (see analyzeTemplate), its profile as tpl.profile; in a
-- batch, each template analyzed once.
function TemplateRoad.analyze(): any
	local model: any, axis: any = currentTemplate()
	local kept = TemplateRoad.kept
	local hit = kept and kept[model]
	if hit and hit.axis == axis then
		return hit.tpl
	end
	local tpl = analyzeTemplate(model, axis)
	tpl.profile = TemplateRoad.profile(tpl)
	if kept then
		kept[model] = { axis = axis, tpl = tpl }
	end
	return tpl
end

-- fn(...), each template analyzed once for all of it (a build rebuilding many roads); returns what fn does.
function TemplateRoad.batch(fn: any, ...): ...any
	if TemplateRoad.kept then
		return fn(...)
	end
	TemplateRoad.kept = {}
	local results = table.pack(pcall(fn, ...))
	TemplateRoad.kept = nil
	if not results[1] then
		error(results[2], 0)
	end
	return table.unpack(results, 2, results.n)
end

-- Lays template strip s along polyline poly (from offsetPath), one piece per run (tiles of tileLen if tiled),
-- each reaching down by the lift at its ends when it is a block.
local function layOverlay(parent: any, s: any, poly: any, lift: any, closed: boolean, tileLen: number): number
	local m, made = #poly, 0
	local h = if s.yAxis == 1 then s.size.X elseif s.yAxis == 2 then s.size.Y else s.size.Z
	eachRun(poly, closed, s.hi - s.lo, function(i: number, runs: number, a: any, b: any)
		local extra: number = if s.thicken then math.max(lift[i], lift[i % m + 1]) else 0
		local len = (b - a).Magnitude
		local d = (b - a) / len
		local r, u = frameFor(d)
		local pieces = if s.tile then math.max(1, math.round(len / tileLen)) else 1
		local pieceLen = len / pieces
		s.base.Size = withLength(if extra > 0 then withLength(s.size, s.yAxis, h + extra) else s.size, s.axis, pieceLen)
		local up = s.y + levelOf(i, runs, closed) * 0.005 - extra / 2
		for k = 0, pieces - 1 do
			local p = s.base:Clone()
			p.CFrame = CFrame.fromMatrix(a + d * (pieceLen * (k + 0.5)) + u * up, r, u, -d) * s.rot
			p.Parent = parent
		end
		made += pieces
	end)
	return made
end

local function buildFromTemplate(pd: any, tpl: any): (any, any)
	local segs, closed = pd.segs, pd.closed
	local n, segCount = #pd.path, #segs
	local model = Instance.new("Model")
	model.Name = "Road"
	local stats = { strip = 0, rep = 0 }

	local tans = table.create(n, 0)
	for v, phi in pd.turn do
		tans[v] = math.clamp(math.tan(phi / 2), -4, 4)
	end

	-- overlays follow the steps of the strip under them along their own line, on roads that climb while turning
	local function overlayPath(o)
		local b = o.under
		for i, sg in segs do
			local t0, t1 = tans[i], tans[i % n + 1]
			sg.e0 = math.max(b.lo * t0, b.hi * t0) / sg.flat
			sg.e1 = math.max(b.lo * t1, b.hi * t1) / sg.flat
		end
		return offsetPath(pd.path, segs, closed, {}, o.x, math.max(-b.lo, b.hi), o.hi - o.lo)
	end
	local laid = {}
	for _, s in tpl.strips do
		if s.under then
			local poly, lift, adjusted = overlayPath(s)
			if adjusted then
				laid[s] = true
				stats.strip += layOverlay(model, s, poly, lift, closed, tpl.length)
			end
		end
	end

	local level = TemplateRoad.levels(pd)

	for i, sg in segs do
		local t0, t1 = tans[i], tans[i % n + 1]
		local raise = level[i] * LEVEL_STEP
		sg.raise = raise
		local frame = CFrame.fromMatrix(sg.a, sg.r, sg.u, -sg.d)
		for _, s in tpl.strips do
			if laid[s] then
				continue
			end
			-- per-strip miter: the strip's edge on the outside of the turn lands exactly on the bisector
			local e0 = math.max(s.lo * t0, s.hi * t0) / sg.flat
			local e1 = math.max(s.lo * t1, s.hi * t1) / sg.flat
			local len = sg.len + e0 + e1
			if len > 0.05 then
				local pieces = if s.tile then math.max(1, math.round(len / tpl.length)) else 1
				local pieceLen = len / pieces
				s.base.Size = withLength(s.size, s.axis, pieceLen)
				for k = 0, pieces - 1 do
					local p = s.base:Clone()
					p.CFrame = frame * CFrame.new(s.x, s.y + raise, e0 - pieceLen * (k + 0.5)) * s.rot
					p.Parent = model
				end
				stats.strip += pieces
			end
		end
	end

	local csegm = table.create(segCount + 1, 0)
	for i, sg in segs do
		csegm[i + 1] = csegm[i] + sg.len
	end
	local total = csegm[segCount + 1]
	local function frameAt(s)
		local lo, hi = 1, segCount
		while lo < hi do
			local mid = (lo + hi + 1) // 2
			if csegm[mid] <= s then
				lo = mid
			else
				hi = mid - 1
			end
		end
		local sg = segs[lo]
		return CFrame.fromMatrix(sg.a + sg.d * (s - csegm[lo]), sg.r, sg.u, -sg.d)
	end

	for _, r in tpl.repeats do
		-- stretch the spacing slightly so a whole number of repeats fits the road
		local count = math.max(1, math.round(total / r.spacing))
		local scale = total / (count * r.spacing)
		-- lying overlays (dashes) are laid along their line like markings where the road climbs while turning or
		-- changes grade, so they follow the steps and crests between pieces
		local lineLen, piece
		if r.under then
			local poly, lift, adjusted, chordDip = overlayPath(r)
			local function grade(i)
				local v = poly[i + 1] - poly[i]
				return v.Y / math.max(Vector3.new(v.X, 0, v.Z).Magnitude, 1e-3)
			end
			for i = 2, #poly - 1 do
				adjusted = adjusted or math.abs(grade(i) - grade(i - 1)) > 1e-3
			end
			if adjusted then
				lineLen, piece = walker(poly, closed, lift, chordDip)
			end
		end
		local h = if not piece then 0 elseif r.yAxis == 1 then r.size.X elseif r.yAxis == 2 then r.size.Y else r.size.Z
		for k = 0, count - 1 do
			local s = (r.phase + k * r.spacing) * scale
			if closed or (s - r.back >= -0.01 and s + r.front <= total + 0.01) then
				local c = r.base:Clone()
				if piece then
					local at = s * lineLen / total
					local a, b, reach = piece(at - r.back, at + r.front)
					local len = (b - a).Magnitude
					local d = (b - a) / len
					local right, u = frameFor(d)
					c.Size = withLength(withLength(r.size, r.yAxis, h + reach), r.axis, len)
					c.CFrame = CFrame.fromMatrix((a + b) / 2 + u * (r.y - reach / 2), right, u, -d) * r.rot
				else
					local cf = frameAt(s) * CFrame.new(r.x, r.y, 0) * r.rot
					if r.isModel then
						c:PivotTo(cf)
					else
						c.CFrame = cf
					end
				end
				c.Parent = model
				stats.rep += r.partCount
			end
		end
	end

	stats.total = stats.strip + stats.rep
	return model, stats
end

--------------------------------------------------------------------------------
-- Piece sources (Part or MeshPart templates)
--------------------------------------------------------------------------------

local meshCache = {}

local function assetUri(id)
	local num = id:match("^%s*(%d+)%s*$")
	return if num then "rbxassetid://" .. num else id
end

local function loadMesh(id)
	local uri = assetUri(id)
	local key = uri .. "|" .. S.MeshCollision
	if meshCache[key] then
		return meshCache[key]
	end
	local fidelity = Enum.CollisionFidelity[S.MeshCollision]
	local ok, result = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromUri(uri), {
			CollisionFidelity = fidelity,
			RenderFidelity = Enum.RenderFidelity.Automatic,
		})
	end)
	if not ok then
		-- older Studio builds only have the InsertService variant
		ok, result = pcall(function()
			return InsertService:CreateMeshPartAsync(uri, fidelity, Enum.RenderFidelity.Automatic)
		end)
	end
	if not ok then
		error("Could not load mesh " .. uri .. ": " .. tostring(result), 0)
	end
	meshCache[key] = result
	return result
end

local function finishBase(base: any, marking: boolean): any
	base.Anchored = true
	base.CanTouch = false
	-- a flat road's shadow lands under itself, so skipping it only saves shadow-map work
	base.CastShadow = not marking and S.RoadShadows
	if marking then
		-- (Markings Can Collide: off, nothing bumps over them and raycasts pass through)
		base.CanCollide = S.MarkingsCollide == true
		base.CanQuery = S.MarkingsCollide == true
	end
	return base
end

-- variant: the MaterialVariant (custom material) name, if any; mesh: a plain MeshPart brick instead of a block Part
local function partBase(color: any, material: any, marking: boolean, shape: any?, variant: string?, mesh: boolean?): any
	local p = Instance.new(if mesh and not shape then "MeshPart" else "Part")
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material
	p.MaterialVariant = variant or ""
	if shape then
		p.Shape = shape
	end
	return finishBase(p, marking)
end

-- useMesh: a custom mesh (template or mesh ID); else plain: a plain MeshPart brick, not a Part
local function makeSource(
	useMesh: boolean,
	template: any,
	meshId: string,
	marking: boolean,
	color: any,
	material: any,
	variant: string?,
	plain: boolean?
): any
	if not useMesh then
		return { base = partBase(color, material, marking, nil, variant, plain), tile = 0 }
	end
	local base
	if template and template.Parent then
		base = template:Clone()
		if not base then
			error("Template '" .. template.Name .. "' has Archivable turned off.", 0)
		end
		if marking then
			base.Color = color
		end
	elseif meshId ~= "" then
		base = loadMesh(meshId):Clone()
		base.Color = color
		base.Material = material
		base.MaterialVariant = variant or ""
	else
		error((if marking then "Lines Use Custom Mesh" else "Road Uses Custom Mesh")
			.. " is on, but no template or mesh ID is set (MeshParts tab).", 0)
	end
	return {
		base = finishBase(base, marking),
		axisX = S.MeshAxis == "X",
		tile = if marking then 0 else S.MeshTile,
	}
end

local TEXTURE_CACHE_KEY = "RoadBuilder_MarkingTextures_v1"

-- Union Parts: model's plain parts (blocks, wedges, cylinders; not MeshParts, nor parts carrying anything such as a decal
-- or texture) merged into unions, model by model (sub-models and folders each on their own): those of one look
-- (material, variant, transparency, reflectance, collision, shadows; each keeps its own color) in batches of up to 40
-- lying near one another, each batch's union taking the name most of them had. A batch whose union fails stays as parts.
-- op(first, others) makes a union (default first:UnionAsync(others), precise collisions where they collide). Returns
-- the parts taken in and the unions made.
function Materials.unionModel(model: any, op: any?): (number, number)
	local unite: any = op
		or function(first: any, others: { any }): any
			return first:UnionAsync(others, if first.CanCollide
				then Enum.CollisionFidelity.PreciseConvexDecomposition
				else Enum.CollisionFidelity.Box)
		end
	local taken, made = 0, 0
	local function visit(container: any)
		local groups: { [string]: { any } } = {}
		for _, c in container:GetChildren() do
			if c:IsA("Model") or c:IsA("Folder") then
				visit(c)
			elseif (c.ClassName == "Part" or c.ClassName == "WedgePart" or c.ClassName == "CornerWedgePart")
				and #c:GetChildren() == 0
			then
				local key = table.concat({
					tostring(c.Material), tostring(c.MaterialVariant), tostring(c.Transparency), tostring(c.Reflectance),
					tostring(c.CanCollide), tostring(c.CastShadow), tostring(c.CanQuery), tostring(c.CanTouch),
				}, "|")
				groups[key] = groups[key] or {}
				table.insert(groups[key], c)
			end
		end
		for _, list in groups do
			if #list >= 2 then
				-- (near one another: in order along the way they spread furthest)
				local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
				for _, p in list do
					lo, hi = lo:Min(p.CFrame.Position), hi:Max(p.CFrame.Position)
				end
				local span = hi - lo
				local axis = if span.X >= span.Z then Vector3.xAxis else Vector3.zAxis
				table.sort(list, function(a: any, b: any): boolean
					return a.CFrame.Position:Dot(axis) < b.CFrame.Position:Dot(axis)
				end)
				for first = 1, #list, 40 do
					local batch = table.move(list, first, math.min(first + 39, #list), 1, {})
					if #batch >= 2 then
						local names: { [string]: number } = {}
						local name, most = batch[1].Name, 0
						for _, p in batch do
							names[p.Name] = (names[p.Name] or 0) + 1
							if names[p.Name] > most then
								name, most = p.Name, names[p.Name]
							end
						end
						local ok, union = pcall(unite, batch[1], table.move(batch, 2, #batch, 1, {}))
						if ok and union then
							union.Name = name
							union.UsePartColor = false
							union.Anchored = true
							union.Material, union.MaterialVariant = batch[1].Material, batch[1].MaterialVariant
							union.CanCollide, union.CanTouch, union.CanQuery = batch[1].CanCollide, batch[1].CanTouch, batch[1].CanQuery
							union.CastShadow = batch[1].CastShadow
							union.Parent = container
							for _, p in batch do
								p:Destroy()
							end
							taken += #batch
							made += 1
						end
					end
				end
			end
		end
	end
	visit(model)
	return taken, made
end

-- What a marking texture shows across the road (see bakeMarkingImage): bands { lo, hi (lateral offsets, + right), color,
-- dashed }, the bike lanes' paint first (Bike Lanes In Texture), then the lines over it. bw as for laneLayout.
function Materials.markingContent(bw: number?): { any }
	local lw = S.LineWidth
	local lines: any, layout: any = markingLines(bw)
	local out: { any } = {}
	if S.BikeLanesInTexture and S.BikeLanePaint then
		for _, side in { 1, -1 } do
			local b = layout.spans[side].bike
			if b then
				table.insert(out, {
					lo = if side > 0 then b[1] else -b[2], hi = if side > 0 then b[2] else -b[1], color = toColor(S.BikeLaneColor),
					dashed = false,
				})
			end
		end
	end
	for _, line in lines do
		table.insert(out, {
			lo = line[1] - lw / 2, hi = line[1] + lw / 2, color = toColor(if line[3] then S.CenterColor else S.MarkingColor),
			dashed = line[2] == "Dashed",
		})
	end
	return out
end

-- bw = width of the barriers in use (they can move the lines; see laneLayout). symbols: the key of the bike symbols'
-- image instead (Bike Lanes In Texture, see bakeMarkingImage).
local function markingTextureKey(bw: number?, symbols: boolean?): string
	if symbols then
		local layout: any = laneLayout(if barriersOn() then bw else nil)
		local parts = { "bike symbols", S.Width, math.max(S.BikeSymbolSpacing, 10), tostring(S.TwoWay), table.concat(S.MarkingColor, ",") }
		for _, side in { 1, -1 } do
			local b = layout.spans[side].bike
			table.insert(parts, if b then string.format("%.4f %.4f", b[1], b[2]) else "-")
		end
		return table.concat(parts, "|")
	end
	local key = table.concat({
		S.Width, S.LineWidth, S.EdgeInset, tostring(S.TwoWay), S.LanesPerDirection, S.CenterLine, S.LaneLines,
		tostring(S.EdgeLines), S.DashLength, S.GapLength, table.concat(S.CenterColor, ","), table.concat(S.MarkingColor, ","),
	}, "|")
	-- barriers, emergency lanes and a median can move the lines (see laneLayout)
	if S.TwoWay and S.MedianType ~= "None" then
		key ..= "|" .. S.MedianType .. "|" .. S.MedianWidth
	end
	if not S.TwoWay and S.OneWayLeftEdge == "Center Color" then
		key ..= "|left edge in center color"
	end
	if (bw and barriersOn()) or S.LeftShoulder or S.RightShoulder or S.LeftBikeLane or S.RightBikeLane then
		local layout: any = laneLayout(if barriersOn() then bw else nil)
		key ..= string.format("|%.4f|%.4f", layout.innerR :: number, layout.median :: number)
	end
	if S.LeftBikeLane or S.RightBikeLane then
		key ..= string.format("|bike %s %s", tostring(S.LeftBikeLane), tostring(S.RightBikeLane))
		local content = Materials.markingContent(if barriersOn() then bw else nil)
		if S.BikeLanePosition ~= DEFAULTS.BikeLanePosition or S.BikeLanesInTexture then
			-- (where its lines and paint lie: past an emergency lane, or painted in)
			local bands = {}
			for _, c in content do
				table.insert(bands, string.format("%.3f %.3f %s", c.lo, c.hi, c.color:ToHex()))
			end
			key ..= "|bike bands " .. table.concat(bands, ";")
		end
	end
	-- (not the same mirrored: drawn as the face shows it, since this was put right; see bakeMarkingImage)
	local function seen(mirror: boolean): string
		local list = {}
		for _, c in Materials.markingContent(if barriersOn() then bw else nil) do
			local lo, hi = if mirror then -c.hi else c.lo, if mirror then -c.lo else c.hi
			table.insert(list, string.format("%.3f %.3f %s %s", lo, hi, c.color:ToHex(), tostring(c.dashed)))
		end
		table.sort(list)
		return table.concat(list, ";")
	end
	if seen(false) ~= seen(true) then
		key ..= "|as seen"
	end
	return key
end

local function cachedMarkingTexture(bw: number?, symbols: boolean?)
	local cache = plugin:GetSetting(TEXTURE_CACHE_KEY)
	return if type(cache) == "table" then cache[markingTextureKey(bw, symbols)] else nil
end

-- One tile = full road width x one dash period: across from the road's right edge to its left, as a Front-face Texture
-- shows it on a road piece laid face up (see emitStrip: the image's left at the piece's right, its top at its start),
-- the dashes centred in it (so either way along suits). symbols: instead the bike symbols' image (Bike Lanes In
-- Texture): one tile = full road width x Symbol Every studs, a bicycle in each bike lane in the middle of it, upright to
-- its traffic (see buildGenerated's bikeSymbols: white strokes and wheel rings, the paint showing through the rest).
local function bakeMarkingImage(bw: number?, symbols: boolean?): any
	local W: number = S.Width
	local period: number = S.DashLength + S.GapLength
	local content: { any } = if symbols then {} else Materials.markingContent(bw)
	local dashed = false
	for _, c in content do
		dashed = dashed or c.dashed
	end
	local size = Vector2.new(1024, if symbols then 1024 elseif dashed then 512 else 8)
	local img = AssetService:CreateEditableImage({ Size = size })
	if not img then
		error("Not enough memory to create the marking image.", 0)
	end
	img:DrawRectangle(Vector2.zero, size, Color3.new(), 1, Enum.ImageCombineType.Overwrite)
	for _, c in content do
		local x0 = math.clamp(math.round((W / 2 - c.hi) / W * size.X), 0, size.X - 1)
		local x1 = math.clamp(math.round((W / 2 - c.lo) / W * size.X), x0 + 1, size.X)
		local y0, y1 = 0, size.Y
		if c.dashed then
			y0 = math.round(S.GapLength / 2 / period * size.Y)
			y1 = math.max(y0 + 1, math.round((S.GapLength / 2 + S.DashLength) / period * size.Y))
		end
		img:DrawRectangle(Vector2.new(x0, y0), Vector2.new(x1 - x0, y1 - y0), c.color, 0, Enum.ImageCombineType.Overwrite)
	end
	if symbols then
		local layout: any = laneLayout(bw)
		local tile = math.max(S.BikeSymbolSpacing, 10)
		local white = toColor(S.MarkingColor)
		-- (as bikeSymbols draws them, in units: wheels' middles at x = -1 and 1, y up the bicycle; strokes 0.2 wide)
		local strokes = {
			{ -1, 0, -0.1, -0.02 }, { -0.36, 0.74, 0.695, 0.74 }, { 0.38, 1.02, 0.7, 1.02 }, { -0.64, 0.96, -0.24, 0.96 },
			{ -1, 0, -0.36, 0.74 }, { -0.1, -0.02, 0.769, 0.56 }, { -0.1, -0.02, -0.43, 0.95 }, { 1, 0, 0.6, 1.02 },
		}
		local function inside(x: number, y: number): boolean
			for _, w in { -1, 1 } do
				local d2 = (x - w) * (x - w) + y * y
				if d2 <= 0.72 * 0.72 and d2 >= 0.52 * 0.52 then
					return true
				end
			end
			for _, st in strokes do
				local dx, dy = st[3] - st[1], st[4] - st[2]
				local len = math.sqrt(dx * dx + dy * dy)
				if len > 1e-6 then
					local t = ((x - st[1]) * dx + (y - st[2]) * dy) / len
					local n = math.abs((x - st[1]) * dy - (y - st[2]) * dx) / len
					if t >= -0.1 and t <= len + 0.1 and n <= 0.1 then
						return true
					end
				end
			end
			return false
		end
		for _, side in { 1, -1 } do
			local b = layout.spans[side].bike
			if b then
				local sc = 0.75 * (b[2] - b[1]) / 3.44
				local mid = side * (b[1] + b[2]) / 2
				-- (upright to its traffic: the way the road runs, or on a two-way road's left back the other way)
				local travel = if side > 0 or not S.TwoWay then 1 else -1
				-- its pixels row by row along the road (from its start), in runs across it
				for row = 0, size.Y - 1 do
					local y = travel * ((row + 0.5) / size.Y * tile - tile / 2) / sc + 0.2
					if y >= -0.8 and y <= 1.2 then
						local from: number? = nil
						local c0 = math.max(math.floor((W / 2 - mid - 1.8 * sc) / W * size.X), 0)
						local c1 = math.min(math.ceil((W / 2 - mid + 1.8 * sc) / W * size.X), size.X - 1)
						for col = c0, c1 + 1 do
							local on = false
							if col <= c1 then
								local off = W / 2 - (col + 0.5) / size.X * W
								on = inside(travel * (off - mid) / sc, y)
							end
							if on and not from then
								from = col
							elseif not on and from then
								img:DrawRectangle(Vector2.new(from, row), Vector2.new(col - from, 1), white, 0,
									Enum.ImageCombineType.Overwrite)
								from = nil
							end
						end
					end
				end
			end
		end
	end
	return img
end

-- Bakes and uploads the marking texture for the settings (and, with bike symbols painted in, theirs too), keeping each
-- by its settings' key. Returns their asset URIs.
local function uploadMarkingTexture(): (string, string?)
	local bw = if barriersOn() then barrierTemplate().width else nil
	local function upload(symbols: boolean?): string
		local img = bakeMarkingImage(bw, symbols)
		local ok, result, idOrError = pcall(function()
			return AssetService:CreateAssetAsync(img, Enum.AssetType.Image, {
				Name = if symbols then "RoadBuilder Bike Symbols" else "RoadBuilder Markings",
				Description = "Road marking texture generated by the Road Builder plugin.",
			})
		end)
		img:Destroy()
		if not ok or result ~= Enum.CreateAssetResult.Success then
			local why = if ok then tostring(result) .. " " .. tostring(idOrError) else tostring(result)
			error("Upload failed (" .. why .. "). You can paste your own texture ID instead.", 0)
		end
		local uri = "rbxassetid://" .. tostring(idOrError)
		local cache = plugin:GetSetting(TEXTURE_CACHE_KEY)
		cache = if type(cache) == "table" then cache else {}
		cache[markingTextureKey(bw, symbols)] = uri
		plugin:SetSetting(TEXTURE_CACHE_KEY, cache)
		return uri
	end
	local uri = upload()
	local symbolsUri: string? = nil
	if S.BikeLanesInTexture and S.BikeSymbols and (S.LeftBikeLane or S.RightBikeLane) then
		symbolsUri = upload(true)
	end
	return uri, symbolsUri
end

local function prepareSources(): any
	local textured = S.MarkingStyle == "Texture"
	if textured and S.RoadMesh then
		error("Texture markings need a road without a custom mesh: turn off Road Uses Custom Mesh (MeshParts tab).", 0)
	end
	local barrier: any = if barriersOn() then barrierTemplate() else nil
	local markMat, markVariant = Materials.forKey("MarkingMaterial")
	local markTemplate: any = getTemplate("Marking")
	local roadMat, roadVariant = Materials.forKey("RoadMaterial")
	local road: any = makeSource(S.RoadMesh, getTemplate("Road"), S.RoadMeshId, false, toColor(S.RoadColor), roadMat,
		roadVariant, S.RoadAs == "MeshPart")
	if textured then
		local uri: string? = if S.MarkingTextureId ~= ""
			then assetUri(S.MarkingTextureId)
			else cachedMarkingTexture(barrier and barrier.width)
		if not uri then
			error("No marking texture for these settings yet: press 'Create Marking Texture' or paste a texture ID.", 0)
		end
		local tex: any = Instance.new("Texture")
		tex.Name = "Markings"
		tex.Face = Enum.NormalId.Front
		tex.StudsPerTileU = S.Width
		tex.StudsPerTileV = S.DashLength + S.GapLength
		if not pcall(function()
				tex.ColorMapContent = Content.fromUri(uri)
			end) then
			tex.Texture = uri
		end
		tex.Parent = road.base
		road.faceUp, road.period = true, S.DashLength + S.GapLength
		-- (bike lanes painted in too: their symbols a texture of their own, one tile Symbol Every studs long, over it)
		if S.BikeLanesInTexture and S.BikeSymbols and (S.LeftBikeLane or S.RightBikeLane) then
			local symbolsUri: string? = cachedMarkingTexture(barrier and barrier.width, true)
			if not symbolsUri then
				error("No bike symbol texture for these settings yet: press 'Create Marking Texture' (Markings tab).", 0)
			end
			local sym: any = Instance.new("Texture")
			sym.Name = "BikeSymbols"
			sym.Face = Enum.NormalId.Front
			sym.ZIndex = 2
			sym.StudsPerTileU = S.Width
			sym.StudsPerTileV = math.max(S.BikeSymbolSpacing, 10)
			if not pcall(function()
					sym.ColorMapContent = Content.fromUri(symbolsUri)
				end) then
				sym.Texture = symbolsUri
			end
			sym.Parent = road.base
			road.symbolTile = sym.StudsPerTileV
		end
	end
	-- A raised median (Raised, Grass): an island between its lines, a hair inside them, Curb Height tall and reaching
	-- down into the road as a barrier does (clear of the road's bottom), as a template for emitBarrier along the middle of
	-- the lanes (x across it from its middle); with Curb Width, curbs of their own along its sides. One part (three with
	-- curbs) per run, overlapping runs a level step apart (wide as it is, where they tilt apart on a climbing bend their
	-- tops cross further from the joint than they overlap).
	local median: any = nil
	if S.TwoWay and (S.MedianType == "Raised" or S.MedianType == "Grass") then
		local half = laneLayout(barrier and barrier.width).median - S.LineWidth / 2 - 0.25
		if half >= 0.25 then
			local h = S.CurbHeight
			local depth = h + math.min(BARRIER_SINK, math.max(S.Thickness - LEVEL_STEP, 0.01))
			local cw = math.clamp(S.CurbWidth, 0, half / 2)
			if S.CurbMaterial == S.MedianMaterial and toColor(S.CurbColor) == toColor(S.MedianColor) then
				cw = 0
			end
			local strips = {}
			for _, slab in {
				{ "Median", -half + cw, half - cw, "MedianMaterial", S.MedianColor },
				{ "Curb", -half, -half + cw, "CurbMaterial", S.CurbColor },
				{ "Curb", half - cw, half, "CurbMaterial", S.CurbColor },
			} do
				if slab[3] - slab[2] >= 0.05 then
					local part: any = Instance.new(if S.MedianAs == "MeshPart" then "MeshPart" else "Part")
					part.Name = slab[1]
					part.Anchored = true
					part.CanTouch = false
					part.TopSurface = Enum.SurfaceType.Smooth
					part.BottomSurface = Enum.SurfaceType.Smooth
					Materials.paint(part, slab[4])
					part.Color = toColor(slab[5])
					local size = Vector3.new(slab[3] - slab[2], depth, 1)
					part.Size = size
					table.insert(strips, {
						base = part, x = (slab[2] + slab[3]) / 2, y = h - depth / 2, rot = CFrame.identity, size = size,
						axis = 3, yAxis = 2, thicken = true, tile = false, lo = slab[2], hi = slab[3],
					})
				end
			end
			median = {
				strips = strips, repeats = {}, lo = -half, hi = half, width = 2 * half, length = 1, pullBack = LEVEL_STEP,
				levelStep = LEVEL_STEP,
			}
		end
	end
	local sources: any = {
		road = road,
		textured = textured,
		corner = partBase(road.base.Color, road.base.Material, false, Enum.PartType.Cylinder, road.base.MaterialVariant),
		barrier = barrier,
		sidewalk = if S.LeftSidewalk or S.RightSidewalk then sidewalkTemplate() else nil,
		median = median,
		-- (functions: emitPlatform works out the platform's span across the road)
		platform = if S.Platform
			then { template = platformTemplate, edge = platformEdgeTemplate, part = platformPart, overlap = platformOverlap }
			else nil,
	}
	-- climbing bends are filled with wedges in the road's look (see roadSurface)
	local wedge: any = Instance.new("WedgePart")
	wedge.TopSurface = Enum.SurfaceType.Smooth
	wedge.BottomSurface = Enum.SurfaceType.Smooth
	wedge.Color = road.base.Color
	wedge.Material = road.base.Material
	wedge.MaterialVariant = road.base.MaterialVariant
	sources.wedge = finishBase(wedge, false)
	if (S.LeftShoulder or S.RightShoulder) and S.ShoulderLook == "Custom" then
		-- the emergency lane's own surface, laid on the road like a wide marking
		local shoulderMat, shoulderVariant = Materials.forKey("ShoulderMaterial")
		local base = partBase(toColor(S.ShoulderColor), shoulderMat, true, nil, shoulderVariant, S.ShouldersAs == "MeshPart")
		if S.ShoulderTextureId ~= "" then
			local tex = Instance.new("Texture")
			tex.Name = "Surface"
			tex.Face = Enum.NormalId.Top
			tex.StudsPerTileU = S.ShoulderTileSize
			tex.StudsPerTileV = S.ShoulderTileSize
			local uri = assetUri(S.ShoulderTextureId)
			if not pcall(function()
					tex.ColorMapContent = Content.fromUri(uri)
				end) then
				tex.Texture = uri
			end
			tex.Parent = base
		end
		sources.shoulder = { base = base, tile = 0 }
	end
	if (S.LeftBikeLane or S.RightBikeLane) and not (textured and S.BikeLanesInTexture) then
		-- bike lanes (unless painted into the marking texture): their painted surface (laid on the road like the emergency
		-- lane's), and their symbols' strokes (white, as the lines) and wheels (a white disc, the lane's own look over the
		-- middle of it)
		local bikeMat, bikeVariant = Materials.forKey("BikeLaneMaterial")
		local paint = S.BikeLanePaint
		local inside = if paint then toColor(S.BikeLaneColor) else road.base.Color
		sources.bike = {
			surface = if paint
				then { base = partBase(toColor(S.BikeLaneColor), bikeMat, true, nil, bikeVariant, S.BikeLanesAs == "MeshPart"), tile = 0 }
				else nil,
			mark = { base = partBase(toColor(S.MarkingColor), markMat, true, nil, markVariant, S.LinesAs == "MeshPart"), tile = 0 },
			wheel = partBase(toColor(S.MarkingColor), markMat, true, Enum.PartType.Cylinder, markVariant),
			hub = partBase(inside, if paint then bikeMat else road.base.Material, true, Enum.PartType.Cylinder,
				if paint then bikeVariant else road.base.MaterialVariant),
		}
	end
	if not textured then
		local plain = S.LinesAs == "MeshPart"
		sources.center = makeSource(S.MarkingMesh, markTemplate, S.MarkingMeshId, true, toColor(S.CenterColor), markMat,
			markVariant, plain)
		sources.white = makeSource(S.MarkingMesh, markTemplate, S.MarkingMeshId, true, toColor(S.MarkingColor), markMat,
			markVariant, plain)
	end
	return sources
end

--------------------------------------------------------------------------------
-- Stored roads and highway ramps
--------------------------------------------------------------------------------

local HttpService = game:GetService("HttpService")
local ID_ATTR, DATA_ATTR = "RoadBuilderId", "RoadBuilderData"

-- Runs fn with the settings replaced by values (defaults for anything missing or mistyped), then restores the
-- panel's settings. Returns fn's results.
local function withSettings(values: any, fn: any): ...any
	local saved = table.clone(S)
	table.clear(S)
	for k, v in DEFAULTS do
		local given = values[k]
		S[k] = if given ~= nil and type(given) == type(v) then given else v
	end
	applyTuning()
	local results = table.pack(pcall(fn))
	table.clear(S)
	for k, v in saved do
		S[k] = v
	end
	applyTuning()
	if not results[1] then
		error(results[2], 0)
	end
	return table.unpack(results, 2, results.n)
end

local function settingsSnapshot()
	local t = {}
	for k in DEFAULTS do
		t[k] = S[k]
	end
	return t
end

-- Every built road keeps its waypoints and settings (a ramp: its lanes and the ids of the roads it joins) in
-- attributes, so ramps can find and follow the road they join, and anything can be rebuilt exactly. The model's
-- pivot is kept too, so a road that was moved or rotated since is read where it now is.
local function readRoad(model)
	local id, raw = model:GetAttribute(ID_ATTR), model:GetAttribute(DATA_ATTR)
	if type(id) ~= "string" or type(raw) ~= "string" then
		return nil
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" or type(data.points) ~= "table" then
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
	local kept = if type(data.settings) == "table" then data.settings else {}
	-- (built before Smooth Step's default changed: its old default, 0.02, left steps a climbing bend's edges show)
	if kept.TuningVersion == nil and kept.SmoothStep == 0.02 then
		kept.SmoothStep = DEFAULTS.SmoothStep
	end
	-- (a one-way road built before its left edge line could take the Center Color: in the Line Color, as built)
	if kept.TwoWay == false and kept.OneWayLeftEdge == nil then
		kept.OneWayLeftEdge = "Line Color"
	end
	-- (where each way into a junction with turn lanes lay, see Plan2.junctionSlots: moved with it)
	local turns: any = if type(data.turns) == "table" then data.turns else nil
	if turns and moved ~= CFrame.identity then
		for key, t in turns do
			if type(t) == "table" and type(t.at) == "table" and type(t.way) == "table" then
				local at = moved * Vector3.new(tonumber(t.at[1]) or 0, tonumber(t.at[2]) or 0, tonumber(t.at[3]) or 0)
				local way = moved:VectorToWorldSpace(Vector3.new(tonumber(t.way[1]) or 0, 0, tonumber(t.way[2]) or 0))
				local copy = table.clone(t)
				copy.at, copy.way = { at.X, at.Y, at.Z }, { way.X, way.Z }
				turns[key] = copy
			end
		end
	end
	return {
		id = id,
		model = model,
		points = points,
		settings = kept,
		ramp = if type(data.ramp) == "table" then data.ramp else nil,
		joins = if type(data.joins) == "table" then data.joins else nil,
		links = if type(data.links) == "table" then data.links else nil,
		turns = turns,
		roundabout = if data.roundabout == true then true else nil,
	}
end

local function writeRoad(model, rec)
	local points = table.create(#rec.points)
	for i, p in rec.points do
		points[i] = { p.X, p.Y, p.Z }
	end
	-- an explicit pivot (at the first waypoint), so it only ever changes when the road is moved
	model.WorldPivot = CFrame.new(rec.points[1] or Vector3.zero)
	model:SetAttribute(ID_ATTR, rec.id)
	model:SetAttribute(DATA_ATTR, HttpService:JSONEncode({
		v = 1,
		points = points,
		pivot = { model:GetPivot():GetComponents() },
		settings = rec.settings,
		ramp = rec.ramp,
		joins = rec.joins,
		links = rec.links,
		turns = rec.turns,
		roundabout = rec.roundabout,
	}))
end

-- Every road built into the Roads folder that kept its data, by id (a duplicated road gets an id of its own).
local function storedRoads()
	local recs = {}
	local folder = workspace:FindFirstChild(ROADS_FOLDER)
	if folder then
		for _, m in folder:GetDescendants() do
			if m:IsA("Model") then
				local rec = readRoad(m)
				if rec then
					if recs[rec.id] then
						rec.id = HttpService:GenerateGUID(false)
					end
					recs[rec.id] = rec
				end
			end
		end
	end
	return recs
end

-- (Roundabouts, continued: see Ring)

-- A roundabout's ring width and outer radius with settings set: its Ring Width, or (0) 12 studs a lane and 6 more; its
-- Radius, or (0) its ring's width and 32 more (an island about 60 studs across).
function Ring.width(set: any): number
	local w = tonumber(set.RingWidth) or 0
	if w > 0 then
		return math.max(w, 8)
	end
	-- (and room for a bike lane round its outer edge, where it takes one: see Ring.settings)
	local bike = if set.RightBikeLane == true then math.max(tonumber(set.BikeLaneWidth) or DEFAULTS.BikeLaneWidth, 0.5) else 0
	return 6 + 12 * math.clamp(math.floor(tonumber(set.RingLanes) or DEFAULTS.RingLanes), 1, 6) + bike
end
function Ring.radius(set: any): number
	local r = tonumber(set.RoundaboutRadius) or 0
	if r > 0 then
		return math.max(r, 10)
	end
	return Ring.width(set) + 32
end

-- How many pieces round a ring with settings set: its Ring Sides, or (0) as many as keep its outer edge within half a
-- stud of round (24 at the default size; fewer on a small one, more on a big one); always even (an even polygon is
-- symmetric, and its paving takes half the strips: see Ring.pave).
function Ring.sides(set: any): number
	local n = math.floor(tonumber(set.RingSides) or 0)
	if n < 6 then
		local radius = Ring.radius(set)
		n = math.clamp(math.ceil(math.pi / math.acos(math.max(1 - 0.5 / radius, -1))), 12, 64)
	end
	n = math.min(n, 120)
	return n + n % 2
end

-- A roundabout's waypoints round center (on the ground under it): its ring road's centerline, set's Ring Sides round
-- counterclockwise seen from above (the way its traffic goes), its pavement's outer edge its radius out (Ring.radius).
function Ring.points(center: any, set: any): { any }
	local width = Ring.width(set)
	local rc = math.max(Ring.radius(set) - width / 2, width / 2 + 3)
	local n = Ring.sides(set)
	local pts = table.create(n)
	for k = 0, n - 1 do
		local a = 2 * math.pi * k / n
		pts[k + 1] = center + Vector3.new(rc * math.cos(a), 0, -rc * math.sin(a))
	end
	return pts
end

-- The settings a roundabout's ring road is built with, from set (the panel's): a one-way loop of Ring Lanes, its ring
-- width wide (Ring.width), laid as its points are (no smoothing or simplifying), nothing along its inside (the island)
-- and no median; its outer edge (its right) as the right side of a road would be, a bike lane too (the roads coming in
-- running theirs on to its yield line, see buildJoined).
function Ring.settings(set: any): any
	local s = table.clone(set)
	s.Style, s.Closed, s.TwoWay, s.Smooth, s.Simplify = "Generated", true, false, false, false
	s.Width = Ring.width(set)
	s.LanesPerDirection = math.clamp(math.floor(tonumber(set.RingLanes) or DEFAULTS.RingLanes), 1, 6)
	s.LeftSidewalk, s.LeftBarrier, s.LeftShoulder, s.MedianType, s.MedianBarrier = false, false, false, "None", false
	s.LeftBikeLane = false
	return s
end

-- The outer radius a roundabout with settings set needs, centered at center (on the ground under it), for the roads that
-- would come in to it there (recs; ctxOf(id): their contexts, see roadContext): each where its centerline crosses that
-- circle, level with it, taking up the arc of it between where its edges cross it. Its own radius (Ring.radius), or as
-- much more as leaves room along its edge between each two neighbors for both their curb returns (Corner Radius each)
-- and 4 studs more (none overlapping, and none as wide as the circle).
function Ring.fit(center: any, set: any, recs: any, ctxOf: any): number
	local own = Ring.radius(set)
	local level = center.Y + (tonumber(set.HeightOffset) or DEFAULTS.HeightOffset)
	local near: { any } = {}
	for id, rec in recs do
		if not rec.ramp and not rec.roundabout and #rec.points >= 2 then
			local ctx = ctxOf(id)
			if ctx and ctx.join and ctx.hp.project(center).dist < own + 600 then
				table.insert(near, ctx)
			end
		end
	end
	-- (the arcs of the circle R out the roads take up, as angles round the center: { at, lo, hi, room }; nil if one's
	-- edge misses it)
	local function arms(R: number): { any }?
		local out: { any } = {}
		for _, ctx in near do
			local h = ctx.W / 2
			local segs = ctx.pd.segs
			for i, sg in segs do
				local a = Vector3.new(sg.a.X - center.X, 0, sg.a.Z - center.Z)
				local d = Vector3.new(sg.b.X - sg.a.X, 0, sg.b.Z - sg.a.Z)
				local len = d.Magnitude
				if len > 1e-6 then
					local u = d / len
					local au = a:Dot(u)
					local disc = au * au - (a:Dot(a) - R * R)
					if disc >= 0 then
						for _, t in { -au - math.sqrt(disc), -au + math.sqrt(disc) } do
							local y = sg.a.Y + (sg.b.Y - sg.a.Y) * t / len
							-- (on this piece: from its start up to the next one's)
							if t >= 0 and (t < len or (i == #segs and t <= len)) and math.abs(y - level) <= ctx.reach + 1 then
								local p = a + u * t
								local n = Vector3.new(-u.Z, 0, u.X)
								local at = math.atan2(p.Z, p.X)
								local lo, hi = 0, 0
								for _, side in { 1, -1 } do
									local o = p + n * (side * h)
									local ou = o:Dot(u)
									local dd = ou * ou - (o:Dot(o) - R * R)
									if dd < 0 then
										return nil
									end
									local s1, s2 = -ou - math.sqrt(dd), -ou + math.sqrt(dd)
									local q = o + u * (if math.abs(s1) < math.abs(s2) then s1 else s2)
									local off = (math.atan2(q.Z, q.X) - at + math.pi) % (2 * math.pi) - math.pi
									lo, hi = math.min(lo, off), math.max(hi, off)
								end
								table.insert(out, { at = at, lo = at + lo, hi = at + hi, room = ctx.corner.radius })
							end
						end
					end
				end
			end
		end
		return out
	end
	local function fits(R: number): boolean
		local list = arms(R)
		if not list then
			return false
		end
		table.sort(list, function(x: any, y: any): boolean
			return x.at < y.at
		end)
		for k, x in list do
			local y = list[k % #list + 1]
			local gap = y.lo + (if k == #list then 2 * math.pi else 0) - x.hi
			if #list >= 2 and gap * R < x.room + y.room + 4 then
				return false
			end
		end
		return true
	end
	-- (in 8-stud steps, then back to the least whole stud that fits)
	local R = own
	while R < own + 600 and not fits(R) do
		R += 8
	end
	if R > own then
		local least = math.max(R - 7, own)
		while least < R and not fits(least) do
			least += 1
		end
		R = least
	end
	return R
end

-- Where the marks lie on a road (settings set, its lanes laneW wide) coming in to a roundabout (rset: its ring's
-- settings), in studs back from just in from its end (see buildJoined): { yield (its Yield Lines), stop (a yield line
-- at all), yieldDepth, zone (the yield line and the gap behind it, where the lines along the road stop), walk = { near,
-- far } (with walks: its crosswalk, Crosswalk Setback back, clear of the yield line), arrows (where its turn arrows are
-- laid back from, see buildJoined's turnArrows: behind the yield line, or behind the crosswalk where they wouldn't clear
-- it in front; skew = how far the road's end runs on along it per stud across), arrowsTo (with arrows: how far back
-- they reach), reach (how far back all of them reach) }.
function Ring.entryMarks(set: any, rset: any, laneW: number, walks: boolean, arrows: boolean, skew: number?): any
	local yield = rset.YieldLines or DEFAULTS.YieldLines
	local slw = tonumber(set.StopLineWidth) or DEFAULTS.StopLineWidth
	local depth = if yield == "Shark Teeth" then 2.5 else slw
	local stop = yield ~= "None"
	local zone = (if stop then depth else 0) + 0.5
	local out: any = { yield = yield, stop = stop, yieldDepth = depth, zone = zone, arrows = zone, reach = zone }
	-- (the arrows from tip to tail, behind where they're laid back from; across a slanted end, up to a lane's width more
	-- either way as well, at most where the end slants most)
	local size = math.clamp((laneW - (tonumber(set.LineWidth) or DEFAULTS.LineWidth)) * 0.55 / 3.15, 0.25, 2.5)
	local slant = math.abs(skew or 1)
	local lead = (tonumber(set.StopLineGap) or DEFAULTS.StopLineGap) + slw + 2 + (1.9 + 1.6 * slant) * size
	local spread = slant * (tonumber(set.Width) or DEFAULTS.Width)
	local tip, tail = lead - 2.9 * size - spread, lead + 3 * size + spread
	if walks then
		local near = math.max(math.max(tonumber(rset.CrosswalkSetback) or DEFAULTS.CrosswalkSetback, 0), zone + 0.5)
		local far = near + (tonumber(set.CrosswalkWidth) or DEFAULTS.CrosswalkWidth)
		out.walk, out.reach = { near, far }, far
		if arrows and near < zone + tail + 1 and far > zone + tip - 1 then
			out.arrows = far
		end
	end
	if arrows then
		out.arrowsTo = out.arrows + tail
		out.reach = math.max(out.reach, out.arrowsTo)
	end
	return out
end

-- A roundabout's island (rb: see roadContext's roundabout). Raised: Island Height over the road, a curb round its
-- top (Island Curb Width, in the Curb Material) and an apron round that (Apron Width, in its own material, a little over
-- the road); Flat: none, the road all across. Cylinders standing in the road's slab (see buildGenerated's opts.slab),
-- each one's bottom a hair under the last's, so none lie in one plane. Returns the parts made.
function Ring.island(parent: any, rb: any): number
	if S.IslandStyle == "Flat" then
		return 0
	end
	local made = 0
	local top = rb.center.Y
	local function disc(name: string, radius: number, y0: number, y1: number, key: string, color: any)
		if radius < 0.1 or y1 - y0 < 0.01 then
			return
		end
		local p = finishBase(Instance.new("Part"), false)
		p.Name = name
		p.Shape = Enum.PartType.Cylinder
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		Materials.paint(p, key)
		p.Color = toColor(color)
		-- (its axis, X, up)
		p.Size = Vector3.new(y1 - y0, 2 * radius, 2 * radius)
		p.CFrame = CFrame.fromMatrix(Vector3.new(rb.center.X, (y0 + y1) / 2, rb.center.Z), Vector3.yAxis, Vector3.xAxis)
		p.Parent = parent
		made += 1
	end
	local outer = rb.inner - 0.05
	local apron = math.clamp(S.ApronWidth, 0, math.max(outer - 1, 0))
	local island = outer - apron
	local sink = math.clamp(S.Thickness - 0.05, 0.05, 0.5)
	if apron > 0.05 then
		disc("Apron", outer, top - sink, top + 0.12, "ApronMaterial", S.ApronColor)
	end
	local curb = math.clamp(S.IslandCurbWidth, 0, island)
	local h = math.max(S.IslandHeight, 0.05)
	if curb > 0.05 then
		disc("IslandCurb", island, top - sink - 0.01, top + h, "CurbMaterial", S.CurbColor)
	end
	disc("Island", island - curb, top - sink - 0.02, top + h + (if curb > 0.05 then 0.01 else 0), "IslandMaterial", S.IslandColor)
	return made
end

-- Ring road rec's shape from its waypoints (they move with it): { center (on the ground), rc (its centerline's
-- distance out to its points), sides }.
function Ring.shape(rec: any): any
	local c = Vector3.zero
	for _, p in rec.points do
		c += p
	end
	c /= math.max(#rec.points, 1)
	return { center = c, rc = if rec.points[1] then (rec.points[1] - c).Magnitude else 0, sides = #rec.points }
end

-- and how far into it (s wraps around a loop, else clamps); point(s) = that point, segment, index and distance;
-- project(q) = nearest centerline point to q in plan: { s, lateral (+ = right of the road), seg, foot }.
local function pathHelper(pd: any): any
	local segs, closed = pd.segs, pd.closed
	local count = #segs
	local cum: { number } = table.create(count + 1, 0)
	for i, sg in segs do
		cum[i + 1] = cum[i] + sg.len
	end
	local total = cum[count + 1]
	local function at(s)
		s = if closed then s % total else math.clamp(s, 0, total)
		local lo, hi = 1, count
		while lo < hi do
			local mid = (lo + hi + 1) // 2
			if cum[mid] <= s then
				lo = mid
			else
				hi = mid - 1
			end
		end
		return lo, math.min(s - cum[lo], segs[lo].len)
	end
	local function point(s)
		local i, t = at(s)
		local sg = segs[i]
		return sg.a + sg.d * t, sg, i, t
	end
	local function project(q)
		local best = { s = 0, lateral = 0, dist = math.huge }
		for i, sg in segs do
			local fx, fz = sg.d.X, sg.d.Z
			local fl2 = fx * fx + fz * fz
			if fl2 > 1e-12 then
				local t = math.clamp(((q.X - sg.a.X) * fx + (q.Z - sg.a.Z) * fz) / fl2, 0, sg.len)
				local foot = sg.a + sg.d * t
				local dx, dz = q.X - foot.X, q.Z - foot.Z
				local dist = math.sqrt(dx * dx + dz * dz)
				if dist < best.dist then
					best = { s = cum[i] + t, lateral = dx * sg.r.X + dz * sg.r.Z, dist = dist, seg = i, foot = foot }
				end
			end
		end
		return best
	end
	return { pd = pd, segs = segs, closed = closed, cum = cum, total = total, at = at, point = point, project = project }
end

-- Calls fn(i, t0, t1, s0) for each piece of the centerline between distances lo <= hi: segment i from t0 to t1
-- along it, s0 = distance of its start in the range's terms (on a loop the range may run past either end).
local function eachSegment(hp: any, lo: number, hi: number, fn: any)
	local count: number, total: number, cum: { number } = #hp.segs, hp.total, hp.cum
	local j: number
	if hp.closed then
		local laps = math.floor(lo / total)
		j = hp.at(lo - laps * total) + laps * count
	else
		j = hp.at(lo)
	end
	while hp.closed or j <= count do
		local w = (j - 1) % count
		local s0 = cum[w + 1] + total * ((j - 1 - w) // count)
		if s0 >= hi then
			break
		end
		local len = hp.segs[w + 1].len
		local t0, t1 = math.max(lo - s0, 0), math.min(hi - s0, len)
		if t1 - t0 > 1e-6 then
			fn(w + 1, t0, t1, s0)
		end
		j += 1
	end
end

-- A road a ramp can join: its path and lane layout from its stored settings (nil unless Generated with part markings).
local function roadContext(rec: any): any
	return withSettings(rec.settings, function()
		if S.Style ~= "Generated" or S.MarkingStyle ~= "Parts" or #rec.points < 2 then
			return nil
		end
		local halfW = S.Width / 2
		local pd = computePath(rec.points, halfW * math.tan(math.rad(S.MiterLimit) / 2), halfW, nil, rec.lead)
		-- how its pieces are laid (triangulated bends, heights), for following its surface
		roadSurface(pd, halfW)
		local bt = if barriersOn() then barrierTemplate() else nil
		local lines, layout = markingLines(bt and bt.width)
		local shoulderSurface = S.ShoulderLook == "Custom"
		-- (its center lines, as offsets from the middle of its lanes)
		local centers = {}
		for _, line in lines do
			if line[3] and not line[4] then
				table.insert(centers, line[1] - layout.center)
			end
		end
		table.sort(centers)
		return {
			rec = rec,
			pd = pd,
			hp = pathHelper(pd),
			layout = layout,
			centers = centers,
			perDir = S.LanesPerDirection,
			twoWay = S.TwoWay,
			W = S.Width,
			T = S.Thickness,
			lw = S.LineWidth,
			edgeLines = S.EdgeLines,
			heightOffset = S.HeightOffset,
			bt = bt,
			barrier = { [1] = S.RightBarrier and bt ~= nil, [-1] = S.LeftBarrier and bt ~= nil },
			shoulder = { [1] = S.RightShoulder, [-1] = S.LeftShoulder },
			-- bike lanes (see shoulderSpan): which sides, and how wide
			bike = { [1] = S.RightBikeLane, [-1] = S.LeftBikeLane },
			bikeW = math.max(S.BikeLaneWidth, 0.5),
			-- (past an emergency lane on that side, at the road's edge: see laneLayout)
			bikeOut = { [1] = layout.spans[1].out, [-1] = layout.spans[-1].out },
			-- sidewalks (outside the road's edge, where a ramp's pavement goes: they open for it)
			sidewalk = { [1] = S.RightSidewalk, [-1] = S.LeftSidewalk },
			sidewalkW = S.SidewalkWidth,
			platform = S.Platform,
			-- intersections with other roads (see roadJunctions)
			join = S.AutoIntersections,
			reach = S.JoinDistance,
			corner = { radius = math.max(S.CornerRadius, 0.5), segments = math.clamp(math.round(S.CornerSegments), 1, 12) },
			-- emergency lanes with their own surface (parts that ramps have to open)
			shoulderParts = { [1] = S.RightShoulder and shoulderSurface, [-1] = S.LeftShoulder and shoulderSurface },
			-- a roundabout's ring: { center (at its surface), radius (its outer edge's reach), inner (its inner edge's,
			-- square to its pieces) }, see Ring
			roundabout = if rec.roundabout
				then (function(): any
					local shape = Ring.shape(rec)
					local rc, n = shape.rc, math.max(shape.sides, 3)
					return {
						center = shape.center + Vector3.new(0, S.HeightOffset, 0), radius = rc + halfW / math.cos(math.pi / n),
						inner = rc * math.cos(math.pi / n) - halfW,
					}
				end)()
				else nil,
		}
	end)
end

-- Template road rec's context where it meets other roads, as roadContext's for a Generated road (its settings in
-- force): pd its centerline raised to its deck's top (pieces at the heights the template lays them: raise), buildPd as
-- the template is swept along it, W its deck's width, template its profile (see TemplateRoad.profile), tpl the template,
-- sidewalk[side] whether it has a verge that side (laid round a corner, verge[side]); no lanes, lines or barriers of a
-- Generated road's. Nil unless it is a template road whose template has a deck (or can be found).
function TemplateRoad.context(rec: any): any
	return withSettings(rec.settings, function(): any
		if S.Style ~= "Model Template" or #rec.points < 2 then
			return nil
		end
		local ok, tpl = pcall(TemplateRoad.analyze)
		local prof = ok and tpl.profile
		if not prof then
			return nil
		end
		local okPath, pd = pcall(computePath, rec.points, tpl.reach, tpl.halfWidth, tpl.halfWidth)
		if not okPath then
			return nil
		end
		local level = TemplateRoad.levels(pd)
		local lift = Vector3.new(0, prof.top, 0)
		local path, segs = table.create(#pd.path), table.create(#pd.segs)
		for i, p in pd.path do
			path[i] = p + lift
		end
		for i, sg in pd.segs do
			local c = table.clone(sg)
			c.a, c.b, c.raise = sg.a + lift, sg.b + lift, level[i] * LEVEL_STEP
			segs[i] = c
		end
		local surface = { path = path, closed = pd.closed, segs = segs, turn = pd.turn }
		local halfW, no = prof.halfW, { [1] = false, [-1] = false }
		return {
			rec = rec, pd = surface, hp = pathHelper(surface), buildPd = pd, tpl = tpl, template = prof,
			layout = { laneW = halfW, lanes = 2, center = 0, median = 0, innerL = halfW, innerR = halfW }, centers = {},
			perDir = 1, twoWay = true, W = 2 * halfW, T = prof.thick, lw = 0, edgeLines = false, heightOffset = S.HeightOffset,
			barrier = no, shoulder = no, shoulderParts = no, bike = no, bikeW = 0, bikeOut = no, platform = false,
			sidewalk = { [1] = prof.verge[1] ~= nil, [-1] = prof.verge[-1] ~= nil },
			sidewalkW = math.max(prof.vergeW[1], prof.vergeW[-1]), verge = prof.verge,
			join = S.AutoIntersections, reach = S.JoinDistance,
			-- (round enough that its verges swept round a corner never fold: see emitCorner)
			corner = {
				radius = math.max(S.CornerRadius, 0.5, if prof.verge[1] then prof.vergeW[1] + 2 else 0,
					if prof.verge[-1] then prof.vergeW[-1] + 2 else 0),
				segments = math.clamp(math.round(S.CornerSegments), 1, 12),
			},
		}
	end)
end

-- The sidewalk laid round a junction's corner from road ctx's side `side`: its Sidewalk settings', or a template road's
-- verge that side (see TemplateRoad.profile); walkWidth: how wide that is.
function TemplateRoad.walk(ctx: any, side: number): any
	if ctx.verge then
		return ctx.verge[side] or ctx.verge[-side]
	end
	return withSettings(ctx.rec.settings, sidewalkTemplate)
end
function TemplateRoad.walkWidth(ctx: any, side: number): number
	if ctx.verge then
		local bt = ctx.verge[side] or ctx.verge[-side]
		return if bt then bt.hi else 0
	end
	return tonumber(ctx.rec.settings.SidewalkWidth) or 0
end

-- The curb return's radius at a junction's corner where road m stops at road J (on J's side `side`), m's side
-- walkSide there: m's Corner Radius, or more, round enough not to fold a template road's verge swept round it (m's own,
-- or J's where m has no sidewalk there: see emitCorner).
function TemplateRoad.cornerRadius(m: any, J: any, walkSide: number, side: number): number
	local bt = if m.sidewalk[walkSide] then m.verge and m.verge[walkSide] elseif J.sidewalk[side] then J.verge and J.verge[side] else nil
	return if bt then math.max(m.corner.radius, bt.hi + 2) else m.corner.radius
end

-- How far a road with stored settings `set` reaches either side of its centerline, roughly, for telling which roads
-- come near one another: half its Width (a template road: as far as its template's parts reach).
function TemplateRoad.reach(set: any): number
	local half = (tonumber(set.Width) or DEFAULTS.Width) / 2
	if set.Style ~= "Model Template" then
		return half
	end
	local ok, tpl = pcall(withSettings, set, TemplateRoad.analyze)
	return if ok and tpl then math.max(tpl.halfWidth, 1) else half
end

-- Settings set (as stored with a road), with the custom template in force named in them (TemplateName) where they're a
-- template road's built with it: roads built with custom templates of other names never carry one another on (see
-- Connect.sameLook). A copy where that's added.
function TemplateRoad.named(set: any): any
	if set.Style ~= "Model Template" or set.Template ~= "Custom" then
		return set
	end
	local ok, model = pcall(withSettings, set, currentTemplate)
	local copy = table.clone(set)
	copy.TemplateName = if ok and model then model.Name else nil
	return copy
end

-- Road piece sg's own surface (without its raise) at its edge on `side` (1 = right, -1 = left), t studs along it and
-- square to it: on its plane, or for a piece laid as triangles, along its edge from corner to corner.
local function edgePoint(sg, t, side, halfW)
	local base = sg.a + sg.d * t
	local p = base + sg.r * (side * halfW)
	if not sg.quad then
		return p
	end
	local c0, c1 = sg.quad[if side > 0 then 2 else 1], sg.quad[if side > 0 then 3 else 4]
	local f = Vector3.new(sg.d.X, 0, sg.d.Z).Unit
	local x0 = Vector3.new(c0.X - sg.a.X, 0, c0.Z - sg.a.Z):Dot(f)
	local x1 = Vector3.new(c1.X - sg.a.X, 0, c1.Z - sg.a.Z):Dot(f)
	local x = Vector3.new(base.X - sg.a.X, 0, base.Z - sg.a.Z):Dot(f)
	local k = if math.abs(x1 - x0) > 1e-6 then math.clamp((x - x0) / (x1 - x0), 0, 1) else 0
	return Vector3.new(p.X, c0.Y + (c1.Y - c0.Y) * k, p.Z)
end

-- Height of road ctx's surface at its edge on `side`, centerline distance s along it (see edgePoint).
local function edgeHeight(ctx: any, s: number, side: number): number
	local i, t = ctx.hp.at(s)
	return edgePoint(ctx.pd.segs[i], t, side, ctx.W / 2).Y
end

local function flatUnit(v: any): any
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-9 then f.Unit else Vector3.zero
end

-- The point at distance s along road ctx's centerline (carried on straight past an open road's ends) and its piece.
local function roadPoint(ctx: any, s: number): (any, any)
	if not ctx.hp.closed then
		local segs = ctx.pd.segs
		if s < 0 then
			return segs[1].a + segs[1].d * s, segs[1]
		elseif s > ctx.hp.total then
			local last = segs[#segs]
			return last.a + last.d * (last.len + s - ctx.hp.total), last
		end
	end
	local p, sg = ctx.hp.point(s)
	return p, sg
end

-- The top of road ctx's surface at plan point q (past its edge: level with the edge beside it). ctx may be any
-- { pd (laid out by roadSurface), hp, W }.
local function surfaceHeight(ctx: any, q: any): number
	local pr = ctx.hp.project(q)
	local sg = ctx.pd.segs[pr.seg or 1]
	local raise = if sg.quad then 0 else sg.raise or 0
	if math.abs(pr.lateral) <= ctx.W / 2 then
		return pieceHeight(sg, q) + raise
	end
	return edgeHeight(ctx, pr.s, if pr.lateral > 0 then 1 else -1) + raise
end

-- Plan geometry (x / z), as one table (the script's main chunk has room for only so many locals): cross(a, b) = the cross
-- product of a and b; meet(p1, d1, p2, d2) = where lines p1 + d1 t and p2 + d2 u meet (nil if parallel); triangulate
-- and edge below; and what's laid round an intersection's corners: cornerBarrier and cornerRamp (see emitCorner).
local Plan2: any = {}
-- (an approach's bike lane designs, see roadJoins' turnOf)
Plan2.BIKE_DESIGNS = { "Conventional", "Separated", "Pocket", "Mixing Zone", "Protected Corner" }
function Plan2.cross(a: any, b: any): number
	return a.X * b.Z - a.Z * b.X
end
function Plan2.meet(p1: any, d1: any, p2: any, d2: any): any
	local den = Plan2.cross(d1, d2)
	if math.abs(den) < 1e-9 then
		return nil
	end
	return p1 + d1 * (Plan2.cross(p2 - p1, d2) / den)
end

-- Triangles (plan points) covering simple polygon poly (plan points, either way round): a fan from its first point
-- where that sees all of it, else by clipping ears. (Any thinner than 0.005 studs are left out: no gap they'd fill
-- would show, and they'd only make slivers of parts.)
function Plan2.triangulate(poly: { any }): { any }
	local cross2 = Plan2.cross
	local pts: { any } = {}
	for _, q in poly do
		if #pts == 0 or (q - pts[#pts]).Magnitude > 1e-4 then
			table.insert(pts, q)
		end
	end
	if #pts > 1 and (pts[1] - pts[#pts]).Magnitude <= 1e-4 then
		table.remove(pts)
	end
	local tris: { any } = {}
	local function keep(a: any, b: any, c: any)
		local longest = math.max((b - a).Magnitude, (c - b).Magnitude, (a - c).Magnitude)
		if math.abs(cross2(b - a, c - a)) > 0.005 * longest then
			table.insert(tris, { a, b, c })
		end
	end
	local area = 0
	for i = 1, #pts do
		area += cross2(pts[i], pts[i % #pts + 1])
	end
	if #pts < 3 or math.abs(area) < 1e-6 then
		return tris
	end
	local sgn = if area > 0 then 1 else -1
	local fan = true
	for i = 2, #pts - 1 do
		if cross2(pts[i] - pts[1], pts[i + 1] - pts[1]) * sgn < -1e-7 then
			fan = false
		end
	end
	if fan then
		for i = 2, #pts - 1 do
			keep(pts[1], pts[i], pts[i + 1])
		end
		return tris
	end
	local idx: { number } = {}
	for i = 1, #pts do
		idx[i] = i
	end
	while #idx > 3 do
		local n, clipped = #idx, false
		for k = 1, n do
			local ia, ib, ic = idx[(k - 2) % n + 1], idx[k], idx[k % n + 1]
			local a, b, c = pts[ia], pts[ib], pts[ic]
			if cross2(b - a, c - b) * sgn > 1e-7 then
				local clear = true
				for _, w in idx do
					if w ~= ia and w ~= ib and w ~= ic then
						local q = pts[w]
						if cross2(b - a, q - a) * sgn >= -1e-7 and cross2(c - b, q - b) * sgn >= -1e-7
							and cross2(a - c, q - c) * sgn >= -1e-7
						then
							clear = false
							break
						end
					end
				end
				if clear then
					keep(a, b, c)
					table.remove(idx, k)
					clipped = true
					break
				end
			end
		end
		if not clipped then
			-- (only flat corners left: drop the flattest)
			local least, at = math.huge, 1
			for k = 1, n do
				local a, b, c = pts[idx[(k - 2) % n + 1]], pts[idx[k]], pts[idx[k % n + 1]]
				local turn = math.abs(cross2(b - a, c - b))
				if turn < least then
					least, at = turn, k
				end
			end
			table.remove(idx, at)
		end
	end
	keep(pts[idx[1]], pts[idx[2]], pts[idx[3]])
	return tris
end

-- Road ctx's edge on `side` between distances lo and hi along it: the plan polyline its pieces' edges make, mitred at
-- each joint as they meet there ({ p, s = distance along the road }), or nil round a sharp corner.
function Plan2.edge(ctx: any, side: number, lo: number, hi: number): { any }?
	local cross2, lineMeet = Plan2.cross, Plan2.meet
	local off = side * ctx.W / 2
	local pts: { any } = {}
	local prev: any = nil
	local sharp = false
	eachSegment(ctx.hp, lo, hi, function(i: number, t0: number, t1: number, s0: number)
		local sg = ctx.pd.segs[i]
		local r, d = Vector3.new(sg.r.X, 0, sg.r.Z), flatUnit(sg.d)
		local a, b = sg.a + sg.d * t0, sg.a + sg.d * t1
		local pa = Vector3.new(a.X, 0, a.Z) + r * off
		local pb = Vector3.new(b.X, 0, b.Z) + r * off
		if prev then
			if d:Dot(prev.d) < math.cos(math.rad(45)) then
				sharp = true
			end
			local hit = if math.abs(cross2(prev.d, d)) > 1e-6 then lineMeet(prev.p, prev.d, pa, d) else nil
			pts[#pts] = { p = hit or pa, s = s0 + t0 }
		else
			table.insert(pts, { p = pa, s = s0 + t0 })
		end
		table.insert(pts, { p = pb, s = s0 + t1 })
		prev = { p = pa, d = d }
	end)
	if sharp or #pts < 2 then
		return nil
	end
	return pts
end

-- How far beyond road ctx's edge on `side` (negative: in from it) a ramp of `lanes` lanes may end and still join it:
-- from a lane in from the edge (or from the ramp lanes' centre beside the edge line, if an emergency lane puts that
-- further in) to a little beyond the ramp's width outside it.
local function joinWindow(ctx: any, side: number, lanes: number): (number, number)
	local laneW = ctx.layout.laneW
	local centre = edgeLineAt(ctx.layout, side) + lanes * laneW / 2 - ctx.W / 2
	return math.min(-laneW, centre - laneW), lanes * laneW + 12
end

-- Where ramp end q, travelling along dir, meets road ctx: { side (of the road), tau (+1 if travelling the way the
-- road's points run), s (centerline distance), edge (distance outside its edge) }, or nil if q isn't at its edge.
local function meetRoad(ctx: any, q: any, dir: any, lanes: number): any
	local pr = ctx.hp.project(q)
	if not pr.seg then
		return nil
	end
	local edge = math.abs(pr.lateral) - ctx.W / 2
	local lo, hi = joinWindow(ctx, if pr.lateral >= 0 then 1 else -1, lanes)
	if edge < lo or edge > hi or math.abs(q.Y - pr.foot.Y) > LEVEL_GAP then
		return nil
	end
	local sg = ctx.pd.segs[pr.seg]
	local f, fd = Vector3.new(sg.d.X, 0, sg.d.Z), Vector3.new(dir.X, 0, dir.Z)
	if f.Magnitude < 1e-3 or fd.Magnitude < 1e-3 then
		return nil
	end
	local c = fd.Unit:Dot(f.Unit)
	if math.abs(c) < 0.25 then
		return nil
	end
	return { side = if pr.lateral >= 0 then 1 else -1, tau = if c > 0 then 1 else -1, s = pr.s, edge = edge }
end

-- The stretch of road beside a ramp's junction where its lanes run alongside the road. w measures from the far end
-- of it (where an exit's first lane starts to open, or an entrance's last lane has merged) to the junction at w = Lr:
-- the lanes open one after another, outermost last, each over a taper of length Lt and then running Lp alongside
-- (an entrance is the mirror image), out from `from` (the line they're measured from, see Plan2.rampLanes; default the
-- road's edge line), which lies `shift` further out than the road's edge line would without a bike lane there: over
-- the first lane's taper the lanes' side by the road moves out that far (inner(w)), from where a road without one has
-- it. open(w) = how wide they are there together, outer(w) = width added beyond the road edge (as much, and the
-- shift); sAt / wAt convert to and from centerline distance.
local function rampRegion(ctx: any, att: any, lanes: number, laneW: number, taper: number, laneLength: number, isExit: boolean, from: number?, shift: number?): any
	local Lt, Lp = math.max(taper, 1), math.max(laneLength, 0)
	local Lr = lanes * (Lt + Lp)
	local dirR = if isExit then -att.tau else att.tau
	local room = if ctx.pd.closed then ctx.hp.total * 0.45 elseif dirR > 0 then ctx.hp.total - att.s else att.s
	if room < Lr then
		-- squeeze the lanes into the road there is, but not to under half: that would look like a step, not a taper
		local k = room / Lr
		if k < 0.5 or (Lt + Lp) * k < laneW then
			error(
				if isExit
					then "Not enough road before the exit for its lanes to open: start the ramp further along the road, or shorten the taper and lane length."
					else "Not enough road after the entrance for its lanes to merge: end the ramp further back along the road, or shorten the taper and lane length.",
				0
			)
		end
		Lt, Lp, Lr = Lt * k, Lp * k, room
	end
	local rg = {
		ctx = ctx, side = att.side, tau = att.tau, s = att.s, lanes = lanes, laneW = laneW,
		Lt = Lt, Lp = Lp, Lr = Lr, dirR = dirR, isExit = isExit, breaks = {}, shift = shift or 0,
		from = from or edgeLineAt(ctx.layout, att.side),
	}
	function rg.sAt(w)
		return att.s + dirR * (Lr - w)
	end
	function rg.wAt(s)
		return Lr - (s - att.s) * dirR
	end
	function rg.open(w)
		local o = 0
		for k = 1, lanes do
			o += math.clamp((w - (k - 1) * (Lt + Lp)) / Lt, 0, 1)
		end
		return o * laneW
	end
	-- (how far through the first lane's taper w is)
	local function first(w: number): number
		return math.clamp(w / Lt, 0, 1)
	end
	function rg.inner(w)
		return rg.from - rg.shift * (1 - first(w))
	end
	function rg.outer(w)
		return rg.open(w) + rg.shift * first(w)
	end
	for k = 1, lanes do
		table.insert(rg.breaks, (k - 1) * (Lt + Lp))
		table.insert(rg.breaks, (k - 1) * (Lt + Lp) + Lt)
	end
	table.insert(rg.breaks, Lr)
	return rg
end

-- Polyline beside the road over region positions w0..w1, offAt(w) studs from the centerline on the ramp's side, on
-- the road's surface and the pavement beside it (at a joint on the higher piece, lift = how far above the lower), in
-- the ramp's travel order. width (optional): for a strip that wide, resting on the highest point under it.
local function regionLine(rg: any, w0: number, w1: number, offAt: any, width: number?): (any, any)
	local ctx, hp = rg.ctx, rg.ctx.hp
	local pd, segs = ctx.pd, ctx.pd.segs
	local count, n = #segs, #pd.path
	local ws = { w0, w1 }
	for _, b in rg.breaks do
		if b > w0 and b < w1 then
			table.insert(ws, b)
		end
	end
	local sA, sB = rg.sAt(w0), rg.sAt(w1)
	local lo, hi = math.min(sA, sB), math.max(sA, sB)
	for v = if pd.closed then 1 else 2, if pd.closed then n else n - 1 do
		for shift = if pd.closed then -1 else 0, if pd.closed then 1 else 0 do
			local s = hp.cum[v] + shift * hp.total
			if s > lo and s < hi then
				table.insert(ws, rg.wAt(s))
			end
		end
	end
	table.sort(ws)
	-- Where a run crosses a fold between the triangles of a piece laid as triangles (along its middle, or along
	-- either edge when it is wide), it gets a point there as well, so it bends with the surface instead of cutting
	-- under a ridge or floating over a valley.
	local folded = {}
	for k = 1, #ws - 1 do
		local wa, wb = ws[k], ws[k + 1]
		if wb - wa > 1e-3 then
			local _, sg = hp.point(rg.sAt((wa + wb) / 2))
			if sg.folds then
				local pa, sa = hp.point(rg.sAt(wa))
				local pb, sb = hp.point(rg.sAt(wb))
				for _, d in (if width then { 0, -width / 2, width / 2 } else { 0 }) do
					local qa = pa + sa.r * (rg.side * offAt(wa) + d)
					local qb = pb + sb.r * (rg.side * offAt(wb) + d)
					local rx, rz = qb.X - qa.X, qb.Z - qa.Z
					for _, fold in sg.folds do
						local fp, fq = fold[1], fold[2]
						local sx, sz = fq.X - fp.X, fq.Z - fp.Z
						local den = rx * sz - rz * sx
						if math.abs(den) > 1e-9 then
							local t = ((fp.X - qa.X) * sz - (fp.Z - qa.Z) * sx) / den
							local u = ((fp.X - qa.X) * rz - (fp.Z - qa.Z) * rx) / den
							if t > 0.01 and t < 0.99 and u >= 0 and u <= 1 then
								table.insert(folded, wa + (wb - wa) * t)
							end
						end
					end
				end
			end
		end
	end
	for _, w in folded do
		table.insert(ws, w)
	end
	table.sort(ws)
	local pts, lifts = {}, {}
	local last
	-- a point at lateral offset lat on the cross-section for w (at a road vertex, its miter line), on the pavement there,
	-- and how far it reaches down to the lower of two pieces overlapping there
	local function sample(w, lat)
		local p, sg, i, t = hp.point(rg.sAt(w))
		local atStart = t < 1e-4 and (pd.closed or i > 1)
		local atEnd = sg.len - t < 1e-4 and (pd.closed or i < count)
		if atStart or atEnd then
			-- a road vertex: on the miter line, like the road's own lines
			local prev = if atStart then segs[if i > 1 then i - 1 else count] else sg
			local nxt = if atStart then sg else segs[i % count + 1]
			local m = prev.r + nxt.r
			m = if m.Magnitude > 1e-3 then m.Unit else nxt.r
			local q = p + m * (lat / math.max(m:Dot(nxt.r), 0.25))
			local tri = if nxt.quad then nxt elseif prev.quad then prev else nil
			if tri then
				-- along the cross-section of the piece laid as triangles there, as the road and pavement beside it are
				local c0, c1 = if tri == nxt then tri.quad[1] else tri.quad[4], if tri == nxt then tri.quad[2] else tri.quad[3]
				local span = Vector3.new(c1.X - c0.X, 0, c1.Z - c0.Z)
				local k = Vector3.new(q.X - c0.X, 0, q.Z - c0.Z):Dot(span) / span:Dot(span)
				return Vector3.new(q.X, c0.Y + (c1.Y - c0.Y) * k, q.Z), 0
			end
			local y1, y2 = heightOn(prev.a, prev.u, q), heightOn(nxt.a, nxt.u, q)
			return Vector3.new(q.X, math.max(y1, y2), q.Z), math.abs(y1 - y2)
		elseif sg.quad then
			-- on the triangles over the road, level with its edge beyond it (as the pavement there is)
			local q = p + sg.r * lat
			local y = if math.abs(lat) < ctx.W / 2 then pieceHeight(sg, q) else edgePoint(sg, t, rg.side, ctx.W / 2).Y
			return Vector3.new(q.X, y, q.Z), 0
		end
		return p + sg.r * lat, 0
	end
	for _, w in ws do
		if not last or w - last > 1e-4 then
			last = w
			local lat = rg.side * offAt(w)
			local pt, lift = sample(w, lat)
			if width then
				-- a wide strip lies level across: on the highest point under it, reaching down to the lowest
				local top, bottom = pt.Y, pt.Y - lift
				for _, d in { -width / 2, width / 2 } do
					local q, l = sample(w, lat + d)
					top, bottom = math.max(top, q.Y), math.min(bottom, q.Y - l)
				end
				pt, lift = Vector3.new(pt.X, top, pt.Z), top - bottom
			end
			table.insert(pts, pt)
			table.insert(lifts, lift)
		end
	end
	if not rg.isExit then
		-- an entrance travels from the junction outward
		for k = 1, #pts // 2 do
			local j = #pts - k + 1
			pts[k], pts[j] = pts[j], pts[k]
			lifts[k], lifts[j] = lifts[j], lifts[k]
		end
	end
	return pts, lifts
end

-- The ramp's pavement beside the road: per road segment a strip from the road edge out to the region's outer edge
-- (mitered like template strips, on the road piece's plane), plus a flat wedge where a lane tapers; beside a piece
-- laid as triangles, triangles from its edge. Each sits level with the road piece beside it (whose height takes
-- turns where boxes overlap at a bend on the flat, as these strips do too), so the road's edge shows no step; the
-- ramp's own road starts square at the junction, flush with them. top and thick (optional): the pieces' top this far
-- above the pavement's (0) and their thickness (the road's Thickness): the same layout further down, as a platform.
local function emitRegionSurface(parent, rg: any, flatBase, wedgeBase, top: number?, thick: number?)
	local ctx, hp = rg.ctx, rg.ctx.hp
	local pd, segs = ctx.pd, ctx.pd.segs
	local count = #segs
	local drop: number, T: number = top or 0, thick or ctx.T
	local name: string = flatBase.Name
	local halfW, side = ctx.W / 2, rg.side
	local sA, sB = rg.sAt(0), rg.sAt(rg.Lr)
	local lo, hi = math.min(sA, sB), math.max(sA, sB)
	local made = 0
	local function miter(v, x0, x1, flat)
		local phi = pd.turn[v] or 0
		if math.abs(phi) < 1e-3 then
			-- straight on in plan: at a dip, on past the joint so the undersides meet, as the road's own pieces (from
			-- the pavement's top, so a platform's meet too)
			return dipReach(segs[if v > 1 then v - 1 else count], segs[v], T - drop)
		end
		local t = math.clamp(math.tan(phi / 2), -1, 1)
		return math.max(x0 * t, x1 * t) / flat
	end
	local function place(base, size, cf)
		local p = base:Clone()
		p.Size = size
		p.CFrame = cf
		p.Parent = parent
		made += 1
	end
	local pieces = {}
	eachSegment(hp, lo, hi, function(i, ta, tb, s0)
		table.insert(pieces, { i, ta, tb, s0 })
	end)
	local raises = table.create(#pieces, 0)
	for k, pc in pieces do
		raises[k] = segs[pc[1]].raise or 0
	end
	for k, pc in pieces do
		local i, ta, tb, s0 = pc[1], pc[2], pc[3], pc[4]
		local sg = segs[i]
		local ts = { ta, tb }
		for _, b in rg.breaks do
			local t = rg.sAt(b) - s0
			if t > ta + 1e-4 and t < tb - 1e-4 then
				table.insert(ts, t)
			end
		end
		table.sort(ts)
		local raise = raises[k]
		local startV, endV = i, if pd.closed then i % count + 1 else i + 1
		local interiorStart, interiorEnd = pd.closed or i > 1, pd.closed or i < count
		-- beside a box, the flat strip from the road's edge runs on as one part across the breaks between lanes'
		-- tapers wherever it keeps its width (a lane opening beside one already open), a wedge for each taper
		local pend: any = nil
		local function flush()
			if not pend then
				return
			end
			local x0, x1 = side * halfW, side * (halfW + pend.w)
			x0, x1 = math.min(x0, x1), math.max(x0, x1)
			local atJunction1 = math.abs(s0 + pend.tq - rg.s) < 1e-4
			local e0 = if pend.tp < 1e-4 and interiorStart and not pend.atJunction0 then miter(startV, x0, x1, sg.flat) else 0
			local e1 = if pend.tq > sg.len - 1e-4 and interiorEnd and not atJunction1 then miter(endV, x0, x1, sg.flat) else 0
			local len = pend.tq + e1 - pend.tp + e0
			local center = sg.a + sg.d * ((pend.tp - e0 + pend.tq + e1) / 2) + sg.r * ((x0 + x1) / 2) + sg.u * (raise + drop - T / 2)
			place(flatBase, Vector3.new(pend.w, T, len), CFrame.fromMatrix(center, sg.r, sg.u, -sg.d))
			pend = nil
		end
		for q = 1, #ts - 1 do
			local tp, tq = ts[q], ts[q + 1]
			local op, oq = rg.outer(rg.wAt(s0 + tp)), rg.outer(rg.wAt(s0 + tq))
			local o0, o1 = math.min(op, oq), math.max(op, oq)
			-- no miter at the junction itself: the ramp's road starts square there, flush with this strip
			local atJunction0 = math.abs(s0 + tp - rg.s) < 1e-4
			local atJunction1 = math.abs(s0 + tq - rg.s) < 1e-4
			if sg.quad then
				if math.max(op, oq) < 0.01 then
					-- (nothing added beyond the edge here yet: the ramp's lanes in the room the road's bike lane leaves)
					continue
				end
				-- beside a piece laid as triangles, triangles too: from the road's own edge outward, level along the
				-- road's cross-section at a joint (where the next piece's meet them) and square across elsewhere
				local function cut(t, o, section)
					if section then
						local c, other = sg.quad[section[1]], sg.quad[section[2]]
						local m = Vector3.new(c.X - other.X, 0, c.Z - other.Z)
						local span = m.Magnitude
						m /= span
						local dist = o / math.max(m:Dot(sg.r * side), 0.25)
						return c, Vector3.new(c.X + m.X * dist, c.Y + (c.Y - other.Y) * dist / span, c.Z + m.Z * dist)
					end
					local inner = edgePoint(sg, t, side, halfW)
					local out = sg.r * (side * o)
					return inner, Vector3.new(inner.X + out.X, inner.Y, inner.Z + out.Z)
				end
				local secStart = if tp < 1e-4 and interiorStart and not atJunction0
					then (if side > 0 then { 2, 1 } else { 1, 2 })
					else nil
				local secEnd = if tq > sg.len - 1e-4 and interiorEnd and not atJunction1
					then (if side > 0 then { 3, 4 } else { 4, 3 })
					else nil
				local up = Vector3.new(0, raise + drop, 0)
				local ip, xp = cut(tp, op, secStart)
				local iq, xq = cut(tq, oq, secEnd)
				ip, xp, iq, xq = ip + up, xp + up, iq + up, xq + up
				if op < 0.01 then
					made += emitTriangle(parent, wedgeBase, ip, xq, iq, T, name)
				elseif oq < 0.01 then
					made += emitTriangle(parent, wedgeBase, ip, xp, iq, T, name)
				elseif ip.Y + xq.Y <= xp.Y + iq.Y then
					made += emitTriangle(parent, wedgeBase, ip, xp, xq, T, name)
					made += emitTriangle(parent, wedgeBase, ip, xq, iq, T, name)
				else
					made += emitTriangle(parent, wedgeBase, ip, xp, iq, T, name)
					made += emitTriangle(parent, wedgeBase, xp, xq, iq, T, name)
				end
				continue
			end
			if pend and math.abs(pend.w - o0) > 1e-6 then
				flush()
			end
			if o0 > 0.01 then
				if pend then
					pend.tq = tq
				else
					pend = { tp = tp, tq = tq, w = o0, atJunction0 = atJunction0 }
				end
			end
			if o1 - o0 > 0.01 then
				local x0, x1 = side * (halfW + o0), side * (halfW + o1)
				x0, x1 = math.min(x0, x1), math.max(x0, x1)
				local e0 = if tp < 1e-4 and interiorStart and not atJunction0 then miter(startV, x0, x1, sg.flat) else 0
				local e1 = if tq > sg.len - 1e-4 and interiorEnd and not atJunction1 then miter(endV, x0, x1, sg.flat) else 0
				local len = tq + e1 - tp + e0
				local center = sg.a + sg.d * ((tp - e0 + tq + e1) / 2) + sg.r * ((x0 + x1) / 2) + sg.u * (raise + drop - T / 2)
				-- a WedgePart's triangle spans its Y (across, outward) and Z (along, toward the wide end)
				local across = sg.r * side
				local toWide = if oq > op then sg.d else -sg.d
				place(wedgeBase, Vector3.new(T, o1 - o0, len), CFrame.fromMatrix(center, across:Cross(toWide), across, toWide))
			end
		end
		flush()
	end
	return made
end

-- The ramp's centerline: its waypoints with each joined end moved onto its junction beside the road, leaving (or
-- arriving) exactly along the road so the ramp peels away tangentially; smoothed and fitted like any road.
-- adjust(samples, ctrl), if given, may change the spline samples before the fit (ctrl = the sample index of each
-- waypoint, the junctions included, in order).
local function rampPath(pts: any, startJ: any, endJ: any, halfW: number, adjust: any): any
	local n = #pts
	-- A virtual point past a junction q makes the spline's tangent there exactly t: the neighbouring point turned
	-- half a turn about t (centripetal Catmull-Rom then sees equal spans whose sum lies along t).
	local function beyond(q, t, neighbour, sign)
		local v = (neighbour - q) * sign
		local along = v:Dot(t)
		local mirrored = if along > 1e-3 then t * (2 * along) - v else t * v.Magnitude
		return q - mirrored * sign
	end
	local list = {}
	if startJ then
		table.insert(list, beyond(startJ.q, startJ.t, if endJ and n == 2 then endJ.q else pts[2], 1))
		table.insert(list, startJ.q)
	else
		table.insert(list, pts[1])
	end
	for i = 2, n - 1 do
		table.insert(list, pts[i])
	end
	local last = if endJ then endJ.q else pts[n]
	if endJ then
		table.insert(list, endJ.q)
		table.insert(list, beyond(endJ.q, endJ.t, if startJ and n == 2 then startJ.q else pts[n - 1], -1))
	else
		table.insert(list, last)
	end
	local samples, spanStart = sampleSpline(list, false)
	-- the spans out to the virtual points only shape the tangents
	local first = if startJ then spanStart[2] else 1
	local stop = if endJ then spanStart[#spanStart] else #samples
	local kept = table.move(samples, first, stop, 1, table.create(stop - first + 1))
	if startJ then
		kept[1] = startJ.q
	end
	if endJ then
		kept[#kept] = endJ.q
	end
	if adjust then
		-- where each waypoint (the junctions included) lies among the samples kept
		local ctrl = {}
		for k = if startJ then 2 else 1, if endJ then #list - 1 else #list do
			local idx = if k <= #spanStart then spanStart[k] else #samples
			if idx >= first and idx <= stop then
				table.insert(ctrl, idx - first + 1)
			end
		end
		adjust(kept, ctrl)
	end
	local bend, simple = fitOptions(halfW)
	local path = fitPath(kept, false, S.CurveTolerance, true, if smoothSlopes() then nil else halfW, S.SlopeTolerance,
		bend, simple)
	-- leave (and arrive at) a junction exactly along the road for a short way, so the ramp's square end lines up
	-- with the pavement beside the road, flush and without a sliver of gap or overlap
	if startJ then
		path[1] = startJ.q
		local lead = math.min(halfW, 0.4 * (path[2] - path[1]).Magnitude)
		table.insert(path, 2, startJ.q + startJ.t * lead)
	end
	if endJ then
		local m = #path
		path[m] = endJ.q
		local lead = math.min(halfW, 0.4 * (path[m] - path[m - 1]).Magnitude)
		table.insert(path, m, endJ.q - endJ.t * lead)
	end
	return path
end

-- Keeps a ramp level with the road it joins until its pavement has left the road's (the nose): while they overlap,
-- the ramp's shoulder must stay tucked under the road and its lines on top of it. From the nose it curves smoothly
-- (leaving at the road's grade) to the height of its next waypoint (or, with none in between, the other end's
-- nose), rather than catching up all at once with where its own curve had got to by then. samples = dense spline
-- points in travel order; ctrl = the sample index of each waypoint, in order.
local function levelWithRoads(samples: any, ends: any, rampW: number, ctrl: { number })
	local n = #samples
	local dist: { number } = table.create(n, 0)
	for k = 2, n do
		dist[k] = dist[k - 1] + (samples[k] - samples[k - 1]).Magnitude
	end
	-- the curve's own grade at each waypoint, before anything changes
	local function gradeAt(k: number): number
		local a, b = math.max(k - 1, 1), math.min(k + 1, n)
		local span = dist[b] - dist[a]
		return if span > 1e-6 then (samples[b].Y - samples[a].Y) / span else 0
	end
	local ownGrade = {}
	for _, k in ctrl do
		ownGrade[k] = gradeAt(k)
	end
	local noses = {}
	for _, e in ends do
		local ctx, att = e.ctx, e.att
		-- the ramp's side facing the road, in the ramp's own right-hand terms
		local towardRoad = -att.side * att.tau
		local function clearance(k)
			local a, b = samples[math.max(k - 1, 1)], samples[math.min(k + 1, n)]
			local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			if d.Magnitude < 1e-6 then
				return -math.huge
			end
			local r = Vector3.new(-d.Z, 0, d.X).Unit
			return att.side * ctx.hp.project(samples[k] + r * (towardRoad * rampW / 2)).lateral - ctx.W / 2
		end
		local first, step = if e.isExit then 1 else n, if e.isExit then 1 else -1
		local k, nose = first, nil
		while k + step >= 1 and k + step <= n do
			k += step
			if clearance(k) >= 0 then
				nose = k
				break
			end
		end
		nose = nose or k
		-- level with the road up to the nose
		local j = first
		while true do
			local p = samples[j]
			samples[j] = Vector3.new(p.X, edgeHeight(ctx, ctx.hp.project(p).s, att.side), p.Z)
			if j == nose then
				break
			end
			j += step
		end
		-- the road's grade there, in travel order
		local back = nose - step
		local span = math.abs(dist[nose] - dist[back])
		noses[e.isExit] = {
			k = nose,
			grade = if span > 1e-6 then (samples[nose].Y - samples[back].Y) / (dist[nose] - dist[back]) else 0,
		}
	end
	-- a smooth rise or fall between samples k0 and k1 (heights there kept), leaving k0 at grade m0 and reaching k1 at
	-- m1 (no kink either side), the grades scaled down where they're steep for the rise so it can't swing far past
	-- (Fritsch-Carlson)
	local function ease(k0: number, k1: number, m0: number, m1: number)
		local len = dist[k1] - dist[k0]
		if k1 - k0 < 2 or len < 1e-3 then
			return
		end
		local y0, y1 = samples[k0].Y, samples[k1].Y
		local slope = (y1 - y0) / len
		if math.abs(slope) > 1e-6 then
			local a, b = m0 / slope, m1 / slope
			if a * a + b * b > 9 then
				local tau = 3 / math.sqrt(a * a + b * b)
				m0, m1 = tau * m0, tau * m1
			end
		end
		for k = k0 + 1, k1 - 1 do
			local t = (dist[k] - dist[k0]) / len
			local t2, t3 = t * t, t * t * t
			local y = (2 * t3 - 3 * t2 + 1) * y0 + (t3 - 2 * t2 + t) * len * m0 + (-2 * t3 + 3 * t2) * y1 + (t3 - t2) * len * m1
			local p = samples[k]
			samples[k] = Vector3.new(p.X, y, p.Z)
		end
	end
	local startNose, endNose = noses[true], noses[false]
	local lo, hi = if startNose then startNose.k else 1, if endNose then endNose.k else n
	-- the waypoints strictly between the noses, with room to ease into
	local inner = {}
	for _, k in ctrl do
		if k > lo and k < hi and dist[k] - dist[lo] > 10 and dist[hi] - dist[k] > 10 then
			table.insert(inner, k)
		end
	end
	if startNose and endNose and #inner == 0 then
		ease(lo, hi, startNose.grade, endNose.grade)
	else
		if startNose then
			local k1 = inner[1] or n
			ease(lo, k1, startNose.grade, ownGrade[k1] or gradeAt(k1))
		end
		if endNose then
			local k0 = inner[#inner] or 1
			ease(k0, hi, ownGrade[k0] or gradeAt(k0), endNose.grade)
		end
	end
end

-- Line poly (lifts lift, map = original point indices) from where measure(point) first reaches limit, walking in
-- from its start (or its end if fromEnd), to the other end; nil if it never does.
local function trimFrom(poly, lift, map, fromEnd, measure, limit)
	local n = #poly
	local prevK, prevM
	for step = 1, n do
		local k = if fromEnd then n - step + 1 else step
		local m = measure(poly[k])
		if m >= limit then
			local pts, lifts, idx = {}, {}, {}
			local function add(p, l, i)
				table.insert(pts, p)
				table.insert(lifts, l)
				table.insert(idx, i)
			end
			local cut = if prevK then poly[prevK]:Lerp(poly[k], (limit - prevM) / (m - prevM)) else nil
			if fromEnd then
				for j = 1, k do
					add(poly[j], lift[j], map[j])
				end
				if cut then
					add(cut, math.max(lift[k], lift[prevK]), map[k])
				end
			else
				if cut then
					add(cut, math.max(lift[k], lift[prevK]), map[prevK])
				end
				for j = k, n do
					add(poly[j], lift[j], map[j])
				end
			end
			return pts, lifts, idx
		end
		prevK, prevM = k, m
	end
	return nil
end

-- Joins line parts { pts, lifts, map?, dip? } end to end (a point shared with the previous part is kept once).
-- Returns the points, lifts and a chordDip for walker combining the parts' own (map = their point indices).
local function joinParts(parts: any)
	local pts: { any }, lifts: { number }, ranges = {}, {}, {}
	for pi, part in parts do
		local localAt, first = {}, nil
		for k, p in part.pts do
			if k == 1 and #pts > 0 and (p - pts[#pts]).Magnitude < 0.05 then
				lifts[#lifts] = math.max(lifts[#lifts], part.lifts[1])
			else
				table.insert(pts, p)
				table.insert(lifts, part.lifts[k])
			end
			first = first or #pts
			localAt[#pts] = if part.map then part.map[k] else k
		end
		if first then
			ranges[pi] = { first, #pts, localAt }
		end
	end
	local function dip(a: any, b: any, k1: number, k2: number): number
		local worst = -math.huge
		for pi, part in parts do
			local r: any = ranges[pi]
			if part.dip and r and k2 >= r[1] and k1 <= r[2] then
				local i1, i2 = math.max(k1, r[1]), math.min(k2, r[2])
				worst = math.max(worst, part.dip(a, b, r[3][i1], r[3][i2]))
			end
		end
		return worst
	end
	return pts, lifts, dip
end

-- Continues a line along the ramp (poly from offsetPath on it, with lift and chordDip) at each joined end:
-- besideRoad(e) returns the polyline it continues as beside the road there ({ pts, lifts }), or { measure, limit,
-- onCut } when it must only start once it has left the road (measure(point) >= limit; onCut gets that point), or
-- nil. Returns the joined points, lifts and chordDip, or nil if nothing is left of it.
local function rampLine(plan: any, poly: any, lift: any, dip: any, besideRoad: any): (any, any, any)
	local map = table.create(#poly)
	for k = 1, #poly do
		map[k] = k
	end
	local keep = { pts = poly, lifts = lift, map = map, dip = dip }
	local parts = {}
	for which, e in plan.ends do
		local spec = besideRoad(e)
		if spec and spec.measure then
			if keep then
				local tp, tl, tm = trimFrom(keep.pts, keep.lifts, keep.map, not e.isExit, spec.measure, spec.limit)
				keep = if tp then { pts = tp, lifts = tl, map = tm, dip = dip } else nil
				if tp and spec.onCut then
					spec.onCut(if e.isExit then tp[1] else tp[#tp])
				end
			end
		elseif spec then
			parts[which] = spec
		end
	end
	if not keep then
		return nil
	end
	local list = {}
	if parts.start then
		table.insert(list, parts.start)
	end
	table.insert(list, keep)
	if parts.finish then
		table.insert(list, parts.finish)
	end
	return joinParts(list)
end

-- Line pts (lifts) along a road's (ctx's) side beside it, in either order, set out d studs further from the road square
-- to each of its runs (mitred at its joints; at its ends square to the road), as the outer side of a strip laid along
-- pts lies. At the end where it parts from the road's own line (centerline distance s0), the line moves to where the
-- road's line set out the same meets its first run's, as the outer corner of a mitred joint there does. Returns the
-- points, their lifts and that point's centerline distance (nil if it stayed).
function Plan2.setOut(ctx: any, side: number, pts: { any }, lifts: { number }, d: number, s0: number): ({ any }, { number }, number?)
	local n = #pts
	local function flat(v: any): any
		return Vector3.new(v.X, 0, v.Z)
	end
	-- (the road's own heading and the way away from it there)
	local function frame(p: any): (any, any)
		local _, sg = ctx.hp.point(ctx.hp.project(p).s)
		local r, f = flat(sg.r), flat(sg.d)
		return (if r.Magnitude > 1e-6 then r.Unit else Vector3.xAxis) * side, if f.Magnitude > 1e-6 then f.Unit else Vector3.zAxis
	end
	local runs: { any } = {}
	for k = 1, n - 1 do
		local dir = flat(pts[k + 1] - pts[k])
		if dir.Magnitude > 1e-4 then
			dir = dir.Unit
			local nrm = Vector3.new(-dir.Z, 0, dir.X)
			runs[k] = { dir = dir, n = if nrm:Dot((frame(pts[k]))) < 0 then -nrm else nrm }
		end
	end
	for k = 2, n - 1 do
		runs[k] = runs[k] or runs[k - 1]
	end
	for k = n - 2, 1, -1 do
		runs[k] = runs[k] or runs[k + 1]
	end
	local out, outLifts = table.create(n + 1), table.create(n + 1)
	for k = 1, n do
		local a, b = runs[k - 1], runs[k]
		local off: any
		if k == 1 or k == n or not (a and b) then
			off = (frame(pts[k])) * d
		else
			local m = a.n + b.n
			m = if m.Magnitude > 1e-6 then m.Unit else b.n
			off = m * (d / math.max(m:Dot(b.n), 0.25))
		end
		out[k], outLifts[k] = pts[k] + off, lifts[k]
	end
	local moved: number? = nil
	if n >= 2 then
		local atStart = math.abs(ctx.hp.project(pts[1]).s - s0) <= math.abs(ctx.hp.project(pts[n]).s - s0)
		local e, k2 = if atStart then 1 else n, if atStart then 2 else n - 1
		local run = runs[if atStart then 1 else n - 1]
		local away, ahead = frame(pts[e])
		local span = flat(pts[k2] - pts[e])
		if run and span.Magnitude > 0.02 and away:Dot(run.n) < 0.99999 then
			-- (ahead: along the road into the line; the meeting point lies back from the end, by d tan(half the turn))
			ahead = if ahead:Dot(span) < 0 then -ahead else ahead
			local A, B = flat(out[e]), flat(pts[e]) + run.n * d
			local dir = if run.dir:Dot(span) < 0 then -run.dir else run.dir
			local den = ahead.X * dir.Z - ahead.Z * dir.X
			if math.abs(den) > 1e-4 then
				local t = ((B.X - A.X) * dir.Z - (B.Z - A.Z) * dir.X) / den
				if math.abs(t) < math.max(d, 1) then
					local was = ctx.hp.project(out[e]).s
					out[e] = out[e] + ahead * t
					moved = ctx.hp.project(out[e]).s
					-- (on along the road's grade)
					out[e] += Vector3.new(0, edgeHeight(ctx, moved, side) - edgeHeight(ctx, was, side), 0)
				end
			end
		end
	end
	return out, outLifts, moved
end

-- Where a road's (ctx's) edge barrier stops for a ramp's region rg and the ramp's outer barrier (line rp, in either
-- order: an exit's runs from the region's start, an entrance's to it) carries on from it: { s, at (rp's end there),
-- into = the ramp barrier's heading from there, away = the road barrier's heading away from the opening }, so each side
-- can mitre the joint (see emitBarrier); nil if rp is short.
local function barrierJoint(ctx: any, rg: any, rp: any): any
	local s0: number = rg.sAt(0)
	local total = ctx.hp.total
	local ahead: number = rg.sAt(math.min(1, rg.Lr)) - s0
	if ctx.pd.closed then
		ahead = (ahead + total / 2) % total - total / 2
	end
	local n = #rp
	if n < 2 then
		return nil
	end
	local function off(p: any): number
		local d = ctx.hp.project(p).s - s0
		return math.abs(if ctx.pd.closed then (d + total / 2) % total - total / 2 else d)
	end
	local first, last, step = 1, n, 1
	if off(rp[n]) < off(rp[1]) then
		first, last, step = n, 1, -1
	end
	for k = first + step, last, step do
		if (rp[k] - rp[first]).Magnitude > 0.5 then
			local sg: any = ctx.pd.segs[(ctx.hp.at(s0))]
			return { s = s0, at = rp[first], into = (rp[k] - rp[first]).Unit, away = if ahead > 0 then -sg.d else sg.d }
		end
	end
	return nil
end

-- The ramp's barriers, when a road side it leaves has them: the outer one carries on from the road's barrier
-- along the region's outer edge, the inner one starts at the nose, where the ramp's pavement has left the road's
-- (e.nose = centerline distance on the road there, where the road's barrier resumes). With sidewalks (see
-- rampSidewalkLines) they stand on their outer edges, the inner one starting where its sidewalk does.
local function rampBarrierLines(plan: any, bt: any)
	local lines = {}
	for _, sideR in { 1, -1 } do
		-- (lined up with the edge, or the outer edge of the sidewalk it stands on: emitBarrier sets it bt.inset in)
		local walk = if sidewalkOn(sideR) then S.SidewalkWidth else 0
		local off = sideR * (plan.rampW / 2 + walk - bt.hi)
		local poly, lift = offsetPath(plan.pd.path, plan.pd.segs, false, plan.roundAt, off, plan.rampW / 2, bt.width)
		local joints: { any } = {}
		local pts, lifts = rampLine(plan, poly, lift, nil, function(e: any): any
			local ctx, att = e.ctx, e.att
			local theirs = if walk > 0 and ctx.sidewalk[att.side] then ctx.sidewalkW else 0
			if att.side * att.tau * sideR < 0 then
				return {
					measure = function(p: any): number
						return att.side * ctx.hp.project(p).lateral - bt.hi - ctx.W / 2 - theirs
					end,
					limit = if walk > 0 then 0.5 else 0.25,
					onCut = function(p)
						e.nose = ctx.hp.project(p).s
					end,
				}
			elseif ctx.barrier[att.side] then
				local rg: any = e.rg
				local rp: any, rl: any
				if theirs > 0 then
					-- on the sidewalk along the region's outer edge (see rampSidewalkLines): its line set out square to
					-- that sidewalk's, so its face stays flush with the sidewalk's outer side where the edge tapers
					local wp: any, wl: any = regionLine(rg, 0, rg.Lr, function(w: number): number
						return ctx.W / 2 + rg.outer(w)
					end, 0.05)
					rp, rl, e.barrierFrom = Plan2.setOut(ctx, att.side, wp, wl, theirs - bt.hi, rg.sAt(0))
				else
					rp, rl = regionLine(rg, 0, rg.Lr, function(w: number): number
						return ctx.W / 2 + rg.outer(w) - bt.hi
					end, bt.width)
				end
				-- the road's barrier stops where this one starts: note the joint so each side mitres it
				local joint: any = barrierJoint(ctx, rg, rp)
				if joint then
					e.barrierJoint = joint
					table.insert(joints, joint)
				end
				return { pts = rp, lifts = rl }
			end
			return nil
		end)
		if pts then
			local joins
			for _, j in joints do
				if (pts[1] - j.at).Magnitude < 0.05 then
					joins = joins or {}
					joins.start = -j.away
				elseif (pts[#pts] - j.at).Magnitude < 0.05 then
					joins = joins or {}
					joins.finish = j.away
				end
			end
			-- (on a sidewalk, standing on it: its curb's height up, as a road's)
			table.insert(lines, {
				pts = pts, lifts = lifts, mirror = sideR < 0, joins = joins, raise = if walk > 0 then S.CurbHeight else 0,
			})
		end
	end
	return lines
end

-- The ramp's emergency lanes (S = the ramp's settings): the outer one carries on from the road's along the region's
-- outer edge (the road's own lane opens over the region), the inner one starts where it has left the road's
-- pavement (e.shoulderNose = centerline distance on the road there). Returns { pts, lifts, width } per lane.
local function rampShoulderLines(plan: any): any
	local lines: { any } = {}
	local _, layout: any = markingLines()
	for _, sideR in { 1, -1 } do
		local inner, outer = shoulderSpan(layout, sideR)
		if inner then
			local width = outer - inner
			local off = sideR * (inner + outer) / 2
			local poly, lift = offsetPath(plan.pd.path, plan.pd.segs, false, plan.roundAt, off, plan.rampW / 2, width)
			local pts, lifts = rampLine(plan, poly, lift, nil, function(e: any): any
				local ctx, att = e.ctx, e.att
				if att.side * att.tau * sideR < 0 then
					return {
						measure = function(p)
							return att.side * ctx.hp.project(p).lateral - width / 2 - ctx.W / 2
						end,
						limit = 0,
						onCut = function(p)
							e.shoulderNose = ctx.hp.project(p).s
						end,
					}
				elseif ctx.shoulder[att.side] then
					-- (its outer side along the road's edge, over the road's own emergency lane and whatever lies between
					-- that and its edge line (a bike lane, opening there too: see rampOpenings), as wide as the ramp's own)
					local mid = (ctx.W / 2 - 2 * LEVEL_STEP) - width / 2
					local rp, rl = regionLine(e.rg, 0, e.rg.Lr, function(w)
						return mid + e.rg.outer(w)
					end, width)
					return { pts = rp, lifts = rl }
				end
				return nil
			end)
			if pts then
				table.insert(lines, { pts = pts, lifts = lifts, width = width })
			end
		end
	end
	return lines
end

-- Where ramp end e's pavement has cleared the sidewalk beside the road it joins (centerline distance on that road),
-- or nil if it never does: going out from the junction, the first joint whose side facing the road lies past it.
local function sidewalkClear(plan: any, e: any): number?
	local ctx: any, side: number = e.ctx, e.att.side
	local path, segs = plan.pd.path, plan.pd.segs
	local n = #path
	local towardRoad = -side * e.att.tau
	local beyond = ctx.W / 2 + ctx.sidewalkW
	local v = if e.isExit then 1 else n
	while v >= 1 and v <= n do
		local before, after = segs[math.max(v - 1, 1)].r, segs[math.min(v, #segs)].r
		local m = before + after
		m = if m.Magnitude > 1e-3 then m.Unit else after
		local q = path[v] + m * (towardRoad * plan.rampW / 2 / math.max(m:Dot(after), 0.25))
		local pr = ctx.hp.project(q)
		if side * pr.lateral >= beyond then
			return pr.s
		end
		v += if e.isExit then 1 else -1
	end
	return nil
end

-- Openings in the roads a ramp joins (by road id): no edge line where its first lane tapers, a dashed one beside the
-- lanes running alongside, and no edge barrier, emergency lane or sidewalk from where the region starts to where the
-- ramp has left the road, or its sidewalk (or to the ramp's far end). Past a bike lane (a bike pocket, see
-- Plan2.rampLanes) the bike lane carries on instead, its lines and paint in short dashes wherever traffic may weave
-- across it - the whole of the region, from the first lane's taper on beside the lanes running alongside up to the
-- junction (bikeRanges) - with a line of its own just outside it between it and the ramp's lanes (bikePast: from where
-- the region's pavement has room for it on to where the ramp's own line facing the road parts from it); an emergency
-- lane outside it opens, one inside it (Next To Sidewalk) stays.
local function rampOpenings(plan: any, pts)
	local openings = {}
	local function range(s1, s2, style)
		return { math.min(s1, s2), math.max(s1, s2), style }
	end
	for _, e in plan.ends do
		local rg, side = e.rg, e.att.side
		local id = e.ctx.rec.id
		local o = openings[id]
			or {
				lineRanges = {}, barrierGaps = {}, shoulderGaps = {}, sidewalkGaps = {}, bikeRanges = {}, bikePast = {},
				platformGaps = {},
			}
		openings[id] = o
		local sp = e.ctx.layout.spans and e.ctx.layout.spans[side]
		local pocket = e.ctx.bike ~= nil and e.ctx.bike[side] == true and sp ~= nil and sp.bike ~= nil
		local weave = range(rg.sAt(0), rg.sAt(rg.Lr), "Dotted")
		o.lineRanges[side] = o.lineRanges[side] or {}
		if pocket then
			table.insert(o.lineRanges[side], weave)
		else
			table.insert(o.lineRanges[side], range(rg.sAt(0), rg.sAt(rg.Lt), "Gap"))
			table.insert(o.lineRanges[side], range(rg.sAt(rg.Lt), rg.sAt(rg.Lr), "Dashed"))
		end
		local farEnd = e.ctx.hp.project(if e.isExit then pts[#pts] else pts[1]).s
		-- (the road's strip runs on into the ramp's at the region's start, see rampBarrierLines / rampSidewalkLines)
		local function joined(gap: any, j: any)
			if j then
				if math.abs(gap[1] - j.s) <= math.abs(gap[2] - j.s) then
					gap.joinLo = j.into
				else
					gap.joinHi = -j.into
				end
			end
		end
		-- (the road's sidewalk carries on past the gore where the ramp's own does, see rampIsland)
		local walkEnd = if e.ctx.sidewalk[side] then (if e.walk then e.walk.s else sidewalkClear(plan, e)) or farEnd else nil
		if walkEnd then
			o.sidewalkGaps[side] = o.sidewalkGaps[side] or {}
			local gap = range(rg.sAt(0), walkEnd, "Gap")
			joined(gap, e.walkJoint)
			table.insert(o.sidewalkGaps[side], gap)
		end
		if e.ctx.barrier[side] then
			o.barrierGaps[side] = o.barrierGaps[side] or {}
			-- on a sidewalk, the road's barrier opens until the ramp has left that too (from where the ramp's meets it,
			-- see Plan2.setOut)
			local gap = range(e.barrierFrom or rg.sAt(0), walkEnd or e.nose or farEnd, "Gap")
			-- (standing on the sidewalk the ramp carries on, it carries on too)
			if not walkEnd or e.walkJoint then
				joined(gap, e.barrierJoint)
			end
			table.insert(o.barrierGaps[side], gap)
		end
		local gapEnd = e.shoulderNose or e.nose or farEnd
		-- Its platform (see emitPlatform) reaches no further out than its edge (out: a hair in) over the region and on
		-- until its sidewalk carries on (or the ramp has left its edge), then no further than that sidewalk until the
		-- ramp's side toward it (and the ramp's sidewalk there) has cleared the platform's reach by half a stud: the
		-- ramp's own platform runs under its pavement, which drops away below the road's beside it.
		do
			local set: any = e.ctx.rec.settings
			local overhang = tonumber(set.PlatformOverhang) or DEFAULTS.PlatformOverhang
			local walkW = if e.ctx.sidewalk[side] then e.ctx.sidewalkW else 0
			local reach = walkW + (if math.abs(overhang) < 0.05 then -0.05 else overhang)
			local hp = pathHelper(plan.pd)
			local half = plan.rampW / 2 + walkW
			local towardRoad = -side * e.att.tau
			local clear: number? = nil
			local s, step = if e.isExit then 0 else hp.total, if e.isExit then 1 else -1
			while not clear and s >= 0 and s <= hp.total do
				local p, sg = hp.point(s)
				local r = Vector3.new(sg.r.X, 0, sg.r.Z)
				local pr = e.ctx.hp.project(p + (if r.Magnitude > 1e-6 then r.Unit else r) * (towardRoad * half))
				if side * pr.lateral - e.ctx.W / 2 >= reach + 0.5 then
					clear = pr.s
				end
				s += step
			end
			local cutTo = walkEnd or e.nose or farEnd
			-- (on the far side of cutTo from the region, if it's further out than that)
			local away = rg.sAt(0) - cutTo
			if clear and walkW <= 0 and (cutTo - clear) * away > 0 then
				cutTo, clear = clear, nil
			end
			o.platformGaps[side] = o.platformGaps[side] or {}
			local edgeOnly = range(rg.sAt(0), cutTo, "Gap")
			edgeOnly.out = -0.05
			table.insert(o.platformGaps[side], edgeOnly)
			if clear and walkW > 0 and (cutTo - clear) * away > 0 then
				local walkOnly = range(cutTo, clear, "Gap")
				walkOnly.out = walkW - 0.05
				table.insert(o.platformGaps[side], walkOnly)
			end
		end
		if e.ctx.shoulderParts[side] and not (pocket and sp.out) then
			o.shoulderGaps[side] = o.shoulderGaps[side] or {}
			table.insert(o.shoulderGaps[side], range(rg.sAt(0), gapEnd, "Gap"))
		end
		if pocket then
			-- (whole over the emergency lane's opening, in short dashes over the weave: all along the ramp's lanes)
			o.bikeRanges[side] = o.bikeRanges[side] or {}
			table.insert(o.bikeRanges[side], range(rg.sAt(0), gapEnd, "Solid"))
			table.insert(o.bikeRanges[side], weave)
			-- its outer line, on the road or on the region's pavement past its edge once that reaches far enough, on to where
			-- the ramp's line facing the road parts from it (see emitRamp), walking out along the ramp from the junction
			local lw = e.ctx.lw
			local need = rg.from + lw / 2 + 0.1 - e.ctx.W / 2
			local w0 = if need > 0 then math.min(need * rg.Lt / math.max(rg.laneW + rg.shift, 1e-3), rg.Lt) else 0
			local part: number? = nil
			local hp = pathHelper(plan.pd)
			local towardRoad, half = -side * e.att.tau, plan.lanes * plan.laneW / 2
			local s, step = if e.isExit then 0 else hp.total, if e.isExit then 1 else -1
			while not part and s >= 0 and s <= hp.total do
				local p, sg = hp.point(s)
				local r = Vector3.new(sg.r.X, 0, sg.r.Z)
				local pr = e.ctx.hp.project(p + (if r.Magnitude > 1e-6 then r.Unit else r) * (towardRoad * half))
				if side * pr.lateral - rg.from >= lw then
					part = pr.s
				end
				s += step
			end
			o.bikePast[side] = o.bikePast[side] or {}
			table.insert(o.bikePast[side], range(rg.sAt(w0), rg.sAt(rg.Lr), "Dotted"))
			table.insert(o.bikePast[side], range(rg.sAt(rg.Lr), part or rg.sAt(rg.Lr), "Solid"))
		end
	end
	return openings
end

-- The ramp's joints (path vertices) between a junction and the nose whose cross-section still reaches over the road
-- it joins: there the ramp lies on that road's surface (and its level extension beyond the edge) instead of level
-- across, so where it turns away across the road's grade it neither pokes up through the road nor leaves a step at
-- its edge, and its side over the road stops at the road's edge flush with it (see rampClip). Returns vertex ->
-- function(plan point) -> height (see roadSurface).
local function rampFollow(plan: any): any
	local follow = {}
	local path, segs = plan.pd.path, plan.pd.segs
	local n = #path
	for _, e in plan.ends do
		local ctx, side = e.ctx, e.att.side
		-- the ramp's side facing the road, in the ramp's own right-hand terms
		local towardRoad = -side * e.att.tau
		local function height(q)
			local pr = ctx.hp.project(q)
			if pr.seg and math.abs(pr.lateral) <= ctx.W / 2 then
				return pieceHeight(ctx.pd.segs[pr.seg], q)
			end
			return edgeHeight(ctx, pr.s, side)
		end
		-- the junction's own section stays level, flush with the pavement beside the road
		local step = if e.isExit then 1 else -1
		local v = if e.isExit then 2 else n - 1
		while v > 1 and v < n do
			local m = segs[v - 1].r + segs[v].r
			m = if m.Magnitude > 1e-3 then m.Unit else segs[v].r
			local reach = plan.rampW / 2 / math.max(m:Dot(segs[v].r), 0.25)
			local inner = path[v] + m * (towardRoad * reach)
			local past = side * ctx.hp.project(inner).lateral - ctx.W / 2
			if past >= -1e-3 then
				-- the joint where it leaves the road's pavement (see splitWhereClear) lies on it too, where a section level
				-- across would miss the road's edge (on a grade, as it crosses it at a slant)
				local outer = path[v] - m * (towardRoad * reach)
				local off = math.max(math.abs(height(inner) - path[v].Y), math.abs(height(outer) - path[v].Y))
				if past < 0.01 and off > 1e-3 then
					follow[v] = height
				end
				break
			end
			follow[v] = height
			v += step
		end
	end
	return follow
end

-- A ramp starts with its side facing the road it joins over that road's pavement: its edge line carries on the
-- road's, so its margin outside that line overlaps the road's edge. Returns its centerline with a point added where
-- that side leaves the road's pavement (none if it's within a few hundredths of a joint), so the pieces up to there
-- can stop at the road's edge (rampClip) and the rest are clear of it.
local function splitWhereClear(path: { any }, plan: any): { any }
	local out = table.clone(path)
	for _, e in plan.ends do
		local ctx, side = e.ctx, e.att.side
		local towardRoad = -side * e.att.tau
		-- how far piece a..b's side facing the road lies past the road's edge at fraction t along it
		local function clear(a: any, b: any, t: number): number
			local f = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Unit
			local q = a:Lerp(b, t) + Vector3.new(-f.Z, 0, f.X) * (towardRoad * plan.rampW / 2)
			return side * ctx.hp.project(q).lateral - ctx.W / 2
		end
		local n = #out
		local k = if e.isExit then 1 else n - 1
		local near, far = if e.isExit then 0 else 1, if e.isExit then 1 else 0
		while k >= 1 and k <= n - 1 do
			local a, b = out[k], out[k + 1]
			local len = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
			if len < 1e-3 or clear(a, b, near) >= -1e-3 then
				break
			end
			if clear(a, b, far) > 0 then
				local lo, hi = near, far
				for _ = 1, 40 do
					local mid = (lo + hi) / 2
					if clear(a, b, mid) > 0 then
						hi = mid
					else
						lo = mid
					end
				end
				-- level with the road's edge there, as the ramp's curve is until it leaves (see levelWithRoads)
				local q = a:Lerp(b, hi)
				local at = Vector3.new(q.X, edgeHeight(ctx, ctx.hp.project(q).s, side), q.Z)
				-- (a joint within 2 studs of it moves there instead: a piece that short would be cut back past its own
				-- length at the next bend, see roadSurface)
				local nearAt, farAt = if e.isExit then k else k + 1, if e.isExit then k + 1 else k
				local toNear, toFar = math.abs(hi - near) * len, math.abs(far - hi) * len
				if toNear <= 2 and nearAt > 1 and nearAt < n then
					out[nearAt] = at
				elseif toFar <= 2 and farAt > 1 and farAt < n then
					out[farAt] = at
				elseif toNear > 0.05 and toFar > 0.05 then
					table.insert(out, k + 1, at)
				end
				break
			end
			k += if e.isExit then 1 else -1
		end
	end
	return out
end

-- The ramp's joints from each junction up to where its side facing the road has left that road's pavement (see
-- splitWhereClear): their cross-sections stop at the road's edge, so the ramp meets the road edge to edge, flush,
-- instead of overlapping it. Returns vertex -> function(left, right) -> left, right (see roadSurface).
local function rampClip(plan: any): any
	local clip = {}
	local path, segs = plan.pd.path, plan.pd.segs
	local n = #path
	for _, e in plan.ends do
		local ctx, side = e.ctx, e.att.side
		local towardRoad = -side * e.att.tau
		local function over(q: any): number
			return side * ctx.hp.project(q).lateral - ctx.W / 2
		end
		local function trim(l: any, r: any): (any, any)
			local inner, outer = if towardRoad > 0 then r else l, if towardRoad > 0 then l else r
			if over(inner) < 0 and over(outer) > 0 then
				-- from the outer point (clear) toward the inner one, to the road's edge
				local lo, hi = 0, 1
				for _ = 1, 40 do
					local mid = (lo + hi) / 2
					if over(outer:Lerp(inner, mid)) > 0 then
						lo = mid
					else
						hi = mid
					end
				end
				inner = outer:Lerp(inner, lo)
			end
			if towardRoad > 0 then
				return outer, inner
			end
			return inner, outer
		end
		local v = if e.isExit then 1 else n
		while v >= 1 and v <= n do
			local a, b = segs[v - 1], segs[v]
			local m, reach = (a or b).r, plan.rampW / 2
			if a and b then
				local sum = a.r + b.r
				m = if sum.Magnitude > 1e-3 then sum.Unit else b.r
				reach /= math.max(m:Dot(b.r), 0.25)
			end
			if over(path[v] + m * (towardRoad * reach)) >= -1e-3 then
				-- the joint where it leaves: its pieces are laid as triangles too where it lies on the road (rampFollow)
				if plan.follow[v] then
					clip[v] = trim
				end
				break
			end
			clip[v] = trim
			v += if e.isExit then 1 else -1
		end
	end
	return clip
end

-- The room a road's bike lane on `side` takes beside its edge line (set = its settings, bw = its barriers' width as
-- for laneLayout, layout = its layout): a ramp has none, its lanes taking that room over beside the road (see
-- rampRegion), its own edges as wide as the road's would be without it.
function Plan2.bikeRoom(set: any, bw: number?, side: number, layout: any): number
	if not (if side > 0 then set.RightBikeLane else set.LeftBikeLane) then
		return 0
	end
	local plain = table.clone(set)
	plain.LeftBikeLane, plain.RightBikeLane = false, false
	local edge: number = withSettings(plain, function(): number
		return edgeLineAt(laneLayout(bw), side)
	end)
	return math.max(edge - edgeLineAt(layout, side), 0)
end

-- Where a ramp's lanes start beside road ctx on `side`: the (unsigned) offset of the line they're measured from, its
-- edge line, or past a bike lane there the line just outside that (a bike pocket: the bike lane carries on beside the
-- road's lanes, the ramp's opening past it, traffic weaving across it to reach them, see rampOpenings); and how much
-- further out that lies than the road's edge line would without the bike lane (where the ramp's own margin starts).
function Plan2.rampLanes(ctx: any, side: number): (number, number)
	local edge = edgeLineAt(ctx.layout, side)
	local sp = ctx.layout.spans and ctx.layout.spans[side]
	if not (ctx.bike and ctx.bike[side] and sp and sp.bike) then
		return edge, 0
	end
	local plain = edge + Plan2.bikeRoom(ctx.rec.settings, ctx.bt and ctx.bt.width, side, ctx.layout)
	local from = math.max(plain, sp.bike[2] + ctx.lw / 2)
	return from, from - plain
end

-- Plans ramp rec against the roads it joins (getCtx(id) = road context or nil): its centerline, the regions beside
-- each joined road and the openings those roads need (edge line and barrier ranges). nil if it joins no road any more.
local function rampPlan(rec: any, getCtx): any
	-- The ramp's sidewalks (S = the ramp's settings: those of the road side it joins), along its edges: the outer one carrying
	-- on from the road's along the region's outer edge (e.walkJoint, see barrierJoint), the inner one starting where it has
	-- cleared the road's sidewalk (or edge) by half a stud (e.walk = { at = its start on the ramp's edge, out = its far
	-- corner there, s = centerline distance on the road abreast of that, where the road's sidewalk carries on }). Returns
	-- { pts, lifts, mirror, joins } per side.
	local function rampSidewalkLines(plan: any): { any }
		local lines: { any } = {}
		local walkW = S.SidewalkWidth
		local hp = pathHelper(plan.pd)
		for _, sideR in { 1, -1 } do
			if sidewalkOn(sideR) then
				local poly, lift = offsetPath(plan.pd.path, plan.pd.segs, false, plan.roundAt, sideR * plan.rampW / 2, plan.rampW / 2, 0.05)
				local joints: { any } = {}
				local pts, lifts = rampLine(plan, poly, lift, nil, function(e: any): any
					local ctx, att = e.ctx, e.att
					local theirs = if ctx.sidewalk[att.side] then ctx.sidewalkW else 0
					if att.side * att.tau * sideR < 0 then
						return {
							measure = function(p: any): number
								return att.side * ctx.hp.project(p).lateral - walkW - ctx.W / 2 - theirs
							end,
							limit = 0.5,
							onCut = function(p: any)
								local sg = plan.pd.segs[hp.project(p).seg or 1]
								local out = p + Vector3.new(sg.r.X, 0, sg.r.Z).Unit * (sideR * walkW)
								e.walk = { at = p, out = out, s = ctx.hp.project(out).s }
							end,
						}
					elseif theirs > 0 then
						local rg: any = e.rg
						local rp: any, rl: any = regionLine(rg, 0, rg.Lr, function(w: number): number
							return ctx.W / 2 + rg.outer(w)
						end, 0.05)
						local joint: any = barrierJoint(ctx, rg, rp)
						if joint then
							e.walkJoint = joint
							table.insert(joints, joint)
						end
						return { pts = rp, lifts = rl }
					end
					return nil
				end)
				if pts then
					local joins
					for _, j in joints do
						if (pts[1] - j.at).Magnitude < 0.05 then
							joins = joins or {}
							joins.start = -j.away
						elseif (pts[#pts] - j.at).Magnitude < 0.05 then
							joins = joins or {}
							joins.finish = j.away
						end
					end
					-- (inner: facing the road at an end, starting where it has left the road's sidewalk)
					local inner = false
					for _, e in plan.ends do
						inner = inner or e.att.side * e.att.tau * sideR < 0
					end
					table.insert(lines, { pts = pts, lifts = lifts, mirror = sideR < 0, joins = joins, inner = inner })
				end
			end
		end
		return lines
	end

	-- The raised island filling the gore where ramp end e parts from a road with a sidewalk on that side: between the
	-- road's edge and the ramp's, from where those part to where the road's sidewalk and the ramp's carry on (e.walk, see
	-- rampSidewalkLines), its top Curb Height over the road or ramp beside it. Returns its triangles (top points), or nil.
	local function rampIsland(plan: any, e: any): { any }?
		local ctx, att = e.ctx, e.att
		local triangulate = Plan2.triangulate
		if not (e.walk and ctx.sidewalk[att.side]) then
			return nil
		end
		local sideR = -att.side * att.tau
		local poly = offsetPath(plan.pd.path, plan.pd.segs, false, plan.roundAt, sideR * plan.rampW / 2, plan.rampW / 2, 0.05)
		if not e.isExit then
			local rev = {}
			for k = #poly, 1, -1 do
				table.insert(rev, poly[k])
			end
			poly = rev
		end
		local function flat(v: any): any
			return Vector3.new(v.X, 0, v.Z)
		end
		local function past(q: any): number
			return att.side * ctx.hp.project(q).lateral - ctx.W / 2
		end
		-- the ramp's edge from where it leaves the road's to where its sidewalk starts, from the junction out
		local at = flat(e.walk.at)
		local chain: { any } = {}
		for k = 2, #poly do
			local a, b = flat(poly[k - 1]), flat(poly[k])
			if #chain == 0 then
				local pa, pb = past(a), past(b)
				if pb >= 0 then
					table.insert(chain, if pa < 0 then a:Lerp(b, -pa / (pb - pa)) else a)
				end
			end
			if #chain > 0 then
				-- (the sidewalk's start on this run: the chain ends there)
				local ab = b - a
				local len2 = ab:Dot(ab)
				local t = if len2 > 1e-9 then (at - a):Dot(ab) / len2 else 0
				if t >= -1e-3 and t <= 1 + 1e-3 and (a + ab * math.clamp(t, 0, 1) - at).Magnitude < 0.05 then
					table.insert(chain, at)
					break
				end
				table.insert(chain, b)
			end
		end
		if #chain < 2 or (chain[#chain] - at).Magnitude > 0.05 then
			return nil
		end
		-- the road's edge between the same two, and the road sidewalk's start
		local s0, s1 = ctx.hp.project(chain[1]).s, e.walk.s
		local edge = Plan2.edge(ctx, att.side, math.min(s0, s1), math.max(s0, s1))
		if not edge then
			return nil
		end
		if s1 < s0 then
			local rev = {}
			for k = #edge, 1, -1 do
				table.insert(rev, edge[k])
			end
			edge = rev
		end
		local road: { any } = {}
		for _, q in edge do
			table.insert(road, q.p)
		end
		local _, sg = ctx.hp.point(s1)
		local outward = Vector3.new(sg.r.X, 0, sg.r.Z).Unit * (att.side * ctx.sidewalkW)
		local outline: { any } = table.clone(road)
		table.insert(outline, road[#road] + outward)
		table.insert(outline, flat(e.walk.out))
		for k = #chain, 1, -1 do
			table.insert(outline, chain[k])
		end
		local tris = triangulate(outline)
		if #tris == 0 then
			return nil
		end
		-- (each corner on whichever of the two it lies nearer the edge of, a curb's height up)
		local rampGeo = { pd = plan.pd, hp = pathHelper(plan.pd), W = plan.rampW }
		local function top(q: any): any
			local fromRoad = math.abs(past(q))
			local fromRamp = math.abs(math.abs(rampGeo.hp.project(q).lateral) - plan.rampW / 2)
			local y = if fromRoad <= fromRamp then surfaceHeight(ctx, q) else surfaceHeight(rampGeo, q)
			return Vector3.new(q.X, y + S.CurbHeight, q.Z)
		end
		local out: { any } = {}
		for _, t in tris do
			table.insert(out, { top(t[1]), top(t[2]), top(t[3]) })
		end
		return out
	end

	local params = rec.ramp
	local lanes = math.clamp(math.round(tonumber(params.lanes) or 1), 1, 6)
	local ends = {}
	for _, which in { "start", "finish" } do
		local ctx = params[which] and getCtx(params[which])
		if ctx then
			ends[which] = { ctx = ctx, isExit = which == "start" }
		end
	end
	local lookEnd = ends.start or ends.finish
	if not lookEnd then
		return nil
	end
	local look = lookEnd.ctx
	-- which side of that road the ramp joins (its lanes there take the layout of that side)
	local lookSide = 1
	do
		local raw, liftV = rec.points, Vector3.new(0, look.heightOffset, 0)
		local endPt = if lookEnd.isExit then raw[1] else raw[#raw]
		local nextPt = if lookEnd.isExit then raw[2] else raw[#raw - 1]
		if endPt and nextPt then
			local q, o = endPt + liftV, nextPt + liftV
			local att0 = meetRoad(look, q, if lookEnd.isExit then o - q else q - o, lanes)
			lookSide = if att0 then att0.side else 1
		end
	end
	local laneW = look.layout.laneW
	local inset = look.W / 2 - edgeLineAt(look.layout, lookSide)
		- Plan2.bikeRoom(look.rec.settings, look.bt and look.bt.width, lookSide, look.layout)
	local SR = table.clone(look.rec.settings)
	SR.Width = lanes * laneW + 2 * inset
	SR.EdgeInset = inset
	SR.LanesPerDirection = lanes
	SR.TwoWay, SR.Closed, SR.Smooth = false, false, true
	-- (its left edge line in the Line Color, as a ramp's always was)
	SR.OneWayLeftEdge = "Line Color"
	SR.LeftBarrier, SR.RightBarrier, SR.MedianBarrier, SR.MedianType = false, false, false, "None"
	SR.LeftShoulder, SR.RightShoulder = look.shoulder[lookSide], look.shoulder[lookSide]
	SR.LeftBikeLane, SR.RightBikeLane = false, false
	-- (and the sidewalks of that side, drawn by rampSidewalkLines, its barriers standing on them)
	SR.LeftSidewalk, SR.RightSidewalk = look.sidewalk[lookSide] == true, look.sidewalk[lookSide] == true
	SR.MarkingStyle = "Parts"

	return withSettings(SR, function(): any
		local rampW = S.Width
		local pts: { any } = liftedPoints(rec.points)
		if #pts < 2 then
			error("A ramp needs at least 2 distinct points.", 0)
		end
		local plan: any = { rec = rec, SR = SR, lanes = lanes, laneW = laneW, rampW = rampW, ends = {} }
		for which, e: any in ends do
			local q = if e.isExit then pts[1] else pts[#pts]
			local other = if e.isExit then pts[2] else pts[#pts - 1]
			local att = meetRoad(e.ctx, q, if e.isExit then other - q else q - other, lanes)
			if att then
				e.att = att
				-- (its lanes past the road's bike lane there, if it has one: see Plan2.rampLanes)
				local from, shift = Plan2.rampLanes(e.ctx, att.side)
				e.rg = rampRegion(e.ctx, att, lanes, laneW, tonumber(params.taper) or 60, tonumber(params.laneLength) or 80, e.isExit,
					from, shift)
				local base, sg = e.ctx.hp.point(att.s)
				e.c = from + lanes * laneW / 2
				-- level with the road's own edge there, where the pavement beside it meets the ramp
				local onLine = base + sg.r * (att.side * e.c)
				e.q = Vector3.new(onLine.X, edgeHeight(e.ctx, att.s, att.side), onLine.Z)
				e.t = sg.d * att.tau
				plan.ends[which] = e
			end
		end
		if not next(plan.ends) then
			return nil
		end
		-- (a free end carrying on into a roundabout's entry arrives along it, see Plan2.ringLeg)
		local startJ: any, finishJ: any = plan.ends.start, plan.ends.finish
		local fe = rec.flushEnd
		if fe and fe.at == "finish" and not finishJ then
			finishJ = { q = pts[#pts], t = fe.t }
		elseif fe and fe.at == "start" and not startJ then
			startJ = { q = pts[1], t = fe.t }
		end
		local path: any = rampPath(pts, startJ, finishJ, rampW / 2, function(samples: any, ctrl: any)
			levelWithRoads(samples, plan.ends, rampW, ctrl)
		end)
		path = splitWhereClear(path, plan)
		plan.pd = pathData(path, false, rampW / 2 * math.tan(math.rad(S.MiterLimit) / 2))
		plan.follow = rampFollow(plan)
		plan.clip = rampClip(plan)
		-- the ramp meets the road it joins edge to edge (see rampClip), level with it
		plan.roundAt = roadSurface(plan.pd, rampW / 2, 0, -1, plan.follow, plan.clip)
		for _, e in plan.ends do
			if e.ctx.barrier[e.att.side] then
				plan.bt = plan.bt or e.ctx.bt
			end
		end
		plan.barrierLines = if plan.bt then rampBarrierLines(plan, plan.bt) else {}
		plan.shoulderLines = rampShoulderLines(plan)
		plan.walkLines = rampSidewalkLines(plan)
		for _, e in plan.ends do
			e.island = rampIsland(plan, e)
		end
		plan.openings = rampOpenings(plan, pts)
		return plan
	end)
end

-- Builds a planned ramp: its own road (meeting the road it joins edge to edge, level with it), the pavement and
-- tapers beside the road (flush with the ramp where they meet), its lines continuing into those beside the road, its
-- barriers and its emergency lanes.
local function emitRamp(plan: any)
	return withSettings(plan.SR, function()
		local src = prepareSources()
		local model, stats = buildGenerated(plan.pd, src, {
			levelSign = -1,
			follow = plan.follow,
			clip = plan.clip,
			noMarkings = true,
			noBarriers = true,
			noShoulders = true,
			noSidewalks = true,
			-- (its bottom clear of the road's platform where it starts over it, so their faces never lie in one plane)
			platformBase = 0.1,
			-- (where it carries on into a roundabout's entry, see Plan2.ringLeg)
			linkStart = plan.flush ~= nil and plan.flush.start == true,
			linkFinish = plan.flush ~= nil and plan.flush.finish == true,
		})
		model.Name = "Ramp"
		local flatBase = partBase(src.road.base.Color, src.road.base.Material, false, nil, src.road.base.MaterialVariant,
			S.RoadAs == "MeshPart")
		flatBase.Name = "Road"
		local wedgeBase = Instance.new("WedgePart")
		wedgeBase.Name = "RoadTaper"
		wedgeBase.TopSurface = Enum.SurfaceType.Smooth
		wedgeBase.BottomSurface = Enum.SurfaceType.Smooth
		wedgeBase.Color = src.road.base.Color
		wedgeBase.Material = src.road.base.Material
		wedgeBase.MaterialVariant = src.road.base.MaterialVariant
		finishBase(wedgeBase, false)
		for _, e in plan.ends do
			stats.surface += emitRegionSurface(model, e.rg, flatBase, wedgeBase)
		end
		if src.platform then
			-- the platform carries on under the ramp's lanes beside the road, piece for piece, from their bottom down to
			-- clear of the bottoms of the road's own platform (reaching out under their start) and the ramp's (0.1 up), so
			-- none of them lie in one plane
			local platformFlat = finishBase(platformPart(), false)
			local platformWedge = finishBase(platformPart("Wedge"), false)
			for _, e in plan.ends do
				stats.platform += emitRegionSurface(model, e.rg, platformFlat, platformWedge, -e.rg.ctx.T,
					math.max(S.PlatformDepth - 0.05, 0.05))
			end
		end

		local lw: number, lanes: number, laneW: number = S.LineWidth, plan.lanes, plan.laneW
		-- strips on the ramp stop short of its free ends (joined to no road), so their end faces don't lie in the
		-- pavement's (as shortOfEnds in buildGenerated: lines a level step, emergency lanes 2); not where it carries on
		-- into a roundabout's entry (plan.flush, see Plan2.ringLeg), whose own run on from there flush
		local flush: any = plan.flush or {}
		local function shortOfFree(pts: any, by: number)
			local function pull(k: number, toward: number)
				local v = pts[toward] - pts[k]
				if v.Magnitude > 4 * by then
					pts[k] += v * (by / v.Magnitude)
				end
			end
			if #pts >= 2 then
				if not plan.ends.start and not flush.start then
					pull(1, 2)
				end
				if not plan.ends.finish and not flush.finish then
					pull(#pts, #pts - 1)
				end
			end
		end
		-- (and a barrier's or sidewalk's end there runs right to it, square)
		local function flushJoins(joins: any): any
			if not (flush.start or flush.finish) then
				return joins
			end
			local out = if joins then table.clone(joins) else {}
			out.flushStart = out.flushStart or flush.start
			out.flushFinish = out.flushFinish or flush.finish
			return out
		end
		local lines: any = markingLines()
		for _, line in lines do
			local off: number = line[1]
			local poly, lift, _, chordDip = offsetPath(plan.pd.path, plan.pd.segs, false, plan.roundAt, off, S.Width / 2, lw)
			local pts, lifts, dip = rampLine(plan, poly, lift, chordDip, function(e: any): any
				local ctx, att, rg = e.ctx, e.att, e.rg
				-- (the line its lanes are measured from beside the road: its edge line, or past a bike lane, see
				-- Plan2.rampLanes)
				local inner: number = rg.from
				-- which lane boundary this line is beside the road: 0 = the road's edge line, lanes = the outer edge
				local kappa: number = math.round(lanes / 2 + att.side * att.tau * off / laneW)
				if kappa <= 0 then
					-- the road's own (dashed) edge line runs here; this one starts where the two have parted
					return {
						measure = function(p)
							return att.side * ctx.hp.project(p).lateral - inner
						end,
						limit = lw,
					}
				elseif kappa >= lanes then
					-- the outer edge carries on from where the road's edge line stops, at the start of the taper
					local rp, rl = regionLine(rg, 0, rg.Lr, function(w)
						return rg.inner(w) + rg.open(w)
					end)
					return { pts = rp, lifts = rl }
				end
				local rp, rl = regionLine(rg, kappa * (rg.Lt + rg.Lp) + rg.Lt, rg.Lr, function()
					return inner + kappa * laneW
				end)
				return { pts = rp, lifts = rl }
			end)
			if pts then
				shortOfFree(pts, LEVEL_STEP)
				-- the ramp's boxes overlapping at a sharp bend sit a level step apart (downward): its lines reach that far
				for k, l in lifts do
					lifts[k] = l + LEVEL_STEP
				end
				local lineSrc = if line[3] then src.center else src.white
				-- (raised a hair over the road's lines it carries on from, so their joint never lies in one plane)
				stats.marking += emitLine(model, lineSrc, pts, false, lw, line[2], lifts, dip, MARK_TOP + 0.01)
			end
		end

		if plan.bt then
			for _, bl in plan.barrierLines do
				-- (on a sidewalk, its curb's height up)
				local pts = bl.pts
				if bl.raise > 0 then
					pts = table.create(#bl.pts)
					for k, p in bl.pts do
						pts[k] = p + Vector3.new(0, bl.raise, 0)
					end
				end
				-- raised a hair over the road's barrier it runs on from, so their joint never lies in one plane
				stats.barrier += emitBarrier(model, plan.bt, pts, bl.lifts, false, bl.mirror, flushJoins(bl.joins), 0.01)
			end
		end
		if #(plan.walkLines or {}) > 0 then
			local walk = sidewalkTemplate()
			for _, wl in plan.walkLines do
				-- (as the barriers, a hair over the road's sidewalk it runs on from)
				stats.sidewalk += emitBarrier(model, walk, wl.pts, wl.lifts, false, wl.mirror, flushJoins(wl.joins), 0.01)
			end
			-- the gore's island, in the sidewalk's look, down through the road as a sidewalk reaches
			local island: any = Instance.new("WedgePart")
			island.Anchored = true
			island.CanTouch = false
			island.TopSurface = Enum.SurfaceType.Smooth
			island.BottomSurface = Enum.SurfaceType.Smooth
			Materials.paint(island, "SidewalkMaterial")
			island.Color = toColor(S.SidewalkColor)
			local depth = S.CurbHeight + math.max(S.Thickness - LEVEL_STEP, 0.01)
			for _, e in plan.ends do
				for _, t in e.island or {} do
					stats.sidewalk += emitTriangle(model, island, t[1], t[2], t[3], depth, "Sidewalk")
				end
			end
			if src.platform then
				-- the platform out under its sidewalks too, as a road's (from where each starts; its bottom clear of the
				-- ramp's platform's and the road's, so none of them lie in one plane), with no overhang past one facing the
				-- road, which starts only half a stud past the road's sidewalk
				local over = if math.abs(S.PlatformOverhang) < 0.05 then -0.05 else S.PlatformOverhang
				for _, wl in plan.walkLines do
					-- (emitBarrier sets it in by its base raise too: out to a hair inside the road's platform beside it)
					local w = S.SidewalkWidth + (if wl.inner then -0.05 else over) + 0.1
					local strip = src.platform.edge(w, platformRise(src.platform, 0.15), math.min(1, plan.rampW / 4))
					stats.platform += emitBarrier(model, strip, wl.pts, wl.lifts, false, wl.mirror, flushJoins(wl.joins), 0.15)
				end
			end
		end
		if src.shoulder then
			for _, sl in plan.shoulderLines do
				local lifts = table.create(#sl.lifts)
				for k, l in sl.lifts do
					lifts[k] = l + LEVEL_STEP
				end
				local pts = table.clone(sl.pts)
				shortOfFree(pts, 2 * LEVEL_STEP)
				stats.shoulder += emitPolyline(model, src.shoulder, pts, false, sl.width, lifts, SHOULDER_TOP, "Shoulder")
			end
		end
		stats.total = stats.surface + stats.corner + stats.marking + stats.barrier + stats.shoulder + stats.sidewalk + stats.platform
		return model, stats
	end)
end

--------------------------------------------------------------------------------
-- Intersections
--------------------------------------------------------------------------------

-- Two Generated roads (part markings, Auto Intersections on in both) meet where their centerlines cross within Join
-- Distance of each other in height, or where one ends within Join Distance of the other. The road ending there (or,
-- where they cross, the narrower one; ties by id) is the minor road: it stops at the major's edge with its last
-- cross-section laid along that edge and on its surface, so the two meet edge to edge and flush. The major road
-- opens its edge (line, barrier, sidewalk, emergency lane) over the mouth and its lines over the junction; corners
-- round off with curb returns that sidewalks follow, and approaches get stop lines and crosswalks.

-- Which ways traffic coming in by each of roundabout J's entries (aps: every road's that meets it) can go on round it:
-- ap.ringWays = { left, straight, right }, each true where an entry it may leave by (a two-way road's, or a one-way
-- road's heading away) lies that way - by how far that road turns from the way this one comes in (straight on within 45
-- degrees either side), told which way round by how far round the ring it lies (its traffic going round
-- counterclockwise, the first exits to the right). Its own road's way back (a U-turn) isn't one.
function Ring.exits(J: any, aps: { any })
	local total = J.hp.total
	for _, ap in aps do
		local ways = { left = false, straight = false, right = false }
		local d = flatUnit(ap.dIn)
		local r = d:Cross(Vector3.yAxis)
		for _, o in aps do
			if o ~= ap and (o.minor.rec.settings.TwoWay ~= false or o.dirIn < 0) then
				local out = -flatUnit(o.dIn)
				local turn = math.deg(math.atan2(out:Dot(r), out:Dot(d)))
				local expect = 180 - ((o.sJ - ap.sJ) % total) / total * 360
				if turn - expect > 180 then
					turn -= 360
				elseif expect - turn > 180 then
					turn += 360
				end
				if turn > 45 then
					ways.right = true
				elseif turn < -45 then
					ways.left = true
				else
					ways.straight = true
				end
			end
		end
		ap.ringWays = ways
	end
end

-- Where roads a and b (contexts) meet: { minor, major, kind = "X" (crossing) or "T" (the minor ends there), s =
-- distance along the minor of the crossing or its end, dirIn = for a T, 1 if the minor's finish meets the major,
-- -1 its start }.
local function roadJunctions(a: any, b: any): { any }
	local out: { any } = {}
	if not (a.join and b.join) or a.rec.id == b.rec.id or (a.roundabout and b.roundabout) then
		return out
	end
	local reach: number = math.max(a.reach, b.reach)
	-- (a roundabout's ring is the major road wherever a road meets it, that road coming in from its outside)
	local ring: any = if a.roundabout then a elseif b.roundabout then b else nil
	local function box(c: any): (number, number, number, number)
		local pad = c.W / 2 + reach
		local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
		for _, p in c.pd.path do
			x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
		end
		return x0 - pad, z0 - pad, x1 + pad, z1 + pad
	end
	local ax0, az0, ax1, az1 = box(a)
	local bx0, bz0, bx1, bz1 = box(b)
	if ax1 < bx0 or bx1 < ax0 or az1 < bz0 or bz1 < az0 then
		return out
	end
	local function wider(x: any, y: any): boolean
		if math.abs(x.W - y.W) > 1e-6 then
			return x.W > y.W
		end
		return x.rec.id < y.rec.id
	end
	-- which end of road c lies within lim of distance s along it: 1 its finish, -1 its start
	local function endNear(c: any, s: number, lim: number): number?
		if c.hp.closed then
			return nil
		elseif s <= lim then
			return -1
		elseif c.hp.total - s <= lim then
			return 1
		end
		return nil
	end
	-- centerline crossings (sA, sB, sine of the angle between them); one at a waypoint is found on the pieces each side of
	-- it, and on a loop its first waypoint lies at both 0 and its length
	local function same(c: any, s1: number, s2: number): boolean
		local d = math.abs(s1 - s2)
		return (if c.hp.closed then math.min(d, math.abs(c.hp.total - d)) else d) < 1
	end
	local crossings: { any } = {}
	for i, sa in a.pd.segs do
		for j, sb in b.pd.segs do
			local p, r = sa.a, sa.b - sa.a
			local q, w = sb.a, sb.b - sb.a
			local den = r.X * w.Z - r.Z * w.X
			if math.abs(den) > 1e-9 then
				local t = ((q.X - p.X) * w.Z - (q.Z - p.Z) * w.X) / den
				local u = ((q.X - p.X) * r.Z - (q.Z - p.Z) * r.X) / den
				if t >= 0 and t <= 1 and u >= 0 and u <= 1 and math.abs(p.Y + r.Y * t - (q.Y + w.Y * u)) <= reach then
					local sA, sB = a.hp.cum[i] + sa.len * t, b.hp.cum[j] + sb.len * u
					local seen = false
					for _, c in crossings do
						seen = seen or (same(a, c[1], sA) and same(b, c[2], sB))
					end
					if not seen then
						table.insert(crossings, { sA, sB, math.abs(flatUnit(r):Cross(flatUnit(w)).Y) })
					end
				end
			end
		end
	end
	local taken = {}
	for _, c in crossings do
		local sinA = math.max(c[3], 0.3)
		local endA = endNear(a, c[1], b.W / 2 / sinA + reach)
		local endB = endNear(b, c[2], a.W / 2 / sinA + reach)
		if endA and endB then
			-- both end there: a corner, not an intersection
			continue
		elseif endA or endB then
			local m, J = if endA then a else b, if endA then b else a
			local e: number = endA or endB :: number
			taken[m.rec.id .. e] = true
			if m ~= ring then
				table.insert(out, { minor = m, major = J, kind = "T", s = if endA then c[1] else c[2], dirIn = e })
			end
		elseif ring then
			-- a road crossing the ring: it comes in there (an entry, a T), the way it runs in to the center
			local m = if ring == a then b else a
			local s = if m == a then c[1] else c[2]
			local p, sg = roadPoint(m, s)
			local inward = Vector3.new(ring.roundabout.center.X - p.X, 0, ring.roundabout.center.Z - p.Z)
			table.insert(out, { minor = m, major = ring, kind = "T", s = s, dirIn = if flatUnit(sg.d):Dot(inward) >= 0 then 1 else -1 })
		else
			local J, m = if wider(a, b) then a else b, if wider(a, b) then b else a
			table.insert(out, { minor = m, major = J, kind = "X", s = if m == a then c[1] else c[2] })
		end
	end
	-- a road ending just short of the other, or on it short of its centerline
	for _, pair in { { a, b }, { b, a } } do
		local x, y = pair[1], pair[2]
		if not x.hp.closed and x ~= ring then
			for _, e in { -1, 1 } do
				if not taken[x.rec.id .. e] then
					local path, segs = x.pd.path, x.pd.segs
					local p = if e > 0 then path[#path] else path[1]
					local outward = flatUnit((if e > 0 then segs[#segs] else segs[1]).d) * e
					local pr = y.hp.project(p)
					local toward = Vector3.new(pr.foot.X - p.X, 0, pr.foot.Z - p.Z)
					local heading = math.abs(pr.lateral) <= y.W / 2 or outward:Dot(toward.Unit) > 0.3
					local roomy = y.hp.closed or (pr.s > x.W and y.hp.total - pr.s > x.W)
					local level = math.abs(p.Y - (y.hp.point(pr.s)).Y) <= reach
					if pr.dist <= y.W / 2 + reach and heading and roomy and level then
						table.insert(out, { minor = x, major = y, kind = "T", s = if e > 0 then x.hp.total else 0, dirIn = e })
					end
				end
			end
		end
	end
	return out
end

-- The ways junction j's minor road comes in: an X has two (going forward along the minor, dirIn = 1, and back), a T
-- one. Each { j, minor, major, dirIn, side (of the major it comes in on), cut (distance along the minor where its
-- centerline meets that edge), e (where it ends, at the major's surface), along (the plan direction its end lies
-- along), dIn (the minor's plan direction going in), sinA, sJ (distance along the major), corners (see corners below),
-- mouth (plan triangles filling from its end to the major's edge) }; shallow ones left out.
-- Where the major road curves, its edge isn't straight across the mouth: the minor's end lies along the chord between
-- where its edges meet the major's, moved out until it clears that edge, and `mouth` fills the rest up to the edge; the
-- curb returns meet the edge where it actually runs, and each corner's pavement follows it out to there.
local function junctionApproaches(j: any): { any }
	local m, J = j.minor, j.major
	local cross2, lineMeet, triangulate = Plan2.cross, Plan2.meet, Plan2.triangulate
	local ahead = J.W / 2 / MIN_JOIN_SIN + J.reach + 2
	-- Whether road ctx bends by more than `limit` (radians) at one of its points between s0 and s1 (either way round, and
	-- on round a loop).
	local function sharpBetween(ctx: any, s0: number, s1: number, limit: number): boolean
		local lo, hi = math.min(s0, s1), math.max(s0, s1)
		local total, cum = ctx.hp.total, ctx.hp.cum
		for v, phi in ctx.pd.turn do
			if math.abs(phi) > limit then
				local s = cum[v]
				if s then
					for _, k in (if ctx.hp.closed then { -1, 0, 1 } else { 0 }) do
						if s + k * total > lo and s + k * total < hi then
							return true
						end
					end
				end
			end
		end
		return false
	end
	local function lateral(s: number): number
		return J.hp.project((roadPoint(m, s))).lateral
	end
	local function flat(v: any): any
		return Vector3.new(v.X, 0, v.Z)
	end
	local function edgeNear(side: number, s: number, reach: number): { any }?
		return Plan2.edge(J, side, s - reach, s + reach)
	end
	-- where line o + dir t meets polyline edge nearest o ({ p, s }), or nil
	local function crossEdge(edge: { any }, o: any, dir: any): any
		local best, bestT = nil, math.huge
		for i = 1, #edge - 1 do
			local a, ab = edge[i].p, edge[i + 1].p - edge[i].p
			local den = cross2(dir, ab)
			if math.abs(den) > 1e-9 then
				local t = cross2(a - o, ab) / den
				local u = cross2(a - o, dir) / den
				if u >= -1e-6 and u <= 1 + 1e-6 and math.abs(t) < math.abs(bestT) then
					bestT = t
					best = { p = o + dir * t, s = edge[i].s + (edge[i + 1].s - edge[i].s) * math.clamp(u, 0, 1) }
				end
			end
		end
		return best
	end
	-- the point of polyline edge nearest q ({ p, s, d = its direction there })
	local function nearEdge(edge: { any }, q: any): any
		local best = nil
		for i = 1, #edge - 1 do
			local a, ab = edge[i].p, edge[i + 1].p - edge[i].p
			local len2 = ab:Dot(ab)
			if len2 > 1e-9 then
				local u = math.clamp((q - a):Dot(ab) / len2, 0, 1)
				local f = a + ab * u
				local dist = (q - f).Magnitude
				if not best or dist < best.dist then
					best = { p = f, d = ab.Unit, s = edge[i].s + (edge[i + 1].s - edge[i].s) * u, dist = dist }
				end
			end
		end
		return best
	end
	-- The curb return from tM = x + dirM t to tJ = x + dirJ t round corner x (beta: the angle between dirM and dirJ):
	-- its centre and plan points round it, `segments` pieces.
	local function roundOff(x: any, dirM: any, dirJ: any, t: number, beta: number, segments: number): (any, { any })
		local rho = t * math.tan(beta / 2)
		local o = x + (dirM + dirJ).Unit * (rho / math.sin(beta / 2))
		local tM, tJ = x + dirM * t, x + dirJ * t
		local a0 = math.atan2(tM.Z - o.Z, tM.X - o.X)
		local a1 = math.atan2(tJ.Z - o.Z, tJ.X - o.X)
		-- the short way round (the curb return bulges toward the corner)
		local sweep = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
		local arc = {}
		for k = 0, segments do
			local ang = a0 + sweep * k / segments
			table.insert(arc, Vector3.new(o.X + math.cos(ang) * rho, 0, o.Z + math.sin(ang) * rho))
		end
		return o, arc
	end
	-- The corners where the minor road's edges meet the major's at approach ap: { c (plan point where the minor's edge
	-- reaches the line its end lies along), meet (where it reaches the major's edge), mSide (1: right of the minor going
	-- in), dirM / dirJ (along each road's edge, away from the junction), t (the curb return's tangent length: tM, tJ =
	-- where it leaves each edge), o (its centre), arc (plan points round it from tM to tJ), fill (plan triangles of the
	-- pavement inside it) }, the minor's Corner Radius and Corner Segments shaping them. ap.bay (optional) = { [mSide] =
	-- studs } that side of the minor widens by into an added turn bay. Round a curving major road (ap.edge) the return
	-- meets its edge where that runs, the corner it rounds off moved to where the line the edge runs along there meets the
	-- minor's. ap.jBay (optional) = { [sgn] = studs } the major's edge stands further out by on that side of the corner
	-- (sgn: 1 its far side along the major, -1 its near), where the major widens into an added turn bay (see majorBays): the
	-- curb return meets that edge where the minor's edge does (corner.x, corner.back studs back along it from c), the bay
	-- reaching right up to the minor's edge (its end runs along it, see buildJoined) and the pavement inside the return
	-- just that beyond the widened edge. ap.radius (optional) = { [sgn] = studs } a smaller curb return that side (see
	-- relay); sgn: 1 the corner further along the major, -1 the one nearer its start.
	local function approachCorners(ap: any): { any }
		local right = Vector3.new(-ap.dIn.Z, 0, ap.dIn.X)
		local corners: { any } = {}
		for _, sgn in { 1, -1 } do
			local mSide = if ap.along:Dot(right) * sgn > 0 then 1 else -1
			local half = (m.W / 2 + (if ap.bay then ap.bay[mSide] or 0 else 0)) / ap.sinA
			local c = flat(ap.e) + ap.along * (sgn * half)
			local dirM = -ap.dIn
			local radius = (ap.radius and ap.radius[sgn]) or TemplateRoad.cornerRadius(m, J, mSide * ap.dirIn, ap.side)
			-- (a slip lane round this corner: a curb return wide enough for a lane round an island, see Plan2.slipIsland;
			-- the junction's marks laid out as round the corner it would have without one, plain)
			local slip = if m.layout and ((ap.slipM and mSide == 1) or ap.slipJ == sgn)
				then (if ap.slipM and mSide == 1 then "minor" else "major")
				else nil
			local plain = math.min(radius, TemplateRoad.cornerRadius(m, J, mSide * ap.dirIn, ap.side))
			if slip and not (ap.radius and ap.radius[sgn]) then
				-- (its Slip Lane Radius where set, else twice the corner's and at least 4.5 lanes wide)
				local want = if slip == "minor" then ap.slipRadiusM else ap.slipRadiusJ
				radius = if want and want > 0.05 then math.max(want, radius) else math.max(2 * radius, 4.5 * m.layout.laneW)
			end
			local x, dirJ, t, beta = c, ap.along * sgn, 0, 0
			local back = 0
			local wJ = if ap.jBay then ap.jBay[sgn] or 0 else 0
			-- (that edge, widened: round a curving major, where it runs)
			local wEdge: { any }?, xBay: any = nil, nil
			if wJ > 0.05 then
				local lean = math.abs(Vector3.new(-ap.along.Z, 0, ap.along.X):Dot(dirM))
				if lean > 0.05 then
					back = wJ / lean
					x = c + dirM * back
				end
				if ap.edge and #ap.edge >= 2 then
					wEdge = Plan2.edge({ hp = J.hp, pd = J.pd, W = J.W + 2 * wJ }, ap.side, ap.edge[1].s, ap.edge[#ap.edge].s)
					local hit = if wEdge then crossEdge(wEdge, c, dirM) else nil
					local on = if hit then nearEdge(wEdge :: any, hit.p) else nil
					if hit and on and (hit.p - c):Dot(dirM) > 0 then
						x, back, xBay = hit.p, (hit.p - c):Dot(dirM), hit.p
						dirJ = if on.d:Dot(dirJ) < 0 then -on.d else on.d
					else
						wEdge = nil
					end
				end
			end
			for pass = 1, 4 do
				beta = math.acos(math.clamp(dirM:Dot(dirJ), -1, 1))
				t = if beta > 1e-3 and beta < math.pi - 1e-3 then math.min(radius / math.tan(beta / 2), CURB_CAP * radius) else 0
				local along = wEdge or (if back == 0 then ap.edge else nil)
				local near = if along and pass < 4 and t > 0.05 then nearEdge(along, x + dirJ * t) else nil
				if not near then
					break
				end
				local way = if near.d:Dot(dirJ) < 0 then -near.d else near.d
				local hit = lineMeet(c, dirM, near.p, way)
				if not hit or (hit - c).Magnitude > half + radius + back or (wEdge and (hit - c):Dot(dirM) <= 0) then
					break
				end
				x, dirJ = hit, way
				if wEdge then
					back = (x - c):Dot(dirM)
				end
			end
			local corner: any = {
				c = c, x = x, mSide = mSide, sgn = sgn, dirM = dirM, dirJ = dirJ, t = t, tM = x + dirM * t, tJ = x + dirJ * t,
				back = back, meet = if ap.edge then crossEdge(ap.edge, c, ap.dIn) else nil, xBay = xBay, radius = radius,
				slip = slip,
			}
			if slip then
				-- (where a plain curb return would leave each edge: the marks are laid out from there, see buildJoined)
				local tPlain = if beta > 1e-3 and beta < math.pi - 1e-3 then math.min(plain / math.tan(beta / 2), CURB_CAP * plain) else 0
				corner.markM, corner.markJ = x + dirM * math.min(tPlain, t), x + dirJ * math.min(tPlain, t)
				-- (right turn lanes added on the turning road's way in, outermost by its widened edge: they go on round the
				-- island as the slip lane, see Plan2.slipShape; or its own outermost lanes turning, Existing Lanes, from in
				-- past anything between them and its edge, an emergency lane say)
				local lanes: any = if slip == "minor" then ap.bayLanes elseif ap.jBayLanes then ap.jBayLanes[sgn] else nil
				local wide = if slip == "minor" then (if ap.bay then ap.bay[mSide] or 0 else 0) else wJ
				local turner = if slip == "minor" then m else J
				local own = if slip == "minor" then ap.slipLanesM else ap.slipLanesJ
				corner.turnW = if lanes and wide > 0.05 and turner.layout then (lanes.right or 0) * turner.layout.laneW else 0
				if corner.turnW <= 0.05 and own and own > 0 and turner.layout then
					local tSide = if slip == "minor" then mSide * ap.dirIn else ap.side
					corner.turnW = own * turner.layout.laneW + turner.W / 2 - edgeLineAt(turner.layout, tSide)
				end
			end
			if t > 0.05 then
				-- (a slip lane's wide one in more pieces, about one every 8 studs of curb)
				local segments = if slip then math.max(m.corner.segments, math.ceil(radius * (math.pi - beta) / 8)) else m.corner.segments
				local o, arc = roundOff(x, dirM, dirJ, t, beta, segments)
				-- (ending right on the major's edge, or the widened one: where that bends right by the return, the fit to it
				-- can settle a little off it)
				local onEdge = if wEdge then nearEdge(wEdge, corner.tJ) elseif ap.edge and back == 0 then nearEdge(ap.edge, corner.tJ) else nil
				if onEdge and onEdge.dist < math.clamp(0.15 * t, 0.25, 1) then
					corner.tJ = onEdge.p
					arc[#arc] = onEdge.p
				end
				corner.o, corner.arc = o, arc
				-- its pavement: from where the minor's edge meets the major's, along that out to the curb return, round it and
				-- back along the minor's edge (by c, where its end starts)
				local poly = {}
				local meet = corner.meet
				if back > 0 then
					-- (from where the minor's edge meets the widened one, along that to where the return leaves it)
					table.insert(poly, xBay or x)
					local from = if wEdge and onEdge then nearEdge(wEdge, xBay or x) else nil
					if from then
						local between = {}
						for _, q in (wEdge :: any) do
							if (q.s - from.s) * (q.s - onEdge.s) < 0 then
								table.insert(between, q)
							end
						end
						table.sort(between, function(u: any, v: any): boolean
							return math.abs(u.s - from.s) < math.abs(v.s - from.s)
						end)
						for _, q in between do
							table.insert(poly, q.p)
						end
					end
				elseif meet and onEdge then
					table.insert(poly, meet.p)
					local between = {}
					for _, q in ap.edge do
						if (q.s - meet.s) * (q.s - onEdge.s) < 0 then
							table.insert(between, q)
						end
					end
					table.sort(between, function(u: any, v: any): boolean
						return math.abs(u.s - meet.s) < math.abs(v.s - meet.s)
					end)
					for _, q in between do
						table.insert(poly, q.p)
					end
				end
				for k = #arc, 1, -1 do
					table.insert(poly, arc[k])
				end
				-- (by c only where that's short of where the return leaves the minor's edge: c further out, at an end moved
				-- out clear of a curving edge, the mouth fills to it, see mouthOf, and going on out to c and back would fold)
				if back == 0 and (c - x):Dot(dirM) < t - 1e-3 then
					table.insert(poly, c)
				end
				corner.fill = triangulate(poly)
			end
			table.insert(corners, corner)
		end
		return corners
	end
	-- Approach a's curb returns no bigger than fit where either road ends close by: each leaving the minor's edge short of
	-- that road's end behind the junction, and the major's edge short of that road's own ends (a.radius, see
	-- approachCorners; a stub of the minor shorter than the straight run its end would want is laid straight, see
	-- stretchPath).
	local function fitCorners(a: any)
		local mm, JJ = a.minor, a.major
		local mEnd = if mm.hp.closed then nil else roadPoint(mm, if a.dirIn > 0 then 0 else mm.hp.total)
		local segsJ = JJ.pd.segs
		local first, last = segsJ[1], segsJ[#segsJ]
		-- (a stretch standing in for a road where it meets itself runs on past its ends: see roadJoins)
		local openJ = not JJ.hp.closed and JJ.off == nil
		for _ = 1, 3 do
			local shrunk = false
			for _, c in a.corners do
				if c.t > 0.05 and not c.between then
					local over = 0
					if mEnd then
						over = math.max(over, (flat(mEnd) - flat(c.tM)):Dot(a.dIn) + 0.25)
					end
					if openJ then
						local q = flat(c.tJ)
						over = math.max(over, (flat(first.a) - q):Dot(flatUnit(first.d)) + 0.25,
							(q - flat(last.b)):Dot(flatUnit(last.d)) + 0.25)
					end
					if over > 1e-3 then
						local radius = (a.radius and a.radius[c.sgn]) or c.radius or mm.corner.radius
						a.radius = a.radius or {}
						a.radius[c.sgn] = radius * math.clamp((c.t - over) / c.t, 0.02, 1)
						shrunk = true
					end
				end
			end
			if not shrunk then
				return
			end
			a.corners = approachCorners(a)
		end
	end
	-- Between approach ap's end and the major's edge, where that curves away from it: each piece of the edge with the end
	-- beside it (along dIn). Where its end stops short of the edge at a road stopping beside it (corner.between, see
	-- relay): everything from its end to the edge, as far along it as the foot of their meeting point. Plan triangles.
	local function mouthOf(ap: any): { any }
		local out: { any } = {}
		local c1, c2 = ap.corners[1], ap.corners[2]
		if not (c1.between or c2.between) then
			if ap.edge and c1.meet and c2.meet then
				local function onEnd(q: any): any
					return lineMeet(q, ap.dIn, flat(ap.e), ap.along) or q
				end
				local chain = { c1.meet }
				for _, q in ap.edge do
					if (q.s - c1.meet.s) * (q.s - c2.meet.s) < 0 then
						table.insert(chain, q)
					end
				end
				table.insert(chain, c2.meet)
				table.sort(chain, function(u: any, v: any): boolean
					return u.s < v.s
				end)
				for i = 1, #chain - 1 do
					local a, b = chain[i].p, chain[i + 1].p
					for _, tri in triangulate({ a, b, onEnd(b), onEnd(a) }) do
						table.insert(out, tri)
					end
				end
			end
			return out
		end
		-- (c2 nearer the major's start, c1 further along: from the edge below each, along the edge, then back along the end)
		local function foot(c: any): any
			return if c.between then c.between.Q elseif c.meet then c.meet.p else c.c
		end
		local fLo, fHi = foot(c2), foot(c1)
		local poly = { fLo }
		local nLo, nHi = if ap.edge then nearEdge(ap.edge, fLo) else nil, if ap.edge then nearEdge(ap.edge, fHi) else nil
		if nLo and nHi then
			local between = {}
			for _, q in ap.edge do
				if (q.s - nLo.s) * (q.s - nHi.s) < 0 then
					table.insert(between, q)
				end
			end
			table.sort(between, function(u: any, v: any): boolean
				return math.abs(u.s - nLo.s) < math.abs(v.s - nLo.s)
			end)
			for _, q in between do
				table.insert(poly, q.p)
			end
		end
		table.insert(poly, fHi)
		table.insert(poly, c1.c)
		table.insert(poly, c2.c)
		return triangulate(poly)
	end
	-- Lays approach ap out again where other roads stop at the major beside it (see roadJoins): plan[sgn] (the corner
	-- that side, see approachCorners) = { radius }: a smaller curb return there, so it meets the other road's halfway along
	-- the major's edge; or { M, out, Q, radius, segments, own, other, walk }: its edge meets the other road's at M, short
	-- of the major's edge (the two would reach into one another), that one running out from it along `out`. Its end then
	-- runs from its other corner to M, a curb return of `radius` (in `segments` pieces) rounds the corner between the two
	-- (laid by this one where `own`; other = that road, walk = whether it has a sidewalk on that side: corner.between), and
	-- its mouth fills from the major's edge (Q, the foot of M on it, parts it from the other's) up to its end.
	local function relay(ap: any, plan: any)
		-- (no bigger than already made to fit, see fitCorners)
		ap.radius = ap.radius or {}
		for sgn, pl in plan do
			ap.radius[sgn] = math.min(ap.radius[sgn] or math.huge, pl.radius)
		end
		local at, meets = {}, false
		for _, c in ap.corners do
			at[c.sgn] = c.c
		end
		for sgn, pl in plan do
			if pl.M then
				at[sgn], meets = pl.M, true
			end
		end
		if meets and at[1] and at[-1] then
			local u = flatUnit(at[1] - at[-1])
			local old = flat(ap.e)
			local e2 = if u.Magnitude > 0.5 then lineMeet(old, ap.dIn, at[-1], u) else nil
			if e2 then
				ap.e = Vector3.new(e2.X, surfaceHeight(J, e2), e2.Z)
				ap.along, ap.sinA = u, math.abs(ap.dIn:Cross(u).Y)
				-- (where its centerline now meets its end, along it)
				ap.cut += ap.dirIn * (e2 - old):Dot(ap.dIn)
			end
		end
		ap.corners = approachCorners(ap)
		fitCorners(ap)
		for k, c in ap.corners do
			local pl = plan[c.sgn]
			if pl and pl.M then
				local x, dirM, dirJ = pl.M, -ap.dIn, pl.out
				local beta = math.acos(math.clamp(dirM:Dot(dirJ), -1, 1))
				local t = if beta > 1e-3 and beta < math.pi - 1e-3
					then math.min(pl.radius / math.tan(beta / 2), CURB_CAP * pl.radius)
					else 0
				local corner: any = {
					c = x, x = x, mSide = c.mSide, sgn = c.sgn, dirM = dirM, dirJ = dirJ, t = t, tM = x + dirM * t, tJ = x + dirJ * t,
					back = 0, between = pl,
				}
				if t > 0.05 then
					local o, arc = roundOff(x, dirM, dirJ, t, beta, pl.segments)
					corner.o, corner.arc = o, arc
					local poly = { x }
					for i = #arc, 1, -1 do
						table.insert(poly, arc[i])
					end
					corner.fill = triangulate(poly)
				end
				ap.corners[k] = corner
			end
		end
		-- the straight run it needs: back past the curb return reaching furthest back along it, and the junction's marks
		-- past that (see layOut in junctionApproaches; and its bays)
		local reachM = 0
		for _, c in ap.corners do
			reachM = math.max(reachM, (flat(c.tM) - flat(ap.e)):Dot(-ap.dIn))
		end
		local room = math.max(4, reachM + 2)
		ap.least = room - 1
		local set: any = m.rec.settings
		local cot = math.sqrt(math.max(1 / (ap.sinA * ap.sinA) - 1, 0))
		local cwW = tonumber(set.CrosswalkWidth) or DEFAULTS.CrosswalkWidth
		local stopW = (tonumber(set.StopLineGap) or DEFAULTS.StopLineGap) + (tonumber(set.StopLineWidth) or DEFAULTS.StopLineWidth)
		if ap.bay then
			room = math.max(room, (m.W / 2 + math.max(ap.bay[1], ap.bay[-1])) * cot + cwW + stopW + 3
				+ (if ap.bayFollow then 0 else ap.bayLength + ap.taper))
		elseif not J.roundabout then
			local mode = set.Crosswalks or DEFAULTS.Crosswalks
			local walks = mode == "Always" or (mode ~= "Never"
				and (m.sidewalk[1] or m.sidewalk[-1] or J.sidewalk[1] or J.sidewalk[-1]) == true)
			local marks = (if walks then cwW else 0) + (if (set.StopLines or DEFAULTS.StopLines) ~= "None" then stopW else 0) + 1
			room = math.max(room, math.max(m.W / 2 * cot, if walks then reachM else 0) + marks + 2)
		end
		ap.room = room
		ap.mouth = mouthOf(ap)
	end
	-- Turn lanes added on the major road's approaches (see roadJoins): it widens into bays before the junction as the
	-- minor does (right turns on the right of the way in, left turns in the middle: two-way, the lanes going on moving out
	-- past them, the median and the lanes coming the other way staying put; see junctionApproaches), over their length
	-- back from the junction's marks and a taper before that, its corners' curb returns meeting the widened edge (see
	-- approachCorners); turns only toward a side the minor road meets it on (where there's a road to turn into: aps, its
	-- approaches laid out without them), and where it runs level, without bending sharply, from the middle of the
	-- junction back that far (round its bends, see buildGenerated; shortened to fit, as the minor's are). Returns them
	-- ({ [dir] = { w = { [side] = studs }, length, ratio, lanes = { left, right, keep } } }, dir the way along the major
	-- traffic arrives moving, side the major's own; keep: the median stays put, else the lanes coming the other way move
	-- out for the left turns, where no road leaves on the side traffic arrives on for the widened edge to end at) and notes
	-- on each way ({ noRoad (turns toward a side left out), run, wanted, least (studs it runs level past the junction, would
	-- take, takes at the least), short (shortened) }).
	local function majorBays(aps: { any }): (any, any)
		local bays, notes = {}, {}
		local turns = j.turn and j.turn[J.rec.id]
		if not turns or #aps == 0 then
			return bays, notes
		end
		local sides, lo, hi = {}, math.huge, -math.huge
		for _, ap in aps do
			sides[ap.side] = true
			for _, c in ap.corners do
				local s = J.hp.project(c.tJ).s
				if J.hp.closed then
					s = ap.sJ + ((s - ap.sJ + J.hp.total / 2) % J.hp.total - J.hp.total / 2)
				end
				lo, hi = math.min(lo, s), math.max(hi, s)
			end
		end
		if lo > hi then
			return bays, notes
		end
		local mid = (lo + hi) / 2
		local p0 = roadPoint(J, mid)
		local h0 = surfaceHeight(J, p0)
		local set: any = J.rec.settings
		local sharpest = math.rad(math.min(45, tonumber(set.MiterLimit) or DEFAULTS.MiterLimit))
		local function num(key: string): number
			return tonumber(set[key]) or DEFAULTS[key]
		end
		-- (the marks across its legs as buildJoined lays them: a crosswalk where it or a road stopping at it has a sidewalk,
		-- or as its Crosswalks have it; stop lines only with All Approaches)
		local mode = set.Crosswalks or DEFAULTS.Crosswalks
		local walks = mode == "Always" or (mode ~= "Never" and (J.sidewalk[1] or J.sidewalk[-1]) == true)
		for _, ap in aps do
			walks = walks or (mode ~= "Never" and (ap.minor.sidewalk[1] or ap.minor.sidewalk[-1]) == true)
		end
		local stops = (set.StopLines or DEFAULTS.StopLines) == "All Approaches"
		local zone = (if walks then num("CrosswalkWidth") else 0) + (if stops then num("StopLineGap") + num("StopLineWidth") else 0) + 1
		for _, dir in { 1, -1 } do
			local turn = turns[dir]
			if turn and turn.added and not (set.TwoWay == false and dir < 0) then
				-- (left turns only where a road leaves on the left to turn into, right turns where one leaves on the right)
				local left = if sides[-dir] then turn.left else 0
				local right = if sides[dir] then turn.right else 0
				local noRoad = (left < turn.left or right < turn.right) or nil
				local laneW = J.layout.laneW
				-- the bays laid out `keep` (see above): them, where there's room, and the note
				local function try(keep: boolean): (any?, any)
					local note: any = { noRoad = noRoad }
					local w = if keep
						then { [dir] = (left + right) * laneW, [-dir] = 0 }
						else { [dir] = right * laneW, [-dir] = left * laneW }
					local lanes = { left = left, right = right, keep = keep, bike = turn.bike, slip = turn.slip }
					local most = math.max(w[1], w[-1])
					if most <= 0.05 then
						return nil, note
					end
					local ratio = math.max(num("MergeTaper"), 2)
					local length = turn.length
					-- (from the middle of the junction past its corners on the way in (further back on a widened side, by
					-- about as much as it widens), then the marks, the bays and their taper)
					local into = if dir > 0 then mid - lo else hi - mid
					local wanted = zone + length + ratio * most + most + 2
					local limit = if J.hp.closed then into + wanted elseif dir > 0 then mid - 0.5 else J.hp.total - 0.5 - mid
					local d = 0
					while d < math.min(into + wanted, limit) - 1e-6 do
						local nxt = math.min(d + 2, into + wanted, limit)
						local q = roadPoint(J, mid - dir * nxt)
						if math.abs(surfaceHeight(J, q) - h0) > 1e-4 or sharpBetween(J, mid - dir * d, mid - dir * nxt, sharpest) then
							break
						end
						d = nxt
					end
					local run = d - into
					if run >= wanted - 1e-3 then
						return { w = w, length = length, ratio = ratio, lanes = lanes }, note
					end
					-- shorter, to fit: the taper down to 1 stud along per stud wider, then the length down to 8 studs (or what
					-- was asked for, if less), then the taper steeper, down to half a stud along per stud wider
					local spare = run - (zone + most + 2)
					local floor = math.min(8, length)
					local r2 = math.clamp((spare - length) / most, 1, ratio)
					local l2 = math.min(length, spare - r2 * most)
					if l2 < floor - 1e-6 then
						r2 = math.clamp((spare - floor) / most, 0.5, r2)
						l2 = math.min(length, spare - r2 * most)
					end
					note.run, note.wanted, note.least = math.max(run, 0), wanted, zone + 1.5 * most + floor + 2
					-- (as far as the road goes, rather than up to a sharp bend or a climb)
					note.toEnd = not J.hp.closed and d >= limit - 1
					if l2 >= floor - 1e-6 then
						note.short = true
						return { w = w, length = l2, ratio = r2, lanes = lanes }, note
					end
					return nil, note
				end
				-- (two-way, the left turns beside its middle and the lanes going on moving out past them, as the minor's do:
				-- it widens on the side traffic arrives on alone, the median staying put; but with no road leaving there for
				-- its widened edge to end at, or no room for that much on the one side, the lanes coming the other way move
				-- out for them instead)
				local keep = set.TwoWay ~= false and sides[dir] == true
				local bay, note = try(keep)
				if not bay and keep and left > 0 then
					bay, note = try(false)
				end
				bays[dir], notes[dir] = bay, note
			end
		end
		return bays, notes
	end
	-- The approaches, with the major's bays jBays (see majorBays) each side of the junction, if any.
	local function lay(jBays: any?): { any }
		local out: { any } = {}
		for _, dirIn in (if j.kind == "X" then { 1, -1 } else { j.dirIn }) do
			local back = j.s - dirIn * ahead
			local side = if lateral(back) >= 0 then 1 else -1
			local function past(s: number): number
				return side * lateral(s) - J.W / 2
			end
			-- between a point well back (outside) and the crossing or the end (inside, or carried on until it is)
			local lo, hi = back, if j.kind == "X" or past(j.s) <= 0 then j.s else j.s + dirIn * ahead
			if past(lo) > 0 and past(hi) < 0 then
				for _ = 1, 40 do
					local mid = (lo + hi) / 2
					if past(mid) > 0 then
						lo = mid
					else
						hi = mid
					end
				end
				local cut = (lo + hi) / 2
				local p, sg = roadPoint(m, cut)
				local pr = J.hp.project(p)
				local along = flatUnit(J.pd.segs[pr.seg].d)
				local dIn = flatUnit(sg.d) * dirIn
				local sinA = math.abs(dIn:Cross(along).Y)
				-- (room for it on the major: running on past the minor's mouth both sides, or as far as the minor is wide;
				-- its curb returns made to fit, see fitCorners)
				local mouthHalf = m.W / 2 / math.max(sinA, MIN_JOIN_SIN)
				local function clear(d: number): boolean
					return d > math.min(m.W, mouthHalf + 0.5)
				end
				local roomy = J.hp.closed or (clear(pr.s) and clear(J.hp.total - pr.s))
				if sinA >= MIN_JOIN_SIN and roomy then
					local ap: any = {
						j = j, minor = m, major = J, dirIn = dirIn, side = side, cut = cut,
						e = Vector3.new(p.X, surfaceHeight(J, p), p.Z), along = along, dIn = dIn, sinA = sinA, sJ = pr.s,
					}
					-- (the major's bays on this side: before the junction, toward its corner nearer its start, and after it)
					if jBays then
						local function on(dir: number): number
							local b = jBays[dir]
							return if b then b.w[side] or 0 else 0
						end
						ap.jBay = { [-1] = on(1), [1] = on(-1) }
						-- (and its lanes there: { left, right, keep }, see majorBays)
						ap.jBayLanes = { [-1] = jBays[1] and jBays[1].lanes, [1] = jBays[-1] and jBays[-1].lanes }
					end
					-- turn lanes added on this approach (see roadJoins): the minor widens into a bay each side by them (right
					-- turns on the right of the way in), over their length before its stop line and a taper before that
					local turn = j.turn and j.turn[m.rec.id] and j.turn[m.rec.id][dirIn]
					if turn and turn.added and not (m.rec.settings.TwoWay == false and dirIn < 0) then
						local w = m.layout.laneW
						-- (on a two-way road the left turns lie beside its middle, the lanes going on moving out past them: it
						-- widens on the right of the way in alone, its median and the lanes coming the other way staying put, so
						-- they line up across the junction; a one-way road widens on its left for them)
						local keep = m.rec.settings.TwoWay ~= false
						ap.bay = if keep then { [1] = (turn.right + turn.left) * w, [-1] = 0 } else { [1] = turn.right * w, [-1] = turn.left * w }
						-- (and its bike lane design and slip lane there, for whether a bike lane stays beside the lanes going on,
						-- past the turn lanes: see Plan2.bikePocket)
						ap.bayLanes = { left = turn.left, right = turn.right, keep = keep, bike = turn.bike, slip = turn.slip }
						-- (bayLength: how far they run at full width; bayRatio: their taper, studs along per stud wider)
						ap.bayLength = turn.length
						ap.bayRatio = math.max(tonumber(m.rec.settings.MergeTaper) or DEFAULTS.MergeTaper, 2)
						ap.taper = ap.bayRatio * math.max(ap.bay[1], ap.bay[-1])
						ap.bayArrows = turn.arrows
					end
					-- slip lanes (see Plan2.slipIsland): round the minor's right corner for its own traffic turning right, and
					-- round the corner the major's traffic reaches first where it turns right into the minor (sgn: see
					-- approachCorners); each with its curb return's radius (0: automatic) and, where the road's own lanes
					-- turn (Existing Lanes), how many go on round the island
					if turn and turn.slip and not (m.rec.settings.TwoWay == false and dirIn < 0) then
						ap.slipM, ap.slipRadiusM = true, turn.slipRadius
						ap.slipLanesM = if turn.added then nil else turn.right
					end
					local jTurns = j.turn and j.turn[J.rec.id]
					local jDir = if J.rec.settings.TwoWay == false then 1 else side
					if jTurns and jTurns[jDir] and jTurns[jDir].slip and (J.rec.settings.TwoWay ~= false or side == 1) then
						ap.slipJ, ap.slipRadiusJ = -jDir, jTurns[jDir].slipRadius
						ap.slipLanesJ = if jTurns[jDir].added then nil else jTurns[jDir].right
					end
					local widest = m.W / 2
					-- The line the minor's end lies along: the chord between where its edges (along dIn through p) meet the
					-- major's edge, moved out from the major until all of that edge between them lies on the far side.
					local base = flat(p)
					local function settle()
						local edge = ap.edge
						if not edge then
							return
						end
						local rightIn = Vector3.new(-ap.dIn.Z, 0, ap.dIn.X)
						local meets = {}
						for _, mSide in { 1, -1 } do
							local w = m.W / 2 + (if ap.bay then ap.bay[mSide] or 0 else 0)
							meets[mSide] = crossEdge(edge, base + rightIn * (mSide * w), ap.dIn)
						end
						if not (meets[1] and meets[-1]) then
							return
						end
						local u = flatUnit(meets[1].p - meets[-1].p)
						if u.Magnitude < 0.5 then
							return
						end
						u = if u:Dot(along) < 0 then -u else u
						local toward = Vector3.new(-u.Z, 0, u.X)
						toward = if toward:Dot(ap.dIn) > 0 then -toward else toward
						local s0, s1 = math.min(meets[1].s, meets[-1].s), math.max(meets[1].s, meets[-1].s)
						local h = 0
						for _, q in edge do
							if q.s > s0 and q.s < s1 then
								h = math.max(h, (q.p - meets[-1].p):Dot(toward))
							end
						end
						local e2 = lineMeet(base, ap.dIn, meets[-1].p + toward * h, u)
						if not e2 or (e2 - base).Magnitude > widest then
							return
						end
						ap.e = Vector3.new(e2.X, surfaceHeight(J, e2), e2.Z)
						ap.along, ap.sinA = u, math.abs(ap.dIn:Cross(u).Y)
					end
					-- (laid out again without the bays where they don't fit)
					local function layOut()
						ap.e, ap.along, ap.dIn, ap.sinA = Vector3.new(p.X, surfaceHeight(J, p), p.Z), along, dIn, sinA
						widest = m.W / 2 + (if ap.bay then math.max(ap.bay[1], ap.bay[-1]) else 0)
						ap.edge = edgeNear(side, pr.s, widest / MIN_JOIN_SIN + CURB_CAP * m.corner.radius * 2 + 12)
						settle()
						ap.corners = approachCorners(ap)
						fitCorners(ap)
						-- The minor road runs straight into the junction over its last ap.room (see stretchPath): back past the
						-- corner furthest along it (at a slant, its edge meets the major's a way back), that corner's curb
						-- return and the junction's marks past it. The run lies along the chord from where it leaves the road's
						-- own curve, so the corners are laid out along that (a few times over, as the room they need settles).
						for _ = 1, 3 do
							local t = 0
							for _, c in ap.corners do
								t = math.max(t, c.t + c.back)
							end
							local cot = math.sqrt(math.max(1 / (ap.sinA * ap.sinA) - 1, 0))
							ap.room = math.max(m.W / 2 * cot + t + 2, 4)
							-- (the junction's marks on it too, square across from past its slanted end, and a crosswalk past
							-- both corners' curb returns, see buildJoined, so none lies round a bend in it; with bays, they and
							-- their taper on it past those, bayNeed, or round the road's own bends, ap.bayFollow, the run
							-- straight just past the marks)
							local mset: any = m.rec.settings
							local mode = mset.Crosswalks or DEFAULTS.Crosswalks
							local walks = mode == "Always" or (mode ~= "Never"
								and (m.sidewalk[1] or m.sidewalk[-1] or J.sidewalk[1] or J.sidewalk[-1]) == true)
							local stops = (mset.StopLines or DEFAULTS.StopLines) ~= "None"
							local marks = (if walks then tonumber(mset.CrosswalkWidth) or DEFAULTS.CrosswalkWidth else 0)
								+ (if stops
									then (tonumber(mset.StopLineGap) or DEFAULTS.StopLineGap)
										+ (tonumber(mset.StopLineWidth) or DEFAULTS.StopLineWidth)
									else 0)
								+ 1
							local back = widest * cot
							if walks and not J.roundabout then
								for _, c in ap.corners do
									back = math.max(back, (c.c - flat(ap.e)):Dot(-ap.dIn) + c.back + c.t - 1)
								end
							end
							if not J.roundabout then
								ap.room = math.max(ap.room, back + marks + 2)
							end
							-- (into a roundabout with Entry Arrows: one in each lane its traffic comes in by, see buildJoined)
							local arrowsIn = J.roundabout ~= nil and J.rec.settings.EntryArrows == true and not m.template
								and not (mset.TwoWay == false and dirIn < 0)
							if ap.bay then
								if J.roundabout then
									-- (into a roundabout: its yield line, the bays at full width on past its crosswalk and turn
									-- arrows, see Ring.entryMarks: ap.bayFloor, the length they need for that)
									local em = Ring.entryMarks(m.rec.settings, J.rec.settings, m.layout.laneW, walks,
										ap.bayArrows or arrowsIn, cot)
									marks = em.zone + 1
									ap.bayFloor = em.reach + 1 - em.zone
									ap.bayLength = math.max(ap.bayLength, ap.bayFloor)
								end
								ap.bayNeed = back + marks + ap.bayLength + ap.taper + 2
								ap.room = math.max(ap.room, if ap.bayFollow then back + marks + 2 else ap.bayNeed)
							end
							if J.roundabout then
								-- (into a roundabout: on past its crosswalk, set back from the ring, and its arrows)
								ap.room = math.max(ap.room, widest * cot + (tonumber(J.rec.settings.CrosswalkSetback)
									or DEFAULTS.CrosswalkSetback) + (tonumber(m.rec.settings.CrosswalkWidth) or DEFAULTS.CrosswalkWidth) + 2)
								if arrowsIn then
									local em = Ring.entryMarks(m.rec.settings, J.rec.settings, m.layout.laneW, walks, true, cot)
									ap.room = math.max(ap.room, widest * cot + em.reach + 2)
								end
							end
							local chord = flatUnit(p - (roadPoint(m, cut - dirIn * ap.room)))
							if chord.Magnitude < 0.5 or chord:Dot(ap.dIn) > 1 - 1e-7 then
								break
							end
							ap.dIn, ap.sinA = chord, math.abs(chord:Cross(ap.along).Y)
							settle()
							ap.corners = approachCorners(ap)
							fitCorners(ap)
						end
					end
					-- (how far back from the junction, up to `most`, the road runs level without bending sharply)
					local function followRun(most: number): number
						local sharpest = math.rad(math.min(45, tonumber(m.rec.settings.MiterLimit) or DEFAULTS.MiterLimit))
						local d = 0
						while d < most - 1e-6 do
							local nxt = math.min(d + 2, most)
							local q = roadPoint(m, cut - dirIn * nxt)
							if math.abs(surfaceHeight(m, q) - ap.e.Y) > 1e-4 or sharpBetween(m, cut - dirIn * d, cut - dirIn * nxt, sharpest) then
								break
							end
							d = nxt
						end
						return d
					end
					-- Bays need the run in straight (or, round its bends, the road level and not bending sharply where they
					-- lie) and on the road, and both roads level where they meet (the minor's end piece then stays a box in
					-- their plane, see roadSurface): else the turn lanes are the lanes it has.
					local function bayFits(): boolean
						local reach = if ap.bayFollow then ap.bayNeed else ap.room
						local from = cut - dirIn * reach
						if not m.hp.closed and (from < 0.5 or from > m.hp.total - 0.5) then
							return false
						end
						local h0 = ap.e.Y
						if ap.bayFollow then
							if followRun(reach) < reach - 1e-3 then
								return false
							end
						else
							local p0 = flat((roadPoint(m, from)))
							local way = flatUnit(base - p0)
							local across = Vector3.new(-way.Z, 0, way.X)
							local n = math.max(2, math.ceil(ap.room / 4))
							for k = 0, n do
								local q = roadPoint(m, cut - dirIn * ap.room * k / n)
								if math.abs((flat(q) - p0):Dot(across)) > 0.25 or math.abs(surfaceHeight(m, q) - h0) > 1e-4 then
									return false
								end
							end
						end
						for _, c in ap.corners do
							for _, q in { c.c, c.tM, c.tJ } do
								if math.abs(surfaceHeight(J, q) - h0) > 1e-4 then
									return false
								end
							end
						end
						return true
					end
					layOut()
					-- Shorter, to fit (after bayFits, the bays laid out as they are): see below. Returns whether they're kept.
					local function fit(): boolean
						local most = math.max(ap.bay[1], ap.bay[-1])
						local wanted = ap.bayNeed
						local fixed = ap.room - ap.bayLength - ap.taper
						local rightIn = Vector3.new(-ap.dIn.Z, 0, ap.dIn.X)
						local limit = if m.hp.closed then ap.room elseif dirIn > 0 then cut - 0.5 else m.hp.total - 0.5 - cut
						local run = 0
						while run < math.min(ap.room, limit) do
							local d = math.min(run + 2, limit)
							local q = roadPoint(m, cut - dirIn * d)
							if math.abs((flat(q) - base):Dot(rightIn)) > 0.25 or math.abs(surfaceHeight(m, q) - ap.e.Y) > 1e-4 then
								break
							end
							run = d
						end
						-- Where it bends before running that far straight: round its bends (see buildGenerated), straight in
						-- just past the junction's marks, the bays back along the road itself where that's level and doesn't
						-- bend sharply.
						local round = followRun(math.min(wanted, limit))
						if round > run + 1 then
							ap.bayFollow = true
							layOut()
							fixed, run = ap.bayNeed - ap.bayLength - ap.taper, round
						end
						-- Shorter, to fit: the taper down to 1 stud along per stud wider, then the length down to 8 studs (or
						-- what was asked for, if less; into a roundabout, ap.bayFloor), then the taper steeper, down to half a
						-- stud along per stud wider; else (ap.bayNote says why) its own lanes turn.
						if run < ap.bayNeed - 1e-3 or not bayFits() then
							-- (a hair short of all the run there is, so the taper doesn't start a float's width past its end)
							local spare = run - fixed - 0.05
							local least = math.max(math.min(8, ap.bayLength), ap.bayFloor or 0)
							local ratio = math.clamp((spare - ap.bayLength) / most, 1, ap.bayRatio)
							local length = math.min(ap.bayLength, spare - ratio * most)
							if length < least - 1e-6 then
								ratio = math.clamp((spare - least) / most, 0.5, ratio)
								length = math.min(ap.bayLength, spare - ratio * most)
							end
							local fits = length >= least - 1e-6
							if fits then
								ap.bayLength, ap.bayRatio, ap.taper = length, ratio, ratio * most
								layOut()
							end
							local note = { run = run, wanted = wanted, least = fixed + least + 0.5 * most, toEnd = not m.hp.closed and run >= limit - 1 }
							ap.bayNote = note
							if not fits or not bayFits() then
								ap.bay, ap.taper, ap.bayLength, ap.bayRatio, ap.bayFollow, ap.bayLanes = nil, nil, nil, nil, nil, nil
								layOut()
								return false
							end
						end
						return true
					end
					if ap.bay and not bayFits() then
						local asked = { lanes = ap.bayLanes, length = ap.bayLength, ratio = ap.bayRatio }
						if not fit() and asked.lanes and asked.lanes.keep and asked.lanes.left > 0 then
							-- (no room for them all on the one side: the lanes coming the other way move out for the left turns
							-- instead, which takes less)
							local w = m.layout.laneW
							ap.bay = { [1] = asked.lanes.right * w, [-1] = asked.lanes.left * w }
							ap.bayLanes = { left = asked.lanes.left, right = asked.lanes.right, keep = false, bike = asked.lanes.bike,
								slip = asked.lanes.slip }
							ap.bayLength, ap.bayRatio = asked.length, asked.ratio
							ap.taper = ap.bayRatio * math.max(ap.bay[1], ap.bay[-1])
							ap.bayNote = nil
							layOut()
							if not bayFits() then
								fit()
							end
						end
					end
					ap.mouth = mouthOf(ap)
					if ap.sinA >= MIN_JOIN_SIN then
						table.insert(out, ap)
					end
				end
			end
		end
		return out
	end
	j.relay = relay
	local out = lay(nil)
	-- Laid out again with the major's bays (see majorBays; notes: on each way), where they meet it on the same sides as
	-- without them (a bay with no corner at its end would end bare); else as without them.
	local function withBays(bays: any, notes: any): { any }
		j.majorBay, j.majorNote = {}, notes
		if next(bays) then
			local again = lay(bays)
			local before, after = {}, {}
			for _, ap in out do
				before[ap.side] = true
			end
			for _, ap in again do
				after[ap.side] = true
			end
			local same = true
			for side in before do
				same = same and after[side] == true
			end
			for side in after do
				same = same and before[side] == true
			end
			if same then
				j.majorBay = bays
				return again
			end
		end
		return out
	end
	-- (where roads stop at the major at one spot, their junctions overlapping, the bays are worked out from all their
	-- approaches together, see roadJoins' adjust: plain = these without them)
	j.plain, j.majorBays, j.withBays = out, majorBays, withBays
	-- (none round a roundabout: its entries yield to it)
	if J.roundabout then
		j.majorBay, j.majorNote = {}, {}
		return out
	end
	return withBays(majorBays(out))
end

-- Turn lanes are kept with a road (rec.turns) by each way into each of its junctions with another road: key = that
-- road's id, "#", which of their junctions it is counting along this one, and "+" / "-" (traffic heading forward / back
-- along it); each { left, right, style, arrows, length } and where it lay when last built (at = { x, y, z }: the
-- junction; way = { x, z }: the way that traffic heads), so it's found again however the road changes (carried on,
-- taken into another, turned round). Road c's junctions with another (js, see roadJunctions) as the slots they go in:
-- { j, k (its number along c), s (where along c), p (where it lies), fwd (c's heading there) }, in order along c.
function Plan2.junctionSlots(c: any, js: { any }): { any }
	local slots: { any } = {}
	for _, j in js do
		local p = roadPoint(j.minor, j.s)
		local s = if c == j.minor then j.s else c.hp.project(p).s
		local _, sg = roadPoint(c, s)
		local f = flatUnit(sg.d)
		table.insert(slots, { j = j, s = s, p = p, fwd = if f.Magnitude > 0.5 then f else Vector3.xAxis })
	end
	table.sort(slots, function(x: any, y: any): boolean
		return x.s < y.s
	end)
	for k, sl in slots do
		sl.k = k
	end
	return slots
end

-- The turn lanes road rec keeps (see junctionSlots) at its junctions with road oId (slots): each found where it lay (the
-- junction nearest that within `near` studs that traffic heads into the same way), or else by its key (saved before it
-- kept where it lay, or the other road has moved), each once. Returns found[slot][dir] = the entry; and keeps on rec,
-- for Plan2.settleTurns, the entries as they now are (turnsBy[oId]: under the keys they have now, with where that is) and
-- the keys taken (turnsTaken).
function Plan2.matchTurns(rec: any, oId: string, slots: { any }, near: number): any
	local found: any = {}
	local placed: any = {}
	rec.turnsBy = rec.turnsBy or {}
	rec.turnsBy[oId] = placed
	rec.turnsTaken = rec.turnsTaken or {}
	local turns = rec.turns
	if type(turns) ~= "table" then
		return found
	end
	local used: any = {}
	local function vec(t: any, n: number): any?
		if type(t) ~= "table" or type(t[1]) ~= "number" or type(t[2]) ~= "number" or (n == 3 and type(t[3]) ~= "number") then
			return nil
		end
		return if n == 3 then Vector3.new(t[1], t[2], t[3]) else Vector3.new(t[1], 0, t[2])
	end
	local function take(sl: any, dir: number, key: string, raw: any)
		found[sl] = found[sl] or {}
		found[sl][dir] = raw
		used[key] = true
		rec.turnsTaken[key] = true
		local kept = table.clone(raw)
		local way = sl.fwd * dir
		kept.at, kept.way = { sl.p.X, sl.p.Y, sl.p.Z }, { way.X, way.Z }
		placed[oId .. "#" .. sl.k .. (if dir > 0 then "+" else "-")] = kept
	end
	-- by where they lay, the nearest first
	local near2: { any } = {}
	for key, raw in turns do
		local other = if type(key) == "string" then string.match(key, "^(.*)#") else nil
		local at, way = vec(type(raw) == "table" and raw.at, 3), vec(type(raw) == "table" and raw.way, 2)
		if at and way and other == oId then
			for _, sl in slots do
				local d = Vector3.new(at.X - sl.p.X, 0, at.Z - sl.p.Z).Magnitude
				for _, dir in { 1, -1 } do
					if d <= near and (sl.fwd * dir):Dot(way) > 0.3 then
						table.insert(near2, { d = d, sl = sl, dir = dir, key = key, raw = raw })
					end
				end
			end
		end
	end
	table.sort(near2, function(x: any, y: any): boolean
		return x.d < y.d
	end)
	for _, c in near2 do
		if not used[c.key] and not (found[c.sl] and found[c.sl][c.dir]) then
			take(c.sl, c.dir, c.key, c.raw)
		end
	end
	-- by key, the rest (heading the way it did, where it says)
	for _, sl in slots do
		for _, dir in { 1, -1 } do
			local key = oId .. "#" .. sl.k .. (if dir > 0 then "+" else "-")
			local raw = turns[key]
			if type(raw) == "table" and not used[key] and not (found[sl] and found[sl][dir]) then
				local way = vec(raw.way, 2)
				if not way or (sl.fwd * dir):Dot(way) > 0 then
					take(sl, dir, key, raw)
				end
			end
		end
	end
	return found
end

-- Road rec's turn lanes as they are now, its junctions all worked out (see matchTurns): those found under the keys they
-- now have, with where they lie; those with a road whose junctions with it were worked out but found at none gone (as
-- is their junction), and any with itself; the rest as they were.
function Plan2.settleTurns(rec: any)
	local by = rec.turnsBy
	if not by then
		return
	end
	local out: any = {}
	for key, raw in (if type(rec.turns) == "table" then rec.turns else {}) do
		local other = if type(key) == "string" then string.match(key, "^(.*)#") else nil
		if not rec.turnsTaken[key] and not (other and (by[other] or other == rec.id)) then
			out[key] = raw
		end
	end
	for _, placed in by do
		for key, raw in placed do
			out[key] = raw
		end
	end
	rec.turns = if next(out) then out else nil
	rec.turnsBy, rec.turnsTaken = nil, nil
end

-- Road rec's turn lanes (a copy) with those saved before they kept where they lay given where that is as the roads lie
-- now (recs), so they're found again once it changes (see junctionSlots).
function Plan2.anchorTurns(rec: any, recs: any): any
	if type(rec.turns) ~= "table" then
		return rec.turns
	end
	local out: any, others: any = {}, {}
	for key, raw in rec.turns do
		out[key] = raw
		local other = if type(key) == "string" then string.match(key, "^(.*)#%d+[%+%-]$") else nil
		if type(raw) == "table" and raw.at == nil and other and other ~= rec.id and recs[other] and not recs[other].ramp then
			others[other] = true
		end
	end
	local mine = if next(others) then roadContext(rec) or TemplateRoad.context(rec) else nil
	for other in (if mine then others else {}) do
		local them = roadContext(recs[other]) or TemplateRoad.context(recs[other])
		if them then
			local slots = Plan2.junctionSlots(mine, if rec.id < other then roadJunctions(mine, them) else roadJunctions(them, mine))
			for key, raw in rec.turns do
				local o, k, sign = string.match(key, "^(.*)#(%d+)([%+%-])$")
				local sl = if o == other and type(raw) == "table" and raw.at == nil then slots[tonumber(k) or 0] else nil
				if sl then
					local way = sl.fwd * (if sign == "+" then 1 else -1)
					local kept = table.clone(raw)
					kept.at, kept.way = { sl.p.X, sl.p.Y, sl.p.Z }, { way.X, way.Z }
					out[key] = kept
				end
			end
		end
	end
	return out
end

-- Road id's intersections with the other stored roads (recs; ctxOf(id) = context, or nil if it can't join), and with
-- itself: { cuts = approaches where it's the minor road, mouths = where it's the major, partners = set of the other
-- roads' ids }. cache keeps each pair's approaches (and the rest worked out here) for the other roads asked about.
-- Where it crosses itself (or ends on its own side) the pass carrying on is the major road: a stretch of it standing in
-- for that (see windowOf), whose approaches are both a cut and a mouth of it. Where three or more roads cross at one
-- spot, the widest (ties by id) carries on and the others each stop at it alone (their own junctions with one another
-- left out), stopping clear of one another where they'd reach into each other (see adjust).
local function roadJoins(id: string, recs: any, ctxOf: any, cache: any): any
	local joins: any = { cuts = {}, mouths = {}, partners = {} }
	local mine: any = ctxOf(id)
	if not (mine and mine.join) then
		return joins
	end
	-- only roads whose waypoints come anywhere near are worth laying out
	local boxes = cache["\0boxes"] or {}
	cache["\0boxes"] = boxes
	local function bounds(rec: any): (number, number, number, number)
		local b = boxes[rec]
		if not b then
			local pad = TemplateRoad.reach(rec.settings) + (tonumber(rec.settings.JoinDistance) or 4) + 20
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for _, p in rec.points do
				x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
			end
			b = { x0 - pad, z0 - pad, x1 + pad, z1 + pad }
			boxes[rec] = b
		end
		return b[1], b[2], b[3], b[4]
	end
	local function near(ra: any, rb: any): boolean
		local ax0, az0, ax1, az1 = bounds(ra)
		local bx0, bz0, bx1, bz1 = bounds(rb)
		return bx1 >= ax0 and ax1 >= bx0 and bz1 >= az0 and az1 >= bz0
	end
	-- (where two cross, the one carrying on, as roadJunctions has it)
	local function wider(x: any, y: any): boolean
		if math.abs(x.W - y.W) > 1e-6 then
			return x.W > y.W
		end
		return x.rec.id < y.rec.id
	end
	-- A road's turn lanes entry (raw, as kept: see Plan2.junctionSlots) as they're laid: { left, right, added (style "Added
	-- Lanes", else "Existing Lanes"), arrows, length, bike (its bike lane design there), slip (a slip lane at its right
	-- corner), slipRadius (its curb return's, 0: automatic) }; nil for none. A Pocket or Mixing Zone design has a right
	-- turn lane added at least (the bike lane between it and the lanes going on, or merging into it).
	local function turnOf(raw: any): any
		local left = if type(raw) == "table" then math.max(math.floor(tonumber(raw.left) or 0), 0) else 0
		local right = if type(raw) == "table" then math.max(math.floor(tonumber(raw.right) or 0), 0) else 0
		local bike = if type(raw) == "table" and table.find(Plan2.BIKE_DESIGNS, raw.bike) then raw.bike else "Conventional"
		local slip = type(raw) == "table" and raw.slip == true
		local added = type(raw) == "table" and raw.style == "Added Lanes"
		if (bike == "Pocket" or bike == "Mixing Zone") and (right == 0 or not added) then
			right, added = math.max(right, 1), true
		end
		if left + right == 0 and bike == "Conventional" and not slip then
			return nil
		end
		return {
			left = math.min(left, 8), right = math.min(right, 8), added = added and left + right > 0,
			arrows = type(raw) == "table" and raw.arrows == true,
			length = math.clamp((if type(raw) == "table" then tonumber(raw.length) else nil) or 60, 5, 2000), bike = bike,
			slip = slip, slipRadius = if slip and type(raw) == "table" then math.max(tonumber(raw.slipRadius) or 0, 0) else 0,
		}
	end
	-- Road rec's turn lanes for traffic moving dir along it as they're laid (turn: see turnOf): right turns of its own lanes
	-- going on round a slip lane's island past a bike lane on that side are added instead, the bike lane between them and
	-- the lanes going on (a bike pocket).
	local function laid(rec: any, turn: any, dir: number): any
		local bikeRight = if dir > 0 or rec.settings.TwoWay == false then rec.settings.RightBikeLane else rec.settings.LeftBikeLane
		if turn and turn.slip and not turn.added and turn.right > 0 and bikeRight == true then
			turn.added = true
		end
		return turn
	end
	-- Road rec's turn lanes at the junction it knows as jKey (rec.turns[jKey .. "+" / "-"]: those of the approach going
	-- forward / back along it), by way in.
	local function turnsAt(rec: any, jKey: string): any
		local turns: any = {}
		for _, dir in { 1, -1 } do
			turns[dir] = laid(rec, turnOf(rec.turns and rec.turns[jKey .. (if dir > 0 then "+" else "-")]), dir)
		end
		return turns
	end
	-- Whether a third road, wider than both, runs on across where junction j lies (level with it): the two each meet that
	-- one there instead, one junction of three or more roads. (Never a road's entry to a roundabout: the ring cuts any
	-- road crossing it, so none runs on across one, however wide.)
	local pairAps: (string, string) -> { any }
	local function covered(j: any): boolean
		if j.major.roundabout or j.minor.roundabout then
			return false
		end
		local p = roadPoint(j.minor, j.s)
		for zId, rz in recs do
			if zId ~= j.minor.rec.id and zId ~= j.major.rec.id and not rz.ramp and #rz.points >= 2 then
				local x0, z0, x1, z1 = bounds(rz)
				if p.X >= x0 and p.X <= x1 and p.Z >= z0 and p.Z <= z1 then
					local z = ctxOf(zId)
					local rb = z and z.join and z.roundabout
					if rb then
						-- (two roads crossing within a roundabout: each comes in to it instead, see roadJunctions)
						local off = Vector3.new(p.X - rb.center.X, 0, p.Z - rb.center.Z).Magnitude
						if off <= rb.radius + math.max(j.major.W, j.minor.W) / 2 and math.abs(p.Y - rb.center.Y) <= math.max(z.reach, j.major.reach) + 1 then
							return true
						end
					elseif z and z.join and wider(z, j.major) and wider(z, j.minor) then
						local pr = z.hp.project(p)
						if math.abs(pr.lateral) <= z.W / 2 + 1 and pr.foot and math.abs(pr.foot.Y - p.Y) <= math.max(z.reach, j.major.reach) then
							-- (it runs on across there by its own width, or (a short road) each of the two meets it there,
							-- as their junctions with it are laid out)
							local function meets(x: any): boolean
								for _, ap in pairAps(zId, x.rec.id) do
									if ap.major == z and ap.minor == x
										and Vector3.new(ap.e.X - p.X, 0, ap.e.Z - p.Z).Magnitude <= (z.W + x.W) / MIN_JOIN_SIN
									then
										return true
									end
								end
								return false
							end
							if z.hp.closed or (pr.s > z.W and z.hp.total - pr.s > z.W) or (meets(j.minor) and meets(j.major)) then
								return true
							end
						end
					end
				end
			end
		end
		return false
	end
	-- The approaches of roads aId and bId's junctions, worked out once.
	function pairAps(aId: string, bId: string): { any }
		local key = if aId < bId then aId .. "|" .. bId else bId .. "|" .. aId
		local aps = cache[key]
		if aps ~= nil then
			return aps
		end
		aps = {}
		cache[key] = aps
		local ra, rb = recs[aId], recs[bId]
		if aId == bId or not (ra and rb) or ra.ramp or rb.ramp or #ra.points < 2 or #rb.points < 2 or not near(ra, rb) then
			return aps
		end
		local a, b = ctxOf(if aId < bId then aId else bId), ctxOf(if aId < bId then bId else aId)
		if not (a and b) then
			return aps
		end
		local js = roadJunctions(a, b)
		-- Each junction's key on each road, for its turn lanes: the other road's id and which of their junctions it is,
		-- counting along it (each road's turn lanes found at them where they lay: see Plan2.matchTurns)
		for _, c in { a, b } do
			local oId = if c == a then b.rec.id else a.rec.id
			local slots = Plan2.junctionSlots(c, js)
			local found = Plan2.matchTurns(c.rec, oId, slots, (a.W + b.W) / 2 + 8)
			for _, sl in slots do
				local j = sl.j
				j.keys = j.keys or {}
				j.keys[c.rec.id] = oId .. "#" .. sl.k
				j.turn = j.turn or {}
				j.turn[c.rec.id] = {
					[1] = laid(c.rec, turnOf(found[sl] and found[sl][1]), 1), [-1] = laid(c.rec, turnOf(found[sl] and found[sl][-1]), -1),
				}
			end
		end
		for _, j in js do
			if not covered(j) then
				for _, ap in junctionApproaches(j) do
					table.insert(aps, ap)
				end
			end
		end
		return aps
	end

	-- Where road c crosses itself, its passes at least `gap` apart along it, or ends on its own side (heading into it,
	-- within its half width and Join Distance): { sA = where the pass carrying on lies, s = where the other stops (where it
	-- crosses, or its end), kind = "X" / "T", dirIn = (a T) 1 its finish, -1 its start }, in order of sA.
	local function selfJunctions(c: any): { any }
		local out: { any } = {}
		local segs, cum, total, closed = c.pd.segs, c.hp.cum, c.hp.total, c.hp.closed
		local gap = 3 * c.W + 20
		local function apart(s1: number, s2: number): number
			local d = math.abs(s1 - s2)
			return if closed then math.min(d, total - d) else d
		end
		local found: { any } = {}
		for i = 1, #segs do
			local sa = segs[i]
			for k = i + 1, #segs do
				local sb = segs[k]
				local p, r = sa.a, sa.b - sa.a
				local q, w = sb.a, sb.b - sb.a
				local den = r.X * w.Z - r.Z * w.X
				if math.abs(den) > 1e-9 then
					local t = ((q.X - p.X) * w.Z - (q.Z - p.Z) * w.X) / den
					local u = ((q.X - p.X) * r.Z - (q.Z - p.Z) * r.X) / den
					if t >= 0 and t <= 1 and u >= 0 and u <= 1 and math.abs(p.Y + r.Y * t - (q.Y + w.Y * u)) <= c.reach then
						local s1, s2 = cum[i] + sa.len * t, cum[k] + sb.len * u
						local seen = apart(s1, s2) < gap
						for _, f in found do
							seen = seen or (apart(f[1], s1) < 1 and apart(f[2], s2) < 1)
						end
						if not seen then
							table.insert(found, { s1, s2, math.abs(flatUnit(r):Cross(flatUnit(w)).Y) })
						end
					end
				end
			end
		end
		local ended = {}
		for _, f in found do
			local reachEnd = c.W / 2 / math.max(f[3], 0.3) + c.reach
			local function endOf(at: number): number?
				if closed then
					return nil
				elseif at <= reachEnd then
					return -1
				elseif total - at <= reachEnd then
					return 1
				end
				return nil
			end
			local e1, e2 = endOf(f[1]), endOf(f[2])
			if e1 and e2 then
				continue
			elseif e1 or e2 then
				local e = (e1 or e2) :: number
				ended[e] = true
				table.insert(out, { sA = if e1 then f[2] else f[1], s = if e > 0 then total else 0, kind = "T", dirIn = e })
			else
				table.insert(out, { sA = f[1], s = f[2], kind = "X" })
			end
		end
		-- an end stopping just short of its own side (as roadJunctions has it for two roads)
		if not closed then
			for _, e in { -1, 1 } do
				if not ended[e] then
					local p = if e > 0 then c.pd.path[#c.pd.path] else c.pd.path[1]
					local sEnd = if e > 0 then total else 0
					local outward = flatUnit((if e > 0 then segs[#segs] else segs[1]).d) * e
					local best: any = nil
					for i, sg in segs do
						local fx, fz = sg.d.X, sg.d.Z
						local fl2 = fx * fx + fz * fz
						if fl2 > 1e-12 then
							local t = math.clamp(((p.X - sg.a.X) * fx + (p.Z - sg.a.Z) * fz) / fl2, 0, sg.len)
							local at = cum[i] + t
							if apart(at, sEnd) >= gap then
								local foot = sg.a + sg.d * t
								local dx, dz = p.X - foot.X, p.Z - foot.Z
								local dist = math.sqrt(dx * dx + dz * dz)
								if not best or dist < best.dist then
									best = { s = at, dist = dist, foot = foot, lateral = dx * sg.r.X + dz * sg.r.Z }
								end
							end
						end
					end
					if best and best.dist <= c.W / 2 + c.reach and math.abs(p.Y - best.foot.Y) <= c.reach then
						local toward = Vector3.new(best.foot.X - p.X, 0, best.foot.Z - p.Z)
						local heading = math.abs(best.lateral) <= c.W / 2
							or (toward.Magnitude > 1e-6 and outward:Dot(toward.Unit) > 0.3)
						if heading and best.s > c.W and total - best.s > c.W then
							table.insert(out, { sA = best.s, s = sEnd, kind = "T", dirIn = e })
						end
					end
				end
			end
		end
		table.sort(out, function(x: any, y: any): boolean
			return x.sA < y.sA
		end)
		return out
	end
	-- Road c from `back` studs before sA to `fwd` after it (whole pieces) as a road of its own, standing in for the pass
	-- of c that carries on where it meets itself, so that what lies along that is never found on the other pass: its
	-- distances from its own start (off = where that lies along c), its pieces c's own, rec c's under its own id `key`.
	local function windowOf(c: any, sA: number, back: number, fwd: number, key: string): any
		local sliced, off = {}, nil
		eachSegment(c.hp, sA - back, sA + fwd, function(i: number, _t0: number, _t1: number, s0: number)
			off = off or s0
			table.insert(sliced, c.pd.segs[i])
		end)
		local path = {}
		for _, sg in sliced do
			table.insert(path, sg.a)
		end
		table.insert(path, sliced[#sliced].b)
		local w = table.clone(c)
		w.pd = { path = path, closed = false, segs = sliced, turn = {} }
		w.hp = pathHelper(w.pd)
		w.off = off
		w.rec = { id = key, settings = c.rec.settings, turns = c.rec.turns, points = c.rec.points }
		return w
	end
	-- road c's junctions with itself (the pass carrying on known by key "self<k>a", the other "self<k>b"), worked out once
	local function selfAps(c: any): { any }
		local key = "\0self|" .. c.rec.id
		if cache[key] ~= nil then
			return cache[key]
		end
		local aps: { any } = {}
		cache[key] = aps
		local total = c.hp.total
		for k, sj in selfJunctions(c) do
			-- (as far either way as halfway round to where the other pass lies, at most 400 studs)
			local back, fwd
			if c.hp.closed then
				local d = (sj.s - sj.sA) % total
				fwd, back = d / 2, (total - d) / 2
			elseif sj.s > sj.sA then
				fwd, back = (sj.s - sj.sA) / 2, sj.sA
			else
				fwd, back = total - sj.sA, (sj.sA - sj.s) / 2
			end
			local w = windowOf(c, sj.sA, math.min(back, 400), math.min(fwd, 400), c.rec.id .. "~" .. k)
			local keyA, keyB = "self" .. k .. "a", "self" .. k .. "b"
			local j: any = {
				minor = c, major = w, kind = sj.kind, s = sj.s, dirIn = sj.dirIn,
				keys = { [c.rec.id] = keyB, [w.rec.id] = keyA },
				turn = { [c.rec.id] = turnsAt(c.rec, keyB), [w.rec.id] = turnsAt(c.rec, keyA) },
			}
			for _, ap in junctionApproaches(j) do
				table.insert(aps, ap)
			end
		end
		return aps
	end

	-- Roads stopping at road majorId side by side (one junction of three or more roads): beside each other along its
	-- edge, where their curb returns would run into one another there, those are made smaller to meet halfway; where
	-- they'd reach into one another before getting clear of its edge, each stops where their edges meet instead, a curb
	-- return rounding the corner between them (laid by the first along the major) and each filling from its end to the
	-- major's edge (see relay). Each then knows the other as a neighbor (rebuilt with it). Worked out once.
	local function adjust(majorId: string)
		local key = "\0adjust|" .. majorId
		local J = recs[majorId] and ctxOf(majorId)
		if cache[key] or not J then
			return
		end
		cache[key] = true
		local list = {}
		for otherId in recs do
			if otherId ~= majorId then
				for _, ap in pairAps(majorId, otherId) do
					if ap.major == J then
						table.insert(list, ap)
					end
				end
			end
		end
		-- Roads stopping at it at one spot (their junctions overlapping along it, as their legs merge in buildJoined: a
		-- road ending on each side, say) share its turn lanes there: each way along it has one set, whichever of their
		-- junctions' keys it's kept under (the first by key that has one; j.hubKeys lists them, for the panel), and its
		-- bays are worked out from all their approaches together, so it widens on every side a road leaves from.
		-- (Round a roundabout: which ways on round it there are from each entry, for its Entry Arrows.)
		if J.roundabout then
			Ring.exits(J, list)
		end
		if not J.roundabout then
			local spans, order = {}, {}
			for _, ap in list do
				local sp = spans[ap.j]
				if not sp then
					sp = { j = ap.j, lo = math.huge, hi = -math.huge, aps = {} }
					spans[ap.j] = sp
					table.insert(order, sp)
				end
				table.insert(sp.aps, ap)
				for _, c in ap.corners do
					local s = J.hp.project(c.tJ).s
					if J.hp.closed then
						s = ap.sJ + ((s - ap.sJ + J.hp.total / 2) % J.hp.total - J.hp.total / 2)
					end
					sp.lo, sp.hi = math.min(sp.lo, s), math.max(sp.hi, s)
				end
			end
			table.sort(order, function(x: any, y: any): boolean
				return x.lo < y.lo
			end)
			local hubs: { any } = {}
			for _, sp in order do
				local last = hubs[#hubs]
				if last and sp.lo <= last.hi + 1 then
					table.insert(last.members, sp)
					last.hi = math.max(last.hi, sp.hi)
				else
					table.insert(hubs, { members = { sp }, hi = sp.hi })
				end
			end
			for _, hub in hubs do
				local members = hub.members
				local usable = #members >= 2
				for _, sp in members do
					usable = usable and sp.j.keys ~= nil and sp.j.keys[majorId] ~= nil and sp.j.withBays ~= nil
				end
				if usable then
					table.sort(members, function(x: any, y: any): boolean
						return x.j.keys[majorId] < y.j.keys[majorId]
					end)
					local keys, turns = {}, {}
					for _, sp in members do
						table.insert(keys, sp.j.keys[majorId])
					end
					for _, dir in { 1, -1 } do
						for _, sp in members do
							local t = sp.j.turn and sp.j.turn[majorId] and sp.j.turn[majorId][dir]
							if t and not turns[dir] then
								turns[dir] = t
							end
						end
					end
					local all = {}
					for _, sp in members do
						sp.j.turn = sp.j.turn or {}
						sp.j.turn[majorId] = { [1] = turns[1], [-1] = turns[-1] }
						sp.j.hubKeys = keys
						for _, ap in sp.j.plain do
							table.insert(all, ap)
						end
					end
					local bays, notes = members[1].j.majorBays(all)
					-- (laid out again with them, or where any can't take them, all without them, so they all meet the same edge)
					local again = {}
					for _, sp in members do
						again[sp] = sp.j.withBays(bays, notes)
					end
					for _, sp in members do
						if next(bays) and not next(sp.j.majorBay) then
							for _, other in members do
								again[other] = other.j.withBays({}, notes)
							end
							break
						end
					end
					for _, sp in members do
						-- (in place: the lists that hold them keep them)
						for _, old in sp.aps do
							for _, new in again[sp] do
								if new.dirIn == old.dirIn and new ~= old then
									table.clear(old)
									for k, v in new do
										old[k] = v
									end
								end
							end
						end
					end
				end
			end
		end
		-- (the curb return at an approach's corner sgn: as set, or as made to fit, see junctionApproaches' fitCorners)
		local function radiusOf(ap: any, sgn: number): number
			return (ap.radius and ap.radius[sgn]) or ap.minor.corner.radius
		end
		for _, side in { 1, -1 } do
			local row = {}
			for _, ap in list do
				if ap.side == side then
					table.insert(row, ap)
				end
			end
			table.sort(row, function(x: any, y: any): boolean
				return x.sJ < y.sJ
			end)
			local plans = {}
			-- (round a loop, its last and first too)
			for i = 1, (if J.hp.closed and #row >= 2 then #row else #row - 1) do
				local P, Q = row[i], row[i % #row + 1]
				local lap = if i == #row then J.hp.total else 0
				-- (P's corner toward Q, further along the major, and Q's toward P)
				local cP, cQ = P.corners[1], Q.corners[2]
				if cP and cQ and cP.sgn == 1 and cQ.sgn == -1 and P.minor ~= Q.minor then
					local sP, sQ = J.hp.project(cP.tJ).s, J.hp.project(cQ.tJ).s + lap
					if sP > sQ - 0.05 then
						local outP, outQ = -P.dIn, -Q.dIn
						local M = Plan2.meet(cP.c, outP, cQ.c, outQ)
						local beta = math.acos(math.clamp(outP:Dot(outQ), -1, 1))
						local ahead = M ~= nil and (M - cP.c):Dot(outP) > -0.01 and (M - cQ.c):Dot(outQ) > -0.01
							and (M - cP.c).Magnitude < 4 * (P.minor.W + Q.minor.W)
						plans[P], plans[Q] = plans[P] or {}, plans[Q] or {}
						if ahead and beta > math.rad(10) and #pairAps(P.minor.rec.id, Q.minor.rec.id) == 0 then
							local pr = J.hp.project(M)
							local p, sg = roadPoint(J, pr.s)
							local foot = Vector3.new(p.X, 0, p.Z) + flatUnit(sg.r) * (side * J.W / 2)
							local radius = math.min(radiusOf(P, 1), radiusOf(Q, -1))
							-- (no bigger than leaves each before its own end behind it, where that's close: see fitCorners)
							for _, X in { P, Q } do
								if not X.minor.hp.closed then
									local endPt = roadPoint(X.minor, if X.dirIn > 0 then 0 else X.minor.hp.total)
									local room = Vector3.new(endPt.X - M.X, 0, endPt.Z - M.Z):Dot(-X.dIn) - 0.25
									radius = math.min(radius, math.max(room, 0.05) * math.tan(beta / 2))
								end
							end
							local segments = math.min(P.minor.corner.segments, Q.minor.corner.segments)
							plans[P][1] = {
								M = M, out = outQ, Q = foot, radius = radius, segments = segments, own = true, other = Q.minor,
								walk = Q.minor.sidewalk[cQ.mSide * Q.dirIn] == true, walkSide = cQ.mSide * Q.dirIn,
							}
							plans[Q][-1] = {
								M = M, out = outP, Q = foot, radius = radius, segments = segments, own = false, other = P.minor,
								walk = P.minor.sidewalk[cP.mSide * P.dirIn] == true, walkSide = cP.mSide * P.dirIn,
							}
						else
							-- (their edges part before the major's edge: only the curb returns along it, which meet halfway)
							local xP, xQ = J.hp.project(cP.x).s, J.hp.project(cQ.x).s + lap
							local need = (sP - xP) + (xQ - sQ)
							if need > 1e-3 then
								local f = math.clamp((xQ - xP - 0.1) / need, 0.02, 1)
								plans[P][1] = plans[P][1] or { radius = radiusOf(P, 1) * f }
								plans[Q][-1] = plans[Q][-1] or { radius = radiusOf(Q, -1) * f }
							end
						end
						P.neighbors, Q.neighbors = P.neighbors or {}, Q.neighbors or {}
						P.neighbors[Q.minor.rec.id], Q.neighbors[P.minor.rec.id] = true, true
					end
				end
			end
			for ap, plan in plans do
				if next(plan) then
					ap.j.relay(ap, plan)
				end
			end
		end
	end

	local found: { any } = {}
	for other in recs do
		if other ~= id then
			for _, ap in pairAps(id, other) do
				table.insert(found, ap)
			end
		end
	end
	local majors = {}
	for _, ap in found do
		majors[ap.major.rec.id] = true
	end
	for majorId in majors do
		adjust(majorId)
	end
	for _, ap in found do
		if ap.minor.rec.id == id then
			table.insert(joins.cuts, ap)
			joins.partners[ap.major.rec.id] = true
		else
			table.insert(joins.mouths, ap)
			joins.partners[ap.minor.rec.id] = true
		end
		for other in ap.neighbors or {} do
			if other ~= id then
				joins.partners[other] = true
			end
		end
	end
	for _, ap in selfAps(mine) do
		table.insert(joins.cuts, ap)
		table.insert(joins.mouths, ap)
	end
	return joins
end

-- The stretches of road ctx between the junctions where it is the minor road (approaches cuts, see roadJoins):
-- { s0, s1 (distances along it, past its ends where a T carries it on), start / finish = the approach at that end }.
local function roadStretches(ctx: any, cuts: { any }): { any }
	local total = ctx.hp.total
	local events = table.clone(cuts)
	table.sort(events, function(x, y)
		return x.cut < y.cut
	end)
	local out: { any } = {}
	if not ctx.hp.closed then
		local open: any = { s0 = 0 }
		for _, ap in events do
			if ap.dirIn > 0 then
				if open then
					open.s1, open.finish = ap.cut, ap
					table.insert(out, open)
					open = nil
				end
			else
				open = { s0 = ap.cut, start = ap }
			end
		end
		if open then
			open.s1 = total
			table.insert(out, open)
		end
		return out
	end
	-- round a loop: from each way out of a junction to the next way into one
	local n = #events
	for i, ap in events do
		if ap.dirIn < 0 then
			for k = 1, n do
				local nxt = events[(i - 1 + k) % n + 1]
				if nxt.dirIn > 0 then
					table.insert(out, { s0 = ap.cut, s1 = nxt.cut + (if nxt.cut <= ap.cut then total else 0), start = ap, finish = nxt })
					break
				end
			end
		end
	end
	return out
end

-- The centerline of stretch st of road ctx: the road's own vertices between its ends, none within the straight run
-- each junction end needs (as far back as its corners reach, and its marks past them: see junctionApproaches), its
-- heights eased to meet the major road at each such end. Where the major road falls across a junction end (it climbs
-- along there), the minor road twists into that over a few short pieces before the straight run (each within the Max
-- Bend) and lies on the major's surface along the run itself, so its edge meets the curb returns flush. Returns the
-- points and the twisting joints ({ at = point, ap = approach, share = how much of the major's fall its cross-section
-- takes }), or nil if it's too short. rigid: a template road's (its pieces can't twist: none are added for it).
local function stretchPath(ctx: any, st: any, rigid: boolean?): ({ any }?, { any })
	local function room(ap: any?): number
		if not ap then
			return 0
		end
		local t = 0
		for _, c in ap.corners do
			t = math.max(t, c.t + (c.back or 0))
		end
		local cot = math.sqrt(math.max(1 / (ap.sinA * ap.sinA) - 1, 0))
		return ap.room or math.max(ctx.W / 2 * cot + t + 2, 4)
	end
	-- (the least a run must have: to the corner furthest back, or its curb return's length)
	local function least(ap: any?): number
		if not ap then
			return 0
		elseif ap.least then
			return ap.least
		end
		local t = 0
		for _, c in ap.corners do
			t = math.max(t, c.t + (c.back or 0))
		end
		local cot = math.sqrt(math.max(1 / (ap.sinA * ap.sinA) - 1, 0))
		return math.max(ctx.W / 2 * cot + 1, t + 2, 4)
	end
	-- How a junction end twists: -1 not at all (the major lies level across it); 0 into the straight run's start over
	-- the stretch before it, which takes the whole fall within the Max Bend; else over that many pieces twice the
	-- road's width long, each within it (a piece twisting by a share c of the fall over length L folds by about
	-- c * sqrt(1 + (W / L)^2)).
	local function twists(ap: any?): number
		if not ap or rigid then
			return -1
		end
		local _, sg = roadPoint(ctx, ap.cut)
		local m = if ap.along:Dot(sg.r) < 0 then -ap.along else ap.along
		local reach = ctx.W / 2 / math.max(m:Dot(sg.r), 0.25)
		local l, r = ap.e - m * reach, ap.e + m * reach
		local slope = math.abs(surfaceHeight(ap.major, l) - surfaceHeight(ap.major, r)) / math.max((r - l).Magnitude, 1e-6)
		if slope < 2e-4 then
			return -1
		end
		local limit = fitOptions(ctx.W / 2) or smoothBend()
		if math.atan(slope) <= limit then
			return 0
		end
		return math.clamp(math.ceil(math.atan(slope * math.sqrt(1.25)) / limit - 1e-6), 1, 6)
	end
	local roomA, roomB = room(st.start), room(st.finish)
	local kA, kB = twists(st.start), twists(st.finish)
	local piece = 2 * ctx.W
	local spare = st.s1 - st.s0 - roomA - roomB
	if spare < 0 then
		-- (junctions close together: the runs cut back toward the least they must have)
		local needA, needB = math.min(least(st.start), roomA), math.min(least(st.finish), roomB)
		local length = st.s1 - st.s0
		if length < needA + needB then
			-- (a stub out to the road's own end, shorter than its junction end would have: one straight piece, its curb
			-- returns made to fit it, see junctionApproaches)
			local ap = if st.start and not st.finish then st.start elseif st.finish and not st.start then st.finish else nil
			if ap and not ctx.hp.closed and length > 0.5 then
				local far = roadPoint(ctx, if st.start then st.s1 else st.s0)
				return if st.start then { ap.e, far } else { far, ap.e }, {}
			end
			return nil, {}
		end
		local f = (length - needA - needB) / math.max(roomA - needA + roomB - needB, 1e-6)
		roomA, roomB = needA + f * (roomA - needA), needB + f * (roomB - needB)
		spare = 0
	end
	-- shorter twisting pieces where the stretch is short
	local count = math.max(kA, 0) + math.max(kB, 0)
	if count * piece > 0.8 * spare then
		piece = 0.8 * spare / count
		if piece < 2 then
			kA, kB = math.min(kA, 0), math.min(kB, 0)
		end
	end
	local lo, hi = st.s0 + roomA + math.max(kA, 0) * piece, st.s1 - roomB - math.max(kB, 0) * piece
	local total = ctx.hp.total
	local span = math.max(30, 4 * ctx.W)
	-- (an end of the road joined to another's stays as the road laid out whole has it, the other road having been matched
	-- to that: eased off before its last few pieces, where there's room)
	local joined = if ctx.hp.closed then {} else ctx.pd.joined or {}
	local cum, nv = ctx.hp.cum, #ctx.pd.path
	local keepStart = if joined.start then cum[math.min(4, nv)] else 0
	local keepFinish = if joined.finish then total - cum[math.max(nv - 3, 1)] else 0
	local function eased(s: number, p: any): any
		local y = p.Y
		for _, info in { { st.start, st.s0, 1, roomA }, { st.finish, st.s1, -1, roomB } } do
			local ap, sEnd, dir, rm = info[1], info[2], info[3], info[4]
			if ap then
				local reach = span
				if dir > 0 and joined.finish and not st.finish then
					local room = (st.s1 or total) - sEnd
					reach = math.min(reach, if room - keepFinish > 2 then room - keepFinish else room)
				elseif dir < 0 and joined.start and not st.start then
					local room = sEnd - st.s0
					reach = math.min(reach, if room - keepStart > 2 then room - keepStart else room)
				end
				-- (from where its straight run, lying on the major's surface, ends: as far off the road's own heights as that
				-- leaves it there, easing back to them by reach; a road climbing away from the junction comes down to the run
				-- before it, not all at once after it)
				local q = roadPoint(ctx, sEnd + dir * rm)
				local len = math.max(reach - rm, 1)
				local d = math.max(math.abs(s - sEnd) - rm, 0)
				if d < len then
					y += (surfaceHeight(ap.major, q) - q.Y) * 0.5 * (1 + math.cos(math.pi * d / len))
				end
			end
		end
		return Vector3.new(p.X, y, p.Z)
	end
	local twisting: { any } = {}
	-- the straight run's start (lying on the major's surface) and the twist's joints back from it, from the junction
	-- out
	local function twistJoints(ap: any, sEnd: number, rm: number, k: number, dir: number): { any }
		local out = {}
		if not ap then
			return out
		end
		for j = 0, math.max(k, 0) do
			local s = sEnd - dir * (rm + j * piece)
			local p = eased(s, (roadPoint(ctx, s)))
			table.insert(out, p)
			if j > 0 and j < k then
				table.insert(twisting, { at = p, ap = ap, share = 1 - j / k })
			end
		end
		return out
	end
	local pts: { any } = { if st.start then st.start.e else eased(st.s0, (roadPoint(ctx, st.s0))) }
	for _, p in twistJoints(st.start, st.s0, roomA, kA, -1) do
		table.insert(pts, p)
	end
	-- (none just short of where a straight run starts: what runs along the road's inside there, a sidewalk say, would fold
	-- back over the bend between them)
	local clear = math.clamp(ctx.W / 4, 1e-3, 6)
	for _, shift in (if ctx.hp.closed then { 0, total } else { 0 }) do
		for v, p in ctx.pd.path do
			local s = ctx.hp.cum[v] + shift
			if s > lo + (if st.start then clear else 1e-3) and s < hi - (if st.finish then clear else 1e-3) then
				table.insert(pts, eased(s, p))
			end
		end
	end
	local toFinish = twistJoints(st.finish, st.s1, roomB, kB, 1)
	for j = #toFinish, 1, -1 do
		table.insert(pts, toFinish[j])
	end
	table.insert(pts, if st.finish then st.finish.e else eased(st.s1, (roadPoint(ctx, st.s1))))
	-- (a straight run's start where it doesn't twist goes where the road runs straight on through it anyway)
	local function straightThrough(i: number): boolean
		local a, p, b = pts[i - 1], pts[i], pts[i + 1]
		local ab = b - a
		local t = math.clamp((p - a):Dot(ab) / math.max(ab:Dot(ab), 1e-9), 0, 1)
		return (a + ab * t - p).Magnitude < 0.02
	end
	if st.finish and kB < 0 and #pts >= 3 and straightThrough(#pts - 1) then
		table.remove(pts, (#pts - 1))
	end
	if st.start and kA < 0 and #pts >= 3 and straightThrough(2) then
		table.remove(pts, 2)
	end
	return pts, twisting
end

-- The curb return at corner c of approach ap: plan points round it from the minor road's edge to the major's, at the
-- major road's surface carried out past its edge (as the minor's last piece lies too); nil for a square corner.
local function curbLine(ap: any, c: any): { any }?
	if not c.arc then
		return nil
	end
	local pts = {}
	for _, q in c.arc do
		table.insert(pts, Vector3.new(q.X, surfaceHeight(ap.major, q), q.Z))
	end
	return pts
end

-- Whether a sidewalk runs round corner c of approach ap: either road has one on that side (for a corner between two
-- roads stopping side by side, c.between: see roadJoins, the other of those).
local function cornerWalk(ap: any, c: any): boolean
	return ap.minor.sidewalk[c.mSide * ap.dirIn] or (if c.between then c.between.walk else ap.major.sidewalk[ap.side])
end

-- Plan triangles tris (see junctionApproaches) laid on the major road's surface at approach ap (carried out past its
-- edge): as wedges `thickness` deep, or (lower) their copies a road's thickness down, `depth` deep. Returns the part count.
local function emitJunctionFill(parent: any, base: any, ap: any, tris: { any }, thickness: number, name: string, lower: boolean?, depth: number?): number
	local J, made = ap.major, 0
	local function lift(q: any): any
		return Vector3.new(q.X, surfaceHeight(J, q), q.Z)
	end
	for _, t in tris do
		local a, b, c = lift(t[1]), lift(t[2]), lift(t[3])
		if lower then
			a, b, c = lowerTriangle({ a, b, c }, thickness)
		end
		made += emitTriangle(parent, base, a, b, c, depth or thickness, name)
	end
	return made
end

-- The island round slip lane corner c of approach ap (see Plan2.slipIsland), or nil where there's no room for one:
-- { outline (plan points round it), entry / exit (its ends where the slip lane leaves the road whose traffic turns, and
-- where it meets the other: { p (on that road's side of the island), q (on its curved side) }), width (the slip lane's) }.
-- Its side along the road whose traffic turns (the minor's for c.slip "minor", the major's for "major") lies by the
-- inner line of the right turn lanes added there (c.turnW in from its widened edge: they go on round it as the slip
-- lane), its other side by the other road's edge, each a stud toward the curb; its curved side the slip lane's width (the
-- turn lanes', else a lane, and a stud) in from the curb return. Where that leaves it thinner than `least`, it's cut off
-- square across (its nose, where the slip lane leaves; and where it meets the other road).
function Plan2.slipShape(ap: any, c: any): any?
	if c.slipShape ~= nil then
		return c.slipShape or nil
	end
	local J, m = ap.major, ap.minor
	local minorSlip = c.slip == "minor"
	local turner = if minorSlip then m else J
	if not (c.slip and c.o and c.t > 0.05 and m.layout and turner.layout) then
		return nil
	end
	local function flat(v: any): any
		return Vector3.new(v.X, 0, v.Z)
	end
	local K, o = flat(c.x), flat(c.o)
	local turnW, margin, least = c.turnW or 0, 1, 3
	local width = (if turnW > 0.05 then turnW else turner.layout.laneW) + 1
	local Ri = c.radius + width
	-- (toward the corner's curb, square off each edge)
	local function inward(d: any): any
		local v = (o - K) - d * (o - K):Dot(d)
		return if v.Magnitude > 1e-6 then v.Unit else Vector3.zero
	end
	local nM, nJ = inward(c.dirM), inward(c.dirJ)
	local K2 = Plan2.meet(K + nM * (margin - (if minorSlip then turnW else 0)), c.dirM,
		K + nJ * (margin - (if minorSlip then 0 else turnW)), c.dirJ)
	c.slipShape = false
	if not K2 or (K2 - o).Magnitude <= Ri + least then
		return nil
	end
	-- (along ray q + n t, how far to the curved side, or nil if it misses)
	local function toArc(q: any, n: any): number?
		local w = q - o
		local b = n:Dot(w)
		local disc = b * b - (w:Dot(w) - Ri * Ri)
		if disc < 0 then
			return nil
		end
		local t = -b - math.sqrt(disc)
		return if t >= 0 then t else nil
	end
	-- an end: out from K2 along a side (d; n across toward the curb) to where the island is `least` across
	local function endOf(d: any, n: any): any?
		local hi = toArc(K2, d)
		if not hi or hi <= 0.05 or (toArc(K2, n) or 0) <= least then
			return nil
		end
		local lo = 0
		for _ = 1, 40 do
			local mid = (lo + hi) / 2
			if (toArc(K2 + d * mid, n) or 0) > least then
				lo = mid
			else
				hi = mid
			end
		end
		local p = K2 + d * lo
		return { p = p, q = p + n * (toArc(p, n) or least) }
	end
	local mEnd, jEnd = endOf(c.dirM, nM), endOf(c.dirJ, nJ)
	if not (mEnd and jEnd) then
		return nil
	end
	local a0, a1 = math.atan2(mEnd.q.Z - o.Z, mEnd.q.X - o.X), math.atan2(jEnd.q.Z - o.Z, jEnd.q.X - o.X)
	local sweep = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
	local n = math.max(2, math.ceil(math.abs(sweep) / math.rad(12)))
	local outline: { any } = { K2, mEnd.p }
	for k = 0, n do
		local ang = a0 + sweep * k / n
		table.insert(outline, Vector3.new(o.X + math.cos(ang) * Ri, 0, o.Z + math.sin(ang) * Ri))
	end
	table.insert(outline, jEnd.p)
	local mid = a0 + sweep / 2
	local shape = {
		outline = outline, entry = if minorSlip then mEnd else jEnd, exit = if minorSlip then jEnd else mEnd, width = width,
		-- (the middle of its curved side, and the way across the slip lane from there to the curb)
		middle = Vector3.new(o.X + math.cos(mid) * Ri, 0, o.Z + math.sin(mid) * Ri), out = -Vector3.new(math.cos(mid), 0, math.sin(mid)),
	}
	c.slipShape = shape
	return shape
end

-- A slip lane round corner c of approach ap (c.slip: "minor" for the minor road's traffic turning right onto the major,
-- "major" for the major's turning into the minor; see approachCorners, whose curb return there is wide for it): its
-- island (see Plan2.slipShape), raised a curb's height in the curb's look (Slip Lane Island: Raised Curb) or painted as
-- an outline; a crosswalk across the slip lane from the island to the curb, where the roads' crosswalks are and a
-- sidewalk runs round the corner (walk); and a dashed yield line across the slip lane where it meets the other road.
-- Returns the part count.
function Plan2.slipIsland(parent: any, src: any, ap: any, c: any, walk: boolean?): number
	local J = ap.major
	local shape = Plan2.slipShape(ap, c)
	if not shape then
		return 0
	end
	local outline = shape.outline
	local function lift(q: any, up: number): any
		return Vector3.new(q.X, surfaceHeight(J, q) + up, q.Z)
	end
	local made = 0
	-- (lines only where markings are parts)
	local paint = if src.textured then nil else src.white
	if S.SlipIsland == "Painted" then
		for k = 1, (if paint then #outline else 0) do
			local a, b = lift(outline[k], 0), lift(outline[k % #outline + 1], 0)
			local d = b - a
			if d.Magnitude > 0.05 then
				-- (overlapping at the corners: each a hair above or below the ones beside it, and a hair longer than
				-- reaching their sides, so a square corner's end and side faces don't lie together)
				local level = if k == #outline then 2 else k % 2
				local ext = d.Unit * (S.LineWidth / 2 + 0.01)
				made += emitStrip(parent, paint, a - ext, b + ext, S.LineWidth, MARK_H, MARK_TOP + 0.004 * level, "Line")
			end
		end
	else
		local island: any = Instance.new("WedgePart")
		island.Name = "Island"
		island.Anchored, island.CanTouch = true, false
		island.TopSurface, island.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		Materials.paint(island, "CurbMaterial")
		island.Color = toColor(S.CurbColor)
		local depth = S.CurbHeight + math.max(S.Thickness - LEVEL_STEP, 0.01)
		for _, t in Plan2.triangulate(outline) do
			made += emitTriangle(parent, island, lift(t[1], S.CurbHeight), lift(t[2], S.CurbHeight), lift(t[3], S.CurbHeight),
				depth, "Island")
		end
	end
	-- (across the slip lane: f of the way along the island's curved side from its nose, r from the curb return's centre;
	-- and the way along the lane there)
	local o = Vector3.new(c.o.X, 0, c.o.Z)
	local function angleOf(p: any): number
		return math.atan2(p.Z - o.Z, p.X - o.X)
	end
	local a0 = angleOf(shape.entry.q)
	local sweep = (angleOf(shape.exit.q) - a0 + math.pi) % (2 * math.pi) - math.pi
	local rIn = c.radius + shape.width
	local len = math.max(math.abs(sweep), 1e-3) * rIn
	local function at(f: number, r: number): any
		local ang = a0 + sweep * f
		return o + Vector3.new(math.cos(ang), 0, math.sin(ang)) * r
	end
	local function along(f: number): any
		local ang = a0 + sweep * f
		return Vector3.new(-math.sin(ang), 0, math.cos(ang))
	end
	-- the crosswalk: at the middle of the curb return (where a Detailed sidewalk's ramp lies, see emitCorner), within the
	-- island's reach; across the slip lane, square to it: Zebra stripes along it, or two Lines across it
	local depth = S.CrosswalkWidth
	local crossF: number? = nil
	local line = if walk and paint then curbLine(ap, c) else nil
	-- (from a little off the curb to a little off the island, clear of a painted one's outline)
	local r0 = c.radius + 0.25
	local r1 = rIn - 0.25 - (if S.SlipIsland == "Painted" then S.LineWidth / 2 else 0)
	if line and #line >= 2 and len > depth + 1 and r1 - r0 > 1 then
		local k = 1 + (#line - 2) // 2
		local q = (line[k] + line[k + 1]) / 2
		local edge = (depth / 2 + 0.5) / len
		local f = math.clamp(((angleOf(q) - a0 + math.pi) % (2 * math.pi) - math.pi) / sweep, edge, 1 - edge)
		local t = along(f)
		crossF = f
		if S.CrosswalkStyle == "Lines" then
			local lw = S.LineWidth * 1.5
			for _, off in { -(depth - lw) / 2, (depth - lw) / 2 } do
				made += emitStrip(parent, paint, lift(at(f, r0) + t * off, 0), lift(at(f, r1) + t * off, 0), lw, MARK_H,
					MARK_TOP, "Crosswalk")
			end
		else
			local w, gap, span = S.StripeWidth, S.StripeGap, r1 - r0
			local count = math.max(1, math.floor((span + gap) / (w + gap)))
			local spread = if count > 1 then (span - w) / (count - 1) else 0
			for i = 0, count - 1 do
				local mid = at(f, r0 + (if count > 1 then w / 2 + i * spread else span / 2))
				made += emitStrip(parent, paint, lift(mid - t * depth / 2, 0), lift(mid + t * depth / 2, 0), w, MARK_H, MARK_TOP,
					"Crosswalk")
			end
		end
	end
	-- the yield line: short bars across the slip lane (from the island's curved side out to the curb), a little back up
	-- it from where the island ends by the other road, or just before the crosswalk (past it, where there's no room; clear
	-- of it by the curb, where the lane's shortest)
	local back = 1.7 / len
	local clear = (depth / 2 + 1.1) / (math.max(math.abs(sweep), 1e-3) * c.radius)
	local yieldF = if crossF then crossF - clear else 1 - back
	if crossF and yieldF < back then
		yieldF = crossF + clear
	end
	local span = shape.width
	if span > 2 and paint and yieldF >= 0 and yieldF <= 1 then
		local barW, gap = 1.2, 0.8
		local count = math.max(1, math.floor((span - 1) / (barW + gap)))
		local pad = (span - count * barW - (count - 1) * gap) / 2
		local t = along(yieldF)
		for k = 0, count - 1 do
			local mid = at(yieldF, c.radius + pad + k * (barW + gap) + barW / 2)
			made += emitStrip(parent, paint, lift(mid - t * 0.5, 0), lift(mid + t * 0.5, 0), barW, MARK_H, MARK_TOP, "Line")
		end
	end
	return made
end

-- How much further from a junction a road's edge barrier stops where one carries on round a corner's curb return (see
-- emitCorner, which lays that one along the curb, moved out to stand where the road's does), so the two meet: h = how far
-- out from the road's edge the barrier's line stands (toward a sidewalk's back), d = the road's heading there, join =
-- the curb return's run next to it, heading on the same way. Standing h round the inside of the return's turn by
-- angle t, the corner's barrier meets the road's h tan(t / 2) on from the curb's end (its line's own mitre lies there).
function Plan2.barrierSetback(h: number, d: any, join: any): number
	local a, b = Vector3.new(d.X, 0, d.Z), Vector3.new(join.X, 0, join.Z)
	if a.Magnitude < 1e-6 or b.Magnitude < 1e-6 then
		return 0
	end
	local c = math.clamp(a.Unit:Dot(b.Unit), -0.9, 1)
	return h * math.sqrt((1 - c) / (1 + c))
end

-- Whether an edge barrier runs round corner c of approach ap (see emitCorner), carrying on both roads': each has one on
-- the sides meeting there, both standing on sidewalks, or both at their edges with no sidewalk round it.
function Plan2.cornerBarrier(ap: any, c: any): boolean
	local other = if c.between then c.between.other else ap.major
	local mSide, oSide = c.mSide * ap.dirIn, if c.between then c.between.walkSide or 1 else ap.side
	return ap.minor.barrier[mSide] == true and other.barrier[oSide] == true
		and (ap.minor.sidewalk[mSide] == true) == (other.sidewalk[oSide] == true)
end

-- Whether turn lanes added for traffic moving dir (lanes = { left, right, keep, bike, slip } or nil; widen[side] = how far
-- the road widens each side, see junctionApproaches, laneW its lanes' width) lie past a bike lane on `side`: right turns
-- on the side that traffic keeps to, a one-way road's left turns on its left. That's a bike pocket: the bike lane stays
-- beside the lanes going on (see buildGenerated's lineShift), traffic weaving across it to the turn lane (see buildJoined).
-- Not right turns added where the bike lane design is Conventional, Separated or Protected Corner: they go inside the
-- bike lane, which stays by the curb, traffic turning across it at the corner - but for those going on round a slip
-- lane's island, which takes the curb.
function Plan2.bikePocket(lanes: any, widen: any, side: number, dir: number, laneW: number): boolean
	if not widen or (widen[side] or 0) <= 0.05 then
		return false
	end
	-- (a bike lane past an emergency lane moves out with the edge, the turn lanes inside it: see laneLayout)
	if S.BikeLanePosition == "Next To Sidewalk" and (if side > 0 then S.RightShoulder else S.LeftShoulder) then
		return false
	end
	local right = if lanes then lanes.right or 0 else math.round((widen[dir] or 0) / math.max(laneW, 1e-3))
	local left = if lanes then lanes.left or 0 else math.round((widen[-dir] or 0) / math.max(laneW, 1e-3))
	if side == dir then
		local curb = lanes ~= nil and not lanes.slip
			and (lanes.bike == "Conventional" or lanes.bike == "Separated" or lanes.bike == "Protected Corner")
		return right > 0 and not curb
	end
	return not S.TwoWay and left > 0
end

-- Whether turn lanes added for traffic moving dir on the road running through a junction (mb = { w, lanes }, see
-- roadJoins' majorBay) move a bike lane on `side` over there (with the lanes beside it, see buildGenerated's
-- lineShift): its crossing over a side road's mouth there curves from where it lies at the one side to the other's
-- (see buildJoined's Bike Crossings).
function Plan2.bikeShifted(mb: any, side: number, dir: number): boolean
	if not (mb and mb.w) then
		return false
	end
	-- (past an emergency lane, with the edge: wherever that side widens; and one staying by the curb past right turns
	-- added inside it, see Plan2.bikePocket)
	if S.BikeLanePosition == "Next To Sidewalk" and (if side > 0 then S.RightShoulder else S.LeftShoulder) then
		return (mb.w[side] or 0) > 0.05
	end
	if side == dir and (mb.w[side] or 0) > 0.05 and not Plan2.bikePocket(mb.lanes, mb.w, side, dir, 1) then
		return true
	end
	local lanes = mb.lanes
	if lanes and lanes.keep then
		return side == dir and (lanes.left or 0) > 0
	end
	return S.TwoWay and side ~= dir and (mb.w[side] or 0) > 0.05
end

-- A line guiding traffic through a junction on major road J (see buildJoined's guide lines): points about every two
-- studs along a smooth curve from p0 heading d0 to p1 heading d1 (flat unit directions), as a quarter circle runs
-- where the two headings cross ahead (control points 0.55 of the way to where they cross), else gently; on J's surface.
function Plan2.guideCurve(J: any, p0: any, d0: any, p1: any, d1: any): { any }
	local x0: any, x1: any = Vector3.new(p0.X, 0, p0.Z), Vector3.new(p1.X, 0, p1.Z)
	local w: any = x1 - x0
	local chord: number = w.Magnitude
	if chord < 0.5 then
		return {}
	end
	local k0: number, k1: number = 0.4 * chord, 0.4 * chord
	local cross: number = d0.X * d1.Z - d0.Z * d1.X
	if math.abs(cross) > 0.05 then
		local t: number = (w.X * d1.Z - w.Z * d1.X) / cross
		local u: number = (d0.X * w.Z - d0.Z * w.X) / cross
		if t > 0.5 and u > 0.5 then
			k0, k1 = 0.55 * t, 0.55 * u
		end
	end
	local c0: any, c1: any = x0 + d0 * k0, x1 - d1 * k1
	local n: number = math.clamp(math.ceil(chord / 2), 2, 200)
	local pts: { any } = {}
	for i = 0, n do
		local s, r = i / n, 1 - i / n
		local q: any = x0 * (r * r * r) + c0 * (3 * r * r * s) + c1 * (3 * r * s * s) + x1 * (s * s * s)
		pts[i + 1] = Vector3.new(q.X, surfaceHeight(J, q), q.Z)
	end
	return pts
end

-- Where the edge barrier carried round corner c of approach ap (see Plan2.cornerBarrier) can't follow its curb return:
-- the return (or none: a square corner) turning tighter than the barrier stands back from the curb (on a sidewalk, to its
-- back edge), its runs gone once each is shortened at both ends by that times the tangent of half the turn there. Then the
-- two roads' barriers run on to where their lines (each its road's own way out from its edge) cross, mitred into each
-- other there, and none goes round it: returns that point (in plan); else nil.
function Plan2.barrierFold(ap: any, c: any): any?
	local other = if c.between then c.between.other else ap.major
	local mSide, oSide = c.mSide * ap.dirIn, if c.between then c.between.walkSide or 1 else ap.side
	local function out(road: any, side: number): (number, number)
		local hi = if road.bt then road.bt.hi else 0
		return (if road.sidewalk[side] then road.sidewalkW or 0 else 0) - hi, hi
	end
	local hM, hiM = out(ap.minor, mSide)
	local hJ = out(other, oSide)
	local dM, dJ = flatUnit(c.dirM), flatUnit(c.dirJ)
	if dM.Magnitude < 0.5 or dJ.Magnitude < 0.5 then
		return nil
	end
	local folds = not c.arc or #c.arc < 2
	if not folds then
		-- (inside its turn, the runs of a line `back` out from the curb, round from the minor's edge to the major's)
		local back = hM + hiM
		local pts = c.arc
		local heads: { any } = { -dM }
		for k = 1, #pts - 1 do
			local v = flatUnit(pts[k + 1] - pts[k])
			table.insert(heads, if v.Magnitude > 0.5 then v else heads[#heads])
		end
		table.insert(heads, dJ)
		local function halfTan(a: any, b: any): number
			local cosT = math.clamp(a:Dot(b), -1, 1)
			return math.tan(math.acos(cosT) / 2)
		end
		for k = 1, #pts - 1 do
			local len = Vector3.new(pts[k + 1].X - pts[k].X, 0, pts[k + 1].Z - pts[k].Z).Magnitude
			if len - back * (halfTan(heads[k], heads[k + 1]) + halfTan(heads[k + 1], heads[k + 2])) < 0.05 then
				folds = true
				break
			end
		end
	end
	if not folds then
		return nil
	end
	-- each line: its road's edge (through the corner, c.x) moved out, toward the other road's way out from it
	local nM = flatUnit(dJ - dM * dJ:Dot(dM))
	local nJ = flatUnit(dM - dJ * dM:Dot(dJ))
	if nM.Magnitude < 0.5 or nJ.Magnitude < 0.5 then
		return nil
	end
	local R = nJ * hJ - nM * hM
	local cross = dM.X * dJ.Z - dM.Z * dJ.X
	if math.abs(cross) < 1e-3 then
		return nil
	end
	local u = (R.X * -dJ.Z - R.Z * -dJ.X) / (dM.X * -dJ.Z - dM.Z * -dJ.X)
	return Vector3.new(c.x.X, 0, c.x.Z) + nM * hM + dM * u
end

-- The tactile pad on a Detailed sidewalk's curb ramp (see Plan2.cornerRamp, Plan2.walkRamp: slope, its run L long and Dr
-- deep, top high): lying on the slope from just behind the curb, up to 2 studs up it, and rows of low domes on it 0.6
-- apart where it has them (those keep says, by where each stands). Returns the part count.
function Plan2.rampPad(parent: any, ramp: any, slope: any, L: number, Dr: number, top: number, keep: (any) -> boolean): number
	-- (in the slope's frame: z across, from the curb)
	local hyp = math.sqrt(top * top + Dr * Dr)
	local tSlope, nSlope = Vector3.new(0, top, Dr) / hyp, Vector3.new(0, Dr, -top) / hyp
	local P, Lp = math.min(2, Dr * 0.5), L - 0.6
	local z = -Dr / 2 + 0.3 + P / 2
	local onSlope = Vector3.new(0, -top / 2 + top * (z + Dr / 2) / Dr, z)
	local thick = 0.04
	local padCf = slope.CFrame * CFrame.fromMatrix(onSlope + nSlope * (thick / 2 + 0.005), Vector3.xAxis, nSlope, tSlope)
	if Lp < 0.3 then
		return 0
	end
	local pad = ramp.pad:Clone()
	pad.Size = Vector3.new(Lp, thick, P * hyp / Dr)
	pad.CFrame = padCf
	pad.Parent = parent
	local made = 1
	if ramp.dome then
		local cols, rows = math.max(1, math.floor(Lp / 0.6)), math.max(1, math.floor(P * hyp / Dr / 0.6))
		for i = 0, cols - 1 do
			for k = 0, rows - 1 do
				local at = Vector3.new((i - (cols - 1) / 2) * 0.6, thick / 2 + 0.04, (k - (rows - 1) / 2) * 0.6)
				-- (its axis, X, square to the pad)
				local domeCf = padCf * CFrame.fromMatrix(at, Vector3.yAxis, Vector3.zAxis)
				if keep(domeCf.Position) then
					local dome = ramp.dome:Clone()
					dome.Size = Vector3.new(0.08, 0.3, 0.3)
					dome.CFrame = domeCf
					dome.Parent = parent
					made += 1
				end
			end
		end
	end
	return made
end

-- A Detailed sidewalk's ramp at a corner (see sidewalkTemplate, emitCorner): on the curb return's run m (the curb from
-- line[m] to line[m + 1]) a ramp down to the road, sloping up from the curb to the sidewalk's top Dr in from it, a landing
-- level with the sidewalk behind it out to the sidewalk's back, a block under them and a tactile pad on its foot (domes
-- on that, or a bumpy plate); and either side, where the return turns in from the run before it or on into the one after
-- it, a flare down to the ramp's end: a wedge along that run, its high side square across it where the sidewalk along it
-- now stops, its low side at the ramp's end, the two slopes meeting along the line from the ramp's foot there up to its
-- top (with the run turning by t, the wedge Dr sin t along the run and Dr cos t deep; its other half under the ramp), so
-- nothing stands over the ramp: no step beside it. Dr: half the sidewalk's width (the landing then covers all the flares
-- leave), less where the runs either side are short or the run itself is, and clear of what stands on its back (keep: an
-- edge barrier's width). The sidewalk either side is laid as emitCorner lays the rest (joins, mirror: its); o: the
-- return's centre. Returns the part count, or nil where there's no room for a ramp.
function Plan2.cornerRamp(parent: any, tpl: any, line: { any }, m: number, o: any, joins: any, mirror: boolean, keep: number): number?
	local ramp = tpl.ramp
	local A, B = line[m], line[m + 1]
	local a = Vector3.new(B.X - A.X, 0, B.Z - A.Z)
	local L = a.Magnitude
	if L < 0.5 then
		return nil
	end
	a /= L
	local n = Vector3.new(-a.Z, 0, a.X)
	-- (toward the sidewalk: the curb return's centre)
	if (o - A):Dot(n) < 0 then
		n = -n
	end
	local up, w, h = Vector3.yAxis, ramp.w, ramp.h
	local top = h + 0.01
	-- the runs either side (-1: the one before, from line[m - 1]; 1: the one after, on to line[m + 2]) where they turn in
	-- toward the sidewalk: the way along each away from the ramp, its plan length, the sine and cosine of the turn
	local flares: any = {}
	for _, s in { -1, 1 } do
		local near, far = if s < 0 then A else B, line[if s < 0 then m - 1 else m + 2]
		if far then
			local v = Vector3.new(far.X - near.X, 0, far.Z - near.Z)
			local len = v.Magnitude
			if len > 0.2 then
				local away = v / len
				local sinT, cosT = away:Dot(n), s * away:Dot(a)
				if sinT > 0.05 and cosT > 0.05 then
					flares[s] = { near = near, far = far, away = away, len = len, sin = sinT, cos = cosT }
				end
			end
		end
	end
	local Dr, tans = math.min(w / 2, w - keep - 0.25), 0
	for _, f in flares do
		Dr = math.min(Dr, (f.len - 0.05) / f.sin)
		tans += f.sin / f.cos
	end
	if tans > 0 then
		Dr = math.min(Dr, 0.95 * L / tans)
	end
	if Dr < 0.5 then
		return nil
	end
	local made = 0
	local base, xAxis = Vector3.new(A.X, (A.Y + B.Y) / 2, A.Z), up:Cross(n)
	-- a copy of proto spanning x0..x1 along the run (from line[m]), z0..z1 in from the curb and y0..y1 up from it
	local function block(proto: any, name: string, x0: number, x1: number, z0: number, z1: number, y0: number, y1: number): any
		local p = proto:Clone()
		p.Name = name
		p.Size = Vector3.new(x1 - x0, y1 - y0, z1 - z0)
		p.CFrame = CFrame.fromMatrix(base + a * ((x0 + x1) / 2) + n * ((z0 + z1) / 2) + up * ((y0 + y1) / 2), xAxis, up, n)
		p.Parent = parent
		made += 1
		return p
	end
	-- (a WedgePart's high side is its +Z, toward the back here; its low side on the curb)
	local slope = block(ramp.slope, "CurbRamp", 0, L, 0, Dr, 0, top)
	-- the flares, each where the sidewalk along its run now stops (cut), and how far they reach along the curb
	local reach = { [-1] = 0, [1] = 0 }
	for s, f in flares do
		local F, V = Dr * f.sin, Dr * f.cos
		local nN = Vector3.new(-f.away.Z, 0, f.away.X)
		if nN:Dot(n) < 0 then
			nN = -nN
		end
		local flare = ramp.slope:Clone()
		-- (its bottom a hair under the ramp's, the two not in one plane where it reaches under the ramp)
		flare.Size = Vector3.new(V, top + 0.005, F)
		flare.CFrame = CFrame.fromMatrix(Vector3.new(f.near.X, base.Y, f.near.Z) + f.away * (F / 2) + nN * (V / 2)
			+ up * ((top - 0.005) / 2), up:Cross(f.away), up, f.away)
		flare.Parent = parent
		made += 1
		f.cut = f.near:Lerp(f.far, F / f.len)
		reach[s] = F * f.cos
	end
	-- under the ramp and the flares (out past the curb under the road's pavement there), and the landing (the flares'
	-- runs behind them too: as far along as those reach, from the ramp's end)
	local dh = math.max(ramp.down - 0.01, 0.02)
	block(ramp.under, "CurbRamp", -reach[-1], L + reach[1], 0, Dr, -0.01 - dh, -0.01)
	local lo = math.min(0, if flares[1] then L - w * flares[1].sin else 0)
	local hi = math.max(L, if flares[-1] then w * flares[-1].sin else L)
	block(ramp.under, "Sidewalk", lo, hi, Dr, w, 0.0075 - ramp.down, h + 0.0075)
	if ramp.pad then
		-- (domes clear of the sidewalk on a side with no flare: which, ending square to its own way, stands over the ramp's
		-- end where the return turns; under it they'd only be more parts)
		local dA = if flares[-1] then nil elseif m > 1 then line[m] - line[m - 1] else joins.start
		local dB = if flares[1] then nil elseif m + 2 <= #line then line[m + 2] - line[m + 1] else joins.finish
		local function clear(q: any, from: any, dir: any?, sign: number): boolean
			return dir == nil or sign * Vector3.new(q.X - from.X, 0, q.Z - from.Z):Dot(Vector3.new(dir.X, 0, dir.Z).Unit) >= 0.15
		end
		made += Plan2.rampPad(parent, ramp, slope, L, Dr, top, function(q: any): boolean
			return clear(q, A, dA, 1) and clear(q, B, dB, -1)
		end)
	end
	-- the sidewalk either side, open at the ramp, or where a flare takes over, running right to it (the second half a level
	-- step over the first, so where they overlap round the return's centre, none lies in one plane with the other)
	local left, right = flares[-1], flares[1]
	local before = table.move(line, 1, if left then m - 1 else m, 1, {})
	if left then
		table.insert(before, left.cut)
	end
	local after = if right then { right.cut } else {}
	table.move(line, if right then m + 2 else m + 1, #line, #after + 1, after)
	if #before >= 2 then
		made += emitBarrier(parent, tpl, before, table.create(#before, 0), false, mirror,
			{ start = joins.start, flushFinish = left ~= nil }, 0.01)
	end
	if #after >= 2 then
		made += emitBarrier(parent, tpl, after, table.create(#after, 0), false, mirror,
			{ finish = joins.finish, flushStart = right ~= nil }, 0.0125)
	end
	return made
end

-- Where a Detailed sidewalk's ramp goes for a crosswalk across b0..b1 along a road (see Plan2.walkRamp, buildJoined): the
-- ramp over r0..r1 and its flares F long either side, a little in from the crosswalk's sides; nil where it's too narrow.
function Plan2.rampSpan(b0: number, b1: number): (number?, number?, number?)
	local room = b1 - b0 - 1
	if room < 2 then
		return nil, nil, nil
	end
	local F = math.min(1.5, (room - 1) / 2)
	return b0 + 0.5 + F, b1 - 0.5 - F, F
end

-- How deep a Detailed sidewalk's ramp (tpl.ramp, see sidewalkTemplate) reaches in from the curb: half the sidewalk's width,
-- clear of what stands on its back (keep: an edge barrier's width).
function Plan2.rampDepth(ramp: any, keep: number): number
	return math.min(ramp.w / 2, ramp.w - keep - 0.25)
end

-- A Detailed sidewalk's ramp where a crosswalk meets it (see sidewalkTemplate, buildJoined), on a straight curb from A to
-- B (at the road's surface; n the way in from the curb), the sidewalk either side stopping square F further out: as
-- Plan2.cornerRamp lays one on a corner, a ramp down to the road sloping up from the curb to the sidewalk's top Dr in
-- (Plan2.rampDepth), the landing behind it level with the sidewalk out to its back, a block under them and the tactile
-- pad (Plan2.rampPad); and either side a flare along the curb: a sloping triangle from the curb F out at the sidewalk's
-- top down to the ramp's foot and up to its top corner, and a level one filling in to the sidewalk's square end behind
-- it. Returns the part count, or nil where there's no room.
function Plan2.walkRamp(parent: any, tpl: any, A: any, B: any, n: any, F: number, keep: number): number?
	local ramp = tpl.ramp
	local a = Vector3.new(B.X - A.X, 0, B.Z - A.Z)
	local L, Dr = a.Magnitude, Plan2.rampDepth(ramp, keep)
	if L < 0.5 or Dr < 0.5 then
		return nil
	end
	a /= L
	n = Vector3.new(n.X, 0, n.Z).Unit
	local up, h = Vector3.yAxis, ramp.h
	local top = h + 0.01
	local made = 0
	local base, xAxis = Vector3.new(A.X, (A.Y + B.Y) / 2, A.Z), up:Cross(n)
	-- a copy of proto spanning x0..x1 along the curb (from A), z0..z1 in from it and y0..y1 up from it
	local function block(proto: any, name: string, x0: number, x1: number, z0: number, z1: number, y0: number, y1: number): any
		local p = proto:Clone()
		p.Name = name
		p.Size = Vector3.new(x1 - x0, y1 - y0, z1 - z0)
		p.CFrame = CFrame.fromMatrix(base + a * ((x0 + x1) / 2) + n * ((z0 + z1) / 2) + up * ((y0 + y1) / 2), xAxis, up, n)
		p.Parent = parent
		made += 1
		return p
	end
	-- (a WedgePart's high side is its +Z, toward the back here; its low side on the curb)
	local slope = block(ramp.slope, "CurbRamp", 0, L, 0, Dr, 0, top)
	for _, s in { -1, 1 } do
		local foot = base + a * (if s < 0 then 0 else L)
		local out, corner = foot + a * (s * F) + up * top, foot + n * Dr + up * top
		made += emitTriangle(parent, ramp.slope, out, foot, corner, top + 0.01, "CurbRamp")
		-- (its bottom a hair over the block's under them, the two not in one plane)
		made += emitRightWedge(parent, ramp.slope, out + n * Dr, out, corner, top + ramp.down - 0.02, "CurbRamp")
	end
	local dh = math.max(ramp.down - 0.01, 0.02)
	block(ramp.under, "CurbRamp", -F, L + F, 0, Dr, -0.01 - dh, -0.01)
	block(ramp.under, "Sidewalk", -F, L + F, Dr, ramp.w, 0.0075 - ramp.down, h + 0.0075)
	if ramp.pad then
		made += Plan2.rampPad(parent, ramp, slope, L, Dr, top, function(): boolean
			return true
		end)
	end
	return made
end

-- Fills corner c of approach ap: pavement out to its curb return (c.fill) and, where a sidewalk runs round it, the
-- sidewalk along the curb, carrying on from either road's (a corner between two roads stopping side by side is laid by
-- one of them, c.between.own), with an edge barrier carried on round it where both roads have one there (see
-- Plan2.cornerBarrier). A Detailed sidewalk's ramp at its middle, unless walked (one where the minor road's crosswalk
-- meets it past the corner instead, see Plan2.walkRamp). Returns the part count.
local function emitCorner(parent: any, src: any, ap: any, c: any, thickness: number, walked: boolean?): number
	local line = curbLine(ap, c)
	if not line or (c.between and not c.between.own) then
		return 0
	end
	local J = ap.major
	local made = emitJunctionFill(parent, src.wedge, ap, c.fill or {}, thickness, "Road")
	local function onJ(q: any): any
		return Vector3.new(q.X, surfaceHeight(J, q), q.Z)
	end
	local walk = cornerWalk(ap, c)
	-- the barrier: on the sidewalk's back edge (or along the curb on the pavement, with no sidewalk round it) as the roads'
	-- stand on theirs, its runs those of the sidewalk under it, a hair over theirs (as the sidewalk is), mitred into them
	local bt, keep = src.barrier, 0
	if bt and Plan2.cornerBarrier(ap, c) and not Plan2.barrierFold(ap, c) then
		local shift = (if walk then S.SidewalkWidth else 0) - bt.hi
		local moved = table.clone(bt)
		moved.strips, moved.repeats = table.clone(bt.strips), table.clone(bt.repeats)
		for k, st in bt.strips do
			local s2 = table.clone(st)
			s2.x, s2.lo, s2.hi = st.x + shift, (st.lo or bt.lo) + shift, (st.hi or bt.hi) + shift
			moved.strips[k] = s2
		end
		for k, rp in bt.repeats do
			local r2 = table.clone(rp)
			r2.x = rp.x + shift
			moved.repeats[k] = r2
		end
		moved.lo, moved.hi = bt.lo + shift, bt.hi + shift
		local raise = Vector3.new(0, if walk then S.CurbHeight else 0, 0)
		local pts = table.create(#line)
		for k, q in line do
			pts[k] = q + raise
		end
		local d = line[2] - line[1]
		made += emitBarrier(parent, moved, pts, table.create(#pts, 0), false, (c.o - line[1]):Dot(Vector3.new(-d.Z, 0, d.X)) < 0, {
			start = (line[1] - onJ(c.tM + c.dirM)).Unit, finish = (onJ(c.tJ + c.dirJ) - line[#line]).Unit,
		}, 0.01)
		keep = if walk then bt.width else 0
	end
	if walk then
		local own = ap.minor.sidewalk[c.mSide * ap.dirIn]
		local beyond = if c.between then c.between.other else J
		-- (that road's sidewalk, or a template road's verge, that side: see TemplateRoad.walk)
		local tpl = if own
			then TemplateRoad.walk(ap.minor, c.mSide * ap.dirIn)
			else TemplateRoad.walk(beyond, if c.between then c.between.walkSide or 1 else ap.side)
		-- (carrying a template road's verge on, it runs on straight along that road's edge a little way first, or after:
		-- the verge stops square there, see TemplateRoad.LEAD, so its turn's mitres all lie within this)
		local leadIn = own and ap.minor.verge ~= nil
		local leadOut = if c.between then c.between.walk and c.between.other.verge ~= nil else J.verge ~= nil and J.sidewalk[ap.side]
		if leadIn then
			table.insert(line, 1, onJ(c.tM + c.dirM * TemplateRoad.LEAD))
		end
		if leadOut then
			table.insert(line, onJ(c.tJ + c.dirJ * TemplateRoad.LEAD))
		end
		local d = line[2] - line[1]
		local mirror = (c.o - line[1]):Dot(Vector3.new(-d.Z, 0, d.X)) < 0
		local joins: any = {}
		if own then
			-- coming along the minor road's edge
			joins.start = (line[1] - onJ(c.tM + c.dirM * (1 + (if leadIn then TemplateRoad.LEAD else 0)))).Unit
		end
		if (if c.between then c.between.walk else J.sidewalk[ap.side]) then
			joins.finish = (onJ(c.tJ + c.dirJ * (1 + (if leadOut then TemplateRoad.LEAD else 0))) - line[#line]).Unit
		end
		-- Detailed sidewalks (see sidewalkTemplate): the curb return's middle run a ramp down to the road
		local first, last = if leadIn then 2 else 1, #line - (if leadOut then 1 else 0)
		if tpl.ramp and last > first and not walked then
			local done = Plan2.cornerRamp(parent, tpl, line, first + (last - first - 1) // 2, c.o, joins, mirror, keep)
			if done then
				return made + done
			end
		end
		-- raised a hair over the sidewalks it carries on from, so their joints never lie in one plane
		made += emitBarrier(parent, tpl, line, table.create(#line, 0), false, mirror, joins, 0.01)
	end
	return made
end

-- The Platform under corner c of approach ap (the minor road's, pf = its makers, see prepareSources): the corner's
-- pavement again, lowered by its thickness (as emitPlatform lays it under the road's own pieces), and a strip out from
-- the curb under the sidewalk round it and the overhang (a hair in from the sidewalks' platforms beside it, which it
-- runs into, so their sides don't lie in one plane). Their bottoms clear the roads' (the major's at 0, the minor's
-- 0.05 up): the pavement's 0.1 up, the strip's 0.15. Returns the part count.
local function emitCornerPlatform(parent: any, pf: any, ap: any, c: any, thickness: number): number
	local line = curbLine(ap, c)
	if not line or (c.between and not c.between.own) then
		return 0
	end
	local J = ap.major
	local depth = math.max(S.PlatformDepth, 0.05)
	local made = emitJunctionFill(parent, pf.part("Wedge"), ap, c.fill or {}, thickness, "Platform", true,
		math.max(depth - 0.1, 0.05))
	local walk = 0
	if cornerWalk(ap, c) then
		local own = ap.minor.sidewalk[c.mSide * ap.dirIn]
		walk = if own
			then TemplateRoad.walkWidth(ap.minor, c.mSide * ap.dirIn)
			else TemplateRoad.walkWidth(if c.between then c.between.other else J, if c.between then c.between.walkSide or 1 else ap.side)
	end
	local w = walk + (if math.abs(S.PlatformOverhang) < 0.05 then -0.05 else S.PlatformOverhang) - 0.02
	if w > 0.05 then
		local d = line[2] - line[1]
		local mirror = (c.o - line[1]):Dot(Vector3.new(-d.Z, 0, d.X)) < 0
		made += emitBarrier(parent, pf.edge(w, platformRise(pf, 0.15)), line, table.create(#line, 0), false, mirror, nil, 0.15)
	end
	return made
end

-- Builds road ctx (its settings in force, src from prepareSources) where it meets other roads (joins, see roadJoins).
-- As the minor road: the stretches between the junctions it stops at, each ending on the major road's edge with its
-- corners, crosswalk and stop line. As the major road: its edge (line, barrier, emergency lane, sidewalk) open over
-- each mouth, its lines across the junction, and crosswalks and stop lines on its legs. openings = its ramp openings
-- (see buildGenerated). Returns the model and part counts.
local function buildJoined(ctx: any, src: any, openings: any, joins: any): (any, any)
	local model = Instance.new("Model")
	model.Name = "Road"
	-- (crowded: stretches left out, between junctions too close together for the straight runs into them)
	local stats: any = {
		surface = 0, corner = 0, marking = 0, barrier = 0, shoulder = 0, sidewalk = 0, platform = 0, junction = 0, crowded = 0,
		bike = 0,
	}
	local total, closed = ctx.hp.total, ctx.hp.closed
	local cwDepth, stopDepth = S.CrosswalkWidth, S.StopLineGap + S.StopLineWidth
	-- (the lanes across the road, as buildGenerated lays them out)
	local endLayout = laneLayout(src.barrier and src.barrier.width)
	-- (the ranges restyling a bike lane's line on `side` with its paint: beside the edge line, that line's (lineRanges)
	-- and the paint's (bikeRanges); past an emergency lane its own line goes with its paint, see buildGenerated)
	local function bikeFields(side: number): { string }
		return if endLayout.spans[side].out then { "bikeRanges" } else { "lineRanges", "bikeRanges" }
	end
	-- A bike pocket's weave on `side` (see Plan2.bikePocket), from s0 (where the bay begins to widen) to s1 (at its full
	-- width): its line and paint in short dashes there, and the line past it the bay's line beside it carries on in (see
	-- buildGenerated's bikePast), dashed from where the road's edge has moved out from beside the lane far enough to clear
	-- it (by w there, the lane by laneBy, alike along the taper), solid on from s1 to solidTo where the bay's starts later.
	local function pocketWeave(o: any, side: number, s0: number, s1: number, w: number, laneBy: number, solidTo: number?)
		for _, field in { "lineRanges", "bikeRanges", "bikePast" } do
			o[field][side] = o[field][side] or {}
			table.insert(o[field][side], { math.min(s0, s1), math.max(s0, s1), "Dotted" })
		end
		local _, outer = shoulderSpan(endLayout, side, true)
		local grow, need = w - side * laneBy, (outer or 0) + S.LineWidth + 0.5 - ctx.W / 2
		local f = if need <= 0 then 0 elseif grow > 0.05 then math.min(need / grow, 1) else 1
		local from = s0 + (s1 - s0) * f
		if f > 0 then
			table.insert(o.bikePast[side], { math.min(s0, from), math.max(s0, from), "Gap" })
		end
		if solidTo and math.abs(solidTo - s1) > 0.05 then
			table.insert(o.bikePast[side], { math.min(s1, solidTo), math.max(s1, solidTo), "Solid" })
		end
	end
	-- A mixing zone on `side` (an approach's Mixing Zone design, see roadJoins' turnOf) where a pocket's weave would be
	-- (s0..s1, see pocketWeave): the bike lane merges into the right turn lane instead, its line and paint in short dashes
	-- over the weave, its paint ending there and no line past it on to sEnd (the stop line): the bike lane and the turn
	-- lane beside it one lane from there, shared with bikes, a shared-lane mark in it every 40 studs or so.
	local function mixingZone(o: any, side: number, s0: number, s1: number, sEnd: number)
		for _, field in bikeFields(side) do
			o[field][side] = o[field][side] or {}
			table.insert(o[field][side], { math.min(s0, s1), math.max(s0, s1), "Dotted" })
		end
		o.bikeRanges[side] = o.bikeRanges[side] or {}
		table.insert(o.bikeRanges[side], { math.min(s1, sEnd), math.max(s1, sEnd), "Gap" })
		o.bikePast[side] = o.bikePast[side] or {}
		table.insert(o.bikePast[side], { math.min(s0, sEnd), math.max(s0, sEnd), "Gap" })
		o.sharrows = o.sharrows or {}
		o.sharrows[side] = o.sharrows[side] or {}
		local len = math.abs(sEnd - s1)
		local count = math.max(1, math.floor(len / 40 + 0.5))
		for i = 1, (if len > 8 then count else 0) do
			table.insert(o.sharrows[side], { s = s1 + (sEnd - s1) * (i - 0.5) / count, shift = endLayout.laneW / 2 })
		end
	end
	-- A separator along the bike lane on `side` (an approach's Separated or Protected Corner design) from s0 to s1 (stretch
	-- distances, within 0..len), nose: a corner island's round end at s1 (see buildGenerated's separators).
	local function separator(o: any, side: number, s0: number, s1: number, len: number, nose: boolean)
		local lo, hi = math.max(math.min(s0, s1), 0), math.min(math.max(s0, s1), len)
		if hi - lo < 4 then
			return
		end
		o.separators = o.separators or {}
		o.separators[side] = o.separators[side] or {}
		local r: any = { lo, hi }
		if nose then
			if s1 >= s0 then
				r.noseHi = s1 <= len
			else
				r.noseLo = s1 >= 0
			end
		end
		table.insert(o.separators[side], r)
	end
	-- marks across the road (crosswalks, stop lines) stop a level step inside its edge lines, never lying over them (an
	-- edge line's runs take two heights round a bend, one of them theirs)
	local edgeClear = if S.EdgeLines then S.LineWidth / 2 + LEVEL_STEP else 0
	local markLo, markHi = -endLayout.innerL + edgeClear, endLayout.innerR - edgeClear
	-- At a slant (skew studs further along per stud right) the marks reach further back than their zone across a line's
	-- width: the outermost, a stop line or the crosswalk's bars, as a box turned along the slant, deeper along the road
	-- than it is wide; zebra stripes square across the road.
	local function reachPast(skew: number, cw: boolean, stop: boolean): number
		local slant = math.sqrt(1 + skew * skew) - 1
		return math.abs(skew) * S.LineWidth / 2
			+ (if stop then S.StopLineWidth / 2 * slant
				elseif not cw then 0
				elseif S.CrosswalkStyle == "Lines" then S.LineWidth * 0.75 * slant
				else math.abs(skew) * S.StripeWidth / 2)
	end
	local function wantCrosswalk(other: any): boolean
		if S.Crosswalks == "Always" then
			return true
		elseif S.Crosswalks == "Never" then
			return false
		end
		return (ctx.sidewalk[1] or ctx.sidewalk[-1] or other.sidewalk[1] or other.sidewalk[-1]) == true
	end
	-- every range in the road's own distances (see buildGenerated): its ramp openings, then its junctions'
	local all: any = {
		lineRanges = {}, barrierGaps = {}, shoulderGaps = {}, sidewalkGaps = {}, coreRanges = {}, medianGaps = {}, platformMouths = {},
		bikeRanges = {}, bikeOuter = {}, bikeLineGaps = {}, bikePast = {}, platformGaps = {},
	}
	-- (side roads' mouths its bike lane crosses moved over at either side, see the Bike Crossings at the end)
	local shiftedMouths: { any } = {}
	local function add(field: string, side: number?, range: any)
		local list = all[field]
		if side then
			list[side] = list[side] or {}
			list = list[side]
		end
		table.insert(list, range)
	end
	for _, field in { "lineRanges", "barrierGaps", "shoulderGaps", "sidewalkGaps", "bikeRanges", "bikePast", "platformGaps" } do
		for side, list in (openings and openings[field]) or {} do
			for _, r in list do
				add(field, side, r)
			end
		end
	end
	local function unwrap(s: number, near: number): number
		return if closed then near + ((s - near + total / 2) % total - total / 2) else s
	end
	-- Distance along this road of plan point q, by approach ap's major road (this one, or where it meets itself a stretch
	-- of it standing in for the pass carrying on, off its start: see roadJoins), near that junction.
	local function alongMajor(ap: any, q: any): number
		local J = ap.major
		local off = J.off or 0
		local near = ap.sJ + off
		return unwrap(J.hp.project(q).s + off, if closed then near % total else near)
	end

	-- as the major road
	local legs: { any } = {}
	local byJunction = {}
	for _, ap in joins.mouths do
		byJunction[ap.j] = byJunction[ap.j] or {}
		table.insert(byJunction[ap.j], ap)
	end
	for _, aps in byJunction do
		local lo, hi, other = math.huge, -math.huge, nil
		-- (the sides roads join this one on, here; those where its traffic turns off into a slip lane first; and those with
		-- a slip lane's island beside it)
		local mouthSides: { [number]: boolean } = {}
		local slipFirst: { [number]: boolean } = {}
		local slipSides: { [number]: boolean } = {}
		-- (each side's corners nearest the start and the end of the road: where the minor's edge meets the major's and its
		-- edge widened into a bay, if any, see approachCorners)
		local cutLo, cutHi = {}, {}
		for _, ap in aps do
			local ends = {}
			for _, c in ap.corners do
				-- (a curb return between two roads stopping here side by side doesn't meet this one's edge: their mouths
				-- part at the foot of where their edges meet, see roadJoins)
				table.insert(ends, { s = alongMajor(ap, if c.between then c.between.Q else c.tJ), c = c })
			end
			table.sort(ends, function(x, y)
				return x.s < y.s
			end)
			local mouth = { ends[1].s, ends[#ends].s, "Gap" }
			-- (overlapping the next one's there by a hair, so nothing's left between them)
			if ends[1].c.between then
				mouth[1] -= 0.01
			end
			if ends[#ends].c.between then
				mouth[2] += 0.01
			end
			for i, cut in { cutLo, cutHi } do
				local c = ends[if i == 1 then 1 else #ends].c
				local foot = if c.between then c.between.Q else nil
				-- (widened into a bay round a curve: from where the minor's edge crosses the major's own, see approachCorners)
				local from = if c.xBay and c.meet then c.meet.p else c.c
				cut[ap.side] = { alongMajor(ap, foot or from), alongMajor(ap, foot or c.xBay or c.x) }
			end
			-- Round a slip lane's corner (see Plan2.slipShape) the mouth reaches on out along its curb return: there the slip
			-- lane leaves this road or joins it, crossing its edge line and a bike lane (in short dashes there; not where
			-- turn lanes go on round the island past a bike pocket: quiet), then its island runs beside it (nothing crossing
			-- them), then the minor road's own mouth (inner). Turn lanes going on round it with no bike pocket leave the edge
			-- line out past them: as a plain mouth.
			local mbs = ap.j.majorBay or {}
			local inner = { mouth[1], mouth[2] }
			local slipped: { any } = {}
			-- (and where a slip lane's island lies along this road at either end of the mouth: { by the junction, far end })
			local islandAt: { [number]: any } = {}
			for i, en in { ends[1], ends[#ends] } do
				local c = en.c
				local shape = if c.slip and not c.between then Plan2.slipShape(ap, c) else nil
				local turning = shape ~= nil and c.slip == "major" and (c.turnW or 0) > 0.05
				local quiet = turning and ctx.bike[ap.side] == true and mbs[-c.sgn] ~= nil
					and Plan2.bikePocket(mbs[-c.sgn].lanes, mbs[-c.sgn].w, ap.side, -c.sgn, endLayout.laneW)
				local sK = if shape then alongMajor(ap, shape.outline[1]) else 0
				local sI = if shape then alongMajor(ap, (if c.slip == "minor" then shape.exit else shape.entry).p) else 0
				if shape and (sI - sK) * (en.s - sK) > 0 then
					islandAt[i] = { sK, sI }
				end
				if shape and (quiet or not turning) then
					-- (from the island's corner by the junction: the minor's own mouth, past turn lanes going on round it)
					if (sI - sK) * (en.s - sK) > 0 and math.abs(en.s - sK) > math.abs(sI - sK) then
						inner[i] = sK
						table.insert(slipped, {
							island = { math.min(sI, sK), math.max(sI, sK) }, open = { math.min(en.s, sI), math.max(en.s, sI) },
							quiet = quiet,
						})
					end
				end
			end
			-- (its edge line opens a level step wider, so its ends don't lie in the crosswalks')
			add("lineRanges", ap.side, { inner[1] - LEVEL_STEP, inner[2] + LEVEL_STEP, "Gap" })
			add("shoulderGaps", ap.side, mouth)
			for _, sl in slipped do
				slipSides[ap.side] = true
				if ctx.bike[ap.side] then
					-- (its paint goes with the emergency lane's gaps: painted on beside the island, and where the slip lane is)
					add("bikeRanges", ap.side, { sl.island[1], sl.island[2], "Solid" })
					add("bikeRanges", ap.side, { sl.open[1], sl.open[2], if sl.quiet then "Solid" else "Dotted" })
				end
				for _, field in (if sl.quiet then {} elseif ctx.bike[ap.side] then { "lineRanges", "bikeOuter" } else { "lineRanges" }) do
					add(field, ap.side, { sl.open[1], sl.open[2], "Dotted" })
				end
			end
			-- (a bike lane carries on across the mouth (Bike Crossings): its lines and paint in short dashes; where added
			-- turn lanes move it over at either side of the mouth, along a curve from the one to the other instead, see the
			-- Bike Crossings at the end)
			if ctx.bike[ap.side] and S.BikeCrossings then
				if Plan2.bikeShifted(mbs[1], ap.side, 1) or Plan2.bikeShifted(mbs[-1], ap.side, -1) then
					table.insert(shiftedMouths, { side = ap.side, s0 = inner[1], s1 = inner[2], mbs = mbs })
				else
					local fields = bikeFields(ap.side)
					table.insert(fields, "bikeOuter")
					for _, field in fields do
						add(field, ap.side, { inner[1], inner[2], "Dotted" })
					end
				end
			end
			mouthSides[ap.side] = true
			-- (traffic turning off into a slip lane before the junction doesn't cross a bike lane by the marks, see below)
			for _, c in ap.corners do
				if c.slip == "major" then
					slipFirst[ap.side] = true
				end
			end
			-- (its marks laid out round a slip lane's corner as round the plain one it stands for, see approachCorners)
			local m0 = if ends[1].c.markJ then alongMajor(ap, ends[1].c.markJ) else mouth[1]
			local m1 = if ends[#ends].c.markJ then alongMajor(ap, ends[#ends].c.markJ) else mouth[2]
			-- (but the crosswalk across this road there lands on the island: within its side along this road, half a stud in,
			-- as near where it would lie as fits, or across its middle on one too short; it lies from m0 / m1 out from the
			-- junction)
			if wantCrosswalk(ap.minor) then
				for i, isl in islandAt do
					local sK, sI = isl[1], isl[2]
					local away = if sI > sK then 1 else -1
					local near, far = sK + away * 0.5, sI - away * (0.5 + cwDepth)
					local fit = if away * (far - near) >= 0
						then math.clamp(if i == 1 then m0 else m1, math.min(near, far), math.max(near, far))
						else (sK + sI) / 2 - away * cwDepth / 2
					if i == 1 then
						m0 = fit
					else
						m1 = fit
					end
				end
			end
			-- the sidewalk runs on into each corner's curb return (and an edge barrier, where it runs on round it too, stopping
			-- where that one meets it: see Plan2.barrierSetback)
			local walkGap: any, barrierGap: any = table.clone(mouth), table.clone(mouth)
			for i, en in ends do
				local line = if not en.c.between then curbLine(ap, en.c) else nil
				-- (or, round a curb return too tight for it, on to where it meets the minor road's: see Plan2.barrierFold)
				local fold = if not en.c.between and ctx.bt and Plan2.cornerBarrier(ap, en.c) then Plan2.barrierFold(ap, en.c) else nil
				if fold then
					local key = if i == 1 then "joinLo" else "joinHi"
					barrierGap[key], barrierGap[key .. "At"] = if i == 1 then en.c.dirM else -en.c.dirM, { p = fold, d = en.c.dirJ }
				end
				if line and #line >= 2 then
					local k = #line
					local key = if i == 1 then "joinLo" else "joinHi"
					local join = if i == 1 then (line[k - 1] - line[k]).Unit else (line[k] - line[k - 1]).Unit
					if cornerWalk(ap, en.c) then
						walkGap[key], walkGap[key .. "At"] = join, { p = line[k], d = en.c.dirJ }
					end
					if ctx.bt and Plan2.cornerBarrier(ap, en.c) and not fold then
						barrierGap[key], barrierGap[key .. "At"] = join, { p = line[k], d = en.c.dirJ }
						local h = (if ctx.sidewalk[ap.side] then ctx.sidewalkW else 0) - ctx.bt.hi
						local back = Plan2.barrierSetback(h, if i == 1 then -en.c.dirJ else en.c.dirJ, join)
						if i == 1 then
							barrierGap[1] -= back
						else
							barrierGap[2] += back
						end
					end
				end
			end
			add("barrierGaps", ap.side, barrierGap)
			add("sidewalkGaps", ap.side, walkGap)
			-- (the minor road's platform ends on this edge: this one's reaches over to it, see emitPlatform)
			if ap.minor.platform then
				add("platformMouths", ap.side, mouth)
			end
			lo, hi, other = math.min(lo, m0), math.max(hi, m1), ap.minor
		end
		-- (round a roundabout traffic keeps going: no marks across it, its lines running on past each entry)
		if ctx.roundabout then
			continue
		end
		local cw, stop = wantCrosswalk(other), S.StopLines == "All Approaches"
		local zone = (if cw then cwDepth else 0) + (if stop then stopDepth else 0)
		-- Traffic coming up to a side road on its side turns across a bike lane there: the lane's line and paint in short
		-- dashes over Bike Dash Length before the junction's marks, so it moves over into it to turn (not where it turns from
		-- an added lane past the bike lane: a bike pocket, see bikePocket)
		for side in mouthSides do
			local dash = math.max(S.BikeDashLength, 0)
			local dir = if S.TwoWay then side else 1
			local mb = (aps[1].j.majorBay or {})[dir]
			-- (nor where its approach has a Protected Corner: traffic crosses it at the corner alone)
			local turn = ((aps[1].j.turn and aps[1].j.turn[aps[1].major.rec.id]) or {})[dir]
			if ctx.bike[side] and dash > 0.05 and not (mb and Plan2.bikePocket(mb.lanes, mb.w, side, dir, endLayout.laneW))
				and not (turn and turn.bike == "Protected Corner") and not (slipFirst[side] and dir == side)
			then
				local near = if dir > 0 then lo - zone - LEVEL_STEP else hi + zone + LEVEL_STEP
				for _, field in bikeFields(side) do
					add(field, side, { math.min(near, near - dir * dash), math.max(near, near - dir * dash), "Dotted" })
				end
			end
		end
		add("medianGaps", nil, { lo - zone, hi + zone, "Gap" })
		-- (its crosswalks run curb to curb: the edge lines and emergency lanes either side open over them and the stop lines -
		-- a stop line's depth only beside the lanes coming in there, everything carrying on from the crosswalk beside those
		-- leaving; round a slip lane's island, a bike lane's paint and outer line painted on beside it, see above, too)
		if cw then
			for _, side in { 1, -1 } do
				local dir = if S.TwoWay then side else 1
				local loDepth = if dir > 0 then zone else cwDepth
				local hiDepth = if dir < 0 then zone else cwDepth
				for _, field in (if slipSides[side] then { "lineRanges", "shoulderGaps", "bikeRanges", "bikeOuter" } else { "lineRanges", "shoulderGaps" }) do
					add(field, side, { lo - loDepth - LEVEL_STEP, lo + LEVEL_STEP, "Gap" })
					add(field, side, { hi - LEVEL_STEP, hi + hiDepth + LEVEL_STEP, "Gap" })
				end
			end
		elseif stop then
			-- (a bike lane's line opens where the stop line reaches across it, beside the lanes coming in: see marks; past
			-- an emergency lane, the stop line reaches across that too, and both lines open)
			for _, side in { 1, -1 } do
				if ctx.bike[side] then
					local dir = if S.TwoWay then side else 1
					local gap = if dir > 0
						then { lo - zone - LEVEL_STEP, lo + LEVEL_STEP, "Gap" }
						else { hi - LEVEL_STEP, hi + zone + LEVEL_STEP, "Gap" }
					add("lineRanges", side, gap)
					if endLayout.spans[side].out then
						add("bikeLineGaps", side, table.clone(gap))
					end
					if slipSides[side] then
						add("bikeOuter", side, table.clone(gap))
					end
				end
			end
		end
		-- the lines stop before each leg's marks, which lie across the road as it runs at the junction (see onSurface):
		-- round a bend that's at a slant to where it runs at their far side
		for _, leg in { { lo, hi, -1 }, { lo, hi, 1 } } do
			local edge = if leg[3] < 0 then lo else hi
			local _, atEdge = roadPoint(ctx, edge)
			local _, atFar = roadPoint(ctx, edge + leg[3] * zone)
			local r, d = Vector3.new(atEdge.r.X, 0, atEdge.r.Z), Vector3.new(atFar.d.X, 0, atFar.d.Z)
			local skew = if r.Magnitude > 1e-6 and d.Magnitude > 1e-6 then r.Unit:Dot(d.Unit) else 0
			local core: any = if leg[3] < 0 then { lo - zone, hi, "Gap" } else { lo, hi + zone, "Gap" }
			core.skew, core.spread = skew, reachPast(skew, cw, stop)
			add("coreRanges", nil, core)
		end
		-- (its turn lanes: this road's, or where it meets itself the pass carrying on's, see roadJoins)
		local j = aps[1].j
		table.insert(legs, {
			lo = lo, hi = hi, cw = cw, stop = stop, turn = j.turn and j.turn[aps[1].major.rec.id] or {}, bays = j.majorBay or {},
			cutLo = cutLo, cutHi = cutHi, aps = table.clone(aps), zone = zone,
		})
	end
	-- (where three or more roads cross at one spot, the junctions of those stopping at this one overlap: one leg either
	-- side of them all)
	table.sort(legs, function(x: any, y: any): boolean
		return x.lo < y.lo
	end)
	local merged: { any } = {}
	for _, leg in legs do
		local last = merged[#merged]
		if last and leg.lo <= last.hi + 1 then
			local turn, bays = {}, {}
			for _, dir in { 1, -1 } do
				turn[dir], bays[dir] = last.turn[dir] or leg.turn[dir], last.bays[dir] or leg.bays[dir]
			end
			for side, cut in leg.cutLo do
				local had = last.cutLo[side]
				if not had or math.min(cut[1], cut[2]) < math.min(had[1], had[2]) then
					last.cutLo[side] = cut
				end
			end
			for side, cut in leg.cutHi do
				local had = last.cutHi[side]
				if not had or math.max(cut[1], cut[2]) > math.max(had[1], had[2]) then
					last.cutHi[side] = cut
				end
			end
			last.lo, last.hi = math.min(last.lo, leg.lo), math.max(last.hi, leg.hi)
			last.cw, last.stop, last.turn, last.bays = last.cw or leg.cw, last.stop or leg.stop, turn, bays
			last.zone = math.max(last.zone, leg.zone)
			for _, a in leg.aps do
				table.insert(last.aps, a)
			end
		else
			table.insert(merged, leg)
		end
	end
	legs = merged
	-- (Detailed sidewalks' ramps where its legs' crosswalks meet them, either side, the sidewalk cut round each: see
	-- Plan2.walkRamp)
	local walkRamps: any = src.sidewalk and src.sidewalk.ramp
	for _, leg in legs do
		leg.ramps = {}
		for _, band in (if walkRamps and leg.cw then { { leg.lo - cwDepth, leg.lo, 1 }, { leg.hi, leg.hi + cwDepth, -1 } } else {}) do
			local r0, r1, F = Plan2.rampSpan(band[1], band[2])
			for _, side in (if r0 and r1 and F then { 1, -1 } else {}) do
				if ctx.sidewalk[side] then
					local keep = if ctx.barrier[side] and ctx.bt then ctx.bt.width else 0
					-- (stopping square either side: running straight on)
					local _, sg = roadPoint(ctx, ((r0 :: number) + (r1 :: number)) / 2)
					local a = flatUnit(sg.d)
					add("sidewalkGaps", side, {
						(r0 :: number) - (F :: number), (r1 :: number) + (F :: number), "Gap", joinLo = a, joinHi = a,
					})
					table.insert(leg.ramps, { r0 = r0, r1 = r1, F = F, side = side, keep = keep, dir = band[3] })
				end
			end
		end
	end
	-- Intersections too close together along it, the marks or curb returns of one reaching into another's (or a stretch
	-- between them left out, below): counted in stats.crowded, for the panel to say so. Each reaches from its ends back
	-- along the road over its crosswalk and stop line or its curb returns, whichever reach further.
	do
		local spans, spanOf = {}, {}
		for _, ap in joins.cuts do
			local reach = (if wantCrosswalk(ap.major) then cwDepth else 0) + (if S.StopLines ~= "None" then stopDepth else 0)
			for _, c in ap.corners do
				reach = math.max(reach, c.t + (c.back or 0))
			end
			local a, b = ap.cut, ap.cut - ap.dirIn * reach
			local span = spanOf[ap.j]
			if span then
				span[1], span[2] = math.min(span[1], a, b), math.max(span[2], a, b)
			else
				span = { math.min(a, b), math.max(a, b) }
				spanOf[ap.j] = span
				table.insert(spans, span)
			end
		end
		for _, leg in legs do
			local zone = (if leg.cw then cwDepth else 0) + (if leg.stop then stopDepth else 0)
			table.insert(spans, { leg.lo - zone, leg.hi + zone })
		end
		table.sort(spans, function(x: any, y: any): boolean
			return x[1] < y[1]
		end)
		local reached = -math.huge
		for _, span in spans do
			if span[1] < reached - 0.5 then
				stats.crowded += 1
			end
			reached = math.max(reached, span[2])
		end
	end

	-- marks on a stretch geo ({ pd, hp, W, across? }) at distance s along it (carried on straight past an open end: a
	-- junction's edge crossing at a slant lies past it on one side), `lateral` across (along geo.across where given: the
	-- marks at one junction lie across the road one way, never fanning out round a bend in it into one another)
	local function onSurface(geo: any, s: number, lateral: number): any
		local p, sg = roadPoint(geo, s)
		local q = p + (geo.across or sg.r) * lateral
		return Vector3.new(q.X, surfaceHeight(geo, q), q.Z)
	end
	-- geo with its marks across the road as it lies at s
	local function acrossAt(geo: any, s: number): any
		local _, sg = roadPoint(geo, s)
		local r = Vector3.new(sg.r.X, 0, sg.r.Z)
		return { pd = geo.pd, hp = geo.hp, W = geo.W, across = if r.Magnitude > 1e-6 then r.Unit else nil }
	end
	-- the surface's normal there (a marking lies on it, banked where it slopes across)
	local function normalAt(geo: any, s: number, lateral: number): any
		local across = onSurface(geo, s, lateral + 0.5) - onSurface(geo, s, lateral - 0.5)
		local along = onSurface(geo, s + 0.5, lateral) - onSurface(geo, s - 0.5, lateral)
		local n = across:Cross(along)
		if n.Y < 0 then
			n = -n
		end
		return if n.Magnitude > 1e-9 then n.Unit else Vector3.yAxis
	end
	-- How far a box from a to b (on the surface), width wide, strays past markLo at its a end and past markHi at its b end
	-- the road's own way across (round a bend, or turned along a slant, its corners can): what to take off each end.
	local function strays(geo: any, a: any, b: any, width: number): (number, number)
		local axis = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		if axis.Magnitude < 1e-6 then
			return 0, 0
		end
		local n = Vector3.new(-axis.Z, 0, axis.X).Unit * (width / 2)
		local lo, hi = math.huge, -math.huge
		for _, q in { a + n, a - n, b + n, b - n } do
			local l = geo.hp.project(q).lateral
			lo, hi = math.min(lo, l), math.max(hi, l)
		end
		return math.max(markLo - lo, 0), math.max(hi - markHi, 0)
	end
	-- a bar across the road from l0 to l1, depth along it, centred at s (where a junction's edge crosses at a slant,
	-- skew studs further along per stud right), following the surface across
	local function bar(geo: any, s: number, depth: number, l0: number, l1: number, name: string, skew: number?): number
		l0, l1 = math.max(l0, markLo), math.min(l1, markHi)
		local k = skew or 0
		for _ = 1, 2 do
			local cut0, cut1 = strays(geo, onSurface(geo, s + k * l0, l0), onSurface(geo, s + k * l1, l1), depth)
			l0, l1 = l0 + cut0, l1 - cut1
		end
		if l1 - l0 < 0.05 then
			return 0
		end
		local a, b = onSurface(geo, s + k * l0, l0), onSurface(geo, s + k * l1, l1)
		local mid = (l0 + l1) / 2
		return emitStrip(model, src.white, a, b, depth, MARK_H, MARK_TOP, name, normalAt(geo, s + k * mid, mid))
	end
	local function crosswalk(geo: any, s0: number, s1: number, l0: number, l1: number, skew: number?): number
		local slant = skew or 0
		if S.CrosswalkStyle == "Lines" then
			local depth = S.LineWidth * 1.5
			return bar(geo, s0 + depth / 2, depth, l0, l1, "Crosswalk", slant)
				+ bar(geo, s1 - depth / 2, depth, l0, l1, "Crosswalk", slant)
		end
		local w, gap, width = S.StripeWidth, S.StripeGap, l1 - l0
		-- (spaced to fill it, the outermost at its ends: as many as keep the gaps nearest Stripe Gap)
		local count = math.max(1, math.floor((width + gap) / (w + gap)))
		if count >= 1 and (width - (count + 1) * w) / count > 0 then
			local over, under = (width - count * w) / math.max(count - 1, 1), (width - (count + 1) * w) / count
			if count == 1 or math.abs(under - gap) < math.abs(over - gap) then
				count += 1
			end
		end
		if count > 1 then
			gap = (width - count * w) / (count - 1)
		end
		local start = l0 + (width - (count * w + (count - 1) * gap)) / 2 + w / 2
		local made = 0
		for k = 0, count - 1 do
			local lo, hi = math.max(start + k * (w + gap) - w / 2, markLo), math.min(start + k * (w + gap) + w / 2, markHi)
			-- (kept inside the edge lines all along, a straight stripe round a bend)
			for _ = 1, 2 do
				local l = (lo + hi) / 2
				if hi - lo <= 0.05 then
					break
				end
				local a, b = onSurface(geo, s0 + slant * l, l), onSurface(geo, s1 + slant * l, l)
				local axis = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
				local side = if axis.Magnitude > 1e-6 then Vector3.new(-axis.Z, 0, axis.X).Unit * ((hi - lo) / 2) else Vector3.zero
				-- (along both its sides: a bend in the road under it lies between its ends)
				local least, most = math.huge, -math.huge
				for t = 0, 1, 0.125 do
					for _, q in { a:Lerp(b, t) + side, a:Lerp(b, t) - side } do
						local at = geo.hp.project(q).lateral
						least, most = math.min(least, at), math.max(most, at)
					end
				end
				lo, hi = lo + math.max(markLo - least, 0), hi - math.max(most - markHi, 0)
			end
			if hi - lo > 0.05 then
				local l = (lo + hi) / 2
				made += emitStrip(model, src.white, onSurface(geo, s0 + slant * l, l), onSurface(geo, s1 + slant * l, l), hi - lo,
					MARK_H, MARK_TOP, "Crosswalk", normalAt(geo, (s0 + s1) / 2 + slant * l, l))
			end
		end
		return made
	end
	-- the lanes traffic coming in moving `dir` along the road (1: forward) uses, across, or nil if none comes that way
	local function arriving(layout: any, dir: number): (number?, number?)
		if not S.TwoWay then
			if dir > 0 then
				return -layout.innerL, layout.innerR
			end
			return nil, nil
		end
		if dir > 0 then
			return layout.center + layout.median, layout.innerR
		end
		return -layout.innerL, layout.center - layout.median
	end
	-- Turn lanes on the approach where traffic arrives moving `dir` along the road (turn = { left, right, arrows, length },
	-- see roadJoins): its leftmost and rightmost lanes (as the drivers see them), counted from `edge` (the lateral offset
	-- of the arriving lanes' left side) toward `toRight` (the lateral sign of their right); nil if none.
	local function turnSpans(turn: any, dir: number): any
		local a, b = arriving(endLayout, dir)
		if not (turn and a and b) then
			return nil
		end
		local n = if S.TwoWay then S.LanesPerDirection else endLayout.lanes
		local left = math.clamp(math.floor(turn.left or 0), 0, n)
		local right = math.clamp(math.floor(turn.right or 0), 0, n - left)
		if left + right == 0 then
			return nil
		end
		return {
			left = left, right = right, n = n, w = endLayout.laneW, edge = if dir > 0 then a else b, toRight = dir,
			length = turn.length or 60, arrows = turn.arrows == true,
		}
	end
	-- the same with the lanes turning added on, bays widen's studs out each side (see junctionApproaches), `lanes` =
	-- { left, right, keep } of them: the left turns beside the middle (keep: the lanes going on moved out past them, the
	-- middle staying put; else the middle moved out for them), the right turns on the right
	local function bayTurns(turn: any, dir: number, widen: any, lanes: any): any
		local a, b = arriving(endLayout, dir)
		if not (turn and a and b) then
			return nil
		end
		local w = endLayout.laneW
		local left = if lanes then lanes.left else math.round(widen[-dir] / w)
		local right = if lanes then lanes.right else math.round(widen[dir] / w)
		local n = (if S.TwoWay then S.LanesPerDirection else endLayout.lanes) + left + right
		local edge = if lanes and lanes.keep then (if dir > 0 then a else b) elseif dir > 0 then a - widen[-1] else b + widen[1]
		-- (the turn lanes past a bike lane, a bike pocket (see Plan2.bikePocket): it lies between them and the lanes going
		-- on, bikeGaps = { after = how many lanes in from the edge, by = how wide })
		local gaps: { any } = {}
		local function beyond(side: number): number
			local _, outer = shoulderSpan(endLayout, side, true)
			return if outer and not endLayout.spans[side].out then outer + S.LineWidth / 2 - edgeLineAt(endLayout, side) else 0
		end
		if right > 0 and beyond(dir) > 0 and Plan2.bikePocket(lanes, widen, dir, dir, w) then
			table.insert(gaps, { after = n - right, by = beyond(dir) })
		end
		if not S.TwoWay and left > 0 and beyond(-dir) > 0 and Plan2.bikePocket(lanes, widen, -dir, dir, w) then
			edge -= dir * beyond(-dir)
			table.insert(gaps, { after = left, by = beyond(-dir) })
		end
		return {
			left = left, right = right, n = n, w = w, edge = edge, toRight = dir, length = turn.length or 60,
			arrows = turn.arrows == true, bikeGaps = gaps,
		}
	end
	-- Where the lines of those bays lie (lateral offsets: { off, style, side, group }, side = the side of the road it's on,
	-- group = "left" / "right", the bays' it parts): the one parting them from the lanes going on Solid, those among them
	-- lane lines (traffic moving dir arriving over a..b).
	local function bayLineOffsets(a: number, b: number, dir: number, widen: any, lanes: any): { any }
		local w, out = endLayout.laneW, {}
		-- (past a bike lane on that side, from its line out over it and the line of its own its outer side takes: a bike
		-- pocket, see Plan2.bikePocket; none past an emergency lane, nor beside one staying by the curb)
		local function past(side: number): number
			local _, outer = shoulderSpan(endLayout, side, true)
			return if outer and not endLayout.spans[side].out and Plan2.bikePocket(lanes, widen, side, dir, w)
				then outer + S.LineWidth / 2 - edgeLineAt(endLayout, side)
				else 0
		end
		if lanes and lanes.keep then
			local lt = lanes.left * w
			for k = 1, lanes.left do
				table.insert(out, {
					off = (if dir > 0 then a else b) + dir * k * w, style = if k == lanes.left then "Solid" else S.LaneLines, side = dir,
					group = "left",
				})
			end
			for k = 0, lanes.right - 1 do
				table.insert(out, {
					off = (if dir > 0 then b else a) + dir * (lt + past(dir) + k * w), style = if k == 0 then "Solid" else S.LaneLines,
					side = dir, group = "right",
				})
			end
			return out
		end
		for _, side in { 1, -1 } do
			local beyond = if side == dir or not S.TwoWay then past(side) else 0
			for k = 0, math.round(widen[side] / w) - 1 do
				table.insert(out, {
					off = (if side > 0 then b else a) + side * (beyond + k * w), style = if k == 0 then "Solid" else S.LaneLines,
					side = side, group = if side == dir then "right" else "left",
				})
			end
		end
		return out
	end
	-- (how far the middle of the road, and the lanes going on, move over by bays: see lineShift in buildGenerated)
	local function bayShifts(widen: any, dir: number, lanes: any): (number, number)
		if lanes and lanes.keep then
			return 0, dir * lanes.left * endLayout.laneW
		end
		return if S.TwoWay then (if dir > 0 then -widen[-1] else widen[1]) else 0, 0
	end
	-- (how far a line between two lanes `off` across the road moves over in bays widen's for traffic moving dir, as
	-- buildGenerated's lineShift has it)
	local function bayShiftAt(widen: any, dir: number, lanes: any, off: number): number
		local a, b = arriving(endLayout, dir)
		if not (widen and a and b) then
			return 0
		end
		local _, laneBy = bayShifts(widen, dir, lanes)
		return if off < a - 1e-3 then -widen[-1] elseif off > b + 1e-3 then widen[1] else laneBy
	end
	-- the lane lines where turn lanes part from the through lanes (lateral offsets)
	local function turnLines(sp: any): { number }
		local out = {}
		if sp.left > 0 and sp.left < sp.n then
			table.insert(out, sp.edge + sp.toRight * sp.left * sp.w)
		end
		if sp.right > 0 and sp.right < sp.n and sp.n - sp.right ~= sp.left then
			table.insert(out, sp.edge + sp.toRight * (sp.n - sp.right) * sp.w)
		end
		return out
	end
	-- (the arrows' heads: a wedge in the line's look)
	local arrowWedge: any = nil
	local function whiteWedge(): any
		if not arrowWedge then
			local base = src.white.base
			arrowWedge = Instance.new("WedgePart")
			arrowWedge.Color, arrowWedge.Material = base.Color, base.Material
			arrowWedge.MaterialVariant = base.MaterialVariant
			arrowWedge.TopSurface = Enum.SurfaceType.Smooth
			arrowWedge.BottomSurface = Enum.SurfaceType.Smooth
			arrowWedge = finishBase(arrowWedge, true)
		end
		return arrowWedge
	end
	-- Lane-use arrow shapes (Entry Arrow Style, see turnArrows), in units: u along the way traffic moves, v toward its
	-- left; strips { u0, v0, u1, v1 } and bent strokes (polylines) 0.5 wide, heads (triangles), branches (strokes leaving a
	-- bent one, a little over it where they overlap) and where the island's dot goes { u, v, radius }. A straight branch
	-- leaves a stroke square from its side, so the two don't overlap.
	-- (a fish-hook, hook / hookHead: the stem bulging right, then curling left round the island's dot into a head
	-- pointing left)
	local LANE_SHAPES: any = {
		left = {
			strips = { { -3, 0, 1.25, 0 }, { 1, 0.25, 1, 1.6 } },
			heads = { { { 0.1, 1.6 }, { 1.9, 1.6 }, { 1, 2.9 } } },
			dot = { -1, 1, 0.45 },
		},
		hookStem = { { -2.4, 0 }, { -1.2, 0 }, { -0.3, -0.45 }, { 0.9, -0.5 }, { 1.7, -0.2 }, { 2.2, 0.3 }, { 2.2, 0.75 } },
		hookHead = { { 1.3, 0.75 }, { 3.1, 0.75 }, { 2.2, 2.05 } },
	}
	LANE_SHAPES.hook = { polys = { LANE_SHAPES.hookStem }, heads = { LANE_SHAPES.hookHead }, dot = { 0.4, 0.55, 0.4 } }
	-- (the shaft going on, a straight head on it, and a branch each way it may turn (side 1: left), square off it; with no
	-- way straight on, the turns branching off its end instead; the hooked kind's left turn the fish-hook, straight on
	-- branching off it from its bulge)
	local function laneShape(left: boolean, right: boolean, hooked: boolean, straight: boolean): any
		local shape: any = { strips = {}, polys = {}, heads = {}, branches = {} }
		local function branch(u: number, v0: number, side: number)
			table.insert(shape.strips, { u, v0 + side * 0.25, u, v0 + side * 1.6 })
			table.insert(shape.heads, { { u - 0.9, v0 + side * 1.6 }, { u + 0.9, v0 + side * 1.6 }, { u, v0 + side * 2.9 } })
		end
		if hooked and left then
			table.insert(shape.polys, LANE_SHAPES.hookStem)
			table.insert(shape.heads, LANE_SHAPES.hookHead)
			if straight then
				table.insert(shape.branches, { { 0.9, -0.5 }, { 2.6, -0.5 } })
				table.insert(shape.heads, { { 2.6, -1.4 }, { 2.6, 0.4 }, { 3.9, -0.5 } })
			end
			shape.dot = { 0.4, 0.55, 0.4 }
			if right then
				branch(-1.9, 0, -1)
			end
			return shape
		end
		local at = if straight then -0.9 else 1
		table.insert(shape.strips, { -3, 0, if straight then 0.6 else 1.25, 0 })
		if straight then
			table.insert(shape.heads, { { 0.6, -0.9 }, { 0.6, 0.9 }, { 1.9, 0 } })
		end
		if left then
			branch(at, 0, 1)
			shape.dot = if straight then { -2.4, 1, 0.4 } else LANE_SHAPES.left.dot
		end
		if right then
			branch(at, 0, -1)
		end
		return shape
	end
	local dotBase: any = nil
	-- an arrow in each turn lane a little back from the stop line at `back` (traffic moving dir; skew: see bar): a shaft,
	-- then a bar and a head toward the way it turns, lying on the surface (geo, see onSurface), centred in the lane and
	-- sized to it; and (sp.entry: into a roundabout with Entry Arrows) by its style (sp.style): Right Turn, one turning
	-- right onto the ring, the way its traffic goes round, in each lane coming in without one of its own; Lane Use, in
	-- every lane coming in one showing its ways on round it (a turn lane its turn, the others straight on, the left-most
	-- left too and the right-most right too where no turn lane takes those: one arrow, a branch for each; only the ways
	-- there are, sp.ways), Fish-Hook the
	-- same with a left turn's arrow hooking round the island, and (sp.dot) the island's dot beside it in the left-most lane
	local function turnArrows(geo: any, sp: any, back: number, dir: number, skew: number?): number
		if not (sp.arrows or sp.entry) then
			return 0
		end
		whiteWedge()
		local made = 0
		-- (drawn 3.15 wide and 4.9 long at size 1: the shaft at v = -1.3, the head's tip at v = 1.6)
		local size = math.clamp((sp.w - S.LineWidth) * 0.55 / 3.15, 0.25, 2.5)
		local slant = skew or 0
		local laneUse = sp.entry and (sp.style == "Lane Use" or sp.style == "Fish-Hook")
		local lanes = {}
		for k = 1, sp.n do
			local way = if (sp.arrows or laneUse) and k <= sp.left then -1
				elseif (sp.arrows or laneUse) and k > sp.n - sp.right then 1
				elseif laneUse then 0
				elseif sp.entry then 1
				else nil
			if way then
				-- (a lane going on: straight on, and left / right where it's the outermost going on and no turn lane does -
				-- of the ways on round the ring there are from here (sp.ways, see Ring.exits); a lane left none of its own
				-- takes whichever turns there are, and with no way on at all the arrow turning onto the ring)
				local shape: any = nil
				if laneUse and way == 0 then
					local left, right, straight = k == 1 and sp.left == 0, k == sp.n and sp.right == 0, true
					local ways = sp.ways
					if ways then
						left, right, straight = left and ways.left, right and ways.right, ways.straight
						if not (left or right or straight) then
							left, right = ways.left, ways.right
						end
					end
					if left or right or straight then
						shape = laneShape(left, right, sp.style == "Fish-Hook", straight)
					else
						way = 1
					end
				elseif laneUse and way < 0 then
					shape = if sp.style == "Fish-Hook" then LANE_SHAPES.hook else LANE_SHAPES.left
				end
				table.insert(lanes, { k, way, shape })
			end
		end
		for _, lane in lanes do
			-- (and past any bike lane between it and the edge, see bayTurns)
			local past = 0
			for _, g in sp.bikeGaps or {} do
				past += if lane[1] > g.after then g.by else 0
			end
			local mid, way, shape = sp.edge + sp.toRight * ((lane[1] - 0.5) * sp.w + past), lane[2], lane[3]
			local at = back + slant * mid - dir * (S.StopLineGap + S.StopLineWidth + 2 + (1.9 + 1.6 * math.abs(slant)) * size)
			local function lifted(q: any): any
				return q + Vector3.yAxis * MARK_TOP
			end
			if shape then
				-- (scaled to the room the turn arrows take, no longer and lane-width wide at most, its front where theirs is
				-- and its middle in the lane's)
				local uLo, uHi, vLo, vHi = math.huge, -math.huge, math.huge, -math.huge
				local function reach(u: number, v: number, r: number?)
					uLo, uHi = math.min(uLo, u - (r or 0)), math.max(uHi, u + (r or 0))
					vLo, vHi = math.min(vLo, v - (r or 0.25)), math.max(vHi, v + (r or 0.25))
				end
				for _, s in shape.strips or {} do
					reach(s[1], s[2])
					reach(s[3], s[4])
				end
				for _, list in { shape.polys or {}, shape.heads or {}, shape.branches or {} } do
					for _, pts in list do
						for _, q in pts do
							reach(q[1], q[2])
						end
					end
				end
				local dot = if sp.dot and lane[1] == 1 then shape.dot else nil
				if dot then
					reach(dot[1], dot[2], dot[3])
				end
				local f = math.min(size, size * 4.9 / (uHi - uLo), math.max(sp.w - S.LineWidth, 0.5) * 0.8 / (vHi - vLo))
				local vMid = (vLo + vHi) / 2
				local function P(u: number, v: number): any
					return onSurface(geo, at + dir * (1.9 * size + (u - uHi) * f), mid - sp.toRight * (v - vMid) * f)
				end
				local normal = normalAt(geo, at, mid)
				for _, s in shape.strips or {} do
					made += emitStrip(model, src.white, P(s[1], s[2]), P(s[3], s[4]), 0.5 * f, MARK_H, MARK_TOP, "TurnArrow", normal)
				end
				for k, list in { shape.polys or {}, shape.branches or {} } do
					for _, pts in list do
						local poly = table.create(#pts)
						for i, q in pts do
							poly[i] = P(q[1], q[2])
						end
						-- (a branch a little over the stroke it leaves, clear of both heights that one's runs take)
						made += emitPolyline(model, src.white, poly, false, 0.5 * f, table.create(#poly, 0),
							MARK_TOP + (if k == 2 then 0.0025 else 0), "TurnArrow")
					end
				end
				for _, t in shape.heads or {} do
					made += emitTriangle(model, arrowWedge, lifted(P(t[1][1], t[1][2])), lifted(P(t[2][1], t[2][2])),
						lifted(P(t[3][1], t[3][2])), MARK_H, "TurnArrow")
				end
				if dot then
					if not dotBase then
						local base = src.white.base
						dotBase = finishBase(Instance.new("Part"), true)
						dotBase.Shape = Enum.PartType.Cylinder
						dotBase.Color, dotBase.Material, dotBase.MaterialVariant = base.Color, base.Material, base.MaterialVariant
						dotBase.TopSurface, dotBase.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
					end
					local c = P(dot[1], dot[2])
					local up = normal
					local r0 = Vector3.new(-up.Z, 0, up.X)
					local across = if r0.Magnitude > 1e-6 then r0.Unit else Vector3.xAxis
					local p = dotBase:Clone()
					p.Name = "TurnArrow"
					p.Size = Vector3.new(MARK_H, 2 * dot[3] * f, 2 * dot[3] * f)
					p.CFrame = CFrame.fromMatrix(c + up * (MARK_TOP - MARK_H / 2), up, across)
					p.Parent = model
					made += 1
				end
				continue
			end
			-- (u along the way traffic moves, v toward the way it turns)
			local function P(u: number, v: number): any
				return onSurface(geo, at + dir * u * size, mid + sp.toRight * way * (v - 1.3) * size)
			end
			made += emitStrip(model, src.white, P(-3, 0), P(1.25, 0), 0.5 * size, MARK_H, MARK_TOP, "TurnArrow",
				normalAt(geo, at, mid))
			made += emitStrip(model, src.white, P(1, 0.25), P(1, 1.6), 0.5 * size, MARK_H, MARK_TOP, "TurnArrow",
				normalAt(geo, at + dir * size, mid))
			made += emitTriangle(model, arrowWedge, lifted(P(0.1, 1.6)), lifted(P(1.9, 1.6)), lifted(P(1, 2.9)), MARK_H, "TurnArrow")
		end
		return made
	end

	-- Guide Lines: dashed lines through a junction, each from where this road's marks begin across one of its ways in,
	-- at a boundary between two of its lanes going the same way, along a curve (Plan2.guideCurve) to the boundary
	-- between the lanes they go on in on the road they go into, where that road's marks begin. A little over the other
	-- marks (level: how far, each kind its own), so none lie in one plane with them where they cross.
	local guides = S.GuideLines ~= "None" and not src.textured
	-- (the lanes traffic moving dir along road c uses: across it, their side on its left and on its right, how many and
	-- how wide; nil where none go that way)
	local function lanesOf(c: any, dir: number): (number?, number?, number, number)
		local L = c.layout
		if not L or c.template then
			return nil, nil, 0, 0
		elseif c.twoWay then
			if dir > 0 then
				return L.center + L.median, L.innerR, c.perDir, L.laneW
			end
			return L.center - L.median, -L.innerL, c.perDir, L.laneW
		elseif dir > 0 then
			return -L.innerL, L.innerR, L.lanes, L.laneW
		end
		return nil, nil, 0, 0
	end
	local function guideLine(J: any, p0: any, d0: any, p1: any, d1: any, level: number): number
		local pts = Plan2.guideCurve(J, p0, d0, p1, d1)
		if #pts < 2 then
			return 0
		end
		return (emitDashed(model, src.white, pts, false, S.LineWidth, 3, 3, table.create(#pts, 0), nil, MARK_TOP + 0.003 * level,
			"GuideLine"))
	end
	-- (across this road, the boundary between two of its turn lanes, sp: see turnSpans: the k-th from their side by the
	-- middle, left turns, or from their side by the edge, right turns: way > 0)
	local function turnBoundary(sp: any, k: number, way: number): number
		local i = if way < 0 then k else sp.n - k
		local past = 0
		for _, g in sp.bikeGaps or {} do
			past += if i > g.after then g.by else 0
		end
		return sp.edge + sp.toRight * (i * sp.w + past)
	end
	-- (how far back from its end the marks of a road stopping here at approach ap begin, its crosswalk's near side: past
	-- both its corners' curb returns, or its end's slant, see the stretch loop; or without one, where its lines go on)
	local function marksBack(ap: any): number
		local m, mset = ap.minor, ap.minor.rec.settings
		local mode = mset.Crosswalks or DEFAULTS.Crosswalks
		local walks = mode == "Always" or (mode ~= "Never"
			and (m.sidewalk[1] or m.sidewalk[-1] or ctx.sidewalk[1] or ctx.sidewalk[-1]) == true)
		local across = math.abs(ap.along:Dot(Vector3.new(-ap.dIn.Z, 0, ap.dIn.X)))
		local back = 1 + (if across > 0.05 then math.abs(ap.along:Dot(ap.dIn)) / across * m.W / 2 else 0)
		if walks then
			for _, c in ap.corners do
				back = math.max(back, (Vector3.new(c.tM.X, 0, c.tM.Z) - Vector3.new(ap.e.X, 0, ap.e.Z)):Dot(-ap.dIn))
			end
			return back
		end
		return back + (if (mset.StopLines or DEFAULTS.StopLines) ~= "None"
			then (tonumber(mset.StopLineGap) or DEFAULTS.StopLineGap) + (tonumber(mset.StopLineWidth) or DEFAULTS.StopLineWidth)
			else 0)
	end
	-- (this road's ends at junctions, for its lines carried straight across them: { en, geo }; those lines: the ones
	-- between lanes going the same way)
	local crossing: { any } = {}
	local throughLines: { number } = {}
	for _, line in (if guides and S.GuideLines == "Turns And Straight" then markingLines(src.barrier and src.barrier.width) else {}) do
		if not line[3] and not line[4] and not line.bike then
			table.insert(throughLines, line[1])
		end
	end

	local stretches: { any } = if #joins.cuts > 0 then roadStretches(ctx, joins.cuts) else { { s0 = 0, whole = true } }
	local reach = S.Width / 2 * math.tan(math.rad(S.MiterLimit) / 2)
	for _, st in stretches do
		local spd: any = ctx.pd
		local twisting: { any } = {}
		if not st.whole then
			local pts, tw = stretchPath(ctx, st)
			if not pts then
				stats.crowded += 1
				continue
			end
			spd = pathData(pts, false, reach)
			twisting = tw
		end
		local hp2 = if st.whole then ctx.hp else pathHelper(spd)
		local len, shiftBy = hp2.total, if st.whole then 0 else st.s0
		local loops = if closed and not st.whole then { -total, 0, total } else { 0 }
		local opts: any = {
			lineRanges = {}, barrierGaps = {}, shoulderGaps = {}, sidewalkGaps = {}, coreRanges = {}, medianGaps = {},
			platformMouths = {}, follow = {}, turnRanges = {}, bayLines = {}, slab = openings and openings.slab,
			bikeRanges = {}, bikeOuter = {}, bikeLineGaps = {}, bikePast = {}, platformGaps = {}, ring = ctx.roundabout ~= nil,
		}
		-- an open end of the road's carrying on into another road, end to end (see resolveLinks): a stretch cut short by a
		-- junction lays its piece there as the road laid out whole does (the other road was matched to that)
		if openings and not closed then
			if not st.start and st.s0 <= 1e-6 then
				opts.linkStart, opts.followStart = openings.linkStart, openings.followStart
			end
			if not st.finish and (st.s1 or total) >= total - 1e-6 then
				opts.linkFinish, opts.followFinish = openings.linkFinish, openings.followFinish
			end
			opts.merge = openings.merge
			if not st.whole and (opts.linkStart or opts.linkFinish) then
				local segs = ctx.pd.segs
				opts.linkLevels = { start = segs[1].level, finish = segs[#segs].level }
			end
		end
		-- the joints twisting the road into a major road's fall across a junction end (see stretchPath): each
		-- cross-section takes its share of that fall
		for _, tw in twisting do
			for v, p in spd.path do
				if (p - tw.at).Magnitude < 1e-3 then
					local J, share, level = tw.ap.major, tw.share, p.Y
					opts.follow[v] = function(q: any): number
						return level + share * (surfaceHeight(J, q) - level)
					end
					break
				end
			end
		end
		local function place(into: any, r: any)
			for _, k in loops do
				local lo, hi = r[1] - shiftBy + k, r[2] - shiftBy + k
				if hi > 0 and lo < len then
					local copy = table.clone(r)
					copy[1], copy[2] = lo, hi
					table.insert(into, copy)
				end
			end
		end
		for field, value in all do
			if field == "coreRanges" or field == "medianGaps" then
				for _, r in value do
					place(opts[field], r)
				end
			else
				for side, list in value do
					opts[field][side] = opts[field][side] or {}
					for _, r in list do
						place(opts[field][side], r)
					end
				end
			end
		end
		-- its junction ends: the edge stops at each corner's curb return, the lines before the crosswalk and stop
		-- line, and its last piece lies on the major road's surface, its end along that road's edge
		local ends: { any } = {}
		if not st.whole then
			spd.ends = {}
			local nP = #spd.path
			-- distance along the stretch of a point beside its end piece (on past the end, where a line runs on to the
			-- major road's edge)
			local function alongEnd(q: any, atEnd: boolean): number
				local sg = if atEnd then spd.segs[#spd.segs] else spd.segs[1]
				local fx, fz = sg.d.X, sg.d.Z
				local t = ((q.X - sg.a.X) * fx + (q.Z - sg.a.Z) * fz) / math.max(fx * fx + fz * fz, 1e-9)
				return (if atEnd then hp2.cum[#spd.segs] else 0) + t
			end
			for _, info in { { st.start, -1 }, { st.finish, 1 } } do
				local ap, dir = info[1], info[2]
				if ap then
					-- The major road's edge crosses the end at a slant: at l studs right of the centerline it lies skew * l
					-- further along than the end. Into a roundabout its yield line and the lines' ends follow it, a stud back from
					-- it (see Ring.entryMarks). Elsewhere the crosswalk and stop line lie square across the road, clear of it
					-- (base moved back), and a crosswalk past both corners' curb returns too, so it runs curb to curb from the
					-- one corner to the other however they lie (one moved out by turn lanes, the roads meeting at a slant), the
					-- lines stopping square before them.
					local sgE = if dir > 0 then spd.segs[#spd.segs] else spd.segs[1]
					local across = ap.along:Dot(flatUnit(sgE.r))
					local skew = if math.abs(across) > 0.05 then ap.along:Dot(flatUnit(sgE.d)) / across else 0
					local base = (if dir > 0 then hp2.total else 0) - dir
					local cw, stop = wantCrosswalk(ap.major), S.StopLines ~= "None"
					-- added turn lanes (ap.bay, see junctionApproaches): how far it widens each side (1: its right)
					local widen: any = if ap.bay then { [1] = ap.bay[dir] or 0, [-1] = ap.bay[-dir] or 0 } else nil
					local square = not ap.major.roundabout
					-- (how much further back than base the marks start: square across, with a crosswalk or not)
					local function setback(c: boolean): number
						local back = 0
						for _, sd in (if square then { 1, -1 } else {}) do
							back = math.max(back, -dir * skew * sd * (ctx.W / 2 + (if widen then widen[sd] else 0)))
						end
						for _, cn in (if square and c then ap.corners else {}) do
							-- (past a slip lane's corner as past the plain one it stands for: see approachCorners)
							back = math.max(back, dir * (base - alongEnd(cn.markM or cn.tM, dir > 0)))
						end
						return back
					end
					-- (on a stub too short for them, no stop line, then no crosswalk, rather than marks past its end; a stretch
					-- with a junction at its other end too shares itself between the two)
					local avail = (if (if dir > 0 then st.start else st.finish) then hp2.total / 2 else hp2.total) - 1
					local function reaches(c: boolean, s: boolean): number
						return (if c then cwDepth else 0) + (if s then stopDepth else 0)
							+ (if square then setback(c) else math.abs(skew) * ctx.W / 2 + reachPast(skew, c, s))
					end
					if stop and reaches(cw, stop) > avail then
						stop = false
					end
					if cw and reaches(cw, stop) > avail then
						cw = false
					end
					if square then
						base -= dir * setback(cw)
						skew = 0
					end
					local zone = (if cw then cwDepth else 0) + (if stop then stopDepth else 0)
					-- (coming in to a roundabout, see Ring: a yield line just in from its edge, the ring's Yield Lines, and
					-- the crosswalk its Crosswalk Setback back from that, square across the road, the lines broken by both)
					local turnMine = ap.j.turn and ap.j.turn[ctx.rec.id]
					local turnHere = turnMine and turnMine[ap.dirIn]
					-- (into a roundabout with Entry Arrows: an arrow turning onto it in each lane coming in, none on a stub
					-- too short for them)
					local entryArrows = ap.major.roundabout ~= nil and ap.major.rec.settings.EntryArrows == true
						and (arriving(endLayout, dir)) ~= nil
					local function entryOf(arrows: boolean): any
						return Ring.entryMarks(S, ap.major.rec.settings, endLayout.laneW, cw, arrows, skew)
					end
					local entry: any = if ap.major.roundabout
						then entryOf((turnHere ~= nil and turnHere.arrows == true) or entryArrows)
						else nil
					if entryArrows and entry.arrowsTo > avail then
						entryArrows = false
						entry = entryOf(turnHere ~= nil and turnHere.arrows == true)
					end
					local walkBand: any = nil
					if entry then
						stop, zone = entry.stop, entry.zone
						if entry.walk then
							local s0, s1 = base - dir * entry.walk[1], base - dir * entry.walk[2]
							walkBand = { math.min(s0, s1) - LEVEL_STEP, math.max(s0, s1) + LEVEL_STEP, "Gap" }
						end
					end
					local reachOut = reachPast(skew, cw and not entry, stop)
					-- (where a bike lane's dashes before the marks start, each side; see below)
					local dashFrom: { [number]: number } = {}
					-- (round a slip lane's corner, see Plan2.slipShape: where its island's nose lies along the stretch, and
					-- how far out its side lies (by the turn lanes going on round it), each side)
					local slipNose: { [number]: number } = {}
					local slipCut: { [number]: number } = {}
					for _, c in ap.corners do
						local side = c.mSide * dir
						local sT = alongEnd(c.tM, dir > 0)
						local gap: any = if dir > 0 then { sT, 1e9, "Gap" } else { -1e9, sT, "Gap" }
						-- (its edge line stops at the curb return or where the crosswalk and stop line begin beside it, a level
						-- step sooner, so its end doesn't lie in theirs: beside the lanes leaving (a two-way road's left side
						-- going in), at the crosswalk, the stop line reaching across the lanes coming in alone)
						local leaving = S.TwoWay and side ~= dir and not entry
						local depth = if leaving then (if cw then cwDepth else 0) + reachPast(skew, cw, false) else zone + reachOut
						local zoneAt = base + skew * side * (edgeLineAt(endLayout, side) + (if widen then widen[side] else 0))
							- dir * depth
						local stopAt = if dir > 0 then math.min(sT, zoneAt) else math.max(sT, zoneAt)
						-- (round a slip lane's corner the edge line and a bike lane inside the island's side (all of them, with no
						-- turn lanes going on round it; else one between the lanes going on and the turn lanes: a bike pocket)
						-- run on beside it to the marks; with none, traffic crosses them to the slip lane between where the curb
						-- return leaves the edge and the island's nose, where they're in short dashes)
						local shape = if c.slip == "minor" and not entry then Plan2.slipShape(ap, c) else nil
						local inside, slipCross = false, nil
						if shape then
							slipNose[side] = alongEnd(shape.entry.p, dir > 0)
							local turnW = c.turnW or 0
							if turnW > 0.05 then
								slipCut[side] = ctx.W / 2 + (if widen then widen[side] else 0) - turnW
							end
							inside = turnW <= 0.05
								or (ctx.bike[side] == true and widen ~= nil and Plan2.bikePocket(ap.bayLanes, widen, side, dir, endLayout.laneW))
							-- (up to the nose, or the marks where it lies past them)
							local crossTo = if dir * (slipNose[side] - zoneAt) > 0 then zoneAt else slipNose[side]
							if turnW <= 0.05 and dir * (crossTo - sT) > 1 then
								slipCross = { math.min(sT, crossTo), math.max(sT, crossTo), "Dotted" }
							end
						end
						local lineStop = if inside then zoneAt else stopAt
						local lineGap: any = if dir > 0
							then { lineStop - LEVEL_STEP, 1e9, "Gap" }
							else { -1e9, lineStop + LEVEL_STEP, "Gap" }
						-- (its paint goes with the emergency lane's gaps, which stop at the curb return: painted on past that)
						if inside and ctx.bike[side] and dir * (lineStop - stopAt) > 0.05 then
							opts.bikeRanges[side] = opts.bikeRanges[side] or {}
							table.insert(opts.bikeRanges[side], { math.min(stopAt, lineStop), math.max(stopAt, lineStop), "Solid" })
						end
						if slipCross then
							for _, field in (if ctx.bike[side] then bikeFields(side) else { "lineRanges" }) do
								opts[field][side] = opts[field][side] or {}
								table.insert(opts[field][side], table.clone(slipCross))
							end
							if ctx.bike[side] then
								opts.bikeOuter[side] = opts.bikeOuter[side] or {}
								table.insert(opts.bikeOuter[side], table.clone(slipCross))
							end
							dashFrom[side] = sT
						end
						-- (a bike lane where traffic comes in (both sides, one way): its line and paint in short dashes over Bike
						-- Dash Length before the marks, traffic moving over into it to turn, but for one turning from an added
						-- lane past it (a bike pocket); into a roundabout both sides' end before the crosswalk, the one coming in
						-- merging over that, unless the ring has a bike lane round it: then they run on to the yield line, as
						-- the ring's carries on across them, see roundabout entries in the mouths above)
						if ctx.bike[side] then
							local function put(field: string, r: any)
								opts[field][side] = opts[field][side] or {}
								table.insert(opts[field][side], r)
							end
							local ringBike = entry ~= nil and ap.major.bike ~= nil and ap.major.bike[ap.side] == true
							local bikeEnd = lineStop
							if entry and entry.walk and not ringBike then
								local before = base - dir * (entry.walk[2] + LEVEL_STEP)
								bikeEnd = if dir > 0 then math.min(before, stopAt) else math.max(before, stopAt)
								for _, field in bikeFields(side) do
									put(field, if dir > 0 then { bikeEnd, 1e9, "Gap" } else { -1e9, bikeEnd, "Gap" })
								end
							end
							local dash = math.max(S.BikeDashLength, 0)
							-- (none beside a Protected Corner's separator, see below; nor round a slip lane's corner: traffic
							-- turns off there before the marks, see above)
							local protected = turnHere ~= nil and turnHere.bike == "Protected Corner"
								and side == (if S.TwoWay then dir else 1)
							if (side == dir or not S.TwoWay) and dash > 0.05 and not ringBike and not protected and not shape
								and not (widen and Plan2.bikePocket(ap.bayLanes, widen, side, dir, endLayout.laneW))
							then
								local near = bikeEnd - dir * LEVEL_STEP
								for _, field in bikeFields(side) do
									put(field, { math.min(near, near - dir * dash), math.max(near, near - dir * dash), "Dotted" })
								end
								dashFrom[side] = near - dir * dash
							end
							-- (its own line past an emergency lane stops where the edge line does)
							if endLayout.spans[side].out then
								put("bikeLineGaps", table.clone(lineGap))
							end
						end
						-- (the sidewalk runs on into the curb return, mitred there, and an edge barrier where it runs on round
						-- it too, stopping where that one meets it: see emitCorner, Plan2.barrierSetback)
						local line = curbLine(ap, c)
						local walkGap: any, barrierGap: any = table.clone(gap), table.clone(gap)
						-- (or, round a curb return too tight for it, on to where it meets the major road's: Plan2.barrierFold)
						local fold = if ctx.bt and Plan2.cornerBarrier(ap, c) then Plan2.barrierFold(ap, c) else nil
						if fold then
							local key = if dir > 0 then "joinLo" else "joinHi"
							barrierGap[key], barrierGap[key .. "At"] = if dir > 0 then c.dirJ else -c.dirJ, { p = fold, d = c.dirM }
						end
						if line and #line >= 2 then
							local key = if dir > 0 then "joinLo" else "joinHi"
							local join = if dir > 0 then (line[2] - line[1]).Unit else (line[1] - line[2]).Unit
							if cornerWalk(ap, c) then
								walkGap[key], walkGap[key .. "At"] = join, { p = line[1], d = c.dirM }
							end
							if ctx.bt and Plan2.cornerBarrier(ap, c) and not fold then
								barrierGap[key], barrierGap[key .. "At"] = join, { p = line[1], d = c.dirM }
								local h = (if ctx.sidewalk[side] then ctx.sidewalkW else 0) - ctx.bt.hi
								local back = Plan2.barrierSetback(h, if dir > 0 then -c.dirM else c.dirM, join)
								if dir > 0 then
									barrierGap[1] -= back
								else
									barrierGap[2] += back
								end
							end
						end
						for field, g in { lineRanges = lineGap, barrierGaps = barrierGap, shoulderGaps = if dir > 0 then { stopAt, 1e9, "Gap" } else { -1e9, stopAt, "Gap" } } do
							opts[field][side] = opts[field][side] or {}
							table.insert(opts[field][side], g)
						end
						if walkBand then
							table.insert(opts.lineRanges[side], walkBand)
							table.insert(opts.shoulderGaps[side], walkBand)
						end
						opts.sidewalkGaps[side] = opts.sidewalkGaps[side] or {}
						table.insert(opts.sidewalkGaps[side], walkGap)
					end
					-- Detailed sidewalks' ramps where its crosswalk meets them (past the corner that side: the corner's own
					-- ramp left out, see emitCorner), the sidewalk cut round each (see Plan2.walkRamp)
					local band: any = nil
					if entry and entry.walk then
						local s0, s1 = base - dir * entry.walk[1], base - dir * entry.walk[2]
						band = { math.min(s0, s1), math.max(s0, s1) }
					elseif cw and not entry then
						band = { math.min(base, base - dir * cwDepth), math.max(base, base - dir * cwDepth) }
					end
					local walked, ramps = {}, {}
					local wr: any = src.sidewalk and src.sidewalk.ramp
					for _, c in (if band and wr then ap.corners else {}) do
						local side = c.mSide * dir
						local sT = alongEnd(c.tM, dir > 0)
						local r0, r1, F = Plan2.rampSpan(band[1], band[2])
						if ctx.sidewalk[side] and r0 and r1 and F and dir * (sT - (if dir > 0 then band[2] else band[1])) >= -1e-3 then
							local keep = if ctx.barrier[side] and ctx.bt then ctx.bt.width else 0
							-- (stopping square either side: running straight on)
							local _, sg = roadPoint({ pd = spd, hp = hp2, W = ctx.W }, (r0 + r1) / 2)
							local a = flatUnit(sg.d)
							table.insert(opts.sidewalkGaps[side], { r0 - F, r1 + F, "Gap", joinLo = a, joinHi = a })
							table.insert(ramps, { r0 = r0, r1 = r1, F = F, side = side, keep = keep })
							walked[c] = true
						end
					end
					local core: any = if dir > 0 then { base - zone, 1e9, "Gap" } else { -1e9, base + zone, "Gap" }
					core.skew, core.spread = skew, reachOut
					table.insert(opts.coreRanges, core)
					table.insert(opts.medianGaps, core)
					if walkBand then
						table.insert(opts.coreRanges, walkBand)
						table.insert(opts.medianGaps, walkBand)
					end
					local J = ap.major
					local function onMajor(q: any): number
						return surfaceHeight(J, q)
					end
					spd.ends[if dir > 0 then nP else 1] = { along = ap.along, follow = onMajor }
					-- its platform's bottom a hair over the major road's, so the two never lie in one plane where its end
					-- runs over that road's platform reaching out past its edge
					opts.platformBase = 0.05
					-- (and the lines along it run on to that edge, see offsetPath)
					if dir > 0 then
						spd.segs[#spd.segs].endCut = ap.along
					else
						spd.segs[1].startCut = ap.along
					end
					local before = if dir > 0 then nP - 1 else 2
					if before > 1 and before < nP then
						opts.follow[before] = onMajor
					end
					-- (its turn lanes: the lines where they part solid back from the junction's marks)
					local spans = if widen then bayTurns(turnHere, dir, widen, ap.bayLanes) else turnSpans(turnHere, dir)
					if spans and widen then
						-- (as long as it had room for, see junctionApproaches)
						spans.length = ap.bayLength or spans.length
					end
					-- (its arrows: the turn lanes', and into a roundabout with Entry Arrows one in every lane coming in that
					-- has none of its own, see turnArrows)
					local arrowSpans: any = spans
					if entryArrows then
						local a, b = arriving(endLayout, dir)
						arrowSpans = if spans
							then table.clone(spans)
							else {
								left = 0, right = 0, n = if S.TwoWay then S.LanesPerDirection else endLayout.lanes,
								w = endLayout.laneW, edge = if dir > 0 then a else b, toRight = dir,
							}
						arrowSpans.entry = true
						-- (the ring's Entry Arrow Style, whether the left-most lane's shows the island's dot, and the ways on
						-- round it there are from here, see Ring.exits)
						local rset = ap.major.rec.settings
						arrowSpans.style = rset.EntryArrowStyle or DEFAULTS.EntryArrowStyle
						arrowSpans.dot = rset.EntryArrowDot == true
						arrowSpans.ways = ap.ringWays
					end
					if spans and not widen then
						local near, far = base - dir * zone, base - dir * (zone + spans.length)
						for _, off in turnLines(spans) do
							table.insert(opts.turnRanges, { off = off, lo = math.min(near, far), hi = math.max(near, far), skew = skew })
						end
					end
					-- (where traffic weaves across a bike lane to added turn lanes past it, each side: see pocketWeave)
					local weaveAt: { [number]: number } = {}
					if widen and spans then
						-- the bays: full width from the end back over the marks and the turn length (square across from where
						-- the line parting them from the lanes going on starts, and clear of the slanted end all across them),
						-- narrowing over a taper before that; the lines between them solid, those among them as lane lines
						local a, b = arriving(endLayout, dir)
						local endS = if dir > 0 then len else 0
						local centerBy, laneBy = bayShifts(widen, dir, ap.bayLanes)
						local bay: any = {
							w = widen, hold = { [1] = 0, [-1] = 0 }, lens = { [1] = 0, [-1] = 0 }, lo = a, hi = b, endS = endS,
							centerBy = centerBy, laneBy = laneBy,
							pocket = {
								[1] = Plan2.bikePocket(ap.bayLanes, widen, 1, dir, endLayout.laneW),
								[-1] = Plan2.bikePocket(ap.bayLanes, widen, -1, dir, endLayout.laneW),
							},
						}
						local lines = bayLineOffsets(a, b, dir, widen, ap.bayLanes)
						-- (the marks start this far back from the end)
						local lead = dir * (endS - base)
						for _, side in { 1, -1 } do
							local w = widen[side]
							if w > 0.05 then
								-- (clear of the slanted end all across them, and into a roundabout on past its crosswalk and turn
								-- arrows, see junctionApproaches: at the least)
								local least = 0
								for _, l in { side * ctx.W / 2, side * (ctx.W / 2 + w) } do
									least = math.max(least, lead - dir * skew * l + zone + 1)
								end
								if entry then
									least = math.max(least, entry.reach + 2)
								end
								-- (and on past where a slip lane's wide curb return leaves the widened edge, its curb meeting it there)
								for _, cn in ap.corners do
									if cn.slip == "minor" and cn.mSide * dir == side then
										least = math.max(least, dir * (endS - alongEnd(cn.tM, dir > 0)) + 1)
									end
								end
								-- (each group of lines, a bay's own, from where the one parting it from the lanes going on starts:
								-- the turn length back from the marks there, at their slant; the edge out that far for them all)
								local starts: any = {}
								local h = math.max(lead + zone + spans.length - dir * skew * (if side > 0 then b else a), least)
								for _, bl in lines do
									if bl.side == side and bl.style == "Solid" then
										starts[bl.group] = math.max(lead + zone + spans.length - dir * skew * bl.off, least)
										h = math.max(h, starts[bl.group])
									end
								end
								bay.hold[side], bay.lens[side] = h, (ap.bayRatio or math.max(S.MergeTaper, 2)) * w
								-- (a bike pocket: traffic for the turn lane weaves across the bike lane where the bay widens, its
								-- lines and paint in short dashes there; the line past it the bay's one parting the turn lanes
								-- off, which starts at its group's start; or with a Mixing Zone, the bike lane merging into the
								-- turn lane there, the line parting them left out)
								local mixing = side == dir and turnHere ~= nil and turnHere.bike == "Mixing Zone"
									and ctx.bike[side] == true and Plan2.bikePocket(ap.bayLanes, widen, side, dir, endLayout.laneW)
								-- (round a slip lane's corner, the turn lanes going on round its island from its nose: their lines
								-- end there, and a mixing zone's shared lane with them, the bike lane going on beside the island)
								local nose = if side == dir and slipCut[side] then slipNose[side] else nil
								if mixing then
									mixingZone(opts, side, endS - dir * (h + bay.lens[side]), endS - dir * h, nose or base - dir * zone)
									weaveAt[side] = endS - dir * (h + bay.lens[side])
								elseif ctx.bike[side] and Plan2.bikePocket(ap.bayLanes, widen, side, dir, endLayout.laneW) then
									local s0, s1 = endS - dir * (h + bay.lens[side]), endS - dir * h
									local group = if side == dir then "right" else "left"
									pocketWeave(opts, side, s0, s1, w, laneBy, endS - dir * (starts[group] or h))
									weaveAt[side] = s0
								end
								for _, bl in lines do
									if bl.side == side and not (mixing and bl.group == "right" and bl.style == "Solid") then
										-- (clear of the marks at a slant across its width, as the lines ending there are)
										local stopAt = base - dir * (zone + reachOut) + skew * bl.off
										if nose and bl.group == "right" and dir * (stopAt - nose) > 0 then
											stopAt = nose
										end
										local hl = starts[bl.group] or h
										local startAt = endS - dir * hl
										if entry and entry.walk and hl - 1 - entry.walk[2] < 4 then
											-- (none left in a stub past a roundabout's crosswalk)
											startAt = base - dir * entry.walk[1]
										end
										table.insert(opts.bayLines, {
											off = bl.off, lo = math.min(stopAt, startAt), hi = math.max(stopAt, startAt), style = bl.style,
											gap = walkBand,
										})
									end
								end
							end
						end
						opts.bays = opts.bays or {}
						opts.bays[if dir > 0 then "finish" else "start"] = bay
					end
					-- its bike lane design: a separator along the bike lane on the side its traffic keeps to, up to its stop line
					-- (or where traffic weaves across it to added turn lanes past it), over the Turn Lane Length
					local design = turnHere and turnHere.bike
					local keepSide = if S.TwoWay then dir else 1
					if (design == "Separated" or design == "Protected Corner") and ctx.bike[keepSide] then
						local stopAt = weaveAt[keepSide] or dashFrom[keepSide] or base - dir * zone
						stopAt -= dir * 1
						separator(opts, keepSide, stopAt - dir * math.max(turnHere.length or 60, 10), stopAt, len,
							design == "Protected Corner" and not weaveAt[keepSide])
					end
					table.insert(ends, {
						ap = ap, dir = dir, base = base, skew = skew, cw = cw, stop = stop, turn = spans, widen = widen, entry = entry,
						walked = walked, ramps = ramps, arrows = arrowSpans, slipCut = slipCut, slipNose = slipNose,
					})
				end
			end
		end
		-- the legs' turn lanes (as marks below: each side of the junctions where this is the major road): the lines
		-- parting them from the lanes going on solid back from the junction's marks, or added lanes (leg.bays, see
		-- majorBays): bays from the minor road's edge at each side's corner back over the junction's marks and their
		-- length, narrowing over a taper before that (see buildGenerated), the lines between them solid and those among
		-- them lane lines (legWiden[leg][k .. dir] = how far it widens each side there, for the marks across it)
		local legTurns: { any } = {}
		-- (legCut[leg][k .. dir]: round a slip lane's island its traffic turns right round first, how far out its side
		-- lies each side, for the marks across it: see marks)
		local legCut: any = {}
		local legWiden: any = {}
		for _, leg in legs do
			for _, k in loops do
				local lo, hi = leg.lo - shiftBy + k, leg.hi - shiftBy + k
				local zone = (if leg.cw then cwDepth else 0) + (if leg.stop then stopDepth else 0)
				for _, side in { { lo, 1 }, { hi, -1 } } do
					local edge, dir = side[1], side[2]
					local mb = leg.bays[dir]
					local cuts = if dir > 0 then leg.cutLo else leg.cutHi
					-- (where traffic weaves across a bike lane to added turn lanes past it, each side: see pocketWeave)
					local weaveAt: { [number]: number } = {}
					-- (its end measured from the furthest in its ends reach on its widened sides)
					local endS: number? = nil
					for s2, w in (if mb then mb.w else {}) do
						for _, sAt in (if w > 0.05 then cuts[s2] else nil) or {} do
							local here = sAt - shiftBy + k
							endS = if not endS then here elseif dir > 0 then math.max(endS, here) else math.min(endS, here)
						end
					end
					local spans = if mb and endS then bayTurns(leg.turn[dir], dir, mb.w, mb.lanes) else turnSpans(leg.turn[dir], dir)
					-- (a slip lane round the corner its traffic reaches first, turning right: where its island's nose lies
					-- along the stretch, and, with turn lanes going on round it, how far out its side lies, see Plan2.slipShape)
					local slipNose: number?, slipCut: any, slipFrom: number? = nil, nil, nil
					for _, a in leg.aps do
						for _, c in a.corners do
							local shape = if c.slip == "major" and c.sgn == -dir then Plan2.slipShape(a, c) else nil
							if shape then
								slipNose = alongMajor(a, shape.entry.p) - shiftBy + k
								slipFrom = alongMajor(a, c.tJ) - shiftBy + k
								if (c.turnW or 0) > 0.05 then
									slipCut = { [a.side] = ctx.W / 2 + (if mb then mb.w[a.side] or 0 else 0) - c.turnW }
								end
							end
						end
					end
					local nose = if slipCut then slipNose else nil
					if spans and edge - dir * zone >= 0 and edge - dir * zone <= len then
						if mb and endS then
							spans.length = mb.length
							local a, b = arriving(endLayout, dir)
							local centerBy, laneBy = bayShifts(mb.w, dir, mb.lanes)
							local bay: any = {
								w = mb.w, hold = { [1] = 0, [-1] = 0 }, lens = { [1] = 0, [-1] = 0 }, cuts = {},
								lo = a, hi = b, endS = endS, centerBy = centerBy, laneBy = laneBy,
								pocket = {
									[1] = Plan2.bikePocket(mb.lanes, mb.w, 1, dir, endLayout.laneW),
									[-1] = Plan2.bikePocket(mb.lanes, mb.w, -1, dir, endLayout.laneW),
								},
							}
							local lines = bayLineOffsets(a, b, dir, mb.w, mb.lanes)
							-- (no further than the stretch reaches: shorter there, its taper first)
							local room = (if dir > 0 then endS else len - endS) - 1
							for _, s2 in { 1, -1 } do
								local w = mb.w[s2]
								if w > 0.05 then
									local least = math.abs(endS - edge) + zone + 1
									local h, l = least + mb.length, mb.ratio * w
									-- (on past where a slip lane's wide curb return leaves the widened edge, its curb meeting it there)
									if slipFrom and s2 == dir then
										h = math.max(h, dir * (endS - slipFrom) + 1)
									end
									if h + l > room then
										l = math.max(room - h, w)
										h = math.max(room - l, least)
									end
									bay.hold[s2], bay.lens[s2] = h, l
									-- (a bike pocket: its lines and paint in short dashes where traffic weaves across to the bay; or with
									-- a Mixing Zone, the bike lane merging into the turn lane, the line parting them left out)
									local mixing = s2 == dir and leg.turn[dir] ~= nil and leg.turn[dir].bike == "Mixing Zone"
										and ctx.bike[s2] == true and Plan2.bikePocket(mb.lanes, mb.w, s2, dir, endLayout.laneW)
									if mixing then
										mixingZone(opts, s2, endS - dir * (h + l), endS - dir * h, nose or edge - dir * zone)
										weaveAt[s2] = endS - dir * (h + l)
									elseif ctx.bike[s2] and Plan2.bikePocket(mb.lanes, mb.w, s2, dir, endLayout.laneW) then
										pocketWeave(opts, s2, endS - dir * (h + l), endS - dir * h, w, laneBy, nil)
										weaveAt[s2] = endS - dir * (h + l)
									end
									-- (back from endS to where its end meets the road's edge and its own: along the minor's edge)
									local cut = cuts[s2]
									bay.cuts[s2] = { (endS - (cut[1] - shiftBy + k)) * dir, (endS - (cut[2] - shiftBy + k)) * dir }
									local stopAt, startAt = edge - dir * zone, endS - dir * h
									for _, bl in lines do
										if bl.side == s2 and not (mixing and bl.group == "right" and bl.style == "Solid") then
											-- (the turn lanes going on round a slip lane's island: theirs end at its nose)
											local to = if nose and bl.group == "right" and dir * (stopAt - nose) > 0 then nose else stopAt
											table.insert(opts.bayLines, {
												off = bl.off, lo = math.min(to, startAt), hi = math.max(to, startAt), style = bl.style,
											})
										end
									end
								end
							end
							opts.midBays = opts.midBays or {}
							table.insert(opts.midBays, { s = endS, toward = -dir, bay = bay })
							legWiden[leg] = legWiden[leg] or {}
							legWiden[leg][tostring(k) .. dir] = mb.w
						else
							local near, far = edge - dir * zone, edge - dir * (zone + spans.length)
							for _, off in turnLines(spans) do
								table.insert(opts.turnRanges, { off = off, lo = math.min(near, far), hi = math.max(near, far) })
							end
						end
						table.insert(legTurns, {
							spans = spans, back = edge - dir * (if leg.cw then cwDepth else 0), dir = dir, at = edge, aps = leg.aps,
							nose = nose,
						})
					end
					if slipCut then
						legCut[leg] = legCut[leg] or {}
						legCut[leg][tostring(k) .. dir] = slipCut
					end
					-- its bike lane design: a separator along the bike lane on the side its traffic keeps to, over the Turn Lane
					-- Length up to the junction (to the dashes before it where traffic turns across, or where it weaves across
					-- to added turn lanes; with a Protected Corner, right up to the marks, a corner island ending it), and as
					-- far again past the junction from its marks on the far side
					local design = leg.turn[dir] and leg.turn[dir].bike
					local keepSide = if S.TwoWay then dir else 1
					if (design == "Separated" or design == "Protected Corner") and ctx.bike[keepSide] then
						local protected = design == "Protected Corner"
						local mouth = false
						for _, a in leg.aps do
							mouth = mouth or a.side == keepSide
						end
						local dashed = not protected and mouth and S.BikeDashLength > 0.05 and not weaveAt[keepSide]
						local near = weaveAt[keepSide] or edge - dir * (zone + (if dashed then S.BikeDashLength else 0))
						-- (or before a slip lane its traffic turns off into across the bike lane, see the mouths above)
						if not weaveAt[keepSide] and slipFrom and not slipCut then
							near = slipFrom
						end
						near -= dir * 1
						local L = math.max(leg.turn[dir].length or 60, 10)
						separator(opts, keepSide, near - dir * L, near, len, protected and not weaveAt[keepSide])
						local far = (if dir > 0 then hi else lo) + dir * (zone + 1)
						separator(opts, keepSide, far + dir * L, far, len, protected)
					end
				end
			end
		end
		local sm: any, sst: any, info: any = buildGenerated(spd, src, opts)
		for _, p in sm:GetChildren() do
			p.Parent = model
		end
		for k, v in sst do
			if type(v) == "number" and stats[k] then
				stats[k] += v
			end
		end
		local geo = { pd = spd, hp = hp2, W = ctx.W }
		local layout = info.layout
		local function marks(edge: number, dir: number, cw: boolean, stop: boolean, skew: number?, widen: any?, across: any?, cut: any?)
			-- traffic moving `dir` along the stretch reaches the junction at `edge` (on the centerline; skew: see bar),
			-- across the road widened by widen's bays (see junctionApproaches) each side (across: the geo to lay them on): the
			-- crosswalk curb to curb (the edge lines stop short of it), the stop line across the lanes coming in; cut
			-- ({ [side] = how far out }, optional): a slip lane's island's side, where they stop instead (see Plan2.slipShape)
			local geo = across or geo
			local wl, wr = if widen then widen[-1] else 0, if widen then widen[1] else 0
			local keepLo, keepHi = markLo, markHi
			local back = edge - dir * (if cw then cwDepth else 0)
			local cutLo, cutHi = if cut and cut[-1] then -cut[-1] else -math.huge, if cut and cut[1] then cut[1] else math.huge
			if cw then
				markLo, markHi = math.max(-ctx.W / 2 - wl + 0.05, cutLo), math.min(ctx.W / 2 + wr - 0.05, cutHi)
				stats.junction += crosswalk(geo, math.min(edge, back), math.max(edge, back), markLo, markHi, skew)
			end
			markLo, markHi = keepLo - wl, keepHi + wr
			if stop then
				local a, b = arriving(layout, dir)
				if a and b then
					-- (across a bike lane beside the lanes coming in too: their line ends short of the marks)
					local function over(side: number): number
						local _, outer = shoulderSpan(layout, side, true)
						return if outer then outer - edgeLineAt(layout, side) else 0
					end
					local extLo = if a <= -layout.innerL + 1e-6 then over(-1) else 0
					local extHi = if b >= layout.innerR - 1e-6 then over(1) else 0
					markLo, markHi = math.max(keepLo - wl - extLo, cutLo), math.min(keepHi + wr + extHi, cutHi)
					stats.junction += bar(geo, back - dir * (S.StopLineGap + S.StopLineWidth / 2), S.StopLineWidth,
						a - wl - extLo, b + wr + extHi, "StopLine", skew)
				end
			end
			markLo, markHi = keepLo, keepHi
		end
		-- (a Detailed sidewalk's ramp where a crosswalk meets it, see Plan2.walkRamp: over rp.r0..rp.r1 along the stretch, on
		-- its side rp.side, the edge wd further out there)
		local function walkRampAt(rp: any, wd: number): number
			local lat = rp.side * (ctx.W / 2 + wd)
			local _, sg = roadPoint(geo, (rp.r0 + rp.r1) / 2)
			return Plan2.walkRamp(model, src.sidewalk, onSurface(geo, rp.r0, lat), onSurface(geo, rp.r1, lat),
				flatUnit(sg.r) * rp.side, rp.F, rp.keep) or 0
		end
		for _, en in ends do
			for _, c in en.ap.corners do
				stats.junction += emitCorner(model, src, en.ap, c, S.Thickness, en.walked[c])
				if src.platform then
					stats.platform += emitCornerPlatform(model, src.platform, en.ap, c, S.Thickness)
				end
				-- (round a slip lane's corner, its island, a crosswalk across it where the roads' are, and its yield line)
				if c.slip then
					stats.junction += Plan2.slipIsland(model, src, en.ap, c, en.cw and cornerWalk(en.ap, c))
				end
			end
			for _, rp in en.ramps do
				stats.sidewalk += walkRampAt(rp, if en.widen then en.widen[rp.side] else 0)
			end
			-- (from its end to the major's edge, where that curves away from it)
			stats.junction += emitJunctionFill(model, src.wedge, en.ap, en.ap.mouth or {}, S.Thickness, "Road")
			if src.platform then
				stats.platform += emitJunctionFill(model, src.platform.part("Wedge"), en.ap, en.ap.mouth or {}, S.Thickness,
					"Platform", true, math.max(math.max(S.PlatformDepth, 0.05) - 0.1, 0.05))
			end
			local entry = en.entry
			if entry then
				-- into a roundabout: the yield line (Dashed: short bars across the lanes coming in; Shark Teeth: triangles
				-- pointing back at them), then the crosswalk set back from it (across its bays, where it widens: they reach
				-- on past it)
				local a, b = arriving(layout, en.dir)
				local wl, wr = if en.widen then en.widen[-1] else 0, if en.widen then en.widen[1] else 0
				local keepLo, keepHi = markLo, markHi
				markLo, markHi = markLo - wl, markHi + wr
				if en.stop and a and b then
					local lo, hi = math.max(a - wl, markLo), math.min(b + wr, markHi)
					local w, gap = 2, if entry.yield == "Shark Teeth" then 1 else 2
					local count = math.max(1, math.floor((hi - lo + gap) / (w + gap)))
					local start = lo + (hi - lo - (count * w + (count - 1) * gap)) / 2
					local function at(s: number, l: number): any
						return onSurface(geo, s + en.skew * l, l) + Vector3.yAxis * MARK_TOP
					end
					for k = 0, count - 1 do
						local x = start + k * (w + gap)
						if entry.yield == "Shark Teeth" then
							stats.junction += emitTriangle(model, whiteWedge(), at(en.base, x), at(en.base, x + w),
								at(en.base - en.dir * entry.yieldDepth, x + w / 2), MARK_H, "YieldLine")
						else
							stats.junction += bar(geo, en.base - en.dir * (entry.yieldDepth / 2), entry.yieldDepth, x, x + w,
								"YieldLine", en.skew)
						end
					end
				end
				if entry.walk then
					local s0, s1 = en.base - en.dir * entry.walk[1], en.base - en.dir * entry.walk[2]
					markLo, markHi = -ctx.W / 2 - wl + 0.05, ctx.W / 2 + wr - 0.05
					stats.junction += crosswalk(geo, math.min(s0, s1), math.max(s0, s1), markLo, markHi, 0)
				end
				markLo, markHi = keepLo, keepHi
			else
				marks(en.base, en.dir, en.cw, en.stop, en.skew, en.widen, nil, en.slipCut)
			end
			if en.arrows then
				-- (behind a roundabout's crosswalk, square across as that is, where they wouldn't clear it in front)
				local behind = entry and entry.walk and entry.arrows >= entry.walk[2]
				local back = if entry then en.base - en.dir * entry.arrows
					else en.base - en.dir * (if en.cw then cwDepth else 0)
				-- (right turn lanes going on round a slip lane's island: theirs before its nose, see Plan2.slipShape)
				local nose = en.slipCut[en.dir] and en.slipNose[en.dir]
				if nose and en.arrows.right > 0 and not en.arrows.entry then
					local turning, others = table.clone(en.arrows), table.clone(en.arrows)
					turning.left, others.right = 0, 0
					stats.junction += turnArrows(geo, turning, nose + en.dir * (S.StopLineGap + S.StopLineWidth), en.dir, 0)
					stats.junction += turnArrows(geo, others, back, en.dir, if behind then 0 else en.skew)
				else
					stats.junction += turnArrows(geo, en.arrows, back, en.dir, if behind then 0 else en.skew)
				end
			end
			-- Guide Lines: from its turn lanes onto the road it stops at, a line from each boundary of theirs with a lane
			-- either side (between two turning together, or between them and the lanes beside them: see guideLine)
			-- curving into the boundary as many lanes over among that road's lanes going that way (counted from the one by
			-- its middle, left turns; from the one by its edge, right turns), where its marks begin across its legs past
			-- every curb return of this road's here (its lines going on past them, without crosswalks)
			local J = en.ap.major
			if guides and not entry and en.turn and not J.roundabout and J.rec.id ~= ctx.rec.id and J.layout then
				local ap, sp = en.ap, en.turn
				local _, sgEnd = roadPoint(geo, en.base)
				local d0 = flatUnit(sgEnd.d) * en.dir
				local totalJ = J.hp.total
				local lo, hi = math.huge, -math.huge
				for _, a2 in joins.cuts do
					for _, c in (if a2.j == ap.j then a2.corners else {}) do
						local s = J.hp.project(if c.between then c.between.Q else c.tJ).s
						if J.hp.closed then
							s = ap.sJ + ((s - ap.sJ + totalJ / 2) % totalJ - totalJ / 2)
						end
						lo, hi = math.min(lo, s), math.max(hi, s)
					end
				end
				local jset: any = J.rec.settings
				local mode = jset.Crosswalks or DEFAULTS.Crosswalks
				local jcw = mode == "Always" or (mode ~= "Never"
					and (ctx.sidewalk[1] or ctx.sidewalk[-1] or J.sidewalk[1] or J.sidewalk[-1]) == true)
				local jzone = if jcw or (jset.StopLines or DEFAULTS.StopLines) ~= "All Approaches"
					then 0
					else (tonumber(jset.StopLineGap) or DEFAULTS.StopLineGap) + (tonumber(jset.StopLineWidth) or DEFAULTS.StopLineWidth)
				for _, turn in (if lo <= hi then { { sp.left, -1 }, { sp.right, 1 } } else {}) do
					-- (none for right turn lanes going on round a slip lane's island)
					if turn[1] >= 1 and not (turn[2] > 0 and en.slipCut[en.dir]) then
						local heading = Vector3.new(-d0.Z, 0, d0.X) * turn[2]
						local _, jsg = J.hp.point(ap.sJ)
						local dirJ = if heading:Dot(flatUnit(jsg.d)) >= 0 then 1 else -1
						local inner, outer, nJ, wJ = lanesOf(J, dirJ)
						if inner and outer then
							local c1, sg1 = J.hp.point(if dirJ > 0 then hi + jzone else lo - jzone)
							local r1, d1 = flatUnit(sg1.r), flatUnit(sg1.d) * dirJ
							for k = 1, math.min(turn[1], nJ - 1, sp.n - 1) do
								local q = c1 + r1 * (if turn[2] < 0 then inner + dirJ * k * wJ else outer - dirJ * k * wJ)
								stats.junction += guideLine(J, onSurface(geo, en.base, turnBoundary(sp, k, turn[2])), d0,
									Vector3.new(q.X, 0, q.Z), d1, if turn[2] < 0 then 5 else 6)
							end
						end
					end
				end
			end
			if (guides or (src.bike ~= nil and S.BikeCrossings)) and not entry and J.rec.id ~= ctx.rec.id then
				table.insert(crossing, { en = en, geo = geo })
			end
		end
		for _, lt in legTurns do
			if lt.nose and lt.spans.right > 0 then
				-- (right turn lanes going on round a slip lane's island: theirs before its nose, see Plan2.slipShape)
				local turning, others = table.clone(lt.spans), table.clone(lt.spans)
				turning.left, others.right = 0, 0
				stats.junction += turnArrows(geo, turning, lt.nose + lt.dir * (S.StopLineGap + S.StopLineWidth), lt.dir)
				stats.junction += turnArrows(acrossAt(geo, lt.at), others, lt.back, lt.dir)
			else
				stats.junction += turnArrows(acrossAt(geo, lt.at), lt.spans, lt.back, lt.dir)
			end
			-- Guide Lines: from this road's turn lanes (as above) into the road joining it on that side, where that road's
			-- marks begin
			for _, turn in (if guides then { { lt.spans.left, -1 }, { lt.spans.right, 1 } } else {}) do
				local ap: any = nil
				for _, a in (if turn[1] >= 1 and not (turn[2] > 0 and lt.nose) then lt.aps or {} else {}) do
					if a.side == turn[2] * lt.dir and a.minor.rec.id ~= ctx.rec.id then
						ap = a
						break
					end
				end
				local inner, outer, nM, wM = nil, nil, 0, 0
				if ap then
					inner, outer, nM, wM = lanesOf(ap.minor, -ap.dirIn)
				end
				if ap and inner and outer then
					local g = acrossAt(geo, lt.at)
					local _, sgAt = roadPoint(geo, lt.at)
					local d0, away = flatUnit(sgAt.d) * lt.dir, -ap.dIn
					local fwd = ap.dIn * ap.dirIn
					local rM = Vector3.new(-fwd.Z, 0, fwd.X)
					local e = Vector3.new(ap.e.X, 0, ap.e.Z) + away * marksBack(ap)
					for k = 1, math.min(turn[1], nM - 1, lt.spans.n - 1) do
						local l1 = if turn[2] < 0 then inner + -ap.dirIn * k * wM else outer - -ap.dirIn * k * wM
						stats.junction += guideLine(ctx, onSurface(g, lt.at, turnBoundary(lt.spans, k, turn[2])), d0, e + rM * l1,
							away, if turn[2] < 0 then 2 else 3)
					end
				end
			end
		end
		-- the legs either side of junctions where this road is the major one (across its bays, where it widens), and the
		-- ramps where their crosswalks meet its sidewalks
		for _, leg in legs do
			for _, k in loops do
				local lo, hi = leg.lo - shiftBy + k, leg.hi - shiftBy + k
				local reachOut = (if leg.cw then cwDepth else 0) + (if leg.stop then stopDepth else 0)
				local widen = legWiden[leg]
				local cuts = legCut[leg]
				local drawn = { [1] = lo - reachOut >= 0 and lo <= len, [-1] = hi >= 0 and hi + reachOut <= len }
				if drawn[1] then
					marks(lo, 1, leg.cw, leg.stop, nil, widen and widen[tostring(k) .. "1"], acrossAt(geo, lo),
						cuts and cuts[tostring(k) .. "1"])
				end
				if drawn[-1] then
					marks(hi, -1, leg.cw, leg.stop, nil, widen and widen[tostring(k) .. "-1"], acrossAt(geo, hi),
						cuts and cuts[tostring(k) .. "-1"])
				end
				-- Guide Lines (Turns And Straight): its lines between lanes going on, across the junction from the one leg's
				-- marks to the other's (moved over with its bays at either, see guideLine)
				if drawn[1] and drawn[-1] and #throughLines > 0 then
					local _, sLo = roadPoint(geo, lo)
					local _, sHi = roadPoint(geo, hi)
					local wLo, wHi = widen and widen[tostring(k) .. "1"], widen and widen[tostring(k) .. "-1"]
					for _, off in throughLines do
						local offLo = off + (if wLo then bayShiftAt(wLo, 1, (leg.bays[1] or {}).lanes, off) else 0)
						local offHi = off + (if wHi then bayShiftAt(wHi, -1, (leg.bays[-1] or {}).lanes, off) else 0)
						stats.junction += guideLine(ctx, onSurface(acrossAt(geo, lo), lo, offLo), flatUnit(sLo.d),
							onSurface(acrossAt(geo, hi), hi, offHi), flatUnit(sHi.d), 1)
					end
				end
				for _, rp in leg.ramps do
					local wd = widen and widen[tostring(k) .. rp.dir]
					if drawn[rp.dir] then
						stats.sidewalk += walkRampAt({
							r0 = rp.r0 - shiftBy + k, r1 = rp.r1 - shiftBy + k, F = rp.F, side = rp.side, keep = rp.keep,
						}, if wd then wd[rp.side] else 0)
					end
				end
			end
		end
	end
	-- Guide Lines (Turns And Straight): where this road crosses one at a junction, its lines between lanes going the
	-- same way carried straight across it (see guideLine), from where its marks begin on the one side to the other
	-- (moved over with its bays at either)
	if #throughLines > 0 and #crossing >= 2 then
		for _, a in crossing do
			for _, b in crossing do
				if a.en.dir > 0 and b.en.dir < 0 and a.en.ap.j == b.en.ap.j then
					local _, sa = roadPoint(a.geo, a.en.base)
					local _, sb = roadPoint(b.geo, b.en.base)
					for _, off in throughLines do
						local offA = off + (if a.en.widen then bayShiftAt(a.en.widen, a.en.dir, a.en.ap.bayLanes, off) else 0)
						local offB = off + (if b.en.widen then bayShiftAt(b.en.widen, b.en.dir, b.en.ap.bayLanes, off) else 0)
						stats.junction += guideLine(a.en.ap.major, onSurface(a.geo, a.en.base, offA), flatUnit(sa.d),
							onSurface(b.geo, b.en.base, offB), flatUnit(sb.d), 4)
					end
				end
			end
		end
	end
	-- Bike Crossings: where this road crosses one at a junction, each of its bike lanes carried across it as across a side
	-- road's mouth, in dashed paint and lines (the inner one where the edge line or its own runs, the outer a level step
	-- in from its outer side), from where its marks begin on the one side to the other's, along a curve (Plan2.guideCurve)
	-- where its bays move it over at either (with the lanes beside it, or past an emergency lane with the edge). A hair
	-- over the other road's crossing over this one's mouth and its guide lines, so none lie in one plane where they cross.
	-- (one along curve(off), off = its unsigned offset across, lo..hi as shoulderSpan has it: the paint's top `top`, the
	-- lines' lineTop; the lines dashed beside the paint's dashes, see emitDashed, where they lie whether painted or not)
	local function bikeCrossing(curve: any, lo: number, hi: number, top: number, lineTop: number?)
		local lw = S.LineWidth
		local paint = src.bike.surface
		local mid = curve((lo + hi) / 2)
		local sections: { any } = {}
		if #mid >= 2 then
			local made: number
			made, sections = emitDashed(if paint then model else nil, paint, mid, false, hi - lo, 3.4, 2.6,
				table.create(#mid, 0), nil, top, "BikeLane")
			stats.bike += made
		end
		for _, off in { lo - lw / 2, hi - lw / 2 - LEVEL_STEP } do
			local pts = curve(off)
			if #pts >= 2 then
				stats.bike += (emitDashed(model, src.white, pts, false, lw, 3, 3, table.create(#pts, 0), nil, lineTop, "Dash",
					sections))
			end
		end
	end
	if src.bike and S.BikeCrossings and #crossing >= 2 then
		for _, a in crossing do
			for _, b in crossing do
				if a.en.dir > 0 and b.en.dir < 0 and a.en.ap.j == b.en.ap.j then
					local J = a.en.ap.major
					for _, side in { 1, -1 } do
						local lo, hi = shoulderSpan(endLayout, side, true)
						if ctx.bike[side] and lo and hi then
							local out = endLayout.spans[side].out
							local function shiftAt(en: any): number
								if not en.widen then
									return 0
								end
								return if out
									then side * en.widen[side]
									else bayShiftAt(en.widen, en.dir, en.ap.bayLanes, side * edgeLineAt(endLayout, side))
							end
							local _, sa = roadPoint(a.geo, a.en.base)
							local _, sb = roadPoint(b.geo, b.en.base)
							local dA, dB = flatUnit(sa.d), flatUnit(sb.d)
							local shA, shB = shiftAt(a.en), shiftAt(b.en)
							bikeCrossing(function(off: number): { any }
								return Plan2.guideCurve(J, onSurface(a.geo, a.en.base, side * off + shA), dA,
									onSurface(b.geo, b.en.base, side * off + shB), dB)
							end, lo, hi, SHOULDER_TOP + 0.0075, MARK_TOP + 0.021)
						end
					end
				end
			end
		end
	end
	-- and across a side road's mouth where added turn lanes move its bike lane over at either side of the mouth (see
	-- Plan2.bikeShifted): from where it lies on the mouth's one side (the bay of the traffic arriving there moving it,
	-- if any) to where it lies on the other (the other way's), at the heights of a crossing straight across a mouth
	for _, sm in (if src.bike then shiftedMouths else {}) do
		local side = sm.side
		local lo, hi = shoulderSpan(endLayout, side, true)
		if lo and hi then
			local function shiftAt(dir: number): number
				local mb = sm.mbs[dir]
				if not (mb and mb.w) then
					return 0
				elseif endLayout.spans[side].out or not Plan2.bikePocket(mb.lanes, mb.w, side, dir, endLayout.laneW) then
					-- (out with the edge: past an emergency lane, or by the curb with no turn lanes added past it)
					return side * (mb.w[side] or 0)
				end
				return bayShiftAt(mb.w, dir, mb.lanes, side * edgeLineAt(endLayout, side))
			end
			local sh0, sh1 = shiftAt(1), shiftAt(-1)
			local _, sg0 = roadPoint(ctx, sm.s0)
			local _, sg1 = roadPoint(ctx, sm.s1)
			local d0, d1 = flatUnit(sg0.d), flatUnit(sg1.d)
			bikeCrossing(function(off: number): { any }
				return Plan2.guideCurve(ctx, onSurface(ctx, sm.s0, side * off + sh0), d0, onSurface(ctx, sm.s1, side * off + sh1),
					d1)
			end, lo, hi, SHOULDER_TOP + 0.0025, nil)
		end
	end
	stats.total = stats.surface + stats.corner + stats.marking + stats.barrier + stats.shoulder + stats.sidewalk + stats.platform
		+ stats.junction + stats.bike
	return model, stats
end

-- Builds template road ctx (its settings in force; tpl its template, as ctx.template profiles it) where it meets other
-- roads (joins, see roadJoins), as buildJoined does a Generated road. As the minor road: the stretches between the
-- junctions it stops at, each ending on the major road's edge, what lies on its deck running on to that edge (a block's
-- end cut along it by a wedge where it crosses at a slant), its verges stopping at each corner's curb return, round
-- which they carry on to the major's edge (or the major's sidewalk or verge does, where it has one and this one doesn't:
-- see emitCorner), the pavement inside the return and in the mouth filled with its deck. As the major road: its verges
-- open over each mouth (between where the curb returns meet its edge), the parts by its edges (edge lines, rails) over
-- it too, those in its middle (lines, medians, barriers) across the whole junction (the deck filled in under them where
-- no deck part is), and what repeats along it left out where it opens. Returns the model and part counts.
function TemplateRoad.build(ctx: any, tpl: any, joins: any): (any, any)
	local prof = ctx.template
	local zone, sideOf, main = prof.zone, prof.side, prof.main
	local model = Instance.new("Model")
	model.Name = "Road"
	local stats: any = { strip = 0, rep = 0, junction = 0, crowded = 0 }
	local total, closed = ctx.hp.total, ctx.hp.closed
	-- a wedge in a block's look: for its end cut at a slant, and (the deck's) the corners and mouths
	local wedges = {}
	local function wedgeOf(p: any): any
		local w = wedges[p]
		if not w then
			w = Instance.new("WedgePart")
			w.Name = p.Name
			w.Anchored = true
			w.Material, w.MaterialVariant, w.Color = p.Material, p.MaterialVariant, p.Color
			w.Transparency, w.Reflectance = p.Transparency, p.Reflectance
			w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow
			w.CollisionGroup = p.CollisionGroup
			w.TopSurface, w.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			wedges[p] = w
		end
		return w
	end
	local deckSrc = { wedge = wedgeOf(main.base) }

	-- as the major road: where its parts open, in its own distances (verge[side] and edge[side] over each mouth on that
	-- side, core across each junction)
	local function unwrap(s: number, near: number): number
		return if closed then near + ((s - near + total / 2) % total - total / 2) else s
	end
	local function alongMajor(ap: any, q: any): number
		local J = ap.major
		local off = J.off or 0
		local near = ap.sJ + off
		return unwrap(J.hp.project(q).s + off, if closed then near % total else near)
	end
	local open: any = { verge = { [1] = {}, [-1] = {} }, edge = { [1] = {}, [-1] = {} }, core = {} }
	local byJunction = {}
	for _, ap in joins.mouths do
		byJunction[ap.j] = byJunction[ap.j] or {}
		table.insert(byJunction[ap.j], ap)
	end
	for _, aps in byJunction do
		local lo, hi = math.huge, -math.huge
		for _, ap in aps do
			local ends, walks = {}, {}
			for _, c in ap.corners do
				table.insert(ends, { s = alongMajor(ap, if c.between then c.between.Q else c.tJ), c = c })
				-- (its verge stops a little further out, where a curb return's sidewalk carries it on: see emitCorner)
				local q = if c.between then c.between.Q elseif c.arc then c.tJ + c.dirJ * TemplateRoad.LEAD else c.tJ
				table.insert(walks, alongMajor(ap, q))
			end
			table.sort(ends, function(x: any, y: any): boolean
				return x.s < y.s
			end)
			table.sort(walks)
			-- (overlapping the next one's there by a hair, where roads stop beside each other, so nothing's left between)
			local m0 = ends[1].s - (if ends[1].c.between then 0.01 else 0)
			local m1 = ends[#ends].s + (if ends[#ends].c.between then 0.01 else 0)
			table.insert(open.verge[ap.side], { walks[1] - (if ends[1].c.between then 0.01 else 0),
				walks[#walks] + (if ends[#ends].c.between then 0.01 else 0) })
			table.insert(open.edge[ap.side], { m0 - LEVEL_STEP, m1 + LEVEL_STEP })
			lo, hi = math.min(lo, m0), math.max(hi, m1)
		end
		table.insert(open.core, { lo, hi })
	end
	-- the deck filled in under the middle's raised parts where those open: its main strip across each patch
	local patches: { any } = {}
	if main.axis and main.yAxis and main.axis ~= main.yAxis then
		local across = 6 - main.axis - main.yAxis
		for _, pt in prof.patches do
			local w = pt[2] - pt[1]
			local s = table.clone(main)
			s.x, s.lo, s.hi, s.under = (pt[1] + pt[2]) / 2, pt[1], pt[2], nil
			s.size = if across == 1 then Vector3.new(w, main.size.Y, main.size.Z)
				elseif across == 2 then Vector3.new(main.size.X, w, main.size.Z)
				else Vector3.new(main.size.X, main.size.Y, w)
			table.insert(patches, s)
		end
	end

	local stretches: { any } = if #joins.cuts > 0 then roadStretches(ctx, joins.cuts) else { { s0 = 0, whole = true } }
	for _, st in stretches do
		local spd: any = ctx.buildPd
		if not st.whole then
			local pts = stretchPath(ctx, st, true)
			if not pts then
				stats.crowded += 1
				continue
			end
			-- (laid as the template is: its deck's top that much over its path)
			local drop = Vector3.new(0, prof.top, 0)
			for k, p in pts do
				pts[k] = p - drop
			end
			spd = pathData(pts, false, tpl.reach)
		end
		local segs, n = spd.segs, #spd.path
		local hp2 = pathHelper(spd)
		local cum, len, own = hp2.cum, hp2.total, spd.closed
		local level = TemplateRoad.levels(spd)
		local tans = table.create(n, 0)
		for v, phi in spd.turn do
			tans[v] = math.clamp(math.tan(phi / 2), -4, 4)
		end
		-- where its parts open, in the stretch's own distances (round a loop, each lap)
		local shiftBy = if st.whole then 0 else st.s0
		local function shifted(list: { any }): { any }
			local out = {}
			for _, r in list do
				for _, k in (if closed then { -total, 0, total } else { 0 }) do
					local a, b = r[1] - shiftBy + k, r[2] - shiftBy + k
					if b > 0 and a < len then
						table.insert(out, { a, b })
					end
				end
			end
			return out
		end
		local here: any = {
			verge = { [1] = shifted(open.verge[1]), [-1] = shifted(open.verge[-1]) },
			edge = { [1] = shifted(open.edge[1]), [-1] = shifted(open.edge[-1]) },
			core = shifted(open.core),
		}
		local function gapsOf(u: any): { any }
			local z = zone[u]
			return if z == "verge" or z == "edge" then here[z][sideOf[u]] elseif z == "core" then here.core else {}
		end
		-- Its junction ends: { ap, sE (the end), skew (the major's edge lies skew studs further on per stud right of the
		-- centerline), walk[side] (where its verge that side stops: at the corner's curb return) }, by way out (1: its
		-- finish).
		local function alongEnd(q: any, atEnd: boolean): number
			local sg = if atEnd then segs[#segs] else segs[1]
			local fx, fz = sg.d.X, sg.d.Z
			local t = ((q.X - sg.a.X) * fx + (q.Z - sg.a.Z) * fz) / math.max(fx * fx + fz * fz, 1e-9)
			return (if atEnd then cum[#segs] else 0) + t
		end
		local ends: any = {}
		if not st.whole then
			for _, info in { { st.start, -1 }, { st.finish, 1 } } do
				local ap, dir = info[1], info[2]
				if ap then
					local sg = if dir > 0 then segs[#segs] else segs[1]
					local across = ap.along:Dot(flatUnit(sg.r))
					local skew = if math.abs(across) > 0.05 then ap.along:Dot(flatUnit(sg.d)) / across / sg.flat else 0
					local walk = {}
					for _, c in ap.corners do
						-- (a little way short of its curb return, where the sidewalk round that carries it on: see emitCorner)
						walk[c.mSide * dir] = alongEnd(if c.arc then c.tM + c.dirM * TemplateRoad.LEAD else c.tM, dir > 0)
					end
					ends[dir] = { ap = ap, sE = if dir > 0 then len else 0, skew = skew, walk = walk }
				end
			end
		end
		-- how far along the stretch what spans lo..hi across (u, zoned) runs from its start and to its finish: at each
		-- junction end, a verge to where it stops, anything else to the major's edge (where that crosses its middle, or
		-- if `square`, its side nearer the junction)
		local function extent(u: any, lo: number, hi: number, square: boolean): (number, number)
			local from = if own or ends[-1] then -math.huge else 0
			local to = if own or ends[1] then math.huge else len
			for dir, en in ends do
				local cut: number
				if zone[u] == "verge" then
					cut = en.walk[sideOf[u]] or en.sE
				else
					local a, b = en.sE + en.skew * lo, en.sE + en.skew * hi
					cut = if not square then (a + b) / 2 elseif dir > 0 then math.min(a, b) else math.max(a, b)
				end
				if dir > 0 then
					to = math.min(to, cut)
				else
					from = math.max(from, cut)
				end
			end
			return from, to
		end
		-- Strip s laid along the stretch from `from` to `to` (distances along it), less the ranges in gaps: as
		-- buildFromTemplate lays it, a piece per segment (tiles, if tiled) reaching past each bend to its outer corner, cut
		-- square where it stops or opens (at a junction end, on past the end itself where the major's edge lies further on
		-- across it).
		local function lay(s: any, from: number, to: number, gaps: { any }): number
			local made = 0
			for i, sg in segs do
				local t0, t1 = tans[i], tans[i % n + 1]
				local runs = {
					{ if i == 1 and ends[-1] then from else math.max(cum[i] - math.max(s.lo * t0, s.hi * t0) / sg.flat, from),
						if i == #segs and ends[1] then to else math.min(cum[i + 1] + math.max(s.lo * t1, s.hi * t1) / sg.flat, to) },
				}
				for _, g in gaps do
					local kept = {}
					for _, r in runs do
						if g[2] <= r[1] or g[1] >= r[2] then
							table.insert(kept, r)
						else
							if g[1] > r[1] then
								table.insert(kept, { r[1], g[1] })
							end
							if g[2] < r[2] then
								table.insert(kept, { g[2], r[2] })
							end
						end
					end
					runs = kept
				end
				local frame = CFrame.fromMatrix(sg.a, sg.r, sg.u, -sg.d)
				for _, r in runs do
					local runLen = r[2] - r[1]
					if runLen > 0.05 then
						local pieces = if s.tile then math.max(1, math.round(runLen / tpl.length)) else 1
						local pieceLen = runLen / pieces
						s.base.Size = withLength(s.size, s.axis, pieceLen)
						for k = 0, pieces - 1 do
							local p = s.base:Clone()
							p.CFrame = frame * CFrame.new(s.x, s.y + level[i] * LEVEL_STEP, cum[i] - r[1] - pieceLen * (k + 0.5)) * s.rot
							p.Parent = model
						end
						made += pieces
					end
				end
			end
			return made
		end
		-- block s's end at junction end en (dir 1: the stretch's finish) where the major's edge crosses it at a slant: from
		-- its square end on to that edge, a wedge
		local function endWedge(s: any, en: any, dir: number): number
			local a, b = en.sE + en.skew * s.lo, en.sE + en.skew * s.hi
			local sq, tip = if dir > 0 then math.min(a, b) else math.max(a, b), if dir > 0 then math.max(a, b) else math.min(a, b)
			if math.abs(tip - sq) < 1e-3 then
				return 0
			end
			-- (the side across where the edge lies furthest out of it, and the other)
			local far = if (tip == b) then s.hi else s.lo
			local near = if far == s.hi then s.lo else s.hi
			local i = if dir > 0 then #segs else 1
			local sg = segs[i]
			local h = if s.yAxis == 1 then s.size.X elseif s.yAxis == 2 then s.size.Y else s.size.Z
			local up = sg.u * (s.y + h / 2 + level[i] * LEVEL_STEP)
			local function at(l: number, along: number): any
				return sg.a + sg.r * l + sg.d * (along - cum[i]) + up
			end
			return emitRightWedge(model, wedgeOf(s.base), at(far, sq), at(near, sq), at(far, tip), h, s.base.Name)
		end

		for _, s in tpl.strips do
			-- (a block on the deck ends square at the edge's nearer point across it, the wedge going on from there)
			local block = s.thicken == true and zone[s] ~= "verge"
			local from, to = extent(s, s.lo, s.hi, block)
			stats.strip += lay(s, from, to, gapsOf(s))
			if block then
				for dir, en in ends do
					stats.junction += endWedge(s, en, dir)
				end
			end
		end
		for _, s in patches do
			local from, to = extent(s, s.lo, s.hi, true)
			for _, g in here.core do
				stats.junction += lay(s, math.max(from, g[1]), math.min(to, g[2]), {})
			end
		end
		-- what repeats along it, as buildFromTemplate spaces it: left out where its zone opens, and past where it stops
		for _, r in tpl.repeats do
			local count = math.max(1, math.round(len / r.spacing))
			local scale = len / (count * r.spacing)
			local from, to = extent(r, r.lo, r.hi, true)
			local gaps = gapsOf(r)
			for k = 0, count - 1 do
				local s = (r.phase + k * r.spacing) * scale
				local a, b = s - r.back, s + r.front
				local keep = own or (a >= from - 0.01 and b <= to + 0.01)
				for _, g in gaps do
					keep = keep and (b <= g[1] or a >= g[2])
				end
				if keep then
					local _, sg, _, t = hp2.point(s)
					local cf = CFrame.fromMatrix(sg.a + sg.d * t, sg.r, sg.u, -sg.d) * CFrame.new(r.x, r.y, 0) * r.rot
					local c = r.base:Clone()
					if r.isModel then
						c:PivotTo(cf)
					else
						c.CFrame = cf
					end
					c.Parent = model
					stats.rep += r.partCount
				end
			end
		end
		-- each junction end's corners (the pavement inside the curb return, the verge round it) and mouth
		for _, en in ends do
			for _, c in en.ap.corners do
				stats.junction += emitCorner(model, deckSrc, en.ap, c, prof.thick)
			end
			stats.junction += emitJunctionFill(model, deckSrc.wedge, en.ap, en.ap.mouth or {}, prof.thick, main.base.Name)
		end
	end
	stats.total = stats.strip + stats.rep + stats.junction
	return model, stats
end

-- Builds one road (not a ramp) from its record with its stored settings, with any ramp openings and intersections
-- (joins, see roadJoins).
local function buildRoadModel(rec: any, ctx: any, openings: any, joins: any?): (any, any)
	return withSettings(rec.settings, function(): (any, any)
		if S.Style == "Model Template" then
			local tpl: any = if ctx and ctx.tpl then ctx.tpl else TemplateRoad.analyze()
			local model: any, stats: any
			if ctx and ctx.template and joins and (#joins.cuts > 0 or #joins.mouths > 0) then
				model, stats = TemplateRoad.build(ctx, tpl, joins)
			else
				model, stats = buildFromTemplate(
					if ctx and ctx.buildPd then ctx.buildPd else computePath(rec.points, tpl.reach, tpl.halfWidth, tpl.halfWidth),
					tpl
				)
			end
			stats.describe = string.format("%d stretched, %d repeated from '%s'", stats.strip, stats.rep, tpl.name)
				.. (if (stats.junction or 0) > 0 then string.format(", %d intersection", stats.junction) else "")
			return model, stats
		end
		local src: any = prepareSources()
		local halfW = S.Width / 2
		local pd: any = if ctx
			then ctx.pd
			else computePath(rec.points, halfW * math.tan(math.rad(S.MiterLimit) / 2), halfW, nil, rec.lead)
		local model: any, stats: any
		if rec.roundabout then
			openings = table.clone(openings or {})
			openings.slab = true
		end
		if ctx and joins and (#joins.cuts > 0 or #joins.mouths > 0) then
			model, stats = buildJoined(ctx, src, openings, joins)
		else
			model, stats = buildGenerated(pd, src, openings)
		end
		if rec.roundabout and ctx and ctx.roundabout then
			stats.island = Ring.island(model, ctx.roundabout)
			stats.total += stats.island
		end
		local marks = if src.textured then "markings as textures" else stats.marking .. " marking"
		stats.describe = string.format("%d road, %d corner, %s", stats.surface, stats.corner, marks)
			.. (if stats.barrier > 0 then string.format(", %d barrier", stats.barrier) else "")
			.. (if stats.shoulder > 0 then string.format(", %d emergency lane", stats.shoulder) else "")
			.. (if (stats.bike or 0) > 0 then string.format(", %d bike lane", stats.bike) else "")
			.. (if stats.sidewalk > 0 then string.format(", %d sidewalk", stats.sidewalk) else "")
			.. (if (stats.platform or 0) > 0 then string.format(", %d platform", stats.platform) else "")
			.. (if (stats.junction or 0) > 0 then string.format(", %d intersection", stats.junction) else "")
			.. (if (stats.island or 0) > 0 then string.format(", %d island", stats.island) else "")
		return model, stats
	end)
end

--------------------------------------------------------------------------------
-- Roads joined end to end
--------------------------------------------------------------------------------

-- The joining of roads end to end, as functions of one table (made in a function of its own: the script's main chunk
-- has room for only so many locals): same, sameLook, symmetricLook, linkPath, pathEnd, endFree, endAt, key (linkKey),
-- resolve (resolveLinks), snap (roadSnap), plan (planConnections).
local Connect: any = (function(): any
	-- Settings that don't change how a built road looks (where its points sit, how they show, a ramp's own).
	local LOOK_FREE = {
		HeightOffset = true, Closed = true, PointMarker = true, PointBarHeight = true, PointBarLength = true, KeepRoadPoints = true,
		UnionParts = true,
		RampLanes = true, TaperLength = true, RampLaneLength = true, TurnLeft = true, TurnRight = true, TurnArrows = true,
		TurnLength = true, TurnStyle = true, TurnBikeDesign = true, TurnSlip = true, TurnSlipRadius = true, RoundaboutRadius = true, RingWidth = true,
		RingLanes = true, RingSides = true,
		IslandStyle = true, IslandHeight = true, IslandCurbWidth = true, IslandMaterial = true, IslandColor = true,
		ApronWidth = true, ApronMaterial = true, ApronColor = true, YieldLines = true, CrosswalkSetback = true, EntryArrows = true,
		EntryArrowStyle = true, EntryArrowDot = true,
	}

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
			return a.Template ~= "Custom" or (a.TemplateName ~= nil and a.TemplateName == b.TemplateName)
		end
		-- (two-way roads have no left edge line of a one-way road's)
		local twoWay = a.TwoWay ~= false and b.TwoWay ~= false
		for k, default in DEFAULTS do
			if not LOOK_FREE[k] and not (twoWay and k == "OneWayLeftEdge") then
				local x, y = a[k], b[k]
				if x == nil then
					x = default
				end
				if y == nil then
					y = default
				end
				if not same(x, y) then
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
		return get("TwoWay") == true and get("LeftSidewalk") == get("RightSidewalk") and get("LeftBarrier") == get("RightBarrier")
			and get("LeftShoulder") == get("RightShoulder") and get("LeftBikeLane") == get("RightBikeLane")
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
			local bt = if barriersOn() then barrierTemplate() else nil
			return laneLayout(bt and bt.width).center, S.Width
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
				local okPath, pd = pcall(computePath, rec.points, tpl.reach, tpl.halfWidth, tpl.halfWidth)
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
	-- carries on from it or a road from the whole end.
	local function endFree(recs: any, id: string, at: string, half: number?): boolean
		local rec = recs[id]
		if not rec or rec.ramp or (rec.links and rec.links[at]) or (half and rec.settings.TwoWay == false) then
			return false
		end
		local style = rec.settings.Style
		if style ~= nil and style ~= "Generated" and (style ~= "Model Template" or half) then
			return false
		end
		for otherId, other in recs do
			if otherId ~= id and other.links then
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
	-- joinable); else nil (dragged away, or the end is gone or taken: an ordinary point).
	local function endAt(recs: any, id: any, at: any, q: any, half: number?, look: any?): (any, any)
		local rec = recs[id]
		if not rec or not (at == "start" or at == "finish") or not endFree(recs, id, at, half)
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
			tostring(lead.start), tostring(lead.finish), tostring(beyond.start), tostring(beyond.finish), tostring(rise.start),
			tostring(rise.finish), tostring(rec.points[1]), tostring(rec.points[#rec.points]), tostring(straight.start),
			tostring(straight.finish),
		}, "|")
	end

	-- Puts the roads joined end to end among the stored roads recs in place. A road whose end carries on from another's
	-- (rec.links[start / finish] = { id, at = that road's end }) gets its waypoint there moved onto that end (rec.points),
	-- leaves (arrives) the way that road runs there (rec.lead, see computePath) and meets its surface there: its path is
	-- raised or lowered at that end by what its end piece lacks, easing off along it (rec.lead.rise), so nothing builds up
	-- along a chain of roads. The road carried on from runs its heights on into the next waypoint (rec.lead.beyond), as
	-- if the two were one road. Both ends are marked joined (rec.linked[end] = the other road's id), so everything along
	-- the roads runs right to them. Links to a road that's gone or isn't a Generated road, or to an end another road
	-- already carries on from, are dropped (first come by id). A one-way road can carry on from either half of a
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
					if other and other ~= rec and generated(rec) and (at == "start" or at == "finish") then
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
					if across <= W / 2 + math.max(walk, 1) and past <= 2 and math.abs(up) < 3 and pr.dist < bestDist then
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
	-- on beside it): a copy, changed, where it differs.
	local function fitHalves(settings: any, links: any, recs: any): any
		if settings.TwoWay ~= false then
			-- (only a one-way road carries a half on: see resolveLinks)
			return settings
		end
		local W = tonumber(settings.Width) or DEFAULTS.Width
		local most, walks = W, {}
		for mine, link in links or {} do
			local other = type(link) == "table" and (link.half == 1 or link.half == -1) and recs[link.id]
			if other then
				local c, full = halves(other)
				local _, span = halfSpan(c, full, link.half)
				most = math.min(most, span)
				-- (running the way that half's lanes do, that side is its left)
				local along = ((link.half == 1) == (link.at == "finish")) == (mine == "start")
				walks[if along then "LeftSidewalk" else "RightSidewalk"] = true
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
		local turned = false
		do
			-- (away from the end where that half's lanes leave the road, toward it where they enter)
			local right, wrong = 0, 0
			for e, leaving in { start = true, finish = false } do
				local x = ends[e]
				if x and x.half then
					if ((x.half == 1) == (x.at == "finish")) == leaving then
						right += 1
					else
						wrong += 1
					end
				end
			end
			if wrong > 0 and right == 0 then
				local flipped = table.create(#points)
				for i = #points, 1, -1 do
					table.insert(flipped, points[i])
				end
				points, ends, turned = flipped, { start = ends.finish, finish = ends.start }, true
			end
		end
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
							r.links[e] = if link.at == other[xAt] then { id = id, at = far } else nil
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
				id = A.id, points = merged, settings = A.settings, model = A.model, links = A.links and table.clone(A.links),
				turns = A.turns,
			}
			finishAt(rec, far, A.settings)
		elseif C and sameLook(C.settings, wanted) then
			-- the road it finishes on takes it in, carried on back along the new points from its end
			local section = moved(reversed(points), wanted, C.settings)
			local merged, far = extend(C.points, ends.finish.at, section)
			rec = {
				id = C.id, points = merged, settings = C.settings, model = C.model, links = C.links and table.clone(C.links),
				turns = C.turns,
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
		rec.turned = turned or nil
		local was = tonumber(rec.settings.Width) or DEFAULTS.Width
		rec.settings = fitHalves(rec.settings, rec.links, recs)
		rec.narrowed = (tonumber(rec.settings.Width) or DEFAULTS.Width) < was - 0.05 or nil
		return rec, taken
	end

	return {
		same = same, sameLook = sameLook, symmetricLook = symmetricLook, linkPath = linkPath, pathEnd = pathEnd,
		endFree = endFree, endAt = endAt, key = linkKey, resolve = resolveLinks, snap = roadSnap, plan = planConnections,
		halves = halves, halfSpan = halfSpan, fit = fitHalves, joinable = joinable,
	}
end)()

-- Long work gives Studio a frame now and then (a build rebuilding many roads can take seconds), so Studio never stops
-- it as a script running too long: only between roads, every setting as the panel has it.
local breathe: () -> ()
do
	local last = os.clock()
	function breathe()
		if task and os.clock() - last > 1 then
			task.wait()
			last = os.clock()
		end
	end
end

-- The roundabout whose ring ramp waypoint q (under the surface by its Height Offset) lies on, or just off its edge
-- (within Plan2.RING_REACH studs: a click by its curb), at its level: its id, context and q's projection onto its
-- ring; nil if none. recs = the stored roads, ctxOf(id) = a road's context (see buildNetwork).
Plan2.RING_REACH = 6
function Plan2.nearRing(q: any, recs: any, ctxOf: any): (any, any, any)
	for id, r in recs do
		local ctx = if r.roundabout then ctxOf(id) else nil
		if ctx and ctx.join then
			local pr = ctx.hp.project(q + Vector3.new(0, ctx.heightOffset, 0))
			if pr.seg and math.abs(pr.lateral) <= ctx.W / 2 + Plan2.RING_REACH
				and math.abs(q.Y + ctx.heightOffset - pr.foot.Y) <= math.max(ctx.reach, LEVEL_GAP)
			then
				return id, ctx, pr
			end
		end
	end
	return nil, nil, nil
end

-- The road ramp rec's end `which` lies by the edge of (where a ramp end joining it would: see meetRoad, its window and
-- level), meeting it too steeply to peel off (or merge) along it - the road it names there, or else the nearest one -
-- for an intersection of its own with it (see Plan2.ringLeg; only where both make intersections, Auto Intersections):
-- its id, context and the end's projection onto it (the end lifted by its Height Offset); nil where it meets one the
-- usual way, or none. recs = the stored roads, rampCtx(id) = a road's context if a ramp can join it.
function Plan2.steepEnd(rec: any, which: string, recs: any, rampCtx: any): (any, any, any)
	local pts = rec.points
	local n = #pts
	local lanes = math.clamp(math.round(tonumber(rec.ramp.lanes) or 1), 1, 6)
	local q = if which == "finish" then pts[n] else pts[1]
	local o = if which == "finish" then pts[n - 1] else pts[2]
	local dir = if which == "finish" then q - o else o - q
	local named = rec.ramp[which]
	local best: any, bestEdge = nil, math.huge
	for id, r in recs do
		if not r.ramp and not r.roundabout and (named == nil or named == id) and #r.points >= 2 then
			-- (only roads whose waypoints come anywhere near: see findRampRoads)
			local width = tonumber(r.settings.Width) or DEFAULTS.Width
			local margin = width / 2 + lanes * width / 2 + 40
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for _, p in r.points do
				x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
			end
			local ctx = if q.X >= x0 - margin and q.X <= x1 + margin and q.Z >= z0 - margin and q.Z <= z1 + margin
				then rampCtx(id)
				else nil
			if ctx and ctx.join then
				local lq = q + Vector3.new(0, ctx.heightOffset, 0)
				local pr = ctx.hp.project(lq)
				if pr.seg then
					local edge = math.abs(pr.lateral) - ctx.W / 2
					local lo, hi = joinWindow(ctx, if pr.lateral >= 0 then 1 else -1, lanes)
					if edge >= lo and edge <= hi and math.abs(lq.Y - pr.foot.Y) <= LEVEL_GAP then
						if meetRoad(ctx, lq, dir, lanes) then
							return nil, nil, nil
						elseif math.abs(edge) < bestEdge then
							best, bestEdge = { id, ctx, pr }, math.abs(edge)
						end
					end
				end
			end
		end
	end
	if best then
		return best[1], best[2], best[3]
	end
	return nil, nil, nil
end

-- A ramp (rec) whose free end (joining no road) lies on a roundabout's ring (or just off its edge, see Plan2.nearRing)
-- carries on into it as an entry (or out of it, at its start): its last stretch, up to 40 studs (no more than half the
-- ramp), becomes a short straight road of the ramp's own look (its settings as the ramp lays out: see rampPlan) joining
-- the ring as any road does (its end moved onto the ring, a stud in from its edge, if it lay further out), built with
-- the ramp and never stored, the ramp arriving at it along it. The same where its end lies by a road's edge but meets
-- it too steeply to peel off along it (see Plan2.steepEnd): that stretch joins the road at an intersection of its own.
-- recs = the stored roads, ctxOf / rampCtx their contexts (see buildNetwork). Returns { leg = that road's record (id =
-- the ramp's .. "~ring" / "~road", carrying on from the ramp end to end), ring = the id of the ring (or road) it joins,
-- kind = "ring" / "road", at = the ramp's end there ("start" / "finish"), trimmed = the ramp's record without that
-- stretch (flushEnd = { at, t = the leg's heading }), plan = its rampPlan }, or nil.
function Plan2.ringLeg(rec: any, recs: any, ctxOf: any, rampCtx: any): any
	local pts = rec.points
	local n = #pts
	if not rec.ramp or n < 2 then
		return nil
	end
	for _, which in { "finish", "start" } do
		local other = rec.ramp[which]
		local q = if which == "finish" then pts[n] else pts[1]
		local ringId: any, ring: any, pr: any = nil, nil, nil
		if not (other and rampCtx(other)) then
			ringId, ring, pr = Plan2.nearRing(q, recs, ctxOf)
		end
		local kind = "ring"
		if not ringId then
			ringId, ring, pr = Plan2.steepEnd(rec, which, recs, rampCtx)
			kind = "road"
		end
		if ringId and math.abs(pr.lateral) > ring.W / 2 - 1 then
			-- (onto the ring, a stud in from its edge)
			local out = Vector3.new(q.X - pr.foot.X, 0, q.Z - pr.foot.Z)
			if out.Magnitude > 1e-6 then
				local on = pr.foot + out.Unit * math.max(ring.W / 2 - 1, 0)
				q = Vector3.new(on.X, q.Y, on.Z)
			end
		end
		if ringId then
			-- (the ramp's waypoints lie under its surface by the Height Offset of the road whose look it takes)
			local lookId = rec.ramp.start or rec.ramp.finish
			local look = if lookId then rampCtx(lookId) else nil
			if not look then
				return nil
			end
			-- walk back from that end (right on the ring's surface) along the ramp's points to where the leg starts
			local total = 0
			for k = 2, n do
				total += (pts[k] - pts[k - 1]).Magnitude
			end
			local want = math.min(40, total / 2)
			local order = table.create(n)
			for k = 1, n do
				order[k] = if which == "finish" then pts[n + 1 - k] else pts[k]
			end
			order[1] = Vector3.new(q.X, surfaceHeight(ctxOf(ringId), q) - look.heightOffset, q.Z)
			local walked, split, cut = 0, nil, nil
			for k = 2, n do
				local len = (order[k] - order[k - 1]).Magnitude
				if walked + len >= want and len > 1e-6 then
					split, cut = order[k - 1]:Lerp(order[k], (want - walked) / len), k
					break
				end
				walked += len
			end
			if not split or want < 10 then
				return nil
			end
			-- (level with the ring there: the leg's straight run in to it lies on the ring's surface, see stretchPath)
			split = Vector3.new(split.X, order[1].Y, split.Z)
			-- (order[1..cut-1] lie on the leg, from the ring out; the ramp keeps split and order[cut..n]); the leg runs straight
			-- from the ramp's end to the ring, the ramp arriving there along it (rec.flushEnd, see rampPlan)
			local legPts, rampPts = { order[1], split }, { split }
			for k = cut, n do
				table.insert(rampPts, order[k])
			end
			local function reversed(list: { any }): { any }
				local out = table.create(#list)
				for k = #list, 1, -1 do
					table.insert(out, list[k])
				end
				return out
			end
			-- (each in the ramp's own direction of travel)
			if which == "finish" then
				legPts, rampPts = reversed(legPts), reversed(rampPts)
			end
			local way = legPts[2] - legPts[1]
			if way.Magnitude < 1e-3 then
				return nil
			end
			local trimmed = table.clone(rec)
			trimmed.points = rampPts
			trimmed.flushEnd = { at = which, t = way.Unit }
			local ok, plan = pcall(rampPlan, trimmed, rampCtx)
			if not ok or not plan then
				return nil
			end
			local set = table.clone(plan.SR)
			set.Style, set.AutoIntersections, set.MarkingStyle = "Generated", true, "Parts"
			set.LeftBarrier, set.RightBarrier = plan.bt ~= nil, plan.bt ~= nil
			-- (carrying on from the ramp there: leaving it its way, its height there kept, see computePath and stretchPath)
			local joint = if which == "finish" then "start" else "finish"
			local leg = {
				id = rec.id .. "~" .. kind,
				points = legPts,
				settings = set,
				linked = { [joint] = rec.id },
				lead = { [joint] = way.Unit },
			}
			return { leg = leg, ring = ringId, kind = kind, at = which, trimmed = trimmed, plan = plan }
		end
	end
	return nil
end

-- Builds target (a road or ramp record: id, points, settings, ramp params, model it replaces, links) and rebuilds what
-- it connects to: a road's ramps follow it, the roads a ramp joins get their openings, the roads a road meets (or met
-- before) rebuild their intersections, and the roads it carries on from or into end to end (see resolveLinks) meet it
-- there, those carrying on from it moving with it. recs = every stored road by id. Returns { { rec, model, stats } }
-- for each new model (target first), not yet parented.
local function buildNetwork(target: any, recs: any)
	-- (each template analyzed once for all of it)
	if not TemplateRoad.kept then
		return TemplateRoad.batch(buildNetwork, target, recs)
	end
	local before = recs[target.id]
	-- how each road is laid out before (see Connect.key; worked out on copies, leaving the records as they are), to tell
	-- which change with the target: those it carries on from (their heights run on into it), those carrying on from it,
	-- and so on
	local laidOut = {}
	do
		local copies = {}
		for id, rec in recs do
			copies[id] = table.clone(rec)
		end
		Connect.resolve(copies)
		for id, rec in copies do
			laidOut[id] = Connect.key(rec)
		end
	end
	breathe()
	recs[target.id] = target
	Connect.resolve(recs)
	-- (each road's turn lanes found at its junctions afresh, see Plan2.matchTurns)
	for _, rec in recs do
		rec.turnsBy, rec.turnsTaken = nil, nil
	end
	breathe()
	local contexts = {}
	-- (a road's context where it meets others: a Generated road's, or a template road's)
	local function ctxOf(id)
		if contexts[id] == nil then
			local rec = recs[id]
			contexts[id] = if rec and not rec.ramp then roadContext(rec) or TemplateRoad.context(rec) or false else false
		end
		return contexts[id] or nil
	end
	-- (one a ramp can join: a Generated road's)
	local function rampCtx(id)
		local ctx = ctxOf(id)
		return if ctx and not ctx.template then ctx else nil
	end
	local roads, ramps = {}, {}
	-- intersections: each road's with every other (worked out once per pair)
	local joinCache, joinsOf = {}, {}
	local function joinsFor(id: string): any
		if joinsOf[id] == nil then
			joinsOf[id] = roadJoins(id, recs, ctxOf, joinCache)
		end
		return joinsOf[id]
	end
	-- ramps ending on a roundabout carry on into it as an entry of their own, built with them (see Plan2.ringLeg), as do
	-- those ending by a road too steeply to peel off along it: those roads stand among the others while this builds
	-- (never stored), for the ring (or road) to open for them
	local legs, legIds = {}, {}
	for id, rec in recs do
		if rec.ramp then
			local info = Plan2.ringLeg(rec, recs, ctxOf, rampCtx)
			if info then
				legs[id], legIds[info.leg.id] = info, true
			end
		end
	end
	for _, info in legs do
		recs[info.leg.id] = info.leg
	end
	if target.ramp then
		ramps[target.id] = true
		for _, which in { "start", "finish" } do
			local id = target.ramp[which]
			if id and rampCtx(id) then
				roads[id] = true
			end
		end
	else
		roads[target.id] = true
		for id, rec in recs do
			if rec.ramp and (rec.ramp.start == target.id or rec.ramp.finish == target.id) then
				ramps[id] = true
				for _, which in { "start", "finish" } do
					local other = rec.ramp[which]
					if other and rampCtx(other) then
						roads[other] = true
					end
				end
			end
		end
		-- the roads it meets now, and those it met before (whose openings for it go)
		for other in joinsFor(target.id).partners do
			roads[other] = true
		end
		for _, other in (before and before.joins) or {} do
			if recs[other] and not recs[other].ramp then
				roads[other] = true
			end
		end
		-- the roads it carries on from or into end to end, now or before (their ends change), and the roads carrying on
		-- from it (and from those, and so on), which move with it
		for _, e in { "start", "finish" } do
			local partner = target.linked and target.linked[e]
			if partner and recs[partner] then
				roads[partner] = true
			end
			-- (and both one-way roads carrying its halves on there)
			for _, id in (target.halves and target.halves[e]) or {} do
				if recs[id] then
					roads[id] = true
				end
			end
			local link = before and before.links and before.links[e]
			if type(link) == "table" and recs[link.id] and not recs[link.id].ramp then
				roads[link.id] = true
			end
		end
		local moving = { [target.id] = true }
		for id, rec in recs do
			if laidOut[id] ~= nil and laidOut[id] ~= Connect.key(rec) and not rec.ramp then
				moving[id], roads[id] = true, true
			end
		end
		local grew = true
		while grew do
			grew = false
			for id, rec in recs do
				if not moving[id] and rec.linked and rec.links then
					for _, e in { "start", "finish" } do
						local link = rec.links[e]
						if type(link) == "table" and moving[link.id] and rec.linked[e] then
							moving[id], roads[id], grew = true, true, true
						end
					end
				end
			end
		end
		-- and what those meet: the roads they meet (or met), their ramps (and the roads those join), the roads they carry
		-- on from or into
		for id in moving do
			local rec = recs[id]
			if id ~= target.id and rec then
				for other in joinsFor(id).partners do
					roads[other] = true
				end
				for _, other in rec.joins or {} do
					if recs[other] and not recs[other].ramp then
						roads[other] = true
					end
				end
				for _, partner in rec.linked or {} do
					if recs[partner] then
						roads[partner] = true
					end
				end
				for _, ids in rec.halves or {} do
					for _, partner in ids do
						if recs[partner] then
							roads[partner] = true
						end
					end
				end
				for rampId, ramp in recs do
					if ramp.ramp and (ramp.ramp.start == id or ramp.ramp.finish == id) then
						ramps[rampId] = true
						for _, which in { "start", "finish" } do
							local other = ramp.ramp[which]
							if other and rampCtx(other) then
								roads[other] = true
							end
						end
					end
				end
			end
		end
	end
	-- (a ramp with an entry into a roundabout (or a road) rebuilds with that ring, the ring with it: it opens for the entry)
	for id, info in legs do
		if ramps[id] or roads[info.ring] then
			ramps[id], roads[info.ring] = true, true
		end
	end
	-- every ramp on a road being rebuilt shapes that road's openings, rebuilt itself or not
	local all = {}
	for id in roads do
		ctxOf(id)
	end
	local plans = {}
	for id, rec in recs do
		if rec.ramp and (ramps[id] or roads[rec.ramp.start or false] or roads[rec.ramp.finish or false]) then
			-- (one carrying on into a roundabout: without its entry, its end there flush with that entry's)
			local plan = if legs[id] then legs[id].plan else rampPlan(rec, rampCtx)
			if plan then
				if legs[id] then
					plan.flush = { [legs[id].at] = true }
				end
				plans[id] = plan
			elseif id == target.id then
				error("The ramp doesn't meet the edge of a Generated road (with part markings) at either end.", 0)
			end
		end
	end
	local function addOpenings(into, from)
		for side, list in from do
			into[side] = into[side] or {}
			table.move(list, 1, #list, #into[side] + 1, into[side])
		end
	end
	local function emitRoad(id)
		local rec = recs[id]
		local linked = rec.linked or {}
		local opts = {
			lineRanges = {}, barrierGaps = {}, shoulderGaps = {}, sidewalkGaps = {}, bikeRanges = {}, bikePast = {},
			platformGaps = {},
			linkStart = linked.start ~= nil, linkFinish = linked.finish ~= nil,
			followStart = rec.lead ~= nil and rec.lead.start ~= nil, followFinish = rec.lead ~= nil and rec.lead.finish ~= nil,
		}
		-- the road it carries on into end to end there, as seen from this one (its right on this one's right), for meeting
		-- a wider one (see buildGenerated)
		for _, e in { "start", "finish" } do
			local other = if linked[e] and recs[linked[e]] then ctxOf(linked[e]) else nil
			local link = rec.links and rec.links[e]
			local half = if type(link) == "table" and link.id == linked[e] then link.half else nil
			local ownCtx = if rec.halves and rec.halves[e] then ctxOf(id) else nil
			if ownCtx then
				-- one-way roads carry its halves on there: center lines without a median between them part (or move) to
				-- meet their left edge lines, where those lie (with a median, those meet its lines instead: see below)
				local L, cs = ownCtx.layout, ownCtx.centers
				if #cs >= 1 and L.median <= 1e-3 then
					local function meets(side: number): number
						-- (the partner's edge line toward this road's middle, from the middle of its lanes, at least half a
						-- line's width out; this road's own line there without one)
						local pc = rec.halves[e][side] and ctxOf(rec.halves[e][side])
						for pe, l in (pc and pc.rec.links) or {} do
							if type(l) == "table" and l.id == id and l.at == e and l.half == side then
								local sp = if (pe == "start") == (e == "finish") then 1 else -1
								local _, Wh = Connect.halfSpan(L.center, ownCtx.W, side)
								return math.max(Wh / 2 - edgeLineAt(pc.layout, -sp * side), ownCtx.lw / 2)
							end
						end
						return if #cs >= 2 then (if side > 0 then cs[#cs] else -cs[1]) else 0
					end
					opts.merge = opts.merge or {}
					opts.merge[e] = {
						W = ownCtx.W, edge = { [1] = L.innerR, [-1] = L.innerL }, center = L.center, median = 0, laneW = L.laneW,
						centers = { -meets(-1), meets(1) }, perDir = ownCtx.perDir, twoWay = true, fixed = true,
						sidewalk = ownCtx.sidewalk, barrier = ownCtx.barrier, shoulder = ownCtx.shoulderParts, bike = ownCtx.bike,
						bikeOut = ownCtx.bikeOut,
						platform = ownCtx.platform,
					}
				end
			elseif other and half and other.twoWay and ctxOf(id) then
				-- this one-way road carries on half `half` of a two-way road there (from the middle of it, see
				-- Connect.halves): that half, as a one-way road seen from this one: its edge line on the outside, and on the
				-- side toward that road's middle its median's line (without one, its center line parts to meet this one's
				-- own edge line there, see above); its lanes theirs
				local own0, path = rec.points[if e == "start" then 1 else #rec.points], other.pd.path
				local function apart(q: any): number
					return Vector3.new(q.X - own0.X, 0, q.Z - own0.Z).Magnitude
				end
				local s = if (e == "start") == (apart(path[#path]) <= apart(path[1])) then 1 else -1
				local L = other.layout
				local c, inner = L.center, edgeLineAt(L, half)
				local mid = (c + half * other.W / 2) / 2
				local P = s * (half * inner - mid)
				-- (k: the side its edge line lies on, as seen from this one)
				local k = if P > 0 then 1 else -1
				local edge = { [k] = math.abs(P) }
				edge[-k] = if L.median > 1e-3
					then math.abs(s * (c + half * L.median - mid))
					else edgeLineAt(ctxOf(id).layout, -k)
				local function outer(t: any): any
					return { [k] = t[half] == true, [-k] = false }
				end
				opts.merge = opts.merge or {}
				opts.merge[e] = {
					W = other.W / 2 - half * c, edge = edge, center = s * ((c + half * (L.median + inner)) / 2 - mid), median = 0,
					laneW = L.laneW, centers = {}, perDir = other.perDir, twoWay = false, fixed = true,
					sidewalk = outer(other.sidewalk), barrier = outer(other.barrier), shoulder = outer(other.shoulderParts),
					bike = outer(other.bike), bikeOut = outer(other.bikeOut or {}), platform = other.platform,
				}
			elseif other then
				local own, path = rec.points[if e == "start" then 1 else #rec.points], other.pd.path
				local function apart(q: any): number
					return Vector3.new(q.X - own.X, 0, q.Z - own.Z).Magnitude
				end
				-- (running the same way: one's start on the other's finish)
				local s = if (e == "start") == (apart(path[#path]) <= apart(path[1])) then 1 else -1
				local L = other.layout
				opts.merge = opts.merge or {}
				opts.merge[e] = {
					W = other.W,
					edge = { [1] = edgeLineAt(L, s), [-1] = edgeLineAt(L, -s) },
					center = s * L.center,
					median = L.median,
					laneW = L.laneW,
					centers = (function(): { number }
						local list = {}
						for _, c in other.centers do
							table.insert(list, s * c)
						end
						table.sort(list)
						return list
					end)(),
					perDir = other.perDir,
					twoWay = other.twoWay,
					sidewalk = { [1] = other.sidewalk[s], [-1] = other.sidewalk[-s] },
					barrier = { [1] = other.barrier[s], [-1] = other.barrier[-s] },
					shoulder = { [1] = other.shoulderParts[s], [-1] = other.shoulderParts[-s] },
					bike = { [1] = other.bike[s], [-1] = other.bike[-s] },
					bikeOut = { [1] = (other.bikeOut or {})[s] == true, [-1] = (other.bikeOut or {})[-s] == true },
					platform = other.platform,
				}
			end
		end
		for _, plan in plans do
			local o = plan.openings[id]
			if o then
				addOpenings(opts.lineRanges, o.lineRanges)
				addOpenings(opts.barrierGaps, o.barrierGaps)
				addOpenings(opts.shoulderGaps, o.shoulderGaps)
				addOpenings(opts.sidewalkGaps, o.sidewalkGaps)
				addOpenings(opts.bikeRanges, o.bikeRanges or {})
				addOpenings(opts.bikePast, o.bikePast or {})
				addOpenings(opts.platformGaps, o.platformGaps or {})
			end
		end
		local model, stats = buildRoadModel(recs[id], ctxOf(id), opts, joinsFor(id))
		return model, stats
	end
	-- a ramp with its entry into a roundabout (or a road it meets too steeply to peel off along) inside it (see
	-- Plan2.ringLeg)
	local function emitRampWithLeg(id: string): (any, any)
		local model, stats = emitRamp(plans[id])
		local info = legs[id]
		if info then
			local legModel, legStats = emitRoad(info.leg.id)
			legModel.Name = if info.kind == "road" then "RoadEntry" else "RingEntry"
			legModel.Parent = model
			for k, v in legStats do
				if type(v) == "number" and type(stats[k]) == "number" then
					stats[k] += v
				end
			end
		end
		return model, stats
	end
	if not target.ramp then
		local model, stats = emitRoad(target.id)
		table.insert(all, { rec = recs[target.id], model = model, stats = stats })
	else
		local model, stats = emitRampWithLeg(target.id)
		table.insert(all, { rec = target, model = model, stats = stats })
	end
	for id in roads do
		if id ~= target.id and not legIds[id] then
			breathe()
			local model, stats = emitRoad(id)
			table.insert(all, { rec = recs[id], model = model, stats = stats })
		end
	end
	for id in ramps do
		if id ~= target.id and plans[id] then
			breathe()
			local model, stats = emitRampWithLeg(id)
			table.insert(all, { rec = recs[id], model = model, stats = stats })
		end
	end
	-- (the entries stand among the roads no longer)
	for legId in legIds do
		recs[legId] = nil
	end
	for _, b in all do
		-- remember who a road meets, so rebuilding it later rebuilds them too even after it has moved away
		if not b.rec.ramp then
			local ids = {}
			for other in joinsFor(b.rec.id).partners do
				if not legIds[other] then
					table.insert(ids, other)
				end
			end
			table.sort(ids)
			b.rec.joins = ids
			-- (and its turn lanes as they now lie: see Plan2.settleTurns)
			Plan2.settleTurns(b.rec)
		end
		writeRoad(b.model, b.rec)
	end
	-- The roads the target (a road) crosses or ends on with no intersection there, as roadJunctions would find one were
	-- Auto Intersections on for both: they overlap (it's off for one of them, or one can't make them: a Generated road
	-- with texture markings). Counted, for the panel to say so.
	local overlaps = 0
	if not target.ramp then
		local function box(rec: any): (number, number, number, number)
			local pad = TemplateRoad.reach(rec.settings) + (tonumber(rec.settings.JoinDistance) or 4) + 4
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for _, p in rec.points do
				x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
			end
			return x0 - pad, z0 - pad, x1 + pad, z1 + pad
		end
		-- (its layout as one taking part in intersections, whether it does or not)
		local function shape(rec: any): any
			local c = ctxOf(rec.id)
			if not c and #rec.points >= 2 then
				c = withSettings(rec.settings, function(): any
					if S.Style ~= "Generated" then
						return nil
					end
					local halfW = S.Width / 2
					local ok, pd = pcall(computePath, rec.points, halfW * math.tan(math.rad(S.MiterLimit) / 2), halfW, nil, rec.lead)
					return if ok then { rec = rec, pd = pd, hp = pathHelper(pd), W = S.Width, reach = S.JoinDistance } else nil
				end)
			end
			return if c then setmetatable({ join = true }, { __index = c }) else nil
		end
		local own, mine = ctxOf(target.id), nil
		local ax0, az0, ax1, az1 = box(target)
		local linked = target.linked or {}
		for id, rec in recs do
			if id ~= target.id and not rec.ramp and #rec.points >= 2 and linked.start ~= id and linked.finish ~= id
				and not (rec.linked and (rec.linked.start == target.id or rec.linked.finish == target.id))
			then
				local bx0, bz0, bx1, bz1 = box(rec)
				local real = if bx1 >= ax0 and ax1 >= bx0 and bz1 >= az0 and az1 >= bz0 then ctxOf(id) else false
				if real ~= false and not (own and own.join and real and real.join) then
					mine = mine or shape(target)
					local other = shape(rec)
					if mine and other and #roadJunctions(mine, other) > 0 then
						overlaps += 1
					end
				end
			end
		end
	end
	return all, overlaps
end

-- The roads ramp points meet at their start (exit) and end (entrance): road ids, from the stored roads recs.
-- ctxOf(id) (optional) = that road's context, for reusing ones already worked out.
local function findRampRoads(points: any, lanes: any, recs: any, ctxOf: any?): (any, any)
	local found = {}
	local n = #points
	if n < 2 then
		return nil, nil
	end
	-- only roads whose waypoints come anywhere near either end are worth laying out
	local function near(rec)
		local width = tonumber(rec.settings.Width) or DEFAULTS.Width
		local margin = width / 2 + lanes * width / 2 + 40
		local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
		for _, p in rec.points do
			x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Z), math.max(x1, p.X), math.max(z1, p.Z)
		end
		for _, q in { points[1], points[n] } do
			if q.X >= x0 - margin and q.X <= x1 + margin and q.Z >= z0 - margin and q.Z <= z1 + margin then
				return true
			end
		end
		return false
	end
	-- (an end on a roundabout, or just off its edge, joins no road: it comes into the ring as an entry, see Plan2.ringLeg)
	local ctxFor = ctxOf or function(id: string): any
		return if recs[id] then roadContext(recs[id]) else nil
	end
	local onRing = {
		start = (Plan2.nearRing(points[1], recs, ctxFor)) ~= nil,
		finish = (Plan2.nearRing(points[n], recs, ctxFor)) ~= nil,
	}
	for _, rec: any in recs do
		if not rec.ramp and not rec.roundabout and near(rec) then
			local ctx: any = if ctxOf then ctxOf(rec.id) else roadContext(rec)
			if ctx then
				local lift = Vector3.new(0, ctx.heightOffset, 0)
				for _, e: any in { { "start", points[1], points[2] - points[1] }, { "finish", points[n], points[n] - points[n - 1] } } do
					local att: any = if onRing[e[1]] then nil else meetRoad(ctx, e[2] + lift, e[3], lanes)
					local edge: number = if att then math.abs(att.edge) else math.huge
					if att and (not found[e[1]] or edge < found[e[1]].edge) then
						found[e[1]] = { id = rec.id, edge = edge }
					end
				end
			end
		end
	end
	return found.start and found.start.id, found.finish and found.finish.id
end

-- The road a ramp's end at q would join, for placing ramp points by clicking: q is on a road's surface or the ground
-- beside it (or with waypoint, q is a ramp waypoint: below the surface by the road's Height Offset), within a ramp's
-- reach of its edge (as for meetRoad, its direction aside). ctxOf(id) = that road's context, nil if a ramp can't join
-- it. Returns { id, side, s, loop (its length if a loop), point = the junction as a waypoint (centred on the ramp's
-- lanes beside the edge, level with the road's edge there), heading (unit, along the road), width (the ramp's) }, or
-- nil.
local function rampSnap(q: any, lanes: number, recs: any, ctxOf: any, waypoint: boolean?): any
	-- (on a roundabout, or just off its edge, it joins none: it comes into the ring, see Plan2.ringLeg)
	if Plan2.nearRing(q, recs, ctxOf) then
		return nil
	end
	local best, bestEdge = nil, math.huge
	for id, rec in recs do
		local ctx = if rec.ramp or rec.roundabout then nil else ctxOf(id)
		if ctx then
			local pr = ctx.hp.project(q)
			local side = if pr.lateral >= 0 then 1 else -1
			local edge = math.abs(pr.lateral) - ctx.W / 2
			local lo, hi = joinWindow(ctx, side, lanes)
			-- a click lands on the road's surface, or on the ground where its waypoints lie
			local level = pr.seg ~= nil
				and (math.abs(q.Y + ctx.heightOffset - pr.foot.Y) <= LEVEL_GAP
					or (not waypoint and math.abs(q.Y - pr.foot.Y) <= LEVEL_GAP))
			if level and edge >= lo and edge <= hi and math.abs(edge) < bestEdge then
				local laneW = ctx.layout.laneW
				local base, sg = ctx.hp.point(pr.s)
				local line = edgeLineAt(ctx.layout, side)
				-- (its lanes past a bike lane there, see Plan2.rampLanes)
				local from = Plan2.rampLanes(ctx, side)
				local onLine = base + sg.r * (side * (from + lanes * laneW / 2))
				local flat = Vector3.new(sg.d.X, 0, sg.d.Z)
				best, bestEdge = {
					id = id,
					side = side,
					s = pr.s,
					loop = if ctx.hp.closed then ctx.hp.total else nil,
					point = Vector3.new(onLine.X, edgeHeight(ctx, pr.s, side) - ctx.heightOffset, onLine.Z),
					heading = if flat.Magnitude > 1e-6 then flat.Unit else Vector3.xAxis,
					width = lanes * laneW + 2 * (ctx.W / 2 - line
						- Plan2.bikeRoom(ctx.rec.settings, ctx.bt and ctx.bt.width, side, ctx.layout)),
				}, math.abs(edge)
			end
		end
	end
	return best
end

-- Why ramp points meet no road's edge (for the error): what's off at each end, against the nearest road a ramp can
-- join (ctxOf(id) = its context, nil if a ramp can't join it).
local function explainRampMiss(points: any, lanes: number, recs: any, ctxOf: any): string
	local roads, others = {}, 0
	for id, rec in recs do
		if not rec.ramp then
			local ctx = ctxOf(id)
			if ctx then
				table.insert(roads, ctx)
			else
				others += 1
			end
		end
	end
	if #roads == 0 then
		return if others > 0
			then "A ramp joins a highway built as Road Style: Generated with Markings As: Parts, and none of the roads "
				.. "here is one. Build (or rebuild) the highway that way first."
			else "There's no highway for the ramp to join: build the highway first (Road Style: Generated, Markings As: "
				.. "Parts), then the ramp."
	end
	local n = #points
	local notes = {}
	-- the first point leaves a road (an exit), the last joins one (an entrance)
	for _, e in { { 1, 2, true }, { n, n - 1, false } } do
		local k, other, leaves = e[1], e[2], e[3]
		local q = points[k]
		local best, bestOff = nil, math.huge
		for _, ctx in roads do
			local lq = q + Vector3.new(0, ctx.heightOffset, 0)
			local pr = ctx.hp.project(lq)
			if pr.seg then
				local edge = math.abs(pr.lateral) - ctx.W / 2
				local lo, hi = joinWindow(ctx, if pr.lateral >= 0 then 1 else -1, lanes)
				local dy = lq.Y - pr.foot.Y
				-- roughly how far it is from joining that road
				local off = math.max(edge - hi, lo - edge, 0) + math.max(math.abs(dy) - LEVEL_GAP, 0)
				if off < bestOff then
					best, bestOff = { ctx = ctx, pr = pr, edge = edge, dy = dy, lo = lo, hi = hi }, off
				end
			end
		end
		if best then
			if best.edge > best.hi then
				table.insert(notes, string.format(
					"point %d is %.1f studs out from the nearest highway's edge (at most %.1f)", k, best.edge, best.hi))
			elseif best.edge < best.lo then
				table.insert(notes, string.format(
					"point %d is %.1f studs in from the nearest highway's edge, over its inner lanes (at most %.1f)",
					k, -best.edge, -best.lo))
			elseif math.abs(best.dy) > LEVEL_GAP then
				table.insert(notes, string.format("point %d is %.1f studs %s the highway (at most %d)", k,
					math.abs(best.dy), if best.dy > 0 then "above" else "below", LEVEL_GAP))
			else
				local sg = best.ctx.pd.segs[best.pr.seg]
				local d = if leaves then points[other] - q else q - points[other]
				local f, fd = Vector3.new(sg.d.X, 0, sg.d.Z), Vector3.new(d.X, 0, d.Z)
				local angle = 90
				if f.Magnitude > 1e-3 and fd.Magnitude > 1e-3 then
					angle = math.deg(math.acos(math.clamp(math.abs(f.Unit:Dot(fd.Unit)), 0, 1)))
				end
				table.insert(notes, string.format(
					"at point %d the ramp %s the highway at %.0f degrees, but it has to run along it there (within "
						.. "75): move point %d further along the highway",
					k, if leaves then "leaves" else "joins", angle, other))
			end
		end
	end
	return "The ramp doesn't start or end at a highway's edge: " .. table.concat(notes, "; ") .. ". (Placing ramp "
		.. "points by clicking the highway near its edge puts them in the right spot.)"
end

-- Whether ramp points would build, without building anything: true and what the ramp does, or false and the
-- problem. params = { lanes, taper, laneLength, start?, finish? } as for build: the ids of the roads its ends join,
-- else found from the points. recs and ctxOf as for findRampRoads.
local function checkRamp(points: any, params: any, recs: any, ctxOf: any): (boolean, string)
	local lanes = math.clamp(math.round(tonumber(params.lanes) or 1), 1, 6)
	local start: any, finish: any = params.start, params.finish
	if not (start or finish) then
		start, finish = findRampRoads(points, lanes, recs, ctxOf)
	end
	if not (start or finish) then
		return false, explainRampMiss(points, lanes, recs, ctxOf)
	end
	local ok: boolean, plan: any = pcall(rampPlan, {
		id = "",
		points = points,
		settings = {},
		ramp = { lanes = lanes, taper = params.taper, laneLength = params.laneLength, start = start, finish = finish },
	}, ctxOf)
	if not ok then
		return false, tostring(plan)
	end
	if not plan then
		return false, "The ramp doesn't meet a highway's edge at either end."
	end
	local said = {}
	local plural = if lanes > 1 then "s" else ""
	for _, which in { "start", "finish" } do
		local e: any = plan.ends[which]
		if e then
			-- which way it turns off (or comes in), as the driver on the ramp sees it
			local side = if e.att.side * e.att.tau > 0 then "right" else "left"
			table.insert(said, if e.isExit
				then string.format("leaves the highway to the %s, its lane%s opening along the %.0f studs of highway before "
					.. "point 1", side, plural, e.rg.Lr)
				else string.format("joins the highway from the %s, its lane%s merging along the %.0f studs of highway after "
					.. "point %d", side, plural, e.rg.Lr, #points))
		elseif (Plan2.steepEnd({ points = points, ramp = { lanes = lanes, [which] = if which == "start" then start else finish } },
			which, recs, ctxOf)) ~= nil
		then
			-- (by a road's edge, too steep there to run along it: an intersection of its own, see Plan2.ringLeg)
			table.insert(said, string.format("%s the road by point %d at an intersection of its own (it meets it too "
				.. "steeply there to %s along it)", if which == "start" then "leaves" else "joins",
				if which == "start" then 1 else #points, if which == "start" then "peel off" else "merge"))
		end
	end
	return true, "The ramp " .. table.concat(said, ", and ") .. "."
end

--------------------------------------------------------------------------------
-- Placed points
--------------------------------------------------------------------------------

-- The parts in a Model/Folder, in order: by their RoadPointIndex attribute, else by the number in their name (one like
-- "3.5" goes between 3 and 4).
local function sortedParts(container: any): { any }
	local parts = {}
	for _, c in container:GetChildren() do
		if c:IsA("BasePart") then
			table.insert(parts, c)
		end
	end
	local function key(p)
		return p:GetAttribute("RoadPointIndex") or tonumber(p.Name:match("%d+%.?%d*")) or math.huge
	end
	table.sort(parts, function(a, b)
		return key(a) < key(b)
	end)
	return parts
end

-- Saved road points: a road's waypoints kept as parts numbered in order (named 1, 2, ..., each number shown over it),
-- each road's in a Folder of its own (RoadPointsOf = its id, RoadPointsData = its data as saved, see writeRoad), to see,
-- move, add to or take from, and build that road through again (the panel's Build Road From Selection).
local SavedPoints: any = { FOLDER = "Saved Road Points" }

-- Shows number k over point part p (always on top, so it reads through the road).
function SavedPoints.label(p: any, k: number)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(40, 20)
	gui.StudsOffset = Vector3.new(0, 2.5, 0)
	gui.AlwaysOnTop = true
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.SourceSansBold
	text.TextSize = 18
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0
	text.Text = tostring(k)
	text.Parent = gui
	gui.Parent = p
end

-- Saves the waypoints of road models `models` under parent, each road's in a Folder named for it ("Road 3", "Ramp 1":
-- numbered as first saved), replacing the points a road already had saved there. Roundabouts are left out (one is
-- placed again rather than moved point by point). Returns the folders saved and how many roads were left out.
function SavedPoints.save(models: { any }, parent: any): ({ any }, number)
	local existing, counts = {}, { Road = 0, Ramp = 0 }
	for _, f in parent:GetChildren() do
		local of = f:GetAttribute("RoadPointsOf")
		if type(of) == "string" then
			existing[of] = f
			local kind, k = f.Name:match("^(%a+) (%d+)$")
			if kind and counts[kind] then
				counts[kind] = math.max(counts[kind], tonumber(k) or 0)
			end
		end
	end
	local saved, skipped = {}, 0
	for _, m in models do
		local rec = readRoad(m)
		if rec and rec.roundabout then
			skipped += 1
		elseif rec and #rec.points >= 2 then
			local folder = existing[rec.id]
			if folder then
				for _, c in folder:GetChildren() do
					c.Parent = nil
				end
			else
				local kind = if rec.ramp then "Ramp" else "Road"
				counts[kind] += 1
				folder = Instance.new("Folder")
				folder.Name = kind .. " " .. counts[kind]
				folder:SetAttribute("RoadPointsOf", rec.id)
				existing[rec.id] = folder
			end
			folder:SetAttribute("RoadPointsData", m:GetAttribute(DATA_ATTR))
			for k, at in rec.points do
				local p = Instance.new("Part")
				p.Name = tostring(k)
				p.Shape = Enum.PartType.Ball
				p.Size = Vector3.one * 2
				p.Material = Enum.Material.Neon
				p.Color = Color3.fromRGB(0, 170, 255)
				p.Anchored = true
				p.CanCollide = false
				p.CanTouch = false
				p.CastShadow = false
				p.CFrame = CFrame.new(at)
				SavedPoints.label(p, k)
				p.Parent = folder
			end
			folder.Parent = parent
			table.insert(saved, folder)
		end
	end
	return saved, skipped
end

-- The saved points folder inst is (or the one a point part inst lies in), or nil.
function SavedPoints.folderOf(inst: any): any
	local f = if inst and inst:IsA("BasePart") then inst.Parent else inst
	return if f and type(f:GetAttribute("RoadPointsOf")) == "string" then f else nil
end

-- What a saved points folder's road is built again from: { id, points (its parts' positions, in order), settings, ramp,
-- turns (as saved: nil where it kept none) }.
function SavedPoints.read(folder: any): any
	local points = {}
	for _, p in sortedParts(folder) do
		table.insert(points, p.CFrame.Position)
	end
	local data: any = {}
	local raw = folder:GetAttribute("RoadPointsData")
	if type(raw) == "string" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(decoded) == "table" then
			data = decoded
		end
	end
	return {
		id = folder:GetAttribute("RoadPointsOf"),
		points = points,
		settings = if type(data.settings) == "table" then data.settings else nil,
		ramp = if type(data.ramp) == "table" then data.ramp else nil,
		turns = if type(data.turns) == "table" then data.turns else nil,
	}
end

-- The way a road through points pts runs at each (unit, in plan): along the bisector of its turn there, along the
-- road at an open end; fixed[k] (if given) instead at point k. nil where it can't tell (a lone point).
local function pointHeadings(pts: { any }, closed: boolean, fixed: any?): { any }
	local n = #pts
	local function dir(a, b)
		local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		return if d.Magnitude > 1e-3 then d.Unit else nil
	end
	local out = {}
	for k = 1, n do
		if fixed and fixed[k] then
			out[k] = fixed[k]
		else
			local prev = if k > 1 then k - 1 elseif closed and n > 2 then n else nil
			local nxt = if k < n then k + 1 elseif closed and n > 2 then 1 else nil
			local before = if prev then dir(pts[prev], pts[k]) else nil
			local after = if nxt then dir(pts[k], pts[nxt]) else nil
			if before and after then
				local m = before + after
				out[k] = if m.Magnitude > 0.1 then m.Unit else after
			else
				out[k] = before or after
			end
		end
	end
	return out
end

-- What lining up the placed points in `folder` takes, as a list of changes (functions) to make: a ramp's end beside
-- a road (RoadPointJoins) back onto its junction there, a road's point on another road's end (RoadPointLinkId /
-- RoadPointLinkEnd) back onto that end, and every point shaped as a sphere or (PointMarker Road
-- Width) as a bar lying across the road there, as wide as the road or ramp it will make. roads() = the stored roads
-- and their contexts (recs, ctxOf), only asked for when a point joins a road. width = the road's width as the panel
-- would build it; rampWidth = a ramp's, for when no point joins a road to tell. Nothing that already fits changes.
local function pointUpdates(folder: any, roads: any, width: number, rampWidth: number): { any }
	local parts = sortedParts(folder)
	local changes = {}
	local pos, fixed = {}, {}
	local recs, ctxOf
	local joinedWidth
	-- a ramp never closes into a loop
	local closed = S.Closed
	for k, p in parts do
		local at = p.CFrame.Position
		pos[k] = at
		if p:GetAttribute("RoadPointRamp") then
			closed = false
		end
		if p:GetAttribute("RoadPointJoins") then
			if not recs then
				recs, ctxOf = roads()
			end
			local snap = rampSnap(at, S.RampLanes, recs, ctxOf, true)
			if snap then
				pos[k], fixed[k] = snap.point, snap.heading
				joinedWidth = joinedWidth or snap.width
			else
				-- moved away from the road since: an ordinary point now
				table.insert(changes, function()
					p:SetAttribute("RoadPointJoins", nil)
				end)
			end
		end
		-- a road point on another road's end (see Connect.snap): lying across that end while it's on or by it and the end is
		-- free to carry on from (dragged away, an ordinary point)
		local linkId, linkEnd = p:GetAttribute("RoadPointLinkId"), p:GetAttribute("RoadPointLinkEnd")
		if linkId then
			if not recs then
				recs, ctxOf = roads()
			end
			-- (on half of a two-way road's end: RoadPointLinkHalf)
			local point, heading = Connect.endAt(recs, linkId, linkEnd, at, p:GetAttribute("RoadPointLinkHalf"),
				TemplateRoad.named(settingsSnapshot()))
			if point then
				pos[k], fixed[k] = point, heading
			else
				table.insert(changes, function()
					p:SetAttribute("RoadPointLinkId", nil)
					p:SetAttribute("RoadPointLinkEnd", nil)
					p:SetAttribute("RoadPointLinkHalf", nil)
				end)
			end
		end
	end
	local headings = pointHeadings(pos, closed, fixed)
	local bar = S.PointMarker == "Road Width"
	for k, p in parts do
		local shape = if bar then Enum.PartType.Block else Enum.PartType.Ball
		if p.Shape ~= shape then
			table.insert(changes, function()
				p.Shape = shape
			end)
		end
		local w = if p:GetAttribute("RoadPointRamp") then joinedWidth or rampWidth else width
		local size = if bar then Vector3.new(math.max(w, 0.5), POINT_BAR_HEIGHT, POINT_BAR_LENGTH) else Vector3.one * 2
		if (p.Size - size).Magnitude > 1e-3 then
			table.insert(changes, function()
				p.Size = size
			end)
		end
		local transparency = if bar then 0.4 else 0
		if math.abs(p.Transparency - transparency) > 1e-3 then
			table.insert(changes, function()
				p.Transparency = transparency
			end)
		end
		-- a bar lies level across the road; a sphere (or a lone bar) only moves (parts keep 32-bit CFrames: within
		-- a quarter of a degree is lined up)
		local cf, at, h = p.CFrame, pos[k], if bar then headings[k] else nil
		local turned = h ~= nil and (1 - math.abs(cf.LookVector:Dot(h)) > 1e-5 or 1 - cf.UpVector.Y > 1e-5)
		if turned or (cf.Position - at).Magnitude > 1e-3 then
			local want = if h then CFrame.lookAt(at, at + h) else cf - cf.Position + at
			table.insert(changes, function()
				p.CFrame = want
			end)
		end
	end
	return changes
end

--------------------------------------------------------------------------------
-- Example models
--------------------------------------------------------------------------------

-- Parts of the panel built apart from buildPanel (which is at the type checker's budget, and the script at its limit
-- of 200 locals), each given what it needs of the panel: here the example models its Insert Example buttons put in the
-- Workspace (where the tests build with them too), and the tutorial (UI, below).
local PanelParts: any = {}

-- A part of an example's guide (in folder guide): anchored, nothing touching it or casting a shadow, neon orange.
function PanelParts.guidePart(guide: any, name: string, size: any, cf: any, class: string?): any
	local p = Instance.new(class or "Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(255, 150, 0)
	p.Size = size
	p.CFrame = cf
	p.Parent = guide
	return p
end

-- A label in guide: text on a dark board height studs over point `from` (a thin line joining them), facing the camera,
-- drawn over the model and sized in studs (so it shrinks with distance, like the model), scale times the usual. A title
-- is bolder and wider, with no line.
function PanelParts.label(guide: any, text: string, from: any, height: number, title: boolean?, scale: number?)
	local k = scale or 1
	local width = (if title then 16 else 9) * k
	local tall = (math.ceil(#text / (if title then 44 else 28)) * (if title then 0.85 else 0.7) + 0.4) * k
	if not title then
		PanelParts.guidePart(guide, "Leader", Vector3.new(0.12 * k, height, 0.12 * k),
			CFrame.new(from + Vector3.new(0, height / 2, 0)))
	end
	local anchor = PanelParts.guidePart(guide, "Label", Vector3.one * 0.2, CFrame.new(from + Vector3.new(0, height + tall / 2, 0)))
	anchor.Transparency = 1
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(width, tall)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 400 * k
	local board = Instance.new("TextLabel")
	board.Size = UDim2.fromScale(1, 1)
	board.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	board.BackgroundTransparency = 0.15
	board.BorderSizePixel = 0
	board.TextColor3 = if title then Color3.fromRGB(255, 190, 90) else Color3.new(1, 1, 1)
	board.Font = if title then Enum.Font.SourceSansBold else Enum.Font.SourceSans
	board.TextScaled = true
	board.TextWrapped = true
	board.Text = text
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0.03, 0), UDim.new(0.03, 0)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0.08, 0), UDim.new(0.08, 0)
	pad.Parent = board
	board.Parent = gui
	gui.Parent = anchor
end

-- An arrow in guide lying level from tail to tip: a shaft, and a head of two wedges back to back along its middle.
function PanelParts.arrow(guide: any, tail: any, tip: any)
	local frame = CFrame.lookAt(tail, tip)
	local length, head, wide, thick = (tip - tail).Magnitude, 2.5, 2.4, 0.3
	PanelParts.guidePart(guide, "Arrow", Vector3.new(0.4, thick, length - head), frame * CFrame.new(0, 0, -(length - head) / 2))
	for _, side in { -1, 1 } do
		PanelParts.guidePart(guide, "Arrow", Vector3.new(thick, wide / 2, head),
			frame * CFrame.new(side * wide / 4, 0, -(length - head / 2)) * CFrame.Angles(0, 0, -side * math.pi / 2), "WedgePart")
	end
end

-- An example road template (Insert Example Road Template), kind "Street", "Divided Road" or "Highway": a working
-- template (Model Template) showing what each kind of part does, labelled. Its labels, arrow and pivot ball are in a
-- Guide folder that roads leave out (RoadMode = Ignore). As in the presets, the path runs along -Z through its pivot, on
-- the road's surface at its middle; each is 20 studs long.
function PanelParts.exampleTemplate(kind: string?): any
	local which = kind or "Street"
	local model = Instance.new("Model")
	model.Name = "Example " .. which .. " Template"
	local guide = Instance.new("Folder")
	guide.Name = "Guide"
	guide:SetAttribute("RoadMode", "Ignore")
	local label = PanelParts.label
	local function mark(name: string, x: number, len: number, color: any)
		local p = presetPart(model, name, Vector3.new(0.5, MARK_H, len), CFrame.new(x, MARK_TOP - MARK_H / 2, 0), "SmoothPlastic",
			color)
		p.CanCollide, p.CanQuery, p.CastShadow = S.MarkingsCollide == true, S.MarkingsCollide == true, false
	end
	-- (a block from x0 to x1 across, bottom to top, the whole length)
	local function slab(name: string, x0: number, x1: number, bottom: number, top: number, material: string, color: any)
		local p = presetPart(model, name, Vector3.new(x1 - x0, top - bottom, 20), CFrame.new((x0 + x1) / 2, (top + bottom) / 2, 0),
			material, color)
		-- (a surface on the ground: its shadow would land under itself)
		p.CastShadow = top > 0
	end
	-- (where the arrow runs, the path's way, and the pivot's label stands, in the stack of labels over the middle)
	local arrowX, pivotAt = -5, 10.2
	if which == "Divided Road" then
		for _, side in { -1, 1 } do
			slab("Road", if side > 0 then 4 else -28, if side > 0 then 28 else -4, -1, 0, "Asphalt", ASPHALT)
			slab("Curb", if side > 0 then 3.5 else -4, if side > 0 then 4 else -3.5, -1, 0.6, "Concrete", CURB)
			slab("Sidewalk", if side > 0 then 28 else -34, if side > 0 then 34 else -28, -1, 0.6, "Pavement", PAVING)
			mark("EdgeLine", side * 27, 20, WHITE)
			mark("InnerLine", side * 4.75, 20, YELLOW)
			mark("LaneDash", side * 16, 8, WHITE)
		end
		slab("Median", -3.5, 3.5, -1, 0.6, "Grass", GRASS)
		local tree = Instance.new("Model")
		tree.Name = "Tree"
		tree:SetAttribute("RoadSpacing", 40)
		presetPart(tree, "Trunk", Vector3.new(6, 0.8, 0.8), CFrame.new(0, 3.6, 5) * CFrame.Angles(0, 0, math.pi / 2), "Wood",
			{ 105, 80, 55 }, Enum.PartType.Cylinder)
		presetPart(tree, "Leaves", Vector3.one * 6, CFrame.new(0, 8.6, 5), "Grass", { 75, 130, 60 }, Enum.PartType.Ball)
		tree.WorldPivot = CFrame.new(0, 0.6, 5)
		tree.Parent = model
		arrowX, pivotAt = -16, 15.4
		label(guide, "Two roads, one each way of the median: a Road part each side, each the whole length (20 studs), "
			.. "so stretched, as are the lines and sidewalks", Vector3.new(-16, 0, 6), 2)
		label(guide, "Lane dashes: shorter than the template, so they repeat, every template length (20 studs)",
			Vector3.new(16, MARK_TOP, -4), 2)
		label(guide, "Median: grass between two curbs, raised: blocks the whole length, so stretched", Vector3.new(0, 0.6, -7), 6)
		label(guide, "Tree: a nested Model, so it repeats: every 40 studs, from its RoadSpacing attribute",
			Vector3.new(0, 11.6, 5), 0.6)
	elseif which == "Highway" then
		for _, side in { -1, 1 } do
			slab("Road", if side > 0 then 0.75 else -36, if side > 0 then 36 else -0.75, -1, 0, "Asphalt", ASPHALT)
			slab("Guardrail", if side > 0 then 34.65 else -35, if side > 0 then 35 else -34.65, 1.6, 2.4, "Metal", { 150, 152, 158 })
			local post = presetPart(model, "Post", Vector3.new(0.45, 2.75, 0.45), CFrame.new(side * 35.225, 0.875, 0), "Metal", STEEL)
			post:SetAttribute("RoadSpacing", 10)
			mark("InnerLine", side * 3.25, 20, YELLOW)
			mark("LaneDash", side * 15.5, 8, WHITE)
			mark("EdgeLine", side * 27.75, 20, WHITE)
		end
		slab("Barrier", -0.75, 0.75, -1, 2.6, "Concrete", PAVING)
		arrowX = -21
		label(guide, "Lanes: the Road part each side spans the whole length (20 studs), so it's stretched; the shoulder "
			.. "is the road past the edge line", Vector3.new(-31, 0, 6), 2)
		label(guide, "Lane dashes: shorter, so they repeat, every template length (20 studs); the other lines stretch",
			Vector3.new(15.5, MARK_TOP, -4), 2)
		label(guide, "Median barrier: a concrete block the whole length, so stretched", Vector3.new(0, 2.6, -6), 3.3)
		label(guide, "Guardrail: the rail spans the whole length, so it's stretched; its posts repeat every 10 studs (their "
			.. "RoadSpacing attribute)", Vector3.new(35, 2.4, 5), 3.6)
	else
		slab("Road", -12, 12, -1, 0, "Asphalt", ASPHALT)
		for _, side in { -1, 1 } do
			mark("EdgeLine", side * 11, 20, WHITE)
			slab("Sidewalk", if side > 0 then 12 else -18, if side > 0 then 18 else -12, -1, 0.6, "Pavement", PAVING)
		end
		mark("CenterDash", 0, 8, YELLOW)
		local lamp = Instance.new("Model")
		lamp.Name = "StreetLamp"
		lamp:SetAttribute("RoadSpacing", 60)
		presetPart(lamp, "Pole", Vector3.new(16, 0.8, 0.8), CFrame.new(16.5, 8.6, 0) * CFrame.Angles(0, 0, math.pi / 2), "Metal",
			STEEL, Enum.PartType.Cylinder)
		presetPart(lamp, "Arm", Vector3.new(7, 0.4, 0.4), CFrame.new(13, 16.2, 0), "Metal", STEEL).CanCollide = false
		presetPart(lamp, "Lamp", Vector3.new(2.2, 0.4, 1.2), CFrame.new(9.9, 15.8, 0), "Neon", { 255, 236, 190 }).CanCollide =
			false
		lamp.WorldPivot = CFrame.new(16.5, 0.6, 0)
		lamp.Parent = model
		label(guide, "Road, edge lines and sidewalks: each spans the whole length (20 studs), so it's stretched along the "
			.. "road, one part per bend", Vector3.new(-10, 0, 7), 5.8)
		label(guide, "Center dash: shorter than the template, so it repeats, every template length (20 studs)",
			Vector3.new(0, MARK_TOP, -4), 2)
		label(guide, "Street lamp: a nested Model, so it repeats: every 60 studs, from its RoadSpacing attribute",
			Vector3.new(16.5, 16.6, 0), 4.8)
	end
	-- (the pivot, its label stacked over the middle, then the title over it)
	PanelParts.guidePart(guide, "Pivot", Vector3.one * 1.2, CFrame.new(), "Part").Shape = Enum.PartType.Ball
	PanelParts.arrow(guide, Vector3.new(arrowX, 0.4, 7), Vector3.new(arrowX, 0.4, -15))
	label(guide, "PIVOT: the path runs through here, where this line starts (the road's middle, at its surface), along "
		.. "the arrow (the pivot's front, -Z)", Vector3.zero, pivotAt)
	label(guide, "EXAMPLE TEMPLATE: " .. string.upper(which) .. "\nTo build with it: select it, set Road Style (Road tab) to "
		.. "Model Template, press Use Selected As Custom Template. To make your own, edit a copy. This Guide folder has "
		.. "RoadMode = Ignore: roads leave it out (Stretch, Tile or Repeat set how a part is used).", Vector3.zero,
		pivotAt + 4.5, true)
	guide.Parent = model
	model.WorldPivot = CFrame.new()
	return model
end

-- The example custom barrier (Insert Example Barrier): a working barrier showing what each kind of part does,
-- labelled; its guide (labels, arrow, the road beside it) in a folder the barrier leaves out (RoadMode = Ignore). It
-- runs along its pivot's front (-Z) and stands on its bottom; its left side (-X) faces the road.
function PanelParts.exampleBarrier(): any
	local model = Instance.new("Model")
	model.Name = "Example Barrier"
	local RAIL, WOOD = { 150, 152, 158 }, { 105, 80, 55 }
	presetPart(model, "Rail", Vector3.new(0.3, 0.6, 12), CFrame.new(-0.3, 2.4, 0), "Metal", RAIL)
	presetPart(model, "Rail", Vector3.new(0.3, 0.5, 12), CFrame.new(-0.3, 1.2, 0), "Metal", RAIL)
	presetPart(model, "Post", Vector3.new(0.6, 3, 0.6), CFrame.new(0.15, 1.5, 0), "Wood", WOOD)
	local reflector = presetPart(model, "Reflector", Vector3.new(0.1, 0.3, 0.6), CFrame.new(-0.5, 2.4, -3), "Neon",
		{ 255, 170, 0 })
	reflector.CanCollide = false
	reflector:SetAttribute("RoadSpacing", 36)

	local guide = Instance.new("Folder")
	guide.Name = "Guide"
	guide:SetAttribute("RoadMode", "Ignore")
	local label = PanelParts.label
	local road = PanelParts.guidePart(guide, "RoadSide", Vector3.new(8, 0.2, 12), CFrame.new(-3.55, -0.1, 0))
	road.Material, road.Color, road.Transparency = Enum.Material.SmoothPlastic, toColor(ASPHALT), 0.5
	PanelParts.arrow(guide, Vector3.new(-4, 0.25, 5), Vector3.new(-4, 0.25, -9))
	-- (stacked, each at a height of its own)
	label(guide, "EXAMPLE BARRIER\nTo build with it: select it, press Use Selected As Custom Barrier (Barriers tab), turn on "
		.. "an edge or median barrier. It stands on its lowest point. To make your own, edit a copy. This Guide folder has "
		.. "RoadMode = Ignore: the barrier leaves it out.", Vector3.zero, 15, true)
	label(guide, "ROAD SIDE: the road is on its left, looking along the arrow (turn the model round to face the other way)",
		Vector3.new(-6, 0, 3), 1)
	label(guide, "Rails: they span its whole length (12 studs), so they're stretched along each straight run (or tiled: "
		.. "Custom Barrier Fit)", Vector3.new(-0.3, 2.7, 4.5), 2)
	label(guide, "Reflector: shorter, so it repeats, but every 36 studs: its RoadSpacing attribute",
		Vector3.new(-0.55, 2.55, -3), 6.6)
	label(guide, "Post: shorter than the barrier, so it repeats, every barrier length (12 studs)",
		Vector3.new(0.15, 3, 0), 9.2)
	guide.Parent = model
	model.WorldPivot = CFrame.new()
	return model
end

-- Puts an example (kind "Road": a road template, which: its kind, see exampleTemplate; "Barrier": the barrier) in
-- Workspace > RoadTemplates at the camera's focus, selected, as one undo step; returns what to say about it.
function PanelParts.insert(kind: string, which: string?): string
	local model = if kind == "Barrier" then PanelParts.exampleBarrier() else PanelParts.exampleTemplate(which)
	local camera = workspace.CurrentCamera
	local at = if camera then camera.Focus.Position else Vector3.zero
	record("Insert " .. model.Name, function()
		local folder = workspace:FindFirstChild(TEMPLATES_FOLDER)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = TEMPLATES_FOLDER
			folder.Parent = workspace
		end
		model:PivotTo(CFrame.new(at))
		model.Parent = folder
	end)
	Selection:Set({ model })
	return string.format("Inserted '%s' in Workspace > %s (selected): its labels say what each part does. ", model.Name,
		TEMPLATES_FOLDER) .. if kind == "Barrier"
		then "To build with it, press Use Selected As Custom Barrier and turn on an edge or median barrier; to make your "
			.. "own, edit a copy."
		else "To build roads with it, set Road Style to Model Template and press Use Selected As Custom Template; to make "
			.. "your own, edit a copy."
end

-- The Sidewalks tab's settings for Detailed sidewalks (see sidewalkTemplate), made with ui's field makers
-- (choiceField, numberField, toggleField, colorField, note).
function PanelParts.sidewalkFields(ui: any)
	ui.choiceField("Sidewalk Style", "SidewalkStyle", { "Basic", "Detailed" })
	ui.numberField("Curb Rounding (studs)", "CurbRounding", 0, 5)
	ui.numberField("Joints Every (studs, 0 = none)", "SidewalkJoints", 0, 500)
	ui.toggleField("Corner Ramps", "CornerRamps")
	ui.choiceField("Tactile Paving", "TactilePaving", { "Textured", "Domes", "None" })
	ui.colorField("Tactile Paving Color", "TactileColor")
	ui.note(
		"Sidewalk Style: Basic (a plain slab and curb, the fewest parts: the default) or Detailed: the curb's top edge on "
			.. "the road side rounded (Curb Rounding: two parts more per straight run), grooves (joints) across the slab "
			.. "every Joints Every studs along each straight run (a part more per joint), and a ramp down to the road at "
			.. "each end of a crosswalk, or in the middle of an intersection corner's curb return where no crosswalk "
			.. "reaches it (Corner Ramps: about five parts each), the sidewalk "
			.. "either side sloping smoothly down into it and level behind it, with a tactile warning "
			.. "pad on its foot for people with canes: Textured (one bumpy plate), Domes (rows of raised bumps on one, a "
			.. "part each) or None."
	)
end

-- What the status says after a road point is placed (point `index`): where it landed (snap, see Connect.snap; recs: the
-- stored roads) and what the road built through it will do there.
function PanelParts.snapNote(snap: any, index: number, recs: any): string
	if snap and snap.half then
		return string.format("Point %d is on the %s half of a two-way road's %s: this one-way road carries its lanes on "
			.. "from there (or, as its last point, into them), running the way they do, its lines meeting theirs.", index,
			if snap.half > 0 then "right" else "left", if snap.at == "start" then "start" else "end")
	elseif snap and snap.at and S.Style == "Model Template" then
		return string.format("Point %d is on the %s of a road built with the same template: the new road carries it on from "
			.. "there (or, as its last point, runs into it) as part of it: one road, seamless, the fewest parts.", index,
			if snap.at == "start" then "start" else "end")
	elseif snap and snap.at then
		return string.format("Point %d is on the %s of a road: the new road carries on from it there (or, as its last point, "
			.. "runs into it). Built with the same settings it becomes part of that road (seamless, the fewest parts); "
			.. "otherwise the two are joined end to end.", index, if snap.at == "start" then "start" else "end")
	elseif snap then
		-- (roads with settings set make intersections: Generated ones with part markings, and template roads)
		local function joins(set: any): boolean
			return set.AutoIntersections ~= false
				and (set.Style == "Model Template" or (set.MarkingStyle or DEFAULTS.MarkingStyle) == "Parts")
		end
		return string.format("Point %d is on a road (snapped onto its middle)%s", index,
			if joins(S) and joins(recs[snap.id].settings)
				then ": the new road meets it at an intersection (a T where it ends on it)."
				else ". Turn on Auto Intersections (for both roads; a Generated road needs part markings) to join them there.")
	end
	return "Placed point " .. index .. "."
end

-- Added turn lanes as they came out at an approach (see the Turn Lanes section): why there's only so much room for them
-- (note: junctionApproaches' bayNote, or majorBays' note; note.run: how far the road runs before the intersection as they
-- need it, note.toEnd: that's as far as it goes); or, given how long they came out and their taper (studs along per stud
-- wider), what was shortened to fit.
function PanelParts.bayNote(note: any, length: number?, ratio: number?): string
	local room = if note.toEnd
		then string.format("the road only runs %.0f studs before the intersection (that's as far as it goes)", note.run)
		else string.format("there are only %.0f studs of level road (without sharp bends) before the intersection", note.run)
	if not length then
		return room
	end
	return string.format(" Shortened to fit: %s, so %s.%s", room,
		if length < S.TurnLength - 0.5
			then string.format("they're %.0f studs long (not %g), tapering over %.1f studs per stud wider", length,
				S.TurnLength, ratio or 1)
			else string.format("they taper more steeply, over %.1f studs per stud wider", ratio or 1),
		if note.toEnd then " Lengthen the road there for longer ones." else "")
end

-- The way into an intersection along road id (ctx: its context) just ahead of centerline distance s: where it stops at
-- the other road (its own way in), or each side of where the other stops at it, within 250 studs. Returns { ap, dir,
-- as } (see roadJoins: as = the approach's road, the one stopping or the one carrying on; where a road meets itself, the
-- pass carrying on has its own) and its turn lanes' key (the junction's key on the road, and "+" / "-": the way along
-- it), or nil.
function PanelParts.approach(id: string, recs: any, ctxOf: any, ctx: any, s: number): (any, string?)
	local best, bestD = nil, math.huge
	local joins = roadJoins(id, recs, ctxOf, {})
	for _, ap in joins.cuts do
		local d = (ap.cut - s) * ap.dirIn
		if d > -4 and d < bestD then
			best, bestD = { ap = ap, dir = ap.dirIn, as = ap.minor }, d
		end
	end
	for _, ap in joins.mouths do
		local d = ap.sJ + (ap.major.off or 0) - s
		if ctx.hp.closed then
			d = (d + ctx.hp.total / 2) % ctx.hp.total - ctx.hp.total / 2
		end
		if math.abs(d) < bestD then
			best, bestD = { ap = ap, dir = if d >= 0 then 1 else -1, as = ap.major }, math.abs(d)
		end
	end
	local jKey = best and best.ap.j.keys and best.ap.j.keys[best.as.rec.id]
	if not best or bestD > 250 or not jKey then
		return nil, nil
	end
	return best, jKey .. (if best.dir > 0 then "+" else "-")
end

-- The example roads (Insert Example Roads, Build tab): real roads, built as the panel builds them, each with settings
-- of its own (the defaults, changed as its sign says), laid out round the camera's focus (past the roads already there,
-- if any are, so none joins them): a divided highway with barriers and emergency lanes; a one-way frontage road beside
-- it, with an exit ramp from the highway onto it and an entrance ramp back on; two side streets off it (T
-- intersections), and a cross street meeting one at an intersection (a left turn lane on the way in) and the other at
-- a roundabout. Signs (Workspace > Example Road Signs) say what made each. All one undo step. ui: the panel's build and
-- contextsFor. Returns what to say about it.
function PanelParts.exampleRoads(ui: any): string
	local function look(changes: any): any
		local s = {}
		for k, v in DEFAULTS do
			s[k] = if type(v) == "table" then table.clone(v) else v
		end
		for k, v in changes do
			s[k] = v
		end
		return s
	end
	local highway = look({ Width = 74, LanesPerDirection = 2, MedianBarrier = true, LeftBarrier = true, RightBarrier = true,
		LeftShoulder = true, RightShoulder = true })
	-- (on the frontage road's side the ramps join, an emergency lane and a barrier as on the highway: a ramp takes on
	-- those of the side it leaves, so each end meets the same)
	local frontage = look({ Width = 35, TwoWay = false, LanesPerDirection = 2, RightSidewalk = true, LeftShoulder = true,
		LeftBarrier = true })
	local street = look({ Width = 26, LeftSidewalk = true, RightSidewalk = true })
	-- (laid out over x -600..850, z 0..520 from o; if a road built already reaches in there, past them all along x)
	local camera = workspace.CurrentCamera
	local o = (if camera then camera.Focus.Position else Vector3.zero) - Vector3.new(125, 0, 260)
	local lo, hi = -700, 950
	local maxX, clash = -math.huge, false
	local function inside(p: any, w: number): boolean
		return p.X + w > o.X + lo and p.X - w < o.X + hi and p.Z + w > o.Z - 100 and p.Z - w < o.Z + 620
	end
	for _, rec in storedRoads() do
		local w = (tonumber(rec.settings.Width) or DEFAULTS.Width) / 2 + 60
		local pts = rec.points
		for i, p in pts do
			maxX = math.max(maxX, p.X + w)
			local nxt = pts[i + 1] or (if rec.settings.Closed or rec.roundabout then pts[1] else nil)
			local n = if nxt then math.max(1, math.ceil((nxt - p).Magnitude / 20)) else 0
			for k = 0, n do
				clash = clash or inside(if nxt then p:Lerp(nxt, k / n) else p, w)
			end
		end
	end
	if clash then
		o = Vector3.new(maxX + 100 - lo, o.Y, o.Z)
	end
	local function at(x: number, z: number): any
		return o + Vector3.new(x, 0, z)
	end
	local ids: any = {}
	record("Insert Example Roads", function()
		local function road(name: string, points: { any }, set: any, ramp: any?)
			ids[name] = HttpService:GenerateGUID(false)
			ui.build(points, { id = ids[name], settings = set, panel = settingsSnapshot() }, ramp)
		end
		road("highway", { at(-600, 0), at(850, 0) }, highway)
		road("frontage", { at(-600, 160), at(850, 160) }, frontage)
		road("cross", { at(-100, 360), at(420, 360) }, street)
		road("west", { at(60, 160), at(60, 520) }, street)
		road("east", { at(220, 160), at(220, 520) }, street)
		-- the roundabout where the cross street and the east street cross, as big as they need (as Place Roundabouts)
		local recs = storedRoads()
		Connect.resolve(recs)
		local ring = Ring.settings(street)
		ring.RoundaboutRadius = Ring.fit(at(220, 360), ring, recs, ui.contextsFor(recs))
		ui.build(Ring.points(at(220, 360), ring), nil, nil, nil, recs, nil, ring)
		-- an exit from the highway's edge to the frontage road's, and an entrance back on
		-- (each end coming in nearly along the road it joins, as real ramps do)
		road("exit", { at(-330, 39), at(-295, 41), at(-245, 55), at(-185, 104), at(-135, 135), at(-100, 140) }, highway,
			{ lanes = 1, taper = 50, laneLength = 60, start = ids.highway, finish = ids.frontage })
		road("entrance", { at(420, 140), at(455, 138), at(505, 124), at(565, 75), at(615, 43), at(650, 39) }, highway,
			{ lanes = 1, taper = 50, laneLength = 60, start = ids.frontage, finish = ids.highway })
		-- a left turn lane on the west street's way north into the cross street (as Pick Approach and Apply)
		recs = storedRoads()
		Connect.resolve(recs)
		local ctxOf = ui.contextsFor(recs)
		local west, ctx = recs[ids.west], ctxOf(ids.west)
		local _, key = PanelParts.approach(ids.west, recs, ctxOf, ctx, ctx.hp.project(at(60, 320)).s)
		if key then
			ui.build(west.points, { id = ids.west, model = west.model, settings = west.settings, panel = settingsSnapshot(),
				turns = { [key] = { left = 1, right = 0, arrows = true, length = 60, style = "Added Lanes" } } })
		end

		local signs = Instance.new("Folder")
		signs.Name = "Example Road Signs"
		local function sign(text: string, x: number, z: number, height: number)
			PanelParts.label(signs, text, at(x, z), height, false, 3)
		end
		PanelParts.label(signs, "ROAD BUILDER EXAMPLES\nEvery road here is a real one, built with settings of its own: the "
			.. "signs say what made each. Select any part of one and press Use Selected Road's Settings (Build tab) to build "
			.. "roads like it. Ctrl+Z takes them all away.", at(125, 260), 55, true, 4)
		sign("DIVIDED HIGHWAY: Width 74, Lanes Per Direction 2 (Road, Markings tabs); Median Barrier, Left and Right Edge "
			.. "Barrier (Barriers tab); Left and Right Emergency Lane (Emergency tab)", -450, 0, 12)
		sign("ONE-WAY FRONTAGE ROAD: Two-Way off, 2 lanes (Markings tab); on the ramps' side a Left Emergency Lane and Left "
			.. "Edge Barrier (Emergency, Barriers tabs); Right Sidewalk (Sidewalks tab). A ramp can join either side of a road",
			-450, 160, 8)
		sign("EXIT RAMP: Build: Highway Ramp (Build tab), 1 lane, Taper 50, Lane 60 (Ramps tab). It starts at the highway's "
			.. "edge and finishes at the frontage road's: a ramp joins a road at each end", -215, 85, 10)
		sign("ENTRANCE RAMP: from the frontage road back onto the highway, its lane merging over the Taper Length", 530, 85, 10)
		sign("T INTERSECTION: a street ending on another road joins it, with crosswalks where there are sidewalks "
			.. "(Intersections tab: Auto Intersections)", 60, 205, 8)
		sign("LEFT TURN LANE: Intersections tab: Pick Approach, click the road before the intersection, Left Turn Lanes 1, "
			.. "Turn Lane Style: Added Lanes, then Apply", 60, 290, 10)
		sign("INTERSECTION: streets crossing join by themselves, with stop lines and crosswalks (Intersections tab)", 60, 360,
			24)
		sign("ROUNDABOUT: Build: Roundabout (Build tab), placed where the two streets cross: they join it, and it's made big "
			.. "enough for them (Roundabouts tab)", 220, 360, 30)
		sign("TWO-WAY STREET: Width 26, 1 lane each way, Left and Right Sidewalk (Sidewalks tab)", -40, 360, 10)
		signs.Parent = workspace
	end)
	return "Built the example roads round the camera's focus"
		.. (if clash then " (past the roads already there, so they join none of them)" else "")
		.. ": a divided highway with an exit and an entrance ramp to a one-way frontage road, T intersections, an "
		.. "intersection with a left turn lane and a roundabout. Signs (Workspace > Example Road Signs) say what made each; "
		.. "select any part of a road and press Use Selected Road's Settings to build like it. Ctrl+Z takes them all away."
end

--------------------------------------------------------------------------------
-- UI
--------------------------------------------------------------------------------

-- The tutorial: a card above the status that shows round the panel a step at a time, outlining what each step is about
-- and asking for it to be tried (it sees when it has been, and goes on by itself). Two of them (T.lists): Quick, the
-- basics, and In-Depth, every tab and what each part of it does. The choice is offered the first time the panel opens
-- (or Skip) and by Start Tutorial (Build tab) any time after (offer); Quit Tutorial ends either at any step (stop). ui:
-- the panel's tabs, theme, newLabel, statusLabel, setStatus, scroll, widget and placeButton, and its last build and
-- what it builds (built(), kind(): lastBuild, buildKind).
function PanelParts.tutorial(ui: any): any
	local tabs, theme, scroll, widget = ui.tabs, ui.theme, ui.scroll, ui.widget
	local C = Enum.StudioStyleGuideColor
	local T: any = { at = 0, visit = 0, gen = 0, ticks = 0, strokes = {}, marked = {} }
	local SEEN = "RoadBuilder_TutorialSeen"
	local stack = Instance.new("UIListLayout")
	stack.SortOrder = Enum.SortOrder.LayoutOrder
	stack.Padding = UDim.new(0, 6)
	stack.Parent = tabs.footer
	ui.statusLabel.LayoutOrder = 2
	local card = Instance.new("Frame")
	card.Name = "Tutorial"
	card.LayoutOrder = 1
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BorderSizePixel = 1
	card.Visible = false
	theme(card, "BackgroundColor3", C.Titlebar)
	theme(card, "BorderColor3", C.DialogMainButton)
	card.Parent = tabs.footer
	T.card = card
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	inset.PaddingTop, inset.PaddingBottom = UDim.new(0, 6), UDim.new(0, 8)
	inset.Parent = card
	local lines = Instance.new("UIListLayout")
	lines.SortOrder = Enum.SortOrder.LayoutOrder
	lines.Padding = UDim.new(0, 4)
	lines.Parent = card
	-- its title, what to do, how far along that is, then its buttons
	for k, name in { "title", "body", "hint" } do
		local l = ui.newLabel("", k == 1, if k == 3 then C.DimmedText else C.MainText)
		l.Name = name
		l.LayoutOrder = k
		l.Size = UDim2.fromScale(1, 0)
		l.AutomaticSize = Enum.AutomaticSize.Y
		l.Parent = card
		T[name] = l
	end
	local strip = Instance.new("Frame")
	strip.BackgroundTransparency = 1
	strip.LayoutOrder = 4
	strip.Size = UDim2.new(1, 0, 0, 24)
	strip.Parent = card
	local across = Instance.new("UIListLayout")
	across.FillDirection = Enum.FillDirection.Horizontal
	across.SortOrder = Enum.SortOrder.LayoutOrder
	across.Padding = UDim.new(0, 6)
	across.Parent = strip
	for k, name in { "Back", "Next", "InDepth", "Quit" } do
		local b = Instance.new("TextButton")
		b.Name = name
		b.LayoutOrder = k
		b.Font = Enum.Font.SourceSansSemibold
		b.TextSize = 14
		b.BorderSizePixel = 1
		local main = name == "Next"
		theme(b, "BackgroundColor3", if main then C.DialogMainButton else C.Button)
		theme(b, "TextColor3", if main then C.DialogMainButtonText else C.ButtonText)
		theme(b, "BorderColor3", if main then C.DialogMainButton else C.ButtonBorder)
		b.Parent = strip
		T[name] = b
	end

	-- (found by walking GetChildren: the first, depth first, that ok holds for)
	function T.find(root: any, ok: (any) -> boolean): any
		for _, k in root:GetChildren() do
			if ok(k) then
				return k
			end
			local d = T.find(k, ok)
			if d then
				return d
			end
		end
		return nil
	end
	-- a tab's button whose text has this pattern; its row with this label (the label and its field)
	function T.button(tab: string, pattern: string): any
		return T.find(tabs.pages[tab], function(d)
			return d:IsA("TextButton") and d.Text:find(pattern) ~= nil
		end)
	end
	function T.row(tab: string, label: string): any
		local l = T.find(tabs.pages[tab], function(d)
			if not (d:IsA("TextLabel") and d.Text == label and d.Parent) then
				return false
			end
			-- (a row's own label, beside its field: not a heading of the same name, among the rows of a list)
			for _, k in d.Parent:GetChildren() do
				if k:IsA("UIListLayout") then
					return false
				end
			end
			return true
		end)
		return l and l.Parent
	end
	-- placed points not built into a road yet
	function T.placed(): number
		local folder = workspace:FindFirstChild(POINTS_FOLDER)
		local n = 0
		if folder and folder:GetAttribute("RoadPointsBuilt") ~= true then
			for _, p in folder:GetChildren() do
				if p:IsA("BasePart") then
					n += 1
				end
			end
		end
		return n
	end
	function T.saved(): { any }
		local folder = workspace:FindFirstChild(SavedPoints.FOLDER)
		return if folder then folder:GetChildren() else {}
	end

	-- outlines these (until the step changes or the tutorial ends)
	function T.mark(list: { any })
		for _, s in T.strokes do
			s:Destroy()
		end
		table.clear(T.strokes)
		T.marked = list
		for _, g in list do
			local s = Instance.new("UIStroke")
			s.Name = "TutorialHighlight"
			s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			s.Color = Color3.fromRGB(255, 150, 0)
			s.Thickness = 2
			s.Parent = g
			table.insert(T.strokes, s)
		end
	end
	-- shows the buttons given a text, as wide as each other across the card; hides the others
	function T.buttons(texts: { [string]: string })
		local shown = 0
		for _, name in { "Back", "Next", "InDepth", "Quit" } do
			T[name].Visible = texts[name] ~= nil
			T[name].Text = texts[name] or ""
			shown += if texts[name] then 1 else 0
		end
		for _, name in { "Back", "Next", "InDepth", "Quit" } do
			T[name].Size = UDim2.new(1 / shown, -6 * (shown - 1) / shown, 1, 0)
		end
	end
	-- (no step for the tabs only generated roads use while they're hidden)
	function T.applies(step: any): boolean
		return not (step.generated and S.Style ~= "Generated")
	end
	function T.paint()
		local step = T.steps[T.at]
		-- (numbered among the steps that apply)
		local count, at = 0, 0
		for k, s in T.steps do
			if T.applies(s) then
				count += 1
				at += if k <= T.at then 1 else 0
			end
		end
		T.title.Text = string.format("Tutorial %d of %d: %s", at, count, step.title)
		T.body.Text = step.text
		local hint = T.progress
		if T.done then
			hint = if T.auto then "Done! On to the next step..." else "Done! Press Next."
		end
		T.hint.Text = hint or ""
		T.hint.Visible = hint ~= nil
		T.hint.Font = if T.done then Enum.Font.SourceSansBold else Enum.Font.SourceSans
		T.buttons({
			Back = if T.at > 1 then "< Back" else nil,
			Next = if T.at == #T.steps then "Finish" elseif step.done and not T.done then "Skip Step" else "Next >",
			Quit = "Quit Tutorial",
		})
	end
	-- Whether the step has been done, and how far along it is. Done while it's up, it goes on by itself; done
	-- already when it came up (as on going back to it), it waits for Next.
	function T.check(first: boolean?)
		local step = T.steps[T.at]
		if not step then
			return
		end
		if step.done and not T.done then
			local ok, finished = pcall(step.done, T.state)
			if ok and finished then
				T.done, T.auto = true, not first
				local visit = T.visit
				if T.auto then
					task.delay(1, function()
						if T.active and T.visit == visit then
							T.go(T.at + 1, 1)
						end
					end)
				end
			end
		end
		if step.progress and not T.done then
			local ok, text = pcall(step.progress, T.state)
			T.progress = if ok then text else nil
		end
		T.paint()
	end
	-- (what the step left connected)
	function T.leave()
		if T.state and T.state.conn then
			T.state.conn:Disconnect()
		end
		T.state = nil
	end
	-- Step i (or the next that applies, on in direction dir), on its tab, with what it's about outlined.
	function T.go(i: number, dir: number)
		while T.steps[i] and not T.applies(T.steps[i]) do
			i += dir
		end
		i = math.clamp(i, 1, #T.steps)
		T.leave()
		T.visit += 1
		T.at, T.state, T.done, T.auto, T.progress, T.shown = i, {}, false, false, nil, nil
		local step = T.steps[i]
		if step.tab and tabs.current ~= step.tab and tabs.buttons[step.tab].Visible then
			tabs.show(step.tab)
		end
		if step.start then
			pcall(step.start, T.state)
		end
		local ok, list = pcall(step.targets)
		T.mark(if ok and list then list else {})
		T.check(true)
	end
	-- Every quarter second while it runs: the outlines pulse, the open page scrolls to the step's first outlined
	-- control on it (once each time it's opened, laid out by then), and the step is checked.
	function T.tick()
		T.ticks += 1
		for _, s in T.strokes do
			s.Transparency = if T.ticks % 4 < 2 then 0 else 0.5
		end
		if T.shown ~= tabs.current then
			T.shown = tabs.current
			local page = tabs.pages[tabs.current]
			for _, g in T.marked do
				local at = g
				while at and at ~= page do
					at = at.Parent
				end
				if at then
					pcall(function()
						local top = g.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y
						local y, h = scroll.CanvasPosition.Y, scroll.AbsoluteWindowSize.Y
						if top < y or top + g.AbsoluteSize.Y > y + h then
							scroll.CanvasPosition = Vector2.new(0, math.max(top - 40, 0))
						end
					end)
					break
				end
			end
		end
		T.check()
	end
	-- (which: "quick" or "deep", see T.lists)
	function T.start(which: string)
		plugin:SetSetting(SEEN, true)
		T.steps = T.lists[which] or T.lists.quick
		T.active = true
		T.gen += 1
		T.card.Visible = true
		T.go(1, 1)
		local gen = T.gen
		task.spawn(function()
			while T.active and T.gen == gen do
				task.wait(0.25)
				if T.active and T.gen == gen and widget.Enabled then
					T.tick()
				end
			end
		end)
	end
	-- (no step up any more: nothing outlined or checked)
	function T.halt()
		T.leave()
		T.active = false
		T.gen += 1
		T.visit += 1
		T.at = 0
		T.mark({})
	end
	function T.stop(message: string)
		plugin:SetSetting(SEEN, true)
		T.halt()
		T.card.Visible = false
		ui.setStatus(message)
	end
	-- The choice of tutorial, Quick or In-Depth: offered the first time the panel shows (or Skip), and when asked (Start
	-- Tutorial, Build tab: or Cancel; one running stops).
	function T.offer(asked: boolean?)
		if not asked and (T.active or T.card.Visible or plugin:GetSetting(SEEN) == true) then
			return
		end
		T.halt()
		T.title.Text = if asked then "Which Tutorial?" else "Welcome to Road Builder!"
		T.body.Text = (if asked then "" else "New here? ")
			.. "Quick shows you round the panel a step at a time, asking you to try the basics as you go (a few minutes). "
			.. "In-Depth goes through every tab and what each part of it does, trying the main ones (longer). You can quit "
			.. "either at any step, and start one again any time with Start Tutorial on the Build tab."
		T.hint.Visible = false
		T.buttons({ Next = "Quick", InDepth = "In-Depth", Quit = if asked then "Cancel" else "Skip" })
		T.card.Visible = true
	end
	T.Next.MouseButton1Click:Connect(function()
		if not T.active then
			T.start("quick")
		elseif T.at >= #T.steps then
			T.stop("Tutorial finished. Start Tutorial (Build tab) runs it again.")
		else
			T.go(T.at + 1, 1)
		end
	end)
	T.InDepth.MouseButton1Click:Connect(function()
		if not T.active then
			T.start("deep")
		end
	end)
	T.Back.MouseButton1Click:Connect(function()
		if T.active and T.at > 1 then
			T.go(T.at - 1, -1)
		end
	end)
	T.Quit.MouseButton1Click:Connect(function()
		T.stop(if T.active
			then "Tutorial ended. Start Tutorial (Build tab) runs it again."
			else "Tutorial skipped. Start Tutorial (Build tab) runs it any time.")
	end)
	plugin.Unloading:Connect(function()
		T.active = false
	end)

	-- Each step: its title and text, the tab it opens (tab), what it outlines (targets), and for one asking for
	-- something to be done: its baseline (start), whether it has been (done) and how far along (progress), all given
	-- the step's state. generated: only for generated roads (skipped while their tabs are hidden). These are the Quick
	-- tutorial's (T.steps: the running tutorial's, see T.start).
	T.steps = {
		{
			title = "The Panel",
			text = "Road Builder builds roads, highway ramps and roundabouts from points you place, out of as few parts "
				.. "as it can. Its settings are in tabs: each button along the top (outlined) shows one page. Messages "
				.. "show along the bottom. Next goes on; Quit Tutorial ends the tutorial at any step.",
			targets = function()
				return { tabs.bar }
			end,
		},
		{
			title = "What To Build",
			tab = "Build",
			text = "This is the Build tab. Its Build row (outlined) sets what the buttons under it make: a Road, a "
				.. "Highway Ramp or a Roundabout. Click it to see each (right-click goes back), then set it to < Road > "
				.. "again.",
			targets = function()
				return { T.row("Build", "Build") }
			end,
			start = function(st)
				-- (seen as it changes: clicked round and back between checks still counts)
				local row = T.row("Build", "Build")
				local b = row and T.find(row, function(d)
					return d:IsA("TextButton")
				end)
				if b then
					st.conn = b:GetPropertyChangedSignal("Text"):Connect(function()
						st.away = st.away or ui.kind() ~= "Road"
					end)
				end
			end,
			done = function(st)
				st.away = st.away or ui.kind() ~= "Road"
				return st.away and ui.kind() == "Road"
			end,
			progress = function(st)
				return if st.away then "Now set it back to < Road >." else nil
			end,
		},
		{
			title = "Place Points",
			tab = "Build",
			text = "Press Place Road Points (outlined), then click in the viewport, on the ground or on parts, where the "
				.. "road should go, point after point in order. Place at least 3, with a bend, to see it curve. Each "
				.. "point shows its number.",
			targets = function()
				return { ui.placeButton }
			end,
			done = function()
				return T.placed() >= 3
			end,
			progress = function()
				return string.format("Points placed: %d of 3.", math.min(T.placed(), 3))
			end,
		},
		{
			title = "Build It",
			tab = "Build",
			text = "Press Build Road From Placed Points (outlined). Your road is built through the points, and selected.",
			targets = function()
				return { T.button("Build", "From Placed Points$") }
			end,
			start = function(st)
				st.last = ui.built()
			end,
			done = function(st)
				return ui.built() ~= st.last
			end,
		},
		{
			title = "Undo And Rebuild",
			tab = "Build",
			text = "Ctrl+Z undoes a build, like any change in Studio. Every road keeps its points and the settings it "
				.. "was built with. Rebuild Last Road (outlined) builds the last road again with the panel's settings as "
				.. "they are now: change a setting, press it, and see.",
			targets = function()
				return { T.button("Build", "^Rebuild Last Road") }
			end,
		},
		{
			title = "Open The Road Tab",
			text = "Click the Road tab (outlined). It has the road's own look: its width, thickness, material and color "
				.. "(and Road Style, for building from a model template instead: Insert Example Road Template there puts "
				.. "a labelled one in the Workspace to look at).",
			targets = function()
				return { tabs.buttons.Road }
			end,
			done = function()
				return tabs.current == "Road"
			end,
		},
		{
			title = "Change The Width",
			tab = "Road",
			generated = true,
			text = "Type a new Width (outlined), say 40, and press Enter. Settings are saved as soon as you change them, "
				.. "and go into the next road you build or rebuild.",
			targets = function()
				return { T.row("Road", "Width") }
			end,
			start = function(st)
				st.width = S.Width
			end,
			done = function(st)
				return S.Width ~= st.width
			end,
		},
		{
			title = "Rebuild",
			tab = "Build",
			text = "Press Rebuild Last Road (outlined): your road is built again with the panel's settings.",
			targets = function()
				return { T.button("Build", "^Rebuild Last Road") }
			end,
			start = function(st)
				st.last = ui.built()
			end,
			done = function(st)
				return ui.built() ~= st.last
			end,
		},
		{
			title = "Open The Sidewalks Tab",
			generated = true,
			text = "Most tabs add something to the road: Markings (its lines and lanes), Median, Barriers, Sidewalks and "
				.. "more. Click the Sidewalks tab (outlined).",
			targets = function()
				return { tabs.buttons.Sidewalks }
			end,
			done = function()
				return tabs.current == "Sidewalks"
			end,
		},
		{
			title = "Add A Sidewalk",
			tab = "Sidewalks",
			generated = true,
			text = "Turn on Left Sidewalk or Right Sidewalk (outlined), then go back to the Build tab (outlined) and press "
				.. "Rebuild Last Road.",
			targets = function()
				return { T.row("Sidewalks", "Left Sidewalk"), T.row("Sidewalks", "Right Sidewalk"), tabs.buttons.Build }
			end,
			start = function(st)
				st.last = ui.built()
			end,
			done = function(st)
				local built = ui.built()
				local set = built ~= st.last and built and built.settings
				return set and (set.LeftSidewalk or set.RightSidewalk) == true
			end,
			progress = function(st)
				return string.format("Sidewalk on: %s. Rebuilt since: %s.",
					if S.LeftSidewalk or S.RightSidewalk then "yes" else "no",
					if ui.built() ~= st.last then "yes (without one)" else "not yet")
			end,
		},
		{
			title = "Cross It With Another Road",
			tab = "Build",
			text = "Place points for a second road that crosses the first (start and finish away from it), then press "
				.. "Build Road From Placed Points. Where roads cross, they join at an intersection, with curb returns, "
				.. "crosswalks and stop lines.",
			targets = function()
				return { ui.placeButton, T.button("Build", "From Placed Points$") }
			end,
			start = function(st)
				local built = ui.built()
				st.last, st.first = built, built and built.id
			end,
			done = function(st)
				local built = ui.built()
				return built ~= st.last and built ~= nil and built.id ~= st.first
			end,
			progress = function()
				local n = T.placed()
				return if n > 0 then string.format("Points placed: %d.", n) else nil
			end,
		},
		{
			title = "Open The Intersections Tab",
			generated = true,
			text = "Click the Intersections tab (outlined): how roads join where they cross.",
			targets = function()
				return { tabs.buttons.Intersections }
			end,
			done = function()
				return tabs.current == "Intersections"
			end,
		},
		{
			title = "Intersections And Turn Lanes",
			tab = "Intersections",
			generated = true,
			text = "With Auto Intersections on (outlined), roads join wherever they cross; the fields under it set their "
				.. "stop lines, crosswalks and corners. For turn lanes, press Pick Approach (outlined), click a road just "
				.. "before an intersection, set Left / Right Turn Lanes (Added Lanes widens the road for them) and press "
				.. "Apply Turn Lanes To Picked Approach.",
			targets = function()
				return { T.row("Intersections", "Auto Intersections"), T.button("Intersections", "^Pick Approach") }
			end,
		},
		{
			title = "Ramps And Roundabouts",
			generated = true,
			text = "For a highway exit or entrance, set Build (Build tab) to < Highway Ramp > and follow the steps it "
				.. "shows; the Ramps tab has its lanes. For a roundabout, set Build to < Roundabout >, press Place "
				.. "Roundabouts and click where each goes (on an intersection, its roads join it); the Roundabouts tab "
				.. "has its size and look. (Both tabs outlined.)",
			targets = function()
				return { tabs.buttons.Ramps, tabs.buttons.Roundabouts }
			end,
		},
		{
			title = "Save Road Points",
			tab = "Build",
			text = "Press Save Road Points (outlined): each road's points are saved as numbered parts in Workspace > "
				.. "Saved Road Points, a folder per road. With Keep Road Points on (outlined), every road keeps its own: "
				.. "move some, select the road's folder and press Build Road From Selection to rebuild it through them.",
			targets = function()
				return { T.button("Build", "^Save Road Points"), T.row("Build", "Keep Road Points") }
			end,
			start = function(st)
				st.had = {}
				for _, f in T.saved() do
					st.had[f] = true
				end
			end,
			done = function(st)
				for _, f in T.saved() do
					if not st.had[f] then
						return true
					end
				end
				return false
			end,
		},
		{
			title = "The Other Tabs",
			text = "Markings, Median and Barriers: lines and lanes, what divides the two ways, and barriers (your own too: "
				.. "Insert Example Barrier shows how). Bike Lanes: a lane for bikes along either side. Emergency: emergency "
				.. "lanes. Platform: a base under the road. MeshParts: MeshParts instead of Parts, or custom meshes. Advanced: "
				.. "how the points become a path (smooth curves, height, closed loops) and fine tuning (the defaults suit "
				.. "nearly every road). The In-Depth tutorial goes through each.",
			targets = function()
				local list = {}
				for _, name in { "Markings", "Median", "Barriers", "Bike Lanes", "Emergency", "Platform", "MeshParts",
					"Advanced" } do
					if tabs.buttons[name].Visible then
						table.insert(list, tabs.buttons[name])
					end
				end
				return list
			end,
		},
		{
			title = "All Done",
			tab = "Build",
			text = "That's the tour! Press Finish to close it. Insert Example Roads (Build tab) builds a set of every kind of "
				.. "road, with signs saying what made each, to look at. Start Tutorial (outlined, at the bottom of the Build "
				.. "tab) runs either tutorial again any time. Happy building!",
			targets = function()
				return { T.button("Build", "^Start Tutorial") }
			end,
		},
	}

	-- The In-Depth tutorial: through every tab and what each part of it does, the quick tutorial's steps (by title)
	-- among its own. (Their targets: rows by label, and these, each found: else an error, outlining nothing, see T.go.)
	function T.rows(tab: string, labels: { string }): { any }
		local list = {}
		for k, label in labels do
			list[k] = T.row(tab, label)
			if not list[k] then
				error("no row " .. label)
			end
		end
		return list
	end
	function T.each(...: any): { any }
		local list = { ... }
		for i = 1, select("#", ...) do
			if list[i] == nil then
				error("not found")
			end
		end
		return list
	end
	-- (the last road built again since the step came up, with settings ok holds for: st.last, see start)
	function T.rebuilt(st: any, ok: (any) -> boolean): boolean
		local built = ui.built()
		return built ~= st.last and built ~= nil and built.settings ~= nil and ok(built.settings)
	end
	local quick: any = {}
	for _, s in T.steps do
		quick[s.title] = s
	end
	T.lists = { quick = T.steps }
	T.lists.deep = {
		quick["The Panel"],
		quick["What To Build"],
		quick["Place Points"],
		quick["Build It"],
		{
			title = "Placed Points",
			tab = "Build",
			text = "Clear Placed Points (outlined) takes away points placed and not built yet. Show Placed Points As sets how "
				.. "each shows: a bar as wide as the road (Road Width) or a Sphere. To join a road that's built already, start "
				.. "or finish on it: on its end the new road carries it on, on its side it branches off at an intersection.",
			targets = function()
				return T.each(T.button("Build", "^Clear Placed Points"), T.row("Build", "Show Placed Points As"))
			end,
		},
		quick["Undo And Rebuild"],
		{
			title = "Build From Selection",
			tab = "Build",
			text = "Instead of placing points, select parts as waypoints in order (Ctrl+Click), or one Model or Folder of "
				.. "numbered parts, and press Build Road From Selection (outlined).",
			targets = function()
				return T.each(T.button("Build", "Selection$"))
			end,
		},
		{
			title = "Use A Road's Settings",
			tab = "Build",
			text = "Every road keeps the settings it was built with. Select any part of one and press Use Selected Road's "
				.. "Settings (outlined): the panel takes them on, to build more roads like it.",
			targets = function()
				return T.each(T.button("Build", "^Use Selected Road's Settings"))
			end,
		},
		quick["Open The Road Tab"],
		quick["Change The Width"],
		quick["Rebuild"],
		{
			title = "The Road's Look",
			tab = "Road",
			generated = true,
			text = "Thickness, Material and Color (outlined) are the road's own look. Click a Material for its list (the "
				.. "built-in materials, then your own MaterialVariants): the Material Preview window shows each one you point "
				.. "at, and a click picks it. Click a Color's swatch for the Color Picker. Lane Merge Taper "
				.. "sets how gently a narrower road widens where it's joined end to end to a wider one.",
			targets = function()
				return T.rows("Road", { "Thickness", "Material", "Color (R, G, B)", "Lane Merge Taper (along per stud wider)" })
			end,
		},
		{
			title = "Road Templates",
			tab = "Road",
			text = "Road Style (outlined): Generated builds the road from parts with the settings on these tabs; Model "
				.. "Template sweeps a model along the path instead (its Template, or a model of your own: select it and press "
				.. "Use Selected As Custom Template, both showing once Road Style is Model Template). Pick an Example Template "
				.. "(a Street, Divided Road or Highway) and press Insert Example Road Template to put it in the Workspace, its "
				.. "parts labelled with what each does.",
			targets = function()
				local list = T.each(T.row("Road", "Road Style"), T.row("Road", "Example Template"),
					T.button("Road", "^Insert Example Road Template"))
				-- (the template's own, while they show)
				if S.Style ~= "Generated" then
					table.move(T.each(T.row("Road", "Template"), T.button("Road", "Custom Template")), 1, 2, #list + 1, list)
				end
				return list
			end,
		},
		{
			title = "More Lanes",
			tab = "Markings",
			generated = true,
			text = "The Markings tab has the road's lanes and lines. Change Lanes Per Direction (outlined), to 2 say, then "
				.. "press Rebuild Last Road (Build tab, outlined). Two-Way off makes a one-way road.",
			targets = function()
				return T.each(T.row("Markings", "Lanes Per Direction"), T.row("Markings", "Two-Way"), tabs.buttons.Build)
			end,
			start = function(st)
				st.last, st.lanes = ui.built(), S.LanesPerDirection
			end,
			done = function(st)
				return T.rebuilt(st, function(set)
					return set.LanesPerDirection ~= st.lanes
				end)
			end,
			progress = function(st)
				return string.format("Lanes per direction: %s (was %s). Rebuilt since: %s.", tostring(S.LanesPerDirection),
					tostring(st.lanes), if ui.built() ~= st.last then "yes (with the lanes as they were)" else "not yet")
			end,
		},
		{
			title = "Line Styles",
			tab = "Markings",
			generated = true,
			text = "Center Line, Lane Lines and Edge Lines (outlined) set each line's style (dashed, solid, double or none); "
				.. "Line Width, Dash Length, Gap Length and Line Color their look. Markings As: Parts, or Texture (painted onto "
				.. "the road: no parts for its lines at all, but no intersections or ramps either).",
			targets = function()
				return T.rows("Markings", { "Center Line", "Lane Lines", "Edge Lines", "Markings As" })
			end,
		},
		{
			title = "Medians",
			tab = "Median",
			generated = true,
			text = "On a two-way road, Median Type (outlined) sets what divides the two ways: None (just the center line), "
				.. "Painted (two solid lines), Raised (a curbed island), Grass, or a Turn Lane both ways turn left from. "
				.. "Median Width sets how far apart; Median Material and Color, an island's look.",
			targets = function()
				return T.rows("Median", { "Median Type (two-way)", "Median Width (between its lines)" })
			end,
		},
		{
			title = "Barriers",
			tab = "Barriers",
			generated = true,
			text = "Median Barrier, Left Edge Barrier and Right Edge Barrier (outlined) add barriers along the road. Barrier "
				.. "Type: Concrete, Guardrail (a post every Guardrail Post Spacing) or Custom; the fields under it set their "
				.. "size and look. At an intersection an edge barrier follows the corner round where both roads have one.",
			targets = function()
				return T.rows("Barriers",
					{ "Median Barrier (two-way)", "Left Edge Barrier", "Right Edge Barrier", "Barrier Type" })
			end,
		},
		{
			title = "Custom Barriers",
			tab = "Barriers",
			generated = true,
			text = "Any part, MeshPart, union or Model can be a barrier: select it and press Use Selected As Custom Barrier "
				.. "(outlined). Insert Example Barrier puts a working one in the Workspace, its parts labelled with what each "
				.. "does; Custom Barrier Fit stretches it along the road, or tiles it.",
			targets = function()
				return T.each(T.button("Barriers", "Custom Barrier"), T.button("Barriers", "^Insert Example Barrier"),
					T.row("Barriers", "Custom Barrier Fit"))
			end,
		},
		quick["Open The Sidewalks Tab"],
		quick["Add A Sidewalk"],
		{
			title = "Detailed Sidewalks",
			tab = "Sidewalks",
			generated = true,
			text = "Sidewalk Style (outlined): Basic, a plain slab and curb (the fewest parts), or Detailed: the curb's edge "
				.. "rounded (Curb Rounding), grooves across the slab (Joints Every), and ramps down to the road at crosswalks "
				.. "and corners (Corner Ramps) with a tactile pad for people with canes (Tactile Paving).",
			targets = function()
				return T.rows("Sidewalks", { "Sidewalk Style", "Curb Rounding (studs)", "Joints Every (studs, 0 = none)",
					"Corner Ramps", "Tactile Paving" })
			end,
		},
		{
			title = "Bike Lanes",
			tab = "Bike Lanes",
			generated = true,
			text = "Turn on Left Bike Lane or Right Bike Lane (outlined), then press Rebuild Last Road (Build tab, outlined). "
				.. "A bike lane runs inside the road's Width beside its edge line (or, Bike Lane Position: Next To Sidewalk, "
				.. "past an emergency lane at the road's edge), in a color of its own with a bike symbol every Symbol Every "
				.. "studs; before an intersection its line turns to dashes where traffic turns across it.",
			targets = function()
				return T.each(T.row("Bike Lanes", "Left Bike Lane"), T.row("Bike Lanes", "Right Bike Lane"), tabs.buttons.Build)
			end,
			start = function(st)
				st.last = ui.built()
			end,
			done = function(st)
				return T.rebuilt(st, function(set)
					return (set.LeftBikeLane or set.RightBikeLane) == true
				end)
			end,
			progress = function(st)
				return string.format("Bike lane on: %s. Rebuilt since: %s.",
					if S.LeftBikeLane or S.RightBikeLane then "yes" else "no",
					if ui.built() ~= st.last then "yes (without one)" else "not yet")
			end,
		},
		quick["Cross It With Another Road"],
		quick["Open The Intersections Tab"],
		{
			title = "Intersection Corners",
			tab = "Intersections",
			text = "With Auto Intersections on (outlined), roads join where they cross, or where one ends on another, with "
				.. "their surfaces within Join Within studs in height (further apart, one passes over the other). Corner "
				.. "Radius and Corner Segments round off the corners.",
			targets = function()
				return T.rows("Intersections", { "Auto Intersections", "Join Within (studs)", "Corner Radius", "Corner Segments" })
			end,
		},
		{
			title = "Stop Lines And Crosswalks",
			tab = "Intersections",
			generated = true,
			text = "Stop Lines (outlined): on every approach, the minor road's only, or none. Crosswalks: Where Sidewalks are, "
				.. "Always or Never, as Zebra stripes or two Lines (Crosswalk Style), each running from curb to curb.",
			targets = function()
				return T.rows("Intersections", { "Stop Lines", "Crosswalks", "Crosswalk Style" })
			end,
		},
		{
			title = "Turn Lanes",
			tab = "Intersections",
			generated = true,
			text = "Each way into an intersection can have turn lanes of its own. Press Pick Approach (outlined) and click a "
				.. "road just before an intersection, on the side traffic comes in from; set Left Turn Lanes, Right Turn Lanes "
				.. "and Turn Lane Style (Existing Lanes marks the road's own lanes, Added Lanes widens the road for them), its "
				.. "Bike Lane Design (Separated, Pocket, Mixing Zone or Protected Corner) and a Slip Lane (a right turn round an "
				.. "island at its corner; Slip Lane Radius makes the island bigger), then press Apply Turn Lanes To Picked "
				.. "Approach.",
			targets = function()
				return T.each(T.button("Intersections", "^Pick Approach"), T.row("Intersections", "Left Turn Lanes"),
					T.row("Intersections", "Right Turn Lanes"), T.row("Intersections", "Turn Lane Style"),
					T.row("Intersections", "Bike Lane Design"), T.row("Intersections", "Slip Lane"),
					T.button("Intersections", "^Apply Turn Lanes"))
			end,
		},
		{
			title = "Guide Lines",
			tab = "Intersections",
			generated = true,
			text = "Guide Lines (outlined) dash lines through an intersection from turn lanes (one or more), between them and "
				.. "beside them, curving into the lanes they turn into. Turns And Straight carries the lines between "
				.. "lanes going straight on across too.",
			targets = function()
				return T.rows("Intersections", { "Guide Lines" })
			end,
		},
		{
			title = "Emergency Lanes",
			tab = "Emergency",
			generated = true,
			text = "Left Emergency Lane and Right Emergency Lane (outlined) add an empty lane between the edge line and the "
				.. "road's edge, Emergency Lane Width wide: the same as the road, or a Custom surface with a material, color "
				.. "and texture of its own (Emergency Lane Surface).",
			targets = function()
				return T.rows("Emergency", { "Left Emergency Lane", "Right Emergency Lane", "Emergency Lane Surface" })
			end,
		},
		{
			title = "Platform",
			tab = "Platform",
			generated = true,
			text = "Platform Under Road (outlined) puts a slab under the road, for bridges, ramps and raised roads: Platform "
				.. "Depth below it, reaching Platform Overhang past each side.",
			targets = function()
				return T.rows("Platform",
					{ "Platform Under Road", "Platform Depth (below the road)", "Platform Overhang (each side)" })
			end,
		},
		{
			title = "Highway Ramps",
			tab = "Ramps",
			generated = true,
			text = "For an exit or entrance, set Build (Build tab) to < Highway Ramp >, press Place Ramp Points, click the "
				.. "highway near its edge where the ramp leaves it, then along the ramp in driving order (an entrance finishes "
				.. "on the highway instead), and press Build Ramp From Placed Points. Ramp Lanes, Taper Length and Merge / Exit "
				.. "Lane Length (outlined) set the lanes it adds beside the highway; Apply Lengths To Selected Ramps changes "
				.. "built ones.",
			targets = function()
				return T.each(T.row("Ramps", "Ramp Lanes"), T.row("Ramps", "Taper Length (per lane)"),
					T.row("Ramps", "Merge / Exit Lane Length (per lane)"), T.button("Ramps", "^Apply Lengths To Selected Ramps"))
			end,
		},
		{
			title = "Roundabouts",
			tab = "Roundabouts",
			generated = true,
			text = "Set Build (Build tab) to < Roundabout >, press Place Roundabouts and click where each goes: on an "
				.. "intersection, its roads join it as entries, with yield lines. Outer Radius, Ring Lanes and Island "
				.. "(outlined) set its size and look; Entry Arrows marks an arrow in each lane coming in (Entry Arrow Style: "
				.. "Right Turn, Lane Use or Fish-Hook).",
			targets = function()
				return T.rows("Roundabouts", { "Outer Radius (0 = auto)", "Ring Lanes", "Island", "Yield Lines", "Entry Arrows",
					"Entry Arrow Style" })
			end,
		},
		{
			title = "MeshParts",
			tab = "MeshParts",
			generated = true,
			text = "Each kind of piece (road, lines, barriers, sidewalks and the rest) can be built from Parts or plain "
				.. "MeshParts (outlined; Set All To MeshPart for every kind). Road Uses Custom Mesh and Lines Use Custom Mesh "
				.. "build them from a mesh of your own instead.",
			targets = function()
				return T.each(T.row("MeshParts", "Road (and intersections, ramps)"), T.button("MeshParts", "^Set All To MeshPart"),
					T.row("MeshParts", "Road Uses Custom Mesh"))
			end,
		},
		{
			title = "Path Settings",
			tab = "Advanced",
			text = "At the top of Advanced: how the points become a path. Smooth Curves (outlined) rounds the road through "
				.. "them (off: straight pieces between them); Simplify Curves & Inclines builds it from far fewer parts; Smooth "
				.. "Climbing Bends keeps hills and climbing bends free of steps; Closed Loop joins the last point back to the "
				.. "first; Height Offset is how far above the points the road's surface lies.",
			targets = function()
				return T.rows("Advanced",
					{ "Smooth Curves", "Simplify Curves & Inclines", "Smooth Climbing Bends", "Closed Loop", "Height Offset" })
			end,
		},
		{
			title = "Advanced",
			tab = "Advanced",
			text = "Fine tuning: levels, marking heights, barrier joints, intersection angles, placed point bars and more, kept "
				.. "with each road like its other settings. The defaults suit nearly every road; Reset Advanced Settings "
				.. "(outlined) puts them back.",
			targets = function()
				return T.each(T.row("Advanced", "Level Flat Bends"), T.button("Advanced", "^Reset Advanced Settings"))
			end,
		},
		quick["Save Road Points"],
		{
			title = "Union Parts",
			tab = "Build",
			text = "Union Parts (outlined, off by default) merges each road's parts of one look into unions after it's built: "
				.. "far fewer instances, at a slower build. A union can't be edited part by part: change a road by rebuilding it.",
			targets = function()
				return T.each(T.row("Build", "Union Parts"))
			end,
		},
		{
			title = "Example Roads",
			tab = "Build",
			text = "Insert Example Roads (outlined) builds a set of every kind of road round the camera's focus: a divided "
				.. "highway with an exit and an entrance, intersections with turn lanes and a roundabout, and signs saying what "
				.. "made each. Select any part of one and press Use Selected Road's Settings to build like it.",
			targets = function()
				return T.each(T.button("Build", "^Insert Example Roads"))
			end,
		},
		quick["All Done"],
	}

	widget:GetPropertyChangedSignal("Enabled"):Connect(function()
		if widget.Enabled then
			T.offer()
		end
	end)
	if widget.Enabled then
		T.offer()
	end
	return T
end

-- The panel, built in a function of its own: its many locals get registers of their own (a chunk has 200).
local function buildPanel()
	local toolbar = plugin:CreateToolbar("Road Builder")
	local openButton = toolbar:CreateButton("RoadBuilder", "Open the Road Builder panel", "", "Road Builder")
	openButton.ClickableWhenViewportHidden = true

	local widget = plugin:CreateDockWidgetPluginGui(
		"RoadBuilderPanel",
		DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 320, 640, 260, 300)
	)
	widget.Title = "Road Builder"
	openButton:SetActive(widget.Enabled)
	openButton.Click:Connect(function()
		widget.Enabled = not widget.Enabled
	end)
	widget:GetPropertyChangedSignal("Enabled"):Connect(function()
		openButton:SetActive(widget.Enabled)
	end)

	local C = Enum.StudioStyleGuideColor
	local themed = {}
	local function theme(inst, prop, color)
		table.insert(themed, { inst, prop, color })
		inst[prop] = settings().Studio.Theme:GetColor(color)
	end
	settings().Studio.ThemeChanged:Connect(function()
		local th = settings().Studio.Theme
		for _, t in themed do
			t[1][t[2]] = th:GetColor(t[3])
		end
	end)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	theme(scroll, "BackgroundColor3", C.MainBackground)
	scroll.Parent = widget

	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 4)
	listLayout.Parent = scroll

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 14)
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.Parent = scroll

	local order = 0
	local container = scroll
	local function add(inst)
		order += 1
		inst.LayoutOrder = order
		inst.Parent = container
		return inst
	end

	-- The settings come in tabs: the buttons along the top (in as many rows as the panel's width needs) each show one
	-- page of them below, which scrolls on its own, and the status shows along the bottom whichever page is open.
	local tabs: any = {
		names = { "Build", "Road", "Markings", "Median", "Barriers", "Sidewalks", "Bike Lanes", "Intersections", "Emergency",
			"Platform", "Ramps", "Roundabouts", "MeshParts", "Advanced" },
		buttons = {},
		pages = {},
		widths = {},
		bar = Instance.new("Frame"),
		footer = Instance.new("Frame"),
	}
	do
		local bar, footer = tabs.bar, tabs.footer
		local PAD, GAP, HEIGHT = 6, 4, 24
		-- (each with a border, drawn outside it, so only the line toward the page shows)
		bar.BorderSizePixel = 1
		bar.Size = UDim2.new(1, 0, 0, HEIGHT + 2 * PAD)
		theme(bar, "BackgroundColor3", C.MainBackground)
		theme(bar, "BorderColor3", C.Border)
		bar.Parent = widget
		footer.BorderSizePixel = 1
		footer.AnchorPoint = Vector2.new(0, 1)
		footer.Position = UDim2.fromScale(0, 1)
		footer.Size = UDim2.fromScale(1, 0)
		footer.AutomaticSize = Enum.AutomaticSize.Y
		theme(footer, "BackgroundColor3", C.MainBackground)
		theme(footer, "BorderColor3", C.Border)
		footer.Parent = widget
		local inset = Instance.new("UIPadding")
		inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
		inset.PaddingTop, inset.PaddingBottom = UDim.new(0, 5), UDim.new(0, 5)
		inset.Parent = footer
		local TextService = game:GetService("TextService")
		for i, name in tabs.names do
			local b = Instance.new("TextButton")
			b.Name = name
			b.Text = name
			b.Font = Enum.Font.SourceSansSemibold
			b.TextSize = 14
			b.BorderSizePixel = 1
			b.Parent = bar
			b.MouseButton1Click:Connect(function()
				tabs.show(name)
			end)
			tabs.buttons[name] = b
			tabs.widths[name] = math.ceil(
				TextService:GetTextSize(name, 14, Enum.Font.SourceSansSemibold, Vector2.new(1000, 100)).X
			) + 10
			local page = Instance.new("Frame")
			page.Name = name
			page.BackgroundTransparency = 1
			page.Size = UDim2.fromScale(1, 0)
			page.AutomaticSize = Enum.AutomaticSize.Y
			page.LayoutOrder = i
			page.Visible = false
			local layout = Instance.new("UIListLayout")
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Padding = UDim.new(0, 4)
			layout.Parent = page
			page.Parent = scroll
			tabs.pages[name] = page
		end
		-- The shown buttons (each as wide as its name) in as few rows as fit them, in order, shared out as evenly as
		-- can be (no lone button on a row of its own), each row's spare width shared among its buttons; the page fills
		-- what's left between the bar and the status.
		function tabs.lay()
			-- (whole pixels, so the buttons' edges stay sharp)
			local width = math.floor(bar.AbsoluteSize.X) - 2 * PAD
			local list, rows = {}, {}
			for _, name in tabs.names do
				if tabs.buttons[name].Visible then
					table.insert(list, name)
				end
			end
			local count, used = 0, math.huge
			for _, name in list do
				if used + GAP + tabs.widths[name] > width then
					count, used = count + 1, tabs.widths[name]
				else
					used += GAP + tabs.widths[name]
				end
			end
			if width > 0 and count > 0 then
				-- cost[r][i]: the least sum of squared spare widths laying the first i buttons in r rows (a row too
				-- wide only for a button wider than the bar on its own); from[r][i]: where its last row starts
				local cost, from = { [0] = { [0] = 0 } }, {}
				for r = 1, count do
					cost[r], from[r] = {}, {}
					for i = r, #list do
						local span = -GAP
						for j = i - 1, r - 1, -1 do
							span += GAP + tabs.widths[list[j + 1]]
							if span > width and j < i - 1 then
								break
							end
							local c = cost[r - 1][j] and cost[r - 1][j] + (width - span) ^ 2
							if c and (not cost[r][i] or c < cost[r][i]) then
								cost[r][i], from[r][i] = c, j
							end
						end
					end
				end
				local i = #list
				for r = count, 1, -1 do
					rows[r] = table.move(list, from[r][i] + 1, i, 1, {})
					i = from[r][i]
				end
			end
			for r, row in rows do
				local spare = width - GAP * (#row - 1)
				for _, name in row do
					spare -= tabs.widths[name]
				end
				local x = PAD
				for k, name in row do
					local w = tabs.widths[name] + math.floor(spare * k / #row) - math.floor(spare * (k - 1) / #row)
					tabs.buttons[name].Position = UDim2.fromOffset(x, PAD + (r - 1) * (HEIGHT + GAP))
					tabs.buttons[name].Size = UDim2.fromOffset(w, HEIGHT)
					x += w + GAP
				end
			end
			local h = 2 * PAD + math.max(#rows, 1) * (HEIGHT + GAP) - GAP
			bar.Size = UDim2.new(1, 0, 0, h)
			-- (clear of the bar's border and the status's)
			scroll.Position = UDim2.fromOffset(0, h + 1)
			scroll.Size = UDim2.new(1, 0, 1, -h - 2 - math.ceil(footer.AbsoluteSize.Y))
		end
		bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(tabs.lay)
		footer:GetPropertyChangedSignal("AbsoluteSize"):Connect(tabs.lay)
		-- the open tab's button stands out, in the theme's colors (again when it changes)
		function tabs.paint()
			local th = settings().Studio.Theme
			for name, b in tabs.buttons do
				local on = name == tabs.current
				b.BackgroundColor3 = th:GetColor(if on then C.DialogMainButton else C.Button)
				b.TextColor3 = th:GetColor(if on then C.DialogMainButtonText else C.ButtonText)
				b.BorderColor3 = th:GetColor(if on then C.DialogMainButton else C.ButtonBorder)
			end
		end
		settings().Studio.ThemeChanged:Connect(tabs.paint)
		-- Shows a tab's page from its top (the first tab's if that tab is hidden or unknown), and remembers it for
		-- next time.
		function tabs.show(name)
			local b = tabs.buttons[name]
			if not (b and b.Visible) then
				name = tabs.names[1]
			end
			tabs.current = name
			for n, page in tabs.pages do
				page.Visible = n == name
			end
			scroll.CanvasPosition = Vector2.new(0, 0)
			tabs.paint()
			plugin:SetSetting("RoadBuilder_PanelTab", name)
		end
		-- what's laid out next goes on this tab's page
		function tabs.open(name)
			tabs.at = tabs.pages[name]
			container = tabs.at
		end
		tabs.open(tabs.names[1])
	end

	local function newLabel(text, bold, color)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = if bold then Enum.Font.SourceSansBold else Enum.Font.SourceSans
		l.TextSize = if bold then 16 else 14
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextWrapped = true
		l.Text = text
		theme(l, "TextColor3", color or C.MainText)
		return l
	end

	local function header(text)
		local l = newLabel(text, true)
		l.Size = UDim2.new(1, 0, 0, 28)
		l.TextYAlignment = Enum.TextYAlignment.Bottom
		add(l)
	end

	-- Starts a group of rows that can be shown or hidden together, on the tab being laid out (see tabs.open).
	local function section(title)
		local f = Instance.new("Frame")
		f.BackgroundTransparency = 1
		f.Size = UDim2.new(1, 0, 0, 0)
		f.AutomaticSize = Enum.AutomaticSize.Y
		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 4)
		layout.Parent = f
		container = tabs.at
		add(f)
		container = f
		header(title)
		return f
	end

	local function note(text)
		local l = newLabel(text, false, C.DimmedText)
		l.Size = UDim2.new(1, 0, 0, 0)
		l.AutomaticSize = Enum.AutomaticSize.Y
		return add(l)
	end

	local function row(text)
		local f = Instance.new("Frame")
		f.BackgroundTransparency = 1
		f.Size = UDim2.new(1, 0, 0, 22)
		local l = newLabel(text)
		l.Size = UDim2.new(0.55, -6, 1, 0)
		l.Parent = f
		return add(f), l
	end

	local function control(parent, class)
		local c = Instance.new(class)
		c.Size = UDim2.new(0.45, 0, 1, 0)
		c.Position = UDim2.fromScale(0.55, 0)
		c.Font = Enum.Font.SourceSans
		c.TextSize = 14
		c.BorderSizePixel = 1
		theme(c, "TextColor3", C.MainText)
		theme(c, "BorderColor3", C.Border)
		theme(c, "BackgroundColor3", if class == "TextBox" then C.InputFieldBackground else C.Button)
		if class == "TextBox" then
			c.ClearTextOnFocus = false
		end
		c.Parent = parent
		return c
	end

	local refreshField = {}

	-- The material fields' lists, with the Material Preview window showing each material in them, and the Color Picker
	-- window opened by the color fields' swatches (each window made the first time it's wanted): see materialField and
	-- colorField. (One table, for the panel's locals: a function has room for 200.)
	local pickers: any = { preview = {}, color = { h = 0, s = 0, v = 0, rgb = { 0, 0, 0 }, original = { 0, 0, 0 } } }

	-- A field's name in a window of its own: its label without a note in brackets, after the name of the tab being laid
	-- out where that leaves one word (on Road, "Material" is "Road Material").
	function pickers.name(text: string): string
		local name = text:gsub("%s*%b()$", "")
		return if name:find(" ") then name else tabs.at.Name .. " " .. name
	end

	-- The Material Preview window: a material on a sample (a slab, like a piece of road, and a ball) in its field's color.
	-- show(field, name, open) shows material name (built-in, or custom: on its base material, as Materials.paint gives a
	-- part) for field = { key, color, name } (its setting's key, its color setting's, and what it's called), opening the
	-- window with open; changed(key) shows it again when the field's setting or its color changes. (Nothing listens to
	-- the window itself: it's closed with its own X.)
	do
		local pv = pickers.preview
		local function make()
			local window = plugin:CreateDockWidgetPluginGui(
				"RoadBuilderMaterialPreview",
				DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, true, 260, 300, 180, 200)
			)
			window.Title = "Material Preview"
			local view = Instance.new("ViewportFrame")
			view.Size = UDim2.new(1, 0, 1, -46)
			view.BorderSizePixel = 0
			theme(view, "BackgroundColor3", C.ViewPortBackground)
			view.Ambient = Color3.fromRGB(140, 140, 140)
			view.LightColor = Color3.fromRGB(255, 255, 255)
			view.LightDirection = Vector3.new(-0.7, -1, -0.3)
			local camera = Instance.new("Camera")
			camera.FieldOfView = 40
			camera.CFrame = CFrame.lookAt(Vector3.new(10, 8.5, 12.5), Vector3.new(0, -0.4, 0))
			camera.Parent = view
			view.CurrentCamera = camera
			pv.sample = {}
			for k, name in { "Slab", "Ball" } do
				local p = Instance.new("Part")
				p.Name = name
				p.Anchored = true
				if k == 1 then
					p.Size = Vector3.new(8, 1, 8)
					p.CFrame = CFrame.new(0, -0.5, 0)
				else
					p.Shape = Enum.PartType.Ball
					p.Size = Vector3.one * 3.5
					p.CFrame = CFrame.new(0.5, 1.75, 0.5)
				end
				p.Parent = view
				pv.sample[k] = p
			end
			view.Parent = window
			-- (below it: the material's name, and what kind it is)
			local strip = Instance.new("Frame")
			strip.AnchorPoint = Vector2.new(0, 1)
			strip.Position = UDim2.fromScale(0, 1)
			strip.Size = UDim2.new(1, 0, 0, 46)
			strip.BorderSizePixel = 0
			theme(strip, "BackgroundColor3", C.MainBackground)
			strip.Parent = window
			pv.label = newLabel("", true)
			pv.kind = newLabel("", false, C.DimmedText)
			for k, l in { pv.label, pv.kind } do
				l.Position = UDim2.fromOffset(8, k * 20 - 16)
				l.Size = UDim2.new(1, -16, 0, 18)
				l.TextWrapped = false
				l.TextTruncate = Enum.TextTruncate.AtEnd
				l.Parent = strip
			end
			pv.window = window
		end
		function pv.show(field: any, name: string, open: boolean?)
			if not pv.window then
				if not open then
					return
				end
				make()
			end
			pv.field, pv.name = field, name
			local mat, variant, kind = Materials.builtin(name), "", "Built-in material"
			if not mat then
				for _, v in Materials.custom() do
					if v.Name == name then
						mat, variant = v.BaseMaterial, v.Name
						kind = "Custom material: a MaterialVariant on " .. v.BaseMaterial.Name
						break
					end
				end
			end
			if not mat then
				mat = Materials.builtin(DEFAULTS[field.key])
				kind = "Not found: builds as " .. DEFAULTS[field.key] .. ", the default"
			end
			local color = S[field.color]
			for _, p in pv.sample do
				-- (the material first, as Materials.paint: a custom material only shows on a part in its base material)
				p.Material = mat
				p.MaterialVariant = variant
				p.Color = if type(color) == "table" then toColor(color) else Color3.fromRGB(163, 162, 165)
			end
			pv.window.Title = "Material Preview: " .. field.name
			pv.label.Text = name
			pv.kind.Text = kind
			if open then
				pv.window.Enabled = true
			end
		end
		function pv.changed(key: string)
			local field = pv.field
			if field and (key == field.key or key == field.color) then
				pv.show(field, if key == field.key then S[key] else pv.name)
			end
		end
	end

	-- A material field's control (see materialField): button b, in its row f (22 tall), shows the setting and, clicked,
	-- drops a list of names() down under the row (the row growing round it, so the rows below move down), the setting's
	-- highlighted; clicked again, or another field's list opened (pickers.close), it closes. The Material Preview shows
	-- each name the mouse passes over, and the setting again once it leaves the list; clicking one picks it. field: see
	-- pickers.preview. Returns the function showing the setting.
	function pickers.dropdown(f: any, b: any, field: any, names: () -> { string }): () -> ()
		local key = field.key
		local LINE, MOST = 20, 8
		b.Size = UDim2.new(0.45, 0, 0, 22)
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.TextTruncate = Enum.TextTruncate.AtEnd
		local inset = Instance.new("UIPadding")
		inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 6), UDim.new(0, 20)
		inset.Parent = b
		-- (in the padding on its right)
		local arrow = Instance.new("TextLabel")
		arrow.Name = "Arrow"
		arrow.BackgroundTransparency = 1
		arrow.Position = UDim2.new(1, 4, 0, 0)
		arrow.Size = UDim2.new(0, 12, 1, 0)
		arrow.Font = Enum.Font.SourceSans
		arrow.TextSize = 10
		arrow.Text = "\u{25BC}"
		theme(arrow, "TextColor3", C.DimmedText)
		arrow.Parent = b
		local drop: any = nil
		local function close()
			if drop then
				drop:Destroy()
				drop = nil
			end
			arrow.Text = "\u{25BC}"
			f.Size = UDim2.new(1, 0, 0, 22)
			if pickers.close == close then
				pickers.close = nil
			end
		end
		local function open()
			if pickers.close then
				pickers.close()
			end
			local th = settings().Studio.Theme
			local list = names()
			local at = table.find(list, S[key])
			drop = Instance.new("ScrollingFrame")
			drop.Name = "List"
			drop.Position = UDim2.fromOffset(0, 24)
			drop.Size = UDim2.new(1, 0, 0, math.min(#list, MOST) * LINE)
			drop.CanvasSize = UDim2.fromOffset(0, #list * LINE)
			drop.ScrollBarThickness = 6
			drop.ScrollingDirection = Enum.ScrollingDirection.Y
			drop.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
			drop.BorderSizePixel = 1
			drop.BackgroundColor3 = th:GetColor(C.InputFieldBackground)
			drop.BorderColor3 = th:GetColor(C.Border)
			for i, name in list do
				local e = Instance.new("TextButton")
				e.Name = name
				e.Position = UDim2.fromOffset(0, (i - 1) * LINE)
				e.Size = UDim2.new(1, 0, 0, LINE)
				e.BorderSizePixel = 0
				e.Font = Enum.Font.SourceSans
				e.TextSize = 14
				e.TextXAlignment = Enum.TextXAlignment.Left
				e.TextTruncate = Enum.TextTruncate.AtEnd
				-- (the setting takes the plain name)
				e.Text = name .. (if Materials.builtin(name) then "" else " (custom)")
				e.BackgroundColor3 = th:GetColor(if i == at then C.DialogMainButton else C.InputFieldBackground)
				e.TextColor3 = th:GetColor(if i == at then C.DialogMainButtonText else C.MainText)
				local pad = Instance.new("UIPadding")
				pad.PaddingLeft = UDim.new(0, 6)
				pad.Parent = e
				e.MouseEnter:Connect(function()
					pickers.preview.show(field, name)
				end)
				e.MouseButton1Click:Connect(function()
					S[key] = name
					save()
					close()
					refreshField[key]()
				end)
				e.Parent = drop
			end
			drop.MouseLeave:Connect(function()
				pickers.preview.show(field, S[key])
			end)
			drop.Parent = f
			-- (the setting in sight, toward the middle where it can be)
			drop.CanvasPosition = Vector2.new(0, math.clamp(((at or 1) - MOST / 2) * LINE, 0, math.max(#list - MOST, 0) * LINE))
			arrow.Text = "\u{25B2}"
			f.Size = UDim2.new(1, 0, 0, 24 + drop.Size.Y.Offset)
			pickers.close = close
			pickers.preview.show(field, S[key], true)
		end
		b.MouseButton1Click:Connect(function()
			if drop then
				close()
			else
				open()
			end
		end)
		return function()
			b.Text = S[key] .. (if table.find(names(), S[key]) then "" else " (not found)")
			pickers.preview.changed(key)
		end
	end

	-- The Color Picker window, opened by a color field's swatch (see colorField) and kept for whichever was clicked last.
	-- A square of saturation (across) and value (up) in the hue picked on the bar beside it, both dragged on; the color
	-- as HTML (hex) and as R, G and B, typed in; swatches of the new color and the original (as it was when the picker
	-- opened for the field), Revert (to that) and Done. Each kept in step as any one changes, the setting and its field
	-- too (saved as a drag ends, a box is left, on Revert and on Done). open(key, name) opens it for color setting key
	-- (its field called name); changed(key) follows a change made elsewhere (each refreshField). The color is kept as
	-- rgb (whole, 0-255) and h, s, v (0-1) apart, so the hue stays put through greys and black, which have none, and the
	-- saturation through black; key: the setting it's picked for; win: the window's parts.
	do
		local cp = pickers.color
		local win: any = {}
		local function whole(rgb: any): { number }
			local out = {}
			for i = 1, 3 do
				local n = tonumber(rgb[i]) or 0
				out[i] = if n == n then math.clamp(math.round(n), 0, 255) else 0
			end
			return out
		end
		local function same(a: { number }, b: { number }): boolean
			return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
		end
		local function fromHSV(): { number }
			local c = Color3.fromHSV(cp.h, cp.s, cp.v)
			return whole({ c.R * 255, c.G * 255, c.B * 255 })
		end
		-- (from R, G and B: only what they decide changes)
		local function setRGB(rgb: any)
			cp.rgb = whole(rgb)
			if same(cp.rgb, fromHSV()) then
				return
			end
			local h, s, v = Color3.fromRGB(cp.rgb[1], cp.rgb[2], cp.rgb[3]):ToHSV()
			if v > 0 and s > 0 then
				cp.h = h
			end
			if v > 0 then
				cp.s = s
			end
			cp.v = v
		end
		-- the setting takes the color and its field shows it (saved, with commit)
		local function apply(commit: boolean?)
			S[cp.key] = table.clone(cp.rgb)
			if commit then
				save()
			end
			refreshField[cp.key]()
		end
		-- Everything shows the color but the box being typed in (left as typed), quietly: their own changes aren't
		-- typing.
		local function paint(typing: any?)
			local rgb = cp.rgb
			cp.quiet = true
			win.square.BackgroundColor3 = Color3.fromHSV(cp.h, 1, 1)
			win.dot.Position = UDim2.fromScale(cp.s, 1 - cp.v)
			win.ring.Color = if cp.v > 0.6 and cp.s < 0.4 then Color3.new(0, 0, 0) else Color3.new(1, 1, 1)
			win.marker.Position = UDim2.fromScale(0.5, cp.h)
			win.new.BackgroundColor3 = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
			win.old.BackgroundColor3 = toColor(cp.original)
			if typing ~= win.hex then
				win.hex.Text = string.format("#%02X%02X%02X", rgb[1], rgb[2], rgb[3])
			end
			for i, box in win.boxes do
				if typing ~= box then
					box.Text = tostring(rgb[i])
				end
			end
			cp.quiet = false
		end
		-- "#RRGGBB" or "#RGB" (the # optional, in either case) as R, G and B; nil if it isn't one
		local function hexColor(text: string): any
			local digits = text:match("^%s*#?(%x+)%s*$")
			if digits and #digits == 3 then
				digits = digits:gsub("%x", "%0%0")
			end
			if not digits or #digits ~= 6 then
				return nil
			end
			return { tonumber(digits:sub(1, 2), 16), tonumber(digits:sub(3, 4), 16), tonumber(digits:sub(5, 6), 16) }
		end
		local function make()
			local window = plugin:CreateDockWidgetPluginGui(
				"RoadBuilderColorPicker",
				DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, true, 372, 200, 372, 200)
			)
			window.Title = "Color Picker"
			window.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			win.window = window
			-- (all of it: a drag is followed over it, and ends on leaving it)
			local root = Instance.new("Frame")
			root.Name = "Root"
			root.Size = UDim2.fromScale(1, 1)
			root.BorderSizePixel = 0
			theme(root, "BackgroundColor3", C.MainBackground)
			root.Parent = window
			local function frame(name: string, x: number, y: number, w: number, h: number): any
				local fr = Instance.new("Frame")
				fr.Name = name
				fr.Position = UDim2.fromOffset(x, y)
				fr.Size = UDim2.fromOffset(w, h)
				fr.BorderSizePixel = 1
				theme(fr, "BorderColor3", C.Border)
				fr.Parent = root
				return fr
			end
			-- saturation across and value up: the hue (its background) whitened toward the left, darkened toward the
			-- bottom
			local square = frame("Square", 10, 10, 180, 180)
			for k, fade in { NumberSequence.new(0, 1), NumberSequence.new(1, 0) } do
				local layer = Instance.new("Frame")
				layer.Size = UDim2.fromScale(1, 1)
				layer.BorderSizePixel = 0
				layer.BackgroundColor3 = if k == 1 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
				layer.ZIndex = k
				local gradient = Instance.new("UIGradient")
				gradient.Transparency = fade
				gradient.Rotation = if k == 1 then 0 else 90
				gradient.Parent = layer
				layer.Parent = square
			end
			local dot = Instance.new("Frame")
			dot.Name = "Dot"
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.Size = UDim2.fromOffset(12, 12)
			dot.BackgroundTransparency = 1
			dot.ZIndex = 3
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(1, 0)
			round.Parent = dot
			local ring = Instance.new("UIStroke")
			ring.Thickness = 2
			ring.Parent = dot
			dot.Parent = square
			-- the hues down the bar: red, yellow, green, cyan, blue, magenta and red again
			local bar = frame("Hue", 200, 10, 20, 180)
			bar.BackgroundColor3 = Color3.new(1, 1, 1)
			local keys = {}
			for i = 0, 6 do
				keys[i + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i % 6) / 6, 1, 1))
			end
			local hues = Instance.new("UIGradient")
			hues.Color = ColorSequence.new(keys)
			hues.Rotation = 90
			hues.Parent = bar
			local marker = Instance.new("Frame")
			marker.Name = "Marker"
			marker.AnchorPoint = Vector2.new(0.5, 0.5)
			marker.Size = UDim2.new(1, 6, 0, 4)
			marker.BorderSizePixel = 1
			marker.BackgroundColor3 = Color3.new(1, 1, 1)
			marker.BorderColor3 = Color3.new(0, 0, 0)
			marker.Parent = bar
			win.square, win.dot, win.ring, win.marker = square, dot, ring, marker

			-- Dragging: begun on the square or the bar, followed over the window, ended on letting go or leaving it.
			local function follow(input: any)
				local at = cp.drag
				if not at then
					return
				end
				local size = at.AbsoluteSize
				local x = math.clamp((input.Position.X - at.AbsolutePosition.X) / math.max(size.X, 1), 0, 1)
				local y = math.clamp((input.Position.Y - at.AbsolutePosition.Y) / math.max(size.Y, 1), 0, 1)
				if at == square then
					cp.s, cp.v = x, 1 - y
				else
					cp.h = y
				end
				cp.rgb = fromHSV()
				apply()
				paint()
			end
			local function stop()
				if cp.drag then
					cp.drag = nil
					save()
				end
			end
			for _, g in { square, bar } do
				g.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 then
						cp.drag = g
						follow(input)
					end
				end)
			end
			for _, g in { root, square, bar } do
				g.InputChanged:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseMovement then
						follow(input)
					end
				end)
				g.InputEnded:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 then
						stop()
					end
				end)
			end
			root.MouseLeave:Connect(stop)

			-- down the right: the swatches, the boxes and the buttons
			local function caption(text: string, y: number)
				local l = newLabel(text)
				l.Position = UDim2.fromOffset(230, y)
				l.Size = UDim2.fromOffset(58, 22)
				l.Parent = root
			end
			caption("New", 10)
			win.new = frame("New", 290, 11, 72, 20)
			caption("Original", 36)
			win.old = frame("Original", 290, 37, 72, 20)
			local function boxAt(name: string, text: string, y: number): any
				caption(text, y)
				local b = Instance.new("TextBox")
				b.Name = name
				b.Position = UDim2.fromOffset(290, y)
				b.Size = UDim2.fromOffset(72, 22)
				b.Font = Enum.Font.SourceSans
				b.TextSize = 14
				b.BorderSizePixel = 1
				b.ClearTextOnFocus = false
				theme(b, "TextColor3", C.MainText)
				theme(b, "BorderColor3", C.Border)
				theme(b, "BackgroundColor3", C.InputFieldBackground)
				b.Parent = root
				return b
			end
			-- typed: the color as soon as it's one (the box typed in left as it is), the box tidied once it's left
			local function typed(b: any, rgb: any)
				if cp.quiet or not rgb then
					return
				end
				rgb = whole(rgb)
				if not same(rgb, cp.rgb) then
					setRGB(rgb)
					apply()
					paint(b)
				end
			end
			local function left()
				save()
				paint()
			end
			local hex = boxAt("Hex", "HTML", 62)
			hex:GetPropertyChangedSignal("Text"):Connect(function()
				typed(hex, hexColor(hex.Text))
			end)
			hex.FocusLost:Connect(left)
			win.hex, win.boxes = hex, {}
			for i, name in { "R", "G", "B" } do
				local b = boxAt(name, name, 62 + 26 * i)
				b:GetPropertyChangedSignal("Text"):Connect(function()
					local n = tonumber(b.Text)
					if n and n == n then
						local rgb = table.clone(cp.rgb)
						rgb[i] = n
						typed(b, rgb)
					end
				end)
				b.FocusLost:Connect(left)
				win.boxes[i] = b
			end
			local function action(text: string, x: number, main: boolean): any
				local b = Instance.new("TextButton")
				b.Name = text
				b.Text = text
				b.Position = UDim2.fromOffset(x, 168)
				b.Size = UDim2.fromOffset(62, 22)
				b.Font = Enum.Font.SourceSansSemibold
				b.TextSize = 14
				b.BorderSizePixel = 1
				theme(b, "BackgroundColor3", if main then C.DialogMainButton else C.Button)
				theme(b, "TextColor3", if main then C.DialogMainButtonText else C.ButtonText)
				theme(b, "BorderColor3", if main then C.DialogMainButton else C.ButtonBorder)
				b.Parent = root
				return b
			end
			action("Revert", 230, false).MouseButton1Click:Connect(function()
				setRGB(cp.original)
				apply(true)
				paint()
			end)
			action("Done", 300, true).MouseButton1Click:Connect(function()
				cp.drag = nil
				save()
				window.Enabled = false
			end)
		end
		function cp.open(key: string, name: string)
			if not win.window then
				make()
			end
			-- (opened again for the field it's open for, it keeps the original)
			if key ~= cp.key or not win.window.Enabled then
				cp.original = whole(S[key])
			end
			cp.key, cp.drag = key, nil
			setRGB(S[key])
			win.window.Title = "Color: " .. name
			win.window.Enabled = true
			paint()
		end
		function cp.changed(key: string)
			if key == cp.key and win.window and not same(whole(S[key]), cp.rgb) then
				setRGB(S[key])
				paint()
			end
		end
	end

	local function numberField(text, key, min, max, integer, onChange)
		local box = control(row(text), "TextBox")
		box.Text = tostring(S[key])
		-- a setting can have a field in two places: each shows what is set in the other
		local others = refreshField[key]
		refreshField[key] = function()
			box.Text = tostring(S[key])
			if others then
				others()
			end
		end
		box.FocusLost:Connect(function()
			local v = tonumber(box.Text)
			if v then
				local before = S[key]
				S[key] = math.clamp(if integer then math.round(v) else v, min, max)
				save()
				if onChange and S[key] ~= before then
					onChange()
				end
			end
			refreshField[key]()
		end)
	end

	local function textField(text, key, placeholder)
		local box = control(row(text), "TextBox")
		box.Text = S[key]
		box.PlaceholderText = placeholder
		box.FocusLost:Connect(function()
			S[key] = box.Text:match("^%s*(.-)%s*$")
			box.Text = S[key]
			save()
		end)
	end

	local function toggleField(text, key, onChange)
		local b = control(row(text), "TextButton")
		refreshField[key] = function()
			b.Text = if S[key] then "On" else "Off"
		end
		refreshField[key]()
		b.MouseButton1Click:Connect(function()
			S[key] = not S[key]
			save()
			refreshField[key]()
			if onChange then
				onChange()
			end
		end)
	end

	-- Left click cycles forward, right click backward. options: the list, or a function giving it (asked on each click,
	-- for lists that change; a value missing from such a list is kept and shown as missing).
	local function choiceField(text, key, options, onChange)
		local live = type(options) == "function"
		local function list()
			return if live then options() else options
		end
		if not live and not table.find(options, S[key]) then
			S[key] = DEFAULTS[key]
		end
		local b = control(row(text), "TextButton")
		refreshField[key] = function()
			local missing = live and not table.find(list(), S[key])
			b.Text = "< " .. S[key] .. (if missing then " (not found)" else "") .. " >"
		end
		refreshField[key]()
		local function step(dir)
			local opts = list()
			local at = table.find(opts, S[key]) or (if dir > 0 then 0 else 1)
			S[key] = opts[(at + dir - 1) % #opts + 1]
			save()
			refreshField[key]()
			if onChange then
				onChange()
			end
		end
		b.MouseButton1Click:Connect(function()
			step(1)
		end)
		b.MouseButton2Click:Connect(function()
			step(-1)
		end)
	end

	-- A material setting: a button showing it, dropping a list down under its row of the built-in materials, then every
	-- custom material (MaterialVariant) in MaterialService, each shown in the Material Preview window as the mouse
	-- passes over it, in the matching color setting (see pickers.dropdown).
	local function materialField(text, key, builtin)
		local f, label = row(text)
		label.Size = UDim2.new(0.55, -6, 0, 22)
		local field = { key = key, color = (key:gsub("Material$", "Color")), name = pickers.name(text) }
		refreshField[key] = pickers.dropdown(f, control(f, "TextButton"), field, function()
			local names = table.clone(builtin)
			if Materials.builtin(S[key]) and not table.find(names, S[key]) then
				table.insert(names, S[key])
			end
			local custom = {}
			for _, v in Materials.custom() do
				if not table.find(custom, v.Name) then
					table.insert(custom, v.Name)
				end
			end
			table.sort(custom)
			table.move(custom, 1, #custom, #names + 1, names)
			return names
		end)
		refreshField[key]()
	end

	-- A color setting: typed as R, G, B, or picked in the Color Picker window its swatch opens (see pickers.color).
	local function colorField(text, key)
		local f = row(text)
		local box = control(f, "TextBox")
		box.Size = UDim2.new(0.45, -26, 1, 0)
		local swatch = Instance.new("TextButton")
		swatch.Name = "Swatch"
		swatch.Text = ""
		swatch.AutoButtonColor = false
		swatch.Size = UDim2.fromOffset(20, 20)
		swatch.Position = UDim2.new(1, -20, 0, 1)
		theme(swatch, "BorderColor3", C.Border)
		swatch.Parent = f
		local function show()
			local c = S[key]
			box.Text = string.format("%d, %d, %d", math.floor(c[1]), math.floor(c[2]), math.floor(c[3]))
			swatch.BackgroundColor3 = toColor(c)
			-- (the windows showing it follow)
			pickers.color.changed(key)
			pickers.preview.changed(key)
		end
		refreshField[key] = show
		show()
		local name = pickers.name(text)
		swatch.MouseButton1Click:Connect(function()
			pickers.color.open(key, name)
		end)
		box.FocusLost:Connect(function()
			local r, g, b = box.Text:match("(%d+)%D+(%d+)%D+(%d+)")
			if r then
				S[key] = { math.min(tonumber(r), 255), math.min(tonumber(g), 255), math.min(tonumber(b), 255) }
				save()
			end
			show()
		end)
	end

	local function button(text, onClick)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, 0, 0, 28)
		b.Font = Enum.Font.SourceSansSemibold
		b.TextSize = 15
		b.BorderSizePixel = 1
		b.Text = text
		theme(b, "TextColor3", C.ButtonText)
		theme(b, "BackgroundColor3", C.Button)
		theme(b, "BorderColor3", C.Border)
		b.MouseButton1Click:Connect(onClick)
		return add(b)
	end

	local statusLabel = newLabel("Ready.", false, C.DimmedText)
	statusLabel.Size = UDim2.new(1, 0, 0, 0)
	statusLabel.AutomaticSize = Enum.AutomaticSize.Y

	local function setStatus(msg)
		statusLabel.Text = msg
	end

	--------------------------------------------------------------------------------
	-- Actions
	--------------------------------------------------------------------------------

	-- (the thread running an action: another waits its turn; one that died without finishing, as when Studio stops a
	-- script that ran too long, frees it, so the panel never stays stuck; an error shows here and in the Output, with
	-- where it happened)
	local busy: thread? = nil
	local function run(fn)
		if busy and coroutine.status(busy) ~= "dead" then
			return
		end
		busy = coroutine.running()
		local ok, err = xpcall(fn, function(e: any): any
			return { e, debug.traceback(tostring(e), 2) }
		end)
		busy = nil
		if not ok then
			setStatus("Error: " .. tostring(err[1]))
			warn("[Road Builder] " .. tostring(err[2]))
		end
	end

	-- lastBuild = { id, points, model, ramp = params or nil, settings = what it was built with, panel = the panel's
	-- settings then }, for Rebuild Last Road
	local lastBuild: any

	-- Road contexts (see roadContext) of the stored roads recs, by id, for snapping and checking ramps: each is kept
	-- while its road's data and position stay the same, so clicking along a ramp doesn't lay the highway out each time.
	-- all: template roads' too (see TemplateRoad.context), for where they meet roads (no ramp joins one).
	local contextsFor
	do
		local contextCache = {}
		function contextsFor(recs: any, all: boolean?): any
			for id in contextCache do
				if not recs[id] then
					contextCache[id] = nil
				end
			end
			return function(id)
				local rec = recs[id]
				if not rec or rec.ramp then
					return nil
				end
				local model = rec.model
				local key = if model
					then tostring(model:GetAttribute(DATA_ATTR)) .. tostring(model:GetPivot()) .. Connect.key(rec)
					else nil
				local kept = contextCache[id]
				local ctx
				if key and kept and kept.key == key and kept.model == model then
					ctx = kept.ctx or nil
				else
					ctx = roadContext(rec) or TemplateRoad.context(rec)
					if key then
						contextCache[id] = { key = key, model = model, ctx = ctx or false }
					end
				end
				return if ctx and (all or not ctx.template) then ctx else nil
			end
		end
	end

	-- Builds a road from waypoints, or a ramp with rampParams = { lanes, taper, laneLength, start?, finish? } (start /
	-- finish = ids of the roads its first / last point joins; found from the points when missing). rebuild = lastBuild
	-- to replace. Everything is built first, so the undo step only swaps the new models in (and runs onBuilt, if given).
	-- recs (optional) = the stored roads to build among, when start / finish came from them (a copied road gets a new id
	-- each time they're read). ends (optional, a road) = the built roads' ends its first / last point was snapped onto
	-- ({ start, finish } = { id, at }, see Connect.plan).
	-- ring: a roundabout's (see Ring): points round it, built with the panel's settings as its ring needs them (or with
	-- ring's, a table of them).
	local function build(points: any, rebuild: any, rampParams: any, onBuilt: any?, recs: any?, ends: any?, ring: any?)
		recs = recs or storedRoads()
		Connect.resolve(recs)
		breathe()
		local id = if rebuild then rebuild.id else HttpService:GenerateGUID(false)
		local panel = settingsSnapshot()
		local using = panel
		if rebuild and rebuild.settings and rebuild.panel then
			-- (only what has changed on the panel since it was built: the rest as built, which may be the look of a road
			-- it carried on and took in, at that road's Height Offset; a setting it has no record of was the default)
			using = table.clone(panel)
			for k, default in DEFAULTS do
				if Connect.same(panel[k], rebuild.panel[k]) then
					local v = rebuild.settings[k]
					if v == nil then
						v = default
					end
					using[k] = if type(v) == "table" then table.clone(v) else v
				end
			end
		end
		if ring then
			-- (as the panel has them, or ring: a table of them as Ring.settings gives, sized to fit, see buildRing)
			using = if type(ring) == "table" then ring else Ring.settings(panel)
		end
		-- (with the custom template's name, for a template road: see TemplateRoad.named)
		using = TemplateRoad.named(using)
		local model = rebuild and rebuild.model
		if rebuild and not (model and model.Parent) and recs[id] then
			-- (undone since: the road back in its place under that id is the one replaced)
			model = recs[id].model
		end
		local target: any = { id = id, points = points, settings = using, model = model, roundabout = if ring then true else nil }
		if model and model.Parent then
			-- (still joined end to end where it was, with its turn lanes)
			local stored = readRoad(model)
			target.links = stored and stored.links
			target.turns = stored and stored.turns
		end
		if rebuild and rebuild.turns then
			target.turns = if next(rebuild.turns) then rebuild.turns else nil
		end
		local taken: { any } = {}
		if ends and not rampParams and (ends.start or ends.finish) then
			target, taken = Connect.plan(points, ends, target.settings, recs, id)
		end
		-- (no wider where it carries on half of a two-way road than that half)
		local wide = tonumber(target.settings.Width) or DEFAULTS.Width
		if not rampParams then
			target.settings = Connect.fit(target.settings, target.links, recs)
		end
		local narrowed = target.narrowed or (tonumber(target.settings.Width) or DEFAULTS.Width) < wide - 0.05
		if target.links and next(target.links) and target.settings.Closed then
			-- (a road joined end to end runs on from those ends: not a loop of its own)
			target.settings = table.clone(target.settings)
			target.settings.Closed = false
		end
		if rampParams then
			if not (rampParams.start or rampParams.finish) then
				local ctxOf: any = contextsFor(recs)
				rampParams.start, rampParams.finish = findRampRoads(points, rampParams.lanes, recs, ctxOf)
				if not (rampParams.start or rampParams.finish) then
					error(explainRampMiss(points, rampParams.lanes, recs, ctxOf), 0)
				end
			end
			target.ramp = rampParams
		end
		local built: any, overlaps: number = buildNetwork(target, recs)
		-- (Union Parts: parts taken into unions, and the unions made)
		local unitedParts, unions = 0, 0
		record(if rampParams then "Build Ramp" elseif ring then "Build Roundabout" else "Build Road", function()
			local folder = workspace:FindFirstChild(ROADS_FOLDER)
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = ROADS_FOLDER
				folder.Parent = workspace
			end
			for _, b in built do
				local old = b.rec.model
				local parent = if old and old.Parent then old.Parent else folder
				if old then
					old.Parent = nil
				end
				b.model.Parent = parent
				if b.rec.settings and b.rec.settings.UnionParts then
					local p, u = Materials.unionModel(b.model)
					unitedParts += p
					unions += u
				end
			end
			-- roads taken into the one built (see Connect.plan)
			for _, rec in taken do
				if rec.model then
					rec.model.Parent = nil
				end
			end
			-- (Keep Road Points: its points kept as numbered parts, those of roads it took in let go, see SavedPoints)
			if panel.KeepRoadPoints and not ring and built[1] then
				local kept = workspace:FindFirstChild(SavedPoints.FOLDER)
				if not kept then
					kept = Instance.new("Folder")
					kept.Name = SavedPoints.FOLDER
					kept.Parent = workspace
				end
				for _, rec in taken do
					for _, f in kept:GetChildren() do
						if f:GetAttribute("RoadPointsOf") == rec.id then
							f.Parent = nil
						end
					end
				end
				SavedPoints.save({ built[1].model }, kept)
			end
			if onBuilt then
				onBuilt()
			end
		end)
		local main = built[1]
		lastBuild = {
			id = target.id, points = target.points, model = main.model, ramp = rampParams, settings = target.settings, panel = panel,
			roundabout = if ring then true else nil,
		}
		Selection:Set({ main.model })
		local st: any = main.stats
		local what = if st.describe
			then st.describe
			else string.format("%d road, %d marking", st.surface, st.marking)
				.. (if st.barrier > 0 then string.format(", %d barrier", st.barrier) else "")
				.. (if (st.shoulder or 0) > 0 then string.format(", %d emergency lane", st.shoulder) else "")
		local others = if #built > 1 then string.format(" Updated %d connected road(s)/ramp(s).", #built - 1) else ""
		local joined = ""
		if target.id ~= id then
			joined = " It carries on the road it starts (or ends) on: one road now" .. (if #taken > 0
				then string.format(", taking in %d more at its other end.", #taken)
				else ".")
		elseif #taken > 0 then
			joined = string.format(" It took in %d road(s) it runs into: one road now.", #taken)
		end
		if target.links and next(target.links) then
			local half = false
			for _, link in target.links do
				half = half or (type(link) == "table" and link.half ~= nil)
			end
			joined ..= if half
				then " It carries on the lanes of half of the two-way road it starts or ends on, the way they run there"
					.. (if target.turned then " (turned round to)" else "")
					.. (if narrowed then string.format(", narrowed to %.4g studs (that half's width)", target.settings.Width) else "")
					.. ": its lines bend over to meet that road's, whose center line parts in two."
				else " Joined end to end with the road(s) it starts or ends on (they look different, so they stay apart)."
		end
		-- (intersections too close together: a stretch between them left out, see buildJoined)
		local crowded = 0
		for _, b in built do
			crowded += tonumber(b.stats.crowded) or 0
		end
		if crowded > 0 then
			joined ..= " Some intersections here are too close together to lay out cleanly, so a short piece of road "
				.. "between them was left out: move the roads so they cross one another inside the widest road there (one "
				.. "intersection), or further apart."
		end
		if (overlaps or 0) > 0 then
			joined ..= string.format(" It crosses (or ends on) %d road(s) with no intersection there, so they overlap and show "
				.. "through one another: turn Auto Intersections (Intersections tab) on for both (a Generated road needs part "
				.. "markings), or move them apart.", overlaps)
		end
		if unions > 0 then
			joined ..= string.format(" Union Parts: %d parts merged into %d unions.", unitedParts, unions)
		end
		setStatus(string.format("Built %s%d parts: %s.%s%s", if rampParams then "ramp, " elseif ring then "roundabout, " else "",
			st.total, what, others, joined))
	end

	local function currentRampParams(): any
		return { lanes = S.RampLanes, taper = S.TaperLength, laneLength = S.RampLaneLength }
	end

	-- Rebuilds the selected ramps (or the ramps the selected parts belong to) with the panel's Taper Length and Merge /
	-- Exit Lane Length, everything else as they were built: their lanes beside the highway lengthen or shorten.
	local function applyRampLengths()
		run(function()
			local models, seen = {}, {}
			for _, o in Selection:Get() do
				local m: any = if o:IsA("Model") then o else o:FindFirstAncestorWhichIsA("Model")
				while m and not m:GetAttribute(ID_ATTR) do
					m = m:FindFirstAncestorWhichIsA("Model")
				end
				if m and not seen[m] then
					seen[m] = true
					table.insert(models, m)
				end
			end
			local done = 0
			for _, m in models do
				local rec = readRoad(m)
				if rec and rec.ramp and #rec.points >= 2 then
					local params = table.clone(rec.ramp)
					params.taper, params.laneLength = S.TaperLength, S.RampLaneLength
					build(rec.points, { id = rec.id, model = m, settings = rec.settings, panel = settingsSnapshot() }, params)
					done += 1
				end
			end
			if done == 0 then
				error("Select a built ramp (or any part of one) first.", 0)
			end
			setStatus(string.format("Rebuilt %d ramp(s) with Taper Length %g and Merge / Exit Lane Length %g (per lane).", done,
				S.TaperLength, S.RampLaneLength))
		end)
	end

	local function positions(parts: { any }): { any }
		local pts: { any } = {}
		for i, p in parts do
			pts[i] = p.Position
		end
		return pts
	end

	-- storedRoadsAndContexts() = the stored roads and a context lookup for them; linePointsUp() lines the placed points up
	-- (see pointUpdates), inside a recording; updatePoints() does that as its own undo step after a setting their look
	-- depends on changed, if they need it.
	local storedRoadsAndContexts: any, linePointsUp: any, updatePoints: any
	do
		-- the width the placed points' bars show for a road: as wide as the panel would build it
		local function roadWidthNow(): number
			if S.Style == "Generated" then
				return S.Width
			end
			local ok: boolean, tpl: any = pcall(function()
				return analyzeTemplate(currentTemplate())
			end)
			return if ok and tpl and tpl.halfWidth > 0 then 2 * tpl.halfWidth else S.Width
		end

		-- a ramp's width before it's known which highway it joins: as if it joined one built with the panel's settings
		local function rampWidthGuess(): number
			local layout: any = laneLayout()
			return S.RampLanes * layout.laneW
				+ 2 * (S.Width / 2 - edgeLineAt(layout, 1) - Plan2.bikeRoom(settingsSnapshot(), nil, 1, layout))
		end

		function storedRoadsAndContexts(): (any, any)
			local recs = storedRoads()
			Connect.resolve(recs)
			return recs, contextsFor(recs)
		end

		local function changesNeeded(): { any }
			local folder: any = workspace:FindFirstChild(POINTS_FOLDER)
			if not folder then
				return {}
			end
			local changes: { any } = pointUpdates(folder, storedRoadsAndContexts, roadWidthNow(), rampWidthGuess())
			return changes
		end

		function linePointsUp()
			for _, change in changesNeeded() do
				change()
			end
		end

		function updatePoints()
			run(function()
				if #changesNeeded() > 0 then
					record("Update Road Points", linePointsUp)
				end
			end)
		end
	end

	-- Adds a numbered point part to the placed points (attrs = attributes to give it), lying across the camera's view
	-- until a road through it says otherwise. Call inside a recording; returns its number.
	local function addPoint(pos: any, attrs: any?): number
		local folder = workspace:FindFirstChild(POINTS_FOLDER)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = POINTS_FOLDER
			folder.Parent = workspace
		end
		local index = 0
		for _, c in folder:GetChildren() do
			index = math.max(index, c:GetAttribute("RoadPointIndex") or 0)
		end
		index += 1

		local p = Instance.new("Part")
		p.Name = "Point" .. index
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * 2
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(255, 140, 0)
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CastShadow = false
		local camera = workspace.CurrentCamera
		local view = if camera then camera.CFrame.LookVector else Vector3.zAxis
		local flat = Vector3.new(view.X, 0, view.Z)
		p.CFrame = if flat.Magnitude > 1e-3 then CFrame.lookAt(pos, pos + flat.Unit) else CFrame.new(pos)
		p:SetAttribute("RoadPointIndex", index)
		for name, value in attrs or {} do
			p:SetAttribute(name, value)
		end
		SavedPoints.label(p, index)

		p.Parent = folder
		return index
	end

	local mouse = plugin:GetMouse()
	-- "road" or "ramp" while clicking in the viewport places points ("roundabout": builds one where clicked)
	local placing: string? = nil
	-- what the panel's build and place buttons make: "Road", "Ramp" or "Roundabout"
	local buildKind = "Road"
	-- shows the panel's sections for the road style (and the ramp settings while building a ramp), once laid out
	local updateStyle: any
	local placeButton: any
	-- (picking the approach to an intersection that the turn-lane fields edit: mode "approach", see Intersections)
	local pickApproach: any

	local function setPlacing(mode: string?)
		placing = mode
		placeButton.Text = if mode == "roundabout"
			then "Stop Placing Roundabouts"
			elseif mode and mode ~= "approach" then "Stop Placing Points"
			elseif buildKind == "Ramp" then "Place Ramp Points (click the highway, then the ramp)"
			elseif buildKind == "Roundabout" then "Place Roundabouts (click in viewport)"
			else "Place Road Points (click in viewport)"
		if mode then
			if not plugin:IsActivated() then
				plugin:Activate(true)
			end
			mouse.Icon = "rbxasset://SystemCursors/Cross"
		else
			mouse.Icon = ""
			if plugin:IsActivated() then
				plugin:Deactivate()
			end
		end
	end

	plugin.Deactivation:Connect(function()
		if placing then
			setPlacing(nil)
		end
	end)

	-- placing points by clicking, and the Build tab: what to build, how, and the buttons for it
	do
		-- Ramp params for the placed points, with the roads its ends join as they were placed (an end beside a road
		-- joins it, any other end doesn't) when every point was placed for the ramp and one of its ends joins a road;
		-- otherwise those are left for the build to find from the points.
		local function placedRampParams(parts: { any }, recs: any, ctxOf: any): any
			local params = currentRampParams()
			local n = #parts
			local placedForRamp, joinsAny = n > 0, false
			for _, p in parts do
				placedForRamp = placedForRamp and p:GetAttribute("RoadPointRamp") == true
			end
			local function joins(p: any): string?
				if not p:GetAttribute("RoadPointJoins") then
					return nil
				end
				local snap = rampSnap(p.CFrame.Position, params.lanes, recs, ctxOf, true)
				joinsAny = joinsAny or snap ~= nil
				return if snap then snap.id else nil
			end
			if placedForRamp then
				local start, finish = joins(parts[1]), if n > 1 then joins(parts[n]) else nil
				if joinsAny then
					params.start, params.finish = start, finish
				end
			end
			return params
		end

		local RAMP_START = "Click the highway near its edge where the ramp should leave it (an exit): the point snaps beside "
			.. "the edge. For an entrance, click where the ramp starts instead. Then click along the ramp in driving order."

		-- Starts placing points for a road or a ramp ("road" / "ramp"). Points left over from a road already built from them,
		-- or (for a ramp) from a road rather than a ramp, are cleared first (Ctrl+Z brings them back).
		local function startPlacing(mode: string)
			run(function()
				local folder = workspace:FindFirstChild(POINTS_FOLDER)
				local parts = if folder then sortedParts(folder) else {}
				local rampPoints = 0
				for _, p in parts do
					if p:GetAttribute("RoadPointRamp") then
						rampPoints += 1
					end
				end
				local stale = folder ~= nil
					and #parts > 0
					and (folder:GetAttribute("RoadPointsBuilt") == true or (mode == "ramp" and rampPoints == 0))
				if stale then
					record("Clear Road Points", function()
						folder.Parent = nil
					end)
				end
				setPlacing(mode)
				local kept = if stale then 0 else #parts
				local start = if stale then "Cleared the old points (Ctrl+Z brings them back). " else ""
				if mode == "ramp" then
					setStatus(start
						.. (if kept > 0 then string.format("Carrying on with the ramp's %d points. ", kept) else "")
						.. RAMP_START)
				else
					setStatus(start
						.. (if kept > 0 then string.format("Carrying on after point %d. ", kept) else "")
						.. "Click in the viewport to place the road's points in order.")
				end
			end)
		end

		-- a stored road's centerline (see Connect.linkPath), kept until the road changes or moves
		local pathCache = setmetatable({}, { __mode = "k" })
		local function cachedPath(rec: any): any
			local model = rec.model
			if not model then
				return Connect.linkPath(rec)
			end
			local key = tostring(model:GetAttribute(DATA_ATTR)) .. tostring(model:GetPivot()) .. Connect.key(rec)
			local kept = pathCache[model]
			if kept and kept.key == key then
				return kept.pd or nil
			end
			local pd = Connect.linkPath(rec)
			pathCache[model] = { key = key, pd = pd or false }
			return pd
		end

		-- Places a road point where the viewport was clicked: onto a built road's free end when clicked on or just past it
		-- (the new road carries on from it there), onto its centerline when clicked on its side (they meet at a junction),
		-- else where clicked.
		local function placeRoadPoint(hit: any)
			local recs = storedRoads()
			-- (laid out as built: joined roads meet where resolveLinks puts them)
			Connect.resolve(recs)
			-- (a one-way road: onto half of a two-way road's end; only onto an end it can carry on, see Connect.joinable)
			local snap: any = Connect.snap(hit.Position, recs, cachedPath, S.Style == "Generated" and not S.TwoWay,
				TemplateRoad.named(settingsSnapshot()))
			local index
			record("Add Road Point", function()
				index = addPoint(
					if snap then snap.point else hit.Position,
					if snap and snap.at
						then { RoadPointLinkId = snap.id, RoadPointLinkEnd = snap.at, RoadPointLinkHalf = snap.half }
						else nil
				)
				linePointsUp()
			end)
			setStatus(PanelParts.snapNote(snap, index, recs))
		end

		-- The road model (built by this plugin) an instance belongs to, if any.
		local function roadModelOf(inst: any): any
			while inst and inst ~= workspace do
				if inst:IsA("Model") and inst:GetAttribute(ID_ATTR) then
					return inst
				end
				inst = inst.Parent
			end
			return nil
		end

		-- Places a ramp point where the viewport was clicked: beside the edge of a highway clicked on or next to (its
		-- junction there), else where clicked. Says what the ramp does so far, or what still stands in its way.
		local function placeRampPoint(hit: any)
			local recs: any, ctxOf: any = storedRoadsAndContexts()
			local folder = workspace:FindFirstChild(POINTS_FOLDER)
			local before: { any } = if folder then sortedParts(folder) else {}
			local lanes: number = S.RampLanes
			local snap: any = rampSnap(hit.Position, lanes, recs, ctxOf)
			local note = ""
			if snap and #before > 0 and before[1]:GetAttribute("RoadPointJoins") then
				-- still running beside the highway it leaves: part of the ramp, not where it joins a highway again
				local first: any = rampSnap(before[1].CFrame.Position, lanes, recs, ctxOf, true)
				if first and first.id == snap.id and first.side == snap.side then
					local gap: number = math.abs(first.s - snap.s)
					if snap.loop then
						gap = math.min(gap, snap.loop - gap)
					end
					if gap < 2 * lanes * (S.TaperLength + S.RampLaneLength) then
						snap = nil
						note = "That's still beside the highway the ramp leaves, so it's an ordinary point of the ramp. "
					end
				end
			end
			if not snap and note == "" then
				local model = roadModelOf(hit.Instance)
				local rec
				for _, r in recs do
					if model and r.model == model then
						rec = r
					end
				end
				if rec and rec.ramp then
					note = "That's a ramp, and ramps join highways, so it's an ordinary point. "
				elseif rec and not ctxOf(rec.id) then
					note = "That road can't take ramps (only Road Style: Generated with Markings As: Parts can), so it's an "
						.. "ordinary point. "
				elseif rec then
					note = "That's too far in from the highway's edge to join it, so it's an ordinary point (click its outer "
						.. "lane or just beside it to join it). "
				end
			end
			local index
			-- (on a roundabout, or by its edge: the ramp comes into it there, see Plan2.ringLeg)
			local ringEnd = not snap and #before > 0 and (Plan2.nearRing(hit.Position, recs, ctxOf)) ~= nil
			record("Add Ramp Point", function()
				index = addPoint(if snap then snap.point else hit.Position, {
					RoadPointRamp = true,
					RoadPointJoins = if snap then true else nil,
				})
				linePointsUp()
			end)
			local msg
			if snap and index == 1 then
				msg = "Point 1 is beside the highway's edge: the ramp leaves it here, its lanes opening along the highway "
					.. "before this point. Now click along the ramp in driving order, away from the highway."
			elseif snap then
				msg = string.format("Point %d is beside the highway's edge: the ramp joins it here.", index)
				setPlacing(nil)
			elseif ringEnd then
				msg = string.format("Point %d is on a roundabout: the ramp ends there, coming into it as an entry of its own "
					.. "(its last stretch straight, level with the ring).", index)
				setPlacing(nil)
			elseif index == 1 then
				msg = note .. "Point 1 isn't beside a highway, so the ramp is an entrance: click along it in driving order and "
					.. "finish on the highway, near its edge, where it joins. (For an exit, Ctrl+Z and click the highway first.)"
			else
				msg = note .. string.format("Point %d placed.", index)
			end
			-- once an end is beside a highway, say whether the ramp will build
			local parts = sortedParts(workspace:FindFirstChild(POINTS_FOLDER))
			local joined = false
			for _, p in parts do
				if p:GetAttribute("RoadPointJoins") then
					joined = true
				end
			end
			if joined and #parts >= 2 then
				local ok, what = checkRamp(positions(parts), placedRampParams(parts, recs, ctxOf), recs, ctxOf)
				msg ..= if ok
					then " Ready: " .. what .. " Press Build Ramp From Placed Points" .. (if placing then ", or keep clicking." else ".")
					else " Not ready yet: " .. what
			end
			setStatus(msg)
		end

		-- Builds a roundabout centered at center (on the ground under it) with the panel's settings, made as big as the
		-- roads that would come in to it there need (see Ring.fit), or (rebuild: lastBuild) rebuilds that one so; the
		-- status says when that's bigger than its settings alone make it.
		local function buildRing(center: any, rebuild: any?)
			local recs = storedRoads()
			Connect.resolve(recs)
			local set = Ring.settings(settingsSnapshot())
			local own = Ring.radius(set)
			local radius = Ring.fit(center, set, recs, contextsFor(recs, true))
			set.RoundaboutRadius = radius
			build(Ring.points(center, set), rebuild, nil, nil, recs, nil, set)
			if radius > own + 0.5 then
				statusLabel.Text ..= string.format(" Made bigger than its settings make it (its outer edge %d studs from the "
					.. "center, not %d) so the roads meeting it there fit.", math.round(radius), math.round(own))
			end
		end

		-- Builds a roundabout centered where the viewport was clicked (on a road: at that road's level, under its surface by
		-- its Height Offset, as its waypoints lie).
		local function placeRoundabout(hit: any)
			local center = hit.Position
			local model = roadModelOf(hit.Instance)
			if model then
				local rec = readRoad(model)
				center -= Vector3.new(0, tonumber(rec and rec.settings.HeightOffset) or S.HeightOffset, 0)
			end
			buildRing(center)
		end

		mouse.Button1Down:Connect(function()
			if not placing then
				return
			end
			local ray = mouse.UnitRay
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local folder = workspace:FindFirstChild(POINTS_FOLDER)
			params.FilterDescendantsInstances = if folder then { folder } else {}
			local hit = workspace:Raycast(ray.Origin, ray.Direction * 5000, params)
			if not hit then
				return
			end
			run(function()
				if placing == "approach" then
					setPlacing(nil)
					pickApproach(hit)
				elseif placing == "roundabout" then
					placeRoundabout(hit)
				elseif placing == "ramp" then
					placeRampPoint(hit)
				else
					placeRoadPoint(hit)
				end
			end)
		end)

		--------------------------------------------------------------------------------
		-- Layout
		--------------------------------------------------------------------------------

		local ROAD_HELP = "Select waypoint parts in order (Ctrl+Click), or one Model/Folder of numbered parts, or place points "
			.. "by clicking. Then build. Ctrl+Z undoes. To connect to a built road, start (or finish) on its end, to carry it "
			.. "on, or on its side, to branch off: the point snaps onto it. Save Road Points keeps the points of the selected "
			.. "roads (or all) as numbered parts, a folder for each road. With Keep Road Points on (off by default), every "
			.. "road you build keeps them, and selecting a road's folder (after moving, adding or deleting points) and pressing "
			.. "Build Road From Selection rebuilds that road through them, as it was built."
		local ROUNDABOUT_HELP = "Press Place Roundabouts, then click where each roundabout's center goes (on the ground, or "
			.. "on a road: it sits at that road's level), or select a part and press Build Roundabout At Selection. Its size, "
			.. "lanes and island are on the Roundabouts tab. Roads crossing it or ending on it join it as entries (Auto "
			.. "Intersections), with yield lines. Ctrl+Z undoes."
		local RAMP_HELP = table.concat({
			"A ramp joins a highway built with this plugin (Road Style: Generated, Markings As: Parts).",
			"1. Set Ramp Lanes below: 1 for a single-lane ramp, 2 or more for a multi-lane exit or entrance.",
			"2. Press Place Ramp Points.",
			"3. Exit: click the highway near its edge where the ramp leaves it (the point snaps beside the edge), then click "
				.. "along the ramp, away from the highway, in driving order.",
			"    Entrance: click along the ramp in driving order, finishing on the highway near its edge where it joins.",
			"    Between two highways: start on one and finish on the other.",
			"4. Press Build Ramp From Placed Points. Ctrl+Z undoes.",
		}, "\n")

		-- the plugin's fine tuning, after how the points become a path
		tabs.open("Advanced")
		section("Path")
		numberField("Height Offset", "HeightOffset", -100, 100)
		toggleField("Smooth Curves", "Smooth")
		numberField("Curve Tolerance (studs)", "CurveTolerance", 0.01, 10)
		toggleField("Simplify Curves & Inclines", "Simplify")
		numberField("Simplified Curve Step (degrees)", "SimplifyAngle", 1, 45)
		toggleField("Smooth Climbing Bends", "SmoothSlopes")
		numberField("Max Bend Between Pieces (degrees)", "SmoothAngle", 0.25, 30)
		numberField("Slope Step (studs)", "SlopeTolerance", 0.01, 10)
		toggleField("Closed Loop", "Closed", updatePoints)
		note(
			"Smooth Climbing Bends (Generated roads with part markings): no steps on hills and climbing bends. A road that "
				.. "turns while it climbs is twisted, so its pieces there are laid as triangles (wedges) instead of flat parts, "
				.. "and every piece meets the next at no more than the Max Bend, so crests, dips and climbing bends shade "
				.. "smoothly. Lower it for an even smoother look at more parts (steep, tight bends such as spiral ramps cost "
				.. "the most: their inner edge climbs much steeper than the outer, and the triangles are cut into strips to "
				.. "follow that); raise it for fewer. Flat roads and even grades get no extra parts. With it off, and for "
				.. "templates, custom-mesh roads and texture markings, Slope Step is the largest step allowed where flat parts "
				.. "meet. Heights between waypoints never swing past them, so a road on the ground stays on it up to a bridge."
		)
		note(
			"Simplify Curves & Inclines: far fewer parts (often a third to half), still without gaps or steps. Each piece "
				.. "takes up to the Simplified Curve Step of a bend whatever its radius, cutting the curve by up to a sixteenth "
				.. "of the road's width; crests and climbing bends may fold by up to half the step between pieces, and climbing "
				.. "bends get at most one extra strip. Heights still stay within the Curve Tolerance. A smaller step looks "
				.. "rounder (10 is close to realistic on tight curves), a larger one saves more parts."
		)
		section("Advanced Settings")
		note(
			"Fine tuning, kept with each road like its other settings (a road rebuilds with its own). The defaults "
				.. "suit nearly every road."
		)
		local ADVANCED_KEYS = {
			"LevelBends", "MarkThickness", "MarkLift", "ShoulderLift", "LevelStep", "LevelGap", "SmoothStep",
			"MaxStrips", "FlatGrade", "FoldGap", "JointHole", "Straighten", "BarrierSink", "MinJoinAngle", "CurbCap",
			"PointBarHeight", "PointBarLength",
		}
		toggleField("Level Flat Bends", "LevelBends")
		note(
			"On: where the road bends (on the flat, or climbing with Smooth Climbing Bends), its pieces are cut back to "
				.. "the inside of the bend and a wedge fills each side out to the corner, so nothing overlaps and on the "
				.. "flat the surface stays perfectly level (2 parts more per bend; a sharp "
				.. "corner past the Miter Limit takes 4 wedges instead of its cylinder). Off: the pieces overlap there "
				.. "instead, every other one a Level Step higher so they don't flicker (fewer parts; round a tight curve, "
				.. "where a piece's corner reaches past the next, a third or fourth height too)."
		)
		numberField("Level Step (overlapping pieces)", "LevelStep", 0.001, 0.5)
		numberField("Smooth Step (climbing bends)", "SmoothStep", 0.001, 1)
		numberField("Most Strips Per Climbing Bend", "MaxStrips", 1, 32, true)
		numberField("Flat Below Grade", "FlatGrade", 0, 0.2)
		numberField("Separate Levels Beyond (studs)", "LevelGap", 0.5, 100)
		note(
			"Level Step: how far apart pieces that overlap are set (sharp corners and bends with Level Flat Bends off, "
				.. "textured roads). Smooth Step: the biggest step a climbing bend may leave before its pieces are laid as "
				.. "triangles. Most Strips: how finely those triangles may be cut across the road. Flat Below Grade: "
				.. "pieces climbing less than this (rise over run) count as flat. Separate Levels Beyond: road "
				.. "surfaces further apart in height than this are separate levels (bridges, spirals, overpasses)."
		)
		numberField("Marking Thickness", "MarkThickness", 0.02, 2)
		numberField("Marking Height Above Road", "MarkLift", 0.005, 1)
		numberField("Emergency Lane Surface Lift", "ShoulderLift", 0.005, 1)
		numberField("Line Fold Gap", "FoldGap", 0.005, 1)
		note(
			"Markings are boxes this thick whose tops sit this far above the road (the rest reaches into it). An "
				.. "emergency lane's own surface sits its lift above the road. Line Fold Gap: a line crossing the fold "
				.. "of a piece laid as triangles, or a dash across a crest or dip, bends with the road where it would "
				.. "sit further off than this."
		)
		numberField("Barrier Joint Hole", "JointHole", 0, 0.2)
		numberField("Barrier Line Straightening", "Straighten", 0, 1)
		numberField("Barrier Depth Into Road", "BarrierSink", 0.01, 10)
		note(
			"Barrier Joint Hole: on slopes, barrier boxes can only meet exactly at one height; this is the widest slit "
				.. "allowed at a joint before they meet higher or lower instead. Barrier Line Straightening: a barrier "
				.. "(or sidewalk) skips bends in its line smaller than this, for fewer parts. Barrier Depth Into Road: how "
				.. "far concrete barriers and guardrail posts reach down into the road under them (more where it steps), "
				.. "never further than a hair above its bottom, so they never show underneath it."
		)
		numberField("Min Intersection Angle (degrees)", "MinJoinAngle", 5, 85)
		numberField("Max Curb Return (corner radii)", "CurbCap", 0.5, 10)
		numberField("Placed Point Bar Height", "PointBarHeight", 0.05, 5, false, updatePoints)
		numberField("Placed Point Bar Depth", "PointBarLength", 0.2, 20, false, updatePoints)
		note(
			"Roads crossing at a shallower angle than Min Intersection Angle make no intersection. A curb return at a "
				.. "sharp corner reaches at most Max Curb Return corner radii along each edge."
		)
		button("Reset Advanced Settings", function()
			for _, key in ADVANCED_KEYS do
				S[key] = DEFAULTS[key]
				if refreshField[key] then
					refreshField[key]()
				end
			end
			save()
			updatePoints()
			setStatus("Advanced settings back to their defaults.")
		end)

		tabs.open("Build")
		local kindButton = control(row("Build"), "TextButton")
		local help = newLabel("", false, C.DimmedText)
		help.Size = UDim2.new(1, 0, 0, 0)
		help.AutomaticSize = Enum.AutomaticSize.Y
		add(help)

		-- a ramp's lanes, right under its steps while building one (the same settings as on the Ramps tab)
		local rampFields = section("Ramp Lanes")
		numberField("Ramp Lanes", "RampLanes", 1, 6, true, updatePoints)
		numberField("Taper Length (per lane)", "TaperLength", 5, 2000)
		numberField("Merge / Exit Lane Length (per lane)", "RampLaneLength", 0, 5000)
		button("Apply Lengths To Selected Ramps", applyRampLengths)
		note(
			"The lanes the ramp adds beside the highway. They open one at a time (an entrance's merge, outermost first): "
				.. "each widens over the Taper Length, then runs alongside for the Merge / Exit Lane Length. An exit needs "
				.. "(Taper + Lane Length) x Ramp Lanes of highway before its first point; an entrance as much after its last. "
				.. "To lengthen or shorten a built ramp's lanes, set these, select the ramp and press Apply."
		)
		container = tabs.at

		local function selectedPoints(): { any }
			local sel: { any } = Selection:Get()
			local parts: { any } = {}
			if #sel == 1 and not sel[1]:IsA("BasePart") then
				parts = sortedParts(sel[1])
			else
				for _, o in sel do
					if o:IsA("BasePart") then
						table.insert(parts, o)
					end
				end
			end
			if #parts < 2 then
				error("Select at least 2 parts, or a Model/Folder containing them.", 0)
			end
			return positions(parts)
		end

		local function placedPoints(): (any, any)
			local folder: any = workspace:FindFirstChild(POINTS_FOLDER)
			local pts: { any } = if folder then positions(sortedParts(folder)) else {}
			if #pts < 2 then
				error("Place at least 2 points first.", 0)
			end
			if placing then
				setPlacing(nil)
			end
			return pts, folder
		end

		local function kindParams(): any
			return if buildKind == "Ramp" then currentRampParams() else nil
		end

		local selectionButton = button("", function()
			run(function()
				-- (Keep Road Points: a road's saved points, see SavedPoints, build that road again through them, with its own
				-- settings, back again if it's been deleted since, whatever is being built; else any points build a new road)
				local chosen: { any } = Selection:Get()
				local saved = if S.KeepRoadPoints and #chosen == 1 then SavedPoints.folderOf(chosen[1]) else nil
				if saved then
					local info = SavedPoints.read(saved)
					if #info.points < 2 then
						error(string.format("%s has %d point(s): a road needs at least 2.", saved.Name, #info.points), 0)
					end
					local recs = storedRoads()
					Connect.resolve(recs)
					local rec = recs[info.id]
					local ramp = (rec and rec.ramp) or info.ramp
					build(info.points, {
						id = info.id, model = rec and rec.model, settings = (rec and rec.settings) or info.settings,
						panel = settingsSnapshot(), turns = if rec then nil else info.turns,
					}, if ramp then table.clone(ramp) else nil, nil, recs)
					statusLabel.Text ..= string.format(" (%s through the %d points saved in %s.)",
						if rec then "Rebuilt" else "Built again", #info.points, saved.Name)
					return
				end
				if buildKind == "Roundabout" then
					-- (centered on the selected part, on the ground under it, or a model's pivot)
					local sel: any = Selection:Get()[1]
					if not sel or not (sel:IsA("BasePart") or sel:IsA("Model")) then
						error("Select a part (or model) where the roundabout's center goes.", 0)
					end
					local center = if sel:IsA("BasePart")
						then sel.Position - Vector3.new(0, sel.Size.Y / 2, 0)
						else sel:GetPivot().Position
					buildRing(center)
					return
				end
				build(selectedPoints(), nil, kindParams())
			end)
		end)

		placeButton = button("", function()
			if placing then
				setPlacing(nil)
			elseif buildKind == "Roundabout" then
				setPlacing("roundabout")
				setStatus("Click in the viewport where each roundabout's center goes. Press Stop Placing Roundabouts when done.")
			else
				startPlacing(if buildKind == "Ramp" then "ramp" else "road")
			end
		end)

		local placedButton = button("", function()
			run(function()
				local pts, folder = placedPoints()
				local params, recs, ends = nil, nil, nil
				if buildKind == "Ramp" then
					local ctxOf
					recs, ctxOf = storedRoadsAndContexts()
					params = placedRampParams(sortedParts(folder), recs, ctxOf)
				else
					-- points snapped onto built roads' ends (the first and last carry the road on from / into them) while
					-- still on them; they sit on those ends, so as waypoints they are the Height Offset under them
					local parts = sortedParts(folder)
					for k, p in parts do
						local linkId, linkEnd = p:GetAttribute("RoadPointLinkId"), p:GetAttribute("RoadPointLinkEnd")
						if linkId then
							if not recs then
								recs = storedRoads()
								Connect.resolve(recs)
							end
							local half = p:GetAttribute("RoadPointLinkHalf")
							if Connect.endAt(recs, linkId, linkEnd, p.Position, half, TemplateRoad.named(settingsSnapshot())) then
								pts[k] -= Vector3.new(0, S.HeightOffset, 0)
								if k == 1 or k == #parts then
									ends = ends or {}
									ends[if k == 1 then "start" else "finish"] = { id = linkId, at = linkEnd, half = half }
								end
							end
						end
					end
				end
				-- these points have made their road: placing again starts afresh
				build(pts, nil, params, function()
					folder:SetAttribute("RoadPointsBuilt", true)
				end, recs, ends)
			end)
		end)

		button("Clear Placed Points", function()
			run(function()
				local folder = workspace:FindFirstChild(POINTS_FOLDER)
				if folder then
					record("Clear Road Points", function()
						folder.Parent = nil
					end)
					setStatus("Cleared placed points.")
				end
			end)
		end)

		-- every selected road's waypoints (any part of a road selects it), or every road's, saved as numbered points
		button("Save Road Points (selected roads, or all)", function()
			run(function()
				local models, seen = {}, {}
				for _, o in Selection:Get() do
					local m = roadModelOf(o)
					if m and not seen[m] then
						seen[m] = true
						table.insert(models, m)
					end
				end
				local which = "the selected roads"
				if #models == 0 then
					which = "every road"
					for _, rec in storedRoads() do
						table.insert(models, rec.model)
					end
				end
				if #models == 0 then
					error("No roads built with this plugin to save the points of.", 0)
				end
				local saved, skipped, count = {}, 0, 0
				record("Save Road Points", function()
					local parent = workspace:FindFirstChild(SavedPoints.FOLDER)
					if not parent then
						parent = Instance.new("Folder")
						parent.Name = SavedPoints.FOLDER
						parent.Parent = workspace
					end
					saved, skipped = SavedPoints.save(models, parent)
				end)
				for _, f in saved do
					count += #f:GetChildren()
				end
				setStatus(string.format("Saved the points of %s (%d road(s), %d points) in Workspace > %s, a folder for each, "
					.. "numbered in order%s. %s", which, #saved, count, SavedPoints.FOLDER,
					if skipped > 0 then string.format(" (%d roundabout(s) left out)", skipped) else "",
					if S.KeepRoadPoints
						then "To build a road through them again (moved, added to or taken from: name a new one 3.5 to go "
							.. "between 3 and 4), select its folder and press Build Road From Selection."
						else "With Keep Road Points on, selecting a road's folder and pressing Build Road From Selection "
							.. "rebuilds that road through them; off, they build a new road like any selected points."))
			end)
		end)
		toggleField("Keep Road Points", "KeepRoadPoints")
		toggleField("Union Parts", "UnionParts")
		note(
			"Union Parts (off by default): after each build, a road's plain parts of one look (material, transparency, "
				.. "collision) are merged into unions, about 40 parts to a union, each keeping its colors: far fewer "
				.. "instances, at a slower build. Unions can't be edited part by part (rebuild the road instead), and MeshParts "
				.. "or parts carrying a decal or texture stay as they are, as does any batch whose union fails."
		)

		choiceField("Show Placed Points As", "PointMarker", POINT_MARKERS, updatePoints)

		button("Rebuild Last Road (current settings)", function()
			run(function()
				if not lastBuild then
					error("Nothing has been built this session.", 0)
				end
				-- from the road's stored waypoints when it is still there, so a moved road is rebuilt where it now is
				local stored = lastBuild.model and lastBuild.model.Parent and readRoad(lastBuild.model)
				local points = if stored and #stored.points >= 2 then stored.points else lastBuild.points
				if lastBuild.roundabout then
					-- (round its center, where it now is, as the panel has it)
					local center = Ring.shape({ points = points }).center
					buildRing(center, lastBuild)
				elseif lastBuild.ramp then
					local params = currentRampParams()
					params.start, params.finish = lastBuild.ramp.start, lastBuild.ramp.finish
					build(points, lastBuild, params)
				else
					build(points, lastBuild)
				end
			end)
		end)

		-- the settings a road was built with onto the panel (any part of it selected), to build roads like it
		button("Use Selected Road's Settings", function()
			run(function()
				local model = roadModelOf(Selection:Get()[1])
				local rec = model and readRoad(model)
				if not rec then
					error("Select a road built with this plugin (any part of it) first.", 0)
				elseif rec.roundabout then
					error("That's a roundabout: its own settings are on the Roundabouts tab. Select a road or a ramp instead.", 0)
				end
				for k, default in DEFAULTS do
					local v = rec.settings[k]
					if v == nil or type(v) ~= type(default) then
						v = default
					end
					S[k] = if type(v) == "table" then table.clone(v) else v
				end
				if rec.ramp then
					S.RampLanes = tonumber(rec.ramp.lanes) or S.RampLanes
					S.TaperLength = tonumber(rec.ramp.taper) or S.TaperLength
					S.RampLaneLength = tonumber(rec.ramp.laneLength) or S.RampLaneLength
				end
				for k in DEFAULTS do
					if refreshField[k] then
						refreshField[k]()
					end
				end
				save()
				updateStyle()
				updatePoints()
				if tabs.ringSummary then
					tabs.ringSummary()
				end
				setStatus("The panel has the settings that " .. (if rec.ramp then "ramp" else "road") .. " was built with now: the "
					.. "next road you build (or Rebuild Last Road) uses them.")
			end)
		end)

		-- (see PanelParts.exampleRoads)
		button("Insert Example Roads (labelled)", function()
			run(function()
				setStatus(PanelParts.exampleRoads({ build = build, contextsFor = contextsFor }))
			end)
		end)

		-- (the tutorial: see the end of buildPanel)
		button("Start Tutorial", function()
			tabs.tutorial.offer(true)
		end)

		local function refreshKind()
			local ramp, ring = buildKind == "Ramp", buildKind == "Roundabout"
			kindButton.Text = if ramp then "< Highway Ramp >" elseif ring then "< Roundabout >" else "< Road >"
			help.Text = if ramp then RAMP_HELP elseif ring then ROUNDABOUT_HELP else ROAD_HELP
			selectionButton.Text = if ramp then "Build Ramp From Selection"
				elseif ring then "Build Roundabout At Selection"
				else "Build Road From Selection"
			placedButton.Text = if ramp then "Build Ramp From Placed Points" else "Build Road From Placed Points"
			placedButton.Visible = not ring
			rampFields.Visible = ramp
			setPlacing(nil)
		end
		local KINDS = { "Road", "Ramp", "Roundabout" }
		local function switchKind(step: number)
			buildKind = KINDS[((table.find(KINDS, buildKind) or 1) - 1 + step) % #KINDS + 1]
			refreshKind()
			setStatus(if buildKind == "Ramp"
				then "Building a highway ramp: follow the steps above."
				elseif buildKind == "Roundabout" then "Building a roundabout: follow the steps above (its settings: Roundabouts tab)."
				else "Building a road.")
		end
		kindButton.MouseButton1Click:Connect(function()
			switchKind(1)
		end)
		kindButton.MouseButton2Click:Connect(function()
			switchKind(-1)
		end)
		refreshKind()
	end
	statusLabel.Parent = tabs.footer

	local function describeTemplate()
		setStatus(analyzeTemplate(currentTemplate()).info)
	end

	-- afterRun (optional): called once the button's work is done (outside run, so it may run work of its own)
	local function templateButton(kind, label, accepts, onSet, afterRun)
		local b
		local function refresh()
			local t = getTemplate(kind)
			b.Text = if t then "Clear " .. label .. " (" .. t.Name .. ")" else "Use Selected As " .. label
		end
		b = button("", function()
			run(function()
				if getTemplate(kind) then
					setTemplate(kind, nil)
					setStatus(label .. " cleared.")
				else
					local sel = Selection:Get()[1]
					if not (sel and accepts(sel)) then
						local want = if kind == "Model"
							then "Model"
							elseif kind == "Barrier" then "part, MeshPart, union or Model"
							else "MeshPart (or any part)"
						error("Select a " .. want .. " first.", 0)
					end
					setTemplate(kind, sel)
					setStatus(label .. " set to " .. sel:GetFullName() .. ".")
					onSet()
				end
				refresh()
			end)
			if afterRun then
				afterRun()
			end
		end)
		refresh()
	end

	local function isPart(inst)
		return inst:IsA("BasePart")
	end

	tabs.open("Road")
	choiceField("Road Style", "Style", STYLES, function()
		updateStyle()
		updatePoints()
	end)
	note(
		"Generated: built from parts, with the settings on these tabs. Model Template: a template model swept along "
			.. "the path (the tabs only generated roads use are hidden then). Insert Example Road Template puts a working "
			.. "one (a street, a divided road or a highway, as picked) in the Workspace, its parts labelled with what each "
			.. "does, to look at or copy."
	)
	do
		-- (which example to insert, cycled like a choice: left click on, right click back)
		local kinds, pick = { "Street", "Divided Road", "Highway" }, 1
		local choice = control(row("Example Template"), "TextButton")
		local function show()
			choice.Text = "< " .. kinds[pick] .. " >"
		end
		show()
		choice.MouseButton1Click:Connect(function()
			pick = pick % #kinds + 1
			show()
		end)
		choice.MouseButton2Click:Connect(function()
			pick = (pick - 2) % #kinds + 1
			show()
		end)
		button("Insert Example Road Template", function()
			run(function()
				setStatus(PanelParts.insert("Road", kinds[pick]))
			end)
		end)
	end
	local templateSection = section("Model Template")
	choiceField("Template", "Template", TEMPLATE_CHOICES, function()
		run(describeTemplate)
		updatePoints()
	end)
	templateButton("Model", "Custom Template", function(inst)
		return inst:IsA("Model")
	end, function()
		S.Template, S.Style = "Custom", "Model Template"
		save()
		refreshField.Template()
		refreshField.Style()
		updateStyle()
		describeTemplate()
	end, updatePoints)
	choiceField("Custom Length Axis", "TemplateAxis", AXES, function()
		run(describeTemplate)
		updatePoints()
	end)
	button("Insert Template Copy Into Workspace", function()
		run(function()
			local copy = currentTemplate():Clone()
			if not copy then
				error("The template has Archivable turned off.", 0)
			end
			copy:RemoveTag(TEMPLATE_TAGS.Model)
			record("Insert Road Template", function()
				local folder = workspace:FindFirstChild(TEMPLATES_FOLDER)
				if not folder then
					folder = Instance.new("Folder")
					folder.Name = TEMPLATES_FOLDER
					folder.Parent = workspace
				end
				copy:PivotTo(CFrame.new(workspace.CurrentCamera.Focus.Position))
				copy.Parent = folder
			end)
			Selection:Set({ copy })
			setStatus("Inserted '" .. copy.Name .. "'. Edit it, then press 'Use Selected As Custom Template'.")
		end)
	end)
	note(
		"The path runs through the template's pivot along its -Z axis (or X). Parts spanning the full length "
			.. "stretch once per bend (tiled if they carry a Decal or textured mesh); shorter parts and nested Models "
			.. "repeat. Optional attributes: RoadMode = Stretch / Tile / Repeat / Ignore, RoadSpacing = studs between "
			.. "repeats. Identical touching blocks are merged automatically."
	)

	local generatedSections = {}

	table.insert(generatedSections, section("Road"))
	numberField("Width", "Width", 1, 2048, nil, updatePoints)
	numberField("Thickness", "Thickness", 0.05, 100)
	materialField("Material", "RoadMaterial", MATERIALS)
	colorField("Color (R, G, B)", "RoadColor")
	numberField("Miter Limit (degrees)", "MiterLimit", 0, 80)
	toggleField("Fill Sharp Corners", "CornerFill")
	toggleField("Cast Shadows (bridges)", "RoadShadows")
	numberField("Lane Merge Taper (along per stud wider)", "MergeTaper", 0, 100)
	note(
		"Click a Material to drop its list down: the built-in materials, then your custom materials (MaterialVariants "
			.. "made in the Material Manager, kept in MaterialService). Point at one to see it in the Material Preview "
			.. "window, on a sample in the matching Color; click it to pick it. Click a Color's swatch (beside its R, G, B) "
			.. "for the Color Picker: drag in its square and along its hue bar, or type an HTML (hex) color or R, G and B; "
			.. "Revert goes back to the color it opened with."
	)
	note(
		"Lane merges: where a road is joined end to end to a wider one (say 2 lanes each way into 1), the narrower road "
			.. "widens at the joint to meet it. Its edges, edge lines, sidewalks, barriers, emergency lanes and platform run "
			.. "out at a slant over Lane Merge Taper studs along per stud of width (raise it for a longer, gentler merge), "
			.. "following the road round its bends up to half its length, its lane lines run on into the wider road's, and "
			.. "the lanes it lacks end at the joint. That costs about two parts for the road plus one per line and strip at "
			.. "each such joint (round a bend, a few more: each piece it widens along takes a box and a wedge or two each "
			.. "side). 0 leaves a step instead."
	)

	tabs.open("Markings")
	table.insert(generatedSections, section("Markings"))
	choiceField("Markings As", "MarkingStyle", MARKING_STYLES)
	toggleField("Two-Way", "TwoWay")
	numberField("Lanes Per Direction", "LanesPerDirection", 1, 8, true)
	choiceField("Center Line", "CenterLine", CENTER_STYLES)
	colorField("Center Color", "CenterColor")
	choiceField("Lane Lines", "LaneLines", LANE_STYLES)
	toggleField("Edge Lines", "EdgeLines")
	choiceField("Left Edge Line (one-way)", "OneWayLeftEdge", { "Center Color", "Line Color" })
	numberField("Edge Line Inset", "EdgeInset", 0, 1024)
	numberField("Line Width", "LineWidth", 0.05, 10)
	numberField("Dash Length", "DashLength", 0.5, 500)
	numberField("Gap Length", "GapLength", 0.5, 500)
	colorField("Line Color", "MarkingColor")
	materialField("Line Material", "MarkingMaterial", MARK_MATERIALS)
	textField("Marking Texture ID (optional)", "MarkingTextureId", "auto")
	button("Create Marking Texture (uploads image)", function()
		run(function()
			setStatus("Uploading marking texture...")
			local uri, symbolsUri = uploadMarkingTexture()
			setStatus("Uploaded " .. uri .. (if symbolsUri then " (and the bike symbols, " .. symbolsUri .. ")" else "")
				.. " for these settings. New images can take a minute to appear while Roblox reviews them.")
		end)
	end)
	note(
		"One-way roads (Two-Way off): every lane runs the way the road was placed, the left edge line in Left Edge Line's "
			.. "color (the Center Color: yellow, as on a divided road). To split a two-way road into two one-way roads, "
			.. "build each one from its end: a first (or last) point placed on one half of that end snaps onto it, and the "
			.. "road carries that half's lanes on (or into them), running the way they do (turned round if placed the "
			.. "other way), no wider there than that half and with no sidewalk on the side toward the other half. Its lines "
			.. "bend over to meet the two-way road's, whose center line parts in two for their left edge lines. Build the "
			.. "two-way road first."
	)
	note(
		"Texture markings add no parts: each road piece gets one Texture. The image is generated from these settings "
			.. "and uploaded to your Roblox account once per combination (reused after that). Your own image also works: "
			.. "one tile = full road width x one Dash + Gap length, centered and symmetric. With Bike Lanes In Texture (Bike "
			.. "Lanes tab), bike lanes are painted in too, their symbols in a second image made with it."
	)
	toggleField("Markings Can Collide", "MarkingsCollide")
	note(
		"Off (the default): marking parts (lines, crosswalks, stop and yield lines, arrows, bike lane paint and symbols, an "
			.. "emergency lane's own surface) don't collide and raycasts pass through them, so nothing bumps over them: "
			.. "characters and vehicles ride on the road under them. On: they collide like the road (and raycasts hit them). "
			.. "The stock template roads' markings follow it too."
	)

	tabs.open("Median")
	table.insert(generatedSections, section("Median"))
	choiceField("Median Type (two-way)", "MedianType", { "None", "Painted", "Raised", "Grass", "Turn Lane" }, function()
		-- (switching between a raised median and a grass one swaps their stock look, never one you picked)
		local looks = { Raised = { "Concrete", { 170, 170, 165 } }, Grass = { "Grass", { 86, 125, 70 } } }
		local mine = looks[S.MedianType]
		for _, look in looks do
			if mine and S.MedianMaterial == look[1] and table.concat(S.MedianColor, ",") == table.concat(look[2], ",") then
				S.MedianMaterial, S.MedianColor = mine[1], table.clone(mine[2])
				save()
				refreshField.MedianMaterial()
				refreshField.MedianColor()
				break
			end
		end
	end)
	numberField("Median Width (between its lines)", "MedianWidth", 0, 1000)
	materialField("Median Material (raised, grass)", "MedianMaterial", { "Concrete", "Grass", "Pavement", "Brick", "Slate",
		"Cobblestone", "Ground", "Sand", "Rock", "LeafyGrass", "SmoothPlastic", "Plastic" })
	colorField("Median Color", "MedianColor")
	note(
		"What separates the two directions of a two-way road, Median Width apart between the middles of its lines (the "
			.. "lanes share what's left): None, just the Center Line; Painted, two solid lines (Center Color); Raised, a "
			.. "curbed island between them, Curb Height tall, in the Median Material (curbs of Curb Width along it in the "
			.. "Curb Material); Grass, the same in grass; Turn Lane, a lane both ways turn left from, a solid line and a "
			.. "dashed one each side (about a lane wide, 10 studs or so). A Median Barrier (Barriers) stands in the "
			.. "middle of any but a turn lane, on the island of a raised one. Medians open across intersections, and "
			.. "where a road with one carries on into one without, its lines bend over to meet. An island costs one part "
			.. "per bend (three with curbs)."
	)

	tabs.open("Barriers")
	table.insert(generatedSections, section("Barriers"))
	toggleField("Median Barrier (two-way)", "MedianBarrier")
	toggleField("Left Edge Barrier", "LeftBarrier")
	toggleField("Right Edge Barrier", "RightBarrier")
	local STOCK_LOOKS = {
		Concrete = { "Concrete", { 190, 190, 185 } },
		Guardrail = { "Metal", { 150, 152, 158 } },
	}
	choiceField("Barrier Type", "BarrierType", BARRIER_TYPES, function()
		-- switching between the stock barriers swaps their stock look, but never a look you picked yourself
		for _, look in STOCK_LOOKS do
			local mine = STOCK_LOOKS[S.BarrierType]
			if mine and S.BarrierMaterial == look[1] and table.concat(S.BarrierColor, ",") == table.concat(look[2], ",") then
				S.BarrierMaterial, S.BarrierColor = mine[1], table.clone(mine[2])
				save()
				refreshField.BarrierMaterial()
				refreshField.BarrierColor()
				break
			end
		end
	end)
	numberField("Barrier Height", "BarrierHeight", 0.2, 100)
	numberField("Barrier Width (concrete)", "BarrierWidth", 0.1, 50)
	materialField("Barrier Material", "BarrierMaterial", BARRIER_MATERIALS)
	colorField("Barrier Color", "BarrierColor")
	numberField("Guardrail Post Spacing (0 = none)", "PostSpacing", 0, 500)
	templateButton("Barrier", "Custom Barrier", function(inst)
		return inst:IsA("BasePart") or inst:IsA("Model")
	end, function()
		S.BarrierType = "Custom"
		save()
		refreshField.BarrierType()
	end)
	button("Insert Example Barrier", function()
		run(function()
			setStatus(PanelParts.insert("Barrier"))
		end)
	end)
	choiceField("Custom Barrier Fit", "BarrierFit", BARRIER_FITS)
	note(
		"Barriers are stretched along each straight run of the road: one part per bend (guardrail posts add one each). "
			.. "Edge barriers stand at the road edge, and the shoulder widens to keep them off the edge lines. A median "
			.. "barrier sits between two solid lines (Center Color) at least Median Width apart (see Median). Custom: "
			.. "select any part, "
			.. "MeshPart, union or Model and press 'Use Selected As Custom Barrier'. It stands on its lowest point and runs "
			.. "along its longer side; parts spanning its whole length stretch along the road (or repeat at their own "
			.. "length with Fit: Tile, or when textured), shorter parts and nested Models repeat every model length "
			.. "(RoadSpacing attribute to change; RoadMode works as on a road template). Turn the model around to face it "
			.. "the other way. Insert Example Barrier puts a working one in the Workspace, its parts labelled with what "
			.. "each does, to look at or copy."
	)

	tabs.open("Sidewalks")
	table.insert(generatedSections, section("Sidewalks"))
	toggleField("Left Sidewalk", "LeftSidewalk")
	toggleField("Right Sidewalk", "RightSidewalk")
	numberField("Sidewalk Width", "SidewalkWidth", 0.5, 200)
	numberField("Curb Height", "CurbHeight", 0, 20)
	materialField("Sidewalk Material", "SidewalkMaterial", MATERIALS)
	colorField("Sidewalk Color", "SidewalkColor")
	numberField("Curb Width (0 = none)", "CurbWidth", 0, 20)
	materialField("Curb Material", "CurbMaterial", MATERIALS)
	colorField("Curb Color", "CurbColor")
	note(
		"A sidewalk runs outside the road's Width on each side that has one, its top Curb Height above the road: one "
			.. "part per straight run of road (two with a Curb Width: a curb strip of its own along the road). An edge "
			.. "barrier on that side stands on the sidewalk's outer edge instead of inside the road. Sidewalks open "
			.. "where a ramp leaves the road, and at an intersection they follow its rounded corners round onto the "
			.. "other road (see Intersections)."
	)
	PanelParts.sidewalkFields({
		choiceField = choiceField, numberField = numberField, toggleField = toggleField, colorField = colorField, note = note,
	})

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
			.. "Segments pieces) with the sidewalks following them (and an edge barrier, where both roads have one there). "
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
			.. "it: the status says so."
	)
	table.insert(generatedSections, section("Stop Lines & Crosswalks"))
	choiceField("Stop Lines", "StopLines", STOP_LINE_MODES)
	numberField("Stop Line Width", "StopLineWidth", 0.2, 20)
	numberField("Stop Line Gap", "StopLineGap", 0, 50)
	choiceField("Crosswalks", "Crosswalks", CROSSWALK_MODES)
	choiceField("Crosswalk Style", "CrosswalkStyle", CROSSWALK_STYLES)
	numberField("Crosswalk Width", "CrosswalkWidth", 1, 100)
	numberField("Crosswalk Stripe Width", "StripeWidth", 0.2, 20)
	numberField("Crosswalk Stripe Gap", "StripeGap", 0.2, 20)
	note(
		"Stop lines: on every approach, the minor road's only, or none. Crosswalks: Zebra stripes or two Lines, Where "
			.. "Sidewalks are on either road (or a template road's verge), Always or Never. Generated roads only. Both lie "
			.. "square across the road, each crosswalk curb to curb just past both corners' curb returns (sidewalk to "
			.. "sidewalk, even where turn lanes or a slanting road move a corner out; into a roundabout, Crosswalk Setback "
			.. "back from the ring)."
	)
	choiceField("Guide Lines", "GuideLines", { "None", "Turns", "Turns And Straight" })
	note(
		"Dashed lines through an intersection showing each lane its way across. Turns: from turn lanes (Turn Lanes, below: "
			.. "one or more, added or existing), from the lines between them and between them and a lane beside them, "
			.. "curving into the lanes they turn into, both for a road stopping there and the road running through. Turns "
			.. "And Straight: the lines between lanes going straight on are carried across too. None by default. Each "
			.. "road's own setting marks the ways in along it."
	)

	-- Turn lanes, one approach at a time: the way into an intersection along one road, picked by clicking that road just
	-- before it (stored with the road: rec.turns[junction key .. "+" / "-"], see roadJoins).
	table.insert(generatedSections, section("Turn Lanes"))
	do
		local picked: any = nil
		function pickApproach(hit: any)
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
			if type(turn) == "table" then
				S.TurnLeft, S.TurnRight = tonumber(turn.left) or 0, tonumber(turn.right) or 0
				S.TurnArrows, S.TurnLength = turn.arrows == true, tonumber(turn.length) or DEFAULTS.TurnLength
				S.TurnStyle = if turn.style == "Added Lanes" then "Added Lanes" else "Existing Lanes"
				S.TurnBikeDesign = if table.find(Plan2.BIKE_DESIGNS, turn.bike) then turn.bike else "Conventional"
				S.TurnSlip = turn.slip == true
				S.TurnSlipRadius = math.max(tonumber(turn.slipRadius) or 0, 0)
				for _, k in { "TurnLeft", "TurnRight", "TurnArrows", "TurnLength", "TurnStyle", "TurnBikeDesign", "TurnSlip", "TurnSlipRadius" } do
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
		button("Pick Approach (then click a road before an intersection)", function()
			setPlacing("approach")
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
		choiceField("Slip Lane Island", "SlipIsland", { "Raised Curb", "Painted" })
		button("Apply Turn Lanes To Picked Approach", function()
			run(function()
				if not (picked and picked.model and picked.model.Parent) then
					error("Pick an approach first (Pick Approach, then click a road before an intersection).", 0)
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
				if S.TurnLeft + S.TurnRight > 0 or design then
					turns[picked.key] = {
						left = S.TurnLeft, right = S.TurnRight, arrows = S.TurnArrows, length = S.TurnLength, style = S.TurnStyle,
						bike = if S.TurnBikeDesign ~= "Conventional" then S.TurnBikeDesign else nil,
						slip = if S.TurnSlip then true else nil,
						slipRadius = if S.TurnSlip and S.TurnSlipRadius > 0 then S.TurnSlipRadius else nil,
					}
				else
					turns[picked.key] = nil
				end
				build(rec.points, { id = rec.id, model = picked.model, settings = rec.settings, panel = settingsSnapshot(), turns = turns })
				picked.model = lastBuild and lastBuild.model or picked.model
				local msg = if S.TurnLeft + S.TurnRight > 0
					then string.format("Turn lanes set: %d left, %d right (%s) over %g studs before the stop line.", S.TurnLeft,
						S.TurnRight, string.lower(S.TurnStyle), S.TurnLength)
					elseif design then "No turn lanes on that approach."
					else "Turn lanes removed from that approach."
				if design then
					msg ..= string.format(" Bike lane: %s%s.", S.TurnBikeDesign,
						if S.TurnSlip then "; a slip lane at its right corner" else "")
				end
				if S.TurnLeft + S.TurnRight > 0 and S.TurnStyle == "Added Lanes" then
					-- (how the added lanes came out: see junctionApproaches, and PanelParts.bayNote)
					local recs = storedRoads()
					Connect.resolve(recs)
					local ctxOf: any = contextsFor(recs, true)
					local found, through = nil, nil
					local joins: any = if recs[picked.id] then roadJoins(picked.id, recs, ctxOf, {}) else { cuts = {}, mouths = {} }
					for _, ap in joins.cuts do
						local k = ap.j.keys and ap.j.keys[ap.minor.rec.id]
						if k and k .. (if ap.dirIn > 0 then "+" else "-") == picked.key then
							found = ap
						end
					end
					-- (on the road running through the intersection: see majorBays)
					for _, ap in joins.mouths do
						local k = ap.j.keys and ap.j.keys[ap.major.rec.id]
						for _, dir in { 1, -1 } do
							if k and k .. (if dir > 0 then "+" else "-") == picked.key then
								through = { bay = ap.j.majorBay and ap.j.majorBay[dir], note = ap.j.majorNote and ap.j.majorNote[dir] or {} }
							end
						end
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
						msg ..= if note and note.run < note.least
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
				.. "stay with their intersection when either road is rebuilt, moved, carried on or taken into another."
		)
		note(
			"Each approach also has a Bike Lane Design (see the Bike Lanes tab: Separated, Pocket, Mixing Zone or "
				.. "Protected Corner; Pocket and Mixing Zone add a right turn lane if it has none) and a Slip Lane: the corner on "
				.. "its right rounded wide, a lane's width round a triangular island (Slip Lane Island: a raised curb, or "
				.. "Painted as an outline) with a crosswalk across it and a yield line where it meets the other road, so "
				.. "traffic turning right there skips the intersection. Slip Lane Radius: its curb return's radius (0: "
				.. "automatic, twice the Corner Radius and at least 4.5 lanes wide); larger makes the island bigger. Right "
				.. "turn lanes go on round the island as the slip lane, added ones or the road's own (Existing Lanes; past a "
				.. "bike lane by the curb they're added instead, the bike lane between them and the lanes going on), the stop "
				.. "line then crossing only the lanes going on. Set them, then Apply (0 and 0 turn lanes keeps them on their "
				.. "own)."
		)
	end

	tabs.open("Emergency")
	table.insert(generatedSections, section("Emergency Lanes"))
	toggleField("Left Emergency Lane", "LeftShoulder")
	toggleField("Right Emergency Lane", "RightShoulder")
	numberField("Emergency Lane Width", "ShoulderWidth", 0.5, 1000)
	choiceField("Emergency Lane Surface", "ShoulderLook", SHOULDER_LOOKS)
	materialField("Emergency Lane Material", "ShoulderMaterial", MATERIALS)
	colorField("Emergency Lane Color", "ShoulderColor")
	textField("Emergency Lane Texture ID (optional)", "ShoulderTextureId", "rbxassetid://...")
	numberField("Texture Tile Size (studs)", "ShoulderTileSize", 0.1, 1000)
	note(
		"An emergency lane (hard shoulder) is an empty lane between the edge line and the road edge. Its width is "
			.. "added to the edge line's inset on that side, so the traffic lanes keep clear of it. Same As Road leaves it "
			.. "plain road surface: no extra parts. Custom lays its own surface over it (one thin part per straight run) "
			.. "in the material and color here, and an optional Texture ID (hatching, rumble strips, ...) repeats every "
			.. "Tile Size studs. An edge barrier stands on its outer edge. A ramp gets the emergency lanes of the side it "
			.. "joins, and beside the ramp the road's emergency lane gives way to the ramp's lanes."
	)

	tabs.open("Bike Lanes")
	table.insert(generatedSections, section("Bike Lanes"))
	toggleField("Left Bike Lane", "LeftBikeLane")
	toggleField("Right Bike Lane", "RightBikeLane")
	numberField("Bike Lane Width", "BikeLaneWidth", 0.5, 100)
	choiceField("Bike Lane Position", "BikeLanePosition", { "Next To Traffic", "Next To Sidewalk" })
	note(
		"A bike lane runs along each side you pick. Next To Traffic: between the edge line (its white line, always drawn) "
			.. "and the road edge, or an emergency lane outside it. Next To Sidewalk: past an emergency lane on that side, "
			.. "at the road's edge (by the curb or sidewalk, or an edge barrier), a white line of its own between the two; "
			.. "with no emergency lane there, the same as Next To Traffic. Like an emergency lane its width comes out of the "
			.. "road's Width, so widen the road (Road tab) by as much to keep the traffic lanes as wide. A roundabout's ring "
			.. "takes the Right Bike Lane for its outer edge. Off by default."
	)
	header("Look")
	toggleField("Paint Bike Lanes", "BikeLanePaint")
	materialField("Bike Lane Material", "BikeLaneMaterial", MATERIALS)
	colorField("Bike Lane Color", "BikeLaneColor")
	toggleField("Bike Symbols", "BikeSymbols")
	numberField("Symbol Every (studs)", "BikeSymbolSpacing", 10, 5000)
	toggleField("Bike Lanes In Texture", "BikeLanesInTexture")
	note(
		"Painted: its own surface in the material and color here, one thin part per straight run (off: plain road, its "
			.. "line and symbols alone). Bike symbols: a bicycle in the lane, upright to the traffic using it, about every "
			.. "Symbol Every studs along each stretch of it (12 parts each). Bike Lanes In Texture (off by default): with "
			.. "Markings As: Texture (Markings tab), the paint, its lines and the symbols are painted into the marking texture "
			.. "instead (no parts at all; the symbols in a second image, made along with it by Create Marking Texture: one on "
			.. "each straight piece of road long enough for it, about Symbol Every studs apart)."
	)
	header("Intersections")
	numberField("Dashed Before Turns (studs, 0 = none)", "BikeDashLength", 0, 1000)
	toggleField("Bike Crossings At Side Roads", "BikeCrossings")
	choiceField("Bike Lane Separator", "BikeSeparator", { "Raised Curb", "Painted Buffer" })
	note(
		"Where traffic turns across a bike lane, its line and paint turn to short dashes for this many studs before the "
			.. "intersection, so drivers move over into it to turn. With added turn lanes (Turn Lanes, Intersections tab) "
			.. "the turn lane goes past a bike lane Next To Traffic instead (a bike pocket), dashed where traffic crosses to "
			.. "reach it (on both sides, once the turn lane opens up beside it); one Next To Sidewalk moves out with the "
			.. "road's edge, the turn lanes inside it. Bike Crossings "
			.. "carries the lane across the mouth of each road joining it (curving over where added turn lanes move it over "
			.. "on either side), and across a road it crosses (from its crosswalk "
			.. "on the one side to the other's), in dashed lines and paint. Stop lines reach across the bike lane too. Into a "
			.. "roundabout the bike lane ends before the crosswalk (its riders join the traffic going round), unless its ring "
			.. "has a bike lane: then it runs on to the yield line and the ring's crosses each road's mouth. At a highway ramp "
			.. "it carries on past the ramp's lanes, which start outside it: dashed all along them (taper and lane), so "
			.. "traffic may cross it to or from them anywhere there."
	)
	note(
		"Each way into an intersection can have a bike lane design of its own (Intersections tab, Turn Lanes: Pick "
			.. "Approach, then Bike Lane Design): Conventional (as above), Separated (a separator between the bike lane "
			.. "and the lanes beside it over the Turn Lane Length, up to the dashes before the intersection, and on past it "
			.. "the same way), Pocket (a right turn lane added, the bike lane between it and the lanes going on), Mixing "
			.. "Zone (a right turn lane added that bikes share: the bike lane merges into it, a shared-lane mark in it) or "
			.. "Protected Corner (separated right up to the side road, a corner island at each of its corners). Right turn "
			.. "lanes added where it's Conventional, Separated or Protected Corner go inside the bike lane, which stays by "
			.. "the curb, traffic turning across it at the corner (only Pocket puts it between them and the lanes going on; "
			.. "round a slip lane's island it's always there). Bike Lane "
			.. "Separator: a raised curb strip, or a painted buffer (two lines, hatched between)."
	)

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
			.. "(or under its sidewalk) until the ramp is clear of its reach. Leave it off for roads on the ground."
	)

	tabs.open("Ramps")
	section("Highway Ramps")
	numberField("Ramp Lanes", "RampLanes", 1, 6, true, updatePoints)
	numberField("Taper Length (per lane)", "TaperLength", 5, 2000)
	numberField("Merge / Exit Lane Length (per lane)", "RampLaneLength", 0, 5000)
	button("Apply Lengths To Selected Ramps", applyRampLengths)
	note(
		"To build a ramp, set Build (Build tab) to Highway Ramp and follow the steps there. A ramp's points go in "
			.. "driving order: an exit's first point is beside the highway, an entrance's last. Beside the highway the "
			.. "ramp's lanes open one at a time (an entrance's merge, outermost first): each widens over the Taper Length, "
			.. "then runs alongside for the Merge / Exit Lane Length, so an exit takes (Taper + Lane Length) x Ramp Lanes of highway "
			.. "before its first point, and an entrance as much after its last. The highway's edge line turns dashed beside "
			.. "those lanes, and its edge barrier and emergency lane open for the ramp. The ramp copies the highway's look "
			.. "and lane width; rebuilding the highway rebuilds its ramps. An exit's last point (or an entrance's first) "
			.. "on a roundabout's ring, or clicked just off its edge (within 6 studs: it joins no other road there), takes the "
			.. "ramp into it as an entry (out of it as an exit), like any road coming "
			.. "in: its last 40 studs run straight in, with curb returns, a crosswalk and a yield line. The same where an end "
			.. "by a road's edge meets it too steeply to merge or peel off along it (more than 75 degrees off it): it joins "
			.. "that road at an intersection of its own, the road's sidewalk, barrier and bike lane opening for it."
	)

	tabs.open("Roundabouts")
	section("Roundabouts")
	do
		note(
			"To build one: on the Build tab set Build to Roundabout, press Place Roundabouts and click where its center goes "
				.. "(on the ground, or right where roads cross to turn that intersection into a roundabout), or select a part "
				.. "and press Build Roundabout At Selection. Traffic goes round it counterclockwise."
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
		note("The road going round, all its lanes together. Auto: 12 studs a lane, plus 6 (and room for a bike lane round its "
			.. "outer edge, with Right Bike Lane on: Bike Lanes tab). A wider ring leaves less island.")
		numberField("Ring Sides (0 = auto)", "RingSides", 0, 120, true, describe)
		note("Straight pieces round it, about 1.5 parts each: more look rounder. Auto: enough to look round at its size.")
		header("Island")
		choiceField("Island", "IslandStyle", { "Raised", "Flat" }, describe)
		note("Raised: an island in the middle, standing over the road with a curb round it. Flat: none, the road paved all "
			.. "across (a mini roundabout).")
		numberField("Island Height", "IslandHeight", 0.05, 20)
		note("How far a raised island stands above the road.")
		numberField("Island Curb Width", "IslandCurbWidth", 0, 20)
		note("The curb round the island's edge, in the Curb Material and Color (Sidewalks tab). 0 = none.")
		materialField("Island Material", "IslandMaterial", MATERIALS)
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
		note("How far back from the ring each road's crosswalk is (roads get one as set by Crosswalks, Intersections tab).")
		toggleField("Entry Arrows", "EntryArrows")
		choiceField("Entry Arrow Style", "EntryArrowStyle", { "Right Turn", "Lane Use", "Fish-Hook" })
		toggleField("Island Dot In Left Lane", "EntryArrowDot")
		note("Arrows in the lanes of every road coming in, just behind the yield line. Right Turn: in each lane, one turning "
			.. "right onto the ring (the way its traffic goes round): 4 parts each; a lane with a turn arrow of its own (Turn "
			.. "Lanes, Intersections tab) keeps that one. Lane Use: each lane's ways on round the ring, as one arrow: a turn "
			.. "lane's turn, the others straight on, the left-most of them left as well and the right-most right as well "
			.. "where no turn lane takes those (one lane alone: all three); only the ways a road leads off round the ring "
			.. "show (no right branch where no road leaves to the right, say; one-way roads in don't count). Fish-Hook: the "
			.. "same, a left turn's arrow hooking "
			.. "round the island (straight on branching off it). Island Dot In Left Lane: a dot standing for the island beside "
			.. "the left-most lane's left turn (Lane Use, Fish-Hook). Off by default.")
		note(
			"Roads crossing a roundabout or ending on it join it (Auto Intersections on): each stops at its edge with a curb "
				.. "return each side, and a road crossing its middle loses the part inside. Its ring also takes the other "
				.. "tabs' right-side settings for its outside edge (edge line, barrier, sidewalk, emergency lane, bike lane) and "
				.. "the platform. A road's turn lanes work on its way in. These settings are kept with each roundabout; Rebuild "
				.. "Last Road rebuilds the last one with the panel's."
		)
		describe()
		-- (again when settings are loaded all at once: Use Selected Road's Settings)
		tabs.ringSummary = describe
	end

	tabs.open("MeshParts")
	table.insert(generatedSections, section("MeshParts"))
	do
		header("Part Or MeshPart")
		note(
			"What each kind of piece is built from: Parts, or plain MeshParts (a MeshPart brick, no mesh of its own, in "
				.. "place of each block part: the same size, color and material). Wedges and cylinders (climbing bends, "
				.. "sharp corners, corner fills, roundabout islands) stay parts. A custom barrier keeps its own parts."
		)
		local PIECES = {
			{ "Road (and intersections, ramps)", "RoadAs" }, { "Lines (crosswalks, stop lines too)", "LinesAs" },
			{ "Barriers", "BarriersAs" }, { "Sidewalks & Curbs", "SidewalksAs" }, { "Median (raised, grass)", "MedianAs" },
			{ "Emergency Lanes (custom)", "ShouldersAs" }, { "Bike Lanes (painted)", "BikeLanesAs" }, { "Platform", "PlatformAs" },
		}
		for _, piece in PIECES do
			choiceField(piece[1], piece[2], { "Part", "MeshPart" })
		end
		for _, class in { "MeshPart", "Part" } do
			button("Set All To " .. class, function()
				for _, piece in PIECES do
					S[piece[2]] = class
					refreshField[piece[2]]()
				end
				save()
				setStatus(string.format("Every kind of piece is built from %ss now (wedges and cylinders stay parts). "
					.. "Rebuild Last Road (Build tab) to rebuild with them.", class))
			end)
		end
	end
	header("Custom Meshes")
	toggleField("Road Uses Custom Mesh", "RoadMesh")
	textField("Road Mesh ID", "RoadMeshId", "rbxassetid://...")
	templateButton("Road", "Road Mesh Template", isPart, function()
		S.RoadMesh = true
		save()
		refreshField.RoadMesh()
	end)
	toggleField("Lines Use Custom Mesh", "MarkingMesh")
	textField("Line Mesh ID", "MarkingMeshId", "rbxassetid://...")
	templateButton("Marking", "Line Mesh Template", isPart, function()
		S.MarkingMesh = true
		save()
		refreshField.MarkingMesh()
	end)
	choiceField("Mesh Length Axis", "MeshAxis", AXES)
	numberField("Road Mesh Tile Length (0 = stretch)", "MeshTile", 0, 2048)
	choiceField("Mesh Collision (ID only)", "MeshCollision", COLLISIONS)
	note(
		"A custom mesh (from a mesh ID, or a selected MeshPart as a template) for the road or its lines, in place of "
			.. "the Part or MeshPart above. A template wins over a Mesh ID and keeps its own look. Meshes are stretched "
			.. "to each piece's size; set the axis the mesh's length runs along. Baking markings into a road mesh texture "
			.. "and setting lines to None gives one part per road piece."
	)

	updateStyle = function()
		local generated = S.Style == "Generated"
		templateSection.Visible = not generated
		for _, f in generatedSections do
			f.Visible = generated
		end
		-- the tabs only generated roads use (Intersections stays: template roads meet roads too, see its sections)
		for _, name in { "Markings", "Median", "Barriers", "Sidewalks", "Bike Lanes", "Emergency", "Platform", "Ramps",
			"Roundabouts", "MeshParts" } do
			tabs.buttons[name].Visible = generated
		end
		if tabs.current and not tabs.buttons[tabs.current].Visible then
			tabs.show("Road")
		end
		tabs.lay()
	end

	-- the tutorial (see PanelParts.tutorial)
	tabs.tutorial = PanelParts.tutorial({
		tabs = tabs, theme = theme, newLabel = newLabel, statusLabel = statusLabel, setStatus = setStatus, scroll = scroll,
		widget = widget, placeButton = placeButton,
		built = function()
			return lastBuild
		end,
		kind = function()
			return buildKind
		end,
	})

	updateStyle()
	tabs.show(plugin:GetSetting("RoadBuilder_PanelTab") or tabs.names[1])
end
buildPanel()
