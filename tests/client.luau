-- Runs the REAL screen code and map builder using Roblox's own property database,
-- so a misspelled property or a broken button fails here instead of in the game.
-- It cannot judge how things LOOK: only a playtest in Studio can.
-- Run with: lune run tests/client
local luau = require("@lune/luau")
local fs = require("@lune/fs")
local task = require("@lune/task")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local function check(ok, name)
	if not ok then
		print("FAILED: " .. name)
		process.exit(1)
	end
	print("ok   " .. name)
end

local signals = {}
local function signalFor(instance, name)
	for _, entry in signals do
		if entry.instance == instance and entry.name == name then return entry.signal end
	end
	local handlers = {}
	local signal = {
		Connect = function(_, fn) table.insert(handlers, fn) end,
		fire = function(...) for _, fn in handlers do fn(...) end end,
	}
	table.insert(signals, { instance = instance, name = name, signal = signal })
	return signal
end
local sent = {}
local function event(class, name)
	roblox.implementProperty(class, name, function(self) return signalFor(self, name) end)
end
event("GuiButton", "Activated")
event("RemoteEvent", "OnClientEvent")
roblox.implementMethod("Instance", "GetPropertyChangedSignal", function(self, name) return signalFor(self, "Changed" .. name) end)
roblox.implementMethod("Instance", "WaitForChild", function(self, name) return assert(self:FindFirstChild(name), "missing " .. name) end)
roblox.implementMethod("RemoteEvent", "FireServer", function(self, ...) table.insert(sent, { self.Name, ... }) end)
roblox.implementMethod("Sound", "Play", function() end)

local new = roblox.Instance.new
local function named(class, name, parent)
	local item = new(class)
	item.Name = name
	item.Parent = parent
	return item
end
local game = new("DataModel")
local replicated = game:GetService("ReplicatedStorage")
local workspace = game:GetService("Workspace")
local shared = named("Folder", "Shared", replicated)
local remotes = named("Folder", "Remotes", replicated)
for _, name in { "State", "Erupt", "Collect", "Toast", "Stoke", "Action" } do named("RemoteEvent", name, remotes) end
local player = named("Folder", "Me", nil)
local playerGui = named("Folder", "PlayerGui", player)

local input, prompts, frame = signalFor(player, "input"), {}, signalFor(player, "frame")
local services = {
	Debris = { AddItem = function() end },
	MarketplaceService = {
		PromptGamePassPurchase = function(_, _, id) table.insert(prompts, id) end,
		PromptProductPurchase = function(_, _, id) table.insert(prompts, id) end,
	},
	Players = { LocalPlayer = player, MaxPlayers = 8 },
	ReplicatedStorage = replicated,
	RunService = { RenderStepped = frame },
	SoundService = game:GetService("SoundService"),
	TweenService = { Create = function() return { Play = function() end } end },
	UserInputService = { InputBegan = input },
}
local env, modules = nil, {}
local function run(path, script)
	local scope = table.clone(env)
	scope.script = script
	-- There is no real screen here, so pretend to be a phone.
	local source = fs.readFile(path):gsub("gui%.AbsoluteSize\n", "Vector2.new(844, 390)\n")
	return luau.load(luau.compile(source), { debugName = path, environment = scope })()
end
local paths = { Config = "src/shared/Config.luau", Economy = "src/shared/Economy.luau" }
for name in paths do named("ModuleScript", name, shared) end
env = {
	game = { GetService = function(_, name) return assert(services[name], "no fake for " .. name) end },
	workspace = workspace, Instance = roblox.Instance, Enum = roblox.Enum,
	Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, CFrame = roblox.CFrame, Color3 = roblox.Color3,
	UDim = roblox.UDim, UDim2 = roblox.UDim2, TweenInfo = { new = function() return {} end },
	require = function(module)
		modules[module.Name] = modules[module.Name] or run(paths[module.Name], module)
		return modules[module.Name]
	end,
}
local Config = env.require(shared.Config)
Config.GamePasses.DoubleCoins = 11
Config.Products[1].id = 22

