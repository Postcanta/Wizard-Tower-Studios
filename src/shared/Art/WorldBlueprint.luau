--!strict
-- The adventure slice's world as plain data (A20). Owner: A. The academy courtyard (around the spawn), the academy
-- library (west), Hollowmere Wood (east, through the gate and along the lanterns) and the Sunken Ruins (past the
-- stream). Plain parts, with terrain ground and generated art over them (A24). tools/studio builds them into Workspace.World (see
-- docs/WORLD.md); the game only reads the tagged objects:
--   * NPCs: a ProximityPrompt tagged ProgressTypes.World.NpcTag with a NpcId attribute (QuestConfig ids).
--   * Zones: invisible parts tagged ProgressTypes.World.ZoneTag with a ZoneId attribute (QuestConfig ids).
--   * The Sentinel Stone, the Thornling Thicket and the Hollow Altar (P9 boss) in the wood: battle start points
--     (ArenaBlueprint.StartTag), like the Battle Gate. The thicket's and altar's prompts carry
--     ArenaBlueprint.EncounterAttribute (G24).
--
-- Positions are world studs: y = 0 is the top of the baseplate, the spawn is at (0, 0, 0) and the arena is
-- centered at (0, 0, 80) (ArenaBlueprint.Origin). Cylinders are flat discs: `radius` across, `height` up.

local ArenaBlueprint = require("./ArenaBlueprint")
local ArenaLayout = require("./ArenaLayout")
local ProgressTypes = require("../ProgressTypes")
local QuestConfig = require("../Progression/QuestConfig")

type Vec = ArenaBlueprint.Vec

export type Piece = ArenaBlueprint.Piece & {
	tags: { string }?, -- CollectionService tags on the part
	billboard: string?, -- name shown above the part
	promptAttributes: { [string]: string }?, -- attributes on the part's ProximityPrompt
	rotationY: number?, -- degrees around +Y (Roblox yaw; 180 turns a part to look along +Z)
}

export type Area = { name: string, pieces: { Piece } }
export type Zone = { id: string, center: Vec, size: Vec }
export type NpcSpot = { id: string, position: Vec, facing: number, robe: string, hat: string }

local WorldBlueprint = {}

WorldBlueprint.Spawn = table.freeze({ x = 0, y = 0, z = 0, size = 12 })

-- Performance budget (docs/WORLD.md). Tests keep the blueprint inside it.
WorldBlueprint.Budget = table.freeze({ MaxParts = 450, MaxLights = 40 }) -- raised for the campus buildings (A25)

WorldBlueprint.Materials = table.freeze({
	"Slate",
	"Cobblestone",
	"Neon",
	"SmoothPlastic",
	"Wood",
	"WoodPlanks",
	"Grass",
	"LeafyGrass",
	"Glass",
	"Brick",
	"Rock",
	"Fabric",
	"Sandstone",
	"Marble",
})

local function v(x: number, y: number, z: number): Vec
	return { x = x, y = y, z = z }
end

-- Zone boxes. Each NPC stands in the zone QuestConfig gives them; zones never overlap.
local ZONES: { Zone } = {
	{ id = "academy_courtyard", center = v(0, 8, 0), size = v(56, 16, 56) },
	{ id = "academy_library", center = v(-56, 8, 0), size = v(28, 16, 24) },
	{ id = "hollowmere_wood", center = v(110, 10, 0), size = v(84, 20, 84) },
	{ id = "sunken_ruins", center = v(185, 8, 0), size = v(36, 16, 36) },
}

-- Where each character stands and which way they face (degrees; 0 faces +Z, 90 faces +X).
local NPCS: { NpcSpot } = {
	{ id = "professor_sorrel", position = v(0, 0.4, -12), facing = 0, robe = "Tempest", hat = "Night" },
	{ id = "archivist_quill", position = v(-62, 1, 0), facing = 90, robe = "Glacier", hat = "Slate" },
	{ id = "warden_bramble", position = v(78, 0.2, 5), facing = -90, robe = "Leaf", hat = "Bark" },
}

-- Each character's generated figure (A24 stage 4): a template in ServerStorage/WorldArt.
WorldBlueprint.NpcArt = table.freeze({
	professor_sorrel = "ProfessorSorrel",
	archivist_quill = "ArchivistQuill",
	warden_bramble = "WardenBramble",
})

-- The wood's battle start point: where the path splits (QuestConfig: "where the path splits").
WorldBlueprint.SentinelStone = table.freeze(v(112, 0, 25))
-- P9: the boss start point: the Hollow Altar, a little past the Sentinel Stone.
WorldBlueprint.HollowAltar = table.freeze(v(128, 0, 32))
-- P9: the second boss start point: the Storm Spire, south-east in the wood.
WorldBlueprint.StormSpire = table.freeze(v(130, 0, -32))
-- The second start point (G24): Thornling packs, on a short path south of the main one.
WorldBlueprint.ThornlingThicket = table.freeze(v(110, 0, -24))

local function lantern(add: (Piece) -> (), name: string, x: number, z: number, color: string)
	add({
		name = `{name}Post`,
		shape = "Block",
		size = v(0.6, 6, 0.6),
		position = v(x, 3, z),
		color = "Bark",
		material = "Wood",
		collide = true,
	})
	add({
		name = `{name}Lamp`,
		shape = "Ball",
		size = v(1.2, 1.2, 1.2),
		position = v(x, 6.4, z),
		color = color,
		material = "Neon",
		collide = false,
		light = { color = color, range = 14, brightness = 1 },
	})
end

