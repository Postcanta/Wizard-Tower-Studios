# P15: finite decks (experimental, behind a flag)

Status: **built behind `BattleRules.FiniteDeck` (off)** on branch `g/P15-finite-deck`; not merged. Nothing changes for
players while the flag is off (tests and the existing sims give the same results). Every decision below needs the
user's approval before the flag is turned on anywhere but a Studio test.

## What exists today (audit)

- **Decks** are built per fight from the player's saved deck (`Profile`, edited in the progress screens' deck
  editor): `ProgressionConfig.Deck` allows **6-16 cards, at most 3 copies** of a spell. Starter decks are **7 cards**
  (three spells), and nothing adds cards on its own: a player grows the deck in the editor as spells unlock.
- **Hands** draw back up to `BattleRules.Player.HandSize` (**5**) at every round's start; unplayed cards stay.
- **Reshuffle**: an empty draw pile takes the shuffled discard pile (`Deck.drawTo`). Cast cards and (since P14)
  fizzled cards go to the discard pile.
- **Round limit**: `BattleRules.MaxRounds` (20) turns a fight that runs out of rounds into a Defeat. It isn't shown
  as a countdown: the HUD shows only "Round N".
- Snapshots already sent `deckCount` and `discardCount` per player (nothing on the client used them).
- Enemies use the same deck code with small decks (1-4 cards) that must reshuffle.
- Roster: 44 player spells. Spells a school can use: 3-4 at level 1, 6-8 at level 3, 16-18 at level 5, all 44 at
  level 10 (own school: 1-2, 4-5, 6-7, 8-10).

So hand size 5 and 3 copies already match the proposal; the deck limit (16) and the round limit are what differ.

## What was built (flag off)

All in existing systems; no new spells, no balance, progression or save changes.

- `BattleRules.FiniteDeck = { Enabled = false, DevAttribute = "FiniteDeckDev", DeckCapacity = 20, SafetyRounds = 50,
  ExhaustedGraceRounds = 1 }`. In Studio, the attribute `FiniteDeckDev = true` on ServerScriptService turns it on for
  new battles (like `InitiativeDev`).
- **No reshuffle** for players (`Deck.drawTo`); enemies still reshuffle. Cast, fizzled and discarded cards are gone for
  the fight. The deck is rebuilt from the saved deck every fight and every rematch.
- **Discard** request (`Discard`: battleId, round, cardId): free while planning, any number, not the action, never the
  card already chosen to cast (`NoDiscard`); rate limit as usual. HUD: pick a card and a **DISCARD** button shows
  above the Pass button (same tap/click on desktop and phones).
