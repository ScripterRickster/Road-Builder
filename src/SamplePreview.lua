--[[
	SamplePreview: The panel's 3D preview windows (the Bridge and Tunnel Previews, see BridgePreview and TunnelPreview; the
	Guardrail, Barrier, Markings, Median, Parking, Transit / HOV, Banking, Rail and Level Crossing Previews, see
	GuardrailPreview, BarrierPreview, MarkingsPreview, MedianPreview, ParkingPreview, LanePreview, BankPreview, RailPreview and
	CrossingPreview; the Station, Tram Stop, Bus Stop and Tram Previews, see StopPreview; the Traffic Light and Road Sign Previews,
	see LightPreview and SignPreview): a sample as the
	panel's settings build one, or with some of them changed (a choice the mouse is over in a setting's list, a
	template), in a 3D view over flat ground, turned by dragging and zoomed by scrolling. A sample is a straight road
	through spec.points (and any roads spec.others crosses it with), built as Network.buildNetwork builds one but apart
	from the Workspace, standing on the window's own ground (see Bridges.build: previewGround), with nothing uploaded or
	loaded: every kind of piece a Part, cables as parts (ropes don't show in a 3D view), markings as parts and no custom
	meshes; spec.adjust makes it the sample that window shows. new(spec) makes a window; its show(changes, title, open,
	fresh) shows the panel's settings with changes over them (nil: as they are) under title, and changed() (after every
	save) shows them again as they now are. Built only while the panel is idle (busy, set by the panel), each sample once
	(the latest few kept, by their settings and the custom models in use). With the preview windows off
	(Config.Previews) a window shows nothing, and closes once they're turned off.
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)
local OwnModels = require(script.Parent.OwnModels)
local PreviewText = require(script.Parent.PreviewText)
local Templates = require(script.Parent.Templates)
local Network = require(script.Parent.Network)

local plugin = PluginRef.plugin
local S = Config.S
local DEFAULTS = Config.DEFAULTS

-- how many samples built are kept (the latest); how long the mouse rests on a choice before its sample is built, how
-- long after a setting changes, and how often one waits for the panel to finish
local KEEP, REST, SETTLE, RETRY = 12, 0.12, 0.3, 0.5
-- the caption under the view (its height)
local CAPTION = 58

local SamplePreview: any = {}

-- Whether the panel is in the middle of something (it sets this): a build swaps the settings round while it runs, so a
-- sample waits for it.
function SamplePreview.busy(): boolean
	return false
end

-- The box round model's parts that keep(part) picks out (a CFrame and size, as GetBoundingBox gives), for a window's
-- view to aim at (see spec.focus); nil where none is picked.
function SamplePreview.around(model: any, keep: (any) -> boolean): (any?, any?)
	local lo: any, hi: any = nil, nil
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and keep(d) then
			local half = d.Size / 2
			for _, x in { -1, 1 } do
				for _, y in { -1, 1 } do
					for _, z in { -1, 1 } do
						local p = d.CFrame:PointToWorldSpace(Vector3.new(x * half.X, y * half.Y, z * half.Z))
						lo = if lo then Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z)) else p
						hi = if hi then Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z)) else p
					end
				end
			end
		end
	end
	if not lo then
		return nil, nil
	end
	return CFrame.new((lo + hi) / 2), hi - lo
end

local KEYS: { string } = {}
for k in DEFAULTS do
	table.insert(KEYS, k)
end
table.sort(KEYS)

-- (the custom models a sample may be built from, each told apart by a number of its own: no setting says which is in
-- use, see Templates.getTemplate)
local modelIds: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local lastModelId = 0
local function modelKey(kind: string): string
	local inst = Templates.getTemplate(kind)
	if not inst then
		return "-"
	end
	if not modelIds[inst] then
		lastModelId += 1
		modelIds[inst] = lastModelId
	end
	return tostring(modelIds[inst])
end

