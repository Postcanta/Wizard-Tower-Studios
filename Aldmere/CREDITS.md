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
| Swish Med High End Sharp Swords Fast Punches 1, 3, 8, 13, 20 (SFX) | ProSoundEffects | 9126012813, 9126013024, 9126014020, 9126013302, 9126013644 | `SFX.Swing` and `SFX.Thrust` | same |
| Body Kicks 10, Body Hits Forceful 1 (SFX) | ProSoundEffects | 9113530386, 9113510182 | `SFX.Kick`; Body Hits Forceful 1 is also the horse landing thud (HorseClient `LAND`) | same |
| Horse Trot Loopable, Horse Gallop Loopable | Phanaerian | 92630369612488, 118636555040923 | HorseClient `HOOVES` loops | free Creator Store audio |
| Horse Neigh 1, 2, 3, Horse Snort 3 | EffortlesslyRare | 86618141775037, 117237268224853, 101661366699612, 85390195275858 | HorseClient `NEIGH`, `SNORT` | free Creator Store audio |
| horse_exterior_whinny_04, 05 | HeyOverHere | 609583077, 609578817 | HorseClient `NEIGH` | free Creator Store audio |

Notes:
- The sounds were picked on 2026-11-28 for the battle-sound pass. Swing, thrust and kick sounds were replaced
  on the same day. Pro Sound Effects has no horse sounds on Roblox, so the horse ones are other creators' free uploads.
- Inserted 2026-11-27 at the user's request ("Find a horse model in the toolbox"). No scripts came with it. Its stray
  test Animation was removed, and its KeyframeSequences were moved to HorseClips and set to loop.
- The horse clips are unpublished. To play them in a live server, publish each KeyframeSequence in HorseClips
  (right-click > Save to Roblox) under the game's owner and put the ids in `AnimIds` (`Horse_*`).
