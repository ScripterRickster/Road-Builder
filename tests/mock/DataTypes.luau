--!nocheck
--[[
	Roblox datatypes for the mock engine: Vector3, Vector2, CFrame, Color3, UDim, UDim2, Rect, Ray, NumberRange,
	NumberSequence, ColorSequence (and keypoints), Content, DockWidgetPluginGuiInfo, RaycastParams, BrickColor (minimal).

	As in Roblox they are immutable, and Vector3 / Vector2 / CFrame / Color3 hold 32-bit floats (rounded through
	Luau's native vector type), so arithmetic matches the engine's precision. Each metatable has __type (see typeOf).
]]

local DataTypes = {}

local sqrt, abs, sin, cos, acos, atan2, floor, ceil, huge = math.sqrt, math.abs, math.sin, math.cos, math.acos,
	math.atan2, math.floor, math.ceil, math.huge
local freeze, vcreate = table.freeze, vector.create

local function f32(x: number): number
	return vcreate(x, 0, 0).x
end
DataTypes.f32 = f32

local function num(x, what)
	if x == nil then
		return 0
	end
	if type(x) ~= "number" then
		local n = tonumber(x)
		if n == nil then
			error(string.format("invalid argument #%s (number expected, got %s)", what or "?", type(x)), 3)
		end
		return n
	end
	return x
end

local function fmt(x: number): string
	-- (as Roblox prints datatypes: shortest form that reads back as the same float)
	if x ~= x then
		return "nan"
	elseif x == huge then
		return "inf"
	elseif x == -huge then
		return "-inf"
	end
	local s = string.format("%.7g", x)
	if tonumber(s) ~= x then
		s = string.format("%.9g", x)
	end
	return s
end

--------------------------------------------------------------------------------
-- Vector3
--------------------------------------------------------------------------------

local V3 = { __type = "Vector3" }
local V3methods = {}
local function newV3(x: number, y: number, z: number)
	local v = vcreate(x, y, z)
	return freeze(setmetatable({ X = v.x, Y = v.y, Z = v.z }, V3))
end
DataTypes.newV3 = newV3
local function isV3(v)
	return getmetatable(v) == V3
end

V3.__index = function(v, k)
	if k == "Magnitude" or k == "magnitude" then
		return f32(sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z))
	elseif k == "Unit" or k == "unit" then
		local m = sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		return newV3(v.X / m, v.Y / m, v.Z / m)
	elseif k == "x" then
		return v.X
	elseif k == "y" then
		return v.Y
	elseif k == "z" then
		return v.Z
	end
	local m = V3methods[k]
	if m then
		return m
	end
	error(string.format("%s is not a valid member of Vector3", tostring(k)), 2)
end
V3.__newindex = function(_, k)
	error(string.format("%s cannot be assigned to", tostring(k)), 2)
