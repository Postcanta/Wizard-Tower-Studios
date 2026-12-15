--!strict
-- P17: the wand (BattleRules.Wand), behind a flag: a free, weak attack every player always has. No card used, no
-- energy, no team-up, no charm, weakness or mark; with finite decks a player out of cards fights on with it instead of
-- the party losing, and the safety backstop stays. Off by default: casting its card is refused.
local Battle = require("@game/ServerScriptService/Server/Combat/Battle")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local Equipment = require("@game/ReplicatedStorage/Shared/Progression/Equipment")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ReactionRules = require("@game/ReplicatedStorage/Shared/Spells/ReactionRules")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")

type Battle = Battle.Battle
type Participant = Battle.Participant

local function lowRng(): (number, number) -> number
	local counter = 0
	return function(min: number, max: number): number
		if max == 0xFFFFFF then
			counter += 1
			return counter
		end
		return min
	end
end

type Harness = { battle: Battle, batches: { any }, hands: { [string]: any }, now: number }

local function start(playerCount: number, finite: boolean?, wand: boolean?): Harness
	local h: Harness = { batches = {}, hands = {}, now = 0 } :: any
	local players = {}
	for i = 1, playerCount do
		table.insert(players, { id = `P{i}`, userId = i, displayName = `Player {i}` })
	end
	h.battle = Battle.new({
		battleId = "b1",
		players = players,
		enemies = { { id = "E1", displayName = "Hollow Sentinel" } },
		rules = CombatRules.new(),
		callbacks = {
			snapshot = function() end,
			hand = function(id, hand)
				h.hands[id] = hand
			end,
			presentation = function(batch)
				table.insert(h.batches, batch)
			end,
		} :: any,
		clock = function()
			return h.now
		end,
		rng = lowRng(),
		finiteDeck = finite,
		wand = wand,
	} :: any)
	Battle.start(h.battle)
	return h
end

local function get(h: Harness, id: string): Participant
	return Battle.participant(h.battle, id) :: Participant
end

-- The enemy does nothing this round (so tests decide who gets hurt).
local function quietEnemy(h: Harness)
	get(h, "E1").actions = {}
end

local function submit(h: Harness, id: string, request: any): string?
	h.now += 0.5
	request.battleId = request.battleId or "b1"
	request.round = request.round or h.battle.round
	return Battle.submit(h.battle, id, request)
end

-- Everyone still to act passes; the round resolves and the next one starts (unless the battle ended).
local function passRound(h: Harness)
	if h.battle.phase ~= "Planning" then
		return
	end
	quietEnemy(h)
	for _, p in h.battle.order do
		if p.kind == "Player" and p.health > 0 and p.connected and #p.actions == 0 then
			assert(submit(h, p.id, { kind = "Pass" }) == nil, "refused")
		end
	end
	if h.battle.phase == "Planning" and h.battle.deadline then
		local everyoneIn = true
		for _, p in h.battle.order do
			if p.kind == "Player" and p.health > 0 and p.connected and #p.actions == 0 then
				everyoneIn = false
			end
		end
		if everyoneIn then
			h.now = math.max(h.now, h.battle.deadline :: number)
			Battle.tick(h.battle)
		end
	end
end

local function ended(h: Harness): any
	for i = #h.batches, 1, -1 do
		for _, e in h.batches[i].events do
			if e.kind == "BattleEnded" then
				return e
			end
		end
	end
	return nil
end

local WAND = BattleRules.Wand.CardId

