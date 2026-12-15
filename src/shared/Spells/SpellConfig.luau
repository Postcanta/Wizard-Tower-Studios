--!strict
-- The spells (G00, more in G27). Owner: G. All tunable numbers live here, never in combat logic.
-- Shared so the HUD can show names, costs and descriptions. The server still owns every outcome.

export type School = "Ember" | "Glacier" | "Tempest" | "Verdant" | "Zephyr" -- P5: Verdant, P6: Zephyr (and SchoolConfig)
export type Targeting = "SingleEnemy" | "AllEnemies" | "SingleAlly" | "AllAllies" | "FallenAlly" -- AllAllies: G27. FallenAlly: G44

export type Effect =
	-- uniform roll, inclusive. afflictedBonus (P3): percent more if the target is burning, marked, frozen, stunned or
	-- weakened when it lands
	{ kind: "Damage", min: number, max: number, afflictedBonus: number? }
	| { kind: "Shield", amount: number }
	| { kind: "Burn", damagePerTurn: number, turns: number }
	| { kind: "Heal", amount: number } -- G29: health back, up to max; never on someone who has fallen
	| { kind: "Freeze" } -- G29: the target loses its turn next round (then BattleRules.FreezeResistRounds of rest)
	| { kind: "Charm", percent: number } -- G29: the target's next damaging spell deals this much more
	| { kind: "Weaken", percent: number } -- G29: the target's next damaging spell deals this much less
	| { kind: "Dispel" } -- G35: removes the target's shield and boost (Charm); list it before Damage
	| { kind: "Trap", percent: number } -- G36: marks the target: the next spell damage it takes is this much bigger
	| { kind: "Taunt", rounds: number } -- G37: enemies' single-target spells must hit the target this round and `rounds` more
	| { kind: "Reflect", amount: number } -- G38: sends BattleRules.ReflectPercent of each spell hit back, up to `amount` in all
	| { kind: "Energy", amount: number } -- G39: the target gains this much energy now (up to its max)
	| { kind: "Regen", healPerTurn: number, turns: number } -- G41: heals at the end of each round for `turns` rounds
	| { kind: "Interrupt" } -- G43: the target's next action this round fizzles (shares the freeze rest rule)
	| { kind: "Revive", percent: number } -- G44: a fallen ally comes back with this percent of max health (FallenAlly only)
	| { kind: "Cleanse" } -- P9: removes the target's burns and weakness (and a freeze still to come)
	-- G42 (for Zephyr, P6): the target acts `amount` initiative earlier (Haste) or later (Delay) for the next `rounds`
	-- rounds. Only matters in battles that order by initiative (BattleRules.Initiative).
	| { kind: "Haste", amount: number, rounds: number }
	| { kind: "Delay", amount: number, rounds: number }
	-- P6: the next enemy spell aimed only at the target (single-target, not charged), this round or the next `rounds`,
	-- misses it (Evade) or is thrown onto another of the attacker's side (Deflect). One hit, then it rests
	-- (BattleRules.WardRestRounds).
	| { kind: "Evade", rounds: number }
	| { kind: "Focus", rounds: number } -- P14: Focused for `rounds` (this one included): shrugs off one interrupt
	| { kind: "Deflect", rounds: number }
	| { kind: "Bond", percent: number, rounds: number } -- P5: `percent` of the spell damage an ally takes goes to the caster
-- instead, this round and `rounds` more (never on the caster)

export type Spell = {
	id: string,
	school: School,
	displayName: string,
	description: string,
	cost: number, -- energy
	targeting: Targeting,
	effects: { Effect },
	looksLike: string?, -- G33: enemy spells: the player spell whose effects and sound they use
	-- P5: percent more damage and healing per charge of the caster's school resource (Vitality, P6: Momentum); casting
	-- it spends them all
	empower: number?,
	momentum: number?, -- P6: Zephyr: Momentum charges the caster gains when it lands (BattleRules.Momentum)
	-- P9: enemy spells: paid and telegraphed this round, it lands `charge` rounds later (BattleRules: Charged attacks)
	charge: number?,
	basic: boolean?, -- P17: the wand: no card, no energy, no team-up; charm, weakness and marks ignore it
	-- P9: initiative priority (BattleRules.Initiative; only used once initiative is switched on). nil: by its effects.
	priority: number?,
}

