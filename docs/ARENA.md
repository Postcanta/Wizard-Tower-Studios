# Battle arena and spell effects (A10)

Owner: A. Code: `src/shared/Art/ArenaBlueprint.luau` (arena and enemy as data), `src/shared/Art/EffectPlan.luau` (what plays when), `src/client/Presentation/ArenaView.luau` and `SpellEffects.luau` (playing it in Roblox), `tools/studio/` (builds the Studio parts). Tests: `tests/Arena.spec.luau`.

## What is in the Wizards place
Built by `tools/studio`, Studio-owned (not synced by Rojo), placeholders made from plain parts unless the row says otherwise:

| Path | What |
|---|---|
| `Workspace/Arena` | Stone floor (radius 30) at (0, 1, 80), ahead of the spawn, six pillars with school-colored lanterns, and the **Battle Gate**. P10h: no daises or neon rune circle any more: the dueling circle (below) is laid on the floor on each player's screen. |
| `Workspace/Arena/Center` | Invisible marker. All arena positions are relative to it. |
| `Workspace/Arena/Slot_<Team>_<n>` | Invisible markers on the floor, one on each of the eight seals (Players 1-4, Enemies 1-4; battles use Players 1-2 and Enemies 1-3 today). The client stands characters and enemies here, aims effects at them and lines the seals up with them. |
| `Workspace/Arena/BattleGate` | Pedestal whose ProximityPrompt is tagged `ArcaneBattleStart`. Players who use it within 8 seconds of each other fight together. |
| `ReplicatedStorage/Assets/Enemies/HollowSentinel` | Placeholder enemy: stone block figure with a lantern, facing the players. |
| `ReplicatedStorage/Assets/Enemies/Thornling` | Placeholder small enemy (G24): a bramble ball on stubby legs with glowing eyes. Packs of two or three stand on the E1 to E3 seals. |
| `ReplicatedStorage/Assets/EnemyArt/HollowSentinel`, `.../Thornling` | The real figures (A22): meshes made with Roblox Studio mesh generation. Each is an invisible `Root` part (2×1×2, centre 0.5 above the ground, the pivot) plus a `Body` mesh standing on the ground; its front is the Body's look direction. In the place both figures' Bodies face +Z, so the arena turns a figure round whenever its Body would look away from the players (P10e, found in the external playtest: their backs were to the players). The arena script does not touch this folder. If a figure is missing, the battle uses its block placeholder above (`fallback` in AssetRegistry). |
| `ReplicatedStorage/Assets/Vfx/*` | Six effect templates: EmberProjectile, GlacierProjectile, GlacierShield, TempestStrike, Burn, Impact. Particles use Roblox's default texture. |

To rebuild after changing `ArenaBlueprint` or the palette:
```powershell
lune run tools/studio/make-arena-script
```
Then paste `build/studio/build-arena.luau` into Studio's command bar (View → Command Bar) with the place open in Edit mode, and save the place. It replaces only the items above and is one undo step. Anything else built by hand in the arena would be lost on a rebuild, so make lasting art changes in the blueprint, or stop using the script once the arena is hand-built.

## The dueling circle (P10h)
A symmetrical 4v4 circle, our own design (concept by the user; art rendered in Blender by `art/arena/duel-circle/build_circle.py`; data and rules in `src/shared/Art/DuelCircle.luau`, built and animated by `src/client/Presentation/CircleView.luau`):
- **Eight combatant seals** on one ring 16 studs from the Center, 45 degrees apart: four on the players' half, four on the enemies' half, mirror images across the line through the center (`ArenaLayout.Seals`). P1 and E1 face each other through the center; E2 takes the outer seal on the far side and E3 the inner one between (chosen with the camera tests: other orders left an enemy in the foreground of casting and hit shots, filmed from the stage side). Battles use the seals the party limits allow (`ArenaLayout.ActiveSeals`, equal to `BattleRules.MaxPlayers` and `MaxEnemies`); since P11 (four players, four enemies) all eight are in use. The outer player seals (3 and 4) sit 21 degrees off the battle camera's axis; `tests/Arena.spec.luau` checks every fighter is on screen and clear of the four-row party and enemy panels on every test screen. A lone enemy stands on E1, 6 studs off the middle.
- **The floor:** an eight-pointed gold star over a violet field, crossed squares and an eight-pointed star polygon beneath it, gold and violet rings, spokes and gems between the seals, and an outer band of our own runes (sixteen glyphs). Nothing stands inside the star's ring (`ArenaLayout.RuneCircleRadius`): spells meet there. No other pads lie on the floor.
- **How it is drawn:** transparent textures on SurfaceGuis (unlit, so they glow) on invisible parts this client makes: one quarter of the floor shown four times turned, the rune band under it, and per seal three layers from one sheet (ring, star, glow) tinted in the game. The textures are `DuelCircleBase`, `DuelCircleRunes` and `DuelSeals` in `AssetRegistry` (uploaded 2026-12-11); a texture without an id leaves the circle undrawn.
- **States:** at rest (no battle) the floor is a little dimmer and every seal dim. As a battle opens the floor brightens, the rune band spins up and settles, and the seals light one after another. A player's seal glows in their school's color (the snapshot carries each player's school, shown only), an enemy's is a thorned ring in hostile crimson, an empty seal stays dim grey, a fallen fighter's fades. While a card is being aimed its valid targets' seals pulse and the one pointed at brightens; a caster's seal flares and spins up while they draw their glyph and flashes as the spell goes off. Each seal turns and breathes on its own. Reduce motion stops the turning and breathing; the colors still change. When the battle ends the seals go back to rest.

## Dueling circles in the world (P12)

`src/shared/Art/DuelCircles.luau` lists the circles: the Battle Gate's (the arena), North Wood (88, 66; turned 180
degrees so the camera stands in the open, not in the trees) and Academy South (20, -82). South of the wood the ground
is hilly (bumps of 4-7 studs inside the seals), so no circle there. A fight starts in the free circle nearest its
start point (start points are unchanged, so Thornling and Colossus fights travel to the nearest free circle). Each
client lays every circle's markers (`ArenaView.circleRoot`) and art (`CircleView`, one per circle) itself; no new
Studio parts or assets. Free players' seals pulse gold while a battle takes joiners; "Battle Full" shows to onlookers
when all four are held.

