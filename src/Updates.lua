--[[
	Updates: Telling when a newer Road Builder is out. A copy installed from a file (README: Install) never updates
	itself, so the panel asks GitHub for the repository's latest release (check: GitHub's API, its version and page)
	whenever it's opened, at most every CHECK_EVERY seconds (Check For Updates, Advanced tab: on by default, this
	computer's own choice, kept in the plugin's settings like Preview Windows), or at once (checkNow: Check For Updates
	Now). While the latest release is newer than this copy, a notice shows above the status (notice): the version out
	and the one you have, how to install it, the release's page to copy, and Hide (until a newer one still). What was
	found is kept in the plugin's settings, so the notice shows at once the next time. The first request may make Studio
	ask to let the plugin reach api.github.com (Manage Plugins changes that later); one that fails changes nothing (only
	Check For Updates Now says why; with General Logs on, see Config.Output, each check made by itself writes what it
	found in the Output). Nothing but the request itself is sent.
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)

local plugin = PluginRef.plugin
local HttpService = game:GetService("HttpService")

local REPOSITORY = "ScripterRickster/Road-Builder"
local API = "https://api.github.com/repos/" .. REPOSITORY .. "/releases/latest"
local PAGE = "https://github.com/" .. REPOSITORY .. "/releases/latest"
-- the plugin's settings kept: Check For Updates (false: off), what the last check found ({ version, url, checked: the
-- os.time() it was tried }) and the version whose notice was hidden
local ON_KEY, FOUND_KEY, HIDDEN_KEY = "RoadBuilder_CheckUpdates", "RoadBuilder_LatestRelease", "RoadBuilder_UpdateHidden"
-- seconds between the checks made by themselves (GitHub answers a computer 60 times an hour)
local CHECK_EVERY = 6 * 60 * 60

local Updates: any = {}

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

-- (what the last check found: see FOUND_KEY)
local function found(): any
	local f = plugin:GetSetting(FOUND_KEY)
	return if type(f) == "table" then f else {}
end

function Updates.enabled(): boolean
	return plugin:GetSetting(ON_KEY) ~= false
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

-- the request under way (one at a time: a check made meanwhile waits for it and takes its answer), and the last answer
local asking = false
local answer: any = {}

