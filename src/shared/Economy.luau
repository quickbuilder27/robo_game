--!strict
-- Pure game maths: no Roblox services, so tests/ can run it outside Studio.
local Config = require(script.Parent.Config)

export type Daily = { day: number, progress: { [string]: number }, claimed: { [string]: boolean } }
export type Data = {
	coins: number,
	rebirths: number, -- how many times the dragon has grown up
	upgrades: { [string]: number },
	index: { [string]: number }, -- treasures ever found
	birds: { [string]: boolean },
	bird: string, -- the one following you, "" for none
	quests: Daily,
	found: number, -- lifetime treasures, used by the leaderboard
	streak: number,
	lastDay: number,
	lastSeen: number,
	funnel: number,
}

local Economy = {}

function Economy.newData(): Data
	return {
		coins = 0, rebirths = 0, upgrades = {}, index = {}, birds = {}, bird = "",
		quests = { day = 0, progress = {}, claimed = {} },
		found = 0, streak = 0, lastDay = 0, lastSeen = 0, funnel = 0,
	}
end

-- Copy only fields of the right type, so old or damaged saves keep working.
local function repair(default: any, saved: any): any
	if type(saved) ~= type(default) then
		return default
	end
	if type(default) ~= "table" or next(default) == nil then
		return saved
	end
	local result = {}
	for key, value in default do
		result[key] = repair(value, saved[key])
	end
	return result
end

function Economy.migrate(saved: any): Data
	return repair(Economy.newData(), saved)
end

-- Upgrades -----------------------------------------------------------------

function Economy.level(data: Data, id: string): number
	return data.upgrades[id] or 0
end

function Economy.getUpgrade(id: any): Config.Upgrade?
	for _, upgrade in Config.Upgrades do
		if upgrade.id == id then
			return upgrade
		end
	end
	return nil
end

function Economy.upgradeCost(id: string, level: number): number
	local upgrade = Economy.getUpgrade(id)
	assert(upgrade, "unknown upgrade")
	return math.floor(upgrade.baseCost * upgrade.growth ^ level)
end

function Economy.growCost(rebirths: number): number
	return math.floor(Config.GrowBaseCost * Config.GrowGrowth ^ rebirths)
end

function Economy.itchMultiplier(data: Data): number
	return 1 + 0.12 * Economy.level(data, "itch")
end

function Economy.treasureCount(data: Data): number
	return Config.BaseTreasures + Economy.level(data, "lungs")
end

function Economy.luck(data: Data): number
	return 1 + 0.1 * Economy.level(data, "luck")
end

function Economy.walkSpeed(data: Data): number
	return 20 + 1.4 * Economy.level(data, "shoes")
end

-- Birds --------------------------------------------------------------------

function Economy.getBird(id: any): Config.Bird?
	for _, bird in Config.Birds do
		if bird.id == id then
			return bird
		end
	end
	return nil
end

-- Coins are multiplied by this before friend and game pass bonuses.
function Economy.baseMultiplier(data: Data): number
	local bird = Economy.getBird(data.bird)
	return (1 + data.rebirths) * (1 + (if bird then bird.bonus else 0))
end

-- Treasure -----------------------------------------------------------------

local function treasureWeight(tier: number, luck: number): number
	return Config.Treasures[tier].weight * luck ^ (0.5 * (tier - 1))
end

-- roll is 0..1; returns a tier number (index into Config.Treasures)
function Economy.pickTreasure(roll: number, luck: number): number
	local total = 0
	for tier in Config.Treasures do
		total += treasureWeight(tier, luck)
	end
	local left = roll * total
	for tier in Config.Treasures do
		left -= treasureWeight(tier, luck)
		if left < 0 then
			return tier
		end
	end
	return 1
end

-- Real chance (0..1) of each tier, shown to players in the Hoard panel.
function Economy.chances(luck: number): { number }
	local total, chances = 0, {}
	for tier in Config.Treasures do
		total += treasureWeight(tier, luck)
	end
	for tier in Config.Treasures do
		chances[tier] = treasureWeight(tier, luck) / total
	end
	return chances
end

function Economy.averageValue(luck: number): number
	local sum = 0
	for tier, chance in Economy.chances(luck) do
		sum += chance * Config.Treasures[tier].value
	end
	return sum
end

function Economy.discoveryBonus(treasure: Config.Treasure): number
	return math.min(treasure.value * 10, Config.MaxDiscoveryBonus)
end

-- Old Grumble's treasure is worth more the bigger your own dragon's lungs are.
function Economy.megaMultiplier(data: Data): number
	return Config.MegaValue * Economy.treasureCount(data) / Config.BaseTreasures
end

-- Gifts, quests, time away --------------------------------------------------

-- Coins per minute without tapping. Used for offline pay, daily gifts and quest rewards.
function Economy.passivePerMinute(data: Data): number
	local sneezes = Config.PassiveItch * Economy.itchMultiplier(data) * 60 / 100
	return sneezes * Economy.treasureCount(data) * Economy.averageValue(Economy.luck(data)) * Economy.baseMultiplier(data)
end

function Economy.minutesOfIncome(data: Data, minutes: number, minimum: number): number
	return math.floor(math.max(minimum, Economy.passivePerMinute(data) * minutes))
end

function Economy.offlineCoins(data: Data, now: number): number
	if data.lastSeen <= 0 then
		return 0
	end
	local minutes = math.clamp((now - data.lastSeen) / 60, 0, Config.OfflineCapHours * 60)
	if minutes < 5 then
		return 0
	end
	return math.floor(minutes * Economy.passivePerMinute(data) * Config.OfflineRate)
end

function Economy.today(now: number): number
	return math.floor(now / 86400)
end

function Economy.dailyReady(data: Data, now: number): boolean
	return Economy.today(now) > data.lastDay
end

-- Streak the player will be on once they claim today's gift.
function Economy.nextStreak(data: Data, now: number): number
	return if Economy.today(now) == data.lastDay + 1 then data.streak + 1 else 1
end

function Economy.dailyCoins(data: Data, streak: number): number
	local day = math.clamp(streak, 1, #Config.DailyBase)
	return Economy.minutesOfIncome(data, 5 * day, Config.DailyBase[day])
end

function Economy.questsFor(day: number): { Config.Quest }
	local list = {}
	for i = 0, Config.QuestsPerDay - 1 do
		table.insert(list, Config.Quests[(day + i) % #Config.Quests + 1])
	end
	return list
end

-- Starts a fresh quest list when a new day begins.
function Economy.rollQuests(data: Data, now: number)
	local today = Economy.today(now)
	if data.quests.day ~= today then
		data.quests = { day = today, progress = {}, claimed = {} }
	end
end

function Economy.questDone(data: Data, quest: Config.Quest): boolean
	return (data.quests.progress[quest.id] or 0) >= quest.goal
end

function Economy.questCoins(data: Data): number
	return Economy.minutesOfIncome(data, Config.QuestMinutes, Config.QuestMinimum)
end

function Economy.format(n: number): string
	local suffixes = { "", "K", "M", "B", "T", "Qa", "Qi" }
	local i = 1
	while n >= 1000 and i < #suffixes do
		n /= 1000
		i += 1
	end
	if i == 1 then
		return tostring(math.floor(n))
	end
	return string.format(if n >= 100 then "%.0f%s" else "%.1f%s", math.floor(n * 10) / 10, suffixes[i])
end

return Economy
