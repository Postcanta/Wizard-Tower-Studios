# G27: something new at every level (option B picked)

Status: **option B picked and built** (branch `g/G27-level-unlocks`). What changed from the proposal below:

- Health and energy growth came from G26 instead (+10 health a level, +1 starting energy from level 5), so the
  "+health" and "+1 starting energy" rows below are already covered.
- Spell numbers were set to fit the per-energy rule and the sims:

| Level | Ember | Glacier | Tempest | Everyone |
|---|---|---|---|---|
| 2 | Static Strike | Static Strike | **Ball Lightning** (1 energy, 20-160) | |
| 3 | **Kindle** (1 energy, burn 30 x 3) | **Hailstorm** (3 energy, every enemy 180-220) | | |
| 4 | **Inferno Wyrm** (4 energy, every enemy 180-220, then burn 40 x 3), Frost Lance | **Glacial Bastion** (2 energy, shield 150 on every ally) | Thunder Drake, Frost Lance | |
| 6 | | | | Adept's Robe (+80 health, +3% power) |
| 9 | | | | Scholar's Hat (+50 health, +5% power) |
| 10 | | | | title "Master of <school>" on the badge |

Other schools get these spells later (Ball Lightning 5, Kindle and Hailstorm 6, Glacial Bastion 8, Inferno Wyrm 9).

Sim, level 4, a deck using the new spells vs the starter deck (`lune run tests/balance/report`), Sentinel alone:
Ember 57% (starter 68%), Glacier 64% (39%), Tempest 58% (49%). Against Thornlings alone: 71% (55%), 84% (72%),
87% (65%). So Glacier is no longer far behind alone, and the new spells pay off most against packs.

## The proposal as written (before the pick)

### The gap before G27 (after G22)

What each school can add to its deck, level by level (`ProgressionConfig.SpellUnlocks`). **Bold** = own school.

| Level | Ember | Glacier | Tempest |
|---|---|---|---|
| 1 | **Cinder Bolt**, Crystal Barrier, **Flame Serpent** | Cinder Bolt, **Crystal Barrier**, **Frost Lance** | Cinder Bolt, Crystal Barrier, **Static Strike** |
| 2 | Static Strike | Static Strike | — |
| 3 | — | — | — |
| 4 | Frost Lance | — | **Thunder Drake**, Frost Lance |
| 5 | — | Flame Serpent | Flame Serpent |
| 6 | — | — | — |
| 7 | Thunder Drake | Thunder Drake | — |
| 8–10 | — | — | — |

So: nobody gets anything at 3, 6 or 8–10; Ember and Glacier never get a second spell of their own; Tempest gets
nothing at 2. XP to level 10 is 4170 (about 40–50 fights), so the empty stretches are long.

## Option A: one new own-school spell per school, at level 3 (smallest change)

| School | Spell | Cost | Target | Effect | Role it adds |
|---|---|---|---|---|---|
| Ember | **Kindle** | 1 | one enemy | burn 35 a round for 3 rounds | cheap damage over time (counts toward the burn limit, G25) |
| Glacier | **Hailstorm** | 3 | all enemies | 110–140 damage | answer to packs (Thornlings, G24) |
| Tempest | **Ball Lightning** | 1 | one enemy | 20–160 damage | cheap gamble, fills low-energy rounds |

Uses only effect kinds we already have (Damage, Burn). About a day of work with tests and sims. Levels 6 and 8–10
stay empty.

## Option B: a spell or a perk at every level (recommended)

Option A, plus non-spell rewards so no level is empty. Ties in with G26 (health and energy growth):

| Level | Everyone gets | Own-school spell |
|---|---|---|
| 2 | — | Tempest: **Ball Lightning** (moved from 3) |
| 3 | — | Ember: **Kindle**; Glacier: **Hailstorm** |
| 4 | — | Tempest: Thunder Drake (as now); Ember and Glacier: a signature spell (below) |
| 5 | +health (G26) | — |
| 6 | a gear reward (robe or hat with +power) | — |
| 7 | — | (others' spells, as now) |
| 8 | +health (G26) | — |
| 9 | a gear reward | — |
| 10 | +1 starting energy (G26) | a title or robe trim per school |

Level-4 signatures for Ember and Glacier, to match Thunder Drake:

| School | Spell | Cost | Target | Effect |
|---|---|---|---|---|
| Ember | **Inferno Wyrm** | 4 | all enemies | 140–180 damage, then burn 40 a round for 2 rounds on each |
| Glacier | **Glacial Bastion** | 3 | all allies | shield 150 each (needs a new "AllAllies" target: small change) |

Costs more work (gear items, one new targeting kind, G26), about 2–3 days, but every level gives something.

## Option C: keep levels as they are, add gear instead

No new spells. Each empty level unlocks a shop item or a quest reward (robes and hats with power or health). Least
game-design risk, but the Spellbook stays thin and Ember and Glacier still have one own spell each.

## Questions for the user

1. A, B or C (or a mix)?
2. Should own-school spells stay locked to other schools for good, or open up later (as now with the `other` level)?
3. Health and energy growth (B, levels 5, 8, 10) depends on the G26 choice: OK to tie them together?

Every new spell gets the usual checks before merge: SpellConfig tests, the balance report (solo and duo, Sentinel and
Thornlings), and a playthrough step.
