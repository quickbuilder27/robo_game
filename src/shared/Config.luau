--!strict
-- EVERYTHING YOU MIGHT WANT TO TWEAK LIVES IN THIS FILE.
-- Change a number, press Play in Studio, feel the difference.

export type Treasure = { id: string, name: string, value: number, weight: number, color: Color3, shape: string, size: Vector3 }
export type Upgrade = { id: string, name: string, blurb: string, baseCost: number, growth: number, max: number }
export type Bird = { id: string, name: string, cost: number, bonus: number, body: Color3, wing: Color3 }
export type Quest = { id: string, text: string, goal: number }
export type Skin = { name: string, body: Color3, belly: Color3, accent: Color3 }

local Config = {}

-- Paste the ids you create on create.roblox.com here (docs/GUIDE.md, "Later: turn on the shop").
-- While an id is 0 that item is hidden from players.
-- There is deliberately NO coin pack: coins buy luck, luck changes random treasure, and that
-- could fall under Roblox's "paid random items" rules.
Config.GamePasses = {
	DoubleCoins = 0,
	Magnet = 0,
} :: { [string]: number }

-- Common to rare. `weight` is the relative chance of each treasure.
Config.Treasures = {
	{ id = "boot", name = "Old Boot", value = 1, weight = 1000, color = Color3.fromRGB(150, 95, 55), shape = "Block", size = Vector3.new(1.2, 1.2, 2) },
	{ id = "spoon", name = "Tin Spoon", value = 4, weight = 400, color = Color3.fromRGB(165, 185, 200), shape = "Block", size = Vector3.new(0.5, 0.5, 2.8) },
	{ id = "coin", name = "Silver Coin", value = 15, weight = 130, color = Color3.fromRGB(235, 240, 255), shape = "Cylinder", size = Vector3.new(0.4, 2, 2) },
	{ id = "pearl", name = "Pearl", value = 60, weight = 35, color = Color3.fromRGB(255, 190, 230), shape = "Ball", size = Vector3.new(1.9, 1.9, 1.9) },
	{ id = "ruby", name = "Ruby", value = 250, weight = 8, color = Color3.fromRGB(255, 50, 80), shape = "Block", size = Vector3.new(1.8, 1.8, 1.8) },
	{ id = "crown", name = "Golden Crown", value = 1_200, weight = 1.6, color = Color3.fromRGB(255, 200, 40), shape = "Cylinder", size = Vector3.new(1.6, 2.6, 2.6) },
	{ id = "star", name = "Star Shard", value = 8_000, weight = 0.2, color = Color3.fromRGB(90, 235, 255), shape = "Block", size = Vector3.new(2, 2, 2) },
	{ id = "egg", name = "Phoenix Egg", value = 100_000, weight = 0.01, color = Color3.fromRGB(255, 120, 30), shape = "Ball", size = Vector3.new(2.8, 2.8, 2.8) },
} :: { Treasure }
Config.RareTier = 4 -- "Pearl or better" counts for the rare quest

Config.Upgrades = {
	{ id = "itch", name = "Itchy Nose", blurb = "Sneezes come faster", baseCost = 15, growth = 1.32, max = 25 },
	{ id = "lungs", name = "Bigger Lungs", blurb = "+1 treasure per sneeze", baseCost = 25, growth = 1.36, max = 25 },
	{ id = "luck", name = "Fancy Tummy", blurb = "Better chance of rare treasure", baseCost = 60, growth = 1.5, max = 20 },
	{ id = "shoes", name = "Running Shoes", blurb = "You run faster", baseCost = 40, growth = 1.6, max = 10 },
} :: { Upgrade }

-- Birds follow you and are kept forever, even when your dragon grows up.
-- You always know exactly what you are buying: no eggs, no luck.
Config.Birds = {
	{ id = "sparrow", name = "Sparrow", cost = 400, bonus = 0.1, body = Color3.fromRGB(170, 125, 85), wing = Color3.fromRGB(115, 80, 55) },
	{ id = "parrot", name = "Parrot", cost = 5_000, bonus = 0.25, body = Color3.fromRGB(60, 200, 90), wing = Color3.fromRGB(240, 70, 60) },
	{ id = "owl", name = "Owl", cost = 40_000, bonus = 0.5, body = Color3.fromRGB(235, 225, 205), wing = Color3.fromRGB(160, 130, 100) },
	{ id = "flamingo", name = "Flamingo", cost = 250_000, bonus = 1, body = Color3.fromRGB(255, 130, 175), wing = Color3.fromRGB(240, 80, 140) },
	{ id = "peacock", name = "Peacock", cost = 2_000_000, bonus = 2, body = Color3.fromRGB(30, 110, 220), wing = Color3.fromRGB(30, 200, 160) },
	{ id = "phoenix", name = "Phoenix", cost = 20_000_000, bonus = 4, body = Color3.fromRGB(255, 150, 30), wing = Color3.fromRGB(255, 70, 30) },
} :: { Bird }

