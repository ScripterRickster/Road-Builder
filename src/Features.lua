--[[
	Features: The panel's tabs one uses, and those turned off (Advanced tab: What You Use, see Places.using): this computer's own choice, kept in the plugin's
	settings like Preview Windows (no road keeps it, and Reset All Settings leaves it). A tab that's off is gone from the panel, and so are
	the kinds of thing it adds to the Build list; and nothing of it is built by itself any more: its switches (a bike lane's, Auto Tunnels, ...)
	are off in the panel's settings, and come back as they were with the tab. What's built already keeps its own settings.
	The panel asks here for all it shows of a tab (see Panel's updateStyle, BuildKinds.names); whatever sets many settings at once calls hold()
	after it.
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)

local plugin = PluginRef.plugin
local S = Config.S
local DEFAULTS = Config.DEFAULTS

local KEY = "RoadBuilder_TabsOff"

-- (all a level crossing has beside its paving: what's off until one turns it on)
local CROSSING = {}
for _, k in Config.RAIL.CROSSING_KEYS do
	if DEFAULTS[k] == false then
		table.insert(CROSSING, k)
	end
end

local Features: any = {}

-- Every tab that can be turned off (Build and Advanced never are), in the panel's order: name; needs, the tab it's no use without (or several: it
-- takes one of them); kinds, what it
-- adds to the Build list (see BuildKinds: one that's here twice needs both tabs); switches, the settings that have something of it built by
-- itself, each off, None or Leave It by default; what, those in words (one: just one thing); and stays: every road goes by its settings all the
-- same.
Features.LIST = {
	{ name = "Road", stays = true },
	{ name = "Markings", stays = true },
	{ name = "Median", switches = { "MedianType", "MedianBarrier" }, what = "median", one = true },
	{ name = "Barriers", switches = { "LeftBarrier", "RightBarrier", "MedianBarrier" }, what = "barriers" },
	{ name = "Sidewalks", switches = { "LeftSidewalk", "RightSidewalk" }, what = "sidewalks" },
	{ name = "Bike Lanes", switches = { "LeftBikeLane", "RightBikeLane" }, what = "bike lanes" },
	{ name = "Parking", switches = { "LeftParking", "RightParking" }, what = "parking lanes" },
	{
		name = "Transit / HOV", switches = { "LeftTransitLane", "RightTransitLane", "LeftHOVLane", "RightHOVLane" }, what = "transit and HOV lanes",
	},
	{ name = "Intersections", stays = true },
	{ name = "Street Features", switches = { "Manholes", "StormDrains" }, what = "manholes and storm drains" },
	{ name = "Emergency", switches = { "LeftShoulder", "RightShoulder" }, what = "emergency lanes" },
	{ name = "Platform", switches = { "Platform" }, what = "platform", one = true },
	{ name = "Bridges", kinds = { "Bridge", "Rail Bridge" }, switches = { "AutoBridges" }, what = "bridges" },
	{ name = "Tunnels", kinds = { "Tunnel", "Rail Tunnel" }, switches = { "AutoTunnels" }, what = "tunnels" },
	{ name = "Terrain", switches = { "GroundMode" }, what = "ground settings" },
	{ name = "Ramps", kinds = { "Ramp" } },
	{ name = "Roundabouts", kinds = { "Roundabout" } },
	{ name = "Rails", kinds = { "Railway", "Rail Bridge", "Rail Tunnel", "Station" } },
	{ name = "Level Crossings", needs = "Rails", switches = CROSSING, what = "crossing signs, lights and gates" },
	{
		name = "Wires / Signals", needs = "Rails", switches = { "OverheadWires", "RailSignals", "BufferStops" },
		what = "wires, signals and buffer stops",
	},
	{ name = "Trams", kinds = { "Tram Line", "Tram Stop" } },
	{ name = "Stations / Stops", kinds = { "Station", "Tram Stop", "Bus Stop" } },
	{ name = "Traffic Lights" },
	{ name = "Road Signs" },
	{ name = "AI Traffic" },
	{ name = "AI Cars", needs = "AI Traffic" },
	{ name = "AI Trains", needs = { "Rails", "Trams" } },
	{ name = "Import City" },
}
-- (those Basics Only leaves, with Build and Advanced)
Features.BASICS = { "Road", "Markings", "Sidewalks", "Intersections" }

-- What stands on one tab but is about another, hidden with that: { the tab it stands on, tab: what it's about (more of them: hidden once all are
-- off), row (its label), section (its title) or note (how it begins, in short); set: a setting that has it show all the same while it isn't as
-- it comes, as it counts then; key: the row's setting, which that tab's Apply leaves as a road has it while it's hidden }.
Features.ELSEWHERE = {
	{ on = "Barriers", tab = "Median", row = "Median Barrier (two-way)" },
	{ on = "Barriers", tab = "Median", row = "Median Barrier Type", key = "MedianBarrierType" },
	{ on = "Barriers", tab = "Median", row = "Median Barrier Position", key = "MedianBarrierPosition" },
	{ on = "Intersections", tab = "Bike Lanes", row = "Bike Lane Design", set = "TurnBikeDesign" },
	{ on = "Intersections", tab = "AI Cars", row = "No Turn On Red", set = "TurnNoRed" },
	{ on = "Intersections", tab = "AI Cars", note = "No Turn On Red:", set = "TurnNoRed" },
	{ on = "Rails", tab = "Bridges", row = "Walkways On Bridges" },
	{ on = "Rails", tab = { "Bridges", "Tunnels" }, section = "Rail Bridges And Tunnels" },
	{ on = "Stations / Stops", tab = "Rails", section = "Stations" },
	{ on = "Stations / Stops", tab = "Rails", row = "Building Side" },
	{ on = "Stations / Stops", tab = "Rails", note = "Building Side:" },
	{ on = "Stations / Stops", tab = "Trams", section = "Tram Stops" },
	{ on = "Traffic Lights", tab = "Bike Lanes", section = "Bike Signals", set = "LightsBike" },
	{ on = "Road Signs", tab = "AI Traffic", row = "AI Cars Go By It", set = "SignTraffic" },
	{ on = "AI Traffic", tab = "Transit / HOV", row = "Transit Lanes" },
	{ on = "AI Traffic", tab = "Transit / HOV", row = "HOV Lanes" },
	{ on = "Advanced", tab = "Emergency", row = "Emergency Lane Surface Lift" },
	{ on = "Advanced", tab = "Barriers", row = "Barrier Joint Hole" },
	{ on = "Advanced", tab = { "Barriers", "Sidewalks" }, row = "Barrier Line Straightening" },
	{ on = "Advanced", tab = "Barriers", row = "Barrier Depth Into Road" },
	{ on = "Advanced", tab = { "Barriers", "Sidewalks" }, note = "How barriers meet on slopes" },
	{ on = "Advanced", tab = "Road", row = "Road Built From" },
	{ on = "Advanced", tab = "Road", row = "Banked Curves Built From" },
	{ on = "Advanced", tab = "Markings", row = "Lines Built From" },
	{ on = "Advanced", tab = { "Median", "Roundabouts" }, row = "Median Built From" },
	{ on = "Advanced", tab = "Barriers", row = "Barriers Built From" },
	{ on = "Advanced", tab = "Sidewalks", row = "Sidewalks Built From" },
	{ on = "Advanced", tab = "Bike Lanes", row = "Bike Lanes Built From" },
	{ on = "Advanced", tab = "Parking", row = "Parking Built From" },
	{ on = "Advanced", tab = "Transit / HOV", row = "Transit / HOV Built From" },
	{ on = "Advanced", tab = "Street Features", row = "Street Features Built From" },
	{ on = "Advanced", tab = "Emergency", row = "Emergency Lanes Built From" },
	{ on = "Advanced", tab = "Platform", row = "Platform Built From" },
	{ on = "Advanced", tab = "Bridges", row = "Bridges Built From" },
	{ on = "Advanced", tab = "Tunnels", row = "Tunnels Built From" },
	{ on = "Advanced", tab = { "Rails", "Trams" }, row = "Tracks Built From" },
	{ on = "Advanced", tab = "Level Crossings", row = "Signs And Gates Built From" },
	{ on = "Advanced", tab = { "Wires / Signals", "Trams" }, row = "Wires And Signals Built From" },
	{ on = "Advanced", tab = "Stations / Stops", row = "Stops Built From" },
	{ on = "Advanced", tab = "Traffic Lights", row = "Traffic Lights Built From" },
	{ on = "Advanced", tab = "Road Signs", row = "Road Signs Built From" },
}

local TABS: { [string]: any } = {}
-- (every switch, and what it is off)
local SWITCHES: { [string]: any } = {}
for _, t in Features.LIST do
	TABS[t.name] = t
	for _, k in t.switches or {} do
		SWITCHES[k] = DEFAULTS[k]
	end
end
Features.SWITCHES = SWITCHES
-- (told after every change: functions)
Features.changed = {}

-- The tabs turned off; and what each switch that's put off with them was.
local off: { [string]: boolean } = {}
local were: { [string]: any } = {}
do
	local saved = plugin:GetSetting(KEY)
	saved = if type(saved) == "table" then saved else {}
	for name, is in if type(saved.off) == "table" then saved.off else {} do
		off[name] = if TABS[name] and is == true then true else nil
	end
	for k, v in if type(saved.were) == "table" then saved.were else {} do
		were[k] = if SWITCHES[k] ~= nil and Config.fits(k, v) then v else nil
	end
end

-- Whether the tab that t (one of LIST) needs is on; of several, one of them.
function Features.met(t: any): boolean
	for _, name in if type(t.needs) == "table" then t.needs else { t.needs } do
		if Features.on(name) then
			return true
		end
	end
	return t.needs == nil
end
-- Whether a tab is on: not turned off, nor what it needs.
function Features.on(name: string): boolean
	local t = TABS[name]
	return t == nil or (off[name] ~= true and Features.met(t))
end

-- Whether `kind` is one to pick in the Build list: every tab it comes with is on.
function Features.builds(kind: string): boolean
	for _, t in Features.LIST do
		if t.kinds and table.find(t.kinds, kind) and not Features.on(t.name) then
			return false
		end
	end
	return true
end

-- How many tabs are off.
function Features.count(): number
	local n = 0
	for _, t in Features.LIST do
		n += if Features.on(t.name) then 0 else 1
	end
	return n
end

-- Whether what e (one of ELSEWHERE) is about is on, or counts all the same.
function Features.shows(e: any): boolean
	for _, name in if type(e.tab) == "table" then e.tab else { e.tab } do
		if Features.on(name) then
			return true
		end
	end
	return e.set ~= nil and S[e.set] ~= DEFAULTS[e.set]
end

-- Whether setting k doesn't show, as it goes with a tab that's off: what it says isn't what the user would have it be.
function Features.held(k: string): boolean
	for _, e in Features.ELSEWHERE do
		if e.key == k and not Features.shows(e) then
			return true
		end
	end
	return were[k] ~= nil
end

-- The switches of what's off put off, each as it was remembered; those of what's on again as they were.
local function settle()
	local held = {}
	for _, t in Features.LIST do
		for _, k in if Features.on(t.name) then {} else t.switches or {} do
			held[k] = true
		end
	end
	for k, none in SWITCHES do
		if held[k] then
			if were[k] == nil then
				were[k] = S[k]
			end
			S[k] = none
		elseif were[k] ~= nil then
			S[k], were[k] = were[k], nil
		end
	end
end
settle()

-- Puts the switches of what's off back to off, after many settings were set at once: the tabs of those that were on, by name.
function Features.hold(): { string }
	local list = {}
	for _, t in Features.LIST do
		for _, k in if Features.on(t.name) then {} else t.switches or {} do
			if S[k] ~= SWITCHES[k] then
				table.insert(list, t.name)
				break
			end
		end
	end
	settle()
	return list
end

-- What to say of what hold() gave, after what else is said: nothing, or a sentence.
function Features.leftOut(list: { string }): string
	local t = TABS[list[1]]
	if #list == 0 then
		return ""
	elseif #list == 1 then
		return string.format(" Its %s %s left out: the %s page is off (More > What You Use).", t.what, if t.one then "was" else "were", t.name)
	end
	return string.format(" What it has of the %s and %s pages was left out: those are off (More > What You Use).", table.concat(list, ", ", 1, #list - 1),
		list[#list])
end

-- Every setting is back to its default: so are the switches put off with a tab, once it's on again.
function Features.reset()
	for k, none in SWITCHES do
		were[k] = if were[k] ~= nil then none else nil
	end
	settle()
	plugin:SetSetting(KEY, { off = off, were = were })
end

-- (once which are off has changed: what follows from it, kept, and told)
local function change()
	settle()
	plugin:SetSetting(KEY, { off = off, were = were })
	Config.save()
	for _, fn in Features.changed do
		task.spawn(fn)
	end
end
-- Turns a tab on or off.
function Features.set(name: string, on: boolean)
	if TABS[name] then
		Config.recover()
		off[name] = if on then nil else true
		change()
	end
end
-- Leaves only the tabs in `list` on (nil: turns all of them on).
function Features.only(list: { string }?)
	Config.recover()
	for name in TABS do
		off[name] = if list == nil or table.find(list, name) then nil else true
	end
	change()
end

return Features
