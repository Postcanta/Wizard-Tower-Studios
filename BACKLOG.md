# Arcane Academy backlog

Tasks by milestone. Each task gets its own branch (`<role>/<id>-<name>`, see `CLAUDE.md`). Update this file in the
same branch as the work. Status: **Done**, **In progress**, **Ready** (can start), **Waiting** (needs a person or
another task first), **Idea** (not agreed yet).

## Who has which role

| Role | Person |
|---|---|
| T, tech | _to assign_ |
| G, gameplay | _to assign_ |
| A, art and world | _to assign_ |
| U, UI | _to assign_ |

## P0: setup (done)

| ID | Task | Role | Status |
|---|---|---|---|
| T00 | Repo, Rojo, tools, CI | T | Done |
| T01 | Combat contracts, validation, fixtures, team rules | T | Done |
| G00 | Six spells and battle rules as config | G | Done |
| A00 | Art plan: palette, arena layout, effect plan, asset registry | A | Done |
| U00 | Battle HUD layout for desktop and phones | U | Done |

## P1: combat vertical slice (done, approved)

| ID | Task | Role | Status |
|---|---|---|---|
| T10 | Battle state machine | T | Done |
| G10 | Combat rules: decks, energy, effects, enemy AI; balance sim | G | Done |
| T11 | Battles over the network: hub, lobby, start points, disconnects | T | Done |
| U10 | Battle screens | U | Done |
| A10 | Arena and spell effects | A | Done |
| ALL11 | Test battles: solo, two players, phones, disconnect; fixes | ALL | Done |

## P2: adventure slice (in progress)

| ID | Task | Role | Status |
|---|---|---|---|
| G20 | Player progress and saves; items, quests and rewards | G | Done |
| T20 | Rewards and saved decks in battles; NPCs, quests and zones on the server | T | Done |
| U20 | Progress screens; dialogue, quest log and tracker | U | Done |
| A20 | Academy courtyard and library, Hollowmere Wood, Sunken Ruins | A | Done (needs a look in Studio) |
| ALL20 part 1 | Automated playthrough of the whole slice, starter-deck balance report | ALL | Done |
| G21 | Disconnected players can't be attacked | G | Done (not tried live yet) |
| T21 | Leave button after a fight | T | Done (not tried live yet) |
| U21 | Deck hint when spells unlock | U | Done (not tried live yet) |
| T22 | `CLAUDE.md` and this backlog | T | In progress |
| ALL20 part 2 | Live playthrough in Studio with `docs/PLAYTHROUGH.md` (also checks A20, G21, T21, U21) | ALL | Waiting (someone at Studio) |
| ALL21 | Rejoin test in the published game with two people | ALL | Waiting (two players) |
| ALL22 | Cleanup pass: HUD.md stopped promising unbuilt features, README layout (branch `all/ALL21-cleanup`, misnamed) | ALL | Done |

## Next up

