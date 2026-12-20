-- Loads and saves player data with DataStores. If loading fails (e.g. Studio without
-- API access), the player plays with fresh data and nothing is saved, so real saves
-- are never overwritten by a blank profile.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local DataService = {}

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.SaveKey)
	end)
	if ok then
		store = result
	else
		warn("[DataService] DataStores unavailable:", result)
	end
end

type Profile = { data: any, canSave: boolean }
local profiles: { [Player]: Profile } = {}

local function deepCopy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local copy = {}
	for k, v in pairs(t) do
		copy[k] = deepCopy(v)
	end
	return copy
end

local function template(): any
	return {
		cash = Config.StartingCash,
		reputation = 0,
		rebirths = 0,
		staff = {},
		channels = { [Config.Channels[1].id] = true },
		officeTier = 1,
		lastDaily = 0,
		totalEarned = 0,
	}
end

-- Fill in any fields added in later updates without wiping existing progress.
local function reconcile(data: any, defaults: any)
	for k, v in pairs(defaults) do
		if data[k] == nil then
			data[k] = deepCopy(v)
		elseif type(v) == "table" and type(data[k]) == "table" then
			reconcile(data[k], v)
		end
	end
end

local function key(player: Player): string
	return "player_" .. player.UserId
end

function DataService.load(player: Player): any
	local data = nil
	local loaded = false
	if store then
		for attempt = 1, 3 do
			local ok, result = pcall(function()
				return store:GetAsync(key(player))
			end)
			if ok then
				data = result
				loaded = true
				break
			end
			warn(("[DataService] Load attempt %d failed for %s: %s"):format(attempt, player.Name, tostring(result)))
			task.wait(attempt)
		end
	end
	if type(data) ~= "table" then
		data = template()
	else
		reconcile(data, template())
	end
	if not loaded then
		warn("[DataService] Progress for " .. player.Name .. " will NOT be saved this session.")
	end
	profiles[player] = { data = data, canSave = loaded }
	return data
end

function DataService.get(player: Player): any
	local profile = profiles[player]
	return profile and profile.data
end

function DataService.save(player: Player): boolean
	local profile = profiles[player]
	if not profile or not profile.canSave or not store then
		return false
	end
	local ok, err = pcall(function()
		store:UpdateAsync(key(player), function()
			return profile.data
		end)
	end)
	if not ok then
		warn("[DataService] Save failed for " .. player.Name .. ": " .. tostring(err))
	end
	return ok
end

function DataService.release(player: Player)
	DataService.save(player)
	profiles[player] = nil
end

function DataService.players(): { Player }
	local list = {}
	for player in pairs(profiles) do
		table.insert(list, player)
	end
	return list
end

return DataService
