--!nocheck
--[[
	Road Builder test runner (Lune). From the project folder:

	  tools\bin\lune.exe run tests/run                 every scenario, on every target found
	  tools\bin\lune.exe run tests/run -- grep [grep2 ...]  only scenarios whose name contains any of these
	  tools\bin\lune.exe run tests/run -- --update     write the goldens from this run (after a change you meant)
	  tools\bin\lune.exe run tests/run -- --fast       no pictures
	  (test.ps1 builds the plugin first and passes these on)

	Each scenario runs in a fresh mock Studio session for each target - the built plugin (build/RoadBuilder.rbxmx, as
	Studio loads it) and, while legacy/road_builder.lua is there, the original single script - driving the panel as a
	user would. Then:
	  1. the targets must have built exactly the same thing (every property, bit for bit) and look the same, pixel for
	     pixel, and leave the panel the same;
	  2. what was built must match the scenario's golden (tests/golden), to 4 decimals: any change shows as a diff;
	  3. the geometric checks (lib/Checks) must pass, and what the scenario expects of them;
	  4. pictures of each view go to tests/output (and a diff picture where targets differ), with report.md.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Runtime = require("./mock/Runtime")
local Instances = require("./mock/Instances")
local DataTypes = require("./mock/DataTypes")
local Driver = require("./lib/Driver")
local Snapshot = require("./lib/Snapshot")
local Checks = require("./lib/Checks")
local Render = require("./lib/Render")

local K = Instances.K

local ORIGINAL = "legacy/road_builder.lua"
local BUILT = "build/RoadBuilder.rbxmx"
local GOLDEN = "tests/golden"
local OUTPUT = "tests/output"
local SCENARIO_FILES = {
	"core", "roadtab", "markings", "median_barriers", "sidewalks_bikes", "intersections", "emergency_platform",
	"ramps", "roundabouts", "connections", "unions", "advanced", "ui",
}

local args = process.args
local update, fast, filters = false, false, {}
for _, a in args do
	if a == "--update" then
		update = true
	elseif a == "--fast" then
		fast = true
	elseif a:sub(1, 2) ~= "--" then
		table.insert(filters, a)
	end
end

local function wanted(name)
	if #filters == 0 then
		return true
	end
	for _, f in filters do
		if name:find(f, 1, true) then
			return true
		end
	end
	return false
end

local targets = {}
if fs.isFile(BUILT) then
	table.insert(targets, { name = "built", load = function(rt)
		rt:loadPluginFile(BUILT)
	end })
else
	print("No " .. BUILT .. ": run build.ps1 first.")
	process.exit(1)
end
if fs.isFile(ORIGINAL) then
	table.insert(targets, { name = "original", load = function(rt)
		rt:loadScript(ORIGINAL)
	end })
end

if not fs.isDir(OUTPUT) then
	fs.writeDir(OUTPUT)
end
if not fs.isDir(GOLDEN) then
	fs.writeDir(GOLDEN)
end

local scenarios = {}
for _, file in SCENARIO_FILES do
	if not fs.isFile("tests/scenarios/" .. file .. ".luau") then
		print("(missing scenario file tests/scenarios/" .. file .. ".luau)")
		continue
	end
	for _, s in require("./scenarios/" .. file) do
		s.file = file
		if wanted(s.name) then
			table.insert(scenarios, s)
		end
	end
end

-- what the plugin made: everything in the Workspace but the camera and the test's own parts
local function rootsOf(rt)
	local roots = {}
	for _, c in rt.workspace:GetChildren() do
		local n = c.Name
		if n ~= "Camera" and n ~= "Baseplate" and not n:find("^Test") then
			table.insert(roots, c)
		end
	end
	return roots
end

-- the panel as shown: every element's text and whether it shows
local function panelState(rt)
	local lines = {}
	local w = rt.world.widgets.RoadBuilderPanel
	if not w then
		return lines
	end
	for _, d in w:GetDescendants() do
		local st = d[K]
		local text = st.p.Text
		local vis = st.p.Visible
		if text ~= nil or vis == false then
			table.insert(lines, string.format("%s|%s|%s", d:GetFullName(), tostring(text), tostring(vis ~= false)))
		end
	end
	return lines
end

local function runOn(target, scenario)
	local settings = { RoadBuilder_TutorialSeen = scenario.tutorial ~= true }
	if scenario.settings then
		settings.RoadBuilder_Settings_v1 = scenario.settings
	end
	local rt = Runtime.new({ pluginSettings = settings, focus = scenario.focus, guids = scenario.guids })
	if scenario.baseplate ~= false then
		local bp = Instances.create(rt.world, "Part")
		bp.Name = "Baseplate"
		bp.Anchored = true
		bp.Size = DataTypes.Vector3.new(2048, 1, 2048)
		bp.Position = DataTypes.Vector3.new(0, -0.5 + (scenario.groundY or 0), 0)
		bp.Parent = rt.workspace
	end
	if scenario.setup then
		scenario.setup(rt)
	end
	-- (the place as opened: what's in it is no undo step)
	local h = rt.world.history
	h.pending, h.outside, h.undo, h.redo = {}, 0, {}, {}
	local t = Driver.new(rt)
	local res = { rt = rt, t = t }
	local t0 = os.clock()
	local ok, err = pcall(function()
		target.load(rt)
		t:check("loading the plugin")
		if scenario.open ~= false then
			t:open()
		end
		scenario.run(t)
		t:check("the end of the scenario")
	end)
	res.seconds = os.clock() - t0
	if not ok then
		res.error = tostring(err)
	end
	res.status = t:status()
	local roots = rootsOf(rt)
	res.roots = roots
	res.precise = Snapshot.capture(roots, { precise = true })
	res.rounded = Snapshot.capture(roots)
	res.panel = panelState(rt)
	res.settingsSaved = rt.world.pluginSettings.RoadBuilder_Settings_v1
	res.summary = Snapshot.summary(roots)
	res.history = rt.world.history
	return res
end

local function linesEqual(a, b)
	if #a ~= #b then
		return false
	end
	for i = 1, #a do
		if a[i] ~= b[i] then
			return false
		end
	end
	return true
end

local report = {
	"# Road Builder test report",
	"",
	string.format("Targets: %s. Scenarios: %d.%s", table.concat((function()
		local n = {}
		for _, t in targets do
			table.insert(n, t.name)
		end
		return n
	end)(), ", "), #scenarios, if update then " Goldens updated." else ""),
	"",
}
local failures, passed = {}, 0
local started = os.clock()

for _, scenario in scenarios do
	local problems = {}
	local results = {}
	for _, target in targets do
		local r = runOn(target, scenario)
		results[target.name] = r
		if r.error then
			table.insert(problems, string.format("[%s] %s", target.name, r.error))
		end
	end
	local primary = results.original or results.built

	-- 1. the targets agree
	local identical = false
	if results.original and results.built then
		identical = true
		local d = Snapshot.diff(results.original.precise, results.built.precise)
		if d then
			identical = false
			table.insert(problems, "built plugin differs from the original:\n" .. d)
		end
		if not linesEqual(results.original.panel, results.built.panel) then
			identical = false
			local pd = Snapshot.diff(results.original.panel, results.built.panel, 5)
			table.insert(problems, "the panel differs from the original's:\n" .. tostring(pd))
		end
		if serde.encode("json", results.original.settingsSaved or {}) ~= serde.encode("json", results.built.settingsSaved or {}) then
			identical = false
			table.insert(problems, "saved settings differ from the original's")
		end
		if results.original.status ~= results.built.status then
			identical = false
			table.insert(problems, string.format("status differs:\n  original: %s\n  built:    %s",
				tostring(results.original.status), tostring(results.built.status)))
		end
	end
	-- (where the targets built the very same thing, checking and drawing one of them covers both)
	local examined = {}
	if identical then
		examined.built = results.built
	else
		examined = results
	end

	-- 2. golden
	local goldenPath = string.format("%s/%s.txt", GOLDEN, scenario.name)
	local current = table.concat(primary.rounded, "\n") .. "\n"
	if update or not fs.isFile(goldenPath) then
		if not primary.error then
			fs.writeFile(goldenPath, current)
		end
	else
		-- (git may check the golden out with Windows line endings)
		local golden = fs.readFile(goldenPath):gsub("\r\n", "\n")
		if golden ~= current then
			local gl = string.split(golden:gsub("\n$", ""), "\n")
			table.insert(problems, "differs from its golden (" .. goldenPath .. "):\n" .. tostring(Snapshot.diff(gl, primary.rounded)))
		end
	end

	-- 3. geometric checks
	local stats
	local checkStart = os.clock()
	for name, r in examined do
		local tag = if identical then "both" else name
		local h = r.rt.world.history
		if h.outside > 0 and not (scenario.allow and scenario.allow.unrecorded) then
			local what = {}
			for i = 1, math.min(#h.pending, 6) do
				local c = h.pending[i]
				local ok, path = pcall(function()
					return c.inst:GetFullName()
				end)
				table.insert(what, string.format("%s %s %s", c.kind, if ok then path else "?", tostring(c.name or c.tag or "")))
			end
			table.insert(problems, string.format("[%s] %d change(s) to the place were made outside an undo recording "
				.. "(Ctrl+Z wouldn't take them back), e.g.:\n  %s", tag, h.outside, table.concat(what, "\n  ")))
		end
		local issues, st = Checks.run(r.rt, r.roots)
		stats = stats or st
		local allowed = scenario.allow or {}
		for kind, list in issues do
			if not allowed[kind] then
				table.insert(problems, string.format("[%s] %d %s issue(s):\n  %s", tag, #list, kind,
					table.concat(list, "\n  ", 1, math.min(#list, 8))))
			end
		end
		local expect = scenario.expect or {}
		if expect.pavements and st.pavements ~= expect.pavements then
			table.insert(problems, string.format("[%s] %d separate pavement(s), expected %d", tag, st.pavements, expect.pavements))
		end
		if expect.parts and r.summary.parts < expect.parts then
			table.insert(problems, string.format("[%s] only %d parts built, expected at least %d", tag, r.summary.parts, expect.parts))
		end
		if expect.names then
			for partName, atLeast in expect.names do
				local n = r.summary.byName[partName] or 0
				if n < atLeast then
					table.insert(problems, string.format("[%s] %d '%s' part(s), expected at least %d", tag, n, partName, atLeast))
				end
			end
		end
	end
	local checkSeconds = os.clock() - checkStart

	-- 4. pictures (of each target, compared pixel for pixel, where they didn't build the very same thing)
	local images = {}
	local drawStart = os.clock()
	if not fast and not primary.error then
		local views = scenario.views or { { kind = "top" }, { kind = "iso" } }
		local trisBy = {}
		for name, r in examined do
			trisBy[name] = Render.collect(r.roots, r.rt.world)
		end
		for i, view in views do
			local label = view.label or (view.kind .. (if view.center then "_zoom" .. i else ""))
			local imgs = {}
			for name, tris in trisBy do
				imgs[name] = Render.draw(tris, view)
			end
			local file = string.format("%s/%s__%s.png", OUTPUT, scenario.name, label)
			fs.writeFile(file, Render.png(imgs.built or imgs.original))
			table.insert(images, file)
			if imgs.original and imgs.built then
				local n, diff = Render.compare(imgs.original, imgs.built)
				if n ~= 0 then
					table.insert(problems, string.format("picture '%s' differs from the original's (%s pixels)", label,
						tostring(n or "size")))
					if diff then
						fs.writeFile(string.format("%s/%s__%s__DIFF.png", OUTPUT, scenario.name, label), Render.png(diff))
					end
				end
			end
		end
		local r = results.built or results.original
		for id, asset in r.rt.world.assets do
			if asset.pixels then
				local file = string.format("%s/%s__uploaded_%d.png", OUTPUT, scenario.name, id)
				fs.writeFile(file, Render.png(Render.assetImage(asset)))
				table.insert(images, file)
			end
		end
	end
	local drawSeconds = os.clock() - drawStart

	local ok = #problems == 0
	local line = string.format("%s %-34s run %5.2fs check %5.2fs draw %5.2fs  %5d parts  pavements %s  markings %s%s%s",
		if ok then "PASS" else "FAIL", scenario.name, primary.seconds, checkSeconds, drawSeconds, primary.summary.parts,
		tostring(stats and stats.pavements), tostring(stats and stats.markings), if stats and stats.markingLift
			then string.format(" (lift %.3f..%.3f)", stats.markingLift[1], stats.markingLift[2])
			else "", if identical then "  [original == built]" else "")
	print(line)
	table.insert(report, string.format("## %s %s", if ok then "PASS" else "FAIL", scenario.name))
	table.insert(report, "")
	table.insert(report, scenario.about or "")
	table.insert(report, "")
	table.insert(report, "Status: " .. tostring(primary.status))
	table.insert(report, "")
	table.insert(report, string.format("Parts: %d. Pavements: %s. Markings checked: %s. Waypoints checked: %s (worst %.3f).",
		primary.summary.parts, tostring(stats and stats.pavements), tostring(stats and stats.markings),
		tostring(stats and stats.waypoints), stats and stats.waypointWorst or 0))
	for _, n in primary.t.notes do
		table.insert(report, "- " .. n)
	end
	if not ok then
		table.insert(report, "")
		table.insert(report, "```")
		for _, p in problems do
			table.insert(report, p)
		end
		table.insert(report, "```")
		table.insert(failures, scenario.name)
		for _, p in problems do
			print("    " .. p:gsub("\n", "\n    "))
		end
	else
		passed += 1
	end
	table.insert(report, "")
	for _, img in images do
		table.insert(report, string.format("![%s](%s)", img:match("[^/]+$"), img:sub(#OUTPUT + 2)))
	end
	table.insert(report, "")
end

table.insert(report, 3, string.format("**%d passed, %d failed** in %.0fs.%s", passed, #failures, os.clock() - started,
	if #failures > 0 then " Failed: " .. table.concat(failures, ", ") else ""))
fs.writeFile(OUTPUT .. "/report.md", table.concat(report, "\n"))
print(string.format("\n%d passed, %d failed (%.0fs). Pictures and report: %s/report.md", passed, #failures,
	os.clock() - started, OUTPUT))
if #failures > 0 then
	process.exit(1)
end
