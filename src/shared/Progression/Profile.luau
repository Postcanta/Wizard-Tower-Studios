--!strict
-- A player's saved progress (G20). Owner: G. Pure data and rules, no Roblox calls: the server keeps the real
-- profile (ProfileStore), and menus can use the same rules to show what is allowed. Numbers: ProgressionConfig.
--
-- Saves are versioned. `migrate` turns whatever is in the DataStore into a current profile, filling gaps and
-- dropping bad values, and refuses saves from a newer version so an old server never overwrites them.

local ItemConfig = require("@game/ReplicatedStorage/Shared/Progression/ItemConfig")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local Equipment = require("@game/ReplicatedStorage/Shared/Progression/Equipment")
local QuestConfig = require("@game/ReplicatedStorage/Shared/Progression/QuestConfig")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

type School = ProgressionConfig.School

export type Deck = { [string]: number } -- spell id -> copies
export type QuestState = { step: number, progress: number } -- step index (1-based) and count toward it

export type ProfileData = {
	version: number,
	school: School?, -- nil until the player picks one
	level: number,
	xp: number, -- toward the next level; 0 at the max level
	currency: number,
	deck: Deck,
	stats: { battlesWon: number, battlesLost: number },
	claimed: { [string]: boolean }, -- one-time rewards already given (quests, first clears), by reward id
	inventory: { [string]: number }, -- item id -> count (version 2)
	equipped: { [string]: string }, -- slot -> item id (version 2)
	quests: { [string]: QuestState }, -- active quests (version 2); finished ones are claimed "quest:<id>"
	createdAt: number,
}

local Profile = {}

Profile.Version = 2 -- 2: inventory, equipment and quests

local Config = ProgressionConfig

local function isSchool(value: unknown): boolean
	return type(value) == "string" and table.find(Config.Schools, value :: any) ~= nil
end

local function wholeNumber(value: unknown, low: number, high: number, default: number): number
	if type(value) ~= "number" or value ~= value then
		return default
	end
	return math.clamp(math.floor(value), low, high)
end

function Profile.new(now: number): ProfileData
	return {
		version = Profile.Version,
		school = nil,
		level = 1,
		xp = 0,
		currency = Config.Currency.Start,
		deck = {},
		stats = { battlesWon = 0, battlesLost = 0 },
		claimed = {},
		inventory = {},
		equipped = {},
		quests = {},
		createdAt = now,
	}
end

-- XP needed for the next level, or nil at the max level.
function Profile.xpToNext(level: number): number?
	return Config.XpToNext[level]
end