local SPELLS: { Spell } = {
	{
		id = "ember_cinder_bolt",
		school = "Ember",
		displayName = "Cinder Bolt",
		description = "Hurl a spark of ember for 70-90 damage.",
		cost = 1,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 70, max = 90 } },
	},
	{
		id = "ember_flame_serpent",
		school = "Ember",
		displayName = "Flame Serpent",
		description = "A coiling serpent of fire deals 120-140 damage, then burns for 70 each round for 2 rounds.",
		cost = 3,
		targeting = "SingleEnemy",
		effects = {
			{ kind = "Damage", min = 120, max = 140 },
			{ kind = "Burn", damagePerTurn = 70, turns = 2 },
		},
	},
	{
		id = "glacier_frost_lance",
		school = "Glacier",
		displayName = "Frost Lance",
		description = "A spear of ice strikes for 160-180 damage.",
		cost = 2,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 160, max = 180 } },
	},
	{
		id = "glacier_crystal_barrier",
		school = "Glacier",
		displayName = "Crystal Barrier",
		description = "Wrap yourself or an ally in crystal that absorbs 120 damage.",
		cost = 1,
		targeting = "SingleAlly",
		effects = { { kind = "Shield", amount = 120 } },
	},
	{
		id = "tempest_static_strike",
		school = "Tempest",
		displayName = "Static Strike",
		description = "Wild lightning for anywhere from 75 to 255 damage.",
		cost = 2,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 75, max = 255 } },
	},
	{
		id = "tempest_thunder_drake",
		school = "Tempest",
		displayName = "Thunder Drake",
		description = "A storm drake crashes into every enemy for 260-400 damage.",
		cost = 4,
		targeting = "AllEnemies",
		effects = { { kind = "Damage", min = 260, max = 400 } },
	},
	-- G27: a new spell of their own for every school by level 4 (names are placeholders).
	{
		id = "ember_kindle",
		school = "Ember",
		displayName = "Kindle",
		description = "Set an enemy smouldering: it burns for 30 each round for 3 rounds.",
		cost = 1,
		targeting = "SingleEnemy",
		effects = { { kind = "Burn", damagePerTurn = 30, turns = 3 } },
	},
	{
		id = "ember_inferno_wyrm",
		school = "Ember",
		displayName = "Inferno Wyrm",
		description = "A wyrm of flame sweeps every enemy for 180-220 damage, then burns them for 40 each round for 3 rounds.",
		cost = 4,
		targeting = "AllEnemies",
		effects = {
			{ kind = "Damage", min = 180, max = 220 },
			{ kind = "Burn", damagePerTurn = 40, turns = 3 },
		},
	},
	{
		id = "glacier_hailstorm",
		school = "Glacier",
		displayName = "Hailstorm",
		description = "Hail batters every enemy for 180-220 damage.",
		cost = 3,
		targeting = "AllEnemies",
		effects = { { kind = "Damage", min = 180, max = 220 } },
	},
	{
		id = "glacier_glacial_bastion",
		school = "Glacier",
		displayName = "Glacial Bastion",
		description = "Wrap yourself and every ally in crystal that absorbs 150 damage.",
		cost = 2,
		targeting = "AllAllies",
		effects = { { kind = "Shield", amount = 150 } },
	},
	{
		id = "tempest_ball_lightning",
		school = "Tempest",
		displayName = "Ball Lightning",
		description = "A crackling orb for anywhere from 20 to 160 damage.",
		cost = 1,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 20, max = 160 } },
	},
	-- G29: new mechanics, one or two per school (names are placeholders).
	{
		id = "ember_stoke",
		school = "Ember",
		displayName = "Stoke",
		description = "Fan the fire in yourself or an ally: their next damaging spell deals 40% more.",
		cost = 1,
		targeting = "SingleAlly",
		effects = { { kind = "Charm", percent = 40 } },
	},
	{
		id = "ember_hearthfire",
		school = "Ember",
		displayName = "Hearthfire",
		description = "A warm hearth-glow heals yourself or an ally for 180.",
		cost = 2,
		targeting = "SingleAlly",
		effects = { { kind = "Heal", amount = 180 } },
	},
	{
		id = "glacier_rime_shackle",
		school = "Glacier",
		displayName = "Rime Shackle",
		description = "Frost chains an enemy for 70-90 damage. It is frozen and loses its turn next round.",
		cost = 3,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 70, max = 90 }, { kind = "Freeze" } },
	},
	{
		id = "tempest_static_hex",
		school = "Tempest",
		displayName = "Static Hex",
		description = "Crackling static clings to an enemy: its next damaging spell deals 40% less.",
		cost = 1,
		targeting = "SingleEnemy",
		effects = { { kind = "Weaken", percent = 40 } },
	},
	-- G35: dispel (Tempest disruption).
	{
		id = "tempest_spellbreaker",
		school = "Tempest",
		displayName = "Spellbreaker",
		description = "Lightning shatters an enemy's shield and boost, then strikes for 80-100 damage.",
		cost = 2,
		targeting = "SingleEnemy",
		effects = { { kind = "Dispel" }, { kind = "Damage", min = 80, max = 100 } },
	},
	-- G36: trap (Ember offensive support: any ally's next hit on the target gets the bonus).
	{
		id = "ember_wildfire_mark",
		school = "Ember",
		displayName = "Wildfire Mark",
		description = "Scorch an enemy for 30-40 damage and mark it: the next spell to hit it deals 50% more.",
		cost = 1,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 30, max = 40 }, { kind = "Trap", percent = 50 } },
	},
	-- G37: taunt (Glacier defense: the shielded ally draws the attacks).
	{
		id = "glacier_frozen_guard",
		school = "Glacier",
		displayName = "Frozen Guard",
		description = "Ward an ally with a 150 shield. Enemies must aim their single-target spells at them this round and next.",
		cost = 2,
		targeting = "SingleAlly",
		effects = { { kind = "Shield", amount = 150 }, { kind = "Taunt", rounds = 1 } },
	},
	-- G38: reflect (Glacier defense that bites back).
	{
		id = "glacier_mirror_ice",
		school = "Glacier",
		displayName = "Mirror Ice",
		description = "Ward an ally with a 100 shield and a mirror: half of each spell hit they take goes back to the caster, up to 120 in all.",
		cost = 2,
		targeting = "SingleAlly",
		effects = { { kind = "Shield", amount = 100 }, { kind = "Reflect", amount = 120 } },
	},
	-- G39: energy generation (Tempest: give up a turn now for a bigger spell sooner).
	{
		id = "tempest_storm_charge",
		school = "Tempest",
		displayName = "Storm Charge",
		description = "Charge yourself or an ally with lightning: they gain 3 energy now.",
		cost = 1,
		targeting = "SingleAlly",
		effects = { { kind = "Energy", amount = 3 } },
	},
	-- G41: regeneration (Ember warmth that keeps an ally going).
	{
		id = "ember_kindled_heart",
		school = "Ember",
		displayName = "Kindled Heart",
		description = "Kindle a warm glow in an ally: they heal 80 at the end of each round for 3 rounds.",
		cost = 2,
		targeting = "SingleAlly",
		effects = { { kind = "Regen", healPerTurn = 80, turns = 3 } },
	},
	-- G43: interrupt (Tempest disruption: enemies act after players, so it lands before their spell).
	{
		id = "tempest_thunderclap",
		school = "Tempest",
		displayName = "Thunderclap",
		description = "A deafening crack deals 40-50 damage and stuns an enemy: its next spell this round fizzles.",
		cost = 3,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 40, max = 50 }, { kind = "Interrupt" } },
	},
	-- G44: resurrection (Ember rebirth; once per ally per battle).
	{
		id = "ember_phoenix_rite",
		school = "Ember",
		displayName = "Phoenix Rite",
		description = "Call a fallen ally back from the ashes with 30% health. Each ally can be revived once per battle.",
		cost = 4,
		targeting = "FallenAlly",
		effects = { { kind = "Revive", percent = 30 } },
	},
	-- P3: Tempest burst that pays off a setup (anyone's burn, mark, freeze, stun or weaken).
	{
		id = "tempest_chain_surge",
		school = "Tempest",
		displayName = "Chain Surge",
		description = "Lightning strikes for 130-150 damage, 50% more if the enemy is already burning, marked, frozen, stunned or weakened.",
		cost = 2,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 130, max = 150, afflictedBonus = 50 } },
	},
	-- P3: a Tempest trap for packs: every enemy marked at once (the G36 Mark).
	{
		id = "tempest_conductive_mark",
		school = "Tempest",
		displayName = "Conductive Mark",
		description = "Charge every enemy: the next spell to hit each of them deals 40% more.",
		cost = 2,
		targeting = "AllEnemies",
		effects = { { kind = "Trap", percent = 40 } },
	},
	-- P5: Verdant (healing and team support). Purify (cleanse) waits for P9.
	{
		id = "verdant_natures_touch",
		school = "Verdant",
		displayName = "Nature's Touch",
		description = "Thorny vines lash an enemy for 160-180 damage. Vitality makes it hit harder.",
		cost = 2,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 160, max = 180 } }, -- P10b: was 140-160 (Verdant solo short on damage)
		empower = 40, -- P16: was 20 (healing feeds Verdant's damage; solo Verdant was far behind)
	},
	{
		id = "verdant_bloom",
		school = "Verdant",
		displayName = "Bloom",
		description = "Heal an ally for 140 health.",
		cost = 2,
		targeting = "SingleAlly",
		effects = { { kind = "Heal", amount = 140 } },
	},
	{
		id = "verdant_renewal",
		school = "Verdant",
		displayName = "Renewal",
		description = "An ally heals 70 health at the end of each of the next 3 rounds.",
		cost = 2,
		targeting = "SingleAlly",
		effects = { { kind = "Regen", healPerTurn = 70, turns = 3 } },
	},
	{
		id = "verdant_life_bond",
		school = "Verdant",
		displayName = "Life Bond",
		description = "Shield an ally for 140 and bind your lives: for 3 rounds you take half the spell damage they take.",
		cost = 2,
		targeting = "SingleAlly",
		effects = { { kind = "Shield", amount = 140 }, { kind = "Bond", percent = 50, rounds = 2 } },
	},
	{
		id = "verdant_sanctuary",
		school = "Verdant",
		displayName = "Sanctuary",
		description = "Heal yourself and every ally for 110 health. Vitality makes it heal more.",
		cost = 3,
		targeting = "AllAllies",
		effects = { { kind = "Heal", amount = 110 } },
		empower = 20,
	},
	{
		id = "verdant_ancient_guardian",
		school = "Verdant",
		displayName = "Ancient Guardian",
		description = "An ancient treant crushes an enemy for 340-400 damage. Vitality makes it hit harder.",
		cost = 4,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 340, max = 400 } }, -- P16: was 280-340 (less per energy than Nature's Touch)
		empower = 20,
	},
	{
		id = "verdant_rebirth",
		school = "Verdant",
		displayName = "Rebirth",
		description = "Bring a fallen ally back with 40% health and a clean slate. Each ally can be brought back once.",
		cost = 4,
		targeting = "FallenAlly",
		effects = { { kind = "Revive", percent = 40 } },
	},
	-- P9 (G34): cleanses, now that enemies burn and weaken players. One per school that had one planned.
	{
		id = "verdant_purify",
		school = "Verdant",
		displayName = "Purify",
		description = "Wash an ally clean of burns and weakness, and heal 60.",
		cost = 1,
		targeting = "SingleAlly",
		effects = { { kind = "Cleanse" }, { kind = "Heal", amount = 60 } },
	},
	-- P14: the answer to enemy interrupts (Static Snap). Quick, so in the round of a snap it lands first.
	{
		id = "verdant_steady_roots",
		school = "Verdant",
		displayName = "Steady Roots",
		description = "Root an ally's focus: the next interrupt on them in this round or the next is shrugged off.",
		cost = 1,
		targeting = "SingleAlly",
		effects = { { kind = "Focus", rounds = 2 } },
	},
	{
		id = "ember_purifying_flame",
		school = "Ember",
		displayName = "Purifying Flame",
		description = "A clean flame burns away every ally's burns and weakness; each ally's next damaging spell deals 20% more.",
		cost = 2,
		targeting = "AllAllies",
		effects = { { kind = "Cleanse" }, { kind = "Charm", percent = 20 } },
	},
	{
		id = "glacier_winters_grace",
		school = "Glacier",
		displayName = "Winter's Grace",
		description = "Cool frost clears an ally's burns and weakness and shields them for 100.",
		cost = 2,
		targeting = "SingleAlly",
		effects = { { kind = "Cleanse" }, { kind = "Shield", amount = 100 } },
	},
	-- P6 Zephyr (Air): initiative, disruption and tactical control; fragile, and best when it times things well.
	-- Its spells build Momentum (BattleRules.Momentum). Names are placeholders.
	{
		id = "zephyr_wind_blade",
		school = "Zephyr",
		displayName = "Wind Blade",
		description = "A blade of wind cuts an enemy for 140-160 damage. Builds Momentum.",
		cost = 2,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 140, max = 160 } },
		momentum = 1,
	},
	{
		id = "zephyr_tailwind",
		school = "Zephyr",
		displayName = "Tailwind",
		description = "Wind at an ally's back: their next spell deals 20% more, and they act sooner for 2 rounds. Builds Momentum.",
		cost = 1,
		targeting = "SingleAlly",
		effects = { { kind = "Charm", percent = 20 }, { kind = "Haste", amount = 2, rounds = 2 } },
		momentum = 1,
	},
	{
		id = "zephyr_headwind",
		school = "Zephyr",
		displayName = "Headwind",
		description = "Wind in an enemy's face: its next spell deals 20% less, and it acts later for 2 rounds. Builds Momentum.",
		cost = 1,
		targeting = "SingleEnemy",
		effects = { { kind = "Weaken", percent = 20 }, { kind = "Delay", amount = 2, rounds = 2 } },
		momentum = 1,
	},
	{
		id = "zephyr_wind_veil",
		school = "Zephyr",
		displayName = "Wind Veil",
		description = "Veil an ally in wind: the next enemy spell aimed only at them this round misses. Not charged attacks.",
		cost = 1,
		targeting = "SingleAlly",
		effects = { { kind = "Evade", rounds = 0 } },
		momentum = 1,
	},
	{
		id = "zephyr_cyclone",
		school = "Zephyr",
		displayName = "Cyclone",
		description = "A cyclone tears through every enemy for 160-200 damage. Builds Momentum.",
		cost = 3,
		targeting = "AllEnemies",
		effects = { { kind = "Damage", min = 160, max = 200 } },
		momentum = 1,
	},
	{
		id = "zephyr_deflection",
		school = "Zephyr",
		displayName = "Deflection",
		description = "Guard an ally with a turning wind: the next enemy spell aimed only at them this round is thrown onto another enemy. Not charged attacks.",
		cost = 2,
		targeting = "SingleAlly",
		effects = { { kind = "Deflect", rounds = 0 } },
		momentum = 1,
	},
	{
		id = "zephyr_gale_force",
		school = "Zephyr",
		displayName = "Gale Force",
		description = "A sudden gale hits an enemy for 50-70 and stops its next spell this round (a charged attack breaks). Builds Momentum.",
		cost = 2,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 50, max = 70 }, { kind = "Interrupt" } },
		momentum = 1,
	},
	{
		id = "zephyr_sky_sovereign",
		school = "Zephyr",
		displayName = "Sky Sovereign",
		description = "A great wind elemental strikes an enemy for 280-320 damage. Spends all Momentum: 20% more for each.",
		cost = 4,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 280, max = 320 } },
		empower = 20,
	},
}

