# UI reference set 7: Encounter, deployment and battle HUD

The user supplied these screenshots on 2026-11-26. They are Bannerlord screenshots, used as references for **function and layout only**.
Aldmere uses its own names, banners and art. This is the core of build stage 1 (combat) and stage 2 (battle AI and formations).

## Flow
Map contact with a hostile party → **Encounter dialogue** (01) → **Encounter menu** (02) → Attack → **Deployment** (03)
→ Ready → **Battle** (04, plus 05 while holding Ctrl) → results (not shown; still needed).

## 01 Encounter dialogue (a 3D scene)
- The camera faces the enemy leader, with their troops behind them, on the current terrain and at the current time of day (night here).
- **Top-center:** a mini strength bar (the two sides' color split) with portraits of the party leaders and their troop counts
  (74, 71 vs 41).
- **Top-right:** the player's gold (10.8k).
- **Bottom-left: the speech box.** The speaker's clan banner chip and name ("X of the Y"), then their line of dialogue in a rounded frame.
- **Bottom-right: player response options** as stacked translucent rows. Example (a bandit-style demand):
  fight to the last / demand their surrender / offer to pay for passage / surrender.
- The same dialogue system is reused for lords, notables and companions (the dialogue-screen reference set is covered by this).
  Responses can be gated by skill checks (persuasion), relations and gold.

## 02 Encounter menu (on the map, paused)
- **Top bar, "Battle":** each side's banner shield, total strength (145 vs 41) with crossed swords, and a strength bar.
  - Party cards for each side: a portrait, the troop count, and the party name, with enemy names in red and the player's in green.
    Up to 5 card slots per side, for allied parties joining.
- **Left: the menu panel** ("You have encountered <party>.") with these options:
  - Attack! (fight personally)
  - Send troops (auto-resolve the battle)
  - Try to get away (sacrifice some troops to escape)
  - Surrender
  - Below them, an illustration and the message feed.
- **Map:** the battle marker (crossed swords) over the engaged parties, with troop counts colored by side.
- **A round portrait button on the right edge** (likely the companion/army quick panel. OPEN Q1).

## 03 Deployment (before the battle starts; a top-down tactical camera)
- **Left column: formations 1-4**, the occupied ones. Each card shows:
  - The formation number badge and the class icon tab (infantry, archers, cavalry, horse archers).
  - The troop count and present/total ("27 / 27"), with a slider to move troops between formations, and a lock icon.
  - Troop-type filter icons down the right edge (melee, ranged, mounted, throwing, shield, tier filters).
  - Big icons for the formation's arrangement/captain (an empty helmet = no captain assigned; a horse-rider icon = mounted).
- **Right column: formations 5-8**, empty cards with a "+ ▸" button to create one ("Formation is currently empty").
- **Top-center:** the hero portraits that can be assigned as formation captains (the player highlighted in teal),
  plus auto-assign (✓) and reset buttons.
- **The field:** soldiers shown as dots in their formations, each formation with a floating number plate (class icon + count).
  Drag the plates to reposition formations before battle.
- **Bottom:** Reset Deployment and Ready (green).

## 04 Battle HUD (default, third-person)
- **Top-center:** the army strength bar. Each side's banner sits at either end, and the bar fills by each side's remaining strength
  (the split moves as troops fall).
- **Bottom-right: the player status widget:**
  - Equipped weapons (the active weapon highlighted, e.g. a sword plus a shield showing its durability).
  - Rounded health bar in red, and a shield durability bar (the lower bar).
  - Horse and armor icons (the mount's health bar when mounted).
- **Center: the attack/block direction indicator** (the white arrow shown pointing left). It shows the current swing or block
  direction. Required for the 4-direction melee system (DECISIONS.md).
- No minimap. A crosshair appears when a ranged weapon is drawn.

## 05 Battle HUD with Ctrl held (the tactical overlay)
- **Holding Ctrl** shows a floating banner icon over every allied soldier (the player's clan sigil on a circle).
- **Formation markers** with troop counts (the teal "27" marker = the player's selected formation).
- **Enemy formation markers** in red with counts (130), with a class icon.
- Used together with order keys (F1-F8 to pick formations, then orders like move here, charge, hold, follow, shield wall,
  loose formation, fire at will or hold fire, advance, fall back). The full order menu isn't shown here (OPEN Q2).
- Mobile and gamepad need their own equivalent: an on-screen "tactical" toggle button and a radial order menu.

## Still needed for the battle loop (not in these references)
- The order menu UI, a kill feed (who killed whom), the victory/defeat and battle results screen (casualties, loot, prisoners,
  XP and renown), the death/knockout camera, and the reinforcement wave indicator.

## Open questions for the user
1. What is the round portrait button on the right edge of the encounter map screen?
2. Do you have references for the order menu, kill feed and battle results screen? If not, I'll design them.
3. On mobile: should the Ctrl overlay be a toggle button, and the order menu a radial wheel?
