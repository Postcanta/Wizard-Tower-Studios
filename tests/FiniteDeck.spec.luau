--!strict
-- P15: finite decks behind a flag (BattleRules.FiniteDeck): no reshuffle for players, free discards while planning,
-- exhausted players pass on their own, a party that is all out of cards loses after ExhaustedGraceRounds, and a
-- server-only SafetyRounds backstop replaces the round limit. Off by default: nothing changes.
local Battle = require("@game/ServerScriptService/Server/Combat/Battle")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local CombatValidation = require("@game/ReplicatedStorage/Shared/CombatValidation")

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

local function start(playerCount: number, finite: boolean?, joinable: boolean?, initiative: boolean?): Harness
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
		joinable = joinable,
		initiative = initiative,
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

local function cards(p: Participant): number
	return #p.deck + #p.hand + #p.discard
end

return function(T)
	T.test("P15: off by default: decks reshuffle, no discards, the round limit stands", function()
		T.equal(BattleRules.FiniteDeck.Enabled, false, "the flag is off")
		local h = start(1)
		local p1 = get(h, "P1")
		T.equal(Battle.finiteDeckOn(h.battle), false)
		T.equal(h.battle.maxRounds, BattleRules.MaxRounds)
		T.equal(Battle.snapshot(h.battle).finiteDeck, nil)
		T.equal(h.hands.P1.pile, nil, "no deck list")
		T.equal(submit(h, "P1", { kind = "Discard", cardId = p1.hand[1].cardId }), "NoDiscard")
		-- An empty deck takes the discard pile back.
		for _, card in p1.deck do
			table.insert(p1.discard, card)
		end
		table.clear(p1.deck)
		table.insert(p1.discard, table.remove(p1.hand) :: any)
		passRound(h)
		T.equal(#p1.hand, BattleRules.Player.HandSize, "reshuffled and drew back up")
	end)

	T.test("P15: the Discard request's shape", function()
		local ok =
			CombatValidation.validateClientRequest({ kind = "Discard", battleId = "b1", round = 2, cardId = "c1" })
		T.truthy(ok and ok.kind == "Discard" and (ok :: any).cardId == "c1")
		local _, why = CombatValidation.validateClientRequest({ kind = "Discard", battleId = "b1", round = 2 })
		T.equal(why, "BadCardId")
		_, why = CombatValidation.validateClientRequest({
			kind = "Discard",
			battleId = "b1",
			round = 2,
			cardId = "c",
			x = 1,
		})
		T.equal(why, "UnexpectedField")
	end)

	T.test("P15: on: cards are spent for the fight; no reshuffle; the deck list counts them", function()
		local h = start(1, true)
		local p1 = get(h, "P1")
		local total = cards(p1)
		T.equal(total, 12, "the prototype deck")
		T.equal(h.battle.maxRounds, BattleRules.FiniteDeck.SafetyRounds, "the round limit is only a backstop")
		T.equal(Battle.snapshot(h.battle).finiteDeck, true)
		local pile = h.hands.P1.pile
		local inDeck, inHand = 0, 0
		for _, entry in pile do
			inDeck += entry.deck
			inHand += entry.hand
			T.equal(entry.used, 0)
		end
		T.equal(inDeck, 7)
		T.equal(inHand, 5)
		-- Throw away the whole draw pile; the hand never refills from the discards.
		for _, card in p1.deck do
			table.insert(p1.discard, card)
		end
		table.clear(p1.deck)
		table.insert(p1.discard, table.remove(p1.hand) :: any)
		passRound(h)
		T.equal(#p1.hand, 4, "nothing to draw")
		T.equal(Battle.snapshot(h.battle).participants[1].deckCount, 0)
		T.equal(cards(p1), total, "nothing lost or made")
	end)

	T.test("P15: discarding is free, any number, not the card chosen to cast, and only while planning", function()
		local h = start(2, true) -- (two, so the round waits for P2)
		local p1 = get(h, "P1")
		local first, second = p1.hand[1].cardId, p1.hand[2].cardId
		T.equal(submit(h, "P1", { kind = "Discard", cardId = first }), nil)
		T.equal(#p1.hand, 4)
		T.equal(#p1.discard, 1)
		T.equal(#p1.actions, 0, "not the action")
		T.equal(submit(h, "P1", { kind = "Discard", cardId = first }), "NotInHand")
		T.equal(submit(h, "P1", { kind = "Discard", cardId = second }), nil, "another one")
		local used = 0
		for _, entry in h.hands.P1.pile do
			used += entry.used
		end
		T.equal(used, 2, "the list shows them used")
		-- Chose a card to cast: that one stays, the others can still go.
		local castCard = p1.hand[1]
		p1.energy = 10
		local target = if string.find(castCard.spellId, "barrier") then "P1" else "E1"
		T.equal(submit(h, "P1", { kind = "Cast", cardId = castCard.cardId, targetId = target }), nil)
		T.equal(submit(h, "P1", { kind = "Discard", cardId = castCard.cardId }), "NoDiscard")
		T.equal(submit(h, "P1", { kind = "Discard", cardId = p1.hand[2].cardId }), nil)
		T.equal(submit(h, "P1", { kind = "Discard", cardId = p1.hand[2].cardId, round = 9 }), "WrongRound")
	end)

	T.test("P15: an exhausted player passes on their own and can still be healed; the party fights on", function()
		local h = start(2, true)
		local p1, p2 = get(h, "P1"), get(h, "P2")
		table.clear(p1.deck)
		table.clear(p1.hand)
		passRound(h)
		T.truthy(Battle.exhausted(h.battle, p1))
		T.equal(#p1.actions, 1, "passed on their own")
		T.equal(p1.actions[1].kind, "Pass")
		local row = Battle.snapshot(h.battle).participants[1]
		T.equal(row.exhausted, true)
		T.equal(row.hasActed, true)
		T.equal(h.battle.exhaustedSince, nil, "P2 still has cards")
		-- P2 heals P1.
		p1.health = 300
		quietEnemy(h)
		p2.hand[1] = { cardId = "heal", spellId = "verdant_bloom" }
		p2.energy = 10
		T.equal(submit(h, "P2", { kind = "Cast", cardId = "heal", targetId = "P1" }), nil)
		T.truthy(p1.health > 300, "healed")
		T.equal(h.battle.phase, "Planning", "the fight goes on")
		T.equal(h.battle.outcome, nil)
	end)

	T.test("P15: a party all out of cards loses at the end of that round, without waiting for planning", function()
		local h = start(1, true)
		local p1 = get(h, "P1")
		table.clear(p1.deck)
		-- Discarding the last card makes them out: they pass, and the round plays at once.
		while #p1.hand > 1 do
			assert(submit(h, "P1", { kind = "Discard", cardId = p1.hand[1].cardId }) == nil, "refused")
		end
		T.equal(submit(h, "P1", { kind = "Discard", cardId = p1.hand[1].cardId }), nil)
		T.equal(h.battle.phase, "Planning", "this round resolved; the next started")
		T.equal(h.battle.round, 2)
		T.equal(h.battle.exhaustedSince, 2, "out from the start of round 2")
		T.equal(h.battle.deadline, h.battle.shownUntil, "no planning time while nobody can act")
		h.now = h.battle.deadline :: number
		Battle.tick(h.battle)
		T.equal(h.battle.outcome, "Defeat")
		T.equal(ended(h).reason, "OutOfSpells")
		T.equal(h.battle.round, 2, "lost at the end of the first round out (ExhaustedGraceRounds 1)")
	end)

	T.test("P15: only connected players count; a disconnected player's cards don't keep the fight going", function()
		local h = start(2, true)
		local p1 = get(h, "P1")
		Battle.setConnected(h.battle, "P2", false)
		table.clear(p1.deck)
		table.clear(p1.hand)
		passRound(h) -- round 1; round 2 starts with everyone connected out, and plays at once
		T.equal(h.battle.exhaustedSince, 2)
		T.equal(h.battle.round, 2)
		T.equal(h.battle.outcome, "Defeat")
		T.equal(ended(h).reason, "OutOfSpells")
	end)

	T.test("P15: the safety backstop ends an endless fight; a rematch restores the deck", function()
		local h = start(1, true)
		local p1 = get(h, "P1")
		h.battle.round = BattleRules.FiniteDeck.SafetyRounds - 1
		passRound(h)
		T.equal(h.battle.round, BattleRules.FiniteDeck.SafetyRounds)
		passRound(h)
		T.equal(h.battle.outcome, "Defeat")
		T.equal(ended(h).reason, "TimeLimit")
		-- Rematch: the configured deck again, nothing used.
		assert(submit(h, "P1", { kind = "Rematch", round = nil }) == nil, "refused")
		T.equal(h.battle.phase, "Planning")
		T.equal(h.battle.round, 1)
		T.equal(#p1.discard, 0)
		T.equal(cards(p1), 12)
		T.equal(h.battle.exhaustedSince, nil)
	end)

	T.test("P15: a reconnect keeps the deck as it was; initiative battles run out the same way", function()
		local h = start(2, true)
		local p1 = get(h, "P1")
		assert(submit(h, "P1", { kind = "Discard", cardId = p1.hand[1].cardId }) == nil, "refused")
		local deck, hand, used = #p1.deck, #p1.hand, #p1.discard
		Battle.setConnected(h.battle, "P1", false)
		Battle.setConnected(h.battle, "P1", true)
		T.equal(#p1.deck, deck)
		T.equal(#p1.hand, hand)
		T.equal(#p1.discard, used)
		-- Initiative on: an out-of-cards party still passes on its own and loses after the grace round.
		local i = start(1, true, nil, true)
		local q = get(i, "P1")
		table.clear(q.deck)
		table.clear(q.hand)
		passRound(i)
		T.equal(i.battle.outcome, "Defeat")
		T.equal(ended(i).reason, "OutOfSpells")
	end)

	T.test("P15: a joiner gets their own full deck; the others keep theirs", function()
		local h = start(1, true, true)
		local p1 = get(h, "P1")
		assert(submit(h, "P1", { kind = "Discard", cardId = p1.hand[1].cardId }) == nil, "refused")
		passRound(h)
		local before = #p1.deck
		local slot = Battle.queueJoin(h.battle, { id = "J", userId = 2, displayName = "Joiner" })
		T.truthy(slot, "queued")
		passRound(h)
		local joiner
		for _, p in h.battle.order do
			if p.kind == "Player" and p ~= p1 then
				joiner = p
			end
		end
		T.truthy(joiner, "joined")
		T.equal(cards(joiner), 12, "a whole deck")
		T.equal(#joiner.discard, 0)
		T.equal(#p1.discard, 1, "the first player's used card stays used")
		T.equal(#p1.deck, before, "and nothing was drawn or reset for them past their own draws")
	end)
end
