--[[
	NoJoins: Intersections: where roads meet with none laid out (see RoadJoins' missed): said, and marked in the 3D view for a while.
]]

-- how long the marks stay (seconds), how big they are, and their color
local STAYS, SIZE, COLOR = 12, 12, Color3.fromRGB(255, 60, 40)

local NoJoins: any = {}

-- The marks there now, in CoreGui: in no place's files or undo steps, and seen through everything.
local marks: any = nil

-- A ring round each of these places, for a while, in place of the last ones.
local function show(missed: { any })
	if marks then
		marks:Destroy()
		marks = nil
	end
	if #missed == 0 then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name, folder.Archivable = "RoadBuilderNoIntersectionMarks", false
	for _, one in missed do
		local ring: any = Instance.new("CylinderHandleAdornment")
		ring.Archivable = false
		ring.Adornee = workspace.Terrain
		ring.AlwaysOnTop = true
		ring.ZIndex = 1
		ring.Color3 = COLOR
		ring.Transparency = 0.25
		ring.Radius, ring.InnerRadius, ring.Height = SIZE, SIZE - 2.5, 0.4
		ring.CFrame = CFrame.new(one.at + Vector3.new(0, 1, 0)) * CFrame.Angles(math.pi / 2, 0, 0)
		ring.Parent = folder
	end
	folder.Parent = game:GetService("CoreGui")
	marks = folder
	task.delay(STAYS, function()
		if marks == folder then
			folder:Destroy()
			marks = nil
		end
	end)
end

-- Those roads just built ({ stats }) have: each marked, and what's to be said of them, first in the status ("": none).
function NoJoins.tell(built: { any }): string
	local missed: { any } = {}
	for _, b in built do
		for _, one in b.stats.missed or {} do
			-- (both roads have it)
			local known = false
			for _, other in missed do
				known = known or (other.at - one.at).Magnitude < 1
			end
			if not known then
				table.insert(missed, one)
			end
		end
	end
	show(missed)
	if #missed == 0 then
		return ""
	end
	-- (the flattest first)
	table.sort(missed, function(a: any, b: any): boolean
		return a.angle < b.angle
	end)
	local one = missed[1]
	local flat = one.angle < one.least - 1e-6
	return string.format("No intersection where they %s at %d degrees%s: %s ", if one.cross then "cross" else "meet",
		if flat then math.floor(one.angle) else math.round(one.angle),
		if #missed > 1 then string.format(" (nor at %d other place%s)", #missed - 1, if #missed > 2 then "s" else "") else "",
		if flat
			then string.format("too shallow an angle for one (Min Intersection Angle, More > Path And Fine Tuning, is %.4g), so they overlap there. "
				.. "Have them meet more squarely.", one.least)
			else "one bends round beside the other, or ends, too close by, so they overlap there. Have them part sooner.")
end

return NoJoins
