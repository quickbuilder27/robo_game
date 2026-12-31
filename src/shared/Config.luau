--!strict
-- EVERYTHING YOU MIGHT WANT TO TWEAK LIVES IN THIS FILE.
-- Change a number, press Play in Studio, feel the difference.

export type Gem = { id: string, name: string, value: number, weight: number, color: Color3 }
export type Upgrade = { id: string, name: string, blurb: string, baseCost: number, growth: number, max: number }

local Config = {}

-- Paste the ids you create on create.roblox.com here (see docs/GUIDE.md, step 5).
-- While an id is 0 that item is hidden from players.
Config.GamePasses = {
	DoubleCoins = 0,
	Magnet = 0,
} :: { [string]: number }
-- `minutes` = how many minutes of the buyer's own income the pack is worth.
-- KEEP THESE OFF (id = 0) FOR NOW. Bought coins can buy Lucky Lava, which changes random gem
-- odds, so Roblox's "paid random items" rules may apply. Read them before switching packs on:
-- https://create.roblox.com/docs/production/monetization/paid-random-items
Config.Products = {
	{ key = "SmallPack", id = 0, name = "Bag of Coins", minutes = 30, minimum = 2_000 },
	{ key = "BigPack", id = 0, name = "Chest of Coins", minutes = 240, minimum = 20_000 },
}

-- Common to rare. `weight` is the relative chance of each gem.
Config.Gems = {
	{ id = "quartz", name = "Quartz", value = 1, weight = 1000, color = Color3.fromRGB(235, 235, 245) },
	{ id = "amber", name = "Amber", value = 4, weight = 400, color = Color3.fromRGB(255, 170, 40) },
	{ id = "topaz", name = "Topaz", value = 15, weight = 130, color = Color3.fromRGB(255, 235, 80) },
	{ id = "emerald", name = "Emerald", value = 60, weight = 35, color = Color3.fromRGB(40, 220, 110) },
	{ id = "sapphire", name = "Sapphire", value = 250, weight = 8, color = Color3.fromRGB(50, 120, 255) },
	{ id = "ruby", name = "Ruby", value = 1_200, weight = 1.6, color = Color3.fromRGB(255, 40, 80) },
	{ id = "diamond", name = "Diamond", value = 8_000, weight = 0.2, color = Color3.fromRGB(150, 245, 255) },
	{ id = "dragonheart", name = "Dragonheart", value = 100_000, weight = 0.01, color = Color3.fromRGB(200, 60, 255) },
} :: { Gem }

Config.Upgrades = {
	{ id = "heat", name = "Hotter Core", blurb = "Volcano heats up faster", baseCost = 15, growth = 1.32, max = 25 },
	{ id = "power", name = "Bigger Blast", blurb = "+1 gem per eruption", baseCost = 25, growth = 1.36, max = 25 },
	{ id = "luck", name = "Lucky Lava", blurb = "Better chance of rare gems", baseCost = 60, growth = 1.5, max = 20 },
	{ id = "boots", name = "Fireproof Boots", blurb = "Run faster", baseCost = 40, growth = 1.6, max = 10 },
} :: { Upgrade }

Config.BaseGems = 5
Config.PassiveHeat = 4 -- heat per second (100 = eruption)
Config.StokeHeat = 5 -- heat per tap
Config.MaxStokesPerSecond = 8
Config.MinEruptionGap = 3 -- seconds
Config.GemLifetime = 25 -- seconds before a gem cools and vanishes
Config.CollectRadius = 7
Config.MagnetRadius = 20

Config.MaxDiscoveryBonus = 1_000 -- first find pays 10x the gem's value, up to this
Config.RebirthBaseCost = 20_000
Config.RebirthGrowth = 3.5

Config.MegaEvery = 300 -- seconds between server-wide Mega Eruptions
Config.MegaLength = 30
Config.MegaEruptionGap = 5 -- during a Mega, every volcano erupts for free this often
Config.MegaLuck = 2

Config.FriendBonus = 0.1 -- +10% coins per friend in the server
Config.MaxFriendBonus = 0.5
Config.OfflineRate = 0.25 -- fraction of normal income earned while away
Config.OfflineCapHours = 8
Config.DailyBase = { 100, 200, 400, 700, 1_000, 1_500, 3_000 } -- day 1..7+

Config.VolcanoNames = { "Baby Volcano", "Grumpy Hill", "Smoke Peak", "Fire Mountain", "Magma Giant", "Supervolcano", "World Ender" }
Config.LavaColors = {
	Color3.fromRGB(255, 100, 20), Color3.fromRGB(255, 200, 30), Color3.fromRGB(60, 230, 120),
	Color3.fromRGB(40, 190, 255), Color3.fromRGB(170, 80, 255), Color3.fromRGB(255, 60, 170), Color3.fromRGB(255, 255, 255),
}
Config.PlotSize = 72

return Config
