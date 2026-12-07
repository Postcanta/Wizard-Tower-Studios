# The adventure slice's world (A20)

Owner: A. Code: `src/shared/Art/WorldBlueprint.luau` (the world as data), `tools/studio/WorldBuilder.luau` and `tools/studio/make-world-script.luau` (build it in Studio). Tests: `tests/World.spec.luau`. Placeholders made of plain parts, like the arena (docs/ARENA.md).

## Map
Heights are studs above the baseplate. The spawn is at (0, 0, 0); the arena is to the north at (0, 0, 80).

| Place | Where | What is there |
|---|---|---|
| Academy Courtyard (`academy_courtyard`) | Around the spawn | Stone plaza, a fountain to the west, **Professor Sorrel** just south of the spawn facing it, the east gate (signed "Hollowmere Wood") and a lantern path to the wood. |
| Academy Library (`academy_library`) | West, along the path past the fountain | Brick hall with a wide doorway facing the courtyard, shelves, a reading desk, **Archivist Quill** inside. |
| Hollowmere Wood (`hollowmere_wood`) | East, through the gate | Grass clearing with 16 trees, a path straight through, **Warden Bramble** at the entrance, the **Sentinel Stone** where the path splits north, and the **Thornling Thicket** on a short path south (G24). |
| Sunken Ruins (`sunken_ruins`) | Past the stream (bridge) at the far side of the wood | Broken pillars, a fallen pillar, and the glowing carvings. |

## How the game uses it
- Each character is an invisible `Root` part with a "Talk" ProximityPrompt (10 studs) tagged `ArcaneNpc`, with a `NpcId` attribute; a robe, head and hat around it; and a name tag. Using the prompt is talking (T20, docs/CONTRACTS.md).
- Each place has an invisible, walk-through box tagged `ArcaneZone` with a `ZoneId` attribute. Walking in counts for "go to" quest steps.
- The Sentinel Stone's "Challenge" prompt is tagged `ArcaneBattleStart`, like the Battle Gate, so players can start a Hollow Sentinel battle from the wood. The battle still happens in the arena; afterwards each player is put back where they started it.
- The Thornling Thicket's prompt is tagged the same way and also has an `EncounterId` attribute (`thornling_thicket`, see `BattleRules.Encounters`). It starts a fight with a pack of Thornlings: two, plus one per extra player. Prompts without the attribute start the Hollow Sentinel.

## What the tests check
Every quest character is placed once, inside their own zone, with their name on the prompt; every quest zone is built once; zones don't overlap each other or the arena; players spawn in the courtyard; nothing solid stands on the spawn or on the walking routes (courtyard to library, gate to the ruins, path to the stone); nothing touches the arena; one battle start point in the world, inside the wood; colors from the palette and allowed materials only; and the budget below.

## Performance budget
| Item | Limit |
|---|---|
| World parts | 220 |
| World lights | 24 |

Parts are anchored; zones, canopies, water and glowing parts don't collide; no light casts shadows.

## Rebuilding
```powershell
lune run tools/studio/make-world-script
```
Then run `build/studio/build-world.luau` in Studio's command bar (View → Command Bar) with the place open in Edit mode, and save the place. It replaces only `Workspace.World`, as one undo step. Anything built by hand inside `Workspace.World` is lost on a rebuild, so put hand-built art next to it, or stop using the script once the world is hand-built.

## Not done yet
- Final models for the characters and the buildings, terrain instead of flat parts, sounds.
- One arena: a fight started in the wood still happens at the academy arena.
