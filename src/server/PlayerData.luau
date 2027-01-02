--!strict
-- Saves progress. Each save is "locked" to one server so two servers can never
-- overwrite each other (the usual cause of lost or duplicated progress).
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Economy = require(ReplicatedStorage.Shared.Economy)

local LOCK_SECONDS = 180
local SERVER_ID = HttpService:GenerateGUID(false)

local PlayerData = {}

local store: any = nil
local ok, problem = pcall(function()
	store = DataStoreService:GetDataStore("VolcanoSave_v1")
end)
if not ok then
	warn("[Save] Saving is off: " .. tostring(problem))
end

local function key(userId: number): string
	return "player_" .. userId
end

-- Returns data, or nil if it could not be loaded safely.
-- The second value says whether this session may save.
function PlayerData.load(userId: number, stillHere: () -> boolean): (Economy.Data?, boolean)
	for attempt = 1, 6 do
		if not store then
			break
		end
		local loaded: any = nil
		local success, err = pcall(function()
			store:UpdateAsync(key(userId), function(old: any): any
				loaded = nil
				local record = old or {}
				local lock = record.lock
				if lock and lock.id ~= SERVER_ID and os.time() - lock.time < LOCK_SECONDS then
					return nil -- another server still owns it
				end
				loaded = Economy.migrate(record.data)
				return { data = loaded, lock = { id = SERVER_ID, time = os.time() } }
			end)
		end)
		if success and loaded then
			return loaded, true
		end
		if not success then
			warn("[Save] Load failed: " .. tostring(err))
			if RunService:IsStudio() then
				break
			end
		end
		if RunService:IsStudio() and attempt >= 2 then
			break -- don't keep a tester waiting
		end
		if not stillHere() then
			return nil, false
		end
		task.wait(3 + attempt)
	end
	if RunService:IsStudio() then
		warn("[Save] Studio test: playing WITHOUT saving. See docs/GUIDE.md, step 3.")
		return Economy.newData(), false
	end
	return nil, false
end

-- First value: true only if the data is definitely stored.
-- Second value: true if another server has taken over this save, so this session must end.
function PlayerData.save(userId: number, data: Economy.Data, release: boolean): (boolean, boolean)
	if not store then
		return false, false
	end
	data.lastSeen = os.time()
	for attempt = 1, 3 do
		local owned = false
		local success, err = pcall(function()
			store:UpdateAsync(key(userId), function(old: any): any
				local lock = old and old.lock
				owned = lock ~= nil and lock.id == SERVER_ID
				if not owned then
					return nil
				end
				return { data = data, lock = if release then nil else { id = SERVER_ID, time = os.time() } }
			end)
		end)
		if success then
			return owned, not owned
		end
		warn("[Save] Save failed: " .. tostring(err))
		task.wait(attempt)
	end
	return false, false
end

return PlayerData
