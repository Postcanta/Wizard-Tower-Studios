--!strict
-- P12: the dueling circles in the world, as data. Owner: A. Each circle holds one battle at a time; anyone nearby
-- sees it, and a player who walks into it joins while a seal on the players' side is free. The server reads the
-- positions here to place battles and notice players walking in; each client lays its own markers and art for every
-- circle from the same numbers (CircleView, ArenaView), so nothing here needs Studio parts. The Battle Gate's circle
-- is the arena built in A10 (its Center: ArenaBlueprint.Origin). North Wood stands in the open ground north of
-- Hollowmere Wood; south of the wood the ground is hilly, so the third is south of the academy, past the Tempest hall
-- (both checked in Studio: terrain flat within 24 studs and under the battle camera, clear of trees and halls).
--
-- `yaw`: degrees the circle is turned about +Y from the arena's layout (ArenaLayout: players at -Z, enemies at +Z).
-- 180 puts the enemies on the -Z side. North Wood faces the trees, so its battle camera stands in the open.

local ArenaBlueprint = require("./ArenaBlueprint")
local ArenaLayout = require("./ArenaLayout")

export type Vec = { x: number, y: number, z: number }
export type Circle = { id: string, name: string, center: Vec, yaw: number }

local DuelCircles = {}

DuelCircles.All = table.freeze({
	table.freeze({
		id = "Arena",
		name = "Battle Gate Circle",
		center = ArenaBlueprint.Origin,
		yaw = 0,
	}),
	table.freeze({
		id = "WoodNorth",
		name = "North Wood Circle",
		center = table.freeze({ x = 88, y = 0, z = 66 }),
		yaw = 180,
	}),
	table.freeze({
		id = "AcademySouth",
		name = "Academy South Circle",
		center = table.freeze({ x = 20, y = 0, z = -82 }),
		yaw = 0,
	}),
}) :: { Circle }

local byId: { [string]: Circle } = {}
for _, circle in DuelCircles.All do
	byId[circle.id] = circle
end
DuelCircles.ById = table.freeze(byId)

-- Walking closer than this to a circle's center (across the ground) means stepping into it: the seals' ring plus a
-- seal (P12, chosen so the start stones and the Battle Gate stay outside it).
DuelCircles.JoinRadius = ArenaLayout.SealRingRadius + ArenaLayout.SealRadius
-- Players this close see the battle (its figures, glyphs and spells); they stop seeing it past LeaveRadius.
DuelCircles.SpectateRadius = 110
DuelCircles.SpectateLeaveRadius = 140
-- How high above the center a joiner may be (a player on a roof or a bridge above isn't walking in).
DuelCircles.JoinHeight = 12

-- A point given relative to the circle (ArenaLayout axes) in the world.
function DuelCircles.toWorld(circle: Circle, offset: Vec): Vec
	local a = math.rad(circle.yaw)
	local c, s = math.cos(a), math.sin(a)
	return {
		x = circle.center.x + offset.x * c + offset.z * s,
		y = circle.center.y + offset.y,
		z = circle.center.z - offset.x * s + offset.z * c,
	}
end

-- Where a seal's center is in the world (nil for a seal that doesn't exist).
function DuelCircles.sealPosition(circle: Circle, team: string, slot: number): Vec?
	for _, seal in ArenaLayout.Seals do
		if seal.team == team and seal.slot == slot then
			return DuelCircles.toWorld(circle, seal.position)
		end
	end
	return nil
end

-- Ground distance from the circle's center, and height above it.
function DuelCircles.offset(circle: Circle, at: Vec): (number, number)
	local dx, dz = at.x - circle.center.x, at.z - circle.center.z
	return math.sqrt(dx * dx + dz * dz), at.y - circle.center.y
end

function DuelCircles.inside(circle: Circle, at: Vec): boolean
	local across, up = DuelCircles.offset(circle, at)
	return across <= DuelCircles.JoinRadius and up > -4 and up <= DuelCircles.JoinHeight
end

-- The circles nearest `at` first.
function DuelCircles.nearest(at: Vec): { Circle }
	local list = table.clone(DuelCircles.All)
	table.sort(list, function(a, b)
		local da = DuelCircles.offset(a, at)
		local db = DuelCircles.offset(b, at)
		return da < db
	end)
	return list
end

-- Where a player who leaves a battle should stand: where they were, unless that is inside the circle (they walked
-- in), then just outside it on the same side, so they don't walk straight into the next battle there.
function DuelCircles.returnPoint(circle: Circle, at: Vec): Vec
	local across = DuelCircles.offset(circle, at)
	if across > DuelCircles.JoinRadius + 1 then
		return at
	end
	local dx, dz = at.x - circle.center.x, at.z - circle.center.z
	if across < 0.5 then
		-- Dead center: out on the players' side.
		local back = DuelCircles.toWorld(circle, { x = 0, y = 0, z = -1 })
		dx, dz, across = back.x - circle.center.x, back.z - circle.center.z, 1
	end
	local r = DuelCircles.JoinRadius + 5
	return { x = circle.center.x + dx / across * r, y = at.y, z = circle.center.z + dz / across * r }
end

return table.freeze(DuelCircles)
