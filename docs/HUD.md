# Battle HUD (U00)

Owner: U. Code: `src/client/UI/HudLayout.luau` (layout math, diagram at the top), `src/client/UI/BattleState.luau` (what to show and what a tap does; tested in `tests/BattleState.spec.luau`), `src/client/UI/BattleHud.luau` (draws it), `src/client/BattleClient.client.luau` (connects it to the server). Automated checks: `tests/HudLayout.spec.luau` (5 screen sizes: safe area, no overlaps, card and button sizes, arena visible). Colors come from `src/shared/Art/Palette.luau`.

## Regions
| Region | Shows | Input |
|---|---|---|
| Top bar | Round number, phase, countdown from `phaseDeadline`, "Log +" (P8c; "×" while open, P10l: iPhones drew ▾ ▴ as boxes) | tap to open or close the full battle log (its tap area is at least 44 px tall) |
| Full log (P8c) | Every log line this battle (up to 200), newest at the bottom, scrolled there as lines land; "— Rematch —" between fights. Bigger screens: the middle of the battle view; phones: everything above the hand | scroll; Close (or the top bar) closes it |
| Party panel (left) | Each player: name with "Energy N", "ready" tick once acted, away badge; health bar; a line of status chips (P8b) | tap a row to target an ally; hover (desktop) or hold (touch) for that player's details |
| Enemy panel (right) | Each enemy (up to 3, G24): name, health bar, then status chips with its telegraph first and "Weak to X" last (G29, P9) | tap a row to target; hover or hold for its details |
| Battle view | The 3D arena, with a short battle log (last 4 lines) at the top. HUD never draws over the rest of it, except the panels in its top corners | tap or click a figure to target it, like its panel row (U22) |
| Hint | One line telling the player what to do next ("Pick a card", "Choose a target for Frost Lance", "Waiting for Player Two…") | none |
| Hand | Up to 5 spell cards (P8f, `docs/CARDS.md`): name, cost badge, art, target marks, effect icons and numbers. Unplayable cards dimmed with a grey cost badge, with the reason on tap ("Needs 3 energy"); the hand sinks while spells play out. A picked card grows over the hand until the player's spell is in (P10l: it no longer stays big while the round resolves); on phones it is at most 56% of the screen's height | tap to select, tap again to deselect |
| Pass | Ends your turn without casting | tap |
| Status chips (P8b) | Short labels with a color bar, most important first: telegraph, burn, frozen, weak, mark, vulnerable, shield, veil/deflect, reflect, taunt, guard, boost, regen, bond, haste/delay, Momentum, Vitality, storm, weak-to (`StatusChips.forRow`). What doesn't fit becomes "+N". Rows under 240 px (phones) use shorter words ("Mom 2", "Veil 1") | none of their own (the row's) |
| Fighter details (P8b) | The details panel for a row: name (gold for players, red for enemies), health (and energy for players), the enemy's full plan, one sentence per status, and the reactions its statuses allow ("Burning: a Glacier spell can set off Thermal Shatter", "Burning: a teammate's Tempest spell can set off Overcharge"; P10p: a player burning from an enemy is warned that another enemy's lightning can Overcharge it), what the selected card would set off on it, enemy reactions coming at it this round, and a teammate's chosen spell with what it sets up for your hand | desktop: hover a row; touch: hold a row, let go to close; a hold doesn't target |
| Card details (P8a) | The inspected card: name (school glow color), "School · cost · targets" (and Fast / Slow in initiative battles), one line per effect with its numbers and rounds, charge and school-resource lines (Momentum, Vitality), then (P10p) "Right now": the reactions it would set off in this battle (name, kind, estimate, what it uses up), then "Reactions": every reaction it can set off or set up, marked elemental or team-up (`SpellDetails`). Bigger screens: a panel above the hint, for the hovered card, else the selected one. Phones: covers everything above the hand, only while a card is held down | desktop: hover a card; touch: hold a card (0.35 s), let go to close; a hold doesn't select |

