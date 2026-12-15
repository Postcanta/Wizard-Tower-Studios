--!strict
-- P17: equipment that shapes a fight: the wand a player attacks with and the deck that holds their cards. Owner: G.
-- Data only, no Roblox calls. Today every player has the default wand and the default deck; later, equippable wands
-- and decks are more rows here (and an inventory slot naming one), and combat needs no change: it reads the wand's
-- damage and look, and the deck's limits, from here (docs/proposals/P17-decks-wand-hud.md, "Equipment").
--
-- Wand rows: damage (the free wand attack, BattleRules.Wand), the level to equip it, a school and a percent bonus for
-- that school's spells (not used yet), rarity, its spell id (SpellConfig builds the spell from this row) and look,
-- stat bonuses (not used yet) and spells only it grants (not used yet).
-- Deck rows: the most cards by level (finite decks), the most copies of one spell, extra cards for a school (not used
-- yet), the level to equip it, rarity and bonuses (not used yet).
local SpellExperiments = require("../Spells/SpellExperiments")

export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary"
export type Bonuses = { health: number?, power: number?, energy: number? }

export type Wand = {
	id: string,
	displayName: string,
	damage: { min: number, max: number },
	level: number,
	school: string?,
	schoolBonus: number?, -- percent, on spells of `school`
	rarity: Rarity,
	spellId: string, -- the wand attack's spell (SpellConfig.Basic)
	look: string, -- EffectPlan look of the attack
	bonuses: Bonuses,
	spells: { string }, -- spells only this wand grants
}

export type Deck = {
	id: string,
	displayName: string,
	capacity: { { level: number, size: number } }, -- from `level` on (the highest row at or below the player's level)
	maxCopies: number,
	schoolCapacity: { [string]: number }, -- extra cards for players of that school
	level: number,
	rarity: Rarity,
	bonuses: Bonuses,
}

local Equipment = {}

Equipment.DefaultWand = "apprentice_wand"
Equipment.DefaultDeck = "apprentice_deck"

local wands: { [string]: Wand } = {
	apprentice_wand = {
		id = "apprentice_wand",
		displayName = "Apprentice Wand",
		damage = { min = 30, max = 40 }, -- P17: approved as the starting value
		level = 1,
		school = nil,
		schoolBonus = nil,
		rarity = "Common",
		spellId = "wand_spark",
		look = "WandSpark",
		bonuses = {},
		spells = {},
	},
}

local decks: { [string]: Deck } = {
	apprentice_deck = {
		id = "apprentice_deck",
		displayName = "Apprentice Deck",
		capacity = {
			{ level = 1, size = 16 },
			{ level = 3, size = 20 },
			{ level = 5, size = 24 },
			{ level = 7, size = 28 },
			{ level = 10, size = 30 },
		},
		maxCopies = 5,
		schoolCapacity = {},
		level = 1,
		rarity = "Common",
		bonuses = {},
	},
}

-- Sims only (SpellExperiments): a patch's `wands` rows change fields of a wand, e.g. its damage.
for _, name in SpellExperiments.active do
	local patch = (SpellExperiments.Patches :: any)[name]
	for id, fields in (patch and patch.wands) or {} do
		for key, value in fields do
			(wands[id] :: any)[key] = value
		end
	end
end

for _, wand in wands do
	table.freeze(wand.damage)
	table.freeze(wand.bonuses)
	table.freeze(wand.spells)
	table.freeze(wand)
end
for _, deck in decks do
	for _, row in deck.capacity do
		table.freeze(row)
	end
	table.freeze(deck.capacity)
	table.freeze(deck.schoolCapacity)
	table.freeze(deck.bonuses)
	table.freeze(deck)
end
Equipment.Wands = table.freeze(wands)
Equipment.Decks = table.freeze(decks)

-- The wand `id` names, or the default one (unknown or nil id).
function Equipment.wand(id: string?): Wand
	return wands[id or ""] or wands[Equipment.DefaultWand]
end

-- The deck `id` names, or the default one.
function Equipment.deck(id: string?): Deck
	return decks[id or ""] or decks[Equipment.DefaultDeck]
end

-- The most cards, and copies of one spell, a finite deck may hold at `level` for a player of `school`.
function Equipment.deckLimits(level: number, school: string?, deckId: string?): (number, number)
	local deck = Equipment.deck(deckId)
	local size = deck.capacity[1].size
	for _, row in deck.capacity do
		if level >= row.level then
			size = row.size
		end
	end
	return size + (if school then deck.schoolCapacity[school] or 0 else 0), deck.maxCopies
end

return table.freeze(Equipment)
