# UI reference set 12: Encyclopedia (hotkey N)

The user supplied these screenshots on 2026-11-26. They are Bannerlord screenshots, used as references for **function and layout only**.
All entries, names, cultures and art in Aldmere are original. Opened with **N**. Any linked name elsewhere in the UI
(blue text in menus, dialogue, quest journals, and the kingdom and clan screens) also opens the encyclopedia at that entry.

## Frame (a modal over the dimmed map)
- **Title:** "Encyclopedia". **Top-left:** back and forward history arrows.
- **Breadcrumb bar:** "Home \ <Category> \ <Entry>". Each crumb is clickable.
- **Top-right:** a search field with a magnifier, which searches every entry. **A red round X** closes it.

## 01 Home
- 7 tall painted category cards in a row: **Settlements, Heroes, Ships*, Troops, Kingdoms, Clans, Concepts**.
  (Ships depends on the naval-scope decision.)

## 02-08 Category list pages (shared layout)
- **Left: a filter sidebar.** Collapsible filter groups with checkboxes.
- **Right: a Name list**, with a "Sort By" dropdown at the top-right (None, Name, plus category-specific sorts) and a scrollbar.
  The selected or hovered row is gold.
- **Hover tooltip** with quick facts, plus "Hold <Alt> for more info". Click opens the full entry page (not shown. OPEN Q1).

| Category | Filters | Tooltip fields |
|---|---|---|
| Concepts | Types: campaign issues, items, troops, armies, parties, clans, kingdoms, characters | (A glossary article: archers, armies, army cohesion, blood feuds, caravans, castles, courtship and marriage, crime, cultures, death and inheritance, formation types, governors, traits…) |
| Clans | Type (minor), Diplomacy (has blood feud), Status (active/eliminated), Culture | Leader, Clan Tier, Clan Strength, Wealth |
| Kingdoms | Status (active/eliminated) | — |
| Troops | Type (mariner*, mounted archers, cavalry, archers, infantry), Occupation (bandit, mercenary, soldier), Culture | — |
| Ships* | Culture, Class (light/medium/heavy), Sail type (square/lateen/hybrid) | — |
| Heroes | Relation (met before), Gender, Status (alive/dead), Culture, Occupation… | Title ("Vassal of X"), Clan, Home, Type (lord, notable, wanderer) |
| Settlements | Type (village/castle/town), Culture | Owner Clan, Faction, Culture, Bound settlement, Trade-bound settlement, Primary Production, Parties ("???" until you know) |

## Behavior
- **Knowledge gating:** facts show "???" until the player has learned them ("You've learned about X" messages in sets 06 and 08).
  Unmet heroes appear as silhouettes elsewhere.
- **Concepts** doubles as the in-game help and tutorial glossary, so Aldmere should write its own concept articles for
  every system (a great place to teach new players).
- Entries cross-link to each other (hero → clan → kingdom → settlements → troops in their upgrade tree).

## Open questions for the user
1. Can you send a reference for a **full entry page** (e.g. a hero or settlement page after clicking)?
2. Should the encyclopedia also be in the main menu (outside a campaign) as a game guide?
