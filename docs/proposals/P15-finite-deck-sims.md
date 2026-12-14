# P15 finite-deck sims (full output)

`lune run tests/balance/finite 200` on branch g/P15-finite-deck. Columns: deck size per player, win %, average
rounds, longest, battles where a player ran out of cards, losses for that, losses to the round limit / safety rounds,
team-ups and player fizzles per battle.

Seed 1234, 200 battles per cell. Safety rounds 50.

### Hollow Sentinel, level 1

| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |
|---|---|---|---|---|---|---|---|---|---|---|
| Ember | Limit | 7 | 74% | 9.0 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Limit 20 | 9 | 76% | 9.2 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 16 | 7 | 0% | 7.8 | 8 | 84% | 67% | 0% | 0.00 | 0.00 |
| Ember | Finite 20 | 9 | 2% | 9.3 | 10 | 62% | 34% | 0% | 0.00 | 0.00 |
| Glacier | Limit | 7 | 63% | 9.5 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit 20 | 9 | 35% | 10.3 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 16 | 7 | 0% | 7.7 | 8 | 78% | 62% | 0% | 0.00 | 0.00 |
| Glacier | Finite 20 | 9 | 0% | 9.2 | 10 | 60% | 28% | 0% | 0.00 | 0.00 |
| Tempest | Limit | 7 | 64% | 7.6 | 12 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit 20 | 8 | 50% | 9.2 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 16 | 7 | 2% | 7.2 | 8 | 51% | 23% | 0% | 0.00 | 0.00 |
| Tempest | Finite 20 | 8 | 1% | 8.3 | 9 | 62% | 27% | 0% | 0.00 | 0.00 |
| Verdant | Limit | 7 | 97% | 10.8 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit 20 | 9 | 90% | 11.7 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 16 | 7 | 0% | 7.8 | 8 | 86% | 68% | 0% | 0.00 | 0.00 |
| Verdant | Finite 20 | 9 | 0% | 9.7 | 10 | 76% | 46% | 0% | 0.00 | 0.00 |
| Zephyr | Limit | 7 | 84% | 9.3 | 12 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit 20 | 9 | 40% | 10.7 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 16 | 7 | 0% | 8.0 | 8 | 98% | 70% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 20 | 9 | 0% | 9.6 | 10 | 74% | 22% | 0% | 0.00 | 0.00 |
| Ember + Glacier | Limit | 7 | 86% | 5.4 | 10 | 0% | 0% | 0% | 1.76 | 0.00 |
| Ember + Glacier | Limit 20 | 9 | 90% | 5.7 | 10 | 0% | 0% | 0% | 1.62 | 0.00 |
| Ember + Glacier | Finite 16 | 7 | 92% | 4.9 | 8 | 3% | 0% | 0% | 1.86 | 0.00 |
| Ember + Glacier | Finite 20 | 9 | 84% | 5.6 | 9 | 0% | 0% | 0% | 1.64 | 0.00 |
| Tempest + Verdant | Limit | 7 | 92% | 6.0 | 9 | 0% | 0% | 0% | 1.42 | 0.00 |
| Tempest + Verdant | Limit 20 | 8 | 90% | 7.0 | 13 | 0% | 0% | 0% | 2.26 | 0.00 |
| Tempest + Verdant | Finite 16 | 7 | 70% | 6.2 | 8 | 22% | 10% | 0% | 0.94 | 0.00 |
| Tempest + Verdant | Finite 20 | 8 | 72% | 7.1 | 10 | 13% | 6% | 0% | 1.65 | 0.00 |
| Glacier + Verdant | Limit | 7 | 94% | 6.6 | 12 | 0% | 0% | 0% | 2.33 | 0.00 |
| Glacier + Verdant | Limit 20 | 9 | 92% | 7.1 | 10 | 0% | 0% | 0% | 2.51 | 0.00 |
| Glacier + Verdant | Finite 16 | 7 | 79% | 6.5 | 8 | 12% | 6% | 0% | 1.71 | 0.00 |
| Glacier + Verdant | Finite 20 | 9 | 82% | 7.5 | 10 | 5% | 1% | 0% | 2.38 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit | 7 | 85% | 8.1 | 12 | 0% | 0% | 0% | 5.37 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit 20 | 9 | 77% | 8.4 | 13 | 0% | 0% | 0% | 5.62 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 16 | 7 | 34% | 7.5 | 8 | 62% | 45% | 0% | 3.54 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 20 | 9 | 56% | 8.1 | 10 | 19% | 3% | 0% | 4.50 | 0.00 |

### Hollow Sentinel, level 5

| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |
|---|---|---|---|---|---|---|---|---|---|---|
| Ember | Limit | 15 | 70% | 10.1 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Limit 20 | 20 | 50% | 9.2 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 16 | 15 | 76% | 10.0 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 20 | 20 | 49% | 9.3 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit | 15 | 84% | 11.3 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit 20 | 20 | 70% | 12.4 | 19 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 16 | 15 | 91% | 11.3 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 20 | 20 | 82% | 12.2 | 19 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit | 15 | 84% | 6.6 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit 20 | 20 | 70% | 6.6 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 16 | 15 | 84% | 6.6 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 20 | 20 | 70% | 6.6 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit | 15 | 80% | 13.2 | 20 | 0% | 0% | 6% | 0.00 | 0.00 |
| Verdant | Limit 20 | 20 | 70% | 12.9 | 20 | 0% | 0% | 1% | 0.00 | 0.00 |
| Verdant | Finite 16 | 15 | 82% | 13.9 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 20 | 20 | 48% | 14.1 | 20 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit | 15 | 78% | 11.7 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit 20 | 20 | 50% | 11.6 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 16 | 15 | 34% | 12.2 | 16 | 1% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 20 | 20 | 57% | 11.6 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember + Glacier | Limit | 15 | 98% | 5.8 | 12 | 0% | 0% | 0% | 2.04 | 0.00 |
| Ember + Glacier | Limit 20 | 20 | 91% | 6.5 | 13 | 0% | 0% | 0% | 1.67 | 0.00 |
| Ember + Glacier | Finite 16 | 15 | 97% | 5.9 | 11 | 0% | 0% | 0% | 1.96 | 0.00 |
| Ember + Glacier | Finite 20 | 20 | 90% | 6.4 | 12 | 0% | 0% | 0% | 1.80 | 0.00 |
| Tempest + Verdant | Limit | 15 | 88% | 6.0 | 10 | 0% | 0% | 0% | 0.10 | 0.00 |
| Tempest + Verdant | Limit 20 | 20 | 82% | 6.3 | 11 | 0% | 0% | 0% | 0.09 | 0.00 |
| Tempest + Verdant | Finite 16 | 15 | 88% | 6.0 | 10 | 0% | 0% | 0% | 0.14 | 0.00 |
| Tempest + Verdant | Finite 20 | 20 | 80% | 6.3 | 12 | 0% | 0% | 0% | 0.17 | 0.00 |
| Glacier + Verdant | Limit | 15 | 94% | 7.3 | 14 | 0% | 0% | 0% | 1.12 | 0.00 |
| Glacier + Verdant | Limit 20 | 20 | 86% | 7.9 | 15 | 0% | 0% | 0% | 1.42 | 0.00 |
| Glacier + Verdant | Finite 16 | 15 | 97% | 7.2 | 14 | 0% | 0% | 0% | 1.20 | 0.00 |
| Glacier + Verdant | Finite 20 | 20 | 89% | 8.1 | 15 | 0% | 0% | 0% | 1.44 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit | 15 | 98% | 7.5 | 11 | 0% | 0% | 0% | 7.03 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit 20 | 20 | 90% | 7.9 | 15 | 0% | 0% | 0% | 6.99 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 16 | 15 | 92% | 7.6 | 14 | 0% | 0% | 0% | 7.11 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 20 | 20 | 96% | 8.0 | 13 | 0% | 0% | 0% | 7.75 | 0.00 |

### Hollow Sentinel, level 10

| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |
|---|---|---|---|---|---|---|---|---|---|---|
| Ember | Limit | 15 | 82% | 10.3 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Limit 20 | 20 | 70% | 12.2 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 16 | 15 | 82% | 10.3 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 20 | 20 | 73% | 12.0 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit | 15 | 86% | 11.6 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit 20 | 20 | 44% | 12.2 | 20 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 16 | 15 | 89% | 11.4 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 20 | 20 | 93% | 12.8 | 19 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit | 15 | 91% | 6.6 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit 20 | 20 | 76% | 6.7 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 16 | 15 | 91% | 6.6 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 20 | 20 | 76% | 6.7 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit | 15 | 88% | 13.5 | 20 | 0% | 0% | 6% | 0.00 | 0.00 |
| Verdant | Limit 20 | 20 | 66% | 13.9 | 20 | 0% | 0% | 1% | 0.00 | 0.00 |
| Verdant | Finite 16 | 15 | 88% | 13.8 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 20 | 20 | 88% | 13.6 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit | 15 | 84% | 12.0 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit 20 | 20 | 98% | 7.6 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 16 | 15 | 36% | 12.8 | 17 | 4% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 20 | 20 | 100% | 7.6 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember + Glacier | Limit | 15 | 98% | 5.6 | 11 | 0% | 0% | 0% | 1.93 | 0.00 |
| Ember + Glacier | Limit 20 | 20 | 90% | 7.5 | 15 | 0% | 0% | 0% | 1.68 | 0.00 |
| Ember + Glacier | Finite 16 | 15 | 98% | 5.8 | 11 | 0% | 0% | 0% | 1.88 | 0.00 |
| Ember + Glacier | Finite 20 | 20 | 96% | 7.1 | 13 | 0% | 0% | 0% | 1.66 | 0.00 |
| Tempest + Verdant | Limit | 15 | 94% | 6.0 | 11 | 0% | 0% | 0% | 0.13 | 0.00 |
| Tempest + Verdant | Limit 20 | 20 | 90% | 6.4 | 10 | 0% | 0% | 0% | 0.16 | 0.00 |
| Tempest + Verdant | Finite 16 | 15 | 90% | 6.2 | 11 | 0% | 0% | 0% | 0.16 | 0.00 |
| Tempest + Verdant | Finite 20 | 20 | 94% | 6.6 | 12 | 0% | 0% | 0% | 0.21 | 0.00 |
| Glacier + Verdant | Limit | 15 | 94% | 7.0 | 14 | 0% | 0% | 0% | 0.95 | 0.00 |
| Glacier + Verdant | Limit 20 | 20 | 96% | 9.0 | 18 | 0% | 0% | 0% | 2.21 | 0.00 |
| Glacier + Verdant | Finite 16 | 15 | 97% | 7.1 | 13 | 0% | 0% | 0% | 1.17 | 0.00 |
| Glacier + Verdant | Finite 20 | 20 | 96% | 8.5 | 15 | 0% | 0% | 0% | 1.91 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit | 15 | 98% | 7.2 | 13 | 0% | 0% | 0% | 7.06 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit 20 | 20 | 98% | 7.5 | 11 | 0% | 0% | 0% | 5.87 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 16 | 15 | 96% | 7.5 | 14 | 0% | 0% | 0% | 7.22 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 20 | 20 | 100% | 7.4 | 11 | 0% | 0% | 0% | 5.79 | 0.00 |

### Thornlings, level 1

| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |
|---|---|---|---|---|---|---|---|---|---|---|
| Ember | Limit | 7 | 74% | 7.6 | 11 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Limit 20 | 9 | 55% | 7.5 | 12 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 16 | 7 | 5% | 7.2 | 8 | 48% | 28% | 0% | 0.00 | 0.00 |
| Ember | Finite 20 | 9 | 38% | 7.1 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit | 7 | 62% | 8.8 | 12 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit 20 | 9 | 47% | 8.6 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 16 | 7 | 0% | 7.2 | 8 | 54% | 38% | 0% | 0.00 | 0.00 |
| Glacier | Finite 20 | 9 | 0% | 7.9 | 10 | 32% | 20% | 0% | 0.00 | 0.00 |
| Tempest | Limit | 7 | 66% | 6.9 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit 20 | 8 | 58% | 7.9 | 12 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 16 | 7 | 10% | 6.7 | 8 | 32% | 12% | 0% | 0.00 | 0.00 |
| Tempest | Finite 20 | 8 | 10% | 7.2 | 9 | 27% | 14% | 0% | 0.00 | 0.00 |
| Verdant | Limit | 7 | 87% | 8.8 | 12 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit 20 | 9 | 70% | 9.4 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 16 | 7 | 0% | 7.6 | 8 | 66% | 50% | 0% | 0.00 | 0.00 |
| Verdant | Finite 20 | 9 | 14% | 8.3 | 10 | 22% | 15% | 0% | 0.00 | 0.00 |
| Zephyr | Limit | 7 | 78% | 8.1 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit 20 | 9 | 34% | 7.9 | 11 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 16 | 7 | 0% | 7.7 | 8 | 79% | 48% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 20 | 9 | 0% | 7.8 | 10 | 24% | 16% | 0% | 0.00 | 0.00 |
| Ember + Glacier | Limit | 7 | 100% | 8.6 | 15 | 0% | 0% | 0% | 2.88 | 0.00 |
| Ember + Glacier | Limit 20 | 9 | 98% | 9.2 | 16 | 0% | 0% | 0% | 2.29 | 0.00 |
| Ember + Glacier | Finite 16 | 7 | 0% | 8.0 | 8 | 100% | 100% | 0% | 1.61 | 0.00 |
| Ember + Glacier | Finite 20 | 9 | 1% | 10.0 | 10 | 97% | 96% | 0% | 1.51 | 0.00 |
| Tempest + Verdant | Limit | 7 | 100% | 9.5 | 14 | 0% | 0% | 0% | 2.25 | 0.00 |
| Tempest + Verdant | Limit 20 | 8 | 99% | 10.6 | 16 | 0% | 0% | 0% | 3.48 | 0.00 |
| Tempest + Verdant | Finite 16 | 7 | 0% | 8.0 | 8 | 100% | 98% | 0% | 1.00 | 0.00 |
| Tempest + Verdant | Finite 20 | 8 | 0% | 9.9 | 10 | 100% | 96% | 0% | 1.98 | 0.00 |
| Glacier + Verdant | Limit | 7 | 100% | 8.6 | 11 | 0% | 0% | 0% | 2.60 | 0.00 |
| Glacier + Verdant | Limit 20 | 9 | 98% | 10.3 | 18 | 0% | 0% | 0% | 3.61 | 0.00 |
| Glacier + Verdant | Finite 16 | 7 | 0% | 8.0 | 8 | 100% | 100% | 0% | 2.00 | 0.00 |
| Glacier + Verdant | Finite 20 | 9 | 0% | 10.0 | 10 | 100% | 100% | 0% | 2.96 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit | 7 | 100% | 10.0 | 14 | 0% | 0% | 0% | 6.83 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit 20 | 9 | 100% | 10.6 | 15 | 0% | 0% | 0% | 7.25 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 16 | 7 | 0% | 8.0 | 8 | 100% | 100% | 0% | 3.98 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 20 | 9 | 0% | 10.0 | 10 | 100% | 100% | 0% | 5.14 | 0.00 |

### Thornlings, level 5

| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |
|---|---|---|---|---|---|---|---|---|---|---|
| Ember | Limit | 15 | 88% | 6.4 | 11 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Limit 20 | 20 | 85% | 6.1 | 11 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 16 | 15 | 94% | 6.4 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 20 | 20 | 85% | 6.1 | 11 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit | 15 | 84% | 7.8 | 12 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit 20 | 20 | 82% | 7.9 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 16 | 15 | 82% | 8.0 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 20 | 20 | 83% | 7.8 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit | 15 | 91% | 5.0 | 8 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit 20 | 20 | 76% | 5.2 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 16 | 15 | 91% | 5.0 | 8 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 20 | 20 | 76% | 5.2 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit | 15 | 73% | 9.7 | 20 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit 20 | 20 | 50% | 9.5 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 16 | 15 | 75% | 10.3 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 20 | 20 | 51% | 10.1 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit | 15 | 82% | 7.0 | 11 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit 20 | 20 | 78% | 6.8 | 12 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 16 | 15 | 82% | 7.0 | 11 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 20 | 20 | 78% | 6.8 | 12 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember + Glacier | Limit | 15 | 100% | 5.9 | 11 | 0% | 0% | 0% | 1.50 | 0.00 |
| Ember + Glacier | Limit 20 | 20 | 98% | 6.2 | 19 | 0% | 0% | 0% | 1.42 | 0.00 |
| Ember + Glacier | Finite 16 | 15 | 100% | 6.0 | 12 | 0% | 0% | 0% | 1.59 | 0.00 |
| Ember + Glacier | Finite 20 | 20 | 99% | 6.0 | 12 | 0% | 0% | 0% | 1.46 | 0.00 |
| Tempest + Verdant | Limit | 15 | 98% | 7.3 | 18 | 0% | 0% | 0% | 0.13 | 0.00 |
| Tempest + Verdant | Limit 20 | 20 | 95% | 8.3 | 18 | 0% | 0% | 0% | 0.20 | 0.00 |
| Tempest + Verdant | Finite 16 | 15 | 98% | 6.8 | 13 | 0% | 0% | 0% | 0.14 | 0.00 |
| Tempest + Verdant | Finite 20 | 20 | 92% | 9.0 | 22 | 0% | 0% | 0% | 0.20 | 0.00 |
| Glacier + Verdant | Limit | 15 | 98% | 8.9 | 15 | 0% | 0% | 0% | 1.00 | 0.00 |
| Glacier + Verdant | Limit 20 | 20 | 96% | 9.5 | 19 | 0% | 0% | 0% | 1.78 | 0.00 |
| Glacier + Verdant | Finite 16 | 15 | 98% | 9.2 | 18 | 0% | 0% | 0% | 1.33 | 0.00 |
| Glacier + Verdant | Finite 20 | 20 | 97% | 10.0 | 20 | 0% | 0% | 0% | 1.88 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit | 15 | 100% | 6.6 | 13 | 0% | 0% | 0% | 7.58 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit 20 | 20 | 100% | 6.7 | 13 | 0% | 0% | 0% | 8.15 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 16 | 15 | 100% | 6.5 | 10 | 0% | 0% | 0% | 7.79 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 20 | 20 | 100% | 6.3 | 12 | 0% | 0% | 0% | 8.05 | 0.00 |

