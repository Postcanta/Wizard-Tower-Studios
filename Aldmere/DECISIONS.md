---
name: aldmere-design-decisions
description: "Locked design decisions for \"Aldmere\" (Roblox place 95295199570054), a medieval sandbox/army game in the Bannerlord genre"
metadata:
  node_type: memory
  type: project
  originSessionId: 18d5d024-ef3e-4630-ae04-aab5d1ed92b7
  modified: 2026-11-26T07:17:50.984Z
---

Aldmere = Roblox place 95295199570054 (universe 10778922699). It was an empty baseplate on 2026-11-26. It is NOT Project Baseline.
Goal: a medieval army-sandbox game in the Mount & Blade genre, with an ORIGINAL world (no Bannerlord names, factions or UI look).

Decisions (2026-11-26):
- Modes: solo campaign, paid shared campaign (game pass unlock), online competitive (TDM/skirmish, captain battles, siege attack/defend, ranked duels), sandbox, battles-only.
- Build order: combat first (polish), then the rest layered on.
- Battle size ~200 NPCs (needs LOD and simplified distant soldiers).
- Platforms: PC + mobile + console.
- Art: classic Roblox blocky. I build/generate the assets.
- Character: a custom character creator by default. Using your own Roblox avatar costs 50 Robux.
- Saves: slots plus an optional ironman mode.
- Monetization: shared-campaign game pass, cosmetics, solo-only convenience passes, future world-map expansions.
- Combat: manual 4-direction melee (with an auto-block assist), third-person camera with a first-person toggle, sparks and no blood, friendly fire ALWAYS on.
- World: Claude invents the cultures and kingdoms; the user approves them.

**Why:** the user answered these explicitly, so don't re-ask them.
**How to apply:** read this before any Aldmere work. See [[aldmere-ui-references]] once the UI references arrive.

## Decisions added 2026-11-26 (after the UI references)
- **Naval play is IN scope (a must):** ships, naval battles, ports, fleets, naval starts (Fleet Admiral, Merchant Venturer),
  the Personal Vessel modifier, the naval backstory options, the 7th (naval) attribute and skill row, the Ships encyclopedia category,
  and the fleet screen. Everything marked * in the UI specs is now in scope.
- **Character body: R6 blocky.** Note: R6 has no built-in body scaling, so the height/weight/build sliders need custom
  part scaling, or simplified presets. Decide during the character creator build.
- **Shared campaign time:** the server's host controls the time (pause, play, fast).
- **Advanced Start price: 299 Robux.** Assumed to be a one-time game pass (not a per-campaign charge) unless the user says otherwise.
- **Combat feel:** faster paced (snappier swings and movement than the genre usually has).
- **Weapons:** a decent-sized list at launch. Proposed classes:
  - one-handed swords, axes and maces
  - two-handed swords, axes and maces
  - spears, pikes, glaives/polearms
  - lances
  - bows, crossbows
  - javelins, throwing axes, throwing knives
  - shields (round, kite, tower)

  Each class gets several tiers or variants per culture.
- **Horses in stage 1:** couched lances, rearing and horse armor (barding) are all in.