end
V3.__add = function(a, b)
	if not (isV3(a) and isV3(b)) then
		error("attempt to perform arithmetic (add) on Vector3 and " .. DataTypes.typeOf(if isV3(a) then b else a), 2)
	end
	return newV3(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V3.__sub = function(a, b)
	if not (isV3(a) and isV3(b)) then
		error("attempt to perform arithmetic (sub) on Vector3 and " .. DataTypes.typeOf(if isV3(a) then b else a), 2)
	end
	return newV3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V3.__mul = function(a, b)
	if type(a) == "number" then
		return newV3(a * b.X, a * b.Y, a * b.Z)
	elseif type(b) == "number" then
		return newV3(a.X * b, a.Y * b, a.Z * b)
	elseif isV3(a) and isV3(b) then
		return newV3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
	end
	error("attempt to perform arithmetic (mul) on Vector3 and " .. DataTypes.typeOf(if isV3(a) then b else a), 2)
end
V3.__div = function(a, b)
	if type(b) == "number" then
		return newV3(a.X / b, a.Y / b, a.Z / b)
	elseif type(a) == "number" then
		return newV3(a / b.X, a / b.Y, a / b.Z)
	elseif isV3(a) and isV3(b) then
		return newV3(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
	end
	error("attempt to perform arithmetic (div) on Vector3", 2)
end
V3.__idiv = function(a, b)
	if type(b) == "number" then
		return newV3(floor(a.X / b), floor(a.Y / b), floor(a.Z / b))
	end
	return newV3(floor(a.X / b.X), floor(a.Y / b.Y), floor(a.Z / b.Z))
end
V3.__unm = function(a)
	return newV3(-a.X, -a.Y, -a.Z)
end
V3.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
V3.__tostring = function(v)
	return fmt(v.X) .. ", " .. fmt(v.Y) .. ", " .. fmt(v.Z)
end

function V3methods.Dot(a, b)
	return f32(a.X * b.X + a.Y * b.Y + a.Z * b.Z)
end
function V3methods.Cross(a, b)
	return newV3(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X)
end
function V3methods.Lerp(a, b, t)
	return newV3(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t, a.Z + (b.Z - a.Z) * t)
end
V3methods.lerp = V3methods.Lerp
function V3methods.Min(a, ...)
	local x, y, z = a.X, a.Y, a.Z
	for _, b in { ... } do
		x, y, z = math.min(x, b.X), math.min(y, b.Y), math.min(z, b.Z)
	end
	return newV3(x, y, z)
end
function V3methods.Max(a, ...)
	local x, y, z = a.X, a.Y, a.Z
	for _, b in { ... } do
		x, y, z = math.max(x, b.X), math.max(y, b.Y), math.max(z, b.Z)
	end
	return newV3(x, y, z)
end
function V3methods.Abs(a)
	return newV3(abs(a.X), abs(a.Y), abs(a.Z))
end
function V3methods.Floor(a)
	return newV3(floor(a.X), floor(a.Y), floor(a.Z))
end
function V3methods.Ceil(a)
	return newV3(ceil(a.X), ceil(a.Y), ceil(a.Z))
end
function V3methods.Sign(a)
	return newV3(math.sign(a.X), math.sign(a.Y), math.sign(a.Z))
end
function V3methods.FuzzyEq(a, b, eps)
	eps = eps or 1e-5
	return abs(a.X - b.X) <= eps and abs(a.Y - b.Y) <= eps and abs(a.Z - b.Z) <= eps
end
function V3methods.Angle(a, b, axis)
	local d = (a.X * b.X + a.Y * b.Y + a.Z * b.Z)
	local cx, cy, cz = a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X
	local angle = atan2(sqrt(cx * cx + cy * cy + cz * cz), d)
	if axis and (cx * axis.X + cy * axis.Y + cz * axis.Z) < 0 then
		angle = -angle
	end
	return angle
end

local Vector3 = {}
function Vector3.new(x, y, z)
	return newV3(num(x, 1), num(y, 2), num(z, 3))
end
Vector3.zero = newV3(0, 0, 0)
Vector3.one = newV3(1, 1, 1)
Vector3.xAxis = newV3(1, 0, 0)
Vector3.yAxis = newV3(0, 1, 0)
Vector3.zAxis = newV3(0, 0, 1)
function Vector3.FromNormalId(n)
	local name = n.Name
	if name == "Right" then
		return Vector3.xAxis
	elseif name == "Left" then
		return -Vector3.xAxis
	elseif name == "Top" then
		return Vector3.yAxis
	elseif name == "Bottom" then
		return -Vector3.yAxis
	elseif name == "Back" then
		return Vector3.zAxis
	end
	return -Vector3.zAxis
end
DataTypes.Vector3 = freeze(Vector3)

--------------------------------------------------------------------------------
-- Vector2
--------------------------------------------------------------------------------

local V2 = { __type = "Vector2" }
local V2methods = {}
local function newV2(x: number, y: number)
	local v = vcreate(x, y, 0)
	return freeze(setmetatable({ X = v.x, Y = v.y }, V2))
end
local function isV2(v)
	return getmetatable(v) == V2
end
V2.__index = function(v, k)
	if k == "Magnitude" or k == "magnitude" then
		return f32(sqrt(v.X * v.X + v.Y * v.Y))
	elseif k == "Unit" or k == "unit" then
		local m = sqrt(v.X * v.X + v.Y * v.Y)
		return newV2(v.X / m, v.Y / m)
	elseif k == "x" then
		return v.X
	elseif k == "y" then
		return v.Y
	end
	local m = V2methods[k]
	if m then
		return m
	end
	error(string.format("%s is not a valid member of Vector2", tostring(k)), 2)
end
V2.__newindex = V3.__newindex
V2.__add = function(a, b)
	return newV2(a.X + b.X, a.Y + b.Y)
end
V2.__sub = function(a, b)
	return newV2(a.X - b.X, a.Y - b.Y)
end
V2.__mul = function(a, b)
	if type(a) == "number" then
		return newV2(a * b.X, a * b.Y)
	elseif type(b) == "number" then
		return newV2(a.X * b, a.Y * b)
	end
	return newV2(a.X * b.X, a.Y * b.Y)
end
V2.__div = function(a, b)
	if type(b) == "number" then
		return newV2(a.X / b, a.Y / b)
	end
	return newV2(a.X / b.X, a.Y / b.Y)
end
V2.__unm = function(a)
	return newV2(-a.X, -a.Y)
end
V2.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y
end
V2.__tostring = function(v)
	return fmt(v.X) .. ", " .. fmt(v.Y)
end
function V2methods.Dot(a, b)
	return f32(a.X * b.X + a.Y * b.Y)
end
function V2methods.Cross(a, b)
	return f32(a.X * b.Y - a.Y * b.X)
end
function V2methods.Lerp(a, b, t)
	return newV2(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t)
end
function V2methods.Min(a, b)
	return newV2(math.min(a.X, b.X), math.min(a.Y, b.Y))
end
function V2methods.Max(a, b)
	return newV2(math.max(a.X, b.X), math.max(a.Y, b.Y))
end
function V2methods.Abs(a)
	return newV2(abs(a.X), abs(a.Y))
end
function V2methods.Floor(a)
	return newV2(floor(a.X), floor(a.Y))
end
function V2methods.Ceil(a)
	return newV2(ceil(a.X), ceil(a.Y))
end
function V2methods.FuzzyEq(a, b, eps)
	eps = eps or 1e-5
	return abs(a.X - b.X) <= eps and abs(a.Y - b.Y) <= eps
end

local Vector2 = {}
function Vector2.new(x, y)
	return newV2(num(x, 1), num(y, 2))
end
Vector2.zero = newV2(0, 0)
Vector2.one = newV2(1, 1)
Vector2.xAxis = newV2(1, 0)
Vector2.yAxis = newV2(0, 1)
DataTypes.Vector2 = freeze(Vector2)
DataTypes.isV2 = isV2

--------------------------------------------------------------------------------
-- CFrame: position and a row-major rotation matrix, as GetComponents gives them
--------------------------------------------------------------------------------

local CF = { __type = "CFrame" }
local CFmethods = {}
local function newCF(x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22)
	local p, a, b, c = vcreate(x, y, z), vcreate(r00, r01, r02), vcreate(r10, r11, r12), vcreate(r20, r21, r22)
	return freeze(setmetatable({ p.x, p.y, p.z, a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z }, CF))
end
DataTypes.newCF = newCF
local function isCF(v)
	return getmetatable(v) == CF
end

local function quatToMatrix(qx, qy, qz, qw)
	local m = sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
	qx, qy, qz, qw = qx / m, qy / m, qz / m, qw / m
	return 1 - 2 * (qy * qy + qz * qz), 2 * (qx * qy - qz * qw), 2 * (qx * qz + qy * qw),
		2 * (qx * qy + qz * qw), 1 - 2 * (qx * qx + qz * qz), 2 * (qy * qz - qx * qw),
		2 * (qx * qz - qy * qw), 2 * (qy * qz + qx * qw), 1 - 2 * (qx * qx + qy * qy)
end

local function matrixToQuat(c)
	local r00, r01, r02, r10, r11, r12, r20, r21, r22 = c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12]
	local trace = r00 + r11 + r22
	if trace > 0 then
		local s = sqrt(1 + trace) * 2
		return (r21 - r12) / s, (r02 - r20) / s, (r10 - r01) / s, 0.25 * s
	elseif r00 > r11 and r00 > r22 then
		local s = sqrt(1 + r00 - r11 - r22) * 2
		return 0.25 * s, (r01 + r10) / s, (r02 + r20) / s, (r21 - r12) / s
	elseif r11 > r22 then
		local s = sqrt(1 + r11 - r00 - r22) * 2
		return (r01 + r10) / s, 0.25 * s, (r12 + r21) / s, (r02 - r20) / s
	end
	local s = sqrt(1 + r22 - r00 - r11) * 2
	return (r02 + r20) / s, (r12 + r21) / s, 0.25 * s, (r10 - r01) / s
end

local function mulCF(a, b)
	local a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12 = a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9],
		a[10], a[11], a[12]
	local b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12 = b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9],
		b[10], b[11], b[12]
	return newCF(
		a4 * b1 + a5 * b2 + a6 * b3 + a1,
		a7 * b1 + a8 * b2 + a9 * b3 + a2,
		a10 * b1 + a11 * b2 + a12 * b3 + a3,
		a4 * b4 + a5 * b7 + a6 * b10,
		a4 * b5 + a5 * b8 + a6 * b11,
		a4 * b6 + a5 * b9 + a6 * b12,
		a7 * b4 + a8 * b7 + a9 * b10,
		a7 * b5 + a8 * b8 + a9 * b11,
		a7 * b6 + a8 * b9 + a9 * b12,
		a10 * b4 + a11 * b7 + a12 * b10,
		a10 * b5 + a11 * b8 + a12 * b11,
		a10 * b6 + a11 * b9 + a12 * b12
	)
