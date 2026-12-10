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

## The battle camera (P8e)

The camera now films each spell: the caster, then the spell's flight or the creature it calls up, then the hit,
and back to the overview when the round is done (docs/CAMERA.md). It follows the effects' timing, so rounds take no
longer. The setting is in the battle log (tap the top bar): Camera: Full, Minimal or Off, saved with your progress.
- Does every shot show what matters: who casts, the spell, who it hits, health bars and status auras in view?
- Too fast, too slow, too many cuts, or dizzying anywhere? Which spell?
- Does anything ever block the view (a pillar, a tree, the gate) or does the camera clip into a figure?
- Big spells: Inferno Wyrm, Thunder Drake, Ancient Guardian, Sky Sovereign. Is the whole creature in frame?
- Bosses: the Hollow Sentinel's slam wind-up and phases, the Colossus's Guard stance, Stormbreak and its vulnerable
  round.
- Minimal and Off: steady enough? Off should never move.
- With Roblox's Reduced Motion on: no shake and no push-ins.
- After the battle (won, lost, Leave, rematch), does your normal camera come back every time?

## The spell cards (P8f)

Every spell is now a card (docs/CARDS.md): name, cost badge, art (a school placeholder for now), target marks
(diamonds = enemies, circles = your side), its effects as icon + number, team-ups along the bottom. Desktop: hover a
card to grow it and see its details beside it. Touch: tap to pick (it grows); hold for its details (holding doesn't
pick it).
- At a glance, can you tell what each card does and what it targets? Any number or icon you misread?
- Hover (desktop) / hold (touch): do the details show, and do they go away when you move off or let go?
- Does a hold ever pick the card by accident, or a tap fail to pick it?
- Cards you can't afford: grey cost badge with a red ring and dimmed. Clear enough?
- While spells play out, the hand sinks; does it come back for planning every round?
- Does the hand or a grown card ever cover a target you need, an enemy's plan marker or a health bar?
- Phones: are the names, cost and the number on each card readable? Is the grown card readable?
- Spellbook (Deck tab): cards with - / + under each, NEW and "Unlocks at Level N" tags, tap a card for its details.
  Does adding, removing and Save deck still work as before?
- Anything cut off, overlapping or hard to read on any card? Which spell?

## The guided first battle (P10c)

A new player's first solo fight at the Battle Gate or the Sentinel Stone is the guided battle against the Training
Sentinel (450 health, soft hits). Its rounds are scripted: a spark, a ward, a telegraphed Training Slam that lands the
round after, then sparks. Tips come up one at a time: a welcome, your hand, picking a target, energy (round 2), enemy
plans (round 3), and team-ups (later, with a friend and a card that can team up). Each shows once; "Skip tips" ends
them and the guided battle. Tips only show in a player's first 10 battles, so players from before the guide don't get
them.

Your own save has battles won, so to see it: in Studio, give ServerScriptService a boolean attribute `GuidePreview`
set to true before pressing Play. A solo fight at the Gate or the Stone is then the guided battle, and every tip shows
again each session. Look at:
- Does each tip point at the right thing, and leave what it points at visible and tappable?
- Do the tips come at sensible moments, and go away when you do what they say?
- Is the Training Sentinel too easy, or confusing (the ward, the slam)?
- On a phone, do the tips cover too much of the arena?
Turn the attribute off (or delete it) when you're done.

## How to report

A short note per problem is enough: the fight, the spell or enemy, what you saw, and what you expected. Screenshots
or a short video help. Say whether you were on desktop or phone and whether Roblox's "Reduced Motion" setting was on.
