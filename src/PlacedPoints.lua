--[[
	PlacedPoints: Placed and saved road points (the SavedPoints table): sorting point parts, saving roads' waypoints, and what
	moving them changes.
]]

local Config = require(script.Parent.Config)
local Path = require(script.Parent.Path)
local TemplateRoads = require(script.Parent.TemplateRoads)
local RoadData = require(script.Parent.RoadData)
local Connections = require(script.Parent.Connections)
local RampChecks = require(script.Parent.RampChecks)

local S = Config.S
local computePath = Path.computePath
local TemplateRoad = TemplateRoads.TemplateRoad
local HttpService = RoadData.HttpService
local DATA_ATTR = RoadData.DATA_ATTR
local settingsSnapshot = RoadData.settingsSnapshot
local readRoad = RoadData.readRoad
local Connect = Connections.Connect
local rampSnap = RampChecks.rampSnap
local Tuning = Config.Tuning

--------------------------------------------------------------------------------
-- Placed points
--------------------------------------------------------------------------------

-- The parts in a Model/Folder, in order: by their RoadPointIndex attribute, else by the number in their name (one like
-- "3.5" goes between 3 and 4).
local function sortedParts(container: any): { any }
	local parts = {}
	for _, c in container:GetChildren() do
		if c:IsA("BasePart") then
			table.insert(parts, c)
		end
	end
	local function key(p)
		return p:GetAttribute("RoadPointIndex") or tonumber(p.Name:match("%d+%.?%d*")) or math.huge
	end
	table.sort(parts, function(a, b)
		return key(a) < key(b)
	end)
	return parts
end

-- Saved road points: a road's waypoints kept as parts numbered in order (named 1, 2, ..., each number shown over it),
-- each road's in a Folder of its own (RoadPointsOf = its id, RoadPointsData = its data as saved, see writeRoad), to see,
-- move, add to or take from, and build that road through again (the panel's Build Road From Selection).
local SavedPoints: any = { FOLDER = "Saved Road Points" }

-- Shows number k over point part p (always on top, so it reads through the road).
function SavedPoints.label(p: any, k: number)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(40, 20)
	gui.StudsOffset = Vector3.new(0, 2.5, 0)
	gui.AlwaysOnTop = true
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.SourceSansBold
	text.TextSize = 18
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0
	text.Text = tostring(k)
	text.Parent = gui
	gui.Parent = p
end

-- Saves the waypoints of road models `models` under parent, each road's in a Folder named for it ("Road 3", "Ramp 1", a
-- railway track's "Railway 1": numbered as first saved), replacing the points a road already had saved there. Roundabouts are left out (one is
-- placed again rather than moved point by point). Returns the folders saved and how many roads were left out.
function SavedPoints.save(models: { any }, parent: any): ({ any }, number)
	local existing, counts = {}, { Road = 0, Ramp = 0, Railway = 0 }
	for _, f in parent:GetChildren() do
		local of = f:GetAttribute("RoadPointsOf")
		if type(of) == "string" then
			existing[of] = f
			local kind, k = f.Name:match("^(%a+) (%d+)$")
			if kind and counts[kind] then
				counts[kind] = math.max(counts[kind], tonumber(k) or 0)
			end
		end
	end
	local saved, skipped = {}, 0
	for _, m in models do
		local rec = readRoad(m)
		if rec and rec.roundabout then
			skipped += 1
		elseif rec and #rec.points >= 2 then
			local folder = existing[rec.id]
			if folder then
				for _, c in folder:GetChildren() do
					c.Parent = nil
				end
			else
				local kind = if rec.ramp then "Ramp" elseif rec.track then "Railway" else "Road"
				counts[kind] += 1
				folder = Instance.new("Folder")
				folder.Name = kind .. " " .. counts[kind]
				folder:SetAttribute("RoadPointsOf", rec.id)
				existing[rec.id] = folder
			end
			folder:SetAttribute("RoadPointsData", m:GetAttribute(DATA_ATTR))
			for k, at in rec.points do
				local p = Instance.new("Part")
				p.Name = tostring(k)
				p.Shape = Enum.PartType.Ball
				p.Size = Vector3.one * 2
				p.Material = Enum.Material.Neon
				p.Color = Color3.fromRGB(0, 170, 255)
				p.Anchored = true
				p.CanCollide = false
				p.CanTouch = false
				p.CastShadow = false
				p.CFrame = CFrame.new(at)
				SavedPoints.label(p, k)
				p.Parent = folder
			end
			folder.Parent = parent
			table.insert(saved, folder)
		end
	end
	return saved, skipped
end

-- The saved points folder inst is (or the one a point part inst lies in), or nil.
function SavedPoints.folderOf(inst: any): any
	local f = if inst and inst:IsA("BasePart") then inst.Parent else inst
	return if f and type(f:GetAttribute("RoadPointsOf")) == "string" then f else nil
