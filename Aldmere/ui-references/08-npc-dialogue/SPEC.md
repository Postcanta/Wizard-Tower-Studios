# UI reference set 8: NPC dialogue, barter and quests

The user supplied these screenshots on 2026-11-26. They are Bannerlord screenshots, used as references for **function and layout only**.
Aldmere writes its own dialogue, names and quests. This set extends the dialogue frame from set 07 (encounter dialogue).
(Files 07 and 08 are the same screenshot, sent twice.)

## Dialogue scene (01-03, 05, 06, 09-13)
- A 3D scene where the camera faces the speaker. Lords appear with their bodyguards behind them, in the terrain where you met them
  (a field for parties on the map). Notables appear in their village or town scene.
- **Top-right:** the player's gold. **Top-center (when relevant):** a strength bar with leader portraits (the hostile encounter in set 07).
- **Bottom-left: the speech box.** The speaker's clan banner chip and their name or title ("Baron X", "Y of Z"),
  then their line in a rounded, gold-trimmed frame. Gold amounts in a line show an inline coin icon (12).
- **Bottom-right: response rows.** They're stacked and translucent. Greyed-out rows are unavailable, with a tooltip saying why
  (10: "use your influence…" is greyed out).
- **"Click to continue"** (01): when the NPC has more to say before you can reply, the right side shows only a large
  "Click to continue" prompt.
- **The message feed overlays the bottom-left** (06, 09): skill gains, "You've learned about X", battle results.
- **Notification toast** (06): a parchment scroll banner at the top-center, e.g. "Your relation is increased by 1 to 0 with X."

## Conversation trees shown
- **Lord, friendly** (02-03, 05): greeting text based on your shared history → options: "Something I'd like to discuss"
  (→ proposal → opens **barter**, or never mind), "Can I talk to one of your prisoners?" (→ pick a prisoner from a list → talk),
  "I must leave now".
- **Defeated enemy leader** (06): pleads to be ransomed instead → take them prisoner, or execute them ("Prepare to die!").
  OPEN Q1: keep an execution option? It affects relations, and the content rating (keep it off-screen).
- **Village notable, first meeting** (09): three ways to introduce yourself (plain, polite, boastful). This may set
  first-impression or trait flags.
- **Notable menu** (10): ask about problems (quests), "use your influence to support my clan" (politics; requires
  influence or relations), leave.
- **Quest offer** (11-13): the problem described → "What do you need exactly?" → concrete terms (e.g. deliver 5 loads of iron
  within 30 days for 980 gold) → alternatives (provide it yourself / assign a companion with the right skill to solve it /
  decline). Each quest has a player path and a companion-delegation path.

## 04 Barter screen (opened from "I have a proposal")
- **Left = the NPC** (portrait, banner, name, gold); **right = the player** (the same).
- Collapsible categories on each side, each with transfer-all arrows: Gold, Fiefs, Prisoners (e.g. "Transfer <prisoner>"),
  Items (horses, armor, livestock…), Diplomacy (peace, alliance, marriage…), Other.
- **Center:** two offer panels (theirs | yours), with a handshake icon above them and an **acceptance meter** bar showing
  how likely the NPC is to accept.
- Buttons: Cancel, Reset, Confirm (disabled until the deal is acceptable).
- The 3D speaker stays visible behind the panels.

## 07 Party screen after capture
- The party screen from set 05, with the battle's captured troops and prisoners on the left (with "+ Nw" wounded counts)
  to take or leave. The left panel title shows the "Troops (0/7)" and "Prisoners (0 + 7w)" format.
- The message feed shows in the bottom-left (green = good news).
- The right header shows the upgradable count (3) and the recruitable-prisoners count (1), and upgrade chevrons with counts on rows.

## 14 Quest markers on the map and menu
- A notable with an available quest gets a **"!" marker** on their portrait (top strip), on the settlement's name plate,
  and beside the relevant menu option ("Take a walk through the lands").
- **The screen-button bar gets red "!" badges** on screens that need attention (character points, party upgrades, quests).
- A new round button sits on the right edge (the same as in set 07), plus a banner/army icon above the time control (bottom-center).
  OPEN Q2.

## Systems implied
- Relations (per NPC, −100..100), shown in toasts and affected by dialogue and quests.
- An encyclopedia "learned about" registry: NPCs are unknown until you meet them.
- A quest system with timers, rewards, failure states and companion delegation.
- Barter valuation AI (how much each item, fief or prisoner is worth to each side).
- Prisoner conversations, ransoms and executions.

## Open questions for the user
1. Should executing captured lords be in the game (a big relation penalty, shown off-screen), or only ransom and release?
2. What is the round portrait button on the right edge and the banner icon above the time control? (Probably the army or party
   overview. Confirm.)
3. How many quest types at launch? The reference has dozens. I'd start with 8-10 core ones (delivery, escort, bandit hunt,
   rescue, debt collection, and so on).