| Reactions (P10p) | During Planning, from `ReactionHints` (which uses the server's own `ReactionRules`): a card that would set off a reaction now gets a gold ring and a "READY: THERMAL SHATTER" tag; one that could if a teammate's chosen spell lands first gets a softer ring and "MAYBE: …" (in seat order only a teammate in an earlier seat counts; in initiative battles it says "if … goes first"). With a card chosen, each target row shows a chip: "Thermal Shatter +112" (exact) or "Thunderstorm ~40-48" (a range from the spell's rolls). A player row shows "Enemy: Overcharge +37" when an enemy's telegraphed spell will set one off on them. Teammates' rows show "Plans Kindle" | hover or hold a row or card for the full sentence |
| Reaction callouts and log (P10p) | "Team-up! Overcharge", "Elemental! Thermal Shatter" (a player's own setup) or "Enemy reaction! Overcharge" (red). The camera's reaction shot frames the caster, the target and whoever left the setup. Log: "Team-up! Overcharge (Ana + Bo): lightning flares through Thornling's flames", "Enemy reaction! Overcharge from Thornling: …", and the burst's damage line "(Overcharge, enemy reaction)" | none |
| Spellbook Reactions tab (P10p) | Every reaction from the registry: its kind (elemental, team-up, and whether enemies can set it off), trigger and setup schools, what it does, what it needs and what it uses up | scroll |

## Interaction rules
- Selecting a card that needs a target highlights valid targets only; everything else dims. Single-target spells cast on target tap. All-enemy spells confirm with a second tap on the card.
- After your action is accepted: the hand locks, and the hint changes to "Waiting for …". Rejected (server says no): the card shakes for a moment and the hint shows the reason (U22). A card you can't afford shakes too.
- The timer turns Gold under 10 s and pulses under 5 s. At 0 the server treats it as a pass.
- Victory or Defeat: banner with **Rematch** and **Leave**, and a summary (P8c): "Won in 6 rounds" / "Lost after 6 rounds", then a line per player (you first): damage to enemies (spells and team-ups, not burn ticks), healing, shielding, team-ups set off, spells cast. Counted on the client from the events as they land; a rematch starts the numbers again. Rematch shows "Waiting for the others..." until everyone has accepted. Leave (T21) closes the battle for that player at once and puts them back where they started the fight; the others keep their rematch. With neither, the battle closes on its own after the rematch window.
- **Changes land with the effects (U23):** health, shields, statuses and battle-log lines change when each spell's effect reaches its target, not when the round is decided. The panels keep the state from before the round and apply each event at its landing time (`EffectPlan.plan`).
  - A round's effects play after the previous round's.
  - The next round's state, hand and the result banner wait until everything has been shown.
  - Cards stay locked while a round plays.
  - The server adds the playing time to the planning timer and the rematch window, so nobody loses time watching (`EffectPlan.playbackSeconds`, at most 20 seconds a batch).
- Text: at least 14 px on phones, Parchment on Slate panels (contrast is tested in A00).
- **Accessibility (P8d):**
  - Roblox's **Text Size** setting (`GuiService.PreferredTextSize`) gives the battle HUD more room: rows, top bar, hint, chips and the details panel grow by `HudLayout.TextScales` (our estimates: 1, 1.15, 1.3, 1.5), as far as the screen allows. The side panels must stay above the hand and the hint at least 240 px wide, so at the largest setting: 705x338 gets 1.05, 667x375 1.1, 844x390 1.3, tablets and desktops 1.5. Shrink-to-fit labels (top bar, hint, details text) may grow to the same factor, never below 14 px.
  - Roblox's **Background Transparency** setting (`PreferredTransparency`) makes the rows, top bar, details, log and banner more solid.
  - Not by color alone: valid targets show "»" before the name (P10l: was "▸", a box on iPhones) as well as the gold outline; cards on bigger screens start with their school's name; chips and telegraphs ("⚠") are words.
  - Every text color on the background it's drawn on is at least 4.5:1 (Art.spec). Enemy names use EnemyLight; Enemy was 2.4:1 on the rows.
- Nothing in the HUD decides outcomes: it only shows server snapshots and sends `ClientRequest`s.

## Manual test cases (run in Studio's device emulator, then on a real phone)
| # | Setup | Steps | Expected |
|---|---|---|---|
| H1 | Phone 667x375 | Open fixture battle (`CombatFixtures.planningSnapshot` + `privateHand`) | All regions visible, nothing cut off or overlapping, arena visible in the middle |
| H2 | Notched phone 844x390 | Rotate between the two landscape directions | HUD stays clear of the notch and home bar both ways |
| H3 | Phone | Tap each card | Selected card lifts. Dimmed cards show "Needs N energy" and can't be selected |
| H4 | Phone | Select Cinder Bolt, tap the enemy | Cast request sent with the enemy's id, hand locks, hint says waiting |
| H5 | Phone | Select Crystal Barrier, tap yourself, then tap your teammate | Only allies highlighted; either one can be targeted |
| H6 | Phone | Select Thunder Drake | All enemies highlighted; a second tap on the card casts |
| H6b | Phone | Select Glacial Bastion (G27) | All allies highlighted; hint says "Tap Glacial Bastion again to cast it on your whole team"; a second tap casts and every ally gets a bubble |
| H7 | Any | Let the timer run out | Timer turns Gold at 10 s and pulses at 5 s; at 0 the turn counts as passed |
| H8 | Any | Tap Pass | Pass request sent; hand locks |
| H9 | Any | Server rejects an action (e.g. a stale round) | Card shakes, reason shown, hand stays usable |
| H10 | 2 players | One player acts first | Their row shows the ready tick to both players; neither sees the other's hand |
| H11 | 2 players | One player disconnects | Disconnected badge on their row; the battle continues; enemies stop attacking them |
| H12 | Any | Win, then lose (`finishedSnapshot`) | Correct banner; Rematch waits for all players; Leave closes the battle for you only |
| H13 | Desktop 1920x1080 | Same as H1, with mouse; hover each card, then select one and move off it | Same layout, larger. Hovering shows that card's details above the hint (unaffordable cards too); off the cards, the selected card's details stay; none after the battle ends (P8a) |
| H16 | Desktop | Hover each row, then put several statuses on one enemy (burn, mark, weaken, telegraph) | Chips appear in order with the telegraph first; extras fold into "+N"; hovering shows the details panel with a sentence for every chip and team-up hints for burns (P8b) |
| H17 | Phone 705x338 | With shield and Momentum, then hold your row | Your row shows "Energy N" on the name line and short chips ("Shield 120", "Mom 2"); holding shows your details over the screen; letting go doesn't target you (P8b) |
| H18 | Any | Play a few rounds, tap the top bar, scroll, tap Close; then win and lose a fight | The full log opens with every line, newest at the bottom, and closes; the banner shows the rounds and each player's numbers, and Rematch / Leave sit under them (P8c) |
| H19 | Desktop, then phone | In Roblox Settings set Text Size to Largest and Background Transparency to opaque | Rows, top bar, hint and details grow (desktop by half); no text clipped or overlapping; panels go solid (P8d) |
| H15 | Phone | Hold a card for half a second, then let go; then tap it | Held: its details cover the screen above the hand and nothing is selected; let go: they close; a tap selects as before and shows no panel, so targets stay visible (P8a) |
| H21 | New save, desktop then phone | Pick a school, then walk around without talking to anyone | The tracker says "First Lesson: Talk to Professor Sorrel to start"; a gold arrow in front of you points at him with the distance under it; it pulses and goes when you reach him; it hides in battle and comes back after (P10l) |
| H22 | Two or more quests | Click the tracker; open Quests, press Track on another, then Arrow: Off | The tracker and arrow switch quests; Off hides the arrow and stays off after rejoining (P10l) |
| H20 | 4 players, desktop then phone | Four friends use the Battle Gate together | Four party rows fit beside the arena without covering a fighter or the hand; every player stands on a lit seal; the Sentinel's health is 2400 (P11) |
| H23 | Duo, desktop then phone | P1 casts Kindle on an enemy; next round P2 holds Frost Lance, then P1 picks Kindle again before P2 chooses | Round 2: P2's Frost Lance has a gold READY ring and the enemy row shows "Thermal Shatter +N"; casting it shows "Team-up! Thermal Shatter" and the log names both players. Round 3: P2's row shows P1's "Plans Kindle" and P2's Chain Surge shows MAYBE: OVERCHARGE only if P1 sits in the earlier seat (P10p) |
| H24 | Solo vs Thornlings | Let one Thornling burn you while the other telegraphs Static Strike | Your row shows "Enemy: Overcharge +N" during Planning; the callout reads "Enemy reaction! Overcharge" in red and the log "(Overcharge, enemy reaction)" (P10p) |
| H25 | 5 clients (Studio: Test, Clients and Servers, 5 players) | P1 starts a fight at the Sentinel Stone; P2 walks near and watches, then walks into the circle; P3 walks in while spells play; P4 takes the last seal; P5 walks in | P2 sees the enemy, glyphs and spells with no HUD; free seals pulse gold. Walking in: the character glides onto a seal, "Joining next round..." shows, the HUD and camera take over, a gold flare and "P2 joins the battle!" at the next round. After P4: seals stop pulsing and P5 sees "Battle Full" and stays free to walk around. The Sentinel's health grows (never resets). Rewards at the end for P1-P4 only (P12) |
| H26 | 2 battles at once | Start a Thornling fight and a Sentinel fight together | They go to different circles; each side's onlookers see only their battle; effects, figures and cameras never mix (P12) |
| H27 | Phone spectator | Watch a 4-player battle from a phone | Frame rate stays playable; no HUD; walking away ends it (P12) |
| H14 | Phone | Turn on large text / reduce motion (if available) | Text stays inside its boxes; with reduce motion on, the timer doesn't pulse and cards don't shake (U22) |

# Progress screens (U20)

`src/client/UI/ProgressState.luau` holds the screen state and all the rules (pure, tested in `tests/ProgressState.spec.luau`). `src/client/UI/ProgressScreens.luau` draws it in the `ArcaneProgress` ScreenGui. `src/client/ProgressClient.client.luau` connects it to `Progress_Request` / `Progress_Update`.

- **Progress badge** (top left, inside the safe area): level, Glimmer, XP bar, a Spellbook button, and a "Choose school" button while no school is picked. On phones (under 500 px tall) it is drawn at 72% size (P10l, from an iOS playtest).
- **Toasts** (top center, 4 s): rewards ("+45 XP, +12 Glimmer, Hollow Shard"), level-ups, and the server's reason when a request is refused.
- **School picker**: opens by itself when the player has no school, unless they chose "Decide later". Tapping a card only selects it; the choice is saved only after "Confirm", because it cannot be changed.
  - P10k (`SchoolSelect`, one component for every school in `SchoolConfig`): a banner per school (its glyph as the emblem, `CardTheme` colors, role underneath); a preview where the player's own avatar casts the school's glyph every few seconds over a light school ambience (`SchoolPreview`: embers, snow and crystals, storm clouds and lightning, leaves and blossoms, wind ribbons; the glyph is traced flat because ViewportFrames don't draw beams); the school's name, role and element, one line, three traits with status icons, four ratings worked out from its spells (`SchoolProfile.ratings`), and three of its spells as `SpellCard`s.
  - Pointing at a banner previews that school; clicking or tapping picks it; only "Choose {school}" then "Confirm" chooses. The confirm step says the choice is permanent, that it decides which spells come first, and that every school's spells can still be learned. "Explore spells" lists the school's unlock levels and when everyone else learns each one (from `ProgressionConfig.Unlocks`).
  - Phones (`SchoolLayout`: under 760×520): one-line banners, name and role on one line, the ratings in a row and compact cards. Reduce motion: nothing drifts, no cast, the glyph shows whole.
- **Spellbook**: a Deck tab (unlocked spells, -/+ copies, deck size and rule check, Save) and an Items tab (what you start a battle with: health, starting energy and power (G26); then equip / unequip, or why an item can't be equipped). The server checks every request again.
- **Deck hint** (U21): when a level-up unlocks spells, the level-up toast names them ("New spell: Static Strike" / "Add it to your deck in the Spellbook."), the Spellbook button gets a NEW tag and opens on the Deck tab, and the new spells are tagged NEW in the list. The tags clear when the player closes the Deck tab. Losing a battle suggests more attack spells, and Warden Bramble's Sentinel offer says to fill the Spellbook with your hardest spells.
- Everything hides while the battle HUD is on.

## Manual test cases
1. New save: the picker opens; "Decide later" closes it and the badge shows "Choose school".
2. Pick a card, then Confirm: the badge shows the school and the deck is the starter deck.
3. Spellbook: + above 3 copies or 16 cards is blocked; Save with fewer than 6 cards shows the reason.
4. Win a battle: a reward toast appears after the battle HUD closes, and the XP bar moves.
5. Check on the Galaxy A06 and iPhone 17 Pro in landscape: every button is at least 44 px and nothing sits under the notch.

# Dialogue and quests (U20 part 2)

Same files as the progress screens. The server sends a `dialogue` with the update when the player uses a character's prompt (T20 part 2); the screens never decide what a character says or whether a quest can be taken.

- **Dialogue panel** (middle of the screen): the character's name and greeting on the left; on the right one button per quest they have for you ("First Lesson", "... (under way)", "... (done!)") and Goodbye. Picking a quest shows its lines page by page (Next), then Accept / Not now for an offer or Hand in / Back for a finished quest. After accepting or handing in, the panel goes back to the character's list, which the server has just updated.
- **Quest log** (Quests button on the badge, once a school is picked): ready to hand in first, then under way, new, and done. Each row: title, status, what to do next ("Talk to Archivist Quill", "Go to Hollowmere Wood", "Defeat Hollow Sentinel (1/3)", "Return to Professor Sorrel") and the summary.
- **Tracker**: one line under the badge for the quest to do next.
- **Developer panel** (P10m, the game's owner only: Fuused, `DevTools.UserIds`): a "Dev" button on the badge opens a
  grid of test shortcuts that change the real save: +100 / +1000 XP, Max level, +500 / +5000 Glimmer, Quest: next
  step (starts, finishes or hands in the followed quest), Reset quests, Replay tutorial (tips unseen, guided battle
  back, wins set to 0), Reset school, Start over (a new save, settings kept). The last four need a second tap within
  3 s. The server tells only listed players the panel exists and checks the UserId on every request
  (`src/server/Progress/DevTools.luau`); rewards go through the usual rules.
- **Quest messages**: "Quest accepted", each step done, "Quest complete!" (with the reward message).
- Opening the dialogue closes the spellbook and the quest log; only one panel at a time.

## Manual test cases
1. Use Professor Sorrel's prompt: the panel shows her greeting and "First Lesson". Pick it, Next, Accept: the panel goes back to her list with "First Lesson (under way)", a "Quest accepted" message shows, and the tracker says "First Lesson: Talk to Archivist Quill".
2. Use Archivist Quill's prompt: the tracker changes to "Return to Professor Sorrel" and a message says so.
3. Back at Sorrel: "First Lesson (done!)", Hand in: reward message, the wand appears in the Items tab, and Sorrel offers "The Restless Wood".
4. Quests button: the log lists the quests in that order; X closes it. On the Galaxy A06 and iPhone 17 Pro every button is at least 44 px and no text is cut off.

## U22 checks (not seen live yet)
- [ ] Select Frost Lance, then tap a Thornling's figure in the arena (not its row): the cast goes to that Thornling.
- [ ] Tap empty floor with a card selected: nothing happens. Tap a figure with no card selected: nothing happens.
- [ ] Select Crystal Barrier, tap your own character: it shields you.
- [ ] Cast after the timer ran out (or tap a card you can't afford): the card shakes briefly.
- [ ] Turn on reduce motion (Roblox settings): no timer pulse, no shake.