local function courtyard(): { Piece }
	local pieces: { Piece } = {}
	local function add(p: Piece)
		table.insert(pieces, p)
	end
	add({
		name = "Plaza",
		shape = "Cylinder",
		radius = 26,
		height = 0.4,
		position = v(0, 0.2, 0),
		color = "Stone",
		material = "Cobblestone",
		collide = true,
	})
	-- Fountain, west of the spawn on the way to the library ("just past the fountain").
	add({
		name = "FountainBasin",
		shape = "Cylinder",
		radius = 5,
		height = 1.6,
		position = v(-16, 0.8, 0),
		color = "Stone",
		material = "Slate",
		collide = true,
	})
	add({
		name = "FountainWater",
		shape = "Cylinder",
		radius = 4.4,
		height = 0.2,
		position = v(-16, 1.55, 0),
		color = "Water",
		material = "Glass",
		transparency = 0.3,
		collide = false,
	})
	add({
		name = "FountainSpire",
		shape = "Block",
		size = v(1.2, 5, 1.2),
		position = v(-16, 3, 0),
		color = "Stone",
		material = "Slate",
		collide = true,
	})
	add({
		name = "FountainOrb",
		shape = "Ball",
		size = v(1.6, 1.6, 1.6),
		position = v(-16, 6.2, 0),
		color = "Glacier",
		material = "Neon",
		collide = false,
		light = { color = "GlacierGlow", range = 16, brightness = 1 },
	})
	-- East gate out of the courtyard, toward the wood ("take the gate past the courtyard").
	for _, z in { -5, 5 } do
		add({
			name = if z < 0 then "GatePillarS" else "GatePillarN",
			shape = "Block",
			size = v(2, 12, 2),
			position = v(28, 6, z),
			color = "SlateLight",
			material = "Slate",
			collide = true,
		})
	end
	add({
		name = "GateLintel",
		shape = "Block",
		size = v(2, 2, 12),
		position = v(28, 13, 0),
		color = "SlateLight",
		material = "Slate",
		collide = true,
	})
	add({
		name = "GateSign",
		shape = "Block",
		size = v(0.4, 1.2, 6),
		position = v(28.2, 11, 0),
		color = "Grass",
		material = "Neon",
		collide = false,
		billboard = "Hollowmere Wood",
	})
	-- Lanterns along the path from the gate to the wood (the path itself is terrain, A24).
	for i, x in { 36, 48, 60 } do
		lantern(add, `PathLanternN{i}`, x, 4, "Gold")
		lantern(add, `PathLanternS{i}`, x, -4, "Gold")
	end
	return pieces
end

local function library(): { Piece }
	local pieces: { Piece } = {}
	local function add(p: Piece)
		table.insert(pieces, p)
	end
	local cx = -56
	add({
		name = "Floor",
		shape = "Block",
		size = v(24, 1, 20),
		position = v(cx, 0.5, 0),
		color = "Bark",
		material = "WoodPlanks",
		collide = true,
	})
	add({
		name = "BackWall",
		shape = "Block",
		size = v(1, 14, 20),
		position = v(cx - 12, 7, 0),
		color = "Brick",
		material = "Brick",
		collide = true,
	})
	for _, z in { -10, 10 } do
		add({
			name = if z < 0 then "SideWallS" else "SideWallN",
			shape = "Block",
			size = v(24, 14, 1),
			position = v(cx, 7, z),
			color = "Brick",
			material = "Brick",
			collide = true,
		})
	end
	-- Front wall pieces either side of a wide doorway facing the courtyard.
	for _, z in { -7, 7 } do
		add({
			name = if z < 0 then "FrontWallS" else "FrontWallN",
			shape = "Block",
			size = v(1, 14, 6),
			position = v(cx + 12, 7, z),
			color = "Brick",
			material = "Brick",
			collide = true,
		})
	end
	add({
		name = "Roof",
		shape = "Block",
		size = v(26, 1, 22),
		position = v(cx, 14.5, 0),
		color = "Slate",
		material = "Slate",
		collide = true,
	})
	add({
		name = "Sign",
		shape = "Block",
		size = v(0.4, 1.4, 8),
		position = v(cx + 12.7, 12, 0),
		color = "Gold",
		material = "Neon",
		collide = false,
		billboard = "Academy Library",
	})
	-- Shelves along the back and side walls.
	for i, z in { -6, 0, 6 } do
		add({
			name = `BackShelf{i}`,
			shape = "Block",
			size = v(2, 9, 5),
			position = v(cx - 10.5, 5.5, z),
			color = "Bark",
			material = "Wood",
			collide = true,
		})
	end
	for i, x in { -4, 4 } do
		for _, z in { -8.5, 8.5 } do
			add({
				name = `SideShelf{i}{if z < 0 then "S" else "N"}`,
				shape = "Block",
				size = v(5, 8, 2),
				position = v(cx + x, 5, z),
				color = "Bark",
				material = "Wood",
				collide = true,
			})
		end
	end
	add({
		name = "ReadingDesk",
		shape = "Block",
		size = v(3, 3, 6),
		position = v(cx - 3, 2.5, 0),
		color = "Bark",
		material = "WoodPlanks",
		collide = true,
	})
	for i, z in { -5, 5 } do
		add({
			name = `Lamp{i}`,
			shape = "Ball",
			size = v(1, 1, 1),
			position = v(cx, 12, z),
			color = "Gold",
			material = "Neon",
			collide = false,
			light = { color = "Gold", range = 16, brightness = 1 },
		})
	end
	return pieces
end

