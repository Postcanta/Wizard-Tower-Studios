--!strict
-- Player progress rules for the adventure slice (G20). Owner: G. Tunable numbers only; the rules that use them are
-- in Profile.luau. Shared so menus can show levels, unlocks and deck limits. The server owns every change.

local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local SchoolConfig = require("@game/ReplicatedStorage/Shared/Spells/SchoolConfig")

export type School = SpellConfig.School

local ProgressionConfig = {}

-- The schools, in picker order (SchoolConfig, P4). A player picks one, once.
ProgressionConfig.Schools = SchoolConfig.Ids

ProgressionConfig.MaxLevel = 10

-- XP needed to go from level n to level n + 1, indexed by n. Total to reach level 10: 4170.
ProgressionConfig.XpToNext = table.freeze({ 100, 150, 220, 300, 400, 520, 660, 820, 1000 })

-- Growth from levels (G26, option B), on top of equipment: max health per level after the first, and extra
-- starting energy from a level on. Level 10: +90 health; level 5 and up: 3 energy in round 1 instead of 2.
ProgressionConfig.Growth = table.freeze({
	HealthPerLevel = 10,
	EnergyFromLevel = table.freeze({ [5] = 1 }) :: { [number]: number }, -- level -> extra starting energy
})

-- Extra max health a player has at this level.
function ProgressionConfig.levelHealth(level: number): number
	return math.max(0, level - 1) * ProgressionConfig.Growth.HealthPerLevel
end

-- Extra starting energy a player has at this level.
function ProgressionConfig.levelEnergy(level: number): number
	local total = 0
	for from, amount in ProgressionConfig.Growth.EnergyFromLevel do
		if level >= from then
			total += amount
		end
	end
	return total
end

-- The one currency.
ProgressionConfig.Currency = table.freeze({
	Name = "Glimmer",
	Start = 0,
	Max = 1000000,
})

-- Level at which each spell can go in a deck: `own` for players of that spell's school, `other` for everyone else.
-- Every spell in SpellConfig must be listed (checked by tests).
ProgressionConfig.Unlocks = table.freeze({
	ember_cinder_bolt = table.freeze({ own = 1, other = 1 }),
	glacier_crystal_barrier = table.freeze({ own = 1, other = 1 }),
	tempest_static_strike = table.freeze({ own = 1, other = 2 }),
	glacier_frost_lance = table.freeze({ own = 1, other = 4 }),
	ember_flame_serpent = table.freeze({ own = 1, other = 5 }),
	tempest_thunder_drake = table.freeze({ own = 4, other = 7 }),
	-- G27: something of their own for every school at levels 2-4.
	tempest_ball_lightning = table.freeze({ own = 2, other = 5 }),
	ember_kindle = table.freeze({ own = 3, other = 6 }),
	glacier_hailstorm = table.freeze({ own = 3, other = 6 }),
	ember_inferno_wyrm = table.freeze({ own = 4, other = 9 }),
	glacier_glacial_bastion = table.freeze({ own = 4, other = 8 }),
	-- G29: heal, freeze, boost and weaken.
	ember_stoke = table.freeze({ own = 2, other = 5 }),
	ember_hearthfire = table.freeze({ own = 3, other = 4 }),
	glacier_rime_shackle = table.freeze({ own = 2, other = 6 }),
	tempest_static_hex = table.freeze({ own = 3, other = 5 }),
	-- G35: dispel.
	tempest_spellbreaker = table.freeze({ own = 5, other = 7 }),
	-- G36: trap.
	ember_wildfire_mark = table.freeze({ own = 5, other = 7 }),
	-- G37: taunt.
	glacier_frozen_guard = table.freeze({ own = 5, other = 8 }),
	-- G38: reflect.
	glacier_mirror_ice = table.freeze({ own = 6, other = 9 }),
	-- G39: energy generation.
	tempest_storm_charge = table.freeze({ own = 6, other = 8 }),
	-- G41: regeneration.
	ember_kindled_heart = table.freeze({ own = 6, other = 7 }),
	-- G43: interrupt.
	tempest_thunderclap = table.freeze({ own = 7, other = 9 }),
	-- G44: resurrection.
	ember_phoenix_rite = table.freeze({ own = 8, other = 10 }),
	-- P3: Tempest.
	tempest_chain_surge = table.freeze({ own = 3, other = 6 }),
	tempest_conductive_mark = table.freeze({ own = 5, other = 8 }),
	-- P5: Verdant.
	verdant_natures_touch = table.freeze({ own = 1, other = 5 }),
	verdant_bloom = table.freeze({ own = 1, other = 4 }),
	verdant_renewal = table.freeze({ own = 2, other = 6 }),
	verdant_life_bond = table.freeze({ own = 3, other = 7 }),
	verdant_sanctuary = table.freeze({ own = 4, other = 8 }),
	verdant_ancient_guardian = table.freeze({ own = 5, other = 9 }),
	verdant_rebirth = table.freeze({ own = 7, other = 10 }),
	-- P6: Zephyr.
	zephyr_wind_blade = table.freeze({ own = 1, other = 5 }),
	zephyr_wind_veil = table.freeze({ own = 1, other = 4 }),
	zephyr_tailwind = table.freeze({ own = 2, other = 6 }),
	zephyr_headwind = table.freeze({ own = 3, other = 6 }),
	zephyr_gale_force = table.freeze({ own = 4, other = 8 }),
	zephyr_cyclone = table.freeze({ own = 5, other = 8 }),
	zephyr_deflection = table.freeze({ own = 6, other = 9 }),
	zephyr_sky_sovereign = table.freeze({ own = 7, other = 10 }),
	-- P9: cleanses (G34).
	verdant_purify = table.freeze({ own = 6, other = 9 }),
	verdant_steady_roots = table.freeze({ own = 3, other = 7 }), -- P14
	ember_purifying_flame = table.freeze({ own = 7, other = 9 }),
	glacier_winters_grace = table.freeze({ own = 7, other = 9 }),
} :: { [string]: { own: number, other: number } })

