-- Saves that cannot load must never be replaced by an empty one. Slow: waits out the real retries.
-- Run with: lune run tests/outage
local process = require("@lune/process")
local task = require("@lune/task")
local support = require("./support")
local check, disk, control = support.check, support.disk, support.control

disk.player_1 = { data = { coins = 5, rebirths = 1 } }
-- Save system down when joining: never start from zero and overwrite good progress
control.saveBroken = true
local B = support.startServer("server-B")
local unlucky = B.join(1)
task.wait(40) -- it retries for about 39 seconds before giving up
check(unlucky.kicked ~= nil and B.state() == nil, "if saves can't load, the player is asked to rejoin")
control.saveBroken = false
check(disk.player_1.data.rebirths == 1, "their progress is untouched")

print("All outage checks passed.")
process.exit(0)
