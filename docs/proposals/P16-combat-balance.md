# P16: combat balance report (Verdant, finite deck progression, exhaustion, combined systems)

Baseline: Studio v167 (arcane-academy a558008). Finite decks and initiative are off; nothing here changes the game's
numbers. Prototypes live in `src/shared/Spells/SpellExperiments.luau` and are only switched on by the sim runner
(`lune run tests/balance/p16 <suite> [patches] [battles]`, seed 1234). Raw outputs were kept in the session scratchpad
(p16sim/); every figure below is from them. Win rates are bot play (BalanceSim), 400 battles a cell for P16A and
100-200 for the others (about +-5 points of noise at 100).

## P16A: solo Verdant

**Diagnosis** (round-limit rules, today's sim decks):

| Solo, level 10 | Colossus win / rounds / hit the 20-round limit | Sentinel boss win / rounds |
|---|---|---|
| Ember | 85% / 15.8 / 2% | 40% / 9.4 |
| Glacier | 64% / 17.1 / 18% | 42% / 9.9 |
| Tempest | 78% / 10.5 / 0% | 59% / 6.5 |
| Zephyr | 65% / 17.6 / 17% | 26% / 9.8 |
| **Verdant** | **37% / 19.0 / 62%** | **21% / 11.7** |

- Verdant spends 44% of its energy on healing and support (other schools: 4-30%), so solo it deals the least damage
  a round. Against the Colossus (1150 health, Guarded 30% every other round) that pushes most fights into the round
  limit: Verdant does not lose on health, it runs out of time.
- Its 4-energy capstone, Ancient Guardian (280-340, 78 per energy), is less efficient than its 2-energy Nature's
  Touch (160-180, 85 per energy).
- Vitality (charges from healing) only adds +20% a charge to Nature's Touch, so healing barely feeds offense.
- Spell use (solo Colossus): Nature's Touch 24%, Ancient Guardian 17%, Renewal 17%, Life Bond 15%, Bloom 14%,
  Steady Roots 3%, Sanctuary 2%.

**Prototypes** (existing spells only; solo Verdant win %, then the change across every Verdant party):

| Patch | Col L5 | Col L10 | Boss L5 | Boss L10 | Sentinel L10 | Thicket L10 | Col L10 limit hit | Parties with Verdant (mean / max) |
|---|---|---|---|---|---|---|---|---|
| none (today) | 47 | 37 | 16 | 21 | 88 | 76 | 62% | - |
| Touch 190-210 | 56 | 52 | 27 | 35 | 93 | 81 | 48% | +0.2 / +8 |
| Empower +40% | 50 | 50 | 28 | 36 | 92 | 76 | 50% | -0.2 / +7 |
| Guardian 340-400 | 60 | 55 | 26 | 34 | 90 | 81 | 45% | +1.2 / +8 |
| Guardian cost 3 | 47 | 40 | 25 | 30 | 94 | 84 | 60% | +1.7 / +13 |
| Touch 190-210 + Empower 40 | 67 | 59 | 42 | 50 | 95 | 80 | 41% | +1.0 / +9 |
| **Guardian 340-400 + Empower 40** | **66** | **65** | **29** | **40** | **96** | **80** | **34%** | **+1.3 / +7** |
| Guardian 340-400 + Touch 175-195 | 63 | 65 | 33 | 38 | 90 | 78 | 34% | +1.2 / +12 |
| Guardian 340-400 + Empower 30 | 61 | 60 | 30 | 38 | 93 | 78 | 40% | +0.4 / +6 |

**Applied on this branch (approved 2026-12-14):** Ancient Guardian 280-340 -> 340-400, and Nature's Touch empower 20 -> 40 (+40% a
Vitality charge). Solo Verdant lands with the other schools (Colossus 65% vs Glacier 64 / Zephyr 65; boss 40% vs
Ember 40 / Glacier 42), the round-limit share drops from 62% to 34%, and parties move about +1 point (noise). No
healing number changes, so group healing is untouched; the empower change rewards healing with damage, which keeps
the identity. Touch + Empower is stronger on the boss (50%, above every school but Tempest) and is the alternative if
the boss should be easier for Verdant.
With 20-card finite decks the same patch takes solo Verdant from 9% to 44% on the level-10 Colossus (out of cards
90% -> 55%) and from 15% to 40% on the level-10 boss; parties stay within +-8.

