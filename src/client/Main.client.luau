--!strict
-- Everything the player sees: buttons, panels, flying gems, sounds.
local Debris = game:GetService("Debris")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Economy = require(ReplicatedStorage.Shared:WaitForChild("Economy")) :: any

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateEvent = remotes:WaitForChild("State") :: RemoteEvent
local EruptEvent = remotes:WaitForChild("Erupt") :: RemoteEvent
local CollectEvent = remotes:WaitForChild("Collect") :: RemoteEvent
local ToastEvent = remotes:WaitForChild("Toast") :: RemoteEvent
local StokeEvent = remotes:WaitForChild("Stoke") :: RemoteEvent
local ActionEvent = remotes:WaitForChild("Action") :: RemoteEvent

local player = Players.LocalPlayer
local state: any = nil

local DARK = Color3.fromRGB(38, 28, 42)
local PANEL = Color3.fromRGB(56, 42, 62)
local ORANGE = Color3.fromRGB(255, 120, 30)
local GREEN = Color3.fromRGB(60, 190, 90)
local GREY = Color3.fromRGB(100, 90, 105)
local WHITE = Color3.new(1, 1, 1)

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
		TextStrokeTransparency = 0.6, TextWrapped = true,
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
	make("UIStroke", { Color = DARK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, item)
	item.Activated:Connect(onClick)
	return item
end

local function sound(id: string, volume: number): Sound
	return make("Sound", { SoundId = id, Volume = volume }, SoundService)
end
local pickupSound = sound("rbxasset://sounds/electronicpingshort.wav", 0.35)
local boomSound = sound("rbxasset://sounds/collide.wav", 0.7)
local clickSound = sound("rbxasset://sounds/clickfast.wav", 0.4)

-- Screen layout ------------------------------------------------------------

local gui = make("ScreenGui", { Name = "VolcanoGui", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))
local root = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, gui)

-- The layout is designed for a 600px tall screen, then scaled to fit phones and TVs.
local uiScale = make("UIScale", {}, root)
local function rescale()
	local size = gui.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		return
	end
	local scale = math.clamp(math.min(size.Y / 600, size.X / 620), 0.5, 1.6)
	uiScale.Scale = scale
	root.Size = UDim2.fromScale(1 / scale, 1 / scale)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
rescale()

local coinLabel = label(root, "Loading...", UDim2.fromOffset(320, 38), UDim2.new(0.5, -160, 0, 4), 34, { TextColor3 = Color3.fromRGB(255, 220, 80) })
local bonusLabel = label(root, "", UDim2.fromOffset(320, 18), UDim2.new(0.5, -160, 0, 40), 16)
local megaLabel = label(root, "", UDim2.fromOffset(360, 24), UDim2.new(0.5, -180, 0, 60), 19, { TextColor3 = Color3.fromRGB(255, 170, 90) })
local hintLabel = label(root, "", UDim2.fromOffset(460, 34), UDim2.new(0.5, -230, 1, -196), 24, { TextColor3 = Color3.fromRGB(255, 245, 160), TextStrokeTransparency = 0 })

local heatBar = make("Frame", { Size = UDim2.fromOffset(280, 24), Position = UDim2.new(0.5, -140, 1, -152), BackgroundColor3 = DARK }, root)
round(heatBar, 12)
local heatFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = ORANGE }, heatBar)
round(heatFill, 12)
local heatText = label(heatBar, "HEAT", UDim2.fromScale(1, 1), UDim2.new(), 16)

local function stoke()
	StokeEvent:FireServer()
	clickSound:Play()
	heatBar.Size = UDim2.fromOffset(292, 28)
	TweenService:Create(heatBar, TweenInfo.new(0.12), { Size = UDim2.fromOffset(280, 24) }):Play()
end
button(root, "STOKE!", UDim2.fromOffset(200, 76), UDim2.new(0.5, -100, 1, -118), ORANGE, 36, stoke)
label(root, "tap fast, or press E", UDim2.fromOffset(200, 18), UDim2.new(0.5, -100, 1, -36), 14)
UserInputService.InputBegan:Connect(function(input: InputObject, typing: boolean)
	if not typing and (input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX) then
		stoke()
	end
end)

