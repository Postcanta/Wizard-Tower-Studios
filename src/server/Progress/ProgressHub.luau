--!strict
-- Progress hub (T20). Owner: T. Connects saved profiles to the game: pays battle rewards, moves quests on, turns
-- client requests (pick a school, set a deck, equip) into profile changes, and sends each player their own view.
-- No Roblox services in here (they are passed in), so it runs in tests; CombatServer.server.luau wires it up.
--
-- Security:
--   * Who is acting comes from the Player object, never from the payload. Payloads are shape-checked
--     (ProgressTypes) and then rule-checked (Profile, Inventory) against the server's copy.
--   * Rewards are only ever paid from server events (a battle the server ran), never from a client request.
--     Each fight pays each player at most once (fight id guard), on top of BattleHub calling once per fight.
--   * A per-player rate limit drops floods first. Views go only to their owner.

local Battle = require("../Combat/Battle")
local Inventory = require("@game/ReplicatedStorage/Shared/Progression/Inventory")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local QuestConfig = require("@game/ReplicatedStorage/Shared/Progression/QuestConfig")
local Quests = require("@game/ReplicatedStorage/Shared/Progression/Quests")
local Rewards = require("@game/ReplicatedStorage/Shared/Progression/Rewards")

type ProfileData = Profile.ProfileData
export type PlayerRef = { UserId: number, DisplayName: string }

export type Config = {
	net: { fire: (player: PlayerRef, remote: string, payload: any) -> () },
	-- The player's loaded profile, or nil while it loads (or if it failed to load).
	getProfile: (player: PlayerRef) -> ProfileData?,
	roll: () -> number, -- [0, 1), server RNG, for drops
	clock: () -> number,
}

export type Hub = {
	config: Config,
	seq: { [number]: number },
	requestTimes: { [number]: { number } },
	paid: { [string]: boolean }, -- "<fightId>:<userId>"
	paidCount: number,
}

local ProgressHub = {}

ProgressHub.MaxPaidMemory = 2000 -- fight guards kept; older fights can no longer call back

function ProgressHub.new(config: Config): Hub
	return { config = config, seq = {}, requestTimes = {}, paid = {}, paidCount = 0 }
end

-- The owner's view of their profile.
function ProgressHub.view(data: ProfileData): ProgressTypes.ProgressView
	local quests = {}
	for _, quest in QuestConfig.Quests do
		local status = Quests.status(data, quest.id)
		if status ~= "Locked" then
			local state = data.quests[quest.id]
			table.insert(quests, {
				id = quest.id,
				status = status,
				step = state and state.step,
				progress = state and state.progress,
			})
		end
	end
	return {
		school = data.school,
		level = data.level,
		xp = data.xp,
		xpToNext = Profile.xpToNext(data.level),
		currency = data.currency,
		deck = table.clone(data.deck),
		unlocked = Profile.unlockedSpells(data),
		inventory = table.clone(data.inventory),
		equipped = table.clone(data.equipped),
		bonuses = Inventory.bonuses(data),
		quests = quests,
		stats = table.clone(data.stats),
	}
end

-- Sends the player their current view (with a reward or a refusal reason if there is one).
function ProgressHub.sendUpdate(hub: Hub, player: PlayerRef, reward: Rewards.Summary?, reason: string?)
	local data = hub.config.getProfile(player)
	if not data then
		return
	end
	local seq = (hub.seq[player.UserId] or 0) + 1
	hub.seq[player.UserId] = seq
	hub.config.net.fire(
		player,
		ProgressTypes.Remotes.Update,
		{
			protocolVersion = ProgressTypes.ProtocolVersion,
			seq = seq,
			view = ProgressHub.view(data),
			reward = reward,
			reason = reason,
		} :: ProgressTypes.Update
	)
end

-- What the player brings into a battle: their deck once they have a school, and their equipment bonuses.
function ProgressHub.loadout(hub: Hub, player: PlayerRef): Battle.Loadout?
	local data = hub.config.getProfile(player)
	if not data then
		return nil
	end
	local bonuses = Inventory.bonuses(data)
	local deck = if data.school and Profile.validateDeck(data, data.deck) then table.clone(data.deck) else nil
	return { deck = deck, bonusHealth = bonuses.health, bonusPower = bonuses.power }
end

-- A fight the server ran has ended (BattleHub.onFinished). Pays the reward once and moves quests on.
function ProgressHub.battleFinished(hub: Hub, player: PlayerRef, won: boolean, enemyKind: string, fightId: string)
	local key = `{fightId}:{player.UserId}`
	if hub.paid[key] then
		return
	end
	local data = hub.config.getProfile(player)
	if not data then
		return -- profile not loaded: nothing to pay into (and nothing is owed: they could not keep it)
	end
	if hub.paidCount >= ProgressHub.MaxPaidMemory then
		table.clear(hub.paid)
		hub.paidCount = 0
	end
	hub.paid[key] = true
	hub.paidCount += 1
	local summary = Rewards.battleFinished(data, enemyKind, won, hub.config.roll)
	if won then
		Quests.onEvent(data, { kind = "Defeat", enemy = enemyKind })
	end
	ProgressHub.sendUpdate(hub, player, summary, nil)
end

local function limited(hub: Hub, player: PlayerRef): boolean
	local now = hub.config.clock()
	local times = hub.requestTimes[player.UserId]
	if not times then
		times = {}
		hub.requestTimes[player.UserId] = times
	end
	while #times > 0 and now - times[1] >= ProgressTypes.Limits.RequestWindow do
		table.remove(times, 1)
	end
	if #times >= ProgressTypes.Limits.RequestLimit then
		return true
	end
	table.insert(times, now)
	return false
end

-- A Progress_Request from a client. `payload` is never trusted.
function ProgressHub.onRequest(hub: Hub, player: PlayerRef, payload: unknown)
	if limited(hub, player) then
		return
	end
	local request, shapeReason = ProgressTypes.validateRequest(payload)
	if not request then
		ProgressHub.sendUpdate(hub, player, nil, shapeReason)
		return
	end
	local data = hub.config.getProfile(player)
	if not data then
		return
	end
	local ok, reason = true, nil
	local r = request :: any
	if r.kind == "ChooseSchool" then
		ok, reason = Profile.chooseSchool(data, r.school)
	elseif r.kind == "SetDeck" then
		ok, reason = Profile.setDeck(data, r.deck)
	elseif r.kind == "Equip" then
		ok, reason = Inventory.equip(data, r.itemId)
	elseif r.kind == "Unequip" then
		ok = Inventory.unequip(data, r.slot)
		reason = if ok then nil else "nothing equipped there"
	end
	ProgressHub.sendUpdate(hub, player, nil, if ok then nil else reason)
end

-- Player left: forget their per-player counters (the profile itself is saved by PlayerData).
function ProgressHub.forget(hub: Hub, player: PlayerRef)
	hub.seq[player.UserId] = nil
	hub.requestTimes[player.UserId] = nil
end

return table.freeze(ProgressHub)
