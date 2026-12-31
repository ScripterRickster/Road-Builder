--[[
	PlacedPoints: Placed and saved road points (the SavedPoints table): sorting point parts, saving roads' waypoints, and what
	moving them changes; and laying points, and built roads' own, on the ground.
]]

local Config = require(script.Parent.Config)
local Driveways = require(script.Parent.Driveways)
local Path = require(script.Parent.Path)
local TemplateRoads = require(script.Parent.TemplateRoads)
local RoadData = require(script.Parent.RoadData)
local Connections = require(script.Parent.Connections)
local RampChecks = require(script.Parent.RampChecks)
local LaneArrows = require(script.Parent.LaneArrows)
local Mirror = require(script.Parent.Mirror)
local GroundLine = require(script.Parent.GroundLine)

local S = Config.S
local GROUND = Config.GROUND
local computePath = Path.computePath
local TemplateRoad = TemplateRoads.TemplateRoad
local HttpService = RoadData.HttpService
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

-- What's kept with a saved points folder (see SavedPoints.save), as a table: {} where it can't be read.
local function dataOf(folder: any): any
	local raw = folder:GetAttribute("RoadPointsData")
	if type(raw) == "string" then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(decoded) == "table" then
			return decoded
		end
	end
	return {}
end
-- (its points as they were saved)
local function savedAt(data: any): { any }
	local list = {}
	for _, p in if type(data.points) == "table" then data.points else {} do
		if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" and type(p[3]) == "number" then
			table.insert(list, Vector3.new(p[1], p[2], p[3]))
		end
	end
	return list
end

-- A road's driveways (or what's placed along it: see Street), its points `from`, as they'd lie along it with those at `to`: the same
-- where that's the same line, the other way round too, or can't be told.
local function carried(driveways: any, from: { any }, to: { any }): any
	local back = #from == #to
	for i, p in if back then from else {} do
		back = back and (p - to[#to + 1 - i]).Magnitude < 0.6
	end
	return if back then driveways else Driveways.carry(driveways, from, to, to)
end

-- Whether a saved points folder's points lie right where `list` has them.
local function liesAt(folder: any, list: { any }?): boolean
	local parts = sortedParts(folder)
	if not list or #list ~= #parts then
		return false
	end
	for i, p in parts do
		if (p.CFrame.Position - list[i]).Magnitude > 0.05 then
			return false
		end
	end
	return true
end

-- Whether a saved points folder's points have been moved, added to or taken from since they were saved. at (optional): where its
-- road's points were till now. (One saved by a version before 1.19.1 has a road's as it was built, not where it had been moved to
-- by then: it's by that road alone that they're known not to have been.)
function SavedPoints.edited(folder: any, at: { any }?): boolean
	return not (liesAt(folder, savedAt(dataOf(folder))) or liesAt(folder, at))
end

-- Saves the waypoints of road models `models` under parent, each road's in a Folder named for it ("Road 3", "Ramp 1", a
-- railway track's "Railway 1": numbered as first saved), replacing the points a road already had saved there. Roundabouts are left out (one is
-- placed again rather than moved point by point). build (optional): it's a build that saves them: { from (the folder they were built
-- from), read (its points, as read for that), at ({ [road id] = where its points were till now }) }; then points changed since they
-- were saved, or read, stay as they are (the road's driveways, and what's placed along it, are kept with them all the same). Returns the folders saved, how many
-- roads were left out, and how many folders were left as they are.
function SavedPoints.save(models: { any }, parent: any, build: any?): ({ any }, number, number)
	local existing, counts = {}, { Road = 0, Ramp = 0, Railway = 0 }
	-- (a road's: of several, its folder copied, the one it was built from, else one as it was saved)
	local function better(f: any, than: any, of: string): boolean
		local at = build and build.at and build.at[of]
		return not than or (build ~= nil and f == build.from)
			or (not (build and than == build.from) and SavedPoints.edited(than, at) and not SavedPoints.edited(f, at))
	end
	for _, f in parent:GetChildren() do
		local of = f:GetAttribute("RoadPointsOf")
		if type(of) == "string" then
			existing[of] = if better(f, existing[of], of) then f else existing[of]
			local kind, k = f.Name:match("^(%a+) (%d+)$")
			if kind and counts[kind] then
				counts[kind] = math.max(counts[kind], tonumber(k) or 0)
			end
		end
	end
	-- (a copied road under an id of its own, which it keeps from now on, and so do the other copies there, what each is joined to
	-- with them: see RoadData's stored)
	local byModel = {}
	for _, recs in { RoadData.storedRoads(), RoadData.storedTracks() } do
		local copied = false
		for id, rec in recs do
			byModel[rec.model] = rec
			copied = copied or (rec.model:GetAttribute(RoadData.ID_ATTR) ~= id and table.find(models, rec.model) ~= nil)
		end
		for id, rec in if copied then recs else {} do
			if rec.told or rec.model:GetAttribute(RoadData.ID_ATTR) ~= id then
				RoadData.writeRoad(rec.model, rec)
			end
		end
	end
	local saved, skipped, left = {}, 0, 0
	for _, m in models do
		local rec = byModel[m] or readRoad(m)
		if rec and rec.roundabout then
			skipped += 1
		elseif rec and #rec.points >= 2 then
			local folder = existing[rec.id]
			if folder and build and (if folder == build.from
				then not liesAt(folder, build.read)
				else SavedPoints.edited(folder, build.at and build.at[rec.id]))
			then
				left += 1
				if not rec.track then
					local data = dataOf(folder)
					data.driveways = carried(rec.driveways, rec.points, savedAt(data))
					data.street = carried(rec.street, rec.points, savedAt(data))
					data.traffic = rec.traffic
					folder:SetAttribute("RoadPointsData", HttpService:JSONEncode(data))
				end
				continue
			end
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
			-- (as it is where it is now)
			folder:SetAttribute("RoadPointsData", RoadData.encode(rec, CFrame.new(rec.points[1])))
			folder:SetAttribute("RoadPointsPlace", true)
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
	return saved, skipped, left
end

-- What roads recs ({ [id] = record }) have of their own for traffic (see Traffic), changed just now: kept with their saved points too,
-- however those lie by now.
function SavedPoints.traffic(recs: any)
	local all = if next(recs) then workspace:FindFirstChild(SavedPoints.FOLDER) else nil
	for _, f in if all then all:GetChildren() else {} do
		local rec = recs[f:GetAttribute("RoadPointsOf") or ""]
		if rec then
			local data = dataOf(f)
			data.traffic = rec.traffic
			f:SetAttribute("RoadPointsData", HttpService:JSONEncode(data))
		end
	end
end

-- The saved points folder inst is (or the one a point part inst lies in), or nil.
function SavedPoints.folderOf(inst: any): any
	local f = if inst and inst:IsA("BasePart") then inst.Parent else inst
	return if f and type(f:GetAttribute("RoadPointsOf")) == "string" then f else nil
end

-- What a saved points folder's road is built again from: { id, points (its parts' positions, in order), saved (those as they
-- were saved), now (where each of those is by now, by its number; false: taken away), settings, ramp, turns, driveways, street, links
-- (as saved: nil where it kept none); track (a railway track's), crossings (its crossings' own settings) }.
function SavedPoints.read(folder: any): any
	local points = {}
	for _, p in sortedParts(folder) do
		table.insert(points, p.CFrame.Position)
	end
	local data = dataOf(folder)
	if type(data.settings) == "table" and data.track ~= true then
		RoadData.migrate(data.settings)
	end
	local saved, now = savedAt(data), {}
	for i = 1, #saved do
		local p = folder:FindFirstChild(tostring(i))
		now[i] = if p and p:IsA("BasePart") then p.CFrame.Position else false
	end
	return {
		id = folder:GetAttribute("RoadPointsOf"),
		points = points,
		saved = saved,
		now = now,
		links = if type(data.links) == "table" then data.links else nil,
		settings = if type(data.settings) == "table" then data.settings else nil,
		ramp = if type(data.ramp) == "table" then data.ramp else nil,
		turns = if type(data.turns) == "table" then data.turns else nil,
		given = tonumber(data.given),
		givenJoin = tonumber(data.givenJoin),
		track = if data.track == true then true else nil,
		crossings = if type(data.crossings) == "table" then data.crossings else nil,
		driveways = if type(data.driveways) == "table" then data.driveways else nil,
		street = if type(data.street) == "table" then data.street else nil,
		traffic = if type(data.traffic) == "table" then data.traffic else nil,
		part = RoadData.readPart(data.part, CFrame.identity),
		cut = if type(data.cut) == "table" then data.cut else nil,
	}
