# Road-Builder
A Roblox plugin for auto-road generation.

This repo contains the source code for the plugin.

Project is currently **WIP**.

## [Link To Plugin](https://create.roblox.com/store/asset/98668275983605/road-builder)

Made with Claude's OPUS 5.5 Max

## Layout

The plugin is one Script with ModuleScripts under it, kept as files in `src/` (Rojo's layout: `init.server.lua` is the
Script, every other file a ModuleScript child of it). How to use the plugin is described at the top of
[src/init.server.lua](src/init.server.lua).

| Module | What it holds |
| --- | --- |
| `init.server.lua` | The plugin's main Script: the documentation, then every module required in order, then the panel. |
| `PluginRef` | The running Plugin object, for the modules that use it (only the main script gets the `plugin` global). |
| `Config` | Services, constants, option lists, the default settings (`DEFAULTS`), the panel's settings (`S`), the tuning values (`Tuning`, see below). |
| `CustomMaterials` | Custom materials (MaterialVariants) for any Material setting: the `Materials` table. |
| `CurveFit` | Spline sampling of the waypoints and fitting it with the fewest chords (`fitPath`). |
| `OffsetPath` | Piece faces and heights, and `offsetPath` (lines to either side of a road's centerline). |
| `Emit` | Strips, wedges, triangles and lines (solid, dashed) laid along a polyline. |
| `Barrier` | Barriers along a line (`emitBarrier`). |
| `Path` | The path a road follows through its waypoints (`computePath`). |
| `Lanes` | A Generated road's cross-section: lane layout, edge and marking lines, sidewalks, emergency lanes. |
| `RoadSurface` | A Generated road's surface pieces (`roadSurface`). |
| `Platform` | The platform under a road. |
| `RingPaving` | Roundabouts: the `Ring` table and paving a ring. |
| `BuildGenerated` | Builds a Generated road (`buildGenerated`). |
| `Templates` | The built-in template presets and the templates in use. |
| `TemplateAnalysis` | Analyzing a template Model into what is swept along a road. |
| `PieceTemplates` | Barrier, sidewalk and platform templates. |
| `TemplateRoads` | Model Template roads (the `TemplateRoad` table, `buildFromTemplate`). |
| `Unions` | Union Parts and the kinds of piece built as Unions / MeshParts. |
| `MarkingTexture` | Markings As: Texture (baking and uploading the marking image). |
| `Sources` | The Part / MeshPart templates pieces are cloned from (`prepareSources`), custom meshes. |
| `RoadData` | Stored roads (`readRoad`, `writeRoad`, `storedRoads`) and `withSettings`. |
| `Roundabouts` | A roundabout's size, shape, fitting, entry markings and island. |
| `RoadContext` | A built road's context (`roadContext`) for ramps and intersections. |
| `PlanGeometry` | Plan geometry (the `Plan2` table). |
| `RampGeometry`, `Ramps` | Highway ramps: where they meet roads, planning (`rampPlan`) and building (`emitRamp`). |
| `Junctions`, `Approaches`, `TurnSlots`, `RoadJoins` | Intersections: where roads meet, their approaches, turn lanes kept with their junction, a road's junctions (`roadJoins`). |
| `Stretches`, `SlipLanes`, `Corners` | Intersections: stretches between junctions, slip lanes and islands, corners (`emitCorner`). |
| `BuildJoined` | Builds a Generated road where it meets other roads (`buildJoined`). |
| `TemplateJoined` | Template roads at intersections (`TemplateRoad.build`) and `buildRoadModel`. |
| `Connections` | Roads joined end to end (the `Connect` table). |
| `Network` | Building roads among the stored ones (`buildNetwork`). |
| `RampChecks` | Checking a ramp's points as they're placed. |
| `PlacedPoints` | Placed and saved road points (`SavedPoints`). |
| `Examples` | Example templates, barriers and roads (the `PanelParts` table). |
| `Tutorial` | The tutorial. |
| `Panel` | The panel (`buildPanel`). |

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

## Building and publishing

`.\build.ps1` builds `build\RoadBuilder.rbxmx` (the Script and its ModuleScripts) from `src\`. No tools are needed
beyond PowerShell. (With Rojo: `rojo build -o build\RoadBuilder.rbxmx`.) If PowerShell says running scripts is
disabled on this system, run them as `powershell -ExecutionPolicy Bypass -File .\build.ps1` (and the same for
`test.ps1`, adding any options after it).

To publish an update of the plugin: in Studio, right-click ServerStorage > **Insert from File...** and pick
`build\RoadBuilder.rbxmx`, then right-click the inserted `RoadBuilder` script > **Publish as Plugin...** and choose the
existing Road Builder plugin to overwrite it. Delete the inserted copy afterwards. The plugin's saved settings are kept:
Studio keeps them with the plugin.

To try a build without publishing it, `.\build.ps1 -Install` copies it into Studio's local Plugins folder. Turn the
installed Road Builder off first (Plugins > Manage Plugins), or both load. A local plugin keeps its own settings.

## Tests

`.\test.ps1` builds the plugin and tests it. The first time, it downloads [Lune](https://github.com/lune-org/lune) and
[Luau](https://github.com/luau-lang/luau) into `tools\bin` (see `tools\setup.ps1`).

- **Lint** (`tests/lint.luau`): every module compiles, and uses no global that isn't Luau's or Roblox's: anything
  else is an import a module forgot. Modules don't use the `plugin` global.
- **Scenarios** (`tests/scenarios/`): over 70 of them, covering every tab and feature: building from selected points
  and placed points, curves, climbs, loops, sharp corners, rebuild, undo and redo, saved points, roads joined end to
  end, every road template, materials, markings (also as textures), medians, barriers (concrete, guardrail, custom),
  sidewalks (basic, detailed), bike lanes and designs, intersections (crossroads, T, skewed, three-way, turn lanes,
  slip lanes, guide lines, a road crossing itself, overpasses), emergency lanes, platforms, ramps, roundabouts,
  unions and MeshParts, custom meshes, every Advanced setting, the tutorials and the panel's windows.
  Each runs the built plugin (`build\RoadBuilder.rbxmx`, loaded as Studio loads it) in a mock Roblox Studio
  (`tests/mock`: the Roblox API, from Roblox's API dump, with its datatypes, instances, events, undo history, plugin
  toolbar, widgets and mouse), clicking through the panel as a user would.
- Each scenario then checks:
  - what was built against its **golden** (`tests/golden`): every part's position, size, look and the road data, to
    4 decimals;
  - the **geometry**: every part valid and anchored, no duplicate pieces, every marking lying on pavement (not
    buried, not floating), each road's surface through its waypoints, the pavement unbroken;
  - that the plugin changed the place only inside undo recordings, and reported no error.
- **Pictures** of each scenario (from above, at an angle, close-ups) go to `tests\output`, with `report.md`.

After a change you meant to make, look at the pictures, then accept the new results with `.\test.ps1 -Update`.
`.\test.ps1 -Filter junction_,ramp_` runs only the scenarios whose names contain any of those; `-Fast` skips the
pictures.

When the single script this was split from is at `legacy\road_builder.lua` (not kept in the repo: it's in the history,
as `road-builder.lua`), every scenario also runs it and requires the built plugin to make exactly the same thing, bit
for bit, and the same pictures, panel and saved settings. That's how the split was checked, along with a check that
every module's code is the script's own, statement for statement. To get it back from the history:

```powershell
git restore --source d44ef21 -- road-builder.lua
New-Item -ItemType Directory -Force legacy | Out-Null
Move-Item road-builder.lua legacy\road_builder.lua
```

The mock does its arithmetic in double precision, where Roblox does Vector3 math in single precision. So where the
plugin's choice is a near tie (which diagonal a strip of road surface takes, say), Studio can choose the other one: the
goldens are the mock's results, not Studio's to the last digit. The original and the built plugin always run on the
same mock, so comparing them is exact. In Studio, Insert Example Roads built the same 1018 parts with the published
plugin and with this build, and with the same road IDs (`core_examples_studio_ids`) the mock builds all but one strip
of them the same, to 0.001 stud.