## P16B: finite deck progression

Decks built by priority (best damage per energy first, then the rest; copies added one round at a time, so a
smaller deck keeps its variety), sizes 12/16/20/24/30, copy limits 3/4/5, solo each school and a party of four,
levels 1/3/5/10, all four encounters, 100 battles a cell. Format: win % / ran out of cards %.

What the pool allows (copy limit 3 -> 5): level 1 has 3 spells, so 9 -> 15 cards; level 3, 15-18 -> 25-30; level 5+
fills 30 either way.

| Finding | Evidence |
|---|---|
| **Level 1 is broken by a copy limit of 3** (9 cards). | Hollow Sentinel L1 solo: 0-3% win, 52-73% ran out. With 5 copies (15 cards): Verdant 84%, Ember 75%, Tempest 27%, Glacier 9%, Zephyr 3%. The first fight needs ~12-15 cards. |
| Copy limit matters only at levels 1-4. | From level 5 the copy-3 and copy-5 rows are identical up to 20 cards: there are enough spells. |
| **Bigger is not better for short fights.** | Thicket L10 Tempest 94% at 12 cards -> 74% at 30; Boss L5 Tempest 68 -> 38-52; extra cards dilute the best ones. Optimal decks for 6-10 round fights are 12-16 cards. |
| Long solo fights need 20-24 cards. | Colossus L10 solo: Ember 0/27/43/92/90% at 12/16/20/24/30; Glacier 2/3/89/97/99; Verdant 0/3/3/95/93. 16 cards loses on deck alone. |
| Parties barely care. | Four players win 94-100% at L5-10 at every size from 12; nobody runs out. |
| Level 3 Colossus is out of reach solo for Verdant and Zephyr at any size (0-1%). | Content-level issue, not deck size. |
| A 15% shorter Colossus (health x0.85) shifts the solo need from 24 to 20 cards for Ember and Glacier (L10: 96% and 100% at 20); Verdant still needs 24. | decks-shorter run |
| Longest fight 33 rounds (Verdant L3 Colossus, 30 cards); no 50-round backstop hits anywhere. | |

**Recommended progression** (needs approval; enforced as maximums, never filled for the player):

| Level | Deck capacity | Copy limit | Starter deck |
|---|---|---|---|
| 1-2 | 15 | 5 | 12-15 cards: 5 basic attack, 4 school spell, 3 Cinder Bolt (today: 7) |
| 3-4 | 20 | 4 | |
| 5-9 | 24 | 3 | |
| 10+ | 30 | 3 | |

Keep the minimum deck at 6, and show "recommended 12-20" in the deck screen rather than pushing players to the cap.
If capacities stay at today's 16, solo players must not face the Colossus with finite decks on: about 95% run out.

## P16C: deck exhaustion

Baseline kept: one-round party grace, then OutOfSpells; 50-round hidden cap. Prototype (sims only, never in the
game): a free wand card (0 energy, no card used, 30-40 damage, school "Wand", so it never sets off a team-up).
20-card finite decks, 200 battles a cell.

| Mode | Mean win (all 84 cells) | Losses from running out | Longest fight | Backstop hits |
|---|---|---|---|---|
| Baseline (out = done) | 49.8% | up to 98% of fights (L1 Colossus) | 25 | 0 |
| Wand once out of cards | 53.8% | 0 | 35 | 0 |
| Wand always in hand | 47.9% | 0 | 37 | 0 |

- Wand when out turns running out into a slow grind: Colossus L10 solo Glacier 41 -> 85%, Ember 56 -> 88%, Verdant
  9 -> 44%; level-1 four-player Thicket 0 -> 96% but 21 rounds on average (30 max).
- Wand always loses bot win rate (bots spend turns on it) but a human would use it as a free action.
- **Exploits found:**
  1. *Interrupt bait*: a fizzle costs the card and its energy (P13). Casting the free wand into a telegraphed Static
     Snap costs nothing, so the interrupt loses its teeth. Rule needed: the wand can't be cast into a snap, or a
     snap still Delays the caster.
  2. *Energy banking*: wand + bank energy to 8 every turn, then dump 4-cost spells; a strict upgrade over Pass.
  3. *Stalling*: no stall to the 50-round cap in 33,600 sim battles, but a wand-only party against a healing enemy
     could out-last the round cap in principle; keep the 50-round safety.
