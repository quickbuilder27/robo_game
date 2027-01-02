-- CFrame for tests. Lune 0.10's CFrame.lookAt is mirrored front to back, so use the textbook version.
local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function lookAt(from, to)
	local back = (from - to).Unit
	local right = Vector3.new(0, 1, 0):Cross(back).Unit
	local up = back:Cross(right)
	return CFrame.new(from.X, from.Y, from.Z, right.X, up.X, back.X, right.Y, up.Y, back.Y, right.Z, up.Z, back.Z)
end
for _, way in { Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), Vector3.new(0.6, 0, 0.8) } do
	assert((lookAt(Vector3.zero, way).LookVector - way).Magnitude < 1e-4, "test lookAt is wrong")
end
assert((CFrame.Angles(0, 0, math.rad(90)).RightVector - Vector3.new(0, 1, 0)).Magnitude < 1e-4, "test Angles is wrong")
return { new = CFrame.new, Angles = CFrame.Angles, lookAt = lookAt }