-- Fixed tree spots in the wood (x, z, canopy size). Clear of the paths along z = 0 and toward the Sentinel Stone.
local TREES = {
	{ 76, -18, 10 },
	{ 80, 22, 9 },
	{ 88, -32, 11 },
	{ 92, 34, 10 },
	{ 96, -14, 8 },
	{ 100, 12, 9 },
	{ 104, -28, 10 },
	{ 108, 36, 11 },
	{ 114, -16, 9 },
	{ 118, -36, 10 },
	{ 126, -10, 9 },
	{ 130, 34, 10 },
	{ 134, -26, 11 },
	{ 138, 12, 9 },
	{ 144, -14, 10 },
	{ 146, 28, 9 },
}
WorldBlueprint.Trees = TREES

local function wood(): { Piece }
	local pieces: { Piece } = {}
	local function add(p: Piece)
		table.insert(pieces, p)
	end
	-- The ground, paths and stream are terrain (A24, WorldBlueprint.Terrain).
	for i, tree in TREES do
		local x, z, size = tree[1], tree[2], tree[3]
		add({
			name = `Trunk{i}`,
			shape = "Cylinder",
			radius = 1,
			height = size + 2,
			position = v(x, (size + 2) / 2, z),
			color = "Bark",
			material = "Wood",
			collide = true,
		})
		add({
			name = `Canopy{i}`,
			shape = "Ball",
			size = v(size, size, size),
			position = v(x, size + 2 + size * 0.3, z),
			color = if i % 3 == 0 then "LeafLight" else "Leaf",
			material = "LeafyGrass",
			collide = false,
		})
	end
	lantern(add, "WoodLanternA", 96, 4, "Grass")
	lantern(add, "WoodLanternB", 116, -4, "Grass")
	-- The Sentinel Stone: where Hollow Sentinel battles start in the wood.
	local s = WorldBlueprint.SentinelStone
	add({
		name = "SentinelStone",
		shape = "Block",
		size = v(4, 4, 4),
		position = v(s.x, 2, s.z),
		color = "SlateLight",
		material = "Rock",
		collide = true,
		prompt = {
			actionText = "Challenge",
			objectText = "Hollow Sentinel",
			holdSeconds = 0.3,
			distance = 10,
			tag = ArenaBlueprint.StartTag,
		},
		billboard = "Sentinel Stone",
	})
	add({
		name = "SentinelRune",
		shape = "Block",
		size = v(1.2, 2.4, 1.2),
		position = v(s.x, 5.4, s.z),
		color = "Enemy",
		material = "Neon",
		collide = false,
		light = { color = "Enemy", range = 12, brightness = 1.5 },
	})
	-- The Thornling Thicket (G24): south of the path, where packs of Thornlings start (EncounterId on the prompt).
	-- P9: the Hollow Altar: where the Hollow Sentinel boss fight starts.
	local altar = WorldBlueprint.HollowAltar
	add({
		name = "HollowAltar",
		shape = "Block",
		size = v(5, 2, 5),
		position = v(altar.x, 1, altar.z),
		color = "Slate",
		material = "Rock",
		collide = true,
		prompt = {
			actionText = "Challenge",
			objectText = "Hollow Sentinel (Boss)",
			holdSeconds = 0.6,
			distance = 10,
			tag = ArenaBlueprint.StartTag,
		},
		promptAttributes = { [ArenaBlueprint.EncounterAttribute] = "hollow_sentinel_boss" },
		billboard = "Hollow Altar (Boss)",
	})
	add({
		name = "HollowAltarRune",
		shape = "Block",
		size = v(1.6, 3.2, 1.6),
		position = v(altar.x, 3.6, altar.z),
		color = "Enemy",
		material = "Neon",
		collide = false,
		light = { color = "Enemy", range = 16, brightness = 2 },
	})
	-- P9: the Storm Spire: where the Stormbound Colossus boss fight starts.
	local spire = WorldBlueprint.StormSpire
	add({
		name = "StormSpire",
		shape = "Block",
		size = v(3, 8, 3),
		position = v(spire.x, 4, spire.z),
		color = "Storm",
		material = "Slate",
		collide = true,
		prompt = {
			actionText = "Challenge",
			objectText = "Stormbound Colossus (Boss)",
			holdSeconds = 0.6,
			distance = 10,
			tag = ArenaBlueprint.StartTag,
		},
		promptAttributes = { [ArenaBlueprint.EncounterAttribute] = "stormbound_colossus" },
		billboard = "Storm Spire (Boss)",
	})
	add({
		name = "StormSpireCrown",
		shape = "Ball",
		size = v(2.4, 2.4, 2.4),
		position = v(spire.x, 9.2, spire.z),
		color = "Tempest",
		material = "Neon",
		collide = false,
		light = { color = "TempestGlow", range = 18, brightness = 2 },
	})
	local t = WorldBlueprint.ThornlingThicket
	add({
		name = "ThicketStone",
		shape = "Block",
		size = v(4, 3, 4),
		position = v(t.x, 1.5, t.z),
		color = "Bark",
		material = "Wood",
		collide = true,
		prompt = {
			actionText = "Challenge",
			objectText = "Thornling Thicket",
			holdSeconds = 0.3,
			distance = 10,
			tag = ArenaBlueprint.StartTag,
		},
		promptAttributes = { [ArenaBlueprint.EncounterAttribute] = "thornling_thicket" },
		billboard = "Thornling Thicket",
	})
	for i, offset in { { -4, -2 }, { 4, -2 }, { -3, -5 }, { 3, -5 } } do
		add({
			name = `ThicketBush{i}`,
			shape = "Ball",
			size = v(3, 3, 3),
			position = v(t.x + offset[1], 1.5, t.z + offset[2]),
			color = if i % 2 == 0 then "LeafLight" else "Leaf",
			material = "LeafyGrass",
			collide = false,
		})
	end
	add({
		name = "ThicketRune",
		shape = "Block",
		size = v(1, 1.8, 1),
		position = v(t.x, 4, t.z),
		color = "Grass",
		material = "Neon",
		collide = false,
		light = { color = "Grass", range = 10, brightness = 1.2 },
	})
	-- The bridge over the stream (the stream is terrain water, A24).
	add({
		name = "Bridge",
		shape = "Block",
		size = v(12, 0.6, 6),
		position = v(158, 0.5, 0),
		color = "Bark",
		material = "WoodPlanks",
		collide = true,
	})
	return pieces
