--!strict
-- Prototype arena layout (A00). Owner: A. Positions are in studs, relative to the arena's center marker
-- (Workspace.Arena.Center in Studio), with +Z pointing from the player side toward the enemy side.
-- T10 places participants from here; A10 builds the arena around these numbers.
--
-- Top view (not to scale):
--
--        [ E2 ] [ E1 ] [ E3 ]     <- enemy daises, z = +14 (E1) and +12 (E2, E3; G24)
--         .------------------.
--        /   rune circle r=10 \
--       |          +           |  <- Center
--        \                    /
--         '------------------'
--         [ P1 ]      [ P2 ]      <- player dais, z = -14
--               (camera behind and above the players)

export type Vec = { x: number, y: number, z: number }
export type Slot = { team: "Players" | "Enemies", slot: number, position: Vec }

local ArenaLayout = {}

ArenaLayout.FloorRadius = 30 -- walkable stone disc
ArenaLayout.RuneCircleRadius = 10 -- glowing circle where spell effects meet
ArenaLayout.BoundaryRadius = 40 -- invisible wall / exploration stops here during battle

ArenaLayout.Slots = table.freeze({
	table.freeze({ team = "Players", slot = 1, position = table.freeze({ x = -6, y = 0, z = -14 }) }),
	table.freeze({ team = "Players", slot = 2, position = table.freeze({ x = 6, y = 0, z = -14 }) }),
	table.freeze({ team = "Enemies", slot = 1, position = table.freeze({ x = 0, y = 0, z = 14 }) }),
	-- G24: packs of smaller enemies stand either side of the first.
	table.freeze({ team = "Enemies", slot = 2, position = table.freeze({ x = -9, y = 0, z = 12 }) }),
	table.freeze({ team = "Enemies", slot = 3, position = table.freeze({ x = 9, y = 0, z = 12 }) }),
} :: { Slot })

-- Battle camera, relative to Center: behind and above the players, looking past the rune circle. Chosen (A10 playtest
-- fix) so the players stand above the hand of cards and the enemy below the top bar on every tested screen
-- (tests/Arena.spec.luau checks this with HudLayout).
ArenaLayout.Camera = table.freeze({
	position = table.freeze({ x = 0, y = 14, z = -44 }),
	lookAt = table.freeze({ x = 0, y = 2, z = 8 }),
	fieldOfView = 55,
})

function ArenaLayout.slot(team: "Players" | "Enemies", slot: number): Slot?
	for _, entry in ArenaLayout.Slots do
		if entry.team == team and entry.slot == slot then
			return entry
		end
	end
	return nil
end

return table.freeze(ArenaLayout)
