-- Plays the REAL server code against a small pretend Roblox (fake players, shop and save system).
-- It does not replace a playtest in Studio: visuals and controls are not covered.
-- Run with: lune run tests/server
local luau = require("@lune/luau")
local fs = require("@lune/fs")
local task = require("@lune/task")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local function check(ok, name)
	if not ok then
		print("FAILED: " .. name)
		process.exit(1) -- the game loop runs forever, so stop explicitly
	end
	print("ok   " .. name)
end

local function signal()
	local handlers = {}
	return {
		Connect = function(_, fn) table.insert(handlers, fn) end,
		fire = function(...) for _, fn in handlers do task.spawn(fn, ...) end end,
	}
end

-- Fake instances: plain tables with the handful of methods the server uses.
local Fake = {}
local function new(class)
	local self = { ClassName = class, _children = {}, _attributes = {}, _parent = nil, Name = class }
	if class == "RemoteEvent" then
		self.OnServerEvent = signal()
		self.sent = {}
	end
	return setmetatable(self, Fake)
end
local methods = {
	FindFirstChild = function(self, name) for _, c in self._children do if c.Name == name then return c end end return nil end,
	FindFirstChildOfClass = function(self, class) for _, c in self._children do if c.ClassName == class then return c end end return nil end,
	WaitForChild = function(self, name) return assert(self:FindFirstChild(name), "missing child " .. name) end,
	ClearAllChildren = function(self) self._children = {} end,
	SetAttribute = function(self, k, v) self._attributes[k] = v end,
	GetAttribute = function(self, k) return self._attributes[k] end,
	FireClient = function(self, _, ...) table.insert(self.sent, { ... }) end,
	FireAllClients = function(self, ...) table.insert(self.sent, { ... }) end,
	PivotTo = function(self, cf) self:FindFirstChild("HumanoidRootPart").Position = cf.Position end,
}
Fake.__index = function(self, key)
	if key == "Parent" then return rawget(self, "_parent") end
	return methods[key] or (rawget(self, "_children") and methods.FindFirstChild(self, key))
end
Fake.__newindex = function(self, key, value)
	if key == "Parent" then
		rawset(self, "_parent", value)
		if value then table.insert(value._children, self) end
	elseif key == "CFrame" then
		rawset(self, "CFrame", value)
		rawset(self, "Position", value.Position)
	else
		rawset(self, key, value)
	end
end

-- Fake save system, shared by every pretend server. Values are deep-copied like the real one.
local disk = {}
local saveBroken = false
local function copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in v do out[k] = copy(x) end
	return out
end

local function startServer(serverId)
	local clockOffset = 0
	local services = {}
	local Players = new("Players")
	Players.MaxPlayers = 8
	Players.PlayerAdded, Players.PlayerRemoving = signal(), signal()
	local online = {}
	Players.GetPlayers = function() return online end
	Players.GetPlayerByUserId = function(_, id) for _, p in online do if p.UserId == id then return p end end return nil end
	services.Players = Players
	services.ReplicatedStorage = new("ReplicatedStorage")
	services.HttpService = { GenerateGUID = function() return serverId end }
	services.RunService = { IsStudio = function() return false end }
	services.AnalyticsService = { LogOnboardingFunnelStepEvent = function() end }
	services.MarketplaceService = { PromptGamePassPurchaseFinished = signal(), UserOwnsGamePassAsync = function() return false end }
	services.DataStoreService = { GetDataStore = function()
		return { UpdateAsync = function(_, key, fn)
			if saveBroken then error("save system down") end
			local result = fn(copy(disk[key]))
			if result ~= nil then disk[key] = copy(result) end
			return result
		end }
	end }
	local closing = {}
	local env
	local cache = {}
	local function module(name, path)
		local m = new("ModuleScript")
		m.Name = name
		rawset(m, "path", path)
		return m
	end
	local function run(path, script)
		local scope = table.clone(env) -- flat copy: the loader only sees direct keys
		scope.script = script
		return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = scope })
	end
	env = {
		game = {
			GetService = function(_, name) return assert(services[name], "no fake for " .. name) end,
			BindToClose = function(_, fn) table.insert(closing, fn) end,
		},
		workspace = new("Workspace"),
		Instance = { new = new },
		Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, CFrame = roblox.CFrame,
		Color3 = roblox.Color3, UDim2 = roblox.UDim2, Enum = setmetatable({ ProductPurchaseDecision = { NotProcessedYet = "no", PurchaseGranted = "yes" } }, { __index = function(_, k) return roblox.Enum[k] end }),
		Random = { new = function() return { NextNumber = function(_, a, b) return if a then a + math.random() * (b - a) else math.random() end } end },
		task = task,
		warn = function() end,
		os = { clock = function() return os.clock() + clockOffset end, time = function() return os.time() + math.floor(clockOffset) end },
		require = function(m)
			if cache[m] == nil then cache[m] = run(rawget(m, "path"), m)() end
			return cache[m]
		end,
	}

	local shared = new("Folder")
	shared.Name = "Shared"
	shared.Parent = services.ReplicatedStorage
	module("Config", "src/shared/Config.luau").Parent = shared
	module("Economy", "src/shared/Economy.luau").Parent = shared
	local server = new("Folder")
	module("PlayerData", "src/server/PlayerData.luau").Parent = server
	module("Plots", "src/server/Plots.luau").Parent = server
	local main = new("Script")
	main.Parent = server

	local config = env.require(shared.Config)
	config.Products[1].id = 777
	local thread = task.spawn(run("src/server/Main.server.luau", main))
	task.wait(0.1)
	local remotes = services.ReplicatedStorage.Remotes

	local api = { remotes = remotes, config = config, economy = env.require(shared.Economy), market = services.MarketplaceService, workspace = env.workspace }
	function api.join(id)
		local p = new("Player")
		p.UserId, p.DisplayName, p.CharacterAdded = id, "Tester" .. id, signal()
		p.IsFriendsWithAsync = function() return true end
		p.Kick = function(_, why) rawset(p, "kicked", why) end
		rawset(p, "_parent", Players)
		local character = new("Model")
		local rootPart = new("Part")
		rootPart.Name = "HumanoidRootPart"
		rootPart.Position = roblox.Vector3.new(0, 3, 0)
		rootPart.Parent = character
		new("Humanoid").Parent = character
		rawset(p, "Character", character)
		table.insert(online, p)
		Players.PlayerAdded.fire(p)
		return p
	end
	function api.leave(p)
		rawset(p, "_parent", nil)
		table.remove(online, table.find(online, p))
		Players.PlayerRemoving.fire(p)
	end
	function api.skip(seconds) clockOffset += seconds end
	function api.state() local sent = remotes.State.sent return sent[#sent] and sent[#sent][1] end
	function api.crash() pcall(task.cancel, thread) end
	function api.close() for _, fn in closing do fn() end end
	return api
end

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
saveBroken = true
check(A.market.ProcessReceipt(receipt) == "no", "a purchase is not confirmed while saving is down")
saveBroken = false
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