end

-- The ruins' center and its broken pillars (angle around the center, height); none on the way in (west).
local RUINS_X = 185
local RUIN_PILLARS = { { 30, 9 }, { 80, 4 }, { 130, 7 }, { 230, 3 }, { 280, 8 }, { 330, 5 } }
local function ruinPillarAt(angle: number): Vec
	local a = math.rad(angle)
	return v(RUINS_X + math.cos(a) * 12, 0, math.sin(a) * 12)
end

local function ruins(): { Piece }
	local pieces: { Piece } = {}
	local function add(p: Piece)
		table.insert(pieces, p)
	end
	local cx = RUINS_X
	add({
		name = "Floor",
		shape = "Cylinder",
		radius = 16,
		height = 0.4,
		position = v(cx, 0.2, 0),
		color = "SlateLight",
		material = "Cobblestone",
		collide = true,
	})
	-- Broken pillars around the edge, none on the way in (west).
	for i, pillar in RUIN_PILLARS do
		local h = pillar[2]
		local at = ruinPillarAt(pillar[1])
		add({
			name = `Pillar{i}`,
			shape = "Block",
			size = v(2.4, h, 2.4),
			position = v(at.x, h / 2, at.z),
			color = "Stone",
			material = "Rock",
			collide = true,
		})
	end
	add({
		name = "FallenPillar",
		shape = "Block",
		size = v(9, 2.2, 2.2),
		position = v(cx + 4, 1.1, -7),
		color = "Stone",
		material = "Rock",
		collide = true,
		rotationY = 30,
	})
	-- The glowing carvings ("carvings that glow when the Sentinels pass").
	add({
		name = "CarvingSlab",
		shape = "Block",
		size = v(6, 4, 1),
		position = v(cx + 6, 2, 4),
		color = "Slate",
		material = "Slate",
		collide = true,
		rotationY = -60,
	})
	add({
		name = "Carving",
		shape = "Block",
		size = v(4, 0.4, 0.2),
		position = v(cx + 6, 2.6, 4),
		color = "Tempest",
		material = "Neon",
		collide = false,
		rotationY = -60,
		light = { color = "TempestGlow", range = 12, brightness = 1.2 },
	})
	add({
		name = "RuinLight",
		shape = "Ball",
		size = v(1, 1, 1),
		position = v(cx, 6, 0),
		color = "TempestGlow",
		material = "Neon",
		transparency = 0.4,
		collide = false,
		light = { color = "TempestGlow", range = 20, brightness = 0.8 },
	})
	return pieces
end

-- The school halls (A25): one walk-in hall per school on the diagonals around the courtyard, each door facing the
-- courtyard's center. A hall is laid out in its own frame (door in the -Z wall) and turned by `yaw` (degrees, like
-- Piece.rotationY). Generated art (roof, a signature tower or chimney, things by the door) goes in WorldBlueprint.Art.
export type SchoolHall = {
	school: string, -- Palette.Schools key
	name: string,
	center: Vec,
	yaw: number,
	wall: string, -- palette color
	wallMaterial: string,
	floor: string,
	floorMaterial: string,
}

WorldBlueprint.HallSize = 22 -- square footprint, studs
WorldBlueprint.HallHeight = 16
WorldBlueprint.HallDoor = table.freeze({ width = 6, height = 12 })

local SCHOOL_HALLS: { SchoolHall } = {
	{
		school = "Ember",
		name = "Ember Hall",
		center = v(-50, 0, -50),
		yaw = -135,
		wall = "Sandstone",
		wallMaterial = "Sandstone",
		floor = "Brick",
		floorMaterial = "Brick",
	},
	{
		school = "Glacier",
		name = "Glacier Hall",
		center = v(-50, 0, 50),
		yaw = -45,
		wall = "Frost",
		wallMaterial = "Marble",
		floor = "Stone",
		floorMaterial = "Marble",
	},
	{
		school = "Tempest",
		name = "Tempest Hall",
		center = v(50, 0, -50),
		yaw = 135,
		wall = "Storm",
		wallMaterial = "Slate",
		floor = "Slate",
		floorMaterial = "Slate",
	},
	-- P5: Verdant, in the last free diagonal.
	{
		school = "Verdant",
		name = "Verdant Hall",
		center = v(50, 0, 50),
		yaw = 45,
		wall = "LeafLight",
		wallMaterial = "WoodPlanks",
		floor = "Bark",
		floorMaterial = "WoodPlanks",
	},
}

-- A point in a hall's own frame (x across, y up, z back; the door is at -Z) in world studs.
function WorldBlueprint.hallPoint(h: SchoolHall, x: number, y: number, z: number): Vec
	local a = math.rad(h.yaw)
	local c, s = math.cos(a), math.sin(a)
	return v(h.center.x + x * c + z * s, h.center.y + y, h.center.z - x * s + z * c)
end