### Thornlings, level 10

| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |
|---|---|---|---|---|---|---|---|---|---|---|
| Ember | Limit | 15 | 92% | 6.4 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Limit 20 | 20 | 82% | 7.6 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 16 | 15 | 94% | 6.5 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 20 | 20 | 84% | 7.4 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit | 15 | 88% | 7.9 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit 20 | 20 | 69% | 8.1 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 16 | 15 | 92% | 8.1 | 12 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 20 | 20 | 84% | 8.6 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit | 15 | 94% | 5.0 | 8 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit 20 | 20 | 79% | 5.4 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 16 | 15 | 94% | 5.0 | 8 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 20 | 20 | 79% | 5.4 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit | 15 | 74% | 10.5 | 19 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit 20 | 20 | 60% | 10.2 | 19 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 16 | 15 | 81% | 10.6 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 20 | 20 | 73% | 10.5 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit | 15 | 89% | 7.2 | 11 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit 20 | 20 | 90% | 7.2 | 11 | 0% | 0% | 0% | 0.07 | 0.00 |
| Zephyr | Finite 16 | 15 | 89% | 7.2 | 11 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 20 | 20 | 89% | 7.2 | 10 | 0% | 0% | 0% | 0.09 | 0.00 |
| Ember + Glacier | Limit | 15 | 99% | 5.9 | 11 | 0% | 0% | 0% | 1.54 | 0.00 |
| Ember + Glacier | Limit 20 | 20 | 96% | 7.5 | 15 | 0% | 0% | 0% | 1.43 | 0.00 |
| Ember + Glacier | Finite 16 | 15 | 100% | 6.1 | 10 | 0% | 0% | 0% | 1.63 | 0.00 |
| Ember + Glacier | Finite 20 | 20 | 99% | 7.3 | 16 | 0% | 0% | 0% | 1.48 | 0.00 |
| Tempest + Verdant | Limit | 15 | 99% | 7.1 | 15 | 0% | 0% | 0% | 0.10 | 0.00 |
| Tempest + Verdant | Limit 20 | 20 | 96% | 8.4 | 15 | 0% | 0% | 0% | 0.23 | 0.00 |
| Tempest + Verdant | Finite 16 | 15 | 100% | 7.0 | 11 | 0% | 0% | 0% | 0.12 | 0.00 |
| Tempest + Verdant | Finite 20 | 20 | 98% | 8.3 | 18 | 0% | 0% | 0% | 0.30 | 0.00 |
| Glacier + Verdant | Limit | 15 | 98% | 9.0 | 17 | 0% | 0% | 0% | 1.13 | 0.00 |
| Glacier + Verdant | Limit 20 | 20 | 94% | 11.9 | 20 | 0% | 0% | 2% | 2.62 | 0.00 |
| Glacier + Verdant | Finite 16 | 15 | 100% | 9.0 | 15 | 0% | 0% | 0% | 1.14 | 0.00 |
| Glacier + Verdant | Finite 20 | 20 | 100% | 10.8 | 19 | 0% | 0% | 0% | 2.44 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit | 15 | 100% | 6.5 | 11 | 0% | 0% | 0% | 7.38 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit 20 | 20 | 100% | 8.2 | 15 | 0% | 0% | 0% | 6.89 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 16 | 15 | 100% | 6.5 | 11 | 0% | 0% | 0% | 7.60 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 20 | 20 | 100% | 7.4 | 12 | 0% | 0% | 0% | 6.75 | 0.00 |

### Hollow Sentinel boss, level 1

| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |
|---|---|---|---|---|---|---|---|---|---|---|
| Ember | Limit | 7 | 14% | 7.5 | 11 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Limit 20 | 9 | 14% | 7.9 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 16 | 7 | 0% | 6.8 | 8 | 38% | 19% | 0% | 0.00 | 0.00 |
| Ember | Finite 20 | 9 | 0% | 7.6 | 10 | 8% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit | 7 | 4% | 7.3 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit 20 | 9 | 2% | 7.7 | 11 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 16 | 7 | 0% | 6.7 | 8 | 15% | 4% | 0% | 0.00 | 0.00 |
| Glacier | Finite 20 | 9 | 0% | 7.3 | 10 | 3% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit | 7 | 24% | 6.5 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit 20 | 8 | 8% | 7.3 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 16 | 7 | 0% | 6.2 | 8 | 4% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 20 | 8 | 0% | 6.8 | 9 | 6% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit | 7 | 13% | 8.4 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit 20 | 9 | 12% | 9.6 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 16 | 7 | 0% | 7.1 | 8 | 38% | 10% | 0% | 0.00 | 0.00 |
| Verdant | Finite 20 | 9 | 0% | 8.1 | 10 | 17% | 1% | 0% | 0.00 | 0.00 |
| Zephyr | Limit | 7 | 19% | 7.0 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit 20 | 9 | 0% | 7.4 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 16 | 7 | 0% | 7.4 | 8 | 60% | 6% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 20 | 9 | 0% | 7.5 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember + Glacier | Limit | 7 | 56% | 6.4 | 10 | 0% | 0% | 0% | 1.71 | 0.00 |
| Ember + Glacier | Limit 20 | 9 | 34% | 6.8 | 10 | 0% | 0% | 0% | 1.41 | 0.00 |
| Ember + Glacier | Finite 16 | 7 | 38% | 6.3 | 8 | 5% | 0% | 0% | 1.74 | 0.00 |
| Ember + Glacier | Finite 20 | 9 | 32% | 6.6 | 9 | 0% | 0% | 0% | 1.54 | 0.00 |
| Tempest + Verdant | Limit | 7 | 58% | 6.5 | 10 | 0% | 0% | 0% | 1.29 | 0.00 |
| Tempest + Verdant | Limit 20 | 8 | 47% | 7.4 | 11 | 0% | 0% | 0% | 2.21 | 0.00 |
| Tempest + Verdant | Finite 16 | 7 | 28% | 6.3 | 8 | 8% | 0% | 0% | 0.89 | 0.00 |
| Tempest + Verdant | Finite 20 | 8 | 28% | 7.1 | 10 | 4% | 0% | 0% | 1.57 | 0.00 |
| Glacier + Verdant | Limit | 7 | 75% | 7.1 | 11 | 0% | 0% | 0% | 2.40 | 0.00 |
| Glacier + Verdant | Limit 20 | 9 | 55% | 8.3 | 13 | 0% | 0% | 0% | 3.05 | 0.00 |
| Glacier + Verdant | Finite 16 | 7 | 21% | 7.0 | 8 | 28% | 8% | 0% | 1.80 | 0.00 |
| Glacier + Verdant | Finite 20 | 9 | 21% | 7.7 | 9 | 0% | 0% | 0% | 2.38 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit | 7 | 60% | 8.6 | 13 | 0% | 0% | 0% | 5.75 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit 20 | 9 | 41% | 8.7 | 12 | 0% | 0% | 0% | 5.39 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 16 | 7 | 14% | 7.5 | 8 | 54% | 18% | 0% | 3.50 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 20 | 9 | 32% | 8.1 | 10 | 6% | 0% | 0% | 4.42 | 0.00 |

### Hollow Sentinel boss, level 5

| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |
|---|---|---|---|---|---|---|---|---|---|---|
| Ember | Limit | 15 | 26% | 8.9 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Limit 20 | 20 | 25% | 8.5 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 16 | 15 | 30% | 9.0 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 20 | 20 | 26% | 8.5 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit | 15 | 30% | 9.3 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit 20 | 20 | 26% | 9.9 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 16 | 15 | 30% | 9.4 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 20 | 20 | 26% | 10.1 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit | 15 | 51% | 6.4 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit 20 | 20 | 47% | 6.2 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 16 | 15 | 51% | 6.4 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 20 | 20 | 47% | 6.2 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit | 15 | 17% | 11.1 | 20 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit 20 | 20 | 8% | 10.2 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 16 | 15 | 12% | 10.9 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 20 | 20 | 4% | 10.1 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit | 15 | 18% | 9.2 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit 20 | 20 | 17% | 9.3 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 16 | 15 | 12% | 9.3 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 20 | 20 | 18% | 9.4 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember + Glacier | Limit | 15 | 80% | 7.0 | 13 | 0% | 0% | 0% | 1.98 | 0.00 |
| Ember + Glacier | Limit 20 | 20 | 71% | 7.3 | 13 | 0% | 0% | 0% | 1.84 | 0.00 |
| Ember + Glacier | Finite 16 | 15 | 82% | 6.9 | 11 | 0% | 0% | 0% | 2.00 | 0.00 |
| Ember + Glacier | Finite 20 | 20 | 80% | 7.3 | 14 | 0% | 0% | 0% | 1.85 | 0.00 |
| Tempest + Verdant | Limit | 15 | 64% | 6.1 | 10 | 0% | 0% | 0% | 0.12 | 0.00 |
| Tempest + Verdant | Limit 20 | 20 | 52% | 6.3 | 10 | 0% | 0% | 0% | 0.12 | 0.00 |
| Tempest + Verdant | Finite 16 | 15 | 64% | 6.4 | 11 | 0% | 0% | 0% | 0.12 | 0.00 |
| Tempest + Verdant | Finite 20 | 20 | 48% | 6.3 | 10 | 0% | 0% | 0% | 0.14 | 0.00 |
| Glacier + Verdant | Limit | 15 | 77% | 8.2 | 13 | 0% | 0% | 0% | 1.14 | 0.00 |
| Glacier + Verdant | Limit 20 | 20 | 68% | 8.4 | 17 | 0% | 0% | 0% | 1.58 | 0.00 |
| Glacier + Verdant | Finite 16 | 15 | 76% | 8.2 | 13 | 0% | 0% | 0% | 1.26 | 0.00 |
| Glacier + Verdant | Finite 20 | 20 | 68% | 8.9 | 16 | 0% | 0% | 0% | 1.53 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit | 15 | 88% | 8.0 | 13 | 0% | 0% | 0% | 7.12 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit 20 | 20 | 87% | 8.4 | 16 | 0% | 0% | 0% | 7.28 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 16 | 15 | 88% | 8.2 | 15 | 0% | 0% | 0% | 6.83 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 20 | 20 | 84% | 8.5 | 16 | 0% | 0% | 0% | 7.40 | 0.00 |

