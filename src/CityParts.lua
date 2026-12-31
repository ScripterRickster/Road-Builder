--[[
	CityParts: About how many parts a city takes, told from its plan (a CityPlan, see CityRoads) before any of it is built: what each street, circle, crossing
	and bridge comes to, counted on four real places as they were built; and its traffic lights by what will stand there: how many ways in, with how many
	lanes, how many crosswalks, and what one light and one signal for people are made of in that country (counted on one of each, made and thrown away).

	CityParts.count(plan, base) -> all of them, and how many of those are its traffic lights'. base: the settings its roads are built with but for their own.
]]

local Config = require(script.Parent.Config)
local LightParts = require(script.Parent.LightParts)
local RoadData = require(script.Parent.RoadData)
local SignalStyles = require(script.Parent.SignalStyles)
local TrafficLights = require(script.Parent.TrafficLights)

local CityParts: any = {}

local DEFAULTS = Config.DEFAULTS
-- how near a joint of the plan is to traffic lights that are its own (studs)
local BY = 40
-- SR Studios' models (they may not be loaded yet): a light, a signal for people, a pole with all that goes with it, and the ring each light hangs by
local THEIRS = { over = 9, post = 9, person = 13, mast = 17, ring = 1 }

local function flat(a: any, b: any): number
	return math.sqrt((a[1] - b[1]) ^ 2 + (a[3] - b[3]) ^ 2)
end

-- What the pieces of a set of lights with settings `set` (whole) are made of, once for each look: { over (a light on an arm), post (on a post), person,
-- mast, ring }.
local known: { [string]: any } = {}
local function piecesOf(set: any): any
	local style = SignalStyles.of(set.LightsModels)
	local own = LightParts.model("TrafficLight", set)
	if (own == nil or LightParts.isTheirs(own)) and (set.LightsModels == "SR Studios" or (style and style.theirs)) then
		return THEIRS
	end
	local key = table.concat({ tostring(set.LightsModels), tostring(set.LightsHeads), tostring(set.LightsBackplates), tostring(set.LightsVisors),
		tostring(set.LightsWalkEnd), tostring(set.TrafficLightModel), tostring(set.WalkSignalModel) }, "|")
	if not known[key] then
		local function parts(fn: (any) -> ()): number
			local folder = Instance.new("Folder")
			pcall(fn, folder)
			local n = 0
			for _, d in folder:GetDescendants() do
				n += if d:IsA("BasePart") then 1 else 0
			end
			folder:Destroy()
			return n
		end
		RoadData.withSettings(set, function()
			local look = LightParts.look(set)
			local function head(on: string): number
				return parts(function(folder: any)
					LightParts.head(folder, CFrame.new(0, 12, 0), {
						look = look, group = "A", on = on, back = 1, aside = 0, foot = 0, thick = 0.55, hand = 1, flat = set.LightsHeads == "Horizontal",
						plates = set.LightsBackplates == true, visors = set.LightsVisors == true,
					})
				end)
			end
			known[key] = {
				over = math.max(head("arm"), 4), post = math.max(head("post"), 4), mast = 2, ring = 0, person = math.max(parts(function(folder: any)
					LightParts.walk(folder, CFrame.new(0, 8, 0), { look = look, crosses = 1, number = 1, style = set.LightsWalkStyle, timer = false, back = 0 })
				end), 4),
			}
		end)
	end
	return known[key]
end