-- Pop-up messages
local toastBox = make("Frame", { Size = UDim2.fromOffset(440, 160), Position = UDim2.new(0.5, -220, 0, 92), BackgroundTransparency = 1 }, root)
make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, toastBox)
local toastCount = 0
local function toast(text: string, tier: number)
	toastCount += 1
	local item = label(toastBox, text, UDim2.fromOffset(440, 38), UDim2.new(), 19, {
		BackgroundTransparency = 0.15, BackgroundColor3 = DARK, LayoutOrder = toastCount,
		TextColor3 = Config.Gems[tier].color,
	})
	round(item, 10)
	Debris:AddItem(item, 5)
end
ToastEvent.OnClientEvent:Connect(toast)

-- Panels -------------------------------------------------------------------

local openName: string? = nil
local panel = make("Frame", { Size = UDim2.fromOffset(420, 390), Position = UDim2.new(0.5, -210, 0.5, -205), BackgroundColor3 = PANEL, Visible = false, ZIndex = 5 }, root)
round(panel, 16)
make("UIStroke", { Color = ORANGE, Thickness = 3 }, panel)
local panelTitle = label(panel, "", UDim2.fromOffset(330, 44), UDim2.fromOffset(16, 4), 28, { TextXAlignment = Enum.TextXAlignment.Left })
local body = make("ScrollingFrame", {
	Size = UDim2.new(1, -24, 1, -64), Position = UDim2.fromOffset(12, 52), BackgroundTransparency = 1,
	BorderSizePixel = 0, ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, panel)
make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, body)
make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingTop = UDim.new(0, 4), PaddingRight = UDim.new(0, 10) }, body)

local order = 0
local function row(height: number): Frame
	order += 1
	local item = make("Frame", { Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = DARK, LayoutOrder = order }, body)
	round(item, 10)
	return item
end
local LEFT = { TextXAlignment = Enum.TextXAlignment.Left }

local draw: { [string]: () -> () } = {}

function draw.Upgrades()
	for _, upgrade in Config.Upgrades do
		local level = state.upgrades[upgrade.id] or 0
		local cost = Economy.upgradeCost(upgrade.id, level)
		local item = row(68)
		label(item, `{upgrade.name}  Lv {level}`, UDim2.new(1, -140, 0, 30), UDim2.fromOffset(12, 6), 20, LEFT)
		label(item, upgrade.blurb, UDim2.new(1, -140, 0, 24), UDim2.fromOffset(12, 36), 15, LEFT)
		local maxed = level >= upgrade.max
		local affordable = not maxed and state.coins >= cost
		button(item, if maxed then "MAX" else Economy.format(cost), UDim2.fromOffset(108, 46), UDim2.new(1, -118, 0, 11),
			if affordable then GREEN else GREY, 20, function()
				if affordable then
					clickSound:Play()
					ActionEvent:FireServer("buy", upgrade.id)
				end
			end)
	end
end

function draw.Gems()
	local item = row(50)
	label(item, "Find all 8! Every first find pays bonus coins.\n% = your chance per gem right now (rounded; Mega Eruptions double your luck)", UDim2.fromScale(1, 1), UDim2.new(), 13)
	local chances = Economy.gemChances(Economy.luck(state))
	for tier, gem in Config.Gems do
		local found = state.index[gem.id]
		local line = row(44)
		local dot = make("Frame", { Size = UDim2.fromOffset(26, 26), Position = UDim2.fromOffset(12, 9), BackgroundColor3 = if found then gem.color else GREY }, line)
		round(dot, 6)
		label(line, if found then gem.name else "???", UDim2.fromOffset(120, 44), UDim2.fromOffset(52, 0), 20, LEFT)
		label(line, string.format("%.5f%%   %s", chances[tier] * 100, if found then `x{found}   worth {Economy.format(gem.value)}` else "not found"), UDim2.fromOffset(215, 44), UDim2.new(1, -222, 0, 0), 14, { TextXAlignment = Enum.TextXAlignment.Right })
	end
end

