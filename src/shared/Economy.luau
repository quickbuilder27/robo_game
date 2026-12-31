--!strict
-- Pure game maths: no Roblox services, so tests/ can run it outside Studio.
local Config = require(script.Parent.Config)

export type Data = {
	coins: number,
	rebirths: number,
	upgrades: { [string]: number },
	index: { [string]: number },
	streak: number,
	lastDay: number,
	lastSeen: number,
	funnel: number,
	receipts: { string },
}

local Economy = {}

function Economy.newData(): Data
	return {
		coins = 0, rebirths = 0, upgrades = {}, index = {},
		streak = 0, lastDay = 0, lastSeen = 0, funnel = 0, receipts = {},
	}
end

-- Fill fields added in later versions so old saves keep working.
function Economy.migrate(saved: any): Data
	local data: any = Economy.newData()
	if type(saved) == "table" then
		for key, default in data do
			if type(saved[key]) == type(default) then
				data[key] = saved[key]
			end
		end
	end
	return data
end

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

function Economy.rebirthCost(rebirths: number): number
	return math.floor(Config.RebirthBaseCost * Config.RebirthGrowth ^ rebirths)
end

function Economy.heatMultiplier(data: Data): number
	return 1 + 0.12 * Economy.level(data, "heat")
end

function Economy.gemCount(data: Data): number
	return Config.BaseGems + Economy.level(data, "power")
end

function Economy.luck(data: Data): number
	return 1 + 0.1 * Economy.level(data, "luck")
end

function Economy.walkSpeed(data: Data): number
	return 18 + 1.4 * Economy.level(data, "boots")
end

function Economy.rebirthMultiplier(rebirths: number): number
	return 1 + rebirths
end

local function gemWeight(tier: number, luck: number): number
	return Config.Gems[tier].weight * luck ^ (0.5 * (tier - 1))
end

-- roll is 0..1; returns a tier number (index into Config.Gems)
function Economy.pickGem(roll: number, luck: number): number
	local total = 0
	for tier in Config.Gems do
		total += gemWeight(tier, luck)
	end
	local left = roll * total
	for tier in Config.Gems do
		left -= gemWeight(tier, luck)
		if left < 0 then
			return tier
		end
	end
	return 1
end

-- Real chance (0..1) of each tier, shown to players in the Gems panel.
function Economy.gemChances(luck: number): { number }
	local total, chances = 0, {}
	for tier in Config.Gems do
		total += gemWeight(tier, luck)
	end
	for tier in Config.Gems do
		chances[tier] = gemWeight(tier, luck) / total
	end
	return chances
end

function Economy.averageGemValue(luck: number): number
	local total, sum = 0, 0
	for tier, gem in Config.Gems do
		local weight = gemWeight(tier, luck)
		total += weight
		sum += weight * gem.value
	end
	return sum / total
end

function Economy.discoveryBonus(gem: Config.Gem): number
	return math.min(gem.value * 10, Config.MaxDiscoveryBonus)
end

-- Coins per minute from passive heat alone. Used for offline pay, daily gifts and coin packs.
function Economy.passivePerMinute(data: Data): number
	local eruptions = Config.PassiveHeat * Economy.heatMultiplier(data) * 60 / 100
	return eruptions * Economy.gemCount(data) * Economy.averageGemValue(Economy.luck(data))
		* Economy.rebirthMultiplier(data.rebirths)
end

function Economy.packCoins(data: Data, minutes: number, minimum: number): number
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
	return math.floor(math.max(Config.DailyBase[day], Economy.passivePerMinute(data) * 5 * day))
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
