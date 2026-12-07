# 2026-12-07 check-in: Arcane Academy

Arcane Academy is a Roblox wizard game with turn-based spell-card combat, co-op adventures and magic schools, with
an original world. Its code, tests and docs are on the
[`arcane-academy`](https://github.com/Postcanta/Wizard-Tower-Studios/tree/arcane-academy) branch.
Latest commit there: `62a555a`. Today's P0 tasks were built on their own branches (`g/G00-spell-config`,
`a/A00-art-plan`, `u/U00-hud-layout`) and merged in after the user approved. The battle state machine is on
[`t/T10-battle-state`](https://github.com/Postcanta/Wizard-Tower-Studios/tree/t/T10-battle-state) (`78f41a4`),
waiting for review.

The code is the source of truth: Rojo syncs it into Roblox Studio. Models, maps and effects built in Studio stay in
the place. The game's Studio place is **Wizards**.

## Where it stands
- **P0, setup: all five tasks built and merged** (T00, T01, G00, A00, U00). The P0 gate still needs a live Studio
  sync test.
- **P1, combat vertical slice: started.**
  - T10, the battle state machine: built, waiting for review.
  - Not started: spells, decks and enemy AI in code (G10), the arena and effects in Studio (A10), the HUD screens
    (U10), and wiring it all to the network (T11).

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
- **T10, battle state machine:**
  - Turn phases from start to finish, with a 30-second planning timer. Running out of time counts as a pass.
  - Turn order: players first, then the enemy. The battle stops the moment one side is wiped out.
  - Victory, defeat, and defeat when the round limit runs out.
  - Disconnect and rejoin, rematch when every player asks, and cleanup when everyone leaves.
  - Refuses cheating or broken requests: wrong round, acting twice, acting when defeated, spamming. Each player's
    cards are only ever sent to that player.
- **Checks:** format clean, lint 0 errors and 0 warnings, Rojo build succeeds. 50 of 50 tests pass on
  `arcane-academy`, 65 of 65 on the T10 branch.

## Waiting on a person
- Review and merge `t/T10-battle-state`.
- Try a few battles' worth of numbers in your head: are 700 player health and 2 energy per round the right feel?
- Install the Rojo plugin and test live sync in the Wizards place.
- Add `CLAUDE.md` and `BACKLOG.md` to the branch, and assign the four roles.

## Next
G10: spells, decks, energy, damage, shields, burn and the enemy's AI in code, plugged into the T10 battle. Then the
network wiring (T11), so a battle can be played in Studio.