end

local function invCF(c)
	-- (the general inverse, as Roblox's: a CFrame needn't be orthonormal)
	local r00, r01, r02, r10, r11, r12, r20, r21, r22 = c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12]
	local det = r00 * (r11 * r22 - r12 * r21) - r01 * (r10 * r22 - r12 * r20) + r02 * (r10 * r21 - r11 * r20)
	local i00 = (r11 * r22 - r12 * r21) / det
	local i01 = (r02 * r21 - r01 * r22) / det
	local i02 = (r01 * r12 - r02 * r11) / det
	local i10 = (r12 * r20 - r10 * r22) / det
	local i11 = (r00 * r22 - r02 * r20) / det
	local i12 = (r02 * r10 - r00 * r12) / det
	local i20 = (r10 * r21 - r11 * r20) / det
	local i21 = (r01 * r20 - r00 * r21) / det
	local i22 = (r00 * r11 - r01 * r10) / det
	local x, y, z = c[1], c[2], c[3]
	return newCF(
		-(i00 * x + i01 * y + i02 * z),
		-(i10 * x + i11 * y + i12 * z),
		-(i20 * x + i21 * y + i22 * z),
		i00, i01, i02, i10, i11, i12, i20, i21, i22
	)
end

local function pointTo(c, v)
	return newV3(c[4] * v.X + c[5] * v.Y + c[6] * v.Z + c[1], c[7] * v.X + c[8] * v.Y + c[9] * v.Z + c[2],
		c[10] * v.X + c[11] * v.Y + c[12] * v.Z + c[3])
