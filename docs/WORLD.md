# The adventure slice's world (A20)

Owner: A. Code: `src/shared/Art/WorldBlueprint.luau` (the world as data), `tools/studio/WorldBuilder.luau` and `tools/studio/make-world-script.luau` (build it in Studio). Tests: `tests/World.spec.luau`. Plain parts for everything the game uses, with terrain ground and generated art over them (A24).

## Map
Heights are studs above the ground (y = 0). The spawn is at (0, 0, 0); the arena is to the north at (0, 0, 80).

| Place | Where | What is there |
|---|---|---|
| Academy Courtyard (`academy_courtyard`) | Around the spawn | Stone plaza, a fountain to the west, **Professor Sorrel** just south of the spawn facing it, the east gate (signed "Hollowmere Wood") and a lantern path to the wood. |
| Academy Library (`academy_library`) | West, along the path past the fountain | Brick hall with a wide doorway facing the courtyard, shelves, a reading desk, **Archivist Quill** inside. |
| Hollowmere Wood (`hollowmere_wood`) | East, through the gate | Grass clearing with 16 trees, a path straight through, **Warden Bramble** at the entrance, the **Sentinel Stone** where the path splits north, the **Thornling Thicket** on a short path south (G24), the **Hollow Altar** just east of the Sentinel Stone (P9 boss), and the **Storm Spire** south-east (P9 boss). |
| Sunken Ruins (`sunken_ruins`) | Past the stream (bridge) at the far side of the wood | Broken pillars, a fallen pillar, and the glowing carvings. |
| School halls (A25) | Diagonals around the courtyard, ~70 studs out: **Ember Hall** to the south-west, **Glacier Hall** to the north-west, **Tempest Hall** to the south-east (the north-east corner is kept for the greenhouse, A28) | One walk-in hall per school, 22 × 22 and 16 tall, built from parts. A 6-wide, 12-tall doorway faces the courtyard, with a cobblestone walk to it. Inside: a dais with the school's glowing orb, two lamps, two banners by the door and the name sign over it. On top: a pitched roof and the school's piece (Ember: a sandstone chimney; Glacier: an ice spire; Tempest: a 30-tall corner tower). By the door: two braziers, frost crystal clusters or floating rune stones. |

## How the game uses it
- Each character is an invisible `Root` part with a "Talk" ProximityPrompt (10 studs) tagged `ArcaneNpc`, with a `NpcId` attribute; a generated figure around it (A24; the old robe, head and hat parts are hidden); and a name tag. Using the prompt is talking (T20, docs/CONTRACTS.md).
- Each place has an invisible, walk-through box tagged `ArcaneZone` with a `ZoneId` attribute. Walking in counts for "go to" quest steps.
- The Sentinel Stone's "Challenge" prompt is tagged `ArcaneBattleStart`, like the Battle Gate, so players can start a Hollow Sentinel battle from the wood. The battle still happens in the arena; afterwards each player is put back where they started it.
- The Thornling Thicket's prompt is tagged the same way and also has an `EncounterId` attribute (`thornling_thicket`, see `BattleRules.Encounters`). It starts a fight with a pack of Thornlings: two, plus one per extra player. Prompts without the attribute start the Hollow Sentinel.
- The Hollow Altar (P9) works the same way with `EncounterId` `hollow_sentinel_boss`: the Hollow Sentinel as a three-phase boss. It is not on a path yet; it stands at (128, 32), clear of the routes.
- The Storm Spire (P9) has `EncounterId` `stormbound_colossus`: the Stormbound Colossus, a boss that alternates attacking and guarding and builds to Stormbreak. A slate pillar with a glowing Tempest crown at (130, -32), off the paths too.

## Quest navigation arrow (P10l)

From external playtest feedback (a new player didn't know where to go). A golden arrow floats in front of the player
and points toward the followed quest's objective (`src/client/Presentation/QuestNavigation.luau` and `QuestArrow.luau`;
rules in `src/shared/Progression/QuestNav.luau`):
- **Where it points**: a quest to start leads to its giver, an active step to its NPC, zone or the nearest battle start
  point for the enemy, and a quest ready to hand in to its turn-in NPC (a little brighter, with "✦ Ready to turn in").
  Positions are the registered anchors in WorldBlueprint (NPC spots, zone boxes) and every start point in
  WorldBlueprint and ArenaBlueprint, so streaming never leaves it without a target; a streamed-in NPC's live position
  wins.
- **How**: straight at the objective when it is near (140 studs) and in clear sight, else along a PathfindingService
  route that it re-asks for only when the objective changes or moves, the player wanders 14 studs off, the route is
  blocked, or after 8 seconds, and never more than once every 1.5 seconds. With no route it still points straight
  and says "No clear path". It floats 1.5 studs over the floor 5 studs ahead (a downward ray, so it rides stairs).
