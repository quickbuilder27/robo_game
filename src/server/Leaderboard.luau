--!strict
-- The wooden board: top treasure hunters across every server.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Economy = require(ReplicatedStorage.Shared.Economy)

local Leaderboard = {}
local ROWS = 10
local store: any = nil
pcall(function()
	store = DataStoreService:GetOrderedDataStore("TopHunters_v1")
end)

local sent: { [number]: number } = {}
local names: { [number]: string } = {}
local lists: { TextLabel } = {}

function Leaderboard.build(board: BasePart)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.CanvasSize = Vector2.new(600, 500)
		gui.LightInfluence = 0
		for i, info in { { "TOP TREASURE HUNTERS", 0, 70, 42 }, { "Scores appear once the game is published.", 80, 410, 32 } } :: { { any } } do
			local text = Instance.new("TextLabel")
			text.Position = UDim2.fromOffset(20, info[2])
			text.Size = UDim2.fromOffset(560, info[3])
			text.TextSize = info[4]
			text.Text = info[1]
			text.BackgroundTransparency = 1
			text.Font = Enum.Font.FredokaOne
			text.TextColor3 = if i == 1 then Color3.fromRGB(255, 215, 90) else Color3.fromRGB(255, 255, 255)
			text.TextWrapped = true
			text.TextYAlignment = if i == 1 then Enum.TextYAlignment.Center else Enum.TextYAlignment.Top
			text.Parent = gui
			if i == 2 then
				table.insert(lists, text)
			end
		end
		gui.Parent = board
	end
end

function Leaderboard.submit(userId: number, found: number)
	if store and found > 0 and sent[userId] ~= found then
		local ok = pcall(function()
			store:SetAsync(tostring(userId), math.floor(found))
		end)
		if ok then
			sent[userId] = found
		end
	end
end

local function nameOf(userId: number): string
	if not names[userId] then
		local ok, name = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		if not ok then
			return "Mystery hunter"
		end
		names[userId] = name
	end
	return names[userId]
end

function Leaderboard.refresh()
	if not store then
		return
	end
	local ok, page = pcall(function()
		return store:GetSortedAsync(false, ROWS):GetCurrentPage()
	end)
	if not ok then
		return
	end
	local lines = {}
	for rank, entry in page do
		table.insert(lines, `{rank}. {nameOf(tonumber(entry.key) or 0)}  -  {Economy.format(entry.value)}`)
	end
	for _, list in lists do
		list.Text = if #lines > 0 then table.concat(lines, "\n") else "Nobody yet. Be the first!"
	end
end

return Leaderboard
