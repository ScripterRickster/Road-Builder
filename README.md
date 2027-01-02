<p align="center"><img src="assets/logo.png" alt="SR Road Builder logo" width="256"></p>

# Road-Builder
A Roblox plugin for auto-road generation.

This repo contains the plugin source code and releases.

Project is currently in BETA.

Made with Claude's OPUS 5.5 Max

## What it does

You click where a road goes, and Road Builder builds it, from parts, meshes or a model of your own. What's on the panel, and where:

- **Build** and **Road**: roads with up to 16 lanes each way, medians, barriers, sidewalks, driveways, bike, bus and parking lanes, speed bumps and more.
- **Build > Import City**: the streets of a real town, from OpenStreetMap.
- **Junctions**, **Bridges** and **Tunnels**: intersections, turn lanes, roundabouts and highway ramps; bridges and tunnels of many kinds.
- **Rail**: railways with level crossings, wires, signals and stations, trams in your streets, and trains that run by themselves (AI Trains).
- **Lights**: traffic lights that work, road signs, and speed cameras that catch who drives too fast.
- **Traffic**: AI cars that drive your roads, keep to lights and signs, and make way for sirens; police, ambulances and fire engines on calls; buses, and
  people on the sidewalks.
- **Land**: roads that lie well on your terrain, without grass on them.

## Install

