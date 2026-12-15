# P17: deck progression, the wand, phone HUD, Focused icon, fizzle sounds

Branch `g/P17-decks-wand-hud` (from 54d5127). Combat only. Everything new is off: finite decks
(`BattleRules.FiniteDeck.Enabled = false`) and the wand (`BattleRules.Wand.Enabled = false`). In Studio the
`ServerScriptService` attributes `FiniteDeckDev` and `WandDev` turn them on for testing. Nothing was uploaded,
published or merged, and nothing changes for players until the flags go on.

## 1. Deck progression (P17b, as decided 2026-12-14)

- **Levels 1-2 are unchanged.** They keep today's 7-card reshuffling starter decks.
- **Finite decks start at level 3, per player** (`ProgressionConfig.FiniteDeck.FromLevel`).
  - In a mixed party, a level-2 player's deck still reshuffles.
  - A battle with nobody at level 3 or above plays exactly as today, round limit included.
- **Limits come from the player's deck** (`Equipment`, default "apprentice_deck"):

  | Levels | Most cards |
  |---|---|
  | 1-2 | 16 |
  | 3-4 | 20 |
  | 5-6 | 24 |
  | 7-9 | 28 |
  | 10 | 30 |

  At most 5 copies of one spell. Hands stay at 5 cards. The smallest deck stays 6: nothing makes a player fill
  their deck.
- **The move to finite decks at level 3** (only while finite decks are on):
  - The deck is filled to 20 cards from the player's unlocked spells, one copy at a time in turns: spells not yet in
    it first (own school first), then more copies. It fills again each time capacity grows (P17c), once per size. A Verdant starter (7) becomes Nature's Touch 5, Bloom 5, Cinder Bolt 5, Crystal Barrier 5,
    for example.
  - The level-up message says so: "Your deck grew by 13 cards. From now on each card is used once per fight."
- **A short deck tutorial.** Three tips use the existing battle-tips system and show in the first fights with a
  finite deck:
  - the deck counter ("Your deck runs out now");
  - Discard;
  - the Wand.
  They show once each, even past the first battles, and an early "Skip tips" doesn't skip them.
- **The deck editor** uses the same limits once finite decks are on.

## 2. The wand

- **A free attack every player always has.** It costs no card and no energy, does 30-40 damage (approved as a
  starting value), has one target, and uses the player's action for the round. Its damage comes from the player's
  wand (`Equipment`; see docs/EQUIPMENT.md), not from combat code.
- **No bonuses or team-ups.** It is of no school, so it can't start or finish a team-up. It ignores charm,
  weakness and marks.
- **How you use it.** A WAND button beside Pass; pick it, then a target. It fizzles into a telegraphed interrupt
  like any spell. Losing it there costs nothing, so it is the same as passing.
- **Running out of cards.** With finite decks on, a player out of cards is no longer passed for: they fight on with
  the wand. The party no longer loses for "out of spells". The hidden 50-round safety cap stays.
- **The look.** Original and short (`WandLooks.WandSpark`, about 1.2 s): a flick of violet-white light at the
  hand, a small spark with a thin trail on a shallow arc, and a small ring and burst on the target. Reduced motion
  drops the particles. It hasn't been watched in Studio yet.

## 3. Simulations

Seeded runs (seed 1234), 100 battles per cell; 140 cells per mode. The cells cover:
- all five schools solo, Glacier+Verdant, and a party of four;
- levels 1, 3, 5, 7 and 10;
- Hollow Sentinel, Thornling Thicket, the Sentinel boss and the Stormbound Colossus.

Bots play the best card they can, use the wand only when they would otherwise pass, and never use it into a
telegraphed interrupt aimed at them. Runner: `lune run tests/balance/p17 progression|wand [patches] [battles] [only]`.

**Deck modes**
- **base:** today's game (reshuffling decks).
- **full:** finite decks built to capacity, no wand.
- **lean:** finite decks of at most 16 cards, no wand.
- **+wand:** the same deck, with the wand on.

### All cells

| Mode | Win % | Rounds | Longest | Cells with out-of-cards defeats | Hit the 50-round cap | Wand share of casts |
|---|---|---|---|---|---|---|
| base | 69.2 | 9.7 | 20 | - | - | - |
| full | 63.6 | 10.2 | 30 | 14 (up to 98%) | 0 | - |
| lean | 59.4 | 9.7 | 23 | 36 (up to 100%) | 0 | - |
| full + wand | 65.3 | 10.1 | 37 | **0** | 0 | 4.3% (most 31%) |
| lean + wand | 63.3 | 10.0 | 33 | **0** | 0 | 6.2% (most 36%) |