local function hall(h: SchoolHall): { Piece }
	local pieces: { Piece } = {}
	local half = WorldBlueprint.HallSize / 2
	local height = WorldBlueprint.HallHeight
	local door = WorldBlueprint.HallDoor
	local glow = `{h.school}Glow`
	local function add(p: Piece, x: number, y: number, z: number)
		p.position = WorldBlueprint.hallPoint(h, x, y, z)
		p.rotationY = h.yaw
		table.insert(pieces, p)
	end
	local function wall(name: string, size: Vec, x: number, y: number, z: number)
		add({
			name = name,
			shape = "Block",
			size = size,
			position = v(0, 0, 0),
			color = h.wall,
			material = h.wallMaterial,
			collide = true,
		}, x, y, z)
	end
	add({
		name = "Floor",
		shape = "Block",
		size = v(WorldBlueprint.HallSize, 1, WorldBlueprint.HallSize),
		position = v(0, 0, 0),
		color = h.floor,
		material = h.floorMaterial,
		collide = true,
	}, 0, 0.5, 0)
	wall("BackWall", v(WorldBlueprint.HallSize, height, 1), 0, height / 2, half - 0.5)
	wall("WallLeft", v(1, height, WorldBlueprint.HallSize), -half + 0.5, height / 2, 0)
	wall("WallRight", v(1, height, WorldBlueprint.HallSize), half - 0.5, height / 2, 0)
	-- The front wall, either side of the door, and the lintel above it.
	local side = (WorldBlueprint.HallSize - door.width) / 2
	wall("FrontLeft", v(side, height, 1), -(door.width / 2 + side / 2), height / 2, -half + 0.5)
	wall("FrontRight", v(side, height, 1), door.width / 2 + side / 2, height / 2, -half + 0.5)
	wall("Lintel", v(door.width, height - door.height, 1), 0, (height + door.height) / 2, -half + 0.5)
	wall("Ceiling", v(WorldBlueprint.HallSize + 2, 1, WorldBlueprint.HallSize + 2), 0, height + 0.5, 0)
	-- Inside: a dais at the back with the school's glowing orb (where a teacher can stand later), and two lamps.
	wall("Dais", v(6, 1, 5), 0, 1.5, half - 4)
	add({
		name = "SchoolOrb",
		shape = "Ball",
		size = v(2, 2, 2),
		position = v(0, 0, 0),
		color = h.school,
		material = "Neon",
		collide = false,
		light = { color = glow, range = 22, brightness = 1.2 },
	}, 0, 5, half - 4)
	for i, x in { -7, 7 } do
		add({
			name = `Lamp{i}`,
			shape = "Ball",
			size = v(1, 1, 1),
			position = v(0, 0, 0),
			color = glow,
			material = "Neon",
			collide = false,
			light = { color = glow, range = 16, brightness = 1 },
		}, x, height - 3, 0)
	end
	-- Outside: the school's banners either side of the door and its name over it.
	for i, x in { -6, 6 } do
		add({
			name = `Banner{i}`,
			shape = "Block",
			size = v(2, 6, 0.2),
			position = v(0, 0, 0),
			color = h.school,
			material = "Fabric",
			collide = false,
		}, x, 9, -half - 0.15)
	end
	add({
		name = "Sign",
		shape = "Block",
		size = v(7, 1.4, 0.4),
		position = v(0, 0, 0),
		color = glow,
		material = "Neon",
		collide = false,
		billboard = h.name,
	}, 0, height - 1, -half - 0.3)
	return pieces
end

-- A placeholder character: robe, head, hat, name tag, and the invisible Root that carries the talk prompt.
local function npc(spot: NpcSpot): { Piece }
	local info = QuestConfig.npc(spot.id) :: QuestConfig.Npc
	local p = spot.position
	local pieces: { Piece } = {
		{
			name = "Root",
			shape = "Block",
			size = v(2, 6, 2),
			position = v(p.x, p.y + 3, p.z),
			color = "Night",
			material = "SmoothPlastic",
			transparency = 1,
			collide = true,
			rotationY = spot.facing + 180, -- a part looks along -Z; turn it to face `facing`
			prompt = {
				actionText = "Talk",
				objectText = info.displayName,
				holdSeconds = 0,
				distance = 10,
				tag = ProgressTypes.World.NpcTag,
			},
			promptAttributes = { [ProgressTypes.World.NpcAttribute] = spot.id },
			billboard = info.displayName,
		},
		{
			name = "Robe",
			shape = "Block",
			size = v(2.4, 4, 1.6),
			position = v(p.x, p.y + 2, p.z),
			color = spot.robe,
			material = "Fabric",
			collide = false,
			rotationY = spot.facing + 180, -- a part looks along -Z; turn it to face `facing`
		},
		{
			name = "Head",
			shape = "Ball",
			size = v(1.6, 1.6, 1.6),
			position = v(p.x, p.y + 4.8, p.z),
			color = "Parchment",
			material = "SmoothPlastic",
			collide = false,
		},
		{
			name = "HatBrim",
			shape = "Cylinder",
			radius = 1.4,
			height = 0.2,
			position = v(p.x, p.y + 5.5, p.z),
			color = spot.hat,
			material = "Fabric",
			collide = false,
		},
		{
			name = "HatTop",
			shape = "Block",
			size = v(1.1, 1.6, 1.1),
			position = v(p.x, p.y + 6.4, p.z),
			color = spot.hat,
			material = "Fabric",
			collide = false,
			rotationY = 45,
		},
	}
	return pieces
end

local function zones(): { Piece }
	local pieces: { Piece } = {}
	for _, zone in ZONES do
		table.insert(pieces, {
			name = zone.id,
			shape = "Block",
			size = zone.size,
			position = zone.center,
			color = "Night",
			material = "SmoothPlastic",
			transparency = 1,
			collide = false,
			tags = { ProgressTypes.World.ZoneTag },
			attributes = { [ProgressTypes.World.ZoneAttribute] = zone.id },
		})
	end
	return pieces
end

