# 2026-12-07 check-in: Arcane Academy

Arcane Academy is a Roblox wizard game with turn-based spell-card combat, co-op adventures and magic schools, with
an original world. The main code is on the
[`arcane-academy`](https://github.com/Postcanta/Wizard-Tower-Studios/tree/arcane-academy) branch (latest commit
`8703cb2`). Today's three tasks each have their own branch, waiting for review:
- [`g/G00-spell-config`](https://github.com/Postcanta/Wizard-Tower-Studios/tree/g/G00-spell-config) (`90fabae`)
- [`a/A00-art-plan`](https://github.com/Postcanta/Wizard-Tower-Studios/tree/a/A00-art-plan) (`ed670f4`)
- [`u/U00-hud-layout`](https://github.com/Postcanta/Wizard-Tower-Studios/tree/u/U00-hud-layout) (`f2f2c90`)

The code is the source of truth: Rojo syncs it into Roblox Studio. Models, maps and effects built in Studio stay in
the place.

## Where it stands
- **P0, setup: all five tasks built** (T00, T01, G00, A00, U00). The P0 gate needs a person's review and a live
  Studio sync test.
- **Not started:** the battle itself (P1): state machine, spell effects in code, arena build, HUD screens, enemy AI.

## Done today
- **G00, spells and battle rules:**
  - The six starter spells: Cinder Bolt, Flame Serpent (burn), Frost Lance, Crystal Barrier (shield),
    Static Strike, Thunder Drake.
  - Health, energy, hand and deck sizes, timer, shield and burn limits, turn order.
  - The Hollow Sentinel enemy gets more health and one action per player in two-player battles.
  - A balance simulator with simple bots: solo players win about 71%, pairs about 78%, in 7-8 rounds.
- **A00, art plan:**
  - An original palette: twilight stone, parchment text, one color per school. Text contrast is tested.
  - The arena layout: player and enemy positions, rune circle, battle camera.
  - An asset list of every model, effect, sound and card image needed. No asset IDs yet.
- **U00, battle HUD:**
  - Phone-first screen layout, checked on five screen sizes (no overlaps, buttons big enough to tap, arena visible).
  - Tap-to-target rules and 14 manual test cases.
- **Checks run on each branch:** format clean, lint 0 errors and 0 warnings, Rojo build succeeds. Tests: 19
  passing on G00, 18 on A00, 39 on U00.

## Waiting on a person
- Review and merge the three branches into `arcane-academy`. Each one adds a line to `tests/run.luau`, so the second
  and third merges need that small conflict resolved (keep all the lines).
- Try a few battles' worth of numbers in your head: are 700 player health and 2 energy per round the right feel?
- Pick which Studio place is Arcane Academy's, install the Rojo plugin and test live sync.
- Add `CLAUDE.md` and `BACKLOG.md` to the branch, and assign the four roles.

## Next
P1, the combat vertical slice: the battle state machine (T10), then spells, decks and enemy AI in code (G10), the
arena and effects in Studio (A10) and the HUD screens (U10).