-- How many parts traffic lights with settings `set` have where traffic comes in by `ways` ({ how many lanes go on, how many only turn }) and `walks` roads
-- have a crosswalk.
local function lightsOf(set: any, ways: { any }, walks: number): number
	local one = piecesOf(set)
	local every, post = set.LightsEach == "Every Lane", one.post + 2
	local n = 1
	for _, way in ways do
		local main, turn = way[1], way[2]
		local over = if every then main + turn else math.min(main, 2) + (if turn > 0 then 1 else 0)
		local arm = over * (one.over + one.ring + 1) + one.mast + 1
		n += 1 + (if set.LightsNames == true then 1 else 0)
		if set.LightsOn ~= "Posts" then
			n += arm + (if set.LightsNearSide == true then post else 0) + (if set.LightsPoleLight == true then one.post else 0)
		elseif set.LightsFar ~= false then
			n += 2 * post
		else
			-- (one post by the stop line where that's seen from every lane; else an arm, and a light on its pole)
			n += if main + turn > 1 then arm + one.post elseif walks > 0 then post else (arm + one.post + post) / 2
		end
	end
	if set.LightsWalk == true then
		n += 2 * walks * (one.person + (if set.LightsWalkButtons == true then 3 else 0) + (if set.LightsOn == "Posts" and set.LightsFar ~= false then 1 else 2))
	end
	return n + (if set.LightsBox == true then 7 else 0)
end

function CityParts.count(plan: any, base: any): (number, number)
	local function of(one: any): (string) -> any
		return function(key: string): any
			local v = one.set[key]
			if v == nil then
				v = base[key]
			end
			return if v == nil then DEFAULTS[key] else v
		end
	end
	-- (by its key: how many end on it, how many it ends on, how many it crosses; and how many crosswalks lie across it)
	local roads: { [string]: any } = {}
	for _, list in { plan.roads, plan.rings, plan.ramps } do
		for _, one in list do
			local get = of(one)
			local walks = (if get("LeftSidewalk") == true then 1 else 0) + (if get("RightSidewalk") == true then 1 else 0)
			roads[one.key] = { one = one, get = get, walks = walks, on = 0, ends = 0, crosses = 0, legs = 0 }
		end
	end
	local crossings = {}
	for _, j in plan.joints do
		local M, m = roads[j.roads[1]], roads[j.roads[2]]
		if not (M and m) or (j.kind ~= "cross" and j.kind ~= "end" and j.kind ~= "ring") then
			continue
		end
		local walked = M.walks + m.walks > 0
		if j.kind == "cross" then
			M.crosses, m.crosses = M.crosses + 1, m.crosses + 1
		else
			M.on, m.ends = M.on + 1, m.ends + 1
		end
		if walked and M.get("Crosswalks") ~= "Never" and j.kind ~= "ring" then
			M.legs += 2
		end
		if walked and m.get("Crosswalks") ~= "Never" then
			m.legs += if j.kind == "cross" then 2 else 1
		end
		if j.kind ~= "ring" then
			table.insert(crossings, { j = j, M = M, m = m, walked = walked })
		end
	end

	local parts = 0
	for _, r in roads do
		local one, get = r.one, r.get
		if one.center then
			-- (a roundabout: its ring and island)
			parts += 60 + 14 * r.on
			continue
		end
		local long, bend, high = 0, 0, 0
		for i = 2, #one.points do
			local p, q, next = one.points[i - 1], one.points[i], one.points[i + 1]
			local step = flat(p, q)
			long += step
			high += if math.max(p[2], q[2]) > 4 then step else 0
			if next and step > 1e-3 and flat(q, next) > 1e-3 then
				local after = flat(q, next)
				local cos = ((q[1] - p[1]) * (next[1] - q[1]) + (q[3] - p[3]) * (next[3] - q[3])) / (step * after)
				bend += math.sqrt(math.acos(math.clamp(cos, -1, 1)) * (step + after) / 2)
			end
		end
		local ramp, circles, marked = get("TwoWay") == false and one.set.AutoIntersections == false, 0, 0
		for _, list in plan.ramps do
			ramp = ramp or list == one
		end
		for _, x in one.street or {} do
			if x.kind == "Cul-De-Sac" then
				circles += 1
			elseif x.kind == "Crosswalk" then
				marked += 1
			else
				parts += 3
			end
		end
		local wide, walks = tonumber(get("Width")) or 40, r.walks
		local meets = r.on + r.ends + r.crosses
		-- (its pavement, and the corners; what circles it ends in are cut into; the sidewalks; crosswalks and stop lines)
		parts += 12 + 2.3 * bend + 10 * r.ends + 7 * r.crosses + 118 * circles + (if ramp then 69 else 0)
		parts += walks * (4.7 + 0.67 * bend + 0.92 * (r.ends + r.on) + 1.3 * r.crosses) + (if walks > 0 then 46 * circles else 0)
		parts += (r.legs + marked) * 1.13 * math.max(math.floor((wide - 2) / 4), 2) + 0.6 * r.ends + 1.5 * r.on + 2.4 * r.crosses
		-- (the lines: along its edges, one for each piece of a bend; dashes, but in the intersections)
		if get("EdgeLines") ~= false then
			parts += 6.6 + 1.3 * bend + 1.8 * meets + 46 * circles + (if ramp then 30 else 0)
		end
		local two, lanes = get("TwoWay") ~= false, tonumber(get("LanesPerDirection")) or 1
		local clear = math.max(long - 55 * (r.on + r.crosses) - 30 * r.ends, 0) / 100
		if two and get("CenterLine") ~= "None" then
			parts += if get("CenterLine") == "Dashed" then 5 * clear else 2 + 0.6 * bend + meets
		end
		if lanes > 1 and get("LaneLines") ~= "None" then
			parts += 5 * clear * (lanes - 1) * (if two then 2 else 1)
		end
		for _, side in { "Left", "Right" } do
			parts += if get(side .. "BikeLane") == true then 9 * clear + 4 * meets else 0
			parts += if get(side .. "Parking") == true then 5 * clear + 2 else 0
		end
		parts += (if get("SidewalkStyle") == "Detailed" then walks * long / 100 * 17 else 0)
			+ 4 * #(one.driveways or {}) + (if get("AutoBridges") == true then 24 + 0.12 * high else 0)
	end

	-- what stands along them
	local function some(list: { any }, each: (any) -> number)
		for _, x in list do
			parts += each(x)
		end
	end
	some(plan.signs, function(x: any): number
		return if x.kind == "Stop Sign" then 16 else 8
	end)
	some(plan.stops, function(x: any): number
		local get = of(x)
		return 7 + (if get("BusStopBench") == true then 6 else 0) + (if get("BusStopShelter") == true then 15 else 0)
	end)
	parts += 7 * (if plan.furnished then plan.furnished.beside + plan.furnished.loose else 0)

	-- its traffic lights
	local lights = 0
	for _, l in plan.lights do
		local set = table.clone(base)
		for k, v in l.set do
			set[k] = v
		end
		set = RoadData.wholeSettings(TrafficLights.settings(set))
		local arms: { any }, best, least = {}, nil :: any, BY
		for _, x in crossings do
			local far = flat(x.j.at, l.at)
			if far < least then
				best, least = x, far
			end
		end
		local seen: { [any]: boolean } = {}
		local function arm(r: any, starts: boolean?, turned: number)
			-- (starts: it begins there, false: it ends there, nil: it runs on through)
			local lanes = tonumber(r.get("LanesPerDirection")) or 1
			local two = r.get("TwoWay") ~= false
			for k = 1, if starts == nil then 2 else 1 do
				local comes = two or (if starts == nil then k == 1 else not starts)
				table.insert(arms, { lanes = if comes then lanes else 0, turns = if comes then turned else 0 })
			end
		end
		local walked = false
		for _, x in crossings do
			if not best or x.M ~= best.M or flat(x.j.at, best.j.at) > BY then
				continue
			end
			walked = walked or (x.walked and x.M.get("Crosswalks") ~= "Never")
			for _, r in { x.M, x.m } do
				if seen[r] then
					continue
				end
				seen[r] = true
				local turned = 0
				for _, t in r.one.turns or {} do
					turned = if flat(t.at, l.at) < BY then math.max(turned, math.min((tonumber(t.left) or 0) + (tonumber(t.right) or 0), 1)) else turned
				end
				local points = r.one.points
				arm(r, if r == x.M or x.j.kind == "cross" then nil else flat(points[1], x.j.at) < flat(points[#points], x.j.at), turned)
			end
		end
		local ways = {}
		for _, a in arms do
			if a.lanes > 0 then
				table.insert(ways, { a.lanes, a.turns })
			end
		end
		lights += lightsOf(set, ways, if walked then #arms else 0)
	end
	return math.round(parts + lights), math.round(lights)
end

return CityParts
