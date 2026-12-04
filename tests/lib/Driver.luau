--!nocheck
--[[
	Drives the plugin's panel as a user would, in a mock Studio session (see mock/Runtime): opens it from its toolbar
	button, switches tabs, sets fields by their labels, presses buttons, selects parts and clicks points into the
	viewport. Only what a user could see can be used (the panel open, the tab shown, the section not hidden). After
	every action it checks that nothing went wrong: an error in a plugin thread, an "Error:" status, or the plugin's
	own error warning fails the test, with the message.
]]

local DataTypes = require("../mock/DataTypes")
local Instances = require("../mock/Instances")

local K = Instances.K
local Vector3 = DataTypes.Vector3

local Driver = {}
Driver.__index = Driver

function Driver.new(rt)
	local self = setmetatable({ rt = rt, world = rt.world, seenErrors = 0, seenLog = 0, expecting = nil, notes = {} }, Driver)
	return self
end

local function fire(inst, event, ...)
	Instances.signalFor(inst, inst[K], event):_fire(...)
end
Driver.fire = fire

function Driver:fail(msg)
	error(msg, 0)
end

-- Fails on anything new that went wrong (or, with expect, requires it).
function Driver:check(context)
	self.rt:flush()
	local problems = {}
	local errors = self.rt:errors()
	for i = self.seenErrors + 1, #errors do
		table.insert(problems, "thread error: " .. errors[i])
	end
	self.seenErrors = #errors
	local log = self.world.log
	for i = self.seenLog + 1, #log do
		local l = log[i]
		if l.kind == "warn" and l.text:find("^%[Road Builder%]") then
			table.insert(problems, "plugin error: " .. l.text)
		end
	end
	self.seenLog = #log
	local status = self:status()
	if status and status:find("^Error:") and status ~= self.lastErrorStatus then
		self.lastErrorStatus = status
		table.insert(problems, "status: " .. status)
	end
	if #problems > 0 then
		if self.expecting then
			self.expecting.got = problems
			return
		end
		self:fail(string.format("%s:\n  %s", context or "action", table.concat(problems, "\n  ")))
	end
end

-- Runs fn, which must end in an error the plugin reports (matching pattern, if given).
function Driver:expectError(pattern, fn)
	self.expecting = {}
	local ok, err = pcall(fn)
	local got = self.expecting.got
	self.expecting = nil
	if not ok then
		error(err, 0)
	end
	if not got then
		self:fail("expected the plugin to report an error" .. (if pattern then " matching '" .. pattern .. "'" else ""))
	end
	if pattern then
		for _, p in got do
			if p:find(pattern) then
				return p
			end
		end
		self:fail("expected an error matching '" .. pattern .. "', got:\n  " .. table.concat(got, "\n  "))
	end
	return got[1]
end

--------------------------------------------------------------------------------
-- The panel
--------------------------------------------------------------------------------

function Driver:widget()
	return self.world.widgets.RoadBuilderPanel or self:fail("the plugin made no RoadBuilderPanel widget")
end

function Driver:footer()
	for _, c in self:widget():GetChildren() do
		if c.ClassName == "Frame" and c:FindFirstChild("Tutorial") then
			return c
		end
	end
	self:fail("no status footer in the panel")
end

function Driver:status()
	local w = self.world.widgets.RoadBuilderPanel
	if not w then
		return nil
	end
	for _, c in w:GetChildren() do
		if c.ClassName == "Frame" then
			for _, l in c:GetChildren() do
				if l.ClassName == "TextLabel" then
					return l.Text
				end
			end
		end
	end
	return nil
end

-- Whether a user can see (and so click) a panel element.
function Driver:visible(gui)
	local w = self:widget()
	if not w.Enabled then
		return false
	end
	local p = gui
	while p and p ~= w do
		if p:IsA("GuiObject") and not p.Visible then
			return false
		end
		p = p.Parent
	end
	return p == w
end

-- Opens the panel from its toolbar button (as clicking Road Builder in the Plugins tab).
function Driver:open()
	local w = self:widget()
	if not w.Enabled then
		local button = self.world.toolbarButtons[1] or self:fail("the plugin made no toolbar button")
		fire(button, "Click")
		self:check("opening the panel")
	end
	if not w.Enabled then
		self:fail("the toolbar button didn't open the panel")
	end
end

function Driver:click(gui, context)
	if not self:visible(gui) then
		self:fail(string.format("can't click '%s': it isn't visible", tostring(gui.Text)))
	end
	fire(gui, "MouseButton1Click")
	self:check(context or ("clicking '" .. tostring(gui.Text) .. "'"))
end

