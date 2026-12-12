--!strict
-- The school registry (P4, T33/G46). Owner: G. One entry per school holds everything about it that isn't a spell:
-- its name, picker text, colors, starter deck, master title and its cast sound and default spell look. The other
-- modules read their school lists from here (ProgressionConfig.Schools/Titles/StarterDecks, Palette.Schools,
-- ProgressState.SchoolBlurbs, the school picker), so they keep their shapes.
--
-- To add a school:
--   1. Add its name to SpellConfig.School (a Luau type can't be built from this list).
--   2. Add an entry below. Its spells go in SpellConfig (school = its id) with unlocks in ProgressionConfig.Unlocks.
--   3. Add its glyph to Glyphs.BySchool and its sound and template to AssetRegistry. Spells without an EffectPlan.Visuals
--      entry use the school's attack look.
--   4. Run the tests: SchoolConfig.spec checks every one of these, and that the balance bot can play its deck.
-- Spell effects are shared by all schools: a new school should reuse them, not add school-only rules.

local SpellConfig = require("./SpellConfig")

export type School = SpellConfig.School

-- A school's own resource (a charge meter), for schools that need one: Verdant's Vitality (P5), Zephyr's Momentum (P6). The battle rules
-- read it by id, so a school that adds one also adds the rule that uses it.
export type Resource = { id: string, displayName: string, max: number }

export type Entry = {
	id: School,
	displayName: string,
	description: string, -- one line for the school picker (original copy)
	role: string, -- what the school is for, in a few words (design notes and future tooltips)
	-- P10k: the school selection screen. `archetype` is its role in one word, `focus` the rating it stands for
	-- (SchoolProfile counts the school's spells; SchoolConfig.spec checks the two agree), `traits` three things it
	-- does with a StatusIcons icon each, `showcase` three of its spells to show as cards.
	archetype: string,
	element: string,
	focus: "Damage" | "Defense" | "Support" | "Control",
	traits: { { icon: string, label: string } },
	showcase: { string },
	color: string, -- hex, the school's signature color (Palette name = id)
	glow: string, -- hex, a lighter tint for glows and text (Palette name = id .. "Glow")
	title: string, -- shown next to the level at MaxLevel (G27). Placeholder names.
	starterDeck: { [string]: number }, -- spell id -> copies; only spells unlocked at level 1 for this school
	sound: string, -- AssetRegistry key for its cast sound
	-- the look of a spell of this school that has no EffectPlan.Visuals entry: a bolt that flies or a strike from above
	attack: { effect: "Projectile" | "Strike", template: string },
	resource: Resource?,
	passives: { string }?, -- reserved for school passives (equipment and talents); none yet
}

local SchoolConfig = {}

local ALL: { Entry } = {
	{
		id = "Ember",
		displayName = "Ember",
		archetype = "Destruction",
		element = "Fire",
		focus = "Damage",
		traits = {
			{ icon = "IntentAttack", label = "Sustained damage" },
			{ icon = "Burn", label = "Burns" },
			{ icon = "Charm", label = "Offensive buffs" },
		},
		showcase = { "ember_flame_serpent", "ember_kindle", "ember_stoke" },
		description = "Fire that keeps burning. Hit hard, then let the flames finish the job.",
		role = "damage over time and burst",
		color = "#F2643A", -- warm orange-red
		glow = "#FFB070",
		title = "Master of Ember",
		starterDeck = { ember_flame_serpent = 2, ember_cinder_bolt = 3, glacier_crystal_barrier = 2 },
		sound = "SfxCastEmber",
		attack = { effect = "Projectile", template = "VfxEmberProjectile" },
	},
	{
		id = "Glacier",
		displayName = "Glacier",
		archetype = "Protection",
		element = "Ice",
		focus = "Defense",
		traits = {
			{ icon = "Shield", label = "Shields" },
			{ icon = "IntentWard", label = "Defense" },
			{ icon = "Freeze", label = "Freeze" },
		},
		showcase = { "glacier_crystal_barrier", "glacier_frost_lance", "glacier_rime_shackle" },
		description = "Ice and crystal. Heavy single hits, and shields to protect your friends.",
		role = "control and protection",
		color = "#5EC8E8", -- cold cyan
		glow = "#C8F1FF",
		title = "Master of Glacier",
		starterDeck = { glacier_frost_lance = 3, ember_cinder_bolt = 2, glacier_crystal_barrier = 2 },
		sound = "SfxCastGlacier",
		attack = { effect = "Projectile", template = "VfxGlacierProjectile" },
	},
	{
		id = "Tempest",
		displayName = "Tempest",
		archetype = "Power",
		element = "Lightning",
		focus = "Damage",
		traits = {
			{ icon = "IntentAttack", label = "Burst damage" },
			{ icon = "Storm", label = "Lightning" },
			{ icon = "TargetAllEnemies", label = "Area attacks" },
		},
		showcase = { "tempest_static_strike", "tempest_chain_surge", "tempest_thunder_drake" },
		description = "Wild lightning. Big swings, and storms that strike every enemy.",
		role = "swingy damage, hitting every enemy and tempo",
		color = "#9A6CF0", -- electric violet
		glow = "#E0CCFF",
		title = "Master of Tempest",
		starterDeck = { tempest_static_strike = 3, ember_cinder_bolt = 3, glacier_crystal_barrier = 1 },
		sound = "SfxCastTempest",
		attack = { effect = "Strike", template = "VfxTempestStrike" },
	},
	-- P5: healing and team support. Its resource, Vitality, is in BattleRules.Vitality.
	{
		id = "Verdant",
		displayName = "Verdant",
		archetype = "Restoration",
		element = "Nature",
		focus = "Support",
		traits = {
			{ icon = "IntentHeal", label = "Healing" },
			{ icon = "Regen", label = "Regeneration" },
			{ icon = "Bond", label = "Team support" },
		},
		showcase = { "verdant_bloom", "verdant_renewal", "verdant_life_bond" },
		description = "Living magic. Heal and shield your friends, and grow stronger with every life you mend.",
		role = "healing, restoration and team support; little burst damage",
		color = "#2FBF71", -- emerald
		glow = "#F4EFD8", -- ivory
		title = "Master of Verdant",
		starterDeck = { verdant_natures_touch = 3, verdant_bloom = 2, ember_cinder_bolt = 2 },
		sound = "SfxCastVerdant",
		attack = { effect = "Projectile", template = "VfxEmberProjectile" }, -- tinted emerald
		resource = { id = "Vitality", displayName = "Vitality", max = 3 },
	},
	-- P6: initiative, disruption and tactical control; fragile. Its resource, Momentum, is in BattleRules.Momentum.
	{
		id = "Zephyr",
		displayName = "Zephyr",
		archetype = "Control",
		element = "Air",
		focus = "Control",
		traits = {
			{ icon = "Hasted", label = "Speed" },
			{ icon = "Interrupt", label = "Disruption" },
			{ icon = "Delayed", label = "Initiative" },
		},
		showcase = { "zephyr_wind_blade", "zephyr_tailwind", "zephyr_headwind" },
		description = "Air magic. Speed your friends, slow your foes, and turn their attacks aside.",
		role = "initiative, disruption and tactical control; fragile and timing-dependent",
		color = "#4FD8C8", -- turquoise
		glow = "#EEF3F7", -- white and silver
		title = "Master of Zephyr",
		starterDeck = { zephyr_wind_blade = 3, zephyr_wind_veil = 2, ember_cinder_bolt = 2 },
		sound = "SfxCastZephyr",
		attack = { effect = "Projectile", template = "VfxEmberProjectile" }, -- tinted turquoise
		resource = { id = "Momentum", displayName = "Momentum", max = 3 },
	},
}

local byId: { [string]: Entry } = {}
local ids: { School } = {}
for _, entry in ALL do
	assert(not byId[entry.id], `school {entry.id} listed twice`)
	table.freeze(entry.starterDeck)
	table.freeze(entry.attack)
	for _, trait in entry.traits do
		table.freeze(trait)
	end
	table.freeze(entry.traits)
	table.freeze(entry.showcase)
	if entry.resource then
		table.freeze(entry.resource)
	end
	table.freeze(entry)
	byId[entry.id] = entry
	table.insert(ids, entry.id)
end

-- In picker order.
SchoolConfig.All = table.freeze(ALL)
SchoolConfig.Ids = table.freeze(ids)
SchoolConfig.ById = table.freeze(byId)

return table.freeze(SchoolConfig)