| ID | Task | Role | Status |
|---|---|---|---|
| G22 | Starter decks per school: each school starts with its own spell (option 1, 7 cards) | G | Done (not tried live yet) |
| A21 | Sounds for casting, hits and shield breaks (prep merged: volumes, arena ambience, `docs/SOUNDS.md`) | A | Waiting (sound assets) |
| A22 | Real enemy figures: Hollow Sentinel and Thornling meshes (Roblox Studio mesh generation) in `ReplicatedStorage/Assets/EnemyArt`, block placeholders as fallback | A | Done (turned to face the players in A24; not yet seen) |
| A23 | Card art and school emblems: upload the ChatGPT images from `art/cards` and `art/emblems`, register them, show them on cards | A | Waiting (image files) |
| A24 | World art pass. Done: 1-2 terrain and courtyard/library models, 3 the wood (trees, stones, thicket, mushrooms) and ruins, 4 the three characters. Next: 5 the arena (after A28) | A | In progress (1-4 merged, not yet seen) |
| A25 | Walk-in school halls: Ember (SW), Glacier (NW), Tempest (SE), each with a doorway to the courtyard, dais and orb, generated roof and signature piece | A | Done (merged; not yet seen) |
| A26 | Grand Library: twice the size, two floors, balcony and stairs | A | On hold (combat first) |
| A27 | Great Hall south of the courtyard, with a clock tower | A | Planned |
| A28 | Outer buildings: dormitories, potions classroom, greenhouse in the NE corner | A | Planned |
| A29 | Casting runes: each caster draws their school's rune in the air (flame, crystal, bolt) before the spell; the hand follows the tip; reduce motion shows it whole | A | Done (merged; seen in a Studio play session, not yet in a real fight) |
| A30 | Terrain grass grows through the arena floor (found in the A29 screenshots): give the ground under the arena a non-grass material | A | Done (merged d02bba0; Cobblestone under the arena, plaza, ruins, library and school halls; saved Wizards v45) |
| G29 | New spell mechanics: Heal (Hearthfire), Freeze (Rime Shackle, no refreeze the next round), Charm +40% (Stoke), Weaken -40% (Static Hex); enemies take +10% from schools they are weak to (Sentinel: Glacier/Tempest, Thornling: Ember). "Hit all enemies" already existed | G | Done (merged f7d73af; sim: prototype deck 1p 74%, 2p 83%; starter decks vs Sentinel E59/G69/T62, vs Thornlings E56/G64/T59; not yet playtested) |
| A31 | Looks for the G29 spells: heal column, freeze ice cage and eruption, Stoke ember ring and spiral, Static Hex sigil; fixes Charm/Weakness showing burn flames | A | Done (merged 6eac51b, Wizards v46; lasting looks previewed in Studio, bursts not yet seen in a fight) |
| U23 | Health, shields, statuses and log lines change when each spell's effect lands, not when the card is played; rounds play one after another; timers wait for the effects | U | Done (merged dc18d5c, Wizards v47; client loads in play mode, not yet seen in a fight) |
| G23 | Rename quests, characters and items | G | Waiting (new names) |
| G24 | Thornling packs: fights with 2-3 smaller enemies, Thornling Thicket stone in the wood | G, T, A | Done (merged and built in Wizards; not tried live yet) |
| G25 | Burn limit counts per caster (done). Two Embers still do worse together: the cause is slow burn damage, not the limit; fix needs a balance pick | G | Done (rule); balance waiting (your pick) |
| G26 | Health and energy growth: option B, +10 health per level and +1 starting energy from level 5, on top of gear | G | Done (merged and synced; not tried live yet) |
| G27 | Something new at every level: option B, five new spells by level 4, robe at 6, hat at 9, title at 10 | G | Done (merged and synced; not tried live yet) |
| G28 | Catch-up for saves already past level 6 or 9 (they get the missed robe or hat once, on load) | G | Done (merged and synced) |
| U22 | HUD extras: tap figures to target, card shake on refusal, reduce motion | U | Done (merged and synced; not seen live) |

## Combat directive V2 (from `COMBAT_PLAN.md`, 2026-12-07)

Combat only until the completion gate; world-building, quests, housing, pets, crafting and monetization are frozen.
The plan's A30 (verify runes) is **A32** here, because A30 was already the arena grass fix.

### P0: stability (gate: regression passes, no critical defects, a human Studio playtest recorded)

| ID | Task | Role | Status |
|---|---|---|---|
| T30 | Verify sequencing, impact timing, targeting, timers, status expiry, disconnects, rematches (automated round-flow test, then live) | T | Automated part done (merged 363ce77, `tests/RoundFlow.spec.luau`); live check waiting (a person at Studio) |
| T31 | Published multiplayer rejoin and state recovery (same as ALL21) | T | Waiting (two players, published game) |
| U30 | Desktop/mobile HUD and reduced motion (layout tests exist; device emulator and phone checks by a person) | U | Waiting (a person at Studio) |
| A32 | Verify casting runes, enemy orientation and animation sync in real fights | A | Waiting (a person at Studio) |
| G30 | Reproducible balance baselines: seeded matrix with win rate, rounds and damage per energy | G | Done (merged f2e8c14; `docs/BALANCE.md`, `tests/balance/matrix`) |

### P1: school balance

