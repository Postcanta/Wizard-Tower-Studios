# 2026-12-07 check-in: Arcane Academy

Arcane Academy is a Roblox wizard game with turn-based spell-card combat, co-op adventures and magic schools, with
an original world. Its code, tests and docs are on the
[`arcane-academy`](https://github.com/Postcanta/Wizard-Tower-Studios/tree/arcane-academy) branch.
Latest commit there: `1c275b2`. Each task was built on its own branch (`<role>/<task>-<name>`) and merged in
after the user approved. Project rules and the task list are drafted on `t/T22-project-docs` (not merged yet).

The code is the source of truth: Rojo syncs it into Roblox Studio. Models, maps and effects built in Studio stay in
the place. The game's Studio place is **Wizards**.

## Where it stands
- **P0, setup: all five tasks built and merged** (T00, T01, G00, A00, U00). Live Rojo sync into Wizards works
  (tested today).
- **P1, combat vertical slice: done and approved by you** (after the ALL11 phone and disconnect tests).
  - T10, the battle state machine: built and merged.
  - G10, spells, decks and enemy AI in code: built and merged. Whole battles now play out in tests.
  - T11, connecting battles to players: built and merged. Works in a Studio playtest.
  - U10, the battle screens: built and merged. Works in a Studio playtest.
  - A10, the arena and spell effects: built and merged. Works in a Studio playtest.
  - ALL11, test battles: solo, two players, phones and a disconnect. Fixes merged.
- **P2, adventure slice: nearly done.** Everything is built and merged: saves, items, quests, characters, places,
  progress screens, the academy and Hollowmere Wood, an automated playthrough, and four fixes (G21, T21, U21, G22).
  Left: the live playthrough in Studio and a rejoin test in the published game.

## Done today
- **G00, spells and battle rules:**
  - The six starter spells: Cinder Bolt, Flame Serpent (burn), Frost Lance, Crystal Barrier (shield),
    Static Strike, Thunder Drake.
  - Health, energy, hand and deck sizes, timer, shield and burn limits, turn order.
  - The Hollow Sentinel enemy gets more health and one action per player in two-player battles.
  - A first balance estimate with simple bots: solo players win about 71%, pairs about 78%, in 7-8 rounds.
- **A00, art plan:**
  - An original palette: twilight stone, parchment text, one color per school. Text contrast is tested.
  - The arena layout: player and enemy positions, rune circle, battle camera.
  - An asset list of every model, effect, sound and card image needed. No asset IDs yet.
- **U00, battle HUD:**
  - Phone-first screen layout, checked on five screen sizes (no overlaps, buttons big enough to tap, arena visible).
  - Tap-to-target rules and 14 manual test cases.
- **T10, battle state machine:**
  - Turn phases from start to finish, with a 30-second planning timer. Running out of time counts as a pass.
  - Turn order: players first, then the enemy. The battle stops the moment one side is wiped out.
  - Victory, defeat, and defeat when the round limit runs out.
  - Disconnect and rejoin, rematch when every player asks, and cleanup when everyone leaves.
  - Refuses cheating or broken requests: wrong round, acting twice, acting when defeated, spamming. Each player's
    cards are only ever sent to that player.
- **G10, combat rules:**
  - Shuffled 12-card decks, drawing, and reshuffling the discard pile when the deck runs out.
  - Energy gain each round up to the cap.
  - Spells that check hand, energy and target, then deal damage, shield (absorbs first, capped at 300) and burn
    (up to 3 at once, ticking at the end of each round).
  - A spell aimed at someone who already fell that round finds a new target.
  - Enemy AI: shields itself when hurt, otherwise casts its strongest affordable attack, usually at the weakest
    player.
  - The balance simulator now plays real battles through the actual game code. Solo stayed at about 69% wins.
    Pairs dropped to 48%, because the AI picks on the weakest player, so the enemy's extra health in two-player
    battles went from 450 down to 250. Pairs now win about 74%, in about 6 rounds.
- **T11, connecting battles to players (server side):**
  - Network messages created when the server starts; each player only gets what they may see (their own hand,
    their own refusals).
  - Every request goes through a spam limit, then a shape check, then the battle rules.
  - Starting a battle: players use a start point in the arena; the first opens an 8-second window for a friend.
  - Leaving keeps your seat, so rejoining the server puts you back in your battle.
- **U10, battle screens:**
  - Your hand of cards, with cards you cannot afford marked and explained when tapped.
  - Tap a card, then tap a target in the party or enemy panel. Tap an all-enemy spell twice to cast it. Pass button.
  - Round, phase and timer (turns amber, then red, near the end), health, shields, burns, energy and who is ready.
  - A short battle log in plain words, refusals explained, and a Victory or Defeat banner with Rematch.
  - The screen logic is tested (14 new tests). Tapping targets in the 3D arena comes later.
- **A10, arena and spell effects:**
  - In Wizards, ahead of the spawn: a stone arena with a glowing rune circle, two player daises, an enemy dais,
    six lantern pillars, and the Battle Gate where players start a battle. A block-figure Hollow Sentinel and six
    effect templates. All placeholders made of plain parts.
  - The arena is rebuilt from code (`tools/studio`). The first build had pillars and the gate in the battle
    camera's view; they moved, and a test now keeps the view clear.
  - Effects: fireballs, ice shard, lightning from above, shield bubble, hit flashes, burn flames, enemy fade.
    During a battle the camera moves behind the players and each player stands on their dais.
  - Sounds are wired but silent until real sounds are picked in Roblox.
- **Checks run after merging A10:** format clean, lint 0 errors and 0 warnings, 109 of 109 tests pass, Rojo build
  succeeds.
- **Checks run after merging U10:** format clean, lint 0 errors and 0 warnings, 100 of 100 tests pass, Rojo build
  succeeds.
- **First test battle in Wizards (solo Studio playtest):**
  - Rojo synced all 23 scripts into Wizards after Rojo was given the Script Injection permission in Studio.
  - The server and client started cleanly. Using the Battle Gate started a battle: the camera moved behind the
    player, the character stood on its dais, and the Hollow Sentinel appeared on its dais.
  - Cards, targeting, the timer, health, energy, the battle log and the Defeat banner all worked. Spells hit for
    the right amounts and the effects played (lightning and hit flashes were seen).
  - The battle ended in a defeat in round 5, partly because the first rounds ran out of time while the test
    clicks were being lined up. After the rematch window the camera, walking and the HUD went back to normal.
  - No errors from the game code. Errors in the Output came from another plugin (Building Tools).
  - Three small things found: on wide screens the Battle Gate showed at the edge of the battle view; the cards
    covered the player daises; HUD parts had no names, which made automated testing harder.
- **Playtest fixes (merged):**
  - New battle camera, a little further back and lower: the players now stand above the cards and the enemy
    below the top bar. A test checks this on six screen sizes, from a small phone to a big monitor.
  - The Battle Gate is hidden on your screen during a battle and comes back afterwards.
  - HUD parts have names (Card1, EnemyRow1, PassButton, ...).
  - Checked in a second playtest in Wizards: all three fixes work, no game errors. Format and lint clean,
    110 of 110 tests pass, Rojo build succeeds.
- **Wizards saved** to Roblox (version 8) with the arena and the synced code.
- **Second test battle, two players (Studio local server with 2 players):**
  - Both players used the Battle Gate within 8 seconds and landed in the same battle, one on each player dais.
    The Hollow Sentinel had 1100 health (850 + 250 for the second player) and acted twice per round.
  - Each player saw only their own hand. The "ready" tick and "Waiting for Player2..." showed on the right screens.
  - Player1 shielded Player2 with Crystal Barrier, and the shield blocked the next hit (0 damage, 103 blocked).
    Player2's Frost Lance hit the Sentinel for 178. Shield bubbles, lightning, fireballs, ice shards and hit
    flashes all played on Player2's screen.
  - No errors from the game code on the server or either player.
  - Clicks on the middle of an enemy panel (where the health bar is) never selected it in the test tool. Checked
    by hand: tapping there works, so it was the test tool, not the game.

- **Phone-screen test battles (Device Simulator, Galaxy A06 705x338 and iPhone 17 Pro 750x381):**
  - The battle started from a tap on the gate prompt and ran with no errors from the game code on either phone.
  - Found: card names broke mid-word (cards were only 69 px wide), health ("700 / 700") and the status line
    were clipped, the movement thumbstick stayed on screen in battle, the hint was hard to read over the
    character, and the game allowed portrait although the HUD is landscape only.
  - Fixed on branch `u/ALL11-phone-fixes`: square cards on phones with the name under the cost badge,
    wider side panels and taller phone rows, the hint between the side panels with an outline, touch
    controls hidden during battle, landscape only. Format clean, lint 0 errors and 0 warnings, 118 of 118
    tests pass, Rojo build OK. Merged into `arcane-academy` and synced to Wizards (landscape only set in
    StarterGui by hand until Rojo reconnects). Checked again on both phones: every label fits, card names read
    in full, no thumbstick in battle, no errors from the game code.

- **Disconnect test battle (Studio local server, 2 players):**
  - Player2 left mid-round. Player1 saw "Player2 (away)" at once, the round still ended on time with
    Player2 passing, and round 2 started. No errors from the game code.
  - The Sentinel kept attacking the away player (Player2 went from 700 to 425 while gone).
  - Rejoining the same battle needs the same player coming back, which Studio test servers cannot do (each
    test player gets a new id). The automated tests cover it (seat kept, hand sent again on rejoin); the
    first live check is in the published game with two people.

- **G20 part 1, player progress and saves (merged):**
  - Three schools (Ember, Glacier, Tempest), picked once. Levels 1 to 10, spells unlocking by level (sooner in
    your own school), deck rules (6 to 16 cards, at most 3 of a spell), starter decks, one currency: Glimmer.
  - Saves: a profile is open on one server at a time, so hopping servers cannot copy or lose progress. Autosave
    every minute, save on leave and on shutdown. Old saves are upgraded; newer ones are never overwritten.
  - Format clean, lint 0 errors and 0 warnings, 135 of 135 tests pass (25 new), Rojo build OK.
  - Studio playtest with real saves (Wizards already has API access): a save is made on first join and
    locked to that server, loaded again on the next playtest with nothing lost.
  - Found: after one stop the save stayed locked, because the server closed before the leave-save finished.
    That would have blocked the player from loading for 10 minutes. Fixed on `g/G20-save-on-close`, merged:
    (shutdown waits for saves under way; in Studio a new playtest takes over an old playtest lock).
    137 of 137 tests pass, with regression tests.
  - Checked in Studio after the fix: the next playtest took over the leftover lock at once and kept the save.
    Three of four stops then released the lock; the first still showed it (maybe a cached read, Roblox caches
    save reads for a few seconds). The next playtest takes any leftover over at once, so this cannot block
    you in Studio; on live servers the regression test covers it.

- **G20 part 2, items, quests and rewards (merged):**
  - 8 items: equipment for hat, robe, boots and wand (with level and school limits, health and power
    bonuses) and a Hollow Shard that drops from Sentinels.
  - A 4-quest line with 3 characters (Professor Sorrel, Archivist Quill, Warden Bramble), from the academy to
    Hollowmere Wood and the Sunken Ruins, with dialogue. Quest rewards can only be paid once.
  - Winning a battle pays 45 XP, 12 Glimmer and a 50% chance of a Hollow Shard. Losing pays nothing.
  - Saves move to version 2 (inventory, equipment, quests); version 1 saves upgrade.
  - Rules only: nothing in the game pays or shows these yet. That is T20 (paying rewards after battles,
    quest progress from the world) and U20 (the screens).
  - Format clean, lint 0 errors and 0 warnings, 147 of 147 tests pass (10 new), Rojo build OK.
  - Synced to Wizards: a playtest upgraded the save to version 2, no errors from the game code.

- **T20 part 1, rewards and saved decks in battles (merged):**
  - Winning a battle now pays XP, Glimmer and drops into the save, once per player per fight. Players who
    left before the end get nothing. A rematch is a new fight. Wins also count for "defeat" quests.
  - Battles use each player's saved deck once they have a school, plus their equipment's health and power.
  - The server answers requests to pick a school, set a deck and equip items, checking every one. No
    request can pay anything. Each player is sent only their own progress.
  - Format clean, lint 0 errors and 0 warnings, 155 of 155 tests pass (8 new), Rojo build OK.
  - No screens show this yet (U20). Talking to characters and entering places come with the world (A20).
  - Studio playtest on your save (real saves): your progress arrived when you joined. One battle lost (the
    Sentinel was down to 98): counted as a loss, nothing paid. A rematch won with 11 health left: 45 XP,
    12 Glimmer and a Hollow Shard, saved and unlocked after stopping. No errors from the game code. Your test
    save now has those, plus 1 win and 1 loss. I did not pick a school for you (that choice is permanent).

- **U20 part 1, progress screens (merged and synced to Wizards):**
  - A progress badge (level, Glimmer, XP bar), reward and level-up messages after battles, and the
    reason shown when the server refuses something.
  - A school picker that opens for players without a school. Tapping a school only selects it; it is saved
    only after Confirm, because the choice is permanent. "Decide later" is allowed.
  - A spellbook: build your deck from unlocked spells (with the deck rules shown) and equip items.
  - Hidden during battles. Format clean, lint 0 errors and 0 warnings, 160 of 160 tests pass (5 new),
    Rojo build OK.
  - Checked in a Studio playtest on desktop, Galaxy A06 and iPhone 17 Pro: the picker opened by itself,
    "Decide later" closed it, the badge showed Level 1, 45 / 100 XP and 12 Glimmer, the spellbook opened
    with both tabs, and the Items tab listed the Hollow Shard. On both phones no text is cut off and every
    button is at least 44 px. No errors from the game code. No school was picked on your save.
  - Found: on desktop the picker and spellbook stretched across the whole screen (their size limit was
    wiped on each redraw), and the picker showed the same starting spells for Ember and Glacier, so the
    choice looked empty. Fixed on `u/U20-picker-fixes`, merged and synced: the size limit stays, and each
    school now shows the spells it gets sooner (for example Flame Serpent at level 3, others 5). The new
    wording was tried on the A06 first and fits. 160 of 160 tests pass. Checked again on desktop: the picker
    (760 x 420) and spellbook (720 wide) sit in the middle of the screen, and all three school texts fit.
  - Not yet seen: deck editing and saving (needs a school), and the reward message after a battle.

- **T20 part 2, characters, quests and places (merged and synced to Wizards):**
  - Talking: using a character's prompt counts as talking to them. It moves "talk to" quest steps on and
    sends that player what the character says (greeting, plus quests to offer, follow up or complete).
  - Accepting and handing in quests work only within 2 minutes of talking to the right character, so
    nobody can take or finish a quest from across the map. Quest rewards are paid once, on hand-in.
  - Places: the server checks every half second which place each player is in; walking into one moves
    "go to" quest steps on.
  - Characters and places are objects built in Studio (A20) with a tag and an id. None exist yet, so
    nothing happens in Wizards until A20, and there is no dialogue screen yet (U20 part 2).
  - Format clean, lint 0 errors and 0 warnings, 162 of 162 tests pass (2 new), Rojo build OK.
  - Studio playtest with a stand-in Professor Sorrel and a stand-in Hollowmere Wood, made only inside the
    playtest (gone when it stopped, nothing saved to the place): using the prompt sent the greeting and
    the First Lesson offer; accepting worked and the reply showed the quest as under way; handing in early
    was refused ("quest is not finished"), and so was taking a quest from the wrong character. Walking into
    the place ran with no errors (no active quest needed it, so nothing changed). No errors from the game code.
  - Your save: it already had Ember picked before this test (I did not pick it). The test accepted First
    Lesson on it, which is now under way. The save lock was released when the playtest stopped.

- **U20 part 2, talking and quest screens (merged and synced to Wizards):**
  - A dialogue panel when you use a character: their greeting, then the quests they have for you. Read
    an offer page by page and Accept, or hand in a finished quest.
  - A quest log (Quests button, once you have a school): what is ready to hand in, under way, new and done,
    with what to do next for each ("Talk to Archivist Quill", "Defeat Hollow Sentinel (1/3)").
  - A tracker line under the badge, and messages for a quest accepted, each step done, and a quest finished.
  - Format clean, lint 0 errors and 0 warnings, 164 of 164 tests pass (2 new: the whole First Lesson played
    through the real server code and these screens), Rojo build OK.
  - Checked in Studio on desktop and the Galaxy A06 with a stand-in Professor Sorrel made only inside the
    playtest: the badge shows Quests and the tracker ("First Lesson: Talk to Archivist Quill"), the quest
    log lists First Lesson as under way, using Sorrel opens her greeting with "First Lesson (under way)"
    and Goodbye (the quest log closes), her follow-up line and Back work, and Goodbye closes the panel. On
    the A06 no text is cut off and every button is at least 44 px. No errors from the game code. Your save
    did not change (still First Lesson under way, 45 XP, 12 Glimmer); the lock was released.

- **A20, the academy and Hollowmere Wood (merged and synced to Wizards; world built and saved):**
  - Academy Courtyard around the spawn (plaza, fountain, Professor Sorrel facing the spawn, an east gate
    and a lantern path), Academy Library to the west (shelves, Archivist Quill), Hollowmere Wood to the east
    (16 trees, Warden Bramble at the entrance, the Sentinel Stone where the path splits), and the Sunken
    Ruins past the stream (broken pillars, glowing carvings). Plain-part placeholders, like the arena.
  - Each character has a Talk prompt and a name tag; each place has an invisible zone; the Sentinel Stone
    starts a Hollow Sentinel battle like the Battle Gate. After a battle, players go back to where they
    started it (so a fight from the wood returns you to the wood).
  - Built from code (`WorldBlueprint`, rebuilt with one script), 115 parts and 16 lights. Tests check that
    every character and place exists once in the right spot, nothing blocks the spawn or the paths, zones
    stay off the arena, and the budget. Format clean, lint 0 errors and 0 warnings, 168 of 168 tests pass
    (4 new), Rojo build OK. Docs: docs/WORLD.md.
  - In Wizards: `Workspace/World` is built (one undo step). A playtest found all 3 characters, all 4
    places and the Sentinel Stone tagged, with no errors from the game code. One courtyard screenshot
    looked right; the rest could not be taken because the Studio window was minimized (the game view was
    1x1). Your save did not change. Wizards saved to Roblox with the world (version 18; not published).
- **ALL20 part 1, the adventure played through by a test (merged, 323539c; tests and docs only, nothing changes in Wizards):**
  - A new test plays the whole adventure alone, once per school, through the real server and screen code:
    pick a school, all four quests, gear, a deck rebuild at level 2, and Sentinel fights from the stone
    (Rematch, then back to the stone). Walking and talking use the real places in `WorldBlueprint`. All three
    schools finish at level 5 with 273 Glimmer, winning 4 of 4 or 5 fights. 171 of 171 tests pass (3 new),
    format and lint clean, Rojo build OK.
  - The balance report (`lune run tests/balance/report`) now also tries the starter decks. Ember and Glacier
    starters win 0% against the Sentinel, alone or with two players. Tempest wins 29% alone and 43% with two.
  - `docs/PLAYTHROUGH.md`: the step-by-step list for the live run in Studio, with what each screen should show.
  - Nothing was changed in Wizards or on your save.

- **Your answers to the open questions (recorded):**
  - Names: keep them for now. I'll remind you to rename them later.
  - Disconnected players can't be attacked.
  - 700 health and 2 energy per round stay. Both grow later with clothing and levels.
  - Starter decks: add a hint rather than change the numbers.
  - Battles get a Leave button.
- **School balance check (balance sim, solo / two players; the bot plays simply, so read these as rough):**
  Starter decks: Ember 0% / 0%, Glacier 0% / 0%, Tempest 25% / 43%. With a damage deck at level 2:
  Ember 51% / 82%, Glacier 62% / 92% (Frost Lance at level 2), Tempest 51% / 82%. Level 4: all about 61% / 92%.
- **Three fixes, merged and synced to Wizards (0f21191; 175 of 175 tests pass, not yet tried live):**
  - G21 `g/G21-safe-when-disconnected`: enemies only target connected players. Spells aimed at a disconnected
    player hit someone else, their burns pause until they're back, and it's a defeat when nobody still
    connected is standing.
  - T21 `t/T21-leave-button`: the result banner has a Leave button next to Rematch. Leaving closes the battle for
    you at once and puts you back where you started. The others keep their rematch. You can't leave mid-fight.
  - U21 `u/U21-deck-hint`: a level-up names the new spells and says to add them in the Spellbook. The
    Spellbook button gets a NEW tag and opens on the deck, and new spells are tagged NEW. A defeat suggests more
    attack spells, and Bramble's Sentinel offer says to fill your Spellbook.

- **Starter deck options (balance sim; no game change yet; win rates solo / two players of the same school):**
  Today Ember and Glacier have the same starter deck and both win 0% / 0%. Tempest wins 27% / 41%.
  The fix that makes schools different: give each school its own spell at level 1 (Flame Serpent for Ember,
  Frost Lance for Glacier; today they unlock at levels 3 and 2), then:
  - Option 1, 7 cards: Ember Serpent 2, Bolt 3, Barrier 2 (58% / 49%). Glacier Lance 3, Bolt 2, Barrier 2
    (32% / 73%). Tempest Strike 3, Bolt 3, Barrier 1 (43% / 67%).
  - Option 2, 6 cards: each school's spell 2, Bolt 3, Barrier 1. Ember 54% / 49%, Glacier 37% / 84%,
    Tempest 33% / 66%.
  - Cost: Ember would get nothing new at level 3 and Glacier nothing new of its own at level 2, so those levels need
    something else later. Two Embers do worse together than one alone: burns stop stacking at 3 per enemy.
  - Gear (wand, hat) isn't counted, so real players do a little better.
- **T22, project rules and task list (branch `t/T22-project-docs`, not merged yet):** `CLAUDE.md` (the game, the
  source of truth, roles, how we work, Studio and save rules, your design decisions, check-in notes) and
  `BACKLOG.md` (every task by milestone with its status, next tasks, and a table for assigning the four roles).

- **G22, starter decks per school (you picked option 1; merged and synced to Wizards, 1c275b2; not tried live yet):**
  - Each school now gets its own spell at level 1: Ember Flame Serpent (was level 3), Glacier Frost Lance (was
    level 2). Tempest already had Static Strike.
  - Starter decks (7 cards): Ember Serpent 2, Bolt 3, Barrier 2. Glacier Lance 3, Bolt 2, Barrier 2. Tempest
    Strike 3, Bolt 3, Barrier 1. Balance sim, alone / two of the same school: Ember 59% / 45%, Glacier 34% / 74%,
    Tempest 43% / 68% (was 0% for Ember and Glacier).
  - The playthrough test now also runs each school without touching the deck: all three finish the adventure
    (4 wins in 4 to 8 fights). 178 of 178 tests pass, format and lint clean, Rojo build OK.
  - Players who already picked a school keep the deck they have (your save's Ember deck doesn't change), but
    Ember players can add Flame Serpent at once.


- **Morning batch while you were away (all merged into `arcane-academy`, synced, built in Wizards and saved as
  version 23; nothing published; 181 of 181 tests pass, format and lint clean, Rojo build OK):**
  - **G24, Thornling packs:** a second start stone, the **Thornling Thicket**, sits on a short path south of the main
    path in Hollowmere Wood (about x 110, z -24). It starts a fight with two Thornlings (three with a friend), small
    bramble creatures: 400 health (+250 per extra player), each acts once a round and hits 25% softer. The arena has
    three enemy daises now. Win: 40 XP, 15 Glimmer, 60% chance of a Thorn Bundle; it doesn't count for the Sentinel
    quests. Sim with starter decks, alone / two of a school: Ember 45% / 68%, Glacier 64% / 99%, Tempest 59% / 80%.
    Not tried live yet (PLAYTHROUGH step 5b).
  - **G25, burn limit:** the limit of 3 burns now counts per caster, so two Embers keep their own burns. The sim shows
    this is not why two Embers do worse together (45% -> 46%, and 46% with no limit at all). The cause is Ember's
    slow damage against a Sentinel that acts twice a round. Two levers found: a front-loaded Flame Serpent (duo 64%,
    but solo 71%), or +1 starting energy (duo 72%; see G26).
  - **G27, empty levels (proposal, your pick):** `docs/proposals/G27-level-unlocks.md`. A: one new spell per school
    at level 3. B (recommended): a spell or perk at every level, with level-4 signature spells for Ember and Glacier.
    C: gear instead of spells.
  - **G26, health and energy growth (options, your pick):** `docs/proposals/G26-health-energy-growth.md`, with sim
    numbers. Health is strong (+50 health is about +10 to +15 points of win rate). +1 starting energy only helps Ember
    today. A: gear only. B (recommended): +10 health per level and +1 starting energy at level 5. C: Wizard101-style
    big curve.
  - **ALL22, cleanup:** HUD.md no longer promises things the HUD doesn't do yet (card shake, hover details, tapping
    figures in 3D, reduce motion). README covers the world, balance and playthrough tools. The game's Output in Studio
    is clean; the only errors there come from the Building Tools plugin, not the game. Note: the branch is named
    `all/ALL21-cleanup` by mistake (ALL21 is the rejoin test).
  - Also fixed in G24: using the same start point twice no longer restarts your lobby wait.

