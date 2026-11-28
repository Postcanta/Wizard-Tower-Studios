# UI reference set 9: Kingdom screen (hotkey K)

The user supplied these screenshots on 2026-11-26. They are Bannerlord screenshots, used as references for **function and layout only**.
Aldmere uses its own kingdoms, clans, policies, names and emblems. Opened with **K** (or the crown button in the map's
screen bar; it needs a mobile and gamepad equivalent).

## Shared frame (every tab)
- **Top-left:** the kingdom's banner. **Top-center:** the kingdom's name.
- **Top-right:** a red "Leave Kingdom" button and a Leader card (the ruler's portrait, banner and "Leader" label).
- **Tabs:** Clans | Fiefs | Policies | Armies | Diplomacy. The active tab is gold.
- **Layout:** a sortable list on the left (with column headers and a scrollbar), the selected item's detail on the right,
  over a moody painted backdrop.
- **Every political action** is a "Propose" or action button with a short description, the support level ("Low support"),
  and an **influence cost** (e.g. 50, 100, 200, 400). Proposals go to a kingdom vote.
- **Bottom:** a single green Done button. The map HUD stays visible (the crown highlighted in the screen bar).

## 01 Clans
- **List columns:** Banner, Type (an icon: ruling clan vs. ordinary), Name, Influence, Members, Fiefs.
- **Detail:** the clan's name, its tier, a large banner, a **Members** grid (portrait with banner chip and name; silhouettes for unmet NPCs),
  and **Fiefs** thumbnails (castle and town art with names).
- **Actions:**
  - "Spend your own influence to increase the influence of the selected clan" → Support (50).
  - "Propose to expel this clan from the kingdom" → Propose (200).

## 02 Fiefs
- **List columns:** Type (a thumbnail), Name, Owner (portrait plus banner), Prosperity, Defenders.
- **Detail:** the name, the owner, a painted settlement image, and stats:
  Walls (level), Garrison, Militia, Food Stocks (± per day), Prosperity, Loyalty, Security (±).
  A **Villages** row lists the bound villages.
- **Action:** "Bring forward the proposal to give this settlement to someone else" → Propose (400).

## 03 Policies
- **List:** collapsible "Active Policies (N)" (highlighted in green) and "Other Policies (N)".
- **Detail:** the policy's name, a one-line description, bullet-point effects, and a **support meter** (red-to-green gradient,
  with a % marker) labelled "Support for abolishing" (or "for enacting").
- **Action:** "Consider abolishing / enacting this policy" → Propose (100).
- Aldmere needs its own policy list (OPEN Q1).

## 04 Armies
- **List columns:** Army Name, Leader, Men, Parties, Location. Plus a **"Create Army"** row.
- **Detail:** the army's name, Men Count, Ships*, Cohesion, a status line ("Gathering near <place>", with an eye icon that
  shows it on the map), and a **Parties** grid (the member parties' leaders).
- **Action:** "Force this army to disband" → Disband (30).
- Creating an army calls lords' parties together for influence. Cohesion decays over time.

## 05 Diplomacy
- **List:** collapsible "At War (N)" (red rows with crossed swords) and "At Peace (N)" (olive rows with a dove), with each kingdom's banner and name.
- **Detail (war shown):**
  - Both rulers' portraits with their kingdom names, each kingdom's clan banners in a row, and crossed swords with the duration ("For 2 days").
  - **Comparison bars:** Total Strength (6292 vs 5400 as a split bar), Casualties Inflicted, Towns Captured, Castles Captured,
    Successful Raids, War Progress.
  - **Action:** "Consider making peace, paying N tribute/day for 100 days" → Propose (100). At peace, this becomes "declare war"
    (and possibly alliance, trade agreement or call to war. OPEN Q2).
- Two small side buttons on the right edge: a stats or compare toggle, and a timeline or history (hourglass) view.

## Systems implied
- Influence currency, earned from battles and fiefs and spent on politics. It's already in the map status bar.
- Kingdom voting: clans vote based on relations and their own interests. The player sees the support level before proposing.
- Clan tiers, fief ownership, and fief stats (walls, garrison, militia, food, prosperity, loyalty, security) that simulate daily.
- Policies with numeric effects. Armies with cohesion. War and peace with tribute, plus war-score tracking.
- Leaving a kingdom (with a relation and fief penalty) or founding your own kingdom later.

## Open questions for the user
1. How many policies at launch? The reference has about 43. I'd start with 12-15 that the game's systems actually use.
2. Diplomacy options beyond war and peace: alliances, trade agreements, call-to-war, or keep it simple?
3. In the shared campaign (game pass), can several players be in the same kingdom and vote? Can a player be the ruler?
