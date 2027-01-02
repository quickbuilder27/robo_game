-- Tries to break the game: cheating messages, fake purchases, full servers, sudden shutdowns.
-- Run with: lune run tests/abuse
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local support = require("./support")
local check, disk, control = support.check, support.disk, support.control
local FAR = roblox.Vector3.new(0, 500, 0)

local A = support.startServer("server-A")
local p = A.join(1)
task.wait(0.5)
p.Character.HumanoidRootPart.Position = FAR
local action, tickle = A.remotes.Action.OnServerEvent, A.remotes.Tickle.OnServerEvent

-- 5,000 junk messages of every kind a cheater's program could send
local junk = { 0 / 0, math.huge, -1, 1e308, "", "itch", "ITCH", "coins", "phoenix", "treasure", true, {}, { id = "itch" }, string.rep("x", 10000) }
local verbs = { "buy", "bird", "grow", "quest", "ready", "coins", "__index", 5, {}, false }
for i = 1, 5000 do
	action.fire(p, verbs[math.random(#verbs)], junk[math.random(#junk)])
	tickle.fire(p, junk[math.random(#junk)])
end
action.fire(p)
action.fire({}, "buy", "itch")
task.wait(0.3)
local s = A.state()
check(s.coins == 0 and s.rebirths == 0 and next(s.upgrades) == nil and next(s.birds) == nil, "5,000 junk messages give a cheater nothing")

A.give(p, 500)
local had = A.state().coins
for _ = 1, 500 do action.fire(p, "buy", "lungs") end
task.wait(0.2)
s = A.state()
local spent = 0
for level = 0, s.upgrades.lungs - 1 do spent += A.economy.upgradeCost("lungs", level) end
check(s.coins >= 0 and s.coins + spent == had, "500 rapid buys charge exactly right and never go negative")
A.give(p, 1e15)
for _ = 1, 200 do action.fire(p, "buy", "itch") end
task.wait(0.2)
check(A.state().upgrades.itch == 25, "upgrades stop at their maximum")

-- Another player's treasure
A.skip(30)
task.wait(0.3)
A.skip(2)
local mine = A.remotes.Sneeze.sent[#A.remotes.Sneeze.sent][3]
local thief = A.join(2)
task.wait(0.4)
A.remotes.Collect.sent = {}
for i = 1, 3 do
	thief.Character.HumanoidRootPart.Position = mine[i].position
	task.wait(0.12)
end
check(#A.remotes.Collect.sent == 0, "nobody can take another player's treasure")
A.leave(thief)

-- More players than nests
local crowd = {}
for id = 100, 120 do table.insert(crowd, A.join(id)) end
task.wait(1)
local nests, kicked = {}, 0
for _, other in crowd do
	if other.kicked then kicked += 1 end
	nests[tostring(other:GetAttribute("PlotCenter"))] = true
end
local count = 0
for _ in nests do count += 1 end
check(kicked == 0 and count == 21, "a crowded server grows: 22 players, 22 separate nests")
for _, other in crowd do A.leave(other) end
task.wait(0.3)

-- Long endurance: growing up many times keeps numbers sane
for _ = 1, 30 do
	A.give(p, A.economy.growCost(A.debug[p].data.rebirths))
	action.fire(p, "grow")
end
task.wait(0.3)
s = A.state()
check(s.rebirths == 30 and s.coins == s.coins and s.coins < math.huge and #A.economy.format(s.coins) < 12, "30 grow-ups: still fine")

-- Game passes
A.market.PromptGamePassPurchaseFinished.fire(p, 555, true)
A.market.PromptGamePassPurchaseFinished.fire(p, 0, true)
task.wait(0.3)
check(next(A.debug[p].passes) == nil, "a faked pass purchase gives nothing")
control.passCheck = function() return true end
task.wait(2.5)
check(A.debug[p].passes.DoubleCoins == true, "a real pass switches on when Roblox confirms it late")
local tries = 0
control.passCheck = function()
	tries += 1
	if tries == 1 then error("Roblox is having a bad day") end
	return true
end
local buyer = A.join(3)
task.wait(3)
check(A.debug[buyer].passes.DoubleCoins == true, "a pass owner still gets it if Roblox's first check fails")
A.leave(buyer)

-- Player leaves, and the server closes while their save is still on its way
control.saveDelay = 0.6
A.leave(p)
A.close()
check(disk.player_1.lock == nil and disk.player_1.data.rebirths == 30, "shutdown waits for a save in progress")
control.saveDelay = 0

-- A character that never appears is created by the server
local B = support.startServer("server-B")
B.noCharacter = true
local ghost = B.join(9)
task.wait(6.5)
check(ghost.Character ~= nil and ghost:GetAttribute("Arrivals") == 1, "a missing character is created and placed at its nest")
B.noCharacter = false
B.leave(ghost)
task.wait(0.2)

-- Broken data in an old save
disk.player_4 = { data = { coins = "lots", upgrades = { itch = 3 } } }
B.join(4)
task.wait(0.5)
check(B.state().coins == 0 and B.state().upgrades.itch == 3, "damaged save fields are repaired, good ones kept")
print("All abuse checks passed.")
process.exit(0)