-- Terrain (A24): the ground, paths, stream and the hills around the edge, filled in this order (later fills paint over
-- earlier ones). Blocks are centered boxes, balls use `radius`, cylinders stand upright (`radius` across, `height` up).
-- The ground's top is y = 0, level with the baseplate (which the builder hides), so every walking height is unchanged.
export type TerrainFill = {
	name: string,
	material: string, -- Enum.Material name, one of WorldBlueprint.TerrainMaterials
	shape: "Block" | "Ball" | "Cylinder",
	position: Vec,
	size: Vec?,
	radius: number?,
	height: number?,
	rotationY: number?, -- blocks only: turn around +Y (degrees, like Piece.rotationY)
}

WorldBlueprint.TerrainMaterials =
	table.freeze({ "Grass", "LeafyGrass", "Ground", "Cobblestone", "Mud", "Sand", "Rock", "Water", "Air" })

-- Terrain material colors from the palette, so the ground matches the parts on it.
WorldBlueprint.TerrainColors = table.freeze({
	Grass = "LeafLight",
	LeafyGrass = "Grass",
	Ground = "Bark",
	Cobblestone = "Stone",
	Rock = "SlateLight",
})
WorldBlueprint.WaterColor = "Water"

-- Roblox draws (and collides with) the terrain's surface half a voxel, 2 studs, above the top of a fill: a fill up to
-- y = -2 gives ground at y = 0 (measured in Studio). So the ground's fills stop at TerrainTop.
WorldBlueprint.TerrainTop = -2
WorldBlueprint.TerrainLift = 2 -- how far above a fill's top its surface shows
-- The old baseplate is moved down to here (its top), hidden: a safety floor below the stream bed.
WorldBlueprint.BaseplateTop = -14

local STREAM_X = 158 -- under the bridge
local HILL_RADIUS = 24
local HILL_DEPTH = -14 -- ball centers this far down, so hills show about 12 studs high

local function terrain(): { TerrainFill }
	local fills: { TerrainFill } = {}
	local top = WorldBlueprint.TerrainTop
	local function block(name: string, material: string, position: Vec, size: Vec)
		table.insert(fills, { name = name, material = material, shape = "Block", position = position, size = size })
	end
	-- A layer of the ground, 8 deep and ending at TerrainTop: used for the ground and to paint paths into it (same
	-- depth, so painting changes the material at the surface without raising it).
	local function layer(name: string, material: string, x: number, z: number, sizeX: number, sizeZ: number)
		block(name, material, v(x, top - 4, z), v(sizeX, 8, sizeZ))
	end
	-- Ground everywhere the baseplate was. (Use blocks for the ground: a cylinder fill comes out 2 studs higher.)
	layer("Ground", "Grass", 0, 0, 2040, 2040)
	-- The wood's leafy floor: two overlapping blocks, a rough octagon around the clearing.
	layer("WoodFloorA", "LeafyGrass", 110, 0, 88, 60)
	layer("WoodFloorB", "LeafyGrass", 110, 0, 60, 88)
	-- The stream: sandy banks, a channel cut through the ground, water about a stud below the ground (water shows at
	-- the top of its fill), a muddy bed.
	layer("StreamBanks", "Sand", STREAM_X, 0, 16, 2040)
	block("StreamChannel", "Air", v(STREAM_X, -4, 0), v(8, 8, 2040))
	block("StreamWater", "Water", v(STREAM_X, -4.5, 0), v(8, 7, 2040)) -- -8 to -1
	block("StreamBed", "Mud", v(STREAM_X, -10, 0), v(8, 4, 2040))
	-- Paths, painted into the ground.
	layer("LibraryPath", "Cobblestone", -35, 0, 18, 6)
	layer("WoodPath", "Ground", 50, 0, 42, 5)
	layer("PathEast", "Ground", 110, 0, 80, 5)
	layer("PathToStone", "Ground", 112, 11, 5, 20)
	layer("PathToThicket", "Ground", 110, -13, 5, 18)
	layer("PathToRuins", "Ground", 168, 0, 12, 5)
	-- Cobblestone walks from the plaza's edge to each school hall's door (A25), along the diagonals.
	for _, h in SCHOOL_HALLS do
		local distance = math.sqrt(h.center.x ^ 2 + h.center.z ^ 2)
		local from, to = 24, distance - WorldBlueprint.HallSize / 2
		local mid = (from + to) / 2
		table.insert(fills, {
			name = `{h.school}HallWalk`,
			material = "Cobblestone",
			shape = "Block",
			position = v(h.center.x / distance * mid, top - 4, h.center.z / distance * mid),
			size = v(6, 8, to - from),
			rotationY = h.yaw,
		})
	end
	-- Stone under every floor (A30): grass terrain grows blades up through parts lying on it (seen through the arena
	-- floor in the A29 screenshots), so the ground under the arena, the plaza, the library, the halls and the ruins
	-- is paved. Round floors get an octagon of two blocks, the second turned 45 degrees.
	local function paveRound(name: string, x: number, z: number, radius: number)
		local side = radius * 2
		layer(`{name}PavingA`, "Cobblestone", x, z, side, side)
		table.insert(fills, {
			name = `{name}PavingB`,
			material = "Cobblestone",
			shape = "Block",
			position = v(x, top - 4, z),
			size = v(side, 8, side),
			rotationY = 45,
		})
	end
	local arena = ArenaBlueprint.Origin
	paveRound("Arena", arena.x, arena.z, ArenaLayout.FloorRadius + 3)
	paveRound("Plaza", 0, 0, 28)
	paveRound("Ruins", RUINS_X, 0, 18)
	layer("LibraryPaving", "Cobblestone", -56, 0, 28, 24)
	for _, h in SCHOOL_HALLS do
		table.insert(fills, {
			name = `{h.school}HallPaving`,
			material = "Cobblestone",
			shape = "Block",
			position = v(h.center.x, top - 4, h.center.z),
			size = v(WorldBlueprint.HallSize + 4, 8, WorldBlueprint.HallSize + 4),
			rotationY = h.yaw,
		})
	end
	-- Rolling hills around the edge of the play area, clear of every zone, path and the arena (tests check).
	local hills = {
		{ -50, -170 }, -- moved south of the campus (A25)
		{ 50, -170 },
		{ 100, -95 },
		{ 140, -74 },
		{ 205, -50 },
		{ 245, 0 },
		{ 205, 50 },
		{ 140, 74 },
		{ 110, 110 }, -- moved off Verdant Hall (P5)
		{ 0, 140 },
		{ -60, 95 },
		{ -105, 35 },
		{ -105, -30 },
	}
	for i, hill in hills do
		table.insert(fills, {
			name = `Hill{i}`,
			material = if i % 4 == 0 then "LeafyGrass" else "Grass",
			shape = "Ball",
			position = v(hill[1], HILL_DEPTH, hill[2]),
			radius = HILL_RADIUS,
		})
		if i % 3 == 0 then
			-- A rocky outcrop on some hills.
			table.insert(fills, {
				name = `HillRock{i}`,
				material = "Rock",
				shape = "Ball",
				position = v(hill[1], HILL_DEPTH + HILL_RADIUS - 2, hill[2]),
				radius = 4,
			})
		end
	end
	return fills