end
local function vectorTo(c, v)
	return newV3(c[4] * v.X + c[5] * v.Y + c[6] * v.Z, c[7] * v.X + c[8] * v.Y + c[9] * v.Z,
		c[10] * v.X + c[11] * v.Y + c[12] * v.Z)
end
DataTypes.pointTo, DataTypes.vectorTo, DataTypes.mulCF, DataTypes.invCF = pointTo, vectorTo, mulCF, invCF

CF.__index = function(c, k)
	if k == "Position" or k == "p" then
		return newV3(c[1], c[2], c[3])
	elseif k == "X" or k == "x" then
		return c[1]
	elseif k == "Y" or k == "y" then
		return c[2]
	elseif k == "Z" or k == "z" then
		return c[3]
	elseif k == "LookVector" or k == "lookVector" then
		return newV3(-c[6], -c[9], -c[12])
	elseif k == "RightVector" or k == "rightVector" or k == "XVector" then
		return newV3(c[4], c[7], c[10])
	elseif k == "UpVector" or k == "upVector" or k == "YVector" then
		return newV3(c[5], c[8], c[11])
	elseif k == "ZVector" then
		return newV3(c[6], c[9], c[12])
	elseif k == "Rotation" then
		return newCF(0, 0, 0, c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12])
	end
	local m = CFmethods[k]
	if m then
		return m
	end
	error(string.format("%s is not a valid member of CFrame", tostring(k)), 2)
end
CF.__newindex = V3.__newindex
CF.__mul = function(a, b)
	if isCF(b) then
		return mulCF(a, b)
	elseif isV3(b) then
		return pointTo(a, b)
	end
	error("attempt to perform arithmetic (mul) on CFrame and " .. DataTypes.typeOf(b), 2)
end
CF.__add = function(a, b)
	if not (isCF(a) and isV3(b)) then
		error("attempt to perform arithmetic (add) on CFrame and " .. DataTypes.typeOf(b), 2)
	end
	return newCF(a[1] + b.X, a[2] + b.Y, a[3] + b.Z, a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12])
end
CF.__sub = function(a, b)
	if not (isCF(a) and isV3(b)) then
		error("attempt to perform arithmetic (sub) on CFrame and " .. DataTypes.typeOf(b), 2)
	end
	return newCF(a[1] - b.X, a[2] - b.Y, a[3] - b.Z, a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12])
end
CF.__eq = function(a, b)
	for i = 1, 12 do
		if a[i] ~= b[i] then
			return false
		end
	end
	return true
end
CF.__tostring = function(c)
	local t = table.create(12)
	for i = 1, 12 do
		t[i] = fmt(c[i])
	end
	return table.concat(t, ", ")
end

function CFmethods.Inverse(c)
	return invCF(c)
end
CFmethods.inverse = CFmethods.Inverse
function CFmethods.ToWorldSpace(c, ...)
	local out = {}
	for i, o in { ... } do
		out[i] = mulCF(c, o)
	end
	return table.unpack(out)
end
function CFmethods.ToObjectSpace(c, ...)
	local inv = invCF(c)
	local out = {}
	for i, o in { ... } do
		out[i] = mulCF(inv, o)
	end
	return table.unpack(out)
end
CFmethods.toObjectSpace = CFmethods.ToObjectSpace
CFmethods.toWorldSpace = CFmethods.ToWorldSpace
function CFmethods.PointToWorldSpace(c, ...)
	local out = {}
	for i, v in { ... } do
		out[i] = pointTo(c, v)
	end
	return table.unpack(out)
end
function CFmethods.PointToObjectSpace(c, ...)
	local inv = invCF(c)
	local out = {}
	for i, v in { ... } do
		out[i] = pointTo(inv, v)
	end
	return table.unpack(out)
end
function CFmethods.VectorToWorldSpace(c, ...)
	local out = {}
	for i, v in { ... } do
		out[i] = vectorTo(c, v)
	end
	return table.unpack(out)
end
function CFmethods.VectorToObjectSpace(c, ...)
	local inv = invCF(c)
	local out = {}
	for i, v in { ... } do
		out[i] = vectorTo(inv, v)
	end
	return table.unpack(out)
end
CFmethods.pointToObjectSpace = CFmethods.PointToObjectSpace
CFmethods.pointToWorldSpace = CFmethods.PointToWorldSpace
CFmethods.vectorToObjectSpace = CFmethods.VectorToObjectSpace
CFmethods.vectorToWorldSpace = CFmethods.VectorToWorldSpace
function CFmethods.GetComponents(c)
	return c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12]
