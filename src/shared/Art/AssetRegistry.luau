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
	fallback: string?, -- key used when this asset isn't in the place (A22: generated figure -> block placeholder)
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
		note = "Floor, seal markers, pillars, Battle Gate, Center marker (P10h: the circle's art is DuelCircle*)",
	},
	-- P10h: the dueling circle's textures, laid on the arena floor by CircleView (DuelCircle). Approved by the user and uploaded 2026-12-11.
	{
		key = "DuelCircleBase",
		kind = "Image",
		assetId = 91424452203453,
		status = "Final",
		source = "Original, rendered in Blender by art/arena/duel-circle/build_circle.py (P10h)",
		note = "One quarter of the circle's floor (rings, star, spokes, gems), 1024 x 1024, shown four times turned",
	},
	{
		key = "DuelCircleRunes",
		kind = "Image",
		assetId = 100277211782082,
		status = "Final",
		source = "Original, rendered in Blender by art/arena/duel-circle/build_circle.py (P10h)",
		note = "The outer band of our own runes, 1024 x 1024, turned slowly",
	},
	{
		key = "DuelSeals",
		kind = "Image",
		assetId = 133151560253519,
		status = "Final",
		source = "Original, rendered in Blender by art/arena/duel-circle/build_circle.py (P10h)",
		note = "Seal sheet, 4 cells of 512 px in white to tint: player ring, enemy ring, star, glow (DuelCircle.SealCells)",
	},
	{
		key = "ArenaAmbience",
		kind = "Sound",
		status = "Needed",
		volume = 0.25,
		note = "Low wind and distant chimes, looping; plays during battles (A21)",
	},

	-- Enemies (A10, G24). The figures are generated meshes (A22) kept in a folder the arena builder doesn't touch; the
	-- block placeholders it builds stay as the fallback.
	{
		key = "HollowSentinel",
		kind = "Model",
		path = "ReplicatedStorage/Assets/EnemyArt/HollowSentinel",
		status = "Final",
		source = "Generated with Roblox Studio mesh generation (A22)",
		fallback = "HollowSentinelPlaceholder",
		note = "Stone guardian with a lantern in its chest; Root part + Body mesh, faces -Z like the placeholder",
	},
	{
		key = "Thornling",
		kind = "Model",
		path = "ReplicatedStorage/Assets/EnemyArt/Thornling",
		status = "Final",
		source = "Generated with Roblox Studio mesh generation (A22)",
		fallback = "ThornlingPlaceholder",
		note = "Small bramble creature that comes in packs; Root part + Body mesh",
	},
	{
		key = "HollowSentinelPlaceholder",
		kind = "Model",
		path = "ReplicatedStorage/Assets/Enemies/HollowSentinel",
		status = "Placeholder",
		source = "Original, built in Studio from ArenaBlueprint by tools/studio (A10)",
		note = "Stone-and-lantern block rig",
	},
	{
		key = "ThornlingPlaceholder",
		kind = "Model",
		path = "ReplicatedStorage/Assets/Enemies/Thornling",
		status = "Placeholder",
		source = "Original, built in Studio from ArenaBlueprint by tools/studio (G24)",
		fallback = "HollowSentinelPlaceholder",
		note = "Bramble ball block rig",
	},

	-- P10l: the quest navigation arrow (QuestArrow). A Model pointing along -Z, pivoted at its center; parts named
	-- Glow* glow. Without it, QuestArrow builds a stand-in from parts. Approved by the user and uploaded 2026-12-13 (A40):
	-- Body and Glow MeshParts, pivot at the center, tip along -Z, Studio-owned (not a package).
	{
		key = "QuestArrow",
		kind = "Model",
		path = "ReplicatedStorage/Assets/QuestArrow",
		assetId = 96852241938632,
		status = "Final",
		source = "Original, modelled by art/quest-arrow/build_arrow.py (Blender, P10l)",
		note = "Golden arrowhead with a raised bevel and glowing inlay, an arcane ring with four points and a gem",
	},
	-- World art (A24): templates the world builder places over the plain parts (WorldBlueprint.Art). Each is a Model
	-- pivoted at its bottom center, front along -Z, nothing collides. Missing ones leave the plain parts showing.
	{
		key = "WorldFountain",
		kind = "Model",
		path = "ServerStorage/WorldArt/Fountain",
		status = "Final",
		source = "Generated with Roblox Studio mesh generation (A24)",
		note = "Courtyard fountain, west of the spawn",
	},
	{
		key = "WorldGatePillar",
		kind = "Model",
		path = "ServerStorage/WorldArt/GatePillar",
		status = "Final",
		source = "Generated with Roblox Studio mesh generation (A24)",
		note = "Carved stone pillar, used twice for the east gate to Hollowmere Wood",
	},
	{
		key = "WorldLampPost",
		kind = "Model",
		path = "ServerStorage/WorldArt/LampPost",
		status = "Final",
		source = "Generated with Roblox Studio mesh generation (A24)",
		note = "Wooden post under each glowing lantern on the path to the wood",
	},
	{
		key = "WorldBookshelf",
		kind = "Model",
		path = "ServerStorage/WorldArt/Bookshelf",
		status = "Final",
		source = "Generated with Roblox Studio mesh generation (A24)",
		note = "Library shelves full of books",
	},
	{
		key = "WorldReadingDesk",
		kind = "Model",
		path = "ServerStorage/WorldArt/ReadingDesk",
		status = "Final",
		source = "Generated with Roblox Studio mesh generation (A24)",
		note = "Archivist Quill's desk with an open book",
	},
	{
		key = "WorldLibraryRoof",
		kind = "Model",
		path = "ServerStorage/WorldArt/LibraryRoof",
		status = "Final",
		source = "Generated with Roblox Studio mesh generation (A24)",
		note = "Pitched slate roof on top of the library",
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
	{ key = "SfxCastVerdant", kind = "Sound", status = "Needed", volume = 0.6, note = "Cast rustle and chime, P5" },
	{ key = "SfxCastZephyr", kind = "Sound", status = "Needed", volume = 0.6, note = "Cast gust and whistle, P6" },
	{ key = "SfxImpact", kind = "Sound", status = "Needed", volume = 0.7, note = "Hit thud, pitch varied in code" },
	{ key = "SfxShieldBreak", kind = "Sound", status = "Needed", volume = 0.7, note = "Crystal shatter" },
	-- P13: a spell fizzling (Fizzle): one universal sound (a short build, then a sputter, pop or falling note, timed to
	-- the pop by Fizzle.SoundLead) and a quieter layer per school. Silent until chosen from the Creator Store.
	{ key = "SfxFizzle", kind = "Sound", status = "Needed", volume = 0.6, note = "Descending magical tone and soft pop" },
	{ key = "SfxFizzleEmber", kind = "Sound", status = "Needed", volume = 0.4, note = "Fizzle layer: flame sputter and embers" },
	{ key = "SfxFizzleGlacier", kind = "Sound", status = "Needed", volume = 0.4, note = "Fizzle layer: cracking and shattering ice" },
	{ key = "SfxFizzleTempest", kind = "Sound", status = "Needed", volume = 0.4, note = "Fizzle layer: electrical short circuit" },
	{ key = "SfxFizzleVerdant", kind = "Sound", status = "Needed", volume = 0.4, note = "Fizzle layer: wilting leaves, organic rustle" },
	{ key = "SfxFizzleZephyr", kind = "Sound", status = "Needed", volume = 0.4, note = "Fizzle layer: wind dispersing fast" },

	-- Spell-look sounds (A: VFX overhaul). Real store ids, checked to load in Studio.
	{
		key = "SfxEmberBolt",
		kind = "Sound",
		assetId = 9114446852,
		status = "Final",
		volume = 0.55,
		source = "Licensed: Pro Sound Effects library, Roblox Creator Store (free)",
		note = "Cinder Bolt launch: Fire Whoosh 15",
	},
	{
		key = "SfxEmberBlast",
		kind = "Sound",
		assetId = 9116973611,
		status = "Final",
		volume = 0.4,
		source = "Licensed: Pro Sound Effects library, Roblox Creator Store (free)",
		note = "Ember impact: Mortar Explosion 3, pitched up in code",
	},
	{
		key = "SfxFrostLance",
		kind = "Sound",
		assetId = 9125648149,
		status = "Final",
		volume = 0.55,
		source = "Licensed: Pro Sound Effects library, Roblox Creator Store (free)",
		note = "Frost Lance launch: Magic Zoom Up Sharp Tubular Whoosh",
	},
	{
		key = "SfxFrostShatter",
		kind = "Sound",
		assetId = 9114855870,
		status = "Final",
		volume = 0.6,
		source = "Licensed: Pro Sound Effects library, Roblox Creator Store (free)",
		note = "Glacier impact: Ice Block Drop To Concrete Shatter 1",
	},
	{
		key = "SfxStaticCast",
		kind = "Sound",
		assetId = 9114247527,
		status = "Final",
		volume = 0.5,
		source = "Licensed: Pro Sound Effects library, Roblox Creator Store (free)",
		note = "Static Strike charge: Electricity Static 23",
	},
	{
		key = "SfxStaticCrack",
		kind = "Sound",
		assetId = 9116275998,
		status = "Final",
		volume = 0.6,
		source = "Licensed: Pro Sound Effects library, Roblox Creator Store (free)",
		note = "Tempest impact: Lightning Flashes Quick Electrical Bursts 13",
	},
	{
		key = "SfxWindBlade",
		kind = "Sound",
		assetId = 9126229255,
		status = "Final",
		volume = 0.55,
		source = "Licensed: Pro Sound Effects library, Roblox Creator Store (free)",
		note = "Wind Blade launch: Whoosh By Fast Airy Swooshing",
	},
	{
		key = "SfxWindBurst",
		kind = "Sound",
		assetId = 9113058196,
		status = "Final",
		volume = 0.35,
		source = "Licensed: Pro Sound Effects library, Roblox Creator Store (free)",
		note = "Zephyr impact: Air Burst Short Metallic Explosion",
	},
	{
		key = "SfxBloom",
		kind = "Sound",
		assetId = 9116394545,
		status = "Final",
		volume = 0.55,
		source = "Licensed: Pro Sound Effects library, Roblox Creator Store (free)",
		note = "Verdant heal: Magic Glows Soft Clusters Of Chiming Hits 1",
	},

	-- Shared spell-effect meshes (A: VFX overhaul). Source: tools/blender/vfx_meshes.py -> art/vfx/ArcaneVfx.blend and
	-- ArcaneVfx.glb, uploaded as Model 98144193691761; its MeshParts sit at `path`. VfxKit stands in a glowing ellipsoid
	-- of the same size if a mesh is missing from the place.
	{
		key = "VfxMeshRing",
		kind = "VfxTemplate",
		path = "ReplicatedStorage/Assets/Vfx/Meshes/VfxRing",
		assetId = 88024070513952,
		status = "Final",
		source = "Original, tools/blender/vfx_meshes.py",
		note = "Shockwave ring, flat",
	},
	{
		key = "VfxMeshSlash",
		kind = "VfxTemplate",
		path = "ReplicatedStorage/Assets/Vfx/Meshes/VfxSlash",
		assetId = 77981337343649,
		status = "Final",
		source = "Original, tools/blender/vfx_meshes.py",
		note = "Crescent blade, cutting edge forward",
	},
	{
		key = "VfxMeshShard",
		kind = "VfxTemplate",
		path = "ReplicatedStorage/Assets/Vfx/Meshes/VfxShard",
		assetId = 90048071405848,
		status = "Final",
		source = "Original, tools/blender/vfx_meshes.py",
		note = "Ice crystal shard",
	},
	{
		key = "VfxMeshLance",
		kind = "VfxTemplate",
		path = "ReplicatedStorage/Assets/Vfx/Meshes/VfxLance",
		assetId = 86086836308939,
		status = "Final",
		source = "Original, tools/blender/vfx_meshes.py",
		note = "Frost Lance crystal spear",
	},
	{
		key = "VfxMeshPetal",
		kind = "VfxTemplate",
		path = "ReplicatedStorage/Assets/Vfx/Meshes/VfxPetal",
		assetId = 83871470012777,
		status = "Final",
		source = "Original, tools/blender/vfx_meshes.py",
		note = "Cupped petal, hinged at its base",
	},
	{
		key = "VfxMeshFlame",
		kind = "VfxTemplate",
		path = "ReplicatedStorage/Assets/Vfx/Meshes/VfxFlame",
		assetId = 97485168926853,
		status = "Final",
		source = "Original, tools/blender/vfx_meshes.py",
		note = "Flame tongue, rising",
	},

	-- Card art (U10 uses these; A owns them)
	{ key = "CardArtEmber", kind = "Image", status = "Needed", note = "School emblem for Ember cards" },
	{ key = "CardArtGlacier", kind = "Image", status = "Needed", note = "School emblem for Glacier cards" },
	{ key = "CardArtTempest", kind = "Image", status = "Needed", note = "School emblem for Tempest cards" },

	-- Status icons (A batch 6): one sheet, cells listed in StatusIcons. Approved by the user and uploaded 2026-12-09.
	{
		key = "StatusIconSheet",
		kind = "Image",
		assetId = 116060024763564, -- A batch 7: v2 adds the enemy intents and Charging (v1: 115767245784102)
		status = "Final",
		source = "Original, drawn in code by art/vfx/status-icons/build_icons.py (sources in icon_spec.py and svg/)",
		note = "The 20 status icons, 4 enemy intents and Charging on one 1000 x 1000 sheet, 5 x 5 cells of 200 px (StatusIcons)",
	},
	-- P16: the second status sheet (the first is full). Drawn; waiting for the user's approval to upload. Until it has
	-- an id, the Focused chip keeps borrowing the Bond icon.
	{
		key = "StatusIconSheet2",
		kind = "Image",
		status = "Needed",
		source = "Original, drawn in code by art/vfx/status-icons/build_icons.py (icon_spec.py ORDER2)",
		note = "Focused (and later status icons) on a 1000 x 1000 sheet laid out like the first (StatusIcons.Slots2)",
	},
	-- P8g: the user's card icons, uploaded at their request 2026-12-10.
	{
		key = "CardIconSheet",
		kind = "Image",
		assetId = 120496360215076,
		status = "Final",
		source = "The user's icon art (art/vfx/status-icons/card-icons-source.png), cut by build_card_icons.py",
		note = "Dispel, Revive, Cleanse, Energy and 6 target marks on one 1000 x 400 sheet, 5 x 2 cells of 200 px (StatusIcons.CardSlots)",
	},
}