local plots = run("src/server/Plots.luau", nil)
plots.build()
for rebirths = 0, 12 do
	local plot = assert(plots.claim({ DisplayName = "Tester" }))
	plots.redraw(plot, rebirths)
	assert(plot.innerRadius < Config.PlotSize / 2 - 8, "volcano leaves no room for gems")
	plots.release(plot)
end
for i = 1, 8 do check(#workspace.Map["Volcano" .. i]:GetChildren() == 0, "free plot " .. i .. " is empty ground") end
check(#workspace.Map:GetChildren() > 16, "map builds, and volcanoes redraw at every evolution")

run("src/client/Main.client.luau", nil)
check(sent[1][1] == "Action" and sent[1][2] == "ready", "screen loads and asks for data")

local function findButton(text)
	for _, item in playerGui:GetDescendants() do
		if item.ClassName == "TextButton" and item.Text == text then return item end
	end
	return nil
end
local function press(text)
	local target = findButton(text)
	check(target ~= nil, "button exists: " .. text)
	signalFor(target, "Activated").fire()
end
local function hasText(text)
	for _, item in playerGui:GetDescendants() do
		if item.ClassName == "TextLabel" and item.Text:find(text, 1, true) then return true end
	end
	return false
end
local state = {
	coins = 20, rebirths = 0, upgrades = {}, index = { quartz = 3 }, streak = 0, funnel = 1,
	dailyReady = true, dailyStreak = 1, multiplier = 1, passes = {},
}
local stateEvent = signalFor(remotes.State, "OnClientEvent")
stateEvent.fire(state)
check(hasText("Tap STOKE to make"), "new players get a first hint")
press("STOKE!")
check(sent[#sent][1] == "Stoke", "STOKE reaches the server")
press("Upgrades")
local buy = findButton("15")
state = table.clone(state)
state.coins = 21
stateEvent.fire(state)
workspace:SetAttribute("MegaSeconds", 125)
task.wait(0.4)
frame.fire(0.016)
check(findButton("15") == buy, "buttons are not replaced while coins tick up")
check(hasText("Mega Eruption in 2:05"), "Mega countdown shows")
press("15")
check(sent[#sent][2] == "buy" and sent[#sent][3] == "heat", "buying an upgrade reaches the server")
state = table.clone(state)
state.upgrades = { heat = 1 }
stateEvent.fire(state)
task.wait(0.4)
frame.fire(0.016)
check(hasText("Hotter Core  Lv 1"), "panel updates after buying")
press("Gems")
check(hasText("Quartz") and hasText("???") and hasText("63."), "collection shows found and missing gems, with odds")
press("Gift")
press("CLAIM")
check(sent[#sent][2] == "daily", "gift claim reaches the server")
state = table.clone(state)
state.coins, state.funnel = 1e6, 4
stateEvent.fire(state)
press("Evolve")
press("EVOLVE!")
check(sent[#sent][2] == "rebirth", "evolve reaches the server")
press("Shop")
press("View")
check(#prompts == 1, "shop opens the Roblox purchase window")

local drawn = {}
for tier = 1, #Config.Gems do
	drawn[tier] = { id = tier, tier = tier, position = roblox.Vector3.new(tier, 0, 0), flight = 1 }
end
signalFor(remotes.Erupt, "OnClientEvent").fire(player, roblox.Vector3.new(0, 15, 0), drawn, false)
frame.fire(0.016)
check(#workspace.GemVisuals:GetChildren() == #Config.Gems, "erupted gems are drawn")
signalFor(remotes.Collect, "OnClientEvent").fire({}, { { id = 1, coins = 1 } })
check(#workspace.GemVisuals:GetChildren() == #Config.Gems - 1, "collected gems disappear")
signalFor(remotes.Toast, "OnClientEvent").fire("Hello", 3)
print("All screen checks passed.")
process.exit(0)
