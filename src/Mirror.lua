--[[
	Mirror: Drive On: Left (right-hand drive). A network whose traffic keeps left is built as the mirror image of one
	whose traffic keeps right: what it's built from mirrored across the world's x = 0 plane, built as ever, and what's
	built mirrored back (see Network.buildNetwork). The settings saying which side of a road something stands on (SIDES)
	are swapped for the mirrored build, so they stay where they were placed (a right sidewalk on the right); what traffic
	decides mirrors: which side it keeps to, which turns cross it, the way round a roundabout. A part's mirror image is
	its reflection turned so it looks the same: a block, wedge or cylinder is its own mirror image across its X axis (a
	mesh with sides to it comes out turned instead). Templates of your own (template roads, custom bridges) are mirrored
	before they're built too, so they come out as you made them.
]]

local Config = require(script.Parent.Config)

local Mirror = {
	-- (true while a network is built mirrored)
	active = false,
}

-- Runs fn(...) mirrored (or, not on, as traffic keeps right); returns its results. (What else runs in a frame a build gives
-- Studio isn't: see Config.aside.)
function Mirror.building(on: boolean, fn: any, ...: any): ...any
	local before = Mirror.active
	Mirror.active = on
	return Config.during(function()
		Mirror.active = before
	end, fn, ...)
end
table.insert(Config.aside, function(): () -> ()
	local before = Mirror.active
	Mirror.active = false
	return function()
		Mirror.active = before
	end
end)

-- The settings that say which side of a road something is on, swapped in its mirror image. (Turn lanes are kept per
-- junction, see Network's mirrorTurns.)
Mirror.SIDES = {
	{ "LeftSidewalk", "RightSidewalk" },
	{ "LeftBarrier", "RightBarrier" },
	{ "LeftShoulder", "RightShoulder" },
	{ "LeftBikeLane", "RightBikeLane" },
	{ "LeftBikeDirection", "RightBikeDirection" },
	{ "LeftParking", "RightParking" },
	{ "LeftTransitLane", "RightTransitLane" },
	{ "LeftHOVLane", "RightHOVLane" },
}
-- The settings whose value is a side ("Left" or "Right", or that and what's on it), the other in its mirror image: a tunnel's
-- raised walkways' sides, a gallery's open side (see Tunnels), the sides a road's manholes and storm drains are on (see Street).
Mirror.SIDE_VALUES = { "WalkwaySides", "GalleryOpenSide", "ManholePlace", "DrainSides" }

-- Whether settings `set` build for traffic keeping left.
function Mirror.left(set: any): boolean
	return type(set) == "table" and set.DriveOn == "Left"
end

-- The side `set`'s traffic keeps to, as a sign: 1 (right) or -1 (left).
function Mirror.hand(set: any): number
	return if Mirror.left(set) then -1 else 1
end

-- A point's (or a direction's) mirror image across x = 0.
function Mirror.point(v: Vector3): Vector3
	return Vector3.new(-v.X, v.Y, v.Z)
end

-- A frame's mirror image across x = 0 (or, as a frame within another, across that one's x = 0), turned so its own X
-- axis is flipped back: a proper turn, showing a part symmetric across its X axis as its reflection would.
function Mirror.cframe(cf: CFrame): CFrame
	local p, x, y, z = cf.Position, cf.XVector, cf.YVector, cf.ZVector
	return CFrame.fromMatrix(Vector3.new(-p.X, p.Y, p.Z), Vector3.new(x.X, -x.Y, -x.Z), Vector3.new(-y.X, y.Y, y.Z),
		Vector3.new(-z.X, z.Y, z.Z))
end

-- A copy of settings `set` with the sides things are on swapped (see SIDES, SIDE_VALUES).
function Mirror.swapped(set: any): any
	local s = table.clone(set)
	for _, pair in Mirror.SIDES do
		s[pair[1]], s[pair[2]] = set[pair[2]], set[pair[1]]
	end
	for _, k in Mirror.SIDE_VALUES do
		local v = set[k]
		if type(v) == "string" and string.match(v, "^Left") then
			s[k] = "Right" .. string.sub(v, 5)
		elseif type(v) == "string" and string.match(v, "^Right") then
			s[k] = "Left" .. string.sub(v, 6)
		end
	end
	return s
end

-- Mirrors what's in root (and root) in place, across the plane x = 0 of frame (the world's if none): every part,
-- its attachments and joints, every Model's pivot, and the lift a piece of road keeps (see Config.LIFT_ATTRIBUTE).
function Mirror.tree(root: Instance, frame: CFrame?)
	local function cf(c: CFrame): CFrame
		return if frame then frame * Mirror.cframe(frame:ToObjectSpace(c)) else Mirror.cframe(c)
	end
	local function vec(v: Vector3): Vector3
		return if frame then frame:VectorToWorldSpace(Mirror.point(frame:VectorToObjectSpace(v))) else Mirror.point(v)
	end
	local list = root:GetDescendants()
	table.insert(list, root)
	local models = {}
	for _, d in list do
		if d:IsA("BasePart") then
			d.CFrame = cf(d.CFrame)
			if d.PivotOffset ~= CFrame.identity then
				d.PivotOffset = Mirror.cframe(d.PivotOffset)
			end
			local lift = d:GetAttribute(Config.LIFT_ATTRIBUTE)
			if typeof(lift) == "Vector3" then
				d:SetAttribute(Config.LIFT_ATTRIBUTE, vec(lift))
			end
		elseif d:IsA("Attachment") then
			d.CFrame = Mirror.cframe(d.CFrame)
		elseif d:IsA("JointInstance") then
			d.C0, d.C1 = Mirror.cframe(d.C0), Mirror.cframe(d.C1)
		elseif d:IsA("UIGradient") then
			-- (a gradient across a part's face slants the other way in its mirror image: the part is turned, not reflected)
			d.Rotation = -d.Rotation
		elseif d:IsA("Model") then
			table.insert(models, d)
		end
	end
	-- (a Model with a primary part pivots on it, mirrored already)
	for _, m in models do
		if not m.PrimaryPart then
			m.WorldPivot = cf(m.WorldPivot)
		end
	end
end

-- A copy of inst (a template of your own) mirrored across the plane x = 0 of frame (its pivot staying where it is),
-- to be built mirrored and so mirrored back as it was made; nil if it can't be copied (Archivable off).
function Mirror.across(inst: Instance, frame: CFrame): Instance?
	local copy: any = inst:Clone()
	if not copy then
		return nil
	end
	local pivot = if copy:IsA("Model") then copy:GetPivot() else nil
	if pivot then
		copy.PrimaryPart = nil
	end
	Mirror.tree(copy, frame)
	if pivot then
		copy.WorldPivot = pivot
	end
	return copy
end

-- workspace:Raycast as the world is seen while building mirrored (what it finds mirrored back into it).
function Mirror.raycast(origin: Vector3, direction: Vector3, params: RaycastParams?): any
	if not Mirror.active then
		return workspace:Raycast(origin, direction, params)
	end
	local hit = workspace:Raycast(Mirror.point(origin), Mirror.point(direction), params)
	if not hit then
		return nil
	end
	return {
		Instance = hit.Instance,
		Position = Mirror.point(hit.Position),
		Normal = Mirror.point(hit.Normal),
		Material = hit.Material,
		Distance = hit.Distance,
	}
end

return Mirror
