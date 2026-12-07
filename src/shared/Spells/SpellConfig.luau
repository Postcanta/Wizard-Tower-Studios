--!strict
-- The six prototype spells (G00). Owner: G. All tunable numbers live here, never in combat logic.
-- Shared so the HUD can show names, costs and descriptions. The server still owns every outcome.

export type School = "Ember" | "Glacier" | "Tempest"
export type Targeting = "SingleEnemy" | "AllEnemies" | "SingleAlly"

export type Effect =
	{ kind: "Damage", min: number, max: number } -- uniform roll, inclusive
	| { kind: "Shield", amount: number }
	| { kind: "Burn", damagePerTurn: number, turns: number }

export type Spell = {
	id: string,
	school: School,
	displayName: string,
	description: string,
	cost: number, -- energy
	targeting: Targeting,
	effects: { Effect },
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
		description = "A coiling serpent of fire deals 110-130 damage, then burns for 45 each round for 3 rounds.",
		cost = 3,
		targeting = "SingleEnemy",
		effects = {
			{ kind = "Damage", min = 110, max = 130 },
			{ kind = "Burn", damagePerTurn = 45, turns = 3 },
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
		description = "Wild lightning for anywhere from 60 to 260 damage.",
		cost = 2,
		targeting = "SingleEnemy",
		effects = { { kind = "Damage", min = 60, max = 260 } },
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
}

local byId: { [string]: Spell } = {}
for _, spell in SPELLS do
	table.freeze(spell.effects)
	for _, effect in spell.effects do
		table.freeze(effect)
	end
	byId[spell.id] = table.freeze(spell)
end

local SpellConfig = {}

SpellConfig.All = table.freeze(SPELLS)
SpellConfig.ById = table.freeze(byId)

function SpellConfig.get(id: string): Spell?
	return byId[id]
end

return table.freeze(SpellConfig)
