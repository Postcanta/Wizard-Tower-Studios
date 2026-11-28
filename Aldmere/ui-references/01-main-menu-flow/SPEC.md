# UI reference set 1: Main menu and campaign-start flow

The user supplied these screenshots on 2026-11-26. They are Bannerlord screenshots and are used as references
for **function and flow only**. Aldmere's UI must have its own look: no copied logo, art,
frame ornaments, faction names or emblems. Keep the layout ideas (left menu column over key art,
dark panels, gold headings) but redraw everything in Aldmere's own style (classic Roblox blocky world).

## Screen flow

```
Main Menu (01)
 ├─ Saved Games ──────────────► Saved Games page (02) ─ Load ─► Loading (03) ─► Campaign
 ├─ Continue Campaign ────────► loads the most recent save directly ─► Loading (03) ─► Campaign
 ├─ New Campaign ─────────────► Loading (03) ─► Intro animatic (04) ─► Character creator (05)
 ├─ Sandbox ──────────────────► Start choice popup (06)
 │     ├─ Default Start ──────► Loading (03) ─► Character creator (05)   [animatic? OPEN Q1]
 │     └─ Advanced Start (Robux-gated) ─► Advanced Starting Options (07-10)
 │                                         └─ Start Game ─► Intro animatic (04) ─► Character creator (05)
 ├─ Custom Battle ────────────► Custom Battle setup (11) ─ Start ─► Battle
 ├─ Options
 ├─ (Credits: not needed now)
 └─ Exit Game  → not applicable on Roblox; repurpose or drop
```
For now, building stops at the character creator's first step (culture selection).

## 01 Main menu
- A full-screen key-art background, with a dark vertical panel on the left holding the logo and a centered text-button list.
- Buttons: Saved Games, Continue Campaign, New Campaign, Sandbox, Custom Battle, Options, (Credits), (Exit).
- The version number sits in the bottom-right corner.
- OPEN Q2: the shared campaign (game pass) and the online competitive modes need entries. They aren't in the reference.

## 02 Saved games
- Left panel: a search box, then a collapsible list grouped by campaign ("Campaign 1", ...). Each save row shows the clan
  banner icon, the save name, and the date and time. The selected row is highlighted.
- Center: the save's character name in a top banner, and a 3D preview of the character in their gear standing next to their horse.
- Bottom bar: Day and Level, then stat icons: health %, gold, influence, ships*, troops + prisoners ("65 + 4p"), food, settlements owned.
- Buttons: Cancel and Load (bottom-left), Delete (bottom-right, red).
- The reference's right column shows a mod list. Roblox has no mods, so replace it with campaign info:
  mode (campaign or sandbox), ironman flag, scenario, start type, active modifiers.
- Ironman campaigns: one autosave per campaign, and no loading of older saves.
- *Ships only if naval play is ever added (OPEN Q3).

## 03 Loading screen
- Full-screen painted key art with the title. Add a progress indicator and gameplay tips.

## 04 Intro animatic
- An aerial flyover of the world map, with narration subtitles telling the setting's backstory (an original
  lore intro for Aldmere's world). Skippable.

## 05 Character creator, step 1: culture
- Left: a blurred, atmospheric backdrop with a large step title ("Character Culture").
- Right: a tall panel titled "Culture", with the prompt "Choose your character's culture:".
- Each culture is a row card: its name on the left and a painted vignette strip on the right.
- Bottom: a back arrow button and a Next button.
- Use Aldmere's own original cultures (see DECISIONS.md: Claude invents the world).

## 06 Sandbox start choice (popup over the dimmed main menu)
- Two large side-by-side image cards, plus a close (X) button and a Confirm button.
  - **Default Start**: "Default starting options, handcrafted and maintained."
  - **Advanced Starting Options**: "Tailor your starting options to your liking. Game balance may be affected.
    Recommended for experienced players only." **Requires Robux** (OPEN Q4: a one-time game pass or a per-campaign purchase?).

## 07-10 Advanced Starting Options
A modal with a scrollable left settings column and a right description column that explains the currently selected
or hovered option. Buttons: Back, Start Game.

**General Options**
- Fast Mode (checkbox)
- Seed (a numeric text field, plus a dice button that randomizes it)

**Campaign Scenario** (a selector with arrows and a dropdown). Names need to be original. The function of each:
| Reference name | Function | Aldmere name (proposed) |
|---|---|---|
| Default | Standard sandbox world state | Default |
| United Empire | One dominant realm controls most of the map | Unified Crown |
| Last Stand | One kingdom is nearly destroyed, and everyone is against it | Last Stand |
| 2 Faction War | The map is split into two warring blocs | Two Crowns |
| Invasion | An outside power invades | Invasion |
| Randomized Calradia | Settlement ownership is shuffled | Randomized Realms |
| Nord Invasion | A sea-raider culture invades from the coast | Sea-Raider Invasion |

**Player Start** (a selector with a dropdown). Each start sets the player's starting position, gold, troops and relations:
- Default: the normal start.
- King: owns a kingdom (greyed out in the reference, possibly locked by the scenario).
- Vassal: a sworn lord with a fief.
- Mercenary: a mercenary contract and a war band.
- Trader: extra gold, a caravan or workshop.
- Outlaw: starts with a bandit band and bad relations.
- Beggar: starts with nothing.
- Fleet Admiral* and Merchant Venturer*: naval starts (OPEN Q3).

**Modifiers** (checkboxes, with a tooltip on hover). The list scrolls, so there may be more than these:
- Bandit Surge: more bandit parties.
- Civil Unrest: lower settlement loyalty and more rebellions.
- Recruit Shortage: "Recruit generation significantly decreased globally."
- Swift Travel: faster movement on the campaign map.
- Personal Vessel*: start with a ship (OPEN Q3).

## 11 Custom Battle setup
Three columns.
- **Player and Enemy columns (mirrored):**
  - Character selector (arrow carousel) with a 3D preview and a banner.
  - Equipment slot icons on both sides (head, cape, body, gloves, legs / weapon slots).
  - Culture or faction name, with a row of faction emblem buttons to pick from.
  - An 8-slot troop grid. "+" adds a troop or unit type, and each slot shows a thumbnail and a name.
  - Composition sliders with % boxes: a melee/ranged split and a foot/mounted split.
  - An army size slider plus a numeric box.
- **Center column:** a title with a "Switch" toggle between land and naval* battle types.
  - Game Type (field battle, siege, village fight...), Player Side (attacker or defender).
  - Map section: Map, Season, Time of Day (plus Wind Strength and Wind Direction for naval*).
  - Bottom: a Randomize (dice) button, a large Start button, and a Back button.
- In Aldmere this screen powers the "battles only" mode, with the army size capped at the ~200 battle budget.

## Open questions for the user
1. Does Sandbox → Default Start also play the intro animatic, or go straight to the character creator?
2. Where do the Shared Campaign (game pass) and Online/Competitive entries go on the main menu?
3. Should naval content (ships, naval battles, naval starts and modifiers) be in scope? It isn't in the original plan.
4. Advanced Start Robux gate: a one-time game pass, or a per-campaign purchase? What price?
5. How does Sandbox differ from New Campaign in Aldmere? In the reference, the campaign has the story/main quest and the
   sandbox has no story. Confirm.
