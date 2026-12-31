--[[
	CityCredit: Who drew the map a city was made from. OpenStreetMap's map is free to use, for games too, as long as they say so (its licence, the ODbL).
	So with each city made from it goes, into the city's own folder: a note (About This Map), and a script that shows one small line at the bottom right
	of every player's screen while the game runs. Deleting the city takes both along. There's no setting to leave them out; whoever deletes them by
	hand is told on the Import City tab, where Put It Back puts them back (missing, put). None of this records an undo step: whoever calls it does.
	Studio asks before it lets a plugin write scripts (Script Injection); refused() says whether it doesn't, before anything's built.
]]

local CityCredit: any = {}

CityCredit.LINE = "\u{A9} OpenStreetMap contributors"
CityCredit.LICENCE = "openstreetmap.org/copyright"
CityCredit.NOTE, CityCredit.SCRIPT = "About This Map", "MapCredit"
-- (on a city's folder: it's made from that map)
local MARK = "OpenStreetMap"

CityCredit.SOURCE = [==[
-- Shows who drew the map this city was made from, small, at the bottom right of every player's screen. Road Builder put it here with the city, and it
-- goes when the city goes. The map (OpenStreetMap) is free to use, for games too, as long as they say so: openstreetmap.org/copyright
-- You may change how it looks, or where on the screen it is, below. Please leave its words.

local TEXT = "\u{A9} OpenStreetMap contributors"
local CORNER = Vector2.new(1, 1) -- (0, 0: top left; 1, 1: bottom right)
local TEXT_SIZE = 12

local screens = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
local over, shown = false, 0

local function show()
	-- (once, however many cities there are)
	if over or screens:FindFirstChild("MapCredit") then
		return
	end
	shown = os.clock()
	local gui = Instance.new("ScreenGui")
	gui.Name = "MapCredit"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	local label = Instance.new("TextLabel")
	label.Name = "Line"
	label.AnchorPoint = CORNER
	label.Position = UDim2.new(CORNER.X, 6 - 12 * CORNER.X, CORNER.Y, 4 - 8 * CORNER.Y)
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.SourceSans
	label.TextSize = TEXT_SIZE
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.5
	label.Text = TEXT
	label.Parent = gui
	gui.Parent = screens
end

show()
local again = screens.ChildRemoved:Connect(function(gui)
	if gui.Name == "MapCredit" then
		-- (a game that clears its screens gets it back at once; one that takes it away each time, not again and again without end)
		task.delay(if os.clock() - shown < 1 then 5 else 0, show)
	end
end)
-- (the city gone while the game runs)
local function gone()
	if again.Connected then
		over = true
		again:Disconnect()
		local gui = screens:FindFirstChild("MapCredit")
		if gui then
			gui:Destroy()
		end
	end
end
script.Destroying:Connect(gone)
script.AncestryChanged:Connect(function()
	if not script:IsDescendantOf(game) then
		gone()
	end
end)
]==]

-- What's in the note. date: how old the map is, as it says itself (nil: it doesn't).
local function about(date: any): string
	local day = if type(date) == "string" then string.match(date, "^%d%d%d%d%-%d%d%-%d%d") else nil
	return string.format("%s. The streets of this city were made from OpenStreetMap, a map of the world drawn by volunteers%s. It's free to use under the "
		.. "Open Database License: %s. If you share this place or this city, leave this note and the script beside it in: the script shows players the line "
		.. "the map's makers ask for.", CityCredit.LINE, if day then " (as it was on " .. day .. ")" else "", CityCredit.LICENCE)
end

-- Why no script can be put in the place: Studio doesn't let the plugin write any; nil: it does.
function CityCredit.refused(): string?
	local try: any = Instance.new("Script")
	local ok = pcall(function()
		try.Source = "-- "
	end)
	try:Destroy()
	return if ok then nil else "Studio didn't let Road Builder write a script. A city needs a small one, which shows players who drew the map: allow Script "
		.. "Injection for Road Builder (Plugins tab > Manage Plugins), then press the button again."
end

-- Puts the note and the script in a city's folder, in place of any there. Returns why it couldn't, if it couldn't.
function CityCredit.put(folder: any, date: any): string?
	local why = CityCredit.refused()
	if why then
		return why
	end
	for _, name in { CityCredit.NOTE, CityCredit.SCRIPT } do
		local was = folder:FindFirstChild(name)
		while was do
			was:Destroy()
			was = folder:FindFirstChild(name)
		end
	end
	local note: any = Instance.new("StringValue")
	note.Name, note.Value = CityCredit.NOTE, about(date)
	note.Parent = folder
	local made: any = Instance.new("Script")
	made.Name, made.RunContext = CityCredit.SCRIPT, Enum.RunContext.Client
	made.Source = CityCredit.SOURCE
	made.Parent = folder
	folder:SetAttribute(MARK, true)
	return nil
end

-- Whether a city's folder should have them, and one of them is gone.
function CityCredit.missing(folder: any): boolean
	return folder:GetAttribute(MARK) == true and not (folder:FindFirstChild(CityCredit.NOTE) and folder:FindFirstChild(CityCredit.SCRIPT))
end

return CityCredit
