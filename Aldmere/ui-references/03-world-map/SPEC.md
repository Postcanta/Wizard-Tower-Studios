# UI reference set 3: Campaign world map

The user supplied these screenshots on 2026-11-26. They are Bannerlord screenshots, used as references for **function and layout only**.
Aldmere's map, geography, settlement names, faction emblems and colors must be original. The world is built
classic-Roblox-blocky (terrain plus blocky settlement models).

## Camera (the user's description and the images)
- **Free look when idle:** pan, zoom and rotate anywhere on the map when the player isn't doing anything.
- **Party orbit:** clicking your party snaps the camera to it and orbits around it (rotate, zoom in and out).
- **Zoom range:**
  - Zoomed all the way out (01) is a political overview. Terrain detail fades, and settlement banners and labels dominate.
  - Zoomed in (02-04) shows full 3D terrain: forests, rivers, cliffs, docks, castle models, villages with livestock.
  - Pitch ranges from an angled view (02, 04) to near top-down (03).
- Controls needed on PC (mouse and WASD), mobile (drag, pinch and two-finger rotate) and gamepad (sticks plus triggers).

## World labels (nameplates)
- Each settlement has a **banner shield** (the owner faction's color plus its sigil) and a **name plate** ribbon beside it.
  - The name plate's tint shows the relation to the player: green = own or allied, red = at war, neutral = dark/grey.
  - An **anchor icon** marks a settlement with a port* (naval scope is still open).
  - Towns and castles get large plates. Villages get small plates (02, top-left "Epinosa") with a resource/production icon
    beside them (cattle, a helmet, etc.).
- **Parties** show a small banner, the party's sigil, and its troop count ("41"). The party model is a mounted leader carrying a flag.
- Labels stay readable at every zoom level and scale and declutter when zoomed out.

## Bottom HUD (shown on every map view)
- **Bottom-left bar:** a ⋮ escape/menu button, then screen buttons, read as: Character (helmet), Inventory (bag),
  Fleet* (ship), Party (people), Quests (scroll), Clan (beast emblem), Kingdom (crown).
  Each opens a full screen (later reference sets).
- **Bottom-center time control:**
  - Date as "Season Day, Year" (e.g. "Summer 1, 1084").
  - A day/night dial: a sun or moon disc in a ring.
  - Pause, Play (1x) and Fast-forward buttons.
  - "PAUSED" is shown in large center-screen text while paused.
- **Bottom-right status bar:** gold (11.0k), party speed (4.9), a naval/fleet slot* ("-"), player health (100%),
  troop count (41), food (31), and influence or renown (50). Hovering each should show a breakdown tooltip.
  OPEN Q1: confirm which stat each icon is, because a couple of them are ambiguous.
- **A ">>" button above the bottom-right** (likely fast-forward or skip-to-next-event, or it toggles a side panel). OPEN Q2.

## Behavior implied
- **Time:** the map is real-time with pause, play and fast. Solo campaigns can pause. The shared campaign server
  (game pass) cannot pause, so its time control must be server-driven, at a fixed or voted speed (OPEN Q3).
- Click on the ground to move, or click a settlement or party to travel to it and interact (enter a town, attack, talk).
- Seasons and day/night affect visuals, and later movement and food.

## Roblox implementation notes (for later)
- Build the campaign map as a separate, scaled-down world: blocky terrain, low-part settlement models, and parties as
  simple banner-carrying riders. Use LOD and BillboardGui labels with distance-based scaling.
- Map size and settlement count must fit Roblox streaming limits. Expansions (planned paid world-map expansions)
  should load as new regions.

## Open questions for the user
1. Confirm the bottom-right stats: gold, speed, fleet, health, troops, food, and is the last one influence or renown?
2. What does the ">>" button above the status bar do?
3. Shared campaign server: how should time work when it can't pause? (fixed speed, majority vote, or slows during battles)
4. How many settlements at launch? The reference has about 50 towns and castles plus villages. Smaller is far more feasible in Roblox.
