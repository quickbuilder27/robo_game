-- Tries to break the game: cheating messages, fake purchases, failing saves, sudden shutdowns.
-- Run with: lune run tests/abuse
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local support = require("./support")
local check, disk, control = support.check, support.disk, support.control

local FAR = roblox.Vector3.new(0, 500, 0)
local A = support.startServer("server-A")
local p = A.join(1)
p.Character.HumanoidRootPart.Position = FAR
task.wait(0.5)
p.Character.HumanoidRootPart.Position = FAR
local action, stoke = A.remotes.Action.OnServerEvent, A.remotes.Stoke.OnServerEvent

-- 3,000 junk messages of every kind a cheater's program could send
local junk = { 0 / 0, math.huge, -1, 1e308, "", "heat", "HEAT", "coins", true, {}, { id = "heat" }, "rebirth", string.rep("x", 10000) }
for i = 1, 3000 do
	local act = ({ "buy", "rebirth", "ready", "daily", "coins", 5, {}, false })[math.random(8)]
	if act ~= "daily" then action.fire(p, act, junk[math.random(#junk)]) end
	stoke.fire(p, junk[math.random(#junk)])
end
action.fire(p)
task.wait(0.3)
local s = A.state()
check(s.coins == 0 and s.rebirths == 0 and next(s.upgrades) == nil, "3,000 junk messages give a cheater nothing")

-- Spending: hammer Buy with limited coins
action.fire(p, "daily")
task.wait(0.2)
local had = A.state().coins
for _ = 1, 500 do action.fire(p, "buy", "power") end
task.wait(0.2)
s = A.state()
local spent = 0
for level = 0, s.upgrades.power - 1 do spent += A.economy.upgradeCost("power", level) end
check(s.coins >= 0 and s.coins + spent == had, "500 rapid buys charge exactly right and never go negative")

-- Another player's gems
A.skip(30)
task.wait(0.3)
A.skip(2)
local mine = A.remotes.Erupt.sent[#A.remotes.Erupt.sent][3]
local thief = A.join(2)
task.wait(0.4)
local got = #A.remotes.Collect.sent
for i = 1, 3 do
	thief.Character.HumanoidRootPart.Position = mine[i].position
	task.wait(0.12)
end
check(#A.remotes.Collect.sent == got, "nobody can take another player's gems")
A.leave(thief)

-- Game passes
A.market.PromptGamePassPurchaseFinished.fire(p, 555, true)
task.wait(0.3)
check(not A.state().passes.DoubleCoins, "a faked pass purchase gives nothing")
control.passCheck = function() return true end
task.wait(2.5)
check(A.state().passes.DoubleCoins == true, "a real pass switches on when Roblox confirms it late")
local tries = 0
control.passCheck = function()
	tries += 1
	if tries == 1 then error("Roblox is having a bad day") end
	return true
end
local buyer = A.join(3)
task.wait(3)
check(A.state().passes.DoubleCoins == true, "a pass owner still gets it if Roblox's first check fails")
A.leave(buyer)

-- Evolving keeps coins above the price
local receipt = { PlayerId = 1, ProductId = 777 }
A.config.Products[1].minimum = 50000
receipt.PurchaseId = "big"
assert(A.market.ProcessReceipt(receipt) == "yes")
task.wait(0.2)
action.fire(p, "ready")
task.wait(0.2)
local rich = A.state().coins
action.fire(p, "rebirth")
task.wait(0.2)
check(A.state().rebirths == 1 and A.state().coins == rich - A.economy.rebirthCost(0), "evolving keeps leftover coins")

-- Player leaves, and the server closes while their save is still on its way
control.saveDelay = 0.6
A.leave(p)
A.close()
check(disk.player_1.lock == nil and disk.player_1.data.rebirths == 1, "shutdown waits for a save in progress")
control.saveDelay = 0

-- Save system down when joining: never start from zero and overwrite good progress
control.saveBroken = true
local B = support.startServer("server-B")
local unlucky = B.join(1)
task.wait(40) -- it retries for about 39 seconds before giving up
check(unlucky.kicked ~= nil and B.state() == nil, "if saves can't load, the player is asked to rejoin")
control.saveBroken = false
check(disk.player_1.data.rebirths == 1, "their progress is untouched")

-- Broken data in an old save
disk.player_4 = { data = { coins = "lots", upgrades = { heat = 3 } } }
B.join(4)
task.wait(0.5)
check(B.state().coins == 0 and B.state().upgrades.heat == 3, "damaged save fields are repaired, good ones kept")
print("All abuse checks passed.")
process.exit(0)
