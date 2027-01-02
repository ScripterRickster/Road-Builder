# Changelog

What each version of Road Builder adds and fixes, newest first. A pull request that raises the plugin's version adds a
section for it here, headed as its release is named (`## V 1.11`, `## V 1.9.2`): the release workflow puts that section
at the top of the release's notes as "What's new", and the plugin's update banner shows it under Details. Keep it to a
few short items, one line each (the banner shows the first eight, up to 600 characters); earlier versions' notes are on
the [releases page](https://github.com/ScripterRickster/Road-Builder/releases).

## V 2.1.1

- Updates come through our website now (sr-studios.onrender.com). Allow it if Studio asks.
- Get this one before V 3: the plugin and its page on GitHub will be called City Builder then, and this version finds it whatever it's called.
- Nothing else has changed.

## V 2.1

- Fixed: bike lanes floated when markings were set thin. Build those roads again.
- Fixed: roads crossing at a flat angle got no intersection. Build them again.
- Fixed: trains drove backwards. Press Update Trains Script (Rail > AI Trains).
- Fixed: train lines were seen while playing.
- New: speed cameras (Lights > Speed Cameras). They flash, and can take a fine.
- New: pictures of what you're building over more lists. Click a piece to change it.
- Tunnels have their own place in the panel.
- V 3 will be called City Builder: Download Update finds it.

## V 2.0.1

- Fixed: with Ground Under Roads on, the ground still came up to 2 studs over roads and tracks. Now it stays under them.
- Roads you already have: select them and press Rebuild Selected Roads (their own settings), under Build.
- Fixed: a hill came through a tunnel's front wall, and ground over the road's edges inside.
- Rock tunnels are a little wider, so their rough walls stay off the road.

## V 2

- A new panel: nine places at the left. Your road is drawn there: click a part to change it.
- Import City: paste a link from openstreetmap.org and build a real town's streets, with signs, trees and that country's lights.
- AI Trains run on your tracks, stop at stations and let players ride.
- AI police, ambulances and fire engines drive to calls. Cars pull over for them and your players' sirens.
- Street lamps, trees and benches. All templates on one page.
- Fixed: Download Update failed; steps where roads meet on a slope.
- New things are off until you use them.

## V 1.28

- Traffic lights from around the world: 33 countries to pick from in Traffic Light Templates, from Australia to the United States.
- Each in its own colors (Europe's green is bluish), with its own boards, posts, signals for people, and order.
- Red and yellow together before green, a green that flashes before yellow, and 5 ways for walking to end.
- Lights on the near side only, as in Germany.
- Your own light models come first in every style.
- The preview shows green and red.
- New lesson: Lights Like In Your Country.

## V 1.27

- New Terrain tab: keep ground and grass off your roads, or shape the ground to them. Off until you pick it.
- Lay Points On The Ground: roads follow the hills.
- Center, lane and edge lines can each have a width of their own; Marking Thickness is on the Markings tab.
- AI Traffic speed limits are in mph or km/h now, as on signs (70 was only 35 mph).
- Fixed: one road lay higher than the other where intersections are close together.
- Fixed: Create Marking Texture failed; Generated Mesh roads uploaded the same meshes again.
- Fixed: very fast AI cars ran red lights; cars stopped in the way of bikes.

## V 1.26.1

- Traffic lights are SR Studios' own models now: real lenses and curved visors. Arrows, bike signals, pedestrian signals, warning signs and the control box too.
- New: Light Models (Traffic Lights tab). Simple Parts brings back the plain ones.
- Your own models still work, and come first.
- Lights you've built stay as they are. For the new look, select them and press Apply Traffic Light Settings To Selected Lights.

## V 1.26

- Fixed: roads from your own model had stiff pieces and gaps on bends. They follow every bend now, however the model is made. Barriers, bridges, tunnels, tracks and platforms too.
- New tutorial: short lessons. Pick the one you need.
- AI cars keep clear of players' vehicles, driven or parked, and go around ones left on the road.
- Turn off tabs you don't use (Advanced tab).
- Part, Union Or Mesh is in one place now: the Advanced tab.
- Traffic lights: bike signals, warning signs ahead, flashing arrows. Off until you turn them on.
- AI cars let bikes go first at those lights.

## V 1.25

- New AI Cars tab: much more control over AI traffic. All of it is off until you turn it on.
- Traffic lights Road Builder didn't make: select them, press Connect, and AI cars stop at them. Your own sign models work too.
- Set how busy a road is, who may drive there, or close it.
- Set how common and how fast each car model is, and how it drives.
- Cars can change lanes, turn on red, signal, honk, and pull over for sirens.
- Buses on routes that stop at your bus stops.
- People who walk your sidewalks and wait to cross.
- Functions and events for your own scripts.

## V 1.24

- New Traffic Lights tab: click an intersection and it gets lights that fit its lanes, on mast arms, posts or wires. They work by themselves in your game.
- On a timer or when someone waits, with turn arrows, walk signals and push buttons if you like.
- New Road Signs tab: stop, yield, speed limit, do not enter and one way signs, and speed reminders that show drivers their speed.
- AI cars stop at the lights and go by the signs.
- Lights and signs follow their roads. Both tabs have templates and Your Own Models.
- Fixed: AI cars swerved into a turn lane that starts right after a side street.

## V 1.23.1

- Fixed: AI cars going straight on at wide, slanted or curved intersections could come out one lane over. They keep their lane now.
- Fixed: where the lane beside theirs starts empty after an intersection, they move over into it past the intersection, not inside it.
- Fixed: the arrows on traffic nodes pointed to the left of the way traffic goes.
- For a place that has nodes already: press Make Traffic Nodes again (AI Traffic tab), or just build something.

## V 1.23

- New AI Traffic tab: nodes along every lane, through intersections, roundabouts, ramps and joined roads, for AI cars to follow.
- Name the nodes, their folders and your roads as you like, and set speed limits.
- Add Traffic Script drives cars along them: the example cars, or your own.
- Lane Arrows On Points: an arrow on every lane of your placed points, the way its traffic goes.
- Up to 16 lanes each way (was 8).
- Long option names are no longer cut off.
- Fixed: gaps in the road by turn lanes on a bend; one-way roads turned round when built again over half of a two-way one.

## V 1.22

- Level crossing gates: barriers, guardrails and lane posts stop before them, so no arm comes down on one.
- Bridge piers and towers, wire masts and signals make way for what you build there later.
- Every section of the panel folds away. Collapse All folds a tab.
- Part, Union, MeshPart or Generated Mesh for banked curves, rails, wires, crossings, trams, stops and street features.
- Marking textures: if Studio blocks one, you're told which setting to turn on.
- Fixed: roads and loops cut short at crossings on a bend, tram poles in mid-air by high bridges, a hidden sign letter.

## V 1.21

- New Street Features tab: speed bumps, humps, tables and cushions that can keep clear of bike, transit, HOV, emergency and parking lanes.
- Crosswalks anywhere along a road, raised or flat, and raised ones at intersections.
- Manholes and storm drains, one at a time or along every road.
- Cul-de-sacs, with an island if you like.
- Split Roads (Build tab): cut a road in two where you click.
- Previews, templates and tutorial steps for each.
- Curved roads build much faster.
- Fixed: sidewalks over the road in tight bends, gaps where climbing roads cross close together, lines where roads join.

## V 1.20

- New: driveways. Press Place Driveways (Sidewalks tab), then click a sidewalk where one starts and where it ends.
- Three styles: a ramp, a lowered sidewalk, or open like a side street.
- Set its slopes, depth, lip, surface and edge line, or carry it on to your lot.
- Barriers, parking and lane posts open for it.
- It stays with its road when that's rebuilt, moved or copied.
- Pick, change or remove any of them later.
- A preview, five templates, and your own.
- In the tutorial and the example roads too.

## V 1.19.1

- Fixed: builds always use what the menu says. Rebuild Last Road, kept points and interrupted builds could bring back a road's old settings.
- Building again in the same place replaces what's there, instead of stacking a second one on it.
- New: Rebuild Selected Roads (current settings).
- New: an Apply button at the bottom of every tab about roads.
- Corners are as the road built last has them.
- Copied or moved roads, tracks and stops stay their own.
- Generated Mesh waits for its warning to be accepted.
- Many smaller menu fixes, and an up to date tutorial.

## V 1.19

- Your own models for stations, stops, tracks, crossings and trams (Your Own Models, on each rail tab).
- Whole stations, tram stops and bus stops from one model.
- Station buildings.
- Working lamps, arms and gates in your own signals and crossings.
- An example of each piece to edit.
- Saved templates for rails, crossings, trams, stations and stops.
- 31 built-in templates.
- Fixed: masts too close to trains on banked track.

## V 1.18

- Rail bridges and rail tunnels, in every type roads have.
- Track switches: start a track on another one's side and it branches off.
- Stations: platforms with shelters or a canopy.
- Overhead wires, rail signals and buffer stops.
- Tram lines along streets, with tram stops, and bus stops.
- Bike, transit and other painted lanes run right up to level crossings.
- Two level crossings close together: no signs, gates or stop lines between them.
- Previews for all of it, and nothing new is there until you turn it on or place it.

## V 1.17

- Railways (Build: Railway): tracks through points you place, up to 8 side by side.
- Track beds: ballast, concrete slab, street, grass or none.
- Level crossings: roads rise to the rails and are paved across them.
- Only if you turn them on: signs, flashing lights, gates, stop lines, markings, a yellow box, tactile paving.
- United States, United Kingdom, Europe and Japan styles.
- Working Lights And Gates: a script that closes the crossing as trains come.
- Settings for a whole track, or one crossing alone.
- Rebuild Selected Roads, for after you move or delete one.

## V 1.16

- Banked Curves (Road tab): curves lean in, like a racetrack's or a highway ramp's.
- Bank by Design Speed (tighter curves bank more) or one Fixed Angle, up to 45 degrees.
- Lanes, lines, sidewalks, barriers, medians, parking, bike, bus and HOV lanes lean too.
- Eases in and out; level at intersections, ramps, road ends and tunnels.
- Banked Around: which edge stays put (or the centerline).
- A wall fills in under the raised side (optional).
- Ramps bank their own curves; girder bridges lean down to their piers.
- Banking Preview, and Apply Banking To Selected Roads.

## V 1.15

- Parking tab: parallel, angled (front- or back-in) or perpendicular stalls.
- Stall lines, T-marks, hairpins or boxes; wheel stops; own surface; none near junctions.
- Parking-protected bike lanes (between the parking and the curb).
- Transit / HOV tab: bus lanes (BUS ONLY) and HOV lanes with diamonds.
- Their own lines: wide, dashed, double, buffers with posts, curbs or a barrier.
- Parking and Transit / HOV Previews; Apply buttons for selected roads.
- One-sided roads: lanes shift over instead of squeezing what lies beside them.
- Wide strips no longer spill across very sharp inside bends.
- Fixes: Apply To Selected Roads is one undo, all or nothing; long roads keep all their lines; ramps allow for parking.
- Fixes: tunnel cuts clear slope ends and keep PrimaryParts; roundabouts always get their island; vertical legs refused.

## V 1.14.1

- Long tunnel builds give Studio a frame now and then, so it no longer asks to stop Road Builder while one is built.

## V 1.14

- Tunnels (new Tunnels tab): Build: Tunnel, or Auto Tunnels wherever terrain or parts lie over a road.
- Box, Arch, Horseshoe, Circular, Gallery, Rock (carved out of the terrain) or your own Custom tunnel model.
- What's in the way is cleared: terrain carved, parts cut out (or removed, or kept); Undo puts it all back.
- Raised walkways with railings, a middle wall or pillars, portals, lights (real SurfaceLights optional), jet fans.
- Tunnel templates, a Tunnel Preview, and tunnel part names of your choosing (for your game's scripts).

## V 1.13.4

- Bike symbols on climbing roads no longer sink into the bike lane paint (with Smooth off, half a bicycle could vanish).
- Two-way bike lanes: the middle line and the symbols show round climbing bends (they sank under the paint there).
- Generated Mesh roads: no duplicate triangles where pieces overlap at a climbing bend.

## V 1.13.3

- Bike Crossings Through Intersections now on by default (roads already built keep theirs).
- Apply Bike Lane Settings To Selected Roads (Bike Lanes tab): rebuilds them with the panel's bike lane settings.
- Where a slip lane leaves no room for Added Lanes turn lanes, a window asks which gives way (instead of quietly using Existing Lanes).
- Added turn lanes are no longer cut short by a slip lane on the other side of the road.

## V 1.13.2

- Roundabouts: a road coming in at a slant, one edge passing the ring by, now reaches the ring, paved right up to it, meeting the road beside it where their edges cross.
- With no road beside it, its curb runs straight on to the ring (or straight past, for a road passing by on one side).
- Sidewalks run on unbroken round those corners to the ring's; yield lines and crosswalks stay off them.

## V 1.13.1

- Crosswalks across a road now run corner to corner where the road crossing it bends (Corner To Corner, Follow Intersection).
- Guide lines turning onto a road reach its crosswalk where streets meet it at one spot from both sides.

## V 1.13

- Clearance Over Road (Bridges tab): nothing of a bridge hangs lower over the road.
- Bridges: stays, leaning pylon legs and anchor blocks clear traffic out to the road's edges.
- Smooth roads end straight along their last segment: no spikes or folds at the ends.
- Preview windows close with the dropdown that opened them.

## V 1.12

- Markings, Median and Barrier Previews (in their tabs): 3D views of what you set.
- Bridges: decks now run under sidewalks, bike and emergency lanes.
- An intersection's crosswalks all follow its most detailed Crosswalk Path.
- Bike Crossings Through Intersections: its own toggle, off by default.
- Slip lanes shrink or drop (with a note) where a road bends into them.
- Fixes to bends near junctions, short side roads, tight corners and slants.
- Generated Mesh: fewer vertices for the same shapes.
- The last placed point's bar lines up with the road; license v2.1.

## V 1.11

- Corner To Corner crosswalks (Crosswalk Path): laid at the intersection itself, corner to corner.
- Diagonal Crosswalks (Intersections tab): crosswalks across the intersection between opposite corners.
- Median End (Median tab): raised and grass medians run on to the crosswalk with a paved end, or across it with ramps.
- Guardrail Preview (Barriers tab): a 3D window of your guardrail; point at a style or end to see it.
- Update banner: Details say what's new in the release, with shorter install steps.
- Bridges: girders climbing round a bend now meet without a step.

## V 1.10

- Crosswalk Path: Follow Intersection: crosswalks and stop lines along the edge of the road they meet.
- Stripe Direction: a slanted crosswalk's zebra stripes square to it, or along the traffic.
