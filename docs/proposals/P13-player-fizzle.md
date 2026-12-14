# P13/P14: how players fizzle

Status: **option A picked and built as P14** (branch `g/P14-static-snap`). Option B (Jinxed) and the Focused buff
below are proposals only: nothing of them is in the game. Option C (random accuracy per school) was turned down: the
game rewards counterplay, not rolls.

## What P14 built (option A, with the user's choices of 2026-12-13)

- **Static Snap** (`enemy_static_snap`, Tempest, 1 energy, 30-40 damage + Interrupt) in the Stormbound Colossus'
  deck (one copy per player). It is planned at the round's start like every enemy action, so it is telegraphed during
  Planning ("Static Snap at you: fizzles their spell! (fast)", marked as danger).
- **Timing (quick window):** it resolves after players' quick spells (shields, wards, taunts, interrupts: SpellSpeed
  Quick) and before their ordinary spells. With initiative on, that comes from its casting priority
  (`BattleRules.Interrupt.Priority` 2 via `EnemyKind.Priorities`): it ties players' quick spells (ties go to players)
  and beats their ordinary ones. With initiative off (live), the legacy order has one exception that puts it in the
  same place (`Initiative.order`). Rounds without it keep the legacy order untouched. Initiative stays off globally.
- **Fizzles spend the action (all interrupts):** the fizzled spell's card and energy are spent and it does nothing
  else: no damage, healing, charges, Momentum or team-ups (`BattleRules.Interrupt.SpendsAction`; G43 kept them). This
  also applies to enemies hit by players' Thunderclap and Gale Force. There is no persistent mana in the game; only
  battle energy is spent. Freeze is unchanged (card and energy kept).
- **Counterplay:**
  - A quick spell from the target or an ally lands first: a shield that soaks the whole snap stops the interrupt
    (`BattleRules.Interrupt.PlayerShieldBlocks`; a thinner shield breaks and the spell still fizzles), Wind Veil
    makes it miss, Deflection throws it onto another enemy, Frozen Guard draws it to the taunter, Thunderclap or
    Gale Force on the Colossus fizzles the snap itself.
  - Casting a quick spell yourself: your action is already done when it lands.
  - A freeze the round before (the Colossus loses its turn), or with initiative, a Delay on it.
  - Knowing it's coming, a cheap spell to lose.
  - Enemies' shields don't block players' interrupts (a separate switch, not turned on).
- **No loops:** the shared freeze/interrupt rest (`FreezeResistRounds` 1): a player who lost an action can't lose
  another the next round, and the AI never aims the snap at a resting or frozen player. A three-round cooldown per
  enemy (`EnemyKind.Cooldowns`). Ordinary damage never interrupts.
- **Look:** the P13 fizzle (school rune, pop, FIZZLE!, flinch) on the player, for everyone in the battle and nearby
  spectators (they get the same batch).

## Option B: Jinxed (future, configurable; needs approval before it is built)

A status some enemies could put on a player: their **next spell has a 30% chance to fizzle** (proposed config
`BattleRules.Jinxed = { Chance = 30, Rounds = 2 }`, all numbers configurable).

- Reuses what exists instead of new rules where it can: the roll happens in `resolveCast` right where interrupts are
  checked, and a jinxed fizzle is the same `StatusTick Interrupt` with `spellId` (same look, log and spending rule).
  It shares the rest rule, so a fizzle from Jinxed or an interrupt protects from the other the next round.
- Shown as a status on the player's row from the moment it is applied (`StatusApplied Jinxed`, `turnsLeft`), with its
  chance; removed when it goes off or runs out.
- Counterplay: Cleanse lifts it (like a freeze that hasn't cost a turn yet), Focused (below) blocks it, and a quick
  spell can be cast first while it's on to spend it on a cheap spell.
- The roll uses the battle's seeded random, so tests and sims stay deterministic.
- Not built: it is a new status rule.

## Focused (future buff; needs approval before it is built)

**Protects against one interruption:** the next interrupt (or Jinxed fizzle) on that ally is shrugged off, then it's
gone.

- To avoid a duplicate status, it can reuse the rest rule: being Focused is "resting" for interrupts only, so the
  existing shrugged-off path (`StatusApplied Interrupt` with turns 0) and its grey stun look cover it. No new
  presentation is needed beyond its row chip.
- Candidate sources: a rider on an existing defensive spell (for example Wind Veil or a Glacier shield) rather than a
  new card; or one charge from a school resource (Momentum).
- Proposed config: `BattleRules.Focused = { Charges = 1, Rounds = 2 }`.
- Not built: it is a new status rule.

## Option C: accuracy per school

Not built and not planned: every spell rolling for accuracy makes fights swingy and slower and touches every spell.