function draw.Evolve()
	local cost = Economy.rebirthCost(state.rebirths)
	local nextName = Config.VolcanoNames[math.min(state.rebirths + 2, #Config.VolcanoNames)]
	local item = row(220)
	label(item, `Next: {nextName}`, UDim2.new(1, 0, 0, 40), UDim2.fromOffset(0, 10), 26)
	label(item, `Your volcano grows and every gem is worth x{Economy.rebirthMultiplier(state.rebirths + 1)} forever.\nThis costs {Economy.format(cost)} coins and your upgrades start over. You keep your gem collection.`,
		UDim2.new(1, -24, 0, 84), UDim2.fromOffset(12, 52), 17)
	local affordable = state.coins >= cost
	button(item, if affordable then "EVOLVE!" else `{Economy.format(state.coins)} / {Economy.format(cost)}`, UDim2.fromOffset(230, 56), UDim2.new(0.5, -115, 0, 148),
		if affordable then GREEN else GREY, 24, function()
			if affordable then
				ActionEvent:FireServer("rebirth")
				openName = nil
				panel.Visible = false
			end
		end)
end

function draw.Gift()
	local item = row(200)
	label(item, if state.dailyReady then `Day {state.dailyStreak} gift is ready!` else "Come back tomorrow!", UDim2.new(1, 0, 0, 40), UDim2.fromOffset(0, 10), 26)
	label(item, `Your streak: {state.streak} day(s). Gifts grow every day up to day 7. Miss a day and the streak restarts.`, UDim2.new(1, -24, 0, 60), UDim2.fromOffset(12, 54), 17)
	button(item, if state.dailyReady then "CLAIM" else "Claimed", UDim2.fromOffset(200, 54), UDim2.new(0.5, -100, 0, 130), if state.dailyReady then GREEN else GREY, 24, function()
		if state.dailyReady then
			ActionEvent:FireServer("daily")
		end
	end)
end

local PASS_TEXT = { DoubleCoins = { "2x Coins", "Double every gem, forever" }, Magnet = { "Gem Magnet", "Pick up gems from far away" } }
local shopOpen = false
function draw.Shop()
	for name, id in Config.GamePasses do
		if id ~= 0 then
			local item = row(68)
			label(item, PASS_TEXT[name][1], UDim2.new(1, -140, 0, 30), UDim2.fromOffset(12, 6), 20, LEFT)
			label(item, PASS_TEXT[name][2], UDim2.new(1, -140, 0, 24), UDim2.fromOffset(12, 36), 15, LEFT)
			local owned = state.passes[name]
			button(item, if owned then "Owned" else "View", UDim2.fromOffset(108, 46), UDim2.new(1, -118, 0, 11), if owned then GREY else GREEN, 20, function()
				if not owned then
					MarketplaceService:PromptGamePassPurchase(player, id)
				end
			end)
		end
	end
	for _, product in Config.Products do
		if product.id ~= 0 then
			local item = row(68)
			local coins = Economy.packCoins(state, product.minutes, product.minimum)
			label(item, product.name, UDim2.new(1, -140, 0, 30), UDim2.fromOffset(12, 6), 20, LEFT)
			label(item, `+{Economy.format(coins)} coins`, UDim2.new(1, -140, 0, 24), UDim2.fromOffset(12, 36), 15, LEFT)
			button(item, "View", UDim2.fromOffset(108, 46), UDim2.new(1, -118, 0, 11), GREEN, 20, function()
				MarketplaceService:PromptProductPurchase(player, product.id)
			end)
		end
	end
end
for _, id in Config.GamePasses do
	shopOpen = shopOpen or id ~= 0
end
for _, product in Config.Products do
	shopOpen = shopOpen or product.id ~= 0
end

-- A panel is rebuilt only when what it shows has changed. Rebuilding on every coin
-- would destroy buttons under the player's finger and swallow their taps.
local shown = ""
local function signature(): string
	local parts = { openName or "", tostring(state.rebirths), tostring(state.dailyReady), tostring(state.streak) }
	if openName == "Upgrades" then
		for _, upgrade in Config.Upgrades do
			local level = state.upgrades[upgrade.id] or 0
			table.insert(parts, `{level}:{state.coins >= Economy.upgradeCost(upgrade.id, level)}`)
		end
	elseif openName == "Evolve" then
		local cost = Economy.rebirthCost(state.rebirths)
		table.insert(parts, if state.coins >= cost then "ready" else Economy.format(state.coins))
	elseif openName == "Gems" then
		table.insert(parts, tostring(state.upgrades.luck))
		for _, gem in Config.Gems do
			table.insert(parts, tostring(state.index[gem.id]))
		end
	elseif openName == "Shop" then
		for name in Config.GamePasses do
			table.insert(parts, tostring(state.passes[name]))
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
	openName = if openName == name then nil else name
	panel.Visible = openName ~= nil
	body.CanvasPosition = Vector2.zero
	redrawPanel()
end
button(panel, "X", UDim2.fromOffset(38, 38), UDim2.new(1, -46, 0, 8), Color3.fromRGB(215, 60, 60), 20, function()
	openName = nil
	panel.Visible = false
end)

local menuNames = { "Upgrades", "Evolve", "Gems", "Gift" }
if shopOpen then
	table.insert(menuNames, "Shop")
end
local menu: { [string]: TextButton } = {}
for i, name in menuNames do
	menu[name] = button(root, name, UDim2.fromOffset(104, 42), UDim2.new(0, 10, 0.5, -170 + (i - 1) * 50), PANEL, 18, function()
		toggle(name)
	end)
end

-- State from the server ----------------------------------------------------

local function hint(): string
	if state.funnel < 2 then
		return "Tap STOKE to make your volcano erupt!"
	elseif state.funnel < 3 then
		return "Run over the gems before they cool!"
	elseif state.funnel < 4 then
		return if state.coins >= Economy.upgradeCost("heat", 0) then "Open Upgrades and buy one!" else "Grab more gems to afford an upgrade!"
	elseif state.coins >= Economy.rebirthCost(state.rebirths) then
		return "Your volcano is ready to EVOLVE!"
	end
	return ""
end

local lastPanelDraw = 0
local panelStale = false
local firstState = true
StateEvent.OnClientEvent:Connect(function(new: any)
	state = new
	coinLabel.Text = Economy.format(state.coins) .. " coins"
	bonusLabel.Text = `Earning x{string.format("%.1f", state.multiplier)}  (+10% per friend here)`
	hintLabel.Text = hint()
	local canUpgrade = false
	for _, upgrade in Config.Upgrades do
		local level = state.upgrades[upgrade.id] or 0
		canUpgrade = canUpgrade or (level < upgrade.max and state.coins >= Economy.upgradeCost(upgrade.id, level))
	end
	menu.Upgrades.BackgroundColor3 = if canUpgrade then GREEN else PANEL
	menu.Evolve.BackgroundColor3 = if state.coins >= Economy.rebirthCost(state.rebirths) then GREEN else PANEL
	menu.Gift.BackgroundColor3 = if state.dailyReady then GREEN else PANEL
	panelStale = true
	if firstState then
		firstState = false
		-- Returning players see their gift straight away; new players learn to play first.
		if state.dailyReady and state.funnel >= 4 then
			toggle("Gift")
		end
	end
end)

-- Flying gems --------------------------------------------------------------

type Flying = { part: Part, from: Vector3, to: Vector3, start: number, flight: number, spin: number }
local gems: { [number]: Flying } = {}
local gemFolder = make("Folder", { Name = "GemVisuals" }, workspace)
local shake = 0

EruptEvent.OnClientEvent:Connect(function(owner: Player, crater: Vector3, drawn: any, mega: boolean)
	local mine = owner == player
	for _, info in drawn do
		local gem = Config.Gems[info.tier]
		local size = 1.1 + info.tier * 0.18
		local item: Part = make("Part", {
			Size = Vector3.new(size, size, size), Color = gem.color, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
			Material = Enum.Material.Neon, CastShadow = false, Position = crater, Transparency = if mine then 0 else 0.55,
		}, gemFolder)
		if mine and info.tier >= 5 then
			make("PointLight", { Color = gem.color, Range = 16, Brightness = 3 }, item)
			local tag = make("BillboardGui", { Size = UDim2.fromOffset(130, 26), StudsOffset = Vector3.new(0, 3, 0), AlwaysOnTop = true }, item)
			label(tag, gem.name .. "!", UDim2.fromScale(1, 1), UDim2.new(), 20, { TextColor3 = gem.color })
		end
		gems[info.id] = { part = item, from = crater, to = info.position, start = os.clock(), flight = info.flight, spin = math.random() * 6 }
	end
	if mine then
		shake = if mega then 0.35 else 0.6
		boomSound.PlaybackSpeed = 0.5 + math.random() * 0.1
		boomSound:Play()
	end
end)

local pitch = 1
local lastPickup = 0
CollectEvent.OnClientEvent:Connect(function(owner: Player, taken: any)
	for _, info in taken do
		local gem = gems[info.id]
		gems[info.id] = nil
		if gem then
			local where = gem.part.Position
			gem.part:Destroy()
			if owner == player then
				local anchor = make("Part", { Size = Vector3.one, Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Position = where }, gemFolder)
				local pop = make("BillboardGui", { Size = UDim2.fromOffset(120, 34), AlwaysOnTop = true }, anchor)
				label(pop, "+" .. Economy.format(info.coins), UDim2.fromScale(1, 1), UDim2.new(), 24, { TextColor3 = gem.part.Color, TextStrokeTransparency = 0 })
				TweenService:Create(anchor, TweenInfo.new(0.7), { Position = where + Vector3.new(0, 6, 0) }):Play()
				Debris:AddItem(anchor, 0.7)
			end
		end
	end
	if owner == player then
		-- Picking gems up quickly raises the note, like a combo.
		pitch = if os.clock() - lastPickup < 1 then math.min(pitch + 0.06, 2) else 1
		lastPickup = os.clock()
		pickupSound.PlaybackSpeed = pitch
		pickupSound:Play()
	end
end)

RunService.RenderStepped:Connect(function(dt: number)
	local now = os.clock()
	for id, gem in gems do
		local age = now - gem.start
		local progress = math.min(age / gem.flight, 1)
		local position = gem.from:Lerp(gem.to, progress) + Vector3.new(0, 26 * 4 * progress * (1 - progress) * 0.6, 0)
		if progress >= 1 then
			position += Vector3.new(0, 0.5 + math.sin(now * 3 + gem.spin) * 0.3, 0)
		end
		gem.part.CFrame = CFrame.new(position) * CFrame.Angles(0.6, now * 2 + gem.spin, 0.6)
		local left = gem.flight + Config.GemLifetime - age
		if left < 5 then -- cooling: blink as a warning
			gem.part.Transparency = if math.floor(now * 6) % 2 == 0 then 0.2 else 0.75
		end
		if left <= 0 then
			gem.part:Destroy()
			gems[id] = nil
		end
	end

	local camera = workspace.CurrentCamera
	if shake > 0.02 and camera then
		shake *= math.exp(-6 * dt)
		camera.CFrame *= CFrame.new((math.random() - 0.5) * shake, (math.random() - 0.5) * shake, 0)
	end

	local heat = (player:GetAttribute("Heat") or 0) :: number
	heatFill.Size = heatFill.Size:Lerp(UDim2.fromScale(math.clamp(heat / 100, 0, 1), 1), math.min(dt * 12, 1))
	if state then
		-- Every volcano erupts by itself; tapping only makes it sooner.
		local wait = math.ceil((100 - heat) / (Config.PassiveHeat * Economy.heatMultiplier(state)))
		heatText.Text = if heat >= 100 then "ERUPTING!" else `Erupts in {wait}s  (tap to speed up)`
	end

	local seconds = (workspace:GetAttribute("MegaSeconds") or 0) :: number
	megaLabel.Text = if workspace:GetAttribute("MegaOn")
		then `MEGA ERUPTION! {seconds}s left`
		else string.format("Mega Eruption in %d:%02d", seconds // 60, seconds % 60)

	if panelStale and openName and now - lastPanelDraw > 0.33 then
		panelStale = false
		lastPanelDraw = now
		redrawPanel()
	end
end)

-- Start each life behind your character, looking at your own volcano.
local function faceVolcano()
	task.wait(0.2)
	local center = player:GetAttribute("PlotCenter") :: Vector3?
	local character = player.Character
	local body = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = workspace.CurrentCamera
	if center and body and camera then
		local away = (body.Position - center) * Vector3.new(1, 0, 1)
		local humanoid = (character :: Model):FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
		camera.CameraType = Enum.CameraType.Custom
		camera.CFrame = CFrame.lookAt(body.Position + away.Unit * 18 + Vector3.new(0, 9, 0), center + Vector3.new(0, 7, 0))
	end
end
player:GetAttributeChangedSignal("Arrivals"):Connect(faceVolcano)
if player:GetAttribute("Arrivals") then
	task.spawn(faceVolcano)
end

ActionEvent:FireServer("ready")
