--!strict
-- Builds the island and one volcano per player slot.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

export type Plot = { index: number, center: Vector3, spawn: CFrame, owner: Player?, model: Folder, innerRadius: number }

local Plots = {}
local list: { Plot } = {}
local folder: Folder

local function part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for name, value in props do
		(p :: any)[name] = value
	end
	p.Parent = parent
	return p
end

local function disc(parent: Instance, position: Vector3, height: number, radius: number, color: Color3, material: Enum.Material): Part
	return part(parent, {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, radius * 2, radius * 2),
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material,
	})
end

function Plots.redraw(plot: Plot, rebirths: number)
	plot.model:ClearAllChildren()
	local owner = plot.owner
	local look = math.min(rebirths, #Config.LavaColors - 1) + 1
	local lava = Config.LavaColors[look]
	local scale = 1 + math.min(rebirths, 8) * 0.12
	local baseRadius = 9 * scale
	plot.innerRadius = baseRadius + 3

	-- Free plots get a small, living "wild" volcano, clearly labelled as open for a player.
	if not owner then
		lava = Config.LavaColors[(plot.index - 1) % 6 + 1]
		scale = 0.75
		baseRadius = 9 * scale
	end

	local layers = 6
	local layerHeight = 2.6 * scale
	for i = 1, layers do
		local radius = baseRadius * (1 - (i - 1) / (layers + 1.5))
		local shade = 60 - i * 4
		local y = layerHeight * (i - 0.5)
		disc(plot.model, plot.center + Vector3.new(0, y, 0), layerHeight, radius, Color3.fromRGB(shade + 14, shade, shade + 4), Enum.Material.Basalt)
		if i % 2 == 0 then
			disc(plot.model, plot.center + Vector3.new(0, y - layerHeight / 2, 0), 0.35, radius + 0.5, lava, Enum.Material.Neon)
		end
	end

	local top = layerHeight * layers
	local crater = disc(plot.model, plot.center + Vector3.new(0, top + 0.1, 0), 0.5, baseRadius * 0.28, lava, Enum.Material.Neon)
	crater.Name = "Crater"
	local light = Instance.new("PointLight")
	light.Color = lava
	light.Range = 40
	light.Brightness = 2
	light.Parent = crater
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(70, 60, 70)
	smoke.Opacity = 0.12
	smoke.RiseVelocity = 6
	smoke.Size = 3 * scale
	smoke.Parent = crater

	if not owner then
		local sparks = Instance.new("ParticleEmitter")
		sparks.Color = ColorSequence.new(lava)
		sparks.Rate = 14
		sparks.Lifetime = NumberRange.new(1, 2)
		sparks.Speed = NumberRange.new(12, 20)
		sparks.Acceleration = Vector3.new(0, -14, 0)
		sparks.EmissionDirection = Enum.NormalId.Right -- a standing cylinder's "right" points up
		sparks.SpreadAngle = Vector2.new(30, 30)
		sparks.LightEmission = 1
		sparks.Parent = crater
	end

	local sign = Instance.new("BillboardGui")
	sign.Name = "Sign"
	sign.Size = UDim2.fromScale(26, 7)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
	sign.MaxDistance = 260
	sign.LightInfluence = 0
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.TextScaled = true
	text.Font = Enum.Font.FredokaOne
	text.TextColor3 = lava
	text.TextStrokeTransparency = 0.3
	text.Text = if owner then owner.DisplayName .. "'s\n" .. Config.VolcanoNames[look] else "Wild Volcano\nInvite a friend!"
	text.Parent = sign
	sign.Parent = crater
end

function Plots.build()
	folder = Instance.new("Folder")
	folder.Name = "Map"
	folder.Parent = workspace

	local count = math.max(Players.MaxPlayers, 8)
	local ring = math.max(80, count * (Config.PlotSize + 6) / (2 * math.pi))
	local islandRadius = ring + Config.PlotSize * 0.75

	-- The island, plaza, lava sea and spawn pad are part of the place file (default.project.json),
	-- so players always have ground to stand on. Very large servers need extra ground.
	if islandRadius > 165 then
		disc(folder, Vector3.new(0, -2.1, 0), 4, islandRadius, Color3.fromRGB(74, 62, 72), Enum.Material.Slate)
	end

	for i = 1, count do
		local angle = (i / count) * 2 * math.pi
		local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local center = direction * ring
		disc(folder, center + Vector3.new(0, 0.05, 0), 0.5, Config.PlotSize / 2, Color3.fromRGB(96, 80, 92), Enum.Material.Ground)
		local model = Instance.new("Folder")
		model.Name = "Volcano" .. i
		model.Parent = folder
		local spot = center - direction * (Config.PlotSize / 2 - 5) + Vector3.new(0, 4, 0)
		local plot: Plot = {
			index = i, center = center, owner = nil, model = model, innerRadius = 12,
			spawn = CFrame.lookAt(spot, Vector3.new(center.X, spot.Y, center.Z)),
		}
		list[i] = plot
		Plots.redraw(plot, 0)
	end
end

function Plots.claim(player: Player): Plot?
	for _, plot in list do
		if not plot.owner then
			plot.owner = player
			Plots.redraw(plot, 0)
			return plot
		end
	end
	return nil
end

function Plots.release(plot: Plot)
	plot.owner = nil
	Plots.redraw(plot, 0)
end

return Plots