Download `RoadBuilder.rbxmx` from the [latest release](https://github.com/ScripterRickster/Road-Builder/releases/latest)
([direct link](https://github.com/ScripterRickster/Road-Builder/releases/latest/download/RoadBuilder.rbxmx)) and put it
in your Studio Plugins folder (Plugins tab > Plugins Folder), then restart Studio. To update, replace it with the newest
release's file. If you have another copy of Road Builder installed, turn it off (Plugins tab > Manage Plugins) so you
don't get two Road Builder buttons.

The plugin tells you when a newer version is out, and gets it for you: when its panel opens (at most every 6 hours) it
asks SR Studios' website for the latest release (or GitHub, if the website doesn't answer) and, if that's newer than
your copy, a banner slides up at the bottom of the panel. Its **Download Update** button downloads the new version from
GitHub and opens a save window: there, go to your Plugins folder (on Windows, type `%LOCALAPPDATA%\Roblox\Plugins` as
the file name and press Enter), set Save as type to Roblox XML Model Files (`*.rbxmx`) and save it as
`RoadBuilder.rbxmx`, in place of your copy's file, then restart Studio (it loads plugins only as it starts). Studio may
ask whether Road Builder may reach the website (`sr-studios.onrender.com`), GitHub (`api.github.com`) and, for the
download, `release-assets.githubusercontent.com`, and write scripts (to make the new version's scripts): allow it
(Plugins tab > Manage Plugins changes it later). The banner's Details say what's new in the release (its section of
[CHANGELOG.md](CHANGELOG.md)) and hold its link, to update by hand, and its × hides it until a newer version. Nothing
but those requests is sent. Check For Updates (More > Updates) turns the checks off, and Check For Updates Now looks at
once. A copy installed from the Creator Store is kept up to date by Studio instead, and has none of this.

## Reporting issues

Found a bug, or have an idea? [Open an issue](https://github.com/ScripterRickster/Road-Builder/issues/new/choose) and
pick a form. The bug report asks for what went wrong, evidence (screenshots or a video, and any error from the Output
window: Errors must be on, More > Output Window on the panel), the steps to recreate it and your plugin
version, so it can be found and fixed quickly; the feature request asks what you'd like and why, with real-life
references (photos, videos or map links of the real thing) if your idea is based on something real.

## Versions

Each version of the plugin is published as a release named after it, and the panel's title shows which one you have:

- **V X** (the first number goes up): significant changes, as V 1.4 to V 2.
- **V 1.X** (the second number): major features, as V 1.4 to V 1.5.
- **V 1.0.X** (the third number): minor changes and fixes, as V 1.0.7 to V 1.0.8.

The version is `VERSION` in [src/Config.lua](src/Config.lua). A pull request that changes the plugin must raise it
and add a section for the new version to [CHANGELOG.md](CHANGELOG.md), saying what's new in it (its check fails
otherwise); once it's merged, [.github/workflows/release.yml](.github/workflows/release.yml) builds the plugin and
publishes the new version (tagged `v<MAJOR.MINOR.PATCH>`), its notes starting with that section, which the plugin's
update banner shows. Pull requests are built too, to check them.

## License

Road Builder is released under the SR Studios Creative Asset License (v2.1, Road Builder's own version of SR Studios'
[general license](https://sr-studios.onrender.com/license)): see [LICENSE.md](LICENSE.md) (the same text
opens [src/init.server.lua](src/init.server.lua), so it comes with every copy of the plugin). In short: the roads and
road models you build with it are yours, to use, share or sell however you like; the plugin itself can be used in any
game, free or paid, modified and shared, but not sold, and nobody besides the original plugin creator may claim it as
their own. Breaking those terms ends your right to use it and can lead to other remedies, including damages (Section 9).

For a city made with Import City (Build > Import City) one thing comes on top: where its streets lie is OpenStreetMap's data, under its own licence
([ODbL](https://www.openstreetmap.org/copyright)). It's free for games too, as long as they say where it's from: the plugin puts that in.

## The panel

Ten places stand in a column at its left: **Build, Road, Junctions, Bridges, Tunnels, Rail, Lights, Traffic, Land** and **More**. Click one and you see its pages, each
with what's set there now. Click a page to open it; the line over it leads back. Where a thing is, the panel and this text say the same way: Sidewalk Width
(Road > Sidewalks) is on the page Sidewalks, in the place Road.

- **Find A Setting**, at the top, finds every setting, button and lesson, in everyday words too. Click what it finds and you're there.
- Over Road's list lies your road as it's set now, seen from above. Click a piece of it, and the page that sets it opens; a **+** adds a sidewalk, a bike lane
  or parking. The pictures over the lists of Junctions, Bridges, Tunnels, Rail, Lights and Land work in the same way: an intersection, your bridge, your
  tunnel, your track (its **+** adds a second track, overhead wires or signals), the lights as they change, and what happens to the ground under a road.
- The bar at the bottom has **Place Road Points** and **Build Road** wherever you are, or what the open page has to be placed.
- **?**, at the top right, has a tutorial of short lessons. Each has you do one thing, step by step: it outlines what to press and sees when you've done it.
  Show Me How, at the top of a page, has those about that page. Take Where Things Are and Your First Road first, and A Road From Your Own Model to build with a
  model you've made or found.

### Turning off what you don't use

**More > What You Use** turns off the pages you don't need, or a whole place at once: never build tunnels? Turn Tunnels off, and it's gone from the column, Tunnel and
Rail Tunnel are gone from the Build list, and no road gets a tunnel by itself. What you've built stays as it is, and turned on again, everything on a page is
as you left it. **Basics Only** leaves just what a simple road needs. It's kept on your computer, not with your roads.

## A city from a map

**Build > Import City** builds the streets of a real place, all in one go, from [OpenStreetMap](https://www.openstreetmap.org), a map of the world
drawn by volunteers:

1. Find a town on openstreetmap.org, zoom in until you see single streets, copy the address and paste it in **Link Or Coordinates**.
2. Press **Get The Streets**. That asks a map server on the internet (`overpass.private.coffee`), once for each press; it's only told which place.
   Is that one busy, a second one is asked, once, where there's one we may use. **Cancel**, there while it's asked, calls it off. Nothing is asked before. **Open A Map File** (`.osm`, `.json`, `.geojson`) and **Try An Example** ask nobody.
3. The small map shows what would be built. Choose more or less of it (**Build**), then press **Build The City**. **Cancel** leaves your place as it was.
4. **What's Left Out** lists what couldn't be built and why, and what of yours stands in the way: pick one, and the camera goes there.

What's in your place already stays. Roads of yours that cross the new streets meet them; anything else that stands on one is named, not taken away.
**Ground** lays flat grass under all of it; where Ground Under Roads is on (Land > Terrain), your terrain is the ground, and no grass is laid.
**Build It Again** builds the same map with other choices, without asking the internet; **Take It Out** takes the city away. Railways and tram lines aren't
built from maps yet. **Street Furniture** (on, unless you pick Streets Only) puts up the map's trees, street lamps, benches, trash cans, fire hydrants and
bollards where the map has them, 2,000 at the most; under Road > Street Features you pick your own models for them, or place more.
**As In That Country** (on) gives a city the lines, signs and traffic lights of the country it's in: a street in London gets British lights, one in Tokyo
Japanese ones.

Every street is an ordinary road of yours afterwards. The city's folder has a note about the map and a small script that shows players one line, "© OpenStreetMap
contributors", at the bottom right of their screens: the map's makers ask for that, and for nothing else. It goes when the city goes. If you share your place
or the city, leave both in. Making a game that others play? Don't pick the street you live on.

## Trains that run by themselves

Build a railway or a tram line, put up stations, and press **Run Trains** (Rail > AI Trains), then Play. Trains stop at the stations, open their doors, let
players ride along, turn back at the end of the track and keep apart; level crossings with Working Lights And Gates on close for them.
A train with its engine at one end is turned round at the end of its line (it fades out and in again), so that it always drives engine first; **At The End Of
The Line** on Drive Back has it go back tail first instead. Pick a commuter train, a metro, a freight train, a steam train or a tram, or use your own (does it
drive backwards? Press **Turn It Round**). They find their lines by themselves; you can also make lines by clicking their stations.

Scripts of your own, on the server, can work them while the game runs. **Insert Example Script** (Rail > AI Trains) puts one in that shows how,
`TrainExample`; it's turned off until you turn it on.

```lua
local Trains = require(game.ServerScriptService.TrainDriver.Trains)

-- the station's doors open as a train stands there, say
Trains.Arrived:Connect(function(train, station)
	print("A train of " .. station.Line .. " stands at " .. station.Name)
end)
```

| Function | What it does |
| --- | --- |
| `Trains.All()` | Every train there is: its Model while a player is near it, else its number. |
| `Trains.Spawn({ Line, At })` | Brings one in on a line (its name; none: any), as near to a place (a Vector3) as it may wait. Returns it; or nil, and why, if there's no room now. |
| `Trains.Remove(train)` | Takes it away. |
| `Trains.Stop(train, seconds)`, `Trains.Go(train)` | Has it stop as soon as it can, for that long or until `Go`; `Go` has it leave a station, too. |
| `Trains.SetSpeed(train, percent)` | How fast it goes, in percent of what it would. |
| `Trains.Horn(train)` | Sounds its horn. |
| `Trains.Doors(train, open)` | Opens or shuts its doors, while it stands at a station. |
| `Trains.Riders(train)` | The players in it. |
| `Trains.CloseLine(name, closed)` | Closes a line (its trains are taken away), or opens it again. |

A train may get another Model while the game runs, as a player comes near again or as it's turned round; the one you were given still says which train you mean.

Events: `Added(train)`, `Removed(train, why)`, `Arrived(train, station)`, `Left(train, station)`, `Boarded(train, player)`, `GotOff(train, player)`,
`Hit(train, what)`; `station` is a table: `Name`, `Model`, `Line`, `Number`. The settings on that page are attributes of the script, and may change while the
game runs. A line you've made is a Configuration in Workspace > TrainLines: `Trains`, `Model`, `Cars`, `Speed`, `Dwell`, `Closed`, `Stops`. Trains of
your own go on as they are: give each of their cars the tag `Train`, and AI trains keep away from them.

## Emergency vehicles, and your players' police cars

AI police cars, ambulances and fire engines can be sent to emergencies now and then (Traffic > AI Cars, under **Emergency Vehicles**): they turn their lights on,
hurry there, stand there for a while and drive on, and the other cars pull over, with their flashers on if you like. To begin with it's off: set **Emergency Calls**, then press **Update Traffic Script (sirens too)**.
You hear no siren until you give it one: pick My Own Sound in **Siren Sound** and paste the ID of a sound.

AI cars move over for your players' vehicles too, once their siren is on, or only their emergency lights. Most are noticed by themselves, whatever kit (ELS) the car has: by a
sound that's named like a siren, by a value or attribute that is, or by lights that flash. One that stands there with its lights on they go round slowly. If yours isn't noticed,
say so in the car's own script:

```lua
local car = script.Parent -- the car: the Model its driver's seat is in
car:SetAttribute("Siren", true) -- where its siren goes on (or its lights): cars move over
car:SetAttribute("Siren", false) -- where that's off again
```

That's for a Script, which runs on the server. Set so, it counts whatever the car looks like. As long as **Find Players' Sirens** is on, a LocalScript may do it too, and so may a BoolValue
named `Siren` in the car, switched on and off. What was noticed by itself is told by the car's attribute `SirenFound` while the game runs. An AI car model whose wrong
parts flash: select the right ones and press **Mark As Siren Lights**.

## Roads and terrain

Grass coming through your road, or a road floating over a valley? Set Ground Under Roads (**Land > Terrain**): **Keep It Off The Road** cuts away
what stands over it and keeps grass off it; **Fit It To The Road** also fills the ground up to it. You choose what the ground and the slopes are made
of. **Lay Points On The Ground** makes a road follow the hills. The ground as it was comes back when you delete the road, or move it and build it
again; what you've changed there since, or made anew, stays. So does a cave's roof or a natural arch 14 studs over the road. It's off until you
turn it on, and Ctrl+Z undoes it with the road.

## How thick the lines are

Under **Road > Markings**, **Line Width** is how wide every line on a road is, in studs. **Center Line Width**, **Lane Line Width** and **Edge Line Width**
give one kind of line a width of its own; at 0 it's as wide as Line Width.

**Marking Height Above Road** is how far the lines stand over the road, never further than **Marking Thickness**. However low and thin they are, they reach
down into the road, so nothing hangs over it. The surfaces of bike lanes, bus and HOV lanes, emergency lanes and parking lie between the road and the
lines, at most three quarters as high as those: set the lines lower and a bike lane lies flatter too.

## AI traffic from your own scripts

AI traffic (Traffic > AI Traffic and Traffic > AI Cars) is driven by a script in your game, `ServerScriptService > TrafficDriver`.
Scripts of your own, on the server, can work it while the game runs. **Insert Example Script** (Traffic > AI Cars) puts one in that
shows everything below, `TrafficExample`; it's turned off until you turn it on.

```lua
local Traffic = require(game.ServerScriptService.TrafficDriver.Traffic)

-- a bus that comes in on Main Street, drives to a place and waits there for ten seconds
local bus = Traffic.Spawn({ Model = "City Bus", Road = "Main Street", To = Vector3.new(200, 0, 40) })
Traffic.Arrived:Connect(function(car, place)
	if car == bus then
		Traffic.Stop(car, 10)
	end
end)
```

`TrafficDriver` is what Script Name under Traffic > AI Traffic says. A road's name is its Own Name there, or the number it got: Road1. You may
require it before the traffic has started: the functions wait for that, up to 10 seconds. Those for one car return false if it's gone by
now. Given something wrong, a function stops your script with an error that says what it expects.

| Function | What it does |
| --- | --- |
| `Traffic.Cars()` | Every AI car on the road: a list of Models. |
| `Traffic.Spawn({ Model, Road, At, To, Route })` | Brings in a car, on top of Cars At Once, and returns its Model; or nil, and why, if there's no room for it now. Leave out what doesn't matter: `Model`, a car model's name; `Road`, a road's name: somewhere on it; `At`, a place (a Vector3): on the lane nearest to it; `To`, a place it drives to; `Route`, a route's name: it joins the vehicles there. |
| `Traffic.Remove(car)` | Takes it away. |
| `Traffic.GoTo(car, place)` | Sends it to a place, the quickest way. There it waits 5 seconds, then drives on, unless you stop it or send it on. Returns false if no way leads there. |
| `Traffic.Stop(car, seconds)` | Stops it as soon as it can (not in an intersection), for that long, or until `Traffic.Go(car)`. |
| `Traffic.Go(car)` | Lets it drive on, from a bus stop too. |
| `Traffic.SetSpeed(car, percent)` | How fast it drives, in percent of what it would. |
| `Traffic.SetSiren(car, on)` | Turns its siren on or off, whatever kind of car it is: with it on, other cars make way (unless What Others Do is Nothing). `"Lights"`: only its lights. |
| `Traffic.Call(car, place, seconds)` | Sends an emergency vehicle to a place (none: anywhere) with its siren on; there it stands with only its lights on, for that long (or as long as usual), then it drives on. Returns false, and why, if it can't. Only while Emergency Calls isn't Never. |
| `Traffic.EndCall(car)` | Ends that: it drives on like any other car. |
| `Traffic.Siren(car)` | `"Siren"`, `"Lights"` (without a siren) or nil: of an AI car, or of the Model of a player's vehicle. |
| `Traffic.CloseRoad(name, closed)` | Closes the road of that name (no cars drive in, those on it drive out), or opens it. |
| `Traffic.SetBusy(name, percent)` | How much traffic that road has, in percent of the usual. |
| `Traffic.SetLight(place, color)` | For lights your own scripts work: holds the cars at the stop lines within 15 studs of that place (`"Red"`), or lets them go (`"Green"`); `nil`: they go by the signs and lines there. Road Builder's traffic lights set this themselves: to hold those, set the attribute `Hold` of their model (the top of the script in it says how). |
| `Traffic.Lane(place)` | The lane nearest to that place, within 100 studs: `{ Road, Position, Direction, SpeedLimit }` (in studs a second), or nil. |

| Event | When it fires |
| --- | --- |
| `Traffic.CarAdded(car)` | A car has come in. |
| `Traffic.CarRemoved(car, why)` | It's gone: `"End"` (its road ends there), `"Far"` (from every player), `"Stuck"` (it stood too long, or a vehicle left on the road has held it up for a minute), `"Fewer"` (there are to be fewer cars), `"Removed"` (by a script), `"Crashed"`, ... |
| `Traffic.Arrived(car, place)` | It has got to where it was sent. |
| `Traffic.StoppedAt(car, stop)`, `Traffic.LeftStop(car, stop)` | A vehicle on a route stands at one of its stops, or drives on. `stop` is a table: `Route` (its name), `Number`, `Name`, `Position`, `Model` (the bus stop, if it's one). |
| `Traffic.Crashed(car, by)` | Something has hit it hard (with Stop After A Crash on, and Cars Move By: Physics). |
| `Traffic.CallStarted(car, place)` | An emergency vehicle has turned its siren on and drives there (nil: nowhere in particular). |
| `Traffic.CallEnded(car, place, why)` | That's over: `"Arrived"`, `"Given Up"` (it didn't get there in time), `"Stopped"` (by a script) or `"Gone"`. |

Attributes say the rest. Those of the script, a road, a stop node, a car on the road and a route may be changed while the game runs,
and count at once; so may a car model's, for the cars that come in from then on. Which of its parts are lamps is read as the game
starts, and a sign's attributes as the traffic nodes are made in Studio.

| On | Attributes |
| --- | --- |
| The script | Its settings: `Enabled`, `MaxCars`, `SpeedPercent`, `Gap`, `StopForPlayers`, `StopForVehicles`, `MoveBy`, `CarsFolder`, `Acceleration`, `Braking`, `HideNodes`, `ComeIn`, `NearPlayers`, `LaneChanges`, `TurnOnRed`, `Sirens`, `TurnSignals`, `Headlights`, `Honking`, `HornSound`, `Crashes`, `MaxPeople`, `PeopleSpeed`, `PeopleFolder`, `Calls`, `SirenSound`, `SirenSoundId`, `SirenVolume`, `SirenLights`, `SirenHeadlights`, `Flashers`, `FindSirens` (the top of the script says what each is). |
| A vehicle that isn't the script's (a player's car, driven or parked) | `TrafficIgnore` = `true`: AI cars take no notice of it, nor of who sits in it. `TrafficVehicle` = `true`: they take it for a vehicle though it has no `VehicleSeat` and nobody sits in it. Both on the `Model`; set or taken off while the game runs, either counts within five seconds (`TrafficVehicle` then only on a model right in Workspace or in a folder there). A trailer that's welded, hinged or roped to a vehicle needs neither: it goes with that. |
| A road's folder, in Workspace > TrafficNodes | `Busy` (percent; none: 100), `Allow` (`"Everyone"`, `"No Long Vehicles"`, `"Buses And Taxis"`, `"Emergency Only"`), `Closed`. |
| A stop node (its `Kind` is `"Stop"`: the last before an intersection) | `Stop`: true, cars wait there; false, they drive on; none, they go by the lights and signs there. `NoTurnOnRed`: true, nobody turns there at a red light (No Turn On Red, Junctions > Intersections). `BikesGo`: true while bikes have green and those cars don't, so nobody turns there at a red light either, nor walks across without a signal for people that says so (Road Builder's traffic lights set it). |
| A car model, in ServerStorage > TrafficCars | `Kind` (`"Car"`, `"Truck"`, `"Bus"`, `"Taxi"`, `"Emergency"`), `Share` (how common, in percent), `SpeedPercent`, `Style` (`"Normal"`, `"Calm"`, `"Aggressive"`), `Siren`, `CallShare` (how often it's called, in percent of the others); on a part of it, `CarLamp` (`"LeftSignal"`, `"RightSignal"`, `"Brake"`, `"Head"`, `"Hazard"`, `"Siren"`) says which lamp that is, if its name doesn't. |
| A car on the road | To read: `Road` (its name), `Speed` (studs a second), `Kind`, `Route`. To set: `Siren`. |
| A player's car | `Siren` = true, on the model the player sits in (or the tag `Siren` on any model): AI cars make way for it. `"Lights"`: only its lights are on, which counts the same. `false`: neither is, whatever it looks like. To read: `SirenFound`, what was noticed by itself, and by what. |
| Where emergency vehicles go | The tag `EmergencyCall` on parts or models, where you want them to: they're called there, not just anywhere. |
| A traffic light you've connected | It has a Configuration named `TrafficLink` in it, one for each direction it has lamps for. In a game the attribute `Shows` of that says what cars take the light for: `"Red"`, `"Yellow"`, `"Green"`, `"None"` or `"Out Of Order"` (it has stayed red for four minutes with cars waiting: they drive on till it changes). Cars go by its lamps, or by an attribute or value in it named `State`, `Status`, `Signal`, `Color` or `Current` that says red, yellow or green (not in a model with lamps for several directions). |
| A model used as a sign | `RoadBuilderOwnSign` (`"Stop Sign"`, `"Yield Sign"`, `"Speed Limit Sign"`), `SignSpeedLimit`. |
| A speed camera (Lights > Speed Cameras) | `SpeedLimit`, `Grace`, `StudsPerUnit`, `Fine`, `FineFrom`, `AICars`, `BothWays`, `Working`. To read: `CountCaught`, `LastSpeed`. Its event `Caught` (a `BindableEvent`) gives player (`nil`: an AI car), vehicle, speed, limit and fine. |
| A route, in Workspace > TrafficRoutes | `Vehicles`, `Model`, `Dwell` (seconds at each stop), `Loop`, `Stops`. |

## What players don't see

What's only there for building isn't seen in a game: placed and saved points, traffic nodes, walking paths, the labels on examples, and the lines pages draw in
the viewport. In a game you start from Studio, Road Builder sees to that. In your published game a small script does, `HideRoadPoints` in ServerScriptService:
it's put in with saved points, traffic nodes and walking paths, for which Studio asks, the first time, whether Road Builder may write scripts, and with placed
points once that's allowed. Turn it off (`Enabled`) to see them there. Your place itself stays as it is. Traffic nodes and walking paths go by the traffic
script's own `HideNodes` where you have that.

## Layout

The plugin is one Script with ModuleScripts under it, kept as files in `src/`: `init.server.lua` is the Script, and
every other file a ModuleScript child of it, named after the file. How to use the plugin is described at the top of
[src/init.server.lua](src/init.server.lua).

| Module | What it holds |
| --- | --- |
| `init.server.lua` | The plugin's main Script: the license, the documentation, then every module required in order, then the panel. |
| `PluginRef` | The running Plugin object, for the modules that use it (only the main script gets the `plugin` global). |
| `Config` | Services, constants, option lists, the plugin's version (`VERSION`) and toolbar icon, the default settings (`DEFAULTS`), the panel's settings (`S`), the tuning values (`Tuning`, see below), how high and how deep everything lying on a road goes (`layers`), and what puts the settings back however a build ends (`during`). |
| `Marks` | What's only there for building and never seen in a game: what pages draw over the viewport (`folder`, `show`: none where a game runs), and what hides placed and saved points, traffic nodes and walking paths there (`hider` puts in the script that does it in a published game). |
| `Features` | The pages one uses, and those turned off (More > What You Use): what each adds to the Build list, which of its switches go off with it and come back (`LIST`), what's about it on other pages (`ELSEWHERE`); whether one is on (`on`), or a kind can be picked (`builds`); turning them off and on (`set`, `only`), and keeping their switches off after many settings are set at once (`hold`). |
| `Mirror` | Drive On: Left (right-hand drive): a network whose traffic keeps left built as the mirror image of one keeping right (mirroring points, frames, settings' sides and built models, `Mirror.tree`; templates of your own mirrored first, `Mirror.across`; the world raycast as the mirrored build sees it). |
| `CustomMaterials` | Custom materials (MaterialVariants) for any Material setting: the `Materials` table. |
| `CurveFit` | Spline sampling of the waypoints and fitting it with the fewest chords (`fitPath`). |
| `Banking` | Banked Curves: how far a Generated road leans into each of its bends, where it eases in and out and where it lies level (`bankPath`: also a road's rise to the railway tracks crossing it), and how it leans at any point while it's built, for what lies along it to lean with it (`over`, `slopeAt`, `frame`, `up`). |
| `OffsetPath` | Piece faces and heights, and `offsetPath` (lines to either side of a road's centerline). |
| `Emit` | Strips, wedges, triangles and lines (solid, dashed) laid along a polyline; and low lines and surfaces brought clear of folds in the road (`settle`). |
| `Barrier` | Barriers along a line (`emitBarrier`), and a guardrail's end treatments where it stops. |
| `Path` | The path a road follows through its waypoints (`computePath`). |
| `Driveways` | Driveway entrances: the stretches of its sidewalk a road keeps as ways in for cars, from a point A to a point B along it. Finding them along the road about to be built (`placed`), fitting each between the sidewalk's other openings and opening what stands along that side for it (`open`), building one (`lay`), and what to say of those left out or made narrower (`explain`). |
| `Lanes` | A Generated road's cross-section: lane layout, edge and marking lines, sidewalks, emergency lanes, bike lanes (one-way or two-way) and their buffers, parking lanes (their stalls laid out: `stallLayout`), transit and HOV lanes (one of a way's lanes kept, with a line of its own: `reservedLanes`) and the letters of their words; and how wide each kind of line is (`lineWidth`). |
| `Street` | What's placed along a road (speed bumps, crosswalks, manholes, storm drains, street furniture, and which of its ends have a cul-de-sac): what a road keeps of each, finding them along the road about to be built and those it has all along it (`placed`), fitting them in and opening its lines, paint, stalls, median and curb for them (`open`), and why any has no room. |
| `RoadSurface` | A Generated road's surface pieces (`roadSurface`). |
| `Platform` | The platform under a road. |
| `RingPaving` | Roundabouts: the `Ring` table and paving a ring. |
| `BuildGenerated` | Builds a Generated road (`buildGenerated`): its surface, lines, emergency, bike and parking lanes (their stalls), transit and HOV lanes (paint, words, diamonds, separators), sidewalks, median, barriers and platform. |
| `StreetParts` | Building what's placed along a road (`lay`): bumps, crosswalks, covers and drains, lying on its surface round bends, up slopes and where it's banked; street furniture upright on its sidewalk or the ground beside it. |
| `Furniture` | Street furniture (lamps, trees, benches, trash cans, fire hydrants, bollards): what each looks like, or a model of your own in its place (`build`), the signs, traffic lights and stops beside a road it keeps clear of and doesn't hide from drivers and walkers (`held`, `mind`, `hindered`) and makes way for (`makeWay`; `back`: once that's gone), following the ground (`settle`), and a city's away from its streets (`scatter`). |
| `Templates` | The built-in template presets, the templates in use, and the models of your own each road keeps to (`keepOwn`). |
| `TemplateAnalysis` | Analyzing a template Model into what is swept along a road, a barrier's line, a bridge, a tunnel or a track, whichever way it was made: in Models in it, turned, in pieces, with something that sticks out. |
| `PieceTemplates` | Barrier, sidewalk and platform templates. |
| `TemplateRoads` | Model Template roads (the `TemplateRoad` table, `buildFromTemplate`). |
| `Unions` | What each part of what's built is to be built from, by its kind of piece, by where it stands (beside a track, at a crossing, on a banked curve) and by what has to stay as it is: what moves, lights up or is your own (`Materials.KINDS`, `Materials.classes`); merging plain parts into unions (`Materials.unionModel`, `Materials.unionFilter`), or a Model Template road's with Union Parts; and MeshPart bricks (`Materials.bricks`). |
| `Colliders` | The parts a road's meshes leave underneath to collide (Generated Mesh Collision: Invisible Parts) made fewer where nothing they collide with changes: a bend's wedges run over by the pieces either side, a sidewalk's tiles made one slab (`Colliders.simplify`). |
| `GeneratedMeshes` | Generated Mesh: a road's, a track's, a tram line's or a stop's kinds of piece made into meshes, uploaded and put in as MeshParts (`convertBuilt`, `convertModel`), and the warning shown before it's used. Faces hidden inside other parts are left out and faces lying in one plane merged, so a mesh has far fewer triangles than its parts, the same shape (`coverOf`, `simplify`); a road made into meshes is laid level where its pieces overlap at bends, so its surface shows no steps (`RoadSurface`, `Config.LIFT_ATTRIBUTE`). |
| `Tidy` | A Generated road just built, less the parts that change nothing: its own pieces lying wholly inside another solid part of it taken out (`Tidy.model`). |
| `MarkingTexture` | Markings As: Texture (baking and uploading the marking image; one asked for that Studio or Roblox refused made at the next build: `makeOwed`). |
| `Sources` | The Part / MeshPart templates pieces are cloned from (`prepareSources`), custom meshes. |
| `Stands` | What stands on the ground by a road or track, or under it (its bridge's piers and towers, its masts and signals): kept with it whatever it's built from, and whether one is in the way of a surface (its added lanes and rounded corners too) or of another. |
| `RoadData` | Stored roads (`readRoad`, `writeRoad`, `storedRoads`), `withSettings` (and `breathe`: a frame for Studio in the middle of building with a road's settings, the panel's put back for it), and `rebuildSelected` (the selected roads rebuilt with their settings changed: the Apply buttons on the pages; or as they are: the Build page's Rebuild Selected Roads (their own settings); all of them selected again). Railway tracks are kept the same way, apart from the roads (`storedTracks`), and `selectedCrossings` finds the level crossings selected. |
| `Roundabouts` | A roundabout's size, shape, fitting, entry markings and island. |
| `RoadContext` | A built road's context (`roadContext`) for ramps and intersections, and which of two roads shapes the corners where they meet (`TemplateRoad.shaper`). |
| `CulDeSac` | Cul-de-sacs: the circle round a road's end, built as a roundabout's ring that belongs to the road (`rings`). |
| `PlanGeometry` | Plan geometry (the `Plan2` table). |
| `RampGeometry`, `Ramps` | Highway ramps: where they meet roads, planning (`rampPlan`) and building (`emitRamp`). |
| `Junctions`, `Approaches`, `TurnSlots`, `RoadJoins` | Intersections: where roads meet, their approaches, turn lanes kept with their junction, a road's junctions (`roadJoins`): two roads whose middle lines meet at Min Intersection Angle or more make one wherever they cross, a side that a bend makes flatter swung in (`swing`); roads that stop at another at one spot, or so close by one another that their crosswalks across it would lie on each other, are one of them. |
| `Stretches`, `SlipLanes`, `Corners` | Intersections: stretches between junctions, slip lanes and islands, corners (`emitCorner`). |
| `JunctionLegs` | A Generated road where others meet it: its legs either side of each junction, where its crosswalks and stop lines lie, and what that opens in its edges, lines, sidewalks and median (`lay`). |
| `TurnLanes` | The turn lanes before an intersection: where they lie, the lines between them and their arrows (`new`). |
| `BuildJoined` | Builds a Generated road where it meets other roads (`buildJoined`). |
| `TemplateJoined` | Template roads at intersections (`TemplateRoad.build`) and `buildRoadModel`. |
| `Connections` | Roads joined end to end (the `Connect` table), and the road there that a new one takes the place of (`takeOver`). |
| `Bridges` | The bridge under (and over) a Generated road (`Bridges.build`): where it runs (all along a road built as a bridge, or with Auto Bridges wherever it runs high over the ground, by raycast), and its structure by type: beam, truss, arch, viaduct, suspension (two towers or one, self-anchored; Portal, Art Deco or X-Braced towers; upright or inclined hangers), cable-stayed (H-Frame, A-Frame, Inverted Y, Diamond, Single Mast or Twin Masts pylons, 1 to 8 of them), cantilever, or a custom bridge model; nothing over the road lower than Clearance Over Road; piers, towers and abutments down to the ground, clear of whatever runs or stands under it (how many had no clear place: `stats.blocked`); the road's sidewalks, bike and emergency lanes carried over it on a deck all across it (box girders and I-beams hung from a slab of their own under a road without a platform); cables and hangers as ropes (RopeConstraints, Cables As: the default, no part each) or cylinder parts. |
| `Ground` | The ground under and beside roads and tracks (Land > Terrain): what a build does with it (`take`, `prepare`, `apply`), what the status says of it (`describe`), putting it back (`restore`), also when a road is deleted by hand (`watch`). |
| `GroundShape` | How the ground has to lie for a road: its upper faces (`plates`), and from those how high the ground may be, or has to be, at every spot round it (`wants`). |
| `GroundCells` | Reading and writing terrain by pages of 32 x 32 columns, and making what's wanted of it into cells (`compose`, `occupancy`); which columns have other ground by now (`marks`, `anew`). |
| `GroundBook` | The ground as it was before any road, kept in ServerStorage > RoadBuilderGround: every changed cell, and what each road wants there; the height without a road's own bank (`heightWithout`); where the user has made other ground since, and nothing old comes back (`anew`); throwing it away (`forget`). |
| `GroundLine` | Points laid on the ground: a line that follows it, evened out, and never steeper than asked. |
| `Tunnels` | The tunnel round a Generated road: where it runs (`Tunnels.plan`: all along a road built as a tunnel, or with Auto Tunnels wherever terrain or parts lie at least Min Cover over its roof, by voxel reads and part queries, a cut with sloping sides where something only stands in the way), the road's sidewalks opened for raised walkways (`Tunnels.openSidewalks`), its structure by type (`Tunnels.build`): box, arch (a double arch round a middle wall), horseshoe, circular, gallery, rock (unlined) or a custom tunnel model, fitted round the road for Tunnel Clearance, with walkways and railings, pillars or a wall down the middle, portals (headwall, hood, bevelled), lights (SurfaceLights optional), jet fans and wall tiles, each part named by its role (names are settings); and what's cleared out of its way: terrain carved (`Tunnels.apply`), parts in the way cut out by solid modeling (`Tunnels.prepare`, outside the undo recording: `GeometryService:SubtractAsync`, or `BasePart:SubtractAsync` where that fails; one part cut once for every road built with it; a part that can't be cut removed where it reaches into a tunnel) or removed. |
| `Joints` | Where two roads joined end to end meet on a bridge (one pier for both) or in a tunnel (no portals). |
| `JoinHeights` | Where a road stops at another that lies higher or lower: how it comes to that one's height and back to its own (`new`: `lay`, `lifts`, `changed`), worked out before anything is laid on it, so that other intersections and ramps close by lie on the road as it's built. |
| `BankLevels` | Where a banked road stays level (`BankLevels.new`): where it meets other roads, where ramps leave or join it, where it carries on into another road, through tunnels and over bridges other than plain girders. |
| `OwnModels` | Models of your own for what's built at stops, along tracks, at level crossings, and for traffic lights and road signs: the ones the place has (ServerStorage > RoadBuilderModels), taking one in, turning and removing it, how one is laid out (`of`), and putting one in the place: standing (`stand`) or swept (`sweep`). |
| `OwnTrack` | Track laid with a model of your own: its rails, bed and sleepers told apart, its layout taken from them, and laying it. |
| `OwnGear` | Models of your own beside tracks and at crossings: masts, signals and their lamps and arms, buffer stops, crossing signs, gates. |
| `Rails` | Railway tracks: how one is laid out across by its Track Bed (`layout`), its path (`trackContext`), and what it's built of (`build`): rails, sleepers and the bed under them. |
| `OwnStops` | Models of your own at stops: how big they are, whole stops, platforms, roofs and station buildings. |
| `RailWorks` | A railway track's bridges and tunnels: the road ones (`Bridges`, `Tunnels`), built as for a road as wide as its bed, all along a Rail Bridge or Rail Tunnel or where Auto Bridges and Auto Tunnels put them; and where a banked track lies level for them. |
| `Switches` | Railway tracks joined to one another: going on from another's end (or a tram line's), or branching off its side by a switch (blades, frog, wing and check rails, longer sleepers), the branch keeping the other's height till they've parted (`new`); what a track being built joins, and what moves with it (`settle`); where a click by one puts a point (`snap`). |
| `Wires` | Overhead wires along a path (`build`): contact and messenger wires, droppers, and what holds them: masts beside or between the tracks, beams over them, hangers from a tunnel's roof or a low bridge; as ropes or parts. |
| `Trackside` | What stands beside a railway track where it's turned on: overhead wires, signals in five looks, buffer stops; and where there's room for it (`site`): off roads and other tracks, clear of what stands by those, and out from under a deck it would reach up into. |
| `SignalScript` | The script that works a railway's signals in a game, as text, and putting it in. |
| `Crossings` | Level crossings: where a track crosses a Generated road on its level and why one can't be there (`new`), how the road rises to the rails (`humps`, for `Banking`), what along the road opens for them (`openings`), the paving round the rails (`onTrack`), the sidewalks over them (`onRoad`), and where gates stand and how far their arms reach (`gates`). |
| `CrossingScript` | The script that works a level crossing's lights and gates in a game, as text, and putting it in (`install`). |
| `CrossingGear` | What a level crossing has besides its paving, where it's turned on: signs, flashing lights and gates in four countries' styles, stop lines, approach markings, a yellow box and tactile paving; and where its signs and gates stand, for a bridge's piers and street furniture to keep off (`stands`). |
| `LaneEnds` | Wide paint along a road (bike, transit, HOV and emergency lanes, parking) brought right up to a level crossing's paving, cut along it however slanted the track lies; and barriers and posts kept out from under its gates (`forGates`, `underGate`). |
| `AddOns` | What's laid along built roads and tracks, each a record of its own: tram lines, stops, traffic lights and road signs (`read`, `write`, `stored`), and which of them lie on what (`dependents`). |
| `TramRoutes` | Where a tram line runs along the built roads: the way from each of its points to the next (`route`), its lanes, clear of what stands between them (`lane`), and each track's own line, turning as wide as stays on the pavement (`lines`). |
| `Trams` | Tram lines as built: rails and grooves flush in whatever surface is there, their paving, and their wires, on poles beside the street or held off a bridge's side. |
| `StopSites` | Where a station, a tram stop or a bus stop can stand, or why it can't, looked at on what's built; and what a station means for its track (where it lies level, where nothing else stands). |
| `StopParts` | What stands on a stop: shelters, benches, lamps, name boards, signs, railings. |
| `Stops` | Stations, tram stops and bus stops as built (`build`): platforms with their walls or columns, ramps, stairs and edges, a canopy, their furniture placed clear of one another, a bus stop's box on the road. |
| `StopSamples` | A stop or a tram line on a sample street or track alone, for the previews and the example models. |
| `JunctionSites` | The intersections there are, as what stands at them needs to know them: every way in, where its lanes stop and which way each goes, its bike lanes, and where the edges of the pavement lie (`all`, `at`). |
| `TrafficLights` | The traffic lights of an intersection as built (`build`): what they hang from, a light for each lane or way in, pedestrian signals, bike signals, and the plan they change by. |
| `LightParts` | What traffic lights are made of: SR Studios' own models (see `LightModels`) or plain parts: poles, arms and cables, the lights and arrow lights, pedestrian signals and their push buttons, bike signals, signs with the roads' names and the control box; your own models in place of them. |
| `LightWarnings` | The warning signs on the way to traffic lights: where they stand, how far ahead of the stop lines (`plan`), and each one in four countries' styles, with a light that flashes while those are red (`build`). |
| `LightModels` | The pieces of SR Studios' own traffic light system (lights, arrows, bike and pedestrian signals, warning sign, control box, street name sign, the pole's parts): Studio makes them of a model file kept as text, once a session (`ready`), each laid out as a model of your own is (`get`), and why there are none where that can't be (`why`). |
| `SignalStyles` | The looks traffic lights have around the world (`NAMES`, in the menu's order; `of`): each one's lamps and their colors, board, visors, poles, and signals for people and bikes, which `LightParts` builds. |
| `LightModelData` | That model file as text; written by a tool, never by hand. |
| `CameraParts` | What a speed camera is made of (`build`) and the sign that warns of it (`ahead`): SR Studios' own, made by Studio of a model file kept as text (`ready`), or a few plain parts, as is any piece of theirs that can't be had (`why`). |
| `CameraModelData` | The speed camera's model file as text; written by the same tool as `LightModelData`. |
| `LightScript` | The script that works an intersection's traffic lights in a game, as text, and putting it in (`install`). |
| `Signs` | Road signs as built (`build`), beside a road or by a stop line: stop, yield, speed limit, speed reminder, do not enter and one way signs, in four countries' styles; and speed cameras, which go by their road's speed limit (`limits`). |
| `SignParts` | What a road sign is made of: its post and each kind's plate, lettering, display, warning lights and solar panel, in each country's style. |
| `SignScript` | The script that works a speed reminder sign in a game, as text, and putting it in (`install`). |
| `CameraScript` | The script that works a speed camera in a game, as text, and putting it in with its event `Caught` (`install`). |
| `RoadsideSamples` | Traffic lights at a sample crossroads (with bike lanes, where they have bike signals), or a sign beside a sample road, for the previews and the example models. |
| `AddOnBuild` | Building a tram line, a stop, traffic lights (`light`, `lights`) or road signs (`sign`, `signs`) and putting it in the place, and laying again whatever lies on roads or tracks just built again (`follow`), in the same undo step; their meshes made once that's done, and joined to it (`several`, `made`). |
| `TrafficLines` | Lines for traffic to drive along: down the middle of a lane wherever it moves over (`lane`), round from one lane into another (`bend`), and where nodes go on one, closer together in bends (`sample`). |
| `TrafficGraph` | Traffic, as worked out from the stored roads alone (`new`): which lanes there are, and which leads into which, through intersections, roundabouts, ramps and joined roads; and what each intersection is like for what stands there (`sites`, see `JunctionSites`). |
| `Traffic` | The traffic nodes as built along those lanes, Parts or Attachments: their names, links and arrows (`make`), finding them (`found`), making them again as roads change (`follow`), what a road has of its own (`give`), and taking them away (`remove`). |
| `TrafficScript` | The script that drives cars along the nodes in a game, as text, and putting it in (`add`), its settings as attributes (`Config.TRAFFIC.DRIVER`). Its parts are ModuleScripts in it, each from one of the `Driver...` modules: its name and its text. |
| `DriverRoads`, `DriverCars`, `DriverVehicles`, `DriverRules`, `DriverMotion`, `DriverSpawner` | What that script can't do without: the nodes joined into ways; the cars, and which way each goes; the car models, and what each is like; who goes first where ways meet, and at lights and signs; how a car drives on; where cars come in, and when they go. |
| `DriverSignals`, `DriverLamps`, `DriverLanes`, `DriverSirens`, `DriverSigns`, `DriverCalls`, `DriverRoutes`, `DriverReactions`, `DriverPeople`, `DriverBikes`, `DriverOthers` | What it does besides once that's asked for (Traffic > AI Cars): traffic lights that aren't Road Builder's, and turning on red; turn signals, brake lights and headlights; lane changes; emergency vehicles, and making way for them; whose siren is on among players' vehicles; AI ones that are called somewhere; routes, and the way from anywhere to anywhere; honking and crashes; people walking; letting players on bikes go first where the traffic lights have bike signals; and, unless it's turned off, taking vehicles that aren't its own (players' cars, driven or parked) for the cars they are. |
| `DriverTraffic` | What a game's own scripts `require`: its functions and events (see AI traffic from your own scripts, above). |
| `TrafficCars` | The models that script makes its cars from: their folder, taking in your own (`use`), and the example cars (`example`). |
| `TrainPaths` | The tracks as paths for AI trains: one for each stretch of track from a switch, or an end, to the next (`make`, `follow`, `found`), worked out from the railways and tram lines there are (`join`); what's kept of each is said there. |
| `TrainModels` | The models trains are made of: their folder, the trains that come with the plugin (`example`), taking in your own (`use`), finding which end is its front by what's in it; turning one round (`turn`). |
| `TrainLines` | Lines for AI trains, made by clicking their stops (`click`, `finish`) and kept in Workspace > TrainLines. |
| `RunTracks`, `RunLines`, `RunRules`, `RunMotion`, `RunStations`, `RunBodies` | What the script that runs trains can't do without: the tracks as laid down; the lines, and which trains run on them; which train may go; how one drives; stations, doors, turning back and being turned round; the cars as they're seen, and who rides in them. |
| `RunLook`, `RunCrossings`, `RunStreet`, `RunTrains` | What it does besides: lamps, horn and sounds; the gates of level crossings; what's on the track, and trams among AI cars; what a game's own scripts `require`. |
| `RiderScript` | The players' part of it: carries whoever jumps in a moving car along, slides the doors. |
| `TrainScript` | The script that runs trains in a game, as text, and putting it in (`add`), its settings as attributes (`Config.TRAINS.DRIVER`). Its header says what its parts share. |
| `TrainExample` | The example script for a game's own, with trains. |
| `CarModels` | What each car model is like: its kind, how common and how fast it is, how it drives, how often it's called (`apply`, `read`); turning one round (`turn`); lamps for those without (`lamps`); which of its parts are a siren's lights (`mark`); more example cars (`examples`). |
| `LightLinks` | Traffic lights that aren't Road Builder's, connected to the lanes they hold (`connect`, `connectAll`, and `click` to change which), those for bikes left out, and the lines showing those lanes. |
| `OwnSigns` | Models of your own that AI cars take for stop, yield or speed limit signs (`use`, `drop`, `stored`). |
| `Routes` | Routes that vehicles drive from stop to stop, made by clicking the stops (`click`, `finish`) and kept in Workspace > TrafficRoutes; and the example script for a game's own (`script`). |
| `WalkGraph`, `Walks` | Walking paths: where people can walk, along the sidewalks and over the crosswalks, and those paths as laid in the place (`make`), again as roads change (`follow`). |
| `PeopleModels` | The models of the people who walk there: their folder, taking in your own (`use`), and the example people (`examples`). |
| `BankFill` | The wall under a banked road's raised side (`emitFill`), taken out where a bridge carries the road (`clearFill`). |
| `Network` | Building roads among the stored ones (`buildNetwork`), keeping left as the mirror image of keeping right (see `Mirror`); whatever has masts, signals or piers in a new one's way built again with it (see `Stands`). |
| `NoJoins` | Where roads meet with no intersection laid out (too shallow an angle, or one bending round beside the other): said first in the status, and marked in the 3D view for a while. |
| `RampChecks` | Checking a ramp's points as they're placed: whether it can be built so, what to do where it can't (`straight`), and whether it goes against the cars by the edge it's at (`against`). |
| `LaneArrows` | Lane Arrows On Points: which lanes the bars of placed points show an arrow on, and what a bar takes to show them (`update`). |
| `PlacedPoints` | Placed and saved road points (`SavedPoints`), and Lay Points On The Ground (`layOnGround`). |
| `Examples` | Example templates, barriers, bridges and roads (the `PanelParts` table). |
| `ModelExamples` | The example models of Your Own Models: each built-in piece as a labelled model to change (`make`, `insert`). |
| `SamplePreview` | The panel's 3D preview windows: a sample built with the panel's settings (or a choice or template pointed at), apart from the Workspace, in a view you turn and zoom; kept up to date as the settings change. |
| `PreviewText` | What signs and displays say, drawn as thin blocks in the preview windows, which don't show the lettering itself (`draw`). |
| `BankPreview` | The Banking Preview window (a `SamplePreview`): a sample road round a curve, banked as set. |
| `RailPreview` | The Rail Preview window (a `SamplePreview`): a short piece of railway track, with its wires, signals and buffer stops where they're on. |
| `CrossingPreview` | The Level Crossing Preview window (a `SamplePreview`): a track crossing a road. |
| `StopPreview` | The Station, Tram Stop, Bus Stop and Tram Preview windows (each a `SamplePreview`): one beside a short track or street, as set. |
| `DrivewayPreview` | The Driveway Preview window (a `SamplePreview`): a sample road 110 studs long with a driveway through its right sidewalk. |
| `GroundPreview` | The Terrain Preview window (a `SamplePreview`): a short road across a hillside, its ground made of blocks as the settings shape it. |
| `StreetPreview` | The Speed Bump, Crosswalk, Manhole, Storm Drain, Cul-De-Sac and Street Furniture Preview windows (each a `SamplePreview`). |
| `LightPreview` | The Traffic Light Preview window (a `SamplePreview`): a crossroads, two lanes each way and a turn lane on one road, a lane each way on the other, with traffic lights as set, and the signals and warning signs that are on (the first road has green, the other red, in the colors of the country they're of); seen from where those, or the choice pointed at, show best. |
| `SignPreview` | The Road Sign Preview window (a `SamplePreview`): the kind of sign picked, close up beside a short piece of road. |
| `TrainPreview` | The Train Preview window: the train picked, by a platform. |
| `BridgePreview` | The Bridge Preview window (a `SamplePreview`): a sample bridge, 400 studs long and 40 over the ground. |
| `TunnelPreview` | The Tunnel Preview window (a `SamplePreview`): a sample tunnel, a straight road 120 studs long that's a tunnel all along. |
| `GuardrailPreview` | The Guardrail Preview window (a `SamplePreview`): a sample guardrail along the edge of a short road, its ends open. |
| `BarrierPreview` | The Barrier Preview window (a `SamplePreview`): a sample two-way road 60 studs long with its edge and median barriers. |
| `MarkingsPreview` | The Markings Preview window (a `SamplePreview`): a sample road 120 studs long with its lines (center line, lane lines). |
| `MedianPreview` | The Median Preview window (a `SamplePreview`): a sample two-way road 160 studs long with its median, a street crossing its middle (how the median ends at the crosswalks). |
| `ParkingPreview` | The Parking Preview window (a `SamplePreview`): a sample road 200 studs long with its parking lanes (one on its right where none is set), a street crossing its middle (how the stalls stop short of the crosswalks). |
| `LanePreview` | The Transit / HOV Preview window (a `SamplePreview`): a sample road 280 studs long with its transit and HOV lanes (where none is set, one on its right of the kind a choice pointed at is of, else a transit lane), a street crossing its middle (how they end at the crosswalks, a transit lane's line dashed before them). |
| `BridgeTab` | The panel's Bridges page: bridge type and settings, the Bridge Preview, bridge templates (built-in, your own, custom models) and the buttons for built roads. |
| `TunnelTab` | The panel's Tunnels page: tunnel type, Auto Tunnels and what's cleared, the Tunnel Preview, tunnel templates (built-in, your own, custom models), the buttons for built roads, the tunnel's settings and its part names. |
| `Finder` | Find A Setting, the field over the pages: every setting, button and section on them, what their lists have to pick from (templates too) and the tutorial's lessons, found by the beginnings of words, everyday words and small slips too (`search`), read off the pages as they're laid out when the field is clicked; and going to one: its page opened (turned on again if it's off), its row in sight and outlined (`go`). |
| `Places` | How one gets about in the panel: the column of places with their icons (`LIST`: which pages each has), the list of what's in the open one with what each page is set to, the line over a page that leads back, one part of a page alone, what's changed most as rows on top of a list (`often`: the rows of the pages themselves, there while just the list stands), the bar at the bottom (Place, Build, Preview, for what the page or the place is about: see `P.bar`; or a page's own two main buttons: `bar`, Import City's next step: gray, with why, while one can't be pressed; over it the open page's Apply for what's selected: `TAKES`), the list beside the page from 440 px on, room for the picture over a place's list (`STRIPS`): the road (`RoadStrip`), an intersection (`JunctionStrip`), a bridge (`BridgeStrip`), a tunnel (`TunnelStrip`), the track (`RailStrip`), the lights as they change (`LightStrip`), the ground under a road (`LandStrip`); `tabs.show(page, part)`, the one way in; and What You Use, which turns pages and whole places off (`using`). |
| `Sections` | The panel's sections and the groups in them, folding away under their headings (`add`), Collapse All, what's folded kept, a few of what's rarely set that come folded (`shut`, `COMES`), and opening what the tutorial points at (`reveal`). |
| `ModelFields` | The Your Own Models section of the rail pages, Traffic Lights and Road Signs. |
| `SettingTemplates` | The templates of settings on the rail pages, driveways' on Sidewalks, and those of Terrain, Street Features, Traffic Lights, Road Signs and AI Cars: the built-in ones, and yours saved with the plugin. Traffic lights have one for each of 33 countries, which cities from a map go by too (`countryLights`). |
| `AllTemplates` | The page Templates, under Build: every kind's templates in one place, your own first, each with its Apply; Save As Template for any kind; the built-in ones, kind by kind. It has none of its own: it finds the sections titled "... Templates" on the other pages and presses their buttons, so a new kind is on it by itself. |
| `PieceFields` | Part, Union Or Mesh (under More): a row for every kind of piece saying what it's made of (`KINDS`), Set All To, Apply Piece Settings for roads, tracks and what's laid along them, the window with the Generated Meshes warning, and a mesh of your own for the road. |
| `RailTab` | The panel's Rails, Level Crossings and Wires / Signals pages: the track's settings, the crossings' and what stands beside it, their previews, and the buttons for built tracks, or one crossing alone. |
| `AddOnTab` | The panel's Trams and Stations / Stops pages: their settings and previews, and the buttons laying tracks along whole roads and giving built lines and stops the panel's settings. |
| `DrivewayTab` | The Sidewalks page's driveways: their settings, preview and templates, placing them by two clicks on a sidewalk (what lies between marked meanwhile), picking a built one, and giving those selected the panel's settings or taking them out. |
| `GroundTab` | The panel's Terrain page: what's done with the ground under and beside roads, with templates and a preview; laying points on the ground; putting the old ground back, or forgetting it. |
| `StreetTab` | The panel's Street Features page: each kind's settings, preview and templates, placing them with a click or all along the selected roads (speed bumps, street furniture), picking a placed one, and changing or removing those selected. |
| `LightsTab` | The panel's Traffic Lights page: putting traffic lights at an intersection with a click, or at every one the selected roads have; their settings, preview, templates and your own models for them; and changing or removing built ones. |
| `SignsTab` | The panel's Road Signs page: placing the kind of sign picked with a click beside a road, or stop or yield signs at whole intersections; the settings of every sign and of each kind, their preview, templates and your own models for them; and changing built ones. |
| `Speeds` | How fast something goes as a speed limit sign says it: what's kept in studs a second is typed and shown in the signs' mph or km/h (`field`, `say`, `per`). |
| `TrafficTab` | The panel's AI Traffic page: what the traffic nodes are like and called, making them on all roads or the selected ones, a name and a speed limit of their own for roads, and putting in the script that drives cars along them, with example cars or yours. |
| `CarsTab` | The panel's AI Cars page: how those cars drive, with templates; what each car model is like; busy, quiet and closed roads; traffic lights and signs that aren't Road Builder's; routes, people, and the example for a game's own scripts. |
| `TrainTab` | The panel's AI Trains page: Run Trains, which trains run where and how, lines, and trains of your own. |
| `CityPlace`, `CitySource` | A place on earth: reading a link or two numbers, how big, how many studs a meter is; its map from a server or a file, as one table whichever it comes from (`fetch`, `open`). Which servers: `city_server.json` in this repository, if it's there (`{ "server": "https://...", "second": "https://...", "off": false }`), changes that for every copy, no new version needed; only name one whose rules let a plugin like this use it. |
| `CityTags`, `CityRoads` (`CityLines`, `CityStreets`, `CityNodes`, `CityJoins`, `CityThings`) | What a map says of a street in Road Builder's settings (`way`, `node`), what lines, signs and traffic lights look like in its country (`looks`), and the roads, roundabouts and ramps to be built of all its streets (`plan`). |
| `CityBuild` | Building all of that in one undo step, with a count and a Cancel, and again with other choices (`build`, `cities`, `takeOut`). |
| `CityParts` | About how many parts a city takes, told from its plan, and how many of those are its traffic lights (`count`). |
| `CityTab` | The panel's Import City page: which place, what to build of it, building it, and what can be done with a city that's there. |
| `CityPreview`, `CityExample` | The small map on that page, drawn (`pixels`, `draw`) and in words (`words`); the made-up town of Try An Example. |
| `CityCredit` | Who drew the map: the note in a city's folder, and the script that shows the line on players' screens (`put`, `missing`, `refused`). |
| `RoadSplit` | Splitting a road in two where it's clicked (`plan`): where it can be cut, each half's points, and which half everything on it goes with; the Build page's button for it. |
| `BuildKinds` | What the Build page builds, picked from its list: for each kind, its buttons' text, how its points are placed and what the page says about it; and which there are to pick from (`names`). |
| `TurnPrompt` | The window asking, where a slip lane leaves no room for the turn lanes asked for added at a way into an intersection (but a plain corner would), which gives way: a plain corner with the turn lanes, or the slip lane with the road's own lanes turning. |
| `TemplateCheck` | A model of the user's own, for something to be built of it: what's selected instead of one, and what would be wrong with a road made of it. For the buttons that take one, and the tutorial. |
| `Tutorial` | The tutorial: the list of lessons with its search, a lesson step by step (what each step names outlined, and when it's done), what's kept of them, and what's left out or asked for while pages are turned off. How a lesson is written is said there (`T.lessons`). |
| `LessonsStart`, `LessonsStreets`, `LessonsBigger`, `LessonsTraffic`, `LessonsTrains`, `LessonsCity` | The lessons themselves. |
| `LessonIsland` | The island in the air that the lessons about terrain are done on: put up where there's nothing (`raise`), taken away with all that's on it (`lower`), also one left in the place (`sweep`). |
| `Updates` | Telling when a newer version is out (a copy installed from a file only): the latest release looked up when the panel opens (at most every 6 hours, or at once), on SR Studios' website or, should that not answer, on GitHub by the repository's number, and the banner sliding up at the bottom of the panel with its link and Download Update (the release's plugin file downloaded from GitHub, from the owner's own repositories alone, made into the plugin and offered in a save window). |
| `RoadStrip` | The strip at the top of Road's list (`lay`): the road the panel's settings build, seen from above, as wide as `Lanes` lays it out and in its own colors, and the road in words; each piece named, lit up and leading to its page (a line to the fields for its width and color, see `Finder`'s `point`), and a "+" for a sidewalk, a bike lane or parking a side doesn't have. |
| `RailStrip` | The strip at the top of Rail's list (`lay`), as `RoadStrip` is Road's: the track the panel's settings build, seen from above, as `Rails` lays it out and in its own colors, with the masts and signals where `Wires` (`across`) and `Trackside` (`standing`) put them, and the track in words; each piece named, lit up and leading to the fields that set it, and a "+" for a second track, overhead wires or signals. |
| `LightStrip` | The strip at the top of Lights' list (`lay`): the traffic lights the panel's settings build, one head for each moment as they change, in the colors, the shape and the housing of the country picked in Light Models (`SignalStyles`); a click opens their page. |
| `StripPicture` | What the pictures over Bridges' and Tunnels' lists are drawn with (`lay`): the frame, the highlight, the line of words and the clicks `RoadStrip` has, flat shapes in whole pixels (boxes, lines, curves), and the pieces of a picture that can be pointed at. |
| `BridgeStrip` | The strip at the top of Bridges' list (`lay`): the bridge the panel's settings build, seen from the side over the water, its deck, piers, truss, arch, towers, cables and stays as far apart and as high as `Bridges` builds them and in their own colors, as long as its type needs to show, and the bridge in words; each piece named, lit up and leading to the fields that set it. |
| `TunnelStrip` | The strip at the top of Tunnels' list (`lay`): the tunnel the panel's settings build, seen from before its mouth: the portal in the hillside, the lining (`Tunnels.profileOf`) and its tiles running back into the dark, the road, walkways, what stands down the middle, lights and fans, and the tunnel in words; pieces as `BridgeStrip`'s. |
| `StripSheet` | What the pictures over Junctions' and Land's lists are drawn on (`lay`): a frame with a line of words under it, what draws boxes, discs and strokes on it with plain frames kept from one drawing to the next, and its pieces, each named, lit up and leading to its page; drawn again after each change, only while it's in sight. |
| `JunctionStrip` | The strip at the top of Junctions' list (`lay`): the road the panel's settings build crossing one like it, seen from above, with its corners, crosswalks, stop lines, sidewalks, turn lanes and slip lane, and in a wide panel a roundabout as set. |
| `LandStrip` | The strip at the top of Land's list (`lay`): a cut through a hill and a dip with the road on them, and what Ground Under Roads does there, as wide, deep and steep as set, in the colors of the place's terrain. |
| `PanelFields` | The makers of the panel's fields (`new`): each a row with its label and what's typed or clicked, that shows a setting and changes it; the lists dropped down, the Material Preview and the Color Picker window. |
| `RoadPages` | The panel's pages about a road and what lies along it: Road, Markings, Median, Barriers, Sidewalks (`road`), Emergency, Bike Lanes, Parking, Transit / HOV (`lanes`). |
| `JunctionPages` | The panel's Intersections page (`intersections`), Ramps and Roundabouts (`ramps`), and Platform (`platform`). |
| `MorePages` | What's under More, all on the page Advanced (`lay`): What You Use, Descriptions, Preview Windows, Updates, Output Window, Presets, Advanced Settings. |
| `Panel` | The panel (`buildPanel`): what its pages are made with, the order they're laid out in, the build actions, placing points and the Build page. |

How the modules fit together:

- Each module requires the modules it uses and imports what it needs from them at the top (`local frameFor = CurveFit.frameFor`);
  it returns a table of what other modules use.
- `init.server.lua` requires every module, in order: each uses only modules before it. Some tables are added to by
  several modules (`Ring`, `Plan2`, `TemplateRoad`, `Materials`, `PanelParts`, `SavedPoints`): their functions are
  looked up when called, after every module has loaded.
- `Tuning` (in `Config`) holds the Advanced Settings values (`Tuning.LEVEL_STEP`, `Tuning.MARK_H`, ...). `applyTuning`
  changes them, and `withSettings` swaps in a road's own while it builds, so always read them as `Tuning.NAME`; never
  copy one into a local of a module (it would stop following them).
- A new module: create `src/Name.lua`, return what other modules use, add `require(script.Name)` to
  `init.server.lua` after the modules it uses, and require it where it's used.
- No file of `src` has more than 190,000 characters (`tests/lint` fails then): Studio most likely takes no script over 199,999
  from a plugin, and Download Update makes the new version's scripts that way. Move a part of it to a module of its own, as
  `Panel`'s pages are: laid out by one call, with what they need passed to it.