end
CFmethods.components = CFmethods.GetComponents
function CFmethods.Lerp(a, b, t)
	local ax, ay, az, aw = matrixToQuat(a)
	local bx, by, bz, bw = matrixToQuat(b)
	local d = ax * bx + ay * by + az * bz + aw * bw
	if d < 0 then
		bx, by, bz, bw, d = -bx, -by, -bz, -bw, -d
	end
	local s0, s1
	if d > 0.9995 then
		s0, s1 = 1 - t, t
	else
		local theta = acos(d)
		local st = sin(theta)
		s0, s1 = sin((1 - t) * theta) / st, sin(t * theta) / st
	end
	local r00, r01, r02, r10, r11, r12, r20, r21, r22 =
		quatToMatrix(ax * s0 + bx * s1, ay * s0 + by * s1, az * s0 + bz * s1, aw * s0 + bw * s1)
	return newCF(a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, r00, r01, r02, r10,
		r11, r12, r20, r21, r22)
end
CFmethods.lerp = CFmethods.Lerp
function CFmethods.ToEulerAnglesXYZ(c)
	local r02 = math.clamp(c[6], -1, 1)
	local y = math.asin(r02)
	local x, z
	if abs(r02) < 0.9999999 then
		x = atan2(-c[9], c[12])
		z = atan2(-c[5], c[4])
	else
		x = atan2(c[11], c[8])
		z = 0
	end
	return x, y, z
end
CFmethods.toEulerAnglesXYZ = CFmethods.ToEulerAnglesXYZ
function CFmethods.ToEulerAnglesYXZ(c)
	local r12 = math.clamp(c[9], -1, 1)
	local x = math.asin(-r12)
	local y, z
	if abs(r12) < 0.9999999 then
		y = atan2(c[6], c[12])
		z = atan2(c[7], c[8])
	else
		y = atan2(-c[10], c[4])
		z = 0
	end
	return x, y, z
end
CFmethods.ToOrientation = CFmethods.ToEulerAnglesYXZ
function CFmethods.ToAxisAngle(c)
	local qx, qy, qz, qw = matrixToQuat(c)
	local angle = 2 * acos(math.clamp(qw, -1, 1))
	local s = sqrt(math.max(1 - qw * qw, 0))
	if s < 1e-9 then
		return Vector3.xAxis, 0
	end
	return newV3(qx / s, qy / s, qz / s), angle
end
function CFmethods.Orthonormalize(c)
	local x = newV3(c[4], c[7], c[10]).Unit
	local y0 = newV3(c[5], c[8], c[11])
	local z = V3methods.Cross(x, y0).Unit
	local y = V3methods.Cross(z, x)
	return newCF(c[1], c[2], c[3], x.X, y.X, z.X, x.Y, y.Y, z.Y, x.Z, y.Z, z.Z)
end
function CFmethods.FuzzyEq(a, b, eps)
	eps = eps or 1e-5
	for i = 1, 12 do
		if abs(a[i] - b[i]) > eps then
			return false
		end
	end
	return true
end

local function anglesXYZ(rx, ry, rz)
	local cx, sx, cy, sy, cz, sz = cos(rx), sin(rx), cos(ry), sin(ry), cos(rz), sin(rz)
	-- Rx * Ry * Rz
	return cy * cz, -cy * sz, sy,
		cx * sz + sx * sy * cz, cx * cz - sx * sy * sz, -sx * cy,
		sx * sz - cx * sy * cz, sx * cz + cx * sy * sz, cx * cy
end
local function anglesYXZ(rx, ry, rz)
	local cx, sx, cy, sy, cz, sz = cos(rx), sin(rx), cos(ry), sin(ry), cos(rz), sin(rz)
	-- Ry * Rx * Rz
	return cy * cz + sy * sx * sz, -cy * sz + sy * sx * cz, sy * cx,
		cx * sz, cx * cz, -sx,
		-sy * cz + cy * sx * sz, sy * sz + cy * sx * cz, cy * cx
end
DataTypes.anglesYXZ = anglesYXZ

local function lookAt(at, target, up)
	up = up or Vector3.yAxis
	local fx, fy, fz = target.X - at.X, target.Y - at.Y, target.Z - at.Z
	local fm = sqrt(fx * fx + fy * fy + fz * fz)
	if fm < 1e-12 then
		return newCF(at.X, at.Y, at.Z, 1, 0, 0, 0, 1, 0, 0, 0, 1)
	end
	-- back (z) = -look
	local zx, zy, zz = -fx / fm, -fy / fm, -fz / fm
	local xx, xy, xz = up.Y * zz - up.Z * zy, up.Z * zx - up.X * zz, up.X * zy - up.Y * zx
	local xm = sqrt(xx * xx + xy * xy + xz * xz)
	if xm < 1e-9 then
		-- (looking along up: any right vector square to it)
		xx, xy, xz = 0, 0, 1
		local d = xz * zz
		xx, xy, xz = xx - zx * d, xy - zy * d, xz - zz * d
		xm = sqrt(xx * xx + xy * xy + xz * xz)
		if xm < 1e-9 then
			xx, xy, xz, xm = 1, 0, 0, 1
		end
	end
	xx, xy, xz = xx / xm, xy / xm, xz / xm
	local yx, yy, yz = zy * xz - zz * xy, zz * xx - zx * xz, zx * xy - zy * xx
	return newCF(at.X, at.Y, at.Z, xx, yx, zx, xy, yy, zy, xz, yz, zz)
end

