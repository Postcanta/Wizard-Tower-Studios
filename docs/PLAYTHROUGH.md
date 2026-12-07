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
- [ ] **Warden Bramble** stands near the wood's entrance. Hand in. You get the Novice Hat and **level 2**.
- [ ] Spellbook → Deck: Static Strike is now unlocked. Build a damage deck (for example 3 Static Strike,
      3 Cinder Bolt) and save. (See "Known problems" for why this matters.)

## 5. The Hollow Sentinel (battle)

- [ ] Bramble offers "The Hollow Sentinel". Accept it.
- [ ] The **Sentinel Stone** is a short walk east of Bramble (about x 112, z 25) and has a battle prompt.
- [ ] Use it. After the short join window you're moved to the arena and the battle HUD opens.
- [ ] Fight. Win or lose, the result banner shows.
- [ ] After a loss: Rematch works and nothing is paid. After a win: reward message, and the tracker says
      "Return to Warden Bramble".
- [ ] When the battle closes, you're **put back by the Sentinel Stone** (not at spawn) and can walk and jump normally.
- [ ] Hand in to Bramble. You get the Warden Cloak and a Hollow Shard. Equip the cloak. You should be level 3 or more.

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

## Known problems the automated run found (decisions for a person)

1. **Starter decks can't beat the Sentinel.** Balance sim (`lune run tests/balance/report`): with the starter deck,
   Ember and Glacier win **0%** of fights alone and also 0% with two players. Tempest wins 29% alone and 43% with two.
   The old 12-card test deck wins 69% alone. A new player who doesn't rebuild their deck at level 2 can't finish
   "The Hollow Sentinel". With a damage deck at level 2 and the quest gear, solo runs win about half their fights
   or more. Options: stronger starter decks, a weaker first Sentinel, or a hint to rebuild the deck. G's call.
2. **Ember and Glacier have the same starter deck** (3 Cinder Bolt, 3 Crystal Barrier). Choosing either school
   feels the same until level 2.
3. **One minute in the arena after every fight.** When a fight ends, the only choice is Rematch. There's no leave
   button, so you wait out the 60 s rematch window before you're sent back. The stone can't be used again until then.
   After a win, walking back to Bramble feels slow. Options: a Leave button, or a shorter window.
