-- Presses every button, opens every panel, and checks dragons, treasure, birds and camera.
-- Run with: lune run tests/client
local process = require("@lune/process")
local fs = require("@lune/fs")
local ui = require("./screen")(844, 390)
local CFrame = require("./cframe")
local roblox, Config, V = ui.roblox, ui.Config, ui.roblox.Vector3.new

local function check(ok, name)
	if not ok then
		print("FAILED: " .. name)
		process.exit(1)
	end
	print("ok   " .. name)
end
local function last(i) return ui.sent[#ui.sent][i] end
Config.GamePasses.DoubleCoins, Config.GamePasses.Magnet = 11, 12

-- Nests and dragons
ui.plots.build()
local plot = ui.plots.claim(ui.player)
for rebirths = 0, 30 do
	ui.plots.redraw(plot, rebirths)
	for _ = 1, 60 do
		local spot = ui.plots.landingSpot(plot, math.random)
		assert(((spot - plot.center) * V(1, 0, 1)).Magnitude < Config.PlotRadius, "treasure landed off the nest")
		assert(((spot - plot.dragonAt.Position) * V(1, 0, 1)).Magnitude > plot.clear - 0.01, "treasure landed under the dragon")
	end
end
check(true, "treasure always lands on the nest, never under the dragon, at every size")
ui.plots.redraw(plot, 0)
local dragon = ui.workspace.Plots.Plot1.Dragon
local nose = dragon.Head.Nose.CFrame.Position
check((nose - plot.nose).Magnitude < 2, "treasure comes out of the dragon's nose")
check((plot.spawn.Position - nose).Magnitude < (plot.spawn.Position - dragon.Body.CFrame.Position).Magnitude, "the dragon faces its player")
local grumbleNose = ui.workspace.World.Grumble.Head.Nose.CFrame.Position
check((grumbleNose - V(0, 14.5, -13) * Config.GrumbleScale).Magnitude < 5, "Old Grumble sneezes from his nose")

ui.start()
check(ui.sent[1][1] == "Action" and ui.sent[1][2] == "ready", "screen loads and asks for data")
ui.press("Upgrades")
check(not ui.shows("Itchy Nose"), "buttons are safe before the data arrives")
ui.state({ coins = 20, index = { boot = 3 } })
ui.step(0.1)
check(ui.shows("Tap TICKLE until"), "new players get a first hint")
ui.press("TICKLE!")
check(last(1) == "Tickle", "TICKLE reaches the server")
local before = #ui.sent
ui.key(roblox.Enum.KeyCode.E)
check(#ui.sent == before + 1, "the E key tickles too")

ui.press("Upgrades")
local buy = ui.find("15")
ui.state({ coins = 21 })
ui.workspace:SetAttribute("MegaSeconds", 125)
ui.step(0.5)
check(ui.find("15") == buy, "buttons are not replaced while coins tick up")
check(ui.shows("Old Grumble sneezes in 2:05"), "Old Grumble's countdown shows")
ui.press("15")
check(last(2) == "buy" and last(3) == "itch", "buying an upgrade reaches the server")
ui.press("25")
check(last(3) == "itch", "upgrades you cannot afford do nothing")
ui.state({ coins = 21, upgrades = { itch = 1, lungs = 25 } })
ui.step(0.5)
check(ui.shows("Itchy Nose  Lv 1") and ui.find("MAX") ~= nil, "panel updates after buying")

ui.state({ coins = 6000, birds = { sparrow = true }, bird = "sparrow" })
ui.press("Birds")
check(ui.find("With you") ~= nil, "birds panel shows who is with you")
ui.press("5.0K")
check(last(2) == "bird" and last(3) == "parrot", "buying a bird reaches the server")
ui.press("Hoard")
check(ui.shows("not found yet") and ui.shows("63."), "hoard shows treasures with their odds")

local quests = ui.Economy.questsFor(3)
ui.state({ dailyReady = false, streak = 2, quests = { day = 3, progress = { [quests[1].id] = quests[1].goal }, claimed = {} } })
ui.press("Daily")
check(ui.shows("Streak: 2"), "daily panel shows the streak")
ui.press("CLAIM")
check(last(2) == "quest" and last(3) == quests[1].id, "quest claim reaches the server")
ui.state({ dailyReady = true })
ui.step(0.5)
ui.press("CLAIM")
check(last(2) == "daily", "gift claim reaches the server")
ui.state({ coins = 1e6, funnel = 4 })
ui.press("Grow Up")
ui.press("GROW UP!")
check(last(2) == "grow", "growing up reaches the server")
ui.press("Shop")
ui.press("View")
check((ui.prompts[1] == 11 or ui.prompts[1] == 12) and #ui.prompts == 1, "shop opens Roblox's own purchase window")
ui.press("Invite +10%")
check(ui.prompts[2] == "invite", "friends can be invited")
ui.press("X")

-- Treasure
local drawn = {}
for tier = 1, 8 do drawn[tier] = { id = tier, tier = tier, position = V(tier, 2, 0), flight = 1 } end
ui.fire("Sneeze", ui.player, plot.nose, drawn)
ui.step(0.1)
local effects = ui.workspace.Effects
local function treasures()
	local count = 0
	for _, part in effects:GetChildren() do
		if part:IsA("BasePart") and part.Transparency == 0 then count += 1 end
	end
	return count
end
check(treasures() == 8, "sneezed treasure is drawn")
ui.fire("Collect", {}, { { id = 1, coins = 1 } })
check(treasures() == 7, "collected treasure disappears")
ui.step(27)
check(treasures() == 0, "old treasure vanishes")
ui.fire("Sneeze", nil, grumbleNose, drawn)
ui.step(0.1)
check(treasures() == 8, "Old Grumble's treasure is drawn for everyone")
for i = 1, 5 do ui.fire("Toast", "Message " .. i, 3) end
check(not ui.shows("Message 2") and ui.shows("Message 5"), "messages never pile up")

-- Dragon heads move but never drift away
ui.player:SetAttribute("Meter", 100)
ui.step(3)
ui.plots.redraw(plot, 1)
ui.step(0.2)
ui.player:SetAttribute("Meter", 0)
ui.step(30)
local moved = (ui.workspace.Plots.Plot1.Dragon.Head.Nose.CFrame.Position - plot.nose).Magnitude
check(ui.workspace.Plots.Plot1.Dragon.Solid.Sign.Enabled == false and ui.workspace.Plots.Plot2.Dragon.Solid.Sign.Enabled, "only your own name tag is hidden")
check(moved < 2.5, "the head returns to its place, also after growing up")

-- Bird and camera
local torso = ui.character(ui.player, plot.spawn)
ui.player:SetAttribute("Bird", "parrot")
ui.step(1)
local bird = effects:FindFirstChild("Bird")
check(bird ~= nil and (bird.Core.CFrame.Position - torso.Position).Magnitude < 8, "the bird flies next to you")
ui.player:SetAttribute("Bird", "owl")
ui.step(0.2)
local birds = 0
for _, item in effects:GetChildren() do if item.Name == "Bird" then birds += 1 end end
check(birds == 1, "changing birds swaps them")

local camera = ui.named("Camera", "Cam", ui.workspace)
ui.workspace.CurrentCamera = camera
ui.player:SetAttribute("PlotCenter", plot.center)
ui.arrive()
local look, eye = camera.CFrame.LookVector, camera.CFrame.Position
check(look:Dot((torso.Position - eye).Unit) > 0.85, "camera points at your character")
check(look:Dot((torso.Position - eye).Unit) > 0.98, "your character is in the middle of the screen")
check(look:Dot((plot.center + V(0, 7, 0) - eye).Unit) > 0.95, "camera points at your dragon")
check(eye.Y > torso.Position.Y + 5 and (eye - torso.Position).Magnitude > 17, "the view starts behind and above your character")
check((eye - torso.Position).Unit:Dot(torso.CFrame.LookVector) < -0.9, "the view starts behind your character's back")
check(ui.player.CameraMinZoomDistance == 10 and ui.player.CameraMode == roblox.Enum.CameraMode.Classic, "you can zoom, but never into first person")
camera.CFrame = CFrame.lookAt(eye, torso.Position)
local normal = camera.CFrame.Position
ui.step(0.1)
check((camera.CFrame.Position - normal).Magnitude < 0.01, "a normal view is left alone")
-- Whatever pushes the camera into the head or the ground, you still see your character.
local face = ui.named("Part", "Head", ui.player.Character)
local middle = torso.Position + V(0, 2, 0)
for turn = 0, 330, 30 do
	for tilt = -75, 75, 25 do
		for _, distance in { 0, 0.5, 5, 30 } do
			local way = (CFrame.Angles(0, math.rad(turn), 0) * CFrame.Angles(math.rad(tilt), 0, 0)).LookVector
			local from = middle - way * distance
			camera.CFrame = CFrame.lookAt(from, from + way)
			face.LocalTransparencyModifier = 1
			ui.step(0.01)
			local at = camera.CFrame.Position
			local label = `turn {turn} tilt {tilt} distance {distance}`
			assert((at - middle).Magnitude >= 7.9, "too close: " .. label)
			assert(at.Y > 1, "under the ground: " .. label)
			assert(camera.CFrame.LookVector:Dot((middle - at).Unit) > 0.99, "character not in view: " .. label)
			assert((camera.CFrame.LookVector * V(1, 0, 1)).Unit:Dot((way * V(1, 0, 1)).Unit) > 0.99, "view turned by itself: " .. label)
			assert(face.LocalTransparencyModifier == 0, "character invisible: " .. label)
		end
	end
end
check(true, "your character is visible from every angle, even if the camera gets pushed into their head")

-- Sound
local speakers = ui.game:GetService("SoundService")
local function speaker(id) return assert(speakers:FindFirstChild("Sound" .. id), "no sound " .. id) end
local function plays(id) return ui.played[speaker(id).Name] or 0 end
local song, chase = speaker(Config.Music[1]), speaker(Config.GrumbleMusic)
ui.workspace:SetAttribute("MegaOn", false)
ui.step(4)
check(song.Playing and song.Volume > Config.MusicVolume * 0.95, "music plays")
local heard = {}
for _ = 1, #Config.Music do
	heard[song.SoundId] = true
	song.Playing = false -- the song ended
	ui.step(1.5)
	assert(song.Playing, "the next song did not start")
end
local count = 0
for _ in heard do count += 1 end
check(count == #Config.Music, "every song gets its turn")
song.IsLoaded = false
local stuck = song.SoundId
ui.step(20)
check(song.SoundId ~= stuck, "a song that will not load is skipped")
song.IsLoaded = true
ui.workspace:SetAttribute("MegaOn", true)
ui.step(4)
check(chase.Playing and chase.Volume > 0.25 and song.Volume < 0.01, "Old Grumble has his own music")
ui.workspace:SetAttribute("MegaOn", false)
ui.step(6)
check(not chase.Playing and song.Volume > 0.25, "the calm music returns")
ui.press("Music: ON")
ui.step(4)
check(song.Volume < 0.01 and ui.find("Music: OFF"), "music can be switched off")
ui.press("Music: OFF")
ui.step(4)
check(song.Volume > 0.25, "and on again")
local clicks = plays(Config.Sounds.tickle)
ui.press("TICKLE!")
check(plays(Config.Sounds.tickle) == clicks + 1, "tickling makes a sound")
local function sneezes() local n = 0 for _, id in Config.Sounds.sneezes do n += plays(id) end return n end
local sneezed = sneezes()
ui.fire("Sneeze", ui.player, plot.nose, {})
check(sneezes() == sneezed + 1, "a sneeze sounds like a sneeze")
local pings = plays(Config.Sounds.pickup)
ui.fire("Collect", ui.player, {})
check(plays(Config.Sounds.pickup) == pings + 1, "picking up treasure makes a sound")
ui.state({ coins = 50 })
local chimes, fanfares = plays(Config.Sounds.buy), plays(Config.Sounds.grow)
ui.state({ coins = 60 })
check(plays(Config.Sounds.buy) == chimes, "no chime when nothing was bought")
ui.state({ coins = 10, upgrades = { itch = 1 } })
ui.state({ coins = 10, upgrades = { itch = 1 }, birds = { sparrow = true } })
check(plays(Config.Sounds.buy) == chimes + 2, "buying upgrades and birds chimes")
ui.state({ rebirths = 1 })
check(plays(Config.Sounds.grow) == fanfares + 1, "growing up plays a fanfare")

-- Wings and tail
local function limbs()
	local list = {}
	for _, part in ui.workspace.Plots.Plot1.Dragon:GetChildren() do
		if part.Name:find("Wing") or part.Name:find("Tail") then table.insert(list, part.CFrame.Position) end
	end
	return list
end
ui.plots.redraw(plot, 2)
local rest, most = limbs(), 0
for _ = 1, 300 do
	ui.step(0.03)
	for i, at in limbs() do most = math.max(most, (at - rest[i]).Magnitude) end
end
check(#rest == 10 and most > 0.3 and most < 4, "wings and tail move, and stay on the dragon")

-- The finished file
local place = roblox.deserializePlace(fs.readFile("build/TickleTheDragon.rbxl"))
local world = place:GetService("Workspace").World
check(world.Island.Anchored and world.Island.CFrame.RightVector.Y > 0.99, "island lies flat in the finished file")
check(world.SpawnPad.ClassName == "SpawnLocation" and world.SpawnPad.Anchored, "spawn pad is in the finished file")
local board = world.Board.CFrame
check(board.LookVector:Dot((V(0, 12, 0) - board.Position).Unit) > 0.99, "the leaderboard faces the middle")
for _, part in world:GetDescendants() do
	if part:IsA("BasePart") then assert(part.Anchored, part.Name .. " would fall down") end
end
check(true, "nothing in the world can fall down")
check(place:GetService("ServerScriptService").Server.Main.Source == fs.readFile("src/server/Main.server.luau"), "finished file contains the latest code")
print("All screen checks passed.")
process.exit(0)