end

-- What a saved points folder's road is built again from: { id, points (its parts' positions, in order), settings, ramp,
-- turns (as saved: nil where it kept none); track (a railway track's), crossings (its crossings' own settings) }.
function SavedPoints.read(folder: any): any
	local points = {}
	for _, p in sortedParts(folder) do
		table.insert(points, p.CFrame.Position)
	end
	local data: any = {}
	local raw = folder:GetAttribute("RoadPointsData")
	if type(raw) == "string" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(decoded) == "table" then
			data = decoded
		end
	end
	return {
		id = folder:GetAttribute("RoadPointsOf"),
		points = points,
		settings = if type(data.settings) == "table" then data.settings else nil,
		ramp = if type(data.ramp) == "table" then data.ramp else nil,
		turns = if type(data.turns) == "table" then data.turns else nil,
		track = if data.track == true then true else nil,
		crossings = if type(data.crossings) == "table" then data.crossings else nil,
	}
end

-- The way a road through points pts runs at each (unit, in plan): along the bisector of its turn there, along the
-- road at an open end; fixed[k] (if given) instead at point k. nil where it can't tell (a lone point).
local function pointHeadings(pts: { any }, closed: boolean, fixed: any?): { any }
	local n = #pts
	local function dir(a, b)
		local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		return if d.Magnitude > 1e-3 then d.Unit else nil
	end
	local out = {}
	for k = 1, n do
		if fixed and fixed[k] then
			out[k] = fixed[k]
		else
			local prev = if k > 1 then k - 1 elseif closed and n > 2 then n else nil
			local nxt = if k < n then k + 1 elseif closed and n > 2 then 1 else nil
			local before = if prev then dir(pts[prev], pts[k]) else nil
			local after = if nxt then dir(pts[k], pts[nxt]) else nil
			if before and after then
				local m = before + after
				out[k] = if m.Magnitude > 0.1 then m.Unit else after
			else
				out[k] = before or after
			end
		end
	end
	return out
end

