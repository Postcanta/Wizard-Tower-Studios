--!strict
-- The prototype arena and placeholder enemy as plain data (A10). Owner: A.
-- Built from ArenaLayout so the daises always sit under the battle slots. Studio-owned parts are made from this
-- by tools/studio (see docs/ARENA.md); the game code only reads the named markers.
--
-- Positions are in studs relative to the arena's Center marker (the top of the floor), +Z toward the enemy.
-- Cylinders are flat discs: `radius` across, `height` up.

local ArenaLayout = require("./ArenaLayout")

export type Vec = { x: number, y: number, z: number }
export type Light = { color: string, range: number, brightness: number }
export type Prompt = { actionText: string, objectText: string, holdSeconds: number, distance: number, tag: string }
export type Piece = {
	name: string,
	shape: "Block" | "Cylinder" | "Ball",
	size: Vec?, -- Block and Ball
	radius: number?, -- Cylinder
	height: number?, -- Cylinder
	position: Vec, -- center of the part
	color: string, -- Palette name
	material: string, -- Enum.Material name
	transparency: number?,
	collide: boolean,
	light: Light?,
	prompt: Prompt?,
	attributes: { [string]: string | number }?,
}

local ArenaBlueprint = {}

-- Where the arena's Center sits in the Wizards place: ahead of the spawn, floor resting on the baseplate.
ArenaBlueprint.Origin = table.freeze({ x = 0, y = 1, z = 80 })

-- Performance budget (docs/ARENA.md). Tests keep the blueprint inside it.
ArenaBlueprint.Budget = table.freeze({
	MaxArenaParts = 60,
	MaxArenaLights = 12,
	MaxEnemyParts = 15,
})

ArenaBlueprint.Materials = table.freeze({ "Slate", "Cobblestone", "Neon", "SmoothPlastic", "Wood", "Grass" })

ArenaBlueprint.StartTag = "ArcaneBattleStart" -- read by src/server/CombatServer.server.luau
-- On a start point's prompt: which BattleRules.Encounters fight it starts (G24). None: BattleRules.DefaultEncounter.
ArenaBlueprint.EncounterAttribute = "EncounterId"

local DAIS_RADIUS = 3
local DAIS_HEIGHT = 1
local PILLAR_RING = 27
-- Pillar angles in degrees from +Z (the enemy side). None behind the players, so the battle camera sees past them.
local PILLAR_ANGLES = { 30, -30, 75, -75, 120, -120 }
local LANTERN_COLORS = { "Ember", "Glacier", "Tempest", "Gold" }
local GATE_POSITION = { x = -18, z = -18 } -- off to the side, reachable from the spawn; hidden on screen in battle

ArenaBlueprint.DaisRadius = DAIS_RADIUS
ArenaBlueprint.DaisHeight = DAIS_HEIGHT
ArenaBlueprint.GatePosition = table.freeze(GATE_POSITION)

local function v(x: number, y: number, z: number): Vec
	return { x = x, y = y, z = z }
end

-- Slot marker names, also used by the client to find where a participant stands.
function ArenaBlueprint.slotMarkerName(team: string, slot: number): string
	return `Slot_{team}_{slot}`
end

