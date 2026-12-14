--!strict
-- Deck handling (G10). Owner: G. Shuffle, draw and discard on a battle participant's piles.
-- All randomness goes through the battle's injected RNG so battles can be replayed in tests.

local Battle = require("../Combat/Battle")
local SpellExperiments = require("@game/ReplicatedStorage/Shared/Spells/SpellExperiments") -- P16: sims only

type Battle = Battle.Battle
type Card = Battle.Card
type Participant = Battle.Participant

local Deck = {}

-- Fisher-Yates, in place.
function Deck.shuffle(battle: Battle, cards: { Card })
	for i = #cards, 2, -1 do
		local j = Battle.randomInt(battle, 1, i)
		cards[i], cards[j] = cards[j], cards[i]
	end
end

-- spellId -> copies. Builds fresh cards with random ids, then shuffles.
function Deck.build(battle: Battle, copiesBySpell: { [string]: number }): { Card }
	local spellIds = {}
	for spellId in copiesBySpell do
		table.insert(spellIds, spellId)
	end
	table.sort(spellIds) -- table order is not stable; the seeded shuffle must start from a fixed order
	local cards = {}
	for _, spellId in spellIds do
		for _ = 1, copiesBySpell[spellId] do
			table.insert(cards, { cardId = Battle.newCardId(battle), spellId = spellId })
		end
	end
	Deck.shuffle(battle, cards)
	return cards
end

-- Draw up to handSize. An empty deck takes the shuffled discard pile, except a player's with finite decks (P15).
function Deck.drawTo(battle: Battle, participant: Participant, handSize: number)
	local finite = participant.kind == "Player" and Battle.finiteDeckOn(battle)
	while #participant.hand < handSize do
		if #participant.deck == 0 then
			if #participant.discard == 0 or finite then
				break -- P16: (was return) so the sim-only wand below still comes
			end
			participant.deck, participant.discard = participant.discard, {}
			Deck.shuffle(battle, participant.deck)
		end
		table.insert(participant.hand, table.remove(participant.deck) :: Card)
	end
	-- P16C prototype (sims only): the wand. Out of cards (Wand), or always (WandAlways), the player holds a free
	-- wand card; it comes back every round, so no card from the deck is used.
	local always = SpellExperiments.isActive("WandAlways")
	if finite and (always or SpellExperiments.isActive("Wand")) and (always or #participant.hand == 0) then
		local has = false
		for _, card in participant.hand do
			has = has or card.spellId == "wand_attack"
		end
		if not has and #participant.hand < handSize + 1 then
			table.insert(participant.hand, { cardId = Battle.newCardId(battle), spellId = "wand_attack" })
		end
	end
end

-- Index of a card in the hand, or nil.
function Deck.findInHand(participant: Participant, cardId: string): number?
	for index, card in participant.hand do
		if card.cardId == cardId then
			return index
		end
	end
	return nil
end

-- Move a card from hand to discard. Returns the card, or nil if it is not in the hand.
function Deck.discardFromHand(participant: Participant, cardId: string): Card?
	local index = Deck.findInHand(participant, cardId)
	if not index then
		return nil
	end
	local card = table.remove(participant.hand, index) :: Card
	table.insert(participant.discard, card)
	return card
end

return table.freeze(Deck)