### Hollow Sentinel boss, level 10

| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |
|---|---|---|---|---|---|---|---|---|---|---|
| Ember | Limit | 15 | 45% | 9.4 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Limit 20 | 20 | 30% | 10.4 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 16 | 15 | 40% | 9.2 | 13 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 20 | 20 | 27% | 10.4 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit | 15 | 39% | 9.9 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit 20 | 20 | 11% | 9.8 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 16 | 15 | 38% | 9.9 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 20 | 20 | 42% | 11.1 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit | 15 | 59% | 6.6 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit 20 | 20 | 56% | 6.4 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 16 | 15 | 59% | 6.6 | 10 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 20 | 20 | 56% | 6.4 | 9 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit | 15 | 20% | 11.5 | 20 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit 20 | 20 | 14% | 11.2 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 16 | 15 | 14% | 11.8 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 20 | 20 | 15% | 11.6 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit | 15 | 26% | 9.8 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit 20 | 20 | 78% | 7.6 | 12 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 16 | 15 | 17% | 9.8 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 20 | 20 | 80% | 7.7 | 12 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember + Glacier | Limit | 15 | 82% | 6.9 | 13 | 0% | 0% | 0% | 2.04 | 0.00 |
| Ember + Glacier | Limit 20 | 20 | 62% | 8.1 | 15 | 0% | 0% | 0% | 1.60 | 0.00 |
| Ember + Glacier | Finite 16 | 15 | 90% | 6.9 | 11 | 0% | 0% | 0% | 2.10 | 0.00 |
| Ember + Glacier | Finite 20 | 20 | 69% | 7.9 | 16 | 0% | 0% | 0% | 1.66 | 0.00 |
| Tempest + Verdant | Limit | 15 | 68% | 6.5 | 11 | 0% | 0% | 0% | 0.07 | 0.00 |
| Tempest + Verdant | Limit 20 | 20 | 61% | 7.0 | 11 | 0% | 0% | 0% | 0.17 | 0.00 |
| Tempest + Verdant | Finite 16 | 15 | 74% | 6.5 | 13 | 0% | 0% | 0% | 0.14 | 0.00 |
| Tempest + Verdant | Finite 20 | 20 | 65% | 7.0 | 13 | 0% | 0% | 0% | 0.18 | 0.00 |
| Glacier + Verdant | Limit | 15 | 80% | 8.1 | 13 | 0% | 0% | 0% | 1.02 | 0.00 |
| Glacier + Verdant | Limit 20 | 20 | 70% | 9.9 | 18 | 0% | 0% | 0% | 2.21 | 0.00 |
| Glacier + Verdant | Finite 16 | 15 | 82% | 8.3 | 13 | 0% | 0% | 0% | 1.17 | 0.00 |
| Glacier + Verdant | Finite 20 | 20 | 76% | 9.7 | 15 | 0% | 0% | 0% | 2.19 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit | 15 | 94% | 7.6 | 12 | 0% | 0% | 0% | 6.87 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit 20 | 20 | 92% | 8.1 | 13 | 0% | 0% | 0% | 5.94 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 16 | 15 | 90% | 7.8 | 13 | 0% | 0% | 0% | 6.90 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 20 | 20 | 94% | 8.0 | 13 | 0% | 0% | 0% | 5.97 | 0.00 |

### Stormbound Colossus, level 1

| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |
|---|---|---|---|---|---|---|---|---|---|---|
| Ember | Limit | 7 | 86% | 12.2 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Limit 20 | 9 | 88% | 12.4 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 16 | 7 | 0% | 8.5 | 9 | 100% | 100% | 0% | 0.00 | 0.00 |
| Ember | Finite 20 | 9 | 0% | 10.5 | 11 | 99% | 92% | 0% | 0.00 | 0.00 |
| Glacier | Limit | 7 | 83% | 12.3 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit 20 | 9 | 57% | 13.9 | 19 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Finite 16 | 7 | 0% | 8.5 | 9 | 100% | 99% | 0% | 0.00 | 0.00 |
| Glacier | Finite 20 | 9 | 0% | 10.6 | 11 | 98% | 89% | 0% | 0.00 | 0.00 |
| Tempest | Limit | 7 | 76% | 11.6 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit 20 | 8 | 60% | 13.2 | 19 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 16 | 7 | 0% | 8.6 | 9 | 99% | 85% | 0% | 0.00 | 0.00 |
| Tempest | Finite 20 | 8 | 0% | 9.6 | 10 | 99% | 94% | 0% | 0.00 | 0.00 |
| Verdant | Limit | 7 | 100% | 13.5 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit 20 | 9 | 100% | 15.8 | 20 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Finite 16 | 7 | 0% | 8.6 | 9 | 100% | 100% | 0% | 0.00 | 0.00 |
| Verdant | Finite 20 | 9 | 0% | 10.6 | 11 | 100% | 98% | 0% | 0.00 | 0.00 |
| Zephyr | Limit | 7 | 84% | 11.5 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Limit 20 | 9 | 60% | 14.6 | 18 | 0% | 0% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 16 | 7 | 0% | 8.6 | 9 | 100% | 100% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 20 | 9 | 0% | 10.6 | 11 | 100% | 94% | 0% | 0.00 | 0.00 |
| Ember + Glacier | Limit | 7 | 90% | 8.5 | 14 | 0% | 0% | 0% | 2.63 | 0.00 |
| Ember + Glacier | Limit 20 | 9 | 79% | 9.5 | 15 | 0% | 0% | 0% | 2.38 | 0.00 |
| Ember + Glacier | Finite 16 | 7 | 0% | 8.9 | 10 | 100% | 98% | 0% | 1.55 | 0.00 |
| Ember + Glacier | Finite 20 | 9 | 3% | 10.5 | 12 | 94% | 80% | 0% | 1.61 | 0.00 |
| Tempest + Verdant | Limit | 7 | 96% | 9.1 | 15 | 0% | 0% | 0% | 1.72 | 0.00 |
| Tempest + Verdant | Limit 20 | 8 | 85% | 10.6 | 17 | 0% | 0% | 0% | 2.88 | 0.00 |
| Tempest + Verdant | Finite 16 | 7 | 0% | 8.9 | 10 | 100% | 99% | 0% | 0.96 | 0.00 |
| Tempest + Verdant | Finite 20 | 8 | 0% | 10.6 | 12 | 98% | 88% | 0% | 1.91 | 0.00 |
| Glacier + Verdant | Limit | 7 | 96% | 9.4 | 19 | 0% | 0% | 0% | 2.56 | 0.00 |
| Glacier + Verdant | Limit 20 | 9 | 88% | 10.9 | 16 | 0% | 0% | 0% | 3.21 | 0.00 |
| Glacier + Verdant | Finite 16 | 7 | 0% | 9.1 | 10 | 100% | 99% | 0% | 1.90 | 0.00 |
| Glacier + Verdant | Finite 20 | 9 | 0% | 11.0 | 12 | 97% | 88% | 0% | 2.61 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit | 7 | 86% | 8.9 | 15 | 0% | 0% | 0% | 5.06 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit 20 | 9 | 76% | 10.3 | 16 | 0% | 0% | 0% | 5.72 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 16 | 7 | 0% | 8.8 | 11 | 100% | 98% | 0% | 3.56 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 20 | 9 | 2% | 10.7 | 12 | 98% | 78% | 0% | 4.44 | 0.00 |

