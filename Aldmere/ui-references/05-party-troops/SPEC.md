# UI reference set 5: Party and troops

The user supplied this screenshot on 2026-11-26. It is a Bannerlord screenshot, used as a reference for **function and layout only**.
Aldmere uses its own culture and troop names and its own art (classic Roblox blocky).

## Layout: three columns, plus the shared map HUD along the bottom
**Top center:** the title "Party".

**Left panel: the "other side"** ("Dismiss" here; it becomes a garrison, another party, or a prison when one of those is open)
- Header: the title, plus troop-class counts with icons: infantry, archers/ranged, cavalry, horse archers (all 0 here).
- A "Custom" dropdown (sort order or a saved filter).
- Collapsible sections: "▶ Troops 0" and "▶ Prisoners 0", each with a ">>" button that transfers all of them to the right.

**Right panel: the player's party**
- Header: "<Name>' Party", plus two counters at the top-right:
  - Upgradable troops (0 ^): an "upgrade all" shortcut.
  - Recruitable prisoners (0, with a recruit icon): a "recruit all" shortcut.
- Class counts: infantry 28, ranged 6, cavalry 2, horse archers 5.
- A "Custom" sort dropdown.
- **"▼ Troops (41 / 47)"**: the current count and the party size limit, plus a "<<" button that transfers all of them to the left.
  - The first row is the hero (the player), with a health bar (100%). Companions would also show here.
  - Each troop row has: a "◀" button that moves one to the left side (shift or ctrl moves more), a portrait thumbnail with a class icon in its corner,
    an upgrade chevron "^" marker when an upgrade is available, the troop name, the count, and a small dot (lock toggle, so the row can't be transferred).
  - Hovering shows a tooltip with the class (e.g. "Horse Archer").
  - Examples: recruit, nomad, archer, tribal warrior, infantryman, footman, raider, shipmate*, hunter, horseman.
- **"▶ Prisoners (0 / 10)"**: a collapsible section with the prisoner limit, and a "<<" button.

**Center: the selected troop's preview**
- The troop's name, plus a counter beside an "L" icon (likely Leadership or wounded count. OPEN Q1).
- A 3D model of the troop in its gear, with its horse for mounted troops.
- Selecting a row (not visible in the reference) opens upgrade buttons for that troop: each upgrade path, with its
  cost in gold, XP and required horse items, plus a wounded count and an XP bar.

**Bottom:** Cancel, a center Reset button, and Done. The shared map HUD stays visible, with Party highlighted in the screen bar.

## Behavior
- Moving troops to Dismiss removes them from the party. In a settlement this becomes the garrison (leave troops / take troops).
- Prisoners: recruit them into the party over time (a conformity mechanic), ransom them at towns, or release them.
- Upgrade trees: each troop type branches into 1-2 upgrades. The trees are culture-specific and need XP plus gold (and a horse for cavalry tiers).
- The party size limit comes from Leadership/Steward skills, clan tier and perks. The prisoner limit has its own sources.
- Wounded troops are shown separately (as "healthy+wounded") and can't fight until they heal.
- Troop classes (infantry, ranged, cavalry, horse archer) feed battle formations (stage 2).

## Open questions for the user
1. What does the "L" counter under the troop name in the center mean? Is it a troop-tier or a wounded indicator?
2. Is "Custom" a sort mode (by tier, class, count) or a saved layout?
3. How many tiers should each culture's troop tree have? The reference has 6 tiers plus noble lines.
4. On phones, can this screen show the two lists as tabs, with the troop preview as a pop-up?