-- World art for Hollowmere Wood and the Sunken Ruins (A24 stage 3): same rules as the World entries above.
for _, art in
	{
		{ "TreeOak", "Broad oak, every other tree in the wood" },
		{ "TreeBirch", "Pale birch with glowing blossoms, the other trees in the wood" },
		{ "SentinelStone", "Rune-carved standing stone where Hollow Sentinel battles start" },
		{ "ThicketStump", "Bramble-wrapped stump where Thornling battles start" },
		{ "BrambleBush", "Thorny bushes around the Thornling Thicket" },
		{ "Mushrooms", "Glowing mushrooms dotted around the wood (decoration)" },
		{ "RuinColumn", "Tall broken column in the ruins" },
		{ "RuinStump", "Short broken column in the ruins" },
		{ "FallenColumn", "Column lying broken on the ruins' floor" },
		{ "CarvedSlab", "Stone slab with the glowing carvings" },
		-- Characters (A24 stage 4)
		{ "ProfessorSorrel", "Professor Sorrel: purple robe, dark pointed hat, staff" },
		{ "ArchivistQuill", "Archivist Quill: ice-blue robe, slate hat, book and quill" },
		{ "WardenBramble", "Warden Bramble: green leaf cloak, brown hat, staff" },
		-- School halls (A25)
		{ "EmberChimney", "Ember Hall: brick chimney with glowing embers on the roof" },
		{ "EmberBrazier", "Ember Hall: fire braziers either side of the door" },
		{ "GlacierSpire", "Glacier Hall: ice crystal spire on the roof" },
		{ "FrostCrystals", "Glacier Hall: ice crystals either side of the door" },
		{ "TempestSpire", "Tempest Hall: slate corner tower with a copper lightning spike" },
		{ "RuneStone", "Tempest Hall: floating rune stones either side of the door" },
	}
do
	table.insert(ENTRIES, {
		key = `World{art[1]}`,
		kind = "Model",
		path = `ServerStorage/WorldArt/{art[1]}`,
		status = "Final",
		source = "Generated with Roblox Studio mesh generation (A24)",
		note = art[2],
	})
end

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
