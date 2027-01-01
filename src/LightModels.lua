--[[
	LightModels: The pieces of SR Studios' own traffic light system, as they are in it: every mesh, union, texture, gui and light (Light Models on the
	Traffic Lights tab; see LightParts). They're in LightModelData, a model file written as text (tools\light_models.luau cuts them out and writes
	that), and Studio makes them of it once a session, the first time lights are built or previewed (ready). They stay outside the place: what's
	built is copies (see OwnModels.stand). Where Studio can't make them, there are none (get: nil), nor is one there whose meshes or pictures Roblox
	doesn't let whoever is signed in use (they belong to two accounts); why says so.

	Each is upright, its front to -z, and stands by its pivot:
	  Light, Arrow (points left), Bike   the middle of the backplate (Cube), which the lamps (red, yellow, green; lgreen on an arrow) are in front of
	  Walk                               the middle between its two faces (Walk, DWalk); WalkPole: on the ground, in the middle of the post
	  Warning                            on the ground, in the middle of its post; it flashes by its part Flasher
	  Box                                on the ground, in the middle; its door in front
	  Street                             the middle of the sign, read from both sides
	  PoleBase                           on the ground, in the middle of the post; PolePost: from there up; PoleCap: at the post's top
	  PoleBend                           the post's middle where the arm starts: its flange, and how the arm rises to the level part of it; that
	                                     way is -z; PoleArm: that level part, from where it starts; PoleEnd: where it ends; PoleRing: round it,
	                                     where a light hangs
]]

local LightModelData = require(script.Parent.LightModelData)
local OwnModels = require(script.Parent.OwnModels)

local LightModels: any = {}

-- how long Roblox's answers to whether the pieces may be used are waited for, in seconds (none in time: as if they may, till it comes)
local WAIT = 6
-- (the pictures that say something, by their numbers: an arrow, a bicycle, a hand, somebody walking, the two warning signs. Without any of the others a
-- piece looks a little plainer, no more)
local SAYS = {
	["91030110572658"] = true, ["138345288275890"] = true, ["300497716"] = true, ["300499710"] = true, ["47384029"] = true, ["109139948225931"] = true,
}
-- (these are made of the same meshes, and stand side by side: none of them without the others)
local HEADS = { Light = true, Arrow = true, Bike = true }
-- (what they're called in a sentence, in order)
local WORDS = {
	{ "Light", "lights" }, { "Arrow", "arrow lights" }, { "Bike", "bike signals" }, { "Walk", "pedestrian signals" }, { "Warning", "warning signs" },
	{ "Box", "control box" }, { "Street", "street name signs" }, { "PoleBase", "poles" }, { "PoleBend", "poles" },
}

-- what there is, by name, each laid out (see OwnModels.layout); whether they're made (nil: not asked for yet), and what went wrong with that
local pieces: { [string]: any } = {}
local made: boolean? = nil
local wrong: string? = nil
-- what Roblox last said of each (true: it may be used, false: it may not, nil: nothing yet), which it's being asked about (a mark of that asking's
-- own), and whether it was given time to answer; whether somebody is being waited for (see ready)
local may: { [string]: boolean } = {}
local asking: { [string]: any } = {}
local asked, busy = false, false

-- The bytes that the text of `data` (LightModelData, CameraModelData) stands for: each five characters are four of them (see tools\light_models.luau).
function LightModels.decode(data: any): buffer
	local digits = data.DIGITS
	local value = table.create(256, 0)
	for i = 1, #digits do
		value[string.byte(digits, i) + 1] = i - 1
	end
	local out = buffer.create(data.SIZE + 4)
	local at = 0
	for line in string.gmatch(data.TEXT, "%S+") do
		for i = 1, #line, 5 do
			local a, b, c, d, e = string.byte(line, i, i + 4)
			buffer.writeu32(out, at, (((value[a + 1] * 85 + value[b + 1]) * 85 + value[c + 1]) * 85 + value[d + 1]) * 85 + value[e + 1])
			at += 4
		end
	end
	local exact = buffer.create(data.SIZE)
	buffer.copy(exact, 0, out, 0, data.SIZE)
	return exact
