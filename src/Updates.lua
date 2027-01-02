--[[
	Updates: Telling when a newer Road Builder is out, and getting it. Only a copy installed from a file (README:
	Install) has any of this: one from the Creator Store (Config.CLOUD_PLUGIN) is kept up to date by Studio, so it makes
	no checks and shows no banner, and its Advanced tab has no Updates section.

	A copy installed from a file never updates itself (a plugin can't write files), so the panel asks for the latest
	release (check: its version, tag and page) whenever it's opened, at most every
	CHECK_EVERY seconds (Check For Updates, Advanced tab: on by default, this computer's own choice, kept in the plugin's
	settings like Preview Windows), or at once (checkNow: Check For Updates Now). While the latest release is newer than
	this copy, a banner slides up at the bottom of the panel, below the status (notice): the version out and the one you
	have, Download Update, Details (what's new in it, from its notes: see Updates.summary; how to install it, in short;
	and the release's page to copy), and × (hidden until a newer
	one still). What was found is kept in the plugin's settings, so the banner shows at once the next time. The first
	request may make Studio ask to let the plugin reach that address (Manage Plugins changes that later); one that
	fails changes nothing (only Check For Updates Now says why; with General Logs on, see Config.Output, each check made
	by itself writes what it found in the Output). Nothing but the requests themselves is sent.

	Who's asked (see latest): SR Studios' website first (WEBSITE), whose answer is what GitHub's API says of the release;
	should that fail in any way, GitHub itself, by the number it gave the plugin's repository (REPOSITORY), which stays
	whatever the repository is called. The plugin file comes from GitHub alone, and only from a repository of the owner's
	(see read): whoever got at the website could say there's a newer version, but not hand out a plugin of their own.

	From V 3 on the plugin is called City Builder, and its file after that; each release has it by both names then (ASSET,
	NEW_ASSET). This copy offers to save what it got in place of its own file, whatever that's called.

	Download Update (download) gets the release's plugin file from GitHub (through its API: its
	download server, release-assets.githubusercontent.com, may need allowing too), makes the plugin it holds here (its
	Script and ModuleScripts, read by parseModel: Studio may ask to let Road Builder write scripts, Script Injection)
	and opens a save window for it (Plugin:PromptSaveSelectionAsync, offering this copy's own name). The window opens
	where the last one was left, offering a binary model (.rbxm), so the status says which folder, type and name to save
	it as (in place of this copy's file in the Plugins folder); Studio loads it once restarted (it loads plugins only as
	it starts). Studio doesn't tell whether it was saved, so the banner then says to restart Studio if it was. What it
	made is in the place only while the save window is open (in ServerStorage, in an undo recording cancelled after: no
	undo step).
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)
local Marks = require(script.Parent.Marks)

local plugin = PluginRef.plugin
local HttpService = game:GetService("HttpService")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Selection = Config.Selection

-- who's asked for the latest release: SR Studios' website; then GitHub, by the number of the plugin's repository, which stays
-- whatever it's called (CitySource asks for a file there, too); and the release's page, for where neither says
local WEBSITE = "https://sr-studios.onrender.com/api/city-builder/release"
local REPOSITORY = "https://api.github.com/repositories/1473676666"
local PAGE = "https://github.com/ScripterRickster/Road-Builder/releases/latest"
-- what's the owner's own on GitHub, and alone will do, whoever tells of it: where GitHub's API keeps a release's file, in any
-- repository of his; and a page of his
local OWN_FILE = "^https://api%.github%.com/repos/ScripterRickster/[%w%-_%.]+/releases/assets/%d+$"
local OWN_PAGE = "^https://github%.com/ScripterRickster/[%w%-_%./]+$"
local FOREIGN = "it told of a file or a page that isn't SR Studios' own"
-- the plugin file every release holds (see .github/workflows/release.yml): by its name now, and by its name from V 3 on
local ASSET, NEW_ASSET = "RoadBuilder.rbxmx", "CityBuilder.rbxmx"
-- the plugin's settings kept: Check For Updates (false: off), what the last check found ({ version, url, tag: its
-- release's, notes: what's new in it, see Updates.summary, asset: its plugin file's name, checked: the os.time() it was
-- tried }) and the version whose notice was hidden
local ON_KEY, FOUND_KEY, HIDDEN_KEY = "RoadBuilder_CheckUpdates", "RoadBuilder_LatestRelease", "RoadBuilder_UpdateHidden"
-- seconds between the checks made by themselves (GitHub answers a computer 60 times an hour); and how long somebody who waits
-- for an answer waits for the website, which may be asleep and take a minute to wake up, before GitHub is asked
local CHECK_EVERY, PATIENCE = 6 * 60 * 60, 12

local Updates: any = { REPOSITORY = REPOSITORY }

-- A version's numbers { major, minor, patch } ("v1.5", "1.5.0", ...; any missing 0), or nil.
function Updates.parse(text: any): { number }?
	if type(text) ~= "string" then
		return nil
	end
	local major, minor, patch = string.match(text, "^%s*[vV]?%s*(%d+)%.?(%d*)%.?(%d*)")
	if not major then
		return nil
	end
	return { tonumber(major) or 0, tonumber(minor) or 0, tonumber(patch) or 0 }