-- Turns stored data into a current profile. nil (new player) gives a fresh profile.
-- Returns nil and a reason only when the save must not be touched (written by a newer version, or not a table).
function Profile.migrate(raw: unknown, now: number): (ProfileData?, string?)
	if raw == nil then
		return Profile.new(now), nil
	end
	if type(raw) ~= "table" then
		return nil, "save is not a table"
	end
	local old = raw :: any
	local version = if type(old.version) == "number" then old.version else 0
	if version > Profile.Version then
		return nil, `save is from a newer version ({version})`
	end
	-- Every older version is a subset of the current shape (0: no version field, 1: no inventory, equipment or
	-- quests), so one pass of cleaning upgrades them all: missing fields start empty.
	local data = Profile.new(if type(old.createdAt) == "number" then old.createdAt else now)
	data.school = if isSchool(old.school) then old.school else nil
	data.level = wholeNumber(old.level, 1, Config.MaxLevel, 1)
	local need = Profile.xpToNext(data.level)
	data.xp = if need then wholeNumber(old.xp, 0, need - 1, 0) else 0
	data.currency = wholeNumber(old.currency, 0, Config.Currency.Max, Config.Currency.Start)
	if type(old.stats) == "table" then
		data.stats.battlesWon = wholeNumber(old.stats.battlesWon, 0, math.huge, 0)
		data.stats.battlesLost = wholeNumber(old.stats.battlesLost, 0, math.huge, 0)
	end
	if type(old.claimed) == "table" then
		for id, value in old.claimed do
			if type(id) == "string" and value == true then
				data.claimed[id] = true
			end
		end
	end
	if type(old.deck) == "table" then
		for id, copies in old.deck do
			if type(id) == "string" and SpellConfig.get(id) then
				local n = wholeNumber(copies, 0, math.max(Config.Deck.MaxCopies, Equipment.deck().maxCopies), 0) -- P17
				if n > 0 then
					data.deck[id] = n
				end
			end
		end
	end
	if type(old.inventory) == "table" then
		for id, count in old.inventory do
			local item = type(id) == "string" and ItemConfig.get(id)
			if item then
				local n = wholeNumber(count, 0, item.maxStack, 0)
				if n > 0 then
					data.inventory[id] = n
				end
			end
		end
	end
	if type(old.equipped) == "table" then
		for slot, id in old.equipped do
			local item = type(id) == "string" and ItemConfig.get(id)
			if item and item.slot == slot and data.inventory[id] then
				data.equipped[slot] = id
			end
		end
	end
	if type(old.quests) == "table" then
		for id, state in old.quests do
			local quest = type(id) == "string" and QuestConfig.get(id)
			if quest and type(state) == "table" and not data.claimed[`quest:{id}`] then
				local step = wholeNumber(state.step, 1, #quest.steps + 1, 1)
				data.quests[id] = { step = step, progress = wholeNumber(state.progress, 0, math.huge, 0) }
			end
		end
	end
	-- A deck that no longer follows the rules (rules changed since it was saved) goes back to the starter deck.
	if data.school and not Profile.validateDeck(data, data.deck) then
		data.deck = table.clone(Config.StarterDecks[data.school :: School])
	end
	return data, nil
end

-- The level at which this player can put a spell in their deck, or nil if the spell is not in the slice.
function Profile.unlockLevel(data: ProfileData, spellId: string): number?
	local unlock = Config.Unlocks[spellId]
	local spell = SpellConfig.get(spellId)
	if not (unlock and spell) then
		return nil
	end
	return if spell.school == data.school then unlock.own else unlock.other
end

function Profile.isUnlocked(data: ProfileData, spellId: string): boolean
	local level = Profile.unlockLevel(data, spellId)
	return data.school ~= nil and level ~= nil and data.level >= level
end

-- Unlocked spell ids, in SpellConfig order.
function Profile.unlockedSpells(data: ProfileData): { string }
	local list = {}
	for _, spell in SpellConfig.All do
		if Profile.isUnlocked(data, spell.id) then
			table.insert(list, spell.id)
		end
	end
	return list
end

export type DeckLimits = { min: number, max: number, copies: number, finite: boolean }

-- P17: whether this player's deck is finite in fights: finite decks on (BattleRules.FiniteDeck) and at or above
-- ProgressionConfig.FiniteDeck.FromLevel.
function Profile.finiteDeck(data: ProfileData): boolean
	return BattleRules.FiniteDeck.Enabled and data.level >= Config.FiniteDeck.FromLevel
end

-- P17: the deck rules for this player: today's (ProgressionConfig.Deck), or with a finite deck their equipped deck's
-- (Equipment) at their level. The smallest deck stays MinSize: nothing makes a player fill a deck.
function Profile.deckLimits(data: ProfileData, finite: boolean?): DeckLimits -- `finite`: tests override the flag
	if
		not (if finite ~= nil then finite and data.level >= Config.FiniteDeck.FromLevel else Profile.finiteDeck(data))
	then
		return { min = Config.Deck.MinSize, max = Config.Deck.MaxSize, copies = Config.Deck.MaxCopies, finite = false }
	end
	local max, copies = Equipment.deckLimits(data.level, data.school, data.equipped and data.equipped.Deck)
	return { min = Config.Deck.MinSize, max = max, copies = copies, finite = true }
end

-- P17: on reaching FiniteDeck.FromLevel with finite decks on, and again each time the deck's capacity grows (once per
-- capacity): fills a smaller deck up to that capacity with unlocked spells, one copy at a time in turns within the
-- copy limit: spells not yet in the deck first (own school first), then more copies of the ones in it. Returns how
-- many cards it added.
function Profile.topUpDeck(data: ProfileData, finite: boolean?): number
	local limits = Profile.deckLimits(data, finite)
	local key = `{Config.FiniteDeck.TopUpKey}:{limits.max}` -- P17b: once per capacity
	if not limits.finite or data.school == nil or data.claimed[key] then
		return 0
	end
	data.claimed[key] = true
	local total = 0
	for _, copies in data.deck do
		total += copies
	end
	local order: { string } = {}
	for _, pass in { 1, 2, 3, 4 } do
		for _, id in Profile.unlockedSpells(data) do
			local inDeck = (data.deck[id] or 0) > 0
			local own = (SpellConfig.get(id) :: any).school == data.school
			if -- P17b: spells not yet in the deck first, so new spells get in
				(pass == 1 and not inDeck and own)
				or (pass == 2 and not inDeck and not own)
				or (pass == 3 and inDeck and own)
				or (pass == 4 and inDeck and not own)
			then
				table.insert(order, id)
			end
		end
	end
	local added, progress = 0, true
	while total < limits.max and progress do
		progress = false
		for _, id in order do
			if total < limits.max and (data.deck[id] or 0) < limits.copies then
				data.deck[id] = (data.deck[id] or 0) + 1
				total += 1
				added += 1
				progress = true
			end
		end
	end
	return added
