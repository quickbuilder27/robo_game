--!strict
-- Our dragon, built from simple shapes. Original design: no downloaded models, images or meshes.
-- `at` is the ground under the dragon; it faces at.LookVector.
local Config = require(script.Parent.Config)

local Dragon = {}

local CREAM = Color3.fromRGB(255, 245, 215)
local INK = Color3.fromRGB(35, 30, 45)
local PINK = Color3.fromRGB(255, 150, 160)
local WHITE = Color3.fromRGB(255, 255, 255)

-- How far each part of the model reaches from `at`, before scaling. Used to keep treasure clear of it.
Dragon.BodyRadius = 9

local built = 0

function Dragon.build(at: CFrame, scale: number, skin: Config.Skin, asleep: boolean, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "Dragon"
	built += 1
	model:SetAttribute("Id", "dragon" .. built) -- a new dragon always gets a new id
	local head = Instance.new("Model")
	head.Name = "Head"

	local function blob(into: Instance, name: string, size: Vector3, offset: Vector3, color: Color3, turn: CFrame?): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Size = size * scale
		part.CFrame = at * CFrame.new(offset * scale) * (turn or CFrame.new())
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
		part.Parent = into
		return part
	end
	local function tilt(x: number, y: number, z: number): CFrame
		return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
	end
	local V = Vector3.new

	blob(model, "Body", V(11, 9.5, 14), V(0, 5, 2), skin.body)
	blob(model, "Belly", V(8.6, 8, 9), V(0, 4.4, -1.6), skin.belly)
	blob(model, "Neck", V(5.4, 8, 5.4), V(0, 9.4, -3.4), skin.body, tilt(20, 0, 0))
	for _, side in { -1, 1 } do
		blob(model, "FrontFoot", V(3.6, 2.6, 5), V(4.2 * side, 1.3, -4.4), skin.body)
		blob(model, "BackFoot", V(4, 3, 5.5), V(5.2 * side, 1.5, 5), skin.body)
		for toe = -1, 1 do
			blob(model, "Claw", V(0.8, 0.8, 1.1), V(4.2 * side + toe * 1.05, 0.7, -6.7), CREAM)
		end
		blob(model, "Wing", V(9, 0.7, 6), V(8 * side, 10, 4), skin.accent, tilt(0, 18 * side, 38 * side))
		blob(model, "WingArm", V(8, 1.1, 1.3), V(7.6 * side, 10.1, 1.6), skin.body, tilt(0, 18 * side, 38 * side))
	end
	for i = 0, 3 do
		blob(model, "Spike", V(0.9, 3.2 - i * 0.3, 2.2), V(0, 10 - i * 0.55, 0.6 + i * 2.5), skin.accent)
	end
	-- tail curls round to the dragon's left
	local tail = { V(1, 3.4, 9), V(3, 2.6, 11.6), V(5.8, 2, 13), V(8.6, 1.6, 12.8), V(10.8, 1.4, 11.2) }
	for i, spot in tail do
		local size = 6.2 - i * 0.85
		blob(model, "Tail", V(size, size * 0.85, size), spot, skin.body)
	end
	blob(model, "TailTip", V(2.6, 1.2, 3.6), V(12, 1.6, 9.4), skin.accent, tilt(0, 30, 0))

	model:SetAttribute("Count", #model:GetChildren()) -- wings and tail move too, so the client waits for these

	-- Everything in Head swings around Pivot when the dragon sneezes (see client).
	local pivot = blob(head, "Pivot", V(0.2, 0.2, 0.2), V(0, 12, -3.6), skin.body)
	pivot.Transparency = 1
	blob(head, "Skull", V(8.6, 7.6, 8), V(0, 15, -5), skin.body)
	blob(head, "Snout", V(6.6, 4.4, 6.4), V(0, 13.6, -9.4), skin.body)
	blob(head, "Jaw", V(5.4, 2.2, 5.2), V(0, 12.2, -8.8), skin.belly)
	blob(head, "Nose", V(4.4, 2.2, 1.8), V(0, 14.5, -11.9), PINK)
	for _, side in { -1, 1 } do
		blob(head, "Nostril", V(0.9, 1, 0.6), V(1.05 * side, 14.6, -12.7), INK)
		blob(head, "Cheek", V(1.7, 1.2, 1), V(3.1 * side, 14, -8.1), PINK)
		blob(head, "Horn", V(1.5, 4.6, 1.5), V(2.5 * side, 19, -2.6), CREAM, tilt(28, 0, -14 * side))
		blob(head, "Ear", V(3.6, 1, 1.9), V(5 * side, 16.4, -3.4), skin.accent, tilt(0, 0, 22 * side))
		if asleep then
			blob(head, "ClosedEye", V(2, 0.45, 0.6), V(1.9 * side, 16.1, -8.5), INK, tilt(0, 0, -12 * side))
		else
			blob(head, "Eye", V(2.3, 2.9, 1.2), V(1.9 * side, 16.6, -8), WHITE)
			blob(head, "Pupil", V(1.35, 1.9, 0.7), V(1.8 * side, 16.45, -8.5), INK)
			blob(head, "Glint", V(0.5, 0.6, 0.3), V(1.5 * side, 17, -8.85), WHITE)
		end
	end
	head:SetAttribute("Count", #head:GetChildren()) -- lets the client wait until every piece has arrived
	head.Parent = model

	-- One simple solid box, so nobody gets stuck on round bits.
	local solid = Instance.new("Part")
	solid.Name = "Solid"
	solid.Anchored = true
	solid.Transparency = 1
	solid.Size = V(8, 9, 13) * scale
	solid.CFrame = at * CFrame.new(V(0, 4.5, 1) * scale)
	solid.Parent = model

	model.Parent = parent
	return model
end

return Dragon
