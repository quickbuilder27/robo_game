--!strict
-- Everything the player sees: buttons, panels, flying treasure, sneezing dragons, birds, sounds.
-- Nothing here can change coins: it only asks the server and draws the answers.
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Economy = require(Shared:WaitForChild("Economy")) :: any

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateEvent = remotes:WaitForChild("State") :: RemoteEvent
local SneezeEvent = remotes:WaitForChild("Sneeze") :: RemoteEvent
local CollectEvent = remotes:WaitForChild("Collect") :: RemoteEvent
local ToastEvent = remotes:WaitForChild("Toast") :: RemoteEvent
local TickleEvent = remotes:WaitForChild("Tickle") :: RemoteEvent
local ActionEvent = remotes:WaitForChild("Action") :: RemoteEvent

local player = Players.LocalPlayer
local state: any = nil

local INK = Color3.fromRGB(45, 35, 75)
local PANEL = Color3.fromRGB(84, 66, 138)
local ROW = Color3.fromRGB(60, 46, 102)
local ORANGE = Color3.fromRGB(255, 140, 40)
local GREEN = Color3.fromRGB(50, 180, 85)
local GREY = Color3.fromRGB(120, 112, 145)
local RED = Color3.fromRGB(225, 70, 75)
local WHITE = Color3.new(1, 1, 1)
local YELLOW = Color3.fromRGB(255, 225, 90)

-- Small UI helpers ---------------------------------------------------------

local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local item: any = Instance.new(class :: any)
	for name, value in props do
		item[name] = value
	end
	item.Parent = parent
	return item
end

local function round(item: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, item)
end

local function label(parent: Instance, text: string, size: UDim2, position: UDim2, textSize: number, extra: { [string]: any }?): TextLabel
	local item = make("TextLabel", {
		Text = text, Size = size, Position = position, TextSize = textSize,
		BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, TextColor3 = WHITE,
		TextStrokeColor3 = INK, TextStrokeTransparency = 0.5, TextWrapped = true,
	}, parent)
	for name, value in extra or {} do
		item[name] = value
	end
	return item
end

local function button(parent: Instance, text: string, size: UDim2, position: UDim2, color: Color3, textSize: number, onClick: () -> ()): TextButton
	local item = make("TextButton", {
		Text = text, Size = size, Position = position, BackgroundColor3 = color, TextSize = textSize,
		Font = Enum.Font.FredokaOne, TextColor3 = WHITE, AutoButtonColor = true, TextWrapped = true,
	}, parent)
	round(item, 12)
	make("UIStroke", { Color = INK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, item)
	item.Activated:Connect(onClick)
	return item
end

-- Sound effects (the ids are in Config) --------------------------------------

local allSounds: { Sound } = {}
local function sound(id: number, volume: number): Sound
	local item = make("Sound", { Name = "Sound" .. id, SoundId = "rbxassetid://" .. id, Volume = volume }, SoundService)
	table.insert(allSounds, item)
	return item
end
local pickupSound = sound(Config.Sounds.pickup, 0.4)
local clickSound = sound(Config.Sounds.tickle, 0.5)
local buySound = sound(Config.Sounds.buy, 0.6)
local growSound = sound(Config.Sounds.grow, 0.7)
local sneezeSounds: { Sound } = {}
for _, id in Config.Sounds.sneezes do
	table.insert(sneezeSounds, sound(id, 0.8))
end

-- Music: cheerful songs in turn, and a chase song while Old Grumble sneezes.
local musicOn = true
local song = sound(Config.Music[1], 0)
local chase = sound(Config.GrumbleMusic, 0)
chase.Looped = true
local songNumber, songStarted = 0, 0
local lastMusicCheck = -10
local function playMusic(now: number, dt: number)
	local mega = workspace:GetAttribute("MegaOn") == true
	if now - lastMusicCheck > 1 then
		lastMusicCheck = now
		-- Finished, or refuses to load: on to the next song. The music can never get stuck.
		if not song.Playing or (not song.IsLoaded and now - songStarted > 15) then
			songNumber = songNumber % #Config.Music + 1
			songStarted = now
			song.SoundId = "rbxassetid://" .. Config.Music[songNumber]
			song.TimePosition = 0
			song:Play()
		end
	end
	if mega and not chase.Playing then
		chase.TimePosition = 0
		chase:Play()
	elseif not mega and chase.Playing and chase.Volume < 0.01 then
		chase:Stop()
	end
	local fade = math.min(dt * 2.5, 1)
	song.Volume += ((if musicOn and not mega then Config.MusicVolume else 0) - song.Volume) * fade
	chase.Volume += ((if musicOn and mega then Config.MusicVolume else 0) - chase.Volume) * fade
end

task.spawn(function() -- load sounds early so the first sneeze is not silent
	pcall(function()
		ContentProvider:PreloadAsync(allSounds)
	end)
	task.wait(15)
	for _, item in allSounds do
		if not item.IsLoaded then
			warn("[Sound] Could not load " .. item.SoundId)
		end
	end
end)

-- Screen layout ------------------------------------------------------------

local gui = make("ScreenGui", { Name = "DragonGui", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))
local root = make("Frame", { Name = "Root", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, gui)

-- The layout is designed for a 560px tall screen, then scaled to fit phones and TVs.
local uiScale = make("UIScale", {}, root)
local function rescale()
	local size = gui.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		return
	end
	local scale = math.clamp(math.min(size.Y / 560, size.X / 620), 0.5, 1.6)
	uiScale.Scale = scale
	root.Size = UDim2.fromScale(1 / scale, 1 / scale)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
rescale()

local coinLabel = label(root, "Waking your dragon...", UDim2.fromOffset(400, 38), UDim2.new(0.5, -200, 0, 4), 34, { TextColor3 = YELLOW, TextStrokeTransparency = 0 })
local bonusLabel = label(root, "", UDim2.fromOffset(360, 18), UDim2.new(0.5, -180, 0, 41), 16, { TextStrokeTransparency = 0 })
local megaLabel = label(root, "", UDim2.fromOffset(400, 24), UDim2.new(0.5, -200, 0, 60), 19, { TextStrokeTransparency = 0 })
local hintLabel = label(root, "", UDim2.fromOffset(480, 34), UDim2.new(0.5, -240, 1, -190), 24, { TextColor3 = YELLOW, TextStrokeTransparency = 0 })

local BAR = UDim2.fromOffset(300, 26)
local meterBar = make("Frame", { Size = BAR, Position = UDim2.new(0.5, 0, 1, -138), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = INK }, root)
round(meterBar, 13)
local meterFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = ORANGE }, meterBar)
round(meterFill, 13)
local meterText = label(meterBar, "", UDim2.fromScale(1, 1), UDim2.new(), 16)

