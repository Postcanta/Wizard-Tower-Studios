--!strict
-- The reaction registry (P7; P10p made it describe exactly what the rules do). Owner: G. A reaction goes off when a
-- spell of one school meets an effect a spell of another school left behind. Schools here are the spells' schools,
-- not the players': a Tempest player who learned Kindle sets up burns like any Ember player.
--
-- Three kinds, as players meet them (P10p):
--   * Elemental (category "Elemental"): one caster can set it up and set it off alone, and a teammate's setup works
--     too. Only Thermal Shatter: frost ends every burn on the target, the caster's own included.
--   * Team-up (category "TeamUp"): the setup must come from someone else. Players see these as team-ups.
--   * Enemy reactions (enemies = true): enemy spells can set these off too, on players: Thermal Shatter and Overcharge
--     (an enemy's lightning on a player burning from another enemy's thorns). The rest only answer to players' spells.
-- Each is optional and goes off on one hit or heal; its own damage or shield never sets off another reaction, and none
-- is needed to win. ReactionRules holds when each goes off and its numbers (server and HUD share it); the client names
-- them from here.
--
-- To add a reaction: add its id to CombatTypes.ReactionKind, an entry here, its rule in ReactionRules (and its place
-- in CombatRules), a line and a look on the client (BattleState.describe, EffectPlan.ReactionLooks) and a test.

export type Category = "Elemental" | "TeamUp"

export type Entry = {
	id: string,
	displayName: string,
	trigger: string, -- the school of the spell that sets it off
	setup: string, -- the school of the effect it needs
	category: Category,
	enemies: boolean, -- enemy spells can set it off too (P10p)
	on: "Target" | "Caster", -- where the setup has to be: on the spell's target, or on the one casting it
	status: string, -- the status the setup shows as on its row (CombatTypes.StatusKind)
	needs: string, -- the setup, in a few words
	uses: string, -- what it does to the setup
	lasts: string, -- how long its effect lasts
	summary: string, -- one line for the battle log help, the spellbook and design notes ("percent": its number)
	percent: number, -- its one number (see summary)
}

local All: { Entry } = {
	{
		id = "ThermalShatter", -- G40
		displayName = "Thermal Shatter",
		trigger = "Glacier",
		setup = "Ember",
		category = "Elemental",
		enemies = true,
		on = "Target",
		status = "Burn",
		needs = "any burn on the target, your own too",
		uses = "ends every burn on the target",
		lasts = "at once",
		summary = "A Glacier hit on a burning target ends all its burns (anyone's) and deals percent of the damage they had left at once.",
		percent = 125,
	},
	{
		id = "Overcharge",
		displayName = "Overcharge",
		trigger = "Tempest",
		setup = "Ember",
		category = "TeamUp",
		enemies = true,
		on = "Target",
		status = "Burn",
		needs = "a burn someone else put on the target",
		uses = "takes one turn off each of those burns",
		lasts = "at once",
		summary = "A Tempest hit on a burning target takes one turn off each burn someone else put on it and deals percent of one tick of those burns at once.",
		percent = 150,
	},
	{
		id = "Stormguard",
		displayName = "Stormguard",
		trigger = "Tempest",
		setup = "Glacier",
		category = "TeamUp",
		enemies = false,
		on = "Caster",
		status = "Shield",
		needs = "a shield on you that a teammate's Glacier spell added to last",
		uses = "keeps the shield",
		lasts = "this spell",
		summary = "A Tempest spell from a player whose shield a teammate's Glacier spell added to last deals percent more damage.",
		percent = 20,
	},
	{
		id = "LivingBastion",
		displayName = "Living Bastion",
		trigger = "Verdant",
		setup = "Glacier",
		category = "TeamUp",
		enemies = false,
		on = "Target",
		status = "Shield",
		needs = "a shield on the target that another player's Glacier spell added to last",
		uses = "keeps the shield and adds to it",
		lasts = "until the shield breaks",
		summary = "A Verdant heal on someone whose shield another player's Glacier spell added to last adds percent of the heal to that shield.",
		percent = 40,
	},
	{
		id = "Wildfire", -- P7b
		displayName = "Wildfire",
		trigger = "Zephyr",
		setup = "Ember",
		category = "TeamUp",
		enemies = false,
		on = "Target",
		status = "Burn",
		needs = "a burn someone else put on the target, not fanned yet",
		uses = "fans each of those burns, once per burn",
		lasts = "for the rest of each burn",
		summary = "A Zephyr hit on a burning target fans each burn someone else put on it: percent more damage per turn for the rest of that burn.",
		percent = 50,
	},
	{
		id = "Thunderstorm", -- P7b
		displayName = "Thunderstorm",
		trigger = "Tempest",
		setup = "Zephyr",
		category = "TeamUp",
		enemies = false,
		on = "Target",
		status = "Delayed",
		needs = "a Delay (Headwind) someone else put on the target",
		uses = "keeps the Delay",
		lasts = "at once",
		summary = "A single-target Tempest hit on a target slowed by someone else's Headwind arcs percent of the hit to every other foe.",
		percent = 40,
	},
	{
		id = "SecondWind", -- P7b
		displayName = "Second Wind",
		trigger = "Verdant",
		setup = "Zephyr",
		category = "TeamUp",
		enemies = false,
		on = "Target",
		status = "Momentum",
		needs = "Momentum on the teammate you heal",
		uses = "keeps the Momentum",
		lasts = "this heal (a regeneration: every turn of it)",
		summary = "A Verdant heal or regeneration on another player holding Momentum heals percent more.",
		percent = 30,
	},
}

local ById: { [string]: Entry } = {}
for _, entry in All do
	table.freeze(entry)
	ById[entry.id] = entry
end

-- The summary with its number filled in, e.g. "... deals 125% of the damage ...".
local function sentence(entry: Entry): string
	return (string.gsub(entry.summary, "percent", `{entry.percent}%%`, 1))
end

return table.freeze({
	All = table.freeze(All),
	ById = table.freeze(ById),
	sentence = sentence,
})
