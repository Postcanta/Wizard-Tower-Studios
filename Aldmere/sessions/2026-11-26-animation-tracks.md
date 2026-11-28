# 2026-11-26: Animations reworked onto AnimationTracks (roblox-animation skill)

The user asked to rework the combat animations with the newly installed `roblox-animation` skill. They chose to convert to real AnimationTracks. They also said the swings felt stiff and that weapon/shield placement and blocks/reactions were off.

## What changed
- **Root cause of "stiff / misplaced":** the old animator dropped the Blender torso channel, so arms posed for a twisted torso pointed the wrong way.
  - Blender now previews exactly what the game plays (`posing.UPPER_ONLY`): the torso turns and leans about the pelvis, and the legs stay straight.
  - The legs keep the original procedural walk, counter-rotated against the torso turn.
- **AnimationTracks:**
  - `ServerStorage.AldmereAnimSource.BuildClips` bakes each Blender clip into a KeyframeSequence in `ReplicatedStorage.Aldmere.AnimClips`. It samples every frame at 30 fps with Linear easing.
  - Each clip carries `Wind`/`Impact`/`Hold`/`End` markers and uses Idle or Action priority.
  - `CharacterAnimator` plays them through the Animator: crossfades, marker-driven holds, a swing stretched to the weapon's swingTime, cleanup on removal, and preloading of published ids.
- **Weapon grip:** the weapon now hangs on a `WeaponGrip` Motor6D, keyed by the tracks. It stays at the square grip, and ragdolls skip it.
- **Clips reworked in Blender:**
  - Thrust reaches forward with the tip at the chest.
  - Blocks: the overhead block was raised.
  - Recoil no longer points the blade at the face. Stagger and stun are no longer contorted on locked legs.
  - The 2H overhead got its own keys.
- **Attack iterations with the user (in order):**
  1. Flat horizontal slices. The user said the tip should hit the target.
  2. Slices with the tip on target. The user said both sides were wrong.
  3. Sword in line with the arm, using a wrist turn. The user said it should "just be a downward chop".
  4. Side swings changed to the overhead chop wound up to one side. The user said "the sword shouldn't end up like that at the end", so the end pose became the sword angled back at the opponent.
  5. The user said "it's clipping through the head; the swing is literally just a 120 degree vertical chop".
     - **Final:** the overhead is a 120° vertical chop at the right shoulder (`clips.chop()`, +60° to −60°), turned 22° inward so the tip lands on the target. Left and right are the same chop with the torso turned ±15°.
     - A head-box check confirmed no frame of any 1H or 2H chop passes through the head.
- **Naming:** the user names swings by the side they come from on screen. Internally `Right` is the attacker's right, so the two are opposite.

## Verified
- Playtests showed tracks playing on NPCs, impact tips on target (overhead and side chops), wind-up clear of the head, and the full timing chain (hold at Wind → swing → hold at End → Recover fade → idle).
- No script errors during a live AI fight. The console only has the older asset-permission warnings.
- All `Anims` pastes and script snapshots were checksum-matched against Studio and `blender/out`.

## Still open
- **Publishing:** the 37 clips are unpublished. They play in Studio only (registered locally) and won't play in a live server.
  - To publish one: right-click each KeyframeSequence in `ReplicatedStorage.Aldmere.AnimClips` > Save to Roblox, then put its id in `AnimIds`.
- **Not reviewed by the user yet:** thrust, blocks, reactions and polearm clips (they've only commented on swings).
- The wrist (`posing.py` `wrist`, Grip pose) is in place but unused since the in-line slices were dropped.
- `blender/out/Anim_Common.luau` (walk) now exports straight legs under UPPER_ONLY. It is unused; Studio still has the old copy.