local jiggle = 0
local function tickle()
	TickleEvent:FireServer()
	clickSound:Play()
	jiggle = 1
	meterBar.Size = UDim2.fromOffset(314, 30)
	TweenService:Create(meterBar, TweenInfo.new(0.12), { Size = BAR }):Play()
end
button(root, "TICKLE!", UDim2.fromOffset(210, 76), UDim2.new(0.5, -105, 1, -116), ORANGE, 38, tickle)
label(root, if UserInputService.KeyboardEnabled then "tap fast, or press E" else "tap fast!", UDim2.fromOffset(210, 18), UDim2.new(0.5, -105, 1, -34), 15, { TextStrokeTransparency = 0 })
UserInputService.InputBegan:Connect(function(input: InputObject, typing: boolean)
	if not typing and (input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX) then
		tickle()
	end
end)

-- Pop-up messages
local toastBox = make("Frame", { Size = UDim2.fromOffset(460, 160), Position = UDim2.new(0.5, -230, 0, 92), BackgroundTransparency = 1 }, root)
make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, toastBox)
local toastCount = 0
local toasts: { Instance } = {}
local function toast(text: string, tier: number)
	toastCount += 1
	local item = label(toastBox, text, UDim2.fromOffset(460, 40), UDim2.new(), 17, {
		BackgroundTransparency = 0.1, BackgroundColor3 = INK, LayoutOrder = toastCount, TextColor3 = Config.Treasures[tier].color:Lerp(WHITE, 0.45),
	})
	round(item, 10)
	table.insert(toasts, item)
	if #toasts > 3 then -- never cover the game with messages
		(table.remove(toasts, 1) :: Instance):Destroy()
	end
	Debris:AddItem(item, 5)
end
ToastEvent.OnClientEvent:Connect(toast)

-- Panels -------------------------------------------------------------------

local openName: string? = nil
local panel = make("Frame", { Name = "Panel", Size = UDim2.fromOffset(430, 340), Position = UDim2.new(0.5, -215, 0, 84), BackgroundColor3 = PANEL, Visible = false, ZIndex = 5, Active = true }, root)
round(panel, 16)
make("UIStroke", { Color = INK, Thickness = 4 }, panel)
local panelTitle = label(panel, "", UDim2.fromOffset(330, 44), UDim2.fromOffset(18, 5), 28, { TextXAlignment = Enum.TextXAlignment.Left })
local body = make("ScrollingFrame", {
	Size = UDim2.new(1, -24, 1, -64), Position = UDim2.fromOffset(12, 52), BackgroundTransparency = 1,
	BorderSizePixel = 0, ScrollBarThickness = 8, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, panel)
make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, body)
make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingTop = UDim.new(0, 4), PaddingRight = UDim.new(0, 12), PaddingBottom = UDim.new(0, 4) }, body)

local order = 0
local function row(height: number): Frame
	order += 1
	local item = make("Frame", { Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = ROW, LayoutOrder = order }, body)
	round(item, 10)
	return item
end
local LEFT = { TextXAlignment = Enum.TextXAlignment.Left }

