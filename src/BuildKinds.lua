--[[
	BuildKinds: What the panel's Build buttons make (its Build row's list, on the Build tab): for each kind, what its buttons
	say, how its points are placed and what the tab says about it (BuildKinds.LIST, BuildKinds.of); and which there are to pick from
	(BuildKinds.names).
]]

local Config = require(script.Parent.Config)
local Features = require(script.Parent.Features)

local DEFAULTS = Config.DEFAULTS

local ROAD_HELP = "Select waypoint parts in order (Ctrl+Click), or one Model/Folder of numbered parts, or place points "
	.. "by clicking. Then build. Ctrl+Z undoes. To connect to a built road, start (or finish) on its end, to carry it "
	.. "on, or on its side, to branch off: the point snaps onto it. Save Road Points keeps the points of the selected "
	.. "roads (or all) as numbered parts, a folder for each road. With Keep Road Points on (off by default), every "
	.. "road you build keeps them, and selecting a road's folder (after moving, adding or deleting points) and pressing "
	.. "Build Road From Selection rebuilds that road through them (Kept Points Use: with the panel's settings, or its own). "
	.. "Building again through the same points replaces the road there. To change a road you've built, select it and press "
	.. "Rebuild Selected Roads (current settings), or the Apply button of the page you changed. Moved one by hand, or deleted "
	.. "one it met? Rebuild Selected Roads (their own settings)."
local ROUNDABOUT_HELP = "Press Place Roundabouts, then click where each roundabout's center goes (on the ground, or "
	.. "on a road: it sits at that road's level), or select a part and press Build Roundabout At Selection. Its size, "
	.. "lanes and island are under Junctions > Roundabouts. Roads crossing it or ending on it join it as entries (Auto "
	.. "Intersections), with yield lines. Ctrl+Z undoes."
local BRIDGE_HELP = "Place a bridge's points like a road's (or select waypoint parts): its whole length is a bridge "
	.. "of the Bridge Type on the Bridges page, with piers down to the ground below and an abutment at each end. It runs as "
	.. "high as its points do: on flat ground, select the middle ones before you build (click them, or open "
	.. "RoadBuilderPoints in Workspace) and move them up with Studio's Move tool. To "
	.. "span a gap between two roads, start on one road's end and finish on the other's: the bridge carries both on, "
	.. "end to end. With Auto Bridges on (Bridges page), roads you build get bridges wherever they run high over the "
	.. "ground too. Ctrl+Z undoes."
local TUNNEL_HELP = "Place a tunnel's points like a road's (or select waypoint parts): its whole length is a tunnel "
	.. "of the Tunnel Type under Bridges > Tunnels, with a portal at each end. With Clear Terrain on, the terrain inside "
	.. "it is carved out; parts in its way are cut, removed or kept (Parts In The Way). With Auto Tunnels on "
	.. "(Bridges > Tunnels), roads you build get tunnels wherever terrain or parts lie over them too. Ctrl+Z undoes, "
	.. "putting the terrain and parts back."
local RAIL_HELP = "Place a railway track's points in order, straight on over any road it crosses (or select waypoint "
	.. "parts), then build. What it's made of is under Rail > Rails: one track or several side by side, their bed, rails and "
	.. "sleepers. Where it crosses a road at its height, the road rises to the rails and is paved across them: a level "
	.. "crossing. Signs, lights, gates and markings there are yours to turn on (Rail > Level Crossings). More than "
	.. DEFAULTS.JoinDistance .. " studs over or under a road (Join Distance), it passes by without one. Start on "
	.. "another track's end to go on from it, or on its side to branch off it by a switch. Ctrl+Z undoes. If you delete a track "
	.. "later, select the roads it crossed (and the track it branched off) and press Rebuild Selected Roads: they lie level "
	.. "(and whole) again."
local RAMP_HELP = table.concat({
	"A ramp joins a highway built with this plugin (Road Style: Generated, Markings As: Parts).",
	"1. Set Ramp Lanes below: 1 for a single-lane ramp, 2 or more for a multi-lane exit or entrance.",
	"2. Press Place Ramp Points.",
	"3. Exit: click the highway near its edge where the ramp leaves it (the point snaps beside the edge), on the side where the cars "
		.. "go that way. Then click further along that edge, and from there away from the highway, in driving order.",
	"    Entrance: click along the ramp in driving order, up to the highway and along its edge, finishing near that edge where it joins.",
	"    Between two highways: start on one and finish on the other.",
	"4. Press Build Ramp From Placed Points. Ctrl+Z undoes.",
}, "\n")
local RAIL_BRIDGE_HELP = "Place a railway bridge's points like a track's (or select waypoint parts): the track as set under Rail > Rails"
	.. ", on a bridge of the Bridge Type on the Bridges page all along, with piers down to the ground and an abutment at "
	.. "each end. It runs as high as its points do: move the middle ones up before you build, as a bridge's (Studio's Move tool). "
	.. "Its bed lies between two kerbs; Walkways On Bridges (Rail > Rails) adds a walkway and railing outside each. "
	.. "Start on another track's end to go on from it. With Auto Bridges on (Bridges page), plain tracks get bridges too "
	.. "wherever they run high over the ground. Ctrl+Z undoes."
