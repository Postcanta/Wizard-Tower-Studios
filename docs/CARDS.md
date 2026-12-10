# Spell cards (P8f)

Owner: U (template), A (art). Code: `src/client/UI/SpellCard.luau` (draws a card and its inspection panel),
`src/shared/Spells/SpellDetails.luau` (`rows`, `teamUps`: what a card says, from the spell's data),
`src/shared/Art/CardTheme.luau` (school dress), `src/shared/Art/CardArt.luau` (illustrations). Used by the battle hand
(`BattleHud`) and the spellbook's Deck tab (`ProgressScreens`: a grid of cards with -/+ copies under each,
"NEW" and "Unlocks at Level N" tags, tap a card for its details). Level-up unlocks are still a text toast. Tests: `tests/SpellDetails.spec.luau` (every
card's numbers against its spell, icons on the sheet, team-ups, themes), `tests/HudLayout.spec.luau`.

## Anatomy

One portrait template for every spell, no per-school code:

- Name (Merriweather) on top, the school emblem left of it on bigger cards, the cost badge over the top right corner
  (gold; grey with a red ring when you can't afford it).
- Art window, about 45% of the card, cropped never stretched, nothing written on it.
- Strip: target marks (diamonds = enemies, circles = your side, one or three, hollow = fallen ally) and
  "SCHOOL · TARGETS".
- Effect panel: one row per effect: status-sheet icon, number, a word or two. Conditional rows (e.g. Chain Surge's
  +50% if afflicted) are marked "*" and spelled out in the inspection. Small cards drop the words (icon and number, two
  to a line); grown cards show them.
- Footer: the team-ups the spell can set off or set up (names, or "2 TEAM-UPS" when the names don't fit).
- Phones' resting cards (square, for width) show name, cost, art, target mark and the first number only.

## School dress

Colors come from `SchoolConfig`; `CardTheme.Dress` adds the body gradient, trim metal, strip ink, a corner ornament
and the placeholder motif. Schools differ by ornament and motif as well as color.

| School | Trim | Ornament | Motif |
|---|---|---|---|
| Ember | molten gold | flame | Burn |
| Glacier | silver | crystal shards | Freeze |
| Tempest | electric yellow | zigzag bolt | Storm |
| Verdant | gold | leaves | Regen |
| Zephyr | silver-white | wind arcs | Momentum |
| (new school) | gold | rune | none |

## Hand

Cards fan gently (2.5° a step, middle cards on a small arc), the picked one rises with a school glow, the hovered (else
picked) one grows in place (phones: portrait). Details: desktop hover shows the inspection panel beside the grown card;
on touch, hold a card (0.35 s) to show it above the hand, and the hold does not pick it. While spells play out the hand
sinks out of the camera's way and comes back for planning. Cards ease to place (snap with reduced motion).

## Checked in Studio (Edit mode, fixture data)

All 43 player spells drawn at the grown size (230 x 320), the desktop hand size (144 x 200) and the phone hand size
(112 x 112): no text over numbers, nothing cut off. Row words that would be smaller than 9 px are left off resting
cards (icon and number stay; growing the card or its details show them). Not seen with real taps, a mouse, a phone or
in a live fight.

## Missing art

- Spell illustrations: none yet (all 43 player spells draw the school placeholder). `CardArt.Spells` maps spell id to
  an AssetRegistry key; art at 1000 x 800 (ArtAspect 1.25).
- School pictures and emblems: `CardArtEmber`, `CardArtGlacier`, `CardArtTempest` are still "Needed"; Verdant and
  Zephyr have no entry yet.
- Icons with no cell on the status sheet (the sheet is full): Dispel, Revive, Cleanse (drawn as a school disc with a
  letter), energy (drawn as a gold disc), and the five target marks (drawn as shapes). A second sheet would replace
  these; ask before uploading it.
- Frame ornaments are drawn from Roblox shapes; painted frames would need art.
