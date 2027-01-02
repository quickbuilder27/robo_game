--!strict
-- The referee. The server decides everything that matters (coins, treasure, purchases);
-- players' devices only ask and draw, so cheaters cannot give themselves coins.
local AnalyticsService = game:GetService("AnalyticsService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local Leaderboard = require(script.Parent.Leaderboard)
local PlayerData = require(script.Parent.PlayerData)
local Plots = require(script.Parent.Plots)

type LiveTreasure = { tier: number, position: Vector3, landsAt: number, expires: number }
type Session = {
	player: Player,
	data: Economy.Data,
	canSave: boolean,
	plot: Plots.Plot,
	meter: number,
	tickles: number,
	lastSneeze: number,
	treasure: { [number]: LiveTreasure },
	passes: { [string]: boolean },
	friends: number,
	dirty: boolean,
}

local sessions: { [Player]: Session } = {}
local grumbleTreasure: { [number]: LiveTreasure } = {} -- belongs to whoever grabs it first
local nextId = 0
local rng = Random.new()
local shuttingDown = false
local savesRunning = 0 -- the server must not close while this is above 0

local function random(): number
	return rng:NextNumber()
end

local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local function remote(name: string): RemoteEvent
	local event = Instance.new("RemoteEvent")
	event.Name = name
	event.Parent = remotes
	return event
end
local StateEvent = remote("State") -- server -> one player: your numbers
local SneezeEvent = remote("Sneeze") -- server -> everyone: draw this treasure
local CollectEvent = remote("Collect") -- server -> everyone: treasure picked up
local ToastEvent = remote("Toast") -- server -> player(s): message
local TickleEvent = remote("Tickle")
local ActionEvent = remote("Action") -- player -> server: buy / bird / grow / daily / quest / ready
remotes.Parent = ReplicatedStorage

-- Funnel: shows in Creator Dashboard > Analytics where new players give up.
local FUNNEL = { "Joined", "First sneeze", "First treasure", "First upgrade", "First grow up" }
local function funnel(session: Session, step: number)
	if session.data.funnel == step - 1 then
		session.data.funnel = step
		session.dirty = true
		pcall(function()
			AnalyticsService:LogOnboardingFunnelStepEvent(session.player, step, FUNNEL[step])
		end)
	end
end

local function coinMultiplier(session: Session): number
	local friends = math.min(session.friends * Config.FriendBonus, Config.MaxFriendBonus)
	local pass = if session.passes.DoubleCoins then 2 else 1
	return Economy.baseMultiplier(session.data) * (1 + friends) * pass
end

local function questProgress(session: Session, id: string, amount: number)
	local data = session.data
	Economy.rollQuests(data, os.time())
	for _, quest in Economy.questsFor(data.quests.day) do
		if quest.id == id and not Economy.questDone(data, quest) then
			data.quests.progress[id] = math.min((data.quests.progress[id] or 0) + amount, quest.goal)
			session.dirty = true
			if Economy.questDone(data, quest) then
				ToastEvent:FireClient(session.player, "Quest complete! Open Daily to get your reward.", 3)
			end
		end
	end
end

local function sendState(session: Session)
	local data = session.data
	local now = os.time()
	Economy.rollQuests(data, now)
	StateEvent:FireClient(session.player, {
		coins = data.coins,
		rebirths = data.rebirths,
		upgrades = data.upgrades,
		index = data.index,
		birds = data.birds,
		bird = data.bird,
		quests = data.quests,
		streak = data.streak,
		funnel = data.funnel,
		dailyReady = Economy.dailyReady(data, now),
		dailyStreak = Economy.nextStreak(data, now),
		multiplier = coinMultiplier(session),
		passes = session.passes,
	})
	session.player:SetAttribute("Bird", data.bird)
	local stats = session.player:FindFirstChild("leaderstats")
	if stats then
		(stats:FindFirstChild("Coins") :: IntValue).Value = math.floor(data.coins);
		(stats:FindFirstChild("Dragon Level") :: IntValue).Value = data.rebirths + 1
	end
end

local function applySpeed(session: Session)
	local character = session.player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = Economy.walkSpeed(session.data)
	end
end

-- Throws `count` treasures. Returns what the players' screens need to draw them.
local function throwTreasure(into: { [number]: LiveTreasure }, count: number, luck: number, spot: () -> Vector3): { any }
	local now = os.clock()
	local drawn = {}
	for _ = 1, count do
		nextId += 1
		local flight = 0.9 + random() * 0.7
		local tier = Economy.pickTreasure(random(), luck)
		local position = spot()
		into[nextId] = { tier = tier, position = position, landsAt = now + flight, expires = now + flight + Config.TreasureLifetime }
		table.insert(drawn, { id = nextId, tier = tier, position = position, flight = flight })
	end
	return drawn
end

local function sneeze(session: Session)
	local plot = session.plot
	local drawn = throwTreasure(session.treasure, Economy.treasureCount(session.data), Economy.luck(session.data), function()
		return Plots.landingSpot(plot, random)
	end)
	SneezeEvent:FireAllClients(session.player, plot.nose, drawn)
	questProgress(session, "sneeze", 1)
	funnel(session, 2)
end

local function sneezeGrumble()
	local players = 0
	for _ in sessions do
		players += 1
	end
	local drawn = throwTreasure(grumbleTreasure, Config.MegaTreasures + Config.MegaTreasuresPerPlayer * players, Config.MegaLuck, function()
		local angle, distance = random() * 2 * math.pi, 30 + random() * 28
		return Vector3.new(math.cos(angle) * distance, 1.8, math.sin(angle) * distance)
	end)
	-- 13 and 14.5 are where the nose sits on the dragon model; Old Grumble faces -Z.
	local nose = Vector3.new(0, 14.5, -13) * Config.GrumbleScale
	SneezeEvent:FireAllClients(nil, nose, drawn)
end

local function pickUp(session: Session, treasure: LiveTreasure, mega: boolean): number
	local data = session.data
	local info = Config.Treasures[treasure.tier]
	local coins = info.value * coinMultiplier(session) * (if mega then Economy.megaMultiplier(data) else 1)
	if not data.index[info.id] then
		local bonus = Economy.discoveryBonus(info)
		coins += bonus
		ToastEvent:FireClient(session.player, `New treasure for your hoard: {info.name}! +{Economy.format(bonus)} bonus`, treasure.tier)
	end
	if treasure.tier >= 7 then
		ToastEvent:FireAllClients(`{session.player.DisplayName} found a {info.name}!!`, treasure.tier)
	end
	data.index[info.id] = (data.index[info.id] or 0) + 1
	data.found += 1
	data.coins += coins
	questProgress(session, "treasure", 1)
	if mega then
		questProgress(session, "mega", 1)
	end
	if treasure.tier >= Config.RareTier then
		questProgress(session, "rare", 1)
	end
	return coins
end

local function collectFrom(session: Session, pool: { [number]: LiveTreasure }, mega: boolean, root: BasePart?, now: number)
	local radius = if session.passes.Magnet then Config.MagnetRadius else Config.CollectRadius
	local taken = {}
	for id, treasure in pool do
		if now > treasure.expires then
			pool[id] = nil
		elseif root and now >= treasure.landsAt then
			local offset = root.Position - treasure.position
			if Vector2.new(offset.X, offset.Z).Magnitude <= radius and math.abs(offset.Y) < 12 then
				pool[id] = nil
				table.insert(taken, { id = id, coins = pickUp(session, treasure, mega) })
			end
		end
	end
	if #taken > 0 then
		funnel(session, 3)
		session.dirty = true
		CollectEvent:FireAllClients(session.player, taken)
	end
end

TickleEvent.OnServerEvent:Connect(function(player: Player)
	local session = sessions[player]
	if session and session.tickles < Config.MaxTicklesPerSecond then
		session.tickles += 1
		session.meter += Config.TickleAmount * Economy.itchMultiplier(session.data)
	end
end)

-- What players may ask for. Each one re-checks everything; nothing from the player is trusted.
local actions: { [string]: (Session, any) -> () } = {}

function actions.ready(session: Session)
	session.dirty = true
end

function actions.buy(session: Session, id: any)
	local data = session.data
	local upgrade = Economy.getUpgrade(id)
	if not upgrade then
		return
	end
	local level = Economy.level(data, upgrade.id)
	local cost = Economy.upgradeCost(upgrade.id, level)
	if level < upgrade.max and data.coins >= cost then
		data.coins -= cost
		data.upgrades[upgrade.id] = level + 1
		applySpeed(session)
		questProgress(session, "upgrade", 1)
		funnel(session, 4)
		session.dirty = true
	end
end

function actions.bird(session: Session, id: any)
	local data = session.data
	local bird = Economy.getBird(id)
	if not bird then
		return
	end
	if not data.birds[bird.id] then
		if data.coins < bird.cost then
			return
		end
		data.coins -= bird.cost
		data.birds[bird.id] = true
		ToastEvent:FireClient(session.player, `{bird.name} is your friend forever! +{math.floor(bird.bonus * 100 + 0.5)}% coins`, 3)
	end
	data.bird = bird.id
	session.dirty = true
end

function actions.grow(session: Session)
	local data = session.data
	local cost = Economy.growCost(data.rebirths)
	if data.coins >= cost then
		data.coins -= cost -- extra coins are kept
		data.upgrades = {}
		data.rebirths += 1
		Plots.redraw(session.plot, data.rebirths)
		applySpeed(session)
		funnel(session, 5)
		session.dirty = true
		local name = Config.Skins[math.min(data.rebirths, #Config.Skins - 1) + 1].name
		ToastEvent:FireAllClients(`{session.player.DisplayName}'s dragon grew into a {name}!`, 6)
	end
end

function actions.daily(session: Session)
	local data = session.data
	local now = os.time()
	if Economy.dailyReady(data, now) then
		local streak = Economy.nextStreak(data, now)
		local coins = Economy.dailyCoins(data, streak)
		data.streak = streak
		data.lastDay = Economy.today(now)
		data.coins += coins
		session.dirty = true
		ToastEvent:FireClient(session.player, `Day {streak} gift: +{Economy.format(coins)} coins! Come back tomorrow for more.`, 3)
	end
end

function actions.quest(session: Session, id: any)
	local data = session.data
	Economy.rollQuests(data, os.time())
	for _, quest in Economy.questsFor(data.quests.day) do
		if quest.id == id and Economy.questDone(data, quest) and not data.quests.claimed[quest.id] then
			local coins = Economy.questCoins(data)
			data.quests.claimed[quest.id] = true
			data.coins += coins
			session.dirty = true
			ToastEvent:FireClient(session.player, `Quest reward: +{Economy.format(coins)} coins!`, 3)
		end
	end
end

ActionEvent.OnServerEvent:Connect(function(player: Player, action: any, argument: any)
	local session = sessions[player]
	local run = if type(action) == "string" then actions[action] else nil
	if session and run then
		run(session, argument)
	end
end)

-- Game passes --------------------------------------------------------------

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
	if not session or not bought then
		return
	end
	for name, id in Config.GamePasses do
		if id ~= 0 and id == passId and not session.passes[name] then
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
end)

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
	for _, session in table.clone(sessions) do
		task.spawn(countFriends, session)
	end
end

local function sendHome(session: Session)
	local character = session.player.Character
	if character then
		character:PivotTo(session.plot.spawn)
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
			player:Kick("Your dragon is still being saved. Please rejoin in a few minutes. Nothing was lost!")
		end
		return
	end
	if not stillHere() or shuttingDown then
		if canSave then
			savesRunning += 1
			PlayerData.save(player.UserId, data, true)
			savesRunning -= 1
		end
		return
	end

	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	for _, name in { "Coins", "Dragon Level" } do
		local value = Instance.new("IntValue")
		value.Name = name
		value.Parent = stats
	end
	stats.Parent = player

	local plot = Plots.claim(player)
	local session: Session = {
		player = player, data = data, canSave = canSave, plot = plot, meter = 0, tickles = 0,
		lastSneeze = 0, treasure = {}, passes = {}, friends = 0, dirty = true,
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
			sendHome(session)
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
			if sessions[player] == session then
				ToastEvent:FireClient(player, `Welcome back! Your dragon sneezed up {Economy.format(offline)} coins while you were away.`, 3)
			end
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
		Leaderboard.submit(player.UserId, session.data.found)
	end
end

Plots.build()
Leaderboard.build(workspace:WaitForChild("World"):WaitForChild("Board") :: BasePart)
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

-- Autosave, and the leaderboard every second round
task.spawn(function()
	local round = 0
	while not shuttingDown do
		task.spawn(Leaderboard.refresh)
		task.wait(60)
		round += 1
		for player, session in table.clone(sessions) do
			if session.canSave and sessions[player] == session then
				task.spawn(function()
					local _, lost = PlayerData.save(player.UserId, session.data, false)
					if lost and sessions[player] == session then
						-- Playing on would earn coins that can never be saved.
						session.canSave = false
						player:Kick("Your dragon is awake in another server. Please rejoin!")
					end
				end)
				if round % 2 == 0 then
					task.spawn(Leaderboard.submit, player.UserId, session.data.found)
				end
			end
		end
	end
end)

-- Main loop ---------------------------------------------------------------

local TICK = 0.1
local lastTick = os.clock()
local secondTimer = 0
local today = Economy.today(os.time())
local megaStarts = os.clock() + Config.MegaEvery
local megaOn = false
local lastGrumble = 0
workspace:SetAttribute("MegaOn", false)
workspace:SetAttribute("MegaSeconds", Config.MegaEvery)

while not shuttingDown do
	task.wait(TICK)
	local now = os.clock()
	local dt = now - lastTick
	lastTick = now

	if not megaOn and now >= megaStarts then
		megaOn = true
		megaStarts = now
		lastGrumble = now - Config.MegaSneezeGap + 3 -- three seconds to run over
		ToastEvent:FireAllClients("OLD GRUMBLE IS WAKING UP! Run to the middle!", 6)
	elseif megaOn and now >= megaStarts + Config.MegaLength then
		megaOn = false
		megaStarts = now + Config.MegaEvery
	end
	if megaOn and now - lastGrumble >= Config.MegaSneezeGap then
		lastGrumble = now
		sneezeGrumble()
	end

	secondTimer += dt
	local newSecond = secondTimer >= 1
	local newDay = false
	if newSecond then
		secondTimer = 0
		workspace:SetAttribute("MegaOn", megaOn)
		workspace:SetAttribute("MegaSeconds", math.ceil(if megaOn then megaStarts + Config.MegaLength - now else megaStarts - now))
		newDay = Economy.today(os.time()) ~= today
		today = Economy.today(os.time())
	end

	for player, session in sessions do
		if newSecond then
			session.tickles = 0
			session.dirty = session.dirty or newDay -- fresh quests and gift at midnight
		end
		session.meter = math.min(100, session.meter + Config.PassiveItch * Economy.itchMultiplier(session.data) * dt)
		if session.meter >= 100 and now - session.lastSneeze >= Config.MinSneezeGap then
			session.meter = 0
			session.lastSneeze = now
			sneeze(session)
		end
		player:SetAttribute("Meter", math.floor(session.meter))

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and root.Position.Y < -10 then
			sendHome(session) -- fell in the water
		end
		collectFrom(session, session.treasure, false, root, now)
		collectFrom(session, grumbleTreasure, true, root, now)
		if session.dirty then
			session.dirty = false
			sendState(session)
		end
	end
end