- **G26, health and energy growth (you picked option B; merged 24aa350, synced, Wizards saved as version 24; not
  tried live yet):** +10 max health per level after the first (+90 at level 10) and +1 starting energy from level 5,
  on top of gear. The Spellbook's Items tab starts with "In battle: health · energy at the start · power", and the
  level-up message names the growth. Sim, Sentinel with starter decks, alone / two of a school, level 1 -> 5 -> 10:
  Ember 59/46 -> 83/80 -> 91/90, Glacier 34/74 -> 42/85 -> 55/94, Tempest 43/68 -> 50/77 -> 61/84. This also fixes the
  two-Ember problem from level 5. 183 of 183 tests pass.

- **G27, something new at every level (you picked option B; merged d5dd441, synced, Wizards saved as version 25;
  not tried live yet):** five new spells, all placeholder names. Tempest Ball Lightning (level 2). Ember Kindle and
  Glacier Hailstorm (3). Ember Inferno Wyrm and Glacier Glacial Bastion (4; a team shield, a new kind of target).
  Adept's Robe at level 6, Scholar's Hat at 9, and a "Master of <school>" title on the badge at 10. Sim at level 4,
  new-spell deck vs starter deck, Sentinel alone: Ember 57% (68%), Glacier 64% (40%), Tempest 57% (49%); Thornlings
  alone: 72%, 84%, 88%. 187 of 187 tests pass. Saves already past level 6 or 9 don't get the robe or hat (G28 idea).