local CFrame = {}
function CFrame.new(...)
	local n = select("#", ...)
	local a, b, c = ...
	if n == 0 then
		return CFrame.identity
	elseif n == 1 then
		return newCF(a.X, a.Y, a.Z, 1, 0, 0, 0, 1, 0, 0, 0, 1)
	elseif n == 2 then
		return lookAt(a, b)
	elseif n == 3 then
		return newCF(num(a), num(b), num(c), 1, 0, 0, 0, 1, 0, 0, 0, 1)
	elseif n == 7 then
		local x, y, z, qx, qy, qz, qw = ...
		local r00, r01, r02, r10, r11, r12, r20, r21, r22 = quatToMatrix(qx, qy, qz, qw)
		return newCF(x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22)
	elseif n == 12 then
		local t = { ... }
		for i = 1, 12 do
			t[i] = num(t[i], i)
		end
		return newCF(table.unpack(t))
	end
	error("Invalid number of arguments: " .. n, 2)
end
CFrame.identity = newCF(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1)
function CFrame.lookAt(at, target, up)
	return lookAt(at, target, up)
end
function CFrame.fromMatrix(pos, vX, vY, vZ)
	if vZ == nil then
		vZ = V3methods.Cross(vX, vY).Unit
	end
	return newCF(pos.X, pos.Y, pos.Z, vX.X, vY.X, vZ.X, vX.Y, vY.Y, vZ.Y, vX.Z, vY.Z, vZ.Z)
end
function CFrame.Angles(rx, ry, rz)
	return newCF(0, 0, 0, anglesXYZ(num(rx), num(ry), num(rz)))
end
CFrame.fromEulerAnglesXYZ = CFrame.Angles
function CFrame.fromEulerAnglesYXZ(rx, ry, rz)
	return newCF(0, 0, 0, anglesYXZ(num(rx), num(ry), num(rz)))
end
CFrame.fromOrientation = CFrame.fromEulerAnglesYXZ
function CFrame.fromEulerAngles(rx, ry, rz, order)
	return CFrame.Angles(rx, ry, rz)
end
function CFrame.fromAxisAngle(axis, angle)
	local u = axis.Unit
	local s = sin(angle / 2)
	return newCF(0, 0, 0, quatToMatrix(u.X * s, u.Y * s, u.Z * s, cos(angle / 2)))
end
DataTypes.CFrame = freeze(CFrame)
DataTypes.isCF, DataTypes.isV3 = isCF, isV3

--------------------------------------------------------------------------------
-- Color3
--------------------------------------------------------------------------------

local C3 = { __type = "Color3" }
local C3methods = {}
local function newC3(r, g, b)
	local v = vcreate(r, g, b)
	return freeze(setmetatable({ R = v.x, G = v.y, B = v.z }, C3))
end
C3.__index = function(c, k)
	if k == "r" then
		return c.R
	elseif k == "g" then
		return c.G
	elseif k == "b" then
		return c.B
	end
	local m = C3methods[k]
	if m then
		return m
	end
	error(string.format("%s is not a valid member of Color3", tostring(k)), 2)
end
C3.__newindex = V3.__newindex
C3.__eq = function(a, b)
	return a.R == b.R and a.G == b.G and a.B == b.B
end
C3.__tostring = function(c)
	return fmt(c.R) .. ", " .. fmt(c.G) .. ", " .. fmt(c.B)
end
function C3methods.Lerp(a, b, t)
	return newC3(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end
function C3methods.ToHSV(c)
	local r, g, b = c.R, c.G, c.B
	local mx, mn = math.max(r, g, b), math.min(r, g, b)
	local d = mx - mn
	local h = 0
	if d > 0 then
		if mx == r then
			h = ((g - b) / d) % 6
		elseif mx == g then
			h = (b - r) / d + 2
		else
			h = (r - g) / d + 4
		end
		h /= 6
	end
	return h, if mx > 0 then d / mx else 0, mx
end
function C3methods.ToHex(c)
	return string.format("%02X%02X%02X", math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255))
end
local Color3 = {}
function Color3.new(r, g, b)
	return newC3(num(r), num(g), num(b))
end
function Color3.fromRGB(r, g, b)
	return newC3(num(r) / 255, num(g) / 255, num(b) / 255)
end
function Color3.fromHSV(h, s, v)
	h = (h % 1) * 6
	local i = floor(h)
	local f = h - i
	local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
	i %= 6
	if i == 0 then
		return newC3(v, t, p)
	elseif i == 1 then
		return newC3(q, v, p)
	elseif i == 2 then
		return newC3(p, v, t)
	elseif i == 3 then
		return newC3(p, q, v)
	elseif i == 4 then
		return newC3(t, p, v)
	end
	return newC3(v, p, q)
end
function Color3.fromHex(hex)
	hex = hex:gsub("^#", "")
	return Color3.fromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
end
DataTypes.Color3 = freeze(Color3)
DataTypes.newC3 = newC3

--------------------------------------------------------------------------------
-- UDim, UDim2, Rect
--------------------------------------------------------------------------------

local UD = { __type = "UDim" }
local function newUDim(s, o)
	return freeze(setmetatable({ Scale = f32(s), Offset = math.modf(o) }, UD))
