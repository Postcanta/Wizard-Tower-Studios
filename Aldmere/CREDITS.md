# Third-party assets in Aldmere

Keep this list current whenever a Creator Store (Toolbox) asset goes into the game, and show it in the game's credits
screen once there is one.

| Asset | Creator | Store id | Used as | Terms |
|---|---|---|---|---|
| "horse rigged and animated" | BlckBrryJam | 3381058398 | `ReplicatedStorage.Aldmere.HorseTemplate` (every horse) and its gaits `ReplicatedStorage.Aldmere.HorseClips` (Horse_idle/walk/trot/canter/gallop) | "Free to use! But please give credit!" |

Notes:
- Inserted 2026-11-27 at the user's request ("Find a horse model in the toolbox"). No scripts came with it. Its stray
  test Animation was removed, and its KeyframeSequences were moved to HorseClips and set to loop.
- The horse clips are unpublished. To play them in a live server, publish each KeyframeSequence in HorseClips
  (right-click > Save to Roblox) under the game's owner and put the ids in `AnimIds` (`Horse_*`).