- **Afternoon batch while you were away (you approved; merged a1d6eae, synced, Wizards saved as version 26; 193 of 193
  tests pass):**
  - **Smoke test in Studio (no code change):** started a play session. Your save was untouched (no fight finished,
    nothing paid, no deck saved). The game loads with no errors. On the server, a scripted 2-player Thornling fight
    with every new spell ran to the end with the right enemies (3 Thornlings at 650 health), health 740 and energy 3
    from level growth, and the right reward key. On your client, a test fight placed 2 Thornlings on the E1 and E2
    daises and stood you on your dais, with no errors on either side. Not seen: the HUD and effects, because Studio
    wasn't drawing frames (window minimized or covered), so screenshots timed out. The thicket's prompt also never
    showed for the same reason.
  - **G28 (`g/G28-level-reward-catchup`):** saves already past level 6 or 9 get the robe or hat they missed, once,
    when they load, shown as a reward message. Tests 189.
  - **U22 (`u/U22-hud-extras`):** tap or click a figure in the arena to target it; a refused or unaffordable card
    shakes; with Roblox's reduce motion on, no timer pulse and no shake. Tests 190. Checklist in `docs/HUD.md`.
  - **A21 prep (`a/A21-sound-prep`):** a volume per sound, the arena ambience loop (listed but never played before),
    and `docs/SOUNDS.md` on how to add a sound. No sound IDs added: they need your pick.
  - All three merge cleanly together: 193 of 193 tests pass.