- **base "Longest" is the old 20-round limit.** Base fights reaching it are losses on time (18 cells).

### Levels 3 to 10 (win %)

| | base | full | lean | full + wand | lean + wand |
|---|---|---|---|---|---|
| All | 68.6 | 68.5 | 63.3 | **70.3** | 67.8 |
| Solo Ember | 61.4 | 59.1 | 48.9 | 61.9 | 56.4 |
| Solo Glacier | 66.6 | 71.4 | 57.8 | 75.2 | 68.2 |
| Solo Tempest | 67.7 | 59.6 | 63.8 | 62.1 | 65.1 |
| Solo Verdant | 60.2 | 59.5 | 41.9 | 59.4 | 49.1 |
| Solo Zephyr | 49.5 | 58.2 | 56.8 | 59.6 | 58.6 |
| Sentinel | 78.0 | 75.4 | 74.6 | 76.5 | 76.7 |
| Thicket | 82.3 | 78.5 | 80.9 | 79.1 | 81.4 |
| Sentinel boss | 44.2 | 41.5 | 46.7 | 45.2 | 50.6 |
| Colossus | 69.9 | 78.7 | 51.0 | 80.4 | 62.5 |

### Party size, all levels (win %)

| Party | base | full | lean | full + wand | lean + wand |
|---|---|---|---|---|---|
| Solo | 61.7 | 55.1 | 48.9 | 57.2 | 53.9 |
| Pair | 88.5 | 85.8 | 87.2 | 86.3 | 88.5 |
| Four | 87.5 | 83.8 | 84.1 | 85.0 | 85.2 |

### Findings

- **Exhaustion.** Without the wand, finite decks lose fights for want of cards: the Colossus at level 3 (98-100%),
  and lean decks at levels 5-10 (75-79%). With the wand that is gone in every cell.
- **The wand never wins on its own.** A bot that only uses the wand wins 0% (longest fight 13 rounds). At 20-30,
  30-40 and 45-55 damage, levels 3-10 win 70.4 / 70.3 / 71.4%, so the damage hardly matters: it fills a gap and
  is never the best play. **Recommended: 30-40.**
- **Duration and stalling.** Average rounds are unchanged (about 10). The longest fight is 37 rounds: solo
  Verdant against the Colossus at level 3, which also wins 8% today. Nothing reached the 50-round cap.
- **Solo Verdant.**
  - From level 5 up it is close to today: Sentinel 85-93% (today 90-97%), Colossus 100% (today 65-68%, mostly on
    time).
  - Its weak spot is level 3: Sentinel 52% (today 77%), boss 6% (today 8%).
  - Lean decks hurt Verdant most (41.9% vs 59.4% full): its heals buy rounds a small deck can't fill.
- **Level 1 is the real problem.**
  - Finite decks drop level-1 solo wins from 72% to 45%, with no player running out.
  - Bigger starter decks are less consistent than today's 7-card reshuffling ones (a 5-card hand sees almost all
    of 7 cards). The same 14 cards with reshuffling lose just as much. A 7-card finite starter runs out and loses
    every time (0%).
  - I tried 12-14 card mixes; none gets back to today's numbers for Glacier, Tempest or Zephyr.

## 3b. Combined simulations (P17b: finite from level 3, 30-40 wand)

Same set-up as above: 140 cells per mode, 100 battles each, seed 1234.

**Deck modes**
- **base:** today's game.
- **full:** finite from level 3, deck built to capacity, no wand.
- **full + wand:** the same, with the wand.
- **lazy + wand:** the player kept the deck the level-3 fill-up gave them and never added later spells.

| | base | full | full + wand | lazy + wand |
|---|---|---|---|---|
| Levels 1-2 win % | 71.9 | 71.9 | 71.9 | 71.9 |
| Level 3 win % | 43.5 | 41.2 | 43.8 | 51.3 |
| Levels 5-10 win % | 77.0 | 77.7 | 79.2 | 58.0 |
| Levels 3-10 win %: solo / pair / four | 61.1 / 86.6 / 88.1 | 61.6 / 85.8 / 86.2 | 63.6 / 86.4 / 87.7 | 46.0 / 83.8 / 80.3 |
| Average rounds (levels 3-10) | 10.0 | 10.3 | 10.3 | 10.8 |
| Longest fight | 20 (time limit) | 30 | 37 | 36 |
| Worst out-of-cards defeats in one cell | - | 98% | 0 | 0 |
| Fights reaching the 50-round cap | - | 0 | 0 | 0 |
| Wand share of casts (levels 3-10) | - | - | 5.0% | 1.3% |

