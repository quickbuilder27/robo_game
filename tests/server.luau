-- A normal play session: earning, buying, quests, saving, moving between servers.
-- Run with: lune run tests/server
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local support = require("./support")
local check, disk, control = support.check, support.disk, support.control
local AWAY = roblox.Vector3.new(0, 500, 0) -- clear of all treasure

local A = support.startServer("server-A")
local E = A.economy
local p = A.join(1)
local act = A.remotes.Action.OnServerEvent
local function body() return p.Character.HumanoidRootPart end
task.wait(0.4)
check(A.state() ~= nil and A.state().coins == 0, "new player starts with 0 coins")
check(#A.remotes.Sneeze.sent == 0, "dragon waits for the meter")
check((body().Position - roblox.Vector3.new(0, 4, 0)).Magnitude > 50, "player is taken to their own nest")
check(A.workspace.Plots.Plot1:GetAttribute("OwnerId") == 1, "the nest knows its owner")

for _ = 1, 100 do A.remotes.Tickle.OnServerEvent.fire(p) end
task.wait(0.2)
check(p:GetAttribute("Meter") < 60, "auto-clickers are limited")
A.skip(30)
task.wait(0.3)
check(#A.remotes.Sneeze.sent >= 1, "the dragon sneezes by itself")
local drawn = A.remotes.Sneeze.sent[1][3]
check(#drawn == 5, "first sneeze throws 5 treasures")
body().Position = AWAY
task.wait(0.3)
check(#A.remotes.Collect.sent == 0, "treasure cannot be taken mid-air")
A.skip(2)
for _, item in drawn do
	body().Position = item.position
	task.wait(0.15)
end
check(A.state().coins > 0, "walking over treasure pays coins")
check(A.state().funnel == 3, "new-player steps are tracked")
body().Position = AWAY
task.wait(0.2)

local before = A.state().coins
act.fire(p, "grow")
act.fire(p, "buy", "nonsense")
act.fire(p, "bird", "owl")
act.fire(p, "quest", "treasure")
task.wait(0.2)
check(A.state().rebirths == 0 and A.state().coins == before and A.state().bird == "", "nothing is free: no growing, birds or quest rewards without earning them")
act.fire(p, "daily")
act.fire(p, "daily")
task.wait(0.2)
check(A.state().coins - before == E.dailyCoins(E.newData(), 1), "daily gift pays exactly once")
act.fire(p, "buy", "lungs")
task.wait(0.2)
check(A.state().upgrades.lungs == 1, "upgrades can be bought")

-- Quests: finish whichever are active today by feeding real progress
local quests = E.questsFor(E.today(os.time()))
local session = { coins = A.state().coins }
for _, quest in quests do A.state().quests.progress[quest.id] = quest.goal end -- state shares the live table here
act.fire(p, "quest", quests[1].id)
act.fire(p, "quest", quests[1].id)
task.wait(0.2)
check(A.state().coins - session.coins == E.questCoins(A.state()), "a finished quest pays exactly once")

-- Birds
A.give(p, 5000)
act.fire(p, "bird", "parrot")
task.wait(0.2)
check(A.state().bird == "parrot" and A.state().multiplier == 1.25 and p:GetAttribute("Bird") == "parrot", "a bird can be bought, follows you and helps")
local afterBird = A.state().coins
act.fire(p, "bird", "parrot")
task.wait(0.2)
check(A.state().coins == afterBird, "choosing a bird you own is free")

-- Growing up
A.give(p, E.growCost(0))
local rich = A.state().coins
act.fire(p, "grow")
task.wait(0.2)
local s = A.state()
check(s.rebirths == 1 and s.coins == rich - E.growCost(0) and next(s.upgrades) == nil, "growing up charges the price, resets upgrades, keeps extra coins")
check(s.birds.parrot and s.multiplier == 2.5, "birds and the bigger multiplier stay")

A.remotes.State.sent = {}
local friend = A.join(2)
task.wait(0.4)
local boosted = false
for _, sent in A.remotes.State.sent do boosted = boosted or math.abs(sent[1].multiplier - 2.75) < 1e-6 end
check(boosted, "friends in the server give +10%")

-- Falling in the water
body().Position = roblox.Vector3.new(400, -12, 0)
task.wait(0.3)
check(body().Position.Y > 0, "falling in the water brings you home")
body().Position = AWAY
friend.Character.HumanoidRootPart.Position = AWAY

-- Old Grumble: first come, first served
A.remotes.Sneeze.sent = {}
A.skip(215)
task.wait(1.2)
check(A.workspace:GetAttribute("MegaOn") == true, "Old Grumble wakes up on time")
A.skip(3)
task.wait(0.3)
local mega
for _, sent in A.remotes.Sneeze.sent do if sent[1] == nil then mega = sent[3] end end
check(mega ~= nil and #mega == 10, "Old Grumble sneezes more treasure when more players are here")
A.skip(2)
A.remotes.Collect.sent = {}
body().Position = mega[1].position
friend.Character.HumanoidRootPart.Position = mega[1].position
task.wait(0.3)
local takers = {}
for _, sent in A.remotes.Collect.sent do for _, item in sent[2] do takers[item.id] = (takers[item.id] or 0) + 1 end end
check(takers[mega[1].id] == 1, "only one player gets each Grumble treasure")
body().Position = AWAY
friend.Character.HumanoidRootPart.Position = AWAY
A.skip(30)
task.wait(1.3)
check(A.workspace:GetAttribute("MegaOn") == false, "Old Grumble goes back to sleep")
A.leave(friend)
task.wait(0.2)
check(A.workspace.Plots.Plot2:GetAttribute("OwnerId") == 0, "a nest is freed when its player leaves")

-- Session lock: a second server must not load the save while the first owns it
local B = support.startServer("server-B")
local double = B.join(1)
task.wait(1)
check(B.state() == nil, "a second server waits while the first still holds the save")
A.leave(p)
task.wait(0.2)
check(support.board["1"] ~= nil and support.board["1"] >= 5, "leaderboard score is sent")
task.wait(11)
check(B.state() ~= nil and B.state().rebirths == 1 and B.state().birds.parrot and double.kicked == nil, "progress moves to the next server once released")
B.close()
check(disk.player_1.lock == nil and disk.player_1.data.rebirths == 1, "shutdown saves everyone")
print("All server checks passed.")
process.exit(0)