- **A22, enemy figures (`a/A22-enemy-models`, you approved; merged 48d9a7e, synced, Wizards saved as version 29;
  194 of 194 tests pass):** the Hollow Sentinel and Thornling are now 3D meshes made with Roblox Studio mesh
  generation, kept in `ReplicatedStorage/Assets/EnemyArt` (the arena script leaves that folder alone). If one is
  missing, the battle uses the old block figure. Not seen yet: which way they face in a battle (Studio was not drawing).

- **A24 stages 1-2, world art (`a/A24-world-art`, you approved; merged a46710c, synced, Wizards saved as version 34;
  197 of 197 tests pass):**
  - **Terrain:** grass ground, a leafy forest floor, cobblestone and dirt paths, a stream with sandy banks and water,
    and hills around the edge. The baseplate is hidden under the ground as a safety floor.
  - **Generated models:** fountain, gate pillars, lamp posts, library roof, bookshelves and reading desk, placed over
    the old blocks. The blocks are now invisible but still collide and carry the prompts and lights.
  - **Enemy fix:** generated models face +Z, so the A22 enemy figures had been standing backwards. They are turned
    around in Wizards.
  - **Checked:** in a short play session (no fight, save untouched) the character stood at the right height everywhere.
  - **Not seen yet:** how any of it looks, because Studio was not drawing.
  - **Next:** stage 3 (the wood and ruins), stage 4 (characters), stage 5 (arena).

- **A24 stage 3, the wood and ruins (`a/A24-world-art-3`, you approved; merged 07bfac8, synced, Wizards saved as
  version 37; 197 of 197 tests pass):**
  - **The wood:** 16 generated trees (oak and birch, alternating), the rune-carved Sentinel Stone, a vine-wrapped stump
    and 4 thorny bushes at the Thornling Thicket, and 6 glowing mushroom clusters.
  - **The ruins:** broken columns, a fallen column and the carved rune slab.
  - **How it fits:** art spots can now be scaled. The old blocks stay as invisible colliders with their prompts and
    lights.
  - **Worked around:**
    - The "fallen column" generation came out as a thin sliver, so the broken column mesh is laid on its side instead.
    - One stump prompt was blocked by Roblox's content filter; a plainer prompt worked.
  - **Not seen yet:** how it looks.

- **A24 stage 4, the characters (`a/A24-world-art-4`, you approved; merged 408cbd6, Wizards saved as version 39):**
  generated figures for Professor Sorrel, Archivist Quill and Warden Bramble, standing where their block robes were,
  with the same facing. Their talk prompts are unchanged. Not seen yet; they don't move yet.

- **A25, the school halls (`a/A25-school-halls`, you approved; merged 89c1d2a, synced, Wizards saved as version 42;
  198 of 198 tests pass):**
  - **What:** walk-in halls on the diagonals around the courtyard: Ember (south-west, sandstone, chimney, braziers),
    Glacier (north-west, marble, ice spire, frost crystals), Tempest (south-east, dark slate, 30-stud tower, floating
    rune stones). Each is 22 × 22 and 16 tall, with a doorway facing the courtyard, a cobblestone walk, a dais with the
    school orb, lamps, banners and a sign. The north-east corner is kept for the greenhouse (A28).
  - **Also:** three hills moved out of the way; the world budget raised to 450 parts and 40 lights.
  - **Checked:** in play mode (no fight, no NPC talk) the character walked through each door onto each hall floor.
  - **Not seen yet:** how it looks.
  - **Next:** A26 Grand Library, A27 Great Hall with clock tower, A28 dorms, potions classroom and greenhouse, then the
    arena art.

- **A29, casting runes (`a/A29-casting-runes`, you approved; merged 9c760af, synced; 200 of 200 tests pass):**
  - **Why:** you asked to focus on combat, with casters drawing their school's symbol instead of casting instantly;
    you chose "the character draws it" over tracing it yourself.
  - **What:** before each spell goes off, the caster draws their school's rune in the air above and in front of them
    (Ember flame, Glacier crystal, Tempest bolt; our own shapes). A glowing tip traces it over 0.9 seconds; a
    player's right hand reaches for the tip with a thread of light; then the rune flares and fades as the spell
    flies. Enemies draw runes too. Reduce motion shows the rune whole. Presentation only; the server is unchanged.
  - **Found in the Studio check:**
    - Your avatar uses Roblox's newer joints, which scripts can't turn, so the arm uses an IKControl (works on every
      R15 avatar).
    - The rune was hidden behind the player from the battle camera, so it now sits above the head.
    - The full-glow line looked beige in daylight, so it is now solid school color.
    - Terrain grass grows through the arena floor (A30, next).
  - **Not seen yet:** in a real fight (checked in a play session on a dais, with no fight, to keep your save as is).
  - **Wizards save:** Roblox refused the version save for a while ("rate limit exceeded for place uploads"), so you
    saved Wizards yourself.
  - A26 (Grand Library) is on hold.

