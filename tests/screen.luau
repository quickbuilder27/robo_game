-- Shared by client.luau and tools/preview: runs the REAL screen code on top of Roblox's own
-- property database, so a misspelled property or a broken button fails here, not in the game.
local luau = require("@lune/luau")
local fs = require("@lune/fs")
local task = require("@lune/task")
local roblox = require("@lune/roblox")
local CFrame = require("./cframe")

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
local sent, prompts = {}, {}
local method, property = roblox.implementMethod, roblox.implementProperty
property("GuiButton", "Activated", function(self) return signalFor(self, "Activated") end)
property("RemoteEvent", "OnClientEvent", function(self) return signalFor(self, "OnClientEvent") end)
method("Instance", "GetPropertyChangedSignal", function(self, name) return signalFor(self, "Changed" .. name) end)
method("Instance", "GetAttributeChangedSignal", function(self, name) return signalFor(self, "Attr" .. name) end)
method("Instance", "WaitForChild", function(self, name) return assert(self:FindFirstChild(name), "missing " .. name) end)
method("RemoteEvent", "FireServer", function(self, ...) table.insert(sent, { self.Name, ... }) end)
local played = {} -- there are no speakers here: remember what was played instead
method("Sound", "Play", function(self) self.Playing = true played[self.Name] = (played[self.Name] or 0) + 1 end)
method("Sound", "Stop", function(self) self.Playing = false end)
method("Model", "PivotTo", function(self, target)
	local core = self.PrimaryPart.CFrame
	for _, part in self:GetChildren() do
		if part:IsA("BasePart") then part.CFrame = target * core:ToObjectSpace(part.CFrame) end
	end
end)