- **States**: the distance shows under it; the glow softens inside 32 studs; reaching the objective plays a short
  pulse and hides it until the objective changes or the player walks away. Hidden in battle, while dead, with nothing
  to follow, or with the setting off. Reduce motion: no bob, no sparks, no pulse growth.
- **Tracker**: the line under the badge now shows quests to start too (a new player sees "First Lesson: Talk to
  Professor Sorrel to start"); clicking it follows the next quest; the quest log has Track buttons and an
  "Arrow: On/Off" setting saved with progress (`Profile.claimed["setting:quest_arrow_off"]`).
- **Art**: `art/quest-arrow/build_arrow.py` (Blender, headless) builds the arrow and a preview. Uploaded 2026-12-13
  (asset 96852241938632) and placed at ReplicatedStorage/Assets/QuestArrow (AssetRegistry `QuestArrow`; Studio-owned,
  not a package): Body and Glow MeshParts, tip along -Z, pivot at the center. Without it, a stand-in built from parts
  shows.

## Terrain and generated art (A24)
- **Terrain** (`WorldBlueprint.Terrain`): grass everywhere, a leafy forest floor in the wood, a cobblestone path to the library, dirt paths through the wood, a stream with sandy banks and water about a stud below the ground, and hills around the edge. The builder clears all terrain and fills it in order. The old baseplate is hidden and moved down to y = -14 as a safety floor.
- **Paving (A30):** grass terrain grows blades up through any part lying on it, so the ground under every floor is cobblestone: an octagon under the arena (and its apron), the plaza and the ruins, and blocks under the library and each school hall. A test checks that no floor has grass under it.
- **Heights:** Roblox shows the terrain surface 2 studs above the top of a fill (`TerrainLift`), so the ground's fills stop at y = -2 (`TerrainTop`) to give ground at y = 0. Paths are painted with fills of the same depth as the ground, so they change the material without raising it. Cylinder fills come out higher still, so the ground uses blocks only. Water shows at the top of its fill.
- **Art** (`WorldBlueprint.Art`): generated models placed over the parts: the fountain, the gate pillars, the lamp posts, the library roof, the bookshelves and the reading desk (stages 1-2); two kinds of tree, the Sentinel Stone, the thicket stump and bramble bushes, glowing mushrooms, and the ruins' broken columns, fallen column and carved slab (stage 3); the three characters, standing where their robes were with the same facing (stage 4, `NpcArt`).; the school halls' roofs, signature pieces and door pieces (A25). Templates live in `ServerStorage/WorldArt` (Studio-owned; AssetRegistry `World<name>`). Each is a Model pivoted at its bottom center, front along -Z, with nothing that collides. The builder places a copy at each spot (scaled by the spot's `scale` when it has one) and hides the parts it replaces. Those parts still collide, carry prompts and give light, so the game plays the same. A missing template leaves the plain parts showing.
- **Adding a generated model:**
  1. Generate it in Studio.
  2. Make a Model with one `Body` MeshPart: anchored, no collision, no query, sized as wanted, standing on y = 0.
  3. **Generated meshes face +Z**, so turn the Body 180° (`CFrame.Angles(0, math.pi, 0)`) to face -Z.
  4. Set the model's WorldPivot to the origin and put it in `ServerStorage/WorldArt`.
  5. Add an AssetRegistry entry and an `Art` spot, then rebuild.

## What the tests check
School halls (A25): one hall per school, each built; the doorway, the spot just outside it and the room center are clear; walls stand beside the door; the door faces the courtyard. Terrain (A24): fills use allowed materials; the ground shows at y = 0; hills stay off every zone, path, the spawn and the arena; where the path crosses the stream, the bridge spans it. Art spots are registered and replace parts that exist.

Every quest character is placed once, inside their own zone, with their name on the prompt; every quest zone is built once; zones don't overlap each other or the arena; players spawn in the courtyard; nothing solid stands on the spawn or on the walking routes (courtyard to library, gate to the ruins, path to the stone); nothing touches the arena; one battle start point in the world, inside the wood; colors from the palette and allowed materials only; and the budget below.

## Performance budget
| Item | Limit |
|---|---|
| World parts | 450 |
| World lights | 40 |

Parts are anchored; zones, canopies, water and glowing parts don't collide; no light casts shadows.

## Rebuilding
```powershell
lune run tools/studio/make-world-script
```
Then run `build/studio/build-world.luau` in Studio's command bar (View → Command Bar) with the place open in Edit mode, and save the place. It replaces `Workspace.World` and all of the terrain, as one undo step. Anything built by hand inside `Workspace.World` is lost on a rebuild, so put hand-built art next to it, or stop using the script once the world is hand-built.

## Not done yet
- Art for the arena (A24 stage 5), and sounds. The bridge is still a plank part. The characters are still statues (no animation).
- One arena: a fight started in the wood still happens at the academy arena.