--[[
	A preview window, as spec has it: id and title, its widget's (see Plugin:CreateDockWidgetPluginGui); default, its
	caption's title showing the panel's settings as they are; points, the sample's road (or a function of the sample's
	settings giving it); track: it's a railway track, not a road; driveways(set), optional, its driveways (see Driveways);
	street(set), optional, what's placed along it (see Street); turns(set), optional, its turn lanes (see TurnSlots);
	others(set), optional, the
	roads built with it (crossing it: its intersections), each { points, settings }; extra(set, target, all), optional, what's laid
	along it once it's built (target: its record; all: it and the others as built): a list of Models, or an error saying why not; ground, the size of the ground
	under it (its top at 0); adjust(set, changes), the settings made the sample's (over the panel's, with changes; set.shownOff:
	for the caption, that what's shown is off on the panel); models, the
	kinds of custom model it may be built from (see Templates.getTemplate); caption(set, parts, model, built), what the caption
	says of a sample built (parts: how many it has; built: as buildNetwork gives it); focus(model, changes), optional, the box the view aims at (a CFrame
	and size, as GetBoundingBox gives; nil: all of it; and, optional, how much further round and how much further up it's seen from); least, optional, how
	big what's aimed at counts as at the least (its half, in studs: 20); yaw, pitch and zoom, the view's to begin with.
]]
function SamplePreview.new(spec: any): any
	local self: any = {}

	-- The settings a sample is built with: the panel's, changes over them, of plain parts, as spec makes them.
	local function settingsFor(changes: any?): any
		local set: any = {}
		for _, k in KEYS do
			local v = S[k]
			set[k] = if type(v) == "table" then table.clone(v) else v
		end
		for k, v in changes or {} do
			set[k] = if type(v) == "table" then table.clone(v) else v
		end
		set.Style, set.AutoBridges, set.AutoTunnels = "Generated", false, false
		set.CablesAs, set.WiresAs, set.MarkingStyle, set.RoadMesh, set.MarkingMesh = "Parts", "Parts", "Parts", false, false
		for _, list in { Config.PIECE_KEYS, Config.OTHER_PIECE_KEYS } do
			for _, k in list do
				set[k] = "Part"
			end
		end
		set.BankedAs = Config.BANKED_AS[1]
		spec.adjust(set, changes)
		return set
	end

	-- (a settings set as text, with the custom models in use: the same for the same sample)
	local function signature(set: any): string
		local out = table.create(#KEYS)
		for i, k in KEYS do
			local v = set[k]
			out[i] = if type(v) == "table" then table.concat(v, ",") else tostring(v)
		end
		for _, kind in spec.models do
			table.insert(out, modelKey(kind))
		end
		table.insert(out, OwnModels.stamp(set))
		table.insert(out, tostring(set.shownOff))
		return table.concat(out, "|")
	end

	-- The sample built with set: its model and how many parts it has, or nil and why not. (With roads built with it, see
	-- spec.others: theirs and its in a Model of their own.)
	local function make(set: any): (any?, any, any)
		local target = {
			id = "RoadBuilderPreview",
			points = if type(spec.points) == "function" then spec.points(set) else table.clone(spec.points),
			settings = if spec.track then Config.RAIL.forTrack(set) else Config.RAIL.forRoad(set),
			track = if spec.track then true else nil,
			driveways = if spec.driveways then spec.driveways(set) else nil,
			street = if spec.street then spec.street(set) else nil,
			turns = if spec.turns then spec.turns(set) else nil,
			previewGround = 0,
		}
		local recs = {}
		for i, o in (if spec.others then spec.others(set) else {}) do
			local id = "RoadBuilderPreview" .. i
			recs[id] = { id = id, points = table.clone(o.points), settings = Config.RAIL.forRoad(o.settings), previewGround = 0 }
		end
		-- (all at once: nothing else may run while the settings are swapped round, see Config.hold)
		local ok, all = pcall(Config.hold, function(): any
			-- (none of the place's own railway tracks)
			return Network.buildNetwork(target, recs, {})
		end)
		if not ok then
			return nil, tostring(all)
		end
		local model = all[1] and all[1].model
		if not model then
			return nil, "nothing was built"
		end
		local more = {}
		if spec.extra then
			local laid, result = pcall(Config.hold, function(): any
				return spec.extra(set, target, all)
			end)
			if not laid then
				return nil, tostring(result)
			end
			more = result
		end
		if #all > 1 or #more > 0 then
			model = Instance.new("Model")
			model.Name = "Sample"
			for _, b in all do
				b.model.Parent = model
			end
			for _, m in more do
				m.Parent = model
			end
		end
		local parts = 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				parts += 1
			end
		end
		-- (a ViewportFrame shows nothing that's written on parts)
		PreviewText.draw(model)
		return model, parts, all
	end

	local win: any = nil
	-- the samples built, the latest last: { key, model, parts or why, what the caption says of it }
	local kept: { any } = {}
	-- what to show: changes over the panel's settings (nil: none) and its title
	local want: any = {}
	-- (the latest showing asked for: one still waiting is dropped for a later one)
	local pending: any = nil
	-- (opened, or shown, by its Show button since it last opened: kept open as a dropdown that opened it closes)
	local pinned = false
	local schedule: (delay: number) -> ()

	-- The camera turned round the sample shown (or what spec.focus picks out of it), as far off as fits it (times
	-- win.zoom).
	local function aim()
		local shown = win.shown
		if not (shown and shown.model) then
			return
		end
		local frame, size, turn, tilt = nil, nil, nil, nil
		if spec.focus then
			frame, size, turn, tilt = spec.focus(shown.model, want.changes)
		end
		if not frame then
			frame, size = shown.model:GetBoundingBox()
		end
		local radius = math.max(size.Magnitude / 2, spec.least or 20)
		local far = radius / math.tan(math.rad(win.camera.FieldOfView) / 2) * 0.85 * win.zoom
		local yaw, pitch = win.yaw + (turn or 0), math.clamp(win.pitch + (tilt or 0), 0.02, 1.4)
		local dir = Vector3.new(math.sin(yaw) * math.cos(pitch), math.sin(pitch), math.cos(yaw) * math.cos(pitch))
		win.camera.CFrame = CFrame.lookAt(frame.Position + dir * far, frame.Position)
	end

	local function render()
		if not (win and win.window.Enabled) then
			return
		end
		local title = want.title or spec.default
		if SamplePreview.busy() then
			win.title.Text = title
			win.info.Text = "Waiting for the panel to finish what it's doing..."
			schedule(RETRY)
			return
		end
		local set = settingsFor(want.changes)
		-- (models of your own as they now are)
		OwnModels.fresh()
		local key = signature(set)
		local entry
		for i, e in kept do
			if e.key == key then
				entry = table.remove(kept, i)
				break
			end
		end
		if not entry then
			local model, result, built = make(set)
			entry = { key = key, model = model, result = result, caption = if model then spec.caption(set, result, model, built) else nil }
		end
		-- (one that couldn't be built isn't kept: tried again next time, as what was missing may be there by then)
		if entry.model then
			table.insert(kept, entry)
		end
		while #kept > KEEP do
			local old = table.remove(kept, 1)
			if old.model and old ~= win.shown then
				old.model:Destroy()
			end
		end
		if win.shown and win.shown ~= entry and win.shown.model then
			win.shown.model.Parent = nil
			if not table.find(kept, win.shown) then
				win.shown.model:Destroy()
			end
		end
		win.shown = entry
		win.title.Text = title
		if entry.model then
			entry.model.Parent = win.view
			win.info.Text = entry.caption
			aim()
		else
			win.info.Text = "Can't show it: " .. tostring(entry.result)
		end
	end

	-- Shows what's wanted after delay seconds (at once with 0), unless something else is asked for meanwhile.
	function schedule(delay: number)
		pending = {}
		local token = pending
		local function go()
			if pending == token then
				pending = nil
				render()
			end
		end
		if delay <= 0 then
			go()
		else
			task.delay(delay, go)
		end
	end

	-- Lets go of every sample built (the one shown too): each is built afresh from then on.
	local function forget()
		local shown = win and win.shown
		for _, e in kept do
			if e.model and e ~= shown then
				e.model:Destroy()
			end
		end
		table.clear(kept)
		if shown and shown.model then
			shown.model:Destroy()
		end
		if win then
			win.shown = nil
		end
	end

	local function makeWindow()
		local th = settings().Studio.Theme
		local C = Enum.StudioStyleGuideColor
		local window = plugin:CreateDockWidgetPluginGui(
			spec.id,
			DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, true, 460, 340, 260, 220)
		)
		window.Title = spec.title
		local view = Instance.new("ViewportFrame")
		view.Name = "View"
		view.Size = UDim2.new(1, 0, 1, -CAPTION)
		view.BorderSizePixel = 0
		view.BackgroundColor3 = Color3.fromRGB(176, 204, 228)
		view.Ambient = Color3.fromRGB(150, 150, 150)
		view.LightColor = Color3.fromRGB(255, 255, 255)
		view.LightDirection = Vector3.new(-0.6, -1, -0.4)
		local camera = Instance.new("Camera")
		camera.FieldOfView = 40
		camera.Parent = view
		view.CurrentCamera = camera
		local ground = Instance.new("Part")
		ground.Name = "Ground"
		ground.Anchored = true
		ground.Size = spec.ground
		ground.CFrame = CFrame.new(0, -spec.ground.Y / 2, 0)
		ground.Color = Color3.fromRGB(104, 128, 88)
		ground.Material = Enum.Material.SmoothPlastic
		ground.Parent = view
		view.Parent = window
		-- (below it: what it shows, and how it came out)
		local strip = Instance.new("Frame")
		strip.Name = "Caption"
		strip.AnchorPoint = Vector2.new(0, 1)
		strip.Position = UDim2.fromScale(0, 1)
		strip.Size = UDim2.new(1, 0, 0, CAPTION)
		strip.BorderSizePixel = 0
		strip.BackgroundColor3 = th:GetColor(C.MainBackground)
		strip.Parent = window
		local labels = {}
		for k, bold in { true, false } do
			local l = Instance.new("TextLabel")
			l.Name = if bold then "Title" else "Info"
			l.BackgroundTransparency = 1
			l.Font = if bold then Enum.Font.SourceSansBold else Enum.Font.SourceSans
			l.TextSize = if bold then 15 else 13
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.TextYAlignment = Enum.TextYAlignment.Top
			l.TextWrapped = not bold
			l.TextTruncate = Enum.TextTruncate.AtEnd
			l.TextColor3 = th:GetColor(if bold then C.MainText else C.DimmedText)
			l.Position = UDim2.fromOffset(8, if k == 1 then 4 else 22)
			l.Size = UDim2.new(1, -16, 0, if k == 1 then 18 else 32)
			l.Text = ""
			l.Parent = strip
			labels[k] = l
		end
		settings().Studio.ThemeChanged:Connect(function()
			local now = settings().Studio.Theme
			strip.BackgroundColor3 = now:GetColor(C.MainBackground)
			labels[1].TextColor3 = now:GetColor(C.MainText)
			labels[2].TextColor3 = now:GetColor(C.DimmedText)
		end)
		win = {
			window = window, view = view, camera = camera, title = labels[1], info = labels[2], yaw = spec.yaw,
			pitch = spec.pitch, zoom = spec.zoom or 1,
		}
		-- (dragged across, it turns round; scrolled, it zooms)
		local drag: any = nil
		view.InputBegan:Connect(function(input: any)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				drag = input.Position
			end
		end)
		view.InputEnded:Connect(function(input: any)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				drag = nil
			end
		end)
		view.InputChanged:Connect(function(input: any)
			if input.UserInputType == Enum.UserInputType.MouseMovement and drag then
				local moved = input.Position - drag
				drag = input.Position
				win.yaw -= moved.X * 0.01
				win.pitch = math.clamp(win.pitch + moved.Y * 0.01, 0.02, 1.4)
				aim()
			elseif input.UserInputType == Enum.UserInputType.MouseWheel then
				win.zoom = math.clamp(win.zoom * (1 - 0.12 * input.Position.Z), 0.25, 3)
				aim()
			end
		end)
		-- (closed, its samples go; opened, it shows what's wanted)
		window:GetPropertyChangedSignal("Enabled"):Connect(function()
			if window.Enabled then
				schedule(0)
				return
			end
			pending = nil
			pinned = false
			forget()
		end)
	end

	-- Shows the panel's settings with changes over them (nil: as they are), under title (nil: spec.default), the mouse
	-- resting on them a moment first; open: at once, opening the window (else only if it's open); fresh: every sample
	-- built again (a custom model edited since, say).
	function self.show(changes: any?, title: string?, open: boolean?, fresh: boolean?)
		-- (none with the preview windows off: see Config.Previews)
		if not Config.Previews.on then
			return
		end
		if not win then
			if not open then
				return
			end
			makeWindow()
		end
		want = { changes = changes, title = title }
		if fresh then
			forget()
		end
		if open then
			win.window.Enabled = true
		end
		schedule(if open then 0 else REST)
	end

	-- The settings changed (saved): the window, while open, shows them as they now are.
	function self.changed()
		if win and win.window.Enabled then
			want = {}
			schedule(SETTLE)
		end
	end
	table.insert(Config.onSave, self.changed)
	-- Whether the window is open; close() closes it (a dropdown closing that opened it, see the panel's pickers.list), but
	-- not where pinned: pin() keeps it open (its Show button pressed) till it's closed again. (anyway: pinned or not, the tab it's of turned off)
	function self.isOpen(): boolean
		return win ~= nil and win.window.Enabled
	end
	function self.close(anyway: boolean?)
		if win and (anyway or not pinned) then
			win.window.Enabled = false
		end
	end
	function self.pin()
		pinned = self.isOpen()
	end
	-- (the preview windows turned off: closed, its samples let go, see makeWindow)
	table.insert(Config.Previews.changed, function(on: boolean)
		if not on and win then
			win.window.Enabled = false
		end
	end)
	return self
end

return SamplePreview
