# Equipment that shapes combat: wands and decks (roadmap)

Status: architecture only (P17). Today every player fights with the **default wand** and the **default deck**.
Nothing here adds items, drops, vendors or progression.

## Where it lives

- **`src/shared/Progression/Equipment.luau`.** One row per wand and per deck: data only. Combat never holds these
  numbers itself.
  - **Wand row:** `damage {min, max}`, `level`, `school` + `schoolBonus`, `rarity`, `spellId` (its attack), `look`
    (projectile and impact), `bonuses` (stats), `spells` (wand-only spells).
  - **Deck row:** `capacity` (most cards by level), `maxCopies`, `schoolCapacity` (extra cards for a school),
    `level`, `rarity`, `bonuses`.
  - Defaults: `Equipment.DefaultWand = "apprentice_wand"`, `Equipment.DefaultDeck = "apprentice_deck"`. An unknown
    id, or an item with no row, falls back to the default.
- **Wand rows are keyed by item id.** Wands are already an inventory slot (`ItemConfig`, slot "Wand"), and the
  apprentice wand's row uses the item's id. Equipping a wand that has a row changes the attack, with no other code.
- **Spells.** `SpellConfig` builds each wand's attack spell from its row (`SpellConfig.Basic`): its damage, and the
  description text from the same numbers.
- **The loadout.** `ProgressHub.loadout` passes `wand = equipped.Wand` and `deckItem = equipped.Deck`.
  - `Battle.wandSpell` picks the player's wand attack.
  - The private hand sends its spell id (`hand.wand`), so each player's HUD shows their own wand.
- **Deck limits.** `Profile.deckLimits` asks `Equipment.deckLimits(level, school, equipped.Deck)`. The same rules
  check a saved deck (`Profile.validateDeck`), drive the deck editor (`ProgressState`) and fill a deck up once at
  level 3 (`Profile.topUpDeck`).
- **Balance sims.** Sims can change a wand's fields with a `SpellExperiments` patch (`wands = { id = { ... } }`).

## Still to build, when equipment comes (each step needs no change to combat's structure)

1. **Wand items with rows.** Give the existing wand items (adept, scholar, ...) rows with their own damage, and
   later their own `look` (a `WandLooks` entry) and casting animation.
2. **School bonus.** In `CombatRules`, multiply damage for spells of the wand's `school` by `schoolBonus`. This is
   the one combat change, and it sits beside today's `bonusPower`.
3. **Stat bonuses.** Fold `bonuses` into `Inventory.bonuses` (health, power, energy), which already feeds the
   loadout.
4. **Wand-only spells.** `spells` adds those spell ids to what `Profile.isUnlocked` allows while the wand is
   equipped.
5. **Deck items.** Add a "Deck" slot to `ItemConfig` and rows here. `schoolCapacity` adds cards for the player's
   school.
6. **Level requirements and rarity.** Check `level` in `Inventory.canEquip`; rarity is for display and drops.

## Rules that stay

- The wand never costs energy or a card, never starts a team-up, and ignores charm, weakness and marks.
- It always uses the player's action for the round.
- No wand may make "wand only" a winning plan. Check any new damage range with
  `lune run tests/balance/p17 wand <patch> 100 only` (today: 0% wins at 30-40 and at 45-55).
- Finite decks start at `ProgressionConfig.FiniteDeck.FromLevel` (3) whatever deck is equipped. The hidden
  50-round cap stays.
