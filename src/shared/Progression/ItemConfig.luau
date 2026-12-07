--!strict
-- Items and equipment for the adventure slice (G20). Owner: G. Data only; the rules are in Inventory.luau.
-- Stat bonuses: `health` adds to max health in battle, `power` is a percent bonus to spell damage. Combat applies
-- them once T20 builds battle decks from profiles.

local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

export type Slot = "Hat" | "Robe" | "Boots" | "Wand"
export type Stats = { health: number?, power: number? }
export type Item = {
	id: string,
	displayName: string,
	description: string,
	slot: Slot?, -- nil: not equipment (quest items, materials)
	level: number, -- level needed to equip
	school: SpellConfig.School?, -- nil: any school
	stats: Stats,
	maxStack: number,
}

local ITEMS: { Item } = {
	{
		id = "apprentice_wand",
		displayName = "Apprentice Wand",
		description = "A plain birch wand handed to every new student.",
		slot = "Wand",
		level = 1,
		stats = { power = 5 },
		maxStack = 1,
	},
	{
		id = "novice_hat",
		displayName = "Novice Hat",
		description = "Soft, pointed and slightly too big.",
		slot = "Hat",
		level = 1,
		stats = { health = 20 },
		maxStack = 1,
	},
	{
		id = "trail_boots",
		displayName = "Trail Boots",
		description = "Mud-proof boots for the woods past the academy gate.",
		slot = "Boots",
		level = 2,
		stats = { health = 30 },
		maxStack = 1,
	},
	{
		id = "warden_cloak",
		displayName = "Warden's Cloak",
		description = "A mossy cloak from the Warden of Hollowmere Wood.",
		slot = "Robe",
		level = 2,
		stats = { health = 60 },
		maxStack = 1,
	},
	{
		id = "ember_focus",
		displayName = "Ember Focus",
		description = "A warm glass wand that sharpens fire spells.",
		slot = "Wand",
		level = 3,
		school = "Ember",
		stats = { power = 12 },
		maxStack = 1,
	},
	{
		id = "glacier_focus",
		displayName = "Glacier Focus",
		description = "A wand of clear ice that never melts.",
		slot = "Wand",
		level = 3,
		school = "Glacier",
		stats = { power = 12 },
		maxStack = 1,
	},
	{
		id = "tempest_focus",
		displayName = "Tempest Focus",
		description = "A copper wand that crackles in the rain.",
		slot = "Wand",
		level = 3,
		school = "Tempest",
		stats = { power = 12 },
		maxStack = 1,
	},
	{
		id = "hollow_shard",
		displayName = "Hollow Shard",
		description = "A cold sliver of stone left behind by a Hollow Sentinel.",
		slot = nil,
		level = 1,
		stats = {},
		maxStack = 99,
	},
	{
		id = "thorn_bundle",
		displayName = "Thorn Bundle",
		description = "A twist of springy thorns from a Thornling. Handy, if you mind your fingers.",
		slot = nil,
		level = 1,
		stats = {},
		maxStack = 99,
	},
	-- G27: level rewards (ProgressionConfig.LevelRewards).
	{
		id = "adept_robe",
		displayName = "Adept's Robe",
		description = "Given to every student who reaches level 6. The hem never quite stops smouldering.",
		slot = "Robe",
		level = 6,
		stats = { health = 80, power = 3 },
		maxStack = 1,
	},
	{
		id = "scholar_hat",
		displayName = "Scholar's Hat",
		description = "Given at level 9. It remembers every spell you've cast under it.",
		slot = "Hat",
		level = 9,
		stats = { health = 50, power = 5 },
		maxStack = 1,
	},
}

local byId: { [string]: Item } = {}
for _, item in ITEMS do
	table.freeze(item.stats)
	byId[item.id] = table.freeze(item)
end

local ItemConfig = {}

ItemConfig.All = table.freeze(ITEMS)
ItemConfig.Slots = table.freeze({ "Hat", "Robe", "Boots", "Wand" } :: { Slot })
ItemConfig.MaxDistinctItems = 60 -- different item ids a player can hold

function ItemConfig.get(id: string): Item?
	return byId[id]
end

return table.freeze(ItemConfig)