- **Exhaustion**: a player with no cards in hand or deck (and nothing charging) passes on their own each round, stays
  in the fight, can be healed, shielded, revived and helped. A party is only out when **every connected, living
  player** is; then the round plays without planning time, and at the end of the `ExhaustedGraceRounds`-th such round
  (1: burns and the enemies' turn still happen) the fight is a Defeat (`OutOfSpells`). A player who disconnects
  doesn't keep the fight going with cards they can't play. Set `ExhaustedGraceRounds = nil` to fight on until the
  party falls instead.
- **Safety backstop**: with finite decks the round limit is `SafetyRounds` (50) and ends as Defeat (`TimeLimit`). It
  is server-only (not shown). No sim fight came near it (longest: 25 rounds).
- **Multiplayer**: each player's piles are their own. A walk-in (P12) builds their own full deck; nobody else's deck
  is touched. Reconnecting keeps the deck as it was. Initiative order, team-ups, fizzles and interrupts are unchanged
  (a fizzled card is used up like a cast one).
- **HUD**: a deck counter above Pass ("Deck 12/16 · Used 4", gold when 3 or fewer are left to draw, red when the draw
  pile is empty or the player is out); tapping it opens the deck list in the details panel (each spell: copies left
  to draw of its total, in hand); hints "Only 2 cards left to draw", "Your deck is empty: these are your last cards",
  "You're out of spells: you pass each round", and on the banner "Defeat: your party ran out of spells". The deck
  editor is unchanged (it still says 6-16).
- Protocol: optional fields only (docs/CONTRACTS.md, P15).
- Tests: tests/FiniteDeck.spec (off by default, shapes, no reshuffle, discards, exhaustion in a party, a party out,
  disconnects, the backstop, rematch, joiners, reconnects, initiative) and a BattleState test for the counter, list,
  warnings and Discard. 461 tests pass.

Not seen in Studio: the counter and Discard button have only been checked by tests. On phones with four enemies the
two new 44 px buttons above Pass may overlap the lowest enemy row; that needs a look before the flag is used.

## Simulations

`lune run tests/balance/finite 200`: 200 seeded battles per cell, every encounter (Hollow Sentinel, Thornlings,
Hollow Sentinel boss, Stormbound Colossus), levels 1, 5 and 10, each school solo, three pairs and a party of four,
four modes: **Limit** (today), **Limit 20** (today's rules with decks filled to 20 cards), **Finite 16** (finite
decks, today's sim decks of 7-16 cards) and **Finite 20** (finite decks, decks filled to 20). Full tables:
[P15-finite-deck-sims.md](P15-finite-deck-sims.md).

The bot, with finite decks only, throws away revive cards when alone and plays its cheapest card instead of passing
when its hand is full of cards it sees no use for, or its deck is empty (without that, bots died holding cards).

Win % (average rounds), selected rows:

| Fight | Party | Limit | Limit 20 | Finite 16 | Finite 20 |
|---|---|---|---|---|---|
| Sentinel L1 | Ember | 74 (9.0) | 76 | 0 (7.8) | 2 (9.3) |
| Sentinel L1 | Verdant | 97 (10.8) | 90 | 0 (7.8) | 0 (9.7) |
| Thornlings L1 | pairs, four | 100 | 98-100 | 0 | 0-1 |
| Colossus L1 | every party | 76-100 | 57-100 | 0 | 0-3 |
| Sentinel L10 | each school solo | 82-91 | 44-98 | 36-91 | 73-100 |
| Thornlings L10 | each school solo | 74-94 | 60-90 | 81-94 | 73-89 |
| Sentinel boss L10 | pairs, four | 68-94 | 61-92 | 74-90 | 65-94 |
| Colossus L10 | Ember | 86 (15.9) | 38 | 16 (16.5) | 56 (19.4) |
| Colossus L10 | Glacier | 65 (17.3) | 4 | 6 (16.4) | 41 (19.7) |
| Colossus L10 | Tempest | 80 (10.6) | 74 | 82 (10.7) | 74 (10.6) |
| Colossus L10 | Verdant | 34 (19.2) | 2 | 8 (17.5) | 9 (19.4) |
| Colossus L10 | Zephyr | 66 (17.6) | 87 | 0 (16.5) | 99 (11.3) |
| Colossus L10 | pairs, four | 90-94 | 57-92 | 92-96 | 88-97 |

Findings:

1. **Level 1 is not playable with finite decks.** A level-1 player has 3-4 spells, so at most 9-12 cards (7 in the
   starter deck), and solo fights take 7-14 rounds. Nearly every level-1 fight with finite decks was lost, mostly to
   `OutOfSpells` (Colossus with starter decks: 99-100% of battles ran out). The proposed 20 cards can't be reached before level 3-5.
2. **Short fights don't notice.** At levels 5 and 10, Sentinel, Thornling and Sentinel-boss fights last 5-14 rounds:
   with today's 15-16 card decks almost nobody ran out (0-4%), and win rates match the round limit within a few
   points. The exception is solo Zephyr against the Hollow Sentinel (78-84% -> 34-36%) without running out: its
   hand fills with wards, which the bot now spends instead of holding; likely a bot effect, worth a real playtest.
3. **Long fights run out instead of timing out.** Solo Colossus fights take 15-19 rounds, longer than a 15-card deck:
   Ember, Glacier, Verdant and Zephyr solo drop to 0-16% (68-92% of battles ran out at level 10). Pairs and parties of four are
   unaffected (88-97%), since each player brings a deck. Tempest, which wins in ~10 rounds, is unaffected.
4. **20 cards cost about as much as they give.** With the round limit, filling decks to 20 *lowers* most win rates
   (Glacier Colossus 65 -> 4, Sentinel 86 -> 44): the extra cards are weaker spells and duplicates that crowd out the
   best ones. With finite decks the 20-card deck brings most solo Colossus fights partly back (Ember 56, Glacier 41)
   but not to today's numbers; Zephyr swings to 99% because of which spells the 20-card fill adds (a deck-building
   effect, not the finite rule).
5. **Healing and defensive play pays for itself in cards.** Glacier and Verdant, who spend cards on shields and
   heals, run out most (Colossus L10: 92%). Under the round limit the same fights timed out (Verdant 65% of battles).
   Finite decks move Verdant's long-fight problem from rounds to cards; they don't fix it.
6. **Team-ups** per battle stay about the same at levels 5-10 (pairs 0.1-2.9, four 5.8-8.4); at level 1 they fall
   with the shorter, lost fights.
7. **Stalemates**: none. No battle reached the 50-round backstop; the longest was 25 rounds. Every all-out party
   ended through `OutOfSpells`.
8. **Fizzles**: 0 per battle in every cell. The sim bots read every Static Snap and dodge it (quick spell or hold),
   so the sims don't measure fizzle card loss; in play each fizzle now costs a card for the rest of the fight.

**Are 20 / 5 / 3 right for the 44-spell roster?** Hand 5 and 3 copies: yes (already today's values). Deck 20: not
on its own. It is out of reach at levels 1-3, dilutes decks at level 10 under today's rules, and still falls short
of the 15-19-round solo Colossus fight. Finite decks work as proposed only with a minimum deck that covers the
longest normal fight with room to spare (roughly 1.3x its rounds: ~15 cards at level 1, ~24 for a solo Colossus),
or with shorter boss fights.

## Decisions needing approval (nothing done)

1. **Keep the flag off for now** (recommended): finite decks as proposed make every level-1 fight a loss.
2. **New-player decks** (progression): a bigger starter deck (e.g. 15 cards: 5 copies of three spells, so above
   today's 3-copy rule at level 1), or more spells at level 1, or a minimum deck size the server fills with basic
   cards. Each needs approval.
3. **Deck capacity 20** in the editor and saves (`ProgressionConfig.Deck.MaxSize` 16 -> 20). It only helps if the
   extra cards are good ones.
4. **Long fights**: shorten the Stormbound Colossus solo fight (health) or accept that it is a group boss.
5. **Exhaustion rule**: end the fight after one all-out round (built: `ExhaustedGraceRounds = 1`) or fight on until
   the party falls (`nil`; slower to watch, the backstop still ends it).
6. **Safety backstop** of 50 rounds (server only).
7. Whether to merge P15 with the flag off (it changes nothing for players; adds the code and the sim harness).
