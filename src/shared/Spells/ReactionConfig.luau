--!strict
-- The cooperative reaction registry (P7). Owner: G. A reaction goes off when one school's spell meets what another
-- school left behind, so each needs two players of different schools. Each one is optional, capped and readable: it
-- happens on a single hit or heal, its own damage or shield never sets off another reaction, and none is needed to win.
-- CombatRules holds the rule for each id (BattleRules documents it); the client names them from here.
--
-- To add a reaction: add its id to CombatTypes.ReactionKind, an entry here, its rule in CombatRules, a line and a look
-- on the client (BattleState.describe, EffectPlan.ReactionLooks) and a test. Reactions waiting on Zephyr (P6): Wildfire
-- (Ember + Zephyr), Thunderstorm (Zephyr + Tempest), Second Wind (Verdant + Zephyr).

export type Entry = {
	id: string,
	displayName: string,
	trigger: string, -- the school whose spell sets it off
	setup: string, -- the school whose effect it needs on the target (or the caster)
	summary: string, -- one line for the battle log help and design notes
	percent: number, -- its one number (see summary)
}

local All: { Entry } = {
	{
		id = "ThermalShatter", -- G40
		displayName = "Thermal Shatter",
		trigger = "Glacier",
		setup = "Ember",
		summary = "A Glacier hit on a burning foe ends its burns and deals percent of what they had left at once.",
		percent = 125,
	},
	{
		id = "Overcharge",
		displayName = "Overcharge",
		trigger = "Tempest",
		setup = "Ember",
		summary = "A Tempest hit on a foe an ally set burning takes one turn off each of those burns and deals percent of those ticks at once.",
		percent = 150,
	},
	{
		id = "Stormguard",
		displayName = "Stormguard",
		trigger = "Tempest",
		setup = "Glacier",
		summary = "A Tempest player holding an ally's Glacier shield deals percent more damage with that spell.",
		percent = 20,
	},
	{
		id = "LivingBastion",
		displayName = "Living Bastion",
		trigger = "Verdant",
		setup = "Glacier",
		summary = "A Verdant heal on someone holding another player's Glacier shield also adds percent of the heal to that shield.",
		percent = 40,
	},
}

local ById: { [string]: Entry } = {}
for _, entry in All do
	table.freeze(entry)
	ById[entry.id] = entry
end

return table.freeze({
	All = table.freeze(All),
	ById = table.freeze(ById),
})