function Driver:rightClick(gui, context)
	if not self:visible(gui) then
		self:fail(string.format("can't right-click '%s': it isn't visible", tostring(gui.Text)))
	end
	fire(gui, "MouseButton2Click")
	self:check(context or ("right-clicking '" .. tostring(gui.Text) .. "'"))
end

function Driver:tab(name)
	self:open()
	for _, bar in self:widget():GetChildren() do
		if bar.ClassName == "Frame" then
			local b = bar:FindFirstChild(name)
			if b and b.ClassName == "TextButton" then
				self:click(b, "opening tab " .. name)
				self.currentTab = name
				return
			end
		end
	end
	self:fail("no tab named " .. name)
end

function Driver:page(name)
	local scroll = self:widget():FindFirstChildOfClass("ScrollingFrame")
	return scroll:FindFirstChild(name) or self:fail("no tab page " .. name)
end

-- A visible button on the open tab (or anywhere in the panel, with anywhere) whose text is text (or matches it).
function Driver:findButton(text, anywhere)
	local root = if anywhere then self:widget() else self:page(self.currentTab or "Build")
	local found
	for _, d in root:GetDescendants() do
		if d.ClassName == "TextButton" and (d.Text == text or d.Text:find(text)) and self:visible(d) then
			if d.Text == text then
				return d
			end
			found = found or d
		end
	end
	return found
end

function Driver:button(text, tab)
	if tab then
		self:tab(tab)
	end
	self:open()
	local b = self:findButton(text) or self:findButton(text, true)
	if not b then
		self:fail(string.format("no visible button '%s' (tab %s)", text, tostring(self.currentTab)))
	end
	self:click(b)
	return self:status()
end

-- The control of the field labelled label on a tab (its row: the label and a box or button beside it).
function Driver:field(tab, label)
	self:tab(tab)
	for _, d in self:page(tab):GetDescendants() do
		if d.ClassName == "TextLabel" and d.Text == label and self:visible(d) then
			for _, c in d.Parent:GetChildren() do
				if (c.ClassName == "TextBox" or c.ClassName == "TextButton") and c.Position.X.Scale > 0.5 and c.Name ~= "Swatch" then
					return c
				end
			end
		end
	end
	self:fail(string.format("no visible field '%s' on the %s tab", label, tab))
end

local function typeInto(self, box, text, context)
	if not self:visible(box) then
		self:fail("can't type into a hidden box: " .. context)
	end
	fire(box, "Focused")
	box.Text = text
	fire(box, "FocusLost", true, nil)
	self:check(context)
end

-- Sets a field as a user would: types into a box (numbers, text, "r, g, b"), flips a toggle, steps a choice, or picks
-- from a material list.
function Driver:set(tab, label, value)
	local c = self:field(tab, label)
	local context = string.format("setting %s > %s to %s", tab, label, tostring(value))
	if c.ClassName == "TextBox" then
		local text = if type(value) == "table" then string.format("%d, %d, %d", value[1], value[2], value[3]) else tostring(value)
		typeInto(self, c, text, context)
		return
	end
	local text = c.Text
	if text == "On" or text == "Off" then
		local want = if value then "On" else "Off"
		if c.Text ~= want then
			self:click(c, context)
		end
		if c.Text ~= want then
			self:fail(context .. ": the toggle didn't change")
		end
		return
	end
	if text:match("^< .* >$") then
		for _ = 1, 40 do
			if c.Text == "< " .. tostring(value) .. " >" then
				return
			end
			self:click(c, context)
		end
		self:fail(context .. ": not one of the choices (last shown: " .. c.Text .. ")")
	end
	-- a material list: drop it down and pick the entry
	self:click(c, context .. " (opening the list)")
	local list = c.Parent:FindFirstChild("List") or self:fail(context .. ": no list dropped down")
	local entry = list:FindFirstChild(tostring(value)) or self:fail(context .. ": not in the list")
	self:click(entry, context)
end

function Driver:get(tab, label)
	return self:field(tab, label).Text
end

-- The Build tab's kind: "Road", "Ramp" or "Roundabout".
function Driver:kind(kind)
	local want = if kind == "Ramp" then "< Highway Ramp >" elseif kind == "Roundabout" then "< Roundabout >" else "< Road >"
	local c = self:field("Build", "Build")
	for _ = 1, 4 do
		if c.Text == want then
			return
		end
		self:click(c, "choosing to build " .. kind)
	end
	self:fail("couldn't choose to build " .. kind)
end

--------------------------------------------------------------------------------
-- The place: parts, selection, clicks in the viewport, undo
--------------------------------------------------------------------------------