local TRAM_HELP = "Tram tracks along your streets. Press Place Tram Points and click along the streets the line should follow, in "
	.. "order: a click on each street it takes will do (it turns at the intersections between them by the shortest way), or "
	.. "select waypoint parts lying on them. Then build. Its rails lie flush in the road, in the lanes picked under Rail > Trams, one "
	.. "track each way or one alone. For a whole road at once, select it and press Lay Tram Tracks Along Selected Roads (Rail > Trams"
	.. "). Build a street again and its tracks follow. Ctrl+Z undoes."
local STATION_HELP = "Press Place Stations, then click on a railway track where each station goes: its platforms are built beside "
	.. "the track there, along its bends and slopes, on walls down to the ground (or on columns, over a drop or by a bridge). Or "
	.. "select a part on the track and press Build Station At Selection. How long, wide and high its platforms are, which sides "
	.. "they're on, their ramps or stairs, shelters or canopy, benches, lamps and name are under Rail > Stations / Stops. Wires' "
	.. "masts and signals make way for it. It has to be clear of level crossings and switches. Build the track again and its "
	.. "stations follow. Ctrl+Z undoes."
local TRAM_STOP_HELP = "Press Place Tram Stops, then click on a street with a tram line where each stop goes: a low platform beside "
	.. "each track (or the one you click by), out to the curb, or as an island in the road where there's room for traffic to pass "
	.. "behind it. Its settings are under Rail > Stations / Stops. It has to be clear of intersections and bends. It follows its "
	.. "tram line. Ctrl+Z undoes."
local BUS_STOP_HELP = "Press Place Bus Stops, then click on the side of a road where each stop goes: its sign, shelter and bench "
	.. "stand on the sidewalk there, or on a pad of their own beside a road without one, facing the road. Bus Stop Marking "
	.. "(Rail > Stations / Stops) paints a box on the road by it, None until you pick one. It follows its road. Ctrl+Z undoes."
local RAIL_TUNNEL_HELP = "Place a railway tunnel's points like a track's (or select waypoint parts): the track as set under Rail > Rails"
	.. ", through a tunnel of the Tunnel Type under Bridges > Tunnels all along, with a portal at each end. Terrain and parts "
	.. "in its way are cleared as for a road's tunnel (Clear Terrain, Parts In The Way). With Auto Tunnels on (Bridges > Tunnels), "
	.. "plain tracks get tunnels too wherever terrain or parts lie over them. Ctrl+Z undoes, putting them back."

