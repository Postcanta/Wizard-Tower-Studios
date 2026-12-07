--!strict
-- Roblox wiring for player saves (G20). Owner: G. Loads a profile when a player joins, saves every AutosaveSeconds,
-- and saves and releases it when they leave or the server shuts down. Other server code reads and changes the
-- profile through `PlayerData.get`; the rules for changing it are in Profile.luau.
--
-- Studio without "Enable Studio Access to API Services": saves are kept in memory for the playtest only, with a
-- warning. A live server never falls back: if a save can't be loaded, the player is asked to rejoin rather than
-- playing on a blank profile that would overwrite their progress.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ProfileStore = require("@game/ServerScriptService/Server/Data/ProfileStore")

local PlayerData = {}

PlayerData.StoreName = "ArcaneProfiles"
PlayerData.AutosaveSeconds = 60

local KICK_MESSAGES = {
	Locked = "Your progress is still saving from your last server. Please rejoin in a minute.",
	NewerVersion = "This server is older than your save. Please rejoin to get a newer server.",
	Corrupt = "Your save could not be read. Please rejoin, and tell us if this keeps happening.",
	StoreError = "Roblox saves are not responding right now. Please rejoin in a minute.",
}

local profiles: ProfileStore.ProfileStore? = nil
local loadedCallbacks: { (Player, ProfileStore.Session) -> () } = {}

local function chooseStore(): ProfileStore.Store
	local ok, store = pcall(function()
		local dataStore = DataStoreService:GetDataStore(PlayerData.StoreName)
		dataStore:GetAsync("probe") -- fails straight away in Studio without API access
		return dataStore
	end)
	if ok then
		return ProfileStore.dataStore(store)
	end
	if RunService:IsStudio() then
		warn(
			"[ArcaneAcademy] saves are off for this playtest (turn on Game Settings > Security > Enable Studio Access"
				.. " to API Services to test real saves): "
				.. tostring(store)
		)
		return ProfileStore.memoryStore()
	end
	-- Live server: keep the real store; loads retry and then ask players to rejoin.
	warn(`[ArcaneAcademy] DataStore check failed: {store}`)
	return ProfileStore.dataStore(DataStoreService:GetDataStore(PlayerData.StoreName))
end

local function onPlayerAdded(player: Player)
	local ps = profiles :: ProfileStore.ProfileStore
	local session, failure, detail = ProfileStore.load(ps, player.UserId)
	if not session then
		warn(`[ArcaneAcademy] could not load save for {player.UserId}: {failure} {detail or ""}`)
		if player.Parent then
			player:Kick(KICK_MESSAGES[failure or "StoreError"])
		end
		return
	end
	if not player.Parent then
		ProfileStore.release(ps, player.UserId) -- left while loading
		return
	end
	for _, callback in loadedCallbacks do
		task.spawn(callback, player, session)
	end
end

function PlayerData.start()
	if profiles then
		return
	end
	local ps = ProfileStore.new({
		store = chooseStore(),
		jobId = if game.JobId ~= "" then game.JobId else `studio-{os.time()}-{math.random(1, 1e6)}`,
		clock = os.time,
		wait = task.wait,
		-- Studio: a lock from an earlier playtest (jobId "studio-...") belongs to a server that is gone.
		canTakeOver = if RunService:IsStudio()
			then function(lock)
				return type(lock.jobId) == "string" and string.sub(lock.jobId, 1, 7) == "studio-"
			end
			else nil,
	})
	profiles = ps
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		ProfileStore.release(ps, player.UserId)
	end)
	task.spawn(function()
		while true do
			task.wait(PlayerData.AutosaveSeconds)
			ProfileStore.saveAll(ps)
		end
	end)
	game:BindToClose(function()
		ProfileStore.releaseAll(ps)
	end)
end

-- The player's loaded profile session, or nil if it isn't loaded (yet).
function PlayerData.get(player: Player): ProfileStore.Session?
	return if profiles then ProfileStore.get(profiles, player.UserId) else nil
end

-- Calls back each time a player's profile finishes loading.
function PlayerData.onLoaded(callback: (Player, ProfileStore.Session) -> ())
	table.insert(loadedCallbacks, callback)
end

return PlayerData