- **Early levels.** Levels 1-2 are exactly as today. Level 3 is level with today (43.8% vs 43.5%). A player who
  keeps the level-3 fill-up does better there (51.3%), since it holds 20 cards of their best early spells.
- **Deck exhaustion.** Without the wand, decks still run out (the Colossus at level 3: 98% of fights lost that
  way). With the wand: none in any cell.
- **Wand efficiency.**
  - At 30-40 it is 5% of casts.
  - A bot that uses only the wand wins 0%, at 30-40 and at 45-55.
  - Damage hardly moves results: levels 3-10 win 70.4 / 70.3 / 71.4% at 20-30 / 30-40 / 45-55.
  - A turn of wand (35 on average) is worth well under the cheapest attack card (Cinder Bolt 70-90 for 1 energy),
    so it can't become the best plan.
- **Solo Verdant.**
  - Level 3: Sentinel 52% (lazy 81%; today 77%), boss 6% (lazy 22%; today 8%), Colossus 4% (lazy 74%; today 8%).
  - Levels 5-10: Sentinel 85-93% (today 90-97%), Thicket 65-70% (today 69-82%), boss 20-30% (today 31-41%),
    Colossus 100% (today 65-68%, lost on time).
- **Stalling.** The longest fight is 37 rounds (solo Verdant against the Colossus at level 3). Averages are
  unchanged.
- **Players who never edit their deck (fixed in P17c).** With only the one level-3 fill-up, such a player fell
  behind from level 5 (58% vs 77%), worst for Zephyr (13%) and Tempest (30%). You chose a fill-up each time
  capacity grows (levels 5, 7 and 10), with spells not yet in the deck added first:

  | Win % (with the wand) | Built to capacity | Level-3 fill-up only | Fill-up at each capacity |
  |---|---|---|---|
  | Level 3 | 43.8 | 51.3 | 52.2 |
  | Level 5 | 73.8 | 55.0 | 74.8 |
  | Level 7 | 80.5 | 57.5 | 82.1 |
  | Level 10 | 83.3 | 61.4 | 87.2 |
  | Levels 5-10 solo: Ember / Glacier / Tempest / Verdant / Zephyr | 69 / 77 / 74 / 70 / 79 | 53 / 78 / 32 / 63 / 14 | 76 / 82 / 65 / 78 / 80 |

  - A player who never edits their deck now does about as well as the sims' built decks. Tempest is a little
    behind (65%), since its new spells arrive one copy at a time.
  - Every fight ended well within the 50-round cap: the longest took 34 rounds, and none ran out of cards.
  - Level-up messages:
    - the first fill-up keeps its line;
    - later fill-ups say "Your deck grew by N cards, with your new spells."

## 4. Phone HUD (in the game code; tests and Studio previews)

- **Dense rows on phones with 3-4 fighters a side.** Each row has two lines: the name, with energy (players) or
  the number of effects (enemies) at its right, then the health bar and number. Holding a row shows every effect
  in full (preview 3). Rows start at the top beside the round bar and are 36-45 px tall. Where the screen has room
  (700 px wide or more) they widen to 240 px.
- **Controls.** Pass at the bottom right, with a small square deck counter (cards left to draw) and the WAND
  square above it. While a card is picked, Discard takes that strip.
- **Hand.** The hand is centred at the bottom. On tablets it sits as near the middle as the controls allow.
- **Checks.** Layout tests at 1x and 1.5x text, 4 v 4, on six screens (three phones, tablet, laptop, desktop):
  - nothing overlaps (rows, hand, Pass, deck counter, Wand / Discard, hint, top bar);
  - controls are at least 44 px and clear of the details panel;
  - rows fit their two lines.
  The existing arena check (fighters not under the panels) still passes.
- **Safe areas and motion.** The layout works inside the safe area as before. The HUD adds no animation; the
  existing reduced-motion setting still applies.
