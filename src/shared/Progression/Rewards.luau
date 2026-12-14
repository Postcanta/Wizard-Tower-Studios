--!strict
-- Paying out rewards (G20). Owner: G. Server only in practice: the client never grants anything. One place turns a
-- reward (XP, currency, items) into profile changes and a summary the UI can show.
--
-- Duplicates: one-time rewards (quests) go through `grantOnce`, which records a claim id in the profile, so a
-- retried request or a second server can't pay them twice. Battle rewards repeat by design; the server pays them
-- once per player per finished battle (T20 keeps that guard for the battle's lifetime).

local Inventory = require("@game/ReplicatedStorage/Shared/Progression/Inventory")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local QuestConfig = require("@game/ReplicatedStorage/Shared/Progression/QuestConfig")

type ProfileData = Profile.ProfileData
type Reward = QuestConfig.Reward

export type Summary = {
	xp: number,
	currency: number,
	levelsGained: number,
	newLevel: number,
	items: { [string]: number }, -- what was actually added (a full stack or inventory adds less)
	deckTopUp: number?, -- P17: cards added to the deck on reaching finite decks (Profile.topUpDeck)
}

local Rewards = {}

-- Level rewards (G27) for every level in [fromLevel, toLevel], once each (claim id `level_<n>`), added to the summary.
local function payLevelRewards(data: ProfileData, fromLevel: number, toLevel: number, summary: Summary)
	for level = fromLevel, toLevel do
		local extra = ProgressionConfig.LevelRewards[level]
		if extra and Profile.claim(data, `level_{level}`) then
			for itemId, count in extra.items do
				local added = Inventory.add(data, itemId, count)
				if added > 0 then
					summary.items[itemId] = (summary.items[itemId] or 0) + added
				end
			end
		end
	end
end

function Rewards.grant(data: ProfileData, reward: Reward): Summary
	local summary: Summary = { xp = 0, currency = 0, levelsGained = 0, newLevel = data.level, items = {} }
	local xp = math.max(0, math.floor(reward.xp or 0))
	if xp > 0 then
		local levelBefore = data.level
		summary.xp = xp
		summary.levelsGained = Profile.addXp(data, xp)
		payLevelRewards(data, levelBefore + 1, data.level, summary) -- G27
		local added = Profile.topUpDeck(data) -- P17: once, on reaching finite decks
		if added > 0 then
			summary.deckTopUp = added
		end
	end
	local before = data.currency
	Profile.addCurrency(data, math.max(0, math.floor(reward.currency or 0)))
	summary.currency = data.currency - before
	for itemId, count in reward.items or {} do
		local added = Inventory.add(data, itemId, count)
		if added > 0 then
			summary.items[itemId] = (summary.items[itemId] or 0) + added
		end
	end
	summary.newLevel = data.level
	return summary
end

-- Catch-up (G28): pays the level rewards of every level the profile already has but never got (saves from before
-- G27). Run when a save loads. Returns a summary when something was paid, otherwise nil.
function Rewards.catchUpLevelRewards(data: ProfileData): Summary?
	local summary: Summary = { xp = 0, currency = 0, levelsGained = 0, newLevel = data.level, items = {} }
	payLevelRewards(data, 2, data.level, summary)
	return if next(summary.items) then summary else nil
end

-- Grants a reward only the first time this claim id is used for this profile. nil if it was already claimed.
function Rewards.grantOnce(data: ProfileData, claimId: string, reward: Reward): Summary?
	if not Profile.claim(data, claimId) then
		return nil
	end
	return Rewards.grant(data, reward)
end

-- What one player gets for a battle. `roll` returns a number in [0, 1) (the server's RNG).
function Rewards.forBattle(enemyId: string, won: boolean, roll: () -> number): Reward
	local table_ = ProgressionConfig.BattleRewards[enemyId]
	if not (won and table_) then
		return {}
	end
	local items: { [string]: number } = {}
	for _, drop in table_.drops do
		if roll() < drop.chance then
			items[drop.item] = (items[drop.item] or 0) + drop.count
		end
	end
	return { xp = table_.xp, currency = table_.currency, items = items }
end

-- Records a finished battle for one player and pays its reward.
function Rewards.battleFinished(data: ProfileData, enemyId: string, won: boolean, roll: () -> number): Summary
	if won then
		data.stats.battlesWon += 1
	else
		data.stats.battlesLost += 1
	end
	return Rewards.grant(data, Rewards.forBattle(enemyId, won, roll))
end

return table.freeze(Rewards)
