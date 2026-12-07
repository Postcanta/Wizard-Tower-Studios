# Arcane Academy backlog

Tasks by milestone. Each task gets its own branch (`<role>/<id>-<name>`, see `CLAUDE.md`). Update this file in the
same branch as the work. Status: **Done**, **In progress**, **Ready** (can start), **Waiting** (needs a person or
another task first), **Idea** (not agreed yet).

## Who has which role

| Role | Person |
|---|---|
| T, tech | _to assign_ |
| G, gameplay | _to assign_ |
| A, art and world | _to assign_ |
| U, UI | _to assign_ |

## P0: setup (done)

| ID | Task | Role | Status |
|---|---|---|---|
| T00 | Repo, Rojo, tools, CI | T | Done |
| T01 | Combat contracts, validation, fixtures, team rules | T | Done |
| G00 | Six spells and battle rules as config | G | Done |
| A00 | Art plan: palette, arena layout, effect plan, asset registry | A | Done |
| U00 | Battle HUD layout for desktop and phones | U | Done |

## P1: combat vertical slice (done, approved)

| ID | Task | Role | Status |
|---|---|---|---|
| T10 | Battle state machine | T | Done |
| G10 | Combat rules: decks, energy, effects, enemy AI; balance sim | G | Done |
| T11 | Battles over the network: hub, lobby, start points, disconnects | T | Done |
| U10 | Battle screens | U | Done |
| A10 | Arena and spell effects | A | Done |
| ALL11 | Test battles: solo, two players, phones, disconnect; fixes | ALL | Done |

## P2: adventure slice (in progress)

| ID | Task | Role | Status |
|---|---|---|---|
| G20 | Player progress and saves; items, quests and rewards | G | Done |
| T20 | Rewards and saved decks in battles; NPCs, quests and zones on the server | T | Done |
| U20 | Progress screens; dialogue, quest log and tracker | U | Done |
| A20 | Academy courtyard and library, Hollowmere Wood, Sunken Ruins | A | Done (needs a look in Studio) |
| ALL20 part 1 | Automated playthrough of the whole slice, starter-deck balance report | ALL | Done |
| G21 | Disconnected players can't be attacked | G | Done (not tried live yet) |
| T21 | Leave button after a fight | T | Done (not tried live yet) |
| U21 | Deck hint when spells unlock | U | Done (not tried live yet) |
| T22 | `CLAUDE.md` and this backlog | T | In progress |
| ALL20 part 2 | Live playthrough in Studio with `docs/PLAYTHROUGH.md` (also checks A20, G21, T21, U21) | ALL | Waiting (someone at Studio) |
| ALL21 | Rejoin test in the published game with two people | ALL | Waiting (two players) |

## Next up

| ID | Task | Role | Status |
|---|---|---|---|
| G22 | Starter decks per school: each school starts with its own spell (option 1, 7 cards) | G | Built (branch `g/G22-starter-decks`, waiting for a merge) |
| A21 | Sounds for casting, hits and shield breaks | A | Waiting (sound assets) |
| G23 | Rename quests, characters and items | G | Waiting (new names) |
| G24 | Encounters with 2-3 smaller enemies (gives Thunder Drake a job) | G, T | Idea |
| G25 | Burn limit with two Ember players (two Embers do worse together than one alone) | G | Idea |
| G26 | Health and energy growth from clothing and levels | G | Idea |
