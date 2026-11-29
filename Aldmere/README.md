# Aldmere reference

Aldmere is a Roblox place (placeId 95295199570054, universe 10778922699): a medieval army sandbox in the Mount & Blade genre,
set in an original world. Studio is the source of truth. This folder holds design decisions and UI references.

- `DECISIONS.md`: the locked design decisions (modes, combat rules, platforms, monetization)
- `WORLD.md`: the world and cultures: the continent, the six cultures and seven kingdoms, the low-fantasy layer, minor powers
- `TROOPS.md`: the six culture troop trees (5 tiers plus a noble line, 83 troops) and the new gear they need
- `ui-references/`: the user's UI reference sets. Each folder has the images plus a `SPEC.md` (flow, fields, open questions).
  The references are for function and layout only. The visuals, names and emblems must be original.
  - `01-main-menu-flow/`: main menu, saved games, loading, intro animatic, culture pick, sandbox start, advanced
    start options, custom battle
  - `02-character-creator/`: culture, appearance, 4 backstory steps, age, banner, clan name, review, difficulty
  - `03-world-map/`: campaign map camera, settlement and party labels, bottom HUD (menu bar, time control, status)
  - `04-inventory-equipment/`: three-column inventory/trade screen with an equipment doll (trade image in 06 covers this layout)
  - `05-party-troops/`: party screen with troops/prisoners, dismiss/garrison side, troop preview, upgrades
  - `06-settlement-recruit-trade/`: village menu with notables, recruitment modal, trade screen (merchant mode of 04)
  - `07-encounter-battle-hud/`: encounter dialogue and menu, deployment, battle HUD, Ctrl tactical overlay
  - `08-npc-dialogue/`: lord and notable dialogue trees, barter screen, prisoner talk, quest offers, quest markers
  - `09-kingdom/`: kingdom screen (K): clans, fiefs, policies, armies, diplomacy, influence-cost proposals
  - `10-quest-log/`: quest log (J): active/old quests, journal, objective progress (image still to be resent)
  - `11-clan/`: clan screen (L): members tab with family, companions, traits, skills, clan tier (image still to be resent)
  - `12-encyclopedia/`: encyclopedia (N): home cards, filtered category lists, tooltips, search, breadcrumb
- `sessions/`: dated notes on what was built and what's still open
- `scripts/`: snapshot of every game script (Studio stays the source of truth)
- `ARCHITECTURE.md`: how the combat code fits together and how to test it

## UI references still to receive
The user is sending the remaining sets out of order. Still outstanding:
- Battle order menu, kill feed, battle results (the HUD itself is done)
- Mobile battle controls layout
- Town and castle menus (tavern, arena, lord's hall, etc.); the village menu is done
- Encyclopedia full entry pages, character screen, clan Parties/Fiefs/Other tabs
- Colors / fonts / icon style
- Plus whatever else the user numbers in their own list (they mentioned "12 more")
