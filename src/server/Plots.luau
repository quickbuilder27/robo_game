--!strict
-- Gives every player a nest with their own dragon, in a ring around Old Grumble.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Dragon = require(ReplicatedStorage.Shared.Dragon)

export type Plot = {
	index: number, center: Vector3, spawn: CFrame, dragonAt: CFrame, owner: Player?,
	model: Folder, nose: Vector3, clear: number,
}

local Plots = {}
local list: { Plot } = {}
local folder: Folder

local function disc(parent: Instance, name: string, position: Vector3, height: number, radius: number, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(height, radius * 2, radius * 2)
	part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	part.Color = color
	part.Material = material
	part.Parent = parent
	return part
end

-- Draw the dragon that belongs on this plot right now.
function Plots.redraw(plot: Plot, rebirths: number)
	plot.model:ClearAllChildren()
	local owner = plot.owner
	local skin = Config.Skins[if owner then math.min(rebirths, #Config.Skins - 1) + 1 else (plot.index - 1) % #Config.Skins + 1]
	local scale = if owner then 0.9 + math.min(rebirths, 8) * 0.08 else 0.6
	local dragon = Dragon.build(plot.dragonAt, scale, skin, owner == nil, plot.model)
	plot.nose = (plot.dragonAt * CFrame.new(Vector3.new(0, 14.5, -13) * scale)).Position
	plot.clear = Dragon.BodyRadius * scale + 3
	plot.model:SetAttribute("OwnerId", if owner then owner.UserId else 0)

	local sign = Instance.new("BillboardGui")
	sign.Name = "Sign"
	sign.Size = UDim2.fromScale(24, 6)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 19 * scale, 0)
	sign.MaxDistance = 260
	sign.LightInfluence = 0
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.TextScaled = true
	text.Font = Enum.Font.FredokaOne
	text.TextColor3 = Color3.fromRGB(255, 255, 255)
	text.TextStrokeColor3 = Color3.fromRGB(45, 35, 75)
	text.TextStrokeTransparency = 0
	text.Text = if owner then `{owner.DisplayName}'s\n{skin.name}` else "Zzz...\nwaiting for a friend"
	text.Parent = sign
	sign.Parent = dragon:FindFirstChild("Solid")
end

-- Ring 1 holds 8 players. If the server is larger, more rings are added further out,
-- so nobody is ever turned away.
local function addRing()
	local ringNumber = #list // Config.PlotsInRing
	local radius = Config.RingRadius + ringNumber * (Config.PlotRadius * 2 + 10)
	if ringNumber > 0 then
		disc(folder, "ExtraGround", Vector3.new(0, -2.1, 0), 4, radius + 60, Color3.fromRGB(110, 190, 90), Enum.Material.Grass)
	end
	for i = 1, Config.PlotsInRing do
		local angle = i / Config.PlotsInRing * 2 * math.pi
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local center = outward * radius
		local number = #list + 1
		disc(folder, "Nest", center + Vector3.new(0, 0.05, 0), 0.5, Config.PlotRadius, Color3.fromRGB(226, 196, 130), Enum.Material.Sand)
		local model = Instance.new("Folder")
		model.Name = "Plot" .. number
		model.Parent = folder
		local stand = center + outward * 15 + Vector3.new(0, 0.3, 0)
		local spot = center - outward * (Config.PlotRadius - 6) + Vector3.new(0, 4, 0)
		local plot: Plot = {
			index = number, center = center, owner = nil, model = model, nose = stand, clear = 12,
			dragonAt = CFrame.lookAt(stand, stand - outward),
			spawn = CFrame.lookAt(spot, spot + outward),
		}
		list[number] = plot
		Plots.redraw(plot, 0)
	end
end

function Plots.build()
	folder = Instance.new("Folder")
	folder.Name = "Plots"
	folder.Parent = workspace
	addRing()
end

function Plots.claim(player: Player): Plot
	for _, plot in list do
		if not plot.owner then
			plot.owner = player
			return plot
		end
	end
	addRing()
	return Plots.claim(player)
end

function Plots.release(plot: Plot)
	plot.owner = nil
	Plots.redraw(plot, 0)
end

-- A random spot on the nest that is not underneath the dragon. `random` returns 0..1.
function Plots.landingSpot(plot: Plot, random: () -> number): Vector3
	local dragon = plot.dragonAt.Position
	for _ = 1, 20 do
		local angle, distance = random() * 2 * math.pi, math.sqrt(random()) * (Config.PlotRadius - 3)
		local spot = plot.center + Vector3.new(math.cos(angle) * distance, 1.8, math.sin(angle) * distance)
		if ((spot - dragon) * Vector3.new(1, 0, 1)).Magnitude > plot.clear then
			return spot
		end
	end
	return Vector3.new(plot.spawn.Position.X, 1.8, plot.spawn.Position.Z)
end

return Plots