end

-- Road `id` has been split in two, its second half road `to` now: other roads' and ramps' kept points under parent, what they're joined to
-- there the half that's at (past(p): whether point p goes with the second), so they're joined to that one if they're built again
-- from them.
function SavedPoints.split(parent: any, id: string, to: string, past: (any) -> boolean)
	for _, f in parent:GetChildren() do
		local of = f:GetAttribute("RoadPointsOf")
		if type(of) ~= "string" or of == id or of == to then
			continue
		end
		local data, changed = dataOf(f), false
		for _, link in if type(data.links) == "table" then data.links else {} do
			if type(link) == "table" and link.id == id and link.at == "finish" then
				link.id, changed = to, true
			end
		end
		local at = savedAt(data)
		for e, p in if type(data.ramp) == "table" and #at > 0 then { start = at[1], finish = at[#at] } else {} do
			if data.ramp[e] == id and past(p) then
				data.ramp[e], changed = to, true
			end
		end
		local turns, moved = {}, false
		for key, t in if type(data.turns) == "table" then data.turns else {} do
			local other, rest = string.match(tostring(key), "^(.*)(#.*)$")
			local p = type(t) == "table" and type(t.at) == "table" and t.at
			local second = other == id and p and past(Vector3.new(tonumber(p[1]) or 0, tonumber(p[2]) or 0, tonumber(p[3]) or 0))
			turns[if second then to .. rest else key] = t
			moved = moved or second == true
		end
		if moved then
			data.turns, changed = turns, true
		end
		if changed then
			f:SetAttribute("RoadPointsData", HttpService:JSONEncode(data))
		end
	end
end

