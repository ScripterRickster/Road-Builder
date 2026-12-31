--[[
	RunTracks: A part of the script that runs trains (see TrainScript, whose header says what the parts share), a ModuleScript in that named Tracks: SOURCE is
	what it says.
]]

return {
	NAME = "Tracks",
	SOURCE = [==[
-- The tracks trains run on: the pieces Road Builder laid down in Workspace > TrainPaths, read once as the game starts; and how fast a train may be
-- at each of their points.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local HttpService = game:GetService("HttpService")
	local STEP = 10 -- (how far apart a piece's points are at the most: more are put in between those it was laid down with)
	local NEAR = 15 -- (how much of what's before and after a point counts for how sharply it bends there)
	local UP = Vector3.yAxis

	local top = nil
	for _, d in workspace:GetDescendants() do
		if d:GetAttribute("RoadBuilderTrains") == 1 then
			top = d
			break
		end
	end
	if not top then
		T.say("no trains run, as there are no paths for them in the Workspace. Press Run Trains first")
		return false
	end

	local function listIn(inst, name)
		local ok, list = pcall(HttpService.JSONDecode, HttpService, inst:GetAttribute(name))
		return if ok and type(list) == "table" then list else {}
	end
	-- (the stops' models, by their ids)
	local models = {}
	for _, d in workspace:GetDescendants() do
		local id = d:GetAttribute("RoadBuilderId")
		if id and d:IsA("Model") then
			models[id] = d
		end
	end

	local pieces, count = {}, 0
	for _, inst in top:GetChildren() do
		local id, text = inst:GetAttribute("Id"), inst:GetAttribute("Points")
		if id == nil or type(text) ~= "string" then
			continue
		end
		T.rest()
		local piece = {
			id = id, inst = inst, kind = inst:GetAttribute("Kind"), way = inst:GetAttribute("Way") or 0, width = inst:GetAttribute("Width") or 10.5,
			gauge = inst:GetAttribute("Gauge") or 5, owner = inst:GetAttribute("Owner"), track = inst:GetAttribute("Track"), at = {}, up = {}, far = {},
			bend = {}, length = 0, stops = {}, with = {}, nexts = {}, befores = {}, speed = { [1] = {}, [-1] = {} }, fast = {}, crossings = {},
		}
		local leans, laid = {}, {} -- (laid: which of its points are those it was laid down with)
		for x, y, z, lean in string.gmatch(text, "([%-%d%.]+),([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)") do
			local p, k = Vector3.new(tonumber(x), tonumber(y), tonumber(z)), tonumber(lean)
			local a, b = piece.at[#piece.at], leans[#leans]
			local n = if a then math.max(math.ceil((p - a).Magnitude / STEP), 1) else 1
			for i = 1, n do
				local f = i / n
				table.insert(piece.at, if a then a:Lerp(p, f) else p)
				table.insert(leans, if a then b + (k - b) * f else k)
			end
			table.insert(laid, #piece.at)
		end
		local at, n = piece.at, #piece.at
		if n < 2 then
			continue
		end
		for i, p in at do
			piece.length += if i > 1 then (p - at[i - 1]).Magnitude else 0
			piece.far[i] = piece.length
			local look = at[math.min(i + 1, n)] - at[math.max(i - 1, 1)]
			local right = (Vector3.new(-look.Z, 0, look.X).Unit + UP * leans[i]).Unit
			piece.up[i] = right:Cross(look.Unit).Unit
		end
		-- (how sharply it bends at each it was laid down with, one over the radius: how much it turns there, over half of what's before and after it; its ends
		-- as those beside them; and at the others as at the nearest of those, if that's near)
		for i, k in laid do
			local before, after = at[laid[i - 1]], at[laid[i + 1]]
			if before and after then
				local a, b = at[k] - before, after - at[k]
				local turned = math.abs((math.atan2(b.X, b.Z) - math.atan2(a.X, a.Z) + math.pi) % (2 * math.pi) - math.pi)
				piece.bend[k] = turned / math.max((math.min(a.Magnitude, NEAR) + math.min(b.Magnitude, NEAR)) / 2, 1)
			end
		end
		piece.bend[1], piece.bend[n] = piece.bend[laid[2]] or 0, piece.bend[laid[#laid - 1]] or 0
		for i = 2, #laid do
			local a, b = laid[i - 1], laid[i]
			for k = a + 1, b - 1 do
				local s = piece.far[k]
				piece.bend[k] = math.max(if s - piece.far[a] <= STEP then piece.bend[a] else 0, if piece.far[b] - s <= STEP then piece.bend[b] else 0)
			end
		end
		for i = 1, n do
			local banked = math.min(math.abs(leans[i]), math.abs(leans[math.max(i - 1, 1)]), math.abs(leans[math.min(i + 1, n)])) > 0.03
			local fast = math.sqrt(T.SIDEWAYS / math.max(piece.bend[i], 1e-6)) * (if banked then T.BANKED else 1)
			piece.fast[i], piece.speed[1][i], piece.speed[-1][i] = fast, fast, fast
		end
		-- (and so that it can brake in time for those after it, whichever way it goes)
		for way, speeds in piece.speed do
			for i = if way > 0 then n - 1 else 2, if way > 0 then 1 else n, -way do
				local after = speeds[i + way] ^ 2 + 2 * T.EASE * math.abs(piece.far[i + way] - piece.far[i])
				speeds[i] = math.min(speeds[i], math.sqrt(after))
			end
		end
		pieces[id] = piece
		count += 1
	end
	if count == 0 then
		T.say("no trains run, as there's no track among the paths in the Workspace. Build a railway or a tram line, then press Run Trains")
		return false
	end
	for _, piece in pieces do
		for name, list in { Next = piece.nexts, Before = piece.befores } do
			for _, to in listIn(piece.inst, name) do
				if pieces[to.id] then
					table.insert(list, { piece = pieces[to.id], way = if to["end"] == "start" then 1 else -1 })
				end
			end
		end
		for _, stop in listIn(piece.inst, "Stops") do
			stop.piece, stop.model = piece, models[stop.id]
			table.insert(piece.stops, stop)
		end
		for _, near in listIn(piece.inst, "With") do
			if pieces[near.id] then
				near.piece = pieces[near.id]
				table.insert(piece.with, near)
			end
		end
	end
	T.top, T.pieces = top, pieces

	-- Where a piece is s studs along it, which way it goes on there, and which way is up.
	function T.spot(piece, s)
		local far, low, high = piece.far, 1, #piece.far
		s = math.clamp(s, 0, piece.length)
		while high - low > 1 do
			local middle = (low + high) // 2
			if far[middle] <= s then
				low = middle
			else
				high = middle
			end
		end
		local a, b = piece.at[low], piece.at[high]
		local f = (s - far[low]) / math.max(far[high] - far[low], 1e-6)
		return a:Lerp(b, f), (b - a).Unit, piece.up[low]:Lerp(piece.up[high], f).Unit
	end
	-- The track nearest to a place, how far along it that is and how far off; nil: none within `most` studs.
	function T.nearest(at, most)
		local best, s, off = nil, nil, most
		for _, piece in pieces do
			for i = 2, #piece.at do
				local a, b = piece.at[i - 1], piece.at[i]
				if (a - at).Magnitude < off + STEP + 1 then
					local v = b - a
					local f = math.clamp((at - a):Dot(v) / math.max(v:Dot(v), 1e-6), 0, 1)
					local away = (a + v * f - at).Magnitude
					if away <= off then
						best, s, off = piece, piece.far[i - 1] + v.Magnitude * f, away
					end
				end
			end
		end
		return best, s, if best then off else nil
	end
	-- (where the tracks cross roads on the level: { s, model }, by the crossings' own attributes)
	for _, d in workspace:GetDescendants() do
		if d.Name == "LevelCrossing" and d:IsA("Model") and d:GetAttribute("CrossingTrack") ~= nil then
			local at = d:GetPivot().Position
			for _, piece in pieces do
				for i = 2, if piece.owner == d:GetAttribute("CrossingTrack") then #piece.at else 0 do
					local a, v = piece.at[i - 1], piece.at[i] - piece.at[i - 1]
					local f = (at - a):Dot(v) / math.max(v:Dot(v), 1e-6)
					local off = a + v * f - at
					-- (its pivot is in the middle of all its tracks: those side by side with that count too)
					if f >= 0 and f < 1 and math.abs(off.Y) < 6 and Vector3.new(off.X, 0, off.Z).Magnitude < 60 then
						local s, there = piece.far[i - 1] + v.Magnitude * f, false
						for _, one in piece.crossings do
							there = there or math.abs(one.s - s) < 12 -- (the road's model and the track's are one)
						end
						if not there then
							table.insert(piece.crossings, { s = s, model = d })
						end
					end
				end
			end
		end
	end
	return true
end
]==],
}