- Recommendation: keep today's exhaustion rule. If a wand is wanted, only once a player's deck and hand are empty,
  never into a snap, and with its damage under the enemy's healing per round so it can't carry a fight alone.

## P16D: systems together

Finite decks at 20 cards, 200 battles a cell. Modes: initiative on; bots that cast into snaps (new players);
players 2-4 walk in at round 3 (with reinforcements); all together.

| Effect | Size |
|---|---|
| Initiative | -4 to +6 points; fights +0.3 rounds. Harmless. |
| Casting into snaps (fizzles) | 0.5-0.9 fizzles a Colossus fight. Solo it compounds with finite decks: Glacier L10 41 -> 22%, ran out 61 -> 80%; Verdant L5 80 -> 68%. Parties: -4 to +3. |
| Joining at round 3 | +1 to +2 rounds; four-player boss L5 84 -> 67%; pairs -16 to +6 (Tempest+Verdant Thicket L5 92 -> 76). |
| Everything on | Parties 57-96% on the bosses, 82-100% on the Thicket; out of cards at most 5%; longest 24 rounds. |
| Team-ups | Unchanged by every mode (four players 6.0-8.6 a fight, pairs 0.1-2.9). |
| Focused / Steady Roots | Bots cast it on 3% of Verdant's turns (only when a snap is aimed at an ally). |
| Healing / shields | Glacier+Verdant beats Tempest+Verdant in every cell (boss 68-82%, Colossus 90-96%); no healing change is proposed. |

The one combined risk is solo play: finite decks + fizzles + the Colossus stack. Parties absorb all of it.

## P16E: presentation

- **Focused icon**: original, drawn by `art/vfx/status-icons/build_icons.py` (glyph in icon_spec.py: two leaves cupped
  round a point of focus on a rooted stem). It starts a second sheet, `StatusIcons2.png` (the first is full), and is
  registered as `StatusIconSheet2` with no asset id: the chip keeps the Bond icon until you approve the upload.
- **Focused aura** (StatusFx `shapes.Focused`, live): a quiet ring on the dais with three roots pressed into it, the
  one aura that never spins; shrugging off an interrupt makes the ring swell and sheds a puff of leaves (Used).
- **Fizzle sounds** (Creator Store, for you to audition; none chosen):
  Universal 9125640290, 9116406610, 160247625, 137810802402298; Ember 9114437231, 7102029389; Glacier 1571353871,
  140692325552736; Tempest 90685318108666; Zephyr 98988586485880, 114595665883519; Verdant none found.
- **Finite deck HUD** (HudLayout math, the rectangles BattleHud draws): desktop, laptop and tablet are clear at text
  sizes 1 and 1.5. **On all three phone sizes with 4 enemies, the Deck and Discard buttons cover enemy rows 2-4, and
  Pass covers row 4 (Pass is a P11 issue, with or without finite decks).** Four rows need 226 px; a 375-px phone has 201
  above Pass and 101 above Discard. Options (needs a choice): (a) on phones, 3+ enemies use half-height rows (name + bar, statuses on tap);
  (b) phones move Deck/Discard into one "Deck" button left of Pass, with Discard inside the deck list; (c) both.
  Recommended (c). Not changed in this branch.

## P16F: live validation

Not done: this needs you to publish v167 and real players. The checklist is in P16-live-checklist.md.

## Decisions for you

1. ~~Verdant~~: approved and applied (Ancient Guardian 340-400, Nature's Touch empower 40); the rerun matches the
   prototype exactly.
2. Deck progression table above (15/20/24/30 capacity, 5/4/3/3 copies, a 12-15 card starter deck) before finite
   decks are switched on.
3. Exhaustion: keep today's rule (recommended), or prototype the wand in-game with the snap rule.
4. Phone HUD with 4 enemies: option (a), (b) or (c).
5. Upload `StatusIcons2.png` (the Focused icon) as an image asset.
6. Pick fizzle sounds from the list (or ask for more).