## During a battle (on each player's screen)
- The camera is the battle camera's (P8e, docs/CAMERA.md): an opening shot, the planning overview behind the players (fitted so every dais stands above the hand of cards and below the top bar on every tested screen size), and shots of each spell. `ArenaLayout.Camera` remains the reference overview the arena's sight-line tests use. The character is placed on its seal and can't walk or jump until the battle ends. P10d (external playtest): placing waits for a living character and the slot marker and is retried every 0.25 s until it works; a character that respawns mid-battle is placed again; Reset Character is turned off in the Roblox menu.
- The Battle Gate is hidden on the player's screen during the battle (on wide screens it showed at the edge of the view).
- Each enemy figure is placed on its seal (a local copy). Which figure comes from the snapshot's `enemyKind` (`BattleRules.Enemies[kind].Model`); unknown kinds fall back to the Hollow Sentinel.
- **Casting runes (A29):** before each spell goes off, its caster draws their school's rune in the air above and in front of them, in the school's color: a flame for Ember, a crystal for Glacier, a lightning bolt for Tempest (`src/shared/Art/Runes.luau`, our own shapes). A glowing tip traces the rune in one stroke over 0.9 seconds and leaves a line of light. A player's right hand reaches for the tip (an IKControl, which works with both kinds of avatar joints; R6 avatars don't move their arm), with a thin thread of light from the hand. Then the spell flies while the rune flares and fades. Enemies draw their runes too. With the player's "reduce motion" setting on, the rune appears whole for a moment instead (`EffectPlan.Timing`, `src/client/Presentation/RuneCasting.luau`).
- Each round's events play in order: Cinder Bolt and Flame Serpent fly as fireballs (the serpent is twice the size), Frost Lance as an ice shard, Static Strike and Thunder Drake as lightning from above, Crystal Barrier as a growing bubble. Every hit flashes in the school's color; burns flare.
- G29 spells (A31 looks, built in code from parts and particles: `src/client/Presentation/StatusVisuals.luau`, no Studio template or asset id):
  - Rime Shackle flies as a larger ice shard, Static Hex as a small violet bolt, and Stoke and Hearthfire as a small ember spark to the ally.
  - **Hearthfire (heal):** a soft green column rises on the target, with green and gold motes floating up through it.
  - **Rime Shackle (freeze):** ice spikes erupt around the target and shatter. A resisted freeze cracks up in grey and falls apart sooner. When a frozen participant loses its turn, its ice shivers and chips fly.
  - **Stoke (next spell +40%):** embers spiral up around the ally and gather above its head.
  - **Static Hex (next spell -40%):** a violet ring drops from above and slams down onto the target, throwing sparks.
  - **Spellbreaker (G35, dispel):** when it breaks a shield or boost, a violet shell flashes around the target and bursts into falling shards, then lightning strikes.
  - **Wildfire Mark (G36, trap):** four ember brackets close in on the target; while marked, a burning diamond turns over its head and brackets on the ground aim at it. When a spell sets it off, a flash of embers bursts as that hit lands.
  - **Frozen Guard (G37, taunt):** the Glacial Bastion shield, then a cold shockwave rolls out along the ground. While the taunt holds, a crown of ice spikes turns over the taunter's head.
  - **Mirror Ice (G38, reflect):** a shield, then three mirrored ice panes rise around the ally and keep circling while the pool lasts. When a hit is sent back, a bright pane flashes in front of the ally, glints fly out, and the attacker takes an impact a beat later.
  - **Storm Charge (G39, energy):** a small bolt of lightning strikes the ally, then violet sparks spiral in from a wide ring and vanish into them with a flash. Nothing plays if they were already full.
  - **Thermal Shatter (G40, reaction):** when a Glacier hit lands on a burning target, an ice shell closes over the flames, then bursts: shards fly out, embers scatter, steam rises, and the shatter damage lands as an impact.
  - **Overcharge, Stormguard, Living Bastion (P7, reactions):** reuse existing one-off looks until their own art (P8): Overcharge is lightning motes on the burning target, Stormguard an ice-colored charge on the Tempest caster, Living Bastion an ice-colored regrowth on the shielded ally (EffectPlan.ReactionLooks).
  - **Wildfire, Thunderstorm, Second Wind (P7b, reactions):** also borrowed looks until P8: Wildfire is ember-colored motes on the burning target, Thunderstorm wind-colored motes on the slowed target (each other enemy just takes its hit), Second Wind a wind-colored regrowth on the healed ally.
  - **Kindled Heart (G41, regeneration):** an ember drifts to the ally, then a ring of warm light rises and closes into a glow at their chest. While it lasts, the glow pulses and a few green-gold motes drift up. Each round's heal plays the usual green heal column.
  - **Thunderclap (G43, interrupt):** lightning cracks down on the enemy, then violet sparks circle its head (grey and brief if it shrugs off the stun). When its spell fizzles, the P13 fizzle plays (below).
  - **Phoenix Rite (G44, resurrection):** an ember arcs to the fallen ally, then a ring of fire opens on their dais, a pillar of flame rises through them, and it burns out in a shower of embers.
  - **Chain Surge (P3, afflicted bonus):** a heavy lightning strike; the bigger hit on an afflicted enemy shows only as a bigger number.
  - **Conductive Mark (P3, mark every enemy):** a small lightning strike on each enemy, then the usual Mark brackets close in. The brackets use the Mark (Ember) colors, not Tempest violet.
  - **Verdant (P5):** its spells use the Ember bolt template tinted emerald and the leaf rune; Life Bond uses the shield look. Bond aura: a ring of emerald leaves circles the ally's waist. Bond placed: green motes spiral up; a shared hit flashes green on the ally before the caster takes their part. Vitality gained: leaves drift up from the dais; spent: a green-ivory flash. Its cast sound (SfxCastVerdant) is still needed. Verdant Hall stands in the free campus diagonal with a plain roof and no generated signature art yet; it is in the blueprint but the Studio world has not been rebuilt.