- **Previews.** Real Studio renders of the HUD code, driven by the real BattleState with a made-up 4 v 4 (in Edit
  mode, removed after):
  1. a notched phone, wand picked;
  2. a Galaxy A06, a card picked (Discard);
  3. a small phone, an enemy row held.
- **4v4 combat check (P17b).** The server's real Battle and CombatRules ran a 4 v 4 locally in Studio Edit mode
  (finite decks and the wand on), feeding Player 1's real HUD at three phone sizes (705x280, 667x317, 750x311).
  - Picking a card and tapping enemy row 4 hits that row and casts at it.
  - The Wand at row 3 casts without using a card.
  - Holding a card opens its details; holding a row opens the enemy's effects.
  - Pass, Wand and the deck counter each get their own tap.
  - None of the 17-18 visible parts overlap at any step.
  - Preview 4 is from that run. This is not a live phone test: that is yours to run.
- **Limits.**
  - On a 338-px-tall phone (A06) the rows are 36 px tall, under the 44-px touch guideline: four rows must fit above
    the cards.
  - Narrow phones cut long names short ("Hollow..."); holding the row shows the full name.
  - Not tried on a real phone yet.

## 5. Focused icon and aura

- **Icon.** `StatusIcons2.png` was redrawn in gold after your reference: two rings, cross arms and a four-point
  star. There are previews at 20, 32 and 48 px. **Not uploaded**: the registry entry stays "Needed", and chips
  show the Bond icon until it is uploaded.
- **Aura.** Focused is now a subtle gold ward: a ring at the feet, a slowly turning band at the waist and two
  orbiting glints. When it stops an interrupt, the rings swell and fade, and a puff of gold motes rises (0.8 s).
  Reduced motion fades it simply.

## 6. Fizzle sounds: candidates (superseded by 6b below)

- **Checks done.** Each ID below was checked in Studio: it is public, free, of type Audio, and loads in this game.
- **Layering.** The idea is one universal descending tone plus a short school layer.
- **Previews.** `https://create.roblox.com/store/asset/<id>`.

| Layer | Asset ID | Name (creator) | Length (s) |
|---|---|---|---|
| Universal | 160247625 | Fizzle 1 (Stickmasterluke) | 0.85 |
| Universal | 137810802402298 | Energy Fizzle | 0.37 |
| Universal | 9125640290 | Magic Poofs Short Breathy (ProSoundEffects) | 1.04 |
| Universal | 9116406610 | Magic Poofs Thumpy Wheezy (ProSoundEffects) | 1.16 |
| Universal | 104120749893370 | Poof SFX | 0.93 |
| Ember | 9114437231 | Fire Extinguisher 1 (ProSoundEffects) | 0.99 |
| Ember | 7102029389 | Extinguish | 1.25 |
| Ember | 122817075153730 | flandre_flamekill | 1.64 |
| Glacier | 140692325552736 | WX_Ice_Crack_02 | 1.44 |
| Glacier | 1571353871 | Ice crack sound | 1.74 |
| Glacier | 112737750172501 | ice crack sfx123 | 2.85 |
| Tempest | 9119588633 | Static Rough 30 (ProSoundEffects) | 1.14 |
| Tempest | 90685318108666 | Electric_Current_Sparks_03 | 2.06 |
| Verdant | 102870135066164 | crouch_grass_right | 1.12 |
| Verdant | 9117088526 | Newspaper Wadding 16 (ProSoundEffects) | 1.44 |
| Verdant | 9117077081 | Newspaper Flutter 30 (ProSoundEffects) | 3.01 |
| Zephyr | 130945366711915 | AvatarArcticWindGust2 | 2.26 |
| Zephyr | 105585374282271 | AvatarArcticWindGust1 | 2.21 |
| Zephyr | 114595665883519 | wind whoosh | 3.15 |

- **Verdant gap.** There is no true "wilting leaves" sound. The grass and paper rustles are the nearest.
- **Trimming.** Sounds over 1.5 s would be cut short in play.

## 5b. Focused icon (P17b)

The final sheet is unchanged since the gold redraw. Sent beside the existing atlas (`StatusIcons.png`) to compare.
- **Same as the atlas:** the tile, stroke weights, corner radius and 200-px glyph grid (the same Blender build
  script), and the same 20 / 32 / 48 px previews.
- **Different:** gold on a gold tile, as you asked.
- Not uploaded.

