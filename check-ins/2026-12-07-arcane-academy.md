# 2026-12-07 check-in: Arcane Academy

Arcane Academy is a Roblox wizard game with turn-based spell-card combat, co-op adventures and magic schools, with
an original world. Its code, tests and docs are on the
[`arcane-academy`](https://github.com/Postcanta/Wizard-Tower-Studios/tree/arcane-academy) branch.
Latest commit there: `62a555a`. Today's three tasks were built on their own branches (`g/G00-spell-config`,
`a/A00-art-plan`, `u/U00-hud-layout`) and merged in after the user approved.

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
- **Checks run after merging:** format clean, lint 0 errors and 0 warnings, 50 of 50 tests pass, Rojo build
  succeeds.

## Waiting on a person
- Try a few battles' worth of numbers in your head: are 700 player health and 2 energy per round the right feel?
- Pick which Studio place is Arcane Academy's, install the Rojo plugin and test live sync.
- Add `CLAUDE.md` and `BACKLOG.md` to the branch, and assign the four roles.

## Next
P1, the combat vertical slice: the battle state machine (T10), then spells, decks and enemy AI in code (G10), the
arena and effects in Studio (A10) and the HUD screens (U10).