-- Three of these are picked each day, the same three for everybody.
Config.Quests = {
	{ id = "sneeze", text = "Sneeze %d times", goal = 15 },
	{ id = "treasure", text = "Collect %d treasures", goal = 120 },
	{ id = "mega", text = "Grab %d Grumble treasures", goal = 15 },
	{ id = "upgrade", text = "Buy %d upgrades", goal = 8 },
	{ id = "rare", text = "Find %d Pearls or better", goal = 5 },
} :: { Quest }
Config.QuestsPerDay = 3
Config.QuestMinutes = 6 -- reward = this many minutes of the player's own income
Config.QuestMinimum = 200

Config.BaseTreasures = 5
Config.PassiveItch = 4 -- meter per second (100 = ACHOO)
Config.TickleAmount = 5 -- meter per tap
Config.MaxTicklesPerSecond = 8
Config.MinSneezeGap = 3 -- seconds
Config.TreasureLifetime = 25 -- seconds before a treasure vanishes
Config.CollectRadius = 7
Config.MagnetRadius = 20

Config.MaxDiscoveryBonus = 1_000 -- first find pays 10x the treasure's value, up to this
Config.GrowBaseCost = 20_000
Config.GrowGrowth = 3.5

-- Old Grumble, the giant in the middle. His treasure belongs to whoever grabs it first.
Config.MegaEvery = 240 -- seconds of sleep between sneezing fits
Config.MegaLength = 30
Config.MegaSneezeGap = 5
Config.MegaTreasures = 6
Config.MegaTreasuresPerPlayer = 2
Config.MegaLuck = 2
Config.MegaValue = 2

Config.FriendBonus = 0.1 -- +10% coins per friend in the server
Config.MaxFriendBonus = 0.5
Config.OfflineRate = 0.25 -- fraction of normal income earned while away
Config.OfflineCapHours = 8
Config.DailyBase = { 100, 200, 400, 700, 1_000, 1_500, 3_000 } -- day 1..7+

-- How your dragon looks each time it grows up.
Config.Skins = {
	{ name = "Tiny Hatchling", body = Color3.fromRGB(95, 200, 90), belly = Color3.fromRGB(255, 240, 170), accent = Color3.fromRGB(255, 150, 60) },
	{ name = "Sniffly Drake", body = Color3.fromRGB(60, 165, 245), belly = Color3.fromRGB(215, 245, 255), accent = Color3.fromRGB(255, 220, 70) },
	{ name = "Wheezy Wyrm", body = Color3.fromRGB(245, 95, 95), belly = Color3.fromRGB(255, 225, 190), accent = Color3.fromRGB(255, 200, 50) },
	{ name = "Stuffy Scaleback", body = Color3.fromRGB(165, 100, 240), belly = Color3.fromRGB(240, 215, 255), accent = Color3.fromRGB(90, 240, 220) },
	{ name = "Gusty Guardian", body = Color3.fromRGB(40, 190, 175), belly = Color3.fromRGB(225, 255, 240), accent = Color3.fromRGB(255, 110, 180) },
	{ name = "Thunder Nose", body = Color3.fromRGB(70, 75, 110), belly = Color3.fromRGB(190, 200, 240), accent = Color3.fromRGB(255, 240, 80) },
	{ name = "Legend of Achoo", body = Color3.fromRGB(255, 200, 60), belly = Color3.fromRGB(255, 250, 225), accent = Color3.fromRGB(255, 80, 60) },
} :: { Skin }
Config.GrumbleSkin = { name = "Old Grumble", body = Color3.fromRGB(125, 110, 165), belly = Color3.fromRGB(215, 200, 225), accent = Color3.fromRGB(255, 175, 70) } :: Skin
Config.GrumbleScale = 1.6

-- Music and sounds. Every id is a free asset from Roblox's own library, by Roblox or its licensed
-- partners (APM Music, Pro Sound Effects). To change a song: create.roblox.com/store/audio, copy the number.
Config.MusicVolume = 0.3
Config.Music = { 1839755231, 9046273838, 9046270977, 1839661368 } -- Cute Story, Frolic Little Pets, Playful Penguins, Cute Cat
Config.GrumbleMusic = 104995331412866 -- Fun Of The Chase
Config.Sounds = {
	sneezes = { 9119304618, 9119304769, 9119304782 }, -- Sneezing Comical 3, 6, 7
	tickle = 12221976, -- clickfast
	pickup = 12221990, -- electronicpingshort
	buy = 9116395089, -- Magic Glows chime
	grow = 9043602783, -- Fun Adventures (sting)
}

Config.PlotRadius = 34
Config.PlotsInRing = 8
Config.RingRadius = 99

return Config
