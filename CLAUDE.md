# Arcane Academy: project rules

Rules for anyone working on this game, people and AI helpers alike. Setup and the four checks are in `README.md`.
Contracts, module owners and the Studio/Rojo split are in `docs/CONTRACTS.md`. Tasks are in `BACKLOG.md`.

## The game
- An **original** Roblox wizard game: turn-based spell-card battles, magic schools, co-op adventures. Mechanics can
  be in the style of other card-battle RPGs, but names, characters, art, music, places and text are our own. Never
  copy another game's content.
- Studio place: **Wizards** (place id 140250306235694). Team Create is on.
- Branch for the game: `arcane-academy`. Repo: `Postcanta/Wizard-Tower-Studios`.

## Source of truth
- Code is in Git and Rojo syncs it into Studio (`src/shared`, `src/server`, `src/client`). Never edit those
  folders in Studio: the next sync replaces them.
- Worlds, models, effects and lighting are built and saved in the place (Studio owns them). Built-from-code
  pieces (`ArenaBlueprint`, `WorldBlueprint`) are rebuilt with the scripts in `tools/studio/`.
- The place file is saved or published from Studio, never committed. Don't commit `.blend` or other scratch files.
- Asset IDs are only ever copied from Roblox into `AssetRegistry`, never made up.

## Roles
Four roles own the code (see the table in `docs/CONTRACTS.md`). Who has which role is in `BACKLOG.md`.

| Role | Owns |
|---|---|
| **T**, tech | Contracts, networking, battle state machine, progress hub, server wiring, project setup |
| **G**, gameplay | Spells, battle rules and AI, progression, items, quests, saves, balance |
| **A**, art and world | Arena, world, palette, effects, sounds, Studio build scripts |
| **U**, UI | Battle HUD, progress screens (picker, badge, spellbook, dialogue, quest log) |

Work that spans roles (test runs, playthroughs) is tagged **ALL**.

## How we work
1. **One issue per branch**: `<role>/<issue>-<short-name>`, for example `t/T21-leave-button`. Work in a git worktree
   per issue so several can be open at once. Branch from `arcane-academy`.
2. **Before asking for a merge**, all four checks pass (format, lint, tests, Rojo build; commands in `README.md`).
   Bugs get a regression test. After changing spells or battle rules, also run `lune run tests/balance/report`.
3. **Merges need the owner's approval.** Merge with `git merge --no-ff` into `arcane-academy`, then push. Approval
   to merge also means syncing to Wizards (Rojo is serving from `arcane-academy`). Never force-push.
4. **Design calls belong to the owner.** Balance numbers, names, rules players will feel: find options, show
   numbers, and ask. Don't change them on your own.
5. Update `BACKLOG.md` in the same branch as the work.
6. AI commits end with a `Co-Authored-By` line naming the model.

## Studio and player saves
- Ask before changing Wizards while someone is playtesting in it.
- Test on a fresh test player, not on someone's real save. Never make a choice for a player that they can't undo
  (picking a school, accepting or turning in quests, spending Glimmer) on their real save.
- Saving the place to Roblox is fine after a change you were asked to make. Publishing needs the owner's OK.
- The save format is versioned (`Profile.Version`). Changing it needs a migration and a test (see
  `docs/CONTRACTS.md`).

## Design decisions so far
- Disconnected players can't be attacked (G21).
- Battles: 700 player health, 2 energy per round. Health and starting energy grow later with clothing and levels.
- Starter decks: players are pointed at the Spellbook when new spells unlock (U21).
  Each school starts with its own spell and its own 7-card deck (G22): Ember Flame Serpent, Glacier Frost Lance,
  Tempest Static Strike.
- After a fight there is Rematch and Leave (T21).
- Quest, character and item names are placeholders. Rename them before launch.

## Check-in notes
Daily progress goes in `check-ins/<date>-arcane-academy.md` on the `check-in` branch. Use the same sections:
intro, **Where it stands**, **Done today**, **Waiting on a person**, **Next**. Plain words, no jargon.
