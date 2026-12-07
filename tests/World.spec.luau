--!strict
local ArenaBlueprint = require("../src/shared/Art/ArenaBlueprint")
local ArenaLayout = require("../src/shared/Art/ArenaLayout")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local Palette = require("../src/shared/Art/Palette")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local QuestConfig = require("@game/ReplicatedStorage/Shared/Progression/QuestConfig")
local WorldBlueprint = require("../src/shared/Art/WorldBlueprint")

type Piece = WorldBlueprint.Piece
type Vec = { x: number, y: number, z: number }

local function allPieces(): { { area: string, piece: Piece } }
	local list = {}
	for _, area in WorldBlueprint.Areas do
		for _, piece in area.pieces do
			table.insert(list, { area = area.name, piece = piece })
		end
	end
	return list
end

-- Axis-aligned box of a piece in world studs (rotated blocks use their larger horizontal side both ways).
local function box(piece: Piece): (Vec, Vec)
	local p = piece.position
	local hx, hy, hz
	if piece.shape == "Cylinder" then
		hx, hy, hz = piece.radius :: number, (piece.height :: number) / 2, piece.radius :: number
	else
		local s = piece.size :: Vec
		hx, hy, hz = s.x / 2, s.y / 2, s.z / 2
		if piece.rotationY and piece.rotationY % 180 ~= 0 then
			local m = math.max(hx, hz)
			hx, hz = m, m
		end
	end
	return { x = p.x - hx, y = p.y - hy, z = p.z - hz }, { x = p.x + hx, y = p.y + hy, z = p.z + hz }
end

local function overlaps(aMin: Vec, aMax: Vec, bMin: Vec, bMax: Vec): boolean
	return aMin.x < bMax.x
		and bMin.x < aMax.x
		and aMin.y < bMax.y
		and bMin.y < aMax.y
		and aMin.z < bMax.z
		and bMin.z < aMax.z
end

local function inside(point: Vec, zone: WorldBlueprint.Zone): boolean
	local c, s = zone.center, zone.size
	return math.abs(point.x - c.x) <= s.x / 2
		and math.abs(point.y - c.y) <= s.y / 2
		and math.abs(point.z - c.z) <= s.z / 2
end

local function zoneById(id: string): WorldBlueprint.Zone?
	for _, zone in WorldBlueprint.Zones do
		if zone.id == id then
			return zone
		end
	end
	return nil
end

