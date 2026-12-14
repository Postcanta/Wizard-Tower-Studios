# P13: how players could fizzle (proposal, not built)

Status: **waiting for approval.** Nothing here is in the game. P13 built only the fizzle's look, for the fizzles that
already exist: an enemy whose action is interrupted (G43: Thunderclap, Gale Force) and a broken charge (P9).

## Where things stand

- The rule is already the same for everyone: `CombatRules.interrupt` marks the target, and that participant's next
  action this round fizzles (the card and energy stay). It shares the freeze rest rule, so it can't chain.
- Players never fizzle only because no enemy spell carries `{ kind = "Interrupt" }`.
- An interrupt only works on someone who has not acted yet this round. Today players act before ordinary enemy
  spells, so an enemy interrupt would need to act first: a fast telegraphed spell (initiative `speed` above 0) or a
  charged spell released at the start of the round.

## Options

| | What changes | Rules code | Feel |
|---|---|---|---|
| **A. Enemy interrupts (recommended)** | One or two enemies get a fast, telegraphed interrupt spell (for example a Tempest caster's "Static Snap": small damage + Interrupt, speed above 0, once every few rounds). | None: content and balance only (SpellConfig, the enemy's deck, sims). | Fair: the intent shows during Planning, so the player can shield, cleanse or pick a cheap spell to lose. |
| B. Fizzle chance status | A new status ("Jinxed": next spell has a 30-50% chance to fizzle), put on by some enemies. | New status, a roll in `resolveCast`, its aura and log line. | Swingy, but readable with a clear aura. |
| C. Accuracy per school | Every spell rolls against a school accuracy (for example 70-90%); a miss fizzles. | New mechanic everywhere, every balance sim changes. | The classic card-battler feel, but the most frustrating, and it slows fights. Not recommended. |

## If A is approved

1. Add the enemy spell in `SpellConfig` (Tempest, 1 energy, 30-40 damage + Interrupt, telegraphed, speed above 0) and
   give it to one mid-game enemy and the Stormbound Colossus' phase 2.
2. The AI uses it at most once every 3 rounds and only on a player who has a spell planned.
3. Sims in `docs/BALANCE.md`: fight length and win rate must stay within the current bands.
4. No presentation work: the fizzle, camera, log line and spectator copies from P13 already cover a player who
   fizzles (the flinch and recoil were built for players' figures).