end
UD.__index = function(_, k)
	error(string.format("%s is not a valid member of UDim", tostring(k)), 2)
end
UD.__newindex = V3.__newindex
UD.__eq = function(a, b)
	return a.Scale == b.Scale and a.Offset == b.Offset
end
UD.__add = function(a, b)
	return newUDim(a.Scale + b.Scale, a.Offset + b.Offset)
end
UD.__sub = function(a, b)
	return newUDim(a.Scale - b.Scale, a.Offset - b.Offset)
end
UD.__tostring = function(u)
	return fmt(u.Scale) .. ", " .. u.Offset
end
DataTypes.UDim = freeze({
	new = function(s, o)
		return newUDim(num(s), num(o))
	end,
})

local UD2 = { __type = "UDim2" }
local UD2methods = {}
local function newUDim2(xs, xo, ys, yo)
	return freeze(setmetatable({ X = newUDim(xs, xo), Y = newUDim(ys, yo) }, UD2))
end
UD2.__index = function(u, k)
	if k == "Width" then
		return u.X
	elseif k == "Height" then
		return u.Y
	end
	local m = UD2methods[k]
	if m then
		return m
	end
	error(string.format("%s is not a valid member of UDim2", tostring(k)), 2)
end
UD2.__newindex = V3.__newindex
UD2.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y
end
UD2.__add = function(a, b)
	return newUDim2(a.X.Scale + b.X.Scale, a.X.Offset + b.X.Offset, a.Y.Scale + b.Y.Scale, a.Y.Offset + b.Y.Offset)
end
UD2.__sub = function(a, b)
	return newUDim2(a.X.Scale - b.X.Scale, a.X.Offset - b.X.Offset, a.Y.Scale - b.Y.Scale, a.Y.Offset - b.Y.Offset)
end
UD2.__tostring = function(u)
	return "{" .. tostring(u.X) .. "}, {" .. tostring(u.Y) .. "}"
end
function UD2methods.Lerp(a, b, t)
	return newUDim2(a.X.Scale + (b.X.Scale - a.X.Scale) * t, a.X.Offset + (b.X.Offset - a.X.Offset) * t,
		a.Y.Scale + (b.Y.Scale - a.Y.Scale) * t, a.Y.Offset + (b.Y.Offset - a.Y.Offset) * t)
end
DataTypes.UDim2 = freeze({
	new = function(xs, xo, ys, yo)
		if getmetatable(xs) == UD then
			return newUDim2(xs.Scale, xs.Offset, xo.Scale, xo.Offset)
		end
		return newUDim2(num(xs), num(xo), num(ys), num(yo))
	end,
	fromScale = function(x, y)
		return newUDim2(num(x), 0, num(y), 0)
	end,
	fromOffset = function(x, y)
		return newUDim2(0, num(x), 0, num(y))
	end,
})

local RectMT = { __type = "Rect" }
RectMT.__index = function(r, k)
	if k == "Width" then
		return r.Max.X - r.Min.X
	elseif k == "Height" then
		return r.Max.Y - r.Min.Y
	end
	error(string.format("%s is not a valid member of Rect", tostring(k)), 2)
end
RectMT.__eq = function(a, b)
	return a.Min == b.Min and a.Max == b.Max
end
DataTypes.Rect = freeze({
	new = function(a, b, c, d)
		if isV2(a) then
			return freeze(setmetatable({ Min = a, Max = b }, RectMT))
		end
		return freeze(setmetatable({ Min = newV2(num(a), num(b)), Max = newV2(num(c), num(d)) }, RectMT))
	end,
})

--------------------------------------------------------------------------------
-- Ray, NumberRange, sequences, Content and other small types
--------------------------------------------------------------------------------

local RayMT = { __type = "Ray" }
RayMT.__index = function(r, k)
	if k == "Unit" then
		return DataTypes.Ray.new(r.Origin, r.Direction.Unit)
	elseif k == "ClosestPoint" then
		return function(self, p)
			local d = self.Direction.Unit
			local t = math.max(0, V3methods.Dot(p - self.Origin, d))
			return self.Origin + d * t
		end
	elseif k == "Distance" then
		return function(self, p)
			return (self:ClosestPoint(p) - p).Magnitude
		end
	end
	error(string.format("%s is not a valid member of Ray", tostring(k)), 2)
end
DataTypes.Ray = freeze({
	new = function(origin, direction)
		return freeze(setmetatable({ Origin = origin, Direction = direction }, RayMT))
	end,
})

local NR = { __type = "NumberRange" }
NR.__eq = function(a, b)
	return a.Min == b.Min and a.Max == b.Max
end
DataTypes.NumberRange = freeze({
	new = function(a, b)
		return freeze(setmetatable({ Min = f32(num(a)), Max = f32(num(if b == nil then a else b)) }, NR))
	end,
})

local NSK = { __type = "NumberSequenceKeypoint" }
local function newNSK(t, v, e)
	return freeze(setmetatable({ Time = f32(num(t)), Value = f32(num(v)), Envelope = f32(num(e)) }, NSK))
