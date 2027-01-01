--[[
	LessonIsland: The island in the air over the place that the lessons about terrain are done on (see LessonsBigger), so nothing of the place's own is
	touched: put up (raise) where there's nothing at all, and taken away (lower) with all that was built on it, in one undo step. The ground its roads
	changed is first put back as it was before them (see Ground.restore): else GroundBook would still have it, and pieces of it would come back into the
	air later. What's known of it is kept on a folder in the Workspace, so undoing either step takes that back too. One that's still in the place as the
	plugin starts (Studio was closed in the middle of a lesson) goes then (sweep), but only if it's just as the lesson left it: changed since, it's
	the user's, and stays.
]]

local Config = require(script.Parent.Config)
local AddOns = require(script.Parent.AddOns)
local Ground = require(script.Parent.Ground)
local GroundBook = require(script.Parent.GroundBook)
local GroundCells = require(script.Parent.GroundCells)
local RoadData = require(script.Parent.RoadData)
local Templates = require(script.Parent.Templates)
local Traffic = require(script.Parent.Traffic)
local Walks = require(script.Parent.Walks)

local LAYER, LOW = GroundCells.LAYER, GroundCells.LOW
local Air, Grass = Enum.Material.Air, Enum.Material.Grass

-- how long and wide it is, in studs
local LessonIsland: any = { LONG = 240, WIDE = 160 }