return function(T)
	T.test("P17: the wand is off by default and its spell is in no deck", function()
		T.equal(BattleRules.Wand.Enabled, false)
		local h = start(1)
		T.equal(submit(h, "P1", { kind = "Cast", cardId = WAND, targetId = "E1" }), "NotInHand")
		for _, spell in SpellConfig.All do
			T.truthy(spell.id ~= Equipment.wand().spellId, "not a player spell")
		end
		local spark = SpellConfig.ById[Equipment.wand().spellId]
		T.truthy(spark ~= nil and spark.cost == 0 and spark.basic == true, "free, basic")
		local setsOff, setsUp = ReactionRules.roles(spark :: any)
		T.equal(#setsOff + #setsUp, 0, "no team-up starts or ends with it")
	end)

	T.test("P17: on: a free hit that keeps the hand and energy, every round", function()
		local h = start(1, nil, true)
		local p1 = get(h, "P1")
		local hand, energy, before = #p1.hand, p1.energy, get(h, "E1").health
		quietEnemy(h)
		T.equal(submit(h, "P1", { kind = "Cast", cardId = WAND, targetId = "E1" }), nil)
		local spark = SpellConfig.ById[Equipment.wand().spellId].effects[1] :: any
		local hit = before - get(h, "E1").health
		T.truthy(hit >= spark.min and hit <= spark.max, `hit {hit}`)
		T.equal(#p1.hand, hand, "no card used")
		T.equal(#p1.discard, 0)
		T.equal(p1.energy, energy + BattleRules.Energy.PerRound, "no energy spent")
		quietEnemy(h)
		T.equal(submit(h, "P1", { kind = "Cast", cardId = WAND, targetId = "E1" }), nil, "again next round")
		T.equal(submit(h, "P1", { kind = "Discard", cardId = WAND }), "NoDiscard", "nothing to discard")
	end)

	T.test("P17: the wand ignores charm, weakness and marks", function()
		local h = start(1, nil, true)
		local p1, e1 = get(h, "P1"), get(h, "E1")
		p1.charm, p1.weakness, e1.mark = 50, 0, 50
		local before = e1.health
		quietEnemy(h)
		submit(h, "P1", { kind = "Cast", cardId = WAND, targetId = "E1" })
		T.equal(p1.charm, 50, "charm kept for a real spell")
		T.equal(e1.mark, 50, "mark kept")
		T.truthy(before - e1.health <= 40, "no bonus")
	end)

	T.test("P17: with finite decks, a player out of cards fights on with the wand; the backstop stays", function()
		local h = start(1, true, true)
		local p1 = get(h, "P1")
		table.clear(p1.deck)
		table.clear(p1.hand)
		quietEnemy(h)
		T.equal(submit(h, "P1", { kind = "Pass" }), nil)
		T.equal(h.battle.phase, "Planning")
		T.equal(h.battle.round, 2)
		T.truthy(Battle.exhausted(h.battle, p1), "out of cards")
		T.equal(#p1.actions, 0, "not passed for them: they can still use the wand")
		T.equal(h.battle.exhaustedSince, nil, "the party isn't out")
		quietEnemy(h)
		T.equal(submit(h, "P1", { kind = "Cast", cardId = WAND, targetId = "E1" }), nil)
		T.equal(h.battle.outcome, nil)
		h.battle.round = BattleRules.FiniteDeck.SafetyRounds
		passRound(h)
		T.equal(h.battle.outcome, "Defeat")
		T.equal(ended(h).reason, "TimeLimit")
	end)

	T.test("P17: deck limits come from the equipped deck; finite only from FromLevel; today's rules below", function()
		local expect = { [1] = 16, [2] = 16, [3] = 20, [4] = 20, [5] = 24, [6] = 24, [7] = 28, [9] = 28, [10] = 30 }
		for level, size in expect do
			local cap, copies = Equipment.deckLimits(level)
			T.equal(cap, size, `level {level}`)
			T.equal(copies, 5)
		end
		T.equal(Equipment.deck("no_such_deck").id, Equipment.DefaultDeck, "unknown deck: the default")
		T.equal(Equipment.wand("adept_wand").id, Equipment.DefaultWand, "a wand without a combat row: the default")
		local data = Profile.new(1)
		data.school = "Verdant"
		data.deck = table.clone(ProgressionConfig.StarterDecks.Verdant)
		data.level = 2
		local below = Profile.deckLimits(data, true)
		T.equal(below.finite, false, "level 2 keeps today's deck")
		T.equal(below.max, ProgressionConfig.Deck.MaxSize)
		T.equal(Profile.topUpDeck(data, true), 0, "no fill-up below FromLevel")
		data.level = ProgressionConfig.FiniteDeck.FromLevel
		local at = Profile.deckLimits(data, true)
		T.equal(at.finite, true)
		T.equal(at.max, 20)
		T.equal(at.copies, 5)
		T.equal(at.min, ProgressionConfig.Deck.MinSize, "nothing makes a player fill the deck")
		T.equal(Profile.deckLimits(data).finite, BattleRules.FiniteDeck.Enabled, "the flag decides (off)")
		-- The one-time fill-up: up to capacity, unlocked spells only, within the copy limit; a valid deck.
		local added = Profile.topUpDeck(data, true)
		local total = 0
		for id, n in data.deck do
			total += n
			T.truthy(Profile.isUnlocked(data, id), `{id} unlocked`)
			T.truthy(n <= 5, `{id} copies`)
		end
		T.equal(total, 20)
		T.equal(added, 13)
		T.equal(Profile.topUpDeck(data, true), 0, "once per capacity")
		-- P17b: the capacity grows at level 5: filled again, with spells not yet in the deck first.
		local before = table.clone(data.deck)
		data.level = 5
		local more = Profile.topUpDeck(data, true)
		T.equal(more, Equipment.deckLimits(5, "Verdant") - 20)
		local fresh = 0
		for id, n in data.deck do
			if not before[id] then
				fresh += n
			end
		end
		T.equal(fresh, more, "the new cards are new spells")
		T.equal(Profile.topUpDeck(data, true), 0, "once per capacity")
	end)

	T.test("P17: a battle of players below FromLevel plays as today; mixed parties: per player", function()
		local function battle(levels: { boolean })
			local players = {}
			for i, finite in levels do
				table.insert(players, { id = `P{i}`, displayName = `P{i}`, loadout = { finiteDeck = finite } })
			end
			return Battle.new({
				battleId = "b",
				players = players,
				enemies = { { id = "E1", displayName = "Hollow Sentinel" } },
				rules = CombatRules.new(),
				callbacks = { snapshot = function() end, hand = function() end, presentation = function() end } :: any,
				clock = function()
					return 0
				end,
				finiteDeck = true,
			} :: any)
		end
		local low = battle({ false, false })
		T.equal(Battle.finiteDeckOn(low), false)
		T.equal(low.maxRounds, BattleRules.MaxRounds, "the usual round limit")
		local mixed = battle({ false, true })
		T.equal(Battle.finiteDeckOn(mixed), true)
		T.equal(Battle.finiteFor(mixed, Battle.participant(mixed, "P1") :: any), false, "level 1-2 reshuffles")
		T.equal(Battle.finiteFor(mixed, Battle.participant(mixed, "P2") :: any), true)
	end)
end