end

-- 1 if version a is newer than b, -1 if it's older, 0 if they're the same.
function Updates.compare(a: { number }, b: { number }): number
	for i = 1, 3 do
		if a[i] ~= b[i] then
			return if a[i] > b[i] then 1 else -1
		end
	end
	return 0
end

-- (the most of a release's notes the banner shows: lines, and characters in all)
local NOTE_LINES, NOTE_CHARS = 8, 600

-- (s cut to at most n bytes, on a character's boundary)
local function cut(s: string, n: number): string
	if #s <= n then
		return s
	end
	local i = math.max(n, 0)
	while i > 0 and (string.byte(s, i + 1) or 0) >= 0x80 and (string.byte(s, i + 1) or 0) < 0xC0 do
		i -= 1
	end
	return string.sub(s, 1, i)
end

-- What a release's notes (body: GitHub's markdown) say is new in it: the lines of their What's New section (see
-- CHANGELOG.md and .github/workflows/release.yml), or, an older release's, GitHub's own list of its pull requests
-- (What's Changed: each without who made it and where); each item a bullet (•), with markdown's emphasis, code marks and
-- links' addresses left out. At most NOTE_LINES lines and NOTE_CHARS characters, the rest cut off (…). nil where there's
-- none.
function Updates.summary(body: any): string?
	if type(body) ~= "string" then
		return nil
	end
	local lines = string.split((string.gsub(body, "\r", "")), "\n")
	-- (the lines with anything on them under the first heading starting with name (its letters and spaces, lowercase),
	-- up to the next heading)
	local function section(name: string): { string }
		local out, inside = {}, false
		for _, line in lines do
			local heading = string.match(line, "^%s*#+%s+(.-)%s*$")
			if heading then
				if inside then
					break
				end
				inside = string.find((string.gsub(string.lower(heading), "[^%a ]", "")), "^" .. name) ~= nil
			elseif inside and string.find(line, "%S") then
				table.insert(out, line)
			end
		end
		return out
	end
	local list, generated = section("whats new"), false
	if #list == 0 then
		list, generated = section("whats changed"), true
	end
	local kept, size = {}, 0
	for _, line in list do
		local item = string.match(line, "^%s*[%-%*%+]%s+(.*)$")
		-- (GitHub's list: its items alone, not the link to every change under them)
		if generated and not item then
			continue
		end
		local text = item or line
		if generated then
			text = string.gsub(text, "%s+by%s+@%S+%s+in%s+%S+%s*$", "")
		end
		text = string.gsub(text, "%[([^%]]*)%]%([^%)]*%)", "%1")
		text = string.gsub(string.gsub(string.gsub(text, "%*%*", ""), "__", ""), "`", "")
		text = string.match(text, "^%s*(.-)%s*$") or ""
		if text ~= "" then
			text = if item then "• " .. text else text
			local room = NOTE_CHARS - size
			if #kept == NOTE_LINES or #text > room then
				table.insert(kept, if #kept < NOTE_LINES and room > 20 then cut(text, room - 3) .. "…" else "…")
				break
			end
			table.insert(kept, text)
			size += #text + 1
		end
	end
	return if #kept > 0 then table.concat(kept, "\n") else nil
end

-- (what the last check found: see FOUND_KEY)
local function found(): any
	local f = plugin:GetSetting(FOUND_KEY)
	return if type(f) == "table" then f else {}
end

-- Whether checks are made by themselves: Check For Updates on (never on a copy from the Creator Store).
function Updates.enabled(): boolean
	return not Config.CLOUD_PLUGIN and plugin:GetSetting(ON_KEY) ~= false
end

-- The latest release found, while it's newer than this copy: its version ("1.6.0") and page; nil otherwise.
function Updates.newer(): (string?, string?)
	local f = found()
	local latest, mine = Updates.parse(f.version), Updates.parse(Config.VERSION)
	if latest and mine and Updates.compare(latest, mine) > 0 then
		return f.version, if type(f.url) == "string" then f.url else PAGE
	end
	return nil, nil
end

-- (whether url is of the owner's own: see OWN_FILE, OWN_PAGE)
local function own(url: any, pattern: string): boolean
	return type(url) == "string" and string.find(url, pattern) ~= nil and not string.find(url, "..", 1, true)
end

-- What an answer says of a release, as GitHub's API has it (the website's is the same): { version ("1.6.0"), tag (nil: one no
-- address can be made of), url (its page), notes (what's new in it: see summary), asset and file (its plugin file, the new name
-- first: what it's called, and where GitHub's API keeps it; nil: it has none) }. An error where there's no release in it, or
-- where it tells of a plugin file or a page that isn't the owner's: then nothing of it is believed.
local function read(body: any): any
	local ok, data = pcall(function(): any
		return HttpService:JSONDecode(body)
	end)
	local v = if ok and type(data) == "table" then Updates.parse(data.tag_name) else nil
	if not v then
		error("there was no release in its answer", 0)
	end
	local release: any = {
		version = string.format("%d.%d.%d", v[1], v[2], v[3]),
		tag = if string.find(data.tag_name, "^[%w%.%-_]+$") then data.tag_name else nil,
		url = if data.html_url == nil then PAGE else data.html_url,
		notes = Updates.summary(data.body),
	}
	if not own(release.url, OWN_PAGE) then
		error(FOREIGN, 0)
	end
	for _, name in { ASSET, NEW_ASSET } do
		for _, a in if type(data.assets) == "table" then data.assets else {} do
			if type(a) == "table" and a.name == name and a.url ~= nil then
				if not own(a.url, OWN_FILE) then
					error(FOREIGN, 0)
				end
				release.asset, release.file = name, a.url
			end
		end
	end
	return release
end

-- how many wait for an answer now, having pressed a button (see hurried)
local waiting = 0

-- The website's answer. Asleep, it takes a minute: nobody notices as the panel opens, but whoever waits gets GitHub's after
-- PATIENCE seconds.
local function website(): string
	local since, done, ok, got = os.clock(), false, false, nil :: any
	task.spawn(function()
		ok, got = pcall(function(): string
			return HttpService:GetAsync(WEBSITE, true)
		end)
		done = true
	end)
	while not done do
		if waiting > 0 and os.clock() - since >= PATIENCE then
			error("no answer in " .. PATIENCE .. " seconds", 0)
		end
		task.wait(0.1)
	end
	if not ok then
		error(got, 0)
	end
	return got
end
-- (fn run while somebody waits for what it returns)
local function hurried(fn: (...any) -> ...any, ...: any): ...any
	waiting += 1
	local out = table.pack(pcall(fn, ...))
	waiting -= 1
	if not out[1] then
		error(out[2], 0)
	end
	return table.unpack(out, 2, out.n)
end

-- The latest release (want: the one of that version, tagged tag), as read has it: what the website says, or if that won't do,
-- for whatever reason, what GitHub says. nil, and why neither did.
local function latest(want: string?, tag: string?): (any, string?)
	local ok, theirs = pcall(function(): any
		return read(website())
	end)
	if ok and (want == nil or theirs.version == want) then
		return theirs, nil
	elseif theirs == FOREIGN then
		Config.Output.warn("SR Studios' website told of a plugin file or a page that isn't SR Studios' own, so nothing it said was "
			.. "taken. GitHub is asked instead.")
	end
	local sure, ours = pcall(function(): any
		return read(HttpService:GetAsync(REPOSITORY .. "/releases/" .. (if tag then "tags/" .. tag else "latest"), true))
	end)
	if sure then
		return ours, nil
	end
	return nil, "SR Studios' website: " .. (if ok then "it has another version" else string.sub(tostring(theirs), 1, 160)) .. "; GitHub: "
		.. string.sub(tostring(ours), 1, 160)
end

-- the request under way (one at a time: a check made meanwhile waits for it and takes its answer), and the last answer
local asking = false
local answer: any = {}

-- (the request itself, and what it found kept: see Updates.check)
local function ask(): (string?, string?, string?)
	local release, why = latest()
	-- (read only now the answer's in, so nothing kept while it was awaited is undone)
	local f = found()
	f.checked = os.time()
	if release then
		-- (the tag to find it by, for Download Update; what's new in it, for the banner's Details; the file to download by hand)
		f.version, f.url, f.tag, f.notes, f.asset = release.version, release.url, release.tag, release.notes, release.asset
	end
	plugin:SetSetting(FOUND_KEY, f)
	if not release then
		return nil, nil, why
	end
	return release.version, release.url, nil
end

-- Looks for the latest release (waiting for the answer; while another check is under way, for that one's).
-- Returns its version ("1.6.0") and page, or nil, nil and why not; kept either way, with when it was tried (what was
-- found before stays when it fails).
function Updates.check(): (string?, string?, string?)
	if asking then
		while asking do
			task.wait(0.1)
		end
		return answer.version, answer.url, answer.why
	end
	asking = true
	local ok, version: any, url: any, why: any = pcall(ask)
	asking = false
	if not ok then
		version, url, why = nil, nil, tostring(version)
	end
	answer = { version = version, url = url, why = why }
	return version, url, why
end

-- This copy's file in the Plugins folder (Studio names a plugin loaded from a file user_<its path there>, as
-- user_RoadBuilder.rbxmx); RoadBuilder.rbxmx if it can't tell.
local function fileName(): string
	local path = string.match(plugin.Name, "^user_(.+%.rbxmx?)$")
	return if path then string.match(path, "([^/\\]+)$") or ASSET else ASSET
end

-- The newer release's file, to download by hand (ASSET if the check didn't tell). Called other than this copy's, it
-- won't take its place in the Plugins folder, and Studio would load both: this copy's has to be deleted then.
local function releaseFile(): string
	return if found().asset == NEW_ASSET then NEW_ASSET else ASSET
end

-- How to save the plugin made in place of this copy's file (file), in the save window: it opens where the last one was
-- left, offering a binary model (.rbxm), so it says which folder (on Windows, typed as the file name), type and name.
local function saveSteps(file: string): string
	local kind = if string.find(file, "%.rbxmx$") then "Roblox XML Model Files (*.rbxmx)" else "Roblox Model Files (*.rbxm)"
	return "go to your Plugins folder (Plugins tab > Plugins Folder shows where; on Windows, type "
		.. "%LOCALAPPDATA%\\Roblox\\Plugins as the file name and press Enter), set Save as type to " .. kind .. " and save "
		.. "it as " .. file .. ", in place of the one there"
end

-- the banner's parts and the panel's widget (see Updates.notice); whether Check For Updates Now found the newer one
-- shown (so it shows even with checks off); the version whose save window Download Update opened, once it has (the
-- banner then says to restart Studio, if it was saved: Studio doesn't tell)
local notice: any = nil
local asked = false
local downloaded: string? = nil

-- The banner shown while a newer release is known (with checks on, or asked for) and not hidden, saying which: sliding
-- up into view as it comes, its Details folded away.
local function refresh()
	if not notice then
		return
	end
	local version, url = Updates.newer()
	local show = version ~= nil and (Updates.enabled() or asked) and plugin:GetSetting(HIDDEN_KEY) ~= version
	if version then
		local file = fileName()
		notice.title.Text = "Road Builder " .. Config.versionName(version) .. " is out"
		if downloaded == version then
			notice.have.Text = "Saved it in your Plugins folder as " .. file .. ", in place of the one there? Restart Studio "
				.. "to finish updating: Studio loads plugins only as it starts. Not there? Download Again opens the save "
				.. "window again."
			notice.download.Text = "Download Again"
		else
			notice.have.Text = "You have " .. Config.VERSION_NAME .. "."
			notice.download.Text = "Download Update"
		end
		-- (Details: what's new in it, where its notes say; how to install it, in short; and its page)
		local notes = found().notes
		notes = if type(notes) == "string" and notes ~= "" then notes else nil
		notice.whatsNew.Text = "What's new in " .. Config.versionName(version) .. ":"
		notice.notes.Text = notes or ""
		notice.whatsNew.Visible, notice.notes.Visible = notes ~= nil, notes ~= nil
		local theirs = releaseFile()
		notice.body.Text = notice.download.Text .. " gets it and opens a save window: save it in your Plugins folder as "
			.. file .. ", in place of this one, then restart Studio. Or download " .. theirs .. " yourself from its page"
			.. (if theirs == file then ":" else " (and delete " .. file .. "):")
		notice.link.Text = url
	end
	if show and not notice.card.Visible then
		notice.card.Visible = true
		notice.fold(true)
		notice.slide()
	elseif not show then
		notice.card.Visible = false
	end
end

-- (whenever the panel opens: the notice brought up to date, and the latest release looked for if it's time to and no
-- check is under way, what it found written in the Output's General Logs: see Config.Output. Not by the plugin in a running game: see Marks)
local function look()
	refresh()
	if notice and notice.widget.Enabled and Updates.enabled() and not asking and not Marks.playing()
		and os.time() - (tonumber(found().checked) or 0) >= CHECK_EVERY
	then
		task.spawn(function()
			local version, _, why = Updates.check()
			refresh()
			local latest, mine = Updates.parse(version), Updates.parse(Config.VERSION)
			local order = if version and latest and mine then Updates.compare(latest, mine) else nil
			Config.Output.log("checked for updates: " .. (if order == nil
				then "couldn't (" .. tostring(why) .. ")."
				elseif order > 0 then string.format("%s is out (you have %s).", Config.versionName(version :: string),
					Config.VERSION_NAME)
				elseif order == 0 then string.format("up to date (%s is the latest release).", Config.VERSION_NAME)
				else string.format("this copy (%s) is newer than the latest release (%s).", Config.VERSION_NAME,
					Config.versionName(version :: string))))
		end)
	end
end

--------------------------------------------------------------------------------
-- Download Update
--------------------------------------------------------------------------------

-- (a GET of url, the redirects GitHub answers with followed should Studio not follow them itself: the body, or an
-- error saying why not)
local function fetch(url: string, accept: string?): string
	for _ = 1, 5 do
		local response: any = HttpService:RequestAsync({
			Url = url,
			Method = "GET",
			Headers = if accept then { Accept = accept } else nil,
		})
		local code = tonumber(response.StatusCode) or 0
		if code >= 300 and code < 400 then
			local to: any = nil
			for k, v in response.Headers or {} do
				if string.lower(tostring(k)) == "location" then
					to = v
				end
			end
			if type(to) ~= "string" or not string.find(to, "^https://") then
				error(string.format("GitHub answered HTTP %d without saying where to", code), 0)
			end
			url, accept = to, nil
		elseif not response.Success then
			error(string.format("GitHub answered HTTP %d %s", code, tostring(response.StatusMessage or "")), 0)
		else
			return tostring(response.Body)
		end
	end
	error("GitHub sent it on too many times", 0)
end

-- (XML's escapes in text, &lt; &gt; &amp; &quot; &apos; and characters by number, made what they stand for)
local ENTITIES = { lt = "<", gt = ">", amp = "&", quot = '"', apos = "'" }
-- (where CDATA ends, written so this script's own source never holds it: Studio stops reading a script's source in a
-- model file there, see build.ps1)
local CDATA_END = "]]" .. ">"
local function unescape(s: string): string
	return (string.gsub(s, "&(#?)([xX]?)(%w+);", function(hash: string, x: string, v: string): string?
		if hash == "" then
			return if x == "" then ENTITIES[v] else nil
		end
		local n = tonumber(v, if x == "" then 10 else 16)
		return if n and n < 0x110000 and not (n >= 0xD800 and n < 0xE000) then utf8.char(n) else nil
	end))
end

-- (an element's text: its CDATA sections as they are, the rest unescaped)
local function textOf(raw: string): string
	local out, at = {}, 1
	while true do
		local open = string.find(raw, "<![CDATA[", at, true)
		if not open then
			table.insert(out, unescape(string.sub(raw, at)))
			return table.concat(out)
		end
		table.insert(out, unescape(string.sub(raw, at, open - 1)))
		local close = string.find(raw, CDATA_END, open + 9, true)
		if not close then
			error("it's cut short", 0)
		end
		table.insert(out, string.sub(raw, open + 9, close - 1))
		at = close + 3
	end
end

-- (the closing tag of the element called tag whose text starts at i: where it starts and ends, CDATA passed over)
local function closeOf(xml: string, i: number, tag: string): (number, number)
	local close = "</" .. tag .. ">"
	while true do
		local lt = string.find(xml, "<", i, true)
		if not lt then
			error("it's cut short", 0)
		end
		if string.sub(xml, lt, lt + 8) == "<![CDATA[" then
			local e = string.find(xml, CDATA_END, lt + 9, true)
			if not e then
				error("it's cut short", 0)
			end
			i = e + 3
		elseif string.sub(xml, lt, lt + #close - 1) == close then
			return lt, lt + #close - 1
		else
			i = lt + 1
		end
	end
end

-- (an attribute's value in a tag)
local function attributeOf(tag: string, name: string): string?
	local v = string.match(tag, "%s" .. name .. '%s*=%s*"([^"]*)"') or string.match(tag, "%s" .. name .. "%s*=%s*'([^']*)'")
	return if v then unescape(v) else nil
end

-- The instances a model file (.rbxmx, Roblox's XML) holds: { class, name, source, enabled, children } each, the
-- outermost in order. Only what a plugin's scripts need is read (their names, sources and whether they're disabled:
-- enabled false); any other property is left out.
local function parseModel(xml: string): { any }
	local roots, open = {}, {}
	local properties = false
	local i = 1
	while true do
		local lt = string.find(xml, "<", i, true)
		if not lt then
			break
		end
		local comment = string.sub(xml, lt, lt + 3) == "<!--"
		if comment or string.sub(xml, lt, lt + 8) == "<![CDATA[" then
			-- (a comment, or CDATA outside a property's text: passed over)
			local _, e = string.find(xml, if comment then "-->" else CDATA_END, lt + (if comment then 4 else 9), true)
			if not e then
				error("it's cut short", 0)
			end
			i = e + 1
		else
			local gt = string.find(xml, ">", lt + 1, true)
			if not gt then
				error("it's cut short", 0)
			end
			local tag = string.sub(xml, lt + 1, gt - 1)
			i = gt + 1
			local slash, name = string.match(tag, "^(/?)([%w_:%.%-]+)")
			local empty = string.sub(tag, -1) == "/"
			local item = open[#open]
			if name == "Item" then
				if slash == "/" then
					if not item then
						error("it isn't a model file", 0)
					end
					table.remove(open)
				else
					local node = { class = attributeOf(tag, "class") or "", name = "", children = {} }
					table.insert(if item then item.children else roots, node)
					if not empty then
						table.insert(open, node)
					end
				end
				properties = false
			elseif name == "Properties" then
				properties = slash == "" and not empty
			elseif properties and item and slash == "" then
				-- (a property: its value is the element's text, up to its closing tag)
				local value = ""
				if not empty then
					local s, e = closeOf(xml, i, name :: string)
					value = string.sub(xml, i, s - 1)
					i = e + 1
				end
				local property = attributeOf(tag, "name")
				if property == "Name" then
					item.name = textOf(value)
				elseif property == "Source" then
					item.source = textOf(value)
				elseif property == "Disabled" then
					item.enabled = textOf(value) ~= "true"
				elseif property == "Enabled" then
					item.enabled = textOf(value) ~= "false"
				end
			end
		end
	end
	if #open > 0 then
		error("it's cut short", 0)
	end
	return roots
end

-- (what Download Update makes of a plugin file: its scripts, and folders of them; anything else needs installing by
-- hand)
local MAKES = { Script = true, LocalScript = true, ModuleScript = true, Folder = true }

-- (why the model a plugin file holds (see parseModel) can't be installed from here, or nil: it must be one Script, of
-- scripts and folders only, its Config saying it's version)
local function unfit(roots: { any }, version: string): string?
	if #roots ~= 1 or roots[1].class ~= "Script" then
		return "it isn't a plugin file"
	end
	local function other(node: any): string?
		if not MAKES[node.class] then
			return node.class
		end
		for _, child in node.children do
			local found = other(child)
			if found then
				return found
			end
		end
		return nil
	end
	local class = other(roots[1])
	if class then
		return "it holds a " .. class .. ", which only installing it by hand brings"
	end
	for _, child in roots[1].children do
		local v = if child.name == "Config" then string.match(child.source or "", '\nlocal VERSION = "(%d+%.%d+%.%d+)"') else nil
		if v and v ~= version then
			return "it's " .. Config.versionName(v) .. ", not " .. Config.versionName(version)
		end
	end
	return nil
end

-- (the instances a node of the model describes, made; an error should Studio not let Road Builder write a script)
local function make(node: any): Instance
	local inst: any = Instance.new(node.class)
	inst.Name = node.name
	if node.class ~= "Folder" then
		inst.Source = node.source or ""
		if node.enabled == false and node.class ~= "ModuleScript" then
			inst.Enabled = false
		end
	end
	for _, child in node.children do
		make(child).Parent = inst
	end
	return inst
end

-- (root put in the place, selected and offered in the save window as file, then taken out again and the selection put
-- back: false if Studio says it wasn't saved; true otherwise, as Studio says for a window closed unsaved too. It's in
-- the place only meanwhile, in an undo recording cancelled after (no undo step), and taken out too should Studio unload
-- the plugin while the window is open, as when the place is closed.)
local function offer(root: Instance, file: string): boolean
	local before = Selection:Get()
	local began, recording = pcall(ChangeHistoryService.TryBeginRecording, ChangeHistoryService, "Download Road Builder")
	local done = false
	local function finish()
		if done then
			return
		end
		done = true
		if began and recording then
			pcall(ChangeHistoryService.FinishRecording, ChangeHistoryService, recording,
				Enum.FinishRecordingOperation.Cancel)
		end
		root:Destroy()
		pcall(function()
			Selection:Set(before)
		end)
	end
	local unloading = plugin.Unloading:Connect(finish)
	local ok, saved = pcall(function(): boolean
		root.Parent = game:GetService("ServerStorage")
		Selection:Set({ root })
		-- (the name without its type: given RoadBuilder.rbxmx, Studio would offer rbxmx.rbxm)
		return plugin:PromptSaveSelectionAsync(string.match(file, "^(.+)%.[^%.]+$") or file) ~= false
	end)
	unloading:Disconnect()
	finish()
	if not ok then
		error(saved, 0)
	end
	return saved
end

-- Download Update: the newer release found, got from GitHub, made here and offered in a save window (see the
-- header), saying how it goes with say.
function Updates.download(say: (string) -> ())
	local version = Updates.newer()
	if not version or Config.CLOUD_PLUGIN then
		say("There's no newer Road Builder to download: Check For Updates Now (More > Updates) looks again.")
		return
	end
	local f = found()
	local tag = if type(f.tag) == "string" and string.find(f.tag, "^[%w%.%-_]+$") then f.tag else "v" .. version
	local name = "Road Builder " .. Config.versionName(version)
	local file, theirs = fileName(), releaseFile()
	local byHand = " Or get it by hand: open the link under the banner's Details in your browser and download " .. theirs
		.. " there" .. (if theirs == file then "." else " (put it in your Plugins folder and delete " .. file .. ").")
	say("Downloading " .. name .. " from GitHub... (Studio may ask whether Road Builder may reach GitHub and its download "
		.. "server, and write scripts: allow all of it.)")
	local got, xml = pcall(function(): string
		local release, why = hurried(latest, version, tag)
		if not release then
			error(why, 0)
		elseif not release.file then
			error("its release has no " .. NEW_ASSET .. " or " .. ASSET, 0)
		end
		return fetch(release.file, "application/octet-stream")
	end)
	if not got then
		say("Couldn't download " .. name .. " (" .. tostring(xml) .. "). If Studio asked whether Road Builder may reach "
			.. "SR Studios' website or GitHub (sr-studios.onrender.com, api.github.com, release-assets.githubusercontent.com), "
			.. "allow it (Plugins tab > Manage Plugins changes it later) and press Download Update again." .. byHand)
		return
	end
	local read, roots = pcall(parseModel, xml)
	local why = if read then unfit(roots, version) else tostring(roots)
	if why then
		say("The file downloaded for " .. name .. " can't be installed from here (" .. why .. ")." .. byHand)
		return
	end
	local made, root = pcall(make, roots[1])
	if not made then
		say("Studio didn't let Road Builder write the scripts of " .. name .. " (" .. tostring(root) .. "): allow Script "
			.. "Injection for Road Builder (Plugins tab > Manage Plugins) and press Download Update again." .. byHand)
		return
	end
	say(name .. " is downloaded: in the save window, " .. saveSteps(file) .. ".")
	if offer(root, file) then
		downloaded = version
		refresh()
		say("If you saved " .. name .. " in your Plugins folder as " .. file .. ", restart Studio to finish updating (Studio "
			.. "loads plugins only as it starts); if not, press Download Again.")
	else
		say(name .. " wasn't saved (the save window was closed): press Download Update to try again.")
	end
end

-- (how long the banner takes to slide up into view, in seconds)
local SLIDE_TIME = 0.3

-- The banner, at the bottom of the panel's footer (below the tutorial and the status), and the checks made by
-- themselves (each time the panel opens, and a moment after Studio starts with it open). Coloured like Studio's main
-- buttons, it says which version is out over the one you have, with Download Update, Details (unfolding what's new in
-- it, how to install it in short, and the release's page, to copy: clicked, all of it selected) and × (Hide: until a
-- newer version still). It
-- slides up into view as it comes, and again each time the panel opens while it shows (see slide). ui: the panel's
-- footer, theme, newLabel, setStatus, run (an action, as the panel's buttons run them) and widget. A copy from the
-- Creator Store has neither.
function Updates.notice(ui: any)
	if Config.CLOUD_PLUGIN then
		return
	end
	local C = Enum.StudioStyleGuideColor
	-- (the banner inside a frame clipping it, as tall as it but while it slides up)
	local card = Instance.new("Frame")
	card.Name = "Update"
	card.LayoutOrder = 3
	card.Size = UDim2.fromScale(1, 0)
	card.BackgroundTransparency = 1
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.Visible = false
	local banner = Instance.new("Frame")
	banner.Name = "Banner"
	banner.Size = UDim2.fromScale(1, 0)
	banner.AutomaticSize = Enum.AutomaticSize.Y
	banner.BorderSizePixel = 0
	ui.theme(banner, "BackgroundColor3", C.DialogMainButton)
	banner.Parent = card
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = banner
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 8), UDim.new(0, 6)
	inset.PaddingTop, inset.PaddingBottom = UDim.new(0, 5), UDim.new(0, 8)
	inset.Parent = banner
	local function list(parent: Instance, across: boolean)
		local l = Instance.new("UIListLayout")
		l.FillDirection = if across then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
		l.SortOrder = Enum.SortOrder.LayoutOrder
		l.Padding = UDim.new(0, if across then 6 else 4)
		l.Parent = parent
	end
	list(banner, false)
	local function frame(name: string, order: number, parent: Instance): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.LayoutOrder = order
		f.BackgroundTransparency = 1
		f.Size = UDim2.fromScale(1, 0)
		f.AutomaticSize = Enum.AutomaticSize.Y
		f.Parent = parent
		return f
	end
	-- (its text, coloured as the main buttons' is)
	local function label(name: string, order: number, bold: boolean, parent: Instance): TextLabel
		local l = ui.newLabel("", bold, C.DialogMainButtonText)
		l.Name = name
		l.LayoutOrder = order
		l.Size = UDim2.fromScale(1, 0)
		l.AutomaticSize = Enum.AutomaticSize.Y
		l.Parent = parent
		return l
	end
	-- which version is out, × beside it; then the one you have (or, downloaded, to restart Studio)
	local top = frame("Top", 1, banner)
	local title = label("Title", 1, true, top)
	title.Size = UDim2.new(1, -24, 0, 0)
	local hide = Instance.new("TextButton")
	hide.Name = "Hide"
	hide.Text = "×"
	hide.AnchorPoint = Vector2.new(1, 0)
	hide.Position = UDim2.fromScale(1, 0)
	hide.Size = UDim2.fromOffset(20, 20)
	hide.BackgroundTransparency = 1
	hide.Font = Enum.Font.SourceSansBold
	hide.TextSize = 22
	ui.theme(hide, "TextColor3", C.DialogMainButtonText)
	hide.Parent = top
	local have = label("Have", 2, false, banner)
	-- Download Update and Details, side by side
	local strip = Instance.new("Frame")
	strip.Name = "Actions"
	strip.LayoutOrder = 3
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.new(1, 0, 0, 24)
	strip.Parent = banner
	list(strip, true)
	local function button(name: string, order: number, size: UDim2, bold: boolean): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.LayoutOrder = order
		b.Size = size
		b.Font = if bold then Enum.Font.SourceSansBold else Enum.Font.SourceSansSemibold
		b.TextSize = 14
		b.BorderSizePixel = 0
		ui.theme(b, "BackgroundColor3", C.DialogButton)
		ui.theme(b, "TextColor3", C.DialogButtonText)
		b.Parent = strip
		return b
	end
	local download = button("Download", 1, UDim2.new(1, -86, 1, 0), true)
	download.Text = "Download Update"
	download.MouseButton1Click:Connect(function()
		ui.run(function()
			Updates.download(ui.setStatus)
		end)
	end)
	local more = button("Details", 2, UDim2.new(0, 80, 1, 0), false)
	-- (unfolded by Details: what's new in it, how to get it, and the release's page)
	local steps = frame("Steps", 4, banner)
	list(steps, false)
	local whatsNew = label("WhatsNew", 1, true, steps)
	whatsNew.TextSize = 14
	local notes = label("Notes", 2, false, steps)
	local body = label("Body", 3, false, steps)
	local link = Instance.new("TextBox")
	link.Name = "Link"
	link.LayoutOrder = 4
	link.Size = UDim2.new(1, 0, 0, 22)
	link.ClipsDescendants = true
	link.Font = Enum.Font.SourceSans
	link.TextSize = 14
	link.TextXAlignment = Enum.TextXAlignment.Left
	link.ClearTextOnFocus = false
	link.TextEditable = false
	link.BorderSizePixel = 0
	ui.theme(link, "BackgroundColor3", C.InputFieldBackground)
	ui.theme(link, "TextColor3", C.LinkText)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 6), UDim.new(0, 6)
	pad.Parent = link
	link.Focused:Connect(function()
		link.SelectionStart = 1
		link.CursorPosition = #link.Text + 1
	end)
	link.Parent = steps
	local function fold(folded: boolean)
		steps.Visible = not folded
		more.Text = if folded then "Details" else "Less"
	end
	fold(true)
	more.MouseButton1Click:Connect(function()
		fold(steps.Visible)
	end)
	hide.MouseButton1Click:Connect(function()
		plugin:SetSetting(HIDDEN_KEY, (Updates.newer()) or "")
		asked = false
		refresh()
		ui.setStatus("Update banner hidden: it shows again once a newer version than that is out (or at once with Check "
			.. "For Updates Now, More > Updates).")
	end)
	-- Sliding up into view: the frame round it as tall as the banner shows of it, from none of it to all of it over
	-- SLIDE_TIME, easing out (the banner's height as laid out each frame), then kept as tall as it is (Details unfolded
	-- or not, the panel made narrower or wider).
	local sliding: number? = nil
	local slides = 0
	local function fit()
		if sliding == nil then
			card.Size = UDim2.new(1, 0, 0, math.ceil(banner.AbsoluteSize.Y))
		end
	end
	local function slide()
		slides += 1
		local mine = slides
		sliding = mine
		card.Size = UDim2.fromScale(1, 0)
		task.spawn(function()
			local t = 0
			while t < SLIDE_TIME do
				t += task.wait()
				if sliding ~= mine then
					return
				end
				local k = 1 - (1 - math.min(t / SLIDE_TIME, 1)) ^ 3
				card.Size = UDim2.new(1, 0, 0, math.ceil(banner.AbsoluteSize.Y * k))
			end
			sliding = nil
			fit()
		end)
	end
	banner:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	card.Parent = ui.footer
	notice = {
		card = card, title = title, have = have, whatsNew = whatsNew, notes = notes, body = body, download = download,
		link = link, widget = ui.widget, fold = fold, slide = slide,
	}
	ui.widget:GetPropertyChangedSignal("Enabled"):Connect(function()
		if ui.widget.Enabled and card.Visible then
			slide()
		end
		look()
	end)
	task.delay(3, look)
	refresh()
end
-- Looks at once (Check For Updates Now; it waits for the answer), saying what it found with say: a newer release shows
-- its banner (with checks off too, or hidden before).
function Updates.checkNow(say: (string) -> ())
	say("Looking for the latest Road Builder...")
	local version, _, why = hurried(Updates.check)
	local latest, mine = Updates.parse(version), Updates.parse(Config.VERSION)
	if not (version and latest and mine) then
		say("Couldn't check for updates (" .. tostring(why) .. "). If Studio asked whether Road Builder may reach "
			.. "them (sr-studios.onrender.com, api.github.com), allow it (Plugins tab > Manage Plugins changes it later). The releases "
			.. "are at " .. PAGE .. ".")
		refresh()
		return
	end
	local order = Updates.compare(latest, mine)
	if order > 0 then
		plugin:SetSetting(HIDDEN_KEY, "")
		asked = true
		say(string.format("Road Builder %s is out (you have %s): Download Update, in the banner at the bottom of the panel, "
			.. "gets it.", Config.versionName(version), Config.VERSION_NAME))
	elseif order == 0 then
		say(string.format("Road Builder is up to date: %s is the latest release.", Config.VERSION_NAME))
	else
		say(string.format("This copy (%s) is newer than the latest release (%s).", Config.VERSION_NAME,
			Config.versionName(version)))
	end
	refresh()
end

-- Check For Updates turned on or off: off, no check is made by itself and the banner hides; on, one is made when due.
function Updates.setEnabled(on: boolean)
	plugin:SetSetting(ON_KEY, on)
	asked = false
	look()
end

return Updates