-- (the request itself, and what it found kept: see Updates.check)
local function ask(): (string?, string?, string?)
	local ok, body = pcall(function(): string
		return HttpService:GetAsync(API, true)
	end)
	local version: string?, url: string?, why: string? = nil, nil, nil
	if ok then
		local decoded, data = pcall(function(): any
			return HttpService:JSONDecode(body)
		end)
		local v = if decoded and type(data) == "table" then Updates.parse(data.tag_name) else nil
		if v then
			version = string.format("%d.%d.%d", v[1], v[2], v[3])
			url = if type(data.html_url) == "string" and string.find(data.html_url, "^https://github%.com/")
				then data.html_url
				else PAGE
		else
			why = "GitHub's answer had no release in it"
		end
	else
		why = string.sub(tostring(body), 1, 200)
	end
	-- (read only now the answer's in, so nothing kept while it was awaited is undone)
	local f = found()
	f.checked = os.time()
	if version then
		f.version, f.url = version, url
	end
	plugin:SetSetting(FOUND_KEY, f)
	return version, url, why
end

-- Asks GitHub for the latest release (waiting for the answer; while another check is under way, for that one's).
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

-- the notice's parts and the panel's widget (see Updates.notice); whether Check For Updates Now found the newer one
-- shown (so it shows even with checks off)
local notice: any = nil
local asked = false

-- The notice shown while a newer release is known (with checks on, or asked for) and not hidden, saying which.
local function refresh()
	if not notice then
		return
	end
	local version, url = Updates.newer()
	notice.card.Visible = version ~= nil and (Updates.enabled() or asked) and plugin:GetSetting(HIDDEN_KEY) ~= version
	if version then
		notice.title.Text = "Road Builder " .. Config.versionName(version) .. " is out"
		notice.body.Text = "You have " .. Config.VERSION_NAME .. ". To update: open the link below in your browser (click "
			.. "it, then copy it), download RoadBuilder.rbxmx from that release, put it in your Plugins folder (Plugins tab "
			.. "> Plugins Folder) in place of the one there, and restart Studio."
			-- (a copy from the Creator Store: see Config.CLOUD_PLUGIN)
			.. (if Config.CLOUD_PLUGIN
				then " Then turn this Creator Store copy off (Plugins tab > Manage Plugins), so you don't have two."
				else "")
		notice.link.Text = url
	end
end

-- (whenever the panel opens: the notice brought up to date, and the latest release looked for if it's time to and no
-- check is under way, what it found written in the Output's General Logs: see Config.Output)
local function look()
	refresh()
	if notice and notice.widget.Enabled and Updates.enabled() and not asking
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

-- The notice, above the tutorial and the status in the panel's footer, and the checks made by themselves (each time the
-- panel opens, and a moment after Studio starts with it open). ui: the panel's footer, theme, newLabel, setStatus and
-- widget.
function Updates.notice(ui: any)
	local C = Enum.StudioStyleGuideColor
	local card = Instance.new("Frame")
	card.Name = "Update"
	card.LayoutOrder = 0
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BorderSizePixel = 1
	card.Visible = false
	ui.theme(card, "BackgroundColor3", C.Titlebar)
	ui.theme(card, "BorderColor3", C.DialogMainButton)
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft, inset.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	inset.PaddingTop, inset.PaddingBottom = UDim.new(0, 6), UDim.new(0, 8)
	inset.Parent = card
	local lines = Instance.new("UIListLayout")
	lines.SortOrder = Enum.SortOrder.LayoutOrder
	lines.Padding = UDim.new(0, 4)
	lines.Parent = card
	local labels = {}
	for k, name in { "Title", "Body" } do
		local l = ui.newLabel("", k == 1, if k == 1 then C.MainText else C.DimmedText)
		l.Name = name
		l.LayoutOrder = k
		l.Size = UDim2.fromScale(1, 0)
		l.AutomaticSize = Enum.AutomaticSize.Y
		l.Parent = card
		labels[k] = l
	end
	-- (the release's page, to copy: clicked, all of it selected)
	local link = Instance.new("TextBox")
	link.Name = "Link"
	link.LayoutOrder = 3
	link.Size = UDim2.new(1, 0, 0, 22)
	link.ClipsDescendants = true
	link.Font = Enum.Font.SourceSans
	link.TextSize = 14
	link.TextXAlignment = Enum.TextXAlignment.Left
	link.ClearTextOnFocus = false
	link.TextEditable = false
	link.BorderSizePixel = 1
	ui.theme(link, "BackgroundColor3", C.InputFieldBackground)
	ui.theme(link, "BorderColor3", C.Border)
	ui.theme(link, "TextColor3", C.LinkText)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 6), UDim.new(0, 6)
	pad.Parent = link
	link.Focused:Connect(function()
		link.SelectionStart = 1
		link.CursorPosition = #link.Text + 1
	end)
	link.Parent = card
	local hide = Instance.new("TextButton")
	hide.Name = "Hide"
	hide.LayoutOrder = 4
	hide.Size = UDim2.new(1, 0, 0, 24)
	hide.Font = Enum.Font.SourceSansSemibold
	hide.TextSize = 14
	hide.BorderSizePixel = 1
	hide.Text = "Hide Until A Newer Version"
	ui.theme(hide, "BackgroundColor3", C.Button)
	ui.theme(hide, "TextColor3", C.ButtonText)
	ui.theme(hide, "BorderColor3", C.ButtonBorder)
	hide.MouseButton1Click:Connect(function()
		plugin:SetSetting(HIDDEN_KEY, (Updates.newer()) or "")
		asked = false
		refresh()
		ui.setStatus("Update notice hidden: it shows again once a newer version than that is out (or at once with Check "
			.. "For Updates Now, Advanced tab).")
	end)
	hide.Parent = card
	card.Parent = ui.footer
	notice = { card = card, title = labels[1], body = labels[2], link = link, widget = ui.widget }
	ui.widget:GetPropertyChangedSignal("Enabled"):Connect(look)
	task.delay(3, look)
	refresh()
end

-- Looks at once (Check For Updates Now; it waits for the answer), saying what it found with say: a newer release shows
-- its notice (with checks off too, or hidden before).
function Updates.checkNow(say: (string) -> ())
	say("Looking on GitHub for the latest Road Builder...")
	local version, _, why = Updates.check()
	local latest, mine = Updates.parse(version), Updates.parse(Config.VERSION)
	if not (version and latest and mine) then
		say("Couldn't check for updates (" .. tostring(why) .. "). If Studio asked whether Road Builder may reach "
			.. "api.github.com, allow it (Plugins tab > Manage Plugins changes it later). The releases are at " .. PAGE .. ".")
		refresh()
		return
	end
	local order = Updates.compare(latest, mine)
	if order > 0 then
		plugin:SetSetting(HIDDEN_KEY, "")
		asked = true
		say(string.format("Road Builder %s is out (you have %s): the notice at the bottom of the panel says how to get it.",
			Config.versionName(version), Config.VERSION_NAME))
	elseif order == 0 then
		say(string.format("Road Builder is up to date: %s is the latest release.", Config.VERSION_NAME))
	else
		say(string.format("This copy (%s) is newer than the latest release (%s).", Config.VERSION_NAME,
			Config.versionName(version)))
	end
	refresh()
end

-- Check For Updates turned on or off: off, no check is made by itself and the notice hides; on, one is made when due.
function Updates.setEnabled(on: boolean)
	plugin:SetSetting(ON_KEY, on)
	asked = false
	look()
end

return Updates
