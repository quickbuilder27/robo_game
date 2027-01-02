--!strict
-- The referee. The server decides everything that matters (coins, gems, purchases);
-- players' devices only ask and draw, so cheaters cannot give themselves coins.
local AnalyticsService = game:GetService("AnalyticsService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local PlayerData = require(script.Parent.PlayerData)
local Plots = require(script.Parent.Plots)

type LiveGem = { tier: number, position: Vector3, landsAt: number, expires: number }
type Session = {
	player: Player,
	data: Economy.Data,
	canSave: boolean,
	plot: Plots.Plot,
	heat: number,
	stokes: number,
	lastEruption: number,
	gems: { [number]: LiveGem },
	passes: { [string]: boolean },
	friends: number,
	dirty: boolean,
}

local sessions: { [Player]: Session } = {}
local nextGemId = 0
local rng = Random.new()
local shuttingDown = false
local savesRunning = 0 -- the server must not close while this is above 0

local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local function remote(name: string): RemoteEvent
	local event = Instance.new("RemoteEvent")
	event.Name = name
	event.Parent = remotes
	return event
end
local StateEvent = remote("State") -- server -> one player: your numbers
local EruptEvent = remote("Erupt") -- server -> everyone: draw these gems
local CollectEvent = remote("Collect") -- server -> everyone: gems picked up
local ToastEvent = remote("Toast") -- server -> player(s): message
local StokeEvent = remote("Stoke")
local ActionEvent = remote("Action") -- player -> server: buy / rebirth / daily / ready
remotes.Parent = ReplicatedStorage

-- Funnel: shows in Creator Dashboard > Analytics where new players give up.
local FUNNEL = { "Joined", "First eruption", "First gem", "First upgrade", "First rebirth" }
local function funnel(session: Session, step: number)
	if session.data.funnel == step - 1 then
		session.data.funnel = step
		pcall(function()
			AnalyticsService:LogOnboardingFunnelStepEvent(session.player, step, FUNNEL[step])
		end)
	end
end

local function coinMultiplier(session: Session): number
	local friends = math.min(session.friends * Config.FriendBonus, Config.MaxFriendBonus)
	local pass = if session.passes.DoubleCoins then 2 else 1
	return Economy.rebirthMultiplier(session.data.rebirths) * (1 + friends) * pass
end

local function sendState(session: Session)
	local data = session.data
	StateEvent:FireClient(session.player, {
		coins = data.coins,
		rebirths = data.rebirths,
		upgrades = data.upgrades,
		index = data.index,
		streak = data.streak,
		funnel = data.funnel,
		dailyReady = Economy.dailyReady(data, os.time()),
		dailyStreak = Economy.nextStreak(data, os.time()),
		multiplier = coinMultiplier(session),
		passes = session.passes,
	})
	local stats = session.player:FindFirstChild("leaderstats")
	if stats then
		(stats:FindFirstChild("Coins") :: IntValue).Value = math.floor(data.coins);
		(stats:FindFirstChild("Rebirths") :: IntValue).Value = data.rebirths
	end
end

local function applySpeed(session: Session)
	local character = session.player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = Economy.walkSpeed(session.data)
	end
end

local function erupt(session: Session, luckBoost: number, mega: boolean)
	local now = os.clock()
	local plot = session.plot
	local luck = Economy.luck(session.data) * luckBoost
	local outer = Config.PlotSize / 2 - 3
	local drawn = {}
	for _ = 1, Economy.gemCount(session.data) do
		nextGemId += 1
		local angle = rng:NextNumber(0, 2 * math.pi)
		local distance = rng:NextNumber(plot.innerRadius, outer)
		local position = plot.center + Vector3.new(math.cos(angle) * distance, 1.6, math.sin(angle) * distance)
		local flight = rng:NextNumber(0.9, 1.6)
		local tier = Economy.pickGem(rng:NextNumber(), luck)
		session.gems[nextGemId] = {
			tier = tier, position = position, landsAt = now + flight, expires = now + flight + Config.GemLifetime,
		}
		table.insert(drawn, { id = nextGemId, tier = tier, position = position, flight = flight })
	end
	local crater = plot.model:FindFirstChild("Crater") :: BasePart
	EruptEvent:FireAllClients(session.player, crater.Position, drawn, mega)
end

local function collectNearby(session: Session, now: number)
	local character = session.player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local radius = if session.passes.Magnet then Config.MagnetRadius else Config.CollectRadius
	local taken = {}
	for id, gem in session.gems do
		if now > gem.expires then
			session.gems[id] = nil
		elseif root and now >= gem.landsAt then
			local offset = root.Position - gem.position
			if Vector2.new(offset.X, offset.Z).Magnitude <= radius and math.abs(offset.Y) < 12 then
				session.gems[id] = nil
				local info = Config.Gems[gem.tier]
				local coins = info.value * coinMultiplier(session)
				local index = session.data.index
				if not index[info.id] then
					local bonus = Economy.discoveryBonus(info)
					coins += bonus
					ToastEvent:FireClient(session.player, `New gem discovered: {info.name}! +{Economy.format(bonus)} bonus`, gem.tier)
				end
				if gem.tier >= 7 then
					ToastEvent:FireAllClients(`{session.player.DisplayName} found a {info.name}!!`, gem.tier)
				end
				index[info.id] = (index[info.id] or 0) + 1
				session.data.coins += coins
				table.insert(taken, { id = id, coins = coins })
			end
		end
	end
	if #taken > 0 then
		funnel(session, 3)
		session.dirty = true
		CollectEvent:FireAllClients(session.player, taken)
	end
end

StokeEvent.OnServerEvent:Connect(function(player: Player)
	local session = sessions[player]
	if session and session.stokes < Config.MaxStokesPerSecond then
		session.stokes += 1
		session.heat += Config.StokeHeat * Economy.heatMultiplier(session.data)
	end
end)

ActionEvent.OnServerEvent:Connect(function(player: Player, action: any, argument: any)
	local session = sessions[player]
	if not session then
		return
	end
	local data = session.data
	if action == "ready" then
		session.dirty = true
	elseif action == "buy" then
		local upgrade = Economy.getUpgrade(argument)
		if not upgrade then
			return
		end
		local level = Economy.level(data, upgrade.id)
		local cost = Economy.upgradeCost(upgrade.id, level)
		if level < upgrade.max and data.coins >= cost then
			data.coins -= cost
			data.upgrades[upgrade.id] = level + 1
			applySpeed(session)
			funnel(session, 4)
			session.dirty = true
		end
	elseif action == "rebirth" then
		local cost = Economy.rebirthCost(data.rebirths)
		if data.coins >= cost then
			data.coins -= cost -- extra coins are kept
			data.upgrades = {}
			data.rebirths += 1
			Plots.redraw(session.plot, data.rebirths)
			applySpeed(session)
			funnel(session, 5)
			session.dirty = true
			ToastEvent:FireAllClients(`{player.DisplayName}'s volcano EVOLVED! (Rebirth {data.rebirths})`, 6)
		end
	elseif action == "daily" then
		local now = os.time()
		if Economy.dailyReady(data, now) then
			local streak = Economy.nextStreak(data, now)
			local coins = Economy.dailyCoins(data, streak)
			data.streak = streak
			data.lastDay = Economy.today(now)
			data.coins += coins
			session.dirty = true
			ToastEvent:FireClient(player, `Day {streak} gift: +{Economy.format(coins)} coins! Come back tomorrow for more.`, 3)
		end
	end
end)

-- Purchases ---------------------------------------------------------------

local function ownsPass(session: Session, id: number): (boolean, boolean)
	local ok, owns = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(session.player.UserId, id)
	end)
	return ok, ok and owns