end

-- Generated art (A24) placed over the plain parts. Each `art` names a template model in ServerStorage/WorldArt
-- (AssetRegistry key `World<art>`): pivot at the bottom center, front looking along -Z, nothing collides. The builder
-- places it at `position` turned by `rotationY` (like Piece.rotationY) and hides the parts it `replaces` in that area;
-- the hidden parts still collide, carry prompts and give light, so the game plays exactly the same. A template that
-- isn't in the place yet is skipped and the plain parts stay visible.
export type ArtSpot = {
	art: string,
	area: string,
	position: Vec,
	rotationY: number?,
	scale: number?, -- uniform scale of the template (1 when left out)
	replaces: { string }?,
}

local function artSpots(): { ArtSpot }
	local spots: { ArtSpot } = {
		{
			art = "Fountain",
			area = "Courtyard",
			position = v(-16, 0, 0),
			replaces = { "FountainBasin", "FountainWater", "FountainSpire", "FountainOrb" },
		},
		-- The gate's two pillars (the lintel and sign across the top stay as parts), fronts facing the courtyard.
		{
			art = "GatePillar",
			area = "Courtyard",
			position = v(28, 0, -5),
			rotationY = 90,
			replaces = { "GatePillarS" },
		},
		{
			art = "GatePillar",
			area = "Courtyard",
			position = v(28, 0, 5),
			rotationY = 90,
			replaces = { "GatePillarN" },
		},
		{ art = "LibraryRoof", area = "Library", position = v(-56, 15, 0) },
		{
			art = "ReadingDesk",
			area = "Library",
			position = v(-59, 1, 0),
			rotationY = 90,
			replaces = { "ReadingDesk" },
		},
	}
	for i, x in { 36, 48, 60 } do
		for _, side in { "N", "S" } do
			table.insert(spots, {
				art = "LampPost",
				area = "Courtyard",
				position = v(x, 0, if side == "N" then 4 else -4),
				replaces = { `PathLantern{side}{i}Post` },
			})
		end
	end
	table.insert(
		spots,
		{ art = "LampPost", area = "HollowmereWood", position = v(96, 0, 4), replaces = { "WoodLanternAPost" } }
	)
	table.insert(
		spots,
		{ art = "LampPost", area = "HollowmereWood", position = v(116, 0, -4), replaces = { "WoodLanternBPost" } }
	)
	-- Bookshelves face into the room: the back ones look east (toward the door), the side ones across the room. They
	-- are 3 deep, so they stand a little further from the walls than the 2-deep parts they replace.
	for i, z in { -6, 0, 6 } do
		table.insert(spots, {
			art = "Bookshelf",
			area = "Library",
			position = v(-66, 1, z),
			rotationY = -90,
			replaces = { `BackShelf{i}` },
		})
	end
	for i, x in { -4, 4 } do
		for _, side in { "S", "N" } do
			table.insert(spots, {
				art = "Bookshelf",
				area = "Library",
				position = v(-56 + x, 1, if side == "S" then -8 else 8),
				rotationY = if side == "S" then 180 else 0,
				replaces = { `SideShelf{i}{side}` },
			})
		end
	end

	-- Stage 3: Hollowmere Wood and the Sunken Ruins.
	-- Trees: two kinds, alternating, each turned a different way. Templates are 20 tall (a canopy of 10); scaled to the
	-- blueprint's canopy size.
	for i, tree in TREES do
		table.insert(spots, {
			art = if i % 2 == 1 then "TreeOak" else "TreeBirch",
			area = "HollowmereWood",
			position = v(tree[1], 0, tree[2]),
			rotationY = (i * 47) % 360,
			scale = tree[3] / 10,
			replaces = { `Trunk{i}`, `Canopy{i}` },
		})
	end
	-- The Sentinel Stone faces the path that leads to it (south); its glowing rune still floats above it.
	local s = WorldBlueprint.SentinelStone
	table.insert(spots, {
		art = "SentinelStone",
		area = "HollowmereWood",
		position = v(s.x, 0, s.z),
		replaces = { "SentinelStone" },
	})
	-- The Thornling Thicket: a bramble-wrapped stump facing its path (north) and four bramble bushes.
	local t = WorldBlueprint.ThornlingThicket
	table.insert(spots, {
		art = "ThicketStump",
		area = "HollowmereWood",
		position = v(t.x, 0, t.z),
		rotationY = 180,
		replaces = { "ThicketStone" },
	})
	for i, offset in { { -4, -2 }, { 4, -2 }, { -3, -5 }, { 3, -5 } } do
		table.insert(spots, {
			art = "BrambleBush",
			area = "HollowmereWood",
			position = v(t.x + offset[1], 0, t.z + offset[2]),
			rotationY = i * 90,
			replaces = { `ThicketBush{i}` },
		})
	end
	-- Glowing mushrooms dotted around the wood (decoration only, off the paths).
	for i, spot in { { 86, -9 }, { 102, 20 }, { 120, -22 }, { 132, 6 }, { 96, 26 }, { 140, -30 } } do
		table.insert(spots, {
			art = "Mushrooms",
			area = "HollowmereWood",
			position = v(spot[1], 0, spot[2]),
			rotationY = i * 61,
			scale = 1 + (i % 3) * 0.2,
		})
	end
	-- Ruins: tall broken columns (9 tall) and short stumps (4 tall), scaled to each pillar's height.
	for i, pillar in RUIN_PILLARS do
		local h = pillar[2]
		local tall = h >= 7
		table.insert(spots, {
			art = if tall then "RuinColumn" else "RuinStump",
			area = "SunkenRuins",
			position = ruinPillarAt(pillar[1]),
			rotationY = pillar[1],
			scale = h / (if tall then 9 else 4),
			replaces = { `Pillar{i}` },
		})
	end
	table.insert(spots, {
		art = "FallenColumn",
		area = "SunkenRuins",
		position = v(RUINS_X + 4, 0, -7),
		rotationY = 30,
		replaces = { "FallenPillar" },
	})
	-- The carved slab, turned so its runes face the way in (west); the glowing strip and its light stay.
	table.insert(spots, {
		art = "CarvedSlab",
		area = "SunkenRuins",
		position = v(RUINS_X + 6, 0, 4),
		rotationY = 120,
		replaces = { "CarvingSlab" },
	})

	-- Stage 4: the characters. A generated figure stands where each one's robe was, facing the same way; the invisible
	-- Root keeps the talk prompt, the name tag and the collision.
	for _, spot in NPCS do
		table.insert(spots, {
			art = WorldBlueprint.NpcArt[spot.id],
			area = `Npc_{spot.id}`,
			position = spot.position,
			rotationY = spot.facing + 180, -- a template looks along -Z; turn it to face `facing`
			replaces = { "Robe", "Head", "HatBrim", "HatTop" },
		})
	end

	-- A25: each school hall's roof (the library's, a little smaller), its signature piece and two things by the door.
	-- `at` is in the hall's own frame (see hallPoint).
	local signatures = {
		Ember = { art = "EmberChimney", at = { 6, 17, 6 }, door = "EmberBrazier", doorY = 0 },
		Glacier = { art = "GlacierSpire", at = { 0, 20, 0 }, door = "FrostCrystals", doorY = 0 },
		Tempest = { art = "TempestSpire", at = { 11, 0, 11 }, door = "RuneStone", doorY = 2.5 }, -- a corner tower
	}
	local half = WorldBlueprint.HallSize / 2
	for _, h in SCHOOL_HALLS do
		local area = `{h.school}Hall`
		local signature = signatures[h.school]
		table.insert(spots, {
			art = "LibraryRoof",
			area = area,
			position = WorldBlueprint.hallPoint(h, 0, WorldBlueprint.HallHeight + 1, 0),
			rotationY = h.yaw,
			scale = 0.9,
		})
		-- P5: a hall without generated art yet (Verdant) gets only the roof.
		if signature then
			local at = signature.at
			table.insert(spots, {
				art = signature.art,
				area = area,
				position = WorldBlueprint.hallPoint(h, at[1], at[2], at[3]),
				rotationY = h.yaw,
			})
			for i, x in { -5, 5 } do
				table.insert(spots, {
					art = signature.door,
					area = area,
					position = WorldBlueprint.hallPoint(h, x, signature.doorY, -half - 2.5),
					rotationY = h.yaw + i * 90,
				})
			end
		end
	end
	return spots
