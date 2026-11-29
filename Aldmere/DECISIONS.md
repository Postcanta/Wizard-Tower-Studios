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

## World and cultures (decided 2026-11-28)
The full proposal is in WORLD.md. The user locked these:
- **Tone:** grounded medieval with low-fantasy hints. No spellcasting and no magic in battle.
- **Six playable cultures**, each a blend of real-world influences: Frankish + Iberian, Byzantine + Persian,
  Norse + Gaelic, Mongol/Turkic + Magyar, Arab/Berber + Mali, Slavic + Welsh/Celtic.
- **Geography:** one continent around an inland sea, with coasts and a few islands.
- **"Aldmere" is the inland sea**, and the game is named after it.
- **Uncanny touches:** ruins of a lost people, omens and relics, rare strange beasts, haunted places (all hints, never proven magic).
- **About 30 towns and castles at launch**, plus about 60 villages.
- **Seven kingdoms:** one per culture, except the Byzantine + Persian empire, split between two rival claimants.
- **Troop trees:** 5 tiers plus a noble line per culture.
- **Minor powers:** mercenary companies, regional bandits, holy orders, ruin-delvers.
- **Names approved:** Maranth (continent), Venthi (lost people), Lorvain, Kerxane (empire), Thessavel and Ashkaros (its two
  thrones), Hvallach, Arvaq, Tazmar, Drevynn.
- **Three invented faiths:** the Lantern Church (Kerxane, Lorvain), the Way of the Star (Tazmar), and the Knowing
  (Hvallach, Drevynn, Arvaq). The Knowing is a play on Gnosticism: a lesser maker (the Shaper), the old gods as its
  jailers, a spark of the Far Light in every person, freedom through hidden knowledge, and the Venthi taught as having
  escaped (never confirmed).
- **Faith is a full system:** the player picks and can change faith, rises in faith ranks, can convert settlements,
  and faith counts in kingdom votes (holy wars included).
- **Holy orders:** Wardens of the Lantern, Watchers of the Star, Barrow-keepers.
- **Faith rank names approved:** Lantern Church: Faithful, Lampbearer, Deacon, Bishop (the Patriarchs are NPCs).
  Way of the Star: Seeker, Reader, Scholar, Sage. The Knowing: Listener, First, Second and Third Circle.
- **Starting wars, as two open alliances:** Thessavel, Lorvain and Arvaq against Ashkaros, Hvallach and Tazmar.
  Drevynn is neutral.
- **Invasion scenario:** an Arvaq great horde from beyond the map's eastern edge.
- **Story:** campaign mode has two storylines (reunite the empire, the Venthi secret) plus rare world events.
  Sandbox mode has no story and no scripted events.
- **Culture bonuses approved** as in WORLD.md ("Culture bonuses"), at about 15% strength (bonuses +10-20%, drawbacks
  −10-15%). Thessavel and Ashkaros each add one small kingdom trait (faster, cheaper ships; cheaper cataphracts).

## Troop trees (decided 2026-11-28)
The trees are in TROOPS.md. The user approved all six as drafted, plus:
- **Standard size:** about 12 per culture plus a mariner branch in every tree, so 13-14 per culture and 83 in all.
- **Noble line:** only from notables at high relation; noble recruits arrive at tier 3.
- **Roles with gaps:** only Arvaq, Kerxane and Tazmar get horse archers; Hvallach's only cavalry is its noble line;
  Lorvain has crossbows and no bow line.
- **2 tier-5 troops per culture** (a regular signature troop plus the noble line's top). Weak lines stop at tier 3.
- **Camels** (Tazmar) scare horses that aren't used to them.
