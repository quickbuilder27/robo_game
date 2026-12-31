-- A normal play session: earning, buying, saving, moving between servers.
-- Run with: lune run tests/server
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local support = require("./support")
local startServer, check, disk, control = support.startServer, support.check, support.disk, support.control

local A = startServer("server-A")
local p = A.join(1)
task.wait(0.4)
check(A.state() ~= nil and A.state().coins == 0, "new player starts with 0 coins")
check(#A.remotes.Erupt.sent == 0, "volcano waits for heat")

for _ = 1, 100 do A.remotes.Stoke.OnServerEvent.fire(p) end
task.wait(0.2)
check(p:GetAttribute("Heat") < 60, "auto-clickers are limited")
A.skip(30)
task.wait(0.3)
check(#A.remotes.Erupt.sent >= 1, "a hot volcano erupts")
local drawn = A.remotes.Erupt.sent[1][3]
check(#drawn == 5, "first eruption throws 5 gems")
task.wait(0.3)
check(#A.remotes.Collect.sent == 0, "gems cannot be taken mid-air")
A.skip(2)
for _, gem in drawn do
	p.Character.HumanoidRootPart.Position = gem.position
	task.wait(0.15)
end
check(A.state().coins > 0, "walking over gems pays coins")

p.Character.HumanoidRootPart.Position = roblox.Vector3.new(0, 500, 0) -- stand clear of gems
task.wait(0.2)
local before = A.state().coins
A.remotes.Action.OnServerEvent.fire(p, "rebirth")
A.remotes.Action.OnServerEvent.fire(p, "buy", "nonsense")
A.remotes.Action.OnServerEvent.fire(p, "buy", { 1 })
task.wait(0.2)
check(A.state().rebirths == 0 and A.state().coins == before, "cannot evolve or buy junk without paying")

A.remotes.Action.OnServerEvent.fire(p, "daily")
A.remotes.Action.OnServerEvent.fire(p, "daily")
task.wait(0.2)
local gift = A.state().coins - before
check(gift == A.economy.dailyCoins(A.economy.newData(), 1), "daily gift pays exactly once")
A.remotes.Action.OnServerEvent.fire(p, "buy", "power")
task.wait(0.2)
check(A.state().upgrades.power == 1, "upgrades can be bought")

local receipt = { PlayerId = 1, PurchaseId = "r1", ProductId = 777 }
local coins = A.state().coins
control.saveBroken = true
check(A.market.ProcessReceipt(receipt) == "no", "a purchase is not confirmed while saving is down")
control.saveBroken = false
check(A.market.ProcessReceipt(receipt) == "yes", "the purchase confirms on retry")
check(A.market.ProcessReceipt(receipt) == "yes", "a repeated receipt is accepted")
task.wait(0.2)
check(A.state().coins - coins == A.economy.packCoins(A.state(), 30, 2000), "coins for it are given only once")
check(A.market.ProcessReceipt({ PlayerId = 1, PurchaseId = "r2", ProductId = 1 }) == "no", "unknown products are not confirmed")

A.remotes.State.sent = {}
local friend = A.join(2)
task.wait(0.4)
local boosted = false
for _, sent in A.remotes.State.sent do boosted = boosted or math.abs(sent[1].multiplier - 1.1) < 1e-6 end
check(boosted, "friends in the server give +10%")
A.leave(friend)
task.wait(0.3)

A.skip(270) -- 32 seconds were already skipped above
task.wait(0.3)
check(A.workspace:GetAttribute("MegaOn") == true, "Mega Eruption starts after 5 minutes")

-- Session lock: a second server must not load the save while the first owns it
local B = startServer("server-B")
local double = B.join(1)
task.wait(1)
check(B.state() == nil, "a second server waits while the first still holds the save")
A.leave(p)
task.wait(12)
check(B.state() ~= nil and B.state().upgrades.power == 1 and double.kicked == nil, "progress moves to the next server once released")
B.close()
check(disk.player_1.lock == nil and disk.player_1.data.upgrades.power == 1, "shutdown saves everyone")
print("All server checks passed.")
process.exit(0)
