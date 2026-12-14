# Balance baseline (G30, G32)

Reproducible numbers to compare every balance change against. Regenerate with:

```powershell
lune run tests/balance/matrix 1000
```

It plays seeded bot battles through the real engine (`tests/balance/BalanceSim.luau`). The same code always gives the same numbers, so any change in a row comes from a code or config change. Paste the output below when a balance change merges, and say what moved in the PR.

**Columns:**
- **Win:** share of battles won.
- **Rounds:** average fight length.
- **Damage/energy:** damage dealt to enemies, burns and shield hits included, per energy the players spent.
- **Health left:** the party's remaining health share in won battles (survivability).

**Decks:**
- **Level 1:** each school's starter deck.
- **Level 10:** the starter deck plus two copies of every own-school spell unlocked by level 10, with level-10 health and energy growth. No gear.

**Bots:** see the comment at the top of `BalanceSim.luau`. They play simply and never time their spells well, so real players do better. Compare rows with each other, not with live win rates.

## Baseline: v47 (before G31)

Seed 1234, 1000 battles per row. Win %, average rounds, damage to enemies per energy spent, party
health left in won battles.

### Level 1 (starter decks) vs Hollow Sentinel

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 58% | 9.1 | 59 | 14% |
| Glacier | 69% | 9.0 | 72 | 21% |
| Tempest | 62% | 7.2 | 74 | 22% |
| Ember + Ember | 72% | 7.2 | 57 | 27% |
| Ember + Glacier | 85% | 6.4 | 63 | 35% |
| Ember + Tempest | 78% | 6.3 | 64 | 31% |
| Glacier + Glacier | 86% | 6.1 | 69 | 38% |
| Glacier + Tempest | 84% | 5.9 | 70 | 37% |
| Tempest + Tempest | 80% | 5.7 | 71 | 37% |

### Level 1 (starter decks) vs Thornlings

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 56% | 7.5 | 51 | 14% |
| Glacier | 63% | 8.6 | 51 | 21% |
| Tempest | 59% | 6.7 | 58 | 25% |
| Ember + Ember | 91% | 11.0 | 51 | 27% |
| Ember + Glacier | 93% | 10.8 | 56 | 31% |
| Ember + Tempest | 84% | 10.7 | 55 | 29% |
| Glacier + Glacier | 100% | 8.7 | 67 | 46% |
| Glacier + Tempest | 87% | 10.3 | 59 | 36% |
| Tempest + Tempest | 80% | 10.2 | 60 | 30% |

### Level 10 (full school decks) vs Hollow Sentinel

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 74% | 10.2 | 55 | 21% |
| Glacier | 93% | 10.3 | 51 | 24% |
| Tempest | 83% | 6.4 | 78 | 24% |
| Ember + Ember | 89% | 7.1 | 51 | 40% |
| Ember + Glacier | 97% | 6.5 | 53 | 50% |
| Ember + Tempest | 96% | 5.5 | 64 | 42% |
| Glacier + Glacier | 99% | 5.9 | 54 | 55% |
| Glacier + Tempest | 99% | 5.1 | 63 | 52% |
| Tempest + Tempest | 97% | 4.6 | 77 | 45% |

### Level 10 (full school decks) vs Thornlings

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 93% | 6.5 | 63 | 32% |
| Glacier | 93% | 7.0 | 55 | 32% |
| Tempest | 95% | 5.0 | 84 | 34% |
| Ember + Ember | 100% | 5.6 | 94 | 58% |
| Ember + Glacier | 100% | 6.1 | 85 | 61% |
| Ember + Tempest | 100% | 4.9 | 109 | 57% |
| Glacier + Glacier | 100% | 6.6 | 76 | 59% |
| Glacier + Tempest | 100% | 5.1 | 103 | 61% |
| Tempest + Tempest | 100% | 4.1 | 137 | 63% |

## Reading it
- **Ember is the weakest school** (G31): the lowest damage per energy at level 1 (59 vs 72-74) and the weakest pair (Ember + Ember 72% vs 78-86% for the other pairs). Its damage comes as burns over three rounds, so much of it lands late or after the fight is decided.
- **Level 10 is easy against both enemies** (most parties win 93-100%). The enemies don't grow with player levels yet. That's for P9 (enemy AI and bosses), not a school balance problem.
- **Glacier + Glacier against Thornlings wins 100% at level 1.** Hailstorm isn't in the starter deck, so this comes from Frost Lance's high damage per energy against small enemies. Watch it in G33.

## After G31 (Flame Serpent hits 120-140 and burns 70 for 2 rounds; was 110-130 and 45 for 3)

### Level 1 (starter decks) vs Hollow Sentinel

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 70% | 8.9 | 64 | 15% |
| Glacier | 69% | 9.0 | 72 | 21% |
| Tempest | 62% | 7.2 | 74 | 22% |
| Ember + Ember | 83% | 6.7 | 61 | 36% |
| Ember + Glacier | 84% | 6.3 | 64 | 35% |
| Ember + Tempest | 83% | 6.0 | 66 | 33% |
| Glacier + Glacier | 86% | 6.1 | 69 | 38% |
| Glacier + Tempest | 84% | 5.9 | 70 | 37% |
| Tempest + Tempest | 80% | 5.7 | 71 | 37% |

### Level 1 (starter decks) vs Thornlings

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 68% | 7.3 | 53 | 21% |
| Glacier | 63% | 8.6 | 51 | 21% |
| Tempest | 59% | 6.7 | 58 | 25% |
| Ember + Ember | 98% | 9.2 | 59 | 34% |
| Ember + Glacier | 97% | 9.9 | 59 | 35% |
| Ember + Tempest | 90% | 9.9 | 59 | 33% |
| Glacier + Glacier | 100% | 8.7 | 67 | 46% |
| Glacier + Tempest | 87% | 10.3 | 59 | 36% |
| Tempest + Tempest | 80% | 10.2 | 60 | 30% |

### Level 10 (full school decks) vs Hollow Sentinel

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 80% | 9.9 | 56 | 23% |
| Glacier | 93% | 10.3 | 51 | 24% |
| Tempest | 83% | 6.4 | 78 | 24% |
| Ember + Ember | 91% | 6.9 | 53 | 41% |
| Ember + Glacier | 98% | 6.4 | 53 | 50% |
| Ember + Tempest | 96% | 5.4 | 65 | 42% |
| Glacier + Glacier | 99% | 5.9 | 54 | 55% |
| Glacier + Tempest | 99% | 5.1 | 63 | 52% |
| Tempest + Tempest | 97% | 4.6 | 77 | 45% |

### Level 10 (full school decks) vs Thornlings

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 94% | 6.5 | 63 | 34% |
| Glacier | 93% | 7.0 | 55 | 32% |
| Tempest | 95% | 5.0 | 84 | 34% |
| Ember + Ember | 100% | 5.6 | 95 | 58% |
| Ember + Glacier | 100% | 6.0 | 86 | 61% |
| Ember + Tempest | 100% | 4.9 | 109 | 58% |
| Glacier + Glacier | 100% | 6.6 | 76 | 59% |
| Glacier + Tempest | 100% | 5.1 | 103 | 61% |
| Tempest + Tempest | 100% | 4.1 | 137 | 63% |

G31 deltas against the baseline (level 1, Sentinel):
- Ember solo: 58% → 70% (Glacier 69%, Tempest 62%).
- Ember + Ember: 72% → 83% (other pairs 78-86%).

Ember keeps burning as its identity; the burn just pays off sooner. Option B from the plan (a much stronger first hit, 150-170) overshot: Ember solo reached 82%.

## G33 finding: enemies share four player spells
The Hollow Sentinel and the Thornlings cast Cinder Bolt, Static Strike, Frost Lance and Crystal Barrier from the same spell list as players. Tuning any of those moves enemy damage too. For example, raising Static Strike's floor from 60 to 90 lifted Tempest solo from 62% to 68%, but dropped Glacier solo from 69% to 50%, because the Sentinel hit harder. Flame Serpent (G31) is player-only, so G31 didn't have this problem.

Tempest's starter deck has no other lever: trading a Cinder Bolt for a second Crystal Barrier dropped Tempest solo to 50%. Tuning Tempest (62%) and Glacier at level 10 (94%) cleanly needs the enemies to have their own spells first (proposed: enemy-only copies with today's numbers, as the start of P9's enemy archetypes).

## After G33 (enemies have their own spells; player Static Strike 75-255, was 60-260)

### Level 1 (starter decks) vs Hollow Sentinel

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 70% | 8.9 | 64 | 15% |
| Glacier | 69% | 9.0 | 72 | 21% |
| Tempest | 66% | 7.2 | 76 | 22% |
| Ember + Ember | 83% | 6.7 | 61 | 36% |
| Ember + Glacier | 84% | 6.3 | 64 | 35% |
| Ember + Tempest | 85% | 5.9 | 66 | 35% |
| Glacier + Glacier | 86% | 6.1 | 69 | 38% |
| Glacier + Tempest | 87% | 5.7 | 72 | 37% |
| Tempest + Tempest | 86% | 5.5 | 73 | 38% |