local function buildArena(): { Piece }
	local pieces: { Piece } = {}
	local function add(piece: Piece)
		table.insert(pieces, piece)
	end

	add({
		name = "Center",
		shape = "Block",
		size = v(1, 1, 1),
		position = v(0, 0, 0),
		color = "Gold",
		material = "SmoothPlastic",
		transparency = 1,
		collide = false,
	})

	-- Floor: stone disc with a darker rim, top at y = 0.
	local floor = ArenaLayout.FloorRadius
	add({
		name = "Floor",
		shape = "Cylinder",
		radius = floor,
		height = 1,
		position = v(0, -0.5, 0),
		color = "Slate",
		material = "Slate",
		collide = true,
	})
	add({
		name = "FloorRim",
		shape = "Cylinder",
		radius = floor + 1,
		height = 0.8,
		position = v(0, -0.6, 0),
		color = "SlateLight",
		material = "Cobblestone",
		collide = true,
	})

	-- Rune circle: a glowing ring (gold disc under a slightly smaller stone disc) with a lit core.
	local rune = ArenaLayout.RuneCircleRadius
	add({
		name = "RuneGlow",
		shape = "Cylinder",
		radius = rune,
		height = 0.1,
		position = v(0, 0.05, 0),
		color = "Gold",
		material = "Neon",
		collide = false,
	})
	add({
		name = "RuneInner",
		shape = "Cylinder",
		radius = rune - 0.6,
		height = 0.12,
		position = v(0, 0.06, 0),
		color = "Slate",
		material = "Slate",
		collide = false,
	})
	add({
		name = "RuneCore",
		shape = "Cylinder",
		radius = 1.2,
		height = 0.14,
		position = v(0, 0.07, 0),
		color = "Gold",
		material = "Neon",
		collide = false,
		light = { color = "Gold", range = 12, brightness = 1 },
	})

	-- A dais and an invisible marker for every battle slot.
	for _, slot in ArenaLayout.Slots do
		local p = slot.position
		local trim = if slot.team == "Players" then "Gold" else "Enemy"
		add({
			name = `Dais_{slot.team}_{slot.slot}`,
			shape = "Cylinder",
			radius = DAIS_RADIUS,
			height = DAIS_HEIGHT,
			position = v(p.x, DAIS_HEIGHT / 2, p.z),
			color = "SlateLight",
			material = "Slate",
			collide = true,
		})
		add({
			name = `DaisTrim_{slot.team}_{slot.slot}`,
			shape = "Cylinder",
			radius = DAIS_RADIUS + 0.3,
			height = 0.2,
			position = v(p.x, 0.1, p.z),
			color = trim,
			material = "Neon",
			collide = false,
		})
		add({
			name = ArenaBlueprint.slotMarkerName(slot.team, slot.slot),
			shape = "Block",
			size = v(1, 1, 1),
			position = v(p.x, DAIS_HEIGHT, p.z),
			color = trim,
			material = "SmoothPlastic",
			transparency = 1,
			collide = false,
			attributes = { Team = slot.team, Slot = slot.slot },
		})
	end

	-- Pillars with school-colored lanterns around the edge.
	for i, degrees in PILLAR_ANGLES do
		local angle = math.rad(degrees)
		local x = math.floor(math.sin(angle) * PILLAR_RING * 100 + 0.5) / 100
		local z = math.floor(math.cos(angle) * PILLAR_RING * 100 + 0.5) / 100
		add({
			name = `Pillar_{i}`,
			shape = "Block",
			size = v(2.5, 14, 2.5),
			position = v(x, 7, z),
			color = "Slate",
			material = "Slate",
			collide = true,
		})
		local color = LANTERN_COLORS[(i - 1) % #LANTERN_COLORS + 1]
		add({
			name = `Lantern_{i}`,
			shape = "Ball",
			size = v(1.6, 1.6, 1.6),
			position = v(x, 14.8, z),
			color = color,
			material = "Neon",
			collide = false,
			light = { color = color, range = 16, brightness = 1.2 },
		})
	end

	-- Battle Gate: the start point. Its ProximityPrompt carries the start tag.
	add({
		name = "BattleGate",
		shape = "Block",
		size = v(3, 3.5, 3),
		position = v(GATE_POSITION.x, 1.75, GATE_POSITION.z),
		color = "SlateLight",
		material = "Slate",
		collide = true,
		prompt = {
			actionText = "Start battle",
			objectText = "Battle Gate",
			holdSeconds = 0.3,
			distance = 10,
			tag = ArenaBlueprint.StartTag,
		},
	})
	add({
		name = "BattleGateCrystal",
		shape = "Block",
		size = v(1.2, 2, 1.2),
		position = v(GATE_POSITION.x, 4.6, GATE_POSITION.z),
		color = "Gold",
		material = "Neon",
		collide = false,
		light = { color = "Gold", range = 10, brightness = 1.5 },
	})

	return pieces
end

-- Hollow Sentinel placeholder: a stone-and-lantern block figure, feet at y = 0, facing -Z (toward the players).
local function buildEnemy(): { Piece }
	return {
		{
			name = "Root",
			shape = "Block",
			size = v(2, 1, 2),
			position = v(0, 0.5, 0),
			color = "Slate",
			material = "SmoothPlastic",
			transparency = 1,
			collide = false,
		},
		{
			name = "Base",
			shape = "Block",
			size = v(5, 1, 4),
			position = v(0, 0.5, 0),
			color = "Slate",
			material = "Slate",
			collide = false,
		},
		{
			name = "Body",
			shape = "Block",
			size = v(4, 5, 3),
			position = v(0, 3.5, 0),
			color = "SlateLight",
			material = "Slate",
			collide = false,
		},
		{
			name = "Head",
			shape = "Block",
			size = v(2.4, 2, 2.4),
			position = v(0, 7, 0),
			color = "Slate",
			material = "Slate",
			collide = false,
		},
		{
			name = "Eyes",
			shape = "Block",
			size = v(1.6, 0.3, 0.2),
			position = v(0, 7.2, -1.25),
			color = "Ember",
			material = "Neon",
			collide = false,
		},
		{
			name = "Lantern",
			shape = "Ball",
			size = v(1.4, 1.4, 1.4),
			position = v(0, 3.8, -1.7),
			color = "EmberGlow",
			material = "Neon",
			collide = false,
			light = { color = "EmberGlow", range = 14, brightness = 1.5 },
		},
		{
			name = "ArmLeft",
			shape = "Block",
			size = v(1.2, 4, 1.2),
			position = v(-2.7, 3.6, 0),
			color = "Slate",
			material = "Slate",
			collide = false,
		},
		{
			name = "ArmRight",
			shape = "Block",
			size = v(1.2, 4, 1.2),
			position = v(2.7, 3.6, 0),
			color = "Slate",
			material = "Slate",
			collide = false,
		},
	}
end

-- Thornling placeholder (G24): a small knot of brambles on stubby legs, glowing eyes, feet at y = 0, facing -Z.
local function buildThornling(): { Piece }
	return {
		{
			name = "Root",
			shape = "Block",
			size = v(2, 1, 2),
			position = v(0, 0.5, 0),
			color = "Bark",
			material = "SmoothPlastic",
			transparency = 1,
			collide = false,
		},
		{
			name = "LegLeft",
			shape = "Block",
			size = v(0.6, 1.4, 0.6),
			position = v(-0.7, 0.7, 0),
			color = "Bark",
			material = "Wood",
			collide = false,
		},
		{
			name = "LegRight",
			shape = "Block",
			size = v(0.6, 1.4, 0.6),
			position = v(0.7, 0.7, 0),
			color = "Bark",
			material = "Wood",
			collide = false,
		},
		{
			name = "Body",
			shape = "Ball",
			size = v(3, 3, 3),
			position = v(0, 2.8, 0),
			color = "Leaf",
			material = "Grass",
			collide = false,
		},
		{
			name = "ThornTop",
			shape = "Block",
			size = v(0.4, 1.6, 0.4),
			position = v(0, 4.6, 0),
			color = "Bark",
			material = "Wood",
			collide = false,
		},
		{
			name = "ThornLeft",
			shape = "Block",
			size = v(1.6, 0.4, 0.4),
			position = v(-1.9, 3.1, 0),
			color = "Bark",
			material = "Wood",
			collide = false,
		},
		{
			name = "ThornRight",
			shape = "Block",
			size = v(1.6, 0.4, 0.4),
			position = v(1.9, 3.1, 0),
			color = "Bark",
			material = "Wood",
			collide = false,
		},
		{
			name = "Eyes",
			shape = "Block",
			size = v(1.2, 0.25, 0.2),
			position = v(0, 3.2, -1.45),
			color = "Gold",
			material = "Neon",
			collide = false,
			light = { color = "Gold", range = 8, brightness = 1 },
		},
	}
end

ArenaBlueprint.Arena = table.freeze(buildArena())
ArenaBlueprint.Enemy = table.freeze(buildEnemy())
ArenaBlueprint.EnemyRoot = "Root"
ArenaBlueprint.Thornling = table.freeze(buildThornling()) -- same root name (G24)

return table.freeze(ArenaBlueprint)