- **Fizzles (P13, `src/shared/Art/Fizzle.luau`, `src/client/Presentation/FizzleFx.luau`, procedural, no assets):** when the server reports a spell that fizzled (a `StatusTick` Interrupt with its `spellId`), the caster starts that spell's school rune and gets 40% of the way; the rune flickers and the wand sputters; the rune collapses into the wand tip and pops (a flash, smoke and the school's burst: Ember embers and dark smoke, Glacier ice shards, Tempest short-circuit arcs, Verdant wilting leaves, Zephyr a ring and a gust); "FIZZLE!" pops up and floats away in the school's color. A player's figure flinches (head back, wand recoiling, free arm up), then lowers the wand and returns to idle. Enemy figures have no arms, so they get the rune, the pop and the text. 1.76 s in all (a successful cast takes at least 3.35 s); with reduce motion, the half rune fades and pops within 0.9 s, with no flinch or shake. A charge broken by Freeze or Interrupt pops the same way over the enemy (0.9 s). Nothing flies and nothing lands. The log reads "<caster>'s <spell> fizzles!". Sounds: `SfxFizzle` plus a school layer at the collapse, silent until IDs are chosen (docs/SOUNDS.md). Only enemies can be interrupted today; a player version is proposed in docs/proposals/P13-player-fizzle.md.
- Statuses stay on whoever has them until they run out:
  - Shield: a bubble. Burn: flames.
  - Freeze: a cage of glass-like ice shards around the legs, with frost on the dais and cold mist.
  - Stoke: a dashed ember ring at the feet with sparks rising.
  - Static Hex: a violet triangle under the target with sparks drifting down on it.
  - Which look goes with which status: `EffectPlan.Auras` / `EffectPlan.auraKey`.
- A defeated enemy fades.
- Everything is shown on that player's screen only. The server decides the battle; nothing here changes it.

## Performance budget
| Item | Limit | Now |
|---|---|---|
| Arena parts | 60 | 25 |
| Arena lights | 12 | 8 |
| Enemy parts | 15 | 8 |
| Effects alive at once (per player) | 12 | capped in `SpellEffects` |
| Cues in one round | 40 | capped in `EffectPlan` |

Parts are anchored. Effects don't collide, can't be hit by raycasts or touches, and cast no shadows. No lights cast shadows. The tests keep the blueprint inside the budget.

## Not done yet
- **Sounds:** cast, impact, shield-break and arena ambience sounds are wired up but silent until each gets a real asset ID in `AssetRegistry`. How to add them: docs/SOUNDS.md (A21). IDs are never made up.
- **Tapping targets in the arena:** targets are still picked from the HUD panel (docs/HUD.md).
- **One arena:** two separate battles at the same time would share the same seals. Fine for the first playtests; more arenas or instancing come later.
- Final models, card art and animations (later). The A20 world is in docs/WORLD.md; the Sentinel Stone and the Thornling Thicket there are more start points, and players are put back where they started a battle when it ends.