### Level 1 (starter decks) vs Thornlings

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 68% | 7.3 | 53 | 21% |
| Glacier | 63% | 8.6 | 51 | 21% |
| Tempest | 64% | 6.8 | 60 | 24% |
| Ember + Ember | 98% | 9.2 | 59 | 34% |
| Ember + Glacier | 97% | 9.9 | 59 | 35% |
| Ember + Tempest | 91% | 9.8 | 60 | 33% |
| Glacier + Glacier | 100% | 8.7 | 67 | 46% |
| Glacier + Tempest | 91% | 10.3 | 60 | 35% |
| Tempest + Tempest | 82% | 9.9 | 62 | 33% |

### Level 10 (full school decks) vs Hollow Sentinel

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 80% | 9.9 | 56 | 23% |
| Glacier | 93% | 10.3 | 51 | 24% |
| Tempest | 86% | 6.4 | 79 | 25% |
| Ember + Ember | 91% | 6.9 | 53 | 41% |
| Ember + Glacier | 98% | 6.4 | 53 | 50% |
| Ember + Tempest | 96% | 5.4 | 66 | 43% |
| Glacier + Glacier | 99% | 5.9 | 54 | 55% |
| Glacier + Tempest | 99% | 5.0 | 64 | 52% |
| Tempest + Tempest | 97% | 4.5 | 77 | 46% |

### Level 10 (full school decks) vs Thornlings

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 94% | 6.5 | 63 | 34% |
| Glacier | 93% | 7.0 | 55 | 32% |
| Tempest | 96% | 4.9 | 85 | 35% |
| Ember + Ember | 100% | 5.6 | 95 | 58% |
| Ember + Glacier | 100% | 6.0 | 86 | 61% |
| Ember + Tempest | 100% | 4.9 | 110 | 58% |
| Glacier + Glacier | 100% | 6.6 | 76 | 59% |
| Glacier + Tempest | 100% | 5.1 | 101 | 61% |
| Tempest + Tempest | 100% | 4.1 | 136 | 62% |

G33 deltas (level 1, solo, Sentinel / Thornlings):
- Tempest: 62% / 60% → 66% / 64%. Ember (70% / 68%) and Glacier (69% / 63%) are unchanged.
- Pairs with Tempest: 85-87% at level 1 vs the Sentinel (other pairs 83-86%).

The enemy copies kept today's numbers, so moving them to their own spells changed nothing by itself (the seeded matrix was identical). Static Strike keeps its wide swing; only the floor rose, because a +30 floor overshot to 80%.

Not tuned yet: at level 10, Glacier solo wins 94% vs Ember 81% and Tempest 85%. Glacier also has the longest fights and the lowest damage per energy, which fits a defensive school. Every school wins too much at level 10 because enemies don't grow with player level. Tune level 10 after P9 gives enemies that growth, not before.

## G35: Spellbreaker (dispel)
Tempest, 2 energy, unlocks at level 5 (others 7). It breaks the target's shield and boost, then strikes for 80-100. Level 1 is unchanged, because Spellbreaker isn't in any starter deck. At level 10, solo Tempest wins 84% vs the Sentinel (no change) and 90% vs Thornlings (was 94%). Thornlings never shield, so the card is weaker there. That's on purpose: it's a tool against shields, not raw damage.

## G36: Wildfire Mark (trap)
Ember, 1 energy, unlocks at level 5 (others 7). It hits for 30-40, then marks the target: the next spell damage it takes, from anyone, is 50% bigger. Burn ticks don't set the mark off, marks don't stack (the bigger one stays), and a mark lasts until it goes off.

The level-10 Ember deck in the matrix is already full (16 cards) without it, so the matrix is unchanged. Swapping it in for Kindle (seed 1234, 1000 battles, level 10):

| Party vs enemy | With Kindle | With Wildfire Mark |
|---|---|---|
| Ember vs Sentinel | 80%, 9.9 rounds | 85%, 9.7 rounds |
| Ember + Ember vs Sentinel | 91% | 92% |
| Ember + Glacier vs Sentinel | 98% | 98% |
| Ember + Tempest vs Sentinel | 97% | 96% |
| Ember vs Thornlings | 94%, 6.5 rounds | 94%, 6.3 rounds |

It's a small gain that narrows the solo gap to Glacier (93%) without passing it. Level 1 is unchanged (it isn't in a starter deck).

## G37: Frozen Guard (taunt)
Glacier, 2 energy, unlocks at level 5 (others 8). It gives an ally a 150 shield, and for this round and the next, enemies must aim single-target spells at that ally. Enemies plan around it, and a spell aimed elsewhere before the taunt is redirected when it lands. Spells that hit every foe aren't pulled. A taunter who falls or disconnects draws nothing. With two taunters, the first in turn order draws the attacks.

The level-10 Glacier deck in the matrix now includes it (2 more defense cards). Solo Glacier at level 10 dropped from 93% to 86% vs the Sentinel and from 93% to 88% vs Thornlings, and Glacier pairs dropped 0-2 points. That brings Glacier in line with Ember (80%) and Tempest (84%), but the cause is the simulated deck carrying fewer attacks, not the spell.

Taunt compared alone (Frozen Guard swapped in for Glacial Bastion, same shield; seed 1234, 1000 battles):

| Party vs Sentinel | Level 5, Bastion | Level 5, Guard | Level 10, Bastion | Level 10, Guard |
|---|---|---|---|---|
| Glacier | 86% | 86% | 93% | 92% |
| Glacier + Ember | 92% (46% hp) | 90% (41% hp) | 96% | 95% |
| Glacier + Tempest | 97% | 97% | 100% | 99% |
| Glacier + Glacier | 98% (52% hp) | 97% (46% hp) | 99% | 99% |

Taunt doesn't reduce damage; it moves it onto the Glacier player. That's why the party keeps a little less health and fights end slightly sooner (the bots put the taunt on themselves). Its real value, keeping a hurt ally from falling, barely shows in win rates while pairs win 90-100%. It's not too strong. Tune it from live play and after P9 makes fights harder.

## G38: Mirror Ice (reflect)
Glacier, 2 energy, unlocks at level 6 (others 9). It gives an ally a 100 shield and a 120-point mirror. Half of each spell hit they take from a foe (shield and health together) goes straight back to the caster until the 120 is spent. Burn ticks don't trigger it, reflected damage is never reflected again, and a new mirror replaces a smaller one.

The level-10 Glacier deck in the matrix is full without it, so the matrix is unchanged. Swapped in for Glacial Bastion (seed 1234, 1000 battles). With an 80 shield it was 2-4 points worse solo, so it ships with 100:

| Party | L6 Sentinel, Bastion | L6 Sentinel, Mirror | L10 Sentinel, Bastion | L10 Sentinel, Mirror | L10 Thornlings, Bastion | L10 Thornlings, Mirror |
|---|---|---|---|---|---|---|
| Glacier | 82%, 11.3 rounds | 84%, 9.9 rounds | 86% | 89% | 88% | 90% |
| Glacier + Ember | 92% | 93% | 95% | 96% | 100% | 100% |
| Glacier + Tempest | 97% | 97% | 99% | 98% | 100% | 100% |
| Glacier + Glacier | 94% | 96% | 98% | 98% | 100% | 100% |

It's an even trade for Bastion: within about 3 points either way. Fights end about a round sooner and the party keeps a little less health (less shield, more damage back).

## G39: Storm Charge (energy generation)
Tempest, 1 energy, unlocks at level 6 (others 8). You or an ally gains 3 energy at once, up to the usual max (8). You spend your one action for the round, so it can't chain. It pays off as a bigger spell next round, or as an ally's spell this round if they act later.

The level-10 Tempest deck in the matrix is full without it, so the matrix is unchanged. Swapped in for Static Hex (seed 1234, 1000 battles):

| Party | L6 Sentinel, Hex | L6 Sentinel, Charge | L10 Sentinel, Hex | L10 Sentinel, Charge | L10 Thornlings, Hex | L10 Thornlings, Charge |
|---|---|---|---|---|---|---|
| Tempest | 80% | 80% | 84% | 87% | 90% | 92% |
| Tempest + Ember | 86% | 86% | 91% | 89% | 100% | 100% |
| Tempest + Glacier | 95% | 95% | 97% | 97% | 100% | 100% |
| Tempest + Tempest | 96% | 94% | 98% | 98% | 100% | 100% |

It's an even trade for Static Hex: within about 3 points either way. The bots cast it when a card in hand costs more than they have. Making them cast it much more often only moved solo Tempest to 88%, so spamming it doesn't break anything. The bots never charge an ally, so the co-op use (feeding a teammate a Thunder Drake or Inferno Wyrm) needs live play to judge.

## G40: Thermal Shatter (cross-school reaction)
A Glacier spell's direct hit on a burning target ends all its burns, whoever cast them, and deals 125% of the burn damage they had left at once. It ignores boosts, marks and school strengths, because the burns already had them. No new spell: existing spells trigger it (Ember burns, Glacier hits). Only Ember + Glacier parties change (seed 1234, 1000 battles):

