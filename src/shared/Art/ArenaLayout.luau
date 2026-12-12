--!strict
-- Prototype arena layout (A00). Owner: A. Positions are in studs, relative to the arena's center marker
-- (Workspace.Arena.Center in Studio), with +Z pointing from the player side toward the enemy side.
-- T10 places participants from here; A10 builds the arena around these numbers.
--
-- P10h: the dueling circle. Eight combatant seals sit on one ring, 45 degrees apart: four on the players' half and four
-- on the enemies' half, the two halves mirror images across the line through the center. Battles use the seals the
-- party limits allow today (Slots); the rest stay dim until four-player battles (P11).
-- Numbering (chosen with the camera tests: the camera films casters and hits from the stage side, +X, and on a circle
-- a fighter's neighbours stand close): P1 and E1 face each other through the center, so a duel's spells cross the
-- star. E2 takes the outer seal on the far side from E1 and E3 the inner one between them; any other order left an
-- enemy in the foreground of E1's casting shot or of a hit on E2. The ring is 16 studs across from the center (15
-- left a player at the edge of P1's casting shot on phones).
--
-- Top view (not to scale), seen from above with +Z up the page; the camera stands behind the players (bottom):
--
--              [E3]      [E1]                 <- enemy seals 3 and 1, z = +14.78
--        [E2]                  [E4]           <- enemy seals 2 and 4, z = +6.12
--                    *                        <- Center: the star, kept clear for spells (RuneCircleRadius)
--        [P3]                  [P4]           <- player seals 3 and 4, z = -6.12
--              [P1]      [P2]                 <- player seals 1 and 2, z = -14.78
--        -X                       +X (stage side)

export type Vec = { x: number, y: number, z: number }
export type Team = "Players" | "Enemies"
export type Slot = { team: Team, slot: number, position: Vec }
export type Seal = { team: Team, slot: number, position: Vec, angle: number } -- angle: degrees from +Z

local ArenaLayout = {}

ArenaLayout.FloorRadius = 30 -- walkable stone disc
ArenaLayout.RuneCircleRadius = 10 -- the star's ring, where spell effects meet: nothing stands inside it
ArenaLayout.BoundaryRadius = 40 -- invisible wall / exploration stops here during battle
ArenaLayout.SealRingRadius = 16 -- P10h: every seal's center is this far from the Center
ArenaLayout.SealRadius = 3 -- P10h: a seal's rim (the art's thorns and glow reach a little past it)
ArenaLayout.SealsPerTeam = 4 -- P10h: a symmetrical 4v4 circle

-- P10h: how many of each team's seals battles use today (BattleRules.MaxPlayers and MaxEnemies; tests keep them equal).
ArenaLayout.ActiveSeals = table.freeze({ Players = 2, Enemies = 3 })

local function round2(n: number): number
	return math.floor(n * 100 + 0.5) / 100
end

-- Where each seal number sits: its side (-1: -X, 1: +X) and whether it is of the inner pair (either side of the team's
-- middle, 22.5 degrees off its axis) or the outer pair (67.5 degrees off).
local SEATS = table.freeze({
	Players = table.freeze({ { -1, true }, { 1, true }, { -1, false }, { 1, false } }),
	Enemies = table.freeze({ { 1, true }, { -1, false }, { -1, true }, { 1, false } }),
})

local function seal(team: Team, slot: number): Seal
	local side, inner = SEATS[team][slot][1], SEATS[team][slot][2]
	local fromAxis = if inner then 22.5 else 67.5 -- degrees from the team's own axis (-Z for players, +Z for enemies)
	local a = math.rad(fromAxis)
	local r = ArenaLayout.SealRingRadius
	local z = r * math.cos(a) * (if team == "Players" then -1 else 1)
	local x = r * math.sin(a) * side
	local angle = math.deg(math.atan2(x, z))
	return table.freeze({
		team = team,
		slot = slot,
		position = table.freeze({ x = round2(x), y = 0, z = round2(z) }),
		angle = angle,
	})
end

local seals: { Seal } = {}
for _, team: Team in { "Players", "Enemies" } :: { Team } do
	for slot = 1, ArenaLayout.SealsPerTeam do
		table.insert(seals, seal(team, slot))
	end
end
ArenaLayout.Seals = table.freeze(seals)

-- The battle slots in use: each stands on its seal.
local slots: { Slot } = {}
for _, s in seals do
	if s.slot <= ArenaLayout.ActiveSeals[s.team] then
		table.insert(slots, table.freeze({ team = s.team, slot = s.slot, position = s.position }))
	end
end
ArenaLayout.Slots = table.freeze(slots)

-- Battle camera, relative to Center: behind and above the players, looking past the rune circle. Chosen (A10 playtest
-- fix) so the players stand above the hand of cards and the enemy below the top bar on every tested screen
-- (tests/Arena.spec.luau checks this with HudLayout).
ArenaLayout.Camera = table.freeze({
	position = table.freeze({ x = 0, y = 14, z = -44 }),
	lookAt = table.freeze({ x = 0, y = 2, z = 6 }), -- P10h: z 6 (was 8): players stand on the floor now, a little back
	fieldOfView = 55,
})

function ArenaLayout.slot(team: Team, slot: number): Slot?
	for _, entry in ArenaLayout.Slots do
		if entry.team == team and entry.slot == slot then
			return entry
		end
	end
	return nil
end

-- P10h: a seal by team and number, used or not.
function ArenaLayout.seal(team: Team, slot: number): Seal?
	for _, entry in ArenaLayout.Seals do
		if entry.team == team and entry.slot == slot then
			return entry
		end
	end
	return nil
end

return table.freeze(ArenaLayout)