-- Rewards for reaching a level (G27), paid once (claim id `level_<n>`) when the XP comes in. Spells unlock on their
-- own (Unlocks); these are the extras so every level gives something.
ProgressionConfig.LevelRewards = table.freeze({
	[6] = table.freeze({ items = table.freeze({ adept_robe = 1 }) }),
	[9] = table.freeze({ items = table.freeze({ scholar_hat = 1 }) }),
} :: { [number]: { items: { [string]: number } } })

-- The title shown next to the level once a player reaches MaxLevel (G27). Placeholder names.
local titles: { [School]: string } = {}
local starterDecks: { [School]: { [string]: number } } = {}
for _, school in SchoolConfig.All do
	titles[school.id] = school.title
	starterDecks[school.id] = school.starterDeck
end
ProgressionConfig.Titles = table.freeze(titles)

ProgressionConfig.Deck = table.freeze({
	MinSize = 6, -- a starter deck is 6-8 cards; it grows as spells unlock
	MaxSize = 16,
	MaxCopies = 3, -- of any one spell
})

-- The deck a player gets when they pick their school: only spells unlocked at level 1 for that school.
ProgressionConfig.StarterDecks = table.freeze(starterDecks) -- SchoolConfig (P4)

-- P17: deck limits for finite decks (BattleRules.FiniteDeck), proposed and simulated; nothing reads them in the game
-- until finite decks are switched on (the editor keeps ProgressionConfig.Deck until then). Capacity is a most, never
-- a size to fill. Kept as data so an equippable deck item can add to it later.
ProgressionConfig.FiniteDeck = table.freeze({
	Capacity = table.freeze({ -- from `level` on (the highest row at or below the player's level)
		table.freeze({ level = 1, size = 16 }),
		table.freeze({ level = 3, size = 20 }),
		table.freeze({ level = 5, size = 24 }),
		table.freeze({ level = 7, size = 28 }),
		table.freeze({ level = 10, size = 30 }),
	}),
	MaxCopies = 5, -- of any one spell, at every level
	-- Bigger starter decks (14 cards) from the same level-1 spells, for when finite decks go on (today's: 7 cards).
	StarterDecks = table.freeze({
		Ember = table.freeze({ ember_cinder_bolt = 5, ember_flame_serpent = 5, glacier_crystal_barrier = 4 }),
		Glacier = table.freeze({ glacier_frost_lance = 5, ember_cinder_bolt = 5, glacier_crystal_barrier = 4 }),
		Tempest = table.freeze({ tempest_static_strike = 5, ember_cinder_bolt = 5, glacier_crystal_barrier = 4 }),
		Verdant = table.freeze({ verdant_natures_touch = 5, verdant_bloom = 4, ember_cinder_bolt = 5 }),
		Zephyr = table.freeze({ zephyr_wind_blade = 5, zephyr_wind_veil = 4, ember_cinder_bolt = 5 }),
	} :: { [string]: { [string]: number } }),
})

-- P17: the most cards and copies of one spell a finite deck may hold at `level` (`bonus`: extra capacity, e.g. from
-- an equipped deck later).
function ProgressionConfig.deckLimits(level: number, bonus: number?): (number, number)
	local size = ProgressionConfig.FiniteDeck.Capacity[1].size
	for _, row in ProgressionConfig.FiniteDeck.Capacity do
		if level >= row.level then
			size = row.size
		end
	end
	return size + (bonus or 0), ProgressionConfig.FiniteDeck.MaxCopies
end

-- What each player in a won battle gets, by encounter id (BattleRules.Encounters). Losing gives nothing. Each drop rolls
-- once per player with the server RNG.
ProgressionConfig.BattleRewards = table.freeze({
	hollow_sentinel = table.freeze({
		xp = 45,
		currency = 12,
		drops = table.freeze({ { item = "hollow_shard", chance = 0.5, count = 1 } }),
	}),
	hollow_sentinel_boss = table.freeze({ -- P9: a boss: about three ordinary fights' worth
		xp = 120,
		currency = 40,
		drops = table.freeze({ { item = "hollow_shard", chance = 1, count = 2 } }),
	}),
	stormbound_colossus = table.freeze({ -- P9: a boss
		xp = 140,
		currency = 45,
		drops = table.freeze({ { item = "hollow_shard", chance = 1, count = 2 } }),
	}),
	training_sentinel = table.freeze({ -- P10c: the guided first battle
		xp = 30,
		currency = 10,
		drops = table.freeze({}),
	}),
	thornling_thicket = table.freeze({
		xp = 40,
		currency = 15,
		drops = table.freeze({ { item = "thorn_bundle", chance = 0.6, count = 1 } }),
	}),
} :: {
	[string]: { xp: number, currency: number, drops: { { item: string, chance: number, count: number } } },
})

return table.freeze(ProgressionConfig)