end

local function deepFreeze(t: any): any
	for _, value in t do
		if type(value) == "table" and not table.isfrozen(value) then
			deepFreeze(value)
		end
	end
	return table.freeze(t)
end

local areas: { Area } = {
	{ name = "Courtyard", pieces = courtyard() },
	{ name = "Library", pieces = library() },
	{ name = "HollowmereWood", pieces = wood() },
	{ name = "SunkenRuins", pieces = ruins() },
	{ name = "Zones", pieces = zones() },
}
for _, spot in NPCS do
	table.insert(areas, { name = `Npc_{spot.id}`, pieces = npc(spot) })
end
for _, h in SCHOOL_HALLS do
	table.insert(areas, { name = `{h.school}Hall`, pieces = hall(h) })
end

WorldBlueprint.SchoolHalls = deepFreeze(SCHOOL_HALLS)
-- P6: schools whose hall waits for world work (combat-only phase); they can still be chosen on the school screen.
WorldBlueprint.HallsPending = table.freeze({ "Zephyr" })
WorldBlueprint.Zones = deepFreeze(ZONES)
WorldBlueprint.Npcs = deepFreeze(NPCS)
WorldBlueprint.Areas = deepFreeze(areas)
WorldBlueprint.Terrain = deepFreeze(terrain())
WorldBlueprint.Art = deepFreeze(artSpots())

return table.freeze(WorldBlueprint)