| Ember + Glacier | Before | After (125%) | Tried: 100% |
|---|---|---|---|
| Level 1 vs Sentinel | 84%, 6.3 rounds, 35% hp | 87%, 5.0 rounds, 48% hp | 89%, 6.2 rounds, 36% hp |
| Level 1 vs Thornlings | 97%, 9.9 rounds | 100%, 8.5 rounds | 100%, 8.7 rounds |
| Level 10 vs Sentinel | 96%, 6.7 rounds | 97%, 5.7 rounds | 97%, 6.3 rounds |
| Level 10 vs Thornlings | 100%, 6.2 rounds | 100%, 6.0 rounds | 100%, 6.1 rounds |

The win rate stays inside the other pairs' range (83-89% at level 1 vs the Sentinel). The reward is tempo: fights about a round shorter and more health left. At 100% (cash out early, no bonus) wins are the same within noise and most of the tempo goes away, so it ships at 125%. It's the co-op payoff for pairing those schools.

## G41: Kindled Heart (regeneration)
Ember, 2 energy, unlocks at level 6 (others 7). It heals an ally 80 at the end of each round for 3 rounds (240 in all), after that ally's burns, up to max health. One at a time: a new one replaces the current one only if it heals more in all. It pauses while a player is away and does nothing for a fallen ally.

