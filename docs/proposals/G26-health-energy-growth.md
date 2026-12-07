# G26: health and energy growth from levels and clothing (option B picked)

Status: **option B picked and built** (branch `g/G26-growth`): +10 health per level after the first and +1 starting
energy from level 5, on top of gear. Numbers in `ProgressionConfig.Growth`. The rest of this page is the comparison
that led to it.

Result in the sim (starter decks, no gear, no new spells; `lune run tests/balance/report`), Sentinel, alone / two of a school:

| Level | Ember | Glacier | Tempest |
|---|---|---|---|
| 1 | 59% / 46% | 34% / 74% | 43% / 68% |
| 3 | 64% / 54% | 36% / 79% | 46% / 72% |
| 5 | 83% / 80% | 42% / 85% | 50% / 77% |
| 10 | 91% / 90% | 55% / 94% | 61% / 84% |

The energy at level 5 helps Ember most (Flame Serpent on turn 1). Solo Glacier stays the weakest; G27 (new spells)
is the place to fix that.

## Before the pick

Before G26, every player started a battle with 700 health and 2 energy
(`BattleRules`). Gear already adds health: Novice Hat +20, Trail Boots +30, Warden's Cloak +60 (+110 by the end of
the current quests). Levels add nothing yet.

## What the sim says (starter decks, 1000 fights each, win %)

S = Hollow Sentinel, T = Thornling Thicket (G24). 1p = alone, 2p = two players of the same school.

| Extra for each player | S 1p E / G / T | S 2p E / G / T | T 1p E / G / T | T 2p E / G / T |
|---|---|---|---|---|
| nothing (today) | 58 / 35 / 43 | 44 / 74 / 70 | 46 / 63 / 59 | 69 / 99 / 81 |
| +50 health | 72 / 44 / 50 | 63 / 87 / 79 | 60 / 79 / 70 | 83 / 100 / 86 |
| +100 health | 82 / 54 / 64 | 75 / 96 / 86 | 71 / 90 / 79 | 92 / 100 / 94 |
| +200 health | 95 / 78 / 82 | 93 / 100 / 96 | 92 / 98 / 90 | 99 / 100 / 99 |
| +1 starting energy | 70 / 35 / 43 | 72 / 74 / 70 | 64 / 63 / 59 | 89 / 99 / 81 |
| +100 health and +1 energy | 92 / 54 / 64 | 92 / 96 / 86 | 90 / 90 / 79 | 98 / 100 / 94 |

What this means:
- **Health is a strong lever.** Every +50 health is roughly +10 to +15 points of win rate. With the current quest gear
  (+110) the Sentinel already gets much easier by quest 3.
- **+1 starting energy only helps Ember** with today's decks (Flame Serpent costs 3, so it can open with it). It also
  fixes the two-Ember problem from G25 (44% -> 72%). Glacier and Tempest don't change, because their best openers cost 2.
- Whatever we pick, later enemies need more health to match (new zones, G24-style packs). Growth means nothing if
  every enemy stays at level-1 strength.

## Options

### A. Gear only (closest to today)
Levels give spells (G27); health and energy come only from clothing. Add more items over time (shop, drops), with
energy on rare items (for example a robe with +1 starting energy). Easiest to balance: we control every item.

### B. Small level growth plus gear (recommended)
+10 health per level (+90 at level 10) and **+1 starting energy at level 5** for everyone, plus gear as now.
Feels like growing up without making gear pointless. Enemies in later zones start where a level-5 player is.

### C. Big level growth (Wizard101-style curve)
+25 health per level (+225 at level 10), +1 starting energy at levels 5 and 10, gear on top. Strongest sense of
progress; needs every enemy past the wood to be tuned per level band, and the Sentinel would be trivial after level 4.

## Work once picked (about a day)
- `ProgressionConfig`: health per level and energy milestones; `ProgressHub.loadout` adds them to `bonusHealth` and a
  new `bonusEnergy`; `CombatRules` uses `bonusEnergy` for the player's starting energy (not the cap or the gain).
- The badge and Spellbook show the player's health and starting energy.
- Tests, the balance report by level band, PLAYTHROUGH steps.

## Questions for the user
1. A, B or C (or other numbers)?
2. Should starting energy grow at all, or stay at 2 and come only from rare gear?
3. Is it fine for the Sentinel to get easy as you level, as long as new zones bring harder enemies?