- **A30, arena grass (merged d02bba0):** grass no longer grows through the arena, plaza, ruins, library or the school hall floors. The ground under them is now Cobblestone.
- **G29, new spell mechanics (merged f7d73af, Wizards saved as v45):**
  - **New spells:** Stoke (Ember, the next spell does +40%), Hearthfire (Ember, heals 180), Rime Shackle (Glacier, damage plus a freeze that costs the target its next turn, no refreeze the round after), Static Hex (Tempest, the target's next spell does −40%).
  - **School weaknesses:** enemies take +10% from schools they're weak to (Sentinel: Glacier and Tempest; Thornling: Ember). "Hit all enemies" already existed.
  - **Sim win rates:** prototype deck 1p 74% (was 61%), 2p 83% (was 70%). Starter decks vs the Sentinel: Ember 59, Glacier 69, Tempest 62 (were 59/34/43).
  - **Not seen yet:** a real fight in Studio. The new spells' effects are placeholders.

- **A31, looks for the G29 spells (merged 6eac51b, Wizards saved as v46):**
  - **Fix:** Stoke and Static Hex used to show burn flames on whoever had them.
  - **When a spell lands:** Hearthfire raises a green column of light. Rime Shackle bursts ice spikes out of the ground (grey cracking ice if resisted; the ice shakes when a frozen enemy loses its turn). Stoke spirals embers up the ally. Static Hex slams a violet ring down on the target.
  - **While it lasts:** frozen targets sit in an ice cage, Stoke shows an ember ring at the feet, and Static Hex shows a violet triangle with sparks falling.
  - **Not seen yet:** the one-off effects in a real fight. The lasting looks were previewed on the arena daises.
  - **From now on:** combat only, at your request.

- **U23, hits land with the effects (merged dc18d5c, Wizards saved as v47):** you asked for damage to happen when the spell reaches its target, not on click.
  - **Battle screen:** health, shields, statuses and log lines now change when each spell's effect lands. The arena's status looks follow the same timing.
  - **Rounds:** play one after another. Cards stay locked while a round plays, and the Victory/Defeat banner waits for the final blow.
  - **Timers:** the server adds the effect time (up to 20 s a batch) to the planning timer and the rematch window.
  - **Checked:** the client loads in play mode with no errors from our scripts. The only errors were from a Building Tools plugin in Studio.
  - **Not seen yet:** in a real fight.

- **Combat directive V2 started (P0/P1).** Tasks are in the backlog. The plan's A30 is A32 here, because A30 was already used.
  - **G30/G32, balance baseline** (branch g/G30-balance-baseline): a seeded matrix of every solo school and two-player pair against both enemies, at level 1 and level 10. It runs in about 8 seconds and is recorded in `docs/BALANCE.md`.
  - **G31, two-player Ember** (branch g/G31-ember-pairs): Flame Serpent now hits for 120-140 and burns 70 for 2 rounds. Ember solo went from 58% to 70%, and Ember + Ember from 72% to 83%.
  - **T30, round flow** (branch t/T30-round-flow): an automated test plays seeded battles from server to screen. It checks that the effects add up to the server's numbers, that timers wait, that freezes don't chain, and that cards lock during playback.
  - **G33 (merged bfbedc1, Wizards v49):** enemies now cast their own copies of the four shared spells (no change by itself). Player Static Strike 75-255 (was 60-260): Tempest solo 62% -> 66%. Level 10 waits for enemies that grow with level (P9).
  - **G35 (merged 89c6a8b, Wizards v50):** new Dispel effect and Spellbreaker (Tempest, 2 energy: breaks shield and boost, then 80-100). Level 1 unchanged; level 10 Tempest 84% / 90%. G34 cleanse waits for P9 (no enemy debuffs yet).
  - **G36 (merged bb87842, Wizards v51):** new trap effect (Mark) and Wildfire Mark (Ember, 1 energy: 30-40, then the next spell damage to the target is 50% bigger). Level 1 and the matrix unchanged (the level-10 Ember deck is full); swapped in for Kindle, solo Ember 80% -> 85% vs the Sentinel.
  - **G37 (merged fd7061f, Wizards v52):** new taunt effect and Frozen Guard (Glacier, 2 energy: 150 shield on an ally, who draws enemies' single-target spells this round and next). About even with a plain shield in the sim (it moves damage, does not cut it); level-10 Glacier solo 93% -> 86% from deck dilution. Tune live.
  - **G38 (merged 8028a69, Wizards v53):** new reflect effect and Mirror Ice (Glacier, 2 energy: 100 shield on an ally; half of each spell hit goes back to the caster, up to 120; never reflected twice, burns do not trigger it). Even trade for Glacial Bastion in the sim (within ~3 points); matrix unchanged (deck full).
  - **G39 (merged 4189ca3, Wizards v54):** new energy effect and Storm Charge (Tempest, 1 energy: you or an ally gains 3 energy now, up to the max of 8). Even trade for Static Hex in the sim (within ~3 points); matrix unchanged (deck full). Charging an ally needs live play to judge.
  - **G40 (merged a43f91b, Wizards v55):** first cross-school reaction, Thermal Shatter: a Glacier hit on a burning target ends its burns and deals 125% of what was left at once. Only Ember + Glacier changes: level 1 vs Sentinel 84% -> 87%, 6.3 -> 5.0 rounds (inside the pair range).
  - **G41 (merged 5da6cee, Wizards v56):** new regeneration effect and Kindled Heart (Ember, 2 energy: an ally heals 80 at the end of each round for 3 rounds). Raised from 60 (too weak in the sim). Swapped for Stoke: solo Ember vs Sentinel 80% -> 85% at level 10; Ember + Ember lower from losing Stoke.
  - **G42 parked until P9** (players always act before enemies, so initiative has nothing to change yet).
  - **G43 (merged c682942, Wizards v57):** new interrupt effect and Thunderclap (Tempest, 3 energy: 40-50, the enemy's next spell this round fizzles). Freezes and interrupts share one rest so an enemy can't be kept from acting. Raised from 2 energy (too strong); solo Tempest vs Sentinel 84% -> 92% at level 10, revisit in P9.
  - **G44 (merged f783b74, Wizards v58):** new revive effect, fallen-ally targeting and Phoenix Rite (Ember, 4 energy: a fallen teammate back with 30% health, once per ally per battle). Lifts Ember + Ember 91% -> 96% at level 10; solo unchanged. All buildable P2 effects are done; G34 and G42 wait for P9.
  - **P3 Tempest spells (merged cc52fd7, Wizards v59):** Chain Surge (2 energy, 130-150, +50% on a burning, marked, frozen, stunned or weakened enemy; retuned from 80-100 doubled, which dropped solo Tempest to 70%) and Conductive Mark (2 energy, +40% mark on every enemy). Matrix: Tempest solo 84%->85% Sentinel, 90%->93% Thornlings. 224 tests pass. Not playtested in Studio.
  - **P4 school framework (merged 6d28674, Wizards v60):** SchoolConfig registry (name, picker text, role, colors, title, starter deck, cast sound, default attack look; optional resource/passives reserved). Progression lists, Palette, picker blurbs and the picker read from it; spells without a visual use the school look. SchoolConfig.spec checks every school is complete and bot-playable. Matrix identical; 228 tests pass. Picker not checked in Studio.
  - **P5 Verdant (merged aa3d4a9, Wizards v62):** fourth school, 7 of 8 spells (Purify waits for P9): Nature's Touch, Bloom, Renewal, Life Bond (new: share 50% of enemy hits on an ally), Sanctuary, Ancient Guardian, Rebirth; Vitality charges (60 healed each, cap 3, +20%/charge on empowered spells). First draft had only 1-energy starters (0% solo); retuned to 2-energy core. Matrix: solo 82%/79% (L1/L10 Sentinel), 69% vs packs at L10 (others 88-94%), pairs 79-94%; P9 revisit. Also fixed a planning-timer bug (timer ignored playback still showing from the previous round). Verdant Hall built in Studio (delta build, terrain refilled, Hill9 moved); no signature art or cast sound yet. 230 tests pass. Not playtested.
- 2026-12-08: P7 cooperative reactions merged (c42c5f1, Wizards v63): ReactionConfig registry with Thermal Shatter, Overcharge, Stormguard, Living Bastion; need two players. 234 tests pass; solo balance unchanged, pairs +0-10 points. Not playtested.
- 2026-12-08: P9a enemy targeting merged (62843fb, Wizards v64): enemies finish kills, spread planned damage, avoid reflecting players. 236 tests pass; pairs -1 to -5 points at level 1. Not playtested.
- 2026-12-08: P9b enemy debuffs + cleanse merged (f667eaa, Wizards v65): Hollow Curse (weaken 20), Smoldering Thorns (burn), Cleanse effect, Purify / Purifying Flame / Winter's Grace. 239 tests pass; matrix mostly within 5 points, Verdant solo L10 vs Thornlings 70 -> 62%. Not playtested.
- 2026-12-08: P9c telegraphs merged (623e96f, Wizards v66): enemies plan at round start and the HUD shows it; charged attacks (Hollow Slam, not in decks yet) broken by freeze/interrupt; Initiative order layer built, OFF (player-first kept). 244 tests pass; matrix identical. HUD text not seen in Studio.
- 2026-12-08: P9d Hollow Sentinel boss merged (d73bb71, Wizards v67): separate encounter at the Hollow Altar (built in Studio, one undo step); phases at 67% (Bramble Sprouts) and 34% (Hollow Fury + Hollow Slam). 245 tests pass; boss L10 solo 40-59% (Verdant 13%), pairs 70-84%. Not playtested.
- 2026-12-08: P9e Stormbound Colossus merged (4a5eb58, Wizards v68): second boss at the Storm Spire (built in Studio, one undo step; Sentinel figure stands in); Offense/Guard stances (-40% while guarding), storm meter -> charged Stormbreak on every player, then Vulnerable (+50%, no actions). 247 tests pass; matrix identical; boss L10 solo 38-70%, pairs 75-78%. Not playtested.
- 2026-12-08: G42 initiative prototype merged (70b956f, Wizards v69), still OFF in play: per-battle opt-in, Haste/Delay statuses (for Zephyr), enemy kind initiative, telegraph (fast)/(slow), comparison tools. Switching it on costs players ~6 points (burst pairs most); decision: keep the rules, retune enemies per enemy at go-live. 249 tests pass; matrix identical. Not playtested.
- 2026-12-08: G42b universal initiative merged (ef1a246, Wizards v70) behind a Studio-only dev flag (attribute InitiativeDev on ServerScriptService); legacy player-first order stays live. Player bonus +1, enemy-specific priorities (Thornling Static Strike fast), Fast/Slow card labels, projected order in the hint, Turn order log line. 252 tests pass; full matrix on vs off avg +0.05 (worst -3), bosses avg -1.0. Not seen in Studio.
- 2026-12-08: P6 Zephyr school merged (fffd727, Wizards v71): 8 spells, Momentum resource (damage guard, faster with initiative on, spent by Sky Sovereign), Wind Veil and Deflection wards with a rest round, Tailwind/Headwind useful without initiative. 258 tests pass; existing matrix rows unchanged. L10 solo: Sentinel 83%, Thornlings 89%, Sentinel boss 24%, Colossus 39%. Not done: Zephyr reactions, art, cast sound, hall. Not seen in Studio.
- 2026-12-08: P7b Zephyr reactions merged (53342e1, Wizards v72): Wildfire (Zephyr hit fans an ally's burns +50%, once per burn), Thunderstorm (single-target Tempest hit on a foe slowed by an ally's Headwind arcs 40% to every other foe), Second Wind (Verdant heal or Renewal on an ally holding Momentum heals +30%). 261 tests pass; Ember+Zephyr +3-6 points, other rows within noise (four-seed recheck). Borrowed looks until P8. Not seen in Studio.
- 2026-12-08: P8a card inspection merged (e021e32, Wizards v73): details panel built from spell data (cost, targets, effect numbers and rounds, charge, Momentum/Vitality, Fast/Slow in initiative battles, team-ups it sets off or sets up). Desktop: hover a card (panel above the hint, else the selected card). Phones: hold a card to cover the area above the hand; a hold does not select. 272 tests pass, including a fit estimate on six screens. Not seen in Studio or on a phone (HUD H13, H15).
- 2026-12-08: P8b status chips merged (7b5748f, Wizards v74): battle rows show statuses as colored chips (telegraph first, the rest folded into +N, short words on phone rows, energy moved to the name line); hovering (desktop) or holding (touch) a row opens that fighter's details: health/energy, full plan, a sentence per status, team-up hints. 277 tests pass. Not seen in Studio or on a phone (HUD H16, H17).
- 2026-12-08: P8c full log and battle summary merged (9309caa, Wizards v75): tapping the top bar (44 px tap area) opens a scrolling log of the whole battle (200 lines, divider on rematch); the Victory/Defeat banner adds the rounds and a line per player (damage to enemies, healing, shielding, team-ups, spells), counted on the client and reset on rematch. Burn ticks are not credited (no caster on them). 286 tests pass. Not seen in Studio or on a phone (HUD H18).
- 2026-12-08: P8d accessibility merged (e22ff7c, Wizards v76): battle HUD follows Roblox Text Size (estimated 1/1.15/1.3/1.5, as far as the screen allows: 705x338 1.05, 667x375 1.1, 844x390 1.3, tablet/desktop 1.5) and Background Transparency; targets marked with "▸", desktop cards name their school; new EnemyLight text color (Enemy was 2.4:1); contrast test for every HUD text pair; layout checks repeated at the largest text size (details panel 168 -> 190 px). 330 tests pass. Not seen in Studio or on a phone (HUD H19).
- 2026-12-08: A VFX overhaul prototype merged (a930f7d, Wizards v85): shared VfxKit (flash, rings, bursts, trails, branching bolts, camera shake that restores, 260-part budget) and SpellLooks; signature looks for Cinder Bolt, Frost Lance, Static Strike, Bloom and Wind Blade (enemy copies too), scaled by energy cost and sized for the battle camera (an impact at 1x was a dot); reduce motion keeps every beat. Six Blender meshes (tools/blender/vfx_meshes.py -> art/vfx) uploaded as Model 98144193691761 (pre-turned: the importer flips meshes) and placed in ReplicatedStorage/Assets/Vfx/Meshes; 9 licensed Creator Store sounds. 331 tests pass; peak 184 of 260 parts with all five at once. Seen as still frames in Studio only: motion, shake, phones and multiplayer not checked.
- 2026-12-08: P8a2 card zoom merged (f4c2d9d, Wizards v86): the P8a details panel covered the battle and stayed up after picking a card, so now the picked card (desktop: the hovered one) grows in its own shape, 1.6x (phones: 200 px square), standing on the hand, clear of the side panels, with the hint moved above it; cards say less ("School · targets", a short line per effect such as "140-160 damage" or "Taunt for 2 rounds", Sets off / Sets up on the grown card only), small desktop cards use the same words; the details panel now shows fighters only and card hold is gone; Taunt reads "aim at them". 345 tests pass (every player spell fits its grown card on six screens at both text sizes); seen as stills in Studio in Edit mode, not with real taps or a mouse; the grown card covers its neighbours.
- 2026-12-08: A1 Ember batch merged (c495ed9, Wizards v93): signature looks for all ten Ember spells: Flame Serpent (a finned, horned fire snake that coils and burns), Kindle (a crusted cinder that catches on the target's dais), Inferno Wyrm (dives from a sky gate onto every enemy and leaves a smoke column), Stoke (flames climbing the ally), Hearthfire (a flying lantern that lights a hearth under the ally), Wildfire Mark (a camera-facing brand sized by power), Kindled Heart (a red heart that sinks into the ally's chest), Phoenix Rite (a phoenix with wide streamers that leaves a feather print and ash), Purifying Flame (pale columns lift grime off each ally), and Cinder Bolt reworked. Shared LookKit helpers; casts gather sparks into the hand, hits scorch the dais and cool to char with embers and licking flames, impact size held steady across visual scales; finished pieces freed as they fade (Inferno Wyrm peaks at 118 of 260 parts on three enemies). 345 tests pass; seen as still frames in Studio Edit from the battle camera, reduce motion runs without errors; not seen live in a fight (motion, shake, phones, multiplayer unchecked).
- 2026-12-08: A2 Glacier batch merged (bf91d80, Wizards v97): signature looks for all eight Glacier spells: Frost Lance reworked (vapour trail, spiralling splinters, ring of spikes), Hailstorm (a storm cloud over the enemy row, hail on each enemy that lies melting on the dais), Rime Shackle (a chain of frost links behind a crystal hook, three ice shackles clamp before the freeze), Crystal Barrier (six leaning crystal panes lock round the ally), Glacial Bastion (frost races along the floor to each ally, crystal pillars burst up round their dais), Frozen Guard (a snowflake crest slams down facing the foes, a beacon of cold light climbs), Mirror Ice (a framed sheet of mirror ice with a sweeping gleam), Winter's Grace (snowfall under a pale cloud; burns flare and go out in steam where it cleanses). Shared: frost flakes etched into the dais, mist that sinks, diamond dust, steady cold light. EffectPlan now gives a shield spell's own shields its look, caster and sound (a reaction's shield stays plain) and a cleanse its spell's look; Glacier spells use the Frost Lance sound (SfxCastGlacier has no asset). Ember's shared helpers moved to LookKit. 345 tests pass; seen as still frames in Studio Edit from the battle camera; every Glacier and Ember look and reduce motion run without errors; Hailstorm peaks at 101 of 260 parts on three enemies. Not seen live in a fight (shackle size on real enemy models unchecked).
- 2026-12-09: A3 Tempest batch merged (fc6fe3b, Wizards v103): signature looks for all ten Tempest spells: Static Strike reworked (a thunderhead with spinning sigil rings, a channel bolt with restrikes, a lightning fern burned into the dais), Ball Lightning (a crackling orb that wobbles across throwing arcs), Static Hex (a zigzag knot that clings in a cage of arcs), Spellbreaker (a lance cracks the target's ward into shards, then plunges), Storm Charge (an arc to the ally, a pulsing ring with climbing arcs), Thunderclap (two clouds slam together into a flash and rings), Chain Surge (hops across the floor, a second surge when empowered), Conductive Mark (four crackling conductor nodes round the enemy), Thunder Drake (a lightning drake wheels under the storm and dives on each enemy), and Stormbreak for the Stormbound Colossus (a storm over each target with rain, a downburst and bolts); Hollow Slam and Hollow Curse reuse Thunder Drake and Static Hex. Bolts lean violet (a pale halo blew out to white). EffectPlan now gives energy, dispel and mark spells their look from the caster. 345 tests pass; seen as still frames in Studio Edit from the battle camera; every Tempest look and reduce motion run without errors; Thunder Drake peaks at 181 of 260 parts on three enemies. Not seen live in a fight; Tempest still borrows Ember, Glacier and Static sounds (SfxCastTempest has no asset).
- 2026-12-09: A4 Verdant batch merged (1999765, Wizards v108): signature looks for all eight Verdant spells (not six, as first said): Nature's Touch (a thorny vine grows to the enemy, three coils cinch and burst in thorns and leaves), Bloom reworked (the flower plus springing grass, pollen and falling petals), Renewal (three seeds braid over and sprout into saplings), Life Bond (a dome of vines with a blossom for the shield, then a vine from each of them knots in a flower for the bond), Sanctuary (a leaf canopy over the allies, a shaft of light and flowers on each), Ancient Guardian (a treant rises behind the enemy, slams its fist down and sinks back; now a strike), Rebirth (roots of light, a lotus opens, a soft gold column), Purify (a dew splash lifts the soot off, then dew rains down). EffectPlan's new ownStatus lets Renewal, Life Bond and Rebirth play their status or revive in their own look from the caster (Kindled Heart, Phoenix Rite and reaction statuses stay as they were); Sanctuary lands with no flight; launch sounds Wind Blade and Bloom. 345 tests pass; seen as still frames in Studio Edit from the battle camera; every Verdant look and reduce motion run without errors; Ancient Guardian peaks at 135 of 260 parts. Not seen live in a fight; the Revived log line still says "rises from the ashes" for Rebirth; the merge commit lacks the Co-Authored-By line (already pushed, not rewritten).
- 2026-12-09: A5 Zephyr batch merged (1b4af01, Wizards v114): signature looks for all eight Zephyr spells: Wind Blade reworked (layered wind crescents with contrails, a cut line and crescent across the target, scores on the dais), Tailwind (streaks rush past the ally from behind, chevrons slide forward on the floor), Headwind (streamlines blow into the enemy's face and part round them, pressure rings, dull chevrons sink over their head), Wind Veil (a glassy column with circling wind bands; when it turns a hit it whips round and the blow's air curls off both sides), Deflection (three blade vanes wheel round the ally; a deflect flings one back at the enemies), Gale Force (a spiralling shot and blast shell; the interrupt tears the enemy's glyph away over their head, a dull fizzle when resisted), Cyclone (a storm wheel over the enemy row drops a funnel on each enemy in turn), Sky Sovereign (a winged wind spirit rises behind the enemies without blocking them, throws a spear and brings a downburst on the row). EffectPlan: Evade and Deflect triggers play in their ward spell's look; Momentum gains keep the plain look; Zephyr launch sounds use Wind Blade (SfxCastZephyr has no asset). 345 tests pass; seen as still frames in Studio Edit from the battle camera; every Zephyr look and reduce motion run without errors and clean up fully; Cyclone peaks at 106 of 260 parts. Not seen live in a fight; sounds unheard; the spear is seen end-on from the battle camera.
- 2026-12-09: A6 statuses batch merged (3239486, Wizards v119): a reusable status VFX framework (StatusFx, with the StatusArt registry) for all 20 statuses, the boss ones (Guarded, Storm, Vulnerable) included: each status keeps one shape (Burn's flame tongues, Shield's shell and facets, Freeze's shards, Power's crest, Mark's reticle, Reflect's glass panes, Bond's trailed heads, Storm's cloud and so on) dressed in the school of the spell that placed it, subtle while it lasts, with its own activation, consumption, expiry and break animations (a shield pops, a burn steams out when cleansed, ice thaws and sinks). No clutter: three crown slots with quieter extras and a 160-part budget, statuses built in rank order and the waiting ones built as room frees. HUD: status chips draw icons from an original sheet of 20 drawn in code to the user's reference (rounded tile, thin rim in the status color, outlined symbol; art/vfx/status-icons keeps editable SVGs and per-icon PNGs), uploaded after approval as Image 115767245784102; stack and rounds badges; descriptions separate damage boosts (Power) from initiative (Haste, Slowed); stuns show until they fizzle. 352 tests pass; checked by script in Studio Edit (all 20 statuses expiring, used and broken, crowding, 100 auras at the budget, 0 errors). Not seen on screen (Studio screen capture timed out) and not live in a fight; the icon sheet was still in moderation review at merge; the fighter details panel has no icons.
- 2026-12-09: A7 telegraphs and reactions batch merged (4e49bfc, Wizards v123): while players plan, every enemy plan shows in the arena as a school-colored marker on each target it will land on (a reticle for attacks, a triangle for curses, a hexagon for shields, a cross for heals, a dashed ring with round pips for a charge winding up, a pulsing red ring and column for a charge landing this round), stacked up to three per target, with a thin aim line back to the enemy and a spark travelling along it; markers fade out when the round plays. A charging enemy gathers power (a Charging aura) that blasts out on release or sputters out when the charge is broken. Each of the seven team-up reactions has its own look blending both schools (Thermal Shatter's ice bursting into fire and steam, Overcharge's bolt making the flames leap, Stormguard's lightning over the frost shield, Living Bastion's vines and frost leaves, Wildfire's spinning fire column, Thunderstorm's arcs to every other foe, Second Wind's green gust); boss phases surge in the phase's school (the Sentinel's thorny Verdant roots, then a Tempest lightning pillar). HUD: a callout over the arena for team-ups ("Team-up! Overcharge", its rim in both schools' colors) and boss phase names in gold, queued one after another; the enemy plan chip shows an intent icon. Five new icons (Attack, Ward, Heal, Hex, Charging) fill the last row of the icon sheet; uploaded after approval as Image 116060024763564. 358 tests pass; checked by script in Studio Edit (markers, all reaction and surge looks, the charge aura, the HUD callout and chip icons, 0 errors). Not seen on screen (Studio screen capture timed out; tweens don't run in Edit, so fades were checked by timing) and not live in a fight; the new sheet was still in moderation review at merge.
- 2026-12-09: P10a combat audit merged (d3284aa, Wizards v125). Combat alpha (P10) started in the order the user chose: audit, balance, then a guided first battle; the user playtests from docs/COMBAT-PLAYTEST.md (where each fight starts, what to look at, how to report). The audit (docs/COMBAT-AUDIT.md) found the server's checks sound (server decides everything; every request shape-, state- and rate-checked; hands private; rewards server-only) and fixed four issues: a Leave sent after a burst of requests could hit the battle's rate limit after its seat was freed, leaving a ghost that blocked the others' rematch; enemy plan markers would have stayed up through each round's playback (the planning snapshot stays on screen until the round has played); a released charge's aura would have come back after its blast; plan markers took up to about 100 of the spell effects' 260-part budget. New soak test plays seeded random battles of every encounter (1-4 players, random decks, gear and levels, bad requests, disconnects, rematches, leaves): 160 run with the tests, a 2,000-battle run was clean; about 1 ms of server work per battle. 362 tests pass. Not seen live; phone frame rates not measured.
- 2026-12-09: P10b combat alpha balance check merged (ec9fdc5, Wizards v126). The full matrix (5 schools, every pair, Sentinel and Thornlings at levels 1 and 10) and both bosses were re-run on the finished combat. Two findings: Verdant solo ran short on damage and got weaker as it levelled (its level-10 deck adds heals, not hits: 78% vs the Sentinel, 61% vs Thornlings, 13% vs the Sentinel boss); Stormbound Colossus fights ran 16-19 rounds and often into the 20-round limit (61% of Verdant's level-10 fights). From tested options the user chose Nature's Touch 160-180 damage (was 140-160) and Colossus Guard 30% (was 40%) with 1150 health (was 1250). Verdant level 10 now 89% / 77% / 21%; level-10 Colossus solos 65-82% (was 38-70), pairs 80-85%. Everything else left as is. New tables in docs/BALANCE.md; 362 tests pass. Watch level-1 Verdant (96% vs the plain Sentinel) in the playtest. Next: P10c guided first battle.
- 2026-12-09: P10c guided first battle merged (71be8c1, Wizards v127). As the user chose: a new player's first solo fight at the Battle Gate or the Sentinel Stone is against the Training Sentinel (450 health, its own soft spells) whose rounds follow a script (new EnemyKind.Script): a spark, a ward, a Training Slam telegraphed in round 3 and landing in round 4, then sparks; won it is done, lost it is offered again, never offered to anyone who has won a battle; 30 XP and 10 coins, not a Sentinel for quests. Six battle tips (welcome, hand, target, energy, enemy plans, team-ups) come up one at a time as each first matters, beside what they point at with it outlined; each once per player, gone when the player does what it says or taps "Got it"; "Skip tips" ends them and the guided battle; only in a player's first 10 battles. Saved as Profile.claimed keys (no migration); new progress requests SeenTip and SkipGuide. Studio-only GuidePreview attribute on ServerScriptService previews it on any save (in the playtest checklist). 374 tests pass; tip panels checked in Studio Edit on desktop and phone sizes; not played live.
- 2026-12-10: P8e battle camera merged (9abe8e0, Wizards saved v136). One client director films each round on the effects' timing (caster, attack, creature, area, shield, heal, impact, boss moments, victory/defeat), with shot profiles for every spell and a style per school; Full / Minimal / Off setting in the battle log; restores the player's camera after the battle. Checked in Studio Edit on the eight prototypes with stand-in figures (fixed: creature shots leaving the arena, pillars and other players in frame, boss wind-ups from behind the players). 385 tests pass. Not yet played live; phone caster shot keeps the other player at the edge.
- 2026-12-10: P8f spell cards merged (cacac2d, Wizards saved v139). Every spell now draws on one card template built from its own data: name, cost badge, school emblem, a large art window (drawn school placeholder until illustrations exist), target marks, effect rows as icon + number, team-ups along the bottom, and a details panel with every rule. Each school has its own colors, trim and ornament. The battle hand fans, glows on the picked card, grows it, shows details on hover or a touch hold, and sinks while spells play; the spellbook deck is a grid of cards. All 43 spells checked in Studio Edit at three sizes; 390 tests pass. Not yet tried with real taps, a phone or a live fight; spell art and five icons still missing.
- 2026-12-10: P8g card icons merged (5cbb50a, Wizards saved v141). The icons the user drew for Dispel, Revive, Cleanse, Energy and the six targets are cut into a second icon sheet, uploaded to Roblox at the user's request, and drawn on every spell card (effect rows and the target strip). 391 tests pass; checked in Studio Edit at three card sizes. A playtest sheet for outside testers was also written as a shared doc.
- 2026-12-10: P8h target icons (red/green rim and tint, 27 px on hand cards, was 12-17) and P8i phone caster shot (frames tighter so P2 leaves P1's caster shot) merged (0d9e8e9, cce9d00), saved v143. Studio had restarted, so Rojo was off; the two changed scripts were copied in directly and their byte lengths checked. Icons seen as Studio stills; the camera checked by test geometry only. The playtest ran an old build because the place was never published: the user will publish from Studio tomorrow.
- 2026-12-11: Fixes from the external playtest merged (6364c25, 93f23f7), saved v145. Reset Character is off, and a player is now always put on their dais in battle (placing retries, and a respawned character goes back). Enemy figures face the players instead of turning their backs. A player's casting symbol sits lower, in front of them. Each cast after the first in a round waits 0.6 s and the camera moves to the caster during that pause, so enemy casts are on screen. 392 tests pass; Play-mode start-up check clean (no fight started); enemy facing seen in Studio; the symbol height and camera timing not seen live. Feedback also noted: new players didn't know where to go after spawning.
- 2026-12-11: The casting symbols were redone (P10f, merged a362118, saved v147). Each school now has its own glyph drawn with the wand: a spiral flame (Ember), a frost crystal (Glacier), a lightning bolt (Tempest), a sprout (Verdant) and a wind spiral (Zephyr). The caster's wand tip really traces the line, the body and head move in the school's style, and the glyph flares and bursts as the spell goes off. Stronger spells draw bigger and take a little longer (basic spells go off at 0.85 s, the strongest around 1.3 s); reduce motion shows the glyph whole. 392 tests pass. The five casts were recorded on the user's character in Studio Play (no fight) and approved; not yet seen in a real battle, on enemies, on a phone or with two players.
- 2026-12-11: Casts are slower and the glyphs bigger, at the user's request (P10g, merged 137540b, saved v148). Every school's basic spell now goes off 2.5 s into its cast (stronger spells 2.6 to 2.9 s), and the glyph uses the whole reach of the arm and wand, about 3.2 studs tall. Rounds take much longer to play (about 19 s for five basic casts), so the server now waits up to 45 s for a round to finish showing before planning starts. 392 tests pass. Recorded in Studio Play (no fight) and approved; not yet seen in a real battle.
- 2026-12-11: The arena has a new dueling circle for 4v4, from the user's concept image (P10h, merged 96960df, saved v149). Eight combatant seals sit on one ring, four per side, evenly spaced and mirrored across a central gold eight-pointed star (no book, the user's choice), with gold and violet rings and a band of our own runes. Fighters stand on flat seals; the stone daises and neon rune circle are gone. Battles still use 2 player and 3 enemy seals (party limits unchanged; 4-player battles stay P11); the other seals stay dim. A player's seal glows in their school's color, an enemy's is a thorned crimson ring, and seals pulse as targets and flare while their fighter casts. The art was rendered in Blender and its three textures uploaded with the user's approval. 395 tests pass; previewed in Studio Play with fake battle data (no fight started). Not yet seen in a real battle or on a phone. The user must publish before playtesting.
- 2026-12-11: Fixed a bug the user hit while changing their deck (P10i, merged ad598eb, saved v150). A 16-card deck with more than 12 different spells was refused as "deck too big": the server's first check on a deck change only allowed 12 different spells, while the deck rules allow 16 cards. It now allows 16; the deck rules themselves are unchanged. 396 tests pass, including a new one that fails at the old limit. The user must publish before it reaches the game.
- 2026-12-12: Playtest fixes and a new school selection screen (P10j + P10k, merged c44c12d, saved v151). From playtest comments, the camera resets after a rematch and the school button can't be spam-clicked. The school picker had too many words, so it is now five school banners and one preview panel: the player's own avatar casts the school's glyph over a light school effect (embers, snow, storm, leaves, wind), with role and element, one line, three traits, ratings for damage, defense, support and control worked out from each school's spells, and three spell cards. Hover or tap previews a school; choosing takes Choose then Confirm, and the confirm text says the choice is permanent but every school's spells can still be learned. The unlock list moved to an optional Explore spells panel. Phones get a compact layout; reduce motion stops the movement. No new assets. 400 tests pass. Previewed in a local test copy on desktop and phone; the real first-time picker and reduce motion were not tried in Studio. The user needs to publish and restart servers before playtesting.
- 2026-12-12: Four-player battles (P11, merged 7dc8fee, saved v152). Up to four players fight up to four enemies on all eight seals of the dueling circle. Raising the limits alone made big parties win every fight in about 4 rounds, so the Sentinel, the boss and the Colossus now gain more health for the third and fourth player; 3-4 player fights now last about as long as duos in simulation. Thornlings stay easy at 3-4 players, as they are for duos. The stress and camera tests turned out to have only run solo fights and now cover 1-4 players. 400 tests pass. No 4-player fight has been seen in Studio yet; the user needs to publish and restart servers.
- 2026-12-12: A quest navigation arrow and iPhone fixes (P10l, merged bdd5e8a, saved v154). For the external playtester who didn't know where to go on first spawn: a golden arrow floats ahead of the player and points to the quest they follow (who to talk to, where to go, which enemy, who to hand it in to), along a walking route when walls are in the way, with the distance under it; it hides in battle and can be turned off in the quest log. The tracker now shows the first quest right after picking a school, a click on it switches quests, and the quest log has Track buttons. From the user's iPhone screenshots: a played card no longer stays big over the fight, the level badge is smaller on phones, and symbols iPhones showed as empty boxes are replaced. 407 tests pass. The arrow model is made in Blender but not uploaded yet (a simpler stand-in shows); the arrow and the iPhone fixes are not seen live yet.
- 2026-12-12: A developer panel for the game's owner (P10m, merged 787a3d4, saved v155). A Dev button on the progress badge, shown only to Fuused and checked by the server on every press, gives quick test shortcuts: add XP or Glimmer, jump to the top level, move the followed quest on a step, and reset quests, the tutorial, the school or the whole save (resets need a second tap). It changes the real save. 413 tests pass; built in Studio, not yet pressed in a playtest.
- 2026-12-13: P10n P0 stability merged (43f0e36). Tutorial confirmed working by the user after publishing (cause: the playtest ran an older build). Dev panel security reviewed, 3 new tests (other accounts' requests change nothing; every action leaves a loadable save). 416 tests pass. iOS fixes still to check on a phone.
- 2026-12-13: P10o initiative validation merged (6121c3e). 17 parties of 1-4 players, 6 fights: +0.1 points overall, battle length unchanged, no defects; 418 tests pass. Initiative stays off until the user tries it in Studio and approves.
- 2026-12-13: P10p reaction readability merged (c3744dc, Studio saved v158). Cards glow READY/MAYBE for reactions, targets show estimates, enemy reactions are warned and labelled, teammates see each other's chosen spell, spellbook has a Reactions tab. No combat rules or numbers changed; 429 tests pass.
- 2026-12-13: P12 open-world battles merged (d2fb3bf). Battles happen in dueling circles out in the world; nearby players can watch, and walk in to join at the next round (up to 4 players, 4 enemies). Rewards only for players who fought a round. 437 tests pass; the live multiplayer test is next.
- 2026-12-13: P12a merged (5e1a172): fixed players not moving onto their seal when a battle starts near its circle (found in the published playtest).
- 2026-12-13: A40 merged (259aeb6): the Blender quest arrow is uploaded and in the place, replacing the stand-in made of parts.
- 2026-12-13: P13 merged (63f21dc): when a spell fizzles, the caster now starts its school rune, which flickers and pops with a school burst and a floating FIZZLE!, and the caster flinches. Sounds are still to be picked, and players can only fizzle once the proposal is approved.
- 2026-12-13: P14 merged (59969bd): the Stormbound Colossus now has Static Snap, a fast warned-ahead hit that makes your spell that round fizzle (it still spends the energy). A full shield stops it, and Verdant's new Steady Roots (level 3) shrugs one off. Solo Verdant now struggles against the Colossus; that fix is separate work.
- 2026-12-14: P15 merged with the switch off (a558008): a test version of finite decks (no reshuffle, discards, running out of spells) is in the game but nothing changes for players. The sims showed new players would lose every fight with their 7-card decks, so bigger starter decks come first.
- 2026-12-14: P16 merged (54d5127, saved v168): Verdant is stronger when playing alone. Ancient Guardian now hits for 340-400 (was 280-340) and Nature's Touch gets +40% per Vitality charge (was +20%). In the sims, solo Verdant beats the Stormbound Colossus 65% of the time (was 37%) while groups barely change. Steady Roots' Focused status now has its own aura (roots at your feet) and a new icon waiting for upload. Finite decks are still off; the deck size, exhaustion and phone layout proposals are waiting for a decision.
- 2026-12-14: P17 merged (4094cfd, already saved in Team Create): decks, the wand and the phone screen for 4v4 fights, built as Fuused decided. From level 3 each card is used once per fight; levels 1-2 keep the small reshuffling decks. The deck grows to 20, 24, 28 and 30 cards at levels 3, 5, 7 and 10 and fills itself up each time with your new spells, and three short tips explain the deck counter, Discard and the wand. The wand is a free 30-40 damage attack that uses your turn, so you are never stuck with no cards; in the sims a wand-only player never wins. On phones the deck and wand sit as small squares above Pass so all four enemies stay tappable, checked with a real 4v4 battle at three phone sizes. Wand damage and deck sizes now come from one equipment file, ready for wand and deck items later. Finite decks and the wand stay switched off until a live test. 481 tests pass; not played live yet. Waiting on Fuused: a 4v4 phone test, the Focused icon upload and picking fizzle sounds.
  - Merged into arcane-academy (G30 f2e8c14, G31 db2f137, T30 363ce77); Wizards saved as v48. 212 tests pass.

## Waiting on a person
- Later: rename the quests, characters and items (kept for now at your request).
- Pick or upload sounds for casting, hits, shield breaks and arena ambience (how: `docs/SOUNDS.md`).
- Read the `CLAUDE.md` and `BACKLOG.md` drafts, merge them, and fill in who has each role.
- Put the ChatGPT card art and emblem images in `art/cards` and `art/emblems` (A23).

## Next
P2, the adventure slice: G20 done, T20 part 1 done, U20 part 1 done, T20 part 2 done, U20 part 2 done, A20 done (a full look in Studio still to do), ALL20 part 1 done and merged (the automated run), G21, T21, U21, G22, G24, G25, ALL22, G26, G27, G28, U22 and A21 prep merged; next ALL20 part 2 (now with step 5b, the Thornling Thicket), the live run in Studio with `docs/PLAYTHROUGH.md`
A rejoin check in the published game when two people can play together.