-- The common row: title, small print, one button on the right.
local function offer(title: string, small: string, action: string, enabled: boolean, onClick: () -> ()): Frame
	local item = row(66)
	label(item, title, UDim2.new(1, -146, 0, 28), UDim2.fromOffset(12, 7), 20, LEFT)
	label(item, small, UDim2.new(1, -146, 0, 22), UDim2.fromOffset(12, 36), 15, LEFT)
	button(item, action, UDim2.fromOffset(112, 46), UDim2.new(1, -122, 0, 10), if enabled then GREEN else GREY, 19, function()
		if enabled then
			clickSound:Play()
			onClick()
		end
	end)
	return item
end

local function closePanel()
	openName = nil
	panel.Visible = false
end

local draw: { [string]: () -> () } = {}

function draw.Upgrades()
	for _, upgrade in Config.Upgrades do
		local level = state.upgrades[upgrade.id] or 0
		local maxed = level >= upgrade.max
		local cost = Economy.upgradeCost(upgrade.id, level)
		offer(`{upgrade.name}  Lv {level}`, upgrade.blurb, if maxed then "MAX" else Economy.format(cost), not maxed and state.coins >= cost, function()
			ActionEvent:FireServer("buy", upgrade.id)
		end)
	end
end

function draw.Birds()
	label(row(30), "Birds help you tickle. Yours forever, even when you grow up!", UDim2.fromScale(1, 1), UDim2.new(), 14)
	for _, bird in Config.Birds do
		local owned = state.birds[bird.id]
		local active = state.bird == bird.id
		offer(bird.name, `+{math.floor(bird.bonus * 100 + 0.5)}% coins while it follows you`,
			if active then "With you" elseif owned then "Choose" else Economy.format(bird.cost),
			not active and (owned or state.coins >= bird.cost), function()
				ActionEvent:FireServer("bird", bird.id)
			end)
	end
end

function draw.Hoard()
	label(row(50), "Find all 8! Every first find pays bonus coins.\n% = your dragon's chance per treasure right now (rounded)", UDim2.fromScale(1, 1), UDim2.new(), 13)
	local chances = Economy.chances(Economy.luck(state))
	for tier, treasure in Config.Treasures do
		local found = state.index[treasure.id]
		local line = row(44)
		local dot = make("Frame", { Size = UDim2.fromOffset(26, 26), Position = UDim2.fromOffset(12, 9), BackgroundColor3 = if found then treasure.color else GREY }, line)
		round(dot, if treasure.shape == "Block" then 5 else 13)
		label(line, if found then treasure.name else "???", UDim2.fromOffset(140, 44), UDim2.fromOffset(50, 0), 18, LEFT)
		label(line, string.format("%.5f%%\n%s", chances[tier] * 100, if found then `found {found}, worth {Economy.format(treasure.value)}` else "not found yet"),
			UDim2.fromOffset(180, 44), UDim2.new(1, -190, 0, 0), 14, { TextXAlignment = Enum.TextXAlignment.Right })
	end
end

