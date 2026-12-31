-- Checks the game maths and simulates players to see whether the pacing is fun.
-- Run with: lune run tests/economy
local luau = require("@lune/luau")
local fs = require("@lune/fs")

local function load(path, requireFn)
	local env = setmetatable({ script = { Parent = { Config = "config" } }, require = requireFn, Color3 = { fromRGB = function() return {} end } }, { __index = getfenv() })
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env })()
end
local Config = load("src/shared/Config.luau")
local E = load("src/shared/Economy.luau", function() return Config end)

local function check(ok, name)
	assert(ok, "FAILED: " .. name)
	print("ok   " .. name)
end

-- Streaks and offline pay
local DAY = 86400
local d = E.newData()
check(E.dailyReady(d, 100 * DAY) and E.nextStreak(d, 100 * DAY) == 1, "first gift is day 1")
d.lastDay, d.streak = 100, 3
check(not E.dailyReady(d, 100 * DAY + 80000), "no second gift the same day")
check(E.nextStreak(d, 101 * DAY) == 4, "next day continues the streak")
check(E.nextStreak(d, 102 * DAY) == 1, "a missed day restarts the streak")
check(E.dailyCoins(d, 50) == E.dailyCoins(d, 7), "gift stops growing at day 7")
check(E.offlineCoins(E.newData(), 1e9) == 0, "new player gets no offline pay")
d.lastSeen = 1000
check(E.offlineCoins(d, 1000 + 60) == 0, "no offline pay for a quick rejoin")
check(E.offlineCoins(d, 1000 + 8 * 3600) == E.offlineCoins(d, 1000 + 90 * 3600), "offline pay is capped")

-- Saves
check(E.migrate(nil).coins == 0, "missing save becomes a new one")
local m = E.migrate({ coins = 5, rebirths = "bad" })
check(m.coins == 5 and m.rebirths == 0 and m.streak == 0, "old or damaged saves are repaired")

-- Gems and numbers
for _, luck in { 1, 3, 6 } do
	local sum, counts, chances = 0, {}, E.gemChances(luck)
	for _, c in chances do sum += c end
	for _ = 1, 200000 do local t = E.pickGem(math.random(), luck) counts[t] = (counts[t] or 0) + 1 end
	check(math.abs(sum - 1) < 1e-9, "shown odds add to 100% at luck " .. luck)
	for tier = 1, 4 do assert(math.abs(counts[tier] / 200000 - chances[tier]) < 0.01, "odds shown differ from real odds") end
end
check(E.pickGem(0, 1) == 1 and E.pickGem(0.9999999999, 1) == #Config.Gems, "gem roll covers every tier")
check(E.averageGemValue(3) > E.averageGemValue(1), "luck raises gem value")
check(E.format(999) == "999" and E.format(1500) == "1.5K" and E.format(2.5e6) == "2.5M", "number formatting")

-- Pacing: a player who taps `taps` times a second and picks up 80% of gems, buying the cheapest upgrade.
local function simulate(taps, seed)
	local rng = math.random
	math.randomseed(seed)
	local data, t = E.newData(), 0
	local firstUpgrade, rebirths = nil, {}
	while t < 3 * 3600 and #rebirths < 5 do
		local rate = (Config.PassiveHeat + taps * Config.StokeHeat) * E.heatMultiplier(data)
		t += math.max(Config.MinEruptionGap, 100 / rate)
		for _ = 1, E.gemCount(data) do
			if rng() < 0.8 then
				local gem = Config.Gems[E.pickGem(rng(), E.luck(data))]
				local bonus = if data.index[gem.id] then 0 else E.discoveryBonus(gem)
				data.index[gem.id] = 1
				data.coins += gem.value * E.rebirthMultiplier(data.rebirths) + bonus
			end
		end
		while true do
			if data.coins >= E.rebirthCost(data.rebirths) then
				data.coins -= E.rebirthCost(data.rebirths)
				data.upgrades = {}
				data.rebirths += 1
				table.insert(rebirths, t / 60)
				break
			end
			local best, bestCost
			for _, u in Config.Upgrades do
				local level = E.level(data, u.id)
				local cost = E.upgradeCost(u.id, level)
				if u.id ~= "boots" and level < u.max and cost < E.rebirthCost(data.rebirths) * 0.25 and (not bestCost or cost < bestCost) then
					best, bestCost = u.id, cost
				end
			end
			if not best or data.coins < bestCost then break end
			data.coins -= bestCost
			data.upgrades[best] = E.level(data, best) + 1
			firstUpgrade = firstUpgrade or t
		end
	end
	return firstUpgrade, rebirths
end
for _, taps in { 0.5, 2, 4 } do
	local first, marks = {}, {}
	for seed = 1, 41 do
		local f, r = simulate(taps, seed)
		table.insert(first, f)
		for i = 1, 5 do marks[i] = marks[i] or {} table.insert(marks[i], r[i] or 999) end
	end
	table.sort(first)
	local text = {}
	for i = 1, 5 do table.sort(marks[i]) text[i] = string.format("%.0f", marks[i][21]) end
	print(string.format("pace %.1f taps/s: first upgrade %.0fs, evolutions at minute %s", taps, first[21], table.concat(text, ", ")))
	if taps == 2 then
		check(first[21] < 45, "first upgrade inside 45 seconds")
		check(marks[1][21] > 6 and marks[1][21] < 25, "first evolution between 6 and 25 minutes")
	end
end