-- the folder; how thick it is under its lowest grass, and how high all of it; the room round its middle that has to be empty for it, and is again after it
-- (all of these whole cells of 4 studs; the room even numbers of them); how far over it the ground is looked for, and how much higher it goes each time
-- there's something in the way
local MARK = "RoadBuilderLessonIsland"
local DEEP, TALL, ROOM = 12, 32, Vector3.new(352, 128, 272)
local ABOVE, STEP, TRIES = 1000, 200, 30
-- (where it's looked at from)
local EYE = Vector3.new(0, 110, 140)

-- How high its grass lies at x, z from its middle, by the lesson's id.
LessonIsland.SHAPES = {
	["no-grass"] = function(x: number, z: number): number
		return 1.2 * math.sin(x / 15) * math.cos(z / 11)
	end,
	hills = function(x: number, z: number): number
		return 14 * math.exp(-(x / 28) ^ 2) + 0.4 * math.sin(x / 15) * math.cos(z / 11)
	end,
} :: { [string]: (number, number) -> number }

-- How full of grass the cell is whose middle lies x, y, z from the island's (old: as V 2 and before made it).
local function fullness(shape: (number, number) -> number, x: number, y: number, z: number, old: boolean?): number
	if math.abs(x) > LessonIsland.LONG / 2 or math.abs(z) > LessonIsland.WIDE / 2 or y < -DEEP or y > TALL - DEEP then
		return 0
	end
	local h = shape(x, z) - y
	if old then
		return if h <= -2 then 0 elseif h >= 2 then 1 elseif h >= 0 then 0.5 + 0.5 * h / (4 - h) else 1 - 2 / (h + 4)
	end
	return GroundCells.occupancy(h)
end

-- (who's at this Studio; 0: that can't be told)
local function me(): number
	local ok, id = pcall(function(): any
		return (game:GetService("StudioService" :: any) :: any):GetUserId()
	end)
	return if ok and type(id) == "number" then id else 0
end
-- The folders of the islands there are that ok(folder) holds for.
local function marks(ok: (any) -> boolean): { any }
	local list = {}
	for _, c in if workspace:FindFirstChild(MARK) then workspace:GetChildren() else {} do
		if c.Name == MARK and c:GetAttribute("At") and LessonIsland.SHAPES[c:GetAttribute("Lesson") or ""] and ok(c) then
			table.insert(list, c)
		end
	end
	return list
end
-- One's own island (others may have theirs: Team Create), of that lesson (nil: any): its folder, with At (its middle) and Lesson; nil: there's none.
function LessonIsland.find(lesson: string?): any
	local mine = me()
	return marks(function(c: any): boolean
		return (lesson == nil or c:GetAttribute("Lesson") == lesson) and (c:GetAttribute("By") or 0) == mine
	end)[1]
end

-- Whether p lies in the room round `at`.
local function within(at: any, p: any): boolean
	local v = p - at
	return math.abs(v.X) <= ROOM.X / 2 and math.abs(v.Y) <= ROOM.Y / 2 and math.abs(v.Z) <= ROOM.Z / 2
end
-- What the plugin built in the room round `at`, all of each in there: their models and ids; and the points placed there.
local function builtOn(at: any): ({ any }, { string }, { any })
	local models, ids, points = {}, {}, {}
	local function look(root: any)
		for _, m in root:GetChildren() do
			local id = if m:IsA("Model") then m:GetAttribute(RoadData.ID_ATTR) else nil
			if id then
				local rec = RoadData.readRoad(m)
				local there = true
				if rec and #rec.points > 0 then
					for _, p in rec.points do
						there = there and within(at, p)
					end
				else
					local frame, size = m:GetBoundingBox()
					there = AddOns.read(m) ~= nil and within(at, frame.Position) and size.Magnitude < ROOM.Z
				end
				if there then
					table.insert(models, m)
					table.insert(ids, tostring(id))
				end
			elseif m:IsA("Folder") or m:IsA("Model") then
				look(m)
			end
		end
	end
	local roads, placed = workspace:FindFirstChild(Config.ROADS_FOLDER), workspace:FindFirstChild(Config.POINTS_FOLDER)
	if roads then
		look(roads)
	end
	for _, p in if placed then placed:GetChildren() else {} do
		if p:IsA("BasePart") and within(at, p.Position) then
			table.insert(points, p)
		end
	end
	return models, ids, points
end
-- What puts back the ground those roads changed (nil: nothing to put back), and that of roads there that are gone already: deleted a moment ago, say.
local function groundOf(at: any, ids: { string }): any
	local back, near = {}, {}
	for _, id in ids do
		if GroundBook.has(id) then
			table.insert(back, id)
		end
	end
	for i = math.floor((at.X - ROOM.X / 2) / 128), math.floor((at.X + ROOM.X / 2) / 128) do
		for j = math.floor((at.Z - ROOM.Z / 2) / 128), math.floor((at.Z + ROOM.Z / 2) / 128) do
			near[i .. "," .. j] = true
		end
	end
	for _, id in if #GroundBook.pages(nil) > 0 then GroundBook.gone(RoadData.storedRoads(), nil) else {} do
		for _, page in GroundBook.pages({ [id] = true }) do
			if near[page] and not table.find(back, id) then
				table.insert(back, id)
			end
		end
	end
	return if #back > 0 then Ground.restore(back) else nil
end
-- Whether all there is in the room round `at` is what the lesson put there: each cell as raise made it, once `ready` (see groundOf) is done; no part but
-- those of `things`.
local function asLeft(at: any, shape: (number, number) -> number, ready: any, things: { any }): boolean
	local parts = OverlapParams.new()
	parts.FilterType, parts.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { workspace.Terrain, table.unpack(things) }
	if #workspace:GetPartBoundsInBox(CFrame.new(at), ROOM, parts) > 0 then
		return false
	end
	local back = {}
	for _, one in if ready then ready.pages else {} do
		back[one.page.name] = one.box
	end
	local grass = GroundCells.materials().of.Grass
	local now, before = true, true
	local x0, y0, z0 = (at.X - ROOM.X / 2) / 4, (at.Y - ROOM.Y / 2) / 4, (at.Z - ROOM.Z / 2) / 4
	local x1, y1, z1 = x0 + ROOM.X / 4 - 1, y0 + ROOM.Y / 4 - 1, z0 + ROOM.Z / 4 - 1
	for i = x0 // 32, x1 // 32 do
		for j = z0 // 32, z1 // 32 do
			local name = i .. "," .. j
			local box = GroundCells.read(name, y0, y1)
			for c = 0, LAYER - 1 do
				local x, z = 32 * i + c % 32, 32 * j + c // 32
				for y = y0, if x >= x0 and x <= x1 and z >= z0 and z <= z1 then y1 else y0 - 1 do
					local key = c + LAYER * (y + LOW)
					local slot, solid, water = GroundCells.parts((back[name] and GroundCells.get(back[name], key)) or GroundCells.get(box, key) or 0)
					local dx, dy, dz = 4 * x + 2 - at.X, 4 * y + 2 - at.Y, 4 * z + 2 - at.Z
					now = now and math.abs(solid - 256 * fullness(shape, dx, dy, dz)) <= 2
					before = before and math.abs(solid - 256 * fullness(shape, dx, dy, dz, true)) <= 2
					if water > 0 or not (now or before) or (solid > 0 and slot ~= grass) then
						return false
					end
				end
			end
		end
	end
	return true
end

-- (those put up for a lesson that's still on: all that's in their room came with it. Any other - left in the place, or brought back by an undo - may have
-- something of the user's by now)
local own: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
-- (where the island put up last is, and where the view was before it went there)
local home: any = nil
-- The view back to where it was, if it's still about the island at `at`.
local function lookBack(at: any, view: any)
	local camera = workspace.CurrentCamera
	if view and camera and (camera.CFrame.Position - at).Magnitude < 600 then
		camera.CFrame = view
	end
end

-- Takes the island of folder `mark` away, with all that's on it; one that isn't in `own` only if it's as the lesson left it: else nothing but the folder goes,
-- and say(text) is told. Returns whether it's gone. All in one go, no frame for Studio in it: nothing can change meanwhile.
local function take(mark: any, say: ((string) -> ())?): boolean
	local at, view = mark:GetAttribute("At"), mark:GetAttribute("View")
	local careful = not own[mark]
	own[mark] = nil
	local gone = Config.hold(function(): boolean
		local models, ids, points = builtOn(at)
		local ready = groundOf(at, ids)
		local things = table.clone(models)
		table.move(points, 1, #points, #things + 1, things)
		if careful and not asLeft(at, LessonIsland.SHAPES[mark:GetAttribute("Lesson")], ready, things) then
			Templates.record("Keep The Lesson's Island", function()
				mark.Parent = nil
			end)
			return false
		end
		Templates.record("Take The Lesson's Island Away", function()
			if ready then
				Ground.apply(ready)
			end
			for _, inst in things do
				inst.Parent = nil
			end
			workspace.Terrain:FillBlock(CFrame.new(at), ROOM, Air)
			mark.Parent = nil
			-- (the nodes and paths there are ran along its roads too)
			if #models > 0 then
				Traffic.follow()
				Walks.changed()
			end
		end)
		return true
	end)
	lookBack(at, view)
	if not gone and say then
		say("The island of a lesson you'd left is still in your place. It's been changed since, so it stays: it's yours now.")
	end
	return gone
end

-- Takes that lesson's away, if it's there (say: see take). Returns whether it did. (Undone by the user before, it isn't; the view is still up there then.)
function LessonIsland.lower(lesson: string, say: ((string) -> ())?): boolean
	local mark, was = LessonIsland.find(lesson), home
	home = nil
	if not mark and was then
		lookBack(was.at, was.view)
	end
	return mark ~= nil and take(mark, say)
end

-- Puts that lesson's up, if it isn't there, over where the view is; and the view goes to it. Returns whether it's there.
function LessonIsland.raise(lesson: string): boolean
	local there = LessonIsland.find(lesson)
	if there then
		-- (gone on with, or flown off since: the view goes there again)
		local at, now = there:GetAttribute("At"), workspace.CurrentCamera
		if (now.CFrame.Position - at).Magnitude > 600 then
			now.CFrame = CFrame.lookAt(at + EYE, at)
			now.Focus = CFrame.new(at)
		end
		return true
	end
	local other = LessonIsland.find()
	if other then
		take(other)
	end
	local camera, terrain = workspace.CurrentCamera, workspace.Terrain
	local from = camera.CFrame.Position
	local at = Vector3.new(math.round(from.X / 4) * 4, math.max(math.round(from.Y / 4) * 4, 0) + 300, math.round(from.Z / 4) * 4)
	local land, parts = RaycastParams.new(), OverlapParams.new()
	land.FilterType, land.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { terrain }
	parts.FilterType, parts.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { terrain }
	-- (every cell of its room is looked at, and there's to be no ground over it either: its roads would be taken to run under that)
	local function taken(): boolean
		if #workspace:GetPartBoundsInBox(CFrame.new(at), ROOM, parts) > 0 then
			return true
		end
		for x = -2, 2 do
			for z = -2, 2 do
				local top = at + Vector3.new(x * ROOM.X / 4, ABOVE, z * ROOM.Z / 4)
				if workspace:Raycast(top, Vector3.yAxis * -(ABOVE + ROOM.Y / 2), land) then
					return true
				end
			end
		end
		local low, found = (at - ROOM / 2) / 4, false
		GroundCells.each(low.X, low.Y, low.Z, ROOM.X / 4, ROOM.Y / 4, ROOM.Z / 4, function()
			found = true
		end)
		return found
	end
	local free = false
	for _ = 1, TRIES do
		free = not taken()
		if free then
			break
		end
		at += Vector3.yAxis * STEP
	end
	if not free then
		return false
	end
	local shape = LessonIsland.SHAPES[lesson]
	local low = at - Vector3.new(LessonIsland.LONG / 2, DEEP, LessonIsland.WIDE / 2)
	local what, full = {}, {}
	for i = 1, LessonIsland.LONG / 4 do
		what[i], full[i] = {}, {}
		for j = 1, TALL / 4 do
			local kinds, fills = {}, {}
			for k = 1, LessonIsland.WIDE / 4 do
				local f = fullness(shape, low.X + 4 * i - 2 - at.X, 4 * j - 2 - DEEP, low.Z + 4 * k - 2 - at.Z)
				kinds[k], fills[k] = if f > 0 then Grass else Air, f
			end
			what[i][j], full[i][j] = kinds, fills
		end
	end
	Templates.record("Put Up An Island For The Lesson", function()
		terrain:WriteVoxels(Region3.new(low, low + Vector3.new(LessonIsland.LONG, TALL, LessonIsland.WIDE)), 4, what, full)
		local mark = Instance.new("Folder")
		mark.Name = MARK
		for name, value in { At = at, Lesson = lesson, View = camera.CFrame, By = me() } :: { [string]: any } do
			mark:SetAttribute(name, value)
		end
		mark.Parent = workspace
		own[mark] = true
	end)
	home = { at = at, view = camera.CFrame }
	camera.CFrame = CFrame.lookAt(at + EYE, at)
	camera.Focus = CFrame.new(at)
	return true
end

-- As the plugin starts: an island left in the place by a lesson that was never ended is taken away. One's own; another's only with nobody else in the place, who may
-- be at that lesson now (Team Create). say(text): what's become of it.
function LessonIsland.sweep(say: (string) -> ())
	local running, others = false, false
	pcall(function()
		running = game:GetService("RunService"):IsRunning()
	end)
	pcall(function()
		others = #game:GetService("Players"):GetPlayers() > 1
	end)
	if running then
		return
	end
	local mine = me()
	for _, mark in marks(function(c: any): boolean
		return not others or (c:GetAttribute("By") or 0) == mine
	end) do
		if take(mark, say) then
			say("The island of a lesson you'd left was still in your place. It's gone now. (Ctrl+Z brings it back.)")
		end
	end
end

return LessonIsland