### Stormbound Colossus, level 5

| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |
|---|---|---|---|---|---|---|---|---|---|---|
| Ember | Limit | 15 | 87% | 15.6 | 20 | 0% | 0% | 1% | 0.00 | 0.00 |
| Ember | Limit 20 | 20 | 76% | 14.1 | 19 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember | Finite 16 | 15 | 16% | 16.3 | 19 | 62% | 52% | 0% | 0.00 | 0.00 |
| Ember | Finite 20 | 20 | 76% | 14.1 | 19 | 0% | 0% | 0% | 0.00 | 0.00 |
| Glacier | Limit | 15 | 62% | 16.4 | 20 | 0% | 0% | 12% | 0.00 | 0.00 |
| Glacier | Limit 20 | 20 | 40% | 17.7 | 20 | 0% | 0% | 32% | 0.00 | 0.00 |
| Glacier | Finite 16 | 15 | 4% | 16.4 | 19 | 93% | 93% | 0% | 0.00 | 0.00 |
| Glacier | Finite 20 | 20 | 74% | 16.8 | 24 | 18% | 18% | 0% | 0.00 | 0.00 |
| Tempest | Limit | 15 | 71% | 10.4 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit 20 | 20 | 64% | 10.2 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 16 | 15 | 72% | 10.3 | 14 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 20 | 20 | 64% | 10.2 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit | 15 | 50% | 18.9 | 20 | 0% | 0% | 50% | 0.00 | 0.00 |
| Verdant | Limit 20 | 20 | 42% | 18.6 | 20 | 0% | 0% | 56% | 0.00 | 0.00 |
| Verdant | Finite 16 | 15 | 10% | 17.6 | 18 | 90% | 90% | 0% | 0.00 | 0.00 |
| Verdant | Finite 20 | 20 | 80% | 18.1 | 23 | 19% | 18% | 0% | 0.00 | 0.00 |
| Zephyr | Limit | 15 | 63% | 17.5 | 20 | 0% | 0% | 14% | 0.00 | 0.00 |
| Zephyr | Limit 20 | 20 | 25% | 17.7 | 20 | 0% | 0% | 32% | 0.00 | 0.00 |
| Zephyr | Finite 16 | 15 | 0% | 16.3 | 18 | 72% | 48% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 20 | 20 | 14% | 18.4 | 23 | 22% | 16% | 0% | 0.00 | 0.00 |
| Ember + Glacier | Limit | 15 | 85% | 9.7 | 17 | 0% | 0% | 0% | 2.81 | 0.00 |
| Ember + Glacier | Limit 20 | 20 | 86% | 10.1 | 20 | 0% | 0% | 0% | 2.70 | 0.00 |
| Ember + Glacier | Finite 16 | 15 | 91% | 9.2 | 18 | 3% | 2% | 0% | 2.96 | 0.00 |
| Ember + Glacier | Finite 20 | 20 | 94% | 9.9 | 23 | 2% | 0% | 0% | 2.87 | 0.00 |
| Tempest + Verdant | Limit | 15 | 84% | 9.4 | 19 | 0% | 0% | 0% | 0.18 | 0.00 |
| Tempest + Verdant | Limit 20 | 20 | 86% | 9.6 | 20 | 0% | 0% | 0% | 0.17 | 0.00 |
| Tempest + Verdant | Finite 16 | 15 | 88% | 10.1 | 18 | 0% | 0% | 0% | 0.27 | 0.00 |
| Tempest + Verdant | Finite 20 | 20 | 85% | 9.9 | 21 | 0% | 0% | 0% | 0.18 | 0.00 |
| Glacier + Verdant | Limit | 15 | 88% | 11.4 | 20 | 0% | 0% | 0% | 1.19 | 0.00 |
| Glacier + Verdant | Limit 20 | 20 | 78% | 12.2 | 20 | 0% | 0% | 4% | 1.52 | 0.00 |
| Glacier + Verdant | Finite 16 | 15 | 93% | 11.5 | 18 | 5% | 4% | 0% | 1.53 | 0.00 |
| Glacier + Verdant | Finite 20 | 20 | 92% | 12.0 | 23 | 2% | 1% | 0% | 1.47 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit | 15 | 89% | 10.1 | 17 | 0% | 0% | 0% | 7.44 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit 20 | 20 | 85% | 11.0 | 20 | 0% | 0% | 2% | 8.23 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 16 | 15 | 87% | 10.6 | 18 | 7% | 5% | 0% | 7.80 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 20 | 20 | 90% | 10.7 | 23 | 0% | 0% | 0% | 8.38 | 0.00 |