-- G33: enemies' own spells. They started as copies of four player spells with the same numbers, so player spells
-- can be tuned without changing how hard enemies hit (and the other way round). Same names and schools, so the log
-- and school strengths read the same; `looksLike` picks the player spell whose effects they borrow. Players can
-- never own these: they are not in `All`, so unlocks, decks and the Spellbook never see them.
local ENEMY_SPELLS: { Spell } = {
	{
		id = "enemy_cinder_bolt",
		school = "Ember",
		displayName = "Cinder Bolt",
		description = "A bolt of fire deals 70-90 damage.",
		cost = 1,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 70, max = 90 } },
		looksLike = "ember_cinder_bolt",
	},
	{
		id = "enemy_static_strike",
		school = "Tempest",
		displayName = "Static Strike",
		description = "Wild lightning deals 60-260 damage.",
		cost = 2,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 60, max = 260 } },
		looksLike = "tempest_static_strike",
	},
	-- P14: a telegraphed enemy interrupt (BattleRules.Interrupt): quick, small, and the target's spell fizzles.
	{
		id = "enemy_static_snap",
		school = "Tempest",
		displayName = "Static Snap",
		description = "A quick crackle deals 30-40 damage before ordinary spells; the target's spell this round fizzles.",
		cost = 1,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 30, max = 40 }, { kind = "Interrupt" } },
		looksLike = "tempest_thunderclap",
	},
	{
		id = "enemy_frost_lance",
		school = "Glacier",
		displayName = "Frost Lance",
		description = "A spear of ice strikes for 160-180 damage.",
		cost = 2,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 160, max = 180 } },
		looksLike = "glacier_frost_lance",
	},
	{
		id = "enemy_crystal_barrier",
		school = "Glacier",
		displayName = "Crystal Barrier",
		description = "Crystal that absorbs 120 damage.",
		cost = 1,
		targeting = "SingleAlly",
		effects = { { kind = "Shield", amount = 120 } },
		looksLike = "glacier_crystal_barrier",
	},
	-- P9: a charged attack (for the Sentinel's phases): telegraphed a round ahead, so it can be shielded, healed through,
	-- or broken by a freeze or interrupt before it lands.
	{
		id = "enemy_hollow_slam",
		school = "Tempest",
		displayName = "Hollow Slam",
		description = "Winds up for a round, then crashes down for 300-340 damage. A freeze or interrupt breaks it.",
		cost = 3,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 300, max = 340 } },
		looksLike = "tempest_thunder_drake",
		charge = 1,
	},
	-- P9: the Stormbound Colossus's storm let loose (free: the storm paid for it), against every player.
	{
		id = "enemy_stormbreak",
		school = "Tempest",
		displayName = "Stormbreak",
		description = "The gathered storm breaks over every foe for 170-210 damage after a round's wind-up.",
		cost = 0,
		targeting = "AllEnemies",
		effects = { { kind = "Damage", min = 170, max = 210 } },
		looksLike = "tempest_thunder_drake",
		charge = 1,
	},
	-- P9: enemies' first debuffs (what cleanses remove).
	{
		id = "enemy_smoldering_thorns",
		school = "Ember",
		displayName = "Smoldering Thorns",
		description = "Burning thorns deal 50-60 damage and set the target burning for 25 a round for 2 rounds.",
		cost = 2,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 50, max = 60 }, { kind = "Burn", damagePerTurn = 25, turns = 2 } },
		looksLike = "ember_kindle",
	},
	{
		id = "enemy_hollow_curse",
		school = "Tempest",
		displayName = "Hollow Curse",
		description = "A hollow hex deals 70-90 damage; the target's next damaging spell deals 20% less.",
		cost = 1,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 70, max = 90 }, { kind = "Weaken", percent = 20 } },
		looksLike = "tempest_static_hex",
	},
	-- P10c: the Training Sentinel's spells (the guided first battle): soft, so a new player has room to learn.
	{
		id = "training_spark",
		school = "Tempest",
		displayName = "Training Spark",
		description = "A practice spark deals 40-50 damage.",
		cost = 1,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 40, max = 50 } },
		looksLike = "tempest_static_strike",
	},
	{
		id = "training_ward",
		school = "Glacier",
		displayName = "Training Ward",
		description = "Practice crystal that absorbs 60 damage.",
		cost = 1,
		targeting = "SingleAlly",
		effects = { { kind = "Shield", amount = 60 } },
		looksLike = "glacier_crystal_barrier",
	},
	{
		id = "training_slam",
		school = "Tempest",
		displayName = "Training Slam",
		description = "Winds up for a round, then crashes down for 110-130 damage. A freeze or interrupt breaks it.",
		cost = 1,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 110, max = 130 } },
		looksLike = "tempest_thunder_drake",
		charge = 1,
	},
}

