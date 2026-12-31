--[[
	DriverSignals: A part of the script that drives AI cars (see TrafficScript), a ModuleScript in that named Signals: SOURCE is what it says.
	Traffic lights that aren't Road Builder's are tied to their lanes in Studio (see LightLinks, which says what's kept with each); what they
	show in a game is found out here, by their lamps.
]]

return {
	NAME = "Signals",
	SOURCE = [==[
-- Traffic lights that aren't Road Builder's, turning at a red light, and green for a siren.
-- A part of the script it's in, which starts it: T is what they all share.
return function(T)
	local CollectionService = game:GetService("CollectionService")
	local HttpService = game:GetService("HttpService")
	local set, say, cars, on = T.set, T.say, T.cars, T.on
	local TAG = "RoadBuilderTrafficLink"
	-- How often it looks at the lights, and for lights put in, moved or taken away (seconds)
	local LOOK, SEARCH = 0.2, 5
	-- How long a lamp may be dark in between (seconds) and still be on; how often it has to come on again like that to be flashing
	local DARK, FLASHES = 1.6, 2
	-- A green that flashes once it has been steady for so long is about to end; one that goes on like that for longer just flashes (seconds)
	local STEADY, ENDING = 3, 12
	-- How far from where a lane ended when a light was tied to it its end may be now; how far ahead of there a light may be, how far off straight
	-- ahead, and how far turned away (studs, degrees)
	local NEAR, REACH, ASIDE, TURNED = 12, 250, math.cos(math.rad(35)), math.cos(math.rad(60))
	-- How long a light stays green for a siren after it last asked (seconds)
	local SIREN = 3
	-- How long a car waits at a red light that doesn't change before cars drive by it as if it were out of order; what changes in the first moments of a
	-- game doesn't count: that's how it's set up (seconds)
	T.OUT_OF_ORDER = 240
	local SETUP = 8
	-- (the side cars turn to without crossing anybody: that's where they may on red)
	local near = if T.top:GetAttribute("DriveOn") == "Left" then "Left" else "Right"

	local function flat(v)
		return Vector3.new(v.X, 0, v.Z)
	end
	-- Where lanes end before intersections: { node, at, look (level), junction, only ("Left", "Right": all one can do there is turn that way), road (its id) }.
	local stops, stopOf = {}, {}
	for _, node in T.nodes do
		local look, turns = flat(node.look), {}
		if node.kind == "Stop" and not node.inst:GetAttribute("Crossing") and look.Magnitude > 0.01 then
			for _, way in T.byStart[node] or {} do
				turns[way.turn or "On"] = true
			end
			turns.UTurn = nil
			local only = next(turns)
			only = if (only == "Left" or only == "Right") and next(turns, only) == nil then only else nil
			stopOf[node] = {
				node = node, at = node.at, look = look.Unit, junction = node.junction or node, only = only, road = node.home:GetAttribute("RoadId"),
			}
			table.insert(stops, stopOf[node])
		end
	end

	-------------------- What a light shows --------------------

	-- What there is to see of a lamp, each from 0 (dark) to 1 (lit), -1 where there's no such thing: whether it's Neon, a Light in it on, a gui in it
	-- (or it itself) shown, a picture on it to be seen, how bright its color is, and how little one sees through it. CLEAR: how much each has
	-- to change to mean something.
	local NEON, LIGHT, GUI, PICTURE, BRIGHT, SOLID = 1, 2, 3, 4, 5, 6
	local CLEAR = { 0.5, 0.5, 0.4, 0.4, 0.2, 0.2 }

	local function brightness(color, c)
		local own = if color == "Red" then c.R - (c.G + c.B) / 2 elseif color == "Green" then c.G - (c.R + c.B) / 2 else (c.R + c.G) / 2 - c.B
		return (math.max(c.R, c.G, c.B) + math.max(own, 0)) / 2
	end
	-- (of a frame, an image or words: its color, and how much of it one sees)
	local function drawn(d)
		if (d:IsA("ImageLabel") or d:IsA("ImageButton")) and d.Image ~= "" then
			return d.ImageColor3, 1 - d.ImageTransparency
		elseif (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" then
			return d.TextColor3, 1 - d.TextTransparency
		end
		return d.BackgroundColor3, 1 - d.BackgroundTransparency
	end
	local function lookAt(lamp)
		local d, looks = lamp.inst, lamp.looks
		for i = 1, 6 do
			looks[i] = -1
		end
		if d:IsA("BasePart") then
			looks[NEON] = if d.Material == Enum.Material.Neon then 1 else 0
			looks[BRIGHT], looks[SOLID] = brightness(lamp.color, d.Color), 1 - d.Transparency
		elseif d:IsA("GuiObject") then
			local color, solid = drawn(d)
			looks[GUI], looks[BRIGHT], looks[SOLID] = if d.Visible then 1 else 0, brightness(lamp.color, color), solid
			for _, over in lamp.over do
				if not (if over:IsA("GuiObject") then over.Visible else over.Enabled) then
					looks[GUI] = 0
				end
			end
		elseif d:IsA("Decal") then
			looks[BRIGHT], looks[SOLID] = brightness(lamp.color, d.Color3), 1 - d.Transparency
		end
		for _, light in lamp.lights do
			looks[LIGHT] = math.max(looks[LIGHT], if light.Enabled and light.Brightness > 0 then 1 else 0)
		end
		for _, gui in lamp.guis do
			local most = if gui.Enabled then -1 else 0
			for _, c in if gui.Enabled then gui:GetChildren() else {} do
				if c:IsA("GuiObject") then
					most = math.max(most, if c.Visible then select(2, drawn(c)) else 0)
				end
			end
			looks[GUI] = math.max(looks[GUI], if most < 0 then 1 else most)
		end
		for _, picture in lamp.pictures do
			looks[PICTURE] = math.max(looks[PICTURE], 1 - picture.Transparency)
		end
		if not d:IsDescendantOf(workspace) then -- (taken out of the place: that's dark, too)
			for i = 1, 6 do
				looks[i] = math.min(looks[i], 0)
			end
		end
	end

	-- What a lamp shows that changes its color ("Any"), by that: "Red", "Yellow", "Green"; nil: it's dark, or has another color. (Its color may be its own, that of
	-- a light in it, or of what's drawn in a gui in it: whichever has changed most often. turns: how often each of those did.)
	local function hueOf(d)
		local color, seen = nil, true
		if d:IsA("BasePart") then
			color, seen = d.Color, d.Transparency < 0.7
		elseif d:IsA("Light") then
			color, seen = d.Color, d.Enabled and d.Brightness > 0
		else
			local solid
			color, solid = drawn(d)
			local over = d
			while over and (over:IsA("GuiObject") or over:IsA("LayerCollector")) do
				seen = seen and (if over:IsA("GuiObject") then over.Visible else over.Enabled)
				over = over.Parent
			end
			seen = seen and solid > 0.3
		end
		local h, s, v = color:ToHSV()
		h *= 360
		if not seen or s < 0.25 or v < 0.2 or not d:IsDescendantOf(workspace) then
			return nil
		end
		return if h < 22.5 or h >= 340 then "Red" elseif h < 72.5 then "Yellow" elseif h >= 80 and h < 200 then "Green" else nil -- (many a green one is rather blue)
	end
	local function colorNow(lamp)
		local best, most = nil, -1
		for i, d in lamp.colored do
			local hue = hueOf(d)
			if lamp.was[i] ~= hue and lamp.turns[i] then
				lamp.turns[i] += 1
			end
			lamp.was[i], lamp.turns[i] = hue, lamp.turns[i] or 0
			-- (as long as none has changed: the first that has such a color)
			local turns = lamp.turns[i] + (if hue then 0.5 else 0)
			if turns > most then
				best, most = hue, turns
			end
		end
		lamp.moves[1] = math.floor(math.max(most, 0))
		return best
	end

	-- Which of a light's lamps are on: a list of true and false. Each by what has changed about it most often since the game began. One that hasn't
	-- changed yet: as those that have; and as long as none has, by what sets some of them apart from the others.
	local function judge(lamps)
		local known = nil
		for _, lamp in lamps do
			lookAt(lamp)
			for i, v in lamp.looks do
				if v >= 0 then
					local lo, hi = math.min(lamp.lo[i] or v, v), math.max(lamp.hi[i] or v, v)
					local lit = v > (lo + hi) / 2
					lamp.lo[i], lamp.hi[i] = lo, hi
					if hi - lo > CLEAR[i] and lamp.on[i] ~= lit then
						lamp.on[i], lamp.moves[i] = lit, lamp.moves[i] + 1
					end
				end
			end
			lamp.by = nil
			for i, moves in lamp.moves do
				if moves > (if lamp.by then lamp.moves[lamp.by] else 0) then
					lamp.by = i
				end
			end
			known = known or (if lamp.by then lamp else nil)
		end
		local by, middle = nil, 0
		for i = 1, if known then 0 else 6 do
			-- (the most any lamp of each color has of it)
			local most, first, second = {}, -1, -1
			local least = math.huge
			for _, lamp in lamps do
				if lamp.looks[i] >= 0 then
					most[lamp.color] = math.max(most[lamp.color] or -1, lamp.looks[i])
				end
			end
			for _, v in most do
				first, second, least = math.max(first, v), if v > first then first else math.max(second, v), math.min(least, v)
			end
			-- (colors differ anyway: only one that stands out from all the others is lit)
			if second >= 0 and (if i < BRIGHT then first - least > CLEAR[i] else first - second > 0.25) then
				by, middle = i, if i < BRIGHT then (first + least) / 2 else (first + second) / 2
				break
			end
		end
		local lit = {}
		for k, lamp in lamps do
			if lamp.by then
				lit[k] = lamp.on[lamp.by]
			elseif known then
				local lo, hi, n = 0, 0, 0
				for _, other in lamps do
					if other.by and lamp.looks[other.by] >= 0 then
						lo, hi, n = lo + other.lo[other.by], hi + other.hi[other.by], n + 1
					end
				end
				lit[k] = n > 0 and lamp.looks[known.by] > (lo + hi) / (2 * n)
			else
				lit[k] = by ~= nil and lamp.looks[by] > middle
			end
		end
		return lit, known ~= nil
	end

	-- What a value says: "Red", "Yellow", "Green", "None" (off), "Flash"; nil: nothing to do with it.
	local NUMBERS = { "Red", "Yellow", "Green" }
	local function meaning(value)
		if type(value) == "number" then
			return NUMBERS[value]
		end
		local text = string.lower(value)
		local red, green = string.find(text, "red", 1, true), string.find(text, "green", 1, true)
		local yellow = string.find(text, "yellow", 1, true) or string.find(text, "amber", 1, true) or string.find(text, "orange", 1, true)
		if string.find(text, "flash", 1, true) or string.find(text, "blink", 1, true) then
			return if green then "Green" else "Flash"
		elseif text == "off" or text == "none" or text == "dark" then
			return "None"
		elseif green and (red or yellow) then
			return nil
		end
		return if red or text == "stop" then "Red" elseif yellow then "Yellow" elseif green or text == "go" then "Green" else nil
	end

	-- What one of a light's signals shows as time goes by (track: { raw (which lamp is lit now), lit (which was the last), since, dark (since when: that,
	-- and none), times (how often it has come on again), shows }): one that's dark for a moment is still on; one that flashes red or yellow says nothing,
	-- as a dark one; one that flashes green is green. (steady: it was on without a break before; ends: since when it flashes, if so; over: it's a green that's
	-- about to end)
	local function follow(track, raw, sure)
		local now = T.now
		if raw ~= track.raw then
			if raw == "None" then
				track.dark = now
			elseif raw ~= track.lit then
				track.times, track.steady, track.ends = 0, false, nil
			elseif track.raw == "None" then
				track.times = if now - track.dark < DARK then track.times + 1 else 0
				track.ends = if track.times > 0 and track.steady then track.ends or track.dark else nil
			end
			track.raw, track.since = raw, now
			track.lit = if raw ~= "None" then raw else track.lit
		elseif raw ~= "None" and now - track.since > DARK then
			track.times, track.ends = 0, nil
			track.steady = track.steady or now - track.since > STEADY
		end
		local dark = raw == "None" and (sure or track.lit == nil or now - track.dark > DARK)
		track.shows = if dark or (track.times >= FLASHES and track.lit ~= "Green") then nil else track.lit
		track.over = track.shows == "Green" and track.times >= FLASHES and track.ends ~= nil and now - track.ends < ENDING
	end

	-------------------- The lights --------------------

	-- Each { link (what ties it to its lanes: see LightLinks), inst (its model), lamps = { { inst, color, side (of an arrow, where it has other lamps, too),
	-- lights, guis, pictures (in it), over (what it's in, a gui), looks, lo, hi (what it has been at the least and most), on, moves (how often that has
	-- changed), by (which of them says whether it's lit); colored, was, turns (one that changes its color: see colorNow) } }, values (what may say what it
	-- shows: { inst, name, last, moves }), tracks ({ [side or "Main"] = track }), stops (where the lanes end that it holds), system, way (see below), moves
	-- (how often anything of it has changed), changed (whether it ever has, the game under way), waited (since when a car waits at it that never has), broken }.
	local lights, systems = {}, {}
	local held = {} -- (the nodes that show what a light does)

	-- Where a light is, upright: the way it's turned, as far as that can be told.
	local function frameOf(light)
		local inst = light.inst
		local at = if inst:IsA("PVInstance") then inst:GetPivot() else nil
		for _, lamp in if at then {} else light.lamps do
			local part = if lamp.inst:IsA("BasePart") then lamp.inst else lamp.inst:FindFirstAncestorWhichIsA("BasePart")
			at = at or (if part then part.CFrame else nil)
		end
		at = at or CFrame.identity
		local look = flat(if math.abs(at.LookVector.Y) > 0.7 then at.UpVector else at.LookVector)
		return CFrame.lookAt(at.Position, at.Position + look)
	end

	-- The lanes a light at `at` is for by where it is, its front level and toward `front`: of those it's ahead of and turned to (or right beside, where they
	-- stop), all of the way in it faces best at the nearest intersection; side: only those that do nothing but turn that way. (LightLinks has the
	-- same rule: it's what a light is connected by.)
	local function faced(at, front, side)
		local seen, first, least = {}, nil, math.huge
		for _, stop in stops do
			local off, high = flat(at - stop.at), at.Y - stop.at.Y
			local far, ahead = off.Magnitude, off:Dot(stop.look)
			local fits = (ahead >= far * ASIDE and far <= REACH) or (ahead > -8 and ahead < 60 and far * far - ahead * ahead < 40 * 40)
			if fits and high > -6 and high < 60 and front:Dot(stop.look) <= -TURNED and (side == nil or stop.only == side) then
				seen[stop] = ahead / math.max(far, 1) - 4 * front:Dot(stop.look)
				if far < least then
					first, least = stop, far
				end
			end
		end
		local best = nil
		for stop, fit in seen do
			if stop.junction == first.junction and (best == nil or fit > seen[best] + 1e-6 or (fit > seen[best] - 1e-6 and stop.at.X < best.at.X)) then
				best = stop
			end
		end
		local list = {}
		for _, stop in if best then stops else {} do
			if stop.junction == best.junction and stop.look:Dot(best.look) > 0.9 and (seen[stop] or (stop.road ~= nil and stop.road == best.road))
				and (side == nil or stop.only == side) then
				table.insert(list, stop)
			end
		end
		return list
	end

	-- The lanes a light holds: those it was tied to, as they lie now; none of them left, those it's for by where it is. And but where they were picked by
	-- hand, those beside them that it faces too, as when the road has more lanes now.
	local function lanesOf(light, frame)
		local link, found = light.link, {}
		local ok, list = pcall(HttpService.JSONDecode, HttpService, link:GetAttribute("Lanes"))
		list = if ok and type(list) == "table" then list else {}
		for _, lane in list do
			local at = frame * Vector3.new(lane.x, lane.y, lane.z)
			local look = frame:VectorToWorldSpace(Vector3.new(lane.lookX, 0, lane.lookZ))
			local best, least = nil, NEAR
			for _, stop in stops do
				local off = stop.at - at
				if flat(off).Magnitude < least and math.abs(off.Y) < NEAR and stop.look:Dot(look) > 0.7 and not table.find(found, stop) then
					best, least = stop, flat(off).Magnitude
				end
			end
			table.insert(found, best)
		end
		if link:GetAttribute("Hand") == true and (#found > 0 or #list == 0) then
			return found
		end
		local middle, n = Vector3.zero, 0
		for _, lamp in light.lamps do
			local part = if lamp.inst:IsA("BasePart") then lamp.inst else lamp.inst:FindFirstAncestorWhichIsA("BasePart")
			if part then
				middle, n = middle + part.Position, n + 1
			end
		end
		local front = link:GetAttribute("Front")
		if n == 0 or typeof(front) ~= "Vector3" then
			return found
		end
		local side = link:GetAttribute("Arrow")
		for _, stop in faced(middle / n, frame:VectorToWorldSpace(front), side) do
			if not table.find(found, stop) and (#found == 0 or found[1].junction == stop.junction) then
				table.insert(found, stop)
			end
		end
		return found
	end

	-- (what may say in words or numbers what a light shows, by its name)
	local SAYS = { state = true, status = true, signal = true, color = true, current = true }
	local function valuesOf(light)
		local list = {}
		local function add(inst, name)
			for _, value in light.values or {} do
				if value.inst == inst and value.name == name then
					table.insert(list, value)
					return
				end
			end
			table.insert(list, { inst = inst, name = name, moves = -1 })
		end
		local function look(inst)
			for name, value in inst:GetAttributes() do
				if SAYS[string.lower(name)] and (type(value) == "string" or type(value) == "number") then
					add(inst, name)
				end
			end
		end
		local function value(d)
			if SAYS[string.lower(d.Name)] and (d:IsA("StringValue") or d:IsA("IntValue") or d:IsA("NumberValue")) then
				add(d, nil)
			end
		end
		if light.link:GetAttribute("Head") then
			return list -- (one of several in its model: whose would it be?)
		end
		look(light.inst)
		for _, d in light.inst:GetDescendants() do
			value(d)
		end
		local over = light.inst
		for _ = 1, light.link:GetAttribute("Up") or 0 do
			over = over.Parent
			if not over or over == workspace then
				break
			end
			look(over)
			for _, d in over:GetChildren() do
				value(d)
			end
		end
		return list
	end

	local function newLamp(inst, color, side)
		local lamp = {
			inst = inst, color = color, side = side, lights = {}, guis = {}, pictures = {}, over = {}, looks = {}, lo = {}, hi = {}, on = {},
			moves = { 0, 0, 0, 0, 0, 0 },
		}
		local all = inst:GetDescendants()
		table.insert(all, inst)
		for _, d in all do
			if d:IsA("Light") then
				table.insert(lamp.lights, d)
			elseif d:IsA("LayerCollector") then
				table.insert(lamp.guis, d)
			elseif d:IsA("Decal") and d ~= inst then
				table.insert(lamp.pictures, d)
			end
		end
		local over = if inst:IsA("GuiObject") then inst.Parent else nil
		while over and (over:IsA("GuiObject") or over:IsA("LayerCollector")) do
			table.insert(lamp.over, over)
			over = over.Parent
		end
		if color == "Any" then
			lamp.colored, lamp.was, lamp.turns = { inst }, {}, {}
			for _, d in inst:GetDescendants() do
				if #lamp.colored < 8 and (d:IsA("Light") or d:IsA("GuiObject")) then
					table.insert(lamp.colored, d)
				end
			end
		end
		return lamp
	end

	-- A light's lamps, as they were found in Studio. One that isn't in the place any more: what's there by its name now, where it was (a script has put it in
	-- anew), or if that's one thing alone; or else itself, dark.
	local function lampsOf(light)
		local list, known = {}, {}
		for _, link in light.inst:GetChildren() do
			for _, d in if link:IsA("Configuration") then link:GetChildren() else {} do
				if d:IsA("ObjectValue") and d.Name == "LinkedLamp" then
					known[d.Value or d] = true
					if link == light.link then
						table.insert(list, {
							inst = d.Value, color = d:GetAttribute("Color"), side = d:GetAttribute("Side"), named = d:GetAttribute("Named"),
							place = d:GetAttribute("Place"),
						})
					end
				end
			end
		end
		local frame = nil
		for i = #list, 1, -1 do
			local lamp = list[i]
			if not (lamp.inst and lamp.inst:IsDescendantOf(workspace)) then
				local new, least, only, count = nil, 1.5, nil, 0
				frame = frame or frameOf(light)
				for _, d in light.inst:GetDescendants() do
					if d.Name == lamp.named and not known[d] and (d:IsA("BasePart") or d:IsA("GuiObject") or d:IsA("LayerCollector") or d:IsA("Decal")
						or d:IsA("Light")) then
						local off = if lamp.place and d:IsA("BasePart") then (frame * lamp.place - d.Position).Magnitude else 0
						only, count = d, count + 1
						if lamp.place and off < least then
							new, least = d, off
						end
					end
				end
				lamp.inst = new or (if count == 1 then only else lamp.inst)
			end
			if not lamp.inst then
				table.remove(list, i)
			end
		end
		return list
	end

	local function moved(a, b)
		return a == nil or (a.Position - b.Position).Magnitude > 0.5 or a.LookVector:Dot(b.LookVector) < 0.999
	end
	-- Looks for lights: new ones, those gone, and those that are elsewhere now.
	local nextSearch = 0
	local systemOf
	local function search()
		nextSearch = T.now + SEARCH
		local there = {}
		for _, link in CollectionService:GetTagged(TAG) do
			if link:IsDescendantOf(workspace) and link.Parent ~= workspace then
				there[link] = true
				local light = lights[link] or { link = link, inst = link.Parent, lamps = {}, tracks = {}, redFrom = 0 }
				lights[link], light.inst = light, link.Parent
				local lamps, same = lampsOf(light), true
				for i = 1, math.max(#lamps, #light.lamps) do
					same = same and lamps[i] ~= nil and light.lamps[i] ~= nil and lamps[i].inst == light.lamps[i].inst
				end
				if not same then
					light.lamps, light.tracks = {}, {}
					for i, lamp in lamps do
						light.lamps[i] = newLamp(lamp.inst, lamp.color, lamp.side)
						light.tracks[lamp.side or "Main"] = light.tracks[lamp.side or "Main"] or { raw = "None", since = T.now, dark = T.now, times = 0 }
					end
				end
				light.values = valuesOf(light) -- (a script may have put one in since)
				local frame, text = frameOf(light), tostring(link:GetAttribute("Lanes")) .. tostring(link:GetAttribute("Hand"))
				if moved(light.frame, frame) or light.text ~= text then
					light.frame, light.text = frame, text
					light.stops = lanesOf(light, frame)
				end
				light.system, light.way = systemOf(light)
			end
		end
		for link in lights do
			if not there[link] then
				lights[link] = nil
			end
		end
	end

	-- What a light shows at a stop line, of those it holds: "Red", "Yellow", "Green" or nil; and whether that's a green about to end (see follow).
	local function showsAt(light, stop)
		local side = if stop.only then light.tracks[stop.only] else nil
		local main = light.tracks.Main
		-- (an arrow lit beside a red light: those may go)
		if side and (side.shows == "Green" or side.red or not main) then
			return side.shows, side.over
		end
		return if main then main.shows else nil, main ~= nil and main.over
	end

	-- One look at them all: what each shows, and with that what each lane's end does (the strictest, where several lights hold it). A green that's about to end
	-- counts as yellow does: who can still stop does.
	local function look()
		local shows = {}
		for _, light in lights do
			local single = light.lamps[1] and light.lamps[1].color == "Any"
			local ok, lit, known = pcall(if single then colorNow else judge, if single then light.lamps[1] else light.lamps)
			if not ok then
				say(string.format("it can't be told what a traffic light shows (%s): %s", light.inst:GetFullName(), tostring(lit)))
				lit, known = {}, false
			end
			local raw, most, moves = {}, 0, 0
			for k, lamp in light.lamps do
				local side = lamp.side or "Main"
				if lamp.side and lamp.color == "Red" then
					light.tracks[side].red = true
				end
				raw[side] = raw[side] or {}
				if single then
					raw[side][if ok and lit then lit else "None"] = true
				else
					raw[side][lamp.color] = raw[side][lamp.color] or lit[k]
				end
				most = math.max(most, if lamp.by or single then lamp.moves[lamp.by or 1] else 0)
				for _, n in lamp.moves do
					moves += n
				end
			end
			for side, track in light.tracks do
				local r = raw[side] or {}
				local now, sure = if r.Red then "Red" elseif r.Yellow then "Yellow" elseif r.Green then "Green" else "None", false
				for _, value in if side == "Main" then light.values else {} do
					local v = if value.name then value.inst:GetAttribute(value.name) else value.inst.Value
					if v ~= value.last then
						value.last, value.moves = v, value.moves + 1
					end
					moves += value.moves
					local says = if v ~= nil then meaning(v) else nil
					-- (one that never changes, though the lamps do, says something else; a number only where the lamps say nothing)
					if says and (value.moves > 0 or most < 2) and (type(v) == "string" or (now == "None" and not known)) then
						now, sure = if says == "Flash" then "None" else says, says == "Flash"
						break
					end
				end
				follow(track, now, sure)
			end
			-- (whether anybody works it, now that the game's under way)
			if light.moves and moves > light.moves and T.now > SETUP then
				light.changed, light.broken, light.waited = true, false, nil
			end
			light.moves = moves
			local main = light.tracks.Main
			local text = if light.broken then "Out Of Order" elseif main and main.shows then main.shows else "None"
			if light.said ~= text then
				light.said, light.redFrom = text, T.now
				light.link:SetAttribute("Shows", text)
			end
			for _, stop in if light.broken then {} else light.stops do
				local s, over = showsAt(light, stop)
				if s then
					shows[stop.node] = shows[stop.node] or s ~= "Green" or over == true
				end
			end
		end
		for node in held do
			if shows[node] == nil then
				node.shows, held[node] = nil, nil
			end
		end
		for node, red in shows do
			node.shows, held[node] = red, true
		end
	end

	-------------------- SR Studios' traffic lights --------------------

	-- A set of those: a model with their handler and DetectionParts in it, and in it a model for each way in, 1 and 3, 2 and 4: { queue (the folder where who
	-- waits is put), ask (what's told to change), boxes, asked (when, the last time), siren (one comes: { way }) }. It only changes for those who wait, so
	-- AI cars are put in there as players are.
	-- (the part of a way's cars among those; Road Builder makes one for its bikes, too, of the same name)
	local function boxOf(boxes, name)
		for _, box in boxes:GetChildren() do
			local at = if box.Name == name then box:FindFirstChildWhichIsA("Attachment") else nil
			if box.Name == name and not (at and at:GetAttribute("Bike")) then
				return box
			end
		end
		return nil
	end
	function systemOf(light)
		local below, model = light.inst, light.inst.Parent
		while model and model ~= workspace do
			local handler = model:FindFirstChild("RedLightCameraSystemHandler")
			local boxes = if handler then model:FindFirstChild("DetectionParts") else nil
			if boxes and tonumber(below.Name) and boxOf(boxes, below.Name) then
				local queue, ask = handler:FindFirstChild("QueuedPlayers"), handler:FindFirstChild("LTransfer")
				if queue and ask and ask:IsA("BindableEvent") then
					systems[model] = systems[model] or { asked = -math.huge, siren = nil }
					local system = systems[model]
					system.queue, system.ask, system.boxes = queue, ask, boxes
					return system, tonumber(below.Name)
				end
			end
			below, model = model, model.Parent
		end
		return nil, nil
	end

	-- Who stands at a red light, and who comes to a green one; the sets of those lights are told.
	local function queue()
		local stands, comes = {}, {}
		for _, car in cars do
			local node = car.line and car.line.node
			if node and car.open - car.odo < 100 then
				if car.speed < 2 and car.open - car.odo < 40 then
					stands[node] = true
				else
					comes[node] = true
				end
			end
		end
		local wanted, busy = {}, {}
		for _, light in lights do
			local waits = false
			for _, stop in if light.broken then {} else light.stops do
				local s = showsAt(light, stop)
				if light.system then
					wanted[light.system] = wanted[light.system] or {}
					if s == "Red" and stands[stop.node] and T.now - light.redFrom > 2 then
						wanted[light.system][light.way] = true
					elseif s == "Green" and (comes[stop.node] or stands[stop.node]) then
						busy[light.system] = true
					end
				end
				waits = waits or (s == "Red" and stands[stop.node] == true)
			end
			-- (one that nobody works, or that waits for players alone, doesn't hold them for good)
			light.waited = if waits and not light.system then light.waited or T.now else nil
			if light.waited and T.now - light.waited > T.OUT_OF_ORDER then
				light.broken, light.waited = true, nil
				say(string.format(if light.changed then "the traffic light \"%s\" stays red while AI cars wait at it (maybe it changes for players alone), so they drive "
					.. "by it as if it were out of order until it changes; you can disconnect it in Road Builder (Lights > Other Traffic Lights)"
					else "the traffic light \"%s\" has been red since the game began, so cars drive by it now as if it were out of order: let a script on the server "
					.. "change its lamps (not only one on players' screens), or disconnect it in Road Builder (Lights > Other Traffic Lights)", light.inst:GetFullName()))
			end
		end
		for model, system in systems do
			local wants, siren = wanted[system] or {}, system.siren
			if not system.queue:IsDescendantOf(workspace) then
				systems[model] = nil
				continue
			end
			for n = 1, 9 do
				-- (while a siren comes, nobody waits on the roads across)
				local waits = wants[n] and not (siren and (siren.way - n) % 2 ~= 0)
				local entry = system.queue:FindFirstChild("AITraffic" .. n)
				if waits and not entry then
					entry = Instance.new("ObjectValue")
					entry.Name, entry.Value = "AITraffic" .. n, boxOf(system.boxes, tostring(n))
					entry.Parent = system.queue
				elseif entry and not waits then
					entry:Destroy()
				end
				-- (at once, if nobody comes to where it's green; or else as soon as its own time is over)
				if waits and not siren and not busy[system] and T.now - system.asked > 1 then
					system.asked = T.now
					system.ask:Fire("C", "VE", n)
				end
			end
		end
	end

	-------------------- Road Builder's own lights: which group a lane goes by --------------------

	-- The lane of theirs that ends at a stop line: { group, model, at (its attachment) }; nil: it's none of theirs that says whether cars stop there (LightScript
	-- keeps who does). (An attachment with Bike is where bikes wait.)
	local ownOf = {}
	local function endsAt(at, node)
		local off = at.WorldPosition - node.at
		local far = flat(off).Magnitude
		return if far < 6 and math.abs(off.Y) < 6 and at.WorldCFrame.LookVector:Dot(node.look) > 0.7 then far else nil
	end
	local function ownLane(node)
		local all = if node.inst:GetAttribute("Stop") ~= nil then shared.RoadBuilderLights else nil
		local by = if all and all.by then all.by[node.inst] else nil
		local model = if by and by:IsDescendantOf(workspace) then by.Parent else nil
		local known = ownOf[node]
		if not model then
			return nil
		elseif known and known.model == model and endsAt(known.at, node) then
			return known
		end
		local boxes = model:FindFirstChild("DetectionParts")
		local best, least = nil, math.huge
		for _, d in if boxes then boxes:GetDescendants() else {} do
			local far = if d:IsA("Attachment") and d:GetAttribute("Group") ~= nil and not d:GetAttribute("Bike") then endsAt(d, node) else nil
			if far and far < least then
				best, least = { group = tostring(d:GetAttribute("Group")), model = model, at = d }, far
			end
		end
		ownOf[node] = best
		return best
	end

	-------------------- Turning at a red light --------------------

	-- Says of the gate of each way through an intersection whether cars may turn there at red: to the near side, but not where a lane has an arrow of its own
	-- for that, nor where it's told not to.
	local function markTurns()
		for _, way in T.ways do
			for _, gate in if way.turn == near then way.gates else {} do
				local node = gate.node
				local may = node ~= nil and set.TurnOnRed == true and not node.inst:GetAttribute("NoTurnOnRed")
				for _, light in if may then lights else {} do
					if table.find(light.stops, stopOf[node]) and (light.link:GetAttribute("Arrow") or (stopOf[node].only and light.tracks[near])) then
						may = false
					end
				end
				local lane = if may then ownLane(node) else nil
				if lane and string.find(lane.group, "[LR]$") then
					may = false
				end
				gate.turnsOnRed = if may then true else nil
			end
		end
	end

	-------------------- Green for a siren --------------------

	-- Those who have asked for it: { car, at (when, the last time), end (gives the light free again) }, by the set of lights.
	local sirens = {}
	local work
	-- A siren (in `car`) comes to a stop line: its light is turned green as soon as that can be, and stays so while this is called again and again. Two of
	-- them at one intersection: the first.
	function T.greenFor(node, car)
		local stop = stopOf[node]
		if not stop then
			return
		end
		local at, begin, done = nil, nil, nil
		for _, light in lights do
			if light.system and not at and table.find(light.stops, stop) then
				local system, way = light.system, light.way
				at = system
				function begin()
					system.siren = { way = way }
					-- (only while it's red there: told so once more, they'd change back)
					if showsAt(light, stop) ~= "Green" and T.now - system.asked > 1 then
						system.asked = T.now
						system.ask:Fire("C", "EMV", way)
					end
				end
				function done()
					system.siren = nil
				end
			end
		end
		local lane = if at then nil else ownLane(node)
		if lane and lane.model:GetAttribute("Working") ~= false then
			local model = lane.model
			local before = sirens[model]
			at = model
			function begin()
				local hold = model:GetAttribute("Hold")
				if hold ~= nil and not (before and before.phase == hold) then
					return -- (a script of the game's holds it)
				end
				local ok, plan = pcall(HttpService.JSONDecode, HttpService, model:GetAttribute("Plan"))
				local best = nil
				for i, phase in if ok and type(plan) == "table" then plan else {} do
					for _, group in if type(phase) == "table" and type(phase.go) == "table" then phase.go else {} do
						if tostring(group) == lane.group and (best == nil or model:GetAttribute("Phase") == i) then
							best = i
						end
					end
				end
				if best then
					sirens[model].phase = best
					model:SetAttribute("Hold", best)
				end
			end
			function done()
				if sirens[model].phase and model:GetAttribute("Hold") == sirens[model].phase then
					model:SetAttribute("Hold", nil)
				end
			end
		end
		if at and (not sirens[at] or sirens[at].car == car or sirens[at].car.gone or T.now - sirens[at].at > SIREN) then
			local before = sirens[at]
			sirens[at] = { car = car, at = T.now, done = done, phase = if before then before.phase else nil }
			begin()
			work()
		end
	end

	-------------------- At work --------------------

	local working, nextLook = false, 0
	local function tick()
		if T.now >= nextSearch then
			search()
			markTurns()
		end
		if T.now >= nextLook then
			nextLook = T.now + LOOK
			if next(lights) then
				look()
				queue()
			elseif next(held) then
				look()
			end
			for at, siren in sirens do
				if T.now - siren.at > SIREN then
					siren.done()
					sirens[at] = nil
				end
			end
		end
	end
	function work()
		if not working then
			working = true
			table.insert(on.tick, tick)
		end
	end
	table.insert(on.meets, function()
		if set.TurnOnRed then
			markTurns()
		end
	end)
	table.insert(on.changed, function(name)
		if name == "TurnOnRed" then
			markTurns()
			work()
		end
	end)
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function()
		nextSearch = 0
		work()
	end)
	if set.TurnOnRed or #CollectionService:GetTagged(TAG) > 0 then
		work()
		-- (before the first cars come)
		search()
		look()
	end
	-- (what it told the lights is taken back when the script goes)
	script.Destroying:Connect(function()
		for _, siren in sirens do
			siren.done()
		end
		for _, system in systems do
			for n = 1, 9 do
				local entry = system.queue:FindFirstChild("AITraffic" .. n)
				if entry then
					entry:Destroy()
				end
			end
		end
	end)
end
]==],
}
