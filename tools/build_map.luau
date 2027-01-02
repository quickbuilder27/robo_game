-- Builds the island everyone stands on (assets/World.rbxm) from simple shapes.
-- Run with: lune run tools/build_map     (then build the game with rojo)
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Instance, Vector3, CFrame, Color3, Enum = roblox.Instance, roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.Enum

local function load(path, modules)
	local env = { Instance = Instance, Vector3 = Vector3, CFrame = CFrame, Color3 = Color3, Enum = Enum,
		script = { Parent = { Config = "Config" } }, require = function(name) return modules[name] end }
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env })()
end
local Config = load("src/shared/Config.luau", {})
local Dragon = load("src/shared/Dragon.luau", { Config = Config })

math.randomseed(7) -- same island every time
local world = Instance.new("Folder")
world.Name = "World"

local function part(name, size, cf, color, material, solid, shape)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color = name, size, cf, color
	p.Anchored, p.CanCollide = true, solid
	p.Material = Enum.Material[material]
	if shape then p.Shape = Enum.PartType[shape] end
	p.Parent = world
	return p
end
local UP = CFrame.Angles(0, 0, math.rad(90)) -- makes a cylinder stand up
local function disc(name, x, y, z, height, radius, color, material, solid)
	return part(name, Vector3.new(height, radius * 2, radius * 2), CFrame.new(x, y, z) * UP, color, material, solid, "Cylinder")
end
local function blob(name, size, cf, color, material, solid)
	local p = part(name, size, cf, color, material or "SmoothPlastic", solid or false)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end
local rgb = Color3.fromRGB
local function at(angle, radius, y) return math.cos(angle) * radius, y or 0, math.sin(angle) * radius end
local function pick(list) return list[math.random(#list)] end

disc("Sea", 0, -14, 0, 2, 900, rgb(70, 175, 235), "SmoothPlastic", false)
disc("Beach", 0, -3.2, 0, 4, 176, rgb(250, 225, 165), "Sand", true)
disc("Island", 0, -2, 0, 4, 165, rgb(110, 190, 90), "Grass", true)
disc("Plaza", 0, 0.05, 0, 0.5, 62, rgb(200, 185, 165), "Cobblestone", true)
disc("GrumbleBed", 0, 0.3, 0, 0.6, 27, rgb(140, 175, 95), "Grass", true)

-- Old Grumble, asleep in the middle
local grumble = Dragon.build(CFrame.new(0, 0.5, 0), Config.GrumbleScale, Config.GrumbleSkin, true, world)
grumble.Name = "Grumble"
grumble:SetAttribute("Id", "Grumble")

-- Paths to each nest; decorations go in the gaps between nests
local ring = Config.PlotsInRing
for i = 1, ring do
	local angle = i / ring * 2 * math.pi
	local x, _, z = at(angle, 63)
	part("Path", Vector3.new(14, 0.5, 9), CFrame.new(x, 0.08, z) * CFrame.Angles(0, -angle, 0), rgb(200, 185, 165), "Cobblestone", true)

	local gap = angle + math.pi / ring
	-- trees
	for _, spot in { { 0, 140 }, { -0.1, 152 }, { 0.11, 149 }, { 0.02, 104 } } do
		local tx, _, tz = at(gap + spot[1], spot[2])
		local tall = 9 + math.random() * 6
		disc("Trunk", tx, tall / 2, tz, tall, 1.1, rgb(135, 90, 60), "Wood", true)
		local leaf = pick({ rgb(70, 165, 75), rgb(95, 185, 80), rgb(255, 165, 190), rgb(255, 190, 90) })
		blob("Leaves", Vector3.new(11, 9, 11), CFrame.new(tx, tall + 2, tz), leaf)
		blob("Leaves", Vector3.new(7, 6, 7), CFrame.new(tx + 3, tall + 5, tz + 1), leaf)
		blob("Leaves", Vector3.new(7, 6, 7), CFrame.new(tx - 3, tall + 4, tz - 2), leaf)
	end
	-- mushrooms
	for _ = 1, 2 do
		local mx, _, mz = at(gap + (math.random() - 0.5) * 0.2, 118 + math.random() * 12)
		local s = 0.8 + math.random() * 0.9
		disc("Stem", mx, 1.3 * s, mz, 2.6 * s, 0.7 * s, rgb(255, 245, 225), "SmoothPlastic", false)
		blob("Cap", Vector3.new(4.6, 2.8, 4.6) * s, CFrame.new(mx, 2.8 * s, mz), pick({ rgb(240, 75, 75), rgb(160, 105, 235) }))
	end
	-- rocks behind each nest
	for _ = 1, 3 do
		local rx, _, rz = at(angle + (math.random() - 0.5) * 0.4, 141 + math.random() * 14)
		local s = 4 + math.random() * 5
		blob("Rock", Vector3.new(s * 1.3, s, s), CFrame.new(rx, s * 0.25, rz), pick({ rgb(150, 150, 165), rgb(170, 165, 180) }), "Slate")
	end
	-- flowers
	for _ = 1, 9 do
		local fx, _, fz = at(gap + (math.random() - 0.5) * 0.5, 130 + math.random() * 28)
		disc("FlowerStem", fx, 0.7, fz, 1.4, 0.12, rgb(70, 150, 70), "SmoothPlastic", false)
		blob("Flower", Vector3.new(1.3, 0.7, 1.3), CFrame.new(fx, 1.5, fz), pick({ rgb(255, 120, 160), rgb(255, 225, 90), rgb(255, 255, 255), rgb(150, 130, 255) }))
	end
end

-- Spawn pad and leaderboard sit in gaps, off the running lanes
local sx, _, sz = at(-math.pi / 2 - math.pi / ring, 70)
local pad = Instance.new("SpawnLocation")
pad.Name, pad.Anchored, pad.Neutral, pad.Duration = "SpawnPad", true, true, 0
pad.Size, pad.CFrame = Vector3.new(12, 1, 12), CFrame.new(sx, 0.6, sz)
pad.Color, pad.Material = rgb(255, 205, 90), Enum.Material.SmoothPlastic
pad.Parent = world

local bAngle = -math.pi / 2 + math.pi / ring
local bx, _, bz = at(bAngle, 72)
local facing = CFrame.new(bx, 0, bz) * CFrame.Angles(0, math.pi / 2 - bAngle, 0) -- front looks at the middle
part("Board", Vector3.new(21, 17.5, 1), facing * CFrame.new(0, 12, 0), rgb(75, 55, 95), "SmoothPlastic", true)
for _, side in { -1, 1 } do
	part("BoardPost", Vector3.new(1.6, 22, 1.6), facing * CFrame.new(11 * side, 11, 0), rgb(135, 90, 60), "Wood", true)
end

fs.writeFile("assets/World.rbxm", roblox.serializeModel({ world }))
print("World built: " .. #world:GetDescendants() .. " objects")