draw["Grow Up"] = function()
	local cost = Economy.growCost(state.rebirths)
	local nextSkin = Config.Skins[math.min(state.rebirths + 1, #Config.Skins - 1) + 1]
	local item = row(232)
	label(item, `Next: {nextSkin.name}`, UDim2.new(1, 0, 0, 40), UDim2.fromOffset(0, 10), 26)
	label(item, `Your dragon gets bigger and all treasure is worth x{state.rebirths + 2} instead of x{state.rebirths + 1}, forever!\n\nCosts {Economy.format(cost)} coins. Upgrades start over. You keep extra coins, your birds and your hoard.`,
		UDim2.new(1, -24, 0, 104), UDim2.fromOffset(12, 50), 16)
	local ready = state.coins >= cost
	button(item, if ready then "GROW UP!" else `{Economy.format(state.coins)} / {Economy.format(cost)}`, UDim2.fromOffset(230, 54), UDim2.new(0.5, -115, 0, 164), if ready then GREEN else GREY, 24, function()
		if ready then
			ActionEvent:FireServer("grow")
			closePanel()
		end
	end)
end

function draw.Daily()
	offer(if state.dailyReady then `Day {state.dailyStreak} gift` else "Come back tomorrow!",
		if state.dailyReady then "Bigger every day, up to day 7" else `Streak: {state.streak}. Don't miss a day!`,
		if state.dailyReady then "CLAIM" else "Claimed", state.dailyReady, function()
			ActionEvent:FireServer("daily")
		end)
	label(row(30), `Today's quests  -  each pays {Economy.format(Economy.questCoins(state))} coins`, UDim2.fromScale(1, 1), UDim2.new(), 16)
	for _, quest in Economy.questsFor(state.quests.day) do
		local progress = state.quests.progress[quest.id] or 0
		local done = Economy.questDone(state, quest)
		local claimed = state.quests.claimed[quest.id]
		offer(string.format(quest.text, quest.goal), `{progress} / {quest.goal}`,
			if claimed then "Done!" elseif done then "CLAIM" else "Not yet", done and not claimed, function()
				ActionEvent:FireServer("quest", quest.id)
			end)
	end
end

local PASS_TEXT = { DoubleCoins = { "2x Coins", "Double every treasure, forever" }, Magnet = { "Treasure Magnet", "Pick things up from far away" } }
local PASS_ORDER = { "DoubleCoins", "Magnet" }
local shopOpen = false
function draw.Shop()
	for _, name in PASS_ORDER do
		local id = Config.GamePasses[name]
		if id ~= 0 then
			local owned = state.passes[name]
			offer(PASS_TEXT[name][1], PASS_TEXT[name][2], if owned then "Owned" else "View", not owned, function()
				MarketplaceService:PromptGamePassPurchase(player, id) -- Roblox shows the price and asks to confirm
			end)
		end
	end
end
for _, id in Config.GamePasses do
	shopOpen = shopOpen or id ~= 0
end

-- A panel is rebuilt only when what it shows has changed. Rebuilding on every coin
-- would destroy buttons under the player's finger and swallow their taps.
local shown = ""
local function signature(): string
	local parts = { openName or "", tostring(state.rebirths) }
	local function add(value: any)
		table.insert(parts, tostring(value))
	end
	if openName == "Upgrades" then
		for _, upgrade in Config.Upgrades do
			local level = state.upgrades[upgrade.id] or 0
			add(level)
			add(state.coins >= Economy.upgradeCost(upgrade.id, level))
		end
	elseif openName == "Birds" then
		add(state.bird)
		for _, bird in Config.Birds do
			add(state.birds[bird.id])
			add(state.coins >= bird.cost)
		end
	elseif openName == "Grow Up" then
		local cost = Economy.growCost(state.rebirths)
		add(if state.coins >= cost then "ready" else Economy.format(state.coins))
	elseif openName == "Hoard" then
		add(state.upgrades.luck)
		for _, treasure in Config.Treasures do
			add(state.index[treasure.id])
		end
	elseif openName == "Daily" then
		add(state.dailyReady)
		add(state.quests.day)
		add(Economy.questCoins(state))
		for _, quest in Economy.questsFor(state.quests.day) do
			add(state.quests.progress[quest.id])
			add(state.quests.claimed[quest.id])
		end
	elseif openName == "Shop" then
		for name in Config.GamePasses do
			add(state.passes[name])
		end
	end
	return table.concat(parts, "|")
end

local function redrawPanel()
	if not openName or not state then
		return
	end
	local now = signature()
	if now == shown then
		return
	end
	shown = now
	local scroll = body.CanvasPosition
	for _, child in body:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	order = 0
	panelTitle.Text = openName
	draw[openName]()
	body.CanvasPosition = scroll
end

local function toggle(name: string)
	if openName == name then
		closePanel()
	elseif state then
		openName = name
		panel.Visible = true
		body.CanvasPosition = Vector2.zero
		redrawPanel()
	end
end
button(panel, "X", UDim2.fromOffset(42, 42), UDim2.new(1, -50, 0, 6), RED, 22, closePanel)

local menuNames = { "Upgrades", "Birds", "Daily", "Grow Up", "Hoard" }
if shopOpen then
	table.insert(menuNames, "Shop")
end
local menu: { [string]: TextButton } = {}
for i, name in menuNames do
	menu[name] = button(root, name, UDim2.fromOffset(112, 46), UDim2.new(0, 10, 0, 72 + (i - 1) * 53), PANEL, 19, function()
		clickSound:Play()
		toggle(name)
	end)
end
local inviteButton = button(root, "Invite +10%", UDim2.fromOffset(112, 46), UDim2.new(0, 10, 0, 72 + #menuNames * 53), Color3.fromRGB(45, 140, 225), 16, function()
	pcall(function()
		SocialService:PromptGameInvite(player)
	end)
end)
inviteButton.Visible = false
local musicButton: TextButton
musicButton = button(root, "Music: ON", UDim2.fromOffset(112, 38), UDim2.new(0, 10, 0, 26), PANEL, 16, function()
	musicOn = not musicOn
	musicButton.Text = if musicOn then "Music: ON" else "Music: OFF"
	musicButton.BackgroundColor3 = if musicOn then PANEL else GREY
	clickSound:Play()
end)
task.spawn(function()
	local ok, allowed = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	inviteButton.Visible = ok and allowed == true
end)

-- State from the server ----------------------------------------------------

local function dailyWaiting(): boolean
	if state.dailyReady then
		return true
	end
	for _, quest in Economy.questsFor(state.quests.day) do
		if Economy.questDone(state, quest) and not state.quests.claimed[quest.id] then
			return true
		end
	end
	return false
end

local function hint(): string
	if state.funnel < 2 then
		return "Tap TICKLE until your dragon sneezes!"
	elseif state.funnel < 3 then
		return "Run over the treasure before it vanishes!"
	elseif state.funnel < 4 then
		return if state.coins >= Economy.upgradeCost("itch", 0) then "Open Upgrades and buy one!" else "Grab more treasure to buy an upgrade!"
	elseif workspace:GetAttribute("MegaOn") then
		return "Old Grumble is sneezing! Run to the middle!"
	elseif state.coins >= Economy.growCost(state.rebirths) then
		return "Your dragon is ready to GROW UP!"
	elseif dailyWaiting() then
		return "A reward is waiting in Daily!"
	end
	return ""
end

local panelStale = false
local lastPanelDraw = 0
local firstState = true
local function bought(data: any): number -- how many upgrades and birds this player has
	local total = 0
	for _, level in data.upgrades do
		total += level
	end
	for _ in data.birds do
		total += 1
	end
	return total
end
StateEvent.OnClientEvent:Connect(function(new: any)
	if state then
		if new.rebirths > state.rebirths then
			growSound:Play()
		elseif bought(new) > bought(state) then
			buySound:Play()
		end
	end
	state = new
	coinLabel.Text = Economy.format(state.coins) .. " coins"
	bonusLabel.Text = `All treasure x{string.format("%.1f", state.multiplier)}`
	local canUpgrade, canBird = false, false
	for _, upgrade in Config.Upgrades do
		local level = state.upgrades[upgrade.id] or 0
		canUpgrade = canUpgrade or (level < upgrade.max and state.coins >= Economy.upgradeCost(upgrade.id, level))
	end
	for _, bird in Config.Birds do
		canBird = canBird or (not state.birds[bird.id] and state.coins >= bird.cost)
	end
	menu.Upgrades.BackgroundColor3 = if canUpgrade then GREEN else PANEL
	menu.Birds.BackgroundColor3 = if canBird then GREEN else PANEL
	menu["Grow Up"].BackgroundColor3 = if state.coins >= Economy.growCost(state.rebirths) then GREEN else PANEL
	menu.Daily.BackgroundColor3 = if dailyWaiting() then GREEN else PANEL
	panelStale = true
	if firstState then
		firstState = false
		-- Returning players see their gift straight away; new players learn to play first.
		if state.dailyReady and state.funnel >= 4 then
			toggle("Daily")
		end
	end
end)

-- Flying treasure ----------------------------------------------------------

type Flying = { part: Part, from: Vector3, to: Vector3, start: number, flight: number, spin: number, upright: boolean, fade: number }
local flying: { [number]: Flying } = {}
local effects = make("Folder", { Name = "Effects" }, workspace)
local shake = 0
local snaps: { [string]: number } = {} -- dragon id -> when it last sneezed

local function ghost(props: { [string]: any }): Part
	local part = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, nil)
	for name, value in props do
		part[name] = value
	end
	part.Parent = effects
	return part
end

local function dragonOf(owner: Player?): Instance?
	if not owner then
		local world = workspace:FindFirstChild("World")
		return world and world:FindFirstChild("Grumble")
	end
	local plots = workspace:FindFirstChild("Plots")
	for _, plot in if plots then plots:GetChildren() else {} do
		if plot:GetAttribute("OwnerId") == owner.UserId then
			return plot:FindFirstChild("Dragon")
		end
	end
	return nil
end

local function achoo(nose: Vector3, big: boolean)
	local size = if big then 2.2 else 1
	for i = 1, 6 do
		local angle = i / 6 * 2 * math.pi
		local puff = ghost({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Color = WHITE, Transparency = 0.25, Position = nose, Material = Enum.Material.SmoothPlastic })
		TweenService:Create(puff, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.one * 5 * size, Transparency = 1,
			Position = nose + Vector3.new(math.cos(angle) * 5, math.random() * 4 - 1, math.sin(angle) * 5) * size,
		}):Play()
		Debris:AddItem(puff, 0.8)
	end
	local anchor = ghost({ Size = Vector3.one, Transparency = 1, Position = nose + Vector3.new(0, 6 * size, 0) })
	local bubble = make("BillboardGui", { Size = UDim2.fromScale(15 * size, 5 * size), AlwaysOnTop = true, LightInfluence = 0 }, anchor)
	label(bubble, "ACHOO!", UDim2.fromScale(1, 1), UDim2.new(), 40, { TextScaled = true, TextStrokeTransparency = 0, TextColor3 = YELLOW })
	TweenService:Create(anchor, TweenInfo.new(1), { Position = anchor.Position + Vector3.new(0, 4, 0) }):Play()
	Debris:AddItem(anchor, 1)
end

SneezeEvent.OnClientEvent:Connect(function(owner: Player?, nose: Vector3, drawn: any)
	local mine = owner == nil or owner == player -- Old Grumble's treasure is for everyone
	for i, info in drawn do
		if not mine and i > 8 then
			break -- neighbours' treasure is only decoration; keep phones fast
		end
		local treasure = Config.Treasures[info.tier]
		local part = ghost({
			Shape = (Enum.PartType :: any)[treasure.shape], Size = treasure.size, Color = treasure.color, Position = nose,
			Material = if info.tier >= 4 then Enum.Material.Neon else Enum.Material.SmoothPlastic, Transparency = if mine then 0 else 0.6,
		})
		if mine and info.tier >= 5 then
			make("PointLight", { Color = treasure.color, Range = 16, Brightness = 3 }, part)
			local tag = make("BillboardGui", { Size = UDim2.fromOffset(160, 28), StudsOffset = Vector3.new(0, 3, 0), AlwaysOnTop = true }, part)
			label(tag, treasure.name .. "!", UDim2.fromScale(1, 1), UDim2.new(), 20, { TextColor3 = treasure.color:Lerp(WHITE, 0.3), TextStrokeTransparency = 0 })
		end
		flying[info.id] = {
			part = part, from = nose, to = info.position, start = os.clock(), flight = info.flight,
			spin = math.random() * 6, upright = treasure.shape == "Cylinder", fade = part.Transparency,
		}
	end
	local dragon = dragonOf(owner)
	if dragon then
		snaps[dragon:GetAttribute("Id") :: string] = os.clock()
	end
	achoo(nose, owner == nil)
	if mine then
		shake = if owner then 0.5 else 0.9
		local sneezeSound = sneezeSounds[math.random(#sneezeSounds)]
		sneezeSound.PlaybackSpeed = (if owner then 0.95 else 0.6) + math.random() * 0.15 -- Old Grumble is deeper
		sneezeSound:Play()
	end
end)

local pitch = 1
local lastPickup = 0
CollectEvent.OnClientEvent:Connect(function(owner: Player?, taken: any)
	for _, info in taken do
		local item = flying[info.id]
		flying[info.id] = nil
		if item then
			local where, color = item.part.Position, item.part.Color
			item.part:Destroy()
			if owner == player then
				local anchor = ghost({ Size = Vector3.one, Transparency = 1, Position = where })
				local pop = make("BillboardGui", { Size = UDim2.fromOffset(120, 34), AlwaysOnTop = true }, anchor)
				label(pop, "+" .. Economy.format(info.coins), UDim2.fromScale(1, 1), UDim2.new(), 24, { TextColor3 = color:Lerp(WHITE, 0.35), TextStrokeTransparency = 0 })
				TweenService:Create(anchor, TweenInfo.new(0.7), { Position = where + Vector3.new(0, 6, 0) }):Play()
				Debris:AddItem(anchor, 0.7)
			end
		end
	end
	if owner == player then
		-- Picking things up quickly raises the note, like a combo.
		pitch = if os.clock() - lastPickup < 1 then math.min(pitch + 0.06, 2) else 1
		lastPickup = os.clock()
		pickupSound.PlaybackSpeed = pitch
		pickupSound:Play()
	end
end)

local function moveTreasure(now: number)
	for id, item in flying do
		local age = now - item.start
		local progress = math.min(age / item.flight, 1)
		local position = item.from:Lerp(item.to, progress) + Vector3.new(0, 34 * progress * (1 - progress), 0)
		if progress >= 1 then
			position += Vector3.new(0, 0.4 + math.sin(now * 3 + item.spin) * 0.3, 0)
		end
		item.part.CFrame = CFrame.new(position) * CFrame.Angles(0, now * 2 + item.spin, if item.upright then 1.2 else 0.5)
		local left = item.flight + Config.TreasureLifetime - age
		if left < 5 then -- blink as a warning
			item.part.Transparency = if math.floor(now * 6) % 2 == 0 then item.fade else 0.8
		end
		if left <= 0 then
			item.part:Destroy()
			flying[id] = nil
		end
	end
end

-- Dragon heads ---------------------------------------------------------------

type Limb = { part: BasePart, pivot: CFrame, offset: CFrame, side: number } -- side 0 is the tail
type Head = { dragon: Instance, pivot: CFrame, parts: { { part: BasePart, offset: CFrame } }, limbs: { Limb } }
local heads: { [string]: Head } = {} -- by dragon id

local function headOf(dragon: Instance): Head?
	local id = dragon:GetAttribute("Id") :: string?
	if not id then
		return nil
	end
	if not heads[id] then
		local model = dragon:FindFirstChild("Head")
		local pivot = model and model:FindFirstChild("Pivot") :: BasePart?
		if not model or not pivot or #model:GetChildren() < (model:GetAttribute("Count") or 1) :: number then
			return nil -- still arriving from the server
		end
		local solid = dragon:FindFirstChild("Solid") :: BasePart?
		if not solid or #dragon:GetChildren() < ((dragon:GetAttribute("Count") or 1) :: number) + 2 then
			return nil
		end
		local limbs: { Limb } = {}
		local scale = solid.Size.X / 8
		for _, item in dragon:GetChildren() do
			local wing = item.Name == "Wing" or item.Name == "WingArm"
			if wing or item.Name == "Tail" or item.Name == "TailTip" then
				local part = item :: BasePart
				local side = if not wing then 0 elseif solid.CFrame:ToObjectSpace(part.CFrame).X > 0 then 1 else -1
				-- Wings turn at the shoulder, the tail where it meets the body.
				local joint = solid.CFrame * CFrame.new((if wing then Vector3.new(3.5 * side, 3.5, 2) else Vector3.new(0, -1.5, 6)) * scale)
				table.insert(limbs, { part = part, pivot = joint, offset = joint:ToObjectSpace(part.CFrame), side = side })
			end
		end
		local parts = {}
		for _, part in model:GetChildren() do
			table.insert(parts, { part = part :: BasePart, offset = pivot.CFrame:ToObjectSpace((part :: BasePart).CFrame) })
		end
		heads[id] = { dragon = dragon, pivot = pivot.CFrame, parts = parts, limbs = limbs }
	end
	return heads[id]
end

-- meter 0..100: the head tips back as the sneeze builds, then snaps forward.
local function nod(dragon: Instance, meter: number, now: number, wobble: number)
	local head = headOf(dragon)
	if not head then
		return
	end
	local sinceSneeze = now - (snaps[dragon:GetAttribute("Id") :: string] or -10)
	local pitchUp = math.rad(meter * 0.22) + math.sin(now * 1.6) * 0.02
	local roll = math.sin(now * 38) * 0.05 * wobble
	if meter > 80 then
		roll += math.sin(now * 45) * 0.03
	end
	if sinceSneeze < 0.6 then
		pitchUp = math.rad(-26) * (1 - sinceSneeze / 0.6)
	end
	local moved = head.pivot * CFrame.Angles(pitchUp, 0, roll)
	for _, piece in head.parts do
		piece.part.CFrame = moved * piece.offset
	end
	-- Wings drift gently, tremble when a sneeze is close and flap hard when it happens. The tail wags.
	local flap = math.sin(now * 2) * 0.1
	if meter > 80 then
		flap += math.sin(now * 30) * 0.08
	end
	if sinceSneeze < 0.8 then
		flap += math.sin(sinceSneeze * 28) * 0.5 * (1 - sinceSneeze / 0.8)
	end
	local wag = math.sin(now * (if meter > 80 then 7 else 1.7)) * 0.13
	for _, limb in head.limbs do
		limb.part.CFrame = limb.pivot * (if limb.side == 0 then CFrame.Angles(0, wag, 0) else CFrame.Angles(0, 0, flap * limb.side)) * limb.offset
	end
end

local function moveDragons(now: number, dt: number)
	jiggle = math.max(0, jiggle - dt * 4)
	for id, head in heads do
		if not head.dragon.Parent then -- replaced when it grew up
			heads[id] = nil
			snaps[id] = nil
		end
	end
	for _, other in Players:GetPlayers() do
		local dragon = dragonOf(other)
		if dragon then
			if other == player then -- your own name tag would sit on top of the coin counter
				local sign = dragon:FindFirstChild("Sign", true) :: BillboardGui?
				if sign and sign.Enabled then
					sign.Enabled = false
				end
			end
			nod(dragon, (other:GetAttribute("Meter") or 0) :: number, now, if other == player then jiggle else 0)
		end
	end
	local grumble = dragonOf(nil)
	if grumble then
		nod(grumble, if workspace:GetAttribute("MegaOn") then 90 else 0, now, 0)
	end
end

-- Birds ------------------------------------------------------------------------

type Follower = { kind: string, model: Model, wings: { BasePart }, at: Vector3 }
local followers: { [Player]: Follower } = {}
local BIRD_SIZE = 0.75

local function buildBird(kind: string): Follower?
	local bird = Economy.getBird(kind)
	if not bird then
		return nil
	end
	local model = make("Model", { Name = "Bird" }, nil)
	local wings = {}
	local function blob(size: Vector3, offset: Vector3, color: Color3): BasePart
		local part = ghost({ Size = size * BIRD_SIZE, CFrame = CFrame.new(offset * BIRD_SIZE), Color = color, Material = Enum.Material.SmoothPlastic })
		make("SpecialMesh", { MeshType = Enum.MeshType.Sphere }, part)
		part.Parent = model
		return part
	end
	local core = blob(Vector3.new(1.5, 1.4, 2), Vector3.zero, bird.body)
	core.Name = "Core"
	blob(Vector3.new(1.3, 1.3, 1.3), Vector3.new(0, 0.8, -0.8), bird.body)
	blob(Vector3.new(0.4, 0.35, 0.8), Vector3.new(0, 0.7, -1.6), Color3.fromRGB(255, 180, 50))
	blob(Vector3.new(0.9, 0.3, 1.8), Vector3.new(0, 0.1, 1.5), bird.wing)
	for _, side in { -1, 1 } do
		blob(Vector3.new(0.25, 0.35, 0.25), Vector3.new(0.45 * side, 1, -1.25), INK)
		table.insert(wings, blob(Vector3.new(1.9, 0.25, 1.2), Vector3.new(1.4 * side, 0.3, 0), bird.wing))
	end
	model.PrimaryPart = core
	model.Parent = effects
	return { kind = kind, model = model, wings = wings, at = Vector3.zero }
end

local function moveBirds(now: number, dt: number)
	for owner, follower in followers do
		if not owner.Parent or owner:GetAttribute("Bird") ~= follower.kind then
			follower.model:Destroy()
			followers[owner] = nil
		end
	end
	for _, owner in Players:GetPlayers() do
		local kind = owner:GetAttribute("Bird") :: string?
		local character = owner.Character
		local torso = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if kind and kind ~= "" and torso then
			local follower = followers[owner]
			local target = (torso.CFrame * CFrame.new(3.4, 2.6, -0.5)).Position + Vector3.new(0, math.sin(now * 4) * 0.4, 0)
			if not follower then
				local new = buildBird(kind)
				if new then
					new.at = target
					followers[owner] = new
					follower = new
				end
			end
			if follower then
				follower.at = if (follower.at - target).Magnitude > 40 then target else follower.at:Lerp(target, math.min(dt * 8, 1))
				local look = torso.CFrame.LookVector * Vector3.new(1, 0, 1)
				local facing = if look.Magnitude > 0.01 then CFrame.lookAt(follower.at, follower.at + look) else CFrame.new(follower.at)
				follower.model:PivotTo(facing)
				for i, wing in follower.wings do
					local side = if i == 1 then -1 else 1
					wing.CFrame = facing * CFrame.Angles(0, 0, math.sin(now * 16) * 0.6 * side) * CFrame.new(Vector3.new(1.4 * side, 0.3, 0) * BIRD_SIZE)
				end
			end
		end
	end
end

-- Every frame ------------------------------------------------------------------

RunService.RenderStepped:Connect(function(dt: number)
	local now = os.clock()
	moveTreasure(now)
	moveDragons(now, dt)
	moveBirds(now, dt)

	playMusic(now, dt)

	local seconds = (workspace:GetAttribute("MegaSeconds") or 0) :: number
	megaLabel.Text = if workspace:GetAttribute("MegaOn")
		then `OLD GRUMBLE IS SNEEZING! {seconds}s left`
		else string.format("Old Grumble sneezes in %d:%02d", seconds // 60, seconds % 60)
	megaLabel.TextColor3 = if workspace:GetAttribute("MegaOn") then YELLOW else WHITE

	if state then
		local meter = (player:GetAttribute("Meter") or 0) :: number
		meterFill.Size = meterFill.Size:Lerp(UDim2.fromScale(math.clamp(meter / 100, 0, 1), 1), math.min(dt * 12, 1))
		-- Every dragon sneezes by itself; tapping only makes it sooner.
		local wait = math.ceil((100 - meter) / (Config.PassiveItch * Economy.itchMultiplier(state)))
		meterText.Text = if meter >= 100 then "AAAH... AAAAH..." else `Sneezes in {wait}s  (tickle to speed up)`
		hintLabel.Text = hint()
	end

	if panelStale and openName and now - lastPanelDraw > 0.33 then
		panelStale = false
		lastPanelDraw = now
		redrawPanel()
	end
end)

-- Camera -------------------------------------------------------------------------
-- You always see your character from outside, like a film camera following them.

-- Trees or the sign between you and the camera turn see-through instead of pushing it into your head.
player.CameraMode = Enum.CameraMode.Classic
player.DevCameraOcclusionMode = Enum.DevCameraOcclusionMode.Invisicam

local function guardCamera(dt: number)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local torso = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not camera or not character or not torso or VRService.VREnabled then
		return
	end
	local head = torso.Position + Vector3.new(0, 2, 0)
	local away = camera.CFrame.Position - head
	if away.Magnitude < 8 or away.Y < -1.5 then -- inside the character, or under the ground
		local look = camera.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 0.05 then
			flat = torso.CFrame.LookVector * Vector3.new(1, 0, 1)
		end
		local height = math.clamp(-look.Y * 14, -1.5, 14)
		camera.CFrame = CFrame.lookAt(head - flat.Unit * 14 + Vector3.new(0, height, 0), head)
	end
	local face = character:FindFirstChild("Head") :: BasePart?
	if face and face.LocalTransparencyModifier > 0 then -- Roblox hides you in first person; undo that
		for _, item in character:GetDescendants() do
			if item:IsA("BasePart") or item:IsA("Decal") then
				(item :: any).LocalTransparencyModifier = 0
			end
		end
	end
	if shake > 0.02 then
		shake *= math.exp(-6 * dt)
		camera.CFrame *= CFrame.new((math.random() - 0.5) * shake, (math.random() - 0.5) * shake, 0)
	end
end
-- One step after Roblox's own camera, so this has the last word.
RunService:BindToRenderStep("GuardCamera", Enum.RenderPriority.Camera.Value + 1, guardCamera)

-- Start each life behind and a little above your character, looking at your own dragon.
local function faceDragon()
	task.wait(0.2)
	local center = player:GetAttribute("PlotCenter") :: Vector3?
	local character = player.Character
	local torso = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = workspace.CurrentCamera
	if center and torso and camera then
		local humanoid = (character :: Model):FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
		camera.CameraType = Enum.CameraType.Custom
		player.CameraMinZoomDistance = 20 -- step back for a good first look...
		local head = torso.Position + Vector3.new(0, 2, 0)
		local outward = (center * Vector3.new(1, 0, 1)).Unit -- every dragon stands on the outer side of its nest
		camera.CFrame = CFrame.lookAt(head - outward * 19 + Vector3.new(0, 5.5, 0), head)
		task.wait(0.5)
		player.CameraMinZoomDistance = 10 -- ...then you can zoom as you like
	end
end
player:GetAttributeChangedSignal("Arrivals"):Connect(faceDragon)
if player:GetAttribute("Arrivals") then
	task.spawn(faceDragon)
end

ActionEvent:FireServer("ready")
