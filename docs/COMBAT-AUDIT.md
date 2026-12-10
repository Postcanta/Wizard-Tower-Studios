# Combat audit (P10a)

What the combat alpha audit checked, what it found and what was fixed. Re-run the checks with `lune run tests/run`
(the soak test is `tests/Soak.spec.luau`; raise its `BATTLES` for a longer run).

## Security: what clients can send

- The server decides everything. Clients send only requests (`Cast`, `Pass`, `Rematch`, `Leave`); who is acting
  comes from the server's own Player object, never from the payload.
- Every payload is shape-checked (`CombatValidation`: a table, a known kind, only its own fields, ids up to the
  length limit, whole-number rounds, no NaN), then checked by the battle against its own state: phase, round,
  battle id, one action per round, the card in the caster's own hand, enough energy, a valid target.
- Two rate limits: the hub drops floods (10 requests per 2 seconds) silently before any work; each battle refuses
  more than 6 per 2 seconds per player.
- Private hands go only to their owner; refusals only to the requester; snapshots carry hand counts, never cards.
- Rewards are paid by the server once per fight and player (`ProgressHub.battleFinished`); clients can't ask for them.
- Loadouts (deck, gear, level) are read from the server's profile when a battle starts, after `Profile.validateDeck`.

**Found and fixed:** a `Leave` sent right after a burst of requests could hit the battle's rate limit after the
hub had already freed the player's seat: the battle kept counting a player nobody could reach, which blocked the
others' rematch until it timed out. A `Leave` now comes before the battle's rate limit (test in BattleHub.spec).

## Robustness: the soak test

`tests/Soak.spec.luau` plays seeded random battles through the real hub and rules: every encounter, 1 to 4 players,
random decks, gear and levels, initiative on and off, with good casts, passes, stale rounds, other players' cards,
garbage payloads, disconnects and rejoins, rematches and leaves. After every step it checks that nothing errors,
health, energy, shields and hands stay in range, each hand reaches only its owner, every player's snapshots arrive
in order, and at the end that each battle finished and freed its seats.

160 battles run with the tests. A one-off run of 2,000 battles (74,523 requests, 48,670 casts) found no problem.

## Sync: what the screen shows

Rounds play back on the client (U23): the round's events land one by one, and the next snapshot waits until they
have. **Found and fixed (both from A7, never seen live):**
- The enemy plan markers followed the snapshot on screen, which stays the planning one until the round has played:
  markers and aim lines would have stayed up through the round's spell animations. They now fade as soon as a
  round starts playing (`BattleState.isPlaying`).
- The snapshot on screen never applied charge events: a released charge's aura would have come back after its
  blast and stayed until the round ended, and a new charge showed only after the round. Charges now start, release
  and break on screen as their events land.

## Performance

- Server: about 1 ms of work per whole battle (around 25 microseconds per request) on the development PC, measured
  with the 2,000-battle soak.
- Client part budgets: spell effects 260 parts (`VfxKit.MaxParts`) and at most 12 at once (`SpellEffects.MaxLive`),
  status auras 160 (`StatusFx.MaxParts`), enemy plan markers 12 (`TelegraphFx.MaxMarks`, about 9 parts each).
  **Fixed:** the markers' parts counted against the spell effects' budget, and could take about 100 of its 260
  slots while fading as a round began; they now keep to their own cap.
- Not measured: frame rates on real phones (for the external playtest).
