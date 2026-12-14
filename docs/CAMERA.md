# Battle camera (P8e)

Owner: A. Code: `src/shared/Art/CameraPlan.luau` (shots, spell profiles, school direction, poses),
`src/shared/Art/CameraFraming.luau` (the geometry), `src/client/Presentation/BattleCamera.luau` (the director that puts
it on the screen), `src/shared/Progression/CameraSetting.luau` (the saved setting). Tests: `tests/Camera.spec.luau`.

## How it works
- **One director.** `BattleCamera` is the only code that moves the camera during a battle. ArenaView no longer sets
  it. When a battle appears it saves the camera (type, subject, field of view) and takes it; when the battle goes
  (won, lost, left, disconnected) it gives it back. After repeated errors in one battle it gives the camera back too
  and stops filming that battle. A rematch restarts the same battle (same id): when the screen goes from the finished
  fight back to planning, the director drops the outcome shot and plays the opening again (P10j; a playtester's
  camera stayed on the defeat shot through the whole rematch).
- **The effects' clock.** Each round's shots come from the same `EffectPlan.plan` as its effects, with the same reduce
  motion setting, and start when the effects start. A shot starts on a beat (the cast, the spell leaving the hand,
  the manifestation, the first hit) and ends on the next. The camera never adds a second to a round, never waits for
  anything and sends nothing to the server. A battle plays the same in every camera mode. P10e (external playtest:
  an enemy's cast straight after the player's played while the camera was still swinging over): the effects now pause
  0.6 s before every cast but a round's first (`EffectPlan.Timing.BeforeCast`, in every camera mode, and counted in
  the server's wait for playback), and a caster's shot starts 0.5 s before their rune (`CameraPlan.CasterLead`), taken
  from the shot before (which keeps at least `MinShot`). In the tests' battles 86% of later casts get the full lead.
