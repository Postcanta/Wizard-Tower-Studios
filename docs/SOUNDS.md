# Sounds (A21)

Owner: A. All the code is in place: each sound plays as soon as its asset ID is in `src/shared/Art/AssetRegistry.luau`.
Until then it is skipped, so a missing sound never breaks a battle. IDs are never made up.

## The sounds the game asks for

| Key | When it plays | What it should sound like | Volume |
|---|---|---|---|
| `SfxCastEmber` | An Ember spell is cast (Cinder Bolt, Flame Serpent, Kindle, Inferno Wyrm) | Warm whoosh | 0.6 |
| `SfxCastGlacier` | A Glacier spell is cast (Frost Lance, Crystal Barrier, Hailstorm, Glacial Bastion) | Icy chime | 0.6 |
| `SfxCastTempest` | A Tempest spell is cast (Static Strike, Thunder Drake, Ball Lightning) | Electric crackle | 0.6 |
| `SfxImpact` | A spell hits (pitch varies a little each time) | Short thud | 0.7 |
| `SfxShieldBreak` | A hit is fully absorbed by a shield | Crystal shatter | 0.7 |
| `SfxFizzle` | A spell fizzles (P13), as its rune collapses into the wand | Short magical sputter and pop | 0.6 |
| `SfxFizzleEmber` | Layered on an Ember fizzle | A flame hissing out | 0.4 |
| `SfxFizzleGlacier` | Layered on a Glacier fizzle | Ice cracking | 0.4 |
| `SfxFizzleTempest` | Layered on a Tempest fizzle | Electric short circuit | 0.4 |
| `SfxFizzleVerdant` | Layered on a Verdant fizzle | Dry leaves crumbling | 0.4 |
| `SfxFizzleZephyr` | Layered on a Zephyr fizzle | A gust dying away | 0.4 |
| `ArenaAmbience` | Loops quietly for the whole battle | Low wind, distant chimes | 0.25 |

Casts and hits play at the spot in the arena where they happen; the ambience is not positional.

## Adding one

1. Find or make the sound. Only use audio you made or that Roblox lets you use in your experience (for example, Roblox's
   own Creator Store audio). Note where it came from.
2. If it's your own file: upload it in Studio (Asset Manager → Bulk Import, or Creator Hub → Audio). Copy its asset ID.
   If it's from the Creator Store: copy the ID from its page.
3. In `AssetRegistry.luau`, on that sound's line, add `assetId = <the number>`, set `status = "Final"` (or
   `"Placeholder"` for a stand-in) and `source = "<where it came from>"`. Tweak `volume` if it's too loud or quiet.
4. Run the checks (`lune run tests/run` checks the entry), commit on a branch, and sync. Play a battle to hear it.

The tests refuse an ID without a `source`, or an entry with an ID that still says `Needed`.