end

local function checkPasses(session: Session)
	for name, id in Config.GamePasses do
		if id ~= 0 then
			task.spawn(function()
				-- Roblox's check sometimes fails; retry so a paying player is never left without their pass.
				for attempt = 1, 5 do
					local ok, owns = ownsPass(session, id)
					if ok then
						if owns then
							session.passes[name] = true
							session.dirty = true
						end
						return
					end
					task.wait(attempt * 2)
				end
			end)
		end
	end
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: any, passId: number, bought: boolean)
	local session = sessions[player]
	if session and bought then
		for name, id in Config.GamePasses do
			if id == passId and not session.passes[name] then
				-- Cheaters can fake this "finished" message, so ask Roblox who really owns the pass.
				-- Its answer can lag a little behind a real purchase, hence the retries.
				for attempt = 0, 6 do
					task.wait(attempt * 2)
					if sessions[player] ~= session then
						return
					end
					local _, owns = ownsPass(session, id)
					if owns then
						session.passes[name] = true
						session.dirty = true
						ToastEvent:FireClient(player, "Thank you! Your game pass is active.", 4)
						return
					end
				end
				ToastEvent:FireClient(player, "Roblox is still confirming your pass. Rejoin to switch it on.", 4)
			end
		end
	end
end)

-- Roblox re-sends a receipt until we answer PurchaseGranted, so we remember receipts
-- in the save and only confirm once the coins are definitely stored.
MarketplaceService.ProcessReceipt = function(receipt: any)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local session = player and sessions[player]
	if not session or not session.canSave then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local data = session.data
	if not table.find(data.receipts, receipt.PurchaseId) then
		local product = nil
		for _, candidate in Config.Products do
			if candidate.id ~= 0 and candidate.id == receipt.ProductId then
				product = candidate
			end
		end
		if not product then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local coins = Economy.packCoins(data, product.minutes, product.minimum)
		data.coins += coins
		table.insert(data.receipts, receipt.PurchaseId)
		if #data.receipts > 50 then
			table.remove(data.receipts, 1)
		end
		session.dirty = true
		ToastEvent:FireClient(session.player, `Thank you! +{Economy.format(coins)} coins`, 4)
	end
	if PlayerData.save(session.player.UserId, data, false) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- Joining and leaving -----------------------------------------------------

