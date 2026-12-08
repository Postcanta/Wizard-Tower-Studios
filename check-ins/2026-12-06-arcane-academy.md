# 2026-12-06 check-in: Arcane Academy

Arcane Academy is a Roblox wizard game with turn-based spell-card combat, co-op adventures and magic schools, with
an original world. Its code, tests and docs are on the
[`arcane-academy`](https://github.com/Postcanta/Wizard-Tower-Studios/tree/arcane-academy) branch.
Latest commit there: `8703cb2`. Unlike Aldmere, the code is the source of truth: Rojo syncs it into Roblox Studio.
Models, maps and effects built in Studio stay in the place.

## Where it stands
- **P0, setup: built.**
  - Rojo project syncing `src/shared`, `src/server` and `src/client` into Studio.
  - Pinned tools through Rokit: Rojo 7.7.1, Selene 0.33.0, StyLua 2.6.0, Lune 0.11.2.
  - Format, lint, unit test and build checks, plus a GitHub Actions workflow that runs them.
- **P0, combat contracts: built.**
  - Typed messages for casting, passing and rematches; the public battle state; each player's private hand; and the
    effect events that drive VFX and sound.
  - Server-side checks that reject malformed or spoofed requests.
  - Sample battle data so the HUD and effects can be built before the real battle code.
- **Not started:** the battle itself (P1): state machine, spells and decks, arena, HUD, enemy AI.

## Done today
- **Tool setup:** Rokit installed, the four tools pinned for the project.
- **Combat contracts and validation**, with 13 unit tests.
- **Docs:** README setup steps, and `docs/CONTRACTS.md` (data flow, who owns which files, what lives in code versus
  in Studio, branch and review rules).
- **Checks run:** format clean, lint 0 errors and 0 warnings, 13 of 13 tests pass, Rojo build succeeds.

## Waiting on a person
- Give the GitHub account robertisacoolguy write access to this repo, so work can be pushed.
- Pick which Studio place is Arcane Academy's, then install the Rojo plugin and test live sync in it.
- Add the project rules (`CLAUDE.md`) and task list (`BACKLOG.md`) to the branch.
- Assign the four roles (tech, gameplay, art, UI) to people.

## Next
Spell designs for the six starter spells (G00), the arena and art plan (A00) and the HUD layout (U00); then the
battle state machine (T10).