- **Derived, not fixed.** Every pose is solved from what it frames: the daises (slot markers), the figures on them
  (enemy figures at their live size), and the live bounds of a manifesting look (its parts in the effects folder,
  only growing during the shot so the camera doesn't pump). It also uses the arena's action line (players' daises
  to enemies') and the screen's shape and HUD: subjects are fitted inside the open battle view, above the cards.
  Nothing is fixed to one arena.
- **One side of the action.** Every cinematic camera stays on one side of the action line (the "stage" side), so
  players always act toward the left of the screen and enemies toward the right, whatever the cut. Tests check this
  for casters, attacks and hits from both teams.
- **Out of the way.** For a cinematic shot, rays from each subject to the camera look for anything solid in between,
  and 12 short level rays round the camera look for anything within 5 studs (a pillar beside it). They ignore
  see-through parts and the battle's own figures and effects. If either finds something, the camera swings round it
  on the stage side (28° then 55°, either way); else it steps in front of it, else it uses the overview
  (`fellBack` on the director says why). Poses never go below the floor (1.2 studs above) and keep out of every
  figure (tested).
- **Over the floor.** Every cinematic camera stays over the arena floor (its radius less 3 studs): past it are
  grass, hills and buildings. A camera that would stand further out comes in along its line of sight and widens its
  lens to keep the framing, up to 80°; past that it frames tighter. A creature or area shot with no room at its own
  angle takes the stage-side angle that needs the least lens (90°, 60°, 35°, 15°), judged at the creature's full
  size so it holds for the whole shot.
- **Nothing in the foreground.** Close shots (caster, impact, shield, heal, status, reaction, boss) turn up to 36°
  when another fighter would stand between the camera and its subject in frame. When no turn clears it (phones: the
  short view frames wide), the shot frames tighter step by step (margin 0.1, 0, -0.15, -0.3; negative crops the
  subject's outline a little) and tries the turns again (P8i). On the tests' phone screens this takes P1's caster
  shot, P2's shield shot and a boss shot to margin 0.1 down to -0.15; desktop screens never need it.

## Shots
| Shot | Framing |
|---|---|
| Entry | High establishing shot of the whole arena, blending out of the exploration view (1.8 s; a boss fight ends it on a low reveal of the boss). Picking a card ends it. |
| Planning | The tactical overview: behind the players, 14° to the stage side, every dais (the players' whole dais) above the hint line and cards and below the top bar (on phones, above the cards). It holds still; while a card is picked, the aim leans 12% toward the target under the pointer (or the valid targets). |
| Caster | Medium front three-quarter of the caster: upper body, wand hand and the rune over their head. Enemies' and allies' casts get it too. |
| Fizzle | The Caster shot, held on the caster whose spell fizzles (P13): the half-drawn rune, the pop and the flinch. No target, attack or manifestation shot follows. |
| Attack | Behind the caster's stage shoulder with the target across the arena. Tracking spells follow the spell in. |
| Impact | In front of the target toward the attacker: the hit coming in and landing. |
| Manifest | Low and wide, framing the creature over its targets (not the caster, who had the shot before): a nominal creature 9 studs over them from the start, grown to the live bounds as it shows (at most 13 studs round; a towering one rises out of the top of the frame). The summoning rune doesn't count. The creature may rise behind the top bar. |
| Area | High and wide on every target at once (no cut per target); a storm may rise behind the top bar. |
| Shield / Heal | The protected or healed fighters from the front and the ward or bloom forming round them. |
| Status | Burns, regrowth and lost turns in one shot on everyone they touch. |
| Reaction | A team-up: the target and the player whose spell set it off, then the hit it brings. |
| Boss | Low angle on the boss alone: a charge winding up (facing its target), a broken charge collapsing, a phase or summon, a charged attack's release, a stance change or a vulnerable opening at the start of planning (1.1 s, ended by picking a card). |
| Victory / Defeat | The players from low (won) or from high above (lost), held until the battle closes. |

## Spell profiles
`CameraPlan.profileOf` gives every spell (enemy spells through the spell they look like) an archetype from its
definition and visual:

| Archetype | Sequence | Spells (examples) |
|---|---|---|
| Projectile | Caster, then the hit (cost 1); cost 2+: Caster, Attack, Impact | Cinder Bolt, Frost Lance, Wind Blade |
| Lightning | Caster, then the hit | Static Strike, Thunderclap, Chain Surge |
| Summon | Caster, creature manifestation, then the hit (or all the hits) | Inferno Wyrm, Ancient Guardian, Sky Sovereign, Flame Serpent |
| Area | Caster, wide manifestation, wide hits | Thunder Drake, Hailstorm, Cyclone |
| Shield | Caster, the protected fighter and barrier forming (one shot when cast on oneself) | Crystal Barrier, Glacial Bastion, Wind Veil |
| Heal | Caster, the healed fighter and the restoring look | Bloom, Sanctuary, Rebirth |
| Buff / Debuff | Caster, the effect landing | Tailwind, Storm Charge, Static Hex, Headwind |
| BossAttack | Low boss release, manifestation over the players, the hits | Hollow Slam, Stormbreak |

Shots per spell: at most 2 for a 1-energy spell, 3 for 2-3 energy, 4 for 4 energy (creatures count as at least 3,
boss charged attacks as 4; a team-up adds one). Anything under 0.4 s folds into the shot beside it, keeping its
subjects in frame. Initiative changes (Tailwind, Headwind) show inside their spell's shots, not as shots of their own.
Overrides live in `CameraPlan.SpellProfiles` (Thunder Drake films as an area attack; Cinder Bolt and Wind Blade
track their spell).

## School direction
`CameraPlan.SchoolStyles`. Push: share of the distance the camera dollies in over a shot. Drift: degrees it swings
round. Blend: seconds into a shot when it doesn't cut.

| School | Push | Drift | Blend | Shake | Character |
|---|---|---|---|---|---|
| Ember | 0.16 | 0 | 0.22 s, fast-out | 1.0 | aggressive push-ins, cuts into hits |
| Glacier | 0 | 0 | 0.42 s, smooth | 0.9 | still and majestic |
| Tempest | 0.08 | 4° | 0.12 s, fast-out | 1.0 | fast, cuts into hits |
| Verdant | 0.05 | 3° | 0.5 s, smooth | 0.5 | graceful |
| Zephyr | 0.04 | 12° | 0.32 s, smooth | 0.6 | fluid sideways tracking |
| any other school | 0.08 | 4° | 0.3 s, smooth | 0.8 | the shared style |

## Settings
- **Camera setting:** Full, Minimal or Off. It's on a button in the battle log panel (tap the top bar), and each tap
  steps to the next. It is saved with the player's progress as a `Profile.claimed` key (`camera:Minimal` or
  `camera:Off`; Full stores nothing), through the `SetCamera` progress request.
  - Full: every shot.
  - Minimal: the overview, leaning 30% toward the caster or target. Wide shots stay on the overview, every move is a
    gentle blend and shake is 40%.
  - Off: the overview all battle (the effects still play), with no shake.
- **Reduce motion** (Roblox's own setting, which the effects already follow): no shake, push-ins, drift, roll or
  target lean. Blends take at least 0.45 s, and cuts stay cuts.
- Settings are only on the player's own screen and change no timing.

## Shake
The looks' `VfxKit.shake` calls now record a shake that the director adds on top of each pose. Previously the shake
pinned the camera where it was. The director scales it by the setting, the shot's school, and how far the camera
stands, since strengths were authored for the 50-stud overview. It never rolls the horizon.

## Checked in Studio (Edit mode)
A test copy of the modules played made-up rounds on the arena's real daises with stand-in figures, the real effects
and the real director, frozen at chosen moments (scratch harness, not shipped). Seen and fixed there: the players'
daises sat on the hint line; creature shots backed 70 studs out into the grass, then framed the caster's summoning
rune, then swung mid-shot as the creature grew; a pillar filled half a shot; the obstacle ray started under the floor
and pulled the camera underground; the other player's shoulder filled caster and shield shots; boss wind-ups framed
from behind the players; the floor's rim counted as beside every camera. The prototypes (Cinder Bolt, Crystal
Barrier, Bloom, Wind Blade, Inferno Wyrm, Thunder Drake, the Hollow Sentinel's charge, phase and slam, the Colossus's
stance and opening, and an enemy's Cinder Bolt) then played with no fallbacks or errors, never under the floor, at 79°
of lens or less. That a camera stays over the floor is checked by the tests (the Studio log includes the blends out of
the overview).

Known limits:
- Phones: the tighter caster, shield and boss shots (P8i) are checked by the tests' geometry only, not seen on a
  phone; at margin -0.15 the rune over the caster's head or their feet may be cut.
- The phone screens were checked by the tests' geometry, not on a device. The Studio viewport is desktop-sized.
- The Stormbound Colossus uses the Hollow Sentinel's figure in the place, so its shots were judged on that figure.