| ID | Task | Role | Status |
|---|---|---|---|
| G31 | Two Embers underperform: faster burn payoff or stronger first Flame Serpent hit (replaces G25's open pick) | G | Done (merged db2f137, Wizards v48: Flame Serpent 120-140 + 70 burn x2; Ember solo 58->70%, Ember pair 72->83%) |
| G32 | Matrix: every solo school and the six two-player pairs against both enemies (built with G30) | G | Done (with G30) |
| G33 | Tune energy efficiency, damage, survivability and fight length; keep identities (Ember sustained/burn, Glacier defense/control, Tempest burst/disruption) | G | Done (merged bfbedc1, Wizards v49: enemies have their own spells; Static Strike 75-255, Tempest solo 62->66%; level 10 waits for P9 enemy growth) |

### P2-P11 (planned, in order; details in the plan)

| ID | Task | Role | Status |
|---|---|---|---|
| G34 | Cleanse (first spell: Purifying Flame). Nothing to cleanse yet: enemies never put negative effects on players | G | Done in P9b (f667eaa, v65): Cleanse effect; Purify, Purifying Flame, Winter's Grace |
| G35 | Dispel with Spellbreaker (Tempest, 2 energy: breaks shield and boost, then 80-100) | G | Merged (89c6a8b, Wizards v50) |
| G36 | Trap with Wildfire Mark (Ember, 1 energy: 30-40, then the next spell damage to the target is 50% bigger) | G | Merged (bb87842, Wizards v51) |
| G37 | Taunt with Frozen Guard (Glacier, 2 energy: 150 shield on an ally, who draws enemies' single-target spells this round and next) | G | Merged (fd7061f, Wizards v52) |
| G38 | Reflect with Mirror Ice (Glacier, 2 energy: 100 shield on an ally; half of each spell hit goes back, up to 120) | G | Merged (8028a69, Wizards v53) |
| G39 | Energy generation with Storm Charge (Tempest, 1 energy: you or an ally gains 3 energy now, up to the max) | G | Merged (4189ca3, Wizards v54) |
| G40 | Cross-school reaction: Thermal Shatter (a Glacier hit on a burning target ends its burns and deals 125% of what was left at once) | G | Merged (a43f91b, Wizards v55) |
| G41 | Regeneration with Kindled Heart (Ember, 2 energy: an ally heals 80 at the end of each round for 3 rounds) | G | Merged (5da6cee, Wizards v56) |
| G42 | Initiative and action-priority modifiers. Nothing to act on yet: players always act before enemies | G | Prototype merged (70b956f, saved v69), still OFF: per-battle opt-in, Haste/Delay, enemy kind initiative, telegraph speed, tests/balance/initiative. On costs players ~6 points (burst pairs most). Decision: keep the rules, retune enemies per enemy at go-live (flat 94% health evens the average, not the spread). G42b universal initiative merged (ef1a246, saved v70) behind the Studio dev flag (ServerScriptService attribute InitiativeDev): PlayerBonus 1, enemy kind Priorities, projected order, TurnOrder log; full matrix on vs off avg +0.05 (-3..+3), bosses avg -1.0. Global enable waits for boss playtests + approval. Zephyr (P6) merged (fffd727): initiative on +0.4 matrix avg, Zephyr rows +1.2 |
| G43 | Interrupt with Thunderclap (Tempest, 3 energy: 40-50, the enemy's next spell this round fizzles; shares the freeze rest). Evasion and redirect still to do | G | Merged (c682942, Wizards v57) |
| G44 | Resurrection with Phoenix Rite (Ember, 4 energy: a fallen teammate back with 30% health, once per ally per battle) | G | Merged (f783b74, Wizards v58) |
| P3 | Eight spells per school (Ember +2, Glacier +3, Tempest +4; provisional names in the plan) | G | In progress: Chain Surge + Conductive Mark merged (cc52fd7, saved v59); Purifying Flame and Winter's Grace wait for P9 cleanse |
| T33/G46 | School framework: extend the school registry (config-driven schools) | T, G | Done: SchoolConfig registry merged (6d28674, saved v60) |
| P5-P6 | Verdant (Life) and Zephyr (Air) schools | G, A, U | P5 Verdant merged (aa3d4a9, saved v62; 7 of 8 spells, Purify waits for P9; hall built in Studio, no signature art; cast sound still needed). P6 Zephyr merged (fffd727, saved v71): 8 spells, Momentum (guard + priority, spent by Sky Sovereign), Wind Veil / Deflection wards with a rest round, Tailwind / Headwind work without initiative. L10 solo Sentinel 83%, Thornlings 89%, Sentinel boss 24%, Colossus 39%; pairs a little low vs L1 packs and the Colossus. Reactions merged (P7b). Still needed: art, cast sound, hall (pending) |
| P7 | Cooperative reactions (Overcharge, Thermal Shatter, ...) | G | Overcharge, Stormguard, Living Bastion + registry merged (c42c5f1, saved v63); Thermal Shatter kept. P7b Wildfire, Thunderstorm, Second Wind merged (53342e1, saved v72): Ember+Zephyr +3-6 points, other rows within noise. Own reaction art is P8 |
| P8 | Presentation: card inspection, status/trap/resource display, telegraphs, art, audio | U, A | In progress. P8a card inspection merged (e021e32, saved v73): SpellDetails panel (cost, targets, effect numbers and rounds, charge, Momentum/Vitality, Fast/Slow, team-ups); desktop hover above the hint, phones hold a card to cover the area above the hand; not seen in Studio or on a phone (HUD H13, H15). P8b status chips + fighter details merged (7b5748f, saved v74): colored chips per row (telegraph first, +N overflow, short words on phones, energy on the name line), hover/hold a row for its details and team-up hints; not seen live (HUD H16, H17). P8c full log + battle summary merged (9309caa, saved v75): tap the top bar for a scrolling log of the whole battle; the banner adds rounds and per-player damage, healing, shielding, team-ups, spells; not seen live (HUD H18). P8d accessibility merged (e22ff7c, saved v76): HUD follows Roblox Text Size (estimated factors, as much as fits: phones 1.05-1.3, tablet/desktop 1.5) and Background Transparency; targets marked "▸", desktop cards name their school; EnemyLight text color; contrast test for every HUD text pair; not seen live (HUD H19). A VFX overhaul prototype merged (a930f7d, saved v85): shared VfxKit + SpellLooks, signature looks for Cinder Bolt, Frost Lance, Static Strike, Bloom, Wind Blade (enemy copies too), sized for the battle camera (STAGE 1.8); Blender mesh set (tools/blender/vfx_meshes.py, art/vfx) uploaded as Model 98144193691761; 9 licensed sounds; seen as still frames in Studio, not live in a fight (motion, shake, phones, multiplayer unverified). P8a2 card zoom merged (f4c2d9d, saved v86): picking a card (desktop: hovering) grows it in its own shape, 1.6x (phones 200 px square), clear of the side panels, hint moved above it; cards say less ("School · targets", one short line per effect, Sets off/Sets up on the grown card only; small desktop cards too); the details panel shows fighters only, card hold removed; Taunt reads "aim at them"; seen as stills in Studio, not with real taps or a mouse; the grown card covers its neighbours. A1 Ember batch merged (c495ed9, saved v93): signature looks for all ten Ember spells (Flame Serpent, Kindle, Inferno Wyrm, Stoke, Hearthfire, Wildfire Mark, Kindled Heart, Phoenix Rite, Purifying Flame; Cinder Bolt reworked) on a shared LookKit: casts gather sparks, hits scorch the dais and cool to char with embers and licking flames, impact size held steady across visual scales; Inferno Wyrm peaks at 118 of 260 parts on three enemies; seen as still frames in Studio Edit (battle camera, reduce motion), not live in a fight. A2 Glacier batch merged (bf91d80, saved v97): signature looks for all eight Glacier spells (Frost Lance reworked, Hailstorm, Rime Shackle, Crystal Barrier, Glacial Bastion, Frozen Guard, Mirror Ice, Winter's Grace): frost flakes etched into the dais, sinking mist, steady cold light; a shield spell's own shields now play its look and sound from the caster (reaction shields stay plain), Winter's Grace has its own cleanse; Glacier spells use the Frost Lance sound; shared helpers moved to LookKit; Hailstorm peaks at 101 of 260 parts on three enemies; seen as still frames in Studio Edit, not live in a fight (shackle size on real enemy models unchecked). A3 Tempest batch merged (fc6fe3b, saved v103): signature looks for all ten Tempest spells (Static Strike reworked, Ball Lightning, Static Hex, Spellbreaker, Storm Charge, Thunderclap, Chain Surge, Conductive Mark, Thunder Drake, Stormbreak for the Stormbound Colossus; Hollow Slam and Hollow Curse reuse them): thunderheads, jagged violet bolts with restrikes, lightning ferns burned into the dais, a lightning drake that dives from under the storm; energy, dispel and mark spells play their look from the caster; Thunder Drake peaks at 181 of 260 parts on three enemies; seen as still frames in Studio Edit (battle camera, reduce motion), not live in a fight (sounds reuse Ember/Glacier/Static ones; SfxCastTempest still has no asset). A4 Verdant batch merged (1999765, saved v108): signature looks for all eight Verdant spells (Nature's Touch, Bloom reworked, Renewal, Life Bond, Sanctuary, Ancient Guardian, Rebirth, Purify): vines that lash and coil, grass and flowers that spring up round a healed ally, pollen, a treant that rises behind the enemy and slams it (Ancient Guardian is now a strike), a lotus for Rebirth; Renewal's regrowth, Life Bond's bond and Rebirth's revive play in their spell's look from the caster (ownStatus), Sanctuary lands with no flight; launch sounds Wind Blade and Bloom; Ancient Guardian peaks at 135 of 260 parts; seen as still frames in Studio Edit (battle camera, reduce motion), not live in a fight (the Revived log line still says "rises from the ashes" for Rebirth). A5 Zephyr batch merged (1b4af01, saved v114): signature looks for all eight Zephyr spells (Wind Blade reworked, Tailwind, Headwind, Wind Veil, Cyclone, Deflection, Gale Force, Sky Sovereign): wind streaks and streamlines, chevrons for speed and slowing, a veil column and a wheel of blades that turn hits (Evade and Deflect triggers play in their ward spell's look), Gale Force tears the enemy's glyph away (a dull fizzle when resisted), Cyclone's storm wheel drops a funnel on each enemy, a winged Sky Sovereign rises behind the enemies, throws a spear and brings a downburst on the row; Momentum gains keep the plain look; Zephyr launch sounds use Wind Blade (SfxCastZephyr has no asset); Cyclone peaks at 106 of 260 parts; seen as still frames in Studio Edit (battle camera, reduce motion), not live in a fight (sounds unheard; the spear is seen end-on from the battle camera). A6 statuses merged (3239486, saved v119): a status VFX framework (StatusFx, with the StatusArt registry) for all 20 statuses including the boss ones: one aura shape per status in the school's skin (color, material, particles), subtle while it lasts, with activation, consumption, expiry and break animations; three crown slots with quieter extras and a 160-part budget against clutter (statuses built in rank order, waiting ones built as room frees); HUD chips draw icons from an original sheet drawn in code to the user's reference (art/vfx/status-icons: editable SVGs, per-icon PNGs, uploaded as Image 115767245784102) with stack and rounds badges, and descriptions that separate damage boosts (Power) from initiative (Haste, Slowed); stuns show until they fizzle; checked by script in Studio Edit (all 20 statuses expiring, used and broken, crowding, 100 auras at the budget, 0 errors), not seen on screen (Studio screen capture timed out) and not live in a fight; the icon sheet was still in moderation review at merge, and the fighter details panel has no icons. A7 telegraphs and reactions merged (4e49bfc, saved v123): while players plan, school-colored markers on every target of each enemy plan (reticle for attacks, triangle for curses, hexagon for shields, cross for heals, a charge with round pips, a red column when it lands this round), stacked up to 3 per target, with aim lines back to the enemy (TelegraphArt, TelegraphFx); a Charging aura on charging enemies that blasts out on release or sputters when broken; a signature look for each of the 7 team-up reactions blending both schools; boss phase surges in the phase's school (Sentinel: Verdant, then Tempest); HUD callouts for team-ups ("Team-up! Overcharge", rim in both schools' colors) and boss phase names; the enemy plan chip shows an intent icon (Attack, Ward, Heal, Hex, Charging: icon sheet v2, Image 116060024763564, which fills the sheet); checked by script in Studio Edit (markers, all reaction and surge looks, the charge aura, the HUD callout and chip icons: 0 errors), not seen on screen (Studio screen capture timed out; tweens don't run in Edit, so fades were checked by timing) and not live in a fight; sheet v2 was still in moderation review at merge. Known: phones with 4 players or 3 enemies already crowd the hand. P8e battle camera merged (9abe8e0, saved v136): one client director (BattleCamera) films each round on the effects' clock without adding time: entry, planning overview (fitted above the hint and cards), caster, attack, impact, creature, area, shield, heal, status, team-up, boss moments (charge, broken, phase, release, stance, vulnerable, reveal), victory/defeat; shot profiles for every spell from its definition and school direction (Ember push-ins, Glacier still, Tempest fast, Verdant graceful, Zephyr sideways, others shared); stays on one side of the action, over the arena floor, clear of obstacles and foreground fighters; Full / Minimal / Off setting in the battle log, saved with progress, plus Roblox Reduced Motion; restores the player's camera when the battle goes (docs/CAMERA.md); 385 tests pass; prototypes played in Studio Edit with stand-ins (0 errors, no fallbacks), not live in a fight, in multiplayer or on a phone; known: on phones P1's caster shot keeps P2 at the frame edge. Next: deck editor |
| P9 | Enemy AI, Hollow Sentinel phases, Stormbound Colossus | G | Done (P9e merged 4a5eb58, saved v68). P9a enemy targeting merged (62843fb, saved v64): finishes kills, spreads planned damage, avoids reflectors. P9b debuffs + cleanse merged (f667eaa, saved v65): Hollow Curse, Smoldering Thorns, Purify, Purifying Flame, Winter's Grace. P9c telegraphs + charged attacks + Initiative layer (off) merged (623e96f, saved v66). P9d Sentinel boss merged (d73bb71, saved v67; Hollow Altar built in Studio): 2 phases, Bramble Sprout summons, Hollow Slam; L10 solo 40-59% (Verdant 13%), pairs 70-84%. P9e Stormbound Colossus merged (4a5eb58, saved v68; Storm Spire built in Studio, Sentinel figure stands in): Offense/Guard stances, storm meter -> charged Stormbreak on all, then Vulnerable; L10 solo 38-70%, pairs 75-78%. Initiative prototype done (G42). Zephyr (P6) merged (fffd727) |
| P10 | Combat alpha: audit, balance matrix, onboarding, external playtest | ALL | In progress. Order chosen by the user: audit, balance, onboarding (a guided first battle, skippable, once per player); the user playtests from docs/COMBAT-PLAYTEST.md and reports. P10a audit merged (d3284aa, saved v125): security, robustness, sync and performance checked (docs/COMBAT-AUDIT.md); soak test of random battles (160 in the tests, a 2,000-battle run clean); fixed a Leave that could hit the rate limit after its seat was freed (a ghost blocking rematches), enemy plan markers staying up through round playback, charge auras returning after their release, and plan markers taking the spell effects' part budget; 362 tests pass; not seen live; phone frame rates not measured. P10b balance merged (ec9fdc5, saved v126): matrix and both bosses re-run; Verdant solo short on damage (level 10: 78% Sentinel, 13% Sentinel boss) and Colossus fights running into the 20-round limit; the user chose Nature's Touch 160-180 (was 140-160) and Colossus Guard 30% (was 40%) with 1150 health (was 1250); level-10 Colossus solos now 65-82%, pairs 80-85%; tables in docs/BALANCE.md. P10c guided first battle merged (71be8c1, saved v127): a new player's first solo Battle Gate or Sentinel Stone fight is against the scripted Training Sentinel (450 health; spark, ward, telegraphed slam, sparks); six tips (welcome, hand, target, energy, enemy plans, team-ups), each once per player, skippable, first 10 battles only; saved as claimed keys; Studio-only GuidePreview attribute for playtests; 374 tests pass; tip panels checked in Studio Edit on desktop and phone sizes; not played live. Next: the user's playtest, then the external playtest |