-- (a user's own edit in Studio: one undo step of its own, as Studio records the user's changes)
function Driver:userEdit(name, fn)
	local chs = self.rt.game:GetService("ChangeHistoryService")
	local id = chs:TryBeginRecording(name)
	local result = fn()
	if id then
		chs:FinishRecording(id, self.rt.Enum.FinishRecordingOperation.Commit)
	end
	return result
end

function Driver:part(name, position, parent, size)
	return self:userEdit("Insert Part", function()
		local p = Instances.create(self.world, "Part")
		p.Name = name
		p.Anchored = true
		p.Size = size or Vector3.new(1, 1, 1)
		p.Position = position
		p.Parent = parent or self.rt.workspace
		return p
	end)
end

-- A Folder of waypoint parts named 1, 2, ... at points (as a user lays out a road's points).
function Driver:pointsFolder(points, name)
	return self:userEdit("Insert Points", function()
		local folder = Instances.create(self.world, "Folder")
		self.folders = (self.folders or 0) + 1
		folder.Name = name or ("TestPoints" .. self.folders)
		for i, p in points do
			local part = Instances.create(self.world, "Part")
			part.Name = tostring(i)
			part.Anchored = true
			part.Size = Vector3.new(1, 1, 1)
			part.Position = p
			part.Parent = folder
		end
		folder.Parent = self.rt.workspace
		return folder
	end)
end

function Driver:select(list)
	self.rt.game:GetService("Selection"):Set(list)
	self:check("selecting")
end

function Driver:selection()
	return self.rt.game:GetService("Selection"):Get()
end

-- Builds from points by selecting them (in a numbered Folder) and pressing the Build tab's "... From Selection".
function Driver:buildFrom(points)
	local folder = self:pointsFolder(points)
	self:select({ folder })
	self:tab("Build")
	local b = self:findButton("From Selection") or self:findButton("At Selection") or self:fail("no Build From Selection button")
	self:click(b)
	return self:status()
end

-- A click in the viewport onto whatever lies under point (the mouse ray straight down onto it).
function Driver:clickAt(point)
	local mouse = self.world.mouse or self:fail("the plugin never asked for the mouse")
	mouse[K].extra.unitRay = DataTypes.Ray.new(point + Vector3.new(0, 300, 0), Vector3.new(0, -1, 0))
	fire(mouse, "Button1Down")
	self:check(string.format("clicking the viewport at %s", tostring(point)))
	return self:status()
end

-- Places points by clicking (Place ... Points, then each point) and builds from them.
function Driver:place(points, noBuild)
	self:tab("Build")
	local b = self:findButton("^Place ") or self:fail("no Place button")
	self:click(b)
	for _, p in points do
		self:clickAt(p)
	end
	if not noBuild then
		local build = self:findButton("From Placed Points") or self:fail("no Build From Placed Points button")
		self:click(build)
	end
	return self:status()
end

-- Intersections tab: Pick Approach, then click the road just before an intersection (at point), then set its turn
-- lanes (fields: { [label] = value }) and Apply.
function Driver:approach(point, fields)
	self:button("Pick Approach (then click a road before an intersection)", "Intersections")
	self:clickAt(point)
	self:expectStatus("^Picked the way into that intersection")
	for _, f in fields do
		self:set("Intersections", f[1], f[2])
	end
	self:button("Apply Turn Lanes To Picked Approach", "Intersections")
	return self:status()
end

-- A MaterialVariant in MaterialService (a custom material made in the Material Manager).
function Driver:materialVariant(name, base)
	return self:userEdit("Create Material", function()
		local v = Instances.create(self.world, "MaterialVariant")
		v.Name = name
		v.BaseMaterial = base
		v.Parent = self.rt.game:GetService("MaterialService")
		return v
	end)
end

function Driver:undo()
	self.rt.game:GetService("ChangeHistoryService"):Undo()
	self:check("undo")
end

function Driver:redo()
	self.rt.game:GetService("ChangeHistoryService"):Redo()
	self:check("redo")
end

function Driver:advance(seconds)
	self.rt:advance(seconds)
	self:check("time passing")
end

function Driver:roads()
	local folder = self.rt.workspace:FindFirstChild("Roads")
	return if folder then folder:GetChildren() else {}
end

function Driver:expectStatus(pattern)
	local s = self:status() or ""
	if not s:find(pattern) then
		self:fail(string.format("status should match '%s', was: %s", pattern, s))
	end
	return s
end

function Driver:expect(cond, msg)
	if not cond then
		self:fail(msg)
	end
end

function Driver:note(text)
	table.insert(self.notes, text)
end

return Driver
