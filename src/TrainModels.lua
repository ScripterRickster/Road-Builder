--[[
	TrainModels: The models trains are made of (AI Trains tab), kept in the place in a folder in ServerStorage: folder finds or makes it, example puts in one
	of those that come with the plugin (Config.TRAINS.MODELS, TRAMS), use takes in the user's own (and finds which end is its front: see frontBy), turn turns
	one round, names lists what's there. A train is a Model with
	cars in it, Models too: Front, Middle (as many as asked for; more kinds, used in turn: Middle2, Middle3, ...), Rear (none: Front turned round; of a train
	that's OneWay: one more Middle) and Link (a short part between any two of them, as trams have it; not counted); a car's front is its pivot's front
	(-Z), and it stands on the rails where its pivot is, if that's under it, else with its lowest part. What else a car may have, by its name: Bogie (two), Floor, DoorLeft and DoorRight (they slide
	along the car by their own length; attribute Slide: by so many studs, back is more than 0; Swing: they turn in by so many degrees), Seats, Headlight,
	TailLight, Destination (a TextLabel), Smoke, Pantograph (see pantograph), and Coupler, Gangway, Bellows: what reaches out to the next car, which doesn't
	count for how long it is. A train's attributes: Tram, OneWay (true: its front is at one end only; false: it has one at both), Stops (false: at no station), Coupling (how many studs its
	cars are apart; without it GAP), and Fits, which is found out here: the radius of the tightest bend its cars go round without reaching into one
	another; fits says how that suits the tracks there are. What a game makes of all that: see RunBodies and RunLook, which find it by the same rules.
	None of them records an undo step: whoever calls them does.
]]

local Config = require(script.Parent.Config)

local ServerStorage = game:GetService("ServerStorage")

local TrainModels: any = {}

local MARK = Config.TRAINS.MARKS.MODELS
-- (what says a train is one of those that come with the plugin)
local EXAMPLE = "RoadBuilderExample"
-- how far apart a train's cars are (T.COUPLING in TrainScript), and what reaches over that
local GAP, JOINS = 2, { coupler = true, couplers = true, gangway = true, bellows = true }

