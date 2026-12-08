--!strict
local ArenaBlueprint = require("../src/shared/Art/ArenaBlueprint")
local ArenaLayout = require("../src/shared/Art/ArenaLayout")
local AssetRegistry = require("../src/shared/Art/AssetRegistry")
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

-- Half extents of a box turned `rotationY` degrees around +Y, as an axis-aligned box.
local function turned(hx: number, hz: number, rotationY: number?): (number, number)
	local a = math.rad(rotationY or 0)
	local c, s = math.abs(math.cos(a)), math.abs(math.sin(a))
	return c * hx + s * hz, s * hx + c * hz
end

-- Axis-aligned box of a piece in world studs (turned blocks: the box around the turned block).
local function box(piece: Piece): (Vec, Vec)
	local p = piece.position
	local hx, hy, hz
	if piece.shape == "Cylinder" then
		hx, hy, hz = piece.radius :: number, (piece.height :: number) / 2, piece.radius :: number
	else
		local s = piece.size :: Vec
		hx, hy, hz = s.x / 2, s.y / 2, s.z / 2
		if piece.shape == "Block" then
			hx, hz = turned(hx, hz, piece.rotationY)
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
			T.equal(starts, 4, "four battle start points in the world (P9: the two boss start points)")
			T.truthy(
				encounters.hollow_sentinel
					and encounters.thornling_thicket
					and encounters.hollow_sentinel_boss
					and encounters.stormbound_colossus,
				"one per encounter"
			)
			local altar = WorldBlueprint.HollowAltar
			T.truthy(
				inside({ x = altar.x, y = 2, z = altar.z }, zoneById("hollowmere_wood") :: any),
				"the Hollow Altar is in Hollowmere Wood"
			)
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

	-- Horizontal footprint of a terrain fill, and the height of its top.
	local function fillBox(fill: WorldBlueprint.TerrainFill): (Vec, Vec, number)
		local p = fill.position
		local hx, hy, hz
		if fill.shape == "Block" then
			local s = fill.size :: Vec
			hx, hy, hz = s.x / 2, s.y / 2, s.z / 2
			hx, hz = turned(hx, hz, fill.rotationY)
		elseif fill.shape == "Ball" then
			local r = fill.radius :: number
			hx, hy, hz = r, r, r
		else
			local r = fill.radius :: number
			hx, hy, hz = r, (fill.height :: number) / 2, r
		end
		return { x = p.x - hx, y = 0, z = p.z - hz }, { x = p.x + hx, y = 1, z = p.z + hz }, p.y + hy
	end

	T.test("A24: terrain fills are well formed and colored from the palette", function()
		local materials = {}
		for _, name in WorldBlueprint.TerrainMaterials do
			materials[name] = true
		end
		T.truthy(#WorldBlueprint.Terrain > 0, "the world has terrain")
		local names = {}
		for _, fill in WorldBlueprint.Terrain do
			T.truthy(not names[fill.name], `{fill.name} is unique`)
			names[fill.name] = true
			T.truthy(materials[fill.material], `{fill.name} material {fill.material} is allowed`)
			if fill.shape == "Block" then
				local s = fill.size
				T.truthy(s ~= nil and s.x > 0 and s.y > 0 and s.z > 0, `{fill.name} has a size`)
			elseif fill.shape == "Ball" then
				T.truthy((fill.radius or 0) > 0, `{fill.name} has a radius`)
			else
				T.equal(fill.shape, "Cylinder", `{fill.name} shape`)
				T.truthy((fill.radius or 0) > 0 and (fill.height or 0) > 0, `{fill.name} has radius and height`)
			end
		end
		local ground = WorldBlueprint.Terrain[1]
		local _, _, top = fillBox(ground)
		T.equal(top, WorldBlueprint.TerrainTop, "the ground fill stops at TerrainTop")
		T.equal(top + WorldBlueprint.TerrainLift, 0, "so the ground shows level with the old baseplate")
		for material, name in WorldBlueprint.TerrainColors do
			T.truthy(materials[material], `{material} is a terrain material`)
			T.truthy(Palette.Hex[name] ~= nil, `{material} color {name} is in the palette`)
		end
		T.truthy(Palette.Hex[WorldBlueprint.WaterColor] ~= nil, "water color is in the palette")
	end)

	T.test("A24: hills stay off the zones, paths, spawn and arena; the bridge crosses the stream", function()
		local routes = {
			{ { x = -44, y = 0, z = -2 }, { x = -26, y = 1, z = 2 } },
			{ { x = 26, y = 0, z = -2 }, { x = 172, y = 1, z = 2 } },
			{ { x = 110, y = 0, z = 3 }, { x = 114, y = 1, z = 21 } },
			{ { x = 108, y = 0, z = -21 }, { x = 112, y = 1, z = -3 } },
		}
		local spawn = WorldBlueprint.Spawn
		local o, r = ArenaBlueprint.Origin, ArenaLayout.FloorRadius + 1
		local keepClear = {
			{
				"the spawn",
				{ x = spawn.x - spawn.size, y = 0, z = spawn.z - spawn.size },
				{
					x = spawn.x + spawn.size,
					y = 1,
					z = spawn.z + spawn.size,
				},
			},
			{ "the arena", { x = o.x - r, y = 0, z = o.z - r }, { x = o.x + r, y = 1, z = o.z + r } },
		}
		for i, route in routes do
			table.insert(keepClear, { `route {i}`, route[1], route[2] })
		end
		for _, zone in WorldBlueprint.Zones do
			local c, s = zone.center, zone.size
			table.insert(keepClear, {
				zone.id,
				{ x = c.x - s.x / 2, y = 0, z = c.z - s.z / 2 },
				{ x = c.x + s.x / 2, y = 1, z = c.z + s.z / 2 },
			})
		end
		-- The school halls (A25), with room for their walks and door decorations.
		for _, h in WorldBlueprint.SchoolHalls do
			local reach = WorldBlueprint.HallSize * 0.75 + 4
			table.insert(keepClear, {
				h.name,
				{ x = h.center.x - reach, y = 0, z = h.center.z - reach },
				{ x = h.center.x + reach, y = 1, z = h.center.z + reach },
			})
		end
		local bridge
		for _, entry in allPieces() do
			if entry.piece.name == "Bridge" then
				bridge = entry.piece
			end
		end
		T.truthy(bridge ~= nil and bridge.collide, "there is a solid bridge")
		local bLo, bHi = box(bridge :: Piece)
		local raised, water = 0, 0
		for _, fill in WorldBlueprint.Terrain do
			local lo, hi, top = fillBox(fill)
			if top > WorldBlueprint.TerrainTop + 0.01 and fill.material ~= "Air" and fill.material ~= "Water" then
				raised += 1
				for _, area in keepClear do
					T.truthy(not overlaps(lo, hi, area[2], area[3]), `{fill.name} keeps {area[1]} clear`)
				end
			end
			if fill.material == "Water" or fill.material == "Air" then
				-- Water is below the ground; where it crosses a route, the bridge spans it.
				T.truthy(fill.material == "Air" or top < 0, `{fill.name} is below the ground`)
				for i, route in routes do
					if overlaps(lo, hi, route[1], route[2]) then
						water += 1
						T.truthy(bLo.x <= lo.x and bHi.x >= hi.x, `the bridge spans {fill.name} on route {i}`)
						T.truthy(bLo.z <= route[1].z and bHi.z >= route[2].z, `the bridge is as wide as route {i}`)
					end
				end
			end
		end
		T.truthy(raised > 0, "there are hills")
		T.truthy(water > 0, "the path crosses the stream")
	end)

	T.test("A24: generated art is registered and replaces parts that exist", function()
		local areas: { [string]: { [string]: Piece } } = {}
		for _, area in WorldBlueprint.Areas do
			local byName = {}
			for _, piece in area.pieces do
				byName[piece.name] = piece
			end
			areas[area.name] = byName
		end
		local replaced: { [string]: boolean } = {}
		local o, r = ArenaBlueprint.Origin, ArenaLayout.FloorRadius + 1
		for _, spot in WorldBlueprint.Art do
			local label = `{spot.area}.{spot.art}`
			local entry = AssetRegistry.get(`World{spot.art}`)
			T.truthy(entry ~= nil, `{label} has an AssetRegistry entry`)
			T.equal(entry and entry.path, `ServerStorage/WorldArt/{spot.art}`, `{label} template path`)
			T.truthy(areas[spot.area] ~= nil, `{label} area exists`)
			T.truthy(spot.position.y >= 0, `{label} is not below the ground`)
			T.truthy(spot.scale == nil or (spot.scale > 0.2 and spot.scale < 5), `{label} scale is sensible`)
			local dx, dz = spot.position.x - o.x, spot.position.z - o.z
			T.truthy(math.sqrt(dx * dx + dz * dz) > r, `{label} stays off the arena`)
			for _, name in spot.replaces or {} do
				local key = `{spot.area}.{name}`
				T.truthy(areas[spot.area] and areas[spot.area][name] ~= nil, `{label} replaces {key}, which exists`)
				T.truthy(not replaced[key], `{key} is replaced once`)
				replaced[key] = true
			end
		end
	end)

	T.test("A25: one walk-in hall per school, door open and facing the courtyard", function()
		local byArea: { [string]: { Piece } } = {}
		for _, area in WorldBlueprint.Areas do
			byArea[area.name] = area.pieces
		end
		-- Is a world point inside a (possibly turned) block piece?
		local function contains(piece: Piece, point: Vec): boolean
			if piece.shape ~= "Block" then
				return false
			end
			local p, s = piece.position, piece.size :: Vec
			local a = math.rad(piece.rotationY or 0)
			local dx, dz = point.x - p.x, point.z - p.z
			-- Back into the piece's own frame (inverse of the yaw used by hallPoint and the builder).
			local lx = dx * math.cos(a) - dz * math.sin(a)
			local lz = dx * math.sin(a) + dz * math.cos(a)
			return math.abs(lx) <= s.x / 2 and math.abs(point.y - p.y) <= s.y / 2 and math.abs(lz) <= s.z / 2
		end
		local seen = {}
		local half = WorldBlueprint.HallSize / 2
		for _, h in WorldBlueprint.SchoolHalls do
			T.truthy(Palette.Schools[h.school] ~= nil, `{h.name} is for a real school`)
			T.truthy(not seen[h.school], `{h.school} has one hall`)
			seen[h.school] = true
			local pieces = byArea[`{h.school}Hall`]
			T.truthy(pieces ~= nil and #pieces > 0, `{h.name} is built`)
			-- The doorway, just outside it and the middle of the room are open.
			for _, at in { { 0, -half + 0.5 }, { 0, -half - 1 }, { 0, 0 } } do
				local point = WorldBlueprint.hallPoint(h, at[1], 3, at[2])
				for _, piece in pieces or {} do
					if piece.collide then
						T.truthy(not contains(piece, point), `{h.name}: {piece.name} doesn't block ({at[1]}, {at[2]})`)
					end
				end
			end
			-- A wall really is there beside the door (so `contains` and hallPoint agree).
			local beside = WorldBlueprint.hallPoint(h, half - 2, 3, -half + 0.5)
			local walled = false
			for _, piece in pieces or {} do
				walled = walled or (piece.collide and contains(piece, beside))
			end
			T.truthy(walled, `{h.name} has a front wall beside the door`)
			-- The door faces the courtyard: stepping out of it gets closer to the spawn.
			local middle = WorldBlueprint.hallPoint(h, 0, 0, 0)
			local outside = WorldBlueprint.hallPoint(h, 0, 0, -half - 4)
			T.truthy(outside.x ^ 2 + outside.z ^ 2 < middle.x ^ 2 + middle.z ^ 2, `{h.name}'s door faces the courtyard`)
		end
		for school in Palette.Schools do
			-- P6: Zephyr's hall waits for world work (combat-only phase); WorldBlueprint.HallsPending lists it.
			T.truthy(seen[school] or table.find(WorldBlueprint.HallsPending, school) ~= nil, `{school} has a hall`)
		end
	end)

	T.test("A30: no grass terrain under a floor (its blades would grow through)", function()
		local top = WorldBlueprint.TerrainTop
		-- The material showing at (x, z): the last ground-layer block covering it (blocks turned by their rotationY).
		local function groundAt(x: number, z: number): string?
			local found = nil
			for _, fill in WorldBlueprint.Terrain do
				local p, s = fill.position, fill.size
				if fill.shape == "Block" and s and math.abs(p.y + s.y / 2 - top) < 0.01 then
					local a = math.rad(fill.rotationY or 0)
					local dx, dz = x - p.x, z - p.z
					local lx = dx * math.cos(a) - dz * math.sin(a)
					local lz = dx * math.sin(a) + dz * math.cos(a)
					if math.abs(lx) <= s.x / 2 and math.abs(lz) <= s.z / 2 then
						found = fill.material
					end
				end
			end
			return found
		end
		local grassy = { Grass = true, LeafyGrass = true }
		local function check(label: string, x: number, z: number, rx: number, rz: number, yaw: number?)
			local a = math.rad(yaw or 0)
			for _, at in
				{
					{ 0, 0 },
					{ 1, 0 },
					{ -1, 0 },
					{ 0, 1 },
					{ 0, -1 },
					{ 0.7, 0.7 },
					{ -0.7, 0.7 },
					{ 0.7, -0.7 },
					{ -0.7, -0.7 },
				}
			do
				local lx, lz = at[1] * rx, at[2] * rz
				local wx = x + lx * math.cos(a) + lz * math.sin(a)
				local wz = z - lx * math.sin(a) + lz * math.cos(a)
				local material = groundAt(wx, wz)
				T.truthy(material ~= nil and not grassy[material], `{label} at ({wx}, {wz}) has {material} under it`)
			end
		end
		local arena = ArenaBlueprint.Origin
		local rim = ArenaLayout.FloorRadius + 1
		check("arena floor", arena.x, arena.z, rim, rim)
		local floors = 0
		for _, entry in allPieces() do
			local piece = entry.piece
			if piece.collide and (piece.name == "Floor" or piece.name == "Plaza") and piece.position.y < 1.5 then
				floors += 1
				local min, max = box(piece)
				if piece.shape == "Cylinder" then
					local r = piece.radius :: number
					check(`{entry.area} {piece.name}`, piece.position.x, piece.position.z, r, r)
				else
					local s = piece.size :: Vec
					check(
						`{entry.area} {piece.name}`,
						piece.position.x,
						piece.position.z,
						s.x / 2,
						s.z / 2,
						piece.rotationY
					)
				end
				T.truthy(max.x > min.x, "floor has a size")
			end
		end
		T.truthy(floors >= 6, `found the floors ({floors}): plaza, library, three halls, ruins`)
	end)
end