end

-- Checks a deck against the rules for this player. Returns true, or false and a reason.
function Profile.validateDeck(data: ProfileData, deck: unknown): (boolean, string?)
	local limits = Profile.deckLimits(data) -- P17
	if data.school == nil then
		return false, "pick a school first"
	end
	if type(deck) ~= "table" then
		return false, "deck is not a table"
	end
	local total = 0
	for id, copies in deck :: any do
		if type(id) ~= "string" or not SpellConfig.get(id) then
			return false, `unknown spell {tostring(id)}`
		end
		if type(copies) ~= "number" or copies ~= math.floor(copies) or copies < 0 then
			return false, `bad copy count for {id}`
		end
		if copies > limits.copies then
			return false, `at most {limits.copies} copies of {id}`
		end
		if copies > 0 and not Profile.isUnlocked(data, id) then
			return false, `{id} is not unlocked yet`
		end
		total += copies
	end
	if total < limits.min or total > limits.max then
		return false, `deck must have {limits.min}-{limits.max} cards, has {total}`
	end
	return true, nil
end

-- Replaces the deck if it follows the rules. Stores a clean copy (no zero counts).
function Profile.setDeck(data: ProfileData, deck: unknown): (boolean, string?)
	local ok, reason = Profile.validateDeck(data, deck)
	if not ok then
		return false, reason
	end
	local clean: Deck = {}
	for id, copies in deck :: any do
		if copies > 0 then
			clean[id] = copies
		end
	end
	data.deck = clean
	return true, nil
end

-- Spell ids for a battle deck, one entry per copy, in a stable order (the battle shuffles).
function Profile.deckList(data: ProfileData): { string }
	local list = {}
	for _, spell in SpellConfig.All do
		for _ = 1, data.deck[spell.id] or 0 do
			table.insert(list, spell.id)
		end
	end
	return list
end

-- Picks the player's school, once, and gives them that school's starter deck.
function Profile.chooseSchool(data: ProfileData, school: unknown): (boolean, string?)
	if data.school ~= nil then
		return false, "school already chosen"
	end
	if not isSchool(school) then
		return false, "unknown school"
	end
	data.school = school :: School
	data.deck = table.clone(Config.StarterDecks[school :: School])
	return true, nil
end

-- Adds XP and levels up as far as it goes. Returns the number of levels gained. XP past the max level is dropped.
function Profile.addXp(data: ProfileData, amount: number): number
	if amount <= 0 or amount ~= amount then
		return 0
	end
	local gained = 0
	data.xp += math.floor(amount)
	local need = Profile.xpToNext(data.level)
	while need and data.xp >= need do
		data.xp -= need
		data.level += 1
		gained += 1
		need = Profile.xpToNext(data.level)
	end
	if not need then
		data.xp = 0
	end
	return gained
end

function Profile.addCurrency(data: ProfileData, amount: number): number
	if amount > 0 and amount == amount then
		data.currency = math.min(Config.Currency.Max, data.currency + math.floor(amount))
	end
	return data.currency
end

-- Spends currency if there is enough. Returns whether it was spent.
function Profile.spendCurrency(data: ProfileData, amount: number): boolean
	if amount <= 0 or amount ~= amount or amount ~= math.floor(amount) or data.currency < amount then
		return false
	end
	data.currency -= amount
	return true
end

-- Marks a one-time reward as given. Returns false if it was given before, so the caller must not pay it again.
function Profile.claim(data: ProfileData, rewardId: string): boolean
	if data.claimed[rewardId] then
		return false
	end
	data.claimed[rewardId] = true
	return true
end

return table.freeze(Profile)