## 6b. Fizzle sounds (P17b): verified candidates

- **The layers.** Each fizzle plays one universal sound plus one school layer. Both start `Fizzle.SoundLead`
  (0.25 s) before the fizzle animation's pop, so they land with it. The slots exist and stay silent until you pick
  IDs.
- **Checks.** Every ID below was checked in Studio on 2026-12-14: Audio type, free, public, and loads in this game.
- **Permissions.** Free public audio on the Creator Store may be used in experiences. I left out anything named
  after another game or its characters (e.g. Touhou, Mega Man, Minecraft, Pokemon), because those are likely ripped
  and a rights risk. That removes "flandre_flamekill" from the first list.
- **Previews.** Each Creator Store page plays the sound: `https://create.roblox.com/store/asset/<id>`.

| Layer | Asset ID | Name (creator) | Length (s) |
|---|---|---|---|
| Universal (descending tone, soft pop) | 6496063241 | Spell Fail (Spectral Party) | 1.36 |
| Universal | 5405414521 | Spell Fail (SpectrumSprinkles) | 2.44 |
| Universal | 160247625 | Fizzle 1 (Stickmasterluke) | 0.85 |
| Universal | 137810802402298 | Energy Fizzle (Beaconmaster127) | 0.37 |
| Universal | 104120749893370 | Poof SFX (C1RAXY) | 0.93 |
| Universal | 9125640290 | Magic Poofs Short Breathy (ProSoundEffects) | 1.04 |
| Ember (flame sputter, embers) | 9114437231 | Fire Extinguisher 1 (ProSoundEffects) | 0.99 |
| Ember | 7102029389 | Extinguish (gaugeweister) | 1.25 |
| Ember | 107486999351845 | damage_extinguish (gdaget) | 1.95 |
| Glacier (cracking, shattering ice) | 97439969644039 | Ice Spell SFX 6, shattering part (RbxVngSUCK) | 1.66 |
| Glacier | 140692325552736 | WX_Ice_Crack_02 (MSDLF) | 1.44 |
| Glacier | 77180791455569 | ice_shatter (UnknwnAlias) | 2.06 |
| Glacier | 80067573243829 | ice shattering (LLamentful) | 2.31 |
| Glacier | 9114855870 | Ice Block Drop To Concrete Shatter 1 (ProSoundEffects) | 2.10 |
| Tempest (short circuit) | 6851589964 | Short_Circuit2 (wafflesforall) | 1.56 |
| Tempest | 6851589701 | Short_Circuit1 (wafflesforall) | 2.15 |
| Tempest | 6851590204 | Short_Circuit3 (wafflesforall) | 2.10 |
| Tempest | 118156993756758 | Electricity Short Circuit 1 (lukaian3900hm) | 1.86 |
| Tempest | 9119588633 | Static Rough 30 (ProSoundEffects) | 1.14 |
| Verdant (wilting leaves, rustle) | 5108956689 | Leaves Rustling (RealSirStrider) | 3.13 |
| Verdant | 102870135066164 | crouch_grass_right (Bloonkii) | 1.12 |
| Verdant | 9117088526 | Newspaper Wadding 16 (ProSoundEffects) | 1.44 |
| Zephyr (wind dispersing) | 82350770186332 | Silent Wind Gust (ConeExpierence) | 1.08 |
| Zephyr | 74818885604525 | Woosh - Fast - Gust (lorenzosaudiostash) | 1.16 |
| Zephyr | 110536638811166 | wind_gust (Ragdoll Labs) | 1.73 |
| Zephyr | 130945366711915 | AvatarArcticWindGust2 (Konto3430) | 2.26 |

- **What I could and couldn't check.** I can check type, permissions and length, but I can't hear them. Whether
  each "descends", "sputters" or "wilts" needs your ear.
- **Timing.** Sounds over about 1.5 s get cut by the fizzle's end. After you pick, I'll set each layer's volume
  and any start offset so its loudest moment meets the pop.

## Decisions for you (P17b)

1. **Balance results.** Review them; finite decks and the wand stay off until you approve.
2. **Unlocked spells.** Done (P17c): the deck fills up again each time capacity grows.
3. **Focused icon sheet.** Approve it for upload.
4. **Fizzle sounds.** Pick one universal sound and one per school from 6b.
5. **Phone HUD.** A live 4v4 phone test, with `FiniteDeckDev` and `WandDev` on in a Team Test.
