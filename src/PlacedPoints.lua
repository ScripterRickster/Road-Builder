--[[
	PlacedPoints: Placed and saved road points (the SavedPoints table): sorting point parts, saving roads' waypoints, and what
	moving them changes.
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

local S = Config.S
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

return {
	sortedParts = sortedParts,
	SavedPoints = SavedPoints,
	pointUpdates = pointUpdates,
}
