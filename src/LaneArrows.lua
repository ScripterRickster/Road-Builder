--[[
	LaneArrows: Lane Arrows On Points: on the bars that placed points show as (see PlacedPoints), an arrow in the middle of every
	lane, pointing the way its traffic will go once the road is built: which lanes there are (road, ramp), and what a bar takes to
	show them (update).
]]

local Config = require(script.Parent.Config)
local Lanes = require(script.Parent.Lanes)
local Mirror = require(script.Parent.Mirror)
local PieceTemplates = require(script.Parent.PieceTemplates)
local Sources = require(script.Parent.Sources)

local S = Config.S
local laneLayout = Lanes.laneLayout
local barrierWidths = PieceTemplates.barrierWidths
local assetUri = Sources.assetUri

-- The built-in image (in every Studio): a white arrow pointing up, tinted near black.
local BUILT_IN = "rbxasset://textures/ui/Backpack/ScrollUpArrow.png"
local INK = Color3.fromRGB(20, 20, 20)
local WHITE = Color3.new(1, 1, 1)
-- how long an arrow is at the most, of its bar's depth, and how wide, of its lane's width
local LONG, WIDE = 0.9, 0.6
-- pixels to a stud, fewer on a bar that would take more than this many along it
local PIXELS, MOST_PIXELS = 50, 4000
-- a point's attribute: the color its bar had before arrows turned it white
local COLOR_ATTR = "RoadPointColor"

-- (TRANSPARENCY: how see-through a bar with arrows on it is)
local LaneArrows = { NAME = "LaneArrows", TRANSPARENCY = 0.2 }

-- Whether placed points show arrows, while the panel builds `kind` (see BuildKinds.of): turned on, for points shown as bars, and not for
-- a railway track, a tram line or stops, which have no lanes.
function LaneArrows.on(kind: any): boolean
	return S.PointArrows == true and S.PointMarker == "Road Width" and not (kind.track or kind.tram or kind.stopAt)
end

-- The lanes of a road built with the panel's settings (see Lanes.list), laid out as roadContext does; nil for a Model Template road.
function LaneArrows.road(): { any }?
	if S.Style ~= "Generated" then
		return nil
	end
	-- (a Custom barrier with none chosen yet: as if there were no barriers)
	local ok, edge, median = pcall(barrierWidths)
	return Lanes.list(laneLayout(if ok then edge else nil, if ok then median else nil), Mirror.hand(S))
end

-- A ramp's: Ramp Lanes side by side about its middle, all running the way it's placed, each laneW wide (that of the highway it joins;
-- none yet: as the panel would build one).
function LaneArrows.ramp(laneW: number?): { any }
	local n = math.clamp(math.round(S.RampLanes), 1, 6)
	local w = laneW or laneLayout().laneW
	local list = table.create(n)
	for k = 1, n do
		list[k] = { x = (k - (n + 1) / 2) * w, dir = 1, width = w }
	end
	return list
end

-- The arrows on a bar `size` big: marks = { { x (out to the bar's right), ahead (pointing to its front, or back), width (the lane's) } }.
-- On a Top face a gui's right is the part's front, and its down the part's right: lanes lie down it, and an image pointing up is turned a
-- quarter right to point to the front.
local function draw(size: any, marks: { any }, shows: string): any
	local gui = Instance.new("SurfaceGui")
	gui.Name = LaneArrows.NAME
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = math.min(PIXELS, MOST_PIXELS / math.max(size.X, size.Z))
	gui.LightInfluence = 0
	gui.Active = false
	gui:SetAttribute("Shows", shows)
	-- (an image of your own in its own colors)
	local own = S.ArrowTexture ~= ""
	for i, m in marks do
		local arrow = Instance.new("ImageLabel")
		arrow.Name = "Lane" .. i
		arrow.BackgroundTransparency = 1
		arrow.AnchorPoint = Vector2.new(0.5, 0.5)
		arrow.Position = UDim2.fromScale(0.5, 0.5 + m.x / size.X)
		-- (as it is before it's turned: its width across the lane, its height along the road; the image as big as fits, its shape kept)
		arrow.Size = UDim2.fromScale(WIDE * m.width / size.Z, LONG * size.Z / size.X)
		arrow.Rotation = if m.ahead then 90 else -90
		arrow.ScaleType = Enum.ScaleType.Fit
		arrow.Image = if own then assetUri(S.ArrowTexture) else BUILT_IN
		arrow.ImageColor3 = if own then WHITE else INK
		arrow.Selectable = false
		arrow.Parent = gui
	end
	return gui
end

-- Adds to `changes` (see pointUpdates) what bar p, `size` big by then, takes to show `lanes` (nil: none, looking as it did before it had
-- any); nothing where it shows them already. side: 1 where its front faces the way those lanes were listed for, -1 where it faces back.
function LaneArrows.update(changes: { any }, p: any, size: any, lanes: { any }?, side: number)
	local gui, was = p:FindFirstChild(LaneArrows.NAME), p:GetAttribute(COLOR_ATTR)
	if not lanes then
		if gui or was then
			table.insert(changes, function()
				if gui then
					gui.Parent = nil
				end
				if was then
					p.Color = was
					p:SetAttribute(COLOR_ATTR, nil)
				end
			end)
		end
		return
	end
	-- (from the bar's left, whichever way it faces; and all that in short, kept with the gui to tell whether it still shows it)
	local n = #lanes
	local marks, key = table.create(n), { string.format("%.6gx%.6g", size.X, size.Z), S.ArrowTexture }
	for i = 1, n do
		local lane = lanes[if side > 0 then i else n + 1 - i]
		local m = { x = side * lane.x, ahead = side * lane.dir > 0, width = lane.width }
		marks[i] = m
		table.insert(key, string.format("%.6g%s%.6g", m.x, if m.ahead then "^" else "v", m.width))
	end
	local shows = table.concat(key, " ")
	if not gui or gui:GetAttribute("Shows") ~= shows then
		table.insert(changes, function()
			if gui then
				gui.Parent = nil
			end
			draw(size, marks, shows).Parent = p
		end)
	end
	if not was or p.Color ~= WHITE then
		table.insert(changes, function()
			p:SetAttribute(COLOR_ATTR, was or p.Color)
			p.Color = WHITE
		end)
	end
end

return LaneArrows