end
DataTypes.NumberSequenceKeypoint = freeze({ new = newNSK })
local NS = { __type = "NumberSequence" }
DataTypes.NumberSequence = freeze({
	new = function(a, b)
		local kps
		if type(a) == "table" and getmetatable(a) == nil then
			kps = a
		elseif b ~= nil then
			kps = { newNSK(0, a), newNSK(1, b) }
		else
			kps = { newNSK(0, a), newNSK(1, a) }
		end
		return freeze(setmetatable({ Keypoints = table.freeze(table.clone(kps)) }, NS))
	end,
})

local CSK = { __type = "ColorSequenceKeypoint" }
local function newCSK(t, c)
	return freeze(setmetatable({ Time = f32(num(t)), Value = c }, CSK))
end
DataTypes.ColorSequenceKeypoint = freeze({ new = newCSK })
local CS = { __type = "ColorSequence" }
DataTypes.ColorSequence = freeze({
	new = function(a, b)
		local kps
		if type(a) == "table" and getmetatable(a) == nil then
			kps = a
		elseif b ~= nil then
			kps = { newCSK(0, a), newCSK(1, b) }
		else
			kps = { newCSK(0, a), newCSK(1, a) }
		end
		return freeze(setmetatable({ Keypoints = table.freeze(table.clone(kps)) }, CS))
	end,
})

local ContentMT = { __type = "Content" }
ContentMT.__eq = function(a, b)
	return a.Uri == b.Uri and a.Object == b.Object
end
ContentMT.__tostring = function(c)
	return "Content(" .. tostring(c.Uri or c.Object or "None") .. ")"
end
local function newContent(uri, object)
	return freeze(setmetatable({ Uri = uri, Object = object, SourceType = if uri then "Uri" elseif object then "Object" else "None" }, ContentMT))
end
DataTypes.Content = freeze({
	fromUri = function(uri)
		assert(type(uri) == "string", "Content.fromUri expects a string")
		return newContent(uri, nil)
	end,
	fromObject = function(obj)
		return newContent(nil, obj)
	end,
	none = newContent(nil, nil),
})
DataTypes.isContent = function(v)
	return getmetatable(v) == ContentMT
end

local DockInfo = { __type = "DockWidgetPluginGuiInfo" }
DataTypes.DockWidgetPluginGuiInfo = freeze({
	new = function(state, enabled, override, floatX, floatY, minX, minY)
		return freeze(setmetatable({
			InitialDockState = state,
			InitialEnabled = enabled == true,
			InitialEnabledShouldOverrideRestore = override == true,
			FloatingXSize = floatX or 0,
			FloatingYSize = floatY or 0,
			MinWidth = minX or 0,
			MinHeight = minY or 0,
		}, DockInfo))
	end,
})

local RaycastParamsMT = { __type = "RaycastParams" }
RaycastParamsMT.__index = function(_, k)
	if k == "AddToFilter" then
		return function(self, x)
			local list = table.clone(rawget(self, "FilterDescendantsInstances") or {})
			if type(x) == "table" and getmetatable(x) == nil then
				for _, i in x do
					table.insert(list, i)
				end
			else
				table.insert(list, x)
			end
			rawset(self, "FilterDescendantsInstances", list)
		end
	end
	error(string.format("%s is not a valid member of RaycastParams", tostring(k)), 2)
end
RaycastParamsMT.__newindex = function(self, k, v)
	if k == "FilterType" or k == "FilterDescendantsInstances" or k == "IgnoreWater" or k == "CollisionGroup"
		or k == "RespectCanCollide" or k == "BruteForceAllSlow" then
		rawset(self, k, v)
		return
	end
	error(string.format("%s is not a valid member of RaycastParams", tostring(k)), 2)
end
function DataTypes.newRaycastParams(defaultFilterType)
	return setmetatable({
		FilterType = defaultFilterType,
		FilterDescendantsInstances = {},
		IgnoreWater = false,
		CollisionGroup = "Default",
		RespectCanCollide = false,
		BruteForceAllSlow = false,
	}, RaycastParamsMT)
end

local RaycastResultMT = { __type = "RaycastResult" }
function DataTypes.newRaycastResult(inst, position, normal, material, distance)
	return freeze(setmetatable({
		Instance = inst,
		Position = position,
		Normal = normal,
		Material = material,
		Distance = distance,
	}, RaycastResultMT))
end

--------------------------------------------------------------------------------
-- typeof / type as Roblox reports them
--------------------------------------------------------------------------------

function DataTypes.typeOf(v): string
	local t = type(v)
	if t == "table" then
		local mt = getmetatable(v)
		if type(mt) == "table" then
			local name = rawget(mt, "__type")
			if name then
				return name
			end
		end
	elseif t == "vector" then
		return "Vector3"
	end
	return t
end

-- what Roblox's type() says: Vector3 is the native vector type, every other engine value a userdata
function DataTypes.typeRaw(v): string
	local t = type(v)
	if t == "table" then
		local mt = getmetatable(v)
		if type(mt) == "table" and rawget(mt, "__type") then
			return if mt == V3 then "vector" else "userdata"
		end
	end
	return t
end

return DataTypes
