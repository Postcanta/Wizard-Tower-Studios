# Combat playtest checklist (P10)

A short list for playing a few fights in Roblox Studio (Play) or the published game and noting what looks or feels
wrong. Nobody has seen most of the combat visuals in a live fight yet (batches A1-A7, tested by script only), so
anything odd is worth a note. Order doesn't matter; skip what your deck can't do.

## Where the fights are

All start points are in Hollowmere Wood, east through the courtyard gate (docs/WORLD.md):

| Start point | Fight |
|---|---|
| Battle Gate (arena) or **Sentinel Stone** | Hollow Sentinel |
| **Thornling Thicket** (path south) | A pack of Thornlings |
| **Hollow Altar** (east of the Sentinel Stone) | Hollow Sentinel boss: three phases |
| **Storm Spire** (south-east) | Stormbound Colossus boss: stances, storm meter, Stormbreak |

Two players can join the same fight by using the same start point within a few seconds of each other.

## What to look at

**Your spells (A1-A5).** Each spell has its own look: a rune while you choose, then the cast, the flight and the hit.
- Does each look read clearly from the battle camera, and fit its school's colors?
- Is anything too big (hides the fighters), too small, too long, or cut off suddenly?
- Do hits land when the health bars change, not before or after?

**Statuses (A6).** Shields, burns, freezes, weakness and the rest show on the fighter as a small aura, with an icon
on their row in the HUD.
- Can you tell which status is which from the aura and the icon?
- Do they start, get used up, expire or break with their own short animation?
- With several statuses on one fighter, does it stay readable?
- Do the HUD icons show? (If the icon sheet is still in Roblox's moderation review, rows show words only.)

**Enemy plans (A7).** While you plan, each enemy's plan shows as a marker on its target with a thin line back to the
enemy: a reticle for attacks, a triangle for curses, a hexagon for shields, a cross for heals, a ring with dots for
a charge winding up, a pulsing red ring and column for a charge landing this round.
- Can you tell who each enemy is aiming at, and what it will do?
- Do the markers fade as soon as the round starts playing (they should not stay up during spell animations)?
- The enemy row's plan chip has a matching icon.

**Charges and bosses (A7).**
- A charging enemy gathers power around it; it turns urgent the round it lands, then blasts out. Freezing or
  interrupting it breaks the charge: the power should sputter out.
- Bosses surge when they enter a new phase, with the phase's name across the screen.

**Team-ups (A7).** When two schools combine (for example Tempest on a burning enemy: Overcharge), the reaction plays
its own look and "Team-up! <name>" shows in the two schools' colors. These need two players of different schools.

**Feel and numbers.**
- Fights too long or too short? Any enemy or boss far too easy or too hard for your level?
- Anything confusing: what to click, what a card does, why a spell was refused?
- Phones: are cards, targets and buttons easy to hit? Is text readable?

## How to report

A short note per problem is enough: the fight, the spell or enemy, what you saw, and what you expected. Screenshots
or a short video help. Say whether you were on desktop or phone and whether Roblox's "Reduced Motion" setting was on.