-- P17: the wand's spell (BattleRules.Wand): in ById, in no deck, unlock or SpellConfig.All.
-- Built from the wands (Equipment): each wand's attack, with that wand's damage, so a new wand needs no spell here.
local Equipment = require("../Progression/Equipment")
local BASIC: { Spell } = {}
for _, wand in Equipment.Wands do
	local d = wand.damage
	table.insert(BASIC, {
		id = wand.spellId,
		school = "Arcane" :: any,
		displayName = "Wand Spark",
		description = `A spark from your wand: {d.min}-{d.max} damage. Free: no card and no energy. Can't start a team-up.`,
		cost = 0,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = d.min, max = d.max } },
		basic = true,
	})
end

-- P16: balance prototypes, only when a sim turned them on (SpellExperiments; nothing in the game does).
local SpellExperiments = require("./SpellExperiments")
local HIDDEN: { any } = {}
for _, name in SpellExperiments.active do
	local patch = SpellExperiments.Patches[name]
	for id, fields in (patch and patch.spells) or {} do
		for _, list in { SPELLS, ENEMY_SPELLS, BASIC } do
			for _, spell in list :: { any } do
				if spell.id == id then
					for key, value in fields do
						spell[key] = value
					end
				end
			end
		end
	end
	for _, spell in (patch and patch.add) or {} do
		table.insert(HIDDEN, table.clone(spell))
	end
end

local byId: { [string]: Spell } = {}
for _, list in { SPELLS, ENEMY_SPELLS, BASIC, HIDDEN :: any } do
	for _, spell in list do
		table.freeze(spell.effects)
		for _, effect in spell.effects do
			table.freeze(effect)
		end
		byId[spell.id] = table.freeze(spell)
	end
end

local SpellConfig = {}

SpellConfig.All = table.freeze(SPELLS) -- player spells only
SpellConfig.Enemy = table.freeze(ENEMY_SPELLS) -- G33: enemies' own spells
SpellConfig.Basic = table.freeze(BASIC) -- P17: the wand
SpellConfig.ById = table.freeze(byId) -- both

function SpellConfig.get(id: string): Spell?
	return byId[id]
end

return table.freeze(SpellConfig)
