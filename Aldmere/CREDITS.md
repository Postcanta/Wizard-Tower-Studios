# Third-party assets in Aldmere

Keep this list current whenever a Creator Store (Toolbox) asset goes into the game, and show it in the game's credits
screen once there is one.

| Asset | Creator | Store id | Used as | Terms |
|---|---|---|---|---|
| "horse rigged and animated" | BlckBrryJam | 3381058398 | `ReplicatedStorage.Aldmere.HorseTemplate` (every horse) and its gaits `ReplicatedStorage.Aldmere.HorseClips` (Horse_idle/walk/trot/canter/gallop) | "Free to use! But please give credit!" |
| Sword Impact 102, Sword Impact 202, Metal Hits 5 (SFX) | ProSoundEffects | 9119747120, 9119747138, 9116653976 | CombatClient `SFX.Clash`: blocks, shield hits, parries, hits | Pro Sound Effects library, licensed by Roblox for use in experiences |
| Axe Clang Twice 1 (SFX) | ProSoundEffects | 9113224751 | `SFX.Heavy`: shield breaks | same |
| Male Scream Short Yelling Bursts Death Cries 1, 2, 3, 4, 5, 9, 10, 16, 22 (SFX) | ProSoundEffects | 9125650883, 9125651079, 9125652466, 9125652443, 9125652432, 9125651364, 9125652666, 9125652949, 9125653559 | `SFX.Yell` | same |
| Video Game Effects 1, 4, 5 (SFX) (fight vocals) | ProSoundEffects | 9120415730, 9120415873, 9120415958 | `SFX.Yell` | same |
| Excited Foreign Crowd 2 (SFX) | ProSoundEffects | 9114360476 | `SFX.WarCry`: a formation charges | same |
| Sword Duel 401 (SFX) | ProSoundEffects | 9119746597 | `BedBlades` loop | same |
| Foreign Crowd Yelling 2 (SFX) | ProSoundEffects | 9114526505 | `BedShouts` loop | same |
| Arrow Out Whooshing Pass By 1, 2, 3 (SFX) | ProSoundEffects | 9113166206, 9113166218, 9113166361 | CombatClient `SFX.Bow`: bow shots | same |
| Crossbow Fire 12 (SFX) | ProSoundEffects | 9114001369 | `SFX.Bolt`: crossbow shots | same |
| Arrow In And Hit 4, 8 (SFX) | ProSoundEffects | 9113160396, 9113160683 | `SFX.ArrowHit`: arrows, bolts and thrown weapons landing | same |

Notes:
- The sounds were picked on 2026-11-28 for the battle-sound pass. Swing, thrust and kick sounds are still Roblox's built-in
  `rbxasset://sounds/` samples.
- Inserted 2026-11-27 at the user's request ("Find a horse model in the toolbox"). No scripts came with it. Its stray
  test Animation was removed, and its KeyframeSequences were moved to HorseClips and set to loop.
- The horse clips are unpublished. To play them in a live server, publish each KeyframeSequence in HorseClips
  (right-click > Save to Roblox) under the game's owner and put the ids in `AnimIds` (`Horse_*`).
