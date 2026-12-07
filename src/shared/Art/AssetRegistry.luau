--!strict
-- Every art/audio asset the code refers to (A00). Owner: A. Code finds Studio-owned assets only through here.
-- Rules:
--   * `path` is where the asset lives in the place (Studio-owned, not synced by Rojo).
--   * `assetId` is copied from Roblox after upload (Creator Hub / Asset Manager). Never invent one: leave it nil
--     until the real asset exists. Code must cope with nil (skip the sound, use a placeholder).
--   * Only original or properly licensed work. Note the source in `source`.
--   * Status: Needed = nothing yet; Placeholder = a stand-in exists at `path`; Final = the real asset.

export type Kind = "Model" | "VfxTemplate" | "Sound" | "Image" | "Animation"
export type Status = "Needed" | "Placeholder" | "Final"
export type Entry = {
	key: string,
	kind: Kind,
	path: string?, -- e.g. "Workspace/Arena" or "ReplicatedStorage/Assets/Vfx/EmberBolt"
	assetId: number?, -- rbxassetid number, only once uploaded
	volume: number?, -- sounds: 0 to 1 (A21); the mix is set here so a new upload needs no code change
	status: Status,
	source: string?, -- who made it / license
	note: string,
}

local ENTRIES: { Entry } = {
	-- Arena (A10)
	{
		key = "Arena",
		kind = "Model",
		path = "Workspace/Arena",
		status = "Placeholder",
		source = "Original, built in Studio from ArenaBlueprint by tools/studio (A10)",
		note = "Floor, daises, rune circle, Center marker",
	},
	{
		key = "ArenaAmbience",
		kind = "Sound",
		status = "Needed",
		volume = 0.25,
		note = "Low wind and distant chimes, looping; plays during battles (A21)",
	},

	-- Enemy (A10)
	{
		key = "HollowSentinel",
		kind = "Model",
		path = "ReplicatedStorage/Assets/Enemies/HollowSentinel",
		status = "Placeholder",
		source = "Original, built in Studio from ArenaBlueprint by tools/studio (A10)",
		note = "Stone-and-lantern guardian; placeholder block rig first",
	},
	{
		key = "Thornling",
		kind = "Model",
		path = "ReplicatedStorage/Assets/Enemies/Thornling",
		status = "Placeholder",
		source = "Original, built in Studio from ArenaBlueprint by tools/studio (G24)",
		note = "Small bramble creature that comes in packs; placeholder block rig",
	},

	-- Spell effects: one reusable template per school, tinted per spell (A10)
	{
		key = "VfxEmberProjectile",
		kind = "VfxTemplate",
		path = "ReplicatedStorage/Assets/Vfx/EmberProjectile",
		status = "Placeholder",
		source = "Original, built in Studio from ArenaBlueprint by tools/studio (A10)",
		note = "Cinder Bolt; Flame Serpent uses it scaled up",
	},
	{
		key = "VfxGlacierProjectile",
		kind = "VfxTemplate",
		path = "ReplicatedStorage/Assets/Vfx/GlacierProjectile",
		status = "Placeholder",
		source = "Original, built in Studio from ArenaBlueprint by tools/studio (A10)",
		note = "Frost Lance",
	},
	{
		key = "VfxGlacierShield",
		kind = "VfxTemplate",
		path = "ReplicatedStorage/Assets/Vfx/GlacierShield",
		status = "Placeholder",
		source = "Original, built in Studio from ArenaBlueprint by tools/studio (A10)",
		note = "Crystal Barrier, stays while shield > 0",
	},
	{
		key = "VfxTempestStrike",
		kind = "VfxTemplate",
		path = "ReplicatedStorage/Assets/Vfx/TempestStrike",
		status = "Placeholder",
		source = "Original, built in Studio from ArenaBlueprint by tools/studio (A10)",
		note = "Static Strike from above; Thunder Drake sweeps all enemies",
	},
	{
		key = "VfxBurn",
		kind = "VfxTemplate",
		path = "ReplicatedStorage/Assets/Vfx/Burn",
		status = "Placeholder",
		source = "Original, built in Studio from ArenaBlueprint by tools/studio (A10)",
		note = "Lingering flames on a burning target",
	},
	{
		key = "VfxImpact",
		kind = "VfxTemplate",
		path = "ReplicatedStorage/Assets/Vfx/Impact",
		status = "Placeholder",
		source = "Original, built in Studio from ArenaBlueprint by tools/studio (A10)",
		note = "Hit flash, tinted by school",
	},

	-- Audio (A10)
	{ key = "SfxCastEmber", kind = "Sound", status = "Needed", volume = 0.6, note = "Cast whoosh, warm" },
	{ key = "SfxCastGlacier", kind = "Sound", status = "Needed", volume = 0.6, note = "Cast chime, icy" },
	{ key = "SfxCastTempest", kind = "Sound", status = "Needed", volume = 0.6, note = "Cast crackle" },
	{ key = "SfxImpact", kind = "Sound", status = "Needed", volume = 0.7, note = "Hit thud, pitch varied in code" },
	{ key = "SfxShieldBreak", kind = "Sound", status = "Needed", volume = 0.7, note = "Crystal shatter" },

	-- Card art (U10 uses these; A owns them)
	{ key = "CardArtEmber", kind = "Image", status = "Needed", note = "School emblem for Ember cards" },
	{ key = "CardArtGlacier", kind = "Image", status = "Needed", note = "School emblem for Glacier cards" },
	{ key = "CardArtTempest", kind = "Image", status = "Needed", note = "School emblem for Tempest cards" },
}

local byKey: { [string]: Entry } = {}
for _, entry in ENTRIES do
	byKey[entry.key] = table.freeze(entry)
end

local AssetRegistry = {}

AssetRegistry.All = table.freeze(ENTRIES)

function AssetRegistry.get(key: string): Entry?
	return byKey[key]
end

AssetRegistry.DefaultVolume = 0.5

-- A sound's volume (0 to 1), from its entry (A21).
function AssetRegistry.volume(key: string): number
	local entry = byKey[key]
	return if entry and entry.volume then entry.volume else AssetRegistry.DefaultVolume
end

-- "rbxassetid://<id>" once uploaded, otherwise nil.
function AssetRegistry.contentId(key: string): string?
	local entry = byKey[key]
	if entry and entry.assetId then
		return `rbxassetid://{entry.assetId}`
	end
	return nil
end

return table.freeze(AssetRegistry)
