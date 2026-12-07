# ALL20 live playthrough checklist

The automated run (`tests/Playthrough.spec.luau`) already plays the whole adventure through the real code for each
school. This list is for the live run in Studio. It checks what a test can't: how things look, how they feel, and
whether the world, the screens and the camera behave. Tick each box. Note anything odd with the step number.

**Before you start**

- Use a **fresh test save**, not your own (Fuused's save already has Ember picked and First Lesson accepted).
  Easiest: Studio's Test tab, **Start** with 1 player (a test player, not Fuused), or clear the test player's data first.
- Desktop first. Then repeat steps 1 to 6 on the Samsung Galaxy A06 and iPhone 17 Pro in the Device Simulator
  (landscape).
- Have the Output window open. Any red error or `[ArcaneAcademy]` warning is a finding.

Positions are in studs. The courtyard is in the middle (0, 0), the library is west, and the wood and ruins are east.

## 1. Join and pick a school

- [ ] You spawn in the middle of the courtyard (the fountain is just west). Nothing blocks the spawn.
- [ ] The school picker opens. Each card shows its blurb and "Sooner for you: …".
- [ ] Pick a school. The picker closes and the badge shows Level 1, 0 XP, 0 Glimmer, and a **Quests** button.

## 2. Look around the academy (A20 look)

- [ ] Courtyard: paving, fountain, benches, lanterns and walls look right, with no z-fighting or floating parts.
- [ ] The gate to the east and the library door to the west are easy to spot.
- [ ] Library (around x -56): shelves, reading tables and lights. Archivist Quill stands inside.
- [ ] Walk the whole courtyard. You never get stuck on an invisible wall, and the zone boxes are invisible.

## 3. First Lesson

- [ ] Walk up to **Professor Sorrel** (a few steps north of the spawn). A "Talk" prompt shows her name.
- [ ] The dialogue opens with her greeting and a "First Lesson" choice. Next → Accept.
- [ ] Message "Quest accepted". The tracker under the badge reads "First Lesson: Talk to Archivist Quill".
- [ ] Talk to **Archivist Quill** in the library. The tracker changes to "Return to Professor Sorrel".
- [ ] Back at Sorrel: hand in. Reward message (60 XP, 20 Glimmer, Apprentice Wand).
- [ ] Spellbook → Items: equip the wand. The badge and Items tab agree.

## 4. The Restless Wood

- [ ] Sorrel offers "The Restless Wood". Accept it.
- [ ] Walk out the east gate and follow the lanterns into Hollowmere Wood (from about x 68).
- [ ] Entering the wood updates the tracker to "Return to Warden Bramble" without you talking to anyone.
- [ ] Wood look: trees, path, stream and lights. It reads as a different place from the academy. Frame rate is fine.
- [ ] **Warden Bramble** stands near the wood's entrance. Hand in. You get the Novice Hat and **level 2**. The level-up
      message says "+10 max health" (G26), and Spellbook → Items starts with "In battle: 730 health  ·  2 energy at the
      start" once the hat is on (700 + 10 for level 2 + 20 from the hat).
- [ ] The level-up message names the new spell and the Spellbook button has a NEW tag: Static Strike for Ember and
      Glacier, **Ball Lightning** for Tempest (G27). Spellbook → Deck: the new spell is tagged NEW. Adding it is
      optional: every starter deck can beat the Sentinel (G22).

## 5. The Hollow Sentinel (battle)

- [ ] Bramble offers "The Hollow Sentinel". Accept it.
- [ ] The **Sentinel Stone** is a short walk east of Bramble (about x 112, z 25) and has a battle prompt.
- [ ] Use it. After the short join window you're moved to the arena and the battle HUD opens.
- [ ] Fight. Win or lose, the result banner shows.
- [ ] After a loss: Rematch works and nothing is paid. After a win: reward message, and the tracker says
      "Return to Warden Bramble".
- [ ] The result banner has **Rematch** and **Leave**. Press Leave: the battle closes at once and you're **put back by the
      Sentinel Stone** (not at spawn), and can walk and jump normally. The stone works again straight away.
- [ ] Hand in to Bramble. You get the Warden Cloak and a Hollow Shard. Equip the cloak. You should be level 3 or more.
- [ ] At level 3 (G27): Ember gets **Kindle**, Glacier gets **Hailstorm** (named in the level-up message, NEW in the
      Spellbook). At level 4: Ember **Inferno Wyrm**, Glacier **Glacial Bastion** (a second tap shields your whole
      team), Tempest Thunder Drake.

## 5b. The Thornling Thicket (optional, G24)

- [ ] South of the main path, opposite the Sentinel Stone (about x 110, z -24), there's a bramble-covered stump with
      a green glow and a **Thornling Thicket** prompt.
- [ ] Use it. The arena has **two Thornlings** (three with a friend), on the middle and side daises, numbered
      "Thornling 1", "Thornling 2" in the HUD.
- [ ] Single-target cards ask you to tap a Thornling; Thunder Drake hits them all. Each Thornling acts once a round.
- [ ] Win: about 40 XP, 15 Glimmer and often a Thorn Bundle. It doesn't count for the Sentinel quests.
- [ ] Leave puts you back by the thicket.

## 6. Echoes in the Ruins

- [ ] Bramble offers "Echoes in the Ruins" (needs level 3). Accept it.
- [ ] Walk east past the stream to the **Sunken Ruins** (about x 185). Ruins look: broken pillars and a sunken
      floor. The route through isn't blocked.
- [ ] Visiting now does **not** move the quest on (Sentinels come first). The tracker still reads "Defeat Hollow Sentinel (0/3)".
- [ ] Back to the stone. Win 3 fights (Rematch is fastest). The tracker counts 1/3, 2/3, then "Go to Sunken Ruins".
- [ ] Walk into the ruins again. The tracker changes to "Return to Warden Bramble".
- [ ] Hand in. You get the Trail Boots. The quest log shows all four quests complete and the tracker is empty.

## 7. After the run

- [ ] Leave and rejoin (or stop and start). Level, Glimmer, items, deck and quests are all still there.
- [ ] Output has no errors.
- [ ] Write down: how long the run took, how many fights you lost, and anything that felt slow or confusing.

## Problems the automated run found

1. ~~Starter decks can't beat the Sentinel.~~ Fixed in G22: each school starts with its own spell. Starter decks
   now win alone / with two of the same school: Ember 59% / 45%, Glacier 34% / 74%, Tempest 43% / 68%.
2. ~~Ember and Glacier have the same starter deck.~~ Fixed in G22: Ember starts with Flame Serpent, Glacier with
   Frost Lance.
3. ~~One minute in the arena after every fight.~~ Fixed in T21: the result banner now has a **Leave** button.