-- What the road built from saved points `info` (see read) is to have along it, of: "driveways" or "street" (what's placed along it): that
-- of rec, the road they were saved from, where it's still there, else what's kept with them; gone along with the points that have been
-- moved since.
function SavedPoints.beside(info: any, rec: any, of: string): any
	local own = if rec then carried(rec[of], rec.points, info.saved) else info[of]
	-- (its points where they were, numbered the other way round: the same line, all along it where that is)
	local back = #info.points >= 2 and #info.points == #info.saved
	for i, p in if back then info.points else {} do
		back = back and (p - info.saved[#info.saved + 1 - i]).Magnitude < 0.6
	end
	if back then
		return own
	end
	local from, to = {}, {}
	for i, q in info.now do
		if q then
			table.insert(from, info.saved[i])
			table.insert(to, q)
		end
	end
	return Driveways.carry(own, from, to, info.points)
end

-- How much of the line through points a runs along the one through b: 0 to 1, less the further off it lies (over or under it too),
-- up to `most` studs to either side of it and 4 over or under it.
local function along(a: { any }, b: { any }, most: number): number
	local on, total = 0, 0
	for i = 2, #a do
		local v = a[i] - a[i - 1]
		local n = math.max(math.ceil(v.Magnitude / 6), 1)
		for k = 1, n do
			local q = a[i - 1] + v * ((k - 0.5) / n)
			total += v.Magnitude / n
			local least = math.huge
			for j = 2, #b do
				local p, w = b[j - 1], b[j] - b[j - 1]
				local flat = Vector3.new(w.X, 0, w.Z)
				local f = math.clamp((q - p):Dot(flat) / math.max(flat:Dot(flat), 1e-6), 0, 1)
				local d = p + w * f - q
				local off = Vector3.new(d.X, 0, d.Z).Magnitude
				if math.abs(d.Y) <= 4 and off <= most then
					least = math.min(least, off + math.abs(d.Y), most)
				end
			end
			on += if least <= most then v.Magnitude / n * (1 - 0.4 * least / most) else 0
		end
	end
	return if total > 0 then on / total else 0
end

-- The points of copies just given ids of their own (see RoadData.settle), copied with them: from now on theirs. That's those that
-- lie by the copy and not by what it was copied from.
function SavedPoints.rekey(settled: { any })
	local all = workspace:FindFirstChild(SavedPoints.FOLDER)
	for _, s in if all then settled else {} do
		for _, f in all:GetChildren() do
			if f:GetAttribute("RoadPointsOf") == s.was then
				local pts, off = SavedPoints.read(f).points, 0
				if #pts == #s.rec.points then
					for i, p in pts do
						off = math.max(off, (p - s.rec.points[i]).Magnitude)
					end
					if off < 0.5 and not liesAt(f, savedAt(dataOf(f))) then
						f:SetAttribute("RoadPointsOf", s.rec.id)
					end
				end
			end
		end
	end
end

-- The road points saved as `info` (see read) in `folder` were saved from, among the stored roads (or tracks) recs, where it's still
-- there: the one with its id running along them, or else along where they were when saved (half of either's way, or more: either may
-- have been carried on, or cut short, since). nil where it's gone, or is somewhere else by now - moved clear of there, only a copy
-- of it left, or these are a copy, its own points nearer it: that isn't to go for being built again here. (elsewhere: there's
-- one so.)
function SavedPoints.road(info: any, recs: any, folder: any): (any, boolean)
	local best: any, most, elsewhere = nil, 0, false
	-- (any other points of its there are)
	local rest: { any } = {}
	for _, f in if folder.Parent then folder.Parent:GetChildren() else {} do
		if f ~= folder and f:GetAttribute("RoadPointsOf") == info.id then
			table.insert(rest, SavedPoints.read(f).points)
		end
	end
	for id, rec in recs do
		if id == info.id or rec.model:GetAttribute(RoadData.ID_ATTR) == info.id then
			local most2 = (tonumber(rec.settings.Width) or Config.DEFAULTS.Width) / 2 + 4
			local function by(pts: { any }): number
				return math.max(along(rec.points, pts, most2), along(pts, rec.points, most2))
			end
			-- (along them as they are now counts for more than along them as saved)
			local now, other = by(info.points), 0
			for _, pts in rest do
				other = math.max(other, by(pts))
			end
			local score = if now >= 0.5 and now > other - 0.01 then 2 + now else 0
			if score == 0 and by(info.saved) >= 0.5 then
				score = if other < 0.5 then by(info.saved) else 0
			elseif score == 0 and folder:GetAttribute("RoadPointsPlace") ~= true then
				-- (saved by a version before 1.19.1, from a road moved by then: where that was isn't known, so by its points, half
				-- of them or more where these are)
				local same = 0
				for i, p in info.points do
					same += if rec.points[i] and (rec.points[i] - p).Magnitude <= 1 then 1 else 0
				end
				score = if same * 2 >= math.max(#info.points, #rec.points) then 0.5 else 0
			end
			if score == 0 then
				elsewhere = true
			elseif score > most + 1e-3 or (score > most - 1e-3 and id == info.id) then
				best, most = rec, math.max(score, most)
			end
		end
	end
	return best, elsewhere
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
-- Width) as a bar lying square across the road there (see pathHeadings), as wide as the road or ramp it will make, with an
-- arrow on each of its lanes where that's turned on (see LaneArrows).
-- roads() = the stored roads and their contexts (recs, ctxOf), only asked for when a point joins a road. width = the
-- road's width as the panel would build it; rampWidth = a ramp's, for when no point joins a road to tell; kind = what the
-- panel builds (see BuildKinds.of). Nothing that already fits changes.
local function pointUpdates(folder: any, roads: any, width: number, rampWidth: number, kind: any): { any }
	local parts = sortedParts(folder)
	local changes = {}
	local pos, fixed, links = {}, {}, {}
	local recs, ctxOf
	local joinedWidth
	-- (for the arrows: how wide the highway's lanes are where a ramp joins it, which way its traffic goes there, and the ends the
	-- road starts and finishes on, as the build has them)
	local joinedLane: number?, flow, ends = nil, {}, {}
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
				local ctx = ctxOf(snap.id)
				joinedLane = joinedLane or ctx.layout.laneW
				flow[k] = if ctx.twoWay then snap.heading * (snap.side * Mirror.hand(ctx.rec.settings)) else snap.heading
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
			local half = p:GetAttribute("RoadPointLinkHalf")
			local point, heading = Connect.endAt(recs, linkId, linkEnd, at, half, TemplateRoad.named(settingsSnapshot()),
				folder:GetAttribute("RoadPointsRoad"))
			if point then
				pos[k], fixed[k], links[k] = point, heading, linkEnd
				if k == 1 or k == #parts then
					ends[if k == 1 then "start" else "finish"] = { id = linkId, at = linkEnd, half = half }
				end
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
	-- (carrying on half of a two-way road, it's built no wider than that half: see Connect.fit)
	local fitted: any = nil
	if next(ends) and not ramp then
		local panel = TemplateRoad.named(settingsSnapshot())
		fitted = Connect.fit(panel, ends, recs)
		width = if fitted.Width ~= panel.Width then fitted.Width else width
	end
	-- (a road's as the path it will follow lies; a ramp's, which rampPlan lays out its own way, by its points)
	local headings = (bar and not ramp and pathHeadings(pos, fixed, links, width / 2,
		if S.Style == "Generated" then nil else width / 2)) or pointHeadings(pos, closed, fixed)
	local arrows = LaneArrows.on(kind)
	local lanes = if not arrows then nil elseif fitted then RoadData.withSettings(fitted, LaneArrows.road) else LaneArrows.road()
	local rampLanes = if arrows and ramp then LaneArrows.ramp(joinedLane) else nil
	-- (whether the road is built from its last point to its first: see Connect.runsBack)
	local back = false
	if lanes and next(ends) then
		local wanted = Config.RAIL.forRoad(TemplateRoad.named(settingsSnapshot()))
		wanted.BridgeWhole, wanted.TunnelWhole = kind.bridge == true, kind.tunnel == true
		back = Connect.runsBack(ends, wanted, recs)
	end
	-- Whether the bar at point k, its front facing `look`, faces the way the road will run there (1), or back along it (-1). On another
	-- road's end its heading is that road's own way: going on from its finish, or into its start, the new one runs so too; from its
	-- start, or into its finish, against it. A ramp beside a highway runs on to its next point (a first one alone: as traffic goes there).
	local onward = if arrows and next(fixed) then pointHeadings(pos, closed) else headings
	local function facing(k: number, look: any): number
		local h = headings[k]
		if not h then
			return 1
		end
		local with = true
		if fixed[k] then
			local at = if k == 1 or k == #parts then links[k] else nil
			local way = onward[k] or flow[k]
			with = if at then (at == "finish") == (k == 1) else way == nil or h:Dot(way) >= 0
		end
		return if ((look:Dot(h) >= 0) == with) ~= back then 1 else -1
	end
	for k, p in parts do
		local shape = if bar then Enum.PartType.Block else Enum.PartType.Ball
		if p.Shape ~= shape then
			table.insert(changes, function()
				p.Shape = shape
			end)
		end
		local w, shown = width, lanes
		if p:GetAttribute("RoadPointRamp") then
			w, shown = joinedWidth or rampWidth, rampLanes
		end
		local size = if bar then Vector3.new(math.max(w, 0.5), Tuning.POINT_BAR_HEIGHT, Tuning.POINT_BAR_LENGTH) else Vector3.one * 2
		if (p.Size - size).Magnitude > 1e-3 then
			table.insert(changes, function()
				p.Size = size
			end)
		end
		local transparency = if not bar then 0 elseif shown then LaneArrows.TRANSPARENCY else 0.4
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
			cf = want
			table.insert(changes, function()
				p.CFrame = want
			end)
		end
		LaneArrows.update(changes, p, size, shown, facing(k, cf.LookVector))
	end
	return changes
end

--------------------------------------------------------------------------------
-- Points on the ground
--------------------------------------------------------------------------------

-- A place where another road lies further over or under the ground than this has room under it (or over it): one laid on the ground passes it by.
local PASSES = 14
local LAID = "Lay Points On The Ground"

-- Road (or track) rec, or points with settings `set`, as laid out till now: { way (see GroundLine.wayOf), half (how far it reaches to either side),
-- meets (how far apart in height it joins another), rise (its Height Offset), closed, x0, z0, x1, z1 (all it covers) }; nil where it's no line.
local function lineOf(points: { any }, set: any, half: number?): any
	return RoadData.withSettings(set, function(): any
		local pts, _, closed = GroundLine.apart(points, S.Closed)
		if #pts < 2 then
			return nil
		end
		local walks = if S.Style == "Generated"
			then math.max(if S.LeftSidewalk then S.SidewalkWidth else 0, if S.RightSidewalk then S.SidewalkWidth else 0) else 0
		local ok, reach = pcall(TemplateRoad.reach, set)
		local line: any = {
			half = half or (if ok and type(reach) == "number" then reach else S.Width / 2) + walks,
			meets = S.JoinDistance, rise = S.HeightOffset, closed = closed, smooth = S.Smooth,
		}
		line.way = GroundLine.wayOf(pts, closed, line.half)
		line.x0, line.z0, line.x1, line.z1 = math.huge, math.huge, -math.huge, -math.huge
		for i, x in line.way.x do
			local z = line.way.z[i]
			line.x0, line.x1 = math.min(line.x0, x), math.max(line.x1, x)
			line.z0, line.z1 = math.min(line.z0, z), math.max(line.z1, z)
		end
		return line
	end)
end

-- How far (x, z) lies from line `way` in plan, and how high that is at the nearest place.
local function nearestOn(way: any, x: number, z: number): (number, number)
	local best, y = math.huge, 0
	for i = 2, #way.x do
		local ax, az = way.x[i - 1], way.z[i - 1]
		local vx, vz = way.x[i] - ax, way.z[i] - az
		local t = math.clamp(((x - ax) * vx + (z - az) * vz) / math.max(vx * vx + vz * vz, 1e-9), 0, 1)
		local dx, dz = ax + vx * t - x, az + vz * t - z
		local d = dx * dx + dz * dz
		if d < best then
			best, y = d, way.y[i - 1] + (way.y[i] - way.y[i - 1]) * t
		end
	end
	return math.sqrt(best), y
end

-- Where line L meets line O, or passes over or under it: { { x, z, y (L's height there), o (O's), e (1 | 2: L's first or last point; nil: between them) } }.
local function meetings(L: any, O: any): { any }
	local out = {}
	local pad = L.half + O.half + math.max(L.meets, O.meets) + 4
	if L.x1 + pad < O.x0 or O.x1 + pad < L.x0 or L.z1 + pad < O.z0 or O.z1 + pad < L.z0 then
		return out
	end
	local a, b = L.way, O.way
	-- (its ends: on the other, or stopping by its edge)
	for e, i in if L.closed then {} else { 1, #a.x } do
		local d, y = nearestOn(b, a.x[i], a.z[i])
		if d <= O.half + L.meets then
			table.insert(out, { x = a.x[i], z = a.z[i], y = a.y[i], o = y, e = e })
		end
	end
	local function add(x: number, z: number, y: number, o: number)
		for _, m in out do
			if (m.x - x) ^ 2 + (m.z - z) ^ 2 < 64 then
				return
			end
		end
		table.insert(out, { x = x, z = z, y = y, o = o })
	end
	-- (the other's, by it)
	for _, i in if O.closed then {} else { 1, #b.x } do
		local d, y = nearestOn(a, b.x[i], b.z[i])
		if d <= L.half + O.half + L.meets then
			add(b.x[i], b.z[i], y, b.y[i])
		end
	end
	for i = 2, #a.x do
		local px, pz = a.x[i - 1], a.z[i - 1]
		local rx, rz = a.x[i] - px, a.z[i] - pz
		if math.max(px, px + rx) < O.x0 or math.min(px, px + rx) > O.x1 or math.max(pz, pz + rz) < O.z0 or math.min(pz, pz + rz) > O.z1 then
			continue
		end
		for j = 2, #b.x do
			local qx, qz = b.x[j - 1] - px, b.z[j - 1] - pz
			local wx, wz = b.x[j] - b.x[j - 1], b.z[j] - b.z[j - 1]
			local den = rx * wz - rz * wx
			if math.abs(den) > 1e-9 then
				local t, u = (qx * wz - qz * wx) / den, (qx * rz - qz * rx) / den
				if t >= 0 and t <= 1 and u >= 0 and u <= 1 then
					add(px + rx * t, pz + rz * t, a.y[i - 1] + (a.y[i] - a.y[i - 1]) * t, b.y[j - 1] + (b.y[j] - b.y[j - 1]) * u)
				end
			end
		end
	end
	return out
end

-- Points laid on the ground (see GroundLine.lay) by `how` ({ steepest, over, height, id (whose they are) }), with settings `set` (a road's, or the
-- panel's), but where they meet what's built (others: { { line, now (its line as it's going to be; nil: as it is) } }): there they go on meeting it.
-- line: they're a built road's, as that lies till now (nil: nothing's built from them yet); keep ({ [1 | 2] = true }): an end that stays as high as it is.
local function laidOn(points: { any }, set: any, how: any, others: { any }, line: any, keep: any): ({ any }, any)
	local L = line or lineOf(points, set, if how.width then how.width / 2 else nil)
	local ends, kept = {}, {}
	for e in keep or {} do
		ends[e] = points[if e == 1 then 1 else #points].Y
	end
	-- (level with it for some way before and after, where it's the other that runs on through: a road stopping at one is laid level with that up to its corners)
	local function landing(m: any, y: number, far: number)
		local way = L.way
		local at, near = 1, math.huge
		for i, x in way.x do
			local d = (x - m.x) ^ 2 + (way.z[i] - m.z) ^ 2
			if d < near then
				at, near = i, d
			end
		end
		local function off(i: number): number
			return math.sqrt((way.x[i] - m.x) ^ 2 + (way.z[i] - m.z) ^ 2)
		end
		for _, dir in { 1, -1 } do
			local i = at + dir
			while way.x[i] and off(i) < far do
				i += dir
			end
			if way.x[i] then
				-- (right where it's that far)
				local a, b = off(i - dir), off(i)
				local t = math.clamp((far - a) / math.max(b - a, 1e-6), 0, 1)
				table.insert(kept, Vector3.new(way.x[i - dir] + (way.x[i] - way.x[i - dir]) * t, y, way.z[i - dir] + (way.z[i] - way.z[i - dir]) * t))
			end
		end
	end
	local met: { any } = {}
	for _, other in if L then others else {} do
		for _, m in meetings(L, other.line) do
			local y = if other.now then select(2, nearestOn(other.now.way, m.x, m.z)) else m.o
			local ground = how.height(m.x, m.z)
			if line and math.abs(m.y - m.o) > math.max(L.meets, 0.5) then
				-- (one over the other already: that stays, but where the other is well clear of the ground)
				y = if ground and math.abs(y - ground) > PASSES then nil else m.y + y - m.o
			elseif not line and ground and math.abs(y - ground) > PASSES then
				y = nil
			elseif y then
				y += other.line.rise - L.rise
				m.level = m.e ~= nil or other.line.half > L.half + 0.01
					or (other.line.half > L.half - 0.01 and (other.id or "") < (how.id or "~"))
				m.far = other.line.half + 20
			end
			if y then
				m.keeps = y
				table.insert(met, m)
			end
			if y and m.e and not ends[m.e] then
				ends[m.e] = y
			elseif y and not m.e then
				table.insert(kept, Vector3.new(m.x, y, m.z))
			end
		end
	end
	for _, m in met do
		local alone = m.level == true
		for _, n in met do
			alone = alone and (n == m or (n.x - m.x) ^ 2 + (n.z - m.z) ^ 2 > (3 * m.far) ^ 2)
		end
		if alone then
			landing(m, m.keeps, m.far)
		end
	end
	-- (Put It Back Afterwards off: nothing's known of the ground there was, only what the road made of it, a little under its top. It lies on that already:
	-- looked at as any other ground, it would sink by that much each time)
	local height, own, strange = how.height, 0, 0
	if line and GROUND.asked(set) and set.GroundKeep == false then
		height = function(x: number, z: number): number?
			local y = how.height(x, z)
			local _, top = nearestOn(line.way, x, z)
			local its = y ~= nil and y < top + GROUND.SINK and y > top - GROUND.DIP - GROUND.SINK
			own, strange = own + (if its then 1 else 0), strange + (if its then 0 else 1)
			return if its then top else y
		end
	end
	local out, info = RoadData.withSettings(set, function(): (any, any)
		return GroundLine.lay(points, {
			steepest = how.steepest, over = how.over, height = height, closed = S.Closed, width = if L then 2 * L.half else how.width,
			ends = ends, kept = kept,
		})
	end)
	if own > 0 and strange == 0 then
		local steep, way = 0, line.way
		for i = 2, #way.s do
			steep = math.max(steep, math.abs(way.y[i] - way.y[i - 1]) / math.max(way.s[i] - way.s[i - 1], 1e-3))
		end
		if 100 * steep <= how.steepest * 1.01 then
			out, info = table.clone(points), { cut = 0, fill = 0, bare = 0, from = {}, own = true }
			for i in points do
				info.from[i] = i
			end
		end
	end
	info.held = #met + (if next(keep or {}) then 1 else 0)
	return out, info
end

-- What's along a road (its driveways, or what's placed along it), as high as the road is there by now: `was`, `now` its line before and after.
local function lifted(list: any, was: any, now: any): any
	if type(list) ~= "table" or not (was and now) then
		return list
	end
	local out = table.clone(list)
	for i, d in list do
		if type(d) == "table" then
			local copy = table.clone(d)
			for _, k in { "a", "b" } do
				local p = d[k]
				if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" and type(p[3]) == "number" then
					local _, y0 = nearestOn(was.way, p[1], p[3])
					local _, y1 = nearestOn(now.way, p[1], p[3])
					copy[k] = { p[1], p[2] + y1 - y0, p[3] }
				end
			end
			out[i] = copy
		end
	end
	return out
end

-- Point parts `parts`, in order, put where `points` are (from: which of them each of those is, or false: a new one, a copy of the one before it), numbered to
-- stay in order: afresh from 1 (all), or the new ones between those they're between. Returns them all, in order.
local function putAt(parts: { any }, points: { any }, from: { any }, all: boolean): { any }
	local function key(p: any): number?
		return p:GetAttribute("RoadPointIndex") or tonumber(p.Name:match("%d+%.?%d*"))
	end
	local rising = true
	for i, p in parts do
		local k, before = key(p), if i > 1 then key(parts[i - 1]) else -1
		rising = rising and k ~= nil and before ~= nil and k > before
	end
	local out = {}
	for j, at in points do
		local i, p = from[j], nil
		if i then
			p = parts[i]
		else
			p = out[j - 1]:Clone()
			for _, name in { "RoadPointJoins", "RoadPointLinkId", "RoadPointLinkEnd", "RoadPointLinkHalf" } do
				p:SetAttribute(name, nil)
			end
			p.Parent = out[j - 1].Parent
		end
		if (p.CFrame.Position - at).Magnitude > 1e-4 then
			p.CFrame = p.CFrame - p.CFrame.Position + at
		end
		out[j] = p
	end
	local function number(p: any, k: number)
		local text = string.gsub(string.gsub(string.format("%.4f", k), "0+$", ""), "%.$", "")
		if all or not rising or p:GetAttribute("RoadPointIndex") ~= nil then
			p:SetAttribute("RoadPointIndex", tonumber(text))
		end
		if rising or all then
			p.Name = if string.match(p.Name, "%d") then (string.gsub(p.Name, "%d+%.?%d*", text, 1)) else p.Name .. text
		end
		local gui = p:FindFirstChildWhichIsA("BillboardGui")
		local label = gui and gui:FindFirstChildWhichIsA("TextLabel")
		if label then
			label.Text = text
		end
	end
	for j, p in out do
		if all or not rising then
			number(p, j)
		elseif not from[j] then
			-- (how many new ones there are together, and which of them this is)
			local a, b = j, j
			while not from[a] do
				a -= 1
			end
			while b <= #out and not from[b] do
				b += 1
			end
			local lo = key(parts[from[a]]) :: number
			local hi = if from[b] then key(parts[from[b]]) :: number else lo + 1
			number(p, lo + (hi - lo) * (j - a) / (b - a))
		end
	end
	return out
end

-- The button Lay Points On The Ground: the points placed that nothing's been built from yet, if there are any; else the points selected (a folder of
-- them, one of a folder's, or their parts); else the roads and tracks selected, built again on it with their own settings; else the points placed, built
-- from or not. A road and the points placed it was built from are laid together, whichever it is. All in one undo step. ui: the panel's run, record (its batch), build, setStatus, status, and line (optional: lines placed points up,
-- inside a recording). how (optional): { steepest (%), over (studs), height ((x, z) -> the ground's height, or nil), width (what the points are to
-- carry, across) }; else as the panel has it (LineSteepest, LineSmooth), the terrain or baseplate under them as it was before any road, the panel's road.
local function layOnGround(ui: any, how: any?)
	ui.run(function()
		local asked: any = how or {}
		local steepest = tonumber(asked.steepest) or tonumber(S.LineSteepest) or 8
		local over = tonumber(asked.over) or GroundLine.OVER[S.LineSmooth or ""] or GroundLine.OVER.Evenly
		local picked: { any } = Config.Selection:Get()
		local placed: any = workspace:FindFirstChild(Config.POINTS_FOLDER)
		local parts: { any } = if placed then sortedParts(placed) else {}
		local mode = if #parts > 0 and placed:GetAttribute("RoadPointsBuilt") ~= true then "placed" else nil
		-- (what's selected: anything built, any part of it, is that)
		local recs = if mode then {} else RoadData.selected(picked)
		-- (what was built from the points placed, while it goes through them still. On its own each would be in the other's way: the points would keep to where
		-- the road lies, and Build, pressed again, would leave that and build another)
		local twin: any = nil
		if not mode and #parts >= 2 then
			local id = placed:GetAttribute("RoadPointsRoad")
			local rec = RoadData.storedRoads()[id] or RoadData.storedTracks()[id]
			local same = rec ~= nil and #rec.points == #parts
			for i, p in if same then parts else {} do
				same = same and (p.Position - rec.points[i]).Magnitude <= 0.5
			end
			twin = if same then rec else nil
		end
		if not mode then
			local loose, folder = {}, nil
			local function built(o: any): boolean
				local m = o
				while m and m ~= workspace and not m:GetAttribute(RoadData.ID_ATTR) do
					m = m.Parent
				end
				return m ~= nil and m ~= workspace
			end
			for _, o in picked do
				if o:IsA("BasePart") and not o:IsA("Terrain") and not built(o) then
					table.insert(loose, o)
				elseif #picked == 1 and (o:IsA("Folder") or o:IsA("Model")) and not built(o) and #sortedParts(o) >= 2 then
					folder = o
				end
			end
			-- (one of a folder's: all of them; several of them: in its order)
			local its = if #loose > 0 then SavedPoints.folderOf(loose[1]) or (if loose[1].Parent == placed then placed else nil) else nil
			if its and #loose == 1 then
				folder = its
			elseif its then
				local list = {}
				for _, p in sortedParts(its) do
					if table.find(loose, p) then
						table.insert(list, p)
					end
				end
				loose = if #list == #loose then list else loose
			end
			local chosen = if folder then sortedParts(folder) else loose
			if #chosen >= 2 and not (twin and folder == placed) then
				mode, parts, placed = "points", chosen, if folder == placed then placed else nil
			elseif #recs > 0 or twin then
				mode, recs = "roads", if #recs > 0 then recs else RoadData.selected({ twin.model })
			elseif #parts > 0 then
				mode = "placed"
			else
				error("Place some points first, or select points, or a built road or railway track (any part of it).", 0)
			end
		end

		-- (what's built, and where; never the ground)
		local roads, tracks = RoadData.storedRoads(), RoadData.storedTracks()
		Connect.resolve(roads)
		local but, top, others = {}, -math.huge, {}
		for _, name in { Config.ROADS_FOLDER, Config.POINTS_FOLDER, Config.TEMPLATES_FOLDER, SavedPoints.FOLDER } do
			local f = workspace:FindFirstChild(name)
			if f then
				table.insert(but, f)
			end
		end
		for _, list in { roads, tracks } do
			for id, rec in list do
				local line = if #rec.points >= 2 then lineOf(rec.points, rec.settings) else nil
				others[id] = if line then { line = line, id = id } else nil
				for _, p in rec.points do
					top = math.max(top, p.Y)
				end
			end
		end
		for _, p in parts do
			table.insert(but, p)
			top = math.max(top, p.Position.Y)
		end
		local by: any = {
			steepest = steepest, over = over, width = tonumber(asked.width),
			height = asked.height or GroundLine.groundFrom(if top > -math.huge then top else 0, but),
		}

		local all: any = { cut = 0, fill = 0, bare = 0, held = 0, added = 0, steepest = nil }
		local function count(info: any)
			all.cut, all.fill = math.max(all.cut, info.cut), math.max(all.fill, info.fill)
			all.bare, all.held, all.own = all.bare + info.bare, all.held + (info.held or 0), all.own or info.own
			all.steepest = if info.steepest then math.max(all.steepest or 0, info.steepest) else all.steepest
			for _, i in info.from do
				all.added += if i then 0 else 1
			end
		end
		local function bareAll(info: any, what: string)
			if info.bare > 0 and info.cut == 0 and info.fill == 0 then
				error(string.format("There's no ground under %s: no terrain or baseplate, straight down from above.", what), 0)
			end
		end
		local function extras(): string
			local said = if all.own and all.cut + all.fill == 0 then "" else string.format(" Deepest cut %.1f studs, highest bank %.1f.", all.cut, all.fill)
			if all.own then
				said ..= " Put It Back Afterwards is off, so nothing's known of the ground from before the road: it stays on what it made of it."
			end
			if all.steepest then
				said ..= string.format(" It gets steeper than the %g %% you asked for: up to %.1f %%. What it joins stays as high as it is, and that's as gentle "
					.. "as the way there can be.", steepest, all.steepest)
			end
			if all.bare > 1 then
				said ..= string.format(" There's no ground under about %d studs of it: it runs straight on there.", math.ceil(all.bare))
			end
			return said
		end

		if mode ~= "roads" then
			local points, keep = {}, {}
			for i, p in parts do
				points[i] = p.Position
			end
			for e, p in { parts[1], if #parts > 1 then parts[#parts] else nil } do
				keep[e] = if p:GetAttribute("RoadPointLinkId") or p:GetAttribute("RoadPointJoins") then true else nil
			end
			local out, info = laidOn(points, settingsSnapshot(), by, (function(): { any }
				local list = {}
				for _, other in others do
					table.insert(list, other)
				end
				return list
			end)(), nil, keep)
			bareAll(info, "these points")
			count(info)
			ui.record(LAID, function()
				local list = putAt(parts, out, info.from, placed ~= nil and mode == "placed")
				if mode == "placed" and ui.line then
					ui.line()
				elseif mode == "points" and #picked > 1 then
					Config.Selection:Set(list)
				end
			end)
			ui.setStatus(string.format("The %s on the ground now%s.%s%s", if #parts == 1 then "point lies" else string.format("%d points lie", #parts),
				if all.added > 0 then string.format(", with %d more where its slope changes: %d in all", all.added, #out) else "",
				extras(), if all.held > 0 then " Where they meet what's built, they keep to its height." else ""))
			return
		end

		-- (roads: all but ramps and rings, which lie as what they join does, and those that are a bridge or a tunnel all along. Tracks first, then the widest:
		-- what's laid after keeps to those where they meet)
		local list, left = {}, 0
		for _, rec in recs do
			if rec.ramp or rec.roundabout or rec.settings.BridgeWhole == true or rec.settings.TunnelWhole == true or not others[rec.id] then
				left += 1
			else
				table.insert(list, { rec = rec, id = rec.id, line = others[rec.id].line })
			end
		end
		if #list == 0 then
			error("Only roads and railway tracks lie on the ground: ramps and roundabouts go by the roads they join, and a bridge or a tunnel all along stays "
				.. "as it is. Select another.", 0)
		end
		table.sort(list, function(a, b)
			if (a.rec.track == true) ~= (b.rec.track == true) then
				return a.rec.track == true
			elseif a.line.half ~= b.line.half then
				return a.line.half > b.line.half
			end
			return a.id < b.id
		end)
		for i, one in list do
			local rest = {}
			for id, other in others do
				local later = false
				for j = i + 1, #list do
					later = later or list[j].id == id
				end
				if id ~= one.id and not later then
					table.insert(rest, other)
				end
			end
			by.id = one.id
			one.points, one.info = laidOn(one.rec.points, one.rec.settings, by, rest, one.line, nil)
			bareAll(one.info, if #list == 1 then "this road" else "one of these roads")
			count(one.info)
			one.now = lineOf(one.points, one.rec.settings)
			others[one.id].now = one.now
			one.driveways, one.street = lifted(one.rec.driveways, one.line, one.now), lifted(one.rec.street, one.line, one.now)
		end
		ui.record(LAID, function()
			for i, one in list do
				-- (among the others as they're going to be, so what joins it stays joined)
				local now = RoadData.storedRoads()
				for j = i + 1, #list do
					local their = now[list[j].id]
					if their then
						their.points, their.driveways, their.street = list[j].points, list[j].driveways, list[j].street
					end
				end
				local rec = RoadData.again(one.rec) or error(string.format("'%s' was deleted while this was running, so nothing was changed.",
					one.rec.model.Name), 0)
				ui.build(one.points, {
					id = rec.id, model = rec.model, pivot = rec.pivot, settings = rec.settings, crossings = rec.crossings,
					driveways = one.driveways, street = one.street,
				}, nil, nil, now, nil, nil, nil, nil, rec.track)
				if twin and twin.id == one.id then
					-- (each as far off the road's own point as it was: one on another road's end lies on its surface)
					local at = table.clone(one.points)
					for j, k in one.info.from do
						at[j] += if k then parts[k].Position - twin.points[k] else Vector3.zero
					end
					putAt(parts, at, one.info.from, true)
					if ui.line then
						ui.line()
					end
				end
			end
		end, nil, true)
		ui.setStatus(string.format("%s on the ground now%s.%s%s%s %s", if #list == 1 then "The road lies" else string.format("%d roads lie", #list),
			if all.added > 0 then string.format(", with %d more points where the slope changes", all.added) else "", extras(),
			if all.held > 0 then " Where they meet others, they stay together." else "",
			if left > 0 then string.format(" %d left as they are (ramps, roundabouts, or a bridge or tunnel all along).", left) else "", ui.status()))
	end)
end

return {
	sortedParts = sortedParts,
	SavedPoints = SavedPoints,
	pointUpdates = pointUpdates,
	layOnGround = layOnGround,
}
