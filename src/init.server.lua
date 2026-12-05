--[[
	Road Builder - Roblox Studio plugin

	Install: get it from the Creator Store (the link is in README.md). The code is split into ModuleScripts (this
	script's children: see README.md for what each holds).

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
	  * "Union Parts" (Unions / MeshParts tab, off by default) merges each road's plain parts into unions after it's
	    built: those of one look (material, transparency, collision; each keeps its colors) about 40 to a union, near
	    one another, so a road is a handful of instances. Building takes longer, and a union can't be edited part by part
	    (rebuild the road); MeshParts and parts carrying a decal or texture stay as they are, as does any batch whose
	    union fails. Off, only the kinds of piece set to Union on that tab (a Generated road's lines, say) are merged.
	  * The first time the panel opens it offers a tutorial, Quick or In-Depth (or Skip), that shows round the panel a
	    step at a time, outlining what each step is about and asking you to try it. Quick covers the basics (choosing
	    what to build, placing points, building, changing settings, rebuilding, crossing roads, saving points); In-Depth
	    goes through every tab and what each part of it does. Each goes on by itself once you've tried a step, or press
	    Next / Skip Step. Quit Tutorial ends it at any step, and "Start Tutorial" (Build tab) offers the choice again.
	  * The panel's settings come in tabs (Build, Road, Markings, Median, Barriers, Sidewalks, Bike Lanes, Intersections,
	    Emergency, Platform, Ramps, Roundabouts, Unions / MeshParts, Advanced): the buttons along its top show one at a
	    time, and the status along its bottom shows whichever is open. The build buttons are on the Build tab and Road
	    Style on the Road tab (with Model Template, the tabs only generated roads use are hidden); how the points become a
	    path (Height Offset, Smooth Curves, Simplify, Smooth Climbing Bends, Closed Loop) is at the top of Advanced.

	Road styles:
	  * Generated: road, corners and markings are built from parts using the panel settings: Parts, or for any kind
	    of piece (road, lines, barriers, sidewalks, median, emergency lanes, bike lanes, platform) Parts merged into
	    unions after it's built (Union: as Union Parts merges them all), or plain MeshParts, a MeshPart brick in place of
	    each block part (Unions / MeshParts tab; wedges and cylinders stay parts), or Generated Mesh: its parts made into
	    meshes after it's built, uploaded to Roblox and put in as MeshParts (a warning window first says what can go
	    wrong: the uploads go to your account, Roblox limits how many you can upload, builds take longer; whatever can't
	    be uploaded stays as parts), or for the road and its lines a custom mesh.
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

	Barriers (Generated): a median barrier between two solid lines (Median Barrier Position: one along each side of the
	median, facing its lanes, or one down its middle), and edge barriers on either side (the shoulder
	widens to keep them off the edge lines), each of its own type: Concrete, Guardrail (rails on posts, in their own
	rail and post looks: W-Beam, Thrie-Beam, Double Rail, Cable or Box Beam, the rails as deep as Rail Height or by
	style), or any part, MeshPart, union or Model ("Use Selected As Custom Barrier"): it stands on its lowest point
	and runs along its longer side; parts spanning its length stretch along each straight run (or tile), shorter
	parts and nested Models repeat (the same attributes as a template's; what has RoadMode = Ignore takes no room).
	"Insert Example Barrier" puts a working one in the Workspace, labelled the same way.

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
	one side to the other's, straight on to that road's edge before curving over), in dashed lines and paint; wherever
	it's dashed, each dash of its lines lies beside one of its paint, square across from it (round bends and roundabouts
	too); stop lines reach across it; into a roundabout it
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
	it's between them and the lanes going on, as for Pocket (but where all of the road's own lanes turn onto it, or past
	an emergency lane with Next To Sidewalk, it goes on round the island with them).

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
	radius, 0 for automatic, larger for a bigger island; either grows as the island needs, round a corner wider than a
	right angle, and to reach the crosswalks across the roads - the one whose way in it is, and at a crossroads the
	other's, which lies past the corner across from it too - no slip lane where no island fits), a
	yield line where it meets the other road. Right turn lanes (added, or the road's own with Existing Lanes, as many
	as are left beside those turning left) go on round the island as the slip lane, its side along their inner
	line (their arrows before its nose, the lines among them ending there, the stop line across the lanes going on alone,
	a bike lane beside it carried on to the stop line; past a bike lane by the curb, the road's own lanes turning swap
	with it, the bike lane moving in past them over a taper before the turn lanes, traffic crossing it there, and on
	between them and the lanes going on, the road no wider - on the road running through, they're added instead, the
	bike lane between them and the lanes going on; where all of its lanes turn, or past an emergency lane with Bike Lane
	Position: Next To Sidewalk, the bike lane goes on round the island with them, ending where the curb return leaves
	the edge, with no bike crossing past the island); with none, traffic leaves the outer lane for it, crossing a bike
	lane in short dashes there. The crosswalks run to the island (those across both roads landing on it), and one
	crosses the slip lane from it to the corner, where the curb return has a run of its own for it; with Detailed
	sidewalks a ramp down to it lies there (and none elsewhere round the return), and a raised island has one up onto it
	(with its tactile pad) where each crosswalk meets it. Beside the lanes leaving an intersection, lines and bike lanes
	run right up to its crosswalk (the stop line's depth is kept clear beside the lanes coming in alone). A road crossing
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
	turn arrow of its own keeps that), "Lane Use" each lane's ways on round it as one arrow: every exit it can take (a
	road leading off there), the right-most lanes joining the ring's outer lane, from which every exit can be reached
	(right, straight on, or on round to the left), each lane further left the next ring lane in, which takes the exits
	from the second one round on (so with more lanes coming in than the ring has, two into a one-lane ring say, each
	lane can take every exit); a turn lane its own turn, the others not that way,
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
	    polyline straddles the curve sideways), so straight runs collapse into one part. Round a bend too tight for the
	    road's width (its inside edge, sidewalks too, running less than half as far as its middle, or folding into a
	    sharp corner) the heights go by that inside edge instead: the road climbs less round the bend and more on the
	    straighter ground either side, so the inside never stands up steep (each waypoint keeps its height).
	  * A road that turns while it climbs is twisted, so flat pieces would meet with a small step. With Smooth
	    Climbing Bends (Generated, part markings) the pieces around such bends are laid as triangles (wedges), level
	    across the road, so the surface is seamless; their diagonals are chosen so neighbouring pieces meet at the
	    change in grade alone wherever they can, and only where the inner edge climbs much steeper than the outer are
	    they cut into strips across (narrower towards the inside where that helps). Pieces are kept within the Max
	    Bend of each other, which only adds pieces on crests, dips and climbing bends: flat roads and even grades
	    stay one part per straight run. Otherwise such curves are re-fitted with the longest chords that keep every
	    step within the Slope Step (each chord turns only as much as its grade allows). Markings and template lines
	    ride over the surface instead of sinking into it, and strips along the road wide enough to show a step there
	    (sidewalks, a raised median's island, bike lane paint, emergency lanes) are laid as triangles too, level across
	    the same bisectors, so they meet without one.
	  * Bends use mitered overlaps (zero extra parts); only turns sharper than the Miter Limit get one filler cylinder,
	    and lines arc around it with as few chords as weave within the Curve Tolerance. (Overlapping pieces take turns in
	    height a Level Step apart; lines and paint on them sit their lift above the highest.) On the flat, "Level Flat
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
	  * Or Generated Mesh (Unions / MeshParts tab, kind by kind): after each build that kind's plain parts are laid out
	    as triangles, those of one look (material, color) together, up to 20,000 triangles to an EditableMesh, each
	    uploaded as a Mesh asset (AssetService:CreateAssetAsync) and put in as a MeshPart: a whole road in a handful of
	    meshes. A mesh with the very same triangles as one uploaded before (kept in the plugin's settings) isn't uploaded
	    again. Pieces that collide keep their parts underneath, invisible (Generated Mesh Collision: Invisible Parts),
	    unless set to Mesh (the meshes collide, Roblox approximating them). Roblox's upload limit reached, the build waits
	    and tries again (5, 15, 30 seconds), then leaves what wasn't uploaded as parts.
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

-- The plugin is split into ModuleScripts (this script's children), required here in the order they build on
-- one another: each uses only those before it, and several add functions to tables an earlier one made (Ring,
-- Plan2, TemplateRoad, Materials, PanelParts, SavedPoints), so every one is required here. The plugin object goes
-- first, for the modules that use it (see PluginRef).
require(script.PluginRef).plugin = plugin

require(script.Config)
require(script.CustomMaterials)
require(script.CurveFit)
require(script.OffsetPath)
require(script.Emit)
require(script.Barrier)
require(script.Path)
require(script.Lanes)
require(script.RoadSurface)
require(script.Platform)
require(script.RingPaving)
require(script.BuildGenerated)
require(script.Templates)
require(script.TemplateAnalysis)
require(script.PieceTemplates)
require(script.TemplateRoads)
require(script.Unions)
require(script.GeneratedMeshes)
require(script.MarkingTexture)
require(script.Sources)
require(script.RoadData)
require(script.Roundabouts)
require(script.RoadContext)
require(script.PlanGeometry)
require(script.RampGeometry)
require(script.Ramps)
require(script.Junctions)
require(script.Approaches)
require(script.TurnSlots)
require(script.RoadJoins)
require(script.Stretches)
require(script.SlipLanes)
require(script.Corners)
require(script.BuildJoined)
require(script.TemplateJoined)
require(script.Connections)
require(script.Network)
require(script.RampChecks)
require(script.PlacedPoints)
require(script.Examples)
require(script.Tutorial)

require(script.Panel).buildPanel()