return function(screenX, screenY)
	local new = roblox.Instance.new
	local function named(class, name, parent)
		local item = new(class)
		item.Name = name
		item.Parent = parent
		return item
	end
	local game = new("DataModel")
	local replicated, workspace = game:GetService("ReplicatedStorage"), game:GetService("Workspace")
	local shared, remotes = named("Folder", "Shared", replicated), named("Folder", "Remotes", replicated)
	for _, name in { "State", "Sneeze", "Collect", "Toast", "Tickle", "Action" } do named("RemoteEvent", name, remotes) end
	roblox.deserializeModel(fs.readFile("assets/World.rbxm"))[1].Parent = workspace

	local folder = named("Folder", "Me", game:GetService("Players"))
	local playerGui = named("Folder", "PlayerGui", folder)
	-- A stand-in Player: a table, because tests need to set Character freely.
	local attributes = {}
	local player = {
		UserId = 1, DisplayName = "You", Parent = folder,
		WaitForChild = function(_, name) return folder:FindFirstChild(name) end,
		GetAttribute = function(_, name) return attributes[name] end,
		SetAttribute = function(_, name, value) attributes[name] = value end,
		GetAttributeChangedSignal = function(_, name) return signalFor(folder, "Attr" .. name) end,
	}
	local input, frame, others = signalFor(folder, "input"), signalFor(folder, "frame"), {}
	local api
	local clock = 0
	local services = {
		Debris = { AddItem = function() end },
		MarketplaceService = { PromptGamePassPurchase = function(_, _, id) table.insert(prompts, id) end },
		Players = { LocalPlayer = player, GetPlayers = function()
			local list = { player }
			for _, other in others do table.insert(list, other) end
			return list
		end },
		ReplicatedStorage = replicated,
		RunService = { RenderStepped = frame, BindToRenderStep = function(_, _, priority, fn)
			assert(priority == 201, "must run right after Roblox's camera")
			frame:Connect(fn)
		end },
		ContentProvider = { PreloadAsync = function() end }, VRService = { VREnabled = false },
		SocialService = { CanSendGameInviteAsync = function() return true end, PromptGameInvite = function() table.insert(prompts, "invite") end },
		SoundService = game:GetService("SoundService"),
		-- Jump straight to part-way through, so the preview shows effects mid-flight.
		TweenService = { Create = function(_, item, _, goal)
			return { Play = function()
				for name, value in goal do
					local ok, from = pcall(function() return item[name] end)
					if ok and typeof(value) == "number" then item[name] = from + (value - from) * 0.35
					elseif ok and item:IsA("BasePart") then item[name] = from:Lerp(value, 0.6)
					else item[name] = value end
				end
			end }
		end },
		UserInputService = { InputBegan = input, KeyboardEnabled = screenX > 1000 },
	}
	local env, modules = nil, {}
	local function run(path, script)
		local scope = table.clone(env)
		scope.script = script
		-- There is no real window here, so the screen size is filled in.
		local source = fs.readFile(path):gsub("gui%.AbsoluteSize\n", `Vector2.new({screenX}, {screenY})\n`)
		return luau.load(luau.compile(source), { debugName = path, environment = scope })()
	end
	local paths = { Config = "src/shared/Config.luau", Economy = "src/shared/Economy.luau", Dragon = "src/shared/Dragon.luau" }
	for name in paths do named("ModuleScript", name, shared) end
	env = {
		task = task, game = { GetService = function(_, name) return assert(services[name], "no fake for " .. name) end },
		workspace = workspace, Instance = { new = function(class)
			local item = new(class)
			if class == "Sound" then item.IsLoaded = true end
			return item
		end }, Enum = roblox.Enum,
		Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, CFrame = CFrame, Color3 = roblox.Color3,
		UDim = roblox.UDim, UDim2 = roblox.UDim2, TweenInfo = { new = function() return {} end },
		os = { clock = function() return clock end, time = os.time },
		require = function(module)
			modules[module.Name] = modules[module.Name] or run(paths[module.Name], module)
			return modules[module.Name]
		end,
	}

	api = {
		game = game, workspace = workspace, player = player, gui = playerGui, remotes = remotes, sent = sent, prompts = prompts, played = played,
		others = others, Config = env.require(shared.Config), Economy = env.require(shared.Economy), roblox = roblox, named = named,
		plots = run("src/server/Plots.luau", nil),
	}
	function api.start() run("src/client/Main.client.luau", nil) end
	function api.fire(name, ...) signalFor(remotes:FindFirstChild(name), "OnClientEvent").fire(...) end
	function api.arrive() signalFor(folder, "AttrArrivals").fire() end
	function api.key(code) input.fire({ KeyCode = code }, false) end
	function api.step(seconds)
		for _ = 1, math.ceil(seconds * 30) do
			clock += 1 / 30
			frame.fire(1 / 30)
		end
	end
	function api.find(text)
		for _, item in playerGui:GetDescendants() do
			if item.ClassName == "TextButton" and item.Text == text then return item end
		end
		return nil
	end
	function api.press(text)
		local target = assert(api.find(text), "no button: " .. text)
		signalFor(target, "Activated").fire()
	end
	function api.shows(text)
		for _, item in playerGui:GetDescendants() do
			if item.ClassName == "TextLabel" and item.Text:find(text, 1, true) then return true end
		end
		return false
	end
	function api.character(owner, at)
		local character = named("Model", "Avatar", workspace)
		local torso = named("Part", "HumanoidRootPart", character)
		named("Humanoid", "Humanoid", character)
		torso.Size, torso.CFrame, torso.Position = roblox.Vector3.new(2, 2, 1), at, at.Position
		torso.Transparency = 1
		owner.Character = character
		return torso
	end
	function api.state(changes)
		local state = {
			coins = 0, rebirths = 0, upgrades = {}, index = {}, birds = {}, bird = "", streak = 0, funnel = 1,
			quests = { day = 3, progress = {}, claimed = {} }, dailyReady = true, dailyStreak = 1, multiplier = 1, passes = {},
		}
		for name, value in changes or {} do state[name] = value end
		api.fire("State", state)
		return state
	end
	return api
end
