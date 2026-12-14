# P16F: live test checklist (v167)

Do this in a published server with real players; automated tests don't replace it. Before: File -> Publish to Roblox,
then shut down old servers (Game Settings or the Creator Dashboard) so everyone joins v167.

| # | Check | Players / device | Pass when |
|---|---|---|---|
| 1 | Open-world battle is visible to bystanders (P12) | 2 (one fights, one watches) | the watcher sees the battle circle, fighters and spell effects from outside |
| 2 | Walk-in joining | 2-4 | a second player walks into a running battle, joins at the next round, gets a hand and a turn; the encounter adds its reinforcement |
| 3 | Four-player capacity | 4 | 4 players in one battle, a 5th is refused or kept out; every row and hand shows |
| 4 | Fizzle (P13) | 1-2 | cast into a telegraphed Static Snap: the spell fizzles, its card and energy are spent, the log and fizzle effect show |
| 5 | Interrupt + Focused (P14) | 1-2 | Steady Roots on the snapped player: the snap is shrugged off (Focused chip clears, the roots aura flares) |
| 6 | Tutorial start | a new player (or a reset test account) | the first-time flow starts at the right step, the starter deck is given, the first fight can be won |
| 7 | Mobile HUD | a phone | 1 and 4 enemies: cards, Pass and rows can be tapped; note any overlap with 4 enemies (known: Pass over row 4) |
| 8 | Mobile HUD, text size | a phone with the largest Roblox text size | text fits, nothing off screen |
| 9 | Leave and rematch | 2 | Leave returns you to where you started; rematch waits for the others |
| 10 | Disconnect mid-battle | 2 | the leaver's row shows disconnected and can't be targeted; the battle goes on |

Finite decks stay off for this test (the FiniteDeckDev attribute turns them on in Studio only).
Report: device, party size, what happened, and a screenshot of anything wrong.