-- (a name as it's compared: "Door_Left 2" is "doorleft")
local function plain(name: string): string
	return (string.gsub(string.lower(name), "%A", ""))
end

-- The trains' folder; if there's none, nil, or a new one (make). One made by hand under the name in settings `set` counts too.
function TrainModels.folder(set: any, make: boolean?): any
	local name = if set.TrainModelsFolder ~= "" then set.TrainModelsFolder else Config.DEFAULTS.TrainModelsFolder
	local found: any = nil
	for _, d in ServerStorage:GetDescendants() :: { any } do
		if d:IsA("Folder") and d:GetAttribute(MARK) ~= nil then
			found = d
			break
		end
	end
	if not found then
		local own = ServerStorage:FindFirstChild(name)
		found = if own and own:IsA("Folder") then own else nil
	end
	if make then
		if not found then
			found = Instance.new("Folder")
			found.Parent = ServerStorage
		end
		found:SetAttribute(MARK, 1)
		found.Name = name
	end
	return found
end

-- The names of the trains there are in the place.
function TrainModels.names(set: any): { string }
	local list = {}
	local folder = TrainModels.folder(set)
	for _, d in if folder then folder:GetChildren() else {} do
		if d:IsA("Model") then
			table.insert(list, d.Name)
		end
	end
	return list
end

--------------------------------------------------------------------------------
-- What the trains that come with the plugin are made of. A car's front is to -Z, the rails' tops are at y = 0, the middle between them at x = 0;
-- no wider than 10.4 (trams 9.1), no higher than 14, its floor level with a platform.
--------------------------------------------------------------------------------

local PLASTIC, METAL, GLASSY = Enum.Material.SmoothPlastic, Enum.Material.Metal, Enum.Material.Glass
-- How a part looks: its color, what it's of, how much shows through it.
local function look(r: number, g: number, b: number, material: any?, through: number?): any
	return { color = Color3.fromRGB(r, g, b), material = material or PLASTIC, through = through or 0 }
end
local STEEL, SILVER, GREY = look(184, 188, 193, METAL), look(206, 209, 212, METAL), look(122, 125, 130)
local DARK, BLACK, WHITE = look(58, 60, 65), look(27, 27, 30), look(236, 237, 236)
-- (glass one looks out of, and glass there's nothing behind)
local GLASS, PANE = look(74, 92, 106, GLASSY, 0.45), look(30, 38, 46, GLASSY)
local HEAD, TAIL, AMBER, BRASS = look(252, 246, 224), look(168, 26, 24), look(255, 176, 48), look(204, 160, 62, METAL)

local v = Vector3.new
-- (turned: a cylinder along the car, one that stands; a wedge whose thin end is to the back, to the left, to the right)
local ALONG, UPRIGHT = CFrame.Angles(0, math.pi / 2, 0), CFrame.Angles(0, 0, math.pi / 2)
local BACK, LEFT, RIGHT = CFrame.Angles(0, math.pi, 0), CFrame.Angles(0, math.pi / 2, 0), CFrame.Angles(0, -math.pi / 2, 0)

-- A car being made, and what puts a part on it: add(name, size, where its middle is, look, turned, class). For a cylinder, size is its length, then
-- twice how far across; round: a Part that's one.
local function newCar(name: string): (any, any, any)
	local model: any = Instance.new("Model")
	model.Name = name
	local function add(what: string, size: any, at: any, how: any, turned: any?, class: string?): any
		local p: any = Instance.new(class or "Part")
		p.Name, p.Size, p.Anchored = what, size, true
		p.CFrame = CFrame.new(at) * (turned or CFrame.identity)
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Color, p.Material, p.Transparency = how.color, how.material, how.through
		p.Parent = model
		return p
	end
	local function round(what: string, long: number, across: number, at: any, how: any, turned: any?): any
		local p = add(what, v(long, across, across), at, how, turned)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	model.WorldPivot = CFrame.identity
	return model, add, round
end

-- A bogie, its middle at z: its frame (the part the car is known to stand on), a roller for each pair of wheels, `step` apart, for any gauge; and between the wheels what hides the
-- rest of those, and what the car rests on: up to `top`, its underside (none under a low tram, behind its skirts). inside: that's its frame, there's none outside its wheels.
local function bogie(add: any, round: any, z: number, across: number, step: number, top: number?, axles: number?, name: string?, inside: boolean?)
	local n = axles or 2
	if not inside then
		add(name or "Bogie", v(7, across * 0.34, step * (n - 1) + 2), v(0, across * 0.56, z), DARK)
	end
	for i = 1, n do
		round("Wheel", 5.8, across, v(0, across / 2, z + step * (i - (n + 1) / 2)), GREY)
	end
	if top then
		add(if inside then "Bogie" else "Bolster", v(4.4, top - 0.2, step * (n - 1) + across + 0.04), v(0, (top + 0.2) / 2, z), BLACK)
	end
end

-- A lamp on either side of the middle, at one end of a car.
local function lamps(add: any, what: string, how: any, out: number, y: number, z: number, wide: number, high: number)
	for _, side in { -1, 1 } do
		add(what, v(wide, high, 0.2), v(side * out, y, z), how)
	end
end
-- (light on the track before it, in the first of a car's headlights)
local function shines(model: any)
	local beam: any = Instance.new("SpotLight")
	beam.Face, beam.Range, beam.Angle, beam.Brightness, beam.Enabled = Enum.NormalId.Front, 60, 60, 2, false
	beam.Parent = model:FindFirstChild("Headlight")
end

-- What comes out of a part named Smoke (in a game only, thicker as the train drives).
local function smokes(part: any, thick: number, big: number, how: any)
	local smoke: any = Instance.new("Smoke")
	smoke.Opacity, smoke.Size, smoke.RiseVelocity, smoke.Color, smoke.Parent = thick, big, 9, how.color, part
end

-- The board with where the train goes, over its windshield.
local function board(add: any, size: any, at: any, text: string)
	local part = add("Board", size, at, BLACK)
	local gui: any, label: any = Instance.new("SurfaceGui"), Instance.new("TextLabel")
	gui.Face, gui.SizingMode, gui.PixelsPerStud = Enum.NormalId.Front, Enum.SurfaceGuiSizingMode.PixelsPerStud, 50
	label.Name, label.Text, label.TextColor3, label.BackgroundTransparency = "Destination", text, AMBER.color, 1
	label.Size, label.TextScaled, label.Font = UDim2.fromScale(1, 1), true, Enum.Font.GothamBold
	label.Parent, gui.Parent = gui, part
end

-- The long walls of a car people ride in, from o.from to o.to along it, with doors at o.doors (their middles), each o.door wide: of one leaf with a window in
-- it, or two all of glass (o.leaves = 2). Between them wall (o.paint) up to o.sill, glass from there to o.top; o.blind[i]: the i-th stretch has none;
-- o.post: how far apart posts stand in it at the most; o.swing: the doors are hinged.
local function sides(add: any, o: any)
	local half, high = o.wide / 2, o.top - o.floor
	for _, side in { -1, 1 } do
		local from = o.from
		for i = 1, #o.doors + 1 do
			local door = o.doors[i]
			local to = if door then door - o.door / 2 else o.to
			local long, z, x = to - from, (from + to) / 2, side * (half - 0.15)
			if o.blind and o.blind[i] then
				add("Side", v(0.3, high, long), v(x, o.floor + high / 2, z), o.paint)
			else
				add("Side", v(0.3, o.sill - o.floor, long), v(x, (o.floor + o.sill) / 2, z), o.paint)
				add("Window", v(0.12, o.top - o.sill, long), v(x, (o.top + o.sill) / 2, z), GLASS)
				local posts = if o.post then math.ceil(long / o.post - 0.01) - 1 else 0
				for k = 1, posts do
					add("Post", v(0.24, o.top - o.sill, o.postWide or 0.6), v(x, (o.top + o.sill) / 2, from + long * k / (posts + 1)), o.paint)
				end
			end
			if door then
				local name, leaves = if side < 0 then "DoorLeft" else "DoorRight", o.leaves or 1
				local wide = o.door / leaves
				for leaf = 1, leaves do
					local at = v(side * (half - 0.1), o.floor + high / 2, door + (leaf - (leaves + 1) / 2) * wide)
					local parts = { add(name, v(0.3, high, wide), at, if leaves == 1 then o.doorPaint or o.paint else PANE) }
					if leaves == 1 then
						local tall = math.min(high * 0.46, 3)
						table.insert(parts, add(name, v(0.36, tall, wide * 0.56), at + v(0, high / 2 - 0.7 - tall / 2, 0), PANE))
					end
					for _, part in parts do
						if o.swing then
							part:SetAttribute("Swing", o.swing)
						else
							part:SetAttribute("Slide", if leaf == 2 or (leaves == 1 and door <= 0) then wide else -wide)
						end
					end
				end
				from = door + o.door / 2
			end
		end
	end
end

-- A roof with its edges beveled: `wide` across, from z0 to z1, from y up, `high` high.
local function roof(add: any, how: any, wide: number, y: number, high: number, z0: number, z1: number, bevel: number)
	local long, z = z1 - z0, (z0 + z1) / 2
	add("Roof", v(wide - 2 * bevel, high, long), v(0, y + high / 2, z), how)
	add("RoofEdge", v(long, high, bevel), v(-wide / 2 + bevel / 2, y + high / 2, z), how, LEFT, "WedgePart")
	add("RoofEdge", v(long, high, bevel), v(wide / 2 - bevel / 2, y + high / 2, z), how, RIGHT, "WedgePart")
end

-- A pantograph on the roof, folded: a Model Pantograph, two arms (Lower, Upper) `long` long and what touches the wire (Head), its foot at y, z. In a game it
-- goes up where there's a wire: RunLook has the same way to put it together.
local function pantograph(model: any, add: any, y: number, z: number, long: number)
	local whole: any = Instance.new("Model")
	whole.Name = "Pantograph"
	local high = 0.6
	local foot, top = v(0, y, z), v(0, y + high, z)
	local knee = v(0, y + high / 2, z + math.sqrt(long * long - high * high / 4))
	for name, part in {
		Lower = { v(0.4, 0.3, long), CFrame.lookAt((foot + knee) / 2, knee), DARK }, Upper = { v(0.3, 0.3, long), CFrame.lookAt((knee + top) / 2, top), GREY },
		Head = { v(6, 0.2, 0.7), CFrame.new(top), BLACK },
	} :: { [string]: any } do
		add(name, part[1], Vector3.zero, part[3], part[2]).Parent = whole
	end
	whole.Parent = model
end

-- Seats: `at`: { x, z, which way whoever sits there looks (degrees to the left of the car's front) }.
local function seats(add: any, floor: number, how: any, at: { { number } })
	for _, s in at do
		add("Seat", v(2, 0.5, 2), v(s[1], floor + 1.35, s[2]), how, CFrame.Angles(0, math.rad(s[3]), 0), "Seat")
	end
end
-- (n of them along either wall from z on, looking inward)
local function benches(list: { { number } }, x: number, z: number, n: number): { { number } }
	for i = 0, n - 1 do
		table.insert(list, { -x, z + 2 * i, -90 })
		table.insert(list, { x, z + 2 * i, 90 })
	end
	return list
end

-- What couples a car to the next: at both ends, out to `half`. (Cars stand GAP apart: a car ends a stud short of that; couplers and bellows don't count.)
local function couplers(add: any, half: number, y: number, reach: number)
	for _, e in { -1, 1 } do
		add("Coupler", v(1.2, 1, reach), v(0, y, e * (half - reach / 2)), BLACK)
	end
end

local FLOOR, TRAM_FLOOR = 3.5, 1.1

--------------------------------------------------------------------------------
-- The trains
--------------------------------------------------------------------------------

-- Each: its attributes, and what makes its cars.
local TRAINS: { [string]: any } = {}

-- A double-ended commuter train of plain silver cars, a cab at each end.
local function commuter(name: string, cab: boolean): any
	local model, add, round = newCar(name)
	local sill, top, blue, inside = 6.6, 10, look(30, 62, 120), look(70, 96, 140)
	local front = if cab then -22.3 else -23
	add("Floor", v(10.2, 0.8, if cab then 46.5 else 46), v(0, FLOOR - 0.4, if cab then -0.25 else 0), blue)
	add("Underframe", v(7.6, 1.7, 15), v(0, 1.85, 0), DARK)
	bogie(add, round, -17, 2.6, 4.6, FLOOR - 0.6, nil, nil, true)
	bogie(add, round, 17, 2.6, 4.6, FLOOR - 0.6, nil, nil, true)
	sides(add, {
		wide = 10.2, from = front, to = 23, floor = FLOOR, sill = sill, top = top, doors = { -12.5, 12.5 }, door = 4, paint = STEEL, doorPaint = SILVER,
		blind = if cab then { true } else nil, post = 9,
	})
	add("Header", v(10.2, 1.2, 23 - front), v(0, top + 0.6, (front + 23) / 2), STEEL)
	roof(add, GREY, 10.2, top + 1.2, 0.9, front, 23, 1.9)
	add("End", v(10.2, top - FLOOR, 0.3), v(0, (top + FLOOR) / 2, 22.85), STEEL)
	add("Gangway", v(4.2, 7.2, 1), v(0, FLOOR + 3.6, 23.5), BLACK)
	couplers(add, 24, 2.2, 1.6)
	pantograph(model, add, 12.2, 3, 3.6)
	local list = {}
	for _, z in { -8, -4, 4, 8 } do
		for _, x in { -3.7, 3.7 } do
			table.insert(list, { x, z, 0 })
		end
	end
	benches(list, 3.8, if cab then 17 else 16, if cab then 1 else 2)
	seats(add, FLOOR, inside, list)
	if cab then
		add("Nose", v(10.2, sill - FLOOR, 1.2), v(0, (sill + FLOOR) / 2, -22.9), blue)
		add("NoseStripe", v(10.24, 0.5, 1.24), v(0, sill - 0.55, -22.9), WHITE)
		add("Windshield", v(9.8, top - sill, 1.2), v(0, (top + sill) / 2, -22.9), PANE, nil, "WedgePart")
		add("CabWindows", v(10.3, 2.2, 2.6), v(0, 8.2, -20.4), PANE)
		board(add, v(5.4, 0.9, 0.2), v(0, top + 0.6, front - 0.08), "Harbor Street")
		lamps(add, "Headlight", HEAD, 3.3, 5.1, -23.52, 1.3, 0.6)
		lamps(add, "TailLight", TAIL, 4.6, 5.1, -23.52, 0.6, 0.6)
		shines(model)
	else
		add("End", v(10.2, top - FLOOR, 0.3), v(0, (top + FLOOR) / 2, -22.85), STEEL)
		add("Gangway", v(4.2, 7.2, 1), v(0, FLOOR + 3.6, -23.5), BLACK)
	end
	return model
end
TRAINS["Commuter Train"] = {
	make = function(): { any }
		return { commuter("Front", true), commuter("Middle", false) }
	end,
}

-- A metro of ribbed steel with black fronts; one walks from car to car.
local function metro(name: string, cab: boolean): any
	local model, add, round = newCar(name)
	local sill, top, inside = 6.4, 9.9, look(214, 140, 52)
	local front = if cab then -17.7 else -18
	add("Floor", v(10.2, 0.8, if cab then 36.4 else 36), v(0, FLOOR - 0.4, if cab then -0.2 else 0), DARK)
	if not cab then
		add("Underframe", v(7.6, 1.6, 12), v(0, 1.9, 0), BLACK)
	end
	bogie(add, round, -13, 2.6, 4.2, FLOOR - 0.6, nil, nil, true)
	bogie(add, round, 13, 2.6, 4.2, FLOOR - 0.6, nil, nil, true)
	sides(add, {
		wide = 10.2, from = front, to = 18, floor = FLOOR, sill = sill, top = top, doors = { -11.6, 0, 11.6 }, door = 3.8, paint = STEEL, doorPaint = SILVER,
		blind = { true, false, false, true },
	})
	add("Header", v(10.2, 1.3, 18 - front), v(0, top + 0.65, (front + 18) / 2), STEEL)
	roof(add, GREY, 10.2, top + 1.3, 0.8, front, 18, 2.4)
	couplers(add, 19, 2.1, 1.4)
	for _, e in if cab then { 1 } else { -1, 1 } do
		for _, side in { -1, 1 } do
			add("End", v(3.1, top - FLOOR, 0.3), v(side * 3.55, (top + FLOOR) / 2, e * 17.85), STEEL)
			add("Gangway", v(0.4, top - FLOOR + 0.3, 1), v(side * 2.2, (top + FLOOR) / 2, e * 18.5), BLACK)
		end
	end
	seats(add, FLOOR, inside, benches(benches({}, 3.9, -7.4, if cab then 2 else 3), 3.9, if cab then 4.4 else 3.4, if cab then 2 else 3))
	if cab then
		add("Face", v(10.2, sill - FLOOR, 0.7), v(0, (sill + FLOOR) / 2, -18.05), BLACK)
		add("Windshield", v(10, top - sill, 0.7), v(0, (top + sill) / 2, -18.05), PANE, nil, "WedgePart")
		add("FaceDoor", v(3, top - FLOOR, 0.5), v(0, (top + FLOOR) / 2, -18.25), SILVER)
		add("FaceWindow", v(1.9, 2.4, 0.56), v(0, 8.2, -18.25), PANE)
		add("FaceStripe", v(10.24, 0.5, 0.74), v(0, sill - 0.45, -18.05), look(196, 38, 44))
		add("CabWindows", v(10.3, 2.2, 1.8), v(0, 8, -15.6), PANE)
		board(add, v(6.4, 1, 0.2), v(0, top + 0.65, front - 0.08), "Uptown")
		lamps(add, "Headlight", HEAD, 3.5, 4.8, -18.42, 1.1, 0.6)
		lamps(add, "TailLight", TAIL, 4.65, 4.8, -18.42, 0.6, 0.6)
		shines(model)
	end
	return model
end
TRAINS.Metro = {
	make = function(): { any }
		return { metro("Front", true), metro("Middle", false) }
	end,
}

-- A modern low-floor tram: long parts with doors, short ones between them that hang from those.
local TRAM_PAINT, TRAM_TRIM = WHITE, look(0, 132, 128)
local function tram(name: string, long: number, cab: boolean, doors: { number }): any
	local model, add, round = newCar(name)
	local half, sill, top = long / 2, 3.7, 8.4
	local front, back = if cab then -half + 2.6 else -half + 1, half - 1
	add("Floor", v(8.9, 0.7, back - front), v(0, TRAM_FLOOR - 0.35, (front + back) / 2), DARK)
	sides(add, {
		wide = 8.9, from = front, to = back, floor = TRAM_FLOOR, sill = sill, top = top, doors = doors, door = 4, leaves = 2, paint = TRAM_PAINT,
	})
	add("Header", v(8.9, 1, back - front), v(0, top + 0.5, (front + back) / 2), TRAM_TRIM)
	roof(add, TRAM_PAINT, 8.9, top + 1, 0.8, front, back, 1.6)
	if #doors > 0 and not cab then
		pantograph(model, add, top + 1.9, -2.2, 4.4)
	else
		add("RoofBox", v(5, 0.9, math.max(back - front - 4, 3)), v(0, top + 2.2, (front + back) / 2), GREY)
	end
	if #doors > 0 then
		bogie(add, round, -4, 0.75, 2.2)
		bogie(add, round, 4, 0.75, 2.2)
	end
	for _, e in if cab then { 1 } else { -1, 1 } do
		for _, side in { -1, 1 } do
			add("Bellows", v(1.4, top - TRAM_FLOOR + 0.9, 1), v(side * 3.4, (top + TRAM_FLOOR + 0.9) / 2, e * (half - 0.5)), BLACK)
		end
		add("Bellows", v(5.4, 0.9, 1), v(0, top + 0.45, e * (half - 0.5)), BLACK)
	end
	if cab then
		-- (its nose: a windshield that leans back over a low front, lamps over its bumper, the board on the brow over the windshield)
		add("NoseFloor", v(8.5, 0.9, 2.6), v(0, 0.85, -half + 1.3), DARK)
		add("Nose", v(8.7, sill - 1.3, 1.9), v(0, (sill + 1.3) / 2, -half + 1.65), TRAM_PAINT)
		add("Bumper", v(8.7, 0.7, 1.9), v(0, 1.85, -half + 0.95), TRAM_TRIM)
		add("Windshield", v(8.5, 4.7, 1.9), v(0, sill + 2.35, -half + 1.65), PANE, nil, "WedgePart")
		add("Brow", v(8.7, 1, 1.4), v(0, top + 0.5, -half + 1.9), TRAM_TRIM)
		add("BrowTop", v(8.7, 0.8, 1.4), v(0, top + 1.4, -half + 1.9), TRAM_PAINT, nil, "WedgePart")
		board(add, v(5.6, 0.8, 0.2), v(0, top + 0.5, -half + 1.14), "1 Market Square")
		lamps(add, "Headlight", HEAD, 2.7, 2.95, -half + 0.64, 1.4, 0.6)
		lamps(add, "TailLight", TAIL, 3.85, 2.95, -half + 0.64, 0.6, 0.6)
		shines(model)
	end
	local list = {}
	if cab then
		benches(list, 3.3, 4.6, 1)
		benches(list, 3.3, -3.2, 1)
	elseif #doors > 0 then
		benches(benches(list, 3.3, -4.95, 2), 3.3, 2.95, 2)
	else
		benches(list, 3.3, -1, 2)
	end
	seats(add, TRAM_FLOOR, TRAM_TRIM, list)
	return model
end
TRAINS.Tram = {
	attributes = { Tram = true },
	make = function(): { any }
		return { tram("Front", 14, true, { 1.4 }), tram("Link", 8, false, {}), tram("Middle", 14, false, { 0 }) }
	end,
}

-- A road diesel: a cab behind a low nose, the long hood with its engine, walkways along it.
local function engine(): any
	local model, add, round = newCar("Front")
	local paint, trim = look(22, 88, 102), look(240, 206, 74)
	add("Frame", v(10, 1, 53), v(0, 3.9, 0), BLACK)
	add("FrameStripe", v(10.12, 0.36, 53.12), v(0, 4.1, 0), trim)
	add("FuelTank", v(8.4, 2.3, 13), v(0, 2.2, 0), DARK)
	bogie(add, round, -18, 2.8, 3.6, 3.6, 3)
	bogie(add, round, 18, 2.8, 3.6, 3.6, 3)
	couplers(add, 28, 2.8, 2)
	add("Pilot", v(9.6, 2.6, 0.7), v(0, 2.1, -26.7), DARK)
	add("Pilot", v(9.6, 2.2, 0.7), v(0, 2.3, 26.7), DARK)
	add("Nose", v(6.2, 3.2, 5.2), v(0, 6, -22.6), paint)
	add("NoseTop", v(6.2, 1, 5.2), v(0, 8.1, -22.6), paint, nil, "WedgePart")
	add("NoseStripe", v(6.26, 0.8, 5.26), v(0, 6.4, -22.6), trim)
	add("Cab", v(9.8, 7.4, 7.6), v(0, 8.1, -16.2), paint)
	add("CabRoof", v(9.2, 0.7, 8.2), v(0, 12.1, -16.2), DARK)
	add("CabWindows", v(9.9, 2.1, 4.8), v(0, 10, -16.1), PANE)
	add("Windshield", v(8.4, 2, 7.7), v(0, 10, -16.2), PANE)
	add("Hood", v(6.4, 6.6, 36), v(0, 7.7, 5.6), paint)
	add("HoodTop", v(5, 0.6, 35.6), v(0, 11.2, 5.6), DARK)
	add("HoodStripe", v(6.46, 0.8, 36.06), v(0, 6.4, 5.6), trim)
	add("Grille", v(6.5, 2.4, 6), v(0, 9.3, -6), BLACK)
	add("Radiator", v(8.8, 2.6, 9), v(0, 10.2, 17.2), paint)
	add("RadiatorGrille", v(8.9, 1.6, 7.4), v(0, 10.2, 17.2), BLACK)
	for _, z in { 14.8, 19.4 } do
		round("Fan", 0.4, 4, v(0, 11.7, z), GREY, UPRIGHT)
	end
	smokes(round("Smoke", 1.3, 1.5, v(0, 11.9, 1.5), BLACK, UPRIGHT), 0.06, 1, DARK)
	for _, side in { -1, 1 } do
		add("Handrail", v(0.16, 0.16, 35), v(side * 4.8, 7.6, 6), trim)
		for _, z in { -11.4, 0.2, 11.8, 23.4 } do
			add("HandrailPost", v(0.16, 3.2, 0.16), v(side * 4.8, 6, z), trim)
		end
	end
	add("NumberBoard", v(4.4, 0.8, 0.4), v(0, 11.4, -20), WHITE)
	lamps(add, "Headlight", HEAD, 0.75, 7.5, -25.26, 0.9, 0.9)
	lamps(add, "Headlight", HEAD, 3.9, 3.9, -26.6, 0.8, 0.8)
	lamps(add, "TailLight", TAIL, 2.2, 9.6, 23.66, 0.7, 0.7)
	shines(model)
	return model
end
-- A freight car's frame, wheels and couplers, 44 long, and its lamp for when it's the last.
local function wagon(name: string, y: number, wide: number): (any, any, any)
	local model, add, round = newCar(name)
	add("Frame", v(wide, 0.9, 42), v(0, y, 0), BLACK)
	bogie(add, round, -15, 2.6, 4.4, y - 0.3)
	bogie(add, round, 15, 2.6, 4.4, y - 0.3)
	couplers(add, 22, 2.7, 1.8)
	add("TailLight", v(0.7, 0.7, 0.2), v(1.8, y + 0.2, 20.95), TAIL)
	return model, add, round
end
local function boxCar(): any
	local rust = look(134, 58, 44)
	local model, add = wagon("Middle", 3.2, 8.6)
	add("Body", v(9.7, 9, 40.6), v(0, 8.1, 0), rust)
	add("Roof", v(9.2, 0.6, 40.9), v(0, 12.8, 0), GREY)
	for _, z in { -18.6, -14.6, -10.6, -6.6, 6.6, 10.6, 14.6, 18.6 } do
		add("Rib", v(9.96, 8.6, 0.5), v(0, 8.1, z), rust)
	end
	add("SlidingDoor", v(10, 8.2, 9.4), v(0, 7.9, 0), look(152, 74, 56))
	add("DoorRail", v(10.16, 0.3, 19), v(0, 12.1, 0), DARK)
	add("DoorRail", v(10.16, 0.3, 19), v(0, 3.9, 0), DARK)
	add("DoorBar", v(10.12, 7.8, 0.25), v(0, 7.9, -1.4), DARK)
	return model
end
local function containerCar(): any
	local model, add = wagon("Middle2", 2.9, 7.4)
	for i, how in { look(36, 96, 168), look(206, 104, 36) } do
		local z = (i - 1.5) * 19.6
		add("Container", v(8.4, 8.8, 19), v(0, 7.75, z), how)
		for k = -2, 2 do
			add("Rib", v(8.6, 8, 0.9), v(0, 7.75, z + k * 3.4), how)
		end
		add("DoorBars", v(4.6, 8, 0.2), v(0, 7.75, z + (i - 1.5) * 19.1), SILVER)
	end
	for _, side in { -1, 1 } do
		add("Well", v(0.6, 1.5, 39.4), v(side * 4.6, 3.3, 0), look(196, 168, 52))
	end
	return model
end
local function tankCar(): any
	local model, add, round = wagon("Middle3", 3.2, 5)
	local shell = look(226, 228, 230)
	round("Tank", 30.6, 8.8, v(0, 8.3, 0), shell, ALONG)
	for _, e in { -1, 1 } do
		add("TankEnd", v(8.8, 8.8, 8.8), v(0, 8.3, e * 15.3), shell).Shape = Enum.PartType.Ball
		round("TankBand", 0.5, 8.96, v(0, 8.3, e * 12), DARK, ALONG)
		add("Saddle", v(7.4, 2.6, 3), v(0, 4.6, e * 15), BLACK)
		add("Railing", v(0.16, 1.5, 7), v(e * 2.4, 13.2, 0), DARK)
	end
	round("TankStripe", 6, 8.92, v(0, 8.3, 0), look(190, 44, 40), ALONG)
	round("Hatch", 1, 2.6, v(0, 13.1, 0), GREY, UPRIGHT)
	add("Walkway", v(4.9, 0.2, 7.2), v(0, 12.6, 0), DARK)
	add("Ladder", v(9.7, 0.3, 1.6), v(0, 4, 0), DARK)
	return model
end
local function hopper(): any
	local model, add = wagon("Middle4", 3.2, 5)
	local paint = look(96, 104, 112)
	add("Body", v(9.6, 5.6, 27), v(0, 9.2, 0), paint)
	for _, e in { -1, 1 } do
		-- (its ends slope in, over the bogies)
		add("BodyEnd", v(9.6, 5.6, 6.6), v(0, 9.2, e * 16.8), paint, (if e < 0 then CFrame.identity else BACK) * CFrame.Angles(0, 0, math.pi), "WedgePart")
		add("EndPost", v(9.6, 7.4, 0.4), v(0, 7.3, e * 20.2), paint)
		add("Bay", v(7.4, 3.2, 5.4), v(0, 4.8, e * 6.6), paint, (if e < 0 then CFrame.identity else BACK) * CFrame.Angles(0, 0, math.pi), "WedgePart")
		add("Load", v(8.8, 1, 13), v(0, 12.3, e * 6.9), BLACK, if e < 0 then CFrame.identity else BACK, "WedgePart")
	end
	add("Load", v(8.8, 0.4, 40), v(0, 11.9, 0), BLACK)
	for _, z in { -13, -7.8, -2.6, 2.6, 7.8, 13 } do
		add("Rib", v(9.9, 5.4, 0.5), v(0, 9.2, z), paint)
	end
	add("Rim", v(10, 0.5, 40.6), v(0, 11.75, 0), DARK)
	return model
end
TRAINS["Freight Train"] = {
	attributes = { OneWay = true, Stops = false },
	make = function(): { any }
		return { engine(), boxCar(), containerCar(), tankCar(), hopper() }
	end,
}

-- A 4-4-0 with its tender, and an old wooden coach.
local function steamEngine(): any
	local model, add, round = newCar("Front")
	local red, green = look(166, 38, 34), look(28, 70, 52)
	add("Frame", v(3.8, 0.9, 24), v(0, 3.7, -9.6), BLACK)
	add("CowCatcher", v(7.4, 2.5, 3.6), v(0, 1.6, -22.2), red, nil, "WedgePart")
	add("Beam", v(8.4, 1.2, 0.8), v(0, 3.4, -20.2), red)
	bogie(add, round, -17, 2.2, 3, 3.5)
	for _, z in { -9.4, -3.6 } do
		round("DriveWheel", 6, 5.1, v(0, 2.85, z), red)
		round("DriveWheelRim", 5.6, 5.7, v(0, 2.85, z), BLACK)
	end
	add("FireBox", v(4.3, 3.9, 11.6), v(0, 2.25, -6.5), BLACK)
	for _, side in { -1, 1 } do
		round("Cylinder", 3.6, 2.3, v(side * 3.9, 2.9, -16), BLACK, ALONG)
		add("Rod", v(0.3, 0.5, 11.6), v(side * 3.2, 2.7, -8.8), SILVER)
		add("RunningBoard", v(1.7, 0.3, 15.4), v(side * 3.3, 5.9, -11.6), look(120, 82, 50))
	end
	round("Boiler", 17.6, 5.2, v(0, 7.9, -10.4), green, ALONG)
	round("SmokeBox", 2.8, 5.5, v(0, 7.9, -19.2), BLACK, ALONG)
	round("SmokeBoxDoor", 0.4, 3.6, v(0, 7.9, -20.7), DARK, ALONG)
	for _, z in { -15.2, -10.4, -5.8 } do
		round("Band", 0.3, 5.36, v(0, 7.9, z), BRASS, ALONG)
	end
	round("Chimney", 1.8, 1.7, v(0, 11, -18.8), BLACK, UPRIGHT)
	smokes(round("Smoke", 1.4, 3, v(0, 12.5, -18.8), BLACK, UPRIGHT), 0.3, 3, WHITE)
	for _, z in { -13, -7.6 } do
		round("Dome", 1.8, 2.5, v(0, 10.9, z), BRASS, UPRIGHT)
		add("DomeTop", v(2.5, 2.5, 2.5), v(0, 11.7, z), BRASS).Shape = Enum.PartType.Ball
	end
	add("LampBox", v(1.7, 1.7, 1.5), v(0, 11.3, -20.4), red)
	add("Headlight", v(1.3, 1.3, 0.2), v(0, 11.3, -21.2), HEAD)
	add("Cab", v(8.8, 4, 6), v(0, 6, 0.6), red)
	add("CabWindows", v(8.4, 2.6, 5.6), v(0, 9.3, 0.6), PANE)
	for _, z in { -2.2, 0.6, 3.4 } do
		add("CabPost", v(8.8, 2.6, 0.5), v(0, 9.3, z), red)
	end
	add("CabRoof", v(9.8, 0.5, 8), v(0, 10.85, 1), BLACK)
	-- (the tender)
	add("TenderFrame", v(8.6, 0.8, 18.4), v(0, 3.4, 13.9), BLACK)
	add("Tender", v(8.4, 4.4, 17.6), v(0, 6, 14), green)
	add("TenderRim", v(8.8, 0.4, 18), v(0, 8.1, 14), BRASS)
	add("TenderTop", v(8, 0.4, 17.2), v(0, 8.2, 14), DARK)
	add("Coal", v(7, 1.7, 9), v(0, 9.1, 9.9), BLACK, BACK, "WedgePart")
	bogie(add, round, 8.4, 2.4, 3.2, 3.2, 2, "TenderTruck")
	bogie(add, round, 18, 2.4, 3.2, 3.2)
	add("Coupler", v(1.2, 1, 1.4), v(0, 2.6, 23.3), BLACK)
	lamps(add, "TailLight", TAIL, 3.4, 4.6, 22.86, 0.7, 0.7)
	shines(model)
	return model
end
local function coach(): any
	local model, add, round = newCar("Middle")
	local sill, top, paint, inside = 6.5, 9.7, look(116, 34, 38), look(128, 86, 52)
	add("Floor", v(9.8, 0.8, 34), v(0, FLOOR - 0.4, 0), look(74, 52, 38))
	bogie(add, round, -12.4, 2.4, 3.8, FLOOR - 0.6)
	bogie(add, round, 12.4, 2.4, 3.8, FLOOR - 0.6)
	add("TrussRod", v(7, 0.24, 13), v(0, 1.7, 0), BLACK)
	sides(add, {
		wide = 9.8, from = -14.4, to = 14.4, floor = FLOOR, sill = sill, top = top, doors = { 11 }, door = 3.4, paint = paint, doorPaint = look(142, 52, 50),
		blind = { false, true }, post = 4, postWide = 1.1, swing = 100,
	})
	add("Header", v(9.8, 1, 28.8), v(0, top + 0.5, 0), look(222, 196, 140))
	roof(add, DARK, 10.2, top + 1, 0.8, -17, 17, 2.2)
	add("Clerestory", v(5, 0.8, 30), v(0, top + 2.2, 0), look(222, 196, 140))
	add("ClerestoryRoof", v(5.8, 0.3, 31), v(0, top + 2.75, 0), DARK)
	for _, e in { -1, 1 } do
		add("End", v(9.8, top - FLOOR, 0.3), v(0, (top + FLOOR) / 2, e * 14.25), paint)
		add("Railing", v(9, 2.6, 0.2), v(0, FLOOR + 1.3, e * 16.8), BLACK)
		add("EndDoor", v(2.8, 5.6, 0.4), v(0, FLOOR + 2.8, e * 14.3), look(142, 52, 50))
	end
	couplers(add, 18, 2.4, 1.4)
	lamps(add, "TailLight", TAIL, 4.2, 5, 16.95, 0.7, 0.7)
	local list = {}
	for _, z in { -12, -8.6, -5.2, -1.8, 1.6, 5, 7.8 } do
		table.insert(list, { -3.6, z, 0 })
		table.insert(list, { 3.6, z, 0 })
	end
	seats(add, FLOOR, inside, list)
	return model
end
TRAINS["Steam Train"] = {
	attributes = { OneWay = true },
	make = function(): { any }
		return { steamEngine(), coach() }
	end,
}

-- Puts the train of that name that comes with the plugin in the folder, if it isn't there; returns its Model.
function TrainModels.example(name: string, set: any): any
	local folder = TrainModels.folder(set)
	local there = folder and folder:FindFirstChild(name)
	if there and there:IsA("Model") then
		return there
	end
	local train = TRAINS[name]
	if not train then
		error(string.format("There's no train named '%s' in ServerStorage > %s, nor among those that come with Road Builder.", name,
			if folder then folder.Name else set.TrainModelsFolder), 0)
	end
	local model: any = Instance.new("Model")
	model.Name = name
	model:SetAttribute(EXAMPLE, true)
	for what, value in train.attributes or {} do
		model:SetAttribute(what, value)
	end
	-- (one behind the other, coupled, as they'd stand on the track)
	local at = 0
	for _, car in train.make() do
		local middle, size = TrainModels.outline(car)
		car:PivotTo(CFrame.new(0, 0, at + size.Z / 2 - middle.Z))
		at += size.Z + GAP
		car.Parent = model
	end
	model:SetAttribute("Fits", TrainModels.tightest(model))
	model.Parent = TrainModels.folder(set, true)
	return model
end

--------------------------------------------------------------------------------
-- The user's own
--------------------------------------------------------------------------------

-- The room a car takes up, seen from its pivot: where the middle of that is, and its size (of what can be seen of it, without what reaches out to the next
-- car; if nothing can, of all).
function TrainModels.outline(car: any, from: any?): (any, any)
	local pivot = from or car:GetPivot()
	for _, seen in { true, false } do
		local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
		for _, d in car:GetDescendants() do
			if d:IsA("BasePart") and (not seen or (d.Transparency < 1 and not JOINS[plain(d.Name)])) then
				for i = 0, 7 do
					local corner = pivot:PointToObjectSpace(d.CFrame * (d.Size * v(i % 2 - 0.5, i // 2 % 2 - 0.5, i // 4 - 0.5)))
					lo, hi = lo:Min(corner), hi:Max(corner)
				end
			end
		end
		if lo.X < math.huge then
			return (lo + hi) / 2, hi - lo
		end
	end
	return Vector3.zero, Vector3.zero
end

-- What a car has of what counts, by names: { bogies, doors (doorways), seats, heads, tails, floor (how high over its lowest part; nil: nothing says) }.
local function found(car: any): any
	local has: any = { bogies = 0, doors = 0, seats = 0, heads = 0, tails = 0 }
	local pivot = car:GetPivot()
	local middle, size = TrainModels.outline(car)
	local spans: { [string]: { { number } } } = { doorleft = {}, doorright = {} }
	for _, d in car:GetDescendants() do
		local name = plain(d.Name)
		local thing = d:IsA("BasePart") or d:IsA("Model")
		local inside = d.Parent ~= car and plain(d.Parent.Name) == name
		if d:IsA("Seat") then
			has.seats += 1
		elseif thing and name == "bogie" and not inside then
			has.bogies += 1
		elseif thing and spans[name] and not inside then
			local at, s = d:GetPivot(), if d:IsA("Model") then d:GetExtentsSize() else d.Size
			at = pivot:PointToObjectSpace(at.Position)
			table.insert(spans[name], { at.Z - math.min(s.X + s.Z, 6) / 2, at.Z + math.min(s.X + s.Z, 6) / 2 })
		elseif thing and name == "headlight" then
			has.heads += 1
		elseif thing and name == "taillight" then
			has.tails += 1
		elseif d:IsA("BasePart") and name == "floor" then
			has.floor = math.max(has.floor or -math.huge, pivot:PointToObjectSpace(d.Position).Y + d.Size.Y / 2 - middle.Y + size.Y / 2)
		end
	end
	for _, list in spans do
		table.sort(list, function(a, b)
			return a[1] < b[1]
		end)
		local reach = -math.huge
		for _, span in list do
			has.doors += if span[1] > reach + 0.3 then 1 else 0
			reach = math.max(reach, span[2])
		end
	end
	return has
end

--------------------------------------------------------------------------------
-- How tight a bend a train fits
--------------------------------------------------------------------------------

-- What of a car matters where it meets the next: how long it is, where its two bogies are (from its middle, back), and what's at each of its ends, seen
-- from above: { reach (to either side), from, to (along it), low, high }.
local function endsOf(car: any): any
	local middle, size = TrainModels.outline(car)
	local frame = car:GetPivot() * CFrame.new(middle)
	local its: any = { long = size.Z, front = -0.35 * size.Z, rear = 0.35 * size.Z, parts = {} }
	local bogies: { number } = {}
	for _, d in car:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 and not JOINS[plain(d.Name)] then
			local cf, h = frame:ToObjectSpace(d.CFrame), d.Size / 2
			local function half(axis: string): number
				return math.abs(cf.XVector[axis]) * h.X + math.abs(cf.YVector[axis]) * h.Y + math.abs(cf.ZVector[axis]) * h.Z
			end
			local p, x, y, z = cf.Position, half("X"), half("Y"), half("Z")
			if size.Z / 2 - math.abs(p.Z) - z < 5 and math.max(x, y, z) > 0.5 then
				table.insert(its.parts, { reach = math.abs(p.X) + x, from = p.Z - z, to = p.Z + z, low = p.Y - y - middle.Y, high = p.Y + y - middle.Y })
			end
			if plain(d.Name) == "bogie" or plain(d.Parent.Name) == "bogie" then
				table.insert(bogies, p.Z)
			end
		end
	end
	table.sort(bogies)
	if #bogies >= 2 and bogies[#bogies] - bogies[1] >= 0.25 * size.Z then
		its.front, its.rear = bogies[1], bogies[#bogies]
	end
	return its
end
-- The same car turned round.
local function turned(its: any): any
	local parts = {}
	for i, p in its.parts do
		parts[i] = { reach = p.reach, from = -p.to, to = -p.from, low = p.low, high = p.high }
	end
	return { long = its.long, front = -its.rear, rear = -its.front, parts = parts }
end
-- Whether two cars, one `gap` studs behind the other, reach into one another in a bend of radius R (more than a hair).
local function touch(a: any, b: any, gap: number, R: number): boolean
	-- (a car whose front end is `at` studs behind along the bend: where its middle is, and which way it looks)
	local function placed(its: any, at: number): any
		local function on(s: number): (number, number)
			return R * math.cos(s / R), R * math.sin(s / R)
		end
		local x0, y0 = on(-at - its.long / 2 - its.front)
		local x1, y1 = on(-at - its.long / 2 - its.rear)
		local long = math.sqrt((x0 - x1) ^ 2 + (y0 - y1) ^ 2)
		local lx, ly, z = (x0 - x1) / long, (y0 - y1) / long, (its.front + its.rear) / 2
		return { x = (x0 + x1) / 2 + lx * z, y = (y0 + y1) / 2 + ly * z, lx = lx, ly = ly }
	end
	local A, B = placed(a, 0), placed(b, a.long + gap)
	for _, p in a.parts do
		for _, q in if p.to > a.long / 2 - 5 then b.parts else {} do
			if q.from > 5 - b.long / 2 or p.low > q.high or q.low > p.high then
				continue
			end
			-- (two boxes seen from above, apart along one of their own directions or not)
			local pz, qz = (p.from + p.to) / 2, (q.from + q.to) / 2
			local dx, dy = B.x - B.lx * qz - A.x + A.lx * pz, B.y - B.ly * qz - A.y + A.ly * pz
			local apart = false
			for _, u in { { A.lx, A.ly }, { -A.ly, A.lx }, { B.lx, B.ly }, { -B.ly, B.lx } } do
				local function reach(F: any, one: any): number
					return math.abs(F.lx * u[1] + F.ly * u[2]) * (one.to - one.from) / 2 + math.abs(-F.ly * u[1] + F.lx * u[2]) * one.reach
				end
				apart = apart or math.abs(dx * u[1] + dy * u[2]) >= reach(A, p) + reach(B, q) - 0.05
			end
			if not apart then
				return true
			end
		end
	end
	return false
end

-- The radius of the tightest bend a train's cars go round without reaching into one another, in studs.
function TrainModels.tightest(model: any): number
	local by: { [string]: any }, middles: { any } = {}, {}
	for _, d in model:GetChildren() do
		if d:IsA("Model") then
			by[d.Name] = endsOf(d)
			if plain(d.Name) == "middle" then
				table.insert(middles, by[d.Name])
			end
		end
	end
	if not by.Front then
		by.Front = endsOf(model)
	end
	-- (every two that may come one after the other: see makeUp in RunBodies)
	local row: { any } = { by.Front, table.unpack(middles) }
	table.insert(row, middles[1])
	table.insert(row, if by.Rear then by.Rear elseif model:GetAttribute("OneWay") == true and middles[1] then nil else turned(by.Front))
	local gap = tonumber(model:GetAttribute("Coupling")) or GAP
	local low, high = 10, 1000
	while high - low > 1 do
		local R, any = (low + high) / 2, false
		for i = 2, #row do
			any = any or (if by.Link then touch(row[i - 1], by.Link, gap, R) or touch(by.Link, row[i], gap, R) else touch(row[i - 1], row[i], gap, R))
		end
		if any then
			low = R
		else
			high = R
		end
	end
	return math.ceil(high)
end

-- The radius of the sharpest bend on the tracks (of trams, or of trains) that paths have been laid along (see TrainPaths); nil: they're all straight, or
-- there are no paths.
function TrainModels.sharpest(tram: boolean): number?
	local least = math.huge
	for _, top in workspace:GetChildren() do
		for _, piece in if top:GetAttribute(Config.TRAINS.MARKS.PATHS) ~= nil then top:GetChildren() else {} do
			local at: { any }, text = {}, piece:GetAttribute("Points")
			for x, z in string.gmatch(if type(text) == "string" and (piece:GetAttribute("Kind") == "Tram") == tram then text else "",
				"([%-%d%.]+),[%-%d%.]+,([%-%d%.]+),[%-%d%.]+") do
				table.insert(at, v(tonumber(x) :: any, 0, tonumber(z) :: any))
			end
			-- (how far it turns within 16 studs about each of its points)
			local function on(i: number, dir: number): any
				local left, p = 8, at[i]
				while at[i + dir] do
					local step = at[i + dir] - at[i]
					if step.Magnitude >= left then
						return p + step.Unit * left
					end
					left, i, p = left - step.Magnitude, i + dir, at[i + dir]
				end
				return nil
			end
			for i = 2, #at - 1 do
				local a, b = on(i, -1), on(i, 1)
				if a and b then
					local u, w = (at[i] - a), (b - at[i])
					local angle = if u.Magnitude > 0.1 and w.Magnitude > 0.1 then math.acos(math.clamp(u.Unit:Dot(w.Unit), -1, 1)) else 0
					least = if angle > 0.01 then math.min(least, 8 / angle) else least
				end
			end
		end
	end
	return if least < math.huge then math.round(least) else nil
end

-- The tightest bend a train in the folder fits (its attribute Fits, or found out now), and, if there's a sharper one on the tracks, a sentence that says so.
function TrainModels.fits(model: any): (number, string?)
	local fits = tonumber(model:GetAttribute("Fits")) or TrainModels.tightest(model)
	local sharpest = TrainModels.sharpest(TrainModels.isTram(model))
	-- (what's a hair too tight nobody sees)
	return fits, if sharpest and sharpest < 0.9 * fits then string.format("The sharpest bend on your tracks has a radius of %d studs: %s goes round it, but its cars "
		.. "reach into one another a little there (they need %d).", sharpest, model.Name, fits) else nil
end

--------------------------------------------------------------------------------
-- Taking them in
--------------------------------------------------------------------------------

-- An error, if what's selected is something Road Builder built, part of that, or has some of it in it: that's no train.
local function refuse(d: any)
	local own, at = nil :: any, d
	while at and at ~= game do
		own = if at:GetAttribute("RoadBuilderId") then at else own
		at = at.Parent
	end
	for _, inside in if d:IsA("Model") and d ~= workspace then d:GetDescendants() else {} do
		own = own or (if inside:GetAttribute("RoadBuilderId") then inside else nil)
	end
	if own then
		error(string.format("'%s' is something Road Builder built, so it can't be a train: select a model of a train, or of each of its cars.", own.Name), 0)
	end
end

local function hasParts(model: any): boolean
	return model:FindFirstChildWhichIsA("BasePart", true) ~= nil
end
-- How far a car reaches along direction `axis`: from, to.
local function reach(car: any, axis: any): (number, number)
	local low, high = math.huge, -math.huge
	for _, d in car:GetDescendants() do
		if d:IsA("BasePart") then
			local cf, s = d.CFrame, d.Size
			local half = math.abs(cf.XVector:Dot(axis)) * s.X / 2 + math.abs(cf.YVector:Dot(axis)) * s.Y / 2 + math.abs(cf.ZVector:Dot(axis)) * s.Z / 2
			low, high = math.min(low, d.Position:Dot(axis) - half), math.max(high, d.Position:Dot(axis) + half)
		end
	end
	return low, high
end
-- Which way a car's front looks: its pivot, set upright. A pivot that lies on its side (as imported meshes have it), or looks out of the car's long
-- side, says little: then along the car, and `why` says so.
local function frontOf(car: any): (any, string?)
	local pivot, why = car:GetPivot(), nil :: string?
	local ahead = pivot.LookVector
	if pivot.UpVector.Y < 0.8 then
		ahead = if math.abs(ahead.Y) > 0.8 then -pivot.UpVector else ahead
		ahead = v(ahead.X, 0, ahead.Z)
		ahead = if ahead.Magnitude > 0.1 then ahead.Unit else -Vector3.zAxis
		pivot = CFrame.fromMatrix(pivot.Position, ahead:Cross(Vector3.yAxis), Vector3.yAxis, -ahead)
	end
	local _, size = TrainModels.outline(car, pivot)
	if size.X > 1.25 * size.Z and size.X > 8 then
		pivot *= CFrame.Angles(0, -math.pi / 2, 0)
		why = string.format("%s's pivot looks out of its side, so which end is its front is a guess. Does it drive backwards? Press Turn It Round", car.Name)
	end
	return pivot, why
end

-- What can say which end of a train is its front, the surest first: how that's said, and how it is that it's at the other end.
local SIGNS = {
	{ "head", "Its front is where its headlights are", "Its headlights are at its back" },
	{ "chimney", "Its front is where its chimney is", "Its chimney is at its back" },
	{ "seat", "Its front is where its driver looks", "Its driver looks out of its back" },
	{ "cab", "Its front is where its cab is", "Its cab is at its back" },
	{ "engine", "Its front is where its engine is", "Its engine is at its back" },
	{ "tail", "Its front is where its tail lights aren't", "Its tail lights are at its front" },
}
-- Which of those a part is, by its name or that of a Model it's in; nil: none. (RunBodies goes by the same names.)
local function signOf(part: any, car: any): string?
	local d = part
	while d and d ~= car do
		local name = plain(d.Name)
		local function has(...: string): boolean
			for _, word in { ... } do
				if string.find(name, word) then
					return true
				end
			end
			return false
		end
		if has("light", "lamp") then
			if has("head", "front") then
				return "head"
			elseif has("tail", "rear", "brake") then
				return "tail"
			end
		elseif has("chimney", "smokestack", "smokebox", "funnel", "cowcatcher") then
			return "chimney"
		elseif has("windshield", "windscreen", "driver", "^nose", "^cab", "cab$") and not has("^cabin$", "^cabin[^t]", "^cable", "wheel") then
			return if part:IsA("Seat") then "seat" else "cab"
		elseif has("^rear") then
			return "tail"
		end
		d = d.Parent
	end
	return if part:IsA("VehicleSeat") then "seat" else nil
end
-- Which end of a train its front is at, by what's in it. cars: as they stand, one behind the other, or one alone; ahead: the way it looks by its pivot. Returns 1 (that end), -1 (the other)
-- or 0 (nothing says so clearly: there's as much of it at either end), and which of SIGNS says so.
local function frontBy(cars: { any }, ahead: any): (number, any)
	local low, high = math.huge, -math.huge
	for _, car in cars do
		local from, to = reach(car, ahead)
		low, high = math.min(low, from), math.max(high, to)
	end
	local count: { [string]: { [number]: number } } = {}
	local function add(what: string, at: number, least: number)
		count[what] = count[what] or { [1] = 0, [-1] = 0 }
		if math.abs(at) > least then
			count[what][if at > 0 then 1 else -1] += 1
		end
	end
	-- (how far on a place is: -1: at the rear end, 1: at the front)
	local function along(p: any): number
		return (p:Dot(ahead) * 2 - low - high) / math.max(high - low, 1e-6)
	end
	local boiler = false
	for _, car in cars do
		for _, d in car:GetDescendants() do
			local what = if d:IsA("BasePart") then signOf(d, car) else nil
			boiler = boiler or what == "chimney" or string.find(plain(d.Name), "boiler") ~= nil
			local looks = if what == "seat" then d.CFrame.LookVector:Dot(ahead) else 0
			if what then
				add(what, if math.abs(looks) > 0.7 then looks else along(d.Position), 0.15)
			end
		end
		local name = plain(car.Name)
		if #cars > 1 and (string.find(name, "engine") or string.find(name, "loco")) then
			local from, to = reach(car, ahead)
			add("engine", along(ahead * ((from + to) / 2)), 0.15)
		end
	end
	for _, sign in SIGNS do
		local its = count[sign[1]]
		-- (a steam engine's cab is at its back)
		if its and not (sign[1] == "cab" and boiler) then
			local on, back = its[1], its[-1]
			if sign[1] == "tail" then
				on, back = back, on
			end
			if on > 3 * back then
				return 1, sign
			elseif back > 3 * on then
				return -1, sign
			end
		end
	end
	return 0, nil
end

-- The cars a model is made of: those in it, if one is named Front, or if it has no parts of its own and what's in it are Models that each could be a car and
-- stand one behind the other; else itself, one car.
local function carsIn(model: any): { any }
	local inside: { any } = {}
	local named = false
	for _, d in model:GetDescendants() do
		if (d:IsA("BasePart") or d:IsA("Model")) and d:FindFirstAncestorWhichIsA("Model") == model then
			if d:IsA("Model") and hasParts(d) then
				table.insert(inside, d)
				named = named or d.Name == "Front"
			elseif d:IsA("BasePart") and not named and not model:FindFirstChild("Front") then
				return { model }
			end
		end
	end
	if named then
		local cars: { any } = {}
		for turn = 1, 3 do
			for _, d in inside do
				if (d.Name == "Front" and 1 or d.Name == "Rear" and 3 or 2) == turn then
					table.insert(cars, d)
				end
			end
		end
		return cars
	elseif #inside < 2 then
		return { model }
	end
	local ahead = frontOf(inside[1]).LookVector
	local spans: { { number } } = {}
	for i, d in inside do
		local low, high = reach(d, ahead)
		local bottom, top = reach(d, Vector3.yAxis)
		if high - low < 8 or top - bottom < 4 then
			return { model } -- (a bogie, say, or a roof)
		end
		for _, other in spans do
			if math.min(high, other[2]) - math.max(low, other[1]) > 0.25 * math.min(high - low, other[2] - other[1]) then
				return { model }
			end
		end
		spans[i] = { low, high }
	end
	return inside
end
-- Cars in the order they're coupled in: as they stand, the one furthest ahead first, and how far apart they are (nil: not as if they were coupled); as they
-- were given, if they don't stand one behind the other.
local function inOrder(cars: { any }): ({ any }, number?)
	local ahead = frontOf(cars[1]).LookVector
	local spans: { any } = {}
	for i, car in cars do
		local low, high = reach(car, ahead)
		for _, other in spans do
			if math.min(high, other.high) - math.max(low, other.low) > 0.25 * math.min(high - low, other.high - other.low) then
				return cars
			end
		end
		spans[i] = { car = car, low = low, high = high }
	end
	table.sort(spans, function(a, b)
		return a.low > b.low
	end)
	local sorted, apart, most = {}, 0, 0
	for i, span in spans do
		sorted[i] = span.car
		if i > 1 then
			-- (between what counts of the two)
			local front, before = frontOf(spans[i - 1].car), frontOf(span.car)
			local a, sizeA = TrainModels.outline(spans[i - 1].car, front)
			local b, sizeB = TrainModels.outline(span.car, before)
			local gap = math.abs(((front * a) - (before * b)):Dot(ahead)) - (sizeA.Z + sizeB.Z) / 2
			apart += gap / (#spans - 1)
			most = math.max(most, math.abs(gap - 2.5))
		end
	end
	return sorted, if #spans > 1 and most < 5.5 then math.round(apart * 10) / 10 else nil
end

-- A car whose front is at its other end from now on slides and swings its doors the other way, as it's seen from that.
local function turnDoors(car: any)
	for _, d in car:GetDescendants() do
		for _, name in { "Slide", "Swing" } do
			local by = d:GetAttribute(name)
			if type(by) == "number" then
				d:SetAttribute(name, -by)
			elseif typeof(by) == "Vector3" then
				d:SetAttribute(name, v(-by.X, by.Y, -by.Z))
			end
		end
	end
end
-- Turns a train in the folder round: what was its back is its front now. All its cars look the other way, and the last comes first (not of one without a Rear: its Front is its first car
-- whichever way it looks). Returns what was done, to be said.
function TrainModels.turn(model: any): string
	local front, rear, all = model:FindFirstChild("Front"), nil :: any, {} :: { any }
	for _, d in if front and front:IsA("Model") then model:GetChildren() else {} do
		if d:IsA("Model") and hasParts(d) then
			table.insert(all, d)
			rear = if plain(d.Name) == "rear" then d else rear
		end
	end
	if #all == 0 then
		front, all = model, { model } -- (one car, put there by hand)
	end
	for _, car in all do
		local main = car.PrimaryPart
		if main then
			main.PivotOffset *= BACK
		else
			car.WorldPivot *= BACK
		end
		turnDoors(car)
	end
	if rear then
		front.Name, rear.Name = "Rear", "Front"
		front = rear
		-- (those between are used in the order they're in: taken out and put back the other way round)
		for i = #all, 1, -1 do
			all[i].Parent = nil
		end
		for i = #all, 1, -1 do
			all[i].Parent = model
		end
	end
	if model:GetAttribute("Fits") ~= nil then
		model:SetAttribute("Fits", TrainModels.tightest(model))
	end
	local says, sign = frontBy({ front }, front:GetPivot().LookVector)
	return string.format("Turned '%s' round: what was its back is its front now%s.%s", model.Name, if rear then ", and its last car comes first" else "",
		if says < 0 then " " .. sign[3] .. ": if that's wrong, press it again." else "")
end

local function counted(n: number, one: string): string
	return string.format("%d %s%s", n, one, if n == 1 then "" else "s")
end
-- (52 studs, 11.2 studs)
local function measure(n: number): string
	return string.format("%g", math.round(n * 10) / 10)
end
-- Whether a train is a tram: as its attribute Tram says, or its name.
function TrainModels.isTram(model: any): boolean
	local says, name = model:GetAttribute("Tram"), string.lower(model.Name)
	return if type(says) == "boolean" then says else string.find(name, "tram") ~= nil or string.find(name, "streetcar") ~= nil
end

-- What a train in the folder is, to be said: its cars, how long they are, what they have, and what about it needs changing.
function TrainModels.described(model: any, set: any): string
	local cars, short, long, wide, high = 0, math.huge, 0, 0, 0
	local has: any = { bogies = 0, doors = 0, seats = 0, heads = 0, tails = 0 }
	local own, floor = 0, nil :: number?
	for _, car in carsIn(model) do
		local _, size = TrainModels.outline(car)
		cars += 1
		short, long, wide, high = math.min(short, size.Z), math.max(long, size.Z), math.max(wide, size.X), math.max(high, size.Y)
		local its = found(car)
		for what, n in has do
			has[what] = n + its[what]
		end
		own += if its.bogies == 2 then 1 else 0
		floor = floor or its.floor
	end
	local tram = TrainModels.isTram(model)
	local gauge = tonumber(if tram then set.TramGauge else set.TrackGauge) or 5
	local text = counted(cars, "car") .. (if long - short < 0.5 then string.format(" of %s studs, ", measure(long))
		else string.format(", %s to %s studs long, ", measure(short), measure(long)))
	text ..= (if own == cars then "2 bogies each, " elseif own > 0 then string.format("2 bogies on %d of them, ", own) else "no bogies (it rides as if on two, near its ends), ")
		.. counted(has.doors, "door") .. ", " .. counted(has.seats, "seat") .. "."
	local most = (if tram then 1.84 else 2.1) * gauge
	if wide > most + 0.05 then
		text ..= string.format(" It's %s wide: wider than platforms leave room for (%s).", measure(wide), measure(most))
	end
	if high > 14.5 then
		text ..= string.format(" It's %s high: tunnels, wires and signals leave room for 14.5.", measure(high))
	end
	local level = if tram then set.TramStopHeight else set.StationHeight
	if floor and has.doors > 0 and type(level) == "number" and math.abs(floor - level) > 1 then
		text ..= string.format(" Its floor is %s over the rails, platforms are %s.", measure(floor), measure(level))
	end
	if has.doors == 0 or has.heads == 0 or has.tails == 0 then
		local lacks = {}
		for _, one in { { has.doors, "DoorLeft and DoorRight" }, { has.heads, "Headlight" }, { has.tails, "TailLight" } } :: { any } do
			table.insert(lacks, if one[1] == 0 then one[2] else nil)
		end
		text ..= " To have them open or light up, name its parts " .. table.concat(lacks, ", ") .. "."
	end
	return text
end

-- Puts copies of the Models among `models` in the folder, as trains: a Model with cars in it is one; those that are a car each make one together, in the order
-- they stand in, named as the first. (One that's in there already stays the only one of it; one of the same name, taken in before, goes.) Returns how
-- many, and what was found in them, to be said.
function TrainModels.use(models: { any }, set: any): (number, string)
	local trains: { any }, loose: { any }, empty, seen = {}, {}, nil :: string?, {} :: { [any]: boolean }
	for _, d in models do
		refuse(d)
		-- (a part stands for what it's part of)
		local model = d
		while model and not (model:IsA("Model") and model ~= workspace) do
			model = model.Parent
		end
		if d:IsA("BasePart") then
			while model and model:FindFirstAncestorWhichIsA("Model") and model:FindFirstAncestorWhichIsA("Model") ~= workspace do
				model = model:FindFirstAncestorWhichIsA("Model")
			end
		end
		if model and not seen[model] then
			seen[model] = true
			if not hasParts(model) then
				empty = model.Name
			else
				local cars = carsIn(model)
				if #cars > 1 or cars[1] ~= model then
					table.insert(trains, { name = model.Name, cars = cars, of = model })
				else
					table.insert(loose, model)
				end
			end
		end
	end
	if #loose > 0 then
		table.insert(trains, { name = loose[1].Name, cars = loose, of = if #loose == 1 then loose[1] else nil })
	end
	if #trains == 0 then
		error(if empty then "There are no parts in " .. empty .. ", so it can't be a train."
			else "Select the models of your train's cars first (each a Model, its pivot's front the car's front), or one Model with all of them in it.", 0)
	end
	local folder = TrainModels.folder(set, true)
	local said: { string } = {}
	for _, train in trains do
		if train.of and train.of:IsDescendantOf(folder) then
			table.insert(said, string.format("'%s' is among your trains already: %s", train.name, TrainModels.described(train.of, set)))
			continue
		end
		-- (which end is its front: as its first car's pivot has it, unless what's in it clearly says the other)
		local cars, named, ahead = train.cars, train.cars[1].Name == "Front", frontOf(train.cars[1]).LookVector
		local row, apart = inOrder(cars)
		local stand = row ~= cars -- (one behind the other)
		local says, sign = frontBy(if stand and not named then row else { cars[1] }, ahead)
		local how = if sign then sign[2] else nil
		if says == 0 and named and stand and #row > 1 and row[#row] == cars[1] then
			says, how = -1, "Its front is where the car named Front is"
		end
		if says < 0 then
			ahead = -ahead
			if stand then
				local other = {}
				for i = #row, 1, -1 do
					table.insert(other, row[i])
				end
				row = other
			end
		end
		if named then
			apart = nil
		else
			cars = row
		end
		local made: any = Instance.new("Model")
		for name, value in if train.of then train.of:GetAttributes() else {} do
			made:SetAttribute(name, value)
		end
		made:SetAttribute(EXAMPLE, nil)
		if apart and math.abs(apart - GAP) > 0.25 and made:GetAttribute("Coupling") == nil then
			made:SetAttribute("Coupling", apart) -- (as they stand)
		end
		local notes: { string }, guessed = {}, false
		for i, car in cars do
			local copy: any = car:Clone()
			if not copy then
				made:Destroy()
				error(car.Name .. " can't be copied: its Archivable is turned off.", 0)
			end
			local front, why = frontOf(car)
			if front.LookVector:Dot(ahead) < -0.5 then
				front *= BACK -- (the last one's cab looks back, say: all their fronts are to be the train's)
			end
			if car:GetPivot().LookVector:Dot(front.LookVector) < -0.5 then
				turnDoors(copy)
			end
			guessed = guessed or why ~= nil
			table.insert(notes, if says == 0 then why else nil)
			local middle, size = TrainModels.outline(car, front)
			if size.Z < 4 then
				made:Destroy()
				error(string.format("%s is only %s studs long: that's no train car.", car.Name, measure(size.Z)), 0)
			end
			copy.PrimaryPart = nil
			copy.WorldPivot = front * CFrame.new(middle.X, middle.Y - size.Y / 2, middle.Z)
			copy.Name = if i == 1 then "Front" elseif i == #cars then "Rear" elseif i == 2 then "Middle" else "Middle" .. i - 1
			copy.Parent = made
		end
		if says < 0 or (guessed and says > 0) then
			table.insert(notes, how)
		end
		local name, n = train.name, 1
		local there = folder:FindFirstChild(name)
		while there and there:GetAttribute(EXAMPLE) do
			n += 1
			name = train.name .. " " .. n
			there = folder:FindFirstChild(name)
		end
		if there then
			there:Destroy()
		end
		made.Name = name
		made:SetAttribute("Fits", TrainModels.tightest(made))
		made.Parent = folder
		local _, tight = TrainModels.fits(made)
		table.insert(said, string.format("Took in '%s'%s: %s%s%s", name, if there then " in place of the one there" else "", TrainModels.described(made, set),
			if tight then " " .. tight else "", if notes[1] then " " .. table.concat(notes, ". ") .. "." else ""))
	end
	return #trains, table.concat(said, " ")
end

return TrainModels