### Stormbound Colossus, level 10

| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |
|---|---|---|---|---|---|---|---|---|---|---|
| Ember | Limit | 15 | 86% | 15.9 | 20 | 0% | 0% | 2% | 0.00 | 0.00 |
| Ember | Limit 20 | 20 | 38% | 18.7 | 20 | 0% | 0% | 54% | 0.00 | 0.00 |
| Ember | Finite 16 | 15 | 16% | 16.5 | 19 | 68% | 62% | 0% | 0.00 | 0.00 |
| Ember | Finite 20 | 20 | 56% | 19.4 | 25 | 40% | 39% | 0% | 0.00 | 0.00 |
| Glacier | Limit | 15 | 65% | 17.3 | 20 | 0% | 0% | 20% | 0.00 | 0.00 |
| Glacier | Limit 20 | 20 | 4% | 17.4 | 20 | 0% | 0% | 33% | 0.00 | 0.00 |
| Glacier | Finite 16 | 15 | 6% | 16.4 | 19 | 92% | 92% | 0% | 0.00 | 0.00 |
| Glacier | Finite 20 | 20 | 41% | 19.7 | 23 | 61% | 58% | 0% | 0.00 | 0.00 |
| Tempest | Limit | 15 | 80% | 10.6 | 16 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Limit 20 | 20 | 74% | 10.6 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 16 | 15 | 82% | 10.7 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Tempest | Finite 20 | 20 | 74% | 10.6 | 15 | 0% | 0% | 0% | 0.00 | 0.00 |
| Verdant | Limit | 15 | 34% | 19.2 | 20 | 0% | 0% | 65% | 0.00 | 0.00 |
| Verdant | Limit 20 | 20 | 2% | 19.9 | 20 | 0% | 0% | 96% | 0.00 | 0.00 |
| Verdant | Finite 16 | 15 | 8% | 17.5 | 18 | 92% | 92% | 0% | 0.00 | 0.00 |
| Verdant | Finite 20 | 20 | 9% | 19.4 | 22 | 90% | 90% | 0% | 0.00 | 0.00 |
| Zephyr | Limit | 15 | 66% | 17.6 | 20 | 0% | 0% | 17% | 0.00 | 0.00 |
| Zephyr | Limit 20 | 20 | 87% | 12.0 | 20 | 0% | 0% | 3% | 0.00 | 0.00 |
| Zephyr | Finite 16 | 15 | 0% | 16.5 | 18 | 80% | 58% | 0% | 0.00 | 0.00 |
| Zephyr | Finite 20 | 20 | 99% | 11.3 | 17 | 0% | 0% | 0% | 0.00 | 0.00 |
| Ember + Glacier | Limit | 15 | 93% | 9.5 | 18 | 0% | 0% | 0% | 2.87 | 0.00 |
| Ember + Glacier | Limit 20 | 20 | 58% | 13.3 | 20 | 0% | 0% | 5% | 2.02 | 0.00 |
| Ember + Glacier | Finite 16 | 15 | 94% | 9.2 | 18 | 4% | 4% | 0% | 2.95 | 0.00 |
| Ember + Glacier | Finite 20 | 20 | 88% | 11.5 | 22 | 2% | 2% | 0% | 2.32 | 0.00 |
| Tempest + Verdant | Limit | 15 | 90% | 9.5 | 18 | 0% | 0% | 0% | 0.23 | 0.00 |
| Tempest + Verdant | Limit 20 | 20 | 92% | 10.5 | 19 | 0% | 0% | 0% | 0.23 | 0.00 |
| Tempest + Verdant | Finite 16 | 15 | 96% | 9.3 | 17 | 0% | 0% | 0% | 0.25 | 0.00 |
| Tempest + Verdant | Finite 20 | 20 | 92% | 9.8 | 18 | 0% | 0% | 0% | 0.26 | 0.00 |
| Glacier + Verdant | Limit | 15 | 92% | 11.4 | 20 | 0% | 0% | 0% | 1.10 | 0.00 |
| Glacier + Verdant | Limit 20 | 20 | 57% | 16.2 | 20 | 0% | 0% | 25% | 3.23 | 0.00 |
| Glacier + Verdant | Finite 16 | 15 | 92% | 11.2 | 18 | 5% | 4% | 0% | 1.34 | 0.00 |
| Glacier + Verdant | Finite 20 | 20 | 96% | 13.4 | 22 | 3% | 3% | 0% | 2.83 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit | 15 | 94% | 10.0 | 19 | 0% | 0% | 0% | 7.36 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Limit 20 | 20 | 90% | 10.5 | 20 | 0% | 0% | 1% | 7.00 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 16 | 15 | 92% | 10.1 | 19 | 4% | 3% | 0% | 7.48 | 0.00 |
| Ember + Glacier + Verdant + Zephyr | Finite 20 | 20 | 97% | 9.6 | 21 | 0% | 0% | 0% | 6.94 | 0.00 |