local function countFriends(session: Session)
	local friends = 0
	for other in table.clone(sessions) do -- clone: the friend check below pauses
		if other ~= session.player then
			local ok, yes = pcall(function()
				return session.player:IsFriendsWithAsync(other.UserId)
			end)
			if ok and yes then
				friends += 1
			end
		end
	end
	if friends ~= session.friends then
		session.friends = friends
		session.dirty = true
	end
end

local function recountEveryone()
	for _, session in sessions do
		task.spawn(countFriends, session)
	end
end

local joining: { [Player]: boolean } = {}

local function onJoin(player: Player)
	if joining[player] or sessions[player] then
		return
	end
	joining[player] = true
	local function stillHere(): boolean
		return player.Parent ~= nil
	end

	local data, canSave = PlayerData.load(player.UserId, stillHere)
	joining[player] = nil
	if not data then
		if stillHere() then
			player:Kick("Your volcano is still being saved. Please rejoin in a few minutes. Nothing was lost!")
		end
		return
	end
	if not stillHere() then
		if canSave then
			PlayerData.save(player.UserId, data, true)
		end
		return
	end
	local plot = Plots.claim(player)
	if not plot then
		if canSave then
			PlayerData.save(player.UserId, data, true)
		end
		player:Kick("This server is full. Please join another one!")
		return
	end

	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	for _, name in { "Coins", "Rebirths" } do
		local value = Instance.new("IntValue")
		value.Name = name
		value.Parent = stats
	end
	stats.Parent = player

	local session: Session = {
		player = player, data = data, canSave = canSave, plot = plot, heat = 0, stokes = 0,
		lastEruption = 0, gems = {}, passes = {}, friends = 0, dirty = true,
	}
	local offline = Economy.offlineCoins(data, os.time())
	data.coins += offline
	data.lastSeen = os.time()
	sessions[player] = session
	Plots.redraw(plot, data.rebirths)
	funnel(session, 1)

	local function onCharacter(character: Model)
		local root = character:WaitForChild("HumanoidRootPart", 10)
		character:WaitForChild("Humanoid", 10)
		task.wait(0.1)
		if root and sessions[player] == session then
			character:PivotTo(plot.spawn)
			applySpeed(session)
			player:SetAttribute("PlotCenter", plot.center)
			player:SetAttribute("Arrivals", (player:GetAttribute("Arrivals") or 0) :: number + 1)
		end
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	-- Safety net: nobody should ever be left without a character.
	task.delay(6, function()
		if sessions[player] == session and not player.Character then
			warn("[Spawn] No character appeared, creating one")
			player:LoadCharacterAsync()
		end
	end)

	if offline > 0 then
		task.delay(3, function()
			ToastEvent:FireClient(player, `Welcome back! Your volcano made {Economy.format(offline)} coins while you were away.`, 3)
		end)
	end
	task.spawn(checkPasses, session)
	recountEveryone()
