# P17: deck progression, the wand, phone HUD, Focused icon, fizzle sounds

Branch `g/P17-decks-wand-hud` (from 54d5127). Combat only. Everything new is off: finite decks
(`BattleRules.FiniteDeck.Enabled = false`) and the wand (`BattleRules.Wand.Enabled = false`). In Studio the
`ServerScriptService` attributes `FiniteDeckDev` and `WandDev` turn them on for testing. Nothing was uploaded,
published or merged, and nothing changes for players until the flags go on.

## 1. Deck progression (data only until finite decks go on)

`ProgressionConfig.FiniteDeck` and `ProgressionConfig.deckLimits(level, bonus)`:

| Levels | Most cards |
|---|---|
| 1-2 | 16 |
| 3-4 | 20 |
| 5-6 | 24 |
| 7-9 | 28 |
| 10 | 30 |

- At most 5 copies of one spell, at every level. Hands stay at 5 cards. Capacity is a most, never a size to fill.
- `bonus` adds capacity (for an equippable deck later).
- Bigger starter decks (14 cards each) from the same level-1 spells, e.g. Verdant: Nature's Touch 5, Bloom 4,
  Cinder Bolt 5.
- The deck editor keeps today's limits (16 cards, 3 copies) until finite decks are switched on. Wiring it to
  `deckLimits` is part of switching them on.

## 2. The wand

- **A free attack every player always has.** It costs no card and no energy, does 30-40 damage, and has one target.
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

## 6. Fizzle sounds: candidates (not wired in yet)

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

## Decisions for you

1. **Level 1-2 decks.** Recommended: finite decks start at level 3 (levels 1-2 keep today's reshuffling 7-card
   starters). Other choices: accept the level-1 drop, or tune further.
2. **Wand.** Damage 30-40 (recommended), and turn it on with finite decks.
3. **When finite decks go on** (with the wand). Levels 3-10 come out at 70.3% vs 68.6% today.
4. **Phone HUD.** Approve the previews. A real-phone check is still to do.
5. **Focused icon.** Approve the sheet, then upload.
6. **Fizzle sounds.** Pick one universal sound and one per school.