The level-10 Ember deck in the matrix is full without it, so the matrix is unchanged. It first shipped at 60 a round:
- Swapped in for Hearthfire (Ember's only instant heal), solo Ember fell from 77% to 50% at level 6 vs the Sentinel. Healing over three rounds can't save someone who's about to fall.
- I fixed the bots so they don't recast it on an ally who already has it.
- Swapped in for Stoke at 60 a round, it was still a little weak.

At 80 a round, swapped in for Stoke (seed 1234, 1000 battles):

| Party | L6 Sentinel, Stoke | L6 Sentinel, Heart | L10 Sentinel, Stoke | L10 Sentinel, Heart | L10 Thornlings, Stoke | L10 Thornlings, Heart |
|---|---|---|---|---|---|---|
| Ember | 77%, 21% hp | 80%, 32% hp | 80% | 85% | 94% | 89% |
| Ember + Ember | 85% | 77% | 91% | 84% | 100% | 100% |

Solo Ember lasts longer and wins a little more against the Sentinel's big hits, and a little less against Thornling packs, where speed matters more. Ember + Ember drops at every heal amount I tried (60-100), because losing Stoke takes away the damage boost they give each other. That's about Stoke's value, not the heal, so it ships at 80. In a real deck it's a sustain option next to Hearthfire, not a replacement.

## G43: Thunderclap (interrupt)
Tempest, 3 energy, unlocks at level 7 (others 9). It hits for 40-50 and stuns: the enemy's next spell this round fizzles, and it keeps the card and energy. Enemies act after players, so it always lands first. Only one action per round can be cancelled. Freezes and interrupts share one rest: after either costs an enemy an action, it can't lose another to either the next round. That stops two players from taking turns freezing and interrupting so an enemy never acts.

At 2 energy it was too strong. Swapped in for Static Hex, solo Tempest went from 84% to 94% at level 10 vs the Sentinel, because the Sentinel acts once a round and losing a turn hurts it a lot. At 3 energy (seed 1234, 1000 battles):

| Party | L7 Sentinel, Hex | L7 Sentinel, Clap | L10 Sentinel, Hex | L10 Sentinel, Clap | L10 Thornlings, Hex | L10 Thornlings, Clap |
|---|---|---|---|---|---|---|
| Tempest | 82% | 86% | 84% | 92% | 90% | 88% |
| Tempest + Ember | 86% | 89% | 91% | 93% | 100% | 100% |
| Tempest + Glacier | 96% | 95% | 97% | 97% | 100% | 100% |
| Tempest + Tempest | 94% | 97% | 98% | 98% | 100% | 100% |

It's still strong against a single boss that acts once a round, and a little weaker against packs. Revisit it in P9, when the Sentinel gets phases and more than one action. The level-10 Tempest deck in the matrix is full without it, so the matrix is unchanged.

## G44: Phoenix Rite (resurrection)
Ember, 4 energy, unlocks at level 8 (others 10). A fallen teammate who is still connected comes back with 30% health and a clean slate (no shield, burns or other effects). Each ally can be revived only once per battle, and you can't target yourself. If the ally is gone by the time it resolves, the rite costs nothing. The revived player acts again from the next round. The HUD only offers fallen teammates as targets.

The level-10 Ember deck in the matrix is full without it, so the matrix is unchanged. Swapped in for Stoke (seed 1234, 1000 battles):

| Party | L8 Sentinel, Stoke | L8 Sentinel, Rite | L10 Sentinel, Stoke | L10 Sentinel, Rite |
|---|---|---|---|---|
| Ember | 74% | 75% | 80% | 80% |
| Ember + Ember | 88% | 96% | 91% | 96% |
| Ember + Glacier | 96% | 98% | 97% | 98% |
| Ember + Tempest | 95% | 95% | 97% | 98% |

Solo it's a dead card, which is expected. In pairs it mostly lifts Ember + Ember, the weakest pair, into line with the others. Thornling results don't move (99-100% either way). The once-per-ally limit and 4 energy keep it from dragging fights out. The T30 round-flow test now always casts it when it can, and checks that the screen rebuilds a revive's health correctly (3 revives across its runs).

## P3: Chain Surge and Conductive Mark (Tempest)
- **Chain Surge:** 2 energy, unlocks at level 3 (others 6). It deals 130-150 damage, 50% more if the enemy is burning, marked, frozen (now or next round), stunned this round or weakened when it lands. A marked enemy gets both bonuses.
- **Conductive Mark:** 2 energy, unlocks at level 5 (others 8). Every enemy gets the G36 Mark (+40% on the next spell hit).

The first version of Chain Surge was 80-100, doubled. It made solo Tempest worse: 70% vs the Sentinel at level 8, against 85% with Spellbreaker in its slot, because a solo Tempest rarely has an afflicted target. These are level-8 Tempest decks with Chain Surge vs Spellbreaker in its slot (seed 1234, 1000 battles):

| Version | T+E Sentinel | T solo Sentinel | T solo Thornlings |
|---|---|---|---|
| Spellbreaker | 89% | 85% | 90% |
| 80-100, +100% | 90% | 70% | 90% |
| 120-140, +50% | 92% | 78% | 91% |
| 130-150, +50% (shipped) | 91% | 82% | 91% |

Conductive Mark doesn't make the level-8 deck by unlock order. With it in place of Static Hex, compared with Spellbreaker in the same slot, it is even against packs (Thornlings: T+E 100%, solo 91% vs 93%, T+T 100%). It runs behind against the shielded Sentinel solo (82% vs 88%), where a dispel shines. It stays at 40%.

The level-10 Tempest deck in the matrix now carries Chain Surge, so Tempest rows moved a little. Sentinel: Tempest 84% → 85%, Ember + Tempest 97% → 98%. Thornlings: Tempest 90% → 93%. Other rows are within a point or a tenth of a round. The T30 round-flow test runs 16 seeds instead of 12, so that a two-player run still sees a revive with 25 spells in the deck.

## P4: School registry
Schools now live in one registry, `src/shared/Spells/SchoolConfig.luau`, which says how to add one. The progression lists, palette, school picker and default spell look all read from it. No numbers changed, and the seeded matrix is identical. `SchoolConfig.spec` checks that every school has its colors, rune, sound, default look, spells with unlocks and a valid starter deck. It also checks that the balance bot can play the school's deck at levels 1, 5 and 10, and the matrix picks up a new school by itself.

## P5: Verdant (healing and team support)
Seven of its eight spells. Purify (cleanse) waits for P9.

| Spell | Energy | Unlock (own/other) | Effect |
|---|---|---|---|
| Nature's Touch | 2 | 1 / 5 | 160-180 damage; empowered, +40% a charge (P16) |
| Bloom | 2 | 1 / 4 | heal an ally 140 |
| Renewal | 2 | 2 / 6 | 70 healing a round for 3 rounds |
| Life Bond | 2 | 3 / 7 | shield 140; for 3 rounds the caster takes 50% of the spell damage the ally takes |
| Sanctuary | 3 | 4 / 8 | heal everyone on the team 110; empowered |
| Ancient Guardian | 4 | 5 / 9 | 340-400 damage (P16: was 280-340); empowered |
| Rebirth | 4 | 7 / 10 | revive a fallen ally with 40% health (once per ally, shared with Phoenix Rite) |

The starter deck is Nature's Touch ×3, Bloom ×2 and Cinder Bolt ×2.

- **Vitality:** each 60 health a Verdant spell actually restores gives a charge, up to 3. Overhealing and Renewal's ticks give none. An empowered spell spends all of them for +20% damage or healing each (Nature's Touch: +40% each since P16). A full set of charges is +60% (Nature's Touch +120%).
- **Life Bond:** shares only enemy spell hits, not burns, reflected damage or reactions. It does nothing when cast on yourself, apart from the shield, and stops while the caster is down or away.

**Tuning (seed 1234, 1000 battles).** The first draft had only 1-energy cards in the starter deck (Nature's Touch 65-85, Bloom 110). Solo Verdant won 0% at level 1, because a player gets one action a round and a 1-energy card wastes the rest of the energy. Every other school's starter deck has a 2- or 3-energy attack. Nature's Touch, Bloom and Renewal became 2-energy spells. Life Bond's shield went from 80 to 140, so the card isn't dead when playing solo. Bloom settled at 140: at 130 solo dropped to 68% / 62% / 69% (levels 1 / 5 / 10), at 150 level 1 was 90%.

Matrix results. Other schools' rows are unchanged.
- **Solo:** 82% vs the Sentinel at level 1 (Ember 70%) and 79% at level 10 (Ember 80%, Glacier 86%). Its fights are long, about 14 rounds against the Sentinel.
- **Against packs at level 10:** 69% solo, against 88-94% for the other schools. That is its intended weakness (no attack that hits every enemy), but it is the largest gap in the matrix.
- **Pairs:** 79-94%. A Verdant partner adds less than another damage school does: Ember + Verdant 89% vs Ember + Ember 91% at level 10, Tempest + Verdant 87% vs Tempest + Tempest 98%.

Revisit in P9 together with Purify and the bots' healing choices (bots only heal an ally below half health).

**Timer fix found here.** A round could resolve while clients were still showing the one before, for example when everyone acted the moment it started. The next planning timer then started without waiting for that leftover playback, so players got about 20 seconds instead of 30. `Battle` now keeps `shownUntil` and starts each timer, including the rematch window, after everything sent so far. The U23 test's expectations changed to match.

## P7: Cooperative reactions

(P10p: "cooperative" was loose: Thermal Shatter works alone, and enemies can set off Thermal Shatter and Overcharge.
See "P10p: Reaction reference" below.)

Registry: `ReactionConfig` (rules in BattleRules, code in CombatRules). Thermal Shatter (G40) is unchanged. New:
Overcharge (Tempest hit on an ally's burns: one turn off each, 150% of those ticks at once), Stormguard (Tempest
spell from a player holding another player's Glacier shield: +20% damage, shield kept) and Living Bastion (Verdant
heal on another player's Glacier shield: +40% of the heal as shield, up to the cap). A player's own burns and shields
never count; reactions go by the spell's school, so off-school starter cards (Tempest's Crystal Barrier) can set them
up for an ally. Wildfire, Thunderstorm and Second Wind wait for Zephyr (P6, after P9's initiative work).

Matrix (seed 1234, 1000 per row) vs P5: every solo row is unchanged. Pairs, level 1 vs Sentinel: Tempest+Verdant
79 → 89%, Glacier+Verdant 84 → 92%, Ember+Verdant 84 → 91%, Ember+Tempest 85 → 90%, others within 1 point. Level 1
vs Thornlings: Ember+Tempest 91 → 96%, Glacier+Verdant 95 → 99%, Tempest+Verdant 96 → 99%. Level 10: within 2 points
(all 89-100%). The reactions mostly lift the Verdant pairs that P5 found weak; no pair reaches 100% at level 1, so
nothing was retuned. The bot doesn't aim for reactions, so planned play will gain more: revisit in the P9 pass.

## P9a: Enemy targeting

EnemyAI now finishes a player one attack would likely bring down (health + shield at or under the spell's average
damage), counts damage it already planned this round (no second attack on someone the first finishes), and avoids a
reflecting player while anyone else can be hit. Taunts still come first. No numbers changed.

Matrix (seed 1234, 1000 per row) vs P7: solo rows within 2 points (one target, so only the roll stream moves).
Pairs at level 1 vs the Sentinel lose 1-5 points (Ember+Verdant 91 → 86%, Tempest+Verdant 89 → 85%); elsewhere within
3 points. Smarter focus fire punishes a low partner more, as intended; nothing was retuned.

## P9b: Enemy debuffs and cleanse (G34)

Enemies now put effects on players, and every school but Tempest gets a cleanse (the `Cleanse` effect: burns, weakness
and a freeze still to come; good effects stay):
- Hollow Sentinel: Hollow Curse (1 energy, 70-90 damage, Weaken 20) replaces one of its three Cinder Bolts.
- Thornlings: Smoldering Thorns (2 energy, 50-60 damage, Burn 25 x 2), two added to their deck.
- Purify (Verdant, own 6 / other 9): 1 energy, cleanse one ally and heal 60.
- Purifying Flame (Ember, own 7 / other 9): 2 energy, cleanse every ally and boost each by 20%.
- Winter's Grace (Glacier, own 7 / other 9): 2 energy, cleanse one ally and shield 100.

Tuning lessons (seed 1234, Ember level 1 and Verdant level 10 vs Thornlings, 300 battles): a 1-energy thorn card made
Thornlings much easier (65 → 92-99%), because they spent energy on it instead of saving for Static Strike, and one the AI
valued below Cinder Bolt sat in their 3-card hand unplayed. As a 2-energy card, 60-80 + 30 x 2 was far too strong (24%),
50-60 + 20 x 2 too weak (85%). 50-60 + 25 x 2 landed at 72% / 60%. Adding curses on top of the Sentinel's deck made it
easier (cheap cards pushed out Frost Lances); replacing two Cinder Bolts was too hard (Glacier solo 54%), and Weaken 30
still cost Glacier solo 15 points, so one Cinder Bolt became a curse at Weaken 20.

Matrix vs P9a (1000 per row): Sentinel rows within 4 points except Ember+Verdant (86 → 92%) and Tempest+Verdant
(85 → 90%) at level 1. Thornlings at level 1: Glacier 65 → 60%, Tempest 65 → 61%, Verdant 83 → 87%. Level 10 vs
Thornlings: Verdant solo 70 → 62%, the weakest row in the matrix (Verdant has the least burst against a pack). That
needs a look with the Sentinel phases (more Verdant damage, or packs that cleanse can answer better).

## P9c: Telegraphs, charged attacks, action order

Enemies choose their actions when planning starts (not when it ends) and the snapshot telegraphs them, so players
can shield, heal, cleanse, taunt or interrupt in answer. Players still act first; nothing about resolution changed.
Charged attacks (`Spell.charge`) are paid and telegraphed in one round and land the next as the enemy's first action;
an interrupt in the landing round or a freeze before it breaks them. The first, Hollow Slam (3 energy, 300-340, charge
1), is in no deck yet: the Sentinel's phases (P9d) bring it in.

Action order now goes through `Initiative.order` (Battle.Rules.orderActions). With `BattleRules.Initiative.Enabled`
false (live) it is the old order exactly. The planned scoring (spell priority: defensive spells and interrupts +1,
offensive spells costing 4+ and charged attacks -1; plus a character modifier and Zephyr's status modifiers later) is
tested but not used in play; it gets its own prototype and balance pass before it goes live.

Matrix (seed 1234, 1000 per row) vs P9b: identical in every row. The AI's dice rolls happen in the same sequence
(bots roll nothing while planning), and its targets never depended on what players chose that round.

## P9d: Hollow Sentinel boss

A separate encounter (`hollow_sentinel_boss`, the Hollow Altar east of the Sentinel Stone); the plain Sentinel stays the
first fight. 900 health (+300 per extra player), the Sentinel's deck with two Hollow Curses. Phases (BattleRules.BossPhase,
checked at the start of each round):
1. Below 67%, "The Thicket Wakes": one Bramble Sprout per player (180 health, Cinder Bolts at -50% power; they fall
   with the boss).
2. Below 34%, "Hollow Fury": +1 energy a round and a Hollow Slam (charged, 300-340) straight into its hand, plus one
   more in its deck (times its actions).
Rewards: 120 XP, 40 Glimmer, 2 Hollow Shards.

Tuning (Ember level 10 solo, 300 battles): 1500 health was unwinnable even without phases (3%); at 1000 health a full
Thornling summon still made it 1%, without summons 52%. Hence the weaker Bramble Sprout. 900 / 180 / -50% landed here
(tests/balance/boss, 400 battles, seed 1234):

| Level | Ember | Glacier | Tempest | Verdant | Ember+Glacier | Tempest+Verdant | Glacier+Verdant |
|---|---|---|---|---|---|---|---|
| 1 | 14% | 3% | 25% | 2% | 55% | 47% | 50% |
| 5 | 26% | 31% | 50% | 10% | 83% | 56% | 70% |
| 10 | 40% | 42% | 59% | 13% | 84% | 70% | 77% |

A level-10 challenge solo, comfortable in pairs. The bots ignore telegraphs (they don't shield or interrupt a coming
slam), so players who answer them should do better. Verdant solo (13%) is the weak spot again: low burst against a
900-health boss. The main matrix is unchanged.

## P9e: Stormbound Colossus

A second boss (`stormbound_colossus`, the Storm Spire south-east in the wood) with its own rhythm instead of phases:
- Stances (`EnemyKind.Stances`): Offense on odd rounds, Guard on even rounds. Guarding, it takes 40% less spell damage
  and only shields (or lets its storm loose).
- Storm (`EnemyKind.Storm`): +1 a round, +1 more while guarding, up to 6. When full (and not already charging) it empties
  into Stormbreak (cost 0, every player, 170-210, charged a round, telegraphed).
- After Stormbreak lands, or a freeze or interrupt breaks it, it is Vulnerable for a round: +50% damage taken, no
  actions.
1250 health (+350 per extra player), Power +10 (it attacks only every other round), the Sentinel's deck without curses
and with a third barrier. Takes 10% less from Ember, 10% more from Glacier and Tempest. Rewards: 140 XP, 45 Glimmer,
2 Hollow Shards.

Tuning (tests/balance/boss stormbound_colossus, 400 battles, seed 1234): 1000 health and Power 0 was a walkover (Ember
99%); Power 40+ was a wall (Power hits Stormbreak too). The first draft resisted Tempest by 25%, which left Tempest solo
at 0-9% whatever the rest, so the resist moved to Ember, the strongest solo school here. Landed:

| Level | Ember | Glacier | Tempest | Verdant | Ember+Glacier | Tempest+Verdant | Glacier+Verdant |
|---|---|---|---|---|---|---|---|
| 1 | 63% | 73% | 70% | 97% | 73% | 82% | 88% |
| 5 | 70% | 44% | 48% | 40% | 76% | 64% | 71% |
| 10 | 70% | 38% | 57% | 39% | 78% | 75% | 77% |

Level 10 solo 38-70%, pairs 75-78%. Level 1 is easier than level 10 here: the boss doesn't scale with level and the
long Guard rounds favour low-level decks that heal (Verdant L1 97%). Like the Sentinel boss, it is meant for level 5+.
The bots don't save burst for Vulnerable rounds or hold attacks while it guards, so players who read its rhythm do
better. The main matrix is unchanged.

## G42: Initiative prototype (still off)

Initiative stays off in play (`BattleRules.Initiative.Enabled` false, no encounter opted in). New in the prototype:
- A battle can opt in on its own: `Battle.Config.initiative` (an encounter's `Initiative = true`; the sim's
  `BalanceSim.initiative`). Tests and tools switch it per battle, never globally.
- Character modifier: an enemy kind's `Initiative` (none set yet).
- Status modifiers: `Haste` / `Delay` effects (amount, rounds; from the next round, newest of each replaces the last),
  shown as Hasted / Delayed. Cleanse lifts a Delay. No spell uses them yet: they are Zephyr's (P6).
- Telegraphs carry the action's `speed` when the battle is ordered by initiative; the HUD adds "(fast)" or "(slow)".
- Tools: `lune run tests/balance/initiative` (each party with player-first order, then initiative order, same seed),
  `lune run tests/balance/priorities` (every quick and slow spell), and `matrix` / `boss` take `initiative` as their
  last argument.

Quick (+1): every shield, heal, cleanse, taunt, reflect and interrupt, both sides' (including the enemies' Crystal
Barrier). Slow (-1): Thunder Drake, Inferno Wyrm, Phoenix Rite, Ancient Guardian, Rebirth (cost 4) and the charged
Hollow Slam and Stormbreak. Ties keep players first.

What switching it on would do (tests/balance/initiative, 400 battles, seed 1234; player-first -> initiative):

| Fight | Ember | Glacier | Tempest | Verdant | Ember+Tempest | Glacier+Glacier | Tempest+Tempest | Tempest+Verdant |
|---|---|---|---|---|---|---|---|---|
| L1 Sentinel | 73->71 | 63->64 | 63->65 | 84->86 | 94->83 | 87->77 | 86->81 | 90->83 |
| L10 Sentinel | 81->74 | 88->87 | 89->76 | 78->71 | 98->85 | 98->95 | 98->84 | 90->82 |
| L10 Thornlings | 94->88 | 87->87 | 92->88 | 61->56 | 100->99 | 100->100 | 100->99 | 98->98 |
| L10 Sentinel boss | 40->32 | 42->41 | 59->56 | 13->13 | 83->61 | 82->80 | 86->61 | 70->51 |
| L10 Colossus | 70->66 | 38->37 | 57->53 | 39->29 | 77->71 | 76->68 | 71->56 | 75->66 |

Average -6.3 points, all of it a nerf to players: they lose the guaranteed first move. Burst parties lose most
(Tempest pairs up to -25 on the boss) because their 4-cost summons now land after the enemy acts, and the enemy's
barrier now goes up before their hits. Glacier, which is mostly quick, barely moves. Two variants measured:
- Cost never slows (only charged attacks are slow): -2.7 average.
- Enemies' spells never quick (their barrier keeps waiting): -3.4 average.
Both trade away part of the design ("defensive spells faster than powerful summons", for both sides). The intended
answer is the other way round: keep the rules, and when initiative goes live, retune enemies to win back the ~6
points and let Zephyr's Haste/Delay restore burst for parties that plan for it. The main matrix (off) is unchanged.

Decision (user, 2026-12-08): keep these rules; retune enemies when initiative goes live. First measurement for that
retune (every enemy's health scaled, initiative on vs player-first at full health): 94% health -> -0.3 average,
90% -> +4.3, 86% -> +7.3. A flat cut evens the average but not the spread: at 94% solos gain (Glacier L1 +21,
Colossus Glacier +7) while burst pairs still lose (Tempest pairs -15 to -19 on the Sentinel boss, -11 on the
Colossus). The go-live retune therefore needs per-enemy work (likely bosses' barrier counts and health per extra
player) rather than one number, and Zephyr's Haste is the intended help for burst pairs.

## G42b: Universal initiative behind a development flag

Direction (user, 2026-12-08): spell-based initiative is the long-term architecture for every battle, not only
Zephyr's. Legacy player-first order stays live until boss playtests, regression and these comparison sims are done
and global enabling is approved.
- Flag: `BattleRules.Initiative.Enabled` false (live). In Studio only, set the attribute `InitiativeDev` = true on
  ServerScriptService and every new battle is ordered by initiative (BattleHub config `initiative`). The published
  game ignores it. The per-encounter opt-in from G42 is gone (one switch, not two).
- Score: casting priority (an enemy kind's own `Priorities` for that spell, else SpellSpeed.of: `priority`, else
  quick +1 / slow -1 / 0) + combatant modifier (`initiative`, an enemy kind's `Initiative`) + Haste - Delay
  + `PlayerBonus` (1) for players. Higher first; ties keep players first, then turn order: deterministic, no rolls,
  no action duplicated, lost or pushed out of its round.
- With PlayerBonus 1, players' ordinary spells still beat enemies' ordinary ones and even tie the enemy's barrier
  (players win ties); what changes: an enemy's quick spell goes before a player's slow summon, charged enemy attacks
  go after everything, and Haste/Delay can now reorder.
- First enemy-specific priority: Thornlings' Static Strike is quick (+1).
- Shown to players: cards say "Fast." / "Slow." in initiative battles; an enemy plan ahead of players' ordinary
  spells reads "(fast)", one behind everything "(slow)"; after you choose, the hint shows the projected order so far
  ("Order: Hollow Sentinel » You"); each round's log starts with "Turn order: ...".

Comparison, same seeds (legacy -> initiative):
- Full matrix (60 rows, 1000 battles each): average +0.05 points, worst -3 (Ember solo vs Thornlings, level 10),
  best +3. The legacy matrix itself is unchanged.
- tests/balance/initiative (400 battles; adds the bosses): average -1.0. Largest drops: Verdant solo vs the Colossus
  39->33, Tempest solo vs the Sentinel boss 59->54 and vs the L10 Sentinel 89->85, Tempest+Verdant vs the L10
  Sentinel 90->85. Pairs with Ember or Glacier gain a little on the Sentinel boss (+2 to +4).
Without the player bonus (G42) the average was -6.3; the bonus keeps the old advantage while leaving room for
Zephyr to move actions (Haste/Delay of 2 overtake the bonus; 1 only ties it).

## P10o: Initiative across party sizes (still off)

Validation for going live (2026-12-13). `lune run tests/balance/initiative` now covers all five solos, six pairs,
three trios and three parties of four against six fights (L1/L10 Sentinel and Thornlings, Sentinel boss, Colossus),
same seed (1234, 400 battles a row), player-first -> initiative. Rules unchanged.

| Party size | Average change | Rounds | Worst row |
|---|---|---|---|
| 1 | -0.6 | +0.02 | Tempest vs Sentinel boss 59 -> 54 |
| 2 | -0.0 | +0.03 | Tempest+Tempest vs Colossus 90 -> 83 |
| 3 | +0.8 | +0.02 | Glacier+Verdant+Zephyr vs L10 Sentinel 96 -> 93 |
| 4 | +0.6 | +0.10 | Ember+Tempest+Verdant+Zephyr vs Sentinel boss 89 -> 85 |

Overall +0.1 points over 102 rows; battle length unchanged (within 0.4 rounds everywhere). At 400 battles a row,
moves under ~5 points are within noise. Outside it: burst pairs vs the Colossus (Tempest+Tempest -7, Ember+Tempest
and Tempest+Verdant -5: their slow summons now land after its Guard), Tempest solo vs the Colossus +9, and Zephyr pairs
and trios vs L1 Thornlings +4 to +7 (Haste and Delay start to matter).

Checked by tests (CombatRules.spec): four players against three enemies resolve every action exactly once, quick
before ordinary before slow, ties in seat order (players first), and the order projected during planning is the one
that resolves; an interrupt (quick + player bonus, 2) still breaks a charged release even when the enemy is Hasted 2
(release -1 + 2 = 1), with the telegraph showing that speed; Momentum adds its speed at PriorityAt.

Seen while running it, not caused by initiative (same with it off): Verdant solo vs the Colossus runs into the
20-round limit in 31% of fights (Zephyr 15%, Glacier 10%), and at level 1 four players do worse against the Sentinel
than smaller parties (four Tempests 55%, Ember+Glacier+Tempest+Verdant 72%, against 63-96% solo): enemy growth for a
party of four may be steep at level 1. Reported only; nothing retuned.

## P6: Zephyr (Air)

Role: initiative, disruption and tactical control; fragile and timing-dependent. Colors turquoise / white-silver.
Resource: Momentum (`BattleRules.Momentum`, max 3): each Zephyr spell with `momentum` gives 1 when it lands; while held,
each charge takes 5% off enemy spell damage to the Zephyr (Guard), and 2+ adds 1 initiative (initiative battles only);
Sky Sovereign spends them all for 20% more damage each. So Momentum is a choice: hold it to stay safe and quick, or
cash it in for a big hit.

| Spell | Cost | Effect | Unlock (own / other) |
|---|---|---|---|
| Wind Blade | 2 | 140-160 | starter (1 / 5) |
| Wind Veil | 1 | ally: the next single-target enemy spell at them this round misses | starter (1 / 4) |
| Tailwind | 1 | ally: next spell +20%, Haste 2 for 2 rounds | 2 / 6 |
| Headwind | 1 | enemy: next spell -20%, Delay 2 for 2 rounds | 3 / 6 |
| Gale Force | 2 | 50-70 + interrupt (breaks a charge) | 4 / 8 |
| Cyclone | 3 | 160-200 to every enemy | 5 / 8 |
| Deflection | 2 | ally: the next single-target enemy spell at them this round lands on another enemy instead (alone: the attacker) | 6 / 9 |
| Sky Sovereign | 4 | 280-320, +20% per Momentum spent | 7 / 10 |

Starter deck: Wind Blade 3, Wind Veil 2, Cinder Bolt 2. Rules decided while tuning:
- Wards (Evade, Deflect) only take single-target, uncharged enemy spells: charged attacks need a shield, interrupt or
  freeze; spells at everyone go through. After a ward takes a hit, that player rests a round (`WardRestRounds` 1): a
  new ward then is shrugged off. Without the rest a telegraph-reading player could cancel a lone enemy's every turn
  (solo Zephyr vs the Sentinel was 98-100%).
- Tailwind and Headwind carry a boost and a weaken, so they do something in the legacy order too; their Haste/Delay
  (2) beats the player bonus (1) once initiative is on. Wards are quick (+1), Sky Sovereign slow (-1).
- Wind Blade went from 1 energy / 80-100 to 2 / 140-160: players cast one spell a round, so a 1-cost basic is half a
  turn (level-1 solo was 0%).
- Momentum Guard: 0 left level-1 solo at 60% vs the Sentinel and 10% vs Thornlings; 8 made it the strongest solo
  school; 5 sits it mid-pack.
- The bot reads telegraphs for wards (the biggest single-target hit coming at a player who has no ward), wards only a
  hurt player against a big hit (like shields), and never doubles a teammate's ward.

Results (seed 1234; matrix 1000 battles, boss 400):

| Fight | Zephyr solo | Other solos | Zephyr pairs | Other pairs |
|---|---|---|---|---|
| L1 Sentinel | 85% | 63-84% | 81-88% | 83-94% |
| L1 Thornlings | 79% | 60-87% | 69-91% | 83-100% |
| L10 Sentinel | 83% | 78-89% | 86-97% | 90-98% |
| L10 Thornlings | 89% | 61-94% | 94-100% | 96-100% |
| L10 Sentinel boss | 24% | 13-59% | 71-79% (Glacier+, Tempest+) | 70-86% |
| L10 Colossus | 39% | 38-70% | 61-69% (Glacier+, Tempest+) | 71-77% |

The existing 60 matrix rows are unchanged. With initiative on, the 80-row matrix moves +0.40 on average (-3 to +9);
Zephyr rows +1.2 (Haste and Delay start to matter; the bot doesn't plan around them yet). Zephyr pairs against packs
at level 1 and the Colossus sit a little low: Zephyr brings single-target damage until Cyclone (level 5).
Not done in P6: the three Zephyr reactions (done in P7b below), Zephyr's own art and cast
sound (AssetRegistry SfxCastZephyr is Needed), and a Zephyr hall (WorldBlueprint.HallsPending: world work is frozen;
Zephyr is chosen on the school screen like every school).

## P7b: Zephyr reactions

Registry entries in `ReactionConfig`, rules in BattleRules, code in CombatRules; same limits as P7 (two players,
one hit or heal, the reaction's own damage sets off nothing, a player's own setup never counts).
- **Wildfire** (Zephyr on Ember): a Zephyr player's hit on a foe burning from another caster raises each of those
  burns 50% per turn for the rest of it. Each burn is fanned once (`Burn.fanned`).
- **Thunderstorm** (Tempest on Zephyr): a single-target Tempest hit on a foe holding another player's Delay
  (Headwind; `Tempo.casterId`) arcs 40% of that hit to every other living foe. Spells at everyone don't arc. Works
  with initiative off: the Delay only has to be on the target.
- **Second Wind** (Verdant on Zephyr): a Verdant player's heal or Renewal on another player holding Momentum heals
  30% more (Renewal: per turn). Momentum isn't spent.

Matrix (seed 1234, 1000 per row) vs P6: rows without Zephyr are unchanged. Ember + Zephyr: L1 Sentinel 86 → 92%,
L1 Thornlings 87 → 89%, L10 95 → 97% / 99 → 100%. Verdant + Zephyr +0-3 points. Tempest + Zephyr, Glacier + Zephyr
and Zephyr + Zephyr move -3 to +1. Rechecked over four other seeds (4000 battles a row): Tempest + Zephyr 81.5 →
80.8% (L1 Sentinel), 70.0 → 69.2% (L1 Thornlings), 98.9 → 99.0% (L10 Thornlings), within noise; Ember + Zephyr
+3-4 points at L1, Verdant + Zephyr +1. Boss rows are unchanged (the boss tool's pairs have no Zephyr).
Thunderstorm rarely fires in the sims: Headwind is a level-3 card and the bot doesn't aim for reactions, so planned
play will gain more. No pair passes the other schools' pair ranges, so nothing was retuned.

## P10b: Combat alpha balance check

The full matrix and both bosses re-run on the finished combat (five schools, every pair, every encounter). Two things
stood out (400 battles a row, seed 1234):
- **Verdant solo ran short on damage, and got weaker as it levelled**: only 7 of its 15 level-10 cards hit (its new
  spells are heals and shields). Level 10: 78% against the Hollow Sentinel (level 1: 84%), 61% against Thornlings
  (88%), 13% against the Sentinel boss. Not the sim's deck: Rebirth and Purify aren't in it at level 10.
- **Stormbound Colossus fights ran into the 20-round limit**: 16-19 rounds, and at level 10 the limit ended 61% of
  Verdant's fights, 30% of Zephyr's and 18% of Glacier's. Its Guard rounds (40% less damage) stretched them out.

Tried: Nature's Touch 160-180 and 170-190 (level-10 results within a point or two of each other; pairs with Verdant
+0-6 points); for the Colossus, Guard 25% alone, 1050 health alone, and Guard 30% with 1150 health. The user chose:
- **Nature's Touch 160-180 damage** (was 140-160).
- **Colossus Guard 30%** (was 40%) **and 1150 health** (was 1250; +350 per extra player as before).

Verdant solo at level 10 is now 89% against the Sentinel, 77% against Thornlings, 21% against the Sentinel boss.
Level-1 Verdant against the plain Sentinel went 84% to 96%, the highest level-1 solo. Watch it in the playtest.

After P10b, the matrix (1000 battles a row) and the bosses (400 battles):

Seed 1234, 1000 battles per row. Win %, average rounds, damage to enemies per energy spent, party
health left in won battles.

### Level 1 (starter decks) vs Hollow Sentinel

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 72% | 9.0 | 62 | 16% |
| Glacier | 65% | 9.5 | 68 | 18% |
| Tempest | 68% | 7.5 | 73 | 20% |
| Verdant | 96% | 10.8 | 52 | 39% |
| Zephyr | 85% | 9.5 | 61 | 15% |
| Ember + Ember | 83% | 6.8 | 61 | 37% |
| Ember + Glacier | 88% | 5.4 | 70 | 47% |
| Ember + Tempest | 90% | 5.3 | 70 | 41% |
| Ember + Verdant | 92% | 6.6 | 54 | 54% |
| Ember + Zephyr | 91% | 5.9 | 65 | 42% |
| Glacier + Glacier | 88% | 6.0 | 69 | 41% |
| Glacier + Tempest | 86% | 5.9 | 70 | 39% |
| Glacier + Verdant | 93% | 6.6 | 58 | 55% |
| Glacier + Zephyr | 84% | 6.8 | 64 | 39% |
| Tempest + Tempest | 84% | 5.5 | 73 | 41% |
| Tempest + Verdant | 91% | 6.0 | 62 | 50% |
| Tempest + Zephyr | 80% | 6.5 | 65 | 40% |
| Verdant + Verdant | 93% | 6.8 | 50 | 58% |
| Verdant + Zephyr | 89% | 7.2 | 54 | 56% |
| Zephyr + Zephyr | 87% | 6.2 | 64 | 38% |

### Level 1 (starter decks) vs Thornlings

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 70% | 7.6 | 52 | 18% |
| Glacier | 60% | 8.8 | 50 | 19% |
| Tempest | 61% | 6.8 | 60 | 23% |
| Verdant | 88% | 9.0 | 43 | 39% |
| Zephyr | 79% | 8.1 | 56 | 17% |
| Ember + Ember | 98% | 9.3 | 60 | 34% |
| Ember + Glacier | 100% | 8.6 | 64 | 47% |
| Ember + Tempest | 96% | 8.8 | 65 | 42% |
| Ember + Verdant | 99% | 8.9 | 57 | 62% |
| Ember + Zephyr | 89% | 10.0 | 62 | 32% |
| Glacier + Glacier | 100% | 8.8 | 66 | 46% |
| Glacier + Tempest | 88% | 10.3 | 61 | 35% |
| Glacier + Verdant | 100% | 8.6 | 61 | 65% |
| Glacier + Zephyr | 67% | 12.2 | 54 | 27% |
| Tempest + Tempest | 83% | 9.8 | 63 | 33% |
| Tempest + Verdant | 99% | 9.6 | 57 | 58% |
| Tempest + Zephyr | 70% | 11.1 | 58 | 28% |
| Verdant + Verdant | 100% | 8.8 | 57 | 70% |
| Verdant + Zephyr | 92% | 11.5 | 49 | 55% |
| Zephyr + Zephyr | 70% | 12.2 | 58 | 16% |

### Level 10 (full school decks) vs Hollow Sentinel

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 81% | 10.3 | 54 | 24% |
| Glacier | 88% | 11.5 | 47 | 21% |
| Tempest | 86% | 6.6 | 76 | 25% |
| Verdant | 89% | 13.4 | 40 | 45% |
| Zephyr | 83% | 12.0 | 50 | 19% |
| Ember + Ember | 92% | 7.1 | 52 | 43% |
| Ember + Glacier | 97% | 5.8 | 57 | 57% |
| Ember + Tempest | 98% | 4.9 | 69 | 50% |
| Ember + Verdant | 91% | 7.6 | 45 | 53% |
| Ember + Zephyr | 97% | 6.2 | 56 | 51% |
| Glacier + Glacier | 97% | 6.4 | 51 | 55% |
| Glacier + Tempest | 100% | 5.0 | 65 | 54% |
| Glacier + Verdant | 95% | 7.0 | 46 | 60% |
| Glacier + Zephyr | 96% | 6.9 | 50 | 52% |
| Tempest + Tempest | 98% | 4.6 | 76 | 47% |
| Tempest + Verdant | 90% | 6.0 | 58 | 46% |
| Tempest + Zephyr | 96% | 5.5 | 63 | 49% |
| Verdant + Verdant | 88% | 8.1 | 40 | 62% |
| Verdant + Zephyr | 86% | 8.1 | 44 | 58% |
| Zephyr + Zephyr | 93% | 7.0 | 51 | 45% |

### Level 10 (full school decks) vs Thornlings

| Party | Win | Rounds | Damage/energy | Health left |
|---|---|---|---|---|
| Ember | 95% | 6.5 | 63 | 32% |
| Glacier | 88% | 8.0 | 49 | 28% |
| Tempest | 93% | 5.1 | 81 | 32% |
| Verdant | 77% | 10.3 | 34 | 48% |
| Zephyr | 89% | 7.1 | 59 | 24% |
| Ember + Ember | 100% | 5.6 | 96 | 57% |
| Ember + Glacier | 100% | 6.0 | 86 | 63% |
| Ember + Tempest | 100% | 4.6 | 116 | 62% |
| Ember + Verdant | 99% | 7.8 | 65 | 61% |
| Ember + Zephyr | 100% | 6.0 | 89 | 56% |
| Glacier + Glacier | 100% | 7.2 | 70 | 57% |
| Glacier + Tempest | 100% | 5.4 | 95 | 58% |
| Glacier + Verdant | 99% | 9.0 | 56 | 63% |
| Glacier + Zephyr | 99% | 7.3 | 73 | 54% |
| Tempest + Tempest | 100% | 4.6 | 123 | 58% |
| Tempest + Verdant | 99% | 7.0 | 76 | 56% |
| Tempest + Zephyr | 99% | 5.7 | 99 | 53% |
| Verdant + Verdant | 96% | 11.9 | 42 | 69% |
| Verdant + Zephyr | 94% | 10.0 | 54 | 61% |
| Zephyr + Zephyr | 98% | 7.1 | 80 | 48% |

### Hollow Sentinel boss

| Level | Ember | Glacier | Tempest | Verdant | Zephyr | Ember+Glacier | Tempest+Verdant | Glacier+Verdant |
|---|---|---|---|---|---|---|---|---|
| 1 | 14% | 3% | 25% | 14% | 20% | 55% | 59% | 74% |
| 5 | 26% | 31% | 50% | 16% | 18% | 83% | 62% | 74% |
| 10 | 40% | 42% | 59% | 21% | 24% | 84% | 67% | 81% |

### Stormbound Colossus

| Level | Ember | Glacier | Tempest | Verdant | Zephyr | Ember+Glacier | Tempest+Verdant | Glacier+Verdant |
|---|---|---|---|---|---|---|---|---|
| 1 | 79% | 89% | 86% | 100% | 69% | 88% | 94% | 94% |
| 5 | 79% | 66% | 72% | 71% | 57% | 82% | 75% | 83% |
| 10 | 82% | 65% | 73% | 69% | 65% | 85% | 81% | 80% |

Still as before: neither boss scales with level, so level-1 parties beat the Colossus more often than level-10 ones
(their decks hold fewer support cards, which the bots play whatever the stance); both bosses are meant for level 5+.
The bots don't answer telegraphs or save burst for Vulnerable rounds, so real players should do better.

## P11: Four-player battles

Battles take up to four players and four enemies (`BattleRules.MaxPlayers`, `MaxEnemies`; was 2 and 3). Raising the
limits alone made big parties trivial: four players beat the Hollow Sentinel 100% of the time in about 4 rounds,
because a party of N deals about N players' damage while a scaling enemy only gained +250-350 health per extra player.

Enemies that scale with the party now grow by `HealthPerPlayerPastTwo` for the third and fourth player (the second
player still adds `HealthPerExtraPlayer`, so solo and duo fights are unchanged): about half their two-player health.

| Enemy | Base | 2nd player | 3rd and 4th | Health at 1 / 2 / 3 / 4 players |
|---|---|---|---|---|
| Hollow Sentinel | 850 | +250 | +650 | 850 / 1100 / 1750 / 2400 |
| Hollow Sentinel boss | 900 | +300 | +650 | 900 / 1200 / 1850 / 2500 |
| Stormbound Colossus | 1150 | +350 | +700 | 1150 / 1500 / 2200 / 2900 |

Thornlings are unchanged: the pack already grows by one Thornling per extra player, up to four.

`lune run tests/balance/sizes [battles]` prints win rate and average rounds by party size. Each cell averages the five
school rotations (Ember+Glacier+..., Glacier+Tempest+..., ...), 200 battles each, seed 1234; the last row is the
guard-rail test's prototype deck (1000 battles, seed 42):

| Encounter | Level | 1 | 2 | 3 | 4 |
|---|---|---|---|---|---|
| hollow_sentinel | 1 | 77% 9.2r | 90% 6.2r | 86% 7.3r | 75% 7.9r |
| hollow_sentinel | 5 | 80% 10.5r | 92% 6.3r | 90% 6.8r | 91% 6.8r |
| hollow_sentinel | 10 | 85% 10.8r | 95% 6.2r | 94% 6.6r | 96% 6.7r |
| thornling_thicket | 1 | 74% 8.1r | 95% 10.1r | 95% 12.4r | 100% 10.1r |
| thornling_thicket | 5 | 83% 7.1r | 98% 6.9r | 100% 6.9r | 100% 5.9r |
| thornling_thicket | 10 | 88% 7.5r | 98% 6.9r | 100% 6.7r | 100% 5.9r |
| hollow_sentinel_boss | 1 | 15% 7.3r | 45% 6.7r | 37% 7.6r | 40% 8.1r |
| hollow_sentinel_boss | 5 | 29% 9.0r | 71% 6.8r | 76% 7.1r | 86% 7.3r |
| hollow_sentinel_boss | 10 | 37% 9.4r | 76% 6.9r | 84% 7.2r | 92% 7.1r |
| stormbound_colossus | 1 | 84% 11.8r | 89% 8.6r | 85% 8.6r | 73% 8.7r |
| stormbound_colossus | 5 | 68% 14.9r | 81% 9.7r | 87% 9.2r | 84% 8.8r |
| stormbound_colossus | 10 | 71% 15.3r | 87% 9.7r | 89% 9.2r | 92% 8.6r |

Notes:
- Three- and four-player fights now last about as long as duos (6-9 rounds) with similar win rates at levels 5 and 10.
- At level 1, big parties find the Sentinel and the Colossus a little harder than duos (75-86% against 90%): starter
  decks hold few heals, and the enemy gets one action per player. New players usually start alone or in pairs.
- Bosses: four level-10 players win 92% (duos 76-87%). Both bosses are meant for level 5+.
- **Thornlings are easy at 3-4 players (95-100%), as they already were for duos (95-98%).** More Thornling health
  only made the fights longer (14.7 rounds at level 1, 3 players) without making them harder, because Thornlings get
  one action each whatever the party size. Left for the playtest; a fix would give the pack more damage, not health.
- Tried: 550 / 600 / 650 for the Sentinel (550 and 600 left three players above the 93% guard rail with the prototype
  deck), 600 / 650 for the boss and 700 / 750 for the Colossus.

## P14: Static Snap (enemy interrupt; prototype, numbers not yet approved for the live game)

Rules: docs/proposals/P13-player-fizzle.md. Settings: `BattleRules.Interrupt` (SpendsAction, PlayerShieldBlocks,
Priority 2), the Colossus' `Priorities` and `Cooldowns` (Static Snap 3), `SpellConfig` `enemy_static_snap` (1 energy,
30-40 damage). Because the Colossus guards every other round, a cooldown of 3 or 4 both give one snap every 4 rounds at
most (5 or 6: every 6).

Stormbound Colossus, 400 battles per cell, seed 1234 (`lune run tests/balance/boss stormbound_colossus`). Win %
before P14 -> with Static Snap. The bots read a snap aimed at them: they cast a quick spell or hold their energy
instead of throwing a spell into it, and a Verdant decks one Steady Roots (in place of a Cinder Bolt) and casts it on
the ally a snap is aimed at. Legacy order:

| Level | Ember | Glacier | Tempest | Verdant | Zephyr | Ember+Glacier | Tempest+Verdant | Glacier+Verdant |
|---|---|---|---|---|---|---|---|---|
| 1 | 79 -> 86 | 89 -> 87 | 86 -> 74 | 100 -> 100 | 69 -> 84 | 88 -> 90 | 94 -> 96 | 94 -> 97 |
| 5 | 79 -> 84 | 66 -> 64 | 72 -> 72 | 71 -> 47 | 57 -> 65 | 82 -> 87 | 75 -> 84 | 83 -> 87 |
| 10 | 82 -> 85 | 65 -> 64 | 73 -> 78 | 69 -> 37 | 65 -> 65 | 85 -> 94 | 81 -> 92 | 80 -> 92 |

With initiative order on, the same picture (level 10: Verdant 66 -> 33, Tempest 81 -> 88, pairs 89-92).

**Open: solo Verdant.** Its solo Colossus fights already averaged about 18 rounds of the 20-round limit; a snap costs it
one action (a fizzle, a pass or a Steady Roots), which pushes it into the limit. What was tried, level 10 solo Verdant:
no counterplay 46%; fizzles keeping their energy 62%; cooldown 4 or 5 no change (solo, the Colossus holds one snap and
it has to come round its deck again, so the cooldown rarely matters); Steady Roots in the deck 36% (it takes a damage
card's place); bots holding energy when snapped 37%. So it is a damage-against-the-round-limit problem, not a fizzle
one (P10b already noted Verdant solo short on damage).

How Steady Roots is decked in the sims: `BalanceSim.schoolDeck` adds counter spells (Focus) only after every other
unlock (a first try that put it at its level-3 slot pushed Ancient Guardian out of every Verdant deck: 0% against the
Colossus); `boss.luau` swaps one Cinder Bolt for it against the Colossus.

Hollow Sentinel and Thornling matrix (300 battles per row; neither has Static Snap): only Zephyr rows moved, by 4
points or less (Gale Force now spends the interrupted enemy's card and energy). Tempest rows did not change.

## P10p: Reaction reference (no rule or number changed)

Registry: `ReactionConfig` (names, kinds, words). Rules: `ReactionRules` (when each goes off and its numbers), shared
by the server (`CombatRules`) and the HUD (`ReactionHints`), so a preview can't drift from what happens. Schools are
the spells' schools: a Tempest player's Kindle sets up Overcharge like an Ember player's.

| Reaction | Kind | Trigger + setup | Effect | Uses up | Enemies? |
|---|---|---|---|---|---|
| Thermal Shatter | Elemental (alone or with a teammate) | Glacier hit + any burn on the target | 125% of the burn damage left, at once | ends every burn on the target | yes |
| Overcharge | Team-up | Tempest hit + a burn someone else put on the target | 150% of one tick of each such burn, at once | one turn off each of those burns | yes (an enemy's lightning on a player burning from another enemy) |
| Stormguard | Team-up | damaging Tempest spell + a shield on the caster last added to by someone else's Glacier spell | +20% damage on that spell | nothing (shield kept) | no |
| Living Bastion | Team-up | Verdant heal + a shield on the target last added to by someone else's Glacier spell | +40% of the heal as shield, up to the cap | nothing (shield grows) | no |
| Wildfire | Team-up | Zephyr hit + a burn someone else put on the target, not fanned yet | each such burn +50% per turn for the rest of it | marks each burn fanned (once per burn) | no |
| Thunderstorm | Team-up | single-target Tempest hit + a Delay someone else put on the target | 40% of the hit (shield included) to every other living foe | nothing (Delay kept) | no |
| Second Wind | Team-up | Verdant heal or Regen on a teammate + Momentum on them | +30% healing (Regen: per turn) | nothing (Momentum kept) | no |

Everything rounds down. One hit can set off several, in this order: Stormguard (before the damage), the damage, then
Thermal Shatter, Overcharge, Wildfire, Thunderstorm; heals: Second Wind (before), then Living Bastion (on the bigger
heal). Each action resolves fully before the next, so order matters: Kindle, Wind Blade, Chain Surge, Frost Lance in
seats 1-4 gives Wildfire, Overcharge on the fanned burn, then a shatter of what is left; with the frost first, the
shatter ends the burn and nothing else goes off.

Corrected (words only): the registry's summaries; BattleRules' note said every reaction needs two players (Thermal
Shatter doesn't, and enemies set off Overcharge too); HUD hints said "an ally's" spell for Thermal Shatter.

Checked in `tests/Reactions.spec.luau` (11 tests): four-player order both ways, stacked reactions (Stormguard +
Overcharge + Thunderstorm on one Chain Surge; Second Wind + Living Bastion on one Bloom), cross-school decks, solo
Thermal Shatter, enemy Overcharge, burn consumption, shield provenance (overwritten by Life Bond, own shield, broken
shield), rounding (112.5 → 112, 67.5 → 67, 56.4 → 56, 72.8 → 72, cap 300), initiative on and off, and that each HUD
preview equals what the battle then does.

Sims: the refactor leaves `matrix 300` and `initiative 150` output byte-identical. Getting there fixed a test-only
flaw: the balance bot picked a ward target by walking a table keyed by participants, which Luau orders by memory
address, so rows with Zephyr changed by a few points from run to run with the same seed. It now walks the party in
seat order (`tests/balance/BalanceSim.luau`). Earlier Zephyr numbers in these notes carry that noise (about ±5 points
at 300 battles a row).

## P12: Joining mid-battle (approved 2026-12-13)

A player who walks in joins at the start of the next round with round-one energy and their own deck. The enemies
become what they would be for a party of the new size from the start (`BattleRules.enemyHealth`, `enemyActions`):
each living enemy gains the health difference (current health rises by the same amount; nothing resets) and the
bigger party's actions, hand, energy and deck copies. Fallen enemies stay fallen. Encounters with
`EnemiesPerExtraPlayer` (the Thornling Thicket) add those enemies in free enemy seals (never more than four); bosses
add none. A rematch keeps the joiners and their reinforcements. No balance numbers changed; not simulated (the bots
always start together).