return function(T)
	T.test("A20: world pieces are well formed and inside the budget", function()
		local materials = {}
		for _, name in WorldBlueprint.Materials do
			materials[name] = true
		end
		local parts, lights = 0, 0
		for _, area in WorldBlueprint.Areas do
			local names = {}
			for _, piece in area.pieces do
				local label = `{area.name}.{piece.name}`
				parts += 1
				T.truthy(not names[piece.name], `{label} name is unique in its area`)
				names[piece.name] = true
				T.truthy(Palette.Hex[piece.color] ~= nil, `{label} color {piece.color} is in the palette`)
				T.truthy(materials[piece.material], `{label} material {piece.material} is allowed`)
				if piece.shape == "Cylinder" then
					T.truthy((piece.radius or 0) > 0 and (piece.height or 0) > 0, `{label} has radius and height`)
				else
					local size = piece.size
					T.truthy(size ~= nil and size.x > 0 and size.y > 0 and size.z > 0, `{label} has a size`)
				end
				if piece.light then
					lights += 1
					T.truthy(Palette.Hex[piece.light.color] ~= nil, `{label} light color is in the palette`)
				end
				local low = box(piece)
				T.truthy(low.y >= -0.01, `{label} is not below the baseplate`)
			end
		end
		T.truthy(parts <= WorldBlueprint.Budget.MaxParts, `{parts} parts within budget`)
		T.truthy(lights <= WorldBlueprint.Budget.MaxLights, `{lights} lights within budget`)
	end)

	T.test("A20: every quest character stands in the world once, in their own zone, with a talk prompt", function()
		local found: { [string]: number } = {}
		for _, entry in allPieces() do
			local piece = entry.piece
			if piece.prompt and piece.prompt.tag == ProgressTypes.World.NpcTag then
				local id = piece.promptAttributes and piece.promptAttributes[ProgressTypes.World.NpcAttribute]
				T.truthy(id ~= nil, `{entry.area} prompt has a NpcId`)
				local npc = QuestConfig.npc(id :: string)
				T.truthy(npc ~= nil, `{id} is a quest character`)
				found[id :: string] = (found[id :: string] or 0) + 1
				local zone = npc and zoneById(npc.zone)
				T.truthy(zone ~= nil and inside(piece.position, zone :: any), `{id} stands in {npc and npc.zone}`)
				T.truthy(piece.prompt.distance >= 8, `{id} can be reached from a few steps away`)
				T.equal(piece.prompt.objectText, npc and npc.displayName, `{id} prompt shows their name`)
			end
		end
		for _, npc in QuestConfig.Npcs do
			T.equal(found[npc.id], 1, `{npc.id} placed once`)
		end
	end)

	T.test("A20: every quest zone exists once, tagged, and zones don't overlap each other or the arena", function()
		local tagged: { [string]: number } = {}
		for _, entry in allPieces() do
			local piece = entry.piece
			if piece.tags and table.find(piece.tags, ProgressTypes.World.ZoneTag) then
				local id = piece.attributes and piece.attributes[ProgressTypes.World.ZoneAttribute]
				T.truthy(type(id) == "string", `{piece.name} has a ZoneId`)
				tagged[id :: string] = (tagged[id :: string] or 0) + 1
				T.truthy(not piece.collide and piece.transparency == 1, `{piece.name} is invisible and walk-through`)
			end
		end
		for _, id in QuestConfig.Zones do
			T.equal(tagged[id], 1, `{id} zone built once`)
		end
		-- Every place a quest sends you to has a zone (Visit steps).
		for _, quest in QuestConfig.Quests do
			for _, step in quest.steps do
				local s = step :: any
				if s.kind == "Visit" then
					T.truthy(zoneById(s.zone) ~= nil, `{quest.id} visits a built zone`)
				end
			end
		end
		local zones = WorldBlueprint.Zones
		for i, a in zones do
			local aMin = { x = a.center.x - a.size.x / 2, y = 0, z = a.center.z - a.size.z / 2 }
			local aMax = { x = a.center.x + a.size.x / 2, y = 1, z = a.center.z + a.size.z / 2 }
			for j = i + 1, #zones do
				local b = zones[j]
				local bMin = { x = b.center.x - b.size.x / 2, y = 0, z = b.center.z - b.size.z / 2 }
				local bMax = { x = b.center.x + b.size.x / 2, y = 1, z = b.center.z + b.size.z / 2 }
				T.truthy(not overlaps(aMin, aMax, bMin, bMax), `{a.id} and {b.id} don't overlap`)
			end
			-- Keep zones off the arena, so a battle doesn't count as visiting a place.
			local o, r = ArenaBlueprint.Origin, ArenaLayout.FloorRadius + 1
			local arenaMin = { x = o.x - r, y = 0, z = o.z - r }
			local arenaMax = { x = o.x + r, y = 1, z = o.z + r }
			T.truthy(not overlaps(aMin, aMax, arenaMin, arenaMax), `{a.id} is clear of the arena`)
		end
		local spawn = WorldBlueprint.Spawn
		local courtyard = zoneById("academy_courtyard") :: WorldBlueprint.Zone
		T.truthy(inside({ x = spawn.x, y = 3, z = spawn.z }, courtyard), "players spawn in the courtyard")
	end)

	T.test(
		"A20, G24: nothing solid on the spawn, the arena or the paths; the wood's two stones start battles",
		function()
			local spawn = WorldBlueprint.Spawn
			local half = spawn.size / 2 + 1
			local spawnMin = { x = spawn.x - half, y = 0.5, z = spawn.z - half }
			local spawnMax = { x = spawn.x + half, y = 8, z = spawn.z + half }
			local o, r = ArenaBlueprint.Origin, ArenaLayout.FloorRadius + 1
			local arenaMin = { x = o.x - r, y = -1, z = o.z - r }
			local arenaMax = { x = o.x + r, y = 30, z = o.z + r }
			-- The walking routes: courtyard -> library, courtyard -> gate -> wood -> stream -> ruins, and to the stone.
			local routes = {
				{ { x = -44, y = 1, z = -2 }, { x = -26, y = 6, z = 2 } },
				{ { x = 26, y = 1, z = -2 }, { x = 172, y = 6, z = 2 } },
				{ { x = 110, y = 1, z = 3 }, { x = 114, y = 6, z = 21 } },
				{ { x = 108, y = 1, z = -21 }, { x = 112, y = 6, z = -3 } },
			}
			local starts, encounters = 0, {}
			for _, entry in allPieces() do
				local piece = entry.piece
				local label = `{entry.area}.{piece.name}`
				local lo, hi = box(piece)
				if piece.collide then
					T.truthy(not overlaps(lo, hi, spawnMin, spawnMax), `{label} keeps the spawn clear`)
					for i, route in routes do
						T.truthy(not overlaps(lo, hi, route[1], route[2]), `{label} keeps route {i} clear`)
					end
				end
				T.truthy(not overlaps(lo, hi, arenaMin, arenaMax), `{label} stays off the arena`)
				if piece.prompt and piece.prompt.tag == ArenaBlueprint.StartTag then
					starts += 1
					T.truthy(piece.position.x > 68, `{label} is in the wood`)
					local attributes = piece.promptAttributes or {}
					local encounterId = attributes[ArenaBlueprint.EncounterAttribute] or BattleRules.DefaultEncounter
					T.truthy(BattleRules.Encounters[encounterId], `{label} starts a known encounter`)
					encounters[encounterId] = true
				end
			end
			T.equal(starts, 2, "two battle start points in the world")
			T.truthy(encounters.hollow_sentinel and encounters.thornling_thicket, "one per encounter")
			local stone = WorldBlueprint.SentinelStone
			T.truthy(
				inside({ x = stone.x, y = 2, z = stone.z }, zoneById("hollowmere_wood") :: any),
				"the Sentinel Stone is in Hollowmere Wood"
			)
			local thicket = WorldBlueprint.ThornlingThicket
			T.truthy(
				inside({ x = thicket.x, y = 2, z = thicket.z }, zoneById("hollowmere_wood") :: any),
				"the Thornling Thicket is in Hollowmere Wood"
			)
		end
	)
end