-- The way the road through points pts will run where it passes each (unit, in plan), as Smooth Curves lays it out (see
-- computePath): along the piece of its path nearest the point, or at a joint between two, along the bisector of their
-- turn; so a bar lies square across the road there, at its ends too (the road's first and last pieces, not the lines
-- between the points, which a curve leaves at a slant). fixed[k] (if given) instead at point k: at an end on another
-- road's end (links[k] = which end of it), the road leaving or arriving the way that end runs. halfW, fillet: the
-- road's half width, and how round a template road's corners over 90 degrees are (see TemplateJoined). nil where the
-- road runs straight between its points (Smooth Curves off, or two points) or its path can't be laid out.
local function pathHeadings(pts: { any }, fixed: any, links: any, halfW: number, fillet: number?): { any }?
	local n = #pts
	if not S.Smooth or n < 3 then
		return nil
	end
	-- (fixed: that end's own way along it; out of it, the way the road carries on: see resolveLinks)
	local lead: any = nil
	for _, e in { { 1, "start" }, { n, "finish" } } do
		local k, mine = e[1], e[2]
		local at = links[k]
		if fixed[k] and at then
			local out = if at == "start" then -fixed[k] else fixed[k]
			lead = lead or {}
			lead[mine] = if mine == "start" then out else -out
		end
	end
	local ok, pd = pcall(computePath, pts, halfW * math.tan(math.rad(S.MiterLimit) / 2), halfW, fillet, lead)
	if not ok or not pd or #pd.segs == 0 then
		return nil
	end
	local segs, closed = pd.segs, pd.closed
	local function flat(v: any): any?
		local f = Vector3.new(v.X, 0, v.Z)
		return if f.Magnitude > 1e-6 then f.Unit else nil
	end
	local out = {}
	for k = 1, n do
		if fixed[k] then
			out[k] = fixed[k]
			continue
		end
		local q = Vector3.new(pts[k].X, 0, pts[k].Z)
		local best, along, length, nearest = 1, 0, 0, math.huge
		for i, sg in segs do
			local a = Vector3.new(sg.a.X, 0, sg.a.Z)
			local ab = Vector3.new(sg.b.X, 0, sg.b.Z) - a
			local len = ab.Magnitude
			local t = if len > 1e-6 then math.clamp((q - a):Dot(ab) / (len * len), 0, 1) else 0
			local d = (a + ab * t - q).Magnitude
			if d < nearest - 1e-6 then
				best, along, length, nearest = i, t * len, len, d
			end
		end
		local way = flat(segs[best].d)
		-- (on a joint: between the piece ending there and the next)
		local other: any = nil
		if length - along < 0.05 then
			other = segs[best + 1] or (if closed then segs[1] else nil)
		elseif along < 0.05 then
			other = segs[best - 1] or (if closed then segs[#segs] else nil)
		end
		local turn = other and flat(other.d)
		if way and turn and (way + turn).Magnitude > 0.1 then
			way = (way + turn).Unit
		end
		out[k] = way
	end
	return out
end

-- What lining up the placed points in `folder` takes, as a list of changes (functions) to make: a ramp's end beside
-- a road (RoadPointJoins) back onto its junction there, a road's point on another road's end (RoadPointLinkId /
-- RoadPointLinkEnd) back onto that end, and every point shaped as a sphere or (PointMarker Road
-- Width) as a bar lying square across the road there (see pathHeadings), as wide as the road or ramp it will make.
-- roads() = the stored roads and their contexts (recs, ctxOf), only asked for when a point joins a road. width = the
-- road's width as the panel would build it; rampWidth = a ramp's, for when no point joins a road to tell. Nothing that
-- already fits changes.
local function pointUpdates(folder: any, roads: any, width: number, rampWidth: number): { any }
	local parts = sortedParts(folder)
	local changes = {}
	local pos, fixed, links = {}, {}, {}
	local recs, ctxOf
	local joinedWidth
	-- a ramp never closes into a loop
	local closed = S.Closed
	local ramp = false
	for k, p in parts do
		local at = p.CFrame.Position
		pos[k] = at
		if p:GetAttribute("RoadPointRamp") then
			closed, ramp = false, true
		end
		if p:GetAttribute("RoadPointJoins") then
			if not recs then
				recs, ctxOf = roads()
			end
			local snap = rampSnap(at, S.RampLanes, recs, ctxOf, true)
			if snap then
				pos[k], fixed[k] = snap.point, snap.heading
				joinedWidth = joinedWidth or snap.width
			else
				-- moved away from the road since: an ordinary point now
				table.insert(changes, function()
					p:SetAttribute("RoadPointJoins", nil)
				end)
			end
		end
		-- a road point on another road's end (see Connect.snap): lying across that end while it's on or by it and the end is
		-- free to carry on from (dragged away, an ordinary point)
		local linkId, linkEnd = p:GetAttribute("RoadPointLinkId"), p:GetAttribute("RoadPointLinkEnd")
		if linkId then
			if not recs then
				recs, ctxOf = roads()
			end
			-- (on half of a two-way road's end: RoadPointLinkHalf)
			local point, heading = Connect.endAt(recs, linkId, linkEnd, at, p:GetAttribute("RoadPointLinkHalf"),
				TemplateRoad.named(settingsSnapshot()))
			if point then
				pos[k], fixed[k], links[k] = point, heading, linkEnd
			else
				table.insert(changes, function()
					p:SetAttribute("RoadPointLinkId", nil)
					p:SetAttribute("RoadPointLinkEnd", nil)
					p:SetAttribute("RoadPointLinkHalf", nil)
				end)
			end
		end
	end
	local bar = S.PointMarker == "Road Width"
	-- (a road's as the path it will follow lies; a ramp's, which rampPlan lays out its own way, by its points)
	local headings = (bar and not ramp and pathHeadings(pos, fixed, links, width / 2,
		if S.Style == "Generated" then nil else width / 2)) or pointHeadings(pos, closed, fixed)
	for k, p in parts do
		local shape = if bar then Enum.PartType.Block else Enum.PartType.Ball
		if p.Shape ~= shape then
			table.insert(changes, function()
				p.Shape = shape
			end)
		end
		local w = if p:GetAttribute("RoadPointRamp") then joinedWidth or rampWidth else width
		local size = if bar then Vector3.new(math.max(w, 0.5), Tuning.POINT_BAR_HEIGHT, Tuning.POINT_BAR_LENGTH) else Vector3.one * 2
		if (p.Size - size).Magnitude > 1e-3 then
			table.insert(changes, function()
				p.Size = size
			end)
		end
		local transparency = if bar then 0.4 else 0
		if math.abs(p.Transparency - transparency) > 1e-3 then
			table.insert(changes, function()
				p.Transparency = transparency
			end)
		end
		-- a bar lies level across the road; a sphere (or a lone bar) only moves (parts keep 32-bit CFrames: within
		-- a quarter of a degree is lined up)
		local cf, at, h = p.CFrame, pos[k], if bar then headings[k] else nil
		local turned = h ~= nil and (1 - math.abs(cf.LookVector:Dot(h)) > 1e-5 or 1 - cf.UpVector.Y > 1e-5)
		if turned or (cf.Position - at).Magnitude > 1e-3 then
			local want = if h then CFrame.lookAt(at, at + h) else cf - cf.Position + at
			table.insert(changes, function()
				p.CFrame = want
			end)
		end
	end
	return changes
end

return {
	sortedParts = sortedParts,
	SavedPoints = SavedPoints,
	pointUpdates = pointUpdates,
}
