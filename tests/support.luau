-- Shared by server.luau and abuse.luau: runs the REAL server code against a small pretend Roblox (fake players, shop and save system).
-- It does not replace a playtest in Studio: visuals and controls are not covered.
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
	GetChildren = function(self) return self._children end,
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
local disk, board = {}, {}
local control = { saveBroken = false, saveDelay = 0, passCheck = function() return false end }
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
	Players.GetNameFromUserIdAsync = function(_, id) return "Tester" .. id end
	services.Players = Players
	services.ReplicatedStorage = new("ReplicatedStorage")
	services.HttpService = { GenerateGUID = function() return serverId end }
	services.RunService = { IsStudio = function() return false end }
	services.AnalyticsService = { LogOnboardingFunnelStepEvent = function() end }
	services.MarketplaceService = { PromptGamePassPurchaseFinished = signal(), UserOwnsGamePassAsync = function(_, _, id) return control.passCheck(id) end }
	services.DataStoreService = { GetOrderedDataStore = function()
		return {
			SetAsync = function(_, key, value) if control.saveBroken then error("down") end board[key] = value end,
			GetSortedAsync = function() return { GetCurrentPage = function()
				local page = {}
				for key, value in board do table.insert(page, { key = key, value = value }) end
				table.sort(page, function(a, b) return a.value > b.value end)
				return page
			end } end,
		}
	end, GetDataStore = function()
		return { UpdateAsync = function(_, key, fn)
			if control.saveDelay > 0 then task.wait(control.saveDelay) end
			if control.saveBroken then error("save system down") end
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
		local source = fs.readFile(path)
		if path:find("Main.server") then -- let tests reach the live sessions
			source = source:gsub("local sessions: [^\n]+= {}\n", "%0TEST_SESSIONS(sessions)\n", 1)
		end
		return luau.load(luau.compile(source), { debugName = path, environment = scope })
	end
	local debug = {}
	env = {
		TEST_SESSIONS = function(live) debug.sessions = live end,
		game = {
			GetService = function(_, name) return assert(services[name], "no fake for " .. name) end,
			BindToClose = function(_, fn) table.insert(closing, fn) end,
		},
		workspace = new("Workspace"),
		Instance = { new = new },
		Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, CFrame = require("./cframe"),
		Color3 = roblox.Color3, ColorSequence = roblox.ColorSequence, NumberRange = roblox.NumberRange, UDim2 = roblox.UDim2, UDim = roblox.UDim, Enum = roblox.Enum,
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
	module("Dragon", "src/shared/Dragon.luau").Parent = shared
	local server = new("Folder")
	module("PlayerData", "src/server/PlayerData.luau").Parent = server
	module("Plots", "src/server/Plots.luau").Parent = server
	module("Leaderboard", "src/server/Leaderboard.luau").Parent = server
	local world, boardPart = new("Folder"), new("Part")
	world.Name, boardPart.Name = "World", "Board"
	boardPart.Parent = world
	world.Parent = env.workspace
	local main = new("Script")
	main.Parent = server

	local config = env.require(shared.Config)
	config.GamePasses.DoubleCoins = 555
	local thread = task.spawn(run("src/server/Main.server.luau", main))
	task.wait(0.1)
	local remotes = services.ReplicatedStorage.Remotes

	local api = { remotes = remotes, config = config, economy = env.require(shared.Economy), market = services.MarketplaceService, workspace = env.workspace, debug = debug.sessions }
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
		if not api.noCharacter then rawset(p, "Character", character) end
		p.LoadCharacterAsync = function() rawset(p, "Character", character) p.CharacterAdded.fire(character) end
		table.insert(online, p)
		Players.PlayerAdded.fire(p)
		return p
	end
	function api.leave(p)
		rawset(p, "_parent", nil)
		table.remove(online, table.find(online, p))
		Players.PlayerRemoving.fire(p)
	end
	-- Test-only money: the save tables are reached through the state the server sends.
	function api.give(p, amount)
		remotes.State.sent = {}
		api.debug[p].data.coins += amount
		api.debug[p].dirty = true
		task.wait(0.2)
	end
	function api.skip(seconds) clockOffset += seconds end
	function api.state() local sent = remotes.State.sent return sent[#sent] and sent[#sent][1] end
	function api.crash() pcall(task.cancel, thread) end
	function api.close() for _, fn in closing do fn() end end
	return api
end

return { startServer = startServer, check = check, disk = disk, board = board, control = control }