end

local function onLeave(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	Plots.release(session.plot)
	recountEveryone()
	if session.canSave then
		savesRunning += 1
		PlayerData.save(player.UserId, session.data, true)
		savesRunning -= 1
	end
end

Plots.build()
Players.PlayerAdded:Connect(onJoin)
Players.PlayerRemoving:Connect(onLeave)
for _, player in Players:GetPlayers() do
	task.spawn(onJoin, player)
end

game:BindToClose(function()
	shuttingDown = true
	for player in table.clone(sessions) do
		task.spawn(onLeave, player)
	end
	-- Also covers players who left a moment ago and are still being saved.
	local deadline = os.clock() + 25
	while savesRunning > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)

-- Autosave
task.spawn(function()
	while not shuttingDown do
		task.wait(60)
		for player, session in table.clone(sessions) do
			if session.canSave and sessions[player] == session then
				task.spawn(function()
					local _, lost = PlayerData.save(player.UserId, session.data, false)
					if lost and sessions[player] == session then
						-- Playing on would earn coins that can never be saved.
						session.canSave = false
						player:Kick("Your volcano is open in another server. Please rejoin!")
					end
				end)
			end
		end
	end
end)

-- Main loop ---------------------------------------------------------------

local TICK = 0.1
local lastTick = os.clock()
local stokeReset = 0
local megaStarts = os.clock() + Config.MegaEvery
local megaOn = false
workspace:SetAttribute("MegaOn", false)
workspace:SetAttribute("MegaSeconds", Config.MegaEvery)

while not shuttingDown do
	task.wait(TICK)
	local now = os.clock()
	local dt = now - lastTick
	lastTick = now

	if not megaOn and now >= megaStarts then
		megaOn = true
		ToastEvent:FireAllClients("MEGA ERUPTION! Every volcano goes wild. Grab everything!", 6)
	elseif megaOn and now >= megaStarts + Config.MegaLength then
		megaOn = false
		megaStarts = now + Config.MegaEvery
	end
	local seconds = math.ceil(if megaOn then megaStarts + Config.MegaLength - now else megaStarts - now)
	workspace:SetAttribute("MegaOn", megaOn)
	workspace:SetAttribute("MegaSeconds", seconds)

	stokeReset += dt
	local resetStokes = stokeReset >= 1
	if resetStokes then
		stokeReset = 0
	end

	for player, session in sessions do
		if resetStokes then
			session.stokes = 0
		end
		session.heat = math.min(100, session.heat + Config.PassiveHeat * Economy.heatMultiplier(session.data) * dt)
		local sinceLast = now - session.lastEruption
		if session.heat >= 100 and sinceLast >= Config.MinEruptionGap then
			session.heat = 0
			session.lastEruption = now
			erupt(session, if megaOn then Config.MegaLuck else 1, megaOn)
			if session.data.funnel == 1 then
				funnel(session, 2)
				session.dirty = true
			end
		elseif megaOn and sinceLast >= Config.MegaEruptionGap then
			session.lastEruption = now
			erupt(session, Config.MegaLuck, true)
		end
		player:SetAttribute("Heat", math.floor(session.heat))
		collectNearby(session, now)
		if session.dirty then
			session.dirty = false
			sendState(session)
		end
	end
end