-- In the order the list has them, each { kind (how the panel keeps it), shown (its name in the list), place (the button that
-- starts placing: its text; stop: while placing), select (the button building from the selection), placed (from placed
-- points; none where a click builds one at once), mode (what a click in the viewport places: see the panel's startPlacing),
-- says (the status on picking it), help, brief (that in a line or two), record (its undo step) }, and what it is for the panel's build: track, bridge, tunnel;
-- or tram: a line along roads, or stopAt: a stop by one, or by a track (see AddOnBuild).
local BuildKinds: any = {}
BuildKinds.LIST = {
	{
		kind = "Road", place = "Place Road Points (click in viewport)", select = "Build Road From Selection",
		placed = "Build Road From Placed Points", mode = "road", says = "Building a road.", help = ROAD_HELP,
		brief = "Place points where the road should go, then build. To join a built road, start or finish on it.",
		record = "Build Road",
	},
	{
		kind = "Ramp", shown = "Highway Ramp", place = "Place Ramp Points (click the highway, then the ramp)",
		select = "Build Ramp From Selection", placed = "Build Ramp From Placed Points", mode = "ramp",
		says = "Building a highway ramp: follow the steps above.", help = RAMP_HELP,
		brief = "Click the highway's edge, then along the ramp, in driving order (one that enters it: the highway last). Then build.",
		record = "Build Ramp",
	},
	{
		kind = "Roundabout", place = "Place Roundabouts (click in viewport)", stop = "Stop Placing Roundabouts",
		select = "Build Roundabout At Selection", mode = "roundabout",
		says = "Building a roundabout: follow the steps above (its settings: Junctions > Roundabouts).", help = ROUNDABOUT_HELP,
		brief = "Click where each roundabout's center goes. Roads that cross it or end on it join it.",
		record = "Build Roundabout",
	},
	{
		kind = "Bridge", place = "Place Bridge Points (click in viewport)", select = "Build Bridge From Selection",
		placed = "Build Bridge From Placed Points", mode = "road", bridge = true,
		says = "Building a bridge: place its points like a road's (its settings: Bridges page).", help = BRIDGE_HELP,
		brief = "Place its points, move the middle ones up (it runs as high as they are), then build. Its settings: Bridges page.",
		record = "Build Bridge", noun = "bridge",
	},
	{
		kind = "Tunnel", place = "Place Tunnel Points (click in viewport)", select = "Build Tunnel From Selection",
		placed = "Build Tunnel From Placed Points", mode = "road", tunnel = true,
		says = "Building a tunnel: place its points like a road's (its settings: Bridges > Tunnels).", help = TUNNEL_HELP,
		brief = "Place its points like a road's, then build: it's a tunnel all along. Its settings are under Bridges > Tunnels.",
		record = "Build Tunnel", noun = "tunnel",
	},
	{
		kind = "Railway", place = "Place Track Points (click in viewport)", select = "Build Railway From Selection",
		placed = "Build Railway From Placed Points", mode = "track", track = true,
		says = "Building a railway: place its points like a road's (its settings: Rail > Rails).", help = RAIL_HELP,
		brief = "Place its points in order, straight on over any road (a level crossing is built there), then build.",
		record = "Build Railway", noun = "railway",
	},
	{
		kind = "Rail Bridge", place = "Place Rail Bridge Points (click in viewport)", select = "Build Rail Bridge From Selection",
		placed = "Build Rail Bridge From Placed Points", mode = "track", track = true, bridge = true,
		says = "Building a railway bridge: place its points like a road's (its settings: Rail > Rails and the Bridges page).",
		help = RAIL_BRIDGE_HELP,
		brief = "Place its points, move the middle ones up, then build. Its settings: Rail > Rails and the Bridges page.",
		record = "Build Rail Bridge", noun = "rail bridge",
	},
	{
		kind = "Rail Tunnel", place = "Place Rail Tunnel Points (click in viewport)", select = "Build Rail Tunnel From Selection",
		placed = "Build Rail Tunnel From Placed Points", mode = "track", track = true, tunnel = true,
		says = "Building a railway tunnel: place its points like a road's (its settings: Rail > Rails and Bridges > Tunnels).",
		help = RAIL_TUNNEL_HELP,
		brief = "Place its points like a track's, then build: a railway tunnel all along (Rail > Rails and Bridges > Tunnels).",
		record = "Build Rail Tunnel", noun = "rail tunnel",
	},
	{
		kind = "Tram Line", place = "Place Tram Points (click along the streets)", select = "Build Tram Line From Selection",
		placed = "Build Tram Line From Placed Points", mode = "tram", tram = true,
		says = "Building a tram line: click along the streets it follows (its settings: Rail > Trams).", help = TRAM_HELP,
		brief = "Click along the streets the line should follow, in order, then build. Its settings are under Rail > Trams.",
		record = "Build Tram Line", noun = "tram line",
	},
	{
		kind = "Station", place = "Place Stations (click on a railway track)", stop = "Stop Placing Stations",
		select = "Build Station At Selection", mode = "stop", stopAt = true,
		says = "Building a station: click on a railway track (its settings: Rail > Stations / Stops).", help = STATION_HELP,
		brief = "Click on a railway track where each station goes. Its settings are under Rail > Stations / Stops.",
		record = "Build Station", noun = "station", asks = "Click on a railway track where each station goes.",
	},
	{
		kind = "Tram Stop", place = "Place Tram Stops (click on a tram line's street)", stop = "Stop Placing Tram Stops",
		select = "Build Tram Stop At Selection", mode = "stop", stopAt = true,
		says = "Building a tram stop: click on a tram line's street (its settings: Rail > Stations / Stops).", help = TRAM_STOP_HELP,
		brief = "Click on a tram line's street where each stop goes. Its settings are under Rail > Stations / Stops.",
		record = "Build Tram Stop", noun = "tram stop", asks = "Click on a tram line's street where each stop goes.",
	},
	{
		kind = "Bus Stop", place = "Place Bus Stops (click on the side of a road)", stop = "Stop Placing Bus Stops",
		select = "Build Bus Stop At Selection", mode = "stop", stopAt = true,
		says = "Building a bus stop: click on the side of a road (its settings: Rail > Stations / Stops).", help = BUS_STOP_HELP,
		brief = "Click on the side of a road where each stop goes. Its settings are under Rail > Stations / Stops.",
		record = "Build Bus Stop", noun = "bus stop", asks = "Click on the side of a road where each bus stop goes.",
	},
}

local byKind = {}
for _, k in BuildKinds.LIST do
	byKind[k.kind] = k
end
-- What LIST has for `kind` (none: a road's).
function BuildKinds.of(kind: string?): any
	return byKind[kind or "Road"] or byKind.Road
end
-- The kinds to pick from, in order: all but those of tabs that are turned off (see Features).
function BuildKinds.names(): { string }
	local names = {}
	for _, k in BuildKinds.LIST do
		if Features.builds(k.kind) then
			table.insert(names, k.kind)
		end
	end
	return names
end
-- What its Place button is called, for a text that names it.
function BuildKinds.press(kind: string?): string
	return (string.gsub(BuildKinds.of(kind).place, "%s*%b()$", ""))
end
-- Its name in the list.
function BuildKinds.shown(kind: string): string
	return BuildKinds.of(kind).shown or kind
end
-- What a build of a track that's a bridge or a tunnel all along (or neither) is.
function BuildKinds.track(bridge: boolean?, tunnel: boolean?): any
	return BuildKinds.of(if bridge then "Rail Bridge" elseif tunnel then "Rail Tunnel" else "Railway")
end

return BuildKinds
