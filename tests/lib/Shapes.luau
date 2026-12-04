--!nocheck
-- Point layouts for scenarios.

local DataTypes = require("../mock/DataTypes")
local Vector3 = DataTypes.Vector3

local Shapes = {}

function Shapes.V(x, y, z)
	return Vector3.new(x, y, z)
end

-- n points round a circle (counterclockwise seen from above), starting on +X
function Shapes.circle(center, radius, n, y)
	local pts = {}
	for i = 0, n - 1 do
		local a = i / n * 2 * math.pi
		table.insert(pts, center + Vector3.new(math.cos(a) * radius, y or 0, -math.sin(a) * radius))
	end
	return pts
end

-- points offset by (dx, dy, dz)
function Shapes.shift(points, dx, dy, dz)
	local out = {}
	for i, p in points do
		out[i] = p + Vector3.new(dx or 0, dy or 0, dz or 0)
	end
	return out
end

return Shapes