end

local function load()
	local found, service = pcall(function(): any
		return game:GetService("SerializationService" :: any)
	end)
	if not (found and service) then
		error("this version of Studio can't read model files", 0)
	end
	for _, model in service:DeserializeInstancesAsync(LightModels.decode(LightModelData)) do
		pieces[model.Name] = OwnModels.layout(model)
	end
end

-- (an asset's number in its address)
local function number(address: string): string
	return string.match(address, "(%d+)%D*$") or address
end

-- Has Studio fetch what piece `name` is drawn with, in a thread of its own: a no to one of its meshes or unions, or to a picture that says something, is
-- a no to the piece. (Which asset a union is can't be read: what isn't one of its pictures is a mesh or a union.)
local function ask(name: string, own: any)
	local mark = {}
	asking[name] = mark
	local function answered(yes: boolean?)
		if asking[name] == mark then
			asking[name] = nil
		end
		may[name] = if yes == nil then may[name] else yes
	end
	local plain = {}
	for _, d in own.model:GetDescendants() do
		local picture = if d:IsA("Decal") then d.Texture elseif d:IsA("ImageLabel") then d.Image else nil
		if picture and not SAYS[number(picture)] then
			plain[number(picture)] = true
		end
	end
	task.spawn(function()
		local no = false
		local ok = pcall(function()
			(game:GetService("ContentProvider") :: any):PreloadAsync({ own.model }, function(address: any, status: any)
				if status == Enum.AssetFetchStatus.Failure and not plain[number(tostring(address))] then
					no = true
					answered(false)
				end
			end)
		end)
		if not no then
			answered(if ok then true else nil)
		end
	end)
end

-- Whether Roblox said no to piece `name`, or to one it goes with.
local function refused(name: string): boolean
	for other, yes in may do
		if not yes and (other == name or (HEADS[other] and HEADS[name])) then
			return true
		end
	end
	return false
end

-- Has them made, if they aren't yet, and asks whether they may be used, each till that was answered with yes (both may take a moment, WAIT at most).
-- Returns whether all of them can be had.
function LightModels.ready(): boolean
	while busy do
		task.wait()
	end
	busy = true
	if made == nil then
		local ok, err = pcall(load)
		made = ok and pieces.Light ~= nil
		if not made then
			table.clear(pieces)
			wrong = if ok then "the plugin has none" else tostring(err)
		end
	end
	local now = {}
	for name, own in pieces do
		if not may[name] and not asking[name] then
			table.insert(now, name)
			ask(name, own)
		end
	end
	local waited = 0
	local function open(): boolean
		for _, name in now do
			if asking[name] then
				return true
			end
		end
		return false
	end
	while waited < WAIT and open() do
		waited += task.wait(0.1)
	end
	asked, busy = true, false
	return LightModels.why() == nil
end

-- The piece `name` (see at the top), laid out as a model of your own is (see OwnModels.of), the same table each time; nil: it can't be had, or
-- ready wasn't called yet.
function LightModels.get(name: string): any
	return if asked and not refused(name) then pieces[name] else nil
end

-- What can't be had, and why, as a sentence for the status; nil: it's all there, or nobody asked for it yet.
function LightModels.why(): string?
	if wrong then
		return string.format("SR Studios' light models can't be used here (%s), so simple ones are built.", wrong)
	end
	local list: { string } = {}
	for _, w in WORDS do
		if refused(w[1]) and not table.find(list, w[2]) then
			table.insert(list, w[2])
		end
	end
	local last = table.remove(list)
	return if last then string.format("SR Studios' models of the %s%s couldn't be loaded (no connection, or Roblox doesn't let this account use them), so "
		.. "simple ones are built. Restart Studio to try again.", if #list > 0 then table.concat(list, ", ") .. " and " else "", last) else nil
end

return LightModels
