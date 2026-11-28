# UI reference set 6: Settlement menu, recruitment and trade

The user supplied these screenshots on 2026-11-26. They are Bannerlord screenshots, used as references for **function and layout only**.
Aldmere uses its own names, lore text and art. These images show a **village**. Towns and castles use the same menu frame,
with more options (OPEN Q1).

## 01 Settlement menu (village shown), entered from the world map
**Top-left header:** the owner faction's banner shield, the settlement name, and stats:
- For a village: militia (48) and hearth or prosperity (222, with a daily change of +3 in green).
- A strip under the header shows small portraits of the lords or notables currently present (two here).

**Top-right: notables strip.** Portrait cards of the local notables ("Valaos of Epinosa", etc.), up to 6 slots,
with empty slots greyed out. Clicking one starts a conversation (dialogue screen, a later set). A "+" button sits at the far right.

**Left: the menu panel** (a scroll-like panel with a blue tint)
- Flavor text with highlighted links: who owns the lands (a clan member and title) and which kingdom they belong to,
  how wealthy it is, and its mood. The links open the encyclopedia.
- Option list (each with an icon):
  - Recruit troops
  - Buy products (greyed out when unavailable)
  - Take a walk through the lands (loads the 3D settlement scene to walk around in)
  - Wait here for some time
  - Leave
- A painted settlement illustration (culture- and type-specific).
- **A message log overlaid on the bottom** of the panel (skill gains, daily gold change with a coin icon, "You've learned about X").
  This is a global notification feed that's visible on the map too.
- A collapse arrow on the panel's right edge.

**The map stays live behind it:** the settlement is selected with a ring, and the HUD and time controls stay visible.

## 02 Recruitment (modal over the settlement menu)
- Title: "Recruitment".
- **One row per notable:** a portrait plus a name on the left, then 6 recruit slots.
  - Slot states: an available recruit (troop portrait, class icon, upgrade-available chevron, price e.g. "20" gold),
    an empty-but-unlockable slot (gold/olive tint), or a locked slot (dark green, needing better relations with that notable).
  - Click a recruit to queue them. Queued recruits appear in the right-hand column.
- "Recruit All (N) >>" queues every available recruit.
- **Right column:** the queued recruits list, with the total cost at its bottom (red when over budget).
- **Bottom stats:** party speed (4.1), available-recruits total or wage (155. OPEN Q2), party size (41 / 47), gold (10846).
- Buttons: Cancel, Reset (center), Done.

## 03 Trade (the inventory screen in merchant mode; also covers set 04's missing image)
- The same three-column layout as set 04.
- **Left = the merchant ("Alov")**: the merchant's gold (1000), plus a hammer or smithy icon (smithing access? OPEN Q3).
  The rows have a "▶" buy button on the right. Prices on the merchant side reflect sell prices
  (e.g. Grain 111 @ 11, Butter, Cheese, Sheep, Cow, Hog).
- **Right = the party**: carry weight 280 / 830, gold, and rows with a "◀" sell button. The party's prices are what the merchant pays
  (e.g. Grain 13 @ 4), so the price gap shows the spread.
- The center equipment doll stays, so gear bought from a merchant can be equipped right away.
- Done finalizes the transaction. Cancel and Reset revert it.
- Prices change with supply and demand per settlement, and with the Trade skill.

## Behavior
- Villages produce goods (livestock, grain, etc.) that feed nearby towns. Their prosperity (hearths) and militia change daily.
- Recruit slots unlock with relations. Notables' recruit pools refresh over time, and the recruits are culture-specific.
- Some options grey out based on conditions: no goods, at war, owner hostile, etc.

## Open questions for the user
1. What options should towns and castles have? Typical options: tavern, arena, market, smithy, lord's hall, keep, manage, wait, leave.
   Send references if you have them.
2. In the recruitment footer, what is "155": wages per day, or total recruits available?
3. Does the hammer icon next to the merchant's name mean smithing? Is smithing planned (the crafting system)?
4. Take a walk: should villages and towns have walkable 3D scenes in Roblox (more work, but immersive), or menus only at first?
